#Requires -Version 7
<#
.SYNOPSIS
    Reports llama-server timings and Copilot time to first streamed chunk.
.DESCRIPTION
    Run on the desktop after exiting Copilot. Server timings are per model
    request, not per chat turn. Client chunk latency is a separate histogram
    from Copilot's local OpenTelemetry export; it is not server prefill time.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ClientRunDirectory)

$ErrorActionPreference = 'Stop'
$run = Get-Content -LiteralPath (Join-Path $ClientRunDirectory 'run.json') -Raw | ConvertFrom-Json
if (-not $run.ended_at -or $run.log_end_offset -lt $run.log_start_offset) {
    throw 'Use the client run directory from a finished copilot-remote-llama.ps1 session.'
}
$serverDir = $run.server_run_directory
$server = Get-Content -LiteralPath (Join-Path $serverDir 'run.json') -Raw | ConvertFrom-Json
if ($server.server_pid -ne $run.server_pid -or $server.context_tokens -ne $run.context_tokens) {
    throw 'The server metadata no longer matches this Copilot run.'
}

$log = [IO.File]::Open((Join-Path $serverDir 'server.stderr.log'), 'Open', 'Read', 'ReadWrite')
try {
    if ($log.Length -lt $run.log_end_offset) { throw 'The server log was truncated.' }
    [void]$log.Seek($run.log_start_offset, 'Begin')
    $length = $run.log_end_offset - $run.log_start_offset
    $reader = [IO.BinaryReader]::new($log)
    $buffer = $reader.ReadBytes($length)
    if ($buffer.Length -ne $length) { throw 'Could not read the recorded slice of the server log.' }
} finally {
    $log.Dispose()
}

$requests = [ordered]@{}
foreach ($line in [Text.Encoding]::UTF8.GetString($buffer) -split '\r?\n') {
    if ($line -notmatch '\btask (?<id>\d+) \| (?<detail>.*)$') { continue }
    $id = $Matches.id
    $detail = $Matches.detail
    if ($detail -notmatch '^(?<phase>new prompt,.*?\btask\.n_tokens|prompt eval time|\s*eval time)\s*=\s*(?<value>.*)$') { continue }
    $phase = $Matches.phase.Trim()
    $value = $Matches.value
    if (-not $requests.Contains($id)) { $requests[$id] = [ordered]@{ task_id = [int]$id; prompt_tokens = $null } }
    $request = $requests[$id]
    if ($phase -like 'new prompt,*') {
        if ($value -match '^(\d+)') { $request.prompt_tokens = [int]$Matches[1] }
    } elseif ($value -match '^([\d.]+) ms /\s*(\d+) tokens.*?([\d.]+) tokens per second') {
        if ($phase -eq 'prompt eval time') {
            $request.prefill_ms = [double]$Matches[1]
            $request.new_prompt_tokens = [int]$Matches[2]
            $request.prefill_tps = [double]$Matches[3]
        } else {
            $request.generation_ms = [double]$Matches[1]
            $request.generated_tokens = [int]$Matches[2]
            $request.generation_tps = [double]$Matches[3]
        }
    }
}
$results = @(foreach ($request in $requests.Values) {
    $request.reused_prompt_tokens = if ($null -ne $request.prompt_tokens -and $null -ne $request.new_prompt_tokens -and
        $request.new_prompt_tokens -le $request.prompt_tokens) {
        $request.prompt_tokens - $request.new_prompt_tokens
    }
    $request.completed = $null -ne $request.generation_ms -and $null -ne $request.prefill_ms
    [pscustomobject]$request
})
$summaryPath = Join-Path $ClientRunDirectory 'copilot-benchmark.json'
$timingName = 'gen_ai.client.inference.time_to_first_chunk'
$histograms = @(Get-ChildItem -LiteralPath $ClientRunDirectory -Filter 'copilot-otel*.jsonl' -File | ForEach-Object {
    foreach ($line in Get-Content -LiteralPath $_.FullName) {
        if (-not $line.Contains($timingName)) { continue }
        $metric = ConvertFrom-Json -AsHashtable -InputObject $line
        if ($metric.name -ne $timingName -or $metric.unit -ne 's') { continue }
        foreach ($point in $metric.dataPoints) {
            if ($point.attributes['server.address'] -ne $run.server_host -or
                $point.attributes['server.port'] -ne $run.server_port -or $point.value.count -le 0) { continue }
            [pscustomobject]@{
                samples = [long]$point.value.count
                mean_seconds = if ($null -ne $point.value.sum) { [double]$point.value.sum / [long]$point.value.count }
                min_seconds = $point.value.min
                max_seconds = $point.value.max
            }
        }
    }
})
$summary = [ordered]@{
    context_tokens = $run.context_tokens
    speculation = $server.speculation
    copilot_exit_code = $run.copilot_exit_code
    server_requests = $results
    client_first_chunk_histograms = $histograms
}
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $summaryPath
$results | Format-Table task_id, prompt_tokens, new_prompt_tokens, reused_prompt_tokens, prefill_ms, prefill_tps, generated_tokens, generation_tps, completed -AutoSize
Write-Host "Results: $summaryPath"
if ($histograms.Count) {
    Write-Host 'Copilot time to first streamed chunk (exported histogram snapshots; counts can overlap):'
    $histograms | Format-Table
} else {
    Write-Warning 'Copilot did not export a recognized time-to-first-chunk histogram. Client latency is unavailable.'
}
if ($run.copilot_exit_code -ne 0 -or -not ($results | Where-Object completed)) {
    throw 'The Copilot session did not finish successfully with a complete server timing record.'
}
if ($results | Where-Object { -not $_.completed }) {
    Write-Warning 'Some requests lacked complete timing records. Do not treat them as successful turns.'
}

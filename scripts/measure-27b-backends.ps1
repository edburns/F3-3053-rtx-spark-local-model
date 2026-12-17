#Requires -Version 7
<#
.SYNOPSIS
    Checks the scheduler's backend assignments for a short inference request.
.DESCRIPTION
    Start the llama.cpp server with -TraceBackends first. Run this eval once
    against the fresh server, before other requests can populate its graphs.
    This is a placement diagnostic, not a throughput benchmark.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RunDirectory)

$ErrorActionPreference = 'Stop'
$run = Get-Content -LiteralPath (Join-Path $RunDirectory 'run.json') -Raw | ConvertFrom-Json
if (-not $run.trace_backends -or $run.machine -ne $env:COMPUTERNAME -or
    $run.base_url -notmatch '^http://127\.0\.0\.1:\d+$' -or -not $run.server_pid) {
    throw 'Use the run directory from a traced llama.cpp launch on this machine.'
}
$port = ([uri]$run.base_url).Port
if (-not (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -OwningProcess $run.server_pid -ErrorAction SilentlyContinue)) {
    throw 'The traced server is no longer listening.'
}

$logPaths = @('server.stderr.log', 'server.stdout.log') | ForEach-Object { Join-Path $RunDirectory $_ }
function Read-NewTrace([string]$Path, [long]$Offset) {
    $file = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        [void]$file.Seek($Offset, 'Begin')
        $reader = [System.IO.StreamReader]::new($file)
        $reader.ReadToEnd() -split '\r?\n'
    } finally {
        $file.Dispose()
    }
}

$offsets = @($logPaths | ForEach-Object { (Get-Item -LiteralPath $_).Length })
$prompt = ((1..32 | ForEach-Object { "Sample ${_}: a compiler translates source code into executable instructions." }) -join "`n") +
    "`nExplain token embeddings and attention in three sentences."
$body = @{
    messages = @(@{ role = 'user'; content = $prompt })
    max_tokens = 32
    temperature = 0
    cache_prompt = $false
    chat_template_kwargs = @{ enable_thinking = $false }
} | ConvertTo-Json -Depth 5 -Compress
$response = Invoke-RestMethod "$($run.base_url)/v1/chat/completions" -Method Post `
    -ContentType 'application/json' -Body $body -TimeoutSec 180
$lines = for ($i = 0; $i -lt $logPaths.Count; $i++) { Read-NewTrace $logPaths[$i] $offsets[$i] }
$nodes = @($lines | Where-Object { $_ -match 'node #\s*\d+' })
$parsed = @(foreach ($line in $nodes) {
    if ($line -match 'node #\s*\d+\s+\(\s*(?<op>[^)]+?)\s*\):\s*(?<name>.*?)\s+\([^)]*\)\s+\[\s*(?<backend>\S+)') {
        [pscustomobject]@{ Op = $Matches.op; Name = $Matches.name; Backend = $Matches.backend; Line = $line }
    }
})
$compute = @($parsed | Where-Object { $_.Op -ne 'CPY' -and $_.Line -notmatch '\bc=0:' })
$embedding = @($compute | Where-Object { $_.Op -eq 'GET_ROWS' -and $_.Line -match '\btoken_embd\.weight\b' })
$cpu = @($compute | Where-Object Backend -Match '^CPU')
$other = @($compute | Where-Object Backend -NotMatch '^(?:CUDA\d+|CPU\w*)$')
$status = if ($cpu.Count) { 'cpu_compute_detected' }
    elseif (-not $embedding.Count -or $other.Count -or $nodes.Count -ne $parsed.Count -or $response.timings.predicted_n -lt 2) { 'inconclusive' }
    else { 'cuda_only_in_sampled_graphs' }
$result = [ordered]@{
    status = $status
    context_tokens = $run.context_tokens
    prompt_tokens = $response.timings.prompt_n
    generated_tokens = $response.timings.predicted_n
    trace_nodes = $nodes.Count
    parsed_nodes = $parsed.Count
    embedding_backends = @($embedding.Backend | Sort-Object -Unique)
    cpu_compute_nodes = $cpu.Count
    other_backend_nodes = $other.Count
    evidence = @($embedding.Line | Sort-Object -Unique | Select-Object -First 8) +
        @($cpu.Line | Sort-Object -Unique | Select-Object -First 16)
}
$path = Join-Path $RunDirectory ("backend-eval-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path
Write-Host "Backend evidence: $path"
Write-Host "Result: $status; token embedding backends: $($result.embedding_backends -join ', '); CPU compute nodes: $($cpu.Count)."
if ($status -ne 'cuda_only_in_sampled_graphs') { throw "GPU-only inference was not verified: $status." }

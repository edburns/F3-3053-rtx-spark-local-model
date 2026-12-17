#Requires -Version 7
<#
.SYNOPSIS
    Starts a separate Copilot BYOK session against the Spark on a trusted LAN.
.DESCRIPTION
    Run on the desktop after starting the 64K, 128K, or 256K profile with -Lan on the Spark.
    The 256K profile supports the baseline and the n-gram experiment.
    Load the same QWEN_LAN_API_KEY on this desktop. Supply the Spark run
    directory as seen over the share, without first running any inference
    against this fresh server. The LAN uses authenticated but unencrypted HTTP.
    Copilot performance metrics are written to a local file, not to a collector.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ServerRunDirectory,
    [string]$CopilotPath,
    [string]$LogRoot = (Join-Path $env:LOCALAPPDATA 'Qwen27bBench\copilot')
)

$ErrorActionPreference = 'Stop'
if (-not $CopilotPath) {
    $CopilotPath = (Get-Command copilot -CommandType ExternalScript,Application | Select-Object -First 1).Source
}
$serverDir = (Get-Item -LiteralPath $ServerRunDirectory).FullName
$runPath = Join-Path $serverDir 'run.json'
if (-not (Test-Path -LiteralPath $runPath -PathType Leaf)) {
    throw 'Pass the exact run directory printed by the Spark launcher, as seen over the share. Do not create a directory.'
}
$server = Get-Content -LiteralPath $runPath -Raw | ConvertFrom-Json
$expectedKv = if ($server.context_tokens -eq 262144) { 'q4_0' } else { 'q8_0' }
$allowedSpeculation = if ($server.context_tokens -eq 262144) { 'none', 'ngram-mod' } else { 'draft-mtp' }
if ($server.machine -eq $env:COMPUTERNAME -or -not $server.server_pid -or -not $server.lan -or $server.trace_backends -or
    $server.context_tokens -notin 65536, 131072, 262144 -or $server.kv_type -ne $expectedKv -or
    $server.speculation -notin $allowedSpeculation -or $server.micro_batch_size -ne 256 -or -not $server.gpu_token_embeddings_requested) {
    throw 'Use a fresh 64K, 128K, or 256K (baseline or n-gram) llama.cpp -Lan run directory from the Spark with the benchmark tuning.'
}
$baseUri = [uri]$server.base_url
if (-not $baseUri.IsAbsoluteUri -or $baseUri.Scheme -ne 'http' -or $baseUri.HostNameType -ne 'IPv4' -or
    $baseUri.Host -notmatch '^(10\.|172\.(1[6-9]|2\d|3[01])\.|192\.168\.)' -or
    $baseUri.UserInfo -or $baseUri.PathAndQuery -ne '/' -or $baseUri.Fragment) {
    throw 'The server run must advertise a private LAN IPv4 HTTP endpoint.'
}
$key = $env:QWEN_LAN_API_KEY
if ($key -cnotmatch '^[A-Za-z0-9_-]{24,128}$') { throw 'Set QWEN_LAN_API_KEY to the same secret used on the Spark.' }
$headers = @{ Authorization = "Bearer $key" }
$baseUrl = $baseUri.GetLeftPart([UriPartial]::Authority)
try {
    $props = Invoke-RestMethod "$baseUrl/props" -TimeoutSec 5 -NoProxy -Headers $headers -MaximumRedirection 0
} catch [Microsoft.PowerShell.Commands.HttpResponseException] {
    if ([int]$_.Exception.Response.StatusCode -eq 401) {
        throw "The Spark rejected the LAN API key (HTTP 401). Use the same QWEN_LAN_API_KEY on both machines."
    }
    throw
}
$modelArgIndex = [array]::IndexOf($server.arguments, '-m')
$modelFile = if ($modelArgIndex -ge 0) { Split-Path -Leaf $server.arguments[$modelArgIndex + 1].Trim('"') }
if ($props.default_generation_settings.n_ctx -ne $server.context_tokens -or -not $modelFile -or -not $props.model_path -or
    (Split-Path -Leaf $props.model_path) -ne $modelFile) {
    throw "The LAN model or context does not match $serverDir."
}
$models = @((Invoke-RestMethod "$baseUrl/v1/models" -TimeoutSec 5 -NoProxy -Headers $headers -MaximumRedirection 0).data)
if ($models.Count -ne 1 -or $models[0].id -ne 'qwen3.6:27b') {
    throw 'Expected the qwen3.6:27b LAN alias. Start the Spark launcher with -Lan.'
}

$serverLog = Join-Path $serverDir 'server.stderr.log'
if (Select-String -LiteralPath $serverLog -Pattern '\btask \d+ \| (?:new prompt,|prompt (?:processing,|eval time =))' -Quiet) {
    throw 'This server has already processed an inference request. Restart it before measuring a cold Copilot turn.'
}
$clientDir = (New-Item -ItemType Directory -Path (Join-Path $LogRoot (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) -Force).FullName
$metricsPath = Join-Path $clientDir 'copilot-otel.jsonl'
$clientRunPath = Join-Path $clientDir 'run.json'
$clientRun = [ordered]@{
    server_run_directory = $serverDir
    server_pid = $server.server_pid
    context_tokens = $server.context_tokens
    server_host = $baseUri.Host
    server_port = $baseUri.Port
    log_start_offset = (Get-Item -LiteralPath $serverLog).Length
    started_at = (Get-Date).ToString('o')
}
$clientRun | ConvertTo-Json | Set-Content -LiteralPath $clientRunPath

$envOverrides = @{
    COPILOT_PROVIDER_BASE_URL = "$baseUrl/v1"
    COPILOT_PROVIDER_TYPE = 'openai'
    COPILOT_PROVIDER_WIRE_API = 'completions'
    COPILOT_PROVIDER_TRANSPORT = 'http'
    COPILOT_PROVIDER_API_KEY = $key
    COPILOT_PROVIDER_API_KEY_COMMAND = $null
    COPILOT_PROVIDER_BEARER_TOKEN = $null
    COPILOT_PROVIDER_HEADERS = $null
    COPILOT_MODEL = [string]$models[0].id
    COPILOT_PROVIDER_MODEL_ID = $null
    COPILOT_PROVIDER_WIRE_MODEL = $null
    COPILOT_PROVIDER_VISION = 'false'
    COPILOT_PROVIDER_MAX_OUTPUT_TOKENS = '8192'
    COPILOT_PROVIDER_MAX_PROMPT_TOKENS = "$($server.context_tokens - 8192)"
    COPILOT_OFFLINE = 'true'
    COPILOT_OTEL_EXPORTER_TYPE = 'file'
    COPILOT_OTEL_FILE_EXPORTER_PATH = $metricsPath
    OTEL_INSTRUMENTATION_GENAI_CAPTURE_CONTENT = $null
    OTEL_SDK_DISABLED = $null
    NO_PROXY = $baseUri.Host
    QWEN_LAN_API_KEY = $null
}
$previousEnv = @{}
$exitCode = 1
Write-Host "Client run directory: $clientDir"
Write-Host 'Send these prompts in order in the same session, then exit Copilot to flush client metrics:'
Write-Host '  1. In about 120 words, explain how a KV cache accelerates transformer inference. Do not use tools.'
Write-Host '  2. Using your previous explanation, compare prefill and generation in three bullet points. Do not use tools.'
try {
    foreach ($name in $envOverrides.Keys) {
        $previousEnv[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        [Environment]::SetEnvironmentVariable($name, $envOverrides[$name], 'Process')
    }
    & $CopilotPath --disable-builtin-mcps --secret-env-vars=COPILOT_PROVIDER_API_KEY
    $exitCode = $LASTEXITCODE
} finally {
    foreach ($name in $previousEnv.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previousEnv[$name], 'Process')
    }
    $clientRun.ended_at = (Get-Date).ToString('o')
    $clientRun.log_end_offset = (Get-Item -LiteralPath $serverLog).Length
    $clientRun.copilot_exit_code = $exitCode
    $clientRun | ConvertTo-Json | Set-Content -LiteralPath $clientRunPath
    $measure = (Join-Path $PSScriptRoot 'measure-27b-copilot-session.ps1').Replace("'", "''")
    Write-Host "Measure: & '$measure' -ClientRunDirectory '$($clientDir.Replace("'", "''"))'"
}
exit $exitCode

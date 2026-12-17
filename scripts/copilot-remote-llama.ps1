#Requires -Version 7
<#
.SYNOPSIS
    Starts a separate Copilot BYOK session through the Spark's SSH tunnel.
.DESCRIPTION
    Run on the desktop after start-27b-64k-llama.ps1 -Lan on the Spark.
    Keep the printed SSH command running in a separate terminal. Supply the
    Spark run directory as seen over the share, without first running any
    inference against this fresh server. Copilot performance metrics are
    written to a local file, not to an OTLP collector.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ServerRunDirectory,
    [ValidateRange(1, 65535)][int]$LocalPort = 18080,
    [string]$CopilotPath,
    [string]$LogRoot = (Join-Path $env:LOCALAPPDATA 'Qwen27bBench\copilot')
)

$ErrorActionPreference = 'Stop'
if (-not $CopilotPath) {
    $CopilotPath = (Get-Command copilot -CommandType ExternalScript,Application | Select-Object -First 1).Source
}
$serverDir = (Get-Item -LiteralPath $ServerRunDirectory).FullName
$server = Get-Content -LiteralPath (Join-Path $serverDir 'run.json') -Raw | ConvertFrom-Json
if ($server.machine -eq $env:COMPUTERNAME -or -not $server.server_pid -or $server.trace_backends -or
    $server.context_tokens -ne 65536 -or $server.kv_type -ne 'q8_0' -or
    $server.speculation -ne 'draft-mtp' -or $server.micro_batch_size -ne 256 -or -not $server.gpu_token_embeddings_requested) {
    throw 'Use a fresh, untraced 64K llama.cpp run directory from the Spark with the benchmark tuning.'
}
$sshProcesses = @(Get-Process -Name ssh -ErrorAction SilentlyContinue)
if (-not (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $LocalPort -State Listen -ErrorAction SilentlyContinue |
    Where-Object { $_.OwningProcess -in $sshProcesses.Id })) {
    throw "No SSH tunnel found at 127.0.0.1:$LocalPort. Start the printed SSH command in a separate desktop terminal."
}

$baseUrl = "http://127.0.0.1:$LocalPort"
$props = Invoke-RestMethod "$baseUrl/props" -TimeoutSec 5 -NoProxy
$modelArgIndex = [array]::IndexOf($server.arguments, '-m')
$modelFile = if ($modelArgIndex -ge 0) { Split-Path -Leaf $server.arguments[$modelArgIndex + 1].Trim('"') }
if ($props.default_generation_settings.n_ctx -ne $server.context_tokens -or -not $modelFile -or -not $props.model_path -or
    (Split-Path -Leaf $props.model_path) -ne $modelFile) {
    throw "The tunneled model or context does not match $serverDir."
}
$models = @((Invoke-RestMethod "$baseUrl/v1/models" -TimeoutSec 5 -NoProxy).data)
if ($models.Count -ne 1 -or $models[0].id -ne 'qwen3.6:27b') {
    throw 'Expected the qwen3.6:27b LAN alias. Start the Spark launcher with -Lan.'
}

$serverLog = Join-Path $serverDir 'server.stderr.log'
if (Select-String -LiteralPath $serverLog -Pattern '\btask \d+ \| new prompt,' -Quiet) {
    throw 'This server has already processed an inference request. Restart it before measuring a cold Copilot turn.'
}
$clientDir = (New-Item -ItemType Directory -Path (Join-Path $LogRoot (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) -Force).FullName
$metricsPath = Join-Path $clientDir 'copilot-otel.jsonl'
$clientRunPath = Join-Path $clientDir 'run.json'
$clientRun = [ordered]@{
    server_run_directory = $serverDir
    server_pid = $server.server_pid
    context_tokens = $server.context_tokens
    local_port = $LocalPort
    log_start_offset = (Get-Item -LiteralPath $serverLog).Length
    started_at = (Get-Date).ToString('o')
}
$clientRun | ConvertTo-Json | Set-Content -LiteralPath $clientRunPath

$envOverrides = @{
    COPILOT_PROVIDER_BASE_URL = "$baseUrl/v1"
    COPILOT_PROVIDER_TYPE = 'openai'
    COPILOT_PROVIDER_WIRE_API = 'completions'
    COPILOT_PROVIDER_TRANSPORT = 'http'
    COPILOT_PROVIDER_API_KEY = $null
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
    NO_PROXY = '127.0.0.1,localhost'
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
    & $CopilotPath --disable-builtin-mcps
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

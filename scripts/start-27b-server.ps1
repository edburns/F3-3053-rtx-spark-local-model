#Requires -Version 7
<#
.SYNOPSIS
    Starts the text-only Qwen3.6 27B on the local CUDA GPU.
.DESCRIPTION
    Run on the RTX Spark on wall power, with Ollama stopped. This uses the
    installed Ollama binaries and weights, but does not run Ollama. The
    server binds to loopback unless a trusted LAN IPv4 address is supplied.
    Logs and run.json are saved in a new
    directory under %LOCALAPPDATA%\Qwen27bBench by default.
.EXAMPLE
    .\scripts\start-27b-server.ps1 -ContextLength 262144
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet(65536, 131072, 262144)][int]$ContextLength,
    [string]$OllamaDirectory = (Join-Path $env:LOCALAPPDATA 'Programs\Ollama'),
    [string]$ModelsDirectory = (Join-Path $HOME '.ollama\models'),
    [string]$LogRoot = (Join-Path $env:LOCALAPPDATA 'Qwen27bBench'),
    [ValidateRange(1, 65535)][int]$Port = 8080,
    [ValidateRange(10, 900)][int]$StartupTimeoutSec = 180,
    [switch]$TraceBackends,
    [switch]$GpuTokenEmbeddings,
    [ValidateSet(64, 128, 256)][int]$MicroBatchSize = 256,
    [ValidateSet('none', 'draft-mtp', 'ngram-mod')][string]$Speculation,
    [string]$ListenAddress = '127.0.0.1'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$lan = $ListenAddress -ne '127.0.0.1'
$headers = @{}
if ($lan) {
    $ip = $null
    if (-not [ipaddress]::TryParse($ListenAddress, [ref]$ip) -or $ip.ToString() -ne $ListenAddress -or
        $ListenAddress -notmatch '^(10\.|172\.(1[6-9]|2\d|3[01])\.|192\.168\.)' -or
        -not (Get-NetIPAddress -IPAddress $ListenAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
        throw 'Specify a private IPv4 address assigned to this machine.'
    }
    if ($TraceBackends) { throw 'LAN mode requires tracing off.' }
    if ($env:QWEN_LAN_API_KEY -cnotmatch '^[A-Za-z0-9_-]{24,128}$') {
        throw 'Set QWEN_LAN_API_KEY to a shared 24-128 character secret (letters, digits, hyphens or underscores).'
    }
    $headers.Authorization = "Bearer $env:QWEN_LAN_API_KEY"
}
$profile = '{0}K' -f ($ContextLength / 1024)
$kvType = if ($profile -eq '256K') { 'q4_0' } else { 'q8_0' }
if (-not $Speculation) { $Speculation = if ($profile -eq '256K') { 'none' } else { 'draft-mtp' } }
$cudaEmbeddings = $GpuTokenEmbeddings.IsPresent -or $profile -ne '128K'
$server = Join-Path $OllamaDirectory 'lib\ollama\llama-server.exe'
$cudaDir = Join-Path $OllamaDirectory 'lib\ollama\cuda_v13'
$cudaDll = Join-Path $cudaDir 'ggml-cuda.dll'
$model = Join-Path $ModelsDirectory 'blobs\sha256-415aad607fc297a2ad84cda238febbde295f49f17c17ad7784e2246060fb06d0'
$smi = (Get-Command nvidia-smi -CommandType Application).Source
foreach ($file in $server, $cudaDll, $model) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Required file not found: $file" }
}
$server = (Get-Item -LiteralPath $server).FullName
$cudaDir = (Get-Item -LiteralPath $cudaDir).FullName
$cudaDll = (Get-Item -LiteralPath $cudaDll).FullName
$model = (Get-Item -LiteralPath $model).FullName

$existing = @(Get-Process -Name ollama, 'llama-server' -ErrorAction SilentlyContinue)
if ($existing.Count) {
    $running = $existing | ForEach-Object { "$($_.ProcessName) (PID $($_.Id))" }
    throw "Stop the existing model processes before benchmarking: $($running -join ', ')."
}
if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
    throw "Port $Port is already in use. Choose another port with -Port."
}

$runDir = (New-Item -ItemType Directory -Path (Join-Path $LogRoot (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) -Force).FullName
$stdout = Join-Path $runDir 'server.stdout.log'
$stderr = Join-Path $runDir 'server.stderr.log'
$setupLog = Join-Path $runDir 'setup.log'
$runPath = Join-Path $runDir 'run.json'
$baseUrl = "http://${ListenAddress}:$Port"
$logVerbosity = if ($TraceBackends) { '5' } else { '4' }
$serverArgs = @('-m', ('"{0}"' -f $model), '-c', $contextLength, '-ngl', '99', '-fa', 'on',
    '-ctk', $kvType, '-ctv', $kvType, '-b', '512', '-ub', $MicroBatchSize, '-np', '1', '--no-mmap',
    '--jinja', '--host', $ListenAddress, '--port', $Port, '--log-verbosity', $logVerbosity)
$serverArgs += @('--spec-type', $Speculation)
if ($lan) { $serverArgs += @('--alias', 'qwen3.6:27b', '--no-webui') }
if ($Speculation -eq 'draft-mtp') {
    $serverArgs += @('--spec-draft-n-max', '3', '--spec-draft-backend-sampling',
        '-ctkd', 'q8_0', '-ctvd', 'q8_0')
} elseif ($Speculation -eq 'ngram-mod') {
    $serverArgs += @('--spec-ngram-mod-n-min', '1', '--spec-ngram-mod-n-max', '3', '--spec-ngram-mod-n-match', '3')
}
if ($cudaEmbeddings) {
    $serverArgs += @('--override-tensor', '^token_embd[.]weight$=CUDA0')
}
$run = [ordered]@{
    machine = $env:COMPUTERNAME
    started_at = (Get-Date).ToString('o')
    model = 'qwen3.6:27b Q4_K_M'
    base_url = $baseUrl
    lan = $lan
    context_tokens = $contextLength
    trace_backends = $TraceBackends.IsPresent
    gpu_token_embeddings_requested = $cudaEmbeddings
    kv_type = $kvType
    mtp = $Speculation -eq 'draft-mtp'
    speculation = $Speculation
    micro_batch_size = $MicroBatchSize
    executable = $server
    arguments = $serverArgs
}
$run | ConvertTo-Json | Set-Content -LiteralPath $runPath
Write-Host "Run directory: $runDir"

$proc = $null
$ready = $false
$previousPath = $env:PATH
$previousBackend = $env:GGML_BACKEND_PATH
$previousSchedulerDebug = $env:GGML_SCHED_DEBUG
$previousApiKey = $env:LLAMA_API_KEY
try {
    $os = Get-CimInstance Win32_OperatingSystem
    "Windows visible/free RAM (GiB): {0:N2}/{1:N2}" -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB) |
        Set-Content -LiteralPath $setupLog
    & $smi --query-gpu=name,driver_version,memory.total,memory.used --format=csv 2>&1 |
        Add-Content -LiteralPath $setupLog
    if ($LASTEXITCODE -ne 0) { throw 'nvidia-smi failed.' }

    $env:PATH = "$cudaDir;$previousPath"
    $env:GGML_BACKEND_PATH = $cudaDll
    $devices = @(& $server --list-devices 2>&1)
    $deviceExitCode = $LASTEXITCODE
    $devices | Add-Content -LiteralPath $setupLog
    if ($deviceExitCode -ne 0 -or ($devices -join "`n") -notmatch '(?m)^\s*CUDA0\b') {
        throw 'llama-server did not list CUDA0. Check the GPU driver and CUDA DLLs.'
    }

    if ($TraceBackends) { $env:GGML_SCHED_DEBUG = '2' }
    if ($lan) {
        # This build logs only a count for multiple entries, not the key suffix. Both entries accept the same key.
        $env:LLAMA_API_KEY = "$env:QWEN_LAN_API_KEY,$env:QWEN_LAN_API_KEY"
    }
    $proc = Start-Process -FilePath $server -ArgumentList $serverArgs -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $env:LLAMA_API_KEY = $previousApiKey
    $deadline = (Get-Date).AddSeconds($StartupTimeoutSec)
    $healthState = 'No response'
    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) { throw "llama-server exited with code $($proc.ExitCode)." }
        try {
            $health = Invoke-RestMethod "$baseUrl/health" -TimeoutSec 2 -NoProxy -Headers $headers -MaximumRedirection 0
            $healthState = $health.status
        } catch {
            if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -ne 503) { throw }
            $healthState = $_.Exception.Message
        }
        if ($healthState -eq 'ok') { break }
        Start-Sleep -Seconds 1
    }
    if ($healthState -ne 'ok') { throw "Server not ready after $StartupTimeoutSec seconds. Last health check: $healthState" }
    if (-not (Get-NetTCPConnection -LocalAddress $ListenAddress -LocalPort $Port -State Listen -OwningProcess $proc.Id -ErrorAction SilentlyContinue)) {
        throw "The responding server is not the llama-server process started by this run."
    }
    if ($lan) {
        $unauthorized = Invoke-WebRequest "$baseUrl/v1/chat/completions" -Method Post `
            -ContentType 'application/json' -Body '{}' -TimeoutSec 5 -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck
        if ($unauthorized.StatusCode -ne 401) { throw 'LAN authentication check failed: the model endpoint did not reject an unauthenticated request.' }
    }
    $props = Invoke-RestMethod "$baseUrl/props" -TimeoutSec 5 -NoProxy -Headers $headers -MaximumRedirection 0
    if ($props.default_generation_settings.n_ctx -ne $contextLength) {
        throw "Expected $contextLength context tokens; server reported $($props.default_generation_settings.n_ctx)."
    }
    $offload = Select-String -LiteralPath $stdout, $stderr -Pattern 'offloaded (\d+)/(\d+) layers to GPU' |
        Select-Object -Last 1
    if (-not $offload -or $offload.Matches[0].Groups[1].Value -ne $offload.Matches[0].Groups[2].Value -or
        [int]$offload.Matches[0].Groups[1].Value -eq 0) {
        throw 'Could not confirm all model layers are on the GPU.'
    }
    $run.server_pid = $proc.Id
    $run.gpu_offload = $offload.Line.Trim()
    $run | ConvertTo-Json | Set-Content -LiteralPath $runPath
    $ready = $true
    Write-Host "Ready: $contextLength tokens, $($run.gpu_offload) (PID $($proc.Id))."
    if ($lan) {
        Write-Host "Trusted LAN endpoint: $baseUrl"
        Write-Host 'Use copilot-remote-llama.ps1 on the desktop with this shared run directory. Do not warm the server first.'
    } else {
        $scriptName = if ($TraceBackends) { 'measure-27b-backends.ps1' } else { 'measure-27b-context.ps1' }
        $benchmark = (Join-Path $PSScriptRoot $scriptName).Replace("'", "''")
        Write-Host "Eval: & '$benchmark' -RunDirectory '$($runDir.Replace("'", "''"))'"
    }
    Write-Host "When finished: Stop-Process -Id $($proc.Id)"
} catch {
    $_.Exception.Message | Add-Content -LiteralPath $setupLog
    throw "$profile startup failed: $($_.Exception.Message) Logs: $runDir"
} finally {
    $env:PATH = $previousPath
    $env:GGML_BACKEND_PATH = $previousBackend
    $env:GGML_SCHED_DEBUG = $previousSchedulerDebug
    $env:LLAMA_API_KEY = $previousApiKey
    if (-not $ready -and $proc -and -not $proc.HasExited) { $proc.Kill() }
}

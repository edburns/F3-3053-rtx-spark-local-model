#Requires -Version 7
<#
.SYNOPSIS
    Launches the locally built GitHub Copilot CLI using the local Qwen3.6 27B
    model (served by Ollama) as its LLM, through Copilot CLI's BYOK support.

.DESCRIPTION
    Companion to start-27b-64k.ps1. This script:
      1. Checks that the Copilot CLI build exists.
      2. Makes sure an Ollama server is running. If none is, it starts one in
         the background with the tuned settings (64K context, flash attention,
         q8_0 KV cache).
      3. Checks that the model has been pulled.
      4. Preloads the model so the first Copilot turn doesn't wait ~25 seconds.
      5. Sets the COPILOT_* BYOK environment variables for this session only.
      6. Launches copilot.exe, passing through any extra arguments.

    The COPILOT_* variables are set only for this PowerShell process and the
    CLI it launches. Your other terminals are unaffected.

.PARAMETER CopilotPath
    Path to the built copilot.exe.

.PARAMETER Offline
    Set COPILOT_OFFLINE=true so the CLI never contacts GitHub's servers and
    telemetry is disabled. GitHub-backed features (/delegate, code search,
    the GitHub MCP server) won't be available.

.PARAMETER NoWarmup
    Skip preloading the model before launching the CLI.

.PARAMETER CopilotArgs
    Any remaining arguments are passed through to copilot.exe. If a pass-through
    argument starts with a dash (for example --model), put -- before the
    pass-through arguments so PowerShell doesn't try to bind them:
        copilot-local.ps1 -- --some-flag value

.EXAMPLE
    copilot-local.ps1

.EXAMPLE
    copilot-local.ps1 -Offline

.EXAMPLE
    copilot-local.ps1 help providers
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$CopilotPath = 'E:\workareas\copilot-agent-runtime-00\dist-bin\win32-arm64\copilot.exe',
    [switch]$Offline,
    [switch]$NoWarmup,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CopilotArgs
)

$ErrorActionPreference = 'Stop'

# --- Settings (keep in sync with start-27b-64k.ps1) --------------------------
$Model         = 'qwen3.6:27b'
$ContextLength = 65536
$ServerUrl     = 'http://127.0.0.1:11434'
$StartupWaitS  = 60

# --- 1. Check the Copilot CLI build ------------------------------------------
if (-not (Test-Path $CopilotPath)) {
    throw "Copilot CLI not found at $CopilotPath. Rebuild it or pass -CopilotPath."
}

# --- Locate ollama.exe -------------------------------------------------------
$ollama = (Get-Command ollama -ErrorAction SilentlyContinue).Source
if (-not $ollama) {
    $candidate = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'
    if (Test-Path $candidate) { $ollama = $candidate }
}
if (-not $ollama) {
    throw "ollama.exe not found on PATH or in $env:LOCALAPPDATA\Programs\Ollama."
}

function Test-OllamaServer {
    try {
        Invoke-RestMethod -Uri "$ServerUrl/api/version" -TimeoutSec 2 | Out-Null
        return $true
    } catch {
        return $false
    }
}

# --- 2. Make sure the server is running --------------------------------------
if (Test-OllamaServer) {
    Write-Host "Using the Ollama server already running at $ServerUrl."
    Write-Host '  It keeps the settings it was started with. To apply the tuned settings,'
    Write-Host '  run start-27b-64k.ps1 -RestartServer first.'
} else {
    # The server inherits these from this process.
    $env:OLLAMA_FLASH_ATTENTION = '1'
    $env:OLLAMA_KV_CACHE_TYPE   = 'q8_0'
    $env:OLLAMA_CONTEXT_LENGTH  = "$ContextLength"
    # Keep the model loaded longer between agent turns than the 5-minute default.
    $env:OLLAMA_KEEP_ALIVE      = '30m'

    $logDir = Join-Path $env:LOCALAPPDATA 'Ollama\logs'
    New-Item -ItemType Directory -Force $logDir | Out-Null
    $stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
    $outLog = Join-Path $logDir "serve-$stamp.out.log"
    $errLog = Join-Path $logDir "serve-$stamp.err.log"

    # No server is answering, so any llama-server still running is an orphan
    # from an earlier server and is holding memory. Stop it before loading.
    $orphans = Get-Process llama-server -ErrorAction SilentlyContinue
    if ($orphans) {
        Write-Host "Stopping $(@($orphans).Count) leftover llama-server process(es) from an earlier server..."
        $orphans | Stop-Process -Force
    }

    Write-Host 'Starting the Ollama server in the background...'
    Start-Process -FilePath $ollama -ArgumentList 'serve' `
        -WindowStyle Hidden `
        -RedirectStandardOutput $outLog `
        -RedirectStandardError  $errLog | Out-Null

    $deadline = (Get-Date).AddSeconds($StartupWaitS)
    while (-not (Test-OllamaServer)) {
        if ((Get-Date) -gt $deadline) {
            throw "The server didn't respond within $StartupWaitS seconds. Check the log: $errLog"
        }
        Start-Sleep -Milliseconds 500
    }
    Write-Host "Server is up. Log: $errLog"
}

# --- 3. Check the model is pulled --------------------------------------------
$tags = Invoke-RestMethod -Uri "$ServerUrl/api/tags" -TimeoutSec 10
if (-not ($tags.models | Where-Object { $_.name -eq $Model })) {
    throw "$Model isn't pulled. Run: ollama pull $Model"
}

# --- 4. Preload the model ----------------------------------------------------
if (-not $NoWarmup) {
    Write-Host "Loading $Model (about 25 seconds if it isn't loaded yet)..."
    $body = @{ model = $Model; keep_alive = '30m' } | ConvertTo-Json
    try {
        Invoke-RestMethod -Uri "$ServerUrl/api/generate" -Method Post `
            -ContentType 'application/json' -Body $body -TimeoutSec 300 | Out-Null
    } catch {
        throw "Loading $Model failed. If this is an out-of-memory error, close other apps and retry. Details: $($_.Exception.Message)"
    }

    $psLine = & $ollama ps | Where-Object { $_ -match [regex]::Escape($Model) } | Select-Object -First 1
    if ($psLine) {
        Write-Host "  $psLine"
        if ($psLine -notmatch '100% GPU') {
            Write-Warning 'The model is not 100% on the GPU, so expect slower responses.'
        }
        if ($psLine -notmatch "\b$ContextLength\b") {
            Write-Warning "The context isn't $ContextLength. Run start-27b-64k.ps1 -RestartServer to apply the tuned settings."
        }
    }
}

# --- 5. Configure BYOK for this session --------------------------------------
# Ollama's OpenAI-compatible API lives under /v1. Use 127.0.0.1 rather than
# localhost, since Ollama listens on IPv4 only.
$env:COPILOT_PROVIDER_BASE_URL = 'http://127.0.0.1:11434/v1'
$env:COPILOT_MODEL             = $Model
# The model isn't in Copilot's built-in catalog, so tell it the context budget.
# Prompt + output must fit in the server's context, or Ollama will truncate.
$env:COPILOT_PROVIDER_MAX_OUTPUT_TOKENS = '8192'
$env:COPILOT_PROVIDER_MAX_PROMPT_TOKENS = "$($ContextLength - 8192)"
Remove-Item Env:COPILOT_PROVIDER_TYPE    -ErrorAction SilentlyContinue  # default: openai
Remove-Item Env:COPILOT_PROVIDER_API_KEY -ErrorAction SilentlyContinue  # not needed for local Ollama
if ($Offline) {
    $env:COPILOT_OFFLINE = 'true'
} else {
    Remove-Item Env:COPILOT_OFFLINE -ErrorAction SilentlyContinue
}

# --- 6. Launch the CLI -------------------------------------------------------
Write-Host ''
Write-Host "Launching Copilot CLI with $Model at $ContextLength tokens of context$(if ($Offline) {' (offline mode)'})."
Write-Host ''

& $CopilotPath @CopilotArgs
exit $LASTEXITCODE

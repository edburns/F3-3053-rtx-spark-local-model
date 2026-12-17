#Requires -Version 7
<#
.SYNOPSIS
    Starts the Ollama server (if needed) with the tuned settings and opens an
    interactive session with Qwen3.6 27B at a 64K context.

.DESCRIPTION
    Tuned for the MSI Prestige N16 Flip AI+ (NVIDIA RTX Spark N1X, 32 GB unified
    memory). Settings validated on 2026-11-21 (see Jira F3-3045):
      - Model:            qwen3.6:27b (Q4_K_M)
      - Context:          65536 tokens (128K and 256K run out of memory)
      - Flash attention:  on
      - KV cache:         q8_0
      - Keep-alive:       30 minutes (keeps the model and its prompt cache
                          loaded between agent turns)
    Result: 100% GPU, about 23-30 tokens/s.

    If no server is listening, one is started in the background with its output
    written to a log file. If a server is already running, it is reused, but it
    keeps whatever settings it was started with. Use -RestartServer to force the
    tuned settings.

.PARAMETER Think
    Leave Qwen's thinking mode on. By default it is turned off for fast answers.
    (Inside the session, /set think and /set nothink still toggle it.)

.PARAMETER Stats
    Print timing stats (eval rate, etc.) after each answer, like --verbose.

.PARAMETER RestartServer
    Stop any running Ollama server and start a fresh one with the tuned settings.

.PARAMETER StopServerOnExit
    Stop the server when you leave the session with /bye. By default the server
    keeps running and unloads the model after 30 idle minutes.

.PARAMETER Lan
    Make the server listen on the network (0.0.0.0:11434) so other machines on
    the local subnet can use it, for example DESKTOP-OG7FHKO via
    copilot-remote.ps1. Requires the "Ollama-LAN-In-TCP" firewall rule, which
    allows only the local subnet on Private networks. Use only on trusted
    networks. If a server is already running on 127.0.0.1 only, it is restarted.
    Ollama has no authentication: anyone on the subnet can use the server.

.EXAMPLE
    start-27b-64k.ps1

.EXAMPLE
    start-27b-64k.ps1 -Think -Stats
#>
[CmdletBinding()]
param(
    [switch]$Think,
    [switch]$Stats,
    [switch]$RestartServer,
    [switch]$StopServerOnExit,
    [switch]$Lan
)

$ErrorActionPreference = 'Stop'

# --- Tuned settings ----------------------------------------------------------
$Model         = 'qwen3.6:27b'
$ContextLength = 65536
$ServerUrl     = 'http://127.0.0.1:11434'
$StartupWaitS  = 60

# Set for this process so the server we start inherits them, regardless of
# what the user-level environment variables say.
$env:OLLAMA_FLASH_ATTENTION = '1'
$env:OLLAMA_KV_CACHE_TYPE   = 'q8_0'
$env:OLLAMA_CONTEXT_LENGTH  = "$ContextLength"
# Keep the model (and its prompt cache) loaded longer than the 5-minute
# default, so agent sessions with gaps between turns don't pay the full
# prompt cost again.
$env:OLLAMA_KEEP_ALIVE      = '30m'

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

# --- With -Lan, make sure the running server (if any) listens on the network --
if ($Lan -and -not $RestartServer -and (Test-OllamaServer)) {
    $listenAddrs = Get-NetTCPConnection -LocalPort 11434 -State Listen -ErrorAction SilentlyContinue |
                   Select-Object -ExpandProperty LocalAddress
    if (-not ($listenAddrs -contains '0.0.0.0' -or $listenAddrs -contains '::')) {
        Write-Host 'The running server listens on this machine only. Restarting it with -Lan...'
        $RestartServer = $true
    }
}

# --- Optionally stop an existing server --------------------------------------
if ($RestartServer -and (Test-OllamaServer)) {
    Write-Host 'Stopping the running Ollama server...'
    # Stop the model runners too: a force-stopped ollama.exe can leave its
    # llama-server child running, holding the memory the next load needs.
    Get-Process ollama, llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
    $deadline = (Get-Date).AddSeconds(15)
    while ((Test-OllamaServer) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
    }
}

# --- Start the server if needed ----------------------------------------------
$startedServer = $false
if (Test-OllamaServer) {
    Write-Host "Reusing the Ollama server already running at $ServerUrl."
    Write-Host '  It keeps the settings it was started with. Use -RestartServer to apply the tuned settings.'
} else {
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
    # OLLAMA_HOST is set only while launching the server, so the ollama client
    # commands below still talk to 127.0.0.1.
    if ($Lan) { $env:OLLAMA_HOST = '0.0.0.0:11434' }
    Start-Process -FilePath $ollama -ArgumentList 'serve' `
        -WindowStyle Hidden `
        -RedirectStandardOutput $outLog `
        -RedirectStandardError  $errLog | Out-Null
    if ($Lan) { Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue }
    $startedServer = $true

    $deadline = (Get-Date).AddSeconds($StartupWaitS)
    while (-not (Test-OllamaServer)) {
        if ((Get-Date) -gt $deadline) {
            throw "The server didn't respond within $StartupWaitS seconds. Check the log: $errLog"
        }
        Start-Sleep -Milliseconds 500
    }
    Write-Host "Server is up. Log: $errLog"
    if ($Lan) {
        $lanIps = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
                  Select-Object -ExpandProperty IPAddress
        Write-Host "  Listening on the network. From another machine: http://$($env:COMPUTERNAME):11434 ($($lanIps -join ', '))"
        $profiles = Get-NetConnectionProfile -ErrorAction SilentlyContinue
        if ($profiles | Where-Object NetworkCategory -ne 'Private') {
            Write-Warning 'This network is not marked Private, so the firewall rule will block other machines.'
        }
    }

    # Confirm the server found the GPU through CUDA.
    Start-Sleep -Seconds 3
    $gpuLine = Select-String -Path $errLog -Pattern 'inference compute' -SimpleMatch |
               Select-Object -Last 1
    if ($gpuLine -and $gpuLine.Line -match 'library=CUDA') {
        Write-Host '  GPU check: CUDA detected.'
    } elseif ($gpuLine) {
        Write-Warning "GPU check: the server isn't using CUDA. Check: $errLog"
    } else {
        Write-Warning "GPU check: no 'inference compute' line yet. Check: $errLog"
    }
}

# --- Run the model -----------------------------------------------------------
$runArgs = @('run', $Model)
if (-not $Think) { $runArgs += '--think=false' }
if ($Stats)      { $runArgs += '--verbose' }

Write-Host ''
Write-Host "Starting $Model with a $ContextLength-token context (thinking: $(if ($Think) {'on'} else {'off'}))."
Write-Host 'The first load takes about 25 seconds. Type /bye to exit.'
Write-Host ''

& $ollama @runArgs

# --- Show what's loaded and check it against the tuned setup -----------------
Write-Host ''
Write-Host 'ollama ps:'
$psOutput = & $ollama ps
$psOutput | ForEach-Object { Write-Host "  $_" }

$modelLine = $psOutput | Where-Object { $_ -match [regex]::Escape($Model) } | Select-Object -First 1
if (-not $modelLine) {
    Write-Warning "$Model isn't listed. It may have unloaded or failed to load."
} else {
    if ($modelLine -match '100% GPU') {
        Write-Host '  Check: 100% GPU.'
    } else {
        Write-Warning 'The model is not 100% on the GPU. Part of it spilled to the CPU, so expect it to be slower.'
    }
    if ($modelLine -match "\b$ContextLength\b") {
        Write-Host "  Check: context is $ContextLength."
    } else {
        Write-Warning "The context isn't $ContextLength. The server may be running with other settings. Try -RestartServer."
    }
}

# --- Optional cleanup --------------------------------------------------------
if ($StopServerOnExit) {
    if ($startedServer -or $RestartServer) {
        Write-Host 'Stopping the Ollama server...'
    } else {
        Write-Host 'Stopping the Ollama server (it was already running when this script started)...'
    }
    Get-Process ollama, llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
}

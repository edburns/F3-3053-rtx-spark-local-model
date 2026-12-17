#Requires -Version 7
<#
.SYNOPSIS
    Launches the installed GitHub Copilot CLI on this machine using the
    Qwen3.6 27B model served by Ollama on another machine on the LAN
    (by default WIN-A5LS2VOQT67), through Copilot CLI's BYOK support.

.DESCRIPTION
    For DESKTOP-OG7FHKO. Prerequisite on the model machine:
        start-27b-64k.ps1 -Lan
    (then /bye; the server keeps running). That machine also needs the
    "Ollama-LAN-In-TCP" firewall rule, and the network must be marked Private
    on that machine.

    This script:
      1. Finds the Copilot CLI on PATH.
      2. Checks that the Ollama server on the model machine is reachable.
      3. Checks that the model has been pulled there.
      4. Preloads the model so the first Copilot turn doesn't wait ~25 seconds,
         and reports whether it's 100% on the GPU and at the expected context.
      5. Sets the COPILOT_* BYOK environment variables for this session only
         (legacy environment-variable method).
      6. Launches Copilot CLI, passing through any extra arguments.

    Note: Copilot's /model auto-discovery ignores Ollama addresses on other
    machines, so this script uses the environment variables.

.PARAMETER Server
    Name or IP address of the machine running Ollama. If the name doesn't
    resolve on the current network, pass the IP address instead.

.PARAMETER Offline
    Set COPILOT_OFFLINE=true so the CLI never contacts GitHub's servers and
    telemetry is disabled. GitHub-backed features won't be available.

.PARAMETER NoWarmup
    Skip preloading the model before launching the CLI.

.PARAMETER CopilotArgs
    Any remaining arguments are passed through to copilot. If a pass-through
    argument starts with a dash (for example -p), put -- before the
    pass-through arguments so PowerShell doesn't try to bind them:
        copilot-remote.ps1 -- -p "Explain unified memory."

.EXAMPLE
    copilot-remote.ps1

.EXAMPLE
    copilot-remote.ps1 -Offline

.EXAMPLE
    copilot-remote.ps1 -Server 10.0.0.53
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Server = 'WIN-A5LS2VOQT67',
    [switch]$Offline,
    [switch]$NoWarmup,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CopilotArgs
)

$ErrorActionPreference = 'Stop'

# --- Settings (keep in sync with start-27b-64k.ps1 on the model machine) ----
$Model           = 'qwen3.6:27b'
$ContextLength   = 65536
$MaxOutputTokens = 8192
$ServerUrl       = "http://$($Server):11434"

# --- 1. Find the Copilot CLI -------------------------------------------------
$copilot = (Get-Command copilot -ErrorAction SilentlyContinue).Source
if (-not $copilot) {
    throw 'Copilot CLI (copilot) not found on PATH.'
}

# --- 2. Check the server is reachable ----------------------------------------
try {
    $version = Invoke-RestMethod -Uri "$ServerUrl/api/version" -TimeoutSec 5
} catch {
    throw @"
Can't reach the Ollama server at $ServerUrl.
  - On $($Server): run start-27b-64k.ps1 -Lan, then /bye.
  - On $($Server): make sure this network is marked Private (Get-NetConnectionProfile).
  - If the name doesn't resolve on this network, use -Server <IP address>.
Details: $($_.Exception.Message)
"@
}
Write-Host "Connected to Ollama $($version.version) at $ServerUrl."

# --- 3. Check the model is pulled --------------------------------------------
$tags = Invoke-RestMethod -Uri "$ServerUrl/api/tags" -TimeoutSec 10
if (-not ($tags.models | Where-Object { $_.name -eq $Model })) {
    throw "$Model isn't pulled on $Server. On that machine, run: ollama pull $Model"
}

# --- 4. Preload the model and check how it loaded -----------------------------
if (-not $NoWarmup) {
    Write-Host "Loading $Model on $Server (about 25 seconds if it isn't loaded yet)..."
    $body = @{ model = $Model; keep_alive = '30m' } | ConvertTo-Json
    try {
        Invoke-RestMethod -Uri "$ServerUrl/api/generate" -Method Post `
            -ContentType 'application/json' -Body $body -TimeoutSec 300 | Out-Null
    } catch {
        throw "Loading $Model failed. If this is an out-of-memory error, close apps on $Server and retry. Details: $($_.Exception.Message)"
    }

    $running = (Invoke-RestMethod -Uri "$ServerUrl/api/ps" -TimeoutSec 10).models |
               Where-Object { $_.name -eq $Model } | Select-Object -First 1
    if ($running) {
        $gpuPct = if ($running.size -gt 0) { [math]::Round(100 * $running.size_vram / $running.size) } else { 0 }
        $ctx    = $running.context_length
        Write-Host ("  Loaded: {0:N1} GB, {1}% GPU{2}" -f ($running.size / 1GB), $gpuPct, $(if ($ctx) { ", context $ctx" } else { '' }))
        if ($gpuPct -lt 100) {
            Write-Warning 'The model is not 100% on the GPU, so expect slower responses.'
        }
        if ($ctx -and $ctx -ne $ContextLength) {
            Write-Warning "The context is $ctx, not $ContextLength. On $Server, run start-27b-64k.ps1 -Lan -RestartServer."
        }
    }
}

# --- 5. Configure BYOK for this session --------------------------------------
$env:COPILOT_PROVIDER_BASE_URL          = "$ServerUrl/v1"
$env:COPILOT_MODEL                      = $Model
$env:COPILOT_PROVIDER_MAX_OUTPUT_TOKENS = "$MaxOutputTokens"
$env:COPILOT_PROVIDER_MAX_PROMPT_TOKENS = "$($ContextLength - $MaxOutputTokens)"
Remove-Item Env:COPILOT_PROVIDER_TYPE    -ErrorAction SilentlyContinue  # default: openai
Remove-Item Env:COPILOT_PROVIDER_API_KEY -ErrorAction SilentlyContinue  # not needed for Ollama
if ($Offline) {
    $env:COPILOT_OFFLINE = 'true'
} else {
    Remove-Item Env:COPILOT_OFFLINE -ErrorAction SilentlyContinue
}

# --- 6. Launch the CLI -------------------------------------------------------
Write-Host ''
Write-Host "Launching Copilot CLI with $Model on $Server at $ContextLength tokens of context$(if ($Offline) {' (offline mode)'})."
Write-Host ''

& $copilot @CopilotArgs
exit $LASTEXITCODE

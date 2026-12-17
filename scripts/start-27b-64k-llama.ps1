#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 64K llama.cpp profile with q8_0 KV, CUDA embeddings, and MTP.
.DESCRIPTION
    This matches the 128K profile with -GpuTokenEmbeddings, except for the context size.
    Run on the RTX Spark with the previous server stopped. Use -TraceBackends
    for the GPU-only diagnostic, then restart without tracing for throughput.
.PARAMETER Lan
    Check that OpenSSH Server is listening and print the client tunnel command.
    llama-server stays on loopback; SSH handles LAN authentication and encryption.
#>
[CmdletBinding()]
param(
    [string]$OllamaDirectory,
    [string]$ModelsDirectory,
    [string]$LogRoot,
    [ValidateRange(1, 65535)][int]$Port,
    [ValidateRange(10, 900)][int]$StartupTimeoutSec,
    [switch]$TraceBackends,
    [switch]$Lan,
    [ValidateRange(1, 65535)][int]$SshPort = 22
)

if ($Lan) {
    if ($TraceBackends) { throw 'Use an untraced server for the Copilot LAN measurements.' }
    $sshd = Get-Service -Name sshd -ErrorAction SilentlyContinue
    if (-not $sshd -or $sshd.Status -ne 'Running') {
        throw 'OpenSSH Server must be running on the Spark before starting a LAN run.'
    }
    $sshdProcess = @(Get-Process -Name sshd -ErrorAction SilentlyContinue)
    if (-not (Get-NetTCPConnection -LocalPort $SshPort -State Listen -ErrorAction SilentlyContinue |
        Where-Object { $_.OwningProcess -in $sshdProcess.Id -and $_.LocalAddress -notin '127.0.0.1', '::1' })) {
        throw "OpenSSH Server is not listening on a LAN address at port $SshPort."
    }
}

$launchArgs = @{} + $PSBoundParameters
$launchArgs.Remove('Lan')
$launchArgs.Remove('SshPort')
if ($Lan) { $launchArgs.ModelAlias = 'qwen3.6:27b' }
& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 65536 @launchArgs
if ($Lan) {
    $modelPort = if ($PSBoundParameters.ContainsKey('Port')) { $Port } else { 8080 }
    Write-Host "On the desktop, keep this tunnel open in a separate terminal:"
    Write-Host "  ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:18080:127.0.0.1:${modelPort} -p $SshPort $env:USERNAME@$env:COMPUTERNAME"
    Write-Host 'Use copilot-remote-llama.ps1 with the run directory above (C:\ on Spark is W:\ on the desktop).'
    Write-Host 'Do not run the synthetic Eval first: it would warm the prompt cache.'
}

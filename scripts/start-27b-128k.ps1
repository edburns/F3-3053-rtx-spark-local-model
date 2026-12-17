#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 128K profile with q8_0 KV and MTP.
.PARAMETER Lan
    Serve authenticated HTTP on a trusted LAN only, with CUDA token embeddings.
    Supply -ListenAddress and load the shared key into QWEN_LAN_API_KEY first.
#>
[CmdletBinding()]
param(
    [string]$OllamaDirectory,
    [string]$ModelsDirectory,
    [string]$LogRoot,
    [ValidateRange(1, 65535)][int]$Port,
    [ValidateRange(10, 900)][int]$StartupTimeoutSec,
    [switch]$TraceBackends,
    [switch]$GpuTokenEmbeddings,
    [switch]$Lan,
    [string]$ListenAddress
)

$launchArgs = @{} + $PSBoundParameters
$launchArgs.Remove('Lan')
if ($Lan) {
    if ($TraceBackends) { throw 'Use an untraced server for the Copilot LAN measurements.' }
    if (-not $ListenAddress -or $ListenAddress -eq '127.0.0.1') { throw 'Pass the Spark LAN IPv4 address with -ListenAddress.' }
    $launchArgs.GpuTokenEmbeddings = $true
} elseif ($PSBoundParameters.ContainsKey('ListenAddress')) {
    throw '-ListenAddress requires -Lan.'
}

& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 131072 @launchArgs

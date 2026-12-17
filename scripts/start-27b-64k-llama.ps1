#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 64K llama.cpp profile with q8_0 KV, CUDA embeddings, and MTP.
.DESCRIPTION
    This matches the 128K profile with -GpuTokenEmbeddings, except for the context size.
    Run on the RTX Spark with the previous server stopped. Use -TraceBackends
    for the GPU-only diagnostic, then restart without tracing for throughput.
.PARAMETER Lan
    Serve authenticated HTTP on a trusted LAN only. Supply -ListenAddress
    and load the shared key into QWEN_LAN_API_KEY before running.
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
    [string]$ListenAddress
)

if ($Lan) {
    if ($TraceBackends) { throw 'Use an untraced server for the Copilot LAN measurements.' }
    if (-not $ListenAddress -or $ListenAddress -eq '127.0.0.1') { throw 'Pass the Spark LAN IPv4 address with -ListenAddress.' }
} elseif ($PSBoundParameters.ContainsKey('ListenAddress')) {
    throw '-ListenAddress requires -Lan.'
}

$launchArgs = @{} + $PSBoundParameters
$launchArgs.Remove('Lan')
& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 65536 @launchArgs

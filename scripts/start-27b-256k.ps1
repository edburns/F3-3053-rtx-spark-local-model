#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 256K profile with q4_0 KV, CUDA embeddings, and no MTP.
.DESCRIPTION
    Run on the RTX Spark on wall power, with the 128K server stopped.
    Use -TraceBackends for the GPU-only diagnostic, then restart without
    tracing for throughput and long-context retrieval measurements.
#>
[CmdletBinding()]
param(
    [string]$OllamaDirectory,
    [string]$ModelsDirectory,
    [string]$LogRoot,
    [ValidateRange(1, 65535)][int]$Port,
    [ValidateRange(10, 900)][int]$StartupTimeoutSec,
    [switch]$TraceBackends
)

& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 262144 @PSBoundParameters

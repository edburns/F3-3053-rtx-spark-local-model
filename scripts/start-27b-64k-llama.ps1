#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 64K llama.cpp profile with q8_0 KV, CUDA embeddings, and MTP.
.DESCRIPTION
    This matches the 128K profile with -GpuTokenEmbeddings, except for the context size.
    Run on the RTX Spark with the previous server stopped. Use -TraceBackends
    for the GPU-only diagnostic, then restart without tracing for throughput.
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

& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 65536 @PSBoundParameters

#Requires -Version 7
<#
.SYNOPSIS
    Starts the Qwen3.6 27B 128K profile with q8_0 KV and MTP.
#>
[CmdletBinding()]
param(
    [string]$OllamaDirectory,
    [string]$ModelsDirectory,
    [string]$LogRoot,
    [ValidateRange(1, 65535)][int]$Port,
    [ValidateRange(10, 900)][int]$StartupTimeoutSec,
    [switch]$TraceBackends,
    [switch]$GpuTokenEmbeddings
)

& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 131072 @PSBoundParameters

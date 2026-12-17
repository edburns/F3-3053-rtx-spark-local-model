#Requires -Version 7
<#
.SYNOPSIS
    Tests whether MTP fits at 256K with a smaller micro-batch.
.DESCRIPTION
    Keeps the baseline's q4_0 main KV and CUDA embeddings. Defaults to a
    micro-batch of 128 and uses q8_0 for both sides of the MTP draft KV.
    Try -MicroBatchSize 64 after an out-of-memory failure. Use -NoMtp to
    compare with MTP off at the same micro-batch size.
#>
[CmdletBinding()]
param(
    [ValidateSet(64, 128, 256)][int]$MicroBatchSize = 128,
    [switch]$NoMtp,
    [switch]$TraceBackends
)

& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 262144 `
    -MicroBatchSize $MicroBatchSize -EnableMtp:(-not $NoMtp) -TraceBackends:$TraceBackends

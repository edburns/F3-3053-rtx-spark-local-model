#Requires -Version 7
<#
.SYNOPSIS
    Tests speculative decoding strategies at 256K.
.DESCRIPTION
    Keeps the baseline's q4_0 main KV and CUDA embeddings. Defaults to a
    micro-batch of 128 and uses q8_0 for both sides of the MTP draft KV.
    Use -Ngram to propose tokens from matching prefixes without a draft
    model context, or -NoMtp to disable speculation for comparison.
#>
[CmdletBinding(DefaultParameterSetName = 'Mtp')]
param(
    [ValidateSet(64, 128, 256)][int]$MicroBatchSize = 128,
    [Parameter(ParameterSetName = 'NoMtp')][switch]$NoMtp,
    [Parameter(ParameterSetName = 'Ngram')][switch]$Ngram,
    [switch]$TraceBackends
)

$speculation = if ($Ngram) { 'ngram-mod' } elseif ($NoMtp) { 'none' } else { 'draft-mtp' }
& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 262144 `
    -MicroBatchSize $MicroBatchSize -Speculation $speculation -TraceBackends:$TraceBackends

#Requires -Version 7
<#
.SYNOPSIS
    Tests speculative decoding strategies at 256K.
.DESCRIPTION
    Keeps the baseline's q4_0 main KV and CUDA embeddings. Defaults to a
    micro-batch of 128 and uses q8_0 for both sides of the MTP draft KV.
    Use -Ngram to propose tokens from matching prefixes without a draft
    model context, or -NoMtp to disable speculation for comparison.
.PARAMETER Lan
    Serve the n-gram experiment over authenticated HTTP on a trusted LAN only.
    Use -Ngram -MicroBatchSize 256, supply -ListenAddress, and load QWEN_LAN_API_KEY.
#>
[CmdletBinding(DefaultParameterSetName = 'Mtp')]
param(
    [ValidateSet(64, 128, 256)][int]$MicroBatchSize = 128,
    [Parameter(ParameterSetName = 'NoMtp')][switch]$NoMtp,
    [Parameter(ParameterSetName = 'Ngram')][switch]$Ngram,
    [switch]$TraceBackends,
    [switch]$Lan,
    [string]$ListenAddress
)

$launchArgs = @{}
if ($Lan) {
    if (-not $Ngram -or $MicroBatchSize -ne 256 -or $TraceBackends) {
        throw 'Use -Ngram -MicroBatchSize 256 without -TraceBackends for the Copilot LAN experiment.'
    }
    if (-not $ListenAddress -or $ListenAddress -eq '127.0.0.1') { throw 'Pass the Spark LAN IPv4 address with -ListenAddress.' }
    $launchArgs.ListenAddress = $ListenAddress
} elseif ($PSBoundParameters.ContainsKey('ListenAddress')) {
    throw '-ListenAddress requires -Lan.'
}

$speculation = if ($Ngram) { 'ngram-mod' } elseif ($NoMtp) { 'none' } else { 'draft-mtp' }
& (Join-Path $PSScriptRoot 'start-27b-server.ps1') -ContextLength 262144 `
    -MicroBatchSize $MicroBatchSize -Speculation $speculation -TraceBackends:$TraceBackends @launchArgs

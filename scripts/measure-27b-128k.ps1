#Requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunDirectory,
    [ValidateRange(1, 20)][int]$Trials = 3,
    [switch]$SkipLong
)

& (Join-Path $PSScriptRoot 'measure-27b-context.ps1') @PSBoundParameters

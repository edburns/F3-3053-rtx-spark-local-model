#Requires -Version 7

$ErrorActionPreference = 'Stop'
$key = Read-Host 'Paste the shared QWEN_LAN_API_KEY, then press Enter' -MaskInput
if ($key -cnotmatch '\A[A-Za-z0-9_-]{24,128}\z') {
    throw 'The key must contain 24-128 letters, digits, hyphens, or underscores. No changes were made.'
}

[Environment]::SetEnvironmentVariable('QWEN_LAN_API_KEY', $key, 'User')
$env:QWEN_LAN_API_KEY = $key
Write-Host 'QWEN_LAN_API_KEY is set for this PowerShell session and saved for your Windows user.'

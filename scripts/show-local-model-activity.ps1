#Requires -Version 7
<#
.SYNOPSIS
    Live view of requests to the local Ollama server, one line per request,
    combining the timing data from both server logs.

.DESCRIPTION
    For WIN-A5LS2VOQT67. Reads the logs written by start-27b-64k.ps1 and
    copilot-local.ps1 (%LOCALAPPDATA%\Ollama\logs\serve-*.out.log / .err.log)
    and shows, for each model request:

      Time      when the request finished
      Client    "local" (this machine) or the remote address, for example
                DESKTOP-OG7FHKO's 10.0.0.127 in -Lan mode
      Status    HTTP status (404 usually means a wrong base URL)
      Total     total request time, as the server measured it
      New tok   prompt tokens processed for this request
      Cached    prompt tokens reused from the cache (blank = full prefill)
      Prefill   time spent reading the prompt
      Gen tok   tokens generated
      Gen t/s   generation speed

    Warnings, errors, and out-of-memory messages from the server are shown as
    they happen. If the server restarts (new log files), the view follows the
    new logs automatically. Press Ctrl+C to stop.

.PARAMETER History
    Also show the requests already in the current logs, not just new ones.

.PARAMETER AllRequests
    Also show housekeeping requests (/api/version, /api/tags, /api/ps, and
    others), not just model requests.

.PARAMETER ResolveNames
    Show remote clients by host name instead of IP address, where DNS allows.

.PARAMETER PollMs
    How often to check the logs, in milliseconds.

.EXAMPLE
    show-local-model-activity.ps1

.EXAMPLE
    show-local-model-activity.ps1 -History -ResolveNames
#>
[CmdletBinding()]
param(
    [switch]$History,
    [switch]$AllRequests,
    [switch]$ResolveNames,
    [int]$PollMs = 500
)

$ErrorActionPreference = 'Stop'
$logDir = Join-Path $env:LOCALAPPDATA 'Ollama\logs'

# --- Log patterns ------------------------------------------------------------
# .out.log:  [GIN] 2026/11/28 - 13:49:59 | 200 |  47.79s |  10.0.0.127 | POST  "/v1/chat/completions"
$reGin     = '^\[GIN\]\s+\S+\s+-\s+(\S+)\s*\|\s*(\d+)\s*\|\s*(\S+)\s*\|\s*(\S+)\s*\|\s*(\w+)\s+"([^"]+)"'
# .err.log:  prompt eval time = 42363.17 ms / 27961 tokens ( ... 660.03 tokens per second)
$rePrompt  = 'prompt eval time =\s*([\d.]+) ms /\s*(\d+) tokens.*?([\d.]+) tokens per second'
# .err.log:         eval time =  4476.59 ms /   109 tokens ( ...  24.35 tokens per second)
$reEval    = '(?<!prompt )eval time =\s*([\d.]+) ms /\s*(\d+) tokens.*?([\d.]+) tokens per second'
# .err.log:  restored context checkpoint (... n_past = 22425, ...)
$reCached  = 'restored context checkpoint.*?n_past = (\d+)'
# .err.log:  anything worth surfacing as it happens
$reEvent   = 'level=(ERROR|WARN)|out of memory|cudaMalloc failed|failed to allocate'
$reModelPath = '^/v1/chat/completions|^/v1/completions|^/api/chat|^/api/generate'

# --- Helpers -----------------------------------------------------------------
function Get-LatestLogPair {
    $err = Get-ChildItem $logDir -Filter 'serve-*.err.log' -ErrorAction SilentlyContinue |
           Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $err) { return $null }
    [pscustomobject]@{
        Name = $err.Name -replace '\.err\.log$', ''
        Err  = $err.FullName
        Out  = $err.FullName -replace '\.err\.log$', '.out.log'
    }
}

function New-Tail([string]$Path, [bool]$FromStart) {
    $offset = 0
    if (-not $FromStart -and (Test-Path $Path)) { $offset = (Get-Item $Path).Length }
    @{ Path = $Path; Offset = [long]$offset; Partial = '' }
}

# Returns complete new lines since the last call. The server keeps the files
# open, so they're opened with sharing allowed.
function Read-NewLines($Tail) {
    if (-not (Test-Path $Tail.Path)) { return @() }
    $fs = [System.IO.File]::Open($Tail.Path, 'Open', 'Read', 'ReadWrite, Delete')
    try {
        if ($fs.Length -lt $Tail.Offset) { $Tail.Offset = 0 }   # file was truncated
        if ($fs.Length -eq $Tail.Offset) { return @() }
        [void]$fs.Seek($Tail.Offset, 'Begin')
        $reader = New-Object System.IO.StreamReader($fs)
        $text = $reader.ReadToEnd()
        $Tail.Offset = $fs.Length
    } finally {
        $fs.Dispose()
    }
    $parts = ($Tail.Partial + $text) -split "`r?`n"
    $Tail.Partial = $parts[-1]                 # keep any unfinished last line
    if ($parts.Count -le 1) { return @() }
    return $parts[0..($parts.Count - 2)]
}

$nameCache = @{}
function Format-Client([string]$Ip) {
    if ($Ip -in '127.0.0.1', '::1') { return 'local' }
    if (-not $ResolveNames) { return $Ip }
    if (-not $nameCache.ContainsKey($Ip)) {
        try   { $nameCache[$Ip] = ([System.Net.Dns]::GetHostEntry($Ip).HostName -split '\.')[0] }
        catch { $nameCache[$Ip] = $Ip }
    }
    return $nameCache[$Ip]
}

function Format-Duration([string]$Gin) {
    # Gin durations look like 47.7969648s, 324.14ms, 1m3.24s, 512µs
    if ($Gin -match '^([\d.]+)s$')  { return '{0:N1} s' -f [double]$Matches[1] }
    if ($Gin -match '^([\d.]+)ms$') { return '{0:N0} ms' -f [double]$Matches[1] }
    return $Gin
}

function New-Pending { @{ Cached = $null; NewTok = $null; PrefillMs = $null; GenTok = $null; GenTps = $null } }

$rowFormat = '{0,-8}  {1,-15} {2,6}  {3,9}  {4,8}  {5,8}  {6,9}  {7,7}  {8,7}'
function Write-Header {
    Write-Host ($rowFormat -f 'Time', 'Client', 'Status', 'Total', 'New tok', 'Cached', 'Prefill', 'Gen tok', 'Gen t/s')
    Write-Host ($rowFormat -f '--------', '---------------', '------', '---------', '--------', '--------', '---------', '-------', '-------')
}

# --- Start -------------------------------------------------------------------
$pair = Get-LatestLogPair
if (-not $pair) {
    throw "No server logs found in $logDir. Start the server with start-27b-64k.ps1 first."
}

Write-Host "Watching $($pair.Name) in $logDir"
Write-Host "Showing $(if ($AllRequests) {'all requests'} else {'model requests'})$(if ($History) {', including earlier ones'}). Press Ctrl+C to stop."
Write-Host ''
Write-Header

$errTail = New-Tail $pair.Err $History.IsPresent
$outTail = New-Tail $pair.Out $History.IsPresent
$pending = New-Pending
$lastLogCheck = Get-Date

while ($true) {
    # Follow a server restart: newer log files mean a new server.
    if (((Get-Date) - $lastLogCheck).TotalSeconds -ge 2) {
        $lastLogCheck = Get-Date
        $latest = Get-LatestLogPair
        if ($latest -and $latest.Err -ne $pair.Err) {
            $pair = $latest
            Write-Host ''
            Write-Host "Server restarted. Now watching $($pair.Name)." -ForegroundColor Cyan
            Write-Header
            $errTail = New-Tail $pair.Err $true
            $outTail = New-Tail $pair.Out $true
            $pending = New-Pending
        }
    }

    # Timing details arrive in the .err.log before the request finishes.
    foreach ($line in Read-NewLines $errTail) {
        if ($line -match $reCached) {
            $pending.Cached = [int]$Matches[1]
        } elseif ($line -match $rePrompt) {
            $pending.PrefillMs = [double]$Matches[1]
            $pending.NewTok    = [int]$Matches[2]
        } elseif ($line -match $reEval) {
            $pending.GenTok = [int]$Matches[2]
            $pending.GenTps = [double]$Matches[3]
        } elseif ($line -match $reEvent) {
            $color = if ($line -match 'level=WARN') { 'Yellow' } else { 'Red' }
            Write-Host "  ! $($line.Trim())" -ForegroundColor $color
        }
    }

    # The request line arrives in the .out.log when the request finishes.
    foreach ($line in Read-NewLines $outTail) {
        if ($line -notmatch $reGin) { continue }
        $time, $status, $dur, $ip, $method, $path = $Matches[1..6]
        $isModel = $path -match $reModelPath
        if (-not $isModel -and -not $AllRequests) { continue }

        $row = $rowFormat -f `
            $time,
            (Format-Client $ip),
            $status,
            (Format-Duration $dur),
            $(if ($isModel -and $null -ne $pending.NewTok) { '{0:N0}' -f $pending.NewTok } else { '' }),
            $(if ($isModel -and $null -ne $pending.Cached) { '{0:N0}' -f $pending.Cached } else { '' }),
            $(if ($isModel -and $null -ne $pending.PrefillMs) { '{0:N1} s' -f ($pending.PrefillMs / 1000) } else { '' }),
            $(if ($isModel -and $null -ne $pending.GenTok) { $pending.GenTok } else { '' }),
            $(if ($isModel -and $null -ne $pending.GenTps) { '{0:N1}' -f $pending.GenTps } else { '' })

        $color = if ([int]$status -ge 400) { 'Red' } elseif (-not $isModel) { 'DarkGray' } else { 'Gray' }
        Write-Host $row -ForegroundColor $color
        if (-not $isModel) { continue }
        if ($path -notmatch '^/api/generate' -or $null -ne $pending.NewTok) { $pending = New-Pending }
    }

    Start-Sleep -Milliseconds $PollMs
}

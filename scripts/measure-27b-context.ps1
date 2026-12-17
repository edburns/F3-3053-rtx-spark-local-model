#Requires -Version 7
<#
.SYNOPSIS
    Measures prompt processing and generation on a 64K, 128K, or 256K server.
.DESCRIPTION
    Use the run directory printed by the launcher. The script runs an
    unmeasured warmup, three identical generation trials by default, and a
    retrieval test with a prompt longer than half the context. It writes one JSON record
    per result to a timestamped file in the same directory.
.EXAMPLE
    .\scripts\measure-27b-context.ps1 -RunDirectory 'C:\path\to\run'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunDirectory,
    [ValidateRange(1, 20)][int]$Trials = 3,
    [switch]$SkipLong
)

$ErrorActionPreference = 'Stop'
$run = Get-Content -LiteralPath (Join-Path $RunDirectory 'run.json') -Raw | ConvertFrom-Json
$baseUrl = $run.base_url
if ($baseUrl -notmatch '^http://127\.0\.0\.1:\d+$' -or $run.context_tokens -notin 65536, 131072, 262144 -or
    $run.machine -ne $env:COMPUTERNAME -or -not $run.server_pid -or $run.trace_backends) {
    throw 'Use the run directory from a successful untraced llama.cpp launch on this machine.'
}
$profile = '{0}K' -f ($run.context_tokens / 1024)
$lineCount, $minLongTokens, $maxLongTokens = switch ($run.context_tokens) {
    65536  { 1500, 40000, 62500 }
    131072 { 3000, 75000, 125000 }
    262144 { 6100, 190000, 250000 }
}
$resultPath = Join-Path $RunDirectory ("benchmark-{0}.jsonl" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))

function Write-Result($Result) {
    $Result | ConvertTo-Json -Compress | Add-Content -LiteralPath $resultPath
}

function Invoke-Completion([string]$Prompt, [int]$MaxTokens) {
    $body = @{
        messages = @(@{ role = 'user'; content = $Prompt })
        max_tokens = $MaxTokens
        temperature = 0
        seed = 42
        cache_prompt = $false
        chat_template_kwargs = @{ enable_thinking = $false }
    } | ConvertTo-Json -Depth 5 -Compress
    Invoke-RestMethod "$baseUrl/v1/chat/completions" -Method Post -ContentType 'application/json' `
        -Body $body -TimeoutSec 1200
}

function Measure-Completion([string]$Name, [string]$Prompt, [int]$MaxTokens, [int]$Trial = 1, [string]$ExpectedAnswer) {
    $response = Invoke-Completion $Prompt $MaxTokens
    $t = $response.timings
    if ($t.prompt_n -le 0 -or $t.prompt_per_second -le 0 -or $t.predicted_n -le 0 -or $t.predicted_per_second -le 0) {
        throw "$Name trial $Trial did not return usable llama-server timings."
    }
    $result = [ordered]@{
        workload = $Name
        trial = $Trial
        context_tokens = $run.context_tokens
        prompt_tokens = $response.usage.prompt_tokens
        prefill_tokens = $t.prompt_n
        prefill_tps = $t.prompt_per_second
        generated_tokens = $t.predicted_n
        generation_tps = $t.predicted_per_second
        draft_tokens = $t.draft_n
        accepted_draft_tokens = $t.draft_n_accepted
        finish_reason = $response.choices[0].finish_reason
    }
    if ($ExpectedAnswer) {
        $result.answer = ([string]$response.choices[0].message.content).Trim()
        $result.retrieved = $result.answer -ceq $ExpectedAnswer
    }
    Write-Result $result
    Write-Host ('{0} [{1}]: prefill {2:N1} tok/s ({3} tokens), generation {4:N1} tok/s ({5} tokens)' -f
        $Name, $Trial, $t.prompt_per_second, $t.prompt_n, $t.predicted_per_second, $t.predicted_n)
    return $result
}

Write-Host "Benchmark results: $resultPath"
try {
    $port = ([uri]$baseUrl).Port
    if (-not (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -OwningProcess $run.server_pid -ErrorAction SilentlyContinue)) {
        throw 'The server for this run is no longer listening.'
    }
    $props = Invoke-RestMethod "$baseUrl/props" -TimeoutSec 5
    if ($props.default_generation_settings.n_ctx -ne $run.context_tokens) {
        throw "The server no longer reports $($run.context_tokens) context tokens."
    }
    Invoke-Completion 'Answer with one word: ready.' 16 | Out-Null
    $rates = for ($i = 1; $i -le $Trials; $i++) {
        $result = Measure-Completion 'generation' 'Explain how a KV cache works during transformer inference in about 400 words.' 256 $i
        $result.generation_tps
    }

    $orderedRates = @($rates | Sort-Object)
    $mid = [int][Math]::Floor($orderedRates.Count / 2)
    $median = if ($orderedRates.Count % 2) { $orderedRates[$mid] } else { ($orderedRates[$mid - 1] + $orderedRates[$mid]) / 2 }
    Write-Result @{ workload = 'generation_summary'; trials = $Trials; median_generation_tps = $median }
    Write-Host ('Median generation: {0:N1} tok/s' -f $median)

    if (-not $SkipLong) {
        $code = 'ORCHID-MAPLE-7319'
        $filler = (1..$lineCount | ForEach-Object {
            "Line $_ : The quick brown fox jumps over the lazy dog while the compiler optimizes loop $_ and the scheduler balances thread $_."
        }) -join "`n"
        $longPrompt = "The archive verification code is $code.`n`n$filler`n`nReturn only the archive verification code from the first line."
        $tokenizeBody = @{ content = $longPrompt } | ConvertTo-Json -Compress
        $rawTokens = (Invoke-RestMethod "$baseUrl/tokenize" -Method Post -ContentType 'application/json' `
            -Body $tokenizeBody -TimeoutSec 60).tokens.Count
        if ($rawTokens -lt $minLongTokens -or $rawTokens -gt $maxLongTokens) {
            throw "Long stimulus tokenized to $rawTokens tokens; expected between $minLongTokens and $maxLongTokens."
        }
        $long = Measure-Completion 'long_retrieval' $longPrompt 64 -ExpectedAnswer $code
        if ($long.prefill_tokens -lt $rawTokens -or -not $long.retrieved) {
            throw "Long-context check failed: $($long.prefill_tokens) prefilled for $rawTokens raw tokens; exact retrieval: $($long.retrieved)."
        }
        Write-Host "Long-context check passed ($($long.prefill_tokens) prompt tokens processed)."
    }
} catch {
    Write-Result @{ status = 'failed'; error = $_.Exception.Message }
    throw "$profile benchmark failed: $($_.Exception.Message) Results: $resultPath"
}

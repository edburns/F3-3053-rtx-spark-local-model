#Requires -Version 7
# Starts llama-server with the given extra args, waits for ready (or OOM), runs speed tests, and stops it.
param(
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][int]$Ctx,
    [string[]]$Extra = @(),
    [switch]$KeepRunning,
    [switch]$SkipLong
)
$ErrorActionPreference = 'Stop'
$lib   = 'C:\Users\edburns\AppData\Local\Programs\Ollama\lib\ollama'
$model = 'C:\Users\edburns\.ollama\models\blobs\sha256-415aad607fc297a2ad84cda238febbde295f49f17c17ad7784e2246060fb06d0'
$env:PATH = "$lib\cuda_v13;" + $env:PATH
$env:GGML_BACKEND_PATH = "$lib\cuda_v13\ggml-cuda.dll"
Get-Process llama-server -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.Id -Force }
Start-Sleep 2
$log = "$env:TEMP\ls-$Name.log"
$args = @('-m', $model, '-c', $Ctx, '-ngl', '99', '-fa', 'on', '-np', '1', '--no-mmap',
          '--jinja', '--host', '127.0.0.1', '--port', '8080', '--log-verbosity', '4') + $Extra
"Free RAM GB before: {0:N2}" -f ((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB)
$proc = Start-Process -FilePath "$lib\llama-server.exe" -ArgumentList $args -WindowStyle Hidden `
        -RedirectStandardError $log -RedirectStandardOutput "$log.out" -PassThru
$deadline = (Get-Date).AddSeconds(180); $ok = $false
while ((Get-Date) -lt $deadline -and -not $proc.HasExited) {
    try { if ((Invoke-RestMethod http://127.0.0.1:8080/health -TimeoutSec 3).status -eq 'ok') { $ok = $true; break } } catch {}
    Start-Sleep 3
}
Select-String -Path $log -Pattern 'KV buffer size|RS buffer size|CUDA0 compute buffer|graph splits|out of memory|error' |
    ForEach-Object { $_.Line }
if (-not $ok) { "RESULT $Name : FAILED TO LOAD (exited=$($proc.HasExited))"; Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue; return }
"n_ctx: $((Invoke-RestMethod http://127.0.0.1:8080/props).default_generation_settings.n_ctx)"

function T($content, $max) {
    $body = @{ messages = @(@{ role = 'user'; content = $content }); max_tokens = $max
               chat_template_kwargs = @{ enable_thinking = $false } } | ConvertTo-Json -Depth 5
    $r = Invoke-RestMethod http://127.0.0.1:8080/v1/chat/completions -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 1200
    '  prompt_n={0,6}  prompt_tps={1,7:N1}  pred_n={2,4}  gen_tps={3,5:N1}  draft={4}/{5}' -f `
        $r.timings.prompt_n, $r.timings.prompt_per_second, $r.timings.predicted_n, $r.timings.predicted_per_second,
        $r.timings.draft_n_accepted, $r.timings.draft_n
}
try {
    T 'Explain unified memory in two sentences.' 200
    T 'Write a 300-word explanation of how a KV cache works in transformer inference.' 500
    if (-not $SkipLong) {
        $long = (1..400 | ForEach-Object { "Line $_ : The quick brown fox jumps over the lazy dog while the compiler optimizes loop $_ and the scheduler balances thread $_." }) -join "`n"
        T ($long + "`n`nWhat is the loop number on line 237? Answer in one sentence.") 100
    }
    nvidia-smi --query-gpu=memory.used --format=csv,noheader
    "RESULT $Name : OK"
} catch {
    "RESULT $Name : REQUEST FAILED: $($_.Exception.Message)"
    Get-Content $log -Tail 5
}
if (-not $KeepRunning) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }

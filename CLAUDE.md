# F3-3053 project handoff

## 1. Purpose

Run Qwen3.6 27B locally on the RTX Spark and use it from a separate GitHub Copilot CLI BYOK session on the Windows desktop. The original work is done: reproducible 64K, 128K, and 256K profiles, standalone retrieval at each size, comparable Copilot LAN measurements, and a published comparison. Priorities are: trusted network only; **no model computation on CPU**; useful context capacity; then latency and throughput. Keeping multi-token prediction (MTP) at 256K is a desired follow-up, not a result or a reason to reopen the completed benchmark.

## 2. Environment

| Component | Known setup |
|---|---|
| Desktop / client | `DESKTOP-OG7FHKO`, Windows 11; this is the orchestration and BYOK client host. PowerShell 7.7.1 and GitHub Copilot CLI 1.0.128 observed on 2026-12-17. |
| Spark / inference | `WIN-A5LS2VOQT67`, MSI Prestige N16 Flip AI+, Windows 11 Enterprise 26H1 ARM64 (build 28000.2704 recorded in the setup transcript), RTX Spark N1X, 32 GB unified memory, NVIDIA driver 616.62 / CUDA 13.4. Benchmark on wall power. The NVIDIA app was already set to a 16 GB allocation; llama-server listed about 22,953 MiB available on `CUDA0` before the runs. Those are different memory readings, not interchangeable limits. |
| Runtime / model | Native ARM64 Ollama 0.32.3 supplies the files, but **does not serve inference**. Use `%LOCALAPPDATA%\Programs\Ollama\lib\ollama\llama-server.exe` (llama.cpp revision `b4d6c7d8f`) and `cuda_v13\ggml-cuda.dll` under the same `lib\ollama` directory. The text GGUF is `C:\Users\edburns\.ollama\models\blobs\sha256-415aad607fc297a2ad84cda238febbde295f49f17c17ad7784e2246060fb06d0`; Qwen3.6 27B `Q4_K_M`, no vision projector. |
| Repository / account | `E:\workareas\F3-3053-rtx-spark-local-model-00` on both hosts, Windows user `edburns`, GitHub `@edburns`; `main` tracks `origin/main` at `git@github.com:edburns/F3-3053-rtx-spark-local-model.git`. |
| Trusted LAN / shares | Spark used `192.168.0.223:8080`; desktop was `192.168.0.177`. These are observed addresses, not permanent assignments. Desktop `W:` maps to Spark `C:` (`\\WIN-A5LS2VOQT67\system-drive$`); `P:` maps to Spark `E:` (`\\WIN-A5LS2VOQT67\dev-drive$`). The mappings can exist while their roots are unreachable. |
| Artifacts | Spark `%LOCALAPPDATA%\Qwen27bBench`, normally `C:\Users\edburns\AppData\Local\Qwen27bBench`; desktop reads the same runs through `W:\Users\edburns\AppData\Local\Qwen27bBench`. Desktop client runs live in `C:\Users\edburns\AppData\Local\Qwen27bBench\copilot`. |
| Jira | `edburns.atlassian.net`, project `F3`, via the user-authorized Atlassian MCP server at `https://mcp.atlassian.com/v2/mcp`. OAuth authorization may need to be established separately on each host. |

## 3. Architecture and core ideas

- `scripts\start-27b-server.ps1` owns launch arguments, CUDA setup, readiness, and run metadata. Profile wrappers keep standalone loopback runs separate from opt-in LAN runs. `scripts\copilot-remote-llama.ps1` starts a **separate** offline BYOK CLI, verifies the live model against the Spark metadata, and writes local telemetry. `scripts\measure-27b-copilot-session.ps1` joins the session's Spark log slice with client latency histograms.
- GPU gate: require `66/66` layers at startup **and** use a separate scheduler trace to verify CUDA token embeddings and no CPU compute in sampled graphs. Tracing is not enabled for timing. No CPU fallback to make a bigger window fit.
- LAN gate: explicit assigned private IPv4, shared bearer key, no SSHd, no wildcard bind, no public or untrusted network. HTTP is authenticated, **not encrypted**. Use `scripts\set-api-key.ps1` to paste the same `QWEN_LAN_API_KEY` on both hosts if it must be reset. It is masked on entry but Windows stores user-scoped environment variables unencrypted. Never log or commit the value.
- Maintain apples-to-apples measurements: use a fresh server and a fresh Copilot session per profile; do not warm the server first; keep the two prompts, client launch directory, and settings fixed. 64K and 128K use `q8_0` KV with MTP. Tested 256K uses `q4_0` KV without MTP. All use CUDA embeddings and a 256-token micro-batch. In the 256K n-gram A/B, speculation is the intended change; across window profiles, cache precision and MTP are confounders.
- **Hand-written:** PowerShell scripts, this handoff, the HTML comparison, and prose in the prompt records. **Generated evidence:** `run.json`, server and setup logs, `backend-eval-*.json`, `benchmark-*.jsonl`, `copilot-otel*.jsonl`, and `copilot-benchmark.json`. Regenerate with the launch/eval commands below, never edit evidence by hand. `prompts\llama-server-logs-20261216` is preserved historical evidence, not current output. The tracked `.html.pdf` is a rendering of the HTML; edit the HTML, open it locally, then print to PDF with the same filename plus `.pdf`. No checked-in PDF generator.

## 4. Decisions made, with reasons

- **2026-12-17:** Serve through llama.cpp directly, per John Davies's advice, to control cache types, CUDA tensor placement, and speculation. Reuse the installed runtime and weights; leave the legacy Ollama scripts intact as historical/compatibility entry points.
- **2026-12-17:** Force `token_embd.weight` onto `CUDA0` because otherwise the main and MTP embedding lookups ran on CPU even at `66/66` offload. Standalone 128K requires `-GpuTokenEmbeddings`; 128K LAN and the tested 64K/256K wrappers already do this.
- **2026-12-17:** Use authenticated HTTP on the user-approved trusted LAN. SSHd was abandoned, not a dependency to repair. Use ordinary launcher verbosity 4 for LAN evidence; on the tested build, passing the same key twice in the child `LLAMA_API_KEY` list logs only the entry count instead of a key suffix, without adding another valid credential.
- **2026-12-17:** Keep 128K with MTP as the recommended everyday profile. Use 256K baseline when the extra room matters. `q4_0` and no MTP made it fit. Smaller micro-batches did not make 256K MTP fit; n-gram is an opt-in experiment because its synthetic repeat gains did not transfer to Copilot.
- **2026-12-17:** Keep the HTML self-contained and use its PDF copy for a rendered GitHub link without Pages. A GitHub `blob` link shows source and Raw does not serve the report as a live HTML page.

## 5. Corrections — do not re-derive

- Do not adopt 2026-12-16 power-constrained attempts as accepted 128K/256K results. The accepted direct llama.cpp comparison is from 2026-12-17. Historical 64K Ollama numbers are not a like-for-like row.
- Do not use `ollama ps`, `66/66` offload, or a `CUDA_Host` allocation alone as a verdict on CPU inference. The approximately 682 MiB host model buffer matched the Q4_K token-embedding tensor; scheduler `GET_ROWS` records proved where it ran. Zero CPU nodes with no scheduler nodes is **inconclusive**, not a pass.
- Do not infer reused tokens from intermediate `cached n_tokens` lines; they can already include newly processed tokens. Use total prompt tokens minus finalized newly prefilled tokens if both counts are available. Missing counts remain unknown. OTel histograms are overlapping snapshots, not separate requests or generally exact per-turn records; the two-turn experiment had one-sample and two-sample snapshots that allowed the first and follow-up latencies to be identified.
- Do not equate window size with input size or speed. The real Copilot inputs were about 42K, not near-full at any window. The 234,620-token result is standalone retrieval, not live Copilot capacity or general answer quality. Do not isolate a causal speed penalty from comparisons that also change KV precision and MTP.
- Do not confuse MTP and n-gram. **No 256K MTP run passed.** The working micro-batch-256 experiment used `ngram-mod` without a second model context. Its short benchmark median is repeat-sensitive; the first trial did not beat baseline.

## 6. Gotchas

- `llama-server` does not list `CUDA0`, or fails at launch: put the bundled `cuda_v13` directory on the child `PATH` as well as pointing `GGML_BACKEND_PATH` at `ggml-cuda.dll`; use native ARM64 binaries and check `nvidia-smi`. Stop any previous Ollama or llama-server process by its verified PID before a launch.
- `GPU-only inference was not verified: inconclusive.`: `GGML_SCHED_DEBUG=2` alone was not enough; the launcher's `-TraceBackends` also uses verbosity 5. A `cpu_compute_detected` verdict without the CUDA embedding override is a real failure, not a parser warning.
- `Long stimulus tokenized to 133208 tokens; expected between 75000 and 125000.`: the initial 128K fixture was too big. Keep the tokenized-length guard in `scripts\measure-27b-context.ps1`; adjust the fixture to fit, not the guard.
- `64K startup failed: Could not confirm all model layers are on the GPU.`: LAN verbosity 3 hid the offload line on this build even though the model loaded and rejected an unauthenticated request. Use the existing verbosity-4 setup; don't bypass the gate or reintroduce single-key suffix logging. `/health` is not an auth test; the launcher checks that unauthenticated inference returns 401.
- `Cannot find path 'W:\Users\edburns\AppData\Local\Qwen27bBench\20261217-1352\run.json' because it does not exist.`: paste the full **Spark-generated** run path, including seconds and milliseconds, and translate `C:` to `W:` on the desktop. Never make a folder as a substitute. When the share is unavailable, check host/network and the mount before assuming the logs were deleted.
- Copilot's UI can obscure the printed prompts. Give both prompts separately in the handoff; repeat neither inside a measured session. Exit Copilot before measuring so the telemetry flushes.
- Jira `404` in a fresh desktop session was fixed by connecting and authorizing the Atlassian MCP account. Do not treat it alone as proof that an issue is missing.

## 7. Conventions

- PowerShell 7, Windows backslash paths. Keep benchmark log capture in the existing scripts; do not add a generic tee wrapper. The user prefixes commands with `runt` when they want separate command logging. For handoff Markdown, leave blank lines around headings, lists, tables, fences, and quotations; indent nested list items four spaces.
- From the repository root, parse all scripts and check Git whitespace before handing scripts to the Spark:

```powershell
foreach ($file in Get-ChildItem .\scripts -Filter '*.ps1') {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    if ($errors) { throw ($errors -join "`n") }
}
git --no-pager diff --check
```

- From `scripts` on `WIN-A5LS2VOQT67`, use the printed **Eval** verbatim. Example 128K validation: launch `.\start-27b-128k.ps1 -GpuTokenEmbeddings -TraceBackends`, then run its printed `measure-27b-backends.ps1 -RunDirectory` command and require `cuda_only_in_sampled_graphs`. Stop the PID shown in that launcher output, wait for exit, and restart `.\start-27b-128k.ps1 -GpuTokenEmbeddings` for the printed `measure-27b-context.ps1 -RunDirectory` command. Require successful retrieval and capture both prefill and generation speed. `measure-27b-128k.ps1` is a compatibility wrapper.
- For LAN, start `.\start-27b-128k.ps1 -Lan -ListenAddress '192.168.0.223'` or `.\start-27b-256k.ps1 -Lan -ListenAddress '192.168.0.223'`. The 64K equivalent is `.\start-27b-64k-llama.ps1 -Lan -ListenAddress '192.168.0.223'`. The 256K n-gram variant is `.\start-27b-256k-experiment.ps1 -Ngram -MicroBatchSize 256 -Lan -ListenAddress '192.168.0.223'`. Confirm the address, wait for `Ready` with the expected token count and `66/66`, and do not send a warm-up. On `DESKTOP-OG7FHKO`, also from `scripts`:

```powershell
$sparkRun = Read-Host 'Paste the full C:\ run directory printed on the Spark'
.\copilot-remote-llama.ps1 -ServerRunDirectory ($sparkRun -replace '^C:', 'W:')
```

- In the new Copilot session, send these in order, waiting for the first reply. Exit, then run the printed **Measure** command. Require both server rows marked complete and report cold/follow-up separately.

1. In about 120 words, explain how a KV cache accelerates transformer inference. Do not use tools.
2. Using your previous explanation, compare prefill and generation in three bullet points. Do not use tools.

## 8. Working agreements

- For benchmark script changes, the established repo-specific workflow is to commit and push to SSH `origin/main` from the desktop; Ed runs `git pull --ff-only origin main` and the supplied commands on the Spark. No feature branch was needed for that workflow. **This handoff is an exception: leave `CLAUDE.md` uncommitted for Ed's review and commit.** Use SSH for Git transport and `gh` for GitHub operations.
- Give copy/paste PowerShell blocks labeled by host and working directory. Verify current PID and run path instead of reusing numbers from an old transcript. Prefer checking metadata and logs read-only from the desktop; don't start/warm the model, enable SSHd, change firewall or system settings, or assume LAN trust on Ed's behalf. If a privileged change becomes necessary, give Ed the exact command rather than performing it.
- Keep changes surgical. Preserve historical transcripts and unrelated user edits, the legacy Ollama entry points, and accepted benchmark profiles. Put exploratory changes behind explicit options or experiment wrappers. Ask before changing model weights, installing a runtime, or making a new configuration the baseline. Do not treat a drafted message to John Davies as sent.

## 9. Current state — 2026-12-17

- Jira currently reports `F3-3053`, all five children (including `F3-3055`), and `F3-3012` as **Done**. `main` and the local `origin/main` reference were at `01d2c90` before this handoff; the HTML, its PDF, and the draft follow-up for John Davies are committed.
- Four configurations passed short sampled GPU traces (CUDA embeddings, zero CPU compute) and standalone retrieval: 64K at 55,220 input tokens, 128K at 113,720, and both 256K variants at 234,620. Near-full 256K standalone prefill was about 303 tok/s, or 12m 55s. The report's evidence index contains the exact Spark run IDs.
- All four two-turn Copilot LAN runs completed. Cold/follow-up generation in tok/s: **64K 17.11/17.85**, **128K 18.98/15.84**, **256K baseline 12.90/12.93**, **256K n-gram 11.95/12.56**. Cold first chunk was 75.50–78.75 s; follow-up was 1.03–1.24 s with about 99.4% input reuse. Keep 256K speculation off for this workload; n-gram accepted only 10 and 20 draft tokens in its two turns.
- **256K MTP remains unachieved.** Micro-batches 128 and 64 (main `q4_0`, draft `q8_0`) both failed to allocate MTP's second CUDA compute buffer. Exact launcher error: `256K startup failed: llama-server exited with code 1.` Spark directories `20261217-120318-885` and `20261217-120511-320` have the detailed stderr. No 256K MTP retest, smaller GGUF trial, or Copilot input above 128K is in progress.
- SSHd was left unresolved and is out of scope: `Start-Service: Service 'OpenSSH SSH Server (sshd)' cannot be started due to the following error: Cannot start service 'sshd' on computer '.'.` `sshd.exe -t` returned 0 and the recent Service Control Manager query gave no matching event.
- Ed reported setting the key before the successful LAN runs and ran the benchmark commands on both hosts. The latest client benchmark was the 256K n-gram run `20261217-141257-364`; do not assume the Spark model is still running. At handoff both drive mappings were listed but `Test-Path W:\` and `Test-Path P:\` returned `False`; the desktop client run directories were still present. Whether Ed sent the follow-up to John Davies or got a reply is not verified. Ed will review and commit this handoff.

## 10. Next steps

1. **For daily use, no new benchmark is required.** Use the 128K LAN command and desktop connection above; use baseline 256K when the job requires it. Confirm the trusted network, Spark reachability, and current model PID before running anything. Do not reopen `F3-3053` just because the optional MTP improvement is unfinished.
2. **If Ed wants 256K MTP follow-up** (`F3-3055` context), start from the draft in `prompts\20261217-prompts.md` and the two failed run folders. Compare allocations in `server.stderr.log` on wall power and review `scripts\start-27b-256k-experiment.ps1` and `scripts\start-27b-server.ps1`. Don't just repeat the 128/64 micro-batch trials. A smaller GGUF that still carries the MTP layer, or a runtime that reduces the second-context allocation, is a candidate, not a proven fix. Get approval before downloading/installing or choosing a quality tradeoff. If a candidate fits, repeat trace, standalone retrieval, then the fixed two-turn LAN comparison without changing the existing baseline.
3. **If Ed wants to prove live use of the larger window**, run a separate experiment on a fresh baseline 256K LAN server, not a replacement for the ~42K comparison. Use a representative input with a known answer and verify in the Spark log that the actual Copilot request exceeded 131,072 tokens without truncation or compaction defeating the test. Capture retrieval accuracy, cold prefill/first chunk, generation, and follow-up reuse. Select the input and acceptable latency with Ed first; near-full standalone prefill took almost 13 minutes.

## 11. Pointers

- `prompts\20261217-F3-3053-qwen27b-64-128-256-comparison.html` and its `.pdf` rendering: final comparison, methodology, fixed prompts, and index of standalone, trace, and client runs.
- `prompts\20261217-prompts.md`: detailed session record and John Davies follow-up draft. `prompts\20261216-prompts.md`, `prompts\llama-server-logs-20261216`, `prompts\F3-3045-chat-transcript.md`, and `prompts\local-model-tuning-briefing.html`: historical setup and exploratory attempts.
- Jira: [F3-3053](https://edburns.atlassian.net/browse/F3-3053) benchmark closeout, [F3-3055](https://edburns.atlassian.net/browse/F3-3055) apply John Davies's advice, [F3-3054](https://edburns.atlassian.net/browse/F3-3054) capture that advice, [F3-3012](https://edburns.atlassian.net/browse/F3-3012) first inference, [F3-3045](https://edburns.atlassian.net/browse/F3-3045) setup/tutorial.
- Where these records disagree with this handoff about the accepted configuration, workflow, or completed work **as of 2026-12-17, this file wins**. Use raw artifacts for exact measurements and live checks for state that can change.

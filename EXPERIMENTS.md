# Qwen4 experiments

The default on `main` and `engine/basalt` is **Basalt 0.10.0 with converted Q2_K weights and an NVFP4 KV cache**. The test PC has a 16 GB RTX 5070 Ti, a Ryzen 5 3600 and 16 GB of RAM. It runs Windows 11 with Docker Desktop and WSL 2. The default VM has 7.71 GiB. One client uses a single slot with 262,144 usable tokens.

[Setup](README.md) · [Results](#benchmark-results) · [Tandem revisions](#tandem) · [Method](#measurement-method) · [Streaming](#streaming-measurement)

## Benchmark results

### INT8 vs NVFP4 KV cache

**Both profiles use the same weight pack.** On December 22, 2026 we compared INT8 (`e5f1da9`) with NVFP4 (`50b948d`). Only the `--kv` inference setting changed. Each format has its own volume. Both use locally converted Q2_K weights without MTP. The older 21.30 tok/s result used a different weight pack.

Across four warm runs per format, median turn-five decode speed rose from **51.5 to 80.3 tok/s** (+55.9%). Median time for all five turns fell from **20.95 s to 13.19 s** (−37.0%). NVFP4 reached 73.8–84.1 tok/s and INT8 reached 48.1–53.8 tok/s. After a restore, NVFP4 gained 32.8% in decode speed and cut elapsed time by 26.0%. Quality results were mixed. `main` and `engine/basalt` use the Compose settings from `50b948d`. For INT8, see `079e06c` in the history of `main`.

#### How to read the results

- We used the same PC, default WSL allocation, Basalt 0.10.0, one client and one 262,144-token slot. Both runs used alias `qwen4`, `--max-context 262152`, `--kv-pool full`, `--spec 0`, identical profiles, tool schemas and budgets. We checked the pack and three GGUF hashes and left the OS caches intact.
- We alternated NVFP4 and INT8 over two series. Each series started with a recreated container that was ready to serve, followed by two warm runs. Each run used [five synthetic turns](#coding-turns) with high reasoning effort and temperature zero. After the simulated tool call, prior responses become part of the history and can change the number of new tokens in later turns.
- **Every fifth turn had 262,000 input tokens and 144 output tokens**. Turn-five decode speed comes from the engine and includes reasoning. Five-turn throughput is total generated tokens divided by total HTTP time. It includes server wait time and excludes startup, saving, preliminary token counts and gaps between requests.
- Duration, time to first token (TTFT) and turn-five decode speed are medians. Throughput and the share of turn-five expert accesses served from VRAM are aggregate values. Each format had just two restored runs and four warm runs. Real projects may behave differently.

| State | KV | Runs | Five turns (s) | TTFT 1 (s) | TTFT 5 (s) | Decode 5 (tok/s) | Throughput (tok/s) | Turn 5 expert hits in VRAM |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Restored | INT8 | 2 | 31.7515 | 3.2145 | 2.4825 | 46.65 | 22.83 | 98.34% |
| Restored | NVFP4 | 2 | 23.5090 | 1.7955 | 1.9495 | 61.95 | 35.09 | 99.41% |
| Warm | INT8 | 4 | 20.9485 | 0.5630 | 2.5720 | 51.50 | 35.93 | 98.33% |
| Warm | NVFP4 | 4 | 13.1935 | 0.3430 | 0.8995 | 80.30 | 60.81 | 99.42% |

#### Fresh log and standard profiles

We measured each workload once per format in the same process after the second series. The log was entirely new, while the server and OS caches were warm. Short tests kept the 262,144-token slot and used each profile’s own sampling settings. Times are in seconds.

| Workload | KV | Input | Reused | Output | Prefill tok/s | Decode tok/s | TTFT | Text or tool | Total |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Full log | INT8 | 262000 | 0 | 144 | 3187.7 | 37.7 | 82.275 | 83.944 | 86.236 |
| Chat | INT8 | 87 | 0 | 166 | 40.9 | 49.9 | 2.172 | 4.216 | 5.500 |
| File | INT8 | 262 | 0 | 50 | 180.7 | 25.5 | 1.468 | 2.485 | 3.436 |
| Fix | INT8 | 352 | 311 | 566 | 24.0 | 44.7 | 1.746 | 9.007 | 14.408 |
| Full log | NVFP4 | 262000 | 0 | 144 | 3968.1 | 60.7 | 66.067 | 66.771 | 68.656 |
| Chat | NVFP4 | 87 | 0 | 214 | 69.5 | 68.2 | 1.295 | 3.417 | 4.433 |
| File | NVFP4 | 262 | 0 | 47 | 289.6 | 40.9 | 0.920 | 1.500 | 2.070 |
| Fix | NVFP4 | 349 | 308 | 263 | 41.0 | 55.8 | 1.015 | 2.100 | 5.725 |

Both formats returned all three codes on the first line for the full log and the expected time for the short chat. Both short coding runs requested the correct file. Text checks on the function and assertion count did not confirm a complete fix. Response lengths differed.

**Final check before promotion, excluded from the medians.** NVFP4 restored 260,768 tokens in 0.711 s. The five turns took 23.158 s. The final turn processed 262,000 input tokens and generated 144 at 56.9 tok/s. The path, three codes and first line of the summary were correct. The text check could not confirm zero handling or generator syntax. No generated code was executed.

### Five-turn comparison at 262k

| Metric | llama.cpp Q2_K | Tandem static Q2_K | Basalt Q2_K with INT8 KV |
|---|---:|---:|---:|
| Prepare and save prefix | 1,158.509 s | 996.420 s | about 114.920 s |
| First token once the restarted service is ready | 5.503 s | 5.757 s | 2.563 s |
| First tool call fragment | 6.823 s | 11.243 s | 5.845 s |
| Five turns after restart, including restore | 26.763 s | 58.223 s | 26.850 s |
| Tokens generated over five turns | 566 | 824 | 783 |
| Five turns with an active prefix | 22.958 s | 55.007 s | 19.085 s |
| Modified ticket after restore | 28.102 s | 43.965 s | 29.201 s |
| Original final turn, 262,000 + 144 | 7.037 s | 12.404 s | 5.230 s |
| Original final turn decode speed | 41.59 tok/s | 25.15 tok/s | 49.90 tok/s |

Historical runs from December 21–22, 2026 used the original ticket unless specified. llama.cpp and Tandem read identical GGUF files. Basalt rounded 122 tensors during conversion. Response lengths varied. The next table compares historical profiles one request at a time. **Basalt NVFP4 weights** refers to the older weight pack. The current pack uses Q2_K weights. ¹ Magnitude required a temporary 10 GiB VM at 262k. With the default WSL allocation the container ran out of memory.

### Individual requests

TTFT includes reasoning. For File rows, “Text or tool” marks the first tool call event. All times are in seconds. Historical times measured to hundredths of a second have a trailing zero.

| Engine | Test | Input (cached) | Output | Prefill tok/s | Decode tok/s | TTFT | Text or tool | Total |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Basalt (NVFP4 weights) | Chat | 87 (0) | 176 | 39.10 | 22.10 | 2.545 | 6.496 | 10.229 |
| Basalt (NVFP4 weights) | File | 262 (0) | 39 | 71.80 | 9.50 | 4.139 | 6.294 | 7.806 |
| Basalt (NVFP4 weights) | Fix | 341 (300) | 229 | 11.40 | 16.90 | 3.893 | 9.801 | 17.173 |
| Basalt (NVFP4 weights) | 16k | 16,316 (0) | 144 | 1,204.40 | 15.00 | 14.064 | 17.903 | 22.140 |
| Basalt (NVFP4 weights) | 128k | 131,072 (0) | 144 | 1,864.80 | 21.30 | 71.846 | 73.538 | 78.344 |
| Basalt (NVFP4 weights) | 262k | 262,000 (0) | 144 | 1,957.00 | 20.90 | 134.372 | 136.075 | 140.998 |
| Magnitude Q2_K | Chat | 87 (0) | 233 | 20.89 | 33.73 | 4.364 | 9.356 | 11.295 |
| Magnitude Q2_K | File | 262 (0) | 42 | 97.05 | 22.78 | 3.931 | 4.929 | 5.734 |
| Magnitude Q2_K | Fix | 344 (304) | 515 | 56.75 | 33.96 | 0.820 | 10.761 | 16.021 |
| Magnitude Q2_K | 16k | 16,316 (0) | 144 | 3,063.00 | 28.82 | 5.400 | 8.050 | 10.340 |
| Magnitude Q2_K | 128k | 131,072 (0) | 144 | 2,261.90 | 10.30 | 58.880 | 64.320 | 72.610 |
| Magnitude Q2_K | 262k¹ | 262,000 (0) | 144 | 1,541.40 | 9.49 | 170.620 | 178.770 | 185.700 |
| Tandem Q4 + MTP | Chat | 87 (0) | 149 | 15.86 | 26.17 | 5.555 | 9.108 | 11.203 |
| Tandem Q4 + MTP | File | 262 (0) | 42 | 67.66 | 18.68 | 3.951 | 5.030 | 6.145 |
| Tandem Q4 + MTP | Fix | 344 (304) | 420 | 33.42 | 30.60 | 1.212 | 9.510 | 14.904 |
| Tandem Q4 + MTP | 16k | 16,316 (0) | 144 | 980.27 | 21.64 | 16.673 | 19.308 | 23.270 |
| Tandem Q4 + MTP | 128k | 131,072 (0) | 144 | 1,149.62 | 18.94 | 114.069 | 117.454 | 121.618 |
| Tandem Q4 + MTP | 262k | 262,000 (0) | 144 | 1,011.30 | 17.40 | 259.248 | 263.516 | 267.464 |
| llama.cpp Q2_K | Chat | 87 (0) | 203 | 15.54 | 42.77 | 5.626 | 8.439 | 10.337 |
| llama.cpp Q2_K | File | 262 (0) | 39 | 154.78 | 42.79 | 1.708 | 2.149 | 2.596 |
| llama.cpp Q2_K | Fix | 341 (300) | 287 | 88.82 | 45.54 | 0.466 | 3.003 | 6.747 |
| llama.cpp Q2_K | 16k | 16,316 (0) | 144 | 245.92 | 45.39 | 66.374 | 67.482 | 69.524 |
| llama.cpp Q2_K | 128k | 131,072 (0) | 144 | 253.89 | 43.48 | 516.314 | 517.323 | 519.604 |
| llama.cpp Q2_K | 262k | 262,000 (0) | 144 | 252.65 | 41.32 | 1,037.127 | 1,038.366 | 1,040.578 |
| Tandem static Q2_K | Chat | 87 (0) | 188 | 16.99 | 31.83 | 5.144 | 8.567 | 11.008 |
| Tandem static Q2_K | File | 262 (0) | 39 | 118.15 | 40.16 | 2.343 | 2.804 | 3.302 |
| Tandem static Q2_K | Fix | 341 (300) | 171 | 72.52 | 42.84 | 0.586 | 1.993 | 4.554 |
| Tandem static Q2_K | 16k | 16,316 (0) | 144 | 273.25 | 43.24 | 59.739 | 60.864 | 63.046 |
| Tandem static Q2_K | 128k | 131,072 (0) | 144 | 253.29 | 36.25 | 517.529 | 518.714 | 521.474 |
| Tandem static Q2_K | 262k | 262,000 (0) | 144 | 250.14 | 27.26 | 1,047.541 | 1,049.230 | 1,052.778 |

## Experiment history

Run `git show 55e2932:EXPERIMENTS.md` in a full clone for the complete history, including failed attempts and other engines’ tables. Inspect older configurations with `git show <commit>:compose.yaml` and `git show <commit>:README.md` without changing the running service.

### Tandem

| Revision | Configuration tested | Result |
|---|---|---|
| `9d6d8ca`, `9aa7f48`, `d66f0c0` | Automatic Q2_K placement, WSL variant and frequency-based cache | Chat at 3.6 and 3.8 tok/s. The WSL variant only checked memory allocation |
| `afbd3e2`, `40ba02c` | Automatic Q2_K placement at 16k and placement plan check | First chat at 2.8 tok/s and warm chat at 32.7 tok/s. The plan check generated no tokens |
| `d37e0d1` | Q2_K with lazy loading disabled | Chat at 5.3 tok/s. Memory pressure interrupted the coding test |
| `0018dd4`, `ad0c6f5` | Fixed Q2_K placement and sleep mode | Short tests and wake-up check. Chat took 16.84 s on wake-up |
| `9b85823`, `5604f43` | Fixed Q2_K placement at 262k, then persistent cache | 27.26 tok/s on the full log. Five turns in 58.223 s including restore |
| `2c30063`, `9961e15` | UD-Q4_K_XL + MTP, automatic batch sizes | Ran out of memory with both the default WSL limit and 10 GiB |
| `b39ae40`, `a7ebfbf`, `6dbfa95` | Same weights with capped batches, v0.7.3 at 262k | 17.40 tok/s with the default WSL limit, 16.64 at 10 GiB. Also tested chat, coding, 16k and 128k |
| `209c7e7` | v0.7.0 with MTP, 16k slot | W1 at 100.41 tok/s. The remaining context limited turn two of W4 |
| `1481236` | v0.7.0 with MTP, 8k slot | W1 at 111.72 tok/s. Excluded an interrupted initial run |
| `e2e1a6d` | v0.7.0 with MTP, nominal 16k W4 input, 20k slot | Six 512-token responses and six words retrieved |

#### Tandem after container recreation

Five requests generated 824 tokens in **55.048 s**. Turns two through five processed 847 new tokens out of 1,045,836 input tokens in 46.124 s, including generation.

| Turn | Input | Reused | New | Output | Prefill tok/s | Decode tok/s | First token (s) | Text or tool (s) | Total (s) | Finish |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260,800 | 260,768 | 32 | 124 | 13.14 | 19.38 | 2.582 | 8.068 | 8.924 | `tool_calls` |
| Fix | 260,964 | 260,923 | 41 | 320 | 40.69 | 24.41 | 1.139 | 6.306 | 14.209 | `length` |
| Test | 261,332 | 260,960 | 372 | 166 | 47.40 | 24.53 | 7.995 | 10.835 | 14.728 | `stop` |
| Codes | 261,540 | 261,497 | 43 | 70 | 28.23 | 22.23 | 1.674 | 3.917 | 4.783 | `stop` |
| Summary | 262,000 | 261,609 | 391 | 144 | 59.34 | 25.15 | 6.713 | 8.669 | 12.404 | `length` |

#### Tandem before restart

Five requests generated 824 tokens in **55.007 s**. Turns two through five processed 847 new tokens out of 1,045,836 input tokens in 46.789 s, including generation.

| Turn | Input | Reused | New | Output | Prefill tok/s | Decode tok/s | First token (s) | Text or tool (s) | Total (s) | Finish |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260,800 | 260,768 | 32 | 124 | 12.18 | 22.55 | 2.766 | 7.438 | 8.218 | `tool_calls` |
| Fix | 260,964 | 260,923 | 41 | 320 | 20.62 | 26.15 | 2.168 | 7.121 | 14.368 | `length` |
| Test | 261,332 | 260,960 | 372 | 166 | 48.95 | 26.06 | 7.798 | 10.629 | 14.135 | `stop` |
| Codes | 261,540 | 261,497 | 43 | 70 | 19.88 | 26.44 | 2.294 | 4.146 | 4.910 | `stop` |
| Summary | 262,000 | 261,609 | 391 | 144 | 52.20 | 25.26 | 7.711 | 9.616 | 13.376 | `length` |

#### Tandem with a modified ticket

Five requests generated 663 tokens in **39.242 s**. Turns two through five processed 684 new tokens out of 1,045,468 input tokens in 34.283 s, including generation.

| Turn | Input | Reused | New | Output | Prefill tok/s | Decode tok/s | First token (s) | Text or tool (s) | Total (s) | Finish |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260,801 | 260,768 | 33 | 59 | 13.52 | 24.21 | 2.571 | 4.103 | 4.959 | `tool_calls` |
| Fix | 260,900 | 260,859 | 41 | 227 | 44.05 | 26.19 | 1.043 | 3.017 | 9.675 | `stop` |
| Test | 261,175 | 261,126 | 49 | 176 | 39.11 | 26.49 | 1.369 | 4.057 | 7.978 | `stop` |
| Codes | 261,393 | 261,350 | 43 | 57 | 38.16 | 26.18 | 1.236 | 2.628 | 3.379 | `stop` |
| Summary | 262,000 | 261,449 | 551 | 144 | 70.96 | 26.64 | 7.880 | 9.715 | 13.251 | `length` |

Tandem’s published 266 tok/s figure refers to W1 with Q4 and MTP. The local results distinguish the 8k and 16k W1 runs from the full-window test. For the official client reproduction, see `git show 209c7e7:README.md` and `git show 1481236:README.md`.

## Measurement method

Follow the [README](README.md#api-checks) through the API checks. Keep the PowerShell session with `$api`, `$base` and `$headers` open. Ensure `llm` is ready and no other clients are connected. Reasoning may start before visible text. Never execute generated actions.

**Reproducing the recorded runs.** These measurements used Italian inputs. See `git show da90bd6:EXPERIMENTS.md` for the original commands, `git show da90bd6:chat.json` and `git show da90bd6:coding-agent.json` for the matching requests. Use all three from that revision for the original workload. The translated examples below produce different tokens. Measure them separately, recalibrate the padding and create a fresh synthetic prefix before testing reuse.

For a persistence test, use this branch’s volume. [Prepare the session](#prepare-the-session), then [save the prefix](#save-the-prefix) or [restore the slot](#restore-the-slot). Run the [five coding turns](#coding-turns) before any other generation requests.

### Short tests

Use the two JSON files from the active branch. The reasoning and output limit fields depend on the server. Send the chat request first, then the simulated file request and the fix with the tool history. Use the sampling settings in each profile without a fixed seed. For each request body, run [Streaming measurement](#streaming-measurement).

#### Chat

```powershell
$request = Get-Content -Raw -LiteralPath chat.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

After streaming, check the time with `$reply -match '11[:.]30'`.

#### Two-turn coding test

```powershell
$request = Get-Content -Raw -LiteralPath coding-agent.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Run the streaming block once. Check the tool request and build the simulated response in the same terminal. Never open a path supplied by the model.

```powershell
if ($finish -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
    throw 'Unexpected tool request'
}
$message = @{role='assistant'; content=$reply; tool_calls=@(
    @{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}}
)}
if ($reasoning) { $message.reasoning_content = $reasoning }
$code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
$request.messages += @($message, @{role='tool'; tool_call_id=$tcID; content=$code})
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Run the streaming block again. Check manually that the function preserves zero, returns −1 when there are no even values and includes two assertions. Keep messages and reasoning in memory only.

### Synthetic logs

Use the server tokenizer to verify the formatted input before sending each request. The English settings were checked with Basalt’s tokenizer only. They are starting values for llama.cpp and Tandem. No English generation benchmark was run.

| Target input tokens | English `$n` | English `$pad` | Original Italian `$n` | Original Italian `$pad` |
|---:|---:|---:|---:|---:|
| 16,316 | 157 | 19 | 138 | 18 |
| 131,072 | 1271 | 33 | 1118 | 114 |
| 262,000 | 2542 | 48 | 2238 | 2 |

Start with the first English row. If the count differs, adjust `$pad` by the remaining token count. Reduce `$n` first if the padding would be negative. Rebuild and recount until the formatted length matches exactly.

```powershell
$id = 'qwen4'
$n = 157
$pad = 19
$intro="Read the entire service log. Only three lines start with ALERT. Remember their six-digit codes in the order they appear.`n"
$end="End of log. On the first line, write only the three ALERT codes in order, separated by spaces. Then suggest ten technical checks to investigate the anomalies, with one detailed sentence for each check."
$records="Run {0:D5} | orders | response 200 | duration {1:D3} ms | rows {2:D4}`nRun {0:D5} | index updated | documents {2:D4} | wait {1:D3} ms`nRun {0:D5} | queue processed | attempts 1 | delay {3:D3} ms`nRun {0:D5} | archive saved | size {2:D4} KiB | blocks {3:D3}`n"
$lines = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALERT 456729 | orders`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALERT 831605 | index`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALERT 274193 | archive`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$text = $intro + ($lines -join '') + 'Confirmations' + (' OK' * $pad) + "`n" + $end
$messages = @(@{role='user'; content=$text})
$payload = @{model=$id; messages=$messages; reasoning_effort='low'} | ConvertTo-Json -Depth 6
$prompt = Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0
$test = @{content=$prompt.prompt; add_special=$true; parse_special=$true} | ConvertTo-Json -Compress
$tokenized = Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0
$tokenCount = $tokenized.tokens.Count
$tokenCount
```

Verify the formatted length before sending. The limits are 48 reasoning tokens and 144 total output tokens. Expect the three codes in order on the first line. Timing excludes text preparation and token counting. Disable the prompt cache for each log on llama.cpp and Tandem. Run [Streaming measurement](#streaming-measurement) with the resulting `$body`.

```powershell
$body = @{
    model=$id; messages=$messages; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_tokens=144
    cache_prompt=$false; stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
```

### Persistent cache and coding

#### Prepare the session

Start with `coding-agent.json` from the active branch, keeping its system prompt, tool schema and ticket. Keep the entire exchange in memory, including the fields used by the template. The first user message contains the log followed by the `first_even` ticket. Rerun this block to start a new session.

The original Italian values were `$n = 2224` and `$pad = 229`. Basalt’s tokenizer counted 260,800 tokens for the English request at `$n = 2528` and `$pad = 79`. Verify that count with this engine before generating. Adjust `$pad` if needed and rerun the block until the count matches. Reuse these settings for every run with the same prefix.

```powershell
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$q=Get-Content -Raw -LiteralPath coding-agent.json |ConvertFrom-Json -AsHashtable
$q.temperature=0
$q.stream=$true
$q.stream_options=@{include_usage=$true}
$q.chat_template_kwargs=@{preserve_reasoning=$true}
$llama=$q.Contains('max_tokens')
if($llama){$q.cache_prompt=$true}
$max=if($llama){'max_tokens'}else{'max_completion_tokens'}
$q[$max]=192
$q.reasoning_budget_tokens=96
$n = 2528
$pad = 79
$intro="Project CI log. Three ALERT lines contain incident codes. Remember them for the final report. Now work on the ticket after the log.`n"
$end="End of log. Priority ticket. "+$q.messages[1].content+" Before answering, call read_file once for src/example.py."
$records="Run {0:D5} | orders | response 200 | duration {1:D3} ms | rows {2:D4}`nRun {0:D5} | index updated | documents {2:D4} | wait {1:D3} ms`nRun {0:D5} | queue processed | attempts 1 | delay {3:D3} ms`nRun {0:D5} | archive saved | size {2:D4} KiB | blocks {3:D3}`n"
$lines = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALERT 456729 | orders`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALERT 831605 | index`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALERT 274193 | archive`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$prefix=$intro+($lines -join '')+'Confirmations'
$q.messages[1].content=$prefix+(' OK' * $pad)+"`n"+$end
$payload=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'Template unavailable'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$tokenized=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$tokenCount=$tokenized.tokens.Count
"formatted input=$tokenCount"
if ($tokenCount -ne 260800) { throw 'Check template and count' }
```

#### Save the prefix

Prepare the prefix once for **Tandem**. The first 260,768 tokens form the prefix. Hold back the final 32 tokens to test continuation. Use the server tokenizer and send the token IDs to the native `/completion` endpoint before starting the OpenAI chat. With `n_predict=0`, the tested build may still report one predicted token. Leave it out of the conversation. Confirm that the saved token count matches the prefix exactly.

Use a fresh filename without a path. Start with an empty slot, as in a newly created container. Send no other requests between preparation and saving.

```powershell
$name = 'ci-260768-' + [guid]::NewGuid().ToString('N') + '.bin'
$name
docker compose exec -T llm test ! -e "/state/slots/$name"
if ($LASTEXITCODE) { throw 'Choose a new filename' }
$tokens=$tokenized.tokens[0..($tokenCount-33)]
$inputN=$tokens.Count
"expected prefix=$inputN"
$warm=@{id_slot=0;prompt=$tokens;n_predict=0;cache_prompt=$true;temperature=0} |ConvertTo-Json -Depth 6 -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$warmRes=Invoke-RestMethod "$api/completion" -Headers $headers -Method Post -ContentType 'application/json' -Body $warm -NoProxy -MaximumRedirection 0 -TimeoutSec 3600
$clock.Stop()
"prefill $($clock.ElapsedMilliseconds) ms"
$warmRes|Select-Object tokens_evaluated,tokens_predicted,stop_type,id_slot,truncated|ConvertTo-Json -Compress
$warmRes.timings |Select-Object cache_n,prompt_n,prompt_ms,prompt_per_second,predicted_n |ConvertTo-Json -Compress
if ($warmRes.tokens_evaluated -ne $inputN -or $warmRes.truncated -or $warmRes.tokens_predicted -gt 1){throw 'Check prefill'}
$f=@{filename=$name}|ConvertTo-Json -Compress
$bare=Invoke-WebRequest "$api/slots/0?action=save" -Method Post -ContentType 'application/json' -Body $f -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 25
"Unauthenticated slot request $($bare.StatusCode)"
if($bare.StatusCode -ne 401){throw 'Check slot authentication'}
$clock=[Diagnostics.Stopwatch]::StartNew()
$saved=Invoke-RestMethod "$api/slots/0?action=save" -Headers $headers -Method Post -ContentType 'application/json' -Body $f -NoProxy -MaximumRedirection 0 -TimeoutSec 300
$clock.Stop()
"save ms=$($clock.ElapsedMilliseconds)"
$saved|Select-Object id_slot,n_saved,n_written,timings |ConvertTo-Json -Compress
if ($saved.n_saved -ne $inputN -or $saved.n_written -lt 1){throw 'Check saved state'}
docker compose exec -T llm chmod 600 "/state/slots/$name"
if ($LASTEXITCODE) { throw 'Check file permissions' }
```

Record the filename. Continue to the [coding turns](#coding-turns) with the current slot or recreate the service to test persistence. The directory is private but the data is unencrypted. Anyone with the service key can access the save and restore endpoints. Never save a live conversation with replies or confidential data.

#### Restore the slot

Use this procedure for **Tandem** after restarting or recreating the container. [Prepare the session](#prepare-the-session) with the same message and token count without sending it to the chat endpoint. To test persistence immediately after saving, recreate the container and wait for HTTP 200 from `/health`.

```powershell
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
(Invoke-WebRequest "$api/health" -NoProxy -SkipHttpErrorCheck).StatusCode
```

Replace the example filename with the name recorded during the save. Git does not contain the state file. On a new installation, [save the prefix](#save-the-prefix) first. Never import someone else’s state files.

```powershell
$name = 'SAVED-FILENAME.bin'
$inputN = 260768
$f=@{filename=$name}|ConvertTo-Json -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$restored=Invoke-RestMethod "$api/slots/0?action=restore" -Headers $headers -Method Post -ContentType 'application/json' -Body $f -NoProxy -MaximumRedirection 0 -TimeoutSec 300
$clock.Stop()
"restore ms=$($clock.ElapsedMilliseconds)"
$restored|Select-Object id_slot,n_restored,n_read,timings |ConvertTo-Json -Compress
if ($restored.n_restored -ne $inputN -or $restored.n_read -lt 1){throw 'Check restore'}
```

Check `cache_n`, `prompt_n` and `usage.prompt_tokens_details.cached_tokens` in the first response after restoring. Verify `cache_n + prompt_n = usage.prompt_tokens`. The `cached_tokens` value confirms `cache_n`. Count it only once.

To repeat the modified-ticket variant, start again with the same prefix and padding. Change the final sentence just before tokenization and restore the same state. The original variant had 260,801 formatted tokens compared with 260,800 in the baseline. Adjust the expected count only for this variant. Basalt’s tokenizer confirmed that the English change adds one token and leaves the first 260,768 IDs unchanged. Check both conditions on this engine too.

```powershell
$q.messages[1].content = $q.messages[1].content.Replace("once for src/example.py.", "exactly once for src/example.py.")
```

#### Coding turns

Keep reasoning effort at `high`, temperature at zero and the tool schema unchanged. Limit each output to leave room for subsequent turns. The reasoning budget counts toward the output limit. Some engines exceed that budget while closing the reasoning block.

| Turn | Task | Reasoning budget | Output limit |
|---|---|---:|---:|
| 1 | Simulate `read_file` | 96 | 192 |
| 2 | Fix the bug that discards zero | 128 | 320 |
| 3 | Add assertions for a generator and an empty sequence | 96 | 224 |
| 4 | Recall the three codes from the initial log | 80 | 192 |
| 5 | Verify the three results and explain | 48 | 144 |

Set `$turn` to 1 through 5 in order. Never execute the code returned by the model. Use the same PowerShell session throughout.

```powershell
$turn = 1
$limits = @(192,320,224,192,144)
$budgets = @(96,128,96,80,48)
$q[$max] = $limits[$turn-1]
$q.reasoning_budget_tokens = $budgets[$turn-1]
```

Only on turn 5, before constructing `$body`, pad the final request to 262,000 input tokens. Repeated text simulates additional CI report content without changing the processed prefix.

```powershell
$payload=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'Template unavailable'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$tokenized=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$tokenCount=$tokenized.tokens.Count
"formatted input=$tokenCount"
$deltaPad = 262000 - $tokenCount
if ($deltaPad -lt 0 -or $deltaPad -gt 1800) { throw 'Check history' }
$q.messages[-1].content = "CI" + (' OK' * $deltaPad) + "`n" + $last
```

Prepare the body for each turn and pass it unchanged to [Streaming measurement](#streaming-measurement).

```powershell
$body = $q | ConvertTo-Json -Depth 24 -Compress
```

Record only the counters from each response. After turns 1–4, keep the message in memory and append the next one as shown below. Stop if the tool or path differs from the expected value. A constant string simulates the file. The tool has no access to the computer.

```powershell
$assistant = @{role='assistant'; content=$reply}
if ($reasoning) { $assistant.reasoning_content = $reasoning }
if ($turn -eq 1) {
    if ($finish -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
        throw 'Unexpected tool call'
    }
    $assistant.tool_calls = @(@{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}})
    $code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
    $next = @{role='tool'; tool_call_id=$tcID; content=$code}
}
if ($turn -eq 2) {
    $next = @{role='user'; content='Add only two Python regression assertions for first_even. Use a generator containing 3, -2, 0 and then an empty list. Do not run them.'}
}
if ($turn -eq 3) {
    $next = @{role='user'; content='For the change report, retrieve the three ALERT codes from the original CI log. Write only the three original numbers in order, separated by spaces.'}
}
if ($turn -eq 4) {
    $reply.Trim() -ceq '456729 831605 274193'
    $last = "End of CI. Summary for the reviewer. On the first line, write only the results of first_even for [1,0,4], [3,-2,0] and [], separated by spaces. Then explain the bug and the tests in detail."
    $next = @{role='user'; content="CI" + "`n" + $last}
}
if ($turn -lt 5) { $q.messages += @($assistant,$next) }
```

On turn 5, check the first line without printing the generated text. The total output limit may cut the explanation short.

```powershell
($reply.Trim() -split "\n")[0].Trim() -ceq '0 -2 -1'
```

Throughput covers only the tokens that the engine processed. Client timings include HTTP transmission and streaming. Measure startup, save, restore, input construction, template rendering and preliminary token counting separately.

### Streaming measurement

Run this block after preparing each request body. The unauthenticated POST must return HTTP 401. Client timing begins with the authenticated request. Time to first token measures the first fragment of text, reasoning or tool call. Time to visible text and time to a tool call are separate. Ignore empty chunks.

```powershell
$anonymous = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType 'application/json' -Body $body -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 30
"Unauthenticated request $($anonymous.StatusCode)"
if ($anonymous.StatusCode -ne 401) { throw 'Check authentication' }
$handler = [Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseProxy = $false
$client = [Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromMinutes(60)
$req = [Net.Http.HttpRequestMessage]::new('POST', "$base/chat/completions")
$req.Headers.Add('Authorization', $headers.Authorization)
$req.Content = [Net.Http.StringContent]::new($body, [Text.Encoding]::UTF8, 'application/json')
$firstMs = $visibleMs = $usage = $timings = $finish = $null
$reply = $reasoning = $tcID = $tcName = $tcArgs = ''
$toolMs = $null
$timer = [Diagnostics.Stopwatch]::StartNew()
try {
    $http = $client.Send($req, [Net.Http.HttpCompletionOption]::ResponseHeadersRead)
    [void]$http.EnsureSuccessStatusCode()
    $reader = [IO.StreamReader]::new($http.Content.ReadAsStream())
    while ($null -ne ($line = $reader.ReadLine())) {
        if ($line -eq 'data: [DONE]') { break }
        if (!$line.StartsWith('data: ')) { continue }
        $chunk = $line.Substring(6) | ConvertFrom-Json
        if ($chunk.usage) { $usage = $chunk.usage }
        if ($chunk.timings) { $timings = $chunk.timings }
        if (!$chunk.choices.Count) { continue }
        $delta = $chunk.choices[0].delta
        if ($chunk.choices[0].finish_reason) { $finish = $chunk.choices[0].finish_reason }
        if ($delta.tool_calls) {
            if (!$toolMs) { $toolMs=$timer.ElapsedMilliseconds }
            foreach($tc in $delta.tool_calls) {
                if ($null -ne $tc.index -and $tc.index -ne 0) {throw 'Multiple tool calls'}
                if ($tc.id) { $tcID=$tc.id }
                $tcName+=$tc.function.name
                $tcArgs+=$tc.function.arguments
            }
        }
        $reasoning += $delta.reasoning_content
        if (!$firstMs -and ($delta.content -or $delta.reasoning_content -or $delta.tool_calls)) { $firstMs = $timer.ElapsedMilliseconds }
        if (!$visibleMs -and $delta.content) { $visibleMs = $timer.ElapsedMilliseconds }
        $reply += $delta.content
    }
    $timer.Stop()
} finally { $client.Dispose() }
if ($line -ne 'data: [DONE]' -or !$usage -or !$timings) { throw 'Incomplete measurement' }
[pscustomobject]@{
  status=[int]$http.StatusCode;ttftMs=$firstMs;textMs=$visibleMs;toolMs=$toolMs;ms=$timer.ElapsedMilliseconds;finish=$finish
  prompt=$usage.prompt_tokens;new=$timings.prompt_n;cached=$timings.cache_n;reuse=$usage.prompt_tokens_details.cached_tokens
  generation=$usage.completion_tokens;thinking=$usage.completion_tokens_details.reasoning_tokens
  pp=$timings.prompt_per_second;tg=$timings.predicted_per_second;ttftEngine=$timings.time_to_first_token_ms
} | ConvertTo-Json -Compress
```

For the three-code tests, check the first line with this command.

```powershell
($reply.Trim() -split "\n")[0].Trim() -ceq '456729 831605 274193'
```

For full prompt processing, check that `new` matches the preliminary count and `cached` is zero. The second coding turn normally reuses tokens. The engine reports `pp` for processing new prompt tokens and `tg` for generation, both in tokens per second. Client timings are in milliseconds.

Monitor long requests from another terminal. Use the last command on Windows with WSL 2. On native Linux, use `cat /proc/pressure/memory` instead.

```powershell
docker compose ps
nvidia-smi
docker stats --no-stream
docker compose exec -T llm cat /sys/fs/cgroup/memory.events /sys/fs/cgroup/memory.swap.current
wsl -d docker-desktop --exec cat /proc/pressure/memory
```

If memory pressure stalls the service, stop only `llm` with `docker compose stop llm`. An interrupted run with no response cannot establish time to first token.

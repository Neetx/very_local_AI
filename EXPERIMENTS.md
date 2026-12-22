# Qwen4 experiments

The default on `main` and `motore/basalt` is **Basalt 0.10.0 with converted Q2_K weights and an NVFP4 KV cache**. The test PC has a 16 GB RTX 5070 Ti, a Ryzen 5 3600 and 16 GB of RAM. It runs Windows 11 with Docker Desktop and WSL 2. The default VM has 7.71 GiB. One client uses a single slot with 262,144 usable tokens.

[Setup](README.md) · [Results](#benchmark-results) · [Magnitude revisions](#magnitude) · [Method](#measurement-method) · [Streaming](#streaming-measurement)

## Benchmark results

### INT8 vs NVFP4 KV cache

**Both profiles use the same weight pack.** On December 22, 2026 we compared INT8 (`e5f1da9`) with NVFP4 (`50b948d`). Only the `--kv` inference setting changed. Each format has its own volume. Both use locally converted Q2_K weights without MTP. The older 21.30 tok/s result used a different weight pack.

Across four warm runs per format, median turn-five decode speed rose from **51.5 to 80.3 tok/s** (+55.9%). Median time for all five turns fell from **20.95 s to 13.19 s** (−37.0%). NVFP4 reached 73.8–84.1 tok/s and INT8 reached 48.1–53.8 tok/s. After a restore, NVFP4 gained 32.8% in decode speed and cut elapsed time by 26.0%. Quality results were mixed. `main` and `motore/basalt` use the Compose settings from `50b948d`. For INT8, see `079e06c` in the history of `main`.

#### How to read the results

- We used the same PC, default WSL allocation, Basalt 0.10.0, one client and one 262,144-token slot. Both runs used alias `qwen4`, `--max-context 262152`, `--kv-pool full`, `--spec 0`, identical profiles, tool schemas and budgets. We checked the pack and three GGUF hashes and left the OS caches intact.
- We alternated NVFP4 and INT8 over two series. Each series started with a recreated container that was ready to serve, followed by two warm runs. Each run used the five synthetic turns from `motore/basalt` with high reasoning effort and temperature zero. After the simulated tool call, prior responses become part of the history and can change the number of new tokens in later turns.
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

See `git show 50011e7:EXPERIMENTS.md` in a full clone for the complete history, including unsuccessful runs and other engines’ tables. Inspect earlier configurations with `git show <commit>:compose.yaml` and `git show <commit>:README.md` without changing the running service.

### Magnitude

| Revision | Test | Outcome |
|---|---|---|
| `fa110a5` | Q2_K chat, coding and single-code retrieval | First token in 4.90 s for a 16,316-token log |
| `9849664`, `e46bb95` | 131,072 tokens with a 5.5 GiB budget, then 4 GiB without container swap | Both stalled before generating a token. We stopped the second attempt after about five minutes |
| `e2ea29b` | 2.5 GiB budget | Stopped after the memory estimate, before sending the request |
| `cb21d48`, `c475e9b`, `fd4ead3` | 3 GiB budget, default VM | 128k succeeded, the 262,000-token log ran out of memory |
| `e3bd675`, `788f30b` | Temporary 10 GiB VM | Completed 262,000 input and 144 output tokens with a 170.62 s time to first token and 9.49 tok/s generation |

#### Context capacity with default WSL settings

**128k succeeded, 262k failed.** On December 21, 2026, `motore/magnitude` ran Magnitude 0.3.47 with Qwen4 Q2_K, a 262,144-token window, 3 GiB of host RAM and 14 GiB of VRAM allocated to the engine. Docker limited the service to 6.5 GiB of RAM, up to 1 GiB of swap and 8 CPUs. WSL had 7.71 GiB. The GPU was a 16 GB RTX 5070 Ti. Each row is a single run in sequence on the warm model. The engine processed the entire input without cache reuse.

| Actual input | Output | Prefill (tok/s) | Decode (tok/s) | TTFT | First visible text | Total | Codes |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 16,316 | 144 | 3,063.0 | 28.82 | 5.40 s | 8.05 s | 10.34 s | 3/3 |
| 131,072 | 144 | 2,261.9 | 10.30 | 58.88 s | 64.32 s | 72.61 s | 3/3 |

The first line matched the three codes exactly, in order. The 144-token cap included reasoning and cut off the subsequent list with `finish_reason=length`. The initial 1,088-token calibration included model loading. It took 60.03 s to return the first fragment, of which the engine measured 5.22 s, and 64.52 s overall. Prefill ran at 214.4 tok/s and the engine generated 144 tokens at 31.49 tok/s.

The local token counter then confirmed **262,000 input tokens**. The stream closed after **41.05 s** without a first token, usage data or final event. The container hit 6.5 GiB, `memory.events` recorded `oom_kill 1` and Docker reported `OOMKilled=true` while still showing a healthy service. The failure time cannot be used as TTFT. The number of tokens the engine processed before failing is unknown.

**Practical limits.** One successful 128k request does not establish long-session stability. Keep the context short, compact the history before approaching 128k and use the standard profiles for real work. A 262,000-token input leaves only 144 tokens for the entire output. See `9849664`, `e46bb95` and `e2ea29b` for the other budgets.

#### Comparison with a temporary 10 GiB WSL limit

See `git show e3bd675:README.md` for the setup on the same PC. With the temporary VM limit and 8.5 GiB of RAM plus 1.5 GiB of swap for Docker, Magnitude completed both requests. The engine budgets, model and requests stayed the same.

| Actual input | Output | Prefill (tok/s) | Decode (tok/s) | TTFT | First visible text | Total | Codes |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 131,072 | 144 | 2,234.7 | 14.24 | 58.96 s | 62.87 s | 68.98 s | 3/3 |
| 262,000 | 144 | 1,541.4 | 9.49 | 170.62 s | 178.77 s | 185.70 s | 3/3 |

With 262,000 input and 144 output tokens the server used the entire window without reusing the prompt. TTFT rose to 2.89 times the 128k result and generation slowed by 33%. The first line was correct in both tests. During the longer run one sample showed just 246 MiB free on Windows. These were single runs. With an IDE open, stay below 128k and compact the context as you go. After the test we restored the original WSL limit and the service on this branch.

## Measurement method

Follow the [README](README.md#api-checks) through the API checks. Keep the PowerShell session with `$api`, `$base`, `$id` and `$headers` open. Ensure `llm` is ready and no other clients are connected. Reasoning may start before visible text. Never execute generated actions.

**Reproducing the recorded runs.** These measurements used Italian inputs. See `git show 4913548:EXPERIMENTS.md` for the original commands, `git show 4913548:chat.json` and `git show 4913548:coding-agent.json` for the matching requests. Use all three from that revision for the original workload. The translated examples below produce different tokens. Measure them separately and recalibrate the padding on Magnitude.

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

The three-code test uses the client settings in the README. **Do not send 262,000 input tokens to Magnitude with the default WSL VM.** The container ran out of memory before the first token. The Italian columns give the original settings. The English values are starting points checked only with Basalt’s tokenizer. We have no English benchmark results.

| Target input tokens | Italian `$n` | Italian `$pad` | English `$n` | English `$pad` |
|---:|---:|---:|---:|---:|
| 1,088 (initial calibration) | 8 | 0 | 9 | 35 |
| 16,316 | 138 | 18 | 157 | 19 |
| 131,072 | 1118 | 114 | 1271 | 33 |
| 262,000 (historical only) | 2238 | 2 | 2542 | 48 |

For English, start with the example below. Use Magnitude’s own counter, adjust `$n` to get just below the target, then adjust `$pad` by the remaining token count. Rebuild and recount until the formatted length matches exactly.

```powershell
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
$payload = @{model=$id; messages=$messages; output_config=@{effort='low'}} | ConvertTo-Json -Depth 6
$count = Invoke-RestMethod "$api/inference/anthropic/v1/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0
$count.input_tokens
```

Check the count against the target before proceeding. The preliminary count alone cannot show whether the model processed the input. Verify the actual count using `usage.prompt_tokens` in the OpenAI response. Run [Streaming measurement](#streaming-measurement) with the resulting `$body`.

```powershell
$body = @{
    model=$id; messages=$messages; temperature=0
    reasoning_effort='low'; thinking_budget_tokens=48; max_completion_tokens=144
    cache_prompt=$false; cache_salt=[guid]::NewGuid().ToString()
    stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
```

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

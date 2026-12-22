# Qwen4 experiments

The default on `main` and `engine/basalt` is **Basalt 0.10.0 with converted Q2_K weights and an NVFP4 KV cache**. The test PC has a 16 GB RTX 5070 Ti, a Ryzen 5 3600 and 16 GB of RAM. It runs Windows 11 with Docker Desktop and WSL 2. The default VM has 7.71 GiB. One client uses a single slot with 262,144 usable tokens.

[Setup](README.md) · [Results](#benchmark-results) · [Basalt revisions](#basalt) · [Method](#measurement-method) · [Streaming](#streaming-measurement)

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

Use `git show fa2e3d1:EXPERIMENTS.md` in a full clone for the older results, including unsuccessful runs and tables for other engines. Inspect any previous setup with `git show <commit>:compose.yaml` and `git show <commit>:README.md` without changing the running service.

### Basalt

| Revision | Test | Outcome |
|---|---|---|
| `57f6bb5` | NVFP4 weights without prompt caching | 262,000 + 144 tokens in 341.81 s with a pause during generation |
| `43bb0ca` | NVFP4 weights with prompt caching | 158.05 s and 141.00 s for two full reads with different final instructions |
| `c7741d5`, `253cf48` | NVFP4 weights, nine additional requests and a five-turn simulation | 180.445 s after recreation without persistent state |
| `73c0fef`, `deb1be9` | NVFP4 weights with disk conversation cache | 58.240 s after restart and 46.496 s warm |
| `0b98ff2` | Direct Q2_K GGUF loading | Rejected before inference, exit code 2. Do not start that Compose configuration |
| `11863ad`, `7b62457`, `3383ab0` | Official conversion, verification and five Q2_K turns | 1,022 tensors verified, 122 rounded. 26.850 s after restore and 19.085 s warm |
| `e5f1da9`, `50b948d` | Converted Q2_K with INT8 and NVFP4 KV | [60 turns at 262k](#int8-vs-nvfp4-kv-cache), a log with 262,000 new tokens and the regular profiles |

The compatibility check fails on `hc_attn_up` and other Q8_0 projections without `--compat-bf16`. With this flag, conversion took 107.443 s and verification took 80 s. The pack has 12 sections totaling 29,028,537,341 bytes. The original GGUF files total 27,864,673,920 bytes, a difference of 1,163,863,421 bytes (about 4.18%). The local pack SHA-256 is `de657d15ae8dda435b271f015631093616f94627d62e23cf3c33185daf4d01ca`.

The official verifier checked 1,022 tensors with zero unexpected differences and no skipped comparisons. The expert section contains 120 tensors using 12.188 GiB. Metadata lists 202 transformations. All 80 F32 to BF16 conversions were exact. The 121 Q8_0 to BF16 conversions and one BF16 to F16 conversion marked inexact affected `hc_attn_up`, `hc_attn_down`, `hc_attn_inject`, `ple_value` and `ple_conv1d`. No expert tensors appear on the list of rounded conversions. The pack has no MTP or other draft sections. Neither section size nor conversion counts measure response quality.

Salty suggested shrinking the KV cache to leave more room for experts. We ruled out moving KV to pinned RAM and automatically saving private chats. The README covers provenance, compatibility checks and [local conversion](README.md#convert-qwen4-for-basalt).

#### Run timings and checks

Total output counts generated tokens across all five turns. TTFT 1 and Tool measure the first fragment and first `read_file` call in turn one. Columns from New onward refer to turn five. Times are in seconds. The final check requires the first line to match `0 -2 -1` exactly.

| Series and ticket | KV | Total output | Five turns | TTFT 1 | Tool | New | Prefill tok/s | Decode tok/s | TTFT 5 | Text 5 | Total 5 | Exact line |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 · Original, restored | INT8 | 757 | 31.303 | 3.032 | 7.244 | 458 | 205.5 | 45.3 | 2.264 | 3.921 | 5.693 | Yes |
| 1 · Original, restored | NVFP4 | 874 | 24.996 | 1.825 | 4.632 | 340 | 154.6 | 58.2 | 2.234 | 3.584 | 4.801 | Yes |
| 1 · Modified, warm | INT8 | 719 | 20.074 | 0.748 | 2.575 | 495 | 195.6 | 53.8 | 2.571 | 3.533 | 5.456 | Yes |
| 1 · Modified, warm | NVFP4 | 855 | 13.672 | 0.433 | 1.796 | 358 | 486.3 | 84.0 | 0.766 | 1.552 | 2.590 | No |
| 1 · Original, warm | INT8 | 728 | 20.457 | 0.508 | 2.586 | 487 | 183.6 | 52.5 | 2.689 | 3.590 | 5.637 | Yes |
| 1 · Original, warm | NVFP4 | 778 | 13.904 | 0.305 | 1.497 | 436 | 276.4 | 73.8 | 1.614 | 2.685 | 3.728 | Yes |
| 2 · Modified, restored | INT8 | 693 | 32.200 | 3.397 | 5.556 | 520 | 195.7 | 48.0 | 2.701 | 3.711 | 5.911 | Yes |
| 2 · Modified, restored | NVFP4 | 776 | 22.022 | 1.766 | 4.503 | 437 | 268.3 | 65.7 | 1.665 | 2.843 | 4.017 | No |
| 2 · Original, warm | INT8 | 776 | 21.884 | 0.546 | 2.705 | 439 | 173.7 | 50.5 | 2.573 | 3.449 | 5.628 | Yes |
| 2 · Original, warm | NVFP4 | 800 | 12.448 | 0.381 | 1.681 | 414 | 712.0 | 84.1 | 0.610 | 1.412 | 2.461 | Yes |
| 2 · Modified, warm | INT8 | 790 | 21.440 | 0.580 | 1.283 | 423 | 170.1 | 48.1 | 2.518 | 3.920 | 5.663 | No |
| 2 · Modified, warm | NVFP4 | 774 | 12.715 | 0.291 | 1.444 | 439 | 437.6 | 76.6 | 1.033 | 1.727 | 3.107 | Yes |

<details>
<summary>Token counts and timings for all 60 turns</summary>

O denotes the original ticket and M the modified ticket. The first digit identifies the series. Output includes reasoning tokens. TTFT, first visible text or tool call and total time are in seconds.

| Run | KV | Turn | Input | Reused | New | Output | Reasoning | Prefill tok/s | Decode tok/s | TTFT | Text or tool | Total | Finish |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 O restored | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 12.6 | 22.7 | 3.032 | 7.244 | 8.289 | tool_calls |
| 1 O restored | INT8 | Fix | 260963 | 260922 | 41 | 320 | 89 | 16.7 | 35.7 | 2.492 | 4.800 | 11.685 | stop |
| 1 O restored | INT8 | Test | 261331 | 261282 | 49 | 111 | 31 | 43.4 | 53.8 | 1.170 | 1.707 | 3.444 | stop |
| 1 O restored | INT8 | Codes | 261484 | 261441 | 43 | 59 | 38 | 42.1 | 51.9 | 1.053 | 1.724 | 2.192 | stop |
| 1 O restored | INT8 | Summary | 262000 | 261542 | 458 | 144 | 64 | 205.5 | 45.3 | 2.264 | 3.921 | 5.693 | length |
| 1 O restored | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 21.2 | 32.2 | 1.825 | 4.632 | 5.557 | tool_calls |
| 1 O restored | NVFP4 | Fix | 260963 | 260922 | 41 | 320 | 144 | 24.8 | 44.7 | 1.683 | 5.483 | 8.856 | length |
| 1 O restored | NVFP4 | Test | 261332 | 261282 | 50 | 212 | 112 | 73.7 | 69.7 | 0.727 | 2.526 | 3.869 | stop |
| 1 O restored | NVFP4 | Codes | 261586 | 261543 | 43 | 75 | 54 | 65.1 | 61.5 | 0.693 | 1.547 | 1.913 | stop |
| 1 O restored | NVFP4 | Summary | 262000 | 261660 | 340 | 144 | 64 | 154.6 | 58.2 | 2.234 | 3.584 | 4.801 | length |
| 1 M warm | INT8 | File | 260801 | 260768 | 33 | 123 | 96 | 45.9 | 56.3 | 0.748 | 2.575 | 3.085 | tool_calls |
| 1 M warm | INT8 | Fix | 260964 | 260923 | 41 | 312 | 90 | 55.5 | 51.0 | 0.776 | 2.330 | 7.090 | stop |
| 1 M warm | INT8 | Test | 261324 | 261275 | 49 | 118 | 31 | 54.2 | 64.5 | 0.955 | 1.424 | 2.998 | stop |
| 1 M warm | INT8 | Codes | 261484 | 261441 | 43 | 22 | 1 | 45.2 | 48.8 | 1.027 | 1.027 | 1.445 | stop |
| 1 M warm | INT8 | Summary | 262000 | 261505 | 495 | 144 | 44 | 195.6 | 53.8 | 2.571 | 3.533 | 5.456 | length |
| 1 M warm | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 81.1 | 79.8 | 0.433 | 1.796 | 2.133 | tool_calls |
| 1 M warm | NVFP4 | Fix | 260964 | 260923 | 41 | 320 | 144 | 112.1 | 77.4 | 0.397 | 2.508 | 4.626 | length |
| 1 M warm | NVFP4 | Test | 261333 | 261283 | 50 | 192 | 71 | 107.1 | 88.1 | 0.495 | 1.303 | 2.880 | stop |
| 1 M warm | NVFP4 | Codes | 261567 | 261524 | 43 | 76 | 55 | 104.9 | 75.7 | 0.438 | 1.122 | 1.443 | stop |
| 1 M warm | NVFP4 | Summary | 262000 | 261642 | 358 | 144 | 64 | 486.3 | 84.0 | 0.766 | 1.552 | 2.590 | length |
| 1 O warm | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 67.1 | 54.0 | 0.508 | 2.586 | 3.070 | tool_calls |
| 1 O warm | INT8 | Fix | 260963 | 260922 | 41 | 318 | 94 | 67.0 | 48.9 | 0.644 | 2.522 | 7.351 | stop |
| 1 O warm | INT8 | Test | 261329 | 261280 | 49 | 121 | 31 | 50.6 | 66.3 | 1.011 | 1.485 | 3.038 | stop |
| 1 O warm | INT8 | Codes | 261492 | 261449 | 43 | 22 | 1 | 51.0 | 45.9 | 0.900 | 0.900 | 1.361 | stop |
| 1 O warm | INT8 | Summary | 262000 | 261513 | 487 | 144 | 45 | 183.6 | 52.5 | 2.689 | 3.590 | 5.637 | length |
| 1 O warm | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 115.6 | 87.2 | 0.305 | 1.497 | 1.841 | tool_calls |
| 1 O warm | NVFP4 | Fix | 260963 | 260922 | 41 | 320 | 110 | 113.3 | 73.2 | 0.388 | 1.746 | 4.955 | length |
| 1 O warm | NVFP4 | Test | 261332 | 261282 | 50 | 132 | 41 | 118.3 | 83.1 | 0.451 | 0.921 | 2.246 | stop |
| 1 O warm | NVFP4 | Codes | 261506 | 261463 | 43 | 59 | 38 | 106.6 | 84.5 | 0.435 | 0.868 | 1.134 | stop |
| 1 O warm | NVFP4 | Summary | 262000 | 261564 | 436 | 144 | 64 | 276.4 | 73.8 | 1.614 | 2.685 | 3.728 | length |
| 2 M restored | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 11.4 | 16.3 | 3.397 | 5.556 | 7.021 | tool_calls |
| 2 M restored | INT8 | Fix | 260900 | 260859 | 41 | 320 | 144 | 15.2 | 33.4 | 2.808 | 8.405 | 12.664 | length |
| 2 M restored | INT8 | Test | 261269 | 261219 | 50 | 113 | 31 | 45.9 | 55.6 | 1.134 | 1.689 | 3.365 | stop |
| 2 M restored | INT8 | Codes | 261424 | 261381 | 43 | 57 | 36 | 31.2 | 31.2 | 1.410 | 2.736 | 3.239 | stop |
| 2 M restored | INT8 | Summary | 262000 | 261480 | 520 | 144 | 45 | 195.7 | 48.0 | 2.701 | 3.711 | 5.911 | length |
| 2 M restored | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 22.7 | 34.6 | 1.766 | 4.503 | 5.279 | tool_calls |
| 2 M restored | NVFP4 | Fix | 260964 | 260923 | 41 | 320 | 97 | 26.7 | 47.9 | 1.573 | 3.475 | 8.480 | length |
| 2 M restored | NVFP4 | Test | 261333 | 261283 | 50 | 117 | 41 | 70.9 | 71.2 | 0.794 | 1.371 | 2.654 | stop |
| 2 M restored | NVFP4 | Codes | 261492 | 261449 | 43 | 72 | 51 | 76.6 | 72.1 | 0.593 | 1.241 | 1.592 | stop |
| 2 M restored | NVFP4 | Summary | 262000 | 261563 | 437 | 144 | 64 | 268.3 | 65.7 | 1.665 | 2.843 | 4.017 | length |
| 2 O warm | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 63.2 | 50.6 | 0.546 | 2.705 | 3.237 | tool_calls |
| 2 O warm | INT8 | Fix | 260963 | 260922 | 41 | 302 | 98 | 54.0 | 49.6 | 0.785 | 2.434 | 7.084 | stop |
| 2 O warm | INT8 | Test | 261313 | 261264 | 49 | 141 | 65 | 47.3 | 56.9 | 1.089 | 2.267 | 3.765 | stop |
| 2 O warm | INT8 | Codes | 261496 | 261453 | 43 | 66 | 45 | 52.2 | 50.8 | 0.870 | 1.685 | 2.170 | stop |
| 2 O warm | INT8 | Summary | 262000 | 261561 | 439 | 144 | 46 | 173.7 | 50.5 | 2.573 | 3.449 | 5.628 | length |
| 2 O warm | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 92.4 | 81.8 | 0.381 | 1.681 | 2.022 | tool_calls |
| 2 O warm | NVFP4 | Fix | 260963 | 260922 | 41 | 320 | 127 | 113.8 | 79.3 | 0.393 | 1.937 | 4.619 | length |
| 2 O warm | NVFP4 | Test | 261332 | 261282 | 50 | 133 | 43 | 131.7 | 92.0 | 0.411 | 0.799 | 2.049 | stop |
| 2 O warm | NVFP4 | Codes | 261507 | 261464 | 43 | 80 | 59 | 105.2 | 93.1 | 0.437 | 1.064 | 1.297 | stop |
| 2 O warm | NVFP4 | Summary | 262000 | 261586 | 414 | 144 | 64 | 712.0 | 84.1 | 0.610 | 1.412 | 2.461 | length |
| 2 M warm | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 60.9 | 49.0 | 0.580 | 1.283 | 1.784 | tool_calls |
| 2 M warm | INT8 | Fix | 260900 | 260859 | 41 | 320 | 46 | 62.9 | 56.3 | 0.687 | 1.357 | 6.577 | length |
| 2 M warm | INT8 | Test | 261269 | 261219 | 50 | 180 | 63 | 60.2 | 65.8 | 0.867 | 1.863 | 3.797 | stop |
| 2 M warm | INT8 | Codes | 261491 | 261448 | 43 | 87 | 66 | 41.0 | 37.3 | 1.091 | 3.022 | 3.619 | stop |
| 2 M warm | INT8 | Summary | 262000 | 261577 | 423 | 144 | 64 | 170.1 | 48.1 | 2.518 | 3.920 | 5.663 | length |
| 2 M warm | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 124.7 | 93.6 | 0.291 | 1.444 | 1.746 | tool_calls |
| 2 M warm | NVFP4 | Fix | 260964 | 260923 | 41 | 320 | 81 | 117.4 | 80.2 | 0.380 | 1.295 | 4.579 | length |
| 2 M warm | NVFP4 | Test | 261333 | 261283 | 50 | 114 | 31 | 108.4 | 85.0 | 0.503 | 0.848 | 2.033 | stop |
| 2 M warm | NVFP4 | Codes | 261489 | 261446 | 43 | 73 | 52 | 104.1 | 91.4 | 0.450 | 1.000 | 1.250 | stop |
| 2 M warm | NVFP4 | Summary | 262000 | 261561 | 439 | 144 | 44 | 437.6 | 76.6 | 1.033 | 1.727 | 3.107 | length |

</details>

**Correctness.** All 12 runs called the simulated tool with the expected path and returned the three codes in the correct order. The first line of the summary matched exactly in 5 of 6 INT8 runs and 4 of 6 NVFP4 runs. On the fix, the engine reported `finish_reason=length` in 2 INT8 runs and all 6 NVFP4 runs. One more INT8 response reached 320 tokens and ended with `stop`. The benchmark caps this turn at 320 tokens. The normal coding profile allows up to 32,768 including reasoning, subject to available context.

On turn three, the combined text check for two assertions, expected cases and generator syntax passed in 2 INT8 runs and 3 NVFP4 runs. Regular expressions can reject equivalent code or overlook errors. No generated code was executed. The small sample and variable response lengths let us compare speed but cannot establish whether KV precision caused coding errors.

#### Memory, cache and I/O

| Resource | INT8 KV | NVFP4 KV |
|---|---:|---:|
| KV allocated in VRAM | 3,181,379,584 bytes | 1,920,991,232 bytes |
| Expert slots, series 1 / 2 | 6,880 / 6,884 | 7,867 / 7,868 |
| Disk cache | 3,156,004,864 bytes | 1,904,267,264 bytes |
| Startup and checks until ready (s), series 1 / 2 | 32.868 / 31.637 | 32.891 / 32.827 |
| Internal prefix read (s), series 1 / 2 | 1.1247 / 1.1238 | 0.7148 / 0.7134 |
| Container reads by end of third run (GiB), series 1 / 2 | 86.11 / 89.11 | 57.55 / 53.98 |
| Additional reads for the full log (GiB) | 133.42 | 97.83 |

After each recreation, the first request restored 260,768 tokens from disk and processed 32 or 33 new tokens. There was one restore and zero new conversation writes. TTFT and total time already include the restore. The smaller KV cache freed **1.17 GiB**, allowing the server to reserve more expert slots. VRAM remained nearly full. Both formats reached the container’s 1 GiB swap limit without an out-of-memory kill.

Reads come from `rbytes` for Docker’s data device (`8:64` in these tests) in `/sys/fs/cgroup/io.stat`. The three-run total includes model loading. For the full log, we subtracted the sample taken before preliminary token counting from the one taken after the response. These counters measure bytes read on a virtual device, including possible rereads. They cannot establish physical reads from the Windows SSD.

#### Repeat the KV comparison

1. With the service idle and a clean working tree, use `git switch --detach 50b948d` for NVFP4 or `git switch --detach e5f1da9` for INT8. Verify images and weights using the README at that revision. `git diff e5f1da9 50b948d -- compose.yaml` shows both changes. The revisions remain accessible after closing the test branches. Use the original Italian inputs at those revisions for an exact replay.
2. Use the separate default volumes for the historical inputs or set `BASALT_Q2K_KV_VOLUME` to a different fresh name for each format and language. [Prepare the prefix](#prepare-the-basalt-prefix) only if missing. The new NVFP4 volume took 67.309 s for 260,769 raw input tokens and one output token. The first sample at final size came 4.206 s after the POST completed. For INT8 we reused the verified synthetic prefix. Its historical 109.845 s preparation time is excluded from paired measurements.
3. [Restore the Basalt prefix](#restore-the-basalt-prefix) before each series with the write threshold reset to 262,153. Confirm the active format in `/metrics`. Run the three tests in table order with a fresh client history each time. Keep the same container for all three runs.
4. At the end of the second series, run the three-code [synthetic log](#synthetic-logs) with `$n = 2238` and `$pad = 2` for the original Italian text. Check `/v1/messages/count_tokens`, then use `max_completion_tokens=144`, `reasoning_effort=low`, `reasoning_budget_tokens=48` and temperature zero. Confirm 262,000 new tokens and zero cached tokens. Repeat the [short tests](#short-tests) with both JSON files from the same revision.
5. We discarded the first attempt at the second INT8 series after a transport error on the anonymous POST for turn three of run two. Run one took 29.092 s and reached 46.3 tok/s on turn five. Run two stopped after requests of 2.973 and 7.753 s. We recreated the container and repeated the whole series. Anonymous POSTs must return 401 before authenticated timing starts. When finished, clear `BASALT_Q2K_KV_VOLUME` and `BASALT_KV_WRITE_FROM`, return to `main` and verify NVFP4 and its dedicated volume.

## Measurement method

Follow the [README](README.md#api-checks) through the API checks. Keep the PowerShell session with `$api`, `$base` and `$headers` open. Ensure `llm` is ready and no other clients are connected. Reasoning may start before visible text. Never execute generated actions.

**Reproducing the recorded runs.** These measurements used Italian inputs. See `git show 20b0d64:EXPERIMENTS.md` for the original commands, `git show 20b0d64:chat.json` and `git show 20b0d64:coding-agent.json` for the matching requests. Use all three from the same revision. The equivalent revision on `engine/basalt` is `e6f1913`. The translated examples below produce different tokens. Measure them separately, recalibrate the padding and create a fresh synthetic prefix before testing reuse.

For a persistence test, [prepare the Basalt prefix](#prepare-the-basalt-prefix) in a dedicated volume if missing. If the correct prefix exists, [restore it](#restore-the-basalt-prefix). Run the [five coding turns](#coding-turns) before any other generation requests.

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
Use the full log after restore tests. The original Italian log used `$n = 2238` and `$pad = 2`. The English settings below were verified with Basalt’s tokenizer. Only token counts were checked for the English examples. The timings above come from the original Italian requests. After [streaming](#streaming-measurement), confirm `prompt_n=262000` and `cache_n=0`.

```powershell
$id = 'qwen4'
$n = 2542
$pad = 48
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
$tokenized = Invoke-RestMethod "$base/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $payload -NoProxy -MaximumRedirection 0
$tokenCount = $tokenized.input_tokens
$tokenCount
if ($tokenCount -ne 262000) {throw "Unexpected token count"}
$body = @{
    model=$id; messages=$messages; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_completion_tokens=144
    stream=$true; stream_options=@{include_usage=$true}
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

#### Prepare the Basalt prefix

Use a fresh, empty volume for each new prefix. Set `$env:BASALT_Q2K_KV_VOLUME` to a new name, then follow the [state volume instructions](README.md#state-volume) with `$state` set to the same name. Keep the environment variable for the entire test. Skip the quick-start reset until the test is over.

[Basalt’s disk cache](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/running.md#conversations-on-disk---conversation-cache-disk-mib) may write a conversation even when the process exits. Use the service exclusively for this test. The temporary threshold enables saving long states. Even in a private directory, cached tokens can reveal text. Never send real data, private agent replies or credentials as input during this phase. The disk cache limit is 8 GiB and the queue can use up to 3 GiB. The counters in this test indicated a direct write by the engine.

```powershell
$env:BASALT_KV_WRITE_FROM = '260760'
docker compose config --quiet
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
```

Wait for `status=ok` and `loaded=true`. [Prepare the session](#prepare-the-session) with the original ticket and confirm 260,800 tokens. This check reconstructs the prefix for a [raw completion request](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/handler_raw.py#L100-L145). Basalt accepts text and tokenizes it again. Verify the token IDs before generation. Set `max_tokens=1` because Basalt treats zero as the entire remaining context.

```powershell
$tokens=$tokenized.tokens[0..260768]
$dest=@{tokens=$tokens} | ConvertTo-Json -Compress -Depth 4
$pfx=(Invoke-RestMethod "$api/detokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $dest -NoProxy -MaximumRedirection 0 -TimeoutSec 90).content
if(!$pfx -or !$prompt.prompt.StartsWith($pfx,[StringComparison]::Ordinal)){throw 'Text prefix mismatch'}
$verify=@{content=$pfx;add_special=$true;parse_special=$true} | ConvertTo-Json -Compress
$again=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $verify -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if ($again.tokens.Count -ne 260769 -or ($again.tokens -join ',') -cne ($tokens -join ',')){ throw 'Prefix ID mismatch'}
"prefix=$($again.tokens.Count) token_match=true"
$warm=@{model=$id;prompt=$pfx;max_tokens=1;temperature=0} |ConvertTo-Json -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$w=Invoke-RestMethod "$base/completions" -Headers $headers -Method Post -ContentType 'application/json' -Body $warm -NoProxy -MaximumRedirection 0 -TimeoutSec 700
$clock.Stop()
"warm_ms=$($clock.ElapsedMilliseconds)"
$w.usage | Select-Object prompt_tokens,completion_tokens | ConvertTo-Json -Compress
if ($w.usage.prompt_tokens -ne 260769 -or $w.usage.completion_tokens -ne 1) {throw 'Check prefill count'}
```

Repeat the check until size stabilizes and `disk_writes_total` reaches 1. We sampled roughly once per second after the request ended. The first sample at final size approximates the wait. It cannot measure the exact I/O duration. Confirm the directory contains a complete state before restarting.

```powershell
docker compose exec -T llm du -sb /state/conversations
$metrics=(Invoke-WebRequest "$api/metrics?format=prometheus" -Headers $headers -NoProxy -MaximumRedirection 0 -TimeoutSec 12).Content
if($metrics -is [byte[]]){$metrics=[Text.Encoding]::UTF8.GetString($metrics)}
[regex]::Matches($metrics,'(?m)basalt_conversation_(?:disk|cache_(?:restor|refus|park))[a-z_]*(?:\{[^\r\n}]*\})?[ \t]+[\d.eE+-]+') | ForEach-Object {$_.Value -replace '\{.*?\}',''}
```

#### Restore the Basalt prefix

Use the populated volume with the same build. The default configuration sets the write threshold above the usable window. This operational setting leaves the state volume writable. The weights and root filesystem stay read-only.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
$old = docker compose ps -q llm
docker compose up -d --force-recreate --no-build --pull never llm
$cid = docker compose ps -q llm
if (!$cid -or $cid -eq $old) { throw 'Check container recreation' }
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

Wait for `loaded=true` and confirm `qwen4` with 262,152 configured tokens, including 8 reserved tokens. [Prepare the session](#prepare-the-session), then run the [five turns](#coding-turns) before any other generation requests. The first matching request triggers the restore. Check the metrics above before and after that request and at the end. Some counters appear only after the first cache operation. Confirm one read, no new writes, `cache_restored_tokens_total`, `disk_read_bytes_total` and `cache_restore_seconds_total`. Restore time is already included in the request timing.

For the modified ticket, first count the original request and keep `$refIds=$tokenized.tokens[0..260767]` in memory. Rerun session preparation with the change below, immediately before `$payload` is built. Change the expected total to 260801 for this variant only.

```powershell
$q.messages[1].content = $q.messages[1].content.Replace("once for src/example.py.", "exactly once for src/example.py.")
```

After tokenization, confirm that the first 260,768 token IDs still match.

```powershell
if (($refIds -join ',') -cne ($tokenized.tokens[0..260767] -join ',')) { throw 'Prefix ID mismatch' }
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

Engine rates cover the tokens processed in each phase. Client timings include HTTP transmission, streaming and any restore during the request. Record startup, saving, restore, text preparation, template rendering and preliminary token counting separately.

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

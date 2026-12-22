# Agent instructions

The default profile on `main` and `engine/basalt` uses Basalt with converted Q2_K weights and an **NVFP4 KV cache**. The Windows reference machine has 16 GB of RAM, a 16 GB RTX 5070 Ti and Docker Desktop with WSL 2. Serve one request at a time with 262,144 usable tokens. Obtain permission before changing WSL memory settings or the host system.

## Branches and documentation

- Before each variant, run `git status --short --branch` and `git switch -c prova/<engine>-<variant>-262k` from the correct revision. Switching branches leaves Docker unchanged. Keep a single `llm` service and reproducible Docker, Bash and PowerShell commands. Avoid wrappers, proxies and additional services.
- Keep only [README.md](README.md) for setup and usage, AGENTS.md for these rules and [EXPERIMENTS.md](EXPERIMENTS.md) for commands, comparisons, revisions and limitations. Keep the shared comparison in sync across all five branches and place engine-specific details on the relevant branch.
- Preserve trial commits in the engine’s history. Before closing a branch, obtain permission, verify the backup and confirm the commits remain reachable. Change the default profile only on explicit request. After each experiment, restore `main` and its reference service unless instructed otherwise.

## Magnitude profile

- Pin the Docker Hub image by digest. Verify its platform and revision. Leave `network.apiKey` empty and `autoDownloadUpdates` set to `false` in [magnitude.json](magnitude.json). Never overwrite `.env.magnitude.json` or reuse `api-key.txt`. The dedicated secret also grants administrative access.
- Only this branch uses `http://127.0.0.1:8080/inference/v1` and the locally generated model ID. Check the three GGUF files in `qwen4-models`, the GPU, the local model and its `Ready` status. Measure wake-up latency separately after three idle minutes. Keep the engine budgets at 3 GiB of RAM and 14 GiB of VRAM. The default WSL VM ran out of memory on the 262,000-token log. Do not retry that workload with those limits.

## Security and verification

- Bind ports to loopback only. Use a Docker secret, an unprivileged UID, a read-only root filesystem and read-only weights. Disable live tools, shell access, MCP and automatic server downloads. Never execute generated actions or code. Never print or commit secrets, logs, conversations, reasoning, saved state or weights. Never delete or overwrite models or volumes. Before publishing, check staged files, history and ignore rules. If a secret appears, halt publication, report its location and flag it for rotation.
- Before loading the model, verify provenance, revisions, calibration, LFS metadata and [SHA256SUMS](SHA256SUMS) against the files in the volume. Stop at the first discrepancy. Ask before switching weights, forks or engines.
- Check `docker compose config --quiet`, `docker compose config --images`, `docker compose ps`, GPU access, the running version and its actual arguments. Verify health, authenticated model listing, model ID, context size and rejection of unauthenticated POST requests. Do not generate any tokens before a restore test.
- Preserve [chat.json](chat.json) with low effort and 2,048/8,192 tokens, and [coding-agent.json](coding-agent.json) with high effort and 8,192/32,768 tokens. Output limits include reasoning. Apply each benchmark’s own limits. Simulate only `read_file` on the expected path. Report new and reused tokens, prefill and decode rates, time to first fragment, time to first text or tool call, total duration and correctness checks. Measure startup, save and restore separately. Keep failed long-context tests in the results even if short tests succeed.
- Monitor RAM, GPU, swap, reads and `memory.events`. If the service stalls, stop only `llm`. Finish with `git diff --check` and `git status --short --branch`. Verify the final service matches the requested branch and context window.

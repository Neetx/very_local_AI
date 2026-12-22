# Agent instructions

The default profile on `main` and `motore/basalt` uses Basalt with converted Q2_K weights and a **NVFP4 KV cache**. The Windows reference machine has 16 GB of RAM, a 16 GB RTX 5070 Ti and Docker Desktop with WSL 2. Serve one request at a time with 262,144 usable tokens. Obtain permission before changing WSL memory settings or the host system.

## Branches and documentation

- Before each variant, run `git status --short --branch` and `git switch -c prova/<engine>-<variant>-262k` from the correct revision. Switching branches leaves Docker unchanged. Keep a single `llm` service and reproducible Docker, Bash and PowerShell commands. Avoid wrappers, proxies and additional services.
- Keep only [README.md](README.md) for setup and usage, AGENTS.md for these rules and [EXPERIMENTS.md](EXPERIMENTS.md) for commands, comparisons, revisions and limitations. Keep the shared comparison in sync across all five branches and place engine-specific details on the relevant branch.
- Preserve trial commits in the engine’s history. Before closing a branch, obtain permission, verify the backup and confirm the commits remain reachable. Change the default profile only on explicit request. After each experiment, restore `main` and its reference service unless instructed otherwise.

## Tandem profile

- Build Tandem 0.7.3 for `sm_120`. Verify the tag, commit, archive SHA-256 and CUDA base images. Keep `--n-cpu-moe 17 --spec-type none` and check the CPU/GPU split with `--tandem-plan`.
- Use the original GGUF files in `qwen4-models`, `q8_0` KV cache, two checkpoints and slot 0. Only store the approved synthetic prefix in `qwen4-tandem-kv-073`. Require directory mode `0700` and file mode `0600`. Check authorization and confirm that `n_saved` and `n_restored` both equal 260,768. Include explicit restore time in total latency, even though it runs separately from the chat request.

## Security and verification

- Bind ports to loopback only. Use a Docker secret, an unprivileged UID, a read-only root filesystem and read-only weights. Disable live tools, shell access, MCP and automatic server downloads. Never execute generated actions or code. Never print or commit secrets, logs, conversations, reasoning, saved state or weights. Never delete or overwrite models or volumes. Before publishing, check staged files, history and ignore rules. If a secret appears, halt publication, report its location and flag it for rotation.
- Before loading the model, verify provenance, revisions, calibration, LFS metadata and [SHA256SUMS](SHA256SUMS) against the files in the volume. Stop at the first discrepancy. Ask before switching weights, forks or engines.
- Check `docker compose config --quiet`, `docker compose config --images`, `docker compose ps`, GPU access, the running version and its actual arguments. Verify health, authenticated model listing, model ID, context size and rejection of unauthenticated POST requests. Do not generate any tokens before a restore test.
- Preserve [chat.json](chat.json) with low effort and 2,048/8,192 tokens, and [coding-agent.json](coding-agent.json) with high effort and 8,192/32,768 tokens. Output limits include reasoning. Apply each benchmark’s own limits. Simulate only `read_file` on the expected path. Report new and reused tokens, prefill and decode rates, time to first fragment, time to first text or tool call, total duration and correctness checks. Measure startup, save and restore separately. Keep failed long-context tests in the results even if short tests succeed.
- Monitor RAM, GPU, swap, reads and `memory.events`. If the service stalls, stop only `llm`. Finish with `git diff --check` and `git status --short --branch`. Verify the final service matches the requested branch and context window.

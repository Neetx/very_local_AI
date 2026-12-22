# Agent instructions

The default on `main` and `engine/basalt` is Basalt with converted Q2_K weights and **NVFP4 KV cache**. The reference PC uses Windows, Docker Desktop with WSL 2, a 16 GB RTX 5070 Ti and 16 GB of RAM. Keep one slot with 262,144 usable tokens. Ask before changing WSL memory or host settings.

## Branches and documentation

- Before trying a new engine, weight pack, tuning option or context size, run `git status --short --branch` and `git switch -c prova/<engine>-<variant>-262k` from the correct revision. Switching branches leaves Docker unchanged. Keep one `llm` service and reproducible commands for PowerShell, Bash and Docker. Avoid wrappers, proxies and additional services.
- Keep only [README.md](README.md) for setup and usage, AGENTS.md for instructions and [EXPERIMENTS.md](EXPERIMENTS.md) for commands, comparisons, revisions and limitations. Keep the shared results consistent across all five branches and document engine details on the relevant branch.
- Preserve experimental commits in the engine’s history. Before deleting an authorized branch, verify the backup and commit reachability. Change the default only on explicit request. After a test, restore `main` and the reference service unless instructed otherwise.

## Basalt profile

- Use the Q2_K pack in `qwen4-basalt-q2k-compat-a4cfc94f` without MTP or vision. Check the release manifest’s Minisign signature and digest, source revision, CUDA base, uv, lockfile and converter archive. For [local conversion](README.md#convert-qwen4-for-basalt), start with an empty volume and check every tensor with `--verify`.
- Keep `--max-context 262152` (8 reserved), `--kv nvfp4`, `--kv-pool full` and `--spec 0`. Reserve `qwen4-basalt-kv-q2k-nvfp4-a4cfc94f` for NVFP4. Never reuse INT8 state. Set `BASALT_KV_WRITE_FROM=260760` only when preparing the synthetic prefix on a fresh volume with one client and one raw completion token. Recreate the container without that override before chat. Check the 262153 threshold, 260,768 restored tokens and zero extra writes.
- Web chat on `127.0.0.1:8081` shares the key for `127.0.0.1:8080/v1` and grants management access. Verify both loopback bindings, restricted CORS and HTTP 401 on `/api/monitor` and `/v1/models` with missing and incorrect keys. Use an isolated tab and keep keys out of URLs. Use Salty in read-only mode only when asked.

## Safety and verification

- Keep loopback-only ports, a Docker secret, an unprivileged UID and read-only root and weights. Disable live tools, shell access, MCP and server downloads. Never execute generated actions or code. Keep secrets, logs, conversations, reasoning, state and weights out of terminal output and Git. Never remove or overwrite models or volumes. Before publishing, audit staged files, history and ignore rules. If a secret appears, halt publication, report its location and flag it for rotation.
- Before loading, verify provenance, revisions, calibration, LFS metadata and the files in the volume against [SHA256SUMS](SHA256SUMS). Stop at the first mismatch. Ask before using other weights, forks or engines.
- Check `docker compose config --quiet`, `docker compose config --images`, `docker compose ps`, GPU visibility, actual version and runtime arguments. Verify health, authenticated model list, model ID, context length and rejection of an anonymous POST. Avoid generation before restore tests.
- Keep [chat.json](chat.json) at low effort with 2,048 reasoning tokens out of 8,192 total and [coding-agent.json](coding-agent.json) at high with 8,192 out of 32,768. Use the specified test limits for benchmarks. Simulate only `read_file` on the expected path. Record new and reused tokens, prefill, decode, first fragment, first text or tool, total time and functional checks. Separate startup, saving and restore. Report a failed long test as such.
- Monitor RAM, GPU, swap, reads and `memory.events`. If the service stalls, stop only `llm`. Finish with `git diff --check` and `git status --short --branch`. Confirm that the final service matches the requested branch and context window.

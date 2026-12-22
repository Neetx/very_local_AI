# Qwen4 with Tandem at 262k

Serve **Qwen4-35B-A3B** through a local OpenAI-compatible API. On `motore/tandem`, tandem.cpp 0.7.3 uses the same Q2_K files as llama.cpp, a `q8_0` KV cache and one **262,144-token** slot. Experts in the first 17 layers run on the CPU. Speculative decoding and the web UI are off. See the [earlier Q4 and MTP tests](EXPERIMENTS.md#tandem).

[Linux and Windows setup](#installation) · [API checks](#api-checks) · [Benchmarks](EXPERIMENTS.md) · [Agent instructions](AGENTS.md)

## Quick start

After [installation](#installation), run these commands from the repository root in Bash or PowerShell 7.4+. Wait for active requests to finish first. Starting `llm` replaces the previous engine in the same Compose project.

```sh
docker compose config --quiet && docker compose up -d --wait --no-build --pull never llm
docker compose ps
```

Wait for `healthy`. Use `docker compose stop llm` to stop the service.

## OpenAI clients

Set the base URL to `http://127.0.0.1:8080/v1`, the model to `qwen4` and the API key to the contents of `api-key.txt`. Only clients on this computer can connect.

| Sample request | `reasoning_effort` | `reasoning_budget_tokens` | `max_tokens` | Input with full output reserved |
|---|---|---:|---:|---:|
| [Chat](chat.json) | low | 2,048 | 8,192 | 253,952 |
| [Coding agent](coding-agent.json) | high | 8,192 | 32,768 | 229,376 |

The JSON files are sample bodies for `POST /v1/chat/completions`, which supports streaming. Send these settings on each turn. The output limit includes reasoning. The input includes the chat template, messages, tool schemas and results. The coding example simulates `read_file` without accessing local files.

## Installation

Allow **27.86 GB** for weights plus space for Docker images, the build cache and saved state. Both systems use the same [Compose file](compose.yaml). The [Dockerfile](Dockerfile) targets Blackwell `sm_120` with CUDA 13.2.1.

- **Linux x86-64** · Bash, OpenSSL, curl, [Docker Engine](https://docs.docker.com/engine/install/) with Buildx and Compose supporting [`gpus: all`](https://docs.docker.com/reference/compose-file/container-spec/#gpus), a CUDA 13.2-compatible NVIDIA driver and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). Linux runs without WSL.
- **Windows x64** · PowerShell 7.4+, an NVIDIA driver compatible with CUDA 13.2 and Docker Desktop using WSL 2 and Linux containers. Enable hardware virtualization.

The benchmark machine ran Windows 11 with a 16 GB RTX 5070 Ti and 16 GB of RAM. A full native Linux installation remains untested.

<details>
<summary><strong>First-time setup</strong> · API key, GPU, weights and volumes</summary>

Start in the repository root. Choose the section for your system, then continue with [the shared build steps](#build-and-check-the-gpu) in the same terminal. Stop on any error.

**Linux · Bash**

If Docker cannot see the GPU after installing the toolkit, [configure the NVIDIA runtime](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html#configuring-docker). These commands assume system-wide Docker with systemd. Restarting Docker can interrupt other containers.

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

Create a private key if needed and set the state volume name.

```bash
if [[ ! -e api-key.txt ]]; then
  (umask 077 && set -C && key=$(openssl rand -hex 32) && printf %s "$key" > api-key.txt)
fi
image=$(docker compose config --images)
state=qwen4-tandem-kv-073
```

On standard Docker, [file-backed secrets](https://docs.docker.com/reference/compose-file/container-spec/#secrets) keep host permissions. If `id -u` differs from `1000`, check which host account owns UID 1000. Only grant it read access with `setfacl -m u:1000:r api-key.txt` if you trust that account.

**Windows · PowerShell**

```powershell
if (!(Test-Path -LiteralPath ./api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path ./api-key.txt -ItemType File -Value $key | Out-Null
}
$image = docker compose config --images
$state = 'qwen4-tandem-kv-073'
```

### Build and check the GPU

```sh
docker version
docker compose version
docker compose config --quiet && docker compose build llm
docker run --rm --no-healthcheck --pull never --gpus all --network none --entrypoint nvidia-smi "$image" -L
docker volume ls -q
```

Confirm the GPU appears before downloading weights. For existing volumes, skip initialization and run the checks.

### Q2_K weights

If `qwen4-models` already contains all three GGUF files, go to [verification](#verify-the-gguf-files). For an empty volume, choose **one** source.

**Download** the pinned ggml-org revision. Resume partial files only from this exact revision.

```sh
docker volume create qwen4-models
docker run --rm --no-healthcheck --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl "$image" --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf'
```

**Alternatively**, copy local files from `models/` without overwriting existing files.

```sh
docker volume create qwen4-models
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp "$image" --update=none /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
```

### Verify the GGUF files

Check [SHA256SUMS](SHA256SUMS) before loading the model. Require three `OK` results, including for previously downloaded files.

```sh
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum "$image" -c /SHA256SUMS
```

### State volume

Create the volume and private directory **only if the volume is missing**. Disk saves are explicit and unencrypted. Save only the [synthetic prefix](EXPERIMENTS.md#save-the-prefix). Never import state from a different build or engine.

```sh
docker volume create "$state" &&
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install "$image" -d -m 700 -o 1000 -g 1000 /state/slots
```

Check the directory permissions (`700 1000:1000`) and key readability (exit code zero). Then follow [Quick start](#quick-start).

```sh
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat "$image" -c '%a %u:%g' /state/slots
docker compose run --rm --no-deps --entrypoint /usr/bin/test llm -r /run/secrets/api_key
```

</details>

## API checks

[Health](http://127.0.0.1:8080/health) should return HTTP 200. Check for model `qwen4` in `/v1/models` and `default_generation_settings.n_ctx` of `262144` in `/props`. The anonymous POST must return **401**. Avoid generating text before testing a restore.

<details>
<summary><strong>API checks for Bash and PowerShell</strong></summary>

**Linux · Bash**

```bash
api=http://127.0.0.1:8080
base="$api/v1"
printf 'Authorization: Bearer %s\n' "$(<api-key.txt)" | curl --noproxy '*' -fsS -H @- "$base/models"
printf 'Authorization: Bearer %s\n' "$(<api-key.txt)" | curl --noproxy '*' -fsS -H @- "$api/props"
curl --noproxy '*' -sS -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/json' --data-binary @chat.json "$base/chat/completions"
```

**Windows · PowerShell**

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$id = 'qwen4'
$headers = @{Authorization='Bearer '+(Get-Content -Raw -LiteralPath ./api-key.txt).Trim()}
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id
(Invoke-RestMethod "$api/props" -Headers $headers -NoProxy -MaximumRedirection 0).default_generation_settings.n_ctx
(Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile ./chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck).StatusCode
```

</details>

<details>
<summary><strong>Provenance and limitations</strong></summary>

[ggml-org](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30) identifies [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920) (Apache 2.0) in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha). Its [conversion](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) used [pcuenq’s calibration matrix](https://huggingface.co/pcuenq/qwen4-imatrix), which is unnecessary at runtime. Q2_K quantizes some expert tensors to two bits and preserves others at higher precision. Accuracy may fall relative to Q4_K_M. Checksums identify the published files without certifying the training data or conversion process.

The [Dockerfile](Dockerfile) pins the unsigned [tandem.cpp v0.7.3 commit](https://github.com/ewhacc/tandem.cpp/commit/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e), archive SHA-256 and digests for the Ubuntu 24.04 [NVIDIA CUDA](https://hub.docker.com/r/nvidia/cuda) 13.2.1 development and runtime images. The server builds locally.

</details>

**New experiments.** Run `git status --short --branch`, create a branch for each trial with `git switch -c prova/<engine>-<variant>-262k` and record results in [EXPERIMENTS.md](EXPERIMENTS.md). Keep keys, weights and state private. Switching branches leaves existing containers running. To return to Basalt, stop `llm` after requests finish, run `git switch main` and follow the README there.

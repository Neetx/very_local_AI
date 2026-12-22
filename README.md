# Qwen4 with Basalt at 262k

Run **Qwen4-35B-A3B** locally in one Docker container with a web chat and an OpenAI-compatible API. Basalt 0.10.0 uses Q2_K weights and an NVFP4 KV cache. The server handles one request at a time with **262,144 tokens** for input, reasoning and output combined.

[Linux and Windows setup](#installation) · [API checks](#api-checks) · [Benchmarks](EXPERIMENTS.md) · [Agent instructions](AGENTS.md)

## Quick start

After [first-time setup](#installation), open **Bash or PowerShell 7.4+** in the repository root. If you are switching engines, wait for active requests to finish. Starting `llm` replaces the previous engine in this Compose project.

<details>
<summary>After benchmarking, reset these variables before starting a chat</summary>

- Bash · `unset BASALT_Q2K_KV_VOLUME BASALT_KV_WRITE_FROM`
- PowerShell · `$env:BASALT_Q2K_KV_VOLUME = $env:BASALT_KV_WRITE_FROM = $null`

</details>

```sh
docker compose config --quiet && docker compose up -d --wait --no-build --pull never llm
docker compose ps
```

Once the service is `healthy`, open [**Basalt web chat**](http://127.0.0.1:8081/), paste the value of `api-key.txt` without `Bearer` and select **Chat**. Leave **Salty** off to talk directly to Qwen4. The key also unlocks the management console. Keep it out of URLs.

Run `docker compose stop llm` to stop the service. Both ports are local to this PC.

## OpenAI clients

Use `http://127.0.0.1:8080/v1` as the base URL, `qwen4` as the model and the same API key as the web chat.

| Example request | Reasoning effort | Reasoning budget | Max output including reasoning |
|---|---|---:|---:|
| [Chat](chat.json) | low | 2,048 | 8,192 |
| [Coding agent](coding-agent.json) | high | 8,192 | 32,768 |

These JSON files are sample bodies for `POST /v1/chat/completions`. Send the settings with each request. The coding example simulates `read_file` without accessing local files.

## Installation

Allow **57 GB** for the original and converted weights, plus space for images and cache. Both platforms use the same [Compose file](compose.yaml). Native Linux runs without WSL.

- **Linux x86-64** · Bash, OpenSSL, curl, [Docker Engine](https://docs.docker.com/engine/install/) with Buildx and Compose support for [`gpus: all`](https://docs.docker.com/reference/compose-file/container-spec/#gpus), a CUDA 13.2-compatible NVIDIA driver and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).
- **Windows x64** · PowerShell 7.4+, an NVIDIA driver and Docker Desktop with WSL 2 and Linux containers.

The full setup was tested on Windows 11 with an RTX 5070 Ti (16 GB) and 16 GB of RAM. Bash syntax and key creation were checked in a Linux container. A full test on a native Linux host is still pending.

<details>
<summary><strong>First-time setup</strong> · API key, GPU, weights and volumes</summary>

In the repository root, run the block for your OS, then continue with [Image and GPU](#image-and-gpu) in the same shell. Stop at the first error.

**Linux · Bash**

If Docker cannot see the GPU after installing the toolkit, [configure the NVIDIA runtime](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html#configuring-docker). These commands assume system-wide Docker with systemd. Restarting Docker may interrupt other containers.

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

Create the key once and set the file and volume names.

```bash
if [[ ! -e api-key.txt ]]; then
  (umask 077 && set -C && key=$(openssl rand -hex 32) && printf %s "$key" > api-key.txt)
fi
image=$(docker compose config --images)
convert=local-ai/basalt-convert:0.10.0-a4cfc94f
volume=qwen4-basalt-q2k-compat-a4cfc94f
state=qwen4-basalt-kv-q2k-nvfp4-a4cfc94f
src=/models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf
dst=/out/pack/Qwen4-35B-A3B-Q2_K-compat.basalt
```

With standard Docker, [file-based secrets](https://docs.docker.com/reference/compose-file/container-spec/#secrets) keep their host permissions. The container runs as UID 1000. If `id -u` differs, check who owns UID 1000. Grant read access with `setfacl -m u:1000:r api-key.txt` only if you trust that account.

**Windows · PowerShell**

```powershell
if (!(Test-Path api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item api-key.txt -ItemType File -Value $key | Out-Null
}
$image = docker compose config --images
$convert = 'local-ai/basalt-convert:0.10.0-a4cfc94f'
$volume = 'qwen4-basalt-q2k-compat-a4cfc94f'
$state = 'qwen4-basalt-kv-q2k-nvfp4-a4cfc94f'
$src = '/models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf'
$dst = '/out/pack/Qwen4-35B-A3B-Q2_K-compat.basalt'
```

### Image and GPU

```sh
docker compose config --quiet && docker compose build llm
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi "$image" -L
docker volume ls -q
```

Check that the GPU appears before downloading weights. For existing volumes, skip creation and go straight to verification.

### Q2_K weights

If `qwen4-models` already contains all three GGUF files (27.86 GB), [verify them](#verify-the-gguf-files). For an empty volume, choose **one** source.

**Download from ggml-org** at the pinned revision. Resume interrupted downloads only from the same revision.

```sh
docker volume create qwen4-models
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl "$image" --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf'
```

**Or copy the three local files** from `models/`.

```sh
docker volume create qwen4-models
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp "$image" --update=none /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
```

### Verify the GGUF files

Check [SHA256SUMS](SHA256SUMS) even for existing files. Continue only after all three checks return `OK`.

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum "$image" -c /SHA256SUMS
```

### Convert Qwen4 for Basalt

The [official converter](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/convert.py) keeps Q2_K expert blocks and converts some projections to BF16. Build the image even if you only need to verify an existing pack.

```sh
docker build --network=none --pull=false -t "$convert" -f Dockerfile.convert .
```

**For a new pack only**, check compatibility, then create the volume and convert offline without GPU access.

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --cpus 2 --memory 2g --memory-swap 2g --tmpfs /tmp:rw,nosuid,nodev,size=128m -v qwen4-models:/models:ro "$convert" --gguf "$src" --out /tmp/control.basalt --no-vision --dry-run --compat-bf16
```

```sh
docker volume create "$volume" &&
docker run --rm --pull never --network none --read-only --cap-drop ALL -v "${volume}:/out:ro" --entrypoint /usr/bin/test "$convert" '!' -e /out/pack &&
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${volume}:/out" --entrypoint /usr/bin/install "$convert" -d -m 700 -o 1000 -g 1000 /out/pack &&
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --cpus 2 --memory 2g --memory-swap 2g --tmpfs /tmp:rw,nosuid,nodev,size=128m -v qwen4-models:/models:ro -v "${volume}:/out" "$convert" --gguf "$src" --out "$dst" --no-vision --compat-bf16 --workers 1 &&
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges -v "${volume}:/out" --entrypoint chmod "$convert" 600 "$dst"
```

**For every pack**, require `verify: OK`, no skipped tensors and no unexpected differences. Compare the SHA-256 with the [reference digest](EXPERIMENTS.md#basalt).

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --cpus 2 --memory 2g --memory-swap 2g --tmpfs /tmp:rw,nosuid,nodev,size=128m -v qwen4-models:/models:ro -v "${volume}:/out:ro" "$convert" --verify "$dst" --gguf "$src" --workers 1
docker run --rm --pull never --network none --read-only --cap-drop ALL -v "${volume}:/out:ro" --entrypoint sha256sum "$convert" "$dst"
```

### State volume

Create the NVFP4 volume **only if missing**. An empty state directory is enough for chat. Stored states are unencrypted. The default configuration disables automatic conversation saves. Keep INT8 states separate.

```sh
docker volume create "$state" &&
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install "$image" -d -m 700 -o 1000 -g 1000 /state/conversations
```

Check the permissions (`700 1000:1000`) and confirm the key is readable (exit code 0). Continue with [Quick start](#quick-start).

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL -v "${state}:/state:ro" --entrypoint stat "$image" -c '%a %u:%g' /state/conversations
docker compose run --rm --no-deps --entrypoint /usr/bin/test llm -r /run/secrets/api_key
```

</details>

## API checks

Check [server health](http://127.0.0.1:8080/health) for `loaded=true`. With authentication, `/v1/models` should report `qwen4` and `context_length=262152` (8 reserved tokens). The anonymous POST must return **401**.

<details>
<summary><strong>Verification commands for Bash and PowerShell</strong></summary>

**Linux · Bash**

```bash
base=http://127.0.0.1:8080/v1
printf 'Authorization: Bearer %s\n' "$(<api-key.txt)" | curl --noproxy '*' -fsS -H @- "$base/models"
curl --noproxy '*' -sS -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/json' --data-binary @chat.json "$base/chat/completions"
```

**Windows · PowerShell**

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$headers = @{Authorization='Bearer '+(Get-Content -Raw api-key.txt).Trim()}
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
(Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile ./chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck).StatusCode
```

</details>

<details>
<summary><strong>Weight provenance and limitations</strong></summary>

[ggml-org](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30) identifies [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920) (Apache 2.0) as the [source revision](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha). The [conversion](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) used [pcuenq’s calibration matrix](https://huggingface.co/pcuenq/qwen4-imatrix). Q2_K can reduce accuracy compared with Q4_K_M. Hashes establish file identity only.

The [Dockerfile](Dockerfile) checks the Minisign signature on the Basalt manifest, the revision and the digests. The [converter](Dockerfile.convert) uses a separate archive pinned by SHA-256 from an unsigned commit. It checks `uv.lock` and `pyproject.toml` against the release. The pack omits vision and MTP.

</details>

<details>
<summary><strong>Other engines and new experiments</strong></summary>

`main` and `engine/basalt` share this setup. See `engine/llama-cpp`, `engine/tandem` and `engine/magnitude` for the other engines. Magnitude has its own key and API path.

Check `git status --short --branch`, create a branch per test with `git switch -c prova/<engine>-<variant>-262k` and record results in [EXPERIMENTS.md](EXPERIMENTS.md). Switching branches leaves the running container unchanged. Keep secrets, weights and state private.

</details>

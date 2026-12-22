# Qwen4 with Magnitude

**Qwen4-35B-A3B** runs locally in Docker with Magnitude 0.3.47 and Q2_K weights. The configured window is 262,144 tokens. **On the default WSL VM, 131,072 input tokens worked and 262,000 ran out of memory.** See the [memory tests](EXPERIMENTS.md#magnitude).

[Linux and Windows setup](#installation) · [API checks](#api-checks) · [Benchmarks](EXPERIMENTS.md) · [Agent instructions](AGENTS.md)

## Quick start

After [installation](#installation), open Bash or PowerShell 7.4+ in the repository root. Wait for any requests to finish. Starting `llm` replaces the previous engine in this Compose project.

```sh
docker compose config --quiet && docker compose up -d --wait --no-build --pull never llm
docker compose ps
docker compose exec -T llm magnitude hardware
docker compose exec -T llm magnitude models context local:qwen4-35b-a3b-q2_k:3bce9f711bbd
docker compose exec -T llm magnitude models show local:qwen4-35b-a3b-q2_k:3bce9f711bbd
```

Check for CUDA, the local Q2_K model under `/models` and `256K (custom)`. Then load it.

```sh
docker compose exec -T llm magnitude models load local:qwen4-35b-a3b-q2_k:3bce9f711bbd
docker compose exec -T llm magnitude models list --all
```

Repeat the last command until **Ready**. Initial kernel compilation can take several minutes. Check `Runtime` in `models show` for progress. Magnitude unloads the model after three idle minutes. Stop the service with `docker compose stop llm`.

## OpenAI clients

- Base URL · `http://127.0.0.1:8080/inference/v1`
- Model · `local:qwen4-35b-a3b-q2_k:3bce9f711bbd`
- API key · `network.apiKey` in your private `.env.magnitude.json`. This key also grants administrative access. Keep it separate from `api-key.txt` and use it only on localhost.

| Example request | `reasoning_effort` | `thinking_budget_tokens` | `max_completion_tokens` |
|---|---|---:|---:|
| [Chat](chat.json) | low | 2,048 | 8,192 |
| [Coding agent](coding-agent.json) | high | 8,192 | 32,768 |

Send the settings with each `POST /inference/v1/chat/completions`. The output limit includes reasoning. Reserving the full output leaves up to 253,952 input tokens for chat or 229,376 for coding, including templates and tools. These are theoretical limits. The JSON files are request examples. The coding test simulates `read_file` without accessing your files.

## Installation

Allow **27.86 GB** for weights plus space for the image and runtime data. Both platforms use the same [Compose file](compose.yaml). Measurements used Windows 11 with 16 GB of RAM and a 16 GB RTX 5070 Ti. We have not run the full setup on native Linux.

- **Linux x86-64** · Bash, OpenSSL, curl, [jq](https://jqlang.org/manual/), [Docker Engine](https://docs.docker.com/engine/install/) with Compose supporting [`gpus: all`](https://docs.docker.com/reference/compose-file/container-spec/#gpus), compatible NVIDIA drivers and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). No WSL required.
- **Windows x64** · PowerShell 7.4+, NVIDIA drivers and Docker Desktop with WSL 2 and Linux containers.

<details>
<summary><strong>First-time setup</strong> · secret, GPU, weights and state</summary>

Start in the repository root. Run only your platform's commands, then continue with [image and GPU](#image-and-gpu) in the same shell. Stop on any error.

Keep `network.apiKey` empty in [magnitude.json](magnitude.json). These commands create a private copy only if missing. If it exists, preserve the key and check that all other settings match the template. The template disables automatic updates and external drafting, limits host RAM to 3 GiB and VRAM to 14 GiB, and sets the model context and idle timeout.

**Linux · Bash**

If Docker cannot see the GPU after installing the toolkit, [configure the runtime](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html#configuring-docker). These commands apply to system-wide Docker on systemd. Restarting Docker can interrupt other containers.

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

```bash
if [[ ! -e .env.magnitude.json ]]; then
  (
    umask 077
    set -C -o pipefail
    openssl rand -hex 32 | jq -eR --slurpfile config magnitude.json '. as $key | $config[0] | .network.apiKey = $key' > .env.magnitude.json
  )
fi
image=$(docker compose config --images)
```

With standard Docker, [file secrets](https://docs.docker.com/reference/compose-file/container-spec/#secrets) retain host permissions. If `id -u` differs from `1000`, check who owns UID 1000. Grant read access with `setfacl -m u:1000:r .env.magnitude.json` only if you trust that account.

**Windows · PowerShell**

```powershell
if (!(Test-Path .env.magnitude.json)) {
    $config = Get-Content -Raw magnitude.json | ConvertFrom-Json
    $config.network.apiKey = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item .env.magnitude.json -ItemType File -Value ($config | ConvertTo-Json -Depth 8) | Out-Null
}
$image = docker compose config --images
```

### Image and GPU

```sh
docker compose config --quiet && docker compose pull llm
docker image inspect "$image" --format '{{.Os}}/{{.Architecture}} {{index .Config.Labels "org.opencontainers.image.revision"}}'
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi "$image" -L
docker volume ls -q
```

Check for `linux/amd64`, revision `174521b49471823fecfab06965fc6752ff6226dc` and your GPU before downloading any weights.

### Q2_K weights

If `qwen4-models` already contains all three GGUF files, skip to [verification](#verify-the-gguf-files). Otherwise create the volume with `docker volume create qwen4-models`. For an empty volume, choose **one** source.

**Download** the pinned ggml-org revision. Resume with `-C -` only for partial files from the same revision.

```sh
docker run --rm --no-healthcheck --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl "$image" --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf'
```

**Alternatively**, copy the three files from `models/`.

```sh
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp "$image" -n /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
```

### Verify the GGUF files

Require three `OK` results against [SHA256SUMS](SHA256SUMS) before loading, even for an existing volume.

```sh
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum "$image" -c /SHA256SUMS
```

### State volume

Prepare the configuration directory as UID 1000. Check that the service can read the mounted secret without displaying it. Then follow [Quick start](#quick-start).

```sh
docker volume create magnitude-q2k-data
docker run --rm --pull never --network none --user 1000:1000 --read-only --cap-drop ALL -v magnitude-q2k-data:/data --entrypoint mkdir "$image" -p /data/.magnitude
docker compose run --rm --no-deps --entrypoint test llm -r /data/.magnitude/config.json
```

</details>

## API checks

Check [health](http://127.0.0.1:8080/health). The authenticated model list should report the local ID above and `context_length=262144`. A request without a key must return **401**.

<details>
<summary><strong>Check the API with Bash or PowerShell</strong></summary>

**Linux · Bash**

```bash
base=http://127.0.0.1:8080/inference/v1
jq -er '"Authorization: Bearer " + .network.apiKey' .env.magnitude.json | curl --noproxy '*' -fsS -H @- "$base/models"
curl --noproxy '*' -sS -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/json' --data-binary @chat.json "$base/chat/completions"
```

**Windows · PowerShell**

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/inference/v1"
$id = 'local:qwen4-35b-a3b-q2_k:3bce9f711bbd'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .env.magnitude.json | ConvertFrom-Json).network.apiKey }
$health = Invoke-RestMethod "$api/health" -NoProxy -MaximumRedirection 0
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
(Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile ./chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck).StatusCode
```

For synthetic chat and coding checks, see [short tests](EXPERIMENTS.md#short-tests).

</details>

<details>
<summary><strong>Sources and verification limits</strong></summary>

[ggml-org](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30) identifies [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920) (Apache 2.0) as the [source](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha). The [conversion](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) used [pcuenq’s calibration matrix](https://huggingface.co/pcuenq/qwen4-imatrix). Q2_K uses two bits for some expert tensors and higher precision for others. Accuracy can drop relative to Q4_K_M. Hashes identify the published files without certifying the training data or conversion process.

The Docker image revision matches the [signed Magnitude 0.3.47 commit](https://github.com/magnitudedev/magnitude/commit/174521b49471823fecfab06965fc6752ff6226dc). The [build workflow](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/.github/workflows/docker-image.yml) disables provenance and SBOM attestations. A revision label alone cannot establish binary provenance.

- Docker index · `sha256:213bb8af9e7114158fd7649f09de7248e9bb86e9d585ee5685bace4f691e43bb`
- Linux amd64 manifest · `sha256:554d2f1ba9f5e4897156bc179d26f9db63c65da0e1023b2aff94bf0e74341722`

</details>

**New experiments.** Check `git status --short --branch`, create one branch per test with `git switch -c prova/<engine>-<variant>-262k` and record results in [EXPERIMENTS.md](EXPERIMENTS.md). Keep keys, weights and state private. Switching branches leaves the running container unchanged.

To return to Basalt, stop `llm`, run `git switch main` and follow its README. Reset your client to `http://127.0.0.1:8080/v1`, `qwen4` and the key from `api-key.txt`.

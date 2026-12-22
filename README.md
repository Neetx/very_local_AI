# Qwen4 a 262k con Basalt

**Qwen4-35B-A3B** in un container Docker con chat web e API compatibili con OpenAI. Basalt 0.10.0 usa pesi Q2_K e cache KV NVFP4. Una richiesta alla volta, **262.144 token** tra input, ragionamento e risposta.

[Prima installazione su Linux e Windows](#installazione) · [Verifica delle API](#verifica-delle-api) · [Benchmark](EXPERIMENTS.md) · [Regole per gli agenti](AGENTS.md)

## Avvio rapido

Dopo la [prima installazione](#installazione), apri **Bash o PowerShell 7.4+** nella radice del repository.

<details>
<summary>Solo dopo i benchmark · ripristina le impostazioni per la chat</summary>

- Bash · `unset BASALT_Q2K_KV_VOLUME BASALT_KV_WRITE_FROM`
- PowerShell · `$env:BASALT_Q2K_KV_VOLUME = $env:BASALT_KV_WRITE_FROM = $null`

</details>

```sh
docker compose config --quiet && docker compose up -d --wait --no-build --pull never llm
docker compose ps
```

Quando compare `healthy`, apri [**http://127.0.0.1:8081/**](http://127.0.0.1:8081/), incolla la chiave di `api-key.txt` senza `Bearer` e seleziona **Chat**. Lascia **Salty** disattivato per parlare direttamente con Qwen4. La chiave sblocca anche la console di gestione. Evita di inserirla nell’URL.

Per fermare il servizio usa `docker compose stop llm`. Chat e API sono accessibili solo dal PC locale.

## Client OpenAI

Imposta l’URL di base `http://127.0.0.1:8080/v1`, il modello `qwen4` e la stessa chiave della chat.

| Esempio di richiesta | Ragionamento | Budget incluso nell’uscita | Uscita massima |
|---|---|---:|---:|
| [Chat](chat.json) | low | 2.048 | 8.192 |
| [Coding agent](coding-agent.json) | high | 8.192 | 32.768 |

I JSON sono esempi per `POST /v1/chat/completions`. Il client deve inviare i parametri a ogni turno. L’esempio di coding simula `read_file` senza accedere ai file del PC.

## Installazione

Servono circa **57 GB** per i pesi, più spazio per immagini e cache. Il [Compose](compose.yaml) è lo stesso per entrambi i sistemi. Su Linux nativo non serve WSL.

- **Linux x86-64** · Bash, OpenSSL, curl, [Docker Engine](https://docs.docker.com/engine/install/) con Buildx e Compose che supporti [`gpus: all`](https://docs.docker.com/reference/compose-file/container-spec/#gpus), driver NVIDIA compatibile con CUDA 13.2 e [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).
- **Windows x64** · PowerShell 7.4+, driver NVIDIA e Docker Desktop con WSL 2 e container Linux.

Il test completo è stato eseguito su Windows 11 con RTX 5070 Ti da 16 GB e 16 GB di RAM. Per Linux abbiamo verificato la sintassi Bash e la creazione della chiave in un container. Manca una prova completa su host Linux nativo.

<details>
<summary><strong>Prima installazione passo per passo</strong> · chiave, GPU, pesi e volumi</summary>

Dalla radice del repository, esegui solo il blocco del tuo sistema e prosegui nella stessa sessione con [immagine e GPU](#immagine-e-gpu). Fermati al primo errore.

**Linux · Bash**

Se Docker non vede la GPU dopo aver installato il Toolkit, [configura il runtime NVIDIA](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html#configuring-docker). Questi comandi valgono per Docker di sistema con systemd. Il riavvio può interrompere gli altri container.

```bash
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

Prepara la chiave e i nomi dei file e dei volumi.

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

Con Docker standard il [secret su file](https://docs.docker.com/reference/compose-file/container-spec/#secrets) mantiene i permessi dell’host. Se `id -u` è diverso da `1000`, verifica a chi appartiene l’UID 1000 prima di concedergli la lettura con `setfacl -m u:1000:r api-key.txt`. Procedi solo se è un account fidato.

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

### Immagine e GPU

```sh
docker compose config --quiet && docker compose build llm
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi "$image" -L
docker volume ls -q
```

Controlla che compaia la GPU prima di scaricare i pesi. Per i volumi già pronti passa direttamente alle verifiche.

### Pesi Q2_K

Se `qwen4-models` contiene già i tre GGUF (27,86 GB), vai alla [verifica](#verifica-dei-gguf). Per un volume vuoto scegli **una sola** delle due fonti.

**Download da ggml-org** alla revisione fissata. Il comando riprende anche un download interrotto della stessa revisione.

```sh
docker volume create qwen4-models
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl "$image" --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf'
```

**In alternativa**, copia i tre file già presenti in `models/`.

```sh
docker volume create qwen4-models
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp "$image" --update=none /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
```

### Verifica dei GGUF

Procedi solo con tre `OK` rispetto a [SHA256SUMS](SHA256SUMS), anche se i file erano già presenti.

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum "$image" -c /SHA256SUMS
```

### Conversione locale di Qwen4 per Basalt

Il [convertitore ufficiale](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/convert.py) conserva gli esperti Q2_K e converte alcune proiezioni in BF16. Prepara la sua immagine anche per verificare un pack esistente.

```sh
docker build --network=none --pull=false -t "$convert" -f Dockerfile.convert .
```

**Solo per un pack nuovo**, controlla la compatibilità, poi crea il volume e converti senza rete né GPU.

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

**Per ogni pack**, richiedi `verify: OK`, nessun tensore saltato e nessuna differenza imprevista. Confronta lo SHA-256 con [quello di riferimento](EXPERIMENTS.md#basalt).

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --cpus 2 --memory 2g --memory-swap 2g --tmpfs /tmp:rw,nosuid,nodev,size=128m -v qwen4-models:/models:ro -v "${volume}:/out:ro" "$convert" --verify "$dst" --gguf "$src" --workers 1
docker run --rm --pull never --network none --read-only --cap-drop ALL -v "${volume}:/out:ro" --entrypoint sha256sum "$convert" "$dst"
```

### Volume di stato

Crea il volume NVFP4 **solo se manca**. Lascialo vuoto per la chat. Gli stati su disco non sono cifrati e il salvataggio automatico delle conversazioni è disattivato. Tieni separati gli stati INT8.

```sh
docker volume create "$state" &&
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install "$image" -d -m 700 -o 1000 -g 1000 /state/conversations
```

Verifica i permessi (`700 1000:1000`) e la lettura della chiave (nessun errore), poi passa all’[avvio rapido](#avvio-rapido).

```sh
docker run --rm --pull never --network none --read-only --cap-drop ALL -v "${state}:/state:ro" --entrypoint stat "$image" -c '%a %u:%g' /state/conversations
docker compose run --rm --no-deps --entrypoint /usr/bin/test llm -r /run/secrets/api_key
```

</details>

## Verifica delle API

Controlla [lo stato](http://127.0.0.1:8080/health) (`loaded=true`). Con la chiave, `/v1/models` deve mostrare `qwen4` con `context_length=262152` (8 token riservati). La POST anonima deve restituire **401**.

<details>
<summary><strong>Comandi di verifica per Bash e PowerShell</strong></summary>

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
<summary><strong>Provenienza e limiti dei pesi</strong></summary>

[ggml-org](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30) dichiara come [origine](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920) (Apache 2.0). La [conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) usa la [calibrazione di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Q2_K può ridurre la precisione rispetto a Q4_K_M. Gli hash identificano i file pubblicati, senza certificarne la qualità.

Il [Dockerfile](Dockerfile) verifica la firma Minisign del manifest di Basalt, la revisione e i digest. Il [convertitore](Dockerfile.convert) usa un archivio separato con SHA-256 fissato, da un commit non firmato, e controlla `uv.lock` e `pyproject.toml` rispetto alla release. Il pack esclude visione e MTP.

</details>

**Nuove prove.** Controlla `git status --short --branch`, crea un branch per prova con `git switch -c prova/<motore>-<variante>-262k` e registra i risultati in [EXPERIMENTS.md](EXPERIMENTS.md). Cambiare branch lascia invariato il container. Mantieni privati chiavi, pesi e stati.

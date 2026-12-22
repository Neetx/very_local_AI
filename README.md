# Qwen4 con Tandem

Il branch `motore/tandem` usa tandem.cpp 0.7.3 con gli stessi GGUF Q2_K di llama.cpp. Per lo slot da **262.144 token** tiene gli esperti dei primi 17 strati sulla CPU, usa KV `q8_0` e disattiva la speculazione. Le prove Q4 con MTP sono [storiche](EXPERIMENTS.md#tandem).

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

[Installazione](#installazione) · [Verifica delle API](#verifica-delle-api) · [Esperimenti](EXPERIMENTS.md) · [Agenti](AGENTS.md)

## Avvio rapido

Con immagine, pesi, secret e volumi già pronti, esegui da PowerShell. Al primo utilizzo segui [Installazione](#installazione). Il servizio `llm` sostituisce l’eventuale motore della prova precedente. Attendi che le richieste siano concluse.

```powershell
docker compose config --quiet
if ($LASTEXITCODE) {throw "Controlla Compose"}
docker compose up -d --no-build --pull never llm
docker compose ps
```

Per fermare il servizio usa `docker compose stop llm`. Attendi `healthy` nella colonna dello stato prima di interrogare il server.

## Profili per chat e coding agent

| Richiesta | `reasoning_effort` | `reasoning_budget_tokens` | `max_tokens` | Input massimo con l'intera risposta riservata |
|---|---|---:|---:|---:|
| [Chat](chat.json), predefinita | `low` | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | `high` | 8.192 | 32.768 | 229.376 |

Il budget di ragionamento è incluso nell’uscita. Il limite complessivo comprende template, istruzioni, messaggi, schemi e risultati degli strumenti. Invia i campi del profilo a ogni turno. I due file JSON sono esempi per l’API. Il client simula `read_file` senza leggere file del PC.

## Installazione

Tutti i comandi partono dalla radice del repository in PowerShell 7.4 o successivo. Servono Docker Desktop con WSL 2 e container Linux, virtualizzazione attiva e driver NVIDIA compatibili. Controlla `docker version` e `docker compose version` prima di procedere.

Il [Dockerfile](Dockerfile) compila per Blackwell `sm_120` con CUDA 13.2.1.

Crea la chiave una sola volta. Se esiste già, lo stesso file viene riutilizzato.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
docker compose config --quiet
docker compose config --images
```

### Build locale

```powershell
wsl --version
docker version
docker compose version
docker compose config --quiet
docker compose build llm
$image = docker compose config --images
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi $image -L
```

### Pesi Q2_K

Servono i tre GGUF di ggml-org (27,86 GB). Se `qwen4-models` contiene già i file, passa alla [verifica](#verifica-dei-gguf). Se manca, crea il volume con `docker volume create qwen4-models`. Per un volume vuoto scegli una sola delle due fonti.

**Copia locale** dei tre file dalla cartella `models`.

```powershell
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image -n /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
if ($LASTEXITCODE) {throw 'Copia non completata'}
```

**Download** dalla revisione fissata. Usa `-C -` solo per riprendere file della stessa origine.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm --no-healthcheck --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
if ($LASTEXITCODE) {throw 'Download non completato'}
```

### Verifica dei GGUF

Controlla i tre hash in [SHA256SUMS](SHA256SUMS) prima di caricare il modello. Fermati se manca un file o se un hash non corrisponde.

```powershell
$image = docker compose config --images
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

### Volume di stato

Il servizio usa il volume esterno `qwen4-tandem-kv-073`. Il blocco crea la cartella privata solo sul volume nuovo. Su quello esistente controlla proprietario e permessi. Non importare stati da altri formati o versioni.

```powershell
$image = docker compose config --images
$state = 'qwen4-tandem-kv-073'
$existing = docker volume ls -q
if ($LASTEXITCODE) {throw 'Impossibile controllare i volumi'}
if ($state -notin $existing) {
    docker volume create $state
    if ($LASTEXITCODE) {throw 'volume'}
    docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/slots
    if ($LASTEXITCODE) {throw 'permessi'}
}
docker run --rm --no-healthcheck --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/slots
if($LASTEXITCODE){throw 'stat'}
```

Verifica `700 1000:1000`. Il contenuto non è cifrato. Salva solo il prefisso sintetico descritto in [EXPERIMENTS.md](EXPERIMENTS.md#preparare-la-sessione). Il riuso in memoria richiede lo stesso prefisso a ogni turno. Il salvataggio sul volume è esplicito.

Procedi con [Avvio rapido](#avvio-rapido) e [Verifica delle API](#verifica-delle-api).

## Verifica delle API

Attendi che il server sia pronto. La POST anonima deve restituire HTTP 401. Nelle misure di ripristino salta la chat di esempio, che occuperebbe lo slot.

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$health = Invoke-RestMethod "$api/health" -NoProxy -MaximumRedirection 0
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id
(Invoke-RestMethod "$api/props" -Headers $headers -NoProxy -MaximumRedirection 0).default_generation_settings.n_ctx
$anon = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile .\chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck
if ($anon.StatusCode -ne 401) {throw 'Verifica autenticazione'}
```

Verifica il modello `qwen4` e lo slot da 262.144 token.

Per la prova breve verifica l’orario atteso nella stessa sessione PowerShell. Per il secondo turno di coding usa [la procedura sintetica](EXPERIMENTS.md#misure-brevi).

```powershell
$chat = Invoke-RestMethod "$base/chat/completions" -Headers $headers -Method Post -ContentType application/json -InFile .\chat.json -NoProxy -MaximumRedirection 0
$chat.choices[0].message.content -match '11[:.]30'
$chat.usage | Select-Object prompt_tokens, completion_tokens
```

## Provenienza e verifiche

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/commit/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e), compilato localmente da commit non firmato. Il Dockerfile fissa il commit e lo SHA-256 dell'archivio. |
| CUDA | [NVIDIA CUDA](https://hub.docker.com/r/nvidia/cuda) 13.2.1, Ubuntu 24.04, immagini `devel` e `runtime` fissate per digest nel Dockerfile. |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

## File privati e nuove prove

Mantieni locali `api-key.txt`, `.env.magnitude.json`, pesi e stati delle conversazioni. Condividi il repository tramite Git. Prima di pubblicare controlla `git diff --cached --name-only`, la cronologia e `git check-ignore -v -- api-key.txt .env.magnitude.json`. Se una chiave è già stata committata, sostituiscila e bonifica la cronologia prima della pubblicazione.

Per una nuova variante usa `git status --short --branch` e `git switch -c prova/<motore>-<variante>-262k`. Annota parametri, limiti e risultati in [EXPERIMENTS.md](EXPERIMENTS.md). Un cambio di branch lascia invariato il container. A richieste concluse puoi fermarlo con `docker compose stop llm`. Per tornare al servizio predefinito usa `git switch main` e segui il README di Basalt. Ripristina nel client `http://127.0.0.1:8080/v1`, `qwen4` e la chiave di `api-key.txt`.

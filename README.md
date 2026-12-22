# Qwen4 con Magnitude

Il branch `motore/magnitude` usa Magnitude 0.3.47, GGUF Q2_K e un budget RAM del motore di 3 GiB. La chiave dedicata consente anche la gestione del servizio. Tienila separata dalla chiave degli altri motori. **Con WSL standard il test a 131.072 token è riuscito, quello a 262.000 ha esaurito la memoria.** Vedi i [limiti della prova](EXPERIMENTS.md#magnitude).

| Impostazione del client OpenAI | Valore su `motore/magnitude` |
|---|---|
| Base URL | `http://127.0.0.1:8080/inference/v1` |
| Modello | `local:qwen4-35b-a3b-q2_k:3bce9f711bbd` |
| Chiave API | Campo `network.apiKey` del file locale `.env.magnitude.json` |
| Richieste | `GET /models` e `POST /chat/completions` sulla base URL indicata |

[Installazione](#installazione) · [Verifica delle API](#verifica-delle-api) · [Esperimenti](EXPERIMENTS.md) · [Agenti](AGENTS.md)

## Avvio rapido

Con immagine, pesi, secret e volumi già pronti, esegui da PowerShell. Al primo utilizzo segui [Installazione](#installazione). Il servizio `llm` sostituisce l’eventuale motore della prova precedente. Attendi che le richieste siano concluse.

```powershell
docker compose config --quiet
if ($LASTEXITCODE) {throw "Controlla Compose"}
docker compose up -d --no-build --pull never llm
docker compose ps
```

Per fermare il servizio usa `docker compose stop llm`. Per caricare i pesi segui [Caricamento del modello](#caricamento-del-modello).

## Profili per chat e coding agent

| Corpo della richiesta | `reasoning_effort` | `thinking_budget_tokens` | `max_completion_tokens` | Input massimo con risposta intera riservata |
|---|---|---:|---:|---:|
| [Chat](chat.json) | `low` | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | `high` | 8.192 | 32.768 | 229.376 |

Il budget di ragionamento è incluso nell’uscita. Il limite complessivo comprende template, istruzioni, messaggi, schemi e risultati degli strumenti. Invia i campi del profilo a ogni turno. I due file JSON sono esempi per l’API. Il client simula `read_file` senza leggere file del PC.

## Installazione

Tutti i comandi partono dalla radice del repository in PowerShell 7.4 o successivo. Servono Docker Desktop con WSL 2 e container Linux, virtualizzazione attiva e driver NVIDIA compatibili. Controlla `docker version` e `docker compose version` prima di procedere.

L’immagine è fissata per digest nel [Compose](compose.yaml).

### Immagine Docker

```powershell
docker version
docker compose version
docker compose config --quiet
docker compose pull llm
$image = docker compose config --images
docker image inspect $image --format '{{.Os}}/{{.Architecture}} {{index .Config.Labels "org.opencontainers.image.revision"}}'
docker run --rm --gpus all --network none --entrypoint nvidia-smi $image -L
```

Verifica `linux/amd64`, revisione `174521b49471823fecfab06965fc6752ff6226dc` e RTX 5070 Ti. L'immagine include la CLI e il motore. Non servono installer aggiuntivi.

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

### Secret e volume di stato

[compose.yaml](compose.yaml) definisce l'unico servizio `llm`. [magnitude.json](magnitude.json) definisce contesto, modello senza drafter esterno, aggiornamenti automatici disattivati e rilascio del modello dopo tre minuti. Il campo della chiave nel file pubblico deve restare vuoto.

Solo se `.env.magnitude.json` manca, genera il secret a partire dal modello pubblico. Se esiste, conserva la chiave e verifica localmente che le opzioni corrispondano al modello pubblico.

```powershell
if (!(Test-Path -LiteralPath .\.env.magnitude.json)) {
    $config = Get-Content -Raw .\magnitude.json | ConvertFrom-Json
    $config.network.apiKey = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\.env.magnitude.json -ItemType File -Value ($config | ConvertTo-Json -Depth 8) | Out-Null
}
```

Crea il volume di stato dedicato e prepara la cartella di configurazione con UID 1000 prima che Docker vi monti il secret in sola lettura. Il comando è ripetibile.

```powershell
$image = docker compose config --images
docker volume create magnitude-q2k-data
docker run --rm --pull never --network none --user 1000:1000 --read-only --cap-drop ALL -v magnitude-q2k-data:/data --entrypoint mkdir $image -p /data/.magnitude
```

Esegui ora [Avvio rapido](#avvio-rapido).

### Caricamento del modello

Dopo `healthy` verifica CUDA, i pesi locali rilevati in automatico grazie a `LLAMA_CACHE=/models`, la quantizzazione e `256K (custom)`. La prima compilazione dei kernel può durare diversi minuti. Per seguire la preparazione controlla la voce `Runtime` in `models show`. `models load` richiede il caricamento e può tornare subito. Ripeti `models list --all` fino a `Ready` prima di impostare timeout brevi nel client.

```powershell
$id = 'local:qwen4-35b-a3b-q2_k:3bce9f711bbd'
docker compose exec -T llm magnitude hardware
docker compose exec -T llm magnitude models context $id
docker compose exec -T llm magnitude models show $id
docker compose exec -T llm magnitude models load $id
docker compose exec -T llm magnitude models list --all
```

## Verifica delle API

Attendi che il server sia pronto. La POST anonima deve restituire HTTP 401. Nelle misure di ripristino salta la chat di esempio, che occuperebbe lo slot.

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/inference/v1"
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\.env.magnitude.json | ConvertFrom-Json).network.apiKey }
$health = Invoke-RestMethod "$api/health" -NoProxy -MaximumRedirection 0
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
$anon = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile .\chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck
if ($anon.StatusCode -ne 401) {throw 'Verifica autenticazione'}
```

Controlla ID e finestra da 262.144 token. Questa è la capacità dichiarata dal server. Con la VM standard la richiesta piena ha esaurito la memoria.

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
| [Magnitude 0.3.47](https://github.com/magnitudedev/magnitude/commit/174521b49471823fecfab06965fc6752ff6226dc) | Commit firmato, revisione dell'immagine corrispondente. Immagine Docker Hub fissata per digest in Compose. Il [workflow](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/.github/workflows/docker-image.yml) disabilita attestazioni di provenienza e inventario SBOM. La corrispondenza dell'etichetta non prova da sola l'origine dei binari. |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

L'indice Docker è `sha256:213bb8af9e7114158fd7649f09de7248e9bb86e9d585ee5685bace4f691e43bb`. Il manifest `linux/amd64` è `sha256:554d2f1ba9f5e4897156bc179d26f9db63c65da0e1023b2aff94bf0e74341722`.

## File privati e nuove prove

Mantieni locali `api-key.txt`, `.env.magnitude.json`, pesi e stati delle conversazioni. Condividi il repository tramite Git. Prima di pubblicare controlla `git diff --cached --name-only`, la cronologia e `git check-ignore -v -- api-key.txt .env.magnitude.json`. Se una chiave è già stata committata, sostituiscila e bonifica la cronologia prima della pubblicazione.

Per una nuova variante usa `git status --short --branch` e `git switch -c prova/<motore>-<variante>-262k`. Annota parametri, limiti e risultati in [EXPERIMENTS.md](EXPERIMENTS.md). Un cambio di branch lascia invariato il container. A richieste concluse puoi fermarlo con `docker compose stop llm`. Per tornare al servizio predefinito usa `git switch main` e segui il README di Basalt. Ripristina nel client `http://127.0.0.1:8080/v1`, `qwen4` e la chiave di `api-key.txt`.

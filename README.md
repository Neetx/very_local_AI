# Qwen4 sulla RTX 5070 Ti

Un servizio Docker per chat di testo con **Qwen4-35B-A3B Q2_K** e **llama.cpp CUDA**. Un solo client alla volta può usare l'intera finestra di **262.144 token**, messaggi di sistema, template e risposta inclusi. Per esempio, con 8.192 token riservati alla risposta, l'input già formattato deve restare entro 253.952 token.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

Usa PowerShell nella cartella del repository. Se hai già Docker Desktop, `api-key.txt` e i tre file in `models`, **parti dal [passo 2](#2-prepara-il-volume)** dopo il riavvio di Windows. Se hai già popolato e verificato il volume, vai al [passo 3](#3-avvia-il-servizio).

## 1. Prima installazione

Su Windows 11 con driver NVIDIA aggiornato e virtualizzazione attiva, esegui da PowerShell come amministratore.

```powershell
wsl --install --no-distribution
```

Salva il lavoro e scegli **Start → icona di alimentazione → Aggiorna e riavvia** se disponibile. [Su alcune versioni di Windows 11](https://blogs.windows.com/windows-insider/2026/04/24/your-windows-update-experience-just-got-updated/) la voce **Riavvia** può rimandare le modifiche in sospeso. Se il menu non offre l'opzione di aggiornamento, controlla **Impostazioni → Windows Update** e usa **Riavvia ora** se richiesto.

Installa [Docker Desktop per Windows x86_64](https://docs.docker.com/desktop/setup/install/windows-install/) per il tuo utente, scegli WSL 2 e avvia Docker Desktop in modalità container Linux. Riapri PowerShell. Per [usare la GPU nel container](https://docs.docker.com/desktop/features/gpu/) basta il driver NVIDIA per Windows e il backend WSL 2. Docker gestisce la propria distribuzione Linux.

Genera la chiave **una sola volta**, se `api-key.txt` manca. Questo comando sovrascrive una chiave esistente.

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
[Convert]::ToBase64String($bytes) | Set-Content -Encoding ascii -NoNewline api-key.txt
```

Il file è in chiaro e ignorato da Git. Tienilo privato. Se lo sostituisci, aggiorna i client e ricrea il container con `docker compose up -d --force-recreate`.

## 2. Prepara il volume

Avvia Docker Desktop. Se compare `WslVirtualMachinePlatformNotEnabled`, controlla `wsl --status` e `Get-Service vmcompute`. Se il servizio manca e Windows deve ancora applicare le modifiche, completa il riavvio con aggiornamento descritto al [passo 1](#1-prima-installazione). Il servizio può risultare fermo finché Docker non lo avvia.

Aspetta che `docker version` mostri sia Client sia Server prima di scaricare l'immagine. La verifica GPU deve elencare la RTX 5070 Ti.

```powershell
wsl --version
docker version
docker compose version
docker compose config --quiet
docker compose pull
$image = docker compose config --images
docker run --rm --gpus all --network none --entrypoint nvidia-smi $image -L
docker volume create qwen4-models
```

Usa **una sola** delle due opzioni seguenti nella stessa finestra di PowerShell. Il [volume Linux](https://docs.docker.com/desktop/features/wsl/best-practices/) evita letture frequenti attraverso il filesystem Windows durante l'inferenza. I pesi occupano 25,95 GiB per copia, oltre all'immagine Docker.

**A. Hai già i tre GGUF nella cartella `models` del repository.** Copiali nel volume vuoto. La copia Windows resta intatta. La cartella deve contenere solo i tre file indicati in [SHA256SUMS](SHA256SUMS).

```powershell
docker run --rm --network none -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image -rv /src/. /models/
```

**B. Installazione da zero.** Scarica direttamente nel volume. `curl` è già nell'immagine del server. L'intervallo `[1-3]` indica i tre file.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
```

**Per entrambe le opzioni, verifica i file nel volume prima del primo avvio.** Se hai riaperto PowerShell, ripeti `$image = docker compose config --images`.

```powershell
docker run --rm --network none -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
```

Procedi solo se compaiono **tre righe con `OK`** e `$LASTEXITCODE` vale `0`. Se un hash differisce, fermati e riscarica il file dalla revisione indicata. Non correggere il manifest per far passare il controllo.

## 3. Avvia il servizio

```powershell
docker compose up -d
docker compose ps
docker compose logs -f llm
```

`Ctrl+C` interrompe la lettura dei log. Cerca il dispositivo CUDA, quanti strati sono sulla GPU e il contesto dello slot. L'immagine include il controllo `/health`. Al primo caricamento può rispondere `503` finché il modello non è pronto.

```powershell
$api = 'http://127.0.0.1:8080'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\api-key.txt).Trim() }
Invoke-RestMethod "$api/health"
(Invoke-RestMethod "$api/v1/models" -Headers $headers).data.id
(Invoke-RestMethod "$api/props" -Headers $headers).default_generation_settings.n_ctx
```

Attendi `status = ok`, poi verifica che il modello sia `qwen4` e lo slot abbia `262144` token. La salute del servizio è pubblica. La chat senza chiave deve invece restituire `401`.

```powershell
curl.exe -sS -o NUL -w "%{http_code}" -H "Content-Type: application/json" -d "{}" "$api/v1/chat/completions"
```

Prova la chat con la chiave nella stessa finestra.

```powershell
$body = @'
{
  "model": "qwen4",
  "messages": [{"role":"user","content":"Spiega in italiano come funziona una GPU in dieci righe."}],
  "reasoning_effort": "none",
  "max_tokens": 256,
  "stream": false
}
'@
$reply = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$reply.choices[0].message.content
$reply.usage
$reply.timings
```

`reasoning_effort: "none"` disattiva il ragionamento in questa richiesta di prova. Per misurare la velocità distingui `prompt_per_second` (lettura dell'input) da `predicted_per_second` (generazione). Se il client nasconde i tempi, leggi `prompt eval time` ed `eval time` in `docker compose logs --tail 60 llm`. Per valutare 262k serve inviare davvero un testo lungo e controllare `usage.prompt_tokens` e la risposta. Una chat breve verifica solo l'API.

Per arrestare e riavviare mantenendo i pesi nel volume esterno usa `docker compose down` e poi `docker compose up -d`.

## Prestazioni e memoria

Il PC esaminato il 21 dicembre 2026 monta un Ryzen 5 3600 (6 core, 12 thread), 2 × 8 GiB di RAM a 2666 MT/s, SSD NVMe e RTX 5070 Ti da 16 GB (driver 610.88) con Windows 11 Pro x64. Al controllo erano liberi circa 15 GiB di VRAM e 9,7 GiB di RAM. Windows e WSL condividono la RAM fisica. Il [limite predefinito di WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) è circa 8 GiB su questa macchina.

Sul PC di riferimento sono installati WSL 3.0.5, Docker Desktop 4.103.0, Docker CLI 29.10.2 e Compose 5.8.1. La versione del pacchetto WSL è distinta dalla modalità WSL 2.

**Stima di generazione per una richiesta, senza MTP**, con GPU libera e senza paginazione intensa.

| Input effettivo | Stima prima delle misure locali |
|---|---|
| Breve o medio, fino a circa 32k | 25–45 token/s |
| Vicino a 250k | 10–30 token/s, con molta incertezza |

Letture frequenti da SSD possono portare sotto questi intervalli o impedire di completare la richiesta. L'elaborazione di un input da 250k può richiedere diversi minuti prima del primo token. I 262.144 token sono un obiettivo di configurazione. La capacità effettiva e la qualità nel recupero di informazioni lontane richiedono una prova dedicata.

### Da quali prove derivano le scelte

- [akynte, stesso Q2_K e stessa revisione](https://gist.github.com/akynte/4f252e4a9fa3e152f7351f19c6837fb8) ha misurato 36,8 token/s su RTX 4060 Laptop con 61 GiB di RAM e prompt breve, usando la CPU per parte degli esperti. Da qui il punto di partenza di 512 token per batch e 128 per microbatch.
- [AI Model Specs, stessa 5070 Ti](https://stofy.org/measurements/qwen4-35b-a3b-rtx-5070-ti-16gb-ddr4) ha misurato 50,1 token/s con circa 120k token in ingresso e distribuzione automatica dei pesi. Aveva 32 GB di RAM, un Ryzen 7 5700X3D, Windows nativo e altri pesi (IQ3_XXS).
- [Mia's AI Lab, profili NVIDIA](https://github.com/MiaAI-Lab/Qwen4-35B-NVIDIA-GPUs-one-click-install) propone 295k solo testo su 16 GB con EXL3 da 2,5 bit. La [ricetta DGX Spark](https://github.com/MiaAI-Lab/Qwen4-35B-FP8-DGX-Spark) usa 128 GB di memoria unificata. Abbiamo ripreso la scelta di partire con testo e un margine di VRAM. Nessun launcher, fork o peso di quelle ricette è richiesto.

### Come regolare il servizio

- Il GGUF include una tabella di embedding PLE di circa 10,73 GiB. `mmap` e `--lazy-mode on` permettono di leggerla su richiesta. Restano circa 15,2 GiB di pesi, più cache e buffer. [Qwen4](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/849378c8db0d4537b7c6731738147378729d8920/config.json) ha dieci strati di attenzione con due teste KV da 256 elementi. A 262.144 token la sola cache K+V in `q8_0` richiede circa 2,66 GiB, prima dell'indice QSA, dello stato ricorrente e dei buffer.
- [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md) ripartisce i pesi con `--fit on`, cercando di lasciare 1.024 MiB di VRAM liberi. `--cache-ram 0` disattiva la cache aggiuntiva dei prompt. La [cache dinamica MoE](https://llama.app/docs/moe-cache) può aumentare le letture da SSD quando gli esperti superano la RAM della VM. Per questo resta disattivata.
- Se il servizio esaurisce la memoria, chiudi le applicazioni che impegnano la GPU, controlla `nvidia-smi` e `docker stats --no-stream`. Prova prima `--ubatch-size 64`. Se serve, prova `--ctx-size 131072`. Modifica un valore per volta in [compose.yaml](compose.yaml), applica con `docker compose up -d` e ripeti la stessa richiesta. Ridurre il contesto dimezza la parte lineare della cache, senza cambiare la dimensione dei pesi.

### Motori valutati per questa macchina

| Ordine | Motore | Motivo |
|---|---|---|
| 1 | [llama.cpp CUDA](https://github.com/ggml-org/llama.cpp/blob/master/docs/docker.md) | GGUF diretto, controllo della memoria e server in una sola immagine. |
| 2 | [Ollama](https://ollama.com/library/qwen4) | Avvio semplice, pacchetto da 37 GB e meno controllo sul posizionamento degli esperti. |
| 3 | [SGLang](https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B) | Il profilo da 16 GB richiede molta più RAM di sistema e prevede un contesto più corto. |
| 4 | [vLLM](https://recipes.vllm.ai/Qwen/Qwen4-35B-A3B) | Pensato per richieste concorrenti. Il profilo FP8 supera la VRAM disponibile. |
| 5 | [Transformers Serve](https://huggingface.co/docs/transformers/serve-cli/serving) | Supporto del modello originale, ma più dipendenze da gestire per questo hardware. |

## Provenienza e limiti di sicurezza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [llama.cpp b13559](https://github.com/ggml-org/llama.cpp/tree/6a72ead8115d17ffe8d37bd32d49cd1135548f96), immagine ufficiale GHCR CUDA 12.8.1 fissata per digest, [compilazione GitHub Actions](https://github.com/ggml-org/llama.cpp/actions/runs/50727010268) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Il container legge il volume in sola lettura e gira senza privilegi di root. `--offline` evita download automatici del server. La rete Docker mantiene la possibilità di uscire verso Internet. L'ascolto su `0.0.0.0` è interno al container. [La porta pubblicata da Docker](https://docs.docker.com/engine/network/port-publishing/) è limitata a `127.0.0.1`. Usa una versione recente di Docker Engine (28 o superiore). Non esporre questa API HTTP in LAN.

Per un aggiornamento, confronta `docker manifest inspect $image` e la build pubblicata con il nuovo digest. Per i GGUF, controlla la [lista dei file e gli hash LFS](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30). Aggiorna insieme revisione, nomi, hash e documentazione. Conserva il volume precedente fino alla prova della nuova versione.

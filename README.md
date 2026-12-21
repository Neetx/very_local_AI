# Qwen4 sulla RTX 5070 Ti

Un servizio Docker per chat di testo con **Qwen4-35B-A3B Q2_K** e **llama.cpp CUDA**. La configurazione riserva a un solo client una finestra di **262.144 token**, messaggi di sistema, template e risposta inclusi. Per esempio, con 8.192 token riservati alla risposta, l'input già formattato deve restare entro 253.952 token.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

Usa PowerShell nella cartella del repository. Se hai già Docker Desktop, `api-key.txt` e i tre file in `models`, **parti dal [passo 2](#2-prepara-il-volume)** dopo il riavvio di Windows. Se hai già popolato e verificato il volume, vai al [passo 3](#3-avvia-il-servizio).

## Un branch per ogni prova

`main` conserva la configurazione di riferimento. Prima di cambiare motore, pesi o parametri per un esperimento, crea un branch `prova/<motore>-<variante>` dalla configurazione che vuoi confrontare. Per una nuova prova a finestra piena puoi usare `git switch -c prova/llama-cpp-variante-262k`. La prova iniziale è nel commit `a636019`.

Registra nello stesso branch configurazione, risultati e limiti. Chat e coding agent sono due verifiche della stessa configurazione quando cambiano solo i parametri della richiesta. Il cambio di branch aggiorna i file su disco. Per applicarlo al servizio usa `docker compose up -d` dopo aver preparato l'immagine del branch. Per tornare alla versione di riferimento, salva le modifiche, esegui `git switch main` e poi `docker compose up -d`. Il volume dei pesi e la chiave restano locali.

### Prove a finestra piena

Il contesto configurato di llama.cpp in questo branch è di 262.144 token. Le misure a finestra piena con 262.000 token di input e 144 di output sono documentate separatamente. Leggi il README del branch prima di passare al servizio corrispondente, ad esempio con `git show prova/basalt-cache-262k:README.md`.

- `prova/basalt-cache-262k` usa il pack NVFP4 di Basalt su WSL standard. Il primo test completo è durato 158,05 s.
- `prova/basalt-nvfp4-262k` è il controllo senza riuso dello stato durante il ragionamento. Ha impiegato 341,81 s.
- `prova/tandem-batch-262k` usa Unsloth UD-Q4_K_XL, testa MTP Q8_0 separata e batch di 8.192 su WSL standard.
- `prova/tandem-udq4-mtp-batch-262k` richiede WSL temporaneamente a 10 GiB.
- `prova/magnitude-q2k-wsl10` richiede WSL temporaneamente a 10 GiB, una chiave separata e il percorso API specifico di Magnitude.

Le prove fallite di Tandem con batch automatico restano nella cronologia ai commit `2c30063` e `9961e15`. Evita di avviarle sulla macchina di riferimento.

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
docker run --rm --no-healthcheck --network none -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image -rv --update=none /src/. /models/
```

**B. Installazione da zero.** Scarica direttamente nel volume. `curl` è già nell'immagine del server. L'intervallo `[1-3]` indica i tre file.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm --no-healthcheck -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
```

**Per entrambe le opzioni, verifica i file nel volume prima del primo avvio.** Se hai riaperto PowerShell, ripeti `$image = docker compose config --images`.

```powershell
docker run --rm --no-healthcheck --network none --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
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
  "messages": [{"role":"user","content":"Spiega in italiano, in tre frasi brevi, a cosa serve una GPU. Usa un esempio pratico."}],
  "reasoning_effort": "none",
  "temperature": 0,
  "max_tokens": 256,
  "stream": false
}
'@
$reply = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$reply.choices[0].message.content
$reply.usage
$reply.timings
```

`reasoning_effort: "none"` disattiva il ragionamento in questa richiesta di prova. `temperature: 0` rende il confronto tra risposte più ripetibile. Il server conserva le sue impostazioni per le altre richieste. Se il client nasconde i tempi, leggi `prompt eval time` ed `eval time` in `docker compose logs --tail 60 llm`.

Per arrestare e riavviare mantenendo i pesi nel volume esterno usa `docker compose down` e poi `docker compose up -d`.

## Prestazioni e memoria

Il PC esaminato il 21 dicembre 2026 monta un Ryzen 5 3600 (6 core, 12 thread), 2 × 8 GiB di RAM a 2666 MT/s, SSD NVMe e RTX 5070 Ti da 16 GB (driver 610.88) con Windows 11 Pro x64. Al controllo erano liberi circa 15 GiB di VRAM e 9,7 GiB di RAM. Windows e WSL condividono la RAM fisica. Il [limite predefinito di WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) è circa 8 GiB su questa macchina.

Sul PC di riferimento sono installati WSL 3.0.5, Docker Desktop 4.103.0, Docker CLI 29.10.2 e Compose 5.8.1. La versione del pacchetto WSL è distinta dalla modalità WSL 2.

### Risultato sul PC di riferimento

Il 21 dicembre 2026 il server `b13559-6a72ead81` ha caricato Q2_K con CUDA, uno slot da 262.144 token e nessun modello ausiliario. Verificati `/health`, elenco modelli, chat, streaming fino a `[DONE]` e rifiuto HTTP 401 della stessa POST senza chiave. Dopo le prove Docker indicava 4,58 GiB su 7,71 GiB per il container. Sulla scheda erano occupati 15.010 MiB totali, incluso il desktop, con 988 MiB liberi.

| Prova di chat | Input totale (in cache) | Output | Lettura input nuovo | Generazione | Tempo totale |
|---|---:|---:|---:|---:|---:|
| Prima richiesta dopo l'avvio | 36 (0) | 256 | 5,7 tok/s | 31,4 tok/s | 14,51 s |
| Tre frasi, [parametri Qwen per risposte dirette](https://huggingface.co/Qwen/Qwen4-35B-A3B#best-practices) | 45 (13) | 69 | 43,8 tok/s | 36,3 tok/s | 2,63 s |
| Stesso testo, `temperature: 0` come nell'esempio | 45 (41) | 79 | 11,5 tok/s | 43,3 tok/s | 2,16 s |

Sono risposte singole. La prima ha raggiunto il limite di output e ha mescolato italiano e inglese. La seconda conteneva parole scorrette. La terza ha risposto in italiano in tre frasi complete. Il riuso del prompt cambia tra le prove, quindi i tempi non isolano l'effetto della temperatura. `prompt_per_second` considera solo i token elaborati da zero. `predicted_per_second` misura la generazione.

**Contesto lungo ancora da verificare.** Il server alloca la finestra richiesta. Le prove brevi non misurano il tempo per caricare 250k token né quanto bene il modello recuperi informazioni lontane. Per verificarlo servono un documento di lunghezza nota, il conteggio `usage.prompt_tokens` e una domanda con risposta controllabile. Non estrapolare i tempi della tabella a un documento di queste dimensioni.

### Da quali prove derivano le scelte

- [akynte, stesso Q2_K e stessa revisione](https://gist.github.com/akynte/4f252e4a9fa3e152f7351f19c6837fb8) ha misurato 36,8 token/s su RTX 4060 Laptop con 61 GiB di RAM e prompt breve, usando la CPU per parte degli esperti. Da qui il punto di partenza di 512 token per batch e 128 per microbatch.
- [AI Model Specs](https://stofy.org/measurements/qwen4-35b-a3b-rtx-5070-ti-16gb-ddr4) ha provato la 5070 Ti con un Ryzen 7 5700X3D, 32 GB di RAM e Windows nativo. A circa 120k token di input, sullo stesso GGUF IQ3_XXS, la cache degli esperti di llama.cpp ha aumentato la generazione da 50,1 a 56,2 token/s ma ha allungato l'attesa del primo token da 72 a 117 secondi. Strata ha riorganizzato lo stesso file e ottenuto 151,6 token/s con 36 secondi di attesa. Basalt ha raggiunto 177,4 token/s con altri pesi NVFP4 e DFlash 2.
- [tandem.cpp v0.7.0](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riporta 266 token/s contro 111 di Strata v0.2.30 con RTX 5070 Ti e 16 GB di RAM, i5-12400F, Unsloth UD-Q4_K_XL e predizione di più token (MTP). Nella prova separata con 16k token in ingresso, Strata ha risposto prima (4–7 secondi contro 11,6). Sono misure degli autori del fork. Non ho trovato una prova equivalente con 262k token effettivi nei 7,7 GiB che Docker vede su questo PC.

### Come regolare il servizio

- Il GGUF include una tabella di embedding PLE di circa 10,73 GiB. `mmap` e `--lazy-mode on` permettono di leggerla su richiesta. Restano circa 15,2 GiB di pesi, più cache e buffer. [Qwen4](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/849378c8db0d4537b7c6731738147378729d8920/config.json) ha dieci strati di attenzione con due teste KV da 256 elementi. A 262.144 token la sola cache K+V in `q8_0` richiede circa 2,66 GiB, prima dell'indice QSA, dello stato ricorrente e dei buffer.
- [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md) ripartisce i pesi con `--fit on`, cercando di lasciare 1.024 MiB di VRAM liberi. `--cache-ram 0` disattiva la cache aggiuntiva dei prompt. La [cache dinamica MoE](https://llama.app/docs/moe-cache) può aumentare le letture da SSD quando gli esperti superano la RAM della VM. Per questo resta disattivata.
- Se il servizio esaurisce la memoria, chiudi le applicazioni che impegnano la GPU, controlla `nvidia-smi` e `docker stats --no-stream`. Prova prima `--ubatch-size 64`. Se serve, prova `--ctx-size 131072`. Modifica un valore per volta in [compose.yaml](compose.yaml), applica con `docker compose up -d` e ripeti la stessa richiesta. Ridurre il contesto dimezza la parte lineare della cache, senza cambiare la dimensione dei pesi.

### Quali motori valutare per una singola GPU

L'ordine tiene conto di tracciabilità dei file, facilità di avvio in Docker e memoria disponibile. I risultati di velocità sopra dipendono anche da quantizzazione, prompt e metodo di generazione.

| Priorità | Motore | Vantaggio e limite su questo PC |
|---|---|---|
| 1 | [llama.cpp CUDA](https://github.com/ggml-org/llama.cpp/blob/master/docs/docker.md) | Un'immagine del progetto e GGUF dello stesso team. Si può provare la [cache automatica degli esperti](https://llama.app/docs/moe-cache) (`--moe-cache-fit`) con gli stessi file e misurare anche il tempo al primo token. |
| 2 | [tandem.cpp](https://github.com/ewhacc/tandem.cpp) | Il fork riusa gli esperti frequenti sulla GPU e può leggere il prompt strato per strato per ridurre gli accessi a SSD. È il candidato più vicino per hardware. Richiede verifica della build e della [memoria bloccata in WSL](https://docs.nvidia.com/cuda/wsl-user-guide/index.html#known-limitations-for-linux-cuda-applications). |
| 3 | [Strata](https://github.com/Niko1221/Strata/blob/main/docs/DOCKER.md) | Immagine Docker, prefetch degli esperti e possibilità di spostare parte della cache KV in RAM. La preparazione dei file può scaricare componenti aggiuntivi. Verificare anche quelli. |
| 4 | [ExLlamaV3 con TabbyAPI](https://github.com/theroyallab/tabbyAPI#docker) | Il [profilo Mia da 2,5 bit](https://github.com/MiaAI-Lab/Qwen4-35B-NVIDIA-GPUs-one-click-install#what-the-launcher-picks-for-your-gpu) stima 295k solo testo con cache a 4 bit. Servono pesi EXL3 e una prova effettiva di qualità e memoria a 262k. |
| 5 | [Basalt](https://github.com/jesdga95/basalt/blob/main/docs/models/qwen4-35b-a3b.md) | Profilo STQ da 3 bit per schede da 16 GB a 262.144 token. I risultati NVFP4 sopra riguardano un altro profilo. Richiede pesi dedicati e la verifica dei componenti per la generazione speculativa. |

[Ollama](https://ollama.com/library/qwen4) offre meno controllo sulla ripartizione degli esperti. I profili pubblicati per [SGLang](https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B) e [vLLM](https://recipes.vllm.ai/Qwen/Qwen4-35B-A3B) richiedono più memoria. La [ricetta DGX Spark di Mia](https://github.com/MiaAI-Lab/Qwen4-35B-FP8-DGX-Spark) presuppone 128 GB di memoria unificata.

## Provenienza e limiti di sicurezza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [llama.cpp b13559](https://github.com/ggml-org/llama.cpp/tree/6a72ead8115d17ffe8d37bd32d49cd1135548f96), immagine ufficiale GHCR CUDA 12.8.1 fissata per digest, [compilazione GitHub Actions](https://github.com/ggml-org/llama.cpp/actions/runs/50727010268) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Il container legge il volume in sola lettura e gira senza privilegi di root. `--offline` evita download automatici del server. La rete Docker mantiene la possibilità di uscire verso Internet. L'ascolto su `0.0.0.0` è interno al container. [La porta pubblicata da Docker](https://docs.docker.com/engine/network/port-publishing/) è limitata a `127.0.0.1`. Usa una versione recente di Docker Engine (28 o superiore). Non esporre questa API HTTP in LAN.

Per un aggiornamento, confronta `docker manifest inspect $image` e la build pubblicata con il nuovo digest. Per i GGUF, controlla la [lista dei file e gli hash LFS](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30). Aggiorna insieme revisione, nomi, hash e documentazione. Conserva il volume precedente fino alla prova della nuova versione.

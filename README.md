# Qwen4 su RTX 5070 Ti con tandem.cpp

Questo branch prova [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/releases/tag/v0.7.3) con **Qwen4-35B-A3B Q2_K** e un solo servizio Docker. Chat e coding agent condividono uno slot da **262.144 token**. Una richiesta lunga tiene occupato lo slot fino alla fine.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

## Come usa Qwen4 la RTX 5070 Ti del progetto Tandem

Il [README degli autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riporta una 5070 Ti da 16 GB con 16 GB di RAM e i5-12400F, DDR4 e NVMe PCIe 4.0. Non c'è una riga specifica per 15 GB. Il server sul PC locale vede 15,9 GiB di VRAM totale, circa 15.011 MiB liberi nella verifica diagnostica e 7,7 GiB di RAM in WSL.

- La misura di **266 tok/s** è di Tandem v0.7.0. Un utente, partenza a freddo e generazione greedy. La colonna del tempo al primo token riporta **11,6 s** con un prompt da 16k. [I risultati storici](https://github.com/ewhacc/tandem.cpp/blob/main/docs/results.md) separano le misure di generazione breve da quelle con prompt lunghi.
- Il [registro del launcher](https://github.com/ewhacc/tandem.cpp/blob/main/tandem-run.py#L50-L72) sceglie `unsloth/Qwen4-35B-A3B-GGUF`, due file `UD-Q4_K_XL` (circa 33,7 GiB complessivi) e `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` (1,9 GiB). Gli autori raccomandano la testa aggiornata il 7 dicembre. Questi file non sono stati scaricati. Prima di usarli serve approvazione e verifica della provenienza e degli hash.
- La [guida ai parametri](https://github.com/ewhacc/tandem.cpp/blob/main/docs/tuning.md#what-tandem-server-adds) parte da uno slot e 16.384 token, con cache automatica per gli esperti. Con la testa separata aggiunge `--spec-type draft-mtp --spec-draft-sampling probabilistic --spec-draft-n-max 3 -bs` e colloca `token_embd.weight` su CUDA0. Usa `LLAMA_MTP_DRAFT_VOCAB=100000`, `LLAMA_MOE_DRAFT_CUT=auto` e `LLAMA_MOE_VRAM_FREQ=auto`. L'esempio con `-lm none` si riferisce a **64 GB di RAM**. Per 16 GB le regole del launcher mantengono `mmap` e aggiungono `--cache-ram 0`.

### Verifica locale del solo piano

Nel branch `prova/tandem-q2k-piano-16k` si verifica cosa sceglierebbe il launcher con i GGUF approvati. Usa l'immagine del passo 2 e il volume del passo 3. Questo comando non avvia il server né modifica Compose.

```powershell
$image = docker compose config --images
docker run --rm --pull never --network none --gpus all --read-only --cap-drop ALL --security-opt no-new-privileges:true -v qwen4-models:/models:ro $image --tandem-plan -m /models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf
```

Il piano della v0.7.3 locale è `-ngl 99 -c 16384 -cmoe --moe-cache-mib auto -np 1 --cache-ram 0`, con i file mappati e senza draft. Nessun benchmark a 16k su questo branch. Con 16.384 token totali una risposta da 32.768 token sarebbe impossibile. Il servizio e le misure seguenti riguardano il profilo da 262.144 token del branch di partenza.

## Esito della variante con cache per frequenza

Su `prova/tandem-q2k-freq`, `--batch-size 512`, `--ubatch-size 256` e margine 768 MiB restano come nella variante `prova/tandem-q2k-wsl`. Lì Tandem ha rifiutato il blocco di RAM per gli esperti, perché non ha riconosciuto una mappatura dal file. Qui `LLAMA_MOE_VRAM_FREQ=auto` consente di conservare gli esperti più frequenti. A 262.144 token e Q2_K, la build v0.7.3 `b0-24fcb784` ha caricato lo slot CUDA in 10,9 s.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Chat | 87 (0) | 228 | 8,9 | 3,8 | 69,11 s |
| Richiesta di `read_file` | 262 (0) | 28 | 51,1 | 4,2 | 11,79 s |
| Correzione | 330 (289) | 204 | 16,8 | 7,6 | 29,29 s |

La chat ha risposto con le 11:30 e l'agente ha richiesto il file corretto, proposto un ciclo che conserva lo zero e due assert validi. Verificati `/health`, modelli, HTTP 401, streaming, budget di ragionamento a 32 e limite totale a 8 token. Si osservano ancora molte letture. Per l'uso quotidiano è preferibile `prova/llama-cpp-q2k-profili` a questa variante.

**Se hai già il volume e la chiave di `main`**, apri PowerShell nella cartella del repository, passa a `prova/tandem-q2k-freq` ed esegui il [passo 2](#2-compila-il-server). Salta la copia dei pesi, ricontrolla i tre hash e passa al [passo 4](#4-avvia-e-verifica). Se il servizio è già attivo, vai ai [profili](#profili-per-chat-e-coding-agent).

## Un branch per ogni prova

Prima di ogni esperimento crea un branch `prova/<motore>-<variante>`. Per esempio, se parti da questa prova per cambiare la cache, esegui `git switch -c prova/tandem-q2k-cache`. Tieni nello stesso branch configurazione, risultati e limiti. Chat e coding agent variano solo la richiesta HTTP e si verificano sullo stesso server.

- `main` conserva la versione di riferimento e la ricerca sui cinque motori. La prima prova è in `prova/llama-cpp-q2k`.
- `prova/llama-cpp-q2k-profili` conserva il confronto su llama.cpp con i due profili attivi. Per ripristinarlo usa `git switch prova/llama-cpp-q2k-profili` e `docker compose up -d`.
- `prova/tandem-q2k` contiene la build e le misure di Tandem. Per riprenderla, usa `git switch prova/tandem-q2k`.
- Il cambio di branch aggiorna i file su disco. Per ripristinare il servizio di riferimento salva le modifiche della prova e dai questi comandi. La chiave e il volume esterno restano al loro posto.

```powershell
git switch main
docker compose up -d
docker compose ps
```

## Profili per chat e coding agent

| Richiesta | `reasoning_effort` | `reasoning_budget_tokens` | `max_tokens` | Input massimo con l'intera risposta riservata |
|---|---|---:|---:|---:|
| [Chat](chat.json), predefinita | `low` | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | `high` | 8.192 | 32.768 | 229.376 |

Incolla i tre campi della riga scelta nel corpo JSON di **ogni** POST. Il server usa la riga chat se il client omette i campi. Per un agente che usa un SDK OpenAI con `extra_body` passa `reasoning_budget_tokens` in quel dizionario. Se il client scarta l'estensione, resta il budget di 2.048 anche inviando `high`. Evita `medium` con il template di questo modello.

- [Qwen4](https://huggingface.co/Qwen/Qwen4-35B-A3B#thinking-control) può rispondere direttamente ai compiti semplici. `low` privilegia la rapidità, `high` lascia più spazio per valutare codice e risultati degli strumenti. I due profili usano i parametri di campionamento suggeriti da Qwen per il ragionamento.
- Il [budget di ragionamento](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/common/reasoning-budget.cpp) si applica a ciascun blocco. Il [limite totale](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/tools/server/server-context.cpp#L2313) include ragionamento, testo finale e richieste di strumenti. Sono valori per singola risposta, modificabili dal client. Non costituiscono quote rigide di sessione.
- Conta anche template, istruzioni, cronologia, schemi JSON e risultati degli strumenti. Per il coding tieni l'input formattato sotto 220.000 token e comprimi la cronologia prima del turno successivo. Usa lo streaming per risposte lunghe. Con `finish_reason: length` controlla che il testo sia completo e scarta eventuali chiamate a funzione troncate.
- `--reasoning-format deepseek` separa `reasoning_content` dal testo finale. Mostra solo `content` e gestisci `tool_calls` nel client. Il server non esegue azioni sul PC.

## 1. Prima installazione

Su Windows 11 con driver NVIDIA aggiornato e virtualizzazione attiva, esegui da PowerShell come amministratore.

```powershell
wsl --install --no-distribution
```

Salva il lavoro e scegli **Start → icona di alimentazione → Aggiorna e riavvia** se disponibile. [Su alcune versioni di Windows 11](https://blogs.windows.com/windows-insider/2026/04/24/your-windows-update-experience-just-got-updated/) la voce **Riavvia** può rimandare le modifiche in sospeso. Se il menu non offre l'opzione di aggiornamento, controlla **Impostazioni → Windows Update** e usa **Riavvia ora** se richiesto.

Installa [Docker Desktop per Windows x86_64](https://docs.docker.com/desktop/setup/install/windows-install/) per il tuo utente, scegli WSL 2 e avvia Docker Desktop in modalità container Linux. Riapri PowerShell. Per [usare la GPU nel container](https://docs.docker.com/desktop/features/gpu/) basta il driver NVIDIA per Windows e il backend WSL 2. Docker gestisce la propria distribuzione Linux.

Genera la chiave **una sola volta**, se `api-key.txt` manca. Il comando seguente scrive solo se il file è assente.

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
New-Item -Path .\api-key.txt -ItemType File -Value ([Convert]::ToBase64String($bytes)) | Out-Null
```

Il file è in chiaro e ignorato da Git. Tienilo privato. Se lo sostituisci, aggiorna i client e ricrea il container con `docker compose up -d --force-recreate`.

## 2. Compila il server

Controlla che Docker Desktop usi WSL 2 e che `docker version` mostri anche il server. Se compare `WslVirtualMachinePlatformNotEnabled`, completa gli aggiornamenti di Windows e il riavvio del passo 1.

```powershell
wsl --version
docker version
docker compose version
docker compose config --quiet
docker compose build llm
$image = docker compose config --images
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi $image -L
```

Il [Dockerfile](Dockerfile) compila per Blackwell `sm_120` con CUDA 13.2.1. La prima build scarica diversi GB e usa tre processi per contenere la RAM occupata. Usa un driver per Windows compatibile con questa versione CUDA. Non serve installare il toolkit su Windows. La verifica GPU deve elencare la RTX 5070 Ti.

## 3. Prepara i pesi

Se `docker volume inspect qwen4-models` trova il volume già popolato passa direttamente alla **verifica**. Altrimenti crea il volume con `docker volume create qwen4-models`. Per popolarlo, scegli **una sola** opzione. I GGUF occupano 25,95 GiB per copia. Il volume Linux evita letture ripetute attraverso il filesystem Windows.

**A. Hai già i tre GGUF nella cartella `models` del repository.** Copiali nel volume vuoto. La copia Windows resta intatta. La cartella deve contenere solo i tre file indicati in [SHA256SUMS](SHA256SUMS).

```powershell
docker run --rm --no-healthcheck --user 0:0 --network none -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image -rv --update=none /src/. /models/
```

**B. Installazione da zero.** Scarica direttamente nel volume. `curl` è già nell'immagine del server. L'intervallo `[1-3]` indica i tre file.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm --no-healthcheck --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
```

**Verifica** sempre il volume prima del primo avvio. Se hai riaperto PowerShell, ripeti `$image = docker compose config --images`.

```powershell
docker run --rm --no-healthcheck --network none --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
```

Procedi solo se compaiono **tre righe con `OK`** e `$LASTEXITCODE` vale `0`. Se un hash differisce, fermati e riscarica il file dalla revisione indicata. Non correggere il manifest per far passare il controllo.

I due comandi di popolamento usano `--user 0:0` per scrivere nel volume vuoto. La verifica e il servizio leggono i file come `1000:1000`. Non copiare nulla sul volume se contiene già i pesi.

## 4. Avvia e verifica

```powershell
docker compose up -d --no-build --pull never
docker compose ps
```

L'avvio sostituisce il servizio della prova precedente. Attendi lo stato `healthy`. Durante il caricamento `/health` può rispondere con HTTP 503. Usa PowerShell 7 per le richieste seguenti.

```powershell
$api = 'http://127.0.0.1:8080'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\api-key.txt).Trim() }
Invoke-RestMethod "$api/health"
(Invoke-RestMethod "$api/v1/models" -Headers $headers).data.id
(Invoke-RestMethod "$api/props" -Headers $headers).default_generation_settings.n_ctx
curl.exe -sS -o NUL -w "%{http_code}" -H "Content-Type: application/json" --data-binary "@chat.json" "$api/v1/chat/completions"
```

Attendi `ok`, `qwen4`, `262144` e `401`. L'ultima richiesta è volutamente priva di chiave. Invia la stessa richiesta autenticata e verifica testo finale, conteggi e velocità.

```powershell
$chat = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -InFile .\chat.json
$chat.choices[0].message.content
$chat.usage
$chat.timings
```

La risposta attesa è **11:30**. Prova il coding agent nella stessa finestra. Lo strumento `read_file` è solo una dichiarazione nel JSON. Il modello deve richiedere `src/example.py` e il client decide se soddisfare la richiesta.

```powershell
$agent = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -InFile .\coding-agent.json
$agent.choices[0].finish_reason
$agent.choices[0].message.tool_calls.function
```

Con l'esito `tool_calls` controlla che ci sia una sola richiesta `read_file` per `src/example.py`. Per provare il secondo turno usa un sorgente fittizio. I comandi inviano una stringa in memoria, senza leggere il file richiesto né eseguire il codice di risposta.

```powershell
$question = Get-Content -Raw .\coding-agent.json | ConvertFrom-Json
$message = $agent.choices[0].message
$code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
$question.messages += @($message, @{role='tool'; tool_call_id=$message.tool_calls[0].id; content=$code})
$body = $question | ConvertTo-Json -Depth 20 -Compress
$fix = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$fix.choices[0].message.content
```

Il difetto sta in `or -1`, che sostituisce anche lo zero. La correzione deve conservare il primo pari e restituire `-1` quando manca. Verifica gli assert proposti prima di usare la modifica.

Per fermare il servizio usa `docker compose down`. Per riavviarlo usa `docker compose up -d --no-build`.

## Configurazione e misure locali

Sul PC di riferimento Windows 11 Pro usa un Ryzen 5 3600, 16 GiB DDR4 a 2666 MT/s, SSD NVMe e RTX 5070 Ti da 16 GB con driver 610.88. La VM di Docker vede 7,71 GiB di RAM. La prova usa WSL 3.0.5 in modalità WSL 2, Docker Desktop 4.103.0, Docker CLI 29.10.2 e Compose 5.8.1.

Il [file Compose](compose.yaml) abilita Flash Attention, cache KV `q8_0`, pesi mappati in memoria con caricamento su richiesta e sei thread CPU. La tabella di embedding PLE occupa circa 10,73 GiB. La sola cache K+V a 262.144 token occupa circa 2,66 GiB, prima degli indici e dei buffer. Il [launcher di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/tools/server/tandem-main.cpp) sceglie quanto spazio dedicare agli esperti sulla GPU. `--moe-cache-margin-mib 768` riserva un margine per il desktop. Per controllare il piano senza avviare un secondo server, usa questi comandi a servizio fermo.

```powershell
$cfg = docker compose config --format json | ConvertFrom-Json
$paramsT = [string[]]$cfg.services.llm.command
docker run --rm --pull never --network none --gpus all -e LLAMA_MOE_VRAM_FREQ=auto --read-only -v qwen4-models:/models:ro $cfg.services.llm.image --tandem-plan @paramsT
```

### Risultati del branch iniziale `prova/tandem-q2k` del 21 dicembre 2026

Il piano della build `b0-24fcb784` (v0.7.3) ha riconosciuto i tre GGUF come un unico MoE da 256 esperti e ha aggiunto `-ngl 99 -cmoe --moe-cache-mib auto`. Il modello si è caricato in 17,4 secondi. Il servizio usa `stop_grace_period: 90s` per permettere a Docker di terminare il server anche dopo una lunga inattività.

Entrambi i motori usano Q2_K, 262.144 token di contesto, le stesse richieste e il sorgente del passo 4. La chat è la prima richiesta dopo l'avvio. Ogni riga è una risposta singola, senza seed fissato. I contenuti e la loro lunghezza variano. La lettura considera solo i token di input nuovi. La generazione include il ragionamento. I tempi sono misurati dal client.

| Motore e richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Tandem · chat | 87 (0) | 151 | 7,1 | 3,6 | 53,96 s |
| Tandem · richiesta di `read_file` | 262 (0) | 45 | 66,2 | 16,9 | 6,78 s |
| Tandem · correzione | 347 (306) | 561 | 20,0 | 9,2 | 62,93 s |
| llama.cpp b13559 · chat | 87 (0) | 162 | 6,4 | 28,5 | 19,34 s |
| llama.cpp b13559 · richiesta di `read_file` | 262 (0) | 48 | 83,5 | 39,0 | 4,47 s |
| llama.cpp b13559 · correzione | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s |

Nel caricamento diagnostico senza rete e senza chiave si vedono 41/41 strati affidati a CUDA, 2.720 MiB di cache KV e altri 680 MiB per una seconda cache. Il microbatch automatico è di 4.096 token. La cache GPU degli esperti misura 6.846,94 MiB su 12.480 MiB. Restano 5.633 MiB di esperti fuori dalla GPU e il server usa il caricamento delle pagine su richiesta.

Il riferimento con gli stessi profili è nel branch `prova/llama-cpp-q2k-profili`, commit `f46c5bb`. In questa prova Tandem ha prodotto molto più traffico di lettura di quanto consentirebbe un uso fluido. Durante la terza richiesta `docker stats` indicava già 152 GB di letture cumulative del container. Non sono necessariamente tutte letture fisiche da SSD. I [266 tok/s pubblicati dagli autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riguardano altri pesi e la predizione di più token (MTP). Qui `--spec-type none` esclude modelli ausiliari.

I due motori hanno indicato le 11:30, chiesto `read_file` per il percorso previsto e proposto una correzione con due assert. Tandem ha proposto di distinguere l'assenza del valore con un oggetto sentinella. Il test copre una chiamata simulata e il turno successivo. Non esegue codice. Verificati lo slot CUDA, `/health`, `/v1/models`, HTTP 401 senza chiave e lo streaming fino a `[DONE]`.

Con un budget di prova di 32 token, `/tokenize` ha ricontato 32 token di ragionamento. Il modello ha sbagliato un calcolo con questo budget ridotto e lo ha risolto con i valori normali. Con `max_tokens: 8` ha restituito otto token, `finish_reason: length` e testo finale vuoto. `/apply-template` ha confermato che il valore predefinito equivale a `low` e che `high` cambia il prompt. `/props` mostra `n_predict: -1` nei parametri generici del task. I valori per le richieste sono definiti nella riga di comando e nei due esempi JSON. Non sono stati generati 32.768 token in una singola risposta.

Il contesto configurato e i token letti davvero vanno distinti. Una richiesta breve non consente di stimare il tempo al primo token o la qualità del recupero delle informazioni con 250.000 token di input.

## Provenienza e limiti di sicurezza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/commit/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e), compilato localmente da commit non firmato. Il Dockerfile fissa il commit e lo SHA-256 dell'archivio. |
| CUDA | [NVIDIA CUDA](https://hub.docker.com/r/nvidia/cuda) 13.2.1, Ubuntu 24.04, immagini `devel` e `runtime` fissate per digest nel Dockerfile. |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Il container legge il volume in sola lettura e gira senza privilegi di root. `--offline` evita download automatici del server. La rete Docker mantiene la possibilità di uscire verso Internet. L'ascolto su `0.0.0.0` è interno al container. [La porta pubblicata da Docker](https://docs.docker.com/engine/network/port-publishing/) è limitata a `127.0.0.1`. Usa una versione recente di Docker Engine (28 o superiore). Non esporre questa API HTTP in LAN.

La build esclude chiave e pesi dal contesto con [.dockerignore](.dockerignore). La compilazione avviene senza rete, senza UI precompilata e senza esecuzione di sottoprocessi integrata nel server. Il download dei pacchetti APT usa gli indici firmati correnti. Un'altra build può quindi produrre un'immagine diversa. Il controllo dell'archivio rileva cambiamenti rispetto al file verificato, senza garantire l'affidabilità del fork.

Prima di aggiornare controlla la [release](https://github.com/ewhacc/tandem.cpp/releases), il commit, il nuovo archivio e i digest delle basi NVIDIA. Verifica gli [hash LFS dei pesi](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30). Aggiorna insieme revisione, nomi, hash e documentazione in un nuovo branch.

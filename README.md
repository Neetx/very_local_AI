# Tandem con gli stessi GGUF Q2_K di llama.cpp a 262k

[Esperimenti](EXPERIMENTS.md) · [Istruzioni per gli agenti](AGENTS.md) · [File privati](#file-da-mantenere-privati)

In radice trovi **Q2_K statico con cache persistente a 262k**. L’[indice Tandem](EXPERIMENTS.md#tandem) conserva anche la variante Q4 con MTP a 262k (`6dbfa95`), i profili automatici e i test a contesto ridotto. Vedi la [replica dei 266 tok/s](EXPERIMENTS.md#replica-del-benchmark-tandem) e le [letture degli esperti](EXPERIMENTS.md#letture-di-tandem).

**[Confronto dei cinque profili](EXPERIMENTS.md#risultati-a-confronto)** · [Comandi e metodo di misura](EXPERIMENTS.md#metodo-di-misura)

[Confronto a pesi identici](EXPERIMENTS.md#prove-con-i-gguf-q2_k) · [Procedura per i cinque turni](EXPERIMENTS.md#preparare-la-sessione)

Il ramo parte da `9b85823` e aggiunge persistenza esplicita, mantenendo la ripartizione degli esperti della prova statica. I file [SHA256SUMS](SHA256SUMS), [chat.json](chat.json) e [coding-agent.json](coding-agent.json) sono identici a quelli di `motore/llama-cpp`. Nessun modello ausiliario o MTP. I dati dei profili precedenti sono riportati nelle [misure storiche](EXPERIMENTS.md#prime-prove-con-tandem).

Questo branch prova [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/releases/tag/v0.7.3) con **Qwen4-35B-A3B Q2_K** e un solo servizio Docker. Chat e coding agent condividono uno slot da **262.144 token**. Una richiesta lunga tiene occupato lo slot fino alla fine.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

**Se hai già il volume GGUF `qwen4-models` e la chiave `api-key.txt`**, apri PowerShell nella cartella del repository, passa a `motore/tandem` ed esegui il [passo 2](#2-compila-il-server). Salta la copia dei pesi, ricontrolla i tre hash e prepara il [volume di stato](#volume-per-il-prefisso-sintetico) prima di passare al [passo 4](#4-avvia-e-verifica). Se il servizio è già attivo, vai ai [profili](#profili-per-chat-e-coding-agent).

## Un branch per ogni prova

Prima di una nuova variante controlla `git status --short --branch` e apri un branch temporaneo `prova/<motore>-<variante>`. Registra configurazione, comandi, misure e limiti. Chat e coding con parametri per richiesta possono condividere lo stesso branch. Alla chiusura conserva i commit nel branch del motore e aggiorna [l'indice](EXPERIMENTS.md#chiusura-delle-prove). Le prove precedenti restano consultabili con `git show`.

Git cambia i file su disco. Controlla il servizio effettivo con `docker compose ps`. Per tornare a Basalt Q2_K a 262k usa `main` e segui il relativo README. Il profilo originario di llama.cpp è conservato nel commit `bff8a97`. Per i passaggi tra configurazioni vedi [come orientarsi](EXPERIMENTS.md#come-orientarsi).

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

### Volume per il prefisso sintetico

I tre file del volume `qwen4-models` sono quelli di llama.cpp. Il volume di stato è privato di questa versione di Tandem. Non caricare file salvati con un’altra build o da terzi. Memorizza solo il prefisso sintetico descritto in [Cache persistente](EXPERIMENTS.md#preparare-il-prefisso). I token permettono di risalire al testo. Il salvataggio e il ripristino sono manuali.

Se il volume esiste già, esegui le prime due assegnazioni e solo l’ultimo controllo con `stat`. Per crearlo da zero usa l’immagine verificata.

```powershell
$image = docker compose config --images
$state = 'qwen4-tandem-kv-073'
if ($state -in (docker volume ls -q)){throw 'volume esistente'}
docker volume create $state
if($LASTEXITCODE){throw 'volume'}
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/slots
if($LASTEXITCODE){throw 'permessi'}
docker run --rm --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/slots
if($LASTEXITCODE){throw 'stat'}
```

Prima di avviare verifica `700 1000:1000`. L’utente 0 è usato esclusivamente durante la creazione della directory. L’utente del servizio resta 1000.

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

## Come ripetere il ciclo da cinque turni

Con il servizio pronto prepara la sessione sintetica come descritto in [Cache persistente](EXPERIMENTS.md#preparare-la-sessione). Usa i blocchi di llama.cpp per la [preparazione del prefisso](EXPERIMENTS.md#preparare-il-prefisso) e il [ripristino](EXPERIMENTS.md#ripristinare-lo-slot) con il nome del file che hai effettivamente creato **in questo volume**. Dopo il ripristino riprendi dai [turni di coding](EXPERIMENTS.md#turni-di-coding). Per i parametri e i controlli specifici di Tandem consulta [Prove Q2_K](EXPERIMENTS.md#prove-con-i-gguf-q2_k).

## Configurazione e misure locali

Sul PC di riferimento Windows 11 Pro usa un Ryzen 5 3600, 16 GiB DDR4 a 2666 MT/s, SSD NVMe e RTX 5070 Ti da 16 GB con driver 610.88. La VM di Docker vede 7,71 GiB di RAM. La prova usa WSL 3.0.5 in modalità WSL 2, Docker Desktop 4.103.0, Docker CLI 29.10.2 e Compose 5.8.1.

[Compose](compose.yaml) mantiene gli esperti dei primi **17 strati sulla CPU**. Il resto va sulla GPU, con Flash Attention, cache KV `q8_0`, batch da 512 e microbatch da 128. `--n-cpu-moe 17` disattiva la scelta automatica della cache degli esperti del [launcher](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/tools/server/tandem-main.cpp). La tabella di embedding PLE di circa 10,73 GiB è mappata per la lettura su richiesta. Il server usa sei thread e non carica modelli ausiliari.

Il piano è verificabile senza credenziali con l'immagine del passo 2 e il volume del passo 3.

```powershell
$cfg = docker compose config --format json | ConvertFrom-Json
$paramsT = [string[]]$cfg.services.llm.command
docker run --rm --pull never --network none --gpus all --read-only -v qwen4-models:/models:ro $cfg.services.llm.image --tandem-plan @paramsT
```

Vedi le [prove di ripartizione degli esperti](EXPERIMENTS.md#prime-prove-con-tandem) e la [replica dei benchmark degli autori](EXPERIMENTS.md#replica-del-benchmark-tandem).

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

## File da mantenere privati

Genera la chiave solo sul PC che esegue il servizio. I file `api-key.txt` e `.env.magnitude.json` restano locali anche quando cambi branch. Mantieni separati i due segreti. Prima di condividere modifiche, verifica i file pronti per il commit e controlla che Git ignori entrambe le credenziali. Il secondo comando mostra solo regole e percorsi.

```powershell
git diff --cached --name-only
git check-ignore -v -- api-key.txt .env.magnitude.json
```

Condividi il repository tramite Git. Evita di distribuire la cartella di lavoro come archivio, perché può includere chiavi, pesi, cache o copie di sicurezza. Se una chiave entra nella cronologia, revocala o sostituiscila e rimuovila dalle revisioni interessate prima di condividere il repository. Aggiungere una regola a `.gitignore` lascia invariati i commit precedenti.

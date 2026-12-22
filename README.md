# Qwen4 con cache persistente su llama.cpp

[Esperimenti](EXPERIMENTS.md) · [Istruzioni per gli agenti](AGENTS.md) · [File privati](#file-da-mantenere-privati)

In radice trovi **llama.cpp con Q2_K originale e salvataggio esplicito dello slot**. Per la versione senza persistenza (`fa7bd62`) e i test iniziali vedi l’[indice llama.cpp](EXPERIMENTS.md#llamacpp).

**[Confronto dei cinque profili](EXPERIMENTS.md#risultati-a-confronto)** · [Comandi e metodo di misura](EXPERIMENTS.md#metodo-di-misura)

Branch `motore/llama-cpp`. La conversazione attiva riutilizza il prefisso in memoria. Per conservarlo tra avvii, salva **solo un prefisso approvato** nello slot 0 e ripristinalo esplicitamente dal volume Docker. Il [confronto in cinque turni con Basalt](EXPERIMENTS.md#cache-persistente-e-coding) separa il tempo richiesto una sola volta dalla latenza dei turni successivi.

Un servizio Docker per chat e coding agent testuali con **Qwen4-35B-A3B Q2_K** e **llama.cpp CUDA**. Un solo client alla volta può usare l'intera finestra di **262.144 token**, messaggi di sistema, template e risposta inclusi. Per esempio, con 8.192 token riservati alla risposta, l'input già formattato deve restare entro 253.952 token.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

Usa PowerShell nella cartella del repository. Se hai già Docker Desktop, `api-key.txt` e i tre file in `models`, **parti dal [passo 2](#2-prepara-il-volume)** dopo il riavvio di Windows. Se i pesi sono già verificati, prepara prima il [volume della cache](#volume-della-cache). Se anche la cache è pronta, vai al [passo 3](#3-avvia-il-servizio).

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
- Il [budget di ragionamento](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/common/reasoning-budget.cpp) si applica a ciascun blocco. Il [limite totale](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/server-context.cpp) include ragionamento, testo finale e richieste di strumenti. Sono valori per singola risposta, modificabili dal client. Non costituiscono quote rigide di sessione.
- Conta anche template, istruzioni, cronologia, schemi JSON e risultati degli strumenti. Per il coding tieni l'input formattato sotto 220.000 token e comprimi la cronologia prima del turno successivo. Usa lo streaming per risposte lunghe. Con `finish_reason: length` controlla che il testo sia completo e scarta eventuali chiamate a funzione troncate.
- `--reasoning-format deepseek` separa `reasoning_content` dal testo finale. Mostra solo `content` e gestisci `tool_calls` nel client. Il server non esegue azioni sul PC.

## 1. Prima installazione

Su Windows 11 con driver NVIDIA aggiornato e virtualizzazione attiva, esegui da PowerShell come amministratore.

```powershell
wsl --install --no-distribution
```

Salva il lavoro e scegli **Start → icona di alimentazione → Aggiorna e riavvia** se disponibile. [Su alcune versioni di Windows 11](https://blogs.windows.com/windows-insider/2026/04/24/your-windows-update-experience-just-got-updated/) la voce **Riavvia** può rimandare le modifiche in sospeso. Se il menu non offre l'opzione di aggiornamento, controlla **Impostazioni → Windows Update** e usa **Riavvia ora** se richiesto.

Installa [Docker Desktop per Windows x86_64](https://docs.docker.com/desktop/setup/install/windows-install/) per il tuo utente, scegli WSL 2 e avvia Docker Desktop in modalità container Linux. Riapri PowerShell. Per [usare la GPU nel container](https://docs.docker.com/desktop/features/gpu/) basta il driver NVIDIA per Windows e il backend WSL 2. Docker gestisce la propria distribuzione Linux.

Genera la chiave **una sola volta**, se `api-key.txt` manca. Il comando scrive solo se il file è assente.

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
New-Item -Path .\api-key.txt -ItemType File -Value ([Convert]::ToBase64String($bytes)) | Out-Null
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

### Volume della cache

Il volume `qwen4-llamacpp-kv-b13559` deve essere distinto da `qwen4-models`. L’immagine del servizio contiene già `install`. Solo al primo avvio, dopo aver preparato l’immagine, crea una directory privata per l’UID 1000. Se il volume esiste già, verifica proprietario e permessi con l’ultimo comando prima di riutilizzarlo.

```powershell
$image = docker compose config --images
$vol='qwen4-llamacpp-kv-b13559'
if ($vol -in (docker volume ls -q)){throw 'volume già presente, verificare prima di riutilizzare'}
docker volume create $vol
if($LASTEXITCODE){throw 'volume'}
docker run --rm --pull never --no-healthcheck --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${vol}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/slots
if($LASTEXITCODE){throw 'permessi'}
docker run --rm --pull never --no-healthcheck --network none --user 1000:1000 -v "${vol}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/slots
```

Verifica che il risultato sia `700 1000:1000`. L’UID 0 viene usato solo per creare la directory richiesta nel volume nuovo. Il servizio resta senza privilegi, con filesystem radice e pesi in sola lettura. I file di stato contengono i token del prefisso, dai quali si può ricostruire il testo. Restano nel volume locale anche dopo `docker compose down`. Evita dati privati, log reali, credenziali e cronologie di risposta. Non importare file di stato da altri sistemi.

## 3. Avvia il servizio

```powershell
docker compose up -d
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

Per fermare il servizio usa `docker compose down`. Per riavviarlo usa `docker compose up -d`.

## Come riutilizzare il contesto

Con il servizio attivo, il client OpenAI deve inviare lo stesso prefisso e accodare i messaggi del turno successivo. Mantieni invariati sistema, strumenti, template e livello di ragionamento. Rimanda le risposte dell’assistente e gli ID delle chiamate come ricevuti. Conserva l’eventuale ragionamento solo in memoria per la durata del turno di lavoro. Evita data, ora o contatori variabili all’inizio della richiesta.

- Invia `cache_prompt=true` e `chat_template_kwargs.preserve_reasoning=true` per il confronto. Usa una conversazione per volta. La cache non sostituisce la cronologia inviata dal client.
- Alla prima preparazione completa le [operazioni di salvataggio](EXPERIMENTS.md#preparare-il-prefisso) con il solo materiale sintetico, prima della chat. Dopo un riavvio carica il file con il [ripristino](EXPERIMENTS.md#ripristinare-lo-slot). Il server non salva né carica automaticamente una sessione dal disco.
- Gli endpoint di gestione sono `POST /slots/0?action=save` e `POST /slots/0?action=restore` sulla radice HTTP. Sono specifici di llama.cpp e usano il Bearer locale. Il monitoraggio GET è disabilitato. Non distribuire la chiave a terzi.
- Se il prefisso è nuovo o cambia la build, la quantizzazione, il template o il formato della cache, crea un nuovo stato. Non sovrascrivere quello precedente. Verifica `usage.prompt_tokens_details.cached_tokens`, `timings.cache_n` e `timings.prompt_n` dopo il primo invio.
- Per un agente che deve poter generare tutti i 32.768 token, mantieni al massimo 229.376 token in ingresso. Il test di saturazione usa un margine minore e risposte brevi.

## Prestazioni e memoria

Il PC esaminato il 21 dicembre 2026 monta un Ryzen 5 3600 (6 core, 12 thread), 2 × 8 GiB di RAM a 2666 MT/s, SSD NVMe e RTX 5070 Ti da 16 GB (driver 610.88) con Windows 11 Pro x64. Al controllo erano liberi circa 15 GiB di VRAM e 9,7 GiB di RAM. Windows e WSL condividono la RAM fisica. Il [limite predefinito di WSL](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) è circa 8 GiB su questa macchina.

Sul PC di riferimento sono installati WSL 3.0.5, Docker Desktop 4.103.0, Docker CLI 29.10.2 e Compose 5.8.1. La versione del pacchetto WSL è distinta dalla modalità WSL 2.

### Risultato della prova con persistenza

Abbiamo preparato una volta 260.768 token in 19 min 19 s, salvataggio incluso. Il file sintetico occupa 3,50 GiB. Dopo aver ricreato il container, il ripristino ha richiesto 3,025 s e le cinque richieste altri 23,738 s. Per la prima richiesta il server ha elaborato solo 32 token nuovi. L’ultima ha generato 144 token a 41,59 tok/s dopo 262.000 token di ingresso. Nel [confronto con Basalt](EXPERIMENTS.md#cache-persistente-e-coding) sono riportati anche i tempi senza uno stato già pronto.

Le [prime prove con llama.cpp](EXPERIMENTS.md#prime-prove-con-llamacpp) riportano i profili, i tempi e la selezione iniziale dei motori.

### Come regolare il servizio

- Il GGUF include una tabella di embedding PLE di circa 10,73 GiB. `mmap` e `--lazy-mode on` permettono di leggerla su richiesta. Restano circa 15,2 GiB di pesi, più cache e buffer. [Qwen4](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/849378c8db0d4537b7c6731738147378729d8920/config.json) ha dieci strati di attenzione con due teste KV da 256 elementi. A 262.144 token la sola cache K+V in `q8_0` richiede circa 2,66 GiB, prima dell'indice QSA, dello stato ricorrente e dei buffer.
- [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md) ripartisce i pesi con `--fit on`, cercando di lasciare 1.024 MiB di VRAM liberi. `--cache-ram 0` disattiva la cache RAM aggiuntiva. Restano attivi lo slot e i due checkpoint di contesto. `--slot-save-path /state/slots/` permette il salvataggio esplicito sul volume. La [cache dinamica MoE](https://llama.app/docs/moe-cache) può aumentare le letture da SSD quando gli esperti superano la RAM della VM. Per questo resta disattivata.
- Se il servizio esaurisce la memoria, chiudi le applicazioni che impegnano la GPU, controlla `nvidia-smi` e `docker stats --no-stream`. Mantieni la finestra da 262.144 e modifica un parametro per volta su un branch dedicato.

## Provenienza e limiti di sicurezza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [llama.cpp b13559](https://github.com/ggml-org/llama.cpp/tree/6a72ead8115d17ffe8d37bd32d49cd1135548f96), immagine ufficiale GHCR CUDA 12.8.1 fissata per digest, [compilazione GitHub Actions](https://github.com/ggml-org/llama.cpp/actions/runs/50727010268) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Il container legge il volume in sola lettura e gira senza privilegi di root. `--offline` evita download automatici del server. La rete Docker mantiene la possibilità di uscire verso Internet. L'ascolto su `0.0.0.0` è interno al container. [La porta pubblicata da Docker](https://docs.docker.com/engine/network/port-publishing/) è limitata a `127.0.0.1`. Usa una versione recente di Docker Engine (28 o superiore). Non esporre questa API HTTP in LAN.

Per un aggiornamento, confronta `docker manifest inspect $image` e la build pubblicata con il nuovo digest. Per i GGUF, controlla la [lista dei file e gli hash LFS](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30). Aggiorna insieme revisione, nomi, hash e documentazione. Conserva il volume precedente fino alla prova della nuova versione.

## File da mantenere privati

Genera la chiave solo sul PC che esegue il servizio. I file `api-key.txt` e `.env.magnitude.json` restano locali anche quando cambi branch. Mantieni separati i due segreti. Prima di condividere modifiche, verifica i file pronti per il commit e controlla che Git ignori entrambe le credenziali. Il secondo comando mostra solo regole e percorsi.

```powershell
git diff --cached --name-only
git check-ignore -v -- api-key.txt .env.magnitude.json
```

Condividi il repository tramite Git. Evita di distribuire la cartella di lavoro come archivio, perché può includere chiavi, pesi, cache o copie di sicurezza. Se una chiave entra nella cronologia, revocala o sostituiscila e rimuovila dalle revisioni interessate prima di condividere il repository. Aggiungere una regola a `.gitignore` lascia invariati i commit precedenti.

# Qwen4 su RTX 5070 Ti con tandem.cpp

Questo branch prova [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/releases/tag/v0.7.3) con **Qwen4-35B-A3B Q2_K** e un solo servizio Docker. Chat e coding agent condividono uno slot da **262.144 token**. Una richiesta lunga tiene occupato lo slot fino alla fine.

| Impostazione del client OpenAI | Valore |
|---|---|
| Base URL | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave API | Contenuto del file locale `api-key.txt` |
| Endpoint | `GET /v1/models` e `POST /v1/chat/completions`, anche in streaming |

**Se hai già il volume e la chiave di `main`**, apri PowerShell nella cartella del repository, passa a `prova/tandem-q2k-idle` ed esegui il [passo 2](#2-compila-il-server). Salta la copia dei pesi, ricontrolla i tre hash e passa al [passo 4](#4-avvia-e-verifica). Se il servizio è già attivo, vai ai [profili](#profili-per-chat-e-coding-agent).

**Risorse a riposo.** Dopo 180 secondi senza attività [il server scarica il modello e la cache KV](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/tools/server/README.md#sleeping-on-idle). L'API resta disponibile. La prima richiesta successiva paga il costo del ricaricamento e della rilettura del prompt. Il client deve rimandare la cronologia necessaria a ogni turno. Per un agente che resta a lungo in attesa tra una chiamata e l'altra, `prova/tandem-q2k-statico` mantiene il modello caricato. Windows ha raggiunto il 97–98% della memoria impegnabile durante l'uso. Controlla **Gestione attività → Prestazioni → Memoria → Vincolata** prima di aprire altri programmi pesanti.

## Un branch per ogni prova

Prima di ogni esperimento crea un branch `prova/<motore>-<variante>`. Se vuoi cambiare la cache, ad esempio, esegui `git switch -c prova/tandem-q2k-cache`. Tieni nello stesso branch configurazione, risultati e limiti. Chat e coding agent variano solo la richiesta HTTP e si verificano sullo stesso server.

- `main` conserva la versione di riferimento e la ricerca sui cinque motori. La prima prova è in `prova/llama-cpp-q2k`.
- `prova/llama-cpp-q2k-profili` conserva il confronto su llama.cpp con i due profili attivi. Per ripristinarlo usa `git switch prova/llama-cpp-q2k-profili` e `docker compose up -d`.
- `prova/tandem-q2k-idle` è la configurazione di questo README. Gli altri branch di Tandem sono descritti nelle [misure locali](#configurazione-e-misure-locali).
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
(Invoke-RestMethod "$api/props" -Headers $headers).is_sleeping
curl.exe -sS -o NUL -w "%{http_code}" -H "Content-Type: application/json" --data-binary "@chat.json" "$api/v1/chat/completions"
```

Controlla `ok`, `qwen4`, `262144`, lo stato di sospensione (`False` appena avviato) e `401`. L'ultima richiesta è volutamente priva di chiave. Invia la stessa richiesta autenticata e verifica testo finale, conteggi e velocità.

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

[Compose](compose.yaml) mantiene gli esperti dei primi **17 strati sulla CPU**. Il resto va sulla GPU, con Flash Attention, cache KV `q8_0`, batch da 512 e microbatch da 128. `--n-cpu-moe 17` disattiva la scelta automatica della cache degli esperti del [launcher](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/tools/server/tandem-main.cpp). La tabella di embedding PLE di circa 10,73 GiB è mappata per la lettura su richiesta. Il server usa sei thread e non carica modelli ausiliari.

Il piano è verificabile senza credenziali con l'immagine del passo 2 e il volume del passo 3.

```powershell
$cfg = docker compose config --format json | ConvertFrom-Json
$paramsT = [string[]]$cfg.services.llm.command
docker run --rm --pull never --network none --gpus all --read-only -v qwen4-models:/models:ro $cfg.services.llm.image --tandem-plan @paramsT
```

### Risultati del 21 dicembre 2026

Il file [chat.json](chat.json) è la prima richiesta dopo l'avvio. Seguono i due turni del [coding agent](coding-agent.json) descritti al passo 4. Le misure usano Q2_K e uno slot da 262.144 token. Ogni riga è una chiamata, con campionamento e senza seed fissato. La velocità di lettura riguarda solo l'input nuovo. Quella di generazione include il ragionamento. I tempi sono misurati dal client.

| Motore e richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Tandem con sospensione · chat | 87 (0) | 208 | 32,1 | 42,0 | 7,65 s |
| Tandem con sospensione · richiesta di `read_file` | 262 (0) | 46 | 177,3 | 42,8 | 2,54 s |
| Tandem con sospensione · correzione | 348 (307) | 613 | 70,4 | 43,6 | 14,62 s |
| Tandem statico · chat | 87 (0) | 239 | 19,6 | 31,6 | 11,98 s |
| Tandem statico · richiesta di `read_file` | 262 (0) | 44 | 129,8 | 44,1 | 3,02 s |
| Tandem statico · correzione | 346 (305) | 244 | 89,3 | 45,5 | 5,81 s |
| llama.cpp b13559 · chat | 87 (0) | 162 | 6,4 | 28,5 | 19,34 s |
| llama.cpp b13559 · richiesta di `read_file` | 262 (0) | 48 | 83,5 | 39,0 | 4,47 s |
| llama.cpp b13559 · correzione | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s |

Tandem v0.7.3 `b0-24fcb784` usa la stessa ripartizione fissa nei due branch. Il caricamento ha richiesto 10,2 s sul branch con sospensione e 12,1 s su `prova/tandem-q2k-statico`. Le misure iniziano dopo il caricamento. La sospensione non accelera la generazione. La chat ha indicato le 11:30 e l'agente ha richiesto il percorso corretto, proposto un ciclo che restituisce anche zero e fornito due assert validi. Controllo manuale su un esempio. Il codice non è stato eseguito. La differenza rispetto a llama.cpp `b13559-6a72ead81` è piccola rispetto alla variabilità possibile. I tempi dipendono anche dalla lunghezza della risposta e dallo stato della cache disco.

Su `prova/tandem-q2k-statico`, in un'altra richiesta di chat a modello caldo, con `temperature: 0`, 87 token in ingresso e 230 generati, abbiamo misurato 62,9 tok/s in lettura e 44,6 tok/s in generazione. Solo impostare il campionamento greedy si è quindi rivelato insufficiente per avvicinarsi ai numeri degli autori.

**Input lungo su `prova/tandem-q2k-statico`.** Con 16.316 token nuovi e 17 generati, Tandem ha letto 338,0 tok/s e generato 33,6 tok/s. Il primo frammento di risposta è arrivato dopo 48,32 s, il testo visibile dopo 48,60 s. Il modello ha recuperato esattamente il codice richiesto. Il test usa un testo sintetico ripetitivo a server caldo. Non è stato eseguito un test con la finestra quasi piena. Per ripetere il controllo di recupero con il profilo chat, nella stessa finestra di PowerShell usa questi comandi. I tempi nella risposta sono quelli del server. Per la latenza del primo frammento usa un client in streaming.

```powershell
$request = Get-Content -Raw .\chat.json | ConvertFrom-Json
$line = "Il servizio di collaudo ha completato la verifica ordinaria senza segnalare anomalie.`n"
$request.messages[0].content = "Nel registro seguente cerca il codice della sola eccezione. Restituisci solo quel codice.`n" + $line * 427 + "Eccezione di rilascio, codice VELA-5931.`n" + $line * 428 + "Quale codice era indicato per l'eccezione di rilascio?"
$body = $request | ConvertTo-Json -Depth 8
$long = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$long.choices[0].message.content
$long.usage
$long.timings
```

Verificati lo slot CUDA, `/health`, `/v1/models`, HTTP 401 senza chiave e lo streaming fino a `[DONE]`. Con un budget ridotto a 32 token, `/tokenize` ha ricontato 32 token di ragionamento e il modello ha sbagliato un calcolo risolto con i valori normali. Con `max_tokens: 8` ha restituito otto token e `finish_reason: length`. `/apply-template` ha confermato il valore predefinito `low` e un prompt diverso per `high`. `/props` mostra `n_predict: -1` nei parametri generici del task. I limiti sono nella riga di comando e nei JSON. La prova non ha generato un'intera risposta di 32.768 token.

### Ripetizione e memoria di Windows

Al secondo avvio di `prova/tandem-q2k-statico` il modello si è caricato in 14,1 s. Chat e coding hanno restituito di nuovo i risultati previsti. In un caso il modello ha proposto anche una seconda implementazione, benché la richiesta ne prevedesse una. Il client deve verificare le modifiche.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Chat | 87 (0) | 190 | 19,5 | 32,5 | 10,29 s |
| Richiesta di `read_file` | 262 (0) | 46 | 107,2 | 41,4 | 3,74 s |
| Correzione | 348 (307) | 297 | 78,5 | 43,8 | 7,32 s |

Con il modello caricato, Windows è arrivato al 97–98% del [limite di memoria impegnabile](https://learn.microsoft.com/en-us/troubleshoot/windows-client/performance/how-to-determine-the-appropriate-page-file-size-for-64-bit-versions-of-windows). Il margine rilevato è di circa 650–810 MiB, con circa 3,3 GiB di RAM fisica disponibile e file di paging automatico. Il margine può variare con gli altri programmi. Il profilo `prova/tandem-q2k-statico` trattiene il modello anche a riposo. Usa `docker compose stop llm` per liberare risorse e `docker compose start llm` per riavviarlo.

### Verifica della sospensione sul branch corrente

Con `--sleep-idle-seconds 180`, il controllo autenticato di `/props` è passato da `is_sleeping: false` a `true` senza arrestare il container. `/health` è rimasto disponibile. L'uso complessivo della GPU è sceso da 14.781 a 722 MiB e il margine di memoria impegnabile di Windows è passato da 666 a 16.748 MiB. Alla successiva POST con `chat.json` Tandem ha ricaricato il modello, risposto correttamente e riportato `is_sleeping: false`. Il tempo complessivo, incluso il risveglio, è stato di 16,84 s per 87 token di input e 145 generati, rispettivamente 53,4 e 43,2 tok/s. Al risveglio il margine di memoria impegnabile è ridisceso a 512 MiB. La sospensione aiuta solo tra le sessioni.

### Cosa è cambiato tra le prove

- `prova/tandem-q2k` usa la cache automatica degli esperti. Nel caricamento diagnostico la cache GPU è 6.847 MiB su 12.480 MiB. I buffer KV misurano 2.720 e 680 MiB. La chat genera 3,6 tok/s e la correzione 9,2 tok/s. Durante la correzione Docker riportava già 152 GB di letture cumulative del container, contro 21,9 GB dopo i test brevi con la ripartizione fissa. Il contatore non misura direttamente i byte fisici letti dall'SSD.
- `prova/tandem-q2k-wsl` riduce il microbatch e porta la cache a 7.360 MiB. Tandem rinuncia al blocco di RAM richiesto perché non riconosce la mappatura del primo tensore degli esperti. Il codice [verifica che il tensore stia interamente in una regione di memoria](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/src/llama-moe-cache.cpp#L1069-L1105). Solo verifica dell'avvio.
- `prova/tandem-q2k-freq` privilegia gli esperti frequenti. La chat genera 3,8 tok/s e la correzione 7,6 tok/s.
- `prova/tandem-q2k-16k` cambia solo la finestra della prima prova automatica. Con 16.384 token, la prima chat scende a 2,8 tok/s e la stessa richiesta a caldo con temperatura zero sale a 32,7 tok/s. Il server segnala ancora la mancata creazione del blocco di RAM degli esperti.
- `prova/tandem-q2k-mmap` disattiva [la gestione delle letture su richiesta](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/src/llama-mmap.cpp#L724-L749) con `--lazy-mode off` nella variante WSL. L'area di RAM si attiva, ma restano disponibili 3.725 posti su 4.203 necessari. Il primo turno chat genera 5,3 tok/s. Prova interrotta per la pressione sulla memoria di Windows durante il secondo turno di coding.
- `prova/llama-cpp-q2k-profili` contiene le misure del confronto con l'immagine ufficiale di llama.cpp. Rimane il riferimento se si vuole evitare un fork.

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

Il piano della v0.7.3 locale è `-ngl 99 -c 16384 -cmoe --moe-cache-mib auto -np 1 --cache-ram 0`, con i file mappati e senza draft. Il branch del solo piano non include misure di velocità. Con 16.384 token totali una risposta da 32.768 token sarebbe impossibile. Il servizio su `prova/tandem-q2k-idle` mantiene la finestra da 262.144 token.

## Provenienza e limiti di sicurezza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| Server | [tandem.cpp v0.7.3](https://github.com/ewhacc/tandem.cpp/commit/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e), compilato localmente da commit non firmato. Il Dockerfile fissa il commit e lo SHA-256 dell'archivio. |
| CUDA | [NVIDIA CUDA](https://hub.docker.com/r/nvidia/cuda) 13.2.1, Ubuntu 24.04, immagini `devel` e `runtime` fissate per digest nel Dockerfile. |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Il container legge il volume in sola lettura e gira senza privilegi di root. `--offline` evita download automatici del server. La rete Docker mantiene la possibilità di uscire verso Internet. L'ascolto su `0.0.0.0` è interno al container. [La porta pubblicata da Docker](https://docs.docker.com/engine/network/port-publishing/) è limitata a `127.0.0.1`. Usa una versione recente di Docker Engine (28 o superiore). Non esporre questa API HTTP in LAN.

La build locale usata per le prove ha prodotto un eseguibile `tandem-server` con SHA-256 `08cd5f15a0330d5ab6cc30ab175c76a0021c4a1045db197d4b3ac614d9bd63fb`. Per verificare la copia presente sul PC puoi usare `docker run --rm --network none --entrypoint sha256sum $image /usr/local/bin/tandem-server`.

La build esclude chiave e pesi dal contesto con [.dockerignore](.dockerignore). La compilazione avviene senza rete, senza UI precompilata e senza esecuzione di sottoprocessi integrata nel server. Il download dei pacchetti APT usa gli indici firmati correnti. Un'altra build può quindi produrre un'immagine diversa. Il controllo dell'archivio rileva cambiamenti rispetto al file verificato, senza garantire l'affidabilità del fork.

Prima di aggiornare controlla la [release](https://github.com/ewhacc/tandem.cpp/releases), il commit, il nuovo archivio e i digest delle basi NVIDIA. Verifica gli [hash LFS dei pesi](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30). Aggiorna insieme revisione, nomi, hash e documentazione in un nuovo branch.

# Qwen4 su RTX 5070 Ti con Magnitude

La configurazione del ramo usa **3 GiB di budget RAM del motore**. Tutte le prove, compresi gli stalli, i limiti di memoria e il test storico con WSL a 10 GiB, sono nell’[indice Magnitude](ESPERIMENTI.md#magnitude).

**[Confronto dei cinque profili](RISULTATI.md)** · [Comandi e metodo di misura](MISURE.md)

La serie di confronto usa il budget di 3 GiB per la RAM del motore e WSL standard per chat, coding, 16k e 128k. L’unico risultato positivo a 262k è storico e richiedeva WSL a 10 GiB. La chiave di Magnitude è separata e l’API ha un percorso dedicato.

Questa prova in Docker usa [Magnitude 0.3.47](https://github.com/magnitudedev/magnitude/releases/tag/%40magnitudedev%2Fcli%400.3.47) e **Qwen4-35B-A3B Q2_K** di ggml-org. I tre GGUF sono gli stessi degli altri branch. Le prove usano solo testo, un client alla volta e una finestra di **262.144 token**.

| Impostazione del client OpenAI | Valore su `motore/magnitude` |
|---|---|
| Base URL | `http://127.0.0.1:8080/inference/v1` |
| Modello | `local:qwen4-35b-a3b-q2_k:3bce9f711bbd` |
| Chiave API | Campo `network.apiKey` del file locale `.env.magnitude.json` |
| Richieste | `GET /models` e `POST /chat/completions` sulla base URL indicata |

**La prova Magnitude** usa il percorso e l'ID nativi di Magnitude. Chi conosce la chiave dedicata può accedere anche all'[interfaccia di gestione](https://docs.magnitude.dev/api/network-access). Non riutilizzare `api-key.txt` e non esporre la porta in LAN.

Se il servizio è già disponibile, vai ai [profili](#profili-per-chat-e-coding-agent) e al [test](#4-verifica-chat-e-coding-agent). Per ripetere l'installazione usa PowerShell 7.4 o superiore nella cartella del repository.

## Quanto contesto regge con WSL alle impostazioni originali

**128k riusciti, 262k falliti.** Il 21 dicembre 2026 su `motore/magnitude` Magnitude 0.3.47 ha usato Qwen4 Q2_K con finestra da 262.144, budget di 3 GiB RAM e 14 GiB VRAM. Docker ha imposto al servizio 6,5 GiB di RAM, fino a 1 GiB di swap e una quota di 8 CPU. WSL disponeva di 7,71 GiB. La GPU è la 5070 Ti da 16 GB. Le righe seguenti sono misure singole in sequenza sul modello caldo. Ogni input è stato letto per intero senza cache.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 16.316 | 144 | 3.063,0 | 28,82 | 5,40 s | 8,05 s | 10,34 s | 3/3 |
| 131.072 | 144 | 2.261,9 | 10,30 | 58,88 s | 64,32 s | 72,61 s | 3/3 |

I tre codici sono comparsi esattamente nella prima riga nell'ordine corretto. Il limite di 144 token include il ragionamento e ha interrotto l'elenco successivo con `finish_reason=length`. La calibrazione iniziale da 1.088 token con caricamento del modello ha richiesto 60,03 s per il primo frammento, di cui 5,22 s misurati dal motore, e 64,52 s totali. Lettura a 214,4 tok/s e generazione di 144 token a 31,49 tok/s.

Il contatore locale ha poi verificato **262.000 token di input**. Il flusso si è chiuso dopo **41,05 s** senza primo token, dati di utilizzo o evento finale. Il container ha raggiunto 6,5 GiB, `memory.events` ha registrato `oom_kill 1` e Docker ha segnalato `OOMKilled=true` pur mostrando il servizio come sano. Non usare il tempo al guasto come TTFT. Non possiamo confermare quanti token abbia letto il modello prima del guasto.

**Uso pratico.** Una richiesta riuscita a 128k non garantisce stabilità per sessioni lunghe. Tieni il contesto più corto possibile e compatta la cronologia prima di avvicinarti a questa soglia. Usa i profili standard per il lavoro reale. A 262.000 token restano solo 144 token per tutta l'uscita. I tentativi con budget diversi sono archiviati come `9849664`, `e46bb95` e `e2ea29b`.

### Confronto con 10 GiB temporanei per WSL

Per il confronto sullo stesso PC vedi `git show e3bd675:README.md` (commit `e3bd675`). Con il limite temporaneo della VM e 8,5 GiB di RAM più 1,5 GiB di swap per Docker, Magnitude ha completato entrambe le taglie. I budget interni, il modello e le richieste sono rimasti gli stessi.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 131.072 | 144 | 2.234,7 | 14,24 | 58,96 s | 62,87 s | 68,98 s | 3/3 |
| 262.000 | 144 | 1.541,4 | 9,49 | 170,62 s | 178,77 s | 185,70 s | 3/3 |

Con 262.000 token di input e 144 di output il server ha usato tutta la finestra, senza riutilizzare il prompt. Il TTFT è salito a 2,89 volte quello a 128k e la velocità di generazione è scesa del 33%. La prima riga è risultata corretta in entrambe le prove. Durante quella più lunga Windows è sceso a 246 MiB liberi in un campione. Queste sono misure singole. Per lavorare con un IDE aperto è prudente tenersi sotto 128k e compattare il contesto man mano. A fine prova abbiamo ripristinato il limite originale di WSL e il servizio di questo branch.

### Verifica dopo il ripristino

Docker ha confermato il ritorno a circa 7,71 GiB nella VM. Servizio sano sul solo indirizzo di loopback, ID e finestra confermati, chat anonima HTTP 401 e autenticata HTTP 200. La chat con caricamento ha usato 87 token in ingresso e 231 in uscita, con lettura a 23,6 tok/s, generazione a 37,0 tok/s e 62,73 s complessivi. Risposta corretta. Ripetendo il test di coding, la correzione ha usato 351 token di input, di cui 311 in cache, e 418 di output. Lettura dei 40 nuovi token a 58,7 tok/s e generazione a 30,8 tok/s in 14,31 s complessivi. Il blocco proposto usava il valore predefinito di `next` e includeva test per zero e assenza di pari. Nessun codice generato è stato eseguito.

## Un branch per ogni prova

Prima di una nuova variante controlla `git status --short --branch` e apri un branch temporaneo `prova/<motore>-<variante>`. Registra configurazione, comandi, misure e limiti. Chat e coding con parametri per richiesta possono condividere lo stesso branch. Alla chiusura conserva i commit nel branch del motore e aggiorna [l'indice](ESPERIMENTI.md#chiusura-delle-prove). Le prove precedenti restano consultabili con `git show`.

Git cambia i file su disco. Controlla il servizio effettivo con `docker compose ps`. Per tornare a Basalt Q2_K a 262k usa `main` e segui il relativo README. Il profilo originario di llama.cpp è conservato nel commit `bff8a97`. Per i passaggi tra configurazioni vedi [come orientarsi](ESPERIMENTI.md#come-orientarsi).

Su Magnitude usa solo il secret di prova dedicato. Al ritorno su Basalt ripristina nel client `http://127.0.0.1:8080/v1`, il modello `qwen4` e la chiave di `api-key.txt`.

## Profili per chat e coding agent

| Corpo della richiesta | `reasoning_effort` | `thinking_budget_tokens` | `max_completion_tokens` | Input massimo con risposta intera riservata |
|---|---|---:|---:|---:|
| [Chat](chat.json) | `low` | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | `high` | 8.192 | 32.768 | 229.376 |

Invia i tre campi a **ogni turno** su Chat Completions. I limiti dei profili sono applicati alla richiesta. Magnitude ha i propri valori predefiniti se il client omette i campi. Con un SDK che supporta `extra_body` passa `thinking_budget_tokens` in quel dizionario. Evita di inviare contemporaneamente `max_tokens` e `max_completion_tokens`. Il formato di llama.cpp usa un altro nome per il budget.

Il [limite di ragionamento](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/inference/engine/serving/src/chat.rs#L1542-L1674) rientra nel totale generato, insieme al testo e alle richieste di strumenti. Nel contesto conta anche template, istruzioni, cronologia, schemi JSON e risultati degli strumenti. I massimi in tabella sono aritmetici. Compatta la cronologia in base alla capacità verificata con prove reali sulla tua macchina. Con `finish_reason: length` scarta eventuali chiamate troncate. Mostra `message.content` senza stampare `reasoning_content`.

## 1. Prerequisiti e immagine

Su Windows 11 attiva la virtualizzazione, installa il driver NVIDIA e, da PowerShell come amministratore, esegui `wsl --install --no-distribution` se necessario. Completa il riavvio di Windows, inclusi gli aggiornamenti in sospeso. Installa e avvia [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) con WSL 2 e container Linux. Riapri PowerShell. Se il backend riferisce `WslVirtualMachinePlatformNotEnabled` controlla `wsl --status` e il riavvio pendente.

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

## 2. Prepara i pesi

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

## 3. Prepara il secret e avvia

[compose.yaml](compose.yaml) definisce l'unico servizio `llm`. [magnitude.json](magnitude.json) definisce contesto, modello senza drafter esterno, aggiornamenti automatici disattivati e rilascio del modello dopo tre minuti. Il campo della chiave nel file pubblico deve restare vuoto.

**Solo se manca `.env.magnitude.json`**, genera la copia locale con un secret casuale. Il file è in chiaro e ignorato da Git. Tienilo privato. Se il modello non corrisponde all'ID indicato, fermati e controlla i pesi.

```powershell
$config = Get-Content -Raw .\magnitude.json | ConvertFrom-Json
$config.network.apiKey = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
New-Item -Path .\.env.magnitude.json -ItemType File -Value ($config | ConvertTo-Json -Depth 8) | Out-Null
```

**Se hai già una copia di un'altra prova Magnitude**, controlla le differenze tra i due file pubblici con `git diff fa110a5 HEAD -- magnitude.json`. Se nella copia privata avevi personalizzato altri campi riportali a mano nel nuovo profilo. Git lascia invariato il secret. Per applicare la configurazione di questo branch conservando la chiave esegui in PowerShell, con il servizio fermo,

```powershell
docker compose stop llm
if ($LASTEXITCODE -ne 0) { throw 'Arresto fallito' }
$config = Get-Content -Raw .\magnitude.json | ConvertFrom-Json
$config.network.apiKey = (Get-Content -Raw .\.env.magnitude.json | ConvertFrom-Json).network.apiKey
if (!$config.network.apiKey -or $config.network.apiKey.Length -lt 32) { throw 'Controlla il secret' }
$config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath .\.env.magnitude.json -NoNewline -Encoding utf8
docker compose up -d --force-recreate --pull never llm
```

Crea il volume di stato dedicato e prepara la cartella di configurazione con UID 1000 prima che Docker vi monti il secret in sola lettura. Il comando è ripetibile.

```powershell
$image = docker compose config --images
docker volume create magnitude-q2k-data
docker run --rm --pull never --network none --user 1000:1000 --read-only --cap-drop ALL -v magnitude-q2k-data:/data --entrypoint mkdir $image -p /data/.magnitude
docker compose up -d --pull never
docker compose ps
```

Dopo `healthy` verifica CUDA, i pesi locali rilevati in automatico grazie a `LLAMA_CACHE=/models`, la quantizzazione e `256K (custom)`. La prima compilazione dei kernel può durare diversi minuti. Per seguire la preparazione controlla la voce `Runtime` in `models show`. `models load` richiede il caricamento e può tornare subito. Ripeti `models list --all` fino a `Ready` prima di impostare timeout brevi nel client.

```powershell
$id = 'local:qwen4-35b-a3b-q2_k:3bce9f711bbd'
docker compose exec -T llm magnitude hardware
docker compose exec -T llm magnitude models context $id
docker compose exec -T llm magnitude models show $id
docker compose exec -T llm magnitude models load $id
docker compose exec -T llm magnitude models list --all
```

Per fermare e riavviare il servizio usa `docker compose stop llm` e `docker compose start llm`. Per modificare la configurazione in un nuovo branch, aggiorna `magnitude.json` e la copia privata mantenendo la chiave. Ricrea il container con `docker compose up -d --force-recreate`. Le modifiche al modello tramite la UI possono fallire perché il JSON è in sola lettura.

## 4. Verifica chat e coding agent

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/inference/v1"
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\.env.magnitude.json | ConvertFrom-Json).network.apiKey }
(Invoke-WebRequest "$api/health").StatusCode
(Invoke-RestMethod "$base/models" -Headers $headers).data | Select-Object id,context_length
curl.exe -sS -o NUL -w "%{http_code}" -H "Content-Type: application/json" --data-binary "@chat.json" "$base/chat/completions"
```

Controlla HTTP 200 per la salute del servizio, ID e `262144` per il modello e HTTP 401 per l'ultima richiesta priva di chiave.

```powershell
$chat = Invoke-RestMethod "$base/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -InFile .\chat.json
$chat.choices[0].message.content
$chat.usage
$chat.timings
```

La risposta attesa è **11:30**. Prova il coding agent nella stessa finestra. Lo strumento `read_file` è solo una dichiarazione nel JSON.

```powershell
$agent = Invoke-RestMethod "$base/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -InFile .\coding-agent.json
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
$fix = Invoke-RestMethod "$base/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$fix.choices[0].message.content
```

Il difetto sta in `or -1`, che sostituisce anche lo zero. La correzione deve conservare il primo pari e restituire `-1` quando manca. Verifica gli assert proposti prima di usare la modifica.


## 5. Misure con input lungo

Usa PowerShell 7 dopo il punto 4 con il modello già caldo, `$api`, `$base`, `$headers` e `$id` impostati. Usa una sola richiesta alla volta. Il test usa un registro sintetico con tre codici al 5%, 50% e 95% circa del testo. Le righe cambiano numero, durata e dimensione. Si chiede al modello di restituire i codici sulla prima riga e continuare a scrivere fino al limite. È una prova di carico e recupero puntuale, non di qualità del codice.

| Input desiderato | `$n` | `$pad` |
|---:|---:|---:|
| 1.088 | 8 | 0 |
| 16.316 | 138 | 18 |
| 131.072 | 1118 | 114 |
| 262.000 | 2238 | 2 |

```powershell
$n = 138
$pad = 18
$intro="Leggi tutto il registro dei servizi. Solo tre righe iniziano con ALLARME. Memorizza i loro codici a sei cifre nell'ordine in cui compaiono.`n"
$end="Fine del registro. Scrivi sulla prima riga solo i tre codici ALLARME, in ordine, separati da spazi. Poi proponi dieci controlli tecnici per indagare le anomalie, con una frase dettagliata per ciascun controllo."
$records="Esecuzione {0:D5} | ordini | risposta 200 | durata {1:D3} ms | righe {2:D4}`nEsecuzione {0:D5} | indice aggiornato | documenti {2:D4} | attesa {1:D3} ms`nEsecuzione {0:D5} | coda elaborata | tentativi 1 | ritardo {3:D3} ms`nEsecuzione {0:D5} | archivio salvato | dimensione {2:D4} KiB | blocchi {3:D3}`n"
$righe = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALLARME 456729 | ordini`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALLARME 831605 | indice`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALLARME 274193 | archivio`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$testo = $intro + ($righe -join '') + 'Conferme' + (' OK' * $pad) + "`n" + $end
$messaggi = @(@{role='user'; content=$testo})
$prova = @{model=$id; messages=$messaggi; output_config=@{effort='low'}} | ConvertTo-Json -Depth 6
$conta = Invoke-RestMethod "$api/inference/anthropic/v1/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$conta.input_tokens
```

Confronta il risultato con la tabella prima di procedere. La verifica definitiva viene dal campo `usage.prompt_tokens` della risposta OpenAI. Il conteggio preventivo da solo non prova che il modello abbia letto il testo.

```powershell
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; thinking_budget_tokens=48; max_completion_tokens=144
    cache_prompt=$false; cache_salt=[guid]::NewGuid().ToString()
    stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
```

Leggi gli eventi in PowerShell senza salvare il flusso. Il primo frammento di contenuto o ragionamento conta come TTFT. Il primo testo visibile esclude il ragionamento. Entrambi i tempi includono la chiamata HTTP locale, escludono costruzione e conteggio del prompt e ignorano i pacchetti vuoti.

```powershell
$handler = [Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseProxy = $false
$client = [Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromMinutes(60)
$req = [Net.Http.HttpRequestMessage]::new('POST', "$base/chat/completions")
$req.Headers.Add('Authorization', $headers.Authorization)
$req.Content = [Net.Http.StringContent]::new($body, [Text.Encoding]::UTF8, 'application/json')
$primo = $visibile = $uso = $tempi = $fine = $null
$risposta = ''
$cronometro = [Diagnostics.Stopwatch]::StartNew()
try {
    $http = $client.Send($req, [Net.Http.HttpCompletionOption]::ResponseHeadersRead)
    [void]$http.EnsureSuccessStatusCode()
    $lettore = [IO.StreamReader]::new($http.Content.ReadAsStream())
    while ($null -ne ($linea = $lettore.ReadLine())) {
        if ($linea -eq 'data: [DONE]') { break }
        if (!$linea.StartsWith('data: ')) { continue }
        $evento = $linea.Substring(6) | ConvertFrom-Json
        if ($evento.usage) { $uso = $evento.usage }
        if ($evento.timings) { $tempi = $evento.timings }
        if (!$evento.choices.Count) { continue }
        $delta = $evento.choices[0].delta
        if ($evento.choices[0].finish_reason) { $fine = $evento.choices[0].finish_reason }
        if (!$primo -and ($delta.content -or $delta.reasoning_content)) { $primo = $cronometro.ElapsedMilliseconds }
        if (!$visibile -and $delta.content) { $visibile = $cronometro.ElapsedMilliseconds }
        $risposta += $delta.content
    }
    $cronometro.Stop()
} finally { $client.Dispose() }
if ($linea -ne 'data: [DONE]' -or !$uso -or !$tempi) { throw 'Misura incompleta' }
"TTFT $primo ms, testo $visibile ms, totale $($cronometro.ElapsedMilliseconds) ms, fine $fine"
$uso | Select-Object prompt_tokens, completion_tokens, prompt_tokens_details | Format-List
$tempi | Select-Object prompt_n, cache_n, prompt_per_second, predicted_per_second, time_to_first_token_ms | Format-List
($risposta.Trim() -split "\n")[0].Trim() -ceq '456729 831605 274193'
```

Per confrontare le richieste controlla che `prompt_n` corrisponda al conteggio iniziale, che i token in cache siano zero e che la prima riga sia esatta. La lettura e la generazione sono le velocità riportate dal motore. Il TTFT misurato dal client può includere anche il caricamento del modello se è rimasto inattivo per almeno tre minuti.

## Dati storici del commit `fa110a5` sulla RTX 5070 Ti

Il 21 dicembre 2026 la macchina aveva un Ryzen 5 3600, 16 GiB DDR4 a 2666 MT/s, SSD NVMe, RTX 5070 Ti 16 GB e driver 610.88. Windows 11 Pro con Docker Desktop 4.103.0 e WSL 2 lasciava alla VM 7,71 GiB di RAM. Magnitude ha identificato `qwen4exp`, Q2_K, CUDA e 262.144 token. L'analisi di Magnitude stimava 180 esperti su 256 nella cache GPU. La tabella riporta invece **misure delle risposte HTTP**.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo totale |
|---|---:|---:|---:|---:|---:|
| Prima chat con compilazione e caricamento | 87 (0) | 204 | 20,9 | 37,2 | 253,32 s |
| Prima richiesta di `read_file` | 262 (0) | 87 | 39,2 | 27,2 | 14,03 s |
| Prima correzione | 389 (349) | 353 | 23,9 | 48,1 | 10,39 s |
| Chat a caldo | 87 (0) | 310 | 109,7 | 57,0 | 7,75 s |
| Recupero nel registro sintetico | 16.316 (0) | 17 | 3.534,2 | 30,6 | 5,42 s |
| Chat ripetuta a caldo | 87 (0) | 222 | 174,1 | 71,2 | 3,84 s |
| Seconda richiesta di `read_file` | 262 (0) | 50 | 169,8 | 42,1 | 2,88 s |
| Seconda correzione | 352 (312) | 321 | 45,2 | 50,5 | 7,33 s |

I [tempi di Magnitude](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/inference/engine/serving/src/chat.rs#L675-L702) contano solo l'input nuovo in lettura e i token successivi al primo in generazione. Il tempo totale è misurato dal client e include le attese. Il campionamento non ha un seed fissato. Le chat hanno indicato le 11:30 e l'agente ha richiesto il percorso corretto. Entrambe le correzioni gestivano lo zero e proponevano due assert corretti alla revisione manuale. Un esempio così piccolo non misura l'affidabilità su un intero progetto.

Verificati HTTP 401 senza chiave, risposta autenticata, streaming fino a `[DONE]` e arresto con `finish_reason: length` a 8 token. Con `thinking_budget_tokens: 32` il modello ha sbagliato un calcolo risolto con il profilo chat. La risposta distingue ragionamento e testo finale, ma non espone un conteggio separato dei token di ragionamento. Non sono stati verificati con una risposta completa i massimi di 8.192 e 32.768.

**Confronto.** Con gli stessi pesi e la stessa finestra, nella prova `f46c5bb` la chat ha generato 28,5 tok/s e la correzione 44,1. Su `0018dd4` la chat ha generato 31,6–32,5 tok/s e la correzione 43,8–45,5. Su `ad0c6f5` abbiamo osservato 42,0 e 43,6 tok/s. Campionamento, stato delle cache e testi prodotti sono variabili. I singoli risultati non costituiscono medie.

Sul registro sintetico qui sotto, a server già caricato, Magnitude ha restituito il primo frammento di testo o ragionamento dopo **4,90 s** e la risposta visibile dopo 5,42 s. Tandem a ripartizione fissa ha impiegato 48,32 e 48,60 s. Entrambi hanno restituito il codice esatto. Il testo ripetitivo favorisce il riuso e non rappresenta una base di codice reale. Il recupero su questo esempio non misura la qualità su 262.144 token. Per ripetere la verifica del contenuto nella stessa sessione PowerShell usa i comandi seguenti. Per misurare il primo frammento serve lo streaming.

```powershell
$request = Get-Content -Raw .\chat.json | ConvertFrom-Json
$line = "Il servizio di collaudo ha completato la verifica ordinaria senza segnalare anomalie.`n"
$request.messages[0].content = "Nel registro seguente cerca il codice della sola eccezione. Restituisci solo quel codice.`n" + $line * 427 + "Eccezione di rilascio, codice VELA-5931.`n" + $line * 428 + "Quale codice era indicato per l'eccezione di rilascio?"
$body = $request | ConvertTo-Json -Depth 8
$long = Invoke-RestMethod "$base/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$long.choices[0].message.content
$long.usage
$long.timings
```

### Uso della memoria e costo del risveglio

Windows ha raggiunto il **97–98% della memoria impegnabile**, con soli 575–943 MiB di margine durante alcune prove e 2,5–3,2 GiB di RAM fisica disponibile. Il [limite di memoria impegnabile](https://learn.microsoft.com/en-us/troubleshoot/windows-client/performance/how-to-determine-the-appropriate-page-file-size-for-64-bit-versions-of-windows) include il file di paging automatico. Non sono stati modificati i limiti di WSL o le impostazioni di Windows. Le richieste professionali lunghe e il multitasking richiedono cautela. Per questa ragione non è stata eseguita una richiesta a finestra quasi piena.

Il caricamento iniziale e quello dopo una pausa hanno un costo diverso. Con `modelIdleTimeoutMinutes: 3`, il modello è passato a `Unloaded` dopo l'inattività e il servizio è rimasto `healthy`. La VRAM totale occupata è scesa da 14.311 a 793 MiB, il margine di memoria impegnabile è risalito a 14.756 MiB. La chat successiva ha ricaricato il modello e ha risposto correttamente in **65,96 s complessivi**. Con 87 token nuovi e 187 generati il server ha misurato 18,1 tok/s in lettura e 27,9 in generazione. Tandem con sospensione ha impiegato 16,84 s complessivi nella stessa prova con 145 token generati. Una singola prova non garantisce il tempo di ricaricamento.

Per sessioni continuative di coding la lettura rapida del contesto rende Magnitude interessante. Per chat brevi separate da pause frequenti, considera il costo del risveglio. Un timeout del client di almeno due minuti dopo una pausa evita di interrompere il caricamento osservato. Per la prima compilazione usa il comando `models load` del passo 3 prima di inviare richieste.

### Perché il risultato di Tandem su GitHub è diverso

I [266 tok/s degli autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riguardano Tandem v0.7.0 con i5-12400F, 16 GB di RAM, 5070 Ti da 16 GB, pesi Unsloth UD-Q4_K_XL, testa MTP separata e generazione greedy. La [guida](https://github.com/ewhacc/tandem.cpp/blob/main/docs/tuning.md) indica un contesto predefinito da 16.384 token. Gli 11,6 s di attesa su un prompt da 16k sono una misura distinta. Su questa macchina il server vede 7,7 GiB di RAM e i Q2_K verificati, senza MTP. Non abbiamo scaricato altri pesi.

Con la cache automatica di Tandem la prima chat ha generato 3,6 tok/s a 262k e 2,8 tok/s nella prova di controllo a 16k. In un'altra prova il server non riusciva a sistemare tutti gli esperti tra GPU e RAM. La ripartizione fissa degli esperti di 17 strati sulla CPU ha ridotto le letture e migliorato i risultati. I dettagli sono nei rispettivi branch. Il divario con il test degli autori non è attribuibile con precisione ai singoli fattori.

## Sicurezza e provenienza

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |
| [Magnitude 0.3.47](https://github.com/magnitudedev/magnitude/commit/174521b49471823fecfab06965fc6752ff6226dc) | Commit firmato, revisione dell'immagine corrispondente. Immagine Docker Hub fissata per digest in Compose. Il [workflow](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/.github/workflows/docker-image.yml) disabilita attestazioni di provenienza e inventario SBOM. La corrispondenza dell'etichetta non prova da sola l'origine dei binari. |

L'indice Docker è `sha256:213bb8af9e7114158fd7649f09de7248e9bb86e9d585ee5685bace4f691e43bb`. Il manifest `linux/amd64` è `sha256:554d2f1ba9f5e4897156bc179d26f9db63c65da0e1023b2aff94bf0e74341722`.

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

La porta pubblicata è riservata a 127.0.0.1. Il container usa UID 1000, senza capability aggiuntive, con root, secret e pesi in sola lettura. `/tmp` è temporaneo. [Magnitude](https://docs.magnitude.dev/installation/docker) usa il volume scrivibile `magnitude-q2k-data` per stato, cache e log propri. Il driver di log Docker è disabilitato perché la CLI può stampare una chiave generata se la configurazione manca. Il DNS locale e la disattivazione del masquerading sul bridge riducono la connettività in uscita. Non forniscono l'isolamento di un firewall. Nessun download automatico di aggiornamenti o modelli è richiesto dalla configurazione.

Prima di aggiornare controlla tag, commit, indice Docker, piattaforma, [hash LFS](https://huggingface.co/api/models/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), nomi e revisione. L'ID locale di Magnitude [dipende da campioni dei file](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/inference/service/models/src/gguf.rs#L567-L590). Verifica sempre anche i tre SHA-256 integrali.

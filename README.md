# Qwen4 su RTX 5070 Ti con Magnitude

[Esperimenti](EXPERIMENTS.md) · [Istruzioni per gli agenti](AGENTS.md) · [File privati](#file-da-mantenere-privati)

La configurazione del ramo usa **3 GiB di budget RAM del motore**. Tutte le prove, compresi gli stalli, i limiti di memoria e il test storico con WSL a 10 GiB, sono nell’[indice Magnitude](EXPERIMENTS.md#magnitude).

**[Confronto dei cinque profili](EXPERIMENTS.md#risultati-a-confronto)** · [Comandi e metodo di misura](EXPERIMENTS.md#metodo-di-misura)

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

**Limite con WSL standard.** Il registro da 131.072 token è riuscito. A 262.000 il container ha esaurito la memoria. Vedi le [misure di memoria](EXPERIMENTS.md#prime-prove-con-magnitude) prima di ripetere una prova lunga.

## Un branch per ogni prova

Prima di una nuova variante controlla `git status --short --branch` e apri un branch temporaneo `prova/<motore>-<variante>`. Registra configurazione, comandi, misure e limiti. Chat e coding con parametri per richiesta possono condividere lo stesso branch. Alla chiusura conserva i commit nel branch del motore e aggiorna [l'indice](EXPERIMENTS.md#chiusura-delle-prove). Le prove precedenti restano consultabili con `git show`.

Git cambia i file su disco. Controlla il servizio effettivo con `docker compose ps`. Per tornare a Basalt Q2_K a 262k usa `main` e segui il relativo README. Il profilo originario di llama.cpp è conservato nel commit `bff8a97`. Per i passaggi tra configurazioni vedi [come orientarsi](EXPERIMENTS.md#come-orientarsi).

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

## File da mantenere privati

Genera la chiave solo sul PC che esegue il servizio. I file `api-key.txt` e `.env.magnitude.json` restano locali anche quando cambi branch. Mantieni separati i due segreti. Prima di condividere modifiche, verifica i file pronti per il commit e controlla che Git ignori entrambe le credenziali. Il secondo comando mostra solo regole e percorsi.

```powershell
git diff --cached --name-only
git check-ignore -v -- api-key.txt .env.magnitude.json
```

Condividi il repository tramite Git. Evita di distribuire la cartella di lavoro come archivio, perché può includere chiavi, pesi, cache o copie di sicurezza. Se una chiave entra nella cronologia, revocala o sostituiscila e rimuovila dalle revisioni interessate prima di condividere il repository. Aggiungere una regola a `.gitignore` lascia invariati i commit precedenti.

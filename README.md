# Qwen4 su Basalt con cache persistente a 262.144 token

**[Confronto dei cinque profili](RISULTATI.md)** · [Comandi e metodo di misura](MISURE.md)

Il confronto comprende i risultati a finestra piena di llama.cpp, Tandem con ripartizione statica, Tandem con MTP, Magnitude e Basalt. Il ramo corrente avvia Basalt. I tempi delle altre configurazioni sono riportati a parità di carico.

Branch `prova/basalt-cache-262k` per Windows, Docker Desktop, WSL 2 e RTX 5070 Ti da 16 GB. Nessun aggiornamento hardware. Per il servizio usa [compose.yaml](compose.yaml). Per i parametri delle richieste vedi [chat](chat.json) e [coding agent](coding-agent.json).

## Cinque turni con cache su disco

[Confronto con llama.cpp e procedura manuale](CACHE.md#confronto-con-entrambi-i-motori-su-disco). L’immagine, i pesi e la finestra sono quelli del branch `prova/basalt-confronto-262k`. La nuova configurazione aggiunge il volume della cache e separa la preparazione dal ripristino. Le misure che seguono nelle sezioni storiche precedono la persistenza su disco.

## Confronto storico con chat, coding e contesti intermedi

La [classifica completa e le nove misure di Basalt](RISULTATI.md#basalt-0100-nvfp4-sui-carichi-brevi-e-intermedi) includono il conteggio dei token e le latenze di ogni richiesta. Questa prova usa lo stesso container già avviato con la configurazione `43bb0ca`. La finestra rimane di 262.144 token. Tutti i pesi erano già nel volume locale.

| Prova | Generazione | Primo token | Totale |
|---|---:|---:|---:|
| Chat, due richieste da 87 token | 18,8–22,1 tok/s | 2,55–3,08 s | 10,23–12,38 s |
| Coding, sola correzione | 16,6–16,9 tok/s | 3,77–3,89 s | 17,17–18,01 s |
| Recupero di tre codici su 16.316 token | 15,0 tok/s | 14,06 s | 22,14 s |
| Recupero di tre codici su 131.072 token | 21,3 tok/s | 71,85 s | 78,34 s |

La correzione ha riutilizzato 300 token su 341 e 299 su 340. Includendo la richiesta dello strumento, i due test di coding hanno richiesto 24,98 e 25,67 s. Solo il client simula il risultato dello strumento. Non eseguire il codice generato.

## Misure precedenti a finestra piena

**Finestra piena completata con WSL standard** il 21 dicembre 2026. Driver 610.88 sulla RTX 5070 Ti da 16 GB, RAM di sistema 16 GB e VM da 7,71 GiB. La configurazione limita Docker a 6,5 GiB più 1 GiB di swap per il servizio. Il controller non ha registrato arresti per memoria esaurita.

| Prova | Input | Riutilizzati | Output | Lettura tok/s | Generazione tok/s | Primo frammento | Testo visibile | Totale |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Basalt di questo ramo, prima richiesta | 262.000 | 0 | 144 | 1.855,8 | 8,8 | 142,38 s | 146,97 s | **158,05 s** |
| Basalt di questo ramo, istruzione finale modificata | 262.000 | 0 | 144 | 1.957,0 | 20,9 | 134,37 s | 136,08 s | 141,00 s |
| Basalt senza cache `57f6bb5` | 262.000 | 0 | 144 | 1.701,0 | 7,3 | 154,92 s | 161,41 s | 341,81 s |
| Tandem UD-Q4_K_XL + MTP, WSL standard `b39ae40` | 262.000 | 0 | 144 | 1.011,3 | 17,40 | 259,25 s | 263,52 s | 267,46 s |
| Tandem UD-Q4_K_XL + MTP, WSL a 10 GiB `a7ebfbf` | 262.000 | 0 | 144 | 1.014,0 | 16,64 | 258,52 s | 262,97 s | 267,12 s |
| Magnitude Q2_K, WSL a 10 GiB `e3bd675` | 262.000 | 0 | 144 | 1.541,4 | 9,49 | 170,62 s | 178,77 s | 185,70 s |

Ogni riga è una misura singola a modello pronto. Velocità interne e tempi del client sono distinti. I motori usano pesi diversi. La prima richiesta di questo branch ha confermato 262.000 nuovi token, 144 generati di cui 29 di ragionamento e prima riga esatta con i tre codici. Flusso completo fino a `[DONE]`, `finish_reason=length`. Il modello ha accettato 47 delle 98 proposte del drafter. Verificati GPU, SHA-256 integrale, slot singolo, `/health` e `/v1/models` 200, modello `qwen4` e HTTP 401 per la stessa POST senza credenziali.

**Riuso tra richieste.** Nella seconda POST abbiamo cambiato soltanto “dieci controlli” in “sette controlli” alla fine del registro. Il server ha contato nuovamente tutti i 262.000 token come nuovi, senza riutilizzo. I tre codici erano corretti, con 28 token di ragionamento e 49 delle 101 proposte accettate. Questa prova modifica il testo precedente, non aggiunge una cronologia completa di conversazione. I 20,9 tok/s sono relativi a quella singola risposta di 144 token. Non si può attribuire la differenza di velocità a un prefisso già in cache. Il servizio ha raggiunto 1 GiB di swap e `oom_kill` è rimasto a zero.

Con questa impostazione il tempo totale della prima richiesta si è ridotto del 53,8% rispetto a Basalt senza cache. Il campione finale mostrava 814 MiB di VRAM disponibile, 2.867 MiB di RAM libera su Windows, circa 858 MiB di swap del servizio e 367 GB di letture Docker cumulative. La cache GPU conteneva 5.580 esperti su 10.240. Il server ha riportato 0 MiB di cache esperti in RAM. La quantità di letture Docker non equivale ai byte fisici sul dispositivo.

Il [riepilogo delle prove archiviate](RISULTATI.md) include Tandem e Basalt privo di cache. Basalt senza cache (`57f6bb5`) ha richiesto circa 168 s di attesa che non comparivano nei tempi interni. I due profili a 10 GiB richiedono l'aumento temporaneo di WSL e non sono necessari per avviare questa configurazione.

[Basalt passa dal ragionamento al testo](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service.py#L511-L556) con una nuova chiamata al motore quando termina il budget di pensiero. Con `--prompt-cache 0` il motore [scarta lo stato riutilizzabile](https://github.com/jesdga95/basalt/blob/v0.10.0/src/program/serve/request_finish.cpp#L55-L57) e deve ricominciare a leggere il prompt. I [tempi restituiti al client](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service_finish.py#L86-L95) riportano la prima lettura senza isolare il costo della seconda. Questa variante abilita `--prompt-cache 2 --prompt-cache-every 0`. La prima richiesta storica da 262.000 token va inviata dopo aver ricreato il container e prima di qualsiasi altra generazione, per distinguere il riuso interno da una richiesta già elaborata.

### Perché questi parametri

- Il [server di Basalt](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/prompt.py#L12) riserva 8 token. Con `--max-context 262152` restano 262.144 token utili all'unico slot. La cache KV in NVFP4 risparmia memoria, con un possibile costo in precisione. `--kv-pool full` richiede la capienza dell'intero slot all'avvio.
- Il [pack NVFP4](https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt) da 34,38 GB include DFlash 2 e la testa MTP. Il motore sceglie il drafter predefinito. `--ple-io direct` permette di leggere la tabella n-gram dall'SSD. La distribuzione degli esperti fra GPU, RAM e disco è automatica. Il caricamento non deve occupare tutta la RAM di WSL.
- La prova parte a modello caricato con zero richieste precedenti. Il server può riusare lo stato tra passate dello stesso turno. Impostiamo due checkpoint, disattiviamo quelli periodici e impediamo di anticipare token copiando sequenze ripetute del registro sintetico. La cache delle righe della tabella è ridotta a 32.768 righe. Le misure non prevedono la latenza dei turni successivi di un agente reale.
- Root e pesi sono in sola lettura. `/data` e `/tmp` sono temporanei. Non ci sono strumenti del PC attivi. Il binding sul loopback Windows riguarda solo la porta API. DNS e masquerading sono limitati nella rete Docker. Non sostituiscono un firewall.

## Origine dei file

[Basalt v0.10.0](https://github.com/jesdga95/basalt/releases/tag/v0.10.0) per Linux x64, commit `a4cfc94f798402d9895a55a68fdd3fafcc6ec429`. Il [Dockerfile](Dockerfile) verifica la [firma Minisign](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/release-manifest.md) del manifest e i digest di manifest, firma, archivio e uv. Il commit Git è privo di firma. La chiave Minisign proviene dal repository dello stesso produttore. La base CUDA è fissata per digest, le dipendenze Python sono vincolate da `uv.lock`. I pacchetti Ubuntu provengono dai repository apt firmati senza snapshot storico. La build locale non garantisce byte identici fra installazioni.

Per il modello usa la [revisione HF](https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt/tree/e986e975935d96b01f491dd9f9bf4ca9dce112d5) di jesdga, sviluppatore di Basalt. Il produttore dichiara [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) BF16 e il drafter di [RadixArk](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2). La [conversione](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/model-file/qwen4-35b-a3b.md) non fissa tutte le revisioni di origine e il dataset esatto di calibrazione. Lo SHA-256 corrisponde al valore LFS e a quello pubblicato nella scheda modello. La firma della release non copre il modello. Nessun codice Hugging Face viene eseguito.

## Riproduzione manuale

Usa PowerShell 7.4 o successivo nella directory del repository. Servono Docker Desktop con WSL 2 e container Linux, il driver NVIDIA e spazio nel disco virtuale Docker. Esegui `git status --short --branch` e passa al ramo indicato con la cartella di lavoro pulita. Il cambio di ramo non sostituisce il container in esecuzione. Per una variante nuova crea prima un branch dedicato con `git switch -c prova/<motore>-<variante>-262k`.

```powershell
git switch prova/basalt-cache-262k
docker compose config --quiet
docker compose config --images
docker compose build llm
if ($LASTEXITCODE) { throw 'Build non riuscita' }
$image = docker compose config --images
docker image inspect $image --format '{{.Os}}/{{.Architecture}} {{index .Config.Labels "org.opencontainers.image.revision"}}'
docker run --rm --pull never --network none --gpus all --entrypoint nvidia-smi $image -L
```

Per l'autenticazione usa il file locale `api-key.txt`, escluso da Git e montato come secret. Solo se manca, crealo una volta. Non usare la chiave amministrativa di Magnitude.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
```

### Pesi

Il volume esterno `qwen4-basalt-nvfp4` è dedicato a questa variante. Se esiste già con i file completi passa alla verifica. I GGUF di ggml-org nel volume `qwen4-models` e gli altri modelli restano intatti. Non scrivere sopra altri file. Il download richiede accesso a Hugging Face soltanto per questa fase. `-C -` riprende un trasferimento parziale della stessa revisione.

```powershell
$vol = 'qwen4-basalt-nvfp4'
docker volume create $vol
$base = 'https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt/resolve/e986e975935d96b01f491dd9f9bf4ca9dce112d5'
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${vol}:/models" -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-NVFP4.basalt"
if ($LASTEXITCODE) { throw 'Download non completato' }
```

**Verifica obbligatoria** anche con pesi già presenti. Dopo aver riaperto PowerShell ridefinisci `$vol` e `$image`.

```powershell
docker run --rm --pull never --network none --user 1000:1000 -v "${vol}:/models:ro" -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if ($LASTEXITCODE) { throw 'Controllo SHA-256 fallito, fermarsi' }
```

Richiedi `OK` per ogni file elencato in [SHA256SUMS](SHA256SUMS). Il trasferimento usa UID 0 solo per creare i file nel nuovo volume. Il servizio legge il volume come utente 1000.

### Volume privato per la cache

Le conversazioni vengono trattate come dati sensibili. La directory è riservata all’utente 1000, senza cifratura. Non importare stati esterni. Usa il volume solo con il prefisso sintetico [descritto nella prova](CACHE.md#preparare-il-prefisso-su-basalt). Un volume contiene circa 1,77 GiB dopo la preparazione. Il motore lascia almeno 4 GiB liberi sul disco.

Se il volume è già presente, imposta `$image` e `$state`, poi esegui solo l’ultimo comando di controllo. Per una prova da zero scegli un nome nuovo anche in `$env:BASALT_KV_VOLUME`. Non eliminare né reinizializzare un volume già popolato.

```powershell
$image = docker compose config --images
$state = 'qwen4-basalt-kv-0100-p260768'
if ($env:BASALT_KV_VOLUME) { $state = $env:BASALT_KV_VOLUME }
if ($state -in (docker volume ls -q)){throw 'volume esistente'}
docker volume create $state
if($LASTEXITCODE){throw 'volume'}
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/conversations
if($LASTEXITCODE){throw 'permessi'}
docker run --rm --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/conversations
if($LASTEXITCODE){throw 'stat'}
```

Verifica che il risultato sia `700 1000:1000`. La directory è l’unica parte persistente scrivibile del servizio. I pesi restano montati in sola lettura.

Per la prima preparazione segui [le istruzioni per Basalt](CACHE.md#preparare-il-prefisso-su-basalt). Il profilo ordinario qui sotto cerca su disco gli stati compatibili. La soglia di scrittura predefinita è 262.153, superiore alla capacità del servizio. Evita così di aggiungere ai file le risposte o le chat successive. Con volume vuoto non ci sarà riuso da disco. Il servizio mantiene la possibilità di gestire i file della cache, compresa la rimozione di quelli corrotti.

### Avvio

La CLI del progetto esegue i propri controlli di CUDA, modello e dipendenze in fase di avvio. Il pannello web rimane su 127.0.0.1 all’interno del container, senza porta pubblicata.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps -a
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$id = 'qwen4'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\api-key.txt).Trim() }
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id
```

Attendi HTTP 200, `loaded=true` e l'alias `qwen4`. La salute del servizio da sola non dimostra che la finestra si riempia. In una seconda finestra controlla il consumo di memoria. In caso di pressione persistente e GPU ferma interrompi il solo servizio con `docker compose stop llm`.

```powershell
nvidia-smi
docker stats --no-stream
docker compose exec -T llm cat /sys/fs/cgroup/memory.events /sys/fs/cgroup/memory.swap.current
wsl -d docker-desktop --exec cat /proc/pressure/memory
```

## Impostazioni del client

Base URL OpenAI `http://127.0.0.1:8080/v1`, modello `qwen4`, Bearer dal file `api-key.txt`. Usa un solo turno di testo alla volta. Le prove brevi usano i parametri dei due JSON. Lo strumento fittizio di coding descrive un formato di risposta. Non esegue operazioni reali.

| Profilo | Ragionamento | Budget ragionamento | Uscita totale | Margine teorico per input |
|---|---|---:|---:|---:|
| [Chat](chat.json) | low | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | high | 8.192 | 32.768 | 229.376 |

Nell'input rientrano template, cronologia, risultati degli strumenti e istruzioni. Il ragionamento è compreso nell'uscita. Con 262.000 token già in ingresso restano solo 144 token per completare il turno. Una prova di carico a finestra piena non misura la qualità di una modifica al codice o la stabilità di una sessione lunga.

## Ripetere le misure brevi

Con un server già attivo, verifica `docker compose ps` e imposta in PowerShell `$api`, `$base`, `$id` e `$headers` come nella sezione [Avvio](#avvio). Puoi evitare build, download e riavvio se immagine, modello, parametri e hash corrispondono. Esegui una richiesta alla volta.

Per replicare l’ordine delle prove dopo le due richieste a finestra piena esegui chat, coding in due turni, recupero di un codice, chat, recupero di tre codici a 16k e 128k e infine di nuovo coding in due turni. Per ogni richiesta prepara `$body` e passa al blocco [Misura in streaming](#misura-in-streaming). Quel blocco aggiorna le variabili necessarie al turno successivo.

### Chat

```powershell
$request = Get-Content -Raw -LiteralPath chat.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Dopo lo streaming verifica l’orario con `$risposta -match '11[:.]30'`.

### Coding in due turni

```powershell
$request = Get-Content -Raw -LiteralPath coding-agent.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Esegui il blocco di streaming una volta. Controlla la richiesta dello strumento e costruisci la risposta simulata nella stessa finestra. Non aprire alcun percorso indicato dal modello.

```powershell
if ($fine -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
    throw 'Richiesta strumento inattesa'
}
$message = @{role='assistant'; content=$risposta; tool_calls=@(
    @{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}}
)}
if ($pensiero) { $message.reasoning_content = $pensiero }
$code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
$request.messages += @($message, @{role='tool'; tool_call_id=$tcID; content=$code})
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Ripeti il blocco di streaming. Controlla a mano che la funzione conservi lo zero, restituisca −1 in assenza di numeri pari e includa due assert. Non salvare i messaggi o il ragionamento su disco.

### Un codice su 16.316 token

```powershell
$request = Get-Content -Raw -LiteralPath chat.json | ConvertFrom-Json -AsHashtable
$line = "Il servizio di collaudo ha completato la verifica ordinaria senza segnalare anomalie.`n"
$request.messages[0].content = "Nel registro seguente cerca il codice della sola eccezione. Restituisci solo quel codice.`n" + $line * 427 + "Eccezione di rilascio, codice VELA-5931.`n" + $line * 428 + "Quale codice era indicato per l'eccezione di rilascio?"
$request.stream=$true
$request.stream_options=@{include_usage=$true}
$body=$request |ConvertTo-Json -Depth 20 -Compress
```

Esegui lo streaming e controlla `$risposta.Trim() -ceq 'VELA-5931'`. Lo stesso profilo chat può generare un numero di token diverso a ogni esecuzione.

## Tre codici a 16k, 128k e 262k

Scegli una riga e imposta le due variabili all’inizio del blocco. La prima riga del risultato deve riportare i tre codici esatti. Il budget di ragionamento richiesto può essere superato durante la chiusura del ragionamento. Il limite totale richiesto è di 144 token.

| Input formattato | `$n` | `$pad` |
|---:|---:|---:|
| 16.316 | 138 | 18 |
| 131.072 | 1118 | 114 |
| 262.000 | 2238 | 2 |

Il registro sintetico include tre codici circa al 5%, 50% e 95% del testo. La risposta deve riportarli in ordine nella prima riga e poi continuare con una spiegazione. Si usa il profilo di misura di Magnitude con ragionamento limitato a 48 token per verificare la prima riga prima del limite di 144. Esegui la prova a motore pronto, senza richieste concorrenti.

```powershell
$n = 2238
$pad = 2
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
$conta = Invoke-RestMethod "$base/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$numero = $conta.input_tokens
$numero
```

Controlla il conteggio prima di inviare la chat. Confrontalo con il numero di token di input della riga scelta. Se necessario varia `$pad` di un'unità per token e rifai solo il conteggio. Il dato definitivo è `usage.prompt_tokens`. Il primo invio senza credenziali deve essere rifiutato con HTTP 401.

```powershell
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_completion_tokens=144
    stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
```

## Misura in streaming

Esegui questo blocco dopo aver preparato il corpo di ciascuna richiesta. La POST anonima deve ricevere HTTP 401. I tempi del client partono solo con la richiesta autenticata. Il primo frammento di testo, ragionamento o richiesta di strumento misura il tempo al primo token. I tempi del testo visibile e della chiamata allo strumento sono distinti. I pacchetti vuoti non contano.

```powershell
$anonima = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType 'application/json' -Body $body -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 30
"anonima $($anonima.StatusCode)"
if ($anonima.StatusCode -ne 401) { throw 'Controllare autenticazione' }
$handler = [Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseProxy = $false
$client = [Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromMinutes(60)
$req = [Net.Http.HttpRequestMessage]::new('POST', "$base/chat/completions")
$req.Headers.Add('Authorization', $headers.Authorization)
$req.Content = [Net.Http.StringContent]::new($body, [Text.Encoding]::UTF8, 'application/json')
$primo = $visibile = $uso = $tempi = $fine = $null
$risposta = $pensiero = $tcID = $tcName = $tcArgs = ''
$chiamata = $null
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
        if ($delta.tool_calls) {
            if (!$chiamata) { $chiamata=$cronometro.ElapsedMilliseconds }
            foreach($tc in $delta.tool_calls) {
                if ($tc.index -ne 0) {throw 'Chiamate multiple'}
                if ($tc.id) { $tcID=$tc.id }
                $tcName+=$tc.function.name
                $tcArgs+=$tc.function.arguments
            }
        }
        $pensiero += $delta.reasoning_content
        if (!$primo -and ($delta.content -or $delta.reasoning_content -or $delta.tool_calls)) { $primo = $cronometro.ElapsedMilliseconds }
        if (!$visibile -and $delta.content) { $visibile = $cronometro.ElapsedMilliseconds }
        $risposta += $delta.content
    }
    $cronometro.Stop()
} finally { $client.Dispose() }
if ($linea -ne 'data: [DONE]' -or !$uso -or !$tempi) { throw 'Misura incompleta' }
[pscustomobject]@{
  status=[int]$http.StatusCode;ttftMs=$primo;textMs=$visibile;toolMs=$chiamata;ms=$cronometro.ElapsedMilliseconds;finish=$fine
  prompt=$uso.prompt_tokens;new=$tempi.prompt_n;cached=$tempi.cache_n;reuse=$uso.prompt_tokens_details.cached_tokens
  generation=$uso.completion_tokens;thinking=$uso.completion_tokens_details.reasoning_tokens
  pp=$tempi.prompt_per_second;tg=$tempi.predicted_per_second;ttftEngine=$tempi.time_to_first_token_ms
} | ConvertTo-Json -Compress
```

Per le prove a tre codici controlla la prima riga con il comando seguente.

```powershell
($risposta.Trim() -split "\n")[0].Trim() -ceq '456729 831605 274193'
```

Per confrontare le letture integrali, verifica che `new` corrisponda al conteggio iniziale e che `cached` sia zero. Nel secondo turno di coding è normale trovare token riutilizzati. `pp` e `tg` sono rispettivamente le velocità di lettura dei token nuovi e di generazione riportate da Basalt. Tutti i tempi del client sono in millisecondi.

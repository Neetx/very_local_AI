# Qwen4 su Tandem con Unsloth e MTP a 262.144 token

Branch `prova/tandem-udq4-mtp-batch-262k`. La prova usa Windows, Docker Desktop, WSL 2, un Ryzen 5 3600, 16 GB di RAM e una RTX 5070 Ti da 16 GB. Il server è in [compose.yaml](compose.yaml).

## Cosa misuriamo

**Solo con l'aumento temporaneo autorizzato di WSL a 10 GiB.** La VM vede circa 9,71 GiB. Compose limita il container a 8,5 GiB di RAM e 1,5 GiB di swap. Non usare questa configurazione nella VM predefinita da 7,71 GiB.

Prima di modificare WSL controlla `docker ps`, `wsl --list --running` e l'eventuale file `%USERPROFILE%\.wslconfig`. La modifica vale per tutte le distribuzioni. Con il lavoro salvato e gli altri servizi fermi usa `docker desktop stop` e `wsl --shutdown`. Conserva le impostazioni preesistenti. Nella sezione `[wsl2]` imposta `memory=10GB` come da [documentazione Microsoft](https://learn.microsoft.com/it-it/windows/wsl/wsl-config). Esegui `docker desktop start` e `docker info --format '{{.MemTotal}}'`. A fine prova ferma il servizio, Docker Desktop e WSL, ripristina il valore originario o rimuovi solo il file temporaneo se prima era assente e non è cambiato. Riavvia Docker e controlla la memoria prima di caricare un altro motore.

**Prova a 262.144 token completata** il 21 dicembre 2026 con 16 GB di RAM fisica e RTX 5070 Ti da 16 GB, driver 610.88. Il modello era pronto prima della POST. Controllati i tre SHA-256, il piano MTP e l'alias `qwen4`. HTTP 200 per salute ed elenco modelli, 401 senza credenziali e risposta completa con chiave.

| Input effettivo | Output | Lettura | Generazione | Primo frammento | Testo visibile | Totale client |
|---:|---:|---:|---:|---:|---:|---:|
| 262.000 | 144 | 1.014,0 tok/s | **16,64 tok/s** | 258,52 s | 262,97 s | 267,12 s |

Una richiesta. Il server ha confermato 262.000 nuovi token, zero in cache. Il flusso ha raggiunto `[DONE]` e il limite di uscita. Prima riga corretta con i tre codici, spiegazione successiva troncata a 144 token totali. La testa MTP ha proposto 124 token e il modello ne ha accettati 80, circa il 64,5%. Il motore ha impiegato 258,37 s per il prompt e 8,60 s per generare. Non restituisce un conteggio separato del ragionamento in questa prova.

Nessun arresto per esaurimento di memoria. Al termine si osservavano circa 673 GB di letture cumulative del container, zero swap del servizio e 141 MiB di VRAM libera. Le letture Docker non misurano i byte fisici sul dispositivo. In un campione a metà prova Windows disponeva di 488 MiB di RAM libera. Il carico può lasciare poco spazio ad altri programmi. Le varianti con batch automatico avevano interrotto la richiesta per memoria esaurita anche con la stessa VM a 10 GiB.

## Confronto con il repository Tandem

Gli [autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riportano 266 tok/s con 5070 Ti, i5-12400F, 16 GB di RAM, un client e generazione greedy su v0.7.0. Il loro dato di attesa iniziale a 16k è una prova separata. Il [launcher](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem-run.py) seleziona UD-Q4_K_XL con la testa MTP Q8_0 separata. Qui proviamo quei pesi con una finestra utile da 262.144. WSL e il cgroup mostrano al motore meno di 16 GB. La prova non è una replica del contesto o del sistema operativo degli autori.

Usiamo [v0.7.3](https://github.com/ewhacc/tandem.cpp/releases/tag/v0.7.3) perché corregge l'allocazione della cache della testa MTP con contesti lunghi e include `tandem-server`. Il piano nativo evita il launcher Python e non richiede script di avvio. In base alla [guida](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/docs/tuning.md) usiamo mmap, uno slot e cache RAM aggiuntiva dei prompt disattivata. Il piano sceglie la cache degli esperti, la collocazione degli embedding e il numero di token anticipati.

Le due varianti con batch automatico hanno esaurito la memoria durante la lettura. Su questa configurazione il [percorso automatico](https://github.com/ewhacc/tandem.cpp/blob/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e/src/llama-context.cpp#L330-L406) può portare il batch alla dimensione dell'intero contesto. Limitiamo ogni blocco a 8.192 token e il relativo microbatch a 2.048. Si legge sempre l'intero input con un solo turno.

`LLAMA_LAYER_MAJOR=1`, `LLAMA_MOE_STREAM=2` e `LLAMA_MOE_STREAM_READ=1` conservano la lettura per strato. Limitiamo a 512 il microbatch MTP e a 64 MiB il buffer di transito delle letture. `LLAMA_MOE_ARENA_RESERVE_MIB=3584` lascia spazio per le altre allocazioni quando viene dimensionata la [memoria per gli esperti](https://github.com/ewhacc/tandem.cpp/blob/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e/src/llama-moe-cache.cpp#L1944-L1951). La cache RAM dei prompt e i checkpoint aggiuntivi sono disabilitati per questa prova.

## Origine dei file

- Il [Dockerfile](Dockerfile) usa l'archivio verificato del commit [24fcb784](https://github.com/ewhacc/tandem.cpp/commit/24fcb784f1d6297fec969eec540e2eaa9e2a4c6e) e due immagini NVIDIA CUDA 13.2.1 fissate per digest. Compilazione per sm_120 con tre processi e senza rete dopo aver ottenuto i sorgenti e le dipendenze Ubuntu. I pacchetti apt non sono fissati a uno snapshot. Un digest non è una firma.
- I [due shard Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/UD-Q4_K_XL) e la [testa MTP](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/MTP) occupano 38,25 GB. Usare Q8_0 aggiornata il 7 dicembre, successiva all'[aggiornamento della testa di Qwen](https://huggingface.co/Qwen/Qwen4-35B-A3B/commit/e45bb9529f2e6c3f4c2c91984926a3e1619f296d). La testa DFlash non fa parte di questa prova.
- Unsloth dichiara come base [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B). La quantizzazione dinamica è del distributore, che pubblica anche una matrice di calibrazione. Non servono quella matrice o script remoti in esecuzione. Manca una prova indipendente della revisione esatta usata nella conversione come un riferimento `.src_sha` verificabile. Gli hash corrispondono ai file LFS alla revisione fissata.

## Riproduzione manuale

Usa PowerShell 7.4 o successivo nella directory del repository. Servono Docker Desktop con WSL 2 e container Linux, il driver NVIDIA e spazio nel disco virtuale Docker. Esegui `git status --short --branch` e passa al ramo indicato con la cartella di lavoro pulita. Il cambio di ramo non sostituisce il container in esecuzione. Per una variante nuova crea prima un branch dedicato con `git switch -c prova/<motore>-<variante>-262k`.

```powershell
git switch prova/tandem-udq4-mtp-batch-262k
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

Il volume esterno `qwen4-tandem-udq4-mtp` è dedicato a questa variante. Se esiste già con i file completi passa alla verifica. I GGUF di ggml-org nel volume `qwen4-models` e gli altri modelli restano intatti. Non scrivere sopra altri file. Il download richiede accesso a Hugging Face soltanto per questa fase. `-C -` riprende un trasferimento parziale della stessa revisione.

```powershell
$vol = 'qwen4-tandem-udq4-mtp'
docker volume create $vol
$base = 'https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/3260a77d6f04ad2a5b227b1915b6a1d148140fad'
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${vol}:/models" -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-0000[1-2]-of-00002.gguf"
if ($LASTEXITCODE) { throw 'Download non completato' }
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${vol}:/models" -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf"
if ($LASTEXITCODE) { throw 'Download non completato' }
```

**Verifica obbligatoria** anche con pesi già presenti. Dopo aver riaperto PowerShell ridefinisci `$vol` e `$image`.

```powershell
docker run --rm --pull never --network none --user 1000:1000 -v "${vol}:/models:ro" -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if ($LASTEXITCODE) { throw 'Controllo SHA-256 fallito, fermarsi' }
```

Richiedi `OK` per ogni file elencato in [SHA256SUMS](SHA256SUMS). Il trasferimento usa UID 0 solo per creare i file nel nuovo volume. Il servizio legge il volume come utente 1000.

### Avvio

Controlla il piano prima del caricamento. Devono comparire il modello UD-Q4_K_XL, la testa MTP separata e il contesto da 262.144.

```powershell
$argsPiano = (docker compose config --format json | ConvertFrom-Json).services.llm.command
docker compose run --rm --no-deps -T llm --tandem-plan @argsPiano
```

```powershell
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps -a
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$id = 'qwen4'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw .\api-key.txt).Trim() }
(Invoke-WebRequest "$api/health" -NoProxy -SkipHttpErrorCheck).StatusCode
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id
```

Attendi HTTP 200 e l'alias `qwen4`. La salute del servizio da sola non dimostra che la finestra si riempia. In una seconda finestra controlla il consumo di memoria. In caso di pressione persistente e GPU ferma interrompi il solo servizio con `docker compose stop llm`.

```powershell
nvidia-smi
docker stats --no-stream
docker compose exec -T llm cat /sys/fs/cgroup/memory.events /sys/fs/cgroup/memory.swap.current
wsl -d docker-desktop --exec cat /proc/pressure/memory
```

## Impostazioni del client

Base URL OpenAI `http://127.0.0.1:8080/v1`, modello `qwen4`, Bearer dal file `api-key.txt`. Usa un solo turno di testo alla volta. I due JSON sono esempi di parametri per il client, non prove di prestazione. Lo strumento fittizio di coding descrive un formato di risposta. Non esegue operazioni reali.

| Profilo | Ragionamento | Budget ragionamento | Uscita totale | Margine teorico per input |
|---|---|---:|---:|---:|
| [Chat](chat.json) | low | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | high | 8.192 | 32.768 | 229.376 |

Nell'input rientrano template, cronologia, risultati degli strumenti e istruzioni. Il ragionamento è compreso nell'uscita. Con 262.000 token già in ingresso restano solo 144 token per completare il turno. Una prova di carico a finestra piena non misura la qualità di una modifica al codice o la stabilità di una sessione lunga.

## Prova a finestra piena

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
$prova = @{model=$id; messages=$messaggi; reasoning_effort='low'} | ConvertTo-Json -Depth 6
$prompt = Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$test = @{content=$prompt.prompt; add_special=$true; parse_special=$true} | ConvertTo-Json -Compress
$conta = Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0
$numero = $conta.tokens.Count
$numero
```

Controlla il conteggio prima di inviare la chat. Con la revisione indicata punta a 262.000 token di input. Se necessario varia `$pad` di un'unità per token e rifai solo il conteggio. Il dato definitivo è `usage.prompt_tokens`. Il primo invio senza credenziali deve essere rifiutato con HTTP 401.

```powershell
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_tokens=144
    cache_prompt=$false; stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
$anonima = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType 'application/json' -Body $body -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 30
if ($anonima.StatusCode -ne 401) { throw 'Controllare autenticazione' }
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

Per confrontare le richieste controlla che `prompt_n` corrisponda al conteggio iniziale, che i token in cache siano zero e che la prima riga sia esatta. La lettura e la generazione sono le velocità riportate dal motore. La preparazione dei pesi prima della richiesta è esclusa dal cronometro.

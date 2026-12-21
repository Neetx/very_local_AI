# Qwen4 su Basalt con 262.144 token utili

Branch `prova/basalt-cache-262k` per Windows, Docker Desktop, WSL 2 e RTX 5070 Ti da 16 GB. Nessun aggiornamento hardware. Per il servizio usa [compose.yaml](compose.yaml). Per i parametri delle richieste vedi [chat](chat.json) e [coding agent](coding-agent.json).

## Cosa misuriamo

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

Per confrontare i profili locali leggi `git show prova/tandem-batch-262k:README.md`. Il riferimento per Basalt privo di cache è `git show 57f6bb5:README.md`. Quest'ultimo ha richiesto circa 168 s di attesa che non comparivano nei tempi interni. I due profili a 10 GiB richiedono l'aumento temporaneo di WSL e non sono necessari per avviare questa configurazione.

[Basalt passa dal ragionamento al testo](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service.py#L511-L556) con una nuova chiamata al motore quando termina il budget di pensiero. Con `--prompt-cache 0` il motore [scarta lo stato riutilizzabile](https://github.com/jesdga95/basalt/blob/v0.10.0/src/program/serve/request_finish.cpp#L55-L57) e deve ricominciare a leggere il prompt. I [tempi restituiti al client](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service_finish.py#L86-L95) riportano la prima lettura senza isolare il costo della seconda. Questa variante abilita `--prompt-cache 2 --prompt-cache-every 0`. La richiesta di misura va inviata dopo aver ricreato il container e prima di qualsiasi altra generazione, per distinguere il riuso interno da una richiesta già elaborata.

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

### Avvio

La CLI del progetto esegue i propri controlli di CUDA, modello e dipendenze in fase di avvio. Il pannello web rimane su 127.0.0.1 all’interno del container, senza porta pubblicata.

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
$prova = @{model=$id; messages=$messaggi; output_config=@{effort='low'}} | ConvertTo-Json -Depth 6
$conta = Invoke-RestMethod "$base/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$numero = $conta.input_tokens
$numero
```

Controlla il conteggio prima di inviare la chat. Con la revisione indicata punta a 262.000 token di input. Se necessario varia `$pad` di un'unità per token e rifai solo il conteggio. Il dato definitivo è `usage.prompt_tokens`. Il primo invio senza credenziali deve essere rifiutato con HTTP 401.

```powershell
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_completion_tokens=144
    stream=$true; stream_options=@{include_usage=$true}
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

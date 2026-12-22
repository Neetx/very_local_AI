# Ripetere le misure di Qwen4 in PowerShell

Per i numeri vedi [RISULTATI.md](RISULTATI.md). Un solo servizio Docker per volta. Ogni variante di questa serie mantiene lo slot da **262.144 token**. Una richiesta da 16.316 token misura la lettura di un input più corto nella stessa finestra. Usa i pesi e l’immagine indicati nel README della variante, verifica i relativi SHA-256 prima del caricamento e conserva le chiavi locali. I comandi qui sotto presuppongono che l’installazione locale sia già completa.

## Scegliere una configurazione

Le cinque configurazioni sono conservate per commit nei [branch dei motori](ESPERIMENTI.md). I benchmark W1 e W4 hanno una [procedura dedicata](TANDEM.md#ripetere-le-misure). Dalla radice del repository verifica di avere una cartella di lavoro pulita, ferma il servizio quando è inattivo e passa al ramo del test. `docker compose down` rimuove il container e la rete di progetto. I volumi esterni dei modelli rimangono disponibili. Non usare l’opzione `-v`.

| Motore | Commit del profilo | Riferimento iniziale |
|---|---|---|
| llama.cpp Q2_K con profili | `fa7bd62` | `f46c5bb` |
| Tandem Q2_K statico, 17 strati di esperti su CPU | `9b85823` | `0018dd4` |
| Tandem UD-Q4_K_XL con MTP | `6dbfa95` | `b39ae40` |
| Basalt NVFP4 | `253cf48` | `43bb0ca` |
| Magnitude Q2_K | `fd4ead3` | `c475e9b` |

Esempio per Tandem con MTP, da PowerShell 7.4 o successivo.

```powershell
git status --short --branch
docker compose down
git switch --detach 6dbfa95
docker compose config --quiet
docker compose config --images
```

Dopo le verifiche di immagine e volume del README avvia il servizio. Se i file sono già presenti evita qualsiasi download o build. Attendi che `/health` restituisca 200. Usa `docker compose ps` per confrontare il servizio effettivo con quello del ramo. Git da solo non riavvia Docker.

```powershell
docker compose up -d --no-build --pull never llm
docker compose ps
$api = 'http://127.0.0.1:8080'
```

Per llama.cpp, Tandem e Basalt imposta il client come segue.

```powershell
$base = "$api/v1"
$id = 'qwen4'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw -LiteralPath api-key.txt).Trim() }
```

Solo per Magnitude usa la chiave dedicata e il percorso del suo README. Verifica prima il file locale ignorato da Git e il caricamento del modello. La chiave consente anche il controllo del server e deve rimanere privata.

```powershell
$base = "$api/inference/v1"
$id = 'local:qwen4-35b-a3b-q2_k:3bce9f711bbd'
$headers = @{ Authorization = 'Bearer ' + (Get-Content -Raw -LiteralPath .env.magnitude.json | ConvertFrom-Json).network.apiKey }
docker compose exec -T llm magnitude models load $id
docker compose exec -T llm magnitude models list --all
```

Quando il motore è pronto, controlla il modello restituito.

```powershell
(Invoke-WebRequest "$api/health" -NoProxy -MaximumRedirection 0).StatusCode
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

## Misure brevi

Usa i due JSON del branch attivo. I campi per budget e limite di uscita variano in base al server. Invia la chat, la richiesta del file simulata e poi la correzione con la cronologia della chiamata. Le prove usano il campionamento del profilo e non fissano un seme. Per ciascun corpo della richiesta esegui il blocco [Misura in streaming](#misura-in-streaming).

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

## Registri sintetici

Esegui a turno le tre misure con i parametri della tabella su llama.cpp e Tandem. Per Basalt e Magnitude usa i rispettivi README per il conteggio e i campi JSON specifici. I testi di prova sono uguali. **Con WSL standard non rilanciare il registro da 262.000 su Magnitude**. Quel tentativo ha esaurito la memoria. L’unico risultato completo per quella cella viene dal test storico con limite temporaneo a 10 GiB.

| Input effettivo | `$n` | `$pad` |
|---:|---:|---:|
| 16.316 | 138 | 18 |
| 131.072 | 1118 | 114 |
| 262.000 | 2238 | 2 |

Per llama.cpp e Tandem prepara una richiesta con i comandi seguenti. Inizia dalla prima riga della tabella.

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
$prova = @{model=$id; messages=$messaggi; reasoning_effort='low'} | ConvertTo-Json -Depth 6
$prompt = Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$test = @{content=$prompt.prompt; add_special=$true; parse_special=$true} | ConvertTo-Json -Compress
$conta = Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0
$numero = $conta.tokens.Count
$numero
```

Controlla il conteggio formattato prima della chat. Varia `$pad` solo se necessario, poi ripeti il conteggio. Il test richiede 48 token di ragionamento e 144 di output complessivo. La risposta deve contenere i tre codici in ordine sulla prima riga. I tempi escludono la preparazione e il conteggio del testo. Su llama.cpp e Tandem invia ogni registro con cache del prompt disattivata.

```powershell
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_tokens=144
    cache_prompt=$false; stream=$true; stream_options=@{include_usage=$true}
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
                if ($null -ne $tc.index -and $tc.index -ne 0) {throw 'Chiamate multiple'}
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

Per confrontare le letture integrali, verifica che `new` corrisponda al conteggio iniziale e che `cached` sia zero. Nel secondo turno di coding è normale trovare token riutilizzati. `pp` e `tg` sono rispettivamente le velocità di lettura dei token nuovi e di generazione riportate dal motore. Tutti i tempi del client sono in millisecondi.

Durante le richieste lunghe controlla lo stato da un’altra finestra.

```powershell
docker compose ps
nvidia-smi
docker stats --no-stream
docker compose exec -T llm cat /sys/fs/cgroup/memory.events /sys/fs/cgroup/memory.swap.current
wsl -d docker-desktop --exec cat /proc/pressure/memory
```

Se il servizio si blocca per pressione sulla memoria, interrompi il solo servizio con `docker compose stop llm`. Un’interruzione senza risposta non fornisce una stima del tempo al primo token.

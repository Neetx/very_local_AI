# Cache persistente e coding a 262.144 token

**llama.cpp ha riutilizzato 260.768 token da disco dopo la ricreazione del container.** Ha letto solo 32 token nuovi per la prima richiesta. Ripristino e cinque turni hanno richiesto 26,763 s a modello pronto. La prima costruzione dello stato è costata 1.158,509 s, circa 19 minuti e 19 secondi, incluso il salvataggio.

Prova locale del 21 dicembre 2026 con Qwen4-35B-A3B su RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM, Windows 11 e Docker Desktop su WSL 2 standard (7,71 GiB visibili). Un servizio per volta, un solo slot e accesso autenticato da localhost. Nessun nuovo download.

[Confronto](#confronto) · [Misure per turno](#misure-per-turno) · [Preparare il prefisso](#preparare-il-prefisso) · [Ripristinare lo slot](#ripristinare-lo-slot) · [Ripetere la sessione](#preparare-la-sessione)

## Confronto

| A servizio pronto | llama.cpp b13559 Q2_K | Basalt 0.10.0 NVFP4 |
|---|---:|---:|
| Prima sessione partendo senza stato, 5 turni | 1.181,467 s con preparazione e salvataggio | 180,445 s |
| Stato letto da disco dopo ricreazione | 3,025 s | Persistenza disattivata nel profilo |
| Turno 1, dal POST al primo token | 2,478 s dopo il ripristino | 121,525 s |
| Turni da 2 a 5, generazione inclusa | 19,344 s | 47,267 s |
| Turni da 1 a 5, sole richieste HTTP | 23,738 s | 180,445 s |
| **Ripresa dopo ricreazione, stato e 5 turni** | **26,763 s** | **180,445 s** |
| Avvio del servizio e verifiche, misurati separatamente | 19,927 s | 42,268 s |
| Somma di avvio, ripresa e 5 turni | 46,690 s | 222,713 s |

Per llama.cpp la prima sessione somma preparazione, salvataggio e richieste sullo slot ancora attivo. La seconda usa il file dopo aver verificato che il container fosse effettivamente cambiato. Per Basalt lo stesso ciclo a modello caricato dopo la ricreazione fornisce sia il riferimento senza stato sia quello di ripresa. Le somme escludono costruzione dei messaggi, conteggio preliminare, azioni del client tra richieste e test di autenticazione.

**Decisione pratica.** Basalt parte prima su un contesto completamente nuovo. Per riaprire lo stesso progetto con un prefisso stabile e già preparato conviene il profilo llama.cpp con ripristino esplicito. Entrambi i server conservano il contesto durante la sessione attiva. Le differenze di tempo dipendono anche dai pesi e dalla lunghezza delle risposte. Nei due cicli dopo ricreazione llama.cpp ha prodotto 566 token e Basalt 832. Il confronto riguarda queste due configurazioni. Non abbiamo misurato una variante Basalt con persistenza su disco.

**Quando si recupera il tempo iniziale?** Se il servizio viene ricreato fra una sessione e l’altra e il prefisso resta identico, la stima a modello pronto è di **8 sessioni** da cinque turni per recuperare il costo iniziale. Il calcolo usa 1.181,467 s per la prima e 26,763 s per ciascuna ripresa su llama.cpp, contro 180,445 s per sessione su Basalt. È una proiezione sui tempi misurati. Con un servizio sempre attivo entrambi riusano lo slot e il calcolo cambia.

### Che cosa ha funzionato

- Sul ramo `prova/llama-cpp-cache-262k` il file di stato contiene i 260.768 token del prefisso sintetico preparato **prima** di generare la conversazione. Il file misura 3.758.483.300 byte (3,50 GiB). Preparazione a 225,81 tok/s in 1.154,955 s e salvataggio in 3,554 s. Il server ha contato un token predetto con `n_predict=0`, ma ha salvato solo i token in ingresso. Anche il controllo preliminare da 992 token ha confermato il conteggio.
- Con `--cache-ram 0`, dopo ricreazione, il server ha letto dal volume gli stessi byte. La prima richiesta ha confermato `n_saved = n_restored = timings.cache_n = usage.prompt_tokens_details.cached_tokens = 260768` e `timings.prompt_n = 32`. L’origine del riuso è verificabile perché nessun altro prompt è stato elaborato dalla nuova istanza prima di quel turno.
- Cambiando solo l’ultima frase del ticket, i primi 260.768 ID sono rimasti identici. Il ripristino sul servizio già avviato ha richiesto 3,907 s. Il primo turno ha elaborato 33 token nuovi su 260.801. Il ciclo è durato 28,102 s incluso il ripristino. Modificare un file o un’istruzione dentro il prefisso può invalidarne una parte o costringere il motore ibrido a rileggerlo. Mantieni le parti variabili alla fine. Il file non è un salvataggio della cronologia del client.
- Tutti i cicli completati hanno chiesto il file corretto, proposto una correzione che conserva lo zero, incluso istruzioni `assert` sui casi limite e recuperato i tre codici lontani. Verifica testuale, senza esecuzione di azioni o codice. Al terzo turno Basalt dopo ricreazione ha usato un iteratore invece di un’espressione generatrice. La prima riga del riepilogo finale ha superato il controllo esatto `0 -2 -1` nei due cicli llama.cpp con ticket originale. Lo ha fallito con ticket modificato e nei due cicli Basalt. Il controllo esatto non distingue da solo un problema di formato da un errore nei risultati.
- Il quinto turno di ciascuna sequenza ha usato 262.000 token di ingresso e 144 di uscita, terminando per lunghezza. Anche il secondo turno di Basalt dopo ricreazione e quello di llama.cpp con frase modificata hanno raggiunto il limite. Con Basalt il contatore di ragionamento può superare il budget richiesto, come nella prova a richiesta singola. Non è una validazione del lavoro autonomo su un intero progetto.

### Limiti e sicurezza

La prima richiesta su Basalt ha restituito un flusso incompleto, 260.800 token registrati e zero generati. Il modello risultava scarico, senza `oom_kill` del container. La causa precisa rimane indeterminata. Il successivo invio ha caricato il modello e completato il ciclo. Per il confronto principale abbiamo ricreato il container e atteso che fosse pronto. Basalt ha raggiunto 1 GiB di swap e Windows ha avuto solo 556 MiB di memoria ancora impegnabile al termine del ciclo. A fine ripresa llama.cpp il valore era 1.096 MiB e il container usava circa 7,4 MiB di swap. Le misure sono singole osservazioni sul PC, non garanzie di stabilità.

La cache dello slot attivo e il file persistente hanno scopi diversi. `--cache-prompt` rende esplicito il riuso, già abilitato di default. `--ctx-checkpoints 2` conserva due checkpoint sul motore ibrido. `--cache-ram 0` evita la cache aggiuntiva in RAM. Nessun salvataggio automatico delle chat. L’[API nativa di llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md#L1206-L1254) consente di salvare e caricare lo slot su richiesta. Il [recupero di un checkpoint](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/server-context.cpp#L4186-L4233) può anche fallire e far ripartire il calcolo. Controlla i token effettivi. Le operazioni di salvataggio e ripristino senza chiave hanno restituito 401, il monitoraggio GET degli slot è disabilitato (501). La directory è 0700, il file della prova è stato ristretto a 0600. Nessuna cifratura del contenuto.

## Misure per turno

Tutti i tempi sono in secondi. Il primo token include il ragionamento. La colonna Testo o tool misura il primo contenuto visibile oppure l’inizio della chiamata a `read_file`. Le velocità sono quelle del server. Il client cronometra ciascuna POST autenticata fino a `[DONE]`. Le letture riguardano solo i token nuovi. Il quinto turno contiene parole di riempimento aggiunte in coda per compensare le diverse lunghezze delle conversazioni e raggiungere esattamente 262.000 token di input.

### llama.cpp dopo la ricreazione

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

### Basalt dopo la ricreazione

Cinque richieste in **180,445 s** con 832 token prodotti. Dal secondo al quinto turno il server ha letto 516 token nuovi su 1.045.809 in 47,267 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 0 | 260.800 | 97 | 2.168,60 | 8,00 | 121,525 | 131,212 | 133,178 | `tool_calls` |
| Correzione | 260.937 | 260.896 | 41 | 320 | 10,20 | 15,90 | 4,422 | 14,160 | 23,369 | `length` |
| Test | 261.306 | 261.256 | 50 | 218 | 25,40 | 24,90 | 2,324 | 6,418 | 10,320 | `stop` |
| Codici | 261.566 | 261.523 | 43 | 53 | 26,10 | 24,60 | 1,838 | 3,066 | 3,830 | `stop` |
| Riepilogo | 262.000 | 261.618 | 382 | 144 | 127,40 | 19,60 | 3,299 | 5,117 | 9,748 | `length` |

### llama.cpp subito dopo il salvataggio

Cinque richieste in **22,958 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,222 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 15,83 | 36,67 | 2,157 | 3,194 | 3,736 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 57,45 | 39,76 | 0,828 | 2,098 | 6,242 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 67,62 | 41,09 | 0,932 | 0,932 | 3,162 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 51,47 | 39,13 | 0,965 | 1,806 | 2,302 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 165,46 | 41,02 | 4,022 | 5,194 | 7,516 | `length` |

### llama.cpp con ultima frase modificata

Cinque richieste in **24,195 s** con 706 token prodotti. Dal secondo al quinto turno il server ha letto 641 token nuovi su 1.045.584 in 20,926 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 21,38 | 35,88 | 1,659 | 2,747 | 3,269 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 320 | 46,10 | 40,68 | 0,973 | 4,198 | 8,819 | `length` |
| Test | 261.269 | 261.219 | 50 | 104 | 75,43 | 41,86 | 0,751 | 1,499 | 3,217 | `stop` |
| Codici | 261.415 | 261.372 | 43 | 79 | 67,08 | 41,47 | 0,735 | 2,151 | 2,622 | `stop` |
| Riepilogo | 262.000 | 261.493 | 507 | 144 | 188,40 | 41,18 | 2,774 | 3,988 | 6,268 | `length` |

### Basalt con ricaricamento nella prima richiesta

Cinque richieste in **220,196 s** con 740 token prodotti. Dal secondo al quinto turno il server ha letto 608 token nuovi su 1.045.730 in 48,915 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 0 | 260.800 | 90 | 2.049,90 | 7,10 | 158,625 | 168,353 | 171,281 | `tool_calls` |
| Correzione | 260.930 | 260.889 | 41 | 318 | 8,20 | 15,60 | 5,347 | 15,388 | 24,702 | `stop` |
| Test | 261.296 | 261.247 | 49 | 166 | 22,60 | 22,70 | 2,574 | 6,236 | 9,824 | `stop` |
| Codici | 261.504 | 261.461 | 43 | 22 | 22,40 | 12,70 | 2,496 | 2,496 | 3,689 | `stop` |
| Riepilogo | 262.000 | 261.525 | 475 | 144 | 136,10 | 18,40 | 3,828 | 6,144 | 10,700 | `length` |

## Riprodurre il confronto

Usa PowerShell 7.4 o successivo nella directory del repository. Sul ramo `prova/llama-cpp-cache-262k` il [README](README.md) indica come creare il volume di stato. Per Basalt usa il ramo `prova/basalt-confronto-262k`. Esegui `docker compose down` prima di passare all’altro ramo con la cartella di lavoro pulita, poi avvia il servizio come descritto nel suo README. Nessuna modifica di WSL. Non cancellare i volumi.

Il ripristino da disco richiede la stessa build, gli stessi pesi, lo stesso template e la stessa configurazione usati al salvataggio. Il volume è `qwen4-llamacpp-kv-b13559`. Contiene token ricostruibili. Usa esclusivamente il materiale sintetico sotto. Avvia la prova su un servizio dedicato senza altri client. Evita richieste concorrenti tra preparazione e salvataggio.

### Preparare la sessione

Su entrambi i motori usa `coding-agent.json` del ramo attivo. Sistema, tool e testo della richiesta sono gli stessi. Il client conserva tutto lo scambio solo in memoria, incluse le informazioni necessarie al template. Il primo messaggio utente contiene il registro e termina con il ticket su `first_even`. Per ripetere una sessione da zero esegui di nuovo questo blocco.

```powershell
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$q=Get-Content -Raw -LiteralPath coding-agent.json |ConvertFrom-Json -AsHashtable
$q.temperature=0
$q.stream=$true
$q.stream_options=@{include_usage=$true}
$q.chat_template_kwargs=@{preserve_reasoning=$true}
$llama=$q.Contains('max_tokens')
if($llama){$q.cache_prompt=$true}
$max=if($llama){'max_tokens'}else{'max_completion_tokens'}
$q[$max]=192
$q.reasoning_budget_tokens=96
$n = 2224
$pad = 229
$intro="Registro CI del progetto. Tre righe ALLARME contengono i codici di incidente, da ricordare per il report finale. Ora usa il ticket dopo il registro.`n"
$end="Fine del registro. Ticket prioritario. "+$q.messages[1].content+" Prima di rispondere chiama read_file una sola volta per src/example.py."
$records="Esecuzione {0:D5} | ordini | risposta 200 | durata {1:D3} ms | righe {2:D4}`nEsecuzione {0:D5} | indice aggiornato | documenti {2:D4} | attesa {1:D3} ms`nEsecuzione {0:D5} | coda elaborata | tentativi 1 | ritardo {3:D3} ms`nEsecuzione {0:D5} | archivio salvato | dimensione {2:D4} KiB | blocchi {3:D3}`n"
$righe = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALLARME 456729 | ordini`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALLARME 831605 | indice`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALLARME 274193 | archivio`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$prefix=$intro+($righe -join '')+'Conferme'
$q.messages[1].content=$prefix+(' OK' * $pad)+"`n"+$end
$prova=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'template non disponibile'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$conta=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$numero=$conta.tokens.Count
"input previsto=$numero"
if ($numero -ne 260800) { throw 'Verificare template e conteggio' }
```

Per Basalt, dopo aver accertato che `/health` indica un modello caricato, vai direttamente ai [turni di coding](#turni-di-coding). Per llama.cpp scegli una delle due strade in funzione della presenza di un prefisso già salvato.

### Preparare il prefisso

Solo al primo utilizzo di **llama.cpp**. Il prefisso comprende 260.768 token. Tratteniamo gli ultimi 32 token della richiesta per verificare la continuazione. Si usa il tokenizer del server e si inviano gli ID numerici a `/completion`. È un’operazione nativa di preparazione, separata dalla successiva chat OpenAI. Il parametro `n_predict=0` sulla build provata può comunque far risultare un token predetto. Non aggiungerlo alla conversazione. Controlla che il numero di token salvati sia esattamente quello del prefisso.

Scegli un nome nuovo, senza percorsi. Inizia con uno slot libero. Su un container appena ricreato la memoria dello slot è vuota. Non inviare altre richieste tra la preparazione e il salvataggio.

```powershell
$name = 'ci-260768-' + [guid]::NewGuid().ToString('N') + '.bin'
$name
docker compose exec -T llm test ! -e "/state/slots/$name"
if ($LASTEXITCODE) { throw 'Scegli un nome nuovo' }
$tokens=$conta.tokens[0..($numero-33)]
$inputN=$tokens.Count
"prefisso previsto=$inputN"
$warm=@{id_slot=0;prompt=$tokens;n_predict=0;cache_prompt=$true;temperature=0} |ConvertTo-Json -Depth 6 -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$warmRes=Invoke-RestMethod "$api/completion" -Headers $headers -Method Post -ContentType 'application/json' -Body $warm -NoProxy -MaximumRedirection 0 -TimeoutSec 3600
$clock.Stop()
"prefill $($clock.ElapsedMilliseconds) ms"
$warmRes|Select-Object tokens_evaluated,tokens_predicted,stop_type,id_slot,truncated|ConvertTo-Json -Compress
$warmRes.timings |Select-Object cache_n,prompt_n,prompt_ms,prompt_per_second,predicted_n |ConvertTo-Json -Compress
if ($warmRes.tokens_evaluated -ne $inputN -or $warmRes.truncated -or $warmRes.tokens_predicted -gt 1){throw 'verifica prefill'}
$f=@{filename=$name}|ConvertTo-Json -Compress
$bare=Invoke-WebRequest "$api/slots/0?action=save" -Method Post -ContentType 'application/json' -Body $f -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 25
"slot anonimo $($bare.StatusCode)"
if($bare.StatusCode -ne 401){throw 'autenticazione slot'}
$clock=[Diagnostics.Stopwatch]::StartNew()
$saved=Invoke-RestMethod "$api/slots/0?action=save" -Headers $headers -Method Post -ContentType 'application/json' -Body $f -NoProxy -MaximumRedirection 0 -TimeoutSec 300
$clock.Stop()
"save ms=$($clock.ElapsedMilliseconds)"
$saved|Select-Object id_slot,n_saved,n_written,timings |ConvertTo-Json -Compress
if ($saved.n_saved -ne $inputN -or $saved.n_written -lt 1){throw 'verifica salvataggio'}
docker compose exec -T llm chmod 600 "/state/slots/$name"
if ($LASTEXITCODE) { throw 'Controllare i permessi del file' }
```

Annota il nome del file. Puoi procedere ai [turni di coding](#turni-di-coding) usando lo slot corrente oppure ricreare il servizio e verificare la persistenza. La cartella è privata, ma il contenuto è in chiaro. Gli endpoint di salvataggio e ripristino sono accessibili a chi possiede la chiave del servizio. Non usarli per salvare una conversazione in corso con risposte o dati riservati.

### Ripristinare lo slot

Solo per **llama.cpp**, dopo un riavvio o una ricreazione. Prima prepara lo stesso messaggio e il conteggio con il blocco [Preparare la sessione](#preparare-la-sessione), senza inviarlo alla chat. Se hai appena salvato il file e vuoi riprodurre la prova di persistenza, ricrea il container e attendi HTTP 200 da `/health`.

```powershell
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
(Invoke-WebRequest "$api/health" -NoProxy -SkipHttpErrorCheck).StatusCode
```

Usa il nome annotato, per esempio quello della prova locale. Il file non è in Git. Sulla prima installazione è necessario produrlo con il blocco precedente. Non importare file di stato da altre persone.

```powershell
$name = 'ci-260768-20261221-v1.bin'
$inputN = 260768
$f=@{filename=$name}|ConvertTo-Json -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$restored=Invoke-RestMethod "$api/slots/0?action=restore" -Headers $headers -Method Post -ContentType 'application/json' -Body $f -NoProxy -MaximumRedirection 0 -TimeoutSec 300
$clock.Stop()
"restore ms=$($clock.ElapsedMilliseconds)"
$restored|Select-Object id_slot,n_restored,n_read,timings |ConvertTo-Json -Compress
if ($restored.n_restored -ne $inputN -or $restored.n_read -lt 1){throw 'verifica ripristino'}
```

Controlla nella prima risposta dopo il ripristino i contatori `cache_n`, `prompt_n` e `usage.prompt_tokens_details.cached_tokens`. La loro somma utile è `cache_n + prompt_n = usage.prompt_tokens`. Il conteggio `cached_tokens` conferma `cache_n` e non si somma una seconda volta.

Per ripetere anche la variante con ticket modificato, riparti dal blocco iniziale, cambia soltanto la frase finale prima del conteggio e carica lo stesso stato. Questa volta attenditi 260.801 token formattati anziché 260.800. Nel controllo iniziale adegua il numero atteso solo per questa variante.

```powershell
$q.messages[1].content = $q.messages[1].content.Replace("una sola volta per src/example.py.", "esattamente una volta sul file src/example.py.")
```

### Turni di coding

Il profilo resta `high`, con temperatura zero e schema degli strumenti costante. Limitiamo l’uscita per lasciare spazio alle interazioni successive. Il budget di ragionamento è incluso nell’uscita e alcuni motori lo superano durante la chiusura del pensiero.

| Turno | Prova | Budget ragionamento | Limite di uscita |
|---|---|---:|---:|
| 1 | Chiamata simulata a `read_file` | 96 | 192 |
| 2 | Correzione del difetto che perde lo zero | 128 | 320 |
| 3 | Assert per generatore e sequenza vuota | 96 | 224 |
| 4 | Recupero dei tre codici dal registro iniziale | 80 | 192 |
| 5 | Verifica dei tre risultati e spiegazione | 48 | 144 |

Per ciascun turno imposta `$turn` da 1 a 5 in sequenza. Non eseguire il codice restituito dal modello. Mantieni la stessa finestra di PowerShell per tutta la sessione.

```powershell
$turn = 1
$limits = @(192,320,224,192,144)
$budgets = @(96,128,96,80,48)
$q[$max] = $limits[$turn-1]
$q.reasoning_budget_tokens = $budgets[$turn-1]
```

Solo al turno 5, prima di costruire `$body`, completa l’ultima richiesta a 262.000 token di ingresso. Le ripetizioni sintetiche simulano il testo aggiuntivo di un report CI. Non vengono inserite nel prefisso già elaborato.

```powershell
$prova=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'template non disponibile'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$conta=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$numero=$conta.tokens.Count
"input previsto=$numero"
$deltaPad = 262000 - $numero
if ($deltaPad -lt 0 -or $deltaPad -gt 1800) { throw 'Verificare la cronologia' }
$q.messages[-1].content = "CI" + (' OK' * $deltaPad) + "`n" + $last
```

Per ciascun turno prepara il corpo e poi esegui il blocco [Misura in streaming](MISURE.md#misura-in-streaming) senza modificare il corpo.

```powershell
$body = $q | ConvertTo-Json -Depth 24 -Compress
```

Per ogni risposta annota i soli contatori. Dopo i turni da 1 a 4 conserva il messaggio e accoda il successivo come nel blocco seguente. Non proseguire se lo strumento o il percorso sono diversi da quelli previsti. Il file viene simulato da una stringa costante. Nessuna lettura dal PC è collegata al tool.

```powershell
$assistant = @{role='assistant'; content=$risposta}
if ($pensiero) { $assistant.reasoning_content = $pensiero }
if ($turn -eq 1) {
    if ($fine -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
        throw 'Chiamata inattesa'
    }
    $assistant.tool_calls = @(@{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}})
    $code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
    $next = @{role='tool'; tool_call_id=$tcID; content=$code}
}
if ($turn -eq 2) {
    $next = @{role='user'; content='Aggiungi solo due assert Python di regressione per first_even. Usa un generatore con 3, -2, 0 e poi una lista vuota. Nessuna esecuzione.'}
}
if ($turn -eq 3) {
    $next = @{role='user'; content='Per il report della modifica recupera i tre codici ALLARME dal registro CI iniziale. Scrivi solo i tre numeri originali in ordine separati da spazi.'}
}
if ($turn -eq 4) {
    $risposta.Trim() -ceq '456729 831605 274193'
    $last = "Fine CI. Riepilogo per il revisore. Prima riga solo i risultati di first_even per [1,0,4], [3,-2,0] e [] separati da spazi. Poi spiega il difetto e i test in dettaglio."
    $next = @{role='user'; content="CI" + "`n" + $last}
}
if ($turn -lt 5) { $q.messages += @($assistant,$next) }
```

Per il turno 5 controlla la prima riga senza stampare il testo generato. Il limite complessivo può troncare la spiegazione seguente.

```powershell
($risposta.Trim() -split "\n")[0].Trim() -ceq '0 -2 -1'
```

I campi di velocità si riferiscono ai soli token elaborati dal motore. I tempi del client includono invio e streaming HTTP. I tempi di avvio, salvataggio, ripristino, costruzione del testo, compilazione del template e conteggio preliminare sono separati.

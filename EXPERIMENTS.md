# Esperimenti con Qwen4

Il profilo predefinito su `main` e `motore/basalt` usa **Basalt 0.10.0, pesi Q2_K convertiti e cache KV NVFP4**. Il PC di riferimento ha una RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM e Windows 11 con Docker Desktop e WSL 2. La VM standard dispone di 7,71 GiB. Un solo client, uno slot e 262.144 token utili complessivi.

[Installazione](README.md) · [Risultati](#risultati-a-confronto) · [Revisioni di Magnitude](#magnitude) · [Metodo](#metodo-di-misura) · [Streaming](#misura-in-streaming)

## Risultati a confronto

### Confronto diretto fra KV INT8 e NVFP4

**Il pack è identico nei due profili.** Il 22 dicembre 2026 abbiamo confrontato il profilo INT8 (`e5f1da9`) con la variante NVFP4 (`50b948d`). L'unico parametro di inferenza cambiato è `--kv`. Ogni formato usa il proprio volume. Anche nella colonna NVFP4 i pesi sono i Q2_K convertiti localmente, senza MTP. Il vecchio risultato di 21,30 tok/s riguarda un altro pack.

**Risultato.** Nei quattro cicli a caldo per formato, la mediana del decode sul quinto turno è salita da 51,5 a 80,3 tok/s (+55,9%). La durata mediana dei cinque turni è scesa da 20,95 s a 13,19 s (−37,0%). NVFP4 ha generato da 73,8 a 84,1 tok/s contro 48,1–53,8 con INT8. Dopo il ripristino il vantaggio di NVFP4 si riduce a +32,8% sul decode e −26,0% sulla durata. I dati sulla qualità restano misti. Il Compose di `50b948d` è ora quello di `main` e `motore/basalt`. Per INT8 usa `079e06c` nella cronologia di `main`.

#### Come leggere la prova

- Stesso PC, WSL standard, Basalt 0.10.0, un client e uno slot da 262.144 token utili. Alias `qwen4`, `--max-context 262152`, `--kv-pool full`, `--spec 0`, identici profili, schema degli strumenti e budget. Hash del pack e dei tre GGUF verificati. Non abbiamo svuotato le cache di sistema.
- Abbiamo alternato NVFP4 e INT8 in due serie. In ciascuna serie il primo ciclo parte da un container ricreato e pronto, poi ne seguono due a caldo. Ogni ciclo usa i cinque turni sintetici del branch Basalt con ragionamento high e temperatura zero. Dopo il tool simulato, le risposte entrano nella cronologia e possono cambiare il numero di token da leggere nei turni seguenti.
- Il quinto turno ha **262.000 token di ingresso e 144 di uscita in tutti i cicli**. I tok/s del quinto turno sono il decode riportato dal motore, incluso il ragionamento. Il rendimento dei cinque turni è la somma dei token prodotti divisa per la somma delle durate HTTP. Include le attese del servizio, esclude avvio, salvataggio, conteggio preliminare e intervalli fra richieste.
- La tabella mostra le mediane di durata, primo token (TTFT) e decode del quinto turno. Il rendimento e la quota di accessi agli esperti serviti dalla VRAM sul quinto turno sono aggregati. Solo due cicli per formato con ripristino e quattro a caldo. Nessuna garanzia di ripetibilità su un progetto reale.

| Stato | KV | Cicli | Cinque turni (s) | TTFT turno 1 (s) | TTFT turno 5 (s) | Decode turno 5 (tok/s) | Rendimento (tok/s) | Esperti in VRAM al turno 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Ripresa | INT8 | 2 | 31,7515 | 3,2145 | 2,4825 | 46,65 | 22,83 | 98,34% |
| Ripresa | NVFP4 | 2 | 23,5090 | 1,7955 | 1,9495 | 61,95 | 35,09 | 99,41% |
| Caldo | INT8 | 4 | 20,9485 | 0,5630 | 2,5720 | 51,50 | 35,93 | 98,33% |
| Caldo | NVFP4 | 4 | 13,1935 | 0,3430 | 0,8995 | 80,30 | 60,81 | 99,42% |

#### Registro senza riuso e profili ordinari

Una misura per formato, dopo la seconda serie sullo stesso processo. Il registro è interamente nuovo, con server e cache del sistema già caldi. I test brevi mantengono lo slot da 262.144 token. I profili ordinari usano il proprio campionamento. I tempi indicati sono in secondi.

| Carico | KV | Input | Riuso | Output | Lettura tok/s | Gen. tok/s | TTFT | Testo o tool | Totale |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Registro integrale | INT8 | 262000 | 0 | 144 | 3187,7 | 37,7 | 82,275 | 83,944 | 86,236 |
| Chat | INT8 | 87 | 0 | 166 | 40,9 | 49,9 | 2,172 | 4,216 | 5,500 |
| File | INT8 | 262 | 0 | 50 | 180,7 | 25,5 | 1,468 | 2,485 | 3,436 |
| Correzione | INT8 | 352 | 311 | 566 | 24,0 | 44,7 | 1,746 | 9,007 | 14,408 |
| Registro integrale | NVFP4 | 262000 | 0 | 144 | 3968,1 | 60,7 | 66,067 | 66,771 | 68,656 |
| Chat | NVFP4 | 87 | 0 | 214 | 69,5 | 68,2 | 1,295 | 3,417 | 4,433 |
| File | NVFP4 | 262 | 0 | 47 | 289,6 | 40,9 | 0,920 | 1,500 | 2,070 |
| Correzione | NVFP4 | 349 | 308 | 263 | 41,0 | 55,8 | 1,015 | 2,100 | 5,725 |

Su entrambi i formati la prima riga del registro integrale conteneva i tre codici corretti e la chat breve ha restituito l'orario atteso. In entrambi i test brevi di coding la richiesta di file era corretta, ma i controlli testuali sulla funzione e sul numero di assert non hanno confermato una correzione completa. Le risposte hanno lunghezze diverse.

**Controllo alla promozione, escluso dalle mediane.** NVFP4 ha recuperato 260.768 token in 0,711 s. I cinque turni sono durati 23,158 s. Ultimo turno da 262.000 + 144 token a 56,9 tok/s. Percorso, tre codici e prima riga del riepilogo corretti. Il controllo testuale non conferma la gestione dello zero né la sintassi del generatore. Nessun codice eseguito.

### Confronto operativo a 262k

| Misura | llama.cpp Q2_K | Tandem Q2_K statico | Basalt Q2_K con KV INT8 |
|---|---:|---:|---:|
| Preparazione e salvataggio del prefisso | 1.158,509 s | 996,420 s | circa 114,920 s |
| Primo token dal servizio pronto dopo riavvio | 5,503 s | 5,757 s | 2,563 s |
| Primo frammento di chiamata allo strumento | 6,823 s | 11,243 s | 5,845 s |
| Cinque turni dopo riavvio, ripristino incluso | 26,763 s | 58,223 s | 26,850 s |
| Token generati nei cinque turni | 566 | 824 | 783 |
| Cinque turni con prefisso attivo | 22,958 s | 55,007 s | 19,085 s |
| Ticket modificato con ripristino | 28,102 s | 43,965 s | 29,201 s |
| Ultimo turno originale, 262.000 + 144 | 7,037 s | 12,404 s | 5,230 s |
| Generazione ultimo turno originale | 41,59 tok/s | 25,15 tok/s | 49,90 tok/s |

Serie storica del 21–22 dicembre 2026 con ticket originale, salvo dove indicato. llama.cpp e Tandem leggono gli stessi GGUF. Basalt ha arrotondato 122 tensori in conversione. Le risposte hanno lunghezze diverse. La tabella seguente confronta i profili storici in singole richieste. **Basalt NVFP4** qui indica il vecchio pack di pesi NVFP4, diverso dal Q2_K attuale. ¹ Magnitude a 262k ha richiesto una VM temporanea da 10 GiB. Con WSL standard il container ha esaurito la memoria.

### Misure per singola richiesta

Il tempo al primo token include il ragionamento. Nella riga File la colonna Testo o chiamata identifica il primo evento di chiamata allo strumento. Tutti i tempi della tabella sono in secondi. I tempi storici disponibili al centesimo sono riportati con lo zero finale.

| Motore | Prova | Input (in cache) | Output | Lettura tok/s | Generazione tok/s | Primo token | Testo o chiamata | Totale |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Basalt (pesi NVFP4) | Chat | 87 (0) | 176 | 39,10 | 22,10 | 2,545 | 6,496 | 10,229 |
| Basalt (pesi NVFP4) | File | 262 (0) | 39 | 71,80 | 9,50 | 4,139 | 6,294 | 7,806 |
| Basalt (pesi NVFP4) | Correzione | 341 (300) | 229 | 11,40 | 16,90 | 3,893 | 9,801 | 17,173 |
| Basalt (pesi NVFP4) | 16k | 16.316 (0) | 144 | 1.204,40 | 15,00 | 14,064 | 17,903 | 22,140 |
| Basalt (pesi NVFP4) | 128k | 131.072 (0) | 144 | 1.864,80 | 21,30 | 71,846 | 73,538 | 78,344 |
| Basalt (pesi NVFP4) | 262k | 262.000 (0) | 144 | 1.957,00 | 20,90 | 134,372 | 136,075 | 140,998 |
| Magnitude Q2_K | Chat | 87 (0) | 233 | 20,89 | 33,73 | 4,364 | 9,356 | 11,295 |
| Magnitude Q2_K | File | 262 (0) | 42 | 97,05 | 22,78 | 3,931 | 4,929 | 5,734 |
| Magnitude Q2_K | Correzione | 344 (304) | 515 | 56,75 | 33,96 | 0,820 | 10,761 | 16,021 |
| Magnitude Q2_K | 16k | 16.316 (0) | 144 | 3.063,00 | 28,82 | 5,400 | 8,050 | 10,340 |
| Magnitude Q2_K | 128k | 131.072 (0) | 144 | 2.261,90 | 10,30 | 58,880 | 64,320 | 72,610 |
| Magnitude Q2_K | 262k¹ | 262.000 (0) | 144 | 1.541,40 | 9,49 | 170,620 | 178,770 | 185,700 |
| Tandem Q4 + MTP | Chat | 87 (0) | 149 | 15,86 | 26,17 | 5,555 | 9,108 | 11,203 |
| Tandem Q4 + MTP | File | 262 (0) | 42 | 67,66 | 18,68 | 3,951 | 5,030 | 6,145 |
| Tandem Q4 + MTP | Correzione | 344 (304) | 420 | 33,42 | 30,60 | 1,212 | 9,510 | 14,904 |
| Tandem Q4 + MTP | 16k | 16.316 (0) | 144 | 980,27 | 21,64 | 16,673 | 19,308 | 23,270 |
| Tandem Q4 + MTP | 128k | 131.072 (0) | 144 | 1.149,62 | 18,94 | 114,069 | 117,454 | 121,618 |
| Tandem Q4 + MTP | 262k | 262.000 (0) | 144 | 1.011,30 | 17,40 | 259,248 | 263,516 | 267,464 |
| llama.cpp Q2_K | Chat | 87 (0) | 203 | 15,54 | 42,77 | 5,626 | 8,439 | 10,337 |
| llama.cpp Q2_K | File | 262 (0) | 39 | 154,78 | 42,79 | 1,708 | 2,149 | 2,596 |
| llama.cpp Q2_K | Correzione | 341 (300) | 287 | 88,82 | 45,54 | 0,466 | 3,003 | 6,747 |
| llama.cpp Q2_K | 16k | 16.316 (0) | 144 | 245,92 | 45,39 | 66,374 | 67,482 | 69,524 |
| llama.cpp Q2_K | 128k | 131.072 (0) | 144 | 253,89 | 43,48 | 516,314 | 517,323 | 519,604 |
| llama.cpp Q2_K | 262k | 262.000 (0) | 144 | 252,65 | 41,32 | 1.037,127 | 1.038,366 | 1.040,578 |
| Tandem Q2_K statico | Chat | 87 (0) | 188 | 16,99 | 31,83 | 5,144 | 8,567 | 11,008 |
| Tandem Q2_K statico | File | 262 (0) | 39 | 118,15 | 40,16 | 2,343 | 2,804 | 3,302 |
| Tandem Q2_K statico | Correzione | 341 (300) | 171 | 72,52 | 42,84 | 0,586 | 1,993 | 4,554 |
| Tandem Q2_K statico | 16k | 16.316 (0) | 144 | 273,25 | 43,24 | 59,739 | 60,864 | 63,046 |
| Tandem Q2_K statico | 128k | 131.072 (0) | 144 | 253,29 | 36,25 | 517,529 | 518,714 | 521,474 |
| Tandem Q2_K statico | 262k | 262.000 (0) | 144 | 250,14 | 27,26 | 1.047,541 | 1.049,230 | 1.052,778 |

## Revisioni della prova

Per la cronologia completa, inclusi tentativi falliti e tabelle degli altri motori, usa `git show 50011e7:EXPERIMENTS.md` in un clone con cronologia completa. Per consultare una configurazione precedente usa `git show <commit>:compose.yaml` e `git show <commit>:README.md`. Non serve cambiare il servizio.

### Magnitude

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `fa110a5` | Q2_K, chat, coding e recupero di un codice | Primo token a 4,90 s per il registro da 16.316 token |
| `9849664`, `e46bb95` | Input da 131.072 token con budget da 5,5 GiB, poi 4 GiB senza swap del container | Due stalli senza primo token. Il secondo tentativo è stato fermato dopo circa cinque minuti |
| `e2ea29b` | Budget da 2,5 GiB | Fermato alla stima di memoria prima di inviare la richiesta |
| `cb21d48`, `c475e9b`, `fd4ead3` | Budget da 3 GiB, VM standard | 128k riusciti, memoria esaurita sul registro da 262.000 token |
| `e3bd675`, `788f30b` | VM temporanea a 10 GiB | 262.000 + 144 token completati, primo token a 170,62 s e generazione a 9,49 tok/s |

#### Quanto contesto regge con WSL alle impostazioni originali

**128k riusciti, 262k falliti.** Il 21 dicembre 2026 su `motore/magnitude` Magnitude 0.3.47 ha usato Qwen4 Q2_K con finestra da 262.144, budget di 3 GiB RAM e 14 GiB VRAM. Docker ha imposto al servizio 6,5 GiB di RAM, fino a 1 GiB di swap e una quota di 8 CPU. WSL disponeva di 7,71 GiB. La GPU è la 5070 Ti da 16 GB. Le righe seguenti sono misure singole in sequenza sul modello caldo. Ogni input è stato letto per intero senza cache.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 16.316 | 144 | 3.063,0 | 28,82 | 5,40 s | 8,05 s | 10,34 s | 3/3 |
| 131.072 | 144 | 2.261,9 | 10,30 | 58,88 s | 64,32 s | 72,61 s | 3/3 |

I tre codici sono comparsi esattamente nella prima riga nell'ordine corretto. Il limite di 144 token include il ragionamento e ha interrotto l'elenco successivo con `finish_reason=length`. La calibrazione iniziale da 1.088 token con caricamento del modello ha richiesto 60,03 s per il primo frammento, di cui 5,22 s misurati dal motore, e 64,52 s totali. Lettura a 214,4 tok/s e generazione di 144 token a 31,49 tok/s.

Il contatore locale ha poi verificato **262.000 token di input**. Il flusso si è chiuso dopo **41,05 s** senza primo token, dati di utilizzo o evento finale. Il container ha raggiunto 6,5 GiB, `memory.events` ha registrato `oom_kill 1` e Docker ha segnalato `OOMKilled=true` pur mostrando il servizio come sano. Non usare il tempo al guasto come TTFT. Non possiamo confermare quanti token abbia letto il modello prima del guasto.

**Uso pratico.** Una richiesta riuscita a 128k non garantisce stabilità per sessioni lunghe. Tieni il contesto più corto possibile e compatta la cronologia prima di avvicinarti a questa soglia. Usa i profili standard per il lavoro reale. A 262.000 token restano solo 144 token per tutta l'uscita. I tentativi con budget diversi sono archiviati come `9849664`, `e46bb95` e `e2ea29b`.

#### Confronto con 10 GiB temporanei per WSL

Per il confronto sullo stesso PC vedi `git show e3bd675:README.md` (commit `e3bd675`). Con il limite temporaneo della VM e 8,5 GiB di RAM più 1,5 GiB di swap per Docker, Magnitude ha completato entrambe le taglie. I budget interni, il modello e le richieste sono rimasti gli stessi.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 131.072 | 144 | 2.234,7 | 14,24 | 58,96 s | 62,87 s | 68,98 s | 3/3 |
| 262.000 | 144 | 1.541,4 | 9,49 | 170,62 s | 178,77 s | 185,70 s | 3/3 |

Con 262.000 token di input e 144 di output il server ha usato tutta la finestra, senza riutilizzare il prompt. Il TTFT è salito a 2,89 volte quello a 128k e la velocità di generazione è scesa del 33%. La prima riga è risultata corretta in entrambe le prove. Durante quella più lunga Windows è sceso a 246 MiB liberi in un campione. Queste sono misure singole. Per lavorare con un IDE aperto è prudente tenersi sotto 128k e compattare il contesto man mano. A fine prova abbiamo ripristinato il limite originale di WSL e il servizio di questo branch.

## Metodo di misura

Segui il [README](README.md) fino alla verifica del servizio, mantenendo la sessione PowerShell con `$api`, `$base` e `$headers`. Per ogni prova verifica che `llm` sia pronto e senza altri client. Il primo frammento di ragionamento può precedere il primo testo visibile. Non eseguire le azioni generate.

### Misure brevi

Usa i due JSON del branch attivo. I campi per budget e limite di uscita variano in base al server. Invia la chat, la richiesta del file simulata e poi la correzione con la cronologia della chiamata. Le prove usano il campionamento del profilo e non fissano un seme. Per ciascun corpo della richiesta esegui il blocco [Misura in streaming](#misura-in-streaming).

#### Chat

```powershell
$request = Get-Content -Raw -LiteralPath chat.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Dopo lo streaming verifica l’orario con `$risposta -match '11[:.]30'`.

#### Richieste per il coding in due turni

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

### Registri sintetici

Il test con tre codici usa il client del README. **Con WSL standard non inviare 262.000 token su Magnitude.** Il limite del container è stato raggiunto senza primo token.

| Input desiderato | `$n` | `$pad` |
|---:|---:|---:|
| 1.088 | 8 | 0 |
| 16.316 | 138 | 18 |
| 131.072 | 1118 | 114 |
| 262.000 (solo storico) | 2238 | 2 |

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

### Misura in streaming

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

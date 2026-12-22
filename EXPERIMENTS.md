# Esperimenti con Qwen4

Il profilo predefinito su `main` e `motore/basalt` usa **Basalt 0.10.0, pesi Q2_K convertiti e cache KV NVFP4**. Il PC di riferimento ha una RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM e Windows 11 con Docker Desktop e WSL 2. La VM standard dispone di 7,71 GiB. Un solo client, uno slot e 262.144 token utili complessivi.

[Installazione](README.md) · [Risultati](#risultati-a-confronto) · [Revisioni di Tandem](#tandem) · [Metodo](#metodo-di-misura) · [Streaming](#misura-in-streaming)

## Risultati a confronto

### Confronto diretto fra KV INT8 e NVFP4

**Il pack è identico nei due profili.** Il 22 dicembre 2026 abbiamo confrontato il profilo INT8 (`e5f1da9`) con la variante NVFP4 (`50b948d`). L'unico parametro di inferenza cambiato è `--kv`. Ogni formato usa il proprio volume. Anche nella colonna NVFP4 i pesi sono i Q2_K convertiti localmente, senza MTP. Il vecchio risultato di 21,30 tok/s riguarda un altro pack.

**Risultato.** Nei quattro cicli a caldo per formato, la mediana del decode sul quinto turno è salita da 51,5 a 80,3 tok/s (+55,9%). La durata mediana dei cinque turni è scesa da 20,95 s a 13,19 s (−37,0%). NVFP4 ha generato da 73,8 a 84,1 tok/s contro 48,1–53,8 con INT8. Dopo il ripristino il vantaggio di NVFP4 si riduce a +32,8% sul decode e −26,0% sulla durata. I dati sulla qualità restano misti. Il Compose di `50b948d` è ora quello di `main` e `motore/basalt`. Per INT8 usa `079e06c` nella cronologia di `main`.

#### Come leggere la prova

- Stesso PC, WSL standard, Basalt 0.10.0, un client e uno slot da 262.144 token utili. Alias `qwen4`, `--max-context 262152`, `--kv-pool full`, `--spec 0`, identici profili, schema degli strumenti e budget. Hash del pack e dei tre GGUF verificati. Non abbiamo svuotato le cache di sistema.
- Abbiamo alternato NVFP4 e INT8 in due serie. In ciascuna serie il primo ciclo parte da un container ricreato e pronto, poi ne seguono due a caldo. Ogni ciclo usa i [cinque turni sintetici](#turni-di-coding) con ragionamento high e temperatura zero. Dopo il tool simulato, le risposte entrano nella cronologia e possono cambiare il numero di token da leggere nei turni seguenti.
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

Per la cronologia completa, inclusi tentativi falliti e tabelle degli altri motori, usa `git show 55e2932:EXPERIMENTS.md` in un clone con cronologia completa. Per consultare una configurazione precedente usa `git show <commit>:compose.yaml` e `git show <commit>:README.md`. Non serve cambiare il servizio.

### Tandem

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `9d6d8ca`, `9aa7f48`, `d66f0c0` | Q2_K automatico, variante WSL e cache per frequenza | Chat a 3,6 e 3,8 tok/s. Solo controllo di allocazione per la variante WSL |
| `afbd3e2`, `40ba02c` | Q2_K automatico a 16k e verifica del piano | 2,8 tok/s alla prima chat e 32,7 a caldo. Nessuna generazione per il solo piano |
| `d37e0d1` | Q2_K con lettura lazy disattivata | Chat a 5,3 tok/s. Coding interrotto per pressione sulla memoria |
| `0018dd4`, `ad0c6f5` | Q2_K statico e sospensione | Prove brevi e controllo del risveglio, 16,84 s per la chat al risveglio |
| `9b85823`, `5604f43` | Q2_K statico a 262k, poi cache persistente | 27,26 tok/s sul registro pieno. Cinque turni in 58,223 s con ripristino |
| `2c30063`, `9961e15` | UD-Q4_K_XL + MTP, batch automatici | Memoria esaurita con WSL standard e anche a 10 GiB |
| `b39ae40`, `a7ebfbf`, `6dbfa95` | Stessi pesi, batch limitati, v0.7.3 a 262k | 17,40 tok/s con WSL standard, 16,64 a 10 GiB. La serie comprende anche chat, coding, 16k e 128k |
| `209c7e7` | v0.7.0 con MTP, slot 16k | W1 a 100,41 tok/s. W4 con secondo turno limitato dallo spazio |
| `1481236` | v0.7.0 con MTP, slot 8k | W1 a 111,72 tok/s. Esclusa una prima esecuzione interrotta |
| `e2e1a6d` | v0.7.0 con MTP, input W4 nominale da 16k, slot 20k | Sei risposte da 512 token e sei parole recuperate |

#### Tandem dopo la ricreazione

Cinque richieste in **55,048 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,124 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 13,14 | 19,38 | 2,582 | 8,068 | 8,924 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 40,69 | 24,41 | 1,139 | 6,306 | 14,209 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 47,40 | 24,53 | 7,995 | 10,835 | 14,728 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 28,23 | 22,23 | 1,674 | 3,917 | 4,783 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 59,34 | 25,15 | 6,713 | 8,669 | 12,404 | `length` |

#### Tandem prima del riavvio

Cinque richieste in **55,007 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,789 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 12,18 | 22,55 | 2,766 | 7,438 | 8,218 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 20,62 | 26,15 | 2,168 | 7,121 | 14,368 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 48,95 | 26,06 | 7,798 | 10,629 | 14,135 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 19,88 | 26,44 | 2,294 | 4,146 | 4,910 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 52,20 | 25,26 | 7,711 | 9,616 | 13,376 | `length` |

#### Tandem con ticket modificato

Cinque richieste in **39,242 s** con 663 token prodotti. Dal secondo al quinto turno il server ha letto 684 token nuovi su 1.045.468 in 34,283 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 13,52 | 24,21 | 2,571 | 4,103 | 4,959 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 227 | 44,05 | 26,19 | 1,043 | 3,017 | 9,675 | `stop` |
| Test | 261.175 | 261.126 | 49 | 176 | 39,11 | 26,49 | 1,369 | 4,057 | 7,978 | `stop` |
| Codici | 261.393 | 261.350 | 43 | 57 | 38,16 | 26,18 | 1,236 | 2,628 | 3,379 | `stop` |
| Riepilogo | 262.000 | 261.449 | 551 | 144 | 70,96 | 26,64 | 7,880 | 9,715 | 13,251 | `length` |

I 266 tok/s pubblicati da Tandem si riferiscono a W1 con Q4 e MTP. I risultati locali in tabella mantengono separati W1 a 8k e 16k e la prova a finestra piena. Per la replica con il client ufficiale consulta `git show 209c7e7:README.md` e `git show 1481236:README.md`.

## Metodo di misura

Segui il [README](README.md) fino alla verifica del servizio, mantenendo la sessione PowerShell con `$api`, `$base` e `$headers`. Per ogni prova verifica che `llm` sia pronto e senza altri client. Il primo frammento di ragionamento può precedere il primo testo visibile. Non eseguire le azioni generate.

Per una nuova prova di persistenza usa il volume del branch. Inizia da [Preparare la sessione](#preparare-la-sessione), poi [salva il prefisso](#preparare-il-prefisso) oppure [ripristina lo slot](#ripristinare-lo-slot). Invia i [cinque turni](#turni-di-coding) prima delle altre prove.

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

Verifica il conteggio restituito dal tokenizer prima della richiesta.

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

### Cache persistente e coding

#### Preparare la sessione

Usa `coding-agent.json` del ramo attivo. Sistema, tool e testo della richiesta sono gli stessi. Il client conserva tutto lo scambio solo in memoria, incluse le informazioni necessarie al template. Il primo messaggio utente contiene il registro e termina con il ticket su `first_even`. Per ripetere una sessione da zero esegui di nuovo questo blocco.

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

#### Preparare il prefisso

Solo al primo utilizzo di **Tandem**. Il prefisso comprende 260.768 token. Tratteniamo gli ultimi 32 token della richiesta per verificare la continuazione. Si usa il tokenizer del server e si inviano gli ID numerici a `/completion`. È un’operazione nativa di preparazione, separata dalla successiva chat OpenAI. Il parametro `n_predict=0` sulla build provata può comunque far risultare un token predetto. Non aggiungerlo alla conversazione. Controlla che il numero di token salvati sia esattamente quello del prefisso.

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

#### Ripristinare lo slot

Solo per **Tandem**, dopo un riavvio o una ricreazione. Prima prepara lo stesso messaggio e il conteggio con il blocco [Preparare la sessione](#preparare-la-sessione), senza inviarlo alla chat. Se hai appena salvato il file e vuoi riprodurre la prova di persistenza, ricrea il container e attendi HTTP 200 da `/health`.

```powershell
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
(Invoke-WebRequest "$api/health" -NoProxy -SkipHttpErrorCheck).StatusCode
```

Usa il nome annotato, per esempio quello della prova locale. Il file non è in Git. Sulla prima installazione è necessario produrlo con il blocco precedente. Non importare file di stato da altre persone.

```powershell
$name = 'NOME-DEL-FILE-SALVATO.bin'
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

#### Turni di coding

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

Per ciascun turno prepara il corpo e poi esegui il blocco [Misura in streaming](#misura-in-streaming) senza modificare il corpo.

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

# Qwen4 a 262.144 token con i pesi Q2_K di ggml-org

Prove del 21 e 22 dicembre 2026, Windows 11 e Docker Desktop su WSL 2, Ryzen 5 3600, 16 GB DDR4 e RTX 5070 Ti da 16 GB. Le prove precedenti su llama.cpp e Basalt NVFP4 provengono dallo stesso PC.

**Dopo il ripristino dello stesso prefisso, llama.cpp ha completato cinque turni in 26,763 s e Tandem in 58,223 s.** Sull’ultimo turno, a parità di lunghezza di ingresso e di uscita, llama.cpp ha generato 41,59 tok/s e Tandem 25,15 tok/s. Tandem ha impiegato meno tempo nella prima lettura del prefisso.

[Confronto](#pesi-identici-e-stato-su-disco) · [Metodo](#metodo-a-pesi-invariati) · [Turni](#risultati-per-turno) · [Basalt convertito](#basalt-da-q2_k-con-conversione-parziale) · [Tabella dei tre profili](#confronto-operativo-a-262k) · [I 266 tok/s pubblicati](#perché-il-readme-di-tandem-riporta-266-toks-con-16-gb)

### Pesi identici e stato su disco

Dopo la ricreazione del container, Tandem ha recuperato dal volume 260.768 token, ha elaborato 32 nuovi token e ha chiuso la sequenza originale in 58,223 s, ripristino esplicito incluso. Lo stesso ciclo già misurato su llama.cpp ha richiesto 26,763 s. Le due POST finali hanno entrambe 262.000 token di ingresso e 144 di uscita. Le cronologie generate sono diverse, quindi variano i token nuovi effettivi. I due programmi hanno usato lo stesso prefisso sintetico e ciascuno il proprio file di stato.

| Misura | llama.cpp Q2_K | Tandem Q2_K statico |
|---|---:|---:|
| Lettura iniziale di 260.768 token, tok/s del motore | 225,81 | 262,77 |
| Prima preparazione, tempo client | 1.154,955 s | 992,583 s |
| Salvataggio dello slot | 3,554 s | 3,837 s |
| Stato su disco | 3.758.483.300 byte | 3.758.483.300 byte |
| Cinque turni subito dopo il salvataggio | 22,958 s | 55,007 s |
| Prima preparazione, salvataggio e cinque turni | 1.181,467 s | 1.051,427 s |
| Avvio e controlli fino al servizio pronto per la ripresa | 19,927 s | 17,749 s |
| Ripristino esplicito dopo ricreazione | 3,025 s | 3,175 s |
| Primo token, incluso ripristino | 5,503 s | 5,757 s |
| Prima chiamata allo strumento, incluso ripristino | 6,823 s | 11,243 s |
| Sole richieste HTTP di ripresa | 23,738 s | 55,048 s |
| Ripresa completa a servizio pronto | 26,763 s | 58,223 s |
| Turni dal secondo al quinto | 19,344 s | 46,124 s |
| Token generati nel ciclo di ripresa | 566 | 824 |
| Generazione ultimo turno | 41,59 tok/s | 25,15 tok/s |
| Tempo totale ultimo turno | 7,037 s | 12,404 s |
| Ticket modificato con ripristino | 28,102 s | 43,965 s |

Su Tandem il terzo turno ha elaborato 372 token nuovi, mentre llama.cpp ne ha elaborati 49. Il turno di correzione di Tandem aveva raggiunto il suo limite. Le misure non isolano la causa della lettura aggiuntiva. Per il ripristino i contatori `n_saved`, `n_restored`, `cache_n` e `usage.prompt_tokens_details.cached_tokens` coincidono sul primo turno di entrambi i motori. Le POST anonime di salvataggio e ripristino hanno risposto con 401. Nella ripresa di Tandem sono rimasti 157 MiB liberi sulla GPU al controllo finale, senza errori di memoria nel container. Durante una parte della prima preparazione di Tandem sono stati eseguiti anche la build del convertitore CPU e i controlli preliminari del formato. Nessuna conversione integrale o altra inferenza in parallelo ai turni misurati.

Nella prova con ticket modificato Tandem ha riutilizzato gli stessi 260.768 token, ne ha elaborati 33 e ha richiesto 4,723 s di ripristino esplicito, inclusi nel totale. Tutti e tre i cicli hanno chiesto il file atteso e recuperato i tre codici e la riga di riepilogo esatti. Il secondo turno dei due cicli sul ticket originale ha raggiunto il limite di 320 token. L’ultimo turno di ogni sequenza è finito per lunghezza. Non abbiamo eseguito il codice né convalidato l’intera patch. Sul servizio già caricato, dopo aver liberato lo slot, la chat breve ha risposto con l’orario giusto. Input 87, output 399, lettura 85,75 tok/s, generazione 42,99 tok/s, primo frammento in 1,052 s, testo in 8,158 s e 10,296 s complessivi.

## Metodo a pesi invariati

La coppia di controllo è `motore/llama-cpp` (build b13559) e `motore/tandem` (Tandem v0.7.3). I due container leggono **gli stessi tre file** del volume `qwen4-models`, in sola lettura. Totale 27.864.673.920 byte. SHA-256 ricalcolati sul volume. Richieste JSON e manifest identici. La prova non introduce una testa separata, un draft o un altro modello. Il pack Basalt convertito è un terzo caso, distinto dalla coppia.

```powershell
git diff --exit-code motore/llama-cpp motore/tandem -- SHA256SUMS chat.json coding-agent.json
$image = docker compose config --images
docker run --rm --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

Entrambi usano Docker Desktop e WSL standard, un client e uno slot, Flash Attention, 262.144 token, KV K/V `q8_0`, microbatch 128, batch 512, sei thread, due checkpoint, `--cache-ram 0`, template Jinja e salvataggio esplicito dello slot. Le build e la distribuzione CPU/GPU differiscono. llama.cpp sceglie la ripartizione con `--fit on --fit-target 1024`. Tandem usa `--n-cpu-moe 17 --spec-type none`. Il piano conferma che la ripartizione manuale esclude la cache automatica degli esperti. Quindi il risultato vale per il profilo statico, non per ogni strategia di Tandem.

Usa il README del branch per preparare i volumi e avviare il server. Per il confronto segui [Preparare la sessione](CACHE.md#preparare-la-sessione), [Preparare il prefisso](CACHE.md#preparare-il-prefisso) e [Turni di coding](CACHE.md#turni-di-coding). Su Tandem valgono i blocchi di llama.cpp, ma con il volume privato `qwen4-tandem-kv-073` e un nome nuovo. Sul PC della prova il file è `ci-260768-tandem-073-v1.bin`. Non sovrascriverlo. Per la ripresa ricrea il container e segui [Ripristinare lo slot](CACHE.md#ripristinare-lo-slot) con il nome del file della build attiva. Ripeti sullo stesso server il ripristino con la variante della frase finale. Non scambiare le cache fra motori.

Il ticket originale inizia con 260.800 token. Quello modificato ne ha 260.801. Per controllare l’identità del prefisso conserva `$refIds=$conta.tokens[0..260767]` prima della modifica e confronta gli ID dopo. Le chat usano temperatura zero, ragionamento high, limiti totali di 192, 320, 224, 192 e 144 token e budget di pensiero di 96, 128, 96, 80 e 48 token. Le risposte entrano nella cronologia in memoria. L’ultimo turno compensa la diversa lunghezza delle risposte con riempimento sintetico. La sequenza simula un solo file e non esegue codice. I tempi HTTP includono lo streaming. Il primo token può essere ragionamento. Per le misure con slot aggiungiamo il tempo esterno di ripristino una sola volta. I controlli delle credenziali, la preparazione dei messaggi e i conteggi sono esclusi.

## Risultati per turno

Tempi del client in secondi. Lettura e generazione dai contatori interni. I tempi delle singole POST escludono il ripristino esplicito. Le richieste autenticate hanno restituito 200 e il controllo della stessa POST senza chiave 401.

### llama.cpp dopo la ricreazione

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

### Tandem dopo la ricreazione

Cinque richieste in **55,048 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,124 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 13,14 | 19,38 | 2,582 | 8,068 | 8,924 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 40,69 | 24,41 | 1,139 | 6,306 | 14,209 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 47,40 | 24,53 | 7,995 | 10,835 | 14,728 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 28,23 | 22,23 | 1,674 | 3,917 | 4,783 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 59,34 | 25,15 | 6,713 | 8,669 | 12,404 | `length` |

### Tandem prima del riavvio

Cinque richieste in **55,007 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,789 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 12,18 | 22,55 | 2,766 | 7,438 | 8,218 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 20,62 | 26,15 | 2,168 | 7,121 | 14,368 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 48,95 | 26,06 | 7,798 | 10,629 | 14,135 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 19,88 | 26,44 | 2,294 | 4,146 | 4,910 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 52,20 | 25,26 | 7,711 | 9,616 | 13,376 | `length` |

### Tandem con ticket modificato

Cinque richieste in **39,242 s** con 663 token prodotti. Dal secondo al quinto turno il server ha letto 684 token nuovi su 1.045.468 in 34,283 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 13,52 | 24,21 | 2,571 | 4,103 | 4,959 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 227 | 44,05 | 26,19 | 1,043 | 3,017 | 9,675 | `stop` |
| Test | 261.175 | 261.126 | 49 | 176 | 39,11 | 26,49 | 1,369 | 4,057 | 7,978 | `stop` |
| Codici | 261.393 | 261.350 | 43 | 57 | 38,16 | 26,18 | 1,236 | 2,628 | 3,379 | `stop` |
| Riepilogo | 262.000 | 261.449 | 551 | 144 | 70,96 | 26,64 | 7,880 | 9,715 | 13,251 | `length` |

Per gli altri due cicli di llama.cpp vedi [i turni subito dopo il salvataggio](CACHE.md#llamacpp-subito-dopo-il-salvataggio) e [l’ultima frase modificata](CACHE.md#llamacpp-con-ultima-frase-modificata).

## Basalt da Q2_K con conversione parziale

Il commit `0b98ff2` verifica il rifiuto del formato GGUF da parte del binario 0.10.0. Il controllo preliminare `doctor` passa, ma il lettore del motore restituisce `bad magic`. La prova funzionante usa `motore/basalt`, commit del progetto Basalt `a4cfc94f798402d9895a55a68fdd3fafcc6ec429`. Per ripeterla, su quel branch segui `CONVERSIONE.md`, il README e i passaggi Basalt di [CACHE.md](CACHE.md#preparare-il-prefisso-su-basalt).

I GGUF di partenza sono identici a quelli degli altri due motori. Il [convertitore ufficiale](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/model_sections.py#L226-L251) richiede `--compat-bf16` per Qwen4. Il pack da 29.028.537.341 byte è più grande del 4,18% rispetto ai 27.864.673.920 byte di partenza. Controllati 1.022 tensori su 1.022, zero differenze rispetto alla conversione attesa, nessun confronto saltato. Dei 202 tensori trasformati, 80 cambiano tipo senza perdita e 122 hanno valori arrotondati. Fra questi ultimi ci sono 121 proiezioni Q8_0 verso BF16 e un tensore BF16 verso F16. Nessun tensore degli esperti risulta fra quelli arrotondati. La cache KV è `int8` di Basalt. I pesi ausiliari sono assenti. Il server ha indicato zero proposte di draft nel ciclo principale.

| Prova Basalt convertito | Misura |
|---|---:|
| Conversione una tantum, esclusa verifica | 107,443 s |
| Verifica del pack | 80 s |
| Prima preparazione da 260.769 token | 109,845 s |
| Lettura del motore durante la preparazione | 2.394,2 tok/s |
| Primo campione a dimensione finale dopo la POST | 5,075 s |
| Dimensione su disco della cache | 3.156.004.864 byte |
| Avvio e controlli fino al servizio pronto per la ripresa | 32,977 s |
| Ripristino del motore, già incluso nella prima POST | 1,114 s |
| Primo token dal servizio pronto | 2,563 s |
| Prima chiamata allo strumento | 5,845 s |
| Cinque turni dopo ricreazione, ticket originale | 26,850 s |
| Turni dal secondo al quinto | 20,124 s |
| Avvio e ripresa del ticket originale | 59,827 s |
| Ticket modificato a processo caldo | 19,080 s |
| Ritorno al ticket originale a processo caldo | 19,085 s |
| Ticket modificato dopo ricreazione | 29,201 s |

La preparazione è un’operazione separata dal costo della conversione. Come nella prova NVFP4, il prefisso inviato contiene un token aggiuntivo per recuperare gli stessi 260.768 token dopo il riavvio. La risposta di preparazione contiene un solo token. La soglia di scrittura viene alzata oltre il contesto prima della chat. Per il ciclo di ripresa il servizio ha letto 3.153.895.424 byte dal volume, con un ripristino e zero nuove scritture. Il primo turno ha elaborato 32 token nuovi. Il contatore di ripristino è rimasto fermo nei cicli a caldo. L’ultimo turno del ticket originale ha avuto un tasso di successo nella cache degli esperti del 98,7%, separato dal riuso del prefisso. Il container ha raggiunto 1 GiB di swap, senza terminazioni per esaurimento di memoria.

Il primo tentativo del ticket modificato dopo il riavvio è stato interrotto al controllo senza chiave del turno 5. I quattro turni precedenti hanno impiegato 8,009 s, 9,789 s, 2,959 s e 1,233 s. Servizio ancora operativo, nessun quinto invio autenticato. Per la tabella abbiamo ripetuto l’intera sequenza sul nuovo container. Il nuovo processo ha ripristinato 260.768 token in 1,129 s e letto 33 token nuovi. Tutte le sequenze completate hanno restituito il percorso atteso dello strumento e recuperato i tre codici. Il controllo esatto della prima riga del riepilogo è riuscito tre volte su quattro e fallito con ticket modificato a processo caldo. Il secondo turno ha raggiunto il limite in tre sequenze. Il controllo testuale del terzo turno del ciclo principale ha trovato i due casi richiesti ma non la sintassi attesa del generatore. La qualità del codice non è stata verificata con esecuzione. La chat breve successiva ha risposto con l’orario corretto, 87 token nuovi e 185 di uscita, lettura 76,7 tok/s e generazione 61,7 tok/s. Primo token in 1,179 s, primo testo in 3,108 s, totale 4,176 s.

#Per le letture del volume e del disco fisico su chat brevi consulta il [controllo I/O di Basalt](IO.md#basalt-q2_k-a-262k).

## Confronto operativo a 262k

| Misura | llama.cpp Q2_K | Tandem Q2_K statico | Basalt da Q2_K convertito |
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

Il profilo Basalt viene confrontato per utilità sul PC, con le differenze descritte sopra. La sua preparazione è molto più breve e il ciclo a caldo è risultato il più veloce. Il divario dopo riavvio rispetto a llama.cpp è di 87 ms in una singola osservazione, insufficiente per stabilire una superiorità. Sono cambiate anche le lunghezze delle risposte. Sull’ultimo turno a parità di token prodotti, i token nuovi di ingresso sono rispettivamente 649, 391 e 431. Il profilo di Basalt usa la stessa richiesta iniziale di 260.800 token e ripristina gli stessi 260.768 token. Il risultato storico di Basalt NVFP4 da 58,240 s, nel [confronto precedente](CACHE.md), riguarda pesi differenti, KV NVFP4 e un altro regime di speculazione. Non si può attribuire l’intero miglioramento alla quantizzazione.

### Basalt convertito dopo la ricreazione

Cinque richieste in **26,850 s** con 783 token prodotti. Dal secondo al quinto turno il server ha letto 565 token nuovi su 1.045.795 in 20,124 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 123 | 15,50 | 29,10 | 2,563 | 5,845 | 6,726 | `tool_calls` |
| Correzione | 260.963 | 260.922 | 41 | 320 | 22,00 | 43,00 | 1,955 | 4,345 | 9,635 | `length` |
| Test | 261.332 | 261.282 | 50 | 126 | 54,40 | 62,70 | 0,962 | 1,466 | 3,166 | `stop` |
| Codici | 261.500 | 261.457 | 43 | 70 | 51,20 | 57,50 | 0,875 | 1,626 | 2,093 | `stop` |
| Riepilogo | 262.000 | 261.569 | 431 | 144 | 204,10 | 49,90 | 2,157 | 3,071 | 5,230 | `length` |

### Basalt convertito a caldo con ticket modificato

Cinque richieste in **19,080 s** con 787 token prodotti. Dal secondo al quinto turno il server ha letto 560 token nuovi su 1.045.770 in 15,958 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 123 | 42,70 | 58,70 | 0,808 | 2,652 | 3,122 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 286 | 74,30 | 59,10 | 0,580 | 1,433 | 5,621 | `stop` |
| Test | 261.298 | 261.249 | 49 | 168 | 59,80 | 64,20 | 0,859 | 1,929 | 3,671 | `stop` |
| Codici | 261.508 | 261.465 | 43 | 66 | 65,90 | 63,20 | 0,677 | 1,332 | 1,723 | `stop` |
| Riepilogo | 262.000 | 261.573 | 427 | 144 | 220,20 | 52,50 | 1,989 | 3,361 | 4,943 | `length` |

### Basalt convertito a caldo con ticket originale

Cinque richieste in **19,085 s** con 835 token prodotti. Dal secondo al quinto turno il server ha letto 513 token nuovi su 1.045.845 in 16,289 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 123 | 44,60 | 63,70 | 0,754 | 2,318 | 2,796 | `tool_calls` |
| Correzione | 260.963 | 260.922 | 41 | 320 | 60,60 | 63,60 | 0,703 | 2,004 | 5,918 | `length` |
| Test | 261.332 | 261.282 | 50 | 176 | 66,20 | 71,90 | 0,796 | 1,499 | 3,435 | `stop` |
| Codici | 261.550 | 261.507 | 43 | 72 | 50,50 | 54,10 | 0,881 | 1,781 | 2,212 | `stop` |
| Riepilogo | 262.000 | 261.621 | 379 | 144 | 188,20 | 57,20 | 2,046 | 3,268 | 4,724 | `length` |

### Basalt convertito dopo ricreazione con ticket modificato

Cinque richieste in **29,201 s** con 726 token prodotti. Dal secondo al quinto turno il server ha letto 619 token nuovi su 1.045.610 in 23,914 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 13,80 | 24,70 | 2,894 | 4,240 | 5,287 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 320 | 21,60 | 38,70 | 1,938 | 6,398 | 10,317 | `length` |
| Test | 261.268 | 261.219 | 49 | 132 | 62,20 | 65,00 | 0,824 | 1,430 | 3,055 | `stop` |
| Codici | 261.442 | 261.400 | 42 | 71 | 36,90 | 36,70 | 1,171 | 2,705 | 3,108 | `stop` |
| Riepilogo | 262.000 | 261.513 | 487 | 144 | 209,80 | 58,00 | 2,359 | 3,302 | 7,434 | `length` |

## Perché il README di Tandem riporta 266 tok/s con 16 GB

La [replica locale con Tandem v0.7.0 e i carichi ufficiali](TANDEM.md) ha raggiunto 111,72 tok/s a 8k e 100,41 tok/s a 16k su W1. I risultati storici qui sotto usano la v0.7.3 con slot da 262.144.

La [riga della versione 0.7.0](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/README.md#qwen4-35b-a3b-by-card-and-ram) si riferisce davvero a una RTX 5070 Ti da 16 GB e **16 GB di RAM di sistema**. La riga da 64 GB riporta 274 tok/s. La sola quantità di RAM installata non spiega il divario con il nostro PC. I 266 sono token generati al secondo con Qwen4 UD-Q4_K_XL, testa MTP aggiornata, un utente e scelta greedy. Gli 11,6 s nell’ultima colonna misurano il primo token con un prompt da 16k. La tabella non pubblica 266 tok/s dopo un prompt di 262.000 token.

Gli autori separano nei [risultati dettagliati](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/docs/results.md) le domande brevi e le prove a contesto lungo. Con un utente, [W1](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w1_gsm8k.py#L46-L52) divide la somma dei token prodotti dopo il primo per la somma dei tempi tra primo e ultimo token. [W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py#L60-L80) misura separatamente le latenze su input lunghi. La riga riassuntiva non documenta tutti i parametri necessari a replicare esattamente il dato, tra cui la lunghezza esatta dei prompt usati per quei 266 tok/s.

Il confronto locale pertinente è il commit `6dbfa95` con UD-Q4_K_XL e testa separata. Il ramo Q2_K statico non usa MTP.

| Carico locale con Tandem 0.7.3 Q4 e MTP | Primo token | Generazione |
|---|---:|---:|
| Chat da 87 token | 5,56 s | 26,17 tok/s |
| Registro da 16.316 token | 16,67 s | 21,64 tok/s |
| Registro da 262.000 token | 259,25 s | 17,40 tok/s |

La prova locale teneva sempre uno slot da 262.144, anche per la chat. Il container aveva un limite di 6,5 GiB di RAM e 1 GiB di swap nella VM da 7,71 GiB. La macchina degli autori usava un i5-12400F, qui un Ryzen 5 3600. Secondo la [guida di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/docs/tuning.md) la cache KV sottrae VRAM a quella degli esperti. La disponibilità degli esperti, il numero di proposte MTP accettate, le letture da SSD e il carico sono quindi fattori da misurare. A finestra piena la nostra testa ha accettato 80 proposte su 124. Con WSL temporaneamente a 10 GiB la stessa prova è scesa a 16,64 tok/s. Il divario in generazione rimane anche sulla chat breve. Non abbiamo isolato una causa unica né riprodotto il dato pubblicato.

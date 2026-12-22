# Cache persistente e coding a 262.144 token

**Questa serie confronta llama.cpp Q2_K con Basalt NVFP4.** A finestra piena e con il prefisso già su disco, i cinque turni hanno richiesto 26,763 s e 58,240 s rispettivamente. Il [confronto dai medesimi GGUF Q2_K](Q2_K.md) riporta i risultati di Tandem e di Basalt con la conversione ufficiale. Quest’ultimo ha richiesto 26,850 s. Le istruzioni per la sequenza di richieste sono comuni.

Prova locale con Qwen4-35B-A3B su RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM, Windows 11 e Docker Desktop su WSL 2 standard (7,71 GiB visibili). Un servizio per volta, un solo slot e accesso autenticato da localhost. Nessun nuovo download.

[Confronto con persistenza](#confronto-con-entrambi-i-motori-su-disco) · [Misure per turno](#misure-per-turno) · [Preparare Basalt](#preparare-il-prefisso-su-basalt) · [Ripristinare Basalt](#ripristinare-su-basalt) · [Preparare llama.cpp](#preparare-il-prefisso) · [Ripristinare llama.cpp](#ripristinare-lo-slot) · [Sessione di coding](#preparare-la-sessione)

## Confronto con entrambi i motori su disco

Revisioni `deb1be9` di Basalt e `8ab650b` di llama.cpp. Per scegliere la configurazione corretta vedi [l'indice](ESPERIMENTI.md). Per le misure dei dispositivi vedi [IO.md](IO.md). La prova Basalt aggiunge la persistenza alla versione 0.10.0 con NVFP4. Per llama.cpp usiamo la prova precedente della build b13559 con Q2_K, sullo stesso PC. Le configurazioni dei motori e i pesi hanno precisioni diverse. Le cifre descrivono le due soluzioni complete.

| Misura | llama.cpp Q2_K | Basalt NVFP4 |
|---|---:|---:|
| Prima preparazione, escluso salvataggio | 1.154,955 s | 121,676 s |
| Salvataggio | 3,554 s | circa 4 s |
| Spazio su disco, dimensione dei file | 3,50 GiB | 1,77 GiB |
| Input del primo turno | 260.800 | 260.800 |
| Recuperati da disco | 260.768 | 260.768 |
| Nuovi da elaborare | 32 | 32 |
| Solo ripristino | 3,025 s | 0,694 s |
| Primo token dal servizio pronto, incluso ripristino | 5,503 s | 4,689 s |
| Primo frammento di chiamata allo strumento, incluso ripristino | 6,823 s | 9,021 s |
| Primo turno intero, incluso ripristino | 7,419 s | 11,285 s |
| Turni dal secondo al quinto | 19,344 s | 46,955 s |
| **Ripresa completa, cinque turni** | **26,763 s** | **58,240 s** |
| Avvio e controlli fino al servizio pronto | 19,927 s | 35,209 s |
| Avvio e ripresa completa | 46,690 s | 93,449 s |
| Cinque turni con prefisso attivo in memoria | 22,958 s | 46,496 s |
| Ticket modificato, cinque turni con ripristino | 28,102 s | 65,079 s |
| Ultimo turno, 262.000 token di ingresso e 144 di uscita | 41,59 tok/s | 21,30 tok/s |

**Come leggere i tempi.** Il tempo di ripresa include lo stato e le cinque richieste autenticate in streaming fino a `[DONE]`. Per llama.cpp sommiamo 3,025 s esterni alle POST e 23,738 s di richieste. Basalt ha eseguito il ripristino nella prima POST. Il suo contatore interno di 0,6942 s è già incluso nel tempo misurato dal client. Il primo token può essere ragionamento. Il primo frammento di tool arriva più tardi. Il conteggio preliminare, le verifiche di autenticazione, la costruzione dei messaggi e i tempi tra chiamate sono esclusi. La ricreazione riparte con un processo nuovo e non svuota la cache del filesystem di Windows o Linux.

**Che cosa cambia per un agente.** Basalt è passato da 180,445 s con la sola memoria a 58,240 s con il recupero dal disco. Quasi tutto il risparmio è nel primo turno. I turni successivi hanno richiesto 47,267 s nella prova storica e 46,955 s nella nuova. llama.cpp è stato 2,18 volte più rapido sul ciclo di ripresa. Ha generato 566 token complessivi, contro i 694 di Basalt. Il quinto turno ha la stessa lunghezza d’ingresso e d’uscita su entrambi, con un numero diverso di token nuovi a causa della cronologia. È durato 7,037 s su llama.cpp e 9,633 s su Basalt.

**Quanto conviene preparare la cache.** Per un contesto che cambia spesso, i circa 2 min 6 s di Basalt per preparare e salvare il prefisso sono un vantaggio sui 19 min 19 s di llama.cpp. Il divario iniziale è di circa 1.033 s. Con il medesimo prefisso e le durate osservate, llama.cpp lo recupererebbe dopo circa 33 riprese da cinque turni a servizio pronto. È una proiezione che esclude l’avvio dei servizi e non si applica al caso in cui lo slot resti caldo.

### Prova del ripristino

- La prima preparazione Basalt di 260.768 token, con un token di uscita raw, ha richiesto 140,664 s. Il primo campione a dimensione finale è arrivato 4,064 s dopo la POST. A processo nuovo il server ha recuperato 260.767 token e ne ha elaborati 33 in più. Il ciclo è durato 64,652 s. Il volume di controllo è `qwen4-basalt-kv-0100`.
- Per compensare il token in meno osservato, abbiamo inviato al completamento raw del secondo volume **260.769** token dello stesso messaggio. I primi 260.768 ID sono identici a quelli del controllo. Il primo campione a dimensione finale è arrivato dopo 4,012 s dalla risposta. Il volume `qwen4-basalt-kv-0100-p260768` contiene 67 file da 1.904.267.264 byte complessivi, in una cartella 0700. Una scrittura diretta e nessuna lettura durante la preparazione. Le due fasi cambiano solo la soglia per nuovi salvataggi.
- Dopo la ricreazione, la prima chat ha restituito `usage.prompt_tokens=260800`, `timings.cache_n=usage.prompt_tokens_details.cached_tokens=260768` e `timings.prompt_n=32`. Le metriche hanno registrato un ripristino, 1.902.157.824 byte letti dal volume, 260.768 token recuperati e zero scritture. I turni successivi non hanno aumentato il numero di ripristini.
- Senza riavvio, abbiamo cambiato l’ultima frase del ticket. Il servizio ha riutilizzato 260.768 token su 260.801 in memoria. I cinque turni sono durati 52,373 s. Tornando al ticket originale sullo stesso processo abbiamo misurato 46,496 s. Il corrispondente riferimento di llama.cpp è il ciclo subito dopo il salvataggio. Il prefisso è già attivo in entrambi i casi, ma la storia dei processi è diversa.
- Dopo una nuova ricreazione abbiamo confermato il ripristino anche per il ticket cambiato. Lettura interna di 0,7134 s per 260.768 token, altri 33 token elaborati e 65,079 s totali. llama.cpp ha ripristinato esplicitamente lo slot sul servizio già avviato. I tempi di avvio sono esclusi in entrambi i casi.

### Qualità, limiti e risorse

Tutti i cinque cicli aggiuntivi su Basalt hanno completato la chiamata simulata a `read_file`, recuperato esattamente i tre codici lontani e raggiunto 262.000 token di ingresso più 144 di uscita al turno finale. La prima riga del riepilogo è risultata esatta in quattro casi su cinque. Il ticket modificato sul processo già caldo ha mancato il formato. La risposta di correzione del ciclo principale ha raggiunto il limite di 320 token. Il controllo testuale non ha confermato la correzione dello zero in quel ciclo e in quello a caldo sul ticket originale. I controlli sugli assert del terzo turno hanno riconosciuto entrambi gli esiti e la sintassi del generatore nel ciclo principale. Non abbiamo eseguito il codice o strumenti. La correttezza complessiva della modifica rimane da verificare. I tempi riguardano turni brevi, con ragionamento `high`, temperatura zero e budget diversi dai massimi dei profili operativi.

Windows e WSL sono rimasti alle impostazioni standard. Sul ciclo principale il container ha usato circa 1 GiB di swap e Windows aveva 368 MiB di memoria ancora impegnabile al campionamento finale. Nessuna terminazione per esaurimento della memoria nei cicli completati. La risposta HTTP di salute durante un primo tentativo di riavvio è arrivata prima del caricamento. La richiesta a `/props` ha superato i 10 s e non abbiamo inviato chat in quel tentativo. Per la ripresa misurata abbiamo ricreato il servizio aspettando anche `loaded=true`. La stessa POST di ogni turno senza chiave ha restituito 401, quella autenticata 200. Abbiamo verificato revisione dell’immagine, firma Minisign del manifest di release, digest e SHA-256 del pack nel volume prima del caricamento.

## Confronto storico con Basalt senza persistenza

Questa sezione riguarda solo il profilo `253cf48`. La precedente stima di 8 sessioni usava un server Basalt che ripartiva da zero. Per la configurazione con persistenza vale la [nuova misura](#confronto-con-entrambi-i-motori-su-disco).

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

**Decisione pratica.** Basalt parte prima su un contesto completamente nuovo. Per riaprire lo stesso progetto con un prefisso stabile e già preparato conviene il profilo llama.cpp con ripristino esplicito. Entrambi i server conservano il contesto durante la sessione attiva. Le differenze di tempo dipendono anche dai pesi e dalla lunghezza delle risposte. Nei due cicli dopo ricreazione llama.cpp ha prodotto 566 token e Basalt 832. Il confronto riguarda queste due configurazioni. In questa prima serie la persistenza su disco era attiva esclusivamente su llama.cpp.

**Quando si recupera il tempo iniziale?** Se il servizio viene ricreato fra una sessione e l’altra e il prefisso resta identico, la stima a modello pronto è di **8 sessioni** da cinque turni per recuperare il costo iniziale. Il calcolo usa 1.181,467 s per la prima e 26,763 s per ciascuna ripresa su llama.cpp, contro 180,445 s per sessione su Basalt. È una proiezione sui tempi misurati. Con un servizio sempre attivo entrambi riusano lo slot e il calcolo cambia.

### Che cosa ha funzionato

- Sul ramo `motore/llama-cpp` il file di stato contiene i 260.768 token del prefisso sintetico preparato **prima** di generare la conversazione. Il file misura 3.758.483.300 byte (3,50 GiB). Preparazione a 225,81 tok/s in 1.154,955 s e salvataggio in 3,554 s. Il server ha contato un token predetto con `n_predict=0`, ma ha salvato solo i token in ingresso. Anche il controllo preliminare da 992 token ha confermato il conteggio.
- Con `--cache-ram 0`, dopo ricreazione, il server ha letto dal volume gli stessi byte. La prima richiesta ha confermato `n_saved = n_restored = timings.cache_n = usage.prompt_tokens_details.cached_tokens = 260768` e `timings.prompt_n = 32`. L’origine del riuso è verificabile perché nessun altro prompt è stato elaborato dalla nuova istanza prima di quel turno.
- Cambiando solo l’ultima frase del ticket, i primi 260.768 ID sono rimasti identici. Il ripristino sul servizio già avviato ha richiesto 3,907 s. Il primo turno ha elaborato 33 token nuovi su 260.801. Il ciclo è durato 28,102 s incluso il ripristino. Modificare un file o un’istruzione dentro il prefisso può invalidarne una parte o costringere il motore ibrido a rileggerlo. Mantieni le parti variabili alla fine. Il file non è un salvataggio della cronologia del client.
- Tutti i cicli della serie storica hanno chiesto il file corretto, proposto una correzione che conserva lo zero, incluso istruzioni `assert` sui casi limite e recuperato i tre codici lontani. Verifica testuale, senza esecuzione di azioni o codice. Al terzo turno Basalt dopo ricreazione ha usato un iteratore invece di un’espressione generatrice. La prima riga del riepilogo finale ha superato il controllo esatto `0 -2 -1` nei due cicli llama.cpp con ticket originale. Lo ha fallito con ticket modificato e nei due cicli Basalt. Il controllo esatto non distingue da solo un problema di formato da un errore nei risultati.
- Il quinto turno di ciascuna sequenza ha usato 262.000 token di ingresso e 144 di uscita, terminando per lunghezza. Anche il secondo turno di Basalt dopo ricreazione e quello di llama.cpp con frase modificata hanno raggiunto il limite. Con Basalt il contatore di ragionamento può superare il budget richiesto, come nella prova a richiesta singola. Non è una validazione del lavoro autonomo su un intero progetto.

### Limiti e sicurezza

La prima richiesta su Basalt ha restituito un flusso incompleto, 260.800 token registrati e zero generati. Il modello risultava scarico, senza `oom_kill` del container. La causa precisa rimane indeterminata. Il successivo invio ha caricato il modello e completato il ciclo. Per il confronto principale abbiamo ricreato il container e atteso che fosse pronto. Basalt ha raggiunto 1 GiB di swap e Windows ha avuto solo 556 MiB di memoria ancora impegnabile al termine del ciclo. A fine ripresa llama.cpp il valore era 1.096 MiB e il container usava circa 7,4 MiB di swap. Le misure sono singole osservazioni sul PC, non garanzie di stabilità.

La cache dello slot attivo e il file persistente hanno scopi diversi. `--cache-prompt` rende esplicito il riuso, già abilitato di default. `--ctx-checkpoints 2` conserva due checkpoint sul motore ibrido. `--cache-ram 0` evita la cache aggiuntiva in RAM. Nessun salvataggio automatico delle chat. L’[API nativa di llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md#L1206-L1254) consente di salvare e caricare lo slot su richiesta. Il [recupero di un checkpoint](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/server-context.cpp#L4186-L4233) può anche fallire e far ripartire il calcolo. Controlla i token effettivi. Le operazioni di salvataggio e ripristino senza chiave hanno restituito 401, il monitoraggio GET degli slot è disabilitato (501). La directory è 0700, il file della prova è stato ristretto a 0600. Nessuna cifratura del contenuto.

## Misure per turno

Tutti i tempi sono in secondi. Il primo token include il ragionamento. La colonna Testo o tool misura il primo contenuto visibile oppure l’inizio della chiamata a `read_file`. Le velocità sono quelle del server. Il client cronometra ciascuna POST autenticata fino a `[DONE]`. Le letture riguardano solo i token nuovi. Il quinto turno contiene parole di riempimento aggiunte in coda per compensare le diverse lunghezze delle conversazioni e raggiungere esattamente 262.000 token di input.

### Basalt con ripristino da disco, ticket originale

Cinque richieste in **58,240 s** con 694 token prodotti. Dal secondo al quinto turno il server ha letto 654 token nuovi su 1.045.612 in 46,955 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 52 | 8,40 | 7,30 | 4,689 | 9,021 | 11,285 | `tool_calls` |
| Correzione | 260.892 | 260.851 | 41 | 320 | 11,20 | 14,70 | 3,919 | 14,085 | 24,516 | `length` |
| Test | 261.261 | 261.211 | 50 | 156 | 25,50 | 21,40 | 2,132 | 6,174 | 9,474 | `stop` |
| Codici | 261.459 | 261.416 | 43 | 22 | 27,80 | 12,60 | 1,877 | 1,877 | 3,332 | `stop` |
| Riepilogo | 262.000 | 261.480 | 520 | 144 | 152,50 | 21,30 | 3,741 | 5,822 | 9,633 | `length` |

### Basalt con ripristino da disco, ticket modificato

Cinque richieste in **65,079 s** con 773 token prodotti. Dal secondo al quinto turno il server ha letto 574 token nuovi su 1.045.731 in 48,410 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 102 | 8,50 | 8,90 | 5,253 | 14,809 | 16,669 | `tool_calls` |
| Correzione | 260.943 | 260.902 | 41 | 296 | 9,70 | 16,40 | 4,537 | 10,465 | 22,508 | `stop` |
| Test | 261.287 | 261.238 | 49 | 172 | 24,30 | 19,80 | 2,169 | 6,244 | 10,902 | `stop` |
| Codici | 261.501 | 261.458 | 43 | 59 | 28,60 | 16,00 | 1,641 | 4,110 | 5,220 | `stop` |
| Riepilogo | 262.000 | 261.559 | 441 | 144 | 140,80 | 19,90 | 3,395 | 5,655 | 9,780 | `length` |

### Basalt in memoria, ticket modificato

Cinque richieste in **52,373 s** con 827 token prodotti. Dal secondo al quinto turno il server ha letto 520 token nuovi su 1.045.859 in 44,609 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 123 | 27,10 | 16,90 | 1,348 | 6,785 | 7,764 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 27,70 | 18,70 | 1,580 | 6,975 | 18,800 | `length` |
| Test | 261.333 | 261.283 | 50 | 187 | 26,00 | 23,00 | 2,116 | 6,647 | 10,269 | `stop` |
| Codici | 261.562 | 261.519 | 43 | 53 | 23,30 | 14,50 | 1,984 | 4,520 | 5,530 | `stop` |
| Riepilogo | 262.000 | 261.614 | 386 | 144 | 126,60 | 19,00 | 3,384 | 5,793 | 10,010 | `length` |

### Basalt in memoria, ritorno al ticket originale

Cinque richieste in **46,496 s** con 723 token prodotti. Dal secondo al quinto turno il server ha letto 625 token nuovi su 1.045.595 in 42,420 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 52 | 26,20 | 18,40 | 1,399 | 3,080 | 4,076 | `tool_calls` |
| Correzione | 260.892 | 260.851 | 41 | 317 | 30,30 | 19,00 | 1,707 | 8,047 | 18,269 | `stop` |
| Test | 261.257 | 261.208 | 49 | 147 | 30,20 | 22,70 | 2,231 | 5,197 | 8,319 | `stop` |
| Codici | 261.446 | 261.403 | 43 | 63 | 27,90 | 19,70 | 1,686 | 3,730 | 4,781 | `stop` |
| Riepilogo | 262.000 | 261.508 | 492 | 144 | 155,20 | 16,80 | 3,408 | 6,174 | 11,051 | `length` |

### Basalt con ripristino del primo volume di controllo

Cinque richieste in **64,652 s** con 764 token prodotti. Dal secondo al quinto turno il server ha letto 584 token nuovi su 1.045.772 in 49,489 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.767 | 33 | 97 | 7,50 | 9,60 | 5,243 | 13,325 | 15,163 | `tool_calls` |
| Correzione | 260.937 | 260.896 | 41 | 320 | 11,30 | 16,50 | 3,825 | 10,987 | 23,230 | `length` |
| Test | 261.306 | 261.256 | 50 | 181 | 25,30 | 19,30 | 2,222 | 6,299 | 11,597 | `stop` |
| Codici | 261.529 | 261.486 | 43 | 22 | 22,50 | 11,90 | 2,398 | 2,398 | 3,783 | `stop` |
| Riepilogo | 262.000 | 261.550 | 450 | 144 | 141,10 | 17,10 | 3,526 | 6,184 | 10,879 | `length` |

### llama.cpp dopo la ricreazione

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

### Basalt storico senza persistenza dopo la ricreazione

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

### Basalt storico con ricaricamento nella prima richiesta

Cinque richieste in **220,196 s** con 740 token prodotti. Dal secondo al quinto turno il server ha letto 608 token nuovi su 1.045.730 in 48,915 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 0 | 260.800 | 90 | 2.049,90 | 7,10 | 158,625 | 168,353 | 171,281 | `tool_calls` |
| Correzione | 260.930 | 260.889 | 41 | 318 | 8,20 | 15,60 | 5,347 | 15,388 | 24,702 | `stop` |
| Test | 261.296 | 261.247 | 49 | 166 | 22,60 | 22,70 | 2,574 | 6,236 | 9,824 | `stop` |
| Codici | 261.504 | 261.461 | 43 | 22 | 22,40 | 12,70 | 2,496 | 2,496 | 3,689 | `stop` |
| Riepilogo | 262.000 | 261.525 | 475 | 144 | 136,10 | 18,40 | 3,828 | 6,144 | 10,700 | `length` |

## Riprodurre il confronto

Usa PowerShell 7.4 o successivo nella directory del repository. Sul ramo `motore/llama-cpp` il [README](README.md) indica come creare il volume di stato. Per Basalt NVFP4 con persistenza usa il commit `deb1be9`. Per Q2_K convertito usa `main` o `motore/basalt` e segui il relativo README. Il volume di stato è `qwen4-basalt-kv-q2k-a4cfc94f` e la variabile dedicata è `BASALT_Q2K_KV_VOLUME`. Il confronto storico usa `253cf48`. I collegamenti al README si riferiscono al ramo attivo. Esegui `docker compose down` prima di passare all’altro ramo con la cartella di lavoro pulita, poi avvia il servizio come descritto nel suo README. Nessuna modifica di WSL. Non cancellare i volumi.

Il ripristino da disco richiede la stessa build, gli stessi pesi, lo stesso template e la stessa configurazione usati al salvataggio. Il volume llama.cpp è `qwen4-llamacpp-kv-b13559`. Basalt ha un volume distinto. Contiene token ricostruibili. Usa esclusivamente il materiale sintetico sotto. Avvia la prova su un servizio dedicato senza altri client. Evita richieste concorrenti tra preparazione e salvataggio.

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

Per Basalt con persistenza segui la procedura di [preparazione](#preparare-il-prefisso-su-basalt) solo se manca lo stato. Se hai già avviato il servizio per il [ripristino](#ripristinare-su-basalt), vai ai [turni di coding](#turni-di-coding). Per il Basalt storico senza persistenza passa direttamente ai cinque turni. Per llama.cpp scegli tra la [preparazione del prefisso](#preparare-il-prefisso) e il [ripristino dello slot](#ripristinare-lo-slot).

### Preparare il prefisso su Basalt

Nella revisione `deb1be9` verifica i pesi e segui la sezione “Volume privato per la cache” del [README](README.md). Sulla macchina di prova il volume predefinito è già pronto. Per riusarlo passa al [ripristino](#ripristinare-su-basalt). Per ripetere da zero scegli prima un nome nuovo, per esempio con `$env:BASALT_KV_VOLUME = 'qwen4-basalt-kv-replica-01'`, poi crea il volume vuoto con i comandi del README. Mantieni quel valore per l’intero test.

L’[archivio di Basalt](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/running.md#conversations-on-disk---conversation-cache-disk-mib) può scrivere una conversazione anche quando si chiude il processo. Dedica il servizio al test e non aprire altri client. La soglia temporanea abilita la scrittura degli stati lunghi. La cartella è privata e i token possono rivelare il testo. Non inviare dati reali, risposte dell’agente o credenziali durante questa fase. La cache ha un tetto di 8 GiB. La coda può occupare fino a 3 GiB. I contatori di questa prova indicano scrittura diretta dal motore.

```powershell
$env:BASALT_KV_WRITE_FROM = '260760'
docker compose config --quiet
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
```

Attendi `status=ok` e `loaded=true`. Esegui [Preparare la sessione](#preparare-la-sessione) usando il ticket originale, fino alla conferma dei 260.800 token. Il controllo seguente ricostruisce il prefisso per la [richiesta di completamento senza template](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/handler_raw.py#L100-L145). Il server accetta una stringa e la ritokenizza. Prima di procedere controlla la sequenza di ID. Imposta `max_tokens=1`. Basalt interpreta il valore zero come tutto il contesto residuo.

```powershell
$tokens=$conta.tokens[0..260768]
$dest=@{tokens=$tokens} | ConvertTo-Json -Compress -Depth 4
$pfx=(Invoke-RestMethod "$api/detokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $dest -NoProxy -MaximumRedirection 0 -TimeoutSec 90).content
if(!$pfx -or !$prompt.prompt.StartsWith($pfx,[StringComparison]::Ordinal)){throw 'prefisso testo'}
$verify=@{content=$pfx;add_special=$true;parse_special=$true} | ConvertTo-Json -Compress
$again=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $verify -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if ($again.tokens.Count -ne 260769 -or ($again.tokens -join ',') -cne ($tokens -join ',')){ throw 'prefisso ID'}
"prefix=$($again.tokens.Count) token_match=true"
$warm=@{model=$id;prompt=$pfx;max_tokens=1;temperature=0} |ConvertTo-Json -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$w=Invoke-RestMethod "$base/completions" -Headers $headers -Method Post -ContentType 'application/json' -Body $warm -NoProxy -MaximumRedirection 0 -TimeoutSec 700
$clock.Stop()
"warm_ms=$($clock.ElapsedMilliseconds)"
$w.usage | Select-Object prompt_tokens,completion_tokens | ConvertTo-Json -Compress
if ($w.usage.prompt_tokens -ne 260769 -or $w.usage.completion_tokens -ne 1) {throw 'conteggio prefill'}
```

Per verificare la scrittura, esegui il controllo successivo finché la dimensione si stabilizza e la metrica `disk_writes_total` raggiunge 1. Nel confronto abbiamo campionato i file circa una volta al secondo dalla fine della richiesta. L’istante del primo campione a dimensione finale approssima il tempo di attesa, non misura la durata esatta dell’I/O. Verifica prima di riavviare che la cartella contenga uno stato completo.

```powershell
docker compose exec -T llm du -sb /state/conversations
$metrics=(Invoke-WebRequest "$api/metrics?format=prometheus" -Headers $headers -NoProxy -MaximumRedirection 0 -TimeoutSec 12).Content
if($metrics -is [byte[]]){$metrics=[Text.Encoding]::UTF8.GetString($metrics)}
[regex]::Matches($metrics,'(?m)basalt_conversation_(?:disk|cache_(?:restor|refus|park))[a-z_]*(?:\{[^\r\n}]*\})?[ \t]+[\d.eE+-]+') | ForEach-Object {$_.Value -replace '\{.*?\}',''}
```

### Ripristinare su Basalt

Usa il volume popolato e la stessa build. La configurazione predefinita porta la soglia per nuovi salvataggi oltre la finestra utile, come controllo operativo. Il volume rimane scrivibile. La soglia non è un vincolo di sicurezza del filesystem. Il profilo lascia i pesi e la radice del container in sola lettura.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
$old = docker compose ps -q llm
docker compose up -d --force-recreate --no-build --pull never llm
$cid = docker compose ps -q llm
if (!$cid -or $cid -eq $old) { throw 'Verifica ricreazione' }
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

Attendi `loaded=true` e verifica `qwen4`, 262.152 token configurati di cui 8 riservati dal server. Riparti da [Preparare la sessione](#preparare-la-sessione) e poi esegui i [cinque turni](#turni-di-coding) senza inviare altre generazioni. Il ripristino avviene nella prima richiesta che trova il prefisso. Controlla le metriche come sopra prima e dopo quella richiesta e al termine. I contatori potrebbero comparire solo dopo la prima operazione sulla cache. Verifica una lettura, nessuna nuova scrittura, `cache_restored_tokens_total`, `disk_read_bytes_total` e `cache_restore_seconds_total`. Non sommare i secondi di ripristino una seconda volta.

Per la variante di ticket, dopo aver contato i token originali conserva in memoria `$refIds=$conta.tokens[0..260767]`. Ripeti la preparazione della sessione modificando la frase prima del conteggio come indicato nel [controllo del suffisso](#ripristinare-lo-slot). Verifica che il conteggio sia 260.801 e che i primi ID coincidano.

```powershell
if (($refIds -join ',') -cne ($conta.tokens[0..260767] -join ',')) { throw 'ID iniziali diversi' }
```

La sequenza sul volume principale è stata ticket originale dopo ricreazione, ticket modificato sullo stesso processo, ticket originale sullo stesso processo e ticket modificato dopo una nuova ricreazione. Ogni ticket inizia una conversazione di cinque turni da zero. Misura la differenza dei contatori prima e dopo ogni ciclo. Per il controllo iniziale su un altro volume, usa 260.768 token raw anziché 260.769, con intervallo `0..260767` e conteggi adeguati. Lascia invariati il corpo della chat, la finestra, gli strumenti e i budget.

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

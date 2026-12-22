# Esperimenti con Qwen4

**Profilo di riferimento** · Basalt 0.10.0, Qwen4-35B-A3B Q2_K convertito, uno slot da 262.144 token utili. I risultati provengono da un PC Windows 11 con RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM e Docker Desktop su WSL 2. Il [README del branch](README.md) contiene i comandi di installazione e di avvio.

| Cosa cerchi | Dove andare |
|---|---|
| Confronto tra motori | [Scelta a 262k](#scelta-attuale-per-il-coding-a-262k) · [Generazione](#generazione-in-token-al-secondo) · [Primo token](#secondi-al-primo-token) · [Tempo totale](#secondi-totali-per-richiesta) |
| Coding con cinque turni | [Tre profili Q2_K](#confronto-operativo-a-262k) · [Cache persistente](#cache-persistente-e-coding) · [Procedura](#preparare-la-sessione) |
| Ottimizzazione di Basalt | [KV INT8 e NVFP4 a confronto](#confronto-diretto-fra-kv-int8-e-nvfp4) · [Consigli di Salty](#salty-e-la-cache-kv-a-262k) · [I/O su disco](#letture-e-scritture-su-disco) |
| Revisioni e parametri | [Indice dei commit](#revisioni-per-motore) · [Basalt](#basalt) · [llama.cpp](#llamacpp) · [Tandem](#tandem) · [Magnitude](#magnitude) |
| Altre prove | [Replica dei 266 tok/s](#replica-del-benchmark-tandem) · [Misure storiche per motore](#altre-misure-per-motore) |
| Riproduzione | [Metodo di misura](#metodo-di-misura) · [Streaming](#misura-in-streaming) · [Registri sintetici](#registri-sintetici) |

**Come leggere i numeri.** La dimensione dello slot è il limite totale. Per ogni prova distingui i token ricevuti da quelli già in cache. Il tempo al primo token può includere il ripristino e il ragionamento può precedere il primo testo visibile. I tok/s di generazione misurano il decode. Le richieste W1 a 8k e 16k usano un carico diverso dai cinque turni a 262k.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Risultati a confronto

### Scelta attuale per il coding a 262k

Il profilo predefinito usa la cache KV INT8. A parità di pack, nel [confronto con KV NVFP4](#confronto-diretto-fra-kv-int8-e-nvfp4) la velocità mediana di generazione del quinto turno a caldo passa da 51,5 a 80,3 tok/s. La prova include una verifica separata della qualità delle risposte.

**Basalt 0.10.0 con il pack locale ottenuto dai GGUF Q2_K** è il profilo consigliato su questa RTX 5070 Ti con 16 GB di RAM. È il profilo predefinito di `main` e quello del branch `motore/basalt`. La scelta privilegia la prima lettura del contesto, la rapidità dei turni successivi e la generazione a finestra piena.

Il prefisso ha richiesto circa 115 s per preparazione e salvataggio, contro 1.159 s con llama.cpp. Per i cinque turni a caldo abbiamo misurato 19,085 s contro 22,958 s. Nella ripresa dopo ricreazione la differenza di appena 87 ms è inconcludente. Le risposte avevano lunghezze diverse. La [prova dettagliata](#confronto-operativo-a-262k) separa il pack convertito dai due motori che leggono direttamente i GGUF.

Limiti da considerare prima dell’uso quotidiano. La conversione ha arrotondato 122 tensori, il container ha usato circa 1 GiB di swap e il test sintetico non stabilisce la qualità di una modifica al codice su un progetto reale. Per conservare i GGUF invariati e usare la build ufficiale, il riferimento rimane `motore/llama-cpp`. Il precedente profilo base di `main` con llama.cpp è nel commit `bff8a97`.

La [replica dei 266 tok/s dichiarati da Tandem](#replica-del-benchmark-tandem) con UD-Q4_K_XL e MTP ha dato **111,72 tok/s a 8k e 100,41 a 16k** sulle 200 domande W1. Sul testo W4 da circa 15.560 token il primo frammento a 16k ha richiesto 13,63 s di mediana. Queste prove sono escluse dalla classifica di coding a 262k.

### Confronto a pesi invariati

La sezione [Prove Q2_K](#prove-con-i-gguf-q2_k) confronta llama.cpp b13559 e Tandem 0.7.3 statico sui tre GGUF di ggml-org con SHA-256 identici. Cinque turni dopo ripristino in **26,763 s con llama.cpp e 58,223 s con Tandem**. Ultimo turno da 262.000 token di ingresso e 144 di uscita a 41,59 e 25,15 tok/s. Primo prefill da 260.768 token a 225,81 e 262,77 tok/s. Il caso Basalt NVFP4 qui sotto e le altre combinazioni di pesi misurano il profilo completo. La loro differenza non è attribuibile al solo motore.

### Basalt con la conversione ufficiale dei GGUF Q2_K

Il [confronto dei tre profili](#confronto-operativo-a-262k) include la prova distinta con Basalt 0.10.0, ramo `motore/basalt`. Parte dagli stessi tre GGUF. Il pack da 29,03 GB ha 122 tensori con arrotondamenti e mantiene gli esperti quantizzati. Il controllo ufficiale ha convalidato 1.022 tensori, senza differenze rispetto alla conversione attesa. Il loader diretto su GGUF ha fallito prima dell’inferenza nel commit `0b98ff2`.

Con il pack convertito dopo riavvio, Basalt ha completato cinque turni in **26,850 s**, con 783 token di uscita. llama.cpp ha impiegato **26,763 s** con 566 token. A caldo Basalt ha impiegato 19,085 s. Nell’ultimo turno dopo il riavvio ha generato 144 token a 49,90 tok/s. Il container ha usato circa 1 GiB di swap. Le configurazioni differiscono per precisione, risposte e formato KV. Il ciclo originario di Basalt NVFP4 è riportato sotto separatamente.

### Confronto storico con Basalt NVFP4 in cinque turni a 262.144 token

**Con il prefisso già su disco llama.cpp ha impiegato 26,763 s e Basalt 58,240 s.** Sulla prima richiesta entrambi hanno usato 260.768 token di cache su 260.800. La quinta ha raggiunto 262.000 token di ingresso e 144 di uscita. Le durate includono il ripristino dello stato e le risposte del modello. L’avvio del servizio è separato.

| Prova | llama.cpp Q2_K | Basalt NVFP4 |
|---|---:|---:|
| Preparazione iniziale del prefisso, salvataggio incluso | 19 min 19 s | circa 2 min 6 s |
| Cache su disco | 3,50 GiB | 1,77 GiB |
| Primo token dopo il riavvio a modello pronto | 5,503 s | 4,689 s |
| Primo frammento di chiamata allo strumento | 6,823 s | 9,021 s |
| Generazione ultimo turno | 41,59 tok/s | 21,30 tok/s |
| Cinque turni dopo ricreazione, ticket originale | 26,763 s | 58,240 s |
| Cinque turni con ripristino, ticket modificato | 28,102 s | 65,079 s |
| Cinque turni con stato già attivo, ticket originale | 22,958 s | 46,496 s |

La preparazione iniziale è molto più breve su Basalt. Se il prefisso resta stabile, llama.cpp termina prima i cinque turni. Le risposte del ciclo principale contano rispettivamente 566 e 694 token. Il controllo finale sui tre risultati e il recupero dei codici sono riusciti per entrambi nel ciclo principale. La correzione Basalt ha raggiunto il limite del turno e non è stata convalidata. Le prove sono sintetiche e non misurano il completamento autonomo di una modifica su un progetto reale.

Il [confronto della cache](#cache-persistente-e-coding) documenta le configurazioni `8ab650b` di llama.cpp e `deb1be9` di Basalt NVFP4, i tempi da client e le metriche da disco. Il [confronto precedente](#confronto-storico-con-basalt-senza-persistenza) usava `253cf48` senza persistenza. In quel caso Basalt richiedeva 180,445 s per ripartire dopo la ricreazione.

### Richieste singole e coding in due turni

**Basalt NVFP4 ha completato la prova da 262.144 token in 141,00 s.** llama.cpp ha generato quasi il doppio dei token al secondo, ma ha impiegato 1.037,13 s solo per arrivare al primo token. Per una richiesta nuova a finestra piena la lettura del prompt domina il tempo totale.

Windows 11, Docker Desktop 4.103.0 su WSL 2, Ryzen 5 3600, 16 GB di RAM DDR4, RTX 5070 Ti da 16 GB con driver 610.88 e SSD NVMe. Prove locali del 21 dicembre 2026 con Qwen4-35B-A3B già caricato. Sono esclusi download, compilazione, avvio del server e conteggio preliminare dei token.

[Generazione](#generazione-in-token-al-secondo) · [Primo token](#secondi-al-primo-token) · [Totale](#secondi-totali-per-richiesta) · [Lettura](#lettura-dei-token-nuovi-in-token-al-secondo) · [Primo testo](#secondi-al-primo-testo-visibile) · [Coding](#coding-in-due-turni) · [Misure complete](#misure-per-singola-richiesta) · [Come ripetere i test](#metodo-di-misura)

### Come leggere i risultati

- Ogni cella indica una richiesta osservata. Tutte le metriche della stessa combinazione motore/carico provengono dalla stessa richiesta. Il grassetto evidenzia il risultato migliore in ciascuna colonna. La tabella confronta configurazioni complete con differenze di quantizzazione, cache e generazione speculativa.
- **Chat** usa lo stesso quesito sugli orari, con 87 token in ingresso. **Correzione** misura il secondo turno di coding, dopo la richiesta simulata di `read_file`. Il tempo complessivo dei due turni è indicato separatamente. La lunghezza delle risposte brevi è variabile.
- **16.316, 131.072 e 262.000** sono i token effettivi di ingresso del registro a tre codici. Tutti i registri hanno generato 144 token incluso il ragionamento, con zero token di input riutilizzati. Tutte e 15 le richieste hanno riportato correttamente i codici al 5%, 50% e 95% del testo. La spiegazione è stata troncata al limite. Il primo token può essere di ragionamento. La velocità di generazione esclude la lettura del prompt.
- **¹ Magnitude a 262.000** usa la prova precedente con limite WSL temporaneo di 10 GiB. Su WSL standard (7,71 GiB visibili), Magnitude aveva esaurito la memoria dopo 41,05 s senza primo token. Tutte le altre celle utilizzano WSL standard. Il limite corrente è rimasto invariato.

### Confronto sui cinque carichi

#### Generazione in token al secondo

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | 22,10 | 16,90 | 15,00 | 21,30 | 20,90 |
| Magnitude Q2_K | 33,73 | 33,96 | 28,82 | 10,30 | 9,49¹ |
| Tandem Q4 + MTP | 26,17 | 30,60 | 21,64 | 18,94 | 17,40 |
| llama.cpp Q2_K | **42,77** | **45,54** | **45,39** | **43,48** | **41,32** |
| Tandem Q2_K statico | 31,83 | 42,84 | 43,24 | 36,25 | 27,26 |

#### Secondi al primo token

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **2,55** | 3,89 | 14,06 | 71,85 | **134,37** |
| Magnitude Q2_K | 4,36 | 0,82 | **5,40** | **58,88** | 170,62¹ |
| Tandem Q4 + MTP | 5,56 | 1,21 | 16,67 | 114,07 | 259,25 |
| llama.cpp Q2_K | 5,63 | **0,47** | 66,37 | 516,31 | 1.037,13 |
| Tandem Q2_K statico | 5,14 | 0,59 | 59,74 | 517,53 | 1.047,54 |

#### Secondi totali per richiesta

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **10,23** | 17,17 | 22,14 | 78,34 | **141,00** |
| Magnitude Q2_K | 11,30 | 16,02 | **10,34** | **72,61** | 185,70¹ |
| Tandem Q4 + MTP | 11,20 | 14,90 | 23,27 | 121,62 | 267,46 |
| llama.cpp Q2_K | 10,34 | 6,75 | 69,52 | 519,60 | 1.040,58 |
| Tandem Q2_K statico | 11,01 | **4,55** | 63,05 | 521,47 | 1.052,78 |

#### Lettura dei token nuovi in token al secondo

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **39,10** | 11,40 | 1.204,40 | 1.864,80 | **1.957,00** |
| Magnitude Q2_K | 20,89 | 56,75 | **3.063,00** | **2.261,90** | 1.541,40¹ |
| Tandem Q4 + MTP | 15,86 | 33,42 | 980,27 | 1.149,62 | 1.011,30 |
| llama.cpp Q2_K | 15,54 | **88,82** | 245,92 | 253,89 | 252,65 |
| Tandem Q2_K statico | 16,99 | 72,52 | 273,25 | 253,29 | 250,14 |

#### Secondi al primo testo visibile

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **6,50** | 9,80 | 17,90 | 73,54 | **136,08** |
| Magnitude Q2_K | 9,36 | 10,76 | **8,05** | **64,32** | 178,77¹ |
| Tandem Q4 + MTP | 9,11 | 9,51 | 19,31 | 117,45 | 263,52 |
| llama.cpp Q2_K | 8,44 | 3,00 | 67,48 | 517,32 | 1.038,37 |
| Tandem Q2_K statico | 8,57 | **1,99** | 60,86 | 518,71 | 1.049,23 |

#### Coding in due turni

| Motore | Richiesta file | Correzione | Somma HTTP | Token riusati nella correzione |
|---|---:|---:|---:|---:|
| Tandem Q2_K statico | 3,30 s | 4,55 s | 7,86 s | 300 su 341 |
| llama.cpp Q2_K | 2,60 s | 6,75 s | 9,34 s | 300 su 341 |
| Tandem Q4 + MTP | 6,15 s | 14,90 s | 21,05 s | 304 su 344 |
| Magnitude Q2_K | 5,73 s | 16,02 s | 21,76 s | 304 su 344 |
| Basalt NVFP4 | 7,81 s | 17,17 s | 24,98 s | 300 su 341 |

La somma è calcolata sui millisecondi originali. Comprende due richieste HTTP consecutive. Il client ha simulato il file in memoria. I cinque profili hanno chiesto il percorso corretto e proposto due assert sul caso con zero e sul caso privo di pari. Il controllo è stato manuale, senza esecuzione del codice. Le risposte hanno lunghezze diverse. Per esempio, Tandem Q2_K ha scritto 171 token nella correzione e Magnitude 515.

#### Misure per singola richiesta

Il tempo al primo token include il ragionamento. Nella riga File la colonna Testo o chiamata identifica il primo evento di chiamata allo strumento. Tutti i tempi della tabella sono in secondi. I tempi storici disponibili al centesimo sono riportati con lo zero finale.

| Motore | Prova | Input (in cache) | Output | Lettura tok/s | Generazione tok/s | Primo token | Testo o chiamata | Totale |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Basalt NVFP4 | Chat | 87 (0) | 176 | 39,10 | 22,10 | 2,545 | 6,496 | 10,229 |
| Basalt NVFP4 | File | 262 (0) | 39 | 71,80 | 9,50 | 4,139 | 6,294 | 7,806 |
| Basalt NVFP4 | Correzione | 341 (300) | 229 | 11,40 | 16,90 | 3,893 | 9,801 | 17,173 |
| Basalt NVFP4 | 16k | 16.316 (0) | 144 | 1.204,40 | 15,00 | 14,064 | 17,903 | 22,140 |
| Basalt NVFP4 | 128k | 131.072 (0) | 144 | 1.864,80 | 21,30 | 71,846 | 73,538 | 78,344 |
| Basalt NVFP4 | 262k | 262.000 (0) | 144 | 1.957,00 | 20,90 | 134,372 | 136,075 | 140,998 |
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

### Quali richieste sono state confrontate

- **llama.cpp b13559 e Tandem 0.7.3 Q2_K statico** hanno eseguito chat, coding e i tre registri in sequenza sullo stesso modello caricato per ciascun motore. I registri hanno raggiunto il limite di 144 token. Su entrambi i server lo slot era di 262.144 e il contatore `oom_kill` è rimasto a zero. Alla fine di Tandem statico Windows aveva solo 311 MiB di memoria ancora impegnabile. La stabilità in presenza di altre applicazioni resta incerta.
- **Tandem 0.7.3 Q4 con MTP** usa UD-Q4_K_XL e testa Q8_0. Le quattro nuove prove sono state abbinate alla richiesta storica da 262.000 con WSL standard. Le proposte accettate sui tre registri sono state 78/128, 74/135 e 80/124.
- **Magnitude 0.3.47** usa il profilo con budget RAM di 3 GiB e VRAM di 14 GiB. Il container standard è limitato a 6,5 GiB più 1 GiB di swap. Le latenze di chat e coding sono state misurate nuovamente in streaming. I tre registri sono quelli documentati nei commit `c475e9b` e `788f30b`. Il precedente picco di chat a caldo di 71,2 tok/s apparteneva a un’altra esecuzione con parametri di memoria differenti. La nuova chat da 33,73 tok/s dispone di tutti i tempi del client.
- **Basalt 0.10.0** usa la prima chat, la prima sessione di coding e i registri a tre codici di `c7741d5`. A 262.000 token è riportata la seconda lettura integrale, con una parola cambiata nell’istruzione finale. La prima, con l’istruzione identica agli altri motori, ha richiesto 142,38 s al primo token, 146,97 s al testo e 158,05 s in totale, a 8,8 tok/s di generazione. Entrambe sono più rapide nel totale rispetto agli altri profili provati.
- I confronti sono misure singole. Non stimano la qualità delle modifiche a un progetto reale né la velocità sostenuta su risposte lunghe. Nei test brevi tutte le chat hanno indicato le 11:30. Le richieste autenticate hanno completato lo streaming e le stesse POST anonime hanno restituito HTTP 401.

### Varianti precedenti a finestra piena

Un client, modello già caricato, **262.000 token di input nuovi e 144 di output** compreso il ragionamento. Ogni riga rappresenta una sola richiesta. Il server ha contato zero token di input riutilizzati in ciascuna prova. Tutte le risposte hanno riportato correttamente i tre codici presenti circa al 5%, 50% e 95% di un registro sintetico. Lo streaming è terminato al limite di output, troncando la spiegazione dopo i codici.

| Motore e configurazione | WSL | Lettura tok/s | Generazione tok/s | Primo token | Testo visibile | Totale |
|---|---|---:|---:|---:|---:|---:|
| Basalt NVFP4, prima richiesta | Standard | 1.855,8 | 8,8 | 142,38 s | 146,97 s | 158,05 s |
| Basalt NVFP4, istruzione finale modificata | Standard | **1.957,0** | **20,9** | **134,37 s** | **136,08 s** | **141,00 s** |
| Basalt NVFP4, cache del prompt disattivata | Standard | 1.701,0 | 7,3 | 154,92 s | 161,41 s | 341,81 s |
| Tandem UD-Q4_K_XL + MTP Q8_0 | Standard | 1.011,3 | 17,40 | 259,25 s | 263,52 s | 267,46 s |
| Tandem UD-Q4_K_XL + MTP Q8_0 | 10 GiB | 1.014,0 | 16,64 | 258,52 s | 262,97 s | 267,12 s |
| Magnitude Q2_K | 10 GiB | 1.541,4 | 9,49 | 170,62 s | 178,77 s | 185,70 s |

Le velocità sono quelle dichiarate dai motori. I tempi sono misurati dal client. Il primo token può appartenere al ragionamento. La colonna successiva misura l’attesa del primo testo della risposta. I formati dei pesi e le strategie di generazione variano fra motori.

### Configurazioni e limiti di memoria

- **Basalt 0.10.0** con pack NVFP4 da 34,38 GB, KV NVFP4 e `--max-context 262152` per lasciare otto token al server. Con `--prompt-cache 2 --prompt-cache-every 0` il motore ha conservato lo stato nel passaggio dal ragionamento alla risposta. Il totale della prima richiesta è sceso da 341,81 a 158,05 s (−53,8%). Cambiando una parola alla fine del prompt, il motore ha elaborato di nuovo tutti i 262.000 token. Il picco di 20,9 tok/s resta una singola osservazione. Il container ha raggiunto 1 GiB di swap. La GPU teneva in cache 5.580 esperti su 10.240.
- **Tandem 0.7.3** con Unsloth UD-Q4_K_XL e testa separata `mtp-Qwen4-35B-A3B-Q8_0.gguf` (38,25 GB complessivi). Il batch automatico ha esaurito la memoria con entrambi i limiti WSL. Batch 8.192, microbatch 2.048 e lettura per strato hanno consentito di completare il test. Il motore ha accettato 80 proposte MTP su 124 in entrambe le misure. Aumentare la RAM di WSL ha fatto risparmiare solo 0,34 s in questa coppia di prove.
- **Magnitude 0.3.47** con ggml-org Q2_K da 27,9 GB. Con WSL standard il servizio ha esaurito la memoria dopo 41,05 s senza produrre il primo token. A 10 GiB ha completato il test, con un campione di appena 246 MiB liberi su Windows. La prova usava un percorso API dedicato `/inference/v1` e una chiave separata.
- **llama.cpp b13559** con ggml-org Q2_K usa il profilo `f46c5bb`. Rispetto al servizio base di `bff8a97` include il template Jinja e parametri espliciti del ragionamento e del campionamento. I risultati della nuova serie sono riportati sopra.

### Limiti per il coding agent

Le prove misurano il recupero di tre codici con un budget di ragionamento breve. Non dimostrano correttezza di modifiche al codice, velocità sostenuta su output lunghi o riuso del prefisso durante una conversazione estesa. Con 32.768 token riservati alla risposta, inclusi fino a 8.192 di ragionamento, restano **229.376 token** per tutto l’input formattato, compresi istruzioni, strumenti e cronologia.

### Basalt 0.10.0 NVFP4 sui carichi brevi e intermedi

Abbiamo riutilizzato l’immagine, il volume locale verificato con SHA-256 e il container delle due prove a 262k con cache. WSL standard, un solo slot da 262.144 token utili, nessuna nuova compilazione, nessun download. I tempi includono lo scambio HTTP locale. Le misure seguono l’ordine di esecuzione. Il tempo del primo evento utile all’utente è quello del testo oppure, per `read_file`, della prima chiamata allo strumento simulato.

| Prova | Input (in cache) | Output (ragionamento) | Lettura tok/s | Generazione tok/s | Primo token | Testo o chiamata | Totale |
|---|---:|---:|---:|---:|---:|---:|---:|
| Chat 1 | 87 (0) | 176 (80) | 39,1 | 22,1 | 2,545 s | 6,496 s | 10,229 s |
| Coding 1 · richiesta del file | 262 (0) | 39 (12) | 71,8 | 9,5 | 4,139 s | 6,294 s | 7,806 s |
| Coding 1 · correzione | 341 (300) | 229 (94) | 11,4 | 16,9 | 3,893 s | 9,801 s | 17,173 s |
| Recupero di un codice | 16.316 (0) | 34 (26) | 1.165,6 | 8,5 | 14,764 s | 17,869 s | 18,195 s |
| Chat 2 | 87 (0) | 182 (89) | 32,5 | 18,8 | 3,075 s | 8,749 s | 12,375 s |
| Recupero di tre codici | 16.316 (0) | 144 (64) | 1.204,4 | 15,0 | 14,064 s | 17,903 s | 22,140 s |
| Recupero di tre codici | 131.072 (0) | 144 (44) | 1.864,8 | 21,3 | 71,846 s | 73,538 s | 78,344 s |
| Coding 2 · richiesta del file | 262 (0) | 38 (11) | 69,7 | 9,8 | 4,339 s | 6,171 s | 7,653 s |
| Coding 2 · correzione | 340 (299) | 239 (54) | 11,5 | 16,6 | 3,766 s | 8,146 s | 18,012 s |

**Esiti.** Le due chat hanno individuato le 11:30. Entrambi i test di coding hanno richiesto il percorso corretto. Il primo ha proposto il valore predefinito di `next`, il secondo un valore sentinella. Entrambi hanno incluso due assert per lo zero e il caso senza pari. Controllo sul testo, senza esecuzione del codice. Sommando le due richieste HTTP di ciascun test si ottengono **24,979 s** e **25,665 s**. Nel turno di correzione il modello ha elaborato 41 token nuovi in entrambi i casi. Il riuso del prefisso è quindi osservabile in questo scambio breve. La modifica del testo a 262k aveva prodotto zero riuso.

**Lettura.** Tutti i codici sono stati recuperati nell’ordine atteso. A 131.072 token la lettura del prompt ha richiesto circa 70,3 s (131.072 diviso 1.864,8), su 71,85 s prima del primo token. I 21,3 tok/s di generazione superano i 10,30 di Magnitude su WSL standard. Il primo token di Magnitude era arrivato 12,97 s prima e il totale era 5,73 s più breve. I pesi sono diversi. La prova da 16.316 con un codice usa il profilo chat e termina spontaneamente. Le prove con tre codici arrivano al limite di 144 token.

**Budget.** Per le prove con tre codici abbiamo richiesto 48 token di ragionamento. A 16.316 token il server ne ha contabilizzati 64 su 144. Basalt consente una [chiusura graduale](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service_core.py#L35) e [conta anche i token inseriti mentre chiude il ragionamento](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/service.py#L511-L546). Tratta il budget come obiettivo. Verifica separatamente il limite complessivo di uscita.

**Memoria.** A fine prova da 131.072 token il servizio usava 1 GiB di swap, con zero arresti per memoria esaurita. Windows riportava 2.617 MiB di RAM disponibili e la GPU 585 MiB liberi. Il container aveva già servito due richieste a finestra piena prima di questa serie. I risultati descrivono quella sessione a caldo. L’ordine delle prove, il campionamento e lo stato delle cache possono cambiare le prestazioni.

### Misure storiche e varianti brevi

I motori usano Q2_K salvo indicazione diversa. Per Basalt il commit `43bb0ca` identifica la configurazione originale, ripresa senza modifiche a Compose per le nove misure aggiuntive in `c7741d5`. Per ripetere le misure consulta `git show 253cf48:README.md`.

#### Correzione di codice

Ordine per velocità di generazione della correzione di `first_even`. L’input include il sorgente simulato e la cronologia della chiamata a `read_file`. I numeri tra parentesi indicano i token riusati. Le velocità di lettura riguardano solo i token nuovi. Tutte le configurazioni qui sotto avevano uno slot da 262.144 token. Le richieste ne hanno usati poche centinaia.

| Motore e configurazione | Input (in cache) | Output | Lettura tok/s | Generazione tok/s | Totale | Commit |
|---|---:|---:|---:|---:|---:|---|
| Magnitude a caldo | 352 (312) | 321 | 45,2 | **50,5** | 7,33 s | `fa110a5` |
| Tandem statico | 346 (305) | 244 | 89,3 | 45,5 | **5,81 s** | `0018dd4` |
| llama.cpp con ragionamento | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s | `f46c5bb` |
| Tandem con sospensione | 348 (307) | 613 | 70,4 | 43,6 | 14,62 s | `ad0c6f5` |
| Magnitude con budget RAM 3 GiB | 351 (311) | 418 | 58,7 | 30,8 | 14,31 s | `c475e9b` |
| Basalt NVFP4 | 341 (300) | 229 | 11,4 | 16,9 | 17,17 s | `c7741d5` |
| Tandem automatico | 347 (306) | 561 | 20,0 | 9,2 | 62,93 s | `9d6d8ca` |
| Tandem con cache per frequenza | 330 (289) | 204 | 16,8 | 7,6 | 29,29 s | `d66f0c0` |

La prima correzione di Magnitude ha raggiunto 48,1 tok/s. La seconda misura di Tandem statico ha raggiunto 43,8 tok/s. I tre motori più veloci hanno gestito correttamente lo zero nell’esempio e proposto due assert validi alla verifica manuale. llama.cpp ha aggiunto testo extra. Nessun codice proposto è stato eseguito. Il tempo totale dipende anche dalla lunghezza della risposta.

#### Chat con lo stesso input di 87 token

Ordine per miglior generazione osservata con ciascun profilo. Le cache, il campionamento e lo stato del modello variavano. Il tempo totale di una richiesta non è sempre disponibile.

| Motore e configurazione | Output | Lettura tok/s | Generazione tok/s | Totale | Commit |
|---|---:|---:|---:|---:|---|
| Magnitude a caldo | 222 | 174,1 | **71,2** | 3,84 s | `fa110a5` |
| Tandem statico a caldo, temperatura zero | 230 | 62,9 | 44,6 | — | `0018dd4` |
| Tandem al risveglio | 145 | 53,4 | 43,2 | 16,84 s | `ad0c6f5` |
| Magnitude con budget RAM 3 GiB, caricamento incluso | 231 | 23,6 | 37,0 | 62,73 s | `c475e9b` |
| llama.cpp con ragionamento | 162 | 6,4 | 28,5 | 19,34 s | `f46c5bb` |
| Basalt NVFP4 | 176 | 39,1 | 22,1 | 10,23 s | `c7741d5` |
| Tandem senza caricamento su richiesta | 173 | 4,8 | 5,3 | 50,34 s | `d37e0d1` |
| Tandem con cache per frequenza | 228 | 8,9 | 3,8 | 69,11 s | `d66f0c0` |
| Tandem automatico | 151 | 7,1 | 3,6 | 53,96 s | `9d6d8ca` |

Con il campionamento abituale Tandem statico ha generato 31,6–32,5 tok/s. Con sospensione attiva e modello già caricato ha raggiunto 42,0 tok/s. Le due chat a caldo di Magnitude hanno raggiunto 57,0 e 71,2 tok/s. Al risveglio Magnitude ha impiegato 65,96 s contro i 16,84 s di Tandem.

Nella chat diretta di llama.cpp da 45 token, 41 in cache, il modello ha generato 79 token a **43,3 tok/s** con lettura a 11,5 tok/s e totale di 2,16 s. La prova iniziale da 36 token e 256 generati ha raggiunto 31,4 tok/s. I dettagli sono nel commit `a636019`.

#### Registri sintetici con 16.316 e 131.072 token nuovi

| Motore | Input | Output | Lettura tok/s | Generazione tok/s | Primo token | Totale | Commit |
|---|---:|---:|---:|---:|---:|---:|---|
| Basalt NVFP4, WSL standard | 131.072 | 144 | 1.864,8 | **21,3** | 71,85 s | 78,34 s | `c7741d5` |
| Magnitude, WSL 10 GiB | 131.072 | 144 | 2.234,7 | 14,24 | 58,96 s | **68,98 s** | `788f30b` |
| Magnitude, WSL standard | 131.072 | 144 | 2.261,9 | 10,30 | 58,88 s | 72,61 s | `c475e9b` |
| Magnitude, WSL standard | 16.316 | 144 | 3.063,0 | 28,82 | 5,40 s | 10,34 s | `c475e9b` |
| Magnitude, WSL 10 GiB, dopo le prove lunghe | 16.316 | 144 | 3.226,5 | 18,38 | 5,20 s | 12,99 s | `788f30b` |
| Basalt NVFP4, WSL standard | 16.316 | 144 | 1.204,4 | 15,0 | 14,06 s | 22,14 s | `c7741d5` |
| Magnitude, recupero di un codice | 16.316 | 17 | 3.534,2 | 30,6 | **4,90 s** | 5,42 s | `fa110a5` |
| Tandem statico, recupero di un codice | 16.316 | 17 | 338,0 | **33,6** | 48,32 s | — | `0018dd4` |
| Basalt NVFP4, recupero di un codice | 16.316 | 34 | 1.165,6 | 8,5 | 14,76 s | 18,20 s | `c7741d5` |

A 16.316 token il test da 17 o 34 token di risposta cercava un codice, quello da 144 ne cercava tre. Tutte le righe riportate hanno recuperato i codici richiesti. Prima del test da 131.072 token riuscito, due configurazioni Magnitude si erano bloccate senza generare il primo token (`9849664`, `e46bb95`). La configurazione da 2,5 GiB si era fermata alla stima di memoria (`e2ea29b`).

#### Controlli esclusi dalla classifica principale

- Con lo slot ridotto a 16.384 token, Tandem automatico ha generato 2,8 tok/s alla prima chat e 32,7 tok/s a temperatura zero a caldo (87 token di input, rispettivamente 147 e 208 generati). La correzione ha raggiunto 11,3 tok/s su 351 token di input e 362 generati (`afbd3e2`).
- Il piano Tandem a 16k (`40ba02c`) e il controllo dell’allocazione RAM (`9aa7f48`) non hanno prodotto misure API proprie. La variante senza caricamento su richiesta (`d37e0d1`) è stata fermata durante la correzione per pressione sulla memoria di Windows.
- Le prestazioni pubblicate da altri utenti e le stime su altri motori non entrano nelle classifiche locali.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Salty e la cache KV a 262k

**[Proposta verificata sul PC](#confronto-diretto-fra-kv-int8-e-nvfp4).** Confronto tra `--kv int8` e `--kv nvfp4` sullo stesso pack Q2_K convertito. Il 22 dicembre 2026 abbiamo consultato [Salty nella console di Basalt 0.10.0](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/console.md#salty) lasciando invariato il servizio. La prima domanda riguardava il decode a finestra piena. Per la seconda abbiamo fornito le misure del quinto turno e chiesto di scegliere una sola variabile. In entrambe le sessioni Salty ha letto lo stato locale e consultato i manuali tramite `live_state`, `search_docs` e `read_doc`. Le due chat di diagnosi non costituiscono un benchmark.

| Suggerimento di Salty | Riscontro sul PC | Valutazione |
|---|---|---|
| Cambiare il solo formato KV da `int8` a `nvfp4` | Sul Q2_K convertito, il quinto turno da 262.000 + 144 token ha dato **49,90 tok/s** nel ciclo con ripristino e **57,20 tok/s** a caldo. Con il vecchio pack NVFP4 e KV `nvfp4` erano **21,30 tok/s** nel ciclo con ripristino. | Nel test storico cambiavano anche i pesi e la generazione speculativa. La prova seguente isola il formato KV. |
| Usare `--kv-resident N` per spostare parte della KV in RAM bloccata | Il container ha già raggiunto 1 GiB di swap. Sul turno finale il 98,7% degli accessi agli esperti ha trovato i dati in cache. La lettura istantanea della console riguarda un carico diverso. | Da rinviare. Rischia di aumentare la pressione sulla RAM e i trasferimenti PCIe. Salty lo ha escluso come primo test dopo aver visto i risultati. |
| Aumentare `--conversation-cache-mib` e abbassare la soglia per scrivere su disco | Il ripristino di 260.768 token ha già richiesto solo 1,114 s. Il minimo ordinario di 262.153 token impedisce nuovi salvataggi, ma consente di leggere il prefisso sintetico esistente. | Può ridurre la latenza quando si alternano sessioni. Non accelera direttamente il decode. Salvataggi più frequenti potrebbero conservare codice e messaggi privati. |

**Verifica della stima.** Salty ha stimato 132 MiB risparmiati moltiplicando una differenza per singola cella per la lunghezza della finestra. La [guida di Qwen4](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/models/qwen4-35b-a3b.md) riporta circa 11,8 kB e 7,0 kB per token per il modello. La differenza a 262.144 token vale circa **1,2 GiB** (4,8 kB × 262.144). È un ordine di grandezza per la KV. L'allocatore può destinare la memoria liberata agli esperti. I [dati di velocità della RTX 5090](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/models/qwen4-35b-a3b.md#kv-cache-formats) e le [misure di qualità](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/precision/qwen4-35b-a3b.md#kv-cache) riguardano altri pesi. Il risparmio effettivo rilevato sulla RTX 5070 Ti è stato di 1,17 GiB.

**Protocollo scelto.** Preparare un volume distinto per ciascun formato, senza importare lo stato dell'altro. Tenere fissi pack, versione, `--max-context 262152`, uno slot, `--spec 0`, campionamento e [sequenza dei cinque turni](#turni-di-coding). Alternare le varianti e ripetere i cicli con ripristino e a caldo. Sul quinto turno verificare input e output effettivi. Confrontare mediane e variabilità del decode, primo token, tempo totale, VRAM, swap e letture. Controllare le chiamate agli strumenti, la correzione e il recupero dei tre codici su un registro distinto. Conservare `int8` se la differenza rientra nella variabilità delle prove o peggiorano qualità o stabilità.

[Misure Q2_K](#confronto-operativo-a-262k) · [Storico NVFP4](#confronto-con-entrambi-i-motori-su-disco) · [Letture su disco](#basalt-q2_k-a-262k)

### Confronto diretto fra KV INT8 e NVFP4

**Il pack è identico nei due profili.** Il 22 dicembre 2026 abbiamo confrontato il profilo INT8 (`e5f1da9`) con la variante NVFP4 (`50b948d`). L'unico parametro di inferenza cambiato è `--kv`. Ogni formato usa il proprio volume. Anche nella colonna NVFP4 i pesi sono i Q2_K convertiti localmente, senza MTP. Il vecchio risultato di 21,30 tok/s riguarda un altro pack.

**Risultato.** Nei quattro cicli a caldo per formato, la mediana del decode sul quinto turno è salita da 51,5 a 80,3 tok/s (+55,9%). La durata mediana dei cinque turni è scesa da 20,95 s a 13,19 s (−37,0%). NVFP4 ha generato da 73,8 a 84,1 tok/s contro 48,1–53,8 con INT8. Dopo il ripristino il vantaggio di NVFP4 si riduce a +32,8% sul decode e −26,0% sulla durata. I dati sulla qualità restano misti. Il profilo di riferimento su `main` conserva INT8.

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

#### Tempi e controlli dei singoli cicli

«Output totale» somma i token generati nei cinque turni. TTFT 1 e Tool misurano il primo frammento e la prima chiamata a `read_file` nel turno iniziale. Le colonne a partire da «Nuovi» si riferiscono al quinto turno. I tempi sono in secondi. Il controllo finale richiede la prima riga esatta `0 -2 -1`.

| Serie e ticket | KV | Output totale | Cinque turni | TTFT 1 | Tool | Nuovi | Lettura tok/s | Gen. tok/s | TTFT 5 | Testo 5 | Totale 5 | Riga esatta |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 · Originale, ripresa | INT8 | 757 | 31,303 | 3,032 | 7,244 | 458 | 205,5 | 45,3 | 2,264 | 3,921 | 5,693 | Sì |
| 1 · Originale, ripresa | NVFP4 | 874 | 24,996 | 1,825 | 4,632 | 340 | 154,6 | 58,2 | 2,234 | 3,584 | 4,801 | Sì |
| 1 · Modificato, caldo | INT8 | 719 | 20,074 | 0,748 | 2,575 | 495 | 195,6 | 53,8 | 2,571 | 3,533 | 5,456 | Sì |
| 1 · Modificato, caldo | NVFP4 | 855 | 13,672 | 0,433 | 1,796 | 358 | 486,3 | 84,0 | 0,766 | 1,552 | 2,590 | No |
| 1 · Originale, caldo | INT8 | 728 | 20,457 | 0,508 | 2,586 | 487 | 183,6 | 52,5 | 2,689 | 3,590 | 5,637 | Sì |
| 1 · Originale, caldo | NVFP4 | 778 | 13,904 | 0,305 | 1,497 | 436 | 276,4 | 73,8 | 1,614 | 2,685 | 3,728 | Sì |
| 2 · Modificato, ripresa | INT8 | 693 | 32,200 | 3,397 | 5,556 | 520 | 195,7 | 48,0 | 2,701 | 3,711 | 5,911 | Sì |
| 2 · Modificato, ripresa | NVFP4 | 776 | 22,022 | 1,766 | 4,503 | 437 | 268,3 | 65,7 | 1,665 | 2,843 | 4,017 | No |
| 2 · Originale, caldo | INT8 | 776 | 21,884 | 0,546 | 2,705 | 439 | 173,7 | 50,5 | 2,573 | 3,449 | 5,628 | Sì |
| 2 · Originale, caldo | NVFP4 | 800 | 12,448 | 0,381 | 1,681 | 414 | 712,0 | 84,1 | 0,610 | 1,412 | 2,461 | Sì |
| 2 · Modificato, caldo | INT8 | 790 | 21,440 | 0,580 | 1,283 | 423 | 170,1 | 48,1 | 2,518 | 3,920 | 5,663 | No |
| 2 · Modificato, caldo | NVFP4 | 774 | 12,715 | 0,291 | 1,444 | 439 | 437,6 | 76,6 | 1,033 | 1,727 | 3,107 | Sì |

<details>
<summary>Dettaglio dei 60 turni con conteggi e tempi</summary>

O indica il ticket originale e M il ticket modificato. La prima cifra indica la serie. I token di ragionamento sono compresi nell’uscita. TTFT, primo testo o chiamata e totale sono espressi in secondi.

| Ciclo | KV | Turno | Input | Riuso | Nuovi | Output | Ragionamento | Lettura tok/s | Gen. tok/s | TTFT | Testo o tool | Totale | Fine |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 O ripresa | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 12,6 | 22,7 | 3,032 | 7,244 | 8,289 | tool_calls |
| 1 O ripresa | INT8 | Correzione | 260963 | 260922 | 41 | 320 | 89 | 16,7 | 35,7 | 2,492 | 4,800 | 11,685 | stop |
| 1 O ripresa | INT8 | Test | 261331 | 261282 | 49 | 111 | 31 | 43,4 | 53,8 | 1,170 | 1,707 | 3,444 | stop |
| 1 O ripresa | INT8 | Codici | 261484 | 261441 | 43 | 59 | 38 | 42,1 | 51,9 | 1,053 | 1,724 | 2,192 | stop |
| 1 O ripresa | INT8 | Riepilogo | 262000 | 261542 | 458 | 144 | 64 | 205,5 | 45,3 | 2,264 | 3,921 | 5,693 | length |
| 1 O ripresa | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 21,2 | 32,2 | 1,825 | 4,632 | 5,557 | tool_calls |
| 1 O ripresa | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 144 | 24,8 | 44,7 | 1,683 | 5,483 | 8,856 | length |
| 1 O ripresa | NVFP4 | Test | 261332 | 261282 | 50 | 212 | 112 | 73,7 | 69,7 | 0,727 | 2,526 | 3,869 | stop |
| 1 O ripresa | NVFP4 | Codici | 261586 | 261543 | 43 | 75 | 54 | 65,1 | 61,5 | 0,693 | 1,547 | 1,913 | stop |
| 1 O ripresa | NVFP4 | Riepilogo | 262000 | 261660 | 340 | 144 | 64 | 154,6 | 58,2 | 2,234 | 3,584 | 4,801 | length |
| 1 M caldo | INT8 | File | 260801 | 260768 | 33 | 123 | 96 | 45,9 | 56,3 | 0,748 | 2,575 | 3,085 | tool_calls |
| 1 M caldo | INT8 | Correzione | 260964 | 260923 | 41 | 312 | 90 | 55,5 | 51,0 | 0,776 | 2,330 | 7,090 | stop |
| 1 M caldo | INT8 | Test | 261324 | 261275 | 49 | 118 | 31 | 54,2 | 64,5 | 0,955 | 1,424 | 2,998 | stop |
| 1 M caldo | INT8 | Codici | 261484 | 261441 | 43 | 22 | 1 | 45,2 | 48,8 | 1,027 | 1,027 | 1,445 | stop |
| 1 M caldo | INT8 | Riepilogo | 262000 | 261505 | 495 | 144 | 44 | 195,6 | 53,8 | 2,571 | 3,533 | 5,456 | length |
| 1 M caldo | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 81,1 | 79,8 | 0,433 | 1,796 | 2,133 | tool_calls |
| 1 M caldo | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 144 | 112,1 | 77,4 | 0,397 | 2,508 | 4,626 | length |
| 1 M caldo | NVFP4 | Test | 261333 | 261283 | 50 | 192 | 71 | 107,1 | 88,1 | 0,495 | 1,303 | 2,880 | stop |
| 1 M caldo | NVFP4 | Codici | 261567 | 261524 | 43 | 76 | 55 | 104,9 | 75,7 | 0,438 | 1,122 | 1,443 | stop |
| 1 M caldo | NVFP4 | Riepilogo | 262000 | 261642 | 358 | 144 | 64 | 486,3 | 84,0 | 0,766 | 1,552 | 2,590 | length |
| 1 O caldo | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 67,1 | 54,0 | 0,508 | 2,586 | 3,070 | tool_calls |
| 1 O caldo | INT8 | Correzione | 260963 | 260922 | 41 | 318 | 94 | 67,0 | 48,9 | 0,644 | 2,522 | 7,351 | stop |
| 1 O caldo | INT8 | Test | 261329 | 261280 | 49 | 121 | 31 | 50,6 | 66,3 | 1,011 | 1,485 | 3,038 | stop |
| 1 O caldo | INT8 | Codici | 261492 | 261449 | 43 | 22 | 1 | 51,0 | 45,9 | 0,900 | 0,900 | 1,361 | stop |
| 1 O caldo | INT8 | Riepilogo | 262000 | 261513 | 487 | 144 | 45 | 183,6 | 52,5 | 2,689 | 3,590 | 5,637 | length |
| 1 O caldo | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 115,6 | 87,2 | 0,305 | 1,497 | 1,841 | tool_calls |
| 1 O caldo | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 110 | 113,3 | 73,2 | 0,388 | 1,746 | 4,955 | length |
| 1 O caldo | NVFP4 | Test | 261332 | 261282 | 50 | 132 | 41 | 118,3 | 83,1 | 0,451 | 0,921 | 2,246 | stop |
| 1 O caldo | NVFP4 | Codici | 261506 | 261463 | 43 | 59 | 38 | 106,6 | 84,5 | 0,435 | 0,868 | 1,134 | stop |
| 1 O caldo | NVFP4 | Riepilogo | 262000 | 261564 | 436 | 144 | 64 | 276,4 | 73,8 | 1,614 | 2,685 | 3,728 | length |
| 2 M ripresa | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 11,4 | 16,3 | 3,397 | 5,556 | 7,021 | tool_calls |
| 2 M ripresa | INT8 | Correzione | 260900 | 260859 | 41 | 320 | 144 | 15,2 | 33,4 | 2,808 | 8,405 | 12,664 | length |
| 2 M ripresa | INT8 | Test | 261269 | 261219 | 50 | 113 | 31 | 45,9 | 55,6 | 1,134 | 1,689 | 3,365 | stop |
| 2 M ripresa | INT8 | Codici | 261424 | 261381 | 43 | 57 | 36 | 31,2 | 31,2 | 1,410 | 2,736 | 3,239 | stop |
| 2 M ripresa | INT8 | Riepilogo | 262000 | 261480 | 520 | 144 | 45 | 195,7 | 48,0 | 2,701 | 3,711 | 5,911 | length |
| 2 M ripresa | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 22,7 | 34,6 | 1,766 | 4,503 | 5,279 | tool_calls |
| 2 M ripresa | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 97 | 26,7 | 47,9 | 1,573 | 3,475 | 8,480 | length |
| 2 M ripresa | NVFP4 | Test | 261333 | 261283 | 50 | 117 | 41 | 70,9 | 71,2 | 0,794 | 1,371 | 2,654 | stop |
| 2 M ripresa | NVFP4 | Codici | 261492 | 261449 | 43 | 72 | 51 | 76,6 | 72,1 | 0,593 | 1,241 | 1,592 | stop |
| 2 M ripresa | NVFP4 | Riepilogo | 262000 | 261563 | 437 | 144 | 64 | 268,3 | 65,7 | 1,665 | 2,843 | 4,017 | length |
| 2 O caldo | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 63,2 | 50,6 | 0,546 | 2,705 | 3,237 | tool_calls |
| 2 O caldo | INT8 | Correzione | 260963 | 260922 | 41 | 302 | 98 | 54,0 | 49,6 | 0,785 | 2,434 | 7,084 | stop |
| 2 O caldo | INT8 | Test | 261313 | 261264 | 49 | 141 | 65 | 47,3 | 56,9 | 1,089 | 2,267 | 3,765 | stop |
| 2 O caldo | INT8 | Codici | 261496 | 261453 | 43 | 66 | 45 | 52,2 | 50,8 | 0,870 | 1,685 | 2,170 | stop |
| 2 O caldo | INT8 | Riepilogo | 262000 | 261561 | 439 | 144 | 46 | 173,7 | 50,5 | 2,573 | 3,449 | 5,628 | length |
| 2 O caldo | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 92,4 | 81,8 | 0,381 | 1,681 | 2,022 | tool_calls |
| 2 O caldo | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 127 | 113,8 | 79,3 | 0,393 | 1,937 | 4,619 | length |
| 2 O caldo | NVFP4 | Test | 261332 | 261282 | 50 | 133 | 43 | 131,7 | 92,0 | 0,411 | 0,799 | 2,049 | stop |
| 2 O caldo | NVFP4 | Codici | 261507 | 261464 | 43 | 80 | 59 | 105,2 | 93,1 | 0,437 | 1,064 | 1,297 | stop |
| 2 O caldo | NVFP4 | Riepilogo | 262000 | 261586 | 414 | 144 | 64 | 712,0 | 84,1 | 0,610 | 1,412 | 2,461 | length |
| 2 M caldo | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 60,9 | 49,0 | 0,580 | 1,283 | 1,784 | tool_calls |
| 2 M caldo | INT8 | Correzione | 260900 | 260859 | 41 | 320 | 46 | 62,9 | 56,3 | 0,687 | 1,357 | 6,577 | length |
| 2 M caldo | INT8 | Test | 261269 | 261219 | 50 | 180 | 63 | 60,2 | 65,8 | 0,867 | 1,863 | 3,797 | stop |
| 2 M caldo | INT8 | Codici | 261491 | 261448 | 43 | 87 | 66 | 41,0 | 37,3 | 1,091 | 3,022 | 3,619 | stop |
| 2 M caldo | INT8 | Riepilogo | 262000 | 261577 | 423 | 144 | 64 | 170,1 | 48,1 | 2,518 | 3,920 | 5,663 | length |
| 2 M caldo | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 124,7 | 93,6 | 0,291 | 1,444 | 1,746 | tool_calls |
| 2 M caldo | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 81 | 117,4 | 80,2 | 0,380 | 1,295 | 4,579 | length |
| 2 M caldo | NVFP4 | Test | 261333 | 261283 | 50 | 114 | 31 | 108,4 | 85,0 | 0,503 | 0,848 | 2,033 | stop |
| 2 M caldo | NVFP4 | Codici | 261489 | 261446 | 43 | 73 | 52 | 104,1 | 91,4 | 0,450 | 1,000 | 1,250 | stop |
| 2 M caldo | NVFP4 | Riepilogo | 262000 | 261561 | 439 | 144 | 44 | 437,6 | 76,6 | 1,033 | 1,727 | 3,107 | length |

</details>

**Correttezza.** Tutti i 12 cicli hanno chiamato lo strumento simulato sul percorso atteso e restituito i tre codici nell'ordine esatto. Il controllo della prima riga del riepilogo è riuscito 5 volte su 6 con INT8 e 4 su 6 con NVFP4. Sulla correzione il motore ha segnalato `finish_reason=length` in 2 cicli INT8 e in tutti e 6 i cicli NVFP4. Un'altra risposta INT8 ha prodotto 320 token con `stop`. I 320 token sono il limite ridotto del benchmark. Il profilo coding ordinario ne permette 32.768, incluso il ragionamento e nei limiti dello spazio disponibile.

Nel terzo turno il controllo testuale congiunto di due assert, casi attesi e sintassi del generatore è riuscito in 2 cicli INT8 e 3 NVFP4. Le espressioni regolari possono respingere codice equivalente o accettare errori. Nessun codice generato è stato eseguito. Le poche prove e le diverse lunghezze delle risposte consentono di confrontare le prestazioni, ma non stabiliscono se la precisione della KV abbia causato errori di codice.

#### Memoria, cache e I/O

| Risorsa | KV INT8 | KV NVFP4 |
|---|---:|---:|
| KV allocata in VRAM | 3.181.379.584 byte | 1.920.991.232 byte |
| Posti per esperti, serie 1 / 2 | 6.880 / 6.884 | 7.867 / 7.868 |
| Cache su disco | 3.156.004.864 byte | 1.904.267.264 byte |
| Avvio e controlli fino al servizio pronto (s), serie 1 / 2 | 32,868 / 31,637 | 32,891 / 32,827 |
| Lettura interna del prefisso (s), serie 1 / 2 | 1,1247 / 1,1238 | 0,7148 / 0,7134 |
| Letture del container a fine terzo ciclo (GiB), serie 1 / 2 | 86,11 / 89,11 | 57,55 / 53,98 |
| Letture aggiuntive per il registro integrale (GiB) | 133,42 | 97,83 |

Ogni ricreazione ha dato 260.768 token recuperati da disco al primo invio, 32 o 33 token nuovi, un solo ripristino e zero nuove scritture di conversazioni. Il ripristino è già incluso nel TTFT e nel totale. La KV più piccola ha liberato **1,17 GiB** e il server ha riservato più posti agli esperti. La VRAM totale è rimasta quasi piena. Entrambi i formati hanno toccato il limite di 1 GiB di swap del container, senza terminazioni per memoria esaurita.

Le letture sono il contatore `rbytes` del dispositivo dati di Docker (`8:64` in queste prove) in `/sys/fs/cgroup/io.stat`. I tre cicli includono il caricamento del modello. Per il registro integrale mostriamo la differenza fra i campioni prima del conteggio preliminare e dopo la risposta. Sono byte sul dispositivo virtuale, con possibili riletture. Non indicano le letture fisiche dell'SSD di Windows. Vedi [come interpretare i contatori](#letture-e-scritture-su-disco).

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

#### Ripetere il confronto KV

1. A servizio inattivo e cartella pulita, usa `git switch --detach 50b948d` per NVFP4 e `git switch --detach e5f1da9` per INT8. Verifica le immagini e i pesi secondo il README di quella revisione. `git diff e5f1da9 50b948d -- compose.yaml` mostra entrambe le modifiche. Gli ID sono consultabili anche dopo la chiusura del branch di prova.
2. Usa i volumi predefiniti distinti oppure imposta `BASALT_Q2K_KV_VOLUME` su un nuovo nome per ciascun formato. Segui [la preparazione](#preparare-il-prefisso-su-basalt) solo se manca lo stato. Per NVFP4 il nuovo volume ha ricevuto 260.769 token raw in 67,309 s e un solo token di uscita. Il primo campione a dimensione finale è arrivato altri 4,206 s dopo la POST. Per INT8 abbiamo riusato il prefisso sintetico già verificato. La preparazione iniziale INT8 da 109,845 s è storica e non fa parte delle misure abbinate.
3. Prima di ogni serie esegui il [ripristino](#ripristinare-su-basalt) con la soglia per nuove scritture tornata a 262.153. Controlla che il formato attivo in `/metrics` sia quello previsto. Esegui i tre cicli nell'ordine della tabella, ogni volta con cronologia client nuova. Non ricreare il servizio tra i tre cicli.
4. Alla fine della seconda serie usa il registro a tre codici (`$n = 2238`, `$pad = 2`) della prova Basalt in `git show 253cf48:README.md`. Verifica il conteggio con `/v1/messages/count_tokens`, poi usa `max_completion_tokens=144`, `reasoning_effort=low`, `reasoning_budget_tokens=48` e temperatura zero. Conferma 262.000 nuovi token, zero in cache. Infine ripeti le [misure brevi](#misure-brevi) con i due JSON del branch.
5. Il primo tentativo della seconda serie INT8 si è interrotto per un errore di trasporto durante la POST anonima del terzo turno del secondo ciclo. Il primo ciclo aveva richiesto 29,092 s e raggiunto 46,3 tok/s al quinto turno. Il secondo si era fermato dopo due richieste da 2,973 e 7,753 s. Abbiamo escluso la serie parziale e ripetuto tutta la serie dopo la ricreazione. Le POST senza chiave devono restituire 401 prima della misura autenticata. Al termine ripristina `main` e verifica che il servizio usi INT8 e il suo volume originario.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Revisioni per motore

### Come orientarsi

Per consultare tutte le revisioni serve un clone completo dei branch dei motori. I backup Git locali del PC di prova non servono. Il nome storico `prova/basalt-cache-262k` è stato usato sia per la cache del prompt (`43bb0ca`) sia per la persistenza su disco (`deb1be9`). Usa gli hash per distinguere le due prove.

In ogni branch il README e Compose in radice descrivono una sola configurazione. Le altre sono revisioni Git dello stesso motore. I codici nelle tabelle identificano i file della prova, inclusi i comandi e i limiti osservati. Lo stato locale dei container, le chiavi, le cache e i pesi rimangono separati da Git.

| Branch stabile | Profilo in radice | Revisione prima del riordino |
|---|---|---|
| `motore/basalt` | Q2_K convertito, KV int8, ripristino da disco | `3383ab0` |
| `motore/llama-cpp` | Q2_K originale, salvataggio e ripristino dello slot | `8ab650b` |
| `motore/tandem` | Q2_K statico, 17 strati di esperti su CPU, slot persistente | `5604f43` |
| `motore/magnitude` | Q2_K, 3 GiB per il motore, API e secret dedicati | `fd4ead3` |

Leggi una configurazione senza cambiare branch né toccare il servizio. Per esempio, per la replica di Tandem a 16k usa PowerShell dalla radice.

```powershell
git status --short --branch
git show 209c7e7:README.md
git show 209c7e7:compose.yaml
git diff 209c7e7 1481236 -- compose.yaml
```

Per ripetere una prova, consulta prima il README di quella revisione. A servizio inattivo e cartella pulita, ferma il solo servizio con `docker compose stop llm`, poi usa ad esempio `git switch --detach 209c7e7`. Verifica immagini, volumi, secret, hash e memoria come indicato in quella versione. I nomi `prova/...` nei documenti storici indicano i vecchi branch. Per nuove varianti crea un branch temporaneo dal commit scelto. Per tornare al profilo quotidiano salva il lavoro, arresta il servizio di prova, usa `git switch main` e segui il suo README. Il cambio di branch non sostituisce il container.

### Basalt

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `57f6bb5` | NVFP4 senza cache del prompt | 262.000 + 144 token, 341,81 s, pausa durante la generazione |
| `43bb0ca` | NVFP4 con cache del prompt | 158,05 s e 141,00 s su due letture integrali, istruzione finale diversa |
| `c7741d5`, `253cf48` | NVFP4, nove richieste aggiuntive e simulazione in cinque turni | 180,445 s dopo ricreazione senza stato persistente |
| `73c0fef`, `deb1be9` | NVFP4 con cache della conversazione su disco | 58,240 s dopo riavvio e 46,496 s a caldo |
| `0b98ff2` | Lettura diretta dei GGUF Q2_K | Formato respinto prima dell'inferenza, codice 2. Non avviare quel Compose |
| `11863ad`, `7b62457`, `3383ab0` | Conversione ufficiale, verifica e cinque turni Q2_K | 1.022 tensori verificati, 122 con arrotondamento. 26,850 s al ripristino e 19,085 s a caldo |
| `e5f1da9`, `50b948d` | Q2_K convertito con KV INT8 e NVFP4 | [60 turni a 262k](#confronto-diretto-fra-kv-int8-e-nvfp4), registro da 262.000 token nuovi e profili ordinari |

Il [confronto operativo](#confronto-operativo-a-262k) distingue i cicli con e senza ripristino e il ticket modificato. La procedura di conversione è nella sezione «Conversione locale di Qwen4 per Basalt» del README su `main` e `motore/basalt`. Il [controllo I/O](#basalt-q2_k-a-262k) usa la configurazione di `3383ab0`.

### llama.cpp

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `e9962c0`, `a636019` | Servizio iniziale e verifica delle API | Q2_K, 31,4 tok/s nella prima prova e 43,3 tok/s nella chat con prefisso riusato |
| `f46c5bb`, `fa7bd62` | Profili di chat e coding, registri a 16k, 128k e 262k | 41,32 tok/s e 1.037,13 s al primo token con 262.000 nuovi token |
| `4298be1`, `8ab650b` | Persistenza dello slot 0 | 260.768 token recuperati. Cinque turni in 26,763 s dopo riavvio e 22,958 s a caldo |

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

I [benchmark W1 e W4](#replica-del-benchmark-tandem) usano gli stessi file UD-Q4_K_XL e MTP Q8_0 della prova a 262k. Cambiano versione del server, finestra, parametri e carico. I [contatori di I/O](#letture-di-tandem) distinguono i byte letti dal motore da quelli del dispositivo virtuale.

### Magnitude

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `fa110a5` | Q2_K, chat, coding e recupero di un codice | Primo token a 4,90 s per il registro da 16.316 token |
| `9849664`, `e46bb95` | Input da 131.072 token con budget da 5,5 GiB, poi 4 GiB senza swap del container | Due stalli senza primo token. Il secondo tentativo è stato fermato dopo circa cinque minuti |
| `e2ea29b` | Budget da 2,5 GiB | Fermato alla stima di memoria prima di inviare la richiesta |
| `cb21d48`, `c475e9b`, `fd4ead3` | Budget da 3 GiB, VM standard | 128k riusciti, memoria esaurita sul registro da 262.000 token |
| `e3bd675`, `788f30b` | VM temporanea a 10 GiB | 262.000 + 144 token completati, primo token a 170,62 s e generazione a 9,49 tok/s |

Per Magnitude l'endpoint è `http://127.0.0.1:8080/inference/v1`. Non riutilizzare la chiave degli altri motori. Le prove con WSL maggiorato sono storiche. Il profilo attuale usa WSL standard.

### Chiusura delle prove

Durante lo sviluppo usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova. Per chiudere una campagna conserva i commit e le istruzioni nel branch del motore, aggiorna questo indice e i risultati, verifica il backup e la raggiungibilità dei commit. Un cambio di profilo in radice va deciso separatamente.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Prove con i GGUF Q2_K

Prove del 21 e 22 dicembre 2026, Windows 11 e Docker Desktop su WSL 2, Ryzen 5 3600, 16 GB DDR4 e RTX 5070 Ti da 16 GB. Le prove precedenti su llama.cpp e Basalt NVFP4 provengono dallo stesso PC.

**Dopo il ripristino dello stesso prefisso, llama.cpp ha completato cinque turni in 26,763 s e Tandem in 58,223 s.** Sull’ultimo turno, a parità di lunghezza di ingresso e di uscita, llama.cpp ha generato 41,59 tok/s e Tandem 25,15 tok/s. Tandem ha impiegato meno tempo nella prima lettura del prefisso.

[Confronto](#pesi-identici-e-stato-su-disco) · [Metodo](#metodo-a-pesi-invariati) · [Turni](#risultati-per-turno) · [Basalt convertito](#basalt-da-q2_k-con-conversione-parziale) · [Tabella dei tre profili](#confronto-operativo-a-262k) · [I 266 tok/s pubblicati](#perché-il-readme-di-tandem-riporta-266-toks-con-16-gb)

#### Pesi identici e stato su disco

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

### Metodo a pesi invariati

La coppia di controllo è `motore/llama-cpp` (build b13559) e `motore/tandem` (Tandem v0.7.3). I due container leggono **gli stessi tre file** del volume `qwen4-models`, in sola lettura. Totale 27.864.673.920 byte. SHA-256 ricalcolati sul volume. Richieste JSON e manifest identici. La prova non introduce una testa separata, un draft o un altro modello. Il pack Basalt convertito è un terzo caso, distinto dalla coppia.

```powershell
git diff --exit-code motore/llama-cpp motore/tandem -- SHA256SUMS chat.json coding-agent.json
$image = docker compose config --images
docker run --rm --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

Entrambi usano Docker Desktop e WSL standard, un client e uno slot, Flash Attention, 262.144 token, KV K/V `q8_0`, microbatch 128, batch 512, sei thread, due checkpoint, `--cache-ram 0`, template Jinja e salvataggio esplicito dello slot. Le build e la distribuzione CPU/GPU differiscono. llama.cpp sceglie la ripartizione con `--fit on --fit-target 1024`. Tandem usa `--n-cpu-moe 17 --spec-type none`. Il piano conferma che la ripartizione manuale esclude la cache automatica degli esperti. Quindi il risultato vale per il profilo statico, non per ogni strategia di Tandem.

Usa il README del branch per preparare i volumi e avviare il server. Per il confronto segui [Preparare la sessione](#preparare-la-sessione), [Preparare il prefisso](#preparare-il-prefisso) e [Turni di coding](#turni-di-coding). Su Tandem valgono i blocchi di llama.cpp, ma con il volume privato `qwen4-tandem-kv-073` e un nome nuovo. Sul PC della prova il file è `ci-260768-tandem-073-v1.bin`. Non sovrascriverlo. Per la ripresa ricrea il container e segui [Ripristinare lo slot](#ripristinare-lo-slot) con il nome del file della build attiva. Ripeti sullo stesso server il ripristino con la variante della frase finale. Non scambiare le cache fra motori.

Il ticket originale inizia con 260.800 token. Quello modificato ne ha 260.801. Per controllare l’identità del prefisso conserva `$refIds=$conta.tokens[0..260767]` prima della modifica e confronta gli ID dopo. Le chat usano temperatura zero, ragionamento high, limiti totali di 192, 320, 224, 192 e 144 token e budget di pensiero di 96, 128, 96, 80 e 48 token. Le risposte entrano nella cronologia in memoria. L’ultimo turno compensa la diversa lunghezza delle risposte con riempimento sintetico. La sequenza simula un solo file e non esegue codice. I tempi HTTP includono lo streaming. Il primo token può essere ragionamento. Per le misure con slot aggiungiamo il tempo esterno di ripristino una sola volta. I controlli delle credenziali, la preparazione dei messaggi e i conteggi sono esclusi.

### Risultati per turno

Tempi del client in secondi. Lettura e generazione dai contatori interni. I tempi delle singole POST escludono il ripristino esplicito. Le richieste autenticate hanno restituito 200 e il controllo della stessa POST senza chiave 401.

#### llama.cpp dopo la ricreazione

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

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

Per gli altri due cicli di llama.cpp vedi [i turni subito dopo il salvataggio](#llamacpp-subito-dopo-il-salvataggio) e [l’ultima frase modificata](#llamacpp-con-ultima-frase-modificata).

### Basalt da Q2_K con conversione parziale

Il commit `0b98ff2` verifica il rifiuto del formato GGUF da parte del binario 0.10.0. Il controllo preliminare `doctor` passa, ma il lettore del motore restituisce `bad magic`. La prova funzionante usa `motore/basalt`, commit del progetto Basalt `a4cfc94f798402d9895a55a68fdd3fafcc6ec429`. Per ripeterla, su quel branch segui la conversione nel README e i passaggi Basalt in [Cache persistente](#preparare-il-prefisso-su-basalt).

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

Per le letture del volume e del disco fisico su chat brevi consulta il [controllo I/O di Basalt](#basalt-q2_k-a-262k). Il [confronto a pack invariato](#confronto-diretto-fra-kv-int8-e-nvfp4) misura l'effetto del formato della cache.

### Confronto operativo a 262k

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

Il profilo Basalt viene confrontato per utilità sul PC, con le differenze descritte sopra. La sua preparazione è molto più breve e il ciclo a caldo è risultato il più veloce. Il divario dopo riavvio rispetto a llama.cpp è di 87 ms in una singola osservazione, insufficiente per stabilire una superiorità. Sono cambiate anche le lunghezze delle risposte. Sull’ultimo turno a parità di token prodotti, i token nuovi di ingresso sono rispettivamente 649, 391 e 431. Il profilo di Basalt usa la stessa richiesta iniziale di 260.800 token e ripristina gli stessi 260.768 token. Il risultato storico di Basalt NVFP4 da 58,240 s, nel [confronto precedente](#cache-persistente-e-coding), riguarda pesi differenti, KV NVFP4 e un altro regime di speculazione. Non si può attribuire l’intero miglioramento alla quantizzazione.

#### Basalt convertito dopo la ricreazione

Cinque richieste in **26,850 s** con 783 token prodotti. Dal secondo al quinto turno il server ha letto 565 token nuovi su 1.045.795 in 20,124 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 123 | 15,50 | 29,10 | 2,563 | 5,845 | 6,726 | `tool_calls` |
| Correzione | 260.963 | 260.922 | 41 | 320 | 22,00 | 43,00 | 1,955 | 4,345 | 9,635 | `length` |
| Test | 261.332 | 261.282 | 50 | 126 | 54,40 | 62,70 | 0,962 | 1,466 | 3,166 | `stop` |
| Codici | 261.500 | 261.457 | 43 | 70 | 51,20 | 57,50 | 0,875 | 1,626 | 2,093 | `stop` |
| Riepilogo | 262.000 | 261.569 | 431 | 144 | 204,10 | 49,90 | 2,157 | 3,071 | 5,230 | `length` |

#### Basalt convertito a caldo con ticket modificato

Cinque richieste in **19,080 s** con 787 token prodotti. Dal secondo al quinto turno il server ha letto 560 token nuovi su 1.045.770 in 15,958 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 123 | 42,70 | 58,70 | 0,808 | 2,652 | 3,122 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 286 | 74,30 | 59,10 | 0,580 | 1,433 | 5,621 | `stop` |
| Test | 261.298 | 261.249 | 49 | 168 | 59,80 | 64,20 | 0,859 | 1,929 | 3,671 | `stop` |
| Codici | 261.508 | 261.465 | 43 | 66 | 65,90 | 63,20 | 0,677 | 1,332 | 1,723 | `stop` |
| Riepilogo | 262.000 | 261.573 | 427 | 144 | 220,20 | 52,50 | 1,989 | 3,361 | 4,943 | `length` |

#### Basalt convertito a caldo con ticket originale

Cinque richieste in **19,085 s** con 835 token prodotti. Dal secondo al quinto turno il server ha letto 513 token nuovi su 1.045.845 in 16,289 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 123 | 44,60 | 63,70 | 0,754 | 2,318 | 2,796 | `tool_calls` |
| Correzione | 260.963 | 260.922 | 41 | 320 | 60,60 | 63,60 | 0,703 | 2,004 | 5,918 | `length` |
| Test | 261.332 | 261.282 | 50 | 176 | 66,20 | 71,90 | 0,796 | 1,499 | 3,435 | `stop` |
| Codici | 261.550 | 261.507 | 43 | 72 | 50,50 | 54,10 | 0,881 | 1,781 | 2,212 | `stop` |
| Riepilogo | 262.000 | 261.621 | 379 | 144 | 188,20 | 57,20 | 2,046 | 3,268 | 4,724 | `length` |

#### Basalt convertito dopo ricreazione con ticket modificato

Cinque richieste in **29,201 s** con 726 token prodotti. Dal secondo al quinto turno il server ha letto 619 token nuovi su 1.045.610 in 23,914 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 13,80 | 24,70 | 2,894 | 4,240 | 5,287 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 320 | 21,60 | 38,70 | 1,938 | 6,398 | 10,317 | `length` |
| Test | 261.268 | 261.219 | 49 | 132 | 62,20 | 65,00 | 0,824 | 1,430 | 3,055 | `stop` |
| Codici | 261.442 | 261.400 | 42 | 71 | 36,90 | 36,70 | 1,171 | 2,705 | 3,108 | `stop` |
| Riepilogo | 262.000 | 261.513 | 487 | 144 | 209,80 | 58,00 | 2,359 | 3,302 | 7,434 | `length` |

### Perché il README di Tandem riporta 266 tok/s con 16 GB

La [replica locale con Tandem v0.7.0 e i carichi ufficiali](#replica-del-benchmark-tandem) ha raggiunto 111,72 tok/s a 8k e 100,41 tok/s a 16k su W1. I risultati storici qui sotto usano la v0.7.3 con slot da 262.144.

La [riga della versione 0.7.0](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/README.md#qwen4-35b-a3b-by-card-and-ram) si riferisce davvero a una RTX 5070 Ti da 16 GB e **16 GB di RAM di sistema**. La riga da 64 GB riporta 274 tok/s. La sola quantità di RAM installata non spiega il divario con il nostro PC. I 266 sono token generati al secondo con Qwen4 UD-Q4_K_XL, testa MTP aggiornata, un utente e scelta greedy. Gli 11,6 s nell’ultima colonna misurano il primo token con un prompt da 16k. La tabella non pubblica 266 tok/s dopo un prompt di 262.000 token.

Gli autori separano nei [risultati dettagliati](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/docs/results.md) le domande brevi e le prove a contesto lungo. Con un utente, [W1](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w1_gsm8k.py#L46-L52) divide la somma dei token prodotti dopo il primo per la somma dei tempi tra primo e ultimo token. [W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py#L60-L80) misura separatamente le latenze su input lunghi. La riga riassuntiva non documenta tutti i parametri necessari a replicare esattamente il dato, tra cui la lunghezza esatta dei prompt usati per quei 266 tok/s.

Il confronto locale pertinente è il commit `6dbfa95` con UD-Q4_K_XL e testa separata. Il ramo Q2_K statico non usa MTP.

| Carico locale con Tandem 0.7.3 Q4 e MTP | Primo token | Generazione |
|---|---:|---:|
| Chat da 87 token | 5,56 s | 26,17 tok/s |
| Registro da 16.316 token | 16,67 s | 21,64 tok/s |
| Registro da 262.000 token | 259,25 s | 17,40 tok/s |

La prova locale teneva sempre uno slot da 262.144, anche per la chat. Il container aveva un limite di 6,5 GiB di RAM e 1 GiB di swap nella VM da 7,71 GiB. La macchina degli autori usava un i5-12400F, qui un Ryzen 5 3600. Secondo la [guida di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/docs/tuning.md) la cache KV sottrae VRAM a quella degli esperti. La disponibilità degli esperti, il numero di proposte MTP accettate, le letture da SSD e il carico sono quindi fattori da misurare. A finestra piena la nostra testa ha accettato 80 proposte su 124. Con WSL temporaneamente a 10 GiB la stessa prova è scesa a 16,64 tok/s. Il divario in generazione rimane anche sulla chat breve. Non abbiamo isolato una causa unica né riprodotto il dato pubblicato.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Cache persistente e coding

Per la prova con lo stesso pack Q2_K e due formati della cache KV vedi [i risultati di INT8 e NVFP4](#confronto-diretto-fra-kv-int8-e-nvfp4).

**Questa serie confronta llama.cpp Q2_K con Basalt NVFP4.** A finestra piena e con il prefisso già su disco, i cinque turni hanno richiesto 26,763 s e 58,240 s rispettivamente. Il [confronto dai medesimi GGUF Q2_K](#prove-con-i-gguf-q2_k) riporta i risultati di Tandem e di Basalt con la conversione ufficiale. Quest’ultimo ha richiesto 26,850 s. Le istruzioni per la sequenza di richieste sono comuni.

Prova locale con Qwen4-35B-A3B su RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM, Windows 11 e Docker Desktop su WSL 2 standard (7,71 GiB visibili). Un servizio per volta, un solo slot e accesso autenticato da localhost. Nessun nuovo download.

[Confronto con persistenza](#confronto-con-entrambi-i-motori-su-disco) · [Misure per turno](#misure-per-turno) · [Preparare Basalt](#preparare-il-prefisso-su-basalt) · [Ripristinare Basalt](#ripristinare-su-basalt) · [Preparare llama.cpp](#preparare-il-prefisso) · [Ripristinare llama.cpp](#ripristinare-lo-slot) · [Sessione di coding](#preparare-la-sessione)

### Confronto con entrambi i motori su disco

Revisioni `deb1be9` di Basalt e `8ab650b` di llama.cpp. Per scegliere la configurazione corretta vedi [l'indice](#revisioni-per-motore). Per le misure dei dispositivi vedi [Letture e scritture](#letture-e-scritture-su-disco). La prova Basalt aggiunge la persistenza alla versione 0.10.0 con NVFP4. Per llama.cpp usiamo la prova precedente della build b13559 con Q2_K, sullo stesso PC. Le configurazioni dei motori e i pesi hanno precisioni diverse. Le cifre descrivono le due soluzioni complete.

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

#### Prova del ripristino

- La prima preparazione Basalt di 260.768 token, con un token di uscita raw, ha richiesto 140,664 s. Il primo campione a dimensione finale è arrivato 4,064 s dopo la POST. A processo nuovo il server ha recuperato 260.767 token e ne ha elaborati 33 in più. Il ciclo è durato 64,652 s. Il volume di controllo è `qwen4-basalt-kv-0100`.
- Per compensare il token in meno osservato, abbiamo inviato al completamento raw del secondo volume **260.769** token dello stesso messaggio. I primi 260.768 ID sono identici a quelli del controllo. Il primo campione a dimensione finale è arrivato dopo 4,012 s dalla risposta. Il volume `qwen4-basalt-kv-0100-p260768` contiene 67 file da 1.904.267.264 byte complessivi, in una cartella 0700. Una scrittura diretta e nessuna lettura durante la preparazione. Le due fasi cambiano solo la soglia per nuovi salvataggi.
- Dopo la ricreazione, la prima chat ha restituito `usage.prompt_tokens=260800`, `timings.cache_n=usage.prompt_tokens_details.cached_tokens=260768` e `timings.prompt_n=32`. Le metriche hanno registrato un ripristino, 1.902.157.824 byte letti dal volume, 260.768 token recuperati e zero scritture. I turni successivi non hanno aumentato il numero di ripristini.
- Senza riavvio, abbiamo cambiato l’ultima frase del ticket. Il servizio ha riutilizzato 260.768 token su 260.801 in memoria. I cinque turni sono durati 52,373 s. Tornando al ticket originale sullo stesso processo abbiamo misurato 46,496 s. Il corrispondente riferimento di llama.cpp è il ciclo subito dopo il salvataggio. Il prefisso è già attivo in entrambi i casi, ma la storia dei processi è diversa.
- Dopo una nuova ricreazione abbiamo confermato il ripristino anche per il ticket cambiato. Lettura interna di 0,7134 s per 260.768 token, altri 33 token elaborati e 65,079 s totali. llama.cpp ha ripristinato esplicitamente lo slot sul servizio già avviato. I tempi di avvio sono esclusi in entrambi i casi.

#### Qualità, limiti e risorse

Tutti i cinque cicli aggiuntivi su Basalt hanno completato la chiamata simulata a `read_file`, recuperato esattamente i tre codici lontani e raggiunto 262.000 token di ingresso più 144 di uscita al turno finale. La prima riga del riepilogo è risultata esatta in quattro casi su cinque. Il ticket modificato sul processo già caldo ha mancato il formato. La risposta di correzione del ciclo principale ha raggiunto il limite di 320 token. Il controllo testuale non ha confermato la correzione dello zero in quel ciclo e in quello a caldo sul ticket originale. I controlli sugli assert del terzo turno hanno riconosciuto entrambi gli esiti e la sintassi del generatore nel ciclo principale. Non abbiamo eseguito il codice o strumenti. La correttezza complessiva della modifica rimane da verificare. I tempi riguardano turni brevi, con ragionamento `high`, temperatura zero e budget diversi dai massimi dei profili operativi.

Windows e WSL sono rimasti alle impostazioni standard. Sul ciclo principale il container ha usato circa 1 GiB di swap e Windows aveva 368 MiB di memoria ancora impegnabile al campionamento finale. Nessuna terminazione per esaurimento della memoria nei cicli completati. La risposta HTTP di salute durante un primo tentativo di riavvio è arrivata prima del caricamento. La richiesta a `/props` ha superato i 10 s e non abbiamo inviato chat in quel tentativo. Per la ripresa misurata abbiamo ricreato il servizio aspettando anche `loaded=true`. La stessa POST di ogni turno senza chiave ha restituito 401, quella autenticata 200. Abbiamo verificato revisione dell’immagine, firma Minisign del manifest di release, digest e SHA-256 del pack nel volume prima del caricamento.

### Confronto storico con Basalt senza persistenza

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

#### Che cosa ha funzionato

- Sul ramo `motore/llama-cpp` il file di stato contiene i 260.768 token del prefisso sintetico preparato **prima** di generare la conversazione. Il file misura 3.758.483.300 byte (3,50 GiB). Preparazione a 225,81 tok/s in 1.154,955 s e salvataggio in 3,554 s. Il server ha contato un token predetto con `n_predict=0`, ma ha salvato solo i token in ingresso. Anche il controllo preliminare da 992 token ha confermato il conteggio.
- Con `--cache-ram 0`, dopo ricreazione, il server ha letto dal volume gli stessi byte. La prima richiesta ha confermato `n_saved = n_restored = timings.cache_n = usage.prompt_tokens_details.cached_tokens = 260768` e `timings.prompt_n = 32`. L’origine del riuso è verificabile perché nessun altro prompt è stato elaborato dalla nuova istanza prima di quel turno.
- Cambiando solo l’ultima frase del ticket, i primi 260.768 ID sono rimasti identici. Il ripristino sul servizio già avviato ha richiesto 3,907 s. Il primo turno ha elaborato 33 token nuovi su 260.801. Il ciclo è durato 28,102 s incluso il ripristino. Modificare un file o un’istruzione dentro il prefisso può invalidarne una parte o costringere il motore ibrido a rileggerlo. Mantieni le parti variabili alla fine. Il file non è un salvataggio della cronologia del client.
- Tutti i cicli della serie storica hanno chiesto il file corretto, proposto una correzione che conserva lo zero, incluso istruzioni `assert` sui casi limite e recuperato i tre codici lontani. Verifica testuale, senza esecuzione di azioni o codice. Al terzo turno Basalt dopo ricreazione ha usato un iteratore invece di un’espressione generatrice. La prima riga del riepilogo finale ha superato il controllo esatto `0 -2 -1` nei due cicli llama.cpp con ticket originale. Lo ha fallito con ticket modificato e nei due cicli Basalt. Il controllo esatto non distingue da solo un problema di formato da un errore nei risultati.
- Il quinto turno di ciascuna sequenza ha usato 262.000 token di ingresso e 144 di uscita, terminando per lunghezza. Anche il secondo turno di Basalt dopo ricreazione e quello di llama.cpp con frase modificata hanno raggiunto il limite. Con Basalt il contatore di ragionamento può superare il budget richiesto, come nella prova a richiesta singola. Non è una validazione del lavoro autonomo su un intero progetto.

#### Limiti e sicurezza

La prima richiesta su Basalt ha restituito un flusso incompleto, 260.800 token registrati e zero generati. Il modello risultava scarico, senza `oom_kill` del container. La causa precisa rimane indeterminata. Il successivo invio ha caricato il modello e completato il ciclo. Per il confronto principale abbiamo ricreato il container e atteso che fosse pronto. Basalt ha raggiunto 1 GiB di swap e Windows ha avuto solo 556 MiB di memoria ancora impegnabile al termine del ciclo. A fine ripresa llama.cpp il valore era 1.096 MiB e il container usava circa 7,4 MiB di swap. Le misure sono singole osservazioni sul PC, non garanzie di stabilità.

La cache dello slot attivo e il file persistente hanno scopi diversi. `--cache-prompt` rende esplicito il riuso, già abilitato di default. `--ctx-checkpoints 2` conserva due checkpoint sul motore ibrido. `--cache-ram 0` evita la cache aggiuntiva in RAM. Nessun salvataggio automatico delle chat. L’[API nativa di llama.cpp](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/README.md#L1206-L1254) consente di salvare e caricare lo slot su richiesta. Il [recupero di un checkpoint](https://github.com/ggml-org/llama.cpp/blob/6a72ead8115d17ffe8d37bd32d49cd1135548f96/tools/server/server-context.cpp#L4186-L4233) può anche fallire e far ripartire il calcolo. Controlla i token effettivi. Le operazioni di salvataggio e ripristino senza chiave hanno restituito 401, il monitoraggio GET degli slot è disabilitato (501). La directory è 0700, il file della prova è stato ristretto a 0600. Nessuna cifratura del contenuto.

### Misure per turno

Tutti i tempi sono in secondi. Il primo token include il ragionamento. La colonna Testo o tool misura il primo contenuto visibile oppure l’inizio della chiamata a `read_file`. Le velocità sono quelle del server. Il client cronometra ciascuna POST autenticata fino a `[DONE]`. Le letture riguardano solo i token nuovi. Il quinto turno contiene parole di riempimento aggiunte in coda per compensare le diverse lunghezze delle conversazioni e raggiungere esattamente 262.000 token di input.

#### Basalt con ripristino da disco, ticket originale

Cinque richieste in **58,240 s** con 694 token prodotti. Dal secondo al quinto turno il server ha letto 654 token nuovi su 1.045.612 in 46,955 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 52 | 8,40 | 7,30 | 4,689 | 9,021 | 11,285 | `tool_calls` |
| Correzione | 260.892 | 260.851 | 41 | 320 | 11,20 | 14,70 | 3,919 | 14,085 | 24,516 | `length` |
| Test | 261.261 | 261.211 | 50 | 156 | 25,50 | 21,40 | 2,132 | 6,174 | 9,474 | `stop` |
| Codici | 261.459 | 261.416 | 43 | 22 | 27,80 | 12,60 | 1,877 | 1,877 | 3,332 | `stop` |
| Riepilogo | 262.000 | 261.480 | 520 | 144 | 152,50 | 21,30 | 3,741 | 5,822 | 9,633 | `length` |

#### Basalt con ripristino da disco, ticket modificato

Cinque richieste in **65,079 s** con 773 token prodotti. Dal secondo al quinto turno il server ha letto 574 token nuovi su 1.045.731 in 48,410 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 102 | 8,50 | 8,90 | 5,253 | 14,809 | 16,669 | `tool_calls` |
| Correzione | 260.943 | 260.902 | 41 | 296 | 9,70 | 16,40 | 4,537 | 10,465 | 22,508 | `stop` |
| Test | 261.287 | 261.238 | 49 | 172 | 24,30 | 19,80 | 2,169 | 6,244 | 10,902 | `stop` |
| Codici | 261.501 | 261.458 | 43 | 59 | 28,60 | 16,00 | 1,641 | 4,110 | 5,220 | `stop` |
| Riepilogo | 262.000 | 261.559 | 441 | 144 | 140,80 | 19,90 | 3,395 | 5,655 | 9,780 | `length` |

#### Basalt in memoria, ticket modificato

Cinque richieste in **52,373 s** con 827 token prodotti. Dal secondo al quinto turno il server ha letto 520 token nuovi su 1.045.859 in 44,609 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 123 | 27,10 | 16,90 | 1,348 | 6,785 | 7,764 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 27,70 | 18,70 | 1,580 | 6,975 | 18,800 | `length` |
| Test | 261.333 | 261.283 | 50 | 187 | 26,00 | 23,00 | 2,116 | 6,647 | 10,269 | `stop` |
| Codici | 261.562 | 261.519 | 43 | 53 | 23,30 | 14,50 | 1,984 | 4,520 | 5,530 | `stop` |
| Riepilogo | 262.000 | 261.614 | 386 | 144 | 126,60 | 19,00 | 3,384 | 5,793 | 10,010 | `length` |

#### Basalt in memoria, ritorno al ticket originale

Cinque richieste in **46,496 s** con 723 token prodotti. Dal secondo al quinto turno il server ha letto 625 token nuovi su 1.045.595 in 42,420 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 52 | 26,20 | 18,40 | 1,399 | 3,080 | 4,076 | `tool_calls` |
| Correzione | 260.892 | 260.851 | 41 | 317 | 30,30 | 19,00 | 1,707 | 8,047 | 18,269 | `stop` |
| Test | 261.257 | 261.208 | 49 | 147 | 30,20 | 22,70 | 2,231 | 5,197 | 8,319 | `stop` |
| Codici | 261.446 | 261.403 | 43 | 63 | 27,90 | 19,70 | 1,686 | 3,730 | 4,781 | `stop` |
| Riepilogo | 262.000 | 261.508 | 492 | 144 | 155,20 | 16,80 | 3,408 | 6,174 | 11,051 | `length` |

#### Basalt con ripristino del primo volume di controllo

Cinque richieste in **64,652 s** con 764 token prodotti. Dal secondo al quinto turno il server ha letto 584 token nuovi su 1.045.772 in 49,489 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.767 | 33 | 97 | 7,50 | 9,60 | 5,243 | 13,325 | 15,163 | `tool_calls` |
| Correzione | 260.937 | 260.896 | 41 | 320 | 11,30 | 16,50 | 3,825 | 10,987 | 23,230 | `length` |
| Test | 261.306 | 261.256 | 50 | 181 | 25,30 | 19,30 | 2,222 | 6,299 | 11,597 | `stop` |
| Codici | 261.529 | 261.486 | 43 | 22 | 22,50 | 11,90 | 2,398 | 2,398 | 3,783 | `stop` |
| Riepilogo | 262.000 | 261.550 | 450 | 144 | 141,10 | 17,10 | 3,526 | 6,184 | 10,879 | `length` |

#### llama.cpp dopo la ricreazione nel confronto storico

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

#### Basalt storico senza persistenza dopo la ricreazione

Cinque richieste in **180,445 s** con 832 token prodotti. Dal secondo al quinto turno il server ha letto 516 token nuovi su 1.045.809 in 47,267 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 0 | 260.800 | 97 | 2.168,60 | 8,00 | 121,525 | 131,212 | 133,178 | `tool_calls` |
| Correzione | 260.937 | 260.896 | 41 | 320 | 10,20 | 15,90 | 4,422 | 14,160 | 23,369 | `length` |
| Test | 261.306 | 261.256 | 50 | 218 | 25,40 | 24,90 | 2,324 | 6,418 | 10,320 | `stop` |
| Codici | 261.566 | 261.523 | 43 | 53 | 26,10 | 24,60 | 1,838 | 3,066 | 3,830 | `stop` |
| Riepilogo | 262.000 | 261.618 | 382 | 144 | 127,40 | 19,60 | 3,299 | 5,117 | 9,748 | `length` |

#### llama.cpp subito dopo il salvataggio

Cinque richieste in **22,958 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,222 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 15,83 | 36,67 | 2,157 | 3,194 | 3,736 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 57,45 | 39,76 | 0,828 | 2,098 | 6,242 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 67,62 | 41,09 | 0,932 | 0,932 | 3,162 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 51,47 | 39,13 | 0,965 | 1,806 | 2,302 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 165,46 | 41,02 | 4,022 | 5,194 | 7,516 | `length` |

#### llama.cpp con ultima frase modificata

Cinque richieste in **24,195 s** con 706 token prodotti. Dal secondo al quinto turno il server ha letto 641 token nuovi su 1.045.584 in 20,926 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 21,38 | 35,88 | 1,659 | 2,747 | 3,269 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 320 | 46,10 | 40,68 | 0,973 | 4,198 | 8,819 | `length` |
| Test | 261.269 | 261.219 | 50 | 104 | 75,43 | 41,86 | 0,751 | 1,499 | 3,217 | `stop` |
| Codici | 261.415 | 261.372 | 43 | 79 | 67,08 | 41,47 | 0,735 | 2,151 | 2,622 | `stop` |
| Riepilogo | 262.000 | 261.493 | 507 | 144 | 188,40 | 41,18 | 2,774 | 3,988 | 6,268 | `length` |

#### Basalt storico con ricaricamento nella prima richiesta

Cinque richieste in **220,196 s** con 740 token prodotti. Dal secondo al quinto turno il server ha letto 608 token nuovi su 1.045.730 in 48,915 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 0 | 260.800 | 90 | 2.049,90 | 7,10 | 158,625 | 168,353 | 171,281 | `tool_calls` |
| Correzione | 260.930 | 260.889 | 41 | 318 | 8,20 | 15,60 | 5,347 | 15,388 | 24,702 | `stop` |
| Test | 261.296 | 261.247 | 49 | 166 | 22,60 | 22,70 | 2,574 | 6,236 | 9,824 | `stop` |
| Codici | 261.504 | 261.461 | 43 | 22 | 22,40 | 12,70 | 2,496 | 2,496 | 3,689 | `stop` |
| Riepilogo | 262.000 | 261.525 | 475 | 144 | 136,10 | 18,40 | 3,828 | 6,144 | 10,700 | `length` |

### Riprodurre il confronto

Usa PowerShell 7.4 o successivo nella directory del repository. Sul ramo `motore/llama-cpp` il README (`git show 510acbe:README.md`) indica come creare il volume di stato. Per Basalt NVFP4 con persistenza usa il commit `deb1be9`. Per Q2_K convertito usa `main` o `motore/basalt` e segui il relativo README. Il volume di stato è `qwen4-basalt-kv-q2k-a4cfc94f` e la variabile dedicata è `BASALT_Q2K_KV_VOLUME`. Il confronto storico usa `253cf48`. I collegamenti al README si riferiscono al ramo attivo. Esegui `docker compose down` prima di passare all’altro ramo con la cartella di lavoro pulita, poi avvia il servizio come descritto nel suo README. Nessuna modifica di WSL. Non cancellare i volumi.

Il ripristino da disco richiede la stessa build, gli stessi pesi, lo stesso template e la stessa configurazione usati al salvataggio. Il volume llama.cpp è `qwen4-llamacpp-kv-b13559`. Basalt ha un volume distinto. Contiene token ricostruibili. Usa esclusivamente il materiale sintetico sotto. Avvia la prova su un servizio dedicato senza altri client. Evita richieste concorrenti tra preparazione e salvataggio.

#### Preparare la sessione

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

#### Preparare il prefisso su Basalt

Nella revisione `deb1be9` verifica i pesi e segui la sezione “Volume privato per la cache” nel README storico (`git show deb1be9:README.md`). Sulla macchina di prova il volume predefinito è già pronto. Per riusarlo passa al [ripristino](#ripristinare-su-basalt). Per ripetere da zero scegli prima un nome nuovo, per esempio con `$env:BASALT_KV_VOLUME = 'qwen4-basalt-kv-replica-01'`, poi crea il volume vuoto con i comandi del README. Mantieni quel valore per l’intero test.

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

#### Ripristinare su Basalt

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

#### Preparare il prefisso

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

#### Ripristinare lo slot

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

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Letture e scritture su disco

Controlli del 22 dicembre 2026 su Windows 11, Docker Desktop e WSL 2 standard, 16 GB di RAM e RTX 5070 Ti da 16 GB. Le sessioni di Basalt e Tandem hanno pesi, durata e input diversi. **Queste misure non stabiliscono quale motore legga meno dati a parità di lavoro.**

### Basalt Q2_K a 262k

Profilo `motore/basalt`, configurazione `3383ab0`. Pack convertito da 29.028.537.341 byte, cache KV int8, 262.152 token configurati e 262.144 utili. Controllo della chat sintetica di `chat.json` in streaming con statistiche di utilizzo. Due richieste autenticate nello stesso container, con una verifica HTTP 401 senza chiave prima di ciascuna. Modello `qwen4`. Entrambe le risposte hanno raggiunto la chiusura dello stream con `stop`.

| Intervallo | Input / riusati | Output | Durata | Letture del dispositivo del volume in WSL |
|---|---:|---:|---:|---:|
| Avvio e attesa prima della chat | Nessuna richiesta | Nessuno | 28,950 s fino alla verifica API | 28,96 GiB prima della prima POST |
| Prima chat, prefisso nuovo | 87 / 0 | 208 | 9,351 s | 4,30 GiB nell'intervallo osservato |
| Ripetizione a caldo | 87 / 83 | 152 | 1,457 s | 56,09 MiB |

La prima lettura del contatore è successiva al controllo API. Per la prima chat il secondo campione è stato preso alcuni minuti dopo, con una sola generazione completata e nessun riavvio. La differenza fra 35.702.272.000 e 31.090.413.568 byte è 4.611.858.432 byte. Include l'attività del container nell'intervallo. Non abbiamo misurato la velocità istantanea o il disco fisico durante la prima chat.

Per la ripetizione a caldo abbiamo campionato anche i dischi di Windows. Le durate del campionamento e della POST differiscono di pochi millisecondi. I byte di Windows comprendono le altre applicazioni e la virtualizzazione.

| Misura durante la ripetizione | Valore |
|---|---:|
| Incremento letture del volume WSL | 58.818.560 byte |
| Incremento scritture del container | 0 byte |
| Letture di Windows sul disco C: | 56,12 MiB su 5.252 operazioni |
| Scritture di Windows sul disco C: | 164 KiB |
| Attività del disco C: | circa 4% nell'intervallo di circa 1,48 s |
| Letture e scritture sul disco D: | 0 byte |
| Swap del container e terminazioni per esaurimento di memoria | 0 byte e 0 terminazioni al controllo finale |

Sono stati riusati 83 token su 87 e la seconda risposta era più corta. Questa singola ripetizione misura una chat breve con prefisso caldo. Non consente di prevedere l'attività sostenuta di un agente che legge file nuovi. I tempi al primo frammento e al primo testo non sono stati rilevati in questo controllo.

#### Da dove arrivano le letture

- I contatori di Basalt dopo la prima chat riportavano 820 esperti su disco su 10.240, pari a 1.047.920.640 byte di pesi fuori memoria. È una dimensione, distinta dai byte trasferiti cumulativamente.
- Il profilo usa `--ple-io direct` e `--ple-row-cache 32768`. La [configurazione di Basalt](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/docs/configuration/index.md#expert-cache-and-memory) prevede letture in blocchi da 4 KiB per le righe mancanti della tabella degli n-grammi. Dai contatori complessivi non si può dedurre quale parte appartenga alla tabella o agli esperti.
- La cache delle conversazioni su disco non ha registrato letture o scritture durante le due chat. La soglia ordinaria per i nuovi salvataggi è 262.153 token, oltre la finestra. Nel [test separato di ripristino](#confronto-operativo-a-262k) la cache ha invece letto 3.153.895.424 byte per 260.768 token. Nel ciclo lungo lo swap è arrivato a circa 1 GiB.

### Letture di Tandem

Per la [replica W1 e W4](#replica-del-benchmark-tandem) sono stati usati i GGUF Unsloth UD-Q4_K_XL e la testa MTP Q8_0. Se un esperto serve di nuovo dopo essere uscito dalle cache, i relativi pesi possono essere riletti. La [cache degli esperti di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/src/llama-moe-cache.cpp#L8427-L8596) tiene separati i conteggi della generazione dalle letture complessive del motore.

| Prova | Revisione | Letture del motore, prompt e generazione | Letture dal volume WSL | Letture di esperti in generazione |
|---|---|---:|---:|---:|
| W1, 200 domande, slot 8k | `1481236` | 609,6 GiB | 610,58 GiB | 150.739 |
| W1, 200 domande, slot 16k | `209c7e7` | 663,2 GiB | 664,36 GiB | 167.967 |

A 16k la somma delle durate delle richieste è 791,607 s. Il rapporto equivale a circa **858 MiB/s** o **3,32 GiB per domanda** per le letture del motore. Sono byte letti cumulativamente. La dimensione dei file non cresce di 663 GiB. La misura del disco fisico di Windows manca per entrambe le sessioni. A 16k lo swap finale era circa 258 MiB.

Con la v0.7.3 e gli stessi pesi a 262k (`6dbfa95`) Docker indicava circa 681 GB di letture cumulative del container a fine prova. Il punto iniziale del contatore non è disponibile. Questo totale non misura il solo costo della richiesta e non è direttamente confrontabile con W1. Le [misure a contesto pieno](#varianti-precedenti-a-finestra-piena) hanno un carico diverso.

### Come controllare le misure

Esegui questi comandi in PowerShell dalla radice del profilo attivo prima e dopo una richiesta autorizzata. Confronta solo campioni dello stesso container e dello stesso dispositivo. Gli identificativi di WSL possono cambiare dopo un riavvio.

```powershell
docker compose ps
docker compose exec -T llm cat /sys/fs/cgroup/io.stat /sys/fs/cgroup/memory.swap.current /sys/fs/cgroup/memory.events /sys/fs/cgroup/io.pressure
Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk |
    Select-Object Name, DiskReadBytesPersec, DiskWriteBytesPersec, DiskReadsPersec, PercentIdleTime, Timestamp_Sys100NS |
    Format-List
```

Per ciascun dispositivo sottrai i valori iniziali di `rbytes` e `wbytes` dai valori finali. Nel [cgroup Linux](https://docs.kernel.org/admin-guide/cgroup-v2.html#io) questi campi registrano separatamente letture e scritture. I contatori Windows della classe *RawData* sono cumulativi anche quando il nome termina in `Persec`. Sottrai i due campioni, poi dividi per 1.048.576 per i MiB o per 1.073.741.824 per i GiB. Evita di sommare le unità fisiche con la riga `_Total`. Per l'attività usa circa `100 × (1 − ΔPercentIdleTime / ΔTimestamp_Sys100NS)` sullo stesso disco.

Per Basalt controlla anche le metriche della cache all'indirizzo locale indicato nella [procedura di ripristino](#ripristinare-su-basalt). Registra solo i conteggi numerici. Non includere contenuti delle richieste, chiavi o log del servizio.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Replica del benchmark Tandem

**Il massimo aggregato locale su W1 è 111,72 tok/s a 8.192 token. A 16.384 abbiamo misurato 100,41 tok/s.** Entrambi i campioni hanno 197 risposte corrette su 200. Anche la singola risposta più veloce, 144,13 tok/s, è sotto i 266 dichiarati. Abbiamo replicato i carichi pubblici su Windows con Docker e WSL 2. Il motore ha accesso a meno RAM di quella installata sul PC.

| Carico | Finestra | Generazione | Primo token mediano | Corrette |
|---|---:|---:|---:|---:|
| W1 su 200 domande | 8.192 | 111,72 tok/s | 1,118 s | 197/200 |
| W1 su 200 domande | 16.384 | 100,41 tok/s | 1,166 s | 197/200 |
| W4 sul testo da 16k, primo turno | 16.384 | 69,37 tok/s | 13,63 s | 3/3 |
| W4 sul testo da 16k, primo turno | 20.480 | 63,36 tok/s | 15,57 s | 3/3 |
| W4 sullo stesso testo, secondo turno completo | 20.480 | 105,59 tok/s | 1,45 s | 3/3 |

W1 riporta la velocità aggregata. W4 riporta le mediane di tre posizioni, con 15.558–15.560 token reali al primo turno. I dettagli includono anche il secondo turno troncato a 16.384.

Vedi anche i [contatori di I/O](#letture-di-tandem) e la [prova a 262k](#perché-il-readme-di-tandem-riporta-266-toks-con-16-gb). Il comando `git diff --exit-code 209c7e7 6dbfa95 -- SHA256SUMS` conferma che i tre hash sono identici.

### Che cosa dichiara il progetto

La [tabella per GPU e RAM](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/README.md#qwen4-35b-a3b-by-card-and-ram) e il [post dell'autore](https://www.reddit.com/r/LocalLLaMA/comments/1ykm5ih/tandemcpp_v070_qwen435ba3b_udq4_k_xl_at_266_toks/) riportano **266 tok/s in generazione** e **11,6 s di attesa su una richiesta da 16k**. L'una misura il ritmo dei token dopo il primo, l'altra l'attesa iniziale su un testo lungo. La riga è riferita a un utente, greedy, primo avvio, RTX 5070 Ti da 16 GB, i5-12400F, DDR4 con 16 GB al boot e NVMe PCIe 4.0.

Il [protocollo pubblico](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/README.md) offre due carichi riproducibili. Il progetto non allega alla riga da 266 il comando completo, la dimensione del campione, la revisione del corpus o i risultati per domanda. Il [launcher](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem-run.py#L454-L529) sceglie 16.384 token per impostazione predefinita, [run_cell.py](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/run_cell.py#L30-L55) ne sceglie 8.192. Il testo da 16k nella colonna del primo token non determina la finestra della prova di generazione.

### Condizioni locali

- RTX 5070 Ti da 16 GB, driver 610.88, collegamento PCIe 4.0 ×16 sotto carico. Ryzen 5 3600, 2 × 8 GiB DDR4 a 2.666 MT/s. Windows 11 con Docker Desktop e WSL 2, kernel 6.18.58.1. La VM vede 7,71 GiB, il server ha 6,5 GiB e fino a 1 GiB di swap. Il confronto con 16 GB al boot ha quindi un limite materiale. Nessun aumento della RAM di WSL durante la replica.
- Sorgente [e3c76c5b](https://github.com/ewhacc/tandem.cpp/commit/e3c76c5b21c74beb215fbae27c4e229fa22587e4) corrispondente al tag v0.7.0. Compilazione CUDA 13.2.1 per sm_120. Immagine locale `local-ai/tandem-server:0.7.0-e3c76c5b-sm120`. Archivio controllato con SHA-256 nel Dockerfile, commit privo di firma verificata. La versione generica stampata dalla CLI è `1.1.1-dev` con commit `e3c76c5b`.
- [Unsloth UD-Q4_K_XL](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/UD-Q4_K_XL) e [testa MTP Q8_0 separata](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/MTP). SHA-256 dei tre file già disponibili nel volume verificati contro i metadati LFS. Il launcher conferma i nomi dei file. Non conosciamo gli hash effettivi della misurazione degli autori.
- Flag del launcher riprodotti in Compose, lettura lazy e verbosità 4 come in `run_cell.py`. Un solo slot, cache esperti automatica, embedding su GPU, testa con vocabolario da 100.000, fino a tre proposte, riduzione automatica, sampling del backend. KV predefinita e nessuna personalizzazione di contesto lungo. API limitata a localhost con chiave. Il client temporaneo condivide la rete del container e usa il loopback.
- Server ricreato prima della misura. Nessuna generazione preliminare. Controlli di salute, autenticazione, nome e slot separati. Le cache di Windows e Linux non sono state svuotate. Il controllo SHA legge i file. Il primo avvio è del processo e non certifica un disco freddo.

### Generazione W1

[W1](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w1_gsm8k.py) usa le prime 200 domande GSM8K, una alla volta, temperatura zero e massimo 2.048 token per risposta. Il [client](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/common.py) misura dal primo all'ultimo frammento di testo o ragionamento, con conteggi `usage` dello stream. La velocità aggregata è la somma dei token generati meno uno per risposta divisa per la somma dei tempi di generazione. La mediana del primo token segue l'indice `n // 2` del client. Il tempo totale somma la durata delle richieste, senza avvio del server. Il primo testo visibile non viene cronometrato separatamente. La correttezza è quella dell'estrattore numerico di GSM8K. Nessuno di questi risultati misura l'abilità di modificare un repository.

#### Slot da 16.384

Revisione `209c7e7`. Le righe intermedie sono prefissi dello stesso campione. Il picco è la risposta intera più veloce.

| Finestra | Domande | Corrette | Input | Output | Generazione s | tok/s W1 | Picco per domanda tok/s | TTFT mediano s | Totale s |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 16.384 | 1–40 | 39/40 | 4029 | 10.442 | 108,270 | 96,07 | 126,04 | 1,173 | 163,071 |
| 16.384 | 1–100 | 98/100 | 10.308 | 26.361 | 266,087 | 98,69 | 130,17 | 1,171 | 393,661 |
| 16.384 | 1–200 | 197/200 | 21.054 | 54.886 | 544,638 | 100,41 | 130,17 | 1,166 | 791,607 |

Il client ufficiale stampa **100,4 tok/s** con 54.686 token nel numeratore, dopo aver sottratto i 200 primi token dai 54.886 emessi. È il 37,75% di 266. Includendo l'attesa iniziale delle richieste si ottengono 69,33 tok/s. Una risposta ha raggiunto il limite. La prima domanda aveva 109 token di input e 120 di output, con 6,959 s di attesa e 22,46 tok/s. La più veloce è stata la n. 93 con 238 token in uscita. L'avvio da Compose fino al controllo dei modelli ha richiesto 41,815 s prima di W1.

#### Dove passa il tempo a 16k

Le [statistiche interne](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/src/llama-moe-cache.cpp#L8427-L8596) sono state raccolte alla chiusura del processo W1, prima della prova lunga. Il controllo della lunghezza del testo W4 ha usato solo il tokenizer.

- **VRAM**. Cache da 10.170,12 MiB su 20.400 MiB di esperti. Capacità 49,8%. Il ramo automatico `LLAMA_MOE_DRAFT_CUT=auto` ha ridotto di uno il massimo di tre proposte per verifica sotto il 50%. Delle 40.256 proposte effettive, 34.610 sono state accettate, pari all'85,97%.
- **Riutilizzo**. In generazione il 95,33% delle coppie token-esperto era già in VRAM. La copertura dei percorsi più frequenti supera la percentuale di esperti memorizzabili. Nella memoria degli esperti su CPU, da 3.209 MiB, il motore conta 632.981 hit e 167.967 letture in generazione. Avere molti hit non elimina i costi delle letture rimanenti.
- **I/O**. Il motore conta 663,2 GiB letti nella memoria degli esperti per prompt e generazione nel complesso. Il contatore di lettura del dispositivo del volume nel cgroup è cresciuto di 664,36 GiB durante W1. Sono letture cumulative della VM, non una misura dei byte fisicamente letti dalle celle NVMe. Lo swap finale del container era circa 258 MiB, senza OOM.
- **Interpretazione**. C'è evidenza di letture continue anche a finestra ridotta. Non abbiamo una misura equivalente sul PC dell'autore. Non è possibile attribuire tutti i secondi persi a WSL, SSD, CPU o MTP separatamente.

#### Slot da 8.192

Revisione `1481236`. Rispetto allo slot da 16.384 cambia solamente il parametro `-c` nel server. Stesso ordine delle domande, stesso client e stessi parametri di campionamento. Il numero di token effettivamente generati è diverso.

| Finestra | Domande | Corrette | Input | Output | Generazione s | tok/s W1 | Picco per domanda tok/s | TTFT mediano s | Totale s |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 8.192 | 1–40 | 39/40 | 4029 | 10.345 | 97,612 | 105,57 | 144,13 | 1,171 | 148,033 |
| 8.192 | 1–100 | 99/100 | 10.308 | 25.336 | 230,571 | 109,45 | 144,13 | 1,110 | 348,976 |
| 8.192 | 1–200 | 197/200 | 21.054 | 52.856 | 471,309 | 111,72 | 144,13 | 1,118 | 703,780 |

Il client ufficiale stampa **111,7 tok/s** con 52.656 token nel numeratore. A 8k la velocità aggregata è il 42,00% del dato dichiarato e supera quella a 16k dell'11,27%. Includendo le attese si ottengono 75,10 tok/s. Avvio separato di 42,129 s. Prima domanda da 109 token, 121 in uscita, primo frammento a 5,707 s e generazione a 27,62 tok/s. Picco alla domanda 36 su 152 token di uscita. Una risposta ha raggiunto il limite.

| Contatore del server dopo W1 | 8.192 | 16.384 |
|---|---:|---:|
| Capacità cache GPU su 20.400 MiB di esperti | 10.369,34 MiB | 10.170,12 MiB |
| Proposte MTP massime dopo la scelta automatica | 3 | 2 |
| Proposte accettate / generate | 37.310 / 46.207 | 34.610 / 40.256 |
| Percentuale accettata | 80,75% | 85,97% |
| Coppie token-esperto trovate in VRAM durante la generazione | 95,61% | 95,33% |
| Letture di esperti durante la generazione | 150.739 | 167.967 |
| GiB letti dal motore, prompt e generazione | 609,6 | 663,2 |
| GiB letti dal dispositivo del volume nel cgroup | 610,58 | 664,36 |
| Swap finale del container | 215 MiB | 258 MiB |
| Processi terminati per memoria esaurita | 0 | 0 |

Il passaggio a 8k ha liberato circa 199 MiB per gli esperti, portando la cache sopra la soglia del 50%. Ha ridotto le letture complessive e ha permesso al motore di proporre tre token alla volta. Il solo cambio di finestra non basta per avvicinare i 266 tok/s. Le due serie non isolano gli effetti di RAM, cache, accelerazione MTP o variazioni delle risposte.

Una prima esecuzione a 8k si è interrotta dopo 75 richieste. Sulle prime 40 aveva ottenuto 112,42 tok/s e 38/40. Dopo il riavvio di Docker e la nuova verifica dei pesi abbiamo ripetuto l'intero campione dal principio. Le tabelle contengono solo esecuzioni complete. Lo scarto fra i due tentativi sulle stesse 40 domande suggerisce cautela nel leggere piccoli vantaggi.

### Prompt lungo W4

[W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py) estrae testo da `docs/**/*.md` e `src/*.cpp` del tag in prova. SHA-256 del testo completo concatenato in UTF-8 `b9f23093c3535aba25beeec5ef86b4294925700b1f14a21cb12eabd0a57dfcdf`. Il programma stima quanti caratteri usare per ottenere 16.384 token, poi inserisce due parole. L'input effettivo varia e comprende il template. W4 cerca le parole anche nel ragionamento e calcola i tok/s col tempo dal primo frammento alla fine della richiesta. Questo criterio differisce leggermente da quello W1. T2 continua la conversazione di T1. Solo la prima richiesta della serie parte con un processo appena avviato.

#### W4 con slot da 16.384

| Profondità | Input T1 / T2 | Output T1 / T2 | TTFT T1 / T2 in s | Generazione T1 / T2 in tok/s | Parole ritrovate |
|---:|---:|---:|---:|---:|---:|
| 10% | 15560 / 16052 | 512 / 330 | 14,61 / 1,41 | 61,49 / 99,60 | 2/2 |
| 50% | 15558 / 16050 | 512 / 332 | 13,63 / 1,11 | 71,25 / 110,28 | 2/2 |
| 90% | 15560 / 16036 | 512 / 346 | 12,81 / 2,78 | 69,37 / 96,11 | 2/2 |

Avvio separato di 39,233 s. Primo token **14,61 s alla prima richiesta**, mediana **13,63 s** su tre posizioni, contro 11,6 s nella tabella degli autori. T2 mediano 1,41 s. Mediana della generazione T1 69,37 tok/s. Le sei parole sono state ritrovate. Ogni T2 si è fermato a 16.382 token totali. Le velocità di T2 qui coprono solo una risposta parziale rispetto al limite richiesto di 512 token. Swap finale 897 MiB, nessun OOM.

#### W4 con slot da 20.480 e stesse tre richieste iniziali

Revisione `e2e1a6d`. Il primo turno ha lo stesso testo e lo stesso numero di token di ingresso della prova a 16.384. La seconda richiesta include la risposta appena prodotta e può quindi avere una lunghezza diversa. Cambia solo `-c` nella configurazione Compose. Il client resta su `--lengths 16384`. Questa è una verifica con spazio per l'uscita e non un test con 20.480 token di testo in ingresso.

| Profondità | Input T1 / T2 | Output T1 / T2 | TTFT T1 / T2 in s | Generazione T1 / T2 in tok/s | Parole ritrovate |
|---:|---:|---:|---:|---:|---:|
| 10% | 15560 / 16052 | 512 / 512 | 16,88 / 1,27 | 63,36 / 107,46 | 2/2 |
| 50% | 15558 / 16050 | 512 / 512 | 15,57 / 1,45 | 63,33 / 105,59 | 2/2 |
| 90% | 15560 / 16029 | 512 / 512 | 15,43 / 2,26 | 66,95 / 94,43 | 2/2 |

Avvio separato di 40,585 s. Attesa alla prima richiesta 16,88 s. Mediane del primo token di 15,57 s e 1,45 s nei due turni. Le mediane di generazione sono **63,36 e 105,59 tok/s**. Tutte le sei risposte hanno raggiunto i 512 token e tutte le sei parole sono state riconosciute. Cache GPU per gli esperti di 10.070,51 MiB, 1.940 proposte accettate su 2.247, 69,1 GiB letti dal motore, 873 MiB di swap finali e nessun OOM.

### Ripetere le misure

Le tre revisioni sono nella cronologia di `motore/tandem`. La configurazione in radice usa altri pesi. Scegli il commit della prova seguendo [le istruzioni di riproduzione](#come-orientarsi). Ogni revisione contiene i file Compose, i due Dockerfile, le somme SHA-256 e i comandi PowerShell nel proprio README. Git non cambia il server in esecuzione. Per ogni sessione verifica i file e ricrea il container. Usa un processo appena avviato anche per W4, separatamente da W1. La cartella di lavoro deve essere pulita prima del cambio di branch.

| Misura | Commit | Impostazione |
|---|---|---|
| W1 con la finestra del programma di benchmark | `1481236` | 8.192 |
| W1 con il valore del launcher e W4 con secondo turno limitato | `209c7e7` | 16.384 |
| W4 con spazio per 512 token a ogni turno | `e2e1a6d` | 20.480 |

Tutte le sessioni complete hanno superato i controlli su `/health`, modello autenticato `qwen4`, slot verificato in `/props` e HTTP 401 alla POST senza chiave. La versione e gli hash identificano sorgente e pesi. Il progetto non pubblica informazioni sufficienti a certificare la corrispondenza esatta con la macchina degli autori.

### Cosa scegliere

Per il servizio di coding a 262.144 token resta consigliato [Basalt con conversione Q2_K](#scelta-attuale-per-il-coding-a-262k). I risultati di questa pagina riguardano il diverso modello quantizzato UD-Q4_K_XL con MTP su un benchmark breve e sul testo W4. I [dati dei cinque turni a finestra piena](#confronto-operativo-a-262k) misurano il caso d'uso quotidiano.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Metodo di misura

Per i numeri vedi [Risultati a confronto](#risultati-a-confronto). Un solo servizio Docker per volta. Ogni variante di questa serie mantiene lo slot da **262.144 token**. Una richiesta da 16.316 token misura la lettura di un input più corto nella stessa finestra. Usa i pesi e l’immagine indicati nel README della variante, verifica i relativi SHA-256 prima del caricamento e conserva le chiavi locali. I comandi qui sotto presuppongono che l’installazione locale sia già completa.

### Scegliere una configurazione

Le cinque configurazioni sono conservate per commit nei [branch dei motori](#revisioni-per-motore). I benchmark W1 e W4 hanno una [procedura dedicata](#ripetere-le-misure). Dalla radice del repository verifica di avere una cartella di lavoro pulita, ferma il servizio quando è inattivo e passa al ramo del test. `docker compose down` rimuove il container e la rete di progetto. I volumi esterni dei modelli rimangono disponibili. Non usare l’opzione `-v`.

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

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

## Altre misure per motore

[llama.cpp](#prime-prove-con-llamacpp) · [Tandem](#prime-prove-con-tandem) · [Magnitude](#prime-prove-con-magnitude)

Le note che seguono documentano le prime prove. Per il confronto finale usa la [tabella a 262k](#confronto-operativo-a-262k). I numeri dei passi e le variabili PowerShell fanno riferimento al README del motore indicato. Cambiare branch non aggiorna il servizio. Prima di ripetere una prova verifica il container, i volumi e la chiave del motore.

### Prime prove con llama.cpp

Profilo `motore/llama-cpp`, istruzioni conservate in `510acbe`.

#### Misure storiche dei profili chat e coding agent del 21 dicembre 2026

Queste misure precedono la configurazione della persistenza. Le richieste usavano i profili originali e il sorgente fittizio del passo 3. La chat era la prima richiesta dopo l'avvio. Ogni riga è una singola risposta con campionamento, senza seed fissato. I risultati possono variare. La velocità di lettura riguarda solo l'input nuovo, quella di generazione include il ragionamento. Il tempo è misurato dal client.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Chat | 87 (0) | 162 | 6,4 | 28,5 | 19,34 s |
| Richiesta di `read_file` | 262 (0) | 48 | 83,5 | 39,0 | 4,47 s |
| Risposta col sorgente simulato | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s |

Con llama.cpp `b13559-6a72ead81` e Q2_K la chat ha indicato le 11:30. L'agente ha chiesto il file corretto, proposto un ciclo che restituisce anche zero e fornito due assert validi. Ha aggiunto testo alla risposta benché fosse richiesto solo il codice. Il controllo è stato manuale, senza esecuzione. Il server ha separato il ragionamento dal testo finale. Verificati uno slot CUDA da 262.144 token, `/health`, `/v1/models` e HTTP 401 senza chiave.

Con un budget di prova ridotto a 32 token, il ragionamento ricontato con `/tokenize` è stato di 32 token e il risultato aritmetico era errato. Con i valori predefiniti la stessa domanda ha ricevuto il risultato corretto. Con `max_tokens: 8` il server ha restituito otto token, `finish_reason: length` e testo finale vuoto. Una richiesta in streaming si è chiusa con `[DONE]`. La prova verifica il meccanismo dei limiti senza generare 32.768 token. `/props` riporta `n_predict: -1` nei parametri generici del task. Controlla gli argomenti effettivi con `docker compose config` e i dati di utilizzo della risposta.

Il servizio usa `stop_grace_period: 90s` perché, dopo la compilazione di Tandem, il container precedente ha impiegato più di dieci secondi a fermarsi. Il volume esterno e la chiave sono rimasti intatti.

#### Misure iniziali su `a636019` prima dei profili

Il 21 dicembre 2026 il server `b13559-6a72ead81` ha caricato Q2_K con CUDA, uno slot da 262.144 token e nessun modello ausiliario. Verificati `/health`, elenco modelli, chat, streaming fino a `[DONE]` e rifiuto HTTP 401 della stessa POST senza chiave. Dopo le prove Docker indicava 4,58 GiB su 7,71 GiB per il container. Sulla scheda erano occupati 15.010 MiB totali, incluso il desktop, con 988 MiB liberi.

| Prova di chat | Input totale (in cache) | Output | Lettura input nuovo | Generazione | Tempo totale |
|---|---:|---:|---:|---:|---:|
| Prima richiesta dopo l'avvio | 36 (0) | 256 | 5,7 tok/s | 31,4 tok/s | 14,51 s |
| Tre frasi, [parametri Qwen per risposte dirette](https://huggingface.co/Qwen/Qwen4-35B-A3B#best-practices) | 45 (13) | 69 | 43,8 tok/s | 36,3 tok/s | 2,63 s |
| Stesso testo, `temperature: 0` | 45 (41) | 79 | 11,5 tok/s | 43,3 tok/s | 2,16 s |

Sono risposte singole. La prima ha raggiunto il limite di output e ha mescolato italiano e inglese. La seconda conteneva parole scorrette. La terza ha risposto in italiano in tre frasi complete. Il riuso del prompt cambia tra le prove, quindi i tempi non isolano l'effetto della temperatura. `prompt_per_second` considera solo i token elaborati da zero. `predicted_per_second` misura la generazione.

**Contesto lungo.** Il [confronto dei profili](#risultati-a-confronto) separa la prova in cinque turni con persistenza dalle misure precedenti con input interamente nuovo.

#### Da quali prove derivano le scelte

- [akynte, stesso Q2_K e stessa revisione](https://gist.github.com/akynte/4f252e4a9fa3e152f7351f19c6837fb8) ha misurato 36,8 token/s su RTX 4060 Laptop con 61 GiB di RAM e prompt breve, usando la CPU per parte degli esperti. Da qui il punto di partenza di 512 token per batch e 128 per microbatch.
- [AI Model Specs](https://stofy.org/measurements/qwen4-35b-a3b-rtx-5070-ti-16gb-ddr4) ha provato la 5070 Ti con un Ryzen 7 5700X3D, 32 GB di RAM e Windows nativo. A circa 120k token di input, sullo stesso GGUF IQ3_XXS, la cache degli esperti di llama.cpp ha aumentato la generazione da 50,1 a 56,2 token/s ma ha allungato l'attesa del primo token da 72 a 117 secondi. Strata ha riorganizzato lo stesso file e ottenuto 151,6 token/s con 36 secondi di attesa. Basalt ha raggiunto 177,4 token/s con altri pesi NVFP4 e DFlash 2.
- [tandem.cpp v0.7.0](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riporta 266 token/s contro 111 di Strata v0.2.30 con RTX 5070 Ti e 16 GB di RAM, i5-12400F, Unsloth UD-Q4_K_XL e predizione di più token (MTP). Nella prova separata con 16k token in ingresso, Strata ha risposto prima (4–7 secondi contro 11,6). Sono misure degli autori del fork. La [misura locale](#risultati-a-confronto) con Tandem 0.7.3 e 262.000 token nuovi è stata di 17,40 tok/s.

#### Selezione iniziale dei motori, prima dei test su Basalt Q2_K

L'ordine tiene conto di tracciabilità dei file, facilità di avvio in Docker e memoria disponibile. I risultati di velocità sopra dipendono anche da quantizzazione, prompt e metodo di generazione.

| Priorità | Motore | Vantaggio e limite su questo PC |
|---|---|---|
| 1 | [llama.cpp CUDA](https://github.com/ggml-org/llama.cpp/blob/master/docs/docker.md) | Un'immagine del progetto e GGUF dello stesso team. Si può provare la [cache automatica degli esperti](https://llama.app/docs/moe-cache) (`--moe-cache-fit`) con gli stessi file e misurare anche il tempo al primo token. |
| 2 | [tandem.cpp](https://github.com/ewhacc/tandem.cpp) | Il fork riusa gli esperti frequenti sulla GPU e può leggere il prompt strato per strato per ridurre gli accessi a SSD. È il candidato più vicino per hardware. Richiede verifica della build e della [memoria bloccata in WSL](https://docs.nvidia.com/cuda/wsl-user-guide/index.html#known-limitations-for-linux-cuda-applications). |
| 3 | [Strata](https://github.com/Niko1221/Strata/blob/main/docs/DOCKER.md) | Immagine Docker, prefetch degli esperti e possibilità di spostare parte della cache KV in RAM. La preparazione dei file può scaricare componenti aggiuntivi. Verificare anche quelli. |
| 4 | [ExLlamaV3 con TabbyAPI](https://github.com/theroyallab/tabbyAPI#docker) | Il [profilo Mia da 2,5 bit](https://github.com/MiaAI-Lab/Qwen4-35B-NVIDIA-GPUs-one-click-install#what-the-launcher-picks-for-your-gpu) stima 295k solo testo con cache a 4 bit. Servono pesi EXL3 e una prova effettiva di qualità e memoria a 262k. |
| 5 | [Basalt](https://github.com/jesdga95/basalt/blob/main/docs/models/qwen4-35b-a3b.md) | Profilo STQ da 3 bit per schede da 16 GB a 262.144 token. I risultati NVFP4 sopra riguardano un altro profilo. Richiede pesi dedicati e la verifica dei componenti per la generazione speculativa. |

[Ollama](https://ollama.com/library/qwen4) offre meno controllo sulla ripartizione degli esperti. I profili pubblicati per [SGLang](https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B) e [vLLM](https://recipes.vllm.ai/Qwen/Qwen4-35B-A3B) richiedono più memoria. La [ricetta DGX Spark di Mia](https://github.com/MiaAI-Lab/Qwen4-35B-FP8-DGX-Spark) presuppone 128 GB di memoria unificata.

### Prime prove con Tandem

Profilo `motore/tandem`, istruzioni conservate in `951d456`.

#### Risultati storici del 21 dicembre 2026

Il file `chat.json` è la prima richiesta dopo l'avvio. Seguono i due turni del coding agent (`coding-agent.json`) descritti al passo 4. Le misure usano Q2_K e uno slot da 262.144 token. Ogni riga è una chiamata, con campionamento e senza seed fissato. La velocità di lettura riguarda solo l'input nuovo. Quella di generazione include il ragionamento. I tempi sono misurati dal client.

| Motore e richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Tandem statico · chat | 87 (0) | 239 | 19,6 | 31,6 | 11,98 s |
| Tandem statico · richiesta di `read_file` | 262 (0) | 44 | 129,8 | 44,1 | 3,02 s |
| Tandem statico · correzione | 346 (305) | 244 | 89,3 | 45,5 | 5,81 s |
| llama.cpp b13559 · chat | 87 (0) | 162 | 6,4 | 28,5 | 19,34 s |
| llama.cpp b13559 · richiesta di `read_file` | 262 (0) | 48 | 83,5 | 39,0 | 4,47 s |
| llama.cpp b13559 · correzione | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s |

Con Tandem v0.7.3 `b0-24fcb784` il caricamento è durato 12,1 s. La chat ha indicato le 11:30 e l'agente ha richiesto il percorso corretto, proposto un ciclo che restituisce anche zero e fornito due assert validi. Controllo manuale su un esempio. Il codice non è stato eseguito. La differenza rispetto a llama.cpp `b13559-6a72ead81` è piccola rispetto alla variabilità possibile. I tempi dipendono anche dalla lunghezza della risposta e dallo stato della cache disco.

In un'altra richiesta di chat a modello caldo, con `temperature: 0`, 87 token in ingresso e 230 generati, abbiamo misurato 62,9 tok/s in lettura e 44,6 tok/s in generazione. Solo impostare il campionamento greedy si è quindi rivelato insufficiente per avvicinarsi ai numeri degli autori.

**Input lungo.** Con 16.316 token nuovi e 17 generati, Tandem ha letto 338,0 tok/s e generato 33,6 tok/s. Il primo frammento di risposta è arrivato dopo 48,32 s, il testo visibile dopo 48,60 s. Il modello ha recuperato esattamente il codice richiesto. Il test usa un testo sintetico ripetitivo a server caldo. Questo test iniziale è distinto dalla nuova misura a finestra piena. Per ripetere il controllo di recupero con il profilo chat, nella stessa finestra di PowerShell usa questi comandi. I tempi nella risposta sono quelli del server. Per la latenza del primo frammento usa un client in streaming.

```powershell
$request = Get-Content -Raw .\chat.json | ConvertFrom-Json
$line = "Il servizio di collaudo ha completato la verifica ordinaria senza segnalare anomalie.`n"
$request.messages[0].content = "Nel registro seguente cerca il codice della sola eccezione. Restituisci solo quel codice.`n" + $line * 427 + "Eccezione di rilascio, codice VELA-5931.`n" + $line * 428 + "Quale codice era indicato per l'eccezione di rilascio?"
$body = $request | ConvertTo-Json -Depth 8
$long = Invoke-RestMethod "$api/v1/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$long.choices[0].message.content
$long.usage
$long.timings
```

Verificati lo slot CUDA, `/health`, `/v1/models`, HTTP 401 senza chiave e lo streaming fino a `[DONE]`. Con un budget ridotto a 32 token, `/tokenize` ha ricontato 32 token di ragionamento e il modello ha sbagliato un calcolo risolto con i valori normali. Con `max_tokens: 8` ha restituito otto token e `finish_reason: length`. `/apply-template` ha confermato il valore predefinito `low` e un prompt diverso per `high`. `/props` mostra `n_predict: -1` nei parametri generici del task. I limiti sono nella riga di comando e nei JSON. La prova non ha generato un'intera risposta di 32.768 token.

#### Ripetizione e memoria di Windows

Al secondo avvio della stessa configurazione il modello si è caricato in 14,1 s. Chat e coding hanno restituito di nuovo i risultati previsti. In un caso il modello ha proposto anche una seconda implementazione, benché la richiesta ne prevedesse una. Il client deve verificare le modifiche.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo |
|---|---:|---:|---:|---:|---:|
| Chat | 87 (0) | 190 | 19,5 | 32,5 | 10,29 s |
| Richiesta di `read_file` | 262 (0) | 46 | 107,2 | 41,4 | 3,74 s |
| Correzione | 348 (307) | 297 | 78,5 | 43,8 | 7,32 s |

Con il modello caricato, Windows è arrivato al 97–98% del [limite di memoria impegnabile](https://learn.microsoft.com/en-us/troubleshoot/windows-client/performance/how-to-determine-the-appropriate-page-file-size-for-64-bit-versions-of-windows). Il margine rilevato è di circa 650–810 MiB, con circa 3,3 GiB di RAM fisica disponibile e file di paging automatico. Il margine può variare con gli altri programmi. Questo profilo trattiene il modello anche a riposo. Usa `docker compose stop llm` per liberare risorse e `docker compose start llm` per riavviarlo.

#### Cosa è cambiato tra le prove

- `9d6d8ca` usa la cache automatica degli esperti. Nel caricamento diagnostico la cache GPU è 6.847 MiB su 12.480 MiB. I buffer KV misurano 2.720 e 680 MiB. La chat genera 3,6 tok/s e la correzione 9,2 tok/s. Durante la correzione Docker riportava già 152 GB di letture cumulative del container, contro 21,9 GB dopo i test brevi con la ripartizione fissa. Il contatore non misura direttamente i byte fisici letti dall'SSD.
- `9aa7f48` riduce il microbatch e porta la cache a 7.360 MiB. Tandem rinuncia al blocco di RAM richiesto perché non riconosce la mappatura del primo tensore degli esperti. Solo verifica dell'avvio.
- `d66f0c0` privilegia gli esperti frequenti. La chat genera 3,8 tok/s e la correzione 7,6 tok/s.
- `afbd3e2` cambia solo la finestra della prima prova automatica. Con 16.384 token, la prima chat scende a 2,8 tok/s e la stessa richiesta a caldo con temperatura zero sale a 32,7 tok/s. Il server segnala ancora la mancata creazione del blocco di RAM degli esperti.
- `d37e0d1` disattiva `--lazy-mode` nella variante WSL. L'area di RAM si attiva, ma restano disponibili 3.725 posti su 4.203 necessari. Il primo turno chat genera 5,3 tok/s. Prova interrotta per la pressione sulla memoria di Windows durante il secondo turno di coding.
- Il commit `fa7bd62` contiene le misure del confronto con l'immagine ufficiale di llama.cpp. Rimane il riferimento se si vuole evitare un fork.

#### Come usa Qwen4 la RTX 5070 Ti del progetto Tandem

La [replica successiva dei benchmark ufficiali](#replica-del-benchmark-tandem) ha raggiunto 111,72 tok/s a 8k e 100,41 a 16k. I tentativi con i GGUF Q2_K non impiegano la testa MTP di quella configurazione.

Il [README degli autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riporta una 5070 Ti da 16 GB con 16 GB di RAM e i5-12400F, DDR4 e NVMe PCIe 4.0. Non c'è una riga specifica per 15 GB. Il server sul PC locale vede 15,9 GiB di VRAM totale, circa 15.011 MiB liberi nella verifica diagnostica e 7,7 GiB di RAM in WSL.

- La misura di **266 tok/s** è di Tandem v0.7.0. Un utente, partenza a freddo e generazione greedy. La colonna del tempo al primo token riporta **11,6 s** con un prompt da 16k. [I risultati storici](https://github.com/ewhacc/tandem.cpp/blob/main/docs/results.md) separano le misure di generazione breve da quelle con prompt lunghi.
- Il [registro del launcher](https://github.com/ewhacc/tandem.cpp/blob/main/tandem-run.py#L50-L72) sceglie `unsloth/Qwen4-35B-A3B-GGUF`, due file `UD-Q4_K_XL` (circa 33,7 GiB complessivi) e `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` (1,9 GiB). Gli autori raccomandano la testa aggiornata il 7 dicembre. Questi file non sono stati scaricati. Prima di usarli serve approvazione e verifica della provenienza e degli hash.
- La [guida ai parametri](https://github.com/ewhacc/tandem.cpp/blob/main/docs/tuning.md#what-tandem-server-adds) parte da uno slot e 16.384 token, con cache automatica per gli esperti. Con la testa separata aggiunge `--spec-type draft-mtp --spec-draft-sampling probabilistic --spec-draft-n-max 3 -bs` e colloca `token_embd.weight` su CUDA0. Usa `LLAMA_MTP_DRAFT_VOCAB=100000`, `LLAMA_MOE_DRAFT_CUT=auto` e `LLAMA_MOE_VRAM_FREQ=auto`. L'esempio con `-lm none` si riferisce a **64 GB di RAM**. Per 16 GB le regole del launcher mantengono `mmap` e aggiungono `--cache-ram 0`.

#### Verifica locale del solo piano

Nel commit `40ba02c` si verifica cosa sceglierebbe il launcher con i GGUF approvati. Usa l'immagine del passo 2 e il volume del passo 3. Questo comando non avvia il server né modifica Compose.

```powershell
$image = docker compose config --images
docker run --rm --pull never --network none --gpus all --read-only --cap-drop ALL --security-opt no-new-privileges:true -v qwen4-models:/models:ro $image --tandem-plan -m /models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf
```

Il piano della v0.7.3 locale è `-ngl 99 -c 16384 -cmoe --moe-cache-mib auto -np 1 --cache-ram 0`, con i file mappati e senza draft. Il commit del solo piano non include misure di velocità. Con 16.384 token totali una risposta da 32.768 token sarebbe impossibile. Il servizio su `motore/tandem` mantiene la finestra da 262.144 token.

### Prime prove con Magnitude

Profilo `motore/magnitude`, istruzioni conservate in `c874e4e`. Il modello e la chiave sono quelli del branch Magnitude. Per i comandi usa la sessione PowerShell dei passi 3 e 4 di quel README.

#### Quanto contesto regge con WSL alle impostazioni originali

**128k riusciti, 262k falliti.** Il 21 dicembre 2026 su `motore/magnitude` Magnitude 0.3.47 ha usato Qwen4 Q2_K con finestra da 262.144, budget di 3 GiB RAM e 14 GiB VRAM. Docker ha imposto al servizio 6,5 GiB di RAM, fino a 1 GiB di swap e una quota di 8 CPU. WSL disponeva di 7,71 GiB. La GPU è la 5070 Ti da 16 GB. Le righe seguenti sono misure singole in sequenza sul modello caldo. Ogni input è stato letto per intero senza cache.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 16.316 | 144 | 3.063,0 | 28,82 | 5,40 s | 8,05 s | 10,34 s | 3/3 |
| 131.072 | 144 | 2.261,9 | 10,30 | 58,88 s | 64,32 s | 72,61 s | 3/3 |

I tre codici sono comparsi esattamente nella prima riga nell'ordine corretto. Il limite di 144 token include il ragionamento e ha interrotto l'elenco successivo con `finish_reason=length`. La calibrazione iniziale da 1.088 token con caricamento del modello ha richiesto 60,03 s per il primo frammento, di cui 5,22 s misurati dal motore, e 64,52 s totali. Lettura a 214,4 tok/s e generazione di 144 token a 31,49 tok/s.

Il contatore locale ha poi verificato **262.000 token di input**. Il flusso si è chiuso dopo **41,05 s** senza primo token, dati di utilizzo o evento finale. Il container ha raggiunto 6,5 GiB, `memory.events` ha registrato `oom_kill 1` e Docker ha segnalato `OOMKilled=true` pur mostrando il servizio come sano. Non usare il tempo al guasto come TTFT. Non possiamo confermare quanti token abbia letto il modello prima del guasto.

**Uso pratico.** Una richiesta riuscita a 128k non garantisce stabilità per sessioni lunghe. Tieni il contesto più corto possibile e compatta la cronologia prima di avvicinarti a questa soglia. Usa i profili standard per il lavoro reale. A 262.000 token restano solo 144 token per tutta l'uscita. I tentativi con budget diversi sono archiviati come `9849664`, `e46bb95` e `e2ea29b`.

##### Confronto con 10 GiB temporanei per WSL

Per il confronto sullo stesso PC vedi `git show e3bd675:README.md` (commit `e3bd675`). Con il limite temporaneo della VM e 8,5 GiB di RAM più 1,5 GiB di swap per Docker, Magnitude ha completato entrambe le taglie. I budget interni, il modello e le richieste sono rimasti gli stessi.

| Input effettivo | Output | Lettura tok/s | Generazione tok/s | TTFT | Testo visibile | Totale | Codici |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 131.072 | 144 | 2.234,7 | 14,24 | 58,96 s | 62,87 s | 68,98 s | 3/3 |
| 262.000 | 144 | 1.541,4 | 9,49 | 170,62 s | 178,77 s | 185,70 s | 3/3 |

Con 262.000 token di input e 144 di output il server ha usato tutta la finestra, senza riutilizzare il prompt. Il TTFT è salito a 2,89 volte quello a 128k e la velocità di generazione è scesa del 33%. La prima riga è risultata corretta in entrambe le prove. Durante quella più lunga Windows è sceso a 246 MiB liberi in un campione. Queste sono misure singole. Per lavorare con un IDE aperto è prudente tenersi sotto 128k e compattare il contesto man mano. A fine prova abbiamo ripristinato il limite originale di WSL e il servizio di questo branch.

##### Verifica dopo il ripristino

Docker ha confermato il ritorno a circa 7,71 GiB nella VM. Servizio sano sul solo indirizzo di loopback, ID e finestra confermati, chat anonima HTTP 401 e autenticata HTTP 200. La chat con caricamento ha usato 87 token in ingresso e 231 in uscita, con lettura a 23,6 tok/s, generazione a 37,0 tok/s e 62,73 s complessivi. Risposta corretta. Ripetendo il test di coding, la correzione ha usato 351 token di input, di cui 311 in cache, e 418 di output. Lettura dei 40 nuovi token a 58,7 tok/s e generazione a 30,8 tok/s in 14,31 s complessivi. Il blocco proposto usava il valore predefinito di `next` e includeva test per zero e assenza di pari. Nessun codice generato è stato eseguito.

#### Dati storici del commit `fa110a5` sulla RTX 5070 Ti

Il 21 dicembre 2026 la macchina aveva un Ryzen 5 3600, 16 GiB DDR4 a 2666 MT/s, SSD NVMe, RTX 5070 Ti 16 GB e driver 610.88. Windows 11 Pro con Docker Desktop 4.103.0 e WSL 2 lasciava alla VM 7,71 GiB di RAM. Magnitude ha identificato `qwen4exp`, Q2_K, CUDA e 262.144 token. L'analisi di Magnitude stimava 180 esperti su 256 nella cache GPU. La tabella riporta invece **misure delle risposte HTTP**.

| Richiesta | Input (in cache) | Generati | Lettura tok/s | Generazione tok/s | Tempo totale |
|---|---:|---:|---:|---:|---:|
| Prima chat con compilazione e caricamento | 87 (0) | 204 | 20,9 | 37,2 | 253,32 s |
| Prima richiesta di `read_file` | 262 (0) | 87 | 39,2 | 27,2 | 14,03 s |
| Prima correzione | 389 (349) | 353 | 23,9 | 48,1 | 10,39 s |
| Chat a caldo | 87 (0) | 310 | 109,7 | 57,0 | 7,75 s |
| Recupero nel registro sintetico | 16.316 (0) | 17 | 3.534,2 | 30,6 | 5,42 s |
| Chat ripetuta a caldo | 87 (0) | 222 | 174,1 | 71,2 | 3,84 s |
| Seconda richiesta di `read_file` | 262 (0) | 50 | 169,8 | 42,1 | 2,88 s |
| Seconda correzione | 352 (312) | 321 | 45,2 | 50,5 | 7,33 s |

I [tempi di Magnitude](https://github.com/magnitudedev/magnitude/blob/174521b49471823fecfab06965fc6752ff6226dc/inference/engine/serving/src/chat.rs#L675-L702) contano solo l'input nuovo in lettura e i token successivi al primo in generazione. Il tempo totale è misurato dal client e include le attese. Il campionamento non ha un seed fissato. Le chat hanno indicato le 11:30 e l'agente ha richiesto il percorso corretto. Entrambe le correzioni gestivano lo zero e proponevano due assert corretti alla revisione manuale. Un esempio così piccolo non misura l'affidabilità su un intero progetto.

Verificati HTTP 401 senza chiave, risposta autenticata, streaming fino a `[DONE]` e arresto con `finish_reason: length` a 8 token. Con `thinking_budget_tokens: 32` il modello ha sbagliato un calcolo risolto con il profilo chat. La risposta distingue ragionamento e testo finale, ma non espone un conteggio separato dei token di ragionamento. Non sono stati verificati con una risposta completa i massimi di 8.192 e 32.768.

**Confronto.** Con gli stessi pesi e la stessa finestra, nella prova `f46c5bb` la chat ha generato 28,5 tok/s e la correzione 44,1. Su `0018dd4` la chat ha generato 31,6–32,5 tok/s e la correzione 43,8–45,5. Su `ad0c6f5` abbiamo osservato 42,0 e 43,6 tok/s. Campionamento, stato delle cache e testi prodotti sono variabili. I singoli risultati non costituiscono medie.

Sul registro sintetico qui sotto, a server già caricato, Magnitude ha restituito il primo frammento di testo o ragionamento dopo **4,90 s** e la risposta visibile dopo 5,42 s. Tandem a ripartizione fissa ha impiegato 48,32 e 48,60 s. Entrambi hanno restituito il codice esatto. Il testo ripetitivo favorisce il riuso e non rappresenta una base di codice reale. Il recupero su questo esempio non misura la qualità su 262.144 token. Per ripetere la verifica del contenuto nella stessa sessione PowerShell usa i comandi seguenti. Per misurare il primo frammento serve lo streaming.

```powershell
$request = Get-Content -Raw .\chat.json | ConvertFrom-Json
$line = "Il servizio di collaudo ha completato la verifica ordinaria senza segnalare anomalie.`n"
$request.messages[0].content = "Nel registro seguente cerca il codice della sola eccezione. Restituisci solo quel codice.`n" + $line * 427 + "Eccezione di rilascio, codice VELA-5931.`n" + $line * 428 + "Quale codice era indicato per l'eccezione di rilascio?"
$body = $request | ConvertTo-Json -Depth 8
$long = Invoke-RestMethod "$base/chat/completions" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
$long.choices[0].message.content
$long.usage
$long.timings
```

##### Uso della memoria e costo del risveglio

Windows ha raggiunto il **97–98% della memoria impegnabile**, con soli 575–943 MiB di margine durante alcune prove e 2,5–3,2 GiB di RAM fisica disponibile. Il [limite di memoria impegnabile](https://learn.microsoft.com/en-us/troubleshoot/windows-client/performance/how-to-determine-the-appropriate-page-file-size-for-64-bit-versions-of-windows) include il file di paging automatico. Non sono stati modificati i limiti di WSL o le impostazioni di Windows. Le richieste professionali lunghe e il multitasking richiedono cautela. Per questa ragione non è stata eseguita una richiesta a finestra quasi piena.

Il caricamento iniziale e quello dopo una pausa hanno un costo diverso. Con `modelIdleTimeoutMinutes: 3`, il modello è passato a `Unloaded` dopo l'inattività e il servizio è rimasto `healthy`. La VRAM totale occupata è scesa da 14.311 a 793 MiB, il margine di memoria impegnabile è risalito a 14.756 MiB. La chat successiva ha ricaricato il modello e ha risposto correttamente in **65,96 s complessivi**. Con 87 token nuovi e 187 generati il server ha misurato 18,1 tok/s in lettura e 27,9 in generazione. Tandem con sospensione ha impiegato 16,84 s complessivi nella stessa prova con 145 token generati. Una singola prova non garantisce il tempo di ricaricamento.

Per sessioni continuative di coding la lettura rapida del contesto rende Magnitude interessante. Per chat brevi separate da pause frequenti, considera il costo del risveglio. Un timeout del client di almeno due minuti dopo una pausa evita di interrompere il caricamento osservato. Per la prima compilazione usa il comando `models load` del passo 3 prima di inviare richieste.

##### Perché il risultato di Tandem su GitHub è diverso

I [266 tok/s degli autori](https://github.com/ewhacc/tandem.cpp#qwen4-35b-a3b-by-card-and-ram) riguardano Tandem v0.7.0 con i5-12400F, 16 GB di RAM, 5070 Ti da 16 GB, pesi Unsloth UD-Q4_K_XL, testa MTP separata e generazione greedy. La [guida](https://github.com/ewhacc/tandem.cpp/blob/main/docs/tuning.md) indica un contesto predefinito da 16.384 token. Gli 11,6 s di attesa su un prompt da 16k sono una misura distinta. Su questa macchina il server vede 7,7 GiB di RAM e i Q2_K verificati, senza MTP. In questa fase usavamo solo i Q2_K. La [replica successiva](#replica-del-benchmark-tandem) usa i pesi indicati dagli autori.

Con la cache automatica di Tandem la prima chat ha generato 3,6 tok/s a 262k e 2,8 tok/s nella prova di controllo a 16k. In un'altra prova il server non riusciva a sistemare tutti gli esperti tra GPU e RAM. La ripartizione fissa degli esperti di 17 strati sulla CPU ha ridotto le letture e migliorato i risultati. I dettagli sono nei rispettivi branch. Il divario con il test degli autori non è attribuibile con precisione ai singoli fattori.

[Indice](#esperimenti-con-qwen4) · [Guida del branch](README.md)

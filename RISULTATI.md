# Qwen4 sulla RTX 5070 Ti · Confronto locale

[Indice di tutte le prove](ESPERIMENTI.md) · [Letture e scritture su disco](IO.md) · [Metodi di misura](MISURE.md) · [Replica Tandem](TANDEM.md)

## Scelta attuale per il coding a 262k

**Basalt 0.10.0 con il pack locale ottenuto dai GGUF Q2_K** è il profilo consigliato su questa RTX 5070 Ti con 16 GB di RAM. È il profilo predefinito di `main` e quello del branch `motore/basalt`. La scelta privilegia la prima lettura del contesto, la rapidità dei turni successivi e la generazione a finestra piena.

Il prefisso ha richiesto circa 115 s per preparazione e salvataggio, contro 1.159 s con llama.cpp. Per i cinque turni a caldo abbiamo misurato 19,085 s contro 22,958 s. Nella ripresa dopo ricreazione la differenza di appena 87 ms è inconcludente. Le risposte avevano lunghezze diverse. La [prova dettagliata](Q2_K.md#confronto-operativo-a-262k) separa il pack convertito dai due motori che leggono direttamente i GGUF.

Limiti da considerare prima dell’uso quotidiano. La conversione ha arrotondato 122 tensori, il container ha usato circa 1 GiB di swap e il test sintetico non stabilisce la qualità di una modifica al codice su un progetto reale. Per conservare i GGUF invariati e usare la build ufficiale, il riferimento rimane `motore/llama-cpp`. Il precedente profilo base di `main` con llama.cpp è nel commit `bff8a97`.

La [replica dei 266 tok/s dichiarati da Tandem](TANDEM.md) con UD-Q4_K_XL e MTP ha dato **111,72 tok/s a 8k e 100,41 a 16k** sulle 200 domande W1. Sul testo W4 da circa 15.560 token il primo frammento a 16k ha richiesto 13,63 s di mediana. Queste prove sono escluse dalla classifica di coding a 262k.

## Confronto a pesi invariati

[Q2_K.md](Q2_K.md) confronta llama.cpp b13559 e Tandem 0.7.3 statico sui tre GGUF di ggml-org con SHA-256 identici. Cinque turni dopo ripristino in **26,763 s con llama.cpp e 58,223 s con Tandem**. Ultimo turno da 262.000 token di ingresso e 144 di uscita a 41,59 e 25,15 tok/s. Primo prefill da 260.768 token a 225,81 e 262,77 tok/s. Il caso Basalt NVFP4 qui sotto e le altre combinazioni di pesi misurano il profilo completo. La loro differenza non è attribuibile al solo motore.

## Basalt con la conversione ufficiale dei GGUF Q2_K

Il [confronto dei tre profili](Q2_K.md#confronto-operativo-a-262k) include la prova distinta con Basalt 0.10.0, ramo `motore/basalt`. Parte dagli stessi tre GGUF. Il pack da 29,03 GB ha 122 tensori con arrotondamenti e mantiene gli esperti quantizzati. Il controllo ufficiale ha convalidato 1.022 tensori, senza differenze rispetto alla conversione attesa. Il loader diretto su GGUF ha fallito prima dell’inferenza nel commit `0b98ff2`.

Con il pack convertito dopo riavvio, Basalt ha completato cinque turni in **26,850 s**, con 783 token di uscita. llama.cpp ha impiegato **26,763 s** con 566 token. A caldo Basalt ha impiegato 19,085 s. Nell’ultimo turno dopo il riavvio ha generato 144 token a 49,90 tok/s. Il container ha usato circa 1 GiB di swap. Le configurazioni differiscono per precisione, risposte e formato KV. Il ciclo originario di Basalt NVFP4 è riportato sotto separatamente.

## Confronto storico con Basalt NVFP4 in cinque turni a 262.144 token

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

Il [confronto della cache](CACHE.md) documenta le configurazioni `8ab650b` di llama.cpp e `deb1be9` di Basalt NVFP4, i tempi da client e le metriche da disco. Il [confronto precedente](CACHE.md#confronto-storico-con-basalt-senza-persistenza) usava `253cf48` senza persistenza. In quel caso Basalt richiedeva 180,445 s per ripartire dopo la ricreazione.

## Richieste singole e coding in due turni

**Basalt NVFP4 ha completato la prova da 262.144 token in 141,00 s.** llama.cpp ha generato quasi il doppio dei token al secondo, ma ha impiegato 1.037,13 s solo per arrivare al primo token. Per una richiesta nuova a finestra piena la lettura del prompt domina il tempo totale.

Windows 11, Docker Desktop 4.103.0 su WSL 2, Ryzen 5 3600, 16 GB di RAM DDR4, RTX 5070 Ti da 16 GB con driver 610.88 e SSD NVMe. Prove locali del 21 dicembre 2026 con Qwen4-35B-A3B già caricato. Sono esclusi download, compilazione, avvio del server e conteggio preliminare dei token.

[Generazione](#generazione-in-token-al-secondo) · [Primo token](#secondi-al-primo-token) · [Totale](#secondi-totali-per-richiesta) · [Lettura](#lettura-dei-token-nuovi-in-token-al-secondo) · [Primo testo](#secondi-al-primo-testo-visibile) · [Coding](#coding-in-due-turni) · [Misure complete](#misure-per-singola-richiesta) · [Come ripetere i test](MISURE.md)

## Come leggere i risultati

- Ogni cella indica una richiesta osservata. Tutte le metriche della stessa combinazione motore/carico provengono dalla stessa richiesta. Il grassetto evidenzia il risultato migliore in ciascuna colonna. La tabella confronta configurazioni complete con differenze di quantizzazione, cache e generazione speculativa.
- **Chat** usa lo stesso quesito sugli orari, con 87 token in ingresso. **Correzione** misura il secondo turno di coding, dopo la richiesta simulata di `read_file`. Il tempo complessivo dei due turni è indicato separatamente. La lunghezza delle risposte brevi è variabile.
- **16.316, 131.072 e 262.000** sono i token effettivi di ingresso del registro a tre codici. Tutti i registri hanno generato 144 token incluso il ragionamento, con zero token di input riutilizzati. Tutte e 15 le richieste hanno riportato correttamente i codici al 5%, 50% e 95% del testo. La spiegazione è stata troncata al limite. Il primo token può essere di ragionamento. La velocità di generazione esclude la lettura del prompt.
- **¹ Magnitude a 262.000** usa la prova precedente con limite WSL temporaneo di 10 GiB. Su WSL standard (7,71 GiB visibili), Magnitude aveva esaurito la memoria dopo 41,05 s senza primo token. Tutte le altre celle utilizzano WSL standard. Il limite corrente è rimasto invariato.

## Confronto sui cinque carichi

### Generazione in token al secondo

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | 22,10 | 16,90 | 15,00 | 21,30 | 20,90 |
| Magnitude Q2_K | 33,73 | 33,96 | 28,82 | 10,30 | 9,49¹ |
| Tandem Q4 + MTP | 26,17 | 30,60 | 21,64 | 18,94 | 17,40 |
| llama.cpp Q2_K | **42,77** | **45,54** | **45,39** | **43,48** | **41,32** |
| Tandem Q2_K statico | 31,83 | 42,84 | 43,24 | 36,25 | 27,26 |

### Secondi al primo token

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **2,55** | 3,89 | 14,06 | 71,85 | **134,37** |
| Magnitude Q2_K | 4,36 | 0,82 | **5,40** | **58,88** | 170,62¹ |
| Tandem Q4 + MTP | 5,56 | 1,21 | 16,67 | 114,07 | 259,25 |
| llama.cpp Q2_K | 5,63 | **0,47** | 66,37 | 516,31 | 1.037,13 |
| Tandem Q2_K statico | 5,14 | 0,59 | 59,74 | 517,53 | 1.047,54 |

### Secondi totali per richiesta

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **10,23** | 17,17 | 22,14 | 78,34 | **141,00** |
| Magnitude Q2_K | 11,30 | 16,02 | **10,34** | **72,61** | 185,70¹ |
| Tandem Q4 + MTP | 11,20 | 14,90 | 23,27 | 121,62 | 267,46 |
| llama.cpp Q2_K | 10,34 | 6,75 | 69,52 | 519,60 | 1.040,58 |
| Tandem Q2_K statico | 11,01 | **4,55** | 63,05 | 521,47 | 1.052,78 |

### Lettura dei token nuovi in token al secondo

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **39,10** | 11,40 | 1.204,40 | 1.864,80 | **1.957,00** |
| Magnitude Q2_K | 20,89 | 56,75 | **3.063,00** | **2.261,90** | 1.541,40¹ |
| Tandem Q4 + MTP | 15,86 | 33,42 | 980,27 | 1.149,62 | 1.011,30 |
| llama.cpp Q2_K | 15,54 | **88,82** | 245,92 | 253,89 | 252,65 |
| Tandem Q2_K statico | 16,99 | 72,52 | 273,25 | 253,29 | 250,14 |

### Secondi al primo testo visibile

| Motore | Chat | Correzione | 16.316 | 131.072 | 262.000 |
|---|---:|---:|---:|---:|---:|
| Basalt NVFP4 | **6,50** | 9,80 | 17,90 | 73,54 | **136,08** |
| Magnitude Q2_K | 9,36 | 10,76 | **8,05** | **64,32** | 178,77¹ |
| Tandem Q4 + MTP | 9,11 | 9,51 | 19,31 | 117,45 | 263,52 |
| llama.cpp Q2_K | 8,44 | 3,00 | 67,48 | 517,32 | 1.038,37 |
| Tandem Q2_K statico | 8,57 | **1,99** | 60,86 | 518,71 | 1.049,23 |

### Coding in due turni

| Motore | Richiesta file | Correzione | Somma HTTP | Token riusati nella correzione |
|---|---:|---:|---:|---:|
| Tandem Q2_K statico | 3,30 s | 4,55 s | 7,86 s | 300 su 341 |
| llama.cpp Q2_K | 2,60 s | 6,75 s | 9,34 s | 300 su 341 |
| Tandem Q4 + MTP | 6,15 s | 14,90 s | 21,05 s | 304 su 344 |
| Magnitude Q2_K | 5,73 s | 16,02 s | 21,76 s | 304 su 344 |
| Basalt NVFP4 | 7,81 s | 17,17 s | 24,98 s | 300 su 341 |

La somma è calcolata sui millisecondi originali. Comprende due richieste HTTP consecutive. Il client ha simulato il file in memoria. I cinque profili hanno chiesto il percorso corretto e proposto due assert sul caso con zero e sul caso privo di pari. Il controllo è stato manuale, senza esecuzione del codice. Le risposte hanno lunghezze diverse. Per esempio, Tandem Q2_K ha scritto 171 token nella correzione e Magnitude 515.

### Misure per singola richiesta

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

## Quali richieste sono state confrontate

- **llama.cpp b13559 e Tandem 0.7.3 Q2_K statico** hanno eseguito chat, coding e i tre registri in sequenza sullo stesso modello caricato per ciascun motore. I registri hanno raggiunto il limite di 144 token. Su entrambi i server lo slot era di 262.144 e il contatore `oom_kill` è rimasto a zero. Alla fine di Tandem statico Windows aveva solo 311 MiB di memoria ancora impegnabile. La stabilità in presenza di altre applicazioni resta incerta.
- **Tandem 0.7.3 Q4 con MTP** usa UD-Q4_K_XL e testa Q8_0. Le quattro nuove prove sono state abbinate alla richiesta storica da 262.000 con WSL standard. Le proposte accettate sui tre registri sono state 78/128, 74/135 e 80/124.
- **Magnitude 0.3.47** usa il profilo con budget RAM di 3 GiB e VRAM di 14 GiB. Il container standard è limitato a 6,5 GiB più 1 GiB di swap. Le latenze di chat e coding sono state misurate nuovamente in streaming. I tre registri sono quelli documentati nei commit `c475e9b` e `788f30b`. Il precedente picco di chat a caldo di 71,2 tok/s apparteneva a un’altra esecuzione con parametri di memoria differenti. La nuova chat da 33,73 tok/s dispone di tutti i tempi del client.
- **Basalt 0.10.0** usa la prima chat, la prima sessione di coding e i registri a tre codici di `c7741d5`. A 262.000 token è riportata la seconda lettura integrale, con una parola cambiata nell’istruzione finale. La prima, con l’istruzione identica agli altri motori, ha richiesto 142,38 s al primo token, 146,97 s al testo e 158,05 s in totale, a 8,8 tok/s di generazione. Entrambe sono più rapide nel totale rispetto agli altri profili provati.
- I confronti sono misure singole. Non stimano la qualità delle modifiche a un progetto reale né la velocità sostenuta su risposte lunghe. Nei test brevi tutte le chat hanno indicato le 11:30. Le richieste autenticate hanno completato lo streaming e le stesse POST anonime hanno restituito HTTP 401.

## Varianti precedenti a finestra piena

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

## Configurazioni e limiti di memoria

- **Basalt 0.10.0** con pack NVFP4 da 34,38 GB, KV NVFP4 e `--max-context 262152` per lasciare otto token al server. Con `--prompt-cache 2 --prompt-cache-every 0` il motore ha conservato lo stato nel passaggio dal ragionamento alla risposta. Il totale della prima richiesta è sceso da 341,81 a 158,05 s (−53,8%). Cambiando una parola alla fine del prompt, il motore ha elaborato di nuovo tutti i 262.000 token. Il picco di 20,9 tok/s resta una singola osservazione. Il container ha raggiunto 1 GiB di swap. La GPU teneva in cache 5.580 esperti su 10.240.
- **Tandem 0.7.3** con Unsloth UD-Q4_K_XL e testa separata `mtp-Qwen4-35B-A3B-Q8_0.gguf` (38,25 GB complessivi). Il batch automatico ha esaurito la memoria con entrambi i limiti WSL. Batch 8.192, microbatch 2.048 e lettura per strato hanno consentito di completare il test. Il motore ha accettato 80 proposte MTP su 124 in entrambe le misure. Aumentare la RAM di WSL ha fatto risparmiare solo 0,34 s in questa coppia di prove.
- **Magnitude 0.3.47** con ggml-org Q2_K da 27,9 GB. Con WSL standard il servizio ha esaurito la memoria dopo 41,05 s senza produrre il primo token. A 10 GiB ha completato il test, con un campione di appena 246 MiB liberi su Windows. La prova usava un percorso API dedicato `/inference/v1` e una chiave separata.
- **llama.cpp b13559** con ggml-org Q2_K usa il profilo `f46c5bb`. Rispetto al servizio base di `bff8a97` include il template Jinja e parametri espliciti del ragionamento e del campionamento. I risultati della nuova serie sono riportati sopra.

## Limiti per il coding agent

Le prove misurano il recupero di tre codici con un budget di ragionamento breve. Non dimostrano correttezza di modifiche al codice, velocità sostenuta su output lunghi o riuso del prefisso durante una conversazione estesa. Con 32.768 token riservati alla risposta, inclusi fino a 8.192 di ragionamento, restano **229.376 token** per tutto l’input formattato, compresi istruzioni, strumenti e cronologia.

## Basalt 0.10.0 NVFP4 sui carichi brevi e intermedi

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

## Misure storiche e varianti brevi

I motori usano Q2_K salvo indicazione diversa. Per Basalt il commit `43bb0ca` identifica la configurazione originale, ripresa senza modifiche a Compose per le nove misure aggiuntive in `c7741d5`. Per ripetere le misure consulta `git show 253cf48:README.md`.

### Correzione di codice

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

### Chat con lo stesso input di 87 token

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

### Registri sintetici con 16.316 e 131.072 token nuovi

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

### Controlli esclusi dalla classifica principale

- Con lo slot ridotto a 16.384 token, Tandem automatico ha generato 2,8 tok/s alla prima chat e 32,7 tok/s a temperatura zero a caldo (87 token di input, rispettivamente 147 e 208 generati). La correzione ha raggiunto 11,3 tok/s su 351 token di input e 362 generati (`afbd3e2`).
- Il piano Tandem a 16k (`40ba02c`) e il controllo dell’allocazione RAM (`9aa7f48`) non hanno prodotto misure API proprie. La variante senza caricamento su richiesta (`d37e0d1`) è stata fermata durante la correzione per pressione sulla memoria di Windows.
- Le prestazioni pubblicate da altri utenti e le stime su altri motori non entrano nelle classifiche locali.

## Archivio locale delle configurazioni

I quattro branch permanenti sono elencati in [ESPERIMENTI.md](ESPERIMENTI.md). Le singole prove sono raggiungibili per commit. Il bundle `prove-per-motore-20261222.bundle` preserva i nomi e i commit dei 13 branch di prova e di `main` prima dell'accorpamento. Il 22 dicembre 2026 la verifica ha confermato la corrispondenza di tutti i 14 riferimenti. I tre bundle precedenti, verificati nella stessa occasione, coprono le prime varianti. I bundle contengono la cronologia Git, con Compose, README, verifiche e parametri di ciascuna prova. Sono nella cartella locale `.git` e non vengono trasferiti con un normale clone. I modelli e le credenziali rimangono separati.

| Configurazione | Commit | Bundle locale |
|---|---|---|
| Basalt NVFP4 con cache del prompt, entrambe le richieste | `43bb0ca` | `prove-concluse-262k.bundle` |
| Basalt senza cache del prompt | `57f6bb5` | `prove-concluse-262k.bundle` |
| Tandem con batch limitato, WSL standard | `b39ae40` | `prove-concluse-262k.bundle` |
| Tandem con batch limitato, WSL a 10 GiB | `a7ebfbf` | `prove-concluse-262k.bundle` |
| Magnitude, WSL a 10 GiB | `788f30b` | `prove-concluse-262k.bundle` |
| Tandem con batch automatico, Magnitude con memoria insufficiente | `2c30063`, `9961e15`, `c475e9b` | `prove-non-riuscite-262k.bundle` |
| Prove precedenti di llama.cpp, Tandem e Magnitude | `a636019`, `f46c5bb`, `0018dd4`, `fa110a5` e altri | `prove-prima-di-262k.bundle` |

Nell'archivio `prove-concluse-262k.bundle` il vecchio nome `prova/basalt-cache-262k` corrisponde alla cache del prompt (`43bb0ca`). Nel bundle di chiusura lo stesso nome identifica la successiva prova con persistenza su disco (`deb1be9`). Distingui sempre le varianti tramite il commit.

Per controllare il backup e leggere le due configurazioni senza cambiare checkout né aggiornare Docker, usa PowerShell dalla radice del repository locale.

```powershell
git bundle verify .git/prove-per-motore-20261222.bundle
git bundle list-heads .git/prove-per-motore-20261222.bundle
git show 43bb0ca:compose.yaml
git show deb1be9:compose.yaml
```

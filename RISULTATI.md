# Qwen4 sulla RTX 5070 Ti · Risultati locali

**A 262.144 token il miglior tempo totale è stato 141,00 s con Basalt NVFP4.** Il primo testo leggibile è arrivato dopo 136,08 s. L’attesa del primo testo ha assorbito oltre il 95% del tempo. Nessuna configurazione ha dimostrato tempi di risposta interattivi in una sessione di coding a finestra piena.

Misure locali del 21 dicembre 2026 con Qwen4-35B-A3B, RTX 5070 Ti da 16 GB, driver 610.88, Ryzen 5 3600, 16 GB di RAM DDR4, SSD NVMe, Windows 11 e Docker Desktop 4.103.0. WSL 2 standard vedeva 7,71 GiB. La prova temporanea con limite a 10 GiB ne vedeva 9,71. Il limite standard è stato ripristinato.

## Classifica per motore

Ordine per miglior tempo totale misurato a finestra piena. Le tre colonne di velocità indicano i **massimi osservati in tok/s di generazione** per quel carico. I massimi e i tempi migliori possono provenire da richieste diverse. In chat e coding breve i tre motori usavano Q2_K. La colonna del coding misura la risposta con la correzione, escluso il turno precedente di richiesta del file.

| Posto a 262k | Motore | Totale a 262k | Generazione a 262k | Chat da 87 token | Correzione breve |
|---:|---|---:|---:|---:|---:|
| 1 | Basalt 0.10.0 | **141,00 s** | **20,9** | — | — |
| 2 | Magnitude 0.3.47 | 185,70 s¹ | 9,49¹ | **71,2** | **50,5** |
| 3 | Tandem 0.7.3 | 267,12 s¹ | 17,40 | 44,6 | 45,5 |
| — | llama.cpp b13559 | — | — | 28,5 | 44,1 |

¹ Limite WSL temporaneo di 10 GiB. Su WSL standard Tandem ha impiegato **267,46 s** e ha ottenuto il suo massimo di 17,40 tok/s. Magnitude ha esaurito la memoria. Il trattino indica che manca una misura comparabile. La chat diretta di llama.cpp da 45 token ha raggiunto 43,3 tok/s e usa un altro prompt.

## Tutte le richieste completate a finestra piena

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

## Cosa ha fatto la differenza

- **Basalt 0.10.0** con pack NVFP4 da 34,38 GB, KV NVFP4 e `--max-context 262152` per lasciare otto token al server. Con `--prompt-cache 2 --prompt-cache-every 0` il motore ha conservato lo stato nel passaggio dal ragionamento alla risposta. Il totale della prima richiesta è sceso da 341,81 a 158,05 s (−53,8%). Cambiando una parola alla fine del prompt, il motore ha elaborato di nuovo tutti i 262.000 token. Il picco di 20,9 tok/s resta una singola osservazione. Il container ha raggiunto 1 GiB di swap. La GPU teneva in cache 5.580 esperti su 10.240.
- **Tandem 0.7.3** con Unsloth UD-Q4_K_XL e testa separata `mtp-Qwen4-35B-A3B-Q8_0.gguf` (38,25 GB complessivi). Il batch automatico ha esaurito la memoria con entrambi i limiti WSL. Batch 8.192, microbatch 2.048 e lettura per strato hanno consentito di completare il test. Il motore ha accettato 80 proposte MTP su 124 in entrambe le misure. Aumentare la RAM di WSL ha fatto risparmiare solo 0,34 s in questa coppia di prove.
- **Magnitude 0.3.47** con ggml-org Q2_K da 27,9 GB. Con WSL standard il servizio ha esaurito la memoria dopo 41,05 s senza produrre il primo token. A 10 GiB ha completato il test, con un campione di appena 246 MiB liberi su Windows. La prova usava un percorso API dedicato `/inference/v1` e una chiave separata.
- **llama.cpp b13559** con ggml-org Q2_K è la [configurazione di riferimento](compose.yaml). Ha allocato lo slot da 262.144 token e superato le [prove di chat breve](README.md#risultato-sul-pc-di-riferimento). Manca una misura locale a finestra piena con questo motore.

## Limiti per il coding agent

Le prove misurano il recupero di tre codici con un budget di ragionamento breve. Non dimostrano correttezza di modifiche al codice, velocità sostenuta su output lunghi o riuso del prefisso durante una conversazione estesa. Con 32.768 token riservati alla risposta, inclusi fino a 8.192 di ragionamento, restano **229.376 token** per tutto l’input formattato, compresi istruzioni, strumenti e cronologia.

## Classifiche delle prove precedenti

### Correzione di codice su Q2_K

Ordine per velocità di generazione della correzione di `first_even`. L’input include il sorgente simulato e la cronologia della chiamata a `read_file`. I numeri tra parentesi indicano i token riusati. Le velocità di lettura riguardano solo i token nuovi. Tutte le configurazioni qui sotto avevano uno slot da 262.144 token. Le richieste ne hanno usati poche centinaia.

| Motore e configurazione | Input (in cache) | Output | Lettura tok/s | Generazione tok/s | Totale | Commit |
|---|---:|---:|---:|---:|---:|---|
| Magnitude a caldo | 352 (312) | 321 | 45,2 | **50,5** | 7,33 s | `fa110a5` |
| Tandem statico | 346 (305) | 244 | 89,3 | 45,5 | **5,81 s** | `0018dd4` |
| llama.cpp con ragionamento | 350 (309) | 407 | 52,0 | 44,1 | 10,01 s | `f46c5bb` |
| Tandem con sospensione | 348 (307) | 613 | 70,4 | 43,6 | 14,62 s | `ad0c6f5` |
| Magnitude con budget RAM 3 GiB | 351 (311) | 418 | 58,7 | 30,8 | 14,31 s | `c475e9b` |
| Tandem automatico | 347 (306) | 561 | 20,0 | 9,2 | 62,93 s | `9d6d8ca` |
| Tandem con cache per frequenza | 330 (289) | 204 | 16,8 | 7,6 | 29,29 s | `d66f0c0` |

La prima correzione di Magnitude ha raggiunto 48,1 tok/s. La seconda misura di Tandem statico ha raggiunto 43,8 tok/s. I tre motori più veloci hanno gestito correttamente lo zero nell’esempio e proposto due assert validi alla verifica manuale. llama.cpp ha aggiunto testo extra. Nessun codice proposto è stato eseguito. Il tempo totale dipende anche dalla lunghezza della risposta.

### Chat Q2_K con lo stesso input di 87 token

Ordine per miglior generazione osservata con ciascun profilo. Le cache, il campionamento e lo stato del modello variavano. Il tempo totale di una richiesta non è sempre disponibile.

| Motore e configurazione | Output | Lettura tok/s | Generazione tok/s | Totale | Commit |
|---|---:|---:|---:|---:|---|
| Magnitude a caldo | 222 | 174,1 | **71,2** | 3,84 s | `fa110a5` |
| Tandem statico a caldo, temperatura zero | 230 | 62,9 | 44,6 | — | `0018dd4` |
| Tandem al risveglio | 145 | 53,4 | 43,2 | 16,84 s | `ad0c6f5` |
| Magnitude con budget RAM 3 GiB, caricamento incluso | 231 | 23,6 | 37,0 | 62,73 s | `c475e9b` |
| llama.cpp con ragionamento | 162 | 6,4 | 28,5 | 19,34 s | `f46c5bb` |
| Tandem senza caricamento su richiesta | 173 | 4,8 | 5,3 | 50,34 s | `d37e0d1` |
| Tandem con cache per frequenza | 228 | 8,9 | 3,8 | 69,11 s | `d66f0c0` |
| Tandem automatico | 151 | 7,1 | 3,6 | 53,96 s | `9d6d8ca` |

Con il campionamento abituale Tandem statico ha generato 31,6–32,5 tok/s. Con sospensione attiva e modello già caricato ha raggiunto 42,0 tok/s. Le due chat a caldo di Magnitude hanno raggiunto 57,0 e 71,2 tok/s. Al risveglio Magnitude ha impiegato 65,96 s contro i 16,84 s di Tandem.

Nella [chat diretta di llama.cpp](README.md#risultato-sul-pc-di-riferimento) da 45 token, 41 in cache, il modello ha generato 79 token a **43,3 tok/s** con lettura a 11,5 tok/s e totale di 2,16 s. La prova iniziale da 36 token e 256 generati ha raggiunto 31,4 tok/s. I dettagli sono nel commit `a636019`.

### Registri sintetici con 16.316 e 131.072 token nuovi

| Motore Q2_K | Input | Output | Lettura tok/s | Generazione tok/s | Primo token | Totale | Commit |
|---|---:|---:|---:|---:|---:|---:|---|
| Magnitude, WSL 10 GiB | 131.072 | 144 | 2.234,7 | **14,24** | 58,96 s | **68,98 s** | `788f30b` |
| Magnitude, WSL standard | 131.072 | 144 | 2.261,9 | 10,30 | 58,88 s | 72,61 s | `c475e9b` |
| Magnitude, WSL standard | 16.316 | 144 | 3.063,0 | 28,82 | 5,40 s | 10,34 s | `c475e9b` |
| Magnitude, WSL 10 GiB, dopo le prove lunghe | 16.316 | 144 | 3.226,5 | 18,38 | 5,20 s | 12,99 s | `788f30b` |
| Magnitude, recupero di un codice | 16.316 | 17 | 3.534,2 | 30,6 | **4,90 s** | 5,42 s | `fa110a5` |
| Tandem statico, recupero di un codice | 16.316 | 17 | 338,0 | **33,6** | 48,32 s | — | `0018dd4` |

A 16.316 token il test da 17 token di risposta cercava un codice, quello da 144 ne cercava tre. Tutte le righe riportate hanno recuperato i codici richiesti. Prima del test da 131.072 token riuscito, due configurazioni Magnitude si erano bloccate senza generare il primo token (`9849664`, `e46bb95`). La configurazione da 2,5 GiB si era fermata alla stima di memoria (`e2ea29b`).

### Controlli esclusi dalla classifica principale

- Con lo slot ridotto a 16.384 token, Tandem automatico ha generato 2,8 tok/s alla prima chat e 32,7 tok/s a temperatura zero a caldo (87 token di input, rispettivamente 147 e 208 generati). La correzione ha raggiunto 11,3 tok/s su 351 token di input e 362 generati (`afbd3e2`).
- Il piano Tandem a 16k (`40ba02c`) e il controllo dell’allocazione RAM (`9aa7f48`) non hanno prodotto misure API proprie. La variante senza caricamento su richiesta (`d37e0d1`) è stata fermata durante la correzione per pressione sulla memoria di Windows.
- Le prestazioni pubblicate da altri utenti e le stime su altri motori non entrano nelle classifiche locali.

## Archivio locale delle configurazioni

Le prove sono state archiviate prima di eliminare i branch locali. I bundle contengono la cronologia Git, con Compose, README, verifiche e parametri di ciascuna prova. Sono nella cartella locale `.git` e non vengono trasferiti con un normale clone. I modelli e le credenziali rimangono separati.

| Configurazione | Commit | Bundle locale |
|---|---|---|
| Basalt con cache, entrambe le richieste | `43bb0ca` | `prove-concluse-262k.bundle` |
| Basalt senza cache del prompt | `57f6bb5` | `prove-concluse-262k.bundle` |
| Tandem con batch limitato, WSL standard | `b39ae40` | `prove-concluse-262k.bundle` |
| Tandem con batch limitato, WSL a 10 GiB | `a7ebfbf` | `prove-concluse-262k.bundle` |
| Magnitude, WSL a 10 GiB | `788f30b` | `prove-concluse-262k.bundle` |
| Tandem con batch automatico, Magnitude con memoria insufficiente | `2c30063`, `9961e15`, `c475e9b` | `prove-non-riuscite-262k.bundle` |
| Prove precedenti di llama.cpp, Tandem e Magnitude | `a636019`, `f46c5bb`, `0018dd4`, `fa110a5` e altri | `prove-prima-di-262k.bundle` |

Per consultare in PowerShell la configurazione Basalt archiviata, senza cambiare branch o toccare Docker, esegui dalla radice del repository i seguenti comandi. Il recupero da bundle locale aggiorna `FETCH_HEAD` senza ricreare il branch.

```powershell
git bundle verify .git/prove-concluse-262k.bundle
git bundle list-heads .git/prove-concluse-262k.bundle
git fetch --no-tags .git/prove-concluse-262k.bundle refs/heads/prova/basalt-cache-262k
git show FETCH_HEAD:README.md
git show FETCH_HEAD:compose.yaml
```

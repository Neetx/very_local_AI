# Tandem v0.7.0 e i 266 tok/s su Qwen4

**Il massimo aggregato locale su W1 è 111,72 tok/s a 8.192 token. A 16.384 abbiamo misurato 100,41 tok/s.** Entrambi i campioni hanno 197 risposte corrette su 200. Anche la singola risposta più veloce, 144,13 tok/s, è sotto i 266 dichiarati. Abbiamo replicato i carichi pubblici su Windows con Docker e WSL 2. Il motore ha accesso a meno RAM di quella installata sul PC.

| Carico | Finestra | Generazione | Primo token mediano | Corrette |
|---|---:|---:|---:|---:|
| W1 su 200 domande | 8.192 | 111,72 tok/s | 1,118 s | 197/200 |
| W1 su 200 domande | 16.384 | 100,41 tok/s | 1,166 s | 197/200 |
| W4 sul testo da 16k, primo turno | 16.384 | 69,37 tok/s | 13,63 s | 3/3 |
| W4 sul testo da 16k, primo turno | 20.480 | 63,36 tok/s | 15,57 s | 3/3 |
| W4 sullo stesso testo, secondo turno completo | 20.480 | 105,59 tok/s | 1,45 s | 3/3 |

W1 riporta la velocità aggregata. W4 riporta le mediane di tre posizioni, con 15.558–15.560 token reali al primo turno. I dettagli includono anche il secondo turno troncato a 16.384.

Vedi anche i [contatori di I/O](IO.md#tandem) e la [prova a 262k](Q2_K.md#perché-il-readme-di-tandem-riporta-266-toks-con-16-gb). Il comando `git diff --exit-code 209c7e7 6dbfa95 -- SHA256SUMS` conferma che i tre hash sono identici.

## Che cosa dichiara il progetto

La [tabella per GPU e RAM](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/README.md#qwen4-35b-a3b-by-card-and-ram) e il [post dell'autore](https://www.reddit.com/r/LocalLLaMA/comments/1ykm5ih/tandemcpp_v070_qwen435ba3b_udq4_k_xl_at_266_toks/) riportano **266 tok/s in generazione** e **11,6 s di attesa su una richiesta da 16k**. L'una misura il ritmo dei token dopo il primo, l'altra l'attesa iniziale su un testo lungo. La riga è riferita a un utente, greedy, primo avvio, RTX 5070 Ti da 16 GB, i5-12400F, DDR4 con 16 GB al boot e NVMe PCIe 4.0.

Il [protocollo pubblico](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/README.md) offre due carichi riproducibili. Il progetto non allega alla riga da 266 il comando completo, la dimensione del campione, la revisione del corpus o i risultati per domanda. Il [launcher](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem-run.py#L454-L529) sceglie 16.384 token per impostazione predefinita, [run_cell.py](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/run_cell.py#L30-L55) ne sceglie 8.192. Il testo da 16k nella colonna del primo token non determina la finestra della prova di generazione.

## Condizioni locali

- RTX 5070 Ti da 16 GB, driver 610.88, collegamento PCIe 4.0 ×16 sotto carico. Ryzen 5 3600, 2 × 8 GiB DDR4 a 2.666 MT/s. Windows 11 con Docker Desktop e WSL 2, kernel 6.18.58.1. La VM vede 7,71 GiB, il server ha 6,5 GiB e fino a 1 GiB di swap. Il confronto con 16 GB al boot ha quindi un limite materiale. Nessun aumento della RAM di WSL durante la replica.
- Sorgente [e3c76c5b](https://github.com/ewhacc/tandem.cpp/commit/e3c76c5b21c74beb215fbae27c4e229fa22587e4) corrispondente al tag v0.7.0. Compilazione CUDA 13.2.1 per sm_120. Immagine locale `local-ai/tandem-server:0.7.0-e3c76c5b-sm120`. Archivio controllato con SHA-256 nel Dockerfile, commit privo di firma verificata. La versione generica stampata dalla CLI è `1.1.1-dev` con commit `e3c76c5b`.
- [Unsloth UD-Q4_K_XL](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/UD-Q4_K_XL) e [testa MTP Q8_0 separata](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/MTP). SHA-256 dei tre file già disponibili nel volume verificati contro i metadati LFS. Il launcher conferma i nomi dei file. Non conosciamo gli hash effettivi della misurazione degli autori.
- Flag del launcher riprodotti in Compose, lettura lazy e verbosità 4 come in `run_cell.py`. Un solo slot, cache esperti automatica, embedding su GPU, testa con vocabolario da 100.000, fino a tre proposte, riduzione automatica, sampling del backend. KV predefinita e nessuna personalizzazione di contesto lungo. API limitata a localhost con chiave. Il client temporaneo condivide la rete del container e usa il loopback.
- Server ricreato prima della misura. Nessuna generazione preliminare. Controlli di salute, autenticazione, nome e slot separati. Le cache di Windows e Linux non sono state svuotate. Il controllo SHA legge i file. Il primo avvio è del processo e non certifica un disco freddo.

## Generazione W1

[W1](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w1_gsm8k.py) usa le prime 200 domande GSM8K, una alla volta, temperatura zero e massimo 2.048 token per risposta. Il [client](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/common.py) misura dal primo all'ultimo frammento di testo o ragionamento, con conteggi `usage` dello stream. La velocità aggregata è la somma dei token generati meno uno per risposta divisa per la somma dei tempi di generazione. La mediana del primo token segue l'indice `n // 2` del client. Il tempo totale somma la durata delle richieste, senza avvio del server. Il primo testo visibile non viene cronometrato separatamente. La correttezza è quella dell'estrattore numerico di GSM8K. Nessuno di questi risultati misura l'abilità di modificare un repository.

### Slot da 16.384

Revisione `209c7e7`. Le righe intermedie sono prefissi dello stesso campione. Il picco è la risposta intera più veloce.

| Finestra | Domande | Corrette | Input | Output | Generazione s | tok/s W1 | Picco per domanda tok/s | TTFT mediano s | Totale s |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 16.384 | 1–40 | 39/40 | 4029 | 10.442 | 108,270 | 96,07 | 126,04 | 1,173 | 163,071 |
| 16.384 | 1–100 | 98/100 | 10.308 | 26.361 | 266,087 | 98,69 | 130,17 | 1,171 | 393,661 |
| 16.384 | 1–200 | 197/200 | 21.054 | 54.886 | 544,638 | 100,41 | 130,17 | 1,166 | 791,607 |

Il client ufficiale stampa **100,4 tok/s** con 54.686 token nel numeratore, dopo aver sottratto i 200 primi token dai 54.886 emessi. È il 37,75% di 266. Includendo l'attesa iniziale delle richieste si ottengono 69,33 tok/s. Una risposta ha raggiunto il limite. La prima domanda aveva 109 token di input e 120 di output, con 6,959 s di attesa e 22,46 tok/s. La più veloce è stata la n. 93 con 238 token in uscita. L'avvio da Compose fino al controllo dei modelli ha richiesto 41,815 s prima di W1.

### Dove passa il tempo a 16k

Le [statistiche interne](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/src/llama-moe-cache.cpp#L8427-L8596) sono state raccolte alla chiusura del processo W1, prima della prova lunga. Il controllo della lunghezza del testo W4 ha usato solo il tokenizer.

- **VRAM**. Cache da 10.170,12 MiB su 20.400 MiB di esperti. Capacità 49,8%. Il ramo automatico `LLAMA_MOE_DRAFT_CUT=auto` ha ridotto di uno il massimo di tre proposte per verifica sotto il 50%. Delle 40.256 proposte effettive, 34.610 sono state accettate, pari all'85,97%.
- **Riutilizzo**. In generazione il 95,33% delle coppie token-esperto era già in VRAM. La copertura dei percorsi più frequenti supera la percentuale di esperti memorizzabili. Nella memoria degli esperti su CPU, da 3.209 MiB, il motore conta 632.981 hit e 167.967 letture in generazione. Avere molti hit non elimina i costi delle letture rimanenti.
- **I/O**. Il motore conta 663,2 GiB letti nella memoria degli esperti per prompt e generazione nel complesso. Il contatore di lettura del dispositivo del volume nel cgroup è cresciuto di 664,36 GiB durante W1. Sono letture cumulative della VM, non una misura dei byte fisicamente letti dalle celle NVMe. Lo swap finale del container era circa 258 MiB, senza OOM.
- **Interpretazione**. C'è evidenza di letture continue anche a finestra ridotta. Non abbiamo una misura equivalente sul PC dell'autore. Non è possibile attribuire tutti i secondi persi a WSL, SSD, CPU o MTP separatamente.

### Slot da 8.192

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

## Prompt lungo W4

[W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py) estrae testo da `docs/**/*.md` e `src/*.cpp` del tag in prova. SHA-256 del testo completo concatenato in UTF-8 `b9f23093c3535aba25beeec5ef86b4294925700b1f14a21cb12eabd0a57dfcdf`. Il programma stima quanti caratteri usare per ottenere 16.384 token, poi inserisce due parole. L'input effettivo varia e comprende il template. W4 cerca le parole anche nel ragionamento e calcola i tok/s col tempo dal primo frammento alla fine della richiesta. Questo criterio differisce leggermente da quello W1. T2 continua la conversazione di T1. Solo la prima richiesta della serie parte con un processo appena avviato.

### W4 con slot da 16.384

| Profondità | Input T1 / T2 | Output T1 / T2 | TTFT T1 / T2 in s | Generazione T1 / T2 in tok/s | Parole ritrovate |
|---:|---:|---:|---:|---:|---:|
| 10% | 15560 / 16052 | 512 / 330 | 14,61 / 1,41 | 61,49 / 99,60 | 2/2 |
| 50% | 15558 / 16050 | 512 / 332 | 13,63 / 1,11 | 71,25 / 110,28 | 2/2 |
| 90% | 15560 / 16036 | 512 / 346 | 12,81 / 2,78 | 69,37 / 96,11 | 2/2 |

Avvio separato di 39,233 s. Primo token **14,61 s alla prima richiesta**, mediana **13,63 s** su tre posizioni, contro 11,6 s nella tabella degli autori. T2 mediano 1,41 s. Mediana della generazione T1 69,37 tok/s. Le sei parole sono state ritrovate. Ogni T2 si è fermato a 16.382 token totali. Le velocità di T2 qui coprono solo una risposta parziale rispetto al limite richiesto di 512 token. Swap finale 897 MiB, nessun OOM.

### W4 con slot da 20.480 e stesse tre richieste iniziali

Revisione `e2e1a6d`. Il primo turno ha lo stesso testo e lo stesso numero di token di ingresso della prova a 16.384. La seconda richiesta include la risposta appena prodotta e può quindi avere una lunghezza diversa. Cambia solo `-c` nella configurazione Compose. Il client resta su `--lengths 16384`. Questa è una verifica con spazio per l'uscita e non un test con 20.480 token di testo in ingresso.

| Profondità | Input T1 / T2 | Output T1 / T2 | TTFT T1 / T2 in s | Generazione T1 / T2 in tok/s | Parole ritrovate |
|---:|---:|---:|---:|---:|---:|
| 10% | 15560 / 16052 | 512 / 512 | 16,88 / 1,27 | 63,36 / 107,46 | 2/2 |
| 50% | 15558 / 16050 | 512 / 512 | 15,57 / 1,45 | 63,33 / 105,59 | 2/2 |
| 90% | 15560 / 16029 | 512 / 512 | 15,43 / 2,26 | 66,95 / 94,43 | 2/2 |

Avvio separato di 40,585 s. Attesa alla prima richiesta 16,88 s. Mediane del primo token di 15,57 s e 1,45 s nei due turni. Le mediane di generazione sono **63,36 e 105,59 tok/s**. Tutte le sei risposte hanno raggiunto i 512 token e tutte le sei parole sono state riconosciute. Cache GPU per gli esperti di 10.070,51 MiB, 1.940 proposte accettate su 2.247, 69,1 GiB letti dal motore, 873 MiB di swap finali e nessun OOM.

## Ripetere le misure

Le tre revisioni sono nella cronologia di `motore/tandem`. La configurazione in radice usa altri pesi. Scegli il commit della prova seguendo [le istruzioni di riproduzione](ESPERIMENTI.md#come-orientarsi). Ogni revisione contiene i file Compose, i due Dockerfile, le somme SHA-256 e i comandi PowerShell nel proprio README. Git non cambia il server in esecuzione. Per ogni sessione verifica i file e ricrea il container. Usa un processo appena avviato anche per W4, separatamente da W1. La cartella di lavoro deve essere pulita prima del cambio di branch.

| Misura | Commit | Impostazione |
|---|---|---|
| W1 con la finestra del programma di benchmark | `1481236` | 8.192 |
| W1 con il valore del launcher e W4 con secondo turno limitato | `209c7e7` | 16.384 |
| W4 con spazio per 512 token a ogni turno | `e2e1a6d` | 20.480 |

Tutte le sessioni complete hanno superato i controlli su `/health`, modello autenticato `qwen4`, slot verificato in `/props` e HTTP 401 alla POST senza chiave. La versione e gli hash identificano sorgente e pesi. Il progetto non pubblica informazioni sufficienti a certificare la corrispondenza esatta con la macchina degli autori.

## Cosa scegliere

Per il servizio di coding a 262.144 token resta consigliato [Basalt con conversione Q2_K](RISULTATI.md#scelta-attuale-per-il-coding-a-262k). I risultati di questa pagina riguardano il diverso modello quantizzato UD-Q4_K_XL con MTP su un benchmark breve e sul testo W4. I [dati dei cinque turni a finestra piena](Q2_K.md#confronto-operativo-a-262k) misurano il caso d'uso quotidiano.

# Tandem v0.7.0 e i 266 tok/s su Qwen4

**Con uno slot da 16.384 abbiamo ottenuto 100,41 tok/s su W1, 197 risposte corrette su 200.** Il massimo per una domanda è 130,17 tok/s. Il dato pubblicato di 266 tok/s non è stato raggiunto sul nostro PC Windows con Docker e WSL 2.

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

Branch `prova/tandem-070-mtp-w1-16k`. Le righe intermedie sono prefissi dello stesso campione. Il picco è la risposta intera più veloce.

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

## Prompt lungo W4

[W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py) estrae testo da `docs/**/*.md` e `src/*.cpp` del tag in prova. SHA-256 del testo completo concatenato in UTF-8 `b9f23093c3535aba25beeec5ef86b4294925700b1f14a21cb12eabd0a57dfcdf`. Il programma stima quanti caratteri usare per ottenere 16.384 token, poi inserisce due parole. L'input effettivo varia e comprende il template. W4 cerca le parole anche nel ragionamento e calcola i tok/s col tempo dal primo frammento alla fine della richiesta. Questo criterio differisce leggermente da quello W1. T2 continua la conversazione di T1. Solo la prima richiesta della serie parte con un processo appena avviato.

### W4 con slot da 16.384

| Profondità | Input T1 / T2 | Output T1 / T2 | TTFT T1 / T2 in s | Generazione T1 / T2 in tok/s | Parole ritrovate |
|---:|---:|---:|---:|---:|---:|
| 10% | 15560 / 16052 | 512 / 330 | 14,61 / 1,41 | 61,49 / 99,60 | 2/2 |
| 50% | 15558 / 16050 | 512 / 332 | 13,63 / 1,11 | 71,25 / 110,28 | 2/2 |
| 90% | 15560 / 16036 | 512 / 346 | 12,81 / 2,78 | 69,37 / 96,11 | 2/2 |

Avvio separato di 39,233 s. Primo token **14,61 s alla prima richiesta**, mediana **13,63 s** su tre posizioni, contro 11,6 s nella tabella degli autori. T2 mediano 1,41 s. Mediana della generazione T1 69,37 tok/s. Le sei parole sono state ritrovate. Ogni T2 si è fermato a 16.382 token totali. Le velocità di T2 qui coprono solo una risposta parziale rispetto al limite richiesto di 512 token. Swap finale 897 MiB, nessun OOM.

## Cosa scegliere

Per il servizio di coding a 262.144 token resta consigliato [Basalt con conversione Q2_K](RISULTATI.md#scelta-attuale-per-il-coding-a-262k). I risultati di questa pagina riguardano il diverso modello quantizzato UD-Q4_K_XL con MTP su un benchmark breve e sul testo W4. I [dati dei cinque turni a finestra piena](Q2_K.md#confronto-operativo-a-262k) misurano il caso d'uso quotidiano.

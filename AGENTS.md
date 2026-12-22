# Istruzioni per gli agenti

## Branch e contratto di misura

- Questo ramo `prova/tandem-070-mtp-w1-8k` è dedicato al benchmark Tandem v0.7.0. Eccezione autorizzata alla finestra normale di 262.144 token. Usa uno slot da 8.192. Esegui solo W1 in questo branch. La sola differenza nella configurazione rispetto a `prova/tandem-070-mtp-w1-16k` è la finestra predefinita del programma `run_cell.py`. Per W4 consulta il test a 16k. Per il servizio di coding a 262k torna a `prova/basalt-q2k-conversione-262k`. Vedi [risultati](RISULTATI.md) e [benchmark](TANDEM.md).
- Prima di ogni nuova variante di motore, pesi, tuning o contesto fai `git status --short --branch` e `git switch -c prova/<motore>-<variante>` dal riferimento giusto. Conserva gli altri branch. Non unire prove in `main`. Git non aggiorna i container. Registra comandi, modifiche, risultati e limiti. Nessun wrapper, proxy o nuovo servizio.
- Un solo servizio Docker Compose `llm`, Linux su WSL 2, GPU NVIDIA, alias `qwen4`, API OpenAI `http://127.0.0.1:8080/v1`. Usa il server compilato dal fork Tandem nel [Dockerfile](Dockerfile) e [compose.yaml](compose.yaml). Per il client usa [Dockerfile.bench](Dockerfile.bench) con lo stesso archivio upstream. Il client è temporaneo e privo di accesso ai pesi. Mantieni i comandi riproducibili nel [README](README.md).
- W1 usa le prime 200 domande GSM8K, una alla volta, greedy e fino a 2.048 token per risposta. Non applicare le impostazioni delle richieste di chat e coding del ramo a 262k. W4 usa testo da sorgenti pubblici, due turni e 512 token di uscita ciascuno. Verifica gli input effettivi. Conserva separati TTFT con ragionamento, primo testo visibile se disponibile, generazione, avvio e tempo totale. I 266 tok/s pubblicati e gli 11,6 s di attesa su input lungo sono misure distinte.
- Verifica versione, digest e `--help`. Qui `llama-server` non ha `--tandem-plan`. Mantieni le impostazioni del launcher 0.7.0 riprodotte a mano, compresi MTP Q8_0, cache automatica degli esperti e sampling del backend. Non invocare il downloader. Niente richieste di generazione prima del primo test.

## Sicurezza

- Solo binding locale, autenticazione con Docker secret, UID non privilegiato, root e pesi in sola lettura. Non esporre UI amministrative. Evita download automatici del server, strumenti attivi, shell e MCP. Non eseguire le azioni generate.
- Non stampare o versionare chiavi, configurazioni private, log, dump, prompt privati, risposte integrali, ragionamento o pesi. Non eliminare né sovrascrivere copie in `models` o volumi. Mantieni i nomi dei volumi separati tra le prove e un contesto di build che escluda i dati.
- Usa i due shard UD-Q4_K_XL e la testa MTP Q8_0 separata di Unsloth nel volume `qwen4-tandem-udq4-mtp`. Verifica tag e hash dell'archivio di Tandem, basi CUDA, build per sm_120 e argomenti della CLI. Non richiamare il launcher di download.
- Verifica upstream Qwen e aggiornamento della testa MTP, modello derivato, eventuale calibrazione, metadati LFS e tutti gli hash prima del caricamento. I digest verificano l'identità dei file pubblicati, non certificano la conversione. Se una verifica fallisce fermati indicando il file. Chiedi prima di adottare altri fork, motori o pesi.

## Controlli

1. Prima di caricare il modello confronta SHA-256 nel volume con [SHA256SUMS](SHA256SUMS). Non scaricare nulla se presente. Se un file non corrisponde fermati.
2. Verifica `docker compose config --quiet`, `docker compose config --images`, servizio e immagine reali con `docker compose ps`, HTTP 200 su health e modelli autenticati, alias e slot via `/props` e 401 sulla POST senza chiave. Nessun prompt privato. Verifica l'autenticazione con le richieste sintetiche.
3. Controlla GPU, RAM di Windows e WSL, swap, letture e `memory.events` del container. Non modificare la memoria di WSL o il sistema host senza autorizzazione. Non svuotare le cache globali. Interrompi il solo servizio se necessario. Non pubblicare log, richieste o risposte. Del client conserva solo misure numeriche e indicatori di correttezza.
4. Registra versione, identità dei pesi, tipo di avvio, condizioni diverse dagli autori, token e formula. Non confondere il massimo su una domanda con il valore aggregato. Nessuna conclusione su coding o contesti da 262k dai punteggi GSM8K.
5. Esegui `git diff --check` e `git status --short --branch`. Finita la replica, salva il branch e ripristina la configurazione Basalt di riferimento. Verifica la corrispondenza tra branch, container, endpoint e finestra effettiva.

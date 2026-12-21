# Istruzioni per gli agenti

## Un branch per ogni prova

- Esegui `git status --short --branch` e crea un branch `prova/<motore>-<variante>` prima di ogni nuova prova di motore, pesi o configurazione. Parti dal riferimento che intendi confrontare. Conserva i branch precedenti e lascia `main` come riferimento funzionante. Non unire le prove in `main` senza richiesta.
- Registra nel branch la configurazione effettiva, i comandi riproducibili, i risultati e i limiti. Più controlli della medesima configurazione, come chat e coding agent con parametri per richiesta, appartengono alla stessa prova. Una nuova variante di tuning richiede un altro branch.
- Controlla la corrispondenza tra branch, immagine e servizio attivo. Git non cambia il container in esecuzione. Per ripristinare il riferimento usa `git switch main` e `docker compose up -d` dopo aver salvato le modifiche della prova.

## Contratto della prova Magnitude

- Il branch di prova `prova/magnitude-q2k` con le sue varianti di misura è autorizzato a usare [Magnitude](https://github.com/magnitudedev/magnitude) 0.3.47, `http://127.0.0.1:8080/inference/v1` e `local:qwen4-35b-a3b-q2_k:3bce9f711bbd`. Il modello è Qwen4-35B-A3B Q2_K di ggml-org come su `main`. Evita alias impliciti. Su tutti gli altri branch conserva il contratto di ciascun motore.
- Un solo servizio Docker Compose `llm`, Linux su WSL 2 con GPU NVIDIA. Configura una finestra di 262.144 token e usa una sola richiesta di testo alla volta. Verifica la dimensione restituita dall'API. Non dichiarare una limitazione di concorrenza imposta dal server senza misurarla.
- Mantieni [compose.yaml](compose.yaml) per il servizio e [magnitude.json](magnitude.json) per le impostazioni del motore. Documenta i comandi PowerShell e Docker nel [README](README.md). Nessun wrapper, proxy, installer o script di avvio aggiuntivo.
- Invia esplicitamente `reasoning_effort`, `thinking_budget_tokens` e `max_completion_tokens` su Chat Completions. Per [chat](chat.json) usa `low`, 2.048 e 8.192. Per [coding](coding-agent.json) usa `high`, 8.192 e 32.768. I limiti sono per turno e comprendono il ragionamento. Non importare i nomi dei campi di llama.cpp.

## Sicurezza e dati locali

- Mantieni bind a 127.0.0.1, secret JSON di prova dedicato, utente 1000 senza privilegi, root e pesi in sola lettura. Nessun accesso alla shell del PC, agente integrato, MCP o download di altri pesi. Non accedere all'interfaccia amministrativa, non autorizzare servizi terzi e non eseguire le azioni generate.
- `.env.magnitude.json` è un secret ignorato da Git. Non stamparlo, non sovrascriverlo durante una normale installazione e non riusare `api-key.txt`. La chiave permette anche l'accesso alla gestione. Non mostrare configurazioni private, log, dump, richieste, risposte integrali, `reasoning_content` o GGUF. Non versionare dati locali o credenziali.
- Verifica che il placeholder `network.apiKey` in `magnitude.json` resti vuoto e `autoDownloadUpdates` sia falso. Per cambiare parametri conserva la chiave privata nella copia locale. Ricrea il container e controlla che l'ID del modello e il contesto selezionato siano quelli previsti.
- Conserva `qwen4-models` e le copie in `models`. Mantieni `magnitude-q2k-data` separato. Non sovrascrivere o eliminare i volumi. La CLI richiede scrittura in `/data`. Controlla commit firmato, tag, digest dell'indice Docker Hub, manifest linux/amd64 e revisione dichiarata nell'immagine. Per i GGUF controlla origine Qwen, `.src_sha`, conversione di ggml-org, calibrazione e hash LFS dei tre file. Aggiorna insieme revisione, nomi, [SHA256SUMS](SHA256SUMS), ID in configurazione e richieste. Chiedi prima di adottare altri pesi, fork o motori sperimentali.

## Prove con input lungo

- Conta i token effettivi con `usage.prompt_tokens`, controlla i token ricevuti dal modello e la cache. Usa un registro sintetico. Riserva spazio di uscita nella finestra. Per queste misure il limite di uscita è 144 token incluso il ragionamento, con `low` e 48 token per il ragionamento.
- Distingui primo frammento di ragionamento o testo, primo testo visibile e tempi interni del motore. Controlla GPU, memoria di Windows, uso dello swap e `memory.events` del container. Non ripetere il tentativo che ha bloccato WSL senza proteggere il resto della VM.
- Confronta `magnitude memory show` con `docker compose exec -T llm cat /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory.swap.max /sys/fs/cgroup/memory.events`. Il budget dell'applicazione è diverso dal limite dell'intero container. Se il backend smette di rispondere controlla `wsl -d docker-desktop --exec cat /proc/pressure/memory`. Evita di aumentare l'input mentre la VM è in stallo. Ferma il solo servizio se necessario.
- La variante `prova/magnitude-q2k-wsl10` è esclusivamente una prova temporanea con 10 GiB per WSL e 8,5 GiB per il servizio. Per modificare WSL serve il consenso dell'utente. Controlla prima gli altri servizi e le altre distribuzioni, preserva il file preesistente e ripristina i valori originali al termine. Non usare il limite del container di questo branch sulla VM da 7,71 GiB.

## Verifiche prima della consegna

1. Esegui `docker compose config --quiet`, `docker compose config --images`, `git diff --check` e `git status --short --branch`. Confronta gli argomenti con la CLI fissata. Usa `docker compose ps`, `magnitude hardware` e `magnitude models show` al posto dei log del container. Non usare `--tandem-plan` su questo motore.
2. Verifica SHA-256 nel volume come da README prima di caricare il modello. Fermati se un file non corrisponde. Non ripetere il download se i file sono già disponibili.
3. Controlla `/health`, `/inference/v1/models` autenticato, modello e contesto, la stessa POST di chat senza chiave (401) e con chiave. Distingui preparazione, compilazione, caricamento e risposta. Controlla limiti, streaming, chiamata simulata e turno successivo. Una richiesta sintetica non autorizza accesso reale a file o shell.
4. Registra versione, quantizzazione, token effettivi in ingresso e uscita, velocità di lettura e generazione, eventuale cache, tempo totale e problemi. Distingui contesto configurato, richieste brevi e contesto quasi pieno. Mantieni separate le stime del motore dalle misure sul PC.
5. Se la prova non funziona, salva i risultati e ripristina un branch funzionante. Verifica che servizio, URL e branch finale coincidano.

# Istruzioni per gli agenti

## Documentazione e pubblicazione

- Mantieni solo `README.md` per installazione e uso del branch, `AGENTS.md` per le istruzioni agli agenti ed [EXPERIMENTS.md](EXPERIMENTS.md) per revisioni, parametri, comandi di misura, esiti e limiti. Aggiorna i collegamenti alle sezioni e mantieni il confronto comune ai cinque branch.
- Prima di pubblicare controlla i file in staging, i branch da distribuire e la loro cronologia. Verifica che le chiavi locali siano ignorate, che i modelli restino fuori da Git e che nessun file privato entri nella build. Non stampare segreti nei controlli. Se trovi una credenziale, interrompi la pubblicazione, identifica il percorso e segnala la necessità di revoca o rotazione senza riportarne il valore.

## Organizzazione degli esperimenti

- Il profilo predefinito di `main` è Basalt Q2_K convertito con 262.144 token utili. Mantieni un branch permanente per motore, incluso `motore/basalt`. La versione precedente di `main` con llama.cpp è nel commit `bff8a97`. [EXPERIMENTS.md](EXPERIMENTS.md#revisioni-per-motore) collega ogni prova alla propria revisione e ai risultati.
- Usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova dopo `git status --short --branch`. Registra parametri, comandi, limiti ed esiti. Controlli diversi sulla stessa configurazione possono condividere il branch.
- Alla chiusura, conserva nella cronologia del motore i commit verificati e aggiorna indice e tabelle di confronto. Mantieni i profili in radice salvo richiesta di sostituzione. Prima di rimuovere un branch con autorizzazione verifica il backup e controlla che il commit sia raggiungibile dal branch del motore.
- Il cambio di branch non cambia il container attivo. Al termine di una prova temporanea ripristina `main` con Basalt e verifica servizio, endpoint e finestra utile. Se è già attivo e il lavoro è solo documentale, lascialo in esecuzione.

## Contratto della prova Magnitude

- Il branch di prova `motore/magnitude` con le sue varianti di misura è autorizzato a usare [Magnitude](https://github.com/magnitudedev/magnitude) 0.3.47, `http://127.0.0.1:8080/inference/v1` e `local:qwen4-35b-a3b-q2_k:3bce9f711bbd`. Il modello è Qwen4-35B-A3B Q2_K di ggml-org come su `motore/llama-cpp`. Evita alias impliciti. Su tutti gli altri branch conserva il contratto di ciascun motore.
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
- Nella prova `c475e9b` con WSL predefinito il test da 131.072 token ha funzionato, quello da 262.000 ha esaurito la memoria. Per la finestra piena consulta prima `git show 788f30b:README.md`. L'aumento di memoria di WSL era temporaneo e autorizzato per quella sola prova. Non impostare 8,5 GiB di RAM per il container sulla VM da 7,71 GiB.

## Verifiche prima della consegna

1. Esegui `docker compose config --quiet`, `docker compose config --images`, `git diff --check` e `git status --short --branch`. Confronta gli argomenti con la CLI fissata. Usa `docker compose ps`, `magnitude hardware` e `magnitude models show` al posto dei log del container. Non usare `--tandem-plan` su questo motore.
2. Verifica SHA-256 nel volume come da README prima di caricare il modello. Fermati se un file non corrisponde. Non ripetere il download se i file sono già disponibili.
3. Controlla `/health`, `/inference/v1/models` autenticato, modello e contesto, la stessa POST di chat senza chiave (401) e con chiave. Distingui preparazione, compilazione, caricamento e risposta. Controlla limiti, streaming, chiamata simulata e turno successivo. Una richiesta sintetica non autorizza accesso reale a file o shell.
4. Registra versione, quantizzazione, token effettivi in ingresso e uscita, velocità di lettura e generazione, eventuale cache, tempo totale e problemi. Distingui contesto configurato, richieste brevi e contesto quasi pieno. Mantieni separate le stime del motore dalle misure sul PC.
5. Se la prova non funziona, salva i risultati e ripristina un branch funzionante. Verifica che servizio, URL e branch finale coincidano.

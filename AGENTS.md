# Istruzioni per gli agenti

## Documentazione e pubblicazione

- Mantieni solo `README.md` per installazione e uso del branch, `AGENTS.md` per le istruzioni agli agenti ed [EXPERIMENTS.md](EXPERIMENTS.md) per revisioni, parametri, comandi di misura, esiti e limiti. Aggiorna i collegamenti alle sezioni e mantieni il confronto comune ai cinque branch.
- Prima di pubblicare controlla i file in staging, i branch da distribuire e la loro cronologia. Verifica che le chiavi locali siano ignorate, che i modelli restino fuori da Git e che nessun file privato entri nella build. Non stampare segreti nei controlli. Se trovi una credenziale, interrompi la pubblicazione, identifica il percorso e segnala la necessità di revoca o rotazione senza riportarne il valore.

## Organizzazione degli esperimenti

- Il profilo predefinito di `main` è Basalt Q2_K convertito con 262.144 token utili. Mantieni un branch permanente per motore, incluso `motore/basalt`. La versione precedente di `main` con llama.cpp è nel commit `bff8a97`. [EXPERIMENTS.md](EXPERIMENTS.md#revisioni-per-motore) collega ogni prova alla propria revisione e ai risultati.
- Usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova dopo `git status --short --branch`. Registra parametri, comandi, limiti ed esiti. Controlli diversi sulla stessa configurazione possono condividere il branch.
- Alla chiusura, conserva nella cronologia del motore i commit verificati e aggiorna indice e tabelle di confronto. Mantieni i profili in radice salvo richiesta di sostituzione. Prima di rimuovere un branch con autorizzazione verifica il backup e controlla che il commit sia raggiungibile dal branch del motore.
- Il cambio di branch non cambia il container attivo. Al termine di una prova temporanea ripristina `main` con Basalt e verifica servizio, endpoint e finestra utile. Se è già attivo e il lavoro è solo documentale, lascialo in esecuzione.

## Contratto del servizio

- Mantieni un solo servizio Compose (`llm`), la GPU NVIDIA, il modello `qwen4` e la base URL `http://127.0.0.1:8080/v1`. La macchina di riferimento ha 16 GB di VRAM e 16 GB di RAM. Parti da un solo slot, 262.144 token totali e solo testo.
- `compose.yaml` contiene la configurazione effettiva. `README.md` deve permettere di riprodurla a mano da PowerShell. Mantieni comandi Docker standard. Non introdurre script di avvio, installatori personalizzati, proxy o wrapper.
- Su Windows usa Docker Desktop con WSL 2 e container Linux. Se il backend segnala `WslVirtualMachinePlatformNotEnabled` dopo l'installazione di WSL, controlla il riavvio pendente. Lascia all'utente riavvio e accettazione dei contratti.
- Mantieni il ragionamento attivo. I valori predefiniti per la chat sono `low`, 2.048 token per blocco di ragionamento e 8.192 totali per risposta. Per il coding agent invia `high`, 8.192 e 32.768 nella richiesta. Allinea [chat.json](chat.json), [coding-agent.json](coding-agent.json), Compose e README. Il totale include i token di ragionamento e delle chiamate a funzione. Riserva spazio nel contesto per la risposta e per i risultati degli strumenti al turno successivo.

## Prova di persistenza

- Ramo `motore/llama-cpp` dal commit `fa7bd62`. Tieni allineati [Cache persistente](EXPERIMENTS.md#cache-persistente-e-coding), [Risultati a confronto](EXPERIMENTS.md#risultati-a-confronto) e il [README](README.md). Il confronto storico con Basalt NVFP4 è nel commit `253cf48`.
- Mantieni un solo slot attivo, `--cache-prompt`, `--cache-ram 0`, `--ctx-checkpoints 2` e `--slot-save-path /state/slots/`. Lo stato persistente è un’operazione esplicita, separata dalla cache dello slot attivo. Non attivare il salvataggio automatico delle conversazioni private.
- Il volume esterno `qwen4-llamacpp-kv-b13559` contiene stati solo per questa build e questi pesi. Controlla che la directory nello stato appartenga a 1000:1000 con modalità 0700. Non usare il volume dei pesi per la cache. Non importare stati di terzi e non sostituire i file esistenti.
- Autorizza solo salvataggi sintetici approvati, prima della generazione. I file possono rivelare il testo originale. Mai salvare messaggi privati, secret, risposte, ragionamento o dump in un file di stato o nel repository. Disabilita GET degli slot e verifica che le operazioni POST richiedano il Bearer.
- Per dimostrare la persistenza misura prima la preparazione e il salvataggio. Ricrea il container senza cambiare la configurazione, ripristina lo stesso file e invia la prima richiesta senza scaldare il modello con altri messaggi. Confronta `n_saved`, `n_restored`, `timings.cache_n` e i token elaborati di nuovo. Il solo HTTP 200 sul ripristino non dimostra il riuso.
- Per i test multi-turno mantieni invariati sistema, strumenti e opzioni di template. Accoda i messaggi e rimanda in memoria il contenuto dell’assistente e gli ID degli strumenti. Simula solo il file dichiarato dal benchmark. I limiti brevi della prova a saturazione non cambiano i profili di chat e di coding.

## Sicurezza e dati locali

- Conserva il binding a `127.0.0.1`, l'autenticazione tramite secret, l'utente senza privilegi, il filesystem e il volume dei pesi in sola lettura. Non attivare strumenti, MCP, accesso alla shell o download automatici del server.
- Non stampare o versionare `api-key.txt`, richieste private, dump, log, GGUF o credenziali. Il volume esterno `qwen4-models` e la cartella `models` possono contenere copie da 26 GiB. Non sovrascriverle o cancellarle per risolvere un errore di avvio.
- Per gli aggiornamenti controlla il repository di origine Qwen, `.src_sha`, conversione di ggml-org, calibrazione e hash LFS dei tre file. Per il server controlla tag, digest dell'indice GHCR, piattaforma `linux/amd64`, commit e provenienza della build ufficiale. Chiedi prima di adottare fork, pesi derivati da fonti diverse o motori sperimentali.
- Mantieni allineati revisione del download, [SHA256SUMS](SHA256SUMS), primo file GGUF e documentazione. A un controllo fallito interrompi l'avvio e segnala il file interessato.

## Verifiche prima della consegna

1. Esegui `docker compose config --quiet`, `docker compose config --images` e `git diff --check`. Controlla `git status --short`. Verifica gli argomenti contro la revisione fissata di llama.cpp.
2. Con il motore attivo segui il [README](README.md) per controllare GPU e SHA-256 nel volume. Se i file sono già stati scaricati su Windows usa l'opzione A. Evita un secondo download.
3. Controlla `docker compose ps`, `/health`, `/v1/models` e una risposta di `/v1/chat/completions` con autenticazione. Verifica che la stessa POST senza chiave riceva HTTP 401. Nei log controlla offload CUDA e dimensione dello slot.
4. Distingui sempre validazione statica, avvio, risposta breve e prova con contesto quasi pieno. Per le misure riporta versione, quantizzazione, token effettivi di input e output, velocità del prompt e velocità di generazione. Se il motore è fermo, indica il blocco e le verifiche ancora da fare.
5. Verifica entrambi i profili, una chiamata a funzione simulata e il turno successivo. Non eseguire il codice o le chiamate generate. Non stampare o salvare `reasoning_content`. Verifica la conclusione della risposta, i limiti con una richiesta breve e lo streaming. Distingui i valori predefiniti dai limiti che il client può modificare.

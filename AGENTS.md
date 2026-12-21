# Istruzioni per gli agenti

## Un branch per ogni prova

- Esegui `git status --short --branch` e crea un branch `prova/<motore>-<variante>` prima di ogni nuova prova di motore, pesi o configurazione. Parti dal riferimento che intendi confrontare. Conserva i branch precedenti e lascia `main` come riferimento funzionante. Non unire le prove in `main` senza richiesta.
- Registra nel branch la configurazione effettiva, i comandi riproducibili, i risultati e i limiti. Più controlli della medesima configurazione, come chat e coding agent con parametri per richiesta, appartengono alla stessa prova. Una nuova variante di tuning richiede un altro branch.
- Controlla la corrispondenza tra branch, immagine e servizio attivo. Git non cambia il container in esecuzione. Per ripristinare il riferimento usa `git switch main` e `docker compose up -d` dopo aver salvato le modifiche della prova.

## Contratto del servizio

- Mantieni un solo servizio Compose (`llm`), la GPU NVIDIA, il modello `qwen4` e la base URL `http://127.0.0.1:8080/v1`. La macchina di riferimento ha 16 GB di VRAM e 16 GB di RAM. Parti da un solo slot, 262.144 token totali e solo testo.
- `compose.yaml` contiene la configurazione effettiva. `README.md` deve permettere di riprodurla a mano da PowerShell. Mantieni comandi Docker standard. Non introdurre script di avvio, installatori personalizzati, proxy o wrapper.
- Su Windows usa Docker Desktop con WSL 2 e container Linux. Se il backend segnala `WslVirtualMachinePlatformNotEnabled` dopo l'installazione di WSL, controlla il riavvio pendente. Lascia all'utente riavvio e accettazione dei contratti.
- Mantieni il ragionamento attivo. I valori predefiniti per la chat sono `low`, 2.048 token per blocco di ragionamento e 8.192 totali per risposta. Per il coding agent invia `high`, 8.192 e 32.768 nella richiesta. Allinea [chat.json](chat.json), [coding-agent.json](coding-agent.json), Compose e README. Il totale include i token di ragionamento e delle chiamate a funzione. Riserva spazio nel contesto per la risposta e per i risultati degli strumenti al turno successivo.

## Prova di persistenza

- Ramo `prova/llama-cpp-cache-262k` dal commit `fa7bd62`. Tieni allineati [CACHE.md](CACHE.md), [RISULTATI.md](RISULTATI.md) e il [README](README.md). Il riferimento Basalt è `prova/basalt-confronto-262k`.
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

# Istruzioni per gli agenti

## Un branch per ogni prova

- Esegui `git status --short --branch` e crea un branch `prova/<motore>-<variante>` prima di ogni nuova prova di motore, pesi o configurazione. Parti dal riferimento che intendi confrontare. Conserva i branch precedenti e lascia `main` come riferimento funzionante. Non unire le prove in `main` senza richiesta.
- Registra nel branch la configurazione effettiva, i comandi riproducibili, i risultati e i limiti. Più controlli della medesima configurazione, come chat e coding agent con parametri per richiesta, appartengono alla stessa prova. Una nuova variante di tuning richiede un altro branch.
- Controlla la corrispondenza tra branch, immagine e servizio attivo. Git non cambia il container in esecuzione. Per ripristinare il riferimento usa `git switch main` e `docker compose up -d` dopo aver salvato le modifiche della prova.

## Contratto del servizio

- Su `prova/tandem-q2k-statico` usa `--n-cpu-moe 17`, microbatch 128 e cache KV q8_0. Una ripartizione diversa richiede un altro branch. In `--tandem-plan` controlla che la ripartizione esplicita escluda la cache automatica degli esperti.

- Mantieni un solo servizio Compose (`llm`), la GPU NVIDIA, il modello `qwen4` e la base URL `http://127.0.0.1:8080/v1`. La macchina di riferimento ha 16 GB di VRAM e 16 GB di RAM. Parti da un solo slot, 262.144 token totali e solo testo.
- `compose.yaml` contiene la configurazione effettiva. `README.md` deve permettere di riprodurla a mano da PowerShell. Mantieni comandi Docker standard. Non introdurre script di avvio, installatori personalizzati, proxy o wrapper.
- Su Windows usa Docker Desktop con WSL 2 e container Linux. Se il backend segnala `WslVirtualMachinePlatformNotEnabled` dopo l'installazione di WSL, controlla il riavvio pendente. Lascia all'utente riavvio e accettazione dei contratti.
- Mantieni il ragionamento attivo. I valori predefiniti per la chat sono `low`, 2.048 token per blocco di ragionamento e 8.192 totali per risposta. Per il coding agent invia `high`, 8.192 e 32.768 nella richiesta. Allinea [chat.json](chat.json), [coding-agent.json](coding-agent.json), Compose e README. Il totale include i token di ragionamento e delle chiamate a funzione. Riserva spazio nel contesto per la risposta e per i risultati degli strumenti al turno successivo.

## Confronto Q2_K a 262k

- In `prova/tandem-q2k-cache-262k` usa la stessa ripartizione statica con 17 strati di esperti sulla CPU e `--spec-type none`. Prima del caricamento confronta SHA256SUMS e i file dei profili con `prova/llama-cpp-cache-262k`. Usa gli stessi tre GGUF nel volume `qwen4-models`. Non sostituire i pesi con Q4, NVFP4 o versioni arrotondate.
- Il volume `qwen4-tandem-kv-073` contiene solo lo stato di Tandem. Directory `/state/slots` privata dell'utente 1000 con permessi 0700. Usa 0600 per il file. Non sovrascrivere stati preesistenti. Non trasferire file fra versioni o motori. Non salvare chat, output, ragionamento, segreti o altri dati privati.
- Prepara il solo prefisso sintetico di 260.768 token prima delle risposte come descritto in [CACHE.md](CACHE.md#preparare-il-prefisso). Mantieni un solo slot e un solo client. Verifica gli endpoint degli slot con e senza chiave. Dopo aver ricreato il container verifica `n_saved`, `n_restored`, `cache_n`, `prompt_n` e i token di cache della risposta. Conserva la cronologia in memoria per i cinque turni e simula esclusivamente il tool dichiarato.
- Annota tempi e limiti in [Q2_K.md](Q2_K.md) e aggiorna [RISULTATI.md](RISULTATI.md). Separa la prova a GGUF identici dal ramo di compatibilità Basalt. I tempi di ripristino dello slot sono esterni alle POST su Tandem e llama.cpp. Confronta il totale dal servizio pronto.

## Sicurezza e dati locali

- Conserva il binding a `127.0.0.1`, l'autenticazione tramite secret, l'utente senza privilegi, il filesystem e il volume dei pesi in sola lettura. Non attivare strumenti, MCP, accesso alla shell o download automatici del server.
- Non stampare o versionare `api-key.txt`, richieste private, dump, log, GGUF o credenziali. Il volume esterno `qwen4-models` e la cartella `models` possono contenere copie da 26 GiB. Non sovrascriverle o cancellarle per risolvere un errore di avvio.
- Per gli aggiornamenti controlla il repository di origine Qwen, `.src_sha`, conversione di ggml-org, calibrazione e hash LFS dei tre file. Questo branch è autorizzato per tandem.cpp v0.7.3 con gli stessi Q2_K, senza pesi ausiliari. Chiedi prima di adottare altri fork, pesi di diversa provenienza o motori sperimentali.
- Verifica tag, commit, SHA-256 dell'archivio e digest di entrambe le basi NVIDIA per `linux/amd64`. Aggiorna anche i riferimenti di build, la cache e il tag locale in Compose. Mantieni `.dockerignore` chiuso a tutti i file locali. Compila dal Dockerfile senza download di UI, modelli o codice extra. Per il riferimento su `main` verifica invece la provenienza della build ufficiale GHCR.
- Mantieni allineati revisione del download, [SHA256SUMS](SHA256SUMS), primo file GGUF e documentazione. A un controllo fallito interrompi l'avvio e segnala il file interessato.

## Verifiche prima della consegna

1. Esegui `docker compose config --quiet`, `docker compose config --images` e `git diff --check`. Controlla `git status --short`. Verifica gli argomenti con `--help` e `--tandem-plan` della build locale prima di sostituire il servizio attivo.
2. Con il motore attivo segui il [README](README.md) per controllare GPU e SHA-256 nel volume. Se i file sono già stati scaricati su Windows usa l'opzione A. Evita un secondo download.
3. Controlla `docker compose ps`, `/health`, `/v1/models` e una risposta di `/v1/chat/completions` con autenticazione. Verifica che la stessa POST senza chiave riceva HTTP 401. Nei log controlla offload CUDA e dimensione dello slot.
4. Distingui sempre validazione statica, avvio, risposta breve e prova con contesto quasi pieno. Per le misure riporta versione, quantizzazione, token effettivi di input e output, velocità del prompt e velocità di generazione. Se il motore è fermo, indica il blocco e le verifiche ancora da fare.
5. Verifica entrambi i profili, una chiamata a funzione simulata e il turno successivo. Non eseguire il codice o le chiamate generate. Non stampare o salvare `reasoning_content`. Verifica la conclusione della risposta, i limiti con una richiesta breve e lo streaming. Distingui i valori predefiniti dai limiti che il client può modificare.

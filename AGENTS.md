# Istruzioni per gli agenti

## Organizzazione degli esperimenti

- Un branch permanente per motore. `motore/basalt` mantiene il profilo quotidiano Q2_K convertito con 262.144 token utili. `main` conserva la configurazione originale di riferimento. [ESPERIMENTI.md](ESPERIMENTI.md) collega ogni prova alla propria revisione e ai risultati.
- Usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova dopo `git status --short --branch`. Registra parametri, comandi, limiti ed esiti. Controlli diversi sulla stessa configurazione possono condividere il branch.
- Alla chiusura, conserva nella cronologia del motore i commit verificati e aggiorna indice e documenti di confronto. Mantieni i profili in radice salvo richiesta di sostituzione. Prima di rimuovere un branch con autorizzazione verifica il backup e controlla che il commit sia raggiungibile dal branch del motore.
- Il cambio di branch non cambia il container attivo. Al termine di una prova temporanea ripristina `motore/basalt` e verifica servizio, endpoint e finestra utile. Se è già attivo e il lavoro è solo documentale, lascialo in esecuzione.

## Contratto del servizio

- Mantieni un solo servizio Compose (`llm`), la GPU NVIDIA, il modello `qwen4` e la base URL `http://127.0.0.1:8080/v1`. La macchina di riferimento ha 16 GB di VRAM e 16 GB di RAM. Parti da un solo slot, 262.144 token totali e solo testo.
- `compose.yaml` contiene la configurazione effettiva. `README.md` deve permettere di riprodurla a mano da PowerShell. Mantieni comandi Docker standard. Non introdurre script di avvio, installatori personalizzati, proxy o wrapper.
- Su Windows usa Docker Desktop con WSL 2 e container Linux. Se il backend segnala `WslVirtualMachinePlatformNotEnabled` dopo l'installazione di WSL, controlla il riavvio pendente. Lascia all'utente riavvio e accettazione dei contratti.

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

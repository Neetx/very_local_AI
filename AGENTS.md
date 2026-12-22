# Istruzioni per gli agenti

Il profilo di `main` e `motore/basalt` è Basalt Q2_K convertito con **KV NVFP4**. Il servizio usa Docker Desktop con WSL 2, GPU NVIDIA, uno slot e 262.144 token utili. Su Windows di riferimento ci sono 16 GB di RAM e una RTX 5070 Ti da 16 GB. Non modificare la memoria di WSL o il sistema host senza autorizzazione.

## Branch e documenti

- Prima di ogni variante usa `git status --short --branch` e `git switch -c prova/<motore>-<variante>-262k` dalla revisione corretta. Un cambio di branch non aggiorna Docker. Mantieni un solo servizio `llm` e comandi PowerShell e Docker riproducibili, senza wrapper, proxy o servizi aggiuntivi.
- Mantieni solo [README.md](README.md) per installazione e uso, AGENTS.md per le regole e [EXPERIMENTS.md](EXPERIMENTS.md) per comandi, confronti, revisioni e limiti. Allinea il confronto comune tra i cinque branch e documenta i dettagli nel branch del motore.
- Conserva i commit delle prove nella cronologia del motore. Prima di chiudere un branch con autorizzazione verifica il backup e la raggiungibilità dei commit. Cambia il profilo predefinito solo su richiesta esplicita. A fine esperimento ripristina `main` e il servizio di riferimento, salvo indicazioni diverse.

## Profilo Basalt

- Usa il pack Q2_K nel volume `qwen4-basalt-q2k-compat-a4cfc94f`, senza MTP né visione. Verifica firma Minisign e digest della release, revisione, CUDA, uv, lockfile e archivio del convertitore. Per una [conversione](README.md#conversione-locale-di-qwen4-per-basalt) usa un volume vuoto e controlla ogni tensore con `--verify`.
- Mantieni `--max-context 262152` (8 riservati), `--kv nvfp4`, `--kv-pool full` e `--spec 0`. Il volume `qwen4-basalt-kv-q2k-nvfp4-a4cfc94f` è esclusivo di NVFP4. Mai usare quello INT8. Solo durante la preparazione del prefisso sintetico su un volume nuovo abilita `BASALT_KV_WRITE_FROM=260760` con un client e un token di uscita raw. Ricrea il container senza override prima della chat. Controlla la soglia 262153, i 260.768 token recuperati e zero scritture aggiuntive.
- La chat integrata su `127.0.0.1:8081` condivide la chiave di `127.0.0.1:8080/v1` e dà accesso alla gestione. Controlla i due binding, l’assenza di CORS aperto e HTTP 401 senza chiave o con chiave errata su `/api/monitor` e `/v1/models`. Usa una scheda isolata, senza chiavi negli URL. Salty solo su richiesta, in lettura.

## Sicurezza e collaudo

- Solo loopback, Docker secret, UID non privilegiato, root e pesi in sola lettura. Evita strumenti attivi, shell, MCP e download automatici del server. Non eseguire azioni o codice generati. Non stampare o versionare segreti, log, conversazioni, ragionamento, stati o pesi. Non eliminare né sovrascrivere modelli o volumi. Prima di pubblicare controlla staging, cronologia ed esclusioni. Se emerge un segreto interrompi la pubblicazione e segnala posizione e necessità di rotazione.
- Prima del caricamento verifica provenienza, revisioni, calibrazione, metadati LFS e [SHA256SUMS](SHA256SUMS) nel volume. Fermati alla prima differenza. Chiedi prima di adottare altri pesi, fork o motori.
- Controlla `docker compose config --quiet`, `docker compose config --images`, `docker compose ps`, GPU, versione e argomenti reali. Verifica salute, elenco modelli autenticato, ID, contesto e POST anonima rifiutata. Prima del test di ripristino non inviare generazioni.
- Mantieni [chat.json](chat.json) low 2.048/8.192 e [coding-agent.json](coding-agent.json) high 8.192/32.768. I budget sono inclusi nell’uscita. Nei test usa i limiti specifici della prova, simula solo `read_file` sul percorso previsto. Riporta token nuovi e riusati, lettura, decode, primo frammento, primo testo o tool, totale e controlli funzionali. Separa avvio, salvataggio e ripristino. Non sostituire una prova lunga fallita con una breve.
- Sorveglia RAM, GPU, swap, letture e `memory.events`. In caso di stallo arresta solo `llm`. Chiudi con `git diff --check` e `git status --short --branch`. Verifica che il servizio finale corrisponda al branch e alla finestra richiesti.

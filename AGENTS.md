# Istruzioni per gli agenti

## Scopo e branch

- La macchina di riferimento è Windows 11 con RTX 5070 Ti da 16 GB, Ryzen 5 3600 e 16 GB di RAM. Mantieni Docker Desktop con WSL 2 e container Linux. Non modificare la memoria di WSL o il sistema host senza autorizzazione. L'eventuale aumento a 10 GiB per queste prove è temporaneo.
- Mantieni lo slot con 262.144 token utili per tutti i test, anche con input brevi. Un ramo `prova/<motore>-<variante>-262k` per ogni configurazione nuova. Prima usa `git status --short --branch`. Mantieni invariata la configurazione di `main`. Se è richiesto un confronto, allinea i risultati in [RISULTATI.md](RISULTATI.md) anche su `main`. Conserva i branch finché l’utente non ne richiede la rimozione. Un cambio di branch non cambia il server in esecuzione.
- Un servizio `llm`, uno slot di testo, GPU NVIDIA, alias `qwen4`, API OpenAI `http://127.0.0.1:8080/v1`. Mantieni in [compose.yaml](compose.yaml) la configurazione reale, in [Dockerfile](Dockerfile) la build e nel [README](README.md) i comandi PowerShell e Docker riproducibili senza wrapper. Mantieni [chat.json](chat.json) e [coding-agent.json](coding-agent.json) coerenti con il motore.
- Ripeti i test brevi con i prompt invariati. Per i registri a tre codici usa 16.316, 131.072 e 262.000 token di input. Tieni distinto il registro con un solo codice, che usa il profilo chat. Per il coding simula solo il risultato di `read_file` indicato nel README. Verifica il riuso nel turno di correzione.
- La chat usa reasoning low con budget 2.048 e uscita totale 8.192. Il coding usa high con budget 8.192 e uscita totale 32.768. I budget sono inclusi nell'uscita. Il test di saturazione usa invece 262.000 token di ingresso formattato e fino a 144 di uscita, low e 48 richiesti per il ragionamento. Registra il conteggio effettivo perché Basalt può superare il budget durante la chiusura del ragionamento.

## Sicurezza

- Solo binding locale, autenticazione con Docker secret, UID non privilegiato, root e pesi in sola lettura. Non esporre UI amministrative. Evita download automatici del server, strumenti attivi, shell e MCP. Non eseguire le azioni generate.
- Non stampare o versionare chiavi, configurazioni private, log, dump, prompt privati, risposte integrali, ragionamento o pesi. Non eliminare né sovrascrivere copie in `models` o volumi. Mantieni i nomi dei volumi separati tra le prove e un contesto di build che escluda i dati.
- Usa il pack NVFP4 di `jesdga` nel volume `qwen4-basalt-nvfp4`. Verifica la firma Minisign del manifest di release, la corrispondenza di commit e hash Linux x64, la base CUDA, uv e il lockfile. Basalt riserva otto token interni. Mantieni `--max-context 262152` per renderne utilizzabili 262.144.
- Verifica upstream Qwen e aggiornamento della testa MTP, modello derivato, eventuale calibrazione, metadati LFS e tutti gli hash prima del caricamento. I digest verificano l'identità dei file pubblicati, non certificano la conversione. Se una verifica fallisce fermati indicando il file. Chiedi prima di adottare altri fork, motori o pesi.

## Controlli

1. Esegui `docker compose config --quiet`, `docker compose config --images`, `git diff --check` e `git status --short --branch`. Controlla GPU, CLI, revisione dell'immagine, [SHA256SUMS](SHA256SUMS) nel volume e che il contesto effettivo sia quello richiesto.
2. Verifica `docker compose ps`, `/health`, `/v1/models` autenticato e che la stessa POST a `/v1/chat/completions` senza chiave restituisca 401. Le prove di generazione devono usare solo il contesto richiesto. Non sostituire una richiesta lunga fallita con una breve.
3. Controlla pressione su Windows e WSL, swap, GPU, `memory.events` del servizio. Ferma il solo servizio se la VM entra in stallo. Distingui sempre avvio, dimensione configurata e prova riuscita. Riporta token letti davvero, cache, velocità di lettura e generazione, primo frammento, primo testo, tempo totale e recupero dei tre codici. Registra eventuali errori o prove incomplete.
4. Se la prova non funziona, salva configurazione e risultati nel ramo della prova e torna a un servizio funzionante. Ripristina WSL dopo ogni collaudo temporaneo. Verifica nuovamente servizio, branch e URL. La prova storica Magnitude (`788f30b`) usava la VM maggiorata e un contratto API differente.

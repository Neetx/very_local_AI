# Istruzioni per gli agenti

## Scopo e branch

- La macchina di riferimento è Windows 11 con RTX 5070 Ti da 16 GB, Ryzen 5 3600 e 16 GB di RAM. Mantieni Docker Desktop con WSL 2 e container Linux. Non modificare la memoria di WSL o il sistema host senza autorizzazione. L'eventuale aumento a 10 GiB per queste prove è temporaneo.
- Mantieni lo slot con 262.144 token utili per tutti i test, anche con input brevi. Un ramo `prova/<motore>-<variante>-262k` per ogni configurazione nuova. Prima usa `git status --short --branch`. Mantieni invariata la configurazione di `main`. Se è richiesto un confronto, allinea i risultati in [RISULTATI.md](RISULTATI.md) anche su `main`. Conserva i branch finché l’utente non ne richiede la rimozione. Un cambio di branch non cambia il server in esecuzione.
- Un servizio `llm`, uno slot di testo, GPU NVIDIA, alias `qwen4`, API OpenAI `http://127.0.0.1:8080/v1`. Mantieni in [compose.yaml](compose.yaml) la configurazione reale, in [Dockerfile](Dockerfile) la build e nel [README](README.md) i comandi PowerShell e Docker riproducibili senza wrapper. Mantieni [chat.json](chat.json) e [coding-agent.json](coding-agent.json) coerenti con il motore.
- Solo dopo aver convalidato il formato, ripeti i test brevi con i prompt invariati. Per i registri a tre codici usa 16.316, 131.072 e 262.000 token di input. Tieni distinto il registro con un solo codice, che usa il profilo chat. Per il coding simula solo il risultato di `read_file` indicato nel README. Verifica il riuso nel turno di correzione.
- La chat usa reasoning low con budget 2.048 e uscita totale 8.192. Il coding usa high con budget 8.192 e uscita totale 32.768. I budget sono inclusi nell'uscita. Il test di saturazione usa invece 262.000 token di ingresso formattato e fino a 144 di uscita, low e 48 richiesti per il ragionamento. Registra il conteggio effettivo perché Basalt può superare il budget durante la chiusura del ragionamento.

## Controllo negativo sul formato

- Questo ramo confronta il lettore Basalt 0.10.0 con i tre GGUF Q2_K verificati in `qwen4-models`. Esegui solo il controllo isolato del [README](README.md). Fermati se un hash diverge o il lettore rifiuta il formato. Non avviare il servizio né sostituire i file con NVFP4, STQ o altri pesi.
- Non stampare segreti, log, risposte integrali, ragionamento o pesi. Non aprire porte o eseguire azioni generate. Conserva volumi, modelli e file locali. Non caricare cache di altri motori.
- Verifica la firma del manifest e i digest della release. Usa `docker compose config --quiet`, `docker compose config --images`, `git diff --check` e `git status --short --branch`. Registra il fallimento e torna a un profilo funzionante. Nessuna misura di generazione se il lettore fallisce.

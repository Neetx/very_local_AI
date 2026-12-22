# Istruzioni per gli agenti

Su `prova/basalt-q2k-kv-nvfp4-262k` prova solo `--kv nvfp4` con il pack Q2_K convertito e lo slot da 262.144 token utili. Usa la stessa console locale e i medesimi profili di `main`. Il volume degli stati è dedicato a questo formato. Non montare il volume INT8. Dopo la prova ripristina il servizio di `main`.

## Documentazione e pubblicazione

- Mantieni solo `README.md` per installazione e uso del branch, `AGENTS.md` per le istruzioni agli agenti ed [EXPERIMENTS.md](EXPERIMENTS.md) per revisioni, parametri, comandi di misura, esiti e limiti. Aggiorna i collegamenti alle sezioni e mantieni il confronto comune ai cinque branch.
- Prima di pubblicare controlla i file in staging, i branch da distribuire e la loro cronologia. Verifica che le chiavi locali siano ignorate, che i modelli restino fuori da Git e che nessun file privato entri nella build. Non stampare segreti nei controlli. Se trovi una credenziale, interrompi la pubblicazione, identifica il percorso e segnala la necessità di revoca o rotazione senza riportarne il valore.

## Organizzazione degli esperimenti

- Il profilo predefinito di `main` è Basalt Q2_K convertito con 262.144 token utili. Mantieni un branch permanente per motore, incluso `motore/basalt`. La versione precedente di `main` con llama.cpp è nel commit `bff8a97`. [EXPERIMENTS.md](EXPERIMENTS.md#revisioni-per-motore) collega ogni prova alla propria revisione e ai risultati.
- Usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova dopo `git status --short --branch`. Registra parametri, comandi, limiti ed esiti. Controlli diversi sulla stessa configurazione possono condividere il branch.
- Alla chiusura, conserva nella cronologia del motore i commit verificati e aggiorna indice e tabelle di confronto. Mantieni i profili in radice salvo richiesta di sostituzione. Prima di rimuovere un branch con autorizzazione verifica il backup e controlla che il commit sia raggiungibile dal branch del motore.
- Il cambio di branch non cambia il container attivo. Al termine di una prova temporanea ripristina `main` con Basalt e verifica servizio, endpoint e finestra utile. Se è già attivo e il lavoro è solo documentale, lascialo in esecuzione.

## Profilo attuale

- Su `main` e `motore/basalt` usa il pack Q2_K convertito per Basalt. Leggi la [motivazione](EXPERIMENTS.md#scelta-attuale-per-il-coding-a-262k). Mantieni separati i benchmark diagnostici a contesto ridotto. Al termine di una prova temporanea ripristina questo servizio salvo diverse istruzioni dell’utente.

- La macchina di riferimento è Windows 11 con RTX 5070 Ti da 16 GB, Ryzen 5 3600 e 16 GB di RAM. Mantieni Docker Desktop con WSL 2 e container Linux. Non modificare la memoria di WSL o il sistema host senza autorizzazione. L'eventuale aumento a 10 GiB per queste prove è temporaneo.
- Mantieni lo slot con 262.144 token utili per tutti i test, anche con input brevi. Un ramo `prova/<motore>-<variante>-262k` per ogni configurazione nuova. Prima usa `git status --short --branch`. Modifica il profilo predefinito di `main` solo su richiesta esplicita. Se è richiesto un confronto, allinea i risultati in [Risultati a confronto](EXPERIMENTS.md#risultati-a-confronto) anche su `main`. Conserva i branch finché l’utente non ne richiede la rimozione. Un cambio di branch non cambia il server in esecuzione.
- Un servizio `llm`, uno slot di testo, GPU NVIDIA, alias `qwen4`, API OpenAI `http://127.0.0.1:8080/v1`. Mantieni in [compose.yaml](compose.yaml) la configurazione reale, in [Dockerfile](Dockerfile) la build e nel [README](README.md) i comandi PowerShell e Docker riproducibili senza wrapper. Mantieni [chat.json](chat.json) e [coding-agent.json](coding-agent.json) coerenti con il motore.
- Ripeti i test brevi con i prompt invariati. Per i registri a tre codici usa 16.316, 131.072 e 262.000 token di input. Tieni distinto il registro con un solo codice, che usa il profilo chat. Per il coding simula solo il risultato di `read_file` indicato nel README. Verifica il riuso nel turno di correzione.
- La chat usa reasoning low con budget 2.048 e uscita totale 8.192. Il coding usa high con budget 8.192 e uscita totale 32.768. I budget sono inclusi nell'uscita. Il test di saturazione usa invece 262.000 token di ingresso formattato e fino a 144 di uscita, low e 48 richiesti per il ragionamento. Registra il conteggio effettivo perché Basalt può superare il budget durante la chiusura del ragionamento.

## Persistenza a 262k

- `motore/basalt` parte da `0b98ff2`. Per il confronto con llama.cpp usa la sequenza di cinque turni in [Cache persistente](EXPERIMENTS.md#cache-persistente-e-coding) con i budget ridotti per ciascun turno, ragionamento high e temperatura zero. I profili JSON ordinari non cambiano. Le misure brevi sono storiche.
- Lo stato risiede sul volume esterno `qwen4-basalt-kv-q2k-nvfp4-a4cfc94f` nella directory `/state/conversations`, UID 1000 e modo 0700. Per una nuova preparazione usa un altro volume vuoto. Mai sovrascrivere o importare dati da altri test.
- Consenti nuove scritture solo nella preparazione sintetica con `BASALT_KV_WRITE_FROM=260760`, un solo client e un solo token di uscita raw. Non usare zero come limite. Prima delle chat togli la variabile e ricrea il container. Conferma la soglia 262153 superiore al contesto e il contatore di scritture invariato. La directory resta scrivibile e i token possono rivelare il testo.
- Attendi `loaded=true`. Conferma il cambio di container. Prima della prima chat evita altre generazioni. Confronta le metriche Prometheus per letture da disco, token recuperati e tempi con i contatori della richiesta. Il tempo interno di ripristino è già incluso nel primo turno. Annota distintamente tempi di preparazione, salvataggio, ripresa, uso di memoria e controlli funzionali. Dopo la prova verifica che servizio e branch corrispondano.
- Documenta la prova in [Prove Q2_K](EXPERIMENTS.md#prove-con-i-gguf-q2_k) separatamente dai due motori che leggono i GGUF originali. Mantieni sincronizzati [Cache persistente](EXPERIMENTS.md#cache-persistente-e-coding) e [Risultati a confronto](EXPERIMENTS.md#risultati-a-confronto) per il confronto. Tieni separate le varianti sperimentali finché non vengono scelte per `main`.

## Sicurezza

- Solo binding locale, autenticazione con Docker secret, UID non privilegiato, root e pesi in sola lettura. Su `main` e `motore/basalt` la console web nativa con chat e controlli del modello è autorizzata solo su `127.0.0.1:8081`, con lo stesso `--api-key-file` dell'API su `127.0.0.1:8080`. Mantieni i due binding Docker espliciti su loopback, senza wildcard sull'host né CORS aperto. Non esporre altre UI amministrative. Evita download automatici del server, strumenti attivi, shell e MCP. Se richiesto, consulta Salty solo con i tre strumenti di lettura. Verifica le proposte sulla versione installata e separale dai risultati misurati. Non eseguire le azioni generate.
- Non stampare o versionare chiavi, configurazioni private, log, dump, prompt privati, risposte integrali, ragionamento o pesi. Non eliminare né sovrascrivere copie in `models` o volumi. Mantieni i nomi dei volumi separati tra le prove e un contesto di build che escluda i dati.
- Usa il pack locale Q2_K compatibile nel volume `qwen4-basalt-q2k-compat-a4cfc94f`. Rigeneralo solo da un volume vuoto e tramite la sezione [Conversione locale](README.md#conversione-locale-di-qwen4-per-basalt). Escludi MTP e vision. Controlla tutti i tensori con `--verify`, senza saltare i confronti. Nessun altro modello da scaricare. Verifica la firma Minisign del manifest di release, la corrispondenza di commit e hash Linux x64, la base CUDA, uv e il lockfile. Basalt riserva otto token interni. Mantieni `--max-context 262152` per renderne utilizzabili 262.144.
- Verifica upstream Qwen, modello derivato, eventuale calibrazione, metadati LFS e tutti gli hash prima del caricamento. I digest verificano l'identità dei file pubblicati, non certificano la conversione. Se una verifica fallisce fermati indicando il file. Chiedi prima di adottare altri fork, motori o pesi.

## Controlli

1. Esegui `docker compose config --quiet`, `docker compose config --images`, `git diff --check` e `git status --short --branch`. Controlla GPU, CLI, revisione dell'immagine, [SHA256SUMS](SHA256SUMS) nel volume e che il contesto effettivo sia quello richiesto.
2. Verifica `docker compose ps`, `/health`, `/v1/models` autenticato e che la stessa POST a `/v1/chat/completions` senza chiave restituisca 401. Le prove di generazione devono usare solo il contesto richiesto. Non sostituire una richiesta lunga fallita con una breve.
3. Controlla pressione su Windows e WSL, swap, GPU, `memory.events` del servizio. Ferma il solo servizio se la VM entra in stallo. Distingui sempre avvio, dimensione configurata e prova riuscita. Riporta token letti davvero, cache, velocità di lettura e generazione, primo frammento, primo testo, tempo totale e recupero dei tre codici. Registra eventuali errori o prove incomplete.
4. Se la prova non funziona, salva configurazione e risultati nel ramo della prova e torna a un servizio funzionante. Ripristina WSL dopo ogni collaudo temporaneo. Verifica nuovamente servizio, branch e URL. La prova storica Magnitude (`788f30b`) usava la VM maggiorata e un contratto API differente.

## Verifica della console locale

- Controlla entrambe le pubblicazioni Docker e gli indirizzi in ascolto su Windows. L'ascolto su `0.0.0.0` è interno al container. La pagina di sblocco su 8081 è pubblica sul solo PC. Senza chiave o con chiave errata, `/api/monitor` sulla 8081 e `/v1/models` sulla 8080 devono dare 401.
- Usa il secret locale in una sessione isolata del browser senza mostrarlo, copiarlo in URL, inserirlo nella riga di comando o salvarlo in file di prova. Verifica una chat sintetica con Salty disattivato. Non azionare i controlli di gestione. Evita richieste preliminari durante le misure di ripristino.

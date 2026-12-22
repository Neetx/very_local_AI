# Qwen4 con Basalt Q2_K e cache KV NVFP4 a 262k

**Branch sperimentale `prova/basalt-q2k-kv-nvfp4-262k`.** Il profilo usa lo stesso pack Q2_K convertito di `main` e una cache KV in `nvfp4`. Le altre impostazioni di inferenza restano invariate. Il volume dedicato è `qwen4-basalt-kv-q2k-nvfp4-a4cfc94f`. Non usare il volume INT8 e non importare vecchi stati. Per ripetere i cinque turni segui [il protocollo di confronto](EXPERIMENTS.md#salty-e-la-cache-kv-a-262k) e la [preparazione del prefisso](EXPERIMENTS.md#preparare-il-prefisso-su-basalt). Se lo stato esiste, salta la preparazione e passa al [ripristino](EXPERIMENTS.md#ripristinare-su-basalt).

[Prima installazione](#prima-installazione) · [Avvio](#avvio-con-il-pc-già-preparato) · [Chat web](#chat-dal-browser) · [Esperimenti](EXPERIMENTS.md) · [Istruzioni per gli agenti](AGENTS.md)

**`main` avvia Basalt 0.10.0 con Qwen4-35B-A3B Q2_K convertito e 262.144 token utili.** Il branch dedicato è `motore/basalt`. Per usare i GGUF originali con llama.cpp e persistenza dello slot vedi `motore/llama-cpp`. La vecchia configurazione base è conservata nel commit `bff8a97`.

| Impostazione del client OpenAI | Valore |
|---|---|
| Chat web | [Apri Basalt su questo PC](http://127.0.0.1:8081/) |
| URL di base dell'API | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave | Contenuto del file locale `api-key.txt`, escluso da Git |
| Profili | [Chat](chat.json) e [coding agent](coding-agent.json) |
| Capacità | Una richiesta alla volta, 262.144 token complessivi tra input formattato, ragionamento e risposta |

## Chat dal browser

1. Sul PC che esegue Docker apri **[http://127.0.0.1:8081/](http://127.0.0.1:8081/)**.
2. Nella schermata di sblocco incolla in **Chiave API** il contenuto di `api-key.txt` nella radice del repository. Usa il solo valore, senza il prefisso `Bearer`, poi premi **Invio**. È la stessa chiave dei client OpenAI.
3. Seleziona **Chat** nella barra superiore. Lascia **Salty disattivo** per parlare direttamente con Qwen4 senza strumenti. Scrivi il messaggio e premi **Invio**. Per ricominciare usa **Nuova chat**.

**Salty** è l’assistente di diagnostica della console. Usa il modello caricato per leggere lo stato e consultare i manuali di Basalt. Non modifica il server. Per i risultati del confronto vedi [i consigli di Salty a 262k](EXPERIMENTS.md#salty-e-la-cache-kv-a-262k).

La [console integrata di Basalt](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/console.md#the-top-bar) include anche metriche, log e controlli del modello. Chi possiede la chiave può accedere anche a queste funzioni. La chiave resta nella sessione della scheda e non va inserita nell'URL. Chiudi la scheda quando hai finito.

La pagina di sblocco e il controllo di salute sono raggiungibili senza autenticazione. Dati della console e generazione richiedono la chiave. Docker pubblica entrambe le porte solo su `127.0.0.1`. Basalt usa la porta 8081 per il browser e la 8080 per l'API. Un 404 aprendo la radice della 8080 è previsto. Per controllare il servizio apri [lo stato dell'API](http://127.0.0.1:8080/health).

## Avvio con il PC già preparato

Dalla radice del repository, con Docker Desktop attivo e il pack già verificato, usa PowerShell. Se il servizio è già sano e pubblica entrambe le porte locali, basta controllare lo stato con `docker compose ps`. Se vedi solo la porta 8080, applica il nuovo Compose con il comando di avvio qui sotto a richieste concluse.

```powershell
git status --short --branch
docker compose config --quiet
docker compose up -d --no-build --pull never llm
docker compose ps
```

Per l'uso quotidiano lascia `BASALT_KV_WRITE_FROM` e `BASALT_Q2K_KV_VOLUME` non impostate. Il servizio può recuperare lo stato sintetico esistente. La soglia ordinaria impedisce il salvataggio automatico delle nuove chat su disco.

## Risultati di riferimento con KV INT8

Con RTX 5070 Ti da 16 GB e 16 GB di RAM i cinque turni di coding hanno richiesto 26,850 s con ripristino e 19,085 s a caldo. Per i limiti delle prove sintetiche, l'uso dello swap e le trasformazioni dei pesi leggi [la scelta del profilo](EXPERIMENTS.md#scelta-attuale-per-il-coding-a-262k) e il [confronto Q2_K](EXPERIMENTS.md#confronto-operativo-a-262k).

[Indice delle prove](EXPERIMENTS.md#revisioni-per-motore) · [Misure di I/O](EXPERIMENTS.md#letture-e-scritture-su-disco) · [Cache persistente](EXPERIMENTS.md#cache-persistente-e-coding) · [Benchmark di Tandem](EXPERIMENTS.md#replica-del-benchmark-tandem)

## Prima installazione

Usa PowerShell 7.4 o successivo, Docker Desktop con WSL 2 e container Linux, driver NVIDIA con supporto CUDA e una GPU compatibile con Basalt. Per una nuova macchina servono circa 57 GB per i GGUF e il pack, oltre a immagini Docker, cache e spazio di lavoro.

1. Prepara la chiave e controlla la configurazione con il blocco seguente.
2. Segui la sezione [Conversione locale](#conversione-locale-di-qwen4-per-basalt) per preparare l’immagine, verificare i tre GGUF di ggml-org e ottenere il pack locale. Il server legge `qwen4-basalt-q2k-compat-a4cfc94f` in sola lettura.
3. Prepara il [volume di stato](#volume-di-stato-e-servizio) e verifica l’API.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
docker compose config --quiet
docker compose config --images
```

## Conversione locale di Qwen4 per Basalt

Profilo predefinito di `main` e branch dedicato `motore/basalt`. Il punto di partenza sono i tre GGUF di ggml-org verificati nel volume `qwen4-models`. La release Basalt 0.10.0 non li legge direttamente. Il commit `0b98ff2` riproduce il rifiuto del formato. Il profilo usa il [convertitore ufficiale](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/convert.py) e non richiede altri modelli.

### Verifiche e isolamento

Usa PowerShell 7.4 o successivo. Servono Docker Desktop con WSL 2, i GGUF, l’immagine server verificata e spazio su disco per un altro pack da circa 29 GB. Esegui i comandi su questo ramo. [Dockerfile](Dockerfile) verifica il manifest firmato della release. La firma Minisign copre il manifest della release. Il sorgente del convertitore è un archivio separato. Abbiamo verificato che il tag v0.10.0 e la revisione dichiarata coincidano e fissato il digest del sorgente nel [Dockerfile del convertitore](Dockerfile.convert). Il commit è privo di firma. La build confronta anche il lockfile e il manifesto Python con quelli della release. L’esecuzione del convertitore avviene senza GPU, rete, secret o scrittura sui GGUF.

### Immagine e pesi di origine

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Da PowerShell nella cartella del repository, con il secret creato nel passaggio precedente, compila l'immagine solo se manca. La build controlla il manifest firmato della release. Il convertitore ha un'immagine distinta.

```powershell
docker compose build llm
if ($LASTEXITCODE) {throw 'Build del server non riuscita'}
```

Se il volume `qwen4-models` contiene già i tre file, salta il blocco seguente e passa alla verifica. Crea il volume solo se manca. La copia o il download usa UID 0 per scrivere nel volume vuoto. Il server usa l'utente 1000.

```powershell
$image = docker compose config --images
if ('qwen4-models' -in (docker volume ls -q)) {throw 'Volume già presente, verificare prima il contenuto'}
docker volume create qwen4-models
if ($LASTEXITCODE) {throw 'Volume non creato'}
```

Ora scegli una delle due fonti per il volume vuoto nella stessa sessione PowerShell. Se hai le copie locali in `models`, usa questo comando senza rete.

```powershell
docker run --rm --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image --update=none /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
if ($LASTEXITCODE) {throw 'Copia non completata'}
```

Se le copie locali mancano, scarica i tre file direttamente nel volume.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
if ($LASTEXITCODE) {throw 'Download non completato'}
```

In caso di trasferimento interrotto accertati che i file parziali siano della stessa revisione e ripeti solo il comando `docker run` con `-C -`. Non sovrascrivere file di un'altra origine. Servono tre esiti `OK` per [SHA256SUMS](SHA256SUMS) prima della conversione.

### Verifica dei GGUF e build del convertitore

```powershell
$image = 'local-ai/basalt:0.10.0-a4cfc94f'
docker run --rm --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}

$convert='local-ai/basalt-convert:0.10.0-a4cfc94f'
$src='/models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf'
$volume='qwen4-basalt-q2k-compat-a4cfc94f'
$dst='/out/pack/Qwen4-35B-A3B-Q2_K-compat.basalt'
$safe=@('run','--rm','--pull','never','--network','none','--read-only','--cap-drop','ALL','--security-opt','no-new-privileges','--user','1000:1000','--cpus','2','--memory','2g','--memory-swap','2g','--tmpfs','/tmp:rw,nosuid,nodev,size=128m','-v','qwen4-models:/models:ro')

docker build --network=none --pull=false -t $convert -f Dockerfile.convert .
if ($LASTEXITCODE) {throw 'build'}
```

### Prova senza scritture sul volume

La prima esecuzione è attesa fallire se le proiezioni non hanno il tipo richiesto. Con il flag di compatibilità deve completarsi e produrre la stima delle sezioni e delle dimensioni. In questa versione il convertitore [dequantizza le proiezioni incompatibili e le arrotonda a BF16](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/model_sections.py#L226-L251).

```powershell
docker @safe $convert --gguf $src --out /tmp/control.basalt --no-vision --dry-run
$LASTEXITCODE
docker @safe $convert --gguf $src --out /tmp/control.basalt --no-vision --dry-run --compat-bf16
if ($LASTEXITCODE) {throw 'controllo preliminare'}
```

### Conversione ed esame del pack

Non usare `--force`. Se il volume esiste già con un pack completo, passa alla verifica. La nuova cartella privata viene inizializzata come root solo la prima volta. La conversione e la verifica usano UID 1000. Non eseguire contemporaneamente la conversione e una generazione sul PC di riferimento.

```powershell
if ($volume -in (docker volume ls -q)) {throw 'volume esistente'}
docker volume create $volume
if($LASTEXITCODE){throw 'volume'}
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${volume}:/out" --entrypoint /usr/bin/install $convert -d -m 700 -o 1000 -g 1000 /out/pack
if($LASTEXITCODE){throw 'permessi'}

docker @safe -v "${volume}:/out" $convert --gguf $src --out $dst --no-vision --compat-bf16 --workers 1
if ($LASTEXITCODE) {throw 'conversione'}
docker @safe -v "${volume}:/out" --entrypoint chmod $convert 600 $dst
if ($LASTEXITCODE) {throw 'permessi del pack'}
```

Esegui il controllo di tutte le sezioni e dei tensori sorgente anche quando il pack locale esiste già. L’[algoritmo di verifica](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/verify_pack.py#L407-L450) applica le trasformazioni dichiarate nel pack. Superare questa verifica attesta la correttezza della conversione. Le proiezioni arrotondate rimangono diverse dai GGUF.

```powershell
docker @safe -v "${volume}:/out:ro" $convert --verify $dst --gguf $src --workers 1
if ($LASTEXITCODE) {throw 'verifica'}
$hash=docker @safe -v "${volume}:/out:ro" --entrypoint sha256sum $convert $dst
if($LASTEXITCODE){throw 'sha256'}
$hash

$probe='import json,sys,collections; from tools.model_file import ModelFile; p=ModelFile(sys.argv[1]); c=json.loads(p.read("meta"))["conversions"]["tensors"]; print("conversioni",len(c)); print(collections.Counter((r["src_type"],r["dst_type"],r["exact"]) for r in c));print(collections.Counter(r["name"].split(".")[-2] for r in c if not r["exact"]));print("sezioni",sorted(p.names()))'
docker @safe -v "${volume}:/out:ro" --entrypoint /opt/basalt/.venv/bin/python $convert -c $probe $dst
if($LASTEXITCODE){throw 'metadati'}
```

Fermati se il verificatore non restituisce `verify: OK`, se trova differenze o se salta tensori. L’hash del file ottenuto identifica una singola conversione. Ripeti il controllo semantico su ogni build. Conserva separati gli hash dei tre GGUF di ingresso e l’hash del risultato.

### Risultato sul PC di riferimento

Il controllo senza `--compat-bf16` fallisce su `hc_attn_up` e altre proiezioni Q8_0. Con il flag, 107,443 s per la conversione e 80 s per la verifica. Totale di 12 sezioni e 29.028.537.341 byte. I GGUF di origine pesano 27.864.673.920 byte. La differenza è di 1.163.863.421 byte, circa il 4,18%. SHA-256 locale del pack `de657d15ae8dda435b271f015631093616f94627d62e23cf3c33185daf4d01ca`.

Il controllo ufficiale ha convalidato 1.022 tensori, 0 differenze rispetto alla conversione prevista e nessun confronto saltato. La sezione esperti usa 120 tensori e 12,188 GiB. I metadati riportano 202 trasformazioni. 80 passaggi F32 verso BF16 sono esatti. 121 passaggi da Q8_0 a BF16 e un passaggio da BF16 a F16 sono marcati come non esatti. I 122 casi interessano `hc_attn_up`, `hc_attn_down`, `hc_attn_inject`, `ple_value` e `ple_conv1d`. Nessun tensore degli esperti è nell’elenco delle conversioni con arrotondamento. Non sono presenti sezioni per MTP o altri draft. La dimensione delle sezioni e il numero delle conversioni non misurano la qualità delle risposte.

## Volume di stato e servizio

La chat e l'API usano lo stesso servizio `llm` e lo stesso modello `qwen4`. Mantieni una sola richiesta alla volta. Basalt riserva 8 token e riceve `--max-context 262152`. Usiamo `--kv int8`, la modalità a otto bit del server. Ha una rappresentazione diversa da `q8_0` di llama.cpp. Il pack non include teste ausiliarie. `--spec 0` e `--suffix-draft 0` disabilitano la speculazione. I profili [chat](chat.json) e [coding agent](coding-agent.json) mantengono i loro budget ordinari. Per i cinque turni valgono i limiti ridotti di [Cache persistente](EXPERIMENTS.md#turni-di-coding).

Al primo avvio crea un volume separato. Se è già presente, il blocco seguente ne verifica solo il proprietario e i permessi. Le directory di stato non vanno scambiate tra pack.

```powershell
$image = docker compose config --images
$state = 'qwen4-basalt-kv-q2k-nvfp4-a4cfc94f'
if ($env:BASALT_Q2K_KV_VOLUME) { $state = $env:BASALT_Q2K_KV_VOLUME }
$existing = docker volume ls -q
if ($LASTEXITCODE) {throw 'Impossibile controllare i volumi'}
if ($state -notin $existing) {
    docker volume create $state
    if ($LASTEXITCODE) {throw 'volume'}
    docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/conversations
    if ($LASTEXITCODE) {throw 'permessi'}
}
docker run --rm --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/conversations
if($LASTEXITCODE){throw 'stat'}
```

Verifica `700 1000:1000`. La cartella è privata ma lo stato non è cifrato. Usala solo per il prefisso sintetico. Per l'uso ordinario è sufficiente un volume inizialmente vuoto. La preparazione facoltativa del benchmark usa la soglia `BASALT_KV_WRITE_FROM=260760` nella sola fase con una richiesta raw, prima di ogni chat. Segui [Preparare il prefisso su Basalt](EXPERIMENTS.md#preparare-il-prefisso-su-basalt) e [Ripristinare su Basalt](EXPERIMENTS.md#ripristinare-su-basalt), sostituendo il nome del volume, la variabile del volume con `BASALT_Q2K_KV_VOLUME` e il ramo con quello di questo README. Non trasferire file della prova NVFP4. Per il servizio ordinario avvia con la soglia predefinita che impedisce nuovi salvataggi.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
docker compose up -d --no-build --pull never --wait --wait-timeout 180 llm
if ($LASTEXITCODE) {throw 'Server non pronto'}
docker compose ps
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$health=Invoke-RestMethod "$api/health" -NoProxy -MaximumRedirection 0
$health | Select-Object status,loaded
if (!$health.loaded) {throw 'Caricamento non completato'}
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

Attendi `loaded=true` e controlla che `/v1/models` riporti `qwen4` e `context_length` pari a **262.152**. Il valore include otto token riservati dal server. Restano **262.144 token utili** per messaggi formattati, ragionamento e risposta. Se il caricamento è rifiutato, non ridurre la finestra per ottenere un risultato. Arresta con `docker compose stop llm`. Per tornare al profilo dei GGUF originali, dopo aver salvato le modifiche usa `git switch motore/llama-cpp` e `docker compose up -d --no-build --pull never llm`.

## Nuove prove

Prima di una nuova variante controlla `git status --short --branch` e crea un branch temporaneo `prova/<motore>-<variante>`. Registra configurazione, comandi, dati e limiti. Alla chiusura conserva le revisioni nel branch del motore come indicato nell’[indice](EXPERIMENTS.md#chiusura-delle-prove). Per cambiare il profilo predefinito su `main` serve una decisione esplicita. Git non cambia il server in esecuzione.

## Verifica della chat web

Il 22 dicembre 2026 la prova in Edge con sessione temporanea ha confermato lo sblocco con il secret esistente, una risposta aritmetica corretta visibile in Chat e la richiesta della chiave in una nuova scheda indipendente. Il server ha registrato una richiesta con 44 token di input e 38 generati. Nessuno strumento attivo. I dati della console e l'elenco dei modelli hanno restituito HTTP 401 sia senza chiave sia con una chiave errata, HTTP 200 con la chiave configurata. Una POST di chat anonima ha restituito 401.

Per controllare la pubblicazione locale usa PowerShell. Le due righe devono indicare rispettivamente `127.0.0.1:8080` e `127.0.0.1:8081`.

```powershell
docker compose port llm 8080
docker compose port llm 8081
```

## File da mantenere privati

Genera la chiave solo sul PC che esegue il servizio. I file `api-key.txt` e `.env.magnitude.json` restano locali anche quando cambi branch. Mantieni separati i due segreti. Prima di condividere modifiche, verifica i file pronti per il commit e controlla che Git ignori entrambe le credenziali. Il secondo comando mostra solo regole e percorsi.

```powershell
git diff --cached --name-only
git check-ignore -v -- api-key.txt .env.magnitude.json
```

Condividi il repository tramite Git. Evita di distribuire la cartella di lavoro come archivio, perché può includere chiavi, pesi, cache o copie di sicurezza. Se una chiave entra nella cronologia, revocala o sostituiscila e rimuovila dalle revisioni interessate prima di condividere il repository. Aggiungere una regola a `.gitignore` lascia invariati i commit precedenti.

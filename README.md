# Qwen4 con Basalt a 262k

Su `main` e `motore/basalt` il servizio locale usa **Qwen4-35B-A3B con pesi Q2_K convertiti e cache KV NVFP4**. Un solo container Linux esegue Basalt 0.10.0 con API compatibili OpenAI e chat web. Per i GGUF originali usa `motore/llama-cpp` o `motore/tandem`. `motore/magnitude` richiede una chiave separata. Il server riserva 8 token e ne offre **262.144 utili** in un solo slot.

| Impostazione del client OpenAI | Valore |
|---|---|
| Chat web | [Apri Basalt su questo PC](http://127.0.0.1:8081/) |
| URL di base dell'API | `http://127.0.0.1:8080/v1` |
| Modello | `qwen4` |
| Chiave | Contenuto del file locale `api-key.txt`, escluso da Git |
| Profili | [Chat](chat.json) e [coding agent](coding-agent.json) |
| Capacità | Una richiesta alla volta, 262.144 token complessivi tra input formattato, ragionamento e risposta |

[Installazione](#installazione) · [Verifica delle API](#verifica-delle-api) · [Esperimenti](EXPERIMENTS.md) · [Agenti](AGENTS.md)

## Avvio rapido

Con immagine, pesi, secret e volumi già pronti, esegui da PowerShell. Al primo utilizzo segui [Installazione](#installazione). Il servizio `llm` sostituisce l’eventuale motore della prova precedente. Attendi che le richieste siano concluse.

```powershell
$env:BASALT_Q2K_KV_VOLUME = $null
$env:BASALT_KV_WRITE_FROM = $null
docker compose config --quiet
if ($LASTEXITCODE) {throw "Controlla Compose"}
docker compose up -d --no-build --pull never llm
docker compose ps
```

Per fermare il servizio usa `docker compose stop llm`. Attendi `loaded=true` nella [verifica](#verifica-delle-api).

## Chat dal browser

1. Sul PC che esegue Docker apri **[http://127.0.0.1:8081/](http://127.0.0.1:8081/)**.
2. Nella schermata di sblocco incolla in **Chiave API** il contenuto di `api-key.txt` nella radice del repository. Usa il solo valore, senza il prefisso `Bearer`, poi premi **Invio**. È la stessa chiave dei client OpenAI.
3. Seleziona **Chat** nella barra superiore. Lascia **Salty disattivo** per parlare direttamente con Qwen4 senza strumenti. Scrivi il messaggio e premi **Invio**. Per ricominciare usa **Nuova chat**.

La [console di Basalt](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/console.md) condivide la chiave dell’API e permette anche di consultare log, metriche e controlli. Salty usa Qwen4 per leggere lo stato e la documentazione. La chiave resta nella sessione della scheda. Chiudila dopo l’uso e non inserire la chiave nell’URL. La pagina di sblocco e [lo stato](http://127.0.0.1:8080/health) sono pubblici sul solo PC.

## Profili per chat e coding agent

| Profilo | Ragionamento | Budget | Uscita massima | Input massimo con tutta l’uscita riservata |
|---|---|---:|---:|---:|
| [Chat](chat.json) | `low` | 2.048 | 8.192 | 253.952 |
| [Coding agent](coding-agent.json) | `high` | 8.192 | 32.768 | 229.376 |

Il budget di ragionamento è incluso nell’uscita. Il limite complessivo comprende template, istruzioni, messaggi, schemi e risultati degli strumenti. Invia i campi del profilo a ogni turno. I due file JSON sono esempi per l’API. Il client simula `read_file` senza leggere file del PC.

Nelle prove su RTX 5070 Ti da 16 GB e 16 GB di RAM, il quinto turno a caldo ha raggiunto una mediana di **80,3 tok/s**. Con 262.000 token nuovi il primo token ha richiesto **66,1 s**. Vedi [misure e limiti](EXPERIMENTS.md#confronto-diretto-fra-kv-int8-e-nvfp4).

## Installazione

Tutti i comandi partono dalla radice del repository in PowerShell 7.4 o successivo. Servono Docker Desktop con WSL 2 e container Linux, virtualizzazione attiva e driver NVIDIA compatibili. Controlla `docker version` e `docker compose version` prima di procedere.

Per i GGUF e il pack servono circa 57 GB, oltre alle immagini Docker, alla cache e allo spazio di lavoro.

Crea la chiave una sola volta. Se esiste già, lo stesso file viene riutilizzato.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
docker compose config --quiet
docker compose config --images
```

### Build locale

La build controlla il manifest firmato con Minisign, la revisione e lo SHA-256 dell’archivio. Eseguila se l’immagine manca.

```powershell
docker compose build llm
if ($LASTEXITCODE) {throw 'Build del server non riuscita'}
```

```powershell
$image = docker compose config --images
docker run --rm --pull never --gpus all --network none --entrypoint nvidia-smi $image -L
```

### Pesi Q2_K

Servono i tre GGUF di ggml-org (27,86 GB). Se `qwen4-models` contiene già i file, passa alla [verifica](#verifica-dei-gguf). Se manca, crea il volume con `docker volume create qwen4-models`. Per un volume vuoto scegli una sola delle due fonti.

**Copia locale** dei tre file dalla cartella `models`.

```powershell
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${PWD}/models:/src:ro" -v qwen4-models:/models --entrypoint cp $image --update=none /src/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00002-of-00003.gguf /src/Qwen4-35B-A3B-Q2_K-00003-of-00003.gguf /models/
if ($LASTEXITCODE) {throw 'Copia non completata'}
```

**Download** dalla revisione fissata. Usa `-C -` solo per riprendere file della stessa origine.

```powershell
$base = 'https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/resolve/06c1bf24df22f0045948928730f4ac8169a81f30'
docker run --rm --no-healthcheck --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v qwen4-models:/models -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/Qwen4-35B-A3B-Q2_K-0000[1-3]-of-00003.gguf"
if ($LASTEXITCODE) {throw 'Download non completato'}
```

### Verifica dei GGUF

Controlla i tre hash in [SHA256SUMS](SHA256SUMS) prima di caricare il modello. Fermati se manca un file o se un hash non corrisponde.

```powershell
$image = docker compose config --images
docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

### Conversione locale di Qwen4 per Basalt

Basalt 0.10.0 legge il pack `.basalt`. Il [convertitore ufficiale](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/convert.py) compilato con [Dockerfile.convert](Dockerfile.convert) richiede `--compat-bf16` per le proiezioni di Qwen4. Mantiene i blocchi Q2_K degli esperti. Avvia il convertitore senza rete, GPU o chiavi, nella stessa sessione PowerShell. Se il pack esiste, passa alla verifica dopo aver impostato le variabili e preparato l’immagine.

```powershell
$convert='local-ai/basalt-convert:0.10.0-a4cfc94f'
$src='/models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf'
$volume='qwen4-basalt-q2k-compat-a4cfc94f'
$dst='/out/pack/Qwen4-35B-A3B-Q2_K-compat.basalt'
$safe=@('run','--rm','--pull','never','--network','none','--read-only','--cap-drop','ALL','--security-opt','no-new-privileges','--user','1000:1000','--cpus','2','--memory','2g','--memory-swap','2g','--tmpfs','/tmp:rw,nosuid,nodev,size=128m','-v','qwen4-models:/models:ro')

docker build --network=none --pull=false -t $convert -f Dockerfile.convert .
if ($LASTEXITCODE) {throw 'build'}
```

Per un pack nuovo, esegui il controllo di compatibilità prima di creare il volume.

```powershell
docker @safe $convert --gguf $src --out /tmp/control.basalt --no-vision --dry-run --compat-bf16
if ($LASTEXITCODE) {throw 'controllo preliminare'}
```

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

Verifica ogni pack, anche se già presente. Richiedi `verify: OK`, nessuna differenza rispetto alle conversioni dichiarate e nessun confronto saltato. Il digest della build di riferimento è in [EXPERIMENTS.md](EXPERIMENTS.md#basalt).

```powershell
docker @safe -v "${volume}:/out:ro" $convert --verify $dst --gguf $src --workers 1
if ($LASTEXITCODE) {throw 'verifica'}
$hash=docker @safe -v "${volume}:/out:ro" --entrypoint sha256sum $convert $dst
if($LASTEXITCODE){throw 'sha256'}
$hash
```

### Volume di stato

Il servizio usa il volume esterno `qwen4-basalt-kv-q2k-nvfp4-a4cfc94f`. Il blocco crea la cartella privata solo sul volume nuovo. Su quello esistente controlla proprietario e permessi. Non importare stati da altri formati o versioni.

```powershell
$image = docker compose config --images
$state = 'qwen4-basalt-kv-q2k-nvfp4-a4cfc94f'
$existing = docker volume ls -q
if ($LASTEXITCODE) {throw 'Impossibile controllare i volumi'}
if ($state -notin $existing) {
    docker volume create $state
    if ($LASTEXITCODE) {throw 'volume'}
    docker run --rm --no-healthcheck --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/conversations
    if ($LASTEXITCODE) {throw 'permessi'}
}
docker run --rm --no-healthcheck --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/conversations
if($LASTEXITCODE){throw 'stat'}
```

Verifica `700 1000:1000`. Il contenuto non è cifrato. Salva solo il prefisso sintetico descritto in [EXPERIMENTS.md](EXPERIMENTS.md#preparare-la-sessione). Per la normale chat basta un volume vuoto. La soglia ordinaria di 262.153 token impedisce nuovi salvataggi e consente di leggere lo stato di prova. Il vecchio volume INT8 rimane separato.

Procedi con [Avvio rapido](#avvio-rapido) e [Verifica delle API](#verifica-delle-api).

## Verifica delle API

Attendi che il server sia pronto. La POST anonima deve restituire HTTP 401. Nelle misure di ripristino salta la chat di esempio, che occuperebbe lo slot.

```powershell
$api = 'http://127.0.0.1:8080'
$base = "$api/v1"
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$health = Invoke-RestMethod "$api/health" -NoProxy -MaximumRedirection 0
$health | Select-Object status, loaded
if (!$health.loaded) {throw 'Modello non pronto'}
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
(Invoke-RestMethod "$api/metrics" -Headers $headers -NoProxy -MaximumRedirection 0).engine | Select-Object kv,context,batch_slots
$anon = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType application/json -InFile .\chat.json -NoProxy -MaximumRedirection 0 -SkipHttpErrorCheck
if ($anon.StatusCode -ne 401) {throw 'Verifica autenticazione'}
```

Verifica `qwen4`, `kv=nvfp4`, un solo slot e `context_length=262152`. Basalt riserva otto token. I 262.144 restanti sono utilizzabili. Per controllare le porte usa `docker compose port llm 8080` e `docker compose port llm 8081`. Entrambe devono mostrare `127.0.0.1`.

Per la prova breve verifica l’orario atteso nella stessa sessione PowerShell. Per il secondo turno di coding usa [la procedura sintetica](EXPERIMENTS.md#misure-brevi).

```powershell
$chat = Invoke-RestMethod "$base/chat/completions" -Headers $headers -Method Post -ContentType application/json -InFile .\chat.json -NoProxy -MaximumRedirection 0
$chat.choices[0].message.content -match '11[:.]30'
$chat.usage | Select-Object prompt_tokens, completion_tokens
```

## Provenienza e verifiche

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

La firma Minisign copre il manifest della release. Il sorgente del convertitore è un archivio separato, fissato per digest e da commit non firmato. Il Dockerfile del convertitore confronta anche lockfile e manifesto Python con la release. Il pack esclude visione e MTP. `--spec 0` e `--suffix-draft 0` disattivano la speculazione.

## File privati e nuove prove

Mantieni locali `api-key.txt`, `.env.magnitude.json`, pesi e stati delle conversazioni. Condividi il repository tramite Git. Prima di pubblicare controlla `git diff --cached --name-only`, la cronologia e `git check-ignore -v -- api-key.txt .env.magnitude.json`. Se una chiave è già stata committata, sostituiscila e bonifica la cronologia prima della pubblicazione.

Per una nuova variante usa `git status --short --branch` e `git switch -c prova/<motore>-<variante>-262k`. Annota parametri, limiti e risultati in [EXPERIMENTS.md](EXPERIMENTS.md). Un cambio di branch lascia invariato il container. A richieste concluse puoi fermarlo con `docker compose stop llm`.

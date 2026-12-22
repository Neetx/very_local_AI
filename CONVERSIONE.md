# Conversione locale di Qwen4 per Basalt

Profilo predefinito di `main` e branch dedicato `motore/basalt`. Il punto di partenza sono i tre GGUF di ggml-org verificati nel volume `qwen4-models`. La release Basalt 0.10.0 non li legge direttamente. Il commit `0b98ff2` riproduce il rifiuto del formato. Il profilo usa il [convertitore ufficiale](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/convert.py) e non richiede altri modelli.

## Verifiche e isolamento

Usa PowerShell 7.4 o successivo. Servono Docker Desktop con WSL 2, i GGUF, l’immagine server verificata e spazio su disco per un altro pack da circa 29 GB. Esegui i comandi su questo ramo. [Dockerfile](Dockerfile) verifica il manifest firmato della release. La firma Minisign copre il manifest della release. Il sorgente del convertitore è un archivio separato. Abbiamo verificato che il tag v0.10.0 e la revisione dichiarata coincidano e fissato il digest del sorgente nel [Dockerfile del convertitore](Dockerfile.convert). Il commit è privo di firma. La build confronta anche il lockfile e il manifesto Python con quelli della release. L’esecuzione del convertitore avviene senza GPU, rete, secret o scrittura sui GGUF.

## Immagine e pesi di origine

| Componente | Riferimento fissato |
|---|---|
| Pesi originali, Apache 2.0 | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/849378c8db0d4537b7c6731738147378729d8920), dichiarati in [`.src_sha`](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/blob/06c1bf24df22f0045948928730f4ac8169a81f30/.src_sha) |
| Conversione diretta | [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/06c1bf24df22f0045948928730f4ac8169a81f30), solo i tre Q2_K. [Log della conversione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/raw/06c1bf24df22f0045948928730f4ac8169a81f30/convert.log) |

Q2_K quantizza a 2 bit alcuni tensori degli esperti e ne conserva altri a precisione superiore. Può perdere accuratezza rispetto a Q4_K_M. Per la [calibrazione](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF#notes) ggml-org ha usato la [matrice di pcuenq](https://huggingface.co/pcuenq/qwen4-imatrix). Quella matrice non serve a runtime. Gli SHA-256 verificano la corrispondenza con i file pubblicati. Non certificano i dati di addestramento o l'intero processo di conversione.

Da PowerShell nella cartella del repository, con il secret creato come da [README](README.md), compila l'immagine solo se manca. La build controlla il manifest firmato della release. Il convertitore ha un'immagine distinta.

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

## Verifica dei GGUF e build del convertitore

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

## Prova senza scritture sul volume

La prima esecuzione è attesa fallire se le proiezioni non hanno il tipo richiesto. Con il flag di compatibilità deve completarsi e produrre la stima delle sezioni e delle dimensioni. In questa versione il convertitore [dequantizza le proiezioni incompatibili e le arrotonda a BF16](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/tools/convert/model_sections.py#L226-L251).

```powershell
docker @safe $convert --gguf $src --out /tmp/control.basalt --no-vision --dry-run
$LASTEXITCODE
docker @safe $convert --gguf $src --out /tmp/control.basalt --no-vision --dry-run --compat-bf16
if ($LASTEXITCODE) {throw 'controllo preliminare'}
```

## Conversione ed esame del pack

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

## Risultato sul PC di riferimento

Il controllo senza `--compat-bf16` fallisce su `hc_attn_up` e altre proiezioni Q8_0. Con il flag, 107,443 s per la conversione e 80 s per la verifica. Totale di 12 sezioni e 29.028.537.341 byte. I GGUF di origine pesano 27.864.673.920 byte. La differenza è di 1.163.863.421 byte, circa il 4,18%. SHA-256 locale del pack `de657d15ae8dda435b271f015631093616f94627d62e23cf3c33185daf4d01ca`.

Il controllo ufficiale ha convalidato 1.022 tensori, 0 differenze rispetto alla conversione prevista e nessun confronto saltato. La sezione esperti usa 120 tensori e 12,188 GiB. I metadati riportano 202 trasformazioni. 80 passaggi F32 verso BF16 sono esatti. 121 passaggi da Q8_0 a BF16 e un passaggio da BF16 a F16 sono marcati come non esatti. I 122 casi interessano `hc_attn_up`, `hc_attn_down`, `hc_attn_inject`, `ple_value` e `ple_conv1d`. Nessun tensore degli esperti è nell’elenco delle conversioni con arrotondamento. Non sono presenti sezioni per MTP o altri draft. La dimensione delle sezioni e il numero delle conversioni non misurano la qualità delle risposte.

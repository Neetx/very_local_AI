# Basalt 0.10.0 con i GGUF Q2_K di llama.cpp

**Prova di compatibilità fallita.** Branch `prova/basalt-q2k-262k` dal commit `73c0fef`. La release locale ha superato il controllo `doctor` ma il motore ha rifiutato il file nella verifica del formato con `not a .basalt model file (bad magic)`, codice 2. Il modello non è arrivato all’inferenza. Nessuna misura di velocità è attribuibile a Basalt Q2_K.

I tre file GGUF di ggml-org sono esattamente quelli di `prova/llama-cpp-cache-262k`. La verifica SHA-256 nel volume `qwen4-models` è riuscita. Il servizio precedente e i volumi delle cache non servono per questo controllo. Non usare `docker compose up` su questo ramo. [Compose](compose.yaml) registra i parametri previsti, mentre la prova esegue il binario direttamente in container isolati, senza aprire porte.

## Ripetere il controllo

Usa PowerShell 7.4 o successivo. Immagine e revisione della build provengono da [Dockerfile](Dockerfile), come nel ramo `prova/basalt-cache-262k`. Il manifest di release è stato verificato con Minisign e i tre hash di archivio, firma e manifest confrontati con quelli fissati. Prepara il volume GGUF come nel README di `prova/llama-cpp-cache-262k`. Non usare il pack NVFP4 per questa misura.

```powershell
git status --short --branch
docker compose config --quiet
$image = docker compose config --images
docker run --rm --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

Dopo tre esiti positivi, confronta il controllo preliminare con il caricamento effettivo. Il singolo ID sintetico serve a invocare il lettore del modello, che fallisce prima di elaborare token. Il tipo KV riguarda la cache, non la quantizzazione dei pesi.

```powershell
$gguf = '/models/Qwen4-35B-A3B-Q2_K-00001-of-00003.gguf'
$opts = @('run','--rm','--pull','never','--network','none','--gpus','all','--read-only','--user','1000:1000','--cap-drop','ALL','--security-opt','no-new-privileges','--tmpfs','/tmp:rw,nosuid,nodev,size=128m','-v','qwen4-models:/models:ro','--entrypoint','/opt/basalt/bin/basalt',$image)
docker @opts doctor --model $gguf --max-context 262152 --vision off
$LASTEXITCODE
$diag = docker @opts --model $gguf --max-context 262152 --kv nvfp4 --max-new 1 --tokens 1 2>&1
$exit = $LASTEXITCODE
"codice=$exit formato_rifiutato=$([bool]($diag -match 'bad magic'))"
```

## Come interpretare l’esito

La [guida a Qwen4](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/models/qwen4-35b-a3b.md) usa un pack dedicato. Il [convertitore del progetto](https://github.com/jesdga95/basalt/blob/v0.10.0/tools/convert/convert.py) ha anche ingressi GGUF. Una conversione con `--compat-bf16` arrotonda proiezioni e cambia la rappresentazione dei pesi. Non abbiamo convertito né scaricato altri pesi. I risultati NVFP4 di [CACHE.md](CACHE.md) sono di una configurazione diversa.

Prima di qualsiasi altra prova crea un branch dedicato con `git switch -c prova/<motore>-<variante>` dal riferimento adatto. Non modificare la configurazione di `main`. Per il confronto con lo stesso GGUF usa il branch `prova/tandem-q2k-cache-262k` o `prova/llama-cpp-cache-262k`.

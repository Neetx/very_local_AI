# Replica di Tandem 0.7.0 con Qwen4 su RTX 5070 Ti

Branch `prova/tandem-070-mtp-w1-16k`. Per il risultato vedi [la misura locale e il confronto con i 266 tok/s](TANDEM.md). Per il coding a 262.144 token vedi [la configurazione Basalt consigliata](RISULTATI.md#scelta-attuale-per-il-coding-a-262k).

Questa è una prova separata con uno slot da 16.384 token, su richiesta esplicita. Usa il server `llama-server` compilato **dal fork Tandem**, i due GGUF UD-Q4_K_XL e la testa MTP Q8_0. Le richieste dei programmi ufficiali W1 e W4 hanno i propri limiti. I profili chat e coding del ramo a 262k non si applicano qui. Il client è temporaneo e si collega solo a 127.0.0.1. Il servizio Compose è sempre e solo `llm`.

## Origine dei file

- Il [Dockerfile](Dockerfile) usa l'archivio verificato del commit [e3c76c5b](https://github.com/ewhacc/tandem.cpp/commit/e3c76c5b21c74beb215fbae27c4e229fa22587e4) e due immagini NVIDIA CUDA 13.2.1 fissate per digest. Compilazione per sm_120 con tre processi e senza rete dopo aver ottenuto i sorgenti e le dipendenze Ubuntu. I pacchetti apt non sono fissati a uno snapshot. GitHub non riporta una firma verificata per il commit. SHA-256 dell'archivio `ac112cd8bea8a3e39e12aafa411294f359c82723a50ad960d056694d7a9ecf41`. Un digest non è una firma.
- I [due shard Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/UD-Q4_K_XL) e la [testa MTP](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/3260a77d6f04ad2a5b227b1915b6a1d148140fad/MTP) occupano 38,25 GB. Usare Q8_0 aggiornata il 7 dicembre, successiva all'[aggiornamento della testa di Qwen](https://huggingface.co/Qwen/Qwen4-35B-A3B/commit/e45bb9529f2e6c3f4c2c91984926a3e1619f296d). La testa DFlash non fa parte di questa prova.
- Unsloth dichiara come base [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B). La quantizzazione dinamica è del distributore, che pubblica anche una matrice di calibrazione. Non servono quella matrice o script remoti in esecuzione. Manca una prova indipendente della revisione esatta usata nella conversione come un riferimento `.src_sha` verificabile. Gli hash corrispondono ai file LFS alla revisione fissata.

## Riproduzione manuale

Usa PowerShell 7.4 o successivo nella directory del repository. Servono Docker Desktop con WSL 2 e container Linux, il driver NVIDIA e spazio nel disco virtuale Docker. Esegui `git status --short --branch` e passa al ramo indicato con la cartella di lavoro pulita. Il cambio di ramo non sostituisce il container in esecuzione. Per una variante nuova crea prima un branch dedicato con `git switch -c prova/<motore>-<variante>`.

```powershell
git switch prova/tandem-070-mtp-w1-16k
docker compose config --quiet
docker compose config --images
docker compose build llm
if ($LASTEXITCODE) { throw 'Build non riuscita' }
docker build -f Dockerfile.bench -t local-ai/tandem-bench:0.7.0-e3c76c5b .
if ($LASTEXITCODE) { throw 'Build client non riuscita' }
$image = docker compose config --images
docker image inspect $image --format '{{.Os}}/{{.Architecture}} {{index .Config.Labels "org.opencontainers.image.revision"}}'
docker run --rm --pull never --network none --gpus all --entrypoint nvidia-smi $image -L
```

Per l'autenticazione usa il file locale `api-key.txt`, escluso da Git e montato come secret. Solo se manca, crealo una volta. Non usare la chiave amministrativa di Magnitude.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
```

### Pesi

Il volume esterno `qwen4-tandem-udq4-mtp` è dedicato a questa variante. Se esiste già con i file completi passa alla verifica. I GGUF di ggml-org nel volume `qwen4-models` e gli altri modelli restano intatti. Non scrivere sopra altri file. Il download richiede accesso a Hugging Face soltanto per questa fase. `-C -` riprende un trasferimento parziale della stessa revisione.

```powershell
$vol = 'qwen4-tandem-udq4-mtp'
docker volume create $vol
$base = 'https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/3260a77d6f04ad2a5b227b1915b6a1d148140fad'
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${vol}:/models" -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-0000[1-2]-of-00002.gguf"
if ($LASTEXITCODE) { throw 'Download non completato' }
docker run --rm --pull never --read-only --cap-drop ALL --security-opt no-new-privileges --user 0:0 -v "${vol}:/models" -w /models --entrypoint curl $image --proto '=https' --proto-redir '=https' --fail-early -fL --retry 4 -C - -O "$base/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf"
if ($LASTEXITCODE) { throw 'Download non completato' }
```

**Verifica obbligatoria** anche con pesi già presenti. Dopo aver riaperto PowerShell ridefinisci `$vol` e `$image`.

```powershell
docker run --rm --pull never --network none --user 1000:1000 -v "${vol}:/models:ro" -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if ($LASTEXITCODE) { throw 'Controllo SHA-256 fallito, fermarsi' }
```

Richiedi `OK` per ogni file elencato in [SHA256SUMS](SHA256SUMS). Il trasferimento usa UID 0 solo per creare i file nel nuovo volume. Il servizio legge il volume come utente 1000.

### Avvio

Conferma i flag del [launcher 0.7.0](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem-run.py#L454-L529) e di [run_cell.py](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/run_cell.py#L41-L54) nella [configurazione](compose.yaml). `--tandem-plan` appartiene al successivo binario `tandem-server`. Non avviare il launcher di download né aggiungere `--fast`, profili di sampling, limiti al reasoning o tuning della prova a 262k. La VM ha 7,71 GiB. Lascia in vigore la protezione del container con 6.656 MiB di RAM e ulteriori 1.024 MiB di swap.

```powershell
docker run --rm --pull never --network none --read-only --gpus all $image --help
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
```

Aspetta il completamento del caricamento. Controlla stato, modello e dimensione dello slot senza generare testo né riscaldare la cache con altre richieste.

```powershell
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}

Invoke-RestMethod "$api/health" -NoProxy
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data.id
$props = Invoke-RestMethod "$api/props" -Headers $headers -NoProxy -MaximumRedirection 0
$props.total_slots
$props.default_generation_settings.n_ctx
```

### Generazione su W1

[Dockerfile.bench](Dockerfile.bench) estrae [il client degli autori](https://github.com/ewhacc/tandem.cpp/tree/v0.7.0/tandem/bench) dallo stesso archivio. Aggiunge la lettura del secret, rimuove il ragionamento dalle metriche W1 dopo la correzione e stampa i soli numeri e valori booleani per domanda. W4 riporta anche il conteggio del secondo input. Non cambia la formula della velocità, le domande o il criterio di correzione. Il client Python usa la libreria standard dentro Docker. Nessuna installazione Python sul PC, nessun accesso del client ai modelli. Il file di risultato va a `/dev/null`.

```powershell
$cid = docker compose ps -q llm
$client = 'local-ai/tandem-bench:0.7.0-e3c76c5b'
if (!$cid) {throw 'Manca il server'}
$opts = @('--rm','--pull','never','--network',"container:$cid",'--read-only','--cap-drop','ALL','--security-opt','no-new-privileges','--memory','192m','--memory-swap','192m','--env','NO_PROXY=127.0.0.1','-v',"${PWD}/api-key.txt:/run/secrets/api_key:ro")
docker run @opts $client w1_gsm8k.py --port 8080 --model qwen4 --n 200 --conc 1 --max-tokens 2048 --out /dev/null
```

Confronta il valore finale `gen_tok_s` con 266. A concorrenza 1 la formula è `Σ(completion_tokens − 1) / Σ(gen_s)`. Conta anche i frammenti di ragionamento e misura il tempo fra il primo e l'ultimo frammento di ciascuna risposta. La mediana del tempo al primo token è il valore in posizione `n // 2` partendo da zero nella lista ordinata, come nel client. Il tempo di avvio è separato.

### Testo lungo W4

Arresta W1 alla fine del campione, ricrea il server e aspetta `healthy`. Riesegui i controlli dell'API prima di W4. L'input nominale è di 16.384 token. Leggi i conteggi restituiti dal server per entrambi i turni. Sullo slot da 16.384 lo spazio residuo ha limitato la seconda generazione.

```powershell
docker compose stop llm
docker compose up -d --force-recreate --no-build --pull never --wait --wait-timeout 180 llm
if ($LASTEXITCODE) {throw 'Server non pronto'}
$cid = docker compose ps -q llm
$client = 'local-ai/tandem-bench:0.7.0-e3c76c5b'
if (!$cid) {throw 'Manca il server'}
$opts = @('--rm','--pull','never','--network',"container:$cid",'--read-only','--cap-drop','ALL','--security-opt','no-new-privileges','--memory','192m','--memory-swap','192m','--env','NO_PROXY=127.0.0.1','-v',"${PWD}/api-key.txt:/run/secrets/api_key:ro")
docker run @opts $client w4_longctx.py --port 8080 --model qwen4 --lengths 16384 --depths 0.1,0.5,0.9 --max-tokens 512 --corpus /src --out /dev/null
```

### Controlli e ripristino

Per osservare memoria e collegamento della GPU durante il benchmark usa un altro terminale. Arresta il servizio in modo ordinato se la VM entra in stallo. Non modificare la RAM di WSL e non svuotare le cache del sistema.

```powershell
nvidia-smi --query-gpu=memory.used,memory.free,utilization.gpu,pcie.link.gen.current,pcie.link.width.current --format=csv
docker compose exec -T llm cat /sys/fs/cgroup/memory.current /sys/fs/cgroup/memory.swap.current /sys/fs/cgroup/memory.events /sys/fs/cgroup/io.stat /proc/pressure/memory
docker compose stop llm
```

Torna al branch `prova/basalt-q2k-conversione-262k` con la cartella di lavoro pulita, controlla il pack e segui il README di quel branch per riavviare il servizio. Il cambio di branch da solo lascia attivo il container precedente.

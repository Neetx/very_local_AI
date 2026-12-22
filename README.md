# Qwen4 Q2_K convertito per Basalt · Profilo consigliato a 262k

Il profilo in uso è **Q2_K convertito con 262.144 token utili**. Le revisioni NVFP4 e il tentativo di lettura diretta dei GGUF sono nell’[archivio Basalt](ESPERIMENTI.md#basalt). Per i dati di avvio e chat vedi [I/O su Windows e WSL](IO.md#basalt-q2_k-a-262k).

**Scelta attuale per la RTX 5070 Ti con 16 GB di RAM.** Il [riepilogo della decisione](RISULTATI.md#scelta-attuale-per-il-coding-a-262k) indica carichi, limiti e alternativa con i GGUF originali.

Il ramo `motore/basalt` usa i tre GGUF di llama.cpp come sorgente e il convertitore della release Basalt 0.10.0. È una prova di compatibilità con trasformazioni di precisione. [CONVERSIONE.md](CONVERSIONE.md) documenta variante e verifiche. La coppia a pesi invariati è descritta in [Q2_K.md](Q2_K.md).

**Sul PC di prova** il pack convertito e lo stato sintetico sono già pronti. La ripresa a 262k ha richiesto 26,850 s per cinque turni con 783 token di uscita. Il ciclo a caldo ha richiesto 19,085 s. Basalt ha usato circa 1 GiB di swap sul limite della VM standard. Per vedere i numeri per turno e le differenze di quantizzazione leggi il [confronto operativo](Q2_K.md#confronto-operativo-a-262k).

La [replica del benchmark Tandem](TANDEM.md) ha raggiunto 111,72 tok/s su domande brevi a 8k e 100,41 a 16k. Usa pesi UD-Q4_K_XL con testa MTP. Per la scelta del servizio di coding a finestra piena usiamo i turni a 262k descritti sopra.

## Riprodurre il profilo

Usa PowerShell 7.4 o successivo e Docker Desktop con WSL 2 e GPU NVIDIA. Esegui `git status --short --branch` e passa al ramo indicato con la cartella di lavoro pulita. Per ogni configurazione nuova crea un branch temporaneo `prova/<motore>-<variante>`. Alla chiusura accorpa le revisioni nel branch del motore come indicato nell’[indice](ESPERIMENTI.md#chiusura-delle-prove). Mantieni i pesi e la chiave locali. Git non cambia il server in esecuzione.

Per l’immagine server e i GGUF segui [CONVERSIONE.md](CONVERSIONE.md). Il server legge il volume dedicato `qwen4-basalt-q2k-compat-a4cfc94f` in sola lettura. Non scaricare pack NVFP4 o STQ. Per partire dai GGUF segui la sezione sui pesi nel README di `motore/llama-cpp`. La chiave Windows è `api-key.txt`, esclusa da Git. Se manca creala una volta.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
docker compose config --quiet
docker compose config --images
```

## Volume di stato e servizio

Il servizio ha una sola porta pubblicata, `http://127.0.0.1:8080/v1`, modello `qwen4`. La UI resta interna. Mantieni un solo client. Basalt riserva 8 token e riceve `--max-context 262152`. Usiamo `--kv int8`, la modalità a otto bit del server. Ha una rappresentazione diversa da `q8_0` di llama.cpp. Il pack non include teste ausiliarie. `--spec 0` e `--suffix-draft 0` disabilitano la speculazione. I profili [chat](chat.json) e [coding agent](coding-agent.json) mantengono i loro budget ordinari. Per i cinque turni valgono i limiti ridotti di [CACHE.md](CACHE.md#turni-di-coding).

Alla prima preparazione crea un volume separato. Se il volume è già pronto verifica solo proprietario e permessi con l’ultimo comando. Le directory di stato non vanno scambiate tra pack.

```powershell
$image = docker compose config --images
$state = 'qwen4-basalt-kv-q2k-a4cfc94f'
if ($env:BASALT_Q2K_KV_VOLUME) { $state = $env:BASALT_Q2K_KV_VOLUME }
if ($state -in (docker volume ls -q)){throw 'volume esistente'}
docker volume create $state
if($LASTEXITCODE){throw 'volume'}
docker run --rm --pull never --network none --read-only --cap-drop ALL --cap-add CHOWN --security-opt no-new-privileges --user 0:0 -v "${state}:/state" --entrypoint /usr/bin/install $image -d -m 700 -o 1000 -g 1000 /state/conversations
if($LASTEXITCODE){throw 'permessi'}
docker run --rm --pull never --network none --user 1000:1000 -v "${state}:/state:ro" --entrypoint stat $image -c "%a %u:%g" /state/conversations
if($LASTEXITCODE){throw 'stat'}
```

Verifica `700 1000:1000`. La cartella è privata ma lo stato non è cifrato. Usala solo per il prefisso sintetico. La preparazione usa la soglia `BASALT_KV_WRITE_FROM=260760` nella sola fase con una richiesta raw, prima di ogni chat. Segui [Preparare il prefisso su Basalt](CACHE.md#preparare-il-prefisso-su-basalt) e [Ripristinare su Basalt](CACHE.md#ripristinare-su-basalt), sostituendo il nome del volume, la variabile del volume con `BASALT_Q2K_KV_VOLUME` e il ramo con quello di questo README. Non trasferire file della prova NVFP4. Per il servizio ordinario avvia con la soglia predefinita che impedisce nuovi salvataggi.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

Attendi `loaded=true` e controlla che `/v1/models` riporti `qwen4` e `context_length` pari a **262.152**. Il valore include otto token riservati dal server. Restano **262.144 token utili** per messaggi formattati, ragionamento e risposta. Se il caricamento è rifiutato, non ridurre la finestra per ottenere un risultato. Arresta con `docker compose stop llm`. Per tornare al profilo dei GGUF originali, dopo aver salvato le modifiche usa `git switch motore/llama-cpp` e `docker compose up -d --no-build --pull never llm`.

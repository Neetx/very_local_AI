# Qwen4 con Basalt Q2_K a 262k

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

## Risultati sul PC di riferimento

Con RTX 5070 Ti da 16 GB e 16 GB di RAM i cinque turni di coding hanno richiesto 26,850 s con ripristino e 19,085 s a caldo. Per i limiti delle prove sintetiche, l'uso dello swap e le trasformazioni dei pesi leggi [la scelta del profilo](RISULTATI.md#scelta-attuale-per-il-coding-a-262k) e il [confronto Q2_K](Q2_K.md#confronto-operativo-a-262k).

[Indice delle prove](ESPERIMENTI.md) · [Misure di I/O](IO.md) · [Cache persistente](CACHE.md) · [Benchmark di Tandem](TANDEM.md)

## Prima installazione

Usa PowerShell 7.4 o successivo, Docker Desktop con WSL 2 e container Linux, driver NVIDIA con supporto CUDA e una GPU compatibile con Basalt. Su questa macchina i volumi sono già pronti. Per una nuova macchina servono circa 57 GB per i GGUF e il pack, oltre a immagini Docker, cache e spazio di lavoro.

1. Prepara la chiave e controlla la configurazione con il blocco seguente.
2. Segui [CONVERSIONE.md](CONVERSIONE.md) per preparare l’immagine, verificare i tre GGUF di ggml-org e ottenere il pack locale. Il server legge `qwen4-basalt-q2k-compat-a4cfc94f` in sola lettura.
3. Prepara il [volume di stato](#volume-di-stato-e-servizio) e verifica l’API.

```powershell
if (!(Test-Path -LiteralPath .\api-key.txt)) {
    $key = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    New-Item -Path .\api-key.txt -ItemType File -Value $key | Out-Null
}
docker compose config --quiet
docker compose config --images
```

## Volume di stato e servizio

La chat e l'API usano lo stesso servizio `llm` e lo stesso modello `qwen4`. Mantieni una sola richiesta alla volta. Basalt riserva 8 token e riceve `--max-context 262152`. Usiamo `--kv int8`, la modalità a otto bit del server. Ha una rappresentazione diversa da `q8_0` di llama.cpp. Il pack non include teste ausiliarie. `--spec 0` e `--suffix-draft 0` disabilitano la speculazione. I profili [chat](chat.json) e [coding agent](coding-agent.json) mantengono i loro budget ordinari. Per i cinque turni valgono i limiti ridotti di [CACHE.md](CACHE.md#turni-di-coding).

Al primo avvio crea un volume separato. Se è già presente, il blocco seguente ne verifica solo il proprietario e i permessi. Le directory di stato non vanno scambiate tra pack.

```powershell
$image = docker compose config --images
$state = 'qwen4-basalt-kv-q2k-a4cfc94f'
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

Verifica `700 1000:1000`. La cartella è privata ma lo stato non è cifrato. Usala solo per il prefisso sintetico. Per l'uso ordinario è sufficiente un volume inizialmente vuoto. La preparazione facoltativa del benchmark usa la soglia `BASALT_KV_WRITE_FROM=260760` nella sola fase con una richiesta raw, prima di ogni chat. Segui [Preparare il prefisso su Basalt](CACHE.md#preparare-il-prefisso-su-basalt) e [Ripristinare su Basalt](CACHE.md#ripristinare-su-basalt), sostituendo il nome del volume, la variabile del volume con `BASALT_Q2K_KV_VOLUME` e il ramo con quello di questo README. Non trasferire file della prova NVFP4. Per il servizio ordinario avvia con la soglia predefinita che impedisce nuovi salvataggi.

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

Prima di una nuova variante controlla `git status --short --branch` e crea un branch temporaneo `prova/<motore>-<variante>`. Registra configurazione, comandi, dati e limiti. Alla chiusura conserva le revisioni nel branch del motore come indicato nell’[indice](ESPERIMENTI.md#chiusura-delle-prove). Per cambiare il profilo predefinito su `main` serve una decisione esplicita. Git non cambia il server in esecuzione.

## Verifica della chat web

Il 22 dicembre 2026 la prova in Edge con sessione temporanea ha confermato lo sblocco con il secret esistente, una risposta aritmetica corretta visibile in Chat e la richiesta della chiave in una nuova scheda indipendente. Il server ha registrato una richiesta con 44 token di input e 38 generati. Nessuno strumento attivo. I dati della console e l'elenco dei modelli hanno restituito HTTP 401 sia senza chiave sia con una chiave errata, HTTP 200 con la chiave configurata. Una POST di chat anonima ha restituito 401.

Per controllare la pubblicazione locale usa PowerShell. Le due righe devono indicare rispettivamente `127.0.0.1:8080` e `127.0.0.1:8081`.

```powershell
docker compose port llm 8080
docker compose port llm 8081
```

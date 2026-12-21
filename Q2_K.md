# Qwen4 a 262.144 token con i pesi Q2_K di ggml-org

**Dopo il ripristino dello stesso prefisso, llama.cpp ha completato cinque turni in 26,763 s e Tandem in 58,223 s.** Sull’ultimo turno, a parità di lunghezza di ingresso e di uscita, llama.cpp ha generato 41,59 tok/s e Tandem 25,15 tok/s. Tandem ha impiegato meno tempo nella prima lettura del prefisso.

[Confronto](#pesi-identici-e-stato-su-disco) · [Metodo](#metodo-a-pesi-invariati) · [Turni](#risultati-per-turno) · [I 266 tok/s pubblicati](#perché-il-readme-di-tandem-riporta-266-toks-con-16-gb)

### Pesi identici e stato su disco

Dopo la ricreazione del container, Tandem ha recuperato dal volume 260.768 token, ha elaborato 32 nuovi token e ha chiuso la sequenza originale in 58,223 s, ripristino esplicito incluso. Lo stesso ciclo già misurato su llama.cpp ha richiesto 26,763 s. Le due POST finali hanno entrambe 262.000 token di ingresso e 144 di uscita. Le cronologie generate sono diverse, quindi variano i token nuovi effettivi. I due programmi hanno usato lo stesso prefisso sintetico e ciascuno il proprio file di stato.

| Misura | llama.cpp Q2_K | Tandem Q2_K statico |
|---|---:|---:|
| Lettura iniziale di 260.768 token, tok/s del motore | 225,81 | 262,77 |
| Prima preparazione, tempo client | 1.154,955 s | 992,583 s |
| Salvataggio dello slot | 3,554 s | 3,837 s |
| Stato su disco | 3.758.483.300 byte | 3.758.483.300 byte |
| Cinque turni subito dopo il salvataggio | 22,958 s | 55,007 s |
| Prima preparazione, salvataggio e cinque turni | 1.181,467 s | 1.051,427 s |
| Avvio e controlli fino al servizio pronto per la ripresa | 19,927 s | 17,749 s |
| Ripristino esplicito dopo ricreazione | 3,025 s | 3,175 s |
| Primo token, incluso ripristino | 5,503 s | 5,757 s |
| Prima chiamata allo strumento, incluso ripristino | 6,823 s | 11,243 s |
| Sole richieste HTTP di ripresa | 23,738 s | 55,048 s |
| Ripresa completa a servizio pronto | 26,763 s | 58,223 s |
| Turni dal secondo al quinto | 19,344 s | 46,124 s |
| Token generati nel ciclo di ripresa | 566 | 824 |
| Generazione ultimo turno | 41,59 tok/s | 25,15 tok/s |
| Tempo totale ultimo turno | 7,037 s | 12,404 s |
| Ticket modificato con ripristino | 28,102 s | 43,965 s |

Su Tandem il terzo turno ha elaborato 372 token nuovi, mentre llama.cpp ne ha elaborati 49. Il turno di correzione di Tandem aveva raggiunto il suo limite. Le misure non isolano la causa della lettura aggiuntiva. Per il ripristino i contatori `n_saved`, `n_restored`, `cache_n` e `usage.prompt_tokens_details.cached_tokens` coincidono sul primo turno di entrambi i motori. Le POST anonime di salvataggio e ripristino hanno risposto con 401. Nella ripresa di Tandem sono rimasti 157 MiB liberi sulla GPU al controllo finale, senza errori di memoria nel container. Durante una parte della prima preparazione di Tandem sono stati eseguiti anche la build del convertitore CPU e i controlli preliminari del formato. Nessuna conversione integrale o altra inferenza in parallelo ai turni misurati.

Nella prova con ticket modificato Tandem ha riutilizzato gli stessi 260.768 token, ne ha elaborati 33 e ha richiesto 4,723 s di ripristino esplicito, inclusi nel totale. Tutti e tre i cicli hanno chiesto il file atteso e recuperato i tre codici e la riga di riepilogo esatti. Il secondo turno dei due cicli sul ticket originale ha raggiunto il limite di 320 token. L’ultimo turno di ogni sequenza è finito per lunghezza. Non abbiamo eseguito il codice né convalidato l’intera patch. Sul servizio già caricato, dopo aver liberato lo slot, la chat breve ha risposto con l’orario giusto. Input 87, output 399, lettura 85,75 tok/s, generazione 42,99 tok/s, primo frammento in 1,052 s, testo in 8,158 s e 10,296 s complessivi.

## Metodo a pesi invariati

La coppia di controllo è `prova/llama-cpp-cache-262k` (build b13559) e `prova/tandem-q2k-cache-262k` (Tandem v0.7.3). I due container leggono **gli stessi tre file** del volume `qwen4-models`, in sola lettura. Totale 27.864.673.920 byte. SHA-256 ricalcolati sul volume. Richieste JSON e manifest identici. La prova non introduce una testa separata, un draft o un altro modello. Il pack Basalt convertito è un terzo caso, distinto dalla coppia.

```powershell
git diff --exit-code prova/llama-cpp-cache-262k prova/tandem-q2k-cache-262k -- SHA256SUMS chat.json coding-agent.json
$image = docker compose config --images
docker run --rm --pull never --network none --read-only --cap-drop ALL --user 1000:1000 -v qwen4-models:/models:ro -v "${PWD}/SHA256SUMS:/SHA256SUMS:ro" -w /models --entrypoint sha256sum $image -c /SHA256SUMS
if($LASTEXITCODE){throw 'sha256 volume'}
```

Entrambi usano Docker Desktop e WSL standard, un client e uno slot, Flash Attention, 262.144 token, KV K/V `q8_0`, microbatch 128, batch 512, sei thread, due checkpoint, `--cache-ram 0`, template Jinja e salvataggio esplicito dello slot. Le build e la distribuzione CPU/GPU differiscono. llama.cpp sceglie la ripartizione con `--fit on --fit-target 1024`. Tandem usa `--n-cpu-moe 17 --spec-type none`. Il piano conferma che la ripartizione manuale esclude la cache automatica degli esperti. Quindi il risultato vale per il profilo statico, non per ogni strategia di Tandem.

Usa il README del branch per preparare i volumi e avviare il server. Per il confronto segui [Preparare la sessione](CACHE.md#preparare-la-sessione), [Preparare il prefisso](CACHE.md#preparare-il-prefisso) e [Turni di coding](CACHE.md#turni-di-coding). Su Tandem valgono i blocchi di llama.cpp, ma con il volume privato `qwen4-tandem-kv-073` e un nome nuovo. Sul PC della prova il file è `ci-260768-tandem-073-v1.bin`. Non sovrascriverlo. Per la ripresa ricrea il container e segui [Ripristinare lo slot](CACHE.md#ripristinare-lo-slot) con il nome del file della build attiva. Ripeti sullo stesso server il ripristino con la variante della frase finale. Non scambiare le cache fra motori.

Il ticket originale inizia con 260.800 token. Quello modificato ne ha 260.801. Per controllare l’identità del prefisso conserva `$refIds=$conta.tokens[0..260767]` prima della modifica e confronta gli ID dopo. Le chat usano temperatura zero, ragionamento high, limiti totali di 192, 320, 224, 192 e 144 token e budget di pensiero di 96, 128, 96, 80 e 48 token. Le risposte entrano nella cronologia in memoria. L’ultimo turno compensa la diversa lunghezza delle risposte con riempimento sintetico. La sequenza simula un solo file e non esegue codice. I tempi HTTP includono lo streaming. Il primo token può essere ragionamento. Per le misure con slot aggiungiamo il tempo esterno di ripristino una sola volta. I controlli delle credenziali, la preparazione dei messaggi e i conteggi sono esclusi.

## Risultati per turno

Tempi del client in secondi. Lettura e generazione dai contatori interni. I tempi delle singole POST escludono il ripristino esplicito. Le richieste autenticate hanno restituito 200 e il controllo della stessa POST senza chiave 401.

### llama.cpp dopo la ricreazione

Cinque richieste in **23,738 s** con 566 token prodotti. Dal secondo al quinto turno il server ha letto 782 token nuovi su 1.045.361 in 19,344 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 59 | 13,52 | 30,20 | 2,478 | 3,798 | 4,394 | `tool_calls` |
| Correzione | 260.899 | 260.858 | 41 | 216 | 53,61 | 38,06 | 0,867 | 2,262 | 6,522 | `stop` |
| Test | 261.163 | 261.114 | 49 | 94 | 69,75 | 37,39 | 0,877 | 0,877 | 3,318 | `stop` |
| Codici | 261.299 | 261.256 | 43 | 53 | 42,49 | 38,68 | 1,109 | 1,963 | 2,467 | `stop` |
| Riepilogo | 262.000 | 261.351 | 649 | 144 | 185,59 | 41,59 | 3,593 | 4,813 | 7,037 | `length` |

### Tandem dopo la ricreazione

Cinque richieste in **55,048 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,124 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 13,14 | 19,38 | 2,582 | 8,068 | 8,924 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 40,69 | 24,41 | 1,139 | 6,306 | 14,209 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 47,40 | 24,53 | 7,995 | 10,835 | 14,728 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 28,23 | 22,23 | 1,674 | 3,917 | 4,783 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 59,34 | 25,15 | 6,713 | 8,669 | 12,404 | `length` |

### Tandem prima del riavvio

Cinque richieste in **55,007 s** con 824 token prodotti. Dal secondo al quinto turno il server ha letto 847 token nuovi su 1.045.836 in 46,789 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.800 | 260.768 | 32 | 124 | 12,18 | 22,55 | 2,766 | 7,438 | 8,218 | `tool_calls` |
| Correzione | 260.964 | 260.923 | 41 | 320 | 20,62 | 26,15 | 2,168 | 7,121 | 14,368 | `length` |
| Test | 261.332 | 260.960 | 372 | 166 | 48,95 | 26,06 | 7,798 | 10,629 | 14,135 | `stop` |
| Codici | 261.540 | 261.497 | 43 | 70 | 19,88 | 26,44 | 2,294 | 4,146 | 4,910 | `stop` |
| Riepilogo | 262.000 | 261.609 | 391 | 144 | 52,20 | 25,26 | 7,711 | 9,616 | 13,376 | `length` |

### Tandem con ticket modificato

Cinque richieste in **39,242 s** con 663 token prodotti. Dal secondo al quinto turno il server ha letto 684 token nuovi su 1.045.468 in 34,283 s complessivi, inclusa la generazione.

| Turno | Input | Riusati | Nuovi | Output | Lettura tok/s | Gen. tok/s | Primo token | Testo o tool | Totale | Fine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| File | 260.801 | 260.768 | 33 | 59 | 13,52 | 24,21 | 2,571 | 4,103 | 4,959 | `tool_calls` |
| Correzione | 260.900 | 260.859 | 41 | 227 | 44,05 | 26,19 | 1,043 | 3,017 | 9,675 | `stop` |
| Test | 261.175 | 261.126 | 49 | 176 | 39,11 | 26,49 | 1,369 | 4,057 | 7,978 | `stop` |
| Codici | 261.393 | 261.350 | 43 | 57 | 38,16 | 26,18 | 1,236 | 2,628 | 3,379 | `stop` |
| Riepilogo | 262.000 | 261.449 | 551 | 144 | 70,96 | 26,64 | 7,880 | 9,715 | 13,251 | `length` |

Per gli altri due cicli di llama.cpp vedi [i turni subito dopo il salvataggio](CACHE.md#llamacpp-subito-dopo-il-salvataggio) e [l’ultima frase modificata](CACHE.md#llamacpp-con-ultima-frase-modificata).

## Perché il README di Tandem riporta 266 tok/s con 16 GB

La [riga della versione 0.7.0](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/README.md#qwen4-35b-a3b-by-card-and-ram) si riferisce davvero a una RTX 5070 Ti da 16 GB e **16 GB di RAM di sistema**. La riga da 64 GB riporta 274 tok/s. La sola quantità di RAM installata non spiega il divario con il nostro PC. I 266 sono token generati al secondo con Qwen4 UD-Q4_K_XL, testa MTP aggiornata, un utente e scelta greedy. Gli 11,6 s nell’ultima colonna misurano il primo token con un prompt da 16k. La tabella non pubblica 266 tok/s dopo un prompt di 262.000 token.

Gli autori separano nei [risultati dettagliati](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/docs/results.md) le domande brevi e le prove a contesto lungo. Con un utente, [W1](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w1_gsm8k.py#L46-L52) divide la somma dei token prodotti dopo il primo per la somma dei tempi tra primo e ultimo token. [W4](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/tandem/bench/w4_longctx.py#L60-L80) misura separatamente le latenze su input lunghi. La riga riassuntiva non documenta tutti i parametri necessari a replicare esattamente il dato, tra cui la lunghezza esatta dei prompt usati per quei 266 tok/s.

Il confronto locale pertinente è `prova/tandem-mtp-confronto-262k` con UD-Q4_K_XL e testa separata. Il ramo Q2_K statico non usa MTP.

| Carico locale con Tandem 0.7.3 Q4 e MTP | Primo token | Generazione |
|---|---:|---:|
| Chat da 87 token | 5,56 s | 26,17 tok/s |
| Registro da 16.316 token | 16,67 s | 21,64 tok/s |
| Registro da 262.000 token | 259,25 s | 17,40 tok/s |

La prova locale teneva sempre uno slot da 262.144, anche per la chat. Il container aveva un limite di 6,5 GiB di RAM e 1 GiB di swap nella VM da 7,71 GiB. La macchina degli autori usava un i5-12400F, qui un Ryzen 5 3600. Secondo la [guida di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.3/docs/tuning.md) la cache KV sottrae VRAM a quella degli esperti. La disponibilità degli esperti, il numero di proposte MTP accettate, le letture da SSD e il carico sono quindi fattori da misurare. A finestra piena la nostra testa ha accettato 80 proposte su 124. Con WSL temporaneamente a 10 GiB la stessa prova è scesa a 16,64 tok/s. Il divario in generazione rimane anche sulla chat breve. Non abbiamo isolato una causa unica né riprodotto il dato pubblicato.

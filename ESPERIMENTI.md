# Esperimenti Qwen4 sulla RTX 5070 Ti

**`main` avvia Basalt Q2_K convertito con 262.144 token utili.** `motore/basalt` conserva la stessa configurazione alla promozione. Per llama.cpp usa `motore/llama-cpp`. Il precedente profilo base di `main` resta disponibile in `bff8a97`. Per i risultati vai al [confronto](RISULTATI.md), alle [prove con gli stessi GGUF](Q2_K.md), alla [cache persistente](CACHE.md), ai [benchmark Tandem](TANDEM.md) o ai [contatori di lettura e scrittura](IO.md).

## Come orientarsi

In ogni branch il README e Compose in radice descrivono una sola configurazione. Le altre sono revisioni Git dello stesso motore. I codici nelle tabelle identificano i file della prova, inclusi i comandi e i limiti osservati. Lo stato locale dei container, le chiavi, le cache e i pesi rimangono separati da Git.

| Branch stabile | Profilo in radice | Revisione prima del riordino |
|---|---|---|
| `motore/basalt` | Q2_K convertito, KV int8, ripristino da disco | `3383ab0` |
| `motore/llama-cpp` | Q2_K originale, salvataggio e ripristino dello slot | `8ab650b` |
| `motore/tandem` | Q2_K statico, 17 strati di esperti su CPU, slot persistente | `5604f43` |
| `motore/magnitude` | Q2_K, 3 GiB per il motore, API e secret dedicati | `fd4ead3` |

Leggi una configurazione senza cambiare branch né toccare il servizio. Per esempio, per la replica di Tandem a 16k usa PowerShell dalla radice.

```powershell
git status --short --branch
git show 209c7e7:README.md
git show 209c7e7:compose.yaml
git diff 209c7e7 1481236 -- compose.yaml
```

Per ripetere una prova, consulta prima il README di quella revisione. A servizio inattivo e cartella pulita, ferma il solo servizio con `docker compose stop llm`, poi usa ad esempio `git switch --detach 209c7e7`. Verifica immagini, volumi, secret, hash e memoria come indicato in quella versione. I nomi `prova/...` nei documenti storici indicano i vecchi branch. Per nuove varianti crea un branch temporaneo dal commit scelto. Per tornare al profilo quotidiano salva il lavoro, arresta il servizio di prova, usa `git switch main` e segui il suo README. Il cambio di branch non sostituisce il container.

## Basalt

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `57f6bb5` | NVFP4 senza cache del prompt | 262.000 + 144 token, 341,81 s, pausa durante la generazione |
| `43bb0ca` | NVFP4 con cache del prompt | 158,05 s e 141,00 s su due letture integrali, istruzione finale diversa |
| `c7741d5`, `253cf48` | NVFP4, nove richieste aggiuntive e simulazione in cinque turni | 180,445 s dopo ricreazione senza stato persistente |
| `73c0fef`, `deb1be9` | NVFP4 con cache della conversazione su disco | 58,240 s dopo riavvio e 46,496 s a caldo |
| `0b98ff2` | Lettura diretta dei GGUF Q2_K | Formato respinto prima dell'inferenza, codice 2. Non avviare quel Compose |
| `11863ad`, `7b62457`, `3383ab0` | Conversione ufficiale, verifica e cinque turni Q2_K | 1.022 tensori verificati, 122 con arrotondamento. 26,850 s al ripristino e 19,085 s a caldo |

Il [confronto operativo](Q2_K.md#confronto-operativo-a-262k) distingue i cicli con e senza ripristino e il ticket modificato. Per la procedura di conversione leggi `git show motore/basalt:CONVERSIONE.md`. Il [controllo I/O](IO.md#basalt-q2_k-a-262k) usa la configurazione di `3383ab0`.

## llama.cpp

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `e9962c0`, `a636019` | Servizio iniziale e verifica delle API | Q2_K, 31,4 tok/s nella prima prova e 43,3 tok/s nella chat con prefisso riusato |
| `f46c5bb`, `fa7bd62` | Profili di chat e coding, registri a 16k, 128k e 262k | 41,32 tok/s e 1.037,13 s al primo token con 262.000 nuovi token |
| `4298be1`, `8ab650b` | Persistenza dello slot 0 | 260.768 token recuperati. Cinque turni in 26,763 s dopo riavvio e 22,958 s a caldo |

## Tandem

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `9d6d8ca`, `9aa7f48`, `d66f0c0` | Q2_K automatico, variante WSL e cache per frequenza | Chat a 3,6 e 3,8 tok/s. Solo controllo di allocazione per la variante WSL |
| `afbd3e2`, `40ba02c` | Q2_K automatico a 16k e verifica del piano | 2,8 tok/s alla prima chat e 32,7 a caldo. Nessuna generazione per il solo piano |
| `d37e0d1` | Q2_K con lettura lazy disattivata | Chat a 5,3 tok/s. Coding interrotto per pressione sulla memoria |
| `0018dd4`, `ad0c6f5` | Q2_K statico e sospensione | Prove brevi e controllo del risveglio, 16,84 s per la chat al risveglio |
| `9b85823`, `5604f43` | Q2_K statico a 262k, poi cache persistente | 27,26 tok/s sul registro pieno. Cinque turni in 58,223 s con ripristino |
| `2c30063`, `9961e15` | UD-Q4_K_XL + MTP, batch automatici | Memoria esaurita con WSL standard e anche a 10 GiB |
| `b39ae40`, `a7ebfbf`, `6dbfa95` | Stessi pesi, batch limitati, v0.7.3 a 262k | 17,40 tok/s con WSL standard, 16,64 a 10 GiB. La serie comprende anche chat, coding, 16k e 128k |
| `209c7e7` | v0.7.0 con MTP, slot 16k | W1 a 100,41 tok/s. W4 con secondo turno limitato dallo spazio |
| `1481236` | v0.7.0 con MTP, slot 8k | W1 a 111,72 tok/s. Esclusa una prima esecuzione interrotta |
| `e2e1a6d` | v0.7.0 con MTP, input W4 nominale da 16k, slot 20k | Sei risposte da 512 token e sei parole recuperate |

I [benchmark W1 e W4](TANDEM.md) usano gli stessi file UD-Q4_K_XL e MTP Q8_0 della prova a 262k. Cambiano versione del server, finestra, parametri e carico. I [contatori di I/O](IO.md#tandem) distinguono i byte letti dal motore da quelli del dispositivo virtuale.

## Magnitude

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `fa110a5` | Q2_K, chat, coding e recupero di un codice | Primo token a 4,90 s per il registro da 16.316 token |
| `9849664`, `e46bb95` | Input da 131.072 token con budget da 5,5 GiB, poi 4 GiB senza swap del container | Due stalli senza primo token. Il secondo tentativo è stato fermato dopo circa cinque minuti |
| `e2ea29b` | Budget da 2,5 GiB | Fermato alla stima di memoria prima di inviare la richiesta |
| `cb21d48`, `c475e9b`, `fd4ead3` | Budget da 3 GiB, VM standard | 128k riusciti, memoria esaurita sul registro da 262.000 token |
| `e3bd675`, `788f30b` | VM temporanea a 10 GiB | 262.000 + 144 token completati, primo token a 170,62 s e generazione a 9,49 tok/s |

Per Magnitude l'endpoint è `http://127.0.0.1:8080/inference/v1`. Non riutilizzare la chiave degli altri motori. Le prove con WSL maggiorato sono storiche. Il profilo attuale usa WSL standard.

## Chiusura delle prove

Durante lo sviluppo usa un branch temporaneo `prova/<motore>-<variante>` per ogni configurazione nuova. Per chiudere una campagna conserva i commit e le istruzioni nel branch del motore, aggiorna questo indice e i risultati, verifica il backup e la raggiungibilità dei commit. Un cambio di profilo in radice va deciso separatamente. I [bundle locali](RISULTATI.md#archivio-locale-delle-configurazioni) conservano anche i vecchi nomi.

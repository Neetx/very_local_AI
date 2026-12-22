# Letture e scritture su disco

Controlli del 22 dicembre 2026 su Windows 11, Docker Desktop e WSL 2 standard, 16 GB di RAM e RTX 5070 Ti da 16 GB. Le sessioni di Basalt e Tandem hanno pesi, durata e input diversi. **Queste misure non stabiliscono quale motore legga meno dati a parità di lavoro.**

## Basalt Q2_K a 262k

Profilo `motore/basalt`, configurazione `3383ab0`. Pack convertito da 29.028.537.341 byte, cache KV int8, 262.152 token configurati e 262.144 utili. Controllo della chat sintetica di `chat.json` in streaming con statistiche di utilizzo. Due richieste autenticate nello stesso container, con una verifica HTTP 401 senza chiave prima di ciascuna. Modello `qwen4`. Entrambe le risposte hanno raggiunto la chiusura dello stream con `stop`.

| Intervallo | Input / riusati | Output | Durata | Letture del dispositivo del volume in WSL |
|---|---:|---:|---:|---:|
| Avvio e attesa prima della chat | Nessuna richiesta | Nessuno | 28,950 s fino alla verifica API | 28,96 GiB prima della prima POST |
| Prima chat, prefisso nuovo | 87 / 0 | 208 | 9,351 s | 4,30 GiB nell'intervallo osservato |
| Ripetizione a caldo | 87 / 83 | 152 | 1,457 s | 56,09 MiB |

La prima lettura del contatore è successiva al controllo API. Per la prima chat il secondo campione è stato preso alcuni minuti dopo, con una sola generazione completata e nessun riavvio. La differenza fra 35.702.272.000 e 31.090.413.568 byte è 4.611.858.432 byte. Include l'attività del container nell'intervallo. Non abbiamo misurato la velocità istantanea o il disco fisico durante la prima chat.

Per la ripetizione a caldo abbiamo campionato anche i dischi di Windows. Le durate del campionamento e della POST differiscono di pochi millisecondi. I byte di Windows comprendono le altre applicazioni e la virtualizzazione.

| Misura durante la ripetizione | Valore |
|---|---:|
| Incremento letture del volume WSL | 58.818.560 byte |
| Incremento scritture del container | 0 byte |
| Letture di Windows sul disco C: | 56,12 MiB su 5.252 operazioni |
| Scritture di Windows sul disco C: | 164 KiB |
| Attività del disco C: | circa 4% nell'intervallo di circa 1,48 s |
| Letture e scritture sul disco D: | 0 byte |
| Swap del container e terminazioni per esaurimento di memoria | 0 byte e 0 terminazioni al controllo finale |

Sono stati riusati 83 token su 87 e la seconda risposta era più corta. Questa singola ripetizione misura una chat breve con prefisso caldo. Non consente di prevedere l'attività sostenuta di un agente che legge file nuovi. I tempi al primo frammento e al primo testo non sono stati rilevati in questo controllo.

### Da dove arrivano le letture

- I contatori di Basalt dopo la prima chat riportavano 820 esperti su disco su 10.240, pari a 1.047.920.640 byte di pesi fuori memoria. È una dimensione, distinta dai byte trasferiti cumulativamente.
- Il profilo usa `--ple-io direct` e `--ple-row-cache 32768`. La [configurazione di Basalt](https://github.com/jesdga95/basalt/blob/a4cfc94f798402d9895a55a68fdd3fafcc6ec429/docs/configuration/index.md#expert-cache-and-memory) prevede letture in blocchi da 4 KiB per le righe mancanti della tabella degli n-grammi. Dai contatori complessivi non si può dedurre quale parte appartenga alla tabella o agli esperti.
- La cache delle conversazioni su disco non ha registrato letture o scritture durante le due chat. La soglia ordinaria per i nuovi salvataggi è 262.153 token, oltre la finestra. Nel [test separato di ripristino](Q2_K.md#confronto-operativo-a-262k) la cache ha invece letto 3.153.895.424 byte per 260.768 token. Nel ciclo lungo lo swap è arrivato a circa 1 GiB.

## Tandem

Per la [replica W1 e W4](TANDEM.md) sono stati usati i GGUF Unsloth UD-Q4_K_XL e la testa MTP Q8_0. Se un esperto serve di nuovo dopo essere uscito dalle cache, i relativi pesi possono essere riletti. La [cache degli esperti di Tandem](https://github.com/ewhacc/tandem.cpp/blob/v0.7.0/src/llama-moe-cache.cpp#L8427-L8596) tiene separati i conteggi della generazione dalle letture complessive del motore.

| Prova | Revisione | Letture del motore, prompt e generazione | Letture dal volume WSL | Letture di esperti in generazione |
|---|---|---:|---:|---:|
| W1, 200 domande, slot 8k | `1481236` | 609,6 GiB | 610,58 GiB | 150.739 |
| W1, 200 domande, slot 16k | `209c7e7` | 663,2 GiB | 664,36 GiB | 167.967 |

A 16k la somma delle durate delle richieste è 791,607 s. Il rapporto equivale a circa **858 MiB/s** o **3,32 GiB per domanda** per le letture del motore. Sono byte letti cumulativamente. La dimensione dei file non cresce di 663 GiB. La misura del disco fisico di Windows manca per entrambe le sessioni. A 16k lo swap finale era circa 258 MiB.

Con la v0.7.3 e gli stessi pesi a 262k (`6dbfa95`) Docker indicava circa 681 GB di letture cumulative del container a fine prova. Il punto iniziale del contatore non è disponibile. Questo totale non misura il solo costo della richiesta e non è direttamente confrontabile con W1. Le [misure a contesto pieno](RISULTATI.md#varianti-precedenti-a-finestra-piena) hanno un carico diverso.

## Come controllare le misure

Esegui questi comandi in PowerShell dalla radice del profilo attivo prima e dopo una richiesta autorizzata. Confronta solo campioni dello stesso container e dello stesso dispositivo. Gli identificativi di WSL possono cambiare dopo un riavvio.

```powershell
docker compose ps
docker compose exec -T llm cat /sys/fs/cgroup/io.stat /sys/fs/cgroup/memory.swap.current /sys/fs/cgroup/memory.events /sys/fs/cgroup/io.pressure
Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk |
    Select-Object Name, DiskReadBytesPersec, DiskWriteBytesPersec, DiskReadsPersec, PercentIdleTime, Timestamp_Sys100NS |
    Format-List
```

Per ciascun dispositivo sottrai i valori iniziali di `rbytes` e `wbytes` dai valori finali. Nel [cgroup Linux](https://docs.kernel.org/admin-guide/cgroup-v2.html#io) questi campi registrano separatamente letture e scritture. I contatori Windows della classe *RawData* sono cumulativi anche quando il nome termina in `Persec`. Sottrai i due campioni, poi dividi per 1.048.576 per i MiB o per 1.073.741.824 per i GiB. Evita di sommare le unità fisiche con la riga `_Total`. Per l'attività usa circa `100 × (1 − ΔPercentIdleTime / ΔTimestamp_Sys100NS)` sullo stesso disco.

Per Basalt controlla anche le metriche della cache all'indirizzo locale indicato nella [procedura di ripristino](CACHE.md#ripristinare-su-basalt). Registra solo i conteggi numerici. Non includere contenuti delle richieste, chiavi o log del servizio.

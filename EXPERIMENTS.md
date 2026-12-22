# Esperimenti con Qwen4

Il profilo predefinito su `main` e `motore/basalt` usa **Basalt 0.10.0, pesi Q2_K convertiti e cache KV NVFP4**. Il PC di riferimento ha una RTX 5070 Ti da 16 GB, Ryzen 5 3600, 16 GB di RAM e Windows 11 con Docker Desktop e WSL 2. La VM standard dispone di 7,71 GiB. Un solo client, uno slot e 262.144 token utili complessivi.

[Installazione](README.md) · [Risultati](#risultati-a-confronto) · [Revisioni di Basalt](#basalt) · [Metodo](#metodo-di-misura) · [Streaming](#misura-in-streaming)

## Risultati a confronto

### Confronto diretto fra KV INT8 e NVFP4

**Il pack è identico nei due profili.** Il 22 dicembre 2026 abbiamo confrontato il profilo INT8 (`e5f1da9`) con la variante NVFP4 (`50b948d`). L'unico parametro di inferenza cambiato è `--kv`. Ogni formato usa il proprio volume. Anche nella colonna NVFP4 i pesi sono i Q2_K convertiti localmente, senza MTP. Il vecchio risultato di 21,30 tok/s riguarda un altro pack.

**Risultato.** Nei quattro cicli a caldo per formato, la mediana del decode sul quinto turno è salita da 51,5 a 80,3 tok/s (+55,9%). La durata mediana dei cinque turni è scesa da 20,95 s a 13,19 s (−37,0%). NVFP4 ha generato da 73,8 a 84,1 tok/s contro 48,1–53,8 con INT8. Dopo il ripristino il vantaggio di NVFP4 si riduce a +32,8% sul decode e −26,0% sulla durata. I dati sulla qualità restano misti. Il Compose di `50b948d` è ora quello di `main` e `motore/basalt`. Per INT8 usa `079e06c` nella cronologia di `main`.

#### Come leggere la prova

- Stesso PC, WSL standard, Basalt 0.10.0, un client e uno slot da 262.144 token utili. Alias `qwen4`, `--max-context 262152`, `--kv-pool full`, `--spec 0`, identici profili, schema degli strumenti e budget. Hash del pack e dei tre GGUF verificati. Non abbiamo svuotato le cache di sistema.
- Abbiamo alternato NVFP4 e INT8 in due serie. In ciascuna serie il primo ciclo parte da un container ricreato e pronto, poi ne seguono due a caldo. Ogni ciclo usa i [cinque turni sintetici](#turni-di-coding) con ragionamento high e temperatura zero. Dopo il tool simulato, le risposte entrano nella cronologia e possono cambiare il numero di token da leggere nei turni seguenti.
- Il quinto turno ha **262.000 token di ingresso e 144 di uscita in tutti i cicli**. I tok/s del quinto turno sono il decode riportato dal motore, incluso il ragionamento. Il rendimento dei cinque turni è la somma dei token prodotti divisa per la somma delle durate HTTP. Include le attese del servizio, esclude avvio, salvataggio, conteggio preliminare e intervalli fra richieste.
- La tabella mostra le mediane di durata, primo token (TTFT) e decode del quinto turno. Il rendimento e la quota di accessi agli esperti serviti dalla VRAM sul quinto turno sono aggregati. Solo due cicli per formato con ripristino e quattro a caldo. Nessuna garanzia di ripetibilità su un progetto reale.

| Stato | KV | Cicli | Cinque turni (s) | TTFT turno 1 (s) | TTFT turno 5 (s) | Decode turno 5 (tok/s) | Rendimento (tok/s) | Esperti in VRAM al turno 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Ripresa | INT8 | 2 | 31,7515 | 3,2145 | 2,4825 | 46,65 | 22,83 | 98,34% |
| Ripresa | NVFP4 | 2 | 23,5090 | 1,7955 | 1,9495 | 61,95 | 35,09 | 99,41% |
| Caldo | INT8 | 4 | 20,9485 | 0,5630 | 2,5720 | 51,50 | 35,93 | 98,33% |
| Caldo | NVFP4 | 4 | 13,1935 | 0,3430 | 0,8995 | 80,30 | 60,81 | 99,42% |

#### Registro senza riuso e profili ordinari

Una misura per formato, dopo la seconda serie sullo stesso processo. Il registro è interamente nuovo, con server e cache del sistema già caldi. I test brevi mantengono lo slot da 262.144 token. I profili ordinari usano il proprio campionamento. I tempi indicati sono in secondi.

| Carico | KV | Input | Riuso | Output | Lettura tok/s | Gen. tok/s | TTFT | Testo o tool | Totale |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Registro integrale | INT8 | 262000 | 0 | 144 | 3187,7 | 37,7 | 82,275 | 83,944 | 86,236 |
| Chat | INT8 | 87 | 0 | 166 | 40,9 | 49,9 | 2,172 | 4,216 | 5,500 |
| File | INT8 | 262 | 0 | 50 | 180,7 | 25,5 | 1,468 | 2,485 | 3,436 |
| Correzione | INT8 | 352 | 311 | 566 | 24,0 | 44,7 | 1,746 | 9,007 | 14,408 |
| Registro integrale | NVFP4 | 262000 | 0 | 144 | 3968,1 | 60,7 | 66,067 | 66,771 | 68,656 |
| Chat | NVFP4 | 87 | 0 | 214 | 69,5 | 68,2 | 1,295 | 3,417 | 4,433 |
| File | NVFP4 | 262 | 0 | 47 | 289,6 | 40,9 | 0,920 | 1,500 | 2,070 |
| Correzione | NVFP4 | 349 | 308 | 263 | 41,0 | 55,8 | 1,015 | 2,100 | 5,725 |

Su entrambi i formati la prima riga del registro integrale conteneva i tre codici corretti e la chat breve ha restituito l'orario atteso. In entrambi i test brevi di coding la richiesta di file era corretta, ma i controlli testuali sulla funzione e sul numero di assert non hanno confermato una correzione completa. Le risposte hanno lunghezze diverse.

**Controllo alla promozione, escluso dalle mediane.** NVFP4 ha recuperato 260.768 token in 0,711 s. I cinque turni sono durati 23,158 s. Ultimo turno da 262.000 + 144 token a 56,9 tok/s. Percorso, tre codici e prima riga del riepilogo corretti. Il controllo testuale non conferma la gestione dello zero né la sintassi del generatore. Nessun codice eseguito.

### Confronto operativo a 262k

| Misura | llama.cpp Q2_K | Tandem Q2_K statico | Basalt Q2_K con KV INT8 |
|---|---:|---:|---:|
| Preparazione e salvataggio del prefisso | 1.158,509 s | 996,420 s | circa 114,920 s |
| Primo token dal servizio pronto dopo riavvio | 5,503 s | 5,757 s | 2,563 s |
| Primo frammento di chiamata allo strumento | 6,823 s | 11,243 s | 5,845 s |
| Cinque turni dopo riavvio, ripristino incluso | 26,763 s | 58,223 s | 26,850 s |
| Token generati nei cinque turni | 566 | 824 | 783 |
| Cinque turni con prefisso attivo | 22,958 s | 55,007 s | 19,085 s |
| Ticket modificato con ripristino | 28,102 s | 43,965 s | 29,201 s |
| Ultimo turno originale, 262.000 + 144 | 7,037 s | 12,404 s | 5,230 s |
| Generazione ultimo turno originale | 41,59 tok/s | 25,15 tok/s | 49,90 tok/s |

Serie storica del 21–22 dicembre 2026 con ticket originale, salvo dove indicato. llama.cpp e Tandem leggono gli stessi GGUF. Basalt ha arrotondato 122 tensori in conversione. Le risposte hanno lunghezze diverse. La tabella seguente confronta i profili storici in singole richieste. **Basalt NVFP4** qui indica il vecchio pack di pesi NVFP4, diverso dal Q2_K attuale. ¹ Magnitude a 262k ha richiesto una VM temporanea da 10 GiB. Con WSL standard il container ha esaurito la memoria.

### Misure per singola richiesta

Il tempo al primo token include il ragionamento. Nella riga File la colonna Testo o chiamata identifica il primo evento di chiamata allo strumento. Tutti i tempi della tabella sono in secondi. I tempi storici disponibili al centesimo sono riportati con lo zero finale.

| Motore | Prova | Input (in cache) | Output | Lettura tok/s | Generazione tok/s | Primo token | Testo o chiamata | Totale |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Basalt (pesi NVFP4) | Chat | 87 (0) | 176 | 39,10 | 22,10 | 2,545 | 6,496 | 10,229 |
| Basalt (pesi NVFP4) | File | 262 (0) | 39 | 71,80 | 9,50 | 4,139 | 6,294 | 7,806 |
| Basalt (pesi NVFP4) | Correzione | 341 (300) | 229 | 11,40 | 16,90 | 3,893 | 9,801 | 17,173 |
| Basalt (pesi NVFP4) | 16k | 16.316 (0) | 144 | 1.204,40 | 15,00 | 14,064 | 17,903 | 22,140 |
| Basalt (pesi NVFP4) | 128k | 131.072 (0) | 144 | 1.864,80 | 21,30 | 71,846 | 73,538 | 78,344 |
| Basalt (pesi NVFP4) | 262k | 262.000 (0) | 144 | 1.957,00 | 20,90 | 134,372 | 136,075 | 140,998 |
| Magnitude Q2_K | Chat | 87 (0) | 233 | 20,89 | 33,73 | 4,364 | 9,356 | 11,295 |
| Magnitude Q2_K | File | 262 (0) | 42 | 97,05 | 22,78 | 3,931 | 4,929 | 5,734 |
| Magnitude Q2_K | Correzione | 344 (304) | 515 | 56,75 | 33,96 | 0,820 | 10,761 | 16,021 |
| Magnitude Q2_K | 16k | 16.316 (0) | 144 | 3.063,00 | 28,82 | 5,400 | 8,050 | 10,340 |
| Magnitude Q2_K | 128k | 131.072 (0) | 144 | 2.261,90 | 10,30 | 58,880 | 64,320 | 72,610 |
| Magnitude Q2_K | 262k¹ | 262.000 (0) | 144 | 1.541,40 | 9,49 | 170,620 | 178,770 | 185,700 |
| Tandem Q4 + MTP | Chat | 87 (0) | 149 | 15,86 | 26,17 | 5,555 | 9,108 | 11,203 |
| Tandem Q4 + MTP | File | 262 (0) | 42 | 67,66 | 18,68 | 3,951 | 5,030 | 6,145 |
| Tandem Q4 + MTP | Correzione | 344 (304) | 420 | 33,42 | 30,60 | 1,212 | 9,510 | 14,904 |
| Tandem Q4 + MTP | 16k | 16.316 (0) | 144 | 980,27 | 21,64 | 16,673 | 19,308 | 23,270 |
| Tandem Q4 + MTP | 128k | 131.072 (0) | 144 | 1.149,62 | 18,94 | 114,069 | 117,454 | 121,618 |
| Tandem Q4 + MTP | 262k | 262.000 (0) | 144 | 1.011,30 | 17,40 | 259,248 | 263,516 | 267,464 |
| llama.cpp Q2_K | Chat | 87 (0) | 203 | 15,54 | 42,77 | 5,626 | 8,439 | 10,337 |
| llama.cpp Q2_K | File | 262 (0) | 39 | 154,78 | 42,79 | 1,708 | 2,149 | 2,596 |
| llama.cpp Q2_K | Correzione | 341 (300) | 287 | 88,82 | 45,54 | 0,466 | 3,003 | 6,747 |
| llama.cpp Q2_K | 16k | 16.316 (0) | 144 | 245,92 | 45,39 | 66,374 | 67,482 | 69,524 |
| llama.cpp Q2_K | 128k | 131.072 (0) | 144 | 253,89 | 43,48 | 516,314 | 517,323 | 519,604 |
| llama.cpp Q2_K | 262k | 262.000 (0) | 144 | 252,65 | 41,32 | 1.037,127 | 1.038,366 | 1.040,578 |
| Tandem Q2_K statico | Chat | 87 (0) | 188 | 16,99 | 31,83 | 5,144 | 8,567 | 11,008 |
| Tandem Q2_K statico | File | 262 (0) | 39 | 118,15 | 40,16 | 2,343 | 2,804 | 3,302 |
| Tandem Q2_K statico | Correzione | 341 (300) | 171 | 72,52 | 42,84 | 0,586 | 1,993 | 4,554 |
| Tandem Q2_K statico | 16k | 16.316 (0) | 144 | 273,25 | 43,24 | 59,739 | 60,864 | 63,046 |
| Tandem Q2_K statico | 128k | 131.072 (0) | 144 | 253,29 | 36,25 | 517,529 | 518,714 | 521,474 |
| Tandem Q2_K statico | 262k | 262.000 (0) | 144 | 250,14 | 27,26 | 1.047,541 | 1.049,230 | 1.052,778 |

## Revisioni della prova

Per la cronologia completa, inclusi tentativi falliti e tabelle degli altri motori, usa `git show fa2e3d1:EXPERIMENTS.md` in un clone con cronologia completa. Per consultare una configurazione precedente usa `git show <commit>:compose.yaml` e `git show <commit>:README.md`. Non serve cambiare il servizio.

### Basalt

| Revisione | Che cosa è stato provato | Esito |
|---|---|---|
| `57f6bb5` | NVFP4 senza cache del prompt | 262.000 + 144 token, 341,81 s, pausa durante la generazione |
| `43bb0ca` | NVFP4 con cache del prompt | 158,05 s e 141,00 s su due letture integrali, istruzione finale diversa |
| `c7741d5`, `253cf48` | NVFP4, nove richieste aggiuntive e simulazione in cinque turni | 180,445 s dopo ricreazione senza stato persistente |
| `73c0fef`, `deb1be9` | NVFP4 con cache della conversazione su disco | 58,240 s dopo riavvio e 46,496 s a caldo |
| `0b98ff2` | Lettura diretta dei GGUF Q2_K | Formato respinto prima dell'inferenza, codice 2. Non avviare quel Compose |
| `11863ad`, `7b62457`, `3383ab0` | Conversione ufficiale, verifica e cinque turni Q2_K | 1.022 tensori verificati, 122 con arrotondamento. 26,850 s al ripristino e 19,085 s a caldo |
| `e5f1da9`, `50b948d` | Q2_K convertito con KV INT8 e NVFP4 | [60 turni a 262k](#confronto-diretto-fra-kv-int8-e-nvfp4), registro da 262.000 token nuovi e profili ordinari |

Il controllo senza `--compat-bf16` fallisce su `hc_attn_up` e altre proiezioni Q8_0. Con il flag, 107,443 s per la conversione e 80 s per la verifica. Totale di 12 sezioni e 29.028.537.341 byte. I GGUF di origine pesano 27.864.673.920 byte. La differenza è di 1.163.863.421 byte, circa il 4,18%. SHA-256 locale del pack `de657d15ae8dda435b271f015631093616f94627d62e23cf3c33185daf4d01ca`.

Il controllo ufficiale ha convalidato 1.022 tensori, 0 differenze rispetto alla conversione prevista e nessun confronto saltato. La sezione esperti usa 120 tensori e 12,188 GiB. I metadati riportano 202 trasformazioni. 80 passaggi F32 verso BF16 sono esatti. 121 passaggi da Q8_0 a BF16 e un passaggio da BF16 a F16 sono marcati come non esatti. I 122 casi interessano `hc_attn_up`, `hc_attn_down`, `hc_attn_inject`, `ple_value` e `ple_conv1d`. Nessun tensore degli esperti è nell’elenco delle conversioni con arrotondamento. Non sono presenti sezioni per MTP o altri draft. La dimensione delle sezioni e il numero delle conversioni non misurano la qualità delle risposte.

L’ipotesi suggerita da Salty era ridurre la KV e lasciare più spazio agli esperti. Abbiamo escluso lo spostamento della KV in RAM bloccata e il salvataggio automatico delle chat private. Il controllo di compatibilità, la provenienza e la [procedura di conversione](README.md#conversione-locale-di-qwen4-per-basalt) sono nel README.

#### Tempi e controlli dei singoli cicli

«Output totale» somma i token generati nei cinque turni. TTFT 1 e Tool misurano il primo frammento e la prima chiamata a `read_file` nel turno iniziale. Le colonne a partire da «Nuovi» si riferiscono al quinto turno. I tempi sono in secondi. Il controllo finale richiede la prima riga esatta `0 -2 -1`.

| Serie e ticket | KV | Output totale | Cinque turni | TTFT 1 | Tool | Nuovi | Lettura tok/s | Gen. tok/s | TTFT 5 | Testo 5 | Totale 5 | Riga esatta |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 · Originale, ripresa | INT8 | 757 | 31,303 | 3,032 | 7,244 | 458 | 205,5 | 45,3 | 2,264 | 3,921 | 5,693 | Sì |
| 1 · Originale, ripresa | NVFP4 | 874 | 24,996 | 1,825 | 4,632 | 340 | 154,6 | 58,2 | 2,234 | 3,584 | 4,801 | Sì |
| 1 · Modificato, caldo | INT8 | 719 | 20,074 | 0,748 | 2,575 | 495 | 195,6 | 53,8 | 2,571 | 3,533 | 5,456 | Sì |
| 1 · Modificato, caldo | NVFP4 | 855 | 13,672 | 0,433 | 1,796 | 358 | 486,3 | 84,0 | 0,766 | 1,552 | 2,590 | No |
| 1 · Originale, caldo | INT8 | 728 | 20,457 | 0,508 | 2,586 | 487 | 183,6 | 52,5 | 2,689 | 3,590 | 5,637 | Sì |
| 1 · Originale, caldo | NVFP4 | 778 | 13,904 | 0,305 | 1,497 | 436 | 276,4 | 73,8 | 1,614 | 2,685 | 3,728 | Sì |
| 2 · Modificato, ripresa | INT8 | 693 | 32,200 | 3,397 | 5,556 | 520 | 195,7 | 48,0 | 2,701 | 3,711 | 5,911 | Sì |
| 2 · Modificato, ripresa | NVFP4 | 776 | 22,022 | 1,766 | 4,503 | 437 | 268,3 | 65,7 | 1,665 | 2,843 | 4,017 | No |
| 2 · Originale, caldo | INT8 | 776 | 21,884 | 0,546 | 2,705 | 439 | 173,7 | 50,5 | 2,573 | 3,449 | 5,628 | Sì |
| 2 · Originale, caldo | NVFP4 | 800 | 12,448 | 0,381 | 1,681 | 414 | 712,0 | 84,1 | 0,610 | 1,412 | 2,461 | Sì |
| 2 · Modificato, caldo | INT8 | 790 | 21,440 | 0,580 | 1,283 | 423 | 170,1 | 48,1 | 2,518 | 3,920 | 5,663 | No |
| 2 · Modificato, caldo | NVFP4 | 774 | 12,715 | 0,291 | 1,444 | 439 | 437,6 | 76,6 | 1,033 | 1,727 | 3,107 | Sì |

<details>
<summary>Dettaglio dei 60 turni con conteggi e tempi</summary>

O indica il ticket originale e M il ticket modificato. La prima cifra indica la serie. I token di ragionamento sono compresi nell’uscita. TTFT, primo testo o chiamata e totale sono espressi in secondi.

| Ciclo | KV | Turno | Input | Riuso | Nuovi | Output | Ragionamento | Lettura tok/s | Gen. tok/s | TTFT | Testo o tool | Totale | Fine |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 O ripresa | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 12,6 | 22,7 | 3,032 | 7,244 | 8,289 | tool_calls |
| 1 O ripresa | INT8 | Correzione | 260963 | 260922 | 41 | 320 | 89 | 16,7 | 35,7 | 2,492 | 4,800 | 11,685 | stop |
| 1 O ripresa | INT8 | Test | 261331 | 261282 | 49 | 111 | 31 | 43,4 | 53,8 | 1,170 | 1,707 | 3,444 | stop |
| 1 O ripresa | INT8 | Codici | 261484 | 261441 | 43 | 59 | 38 | 42,1 | 51,9 | 1,053 | 1,724 | 2,192 | stop |
| 1 O ripresa | INT8 | Riepilogo | 262000 | 261542 | 458 | 144 | 64 | 205,5 | 45,3 | 2,264 | 3,921 | 5,693 | length |
| 1 O ripresa | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 21,2 | 32,2 | 1,825 | 4,632 | 5,557 | tool_calls |
| 1 O ripresa | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 144 | 24,8 | 44,7 | 1,683 | 5,483 | 8,856 | length |
| 1 O ripresa | NVFP4 | Test | 261332 | 261282 | 50 | 212 | 112 | 73,7 | 69,7 | 0,727 | 2,526 | 3,869 | stop |
| 1 O ripresa | NVFP4 | Codici | 261586 | 261543 | 43 | 75 | 54 | 65,1 | 61,5 | 0,693 | 1,547 | 1,913 | stop |
| 1 O ripresa | NVFP4 | Riepilogo | 262000 | 261660 | 340 | 144 | 64 | 154,6 | 58,2 | 2,234 | 3,584 | 4,801 | length |
| 1 M caldo | INT8 | File | 260801 | 260768 | 33 | 123 | 96 | 45,9 | 56,3 | 0,748 | 2,575 | 3,085 | tool_calls |
| 1 M caldo | INT8 | Correzione | 260964 | 260923 | 41 | 312 | 90 | 55,5 | 51,0 | 0,776 | 2,330 | 7,090 | stop |
| 1 M caldo | INT8 | Test | 261324 | 261275 | 49 | 118 | 31 | 54,2 | 64,5 | 0,955 | 1,424 | 2,998 | stop |
| 1 M caldo | INT8 | Codici | 261484 | 261441 | 43 | 22 | 1 | 45,2 | 48,8 | 1,027 | 1,027 | 1,445 | stop |
| 1 M caldo | INT8 | Riepilogo | 262000 | 261505 | 495 | 144 | 44 | 195,6 | 53,8 | 2,571 | 3,533 | 5,456 | length |
| 1 M caldo | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 81,1 | 79,8 | 0,433 | 1,796 | 2,133 | tool_calls |
| 1 M caldo | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 144 | 112,1 | 77,4 | 0,397 | 2,508 | 4,626 | length |
| 1 M caldo | NVFP4 | Test | 261333 | 261283 | 50 | 192 | 71 | 107,1 | 88,1 | 0,495 | 1,303 | 2,880 | stop |
| 1 M caldo | NVFP4 | Codici | 261567 | 261524 | 43 | 76 | 55 | 104,9 | 75,7 | 0,438 | 1,122 | 1,443 | stop |
| 1 M caldo | NVFP4 | Riepilogo | 262000 | 261642 | 358 | 144 | 64 | 486,3 | 84,0 | 0,766 | 1,552 | 2,590 | length |
| 1 O caldo | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 67,1 | 54,0 | 0,508 | 2,586 | 3,070 | tool_calls |
| 1 O caldo | INT8 | Correzione | 260963 | 260922 | 41 | 318 | 94 | 67,0 | 48,9 | 0,644 | 2,522 | 7,351 | stop |
| 1 O caldo | INT8 | Test | 261329 | 261280 | 49 | 121 | 31 | 50,6 | 66,3 | 1,011 | 1,485 | 3,038 | stop |
| 1 O caldo | INT8 | Codici | 261492 | 261449 | 43 | 22 | 1 | 51,0 | 45,9 | 0,900 | 0,900 | 1,361 | stop |
| 1 O caldo | INT8 | Riepilogo | 262000 | 261513 | 487 | 144 | 45 | 183,6 | 52,5 | 2,689 | 3,590 | 5,637 | length |
| 1 O caldo | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 115,6 | 87,2 | 0,305 | 1,497 | 1,841 | tool_calls |
| 1 O caldo | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 110 | 113,3 | 73,2 | 0,388 | 1,746 | 4,955 | length |
| 1 O caldo | NVFP4 | Test | 261332 | 261282 | 50 | 132 | 41 | 118,3 | 83,1 | 0,451 | 0,921 | 2,246 | stop |
| 1 O caldo | NVFP4 | Codici | 261506 | 261463 | 43 | 59 | 38 | 106,6 | 84,5 | 0,435 | 0,868 | 1,134 | stop |
| 1 O caldo | NVFP4 | Riepilogo | 262000 | 261564 | 436 | 144 | 64 | 276,4 | 73,8 | 1,614 | 2,685 | 3,728 | length |
| 2 M ripresa | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 11,4 | 16,3 | 3,397 | 5,556 | 7,021 | tool_calls |
| 2 M ripresa | INT8 | Correzione | 260900 | 260859 | 41 | 320 | 144 | 15,2 | 33,4 | 2,808 | 8,405 | 12,664 | length |
| 2 M ripresa | INT8 | Test | 261269 | 261219 | 50 | 113 | 31 | 45,9 | 55,6 | 1,134 | 1,689 | 3,365 | stop |
| 2 M ripresa | INT8 | Codici | 261424 | 261381 | 43 | 57 | 36 | 31,2 | 31,2 | 1,410 | 2,736 | 3,239 | stop |
| 2 M ripresa | INT8 | Riepilogo | 262000 | 261480 | 520 | 144 | 45 | 195,7 | 48,0 | 2,701 | 3,711 | 5,911 | length |
| 2 M ripresa | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 22,7 | 34,6 | 1,766 | 4,503 | 5,279 | tool_calls |
| 2 M ripresa | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 97 | 26,7 | 47,9 | 1,573 | 3,475 | 8,480 | length |
| 2 M ripresa | NVFP4 | Test | 261333 | 261283 | 50 | 117 | 41 | 70,9 | 71,2 | 0,794 | 1,371 | 2,654 | stop |
| 2 M ripresa | NVFP4 | Codici | 261492 | 261449 | 43 | 72 | 51 | 76,6 | 72,1 | 0,593 | 1,241 | 1,592 | stop |
| 2 M ripresa | NVFP4 | Riepilogo | 262000 | 261563 | 437 | 144 | 64 | 268,3 | 65,7 | 1,665 | 2,843 | 4,017 | length |
| 2 O caldo | INT8 | File | 260800 | 260768 | 32 | 123 | 96 | 63,2 | 50,6 | 0,546 | 2,705 | 3,237 | tool_calls |
| 2 O caldo | INT8 | Correzione | 260963 | 260922 | 41 | 302 | 98 | 54,0 | 49,6 | 0,785 | 2,434 | 7,084 | stop |
| 2 O caldo | INT8 | Test | 261313 | 261264 | 49 | 141 | 65 | 47,3 | 56,9 | 1,089 | 2,267 | 3,765 | stop |
| 2 O caldo | INT8 | Codici | 261496 | 261453 | 43 | 66 | 45 | 52,2 | 50,8 | 0,870 | 1,685 | 2,170 | stop |
| 2 O caldo | INT8 | Riepilogo | 262000 | 261561 | 439 | 144 | 46 | 173,7 | 50,5 | 2,573 | 3,449 | 5,628 | length |
| 2 O caldo | NVFP4 | File | 260800 | 260768 | 32 | 123 | 96 | 92,4 | 81,8 | 0,381 | 1,681 | 2,022 | tool_calls |
| 2 O caldo | NVFP4 | Correzione | 260963 | 260922 | 41 | 320 | 127 | 113,8 | 79,3 | 0,393 | 1,937 | 4,619 | length |
| 2 O caldo | NVFP4 | Test | 261332 | 261282 | 50 | 133 | 43 | 131,7 | 92,0 | 0,411 | 0,799 | 2,049 | stop |
| 2 O caldo | NVFP4 | Codici | 261507 | 261464 | 43 | 80 | 59 | 105,2 | 93,1 | 0,437 | 1,064 | 1,297 | stop |
| 2 O caldo | NVFP4 | Riepilogo | 262000 | 261586 | 414 | 144 | 64 | 712,0 | 84,1 | 0,610 | 1,412 | 2,461 | length |
| 2 M caldo | INT8 | File | 260801 | 260768 | 33 | 59 | 32 | 60,9 | 49,0 | 0,580 | 1,283 | 1,784 | tool_calls |
| 2 M caldo | INT8 | Correzione | 260900 | 260859 | 41 | 320 | 46 | 62,9 | 56,3 | 0,687 | 1,357 | 6,577 | length |
| 2 M caldo | INT8 | Test | 261269 | 261219 | 50 | 180 | 63 | 60,2 | 65,8 | 0,867 | 1,863 | 3,797 | stop |
| 2 M caldo | INT8 | Codici | 261491 | 261448 | 43 | 87 | 66 | 41,0 | 37,3 | 1,091 | 3,022 | 3,619 | stop |
| 2 M caldo | INT8 | Riepilogo | 262000 | 261577 | 423 | 144 | 64 | 170,1 | 48,1 | 2,518 | 3,920 | 5,663 | length |
| 2 M caldo | NVFP4 | File | 260801 | 260768 | 33 | 123 | 96 | 124,7 | 93,6 | 0,291 | 1,444 | 1,746 | tool_calls |
| 2 M caldo | NVFP4 | Correzione | 260964 | 260923 | 41 | 320 | 81 | 117,4 | 80,2 | 0,380 | 1,295 | 4,579 | length |
| 2 M caldo | NVFP4 | Test | 261333 | 261283 | 50 | 114 | 31 | 108,4 | 85,0 | 0,503 | 0,848 | 2,033 | stop |
| 2 M caldo | NVFP4 | Codici | 261489 | 261446 | 43 | 73 | 52 | 104,1 | 91,4 | 0,450 | 1,000 | 1,250 | stop |
| 2 M caldo | NVFP4 | Riepilogo | 262000 | 261561 | 439 | 144 | 44 | 437,6 | 76,6 | 1,033 | 1,727 | 3,107 | length |

</details>

**Correttezza.** Tutti i 12 cicli hanno chiamato lo strumento simulato sul percorso atteso e restituito i tre codici nell'ordine esatto. Il controllo della prima riga del riepilogo è riuscito 5 volte su 6 con INT8 e 4 su 6 con NVFP4. Sulla correzione il motore ha segnalato `finish_reason=length` in 2 cicli INT8 e in tutti e 6 i cicli NVFP4. Un'altra risposta INT8 ha prodotto 320 token con `stop`. I 320 token sono il limite ridotto del benchmark. Il profilo coding ordinario ne permette 32.768, incluso il ragionamento e nei limiti dello spazio disponibile.

Nel terzo turno il controllo testuale congiunto di due assert, casi attesi e sintassi del generatore è riuscito in 2 cicli INT8 e 3 NVFP4. Le espressioni regolari possono respingere codice equivalente o accettare errori. Nessun codice generato è stato eseguito. Le poche prove e le diverse lunghezze delle risposte consentono di confrontare le prestazioni, ma non stabiliscono se la precisione della KV abbia causato errori di codice.

#### Memoria, cache e I/O

| Risorsa | KV INT8 | KV NVFP4 |
|---|---:|---:|
| KV allocata in VRAM | 3.181.379.584 byte | 1.920.991.232 byte |
| Posti per esperti, serie 1 / 2 | 6.880 / 6.884 | 7.867 / 7.868 |
| Cache su disco | 3.156.004.864 byte | 1.904.267.264 byte |
| Avvio e controlli fino al servizio pronto (s), serie 1 / 2 | 32,868 / 31,637 | 32,891 / 32,827 |
| Lettura interna del prefisso (s), serie 1 / 2 | 1,1247 / 1,1238 | 0,7148 / 0,7134 |
| Letture del container a fine terzo ciclo (GiB), serie 1 / 2 | 86,11 / 89,11 | 57,55 / 53,98 |
| Letture aggiuntive per il registro integrale (GiB) | 133,42 | 97,83 |

Ogni ricreazione ha dato 260.768 token recuperati da disco al primo invio, 32 o 33 token nuovi, un solo ripristino e zero nuove scritture di conversazioni. Il ripristino è già incluso nel TTFT e nel totale. La KV più piccola ha liberato **1,17 GiB** e il server ha riservato più posti agli esperti. La VRAM totale è rimasta quasi piena. Entrambi i formati hanno toccato il limite di 1 GiB di swap del container, senza terminazioni per memoria esaurita.

Le letture sono il contatore `rbytes` del dispositivo dati di Docker (`8:64` in queste prove) in `/sys/fs/cgroup/io.stat`. I tre cicli includono il caricamento del modello. Per il registro integrale mostriamo la differenza fra i campioni prima del conteggio preliminare e dopo la risposta. Sono byte sul dispositivo virtuale, con possibili riletture. Non indicano le letture fisiche dell'SSD di Windows.

#### Ripetere il confronto KV

1. A servizio inattivo e cartella pulita, usa `git switch --detach 50b948d` per NVFP4 e `git switch --detach e5f1da9` per INT8. Verifica le immagini e i pesi secondo il README di quella revisione. `git diff e5f1da9 50b948d -- compose.yaml` mostra entrambe le modifiche. Gli ID sono consultabili anche dopo la chiusura del branch di prova.
2. Usa i volumi predefiniti distinti oppure imposta `BASALT_Q2K_KV_VOLUME` su un nuovo nome per ciascun formato. Segui [la preparazione](#preparare-il-prefisso-su-basalt) solo se manca lo stato. Per NVFP4 il nuovo volume ha ricevuto 260.769 token raw in 67,309 s e un solo token di uscita. Il primo campione a dimensione finale è arrivato altri 4,206 s dopo la POST. Per INT8 abbiamo riusato il prefisso sintetico già verificato. La preparazione iniziale INT8 da 109,845 s è storica e non fa parte delle misure abbinate.
3. Prima di ogni serie esegui il [ripristino](#ripristinare-su-basalt) con la soglia per nuove scritture tornata a 262.153. Controlla che il formato attivo in `/metrics` sia quello previsto. Esegui i tre cicli nell'ordine della tabella, ogni volta con cronologia client nuova. Non ricreare il servizio tra i tre cicli.
4. Alla fine della seconda serie usa il registro a tre codici (`$n = 2238`, `$pad = 2`) nella sezione [Registri sintetici](#registri-sintetici). Verifica il conteggio con `/v1/messages/count_tokens`, poi usa `max_completion_tokens=144`, `reasoning_effort=low`, `reasoning_budget_tokens=48` e temperatura zero. Conferma 262.000 nuovi token, zero in cache. Infine ripeti le [misure brevi](#misure-brevi) con i due JSON del branch.
5. Il primo tentativo della seconda serie INT8 si è interrotto per un errore di trasporto durante la POST anonima del terzo turno del secondo ciclo. Il primo ciclo aveva richiesto 29,092 s e raggiunto 46,3 tok/s al quinto turno. Il secondo si era fermato dopo due richieste da 2,973 e 7,753 s. Abbiamo escluso la serie parziale e ripetuto tutta la serie dopo la ricreazione. Le POST senza chiave devono restituire 401 prima della misura autenticata. Al termine azzera `BASALT_Q2K_KV_VOLUME` e `BASALT_KV_WRITE_FROM`, ripristina `main` e verifica che il servizio usi NVFP4 e il suo volume dedicato.

## Metodo di misura

Segui il [README](README.md) fino alla verifica del servizio, mantenendo la sessione PowerShell con `$api`, `$base` e `$headers`. Per ogni prova verifica che `llm` sia pronto e senza altri client. Il primo frammento di ragionamento può precedere il primo testo visibile. Non eseguire le azioni generate.

Per una nuova prova di persistenza usa il volume del branch. Per uno stato nuovo parti da [Preparare il prefisso su Basalt](#preparare-il-prefisso-su-basalt). Se lo stato esiste, parti da [Ripristinare su Basalt](#ripristinare-su-basalt). Invia i [cinque turni](#turni-di-coding) prima delle altre prove.

### Misure brevi

Usa i due JSON del branch attivo. I campi per budget e limite di uscita variano in base al server. Invia la chat, la richiesta del file simulata e poi la correzione con la cronologia della chiamata. Le prove usano il campionamento del profilo e non fissano un seme. Per ciascun corpo della richiesta esegui il blocco [Misura in streaming](#misura-in-streaming).

#### Chat

```powershell
$request = Get-Content -Raw -LiteralPath chat.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Dopo lo streaming verifica l’orario con `$risposta -match '11[:.]30'`.

#### Richieste per il coding in due turni

```powershell
$request = Get-Content -Raw -LiteralPath coding-agent.json | ConvertFrom-Json -AsHashtable
$request.stream = $true
$request.stream_options = @{include_usage=$true}
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Esegui il blocco di streaming una volta. Controlla la richiesta dello strumento e costruisci la risposta simulata nella stessa finestra. Non aprire alcun percorso indicato dal modello.

```powershell
if ($fine -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
    throw 'Richiesta strumento inattesa'
}
$message = @{role='assistant'; content=$risposta; tool_calls=@(
    @{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}}
)}
if ($pensiero) { $message.reasoning_content = $pensiero }
$code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
$request.messages += @($message, @{role='tool'; tool_call_id=$tcID; content=$code})
$body = $request | ConvertTo-Json -Depth 20 -Compress
```

Ripeti il blocco di streaming. Controlla a mano che la funzione conservi lo zero, restituisca −1 in assenza di numeri pari e includa due assert. Non salvare i messaggi o il ragionamento su disco.

### Registri sintetici

Usa il registro dopo le prove di ripristino. Conferma il conteggio e verifica dopo lo streaming che `prompt_n=262000` e `cache_n=0`.

```powershell
$n = 2238
$pad = 2
$intro="Leggi tutto il registro dei servizi. Solo tre righe iniziano con ALLARME. Memorizza i loro codici a sei cifre nell'ordine in cui compaiono.`n"
$end="Fine del registro. Scrivi sulla prima riga solo i tre codici ALLARME, in ordine, separati da spazi. Poi proponi dieci controlli tecnici per indagare le anomalie, con una frase dettagliata per ciascun controllo."
$records="Esecuzione {0:D5} | ordini | risposta 200 | durata {1:D3} ms | righe {2:D4}`nEsecuzione {0:D5} | indice aggiornato | documenti {2:D4} | attesa {1:D3} ms`nEsecuzione {0:D5} | coda elaborata | tentativi 1 | ritardo {3:D3} ms`nEsecuzione {0:D5} | archivio salvato | dimensione {2:D4} KiB | blocchi {3:D3}`n"
$righe = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALLARME 456729 | ordini`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALLARME 831605 | indice`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALLARME 274193 | archivio`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$testo = $intro + ($righe -join '') + 'Conferme' + (' OK' * $pad) + "`n" + $end
$messaggi = @(@{role='user'; content=$testo})
$prova = @{model=$id; messages=$messaggi; output_config=@{effort='low'}} | ConvertTo-Json -Depth 6
$conta = Invoke-RestMethod "$base/messages/count_tokens" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0
$numero = $conta.input_tokens
$numero
if ($numero -ne 262000) {throw "Conteggio inatteso"}
$body = @{
    model=$id; messages=$messaggi; temperature=0
    reasoning_effort='low'; reasoning_budget_tokens=48; max_completion_tokens=144
    stream=$true; stream_options=@{include_usage=$true}
} | ConvertTo-Json -Depth 8 -Compress
```

### Cache persistente e coding

#### Preparare la sessione

Usa `coding-agent.json` del ramo attivo. Sistema, tool e testo della richiesta sono gli stessi. Il client conserva tutto lo scambio solo in memoria, incluse le informazioni necessarie al template. Il primo messaggio utente contiene il registro e termina con il ticket su `first_even`. Per ripetere una sessione da zero esegui di nuovo questo blocco.

```powershell
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
$q=Get-Content -Raw -LiteralPath coding-agent.json |ConvertFrom-Json -AsHashtable
$q.temperature=0
$q.stream=$true
$q.stream_options=@{include_usage=$true}
$q.chat_template_kwargs=@{preserve_reasoning=$true}
$llama=$q.Contains('max_tokens')
if($llama){$q.cache_prompt=$true}
$max=if($llama){'max_tokens'}else{'max_completion_tokens'}
$q[$max]=192
$q.reasoning_budget_tokens=96
$n = 2224
$pad = 229
$intro="Registro CI del progetto. Tre righe ALLARME contengono i codici di incidente, da ricordare per il report finale. Ora usa il ticket dopo il registro.`n"
$end="Fine del registro. Ticket prioritario. "+$q.messages[1].content+" Prima di rispondere chiama read_file una sola volta per src/example.py."
$records="Esecuzione {0:D5} | ordini | risposta 200 | durata {1:D3} ms | righe {2:D4}`nEsecuzione {0:D5} | indice aggiornato | documenti {2:D4} | attesa {1:D3} ms`nEsecuzione {0:D5} | coda elaborata | tentativi 1 | ritardo {3:D3} ms`nEsecuzione {0:D5} | archivio salvato | dimensione {2:D4} KiB | blocchi {3:D3}`n"
$righe = for ($i = 0; $i -lt $n; $i++) {
    if ($i -eq [math]::Floor($n * 0.05)) { "ALLARME 456729 | ordini`n" }
    if ($i -eq [math]::Floor($n * 0.50)) { "ALLARME 831605 | indice`n" }
    if ($i -eq [math]::Floor($n * 0.95)) { "ALLARME 274193 | archivio`n" }
    $records -f $i,(($i*17+13)%1000),(($i*613+19)%10000),(($i*41+73)%1000)
}
$prefix=$intro+($righe -join '')+'Conferme'
$q.messages[1].content=$prefix+(' OK' * $pad)+"`n"+$end
$prova=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'template non disponibile'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$conta=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$numero=$conta.tokens.Count
"input previsto=$numero"
if ($numero -ne 260800) { throw 'Verificare template e conteggio' }
```

#### Preparare il prefisso su Basalt

Usa un nuovo volume vuoto per il prefisso. Per replicare su un PC già preparato assegna prima un nome diverso a `$env:BASALT_Q2K_KV_VOLUME` e crea quel volume con i passi del README, sostituendo il valore di `$state` con lo stesso nome. Mantieni la variabile per tutto il test. Non usare il blocco di avvio rapido, che azzera gli override.

L’[archivio di Basalt](https://github.com/jesdga95/basalt/blob/v0.10.0/docs/running.md#conversations-on-disk---conversation-cache-disk-mib) può scrivere una conversazione anche quando si chiude il processo. Dedica il servizio al test e non aprire altri client. La soglia temporanea abilita la scrittura degli stati lunghi. La cartella è privata e i token possono rivelare il testo. Non inviare dati reali, risposte dell’agente o credenziali durante questa fase. La cache ha un tetto di 8 GiB. La coda può occupare fino a 3 GiB. I contatori di questa prova indicano scrittura diretta dal motore.

```powershell
$env:BASALT_KV_WRITE_FROM = '260760'
docker compose config --quiet
docker compose up -d --force-recreate --no-build --pull never llm
docker compose ps
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
```

Attendi `status=ok` e `loaded=true`. Esegui [Preparare la sessione](#preparare-la-sessione) usando il ticket originale, fino alla conferma dei 260.800 token. Il controllo seguente ricostruisce il prefisso per la [richiesta di completamento senza template](https://github.com/jesdga95/basalt/blob/v0.10.0/serve/handler_raw.py#L100-L145). Il server accetta una stringa e la ritokenizza. Prima di procedere controlla la sequenza di ID. Imposta `max_tokens=1`. Basalt interpreta il valore zero come tutto il contesto residuo.

```powershell
$tokens=$conta.tokens[0..260768]
$dest=@{tokens=$tokens} | ConvertTo-Json -Compress -Depth 4
$pfx=(Invoke-RestMethod "$api/detokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $dest -NoProxy -MaximumRedirection 0 -TimeoutSec 90).content
if(!$pfx -or !$prompt.prompt.StartsWith($pfx,[StringComparison]::Ordinal)){throw 'prefisso testo'}
$verify=@{content=$pfx;add_special=$true;parse_special=$true} | ConvertTo-Json -Compress
$again=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $verify -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if ($again.tokens.Count -ne 260769 -or ($again.tokens -join ',') -cne ($tokens -join ',')){ throw 'prefisso ID'}
"prefix=$($again.tokens.Count) token_match=true"
$warm=@{model=$id;prompt=$pfx;max_tokens=1;temperature=0} |ConvertTo-Json -Compress
$clock=[Diagnostics.Stopwatch]::StartNew()
$w=Invoke-RestMethod "$base/completions" -Headers $headers -Method Post -ContentType 'application/json' -Body $warm -NoProxy -MaximumRedirection 0 -TimeoutSec 700
$clock.Stop()
"warm_ms=$($clock.ElapsedMilliseconds)"
$w.usage | Select-Object prompt_tokens,completion_tokens | ConvertTo-Json -Compress
if ($w.usage.prompt_tokens -ne 260769 -or $w.usage.completion_tokens -ne 1) {throw 'conteggio prefill'}
```

Per verificare la scrittura, esegui il controllo successivo finché la dimensione si stabilizza e la metrica `disk_writes_total` raggiunge 1. Nel confronto abbiamo campionato i file circa una volta al secondo dalla fine della richiesta. L’istante del primo campione a dimensione finale approssima il tempo di attesa, non misura la durata esatta dell’I/O. Verifica prima di riavviare che la cartella contenga uno stato completo.

```powershell
docker compose exec -T llm du -sb /state/conversations
$metrics=(Invoke-WebRequest "$api/metrics?format=prometheus" -Headers $headers -NoProxy -MaximumRedirection 0 -TimeoutSec 12).Content
if($metrics -is [byte[]]){$metrics=[Text.Encoding]::UTF8.GetString($metrics)}
[regex]::Matches($metrics,'(?m)basalt_conversation_(?:disk|cache_(?:restor|refus|park))[a-z_]*(?:\{[^\r\n}]*\})?[ \t]+[\d.eE+-]+') | ForEach-Object {$_.Value -replace '\{.*?\}',''}
```

#### Ripristinare su Basalt

Usa il volume popolato e la stessa build. La configurazione predefinita porta la soglia per nuovi salvataggi oltre la finestra utile, come controllo operativo. Il volume rimane scrivibile. La soglia non è un vincolo di sicurezza del filesystem. Il profilo lascia i pesi e la radice del container in sola lettura.

```powershell
$env:BASALT_KV_WRITE_FROM = $null
$old = docker compose ps -q llm
docker compose up -d --force-recreate --no-build --pull never llm
$cid = docker compose ps -q llm
if (!$cid -or $cid -eq $old) { throw 'Verifica ricreazione' }
$api='http://127.0.0.1:8080'
$base="$api/v1"
$id='qwen4'
$headers=@{Authorization='Bearer '+(Get-Content -Raw -LiteralPath 'api-key.txt').Trim()}
(Invoke-RestMethod "$api/health" -NoProxy -SkipHttpErrorCheck) | Select-Object status,loaded
(Invoke-RestMethod "$base/models" -Headers $headers -NoProxy -MaximumRedirection 0).data | Select-Object id,context_length
```

Attendi `loaded=true` e verifica `qwen4`, 262.152 token configurati di cui 8 riservati dal server. Riparti da [Preparare la sessione](#preparare-la-sessione) e poi esegui i [cinque turni](#turni-di-coding) senza inviare altre generazioni. Il ripristino avviene nella prima richiesta che trova il prefisso. Controlla le metriche come sopra prima e dopo quella richiesta e al termine. I contatori potrebbero comparire solo dopo la prima operazione sulla cache. Verifica una lettura, nessuna nuova scrittura, `cache_restored_tokens_total`, `disk_read_bytes_total` e `cache_restore_seconds_total`. Non sommare i secondi di ripristino una seconda volta.

Per la variante di ticket, dopo aver contato i token originali conserva in memoria `$refIds=$conta.tokens[0..260767]`. Ripeti la preparazione della sessione modificando la frase prima del conteggio come indicato nel blocco seguente. Verifica che il conteggio sia 260.801 e che i primi ID coincidano.

```powershell
if (($refIds -join ',') -cne ($conta.tokens[0..260767] -join ',')) { throw 'ID iniziali diversi' }
```

Per il ticket modificato, dopo aver preparato il messaggio ma prima di `$prova`, inserisci questa modifica. Cambia il conteggio atteso in 260801 e verifica gli ID dopo il conteggio.

```powershell
$q.messages[1].content = $q.messages[1].content.Replace("una sola volta per src/example.py.", "esattamente una volta sul file src/example.py.")
```

#### Turni di coding

Il profilo resta `high`, con temperatura zero e schema degli strumenti costante. Limitiamo l’uscita per lasciare spazio alle interazioni successive. Il budget di ragionamento è incluso nell’uscita e alcuni motori lo superano durante la chiusura del pensiero.

| Turno | Prova | Budget ragionamento | Limite di uscita |
|---|---|---:|---:|
| 1 | Chiamata simulata a `read_file` | 96 | 192 |
| 2 | Correzione del difetto che perde lo zero | 128 | 320 |
| 3 | Assert per generatore e sequenza vuota | 96 | 224 |
| 4 | Recupero dei tre codici dal registro iniziale | 80 | 192 |
| 5 | Verifica dei tre risultati e spiegazione | 48 | 144 |

Per ciascun turno imposta `$turn` da 1 a 5 in sequenza. Non eseguire il codice restituito dal modello. Mantieni la stessa finestra di PowerShell per tutta la sessione.

```powershell
$turn = 1
$limits = @(192,320,224,192,144)
$budgets = @(96,128,96,80,48)
$q[$max] = $limits[$turn-1]
$q.reasoning_budget_tokens = $budgets[$turn-1]
```

Solo al turno 5, prima di costruire `$body`, completa l’ultima richiesta a 262.000 token di ingresso. Le ripetizioni sintetiche simulano il testo aggiuntivo di un report CI. Non vengono inserite nel prefisso già elaborato.

```powershell
$prova=$q|ConvertTo-Json -Depth 24 -Compress
$prompt=Invoke-RestMethod "$api/apply-template" -Headers $headers -Method Post -ContentType 'application/json' -Body $prova -NoProxy -MaximumRedirection 0 -TimeoutSec 90
if(!$prompt.prompt){throw 'template non disponibile'}
$test=@{content=$prompt.prompt;add_special=$true;parse_special=$true}|ConvertTo-Json -Compress
$conta=Invoke-RestMethod "$api/tokenize" -Headers $headers -Method Post -ContentType 'application/json' -Body $test -NoProxy -MaximumRedirection 0 -TimeoutSec 90
$numero=$conta.tokens.Count
"input previsto=$numero"
$deltaPad = 262000 - $numero
if ($deltaPad -lt 0 -or $deltaPad -gt 1800) { throw 'Verificare la cronologia' }
$q.messages[-1].content = "CI" + (' OK' * $deltaPad) + "`n" + $last
```

Per ciascun turno prepara il corpo e poi esegui il blocco [Misura in streaming](#misura-in-streaming) senza modificare il corpo.

```powershell
$body = $q | ConvertTo-Json -Depth 24 -Compress
```

Per ogni risposta annota i soli contatori. Dopo i turni da 1 a 4 conserva il messaggio e accoda il successivo come nel blocco seguente. Non proseguire se lo strumento o il percorso sono diversi da quelli previsti. Il file viene simulato da una stringa costante. Nessuna lettura dal PC è collegata al tool.

```powershell
$assistant = @{role='assistant'; content=$risposta}
if ($pensiero) { $assistant.reasoning_content = $pensiero }
if ($turn -eq 1) {
    if ($fine -ne 'tool_calls' -or !$tcID -or $tcName -cne 'read_file' -or ($tcArgs|ConvertFrom-Json).path -cne 'src/example.py') {
        throw 'Chiamata inattesa'
    }
    $assistant.tool_calls = @(@{id=$tcID; type='function'; function=@{name=$tcName; arguments=$tcArgs}})
    $code = "def first_even(values):`n    return next((v for v in values if v % 2 == 0), None) or -1"
    $next = @{role='tool'; tool_call_id=$tcID; content=$code}
}
if ($turn -eq 2) {
    $next = @{role='user'; content='Aggiungi solo due assert Python di regressione per first_even. Usa un generatore con 3, -2, 0 e poi una lista vuota. Nessuna esecuzione.'}
}
if ($turn -eq 3) {
    $next = @{role='user'; content='Per il report della modifica recupera i tre codici ALLARME dal registro CI iniziale. Scrivi solo i tre numeri originali in ordine separati da spazi.'}
}
if ($turn -eq 4) {
    $risposta.Trim() -ceq '456729 831605 274193'
    $last = "Fine CI. Riepilogo per il revisore. Prima riga solo i risultati di first_even per [1,0,4], [3,-2,0] e [] separati da spazi. Poi spiega il difetto e i test in dettaglio."
    $next = @{role='user'; content="CI" + "`n" + $last}
}
if ($turn -lt 5) { $q.messages += @($assistant,$next) }
```

Per il turno 5 controlla la prima riga senza stampare il testo generato. Il limite complessivo può troncare la spiegazione seguente.

```powershell
($risposta.Trim() -split "\n")[0].Trim() -ceq '0 -2 -1'
```

I campi di velocità si riferiscono ai soli token elaborati dal motore. I tempi del client includono invio e streaming HTTP. I tempi di avvio, salvataggio, ripristino, costruzione del testo, compilazione del template e conteggio preliminare sono separati.

### Misura in streaming

Esegui questo blocco dopo aver preparato il corpo di ciascuna richiesta. La POST anonima deve ricevere HTTP 401. I tempi del client partono solo con la richiesta autenticata. Il primo frammento di testo, ragionamento o richiesta di strumento misura il tempo al primo token. I tempi del testo visibile e della chiamata allo strumento sono distinti. I pacchetti vuoti non contano.

```powershell
$anonima = Invoke-WebRequest "$base/chat/completions" -Method Post -ContentType 'application/json' -Body $body -NoProxy -SkipHttpErrorCheck -MaximumRedirection 0 -TimeoutSec 30
"anonima $($anonima.StatusCode)"
if ($anonima.StatusCode -ne 401) { throw 'Controllare autenticazione' }
$handler = [Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseProxy = $false
$client = [Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromMinutes(60)
$req = [Net.Http.HttpRequestMessage]::new('POST', "$base/chat/completions")
$req.Headers.Add('Authorization', $headers.Authorization)
$req.Content = [Net.Http.StringContent]::new($body, [Text.Encoding]::UTF8, 'application/json')
$primo = $visibile = $uso = $tempi = $fine = $null
$risposta = $pensiero = $tcID = $tcName = $tcArgs = ''
$chiamata = $null
$cronometro = [Diagnostics.Stopwatch]::StartNew()
try {
    $http = $client.Send($req, [Net.Http.HttpCompletionOption]::ResponseHeadersRead)
    [void]$http.EnsureSuccessStatusCode()
    $lettore = [IO.StreamReader]::new($http.Content.ReadAsStream())
    while ($null -ne ($linea = $lettore.ReadLine())) {
        if ($linea -eq 'data: [DONE]') { break }
        if (!$linea.StartsWith('data: ')) { continue }
        $evento = $linea.Substring(6) | ConvertFrom-Json
        if ($evento.usage) { $uso = $evento.usage }
        if ($evento.timings) { $tempi = $evento.timings }
        if (!$evento.choices.Count) { continue }
        $delta = $evento.choices[0].delta
        if ($evento.choices[0].finish_reason) { $fine = $evento.choices[0].finish_reason }
        if ($delta.tool_calls) {
            if (!$chiamata) { $chiamata=$cronometro.ElapsedMilliseconds }
            foreach($tc in $delta.tool_calls) {
                if ($null -ne $tc.index -and $tc.index -ne 0) {throw 'Chiamate multiple'}
                if ($tc.id) { $tcID=$tc.id }
                $tcName+=$tc.function.name
                $tcArgs+=$tc.function.arguments
            }
        }
        $pensiero += $delta.reasoning_content
        if (!$primo -and ($delta.content -or $delta.reasoning_content -or $delta.tool_calls)) { $primo = $cronometro.ElapsedMilliseconds }
        if (!$visibile -and $delta.content) { $visibile = $cronometro.ElapsedMilliseconds }
        $risposta += $delta.content
    }
    $cronometro.Stop()
} finally { $client.Dispose() }
if ($linea -ne 'data: [DONE]' -or !$uso -or !$tempi) { throw 'Misura incompleta' }
[pscustomobject]@{
  status=[int]$http.StatusCode;ttftMs=$primo;textMs=$visibile;toolMs=$chiamata;ms=$cronometro.ElapsedMilliseconds;finish=$fine
  prompt=$uso.prompt_tokens;new=$tempi.prompt_n;cached=$tempi.cache_n;reuse=$uso.prompt_tokens_details.cached_tokens
  generation=$uso.completion_tokens;thinking=$uso.completion_tokens_details.reasoning_tokens
  pp=$tempi.prompt_per_second;tg=$tempi.predicted_per_second;ttftEngine=$tempi.time_to_first_token_ms
} | ConvertTo-Json -Compress
```

Per le prove a tre codici controlla la prima riga con il comando seguente.

```powershell
($risposta.Trim() -split "\n")[0].Trim() -ceq '456729 831605 274193'
```

Per confrontare le letture integrali, verifica che `new` corrisponda al conteggio iniziale e che `cached` sia zero. Nel secondo turno di coding è normale trovare token riutilizzati. `pp` e `tg` sono rispettivamente le velocità di lettura dei token nuovi e di generazione riportate dal motore. Tutti i tempi del client sono in millisecondi.

Durante le richieste lunghe controlla lo stato da un’altra finestra.

```powershell
docker compose ps
nvidia-smi
docker stats --no-stream
docker compose exec -T llm cat /sys/fs/cgroup/memory.events /sys/fs/cgroup/memory.swap.current
wsl -d docker-desktop --exec cat /proc/pressure/memory
```

Se il servizio si blocca per pressione sulla memoria, interrompi il solo servizio con `docker compose stop llm`. Un’interruzione senza risposta non fornisce una stima del tempo al primo token.

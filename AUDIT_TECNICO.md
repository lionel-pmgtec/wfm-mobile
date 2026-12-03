# Audit tecnico — stato REALE dell'app & piano d'azione (invio a SAP)

**Data:** 2026-07-28 · **Metodo:** verifica **sul codice** (non a intuito), con
riferimenti a file. Questo documento **corregge** la sezione "Stato funzionalità"
di [DOCUMENTAZIONE.md](DOCUMENTAZIONE.md), che era troppo ottimista: avevi ragione,
diverse voci erano segnate come funzionanti ma **non lo sono**. Meglio ripartire
da una base corretta.

---

## 0. Sintesi onesta (cosa funziona davvero, cosa no)

- ✅ **Funziona**: login (CID), liste/dettaglio ordini e avvisi **assegnati**,
  **cambio stato** (Avvia/Sospendi/Concludi) sincronizzato col cruscotto (SSE),
  invio **esito** al cruscotto (ma NON a SAP).
- ⚠️ **Parziale / confuso**: ciclo di vita (la **Pausa** è solo locale → genera
  disallineamenti), chiusura/esito (non dipende dal tipo OdL, ora di inizio
  **finta**), anagrafiche (arrivano da un **file** del backend, non da SAP).
- ⛔ **Non funziona / non collegato**: **aggiunta materiali** (il backend la
  ignora), **creazione OdL/avviso** (`501`), **OdL da avviso** (`501`),
  **allegati/foto/firma** (`501`), **invio a SAP** (mai fatto).
- 🚫 **Da correggere alla radice**: i **menu a tendina** (tipi OdL, motivi, ecc.)
  sono **hardcoded nel codice o presi da un file**, **nessuno arriva da SAP**.

---

## 1. Stato REALE delle funzionalità (con evidenza)

| Funzionalità | Stato reale | Evidenza (codice) |
|--------------|:-----------:|-------------------|
| Login (CID → token) | ✅ | `mobile.ts` /auth/login (backend). CID da `tecnici.json`. |
| Liste/dettaglio ordini/avvisi assegnati | ✅ | `http_remote_data_source.dart` → `/work-orders`,`/notifications`. |
| Cambio stato (Avvia/Sospendi/Concludi) | ✅ | `lifecycle_action_bar.dart` → `changeStatus` → `PATCH /work-orders/:id/status`. **Confermato da te: sync col cruscotto OK.** |
| **Pausa / Riprendi** | ⚠️ locale | `work_orders_provider.dart:102` `pauseLocally` — **non invia nulla al server**. Al refresh la pausa può sparire → **errori/confusione**. |
| Invio **esito** | ⚠️ | `esito_provider` → `POST /esiti` (backend salva + COMPLETATO). **Ma non arriva a SAP.** Ora di inizio **finta** (`esito_screen.dart:39` `now - 45min`). |
| Esito **per tipo OdL** | ⛔ | Quasi generico; solo un accenno DISA (lettura finale). Manca la logica per ATTI/SOST/ZA02… |
| **Aggiunta materiali** | ⛔ | `add_componente_screen.dart:160` salva con `save()` → `PATCH /work-orders/:id`, **ma il backend accetta solo le NOTE** (`mobile.ts`): i materiali **vengono ignorati** → per questo **non compaiono in lista**. |
| Anagrafiche (materiali/cause/soluzioni) | ⚠️ | Da `GET /anagrafica/*` = **file `data/anagrafiche.json`** del backend, **NON SAP**. Se il file manca → **liste vuote**. |
| **Creazione OdL dal campo** | ⛔ | `create` → `POST /work-orders` → backend **`501`**. Inoltre form **hardcoded** (vedi §3). |
| **OdL da avviso** | ⛔ | `POST /notifications/:id/generate-work-order` → **`501`**. |
| **Allegati (foto/documenti/firma)** | ⛔ | upload → **`501`**. Acquisizione locale sì, invio no. |
| **Invio a SAP** (qualsiasi) | ⛔ | Non implementato: il cruscotto non scrive ancora verso SAP. |
| Realtime (SSE), offline/coda, geoloc, scanner, mappa, impostazioni | ✅ | Presenti e funzionanti. |

> **Correzione rispetto alla doc precedente:** avevo segnato ✅ *esito*,
> *anagrafiche*, *materiali* e *ciclo di vita* in modo troppo generoso. Sono
> ⚠️/⛔ come sopra.

---

## 2. Ciclo di vita dell'intervento — analisi chiara

**Flusso attuale** (`lifecycle_action_bar.dart`):

```
RICEVUTO ──Avvia──► IN ESECUZIONE ──Concludi──► (Esito) ──► COMPLETATO
                       │  ▲
                 Pausa │  │ Riprendi      (SOLO LOCALE, non tocca il server)
                       ▼  │
                    IN PAUSA
   IN ESECUZIONE/PAUSA ──Sospendi(motivo)──► SOSPESO (torna al cruscotto)
```

**Cosa non va / confonde:**

1. **La "Pausa" è solo locale** (`pauseLocally` non chiama il backend). Il server
   resta `IN_ESECUZIONE`; c'è persino un banner *"sul server risulta ancora In
   esecuzione"*. Al primo refresh/SSE il dettaglio si **ricarica dal backend** e
   la pausa **sparisce** → è la fonte degli **errori/confusioni** che vedi.
   → **Decisione:** o la Pausa diventa uno **stato vero** (inviata al cruscotto),
   o si **rimuove** (per il tecnico "in esecuzione" basta). Consiglio: rimuoverla
   o renderla stato server, non lasciarla a metà.
2. **Doppio "Riprendi"**: uno da `SOSPESO` (`canStart`) e uno da `IN PAUSA`
   (`canResumeFromPause`) → due bottoni con la stessa etichetta ma logiche diverse.
3. **Sospendi dice "rimosso dal tablet"** ma l'assegnazione resta col nuovo stato:
   l'ordine può ancora comparire. Messaggio impreciso.
4. **Motivi sospensione hardcoded** (`_motivi`: Cliente assente, Materiale
   mancante…) → non da SAP.

**Cosa funziona bene:** Avvia → Sospendi → Concludi passano dal backend e il
cruscotto li vede in tempo reale (confermato).

---

## 3. Sorgente dei menu a tendina (dropdown) — **il punto chiave**

**Domanda tua (punto 6): tutti i valori selezionabili vengono da SAP?**
**Risposta onesta: NO. Nessuno arriva da SAP.** Oggi le sorgenti sono due:

| Dove | Cosa | Sorgente reale |
|------|------|----------------|
| **Hardcoded nell'app** | tipi OdL (`create_order_screen.dart:17` `_woTypes`), campi/opzioni per tipo (`_dynFieldsByType`: "Giunto/Tubazione…", "Morosità…"), motivi sospensione, stati/priorità/esito avviso | ✍️ scritti nel codice |
| **File del backend** | materiali, cause, soluzioni, TAM, marche contatori (`GET /anagrafica/*`) | 📄 `Backend-WFM-VIVA/data/anagrafiche.json` (**non SAP**) |

**SAP (`ZWFMT_SERVIZIO_PM`) NON espone questi cataloghi.** Quindi, per rispettare
"solo SAP", servono **decisioni**:
- **A)** SAP espone i cataloghi (nuovo servizio/tabelle) → il cruscotto li rilegge
  e li serve all'app. *(dipende dal team SAP)*
- **B)** Il **cruscotto** diventa la sorgente unica delle anagrafiche
  (`anagrafiche.json` popolato dal cruscotto, idealmente allineato a SAP). Almeno
  **non più hardcoded nell'app**.

In ogni caso **il primo passo è togliere i valori hardcoded dall'app** e leggerli
tutti da `/anagrafica/*` (cruscotto). Poi il cruscotto li allinea a SAP.

---

## 4. Bug "materiali che non compaiono" — causa esatta

1. Aggiungi materiali → `add_componente_screen.dart` fa `order.copyWith(plannedMaterials: […])` e chiama `save()`.
2. `save()` → `PATCH /work-orders/:id` con l'ordine completo.
3. **Il backend (`mobile.ts`) su quel PATCH accetta SOLO `notes`** — commento
   esplicito: *"I campi SAP sono in sola lettura: accettiamo le sole note"*. I
   materiali **vengono buttati**.
4. Il dettaglio si ricarica dal backend → `plannedMaterials` sempre vuoto → **non
   vedi nulla**.

**Inoltre** i materiali "appartengono" alla **chiusura**: `POST /esiti` porta già
`materialiUsati`. Quindi:
- **Via corretta oggi:** i materiali aggiunti dovrebbero **accumularsi** e partire
  con l'**esito** (POST /esiti), non con un PATCH sull'ordine.
- **Se li vuoi persistiti a metà intervento** (visibili prima della chiusura),
  serve che il **cruscotto** aggiunga un endpoint materiali (decisione col collega).

---

## 5. Creazione OdL — problemi

- **Non funziona**: `POST /work-orders` → `501` (gli oggetti nascono in SAP).
- **Form hardcoded** (§3): 5 tipi fissi, campi/opzioni fissi.
- **Doppio bottone "Crea"** (`create_order_screen.dart`): uno nella **AppBar**
  (`TextButton "Crea"`, riga ~271) e uno in **fondo** (`"Crea Ordine di Lavoro"`,
  riga ~536) → fanno la **stessa** cosa. **Quello in AppBar è ridondante**: da togliere.

---

## 6. Chiusura per tipo intervento (punto 5) — cosa manca

Oggi l'esito è **quasi uguale per tutti**. Serve renderlo **dipendente dal tipo**,
oltre ai campi comuni (esito, causa, soluzione, ore, note, firma):

| Tipo | Campi specifici alla chiusura |
|------|-------------------------------|
| **ATTI** (apertura) | matricola, calibro, sigillo, **lettura iniziale** |
| **SOST** (sostituzione) | matricola vecchio + **lettura finale**, matricola nuovo + calibro + sigillo + **lettura iniziale** |
| **DISA** (disattivazione) | **lettura finale**, sigillo *(già accennato)* |
| **ZA02** (perdita/rete) | tipo perdita, pressione, note tecniche |
| Generico | esito, causa, soluzione, ore, note, firma |

→ Lavoro **lato app** (form esito dinamico per `category`), con i codici (causa/
soluzione/calibri) presi da anagrafica (cruscotto), non hardcoded.

---

## 7. Interfaccia / leggibilità (punto 7)

- **Testi poco leggibili**: molti usano `textHint`/`textSecondary` e dimensioni
  piccole (es. `fontSize: 9–11`, etichette in grigio chiaro). Per utenti anche
  anziani serve **più contrasto e testo più grande** sui campi principali.
  → Passata dedicata su colori/dimensioni dei testi secondari.
- **Bottoni duplicati/ridondanti**: confermato su Creazione OdL (§5). Da verificare
  anche altrove e ripulire (un'azione = un bottone).

---

## 8. PIANO D'AZIONE — invio a SAP e completamento (punto 3)

### 8.0 Il modello di invio (tua domanda) — corretto

La tua idea è **quasi** giusta. Precisazione sui verbi HTTP:

```
App mobile ──POST──► CRUSCOTTO (endpoint che RICEVE, es. POST /esiti)
                          │
                          └──(il cruscotto)──► SOAP/POST ──► SAP
```

- L'app fa **POST** verso il cruscotto (già lo fa per **stato** ed **esito**).
- Il cruscotto **riceve** con un handler **POST/PATCH** (non "GET": la GET serve a
  *leggere*, non a ricevere dati).
- Poi il **cruscotto** fa la chiamata **verso SAP** (SOAP di scrittura). **Questa
  parte è del collega cruscotto**, non nostra. ✅ hai ragione su questo.

### 8.1 Finalizzazione intervento → SAP
- **App (già pronto):** invio stato (`PATCH …/status`) ed esito (`POST /esiti`).
- **Da fare (app):** ora inizio/fine **reali** (non finte), esito **per tipo**
  (§6), materiali nell'esito (§4).
- **Da fare (cruscotto):** scrivere stato/esito **verso SAP** (SOAP). ← collega.

### 8.2 Creazione OdL/avviso dal campo (e OdL da avviso)
- **Cruscotto:** oggi `501`. Deve esporre gli endpoint di **creazione** e la
  scrittura verso SAP. ← collega.
- **App:** togliere il form hardcoded, prendere **tipi e cataloghi da `/anagrafica`**
  (cruscotto), togliere il doppio bottone. Creazione **generica** (punto 8): stesso
  form, **tipo scelto a mano** dalla lista che arriva dal cruscotto.

### 8.3 Materiali
- **Decisione:** materiali alla **chiusura** (via `POST /esiti`, già supportato) →
  **fattibile subito lato app**, nessun lavoro cruscotto.
- Se li vuoi **persistiti a metà** intervento → **il cruscotto** deve aggiungere un
  endpoint materiali. ← collega (se lo volete).

### 8.4 File (foto/documenti) e Preventivo
- **Allegati:** oggi `501`. **Il cruscotto** deve implementare l'**upload/archivio**
  (e l'eventuale invio a SAP/DMS). ← collega, **obbligatorio** per foto/firma.
- **Preventivo sul campo:** la **generazione del PDF** può stare **lato app**
  (già c'è `pdf/printing`). Ma **salvarlo/inviarlo** (al cliente o a SAP) richiede
  un endpoint del **cruscotto**. → **App: genera; Cruscotto: riceve/archivia.**

### 8.5 Mappa / notifiche (punto 1)
- Portare **tutti** gli oggetti (con coordinate) sulla mappa e collegare le
  notifiche. ← lavoro **app**, quando il cruscotto espone le coordinate (in corso).

---

## 9. Decisioni da prendere (tu + collega cruscotto)

1. **Anagrafiche/dropdown**: sorgente unica = SAP (nuovo servizio) o
   `anagrafiche.json` del cruscotto? *(serve per togliere l'hardcoded)*
2. **Materiali**: solo alla chiusura (app, subito) o anche a metà (endpoint cruscotto)?
3. **Allegati/firma**: il cruscotto conferma di implementare l'upload? (senza, restano non inviabili)
4. **Preventivo**: OK generarlo nell'app; il cruscotto espone dove salvarlo/inviarlo?
5. **Creazione OdL/avviso + OdL-da-avviso**: il cruscotto implementa gli endpoint
   (oggi `501`) e la scrittura SAP?
6. **Pausa**: la togliamo o la rendiamo stato server?

---

## 10. Cosa faccio io lato APP (indipendente dal cruscotto)

Posso partire subito, senza aspettare il collega, su:
- [ ] Ciclo di vita: risolvere la Pausa (rimuovere o chiarire) e i doppi bottoni.
- [ ] Esito: ora inizio/fine reali + form **per tipo** (ATTI/SOST/DISA/ZA02).
- [ ] Materiali: spostarli nell'**esito** (così partono davvero).
- [ ] Creazione OdL: togliere il doppio bottone; leggere **tipi/cataloghi da
      `/anagrafica`** invece che hardcoded (mostrando "in attesa" se vuoti).
- [ ] UI: contrasto/dimensioni testi; pulizia bottoni ridondanti.
- [ ] Mappa: mostrare tutti gli oggetti con coordinate.

Il resto (scrittura verso SAP, creazione, allegati) **dipende dal cruscotto**:
lì il nostro compito è **agganciarci** quando gli endpoint ci sono.

---

*Dimmi da quale punto del §10 vuoi che parta, e quali decisioni del §9 sono già
prese, così procedo in modo pulito.*

<p align="center">
  <img src="assets/images/logo_w4u.png" alt="W4U — WFM for Utilities" width="440">
</p>

<h1 align="center">WFM Mobile</h1>

<p align="center">
  <strong>L'app tablet per i tecnici sul campo: ordini di lavoro, avvisi e rete idrica, anche senza connessione.</strong>
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white">
  <img alt="Dart" src="https://img.shields.io/badge/Dart-%3E%3D3.0-0175C2?logo=dart&logoColor=white">
  <img alt="Riverpod" src="https://img.shields.io/badge/State-Riverpod-00A6D6">
  <img alt="Offline-first" src="https://img.shields.io/badge/Offline--first-Hive-F6A800">
  <img alt="Piattaforme" src="https://img.shields.io/badge/Piattaforme-Android%20%7C%20iOS%20%7C%20Web%20%7C%20Windows-0A3D6B">
</p>

<p align="center">
  <a href="#-funzionalità">Funzionalità</a> ·
  <a href="#-architettura">Architettura</a> ·
  <a href="#-avvio-rapido">Avvio rapido</a> ·
  <a href="#-configurazione">Configurazione</a> ·
  <a href="#-test">Test</a> ·
  <a href="#-limiti-noti">Limiti noti</a>
</p>

---

## 📌 Panoramica

**WFM Mobile** fa parte della suite **W4U — WFM for Utilities** ed è usata dai tecnici di
**Viva Servizi** per lavorare **Ordini di Lavoro (OdL)** e **Avvisi** di manutenzione della
rete idrica.

- 👷 Il tecnico vede e lavora **solo gli oggetti assegnati a lui**.
- 📴 L'app è **offline-first**: tutto funziona senza rete e si sincronizza appena torna la connessione.
- 🔄 I dati arrivano dal **backend WFM**, che dialoga con **SAP**; le modifiche del pianificatore arrivano in tempo reale.

```mermaid
flowchart LR
    A["📱 App Flutter<br/>(tablet)"] <-->|"REST/JSON /api/v1<br/>SSE /api/stream"| B["🖥️ Backend WFM<br/>(Node/TypeScript)"]
    B <-->|SOAP/XML| C["🏢 SAP"]
    D["🗂️ Cruscotto<br/>(pianificatore, web)"] <--> B
```

> Il **backend** e il **cruscotto** sono repository separati. Questa app ne consuma
> soltanto il contratto: vedi [Contratto con il backend](#-contratto-con-il-backend).

---

## ✨ Funzionalità

### 🏠 Home
Riepilogo degli OdL per stato (*Assegnato, In esecuzione, In pausa, Sospeso, Chiuso*),
banner **Pronto Intervento** per OdL e avvisi urgenti, accessi rapidi a **Crea OdL**,
**Crea avviso** e **Standalone**. Sincronizzazione e impostazioni sono nella barra laterale,
con il contatore degli elementi da inviare.

### 📋 Ordini di lavoro
| | |
|---|---|
| **Elenco** | Ricerca e filtri per stato. Un OdL sospeso **resta sul tablet** per poterlo riprendere. |
| **Dettaglio** | Schede *Dettaglio · Operazioni · Materiali · Allegati · Chiusura*. |
| **Ciclo di vita** | Avvia → Pausa/Riprendi → Sospendi → Concludi. La *pausa* è solo locale: per il backend l'OdL resta in esecuzione. |
| **Operazioni** | Le tre standard (0010 Trasferimento, 0040 Lavori Idraulici, 0200 Automezzi) quando il backend non ne manda di proprie. Ore per operazione; *Automezzi* è la somma delle altre. |
| **Assegnazione** | A un collega, dal dettaglio o già in creazione. |
| **Chiusura** | Esito (*Riuscito / Sospeso / Non eseguito*), motivo e soluzione facoltativi, materiali, oggetti del lavoro, esito appuntamento, commenti, **documento di avvenuto lavoro** in PDF e firma del cliente. L'esito si invia **solo dopo l'avvio** del lavoro e chiude l'OdL. |

### 🎙️ Assistente AI per l'esito *(in prova)*
Il pulsante **«Compila con la voce»** nella chiusura permette di dettare l'intervento
(«Sostituito il contatore, lettura 1250, un'ora di lavoro»). L'assistente prepara una
**bozza** e l'operatore la rivede, con i campi incerti evidenziati, prima di applicarla al modulo.

- 🛡️ La bozza **non salva e non invia nulla**: si convalida sempre con «Convalida e invia».
- ✅ Esito, causa, soluzione e materiali sono **ricontrollati sui cataloghi**: un codice inesistente viene scartato.
- 🔒 Nessuna chiave di AI nell'app: la chiamata passa dal backend (`POST /assistente/esito`, contratto in [`assistente_service.dart`](lib/core/services/assistente_service.dart)).
- 🎤 Dettatura richiesta **sul dispositivo**, per non inviare l'audio a servizi esterni.

### 📅 Appuntamenti
"Data e ora appuntamento" è **l'appuntamento preso con il cliente**, non la data di
esecuzione: compare solo se esiste nel record SAP, altrimenti si può fissarne uno con
**Nuovo**. Un OdL senza appuntamento è datato e ordinato per **data di inizio**, con
l'etichetta esplicita *Appuntamento / Inizio / Esecuzione / Creato*.

### 🔔 Avvisi
Elenco con filtri per tipo, dettaglio (*Info · Lavoro · Allegati*), flusso
**Preventivo → Firma → PDF**, sospensioni e permessi. Se un OdL è stato generato
dall'avviso, la scheda *Lavoro* mostra **«Apri OdL»** invece di *Genera OdL*.

### ➕ Creazione dal campo
Si creano **OdL** (tipi **SOST** e **ZA02**), **Avvisi** (tipi **IS** e **ZI**) e **OdL da un
avviso**. L'oggetto nasce con un numero provvisorio `TMP-…`, resta sul tablet anche dopo il
riavvio, è marcato *Da sincronizzare* e parte dal **Centro di sincronizzazione**. Data e ora
di appuntamento si inviano **solo se scelte**: l'app non ne inventa.

### 🗺️ Mappa
- Fondo **ArcGIS (Esri)**: chiaro, stradale, topografico, satellite.
- OdL e avvisi come segnaposto colorati per stato, raggruppati quando vicini; ricerca indirizzi, posizione del tecnico, **Naviga**, elenco per distanza.
- **Rete idrica Viva Servizi** (Ancona e Agugliano): condotte, allacci, contatori e riduttori. Da un contatore o da un riduttore si crea un OdL o un avviso già geolocalizzato.
- **Pressione prolungata** su un punto: indirizzo reale (geocodifica inversa Esri) e creazione di un OdL o di un avviso lì.

### 📦 Materiali e magazzini
Per ogni materiale si vedono i **magazzini in cui è disponibile** con i pezzi rimanenti, e si
sceglie da quale prelevare. La giacenza è **separata per magazzino** e scende in tempo reale;
un materiale tolto dall'OdL torna al suo magazzino.

### 🗑️ Eliminazione e chiusura
Ciò che si **elimina sul tablet vale solo per il tablet**: il backend non cancella ordini né
avvisi. Gli oggetti eliminati restano nascosti anche dopo un riavvio. La **chiusura** di un
OdL lo toglie dal tablet insieme al suo **avviso**, salvo che un altro OdL aperto lo usi.

### ⚙️ Impostazioni e accessibilità
Impostazioni **persistenti**: tema, frequenza di sincronizzazione, qualità foto, dimensione di
testo e icone. **Dettatura** e **lettura a voce alta** nei campi di testo, con scelta della voce
italiana, del tono e della velocità.

### 🧰 Altro
Scanner barcode/QR e **NFC** per matricole e materiali, modulo *Standalone* (equipaggiamenti,
squadra, template), notifiche, esportazione e importazione Excel.

---

## 🧱 Architettura

**Clean Architecture** su tre strati, con l'iniezione delle dipendenze centralizzata in
[`core_providers.dart`](lib/presentation/providers/core_providers.dart).

```mermaid
flowchart TB
    P["presentation<br/>schermate · provider Riverpod"] --> D["domain<br/>entità · interfacce repository"]
    DA["data<br/>repository · sorgenti dati · mapper"] --> D
    P --> DA
```

| Aspetto | Scelta |
|---|---|
| **Stato** | Riverpod |
| **Navigazione** | go_router con guscio persistente ([`AppShell`](lib/presentation/features/shell/app_shell.dart)): barra laterale su tablet, `NavigationBar` su smartphone |
| **Rete** | Dio con interceptor (token Bearer, retry) — [`HttpRemoteDataSource`](lib/data/datasources/remote/http_remote_data_source.dart) |
| **Modelli** | Mapper manuali in [`mappers.dart`](lib/data/models/mappers.dart), nessun codegen |
| **Offline-first** | Cache locale Hive + coda di sincronizzazione persistente |
| **Realtime** | SSE (`GET /api/stream`) + polling delle novità |
| **Mappa** | flutter_map + tessere Esri, `flutter_map_marker_cluster` |
| **Voce** | `speech_to_text` (dettatura), `flutter_tts` (lettura) |
| **Documenti** | `pdf` + `printing` (preventivo, documento di avvenuto lavoro) |

Gli **archivi locali** (Hive) conservano oggetti creati sul campo, impostazioni, eliminazioni,
giacenze prelevate, arrivi e bozze di esito. Un record illeggibile viene saltato senza
compromettere gli altri. Approfondimento: [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## 🚀 Avvio rapido

**Requisiti**
- Flutter SDK 3.x (Dart `>=3.0.0 <4.0.0`)
- Un backend WFM raggiungibile dal dispositivo

```bash
flutter pub get
flutter run
```

Su emulatore Android il PC è raggiungibile come `10.0.2.2`:

```bash
flutter run -d emulator-5554 --dart-define=WFM_BASE_URL=http://10.0.2.2:4000/api/v1
```

> **Login di sviluppo:** il backend accetta solo i CID della sua anagrafica tecnici
> (`TEC001` … `TEC005`); in sviluppo la password non è verificata.

---

## 🔧 Configurazione

Tutte le opzioni si passano con `--dart-define`: **nessuna chiave va mai nel codice**.

| Variabile | Default | Scopo |
|---|---|---|
| `WFM_BASE_URL` | valore di [`app_config.dart`](lib/core/config/app_config.dart) | Backend da usare se nessun server dell'elenco risponde |
| `ARCGIS_TOKEN` | *(vuoto)* | Chiave per i livelli protetti della rete Viva Servizi su ArcGIS |
| `ARCGIS_RETE_URL` | servizio `VIVA_SERVIZI_Ambito_Intervento_WFL1` | FeatureServer alternativo |
| `WFM_ASSISTENTE_DEMO` | `false` | Assistente AI in modalità dimostrativa: regole fisse, senza backend né AI |

**Scoperta del backend.** All'avvio l'app interroga in parallelo `GET /api/health` sui server
di [`assets/backend_servers.json`](assets/backend_servers.json) e usa il **primo che risponde
200**. Per aggiungere un server basta aggiungerlo all'elenco.

**Rete su ArcGIS.** Senza `ARCGIS_TOKEN` la mappa non mostra i livelli protetti e non fa
chiamate a quel servizio.

---

## 🔌 Contratto con il backend

Regole che l'app applica ai dati del backend, utili per modificare o diagnosticare:

| Tema | Regola |
|---|---|
| **Appuntamento** | L'appuntamento **reale** si legge da `datiSap.APPUNTAMENTO`; se manca, nessun appuntamento. |
| **Inizio cardine** | `testata.date.inizioCardine` = giorno dell'assegnazione; data e ordina un OdL senza appuntamento. |
| **Date SAP vuote** | `0000-00-00`, `00000000`, `000000` sono scartate. |
| **Cliente** | Mostrato solo se SAP manda `CLIENTE.NOME/COGNOME`. `INDIRIZZO.NOME/NOME2` è il **nome dell'edificio**, non un cliente. |
| **Indirizzi** | `address` è l'indirizzo di intervento; *oggetto* e *intervento* si mostrano solo se diversi. |
| **Avviso ↔ OdL** | Per gli OdL nati sul tablet il legame sta sull'OdL (`avvisoOrigine`). |
| **Operazioni** | Quelle del backend se presenti, altrimenti le tre standard. |
| **Giacenze** | `stockPerMagazzino` se presente, altrimenti stock unico nel magazzino predefinito, completato dal file di supporto. |
| **Eliminazione** | `DELETE` su ordini e avvisi risponde `501`: l'app non lo chiama. |
| **Coordinate GIS** | Il tablet manda latitudine/longitudine; X/Y (EPSG:7792) le calcola il backend. |
| **Assistente AI** | `POST /assistente/esito` restituisce una bozza; l'app la valida di nuovo prima di mostrarla. |

---

## 🧪 Dati e strumenti di supporto

| File / strumento | Scopo |
|---|---|
| `assets/rete_viva/rete_viva_<zona>.geojson` | Rete idrica disegnata sulla mappa, una zona per file (`ancona`, `agugliano`). Per una zona nuova: aggiungerla a `ZONE` in `tools/rete_viva/genera_rete_viva.py` e lanciare `python tools/rete_viva/genera_rete_viva.py <zona>`. Dati © OpenStreetMap contributors (ODbL). |
| `assets/anagrafica/giacenze_magazzini.json` | Giacenze per magazzino, **solo finché il backend non manda `stockPerMagazzino`**. Generato con `python tools/anagrafica/genera_giacenze.py`. |
| `assets/backend_servers.json` | Candidati per la scoperta del backend. |
| `tools/branding/genera_icone.py` | Genera le icone dell'app per tutte le piattaforme a partire dal logo W4U. |

---

## ✅ Test

```bash
flutter analyze
flutter test
```

La suite copre mapper, regole di dominio, provider e schermate (unit e widget), in parte con
la **forma esatta dei payload reali** del backend.

> ⚠️ I due test di `test/widget_test.dart` (schermata di *Login*) non sono allineati alla
> schermata attuale e falliscono; non riguardano le funzionalità descritte sopra.

---

## 🚧 Limiti noti

| Area | Limite |
|---|---|
| **SAP** | Nessun invio diretto: ogni oggetto passa dal backend, e l'esito si ferma lì. |
| **Giacenze** | Il backend non le scala all'arrivo dell'esito: il tablet tiene il conto dei prelievi **solo in locale**. |
| **Rete Viva** | I livelli ArcGIS richiedono una chiave; la rete disegnata è una ricostruzione sulle strade reali, non il tracciato delle tubazioni. |
| **Firma e allegati** | Acquisiti sul dispositivo; l'upload dipende dal backend. |
| **Numero definitivo** | Un oggetto inviato resta `TMP-…` finché SAP non assegna il numero reale. |
| **Eliminazioni locali** | Un oggetto eliminato non torna senza cancellare i dati dell'app. |
| **Assegna più tardi** | L'oggetto resta sul tablet come «DA ASSEGNARE» e non parte finché non lo si assegna dal Centro sincronizzazione. |
| **Sincronizzazione in background** | Disattivata: `workmanager` è stato tolto perché rompeva la build Android. |
| **Notifiche push** | FCM non attive: aggiornamento via SSE e polling. |
| **Assistente AI** | Lato app pronto; l'endpoint `/assistente/esito` è ancora da realizzare nel backend. |
| **Sessioni** | Tenute in memoria dal backend: al suo riavvio il tablet rifà il login. |

---

## 📁 Struttura del repository

```
.
├── lib/
│   ├── core/            # config, rete, router, servizi, tema, widget condivisi
│   ├── data/            # sorgenti dati, repository, mapper, archivi locali
│   ├── domain/          # entità e interfacce dei repository
│   └── presentation/    # provider Riverpod e schermate (features/…)
├── assets/              # logo, icone, rete Viva, giacenze, server backend
├── tools/               # generatori dei dati di supporto e delle icone (Python)
├── test/                # unit e widget test
├── android/ ios/ web/ windows/ linux/ macos/
├── ARCHITECTURE.md      # approfondimento dell'architettura
└── pubspec.yaml
```

---

<p align="center">
  <img src="assets/images/logo_w4u_icon.png" alt="W4U" width="48"><br>
  <sub><strong>W4U — WFM for Utilities</strong> · Progetto WFM Viva Servizi</sub>
</p>

# Cartelle Audio Personalizzate (MP3) — FAMILY WAR

Inserisci qui i tuoi file **`.mp3`** (anche con qualsiasi nome, es. `canzone1.mp3`, `frase_epica.mp3`): il gioco li rileva e li riproduce **automaticamente** in partita senza dover configurare nulla!

## 1. Musica di Sottofondo delle Partite
Metti una o più tracce `.mp3` dentro:
- `custom_audio/musica_partita/`

Durante le partite (sia Offline contro i Bot sia in Multiplayer), il gioco riprodurrà in modo casuale/playlist continua tutte le canzoni `.mp3` presenti in `musica_partita/`. Dal menu pausa (`ESC`) puoi anche regolare il **Volume Musica Partita**.

## 2. Frasi Casuali dopo le Kill (per ogni Personaggio)
Metti i file `.mp3` delle battute/frasi vocali dentro la cartella del rispettivo personaggio:
- `custom_audio/frasi_kill/baso/` — Frasi di **BASO**
- `custom_audio/frasi_kill/nima_al_quarismi/` — Frasi di **NIMA AL QUARISMI**
- `custom_audio/frasi_kill/twins_towers/` — Frasi di **TWINS TOWERS**
- `custom_audio/frasi_kill/don_micio/` — Frasi di **DON MICIO**
- `custom_audio/frasi_kill/epicalee/` — Frasi di **EPICALEE**
- `custom_audio/frasi_kill/lvi/` — Frasi di **LVI**

Ogni volta che quel personaggio ottiene una **Kill**, sceglierà una frase `.mp3` **casuale** dalla sua cartella e la riprodurrà!

## Come usarle con `FamilyWar.exe` e con Git
- **Su Git**: carica pure i tuoi `.mp3` direttamente in queste cartelle su GitHub (`custom_audio/musica_partita/` e `custom_audio/frasi_kill/<personaggio>/`).
- **Con l'eseguibile Windows (`FamilyWar.exe`)**: dentro `FamilyWar_Windows.zip` trovi già la cartella `custom_audio/` accanto a `FamilyWar.exe`. Ti basta copiare/scaricare la cartella `custom_audio/` aggiornata accanto a `FamilyWar.exe` (oppure avviare `FamilyWar.exe` dentro la repo clonata) e gli `.mp3` funzioneranno **subito** senza nemmeno dover ricompilare il gioco!

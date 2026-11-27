# FAMILY WAR (v4)

FPS multiplayer arcade in **Godot 4** che combina il gameplay veloce di **Krunker** (slide-hop, mira rapida, TTK incisivo, hitmarker + damage numbers, **schermo rosso danno stile Call of Duty**) con personaggi personalizzati dotati di armi esclusive e abilità speciali stile **Black Ops 3 Specialists**, **cambio agente a partita in corso (`M`)**, e mappa **Nuketown** con texture PBR e illuminazione migliorata.

## Download Windows (.zip con FamilyWar.exe + Cartelle Audio MP3)
Scarica direttamente l'archivio pronto per Windows dal repository:
- **[Scarica FamilyWar_Windows.zip](dist/FamilyWar_Windows.zip)** (contiene `FamilyWar.exe` portatile + la cartella `custom_audio/` pronta per i tuoi `.mp3`)

## Musica di Sottofondo & Frasi Kill Personalizzate (MP3)
Nel repository (e dentro lo `.zip` accanto a `FamilyWar.exe`) trovi la cartella [`custom_audio/`](custom_audio/LEGGIMI_AUDIO.md) dove puoi aggiungere i tuoi file **`.mp3`**:
- **`custom_audio/musica_partita/`** — Metti qui le canzoni `.mp3` di sottofondo per le partite (riprodotte in playlist casuale continua, con slider volume nel menu `ESC`).
- **`custom_audio/frasi_kill/`** — Metti nelle sottocartelle di ogni agente le frasi `.mp3` che diranno **in modo casuale dopo ogni Kill**:
  - `custom_audio/frasi_kill/baso/`
  - `custom_audio/frasi_kill/nima_al_quarismi/`
  - `custom_audio/frasi_kill/twins_towers/`
  - `custom_audio/frasi_kill/don_micio/`
  - `custom_audio/frasi_kill/epicalee/`
  - `custom_audio/frasi_kill/lvi/`

> Il gioco legge automaticamente i file `.mp3` sia dalla cartella `custom_audio/` accanto a `FamilyWar.exe` (o nella repo clonata) sia internamente: ti basta copiare gli `.mp3` nelle cartelle e avviare la partita, senza dover ricompilare!

## Come Giocare su 2 o più PC (LAN o Tailscale)
1. Scarica ed estrai [dist/FamilyWar_Windows.zip](dist/FamilyWar_Windows.zip) su tutti i PC Windows.
2. **PC 1 (Host)**: avvia `FamilyWar.exe`, inserisci il tuo nome, scegli il tuo agente e clicca **CREA LOBBY (HOST)** (porta predefinita `7777`).
   - Nella Lobby vedrai il tuo **IP Tailscale** (`100.x.x.x:7777`) e il tuo **IP LAN** (`192.168.x.x:7777`) col pulsante **COPIA IP:PORTA**.
   - Configura modalità (**TCT 6v6** o **Deathmatch FFA**), limite kill e Bot.
3. **PC 2+ (Client)**: avvia `FamilyWar.exe`, inserisci `IP:Porta` (es. `100.64.12.34:7777`) in **UNISCITI A LOBBY** e clicca **ACCEDI ALLA LOBBY**.
4. Tutti scelgono il proprio agente e squadra, poi l'Host preme **AVVIA PARTITA**. Durante il match chiunque può **cambiare personaggio in tempo reale** premendo `M` (o dal menu `ESC`)!

## Modalità Offline vs Bot
- Dal menu principale seleziona il tuo agente, scegli **TCT (6 vs 6)** o **Deathmatch FFA**, scegli la difficoltà dei bot (**Recluta / Normale / Veterano**) e clicca **GIOCA OFFLINE CONTRO I BOT**.

## Roster Personaggi (6/6 — Ricarica Abilità [Q] Bilanciata >2x)
- **BASO** (`85 HP`, Velocità Alta) — Cecchino Bolt-Action / MP7 Compatta / Pugnale · **Abilità [Q]: Impulso Visivo** (rivela i nemici attraverso i muri **solo per te** per `6s`).
- **NIMA AL QUARISMI** (`100 HP`, Velocità Agile) — Bazooka (2 colpi) / Revolver / Scimitarra · **Abilità [Q]: Richiamo dello Sha** (tappeto volante con Spazio + lancio scimitarra oneshot con recall `1s` per `7s`).
- **TWINS TOWERS** (`95 HP`, Velocità Molto Alta) — Vector SMG Rapida / Pistola a Raffica / Bong Arcobaleno · **Abilità [Q]: Doppio / Nube Arcobaleno** (genera **2 cloni tattici** che avanzano facendo **slide-hop/bunny-hop** e sparano raffiche esca da **0 danni** + nube rallentante per `7s`).
- **DON MICIO** (`115 HP`, Velocità Medio-Alta) — **Winchester 1887 Incendiario** (**applica Bruciatura `-5 HP/s` per `3s`**, accreditando la kill a Don Micio se il fuoco uccide il bersaglio!) / Colt `.45` / Tirapugni · **Abilità [Q]: Calibro .50 / Annihilator** (pistola calibro .50 oneshot perforante per `7s`).
- **EPICALEE** (`95 HP`, Velocità Alta) — Carabina M4A1 / USP-S Silenziata / Taser · **Abilità [Q]: Pelata** (toglie il cappellino e acceca i nemici in vista per `3s`; accompagnato dal suo gattino bianco-nero).
- **LVI** (`130 HP`, Velocità Medio-Bassa) — AR Beretta M16 Auto / Colt `.45` / Manganello · **Abilità [Q]: Armatura Cinetica Sotto Sopra** (assorbe i colpi al corpo ed esplosioni per `10s`, ribaltando il modello 3D a testa in giù con hitbox headshot in basso).

## Comandi
- `W A S D`: Movimento
- `Spazio`: Salto (jump-buffering + auto-bunny-hop; tieni premuto con NIMA sul tappeto volante)
- `Shift` / `Ctrl` / `C`: Scivolata **Slide-Hop stile Krunker**
- `Click Sinistro`: Spara / Corpo a Corpo · `Click Destro`: Mira libera (ADS / Ottica Cecchino)
- `1` / `2` / `3` o Rotella: Primaria / Secondaria / Corpo a Corpo · `R`: Ricarica · `Q`: Abilità Speciale BO3
- `M` (o `B` / pulsante nel menu `ESC`): **Cambia Personaggio a Partita in Corso** (schiera subito il nuovo agente con statistiche e loadout aggiornati)
- `TAB`: Tabellone punteggi centrato · `ESC`: Menu Pausa & Opzioni (Cambia Personaggio, Sensibilità, FOV, Volume Armi, Volume Musica MP3, Torna al Menu / Esci)

# FAMILY WAR

FPS multiplayer arcade in **Godot 4** che combina il gameplay veloce di **Krunker** (slide-hop, mira rapida, TTK incisivo) con personaggi personalizzati dotati di armi esclusive e abilità speciali stile **Black Ops 3 Specialists**, ambientato su **Nuketown** low-poly.

## Download Windows (.zip con FamilyWar.exe)
Scarica direttamente l'archivio pronto per Windows dal repository:
- **[Scarica FamilyWar_Windows.zip](dist/FamilyWar_Windows.zip)** (contiene `FamilyWar.exe` portatile da estrarre e avviare su entrambi i PC)

## Come Giocare su 2 PC (LAN o Tailscale)
1. Scarica ed estrai [dist/FamilyWar_Windows.zip](dist/FamilyWar_Windows.zip) su entrambi i PC Windows (oppure apri `godot/project.godot` in Godot 4.7+).
2. **PC 1 (Host)**: avvia `FamilyWar.exe`, scegli il tuo agente e clicca **CREA LOBBY (HOST)** (porta predefinita `7777`, modificabile).
   - Nella schermata della Lobby vedrai automaticamente il tuo **IP Tailscale** (`100.x.x.x:7777`) e il tuo **IP LAN** (`192.168.x.x:7777`) con il pulsante **COPIA IP:PORTA**.
   - Puoi scegliere modalità (**TCT 6v6** o **Deathmatch FFA**), limite kill e se riempire gli slot vuoti con i Bot (es. giocare 1v1 puro oppure 2 umani + 10 bot = 6v6!).
3. **PC 2 (Client)**: avvia `FamilyWar.exe`, inserisci `IP:Porta` (es. `100.64.12.34:7777`) nella sezione **UNISCITI A LOBBY** e clicca **ACCEDI ALLA LOBBY**.
4. Tutti scelgono il proprio agente e squadra (l'agente resta **bloccato per l'intera partita** fino al ritorno in lobby), poi l'Host preme **AVVIA PARTITA**.
   - *(Opzionale)* Per server dedicato senza grafica: `FamilyWar.exe --headless --server --port=7777`

## Modalità Offline vs Bot
- Dal menu principale seleziona il tuo agente, scegli **TCT (6 vs 6)** o **Deathmatch FFA**, scegli la difficoltà dei bot (**Recluta / Normale / Veterano**) e clicca **GIOCA OFFLINE CONTRO I BOT**.

## Roster Personaggi (6/6)
- **BASO** (`85 HP`, Velocità Alta) — Cecchino Bolt-Action / SMG Compatta / Pugnale · **Abilità [Q]: Impulso Visivo** (rivela i nemici attraverso i muri per tutta la squadra per `6s`).
- **NIMA AL QUARISMI** (`100 HP`, Velocità Agile) — Bazooka (2 colpi) / Revolver / Scimitarra · **Abilità [Q]: Richiamo dello Sha** (tappeto volante con Spazio + lancio scimitarra oneshot con recall `1s` per `7s`).
- **TWINS TOWERS** (`95 HP`, Velocità Molto Alta) — SMG Rapida / Pistola a Raffica / Bong Arcobaleno · **Abilità [Q]: Doppio / Nube Arcobaleno** (genera 2 cloni esca + speed boost + nube rallentante per `7s`).
- **DON MICIO** (`115 HP`, Velocità Medio-Alta) — Pompa a Leva / Pistola `.45` / Tirapugni · **Abilità [Q]: Calibro .50 / Annihilator** (pistola calibro .50 oneshot perforante per `7s`).
- **EPICALEE** (`95 HP`, Velocità Alta) — Carabina Compatta / Pistola Silenziata / Taser · **Abilità [Q]: Pelata** (toglie il cappellino e acceca i nemici in vista per `3s`; accompagnato dal suo gattino bianco-nero).
- **LVI** (`130 HP`, Velocità Medio-Bassa) — AR Beretta M16 Auto / Pistola Pesante / Manganello · **Abilità [Q]: Armatura Cinetica Sotto Sopra** (assorbe i colpi al corpo ed esplosioni per `10s`, ribaltando il modello 3D a testa in giù con hitbox headshot in basso).

## Comandi
- `W A S D`: Movimento
- `Spazio`: Salto (supporta jump-buffering e auto-bunny-hop tenendo premuto; tieni premuto con NIMA sul tappeto volante)
- `Shift` / `Ctrl` / `C`: Scivolata **Slide-Hop stile Krunker** (salta con `Spazio`, tieni `Shift`/`C` mentre sei in aria per scivolare appena tocchi terra sterzando col mouse, e ripremi `Spazio` per concatenare gli hop!)
- `Click Sinistro`: Spara / Corpo a Corpo
- `Click Destro`: Mira libera (ADS / Ottica Cecchino)
- `1` / `2` / `3` o Rotella: Primaria / Secondaria / Corpo a Corpo
- `R`: Ricarica
- `Q`: Attiva Abilità Speciale BO3 (e lancia scimitarra con NIMA)
- `TAB`: Tabellone punteggi centrato (K/D, Agente, Punti)
- `ESC`: Menu Pausa & Opzioni (Sensibilità Mouse, Sensibilità Mira/Cecchino, FOV, Volume, **Torna al Menu Principale**, **Esci dal Gioco**)

## Rigenerazione Asset & Build (Sviluppo)
- Audio SFX procedurali: `python3 tools/generate_audio.py`
- Modelli 3D Blender (`.glb`): `blender --background --python tools/generate_weapons.py && blender --background --python tools/generate_characters.py && blender --background --python tools/generate_nuketown.py`
- Test automatici headless (singleplayer 6v6 + ENet UDP client-server): `godot4 --headless --path godot -- --verify` e `bash tools/test_multiplayer_e2e.sh`
- Export Windows `.exe`: `bash tools/build_windows.sh`

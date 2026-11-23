# FAMILY WAR

FPS multiplayer arcade in **Godot 4** che combina il gameplay veloce di **Krunker** (slide-hop, mira rapida, TTK incisivo) con personaggi personalizzati dotati di armi esclusive e abilità speciali stile **Black Ops 3 Specialists**, ambientato su **Nuketown** low-poly.

## Caratteristiche Principali
- **Multiplayer LAN / Tailscale (`IP:Porta`)**: un giocatore crea la lobby (Listen Server UDP su porta `7777` configurabile, con visualizzazione automatica di IP LAN e Tailscale) e gli altri si uniscono inserendo `IP:Porta` come su Minecraft. Supporta anche avvio headless `--server`.
- **Modalità Offline & Online con Bot**: **TCT (Team Deathmatch 6v6)** e **Deathmatch Tutti contro Tutti (FFA)**, giocabili in solitaria contro i bot o con riempimento bot configurabile nella lobby multiplayer.
- **6 Personaggi Unici (fedeli ai concept art low-poly)**:
  - **BASO** (`85 HP`) — Cecchino Bolt-Action / SMG compatta / Pugnale · Abilità `Q`: **Impulso Visivo**
  - **NIMA AL QUARISMI** (`100 HP`) — Bazooka (2 colpi) / Revolver / Scimitarra · Abilità `Q`: **Richiamo dello Sha** (volo sul tappeto + scimitarra lanciabile oneshot)
  - **TWINS TOWERS** (`95 HP`) — SMG rapida / Pistola a raffica / Bong · Abilità `Q`: **Doppio / Psicosi + Nube Arcobaleno**
  - **DON MICIO** (`115 HP`) — Pompa a leva / Pistola `.45` / Tirapugni · Abilità `Q`: **Calibro .50 / Annihilator**
  - **EPICALEE** (`95 HP`) — Carabina compatta / Pistola silenziata / Taser · Abilità `Q`: **Pelata** (flashbang accecante di 3s)
  - **LVI** (`130 HP`) — AR Beretta M16 Auto / Pistola pesante / Manganello · Abilità `Q`: **Armatura Cinetica Sotto Sopra** (assorbe danni al corpo per 10s, modello ribaltato a testa in giù)
- **Mappa #1: Nuketown**: due case a 2 piani esplorabili con finestre sniper, scuolabus attraversabile, camion, cartello Nuketown, manichini e torre dell'acqua.

## Controlli
- `W A S D`: Movimento
- `Spazio`: Salto (usa con `Shift`/`C` per **slide-hop** stile Krunker)
- `Shift` / `C`: Scivolata (Slide)
- `Click Sinistro`: Spara / Colpo Corpo a Corpo
- `Click Destro`: Mira (ADS)
- `1` / `2` / `3` o Rotella: Primaria / Secondaria / Corpo a Corpo
- `R`: Ricarica
- `Q`: Attiva Abilità Speciale BO3 (quando al 100%)
- `TAB`: Tabellone punteggi (Scoreboard)
- `ESC`: Menu Pausa & Impostazioni (Sensibilità, FOV, Volume, Nickname)

## Avvio & Build
- Apri `godot/project.godot` con **Godot 4.7+** oppure avvia l'eseguibile Windows esportato (`FamilyWar.exe`).
- Per server dedicato headless: `FamilyWar.exe --headless --server --port=7777`

# FAMILY WAR — Game Design Document & Piano di Sviluppo

Questo documento raccoglie tutte le scelte concordate durante la progettazione interattiva di **FAMILY WAR**, pronte per passare alla fase di sviluppo in **Godot 4**.

---

## 1. Architettura Tecnica & Multiplayer

| Aspetto | Specifica Definita |
| :--- | :--- |
| **Engine** | **Godot 4** (GDScript + `ENetMultiplayerPeer` su UDP) |
| **Target / Distribuzione** | Progetto sorgente Godot 4 completo + build **Windows (`.exe`)** portatile per giocare su due PC |
| **Modello Rete** | **Listen Server (Host-Giocatore)** stile Minecraft LAN + supporto opzionale `--server` headless |
| **Connessione LAN / Tailscale** | L'Host clicca **Crea Lobby** (porta default `7777`, modificabile) e vede in schermata il proprio IP locale/Tailscale da condividere; i client inseriscono `IP:Porta` per entrare |
| **Opzioni Lobby (Host)** | Modalità (`TCT 6v6` / `Deathmatch FFA`), Mappa (`Nuketown`), Limite Kill e Tempo, Riempimento Bot (`ON`/`OFF` fino a 12 giocatori o `1v1` puro), Difficoltà Bot (`Recluta` / `Normale` / `Veterano`) |

---

## 2. Gameplay, Movimento & Regole di Partita

- **Feeling stile Krunker**: movimento rapido e fluido con sprint, scivolata (`Shift` / `C`) con **slide-hop** e conservazione del momentum, salto reattivo (`Spazio`), mira ADS rapida (`Click Dx`), ricarica manuale (`R`), cambio armi (`1` Primaria / `2` Secondaria / `3` Corpo a Corpo / rotella).
- **Salute & Danni**: rigenerazione salute automatica dopo pochi secondi fuori dal combattimento; moltiplicatore **Headshot** critico; nessuna granata o killstreak extra per dare risalto ad armi e abilità.
- **Abilità Speciali BO3 (`Q`)**: barra di carica `0–100%` che sale col tempo e accelera con kill, danni e assist; si attiva premendo `Q`.
- **Blocco Personaggio**: il personaggio scelto prima dello spawn resta **bloccato per tutta la partita** (si cambia tornando in lobby tra un match e l'altro).
- **Modalità**:
  - **TCT (Team Deathmatch 6v6)** — default 50 kill / 8 min; squadre distinte tramite **nametag e indicatori Blu vs Rosso** sopra i giocatori per mantenere intatto il look dei modelli.
  - **Deathmatch Tutti contro Tutti (FFA)** — default 25 kill / 6 min.
  - **Bot Offline & Riempimento Online**: navigazione su Nuketown, mira scalata per difficoltà e utilizzo attivo delle abilità speciali BO3 da parte dei bot.
- **HUD, Audio & Impostazioni**: crosshair dinamico, hitmarker visivo/sonoro (normale vs headshot), killfeed, widget abilità BO3 (`Q`), scoreboard (`TAB`), menu impostazioni (`ESC` con sensibilità mouse, FOV stile Krunker, volume SFX, nickname) e comparto SFX integrato (spari, hitmarker, reload, passi, abilità).

---

## 3. Mappa #1 — Nuketown (Stile Anni '50 Low-Poly)

Basata fedelmente sul concept [Nuketown](file:///home/antigravity/Gemini_Generated_Image_kcwgankcwgankcwg.jpg) in stile low-poly sfaccettato e scalata per la velocità di Krunker:
- **Casa Verde (Sinistra)** a 2 piani con tetto piatto, unità AC, camino, garage in mattoni, staccionata bianca e giardino.
- **Casa Gialla (Destra)** a 2 piani con tetto spiovente, garage in mattoni, staccionata bianca e giardino.
- **Interni completi esplorabili**: piano terra passante verso i giardini sul retro, scale interne e finestre da cecchino al 2° piano affacciate sulla strada centrale.
- **Centro mappa**: strada asfaltata con **scuolabus giallo** (attraversabile all'interno) e **camion bianco**, casse di legno e coperture.
- **Dettagli iconici**: cartello `NUKETOWN` con simbolo nucleare e contatore `861786`, manichini sparsi nei giardini/strada, alberi/cespugli squadrati, torre dell'acqua col simbolo radiazioni e recinzione nel deserto.

---

## 4. Roster Personaggi (6/6) — Stile Fedele ai Concept Art

Tutti i modelli 3D e gli accessori saranno realizzati in **stile low-poly sfaccettato** esattamente fedele alle immagini allegate.

| Personaggio | Concept | Statistiche | Armi (1 / 2 / 3) | Abilità Speciale BO3 (`Q`) |
| :--- | :--- | :--- | :--- | :--- |
| **BASO** | [Felpa grigia](file:///home/antigravity/Gemini_Generated_Image_elf75belf75belf7.jpg) | `85 HP` · Velocità Alta | **1.** Cecchino Bolt-Action (stile Hunter)<br>**2.** Pistola mitragliatrice compatta<br>**3.** Pugnale | **Impulso Visivo (Vision Pulse)**: rivela i nemici attraverso i muri per tutta la squadra per `6s`. |
| **NIMA AL QUARISMI** | [Principe arabo](file:///home/antigravity/Gemini_Generated_Image_k4txstk4txstk4tx.jpg) | `100 HP` · Velocità Agile | **1.** Bazooka (2 colpi)<br>**2.** Revolver<br>**3.** Scimitarra | **Richiamo dello Sha**: per `7s` vola sul tappeto volante (stile doppio salto/jetpack) e può lanciare la scimitarra stile tomahawk (oneshot, recall `1s`). |
| **TWINS TOWERS** | [Brasile #10](file:///home/antigravity/Gemini_Generated_Image_kpsvt3kpsvt3kpsv.jpg) | `95 HP` · Velocità Molto Alta | **1.** Mitraglietta SMG rapida<br>**2.** Pistola a raffica<br>**3.** Bong arcobaleno | **Doppio / Psicosi + Nube Arcobaleno**: genera `1–2` cloni esca che corrono/sparano a salve, dà speed boost + nube arcobaleno che rallenta/offusca i nemici vicini per `7s`. |
| **DON MICIO** | [Biker sigaro](file:///home/antigravity/Gemini_Generated_Image_6yugmo6yugmo6yug.jpg) | `115 HP` · Velocità Medio-Alta | **1.** Pompa a leva (stile Terminator)<br>**2.** Pistola pesante `.45`<br>**3.** Tirapugni / Catena biker | **Calibro .50 / Annihilator**: per `7s` impugna la pistola pesante potenziata che one-shotta a distanza e perfora coperture leggere. |
| **EPICALEE** | [Maglia fluo + gattino](file:///home/antigravity/Gemini_Generated_Image_hve5nehve5nehve5.jpg) | `95 HP` · Velocità Alta | **1.** Carabina d'assalto compatta<br>**2.** Pistola silenziata<br>**3.** Taser / Coltello | **Pelata**: toglie il cappellino mostrando la pelata riflettente che acceca i nemici nel raggio visivo per `3s` (modello con smartphone e gattino bianco-nero). |
| **LVI** | [Militare pelato](file:///home/antigravity/Gemini_Generated_Image_9hxd939hxd939hxd.jpg) | `130 HP` · Velocità Medio-Bassa | **1.** AR Beretta (M16 Auto)<br>**2.** Pistola pesante<br>**3.** Manganello antisommossa | **Armatura Cinetica ("Sotto Sopra")**: per `10s` assorbe i colpi al corpo e resiste alle esplosioni (vulnerabile solo agli headshot), **ribaltando il modello 3D a testa in giù** (hitbox testa in basso, visuale normale per chi gioca). |

---

## 5. Piano di Sviluppo Tecnico (Fasi Operative)

1. **Setup Toolchain & Struttura Progetto Godot 4**: installazione di `Godot 4` (headless + Windows export templates) e `Blender 4` per generare asset `.glb` low-poly sfaccettati e animati, creazione della struttura progetto `family_war/`.
2. **Asset 3D Low-Poly (Mappa Nuketown + 6 Personaggi & Armi)**: generazione delle mesh low-poly fedeli ai 7 concept (inclusi accessori come tappeto volante, scimitarra, bong, cloni, sigaro, gattino bianco-nero, smartphone, cartello `NUKETOWN`, scuolabus e interni case) con materiali flat/beveled, collider precisi e hitbox testa/corpo separate.
3. **Core FPS Krunker & Sistema Armi/Abilità**: controller prima persona con slide-hop/momentum, viewmodel braccia+armi, hitscan/proiettili (razzi bazooka, pompa multi-pellet, sniper, scimitarra lanciabile), ricarica, headshot, rigenerazione HP e tutte e 6 le abilità BO3 (`Q`).
4. **Multiplayer ENet UDP (`IP:Porta`) & Lobby System**: menu principale **FAMILY WAR**, creazione Listen Server (`IP LAN/Tailscale` mostrati a schermo + porta configurabile), connessione diretta `IP:Porta`, sincronizzazione stati, animazioni, ribaltamento 3D di **LVI**, effetto flashbang di **EPICALEE**, cloni di **TWINS TOWERS**, impulsi di **BASO**, proiettili/scimitarra di **NIMA AL QUARISMI** e Annihilator di **DON MICIO**.
5. **AI Bot, Audio SFX, HUD & Export Windows `.exe`**: pathfinding `NavigationRegion3D` su Nuketown (case, scale, giardino, strada), logica bot TCT/FFA con uso abilità, generatore SFX procedurali `.wav`, HUD completo, test automatizzati client-server in locale ed export finale `.exe` Windows.

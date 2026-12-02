# MP fase 7 — Archive Gate (combat-kant)

Status: **ONTWERP**, 2-12-2026 (Europe/Amsterdam). Alleen document. Geen code, geen tests, geen merge.
Eigenaar: RPG COMBAT. Uitvoering (scene, lobby, UI): RPG CODE, na toewijzing door RPG FORGE, op `mp-split/7-hub`.
Branche van dit document: `combat/mp-p7-p4p5-design`, draft-PR op `feature/mp-split`.
Samen met: `docs/combat/MP_P4_P5_COMBAT.md` (koopman + Colosseum).

Markering: **FEIT** = in PLAN.md, in besluiten, of in code op `feature/mp-split` @ 103f908f. **BESLOTEN** = door Dennis. **VOORSTEL** / **TEMPORARY ASSUMPTION** = niet in PLAN.md of code vastgelegd, open tot Dennis of een latere fase. **SCHATTING** = rekensom, niet in het spel gemeten.

Bronnen: `/workspace/mp_split/PLAN.md` §2.2, §4, §5, §6, §7, §9 rij 7; D10/D11/D13/D14/D16; `docs/mp_split/PHASE4.md`–`PHASE6.md`; `scripts/game_state.gd` (`enter_mp` / `_mp_switch_scene_ok`); `scripts/coop/online_hal.gd`, `seat_controller.gd`, `online_ai_seats.gd`, `coop_revive.gd`; `scripts/mp/mp_party_builder.gd`; `scripts/online/online_run_scene.gd`, `online_dls_floor.gd`, `online_dls_modes.gd`; P6-art in `tools/handwerk.txt` (PR #608, gemerged).

## 1. Wat fase 7 is (FEIT, PLAN §7 en §9 rij 7)

Fase 7 bouwt de MP-hub **Archive Gate**:

- Eigen scene `scenes/mp/archive_gate.tscn` + `scripts/mp/archive_gate.gd`.
- Neemt lobby en stoelen over van `online_hal.gd`. `online_hal` blijft een alias/redirect.
- Eigen kaart en muziekcue.
- **Eerste borden, alleen: Dungeon gate en Merchant (D10).** Het personage-scherm gaat via de menuknop, niet via een bord (fase 8). Het Colosseum-bord komt pas in fase 12 (D14/P5).
- Wissels: titel → hub, en run → hub. `GameState.enter_mp` / `exit_mp` alleen op die scenegrenzen (PLAN §2.2, risico R1).
- Nieuwe runner-suite: `--mparchivegatetest`. Geen regel in `tests.yml`, geen wijziging aan bestaande tests.
- Afhankelijk van fase 3 en 4. Na fase 0–7 is het speelbare moment: eigen personage, dungeon, persistente voortgang. Colosseum en merchant-UI zijn later (fase 11/12).
- Art (P6): hal, twee borden, koopman-NPC. RPG ART leverde dit in PR #608 (gemerged, paden in `tools/handwerk.txt`). PLAN noemt nog een placeholder (`online_hal`-tegels) tot de art er is; die aanname is **achterhaald**. TileSet `.tres` en hd2d-koppeling horen bij de bouwfase, niet bij dit document.

PLAN.md beschrijft de hub als hal (lobby, borden, koopman). Het zegt **nergens** dat er in de hub gevochten wordt, dat er vijanden spawnen, of hoe HP/MP/KO worden gereset bij terugkeer. Die gaten staan hieronder als VOORSTEL of als vraag aan Dennis.

## 2. Combat in de hub: wat er wel en niet gebeurt

### 2.1 Geen gevecht in Archive Gate (VOORSTEL)

De hub is een **veilige zone**. Er is daar geen SomArena, geen vijand, geen schade, geen wapenmeter, geen skill-cast die combat-state verbruikt, en geen CoopRevive. Lopen, lobby, borden en (vanaf fase 11) de merchant zijn de enige acties.

Reden: PLAN §7 noemt alleen hal, borden en koopman; de run begint pas ná het Dungeon-bord (bestaande `OnlineRunScene`). Een gevecht in de hub zou een tweede sim, extra snapshot en een nieuwe wipe-regel vragen, buiten de ~700 regels van fase 7.

Als Dennis wél een hall-fight wil, is dat een nieuw voorstel, niet fase 7.

### 2.2 Wat de hub wél voor combat betekent (FEIT + VOORSTEL)

| Onderwerp | Stand | Label |
|---|---|---|
| Start van een dungeon-run | Via het bord **Dungeon gate**. Host kiest modus en start; bestaande online-run (`OnlineRunScene` / `online_dls_*`). | FEIT (huidige hal) / fase 7 verhuist alleen de ingang |
| Modus-ladder | In fase 7 is Easy de werkende dungeon. Normal na Easy-vloer 10, Hard na Normal-vloer 10 (D13) is fase 10. | FEIT, PLAN §9 rij 10 |
| Colosseum | Geen bord in fase 7 (D10). Ingang en golfset: fase 12, zie `MP_P4_P5_COMBAT.md`. | FEIT |
| Merchant | Bord aanwezig (D10). Verkoop van klassewapens/harnas is fase 11 (D11, P4). In fase 7 mag het bord een stub zijn (open of "binnenkort"). | FEIT / VOORSTEL stub |
| Stoelen | Max 4. Lege stoelen worden AI vóór START_GAME. Held per stoel via `MpPartyBuilder` (`mp_s<stoel>`). | FEIT, PLAN §4 |
| Terugkeer | Run klaar, wipe, disconnect of host-weg: terug naar de hub, niet naar de titel en niet naar een verhaal-kaart. | FEIT intentie PLAN §6; scène nu nog `online_hal.tscn` |
| Persistente staat | Level, EXP, goud, tas, uitrusting, `best_floor`, `colo_best` via bundel + ACK (fase 6). Geen story-save in MP. | FEIT |
| Run-staat | `_mp_state` (meter, CD, Bulwark, taunt), HP/MP/KO, CoopRevive-teller: volle reset in de hub en bij START_GAME (§5.2). | BESLOTEN 2-12 14:46 |

## 3. Ingang dungeon en (later) Colosseum

### 3.1 Dungeon gate (fase 7)

**FEIT (huidige online hal, te hergebruiken):** de host kiest een modus, peers worden ready, `press_start` stuurt seed/modus/vloer en laadt de online run. Gasten volgen de host. Stoelen zitten in de roster (stat-sleutel, fase 5). `SomArena.member` / `hero` lezen in MP `GameState.mp.seats` (geen Dax-terugval).

**VOORSTEL, bouwregels voor fase 7:**

1. Alleen het bord Dungeon gate start een run. Geen stille start vanuit een menu in v1.
2. De roster wordt bij START_GAME bevroren: klasse, level, uitrusting, of de stoel mens of AI is. Geen merchant midden in de run (P4 keuze 4a: alleen Archive Gate). Mid-run level-up (D8) blijft via de bestaande snapshot/roster.
3. AI-vulling gebeurt op de host, één keer, vlak vóór START_GAME (zelfde moment als nu `OnlineAiSeats.fill` / `SeatController.lobby_rows`). Daarna 4 stoelen.
4. Na de run (klaar, wipe, disconnect, host weg) laadt elke peer `archive_gate.tscn`, niet `online_hal.tscn` (die redirectt hooguit).
5. `GameState._mp_switch_scene_ok` moet `scenes/mp/archive_gate.tscn` accepteren, naast of in plaats van `ONLINE_HALL_SCENE`. Zonder die regel faalt `enter_mp` op de nieuwe hub (FEIT: `game_state.gd:85-96` staat nu alleen `online_hal.tscn` of de titel toe).

Locked Normal/Hard in fase 7 blijven zoals de huidige `LOCKED_MODES`, tot fase 10.

### 3.2 Colosseum (niet in fase 7; haak voor fase 12)

**FEIT, PLAN §7 en §9 rij 12:** het Colosseum-bord komt in fase 12, nadat de golfset is goedgekeurd (D14/D16, P5). `ArenaRun.coop_blocked()` gaat alleen voor MP omhoog; solo-Colosseum (5 golven) blijft. De run is een eigen soort in `OnlineRunScene`, niet `arena_room.gd` (P5 §9.5).

**VOORSTEL voor de fase-7-scene, zodat fase 12 niet hoeft te slopen:** reserveer in de hal een bord-anker (zelfde patroon als P6-art), maar toon het bord niet en maak het niet interactief. Geen Colosseum-startknop, geen golfstate in de hub.

Poorten (BESLOTEN, P5-2a): Easy/Normal/Hard-circuit bij `best_floor[modus] >= 3 / 20 / 60`. Fase 12 leest dat uit `MpProgress`; fase 7 hoeft het bord niet te tekenen.

## 4. Stoelen en AI-vulling

### 4.1 Regels die al staan (FEIT)

- Altijd maximaal 4 stoelen (`Protocol.MAX_PLAYERS`).
- `SeatController` / `OnlineAiSeats`: lege stoelen worden AI; de rolvolgorde vult eerst tank, dan heal, dan de overige klassen (`seat_controller.gd:77-150`).
- `MpPartyBuilder.build_seats` (PLAN §4, fase 5): mensen krijgen hun gevalideerde stat-sleutel (level ≤ cap, bestaande gear-ids, tier ≤ level). AI krijgt **het gemiddelde menselijke level** (naar beneden afgerond, min 1) en **startuitrusting**, gefilterd op `gear_allowed` voor dat level (`mp_party_builder.gd:86-115`).
- Een gast die tijdens de run wegvalt: de stoel wordt AI, de **bestaande held** blijft (level, gear, HP). De run gaat door (PLAN §6). Dat is iets anders dan lobby-AI: die start-gear houdt de gevallen speler niet ineens T1.
- Host valideert de stat-sleutel; ongeldig → lv 1 zonder gear.

### 4.2 Aanpassing die D1 vraagt (VOORSTEL)

`SeatController.fill_heroes` vult nu met **verhaal-held-ids** (`dennis`, `lotte`, `noor`, `orion`, `kael`) en mapt die daarna naar een klasse. Dat botst met D1 (geen verhaalhelden als jouw personage) en met `mp_s<stoel>`. In MP moet de vulling **op klasse** (warrior / priest / …), niet op story-ids. Zelfde rolvolgorde: eerst tank, dan heal, dan dps/control. De `base_hero`-sprite blijft tijdelijk tot fase 9 (PLAN §4), maar de stoel-id en de naam zijn `mp_s<n>` / `AI n`.

### 4.3 AI-uitrusting (besloten: startset)

PLAN §4 zegt letterlijk: AI-stoelen krijgen de startset. P5 gaat ervan uit dat er altijd 4 helden zijn en schaalt alleen vijand-HP met het aantal **mensen** (×0,85…1,00). Als lobby-AI op Hard lv 30 T1-gear houdt, is een Warrior-AI ATK 146 / DEF 109 tegen een mens met T5 ATK 211 / DEF 178 (basis uit `statgroei.json` + P3-tabel; zie `MP_P4_P5_COMBAT.md` §2.2). Een run met 1 mens en 3 T1-AI's is dan structureel zwakker dan de h-factor aanneemt.

**BESLOTEN (Dennis, 2-12-2026 14:39): lobby-AI krijgt de vaste startset**, zoals PLAN §4. De TEMPORARY ASSUMPTION vervalt; `build_seats` blijft ongewijzigd. Het balansgat hierboven is daarmee bewust en wordt in de sim gemeten (`MP_P4_P5_COMBAT.md` §4.3), niet met gear opgelost.

## 5. Revive en state-reset

### 5.1 Tijdens een dungeon-run (FEIT, bestaande online-DLS)

| Moment | Gedrag | Bron |
|---|---|---|
| Start van de run | `CoopRevive.begin_run`: teller `revives = 0`. Elke stoel heeft **1** CoopRevive-lading per run (`REVIVES_PER_RUN := 1`). | `coop_revive.gd:57, 87-94` |
| Easy, vloer > 1, bij binnenkomst | Levenden +50% max HP en max MP (`COOP_EASY_FLOOR_HEAL_PCT`). KO blijft liggen. | `online_dls_floor.gd:111-120`, `som_data.gd:222` |
| Easy, rustvloer 5, bij binnenkomst | Eerst die 50%, dan levenden vol, dan KO op volle HP via `apply_rest`. Teller blijft staan. | `dls.json` easy.rest `[5]`; `apply_easy_entry` |
| Normal / Hard, gewone vloer | `apply_easy_entry` doet **niets** (alleen `mode == "easy"`). Geen automatisch vloerherstel. | `online_dls_floor.gd:115-116` |
| Normal / Hard, rustpunt | Speler activeert de prop; host roept `coop_apply_online_rest`: actieve stoelen (ook KO) gaan naar volle HP/MP, KO staat op. Teller blijft staan. Geen story-save. | `som_arena.gd:3046-3098`, `dungeon100_rustpunt.gd` |
| Rustvloeren | Easy: 5. Normal: 10, 20, 30, 40. Hard: solo-regel, elke 10e vloer (`REST_INTERVAL := 10`). | `data/online/sims/dls.json`, `dungeon100_rules.gd:36, 80-81` |
| Kanaal-revive in het gevecht | 1× per stoel per run, 30% HP (`HP_PERCENT`, zelfde constante als solo-arena). | `coop_revive.gd` |
| Drankjes / veren | Niet in MP v1 (P4 keuze 5b, D11). Ring is in MP verborgen (besluit Dennis 2-12 09:13); item-use in de Ring is dus geen MP-pad. | BESLOTEN |
| Party-wipe | Run eindigt als elke stoel down is (`coop_wiped`). | `som_arena.gd:33, 3203-3209` |

Tussen rustpunten op Normal/Hard (tot 9 vloeren) is sustain alleen Priest-heal, skills, en die ene revive. Dat is de combat-impact van “geen consumables”; besloten (2-12 14:46): geen extra herstel in v1, eerst meten; onder 60% winkans zonder Priest terug naar Dennis (`MP_P4_P5_COMBAT.md` §2.3).

Colosseum (BESLOTEN, P5-6a, fase 12, niet fase 7): pauze 6 s, levenden +30% HP, KO staat op met 30% HP **zonder** revive-lading.

### 5.2 Terug in de hub / start van een nieuwe run (BESLOTEN — vraag 2)

PLAN zegt niet wat er met HP, MP, KO, `_mp_state` en de revive-teller gebeurt als de party de hub weer in loopt.

**BESLOTEN (Dennis, 2-12-2026 14:46):** bij terugkeer naar Archive Gate, en opnieuw bij START_GAME van de volgende run:

- HP en MP van elke stoel naar max.
- KO weg, iframes/status/zones weg.
- `_mp_state` per stoel leeg (meter 0, spell-CD 0, Bulwark 0, taunt weg).
- CoopRevive-teller 0 (dat doet `begin_run` al bij een nieuwe run; in de hub is er geen teller nodig).
- Persistent blijft wat fase 6 al bewaart: level, EXP, goud, tas, uitrusting, `best_floor`, `colo_best`, `applied_grants`.

Zonder deze reset zou een wipe of een nipte finish de volgende run in de hub “ziek” starten, en zonder drankjes is dat onnodig hard. Fase 7 bouwt dit (RPG CODE).

### 5.3 Wipe en beloning (BESLOTEN, D9-analoog — vraag 4)

PLAN §6 regelt disconnect en host-weg, niet expliciet party-wipe in de dungeon. P5 zegt voor het Colosseum al: circuit stopt, gecleared golven zijn uitbetaald.

**BESLOTEN (Dennis, 2-12-2026 14:46):** hetzelfde voor de dungeon. Wipe → terug naar Archive Gate. ACKte vloeren blijven (D9). De vloer waarop de wipe gebeurde levert geen bundel. Het ledger van die vloer vervalt, zoals bij “host weg midden op een vloer” (`MpRunLedger.discard`).

## 6. Netcode-notities (combat-relevant)

| Onderwerp | Regel | Label |
|---|---|---|
| Autoriteit | In een run is de host autoritair (spawn, schade, skills, revive, ledger, bundel). De hub zelf is geen gevechtssim: roster, ready en start zijn het bestaande lobby-protocol (`VERSION_ONLINE = 2`, additieve velden). | FEIT |
| Scenegrenzen | `enter_mp` / `exit_mp` alleen titel ↔ Archive Gate. Geen switch midden in een run (R1). | FEIT, PLAN §2.2 |
| Allow-list | `_mp_switch_scene_ok` moet de nieuwe hub-scene kennen (zie §3.1 punt 5). Tests in `--mparchivegatetest`. | FEIT gat in huidige code |
| Redirect | `online_hal.tscn` blijft bestaan als alias en wijst in MP naar Archive Gate, zodat oude paden en suites niet breken. Solo/LAN-paden buiten MP ongewijzigd. | FEIT intentie PLAN §9 rij 7 |
| Disconnect in de run | Gast: ACKte vloeren blijven, stoel wordt AI, run gaat door, gast komt in de hub met “Connection lost.” Host weg: run stopt, iedereen met ACKte beloning naar de hub, “The host stopped the run.” | FEIT, PLAN §6 |
| Disconnect in de hub | PLAN zegt dit niet apart. **VOORSTEL:** geen run, dus geen ledger. De gast is gewoon weg uit de lobby; de host blijft in de hub met de overgebleven stoelen (AI vult pas weer bij de volgende START_GAME). | TEMPORARY ASSUMPTION |
| Merchant (fase 11) | P4 open vraag: aankoop lokaal in `MpStore` of host-gevalideerd. Combat volgt de gear in de stat-sleutel bij START_GAME; cheaten in de hub is casual (PLAN R9, geen server-autoriteit, TEMPORARY ASSUMPTION). Niet beslissen in fase 7. | open, niet fase 7 |
| Determinisme | De hub hoeft niet deterministisch te simuleren. Wel: dezelfde roster + seed moet op host en gast dezelfde stoelhelden bouwen (`MpPartyBuilder`, al getest in `--mppartytest`). De run zelf blijft host-sim + snapshot (T1: host tikt de wereld 1× per frame). | FEIT |
| Background (Android) | Host-pauze beëindigt de sessie; MP-staat gaat nooit naar een verhaal-save (PLAN §6). Terugkeer is de hub of de titel, niet een half bewaarde run. | FEIT |

## 7. Testplan — nieuwe suite `--mparchivegatetest`

Alleen registreren in de runner-lijst van `scripts/game_state.gd`. **Geen** regel in `.github/workflows` of `tests.yml`. Geen bestaande test wijzigen. Lokaal naast `--mpsolobaselinetest`.

Voorstel (fase 7 bouwt dit; dit document levert alleen de lijst):

1. `archive_gate.tscn` laadt. Geen SomArena, geen vijand-nodes, geen `_mp_state`-tick.
2. Zichtbare borden: Dungeon gate en Merchant. Geen Colosseum-bord, geen interactie op een reserve-anker.
3. `enter_mp` slaagt op de titel (met `allow_title`) en op Archive Gate; faalt als de huidige scene een run is.
4. `online_hal` in MP leidt naar Archive Gate (redirect of alias), zonder een tweede lobby-logica.
5. Host + 1–3 lege stoelen: bij START_GAME zijn er 4 stoelen, AI op klasse (niet `dennis`/`lotte` als id), helden via `MpPartyBuilder`, id `mp_s<n>`.
6. Run starten via Dungeon gate komt in `OnlineRunScene`; Easy is speelbaar. Normal/Hard blijven in fase 7 op slot (tot fase 10).
7. Run-einde, party-wipe, gast-disconnect en host-weg keren terug naar `archive_gate.tscn`. ACKte beloning blijft; de open vloer niet (als fase 6 al in de branch zit — FEIT).
8. Tweede START_GAME vanuit de hub: HP/MP vol, geen KO, `_mp_state` leeg, revive-teller 0 (besloten 2-12 14:46, vraag 2).
9. `exit_mp` op de weg hub → titel zet `active` terug op solo; `--mpsolobaselinetest` blijft groen.
10. Geen schrijfactie naar `user://save_*` / autosave / `som_save_*` tijdens hub of run (fase 4-guard).

Geen performance-meting op de S25 in deze suite (PLAN R2 blijft een toestel-probe).

## 8. Wat dit document niet is

- Geen implementatie van `archive_gate.tscn/gd`, geen wijziging aan `online_hal.gd`, `mp_quick_skills.gd`, lobby- of icoon-bestanden (die zijn van RPG CODE).
- Geen merchant-logica (fase 11) en geen Colosseum-golven (fase 12).
- Geen wijziging van de tijdelijke combatgetallen (CD 60 ticks, MP-kosten 4/8/15, Overload, Bulwark 112 px, psytech-stagger, Priest-heal, FX-timing); die blijven TEMPORARY tot kalibratie.

## 9. Open punten (samenvatting)

Volledige keuzekaart met opties en advies: `MP_P4_P5_COMBAT.md` §6.

| # | Vraag | Waarom fase 7 het voelt |
|---|---|---|
| 1 | ~~AI-uitrusting~~ **BESLOTEN 2-12 14:39: startset** (PLAN §4) | Een 1-mens-run is zwaarder; meten in de sim, niet met gear. |
| 2 | ~~State-reset~~ **BESLOTEN 2-12 14:46: volle reset** (HP/MP vol, geen KO, `_mp_state` leeg, teller 0) | PLAN zwijgt; zonder reset start de volgende run met KO/leeg MP. |
| 3 | ~~Extra herstel~~ **BESLOTEN 2-12 14:46: niet in v1, eerst meten** (<60% zonder Priest → Dennis) | Fase 10, maar het ontwerp moet nu vastliggen. |
| 4 | ~~Wipe~~ **BESLOTEN 2-12 14:46: terug naar hub, ACKte vloeren blijven** | PLAN §6 noemt wipe niet expliciet. |

Conflicten met PLAN.md: zie `MP_P4_P5_COMBAT.md` §7.

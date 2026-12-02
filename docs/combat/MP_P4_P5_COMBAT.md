# MP P4 + P5 — combat-kant (koopman en Colosseum)

Status: **ONTWERP**, 2-12-2026 (Europe/Amsterdam). Alleen document. Geen code, geen tests, geen merge.
Eigenaar: RPG COMBAT. Bouw: fase 11 (`mp-split/11-merchant`) en fase 12 (`mp-split/12-colosseum-coop`), niet deze PR.
Samen met: `docs/combat/MP_FASE7_ARCHIVE_GATE.md`.

Markering: **FEIT** / **BESLOTEN** / **VOORSTEL** / **TEMPORARY ASSUMPTION** / **SCHATTING** zoals in P4/P5.

Bronnen: P4, P5, `P5_farm_mitigatie_VOORSTEL.md`, `BESLUITEN_P4_P5.txt`, PLAN.md D11/D14/D15/D16; `data/mp/statgroei.json`, `startwapens.json`, `klasse_skills.json` op `feature/mp-split` @ 103f908f; `scripts/mp/mp_reward_rules.gd` (colo-tabel, al in fase 6); bestaande online-DLS herstel in `online_dls_floor.gd` / `coop_revive.gd`. Budgetscripts herberekend op 2-12-2026: `proposals/bijlagen/p5_golfbudget.py`, `p5_farmcheck.py`.

P4 en P5 zelf zijn **BESLOTEN** (D16, 1-12-2026). Dit document herhaalt die tabellen niet als nieuw voorstel. Het trekt er de **combat-gevolgen** uit, markeert wat gemeten is en wat niet, en legt de nog open keuzes voor.

## 1. Vaste besluiten (niet wijzigen)

**P4 (merchant):** 1a richtprijzen, schild 50%; 2a verkoop 50% + inruilknop; 3a één prijstabel; 4a alleen Archive Gate; 5b geen consumables in v1 (later tweede tab); 6a goudoverschot accepteren.

**P5 (Colosseum):** 1a drie circuits × 10 golven, baas op 5 en 10; 2a poort `best_floor` ≥ 3 / 20 / 60; 3b milestone-EXP 15–35 per golf, geklemd op het modusplafond; 4b 100% van de basistabel bij herhaling; 5a bonus +5% per extra mens / zegel / no-KO, max +30%, alleen op goud; 6a pauze +30% HP, KO staat op met 30% zonder revive-lading; 7a Chain Hound + The Redactor (recolor-placeholder); 8a doelregel per archetype; 9a HP × 0,85 / 0,90 / 0,95 / 1,00 bij 1–4 mensen, kalibreren met sim.

**Farm (1-12-2026 22:42, card t1218s7723):** goud optie 1 — co-opbonus alleen bij de eerste clear; herhaling 100% basis zonder bonus (521 / 653 / 937). EXP optie 0 — geen extra limiet. Daglimiet (optie 2) **niet** besloten: pas samen met de drankjes-tab opnieuw naar Dennis. Eerste-clear goud bij max +30%, per golf afgerond (Forge 2-12-2026): 679 / 851 / 1 219. EXP 170 / 242 / 300.

Tijdelijke combatgetallen, niet in dit document heropend: CD 60 ticks, MP-kosten 4/8/15, Overload, Bulwark 112 px, psytech-stagger, Priest-heal, FX-timing.

## 2. P4 — gear, prijzen en sustain zonder consumables

### 2.1 Hoe gear in de stats komt (FEIT + BESLOTEN)

- De merchant (fase 11) verkoopt alleen klassewapens en harnas, voor MP-goud, in Archive Gate (D11, P4-4a). Geen rustvloer-winkel, geen Colosseum-winkel, geen accessoires.
- Tier-poort (P3/D15, P4-1a): T2 lv 9, T3 14, T4 20, T5 25. De host weigert gear boven het level in de stat-sleutel (fase 5). Extra goud koopt dus nooit een te hoge tier.
- Startset T1 is gratis en niet verkoopbaar (P3 advies 1, D15). Warrior: wapen + harnas + helm + schild. Andere klassen: wapen + jas/gewaad + kap.
- Inruil 50% bij aankoop van de volgende tier (P4-2a). Eén prijstabel voor alle modi (P4-3a).
- T2–T5-itemdata staat **nog niet** in `data/mp/startwapens.json` (FEIT: alleen 12 T1-stukken). Stats van T2–T5 komen uit de goedgekeurde P3-tabellen (§3.2–3.3) en moeten in fase 11 (of eerder, append-only) de data in. Tot die tijd kan een stoel in code geen T2+ dragen.

Prijzen (BESLOTEN, P4 §8.2):

| Tier | Lv | Wapen | Harnas / jas / gewaad | Helm / kap | Schild (Warrior) | Set Warrior / andere |
|---|---|---|---|---|---|---|
| T1 | 1 | 0 | 0 | 0 | 0 | 0 / 0 |
| T2 | 9 | 300 | 200 | 200 | 100 | 800 / 700 |
| T3 | 14 | 600 | 400 | 400 | 200 | 1 600 / 1 400 |
| T4 | 20 | 1 000 | 700 | 700 | 350 | 2 750 / 2 400 |
| T5 | 25 | 1 500 | 1 000 | 1 000 | 500 | 4 000 / 3 500 |

Goudcurve (SCHATTING, `p4_goudcheck.py`, niet herberekend dit document: dezelfde scriptuitvoer als P4): met inruil is elke tier op het openingsmoment betaalbaar. Eind-overschot na één doorloop ≈ 7,2–8,1k (P4-6a, geaccepteerd). Colosseum-goud zit daar niet in (P4 §3.7).

### 2.2 Wat de tiers met combat-stats doen (gemeten basis + P3-tabel)

Basistats: **FEIT**, `data/mp/statgroei.json`. Wapen/harnas T2–T5: **BESLOTEN** in P3, nog niet in de JSON. Som = basis + gear, alsof `Equipment.effective_stat` de P3-waarden optelt. Geen battlesim.

Warrior (zwaard-ATK + schild+helm+harnas-DEF):

| Level | Tier | Basis ATK / DEF / HP | + gear ATK / DEF | Totaal ATK / DEF |
|---|---|---|---|---|
| 1 | T1 | 13 / 9 / 46 | +5 / +7 | 18 / 16 |
| 9 | T2 | 48 / 35 / 158 | +20 / +19 | 68 / 54 |
| 14 | T3 | 70 / 51 / 228 | +32 / +32 | 102 / 83 |
| 20 | T4 | 97 / 70 / 312 | +48 / +51 | 145 / 121 |
| 25 | T5 | 119 / 86 / 382 | +70 / +76 | 189 / 162 |
| 30 | T5 | 141 / 102 / 452 | +70 / +76 | 211 / 178 |

Zelfde held op T1-gear (PLAN §4-AI) op lv 30: ATK 146 / DEF 109 — ≈ 31% minder ATK en 39% minder DEF dan T5. Lobby-AI houdt de startset (**BESLOTEN**, Dennis 2-12-2026 14:39, vraag 1); dit gat is dus bewust en moet in de sim zichtbaar blijven (§4.3).

Mage (roede ATK/MAG; licht kap+gewaad): lv 1 T1 MAG 11+5=16; lv 20 T4 68+30=98; lv 30 T5 98+46=144. Priest-scepter en Psytech-prisma volgen P3 §3.2. HP blijft ongeacht gear de P2-tabel (452 / 242 / 293 / 291 / 324 op lv 30 voor Warrior / Mage / Priest / Psytech / Archer) — harnas geeft geen max-HP, alleen DEF/MDEF/(soms MAG).

Combat-gevolg: de dungeon-ladder (P8) en het Colosseum (P5-massa) zijn gekalibreerd op “level + passende tier”. Wie te laat inruilt (P4-risico, Warrior route B zonder knop) vecht 1–3 vloeren met de vorige tier; dat is een tempoprobleem, geen goudprobleem (P4 §3.5). Hub-only merchant (4a) maakt die hinterstand bewust: je koopt pas bij het volgende Archive Gate-bezoek. Voortgang van gecleared vloeren is veilig (D9).

### 2.3 Geen consumables in v1: impact op revive en sustain

**BESLOTEN (P4-5b, D11):** in v1 geen Potion, Magic Water of Phoenix Feather. De later-tab (prijzen 30 / 50 / 200 en %-effecten) is VOORSTEL en pas aan de orde bij die tab, samen met de daglimiet.

Zonder items is dit de hele sustain-kit:

| Bron | Wanneer | Wat | Label |
|---|---|---|---|
| Priest `genees` / `grote_genezing` / `lichtkolom` | In het gevecht, MP 4 / 8 / 15 (TEMPORARY) | Genezen; geen kanaal-revive (AI geneest liggende stoelen niet, `som_arena.gd` M8) | FEIT pad, getallen tijdelijk |
| CoopRevive | 1 lading per stoel per run | Opstaan met 30% HP | FEIT |
| Easy, vloer > 1 | Automatisch bij binnenkomst | Levenden +50% HP/MP; KO blijft liggen | FEIT |
| Easy rustvloer 5 | Automatisch bij binnenkomst | Iedereen vol, KO staat op; teller blijft | FEIT |
| Normal (rust 10/20/30/40) en Hard (elke 10e) | Prop gebruiken | Iedereen vol HP/MP, KO staat op; teller blijft | FEIT |
| Colosseum-pauze | Elke 6 s tussen golven (fase 12) | Levenden +30% HP; KO staat op met 30%, **geen** lading | BESLOTEN P5-6a |
| Feniksveer / potion | — | Niet in v1 | BESLOTEN |

**Gevolg (SCHATTING, niet in een run gemeten):**

- **Easy-dungeon** is het soepelst: 50% per vloer + volle rust op 5 + 1 revive.
- **Normal/Hard-dungeon** heeft tot 9 vloeren zonder automatisch herstel. Een tweede KO op dezelfde stoel vóór het rustpunt is definitief voor die stoel (teller al gebruikt). Een party zonder Priest leunt op één revive en op niet-geraakt worden. Dat is bewust strakker dan Easy, maar het is **niet** met een sim getoetst.
- **Colosseum** is soepeler tussen golven dan Normal/Hard tussen vloeren (iedereen komt terug), maar er is geen rustpunt-vol-heal en geen veren bij een wipe. Wipe stopt het circuit; gecleared golven blijven betaald.

**BESLOTEN (Dennis, 2-12-2026 14:46, vraag 3):** geen extra tussen-vloer-herstel op Normal/Hard in v1. Eerst meten met de sim (§4.3 stap 4); zakt de winkans zonder Priest onder 60%, dan gaat dat terug naar Dennis.

## 3. P5 — Colosseum, combat-kant

Uitvoering is fase 12. Fase 7 toont het bord niet (`MP_FASE7_ARCHIVE_GATE.md` §3.2). Beloningstabellen staan al in `MpRewardRules` (fase 6). Hier de combat-samenvatting en het meetplan.

### 3.1 Vorm en poort (BESLOTEN)

Drie circuits, elk 10 golven, baas op 5 (Chain Hound) en 10 (The Redactor). eff golf 1→10: Easy 5→20, Normal 24→60, Hard 60→99. Vijandschade: Easy-troep ×1,2 en baas ×2,2; Normal/Hard ×2,2. Stats uit bestaande `Scaling.monster_stats`. Poort: `best_floor` ≥ 3 / 20 / 60. Pauze: §2.3. Leave: gast verlaat alleen zichzelf, houdt beloning van gecleared golven. Nederlaag: alle vier KO → circuit stopt.

Samenstelling (alle circuits, 4 stoelen; representanten per modus in P5 §9.2):

| Golf | Naam | Samenstelling | Max tegelijk |
|---|---|---|---|
| 1 | Warm-up | 6 Swarm | 4 |
| 2 | Line-up | 3 Brute + 3 Swarm | 5 |
| 3 | Crossfire | 2 Shooter + 4 Swarm | 5 |
| 4 | Ink Tide | 1 Caster + 2 Brute + 3 Swarm | 5 |
| 5 | Chain Hound | mini-baas + 2 Swarm (fase 2: +2 pups, totaal ≤ 5) | 5 |
| 6 | Armour Check | 3 Armoured + 2 Shooter + 2 Swarm | 6 |
| 7 | Siege | 2 Caster + 2 Brute + 1 Shooter | 5 |
| 8 | Overrun | 12 Swarm (stroom) + 2 Shooter | 6 |
| 9 | Twin Elites | 2 Elite (HP × 2,5) + 6 Swarm (stroom) | 6 |
| 10 | The Redactor | eindbaas (fase 2: +2 adds; totaal ≤ 4) | 4 |

Reinforcement: rest spawnt in batches als levende vijanden ≤ 2; spawn minstens 3 tegels van elke held. Plafond ≤ 8 levende vijanden (snapshot). Zones ≤ 6, roots ≤ 4, boss-telegraphs ≤ 2.

Nieuwe aanvallen (typen BESLOTEN, ticks SCHATTING tot de sim): `swarm_nip`, `brute_slam`, `shooter_bolt`, bestaande gele `inktspuw`/`inktplas` (onderbreekbaar), `elite_quake`. Windup-minima volgens `COMBAT_DESIGN.md`. Perfect dodge in co-op, als die later aan gaat: alleen de aanvallende vijand bevriest, niet de baas.

Doelregel per archetype (P5-8a): Swarm dichtstbij; Brute/Armoured hoogste threat anders dichtstbij; Shooter laagste HP% in bereik (gelijk → laagste stoel); Caster vaste rotatie; Elite hoogste threat. In de gewone MP-dungeon geldt nu al: eerst actieve Challenge (taunt), dan dichtstbijzijnde levende Bulwark binnen 112 px, anders dichtstbij (`som_arena.gd` `_mp_target_for`, 103f908f). Het Colosseum **verengt** dat niet; het zet er de archetype-regel bovenop. Zonder aangesloten Challenge valt “hoogste threat” terug op “dichtstbij” (P5 risico).

### 3.2 Schaling 1–4 stoelen (BESLOTEN 9a, factoren SCHATTING)

AI vult altijd tot 4 helden, dus aantal vijanden en `max_alive` blijven gelijk. Alleen HP van troep en baas schaalt met het aantal mensen: ×0,85 / 0,90 / 0,95 / 1,00. ATK en aantallen schalen niet (anders ziet een gast vijanden over het snapshot-plafond van 8 niet).

Deze factoren zijn een eerste gok. AI ontwijkt geen telegraphs (`som_ally.gd`, FEIT). Een run met 1 mens kan daardoor **harder** zijn dan met 4, vooral omdat lobby-AI op de startset blijft (**BESLOTEN**, vraag 1). De h-factoren moeten dat gat dragen; de sim (§4.3) toetst of ×0,85 bij 1 mens genoeg is. Terugval als AI-vulling uit staat (tests): aantal `ceil(n × s / 4)`, enz. (P5 §3.2).

HP-massa bij 4 mensen (SCHATTING, `p5_golfbudget.py`, 2-12-2026 herberekend, zelfde getallen als P5 §3.5):

| Golf | Easy | Normal | Hard |
|---|---|---|---|
| 1–4, 6–9 (som, geen baas) | 204, 304, 290, 480, 584, 758, 1 231, 1 156 | 678, 1 035, 986, 1 617, 1 958, 2 613, 3 824, 4 061 | 3 474, 3 560, 3 735, 4 924, 6 035, 5 636, 13 452, 11 283 |
| 5 Chain Hound (incl. 2 Swarm) | 2 744 (baas 2 618 @ eff 12) | 8 778 (8 392 @ 40) | 20 881 (19 259 @ 77) |
| 10 The Redactor | 16 154 (@ 20) | 55 223 (@ 60) | 109 071 (@ 99) |

Baasformule (SCHATTING): `HP = 9 × HP(mech_wachter, eff) × 3,8 × 3,35` voor de eindbaas, mini-baas 25%. IJking Page Warden Easy eff 10: formule HP 9 051 vs probe 9 968; ATK 191 vs 192. Daarna × h-factor. Aanvallen en fases: P5 §3.6 (lash/gnash/rake; bar/stamp/strike/cross/pool). Geen enrage. Stagger-venster zoals Page Warden; `break_damage` komt uit de sim. Art: recolor-placeholder tot RPG ART (P5-7a).

Doelduur (ontwerpdoel, **niet gemeten**): gewone golf 60–90 s, mini-baas ≈ 2 min, eindbaas 3–4 min, circuit ≈ 15 min.

### 3.3 Milestone-EXP, goud en farm

Tabellen: P5 §9.3. Al ingebouwd in `MpRewardRules.colo_wave_reward` (FEIT, fase 6): bonus alleen als `k > colo_best[modus]`; herhaling 100% basis; EXP nooit met bonus, wel geklemd op het P8-plafond (Easy lv 10 = 1 215 EXP, Normal 20 = 5 415, Hard 30 = 12 615).

| Circuit | EXP elke clear | Goud eerste clear (max +30%) | Goud herhaling |
|---|---:|---:|---:|
| Easy | 170 | 679 | 521 |
| Normal | 242 | 851 | 653 |
| Hard | 300 | 1 219 | 937 |

Herberekend 2-12-2026 met `p5_golfbudget.py` en `p5_farmcheck.py`: sommen en per-golfbedragen gelijk aan P5 §9.3. Dat is **script-uitvoer**, geen gevechtsmeting.

Farm-oordeel (SCHATTING, tijdsaanname circuit 15 min / dungeon-vloer 3 min, ongemeten):

- EXP-tempo Colosseum ≈ 32–37% van de dungeon in hetzelfde venster; alleen-Colosseum is 2,4–3,1× trager naar het plafond. Geen extra EXP-rem nodig (besloten optie 0).
- Goud-tempo bij herhaling ≈ dungeon-tempo; +30% alleen de eerste clear (besloten optie 1).
- Na T5 geen sink (P4-6a). Daglimiet blijft open tot de drankjes-tab; dit document heropent die keuze **niet**.

Mitigatie die nog als optie in het voorstel-document staat, voor als de drankjes-tab komt (niet voor nu):

| Optie | Inhoud | Stand |
|---|---|---|
| 0 | Niets extra's | Verworpen voor goud (bonus zou anders oneindig herhalen); voor EXP gekozen |
| 1 | Bonus alleen eerste clear | **BESLOTEN** voor v1-goud |
| 2 | Dag- of sessieplafond | **Open**, later, met de tab. Voorbeelden: 1 / 2 / 4 circuits per modus per dag |
| 3 | Afnemende EXP bij herhaling | Afgewezen |

### 3.4 Host, seed, tests (fase 12)

Host spawnt, kiest doelen, rekent threat, zegels en beloning. Golfseed SHA256-gebaseerd (niet Godot `hash()`), zodat CI en Android gelijk spawnen. Suite `--mpcolosseumtest`, runner-only, inhoud P5 §4: gelijke seed op twee peers, ≤ 8 levende vijanden, elke golf eindigt, doelregel, pauze-herstel zonder lading, bundel idempotent, EXP-tabel en plafond, disconnect houdt gecleared golven, zegel-tellers deterministisch. Bestaande `--arenatest` e.d. ongewijzigd. Solo-Colosseum ongewijzigd.

## 4. Battle-sim meetplan

### 4.1 Wat nu wél is gerekend (geen gevecht)

| Wat | Tool | Wanneer | Resultaat |
|---|---|---|---|
| P8-goud/EXP-curve, P4-marges | `p4_goudcheck.py` | P4, 1-12 | Tiers betaalbaar met inruil; overschot 6,7–8,1k |
| Golf-HP-massa, EXP, goud, baasformule-ijking | `p5_golfbudget.py` + eerdere `probe_p5.gd` | P5, herberekend 2-12-2026 | Tabellen §3.2–3.3; Page Warden HP 9 051 vs probe 9 968 |
| Farm-tempo, restgat, dagcap-voorbeelden | `p5_farmcheck.py` | 2-12-2026 | EXP 32–37% van dungeon; goud herhaling ≈ 100% dungeon |
| Warrior-totaal ATK/DEF per tier | `statgroei.json` + P3-tabel | 2-12-2026 | Tabel §2.2 |

### 4.2 Wat níet is gemeten

Er is **geen** headless gevechtssim van een MP-Colosseum-circuit of van een MP-dungeon-vloer met P1-skills + P3-gear + 1–4 mensen. De golfset, nieuwe aanvallen en de twee bazen zitten niet in de engine. `tools/battlesim/` (Page Warden, F5, D100, Golem) kent deze circuits niet. Een snelle sim op de box is daardoor nu **niet haalbaar**; winkans, echte duur, en of de h-factoren kloppen, zijn onbekend.

### 4.3 Meetplan (VOORSTEL, vóór of in fase 12; eigen runner, geen `tests.yml`)

Doel: h-factoren en `break_damage` kalibreren, sustain zonder drankjes toetsen, baasduur vangen. Winkans-doel 60–90% (zelfde band als Page Warden, `page_warden_boss.gd:32`).

1. **Uitbreiding battlesim**, niet de live scene: headless, deterministisch, seed vast, host-logica alleen. Input: circuit, modus, h = 1–4, klassenmix, level = P8 L* bij golf 1, gear mensen = hoogste toegestane tier, gear lobby-AI = startset T1 (BESLOTEN, vraag 1). Extra cel: 1 mens + 3 T1-AI op Hard lv 30 als zwaarste geval.
2. **Per cel** 200 seeds (zelfde orde als Page Warden): Easy/Normal/Hard × h 1–4 × (volle party met Priest, en een run zonder Priest). Rapport: winkans, mediane duur per golf en per circuit, KO-telling, aantal revive-ladingen, of golf 8/9/10 het plafond van 8 vijanden of 2 telegraphs raakt, DPS vs baas-HP.
3. **Aanpassen alleen van SCHATTING-velden** na de sim: h-factoren, `break_damage`, eventueel baas-HP als de formule ver naast de winkans zit. Besloten kaders (10 golven, poorten, EXP/goud, 30%-pauze, geen consumables) niet stilletjes wijzigen.
4. **Dungeon-zijde (fase 10, zelfde tool):** Normal- en Hard-strook zonder vloerheal, met 1 revive, met/zonder Priest, 9 vloeren tot het rustpunt. Als de winkans zonder Priest onder 60% zakt, gaat dat terug naar Dennis (besluit vraag 3), niet een stille nerf of buff.
5. **Performance** hoort niet in deze sim: 60 fps op de Galaxy S25 blijft een toestel-`--perfprobe` (P5 §3.8, PLAN R2).

Zolang stap 2 niet gedraaid is, blijven h-factoren, baas-HP en circuitduur **SCHATTING**.

## 5. Tijdelijke aannames (geen nieuwe keuzes)

- Hub is een veilige zone (fase-7-document §2.1).
- Colosseum-bord pas in fase 12; fase 7 reserveert hooguit een anker.
- Casual co-op, geen server-autoriteit op merchant-goud (PLAN R9).
- AI vult in de lobby tot 4, op klasse, niet op verhaal-ids (D1).
- Bestaande tijdelijke skillgetallen blijven tot de kalibratie in fase 10/12.

## 6. Keuzes voor Dennis (alle 4 beantwoord)

Niet opnieuw: P4/P5-keuzes, farm optie 1 + EXP optie 0, daglimiet (komt bij de drankjes-tab), tijdelijke skillgetallen.

### 1. Uitrusting van lobby-AI

PLAN §4 geeft AI de startset. P5 schaalt vijand-HP alsof er 4 vergelijkbare helden staan.

**BESLOTEN (Dennis, 2-12-2026 14:39): de vaste startset**, de letter van PLAN §4. Het advies (hoogste tier per AI-level) is niet gekozen.

Gevolgen:
- `MpPartyBuilder.build_seats` blijft zoals het is: lobby-AI krijgt startuitrusting, gefilterd op `gear_allowed`. Geen codewijziging nodig in fase 7.
- Een gast die mid-run wegvalt, houdt de **bestaande** held met zijn eigen gear (PLAN §6, FEIT); de startset geldt alleen voor AI die in de lobby wordt gevuld.
- Balans: op lv 30 is een Warrior-AI op T1 ≈ 31% minder ATK en 39% minder DEF dan T5 (§2.2). Dat gat vangt de sim (§4.3) met een aparte cel 1 mens + 3 AI op Hard; alleen SCHATTING-velden (h-factoren) mogen daarop worden bijgesteld, niet de gear-keuze zelf.

### 2. HP/MP/KO bij terugkeer naar Archive Gate en bij een nieuwe run

PLAN zwijgt.

- **(a)** Iedereen vol HP/MP, geen KO, `_mp_state` leeg, revive-teller 0 bij START_GAME.
- **(b)** HP/MP/KO blijven over runs heen staan (zwaar zonder drankjes).
- **(c)** HP vol en KO weg, MP behouden.

**BESLOTEN (Dennis, 2-12-2026 14:46): (a).** Bij terugkeer naar Archive Gate en bij START_GAME van een nieuwe run: iedereen vol HP/MP, geen KO, `_mp_state` leeg, revive-teller 0. `begin_run` zet de teller al op 0; fase 7 trekt HP/MP en `_mp_state` daarmee gelijk (RPG CODE, `MP_FASE7_ARCHIVE_GATE.md` §5.2, test 8).

### 3. Herstel op Normal/Hard tussen rustvloeren

FEIT: alleen Easy krijgt +50% bij elke vloer > 1. Normal/Hard hebben tot 9 vloeren met enkel Priest + 1 revive.

- **(a)** Huidige regel houden, eerst meten met het plan in §4.3 stap 4.
- **(b)** Zelfde +50% als Easy, op alle modi, alleen levenden; KO blijft liggen tot het rustpunt of een revive.
- **(c)** KO staat tussen vloeren op met 30% HP, zoals de Colosseum-pauze (zonder lading).

**BESLOTEN (Dennis, 2-12-2026 14:46): (a).** Geen extra herstel in v1; eerst meten met §4.3 stap 4. Zakt de winkans zonder Priest onder 60%, dan komt het terug bij Dennis (combat-advies dan: (b), de Easy-regel hergebruiken). Geen stille aanpassing.

### 4. Party-wipe in de dungeon

PLAN §6 noemt wipe niet; P5 doet het voor het Colosseum al zo.

- **(a)** Wipe → terug naar Archive Gate; ACKte vloeren blijven, de open vloer niet.
- **(b)** Wipe = run ongeldig, ook ACKte vloeren van deze run terugdraaien.
- **(c)** Wipe → zelfde vloer opnieuw, HP vol, zonder nieuwe beloning.

**BESLOTEN (Dennis, 2-12-2026 14:46): (a).** Wipe → terug naar Archive Gate; ACKte vloeren blijven (D9), de open vloer levert niets en zijn ledger vervalt (`MpRunLedger.discard`). Fase 7 bouwt dit (RPG CODE, `MP_FASE7_ARCHIVE_GATE.md` §5.3, test 7).

## 7. Conflicten en verouderde stukken in PLAN.md

| Punt | Wat PLAN / code zegt | Wat dit ontwerp doet |
|---|---|---|
| AI-gear (PLAN §4) | AI krijgt startuitrusting | Geen conflict meer: Dennis koos 2-12 14:39 de startset (vraag 1). |
| Hub-combat | PLAN §7 noemt geen gevecht in de hal | VOORSTEL: veilige zone; niet in PLAN vastgelegd. |
| State-reset in de hub | Ontbreekt | BESLOTEN 2-12 14:46 (vraag 2): volle reset in de hub en bij START_GAME. |
| Party-wipe | §6 behandelt disconnect/host-weg, niet wipe | BESLOTEN 2-12 14:46 (vraag 4): terug naar hub, ACKte vloeren blijven (D9). |
| Colosseum-bord | Alleen fase 12 (D10) | Fase 7 toont het niet; alleen een anker. Geen conflict, wel een haak. |
| `_mp_switch_scene_ok` | Accepteert nu alleen `online_hal.tscn` of de titel | Fase 7 moet Archive Gate toevoegen. Gat in code, niet in de tekst van §2.2. |
| `fill_heroes` | Verhaal-ids `dennis` / `lotte` / … | Botst met D1. VOORSTEL: in MP op klasse vullen. |
| P6-placeholder | “tot de art er is, `online_hal`-tegels” | Achterhaald: PR #608 is gemerged. |
| “Proposals still needed” P1–P8 | Staat nog in PLAN | P1–P5 en P8 zijn besloten (D15/D16). Alleen P7 (paper-doll, ART) en de later-tab/daglimiet zijn nog open. |
| Placeholder class data (§4 laatste bullet) | Tot P1–P3 | Achterhaald: data staat in `data/mp/`. T2–T5-items ontbreken nog. |
| P5 open punt Easy-schade ×1,2 buiten de DLS-vlag | `som_data.gd` | Blijft een bouwpunt voor fase 12, geen nieuw besluit. |

Geen van deze punten wijzigt een door Dennis gegeven cijfer of keuze. Alle vier vragen zijn beantwoord: 1 startset (14:39), 2–4 optie (a) (14:46).

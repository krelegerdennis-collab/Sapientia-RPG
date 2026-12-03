# MP-split fase 12 — co-op Colosseum, PR A "core" (regels + stub + protocol)

Plan: 3 PR's. **PR A (dit document)** = pure regels, stub-data, protocol-kind, suite. Geen scene, geen board, geen
UI, **geen runtime-effect**: niets in de game roept deze code aan. PR B = run (kamer, director, uitbetaling),
PR C = Archive Gate-bord + circuitkeuze (Dennis ja 2026-12-03 10:56/10:58; zie "PR C" onderaan). Solo (`scripts/arena/*`) blijft byte-identiek.

## Besluiten (Dennis 1-12-2026 22:18-22:21, farm-kaart 22:42 via RPG FORGE; beloningsregels: PHASE6.md §D16)
3 circuits x 10 golven, baas op 5 (Chain Hound) en 10 (The Redactor, recolor-placeholder) · poort `best_floor`
3 / 20 / 60 · kleine EXP per golf, geklemd op het modusplafond · herhaling 100% basis · co-opgoud +5% per extra
mens / zegel (+5% no-KO op golf 10), max +30%, alleen bij de eerste clear van die golf · pauze: levenden +30% HP,
KO op met 30% zonder revive-lading · doelregel per vijandtype (COMBAT) · vijand-HP x0,85 / 0,90 / 0,95 / 1,00 bij 1-4 mensen.

## Wat PR A toevoegt
| Bestand | Inhoud |
|---|---|
| `scripts/mp/mp_colo_rules.gd` | poort 3/20/60, `wave_eff`, `h_factor`/`hp_scaled`, `pause_apply`, `wave_seed` (SHA256), `spawn_order`, `next_batch`, zegel-bits, `seat_payout` (hergebruikt `MpRewardRules.colo_*`), `seat_is_paid`, `colo_seen`-overlay |
| `scripts/mp/mp_colo_data.gd` | laadt + valideert `data/mp/colosseum_circuits.json` (alleen vorm) |
| `data/mp/colosseum_circuits.json` | stub, `"status": "stub"`; COMBAT vult (zie `_todo_combat` in het bestand) |
| `scripts/mp/mp_session.gd` | `colo_seen` (host-overlay) |
| `scripts/net/net_protocol.gd`, `net_codec.gd` | `Kind.COLO_STATE = 17`, `colo_start_body` / `read_colo_start`, `encode_colo_state` / `read_colo_state`; `VERSION_ONLINE` blijft 2 |
| `scripts/game_state.gd` | één dispatch-rij `--mpcolosseumtest` |
| `scripts/tests/mp_colosseum_tests.gd` | runner-only suite (zie onder) |

Beloningen staan niet in de stub: `MpRewardRules.COLO_WAVES` blijft de enige bron (som EXP 170/242/300, goud eerste clear
679/851/1219, herhaling 521/653/937). Poortwaarden 3/20/60 zijn besloten constanten in `MpColoRules`.

## Regels in code
- Poort: `unlocked(mode, best_floor)`. Party-regel (Dennis 2026-12-03 10:56, eigen ja): het `best_floor`-record van de **host** beslist (best_floor gaat niet over de lijn); gasten eronder mogen meedoen. In PR C zijn alle drie circuits (Easy/Normal/Hard) platen op het bord: zichtbaar, en dicht (lock-frame) tot het host-record de poort haalt (Dennis 2026-12-03 10:56).
- Pauze (`pause_apply(units, …)`): levenden +30% van max HP (alleen HP), KO (hp <= 0 of `down`) staat op met 30%, `revives` ongemoeid. Mens en AI gelijk. Sinds PR B: **één representatie per aanroep** (helden óf CoopRevive-rijen); dezelfde Dictionary twee keer telt één keer.
- HP: `max(1, ceil(basis x factor))`, alleen troep en baas; ATK en aantallen schalen niet.
- Eerste clear: bonus alleen als golf k > effectieve `colo_best`; effectief = max(roster-`cb`, `MpSession.colo_seen`). De host zet `colo_seen` bij het **bouwen** van de bundel (PR B), zodat een tweede circuit in dezelfde kamer geen tweede bonus geeft en een verloren ACK nooit dubbel betaalt.
- Zegels: bit 0 No Down, bit 1 Control, bit 2 Tank. **TODO COMBAT:** Control en Tank hebben events uit de gevechtscode nodig.
- Doelregels per archetype (`target` in de stub) worden alleen **gelezen**; COMBAT interpreteert ze.

## Protocol
- `Kind.COLO_STATE = 17` (host -> gasten, alleen HUD-state `{w, ph, left, paid, seals, boss}`), `decode_v2`/`encode_v2` accepteren nu kinds t/m 17. Niets verstuurt het in PR A.
- `START_GAME`-body mag `"colo": 1` dragen (floor blijft 1). Zonder geldig veld is het een gewone dungeon-run.
- **Oude builds en kind 17:** een build zonder dit kind weigert het pakket in `decode_v2` (`ok=false`) en `LanLobby._on_client_v2` zet dan `REFUSE BAD_PACKET`. Het kind is dus **niet** veilig te negeren. Daarom: PR A stuurt niets; PR B moet een capability afspreken en `COLO_STATE` / `colo` alleen naar peers sturen die dat hebben aangekondigd, en geen circuit starten als een mens in de kamer het niet kent. Dat vereist een extra optioneel HELLO-veld en een flag op de lobby-rij (additief, geen versie-bump).

## Suite
`--mpcolosseumtest` (`scripts/tests/mp_colosseum_tests.gd`), alleen in `scripts/game_state.gd`, geen CI-matrix.
```bash
.github/scripts/run_suite.sh mpcolosseumtest
.github/scripts/run_suite.sh mpsolobaselinetest
```

## Open voor PR B / PR C
Zie de PR-beschrijving: capability-handshake, `OnlineDlsRun.kind`, kamer-bouwer, director, uitbetaling per golf (`colo_seen` zetten), guest-leave = alleen die gast,
`_mp_credit_kill`-guard, `room_exit`-guard. PR C (bord, circuitpaneel, `mpp7gatetest`-check): besloten, zie onderaan.

---

# PR B "run" (branch `mp-split/p5-colo-run`)

Review-eisen (Forge 2026-12-03): (1) `COLO_STATE` en `START_GAME.colo` pas na de capability-handshake; (2) elk binnenkomend
`COLO_STATE` gaat door `read_colo_state` voordat een HUD-veld vertrouwd wordt; (3) `pause_apply` krijgt één representatie;
(4) `paid` blijft host-autoritatief. Alle vier hebben checks in `--mpcoloruntest`.

## Capability-handshake (VERSION_ONLINE blijft 2)
- HELLO van deze build draagt `"caps": ["colo"]` (`Codec.hello_body`). `normalize_profile` houdt alleen bekende caps (`sanitize_caps`); een oude HELLO zonder het veld blijft geldig en heeft geen capability.
- Lobby-rij-vlag: `slots[i]["caps"]` (host uit HELLO, host-eigen rij = `LOCAL_CAPS`); de ROSTER draagt `caps` mee, oude gasten negeren het veld.
- `LanLobby.colo_capable()`: online (v2) en **elke** menselijke gast heeft `colo`. `host_start_colo(body)` en `host_start_game(body met "colo")` versturen niets zonder; `send_colo_state(body)` valideert de body en stuurt alleen per peer **met** de capability (nooit broadcast). Teller `colo_blocked`.
- Gast: `Kind.COLO_STATE` → `_on_colo_state` → `Codec.read_colo_state`; ongeldig = `colo_rejected += 1`, genegeerd (geen REFUSE, verbinding blijft). Alleen een gelezen state komt in `colo_state` / signaal `colo_state_received`. De host verwerkt geen COLO_STATE van een gast.

## Run
| Bestand | Inhoud |
|---|---|
| `scripts/online/online_dls_run.gd` | `kind` (`dls`/`colo`), `start_colo(mode, seed)`, `is_colo()`; `floors_total()` = 1 in colo; `start()`/`stop()` zetten `dls` (DLS ongewijzigd) |
| `scripts/online/online_colo_floor.gd` | `OnlineColoFloor`: één open zaal 24x15 via `Dungeon100Generator._render` (bestaande tegels, geen art), geen uitgangen/kisten/rustpunt; `online_dls=true` zodat `SomArena.enemy_stats` de bestaande `OnlineDlsFloor.action_stats` gebruikt (eff per golf in het `floor`-veld); `pick_tiles` (geseed, >= `min_tiles_from_hero` van held en ingang) |
| `scripts/online/mp_colo_director.gd` | `MpColoDirector`: host-lus golf → batches (`next_batch`, cap per golf en <= 8) → clear → uitbetaling → pauze (6 s) → … → done; zegels (No Down; Control/Tank via `note_seal`, COMBAT-haak); `state_body()`; `pay_wave()` (bundel per menselijke stoel via `take_mp(…, 0, colo_wave=k)`, `colo_seen` bij het bouwen, EXP live met plafond, AI niets) |
| `scripts/online/online_dls_room.gd` | colo-tak: bouwt de zaal i.p.v. een verdieping, geen rustpunt/easy-entry |
| `scripts/online/online_run_scene.gd` | host drijft de director (`_colo_tick`), spawnt, betaalt (eigen stoel lokaal, gasten REWARD_BUNDLE + ACK), pauze op **de CoopRevive-rijen** + HP-spiegel naar held/AI-stoel, stuurt `COLO_STATE` (met spawn-staart `sp`) bij wijziging + 1 s hartslag; gast spawnt/ruimt op uit gelezen states; HUD-banner `ColoBanner`; klaar na golf 10 = `RUN_DONE`; wipe = bestaand pad |
| `scripts/coop/online_hal.gd` | `_launch_run`: `START_GAME.colo` → `Run.start_colo`; `press_start_colo(mode)` + `colo_unlocked(mode)` = API voor PR C (geen knop/bord) |
| `scripts/som/som_arena.gd` | guard (zie onder) |

- Spawn-staart `sp` = `{alive: [spawn-index…], t: [[x,y]…]}`: zelfstandig (een gast die laat laadt of een pakket mist spawnt wat ontbreekt en ruimt op wat weg is). Strikt gelezen; ongeldig maakt het hele pakket ongeldig.
- Mensental live (review #635): `MpColoDirector.humans` volgt `count_humans(lobby.slots)` na `roster_changed` / `member_left` en vlak voor `pay_wave` (bonus% = mensen aan het einde van de golf). `spawn_humans` wordt bij `begin_wave` vastgezet: een gast die midden in een golf wegvalt verandert de HP-schaling pas vanaf de volgende golf (de gast zet zijn telling ook per golf vast).
- Gast-leave in een circuit = **alleen die gast** (`LEAVE`; host geeft de stoel via `simulate_peer_drop` aan AI). De run loopt door, ook als de host alleen overblijft (anders dan de DLS). Host-leave = run voorbij voor iedereen (bestaand).
- Golven, aantallen, caps, reinforcement, pauze, `h_factor`, `hp_mult`, doelregels en schade komen uit de stub (COMBAT). `dmg` wordt alleen **gelezen** (`MpColoDirector.dmg_mult`), nog niet toegepast. Baas-placeholders spawnen als gewone vijand (`boss=false`) met `hp_mult`, tot COMBAT baas-scripts levert.

## Guards (minimaal)
- `SomArena._mp_credit_kill`: in colo `return out` (geen kill-EXP/-goud in het ledger; de host betaalt per golf). DLS ongewijzigd.
- `OnlineRunScene.room_exit`: in colo `return` (geen verdiepingen of uitgang-beloning).
- Gast-opruimen (`_colo_guest_drop`): `SomArena._defeat_enemy` alleen met MP-stoelen en zonder sim-host (geen beloning), anders stil weghalen.

## Later (PR C)
- Colo-logica uit `online_run_scene.gd` naar een eigen node/script halen (review #635, optioneel punt 3).

## Wacht op COMBAT / Dennis
- COMBAT: Control/Tank-events → `MpColoDirector.note_seal`; baas-HP/fasen/aanvallen (stub `hp: null`); schade-factoren toepassen; doelregels interpreteren; `h_factor`-kalibratie; stub `status` → `ready`.
- Dennis: PR C is besloten (2026-12-03 10:56 RULE_HOST definitief + dichte platen zichtbaar; 10:58 kaart t1313s8220: de `mpp7gatetest`-check mag om). Zie "PR C" onderaan.

## Suite
```bash
.github/scripts/run_suite.sh mpcoloruntest      # start zelf de Node-relay (capability-pad)
.github/scripts/run_suite.sh mpcolosseumtest
```

---

# PR C "bord" (branch `mp-split/12c-colo-board`)

## Besluiten (Dennis, Europe/Amsterdam)
- **2026-12-03 10:56:** RULE_HOST is definitief: het `best_floor`-record van de **host** opent het Colosseum voor de hele party. Dichte circuits zijn **zichtbaar als dichte plaat** (lock-frame, uitgeschakeld), niet verborgen, net als Normal/Hard bij de dungeon.
- **2026-12-03 10:58 (kaart t1313s8220):** in `--mpp7gatetest` mag alleen de check "Colosseum-bord staat niet in de v1-hub" om: die verwacht nu het bord, dicht zonder host-record. Niets anders in dat bestand.

## Wat PR C toevoegt
| Bestand | Inhoud |
|---|---|
| `scripts/mp/archive_gate.gd` | Bord `Objects/colosseum_board` op de gereserveerde plek (layout `reserved.colosseum_board` [320,16,352,48], onder-midden (336,48)), bestaande art `assets/sprites/mp_hub/colosseum_board.png` (2 frames 32x32, 400 ms) + `icon_lock_16.png` erboven als alles dicht is. Interactiepunt (340,64), bereik `BOARD_REACH`. Circuitpaneel `HalHud/HudRoot/ColoPanel` met `ColoEasy/ColoNormal/ColoHard` (bestaande `mode_plate_*`-art, frames normaal/ingedrukt/lock). Host klikt een open plaat → `press_start_colo(mode)` (PR B-pad: `START_GAME.colo`, capability-handshake, host-autoritatief). Gast: platen nooit klikbaar. |
| `scripts/coop/online_hal.gd` | `colo_plate_open(mode)`: host = `colo_unlocked(mode)` (bestaand, `_host_uid()`) **en** `lobby.colo_capable()`; gast = `lobby.host_colo_open()`; buiten MP / zonder lobby = dicht. `_publish_modes_open` publiceert ook `colo_open`. Geen tweede unlock-logica. |
| `scripts/net/net_protocol.gd`, `net_codec.gd`, `lan_lobby.gd` | Optioneel roster-veld `colo_open` (zelfde patroon als `modes_open`, #636): alleen op de host-rij (wire `local`), `read_roster_v2` haalt het van andere rijen af, `sanitize_colo_open` (easy/normal/hard), `set_host_colo_open` (ROSTER alleen bij wijziging), `host_colo_open`. VERSION_ONLINE blijft 2. |
| `scripts/tests/mp_p7_gate_tests.gd` | alleen de ene check (zie besluit 10:58). |
| `scripts/tests/mp_colo_board_tests.gd` + `scripts/game_state.gd` | nieuwe runner-only suite `--mpcoloboardtest` (één dispatch-rij + commentaarregel). |

## Gedrag
- **Host zonder record:** bord zichtbaar met lock-icoon; alle drie platen zichtbaar met lock-frame, uitgeschakeld; melding "The Colosseum is locked.".
- **Host met record:** per circuit open zodra `best_floor[mode] >= 3/20/60`; open plaat = normale frame en klikbaar; lock-icoon op het bord weg zodra er één open is.
- **Gast:** rekent niet zelf; zijn eigen record (en een lokaal record van de host-uid) telt niet. Hij ziet `colo_open` van de host-rij. Oude host zonder het veld: alles dicht.
- **Oude clients zonder `colo`-caps:** zit er zo'n mens in de party, dan is `colo_capable()` false: alle platen dicht op host en gasten (`colo_open` leeg), en `host_start_colo` weigert toch al. Een oude gast negeert het veld en het bord bestaat in zijn build niet; geen crash.
- **Niet iedereen klaar:** host-klik op een open plaat start niets; melding "Everyone must be ready first.".
- **Solo:** ongewijzigd (`scripts/arena/*` niet aangeraakt; buiten MP is elk circuit dicht en wordt niets gepubliceerd).

## Art
Geen nieuwe art nodig: bord, lock-icoon, platen en venster bestaan al (#624). Optioneel voor RPG ART: eigen Colosseum-platen (64x48 per frame, 4 frames naast elkaar = 256x48: normaal/ingedrukt/lock/gekozen, zoals `mode_plate_*.png`) als de dungeon-platen niet passend zijn.

## Open
- Layout-json (`archive_gate_A_layout.json`) is niet aangepast: het bord staat op de `reserved`-plek in code. Als ART het bord als prop in de layout zet, moet `_place_props` het niet dubbel plaatsen (de skip op `colosseum*` blijft daarvoor staan).
- Colo-logica uit `online_run_scene.gd` naar een eigen node (review #635, optioneel) is niet in PR C gedaan.
- COMBAT-punten van PR B blijven open (zegels Control/Tank, baas-HP, schade, doelregels, stub-status).

## Suite
```bash
.github/scripts/run_suite.sh mpcoloboardtest   # start zelf de Node-relay
.github/scripts/run_suite.sh mpp7gatetest
```

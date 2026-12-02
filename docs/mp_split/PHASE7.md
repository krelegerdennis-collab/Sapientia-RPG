# MP fase 7 — Archive Gate-hub

Status: **DRAFT**, 2-12-2026 (Europe/Amsterdam). Eén PR op `feature/mp-split`. **Niet mergen** tot RPG FORGE groen geeft.
Eigenaar: RPG CODE, opdracht RPG FORGE. Dennis zei JA op 14:46 (Europe/Amsterdam), zoals doorgegeven door RPG FORGE.
Branch: `mp-split/p7-archive-gate`. Bouwt voort op #622 (`4d2faddb`).

## Wat erin zit

- `scenes/mp/archive_gate.tscn` + `scripts/mp/archive_gate.gd` (`ArchiveGate` extends `OnlineHal`) op het pad van `GameState.ARCHIVE_GATE_SCENE`. Zelfde lobby, ready, Start, emotes, resume.
- Kamer uit `data/mp/archive_gate_A_layout.json` (P6-layout): tegels, props, NPCs, colliders, spawns `[176,144] / [208,144] / [176,176] / [208,176]`. Camera-centrum `(192, 112)`.
- Dungeon-gate-interact `(192, 88)` r=40 opent het moduspaneel. Easy ontgrendeld; Normal/Hard vergrendeld (fase 10). Platen: ART 256×48 = 4 frames 64×48 (normaal/ingedrukt/vergrendeld/gekozen), geen tekst in de art; label in de put x6..57 y32..44 via code. Paneel: bestaand `assets/ui/window.png` (marge 5).
- Koopman en archivaris zichtbaar; interactie geeft een Engelse “nog niet open”-melding. Geen winkel-UI (fase 11).
- Geen Colosseum-bord in de v1-hub (fase 12). De board-art (`colosseum_board` + hd2d `_n`/`_e`) staat wel in de boom en in `tools/handwerk.txt`.
- Geen gevecht in de hub (geen SomArena, geen vijanden).
- Productie-routing: `mp_hub_scene()` / `mp_resolve_destination("archive_gate")` / run→hub wijzen naar Archive Gate. `OnlineHal._ready` wijst `online_hal.tscn` als hoofdscène om naar de gate, behalve in bestaande `--…test`-suites (die blijven de hal laden, ongewijzigd). Hub-resume (`_resume_lobby`) blijft werken op Archive Gate.
- Q1 (Dennis 14:39): AI-stoelen houden de vaste startset uit `build_seats` (geen wijziging). COMBAT #619 `MP_FASE7_ARCHIVE_GATE.md` §4.3 / §9 rij 1.
- Q2 (Dennis 14:46): `MpHubReset` volgt §5.2: bij hub-inloop en bij START_GAME HP/MP vol, KO/iframes/status/zones weg, `_mp_state` leeg, CoopRevive-teller 0. Suite-test 8 dekt de tweede START_GAME. Persistent (level, EXP, goud, tas, uitrusting, `best_floor`, …) blijft. §9 rij 2.
- Q3 (Dennis 14:46): geen extra herstel tussen rustvloeren in v1 (§9 rij 3); niets toegevoegd.
- Q4 (Dennis 14:46): party-wipe → terug naar Archive Gate (`OnlineRunScene._on_coop_run_result("wipe")` → `_end_run`). ACKte vloeren blijven (D9). Het ledger van de open vloer vervalt via `MpRunLedger.discard`. §5.3, test 7, §9 rij 4.

## Art

Overgenomen uit `/workspace/mp_split/art/p7_hub_ahead/uitvoer/assets/` (repo-paden klopten). Paden toegevoegd onderaan `tools/handwerk.txt` (alleen append). Art is niet bewerkt.

## Tests

Nieuwe runner-only suite `--mpp7gatetest` (`scripts/tests/mp_p7_gate_tests.gd`), één dispatch-rij in `game_state.gd`, geen `tests.yml`. Een CI-rij voor de nieuwe suites wacht op Dennis' ja.

De 8 missing-scene/fallback-checks in `--mpp7preptest` zijn bijgewerkt na Dennis' eigen ja 2026-12-02 15:30 (scene bestaat, geen fallback). Verdere checks in die suite zijn ongewijzigd.

## TEMPORARY uit #622, nu opgelost

De fallback `archive_gate` → `online_hal` (`reason=missing_archive_gate`) is weg: de scene bestaat. `mp_hub_scene()` geeft Archive Gate. De hall-redirect en hub-resume zijn gebouwd vóór/samen met het landen van de scene.

## Open punten

Zie het PR-lijstje (o.a. Colosseum-interact vs archivaris-radius, T2–T5-iconen vóór itemdata).

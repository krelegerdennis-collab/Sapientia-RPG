# MP-split fase 12 — co-op Colosseum, PR A "core" (regels + stub + protocol)

Plan: 3 PR's. **PR A (dit document)** = pure regels, stub-data, protocol-kind, suite. Geen scene, geen board, geen
UI, **geen runtime-effect**: niets in de game roept deze code aan. PR B = run (kamer, director, uitbetaling),
PR C = Archive Gate-bord + circuitkeuze (wacht op Dennis). Solo (`scripts/arena/*`) blijft byte-identiek.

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
- Poort: `unlocked(mode, best_floor)`. TEMPORARY ASSUMPTION: het `best_floor`-record van de **host** beslist (best_floor gaat niet over de lijn); Normal/Hard blijven vergrendelde platen in PR C.
- Pauze (`pause_apply`): levenden +30% van max HP (alleen HP), KO (hp <= 0 of `down`) staat op met 30%, `revives` ongemoeid. Mens en AI gelijk.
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
`_mp_credit_kill`-guard, `room_exit`-guard. PR C (bord, circuitpaneel, `mpp7gatetest`-check) wacht op Dennis.

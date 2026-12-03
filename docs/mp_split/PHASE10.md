# MP-split fase 10 — dungeon-modi (Normal/Hard per personage, Hard-start)

Branch `mp-split/p10-dungeon-modes` (basis `feature/mp-split` @ 05a1b767). Besluiten: D13 (Normal na Easy verdieping 10,
Hard na Normal verdieping 10, per personage) en P8/D15 (Hard start op de rustvloer die bij je level past). Geen
balanswaarden: de beloningsladder en modusplafonds staan al in `MpRewardRules` (fase 6). Solo byte-identiek.

## Wat het doet
| Bestand | Inhoud |
|---|---|
| `scripts/mp/mp_mode_rules.gd` (nieuw) | `unlocked` / `unlocked_for_record` (D13), `party_unlocked` (party-regel), `min_human_level`, `start_floor` (P8 §3), hook `between_floor_heal_pct` (= 0) |
| `scripts/coop/online_hal.gd` | `mode_locked(mode)`: alleen in MP leest hij de voortgang; daarbuiten blijft `LOCKED_MODES` gelden. `try_select_mode`, de modusknoppen, `press_start` (unlock + capability + startverdieping) en `_launch_run` (`_start_mode_ok`) gebruiken hem. `start_refused` = reden van de laatste weigering |
| `scripts/mp/archive_gate.gd` | platen Normal/Hard via `mode_locked` (geen nieuwe art; lock-frame bestond al) |
| `scripts/net/net_protocol.gd`, `net_codec.gd` | apart optioneel HELLO/ROSTER-veld `modes_v: 1` (`sanitize_modes_v`, `has_modes`); `caps` blijft exact `["colo"]`; VERSION_ONLINE blijft 2 |
| `scripts/net/lan_lobby.gd` | rij-vlag `modes_v` (host uit HELLO, gast uit de roster, host-eigen rij = deze build); `modes_capable()` |
| `scripts/game_state.gd` | één dispatch-rij `--mpdungeonmodetest` |
| `scripts/tests/mp_dungeon_mode_tests.gd` (nieuw) | runner-only suite, start zelf de Node-relay |

## Regels
- **Unlock:** Easy altijd; Normal als `best_floor.easy >= 10`; Hard als `best_floor.normal >= 10` (`MpProgress`, per uid).
- **Party (Dennis 2026-12-03 10:56, eigen ja):** het record van de **host** ontgrendelt Normal, Hard én de Colosseum
  voor de hele party (`MpModeRules.PARTY_RULE = RULE_HOST`). Definitief. `RULE_ALL` (elke mens moet het hebben) blijft
  als ongebruikte optie staan; die eist per menselijke gast `stat.bf`, en die sleutel gaat nog niet over de lijn.
- **Platen (Dennis 2026-12-03 10:56, eigen ja):** in co-op zijn Normal en Hard eerst **zichtbaar als vergrendelde
  platen** tot ze openen (niet verborgen). Zelfde op de Archive Gate-platen en de modusknoppen in de hal, bij host en gast.
- **Hard-start:** hoogste rustvloer r (< 100) met `L*(eff r) <= laagste level van de menselijke stoelen` (stat.lv uit de roster).
  Allemaal lv 20 → vloer 60. Easy/Normal starten op 1. START_GAME draagt `floor`; de gast leest dat al.
- **Oude builds:** een build zonder fase 10 zet Normal/Hard in `_launch_run` terug naar Easy (desync). De host start Normal/Hard
  daarom alleen als elke menselijke gast `modes_v >= 1` aankondigt; anders weigert Start met een melding en gaat er niets over de lijn.

## Keuze: apart veld `modes_v` i.p.v. `caps` (Forge 2026-12-03, optie B)
- `modes` in `caps` zou de bestaande check in `--mpcoloruntest` breken (`scripts/tests/mp_colo_run_tests.gd` r. 97:
  "HELLO van deze build draagt caps [colo]", eist `caps == ["colo"]`). Bestaande tests blijven onaangeraakt, dus een apart
  optioneel veld `modes_v: 1` in HELLO en op de lobby/roster-rij. Oude builds negeren het (zoals `caps` en `stat`).
- **Later samenvoegen in `caps` kan**, maar vraagt een aanpassing van die check in r. 97 (bv. `has("colo")`) en daarvoor
  Dennis' ja. Tot dan: `caps` = Colosseum-capability, `modes_v` = fase-10-modi.
- **Gast:** volgt de host (in MP wordt een START_GAME met Normal/Hard niet meer naar Easy teruggezet). Buiten MP: zoals v1.
- **Scherm = besluit (review #636):** de host rekent met het record van de **host-uid** (de host-rij in `lobby.slots`, wire
  `local`), niet met "de lokale stoel". De host zet zijn uitkomst als optioneel roster-veld `modes_open` (bv. `["normal","hard"]`,
  Easy nooit) op zijn eigen rij (`LanLobby.set_host_modes_open`, alleen bij een wijziging een ROSTER). Een gast rekent niet zelf
  en leest ook niet zijn eigen save of een lokaal record van de host-uid: zijn platen volgen `modes_open` van de host-rij.
  Oude host zonder het veld = alleen Easy (die start ook niets anders). Additief, VERSION_ONLINE blijft 2, oude clients negeren het.
  Vertrouwen: het veld is alleen weergave op de gast; het besluit blijft `press_start` op de host.
- **Invariant host-stoel (review #636 ronde 2):** de host heeft altijd de wire-`local` stoel; elke andere menselijke stoel is
  wire `remote`, AI is `ai`. `LanLobby.host_party_row()` (alias `host_row()`) zoekt die stoel; op een gast is dat de stoel
  van de host, niet de eigen rij. `read_roster_v2` laat `modes_open` alleen op die rij staan. `colo_unlocked` en de
  dungeon-modi lezen nu allebei `_host_uid()` (op de host is dat dezelfde rij als `local_slot`, dus geen gedragswijziging).
- **Oude host, nieuwe gast:** de host stuurt geen `modes_open`, dus de platen van Normal/Hard blijven op de gast dicht; de gast
  volgt wel de START_GAME van de host (zo'n host start alleen Easy, dus in de praktijk alleen Easy).
- **Betekenis van `modes_v`:** een feature-niveau. `has_modes` telt `>= MODES_V` (bewust geen `==`): een latere v2 moet een
  achterwaarts-compatibele superset van v1 zijn, zodat een v2-gast startbaar blijft voor een v1-host. Iets brekends krijgt een
  nieuw veld, geen hoger getal.
- **Vertrouwen `stat.lv`:** de Hard-startvloer volgt het laagste `stat.lv` uit de roster. Dat komt uit de HELLO van de gast
  (host klemt op 1..30), dus een gast kan de startvloer beïnvloeden; zelfde vertrouwensmodel als de andere roster-stats (PLAN R9).
- **Tussen-vloer-herstel op Normal/Hard:** alleen een hook (`between_floor_heal_pct` = 0), COMBAT vraag 3; niemand roept hem aan.

## Wacht op COMBAT
- Tussen-vloer-herstel op Normal/Hard (hook). Balans van Normal/Hard op MP-levels (P8 §5, sim).

## Suite
```bash
.github/scripts/run_suite.sh mpdungeonmodetest
```
De suite schrijft een eigen `user://mp/progress.json` en zet het oude bestand daarna terug.

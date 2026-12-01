# MP-split fase 1 — PlayerState + facade

## Doel

Solo-voortgang (`party`, `party_bench`, `leader_id`, `player_name`, `inventory`, `gold`, `arena_tokens`) staat in `PlayerState` (`scripts/mp/player_state.gd`). `GameState` houdt `solo_player` en dezelfde publieke veldnamen als facade (get/set → `solo_player`), zodat bestaande callers ongewijzigd blijven.

Geen gedragswijziging: `state_data` / `apply_state` en save-bytes blijven gelijk aan fase 0.

## Suite

- Script: `scripts/tests/player_state_facade_tests.gd`
- Vlag: `--playerstatefacadetest` (alleen in `scripts/game_state.gd`, geen CI-matrix)
- Controleert: referentie-identiteit facade ↔ `solo_player`, wederzijdse in-place mutaties, `new_game`-reset, save/state SHA tegen bestaande golden in `scripts/tests/golden/mp_solo_baseline/`.

## Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh playerstatefacadetest
.github/scripts/run_suite.sh mpsolobaselinetest   # moet ongewijzigd groen blijven
```

## Regel voor vervolg-PR’s

Facade mag caller-zichtbaar gedrag niet veranderen; `--mpsolobaselinetest` en `--playerstatefacadetest` moeten groen blijven zonder golden te wijzigen.
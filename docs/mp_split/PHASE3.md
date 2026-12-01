# MP-split fase 3 — MpSession + enter/exit_mp switch

## Doel

- `MpSession` (`scripts/mp/mp_session.gd`): eigen `PlayerState` + neutrale `WorldState` (`story_step = KLAAR`).
- `GameState`: `active` / `world` wijzen naar solo of MP; `enter_mp`, `exit_mp`, `in_mp`.
- Switch alleen op scènegrenzen titel ↔ online hal (R1).
- Verhaal-saves geblokkeerd tijdens MP (`save_*`, `autosave*`, `som_save_*`, `coop_guest_*`); Android-pauze ook.
- Story/quest stil in MP; `push_warning` bij story-WorldState-writes (R11).
- Hooks: co-op-only titelslot → `enter_mp`; `online_hal`/`go_to_title`/`_exit_to_title` → `exit_mp`. LAN-gast-snapshot ongewijzigd.

## Suite

- Script: `scripts/tests/mp_switch_tests.gd`
- Vlag: `--mpswitchtest` (alleen in `scripts/game_state.gd`, geen CI-matrix)

## Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh mpswitchtest
.github/scripts/run_suite.sh mpsolobaselinetest
.github/scripts/run_suite.sh playerstatefacadetest
.github/scripts/run_suite.sh worldstatefacadetest
```

## Regel voor vervolg-PR's

`--mpswitchtest` en fase-0/1/2 golden suites moeten groen blijven; `enter_mp`/`exit_mp` alleen op titel of online hal aanroepen.
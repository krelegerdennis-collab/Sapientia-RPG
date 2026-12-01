# MP-split fase 4 — MpStore + co-op user dir

## Doel

- `MpStore` (`scripts/mp/mp_store.gd`): MP-personages in `user://mp/characters.json`, atomaire writes, pad-guard (nooit verhaal-slots).
- Geen migratie van `online_profile.json` (besluit D3).
- Co-op-export (`coop_only`): eigen `user://` via `use_custom_user_dir` in `project.godot`; solo blijft ongewijzigd.
- Titelslots lezen/schrijven via `MpStore`.
- Fase-3 follow-ups: `load_game`/`apply_state` geblokkeerd in MP; schone `enter_mp`-vervanging; verhaal-pad-guard in `_write_save_atomic`.

## Suite

- Script: `scripts/tests/mp_store_tests.gd`
- Vlag: `--mpstoretest` (alleen in `scripts/game_state.gd`, geen CI-matrix)

## Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh mpstoretest
.github/scripts/run_suite.sh mpswitchtest
.github/scripts/run_suite.sh mpsolobaselinetest
```

## Regel voor vervolg-PR's

`--mpsolobaselinetest` en eerdere MP-split suites groen houden; MP-slots alleen via `MpStore`, nooit naar solo-save-paden schrijven.
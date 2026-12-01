# MP-split fase 2 — WorldState + facade

## Doel

Solo-wereldvoortgang (verhaal, kaart/positie/checkpoint, bezochte kaarten, bestiarium, Codex, D100, Koopman, Archief 2, quests, scenes/muziek) staat in `WorldState` (`scripts/mp/world_state.gd`). `GameState` houdt `solo_world` en dezelfde publieke veldnamen als facade (get/set → `solo_world`), zodat bestaande callers ongewijzigd blijven.

`party` / `inventory` / `gold` / naam blijven in `PlayerState` (fase 1). Runtime (gevecht, mapwissel, coop, preload, pending battle) blijft op `GameState`.

Geen gedragswijziging: `state_data` / `apply_state` en save-bytes blijven gelijk aan fase 0.

## Verplaatste velden

| Groep | Velden |
|-------|--------|
| Verhaal | `story_step`, `story_flags`, `time_of_day`, `quest_progress`, `scenes_seen`, `heard_music` |
| Kaart | `current_map`, `bezochte_kaarten`, `huis_herkomst`, `has_return_point`, `return_map`, `return_tile`, `return_facing`, `checkpoint`, `echo_grot_voltooid` |
| Bestiarium / puzzel / kernen | `bestiary`, `puzzle_latched`, `kernfragmenten`, `pending_kern_absorb` |
| Codex / uniek | `codex_pages`, `codex_active`, `codex_next_id`, `unique_done` |
| D100 | `dungeon100_floor`, `dungeon100_seed`, `dungeon100_checkpoint`, `dungeon100_best`, `dungeon100_warpers`, `dungeon100_permanent`, `dungeon100_delivered`, `dungeon100_snapshot` |
| Koopman | `koopman_bezoeken`, `koopman_laatste`, `koopman_token`, `koopman_gekocht` |
| Archief 2 | `archief2`, `archief2_temp_ally`, `archief2_party_filter`, `pending_story_loss`, `archief2_lotte_join`, `archief2_last_open`, `archief2_last_leech` |

## Suite

- Script: `scripts/tests/world_state_facade_tests.gd`
- Vlag: `--worldstatefacadetest` (alleen in `scripts/game_state.gd`, geen CI-matrix)
- Controleert: referentie-identiteit facade ↔ `solo_world`, wederzijdse in-place mutaties, `new_game`-reset, save/state SHA tegen bestaande golden in `scripts/tests/golden/mp_solo_baseline/`.

## Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh worldstatefacadetest
.github/scripts/run_suite.sh mpsolobaselinetest
.github/scripts/run_suite.sh playerstatefacadetest
```

## Regel voor vervolg-PR’s

Facade mag caller-zichtbaar gedrag niet veranderen; `--mpsolobaselinetest`, `--playerstatefacadetest` en `--worldstatefacadetest` moeten groen blijven zonder golden te wijzigen.
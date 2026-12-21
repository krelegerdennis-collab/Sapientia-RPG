# MP-split fase 14a — opruiming (kern)

Basis: `origin/feature/mp-split` @ 6015927f (#687). Alleen PR 14a; PR 14b (dode fallbacks, `allow_legacy_read`, wrappers weg) volgt later en raakt beschermde tests.

## Wat verandert
| Bestand | Wijziging |
|---|---|
| `scripts/game_state.gd` | C1: solo-snapshot/restore achter `_mp_hold_lan_guest_solo` / `_mp_release_lan_guest_solo`. `enter_mp` houdt solo vast **vóór** de facade-switch als `coop_role == "guest"` (LAN én online-hal); `exit_mp` zet terug alleen als de snapshot vastligt. Oude namen `_coop_snapshot_guest_solo` / `_coop_restore_guest_solo` blijven dunne wrappers. Dispatch `--mpsplitregressiontest`. |
| `scripts/mp/mp_store.gd` | C7 deels: MP-constanten en look-helpers (`LOOK_*`, `CLASS_INFO`, `decode_look`, …) doorlinken vanaf legacy `OnlineProfile`. Schema-validatie blijft intern via `OnlineProfile`. |
| `scripts/ui/mp_character_create.gd`, `scripts/online/portrait_baker.gd`, `scripts/ui/coop_lobby_screen.gd` | MP-constanten via `MpStore`. LAN-lobby (`lan_lobby.gd`) en `online_profile.gd` blijven. |
| C8-commentaar | `release_flags.gd`, `mp_progress.gd`, `avatar_blob.gd`, `online_reward.gd`, `reward_ack.gd`, `coop_lobby_screen.gd`, `cosmetics.gd` |
| `scripts/tests/mp_split_regression_tests.gd` | nieuwe runner-only suite |

## Wat niet in 14a zit
- C2/C3/C4: hal-fallback en online_hal-redirect blijven (beschermde `mpp7gatetest` / `mpp7preptest`).
- C6: `MpStore.allow_legacy_read` blijft (runner `cooponlymenutest`).
- `online_hal.tscn` blijft alias/hub-fallback.
- Geen wijziging aan `.github/workflows/tests.yml`, bestaande tests, Colosseum/`som_arena.gd`.
- `VERSION_ONLINE` en `SNAPSHOT_CODEC_VERSION` blijven 2.

## Suite
- Script: `scripts/tests/mp_split_regression_tests.gd`
- Vlag: `--mpsplitregressiontest` (alleen in `scripts/game_state.gd`, geen CI-matrix)
- Pad: story-save → `enter_mp` → run-ledger → `MpProgress.apply` → `exit_mp` → titel → Continue/`load_game` → story-bytes identiek.
- Extra: `enter_mp`/`exit_mp` met `coop_role == "guest"` en zonder eerdere snapshot; solo-goud (2468) en party blijven intact.

## Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh mpsplitregressiontest
.github/scripts/run_suite.sh mpsolobaselinetest
.github/scripts/run_suite.sh mpswitchtest
.github/scripts/run_suite.sh mpstoretest
.github/scripts/run_suite.sh coope2etest
.github/scripts/run_suite.sh coopguestsavetest
.github/scripts/run_suite.sh mpp7gatetest
```

## Regel voor vervolg-PR's

`--mpsolobaselinetest` ongewijzigd groen houden. Solo-saves blijven byte-identiek. 14b pas na Dennis' ja per beschermd bestand.

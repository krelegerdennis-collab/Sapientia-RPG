# MP-split fase 14 — opruiming

## 14a — kern (geland)

Basis: `origin/feature/mp-split` @ 6015927f (#687). Alleen PR 14a; PR 14b volgt later.

### Wat verandert
| Bestand | Wijziging |
|---|---|
| `scripts/game_state.gd` | C1: solo-snapshot/restore achter `_mp_hold_lan_guest_solo` / `_mp_release_lan_guest_solo`. `enter_mp` houdt solo vast **vóór** de facade-switch als `coop_role == "guest"` (LAN én online-hal); `exit_mp` zet terug alleen als de snapshot vastligt. Oude namen `_coop_snapshot_guest_solo` / `_coop_restore_guest_solo` blijven dunne wrappers. Dispatch `--mpsplitregressiontest`. |
| `scripts/mp/mp_store.gd` | C7 deels: MP-constanten en look-helpers (`LOOK_*`, `CLASS_INFO`, `decode_look`, …) doorlinken vanaf legacy `OnlineProfile`. Schema-validatie blijft intern via `OnlineProfile`. |
| `scripts/ui/mp_character_create.gd`, `scripts/online/portrait_baker.gd`, `scripts/ui/coop_lobby_screen.gd` | MP-constanten via `MpStore`. LAN-lobby (`lan_lobby.gd`) en `online_profile.gd` blijven. |
| C8-commentaar | `release_flags.gd`, `mp_progress.gd`, `avatar_blob.gd`, `online_reward.gd`, `reward_ack.gd`, `coop_lobby_screen.gd`, `cosmetics.gd` |
| `scripts/tests/mp_split_regression_tests.gd` | nieuwe runner-only suite |

### Wat niet in 14a zat
- C2/C3/C4: hal-fallback en online_hal-redirect bleven (beschermde `mpp7gatetest` / `mpp7preptest`).
- C6: `MpStore.allow_legacy_read` bleef (runner `cooponlymenutest`).
- `online_hal.tscn` bleef alias/hub-fallback.
- Geen wijziging aan `.github/workflows/tests.yml`, bestaande tests, Colosseum/`som_arena.gd`.
- `VERSION_ONLINE` en `SNAPSHOT_CODEC_VERSION` blijven 2.

### Suite 14a
- Script: `scripts/tests/mp_split_regression_tests.gd`
- Vlag: `--mpsplitregressiontest` (14a: alleen in `scripts/game_state.gd`; 14b zet hem in de CI-matrix)
- Pad: story-save → `enter_mp` → run-ledger → `MpProgress.apply` → `exit_mp` → titel → Continue/`load_game` → story-bytes identiek.
- Extra: `enter_mp`/`exit_mp` met `coop_role == "guest"` en zonder eerdere snapshot; solo-goud (2468) en party blijven intact.

## 14b — dode fallbacks + CI

Basis: `origin/feature/mp-split` @ 8363a3f82d8505f3927c6c8ae1de409eeb7b0f2e. Dennis-akkoord 22 dec 10:31 (`t1508u`) voor Fase 14b, inclusief `tests.yml` en de direct geraakte fallback-tests.

### Wat weg is
| Plek | Wijziging |
|---|---|
| C2 `scripts/game_state.gd` | `mp_hub_scene()` geeft altijd `ARCHIVE_GATE_SCENE`. `mp_resolve_destination()` valt bij hub-verzoeken niet meer terug op `online_hal.tscn` (`missing_archive_gate`). |
| C3 `scripts/online/online_run_scene.gd` | `_hub_return_path()` valt niet meer terug op de hal. Ongebruikte `HALL_SCENE`-constante weg. |
| C6 `scripts/mp/mp_store.gd` + `scripts/game_state.gd` | `allow_legacy_read` en het lezen van `OnlineProfile.PATH` (`user://online_profile.json`) zijn weg. MP leest alleen `user://mp/characters.json` (D3). |
| `scripts/tests/coop_only_menu_tests.gd` | Titel- en delete-checks zaaien `MpStore` in plaats van te leunen op de runner-legacy-read. LAN-checks op `OnlineProfile` blijven. |

### Wat bewust blijft
- `scenes/coop/online_hal.tscn` en `scripts/coop/online_hal.gd` (LAN- en hal-tests laden de hal nog).
- `scripts/online/online_profile.gd` (LAN-profiel; schema-bron voor `MpStore`).
- Expliciet verzoek `online_hal.tscn` blijft een geldige MP-bestemming (`mp_is_allowed_mp_scene`, `mp_resolve_destination`).
- Productie-redirect van de hal naar Archive Gate (`OnlineHal.should_redirect_hall_to_gate`).
- Dunne wrappers `_coop_snapshot_guest_solo` / `_coop_restore_guest_solo` (buiten deze 14b-scope).
- `VERSION_ONLINE == 2` en `SNAPSHOT_CODEC_VERSION == 2`.
- Solo/`som_arena.gd` `_land` onaangeroerd.

### CI
`.github/workflows/tests.yml` krijgt twee extra matrix-suites; geen bestaande suite is verwijderd:
- `mpsplitregressiontest`
- `mpcoloafwerkingtest`

`mpp7gatetest` en `mpp7preptest` blijven groen zonder assert-wijziging: zij eisten al Archive Gate zonder fallback. `coophooktest` accepteert nog steeds `archive_gate.tscn` of `online_hal.tscn` als hub-scène (hal-compatibiliteit).

### Lokaal draaien

```bash
export GODOT=<pad>/Godot_v4.3-stable_linux.x86_64
$GODOT --headless --path . --import
.github/scripts/run_suite.sh mpsplitregressiontest
.github/scripts/run_suite.sh mpcoloafwerkingtest
.github/scripts/run_suite.sh mpsolobaselinetest
.github/scripts/run_suite.sh mppaperdoll9btest
.github/scripts/run_suite.sh mpskillfxtimingtest
.github/scripts/run_suite.sh mpstoretest
.github/scripts/run_suite.sh mpswitchtest
.github/scripts/run_suite.sh cooponlymenutest
.github/scripts/run_suite.sh mpp7gatetest
.github/scripts/run_suite.sh mpp7preptest
.github/scripts/run_suite.sh coophooktest
.github/scripts/run_suite.sh coopguestsavetest
.github/scripts/run_suite.sh onlineprofiletest
.github/scripts/run_suite.sh autotest
```

## Regel voor vervolg-PR's

`--mpsolobaselinetest` ongewijzigd groen houden. Solo-saves blijven byte-identiek.

# MP-split fase 13: export-preset "Android Co-op"

Basis: `origin/feature/mp-split` @ 9711b73e (#684). Bron: PLAN.md rij 13 (preset "Android Co-op", pakket `com.dennis.rpgprototype.coop`, debug-key, app-naam "SAPIENTIA Multiplayer").
Er is niets geëxporteerd of gebouwd: geen APK, geen AAB. Installeren doet alleen Dennis zelf.

## Wat verandert
| Bestand | Wijziging |
|---|---|
| `export_presets.cfg` | nieuw `[preset.5]` "Android Co-op", een kopie van `[preset.0]` "Android" (debug-preset) met: `custom_features="coop_only"`, `package/unique_name="com.dennis.rpgprototype.coop"`, `package/name="SAPIENTIA Multiplayer"`, co-op launcher-iconen, `export_path="../rpg_prototype_coop.apk"`. Alle `keystore/*`-velden zijn leeg, net als bij de debug-presets: Godot gebruikt dan de debug-keystore uit de editor-instellingen. Er is geen release-key. De bestaande presets zijn byte-identiek. |
| `assets/ui/launcher/launcher_coop_{main_192,adaptive_fg_432,adaptive_bg_432,icon_512}.png`, `icon_coop.png` | nieuw, byte-identiek overgenomen van RPG ART (`/workspace/mp_split/art/p13_icon/uitvoer/`, SHA256SUMS gecontroleerd) |
| `tools/handwerk.txt` | alleen toegevoegd: de regels uit `handwerk_append.txt` van ART (append-only) |
| `scripts/tests/mp_p13_preset_tests.gd` | nieuw, runner-only suite `--mpp13presettest` |
| `scripts/game_state.gd` | één dispatch-rij + commentaarregel |
| `scripts/tests/launcher_icon_tests.gd`, `scripts/tests/rc_check_tests.gd`, `scripts/debug_autotest.gd` | minimale aanpassing, met akkoord van Dennis voor fase 13 (zie hieronder) |

`coop_only` bestond al: de preset "Web Co-op" gebruikt het, en `ReleaseFlags.coop_only_mode()` leest `OS.has_feature("coop_only")`. Ook `config/*.coop_only` in project.godot (eigen user-map "coop") bestond al. Er is dus geen nieuwe feature-tag nodig.

## Waarom de bestaande checks aangepast zijn
- `launcher_icon_tests.gd` (`--launchertest`) eiste precies 3 Android-presets, en dat elke Android-preset naar de solo-iconen wijst. Nu telt de test alleen de Android-presets die niet "Android Co-op" heten (nog steeds precies 3, met dezelfde solo-padchecks). Voor "Android Co-op" (hoogstens één) controleert de test de drie `launcher_coop_*`-paden.
- `rc_check_tests.gd` (`--rcchecktest`) eiste dat alle Android-presets hetzelfde pakket hebben. Alleen de preset met de naam "Android Co-op" moet nu `com.dennis.rpgprototype.coop` hebben en telt niet mee voor het gedeelde pakket. Voor alle andere presets blijft de eis gelijk.
- `debug_autotest.gd` (`--autotest`) eiste voor elke Android-preset label "SAPIENTIA" en pakket `com.dennis.rpgprototype`. Alleen "Android Co-op" moet nu label "SAPIENTIA Multiplayer" en pakket `com.dennis.rpgprototype.coop` hebben. Voor de andere presets blijft de eis gelijk.

## TEMPORARY ASSUMPTIONS
- `export_path="../rpg_prototype_coop.apk"`: een eigen bestandsnaam, zodat een co-op-export de solo-APK niet overschrijft. Dit is niet vastgelegd.
- Architecturen zoals preset "Android" (armeabi-v7a + arm64-v8a). Een arm64-only variant zoals "Android arm64" is niet gemaakt.
- `icon_coop.png` (128x128) staat in de repo-root, maar is nergens gekoppeld. Een project-icoon per feature (`config/icon.coop_only`) is niet ingesteld; project.godot is niet gewijzigd.
- De suite heet `--mpp13presettest`. PLAN.md noemde `--mpexportpresettest`.
- De suite staat niet in `.github/workflows/tests.yml` (runner-only, net als de andere mp-suites).

## Open
- Bouwen en installeren van de co-op-APK: alleen door RPG Forge / Dennis, niet in deze PR.

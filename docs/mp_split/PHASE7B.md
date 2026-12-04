# MP-split fase 7b: overlap Colosseum-interact vs archivaris-radius

Branch `mp-split/7b-gate-interact`, gebaseerd op `feature/mp-split` (zie PR-head). Lost het open punt uit #624 / `PHASE7.md` op. Bestaande suites zijn niet gewijzigd.

## Probleem

Op `feature/mp-split` (zie PR-head) staan de interactpunten nog zo:

| Doel | Punt | Straal |
|---|---|---|
| Dungeon-gate | (192, 88) | `BOARD_REACH` 40 |
| Koopman | (72, 122) | 40 |
| Archivaris | (296, 116) | 40 |
| Colosseum-bord | (340, 64) | 40 |

Alleen Colosseum en archivaris overlappen: afstand 68,12 px, overlap 11,88 px. #624 noemde het al (toen nog als ART-voorstel (336, 64), overlap ≈14 px) en liet het liggen tot fase 12. Fase 12 (#639) zette het bord op (340, 64) en koppelde `interact()`, maar de first-match-keten checkte Colosseum vóór de archivaris. In de begaanbare overlap (rechts van het bureau, x 322–333, y 86–103) won daardoor altijd het circuitpaneel, ook als de speler dichter bij de archivaris stond (bijv. (322, 98): d(colo)=38,47, d(archivaris)=31,62). Beide tegelijk gingen niet af (`return` na de eerste match). De andere cirkels raken elkaar niet. De ankers zelf zijn begaanbaar en exclusief.

Gemeten en in Godot geverifieerd vóór de fix (probe op dezelfde punten).

## Fix

Geen art- of tilemap-wijziging, geen verplaatste punten, geen gekrompen straal. `interact()` kiest het dichtstbijzijnde doel binnen `BOARD_REACH`.

TEMPORARY ASSUMPTION: bij gelijke afstand wint de oude keten-volgorde `gate`, `colo`, `merchant`, `archivist`. Het meetkundige midden (318, 90) ligt in het bureau-collider en is niet begaanbaar; de regel is er toch deterministisch voor.

## Tests

Nieuwe runner-only suite `--mpgateinteracttest` (`scripts/tests/mp_gate_interact_tests.gd`) + 1 dispatch-rij in `game_state.gd`. Niet in `tests.yml`. Dekt elk anker, de begaanbare overlap beide kanten op, buiten bereik, de inclusieve rand, en de tie-break.

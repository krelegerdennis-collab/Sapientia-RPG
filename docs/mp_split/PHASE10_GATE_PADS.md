# MP-split fase 10: interact-pads in de Archive Gate (RAAD-19 option B)

Branch `mp-split/p10-gate-pads`, gebaseerd op `feature/mp-split`. Art: RPG ART option B in `assets/ui/mp_hub/`. Bestaande suites, waaronder `mp_gate_interact_tests.gd` (7b), zijn niet gewijzigd. `interact_target` is ongewijzigd.

## Wat het doet
Interactables Colosseum en archivaris tonen drie staten:

| staat | voorwaarde | pad | hoekhaken |
|---|---|---|---|
| `active` | `interact_target` is dit doel | gouden 4-frame pulse (`interact_pad_active.png`) | ja, vier hoeken |
| `in_range` | in `BOARD_REACH` maar niet het gekozen doel | statisch papier (`interact_pad_range.png`) | nee |
| `none` | buiten bereik | verborgen | verborgen |

Bij overlap wint de dichtstbijzijnde, dezelfde uitkomst als `interact_target` (#671). De verliezer toont alleen het papieren pad, zodat de speler ziet welke knop afgaat.

## Plaatsing (SPEC)

| doel | pad top-left | box [x0,y0,x1,y1) | haken (inset 2) |
|---|---|---|---|
| Colosseum | (328, 64) | [320, 16, 352, 48] | TL(318,14) TR(342,14) BL(318,38) BR(342,38) |
| Archivaris | (284, 110) | [272, 58, 320, 106] | TL(270,56) TR(310,56) BL(270,96) BR(310,96) |

Pads liggen op `FloorCues` (onder de y-gesorteerde props). Elke haak is een eigen `Sprite2D` in `Objects`, met `sort_y = corner.y + 12`. Filter: Nearest. Pulse: 4 frames × 160 ms, lus 0→3→0, via `_process` (geen shader, geen fade; alpha blijft 0/255).

## Bestanden
- `assets/ui/mp_hub/interact_pad_active.png` (96×12, 4 frames)
- `assets/ui/mp_hub/interact_pad_range.png` (24×12)
- `assets/ui/mp_hub/interact_brackets.png` (48×12, TL/TR/BL/BR)
- `scripts/mp/archive_gate.gd` (cues; `interact_target` ongemoeid)
- `scripts/tests/mp_gate_pads_tests.gd` (nieuw, runner-only `--mpgatepadstest`)
- `scripts/game_state.gd` (één dispatch-rij)
- `tools/handwerk.txt` (append)

## TEMPORARY ASSUMPTION
- Alleen Colosseum en archivaris krijgen cues in deze set (zoals de SPEC); gate en koopman nog niet.
- Geen hysteresis: de actieve wissel volgt `interact_target` direct, ook in de smalle strook waar de afstanden bijna gelijk zijn.
- Nieuwe PNG's worden geladen met de bestaande `_load_tex`-hulp (Image.load als er nog geen `.import` is), niet via `preload`, zodat CI zonder `.import` groen blijft. Filter blijft Nearest.
- Cues volgen alleen de lichaampositie, niet of er een paneel open staat.

# MP-split P10 option A: HUD weg terwijl het bord-paneel open is

Branch `mp-split/p10-gate-hud-a`, gebaseerd op `feature/mp-split` (zie PR-head). ART-QA (RAAD-19) en een Godot-meting lieten zien dat Ready/Start/Leave + Menu het Colosseum-bord bedekken, en dat die knoppen tikbaar blijven terwijl het circuitpaneel open is. Option B (HUD opschuiven, bord zichtbaar in de kamer) komt in een eigen PR. Bestaande suites zijn niet gewijzigd.

## Gedrag
- Zolang het Colosseum-circuitpaneel of het dungeon-moduspaneel open is, zijn `ButtonRow` (Ready/Start/Leave, emotes) en de Menu-knop verborgen. Ze ontvangen geen tikken.
- Bij sluiten komen ze terug, inclusief de bestaande sluitpaden (personagescherm, winkel, `close_picker` / leave). `_sync_menu_button` houdt Menu weg zolang een van die panelen open is (en nog steeds tijdens personage/winkel).
- Zelfde regel als merchant/personage: als `lobby == null` of `phase != IN`, gaat een open paneel vanzelf dicht en komt de knoppenrij terug. Menu volgt daarna de bestaande voorwaarde (alleen zichtbaar in fase IN met een eigen personage).
- `_sync_panel_hud` past ButtonRow/sluitvlak alleen aan als de verberg-staat wijzigt, niet elke frame.
- Alleen `scripts/mp/archive_gate.gd`. `OnlineHal._build_hud` is ongewijzigd; knopmaten en Menu-layout bij gesloten paneel blijven zoals 8c / fase 8 ze vastleggen.

## TEMPORARY ASSUMPTION: sluiten
Er was geen speler-sluitactie op het paneel. Nieuw, als tijdelijke aanname:

- **interact** sluit een open circuit- of moduspaneel en zet de HUD terug (in plaats van een nieuw doel te openen).
- **B / cancel** (toets, joypad, touch-B) doet hetzelfde.
- Een **tik buiten** het paneel van 214×96 sluit het en zet de HUD terug. Een tik op het paneel zelf (titel of plaat) sluit het niet en vuurt Ready/Leave/Menu niet.

`claims_touch` is true over het hele scherm zolang een paneel open is, zodat de tik bij het sluitvlak hoort (niet bij de verborgen HUD-knoppen of de joystick).

## Tests
Nieuwe runner-only suite `--mpgatehudboardtest` (`scripts/tests/mp_gate_hud_board_tests.gd`) + 1 dispatch-rij in `game_state.gd`. Niet in `tests.yml`. Optioneel `--shots=<map>` en vaste schermafbeeldingen `A_*.png`.

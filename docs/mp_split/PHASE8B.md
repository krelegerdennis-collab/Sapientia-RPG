# MP-split fase 8b: iconen op het personagescherm (ART charscreen2)

Branch `mp-split/8b-charscreen-icons` vanaf `feature/mp-split` @ c14b1f0f (fase 8, #658).
Art: `/workspace/art_mp/charscreen2/` (SPEC.md), 16 PNG's byte-identiek in `assets/ui/mp_char/`.
`tools/handwerk.txt` kreeg de 17 regels van ART append-only; de meta-regel "NIET toegepast..." is overgeslagen.

## Wat er in zit
- Menu-knop: `menu_icon_character.png` op (3, 4) in de bestaande 44x25-knop; de tekst "Menu" blijft (bestaande suite).
- Stat-iconen: 9 stuks (`stat_level` … `stat_agi`) op `(17, row_y - 2)`, labels op x=33. Waardekolom ongewijzigd (bestaande rechterrand).
- EXP-waarde in 7px (SPEC-twijfelpunt 2), zodat een lange echte EXP-tekst (curve `GameData.exp_for_level`) in de waardekolom past en niet over het label loopt.
- Leeg wapenslot: zichtbaar `slot_blank` + `sil_weapon_<klasse>`-overlay op (6, 6). `Frame.texture` blijft `slot_weapon` / selected_empty (bestaande suite eist dat); de Frame is verborgen zolang de overlay zichtbaar is. Onbekende klasse: fallback op het generieke zwaard in `slot_weapon`. Gevuld slot: overlay uit, Frame zichtbaar.
- Tas: gear nog via `Icons.tex16`; de 7 verbruiks-drops (`drankje, toverwater, kruid, sterk_drankje, toverbrouwsel, elixer, gloeiende_inktfles`) via `assets/ui/icons/items/icons16/<id>.png`. Geen nieuwe art.
- `stat_value_text` / `stat_text` uit `mp_character_sheet.gd` weggehaald: geen aanroep in `scripts/tests` of elders (alleen de definities zelf; `StatusScreen.stat_text` is een andere functie).

## Suite
Nieuwe runner-only suite `--mpcharscreeniconstest` (`scripts/tests/mp_char_screen_icon_tests.gd`), één dispatch-rij in `game_state.gd`.
`--mpcharscreentest` en `scripts/tests/mp_char_screen_tests.gd` zijn niet aangepast.

## Open, niet in deze PR
- Unequip naar een leeg vak.
- HUD-rijknoppen (Ready/Start/Leave) kleiner dan TOUCH_MIN.

# MP-split fase 8b: iconen op het personagescherm (ART charscreen2)

Branch `mp-split/8b-charscreen-icons` vanaf `feature/mp-split` @ c14b1f0f (fase 8, #658); later gemerged met `feature/mp-split` @ e9198267 (fase 9a, #662).
Art: `/workspace/art_mp/charscreen2/` (SPEC.md), 16 PNG's byte-identiek in `assets/ui/mp_char/`.
`tools/handwerk.txt` kreeg de 17 regels van ART append-only; de meta-regel "NIET toegepast..." is overgeslagen.

## Wat er in zit
- Menu-knop: `menu_icon_character.png` op (3, 4) in de bestaande 44x25-knop; `btn.text` blijft "Menu" maar is onzichtbaar, zichtbare tekst staat in het kind-label `MenuText` (zie hieronder).
- Stat-iconen: 9 stuks (`stat_level` … `stat_agi`) op `(17, row_y - 2)`, labels op x=33. Waardekolom ongewijzigd (bestaande rechterrand).
- EXP-waarde in 7px (SPEC-twijfelpunt 2), zodat een lange echte EXP-tekst (curve `GameData.exp_for_level`) in de waardekolom past en niet over het label loopt.
- Leeg wapenslot: bij een bekende klasse zichtbaar `slot_blank` + `sil_weapon_<klasse>`-overlay op (6, 6). `Frame.texture` blijft `slot_weapon` / selected_empty (bestaande suite eist dat); de Frame is verborgen zolang de overlay zichtbaar is. Onbekende klasse (geen `sil_weapon_<klasse>`): geen overlay, de Frame blijft zichtbaar met `slot_weapon`. Gevuld slot: overlay uit, Frame zichtbaar.
- Tas: gear nog via `Icons.tex16`; de 7 verbruiks-drops (`drankje, toverwater, kruid, sterk_drankje, toverbrouwsel, elixer, gloeiende_inktfles`) via `assets/ui/icons/items/icons16/<id>.png`. Geen nieuwe art.
- Detailbalk bij een verbruiksitem: Engelse naam en beschrijving uit `GameData.ITEMS` (alleen gelezen; `game_data.gd` is niet gewijzigd). De hint blijft één keer "Not equipment." Equip blijft uit. Geen ruwe id in de balk.
- `stat_value_text` / `stat_text` uit `mp_character_sheet.gd` weggehaald: geen aanroep in `scripts/tests` of elders (alleen de definities zelf; `StatusScreen.stat_text` is een andere functie).

## Suite
Nieuwe runner-only suite `--mpcharscreeniconstest` (`scripts/tests/mp_char_screen_icon_tests.gd`), één dispatch-rij in `game_state.gd`.
Die suite controleert ook expliciet `Protocol.VERSION_ONLINE == 2` (`scripts/net/net_protocol.gd`; alleen gelezen, geen wire-wijziging).
`--mpcharscreentest` en `scripts/tests/mp_char_screen_tests.gd` zijn niet aangepast.

## Engelse namen (bron: `GameData.ITEMS`, ongewijzigd)

| id | naam (`name`) | tweede regel | bron |
|---|---|---|---|
| drankje | Potion | A bitter herb drink from the library garden. | `name` + `desc` |
| toverwater | Magic Water | Water that glows a soft cyan. Gives magic back. | `name` + `desc` |
| kruid | Healing Herb | Consumable HP 25 | `name`; geen `desc` in de data, effect uit bestaand `heal_hp` |
| sterk_drankje | Strong Potion | A thick, dark drink. Heals a lot of hit points. | `name` + `desc` |
| toverbrouwsel | Magic Brew | A glowing brew. Gives a lot of magic back. | `name` + `desc` |
| elixer | Elixir | A rare elixir from the deep. Heals almost everything. | `name` + `desc` |
| gloeiende_inktfles | Glowing Ink | Ink from the Archives that gives off a soft light. A sip leaves you sharp and awake. | `name` + `desc` |

### TEMPORARY ASSUMPTION
- `Unknown item`: titel voor een tas-id zonder `GameData.ITEMS`-regel (bv. `potion_x` in de bestaande suite). Geen Engelse naam in de data. De hint blijft "Not equipment."; de tweede regel is leeg, zodat die tekst niet dubbel staat.
- `Consumable` + bestaand effect (`HP`/`MP` uit de item-data): tweede regel als een item wel een `name` heeft maar geen `desc`. Alleen `kruid` van de zeven valt hieronder.

## Menu-knop, ART-split en dekking van het lege wapenslot

(a) **Menu-knop.** `btn.text` blijft `"Menu"` (de bestaande suite leest `btn.text.strip_edges().contains("Menu")`). De ingebouwde knoptekst wordt niet getekend: alle `font_*_color`-overrides op de knop zijn volledig transparant (`Color(0, 0, 0, 0)`). Een kind-label `MenuText` op (20, 5) toont "Menu" naast het icoon. Waarom: als icoon en tekst via de gewone knoptekst (of met extra padding) liepen, groeide het tikvlak voorbij 44×25 en faalde de bestaande check `Menu-knop: tikvlak >= TOUCH_MIN, binnen het scherm, overlapt de knoppenrij niet`. De hit-rect blijft `MENU_BTN_SIZE` (44×25).

(b) **ART_FILES / ART_FILES_EXTRA.** De 16 charscreen2-bestanden staan in `ART_FILES_EXTRA`, niet in `ART_FILES`. Dat is tech debt. De bestaande suite eist `ART_FILES.size() == 7` (`mp_char_screen_tests.gd`); die assert mag niet wijzigen zonder Dennis' ja. Tot die tijd blijven de lijsten gesplitst.

(c) **Leeg wapenslot.** `--mpcharscreentest` controleert bij een leeg wapen alleen de (verborgen) `Frame`: `Frame.texture` is `slot_weapon` / `FR_SELECTED_EMPTY`. Het zichtbare silhouet `sil_weapon_<klasse>` (overlay op (6, 6) boven `slot_blank`) wordt alleen door `--mpcharscreeniconstest` gedekt. Bij een onbekende klasse (geen `sil_weapon_<klasse>`) is er geen overlay: de Frame blijft zichtbaar met `slot_weapon`; dat pad dekt `--mpcharscreeniconstest` ook.

## Open, niet in deze PR
- Unequip naar een leeg vak.
- HUD-rijknoppen (Ready/Start/Leave) kleiner dan TOUCH_MIN.

# MP-split fase 8c: unequip naar een leeg vak + HUD-tikhoogte

Branch `mp-split/8c-charscreen-touch`, gebaseerd op fase 8b (#661).
Bestaande suites `mp_char_screen_tests.gd` en `mp_char_screen_icon_tests.gd` zijn niet gewijzigd.

## Unequip naar een leeg vak
Op het MP-personagescherm: een gedragen stuk gaat terug in de tas en het vak wordt leeg, alleen als er plaats is (max 20 soorten; stapelen op een bestaande soort telt als plaats). Tas vol: melding, niets wijzigen. Geen goud. Loopt via `MpMerchantRules.unequip` en `MpProgress.save_shop`.

De Equip-knop blijft uit op een gedragen stuk (bestaande suite eist "Already equipped." + Equip disabled). Unequip is een aparte knop links van Equip, zelfde maat (48x26).

Lege vakken worden als `""` in `equip` bewaard. `load_character` eert dat (startstuk komt niet terug). Ongeldige ids worden nog steeds weggelaten en vallen terug op het startstuk. `wire_equip` (stat-sleutel over de lijn) blijft ongewijzigd: een leeg vak wordt daar nog het startstuk.

## TEMPORARY ASSUMPTION
- Nieuwe knoptekst en succesmelding: `Unequip`, `Unequipped <English name>.`
- T1-startuitrusting mag uit naar de tas. Dat is geen verkoop: T1 blijft onverkoopbaar en levert geen goud. (Bestaande verkoopregel "T1 nooit" blijft.)
- Leeg wapenvak is toegestaan op het personagescherm (fase 8b toont al `sil_weapon_<klasse>`). Over de lijn / in een run vult de bestaande `wire_equip` een leeg vak nog met het startstuk; die host-regel is niet gewijzigd.
- Archive Gate: Ready/Start/Leave minstens `UiTouch.TOUCH_MIN` (25) hoog. Alleen in de Archive Gate, niet in de warper-`OnlineHal`. De Menu-knop schuift naar de onderkant van de (hogere) rij, zodat hij de rij niet overlapt (bestaande check).

# MP-split fase 8f: press-wacht + can_equip/equip-behoud

Branch `mp-split/8f-press-guards`, gebaseerd op `feature/mp-split` (zie PR-head). Fase 8e zet Unequip/Equip uit als de tas vol is; een directe `press_equip` / `press_unequip` (zoals een test doet) liep dan nog via `equip_item` / `unequip_slot`. Bestaande suites zijn niet gewijzigd.

## Press-wacht
- `press_equip` doet niets als `equip_button.disabled`: geen mutatie, geen `save_shop`, geen `_say` (geen sfx, de bestaande hint blijft, inclusief de kleur).
- Hetzelfde voor `press_unequip` als `unequip_button.disabled`.
- De teruggegeven reden is die van `can_equip` / `can_unequip` (bij tas vol: `bag_full`). `last_text` volgt de al zichtbare hint, zodat bestaande suites die `last_text` inspecteren groen blijven.

## Property-check
Voor een deterministische set tas-/uitrusting-staten (seed `0x08F08E01`, plus vaste gevallen voor de 20-soort-cap, stapel 99, lege vakken, swaps en T1): als `MpMerchantRules.can_equip` OK geeft, slaagt `equip` en blijft het itemtal per id gelijk (geen stil afkappen op stapel 99). Als `can_equip` weigert, weigert `equip` ook en wijzigt er niets (tas, uitrusting, goud). Hetzelfde voor `can_unequip` / `unequip`.

## Tests
Nieuwe runner-only suite `--mppressguardtest` (`scripts/tests/mp_press_guard_tests.gd`) + 1 dispatch-rij in `game_state.gd`. Niet in `tests.yml`.

# MP-split fase 8e: Unequip/Equip uit bij tas vol

Branch `mp-split/8e-bag-ux`, gebaseerd op `feature/mp-split` (zie PR-head). Fase 8d weigert al bij stapel 99; deze fase maakt dat zichtbaar op het personagescherm. Bestaande suites zijn niet gewijzigd.

## UX
- Unequip is uit als `MpMerchantRules.can_unequip` faalt (20 soorten zonder stapel, of stapel al `BAG_MAX_STACK` 99).
- Equip is uit als een swap de tas zou vullen (zelfde caps). Check via de nieuwe pure helper `MpMerchantRules.can_equip` (geen gedragsverandering: `equip` gebruikt dezelfde pre-checks, plus de bestaande `bag_add`-rollback).
- Hint: "Your bag is full." (TEMPORARY ASSUMPTION: dezelfde tekst als bij de soort-cap / fase 8d). Als er plaats is blijft de bestaande hint ("Already equipped." / "Tap Equip to swap. Old piece returns to bag.").
- Uitgeschakelde knoppen gebruiken de bestaande chrome (9-slice + gouden lijnen), gedimd (modulate 0.45), tikvlak blijft 48×26 (≥ `UiTouch.TOUCH_MIN` 25).

## Merchant
Geen UI-wijziging. Een equip-swap waarvan het oude stuk al op stapel 99 zit, weigert via `Rules.equip` met `bag_full` ("Your bag is full."), zonder item- of goudverlies. Kopen legt een nieuw stuk in de tas of ruilt in (oud stuk wordt verkocht); dat is geen swap van het gedragen stuk naar de tas.

## Tests
Nieuwe runner-only suite `--mpbaguxtest` (`scripts/tests/mp_bag_ux_tests.gd`) + 1 dispatch-rij in `game_state.gd`. Niet in `tests.yml`. Optioneel `--shots=<map>` voor schermafbeeldingen `8e_*.png`.

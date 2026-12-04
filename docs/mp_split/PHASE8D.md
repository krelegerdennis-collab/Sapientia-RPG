# MP-split fase 8d: tas weigert bij stapel BAG_MAX_STACK

Branch `mp-split/8d-bag-stackcap`, gebaseerd op fase 8c (zie PR-head / merge in `feature/mp-split`).
Bestaande suites zijn niet gewijzigd.

## Probleem
`MpMerchantRules.can_unequip` en `equip` controleerden wel de soort-cap (`BAG_MAX_KINDS` = 20), maar niet de stapel-cap (`BAG_MAX_STACK` = 99). `MpCharacter.bag_add` kapt een te volle stapel stil af en geeft `true` terug. Na een geslaagde unequip of equip-swap (oud stuk terug in de tas) en `save_shop` was dat stuk dan weg.

## Fix
Weigeren met reden `bag_full` als de doelstapel al 99 is, hetzelfde pad als een volle tas (21e soort). `bag_add` wordt in `equip` en `unequip` gecontroleerd: bij `false` gaat de mutatie terug (vak en tas zoals ervoor).

Op het personagescherm (en de merchant) blijft de melding "Your bag is full." (TEMPORARY ASSUMPTION: dezelfde tekst als bij de soort-cap). Geen goud.

## Opslagfout
Bestaand gedrag in `MpCharacterScreen._persist` / `MpMerchantScreen._persist`: als `save_shop` niet `applied` is, wordt het personage terug van schijf gelezen. De nieuwe suite dekt dit voor een equip-swap waarbij het oude bestand leesbaar blijft (map niet schrijfbaar), zodat uitrusting en tas aantoonbaar ongewijzigd terugkomen.

## Tests
Nieuwe runner-only suite `--mpbagstackcaptest` (`scripts/tests/mp_bag_stackcap_tests.gd`) + 1 dispatch-rij in `game_state.gd`. Niet in `tests.yml`.

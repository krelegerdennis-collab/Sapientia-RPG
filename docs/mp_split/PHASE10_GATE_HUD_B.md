# MP-split P10 HUD variant B: Archive Gate HUD naar links (RAAD-19)

Branch `mp-split/p10-gate-hud-b`, gebaseerd op `feature/mp-split` @ `79c41a08` (na #676 en #677). HUD-A (#675, HUD verborgen bij open bord-paneel) en de interact-pads (#677) zitten in de basis en blijven werken. Bestaande suites zijn niet gewijzigd.

## Probleem
Als geen Colosseum- of dungeon-moduspaneel open is, staat de top-right HUD (`ButtonRow` 218×25 met emotes + Ready/Start/Leave, en `Menu` 44×25 eronder) over het 32×32 Colosseum-muurbord. Gemeten vóór deze wijziging (stage-coördinaten, viewport + expand):

| aspect | bord [x, y, w, h] | ButtonRow | Menu | overlap bord vs HUD |
|---|---|---|---|---|
| 16:9 | [320, 12, 32, 32] | [164, 2, 218, 25] | [338, 27, 44, 25] | 70,1 % |
| 19.5:9 | [362, 12, 32, 32] | [248, 2, 218, 25] | [422, 27, 44, 25] | 46,9 % |
| 20:9 | [368, 12, 32, 32] | [260, 2, 218, 25] | [434, 27, 44, 25] | 46,9 % |

De HUD is aan de rechterrand verankerd en schuift mee met de extra breedte; het bord zit in de wereld en schuift maar de helft mee. Daarom is 20:9 het ongunstigste geval.

## Oplossing
Alleen `scripts/mp/archive_gate.gd`: `_shift_gate_hud()` (aangeroepen in `_ready` na `_build_menu_button`) trekt `GATE_HUD_SHIFT_LEFT = 112` af van `offset_left`/`offset_right` van `ButtonRow` en `MenuButton`. Beide zijn TOP_RIGHT verankerd, dus de HUD schuift 112 stage-px naar links op elke aspectratio. `OnlineHal._build_hud` is ongewijzigd; andere scènes blijven pixel-identiek.

Benodigde verschuiving = HUD-rechts − bord-links = (W − 2) − (320 + (W − 384)/2) = 62 + (W − 384)/2:
16:9 → 62, 19.5:9 → 104, 20:9 → 110. Met 112 blijft er op 20:9 2 px tussen HUD-rechts en bord-links.

Resultaat na verschuiving (berekend uit de meting hierboven; zie testlog voor de gemeten waarden):

| aspect | ButtonRow | Menu | overlap bord vs HUD |
|---|---|---|---|
| 16:9 | [52, 2, 218, 25] | [226, 27, 44, 25] | 0 |
| 19.5:9 | [136, 2, 218, 25] | [310, 27, 44, 25] | 0 |
| 20:9 | [148, 2, 218, 25] | [322, 27, 44, 25] | 0 |

De HUD blijft bovenin op de boekenkast-muur, links van het bord; joystick (linksonder) en A/B (rechtsonder) liggen er ver onder.

## TEMPORARY ASSUMPTION: gekozen positie
- Vaste verschuiving van 112 px naar links voor ButtonRow + Menu, alleen in de Archive Gate. Geen verschuiving omlaag (dat zou de vloer en de pads kunnen raken).
- Berekend voor 20:9 als breedste van de drie gevraagde ratio's. Op nog bredere schermen (bijv. 21:9, W = 504) zou 112 te weinig zijn (nodig 122); niet getest.
- Safe-area-insets: Menu gebruikt al `UiTouch.insets`; de verschuiving komt daar bovenop.

## Tests
Nieuwe runner-only suite `--mpgatehudshifttest` (`scripts/tests/mp_gate_hud_shift_tests.gd`) + 1 dispatch-rij in `scripts/game_state.gd`. Niet in `tests.yml`.
- overlap bord vs HUD (rij + Menu) = 0 op 16:9, 19.5:9 en 20:9, paneel dicht;
- alle HUD-knoppen zichtbaar en ≥ 2 px binnen de viewportrand; geen overlap met joystick/A/B;
- Menu onder de rij, geen overlap met de rij, tikvlak ≥ TOUCH_MIN;
- HUD-A: colo- en moduspaneel verbergen rij + Menu, na sluiten terug op dezelfde verschoven plek;
- tik op verschoven Ready en Menu vuurt de knop (16:9 en 20:9);
- bord blijft op COLO_BOARD_POS (336, 48).
Screenshots: `/workspace/f6/hudshift_shots/B_*.png`.

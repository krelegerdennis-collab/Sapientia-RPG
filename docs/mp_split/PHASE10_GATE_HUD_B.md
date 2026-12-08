# MP-split P10 HUD variant B: Archive Gate HUD naar links (RAAD-19)

Branch `mp-split/p10-gate-hud-b`, gebaseerd op `feature/mp-split` @ `79c41a08` (na #676 en #677). HUD-A (#675, HUD verborgen bij open bord-paneel) en de interact-pads (#677) zitten in de basis en blijven werken. Bestaande suites zijn niet gewijzigd.

## Probleem
Als geen Colosseum- of dungeon-moduspaneel open is, staat de top-right HUD (`ButtonRow` 218×25 met emotes + Ready/Start/Leave, en `Menu` 44×25 eronder) over het 32×32 Colosseum-muurbord. Vóór variant B (stage-coördinaten, viewport + expand): 16:9 70,1 %, 19.5:9 46,9 %, 20:9 46,9 % van het bord bedekt.

De HUD is aan de rechterrand verankerd en schuift mee met de extra breedte; het bord zit in de wereld en schuift maar de helft mee. Bij extra hoogte (16:10, 4:3) schuift het bord omlaag.

## Oplossing (runtime-verschuiving)
Alleen `scripts/mp/archive_gate.gd`. De vaste `GATE_HUD_SHIFT_LEFT = 112` is vervangen door een berekening bij runtime (`_shift_gate_hud`):

1. Basis-offsets van `ButtonRow` en `Menu` (vóór verschuiving) worden één keer bewaard; de basis-HUD-rechthoek volgt daaruit en uit de huidige parent-maat.
2. Het bord wordt in stage-coördinaten gelezen (canvas-transformatie inclusief camera).
3. Overlappen HUD en bord verticaal niet → verschuiving 0. Anders: nodig = basis-HUD-rechts − (bord-links − `GATE_HUD_BOARD_MARGIN`).
4. Begrenzing: de HUD-links blijft ≥ viewportrand + notch-inset links (`UiTouch.insets(get_viewport()).x`, dezelfde API als de Menu-knop) + `GATE_HUD_EDGE_MARGIN`, en rechts van joystick/A/B als die verticaal met de HUD overlappen.
5. `ButtonRow` en `Menu` krijgen dezelfde verschuiving (beide TOP_RIGHT verankerd).

Marges (stage-px): `GATE_HUD_BOARD_MARGIN = 2`, `GATE_HUD_EDGE_MARGIN = 2`.

Herberekend bij `Viewport.size_changed`. De canvas-transformatie van het bord is pas na het tekenen van het frame bijgewerkt, dus de herberekening gebeurt na `RenderingServer.frame_post_draw` (samengevoegd per frame).

`OnlineHal._build_hud` is ongewijzigd → andere scènes pixel-identiek.

## Verschuiving en overlap per aspectratio (gemeten, `--mpgatehudshifttest`)

| aspect | zichtbaar | verschuiving | HUD [links, rechts] | bord-links | overlap bord vs HUD |
|---|---|---|---|---|---|
| 16:9 | 384×216 | 64 | [100, 318] | 320 | 0 px |
| 19.5:9 | 468×216 | 106 | [142, 360] | 362 | 0 px |
| 20:9 | 480×216 | 112 | [148, 366] | 368 | 0 px |
| 21:9 | 503×216 | 123,5 | [159,5, 377,5] | 379,5 | 0 px |
| 16:10 | 384×240 | 64 | [100, 318] | 320 | 0 px |
| 4:3 | 384×288 | 64 | [100, 318] | 320 | 0 px |

21:9: het venster 504×216×3 geeft een zichtbare stage van 503×216 (afronding in de viewport-stretch); de berekening gebruikt de echte zichtbare maat.
Runtime-wissel 16:9 → 21:9: verschuiving 64 → 123,5; terug naar 16:9: weer 64.
Op geen van deze ratio's was de begrenzing nodig (HUD-links ≥ 100 ≥ 2; joystick en A/B liggen onderin).

## TEMPORARY ASSUMPTION
- Past de HUD op een (extremere) ratio niet tussen linkerrand/touch-knoppen en het bord, dan wint "op het scherm blijven" (en joystick/A/B vrij): de verschuiving wordt begrensd en er blijft bord-overlap over. Niet voorgekomen bij de zes geteste ratio's.
- Marges van 2 px (bord en rand), gelijk aan de bestaande 2 px rechtermarge van de knoppenrij.

## Tests
Runner-only suite `--mpgatehudshifttest` (`scripts/tests/mp_gate_hud_shift_tests.gd`) + 1 dispatch-rij in `scripts/game_state.gd`. Niet in `tests.yml`. Per ratio (16:9, 19.5:9, 20:9, 21:9, 16:10, 4:3):
- overlap bord vs HUD (rij + Menu) = 0, of de gedocumenteerde begrensde uitzondering; HUD-rechts ≤ bord-links − 2;
- alle HUD-knoppen zichtbaar en ≥ 2 px binnen de viewportrand; geen overlap met joystick/A/B;
- HUD-A: colo- en moduspaneel verbergen rij + Menu, na sluiten terug op dezelfde verschoven plek;
- tik op verschoven Ready en Menu vuurt de knop.
Plus: size_changed 16:9 → 21:9 → 16:9 herberekent de verschuiving.
Screenshots: alleen met `--shots=<map>` (`B_<aspect>_closed.png`); zonder dat argument wordt niets geschreven.
Forge-review c3597f46 (8,5): vaste screenshotmap verwijderd; linker notch-inset meegenomen in de begrenzing.
Extra tests: gemockt bord naar links (bord-links 100) → `clamped=true`, HUD-links 2; niet-nul inset links 20 met gemockt bord (bord-links 160) → `clamped=true`, HUD-links 22 (= 0 + 20 + 2).

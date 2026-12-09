# MP-split QA-soak (`--mpsoaktest`)

Branch `mp-split/qa-soak`, gebaseerd op `feature/mp-split` (zie PR-head). Alleen testcode: nieuwe runner-only suite `scripts/tests/mp_soak_tests.gd` + 1 dispatch-rij (met commentaarregel) in `scripts/game_state.gd`. Geen productiecode, bestaande tests of `tests.yml` aangeraakt. Niet in `tests.yml`.

## Wat de soak doet
Een geseede random walk (6 vaste seeds, 130 stappen per seed, 780 stappen totaal; elke FAIL-regel draagt `seed`, `stap`, `actie` en `tag`) over de MP-hub-flow, met één personage in `user://mp/progress.json`:

| Actie | Via |
|---|---|
| Archive Gate interact (poort, Colosseum-bord, merchant, archivaris, willekeurige plekken incl. overlap) | echte `archive_gate.tscn` + stub-lobby, `place_local` + `interact()` |
| Merchant weigert (lege uid, en apart lege klasse) | vast stapje per seed, niet uit de random walk: `place_local(MERCHANT_POINT)` + `interact()`, daarna de lobbyrij terug |
| Equip / unequip / swap | `MpMerchantRules` direct, `MpCharacterScreen` (`cell_of(..).pressed` + `press_equip`, `select_slot` + `press_unequip`) |
| Kopen / verkopen / inruilen / equip | `MpMerchantRules` direct en `MpMerchantScreen.buy/sell/equip_item` (ook de winkel die de Gate opent) |
| Tas naar 20 soorten, stapel 99 (ook een dubbel van een gedragen stuk), loot, goud, level omhoog | expliciete setup-acties (nieuwe baseline van de itemtelling) |
| `MpProgress.save_shop` + terugladen op willekeurige momenten | `save_load`-actie en vóór elk scherm |

## Controles (na elke stap)
- **Orakel**: eigen formules uit `merchant_gear.json` (prijzen, verkoop 50 %, tier-poort, klasse, inruil = zelfde vak en tier-1, tas 20 soorten en stapel 99, laatste wapen). De uitkomst (ok of geweigerd) en de hele toestand (klasse, level, goud, tas, uitrusting) moeten gelijk zijn aan het orakel; bij een weigering is niets gewijzigd. Goud verandert dus alleen met de exacte prijs.
- **Itemtelling**: bag + gear blijft gelijk, behalve de expliciete delta's (koop +1, koop met inruil 0, verkoop -1, setup-acties).
- **Geen onmogelijke toestand**: stapel 1..99, max 20 soorten, goud 0..999999, geldige vak-ids, geldige item-ids, gedragen stuk past in vak, klasse en level (en het vak bestaat voor de klasse), level 1..30.
- `can_equip` / `can_unequip` / `can_buy` / `can_sell` OK ⇔ de actie slaagt (en weigeringen hebben een reden); koop weigert een stuk dat al in bezit is (geen dubbele koop).
- **Save → load**: `save_shop` → `load_character` geeft dezelfde toestand; een tweede `save_shop` schrijft dezelfde bytes en dezelfde `load_all()`-dict. Na een schermactie zijn scherm en schijf gelijk.
- **Gate**: de eerste interact opent hooguit één paneel (winkel, personage, Colosseum, dungeon). Een tweede interact op een open circuit- (`O`) of moduspaneel (`P`) sluit het via `close_picker` (TEMPORARY ASSUMPTION in `scripts/mp/archive_gate.gd`: 1 -> 0, bitmasker `----`); het orakel voorspelt die MCOP-bitmasker en de soak eist gelijkheid. Staat de winkel of het personagescherm al open, dan laat die tweede interact de bitmasker staan. Het vaste stapje zet de speler bij de merchant met lege uid en, apart, met lege klasse: `open_merchant` weigert, de bitmasker blijft `----` (`gate:shop_refused`), en de lobbyrij gaat daarna terug. Alleen als precies één doel binnen bereik is (marge 1 px) wordt ook gecontroleerd dat dat doel opent (poort, Colosseum, merchant) of dat bij niets/archivaris niets opent. Sinds #671 (nearest-wins, base `7713dbb5` en later) wordt ook in de overlap-zone (Colosseum-bord/archivaris liggen 68 px uit elkaar) gecontroleerd dat het dichtstbijzijnde doel wint, met eigen afstandsberekening en 1 px marge tegen bereikgrenzen en bijna-gelijkspel. Bij exact gelijke afstand wint de productievolgorde (eerste in `INTERACT_TARGETS`); de soak controleert dat als de walk een gelijkspel produceert, én eenmalig via `interact_target` op het meetkundige midden (318, 90; colo vóór archivaris). Dat midden ligt in het bureau en is niet begaanbaar; `--mpgateinteracttest` dekt dezelfde tie-regel systematisch.
- **Dekking**: elke actie, geslaagd én geweigerd, koop met inruil, 20 soorten, stapel 99, een gedragen stuk op 99 en `gate:shop_refused` komen voor; anders faalt de suite.
- **Log**: de suite telt geen engine-fouten zelf (geen hook in 4.3). `run_suite.sh` faalt op `SCRIPT ERROR`; de runs hieronder zijn daarnaast gecontroleerd op `ERROR:`-regels in de log (0).

## Bekende bugs
`KNOWN_BUGS` (const bovenin de suite, `{tag: [seed, ...]}`) laat de suite voor precies dat geval groen, met een `KNOWN`-regel in de log. Een vermelding mag alleen mét een issue- of PR-link én een reden; nooit stil overslaan. Nu leeg: de soak vond geen bug.

## Mutatie-controle (lokaal, niet gecommit)
De soak is rood gegaan op: verkoopgoud +1 (`sell`), de oude eerste-in-bereik-volgorde van `interact_target` (nearest-wins weg), het 8d-gat opnieuw (stapelcheck uit `_bag_can_take`: unequip bij stapel 99 verliest een item) en `save_shop` dat een vak leegt. Daarna teruggezet.

## Runtime
~34 s binnen de suite (~39 s met opstart) op Godot 4.3 headless; de run is deterministisch (zelfde dekkingstelling bij elke run).

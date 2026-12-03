# MP-split fase 11 PR A: merchant-kern (regels, data, opslag)

Branch `mp-split/11a-merchant-core` vanaf `feature/mp-split` @ 05a1b767 (los van #636). Geen UI, geen netwerk.
Plan: `/workspace/mp_split/NEXT_ITEM_PROPOSAL_2.md` (Forge GO 2026-12-03 10:34, Europe/Amsterdam, zonder de mp_class_data-stap).

## Wat er in zit
- **Data** `data/mp/merchant_gear.json` (bron per sectie in het bestand):
  - 48 items T2-T5: 5 wapenlijnen × 4, zwaar schild/helm/harnas × 4, middel helm/harnas × 4, licht helm/harnas × 4.
  - Stats uit P3 §3.2/3.3 (D15). Ids en Engelse namen uit `assets/ui/icons/mp/MAPPING_mp.csv` (RPG ART).
  - Zelfde schema als `startwapens.json`; T1 staat daar en wordt niet herhaald.
  - Prijstabel P4 §8.2 (D16, keuze 1a: schild 50%; keuze 3a: één tabel voor alle modi).
  - Verkoop P4 §8.3 (keuze 2a): `max(1, int(prijs/2))`; T1, uitgerust en het laatste wapen niet verkoopbaar; inruil tier t-1.
- **Regels** `scripts/mp/mp_merchant_rules.gd` (`MpMerchantRules`, puur op een `MpCharacter`):
  - `offer(klasse, level)`: alleen eigen klassewapens en klasse-harnas, alleen open tiers (T2 lv 9, T3 14, T4 20, T5 25). Geen drankjes (D11, P4 5b).
  - `price`, `sell_price`.
  - `buy(c, id, trade_in)`: weigert zonder iets te wijzigen bij te weinig goud, volle tas (21e soort), tier boven level, andere klasse, of al in bezit (dubbele koop = idempotent).
  - `sell(c, id)` en `equip(c, id)`: het oude stuk gaat terug in de tas.
  - `load_character(slot)`: het personage voor de merchant, met de volledige opgeslagen uitrusting, gecontroleerd op klasse en tier.
  - Goud nooit negatief; uitgeruste stukken tellen niet mee voor de tas (P4 §8.1-aanname).
- **Opslag** `scripts/mp/mp_progress.gd`:
  - Optionele sleutel `equip` {vak: id}, alleen na `save_shop(uid, c)` (goud/tas/equip; level/exp/best_floor/colo_best/grants blijven).
  - `empty_record()` ongewijzigd. Oude saves zonder `equip` gedragen zich als voorheen (`with_progress` zet dan geen `equip`).
  - Bundels (`apply`) houden `equip`. Corrupt bestand: niet schrijven.
- **Suite** `--mpmerchanttest` (`scripts/tests/mp_merchant_tests.gd`), alleen in `scripts/game_state.gd` (rij midden in de lijst, niet aan het eind, om een conflict met #636 te vermijden). Geen CI-matrix.

## Interpretaties (TEMPORARY ASSUMPTION, voor Forge)
- **Inruil van een uitgerust stuk:** P4 zegt "uitgerust niet verkoopbaar" en "inruil t-1 in dezelfde stap". Is het t-1-stuk uitgerust, dan komt het nieuwe stuk in hetzelfde vak en wordt het oude verkocht. Zo blijft er altijd een wapen in de hand. Losse verkoop van een uitgerust stuk blijft geweigerd.
- **"Dubbele koop idempotent" (P4 §8.5 e):** een stuk dat je al hebt (tas of uitgerust) koop je niet nog eens (`owned`, geen afschrijving).
- **Wat over de lijn gaat:** `with_progress` (en dus de stat-sleutel in HELLO) neemt per vak alleen een id dat de host accepteert (`MpClassData.gear_allowed`); anders het startstuk. Een gast stuurt dus nooit een sleutel die de host afkeurt (die zou hem op lv 1 zetten). Zolang de host alleen T1 kent, gaat T2-T5 als T1 over de lijn.

## Open punten
1. **COMBAT moet de overgenomen D15/D16-data nog controleren** (`merchant_gear.json`: stats P3 §3.2/3.3, prijzen en verkoop P4 §8.2/8.3). De suite vergelijkt met een onafhankelijke kopie van dezelfde tabellen, maar dat vervangt de controle niet.
2. **De host accepteert nog geen T2-T5.** `scripts/mp/mp_class_data.gd` is niet aangeraakt.
   - Waarom: de fixture in `scripts/tests/mp_party_tests.gd:89` (`{"lv": 30, "eq": ["mp_warrior_wapen_t2"]}` = ongeldig) zou anders falen.
   - Die fixture wacht op Dennis' ja (bijvoorbeeld naar een id dat nooit bestaat, `mp_warrior_wapen_t9`).
   - Tot dan: gekochte T2-T5 is lokaal opgeslagen maar telt niet in de run.
3. **T1-harnasnamen verschillen tussen `MAPPING_mp.csv` en `startwapens.json`** (voor COMBAT/ART):
   - csv: Recruit Plate / Hood (middel) / Jerkin / Cowl (licht);
   - data: Recruit Armor / Cap / Jacket / Hood.
   - T2-T5 volgen de csv. T1 is niet hernoemd (gemergde data).
4. **Na PR A:**
   - PR B (merchant-scherm in de Archive Gate, `archive_gate.gd` `interact()`).
   - Optioneel PR C (stat-sleutel verversen in de lobby, raakt lan_lobby/net_codec; pas na #636).

## Niet aangeraakt
mp_class_data.gd, bestaande tests (ook mp_party_tests.gd), tests.yml/workflows, online_hal/lan_lobby/net_codec/net_protocol, startwapens.json, COMBAT-bestanden (battle.gd, som_arena, dls.json, colosseum-stub, balans), art, game_data.gd, som_data.gd, debug_autotest.gd, AGENTS.md. Solo: geen wijziging (alleen user://mp/progress.json, en alleen na save_shop).

## Suite
```bash
.github/scripts/run_suite.sh mpmerchanttest
```

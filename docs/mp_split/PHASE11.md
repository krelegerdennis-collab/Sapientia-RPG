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

## Interpretaties (TEMPORARY ASSUMPTION, voor Forge) — stand PR A; zie PR B hieronder
- **Inruil van een uitgerust stuk:** P4 zegt "uitgerust niet verkoopbaar" en "inruil t-1 in dezelfde stap". Is het t-1-stuk uitgerust, dan komt het nieuwe stuk in hetzelfde vak en wordt het oude verkocht. Zo blijft er altijd een wapen in de hand. Losse verkoop van een uitgerust stuk blijft geweigerd.
- **"Dubbele koop idempotent" (P4 §8.5 e):** een stuk dat je al hebt (tas of uitgerust) koop je niet nog eens (`owned`, geen afschrijving).
- **Wat over de lijn gaat:** `with_progress` (en dus de stat-sleutel in HELLO) neemt per vak alleen een id dat de host accepteert (`MpClassData.gear_allowed`); anders het startstuk. Een gast stuurt dus nooit een sleutel die de host afkeurt (die zou hem op lv 1 zetten). Sinds de follow-up (#640, "Fase 11 PR B" hieronder) kent de host ook T2-T5 van de juiste klasse en tier ≤ level: gekochte T2-T5 gaat dus echt mee over de lijn; alleen wat de host weigert valt terug op het startstuk.

## Open punten
1. **COMBAT moet de overgenomen D15/D16-data nog controleren** (`merchant_gear.json`: stats P3 §3.2/3.3, prijzen en verkoop P4 §8.2/8.3). De suite vergelijkt met een onafhankelijke kopie van dezelfde tabellen, maar dat vervangt de controle niet.
2. ~~**De host accepteert nog geen T2-T5.** `scripts/mp/mp_class_data.gd` is niet aangeraakt.
   - Waarom: de fixture in `scripts/tests/mp_party_tests.gd:89` (`{"lv": 30, "eq": ["mp_warrior_wapen_t2"]}` = ongeldig) zou anders falen.
   - Die fixture wacht op Dennis' ja (bijvoorbeeld naar een id dat nooit bestaat, `mp_warrior_wapen_t9`).
   - Tot dan: gekochte T2-T5 is lokaal opgeslagen maar telt niet in de run.~~ Opgelost in PR B (hieronder): `scripts/mp/mp_class_data.gd` accepteert T2-T5.
3. ~~**T1-harnasnamen verschillen tussen `MAPPING_mp.csv` en `startwapens.json`** (voor COMBAT/ART):
   - csv: Recruit Plate / Hood (middel) / Jerkin / Cowl (licht);
   - data: Recruit Armor / Cap / Jacket / Hood.
   - T2-T5 volgen de csv. T1 is niet hernoemd (gemergde data).~~ Opgelost in PR B: startwapens.json gaat voor.
4. **Na PR A:**
   - PR B (merchant-scherm in de Archive Gate, `archive_gate.gd` `interact()`).
   - Optioneel PR C (stat-sleutel verversen in de lobby, raakt lan_lobby/net_codec; pas na #636).

## Niet aangeraakt
bestaande tests (ook mp_party_tests.gd; mp_class_data.gd was in PR A nog niet aangeraakt, de follow-up #640 wijzigde het wel), tests.yml/workflows, online_hal/lan_lobby/net_codec/net_protocol, startwapens.json, COMBAT-bestanden (battle.gd, som_arena, dls.json, colosseum-stub, balans), art, game_data.gd, som_data.gd, debug_autotest.gd, AGENTS.md. Solo: geen wijziging (alleen user://mp/progress.json, en alleen na save_shop).

## Suite
```bash
.github/scripts/run_suite.sh mpmerchanttest
```

---

# Fase 11 PR B: merchant-vervolg (namen, host accepteert T2-T5, review-nits #637)

Branch `mp-split/11b-merchant-followup` vanaf `feature/mp-split` @ d0c0a7f8 (#637 f2723350 + #636). Volgorde van Forge (2026-12-03).
Raakt geen bestand van #639 (archive_gate, online_hal, net_*, lan_lobby, mp_p7_gate_tests, PHASE12.md, game_state.gd).

## Besluiten
- **Namen (COMBAT 2026-12-03):** `startwapens.json` gaat voor. De 16 harnasnamen T2-T5 in `merchant_gear.json` heten nu
  `<Gate|Rune|Glitch|Seal> Armor` (zwaar harnas), `Cap` (middel helm), `Jacket` (middel harnas), `Hood` (licht helm),
  i.p.v. Plate/Hood/Jerkin/Cowl. Alleen namen; stats, prijzen en ids ongewijzigd.
  De csv-check in mpmerchanttest vergelijkt nu: tier-voorvoegsel uit `MAPPING_mp.csv` + de T1-naam uit `startwapens.json`.
  De kolom `proposed_name_en` in de csv is voor deze 16 stukken dus verouderd (RPG ART; csv niet aangeraakt).
- **Fixture mp_party_tests.gd:89 (Dennis' ja, kaart t1317s8245, 2026-12-03 11:05):** alleen het ongeldige-wapen-voorbeeld
  `mp_warrior_wapen_t2` → `mp_warrior_wapen_t9` (blijft een id dat niet bestaat). Verder niets in dat bestand.

## Wat er in zit
- **`scripts/mp/mp_class_data.gd`:** leest naast `startwapens.json` (T1) ook `merchant_gear.json` (T2-T5), zelfde schema,
  tier 2-5, stats ≥ 0, geen T1-id dubbel. Alles of niets: klopt het bestand niet (of ontbreekt het), dan alleen T1 met een
  waarschuwing (`shop_error()`), de rest van de klasse-data laadt gewoon. `load_from(..., shop_doc = {})` is optioneel;
  bestaande aanroepen met drie argumenten = alleen T1 (oud gedrag).
  - `has_gear`/`gear`/`gear_allowed` kennen nu T1-T5; nieuw `has_start_gear` = alleen T1.
  - Gevolg: `MpStatKey.sanitize` (host) accepteert geldige T2-T5 van de juiste klasse met tier ≤ level;
    `MpPartyBuilder.build_hero` en `Equipment.item` tellen de stats mee in de run.
- **`scripts/mp/mp_merchant_rules.gd`:** T1-herkenning via `has_start_gear` (de dubbel-id-check mag T2-T5 nu niet meer
  afkeuren); commentaar `buy`: "al in bezit: weigert met R_OWNED".
- **Stat-sleutel over de lijn:** `MpProgress.wire_equip` filtert al op `gear_allowed`; doordat de host T2-T5 nu kent gaat
  gekochte gear mee in HELLO (`coop_lobby_screen.online_packet` → `with_progress` → `stat_key`). Geen wijziging in
  net_codec/lan_lobby (die zijn van #639).
- **`scripts/mp/mp_progress.gd`:**
  - `save_shop` controleert per vak ook vak, klasse en tier ≤ level (`_clean_equip_for`, review #637); wat niet past wordt
    niet opgeslagen (bij gebruik: startstuk). Lezen van oude/corrupte saves blijft alleen vormcontrole.
  - `load_all` gebruikt `JSON.new().parse` i.p.v. `JSON.parse_string`: zie "Parse JSON failed" hieronder.
- **Suite mpmerchanttest** (eigen suite, geen nieuwe runner-rij): nieuwe checks voor namen, setprijzen Priest/Psytech,
  host accepteert T2-T5 (alle 64 aanbiedingen op lv 30, volle T5-set, tier-poort, stats in de host-held), host weigert
  andermans gear en t9/t6/t0/onbekende ids, save_shop met klasse/tier, gast → JSON → `NetCodec.normalize_profile` →
  `build_hero` ongeschonden, en MpClassData zonder/met kapotte merchant_gear.

## TEMPORARY ASSUMPTION (bevestigd door Forge 2026-12-03)
- **Inruil van een uitgerust t-1-stuk:** het nieuwe stuk komt direct in hetzelfde vak; het oude wordt verkocht.
  (Losse verkoop van een uitgerust stuk blijft geweigerd.)
- **Al in bezit = niet opnieuw kopen:** een stuk in de tas of uitgerust koop je niet nog eens (`R_OWNED`, geen afschrijving);
  dit voorkomt duplicatie.

## "Parse JSON failed" in de mpmerchanttest-log
- Bron: de eigen check "corrupt progress.json: save_shop schrijft niet" schrijft bewust `{kapot`; `MpProgress.load_all`
  las dat met `JSON.parse_string`, en de engine logt dan `ERROR: Parse JSON failed`. Gedrag was al goed (ok=false, niet
  schrijven), alleen de logregel was ruis. Dezelfde regel stond in mprewardtest (zelfde loader, eigen corrupt-check).
- Fix: `JSON.new().parse` (stil, zelfde uitkomst). De regel is weg uit beide logs.

## Open punten
1. Stat-sleutel verversen tijdens een lobby-sessie (na een aankoop terwijl je al verbonden bent) hoort bij het
   merchant-scherm (PR C, Archive Gate/lobby). Nu: de nieuwe uitrusting gaat mee bij de volgende HELLO.
2. `MAPPING_mp.csv` `proposed_name_en` voor de 16 harnasstukken bijwerken (RPG ART), zodat csv en data weer gelijk zijn.
3. COMBAT: de T2-T5-stats tellen nu echt mee in MP-runs (balans was al D15; wel even kijken in een run).

## Niet aangeraakt
Bestaande tests behalve mp_party_tests.gd:89, tests.yml/.github, debug_autotest.gd, game_data.gd, som_data.gd, battle.gd,
COMBAT-bestanden, art, startwapens.json, MAPPING_mp.csv, alle bestanden van #639. Solo ongewijzigd.

## Suites
mpmerchanttest, mppartytest, mpsolobaselinetest, mpp7gatetest, mprewardtest, mpcoloruntest, mpcolosseumtest,
mpdungeonmodetest, nettest, coope2etest, onlinelobbytest, autotest (Godot 4.3).

---

# Fase 11: merchant-scherm in de Archive Gate (de winkel zelf)

Branch `mp-split/11-merchant-shop` vanaf `feature/mp-split` @ cad330b6 (incl. #650). **Dit is de winkel uit "Open punten 4" van PR A**
(de "PR B" van PR A; de later gemergde "Fase 11 PR B" hierboven was het follow-upwerk). De **verversing van de stat-sleutel van een gast
midden in de lobby blijft PR C** (raakt HELLO/ROSTER-protocol); hier alleen de eigen host-rij.

## Wat er in zit
- `scripts/mp/mp_merchant_screen.gd` (touch-first, Engels, extends `menu_screen.gd`): tabs **Buy | Sell | Equip**, goud + level in de kop,
  detailvak (naam, tier + vak + stats, koop-/verkoopprijs). Alle regels via `MpMerchantRules`, opslag via `MpProgress.save_shop`
  (meteen na elke geslaagde actie; opslaan mislukt = foutmelding en het personage terug van schijf).
- **Hogere tiers zichtbaar met slot-icoon + level, niet te koop** (`Lv 9/14/20/25`; tik = "Unlocks at level N."). Kopregels per tier.
- **Inruil alleen via de eigen knop** ("Trade in <oud stuk>  <netto>g" onder het nieuwe stuk), nooit automatisch; een gewone koop gaat in de tas.
  Een gekocht stuk moet daarna op het Equip-tabblad uitgerust worden (regels van PR A).
- `scripts/mp/archive_gate.gd`: `interact()` bij de merchant opent het scherm **direct** (geen gesprek). Lopen staat stil, touch is voor het scherm,
  het scherm sluit bij start/lobby-weg. Archivaris blijft dicht ("The archivist has nothing for you yet.").
  Zonder eigen personage in de lobby (uid/klasse) blijft de oude melding "The merchant isn't open yet." staan.
- **Host-rij**: na een opslag zet de host de eigen roster-stat bij (`LanLobby.set_host_stat`, gesaneerd met `MpStatKey.sanitize` zoals bij HELLO)
  en stuurt ROSTER opnieuw, alleen bij een wijziging (kopen alleen in de tas verandert de stat-sleutel niet; uitrusten wel).
  **Een gast ververst hier nog niet** (dat deed PR C: zie "Fase 12 PR C" onderaan; oorspronkelijk: pas bij de volgende HELLO).
- `scripts/mp/mp_item_icons.gd`: 16px-iconen uit `assets/ui/icons/mp/` (los van `ItemIcons`/`MAPPING.csv`; solo ongemoeid).
  **32px-detailiconen** (fase 13): echte art in `assets/ui/icons/mp32/<id>.png` (60 stuks, RPG ART). Ontbreekt een
  bestand, dan fallback 16px 2x nearest. Optioneel kader `assets/ui/mp_hub/merchant_detail_frame.png` (16x16, 9-slice 3).
- `assets/ui/icons/mp/MAPPING_mp.csv`: de bijgewerkte versie van RPG ART (via Forge, `art/p7_hub_ahead/uitvoer/`) **ongewijzigd** overgenomen; alleen
  `proposed_name_en` van de 16 harnasstukken verschilt (nu Armor/Cap/Jacket/Hood, gelijk aan `merchant_gear.json`/`startwapens.json`; was Plate/Hood/Jerkin/Cowl).
  Namen blijven een voorstel tot Dennis bevestigt; er is geen code of data door veranderd (alleen die csv, geen PNG's).
- Suite **`--mpmerchantshoptest`** (`scripts/tests/mp_merchant_shop_tests.gd`, runner-only, één rij in `game_state.gd`, geen CI-matrix).

## Besluiten (Dennis 2026-12-01, `BESLUITEN_P4_P5.txt`; Forge 2026-12-03)
P4 1a (P3-prijzen, schild 50%), 2a (50% verkoop + inruilknop), 3a (één prijstabel), 4a (alleen Archive Gate), 5b (geen drankjes in v1).
`merchant_gear.json` en de regels codeerden dit al; niets daaraan gewijzigd.

## Niet aangeraakt
`mp_merchant_rules.gd`, `mp_progress.gd`, `merchant_gear.json`, solo-winkel (`shop_screen.gd`, `ShopData`, `npc.gd`, `ItemIcons`, `MAPPING.csv`),
bestaande tests, tests.yml/.github, `coop_playtest*`, game_data.gd, som_data.gd, debug_autotest.gd, battle.gd, COMBAT-balans, art, AGENTS.md, CHANGELOG.md.
`lan_lobby.gd`: alleen de nieuwe methode `set_host_stat` (geen protocol-/codec-wijziging).

## Open punten
1. ~~PR C: stat-sleutel van een gast verversen tijdens de lobby~~ opgelost in PR C (zie onder).
2. ART 32px-iconen + kader: overgenomen in fase 13 (PR merchant-icons32); 16px-lijsticonen blijven. (Het csv-punt uit de follow-up, `proposed_name_en` van de 16 harnasstukken, is met de overgenomen csv opgelost.)
3. Een gekocht stuk gaat in de tas en moet apart worden uitgerust (Equip-tab); eventueel later "Buy & equip".
4. `mpmerchantshoptest` staat nog niet in tests.yml/AGENTS.md (Dennis' ja nodig).

## Suite
```bash
.github/scripts/run_suite.sh mpmerchantshoptest
```

## Fase 12 PR C: gast-stat-refresh midden in de lobby (zonder rejoin)
**Doel:** koopt of rust een gast uit in de Archive Gate, dan zien de host en de andere gasten dat meteen in de roster (en dus de party-opbouw bij Start).
**Geen protocolbreuk, `VERSION_ONLINE` blijft 2, geen nieuw pakket of veld:**
- De gast stuurt zijn nieuwe stat-sleutel in het **bestaande HELLO-pakket** (zelfde `Codec.hello_body`, zelfde sleutels als de eerste HELLO) naar de host
  (`LanLobby.refresh_own_stat`, alleen als gast met een stoel in een online-v2-lobby, alleen bij een echte wijziging).
- De host herkent een HELLO van een peer die al een stoel heeft (`_on_hello_v2` -> `_on_stat_refresh`). Hij accepteert alleen: geldige HELLO
  (`Codec.read_hello_v2`), zelfde uid en klasse als de stoel, `stat` aanwezig; de stat wordt gesaneerd met `MpStatKey` (zoals bij de eerste HELLO).
  Naam, klasse, look, caps en stoel veranderen nooit. Daarna ROSTER opnieuw (alleen bij een wijziging); gasten kennen de stat per rij al sinds fase 5.
  Slechte of vreemde HELLO's worden stil genegeerd (geen REFUSE, geen kick). Een emmer per peer (burst 6, daarna 2/s) begrenst de ROSTER-uitlokking.
- **Waarom compatibel:** een host van vóór PR C had dezelfde vroege `return` voor een HELLO van een peer met stoel (sinds de v2-introductie, #419) en negeert
  de herhaling dus stil; een oude gast stuurt nooit een tweede HELLO. Nieuwe gast + oude host = geen verversing (zoals voorheen), geen fout.
  Geen codec-, kind- of versiewijziging; `mp_p7_nits`/`protocolv2`/`relay`/`net` suites ongemoeid.
- `archive_gate.gd`: `_on_merchant_saved` kiest per rol (host: `set_host_stat`, gast: `refresh_own_stat`).
- Merchant-scherm: een Buy-rij is nu ook grijs bij te weinig goud (of volle tas); tikken geeft nog steeds de reden. Dubbeltik-tests voor Buy/Trade in/Sell.
- Suite **`--mpgueststatrefreshtest`** (`scripts/tests/mp_guest_stat_refresh_tests.gd`, runner-only, één rij in `game_state.gd`): wire-vorm, host-regels
  (spoof, klasse, kapotte look, sanering, emmer), echte relay met host + 2 gasten. `mpmerchantshoptest` is bijgewerkt (gast ververst nu wel).
**Open:** een gast met een host van vóór PR C ververst niet (host moet dezelfde build hebben); beide suites staan nog niet in tests.yml/AGENTS.md.

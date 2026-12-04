# MP-split fase 8: MP-personagescherm (stats, uitrusting, tas)

Branch `mp-split/8-character-screen` vanaf `feature/mp-split` @ 64024a77. Plan: `/workspace/mp_split/PLAN.md` §7 ("Character
(stats/gear/bag) opens through the menu button, not a board") + rij 8. Geen protocolwijziging (VERSION_ONLINE blijft 2).

## Wat er in zit
- `scripts/mp/mp_character_sheet.gd` (puur model): stat-regels, EXP-tekst, uitrustingsrijen per vak, tasregels.
  Geen eigen getallen: stats = wat de run bouwt (`MpPartyBuilder.build_hero` uit de stat-sleutel = P2/P3-tabel + gear uit
  `startwapens.json` en `merchant_gear.json`); EXP = `GameData.exp_for_level`; tasgrens = `MpCharacter.BAG_MAX_KINDS` (20).
- `scripts/mp/mp_character_screen.gd` (scherm, `extends menu_screen.gd` zoals de merchant): tabs **Stats | Gear | Bag**.
  - Stats: klasse + rol, level, EXP, goud, HP/MP/ATK/DEF/MAG/MDEF/AGI (met gear-bonus tussen haakjes).
  - Gear: per vak dat de klasse gebruikt het gedragen stuk (grijs, "worn") + elk eigen stuk uit de tas dat de klasse mag dragen.
    Uitrusten loopt via `MpMerchantRules.equip` (zelfde klasse- en tier-poort; het oude stuk gaat terug in de tas, dus T1 <-> T2-T5
    wisselt vrij) en slaat meteen op via `MpProgress.save_shop` (`equip`-sleutel). Niet-bezeten tiers staan er niet en zijn niet uit
    te rusten. Opslagfout: melding + personage terug van schijf (zoals de merchant). Signaal `saved(uid)`.
  - Bag: "Bag n / 20 kinds", een rij per soort met aantal; tikken op gear legt uit dat je het op Gear uitrust.
- `scripts/mp/archive_gate.gd`: klein haakje. Knop **Menu** in de HUD (rechtsboven, onder de knoppenrij; 44x25 tikvlak) en de
  menu-actie (Esc/M/Tab) openen het scherm; alleen met een eigen personage in de lobby (zelfde voorwaarde als de merchant).
  Merchant, personagescherm en panelen sluiten elkaar uit; het scherm sluit met de lobby. `saved` hergebruikt `_on_merchant_saved`
  (host: roster-stat bij; gast: volgt de HELLO-verversing van PR C zodra #652 gemerged is).
- Suite `--mpcharscreentest` (`scripts/tests/mp_char_screen_tests.gd`), één dispatch-rij in `scripts/game_state.gd` (mid-lijst);
  de dubbele spatie in het dispatch-commentaar van `--sessionstopdraintest` (#657-nit) is in dezelfde commit weggehaald.

## TEMPORARY ASSUMPTION (UI-namen, voor Forge)
- Knop **"Menu"** (node `MenuButton`) opent het scherm **"Character"** (node `CharacterScreen`); er is nog geen ander menu-item.
- Tabnamen **Stats / Gear / Bag**, markering **(worn)**, **"Bag n / 20 kinds"**, **"(full)"**.
- Plek van de knop (rechtsboven onder de rij: er zit al een Leave/Ready/Start-rij) en de volgorde van de tabs.
- Bestandsnaam `mp_character_sheet.gd` en de namen `MpCharacterScreen`/`MpCharacterSheet` (preload, geen `class_name`).
- AGI-label (zoals de merchant), niet SPD (zoals solo).

## Art-wensen (niet gemaakt)
- Een eigen 16px-menu-icoon voor de Menu-knop (nu tekst), een 16px stat-icoonset (HP/MP/ATK/DEF/MAG/MDEF/AGI) en slot-iconen
  (wapen/schild/helm/harnas, 16px) voor lege vakken. Tot die er zijn: bestaande `assets/ui/icons/mp/` (16px) en categorie-iconen.

## Open punten
- De knoppen van de bestaande HUD-rij (Ready/Start/Leave, 18 hoog) zijn kleiner dan TOUCH_MIN; niet aangeraakt (andere fase).
- Een gast ziet een wijziging bij de host pas na de HELLO-verversing van #652.
- Verkopen/kopen blijft bij de merchant; hier alleen uitrusten.

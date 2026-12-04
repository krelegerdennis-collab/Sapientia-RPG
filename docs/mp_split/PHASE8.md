# MP-split fase 8: MP-personagescherm (stats, uitrusting, tas)

Branch `mp-split/8-character-screen` vanaf `feature/mp-split` @ 64024a77. Plan: `/workspace/mp_split/PLAN.md` §7 ("Character
(stats/gear/bag) opens through the menu button, not a board") + rij 8. Geen protocolwijziging (VERSION_ONLINE blijft 2).
Opmaak volgens de ART-SPEC (`/workspace/art_mp/charscreen/SPEC.md`, 384x216, mock `charscreen_mock_3x.png`).

## Wat er in zit
- `scripts/mp/mp_character_sheet.gd` (puur model): stat-regels, EXP-tekst, vakken per klasse, tasregels.
  Geen eigen getallen: stats = wat de run bouwt (`MpPartyBuilder.build_hero` uit de stat-sleutel = P2/P3-tabel + gear uit
  `startwapens.json` en `merchant_gear.json`); EXP = `GameData.exp_for_level`; tasgrens = `MpCharacter.BAG_MAX_KINDS` (20).
- `scripts/mp/mp_character_screen.gd` (scherm, `extends menu_screen.gd` zoals de merchant): één scherm op een vaste 384x216-stage,
  gecentreerd in het veilige gebied (pixel-perfect, dus ook portretveilig): kop (MP-naam, klasse, level, goud, "Bag n/20", **Back**-knop
  48x26), sectie **Stats** (Level, EXP, HP, MP, ATK, DEF, MAG, MDEF, AGI; gear-bonus tussen haakjes), sectie **Gear** (4 slots 28x28:
  Weapon, Helm, Armor, Shield), sectie **Bag** (5x4 cellen 26x26, max 20 soorten, x-aantal als badge) en een detailbalk met de **Equip**-knop
  (48x26). Slot of cel tikken toont het stuk (naam, tier, ATK/DEF, vergelijking met het gedragen stuk) en waarom iets niet kan.
  De getallen in Stats zijn altijd het huidige totaal (gedragen gear). Kiest u een tas-stuk, dan verschijnt naast de stats van dát
  vak een preview-delta = stat van het gekozen stuk minus stat van het gedragen stuk in hetzelfde vak, uit de item-data (geen eigen
  getallen). Een wapen toont dus alleen ATK, geen DEF/MDEF. Alle negen waarden staan in één vaste kolom (rechts uitgelijnd); de delta heeft een eigen kolom rechts daarvan, zodat de getallen niet verschuiven als de preview komt of weggaat. Het plusteken is getekend (ColorRect); het '+'-glyph van Dauwpixel op 8px
  met 1 px-schaduw leek op een minteken. Back heeft hetzelfde section-kader + gouden lijnen als Equip (geen kale tekst).
  Uitrusten loopt via `MpMerchantRules.equip` (zelfde klasse- en tier-poort; het oude stuk gaat terug in de tas, dus T1 <-> T2-T5
  wisselt vrij) en slaat meteen op via `MpProgress.save_shop` (`equip`-sleutel). Niet-bezeten tiers zijn niet uit te rusten. Opslagfout:
  melding + personage terug van schijf (zoals de merchant). Signaal `saved(uid)`.
- Art: de zeven ART-PNG's staan byte-identiek in `assets/ui/mp_char/` (paneel, sectie, 4 slot-sheets, tascel-sheet); `tools/handwerk.txt`
  kreeg de acht regels van ART append-only. Geen `.import`/`.uid` mee. Alleen bestaande 16px-iconen uit `assets/ui/icons/mp/` voor de stukken.
- `scripts/mp/archive_gate.gd`: klein haakje. Knop **Menu** in de HUD (rechtsboven onder de knoppenrij; 44x25 tikvlak) en de
  menu-actie (Esc/M/Tab) openen het scherm; alleen met een eigen personage in de lobby (zelfde voorwaarde als de merchant).
  Merchant, personagescherm en panelen sluiten elkaar uit; het scherm sluit met de lobby. `saved` hergebruikt `_on_merchant_saved`
  (host: roster-stat bij; gast: volgt de HELLO-verversing van PR C zodra #652 gemerged is).
- Suite `--mpcharscreentest` (`scripts/tests/mp_char_screen_tests.gd`), één dispatch-rij in `scripts/game_state.gd` (mid-lijst);
  de dubbele spatie in het dispatch-commentaar van `--sessionstopdraintest` (#657-nit) is in dezelfde commit weggehaald.

## TEMPORARY ASSUMPTION (UI-namen en keuzes, voor Forge)
1. Een leeg wapenslot toont voor elke klasse het generieke zwaard-silhouet (frame van `slot_weapon.png`).
2. Het schildslot is zichtbaar maar uitgeschakeld voor niet-krijgers (stabiele opmaak).
3. Echte stats komen uit `MpCharacter`/`MpClassData`, niet uit de placeholders van de mock; de naam is die van het MP-personage (geen story-namen, D1).
4. Knop **"Menu"** (node `MenuButton`) opent het scherm **"Character"** (node `CharacterScreen`); er is nog geen ander menu-item.
5. Kopteksten **Stats / Gear / Bag**, **Equip** en **Back**; label **"Bag n/20"**; plek van de Menu-knop (rechtsboven onder de rij).
6. AGI-label (zoals de merchant), niet SPD (zoals solo, en de mock); negen statrijen (de mock heeft er acht): extra MDEF en Level/EXP met echte waarden.
7. Bestandsnaam `mp_character_sheet.gd` en de namen `MpCharacterScreen`/`MpCharacterSheet` (preload, geen `class_name`).

## Touch
Back en Equip: 48x26, beide met zichtbaar section-kader (niet alleen tekst). Slots 28x28, tascellen 26x26 (>= TOUCH_MIN 25). Op 1280x720 is een cel 87 px, op een 411 dp-telefoon in portret
(schaal 411/216) ca. 49 dp. De suite controleert maten, posities en dat alles binnen de stage en het veilige gebied valt (landscape en portret).

## Art-wensen (niet gemaakt)
- Een 16px Menu-icoon voor de HUD-knop (nu tekst), 16px stat-iconen (HP/MP/ATK/DEF/MAG/MDEF/AGI), lege-vak-silhouetten per slot en per klasse
  (nu: generiek zwaard voor het lege wapenslot; helm/armor/shield tonen alleen een gevuld stuk of het slotframe), en echte item-iconen voor
  niet-uitrusting in de tas (nu de neutrale cel met aantal).

## Open punten
- De knoppen van de bestaande HUD-rij (Ready/Start/Leave, 18 hoog) zijn kleiner dan TOUCH_MIN; niet aangeraakt (andere fase).
- Een gast ziet een wijziging bij de host pas na de HELLO-verversing van #652.
- Verkopen/kopen blijft bij de merchant; hier alleen uitrusten.

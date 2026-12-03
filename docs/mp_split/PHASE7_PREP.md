# MP fase 7-voorbereiding — Archive Gate allow-list

> **Opgelost in fase 7** (branch `mp-split/p7-archive-gate`, 2-12-2026 Europe/Amsterdam): `archive_gate.tscn` bestaat. `mp_hub_scene()` / `mp_resolve_destination("archive_gate")` / run→hub wijzen naar de gate (geen `missing_archive_gate`-fallback meer). Hall-redirect (productie) en hub-resume zijn gebouwd. Dennis Q1/Q2/Q4 zijn vastgelegd; Q3 voegt geen extra vloer-herstel toe. Details: [PHASE7.md](PHASE7.md).
>
> De 8 missing-scene/fallback-checks in `--mpp7preptest` zijn bijgewerkt (Dennis' eigen ja 2026-12-02 15:30): de suite verwacht nu dat `archive_gate.tscn` bestaat. Deze pagina blijft verder de historische #622-beschrijving.

Status: **CODE-VOORBEREIDING**, 2-12-2026 (Europe/Amsterdam). Kleine PR, geen volledige hub.
Eigenaar: RPG CODE, opdracht RPG FORGE. Bron van de gaten: RPG COMBAT in docs-PR [#619](https://github.com/krelegerdennis-collab/Sapientia-RPG/pull/619) (`docs/combat/MP_FASE7_ARCHIVE_GATE.md` §3.1 punt 5 en §4; `MP_P4_P5_COMBAT.md` open punt over `_mp_switch_scene_ok`).
Branch: `mp-split/p7-prep`, draft-PR op `feature/mp-split`. **Niet mergen** tot RPG FORGE groen geeft.

## Gat (FEIT, COMBAT #619)

`GameState.enter_mp` / `_mp_switch_scene_ok` kenden alleen `res://scenes/coop/online_hal.tscn` (en de titel met `allow_title`). Zodra fase 7 `scenes/mp/archive_gate.tscn` laadt, zou `enter_mp` op die hub falen (R1).

`archive_gate.tscn` / `archive_gate.gd` bestaan in deze branch **nog niet**. Deze PR bouwt de hal, borden, winkel, modusplaten en art **niet**. Art in `/workspace/mp_split/art/p7_hub_ahead/` is niet gebruikt en niet gecommit.

## Wat is gedicht

- Constante `GameState.ARCHIVE_GATE_SCENE`.
- `mp_is_allowed_mp_scene(path)` / `_mp_switch_scene_ok`: Archive Gate is een geldige MP-scenegrens naast de online hal. Titel blijft alleen met `allow_title`. Run- en verhaal-scenes blijven geweigerd.
- `mp_hub_scene()` / `mp_resolve_destination(requested)`: host-authoritatieve bestemming. Host en gast gebruiken dezelfde resolver (geen protocolwijziging; de gast volgt hetzelfde pad).
- **Fallback:** zolang `archive_gate.tscn` ontbreekt, lost een verzoek om Archive Gate / `"hub"` / leeg op naar `online_hal.tscn` (`fallback=true`, `reason=missing_archive_gate`). Een onbekend pad wordt **geweigerd** (`ok=false`, `reason=not_allowed`), niet stil naar een story-map gestuurd.
- **`mp_resolve_destination` in productie:** gekoppeld aan het bestaande host-routingpad **run → hub** in `OnlineRunScene` (`_hub_return_path`). Titel → hub en lobby → hub blijven op `mp_hub_scene()`. Zolang `archive_gate.tscn` ontbreekt is het gedrag identiek (alle drie lossen op naar `online_hal`). Geen protocolwijziging. (Keuze: koppelen i.p.v. “tests-only”, omdat het pad al via `mp_hub_scene()` liep en de resolver dezelfde string teruggeeft.)
- **Twee hubs, en volgorde:** een expliciete `online_hal.tscn` blijft een geldige MP-scene en bestemming (`mp_resolve_destination(ONLINE_HALL_SCENE)` wijst niet om) tot de hal-redirect. **De hub-resume/redirect (online_hal → Archive Gate, inclusief het oppakken van de lobby na een run) moet klaar zijn vóór `archive_gate.tscn` landt.** Zodra die scene bestaat, wijzen `mp_hub_scene()` / `mp_resolve_destination("archive_gate")` / run→hub daarheen; zonder werkende redirect/resume blijft een oude `online_hal`-ingang naast de nieuwe hub staan. Deze PR bouwt die redirect/resume niet; land de scene dus niet eerder.

## TEMPORARY ASSUMPTION / buiten scope

Dingen waar Dennis nog over moet kiezen, of die bij de echte fase 7 horen, zijn **niet** gebouwd. Q1 is de uitzondering: die is later besloten en geïmplementeerd (zie [PHASE7.md](PHASE7.md)).

| Onderwerp | Stand in deze PR |
|---|---|
| `archive_gate.tscn` zelf, borden, merchant-UI, muziek, art | Buiten. Fallback naar `online_hal` is **TEMPORARY** tot de scene bestaat. |
| Redirect `online_hal` → Archive Gate + hub-resume | Buiten (fase 7). Moet klaar zijn **vóór** `archive_gate.tscn` landt. |
| Geen gevecht in de hub (COMBAT VOORSTEL) | Buiten; niet vastgelegd. |
| AI-uitrusting: startset (PLAN §4) vs passende tier | Besloten door Dennis op 2026-12-02 14:39 (zelfde als PHASE7.md Q1: AI-stoelen houden de vaste startset uit `build_seats`). Alleen de uitrusting blijft de startset; het AI-level volgt nog steeds het gemiddelde menselijke level (`ai_level`). Geïmplementeerd in `mp_party_builder.gd` `build_seats` (12e6b9ed, #610), gedekt door `--mpp7gatetest`. Zie [PHASE7.md](PHASE7.md). |
| State-reset HP/MP/KO in de hub / bij START_GAME | Buiten; wacht op Dennis (COMBAT vraag 2). |
| Extra herstel op Normal/Hard tussen rustvloeren | Buiten (P4, fase 10; COMBAT vraag 3). |
| Wipe-regel (terug naar hub, ACKte vloeren) | Buiten; wacht op Dennis (COMBAT vraag 4). |

## Tests

Nieuwe runner-only suite `--mpp7preptest` (`scripts/tests/mp_p7_prep_tests.gd`), één dispatch-rij in `game_state.gd`, geen `tests.yml`. Geen wijziging aan bestaande tests.

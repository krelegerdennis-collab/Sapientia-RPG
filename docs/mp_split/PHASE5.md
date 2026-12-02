# MP-split fase 5 — MP-personage + party (PLAN §4, §9 rij 5)

## Doel
- `MpCharacter` (`scripts/mp/mp_character.gd`): lv 1–30 (D4), goud 0, tas max 20 soorten (D7), EXP boven de cap vervalt (P2/D15), stat-sleutel `{lv, eq}`. Zonder opgeslagen uitrusting: P3-startset.
- `MpClassData` (`scripts/mp/mp_class_data.gd`): laadt en valideert de klasse-data van RPG COMBAT (P1/P2/P3, D15). Eén fout → niets geladen.
- `MpPartyBuilder` (`scripts/mp/mp_party_builder.gd`): held per stoel, deterministisch op elke peer, id `mp_s<stoel>` (R3), `base_hero` alleen als sprite-terugval (tot fase 9), naam = personage-naam. AI-stoelen: gemiddeld menselijk level + startset.
- Stat-sleutel in HELLO/ROSTER (`scripts/mp/mp_stat_key.gd`, `net_codec.gd`, `lan_lobby.gd`, `coop_lobby_screen.gd`): host valideert (lv 1..30, bestaand stuk, klasse mag het, tier ≤ level); ongeldig → lv 1 zonder gear.
- `online_run_scene.gd`: in MP vult de builder `GameState.mp.seats` (eigen held = `mp.player.party[0]`).
- `SomArena.member/hero` lezen in MP `mp.seats` (geen Dax/party[0]-terugval); `SeatController` neemt max_hp/max_mp en naam van de gebouwde held.
- `Equipment.item/is_equipment` kennen `mp_*`-gear (alleen MP; solo heeft geen `mp_`-ids).

## Data (`data/mp/`, bron RPG COMBAT `/workspace/mp_split/data/fase5/`, zoals doorgegeven door RPG FORGE)
| Bestand | Formaat |
|---|---|
| `statgroei.json` | `{<klasse>: {lv:[1..30], max_hp/max_mp/atk/def/mag/mdef/agi:[30 ints], spell_level:[30 ints], rol, basis, groei, …}}`, index = lv-1 |
| `klasse_skills.json` | `{<klasse>: [{id, naam, unlock_lv, kosten:{bron,waarde,…}, effect:{soort,…}, fx}]}` + `_`-sleutels |
| `startwapens.json` | `{items:[{id, naam, slot, tier, wie, atk/def/mag/mdef}], start_per_klasse:{<klasse>:{vak:id}}}` |
- Ongewijzigd gekopieerd, behalve in `klasse_skills.json` `effect.id_status` van de 9 nieuwe skills: ids zijn definitief gekozen door RPG CODE (zelfde slugs, conventie = Nederlandse snake_case zoals `wervelslag`/`genees`).
- `*_status`-velden (OPEN / TEMPORARY ASSUMPTION) worden niet aangevuld; `MpClassData.status_points()` somt ze op.
- FX: `res://assets/fx/skills/<skill_id>.png`; ontbreekt het bestand, dan `fx_path()` = "" (geen fout).
- UI-namen: Engelse `naam` uit de data; Besloten 02-12 (Dennis): Engelse skillnamen.

## Protocol
Stat-sleutel is een **additief** veld binnen `VERSION_ONLINE = 2` (geen bump naar 3): een bump breekt bestaande tests (`protocol_v2_tests.gd` "online VERSION is 2", `reward_ack_tests.gd` "online VERSION blijft 2"), en die mogen niet zonder Dennis' ja veranderen. Peers zonder fase 5 negeren het veld; ontbreekt het, dan bouwt de builder lv 1 zonder gear.

## Niet in deze fase
- Skills gebruiken in SomArena (fase 5b), live level-up/rewards (fase 6), level/uitrusting opslaan in MpStore (fase 6/8).
- Arena-ids blijven per stoel de `base_hero` (sprites/aanvallen); `member()` kiest bij dubbele klasse de eigen stoel. Volledig hernoemen naar `mp_s<n>` in alle SomData-lookups = 5b/5c.

## Suite
`--mppartytest` (`scripts/tests/mp_party_tests.gd`), alleen in `scripts/game_state.gd`, geen CI-matrix.
```bash
.github/scripts/run_suite.sh mppartytest
.github/scripts/run_suite.sh mpsolobaselinetest
```

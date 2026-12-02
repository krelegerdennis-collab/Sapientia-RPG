# MP-split fase 5b-1: klasse-skills host-side (regels, AI, tests)

Bron: `proposals/P5b_SPEC.md` (RPG COMBAT), alleen het 5b-1-deel. Besluiten zoals doorgegeven door RPG FORGE.
Niet in 5b-1 (dat is 5b-2): input-draad `BTN_CAST`/`cast_idx`, FX-puls naar gasten, HUD, Ring-bron, T12.

## Wat er is

| Onderdeel | Waar |
|---|---|
| `MpSkillRules` (pure statics): skill-lookup, `unlocked`, kosten, cooldown in ticks, doelregel, `spell_dict`, rol uit klasse, `spell_level`-orakel, `sync_hero` (delegeert naar fase 6), signatuur-tabel per klasse, FX-metadata | `scripts/mp/mp_skill_rules.gd` |
| `mp_cast(slot, skill_id, lock_idx := -1) -> String`: de enige host-ingang | `scripts/som/som_arena.gd` (blok onderaan) |
| `_mp_state[slot]` = `{meter_ticks, spell_cd, bulwark, ai_spell_cd, last_cast_tick}` (per stoel, O-1) | idem |
| `_tick_mp_skills()`: alleen vanuit `coop_host_step` | idem |
| `mp_party_slots()`: levende stoelen, oplopend (O-9) | idem |
| O-10 `_mp_target_for`: taunt → Bulwark → dichtstbijzijnde levende stoel (gelijk → laagste stoel), alleen in MP | idem, haak in `_target_for` |
| AI: `_mp_ai_cast(slot)` vanuit `_ai_virtual_inputs` (alleen MP), via dezelfde `mp_cast` | idem |
| Bulwark ×0,7 in `hit_member` en `hit_member_zone_dot` (alleen MP) | idem |
| `try_active_dodge(id, dir, free := false)`: `free` slaat alleen de stamina over (Evasive Shot) | idem |
| Signaturen per klasse in MP (`_sig_is`), `is_tank` per klasse (`_is_tank_id`) | `som_arena.gd`, `som_signature.gd` |
| `spell_level` in `DamageCalc.spell_base` (één regel) | `scripts/battle/damage_calc.gd:33` |
| Suite `--mpclassskilltest` (seed 20261020), één dispatch-regel + commentaar | `scripts/tests/mp_class_skill_tests.gd`, `scripts/game_state.gd` |

## Regels (integer ticks, 60 Hz)

- Spreuk: MP-kosten uit de data (4/8/15); **gedeelde** cooldown 60 ticks over alle spreuken van de stoel (O-4, TEMPORARY ASSUMPTION).
- Techniek: 0 extra cooldown; poort = volle meter (`meter_ticks` 60). Meter vult 1/tick, niet tijdens de slag-lock. Een techniek zet de meter op 0 en de slag-lock (`COOP_MIN_SWING_LOCK`).
- Geen doel / niemand gewond: niets betaald, geen cooldown, meter blijft (`TXT_NO_TARGET` / `TXT_NO_WOUNDED`).
- Geen MP-regen (O-7). Warrior/Archer hebben `max_mp` 0.
- Validatie: alive en niet geblokkeerd → skill in `hero.skills` én `unlock_lv ≤ level` (host vertrouwt de lijst niet) → poort → doel → betalen → toepassen.
- Doelregels zoals spec §6.1. O-5: vonkstoot/staafstoot/scherpschot cleaven via het bestaande slagpad (`_land`), schildstoot/overbelasting/pinpijl/ontwijkschot raken strikt één doel (dichtstbij in de slagzone).
- Shield Bash: `KIND_FINISHER` fill 22, knockback 2. Overload: fill ×1,5 = 33 (TEMPORARY ASSUMPTION). Geen Dax-mult op skills.
- Challenge: alle vijanden binnen 64 px, 240 ticks; bij een baas met `page_threat` ook `ThreatTable.taunt`.
- Bulwark: ×0,7 inkomend, 180 ticks, opnieuw = verversen, KO wist hem.
- Slow (Frost Snare, Pinning Arrow): `sig_slow` 90 (bestaand Orion-pad).
- Evasive Shot: na de treffer gratis dodge weg van het doel (13 ticks, 28 px, 15 i-frames, 0 stamina), dodge-cd 9.
- Group Heal: elke levende stoel binnen 96 px van de caster (TEMPORARY ASSUMPTION middelpunt).
- Priest-heals: `SpellRules.factor` krijgt de klasse-vertegenwoordiger `lotte` (×1,3 licht). Geen solo-koopmantoken in MP (`is_hero: false`).
- `spell_level`: tabel uit `statgroei.json`; formule alleen orakel. Zonder het veld is `spell_base` identiek (story-helden hebben het veld nooit).

## Signaturen per klasse (MP)

| Klasse | Hooks |
|---|---|
| warrior | Dax-knockback/stagger + Kael-aggro-lock |
| mage | Orion-slow |
| priest | Seren-heal |
| archer | Vesper-backstab |
| psytech | nieuw (stagger ×1,4 keten): **niet gebouwd** in 5b-1 |

Buiten MP is `_sig_is(id, story)` exact `id == story` (solo/Classic byte-gelijk).

## AI (spec §8)

Zelfde `mp_cast`, alleen `arena.rng`. Spreukritme 150 ticks per AI-stoel. Tank: Challenge als een niet-tank doelwit is, Bulwark bij telegraaf, Earthsplitter/Whirl Slash bij ≥ 2 in radius, anders Shield Bash. Heal: onder 0,4 Group Heal (≥ 2 gewonden binnen 96) → Major → Minor; daarna Staff Strike. Control: Frost Snare op telegraaf, Chain Lightning bij ≥ 2 binnen 160, anders Fireball/Spark met kans 0,5. Psytech: Thunderstorm bij ≥ 2, anders Lightning Flash/Spark met kans 0,5; technieken bij volle meter als de keten geen vervolg wil. Archer: Evasive Shot bij telegraaf, anders rond-doel/enkel.

## T1: tickpad (bewezen in de suite)

Op een online host draait per frame **zowel** `SomArena._process → advance → sim_step` **als** `ActionCoopSession._host_frame → coop_host_step` (5 frames: sim_tick +5 én coop-ticks +5). De MP-skillstate hangt alleen aan `coop_host_step`, dus telt per frame exact 1 af. **Bestaand, niet opgelost:** vijand-AI, zones, roots, stamina e.d. lopen in beide paden en tikken op de host dus waarschijnlijk 2× per frame. Open punt voor Forge.

## FX-metadata (ART #612)

Sheets in `assets/fx/skills/` (24 stuks; `uitdaging.png` ontbreekt bewust → `fx_path("uitdaging") == ""`). Standaard 4 frames, `vonk` 5 (160 px → 32 px per frame; de rest 48). Spiegelen (`flip_h`) op kijkrichting alleen voor vonkstoot, schildstoot, scherpschot, ontwijkschot. Alleen metadata + checks; het afspelen hoort bij 5b-2.

## Afwijkingen van de spec

1. `hero["spells"]` wordt **niet** gevuld (I6-1 zegt van wel): dat zou de Ring veranderen (D-2/5b-2). De AI leest `MpSkillRules.unlocked_ids` over `skills`.
2. Effecten vallen direct op de host-tick in `mp_cast`, niet op het animatie-hitframe (FX/animatie = 5b-2). Deterministisch en testbaar.
3. Taunt gebruikt een eigen sleutel `mp_taunt = {slot, until}` in MP-ticks, niet `sig_aggro` met `sim_tick` (T7 in de spec). Reden: `sim_tick` loopt niet in `coop_host_step` en `aggro_target` hangt aan `SomSignatureData.is_active()`. O-10 leest `mp_taunt` als eerste.
4. Wapenmeter (D-3 open): `meter_ticks` is een aparte poort voor technieken per stoel; gewone slagen van gasten zijn niet veranderd.
5. Single-target-technieken (nieuwe vier) krijgen geen backstab (alleen het `_land`-pad heeft backstab).
6. `_mp_role` staat in `MpSkillRules.role_of_hero`, niet in `seat_controller.gd` (bestaand bestand onaangeroerd).

## Open punten

- Forge: dubbel tickpad op de online host (T1-bevinding).
- Forge/COMBAT: psytech-signatuur (stagger ×1,4 keten) nog niet gebouwd.
- Seren-heal in MP zoekt nog in `GameState.party` (alleen de eigen held); MP-stoelen als doel = later.
- Dubbele klasse in één run: arena-actor-id's botsen (bestaand, R3); `_mp_state` is per stoel en heeft er geen last van.
- Dennis: D-1 (NL-namen), D-2 (Ring of snelknoppen), D-3 (wapenmeter gasten): niet beslist, gedrag ongewijzigd.

## Review #611 (aparte commit)

`online_run_scene.gd`: de host negeerde de status van `MpProgress.apply` voor de eigen stoel. Nu `mp_apply_local`: `save_failed` → `push_warning` en de bundel blijft in een statische wachtrij (`mp_local_pending`), opnieuw geprobeerd bij de volgende uitbetaling en aan het eind van de run, met dezelfde grant_key (idempotent). `rejected` → warning en vervalt. De eigen stoel stuurt geen ACK. Checks in `--mpclassskilltest`.

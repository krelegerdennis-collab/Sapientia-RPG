# MP-split fase 6 — beloningen (PLAN §5, §6, §9 rij 6; D8, D9, D15, D16)

## Doel
- **Regels** (`scripts/mp/mp_reward_rules.gd`, puur): P8-budget per verdieping (D15) exact als `proposals/bijlagen/p8_curve.py`
  (alle 160 vloerbudgetten = `p8_voorstel.csv`, getest), MP-eff per modus, baasvloeren, verdeling per kill
  (gewone vloer gelijk per kill; baasvloer 40% baas / 60% troep), goud = budget × 1,0 (70% kills, 30% "kisten"),
  modusplafond EXP Easy lv 10 / Normal lv 20 / Hard lv 30 (erboven 0 EXP, goud loopt door), cap 30.
- **Live level-up** (`scripts/mp/mp_level.gd`, D8): EXP op de stoel-held tijdens de run; nieuw level → stats opnieuw uit
  `MpClassData.stats_at` (P2 §3.5, geen growth-ints), max_hp/max_mp stijgen met het verschil, hp/mp mee, KO blijft 0;
  skills en spell_level van het nieuwe level.
- **Run-ledger** (`scripts/mp/mp_run_ledger.gd`, `MpSession.ledger[seat]`): alleen de host schrijft. Een kill in MP gaat
  naar het ledger van elke stoel (volle EXP en goud per held, P8), drops per stoel; nooit naar GameState/story-goud.
  Gasten kennen zelf niets toe (`SomArena._defeat_enemy`: alleen `coop_sim_host`).
- **Bundel + ACK per geclearde vloer** (D9): bij "omhoog" en bij het run-einde (`uitgang`/klaar) bouwt de host per
  menselijke stoel een bundel uit het ledger. Eigen stoel → direct `MpProgress.apply`; gasten → `LanLobby.send_mp_reward`
  (zelfde REWARD_BUNDLE/REWARD_ACK/pending als `send_reward`, met een optioneel `mp`-veld). De gast past toe, schrijft,
  en ACKt pas daarna. Idempotent: `grant_key` in `applied_grants` (max 64 per personage) → resend = duplicate, 0 extra, wel ACK.
- **Opslag** (`scripts/mp/mp_progress.gd`): `user://mp/progress.json` per uid: level, exp, gold, bag (≤ 20 soorten),
  `best_floor[mode]`, `colo_best[mode]`, `applied_grants`. Apart van `characters.json`, omdat het OnlineProfile-slotschema
  precies 8 sleutels toestaat; dat schema blijft ongewijzigd. Atomisch via de MpStore-schrijfweg; `MpStore._pad_ok`
  staat alleen `progress.json(.tmp)` extra toe. Corrupt bestand → niet overschrijven (`save_failed`, geen ACK).
- **Roster**: `online_packet` leest de voortgang mee, dus de stat-sleutel draagt het opgeslagen level (en `cb`).
- **Levels naar de gasten**: snapshot draagt al max_hp; bij elke vloerwissel zit `mp_lv` {stoel: [lv, exp]} in START_GAME,
  en de bundel zet het level van de eigen stoel-held.

## Interface voor fase 5b (P5b_SPEC §7 I6-1, zoals doorgegeven door RPG FORGE)
- `MpPartyBuilder.sync_hero(hero) -> Array[String]`: zet `skills` = `skill_ids_at(klasse, level)` en `spell_level`
  uit de tabel, geeft de **nieuw ontgrendelde** skill-ids terug; idempotent (tweede aanroep = []).
- `MpLevel.set_level` roept het aan na elke level-up; `MpLevel.grant_exp(...)["unlocked"]` en
  `MpRunLedger.credit_kill(...)["unlocked"]` = `{stoel: [ids]}` (alleen stoelen met een nieuwe skill).
- Alleen interface: geen skill-logica, cooldowns, `spells`-veld of `damage_calc.gd`. 5b mag het naar `MpSkillRules` verhuizen.

## Disconnect (§6)
| Gebeurtenis | Gedrag |
|---|---|
| Gast valt weg na een vloer-ACK | ACKte voortgang staat op schijf; de lopende vloer vervalt. Niet-ACKte bundels blijven bij de host pending en gaan bij rejoin opnieuw (bestaand `_resend_unacked`). |
| Host weg / "terug naar lobby" midden op een vloer | `_end_run` gooit het ledger weg (`MpRunLedger.discard`): alleen niet-geclearde voortgang vervalt. |
| Run klaar | laatste bundel → ACK → hal. |
Geen MP-voortgang gaat ooit naar een story-save (getest: solo-goud gelijk, geen save-bestand).

## D16 Colosseum-goud (regel + opslag; het Colosseum zelf is fase 12)
- `colo_bonus_pct(humans, seals, no_ko)`: +5% per extra mens, +5% per zegel, +5% no-KO, max +30%.
- `colo_wave_reward(mode, k, colo_best, pct, exp_total)`: bonus alleen als k > colo_best (op het moment dat de host bouwt);
  herhaling 100% basis; EXP nooit met bonus, alleen modusplafond. Tabel P5 §9.3 (som 170/521, 242/653, 300/937).
- Opslag: `colo_best[mode]` naast `best_floor` in `progress.json`; na de ACK `max(colo_best, k)` (bundelveld `colo_wave`).
- De host leest het uit de roster: stat-sleutel `cb` {mode: 0..10}, door de host geklemd (`MpStatKey.sanitize`); de gast
  kan het alleen via een host-bundel verhogen.
- Afronding per golf (besloten door RPG FORGE): eerste clear bij max +30% is 679 / 851 / 1219 (Easy / Normal / Hard). De P5-tabel (677 / 849 / 1218) rondt de som één keer.

| Circuit (10 golven) | Easy | Normal | Hard |
|---|---:|---:|---:|
| EXP (elke clear, geen bonus; geklemd op het modusplafond) | 170 | 242 | 300 |
| Goud, eerste clear (max +30%, per golf afgerond) | 679 | 851 | 1219 |
| Goud, herhaling (100% basis, geen bonus) | 521 | 653 | 937 |

## Bekend punt
- `max_hp` boven 255 bereikt gasten pas op de volgende vloer (bestaande 8-bits snapshot), tot fase 5b.

## Keuzes (TEMPORARY ASSUMPTION, voor RPG FORGE)
- Het kisten-deel (30% goud) wordt in fase 6 bij de vloer-clear betaald (één keer per vloer per run), niet via kisten.
- Aantal troepen per vloer = gewone vijanden bij de eerste kill (vastgezet per arena).
- Elke stoel-held (ook KO) krijgt de kill-EXP; drops gaan naar elke stoel.
- Het persistente EXP-totaal telt de delta's van de bundels op (geklemd op het modusplafond); de live held start op de
  levelgrens (`exp_for_level(lv)`), omdat de stat-sleutel alleen `lv` draagt.
- Protocol blijft `VERSION_ONLINE = 2`: `mp` (bundel), `mp_lv` (START_GAME) en `cb` (stat-sleutel) zijn optionele velden.

## Suite
`--mprewardtest` (`scripts/tests/mp_reward_tests.gd`), alleen in `scripts/game_state.gd`, geen CI-matrix.
```bash
.github/scripts/run_suite.sh mprewardtest
.github/scripts/run_suite.sh mpsolobaselinetest
```

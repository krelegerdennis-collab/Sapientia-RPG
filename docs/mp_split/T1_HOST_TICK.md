# T1 – dubbele wereld-tick op de online host

Status: **DRAFT-PR, NIET MERGEN.** Of de host-tempo-verandering erin mag, is aan **Dennis** (zie "Tempo-risico").
Basis: `feature/mp-split` @ 414682ef. Bevinding en meting: RPG COMBAT, review #613 (T1). Runner-only suite: `--mphosttest`
(`scripts/tests/mp_host_tick_tests.gd`, geen tests.yml-rij).

## Oorzaak

Op de online host draaien per echt frame twee tickpaden die dezelfde wereld-systemen tikken:

| pad | route | wat het tikt |
|---|---|---|
| A | `SomArena._process` → `advance` → `sim_step` (som_arena.gd:870-927) | wereld + eigen invoer |
| B | `ActionCoopSession._process` → `_host_frame` → `arena.coop_host_step(inputs, TICK_DT)` (som_arena.gd:4416-4445; alleen als `arena_drive`) | wereld + alle stoelen |

`_process` keert alleen voor een **gast** vroeg terug (`coop_mode and not coop_sim_host`), dus de host draait A én B. Beide tikken (op 414682ef):

| systeem | sim_step | coop_host_step |
|---|---|---|
| `target_lock.tick` | :874 | :4423 |
| `swing_lock` | :876 | :4427 |
| `_tick_chain` (keten) | :880 | :4432 |
| `_tick_stamina_and_dodge` | :914 | :4441 |
| `_tick_perfect_dodge_pre` | :917 | :4433 |
| `_enemy_ai` (loop) | :919-923 | :4434-4438 |
| `_tick_zones` / `_tick_roots` | :924 / :925 | :4439 / :4440 |
| `_sim_world(dt)` | :926 | :4442 |
| `_tick_perfect_flash_vis` | :927 | :4443 |

Gemeten door COMBAT: **1,972 wereld-ticks per frame** op de host tegen 0,970 solo. Gevolgen vóór de fix: vijanden denken en lopen 2× zo snel,
zones en roots duren half zo lang in echte tijd, de dodge-rol (13 ticks) en zijn i-frames duren ~7 frames, stamina regenereert 2× zo snel
(vanaf 0: solo 6 → 21 → 51 na 30/60/120 frames, host 21 → 51 → 100), `swing_lock` loopt 2× zo snel af.

## Fix

`SomArena.sim_step` slaat de wereld-systemen over als `coop_mode and coop_sim_host and coop_host_driven`:

* overgeslagen (tikken alleen nog in `coop_host_step`): `target_lock`, `swing_lock`, keten (`_tick_chain`), `_tick_perfect_dodge_pre`,
  vijand-AI, `_tick_zones`, `_tick_roots`, `_tick_stamina_and_dodge`, `_sim_world`, `_tick_perfect_flash_vis`.
* **blijft in sim_step**: de klok (`clock.tick` → `sim_tick`, `sim_ticked`), `charge` en `_full_ticks`, i-frames (`CombatSim.tick_down(iframes)`),
  de invoer van de host zelf (`_pending`: wissel/dodge/aanval/zwaar/cast, ring-wachtrij, allies), `_tick_stagger`, `_tick_signatures`,
  `_tick_hitreact`. Die bestaan alleen in sim_step; zonder sim_step werkt de eigen invoer van de host niet (`_pending` wordt alleen daar
  verwerkt) en loopt `sim_tick` niet.
* volgorde in sim_step is verder ongewijzigd (ook voor solo: stamina → stagger → signatures → pre-dodge → hitreact → AI …).

**`coop_host_driven`** (nieuw lid, `false` standaard): `coop_host_step` zet hem op `true`; `setup_coop` wist hem. Redenen: (1) solo/Classic
hebben `coop_mode == false` en raken de nieuwe takken nooit, dus **byte-identiek** (mpsolobaselinetest-goldens ongewijzigd); (2) een co-op-host
die niet door de sessie gedreven wordt (bestaande tests die alleen `sim_step`/`step_ticks` op een co-op-host draaien, `arena_drive == false`)
tikt de wereld nog gewoon in `sim_step`, anders zou de wereld daar stilstaan. Een gast tikt nooit (`_process` keert vroeg terug, `coop_host_step` doet niets).

## Taunt-klok (`page_threat.taunt` vs `_mp_tick`)

Vóór de fix: `enemies[m]["mp_taunt"].until` rekende in `_mp_tick` (+1 per `coop_host_step`), `page_threat.taunt(slot, sim_tick)` en
`page_threat.choose(..., sim_tick)` in `sim_tick` (+1 per `sim_step`). Met de dubbele tick liep `sim_tick` 1× per frame en `_mp_tick` 1× per frame
maar de rest van de wereld 2×; na de fix lopen beide klokken exact +1 per host-frame, maar het blijven twee tellers die uit elkaar kunnen
raken (`sim_tick` loopt ook in `_busy_anim_step` als de arena niet actief is, `_mp_tick` niet).

Keuze: **`_mp_tick` is de ene taunt-klok in MP.** Nieuw: `SomArena._threat_tick()` = `_mp_tick` als `mp_seats_live()`, anders `sim_tick`;
`page_threat.taunt` (som_arena.gd, MP-cast) en `page_threat.choose` (`_page_choose_target`) gebruiken die. Zo delen `mp_taunt` (vijand) en de
ThreatTable-taunt één klok en één eenheid (ticks van `coop_host_step`).
Waarom `_mp_tick` en niet `sim_tick`: de bestaande T7-test laat `mp_taunt` verlopen door alleen `_tick_mp_skills()` aan te roepen
(`_mp_tick`); die test is niet aangepast en `mp_taunt` moet dus op `_mp_tick` blijven. Waarom niet `sim_tick` voor beide: `sim_tick` is
gekoppeld aan `sim_step` en loopt ook door tijdens inactieve arena (`_busy_anim_step`). Buiten MP (solo/Classic/LAN-co-op zonder MP-stoelen) is `_threat_tick() == sim_tick`: ongewijzigd.
Grens: de ThreatTable zelf is niet aangeraakt (haar `tick`-parameter blijft een getal van de aanroeper); de page-boss in MP krijgt
nu dezelfde `_mp_tick` bij `taunt` en `choose`, dus nooit twee klokken in één tabel.
Getest: sim_tick-delta == _mp_tick-delta over 60 frames, en een taunt van 240 ticks verloopt na 240 echte frames (239 nog actief, 241 verlopen) voor zowel `mp_taunt` als de ThreatTable-taunt.

## Wat de suite (`--mphosttest`, 44 checks) per frame meet (online host vs solo)

stamina vanaf 0 na 30/60/120 frames (15/30/60 = model, host == solo); dodge-rol 13 frames, 28 px, i-frames; vijand-verplaatsing per frame (30 frames → 19,98 px) en
vijand-AI-ticks (30 per 30 frames); zone 100 → 70 en root 60 → 30 na 30 frames, zone weg na 100 frames; host ≈ 1,00 tick/frame (was 2,00 in
dezelfde meting met de fix uitgezet: 9 checks rood); `coop_host_driven` (uit na setup_coop, aan na eerste host-stap, gast niet, solo onaangetast, niet-gedreven
host tikt nog via sim_step); `sim_tick`/i-frames blijven 1 per frame; taunt-klok.

## Determinisme van de host-clear (nameting op COMBATs meting)

Waarneming (RPG COMBAT, fixed60, tempo-probe): host-clear op 414682ef 5× identiek, op 7ec9cd16 3× 430 en 2× 559 frames.
Vraag: RNG-volgorde of tickvolgorde? **Antwoord: geen tickvolgorde-bug; de RNG-schadespreiding, die pas door de fix zichtbaar wordt.**

Oorzaak (bewezen met per-frame-trace en met treffer-log, scratch in `/workspace/mp_split/t1_determinism/`):

1. `SomArena._init()` doet `rng.randomize()`; zonder `seed_rng(n)` is elke run een andere RNG. `physical_damage(.., rng)` gebruikt daarmee
   de spreiding 0,85..1,15 (`randf_range`, som_arena.gd `physical_damage`). Dit is in solo precies zo (solo-clear T1 361 [280..470]).
2. Eerste afwijkende frame tussen twee runs (seed 1 vs 2): frame 44 (probe-frame, `clock.tick` 27): eerste treffer op Monster_m3 31 vs 34 schade.
   Alles ervoor is bit-identiek (posities, hp, cd, tele); daarna loopt het uiteen.
3. Waarom de basis dit verborg: op 414682ef tikte `_tick_chain()` 2× per frame (sim_step én coop_host_step), het kettingvenster verliep dus 2× te snel en
   **elke host-slag was ketting-stap 0**; elke vijand (46-48 hp, slag ~26-37) ging steevast in precies 2 slagen neer, 1 slag per 43 frames:
   spreiding veranderde het aantal slagen nooit. Met de fix loopt het venster 1× per frame (zoals solo): de host maakt nu stap 0 → 1 → 2 (afmaker, hogere
   multiplier). Of de afmaker (bv. 51 schade tegen 48 hp) een vijand in één slag doodt hangt van de spreiding af; dat scheelt een hele ketting-cyclus
   (32+32+54 frames) en geeft 463 of 517 of 560 frames. Trace seed 2: Monster_m4 sterft op 1 afmaker-slag (51), seed 1 heeft er 2 nodig (43 + 33).
4. Geen tick-volgorde-, dictionary-volgorde-, tijd- of `randomize()`-probleem op het host-pad: met `arena.seed_rng(n)` is de host-clear in fixed60
   bit-identiek (seed 1 3× 560 frames; seed 7 2× identiek; schadelijst identiek). Op de basis was de clear voor alle geteste seeds (0,1,2,3,4,5; 11 runs) 431
   frames: niet RNG-gevoelig omdat de ketting nooit voorbij stap 0 kwam; dat is dezelfde dubbele-tick-bug, geen determinisme.
5. Latente variant op de basis: ja, dezelfde onseeded `rng.randomize()` en spreiding; hij was alleen niet zichtbaar door de verbroken ketting. Zodra de
   ketting op de host werkt (T1, of na elke andere fix) varieert de clear per run, net als solo.

Gevolg voor netcode: gasten simuleren niet mee (ze krijgen host-snapshots), dus een niet-geseede host-RNG is geen desync-risico. Willen we reproduceerbare
host-gevechten (replay/regressietests), dan seed de arena: `arena.seed_rng(n)` vóór het eerste frame. Let op: de `chase`-offset van vijanden komt uit
`rng.randf()` bij `register` (som_arena.gd, vóór een eventuele `seed_rng`); die offset beïnvloedt de uitkomst in de gemeten scenario's niet,
maar volledig bitgelijke traces vragen een seed vóór het spawnen. Geen codewijziging nodig: er is **geen** gedragsfout; alleen de test is toegevoegd.

Test (nieuw in `--mphosttest`, `_clear_determinism_tests`): echte host-clear (4 vijanden, 46 hp, aanval elk frame, `_host_frame` + `_process`), 5× met vaste seed:
zelfde framecount (463) en schadelijst; seed 7 2× identiek; keten bereikt stap 2 en afmaker op de host. Informatieregel met frames per seed 1..5
(463/560/463/463/463) toont de spreiding zonder erop te asserten.

## Tempo-risico (beslissing: Dennis)

De host voelt na deze fix **trager** dan de opgeleverde online-ervaring van nu: alles wat de wereld doet (vijanden, zones, roots, stamina, dodge-rol, `swing_lock`)
gaat van ~2× naar 1× (= solo). Dat is de bedoeling (solo-tempo is de referentie), maar:

* Alles wat in co-op getuned is op 2× host-tempo wordt in principe trager/moeilijker: kill-tijden, stamina-druk, zone-/root-duur in echte tijd.
  **Gemeten (zie "Suite-uitkomsten")**: geen enkele bestaande suite gaat rood door de fix; coope2etest (kill < 180 frames) haalt de kill nog op frame 42-43 (basis ook 43),
  easycoopbalanstest en telegraphcooptest blijven groen. De bestaande suites meten het host-tempo dus nauwelijks; de balans-impact is spelervaring, geen testuitkomst.
* Gasten: het tempo komt van de host; een gast ziet dus ook langzamere vijanden (de snapshots volgen de host).
* Terugdraaien is triviaal (`host_driven := false` in `sim_step`), maar dan is de 2×-bug terug.

Dennis beslist: (a) fix zo mergen en de balans/tests opnieuw tunen op solo-tempo, (b) eerst de balans-getallen aanpassen, of (c) niet mergen.

## Suite-uitkomsten (head van deze PR, Godot 4.3, serieel)

Groen (0 FAIL, 0 SCRIPT ERROR): mphosttest 39, mpsolobaselinetest 22 (goldens ongewijzigd), mpclassskilltest 146, mprewardtest 116, mppartytest 95, mpswitchtest 30, mpstoretest 23,
lobbyreturntest 61, playerstatefacadetest, worldstatefacadetest, nettest 53, netsynctest 19, coope2etest 71, coophosttest, coopguestsavetest, coopdlstest, coopguesthudsynctest,
cooponlymenutest, coopplaytesttest, relaytest, onlinedlsmodetest, onlineprofiletest, onlinerewardtest, rewardacktest, liveseatloottest, lobbyportraitslottest, seatstest,
telegraphcooptest 12, telegraphtest, roottest, zonetest, protocolv2test, easycoopbalanstest 29, pagewardentest, arenatest, arenawavestest, arenawavesfollowuptest, golem*, bossphasetest,
locktest, swinglocktest, dodgetest, chaintest, chainfeeltest, chargetest, staggertest, perfectdodgetest, pdfollowuptest, combatrngtest, combatsimtest, combattick, combatbugstest,
battlesimtest, battlesimenemytest, gamefeelfase1/2test, paperdollactionstest, actorsfxtest, d100modesimtest, f6uxtest2, menutest, autotest (1440, 0 fouten).

Rood, maar **niet** door deze fix (zelfde uitkomst op 414682ef): revivetest ("ring-screenshot geschreven"), gamefeeltest ("screenshots: oranje", "screenshots: goud") – screenshot-checks in de headless runner.
Eénmalig rood, daarna 4/4 groen op de head (en 4/4 op de basis): onlinelobbytest "gast ziet de host via snapshots" (wacht-op-tijd, flaky onder belasting).

Eerste kill in coope2etest (lusindex in de `for i in 180`-lus, lokale meet-print, niet gecommit): basis 43, 43; head 42, 43.

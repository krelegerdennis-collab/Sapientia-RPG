# dungeon100regelstest: sporadische exit 134 (SIGABRT) in CI

Opgesteld door RPG CODE, 3 dec 2026 (Europe/Amsterdam). Basis: origin/finish/wm1 @ 859da9f. Godot 4.3-stable.

## 1. CI-bewijs

Gezocht in de laatste ~300 runs van tests.yml (24 runs met conclusion=failure, plus 12 runs die pas bij een rerun slaagden).
Er is **precies één** run waarin dungeon100regelstest met exit 134 stopt:

| Run | Branch | Tijd | Job |
|---|---|---|---|
| https://github.com/krelegerdennis-collab/Sapientia-RPG/actions/runs/46965404290 (poging 1; poging 2 = groen) | mp-split/p7-archive-gate | 2 dec 2026 20:42 UTC (21:42 NL) | https://github.com/krelegerdennis-collab/Sapientia-RPG/actions/runs/46965404290/job/143764816791 |

Relevante logregels van die job (`dungeon100regelstest exit=134 PASS=0 FAIL=0 ERR=0 9s`):

```
OpenGL API 4.6 (Core Profile) Mesa 26.2.4-1ubuntu1~26.04.1 - Compatibility - Using Device: Mesa - llvmpipe
WARNING: All audio drivers failed, falling back to the dummy driver.
ERROR: Caller thread can't call this function in this node (/root). Use call_deferred() or call_thread_group() instead.
   at: propagate_notification (scene/main/node.cpp:2422)
handle_crash: Program crashed with signal 11
[1] libc.so.6(+0x47dd0)  [2] Godot(+0x3327959) [3] Godot(+0x4751551) [4] Godot(+0x35a4d07) [5] Godot(+0x3e474d5) [6] Godot(+0x4ae7b23) [7] libc(+0xabdeb) [8] libc(+0x13f4dc)
Aborted (core dumped)
```

Lezing:
* Het is dus een **SIGSEGV (signal 11)**; de exit 134 komt van `abort()` in de crash-handler.
* De regel "Caller thread can't call this function ... (/root)" is **geen aparte fout**: hij komt van de crash-handler zelf
  (`platform/linuxbsd/crash_handler_linuxbsd.cpp` stuurt `NOTIFICATION_CRASH` naar de SceneTree, die dat via `propagate_notification` naar `/root` doorgeeft).
  Hij wordt alleen getoond als de crash **niet op de hoofdthread** zit. Het backtrace heeft 6 Godot-frames en eindigt in een thread-start (libc `start_thread`/`clone`): een worker-thread.
* De crash komt vóór de allereerste testregel (PASS=0, geen "=== Deel A") na 9 s. Dat is de opstart: `GameState._ready()` -> `_finish_preload()` (alleen in testmodus), waar dit pad
  tientallen scenes/sprites met `ResourceLoader.load_threaded_request` op de WorkerThreadPool aanvraagt en direct met `load_threaded_get` ophaalt.
* Geen enkele andere suite heeft in de beschikbare CI-logs een "Program crashed" (19 andere gefaalde jobs nagelopen: allemaal gewone testfouten of import-fouten).
  De twee runs waarin dungeon100regelstest ook rood was (46737385909, 45530390379) waren de *Import pass* (alle suites rood tegelijk), geen 134.
* Frequentie: 1 keer in de ~200 meest recente runs. Sinds Forge's eerdere melding is dit dezelfde crash (rerun was groen).

## 2. Reproductie lokaal (Godot 4.3, xvfb, run_suite.sh)

| Test | Resultaat |
|---|---|
| 20 x suite, normaal (8 cores) | 20/20 OK (113 PASS) |
| 40 x suite, onder druk (2 cores, 2 CPU-hogs), waarvan 8 op de oude code en 32 met de fix | 40/40 OK |
| Eigen probe (race_probe in /workspace/f6/d100_ci/race_probe): 300 kleine resources per ronde, `load_threaded_get` meteen bij status LOADED, 2,7 M loads (IGNORE-modus) + 1,2 M loads (REUSE-modus) | 0 crashes |

De crash is dus **niet lokaal te reproduceren** (zeer klein tijdvenster). Dit rapport is daarom een onderbouwde hypothese, geen bewezen oorzaak.

## 3. Oorzaak (best hypothese, redelijk zeker)

Een bekende race in **Godot 4.3-stable**, `ResourceLoader` (godotengine/godot#95616 "Racecondition in ResourceLoader::_thread_load_function",
labels crash + regression, getest op 4.3-editor; gefixt in 4.4 door PR #94169 "Batch of fixes for WorkerThreadPool and ResourceLoader"):

In `core/io/resource_loader.cpp` (4.3-stable) zet `_thread_load_function` de status op `THREAD_LOAD_LOADED`, **ontgrendelt dan `thread_load_mutex`**
en gebruikt daarna nog `load_task.resource` (`set_path`, `set_path_cache`, `_loaded_callback`). Als de hoofdthread in dat venster `load_threaded_get_status()` ziet (= LOADED)
en meteen `load_threaded_get()` doet, wordt de `ThreadLoadTask` weggegooid terwijl de worker hem nog gebruikt: use-after-free / null-deref -> SIGSEGV op een worker-thread.

Onze code deed exact dat patroon (tot de vervolgstappen hieronder):
* `GameState._start_preload()` vraagt in één keer alle paden aan (battle-scene, 3 maps, backdrops, alle vijand-sprites van `GameData.ENEMIES`, partysprites) met `load_threaded_request`.
* `GameState._finish_preload()` (testmodus, gestart in `_ready`) haalde ze direct op met `load_threaded_get`. Dat pad is in #630 synchroon gemaakt (geen worker-threads in testmodus).
* `_process()` haalde in het echte spel een pad ook meteen op bij het eerste `THREAD_LOAD_LOADED`. Dat is in #631 uitgesteld (zie hieronder).
* GitHub-runners hebben 2-4 vCPU's en laden daar het langzaamst; de venster-kans is daar het grootst. Daarom zie je het alleen in CI.

Wat niet bewezen is: de exacte frame (binary is gestript, geen symbolen), en lokaal niet te reproduceren. Alternatieven (audio dummy-driver thread, X11-eventthread) zijn onwaarschijnlijk: de crash
valt in het opstart-venster waar alleen de loader-workers werk doen, en de bekende engine-bug past op de signatuur.

Ook in het echte spel (Android) gebruikte `_process()` hetzelfde patroon. De kans is daar veel kleiner (eenmalig bij de start, één poll per frame). Voorstel (buiten #630): in `_process()` een gezien-LOADED pas één frame later met `load_threaded_get` ophalen. **Uitgevoerd in #631** (67e63755): `_preload_gezien` in `GameState._process` haalt `load_threaded_get` pas één frame ná het eerste `THREAD_LOAD_LOADED` op (suite `--preloadframetest`). `get_resource` in het wachtframe doet bewust nog een blokkerende `load_threaded_get` (gedocumenteerde afweging: de caller heeft de resource nú nodig, bijvoorbeeld bij een scènewissel of gevecht).

## 4. Fix (alleen niet-testcode: scripts/game_state.gd)

Nieuwe helper `_laad_synchroon_in_testmodus(path)`: bij `test_modus` (alleen een `--...test`-suite) laadt hij op de hoofdthread met `load()` en zet het resultaat in `_loaded`; de drie plekken die `load_threaded_request`
aanroepen (`_start_preload`, `_vraag_voor`, `_prefetch_backdrop`) roepen hem eerst aan. Zonder worker-threads kan de race niet optreden. Het echte spel (geen testmodus) blijft ongewijzigd op de achtergrond laden. De poort is `ends_with("test")`, zodat runner-tools als `--battlesim`/`--uishots`/`--wm1balans` er bewust buiten vallen.

* Geen testbestand, tests.yml, workflow, game_data.gd, battle.gd of AGENTS.md aangeraakt.
* `_preloading` blijft in testmodus leeg: de bestaande tests die op `_preloading.is_empty()` wachten gedragen zich hetzelfde.
* Opstarttijd onveranderd (suite 11-12 s voor en na).
* Nadeel: in de suites wordt het threaded-preload-pad zelf niet meer geoefend (dat doet het spel op een telefoon wel).
  Dat pad had geen eigen test en bevatte de engine-race.

Een mogelijke aanvulling in een testbestand (niet gedaan, mag niet): een test die `_laad_synchroon_in_testmodus` controleert.

## 5. Controle van de fix (Godot 4.3, run_suite.sh)

Godot 4.3, `.github/scripts/run_suite.sh`, met de fix:
* dungeon100regelstest 10 x: 10/10 OK (113 PASS, 0 FAIL, 11-12 s) (plus 32 runs onder CPU-druk, allemaal OK).
* autotest 1440 PASS / 0 FAIL; combatbugstest 57; sessiefixtest 30; battlesimtest 68; wm1releasetest 102; lifecycletest 84; woud16test 8; uxtest 121;
  kasdeurtest 8; questtest 63; tutorialtest 62; saveroundtriptest 74; dungeon100gentest 69; dungeon100integratietest 62 (allemaal 0 FAIL, 0 ERR).

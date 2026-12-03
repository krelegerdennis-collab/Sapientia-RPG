extends Node
## ALLEEN VOOR TESTEN - GameState._process haalt een threaded load pas één frame na THREAD_LOAD_LOADED op.
## Start:  godot --path . -- --preloadframetest
##   Zet test_modus kort uit, zodat _vraag_voor het echte load_threaded_request-pad gebruikt
##   (de sync-preload van #630 blijft voor andere suites ongewijzigd).
## Zit niet in de export (scripts/tests/*).

const PAD := "res://assets/theme.tres"

var failures := 0
var passes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func pframes(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	await pframes(4)
	_defer_test()
	await _wacht_en_controleer()
	_resource_nu_test()
	await _wacht_en_get_resource()
	_sync_pad_test()
	print("PRELOADFRAMETEST %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	get_tree().quit(1 if failures else 0)


func _reset_pad() -> void:
	GameState._loaded.erase(PAD)
	GameState._preloading.erase(PAD)
	GameState._preload_gezien.erase(PAD)


## Deferral: eerste keer LOADED blijft het pad in _preloading/_preload_gezien; ophalen het volgende frame.
func _defer_test() -> void:
	_reset_pad()
	check("thema bestaat", ResourceLoader.exists(PAD))
	var was := GameState.test_modus
	GameState.test_modus = false
	GameState._vraag_voor(PAD)
	GameState.test_modus = was
	check("aanvraag staat in _preloading", GameState._preloading.has(PAD))
	check("nog niet in _loaded vlak na de aanvraag", not GameState._loaded.has(PAD))


func _wacht_en_controleer() -> void:
	var gezien := false
	var t := 0.0
	while t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if GameState._preload_gezien.has(PAD) and not GameState._loaded.has(PAD):
			gezien = true
			check("LOADED-frame: nog niet opgehaald", GameState._preloading.has(PAD) and not GameState._loaded.has(PAD))
			await get_tree().process_frame
			check("volgende frame: in _loaded", GameState._loaded.has(PAD) and GameState._loaded[PAD] != null)
			check("volgende frame: uit _preloading", not GameState._preloading.has(PAD))
			check("volgende frame: uit _preload_gezien", not GameState._preload_gezien.has(PAD))
			return
		if GameState._loaded.has(PAD) and not gezien:
			check("niet in hetzelfde frame als eerste LOADED opgehaald", false)
			return
	check("LOADED binnen 5 s gezien", false)


## get_resource in het wachtframe haalt blokkerend op en hangt niet.
func _resource_nu_test() -> void:
	_reset_pad()
	var was := GameState.test_modus
	GameState.test_modus = false
	GameState._vraag_voor(PAD)
	GameState.test_modus = was
	check("get_resource-aanvraag in _preloading", GameState._preloading.has(PAD))


func _wacht_en_get_resource() -> void:
	var t := 0.0
	while t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if GameState._preload_gezien.has(PAD) and not GameState._loaded.has(PAD):
			var r: Resource = GameState.get_resource(PAD)
			check("get_resource in wachtframe geeft de resource", r != null)
			check("get_resource ruimt _preloading op", not GameState._preloading.has(PAD))
			check("get_resource ruimt _preload_gezien op", not GameState._preload_gezien.has(PAD))
			return
		if GameState._loaded.has(PAD):
			# _process haalde al op voordat we het wachtframe zagen (zeldzaam): één keer opnieuw aanvragen.
			if t < 2.5:
				_resource_nu_test()
				continue
			check("wachtframe voor get_resource gemist", false)
			return
	check("wachtframe voor get_resource binnen 5 s", false)


## #630: in test_modus blijft _vraag_voor synchroon, zonder worker-thread.
func _sync_pad_test() -> void:
	_reset_pad()
	check("test_modus staat aan", GameState.test_modus)
	GameState._vraag_voor(PAD)
	check("sync-pad: meteen in _loaded", GameState._loaded.has(PAD) and GameState._loaded[PAD] != null)
	check("sync-pad: niet in _preloading", not GameState._preloading.has(PAD))
	check("sync-pad: niet in _preload_gezien", not GameState._preload_gezien.has(PAD))

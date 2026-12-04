extends Node
## Een gestopte co-op-sessie tikt de arena niet meer. Runner-only:  godot --path . -- --sessionstopframetest
## Achtergrond (coophooktest-flake onder load): ActionCoopSession hangt aan root en leeft na shutdown() (queue_free)
## nog tot het einde van het frame. De scènewissel (change_scene_to_file.call_deferred) haalt de arena in datzelfde
## frame al uit de boom; _host_frame tikte dan een losse arena -> "Cannot call method 'create_timer' on a null
## value" (som_enemy_read.gd begin_telegraph, arena.get_tree() == null). Ook midden in een inhaal-lus (meerdere
## ticks in één frame) kon een wipe -> run_result -> shutdown nog tikken geven.
## Bestaande suites worden hier niet gewijzigd.

const DirectorC := preload("res://scripts/online/mp_colo_director.gd")
const RulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const DataC := preload("res://scripts/mp/mp_colo_data.gd")
const RunC := preload("res://scripts/online/online_dls_run.gd")
const RunSceneC := preload("res://scripts/online/online_run_scene.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")

const SEED := 424242

## Nep-arena voor de inhaal-lus: telt coop_host_step en meldt na `wipe_after` stappen een wipe.
const FAKE_ARENA := """
extends Node
var coop_sim_host := true
var coop_wiped := false
var steps := 0
var wipe_after := 0
func coop_host_step(_inputs: Array, _dt: float) -> void:
	steps += 1
	if wipe_after > 0 and steps >= wipe_after:
		coop_wiped = true
func coop_encode_snapshot(_tick: int) -> PackedByteArray:
	return PackedByteArray()
"""

var failures := 0
var passes := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _rows() -> Array:
	return [
		{"slot": 0, "peer_id": 1, "uid": "aaaa0000", "wire_controller": "local", "stat": {"cb": {"easy": 0}}},
		{"slot": 1, "peer_id": 0, "uid": "", "wire_controller": "ai"},
	]


func _run() -> void:
	print("=== session_stop_frame_tests ===")
	await _real_arena_after_stop()
	await _wipe_in_catch_up_loop()
	_live_session_still_ticks()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


## Echte SomArena (colo, vijanden naast de helden) + echte sessie. Zelfde volgorde als een Leave/wipe/titel:
## shutdown(), dan haalt de scènewissel de arena uit de boom, daarna krijgt de sessie in dat frame nog zijn _process.
func _real_arena_after_stop() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in 2:
		s.set_seat_hero(i, BuilderC.build_hero(i, "warrior", "P%d" % i, BuilderC.starter_key("warrior")), i == 0)
	GameState.enter_mp(s, true)
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	som.coop_sim_host = true
	var rows := _rows()
	var ses: ActionCoopSession = Session.start_session(get_tree(), null, rows, 0, false)
	ses.arena_drive = true
	som.setup_coop(ses, rows, 0)
	ses.attach_arena(som)
	var data: Dictionary = DataC.load_default().get("data", {})
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	var order := RulesC.spawn_order(data, "easy", 1, SEED)
	var eff := RulesC.wave_eff(DataC.circuit(data, "easy")["eff"], 1)
	# Vlak naast de helden (lijfstraal): de eerste vijand-tick begint meteen een telegraph.
	var tiles := [Vector2i(12, 12), Vector2i(14, 12), Vector2i(13, 11)]
	for i in tiles.size():
		rs._colo_spawn_one(1, i, order[i], tiles[i], eff, 2)
	check("arena: 3 vijanden naast de helden", som.enemies.size() == 3)
	ses._process(1.0 / 60.0)
	var tick_live: int = ses._tick
	check("levende sessie tikt de arena (1 tick)", tick_live == 1)
	ses.shutdown(true)
	node.get_parent().remove_child(node)
	# Het frame waarin de scènewissel liep: de sessie staat nog in de boom en krijgt zijn _process.
	ses._process(1.0)
	check("gestopte sessie tikt de losse arena niet meer", ses._tick == tick_live)
	check("gestopte sessie: process staat uit", not ses.is_processing())
	await get_tree().process_frame
	check("sessie is na het frame weg", not is_instance_valid(ses))
	rs.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()
	if GameState.in_mp():
		GameState.exit_mp()


## Een wipe midden in een inhaal-frame (60 ticks) stopt de sessie via run_result; de rest van de lus mag niet meer tikken.
func _wipe_in_catch_up_loop() -> void:
	var arena := Node.new()
	var script := GDScript.new()
	script.source_code = FAKE_ARENA
	script.reload()
	arena.set_script(script)
	arena.set("wipe_after", 3)
	add_child(arena)
	var ses: ActionCoopSession = Session.start_session(get_tree(), null, _rows(), 0, false)
	ses.arena_drive = true
	ses.attach_arena(arena)
	var results: Array[String] = []
	ses.run_result.connect(func(kind: String) -> void:
		results.append(kind)
		ses.shutdown(true))
	ses._process(1.01)
	check("wipe-lus: run_result 'wipe' precies één keer", results == ["wipe"])
	check("wipe-lus: na run_result geen ticks meer in dezelfde inhaal-lus (3 van 60)", int(arena.get("steps")) == 3)
	await get_tree().process_frame
	arena.queue_free()
	await get_tree().process_frame


## Controle: zonder shutdown loopt de inhaal-lus gewoon door (60 ticks voor 1 s).
func _live_session_still_ticks() -> void:
	var arena := Node.new()
	var script := GDScript.new()
	script.source_code = FAKE_ARENA
	script.reload()
	arena.set_script(script)
	add_child(arena)
	var ses: ActionCoopSession = Session.start_session(get_tree(), null, _rows(), 0, false)
	ses.arena_drive = true
	ses.attach_arena(arena)
	ses._process(1.01)
	check("controle: levende sessie tikt 60 keer voor 1,01 s", int(arena.get("steps")) == 60 and ses._tick == 60)
	ses.shutdown(true)
	arena.queue_free()

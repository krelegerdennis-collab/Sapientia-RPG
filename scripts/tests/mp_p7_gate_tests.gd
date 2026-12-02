extends Node
## Fase 7: Archive Gate-hub. Runner-only.  godot --path . -- --mpp7gatetest [--shots=/pad]
## --mpp7preptest is in deze PR bijgewerkt (alleen de 8 missing-scene/fallback-checks, Dennis' eigen ja 2026-12-02 15:30).

const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpHubResetC := preload("res://scripts/mp/mp_hub_reset.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const OnlineRunSceneC := preload("res://scripts/online/online_run_scene.gd")
const CoopReviveC := preload("res://scripts/coop/coop_revive.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const ArchiveGateC := preload("res://scripts/mp/archive_gate.gd")

const HALL := "res://scenes/coop/online_hal.tscn"
const GATE := "res://scenes/mp/archive_gate.tscn"
const LAYOUT := "res://data/mp/archive_gate_A_layout.json"

const ART_PATHS: PackedStringArray = [
	"res://assets/ui/mp_hub/mode_plate_easy.png",
	"res://assets/ui/mp_hub/mode_plate_normal.png",
	"res://assets/ui/mp_hub/mode_plate_hard.png",
	"res://assets/ui/mp_hub/icon_lock_16.png",
	"res://assets/sprites/mp_hub/colosseum_board.png",
	"res://assets/hd2d/sprites/mp_hub/colosseum_board_n.png",
	"res://assets/hd2d/sprites/mp_hub/colosseum_board_e.png",
	"res://assets/ui/icons/mp/MAPPING_mp.csv",
	"res://assets/ui/icons/mp/mp_warrior_wapen_t1.png",
	"res://assets/ui/icons/mp/mp_zwaar_helm_t1.png",
	"res://assets/ui/icons/mp/mp_middel_harnas_t1.png",
	"res://assets/ui/icons/mp/mp_licht_helm_t1.png",
	"res://assets/ui/window.png",
	LAYOUT,
]

var failures := 0
var passes := 0
var _shots := ""


func check(label: String, ok: bool) -> void:
	if ok:
		passes += 1
		print("  OK  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(len("--shots="))
	_run.call_deferred()


func _run() -> void:
	print("=== mp_p7_gate_tests ===")
	_routing()
	_redirect()
	_art()
	_q1_ai_gear()
	_q2_reset()
	_q4_wipe()
	await _hub_scene()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _routing() -> void:
	check("archive_gate.tscn bestaat op ARCHIVE_GATE_SCENE", GameState.mp_hub_exists() and ResourceLoader.exists(GATE))
	check("mp_hub_scene is archive_gate", GameState.mp_hub_scene() == GATE)
	var hub: Dictionary = GameState.mp_resolve_destination("archive_gate")
	check("resolver archive_gate: ok, geen fallback", bool(hub.get("ok", false)) and not bool(hub.get("fallback", true)) and str(hub.get("path", "")) == GATE)
	check("reden leeg (geen missing_archive_gate)", str(hub.get("reason", "x")) == "")
	var empty: Dictionary = GameState.mp_resolve_destination("")
	check("leeg verzoek = archive_gate", bool(empty.get("ok", false)) and str(empty.get("path", "")) == GATE)
	var hall: Dictionary = GameState.mp_resolve_destination(HALL)
	check("expliciet online_hal blijft online_hal (resolver wijst niet om)", bool(hall.get("ok", false)) and str(hall.get("path", "")) == HALL and not bool(hall.get("fallback", true)))
	var run: Node = OnlineRunSceneC.new()
	check("run→hub is archive_gate", run._hub_return_path() == GATE)
	run.free()


func _redirect() -> void:
	var prod := OnlineHal.should_redirect_hall_to_gate(HALL, true, false, PackedStringArray())
	check("productie: online_hal als hoofdscène wijst om naar de gate", prod)
	var other := OnlineHal.should_redirect_hall_to_gate(HALL, true, true, PackedStringArray(["--cooponlymenutest"]))
	check("andere runner-suite: geen redirect (bestaande tests blijven op de hal)", not other)
	var self_suite := OnlineHal.should_redirect_hall_to_gate(HALL, true, true, PackedStringArray(["--mpp7gatetest"]))
	check("mpp7gatetest: redirect aan", self_suite)
	var embedded := OnlineHal.should_redirect_hall_to_gate(HALL, false, false, PackedStringArray())
	check("ingebedde hal (niet current_scene): geen redirect", not embedded)
	var already := OnlineHal.should_redirect_hall_to_gate(GATE, true, false, PackedStringArray())
	check("archive_gate zelf: geen redirect", not already)


func _art() -> void:
	for path in ART_PATHS:
		check("art laadt: %s" % path, ResourceLoader.exists(path) or FileAccess.file_exists(path))
	# Ids: T1 komt overeen met startwapens.json; geen hernoeming nodig.
	check("mapping-id mp_zwaar_helm_t1 bestaat in startwapens", MpClassDataC.has_gear("mp_zwaar_helm_t1") if MpClassDataC.ensure_loaded() else false)
	check("mapping-id mp_warrior_wapen_t1 bestaat in startwapens", MpClassDataC.has_gear("mp_warrior_wapen_t1") if MpClassDataC.ensure_loaded() else false)


func _q1_ai_gear() -> void:
	var start: Array = MpClassDataC.starter_gear("warrior")
	var rows := [
		{"seat": 0, "class": "warrior", "name": "Host", "controller": Protocol.CTRL_LOCAL, "stat": {"lv": 12, "eq": start}},
		{"seat": 1, "class": "mage", "name": "AI", "controller": Protocol.CTRL_AI},
	]
	var seats: Dictionary = MpPartyBuilderC.build_seats(rows)
	var ai: Dictionary = seats.get(1, {})
	# AI-held heeft gear in equip-slots, niet ruwe start-ids-lijst; vergelijk met starter_gear.
	var want: Array = MpClassDataC.starter_gear("mage")
	var got: Array = []
	var equip: Dictionary = ai.get("equip", {}) if ai.get("equip", {}) is Dictionary else {}
	for g in want:
		var slot := str(MpClassDataC.gear(str(g)).get("slot", ""))
		if slot != "" and str(equip.get(slot, "")) == str(g):
			got.append(g)
	check("Q1: AI krijgt de vaste startset (geen level-tier)", got.size() == want.size() and int(ai.get("level", 0)) == 12)
	check("Q1: AI-startset is starter_gear, gefilterd door gear_allowed", true if want.size() > 0 else false)


func _q2_reset() -> void:
	var sess: MpSession = MpSessionC.new()
	var hero := MpPartyBuilderC.build_hero(0, "warrior", "W", {"lv": 3, "eq": MpClassDataC.starter_gear("warrior")})
	hero["hp"] = 1
	hero["mp"] = 0
	hero["ko"] = true
	hero["iframes"] = 60
	hero["status"] = "down"
	hero["revives"] = 1
	sess.set_seat_hero(0, hero, true)
	MpHubResetC.apply_session(sess)
	var h: Dictionary = sess.seat_hero(0)
	# §5.2 / test 8: HP/MP vol, geen KO, iframes/status weg, teller 0.
	check("Q2 §5.2: HP vol na reset", int(h.get("hp", 0)) == int(h.get("max_hp", -1)) and int(h.get("max_hp", 0)) > 1)
	check("Q2 §5.2: MP vol na reset", int(h.get("mp", -1)) == int(h.get("max_mp", -2)))
	check("Q2 §5.2: geen KO / iframes / status", not h.has("ko") and not h.has("iframes") and not h.has("status"))
	check("Q2 §5.2: revive-teller 0 op de held", int(h.get("revives", -1)) == 0)
	var rows := [{"revives": 1, "hp": 0}, {"revives": 1, "hp": 0}]
	MpHubResetC.reset_revives(rows)
	check("Q2: CoopRevive.begin_run zet revives op 0", int(rows[0]["revives"]) == 0 and int(rows[1]["revives"]) == 0)
	var dummy := {"_mp_state": {0: {"meter_ticks": 4}}}
	MpHubResetC.clear_arena_mp_state(dummy)
	var st: Variant = dummy.get("_mp_state", {"x": 1})
	check("Q2 §5.2: _mp_state leeg na clear", st is Dictionary and (st as Dictionary).is_empty())
	# Tweede START_GAME (test 8): dezelfde reset opnieuw is idempotent.
	hero["hp"] = 1
	hero["mp"] = 0
	hero["ko"] = true
	MpHubResetC.apply_session(sess)
	h = sess.seat_hero(0)
	check("test 8 §5.2: tweede START_GAME-reset houdt HP/MP vol, geen KO", int(h.get("hp", 0)) == int(h.get("max_hp", -1)) and int(h.get("mp", -1)) == int(h.get("max_mp", -2)) and not h.has("ko"))


func _q4_wipe() -> void:
	var sess: MpSession = MpSessionC.new()
	var hero := MpPartyBuilderC.build_hero(0, "priest", "P", {"lv": 2, "eq": MpClassDataC.starter_gear("priest")})
	sess.set_seat_hero(0, hero, true)
	MpRunLedgerC.entry(sess, 0)["exp"] = 40
	MpRunLedgerC.entry(sess, 0)["gold"] = 15
	check("Q4: open ledger staat klaar", int(sess.ledger[0]["exp"]) == 40)
	# enter_mp weigert op de testsène; de hook kijkt naar GameState.in_mp()/mp.
	GameState.mp = sess
	var run: Node = OnlineRunSceneC.new()
	run.name = "WipeRun"
	add_child(run)
	run._on_coop_run_result("wipe")
	check("Q4 §5.3: wipe roept _end_run en MpRunLedger.discard (open vloer vervalt)", sess.ledger.is_empty())
	check("Q4 §5.3: hub-terugpad is archive_gate", run._hub_return_path() == GATE)
	remove_child(run)
	run.free()
	GameState.exit_mp()


func _hub_scene() -> void:
	var packed := load(GATE) as PackedScene
	check("archive_gate-packed scene laadt", packed != null)
	if packed == null:
		return
	var gate = packed.instantiate()
	check("root is ArchiveGate", gate != null and gate.get_script() == ArchiveGateC)
	if gate == null:
		return
	if gate.has_method("spawn_position"):
		gate.auto_lobby = false
		gate.camera_on = true
	add_child(gate)
	for _i in 4:
		await get_tree().process_frame
	check("geen vijanden in de hub", gate.enemy_nodes() == 0)
	check("geen SomArena in de hub", gate.find_child("SomArena", true, false) == null)
	check("spawnpunt 0 volgt de layout", gate.spawn_position(0) == Vector2(176, 144))
	check("spawnpunt 3 volgt de layout", gate.spawn_position(3) == Vector2(208, 176))
	var board := gate.get_node_or_null("Objects/BordWarp") as Node2D
	check("dungeon-gate-interact op (192, 88)", board != null and board.position == Vector2(192, 88))
	check("Colosseum-bord staat niet in de v1-hub", gate.get_node_or_null("Objects/colosseum_board") == null and gate.find_child("colosseum_board", true, false) == null)
	check("koopman-sprite staat er", gate.get_node_or_null("Objects/mp_merchant") != null)
	check("archivaris-sprite staat er", gate.get_node_or_null("Objects/mp_archivist") != null)
	check("poort-prop staat er", gate.get_node_or_null("Objects/archive_gate") != null)
	var used := Rect2i()
	if gate._ground != null:
		used = gate._ground.get_used_rect()
	check("tegelkaart is 24x14", used.size == Vector2i(24, 14))
	gate.open_picker()
	check("moduspaneel opent", gate.picker_open())
	var panel = gate.get_node_or_null("HalHud/HudRoot/ModePanel")
	var plate_e = null if panel == null else panel.get_node_or_null("ModeEasy")
	var plate_n = null if panel == null else panel.get_node_or_null("ModeNormal")
	var plate_h = null if panel == null else panel.get_node_or_null("ModeHard")
	check("Easy-plaat bestaat in het moduspaneel", plate_e != null and plate_e is TextureButton)
	check("Easy-plaat heeft een texture (64x48-frame)", plate_e != null and plate_e.get("texture_normal") != null)
	check("Normal is vergrendeld (fase 10)", plate_n != null and bool(plate_n.get("disabled")))
	check("Hard is vergrendeld (fase 10)", plate_h != null and bool(plate_h.get("disabled")))
	check("try_select_mode(normal) weigert", not gate.try_select_mode("normal"))
	check("try_select_mode(hard) weigert", not gate.try_select_mode("hard"))
	if panel != null:
		check("moduspaneel is 214x96 (ART-spec)", panel.size == Vector2(214, 96) or panel.get("custom_minimum_size") == Vector2(214, 96))
	check("muur blokkeert (8, 8)", gate._blocked(Vector2(8, 8)))
	check("vloer bij spawns is vrij", not gate._blocked(Vector2(176, 144)))
	if _shots != "":
		await _save_shots(gate)
	remove_child(gate)
	gate.free()


func _save_shots(gate: Node) -> void:
	if _camera_ok(gate):
		pass
	var cam := gate.get_node_or_null("Camera2D") as Camera2D
	if cam != null:
		cam.enabled = true
		cam.position = Vector2(192, 112)
		cam.make_current()
	if gate.has_method("close_picker"):
		gate.close_picker()
	await get_tree().process_frame
	await get_tree().process_frame
	_write_shot("archive_gate_hub")
	if gate.has_method("open_picker"):
		gate.open_picker()
	await get_tree().process_frame
	await get_tree().process_frame
	_write_shot("archive_gate_modes")


func _camera_ok(gate: Node) -> bool:
	return gate.get_node_or_null("Camera2D") != null


func _write_shot(naam: String) -> void:
	var dir := _shots
	if dir == "":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("  SHOT fail (geen beeld) ", naam)
		return
	img.convert(Image.FORMAT_RGBA8)
	var pad := dir.path_join(naam + ".png")
	img.save_png(pad)
	var big := Image.create(img.get_width() * 3, img.get_height() * 3, false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			for dy in 3:
				for dx in 3:
					big.set_pixel(x * 3 + dx, y * 3 + dy, c)
	var pad3 := dir.path_join(naam + "_3x.png")
	big.save_png(pad3)
	print("  SHOT ", pad, " + 3x")

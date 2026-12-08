extends Node
## MP-split fase 10: interact-pads en hoekhaken in de Archive Gate (RAAD-19 option B).
## Runner-only: godot --path . -- --mpgatepadstest [--shots=<map>]
## Bestaande suites (inclusief mp_gate_interact_tests.gd) blijven onaangeroerd.
## Zie docs/mp_split/PHASE10_GATE_PADS.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const HOST_UID := "d7b00001"
const REACH := 40.0
const OUT_OF_RANGE := Vector2(176, 144)
const COLO_ONLY := Vector2(340, 64)
const ARCH_ONLY := Vector2(296, 116)
const BOTH_COLO := Vector2(324, 88)
const BOTH_ARCH := Vector2(326, 98)
const OVERLAP_COLO := Vector2(322, 86)
const OVERLAP_ARCH := Vector2(322, 98)
const COLO_EDGE := Vector2(340, 104)
const ARCH_EDGE := Vector2(296, 156)

var failures := 0
var passes := 0
var _shots := ""


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	_run.call_deferred()


func _run() -> void:
	print("=== mp_gate_pads_tests ===")
	await _cues_and_layout()
	await _shots_layout()
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


func _cues_and_layout() -> void:
	var gate = await _mp_gate()
	var lob := _stub_lobby()
	gate.lobby = lob
	gate.show_rows(lob.slots)

	check("punten ongewijzigd: archivaris (296, 116), colo (340, 64)",
			gate.ARCHIVIST_POINT == Vector2(296, 116) and gate.COLO_POINT == Vector2(340, 64))
	check("BOARD_REACH blijft 40", is_equal_approx(OnlineHal.BOARD_REACH, REACH))
	check("interact_target ongewijzigd op ankers en buiten bereik",
			gate.interact_target(COLO_ONLY) == "colo"
			and gate.interact_target(ARCH_ONLY) == "archivist"
			and gate.interact_target(OUT_OF_RANGE) == "")
	check("interact_target ongewijzigd in overlap (dichtstbijzijnde wint)",
			gate.interact_target(BOTH_COLO) == "colo"
			and gate.interact_target(BOTH_ARCH) == "archivist"
			and gate.interact_target(OVERLAP_COLO) == "colo"
			and gate.interact_target(OVERLAP_ARCH) == "archivist")

	var pad_a: Texture2D = _load_tex(gate.CUE_PAD_ACTIVE_PATH)
	var pad_r: Texture2D = _load_tex(gate.CUE_PAD_RANGE_PATH)
	var br: Texture2D = _load_tex(gate.CUE_BRACKET_PATH)
	check("textures laden: active 96x12, range 24x12, brackets 48x12",
			pad_a != null and pad_a.get_width() == 96 and pad_a.get_height() == 12
			and pad_r != null and pad_r.get_width() == 24 and pad_r.get_height() == 12
			and br != null and br.get_width() == 48 and br.get_height() == 12)
	check("pad-posities volgens SPEC: colo (328, 64), archivaris (284, 110)",
			gate.cue_pad_pos("colo") == Vector2(328, 64)
			and gate.cue_pad_pos("archivist") == Vector2(284, 110)
			and gate.CUE_PAD_SIZE == Vector2(24, 12))
	check("bracket-boxen volgens SPEC: colo [320,16,352,48], archivaris [272,58,320,106]",
			gate.cue_box("colo") == Rect2(320, 16, 32, 32)
			and gate.cue_box("archivist") == Rect2(272, 58, 48, 48))
	check("hoekposities colo (inset 2): TL(318,14) TR(342,14) BL(318,38) BR(342,38)",
			gate.cue_bracket_corner_pos("colo", "tl") == Vector2(318, 14)
			and gate.cue_bracket_corner_pos("colo", "tr") == Vector2(342, 14)
			and gate.cue_bracket_corner_pos("colo", "bl") == Vector2(318, 38)
			and gate.cue_bracket_corner_pos("colo", "br") == Vector2(342, 38))
	check("hoekposities archivaris (inset 2): TL(270,56) TR(310,56) BL(270,96) BR(310,96)",
			gate.cue_bracket_corner_pos("archivist", "tl") == Vector2(270, 56)
			and gate.cue_bracket_corner_pos("archivist", "tr") == Vector2(310, 56)
			and gate.cue_bracket_corner_pos("archivist", "bl") == Vector2(270, 96)
			and gate.cue_bracket_corner_pos("archivist", "br") == Vector2(310, 96))
	check("pulse: 4 frames, 160 ms, geen gate/koopman-pad",
			gate.CUE_PAD_FRAMES == 4 and gate.CUE_PAD_FRAME_MS == 160
			and gate.cue_pad("gate") == null and gate.cue_pad("merchant") == null)

	var colo_pad: Sprite2D = gate.cue_pad("colo")
	var arch_pad: Sprite2D = gate.cue_pad("archivist")
	check("pads bestaan, 24x12, top-left op SPEC-positie, Nearest",
			colo_pad != null and arch_pad != null
			and colo_pad.position == Vector2(328, 64) and arch_pad.position == Vector2(284, 110)
			and not colo_pad.centered and not arch_pad.centered
			and colo_pad.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and arch_pad.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)
	var floor := gate.get_node_or_null("FloorCues") as Node2D
	var objects := gate.get_node_or_null("Objects") as Node2D
	check("pads op FloorCues onder de y-sort (vóór Objects)",
			floor != null and objects != null and colo_pad.get_parent() == floor
			and floor.get_index() < objects.get_index())

	var corners_ok := true
	var filter_ok := true
	var parent_ok := true
	var sort_ok := true
	for kind in ["colo", "archivist"]:
		for corner in ["tl", "tr", "bl", "br"]:
			var spr: Sprite2D = gate.cue_bracket(kind, corner)
			var top_left: Vector2 = gate.cue_bracket_corner_pos(kind, corner)
			if spr == null or spr.get_parent() != objects:
				parent_ok = false
				corners_ok = false
				continue
			if spr.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST or spr.hframes != 4:
				filter_ok = false
			# Drawn top-left is position+offset; y-sort uses position.y = corner.y+12
			if spr.position != Vector2(top_left.x, top_left.y + 12) or spr.offset != Vector2(0, -12):
				corners_ok = false
			if spr.position.y != top_left.y + 12:
				sort_ok = false
	check("haken in Objects, 12x12-strip, Nearest", parent_ok and filter_ok)
	check("haak-posities + y-sort (sort_y = corner.y + 12) volgens SPEC", corners_ok and sort_ok)

	_assert_states(gate, OUT_OF_RANGE, "none", "none", "buiten bereik (spawn)")
	_assert_states(gate, COLO_ONLY, "active", "none", "alleen Colosseum in bereik")
	_assert_states(gate, ARCH_ONLY, "none", "active", "alleen archivaris in bereik")
	_assert_states(gate, BOTH_COLO, "active", "in_range", "overlap (324, 88): colo actief, archivaris papier")
	_assert_states(gate, BOTH_ARCH, "in_range", "active", "overlap (326, 98): archivaris actief, colo papier")
	_assert_states(gate, OVERLAP_COLO, "active", "in_range", "7b-overlap dichter bij colo")
	_assert_states(gate, OVERLAP_ARCH, "in_range", "active", "7b-overlap dichter bij archivaris")
	_assert_states(gate, COLO_EDGE, "active", "none", "colo-rand d=40 inclusief")
	_assert_states(gate, ARCH_EDGE, "none", "active", "archivaris-rand d=40 inclusief")
	_assert_states(gate, COLO_EDGE + Vector2(0, 1), "none", "none", "vlak buiten colo-rand: beide none")

	# Pulse: 160 ms advances the active pad; in_range stays on frame 0.
	gate.place_local(BOTH_COLO)
	gate.sync_interact_cues(0.0)
	check("pulse start op frame 0 bij active", colo_pad.frame == 0 and colo_pad.hframes == 4)
	gate.sync_interact_cues(0.160)
	check("pulse na 160 ms: active frame 1, in_range blijft 0",
			colo_pad.frame == 1 and arch_pad.frame == 0 and arch_pad.hframes == 1)
	gate.sync_interact_cues(0.480)
	check("pulse na 640 ms loopt terug naar frame 0 (geen ping-pong)", colo_pad.frame == 0)
	gate.place_local(OUT_OF_RANGE)
	gate.sync_interact_cues(0.0)
	check("direct verborgen bij verlaten bereik (geen fade)",
			not colo_pad.visible and not arch_pad.visible
			and not gate.cue_bracket("colo", "tl").visible
			and not gate.cue_bracket("archivist", "tl").visible)

	_free_gate(gate, lob)


func _assert_states(gate, at: Vector2, want_colo: String, want_arch: String, label: String) -> void:
	gate.place_local(at)
	gate.sync_interact_cues(0.0)
	var got_colo: String = gate.cue_state("colo", at)
	var got_arch: String = gate.cue_state("archivist", at)
	check(label + ": staten", got_colo == want_colo and got_arch == want_arch)
	_assert_visual(gate, "colo", want_colo, label)
	_assert_visual(gate, "archivist", want_arch, label)


func _assert_visual(gate, kind: String, state: String, label: String) -> void:
	var pad: Sprite2D = gate.cue_pad(kind)
	if pad == null:
		check(label + ": pad " + kind, false)
		return
	if state == "none":
		check(label + ": " + kind + " verborgen", not pad.visible and not gate.cue_bracket(kind, "tl").visible)
		return
	var want_active := state == "active"
	var tex: Texture2D = pad.texture
	var tex_ok := tex != null and tex.get_width() == (96 if want_active else 24) and tex.get_height() == 12
	var frames_ok := pad.hframes == (4 if want_active else 1)
	var brackets_ok := true
	for corner in ["tl", "tr", "bl", "br"]:
		var spr: Sprite2D = gate.cue_bracket(kind, corner)
		if spr == null or spr.visible != want_active:
			brackets_ok = false
	check(label + ": " + kind + " pad+haken",
			pad.visible and tex_ok and frames_ok and brackets_ok)


func _shots_layout() -> void:
	if _shots == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	var gate = await _mp_gate()
	var lob := _stub_lobby()
	gate.lobby = lob
	gate.show_rows(lob.slots)
	var touch := gate.get_node_or_null("TouchControls") as CanvasItem
	if touch != null:
		touch.visible = false
	var hud := gate.get_node_or_null("HalHud") as CanvasItem
	if hud != null:
		hud.visible = false
	await _shot_gate(gate, "p10_colo_active.png", COLO_ONLY)
	await _shot_gate(gate, "p10_archivist_active.png", ARCH_ONLY)
	await _shot_gate(gate, "p10_both_colo_active.png", BOTH_COLO)
	await _shot_gate(gate, "p10_both_archivist_active.png", BOTH_ARCH)
	_free_gate(gate, lob)


func _shot_gate(gate, name: String, at: Vector2) -> void:
	gate.place_local(at)
	gate.sync_interact_cues(0.0)
	# Peak pulse frame so the gold pad reads clearly in the still.
	if gate.cue_state("colo", at) == "active" or gate.cue_state("archivist", at) == "active":
		gate.sync_interact_cues(0.320)
	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	img.save_png(_shots.path_join(name))
	# Crop around the pads/board and scale 4x (nearest) for a small close-up.
	var crop := img.get_region(Rect2i(250, 0, 130, 140))
	if crop != null and crop.get_width() > 0:
		crop.resize(crop.get_width() * 4, crop.get_height() * 4, Image.INTERPOLATE_NEAREST)
		crop.save_png(_shots.path_join(name.get_basename() + "_x4.png"))


func _load_tex(path: String) -> Texture2D:
	if path == "" or not FileAccess.file_exists(path):
		if not ResourceLoader.exists(path):
			return null
	if ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is Texture2D:
			return loaded
	var img := Image.new()
	if img.load(path) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _mp_gate():
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	for _i in 3:
		await get_tree().process_frame
	return gate


func _stub_lobby() -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{
		"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID,
		"name": "Host", "class": "warrior", "wire_controller": "local", "caps": ["colo"],
		"stat": {"lv": 9, "eq": []}
	}])
	add_child(lob)
	return lob


func _free_gate(gate, lob: LanLobby) -> void:
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()

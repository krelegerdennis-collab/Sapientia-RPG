extends Node
## MP-skill-iconen (RPG ART, BESLUIT Dennis 10:02 ja, zoals doorgegeven door RPG FORGE):
## alle 5 klassen laden, regio x=(n-1)*16 voor n=1..5, Nearest, PH-fallback, solo onaangeraakt.
## Runner-only.  godot --path . -- --mpskilliconstest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const TouchC := preload("res://scripts/touch_controls.gd")
const QuickC := preload("res://scripts/mp/mp_quick_skills.gd")
const SomHudC := preload("res://scripts/som/som_hud.gd")

const SEED := 20261202
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]

var failures := 0
var passes := 0


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


class _Body:
	extends CharacterBody2D
	var facing := Vector2i.RIGHT
	var analog_speed := 0.0

	func set_analog(_fn: Callable, _speed: float) -> void:
		pass


func check(label: String, ok: bool) -> void:
	if ok:
		passes += 1
		print("  OK  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_skill_icons_tests ===")
	await _sheet_tests()
	await _hud_shots()
	await _solo_tests()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _sheet_tests() -> void:
	var q: Control = QuickC.new()
	add_child(q)
	await get_tree().process_frame
	check("texture_filter = Nearest", q.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)
	var knop: Texture2D = q.knop_tex()
	check("knop_mp_snel.png laadt (50×25)", knop != null and knop.get_size() == QuickC.KNOP_SIZE)
	check("kaderframe 0 = (0,0,25,25), frame 1 = (25,0,25,25)",
			q.frame_region(false) == Rect2(0, 0, 25, 25) and q.frame_region(true) == Rect2(25, 0, 25, 25))
	for cls in CLASSES:
		var sheet: Texture2D = q.sheet_for(cls)
		check("%s: sheet laadt (80×16)" % cls, sheet != null and sheet.get_size() == QuickC.SHEET_SIZE)
		var all_reg := true
		for n in range(1, QuickC.CAST_IDX_COUNT + 1):
			var reg: Rect2 = QuickC.icon_region(n)
			var want := Rect2(float((n - 1) * QuickC.ICON_PX), 0.0, float(QuickC.ICON_PX), float(QuickC.ICON_PX))
			var at: AtlasTexture = q.icon_atlas(cls, n)
			all_reg = all_reg and reg == want and at != null and at.atlas == sheet and at.region == want
		check("%s: AtlasTexture-regio x=(n-1)*16 voor n=1..5" % cls, all_reg)
	check("cast_idx 0 en 6: lege regio, geen atlas",
			QuickC.icon_region(0) == Rect2() and QuickC.icon_region(6) == Rect2()
			and q.icon_atlas("mage", 0) == null and q.icon_atlas("mage", 6) == null)
	# fallback: ontbrekende texture
	q.test_missing_class = "mage"
	q.clear_atlas_cache()
	check("fallback: ontbrekende mage-sheet → sheet_for/icon_atlas = null (PH)",
			q.sheet_for("mage") == null and q.icon_atlas("mage", 1) == null
			and q.sheet_for("warrior") != null)
	check("fallback: onbekende klasse → null", q.sheet_for("bestaatniet") == null and q.icon_atlas("bestaatniet", 1) == null)
	q.test_missing_class = "*knop*"
	check("fallback: ontbrekende knoptexture → knop_tex = null (PH-kader)", q.knop_tex() == null)
	q.test_missing_class = ""
	q.clear_atlas_cache()
	check("fallback uit: mage-sheet weer aanwezig", q.sheet_for("mage") != null and q.icon_atlas("mage", 1) != null)
	# icoon-slot in het kader
	var ir: Rect2 = QuickC.icon_rect(Rect2(Vector2(100, 40), Vector2(25, 25)))
	check("icoon 16×16 op (4, 4) in het 25×25-kader", ir.position == Vector2(104, 44) and ir.size == Vector2(16, 16))
	q.queue_free()


func _boot(class_id: String) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	var h := BuilderC.build_hero(0, class_id, "P0", {"lv": 20, "eq": MpClassDataC.starter_gear(class_id)})
	s.set_seat_hero(0, h, true)
	GameState.enter_mp(s, true)
	var room := _Room.new()
	room.name = "FollowRoom"
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena := SomArena.new()
	arena.room = room
	arena.player = player
	add_child(arena)
	arena.set_process(false)
	arena.seed_rng(SEED)
	var sess := Session.new()
	sess.is_host = true
	add_child(sess)
	sess.set_process(false)
	var roster: Array = [{"slot": 0, "uid": "u0", "hero_id": MpClassDataC.base_hero(class_id),
			"controller": "local", "room_code": "KAMER", "x": 64, "y": 80}]
	arena.setup_coop(sess, roster, 0)
	var b: Node2D = arena._coop_body(0)
	if b != null:
		b.position = Vector2(64, 80)
	return {"arena": arena, "session": sess, "room": room, "player": player}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _hud_shots() -> void:
	var dir := _shots_dir()
	# Minstens twee klassen in beeld (mage, warrior); priest extra als er een shots-map is.
	var shot_of: Array[String] = ["mage", "warrior"]
	if dir != "":
		shot_of.append("priest")
		DirAccess.make_dir_recursive_absolute(dir)
		_hide_title()
	for cls in shot_of:
		var pack := _boot(cls)
		var arena: SomArena = pack["arena"]
		var bg := ColorRect.new()
		bg.color = Color(0.16, 0.2, 0.17)
		bg.size = Vector2(384, 216)
		bg.z_index = -10
		(pack["room"] as Node).add_child(bg)
		(pack["room"] as Node).move_child(bg, 0)
		var layer := CanvasLayer.new()
		layer.name = "TouchControls"
		(pack["room"] as Node).add_child(layer)
		var tc: Control = TouchC.new()
		tc.name = "Control"
		layer.add_child(tc)
		tc.analog_only = true
		tc.show_menu = true
		tc.show_run = true
		TouchC.touch_mode = true
		arena.touch = tc
		var hud: Node = SomHudC.new()
		hud.arena = arena
		arena.add_child(hud)
		arena.hud = hud
		await get_tree().process_frame
		tc.refit()
		var q: Control = arena.mp_ensure_quick_skills()
		await get_tree().process_frame
		q.refresh()
		check("HUD %s: 3 snelknoppen zichtbaar, filter Nearest" % cls,
				q != null and q.shown() and q.buttons.size() == QuickC.MAX_BUTTONS
				and q.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)
		var got_art := true
		for b in q.buttons:
			var at: AtlasTexture = q.icon_atlas(cls, int(b["idx"]))
			got_art = got_art and at != null and at.region.position.x == float((int(b["idx"]) - 1) * QuickC.ICON_PX)
		check("HUD %s: knoppen gebruiken AtlasTexture op x=(cast_idx-1)*16 (geen PH)" % cls, got_art)
		if dir != "":
			layer.layer = 12
			await _shot(q, dir.path_join("mp_hud_icons_%s.png" % cls))
		_drop(pack)
	TouchC.touch_mode = DisplayServer.is_touchscreen_available()


func _solo_tests() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var solo := SomArena.new()
	add_child(solo)
	solo.set_process(false)
	var shud: Node = SomHudC.new()
	shud.arena = solo
	solo.add_child(shud)
	solo.hud = shud
	await get_tree().process_frame
	check("solo: geen snelknoppen (mp_ensure_quick_skills = null)",
			solo.mp_ensure_quick_skills() == null and shud.find_child("MpQuickSkills", true, false) == null)
	check("solo: coop_mode uit, geen MP-HUD-rijen", not solo.coop_mode and solo.coop_hud_rows().is_empty())
	solo.free()


func _shots_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			return str(a).substr(8)
	return ""


func _shot(q: Control, path: String) -> void:
	q.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	check("screenshot %s (%dx%d)" % [path.get_file(), img.get_width(), img.get_height()], err == OK)


func _hide_title() -> void:
	var cs := get_tree().current_scene
	if cs == null or cs == self:
		return
	if cs is CanvasItem:
		(cs as CanvasItem).visible = false
	for n in cs.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false

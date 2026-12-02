extends Node
## Ring-knop verborgen in MP (BESLUIT Dennis 09:13, zoals doorgegeven door RPG FORGE):
## host+gast: Ring onzichtbaar/niet bruikbaar, snelknoppen zichtbaar; solo: Ring zichtbaar en werkt;
## apply_coop_snapshot negeert een ongeldige stoel. Runner-only.  godot --path . -- --mpringhidetest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const TouchC := preload("res://scripts/touch_controls.gd")
const QuickC := preload("res://scripts/mp/mp_quick_skills.gd")
const SomHudC := preload("res://scripts/som/som_hud.gd")

const SEED := 20261202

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


class _SpyRing:
	extends Node
	var is_open := false

	func open() -> void:
		is_open = true


func _boot(classes: Array, levels: Array, ctrls: Array, host := true, local_slot := 0) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in classes.size():
		var cls := str(classes[i])
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": int(levels[i]), "eq": MpClassDataC.starter_gear(cls)})
		s.set_seat_hero(i, h, i == 0)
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
	sess.is_host = host
	add_child(sess)
	sess.set_process(false)
	var roster: Array = []
	for i in classes.size():
		roster.append({"slot": i, "uid": "u%d" % i if str(ctrls[i]) != "ai" else "", "hero_id": MpClassDataC.base_hero(str(classes[i])),
				"controller": str(ctrls[i]), "room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, local_slot)
	for i in classes.size():
		var b: Node2D = arena._coop_body(i)
		if b != null:
			b.position = Vector2(64 + 24 * i, 80)
			if "facing" in b:
				b.facing = Vector2i.RIGHT
	var spy := _SpyRing.new()
	arena.ring = spy
	arena.add_child(spy)
	return {"arena": arena, "session": sess, "room": room, "player": player, "ring": spy}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _attach_hud(pack: Dictionary) -> Dictionary:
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
	return {"layer": layer, "tc": tc, "hud": hud}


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
	print("=== mp_ring_hide_tests ===")
	await _mp_hud_tests(true)
	await _mp_hud_tests(false)
	await _solo_tests()
	_guard_tests()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _mp_hud_tests(host: bool) -> void:
	var who := "host" if host else "gast"
	# gast: lokale stoel 1 (remote host, local warrior)
	var pack: Dictionary
	if host:
		pack = _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "remote"], true, 0)
	else:
		pack = _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["remote", "local", "ai", "remote"], false, 1)
	var arena: SomArena = pack["arena"]
	var ui := _attach_hud(pack)
	var tc: Control = ui["tc"]
	var hud: Node = ui["hud"]
	var spy: _SpyRing = pack["ring"]
	await get_tree().process_frame
	tc.refit()
	var q: Control = arena.mp_ensure_quick_skills()
	await get_tree().process_frame
	q.refresh()
	hud._place()
	check("MP %s: mp_hides_ring / coop_mode" % who, arena.mp_hides_ring() and arena.coop_mode)
	check("MP %s: Ring-knop onzichtbaar, disabled, geen muisfilter" % who,
			hud.ring_button.visible == false and hud.ring_button.disabled
			and hud.ring_button.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	check("MP %s: Ring-knop buiten het tikvlak (geen lege tap-zone)" % who,
			hud.ring_button.size == Vector2.ZERO or hud.ring_button.position.x < 0 or hud.ring_button.position.y < 0)
	var cr: Rect2 = hud.codex_button.get_global_rect()
	var slot0: Rect2 = Rect2(tc.global_position + tc.som_row_slot(0).position, tc.som_row_slot(0).size)
	check("MP %s: Codex staat in slot 0 (naast MENU, geen gat waar de Ring zat)" % who,
			absf(cr.position.x - slot0.position.x) < 1.0 and absf(cr.position.y - slot0.position.y) < 1.0)
	check("MP %s: RUN in slot 2 (rij [RUN][Swap][Codex][MENU], hide_ring_slot)" % who,
			tc.hide_ring_slot and absf(tc.run_rect().end.x - tc.som_row_slot(2).end.x) < 1.0)
	check("MP %s: snelknoppen zichtbaar (%d)" % [who, q.buttons.size()],
			q != null and q.shown() and q.buttons.size() == QuickC.MAX_BUTTONS)
	spy.is_open = false
	arena.open_ring()
	check("MP %s: open_ring is een no-op (Ring blijft dicht)" % who, not spy.is_open)
	arena._apply_coop_input({"slot": arena.coop_local_slot, "stick": Vector2.ZERO, "buttons": Codec.BTN_RING, "lock_idx": -1, "cast_idx": 0}, 1.0 / 60.0)
	check("MP %s: BTN_RING opent de Ring niet" % who, not spy.is_open)
	hud.ring_button.pressed.emit()
	check("MP %s: pressed op de (verborgen) Ring-knop opent niets" % who, not spy.is_open)
	if host:
		var dir := _shots_dir()
		if dir != "":
			DirAccess.make_dir_recursive_absolute(dir)
			_hide_title()
			(ui["layer"] as CanvasLayer).layer = 12
			await _shot(q, dir.path_join("mp_hud_no_ring.png"))
	_drop(pack)


func _solo_tests() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var room := _Room.new()
	room.name = "SoloRoom"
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
	var spy := _SpyRing.new()
	arena.ring = spy
	arena.add_child(spy)
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.2, 0.17)
	bg.size = Vector2(384, 216)
	bg.z_index = -10
	room.add_child(bg)
	var layer := CanvasLayer.new()
	layer.name = "TouchControls"
	room.add_child(layer)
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
	hud._place()
	check("solo: mp_hides_ring uit, coop_mode uit", not arena.mp_hides_ring() and not arena.coop_mode)
	check("solo: Ring-knop zichtbaar, enabled, vangt muis",
			hud.ring_button.visible and not hud.ring_button.disabled
			and hud.ring_button.mouse_filter == Control.MOUSE_FILTER_STOP)
	var rr: Rect2 = hud.ring_button.get_global_rect()
	var slot0: Rect2 = Rect2(tc.global_position + tc.som_row_slot(0).position, tc.som_row_slot(0).size)
	check("solo: Ring staat in slot 0 naast MENU (rij ongewijzigd)",
			absf(rr.position.x - slot0.position.x) < 1.0 and absf(rr.position.y - slot0.position.y) < 1.0
			and not tc.hide_ring_slot)
	check("solo: RUN in slot 3 ([RUN][Swap][Codex][Ring][MENU])",
			absf(tc.run_rect().end.x - tc.som_row_slot(3).end.x) < 1.0)
	check("solo: geen snelknoppen", arena.mp_ensure_quick_skills() == null)
	arena.open_ring()
	check("solo: open_ring opent de Ring", spy.is_open)
	arena.get_parent().remove_child(arena)
	arena.free()
	room.get_parent().remove_child(room)
	room.free()
	TouchC.touch_mode = DisplayServer.is_touchscreen_available()


func _guard_tests() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["remote", "local"], false, 1)
	var ga: SomArena = pack["arena"]
	ga._mp_st(0)["meter_ticks"] = 1
	ga._mp_st(0)["spell_cd"] = 0
	ga._mp_st(1)["meter_ticks"] = 2
	var before_keys: Array = ga._mp_state.keys()
	ga.apply_coop_snapshot({
		"players": [],
		"enemies": [],
		"mp_seats": [
			{"slot": -1, "meter": 99, "spell_cd": 7},
			{"slot": 99, "meter": 88, "spell_cd": 6},
			{"slot": Protocol.NO_SLOT, "meter": 77, "spell_cd": 5},
			{"slot": 0, "meter": 30, "spell_cd": 4},
		],
	})
	check("guard: ongeldige stoel (−1, 99, NO_SLOT) maakt geen _mp_state-rij aan",
			not ga._mp_state.has(-1) and not ga._mp_state.has(99)
			and ga._mp_state.keys() == before_keys)
	check("guard: geldige stoel 0 wordt wél bijgewerkt (meter 30, cd 4)",
			int(ga._mp_st(0)["meter_ticks"]) == 30 and int(ga._mp_st(0)["spell_cd"]) == 4)
	check("guard: stoel 1 (niet in de snapshot) blijft ongemoeid",
			int(ga._mp_st(1)["meter_ticks"]) == 2)
	_drop(pack)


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

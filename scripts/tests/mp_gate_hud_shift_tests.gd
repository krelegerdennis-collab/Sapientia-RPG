extends Node
## MP-split P10 HUD variant B (RAAD-19): Archive Gate HUD (ButtonRow + Menu) naar links,
## zodat het 32x32 Colosseum-muurbord vrij blijft als geen colo-/moduspaneel open is.
## Runner-only: godot --path . -- --mpgatehudshifttest [--shots=<map>]
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE10_GATE_HUD_B.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const UID := "p10-gate-hud-b"
const SHOTS_FIXED := "/workspace/f6/hudshift_shots"
const SCALE := 3
const EDGE_MARGIN := 2.0
const ASPECTS := [
	{"name": "16x9", "stage": Vector2i(384, 216)},
	{"name": "19_5x9", "stage": Vector2i(468, 216)},
	{"name": "20x9", "stage": Vector2i(480, 216)},
]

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
	print("=== mp_gate_hud_shift_tests ===")
	await _overlap_closed_all_aspects()
	await _hud_a_hide_restore_all_aspects()
	await _buttons_still_fire()
	await _board_and_point_unchanged()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _overlap_closed_all_aspects() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	for spec in ASPECTS:
		var nm: String = spec["name"]
		await _set_stage(spec["stage"] as Vector2i)
		var vp: Rect2 = gate.get_viewport().get_visible_rect()
		var board_r := _board_screen(gate)
		var hud_r := _hud_union(gate)
		var ov := _area(board_r.intersection(hud_r))
		print("MEASURE %s visible=%s board=%s row=%s menu=%s hud=%s overlap_px=%.1f" % [
				nm, str(vp), str(board_r), str(row.get_global_rect()), str(menu.get_global_rect()),
				str(hud_r), ov])
		check("%s: zichtbare stage %dx216" % [nm, (spec["stage"] as Vector2i).x],
				is_equal_approx(vp.size.x, float((spec["stage"] as Vector2i).x)) and is_equal_approx(vp.size.y, 216.0))
		check("%s gesloten: geen paneel, rij en Menu zichtbaar, bord 32x32" % nm,
				not gate.colo_panel_open() and not gate.picker_open() and row.visible and menu.visible
				and board_r.size == Vector2(32, 32))
		check("%s gesloten: overlap bord vs HUD (rij + Menu) is 0 (%.1f px)" % [nm, ov], ov <= 0.0)
		var inside := true
		for b in _buttons(gate):
			var r: Rect2 = (b as Control).get_global_rect()
			if not (b as Control).is_visible_in_tree() or not vp.grow(-EDGE_MARGIN + 0.01).encloses(r):
				inside = false
		check("%s: alle HUD-knoppen zichtbaar en >= %d px binnen de viewportrand" % [nm, int(EDGE_MARGIN)], inside)
		var touch := _touch_rects(gate)
		var touch_ov := 0.0
		for tr in touch:
			touch_ov += _area((tr as Rect2).intersection(hud_r))
		check("%s: HUD overlapt joystick/A/B niet (%d touch-vlakken, %.1f px)" % [nm, touch.size(), touch_ov],
				not touch.is_empty() and touch_ov <= 0.0)
		check("%s: Menu onder de rij, overlapt de rij niet, tikvlak >= TOUCH_MIN" % nm,
				menu.get_global_rect().position.y >= row.get_global_rect().end.y - 0.01
				and not menu.get_global_rect().intersects(row.get_global_rect())
				and UiTouch.big_enough(menu.get_global_rect()))
		await _shot(gate, "B_%s_closed.png" % nm)
	await _set_stage(Vector2i(384, 216))
	_free_ctx(ctx)


func _hud_a_hide_restore_all_aspects() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	for spec in ASPECTS:
		var nm: String = spec["name"]
		await _set_stage(spec["stage"] as Vector2i)
		var closed_row: Rect2 = row.get_global_rect()
		var closed_menu: Rect2 = menu.get_global_rect()
		gate.open_colo_panel()
		await _frames(2)
		check("%s HUD-A: Colosseum-paneel open -> rij en Menu verborgen" % nm,
				gate.colo_panel_open() and not row.visible and not menu.is_visible_in_tree())
		gate.close_picker()
		await _frames(2)
		check("%s HUD-A: na sluiten -> rij en Menu terug op dezelfde (verschoven) plek" % nm,
				not gate.colo_panel_open() and row.visible and menu.visible
				and row.get_global_rect() == closed_row and menu.get_global_rect() == closed_menu)
		gate.open_picker()
		await _frames(2)
		check("%s HUD-A: moduspaneel open -> rij en Menu verborgen" % nm,
				gate.picker_open() and not row.visible and not menu.is_visible_in_tree())
		gate.interact()
		await _frames(2)
		check("%s HUD-A: interact sluit het moduspaneel -> HUD terug" % nm,
				not gate.picker_open() and row.visible and menu.visible)
	await _set_stage(Vector2i(384, 216))
	_free_ctx(ctx)


func _buttons_still_fire() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var fired := {"ready": 0, "leave": 0, "menu": 0}
	var ready: Button = gate.button_named("ReadyButton")
	var leave: Button = gate.button_named("LeaveButton")
	var menu: Button = gate.menu_button()
	ready.pressed.connect(func() -> void: fired["ready"] += 1)
	leave.pressed.connect(func() -> void: fired["leave"] += 1)
	menu.pressed.connect(func() -> void: fired["menu"] += 1)
	for spec in [ASPECTS[0], ASPECTS[2]]:
		var nm: String = spec["name"]
		await _set_stage(spec["stage"] as Vector2i)
		await _frames(2)
		var r0: int = fired["ready"]
		await _tap(ready.get_global_rect().get_center())
		await _frames(3)
		check("%s: tik op Ready (verschoven) vuurt Ready" % nm, fired["ready"] == r0 + 1)
		var m0: int = fired["menu"]
		await _tap(menu.get_global_rect().get_center())
		await _frames(3)
		check("%s: tik op Menu (verschoven) vuurt Menu" % nm, fired["menu"] == m0 + 1)
		if gate.character_open():
			gate.close_character()
			await _frames(2)
		if gate.picker_open() or gate.colo_panel_open():
			gate.close_picker()
			await _frames(2)
	await _set_stage(Vector2i(384, 216))
	_free_ctx(ctx)


func _board_and_point_unchanged() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var board := gate.get_node_or_null("Objects/colosseum_board") as Node2D
	check("bord staat nog op COLO_BOARD_POS (336, 48); COLO_POINT (340, 64)",
			board != null and board.position == Vector2(336, 48) and gate.COLO_POINT == Vector2(340, 64))
	_free_ctx(ctx)


func _buttons(gate) -> Array:
	var out: Array = []
	var row := _row(gate)
	if row != null:
		for c in row.get_children():
			if c is BaseButton:
				out.append(c)
	if gate.menu_button() != null:
		out.append(gate.menu_button())
	return out


func _touch_rects(gate) -> Array:
	var t: Control = gate.get_node_or_null("TouchControls/Control") as Control
	if t == null or not t.has_method("button_rects"):
		return []
	var xf := t.get_global_transform_with_canvas()
	var out: Array = []
	for r in t.button_rects():
		var rr: Rect2 = r
		out.append(Rect2(xf * rr.position, rr.size * xf.get_scale()))
	return out


func _area(r: Rect2) -> float:
	return r.get_area() if r.has_area() else 0.0


func _tap(stage_pos: Vector2) -> void:
	var vis := get_viewport().get_visible_rect().size
	var win := Vector2(get_window().size)
	var scale := Vector2(win.x / maxf(1.0, vis.x), win.y / maxf(1.0, vis.y))
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = stage_pos * scale
		ev.global_position = ev.position
		get_viewport().push_input(ev)
		await _frames(1)


func _set_stage(stage: Vector2i) -> void:
	var win := get_window()
	if win != null:
		win.size = stage * SCALE
	DisplayServer.window_set_size(stage * SCALE)
	await _frames(6)
	await RenderingServer.frame_post_draw


func _shot(gate, name: String) -> void:
	var notice := gate.get_node_or_null("HalHud/HudRoot/HallNotice") as Control
	if notice != null and not gate.colo_panel_open() and not gate.picker_open():
		notice.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(SHOTS_FIXED)
	img.save_png(SHOTS_FIXED.path_join(name))
	if _shots != "" and _shots != SHOTS_FIXED:
		DirAccess.make_dir_recursive_absolute(_shots)
		img.save_png(_shots.path_join(name))
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _board_screen(gate) -> Rect2:
	var s := gate.get_node_or_null("Objects/colosseum_board") as Sprite2D
	if s == null:
		return Rect2()
	var r := s.get_rect()
	var xf := s.get_global_transform_with_canvas()
	var pts := [xf * r.position, xf * (r.position + Vector2(r.size.x, 0)),
			xf * (r.position + Vector2(0, r.size.y)), xf * r.end]
	var mn: Vector2 = pts[0]
	var mx: Vector2 = pts[0]
	for p in pts:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
	return Rect2(mn, mx - mn)


func _hud_union(gate) -> Rect2:
	var acc := Rect2()
	var any := false
	var row := _row(gate)
	if row != null and row.is_visible_in_tree():
		acc = row.get_global_rect()
		any = true
	var menu: Button = gate.menu_button()
	if menu != null and menu.is_visible_in_tree():
		var r := menu.get_global_rect()
		acc = r if not any else acc.merge(r)
		any = true
	return acc


func _row(gate) -> Control:
	return gate.get_node_or_null("HalHud/HudRoot/ButtonRow") as Control


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _boot() -> Dictionary:
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	await _frames(3)
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{
		"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": UID,
		"name": "Host", "class": "warrior", "wire_controller": "local",
		"caps": ["colo"], "stat": {"lv": 9, "eq": []},
	}])
	add_child(lob)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	gate._refresh_hud()
	gate._sync_menu_button()
	await _frames(3)
	return {"gate": gate, "lob": lob}


func _free_ctx(ctx: Dictionary) -> void:
	var gate = ctx["gate"]
	var lob: LanLobby = ctx["lob"]
	if gate != null and is_instance_valid(gate):
		gate.lobby = null
		remove_child(gate)
		gate.free()
	if lob != null and is_instance_valid(lob):
		lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()
	await _frames(1)

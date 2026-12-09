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
const SCALE := 3
const EDGE_MARGIN := 2.0
const ASPECTS := [
	{"name": "16x9", "stage": Vector2i(384, 216)},
	{"name": "19_5x9", "stage": Vector2i(468, 216)},
	{"name": "20x9", "stage": Vector2i(480, 216)},
	{"name": "21x9", "stage": Vector2i(504, 216)},
	{"name": "16x10", "stage": Vector2i(384, 240)},
	{"name": "4x3", "stage": Vector2i(384, 288)},
]
const BOARD_MARGIN := 2.0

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
	await _runtime_resize_16_to_21()
	await _board_and_point_unchanged()
	await _clamped_with_mocked_board()
	await _left_inset_respected()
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
		var st: Vector2i = spec["stage"]
		var want_aspect := float(st.x) / float(st.y)
		check("%s: zichtbare stage heeft aspect %.3f (%.0fx%.0f)" % [nm, want_aspect, vp.size.x, vp.size.y],
				absf(vp.size.x / vp.size.y - want_aspect) < 0.01)
		var shift: float = gate.gate_hud_shift()
		var clamped: bool = gate.gate_hud_shift_clamped()
		print("SHIFT %s shift=%.1f clamped=%s overlap_px=%.1f hud_left=%.1f hud_right=%.1f board_left=%.1f vp=%s" % [
				nm, shift, str(clamped), ov, hud_r.position.x, hud_r.end.x, board_r.position.x, str(vp.size)])
		if clamped:
			check("%s: begrensde verschuiving (gedocumenteerde uitzondering), HUD links >= %d px" % [nm, int(EDGE_MARGIN)],
					hud_r.position.x >= vp.position.x + EDGE_MARGIN - 0.01)
		else:
			check("%s gesloten: overlap bord vs HUD (rij + Menu) is 0 (%.1f px), verschuiving %.1f" % [nm, ov, shift], ov <= 0.0)
			if shift > 0.0:
				check("%s: HUD-rechts <= bord-links - %d (%.1f <= %.1f)" % [nm, int(BOARD_MARGIN), hud_r.end.x, board_r.position.x - BOARD_MARGIN],
						hud_r.end.x <= board_r.position.x - BOARD_MARGIN + 0.01)
		check("%s gesloten: geen paneel, rij en Menu zichtbaar, bord 32x32" % nm,
				not gate.colo_panel_open() and not gate.picker_open() and row.visible and menu.visible
				and board_r.size == Vector2(32, 32))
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
	for spec in ASPECTS:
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


func _runtime_resize_16_to_21() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	await _set_stage(Vector2i(384, 216))
	var s16: float = gate.gate_hud_shift()
	var row16 := row.get_global_rect()
	var right_gap16: float = gate.get_viewport().get_visible_rect().end.x - row16.end.x
	var menu_dx16: float = row16.end.x - menu.get_global_rect().end.x
	await _set_stage(Vector2i(504, 216))
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	var s21: float = gate.gate_hud_shift()
	var board_r := _board_screen(gate)
	var hud_r := _hud_union(gate)
	var right_gap21: float = vp.end.x - row.get_global_rect().end.x
	print("RESIZE 16x9->21x9 shift %.1f -> %.1f visible=%s hud=%s board=%s" % [s16, s21, str(vp.size), str(hud_r), str(board_r)])
	check("size_changed 16:9 -> 21:9: zichtbaar 21:9 (%.0fx%.0f)" % [vp.size.x, vp.size.y],
			absf(vp.size.x / vp.size.y - 21.0 / 9.0) < 0.01 and vp.size.x > 384.0)
	check("size_changed 16:9 -> 21:9: verschuiving herberekend (%.1f -> %.1f)" % [s16, s21], s21 > s16 + 0.5)
	check("size_changed 16:9 -> 21:9: afstand HUD-rechts tot rechterrand = basis + verschuiving",
			absf(right_gap21 - (right_gap16 - s16 + s21)) < 0.01)
	check("size_changed 16:9 -> 21:9: overlap bord vs HUD 0", _area(board_r.intersection(hud_r)) <= 0.0)
	check("size_changed 16:9 -> 21:9: Menu volgt de rij (zelfde rechterrand-verschil als op 16:9)",
			absf((row.get_global_rect().end.x - menu.get_global_rect().end.x) - menu_dx16) < 0.01)
	# Terug naar 16:9: verschuiving terug naar de 16:9-waarde.
	await _set_stage(Vector2i(384, 216))
	check("size_changed terug 21:9 -> 16:9: verschuiving weer %.1f (nu %.1f)" % [s16, gate.gate_hud_shift()],
			absf(gate.gate_hud_shift() - s16) < 0.01)
	_free_ctx(ctx)


## Synthetisch: bord naar links verplaatst zodat de HUD niet tussen linkerrand en bord past => clamped.
func _clamped_with_mocked_board() -> void:
	await _set_stage(Vector2i(384, 216))
	var ctx := await _boot()
	var gate = ctx["gate"]
	var board: Node2D = gate.get_node_or_null("Objects/colosseum_board") as Node2D
	check("clamp-test: bord gevonden", board != null)
	if board == null:
		_free_ctx(ctx)
		return
	var orig: Vector2 = board.position
	# Bord-links op ~100 (was 320): nodig = 382 - (100 - 2) = 284 > ruimte links (164 - 2).
	board.position = Vector2(orig.x - 220.0, orig.y)
	gate._shift_gate_hud()
	await _frames(2)
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	var ins := UiTouch.insets(gate.get_viewport())
	var hud_r := _hud_union(gate)
	var board_r := _board_screen(gate)
	print("CLAMP mocked board=%s hud=%s shift=%.1f clamped=%s" % [str(board_r), str(hud_r), gate.gate_hud_shift(), str(gate.gate_hud_shift_clamped())])
	check("clamp-test: clamped=true gemeld", gate.gate_hud_shift_clamped())
	check("clamp-test: HUD links >= linkerrand + marge %d + inset (%.1f >= %.1f)" % [int(EDGE_MARGIN), hud_r.position.x, vp.position.x + ins.x + EDGE_MARGIN],
			hud_r.position.x >= vp.position.x + ins.x + EDGE_MARGIN - 0.01)
	check("clamp-test: alle HUD-knoppen binnen de viewportrand", _buttons_inside(gate, vp, ins))
	check("clamp-test: bord-overlap blijft (begrensd), verschuiving > 0",
			gate.gate_hud_shift() > 0.0 and _area(board_r.intersection(hud_r)) > 0.0)
	# Terugzetten: niet meer begrensd, overlap 0.
	board.position = orig
	gate._shift_gate_hud()
	await _frames(2)
	hud_r = _hud_union(gate)
	board_r = _board_screen(gate)
	check("clamp-test: bord terug -> clamped=false, overlap 0",
			not gate.gate_hud_shift_clamped() and _area(board_r.intersection(hud_r)) <= 0.0)
	_free_ctx(ctx)


## Niet-nul notch-inset links (synthetisch via UiTouch.insets_override): HUD blijft >= rand + inset.
func _left_inset_respected() -> void:
	await _set_stage(Vector2i(384, 216))
	var inset_left := 20.0
	UiTouch.insets_override = Vector4(inset_left, 0, 0, 0)
	var ctx := await _boot()
	var gate = ctx["gate"]
	var ins := UiTouch.insets(gate.get_viewport())
	check("inset-test: UiTouch.insets links = %.0f" % inset_left, is_equal_approx(ins.x, inset_left))
	# 1) Bord op normale plek: verschuiving 64, HUD links 100 >= 22.
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	var hud_r := _hud_union(gate)
	check("inset-test normaal bord: HUD links >= rand + inset (%.1f >= %.1f), clamped=false" % [hud_r.position.x, vp.position.x + ins.x + EDGE_MARGIN],
			hud_r.position.x >= vp.position.x + ins.x + EDGE_MARGIN - 0.01 and not gate.gate_hud_shift_clamped())
	# 2) Bord zo ver naar links dat zonder inset nog ruimte was, met inset niet: HUD-links stopt op 22.
	var board: Node2D = gate.get_node_or_null("Objects/colosseum_board") as Node2D
	var orig: Vector2 = board.position
	board.position = Vector2(orig.x - 160.0, orig.y)
	gate._shift_gate_hud()
	await _frames(2)
	hud_r = _hud_union(gate)
	var board_r := _board_screen(gate)
	print("INSET mocked board=%s hud=%s shift=%.1f clamped=%s ins=%s" % [str(board_r), str(hud_r), gate.gate_hud_shift(), str(gate.gate_hud_shift_clamped()), str(ins)])
	check("inset-test gemockt bord: clamped=true", gate.gate_hud_shift_clamped())
	check("inset-test gemockt bord: HUD links == linkerrand + inset + marge (%.1f == %.1f)" % [hud_r.position.x, vp.position.x + ins.x + EDGE_MARGIN],
			absf(hud_r.position.x - (vp.position.x + ins.x + EDGE_MARGIN)) < 0.01)
	check("inset-test gemockt bord: alle HUD-knoppen >= rand + inset", _buttons_inside(gate, vp, ins))
	board.position = orig
	_free_ctx(ctx)
	UiTouch.insets_override = null


func _buttons_inside(gate, vp: Rect2, ins: Vector4) -> bool:
	for b in _buttons(gate):
		var c := b as Control
		var r := c.get_global_rect()
		if not c.is_visible_in_tree():
			return false
		if r.position.x < vp.position.x + ins.x + EDGE_MARGIN - 0.01 or r.end.x > vp.end.x - ins.z - EDGE_MARGIN + 0.01:
			return false
	return true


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
	if _shots == "":
		return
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

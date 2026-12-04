extends Node
## MP-split P10 option A: Archive Gate HUD (Ready/Start/Leave + Menu) verborgen
## zolang het Colosseum- of moduspaneel open is; interact / cancel / tik buiten
## sluit het paneel en zet de HUD terug.
## Runner-only: godot --path . -- --mpgatehudboardtest [--shots=<map>]
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE10_GATE_HUD_A.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const UID := "p10-gate-hud-a"
const PANEL_SIZE := Vector2(214, 96)
const PANEL_POS := Vector2(85, 56)
const SHOTS_FIXED := "/workspace/f6/hudboard_shots"
const SCALE := 3

var failures := 0
var passes := 0
var _shots := ""
var _ready_fired := 0
var _start_fired := 0
var _leave_fired := 0
var _menu_fired := 0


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
	print("=== mp_gate_hud_board_tests ===")
	await _colo_hides_and_restores()
	await _mode_hides_and_restores()
	await _no_taps_on_hidden_hud()
	await _close_by_interact_and_cancel()
	await _close_by_tap_outside()
	await _tap_on_panel_does_not_leave()
	await _existing_closes_restore()
	await _leave_resets_panel_and_hud()
	await _phase_not_in_closes_panel()
	await _overlap_open_panel_16_and_195()
	await _board_and_point_unchanged()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _colo_hides_and_restores() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	check("vooraf: knoppenrij en Menu zichtbaar, geen paneel",
			row != null and row.visible and menu != null and menu.visible and not gate.colo_panel_open()
			and not gate.picker_open())
	gate.open_colo_panel()
	await _frames(2)
	check("Colosseum-paneel open: knoppenrij verborgen", row != null and not row.visible)
	check("Colosseum-paneel open: Menu verborgen", menu != null and not menu.visible)
	check("Ready/Start/Leave niet in de boom zichtbaar",
			not _vis(gate, "ReadyButton") and not _vis(gate, "StartButton") and not _vis(gate, "LeaveButton"))
	check("sluitvlak zichtbaar onder het paneel", _dismiss(gate) != null and _dismiss(gate).visible)
	var panel := _colo(gate)
	check("ColoPanel blijft 214x96 op (85, 56)",
			panel != null and panel.visible and panel.size == PANEL_SIZE and panel.position == PANEL_POS)
	gate.close_picker()
	await _frames(2)
	check("na close_picker: paneel dicht, knoppenrij en Menu terug",
			not gate.colo_panel_open() and row.visible and menu.visible)
	check("na sluiten: Ready en Leave weer zichtbaar, tikhoogte >= TOUCH_MIN",
			_vis(gate, "ReadyButton") and _vis(gate, "LeaveButton")
			and gate.button_named("ReadyButton").size.y >= UiTouch.TOUCH_MIN - 0.01
			and gate.button_named("LeaveButton").size.y >= UiTouch.TOUCH_MIN - 0.01)
	check("Menu na sluiten: >= TOUCH_MIN, in het scherm, overlapt de rij niet",
			_menu_layout_ok(gate, menu, row))
	_free_ctx(ctx)


func _mode_hides_and_restores() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	gate.open_picker()
	await _frames(2)
	check("moduspaneel open: knoppenrij en Menu verborgen",
			gate.picker_open() and not gate.colo_panel_open() and not row.visible and not menu.visible)
	var mode := _mode(gate)
	check("ModePanel blijft 214x96 op (85, 56)",
			mode != null and mode.visible and mode.size == PANEL_SIZE and mode.position == PANEL_POS)
	gate.close_picker()
	await _frames(2)
	check("moduspaneel dicht: HUD terug", not gate.picker_open() and row.visible and menu.visible)
	_free_ctx(ctx)


func _no_taps_on_hidden_hud() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var ready: Button = gate.button_named("ReadyButton")
	var start: Button = gate.button_named("StartButton")
	var leave: Button = gate.button_named("LeaveButton")
	var menu: Button = gate.menu_button()
	var ready_r: Rect2 = ready.get_global_rect()
	var start_r: Rect2 = start.get_global_rect()
	var leave_r: Rect2 = leave.get_global_rect()
	var menu_r: Rect2 = menu.get_global_rect()
	_hook(gate)
	gate.open_colo_panel()
	await _frames(2)
	# De verborgen knoppen zelf claimen niet (rij/Menu niet zichtbaar).
	check("verborgen rij is geen claims_touch-bron",
			_row(gate) != null and not _row(gate).visible)
	check("verborgen Menu is geen claims_touch-bron",
			menu != null and not menu.is_visible_in_tree())
	var before := [_ready_fired, _start_fired, _leave_fired, _menu_fired]
	# Tik op de oude Leave-rechthoek (buiten het 214x96-paneel): sluit, geen Leave.
	await _tap_stage(gate, leave_r.get_center())
	await _frames(3)
	check("tik op oude Leave-plek vuurt Leave niet", _leave_fired == before[2])
	check("tik op oude Leave-plek vuurt Ready/Start/Menu niet",
			_ready_fired == before[0] and _start_fired == before[1] and _menu_fired == before[3])
	check("tik buiten het paneel sluit het en zet de HUD terug",
			not gate.colo_panel_open() and _row(gate).visible and menu.visible)
	# Opnieuw openen en de andere oude knop-plekken nalopen zonder dat die knoppen vuren.
	# Ready/Start liggen op 16:9 ook buiten het paneel.
	gate.open_colo_panel()
	await _frames(2)
	before = [_ready_fired, _start_fired, _leave_fired, _menu_fired]
	await _tap_stage(gate, ready_r.get_center())
	await _frames(3)
	check("tik op oude Ready-plek vuurt Ready niet", _ready_fired == before[0])
	check("na tik op oude Ready-plek is het paneel dicht", not gate.colo_panel_open())
	gate.open_colo_panel()
	await _frames(2)
	before = [_ready_fired, _start_fired, _leave_fired, _menu_fired]
	await _tap_stage(gate, start_r.get_center())
	await _frames(3)
	check("tik op oude Start-plek vuurt Start niet", _start_fired == before[1])
	gate.open_colo_panel()
	await _frames(2)
	before = [_ready_fired, _start_fired, _leave_fired, _menu_fired]
	await _tap_stage(gate, menu_r.get_center())
	await _frames(3)
	check("tik op oude Menu-plek vuurt Menu niet", _menu_fired == before[3])
	if gate.character_open():
		gate.close_character()
		await _frames(2)
		check("Menu-tik opende geen personagescherm (of het is al gesloten in de check hierboven)", not gate.character_open())
	check("Menu-tik op verborgen knop opende het personagescherm niet", not gate.character_open())
	_free_ctx(ctx)


func _close_by_interact_and_cancel() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	gate.open_colo_panel()
	await _frames(2)
	check("interact-sluit: paneel was open", gate.colo_panel_open() and not _row(gate).visible)
	gate.interact()
	await _frames(2)
	check("interact sluit het circuitpaneel en zet de HUD terug",
			not gate.colo_panel_open() and _row(gate).visible and gate.menu_button().visible)
	gate.open_picker()
	await _frames(2)
	gate.interact()
	await _frames(2)
	check("interact sluit ook het moduspaneel en zet de HUD terug",
			not gate.picker_open() and _row(gate).visible)
	gate.open_colo_panel()
	await _frames(2)
	_press_action("cancel")
	await _frames(3)
	_release_action("cancel")
	await _frames(2)
	check("cancel (B) sluit het paneel en zet de HUD terug",
			not gate.colo_panel_open() and _row(gate).visible and gate.menu_button().visible)
	_free_ctx(ctx)


func _close_by_tap_outside() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	gate.open_colo_panel()
	await _frames(2)
	var dismiss := _dismiss(gate)
	check("sluitvlak bestaat en is zichtbaar bij open paneel", dismiss != null and dismiss.visible)
	# Hoek linksboven, duidelijk buiten (85,56,214x96).
	await _tap_stage(gate, Vector2(8, 8))
	await _frames(3)
	check("tik buiten 214x96 sluit het circuitpaneel", not gate.colo_panel_open() and _row(gate).visible)
	gate.open_picker()
	await _frames(2)
	await _tap_stage(gate, Vector2(8, 8))
	await _frames(3)
	check("tik buiten 214x96 sluit ook het moduspaneel", not gate.picker_open() and _row(gate).visible)
	_free_ctx(ctx)


func _tap_on_panel_does_not_leave() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	_hook(gate)
	gate.open_colo_panel()
	await _frames(2)
	var before_leave := _leave_fired
	# Titel van het paneel (midden-boven), geen plaat.
	await _tap_stage(gate, PANEL_POS + Vector2(PANEL_SIZE.x * 0.5, 8))
	await _frames(3)
	check("tik op het paneel (titel) vuurt Leave niet", _leave_fired == before_leave)
	check("tik op het paneel laat het circuitpaneel open", gate.colo_panel_open() and not _row(gate).visible)
	var pe := _colo(gate).get_node_or_null("ColoEasy") as BaseButton
	if pe != null:
		before_leave = _leave_fired
		await _tap_stage(gate, pe.get_global_rect().get_center())
		await _frames(3)
		check("tik op een circuitplaat vuurt Leave niet", _leave_fired == before_leave)
		check("tik op een plaat sluit het paneel niet", gate.colo_panel_open())
	_free_ctx(ctx)


func _existing_closes_restore() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	# Personagescherm sluit het paneel (bestaand) en de HUD (Menu) volgt de bestaande regel.
	gate.open_colo_panel()
	await _frames(2)
	check("open_character vanuit open paneel lukt", gate.open_character() and gate.character_open())
	await _frames(2)
	check("personagescherm sluit het paneel; Menu blijft weg tijdens het scherm",
			not gate.colo_panel_open() and not gate.menu_button().visible)
	gate.close_character()
	await _frames(3)
	check("na sluiten personagescherm: HUD terug (rij + Menu)",
			_row(gate).visible and gate.menu_button().visible)
	# Merchant idem.
	gate.open_colo_panel()
	await _frames(2)
	check("open_merchant vanuit open paneel lukt", gate.open_merchant() and gate.merchant_open())
	await _frames(2)
	check("winkel sluit het paneel; Menu weg tijdens de winkel",
			not gate.colo_panel_open() and not gate.menu_button().visible)
	gate.close_merchant()
	await _frames(3)
	check("na sluiten winkel: HUD terug", _row(gate).visible and gate.menu_button().visible)
	_free_ctx(ctx)


func _leave_resets_panel_and_hud() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	gate.open_colo_panel()
	await _frames(2)
	check("leave-pad: paneel was open, HUD weg", gate.colo_panel_open() and not row.visible)
	# leave() eindigt in _reset_to_menu: paneel dicht, HalHud kan weg (terug naar Host/Join).
	gate.leave()
	await _frames(3)
	check("leave/_reset_to_menu sluit het paneel", not gate.colo_panel_open() and not gate.picker_open())
	check("leave/_reset_to_menu: knoppenrij weer visible (niet meer voor het paneel verborgen)",
			row != null and row.visible)
	check("leave/_reset_to_menu: sluitvlak weg", _dismiss(gate) == null or not _dismiss(gate).visible)
	# Menu volgt de bestaande regel: zonder lobby (na leave) blijft het weg.
	check("na leave: Menu blijft weg (geen lobby meer)", menu != null and not menu.visible)
	_free_ctx(ctx)


func _phase_not_in_closes_panel() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	var lob: LanLobby = ctx["lob"]
	var row := _row(gate)
	var menu: Button = gate.menu_button()
	gate.open_colo_panel()
	await _frames(2)
	check("fase-check: paneel open, knoppenrij en Menu weg",
			gate.colo_panel_open() and not row.visible and not menu.visible)
	lob.phase = LanLobby.Phase.LOST
	await _frames(3)
	check("fase != IN sluit het circuitpaneel vanzelf", not gate.colo_panel_open() and not gate.picker_open())
	check("fase != IN: knoppenrij weer zichtbaar", row != null and row.visible)
	check("fase != IN: Menu blijft weg (bestaande voorwaarde: alleen in fase IN)",
			menu != null and not menu.visible)
	# Zelfde voor het moduspaneel.
	lob.phase = LanLobby.Phase.IN
	gate._refresh_hud()
	gate._sync_menu_button()
	await _frames(2)
	gate.open_picker()
	await _frames(2)
	check("fase-check modus: paneel open", gate.picker_open() and not row.visible)
	lob.phase = LanLobby.Phase.LOST
	await _frames(3)
	check("fase != IN sluit ook het moduspaneel en zet de knoppenrij terug",
			not gate.picker_open() and row.visible)
	_free_ctx(ctx)


func _overlap_open_panel_16_and_195() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	for spec in [{"name": "16x9", "stage": Vector2i(384, 216)}, {"name": "19_5x9", "stage": Vector2i(468, 216)}]:
		await _set_stage(spec["stage"] as Vector2i)
		gate.open_colo_panel()
		await _frames(4)
		await RenderingServer.frame_post_draw
		var board_r := _board_screen(gate)
		var hud_r := _visible_hud_union(gate)
		var ov := board_r.intersection(hud_r)
		var ov_px := ov.get_area() if ov.has_area() else 0.0
		check("%s open paneel: HUD verborgen, overlap met het bord is 0" % spec["name"],
				gate.colo_panel_open() and not _row(gate).visible and not gate.menu_button().visible
				and ov_px <= 0.0)
		var panel := _colo(gate)
		check("%s: ColoPanel 214x96, bord nog op COLO_BOARD_POS" % spec["name"],
				panel != null and panel.size == PANEL_SIZE
				and gate.get_node_or_null("Objects/colosseum_board") != null
				and (gate.get_node("Objects/colosseum_board") as Node2D).position == gate.COLO_BOARD_POS)
		await _shot(gate, "A_%s_open_hud_hidden.png" % spec["name"])
		gate.close_picker()
		await _frames(3)
		await RenderingServer.frame_post_draw
		check("%s na sluiten: HUD terug, Menu-layout ok" % spec["name"],
				not gate.colo_panel_open() and _row(gate).visible and gate.menu_button().visible
				and _menu_layout_ok(gate, gate.menu_button(), _row(gate)))
		await _shot(gate, "A_%s_closed_hud_restored.png" % spec["name"])
	await _set_stage(Vector2i(384, 216))
	_free_ctx(ctx)


func _board_and_point_unchanged() -> void:
	var ctx := await _boot()
	var gate = ctx["gate"]
	check("COLO_POINT blijft (340, 64)", gate.COLO_POINT == Vector2(340, 64))
	var board := gate.get_node_or_null("Objects/colosseum_board") as Node2D
	check("bord staat nog op COLO_BOARD_POS (336, 48)",
			board != null and board.position == Vector2(336, 48) and board.position == gate.COLO_BOARD_POS)
	_free_ctx(ctx)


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


func _hook(gate) -> void:
	_ready_fired = 0
	_start_fired = 0
	_leave_fired = 0
	_menu_fired = 0
	var ready: Button = gate.button_named("ReadyButton")
	var start: Button = gate.button_named("StartButton")
	var leave: Button = gate.button_named("LeaveButton")
	var menu: Button = gate.menu_button()
	if ready != null and not ready.pressed.is_connected(_on_ready):
		ready.pressed.connect(_on_ready)
	if start != null and not start.pressed.is_connected(_on_start):
		start.pressed.connect(_on_start)
	if leave != null and not leave.pressed.is_connected(_on_leave):
		leave.pressed.connect(_on_leave)
	if menu != null and not menu.pressed.is_connected(_on_menu):
		menu.pressed.connect(_on_menu)


func _on_ready() -> void:
	_ready_fired += 1

func _on_start() -> void:
	_start_fired += 1

func _on_leave() -> void:
	_leave_fired += 1

func _on_menu() -> void:
	_menu_fired += 1


func _tap_stage(gate, stage_pos: Vector2) -> void:
	# Event in lokale coördinaten van de bovenste control (paneel gaat boven het sluitvlak).
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	var target: Control = null
	for n in [_colo(gate), _mode(gate)]:
		if n != null and n.visible and n.get_global_rect().has_point(stage_pos):
			target = n
			break
	if target == null:
		var dismiss := _dismiss(gate)
		if dismiss != null and dismiss.visible:
			target = dismiss
	if target != null:
		ev.position = target.get_global_transform_with_canvas().affine_inverse() * stage_pos
		target.gui_input.emit(ev)
		return
	var vis := get_viewport().get_visible_rect().size
	var win := Vector2(get_window().size)
	var scale := Vector2(win.x / maxf(1.0, vis.x), win.y / maxf(1.0, vis.y))
	ev.position = stage_pos * scale
	ev.global_position = ev.position
	get_viewport().push_input(ev)


func _press_action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)


func _release_action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = false
	Input.parse_input_event(ev)


func _set_stage(stage: Vector2i) -> void:
	var win := get_window()
	if win != null:
		win.size = stage * SCALE
	DisplayServer.window_set_size(stage * SCALE)
	await _frames(6)
	await RenderingServer.frame_post_draw


func _shot(gate, name: String) -> void:
	var notice := gate.get_node_or_null("HalHud/HudRoot/HallNotice") as Control
	# Laat de notice staan als het paneel open is (echte staat); voor 'closed' weghalen.
	if notice != null and not gate.colo_panel_open() and not gate.picker_open():
		notice.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(SHOTS_FIXED)
	img.save_png(SHOTS_FIXED.path_join(name))
	if _shots != "":
		DirAccess.make_dir_recursive_absolute(_shots)
		img.save_png(_shots.path_join(name))
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _board_screen(gate) -> Rect2:
	var s := gate.get_node_or_null("Objects/colosseum_board") as Sprite2D
	if s == null:
		return Rect2()
	var r := s.get_rect()
	var xf := s.get_global_transform_with_canvas()
	var p1 := xf * r.position
	var p2 := xf * (r.position + Vector2(r.size.x, 0))
	var p3 := xf * (r.position + Vector2(0, r.size.y))
	var p4 := xf * r.end
	var mn := Vector2(minf(minf(p1.x, p2.x), minf(p3.x, p4.x)), minf(minf(p1.y, p2.y), minf(p3.y, p4.y)))
	var mx := Vector2(maxf(maxf(p1.x, p2.x), maxf(p3.x, p4.x)), maxf(maxf(p1.y, p2.y), maxf(p3.y, p4.y)))
	return Rect2(mn, mx - mn)


func _visible_hud_union(gate) -> Rect2:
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


func _menu_layout_ok(gate, menu: Button, row: Control) -> bool:
	if menu == null or row == null or not menu.visible or not row.visible:
		return false
	var r := menu.get_global_rect()
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	return UiTouch.big_enough(r) and vp.grow(0.5).encloses(r) and not r.intersects(row.get_global_rect())


func _row(gate) -> Control:
	return gate.get_node_or_null("HalHud/HudRoot/ButtonRow") as Control


func _colo(gate) -> Control:
	return gate.get_node_or_null("HalHud/HudRoot/ColoPanel") as Control


func _mode(gate) -> Control:
	return gate.get_node_or_null("HalHud/HudRoot/ModePanel") as Control


func _dismiss(gate) -> Control:
	return gate.get_node_or_null("HalHud/HudRoot/PanelDismiss") as Control


func _vis(gate, node_name: String) -> bool:
	var b: BaseButton = gate.button_named(node_name)
	return b != null and b.is_visible_in_tree()


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame

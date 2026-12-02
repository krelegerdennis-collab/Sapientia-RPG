extends Node
## Colosseum touch-joystick zichtbaar en actief (--arenajoysticktest).
## ArenaHud (laag 30) bleef in de boom tijdens lobby/wave, waardoor map.gd
## screen_open() de joystick verborg. Start: godot --path . -- --arenajoysticktest
## Zit niet in de export (scripts/tests/*). Geen wijziging aan bestaande tests.

const LOBBY := "res://scenes/arena/arena_lobby.tscn"
const HALL := "res://scenes/arena/arena_hall.tscn"
const ReleaseFlags := preload("res://scripts/data/release_flags.gd")
const Host := preload("res://scripts/arena/arena_host.gd")
const RunScript := preload("res://scripts/arena/arena_run.gd")
const ShopScreen := preload("res://scripts/arena/arena_shop_screen.gd")
const TC := preload("res://scripts/touch_controls.gd")

var failures := 0
var passes := 0
var shots := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.get_slice("=", 1)
	_run_all.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func scene() -> Node:
	return get_tree().current_scene


func pframes(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait_until(cond: Callable, timeout := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout * 1000.0:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _touch() -> Control:
	return scene().get_node_or_null("TouchControls/Control") as Control if scene() else null


func _hud() -> CanvasLayer:
	return scene().get("arena_hud") as CanvasLayer if scene() else null


func _hud_panel(hud: CanvasLayer) -> CanvasItem:
	if hud == null:
		return null
	return hud.get("panel") as CanvasItem


func _wait_path(path: String, timeout: float) -> bool:
	return await wait_until(func():
		return scene() != null and str(scene().scene_file_path) == path and not GameState.changing_map
	, timeout)


## Echte aanraking op de joystick (schermcoördinaten).
func _stick(t: Control, local: Vector2, pressed: bool, idx := 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = pressed
	ev.position = get_tree().root.get_final_transform() * (t.get_global_transform_with_canvas() * local)
	Input.parse_input_event(ev)
	await pframes(2)


func _release_stick(t: Control) -> void:
	if t != null and t.has_method("release_all"):
		t.release_all()
	await pframes(2)


func _screenshot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("INFO  geen screenshot mogelijk (headless?)")
		return
	DirAccess.make_dir_recursive_absolute(shots)
	img.save_png(shots.path_join(name + ".png"))
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(shots.path_join(name + "_3x.png"))
	print("INFO  screenshot: ", shots.path_join(name + ".png"), " ", img.get_size(), " + _3x ", big.get_size())


func _run_all() -> void:
	ReleaseFlags.arena_enabled_override = 1
	GameState.new_game("Dax")
	GameState.story_flags["noor_lid"] = true
	TC.touch_mode = true
	await _lobby_with_hud()
	await _hall_during_wave()
	print("ARENAJOYSTICKTEST %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)


## Lobby mét ArenaHud (de regressie: HUD hangt zodra ArenaRun bestaat).
func _lobby_with_hud() -> void:
	Host.ensure()
	GameState.change_map(LOBBY, "ingang")
	var loaded := await _wait_path(LOBBY, 12.0)
	await pframes(20)
	check("lobby: geladen", loaded and scene() != null and str(scene().scene_file_path) == LOBBY)
	var hud := _hud()
	check("lobby: ArenaHud aanwezig (laag >= 21, de eerdere verberg-trigger)", hud != null and hud.layer >= 21)
	var panel := _hud_panel(hud)
	check("lobby: keuze-/resultaatpaneel verborgen", panel != null and not panel.visible)
	check("lobby: screen_open is niet waar (joystick mag blijven)", scene().has_method("screen_open") and not scene().screen_open())
	var t := _touch()
	check("lobby: TouchControls aanwezig", t != null)
	if t == null:
		return
	TC.touch_mode = true
	t.queue_redraw()
	await pframes(4)
	check("lobby: joystick zichtbaar in de boom", t.visible and t.is_visible_in_tree())
	check("lobby: joystick-modus, geen D-pad; rij [RUN][MENU] aan", t.joystick_mode and t.show_menu and t.show_run)
	var player: CharacterBody2D = scene().get_node_or_null("Objects/Player") as CharacterBody2D
	check("lobby: speler vrij", player != null and not player.input_locked and not GameState.scene_busy())
	if player == null:
		return
	player.spawn_hold = false
	await _assert_joystick_moves(t, player, "lobby", Vector2.UP)
	await _screenshot("arena_lobby_joystick")
	await _negative_screens()


## Hal tijdens wave 1, mét ArenaHud (Colosseum-gevecht: analoge joy_raw).
func _hall_during_wave() -> void:
	var lobby: Node = scene()
	if lobby == null or not lobby.has_method("_gate_used"):
		check("hal: lobby klaar om de poort te gebruiken", false)
		return
	lobby.call("_gate_used")
	var loaded := await _wait_path(HALL, 12.0)
	await pframes(20)
	check("hal: geladen", loaded and scene() != null and str(scene().scene_file_path) == HALL)
	var run: Node = GameState.get_node_or_null("ArenaRun")
	check("hal: run in wave", run != null and str(run.phase) == RunScript.PHASE_WAVE)
	var hud := _hud()
	check("hal: ArenaHud aanwezig (laag >= 21)", hud != null and hud.layer >= 21)
	var panel := _hud_panel(hud)
	check("hal: keuze-/resultaatpaneel verborgen tijdens de wave", panel != null and not panel.visible)
	check("hal: screen_open is niet waar", scene().has_method("screen_open") and not scene().screen_open())
	var t := _touch()
	check("hal: TouchControls aanwezig", t != null)
	if t == null:
		return
	TC.touch_mode = true
	t.queue_redraw()
	await pframes(4)
	check("hal: joystick zichtbaar in de boom", t.visible and t.is_visible_in_tree())
	check("hal: joystick-modus, analog_only (Action-arena)", t.joystick_mode and t.analog_only)
	var player: CharacterBody2D = scene().get_node_or_null("Objects/Player") as CharacterBody2D
	check("hal: speler gevonden", player != null)
	if player == null:
		return
	player.spawn_hold = false
	# Wacht tot de scène niet meer 'bezig' is, anders slaat analoge beweging een frame over.
	await wait_until(func(): return not GameState.scene_busy() and not GameState.changing_map, 4.0)
	await _assert_joystick_moves(t, player, "hal", Vector2.UP)
	await _screenshot("arena_hall_joystick")


## Negatieve gevallen: een écht blokkerend scherm houdt de joystick weg.
func _negative_screens() -> void:
	var t := _touch()
	check("negatief: joystick nog aanwezig voor de schermen", t != null)
	if t == null:
		return
	await _assert_hud_phase_hides(t, RunScript.PHASE_CHOICE, "keuze")
	await _assert_hud_phase_hides(t, RunScript.PHASE_RESULTS, "results")
	await _assert_shop_hides(t)
	await _assert_field_menu_hides(t)


func _set_run_phase(phase: String) -> bool:
	var run: Node = GameState.get_node_or_null("ArenaRun")
	var hud := _hud()
	if run == null or hud == null:
		return false
	run.phase = phase
	if hud.has_method("_refresh"):
		hud._refresh(phase)
	return true


func _assert_hud_phase_hides(t: Control, phase: String, tag: String) -> void:
	check("%s: fase gezet" % tag, _set_run_phase(phase))
	var panel := _hud_panel(_hud())
	check("%s: paneel zichtbaar" % tag, panel != null and panel.visible)
	await pframes(6)
	check("%s: screen_open is waar" % tag, scene().screen_open())
	check("%s: joystick verborgen" % tag, t != null and not t.visible)
	check("%s: terug naar lobby-fase" % tag, _set_run_phase(RunScript.PHASE_LOBBY))
	await pframes(6)
	check("%s: paneel weer dicht, joystick terug" % tag,
			(_hud_panel(_hud()) == null or not _hud_panel(_hud()).visible) and t.visible and not scene().screen_open())


func _assert_shop_hides(t: Control) -> void:
	var shop: CanvasLayer = ShopScreen.new()
	scene().add_child(shop)
	await pframes(6)
	check("winkel: ArenaShopScreen open (laag >= 21)", shop.is_inside_tree() and shop.layer >= 21 and shop.visible)
	check("winkel: screen_open is waar", scene().screen_open())
	check("winkel: joystick verborgen", t != null and not t.visible)
	if shop.has_method("_close"):
		shop.call("_close")
	else:
		shop.queue_free()
	await pframes(6)
	check("winkel dicht: screen_open is niet waar, joystick terug",
			not scene().screen_open() and t.visible)


func _assert_field_menu_hides(t: Control) -> void:
	# FieldMenu staat op laag 20, onder de screen_open-drempel (>= 21) in map.gd.
	# De joystick verdwijnt via open_field_menu() + de menu_open()-wacht in _process,
	# niet via screen_open(). We testen dat gedrag; map.gd / field_menu.gd blijven onaangeraakt.
	if not scene().has_method("open_field_menu"):
		check("veldmenu: open_field_menu bestaat", false)
		return
	scene().open_field_menu()
	await pframes(6)
	check("veldmenu: open", scene().has_method("menu_open") and scene().menu_open())
	check("veldmenu: joystick verborgen", t != null and not t.visible)
	# Eerlijk: screen_open blijft false omdat FieldMenu.LAYER == 20.
	check("veldmenu: screen_open blijft false (FieldMenu-laag 20 < 21)", not scene().screen_open())
	var menu := scene().get_node_or_null("FieldMenu")
	if menu != null and menu.has_method("close"):
		menu.close()
	await pframes(6)
	check("veldmenu dicht: joystick terug", t.visible and not scene().menu_open())


func _assert_joystick_moves(t: Control, player: CharacterBody2D, tag: String, dir: Vector2) -> void:
	var start := player.position
	await _stick(t, t.stick_center() + dir * t.joy_radius(), true)
	var moved := await wait_until(func(): return player.position.distance_to(start) >= 8.0, 3.0)
	await pframes(8)
	var delta := player.position - start
	check("%s: joystick-invoer bereikt de speler (%s)" % [tag, delta], moved and delta.length() >= 8.0)
	if delta.length() >= 8.0:
		check("%s: beweging grotendeels in de stickrichting" % tag, delta.normalized().dot(dir) > 0.5)
	await _stick(t, t.stick_center(), false)
	await _release_stick(t)
	check("%s: losgelaten = geen move_* meer ingedrukt" % tag,
			not Input.is_action_pressed("move_right") and not Input.is_action_pressed("move_left")
			and not Input.is_action_pressed("move_up") and not Input.is_action_pressed("move_down"))

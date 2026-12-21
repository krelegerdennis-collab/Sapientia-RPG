extends Control
class_name CoopLobbyScreen
## Co-op lobby (fase B): LAN, en online via de relay als er een relay-URL is ingesteld
## (Protocol.relay_url(); leeg = alleen LAN). Engelse speler-tekst; gebruikt scripts/net/* API.

const UiMenu := preload("res://scripts/ui/ui_menu.gd")
const UiStyleC := preload("res://scripts/ui/ui_style.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const LobbyScript := preload("res://scripts/net/lan_lobby.gd")
const DiscoveryScript := preload("res://scripts/net/lan_discovery.gd")
const UiTouchC := preload("res://scripts/ui/ui_touch.gd")
const SeatRoles := preload("res://scripts/coop/seat_controller.gd")
const LobbyPortrait := preload("res://scripts/ui/lobby_portrait_slot.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const ReleaseFlags := preload("res://scripts/data/release_flags.gd")

## Android 48dp minimum. 1 eenheid = ~1,9 dp op een telefoon in landschap (zie UiTouch), dus 25 eenheden.
const TOUCH_TARGET_DP := 48
## Kleinste leesbare tekst (het pixelfont is voor 10 gemaakt; 8 geeft "Enpty"). Ook de titels blijven >= 10.
const TEXT_SIZE := 10
const TITLE_SIZE := 12

signal leave_requested

enum Screen { MENU, HOST, JOIN, JOIN_CODE, MESSAGE }

## Online hal (M5): Host/Join via protocol v2 en het M1-profiel.
## Het gewone LAN-menu laat dit uit, zodat bestaande lobby-tests gelijk blijven.
var hall_mode := false
var hall_profile: Dictionary = {}
var folded := false
## Lobby en discovery zijn doorgegeven aan GameState (spel gestart): _exit_tree sluit ze dan niet.
var handed_off := false
## Titel > Co-op > Host/Join online opent de online hal (protocol v2) met dit scherm al open.
## "host" of "join"; de hal leest en wist het in apply_hall_entry().
static var hall_entry := ""
## Melding voor de volgende hal (bv. na het verlaten van een online run). Leeg = gewoon menu.
static var hall_message := ""

var lobby: LanLobby
var discovery: LanDiscovery

var _screen: Screen = Screen.MENU
var _panel: PanelContainer
var _box: VBoxContainer
var _hosts: Dictionary = {}
var _message: String = ""
var _joining_ip: String = ""
var _joining_code: String = ""
var _code_edit: LineEdit


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = load(UiMenu.THEME_PATH)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(384, 216)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.08, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_panel = UiMenu.panel()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	_apply_safe_area()
	resized.connect(_apply_safe_area)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(_box)
	lobby = LobbyScript.new()
	lobby.name = "CoopLobby"
	add_child(lobby)
	discovery = DiscoveryScript.new()
	discovery.name = "CoopDiscovery"
	add_child(discovery)
	lobby.roster_changed.connect(_on_roster_changed)
	lobby.assigned.connect(_on_assigned)
	lobby.refused.connect(_on_refused)
	lobby.link_lost.connect(_on_link_lost)
	lobby.start_game_received.connect(_on_start_game_received)
	lobby.session_ended.connect(_on_session_ended)
	lobby.room_ready.connect(_on_room_ready)
	discovery.host_found.connect(_on_host_found)
	GameState.coop_register_lobby(lobby, discovery)
	_show_menu()
	if hall_mode and hall_message != "":
		var msg := hall_message
		hall_message = ""
		_show_message(msg)


## Paneel binnen het veilige gebied (notch, gebarenbalk).
func _apply_safe_area() -> void:
	var ins := UiTouchC.insets(get_viewport())
	_panel.offset_left = 12.0 + ins.x
	_panel.offset_top = 10.0 + ins.y
	_panel.offset_right = -(12.0 + ins.z)
	_panel.offset_bottom = -(10.0 + ins.w)


## B / Esc: één stap terug, zoals de 'Back'/'Cancel'-knop van het huidige scherm.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		cancel()


func fold_for_hall() -> void:
	folded = true
	visible = false


## Hal: weer tonen (na verlaten van de kamer), terug naar het menu.
func unfold_for_hall(message: String = "") -> void:
	folded = false
	visible = true
	_show_menu()
	if message != "":
		_show_message(message)


## Hal: de keuze van het titelscherm (Host online / Join online) meteen uitvoeren.
func apply_hall_entry() -> void:
	var entry := hall_entry
	hall_entry = ""
	if not hall_mode or Protocol.relay_url() == "":
		return
	if entry == "host":
		_show_host_online()
	elif entry == "join":
		_show_join_code()


## Online hal start de run: alleen de lobby naar GameState (de LAN-discovery is daar niet in gebruik).
func hand_off_net() -> void:
	discovery.stop()
	if lobby.get_parent() != GameState:
		lobby.reparent(GameState)
	GameState.coop_register_lobby(lobby, null)
	handed_off = true


func cancel() -> void:
	if folded:
		return
	match _screen:
		Screen.MENU, Screen.MESSAGE:
			_leave_to_title()
		Screen.JOIN:
			if _joining_ip != "":
				_show_join_listen()
			else:
				_show_menu()
		Screen.JOIN_CODE:
			if _joining_code != "":
				_show_join_code()
			else:
				_show_menu()
		_:
			_show_menu()


func _exit_tree() -> void:
	# Na hand-off draait het spel op deze lobby verder; niet sluiten en GameState niet wissen.
	if handed_off:
		return
	GameState.coop_clear_lobby_refs()
	_teardown_net()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and lobby.is_host:
		_end_host_session(Protocol.SESSION_END_HOST_PAUSED)


func _teardown_net() -> void:
	discovery.stop()
	lobby.close()


func _clear_box() -> void:
	for c in _box.get_children():
		c.queue_free()


func _show_menu() -> void:
	_teardown_net()
	_screen = Screen.MENU
	_hosts.clear()
	_joining_ip = ""
	_joining_code = ""
	_message = ""
	_rebuild()


func _show_host() -> void:
	_teardown_net()
	_screen = Screen.HOST
	var err := lobby.host_session(_host_display_name())
	if err != OK:
		_show_message(Protocol.net_error_text("Could not host", err, Protocol.ENET_PORT))
		return
	err = discovery.start_announce(_host_display_name(), lobby.player_count())
	if err != OK:
		lobby.close()
		_show_message(Protocol.net_error_text("Could not open LAN beacon", err, Protocol.ANNOUNCE_BIND_PORT))
		return
	GameState.coop_register_lobby(lobby, discovery)
	_rebuild()


func _show_host_online() -> void:
	_teardown_net()
	_screen = Screen.HOST
	var err := OK
	if hall_mode:
		err = lobby.host_relay_v2(Protocol.relay_url(), hall_profile)
	else:
		err = lobby.host_relay(Protocol.relay_url(), _host_display_name())
	if err != OK:
		_show_message("Could not open an online room (%s)." % Protocol.error_name(err))
		return
	GameState.coop_register_lobby(lobby, null)
	_rebuild()


func _show_join_code() -> void:
	_teardown_net()
	_screen = Screen.JOIN_CODE
	_joining_code = ""
	_rebuild()


func _join_online(code: String) -> void:
	_joining_code = code
	_rebuild()
	var err := OK
	if hall_mode:
		err = lobby.join_relay_v2(Protocol.relay_url(), code, hall_profile)
	else:
		err = lobby.join_relay(Protocol.relay_url(), code, "", _guest_display_name())
	if err != OK:
		_joining_code = ""
		_show_message("Could not join online (%s)." % Protocol.error_name(err))
		return
	GameState.coop_register_lobby(lobby, null)


func _on_room_ready(_code: String) -> void:
	if _screen == Screen.HOST:
		_rebuild()


func _show_join_listen() -> void:
	_teardown_net()
	_screen = Screen.JOIN
	_hosts.clear()
	var err := discovery.start_listen()
	if err != OK:
		_show_message(Protocol.net_error_text("Could not listen for hosts", err, Protocol.DISCOVERY_PORT))
		return
	GameState.coop_register_lobby(lobby, discovery)
	_rebuild()


func _show_message(text: String) -> void:
	_screen = Screen.MESSAGE
	_message = text
	_rebuild()


func _rebuild() -> void:
	_clear_box()
	match _screen:
		Screen.MENU:
			_build_menu()
		Screen.HOST:
			_build_host()
		Screen.JOIN:
			_build_join()
		Screen.JOIN_CODE:
			_build_join_code()
		Screen.MESSAGE:
			_build_message()


func _build_menu() -> void:
	var online := Protocol.relay_url() != ""
	_box.add_child(UiMenu.label(ReleaseFlags.coop_lobby_menu_title(online), UiStyleC.HILITE, TITLE_SIZE))
	_box.add_child(UiMenu.label("Action sandbox, up to 4 players.", UiStyleC.TEXT_DIM, TEXT_SIZE))
	var host := _touch_button("Host")
	host.pressed.connect(func() -> void: _show_host())
	_box.add_child(host)
	var join := _touch_button("Join")
	join.pressed.connect(func() -> void: _show_join_listen())
	_box.add_child(join)
	if online:
		var host_online := _touch_button("Host online")
		host_online.pressed.connect(func() -> void: _on_online_pressed("host"))
		_box.add_child(host_online)
		var join_online := _touch_button("Join online")
		join_online.pressed.connect(func() -> void: _on_online_pressed("join"))
		_box.add_child(join_online)
	_box.add_child(UiMenu.label("Friend mode (PvP) is separate.", UiStyleC.TEXT_DIM, TEXT_SIZE))
	var back := _touch_button("Back")
	back.pressed.connect(_on_back)
	_box.add_child(back)


## Online gaat altijd via de online hal (protocol v2), zodat titel-join en hal-host dezelfde versie spreken.
## Alleen een ingebed scherm (geen hoofdscène, bv. een test) blijft hier.
func _on_online_pressed(entry: String) -> void:
	if not hall_mode and get_tree() != null and get_tree().current_scene == self:
		_teardown_net()
		hall_entry = entry
		get_tree().change_scene_to_file(GameState.mp_hub_scene())
		return
	if entry == "host":
		_show_host_online()
	else:
		_show_join_code()


## M1-profiel voor de online hal (uid, name, class, look). Geen profiel: maak slot 0 aan,
## zodat een verse installatie (APK met het titelscherm) toch online kan.
static func online_packet(src: Dictionary) -> Dictionary:
	var row := src
	if row.is_empty():
		var store := Profile.new()
		if not store.has_slot(0) and not bool(store.create_slot(0, _default_online_name(), "warrior").get("ok", false)):
			store.create_slot(0, "Hero", "warrior")
		if store.has_slot(0):
			row = store.get_slot(0)
	if row.is_empty():
		return {}
	var class_id := str(row.get("class", ""))
	var look_v: Variant = row.get("look", {})
	# MP-split fase 5: stat-sleutel (lv + gear) van het MP-personage; de host valideert.
	var stat := MpCharacterC.from_slot(row).stat_key()
	# Fase 6: met de opgeslagen MP-voortgang (level/colo_best uit user://mp/progress.json).
	stat = MpCharacterC.from_slot(MpProgressC.with_progress(row)).stat_key()
	if look_v is PackedByteArray:
		return {"uid": str(row.get("uid", "")), "name": str(row.get("name", "")), "class": class_id, "look": look_v, "stat": stat}
	var look := {}
	if look_v is Dictionary:
		look = (look_v as Dictionary).duplicate()
	if class_id != "":
		look["class"] = class_id
	return {"uid": str(row.get("uid", "")), "name": str(row.get("name", "")), "class": class_id, "look": look, "stat": stat}


static func _default_online_name() -> String:
	var raw := str(GameState.player_name).strip_edges()
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		# Zelfde regel als MpStore.NAME_MAX (legacy OnlineProfile): alleen A-Z/a-z.
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			out += raw.substr(i, 1)
		if out.length() >= MpStoreC.NAME_MAX:
			break
	return out if out != "" else "Hero"


func _build_host() -> void:
	var online := lobby.transport == LanLobby.Transport.RELAY
	var title := "Hosting online as Dax" if online else "Hosting as Dax"
	if online and lobby.protocol_version == Protocol.VERSION_ONLINE:
		title = "Hosting online"
	_box.add_child(UiMenu.label(title, UiStyleC.HILITE, TITLE_SIZE))
	if online:
		if lobby.room_code == "":
			_box.add_child(UiMenu.label("Connecting to the online server...", UiStyleC.TEXT_DIM, TEXT_SIZE))
		else:
			_box.add_child(UiMenu.label("Room code: %s" % lobby.room_code, UiStyleC.HILITE, TITLE_SIZE))
			_box.add_child(UiMenu.label("Friends tap Join online and enter this code.", UiStyleC.TEXT_DIM, TEXT_SIZE))
	else:
		_box.add_child(UiMenu.label("Waiting for friends on Wi-Fi...", UiStyleC.TEXT_DIM, TEXT_SIZE))
	_box.add_child(_roster_scroll(true))
	var start := _touch_button("Start Action sandbox")
	start.disabled = not lobby.is_host or (online and lobby.room_code == "")
	start.pressed.connect(_on_host_start)
	var cancel := _touch_button("Cancel")
	cancel.pressed.connect(_show_menu)
	_box.add_child(_action_row([start, cancel]))


func _build_join() -> void:
	if _joining_ip != "":
		_box.add_child(UiMenu.label("Joining %s..." % _joining_ip, UiStyleC.TEXT_DIM, TEXT_SIZE))
		var cancel := _touch_button("Cancel")
		cancel.pressed.connect(_show_join_listen)
		_box.add_child(cancel)
		return
	_box.add_child(UiMenu.label("Nearby hosts", UiStyleC.HILITE, TITLE_SIZE))
	_box.add_child(UiMenu.label("Tap a host to join.", UiStyleC.TEXT_DIM, TEXT_SIZE))
	if _hosts.is_empty():
		_box.add_child(UiMenu.label("Searching...", UiStyleC.TEXT_DIM, TEXT_SIZE))
	else:
		for ip in _hosts.keys():
			var info: Dictionary = _hosts[ip]
			var line := "%s  (%d/%d)" % [str(info.get("name", "?")), int(info.get("players", 0)), Protocol.MAX_PLAYERS]
			var btn := _touch_button(line)
			btn.pressed.connect(func() -> void: _join_host(ip))
			_box.add_child(btn)
	var back := _touch_button("Back")
	back.pressed.connect(_show_menu)
	_box.add_child(back)


func _build_join_code() -> void:
	if _joining_code != "":
		_box.add_child(UiMenu.label("Joining room %s..." % _joining_code, UiStyleC.TEXT_DIM, TEXT_SIZE))
		var cancel := _touch_button("Cancel")
		cancel.pressed.connect(_show_join_code)
		_box.add_child(cancel)
		return
	_box.add_child(UiMenu.label("Join online", UiStyleC.HILITE, TITLE_SIZE))
	_box.add_child(UiMenu.label("Enter the %d-character room code." % Protocol.ROOM_CODE_LENGTH, UiStyleC.TEXT_DIM, TEXT_SIZE))
	_code_edit = LineEdit.new()
	_code_edit.max_length = Protocol.ROOM_CODE_LENGTH
	_code_edit.placeholder_text = "ROOM CODE"
	_code_edit.virtual_keyboard_enabled = true
	_code_edit.custom_minimum_size = Vector2(0.0, float(touch_min_height_px()))
	_code_edit.add_theme_stylebox_override("normal", UiMenu.window_style(UiStyleC.BORDER_DARK, 1.0))
	_code_edit.add_theme_stylebox_override("focus", UiMenu.window_style(UiStyleC.MAGENTA, 1.0))
	_code_edit.add_theme_color_override("font_color", UiStyleC.TEXT)
	_code_edit.add_theme_color_override("caret_color", UiStyleC.MAGENTA)
	_box.add_child(_code_edit)
	var go := _touch_button("Join")
	go.disabled = true
	go.pressed.connect(func() -> void: _submit_code())
	_box.add_child(go)
	_code_edit.text_changed.connect(func(t: String) -> void: _on_code_changed(t, go))
	_code_edit.text_submitted.connect(func(_t: String) -> void: _submit_code())
	var back := _touch_button("Back")
	back.pressed.connect(_show_menu)
	_box.add_child(back)


func _on_code_changed(raw: String, go: Button) -> void:
	var clean := Protocol.filter_room_code(raw)
	if clean != raw:
		_code_edit.text = clean
		_code_edit.caret_column = clean.length()
	go.disabled = not Protocol.is_room_code(clean)


func _submit_code() -> void:
	if _code_edit == null:
		return
	var code := Protocol.filter_room_code(_code_edit.text)
	if Protocol.is_room_code(code):
		# Toetsenbord van de telefoon dicht, anders ligt het over de joystick in de hal.
		_code_edit.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
		_join_online(code)


func _build_message() -> void:
	var msg := UiMenu.label(_message, UiStyleC.TEXT, TEXT_SIZE)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(msg)
	if hall_mode:
		# In de online hal: terug naar Host/Join (vanuit het menu kan je nog naar de titel).
		var back := _touch_button("Back")
		back.pressed.connect(_show_menu)
		_box.add_child(back)
		return
	var ok := _touch_button("Back to title")
	ok.pressed.connect(_leave_to_title)
	_box.add_child(ok)


static func touch_min_height_px() -> int:
	return int(ceil(UiTouchC.TOUCH_MIN))


func _touch_button(text: String) -> Button:
	var btn := UiMenu.button(text)
	var normal: StyleBoxFlat = UiStyleC.panel("button")
	var focus: StyleBoxFlat = UiStyleC.panel("button", UiStyleC.BORDER)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", focus)
	btn.add_theme_stylebox_override("focus", focus)
	var h := float(touch_min_height_px())
	btn.custom_minimum_size = Vector2(0.0, maxf(btn.custom_minimum_size.y, h))
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return btn


func all_touch_buttons() -> Array[Button]:
	var out: Array[Button] = []
	_collect_buttons(_box, out)
	return out


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node)
	for child in node.get_children():
		_collect_buttons(child, out)


func _roster_scroll(host_view: bool) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var roster := VBoxContainer.new()
	roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster.add_theme_constant_override("separation", 2)
	_add_roster_rows(host_view, roster)
	scroll.add_child(roster)
	return scroll


func _action_row(buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for btn in buttons:
		if btn is Button:
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(btn)
	return row


func _add_roster_rows(host_view: bool, parent: VBoxContainer = null) -> void:
	var box := parent if parent != null else _box
	for slot in Protocol.MAX_PLAYERS:
		var cid := lobby.character_at(slot)
		var who := _seat_label(slot)
		if who == "":
			who = "Empty"
		var prefix := "Seat %d: " % slot
		if host_view and slot == Protocol.HOST_SLOT:
			prefix = "Host: "
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var portrait := LobbyPortrait.new()
		portrait.name = "SeatPortrait%d" % slot
		portrait.set_seat(cid, _seat_role(slot, cid))
		portrait.set_look(_seat_look(slot))
		row.add_child(portrait)
		var label := UiMenu.label(prefix + who, UiStyleC.TEXT_DIM if who == "Empty" else UiStyleC.TEXT, TEXT_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		box.add_child(row)


func _seat_label(slot: int) -> String:
	var cid := lobby.character_at(slot)
	if cid == "":
		return ""
	return _hero_name(cid)


## Look voor het portret: uit de seat-data (protocol v2), voor de eigen stoel anders uit
## het hal-profiel. null = geen look, dan blijft het vaste heldenportret staan.
func _seat_look(slot: int) -> Variant:
	if lobby.character_at(slot) == "":
		return null
	for row in lobby.slots:
		if int(row.get("slot", Protocol.NO_SLOT)) != slot:
			continue
		var look: Variant = row.get("look", null)
		if look is PackedByteArray and not (look as PackedByteArray).is_empty():
			return look
	if slot == lobby.local_slot and hall_profile.has("look"):
		return hall_profile["look"]
	return null


func _seat_role(slot: int, character_id: String) -> String:
	var role := SeatRoles.role_of(character_id)
	if role != "":
		return role
	if slot >= 0 and slot < Protocol.ROSTER.size():
		return SeatRoles.role_of(Protocol.ROSTER[slot])
	return ""


func _hero_name(character_id: String) -> String:
	for row in GameData.HEROES:
		if str(row.get("id", "")) == character_id:
			return str(row.get("name", character_id))
	return character_id


func _host_display_name() -> String:
	var n := str(GameState.player_name).strip_edges()
	if n == "":
		return "Dax"
	return Protocol.clean_name(n)


func _guest_display_name() -> String:
	return Protocol.clean_name(str(GameState.player_name))


func _on_host_found(info: Dictionary) -> void:
	var ip := str(info.get("ip", ""))
	if ip == "":
		return
	_hosts[ip] = info
	if _screen == Screen.JOIN and _joining_ip == "":
		_rebuild()


func _join_host(ip: String) -> void:
	_joining_ip = ip
	discovery.stop()
	_rebuild()
	var err := lobby.join_session(ip, "", _guest_display_name())
	if err != OK:
		_joining_ip = ""
		_show_message(Protocol.net_error_text("Could not connect", err, Protocol.ENET_PORT))
		return
	GameState.coop_register_lobby(lobby, null)


func _on_assigned(_slot: int, _character_id: String) -> void:
	if _is_join_screen():
		_joining_ip = ""
		_joining_code = ""
		_rebuild_join_guest()


func _is_join_screen() -> bool:
	return _screen == Screen.JOIN or _screen == Screen.JOIN_CODE


func _on_roster_changed() -> void:
	if lobby.is_host and lobby.transport == LanLobby.Transport.LAN:
		discovery.set_player_count(lobby.player_count())
		if lobby.player_count() >= Protocol.MAX_PLAYERS:
			discovery.stop()
	if _screen == Screen.HOST:
		_rebuild()
	if _is_join_screen() and lobby.phase == LanLobby.Phase.IN:
		_rebuild_join_guest()


func _rebuild_join_guest() -> void:
	_clear_box()
	_box.add_child(UiMenu.label("Joined %s" % _hero_name(lobby.local_character), UiStyleC.HILITE, TITLE_SIZE))
	_box.add_child(_roster_scroll(false))
	_box.add_child(UiMenu.label("Waiting for the host to start...", UiStyleC.TEXT_DIM, TEXT_SIZE))
	var leave := _touch_button("Leave")
	leave.pressed.connect(_show_menu)
	_box.add_child(leave)


func _on_refused(reason: int) -> void:
	var text := str(Protocol.REFUSE_TEXT.get(reason, "Could not join."))
	if lobby.transport == LanLobby.Transport.RELAY and reason == Protocol.Refuse.TIMEOUT:
		text = Protocol.relay_error_text(lobby.relay_reason)
	_joining_ip = ""
	_joining_code = ""
	_show_message(text)


func _on_link_lost() -> void:
	if lobby.transport == LanLobby.Transport.RELAY and lobby.relay_reason != "":
		_show_message(Protocol.relay_error_text(lobby.relay_reason))
		return
	_show_message("Connection lost.")


func _on_session_ended(reason: String) -> void:
	_teardown_net()
	GameState.coop_role = ""
	_show_message(GameState.coop_session_end_message(reason))


func _on_host_start() -> void:
	if hall_mode or folded:
		return
	if not lobby.is_host:
		return
	discovery.stop()
	_persist_net_nodes()
	lobby.host_start_game()
	await GameState.start_som_coop_host()


func _on_start_game_received() -> void:
	if hall_mode or folded:
		return
	discovery.stop()
	_persist_net_nodes()
	await GameState.start_som_coop_guest(lobby.local_character)


func _persist_net_nodes() -> void:
	if lobby.get_parent() != GameState:
		lobby.reparent(GameState)
	if discovery.get_parent() != GameState:
		discovery.reparent(GameState)
	GameState.coop_register_lobby(lobby, discovery)
	handed_off = true


func _end_host_session(reason: String) -> void:
	if not lobby.is_host:
		return
	lobby.broadcast_session_end(reason)
	_teardown_net()
	GameState.coop_role = ""
	_show_message(GameState.coop_session_end_message(reason))


func _on_back() -> void:
	if _screen == Screen.MENU:
		_leave_to_title()
	else:
		_show_menu()


func _leave_to_title() -> void:
	GameState.exit_mp()
	GameState.coop_end_session()
	_teardown_net()
	leave_requested.emit()
	if not is_inside_tree():
		return
	if ReleaseFlags.coop_only_mode() or get_parent() == get_tree().root:
		get_tree().change_scene_to_file(GameState.TITLE_SCENE)

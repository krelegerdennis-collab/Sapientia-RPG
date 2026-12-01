extends Node
## Co-op "Terug naar lobby" (EAZYD-relaytest): na de run terug in DEZELFDE kamer, niet in Host/Join.
## Runner-only (geen CI-matrix): godot --path . -- --lobbyreturntest
## Of: GODOT=... .github/scripts/run_suite.sh lobbyreturntest   (start zelf de Node-relay uit relay/)
## Host = online hal / online run als hoofdscène; gast = een losse LanLobby (protocol v2) in dit proces.
## Rondes: host-knop, gast-verzoek, run klaar (uitgang), gast weg (host alleen -> melding),
## en hal-Verlaten blijft hard (kamer dicht, gast krijgt host_left).

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const LobbyScript := preload("res://scripts/net/lan_lobby.gd")
const RunScene := preload("res://scripts/online/online_run_scene.gd")
const HAL_SCENE := "res://scenes/coop/online_hal.tscn"
const RELAY_DIR := "res://relay"
const STEP := 15.0

var failures := 0
var passes := 0
var _relay_pid := 0
var _port := 0
var _url := ""
var _guest: LanLobby
var _guest_ends: Array[String] = []
var _code := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func wait_until(pred: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if pred.call():
			return true
		await get_tree().process_frame
	return pred.call()


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _run() -> void:
	_protocol_checks()
	if await _start_relay():
		await _rounds()
	else:
		check("relay beschikbaar", false)
	_stop_all()
	await _frames(4)
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


# --- zonder netwerk ------------------------------------------------------------

func _protocol_checks() -> void:
	check("return_to_lobby is zacht", Protocol.session_end_is_soft(Protocol.SESSION_END_RETURN_TO_LOBBY))
	check("run_done is zacht", Protocol.session_end_is_soft(Protocol.SESSION_END_RUN_DONE))
	check("host_left blijft hard", not Protocol.session_end_is_soft("host_left"))
	check("host_paused blijft hard", not Protocol.session_end_is_soft(Protocol.SESSION_END_HOST_PAUSED))
	check("onbekende reden blijft hard", not Protocol.session_end_is_soft("ended") and not Protocol.session_end_is_soft(""))
	var lob: LanLobby = LobbyScript.new()
	add_child(lob)
	check("los: request_return_to_lobby zonder kamer stuurt niets", not lob.request_return_to_lobby())
	lob.start_body = {"seed": 1}
	lob.reset_round()
	check("reset_round wist de START_GAME-body", lob.start_body.is_empty())
	lob.queue_free()


# --- host (hal/run) + gast (losse lobby) ---------------------------------------

func _rounds() -> void:
	OS.set_environment(Protocol.RELAY_URL_ENV, _url)
	var store := Profile.new()
	if not store.has_slot(0):
		store.create_slot(0, "Host", "priest")
	get_tree().change_scene_to_file(HAL_SCENE)
	await _frames(4)
	var hal := _hal()
	check("host: online hal is de hoofdscène", hal != null)
	if hal == null:
		return
	_code = await _host_room(hal)
	if _code == "":
		return
	if not await _join_guest():
		return

	# Ronde 1: host drukt "Back to lobby" in de run.
	var run := await _start_run("1")
	if run == null:
		return
	run.leave_button().pressed.emit()
	await _expect_room("ronde 1 (host-knop)", Protocol.SESSION_END_RETURN_TO_LOBBY, 2, "")

	# Ronde 2: gast drukt "Back to lobby" (verzoek naar de host): iedereen terug, kamer blijft.
	run = await _start_run("2")
	if run == null:
		return
	check("ronde 2: gast stuurt het verzoek", _guest.request_return_to_lobby())
	await _expect_room("ronde 2 (gast-verzoek)", Protocol.SESSION_END_RETURN_TO_LOBBY, 2, "")

	# Ronde 3: run klaar via de uitgang: zelfde kamer, met de run-klaar-melding.
	run = await _start_run("3")
	if run == null:
		return
	run.room_exit("uitgang", "")
	await _expect_room("ronde 3 (run klaar)", Protocol.SESSION_END_RUN_DONE, 2, RunScene.MSG_RUN_DONE)

	# Ronde 4 (bug 2): gast gaat als eerste echt weg; host blijft niet alleen in de run.
	run = await _start_run("4")
	if run == null:
		return
	_guest.leave_session()
	var back := await wait_until(func() -> bool:
		var h := _hal()
		return h != null and h.lobby != null and h.resumed
	, STEP)
	check("ronde 4: host automatisch terug in de kamer na vertrek van de gast", back)
	hal = _hal()
	if hal == null:
		return
	check("ronde 4: zelfde kamercode, host alleen in de kamer", hal.lobby.room_code == _code and hal.lobby.player_count() == 1 and hal.lobby.phase == LanLobby.Phase.IN)
	check("ronde 4: melding 'De andere speler is weggegaan.'", hal.last_notice == "De andere speler is weggegaan.")
	var notice := hal.find_child("HallNotice", true, false) as Label
	check("ronde 4: melding staat in beeld", notice != null and notice.visible and notice.text == hal.last_notice)
	check("ronde 4: geen run meer actief", not OnlineDlsRun.active and GameState.coop_role == "")

	# Ronde 5: hal-Verlaten blijft hard: kamer dicht, gast krijgt host_left, Host/Join-menu terug.
	if not await _join_guest():
		return
	var kept := hal.lobby
	(hal.button_named("LeaveButton") as Button).pressed.emit()
	await _frames(2)
	check("ronde 5: host Verlaten -> Host/Join-menu, geen kamer meer", _menu_open(hal) and hal.lobby == null and not hal.resumed)
	var told := await wait_until(func() -> bool:
		return _guest.phase == LanLobby.Phase.LOST and _guest_ends.has("host_left")
	, STEP)
	check("ronde 5: gast krijgt host_left (hard), verbinding weg", told)
	await _frames(3)
	check("ronde 5: opgepakte kamer is dicht en vrijgegeven", not is_instance_valid(kept))
	var reg := GameState.coop_lobby()
	check("ronde 5: GameState wijst weer naar de (lege) lobby van het code-scherm", reg != null and reg.phase == LanLobby.Phase.IDLE and reg != kept)
	# Daarna gewoon opnieuw hosten vanuit hetzelfde menu (geen soft lock).
	var code2 := await _host_room(hal)
	check("ronde 5: daarna opnieuw hosten lukt", code2 != "")


func _host_room(hal: OnlineHal) -> String:
	var screen := hal.find_child("CodeScreen", true, false) as CoopLobbyScreen
	var btn: Button = null
	if screen != null:
		for b in screen.all_touch_buttons():
			if str(b.get_meta("label", "")) == "Host online":
				btn = b
	check("host: Host online-knop", btn != null)
	if btn == null:
		return ""
	btn.pressed.emit()
	var hosted := await wait_until(func() -> bool: return hal.lobby != null and hal.lobby.room_code != "", STEP)
	check("host: kamercode", hosted)
	return hal.lobby.room_code if hosted else ""


func _join_guest() -> bool:
	if _guest != null and is_instance_valid(_guest):
		_guest.close()
		_guest.queue_free()
	_guest_ends.clear()
	_guest = LobbyScript.new()
	_guest.name = "GuestLobby"
	add_child(_guest)
	_guest.session_ended.connect(func(reason: String) -> void: _guest_ends.append(reason))
	var err := _guest.join_relay_v2(_url, _code, _guest_profile())
	check("gast: join_relay_v2 start", err == OK)
	var joined := await wait_until(func() -> bool:
		var h := _hal()
		return _guest.phase == LanLobby.Phase.IN and _guest.local_slot == 1 and h != null and h.lobby != null and h.lobby.player_count() == 2
	, STEP)
	check("gast: in de kamer (stoel 1)", joined)
	return joined


func _start_run(tag: String) -> OnlineRunScene:
	var hal := _hal()
	if hal == null:
		check("ronde %s: hal aanwezig" % tag, false)
		return null
	_guest_ends.clear()
	if not hal.lobby.seat_ready(hal.lobby.local_slot):
		hal.toggle_ready()
	_guest.set_ready(true)
	var ready := await wait_until(func() -> bool: return hal.start_enabled(), STEP)
	check("ronde %s: host en gast Ready, Start aan" % tag, ready)
	if not ready or not hal.press_start():
		check("ronde %s: Start" % tag, false)
		return null
	var live := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.is_live()
	, STEP)
	check("ronde %s: host in de online run" % tag, live)
	return _run_scene() if live else null


func _expect_room(tag: String, reason: String, players: int, notice: String) -> void:
	var back := await wait_until(func() -> bool:
		var h := _hal()
		return h != null and h.lobby != null and h.resumed and _guest_ends.has(reason)
	, STEP)
	check("%s: host terug in de online hal, gast kreeg %s" % [tag, reason], back)
	var hal := _hal()
	if hal == null or hal.lobby == null:
		return
	check("%s: zelfde kamer (code %s), %d spelers, verbinding open" % [tag, _code, players],
			hal.lobby.room_code == _code and hal.lobby.player_count() == players and hal.lobby.phase == LanLobby.Phase.IN)
	check("%s: geen Host/Join-menu (kamer-HUD staat)" % tag, not _menu_open(hal) and hal.button_named("StartButton") != null and hal.button_named("StartButton").is_visible_in_tree())
	check("%s: nieuwe ronde: niet gestart, ready gewist" % tag, not hal.started and not hal.start_enabled() and not hal.lobby.seat_ready(0) and not hal.lobby.seat_ready(1))
	check("%s: gast blijft in de kamer (stoel 1, geen ready)" % tag, _guest.phase == LanLobby.Phase.IN and _guest.local_slot == 1 and not _guest.seat_ready(1))
	check("%s: run en co-op-rol opgeruimd" % tag, not OnlineDlsRun.active and GameState.coop_role == "" and GameState.coop_lobby() == hal.lobby)
	check("%s: melding '%s'" % [tag, notice], hal.last_notice == notice)
	# Zelfde gast-poppetje in de hal, en de hal-sync loopt weer (snapshots van de host).
	var seated := await wait_until(func() -> bool: return hal.body_at(1) != null and hal.body_at(0) != null, STEP)
	check("%s: host en gast staan weer in de hal" % tag, seated)
	hal.last_notice = ""


func _guest_profile() -> Dictionary:
	return {
		"uid": "b2c3d4e5",
		"name": "Dex",
		"class": "warrior",
		"look": {"body": 0, "skin": 1, "hair": 2, "hair_color": 3, "top": 1, "top_color": 2,
				"bottom": 1, "bottom_color": 3, "head": 1, "class": "warrior"},
	}


func _hal() -> OnlineHal:
	return get_tree().current_scene as OnlineHal


func _run_scene() -> OnlineRunScene:
	return get_tree().current_scene as OnlineRunScene


func _menu_open(hal: OnlineHal) -> bool:
	var screen := hal.find_child("CodeScreen", true, false) as CoopLobbyScreen
	return screen != null and screen.visible and not screen.folded and screen._screen == CoopLobbyScreen.Screen.MENU


# --- relay -------------------------------------------------------------------

func _start_relay() -> bool:
	var dir := ProjectSettings.globalize_path(RELAY_DIR)
	var out: Array = []
	if OS.execute("node", ["--version"], out) != 0:
		check("node gevonden", false)
		return false
	if not DirAccess.dir_exists_absolute(dir.path_join("node_modules/ws")):
		var npm_out: Array = []
		var code := OS.execute("npm", ["ci", "--prefix", dir, "--no-audit", "--no-fund", "--silent"], npm_out, true)
		check("npm ci in relay/", code == 0)
		if code != 0:
			return false
	_port = _free_port()
	if _port == 0:
		check("vrije poort", false)
		return false
	OS.set_environment("RELAY_QUIET", "1")
	_relay_pid = OS.create_process("node", [dir.path_join("server.js"), "--port=%d" % _port])
	_url = "ws://127.0.0.1:%d" % _port
	var up := await wait_until(_relay_accepts, 10.0)
	check("relay luistert", up)
	return up


func _free_port() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6061
	for _i in 40:
		var port := rng.randi_range(50000, 58000)
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return 0


func _relay_accepts() -> bool:
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host("127.0.0.1", _port) != OK:
		return false
	var left := 50
	while left > 0 and peer.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		peer.poll()
		left -= 1
		OS.delay_msec(10)
	var ok := peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
	peer.disconnect_from_host()
	return ok


func _stop_all() -> void:
	if _guest != null and is_instance_valid(_guest):
		_guest.close()
		_guest.queue_free()
	var hal := _hal()
	if hal != null and hal.lobby != null:
		hal.leave()
	if _relay_pid > 0:
		OS.kill(_relay_pid)
		_relay_pid = 0
	OS.unset_environment(Protocol.RELAY_URL_ENV)

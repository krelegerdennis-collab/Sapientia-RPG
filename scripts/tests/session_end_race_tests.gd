extends Node
## Gestuurde race: een SESSION_END dat al bij de gast is aangekomen mag nooit verliezen van de link-lost die er
## direct op volgt (host sluit na het versturen; relay stuurt control "closed/host_left" + sluit de verbinding).
## Online (relay): de gast verwerkt zijn frames pas veel later (trage VM), dus data-frame, 'closed' en WS-close
## liggen allemaal tegelijk klaar. Runner-only: godot --path . -- --sessionendracetest
## Of: GODOT=... .github/scripts/run_suite.sh sessionendracetest   (Node >= 20; npm ci in relay/ gebeurt zo nodig vanzelf)

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")

const STEP := 5.0
const RELAY_DIR := "res://relay"

var failures := 0
var passes := 0
var _relay_pid := 0
var _port := 0
var _url := ""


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
	var left := seconds
	while left > 0.0:
		if pred.call():
			return true
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		left -= float(Time.get_ticks_msec() - before) / 1000.0
	return pred.call()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	if await _start_relay():
		await _scenario("A: gast bevroren, daarna normaal verwerken", 0, 1.2)
		await _scenario("B: gast bevroren, eerst losse peer-polls (zoals send/Session), dan verwerken", 1, 1.2)
		await _scenario("C: gast bevroren, data-frame meteen gelezen maar pas later verwerkt", 2, 1.2)
		await _scenario("D: gast 3 s bevroren (zoals de 5-6 s stall van PLAYTEST)", 0, 3.0)
	_stop_relay()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


## mode 0: set_process(false) tot alles klaarligt, dan weer aan.
## mode 1: idem, maar vóór het weer aanzetten pollt iets anders (zoals een send of een sessie) de peer 3x.
## mode 2: de peer wordt gepolld (frames gelezen) terwijl de lobby het pakket nog niet verwerkt.
func _scenario(name: String, mode: int, freeze_s: float) -> void:
	var host := Lobby.new()
	host.name = "RaceHost"
	add_child(host)
	var guest := Lobby.new()
	guest.name = "RaceGuest"
	add_child(guest)
	check("%s: host_relay" % name, host.host_relay(_url, "Dax") == OK)
	await wait_until(func() -> bool: return host.room_code != "", STEP)
	check("%s: gast joint" % name, guest.join_relay(_url, host.room_code, "", "Seren") == OK)
	var joined := await wait_until(func() -> bool: return guest.local_slot == 1 and host.player_count() == 2, STEP)
	check("%s: gast heeft een stoel" % name, joined)
	var events: Array[String] = []
	guest.session_ended.connect(func(reason: String) -> void: events.append("session_ended:%s" % reason))
	guest.link_lost.connect(func() -> void: events.append("link_lost"))
	# De gast verwerkt even niets (trage frame).
	guest.set_process(false)
	host.broadcast_session_end(Protocol.SESSION_END_HOST_PAUSED)
	host.close()
	# Wacht tot het data-frame, 'closed' en de WS-close bij de gast klaarliggen (de relay sluit zijn kant pas als de client sluit of na het plafond).
	await get_tree().create_timer(freeze_s).timeout
	if mode == 1:
		for i in 3:
			guest.enet_peer().poll()
	elif mode == 2:
		guest.enet_peer().poll()
		await _frames(2)
	guest.set_process(true)
	await wait_until(func() -> bool: return not events.is_empty(), STEP)
	await _frames(8)
	print("INFO  %s: gebeurtenissen=%s" % [name, str(events)])
	check("%s: SESSION_END komt aan als eerste gebeurtenis" % name, not events.is_empty() and events[0] == "session_ended:%s" % Protocol.SESSION_END_HOST_PAUSED)
	check("%s: geen link_lost vóór of naast het SESSION_END" % name, not events.has("link_lost"))
	guest.close()
	host.queue_free()
	guest.queue_free()
	await _frames(2)


# --- relay starten en stoppen (zoals relay_tests.gd) -----------------------------------

func _start_relay() -> bool:
	var dir := ProjectSettings.globalize_path(RELAY_DIR)
	var out: Array = []
	var node_ok := OS.execute("node", ["--version"], out) == 0
	check("node gevonden", node_ok)
	if not node_ok:
		return false
	if not DirAccess.dir_exists_absolute(dir.path_join("node_modules/ws")):
		var npm_out: Array = []
		var code := OS.execute("npm", ["ci", "--prefix", dir, "--no-audit", "--no-fund", "--silent"], npm_out, true)
		check("npm ci in relay/", code == 0)
		if code != 0:
			return false
	_port = _free_port()
	check("vrije poort gevonden", _port > 0)
	if _port == 0:
		return false
	OS.set_environment("RELAY_QUIET", "1")
	_relay_pid = OS.create_process("node", [dir.path_join("server.js"), "--port=%d" % _port])
	check("relay-proces gestart", _relay_pid > 0)
	if _relay_pid <= 0:
		return false
	_url = "ws://127.0.0.1:%d" % _port
	var up := await wait_until(_relay_accepts_tcp, 10.0)
	check("relay luistert op poort %d" % _port, up)
	return up


func _free_port() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 40:
		var port := rng.randi_range(41000, 49000)
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return 0


func _relay_accepts_tcp() -> bool:
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host("127.0.0.1", _port) != OK:
		return false
	for i in 50:
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			break
		OS.delay_msec(10)
	var ok := tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED
	tcp.disconnect_from_host()
	return ok


func _stop_relay() -> void:
	if _relay_pid > 0:
		OS.kill(_relay_pid)
		_relay_pid = 0

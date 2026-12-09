extends Node
## MP-split fase 12 PR C: gast-stat-refresh midden in de lobby. Runner-only:
##   godot --path . -- --mpgueststatrefreshtest
## Dekt: een gast met een stoel stuurt zijn nieuwe stat in het BESTAANDE HELLO-pakket (geen nieuw pakket of veld, VERSION_ONLINE
## blijft 2); de host saneert (MpStatKey), werkt alleen de stat van die stoel bij en stuurt ROSTER opnieuw; alle gasten zien het.
## Hostiele/rare gevallen worden stil genegeerd (andere uid/klasse, geen stat, kapotte look, naam-wissel, te snel, geen stoel).
## Compatibiliteit: het HELLO-pakket van een verversing heeft dezelfde vorm als de eerste HELLO, en een host van vóór PR C
## negeert HELLO van een peer met stoel (dat is dezelfde vroege return die er altijd al was).
## Echte relay (node). Schrijft geen voortgang.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")

const RELAY_DIR := "res://relay"
const STEP := 8.0
const HOST_UID := "c12a0001"
const MAGE_T2 := "mp_mage_wapen_t2"
const MAGE_T3 := "mp_mage_wapen_t3"
const HOST_PROFILE := {"uid": HOST_UID, "name": "Host", "class": "warrior", "stat": {"lv": 20, "eq": []}, "look": {
	"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
	"bottom": 0, "bottom_color": 2, "head": 0, "class": "warrior"}}

var failures := 0
var passes := 0
var _relay_pid := 0
var _port := 0
var _url := ""
var _nodes: Array[Node] = []


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_guest_stat_refresh_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	_wire_shape()
	_host_rules()
	_guest_rules()
	if await _start_relay():
		await _relay_flow()
	_stop_relay()
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- wire: geen nieuw pakket, geen versie-bump ----------------------------------------------------

func _norm(uid: String, class_id: String, stat: Variant) -> Dictionary:
	var look := {"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
		"bottom": 0, "bottom_color": 2, "head": 0, "class": class_id}
	var p := {"uid": uid, "name": "Neo", "class": class_id, "look": look}
	if stat != null:
		p["stat"] = stat
	return Codec.normalize_profile(p)


func _wire_shape() -> void:
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	var first := Codec.hello_body(_norm("c12a0002", "mage", {"lv": 9, "eq": []}))
	var again := Codec.hello_body(_norm("c12a0002", "mage", {"lv": 20, "eq": [MAGE_T2]}))
	check("een verversing is een gewone HELLO: dezelfde sleutels als de eerste HELLO (geen nieuw veld)",
			first.keys() == again.keys() and Protocol.Kind.HELLO == 1)
	check("de Kind-lijst is niet uitgebreid door PR C (COLO_STATE = 17 blijft het laatste type)", Protocol.Kind.COLO_STATE == 17 and Protocol.Kind.values().max() == 17)


# --- host: wat er met een HELLO van een peer met stoel gebeurt -----------------------------------

func _stub_host() -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	var look := {"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
		"bottom": 0, "bottom_color": 2, "head": 0, "class": "mage"}
	var n := _norm("c12a0002", "mage", {"lv": 9, "eq": []})
	lob.slots.assign([
		{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "name": "Host", "class": "warrior",
			"wire_controller": "local", "caps": ["colo"], "stat": {"lv": 20, "eq": []}},
		{"slot": 1, "seat": 1, "peer_id": 7, "uid": "c12a0002", "name": "Neo", "class": "mage", "wire_controller": "remote",
			"caps": ["colo"], "stat": {"lv": 9, "eq": []}, "look": n.get("look", PackedByteArray())},
	])
	add_child(lob)
	_nodes.append(lob)
	return lob


func _hello(uid: String, class_id: String, stat: Variant, extra: Dictionary = {}) -> Dictionary:
	var n := _norm(uid, class_id, stat)
	var body := Codec.hello_body(n) if bool(n.get("ok", false)) else {"uid": uid, "class": class_id}
	for k in extra:
		body[k] = extra[k]
	return body


func _row(lob: LanLobby, peer: int) -> Dictionary:
	for r in lob.slots:
		if int(r.get("peer_id", -1)) == peer:
			return r
	return {}


func _stat_of(lob: LanLobby, peer: int) -> Dictionary:
	return (_row(lob, peer).get("stat", {}) as Dictionary)


func _host_rules() -> void:
	var lob := _stub_host()
	var rc := [0]
	lob.roster_changed.connect(func() -> void: rc[0] += 1)
	var good := _hello("c12a0002", "mage", {"lv": 20, "eq": [MAGE_T2]})
	lob._stat_refresh_bucket.erase(7)
	check("host: re-HELLO met nieuwe stat van de eigen stoel werkt de stat bij", lob._on_stat_refresh(7, good)
			and _stat_of(lob, 7) == {"lv": 20, "eq": [MAGE_T2]} and rc[0] == 1)
	check("host: dezelfde stat nog eens = geen wijziging", not lob._on_stat_refresh(7, good) and rc[0] == 1)
	lob._on_hello_v2(7, _hello("c12a0002", "mage", {"lv": 20, "eq": [MAGE_T3]}))
	check("host: via _on_hello_v2 (het echte pad) komt de verversing ook door; stoel en aantal stoelen gelijk",
			_stat_of(lob, 7) == {"lv": 20, "eq": [MAGE_T3]} and lob.slots.size() == 2 and int(_row(lob, 7)["slot"]) == 1)
	var before: Dictionary = _row(lob, 7).duplicate(true)
	# naam/klasse/look/caps in de HELLO veranderen niets behalve de stat
	var other := _hello("c12a0002", "mage", {"lv": 20, "eq": [MAGE_T2]})
	other["name"] = "Mallory"
	other["caps"] = []
	lob._on_hello_v2(7, other)
	var after := _row(lob, 7)
	check("host: alleen de stat verandert (naam, klasse, caps, look, controller blijven)", after["name"] == before["name"]
			and after["class"] == "mage" and after["caps"] == before["caps"] and after["wire_controller"] == "remote"
			and after["look"] == before["look"] and _stat_of(lob, 7) == {"lv": 20, "eq": [MAGE_T2]})
	var stat_now: Dictionary = _stat_of(lob, 7).duplicate(true)
	lob._on_hello_v2(7, _hello("c12a0001", "mage", {"lv": 30, "eq": []}))
	check("host: andere uid (spoof van een ander) wordt genegeerd", _stat_of(lob, 7) == stat_now)
	lob._on_hello_v2(7, _hello("c12a0002", "warrior", {"lv": 30, "eq": []}))
	check("host: andere klasse dan de stoel wordt genegeerd", _stat_of(lob, 7) == stat_now and str(_row(lob, 7)["class"]) == "mage")
	var nostat := _hello("c12a0002", "mage", null)
	check("host: HELLO zonder stat verandert niets (oude client)", not lob._on_stat_refresh(7, nostat) and _stat_of(lob, 7) == stat_now)
	var bad_look := _hello("c12a0002", "mage", {"lv": 30, "eq": []})
	bad_look["look"] = "kapot"
	check("host: kapotte look = ongeldige HELLO, stil genegeerd (geen refuse, stoel blijft)", not lob._on_stat_refresh(7, bad_look)
			and _stat_of(lob, 7) == stat_now and lob.slots.size() == 2)
	check("host: een gast kan de stat van de host niet zetten (peer 1 = host-id wordt genegeerd)",
			not lob._on_stat_refresh(Protocol.HOST_PEER_ID, good) and _stat_of(lob, Protocol.HOST_PEER_ID) == {"lv": 20, "eq": []})
	check("host: onbekende peer zonder stoel verandert geen rij", not lob._on_stat_refresh(99, good))
	lob._stat_refresh_bucket.erase(7)  # de emmer is hierboven bewust leeggemaakt; hier testen we alleen het saneren
	var forged := _hello("c12a0002", "mage", {"lv": 5, "eq": ["mp_mage_wapen_t5"]})
	lob._on_hello_v2(7, forged)
	check("host: valse T5 op lv 5 wordt gesaneerd zoals bij de eerste HELLO (lv 1, geen gear)", _stat_of(lob, 7) == {"lv": 1, "eq": []})
	lob._stat_refresh_bucket.erase(7)
	lob.phase = LanLobby.Phase.LOST
	check("host: buiten fase IN geen verversing", not lob._on_stat_refresh(7, good))
	lob.phase = LanLobby.Phase.IN
	# token bucket: een rits wisselende stats wordt begrensd (burst 6 + wat bijvulling), niet elke keer een ROSTER
	var peer_row := _row(lob, 7)
	peer_row["stat"] = {"lv": 9, "eq": []}
	lob._stat_refresh_bucket.erase(7)
	var accepted := 0
	for i in 30:
		var lv := 10 + i
		if lob._on_stat_refresh(7, _hello("c12a0002", "mage", {"lv": lv, "eq": []})):
			accepted += 1
	check("host: een rits van 30 wisselende HELLO's wordt begrensd (6 burst + bijvulling, hier %d)" % accepted, accepted >= 6 and accepted <= 9)
	# een legitieme korte reeks (kopen -> uitrusten -> inruilen) komt wel door
	var lob2 := _stub_host()
	var seq: Array = [{"lv": 20, "eq": [MAGE_T2]}, {"lv": 20, "eq": [MAGE_T3]}, {"lv": 21, "eq": [MAGE_T3]}]
	var all_ok := true
	for st in seq:
		all_ok = lob2._on_stat_refresh(7, _hello("c12a0002", "mage", st)) and all_ok
	check("host: drie snelle echte wijzigingen achter elkaar komen alle drie door", all_ok and _stat_of(lob2, 7) == seq[2])


# --- gast: refresh_own_stat ----------------------------------------------------------------------

func _guest_stub() -> LanLobby:
	var g: LanLobby = Lobby.new()
	g.protocol_version = Protocol.VERSION_ONLINE
	g.phase = LanLobby.Phase.IN
	g.local_slot = 1
	g._online_profile = _norm("c12a0002", "mage", {"lv": 9, "eq": []})
	g.slots.assign([{"slot": 1, "seat": 1, "peer_id": 0, "uid": "c12a0002", "class": "mage", "wire_controller": "remote", "stat": {"lv": 9, "eq": []}}])
	add_child(g)
	_nodes.append(g)
	return g


func _guest_rules() -> void:
	var g := _guest_stub()
	check("gast zonder verbinding (_peer null): niets versturen, niets wijzigen", not g.refresh_own_stat({"lv": 20, "eq": [MAGE_T2]})
			and (g._online_profile["stat"] as Dictionary) == {"lv": 9, "eq": []})
	var h := _stub_host()
	check("host kan refresh_own_stat niet gebruiken", not h.refresh_own_stat({"lv": 20, "eq": []}))
	var v1: LanLobby = Lobby.new()
	v1.phase = LanLobby.Phase.IN
	add_child(v1)
	_nodes.append(v1)
	check("LAN v1-lobby: geen stat-verversing", not v1.refresh_own_stat({"lv": 20, "eq": []}))


# --- echte relay ---------------------------------------------------------------------------------

func _packet(slot: Dictionary, stat: Variant = null) -> Dictionary:
	var class_id := str(slot.get("class", ""))
	var look: Dictionary = (slot.get("look", {}) as Dictionary).duplicate() if slot.get("look", {}) is Dictionary else {}
	look["class"] = class_id
	var p := {"uid": str(slot.get("uid", "")), "name": str(slot.get("name", "")), "class": class_id, "look": look}
	if stat != null:
		p["stat"] = stat
	return p


func _view(l: LanLobby, uid: String) -> Dictionary:
	for row in l.slots:
		if str(row.get("uid", "")) == uid and row.get("stat", null) is Dictionary:
			return (row["stat"] as Dictionary).duplicate(true)
	return {}


func _relay_flow() -> void:
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	store.create_slot(0, "Neo", "mage")
	store.create_slot(1, "Tess", "archer")
	var u1 := str(store.get_slot(0).get("uid", ""))
	var u2 := str(store.get_slot(1).get("uid", ""))
	var host := _lobby("RefHost")
	check("host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await _wait(_has_room.bind(host)):
		check("kamercode", false)
		return
	var g1 := _lobby("RefGuest1")
	g1.profile_store = store
	g1.join_relay_v2(_url, host.room_code, _packet(store.get_slot(0), {"lv": 20, "eq": []}))
	var g2 := _lobby("RefGuest2")
	g2.profile_store = store
	g2.join_relay_v2(_url, host.room_code, _packet(store.get_slot(1), {"lv": 20, "eq": []}))
	var full := await _wait(_all_in.bind(host, g1, g2))
	check("relay: host + 2 gasten in de lobby", full)
	if not full:
		return
	check("relay: eerst zien allen de start-stat van gast 1", await _wait(_view_is.bind(g2, u1, {"lv": 20, "eq": []})))
	# gast 1 koopt/rust uit
	var rc2 := [0]
	g2.roster_changed.connect(func() -> void: rc2[0] += 1)
	check("gast 1: refresh_own_stat verstuurt (nieuwe stat)", g1.refresh_own_stat({"lv": 20, "eq": [MAGE_T2]}))
	check("relay: de host ziet de nieuwe stat van gast 1 zonder rejoin", await _wait(_view_is.bind(host, u1, {"lv": 20, "eq": [MAGE_T2]})))
	check("relay: gast 2 ziet de stat van gast 1 (gast <-> gast)", await _wait(_view_is.bind(g2, u1, {"lv": 20, "eq": [MAGE_T2]})))
	check("relay: gast 1 ziet de eigen rij, host-roster is gelijk", _view(g1, u1) == {"lv": 20, "eq": [MAGE_T2]} and _view(host, u1) == _view(g1, u1))
	check("relay: andere rijen onaangetast (host en gast 2)", _view(g2, HOST_UID) == {"lv": 20, "eq": []} and _view(g2, u2) == {"lv": 20, "eq": []})
	var n_after: int = rc2[0]
	check("gast 1: dezelfde stat opnieuw = niets versturen", not g1.refresh_own_stat({"lv": 20, "eq": [MAGE_T2]}))
	await get_tree().create_timer(0.4).timeout
	check("relay: geen extra ROSTER bij gast 2 voor een niet-wijziging", rc2[0] == n_after)
	# volgorde: gast 2 en gast 1 kort na elkaar
	check("gast 2 en gast 1 wisselen kort na elkaar", g2.refresh_own_stat({"lv": 20, "eq": ["mp_archer_wapen_t2"]}) and g1.refresh_own_stat({"lv": 20, "eq": [MAGE_T3]}))
	check("relay: alle drie zien beide wijzigingen", await _wait(_both_changes_seen.bind(host, g1, g2, u1, u2)))
	# host wijzigt zichzelf: bestaand pad (PR B), blijft werken naast PR C
	var host_set := host.set_host_stat({"lv": 20, "eq": ["mp_warrior_wapen_t2"]})
	check("host: set_host_stat blijft bij beide gasten aankomen", host_set and await _wait(_host_change_seen.bind(g1, g2)))
	# vals: gast 1 stuurt een HELLO met de uid van gast 2 (spoof) en een vervalste stat
	var spoof := Codec.hello_body(Codec.normalize_profile(_packet(store.get_slot(1), {"lv": 30, "eq": []})))
	g1._send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, spoof, Protocol.VERSION_ONLINE)
	await get_tree().create_timer(0.5).timeout
	check("relay: een spoof-HELLO (uid van gast 2) verandert niets; niemand valt eruit", _view(host, u2) == {"lv": 20, "eq": ["mp_archer_wapen_t2"]}
			and host.player_count() == 3 and g1.phase == LanLobby.Phase.IN and g2.phase == LanLobby.Phase.IN)
	# vals: T5-wapen op lv 20 wordt door de host gesaneerd
	var forged_body := Codec.hello_body(g1._online_profile)
	forged_body["stat"] = {"lv": 5, "eq": ["mp_mage_wapen_t5"]}
	g1._send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, forged_body, Protocol.VERSION_ONLINE)
	check("relay: een vervalste stat (T5 op lv 5, rechtstreeks verstuurd): de host saneert naar lv 1 zonder gear; gast 2 ziet dat",
			await _wait(_sanitized_seen.bind(host, g2, u1)))
	# oude host (van vóór PR C) negeert een HELLO van een peer met stoel: simuleer door de HELLO naar een lobby te sturen
	# waarvan de peer al een stoel heeft; stoelen/WELCOME mogen niet verdubbelen.
	var seats := host.slots.size()
	g2._send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, Codec.hello_body(g2._online_profile), Protocol.VERSION_ONLINE)
	await get_tree().create_timer(0.4).timeout
	check("relay: een herhaalde HELLO maakt geen tweede stoel en gooit niemand eruit", host.slots.size() == seats and g2.phase == LanLobby.Phase.IN)
	# een gast vertrekt: de host ruimt de emmer op en de rest blijft werken
	g1.leave_session()
	var left := await _wait(_count_is.bind(host, 2))
	check("relay: gast 1 vertrekt, de rest blijft", left and not host._stat_refresh_bucket.has(2))
	var again := g2.refresh_own_stat({"lv": 20, "eq": []})
	check("relay: gast 2 kan nog verversen na het vertrek van gast 1", again and await _wait(_view_is.bind(host, u2, {"lv": 20, "eq": []})))


# --- hulp ----------------------------------------------------------------------------------------

func _has_room(h: LanLobby) -> bool:
	return h.room_code != ""


func _all_in(h: LanLobby, a: LanLobby, b: LanLobby) -> bool:
	return h.player_count() == 3 and a.phase == LanLobby.Phase.IN and b.phase == LanLobby.Phase.IN


func _count_is(h: LanLobby, n: int) -> bool:
	return h.player_count() == n


func _view_is(l: LanLobby, uid: String, want: Dictionary) -> bool:
	return _view(l, uid) == want


func _both_changes_seen(host: LanLobby, g1: LanLobby, g2: LanLobby, u1: String, u2: String) -> bool:
	var s2 := {"lv": 20, "eq": ["mp_archer_wapen_t2"]}
	var s1 := {"lv": 20, "eq": [MAGE_T3]}
	return _view(host, u2) == s2 and _view(host, u1) == s1 and _view(g1, u2) == s2 and _view(g2, u1) == s1


func _host_change_seen(g1: LanLobby, g2: LanLobby) -> bool:
	var want := {"lv": 20, "eq": ["mp_warrior_wapen_t2"]}
	return _view(g1, HOST_UID) == want and _view(g2, HOST_UID) == want


func _sanitized_seen(host: LanLobby, g2: LanLobby, u1: String) -> bool:
	return _view(host, u1) == {"lv": 1, "eq": []} and _view(g2, u1) == {"lv": 1, "eq": []}


func _wait(pred: Callable, seconds: float = STEP) -> bool:
	var left := seconds
	while left > 0.0:
		if pred.call():
			return true
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		left -= float(Time.get_ticks_msec() - before) / 1000.0
	return pred.call()


func _lobby(node_name: String) -> LanLobby:
	var lobby: LanLobby = Lobby.new()
	lobby.name = node_name
	add_child(lobby)
	_nodes.append(lobby)
	return lobby


func _start_relay() -> bool:
	var dir := ProjectSettings.globalize_path(RELAY_DIR)
	var out: Array = []
	if OS.execute("node", ["--version"], out) != 0:
		check("node gevonden", false)
		return false
	if not DirAccess.dir_exists_absolute(dir.path_join("node_modules/ws")):
		var npm_out: Array = []
		if OS.execute("npm", ["ci", "--prefix", dir, "--no-audit", "--no-fund", "--silent"], npm_out, true) != 0:
			check("npm ci in relay/", false)
			return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 1111
	for i in 40:
		var port := rng.randi_range(50000, 58000)
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			_port = port
			break
	if _port == 0:
		check("vrije poort", false)
		return false
	OS.set_environment("RELAY_QUIET", "1")
	_relay_pid = OS.create_process("node", [dir.path_join("server.js"), "--port=%d" % _port])
	if _relay_pid <= 0:
		check("relay-proces gestart", false)
		return false
	_url = "ws://127.0.0.1:%d" % _port
	var up := await _wait(_relay_accepts_tcp, 10.0)
	check("relay luistert", up)
	return up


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
	for n in _nodes:
		if is_instance_valid(n) and n.has_method("close"):
			n.close()
			n.queue_free()
	_nodes.clear()
	if _relay_pid > 0:
		OS.kill(_relay_pid)
		_relay_pid = 0

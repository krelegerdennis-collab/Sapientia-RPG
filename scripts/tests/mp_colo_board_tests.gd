extends Node
## MP-split fase 12 PR C: Colosseum-bord in de Archive Gate (v1-hub). Runner-only:
##   godot --path . -- --mpcoloboardtest
## Dekt: bord zichtbaar + dicht zonder host-record, zichtbaar + open met host-record (RULE_HOST, Dennis 2026-12-03 10:56),
## gast-record telt niet (gast volgt colo_open op de host-rij), geen "colo"-caps = dicht, solo onaangetast.
## Review #639: press_start_colo in de Archive Gate weigert een dicht circuit; gast zonder host-record krijgt een eigen melding (Engels, zoals de andere meldingen).
## Start zelf de Node-relay voor het echte pad (host publiceert, gast ziet het, Easy-circuit start via START_GAME.colo).
## Schrijft een eigen user://mp/progress.json en zet het oude bestand daarna terug. Zie docs/mp_split/PHASE12.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const STEP := 8.0
const RELAY_DIR := "res://relay"
const HOST_UID := "c010b0a1"
const GUEST_UID := "c010b0a2"
const LOCK_X := 2 * 64
const HOST_PROFILE := {"uid": HOST_UID, "name": "Host", "class": "warrior", "stat": {"lv": 20, "eq": []}, "look": {
	"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
	"bottom": 0, "bottom_color": 2, "head": 0, "class": "warrior"}}

var failures := 0
var passes := 0
var _relay_pid := 0
var _port := 0
var _url := ""
var _nodes: Array[Node] = []
var _progress_backup := ""
var _progress_had := false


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
	print("=== mp_colo_board_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	var party_before := JSON.stringify(GameState.party)
	var gold_before: int = GameState.gold
	_backup_progress()
	_codec_and_lobby()
	await _gate_host()
	await _gate_guest()
	if await _start_relay():
		await _relay_flow()
	_stop_relay()
	_solo_and_offline()
	_restore_progress()
	if GameState.in_mp():
		GameState.exit_mp()
	check("solo: GameState.party en goud onaangetast", JSON.stringify(GameState.party) == party_before and GameState.gold == gold_before)
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- codec + lobby ------------------------------------------------------------------------

func _codec_and_lobby() -> void:
	check("colo_open: alleen easy/normal/hard, vaste volgorde, rest weg",
			Codec.sanitize_colo_open(["hard", "x", "easy", "hard", 3]) == ["easy", "hard"] and Codec.sanitize_colo_open("easy").is_empty())
	var look: PackedByteArray = Codec.normalize_profile(HOST_PROFILE)["look"]
	var roster := Codec.roster_body_from_slots([
		{"slot": 0, "seat": 0, "uid": HOST_UID, "name": "Host", "class": "warrior", "wire_controller": "local", "look": look,
			Protocol.COLO_OPEN_FIELD: ["easy", "zz"]},
		{"slot": 1, "seat": 1, "uid": GUEST_UID, "name": "Gast", "class": "warrior", "wire_controller": "remote", "look": look,
			Protocol.COLO_OPEN_FIELD: ["easy", "normal", "hard"]}])
	var parsed := Codec.read_roster_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.ROSTER, roster)).get("body", {}))
	var seats: Array = parsed.get("seats", [])
	check("ROSTER: colo_open alleen op de host-rij (wire local), gesaneerd; andere rijen al bij het parsen weg",
			bool(parsed.get("ok", false)) and seats.size() == 2 and (seats[0] as Dictionary).get(Protocol.COLO_OPEN_FIELD, []) == ["easy"]
			and not (seats[1] as Dictionary).has(Protocol.COLO_OPEN_FIELD))
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.slots.assign([{"slot": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local"}])
	check("set_host_colo_open: eerste keer gewijzigd, tweede keer niet",
			lob.set_host_colo_open(["normal", "easy"]) and not lob.set_host_colo_open(["easy", "normal"])
			and lob.host_colo_open() == ["easy", "normal"])
	lob.is_host = false
	check("set_host_colo_open: een gast kan het niet zetten", not lob.set_host_colo_open([]))
	lob.free()


# --- Archive Gate, host ----------------------------------------------------------------------

func _gate_host() -> void:
	var gate = await _mp_gate()
	check("zonder lobby: bord staat er, alle circuits dicht", gate.get_node_or_null("Objects/colosseum_board") != null
			and not gate.colo_plate_open("easy") and not gate.colo_plate_open("normal") and not gate.colo_plate_open("hard"))
	var lob := _stub_lobby(true, [{"slot": 1, "seat": 1, "peer_id": 7, "uid": GUEST_UID, "wire_controller": "remote", "caps": ["colo"]}])
	gate.lobby = lob
	_write_progress({})
	gate.open_colo_panel()
	var panel = gate.get_node_or_null("HalHud/HudRoot/ColoPanel")
	var pe = null if panel == null else panel.get_node_or_null("ColoEasy")
	var pn = null if panel == null else panel.get_node_or_null("ColoNormal")
	var ph = null if panel == null else panel.get_node_or_null("ColoHard")
	check("circuitpaneel opent met Easy/Normal/Hard-platen", gate.colo_panel_open() and pe is TextureButton and pn is TextureButton and ph is TextureButton)
	if pe == null or pn == null or ph == null:
		_free_gate(gate, lob)
		return
	check("host zonder record: bord zichtbaar en dicht (lock-icoon), platen zichtbaar met lock-frame en uitgeschakeld",
			_board_locked(gate) and [pe, pn, ph].all(func(p): return bool(p.get("visible")) and bool(p.get("disabled")) and _frame_x(p) == LOCK_X))
	check("dicht: melding The Colosseum is locked.", gate._last_notice_kind == "colo_locked")
	_write_progress({"easy": 3})
	gate._refresh_hud()
	check("host met Easy 3: Easy open (klikbaar, geen lock-frame), Normal/Hard dicht maar zichtbaar",
			gate.colo_plate_open("easy") and not bool(pe.get("disabled")) and _frame_x(pe) != LOCK_X
			and bool(pn.get("disabled")) and _frame_x(pn) == LOCK_X and bool(ph.get("visible")) and bool(ph.get("disabled")))
	check("bord-lock weg zodra een circuit open is", not _board_locked(gate))
	check("hergebruik: colo_plate_open = colo_unlocked op de host", gate.colo_unlocked("easy") and not gate.colo_unlocked("normal"))
	check("host publiceert colo_open op de eigen rij", lob.host_colo_open() == ["easy"])
	_write_progress({"easy": 10, "normal": 20, "hard": 60})
	gate._refresh_hud()
	check("host met Normal 20 + Hard 60: alle drie open", ["easy", "normal", "hard"].all(func(m): return gate.colo_plate_open(m))
			and not bool(pn.get("disabled")) and not bool(ph.get("disabled")) and lob.host_colo_open() == ["easy", "normal", "hard"])
	_write_progress({"easy": 10, "normal": 20, "hard": 60}, GUEST_UID)
	gate._refresh_hud()
	check("RULE_HOST: alleen het gast-record (host leeg) opent niets", not gate.colo_plate_open("easy") and bool(pe.get("disabled")))
	_write_progress({"easy": 3})
	(lob.slots[1] as Dictionary).erase("caps")
	gate._refresh_hud()
	check("gast zonder colo-caps (oude build): alle circuits dicht, ook met host-record",
			not gate.colo_plate_open("easy") and bool(pe.get("disabled")) and _frame_x(pe) == LOCK_X and lob.host_colo_open().is_empty())
	check("start zonder caps doet niets (host_start_colo weigert / plaat dicht)", not gate.press_start_colo("easy"))
	(lob.slots[1] as Dictionary)["caps"] = ["colo"]
	gate._refresh_hud()
	check("caps terug: Easy weer open", gate.colo_plate_open("easy"))
	gate._on_colo_pressed("easy")
	check("plaat indrukken zonder dat iedereen klaar is: melding, geen start", gate._last_notice_kind == "colo_wait" and not gate.started)
	gate.open_picker()
	check("dungeon-paneel en circuitpaneel sluiten elkaar uit", gate.picker_open() and not gate.colo_panel_open())
	gate.close_picker()
	check("close_picker sluit beide", not gate.picker_open())
	_free_gate(gate, lob)


# --- Archive Gate, gast ----------------------------------------------------------------------

func _gate_guest() -> void:
	var gate = await _mp_gate()
	var lob := _stub_lobby(false, [{"slot": 1, "seat": 1, "peer_id": 0, "uid": GUEST_UID, "wire_controller": "remote", "caps": ["colo"]}])
	lob.local_slot = 1
	(lob.slots[0] as Dictionary)["peer_id"] = 0
	(lob.slots[0] as Dictionary)[Protocol.COLO_OPEN_FIELD] = ["easy"]
	gate.lobby = lob
	_write_progress({"easy": 10, "normal": 20, "hard": 60}, GUEST_UID)
	gate.open_colo_panel()
	var panel = gate.get_node_or_null("HalHud/HudRoot/ColoPanel")
	var pe = null if panel == null else panel.get_node_or_null("ColoEasy")
	var pn = null if panel == null else panel.get_node_or_null("ColoNormal")
	check("gast: eigen record (alles open) telt niet; scherm = host (Easy open, Normal dicht)",
			gate.colo_plate_open("easy") and not gate.colo_plate_open("normal") and pe != null and _frame_x(pe) != LOCK_X
			and pn != null and _frame_x(pn) == LOCK_X)
	check("gast: platen nooit klikbaar (alleen de host kiest)", pe != null and bool(pe.get("disabled")) and not gate.press_start_colo("easy"))
	_write_progress({"easy": 10, "normal": 20, "hard": 60})
	check("gast: ook een lokaal record van de host-uid telt niet", not gate.colo_plate_open("normal"))
	(lob.slots[0] as Dictionary).erase(Protocol.COLO_OPEN_FIELD)
	gate._refresh_hud()
	check("gast bij een oude host (geen colo_open): bord zichtbaar, alles dicht", not gate.colo_plate_open("easy") and _board_locked(gate)
			and pe != null and bool(pe.get("visible")) and _frame_x(pe) == LOCK_X)
	gate.close_picker()
	gate.open_colo_panel()
	check("review #639: gast opent het paneel zonder host-record: Engelse melding (host heeft niets vrijgespeeld)",
			gate._last_notice_kind == "colo_host_locked" and gate.last_notice == "The host hasn't unlocked this mode yet.")
	(lob.slots[0] as Dictionary)[Protocol.COLO_OPEN_FIELD] = ["easy"]
	gate.close_picker()
	gate.last_notice = ""
	gate._last_notice_kind = ""
	gate.open_colo_panel()
	check("review #639: gast met een open circuit krijgt die melding niet", gate._last_notice_kind == "" and gate.last_notice == "")
	_free_gate(gate, lob)


# --- relay: host publiceert, gast ziet het, Easy-circuit start ----------------------------

func _relay_flow() -> void:
	_write_progress({"easy": 3})
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	store.create_slot(0, "Neo", "mage")
	var host := _lobby("ColoBoardHost")
	check("host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await _wait(func() -> bool: return host.room_code != ""):
		check("kamercode", false)
		return
	var g1 := _lobby("ColoBoardGuest")
	g1.profile_store = store
	g1.join_relay_v2(_url, host.room_code, _packet(store.get_slot(0)))
	var full := await _wait(func() -> bool: return host.player_count() == 2 and g1.phase == LanLobby.Phase.IN)
	check("relay: host + gast", full)
	if not full:
		return
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	await get_tree().process_frame
	gate.lobby = host
	gate._refresh_hud()
	var seen := await _wait(func() -> bool: return g1.host_colo_open() == ["easy"])
	check("relay: gast ziet colo_open [easy] op de host-rij", seen)
	host.set_ready(true)
	g1.set_ready(true)
	check("alle mensen ready", await _wait(func() -> bool: return host.human_seats_ready()))
	var got := [false]
	g1.start_game_received.connect(func() -> void: got[0] = true)
	check("review #639: press_start_colo weigert een dicht circuit (Normal/Hard), ook als iedereen klaar is",
			not gate.colo_plate_open("normal") and not gate.press_start_colo("normal") and not gate.press_start_colo("hard")
			and not gate.press_start_colo("x") and not gate.started)
	await get_tree().create_timer(0.3).timeout
	check("review #639: geweigerde start stuurt geen START_GAME", not got[0])
	gate.open_colo_panel()
	gate._on_colo_pressed("easy")
	var st := await _wait(func() -> bool: return got[0])
	var colo := Codec.read_colo_start(g1.start_body)
	check("Easy-plaat (host) start het circuit: gast krijgt START_GAME colo easy", st and bool(colo.get("colo", false))
			and str(colo.get("mode", "")) == "easy" and gate.started)
	gate.lobby = null
	remove_child(gate)
	gate.free()
	GameState.exit_mp()


# --- solo / offline -------------------------------------------------------------------------

func _solo_and_offline() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	_write_progress({"easy": 10, "normal": 20, "hard": 60})
	var hall: OnlineHal = OnlineHal.new()
	var lob := _stub_lobby(true, [])
	hall.lobby = lob
	check("buiten MP: geen Colosseum-circuit open, ook met host-record", not hall.colo_plate_open("easy") and not hall.colo_plate_open("hard"))
	hall._publish_modes_open()
	check("buiten MP: host publiceert geen colo_open", not lob.host_party_row().has(Protocol.COLO_OPEN_FIELD))
	hall.lobby = null
	hall.free()
	lob.free()
	check("solo-Colosseum (scripts/arena) ongewijzigd: geen MP-hub-code in arena_shop_screen",
			not FileAccess.get_file_as_string("res://scripts/arena/arena_shop_screen.gd").contains("colo_open"))


# --- hulp -----------------------------------------------------------------------------------

func _mp_gate():
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	for _i in 3:
		await get_tree().process_frame
	return gate


func _stub_lobby(as_host: bool, extra: Array) -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = as_host
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	var rows: Array = [{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local",
		"caps": ["colo"], "stat": {"lv": 20, "eq": []}}]
	rows.append_array(extra)
	lob.slots.assign(rows)
	add_child(lob)
	return lob


func _free_gate(gate, lob: LanLobby) -> void:
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()


func _board_locked(gate) -> bool:
	var lk = gate.get_node_or_null("Objects/colosseum_board/Lock")
	return gate.get_node_or_null("Objects/colosseum_board") != null and lk != null and bool(lk.get("visible"))


func _frame_x(btn) -> float:
	var t: Variant = btn.get("texture_disabled") if bool(btn.get("disabled")) else btn.get("texture_normal")
	return (t as AtlasTexture).region.position.x if t is AtlasTexture else -1.0


func _backup_progress() -> void:
	_progress_had = FileAccess.file_exists(PROGRESS)
	_progress_backup = FileAccess.get_file_as_string(PROGRESS) if _progress_had else ""


func _restore_progress() -> void:
	if _progress_had:
		var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
		f.store_string(_progress_backup)
		f.close()
	elif FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	check("voortgang hersteld zoals voor de suite", FileAccess.file_exists(PROGRESS) == _progress_had
			and (not _progress_had or FileAccess.get_file_as_string(PROGRESS) == _progress_backup))


func _write_progress(best_floor: Dictionary, uid: String = HOST_UID) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var rec := MpProgressC.empty_record()
	rec["best_floor"] = best_floor.duplicate()
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": {uid: rec}}))
	f.close()


func _wait(pred: Callable, seconds: float = STEP) -> bool:
	var left := seconds
	while left > 0.0:
		if pred.call():
			return true
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		left -= float(Time.get_ticks_msec() - before) / 1000.0
	return pred.call()


func _packet(slot: Dictionary) -> Dictionary:
	var class_id := str(slot.get("class", ""))
	var look: Dictionary = (slot.get("look", {}) as Dictionary).duplicate() if slot.get("look", {}) is Dictionary else {}
	look["class"] = class_id
	return {"uid": str(slot.get("uid", "")), "name": str(slot.get("name", "")), "class": class_id, "look": look}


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
	rng.seed = 1212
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

class_name LanLobby
extends Node
## Host/join voor maximaal 4 spelers, over ENet (LAN) of over de relay (RelayPeer, WebSocket).
## Het protocol (HELLO/WELCOME/ROSTER/...) is voor beide transporten hetzelfde. Niet aan een scène gekoppeld.
## Zet bewust NIET de SceneTree-multiplayer: de rest van het spel blijft singleplayer
## tot een latere PR deze peer daar ophangt. Elke instantie pollt haar eigen peer.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const RelayPeerScript := preload("res://scripts/net/relay_peer.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const EmoteGateScript := preload("res://scripts/net/emote_gate.gd")
const RewardAckScript := preload("res://scripts/net/reward_ack.gd")
const OnlineRewardScript := preload("res://scripts/net/online_reward.gd")
const OnlineProfileScript := preload("res://scripts/online/online_profile.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const MpLevelC := preload("res://scripts/mp/mp_level.gd")

signal assigned(slot: int, character_id: String)
signal refused(reason: int)
signal roster_changed
signal member_left(peer_id: int)
signal link_lost
signal start_game_received
signal session_ended(reason: String)
## Online v2 (host): een gast vraagt "Terug naar lobby" in de run (zachte SESSION_END). De run beslist.
signal return_requested(peer_id: int)
## Relay-host: de relay gaf een kamercode. Alleen bij transport RELAY.
signal room_ready(code: String)
## Online v2: de host heeft een emote doorgelaten. Tonen is M5.
signal emote_received(seat: int, emote_id: int)
## Online v2: ready-vinkje van een menselijke stoel.
signal ready_changed
## Online v2: de host koos een simulatie. Gasten zien de keuze.
signal sim_selected(sim_id: String, mode: String)
## Online v2 (gast): uitkomst van een ontvangen REWARD_BUNDLE.
## status: applied, duplicate, rejected of save_failed. Alleen applied/duplicate krijgen een ACK.
signal reward_handled(status: String, grant_key: String)
## P5 Colosseum (gast): een COLO_STATE dat door Codec.read_colo_state kwam. state = de gelezen velden.
signal colo_state_received(state: Dictionary)

enum Phase { IDLE, JOINING, IN, REFUSED, LOST }
enum Transport { LAN, RELAY }

var is_host := false
var phase: Phase = Phase.IDLE
var local_slot := Protocol.NO_SLOT
var local_character := ""
var refuse_reason := Protocol.Refuse.NONE
var slots: Array[Dictionary] = []
## Laatste mislukte host/join-poging (voor de melding en de logcat). OK = geen fout.
var last_error: Error = OK
var last_error_port := 0
var transport: Transport = Transport.LAN
## Relay: kamercode (host: pas na room_ready; gast: de ingetikte code).
var room_code := ""
## Relay: laatste reden van de relay/verbinding (RelayPeer.last_reason), "" = geen.
var relay_reason := ""
## 1 = LAN (fase B). 2 = online co-op. De twee praten niet door elkaar.
var protocol_version := Protocol.VERSION
## Online v2: gekozen simulatie (leeg tot de host kiest) en ready per stoel.
var sim_id := ""
var sim_mode := ""
## Online v2: body van het laatste START_GAME (seed, mode, floor). Leeg bij LAN.
var start_body: Dictionary = {}
## P5 Colosseum (gast): laatste GELDIGE COLO_STATE (alleen weergave; nooit autoriteit over beloning).
var colo_state: Dictionary = {}
## Gast: aantal geweigerde COLO_STATE-pakketten (tests/diagnose).
var colo_rejected := 0
## Host: hoe vaak een colo-start of COLO_STATE werd tegengehouden door de capability-poort.
var colo_blocked := 0
var _ready_by_seat: Dictionary = {}
## Gast: het online profiel waarop de buit landt. null = bij elke bundle vers
## van schijf laden (user://online_profile.json). Tests zetten hier een eigen instantie.
var profile_store: OnlineProfile = null

var _peer: MultiplayerPeer
var _join_timeout := Protocol.JOIN_TIMEOUT_SEC
var _display_name := ""
var _want_character := ""
var _hello_version := Protocol.VERSION
var _hello_sent := false
## PR C: emmer per peer voor stat-verversingen ({"n": tokens, "t": msec}); een burst van 6, daarna 2 per seconde.
## Ruim genoeg voor snel achter elkaar kopen/uitrusten, krap genoeg tegen een gast die de ROSTER blijft uitlokken.
var _stat_refresh_bucket: Dictionary = {}
const STAT_REFRESH_BURST := 6.0
const STAT_REFRESH_PER_SEC := 2.0
var _join_wait := 0.0
var _suppress := false
var _remotes: Array[int] = []
var _kick_queued: Array[int] = []
var _drop_ids: Array[int] = []
var _gameplay: Node = null
var _online_profile: Dictionary = {}
var _emote_gate: EmoteGate = null
var _rewards: RewardAck = null
var _loot_inbox: OnlineReward = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func host_session(display_name: String) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var err := peer.create_server(Protocol.ENET_PORT, Protocol.MAX_REMOTE + Protocol.ENET_REFUSE_SLACK)
	if err != OK:
		_note_failure("host", err, Protocol.ENET_PORT)
		return err
	last_error = OK
	last_error_port = 0
	_bind(peer)
	is_host = true
	phase = Phase.IN
	_display_name = Protocol.clean_name(display_name)
	_add_slot(Protocol.HOST_PEER_ID, Protocol.HOST_SLOT, Protocol.HOST_CHARACTER, _display_name)
	local_slot = Protocol.HOST_SLOT
	local_character = Protocol.HOST_CHARACTER
	return OK


## version wijkt in de test af om een verkeerde build te weigeren.
func join_session(ip: String, character_id: String, display_name: String, version: int = Protocol.VERSION) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var err := peer.create_client(ip, Protocol.ENET_PORT)
	if err != OK:
		_note_failure("join %s" % ip, err, Protocol.ENET_PORT)
		return err
	last_error = OK
	last_error_port = 0
	_bind(peer)
	is_host = false
	phase = Phase.JOINING
	_want_character = character_id
	_display_name = Protocol.clean_name(display_name)
	_hello_version = version
	_hello_sent = false
	_join_wait = 0.0
	return OK


## Host via de relay: opent een kamer. De code komt async via room_ready.
func host_relay(url: String, display_name: String) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var peer: RelayPeer = RelayPeerScript.new()
	var err := peer.create_host(url)
	if err != OK:
		_note_failure("host relay", err, 0)
		return err
	last_error = OK
	last_error_port = 0
	transport = Transport.RELAY
	room_code = ""
	relay_reason = ""
	peer.room_ready.connect(_on_relay_room_ready)
	_bind(peer)
	is_host = true
	phase = Phase.IN
	_display_name = Protocol.clean_name(display_name)
	_add_slot(Protocol.HOST_PEER_ID, Protocol.HOST_SLOT, Protocol.HOST_CHARACTER, _display_name)
	local_slot = Protocol.HOST_SLOT
	local_character = Protocol.HOST_CHARACTER
	return OK


## Gast via de relay met een kamercode. version: zie join_session.
func join_relay(url: String, code: String, character_id: String, display_name: String, version: int = Protocol.VERSION) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var clean := Protocol.filter_room_code(code)
	if not Protocol.is_room_code(clean):
		return ERR_INVALID_PARAMETER
	var peer: RelayPeer = RelayPeerScript.new()
	var err := peer.create_client(url, clean)
	if err != OK:
		_note_failure("join relay", err, 0)
		return err
	last_error = OK
	last_error_port = 0
	transport = Transport.RELAY
	room_code = clean
	relay_reason = ""
	_bind(peer)
	is_host = false
	phase = Phase.JOINING
	_want_character = character_id
	_display_name = Protocol.clean_name(display_name)
	_hello_version = version
	_hello_sent = false
	_join_wait = 0.0
	_join_timeout = Protocol.RELAY_JOIN_TIMEOUT_SEC
	return OK


## Online host (protocol v2). profile: uid, name, class, look (dict of blob).
## LAN-host_relay blijft versie 1 en wijst nog de vaste helden toe.
func host_relay_v2(url: String, profile: Dictionary) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var norm := Codec.normalize_profile(profile)
	if not bool(norm.get("ok", false)):
		return ERR_INVALID_PARAMETER
	var peer: RelayPeer = RelayPeerScript.new()
	var err := peer.create_host(url)
	if err != OK:
		_note_failure("host relay v2", err, 0)
		return err
	last_error = OK
	last_error_port = 0
	transport = Transport.RELAY
	room_code = ""
	relay_reason = ""
	protocol_version = Protocol.VERSION_ONLINE
	_online_profile = norm
	_emote_gate = EmoteGateScript.new()
	_rewards = RewardAckScript.new()
	peer.room_ready.connect(_on_relay_room_ready)
	_bind(peer)
	is_host = true
	phase = Phase.IN
	_display_name = str(norm.get("name", ""))
	_add_online_slot(Protocol.HOST_PEER_ID, Protocol.HOST_SLOT, norm, Protocol.CTRL_LOCAL)
	local_slot = Protocol.HOST_SLOT
	local_character = AvatarBlob.base_hero(str(norm.get("class_id", "")))
	return OK


## Online gast (protocol v2). Een v1-host antwoordt met REFUSE VERSION.
func join_relay_v2(url: String, code: String, profile: Dictionary) -> Error:
	if phase != Phase.IDLE or _peer != null:
		return ERR_ALREADY_IN_USE
	var norm := Codec.normalize_profile(profile)
	if not bool(norm.get("ok", false)):
		return ERR_INVALID_PARAMETER
	var clean := Protocol.filter_room_code(code)
	if not Protocol.is_room_code(clean):
		return ERR_INVALID_PARAMETER
	var peer: RelayPeer = RelayPeerScript.new()
	var err := peer.create_client(url, clean)
	if err != OK:
		_note_failure("join relay v2", err, 0)
		return err
	last_error = OK
	last_error_port = 0
	transport = Transport.RELAY
	room_code = clean
	relay_reason = ""
	protocol_version = Protocol.VERSION_ONLINE
	_online_profile = norm
	_bind(peer)
	is_host = false
	phase = Phase.JOINING
	_want_character = ""
	_display_name = str(norm.get("name", ""))
	_hello_version = Protocol.VERSION_ONLINE
	_hello_sent = false
	_join_wait = 0.0
	_join_timeout = Protocol.RELAY_JOIN_TIMEOUT_SEC
	return OK


## Eigen stoel stuurt een emote. De host keurt goed; gasten wachten op de broadcast.
func send_emote(emote_id: int) -> void:
	if phase != Phase.IN or protocol_version != Protocol.VERSION_ONLINE:
		return
	if local_slot == Protocol.NO_SLOT:
		return
	if is_host:
		_accept_emote(local_slot, local_slot, emote_id)
		return
	var raw := Codec.encode_emote(local_slot, emote_id)
	if raw.is_empty() or _peer == null:
		return
	_peer.set_target_peer(Protocol.HOST_PEER_ID)
	_peer.put_packet(raw)
	_peer.poll()


## Eigen stoel zet Ready aan of uit. Alleen protocol v2.
func set_ready(ready: bool) -> void:
	if phase != Phase.IN or protocol_version != Protocol.VERSION_ONLINE:
		return
	if local_slot == Protocol.NO_SLOT:
		return
	if is_host:
		_store_ready(local_slot, ready)
		_broadcast(Protocol.Kind.READY, {"seat": local_slot, "ready": ready})
		return
	_store_ready(local_slot, ready)
	var raw := Codec.encode_ready(local_slot, ready)
	if raw.is_empty() or _peer == null:
		return
	_peer.set_target_peer(Protocol.HOST_PEER_ID)
	_peer.put_packet(raw)
	_peer.poll()


func seat_ready(seat: int) -> bool:
	return bool(_ready_by_seat.get(seat, false))


## Elke menselijke stoel (niet AI) staat op Ready. Lege stoelen tellen niet mee.
func human_seats_ready() -> bool:
	if slots.is_empty() or protocol_version != Protocol.VERSION_ONLINE:
		return false
	var any := false
	for row in slots:
		var wire := str(row.get("wire_controller", row.get("controller", "")))
		if wire == Protocol.CTRL_AI:
			continue
		any = true
		var seat := int(row.get("seat", row.get("slot", Protocol.NO_SLOT)))
		if not seat_ready(seat):
			return false
	return any


## Host kiest de simulatie. Een gast kan dit niet. De hal laat in de proef alleen Easy toe.
func select_sim(sim: String, mode: String) -> bool:
	if not is_host or phase != Phase.IN or protocol_version != Protocol.VERSION_ONLINE:
		return false
	if Codec.encode_sim_select(sim, mode).is_empty():
		return false
	sim_id = sim
	sim_mode = mode
	_broadcast(Protocol.Kind.SIM_SELECT, {"sim": sim, "mode": mode})
	sim_selected.emit(sim, mode)
	return true


func _on_relay_room_ready(code: String) -> void:
	room_code = code
	room_ready.emit(code)


func _note_failure(what: String, err: Error, port: int) -> void:
	last_error = err
	last_error_port = port
	push_warning("LanLobby: %s failed: %s, UDP port %d" % [what, Protocol.error_name(err), port])


## Maakt de peer los. Daarna mag host_session of join_session opnieuw.
func close() -> void:
	_suppress = true
	unbind_gameplay()
	var peer := _peer
	_peer = null
	if peer != null:
		peer.close()
	is_host = false
	phase = Phase.IDLE
	local_slot = Protocol.NO_SLOT
	local_character = ""
	refuse_reason = Protocol.Refuse.NONE
	slots.clear()
	_remotes.clear()
	_kick_queued.clear()
	_drop_ids.clear()
	_hello_sent = false
	_join_wait = 0.0
	_join_timeout = Protocol.JOIN_TIMEOUT_SEC
	transport = Transport.LAN
	room_code = ""
	relay_reason = ""
	protocol_version = Protocol.VERSION
	_online_profile = {}
	_emote_gate = null
	sim_id = ""
	sim_mode = ""
	start_body = {}
	_ready_by_seat.clear()
	_suppress = false


func player_count() -> int:
	return slots.size()


## De open peer (ENet of RelayPeer); de naam blijft voor bestaande aanroepers.
func enet_peer() -> MultiplayerPeer:
	return _peer


## ActionCoopSession: lobby pollt de peer; JSON blijft hier, INPUT/SNAPSHOT naar de sessie.
func bind_gameplay(session: Node) -> void:
	_gameplay = session


func unbind_gameplay() -> void:
	_gameplay = null


## Host: iedereen mag de Action-sandbox laden. Online (v2) draagt body seed/mode/floor van de run.
func host_start_game(body: Dictionary = {}) -> void:
	if not is_host or _peer == null:
		return
	# P5 PR B: START_GAME.colo gaat nooit naar een kamer met een gast zonder de capability.
	if body.has("colo") and not colo_capable():
		colo_blocked += 1
		return
	start_body = body.duplicate()
	_unicast_remotes(Protocol.Kind.START_GAME, body)


## Gast: netjes vertrekken (LEAVE naar de host) en de verbinding sluiten.
func leave_session() -> void:
	if _peer != null and not is_host and phase == Phase.IN:
		_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.LEAVE, {}, protocol_version)
	close()


## Host: sessie beëindigen (bv. app op pauze). Gasten krijgen session_ended.
## Een zachte reden (Protocol.session_end_is_soft) stopt alleen de run; de kamer blijft open.
func broadcast_session_end(reason: String) -> void:
	if not is_host or _peer == null:
		return
	_unicast_remotes(Protocol.Kind.SESSION_END, {"reason": reason})


## Gast (online v2): vraag de host om iedereen terug naar de kamer te brengen. false = niet verstuurd.
func request_return_to_lobby() -> bool:
	if _peer == null or is_host or phase != Phase.IN or protocol_version != Protocol.VERSION_ONLINE:
		return false
	_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.SESSION_END,
			{"reason": Protocol.SESSION_END_RETURN_TO_LOBBY}, protocol_version)
	return true


## Na een zachte run-einde: nieuwe ronde in dezelfde kamer (ready-vinkjes en START_GAME-body weg).
## Verbinding, stoelen, kamercode en gekozen simulatie blijven.
func reset_round() -> void:
	start_body = {}
	colo_state = {}
	if not _ready_by_seat.is_empty():
		_ready_by_seat.clear()
		ready_changed.emit()


func remote_link_count() -> int:
	return _remotes.size()


func character_at(slot: int) -> String:
	for row in slots:
		if int(row["slot"]) == slot:
			return str(row["character_id"])
	return ""


func character_ids() -> Array[String]:
	var out: Array[String] = []
	for row in slots:
		out.append(str(row["character_id"]))
	return out


func _process(delta: float) -> void:
	if _peer == null:
		return
	# poll() levert vorige frame (REFUSE/WELCOME) af en haalt dode peers weg.
	# Alleen wie dan nog in _remotes staat, sluiten we zelf.
	_peer.poll()
	_apply_drops()
	_flush_kicks()
	_drain()
	_apply_drops()
	_check_relay_host()
	if phase != Phase.JOINING or _peer == null:
		return
	var status := _peer.get_connection_status()
	# ENet weigert boven MAX_REMOTE vóór HELLO: geen pakket, wel meteen DISCONNECTED.
	# Relay: een fout van de relay (geen kamer, vol, onbereikbaar) komt ook zo binnen.
	if status == MultiplayerPeer.CONNECTION_DISCONNECTED and local_slot == Protocol.NO_SLOT and refuse_reason == Protocol.Refuse.NONE:
		_set_refused(_join_failure_reason())
		return
	if status == MultiplayerPeer.CONNECTION_CONNECTED and not _hello_sent:
		if protocol_version == Protocol.VERSION_ONLINE:
			_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, Codec.hello_body(_online_profile), Protocol.VERSION_ONLINE)
		else:
			_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, {
				"character_id": _want_character,
				"display_name": _display_name,
			}, _hello_version)
		_hello_sent = true
	_join_wait += minf(delta, Protocol.JOIN_TICK_CAP_SEC)
	if _join_wait >= _join_timeout and local_slot == Protocol.NO_SLOT and refuse_reason == Protocol.Refuse.NONE:
		_set_refused(Protocol.Refuse.TIMEOUT)


## Relay-host zonder relay (onbereikbaar, kamer verlopen): zelfde afhandeling als een gast die de host verliest.
func _check_relay_host() -> void:
	if not is_host or transport != Transport.RELAY or _peer == null or phase != Phase.IN:
		return
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_note_relay_reason()
	phase = Phase.LOST
	local_slot = Protocol.NO_SLOT
	local_character = ""
	link_lost.emit()
	_drop_socket()


func _join_failure_reason() -> int:
	_note_relay_reason()
	if _peer is RelayPeer:
		return (_peer as RelayPeer).refuse_reason()
	return Protocol.Refuse.FULL


func _note_relay_reason() -> void:
	if _peer is RelayPeer:
		relay_reason = (_peer as RelayPeer).last_reason


func _bind(peer: MultiplayerPeer) -> void:
	_peer = peer
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)


func _on_peer_connected(id: int) -> void:
	if _suppress or not is_host:
		return
	if not _remotes.has(id):
		_remotes.append(id)


func _on_peer_disconnected(id: int) -> void:
	if _suppress:
		return
	_drop_ids.append(id)


func _apply_drops() -> void:
	for id in _drop_ids:
		if is_host:
			_remotes.erase(id)
			if _remove_peer(id):
				_emit_roster()
				member_left.emit(id)
		else:
			_on_link_lost()
	_drop_ids.clear()


func _on_link_lost() -> void:
	if phase == Phase.IN:
		_note_relay_reason()
		phase = Phase.LOST
		local_slot = Protocol.NO_SLOT
		local_character = ""
		link_lost.emit()
		_drop_socket()
		return
	if phase == Phase.JOINING and refuse_reason == Protocol.Refuse.NONE and local_slot == Protocol.NO_SLOT:
		_set_refused(_join_failure_reason())


func _drain() -> void:
	if _peer == null:
		return
	while _peer != null and _peer.get_available_packet_count() > 0:
		var from_id := _peer.get_packet_peer()
		var raw := _peer.get_packet()
		if Protocol.is_binary_gameplay(raw):
			if _gameplay != null and _gameplay.has_method("ingest_packet"):
				_gameplay.ingest_packet(from_id, raw)
			continue
		var msg := Codec.decode_v2(raw) if protocol_version == Protocol.VERSION_ONLINE else Protocol.decode(raw)
		if is_host:
			_on_host_packet(from_id, msg)
		else:
			_on_client_packet(msg)


func _on_host_packet(from_id: int, msg: Dictionary) -> void:
	if not bool(msg["ok"]):
		_refuse(from_id, Protocol.Refuse.BAD_PACKET)
		return
	if not bool(msg["compatible"]):
		_refuse(from_id, Protocol.Refuse.VERSION)
		return
	if protocol_version == Protocol.VERSION_ONLINE:
		_on_host_v2(from_id, msg)
		return
	match int(msg["kind"]):
		Protocol.Kind.HELLO:
			_on_hello(from_id, msg["body"])
		Protocol.Kind.LEAVE:
			if _remove_peer(from_id):
				_emit_roster()
				member_left.emit(from_id)
			_queue_kick(from_id)


func _on_hello(from_id: int, body: Dictionary) -> void:
	if from_id == Protocol.HOST_PEER_ID or _peer_slotted(from_id):
		return
	if slots.size() >= Protocol.MAX_PLAYERS:
		_refuse(from_id, Protocol.Refuse.FULL)
		return
	var taken: Array[String] = []
	var used: Array[int] = []
	for row in slots:
		taken.append(str(row["character_id"]))
		used.append(int(row["slot"]))
	var character := Protocol.assign_character(taken, str(body.get("character_id", "")))
	var slot := Protocol.free_slot(used)
	if character == "" or slot == Protocol.NO_SLOT:
		_refuse(from_id, Protocol.Refuse.FULL)
		return
	var display := Protocol.clean_name(str(body.get("display_name", "")))
	_add_slot(from_id, slot, character, display)
	_send_to(from_id, Protocol.Kind.WELCOME, {"slot": slot, "character_id": character})
	_emit_roster()


func _on_host_v2(from_id: int, msg: Dictionary) -> void:
	match int(msg["kind"]):
		Protocol.Kind.HELLO:
			_on_hello_v2(from_id, msg["body"])
		Protocol.Kind.LEAVE:
			if _remove_peer(from_id):
				_emit_roster()
				member_left.emit(from_id)
			_queue_kick(from_id)
		Protocol.Kind.EMOTE:
			_on_emote_packet(from_id, msg["body"])
		Protocol.Kind.READY:
			_on_ready_packet(from_id, msg["body"])
		Protocol.Kind.REWARD_ACK:
			_on_reward_ack(from_id, msg["body"])
		Protocol.Kind.SESSION_END:
			# Alleen "terug naar lobby" van een gast met een stoel; al het andere negeert de host.
			var why := str((msg["body"] as Dictionary).get("reason", ""))
			if why == Protocol.SESSION_END_RETURN_TO_LOBBY and _peer_slotted(from_id):
				return_requested.emit(from_id)


func _on_hello_v2(from_id: int, body: Dictionary) -> void:
	if from_id == Protocol.HOST_PEER_ID:
		return
	if _peer_slotted(from_id):
		# Fase 12 PR C: een gast met een stoel die nog eens HELLO stuurt = stat-verversing (zie _on_stat_refresh).
		# Een host van vóór PR C negeert zo'n HELLO stil (zelfde vroege return), dus dit blijft compatibel.
		_on_stat_refresh(from_id, body)
		return
	if slots.size() >= Protocol.MAX_PLAYERS:
		_refuse(from_id, Protocol.Refuse.FULL)
		return
	var norm := Codec.read_hello_v2(body)
	if not bool(norm.get("ok", false)):
		_refuse(from_id, Protocol.Refuse.BAD_PACKET)
		return
	var uid := str(norm.get("uid", ""))
	var used: Array[int] = []
	for row in slots:
		if str(row.get("uid", "")) == uid:
			_refuse(from_id, Protocol.Refuse.BAD_PACKET)
			return
		used.append(int(row.get("slot", Protocol.NO_SLOT)))
	var slot := Protocol.free_slot(used)
	if slot == Protocol.NO_SLOT:
		_refuse(from_id, Protocol.Refuse.FULL)
		return
	_add_online_slot(from_id, slot, norm, Protocol.CTRL_REMOTE)
	_send_to(from_id, Protocol.Kind.WELCOME, {"slot": slot, "uid": uid}, Protocol.VERSION_ONLINE)
	_emit_roster()
	_resend_unacked(from_id, uid)


## Fase 12 PR C (gast-stat-refresh): hergebruikt het bestaande HELLO-pakket (geen nieuw pakket/veld, VERSION_ONLINE blijft 2).
## Alleen de stat-sleutel van een bestaande stoel wordt bijgewerkt, nooit naam, klasse, look of stoel. De HELLO moet
## geldig zijn (Codec.read_hello_v2), dezelfde uid en klasse hebben als de stoel, en de stat wordt gesaneerd met
## MpStatKey (zoals bij de eerste HELLO). ROSTER alleen bij een echte wijziging. Een slechte of te snelle HELLO wordt
## stil genegeerd (geen REFUSE, geen kick). Geeft true als de roster is bijgewerkt.
func _on_stat_refresh(from_id: int, body: Dictionary) -> bool:
	if phase != Phase.IN or not body.has("stat"):
		return false
	var norm := Codec.read_hello_v2(body)
	if not bool(norm.get("ok", false)) or not (norm.get("stat", null) is Dictionary):
		return false
	if not _stat_refresh_allowed(from_id):
		return false
	for row in slots:
		if int(row.get("peer_id", 0)) != from_id:
			continue
		if str(row.get("uid", "")) != str(norm.get("uid", "")) or str(row.get("class", "")) != str(norm.get("class_id", "")):
			return false
		var clean: Dictionary = norm["stat"]
		var had: Variant = row.get("stat", null)
		if had is Dictionary and (had as Dictionary) == clean:
			return false
		row["stat"] = clean
		_emit_roster()
		roster_changed.emit()
		return true
	return false


func _stat_refresh_allowed(peer_id: int) -> bool:
	var now := _stat_now_msec()
	var b: Dictionary = _stat_refresh_bucket.get(peer_id, {"n": STAT_REFRESH_BURST, "t": now})
	var n := minf(STAT_REFRESH_BURST, float(b["n"]) + float(now - int(b["t"])) / 1000.0 * STAT_REFRESH_PER_SEC)
	var ok := n >= 1.0
	_stat_refresh_bucket[peer_id] = {"n": n - 1.0 if ok else n, "t": now}
	return ok


func _stat_now_msec() -> int:
	return Time.get_ticks_msec()


## Fase 12 PR C: een gast met een stoel stuurt zijn nieuwe stat-sleutel (level + uitrusting uit de opgeslagen voortgang)
## naar de host via het bestaande HELLO-pakket. De host saneert en stuurt ROSTER opnieuw; zo zien alle gasten het.
## Alleen online v2, alleen als gast met een stoel. false = niets verstuurd (geen wijziging of geen stoel).
func refresh_own_stat(stat: Dictionary) -> bool:
	if is_host or protocol_version != Protocol.VERSION_ONLINE or _peer == null or phase != Phase.IN or not _hello_sent:
		return false
	var class_id := str(_online_profile.get("class_id", ""))
	if class_id == "" or local_slot == Protocol.NO_SLOT:
		return false
	var clean := MpStatKeyC.sanitize(class_id, stat)
	var had: Variant = _online_profile.get("stat", null)
	if had is Dictionary and (had as Dictionary) == clean:
		return false
	_online_profile["stat"] = clean
	for row in slots:
		if int(row.get("seat", row.get("slot", -1))) == local_slot:
			row["stat"] = clean.duplicate(true)
	_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.HELLO, Codec.hello_body(_online_profile), Protocol.VERSION_ONLINE)
	roster_changed.emit()
	return true


func _on_ready_packet(from_id: int, body: Dictionary) -> void:
	# Eigen broadcast mag niet terug de host in (anders een lus als de relay echoot).
	if from_id == Protocol.HOST_PEER_ID:
		return
	var parsed := Codec.read_ready(body)
	if not bool(parsed.get("ok", false)):
		return
	var seat := _seat_of_peer(from_id)
	if seat == Protocol.NO_SLOT or seat != int(parsed.get("seat", Protocol.NO_SLOT)):
		return
	var ready := bool(parsed.get("ready", false))
	_store_ready(seat, ready)
	_broadcast(Protocol.Kind.READY, {"seat": seat, "ready": ready})


func _store_ready(seat: int, ready: bool) -> void:
	_ready_by_seat[seat] = ready
	ready_changed.emit()


func _prune_ready() -> void:
	var live := {}
	for row in slots:
		live[int(row.get("seat", row.get("slot", -1)))] = true
	var gone: Array = []
	for key in _ready_by_seat.keys():
		if not live.has(int(key)):
			gone.append(key)
	if gone.is_empty():
		return
	for key in gone:
		_ready_by_seat.erase(key)
	ready_changed.emit()


func _on_emote_packet(from_id: int, body: Dictionary) -> void:
	var parsed := Codec.read_emote(body)
	if not bool(parsed.get("ok", false)):
		return
	_accept_emote(_seat_of_peer(from_id), int(parsed.get("seat", Protocol.NO_SLOT)), int(parsed.get("emote_id", -1)))


## seat moet de stoel van de afzender zijn, id uit de tabel, en de cooldown voorbij.
func _accept_emote(sender_seat: int, claimed_seat: int, emote_id: int) -> void:
	if sender_seat == Protocol.NO_SLOT or sender_seat != claimed_seat:
		return
	if not Codec.read_emote(Codec.emote_body(claimed_seat, emote_id)).get("ok", false):
		return
	if _emote_gate == null or not _emote_gate.allow(sender_seat, _emote_now()):
		return
	_broadcast(Protocol.Kind.EMOTE, Codec.emote_body(sender_seat, emote_id))
	emote_received.emit(sender_seat, emote_id)


func _emote_now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _seat_of_peer(peer_id: int) -> int:
	for row in slots:
		if int(row.get("peer_id", 0)) == peer_id:
			return int(row.get("slot", Protocol.NO_SLOT))
	return Protocol.NO_SLOT


func _uid_of_peer(peer_id: int) -> String:
	for row in slots:
		if int(row.get("peer_id", 0)) == peer_id:
			return str(row.get("uid", ""))
	return ""


## Online v2. Bewaart de bundle tot REWARD_ACK. Leeg als dit geen v2-host is.
func send_reward(peer_id: int, bundle: Dictionary) -> String:
	if protocol_version != Protocol.VERSION_ONLINE or not is_host or _rewards == null:
		return ""
	var uid := _uid_of_peer(peer_id)
	if uid == "":
		return ""
	var offered: Dictionary = _rewards.offer(uid, bundle)
	if not bool(offered.get("ok", false)):
		return ""
	var body: Dictionary = offered.get("body", {})
	_send_to(peer_id, Protocol.Kind.REWARD_BUNDLE, body, Protocol.VERSION_ONLINE)
	return str(offered.get("grant_key", ""))


## MP-split fase 6 (D9): MP-bundel voor één gast (vloer-clear of run-einde). mp = MpRunLedger.take_mp(...).
## Zelfde REWARD_BUNDLE + REWARD_ACK als send_reward; het optionele "mp"-veld rijdt mee (geen versie-bump).
## De pending-kopie draagt het veld ook, zodat een resend na rejoin dezelfde bundel is.
func send_mp_reward(peer_id: int, session_id: int, host_tick: int, mp: Dictionary) -> String:
	if protocol_version != Protocol.VERSION_ONLINE or not is_host or _rewards == null:
		return ""
	if not bool(MpRewardRulesC.read_mp(mp).get("ok", false)):
		return ""
	var uid := _uid_of_peer(peer_id)
	if uid == "":
		return ""
	var offered: Dictionary = _rewards.offer(uid, {"session_id": maxi(0, session_id), "host_tick": maxi(0, host_tick),
			"profile_exp": 0, "unlocks": []})
	if not bool(offered.get("ok", false)):
		return ""
	var body: Dictionary = offered.get("body", {})
	body["mp"] = mp.duplicate(true)
	_send_to(peer_id, Protocol.Kind.REWARD_BUNDLE, body, Protocol.VERSION_ONLINE)
	return str(offered.get("grant_key", ""))


## Gast (fase 6): MP-bundel toepassen op de eigen MP-voortgang, opslaan, dan ACK. Ongeldig of niet
## opgeslagen: geen ACK (de host houdt hem pending). duplicate: niets schrijven, wel ACK.
func _on_mp_reward(raw: Variant, uid: String, wire_key: String) -> void:
	var mp := MpRewardRulesC.read_mp(raw)
	if not bool(mp.get("ok", false)):
		reward_handled.emit(OnlineRewardScript.STATUS_REJECTED, wire_key)
		return
	var res := MpProgressC.apply(uid, mp, wire_key)
	var status := str(res.get("status", MpProgressC.STATUS_REJECTED))
	if status != MpProgressC.STATUS_APPLIED and status != MpProgressC.STATUS_DUPLICATE:
		reward_handled.emit(status, wire_key)
		return
	if GameState.in_mp() and GameState.mp != null and GameState.mp.seats.has(local_slot):
		MpLevelC.set_level(GameState.mp.seat_hero(local_slot), int(mp["level"]))
	_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.REWARD_ACK, {
		"grant_key": wire_key,
	}, Protocol.VERSION_ONLINE)
	reward_handled.emit(status, wire_key)


func _resend_unacked(peer_id: int, uid: String) -> void:
	if _rewards == null:
		return
	for item in _rewards.unacked(uid):
		if item is Dictionary:
			_send_to(peer_id, Protocol.Kind.REWARD_BUNDLE, item, Protocol.VERSION_ONLINE)


func _on_reward_ack(from_id: int, body: Dictionary) -> void:
	if _rewards == null:
		return
	var parsed := Codec.read_reward_ack(body)
	if not bool(parsed.get("ok", false)):
		return
	var uid := _uid_of_peer(from_id)
	if uid == "":
		return
	_rewards.ack(uid, str(parsed.get("grant_key", "")))


## Gast: eigen bundle op het eigen profiel zetten, opslaan, en pas daarna ACK.
## Volgorde (OnlineReward-haak): apply_bundle -> set_progress (schrijft) -> REWARD_ACK.
## duplicate: niets schrijven, wel ACK. rejected of opslaan mislukt: geen ACK,
## de host houdt de bundle pending en stuurt hem bij een rejoin opnieuw.
func _on_reward_bundle(body: Dictionary) -> void:
	if phase != Phase.IN or protocol_version != Protocol.VERSION_ONLINE:
		return
	var parsed := Codec.read_reward_bundle(body)
	var wire_key := str(parsed.get("grant_key", ""))
	if not bool(parsed.get("ok", false)) or not Codec.valid_grant_key(wire_key):
		reward_handled.emit(OnlineRewardScript.STATUS_REJECTED, "")
		return
	var own_uid := str(_online_profile.get("uid", "")).to_lower()
	var uid := str(parsed.get("uid", ""))
	# Alleen de eigen stoel. Het profielbestand kan ook andere lokale slots hebben.
	if own_uid == "" or uid != own_uid:
		reward_handled.emit(OnlineRewardScript.STATUS_REJECTED, wire_key)
		return
	# MP-split fase 6: MP-bundel (optioneel "mp"-veld) → MpProgress (user://mp/), daarna pas ACK.
	if body.has("mp"):
		_on_mp_reward(body.get("mp"), uid, wire_key)
		return
	var store := profile_store
	if store == null:
		store = OnlineProfileScript.new()
		store.load_profile()
	var index := _profile_index(store, uid)
	if index < 0:
		reward_handled.emit(OnlineRewardScript.STATUS_REJECTED, wire_key)
		return
	if _loot_inbox == null:
		_loot_inbox = OnlineRewardScript.new()
	# best_floor gaat (nog) niet over de lijn: 0 laat het opgeslagen record staan.
	var bundle := {
		"session_id": str(int(parsed.get("session_id", 0))),
		"host_tick": int(parsed.get("host_tick", 0)),
		"seat_uid": uid,
		"profile_exp": int(parsed.get("profile_exp", 0)),
		"best_floor": 0,
		"unlocks": (parsed.get("unlocks", []) as Array).duplicate(),
	}
	var next: Dictionary = _loot_inbox.apply_bundle(store.document(), bundle)
	var status := str(next.get("status", OnlineRewardScript.STATUS_REJECTED))
	if status == OnlineRewardScript.STATUS_REJECTED:
		reward_handled.emit(status, wire_key)
		return
	if status == OnlineRewardScript.STATUS_APPLIED:
		var slots_v: Variant = (next.get("profile", {}) as Dictionary).get("slots", [])
		var slot: Dictionary = (slots_v as Array)[index] if slots_v is Array else {}
		var seen: Dictionary = slot.get("stats_seen", {}) if slot.get("stats_seen", {}) is Dictionary else {}
		var saved := store.set_progress(
			index,
			int(slot.get("profile_exp", 0)),
			int(seen.get("best_floor", 0)),
			int(seen.get("runs", 0)),
			slot.get("unlocks", []),
			slot.get("applied_grants", []),
		)
		if not bool(saved.get("ok", false)):
			# Niet op schijf: runtime-set weggooien, anders telt een resend als duplicate.
			_loot_inbox = null
			reward_handled.emit("save_failed", wire_key)
			return
	_send_to(Protocol.HOST_PEER_ID, Protocol.Kind.REWARD_ACK, {
		"grant_key": wire_key,
	}, Protocol.VERSION_ONLINE)
	reward_handled.emit(status, wire_key)


static func _profile_index(store: OnlineProfile, uid: String) -> int:
	for i in OnlineProfileScript.SLOT_COUNT:
		if store.has_slot(i) and str(store.get_slot(i).get("uid", "")).to_lower() == uid:
			return i
	return -1


func _on_client_v2(msg: Dictionary) -> void:
	if not bool(msg.get("ok", false)):
		_set_refused(Protocol.Refuse.BAD_PACKET)
		return
	var kind := int(msg.get("kind", 0))
	var body: Dictionary = msg.get("body", {})
	if not bool(msg.get("compatible", false)):
		if kind == Protocol.Kind.REFUSE:
			_set_refused(int(body.get("reason", Protocol.Refuse.VERSION)))
		else:
			_set_refused(Protocol.Refuse.VERSION)
		return
	match kind:
		Protocol.Kind.REFUSE:
			_set_refused(int(body.get("reason", Protocol.Refuse.BAD_PACKET)))
		Protocol.Kind.WELCOME:
			_take_welcome_v2(body)
		Protocol.Kind.ROSTER:
			_apply_roster_v2(body)
		Protocol.Kind.EMOTE:
			_emit_emote_local(body)
		Protocol.Kind.READY:
			_on_ready_remote(body)
		Protocol.Kind.SIM_SELECT:
			_on_sim_remote(body)
		Protocol.Kind.REWARD_BUNDLE:
			_on_reward_bundle(body)
		Protocol.Kind.SESSION_END:
			_on_session_end(body)
		Protocol.Kind.START_GAME:
			if phase == Phase.IN:
				start_body = body.duplicate()
				start_game_received.emit()
		Protocol.Kind.COLO_STATE:
			_on_colo_state(body)


func _take_welcome_v2(body: Dictionary) -> void:
	var slot := int(body.get("slot", Protocol.NO_SLOT))
	var uid := str(body.get("uid", ""))
	if slot < 0 or slot >= Protocol.MAX_PLAYERS or uid != str(_online_profile.get("uid", "")):
		_set_refused(Protocol.Refuse.BAD_PACKET)
		return
	local_slot = slot
	local_character = AvatarBlob.base_hero(str(_online_profile.get("class_id", "")))
	if local_character == "":
		_set_refused(Protocol.Refuse.BAD_PACKET)
		return
	phase = Phase.IN
	refuse_reason = Protocol.Refuse.NONE
	_refresh_view_controllers()
	assigned.emit(local_slot, local_character)


func _apply_roster_v2(body: Dictionary) -> void:
	var parsed := Codec.read_roster_v2(body)
	if not bool(parsed.get("ok", false)):
		return
	var next: Array[Dictionary] = []
	for item in parsed.get("seats", []):
		if not (item is Dictionary):
			return
		var seat_row: Dictionary = item
		var seat := int(seat_row.get("seat", Protocol.NO_SLOT))
		var class_id := str(seat_row.get("class_id", ""))
		var wire := str(seat_row.get("controller", ""))
		var display := str(seat_row.get("name", ""))
		var look: PackedByteArray = seat_row.get("look", PackedByteArray())
		next.append({
			"peer_id": 0,
			"slot": seat,
			"seat": seat,
			"character_id": AvatarBlob.base_hero(class_id),
			"display_name": display,
			"uid": str(seat_row.get("uid", "")),
			"name": display,
			"class": class_id,
			"wire_controller": wire,
			"controller": Codec.view_controller(wire, seat, local_slot),
			"look": look,
		})
		if seat_row.get("stat", null) is Dictionary:
			next[next.size() - 1]["stat"] = (seat_row["stat"] as Dictionary).duplicate(true)
		if seat_row.get("caps", null) is Array:
			next[next.size() - 1]["caps"] = (seat_row["caps"] as Array).duplicate()
		if Codec.sanitize_modes_v(seat_row.get(Protocol.MODES_FIELD, null)) > 0:
			next[next.size() - 1][Protocol.MODES_FIELD] = Codec.sanitize_modes_v(seat_row[Protocol.MODES_FIELD])
		# Review #636: unlock-staat van de host; read_roster_v2 laat hem alleen op de host-rij (wire "local") staan.
		if seat_row.has(Protocol.MODES_OPEN_FIELD):
			next[next.size() - 1][Protocol.MODES_OPEN_FIELD] = Codec.sanitize_modes_open(seat_row[Protocol.MODES_OPEN_FIELD])
		if seat_row.has(Protocol.COLO_OPEN_FIELD):
			next[next.size() - 1][Protocol.COLO_OPEN_FIELD] = Codec.sanitize_colo_open(seat_row[Protocol.COLO_OPEN_FIELD])
	slots = next
	_prune_ready()
	roster_changed.emit()


func _refresh_view_controllers() -> void:
	if local_slot == Protocol.NO_SLOT:
		return
	for row in slots:
		var wire := str(row.get("wire_controller", ""))
		if wire == "":
			continue
		row["controller"] = Codec.view_controller(wire, int(row.get("seat", Protocol.NO_SLOT)), local_slot)


func _on_ready_remote(body: Dictionary) -> void:
	if phase != Phase.IN:
		return
	var parsed := Codec.read_ready(body)
	if not bool(parsed.get("ok", false)):
		return
	_store_ready(int(parsed.get("seat", Protocol.NO_SLOT)), bool(parsed.get("ready", false)))


func _on_sim_remote(body: Dictionary) -> void:
	if phase != Phase.IN:
		return
	var parsed := Codec.read_sim_select(body)
	if not bool(parsed.get("ok", false)):
		return
	sim_id = str(parsed.get("sim", ""))
	sim_mode = str(parsed.get("mode", ""))
	sim_selected.emit(sim_id, sim_mode)


func _emit_emote_local(body: Dictionary) -> void:
	if phase != Phase.IN:
		return
	var parsed := Codec.read_emote(body)
	if not bool(parsed.get("ok", false)):
		return
	emote_received.emit(int(parsed.get("seat", 0)), int(parsed.get("emote_id", 0)))


func _add_online_slot(peer_id: int, seat: int, norm: Dictionary, controller: String) -> void:
	var class_id := str(norm.get("class_id", ""))
	var display := str(norm.get("name", ""))
	var look: PackedByteArray = norm.get("look", PackedByteArray())
	slots.append({
		"peer_id": peer_id,
		"slot": seat,
		"seat": seat,
		"character_id": AvatarBlob.base_hero(class_id),
		"display_name": display,
		"uid": str(norm.get("uid", "")),
		"name": display,
		"class": class_id,
		"controller": controller,
		"wire_controller": controller,
		"look": look,
	})
	# MP-split fase 5: door de host gevalideerde stat-sleutel (Codec.normalize_profile).
	if norm.get("stat", null) is Dictionary:
		slots[slots.size() - 1]["stat"] = (norm["stat"] as Dictionary).duplicate(true)
	# P5 PR B: capability uit HELLO (host) of uit de roster (gast). De host-eigen rij krijgt die van deze build.
	var caps: Array[String] = Codec.sanitize_caps(norm.get("caps", []))
	if peer_id == Protocol.HOST_PEER_ID and controller == Protocol.CTRL_LOCAL:
		caps = Codec.LOCAL_CAPS.duplicate()
	if not caps.is_empty():
		slots[slots.size() - 1]["caps"] = caps
	# Fase 10: apart veld modes_v (host uit HELLO, gast uit de roster; host-eigen rij = deze build).
	var mv := Codec.sanitize_modes_v(norm.get(Protocol.MODES_FIELD, null))
	if peer_id == Protocol.HOST_PEER_ID and controller == Protocol.CTRL_LOCAL:
		mv = Protocol.MODES_V
	if mv > 0:
		slots[slots.size() - 1][Protocol.MODES_FIELD] = mv
	roster_changed.emit()


func _emit_roster() -> void:
	if protocol_version == Protocol.VERSION_ONLINE:
		_broadcast(Protocol.Kind.ROSTER, Codec.roster_body_from_slots(slots))
	else:
		_broadcast(Protocol.Kind.ROSTER, {"roster": _roster_payload()})


func _on_client_packet(msg: Dictionary) -> void:
	if protocol_version == Protocol.VERSION_ONLINE:
		_on_client_v2(msg)
		return
	if not bool(msg["ok"]) or not bool(msg["compatible"]):
		_set_refused(Protocol.Refuse.BAD_PACKET)
		return
	match int(msg["kind"]):
		Protocol.Kind.REFUSE:
			_set_refused(int((msg["body"] as Dictionary).get("reason", Protocol.Refuse.BAD_PACKET)))
		Protocol.Kind.WELCOME:
			_take_welcome(msg["body"])
		Protocol.Kind.ROSTER:
			_apply_roster(msg["body"])
		Protocol.Kind.SESSION_END:
			_on_session_end(msg["body"])
		Protocol.Kind.START_GAME:
			if phase == Phase.IN:
				start_game_received.emit()


func _take_welcome(body: Dictionary) -> void:
	local_slot = int(body.get("slot", Protocol.NO_SLOT))
	local_character = str(body.get("character_id", ""))
	if local_slot == Protocol.NO_SLOT or local_character == "":
		_set_refused(Protocol.Refuse.BAD_PACKET)
		return
	phase = Phase.IN
	refuse_reason = Protocol.Refuse.NONE
	assigned.emit(local_slot, local_character)


func _on_session_end(body: Dictionary) -> void:
	if phase != Phase.IN and phase != Phase.JOINING:
		return
	var reason := str((body as Dictionary).get("reason", "ended"))
	# Zacht (alleen de run stopt): verbinding, stoel en kamer blijven; de scène brengt ons terug naar de hal.
	if Protocol.session_end_is_soft(reason) and phase == Phase.IN:
		reset_round()
		session_ended.emit(reason)
		return
	phase = Phase.LOST
	local_slot = Protocol.NO_SLOT
	local_character = ""
	session_ended.emit(reason)
	_drop_socket()


func _apply_roster(body: Dictionary) -> void:
	var raw_v: Variant = body.get("roster", [])
	if not (raw_v is Array):
		return
	var next: Array[Dictionary] = []
	for item in raw_v:
		if item is Dictionary:
			next.append(_row_from_net(item))
	slots = next
	roster_changed.emit()


func _refuse(peer_id: int, reason: int) -> void:
	# Versie-weigering gaat als v1 de deur uit, zodat een oude build de reden leest.
	var ver := Protocol.VERSION if reason == Protocol.Refuse.VERSION else protocol_version
	_send_to(peer_id, Protocol.Kind.REFUSE, {"reason": reason}, ver)
	_queue_kick(peer_id)


func _queue_kick(peer_id: int) -> void:
	if not _kick_queued.has(peer_id):
		_kick_queued.append(peer_id)


func _flush_kicks() -> void:
	if _peer == null:
		_kick_queued.clear()
		return
	for id in _kick_queued:
		if _remotes.has(id):
			_peer.disconnect_peer(id)
	_kick_queued.clear()


func _set_refused(reason: int) -> void:
	if phase == Phase.IN:
		return
	refuse_reason = reason
	phase = Phase.REFUSED
	local_slot = Protocol.NO_SLOT
	refused.emit(reason)
	_drop_socket()


## Peer loslaten zonder de stoel of de weiger-reden te wissen. Niet nog eens pollen:
## een dode ENet-peer geeft anders een fout in poll().
func _drop_socket() -> void:
	if _peer == null:
		return
	_suppress = true
	var peer := _peer
	_peer = null
	peer.close()
	_suppress = false


func _add_slot(peer_id: int, slot: int, character_id: String, display_name: String) -> void:
	slots.append({
		"peer_id": peer_id,
		"slot": slot,
		"character_id": character_id,
		"display_name": display_name,
	})
	roster_changed.emit()


func _remove_peer(peer_id: int) -> bool:
	var next: Array[Dictionary] = []
	var removed := false
	for row in slots:
		if int(row["peer_id"]) == peer_id:
			removed = true
			continue
		next.append(row)
	if removed:
		_stat_refresh_bucket.erase(peer_id)
		slots = next
		_prune_ready()
		roster_changed.emit()
	return removed


func _peer_slotted(peer_id: int) -> bool:
	for row in slots:
		if int(row["peer_id"]) == peer_id:
			return true
	return false


func _roster_payload() -> Array:
	var out: Array = []
	for row in slots:
		out.append(_row_from_net(row))
	return out


func _row_from_net(raw: Dictionary) -> Dictionary:
	return {
		"peer_id": int(raw.get("peer_id", 0)),
		"slot": int(raw.get("slot", Protocol.NO_SLOT)),
		"character_id": str(raw.get("character_id", "")),
		"display_name": str(raw.get("display_name", "")),
	}


func _unicast_remotes(kind: int, body: Dictionary) -> void:
	for row in slots:
		var peer_id := int(row["peer_id"])
		if peer_id == Protocol.HOST_PEER_ID:
			continue
		_send_to(peer_id, kind, body, protocol_version)


func _broadcast(kind: int, body: Dictionary) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
	_peer.put_packet(Protocol.encode(kind, body, protocol_version))
	_peer.poll()


func _send_to(peer_id: int, kind: int, body: Dictionary, version: int = Protocol.VERSION) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(peer_id)
	_peer.put_packet(Protocol.encode(kind, body, version))
	_peer.poll()


# --- P5 Colosseum PR B: capability-poort en COLO_STATE -----------------------------------

## Heeft deze lobby-rij de capability? AI-stoelen hebben geen peer en tellen niet.
func row_has_cap(row: Dictionary, cap: String) -> bool:
	return Codec.has_cap(row, cap)


## Fase 10 (review #636): de stoel van de HOST in deze party (wire "local"). Let op: op een gast is dit de
## host-stoel, NIET de eigen rij van de gast (die heeft wire "remote" en view-controller "local").
## Invariant: alleen de host heeft wire "local" (zie docs/mp_split/PHASE10.md).
func host_party_row() -> Dictionary:
	for row in slots:
		if str(row.get("wire_controller", row.get("controller", ""))) == Protocol.CTRL_LOCAL:
			return row
	return {}


## Alias van host_party_row() (review #636 ronde 2: oude naam blijft werken).
func host_row() -> Dictionary:
	return host_party_row()


## Host: zet de unlock-staat van deze party op de eigen rij en stuurt de roster alleen bij een wijziging.
## Gasten lezen hem (host_modes_open) voor hun platen; het besluit blijft bij de host (press_start).
func set_host_modes_open(modes: Array) -> bool:
	if not is_host:
		return false
	var clean := Codec.sanitize_modes_open(modes)
	for row in slots:
		if int(row.get("peer_id", 0)) == Protocol.HOST_PEER_ID and str(row.get("wire_controller", "")) == Protocol.CTRL_LOCAL:
			var had: Variant = row.get(Protocol.MODES_OPEN_FIELD, null)
			if had is Array and Codec.sanitize_modes_open(had) == clean:
				return false
			row[Protocol.MODES_OPEN_FIELD] = clean
			if protocol_version == Protocol.VERSION_ONLINE and _peer != null:
				_emit_roster()
			return true
	return false


## Fase 11 (merchant-scherm): de host zet na een aankoop de eigen stat-sleutel (level + gear) op de eigen rij, zodat
## de roster (en dus de party-opbouw bij Start) de nieuwe uitrusting kent. Gevalideerd zoals bij HELLO (MpStatKey.sanitize).
## ROSTER alleen bij een wijziging. Een gast gebruikt refresh_own_stat (PR C, HELLO naar de host).
func set_host_stat(stat: Dictionary) -> bool:
	if not is_host:
		return false
	for row in slots:
		if int(row.get("peer_id", 0)) == Protocol.HOST_PEER_ID and str(row.get("wire_controller", "")) == Protocol.CTRL_LOCAL:
			var clean := MpStatKeyC.sanitize(str(row.get("class", row.get("class_id", ""))), stat)
			var had: Variant = row.get("stat", null)
			if had is Dictionary and (had as Dictionary) == clean:
				return false
			row["stat"] = clean
			if protocol_version == Protocol.VERSION_ONLINE and _peer != null:
				_emit_roster()
			roster_changed.emit()
			return true
	return false


## Fase 12 PR C: host zet welke Colosseum-circuits deze party kan starten; ROSTER alleen bij een wijziging.
func set_host_colo_open(modes: Array) -> bool:
	if not is_host:
		return false
	var clean := Codec.sanitize_colo_open(modes)
	for row in slots:
		if int(row.get("peer_id", 0)) == Protocol.HOST_PEER_ID and str(row.get("wire_controller", "")) == Protocol.CTRL_LOCAL:
			var had: Variant = row.get(Protocol.COLO_OPEN_FIELD, null)
			if had is Array and Codec.sanitize_colo_open(had) == clean:
				return false
			row[Protocol.COLO_OPEN_FIELD] = clean
			if protocol_version == Protocol.VERSION_ONLINE and _peer != null:
				_emit_roster()
			return true
	return false


## Fase 12 PR C: Colosseum-circuits die de host open heeft (host-rij). Ontbreekt het veld (oude host): leeg = alles dicht.
func host_colo_open() -> Array[String]:
	return Codec.sanitize_colo_open(host_party_row().get(Protocol.COLO_OPEN_FIELD, []))


## Wat de host open heeft (uit de host-rij). Ontbreekt het veld (oude host): leeg = alleen Easy.
func host_modes_open() -> Array[String]:
	return Codec.sanitize_modes_open(host_party_row().get(Protocol.MODES_OPEN_FIELD, []))


## Host, fase 10: mag een Normal/Hard-run starten? Alleen online (v2) en elke menselijke gast heeft modes_v (apart veld).
func modes_capable() -> bool:
	if not is_host or protocol_version != Protocol.VERSION_ONLINE:
		return false
	for row in slots:
		var peer_id := int(row.get("peer_id", 0))
		if peer_id == Protocol.HOST_PEER_ID or peer_id <= 0:
			continue
		if str(row.get("wire_controller", row.get("controller", ""))) == Protocol.CTRL_AI:
			continue
		if not Codec.has_modes(row):
			return false
	return true


## Host: mag een Colosseum-run starten? Alleen online (v2) en elke menselijke gast heeft "colo".
func colo_capable() -> bool:
	if not is_host or protocol_version != Protocol.VERSION_ONLINE:
		return false
	for row in slots:
		var peer_id := int(row.get("peer_id", 0))
		if peer_id == Protocol.HOST_PEER_ID or peer_id <= 0:
			continue
		if str(row.get("wire_controller", row.get("controller", ""))) == Protocol.CTRL_AI:
			continue
		if not row_has_cap(row, Protocol.CAP_COLO):
			return false
	return true


## Host: START_GAME met "colo": 1. false = niet verstuurd (capability ontbreekt of geen host).
func host_start_colo(body: Dictionary) -> bool:
	if not is_host or _peer == null:
		return false
	if not colo_capable():
		colo_blocked += 1
		return false
	var b := body.duplicate()
	b["colo"] = 1
	host_start_game(b)
	return true


## Host: COLO_STATE naar elke peer MET de capability (nooit broadcast). Ongeldige body = niets.
## Geeft het aantal peers dat het pakket kreeg.
func send_colo_state(body: Dictionary) -> int:
	if not is_host or _peer == null or protocol_version != Protocol.VERSION_ONLINE:
		return 0
	if not bool(Codec.read_colo_state(body).get("ok", false)):
		return 0
	var sent := 0
	for row in slots:
		var peer_id := int(row.get("peer_id", 0))
		if peer_id == Protocol.HOST_PEER_ID or peer_id <= 0:
			continue
		if not row_has_cap(row, Protocol.CAP_COLO):
			colo_blocked += 1
			continue
		_send_to(peer_id, Protocol.Kind.COLO_STATE, body, Protocol.VERSION_ONLINE)
		sent += 1
	return sent


## Gast: elk COLO_STATE gaat eerst door Codec.read_colo_state; pas daarna wordt iets bewaard of getoond.
## De host verwerkt dit kind niet (hij is de bron). Ongeldig = genegeerd (geen REFUSE: de verbinding blijft).
func _on_colo_state(body: Dictionary) -> void:
	if is_host or phase != Phase.IN:
		return
	var parsed := Codec.read_colo_state(body)
	if not bool(parsed.get("ok", false)):
		colo_rejected += 1
		return
	colo_state = parsed
	colo_state_received.emit(parsed)

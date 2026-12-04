class_name ActionCoopSession
extends Node
## Host-autoritaire sync in de Action-sandbox. SceneTree-multiplayer alleen hier.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Sim := preload("res://scripts/net/action_sandbox_sim.gd")
const Revive := preload("res://scripts/coop/coop_revive.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")

signal slot_removed(slot: int)
signal snapshot_applied(tick: int)
signal link_lost
## Run voorbij: "wipe" als elke stoel tegelijk down is. Het resultaatscherm komt later.
signal run_result(kind: String)

var is_host := false
var local_slot := Protocol.NO_SLOT
var sim: Sim
var arena: Node
## Echte SomArena stuurt snapshots; anders ActionSandboxSim (netsynctest).
var arena_drive := false
## false = lobby houdt de ENet-peer open na shutdown.
var own_peer := false
## true = LanLobby pollt en stuurt binaire pakketten via ingest_packet (geen dubbele poll).
var lobby_feed := false

var _peer: MultiplayerPeer
var _lobby: LanLobby
var _acc := 0.0
var _input_send_acc := 0.0
var _inputs: Array = []
var _interp: Array[Dictionary] = []
var _display: Dictionary = {}
var _stick := Vector2.ZERO
var _buttons := 0
var _lock_idx := -1
## 5b-2: MP-skillpositie (1..5) bij BTN_CAST; 0 = geen.
var _cast_idx := 0
var _peer_to_slot: Dictionary = {}
var _tick := 0
var _skip_arena_poll := false
var _result_sent := false
## Na shutdown(): geen ticks meer, ook niet in de rest van een lopende inhaal-lus of in dit frame.
var _stopped := false
## M6: alleen aan als de arena een stoel-controller heeft. Anders blijft drop = stoel vrij (v1).
var seats: RefCounted = null
var seat_takeover := false
## Teller voor INPUT van peers buiten de roster (anti-spoof / join-race).
var unknown_input_peer_drops := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


static func start_session(
		tree: SceneTree,
		peer: MultiplayerPeer,
		roster: Array,
		local_slot_in: int,
		use_tree_mp: bool = true,
		lobby: LanLobby = null,
) -> ActionCoopSession:
	var n := ActionCoopSession.new()
	n.name = "ActionCoopSession"
	tree.root.add_child(n)
	n._begin(peer, roster, local_slot_in, use_tree_mp)
	if lobby != null:
		n.attach_lobby_feed(lobby)
	return n


func attach_lobby_feed(lobby: LanLobby) -> void:
	_lobby = lobby
	lobby_feed = true
	lobby.bind_gameplay(self)


func ingest_packet(from_peer: int, raw: PackedByteArray) -> void:
	_handle_raw_packet(from_peer, raw)


func _begin(peer: MultiplayerPeer, roster: Array, local_slot_in: int, use_tree_mp: bool) -> void:
	_peer = peer
	local_slot = local_slot_in
	is_host = local_slot == Protocol.HOST_SLOT
	if use_tree_mp:
		var mp := get_tree().get_multiplayer()
		mp.multiplayer_peer = peer
		mp.peer_connected.connect(_on_peer_connected)
		mp.peer_disconnected.connect(_on_peer_disconnected)
	if peer is ENetMultiplayerPeer or peer is RelayPeer:
		peer.peer_disconnected.connect(_on_peer_disconnected)
	sim = Sim.new()
	sim.reset(roster, 4242)
	_build_peer_map(roster)


func attach_arena(p_arena: Node) -> void:
	arena = p_arena
	if arena and "coop_ring_no_pause" in arena:
		arena.coop_ring_no_pause = true
	# T1-vervolg (5b-2): een host-arena die deze sessie per tick drijft, tikt de wereld vanaf het eerste frame
	# alleen in coop_host_step (anders kan het eerste frame na setup_coop 1x dubbel tikken).
	if arena and is_host and arena_drive and "coop_host_driven" in arena and bool(arena.get("coop_sim_host")):
		arena.coop_host_driven = true


func bind_seats(sc: RefCounted) -> void:
	seats = sc
	seat_takeover = sc != null


func simulate_peer_drop(peer_id: int) -> void:
	_drop_peer(peer_id, "socket")


func note_ping_timeout(peer_id: int) -> void:
	_drop_peer(peer_id, "ping")


func set_local_input(stick: Vector2, attack: bool, ring: bool, lock_tap: bool, lock_idx: int = -1) -> void:
	_stick = stick
	_buttons = 0
	_cast_idx = 0
	if attack:
		_buttons |= Codec.BTN_ATTACK
	if ring:
		_buttons |= Codec.BTN_RING
	if lock_tap:
		_buttons |= Codec.BTN_LOCK_TAP
	_lock_idx = lock_idx
	_skip_arena_poll = true


## 5b-2 (tests/HUD-onafhankelijk): zet BTN_CAST + cast_idx bovenop de handmatige input van set_local_input.
func set_local_cast(cast_idx: int) -> void:
	# Zelfde grens als pack/unpack: buiten 1..CAST_IDX_MAX -> 0/genegeerd, bit uit.
	if cast_idx < 1 or cast_idx > MpSkillRulesC.CAST_IDX_MAX:
		_buttons &= ~Codec.BTN_CAST
		_cast_idx = 0
	else:
		_buttons |= Codec.BTN_CAST
		_cast_idx = cast_idx
	_skip_arena_poll = true


func shutdown(keep_peer: bool = true) -> void:
	# queue_free() haalt de sessie pas aan het einde van het frame weg; de scènewissel (deferred) haalt de arena
	# in datzelfde frame al uit de boom. Zonder dit tikte _host_frame nog een losse arena
	# ("create_timer on null", som_enemy_read.gd begin_telegraph).
	_stopped = true
	set_process(false)
	if lobby_feed and _lobby != null:
		_lobby.unbind_gameplay()
		_lobby = null
		lobby_feed = false
	if is_inside_tree():
		var mp := get_tree().get_multiplayer()
		if mp != null and mp.multiplayer_peer == _peer:
			mp.multiplayer_peer = null
	if _peer != null and own_peer and not keep_peer:
		_peer.close()
	_peer = null
	queue_free()


func _process(delta: float) -> void:
	if _stopped:
		return
	if _peer != null and not lobby_feed:
		_peer.poll()
	if not lobby_feed:
		_drain_packets()
	# shutdown() kan vanuit poll / _drain_packets / _drop_peer komen na de check hierboven.
	if _stopped:
		return
	if arena_drive and arena != null:
		_poll_local_from_arena()
	if is_host:
		_host_frame(delta)
	else:
		_guest_frame(delta)
	_push_arena()


func _poll_local_from_arena() -> void:
	if _skip_arena_poll:
		_skip_arena_poll = false
		return
	if arena == null or not arena.has_method("coop_poll_local_input"):
		return
	var inp: Dictionary = arena.coop_poll_local_input()
	if inp.is_empty():
		return
	_stick = inp.get("stick", Vector2.ZERO)
	_buttons = int(inp.get("buttons", 0))
	_lock_idx = int(inp.get("lock_idx", -1))
	_cast_idx = int(inp.get("cast_idx", 0))


func _host_frame(delta: float) -> void:
	_collect_local_input()
	_acc += delta
	var input_dt := 1.0 / float(Protocol.INPUT_HZ)
	_input_send_acc += delta
	while _input_send_acc >= input_dt:
		_input_send_acc -= input_dt
	while _acc >= Sim.TICK_DT:
		_acc -= Sim.TICK_DT
		if arena_drive and arena != null and arena.has_method("coop_host_step"):
			arena.coop_host_step(_inputs.duplicate(), Sim.TICK_DT)
			_tick += 1
			if _tick % (Protocol.SIM_HZ / Protocol.SNAPSHOT_HZ) == 0:
				_broadcast_snapshot(arena.coop_encode_snapshot(_tick))
		else:
			sim.host_tick(_inputs.duplicate())
			if sim.tick % (Protocol.SIM_HZ / Protocol.SNAPSHOT_HZ) == 0:
				_broadcast_snapshot(sim.encode_snapshot())
		_inputs.clear()
		poll_result()
		# run_result (wipe) kan de sessie stoppen: de rest van de inhaal-lus tikt dan niet meer.
		if _stopped:
			return


func _guest_frame(delta: float) -> void:
	_input_send_acc += delta
	var input_dt := 1.0 / float(Protocol.INPUT_HZ)
	while _input_send_acc >= input_dt:
		_input_send_acc -= input_dt
		_send_input_packet()
	_apply_interpolation(delta)


func poll_result() -> void:
	if _result_sent:
		return
	var wiped := false
	# OnlineHal heeft geen coop_wiped. Object.get geeft dan null, en bool(null)
	# is in Godot 4.3 geen constructor. null == true blijft false.
	if arena_drive and arena != null and arena.get("coop_wiped") == true:
		wiped = true
	elif sim != null and sim.get("wiped") == true:
		wiped = true
	if not wiped:
		return
	_result_sent = true
	run_result.emit(Revive.RESULT_WIPE)


func _collect_local_input() -> void:
	if local_slot == Protocol.NO_SLOT:
		return
	var row := {
		"slot": local_slot,
		"stick": _stick,
		"buttons": _buttons,
		"lock_idx": _lock_idx,
	}
	if _buttons & Codec.BTN_CAST:
		row["cast_idx"] = _cast_idx      # 5b-2: alleen met het cast-bit (anders dezelfde rij als voorheen)
	_inputs.append(row)


func _send_input_packet() -> void:
	if _peer == null or local_slot == Protocol.NO_SLOT:
		return
	var raw := Codec.pack_wire_input(local_slot, _stick, _buttons, _lock_idx, _cast_idx)
	_peer.set_target_peer(Protocol.HOST_PEER_ID)
	_peer.put_packet(raw)


func _broadcast_snapshot(raw: PackedByteArray) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(MultiplayerPeer.TARGET_PEER_BROADCAST)
	_peer.put_packet(raw)


func _drain_packets() -> void:
	if _peer == null:
		return
	while _peer.get_available_packet_count() > 0:
		var from_peer := _peer.get_packet_peer()
		var raw := _peer.get_packet()
		_handle_raw_packet(from_peer, raw)


func _handle_raw_packet(from_peer: int, raw: PackedByteArray) -> void:
	if raw.is_empty():
		return
	var kind := int(raw[0])
	if kind == Protocol.BinKind.INPUT and is_host:
		var body := Codec.unpack_wire_input(raw)
		if not body.is_empty():
			_accept_remote_input(from_peer, body)
	elif kind == Protocol.BinKind.SNAPSHOT and not is_host:
		var snap := Codec.unpack_snapshot(raw)
		if not snap.is_empty():
			_push_interp(snap)


func _push_interp(snap: Dictionary) -> void:
	_interp.append(snap)
	while _interp.size() > 4:
		_interp.pop_front()
	if not arena_drive:
		sim.apply_snapshot(snap)
	snapshot_applied.emit(int(snap.get("tick", 0)))


func _apply_interpolation(_delta: float) -> void:
	if _interp.is_empty():
		return
	_display = _interp.back()


func _push_arena() -> void:
	if arena == null or not arena.has_method("apply_coop_snapshot"):
		return
	if is_host:
		return
	if _display.is_empty():
		return
	arena.apply_coop_snapshot(_display)


func sync_roster(slots: Array) -> void:
	_build_peer_map(slots)
	if arena != null and arena.has_method("coop_sync_roster"):
		arena.coop_sync_roster(slots)
	if not arena_drive:
		sim.reset(slots, 4242)


func _build_peer_map(roster: Array) -> void:
	_peer_to_slot.clear()
	for row in roster:
		_peer_to_slot[int(row.get("peer_id", 0))] = int(row.get("slot", Protocol.NO_SLOT))


func _accept_remote_input(from_peer: int, body: Dictionary) -> void:
	var slot := int(_peer_to_slot.get(from_peer, Protocol.NO_SLOT))
	if slot == Protocol.NO_SLOT:
		unknown_input_peer_drops += 1
		return
	body["slot"] = slot
	body["lock_idx"] = _clamp_lock_idx(int(body.get("lock_idx", -1)))
	_upsert_input(body)


func _upsert_input(body: Dictionary) -> void:
	var slot := int(body.get("slot", Protocol.NO_SLOT))
	for i in _inputs.size():
		if int(_inputs[i].get("slot", Protocol.NO_SLOT)) == slot:
			_inputs[i] = body
			return
	_inputs.append(body)


func _clamp_lock_idx(lock_idx: int) -> int:
	if lock_idx < 0:
		return -1
	var cap := Protocol.SNAPSHOT_ENEMY_BUDGET
	if sim != null:
		cap = mini(cap, maxi(sim.enemies.size(), 1))
	return clampi(lock_idx, 0, cap - 1)


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	# Host-wegval (wij zijn gast): sessie-einde, geen migratie.
	_drop_peer(id, "socket")


func _drop_peer(id: int, reason: String) -> void:
	if not is_host:
		link_lost.emit()
		shutdown(true)
		return
	var slot := int(_peer_to_slot.get(id, Protocol.NO_SLOT))
	if slot == Protocol.NO_SLOT:
		return
	if seat_takeover and _handoff_to_ai(slot, reason):
		_peer_to_slot.erase(id)
		if arena_drive and arena != null and arena.has_method("coop_encode_snapshot"):
			_broadcast_snapshot(arena.coop_encode_snapshot(_tick))
		elif not arena_drive and sim != null:
			_broadcast_snapshot(sim.encode_snapshot())
		return
	if arena != null and arena.has_method("coop_deactivate_slot"):
		arena.coop_deactivate_slot(slot)
	else:
		sim.deactivate_slot(slot)
	_peer_to_slot.erase(id)
	slot_removed.emit(slot)
	if arena_drive and arena != null and arena.has_method("coop_encode_snapshot"):
		_broadcast_snapshot(arena.coop_encode_snapshot(_tick))
	elif not arena_drive:
		_broadcast_snapshot(sim.encode_snapshot())


func _handoff_to_ai(slot: int, reason: String) -> bool:
	if arena != null and arena.has_method("coop_guest_lost"):
		return bool(arena.coop_guest_lost(slot, reason))
	if seats != null and seats.has_method("guest_lost"):
		return bool(seats.guest_lost(slot, reason))
	return false

extends Node
## shutdown() tijdens _drain_packets/_drop_peer stopt de rest van het frame. Runner-only:
##   godot --path . -- --sessionstopdraintest
## Achtergrond (#656-nit): _process checkt _stopped alleen bovenaan. shutdown() vanuit
## _peer.poll()/_drain_packets/_drop_peer (na die check) liet daarna nog één _host_frame of
## _guest_frame lopen. Bestaande suites worden hier niet gewijzigd.

const Session := preload("res://scripts/net/action_coop_session.gd")

const FAKE_ARENA := """
extends Node
var coop_sim_host := true
var coop_wiped := false
var steps := 0
func coop_host_step(_inputs: Array, _dt: float) -> void:
	steps += 1
func coop_encode_snapshot(_tick: int) -> PackedByteArray:
	return PackedByteArray()
"""

## Nep-peer: kan tijdens poll() of tijdens _drain_packets (get_available_packet_count) de sessie stoppen.
const DRAIN_PEER := """
extends MultiplayerPeerExtension
var session: Node
var stop_on_poll := false
var stop_on_drain := false
var drop_on_poll := false
var _transfer_mode := 2
var _transfer_channel := 0
var _target := 0
var _refuse := false
func _poll() -> void:
	if session == null:
		return
	if stop_on_poll:
		session.shutdown(true)
	elif drop_on_poll:
		session.simulate_peer_drop(1)
func _get_available_packet_count() -> int:
	if stop_on_drain and session != null:
		session.shutdown(true)
	return 0
func _get_packet_script() -> PackedByteArray:
	return PackedByteArray()
func _get_packet_peer() -> int:
	return 1
func _get_packet_mode() -> TransferMode:
	return TRANSFER_MODE_RELIABLE
func _get_packet_channel() -> int:
	return 0
func _put_packet_script(_buf: PackedByteArray) -> Error:
	return OK
func _set_target_peer(p_peer: int) -> void:
	_target = p_peer
func _get_max_packet_size() -> int:
	return 2048
func _set_transfer_channel(p_channel: int) -> void:
	_transfer_channel = p_channel
func _get_transfer_channel() -> int:
	return _transfer_channel
func _set_transfer_mode(p_mode: TransferMode) -> void:
	_transfer_mode = p_mode
func _get_transfer_mode() -> TransferMode:
	return _transfer_mode as TransferMode
func _set_refuse_new_connections(p_enable: bool) -> void:
	_refuse = p_enable
func _is_refusing_new_connections() -> bool:
	return _refuse
func _is_server() -> bool:
	return true
func _get_unique_id() -> int:
	return 1
func _get_connection_status() -> ConnectionStatus:
	return CONNECTION_CONNECTED
func _is_server_relay_supported() -> bool:
	return true
func _close() -> void:
	pass
func _disconnect_peer(_peer: int, _force: bool) -> void:
	pass
"""

var failures := 0
var passes := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _rows() -> Array:
	return [
		{"slot": 0, "peer_id": 1, "uid": "aaaa0000", "wire_controller": "local", "stat": {"cb": {"easy": 0}}},
		{"slot": 1, "peer_id": 2, "uid": "bbbb0000", "wire_controller": "remote", "stat": {"cb": {"easy": 0}}},
	]


func _make_peer() -> MultiplayerPeerExtension:
	var peer := MultiplayerPeerExtension.new()
	var script := GDScript.new()
	script.source_code = DRAIN_PEER
	script.reload()
	peer.set_script(script)
	return peer


func _make_arena() -> Node:
	var arena := Node.new()
	var script := GDScript.new()
	script.source_code = FAKE_ARENA
	script.reload()
	arena.set_script(script)
	add_child(arena)
	return arena


func _run() -> void:
	print("=== session_stop_drain_tests ===")
	_host_shutdown_during_drain()
	_host_shutdown_during_poll()
	_guest_drop_during_poll()
	_live_host_still_ticks()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


## Host: shutdown() vanuit _drain_packets (get_available_packet_count) mag _host_frame niet meer starten.
func _host_shutdown_during_drain() -> void:
	var arena := _make_arena()
	var peer := _make_peer()
	var ses: ActionCoopSession = Session.start_session(get_tree(), peer, _rows(), 0, false)
	ses.arena_drive = true
	ses.attach_arena(arena)
	peer.set("session", ses)
	peer.set("stop_on_drain", true)
	ses._process(1.01)
	check("host: shutdown tijdens _drain_packets tikt de arena niet meer (0 van 60)", int(arena.get("steps")) == 0)
	check("host: shutdown tijdens drain: sessie staat stil", ses._stopped and not ses.is_processing())
	arena.queue_free()


## Host: shutdown() vanuit _peer.poll() (zelfde pad als een drop-signaal in poll) idem.
func _host_shutdown_during_poll() -> void:
	var arena := _make_arena()
	var peer := _make_peer()
	var ses: ActionCoopSession = Session.start_session(get_tree(), peer, _rows(), 0, false)
	ses.arena_drive = true
	ses.attach_arena(arena)
	peer.set("session", ses)
	peer.set("stop_on_poll", true)
	ses._process(1.01)
	check("host: shutdown tijdens poll tikt de arena niet meer (0 van 60)", int(arena.get("steps")) == 0)
	check("host: shutdown tijdens poll: sessie staat stil", ses._stopped and not ses.is_processing())
	arena.queue_free()


## Gast: _drop_peer vanuit poll() roept shutdown() aan; _guest_frame mag daarna niet meer lopen.
func _guest_drop_during_poll() -> void:
	var peer := _make_peer()
	var ses: ActionCoopSession = Session.start_session(get_tree(), peer, _rows(), 1, false)
	peer.set("session", ses)
	peer.set("drop_on_poll", true)
	var acc_before: float = ses._input_send_acc
	ses._process(1.01)
	check("gast: _drop_peer tijdens poll stopt het frame (_input_send_acc onveranderd)", is_equal_approx(ses._input_send_acc, acc_before))
	check("gast: _drop_peer tijdens poll: sessie staat stil", ses._stopped and not ses.is_processing())


## Controle: zonder shutdown tikt de host-inhaal-lus gewoon door (60 ticks voor 1,01 s).
func _live_host_still_ticks() -> void:
	var arena := _make_arena()
	var peer := _make_peer()
	var ses: ActionCoopSession = Session.start_session(get_tree(), peer, _rows(), 0, false)
	ses.arena_drive = true
	ses.attach_arena(arena)
	peer.set("session", ses)
	ses._process(1.01)
	check("controle: levende host tikt 60 keer voor 1,01 s", int(arena.get("steps")) == 60 and ses._tick == 60)
	ses.shutdown(true)
	arena.queue_free()

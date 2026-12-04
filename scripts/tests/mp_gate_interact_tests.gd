extends Node
## MP-split fase 7b: overlap Colosseum-interact vs archivaris-radius in de Archive Gate.
## Runner-only: godot --path . -- --mpgateinteracttest
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE7B.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const HOST_UID := "d7b00001"
const REACH := 40.0
const OVERLAP_COLO := Vector2(322, 86)
const OVERLAP_ARCH := Vector2(322, 98)
const OUT_OF_RANGE := Vector2(176, 144)
const TIE := Vector2(318, 90)
const GATE_EDGE := Vector2(192, 128)
const COLO_EDGE := Vector2(340, 104)
const ARCH_EDGE := Vector2(296, 156)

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


func _run() -> void:
	print("=== mp_gate_interact_tests ===")
	await _geometry_and_interact()
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


func _geometry_and_interact() -> void:
	var gate = await _mp_gate()
	var lob := _stub_lobby()
	gate.lobby = lob
	gate.show_rows(lob.slots)

	check("punten ongewijzigd: gate (192, 88), merchant (72, 122), archivaris (296, 116), colo (340, 64)",
			gate.GATE_POINT == Vector2(192, 88) and gate.MERCHANT_POINT == Vector2(72, 122)
			and gate.ARCHIVIST_POINT == Vector2(296, 116) and gate.COLO_POINT == Vector2(340, 64))
	check("BOARD_REACH blijft 40", is_equal_approx(OnlineHal.BOARD_REACH, REACH))
	var dist_ca: float = gate.COLO_POINT.distance_to(gate.ARCHIVIST_POINT)
	check("alleen colo en archivaris overlappen (afstand 68.12 < 80)",
			is_equal_approx(dist_ca, 68.117547) and dist_ca < 2.0 * REACH
			and gate.GATE_POINT.distance_to(gate.MERCHANT_POINT) > 2.0 * REACH
			and gate.GATE_POINT.distance_to(gate.ARCHIVIST_POINT) > 2.0 * REACH
			and gate.GATE_POINT.distance_to(gate.COLO_POINT) > 2.0 * REACH
			and gate.MERCHANT_POINT.distance_to(gate.ARCHIVIST_POINT) > 2.0 * REACH
			and gate.MERCHANT_POINT.distance_to(gate.COLO_POINT) > 2.0 * REACH)

	check("interact_target op elk anker: eigen doel",
			gate.interact_target(gate.GATE_POINT) == "gate"
			and gate.interact_target(gate.COLO_POINT) == "colo"
			and gate.interact_target(gate.MERCHANT_POINT) == "merchant"
			and gate.interact_target(gate.ARCHIVIST_POINT) == "archivist")
	check("buiten alle cirkels: geen doel (spawnpunt)",
			gate.interact_target(OUT_OF_RANGE) == "" and not gate._blocked(OUT_OF_RANGE))
	check("rand inclusief: d=40 telt nog, vlak erbuiten niet",
			is_equal_approx(GATE_EDGE.distance_to(gate.GATE_POINT), REACH)
			and gate.interact_target(GATE_EDGE) == "gate"
			and gate.interact_target(GATE_EDGE + Vector2(0, 1)) == ""
			and is_equal_approx(COLO_EDGE.distance_to(gate.COLO_POINT), REACH)
			and gate.interact_target(COLO_EDGE) == "colo"
			and is_equal_approx(ARCH_EDGE.distance_to(gate.ARCHIVIST_POINT), REACH)
			and gate.interact_target(ARCH_EDGE) == "archivist")

	check("overlap dichter bij colo (322, 86) is begaanbaar en kiest colo",
			not gate._blocked(OVERLAP_COLO)
			and OVERLAP_COLO.distance_to(gate.COLO_POINT) < OVERLAP_COLO.distance_to(gate.ARCHIVIST_POINT)
			and OVERLAP_COLO.distance_to(gate.COLO_POINT) <= REACH
			and OVERLAP_COLO.distance_to(gate.ARCHIVIST_POINT) <= REACH
			and gate.interact_target(OVERLAP_COLO) == "colo")
	check("overlap dichter bij archivaris (322, 98) is begaanbaar en kiest archivaris",
			not gate._blocked(OVERLAP_ARCH)
			and OVERLAP_ARCH.distance_to(gate.ARCHIVIST_POINT) < OVERLAP_ARCH.distance_to(gate.COLO_POINT)
			and OVERLAP_ARCH.distance_to(gate.COLO_POINT) <= REACH
			and OVERLAP_ARCH.distance_to(gate.ARCHIVIST_POINT) <= REACH
			and gate.interact_target(OVERLAP_ARCH) == "archivist")
	check("gelijke afstand (midden, in het bureau): tie-break colo vóór archivaris",
			is_equal_approx(TIE.distance_to(gate.COLO_POINT), TIE.distance_to(gate.ARCHIVIST_POINT))
			and TIE.distance_to(gate.COLO_POINT) <= REACH
			and gate.interact_target(TIE) == "colo")

	_assert_fired(gate, gate.GATE_POINT, "gate", "interact op de dungeon-gate opent het moduspaneel")
	_assert_fired(gate, gate.COLO_POINT, "colo", "interact op het Colosseum-punt opent het circuitpaneel")
	_assert_fired(gate, gate.MERCHANT_POINT, "merchant", "interact op de koopman opent de winkel of de merchant-melding")
	_assert_fired(gate, gate.ARCHIVIST_POINT, "archivist", "interact op de archivaris toont de archivaris-melding")
	_assert_fired(gate, OVERLAP_COLO, "colo", "overlap dichter bij colo: circuitpaneel, niet de archivaris")
	_assert_fired(gate, OVERLAP_ARCH, "archivist", "overlap dichter bij archivaris: archivaris-melding, niet het circuitpaneel")
	_assert_fired(gate, OUT_OF_RANGE, "", "buiten bereik: niets opent, geen melding")
	_assert_fired(gate, COLO_EDGE, "colo", "colo-rand d=40: circuitpaneel")
	_assert_fired(gate, ARCH_EDGE, "archivist", "archivaris-rand d=40: archivaris-melding")

	_free_gate(gate, lob)


func _assert_fired(gate, at: Vector2, want: String, label: String) -> void:
	_reset_ui(gate)
	gate.place_local(at)
	var body = gate.local_body()
	check(label + ": lichaam staat op het punt", body != null and body.position == at)
	gate.interact()
	check(label, _fired(gate) == want)


func _fired(gate) -> String:
	var mode = gate.get_node_or_null("HalHud/HudRoot/ModePanel")
	if gate.merchant_open():
		return "merchant"
	if gate.colo_panel_open():
		return "colo"
	if mode != null and mode.visible:
		return "gate"
	if str(gate._last_notice_kind) != "":
		return str(gate._last_notice_kind)
	return ""


func _reset_ui(gate) -> void:
	gate.close_picker()
	gate.close_merchant()
	gate.close_character()
	gate._last_notice_kind = ""
	gate.last_notice = ""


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


func _stub_lobby() -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{
		"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID,
		"name": "Host", "class": "warrior", "wire_controller": "local", "caps": ["colo"],
		"stat": {"lv": 9, "eq": []}
	}])
	add_child(lob)
	return lob


func _free_gate(gate, lob: LanLobby) -> void:
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()

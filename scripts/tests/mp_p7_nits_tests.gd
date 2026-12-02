extends Node
## #624-nits: gast-wipe via SESSION_END (MSG_WIPE + MpRunLedger.discard),
## Q2 clear_combat_ephemera op het echte hub/START_GAME-pad.
## Runner-only.  godot --path . -- --mpp7nitstest
## Bestaande suites (o.a. --mpp7gatetest, --mpp7preptest) worden hier niet gewijzigd.

const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const MpHubResetC := preload("res://scripts/mp/mp_hub_reset.gd")
const OnlineRunSceneC := preload("res://scripts/online/online_run_scene.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"

var failures := 0
var passes := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passes += 1
		print("  OK  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_p7_nits_tests ===")
	_session_end_soft()
	_guest_wipe_via_session_end()
	_guest_run_done_via_session_end()
	_host_wipe_broadcasts_wipe_reason()
	_q2_production_path()
	_solo_untouched()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _session_end_soft() -> void:
	check("SESSION_END_WIPE is zacht", Protocol.session_end_is_soft(Protocol.SESSION_END_WIPE))
	check("run_done blijft zacht", Protocol.session_end_is_soft(Protocol.SESSION_END_RUN_DONE))
	check("return_to_lobby blijft zacht", Protocol.session_end_is_soft(Protocol.SESSION_END_RETURN_TO_LOBBY))
	check("host_left blijft hard", not Protocol.session_end_is_soft("host_left"))


func _guest_wipe_via_session_end() -> void:
	var ctx := _open_guest_run(40, 15)
	var run: Node = ctx["run"]
	var sess: MpSession = ctx["sess"]
	OnlineHal.resume_notice = ""
	# Via SESSION_END, niet via _on_coop_run_result (dat omzeilt de gast-tak).
	run._on_session_ended(Protocol.SESSION_END_WIPE)
	check("gast-wipe via SESSION_END: melding is MSG_WIPE", OnlineHal.resume_notice == OnlineRunSceneC.MSG_WIPE)
	check("gast-wipe via SESSION_END: melding is niet MSG_RUN_DONE", OnlineHal.resume_notice != OnlineRunSceneC.MSG_RUN_DONE)
	check("gast-wipe via SESSION_END: open ledger vervalt (discard)", sess.ledger.is_empty())
	check("gast-wipe via SESSION_END: hub-terugpad is archive_gate", run._hub_return_path() == GATE)
	_cleanup(ctx)


func _guest_run_done_via_session_end() -> void:
	var ctx := _open_guest_run(20, 8)
	var run: Node = ctx["run"]
	var sess: MpSession = ctx["sess"]
	OnlineHal.resume_notice = ""
	run._on_session_ended(Protocol.SESSION_END_RUN_DONE)
	check("gast run_done via SESSION_END: melding is MSG_RUN_DONE", OnlineHal.resume_notice == OnlineRunSceneC.MSG_RUN_DONE)
	check("gast run_done via SESSION_END: open vloer vervalt ook (zelfde discard-regel)", sess.ledger.is_empty())
	_cleanup(ctx)


func _host_wipe_broadcasts_wipe_reason() -> void:
	var ctx := _open_guest_run(12, 3)
	var run: Node = ctx["run"]
	var sess: MpSession = ctx["sess"]
	var lob: LanLobby = ctx["lobby"]
	lob.is_host = true
	OnlineHal.resume_notice = ""
	run._on_coop_run_result("wipe")
	check("host-wipe: _end_run(END_WIPE) toont MSG_WIPE", OnlineHal.resume_notice == OnlineRunSceneC.MSG_WIPE)
	check("host-wipe: open ledger vervalt", sess.ledger.is_empty())
	# Gast ontvangt dezelfde zachte reden als de host uitzendt.
	var ctx2 := _open_guest_run(9, 4)
	var guest: Node = ctx2["run"]
	var gsess: MpSession = ctx2["sess"]
	OnlineHal.resume_notice = ""
	guest._on_session_ended(Protocol.SESSION_END_WIPE)
	check("gast volgt host-wipe-reden: MSG_WIPE", OnlineHal.resume_notice == OnlineRunSceneC.MSG_WIPE)
	check("gast volgt host-wipe-reden: open ledger vervalt", gsess.ledger.is_empty())
	_cleanup(ctx2)
	_cleanup(ctx)


func _q2_production_path() -> void:
	var sess: MpSession = MpSessionC.new()
	var hero := MpPartyBuilderC.build_hero(0, "warrior", "W", {"lv": 3, "eq": MpClassDataC.starter_gear("warrior")})
	hero["hp"] = 1
	hero["mp"] = 0
	hero["ko"] = true
	hero["iframes"] = 60
	hero["status"] = "down"
	hero["revives"] = 2
	sess.set_seat_hero(0, hero, true)
	GameState.mp = sess
	var dummy := {"_mp_state": {0: {"meter_ticks": 4}}}
	# Zelfde aanroep als ArchiveGate._ready/_launch_run/_resume_lobby en OnlineRunScene._boot.
	MpHubResetC.apply_game_state(dummy)
	var h: Dictionary = sess.seat_hero(0)
	check("Q2 productiepad: HP vol", int(h.get("hp", 0)) == int(h.get("max_hp", -1)) and int(h.get("max_hp", 0)) > 1)
	check("Q2 productiepad: MP vol", int(h.get("mp", -1)) == int(h.get("max_mp", -2)))
	check("Q2 productiepad: geen KO / iframes / status", not h.has("ko") and not h.has("iframes") and not h.has("status"))
	check("Q2 productiepad: revive-teller 0", int(h.get("revives", -1)) == 0)
	var st: Variant = dummy.get("_mp_state", {"x": 1})
	check("Q2 productiepad: clear_combat_ephemera leegt _mp_state", st is Dictionary and (st as Dictionary).is_empty())
	GameState.exit_mp()


func _solo_untouched() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var dummy := {"_mp_state": {0: {"meter_ticks": 4}}}
	MpHubResetC.apply_game_state(dummy)
	var st: Variant = dummy.get("_mp_state", {})
	check("solo: apply_game_state is een no-op (arena ongemoeid)", st is Dictionary and int((st as Dictionary).get(0, {}).get("meter_ticks", 0)) == 4)
	check("solo: niet in_mp", not GameState.in_mp())


func _open_guest_run(exp_n: int, gold_n: int) -> Dictionary:
	var sess: MpSession = MpSessionC.new()
	var hero := MpPartyBuilderC.build_hero(0, "priest", "P", {"lv": 2, "eq": MpClassDataC.starter_gear("priest")})
	sess.set_seat_hero(0, hero, true)
	MpRunLedgerC.entry(sess, 0)["exp"] = exp_n
	MpRunLedgerC.entry(sess, 0)["gold"] = gold_n
	GameState.mp = sess
	var run: Node = OnlineRunSceneC.new()
	run.name = "NitsRun"
	add_child(run)
	var lob := LanLobby.new()
	lob.name = "NitsLobby"
	add_child(lob)
	lob.phase = LanLobby.Phase.IN
	lob.is_host = false
	run.lobby = lob
	return {"run": run, "lobby": lob, "sess": sess}


func _cleanup(ctx: Dictionary) -> void:
	var run: Node = ctx.get("run")
	var lob: Node = ctx.get("lobby")
	if is_instance_valid(run):
		if run.get_parent() == self:
			remove_child(run)
		run.free()
	if is_instance_valid(lob):
		if lob.get_parent() == self:
			remove_child(lob)
		lob.free()
	if GameState.in_mp():
		GameState.exit_mp()
	OnlineHal.resume_notice = ""

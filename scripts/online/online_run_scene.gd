class_name OnlineRunScene
extends Node
## Online DLS-run na Start in de online hal (klus 8). Host en gast laden deze scène:
## lobby-peer (via GameState) + ActionCoopSession + OnlineDlsRoom met SomArena in co-op.
## Verdieping wisselen doet alleen de host; hij stuurt START_GAME {seed, mode, floor, spawn}
## en elke gast laadt dezelfde verdieping. "Terug naar lobby" brengt iedereen terug naar dezelfde
## kamer in de online hal (zachte SESSION_END); verbinding, stoelen en kamercode blijven.

const Session := preload("res://scripts/net/action_coop_session.gd")
const Run := preload("res://scripts/online/online_dls_run.gd")
const Floor := preload("res://scripts/online/online_dls_floor.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const MpHubResetC := preload("res://scripts/mp/mp_hub_reset.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpLevelC := preload("res://scripts/mp/mp_level.gd")
const OnlineRewardC := preload("res://scripts/net/online_reward.gd")
const LobbyScreen := preload("res://scripts/ui/coop_lobby_screen.gd")
const UiMenu := preload("res://scripts/ui/ui_menu.gd")
const UiStyleC := preload("res://scripts/ui/ui_style.gd")
const THEME := preload("res://assets/theme.tres")
## P5 Colosseum PR B (alleen als OnlineDlsRun.is_colo(); een DLS-run komt hier niet langs).
const Codec := preload("res://scripts/net/net_codec.gd")
const ColoDirector := preload("res://scripts/online/mp_colo_director.gd")
const ColoFloor := preload("res://scripts/online/online_colo_floor.gd")
const MpColoRulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const MpColoDataC := preload("res://scripts/mp/mp_colo_data.gd")
const MapMonsterScript := preload("res://scripts/dungeon/map_monster.gd")
const MSG_COLO_DONE := "Circuit cleared. Back at Archive Gate."
const MSG_COLO_BROKEN := "The Colosseum could not start."
## Host: COLO_STATE ook zonder wijziging zo vaak opnieuw (seconden), voor wie net klaar is met laden.
const COLO_HEARTBEAT_SEC := 1.0

const HALL_SCENE := "res://scenes/coop/online_hal.tscn"
## Run → hub: GameState.mp_resolve_destination("archive_gate") (host-routing; gast volgt
## dezelfde resolver, geen protocolwijziging). archive_gate.tscn bestaat: het pad is
## Archive Gate. Fallback naar de hal alleen als de scene ontbreekt (defensief).
const END_HOST_LEFT := "host_left"
const END_RUN_DONE := Protocol.SESSION_END_RUN_DONE
const END_RETURN := Protocol.SESSION_END_RETURN_TO_LOBBY
const END_WIPE := Protocol.SESSION_END_WIPE
const LEAVE_TEXT := "Back to lobby"
const MSG_HOST_LEFT := "The host stopped the run."
const MSG_LINK_LOST := "Connection to the host lost."
const MSG_RUN_DONE := "Run finished. Back in the lobby."
const MSG_NO_LOBBY := "No connection to the room."
## Host alleen over in de run (de laatste gast is weg): terug naar de kamer met deze melding.
const MSG_PARTNER_LEFT := "The other player has left."
const MSG_WIPE := "The party was defeated. Back at Archive Gate."
## Gast: zo lang wachten op het "terug naar lobby" van de host; daarna toch zelf (hard) weg.
const RETURN_WAIT_SEC := 5.0
const LEAVE_W := 92.0
const LEAVE_H := 20.0
## Zo lang wachten we op de SomArena van een nieuwe kamer (frames).
const SOM_WAIT_FRAMES := 180

var session: ActionCoopSession
var lobby: LanLobby
## SomArena van de huidige kamer (touch_controls leest current_scene.som voor lock-tikken).
var som: Node
var room: Node
var leaving := false
## Testhaak: vaste stick voor de lokale stoel (anders joystick/toetsenbord van de arena).
var forced_stick := Vector2.ZERO

var _hud: CanvasLayer
var _leave_btn: Button
var _loading := false
var _return_asked := false
## MP-split fase 6: volgnummer van de uitbetalingen in deze run (grant-sleutel host-eigen stoel).
var _mp_pay_seq := 0
## Vloeren waarvan het kisten-deel al betaald is (niet opnieuw bij heen-en-weer lopen).
var _mp_cleared := {}
## Host-eigen stoel: bundels die MpProgress niet kon opslaan (save_failed). Static overleeft een scènewissel;
## naar user://mp/pending_rewards.json (atomisch) zodat een app-kill de wachtrij niet wist (S-4). Opnieuw
## geprobeerd bij scènestart, de volgende uitbetaling en het eind van de run (zelfde grant_key, idempotent).
## Nooit stil weggegooid; de host-eigen stoel stuurt geen ACK.
const MP_PENDING_VERSION := 1
static var mp_local_pending: Array = []
static var _mp_pending_loaded := false

## P5 Colosseum. Host: de director (enige bron van golf/pauze/paid). Gast: alleen colo_state (gelezen).
var colo: MpColoDirector
var colo_state: Dictionary = {}
## Host: aantal verstuurde COLO_STATE-pakketten en de gebouwde bundels per golf (tests/diagnose).
var colo_sent := 0
var colo_payouts: Array = []
## Spawn-sleutel (golf * 100 + index) -> MapMonster; tegels per index (host).
var _colo_mons: Dictionary = {}
var _colo_tiles: Dictionary = {}
var _colo_order: Array = []
var _colo_wave_humans := 1
var _colo_order_wave := 0
## Laatst geziene golf, om colo_tank_hits bij een golfwissel te wissen.
var _colo_arena_wave := 0
var _colo_last_body: Dictionary = {}
var _colo_beat := 0.0
var _colo_banner: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("online_run")
	add_to_group("touch_priority")
	mp_restore_pending()
	mp_retry_local(mp_local_pending)
	_build_hud()
	_boot.call_deferred()


func _exit_tree() -> void:
	if session != null and is_instance_valid(session):
		session.shutdown(true)
	session = null


func _process(_delta: float) -> void:
	if som != null and is_instance_valid(som) and "forced_joy" in som:
		som.forced_joy = forced_stick
	if leaving or _loading or lobby == null or not lobby.is_host:
		return
	if Run.is_colo():
		_colo_tick(_delta)
		return
	if Run.exit_reached or Run.returned_to_hall:
		_mp_pay_floor(Run.exit_reached)
		Run.exit_reached = false
		Run.returned_to_hall = false
		_end_run(END_RUN_DONE, MSG_RUN_DONE)


## Spel draait: sessie open en een arena in co-op.
func is_live() -> bool:
	return not leaving and session != null and is_instance_valid(session) and som != null and is_instance_valid(som)


func set_stick(stick: Vector2) -> void:
	forced_stick = stick


## GameState: wij sturen zelf terug naar de hal bij sessie-einde of verbindingsverlies.
func handles_coop_end() -> bool:
	return true


func claims_touch(viewport_pos: Vector2) -> bool:
	return _leave_btn != null and _leave_btn.is_visible_in_tree() and _leave_btn.get_global_rect().has_point(viewport_pos)


func leave_button() -> Button:
	return _leave_btn


## "Terug naar lobby": iedereen terug naar dezelfde kamer. De host stopt de run zacht voor iedereen;
## een gast vraagt het de host (en vertrekt na RETURN_WAIT_SEC toch zelf als er geen antwoord komt).
func leave() -> void:
	if leaving or _return_asked:
		return
	if lobby != null and lobby.is_host:
		_end_run(END_RETURN, "")
		return
	# P5 Colosseum: een gast die weggaat, gaat ALLEEN zelf (LEAVE; de host geeft de stoel aan AI).
	if Run.is_colo():
		_back_to_hall("", true)
		return
	if lobby != null and lobby.request_return_to_lobby():
		_return_asked = true
		if _leave_btn != null:
			_leave_btn.disabled = true
		get_tree().create_timer(RETURN_WAIT_SEC).timeout.connect(_on_return_wait_timeout)
		return
	_back_to_hall("", true)


## Host: de kamer vraagt een andere verdieping (zie OnlineDlsRoom._use_exit).
func room_exit(spawn: String, target_map: String) -> void:
	if lobby == null or not lobby.is_host or leaving or _loading:
		return
	# P5 Colosseum: de zaal heeft geen verdiepingen of uitgang-beloning; weg = de knop (leave).
	if Run.is_colo():
		return
	if spawn == "uitgang" or spawn == "hal":
		_mp_pay_floor(spawn == "uitgang")
		_end_run(END_RUN_DONE, MSG_RUN_DONE)
		return
	if target_map != Floor.ONLINE_SCENE:
		return
	var next := Run.floor_no
	if spawn == "omhoog":
		next = mini(Run.floor_no + 1, Run.floors_total())
	elif spawn == "omlaag":
		next = maxi(Run.floor_no - 1, 1)
	if next == Run.floor_no:
		return
	var body := {"seed": Run.run_seed, "mode": Run.mode, "floor": next, "spawn": spawn}
	# MP-split fase 6 (D9): vloer geclearde → bundel + ACK per stoel; levels mee naar de gasten (D8).
	if spawn == "omhoog":
		_mp_pay_floor(true)
	_mp_add_levels(body)
	lobby.host_start_game(body)
	_goto_floor(next, spawn)


# --- intern -----------------------------------------------------------------

func _boot() -> void:
	lobby = GameState.coop_lobby()
	if lobby == null or lobby.enet_peer() == null or lobby.phase != LanLobby.Phase.IN or not Run.active:
		_back_to_hall(MSG_NO_LOBBY, false)
		return
	lobby.session_ended.connect(_on_session_ended)
	lobby.link_lost.connect(_on_link_lost)
	lobby.roster_changed.connect(_on_roster_changed)
	lobby.member_left.connect(_on_member_left)
	lobby.start_game_received.connect(_on_start_game)
	lobby.return_requested.connect(_on_return_requested)
	# MP-split fase 5: elke peer bouwt dezelfde stoel-helden uit de roster (stat-sleutel, PLAN §4).
	if GameState.in_mp():
		MpPartyBuilderC.fill_session(GameState.mp, lobby.slots, lobby.local_slot)
	session = Session.start_session(get_tree(), lobby.enet_peer(), _roster(), lobby.local_slot, false, lobby)
	session.arena_drive = true
	session.own_peer = false
	GameState.coop_bind_session(session)
	session.link_lost.connect(_on_link_lost)
	if not session.run_result.is_connected(_on_coop_run_result):
		session.run_result.connect(_on_coop_run_result)
	await _load_room(Run.floor_no, "")
	# START_GAME-pad: §5.2 ook op de verse arena (hub had nog geen SomArena).
	if GameState.in_mp():
		MpHubResetC.apply_game_state(som)
	if Run.is_colo():
		_colo_boot()


func _roster() -> Array:
	var out: Array = []
	for row in lobby.slots:
		out.append((row as Dictionary).duplicate())
	return out


func _load_room(floor_no: int, spawn: String) -> void:
	_loading = true
	if session != null:
		session.attach_arena(null)
	som = null
	if room != null and is_instance_valid(room):
		remove_child(room)
		room.queue_free()
	room = null
	Run.floor_no = clampi(floor_no, 1, Run.floors_total())
	Run.exit_reached = false
	Run.returned_to_hall = false
	GameState.pending_spawn = spawn
	var packed := load(Run.SCENE) as PackedScene
	if packed == null:
		_loading = false
		return
	room = packed.instantiate()
	add_child(room)
	for _i in SOM_WAIT_FRAMES:
		if leaving or room == null or not is_instance_valid(room):
			_loading = false
			return
		if "som" in room and room.som != null:
			break
		await get_tree().process_frame
	_loading = false
	if leaving or room == null or not is_instance_valid(room) or room.som == null or session == null:
		return
	som = room.som
	som.setup_coop(session, _roster(), lobby.local_slot)
	session.attach_arena(som)


func _goto_floor(floor_no: int, spawn: String) -> void:
	await _load_room(floor_no, spawn)


func _on_start_game() -> void:
	if lobby == null or lobby.is_host or leaving:
		return
	var body := lobby.start_body
	_mp_apply_levels(body)
	var floor_no := int(body.get("floor", Run.floor_no))
	if int(body.get("seed", Run.run_seed)) != Run.run_seed or floor_no == Run.floor_no:
		return
	_goto_floor(floor_no, str(body.get("spawn", "")))


func _on_roster_changed() -> void:
	if session != null and lobby != null:
		session.sync_roster(lobby.slots)
	_colo_recount()


func _on_member_left(peer_id: int) -> void:
	if session != null:
		session.simulate_peer_drop(peer_id)
	# P5 Colosseum: alleen die gast is weg (stoel naar AI); de run loopt door, ook als de host alleen is.
	if Run.is_colo():
		_colo_recount()
		return
	# Host alleen over (de laatste gast is weg): niet alleen in de run blijven, terug naar de kamer.
	# player_count() en niet remote_link_count(): na een LEAVE staat de relay-link nog even in de lijst.
	if leaving or lobby == null or not lobby.is_host or lobby.player_count() > 1:
		return
	_end_run(END_RETURN, MSG_PARTNER_LEFT)


## Host: een gast drukte "Terug naar lobby" in de run.
func _on_return_requested(_peer_id: int) -> void:
	if leaving or lobby == null or not lobby.is_host:
		return
	_end_run(END_RETURN, "")


## Gast: de host antwoordde niet op het verzoek; dan toch zelf (hard) terug naar de hal.
func _on_return_wait_timeout() -> void:
	if leaving or not is_inside_tree():
		return
	_back_to_hall("", true)


func _on_session_ended(reason: String) -> void:
	if Protocol.session_end_is_soft(reason):
		var msg := ""
		if reason == END_WIPE:
			msg = MSG_WIPE
		elif reason == END_RUN_DONE:
			msg = MSG_RUN_DONE
		_return_to_room(msg)
		return
	var msg := MSG_HOST_LEFT
	if reason == END_RUN_DONE:
		msg = MSG_RUN_DONE
	elif reason != END_HOST_LEFT:
		msg = GameState.coop_session_end_message(reason)
	_back_to_hall(msg, false)


func _on_link_lost() -> void:
	_back_to_hall(MSG_LINK_LOST, false)


## Host: iedereen terug (SESSION_END), dan zelf terug. Zachte reden = zelfde kamer, anders hard.
## Alleen de run-scène van de host interpreteert de SESSION_END van een gast (terug-naar-lobby-verzoek).
## Party-wipe (Dennis Q4): terug naar de hub; _end_run gooit het open (niet-ACKte) ledger weg.
func _on_coop_run_result(kind: String) -> void:
	if kind == "wipe":
		_end_run(END_WIPE, MSG_WIPE)


func _end_run(reason: String, message: String) -> void:
	# Tegen een dubbele zachte SESSION_END: de run is al aan het eindigen.
	if leaving:
		return
	# Fase 6 (§6): wat nog in het ledger staat is niet geclearde voortgang; dat vervalt.
	if GameState.in_mp():
		MpRunLedgerC.discard(GameState.mp)
	mp_retry_local(mp_local_pending)
	if lobby != null and lobby.is_host and lobby.phase == LanLobby.Phase.IN:
		lobby.broadcast_session_end(reason)
	if Protocol.session_end_is_soft(reason):
		_return_to_room(message)
	else:
		_back_to_hall(message, false)


## Host-authoritatieve hub-bestemming via mp_resolve_destination. Bij weigering: mp_hub_scene().
func _hub_return_path() -> String:
	var d: Dictionary = GameState.mp_resolve_destination("archive_gate")
	var p := str(d.get("path", "")) if bool(d.get("ok", false)) else ""
	# ok=false / leeg pad: alleen defensief. "archive_gate" is altijd ok (hub of fallback).
	return p if p != "" else GameState.mp_hub_scene()


## Zacht: alleen de run stopt. De lobby (verbinding, stoelen, kamercode) blijft bij GameState;
## de online hal pakt haar weer op (OnlineHal._resume_lobby). Zonder open kamer: hard (_back_to_hall).
func _return_to_room(message: String) -> void:
	if leaving:
		return
	# Gast-pad (SESSION_END) kwam hier zonder discard; zelfde regel als de host in _end_run:
	# ACKte vloeren blijven (al uitbetaald), de open (niet-ACKte) vloer vervalt.
	if GameState.in_mp():
		MpRunLedgerC.discard(GameState.mp)
	var lob := lobby
	if lob == null or not is_instance_valid(lob) or lob.phase != LanLobby.Phase.IN:
		_back_to_hall(message, false)
		return
	_stop_run()
	_unhook(lob)
	lob.reset_round()
	GameState.coop_role = ""
	Run.stop()
	OnlineHal.resume_notice = message
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred(_hub_return_path())


## Run-deel van het vertrek: knop weg, gevechtssessie dicht. De lobby blijft (nog) staan.
func _stop_run() -> void:
	leaving = true
	if _hud != null:
		_hud.visible = false
	if session != null and is_instance_valid(session):
		session.shutdown(true)
	session = null
	GameState.coop_shutdown_session()
	som = null
	lobby = null


func _unhook(lob: LanLobby) -> void:
	for pair in [[lob.session_ended, _on_session_ended], [lob.link_lost, _on_link_lost],
			[lob.roster_changed, _on_roster_changed], [lob.member_left, _on_member_left],
			[lob.start_game_received, _on_start_game], [lob.return_requested, _on_return_requested],
			[lob.colo_state_received, _on_colo_state]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])


## Alles netjes dicht en naar de hub (`_hub_return_path`, Archive Gate; fallback de hal).
func _back_to_hall(message: String, send_leave: bool) -> void:
	if leaving:
		return
	var lob := lobby
	_stop_run()
	if lob != null and is_instance_valid(lob):
		_unhook(lob)
		if send_leave and not lob.is_host:
			lob.leave_session()
		else:
			lob.close()
		lob.queue_free()
	GameState.coop_role = ""
	GameState.coop_clear_lobby_refs()
	Run.stop()
	LobbyScreen.hall_message = message
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred(_hub_return_path())


# --- MP-split fase 6: beloningen (PLAN §5/§6, D8/D9) ---------------------------

## Host: ledger van elke menselijke stoel als bundel uit. Eigen stoel direct naar MpProgress,
## gasten via REWARD_BUNDLE (+ "mp"); de gast schrijft en ACKt. AI-stoelen krijgen niets.
## cleared = de vloer is gehaald: dan komt het kisten-deel van het goud erbij (één keer per vloer).
func _mp_pay_floor(cleared: bool) -> void:
	if lobby == null or not lobby.is_host or not GameState.in_mp() or GameState.mp == null or not GameState.mp.has_seats():
		return
	var mp_s: MpSession = GameState.mp
	if cleared and not _mp_cleared.has(Run.floor_no):
		_mp_cleared[Run.floor_no] = true
		MpRunLedgerC.credit_floor_clear(mp_s, Run.mode, Run.floor_no)
	var session_id := absi(Run.run_seed) % 2147483647
	for row_v in lobby.slots:
		var row: Dictionary = row_v
		var seat := int(row.get("slot", -1))
		var uid := str(row.get("uid", "")).to_lower()
		if not mp_s.seats.has(seat):
			continue
		var bundle := MpRunLedgerC.take_mp(mp_s, seat, Run.mode, Run.floor_no if cleared else maxi(0, Run.floor_no - 1))
		if uid == "" or str(row.get("wire_controller", row.get("controller", ""))) == Protocol.CTRL_AI:
			continue
		_mp_pay_seq += 1
		if seat == lobby.local_slot:
			var key := OnlineRewardC.grant_key(str(session_id), _mp_pay_seq, uid)
			mp_apply_local(mp_local_pending, uid, MpRewardRulesC.read_mp(bundle), key)
		else:
			lobby.send_mp_reward(int(row.get("peer_id", 0)), session_id, _mp_pay_seq, bundle)


## S-4: wachtrij uit user:// laden (één keer per proces, of force na een nagebootste app-kill).
## Corrupt bestand: warning, wachtrij leeg, geen crash.
static func mp_restore_pending(force := false) -> void:
	if _mp_pending_loaded and not force:
		return
	mp_load_pending(mp_local_pending)
	_mp_pending_loaded = true


static func mp_load_pending(pending: Array) -> void:
	pending.clear()
	var path := MpStoreC.PENDING_PATH
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or int((data as Dictionary).get("version", 0)) != MP_PENDING_VERSION:
		push_warning("MP-beloning wachtrij onleesbaar (%s); genegeerd." % path)
		return
	var rows_v: Variant = (data as Dictionary).get("pending", null)
	if not (rows_v is Array):
		push_warning("MP-beloning wachtrij onleesbaar (%s); genegeerd." % path)
		return
	for row_v in rows_v:
		if not (row_v is Dictionary):
			continue
		var row: Dictionary = row_v
		var uid := str(row.get("uid", ""))
		var key := str(row.get("key", ""))
		var mp_v: Variant = row.get("mp", null)
		if uid == "" or key == "" or not (mp_v is Dictionary):
			continue
		pending.append({"uid": uid, "mp": (mp_v as Dictionary), "key": key})


## Atomisch (tmp + rename via MpStore). Lege wachtrij verwijdert het bestand.
static func mp_save_pending(pending: Array) -> bool:
	MpStoreC._ensure_mp_dir()
	var path := MpStoreC.PENDING_PATH
	if pending.is_empty():
		MpStoreC._verwijder(path)
		MpStoreC._verwijder(path + ".tmp")
		return true
	var rows: Array = []
	for row_v in pending:
		if not (row_v is Dictionary):
			continue
		var row: Dictionary = row_v
		rows.append({"uid": str(row.get("uid", "")), "mp": row.get("mp", {}), "key": str(row.get("key", ""))})
	var tekst := JSON.stringify({"version": MP_PENDING_VERSION, "pending": rows}, "  ")
	return MpStoreC._schrijf_tekst(path, tekst)


static func _mp_persist_if_static(pending: Array) -> void:
	if is_same(pending, mp_local_pending):
		mp_save_pending(pending)


## Host-eigen stoel (review #611): status van MpProgress.apply niet negeren. Eerst oude wachtende
## bundels opnieuw (volgorde behouden), dan deze. save_failed → push_warning en blijft wachten;
## rejected → push_warning en vervalt (kan nooit slagen). Geeft de status van déze bundel.
## apply_fn: alleen tests (zelfde handtekening als MpProgress.apply).
## Wijzigingen in de statische wachtrij worden atomisch naar disk geschreven (S-4).
static func mp_apply_local(pending: Array, uid: String, mp: Dictionary, key: String, apply_fn := Callable()) -> String:
	mp_retry_local(pending, apply_fn)
	var row := {"uid": uid, "mp": mp, "key": key}
	var st := _mp_try_local(row, apply_fn)
	if st == MpProgressC.STATUS_SAVE_FAILED:
		pending.append(row)
	_mp_persist_if_static(pending)
	return st


## Wachtende bundels opnieuw proberen; stopt bij de eerste die weer faalt (volgorde blijft).
static func mp_retry_local(pending: Array, apply_fn := Callable()) -> int:
	var keep: Array = []
	for row in pending:
		if not keep.is_empty():
			keep.append(row)
			continue
		if _mp_try_local(row, apply_fn) == MpProgressC.STATUS_SAVE_FAILED:
			keep.append(row)
	pending.assign(keep)
	_mp_persist_if_static(pending)
	return keep.size()


static func _mp_try_local(row: Dictionary, apply_fn: Callable) -> String:
	var res: Variant = apply_fn.call(str(row["uid"]), row["mp"], str(row["key"])) if apply_fn.is_valid() \
			else MpProgressC.apply(str(row["uid"]), row["mp"], str(row["key"]))
	var st := str((res as Dictionary).get("status", MpProgressC.STATUS_REJECTED)) if res is Dictionary \
			else MpProgressC.STATUS_REJECTED
	if st == MpProgressC.STATUS_SAVE_FAILED:
		push_warning("MP-beloning eigen stoel niet opgeslagen (save_failed, %s); blijft wachten voor een nieuwe poging." % str(row["key"]))
	elif st == MpProgressC.STATUS_REJECTED:
		push_warning("MP-beloning eigen stoel geweigerd (%s); vervalt." % str(row["key"]))
	return st


## Host: levels van alle stoelen in de START_GAME-body (optioneel veld; oude gasten negeren het).
func _mp_add_levels(body: Dictionary) -> void:
	if not GameState.in_mp() or GameState.mp == null or not GameState.mp.has_seats():
		return
	var lv := {}
	for seat in GameState.mp.seats.keys():
		var h: Dictionary = GameState.mp.seat_hero(int(seat))
		lv[str(seat)] = [int(h.get("level", 1)), int(h.get("exp", 0))]
	body["mp_lv"] = lv


## Gast: levels uit START_GAME op de stoel-helden (zelfde stats als de host).
func _mp_apply_levels(body: Dictionary) -> void:
	var lv_v: Variant = body.get("mp_lv", null)
	if not (lv_v is Dictionary) or not GameState.in_mp() or GameState.mp == null:
		return
	for k in (lv_v as Dictionary).keys():
		var seat := int(str(k)) if str(k).is_valid_int() else -1
		var pair_v: Variant = (lv_v as Dictionary)[k]
		if not GameState.mp.seats.has(seat) or not (pair_v is Array) or (pair_v as Array).size() != 2:
			continue
		var pair: Array = pair_v
		MpLevelC.set_level(GameState.mp.seat_hero(seat), clampi(int(pair[0]), 1, MpRewardRulesC.LEVEL_CAP),
				clampi(int(pair[1]), 0, MpRewardRulesC.GameDataC.exp_for_level(MpRewardRulesC.LEVEL_CAP)))


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "RunHud"
	_hud.layer = 40
	add_child(_hud)
	var root := Control.new()
	root.name = "RunHudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = THEME
	_hud.add_child(root)
	_leave_btn = UiMenu.button(LEAVE_TEXT)
	_leave_btn.name = "LeaveButton"
	_leave_btn.focus_mode = Control.FOCUS_NONE
	_leave_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leave_btn.add_theme_font_size_override("font_size", 10)
	var normal: StyleBoxFlat = UiStyleC.panel("button")
	_leave_btn.add_theme_stylebox_override("normal", normal)
	_leave_btn.add_theme_stylebox_override("hover", normal)
	_leave_btn.add_theme_stylebox_override("pressed", UiStyleC.panel("button", UiStyleC.BORDER))
	# Onder in het midden: links zit het HP-paneel en de joystick, rechts A/B, boven RUN/SWAP/RING/MENU.
	_leave_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_leave_btn.custom_minimum_size = Vector2(LEAVE_W, LEAVE_H)
	_leave_btn.offset_left = -LEAVE_W * 0.5
	_leave_btn.offset_right = LEAVE_W * 0.5
	_leave_btn.offset_top = -LEAVE_H - 2.0
	_leave_btn.offset_bottom = -2.0
	_leave_btn.pressed.connect(leave)
	root.add_child(_leave_btn)
	# P5 Colosseum: banner boven in het midden (golf / over / pauze). Alleen zichtbaar in een circuit.
	_colo_banner = Label.new()
	_colo_banner.name = "ColoBanner"
	_colo_banner.visible = false
	_colo_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colo_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_colo_banner.add_theme_font_size_override("font_size", 10)
	_colo_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_colo_banner.offset_left = -110.0
	_colo_banner.offset_right = 110.0
	_colo_banner.offset_top = 2.0
	_colo_banner.offset_bottom = 16.0
	root.add_child(_colo_banner)


func colo_banner() -> Label:
	return _colo_banner


# --- P5 Colosseum PR B ---------------------------------------------------------------

func _colo_data() -> Dictionary:
	if room != null and is_instance_valid(room) and "colo_data" in room and not (room.colo_data as Dictionary).is_empty():
		return room.colo_data
	return MpColoDataC.load_default().get("data", {})


func _colo_built() -> Dictionary:
	if room != null and is_instance_valid(room) and "floor_data" in room:
		return room.floor_data
	return {}


func _colo_boot() -> void:
	if lobby == null or leaving:
		return
	if lobby.is_host:
		colo = ColoDirector.create(_colo_data(), Run.mode, Run.run_seed, ColoDirector.count_humans(lobby.slots))
		if not colo.valid():
			_end_run(END_RETURN, MSG_COLO_BROKEN)
			return
		colo.start()
		_colo_bind_seal_events()
		_colo_arena_wave = colo.wave
		_colo_reset_arena_wave()
		_colo_tick(0.0)
		return
	if not lobby.colo_state_received.is_connected(_on_colo_state):
		lobby.colo_state_received.connect(_on_colo_state)
	if not lobby.colo_state.is_empty():
		_on_colo_state(lobby.colo_state)


## Host, elk frame: doden/downs bijwerken, batches spawnen, golf afrekenen, pauze, klaar.
## Host: mensental live houden (gast weg -> stoel AI). Spawn-schaling volgt vanaf de volgende golf.
func _colo_recount() -> void:
	if colo != null and lobby != null and is_instance_valid(lobby):
		colo.set_humans(ColoDirector.count_humans(lobby.slots))


func _colo_reset_arena_wave() -> void:
	if som != null and is_instance_valid(som) and som.has_method("colo_reset_wave"):
		som.colo_reset_wave()


func _colo_tick(delta: float) -> void:
	if colo == null or som == null or not is_instance_valid(som) or room == null:
		return
	if colo.wave != _colo_arena_wave:
		_colo_arena_wave = colo.wave
		_colo_reset_arena_wave()
	for idx in colo.alive.duplicate():
		var m: Variant = _colo_mons.get(_colo_key(colo.wave, idx), null)
		if m == null or not is_instance_valid(m) or not som.enemies.has(m):
			colo.note_killed(idx)
			_colo_mons.erase(_colo_key(colo.wave, idx))
	if colo.phase == ColoDirector.PHASE_WAVE:
		for row in som.coop_down_rows():
			if int(row.get("slot", 99)) < Protocol.MAX_PLAYERS and bool(row.get("down", false)):
				colo.note_down()
		var n := colo.plan_batch()
		if n > 0:
			_colo_host_spawn(colo.take_batch(n))
		if colo.wave_cleared():
			var res := colo.finish_wave()
			_colo_pay(res)
			if colo.phase == ColoDirector.PHASE_PAUSE:
				_colo_pause_now()
	elif colo.phase == ColoDirector.PHASE_PAUSE:
		colo.tick_pause(delta)
	_colo_publish(delta)
	if colo.phase == ColoDirector.PHASE_DONE:
		_end_run(END_RUN_DONE, MSG_COLO_DONE)


func _colo_host_spawn(batch: Array) -> void:
	var heroes: Array = []
	for row in som.coop_down_rows():
		if row.has("x") and row.has("y"):
			heroes.append(Vector2i(int((float(row["x"]) - 8.0) / 16.0), int((float(row["y"]) - 8.0) / 16.0)))
	var from := int((batch[0] as Dictionary)["idx"]) if not batch.is_empty() else 0
	var tiles := ColoFloor.pick_tiles(_colo_built(), batch.size(),
			MpColoRulesC.wave_seed(Run.run_seed, Run.mode, colo.wave) + from, heroes, colo.min_tiles_from_hero())
	for i in batch.size():
		var b: Dictionary = batch[i]
		var tile: Vector2i = tiles[i] if i < tiles.size() else ColoFloor.SPAWN + Vector2i(0, -3)
		_colo_tiles[int(b["idx"])] = tile
		_colo_spawn_one(colo.wave, int(b["idx"]), b["entry"], tile, colo.eff(), colo.spawn_humans)


func _colo_key(wave: int, idx: int) -> int:
	return wave * 100 + idx


## Zelfde spawn op host en gast: zelfde id, seed, tegel, HP-schaling. boss blijft false (placeholder).
func _colo_spawn_one(wave: int, idx: int, entry: Dictionary, tile: Vector2i, eff: int, humans: int) -> Node:
	if room == null or not is_instance_valid(room) or som == null:
		return null
	var objects := room.get_node_or_null("Objects")
	if objects == null:
		return null
	var m: MapMonster = MapMonsterScript.new()
	m.setup(room, ColoFloor.monster_dict(wave, idx, entry, eff, tile), MpColoRulesC.wave_seed(Run.run_seed, Run.mode, wave) + idx * 7919)
	objects.add_child(m)
	if "monsters" in room:
		room.monsters.append(m)
	som.register(m)
	if som.enemies.has(m):
		var e: Dictionary = som.enemies[m]
		var data := _colo_data()
		var hp := ColoDirector.hp_for_entry(data, entry, int(e.get("max_hp", 1)), humans)
		# Archetype van de spawnrij (spawn_order gebruikt "archetype"; stub-rij gebruikt "a").
		e["colo_arch"] = str(entry.get("archetype", entry.get("a", "")))
		# Baas: data-HP per circuit x h_factor. hp_mult telt hier niet (blijft 1.0). Troep/elites: oud pad.
		if entry.get("boss", false) == true:
			e["colo_boss"] = true
			var aid := str(entry.get("archetype", ""))
			var data_hp := MpColoDataC.boss_hp(data, aid, Run.mode)
			if data_hp >= 1:
				var t: Variant = data.get("h_factor", [])
				hp = MpColoRulesC.hp_scaled(data_hp, humans, t if t is Array else [])
			var tint: Variant = MpColoDataC.boss_tint(data, aid)
			if tint is Color:
				e["colo_tint"] = tint
				if m.sprite != null:
					m.sprite.modulate = tint
		e["max_hp"] = hp
		e["hp"] = hp
		# Threat-tafel pas ná colo_arch/colo_boss: register() kent die vlaggen nog niet.
		if som.has_method("colo_bind_threat"):
			som.colo_bind_threat(m)
	_colo_mons[_colo_key(wave, idx)] = m
	return m


## Host: arena-events naar de director. Gast telt niets; zegels gaan via state_body.
func _colo_bind_seal_events() -> void:
	if colo == null or som == null or not is_instance_valid(som):
		return
	if lobby == null or not lobby.is_host:
		return
	if som.has_signal("colo_windup_interrupted") and not som.colo_windup_interrupted.is_connected(_on_colo_windup_interrupted):
		som.colo_windup_interrupted.connect(_on_colo_windup_interrupted)
	if som.has_signal("colo_boss_hit") and not som.colo_boss_hit.is_connected(_on_colo_boss_hit):
		som.colo_boss_hit.connect(_on_colo_boss_hit)


func _on_colo_windup_interrupted(_m: Node) -> void:
	if colo != null:
		colo.note_interrupt()


func _on_colo_boss_hit(slot: int, top_slot: int) -> void:
	if colo != null:
		colo.note_tank_hit(slot == top_slot)


## Host: pauze op EEN representatie (de CoopRevive-rijen van de arena, die zijn in co-op leidend voor down);
## daarna alleen de HP spiegelen naar held en AI-stoel. Niet nog eens op de helden toepassen.
func _colo_pause_now() -> void:
	var rows: Array = som.coop_down_rows()
	MpColoRulesC.pause_apply(rows, colo.pause_heal_pct(), colo.pause_ko_pct())
	for row in rows:
		var hid := str(row.get("hero_id", ""))
		var h: Dictionary = som.member(hid)
		if h.is_empty():
			continue
		h["hp"] = int(row.get("hp", h.get("hp", 0)))
		var slot := int(row.get("slot", -1))
		var sc = som.get("seat_controller")
		if sc != null and slot >= 0 and slot < Protocol.MAX_PLAYERS and sc.tracks(slot):
			sc.sync_vitals(slot, int(h["hp"]), int(sc.mp_of(slot)), maxi(1, int(h.get("max_hp", 1))), int(h.get("max_mp", 0)))


## Host: bundel per menselijke stoel voor de gehaalde golf (eigen stoel direct, gasten via REWARD_BUNDLE + ACK).
func _colo_pay(res: Dictionary) -> void:
	if not GameState.in_mp() or GameState.mp == null or not GameState.mp.has_seats():
		return
	# Mensen die er aan het EINDE van de golf nog zijn (zelfde bron als de gast: count_humans op de rijen).
	_colo_recount()
	var rows := ColoDirector.pay_wave(GameState.mp, lobby.slots, Run.mode, int(res["wave"]), colo.humans,
			int(res["seal_bits"]), bool(res["no_ko_circuit"]))
	var session_id := absi(Run.run_seed) % 2147483647
	for r_v in rows:
		var r: Dictionary = r_v
		_mp_pay_seq += 1
		if int(r["seat"]) == lobby.local_slot:
			var key := OnlineRewardC.grant_key(str(session_id), _mp_pay_seq, str(r["uid"]))
			mp_apply_local(mp_local_pending, str(r["uid"]), MpRewardRulesC.read_mp(r["mp"]), key)
		else:
			lobby.send_mp_reward(int(r["peer_id"]), session_id, _mp_pay_seq, r["mp"])
	colo_payouts.append({"wave": int(res["wave"]), "rows": rows, "humans": colo.humans, "bits": int(res["seal_bits"])})


## Host: COLO_STATE bij elke wijziging (en als hartslag) naar de peers met de capability; banner lokaal.
func _colo_publish(delta: float) -> void:
	var alive: Array = colo.alive.duplicate() if colo.phase == ColoDirector.PHASE_WAVE else []
	var tiles: Array = []
	for idx in alive:
		tiles.append(_colo_tiles.get(idx, ColoFloor.SPAWN))
	var body := colo.state_body(Codec.colo_spawn_body(alive, tiles) if colo.phase == ColoDirector.PHASE_WAVE else {})
	_colo_beat += delta
	if body == _colo_last_body and _colo_beat < COLO_HEARTBEAT_SEC:
		return
	_colo_beat = 0.0
	_colo_last_body = body
	colo_state = Codec.read_colo_state(body)
	_colo_show(colo_state)
	if lobby != null and is_instance_valid(lobby):
		colo_sent += lobby.send_colo_state(body)


func _colo_show(state: Dictionary) -> void:
	if _colo_banner == null:
		return
	var t := ColoDirector.banner_text(state)
	_colo_banner.text = t
	_colo_banner.visible = t != ""


## Gast: alleen een COLO_STATE die LanLobby al door Codec.read_colo_state haalde (ok = true) komt hier.
## Nog eens controleren: niets in deze functie vertrouwt een ongelezen body. paid is alleen weergave.
func _on_colo_state(state: Dictionary) -> void:
	if leaving or lobby == null or lobby.is_host or not Run.is_colo():
		return
	if not bool(state.get("ok", false)):
		return
	colo_state = state
	_colo_show(state)
	var w := int(state["w"])
	if som == null or not is_instance_valid(som) or room == null:
		return
	# Nieuwe golf: wat er nog van de vorige golf staat (gast-kopie) opruimen.
	for key in _colo_mons.keys():
		if int(key) / 100 != w:
			_colo_guest_drop(int(key))
	if not state.has("sp"):
		return
	var sp: Dictionary = state["sp"]
	var alive: Array = sp["alive"]
	for key in _colo_mons.keys():
		if not alive.has(int(key) % 100):
			_colo_guest_drop(int(key))
	if _colo_order_wave != w:
		_colo_order = MpColoRulesC.spawn_order(_colo_data(), Run.mode, w, Run.run_seed)
		_colo_order_wave = w
		# Zelfde regel als de host: mensental per golf vastgezet bij het begin van de golf.
		_colo_wave_humans = ColoDirector.count_humans(lobby.slots)
	var eff := MpColoRulesC.wave_eff(MpColoDataC.circuit(_colo_data(), Run.mode).get("eff", []), w)
	var humans := _colo_wave_humans
	# HP hier is alleen de lokale startwaarde van de gast-kopie (zelfde schaling als de host). De schade-
	# autoriteit blijft bij de host/sessie: snapshots en kills van de host beslissen, de sp-staart alleen wat leeft.
	var tiles: Array = sp["tiles"]
	for i in alive.size():
		var idx := int(alive[i])
		if _colo_mons.has(_colo_key(w, idx)) or idx >= _colo_order.size():
			continue
		_colo_spawn_one(w, idx, _colo_order[idx], tiles[i], eff, humans)


## Gast: de host heeft deze vijand niet meer. Zelfde opruim-pad als een kill (geen beloning op een gast).
func _colo_guest_drop(key: int) -> void:
	var m: Variant = _colo_mons.get(key, null)
	_colo_mons.erase(key)
	if m == null or not is_instance_valid(m):
		return
	# Alleen met MP-stoelen (gast: mp_kill zonder sim-host = geen beloning) het gewone opruimpad;
	# anders stil weghalen, zodat een gast nooit solo-EXP/goud krijgt voor een kill van de host.
	if som != null and is_instance_valid(som) and som.enemies.has(m) and som.has_method("mp_remove_enemy") \
			and som.mp_seats_live() and not bool(som.get("coop_sim_host")):
		som.mp_remove_enemy(m)
		return
	if som != null and is_instance_valid(som):
		som.enemies.erase(m)
	if room != null and is_instance_valid(room) and "monsters" in room:
		room.monsters.erase(m)
	(m as Node).queue_free()

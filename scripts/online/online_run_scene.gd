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


func _on_member_left(peer_id: int) -> void:
	if session != null:
		session.simulate_peer_drop(peer_id)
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
			[lob.start_game_received, _on_start_game], [lob.return_requested, _on_return_requested]]:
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

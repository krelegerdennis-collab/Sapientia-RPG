extends Node
## MP-split fase 10: dungeon-modi (Normal/Hard-unlock per personage, Hard-start op een rustvloer). Runner-only:
##   godot --path . -- --mpdungeonmodetest
## Start zelf de Node-relay (zoals --mpcoloruntest) voor het "modes"-capability-pad. Zie docs/mp_split/PHASE10.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const ModeC := preload("res://scripts/mp/mp_mode_rules.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ArchiveGateC := preload("res://scripts/mp/archive_gate.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const STEP := 8.0
const RELAY_DIR := "res://relay"
const HOST_UID := "d10d0e57"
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
	print("=== mp_dungeon_mode_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	var party_before := JSON.stringify(GameState.party)
	var gold_before: int = GameState.gold
	_backup_progress()
	_unlock_rules()
	_party_rule()
	_start_floor()
	_caps_and_lobby()
	await _gate_plates()
	await _hall_mode_buttons()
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


# --- regels -------------------------------------------------------------------------------

func _unlock_rules() -> void:
	check("Easy altijd open (ook zonder record)", ModeC.unlocked("easy", {}) and ModeC.unlocked_for_record("easy", null))
	check("Normal dicht bij Easy 9, open bij Easy 10 (D13)", not ModeC.unlocked("normal", {"easy": 9}) and ModeC.unlocked("normal", {"easy": 10}))
	check("Hard dicht bij Normal 9, open bij Normal 10 (D13)", not ModeC.unlocked("hard", {"normal": 9}) and ModeC.unlocked("hard", {"normal": 10}))
	check("Hard vraagt Normal, niet Easy", not ModeC.unlocked("hard", {"easy": 10}))
	check("onbekende modus / kapotte best_floor = dicht", not ModeC.unlocked("nightmare", {"easy": 99}) and not ModeC.unlocked("normal", "x")
			and not ModeC.unlocked("normal", {"easy": "10"}))
	check("record: MpProgress-vorm (best_floor), leeg record = alleen Easy",
			ModeC.unlocked_for_record("normal", {"best_floor": {"easy": 10}}) and not ModeC.unlocked_for_record("normal", MpProgressC.empty_record())
			and not ModeC.unlocked_for_record("normal", null))
	check("hook tussen-vloer-herstel = 0 (COMBAT vraag 3, nog niet besloten)", ModeC.between_floor_heal_pct("normal", 5) == 0
			and ModeC.between_floor_heal_pct("hard", 15) == 0)


func _rows(guest_bf: Variant, guest_lv := 25) -> Array:
	var gstat := {"lv": guest_lv, "eq": []}
	if guest_bf != null:
		gstat["bf"] = guest_bf
	return [
		{"slot": 0, "peer_id": 1, "uid": HOST_UID, "wire_controller": "local", "stat": {"lv": 20, "eq": []}},
		{"slot": 1, "peer_id": 2, "uid": "bbbb1111", "wire_controller": "remote", "stat": gstat},
		{"slot": 2, "peer_id": 0, "uid": "", "wire_controller": "ai", "stat": {"lv": 1, "eq": []}},
	]


func _party_rule() -> void:
	var host_rec := {"best_floor": {"easy": 10, "normal": 10}}
	check("Dennis 2026-12-03: PARTY_RULE = host (definitief)", ModeC.PARTY_RULE == ModeC.RULE_HOST)
	check("host-regel: host open -> party open, ook als de gast niets heeft", ModeC.party_unlocked("hard", _rows(null), host_rec))
	check("host-regel: host dicht -> party dicht", not ModeC.party_unlocked("normal", _rows({"easy": 10}), MpProgressC.empty_record()))
	check("(b) klaar: RULE_ALL zonder bf bij de gast = dicht", not ModeC.party_unlocked("hard", _rows(null), host_rec, ModeC.RULE_ALL))
	check("(b) klaar: RULE_ALL met bf normal 10 bij de gast = open; AI-stoel telt niet",
			ModeC.party_unlocked("hard", _rows({"normal": 10}), host_rec, ModeC.RULE_ALL))
	check("(b): Easy blijft altijd open", ModeC.party_unlocked("easy", _rows(null), {}, ModeC.RULE_ALL))


func _start_floor() -> void:
	check("Easy en Normal starten op 1", ModeC.start_floor("easy", 30) == 1 and ModeC.start_floor("normal", 30) == 1)
	check("Hard lv 1 start op 1", ModeC.start_floor("hard", 1) == 1)
	check("Hard: allemaal lv 20 -> vloer 60 (P8 §3-voorbeeld)", ModeC.start_floor("hard", 20) == 60)
	var mono := true
	var rest_ok := true
	var prev := 1
	for lv in range(1, 31):
		var f := ModeC.start_floor("hard", lv)
		if f < prev:
			mono = false
		prev = f
		if f != 1 and (not OnlineDlsModes.is_rest("hard", f) or MpRewardRulesC.l_star(MpRewardRulesC.eff_mp("hard", f)) > float(lv)):
			rest_ok = false
		var nxt := f + 10
		if nxt < MpRewardRulesC.floors("hard") and OnlineDlsModes.is_rest("hard", nxt) \
				and MpRewardRulesC.l_star(MpRewardRulesC.eff_mp("hard", nxt)) <= float(lv):
			rest_ok = false
	check("Hard-start: stijgend met het level, altijd een rustvloer met L* <= level, de hoogste zo'n vloer", mono and rest_ok)
	check("Hard lv 30: onder de laatste vloer", ModeC.start_floor("hard", 30) < MpRewardRulesC.floors("hard"))
	check("laagste mens telt, AI niet", ModeC.min_human_level(_rows(null, 12)) == 12 and ModeC.min_human_level([]) == 1)


func _caps_and_lobby() -> void:
	var hello := Codec.hello_body(Codec.normalize_profile(HOST_PROFILE))
	check("HELLO: apart veld modes_v = 1, caps blijft exact [colo]", int(hello.get(Protocol.MODES_FIELD, 0)) == 1
			and hello.get("caps", []) == ["colo"] and Codec.LOCAL_CAPS == ["colo"])
	var back := Codec.read_hello_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.HELLO, hello)).get("body", {}))
	check("HELLO round-trip: modes_v blijft na encode/decode/read_hello_v2", int(back.get(Protocol.MODES_FIELD, 0)) == 1)
	var old := Codec.normalize_profile(HOST_PROFILE)
	check("oude HELLO zonder modes_v: geldig, geen modes", not old.has(Protocol.MODES_FIELD) and not Codec.has_modes(old))
	check("modes_v: alleen geheel getal 1..255", Codec.sanitize_modes_v(1) == 1 and Codec.sanitize_modes_v(1.0) == 1
			and Codec.sanitize_modes_v(0) == 0 and Codec.sanitize_modes_v(-1) == 0 and Codec.sanitize_modes_v("1") == 0
			and Codec.sanitize_modes_v(true) == 0 and Codec.sanitize_modes_v(1.5) == 0 and Codec.sanitize_modes_v(999) == 0)
	check("modes_v is een feature-niveau: v2 telt ook (superset), 0/ontbreekt niet", Codec.has_modes({"modes_v": 2})
			and Codec.has_modes({"modes_v": 1}) and not Codec.has_modes({"modes_v": 0}) and not Codec.has_modes({}))
	check("modes_open: alleen normal/hard, vaste volgorde, rest weg", Codec.sanitize_modes_open(["hard", "easy", "normal", "hard", 3]) == ["normal", "hard"]
			and Codec.sanitize_modes_open("hard").is_empty())
	check("caps kent geen modes (sanitize_caps gooit het weg)", Codec.sanitize_caps(["modes", "colo"]) == ["colo"])
	var roster := Codec.roster_body_from_slots([
		{"slot": 0, "seat": 0, "uid": HOST_UID, "name": "Host", "class": "warrior", "wire_controller": "local",
			"look": Codec.normalize_profile(HOST_PROFILE)["look"], "caps": ["colo"], Protocol.MODES_FIELD: 1},
		{"slot": 1, "seat": 1, "uid": "bbbb1111", "name": "Old", "class": "warrior", "wire_controller": "remote",
			"look": Codec.normalize_profile(HOST_PROFILE)["look"]}])
	var rows: Array = roster.get("roster", [])
	check("ROSTER: modes_v mee op de rij die het heeft, niet op de oude", rows.size() == 2 and int((rows[0] as Dictionary).get(Protocol.MODES_FIELD, 0)) == 1
			and not (rows[1] as Dictionary).has(Protocol.MODES_FIELD))
	var roster2 := Codec.roster_body_from_slots([
		{"slot": 0, "seat": 0, "uid": HOST_UID, "name": "Host", "class": "warrior", "wire_controller": "local",
			"look": Codec.normalize_profile(HOST_PROFILE)["look"], Protocol.MODES_OPEN_FIELD: ["normal", "x"]}])
	var parsed := Codec.read_roster_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.ROSTER, roster2)).get("body", {}))
	var seats2: Array = parsed.get("seats", [])
	check("ROSTER: modes_open van de host-rij round-trip (gesaneerd)", bool(parsed.get("ok", false)) and seats2.size() == 1
			and (seats2[0] as Dictionary).get(Protocol.MODES_OPEN_FIELD, []) == ["normal"])
	var roster3 := Codec.roster_body_from_slots([
		{"slot": 0, "seat": 0, "uid": HOST_UID, "name": "Host", "class": "warrior", "wire_controller": "local",
			"look": Codec.normalize_profile(HOST_PROFILE)["look"], Protocol.MODES_OPEN_FIELD: ["normal"]},
		{"slot": 1, "seat": 1, "uid": "bbbb1111", "name": "Gast", "class": "warrior", "wire_controller": "remote",
			"look": Codec.normalize_profile(HOST_PROFILE)["look"], Protocol.MODES_OPEN_FIELD: ["normal", "hard"]}])
	var parsed3 := Codec.read_roster_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.ROSTER, roster3)).get("body", {}))
	var seats3: Array = parsed3.get("seats", [])
	check("read_roster_v2: modes_open alleen op de host-rij (wire local), op andere rijen al bij het parsen weg",
			bool(parsed3.get("ok", false)) and seats3.size() == 2
			and (seats3[0] as Dictionary).get(Protocol.MODES_OPEN_FIELD, []) == ["normal"]
			and not (seats3[1] as Dictionary).has(Protocol.MODES_OPEN_FIELD))
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.slots.assign([
		{"slot": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local", "caps": ["colo"], "modes_v": 1},
		{"slot": 1, "peer_id": 7, "uid": "bbbb1111", "wire_controller": "remote", "caps": ["colo"], "modes_v": 1},
		{"slot": 2, "peer_id": 0, "uid": "", "wire_controller": "ai"},
	])
	check("modes_capable: alle mensen hebben modes (AI telt niet)", lob.modes_capable())
	lob.slots[1].erase("modes_v")
	check("modes_capable: gast van #635 (alleen caps colo) = false", not lob.modes_capable() and lob.colo_capable())
	lob.slots[1].erase("caps")
	check("modes_capable: oude gast zonder caps = false", not lob.modes_capable())
	lob.is_host = false
	check("modes_capable: alleen de host", not lob.modes_capable())
	lob.is_host = true
	check("set_host_modes_open: zet de host-rij (eerste keer gewijzigd, tweede keer niet)",
			lob.set_host_modes_open(["hard", "normal"]) and not lob.set_host_modes_open(["normal", "hard"])
			and lob.host_row().get(Protocol.MODES_OPEN_FIELD, []) == ["normal", "hard"] and lob.host_modes_open() == ["normal", "hard"])
	lob.is_host = false
	check("set_host_modes_open: een gast kan het niet zetten", not lob.set_host_modes_open([]))
	lob.free()


# --- Archive Gate-platen (MP) --------------------------------------------------------------

func _gate_plates() -> void:
	_write_progress({"easy": 10, "normal": 10})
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
	check("zonder lobby: Normal/Hard dicht (zoals v1)", gate.mode_locked("normal") and gate.mode_locked("hard") and not gate.mode_locked("easy"))
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local", "stat": {"lv": 20, "eq": []}}])
	add_child(lob)
	gate.lobby = lob
	check("host met Easy 10 + Normal 10: Normal en Hard open", not gate.mode_locked("normal") and not gate.mode_locked("hard"))
	gate.open_picker()
	var panel = gate.get_node_or_null("HalHud/HudRoot/ModePanel")
	var plate_n = null if panel == null else panel.get_node_or_null("ModeNormal")
	var plate_h = null if panel == null else panel.get_node_or_null("ModeHard")
	var plate_e = null if panel == null else panel.get_node_or_null("ModeEasy")
	check("platen Normal/Hard aanklikbaar voor de host", plate_n != null and plate_h != null and not bool(plate_n.get("disabled"))
			and not bool(plate_h.get("disabled")))
	check("Dennis 2026-12-03: platen Easy/Normal/Hard zichtbaar en open voor de host",
			plate_e != null and bool(plate_e.get("visible")) and bool(plate_n.get("visible")) and bool(plate_h.get("visible"))
			and not bool(plate_e.get("disabled")) and not bool(plate_n.get("disabled")) and not bool(plate_h.get("disabled")))
	check("try_select_mode(hard) zet sim_mode hard", gate.try_select_mode("hard") and lob.sim_mode == "hard")
	_write_progress({"easy": 10})
	gate.close_picker()
	gate.open_picker()
	check("host alleen Easy 10: Normal open, Hard dicht (plaat op slot)", not gate.mode_locked("normal") and gate.mode_locked("hard")
			and plate_h != null and bool(plate_h.get("disabled")) and not gate.try_select_mode("hard"))
	check("Hard dicht blijft zichtbaar (niet verborgen); Normal zichtbaar en open",
			plate_n != null and bool(plate_n.get("visible")) and not bool(plate_n.get("disabled"))
			and bool(plate_h.get("visible")) and bool(plate_h.get("disabled")))
	_write_progress({})
	gate.close_picker()
	gate.open_picker()
	check("lege voortgang: Normal en Hard dicht, zoals v1", gate.mode_locked("normal") and gate.mode_locked("hard")
			and not gate.try_select_mode("normal"))
	check("lege voortgang: Normal/Hard blijven zichtbaar en op slot (niet verborgen)",
			plate_n != null and plate_h != null and bool(plate_n.get("visible")) and bool(plate_h.get("visible"))
			and bool(plate_n.get("disabled")) and bool(plate_h.get("disabled")))
	_write_progress({"easy": 10, "normal": 10})
	gate._refresh_hud()
	check("host publiceert zijn unlock-staat op de eigen rij (modes_open)", lob.host_modes_open() == ["normal", "hard"])
	# Review #636: een gast toont wat de HOST besliste, niet zijn eigen save en ook niet een lokaal record van de host-uid.
	lob.is_host = false
	lob.local_slot = 1
	lob.slots.assign([
		{"slot": 0, "seat": 0, "peer_id": 0, "uid": HOST_UID, "wire_controller": "local", Protocol.MODES_OPEN_FIELD: ["normal"]},
		{"slot": 1, "seat": 1, "peer_id": 0, "uid": "eeee2222", "wire_controller": "remote"}])
	_write_progress({"easy": 10, "normal": 10}, "eeee2222")
	gate.close_picker()
	gate.open_picker()
	var hard_region := Rect2()
	if plate_h != null and plate_h.get("texture_disabled") is AtlasTexture:
		hard_region = (plate_h.get("texture_disabled") as AtlasTexture).region
	var normal_region := Rect2()
	if plate_n != null and plate_n.get("texture_normal") is AtlasTexture:
		normal_region = (plate_n.get("texture_normal") as AtlasTexture).region
	check("gast: eigen save (Normal 10) telt niet, geen lokaal host-record; scherm = host (Normal open, Hard dicht)",
			not gate.mode_locked("normal") and gate.mode_locked("hard") and hard_region.position.x == 2 * 64)
	check("gast: Normal zichtbaar en open (geen lock-frame), Hard zichtbaar en op slot",
			plate_n != null and plate_h != null and bool(plate_n.get("visible")) and bool(plate_h.get("visible"))
			and normal_region.position.x != 2 * 64 and hard_region.position.x == 2 * 64)
	_write_progress({"easy": 10, "normal": 10})
	check("gast: ook een lokaal record van de host-uid telt niet; alleen het host-veld", gate.mode_locked("hard"))
	lob.slots[0].erase(Protocol.MODES_OPEN_FIELD)
	check("gast bij een oude host (geen modes_open): Normal/Hard dicht, zoals die host", gate.mode_locked("normal") and gate.mode_locked("hard"))
	check("gast kan nooit een modus kiezen", not gate.try_select_mode("easy") and not gate.try_select_mode("normal"))
	check("gast volgt de host: START_GAME hard in MP wordt niet naar Easy teruggezet", gate._start_mode_ok("hard"))
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	GameState.exit_mp()
	await get_tree().process_frame


# --- relay: oude gast, Hard-start ---------------------------------------------------------

func _relay_flow() -> void:
	_write_progress({"easy": 10, "normal": 10})
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	GameState.enter_mp(s, true)
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	store.create_slot(0, "Neo", "mage")
	store.create_slot(1, "Old", "archer")
	var host := _lobby("ModeHost")
	check("host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await _wait(func() -> bool: return host.room_code != ""):
		check("kamercode", false)
		return
	var g1 := _lobby("ModeNew")
	g1.profile_store = store
	var g2 := _lobby("ModeOld")
	g2.profile_store = store
	var p1 := _packet(store.get_slot(0))
	p1["stat"] = {"lv": 25, "eq": []}
	g1.join_relay_v2(_url, host.room_code, p1)
	g2.join_relay_v2(_url, host.room_code, _packet(store.get_slot(1)))
	var full := await _wait(func() -> bool:
		return host.player_count() == 3 and g1.phase == LanLobby.Phase.IN and g2.phase == LanLobby.Phase.IN)
	check("relay: host + 2 gasten", full)
	if not full:
		return
	var u2 := str(store.get_slot(1).get("uid", ""))
	var u1 := str(store.get_slot(0).get("uid", ""))
	var new_ok := false
	for row in host.slots:
		if str(row.get("uid", "")) == u1:
			new_ok = Codec.has_modes(row) and row.get("caps", []) == ["colo"]
	check("host-rij van de nieuwe gast: modes_v uit HELLO, caps [colo]", new_ok)
	var g1_sees := await _wait(func() -> bool:
		for row in g1.slots:
			if int(row.get("slot", -1)) == 0 and Codec.has_modes(row):
				return true
		return false)
	check("gast ziet modes_v van de host in de ROSTER", g1_sees)
	# Nagebootste build van #635: HELLO zonder modes_v.
	for row in host.slots:
		if str(row.get("uid", "")) == u2:
			row.erase(Protocol.MODES_FIELD)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	await get_tree().process_frame
	gate.lobby = host
	host.set_ready(true)
	g1.set_ready(true)
	g2.set_ready(true)
	var ready := await _wait(func() -> bool: return host.human_seats_ready())
	check("alle mensen ready", ready)
	var started_g1 := [false]
	g1.start_game_received.connect(func() -> void: started_g1[0] = true)
	var started_g2 := [false]
	g2.start_game_received.connect(func() -> void: started_g2[0] = true)
	check("host kiest Hard (eigen record Normal 10)", gate.try_select_mode("hard") and host.sim_mode == "hard")
	gate._refresh_hud()
	var g1_open := await _wait(func() -> bool: return g1.host_modes_open() == ["normal", "hard"])
	check("relay: gast ziet modes_open van de host-rij (normal, hard)", g1_open)
	check("press_start Hard geweigerd zolang een gast modes mist", not gate.press_start() and gate.start_refused == gate.REFUSE_MODE_OLD_GUEST)
	await _frames(30)
	check("geen START_GAME naar wie dan ook (oude gast zou Easy spelen)", not started_g1[0] and not started_g2[0] and host.start_body.is_empty())
	check("oude gast blijft verbonden", g2.phase == LanLobby.Phase.IN)
	g2.leave_session()
	var two := await _wait(func() -> bool: return host.player_count() == 2)
	check("oude gast vertrekt", two)
	await _wait(func() -> bool: return host.human_seats_ready())
	check("nu modes_capable", host.modes_capable())
	check("press_start Hard gaat nu door", gate.press_start() and gate.start_refused == "")
	var st := await _wait(func() -> bool: return started_g1[0])
	check("nieuwe gast krijgt START_GAME mode hard", st and str(g1.start_body.get("mode", "")) == "hard")
	check("Hard-start: floor 60 (laagste mens lv 20 -> P8)", int(g1.start_body.get("floor", 0)) == 60 and int(host.start_body.get("floor", 0)) == 60)
	gate.lobby = null
	remove_child(gate)
	gate.free()
	GameState.exit_mp()


# --- online-hal modusknoppen (zichtbaar + op slot / open) -----------------------------------

func _hall_mode_buttons() -> void:
	_write_progress({})
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var hall: OnlineHal = OnlineHal.new()
	hall.auto_lobby = false
	add_child(hall)
	for _i in 3:
		await get_tree().process_frame
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local", "stat": {"lv": 20, "eq": []}}])
	add_child(lob)
	hall.lobby = lob
	hall.open_picker()
	var btn_e := hall.mode_button("easy")
	var btn_n := hall.mode_button("normal")
	var btn_h := hall.mode_button("hard")
	check("hal-host, lege voortgang: Easy/Normal/Hard-knoppen zichtbaar; Normal/Hard op slot",
			btn_e != null and btn_n != null and btn_h != null
			and bool(btn_e.get("visible")) and bool(btn_n.get("visible")) and bool(btn_h.get("visible"))
			and not bool(btn_e.get("disabled")) and bool(btn_n.get("disabled")) and bool(btn_h.get("disabled"))
			and hall.mode_locked("normal") and hall.mode_locked("hard") and not hall.mode_locked("easy"))
	_write_progress({"easy": 10, "normal": 10})
	hall._refresh_hud()
	check("hal-host, Easy 10 + Normal 10: knoppen zichtbaar en Normal/Hard open",
			bool(btn_n.get("visible")) and bool(btn_h.get("visible"))
			and not bool(btn_n.get("disabled")) and not bool(btn_h.get("disabled"))
			and not hall.mode_locked("normal") and not hall.mode_locked("hard"))
	lob.is_host = false
	lob.local_slot = 1
	lob.slots.assign([
		{"slot": 0, "seat": 0, "peer_id": 0, "uid": HOST_UID, "wire_controller": "local", Protocol.MODES_OPEN_FIELD: ["normal"]},
		{"slot": 1, "seat": 1, "peer_id": 0, "uid": "eeee2222", "wire_controller": "remote"}])
	hall._refresh_hud()
	check("hal-gast: Normal zichtbaar en open (mode_locked uit), Hard zichtbaar en op slot; knoppen blijven staan",
			bool(btn_n.get("visible")) and bool(btn_h.get("visible"))
			and not hall.mode_locked("normal") and hall.mode_locked("hard")
			and bool(btn_n.get("disabled")) and bool(btn_h.get("disabled")))
	hall.lobby = null
	remove_child(hall)
	hall.free()
	lob.queue_free()
	GameState.exit_mp()
	await get_tree().process_frame


# --- solo / zonder MP -----------------------------------------------------------------------

func _solo_and_offline() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	_write_progress({"easy": 10, "normal": 10})
	var hall: OnlineHal = OnlineHal.new()
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.slots.assign([{"slot": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "wire_controller": "local"}])
	hall.lobby = lob
	check("buiten MP: Normal/Hard blijven dicht, ook met voortgang (LOCKED_MODES)", hall.mode_locked("normal") and hall.mode_locked("hard")
			and not hall.mode_locked("easy"))
	check("buiten MP: START_GAME hard valt terug op Easy (zoals v1)", not hall._start_mode_ok("hard") and hall._start_mode_ok("easy"))
	hall.lobby = null
	hall.free()
	lob.free()


# --- voortgang (test-eigen, daarna hersteld) -----------------------------------------------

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


# --- hulp ---------------------------------------------------------------------------------

func _wait(pred: Callable, seconds: float = STEP) -> bool:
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


func _peer_of(host: LanLobby, uid: String) -> int:
	for row in host.slots:
		if str(row.get("uid", "")) == uid:
			return int(row.get("peer_id", 0))
	return 0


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
	rng.seed = 1717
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

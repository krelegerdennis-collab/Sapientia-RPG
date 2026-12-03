extends Node
## P5 co-op Colosseum, PR B (run-plumbing). Runner-only:  godot --path . -- --mpcoloruntest
## Start zelf de Node-relay (zoals --protocolv2test / --liveseatloottest) voor het capability-pad.
## Review-eisen PR B (Forge 2026-12-03): (1) COLO_STATE en START_GAME.colo pas na de capability-handshake;
## (2) elk binnenkomend COLO_STATE gaat door read_colo_state voordat een HUD-veld vertrouwd wordt;
## (3) pause_apply krijgt EEN representatie; (4) paid blijft host-autoritatief.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const RulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const DataC := preload("res://scripts/mp/mp_colo_data.gd")
const DirectorC := preload("res://scripts/online/mp_colo_director.gd")
const ColoFloorC := preload("res://scripts/online/online_colo_floor.gd")
const RunC := preload("res://scripts/online/online_dls_run.gd")
const DlsFloorC := preload("res://scripts/online/online_dls_floor.gd")
const RunSceneC := preload("res://scripts/online/online_run_scene.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const DungeonRoomsC := preload("res://scripts/data/dungeon_rooms.gd")
const SomArenaScript := preload("res://scripts/som/som_arena.gd")
const ArenaRunC := preload("res://scripts/arena/arena_run.gd")
const ArenaRewardsC := preload("res://scripts/data/arena_rewards.gd")

const STEP := 8.0
const RELAY_DIR := "res://relay"
const SEED := 424242
const HOST_PROFILE := {"uid": "c0105eed", "name": "Host", "class": "warrior", "look": {
	"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
	"bottom": 0, "bottom_color": 2, "head": 0, "class": "warrior"}}

var failures := 0
var passes := 0
var _data: Dictionary = {}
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
	print("=== mp_colo_run_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	var party_before := JSON.stringify(GameState.party)
	var gold_before := GameState.gold
	_data = DataC.load_default().get("data", {})
	check("stub laadt", not _data.is_empty())
	_caps_codec()
	_colo_state_codec()
	_run_kind()
	_floor_builder()
	_director_loop()
	_payouts_and_paid()
	_pause_one_representation()
	_banner()
	await _room_and_spawn()
	await _scene_host_circuit()
	await _scene_guest_drop()
	_guards()
	if await _start_relay():
		await _relay_flow()
	else:
		check("relay beschikbaar", false)
	_stop_relay()
	_wis_online()
	RunC.stop()
	if JSON.stringify(GameState.party) != party_before or GameState.gold != gold_before:
		print("  party voor: %s\n  party na:  %s\n  goud %d -> %d" % [party_before, JSON.stringify(GameState.party), gold_before, GameState.gold])
	check("solo: GameState.party en goud onaangetast", JSON.stringify(GameState.party) == party_before and GameState.gold == gold_before)
	check("solo: arena (5 golven) en coop_blocked ongewijzigd", ArenaRewardsC.WAVE_COUNT == 5
			and ArenaRunC.coop_blocked() == GameState.coop_in_session())
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


# --- (1) capability in de codec -----------------------------------------------------------

func _caps_codec() -> void:
	var norm := Codec.normalize_profile(HOST_PROFILE)
	var hello := Codec.hello_body(norm)
	check("HELLO van deze build draagt caps [colo]", hello.get("caps", []) == ["colo"])
	var back := Codec.read_hello_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.HELLO, hello)).get("body", {}))
	check("HELLO round-trip: host leest caps", bool(back.get("ok", false)) and Codec.has_cap(back, Protocol.CAP_COLO))
	var old := hello.duplicate()
	old.erase("caps")
	var old_norm := Codec.read_hello_v2(old)
	check("oude HELLO (zonder caps): geldig, geen capability", bool(old_norm.get("ok", false)) and not old_norm.has("caps")
			and not Codec.has_cap(old_norm, Protocol.CAP_COLO))
	check("caps: onbekend/dubbel/geen string valt weg, max 8", Codec.sanitize_caps(["COLO", "colo", "x", 3, null]) == ["colo"]
			and Codec.sanitize_caps("colo").is_empty() and Codec.sanitize_caps([]).is_empty())
	var slots := [
		{"seat": 0, "uid": "c0105eed", "name": "Host", "class": "warrior", "controller": "local", "look": norm["look"], "caps": ["colo"]},
		{"seat": 1, "uid": "0dd0c1e7", "name": "Old", "class": "warrior", "controller": "remote", "look": norm["look"]},
	]
	var roster := Codec.read_roster_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.ROSTER, Codec.roster_body_from_slots(slots))).get("body", {}))
	var seats: Array = roster.get("seats", [])
	check("ROSTER: lobby-rij-vlag caps mee, zonder caps blijft zonder", bool(roster.get("ok", false)) and seats.size() == 2
			and Codec.has_cap(seats[0], "colo") and not (seats[1] as Dictionary).has("caps"))
	check("VERSION_ONLINE blijft 2, CAP_COLO = colo", Protocol.VERSION_ONLINE == 2 and Protocol.CAP_COLO == "colo")


# --- (2) strikte lezing van COLO_STATE ----------------------------------------------------

func _colo_state_codec() -> void:
	var sp := Codec.colo_spawn_body([0, 2, 5], [Vector2i(3, 4), Vector2i(5, 6), Vector2i(20, 11)])
	var body := Codec.colo_state_body(3, "wave", 9, [1, 2], 1, false)
	body["sp"] = sp
	var msg := Codec.decode_v2(Codec.encode_v2(Protocol.Kind.COLO_STATE, body))
	var st := Codec.read_colo_state(msg.get("body", {}))
	check("COLO_STATE met spawn-staart: round-trip (JSON-floats > heel)", bool(st.get("ok", false)) and st.has("sp")
			and (st["sp"]["alive"] as Array) == [0, 2, 5] and (st["sp"]["tiles"] as Array)[2] == Vector2i(20, 11))
	var bad := [
		{"alive": [2, 1], "t": [[1, 1], [2, 2]]},
		{"alive": [1], "t": []},
		{"alive": [1], "t": [[1.5, 2]]},
		{"alive": [1], "t": [[-1, 2]]},
		{"alive": [0, 1, 2, 3, 4, 5, 6, 7, 8], "t": [[1, 1], [1, 1], [1, 1], [1, 1], [1, 1], [1, 1], [1, 1], [1, 1], [1, 1]]},
		{"alive": [64], "t": [[1, 1]]},
		"geen dict",
	]
	var all_bad := true
	for b in bad:
		var x := Codec.colo_state_body(3, "wave", 9, [1, 2], 1, false)
		x["sp"] = b
		if bool(Codec.read_colo_state(x).get("ok", false)):
			all_bad = false
	check("COLO_STATE: kapotte spawn-staart maakt het hele pakket ongeldig (volgorde, lengte, float, <0, >8, index, type)", all_bad)


# --- run-soort ------------------------------------------------------------------------------

func _run_kind() -> void:
	RunC.start_colo("easy", SEED)
	var colo_ok := RunC.is_colo() and RunC.floors_total() == 1 and RunC.floor_no == 1 and RunC.mode == "easy"
	RunC.start("easy", SEED)
	var dls_ok := not RunC.is_colo() and RunC.kind == RunC.KIND_DLS and RunC.floors_total() == OnlineDlsModes.floors("easy")
	RunC.start_colo("hard", SEED)
	RunC.stop()
	check("OnlineDlsRun: start_colo = kind colo, 1 'verdieping'", colo_ok)
	check("OnlineDlsRun: start() blijft DLS (zoals voorheen)", dls_ok)
	check("OnlineDlsRun: stop() zet kind terug op dls", RunC.kind == RunC.KIND_DLS and not RunC.is_colo())
	var start_colo := Codec.read_colo_start(Codec.colo_start_body(5, "normal"))
	var start_dls := Codec.read_colo_start({"seed": 5, "mode": "easy", "floor": 1})
	check("START_GAME: colo=1 herkend, zonder colo blijft het een DLS-start", bool(start_colo["colo"]) and not bool(start_dls["colo"]))


# --- kamerbouwer ----------------------------------------------------------------------------

func _floor_builder() -> void:
	for mode in ["easy", "normal", "hard"]:
		var a := ColoFloorC.build(mode, SEED, _data)
		var b := ColoFloorC.build(mode, SEED, _data)
		var room: Dictionary = a.get("room", {})
		var legend := DungeonRoomsC.legend_of(room)
		var chars_ok := true
		var exit_chars := false
		for row in room.get("layout", []):
			for ch in str(row):
				if not legend.has(ch):
					chars_ok = false
				if DungeonRoomsC.EXIT_CHARS.has(ch):
					exit_chars = true
		var tiles := ColoFloorC.floor_tiles(a)
		check("arena %s: deterministisch, geldige tekens, geen uitgangen/kisten/monsters" % mode,
				not room.is_empty() and a == b and chars_ok and not exit_chars and (room["exits"] as Dictionary).is_empty()
				and (room["monsters"] as Array).is_empty() and (room["chests"] as Array).is_empty() and not room.has("rustpunt"))
		check("arena %s: online_dls + online_colo, eff = golf 1, ingang loopbaar, >= 100 vloertegels" % mode,
				bool(room["online_dls"]) and bool(room["online_colo"]) and int(room["online_eff"]) == RulesC.wave_eff(DataC.circuit(_data, mode)["eff"], 1)
				and tiles.has(ColoFloorC.SPAWN) and tiles.size() >= 100)
	var built := ColoFloorC.build("easy", SEED, _data)
	var hero := Vector2i(6, 6)
	var p1 := ColoFloorC.pick_tiles(built, 8, 99, [hero], 3)
	var p2 := ColoFloorC.pick_tiles(built, 8, 99, [hero], 3)
	var far := true
	var uniq := {}
	for t in p1:
		uniq[t] = true
		if maxi(absi(t.x - hero.x), absi(t.y - hero.y)) < 3 or maxi(absi(t.x - ColoFloorC.SPAWN.x), absi(t.y - ColoFloorC.SPAWN.y)) < 3:
			far = false
	check("spawntegels: geseed, 8 verschillend, >= 3 tegels van held en ingang", p1 == p2 and p1.size() == 8 and uniq.size() == 8 and far)
	check("onbekende modus: geen arena", ColoFloorC.build("classic", SEED, _data).is_empty())


# --- director: golf-lus ---------------------------------------------------------------------

func _director_loop() -> void:
	for mode in ["easy", "normal", "hard"]:
		var d := DirectorC.create(_data, mode, SEED, 2)
		d.start()
		var max_alive_ok := true
		var boss_ok := true
		var guard := 0
		while d.phase != DirectorC.PHASE_DONE and guard < 5000:
			guard += 1
			if d.phase == DirectorC.PHASE_WAVE:
				var n := d.plan_batch()
				if n > 0:
					d.take_batch(n)
				if d.alive.size() > d.wave_cap():
					max_alive_ok = false
				if (d.wave == 5 or d.wave == 10) and d.next_idx > 0 and d.order.size() > 0 and not bool((d.order[0] as Dictionary)["boss"]):
					boss_ok = false
				if not d.alive.is_empty():
					d.note_killed(d.alive[0])
				if d.wave_cleared():
					d.finish_wave()
			elif d.phase == DirectorC.PHASE_PAUSE:
				d.tick_pause(1.0)
		check("director %s: 10 golven tot done, nooit boven de golf-cap levend" % mode, d.phase == DirectorC.PHASE_DONE and max_alive_ok and guard < 5000)
		check("director %s: baas eerst op golf 5 en 10 (stub-placeholders)" % mode, boss_ok)
		check("director %s: paid = 1..10 op de host" % mode, d.paid == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	var d2 := DirectorC.create(_data, "easy", SEED, 1)
	d2.start()
	var first := d2.plan_batch()
	d2.take_batch(first)
	var none_more := d2.plan_batch()
	check("reinforcement: eerste batch = cap van golf 1 (4), daarna niets tot <= 2 levend",
			first == 4 and none_more == 0)
	d2.note_killed(d2.alive[0])
	d2.note_killed(d2.alive[0])
	check("reinforcement: bij 2 levend vult hij aan tot de cap", d2.plan_batch() == 2)
	check("zegels: No Down zonder down; down haalt hem weg; Control/Tank via COMBAT-haak", d2.seal_bits() == RulesC.SEAL_NO_DOWN)
	d2.note_down()
	d2.note_seal(RulesC.SEAL_CONTROL | 64)
	check("zegels: na down + Control-haak = alleen Control (onbekende bits genegeerd)", d2.seal_bits() == RulesC.SEAL_CONTROL)
	var st := Codec.read_colo_state(d2.state_body())
	check("state_body gaat door read_colo_state (wave, left, seals)", bool(st.get("ok", false)) and str(st["ph"]) == "wave" and int(st["left"]) > 0)
	check("stub-schade alleen gelezen (troep/baas), nog niet toegepast (COMBAT)", is_equal_approx(d2.dmg_mult(false), 1.2)
			and is_equal_approx(d2.dmg_mult(true), 2.2))
	var hp1 := DirectorC.hp_for_entry(_data, {"hp_mult": 1.0}, 20, 1)
	var hp4 := DirectorC.hp_for_entry(_data, {"hp_mult": 2.5}, 20, 4)
	check("HP per mens: 1 mens 0,85 x 20 = 17; elite x2,5 bij 4 mensen = 50", hp1 == 17 and hp4 == 50)


# --- (4) uitbetaling en paid ---------------------------------------------------------------

func _session(n: int) -> MpSession:
	var s: MpSession = MpSessionC.new()
	for i in n:
		s.set_seat_hero(i, BuilderC.build_hero(i, "warrior", "P%d" % i, BuilderC.starter_key("warrior")), i == 0)
	return s


func _rows() -> Array:
	return [
		{"slot": 0, "peer_id": 1, "uid": "aaaa0000", "wire_controller": "local", "stat": {"cb": {"easy": 0}}},
		{"slot": 1, "peer_id": 2, "uid": "bbbb1111", "wire_controller": "remote"},
		{"slot": 2, "peer_id": 0, "uid": "", "wire_controller": "ai"},
	]


func _payouts_and_paid() -> void:
	var s := _session(3)
	var rows := _rows()
	var humans := DirectorC.count_humans(rows)
	check("mensen tellen: AI-stoel niet", humans == 2)
	var gold_first := 0
	var exp_ok := true
	var bundle_ok := true
	for k in range(1, 11):
		var out := DirectorC.pay_wave(s, rows, "easy", k, humans, RulesC.SEAL_NO_DOWN, true)
		if out.size() != 2:
			bundle_ok = false
		for r in out:
			var mp: Dictionary = r["mp"]
			if int(mp["floor"]) != 0 or int(mp["colo_wave"]) != k or not bool(MpRewardRulesC.read_mp(mp).get("ok", false)):
				bundle_ok = false
			if int(r["seat"]) == 0:
				gold_first += int(mp["gold"])
		var want := RulesC.seat_payout("easy", k, humans, RulesC.SEAL_NO_DOWN, true, k - 1, 0)
		if not bool(want["first"]):
			exp_ok = false
	check("pay_wave: alleen de 2 mensen krijgen een bundel (AI niets), floor 0, colo_wave = k, read_mp ok", bundle_ok)
	var want_first := 0
	for k in range(1, 11):
		want_first += int(RulesC.seat_payout("easy", k, 2, RulesC.SEAL_NO_DOWN, true, k - 1, 0)["gold"])
	check("eerste circuit: goud = som van seat_payout (bonus +5% mens +5% zegel, +5% no-KO op golf 10)", gold_first == want_first and exp_ok)
	check("colo_seen gezet bij het BOUWEN (niet bij de ACK): stoel 0 en 1 = 10, AI leeg",
			RulesC.seen_best(s, 0, "easy") == 10 and RulesC.seen_best(s, 1, "easy") == 10 and RulesC.seen_best(s, 2, "easy") == 0)
	var gold_repeat := 0
	for k in range(1, 11):
		for r in DirectorC.pay_wave(s, rows, "easy", k, humans, RulesC.SEAL_NO_DOWN, true):
			if int(r["seat"]) == 0:
				gold_repeat += int((r["mp"] as Dictionary)["gold"])
	var base := 0
	for k in range(1, 11):
		base += int(MpRewardRulesC.colo_base("easy", k)[1])
	check("tweede circuit in dezelfde kamer: 100% basis, geen tweede eerste-clear-bonus", gold_repeat == base and gold_repeat < gold_first)
	check("ledger leeg na elke golf (geen dubbel goud bij run-einde)", int(MpRunLedgerC.entry(s, 0)["gold"]) == 0
			and int(MpRunLedgerC.entry(s, 2)["gold"]) == 0)
	# paid: alleen de host-director schrijft hem; een (vervalste) gast-state raakt niets.
	var d := DirectorC.create(_data, "easy", SEED, 2)
	d.start()
	var forged := Codec.read_colo_state(Codec.colo_state_body(10, "done", 0, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 7, false))
	var s2 := _session(2)
	var rs: OnlineRunScene = RunSceneC.new()
	var g: LanLobby = Lobby.new()
	rs.lobby = g
	RunC.start_colo("easy", SEED)
	rs._on_colo_state(forged)
	check("(4) gast-state met paid 1..10: host-director paid leeg, colo_seen leeg, geen bundel, geen ledger",
			d.paid.is_empty() and s2.colo_seen.is_empty() and rs.colo_payouts.is_empty() and rs.colo == null
			and int(MpRunLedgerC.entry(s2, 0)["gold"]) == 0)
	check("(4) paid op een gast is alleen weergave (colo_state), geen director", rs.colo_state.get("paid", []) == forged["paid"] and rs.colo == null)
	var raw_unread := {"w": 10, "ph": "done", "left": 0, "paid": [1], "seals": 0, "boss": 0}
	rs.colo_state = {}
	rs._on_colo_state(raw_unread)
	check("(2) de run-scène negeert een niet-gelezen body (geen ok-vlag)", rs.colo_state.is_empty())
	rs.free()
	g.free()
	RunC.stop()


# --- (3) pauze: één representatie ---------------------------------------------------------

func _pause_one_representation() -> void:
	var args: Array = []
	for m in RulesC.new().get_script().get_script_method_list():
		if str(m["name"]) == "pause_apply":
			args = m["args"]
	check("(3) pause_apply(units, heal_pct, ko_stand_pct): één lijst, geen tweede representatie", args.size() == 3
			and str(args[0]["name"]) == "units")
	var hero := {"hp": 50, "max_hp": 100}
	var res := RulesC.pause_apply([hero, hero])
	check("(3) dezelfde Dictionary twee keer in de lijst: één keer +30%", int(hero["hp"]) == 80 and int(res["healed"]) == 1)
	# Run-scène: rijen zijn de representatie, de held krijgt alleen de gespiegelde HP (niet nog eens +30%).
	var fake := _FakeSom.new()
	var rs: OnlineRunScene = RunSceneC.new()
	rs.som = fake
	rs.colo = DirectorC.create(_data, "easy", SEED, 2)
	rs._colo_pause_now()
	check("(3) run-pauze: levende rij +30% en held = rij (niet 2x geheeld)", int(fake.rows[0]["hp"]) == 70 and int(fake.heroes["mp_s0"]["hp"]) == 70)
	check("(3) run-pauze: KO-rij staat op met 30%, down weg, revives ongemoeid; held gespiegeld",
			not bool(fake.rows[1]["down"]) and int(fake.rows[1]["hp"]) == 30 and int(fake.rows[1]["revives"]) == 1
			and int(fake.heroes["mp_s1"]["hp"]) == 30)
	rs.free()
	fake.free()


class _FakeSom extends Node:
	var rows: Array = [
		{"slot": 0, "hero_id": "mp_s0", "hp": 40, "max_hp": 100, "down": false, "revives": 0},
		{"slot": 1, "hero_id": "mp_s1", "hp": 0, "max_hp": 100, "down": true, "revives": 1, "bleed_ticks": 9},
	]
	var heroes := {"mp_s0": {"hp": 40, "max_hp": 100}, "mp_s1": {"hp": 0, "max_hp": 100}}
	var seat_controller = null

	func coop_down_rows() -> Array:
		return rows

	func member(id: String) -> Dictionary:
		return heroes.get(id, {})


# --- HUD-banner -----------------------------------------------------------------------------

func _banner() -> void:
	var w := Codec.read_colo_state(Codec.colo_state_body(5, "wave", 3, [1, 2, 3, 4], 1, true))
	var p := Codec.read_colo_state(Codec.colo_state_body(5, "pause", 6, [1, 2, 3, 4, 5], 1, false))
	var d := Codec.read_colo_state(Codec.colo_state_body(10, "done", 0, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0, false))
	check("banner: golf / over / baas, pauze-teller, klaar", DirectorC.banner_text(w) == "Wave 5/10 - 3 left - BOSS"
			and DirectorC.banner_text(p) == "Wave 5 cleared - next in 6s" and DirectorC.banner_text(d) == "Circuit cleared!")
	check("(2) banner: zonder ok (niet gelezen) geen tekst", DirectorC.banner_text({"w": 5, "ph": "wave", "left": 3}) == "")


# --- kamer + spawn in de echte OnlineDlsRoom ----------------------------------------------

func _room_and_spawn() -> void:
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	check("colo-kamer: OnlineDlsRoom bouwt de arena, coop SomArena, geen vijanden of rustpunt",
			som != null and bool(som.coop_mode) and node.monsters.is_empty() and som.enemies.is_empty()
			and node.room_id == ColoFloorC.room_id("easy", SEED) and node.get_node_or_null("Objects/Rustpunt") == null)
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	var order := RulesC.spawn_order(_data, "easy", 1, SEED)
	var eff := RulesC.wave_eff(DataC.circuit(_data, "easy")["eff"], 1)
	var m: Node = rs._colo_spawn_one(1, 0, order[0], Vector2i(5, 6), eff, 2)
	var ok := m != null and som.enemies.has(m)
	if ok:
		var e: Dictionary = som.enemies[m]
		var preview := DlsFloorC.monster_preview("easy", str(m.enemy_id), eff)
		ok = int(e["max_hp"]) == RulesC.hp_scaled(int(preview["max_hp"]), 2) and int(m.floor_nr) == eff and not bool(m.boss)
	check("spawn: SomArena-stats via online_dls (eff golf 1) x h_factor(2 mensen), geen baas-vlag", ok)
	var gold0 := GameState.gold
	var exp0 := JSON.stringify(GameState.party)
	rs._colo_guest_drop(rs._colo_key(1, 0))
	await get_tree().process_frame
	check("gast-opruimen: vijand weg uit SomArena, geen solo-EXP/goud", not som.enemies.has(m) and GameState.gold == gold0
			and JSON.stringify(GameState.party) == exp0)
	# Gast-pad: alleen gelezen states; spawnt wat in sp.alive ontbreekt, ruimt op wat weg is, nieuwe golf = schoon.
	var g: LanLobby = Lobby.new()
	rs.lobby = g
	var b1 := Codec.colo_state_body(1, "wave", 6, [], 1, false)
	b1["sp"] = Codec.colo_spawn_body([0, 1], [Vector2i(4, 5), Vector2i(8, 5)])
	rs._on_colo_state(Codec.read_colo_state(b1))
	var two := som.enemies.size() == 2 and rs._colo_mons.has(rs._colo_key(1, 0)) and rs._colo_mons.has(rs._colo_key(1, 1))
	rs._on_colo_state(Codec.read_colo_state(b1))
	check("gast: sp.alive [0,1] spawnt 2 vijanden; dezelfde state nog eens spawnt niets dubbel", two and som.enemies.size() == 2)
	var b2 := Codec.colo_state_body(1, "wave", 5, [], 1, false)
	b2["sp"] = Codec.colo_spawn_body([1], [Vector2i(8, 5)])
	rs._on_colo_state(Codec.read_colo_state(b2))
	await get_tree().process_frame
	check("gast: index 0 niet meer in alive -> opgeruimd, 1 blijft", som.enemies.size() == 1 and rs._colo_mons.has(rs._colo_key(1, 1)))
	var b3 := Codec.colo_state_body(1, "pause", 6, [1], 1, false)
	rs._on_colo_state(Codec.read_colo_state(b3))
	var b4 := Codec.colo_state_body(2, "wave", 8, [1], 1, false)
	b4["sp"] = Codec.colo_spawn_body([0], [Vector2i(10, 6)])
	rs._on_colo_state(Codec.read_colo_state(b4))
	await get_tree().process_frame
	check("gast: nieuwe golf ruimt de vorige op en spawnt golf 2", som.enemies.size() == 1 and rs._colo_mons.has(rs._colo_key(2, 0))
			and not rs._colo_mons.has(rs._colo_key(1, 1)))
	check("gast: geen director, geen uitbetaling", rs.colo == null and rs.colo_payouts.is_empty())
	rs.lobby = null
	g.free()
	rs.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()


# --- volledige host-lus in de run-scène (zonder netwerk) ------------------------------------

func _scene_host_circuit() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var s := _session(3)
	GameState.enter_mp(s, true)
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	som.coop_sim_host = true
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.slots.assign(_rows())
	add_child(lob)
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	rs.lobby = lob
	rs.colo = DirectorC.create(_data, "easy", SEED, DirectorC.count_humans(lob.slots))
	rs.colo.start()
	var max_seen := 0
	var waves_paid: Array = []
	var guard := 0
	while rs.colo != null and rs.colo.phase != DirectorC.PHASE_DONE and guard < 4000:
		guard += 1
		rs._colo_tick(0.5)
		max_seen = maxi(max_seen, som.enemies.size())
		for m in som.enemies.keys():
			if is_instance_valid(m):
				som._defeat_enemy(m)
				break
	check("run-scène host: circuit loopt tot done (10 golven) zonder netwerk", rs.colo.phase == DirectorC.PHASE_DONE and guard < 4000)
	check("run-scène host: nooit meer dan 8 vijanden tegelijk", max_seen <= 8 and max_seen > 0)
	for p in rs.colo_payouts:
		waves_paid.append(int(p["wave"]))
	check("run-scène host: per golf één uitbetaling (1..10), elk 2 bundels (AI niets)", waves_paid == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
			and rs.colo_payouts.all(func(p: Dictionary) -> bool: return (p["rows"] as Array).size() == 2))
	check("run-scène host: kill gaf geen DLS-ledger (alleen golf-uitbetaling)", int(MpRunLedgerC.entry(s, 0)["exp"]) == 0
			and int(MpRunLedgerC.entry(s, 0)["gold"]) == 0)
	check("(1) geen gast met capability in de lobby: niets verstuurd", rs.colo_sent == 0)
	check("run-scène host: laatste state = done", str(rs.colo_state.get("ph", "")) == "done")
	if is_instance_valid(rs):
		rs.free()
	if is_instance_valid(node):
		node.queue_free()
	if is_instance_valid(lob):
		lob.queue_free()
	await get_tree().process_frame
	RunC.stop()
	if GameState.in_mp():
		GameState.exit_mp()


# --- gast valt weg midden in een golf (Forge-review #635) ----------------------------------

func _scene_guest_drop() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var s := _session(3)
	GameState.enter_mp(s, true)
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	som.coop_sim_host = true
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.slots.assign(_rows())
	add_child(lob)
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	rs.lobby = lob
	rs.colo = DirectorC.create(_data, "easy", SEED, DirectorC.count_humans(lob.slots))
	rs.colo.start()
	var guard := 0
	var dropped := false
	var drop_ok := false
	var spawn_kept := false
	while rs.colo != null and rs.colo.phase != DirectorC.PHASE_DONE and guard < 4000:
		guard += 1
		rs._colo_tick(0.5)
		if not dropped and rs.colo.wave == 2 and rs.colo.phase == DirectorC.PHASE_WAVE and not rs.colo.alive.is_empty():
			check("voor de drop: 2 mensen, golf 2 spawnt met 2", rs.colo.humans == 2 and rs.colo.spawn_humans == 2)
			# Zelfde volgorde als LanLobby bij een disconnect: rij weg (roster_changed), dan member_left.
			lob._remove_peer(2)
			rs._on_roster_changed()
			rs._on_member_left(2)
			dropped = true
			drop_ok = rs.colo.humans == 1 and not rs.leaving and rs.colo.phase == DirectorC.PHASE_WAVE and RunC.is_colo()
			spawn_kept = rs.colo.spawn_humans == 2
			continue
		for m in som.enemies.keys():
			if is_instance_valid(m):
				som._defeat_enemy(m)
				break
	check("gast weg midden in golf 2: run loopt door, humans 2 -> 1 (count_humans op de rijen)", dropped and drop_ok)
	check("gast weg: lopende golf houdt spawn-schaling 2, nieuwe schaling pas vanaf de volgende golf", spawn_kept)
	check("gast weg: circuit loopt tot done met de host + AI-stoel", rs.colo.phase == DirectorC.PHASE_DONE and guard < 4000)
	var w: Dictionary = {}
	for p in rs.colo_payouts:
		w[int(p["wave"])] = p
	var w1: Dictionary = w.get(1, {})
	var w2: Dictionary = w.get(2, {})
	var w3: Dictionary = w.get(3, {})
	check("golf 1 (2 mensen): 2 bundels; golf 2 en later: 1 bundel (de weggevallen gast krijgt niets meer)",
			(w1.get("rows", []) as Array).size() == 2 and (w2.get("rows", []) as Array).size() == 1
			and rs.colo_payouts.all(func(p: Dictionary) -> bool: return int(p["wave"]) == 1 or (p["rows"] as Array).size() == 1))
	check("pay_wave rekent met de mensen aan het EINDE van de golf (golf 1: 2, golf 2: 1)",
			int(w1.get("humans", 0)) == 2 and int(w2.get("humans", 0)) == 1)
	var g2 := 0
	for r in w2.get("rows", []):
		if int(r["seat"]) == 0:
			g2 = int(r["gold"])
	var want1 := int(RulesC.seat_payout("easy", 2, 1, int(w2.get("bits", 0)), false, 1, 0)["gold"])
	var want2 := int(RulesC.seat_payout("easy", 2, 2, int(w2.get("bits", 0)), false, 1, 0)["gold"])
	check("bonus% zakt: goud golf 2 = seat_payout met 1 mens (< met 2)", g2 == want1 and want1 < want2)
	var firsts := 0
	var waves0: Array = []
	for p in rs.colo_payouts:
		for r in p["rows"]:
			if int(r["seat"]) == 0:
				waves0.append(int(p["wave"]))
				if bool(r["first"]):
					firsts += 1
	check("geen dubbele eerste-clear: host 10 golven, elk 1x first; weggevallen gast alleen golf 1",
			waves0 == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] and firsts == 10 and RulesC.seen_best(s, 0, "easy") == 10
			and RulesC.seen_best(s, 1, "easy") == 1)
	var d := DirectorC.create(_data, "easy", SEED, 2)
	d.start()
	d.set_humans(1)
	var entry: Dictionary = d.order[0] if not d.order.is_empty() else {}
	var hp_mid := d.hp_for(entry, 1000)
	d.begin_wave(2)
	check("spawn-HP: zelfde golf nog met 2 mensen, volgende golf met 1",
			hp_mid == DirectorC.hp_for_entry(_data, entry, 1000, 2) and d.hp_for(entry, 1000) == DirectorC.hp_for_entry(_data, entry, 1000, 1)
			and d.spawn_humans == 1)
	if is_instance_valid(rs):
		rs.free()
	if is_instance_valid(node):
		node.queue_free()
	if is_instance_valid(lob):
		lob.queue_free()
	await get_tree().process_frame
	RunC.stop()
	if GameState.in_mp():
		GameState.exit_mp()


# --- guards -------------------------------------------------------------------------------

func _guards() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var s := _session(2)
	GameState.enter_mp(s, true)
	RunC.start_colo("easy", SEED)
	var arena: Node = SomArenaScript.new()
	arena.coop_sim_host = true
	var mon := Node.new()
	var r: Dictionary = arena._mp_credit_kill(mon, {"drops": []})
	check("guard SomArena._mp_credit_kill: in colo geen kill-EXP/goud, ledger leeg", int(r["exp"]) == 0 and int(r["gold"]) == 0
			and int(MpRunLedgerC.entry(s, 1)["exp"]) == 0)
	RunC.start("easy", SEED)
	var r2: Dictionary = arena._mp_credit_kill(mon, {"drops": []})
	check("guard: in een DLS-run werkt _mp_credit_kill zoals voorheen", int(r2["exp"]) > 0)
	mon.free()
	arena.free()
	RunC.start_colo("easy", SEED)
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	var rs: OnlineRunScene = RunSceneC.new()
	rs.lobby = lob
	rs.room_exit("omhoog", DlsFloorC.ONLINE_SCENE)
	rs.room_exit("uitgang", "")
	check("guard OnlineRunScene.room_exit: in colo geen verdiepingwissel, geen START_GAME, geen run-einde",
			RunC.floor_no == 1 and lob.start_body.is_empty() and not rs.leaving and RunC.is_colo())
	rs.free()
	lob.free()
	RunC.stop()
	GameState.exit_mp()


# --- (1)(2) via de echte relay ------------------------------------------------------------

func _relay_flow() -> void:
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	store.create_slot(0, "Neo", "mage")
	store.create_slot(1, "Old", "archer")
	var host := _lobby("ColoHost")
	check("host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await _wait(func() -> bool: return host.room_code != ""):
		check("kamercode", false)
		return
	var g1 := _lobby("ColoNew")
	g1.profile_store = store
	var g2 := _lobby("ColoOld")
	g2.profile_store = store
	g1.join_relay_v2(_url, host.room_code, _packet(store.get_slot(0)))
	g2.join_relay_v2(_url, host.room_code, _packet(store.get_slot(1)))
	var full := await _wait(func() -> bool:
		return host.player_count() == 3 and g1.phase == LanLobby.Phase.IN and g2.phase == LanLobby.Phase.IN)
	check("relay: host + 2 gasten", full)
	if not full:
		return
	var u2 := str(store.get_slot(1).get("uid", ""))
	# Nagebootste oude build: de host kreeg van deze gast een HELLO zonder caps.
	for row in host.slots:
		if str(row.get("uid", "")) == u2:
			row.erase("caps")
	var g1_has := false
	for row in host.slots:
		if str(row.get("uid", "")) == str(store.get_slot(0).get("uid", "")):
			g1_has = Codec.has_cap(row, Protocol.CAP_COLO)
	check("(1) host-rij van de nieuwe gast heeft caps colo (uit HELLO)", g1_has)
	var g1_view := false
	await _wait(func() -> bool:
		for row in g1.slots:
			if int(row.get("slot", -1)) == 0 and Codec.has_cap(row, "colo"):
				return true
		return false)
	for row in g1.slots:
		if int(row.get("slot", -1)) == 0 and Codec.has_cap(row, "colo"):
			g1_view = true
	check("(1) lobby-row-vlag: de gast ziet caps van de host in de ROSTER", g1_view)
	check("(1) gast zonder capability: colo_capable = false", not host.colo_capable())
	var started_g1 := [false]
	g1.start_game_received.connect(func() -> void: started_g1[0] = true)
	check("(1) host_start_colo geweigerd zolang een gast de capability mist", not host.host_start_colo(Codec.colo_start_body(SEED, "easy")))
	host.host_start_game(Codec.colo_start_body(SEED, "easy"))
	var sent := host.send_colo_state(Codec.colo_state_body(1, "wave", 6, [], 1, false))
	await _frames(30)
	check("(1) START_GAME.colo ook via host_start_game niet verstuurd", not started_g1[0] and host.start_body.is_empty())
	check("(1) COLO_STATE alleen naar de gast MET capability (1 van 2)", sent == 1)
	var got := await _wait(func() -> bool: return not g1.colo_state.is_empty())
	check("(1) nieuwe gast ontvangt COLO_STATE (door read_colo_state)", got and bool(g1.colo_state.get("ok", false)) and int(g1.colo_state["w"]) == 1)
	check("(1) oude gast kreeg niets en blijft verbonden (geen BAD_PACKET)", g2.colo_state.is_empty() and g2.phase == LanLobby.Phase.IN
			and g2.refuse_reason == Protocol.Refuse.NONE)
	check("(1) ongeldige body: send_colo_state verstuurt niets", host.send_colo_state({"w": 0}) == 0)
	# (2) vervalste pakketten rechtstreeks (buiten send_colo_state om) naar de nieuwe gast.
	var p1 := _peer_of(host, str(store.get_slot(0).get("uid", "")))
	var before := g1.colo_state.duplicate(true)
	for bad in [{"w": 11, "ph": "wave", "left": 1, "paid": [], "seals": 0, "boss": 0},
			{"w": 2, "ph": "wave", "left": 1, "paid": [1, 1], "seals": 0, "boss": 0},
			{"w": 2, "ph": "boom", "left": 1, "paid": [], "seals": 0, "boss": 0},
			{"w": 2, "ph": "wave", "left": 1, "paid": [], "seals": 9, "boss": 0, "sp": {"alive": [1], "t": []}}]:
		host._send_to(p1, Protocol.Kind.COLO_STATE, bad, Protocol.VERSION_ONLINE)
	var rejected := await _wait(func() -> bool: return g1.colo_rejected >= 4)
	check("(2) gast: 4 vervalste COLO_STATE geweigerd door read_colo_state", rejected)
	check("(2) gast: laatste geldige state blijft staan, verbinding blijft", g1.colo_state == before and g1.phase == LanLobby.Phase.IN)
	# Host verwerkt geen COLO_STATE van een gast (paid blijft host-autoritatief).
	g1._send_to(Protocol.HOST_PEER_ID, Protocol.Kind.COLO_STATE, Codec.colo_state_body(10, "done", 0, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 7, false), Protocol.VERSION_ONLINE)
	await _frames(30)
	check("(4) host negeert COLO_STATE van een gast (geen state, gast blijft)", host.colo_state.is_empty() and host.player_count() == 3)
	# Oude gast weg: nu wel.
	g2.leave_session()
	var two := await _wait(func() -> bool: return host.player_count() == 2)
	check("oude gast vertrekt", two)
	check("(1) alle gasten capabel: colo_capable = true", host.colo_capable())
	check("(1) host_start_colo verstuurt START_GAME met colo", host.host_start_colo(Codec.colo_start_body(SEED, "easy")))
	var st := await _wait(func() -> bool: return started_g1[0])
	check("(1) gast krijgt START_GAME met colo=1 (read_colo_start)", st and bool(Codec.read_colo_start(g1.start_body)["colo"]))
	# Host verlaat het circuit: de run is voorbij voor iedereen (SESSION_END naar de gast).
	var ended: Array = []
	g1.session_ended.connect(func(why: String) -> void: ended.append(why))
	RunC.start_colo("easy", SEED)
	var hrs: OnlineRunScene = RunSceneC.new()
	hrs.lobby = host
	hrs.colo = DirectorC.create(_data, "easy", SEED, DirectorC.count_humans(host.slots))
	hrs.colo.start()
	hrs.leave()
	var got_end := await _wait(func() -> bool: return not ended.is_empty())
	check("host-leave: run voorbij (host verlaat de run, colo-kind gestopt)", hrs.leaving and not RunC.is_colo())
	check("host-leave: gast krijgt SESSION_END (run eindigt voor iedereen)", got_end and Protocol.session_end_is_soft(str(ended[0])))
	hrs.free()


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


func _wis_online() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var namen: Array[String] = []
	dir.list_dir_begin()
	var naam := dir.get_next()
	while naam != "":
		if naam.begins_with("online_profile"):
			namen.append(naam)
		naam = dir.get_next()
	dir.list_dir_end()
	for n in namen:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://%s" % n))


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

extends Node
## MP AI-stoelen (BUG_mp_ai_stoelen.md). Runner-only:  godot --path . -- --mpaiseattest
## (a) role_of met echte MP-sessie-stoelen: lobby-rijen via de relay (character_id = AvatarBlob.base_hero(class)),
##     lege stoelen door assign gevuld, weggevallen gast wordt AI.
## (b) anker zolang een mens leeft: ongewijzigd (dichtstbijzijnde levende mens).
## (c) alle mensen neer: anker = dichtstbijzijnde levende AI-stoel, AI ziet de vijand en valt aan.
## (d) solo (seat_controller == null): anker blijft player.position / from.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const SeatCtrl := preload("res://scripts/coop/seat_controller.gd")
const AvatarBlobC := preload("res://scripts/net/avatar_blob.gd")
const MapMonsterC := preload("res://scripts/dungeon/map_monster.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")

const STEP := 8.0
const RELAY_DIR := "res://relay"
const SEED := 20261218
const BASE_HEROES: Array[String] = ["dennis", "lotte", "noor", "kael", "orion"]
const HOST_PROFILE := {"uid": "a15ea701", "name": "Mira", "class": "warrior", "look": {
	"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
	"bottom": 0, "bottom_color": 2, "head": 0, "class": "warrior"}}

var failures := 0
var passes := 0
var _mon_n := 0
var _relay_pid := 0
var _port := 0
var _url := ""
var _nodes: Array[Node] = []


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


class _Body:
	extends CharacterBody2D
	var facing := Vector2i.RIGHT
	var analog_speed := 0.0
	var sprite: Sprite2D = null

	func set_analog(_fn: Callable, _speed: float) -> void:
		pass


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func wait_until(pred: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if pred.call():
			return true
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		left -= float(Time.get_ticks_msec() - before) / 1000.0
	return pred.call()


func _run() -> void:
	print("=== mp_ai_seat_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	SomSignatureData.force_active = true
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	if await _start_relay():
		await _a_role_of_real_session()
	else:
		check("(a) relay beschikbaar", false)
	_stop_relay()
	_b_anchor_human_alive()
	_c_anchor_all_humans_down()
	_d_solo_unchanged()
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


# --- opzet -------------------------------------------------------------------------------

func _enter_mp(classes: Array) -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in classes.size():
		var cls := str(classes[i])
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": 5, "eq": MpClassDataC.starter_gear(cls)})
		s.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(s, true)


func _arena(roster: Array, local_slot: int) -> Dictionary:
	var room := _Room.new()
	room.name = "AiSeatRoom"
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena := SomArena.new()
	arena.room = room
	arena.player = player
	add_child(arena)
	arena.set_process(false)
	arena.seed_rng(SEED)
	var sess := Session.new()
	sess.is_host = true
	add_child(sess)
	sess.set_process(false)
	arena.setup_coop(sess, roster, local_slot)
	return {"arena": arena, "session": sess, "room": room, "player": player}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _enemy(arena: SomArena, at: Vector2) -> Node:
	_mon_n += 1
	var hp := 5000
	var m := MapMonsterC.new()
	m.size = Vector2i.ONE
	m.facing = Vector2i.LEFT
	m.position = at
	m.tile = Vector2i(int(at.x / 16), int(at.y / 16))
	m.monster_id = "mon%03d" % _mon_n
	m.enemy_id = "dummy"
	m.moves = false
	m.room = arena.room
	var e := {"hp": hp, "max_hp": hp, "atk": 5, "def": 2, "flash": 0.0, "tele": 0.0, "cd": 999.0, "chase": 999.0,
		"hitstop": 0, "target": "", "exp": 0, "gold": 0, "drops": [], "pose": "idle", "pose_col": 0,
		"data": {"max_hp": hp, "def": 2, "unique": false, "name": "Dummy"}}
	SomStagger.init_entry(e)
	arena.enemies[m] = e
	arena._rebuild_enemy_order()
	return m


func _set_hp(arena: SomArena, slot: int, hp: int) -> void:
	var sc = arena.seat_controller
	sc.set_hp_mp(slot, hp, sc.mp_of(slot))
	var h: Dictionary = arena.member(str(sc.hero_of(slot)))
	if not h.is_empty():
		h["hp"] = hp


func _lobby_roster(classes: Array, ctrls: Array) -> Array:
	# Zelfde vorm als lan_lobby.gd (v2): character_id = AvatarBlob.base_hero(class).
	var out: Array = []
	for i in classes.size():
		var cls := str(classes[i])
		out.append({"slot": i, "seat": i, "uid": "a15ea7%02d" % i if str(ctrls[i]) != "ai" else "",
			"character_id": AvatarBlobC.base_hero(cls), "class": cls, "controller": str(ctrls[i]),
			"wire_controller": str(ctrls[i]), "room_code": "KAMER", "x": 64.0 + 24.0 * i, "y": 80.0})
	return out


# --- (a) role_of in een echte MP-sessie ---------------------------------------------------

func _a_role_of_real_session() -> void:
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	check("(a) gastprofiel (archer) aangemaakt", bool(store.create_slot(0, "Dex", "archer").get("ok", false)))
	var host: LanLobby = _lobby("AiSeatHost")
	check("(a) host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await wait_until(func() -> bool: return host.room_code != "", STEP):
		check("(a) kamercode", false)
		return
	var g1: LanLobby = _lobby("AiSeatGuest")
	g1.profile_store = store
	var slot: Dictionary = store.get_slot(0)
	var look: Dictionary = (slot.get("look", {}) as Dictionary).duplicate() if slot.get("look", {}) is Dictionary else {}
	look["class"] = str(slot.get("class", ""))
	g1.join_relay_v2(_url, host.room_code, {"uid": str(slot.get("uid", "")), "name": str(slot.get("name", "")),
		"class": str(slot.get("class", "")), "look": look})
	var full := await wait_until(func() -> bool:
		return host.player_count() == 2 and g1.phase == LanLobby.Phase.IN, STEP)
	check("(a) host + 1 gast via de relay", full)
	if not full:
		return
	var lobby_ok := host.slots.size() == 2
	for row in host.slots:
		var r: Dictionary = row
		lobby_ok = lobby_ok and str(r.get("character_id", "")) == AvatarBlobC.base_hero(str(r.get("class", "")))
	check("(a) lobby-rijen: character_id = AvatarBlob.base_hero(class)", lobby_ok)

	_enter_mp(["warrior", "archer", "mage", "priest"])
	var roster: Array = []
	for row in host.slots:
		roster.append((row as Dictionary).duplicate())
	var pack := _arena(roster, host.local_slot)
	var arena: SomArena = pack["arena"]
	var sc = arena.seat_controller
	check("(a) MP-stoelen live, seat_controller aanwezig", arena.mp_seats_live() and sc != null)
	if sc == null:
		_drop(pack)
		return
	check("(a) stoel 0 local (dennis), stoel 1 remote (orion), 2 en 3 AI",
		sc.controller_of(0) == SeatCtrl.CTRL_LOCAL and sc.hero_of(0) == "dennis"
		and sc.controller_of(1) == SeatCtrl.CTRL_REMOTE and sc.hero_of(1) == "orion"
		and sc.ai_slots() == [2, 3])
	var ids_ok := true
	var roles_ok := true
	var detail := ""
	for s in sc.ai_slots():
		var body = arena._ai_bodies.get(s, null)
		var hid := str(body.hero_id) if body != null else ""
		detail += " %d:%s/%s" % [s, hid, SeatCtrl.role_of(hid)]
		ids_ok = ids_ok and body != null and BASE_HEROES.has(hid) and hid == str(sc.hero_of(s))
		roles_ok = roles_ok and SeatCtrl.role_of(hid) != ""
	check("(a) AI-lichamen hebben een basisheld-id (geen mp_sN):%s" % detail, ids_ok)
	check("(a) SeatController.role_of(hero_id) != \"\" voor elke AI-stoel", roles_ok)
	check("(a) mp_sN is alleen het id van de MP-held, niet van de stoel",
		str(GameState.mp.seat_hero(2).get("id", "")) == "mp_s2" and str(sc.hero_of(2)) != "mp_s2")

	# AI-stoelen vallen aan: vijand dicht bij het anker (levende host).
	var host_pos: Vector2 = (pack["player"] as Node2D).position
	for s in sc.ai_slots():
		(arena._ai_bodies[s] as Node2D).position = host_pos + Vector2(20, 0)
		(arena._ai_bodies[s]).charge = 1.0
	_enemy(arena, host_pos + Vector2(30, 0))
	var intents := _intents(arena)
	var attacks := 0
	for s in intents.keys():
		if str(intents[s]) == "attack" or str(intents[s]) == "combo" or str(intents[s]) == "damage_spell":
			attacks += 1
	check("(a) met een vijand bij het anker valt minstens één AI-stoel aan: %s" % str(intents), attacks >= 1)

	# Weggevallen gast wordt AI en houdt zijn basisheld-id.
	check("(a) gast valt weg -> stoel 1 wordt AI", sc.guest_lost(1, "left"))
	arena._sync_seat_visuals()
	var b1 = arena._ai_bodies.get(1, null)
	check("(a) overgenomen gast-stoel: AI-lichaam met basisheld-id en rol != \"\"",
		sc.controller_of(1) == SeatCtrl.CTRL_AI and b1 != null and BASE_HEROES.has(str(b1.hero_id))
		and SeatCtrl.role_of(str(b1.hero_id)) != "")
	_drop(pack)


func _intents(arena: SomArena) -> Dictionary:
	var out := {}
	for inp in arena._ai_virtual_inputs(1.0 / 60.0):
		out[int((inp as Dictionary).get("slot", -1))] = str((inp as Dictionary).get("intent", ""))
	return out


# --- (b) anker zolang een mens leeft -------------------------------------------------------

func _b_anchor_human_alive() -> void:
	_enter_mp(["warrior", "archer", "mage", "priest"])
	var pack := _arena(_lobby_roster(["warrior", "archer", "mage", "priest"], ["local", "remote", "ai", "ai"]), 0)
	var arena: SomArena = pack["arena"]
	var sc = arena.seat_controller
	var player: Node2D = pack["player"]
	player.position = Vector2(0, 80)
	var remote: Node2D = arena._coop_body(1)
	check("(b) remote avatar bestaat, AI-stoelen 2 en 3", remote != null and sc.ai_slots() == [2, 3])
	if remote == null:
		_drop(pack)
		return
	remote.position = Vector2(300, 80)
	var ai2: Node2D = arena._ai_bodies[2]
	var ai3: Node2D = arena._ai_bodies[3]
	ai2.position = Vector2(280, 80)
	ai3.position = Vector2(20, 80)
	var near: Vector2 = arena.nearest_living_player_pos(ai2.position)
	check("(b) host + gast leven: anker = dichtstbijzijnde levende mens (gast)", near.distance_to(remote.position) < 1.0)
	_set_hp(arena, 1, 0)
	var back: Vector2 = arena.nearest_living_player_pos(ai2.position)
	check("(b) gast neer, host leeft: anker = host (niet de AI-stoel ernaast)", back.distance_to(player.position) < 1.0)
	_set_hp(arena, 1, sc.max_hp_of(1))
	_set_hp(arena, 0, 0)
	var to_guest: Vector2 = arena.nearest_living_player_pos(ai3.position)
	check("(b) host neer, gast leeft: anker = gast", to_guest.distance_to(remote.position) < 1.0)
	_drop(pack)


# --- (c) alle mensen neer -----------------------------------------------------------------

func _c_anchor_all_humans_down() -> void:
	_enter_mp(["warrior", "archer", "mage", "priest"])
	var pack := _arena(_lobby_roster(["warrior", "archer", "mage", "priest"], ["local", "remote", "ai", "ai"]), 0)
	var arena: SomArena = pack["arena"]
	var sc = arena.seat_controller
	var player: Node2D = pack["player"]
	player.position = Vector2(0, 80)
	var remote: Node2D = arena._coop_body(1)
	if remote != null:
		remote.position = Vector2(10, 80)
	var ai2: Node2D = arena._ai_bodies[2]
	var ai3: Node2D = arena._ai_bodies[3]
	ai2.position = Vector2(300, 80)
	ai3.position = Vector2(330, 80)
	# Vijand binnen 72 px van AI-stoel 2, ver van het gevallen speler-lichaam.
	_enemy(arena, Vector2(320, 80))
	_set_hp(arena, 0, 0)
	_set_hp(arena, 1, 0)
	var anchor: Vector2 = arena.nearest_living_player_pos(ai2.position)
	check("(c) alle mensen neer: anker = dichtstbijzijnde levende AI-stoel (ai2 zelf), niet player.position",
		anchor.distance_to(ai2.position) < 1.0 and anchor.distance_to(player.position) > 72.0)
	var anchor3: Vector2 = arena.nearest_living_player_pos(ai3.position)
	check("(c) anker voor ai3 = dichtstbijzijnde levende AI-stoel (ai3 zelf)", anchor3.distance_to(ai3.position) < 1.0)
	var senses: Dictionary = arena._ai_senses(ai2, 2)
	check("(c) _ai_senses(ai2): has_enemy == true", bool(senses.get("has_enemy", false)))
	(ai2).charge = 1.0
	(ai3).charge = 1.0
	var inp: Dictionary = (ai2).coop_virtual_input(senses, arena.rng)
	var intent := str(inp.get("intent", ""))
	check("(c) ai2 valt aan (intent %s)" % intent, intent == "attack" or intent == "combo" or intent == "damage_spell")
	# ai2 neer: anker schuift naar de levende ai3.
	_set_hp(arena, 2, 0)
	var anchor_b: Vector2 = arena.nearest_living_player_pos(Vector2(290, 80))
	check("(c) ai2 ook neer: anker = levende ai3", anchor_b.distance_to(ai3.position) < 1.0)
	# Iedereen neer: terug naar player.position, geen crash.
	_set_hp(arena, 3, 0)
	var anchor_c: Vector2 = arena.nearest_living_player_pos(Vector2(290, 80))
	check("(c) alle AI-stoelen ook neer: anker blijft player.position", anchor_c.distance_to(player.position) < 1.0)
	_drop(pack)


# --- (d) solo -----------------------------------------------------------------------------

func _d_solo_unchanged() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var room := _Room.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena := SomArena.new()
	arena.room = room
	arena.player = player
	add_child(arena)
	arena.set_process(false)
	check("(d) solo: geen seat_controller", arena.seat_controller == null)
	check("(d) solo: anker = player.position", arena.nearest_living_player_pos(Vector2(500, 500)).distance_to(player.position) < 0.001)
	arena.player = null
	check("(d) solo zonder speler: anker = from", arena.nearest_living_player_pos(Vector2(500, 500)).distance_to(Vector2(500, 500)) < 0.001)
	check("(d) solo: _ai_virtual_inputs leeg", arena._ai_virtual_inputs(1.0 / 60.0).is_empty())
	for n in [arena, room]:
		remove_child(n)
		n.free()


# --- relay (zoals live_seat_loot_tests) ---------------------------------------------------

func _lobby(node_name: String) -> LanLobby:
	var lobby := Lobby.new()
	lobby.name = node_name
	add_child(lobby)
	_nodes.append(lobby)
	return lobby


func _start_relay() -> bool:
	var dir := ProjectSettings.globalize_path(RELAY_DIR)
	var out: Array = []
	var node_ok := OS.execute("node", ["--version"], out) == 0
	check("(a) node gevonden", node_ok)
	if not node_ok:
		return false
	if not DirAccess.dir_exists_absolute(dir.path_join("node_modules/ws")):
		var npm_out: Array = []
		var code := OS.execute("npm", ["ci", "--prefix", dir, "--no-audit", "--no-fund", "--silent"], npm_out, true)
		check("(a) npm ci in relay/", code == 0)
		if code != 0:
			return false
	_port = _free_port()
	check("(a) vrije poort", _port > 0)
	if _port == 0:
		return false
	OS.set_environment("RELAY_QUIET", "1")
	_relay_pid = OS.create_process("node", [dir.path_join("server.js"), "--port=%d" % _port])
	check("(a) relay-proces gestart", _relay_pid > 0)
	if _relay_pid <= 0:
		return false
	_url = "ws://127.0.0.1:%d" % _port
	var up := await wait_until(_relay_accepts_tcp, 10.0)
	check("(a) relay luistert", up)
	return up


func _free_port() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6417
	for i in 40:
		var port := rng.randi_range(50000, 58000)
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			return port
	return 0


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

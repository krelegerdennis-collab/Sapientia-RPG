extends Node
## Co-op: kijkrichting van een remote CoopAvatar-stoel (host-sim, slagrichting, gast-decode). Runner-only:
##   godot --path . -- --coopavatarfacingtest
## Achtergrond (statische lezing van som_arena.gd @64024a77): _apply_coop_input zet facing alleen `if body == player`,
## dus een CoopAvatar op de host houdt zijn start-facing (DOWN); _swing_facing leest n.facing, dus remote melee-stoelen
## slaan altijd omlaag. Ook mapt apply_coop_snapshot face-bits 1 (omhoog) en 3 (omlaag) beide op DOWN.
## Deze suite meet dat: (a) host-avatar-facing volgt de stick, (b) de slag-FX staat aan de kant van de stick,
## (c) de gast leest omhoog/omlaag/links/rechts terug. Bestaande suites worden niet gewijzigd.

const SomArena := preload("res://scripts/som/som_arena.gd")
const OnlineHalC := preload("res://scripts/coop/online_hal.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const MockRoom := preload("res://scripts/tests/perfect_dodge_mock_room.gd")
const CombatSimC := preload("res://scripts/som/combat_sim.gd")

const DT := CombatSimC.TICK_DT
const DIRS := {"omhoog": Vector2i.UP, "omlaag": Vector2i.DOWN, "links": Vector2i.LEFT, "rechts": Vector2i.RIGHT}

var failures := 0
var passes := 0


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


class _Body:
	extends CharacterBody2D
	var facing := Vector2i.RIGHT
	var analog_speed := 0.0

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


func _run() -> void:
	print("=== coop_avatar_facing_tests ===")
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	_host_facing_tests()
	_swing_direction_tests()
	_guest_decode_tests()
	_wire_roundtrip_tests()
	_player_unchanged_tests()
	_online_hal_roundtrip_tests()
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


## Arena met stoel 0 (lokaal) en stoel 1 (remote, krijgt een CoopAvatar). host=false = gast-arena (kijkt vanuit stoel 0).
func _boot(host: bool) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in 2:
		var h := BuilderC.build_hero(i, "warrior", "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear("warrior")})
		s.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(s, true)
	var room := _Room.new()
	room.name = "FacingRoom"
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
	arena.seed_rng(20261204)
	var sess := Session.new()
	sess.is_host = host
	add_child(sess)
	sess.set_process(false)
	var roster: Array = []
	for i in 2:
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": "dennis", "controller": "local" if i == 0 else "remote",
				"room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, 0)
	var av: Node2D = arena._coop_body(1)
	if av != null:
		av.position = Vector2(200, 200)
	return {"arena": arena, "session": sess, "room": room, "player": player}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _inp(slot: int, stick: Vector2, buttons := 0) -> Dictionary:
	return {"slot": slot, "stick": stick, "buttons": buttons, "lock_idx": -1}


func _idle_until_free(arena: SomArena, slot: int) -> void:
	for _i in 600:
		if float(arena._coop_swing_lock.get(slot, 0.0)) <= 0.0 and float(arena._coop_attack_cd.get(slot, 0.0)) <= 0.0:
			return
		arena.coop_host_step([_inp(0, Vector2.ZERO), _inp(slot, Vector2.ZERO)], DT)


# (a) ---------------------------------------------------------------------------------------------


func _host_facing_tests() -> void:
	var pack := _boot(true)
	var arena: SomArena = pack["arena"]
	var av: Node2D = arena._coop_body(1)
	check("opbouw: stoel 1 is een remote CoopAvatar (geen speler-body)", av != null and av is CoopAvatar and av != arena.player)
	check("opbouw: host-sim aan", arena.coop_sim_host)
	if av == null:
		_drop(pack)
		return
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		# eerst naar de tegenovergestelde kant, zodat de start-facing nooit al goed is
		arena.coop_host_step([_inp(0, Vector2.ZERO), _inp(1, Vector2(-d.x, -d.y))], DT)
		arena.coop_host_step([_inp(0, Vector2.ZERO), _inp(1, Vector2(d.x, d.y))], DT)
		check("(a) host: CoopAvatar-facing volgt stick %s (%s)" % [name, str(av.facing)], av.facing == d)
	_drop(pack)


# (b) ---------------------------------------------------------------------------------------------


## Slag-FX (SomFx.slash, z_index 20) wordt op body + BODY_Y + facing*offset gezet met rotation = facing.angle().
func _slash_nodes(objs: Node) -> Array:
	var out: Array = []
	for c in objs.get_children():
		if c is Node2D and (c as Node2D).z_index == 20:
			out.append(c)
	return out


func _swing_direction_tests() -> void:
	var pack := _boot(true)
	var arena: SomArena = pack["arena"]
	var objs: Node = arena.room.get_node("Objects")
	var av: Node2D = arena._coop_body(1)
	if av == null:
		check("(b) opbouw", false)
		_drop(pack)
		return
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		_idle_until_free(arena, 1)
		var before := _slash_nodes(objs).size()
		var hid := str(arena._coop_slots[1])
		# stoel loopt één tick in die richting en slaat in dezelfde input (zoals een echte touch-aanval onderweg)
		arena.coop_host_step([_inp(0, Vector2.ZERO), _inp(1, Vector2(d.x, d.y), Codec.BTN_ATTACK)], DT)
		# Na #659 (#596 attack-anim) landt de slag pas op het hit-frame; tik door tot de FX er is.
		for _t in 90:
			if _slash_nodes(objs).size() > before:
				break
			arena.coop_host_step([_inp(0, Vector2.ZERO), _inp(1, Vector2(d.x, d.y))], DT)
		var nodes := _slash_nodes(objs)
		var made := nodes.size() > before
		check("(b) %s: slag gestart (FX aangemaakt)" % name, made)
		if not made:
			continue
		var fx: Node2D = nodes[nodes.size() - 1]
		var rel: Vector2 = fx.position - (av.position + Vector2(0, SomData.BODY_Y))
		var got := Vector2i(roundi(rel.normalized().x), roundi(rel.normalized().y))
		check("(b) %s: slag-FX ligt aan de stick-kant (rel %s, verwacht %s)" % [name, str(rel), str(d)], got == d)
		check("(b) %s: _swing_facing van de avatar == stick-richting (%s)" % [name, str(arena._swing_facing(hid, av))], arena._swing_facing(hid, av) == d)
	_drop(pack)


# (c) ---------------------------------------------------------------------------------------------


func _guest_row(slot: int, face_bits: int) -> Dictionary:
	return {"slot": slot, "x": 200, "y": 200, "face": face_bits, "frame": 0, "hp": 50, "mp": 10, "flags": 0}


## Gast-decode in isolatie: de bits die de host-encoder voor elke richting schrijft, komen op de gast weer als dezelfde richting uit.
func _guest_decode_tests() -> void:
	var pack := _boot(false)
	var arena: SomArena = pack["arena"]
	var av: Node2D = arena._coop_body(1)
	check("(c) opbouw: gast-arena, stoel 1 is CoopAvatar", not arena.coop_sim_host and av is CoopAvatar)
	if not (av is CoopAvatar):
		_drop(pack)
		return
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		var bits: int = SomArena._coop_face_bits(d)
		arena.apply_coop_snapshot({"players": [_guest_row(1, bits)]})
		check("(c) gast decodeert %s (bits %d -> %s)" % [name, bits, str(av.facing)], av.facing == d)
	_drop(pack)


## Hele draad: host-encode (avatar-facing direct gezet, dus los van (a)) -> pack -> unpack -> gast-apply.
func _wire_roundtrip_tests() -> void:
	var host_pack := _boot(true)
	var host: SomArena = host_pack["arena"]
	var hav: Node2D = host._coop_body(1)
	var guest_pack := _boot(false)
	var guest: SomArena = guest_pack["arena"]
	var gav: Node2D = guest._coop_body(1)
	if hav == null or not (gav is CoopAvatar):
		check("draad: opbouw", false)
		_drop(host_pack)
		_drop(guest_pack)
		return
	var tick := 1
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		hav.facing = d
		var snap := Codec.unpack_snapshot(host.coop_encode_snapshot(tick))
		tick += 1
		guest.apply_coop_snapshot(snap)
		check("draad: host-avatar %s -> gast-avatar %s" % [name, str(gav.facing)], gav.facing == d)
	_drop(host_pack)
	_drop(guest_pack)


## Solo/lokale speler: de facing van de speler-body (stoel 0) blijft de bestaande regel (SomMove.facing_for).
func _player_unchanged_tests() -> void:
	var pack := _boot(true)
	var arena: SomArena = pack["arena"]
	var p: Node2D = arena._coop_body(0)
	check("speler: stoel 0 is de player-body", p == arena.player)
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		arena.coop_host_step([_inp(0, Vector2(d.x, d.y)), _inp(1, Vector2.ZERO)], DT)
		check("speler: facing volgt stick %s" % name, p.facing == d)
	_drop(pack)


## FACE_VEC / _face_bits in de warper-hal (online_hal.gd): encode alle 4 richtingen, decode, ronde rit.
## Los van som_arena: de hal heeft een eigen tabel (0=links, 1=omhoog, 2=rechts, 3=omlaag).
func _online_hal_roundtrip_tests() -> void:
	var host := OnlineHalC.new()
	host.auto_lobby = false
	var guest := OnlineHalC.new()
	guest.auto_lobby = false
	var hav := CoopAvatar.new()
	hav.setup(0, "dennis", null)
	hav.position = Vector2(136, 152)
	host.add_child(hav)
	host._bodies[0] = hav
	var gav := CoopAvatar.new()
	gav.setup(0, "dennis", null)
	guest.add_child(gav)
	guest._bodies[0] = gav
	check("hal: FACE_VEC is [links, omhoog, rechts, omlaag]",
			OnlineHalC.FACE_VEC == [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN])
	var tick := 1
	for name in DIRS.keys():
		var d: Vector2i = DIRS[name]
		var dir := Vector2(d)
		var bits_dir: int = host._face_bits(dir)
		var bits_face: int = host._face_bits_of(d)
		check("hal: _face_bits(%s) == _face_bits_of(%s) (%d)" % [name, name, bits_dir], bits_dir == bits_face)
		check("hal: FACE_VEC[_face_bits(%s)] == %s" % [name, name], OnlineHalC.FACE_VEC[bits_dir] == d)
		hav.facing = d
		var snap := Codec.unpack_snapshot(host.coop_encode_snapshot(tick))
		tick += 1
		var rows: Array = snap.get("players", [])
		check("hal-draad: snapshot heeft stoel 0 voor %s" % name, rows.size() == 1)
		if rows.is_empty():
			continue
		check("hal-draad: geëncodeerde face-bits voor %s zijn %d" % [name, bits_face], int(rows[0].get("face", -1)) == bits_face)
		guest.apply_coop_snapshot(snap)
		check("hal-draad: host %s -> gast %s" % [name, str(gav.facing)], gav.facing == d)
	host.free()
	guest.free()

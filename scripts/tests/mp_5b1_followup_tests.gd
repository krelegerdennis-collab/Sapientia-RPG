extends Node
## 5b-1b follow-up: Bulwark-aggro-range (112 px) en S-4 persistente host-wachtrij.
## Runner-only (geen tests.yml-rij). 14 checks, los van de bestaande suites.
## godot --path . -- --mp5b1followuptest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const RulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const MapMonsterC := preload("res://scripts/dungeon/map_monster.gd")
const RewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const ProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")

const UID_HOST := "aa11bb22"
const SEED := 20261020

var failures := 0
var passes := 0
var _mon_n := 0
var _saved_progress: PackedByteArray = PackedByteArray()
var _had_progress := false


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
	SomSignatureData.force_active = true
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	_bulwark_tests()
	_pending_queue()
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


func _boot(classes: Array, levels: Array, ctrls: Array) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in classes.size():
		var cls := str(classes[i])
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": int(levels[i]), "eq": MpClassDataC.starter_gear(cls)})
		s.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(s, true)
	var room := _Room.new()
	room.name = "FollowRoom"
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
	var roster: Array = []
	for i in classes.size():
		roster.append({"slot": i, "uid": "u%d" % i if str(ctrls[i]) != "ai" else "", "hero_id": MpClassDataC.base_hero(str(classes[i])),
				"controller": str(ctrls[i]), "room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, 0)
	for i in classes.size():
		var b: Node2D = arena._coop_body(i)
		if b != null:
			b.position = Vector2(64 + 24 * i, 80)
			if "facing" in b:
				b.facing = Vector2i.RIGHT
	return {"arena": arena, "session": sess, "room": room, "player": player}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _enemy(arena: SomArena, at: Vector2, hp := 5000) -> Node:
	_mon_n += 1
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


func _st(arena: SomArena, slot: int) -> Dictionary:
	return arena._mp_st(slot)


func _pos(arena: SomArena, slot: int, p: Vector2) -> void:
	arena._coop_body(slot).position = p - Vector2(0, SomData.BODY_Y)


func _bulwark_tests() -> void:
	var pack := _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "remote"])
	var arena: SomArena = pack["arena"]
	var m := _enemy(arena, Vector2(300, 300))
	_pos(arena, 0, Vector2(320, 300))      # 20 px, geen Bulwark
	_pos(arena, 1, Vector2(400, 300))      # 100 px (warrior) — bestaande O-10-afstand, blijft groen in --mpclassskilltest
	_st(arena, 1)["bulwark"] = 100
	check("O-10: BULWARK_RANGE_PX == CHASE_RANGE × 16 == 112", RulesC.BULWARK_RANGE_PX == 112
			and RulesC.BULWARK_RANGE_PX == SomData.CHASE_RANGE * 16)
	_pos(arena, 1, Vector2(411, 300))      # 111 px
	check("O-10: Bulwark op 111 px trekt (range 112)", arena._target_for(m) == str(arena._coop_slots[1]))
	_pos(arena, 1, Vector2(413, 300))      # 113 px
	check("O-10: Bulwark op 113 px trekt niet (valt terug op dichtstbijzijnde stoel 0)",
			arena._target_for(m) == str(arena._coop_slots[0]))
	check("O-10: ×0,7-buff geldt ook buiten de aggro-range",
			is_equal_approx(arena._mp_bulwark_mult(str(arena._coop_slots[1])), 0.7))
	m.free()
	_drop(pack)


func _backup_progress() -> void:
	_had_progress = FileAccess.file_exists(ProgressC.PATH)
	if _had_progress:
		_saved_progress = FileAccess.get_file_as_bytes(ProgressC.PATH)
	MpStoreC._verwijder(ProgressC.PATH)


func _restore_progress() -> void:
	MpStoreC._verwijder(ProgressC.PATH)
	if _had_progress:
		MpStoreC._schrijf_bytes(ProgressC.PATH, _saved_progress)


func _mp(mode: String, f: int, exp: int, gold: int, items := {}, lv := 1, wave := 0) -> Dictionary:
	return RewardRulesC.read_mp({"mode": mode, "floor": f, "exp": exp, "gold": gold, "items": items, "level": lv, "colo_wave": wave})


func _pending_queue() -> void:
	_backup_progress()
	var RunScene: GDScript = load("res://scripts/online/online_run_scene.gd")
	var path := MpStoreC.PENDING_PATH
	var had := FileAccess.file_exists(path)
	var saved := FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	MpStoreC._verwijder(path)
	MpStoreC._verwijder(path + ".tmp")
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	var bundle := _mp("easy", 1, 10, 25)
	var fail := func(_uid: String, _mpv: Dictionary, _key: String) -> Dictionary:
		return {"status": ProgressC.STATUS_SAVE_FAILED, "record": {}}
	var st: String = RunScene.mp_apply_local(RunScene.mp_local_pending, UID_HOST, bundle, "pend-k1", fail)
	check("S-4: save_failed blijft in de statische wachtrij", st == ProgressC.STATUS_SAVE_FAILED
			and RunScene.mp_local_pending.size() == 1 and str(RunScene.mp_local_pending[0]["key"]) == "pend-k1")
	check("S-4: wachtrij atomisch naar disk (pending_rewards.json)", FileAccess.file_exists(path)
			and not FileAccess.file_exists(path + ".tmp"))
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check("S-4: bestand heeft version 1 en dezelfde grant_key", disk is Dictionary
			and int((disk as Dictionary).get("version", 0)) == 1
			and ((disk as Dictionary).get("pending", []) as Array).size() == 1
			and str(((disk as Dictionary)["pending"] as Array)[0]["key"]) == "pend-k1")
	# App-kill: geheugen leeg, opnieuw laden.
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	RunScene.mp_restore_pending(true)
	check("S-4: na herladen dezelfde grant_key in de wachtrij", RunScene.mp_local_pending.size() == 1
			and str(RunScene.mp_local_pending[0]["key"]) == "pend-k1"
			and str(RunScene.mp_local_pending[0]["uid"]) == UID_HOST)
	var applied: Array = []
	var real := func(uid: String, mpv: Dictionary, key: String) -> Dictionary:
		applied.append(key)
		return ProgressC.apply(uid, mpv, key)
	var left: int = RunScene.mp_retry_local(RunScene.mp_local_pending, real)
	check("S-4: retry past toe met dezelfde grant_key, wachtrij leeg", left == 0
			and RunScene.mp_local_pending.is_empty() and applied == ["pend-k1"]
			and int(ProgressC.record(UID_HOST)["gold"]) == 25)
	var again: Dictionary = ProgressC.apply(UID_HOST, bundle, "pend-k1")
	check("S-4: dezelfde grant_key is duplicate (geen tweede grant)", str(again["status"]) == "duplicate"
			and int(ProgressC.record(UID_HOST)["gold"]) == 25)
	check("S-4: na succes is het bestand weg", not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"))
	# Corrupt bestand: log + negeren, geen crash.
	MpStoreC._schrijf_tekst(path, "{kapot")
	var q: Array = [{"uid": "x", "mp": {}, "key": "old"}]
	RunScene.mp_load_pending(q)
	check("S-4: corrupt bestand crasht niet, wachtrij leeg", q.is_empty())
	MpStoreC._verwijder(path)
	q = [{"uid": "x", "mp": {}, "key": "old"}]
	RunScene.mp_load_pending(q)
	check("S-4: ontbrekend bestand = lege wachtrij", q.is_empty())
	check("S-4: MpStore laat pending_rewards.json toe", MpStoreC.pad_toegestaan(path)
			and MpStoreC.pad_toegestaan(path + ".tmp") and not MpStoreC.pad_toegestaan("user://pending_rewards.json"))
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	MpStoreC._verwijder(path)
	MpStoreC._verwijder(path + ".tmp")
	if had:
		MpStoreC._schrijf_bytes(path, saved)
	_restore_progress()

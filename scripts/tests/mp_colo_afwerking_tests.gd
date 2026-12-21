extends Node
## P5c PR 1+2: Colosseum-data (baas-HP per circuit, tint), spawn-HP/tint, colo-schade-factor
## en zegels Control/Tank (host telt). Runner-only:  godot --path . -- --mpcoloafwerkingtest
## status blijft "stub". Solo, DLS en Classic houden het oude schade-pad.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const DataC := preload("res://scripts/mp/mp_colo_data.gd")
const RulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const DirectorC := preload("res://scripts/online/mp_colo_director.gd")
const ColoFloorC := preload("res://scripts/online/online_colo_floor.gd")
const RunC := preload("res://scripts/online/online_dls_run.gd")
const DlsFloorC := preload("res://scripts/online/online_dls_floor.gd")
const RunSceneC := preload("res://scripts/online/online_run_scene.gd")
const SomDataC := preload("res://scripts/data/som_data.gd")
const SomArenaScript := preload("res://scripts/som/som_arena.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomStaggerDataC := preload("res://scripts/data/som_stagger_data.gd")
const TelegraphAttackC := preload("res://scripts/som/telegraph_attack.gd")
const TelegraphStateC := preload("res://scripts/som/telegraph_state.gd")
const ThreatTableC := preload("res://scripts/som/threat_table.gd")
const LobbyC := preload("res://scripts/net/lan_lobby.gd")
const SessionC := preload("res://scripts/net/action_coop_session.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")

const SEED := 424242
const HOUND_HP := {"easy": 20100, "normal": 46400, "hard": 65200}
const REDACTOR_HP := {"easy": 34600, "normal": 86300, "hard": 156600}
const HOUND_TINT := "#FFB070"
const REDACTOR_TINT := "#B866FF"

var failures := 0
var passes := 0
var _data: Dictionary = {}


class _Kamer extends Node:
	var online_dls := false
	var room_id := "classic_hal"
	var room: Dictionary = {}
	var coop_mode_dummy := false

	func tier() -> int:
		return 0

	func monsters_active() -> bool:
		return false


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
	print("=== mp_colo_afwerking_tests ===")
	var loaded: Dictionary = DataC.load_default()
	_data = loaded.get("data", {})
	check("load_default().ok is true", bool(loaded.get("ok", false)))
	_hp_en_tint()
	_validator()
	await _spawn_hp_tint()
	await _schade()
	_zegels_director()
	await _zegels_arena()
	await _mp_technique_control()
	await _solo_baseline()
	check("status blijft stub en is_ready is false", str(_data.get("status", "")) == "stub" and not DataC.is_ready(_data))
	check("VERSION_ONLINE en SNAPSHOT_CODEC_VERSION blijven 2",
			Protocol.VERSION_ONLINE == 2 and Protocol.SNAPSHOT_CODEC_VERSION == 2)
	RunC.stop()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _hp_en_tint() -> void:
	_check_boss_hp("chain_hound", HOUND_HP)
	_check_boss_hp("the_redactor", REDACTOR_HP)
	var hound: Dictionary = DataC.archetype(_data, "chain_hound")
	var red: Dictionary = DataC.archetype(_data, "the_redactor")
	check("tint Chain Hound is #FFB070 en geldige hex",
			str(hound.get("tint", "")) == HOUND_TINT and Color.html_is_valid(str(hound.get("tint", ""))))
	check("tint The Redactor is #B866FF en geldige hex",
			str(red.get("tint", "")) == REDACTOR_TINT and Color.html_is_valid(str(red.get("tint", ""))))
	var ht: Variant = DataC.boss_tint(_data, "chain_hound")
	var rt: Variant = DataC.boss_tint(_data, "the_redactor")
	check("boss_tint geeft Color voor beide bazen", ht is Color and rt is Color
			and (ht as Color).is_equal_approx(Color.html(HOUND_TINT))
			and (rt as Color).is_equal_approx(Color.html(REDACTOR_TINT)))


func _check_boss_hp(aid: String, want: Dictionary) -> void:
	var a: Dictionary = DataC.archetype(_data, aid)
	var hp: Variant = a.get("hp", null)
	var dict_ok: bool = hp is Dictionary
	var keys_ok: bool = dict_ok and (hp as Dictionary).has("easy") and (hp as Dictionary).has("normal") \
			and (hp as Dictionary).has("hard")
	var e := int((hp as Dictionary).get("easy", 0)) if dict_ok else 0
	var n := int((hp as Dictionary).get("normal", 0)) if dict_ok else 0
	var h := int((hp as Dictionary).get("hard", 0)) if dict_ok else 0
	check("%s: hp is Dictionary met easy/normal/hard" % aid, dict_ok and keys_ok)
	check("%s: alle HP > 0 en easy < normal < hard" % aid, e > 0 and n > 0 and h > 0 and e < n and n < h)
	check("%s: exacte HP %d/%d/%d" % [aid, int(want["easy"]), int(want["normal"]), int(want["hard"])],
			e == int(want["easy"]) and n == int(want["normal"]) and h == int(want["hard"]))
	check("%s: boss_hp per modus" % aid,
			DataC.boss_hp(_data, aid, "easy") == int(want["easy"])
			and DataC.boss_hp(_data, aid, "normal") == int(want["normal"])
			and DataC.boss_hp(_data, aid, "hard") == int(want["hard"]))


func _validator() -> void:
	var bad: Dictionary = _data.duplicate(true)
	bad["archetypes"]["chain_hound"]["hp"] = {"easy": 20100, "normal": 46400}
	check("validator: hp-object zonder hard geeft een fout", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["archetypes"]["the_redactor"]["hp"] = {"easy": 34600, "normal": 86300, "hard": 0}
	check("validator: hp-waarde <= 0 geeft een fout", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["archetypes"]["chain_hound"]["tint"] = "blauw"
	check("validator: ongeldige tint 'blauw' geeft een fout", not DataC.validate(bad).is_empty())
	check("validator: huidige data blijft geldig", DataC.validate(_data).is_empty())


func _spawn_hp_tint() -> void:
	for mode in MpRewardRulesC.MODES:
		await _spawn_mode(str(mode))


func _spawn_mode(mode: String) -> void:
	RunC.start_colo(mode, SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	var hound_tint: Color = Color.html(HOUND_TINT)
	var red_tint: Color = Color.html(REDACTOR_TINT)
	for humans in [4, 2]:
		_spawn_wave_boss(rs, som, mode, 5, "chain_hound", int(HOUND_HP[mode]), humans, hound_tint)
		_spawn_wave_boss(rs, som, mode, 10, "the_redactor", int(REDACTOR_HP[mode]), humans, red_tint)
	# Swarm-add in golf 5 houdt de placeholder-HP (hp_for_entry), niet de baas-HP.
	var order5 := RulesC.spawn_order(_data, mode, 5, SEED)
	var add_entry: Dictionary = order5[1] if order5.size() > 1 else {}
	var eff5 := RulesC.wave_eff(DataC.circuit(_data, mode)["eff"], 5)
	var add: Node = rs._colo_spawn_one(5, 1, add_entry, Vector2i(6, 6), eff5, 4)
	var add_ok: bool = add != null and som.enemies.has(add) and not add_entry.is_empty() \
			and str(add_entry.get("archetype", "")) == "swarm"
	if add_ok:
		var ae: Dictionary = som.enemies[add]
		var preview := DlsFloorC.monster_preview(mode, str(add.enemy_id), eff5)
		var want := DirectorC.hp_for_entry(_data, add_entry, int(preview.get("max_hp", 1)), 4)
		add_ok = int(ae["max_hp"]) == want and int(ae["hp"]) == want \
				and ae.get("colo_boss", false) != true
		som._tint(add, ae)
		add_ok = add_ok and add.sprite != null and add.sprite.modulate.is_equal_approx(Color.WHITE)
	check("%s golf 5: Swarm-add houdt placeholder-HP, geen colo_boss, tint WHITE" % mode, add_ok)
	rs.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()


func _spawn_wave_boss(rs: OnlineRunScene, som: SomArena, mode: String, wave: int, aid: String,
		data_hp: int, humans: int, tint: Color) -> void:
	var order := RulesC.spawn_order(_data, mode, wave, SEED)
	var entry: Dictionary = order[0] if not order.is_empty() else {}
	var eff := RulesC.wave_eff(DataC.circuit(_data, mode)["eff"], wave)
	var idx := wave * 10 + humans
	var m: Node = rs._colo_spawn_one(wave, idx, entry, Vector2i(5, 6), eff, humans)
	var want := RulesC.hp_scaled(data_hp, humans)
	var ok: bool = m != null and som.enemies.has(m) and entry.get("boss", false) == true \
			and str(entry.get("archetype", "")) == aid
	if ok:
		var e: Dictionary = som.enemies[m]
		ok = int(e["max_hp"]) == want and int(e["hp"]) == want and e.get("colo_boss", false) == true
		ok = ok and m.sprite != null and m.sprite.modulate.is_equal_approx(tint)
		e["flash"] = 0.0
		e["tele"] = 0.0
		som._tint(m, e)
		ok = ok and m.sprite.modulate.is_equal_approx(tint)
	check("%s golf %d (%s) x %d mensen: baas-HP hp_scaled(%d), colo_boss, tint blijft na _tint" % [
			mode, wave, aid, humans, data_hp], ok)


func _schade() -> void:
	for mode in MpRewardRulesC.MODES:
		await _schade_colo(str(mode))
	await _schade_dls("easy")
	await _schade_dls("normal")
	_schade_solo_classic()


func _schade_colo(mode: String) -> void:
	RunC.start_colo(mode, SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	var order := RulesC.spawn_order(_data, mode, 5, SEED)
	var eff := RulesC.wave_eff(DataC.circuit(_data, mode)["eff"], 5)
	var boss: Node = rs._colo_spawn_one(5, 0, order[0], Vector2i(5, 6), eff, 4)
	var troop: Node = rs._colo_spawn_one(5, 1, order[1], Vector2i(7, 6), eff, 4)
	var area := SomDataC.area_rule(str(node.room_id), int(node.tier()), "atk")
	var dmg: Dictionary = DataC.circuit(_data, mode).get("dmg", {})
	var want_troop := float(dmg.get("troop", 0.0)) * area
	var want_boss := float(dmg.get("boss", 0.0)) * area
	var troop_ok: bool = troop != null and is_equal_approx(som.enemy_hit_mult(false, troop), want_troop) \
			and is_equal_approx(som.enemy_hit_mult(false), want_troop)
	var boss_ok: bool = boss != null and is_equal_approx(som.enemy_hit_mult(false, boss), want_boss)
	if mode == "easy":
		troop_ok = troop_ok and is_equal_approx(want_troop, 1.2)
		boss_ok = boss_ok and is_equal_approx(want_boss, 2.2)
	else:
		troop_ok = troop_ok and is_equal_approx(want_troop, 2.2)
		boss_ok = boss_ok and is_equal_approx(want_boss, 2.2)
	check("colo %s: troep/zone-DoT %.1f, baasbron %.1f" % [mode, want_troop, want_boss], troop_ok and boss_ok)
	rs.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()


func _schade_dls(mode: String) -> void:
	RunC.start(mode, SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	var rid := str(node.room_id)
	var tier := int(node.tier())
	var troop := som.enemy_hit_mult(false)
	var boss := som.enemy_hit_mult(true)
	var old_troop := SomDataC.coop_enemy_damage_mult(mode, rid, tier, false) if mode == "easy" \
			else SomDataC.enemy_damage_mult(rid, tier)
	var old_boss := SomDataC.enemy_damage_mult(rid, tier)
	var colo_flag := false
	var raw: Variant = node.room
	if raw is Dictionary:
		colo_flag = (raw as Dictionary).get("online_colo", false) == true
	check("DLS %s: geen online_colo, troep en baasklap zoals vóór de PR" % mode,
			not colo_flag and is_equal_approx(troop, old_troop) and is_equal_approx(boss, old_boss))
	if mode == "easy":
		check("DLS Easy: troep 1.2, baasklap 2.2",
				is_equal_approx(troop, 1.2) and is_equal_approx(boss, 2.2))
	else:
		check("DLS Normal: 2.2 x gebied",
				is_equal_approx(troop, SomDataC.enemy_damage_mult(rid, tier))
				and is_equal_approx(boss, troop))
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()


func _schade_solo_classic() -> void:
	var solo_room := _Kamer.new()
	solo_room.room_id = "woud_1"
	solo_room.online_dls = false
	add_child(solo_room)
	var solo: SomArena = SomArenaScript.new()
	solo.room = solo_room
	solo.coop_mode = false
	var solo_want := SomDataC.enemy_damage_mult(solo_room.room_id, 0)
	check("solo: 2.2 x gebied, zelfde pad als vóór de PR",
			is_equal_approx(solo.enemy_hit_mult(false), solo_want)
			and is_equal_approx(solo.enemy_hit_mult(true), solo_want)
			and is_equal_approx(solo_want, 2.2 * SomDataC.area_rule("woud_1", 0, "atk")))
	var classic_room := _Kamer.new()
	classic_room.room_id = "classic_hal"
	classic_room.online_dls = false
	add_child(classic_room)
	var classic: SomArena = SomArenaScript.new()
	classic.room = classic_room
	classic.coop_mode = true
	var classic_want := SomDataC.enemy_damage_mult(classic_room.room_id, 0)
	check("Classic: 2.2 x gebied, zelfde pad als vóór de PR",
			is_equal_approx(classic.enemy_hit_mult(false), classic_want)
			and is_equal_approx(classic.enemy_hit_mult(true), classic_want))
	solo.free()
	classic.free()
	solo_room.queue_free()
	classic_room.queue_free()


func _session(n: int) -> MpSession:
	var s: MpSession = MpSessionC.new()
	for i in n:
		s.set_seat_hero(i, BuilderC.build_hero(i, "warrior", "P%d" % i, BuilderC.starter_key("warrior")), i == 0)
	return s


func _director_at(wave: int) -> MpColoDirector:
	var d: MpColoDirector = DirectorC.create(_data, "easy", SEED, 1)
	d.start()
	if wave != 1:
		d.begin_wave(wave)
	return d


func _control_bit(d: MpColoDirector) -> bool:
	return (d.seal_bits() & RulesC.SEAL_CONTROL) != 0


func _tank_bit(d: MpColoDirector) -> bool:
	return (d.seal_bits() & RulesC.SEAL_TANK) != 0


func _zegels_director() -> void:
	check("constanten: CONTROL_MIN 2, TANK_MIN_HITS 5, TANK_PCT 60, TANK_WAVES 5/9/10",
			RulesC.CONTROL_MIN == 2 and RulesC.TANK_MIN_HITS == 5 and RulesC.TANK_PCT == 60
			and RulesC.TANK_WAVES == [5, 9, 10])
	var d4 := _director_at(4)
	check("golf 4 heeft een Caster", d4.wave_has_caster())
	check("Control golf 4: 0 interrupts -> geen Control-bit", not _control_bit(d4) and d4.ctl_interrupts == 0)
	d4.note_interrupt()
	check("Control golf 4: 1 interrupt -> geen Control-bit", not _control_bit(d4) and d4.ctl_interrupts == 1)
	d4.note_interrupt()
	check("Control golf 4: 2 interrupts -> SEAL_CONTROL", _control_bit(d4) and d4.ctl_interrupts == 2)
	d4.note_interrupt()
	check("Control golf 4: 3 interrupts -> nog steeds alleen bit 2 (geen dubbel)",
			_control_bit(d4) and (d4.seal_bits() & RulesC.SEAL_CONTROL) == RulesC.SEAL_CONTROL
			and d4.ctl_interrupts == 3)
	var d1 := _director_at(1)
	d1.note_interrupt()
	d1.note_interrupt()
	check("Control golf 1 (geen Caster): 2x note_interrupt -> geen bit",
			not d1.wave_has_caster() and not _control_bit(d1) and d1.ctl_interrupts == 0)
	var d5c := _director_at(5)
	d5c.note_interrupt()
	d5c.note_interrupt()
	check("Control golf 5 (geen Caster): 2x note_interrupt -> geen bit",
			not d5c.wave_has_caster() and not _control_bit(d5c) and d5c.ctl_interrupts == 0)
	d4.begin_wave(4)
	check("na begin_wave: Control-teller weer 0", d4.ctl_interrupts == 0 and not _control_bit(d4))

	var d5 := _director_at(5)
	for _i in 5:
		d5.note_tank_hit(true)
	for _j in 5:
		d5.note_tank_hit(false)
	d5.finish_wave()
	check("Tank golf 5: 5/10 (50%) -> geen SEAL_TANK", not _tank_bit(d5) and d5.tank_total == 10)
	d5 = _director_at(5)
	for _a in 6:
		d5.note_tank_hit(true)
	for _b in 4:
		d5.note_tank_hit(false)
	d5.finish_wave()
	check("Tank golf 5: 6/10 (60%) -> SEAL_TANK", _tank_bit(d5))
	d5 = _director_at(5)
	for _c in 9:
		d5.note_tank_hit(true)
	d5.note_tank_hit(false)
	d5.finish_wave()
	check("Tank golf 5: 9/10 -> SEAL_TANK", _tank_bit(d5))
	d5 = _director_at(5)
	d5.finish_wave()
	check("Tank golf 5: 0 treffers -> geen zegel", not _tank_bit(d5) and d5.tank_total == 0)
	d5 = _director_at(5)
	for _d in 4:
		d5.note_tank_hit(true)
	d5.finish_wave()
	check("Tank golf 5: 4/4 (< 5 totaal) -> geen zegel", not _tank_bit(d5) and d5.tank_total == 4)
	var d3 := _director_at(3)
	for _e in 10:
		d3.note_tank_hit(true)
	d3.finish_wave()
	check("Tank golf 3: 10/10 -> geen zegel (geen Tank-golf)", not _tank_bit(d3) and d3.tank_total == 0)
	for tw in [9, 10]:
		var dw := _director_at(int(tw))
		for _h in 6:
			dw.note_tank_hit(true)
		for _k in 4:
			dw.note_tank_hit(false)
		dw.finish_wave()
		check("Tank golf %d: 6/10 (60%%) -> SEAL_TANK" % int(tw), _tank_bit(dw) and dw.tank_total == 10)
		dw = _director_at(int(tw))
		for _z in 5:
			dw.note_tank_hit(true)
		for _y in 5:
			dw.note_tank_hit(false)
		dw.finish_wave()
		check("Tank golf %d: 5/10 (50%%) -> geen SEAL_TANK" % int(tw), not _tank_bit(dw))

	var dcomb := _director_at(4)
	dcomb.note_interrupt()
	dcomb.note_interrupt()
	check("seal_bits: No Down + Control = 3", dcomb.seal_bits() == (RulesC.SEAL_NO_DOWN | RulesC.SEAL_CONTROL))
	dcomb.note_down()
	check("seal_bits: na down alleen Control", dcomb.seal_bits() == RulesC.SEAL_CONTROL)

	var dpay := _director_at(5)
	dpay.note_seal(RulesC.SEAL_CONTROL)
	for _f in 6:
		dpay.note_tank_hit(true)
	for _g in 4:
		dpay.note_tank_hit(false)
	var pay_res := dpay.finish_wave()
	check("drie zegels: No Down + Control + Tank = 7", int(pay_res["seal_bits"]) == RulesC.SEAL_MASK)
	var sess := _session(1)
	var rows := [{"slot": 0, "peer_id": 1, "uid": "aaaa0000", "wire_controller": "local", "stat": {"cb": {"easy": 0}}}]
	var paid: Array = DirectorC.pay_wave(sess, rows, "easy", 5, 1, int(pay_res["seal_bits"]), false)
	var want := RulesC.seat_payout("easy", 5, 1, RulesC.SEAL_MASK, false, 0, 0)
	var gold_ok: bool = paid.size() == 1 and int((paid[0] as Dictionary)["gold"]) == int(want["gold"])
	check("pay_wave met 3 zegels: +15% (onder de +30%-cap), goud = seat_payout",
			gold_ok and int(want["bonus_pct"]) == 15 and int(want["asked_pct"]) == 15
			and RulesC.wave_bonus_pct(1, RulesC.SEAL_MASK, 5, false) == 15)


func _hero_id() -> String:
	if GameState.party.is_empty():
		GameState.new_game("Dax")
	return str(GameState.party[0].get("id", "dennis"))


func _ensure_action() -> void:
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	if GameState.party.is_empty():
		GameState.new_game("Dax")


func _entry_of(order: Array, arch: String) -> Dictionary:
	for row_v in order:
		if row_v is Dictionary and str((row_v as Dictionary).get("archetype", "")) == arch:
			return row_v
	return {}


class _SigLog extends RefCounted:
	var n := 0
	var last_slot := -99
	var last_top := -99

	func on_windup(_m: Node) -> void:
		n += 1

	func on_hit(slot: int, top: int) -> void:
		n += 1
		last_slot = slot
		last_top = top


func _idle_tg(e: Dictionary) -> void:
	if not e.has("tg"):
		return
	var tg: TelegraphAttack = e["tg"]
	tg.cancel()
	var guard := 0
	while tg.is_busy() and guard < 240:
		tg.tick()
		guard += 1


func _start_windup(e: Dictionary) -> bool:
	if not e.has("tg"):
		return false
	_idle_tg(e)
	var tg: TelegraphAttack = e["tg"]
	var shape := "line" if tg.attack_id() == "inktspuw" else "circle"
	return tg.start(Vector2i(80, 80), Vector2i(256, 0), shape)


func _tick_to_active(e: Dictionary) -> void:
	if not e.has("tg"):
		return
	var tg: TelegraphAttack = e["tg"]
	var guard := 0
	while tg.in_windup() and guard < 80:
		tg.tick()
		guard += 1


func _stagger_break(som: SomArena, m: Node) -> void:
	if not som.enemies.has(m):
		return
	var e: Dictionary = som.enemies[m]
	# Inktwurm/bazen hebben meter 160; tot max-1 vullen zodat HEAVY_L2 de break haalt.
	var max_v := SomStaggerDataC.max_meter(e.get("data", {}), m)
	e["stg"] = maxi(0, max_v - 1)
	e["stg_wankel"] = 0
	e["stg_immune"] = 0
	som.damage_enemy(m, 1, Vector2i.RIGHT, true, 0, 0, Color.WHITE, 1.0, SomStaggerDataC.KIND_HEAVY_L2)


func _zegels_arena() -> void:
	_ensure_action()
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	som.coop_sim_host = true
	var hid := _hero_id()
	som._coop_slots[0] = hid
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	check("colo: inktspuw en inktplas zijn geel (_telegraph_interruptible true)",
			som._telegraph_interruptible("inktspuw") and som._telegraph_interruptible("inktplas"))
	var order4 := RulesC.spawn_order(_data, "easy", 4, SEED)
	var caster_entry := _entry_of(order4, "caster")
	var eff4 := RulesC.wave_eff(DataC.circuit(_data, "easy")["eff"], 4)
	var caster: Node = rs._colo_spawn_one(4, 0, caster_entry, Vector2i(5, 6), eff4, 1)
	var caster_ok: bool = caster != null and som.enemies.has(caster) \
			and str((som.enemies[caster] as Dictionary).get("colo_arch", "")) == "caster"
	check("spawn golf 4: Caster krijgt colo_arch=caster", caster_ok)
	var logw := _SigLog.new()
	som.colo_windup_interrupted.connect(logw.on_windup)
	if caster_ok:
		var ce: Dictionary = som.enemies[caster]
		check("Caster start windup (inktspuw)", _start_windup(ce) and (ce["tg"] as TelegraphAttack).in_windup())
		_stagger_break(som, caster)
		check("stagger-break in WINDUP van colo-Caster -> 1 signaal", logw.n == 1)
		if som.enemies.has(caster):
			ce = som.enemies[caster]
			ce["stg_wankel"] = 0
			ce["stg_immune"] = 0
			check("Caster herstart windup", _start_windup(ce))
			_tick_to_active(ce)
			var before_active := logw.n
			_stagger_break(som, caster)
			check("interrupt buiten WINDUP (ACTIVE) -> 0 extra signalen", logw.n == before_active)
	var swarm_entry := _entry_of(order4, "swarm")
	if swarm_entry.is_empty():
		var order1 := RulesC.spawn_order(_data, "easy", 1, SEED)
		swarm_entry = order1[0] if not order1.is_empty() else {}
	var swarm: Node = rs._colo_spawn_one(4, 1, swarm_entry, Vector2i(7, 6), eff4, 1)
	var before_swarm := logw.n
	if swarm != null and som.enemies.has(swarm):
		var se: Dictionary = som.enemies[swarm]
		if se.has("tg"):
			_start_windup(se)
		_stagger_break(som, swarm)
	check("stagger-break op niet-Caster -> 0 Control-signalen", logw.n == before_swarm)
	if caster != null and som.enemies.has(caster):
		var ce2: Dictionary = som.enemies[caster]
		ce2["stg_wankel"] = 0
		ce2["stg_immune"] = 0
		_start_windup(ce2)
		var before_plain := logw.n
		som.damage_enemy(caster, 1, Vector2i.RIGHT, true)
		check("gewone treffer (geen stagger-break) -> 0 Control-signalen", logw.n == before_plain)
	# _land blijft byte-identiek; Control voor melee loopt via _colo_land / damage_enemy.
	if caster != null and som.enemies.has(caster) and som.player != null:
		var body: Node2D = som.player
		var ce3: Dictionary = som.enemies[caster]
		ce3["max_hp"] = 5000
		ce3["hp"] = 5000
		ce3["stg_wankel"] = 0
		ce3["stg_immune"] = 0
		var max3 := SomStaggerDataC.max_meter(ce3.get("data", {}), caster)
		ce3["stg"] = maxi(0, max3 - 1)
		_start_windup(ce3)
		body.position = caster.position + Vector2(-20, 0)
		if "facing" in body:
			body.facing = Vector2i.RIGHT
		var before_land := logw.n
		som._colo_land(hid, body, 1.0, 2, 0)
		check("_colo_land finisher op colo-Caster in WINDUP -> 1 Control-signaal",
				logw.n == before_land + 1)
		if som.enemies.has(caster):
			ce3 = som.enemies[caster]
			ce3["hp"] = 5000
			ce3["stg_wankel"] = 0
			ce3["stg_immune"] = 0
			ce3["stg"] = 0
			_start_windup(ce3)
			body.position = caster.position + Vector2(-20, 0)
			var before_plain_land := logw.n
			som._colo_land(hid, body, 1.0, 0, 0)
			check("_colo_land zonder stagger-break -> 0 extra Control-signalen",
					logw.n == before_plain_land)

	# Tank: baas golf 5 + elite golf 9.
	var order5 := RulesC.spawn_order(_data, "easy", 5, SEED)
	var eff5 := RulesC.wave_eff(DataC.circuit(_data, "easy")["eff"], 5)
	var boss: Node = rs._colo_spawn_one(5, 0, order5[0], Vector2i(6, 5), eff5, 1)
	var logh := _SigLog.new()
	som.colo_boss_hit.connect(logh.on_hit)
	var boss_ok: bool = boss != null and som.enemies.has(boss) \
			and (som.enemies[boss] as Dictionary).get("colo_boss", false) == true \
			and som.colo_threat.has(boss)
	check("spawn golf 5: baas heeft colo_boss en colo_threat op de host", boss_ok)
	if boss_ok:
		var table: ThreatTable = som.colo_threat[boss]
		table.note_damage(1, 40, false)
		som.iframes[hid] = 0.0
		som.hit_member(hid, 4, 1.0, 0, boss)
		check("hit_member baas-bron: signaal met top-slot 1 (hoogste threat)",
				logh.n == 1 and logh.last_slot == 0 and logh.last_top == 1)
		var n_iframe := logh.n
		som.iframes[hid] = 1.0
		som.hit_member(hid, 4, 1.0, 0, boss)
		check("hit_member tijdens iframes/dodge -> geen Tank-signaal", logh.n == n_iframe)
		som.iframes[hid] = 0.0
	if swarm != null and som.enemies.has(swarm):
		var n_troop := logh.n
		som.hit_member(hid, 4, 1.0, 0, swarm)
		check("hit_member troep-bron -> geen Tank-signaal", logh.n == n_troop)
		som.iframes[hid] = 0.0
	var order9 := RulesC.spawn_order(_data, "easy", 9, SEED)
	var elite_entry := _entry_of(order9, "elite")
	var eff9 := RulesC.wave_eff(DataC.circuit(_data, "easy")["eff"], 9)
	var elite: Node = rs._colo_spawn_one(9, 0, elite_entry, Vector2i(8, 6), eff9, 1)
	var elite_ok: bool = elite != null and som.enemies.has(elite) \
			and str((som.enemies[elite] as Dictionary).get("colo_arch", "")) == "elite" \
			and som.colo_threat.has(elite)
	check("spawn golf 9: elite krijgt colo_arch=elite en colo_threat", elite_ok)
	if elite_ok:
		var et: ThreatTable = som.colo_threat[elite]
		et.note_damage(0, 10, false)
		et.note_damage(1, 10, false)
		var n_elite := logh.n
		som.hit_member(hid, 4, 1.0, 0, elite)
		check("gelijke threat: laagste stoelnummer wint (top 0)",
				logh.n == n_elite + 1 and logh.last_top == 0)

	# Bedrading host: signalen naar de director.
	var lob: LanLobby = LobbyC.new()
	lob.is_host = true
	rs.lobby = lob
	rs.colo = DirectorC.create(_data, "easy", SEED, 1)
	rs.colo.start()
	rs.colo.begin_wave(4)
	rs._colo_bind_seal_events()
	if caster != null and som.enemies.has(caster):
		var ce3: Dictionary = som.enemies[caster]
		ce3["stg_wankel"] = 0
		ce3["stg_immune"] = 0
		_start_windup(ce3)
		_stagger_break(som, caster)
		if som.enemies.has(caster):
			ce3 = som.enemies[caster]
			ce3["stg_wankel"] = 0
			ce3["stg_immune"] = 0
			_start_windup(ce3)
			_stagger_break(som, caster)
	check("host-bedrading: 2 Caster-breaks -> director SEAL_CONTROL",
			rs.colo.ctl_interrupts >= 2 and (rs.colo.seal_bits() & RulesC.SEAL_CONTROL) != 0)
	lob.is_host = false
	var guest_before := rs.colo.ctl_interrupts
	rs._colo_bind_seal_events()
	check("gast telt niets extra via bind (connect alleen host)", rs.colo.ctl_interrupts == guest_before)

	som.colo_tank_hits = [7, 3, 1, 0]
	check("colo_tank_hits gevuld vóór golfwissel", int(som.colo_tank_hits[0]) == 7)
	rs.colo.begin_wave(9)
	rs._colo_tick(0.0)
	check("golfwissel wist colo_tank_hits (geen lek van golf 5 naar 9)",
			som.colo_tank_hits == [0, 0, 0, 0])
	som.colo_reset_wave()
	check("colo_reset_wave zet alle stoelen op 0", som.colo_tank_hits == [0, 0, 0, 0])

	rs.free()
	lob.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()

	# Zelfde aanvallen buiten de colo: niet geel.
	RunC.start("easy", SEED)
	var dls := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(dls)
	await get_tree().process_frame
	var dsom: SomArena = dls.som
	check("DLS (niet-colo): inktspuw/inktplas blijven rood",
			not dsom._telegraph_interruptible("inktspuw") and not dsom._telegraph_interruptible("inktplas")
			and dsom.colo_threat.is_empty())
	dls.queue_free()
	await get_tree().process_frame
	RunC.stop()


func _mp_technique_control() -> void:
	_ensure_action()
	check("MpClassData geladen voor schildstoot", MpClassDataC.ensure_loaded())
	if GameState.in_mp():
		GameState.exit_mp()
	var sess_mp: MpSession = MpSessionC.new()
	var hero := BuilderC.build_hero(0, "warrior", "P0", {"lv": 25, "eq": MpClassDataC.starter_gear("warrior")})
	sess_mp.set_seat_hero(0, hero, true)
	GameState.enter_mp(sess_mp, true)
	RunC.start_colo("easy", SEED)
	var node := (load(RunC.SCENE) as PackedScene).instantiate() as OnlineDlsRoom
	add_child(node)
	await get_tree().process_frame
	var som: SomArena = node.som
	var coop := SessionC.new()
	coop.is_host = true
	add_child(coop)
	coop.set_process(false)
	som.setup_coop(coop, [{"slot": 0, "uid": "aaaa0000", "hero_id": "dennis", "controller": "local",
			"room_code": "KAMER", "x": 80, "y": 96}], 0)
	som.coop_sim_host = true
	var rs: OnlineRunScene = RunSceneC.new()
	rs.room = node
	rs.som = som
	var order4 := RulesC.spawn_order(_data, "easy", 4, SEED)
	var caster_entry := _entry_of(order4, "caster")
	var eff4 := RulesC.wave_eff(DataC.circuit(_data, "easy")["eff"], 4)
	var caster: Node = rs._colo_spawn_one(4, 0, caster_entry, Vector2i(6, 6), eff4, 1)
	var body: Node2D = som._coop_body(0)
	var logw := _SigLog.new()
	som.colo_windup_interrupted.connect(logw.on_windup)
	var setup_ok: bool = caster != null and som.enemies.has(caster) and body != null
	if setup_ok:
		body.position = caster.position + Vector2(-20, 0)
		if "facing" in body:
			body.facing = Vector2i.RIGHT
		var ce: Dictionary = som.enemies[caster]
		# Warrior lv25 Shield Bash doodt de golf-4-Caster; zonder overlevende geen wankel/Control.
		ce["max_hp"] = 5000
		ce["hp"] = 5000
		ce["stg_wankel"] = 0
		ce["stg_immune"] = 0
		var max_v := SomStaggerDataC.max_meter(ce.get("data", {}), caster)
		ce["stg"] = maxi(0, max_v - 1)
		setup_ok = _start_windup(ce) and (ce["tg"] as TelegraphAttack).in_windup()
		som._mp_st(0)["meter_ticks"] = MpSkillRulesC.METER_FULL_TICKS
		som._coop_swing_lock[0] = 0.0
	check("MP-techniek: colo-Caster in WINDUP, stagger bijna vol", setup_ok)
	var cast_res := ""
	if setup_ok:
		cast_res = som.mp_cast(0, "schildstoot")
	var alive_after := caster != null and som.enemies.has(caster)
	var wankel_after := alive_after and int((som.enemies[caster] as Dictionary).get("stg_wankel", 0)) > 0
	check("schildstoot op colo-Caster in WINDUP emit colo_windup_interrupted precies 1x",
			setup_ok and cast_res != "" and alive_after and wankel_after and logw.n == 1)
	# Zelfde pad zonder windup: geen extra Control-signaal.
	var no_windup_ok := false
	if alive_after:
		var ce2: Dictionary = som.enemies[caster]
		ce2["hp"] = 5000
		ce2["stg_wankel"] = 0
		ce2["stg_immune"] = 0
		var max2 := SomStaggerDataC.max_meter(ce2.get("data", {}), caster)
		ce2["stg"] = maxi(0, max2 - 1)
		_idle_tg(ce2)
		som._mp_st(0)["meter_ticks"] = MpSkillRulesC.METER_FULL_TICKS
		som._coop_swing_lock[0] = 0.0
		if body != null:
			body.position = caster.position + Vector2(-20, 0)
		var before := logw.n
		var res2 := som.mp_cast(0, "schildstoot")
		no_windup_ok = res2 != "" and logw.n == before
	check("schildstoot zonder WINDUP -> geen extra Control-signaal", no_windup_ok)
	rs.free()
	coop.free()
	node.queue_free()
	await get_tree().process_frame
	RunC.stop()
	if GameState.in_mp():
		GameState.exit_mp()


func _solo_run(seed: int) -> Dictionary:
	_ensure_action()
	var solo_room := _Kamer.new()
	solo_room.room_id = "woud_1"
	solo_room.online_dls = false
	solo_room.room = {}
	add_child(solo_room)
	var solo: SomArena = SomArenaScript.new()
	solo.room = solo_room
	solo.coop_mode = false
	solo.seed_rng(seed)
	var hid := _hero_id()
	var hp0 := int(GameState.member(hid).get("hp", 0))
	var series: Array[int] = [hp0]
	var yellow := solo._telegraph_interruptible("inktspuw") or solo._telegraph_interruptible("inktplas")
	var logw := _SigLog.new()
	var logh := _SigLog.new()
	solo.colo_windup_interrupted.connect(logw.on_windup)
	solo.colo_boss_hit.connect(logh.on_hit)
	for _i in 6:
		var dmg := solo.physical_damage(8.0, 2.0, 1.0, solo.rng)
		series.append(dmg)
	var out := {
		"hp": series,
		"rng": solo.rng.state,
		"yellow": yellow,
		"threat_empty": solo.colo_threat.is_empty(),
		"signals": logw.n + logh.n,
		"phase": TelegraphStateC.State.IDLE,
	}
	solo.free()
	solo_room.queue_free()
	return out


func _solo_baseline() -> void:
	var a := _solo_run(SEED)
	await get_tree().process_frame
	var b := _solo_run(SEED)
	check("solo-baseline: zelfde seed -> zelfde HP/schade-reeks en rng-state",
			a["hp"] == b["hp"] and int(a["rng"]) == int(b["rng"]))
	check("solo-baseline: geel-vlag uit, colo_threat leeg, 0 colo-signalen",
			a["yellow"] == false and a["threat_empty"] == true and int(a["signals"]) == 0
			and b["yellow"] == false and b["threat_empty"] == true and int(b["signals"]) == 0)
	var solo_room := _Kamer.new()
	solo_room.room_id = "woud_1"
	add_child(solo_room)
	var solo: SomArena = SomArenaScript.new()
	solo.room = solo_room
	solo.coop_mode = false
	check("solo: inktspuw/inktplas niet interruptible",
			not solo._telegraph_interruptible("inktspuw") and not solo._telegraph_interruptible("inktplas"))
	solo.free()
	solo_room.queue_free()
	await get_tree().process_frame

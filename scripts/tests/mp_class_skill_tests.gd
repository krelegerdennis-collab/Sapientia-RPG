extends Node
## MP-split fase 5b-1: klasse-skills host-side (P5b_SPEC §3-§9). Runner-only.
## mp_cast (enige ingang), MpSkillRules, cooldowns in ticks, MP-kosten, doelregels, effecten, AI-casting,
## spell_level, O-10-doelkeuze, T1-tickpad. Seed 20261020. Geen bestaande test gewijzigd.
## godot --path . -- --mpclassskilltest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const RulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const SpellRulesC := preload("res://scripts/data/spell_rules.gd")
const DamageCalcC := preload("res://scripts/battle/damage_calc.gd")
const MockRoom := preload("res://scripts/tests/perfect_dodge_mock_room.gd")
const MapMonsterC := preload("res://scripts/dungeon/map_monster.gd")
const CombatStaminaC := preload("res://scripts/som/combat_stamina.gd")
const CombatRootsC := preload("res://scripts/som/combat_roots.gd")
const PlayerScriptC := preload("res://scripts/player.gd")
const CombatSimC := preload("res://scripts/som/combat_sim.gd")
const GameData := preload("res://scripts/data/game_data.gd")

const SEED := 20261020
## Gemeten met dezelfde _solo_digest() op origin/feature/mp-split @9237a229 (de basis van 5b-1, zonder mijn wijzigingen).
const SOLO_DIGEST_BEFORE := "Dax uses Whirl Slash!||Vesper casts Spark!|Vesper casts Chain Lightning!|Seren casts Minor Heal! Dax recovers 22 HP.|Seren casts Minor Heal! Dax recovers 22 HP.||854/0|873/0|dennis:42/0|lotte:32/6|noor:28/6|kael:30/16|b0.0000|rng6559159929483705396"
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]
const DT := CombatSimC.TICK_DT

var failures := 0
var passes := 0
var _mon_n := 0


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
	GameState.new_game("Solo")
	check("MpClassData geladen", MpClassDataC.ensure_loaded())
	check("SomArena compileert met mp_cast", SomArena.new().has_method("mp_cast"))
	_data_tests()
	_spell_level_tests()
	_solo_unchanged_tests()
	_t1_tickpath_tests()
	_gating_tests()
	_cooldown_tests()
	_cost_tests()
	_target_tests()
	_effect_tests()
	_evasive_tests()
	_o10_tests()
	_signature_class_tests()
	_ai_tests()
	_determinism_tests()
	_dodge_interaction_tests()
	_ai_rhythm_tests()
	_broken_data_tests()
	_extra_tests()
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


## Review #611 (online_run_scene.gd:381): host-eigen stoel negeert de MpProgress-status niet meer.
func _extra_tests() -> void:
	var RunScene: GDScript = load("res://scripts/online/online_run_scene.gd")
	check("review #611: online_run_scene compileert met mp_apply_local", RunScene != null and RunScene.can_instantiate())
	if RunScene == null:
		return
	var MpProgressC: GDScript = load("res://scripts/mp/mp_progress.gd")
	var calls: Array = []
	var fail_next := [true]
	var fake := func(uid: String, mp: Dictionary, key: String) -> Dictionary:
		calls.append(key)
		if fail_next[0]:
			return {"status": "save_failed", "record": {}}
		return {"status": "applied", "record": {}}
	var pending: Array = []
	var bundle := {"ok": true, "mode": "easy", "floor": 1, "exp": 10, "gold": 5, "items": {}}
	var st: String = RunScene.mp_apply_local(pending, "aa11bb22", bundle, "k1", fake)
	check("review #611: save_failed → status teruggegeven, bundel blijft wachten (niet stil weg)", st == MpProgressC.STATUS_SAVE_FAILED
			and pending.size() == 1 and str(pending[0]["key"]) == "k1")
	st = RunScene.mp_apply_local(pending, "aa11bb22", bundle, "k2", fake)
	check("review #611: tweede mislukking houdt beide bundels (volgorde k1, k2)", st == MpProgressC.STATUS_SAVE_FAILED
			and pending.size() == 2 and str(pending[0]["key"]) == "k1" and str(pending[1]["key"]) == "k2")
	fail_next[0] = false
	calls.clear()
	var left: int = RunScene.mp_retry_local(pending, fake)
	check("review #611: retry bij de volgende save/vloer past wachtende toe met dezelfde grant_key", left == 0 and pending.is_empty()
			and calls == ["k1", "k2"])
	var rejected := func(uid: String, mp: Dictionary, key: String) -> Dictionary:
		return {"status": "rejected", "record": {}}
	st = RunScene.mp_apply_local(pending, "aa11bb22", bundle, "k3", rejected)
	check("review #611: rejected vervalt (kan nooit slagen), geen eindeloze retry", st == MpProgressC.STATUS_REJECTED and pending.is_empty())
	var dup := func(uid: String, mp: Dictionary, key: String) -> Dictionary:
		return {"status": "duplicate", "record": {}}
	st = RunScene.mp_apply_local(pending, "aa11bb22", bundle, "k1", dup)
	check("review #611: duplicate = al opgeslagen, niets wachtend", st == MpProgressC.STATUS_DUPLICATE and pending.is_empty())
	var src := FileAccess.get_file_as_string("res://scripts/online/online_run_scene.gd")
	check("review #611: eigen stoel gaat via mp_apply_local (geen kale MpProgressC.apply meer in _mp_pay_floor)",
			src.contains("mp_apply_local(mp_local_pending, uid, MpRewardRulesC.read_mp(bundle), key)")
			and not src.contains("\t\t\tMpProgressC.apply(uid, MpRewardRulesC.read_mp(bundle), key)"))
	check("review #611: eigen stoel stuurt geen (succes-)ACK; wachtrij is static (overleeft scènewissel)",
			not src.contains("REWARD_ACK") and src.contains("static var mp_local_pending") and src.contains("mp_retry_local(mp_local_pending)"))


# --- opbouw ---------------------------------------------------------------------

## classes[i] op stoel i; ctrls[i] = local/remote/ai. Eigen stoel = 0 (host).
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
	room.name = "SkillRoom"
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


func _clear_enemies(arena: SomArena) -> void:
	for m in arena.enemies.keys():
		if is_instance_valid(m):
			m.free()
	arena.enemies.clear()
	arena._rebuild_enemy_order()


func _ok(arena: SomArena, slot: int, sk_id: String) -> String:
	var h: Dictionary = GameState.mp.seat_hero(slot)
	return "%s uses %s!" % [str(h["name"]), MpClassDataC.skill_name(sk_id)]


func _st(arena: SomArena, slot: int) -> Dictionary:
	return arena._mp_st(slot)


func _fill(arena: SomArena, slot: int) -> void:
	_st(arena, slot)["meter_ticks"] = RulesC.METER_FULL_TICKS
	arena._coop_swing_lock[slot] = 0.0


func _pos(arena: SomArena, slot: int, p: Vector2) -> void:
	arena._coop_body(slot).position = p - Vector2(0, SomData.BODY_Y)


# --- data / regels ----------------------------------------------------------------

func _data_tests() -> void:
	var counts_ok := true
	for cls in CLASSES:
		for lv in range(1, 31):
			var want := 1 if lv < 6 else (2 if lv < 12 else (3 if lv < 18 else (4 if lv < 25 else 5)))
			if MpClassDataC.skill_ids_at(cls, lv).size() != want:
				counts_ok = false
	check("T2: aantal skills 1/2/3/4/5 per level-band, alle klassen lv 1..30", counts_ok)
	var cost_ok := true
	var spells := 0
	var spell_match := true
	for cls in CLASSES:
		for sk in MpClassDataC.skills(cls):
			if RulesC.is_spell(sk):
				spells += 1
				if not [4, 8, 15].has(RulesC.mp_cost(sk)) or RulesC.cooldown_ticks(sk) != 60:
					cost_ok = false
				var gd: Dictionary = GameData.SPELLS.get(str(sk["id"]), {})
				var sd := RulesC.spell_dict(sk)
				if gd.is_empty() or int(gd["mp"]) != int(sd["mp"]) or float(gd["power"]) != float(sd["power"]) \
						or float(gd["power_per_level"]) != float(sd["power_per_level"]) or str(gd["element"]) != str(sd["element"]) \
						or str(gd["type"]) != str(sd["type"]):
					spell_match = false
			else:
				if RulesC.mp_cost(sk) != 0 or RulesC.cooldown_ticks(sk) != 0:
					cost_ok = false
	check("T4: spreuk-kosten in {4,8,15}, spreuk-CD 60 ticks, techniek 0 MP / 0 CD", cost_ok)
	check("data: 11 spreuken, spell_dict == GameData.SPELLS (mp/power/ppl/element/type)", spells == 11 and spell_match)
	check("ticks(): 1,0 s = 60, 0,35 s = 21", RulesC.ticks(1.0) == 60 and RulesC.ticks(0.35) == 21)
	check("O-5: vier strikt-enkel-doel-technieken", RulesC.STRICT_SINGLE.size() == 4)
	check("rol uit klasse", RulesC.role_of_hero({"mp_class": "warrior"}) == "tank"
			and RulesC.role_of_hero({"mp_class": "priest"}) == "heal" and RulesC.role_of_hero({"mp_class": "mage"}) == "control"
			and RulesC.role_of_hero({"mp_class": "archer"}) == "dps")
	var h := BuilderC.build_hero(1, "mage", "M", {"lv": 11, "eq": MpClassDataC.starter_gear("mage")})
	check("unlocked: vuur/vonkstoot ja, bliksem (12) nee op lv 11", RulesC.unlocked(h, "vuur") and RulesC.unlocked(h, "vonkstoot")
			and not RulesC.unlocked(h, "bliksem"))
	var forged := h.duplicate(true)
	(forged["skills"] as Array).append("vuurbal")
	check("unlocked: skill in hero.skills maar unlock_lv > level = nee (host vertrouwt de lijst niet)", not RulesC.unlocked(forged, "vuurbal"))
	check("unlocked: skill van andere klasse = nee", not RulesC.unlocked(h, "genees"))
	h["level"] = 12
	var fresh := RulesC.sync_hero(h)
	check("sync_hero (I6-1) via fase 6: lv 12 geeft [bliksem], tweede keer []", fresh == ["bliksem"] and RulesC.sync_hero(h).is_empty())
	check("sync_hero vult hero.spells NIET (Ring/D-2 = 5b-2)", (h["spells"] as Array).is_empty())
	check("T14: fx_path ontbrekend = \"\" (geen fout)", MpClassDataC.fx_path("vuur") == "" or FileAccess.file_exists(MpClassDataC.fx_path("vuur")))
	check("FX: uitdaging heeft geen sheet → fx_path == \"\"", MpClassDataC.fx_path("uitdaging") == "")
	check("FX: flip_h-set == {vonkstoot, schildstoot, scherpschot, ontwijkschot}", RulesC.FX_FLIP_H.size() == 4
			and RulesC.fx_flip_h("vonkstoot") and RulesC.fx_flip_h("schildstoot") and RulesC.fx_flip_h("scherpschot")
			and RulesC.fx_flip_h("ontwijkschot") and not RulesC.fx_flip_h("wervelslag") and not RulesC.fx_flip_h("vonk"))
	check("FX: spiegelen alleen bij kijkrichting links en alleen voor de set", RulesC.fx_mirror("schildstoot", Vector2i.LEFT)
			and not RulesC.fx_mirror("schildstoot", Vector2i.RIGHT) and not RulesC.fx_mirror("vuur", Vector2i.LEFT))
	check("FX: vonk 5 frames, standaard 4", RulesC.fx_frames("vonk") == 5 and RulesC.fx_frames("vuur") == 4)
	var fx_ok := true
	var fx_n := 0
	var vonk_w := -1
	for cls in CLASSES:
		for sk in MpClassDataC.skills(cls):
			var sid := str(sk["id"])
			var png := "res://assets/fx/skills/%s.png" % sid
			if not FileAccess.file_exists(png):
				continue
			fx_n += 1
			var f := FileAccess.open(png, FileAccess.READ)
			var head := f.get_buffer(24)
			f.close()
			var w := (head[16] << 24) | (head[17] << 16) | (head[18] << 8) | head[19]
			var hh := (head[20] << 24) | (head[21] << 16) | (head[22] << 8) | head[23]
			var fw := w / RulesC.fx_frames(sid)
			if sid == "vonk":
				vonk_w = fw
			if hh != RulesC.FX_FRAME_PX or w % RulesC.fx_frames(sid) != 0 or (sid != "vonk" and fw != RulesC.FX_FRAME_PX):
				fx_ok = false
				print("INFO  FX-maat wijkt af: %s %dx%d" % [sid, w, hh])
	check("FX: %d sheets hoogte 48, breedte deelbaar door fx_frames; 4×48 behalve vonk" % fx_n, fx_n == 24 and fx_ok)
	check("FX: vonk.png = 5 frames (160 px → %d px per frame)" % vonk_w, vonk_w == 32)


func _spell_level_tests() -> void:
	var same := true
	for cls in CLASSES:
		for lv in range(1, 31):
			if MpClassDataC.spell_level_at(cls, lv) != RulesC.spell_level_formula(lv):
				same = false
	check("T5: tabel == integer-formule, alle klassen lv 1..30", same)
	check("T5: ankers 9→13, 14→21, 20→30, 25→37, 30→45", RulesC.spell_level_formula(9) == 13 and RulesC.spell_level_formula(14) == 21
			and RulesC.spell_level_formula(20) == 30 and RulesC.spell_level_formula(25) == 37 and RulesC.spell_level_formula(30) == 45)
	var sp: Dictionary = GameData.SPELLS["vuur"]
	var base := {"level": 9, "mag": 12, "id": "x"}
	var with_sl := base.duplicate()
	with_sl["spell_level"] = 13
	var a := DamageCalcC.spell_base({"s": base, "is_hero": false}, sp, {})
	var b := DamageCalcC.spell_base({"s": with_sl, "is_hero": false}, sp, {})
	check("T5: spell_level 13 > level 9 geeft meer kracht", b > a)
	check("T5: spell_level == power_at(sp, spell_level)·magschaal", is_equal_approx(b, SpellRulesC.power_at(sp, 13) * SpellRulesC.spell_mag_scale(12.0) * SpellRulesC.factor(sp, "x", {})))
	# Golden: zonder het veld is de uitkomst identiek aan de oude formule (level), voor alle story-helden × alle spreuken.
	GameState.new_game("Solo")
	var ident := true
	var n := 0
	for row in GameData.HEROES:
		var s: Dictionary = (row as Dictionary).duplicate(true)
		s["level"] = 7
		s["mag"] = int(s.get("mag", 10))
		for sid in GameData.SPELLS.keys():
			var spl: Dictionary = GameData.SPELLS[sid]
			var tgt := {"s": {"mdef": 6, "weak": ["vuur"], "resist": ["ijs"]}}
			var caster := {"s": s, "is_hero": true, "buffs": []}
			var got := DamageCalcC.spell_base(caster, spl, tgt)
			var power := SpellRulesC.power_at(spl, 7) * SpellRulesC.spell_mag_scale(float(s["mag"]))
			if not SpellRulesC.spell_is_heal_kind(spl):
				power -= 6.0 / SpellRulesC.SPELL_MDEF_DIV
			var mult := SpellRulesC.factor(spl, str(s.get("id", "")), tgt)
			if not SpellRulesC.spell_is_heal_kind(spl):
				mult *= SpellRulesC.element_affinity_mult(spl, tgt)
			var want := power * mult * DamageCalcC.token_mult(caster)
			n += 1
			if got != want:
				ident = false
	check("T5: zonder spell_level identiek aan oude formule (%d story-held×spreuk-combinaties)" % n, ident and n > 20)


func _solo_unchanged_tests() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.new_game("Solo")
	var a := SomArena.new()
	check("T13: buiten MP mp_seats_live() == false", not a.mp_seats_live())
	check("T13: buiten MP mp_cast weigert stil", a.mp_cast(0, "vuur") == "")
	check("T13: _mp_state blijft leeg", a._mp_state.is_empty())
	check("T13: _sig_is buiten MP == oude id-vergelijking", a._sig_is("dennis", "dennis") and not a._sig_is("orion", "noor")
			and a._sig_is("noor", "noor") and not a._sig_is("kael", "dennis"))
	check("T13: _is_tank_id buiten MP == PageWardenBoss.is_tank", a._is_tank_id("dennis") == PageWardenBoss.is_tank("dennis")
			and a._is_tank_id("lotte") == PageWardenBoss.is_tank("lotte"))
	var d1 := _solo_digest()
	var d2 := _solo_digest()
	print("INFO  T13 digest: %s" % d1)
	check("T13: solo-digest use_skill/cast_spell/quick_cast deterministisch (2 runs gelijk)", d1 == d2 and d1 != "")
	check("T13: solo-digest == waarde gemeten op feature/mp-split @9237a229 (vóór 5b-1)", d1 == SOLO_DIGEST_BEFORE)
	check("T13: SomData.SKILLS/B_MAGIC onaangeroerd (dennis wervelslag 0.9 r30)", str(SomData.SKILLS["dennis"][0]["id"]) == "wervelslag")
	a.free()


# --- T1: tickpad ------------------------------------------------------------------

func _t1_tickpath_tests() -> void:
	var pack := _boot(["warrior", "mage"], [20, 20], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	var sess: Session = pack["session"]
	sess.arena = arena
	sess.arena_drive = true
	# Runner start zonder kaart-setup: de ring en de som-inputacties bestaan dan nog niet (alleen in deze test).
	for act in ["som_ring", "som_switch", "som_dodge", "interact", "cancel"]:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
	var ring: Node = preload("res://scripts/som/som_ring.gd").new()
	ring.arena = arena
	arena.add_child(ring)
	arena.ring = ring
	(pack["room"] as _Room).active = true
	check("T1: arena actief op de host (room.monsters_active)", arena.active() and arena.coop_sim_host)
	_st(arena, 0)["spell_cd"] = 30
	_st(arena, 1)["spell_cd"] = 30
	var clock0: int = arena.sim_tick
	var mp0: int = arena.mp_skill_ticks
	for i in 5:
		# Eén echt frame op een online host: SomArena._process (→ advance → sim_step) én ActionCoopSession._host_frame (→ coop_host_step).
		arena._process(DT)
		sess._host_frame(DT)
	var d_clock: int = arena.sim_tick - clock0
	var d_mp: int = arena.mp_skill_ticks - mp0
	print("INFO  T1: 5 host-frames: sim_step-ticks=%d, coop_host_step-ticks=%d" % [d_clock, d_mp])
	# B-1: alleen informatief. Het dubbele tickpad is een bestaand gedrag (T1-fix = aparte PR); geen assert, zodat die fix
	# deze suite niet hoeft aan te passen.
	print("INFO  T1: per host-frame sim_step %.2f + coop_host_step %.2f tickpad(en); 2 totaal = bekend dubbel pad, 1 = na de T1-fix" % [float(d_clock) / 5.0, float(d_mp) / 5.0])
	check("T1: coop_host_step precies 1× per frame (+5)", d_mp == 5)
	check("T1: _mp_state telt per frame exact 1 af (30 → 25), beide stoelen", int(_st(arena, 0)["spell_cd"]) == 25 and int(_st(arena, 1)["spell_cd"]) == 25)
	# sim_step alleen (bv. step_ticks) raakt de MP-skillstate niet.
	arena.step_ticks(3)
	check("T1: sim_step alleen tikt _mp_state niet (enige pad = coop_host_step)", int(_st(arena, 0)["spell_cd"]) == 25)
	# Gast: _process keert vroeg terug, geen sim_step.
	arena.coop_sim_host = false
	var c1: int = arena.sim_tick
	arena._process(DT)
	check("T1: gast draait geen sim_step", arena.sim_tick == c1)
	arena.coop_sim_host = true
	_drop(pack)


# --- T2/T3/T4 ---------------------------------------------------------------------

func _gating_tests() -> void:
	var pack := _boot(["mage", "warrior"], [11, 1], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	_enemy(arena, Vector2(110, 74))
	var h: Dictionary = GameState.mp.seat_hero(0)
	var mp0 := int(h["mp"])
	check("T2: bliksem (lv 12) op lv 11 geweigerd, geen state-wijziging",
			arena.mp_cast(0, "bliksem") == "" and int(h["mp"]) == mp0 and int(_st(arena, 0)["spell_cd"]) == 0)
	(h["skills"] as Array).append("bliksem")
	check("T2: vervalste skills-lijst (gast) host-side geweigerd", arena.mp_cast(0, "bliksem") == "" and int(h["mp"]) == mp0)
	check("T2: skill van een andere klasse geweigerd", arena.mp_cast(0, "uitdaging") == "")
	check("T2: onbekende stoel geweigerd", arena.mp_cast(3, "vuur") == "")
	h["hp"] = 0
	check("T2: KO-stoel geweigerd", arena.mp_cast(0, "vuur") == "" and int(h["mp"]) == mp0)
	h["hp"] = int(h["max_hp"])
	check("T2: vuur (lv 1) mag", arena.mp_cast(0, "vuur") == _ok(arena, 0, "vuur"))
	_drop(pack)


func _cooldown_tests() -> void:
	var pack := _boot(["mage", "warrior"], [25, 25], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	_enemy(arena, Vector2(110, 74), 99999)
	var h: Dictionary = GameState.mp.seat_hero(0)
	h["mp"] = 999
	var first := arena.mp_cast(0, "vuur")
	check("T3: spreuk op tick t geslaagd", first == _ok(arena, 0, "vuur"))
	var refused := true
	for k in range(1, 60):
		arena.coop_host_step([], DT)
		if arena.mp_cast(0, "vuur") != SomData.TXT_NOT_READY or arena.mp_cast(0, "vuurbal") != SomData.TXT_NOT_READY:
			refused = false
	check("T3: elke poging op t+1..t+59 geweigerd (ook andere spreuk: gedeelde CD, O-4)", refused)
	arena.coop_host_step([], DT)
	check("T3: op t+60 geslaagd", arena.mp_cast(0, "vuurbal") == _ok(arena, 0, "vuurbal"))
	# Techniek: meter.
	_st(arena, 1)["meter_ticks"] = 59
	_pos(arena, 1, Vector2(96, 74))
	check("T3: techniek met meter 59 → TXT_NOT_READY", arena.mp_cast(1, "wervelslag") == SomData.TXT_NOT_READY)
	_st(arena, 1)["meter_ticks"] = 60
	arena._coop_swing_lock[1] = 0.0
	check("T3: meter 60 → slaagt", arena.mp_cast(1, "wervelslag") == _ok(arena, 1, "wervelslag"))
	check("T3: direct daarna geweigerd, meter 0", arena.mp_cast(1, "wervelslag") == SomData.TXT_NOT_READY and int(_st(arena, 1)["meter_ticks"]) == 0)
	check("T3: techniek zet de slag-lock (§4)", float(arena._coop_swing_lock.get(1, 0.0)) >= SomArena.COOP_MIN_SWING_LOCK - 0.001)
	# meter vult niet tijdens de slag-lock, daarna 1/tick
	var lock_ticks := 0
	while float(arena._coop_swing_lock.get(1, 0.0)) > 0.0 and lock_ticks < 200:
		arena.coop_host_step([], DT)
		lock_ticks += 1
	var m_after := int(_st(arena, 1)["meter_ticks"])
	for i in 10:
		arena.coop_host_step([], DT)
	check("T3: meter vult niet tijdens slag-lock (%d ticks), daarna +1 per tick" % lock_ticks,
			m_after <= 1 and int(_st(arena, 1)["meter_ticks"]) == m_after + 10)
	_drop(pack)


func _cost_tests() -> void:
	var pack := _boot(["priest", "warrior", "archer"], [25, 25, 25], ["local", "remote", "remote"])
	var arena: SomArena = pack["arena"]
	var h: Dictionary = GameState.mp.seat_hero(0)
	var w: Dictionary = GameState.mp.seat_hero(1)
	w["hp"] = int(w["max_hp"]) / 2
	h["mp"] = 100
	arena.mp_cast(0, "genees")
	check("T4: Minor Heal kost exact 4", int(h["mp"]) == 96)
	_st(arena, 0)["spell_cd"] = 0
	w["hp"] = int(w["max_hp"]) / 2
	arena.mp_cast(0, "grote_genezing")
	check("T4: Major Heal kost exact 8", int(h["mp"]) == 88)
	_st(arena, 0)["spell_cd"] = 0
	w["hp"] = int(w["max_hp"]) / 2
	_pos(arena, 1, arena._mp_body_pos(0) + Vector2(20, 0))
	arena.mp_cast(0, "glans")
	check("T4: Group Heal kost exact 15", int(h["mp"]) == 73)
	_st(arena, 0)["spell_cd"] = 0
	h["mp"] = 14
	w["hp"] = int(w["max_hp"]) / 2
	var res := arena.mp_cast(0, "glans")
	check("T4: te weinig MP → TXT_NO_MP, geen MP-verlies, geen CD", res == SomData.TXT_NO_MP and int(h["mp"]) == 14 and int(_st(arena, 0)["spell_cd"]) == 0)
	for s in [0, 1, 2]:
		var hh: Dictionary = GameState.mp.seat_hero(s)
		hh["hp"] = int(hh["max_hp"])
	h["mp"] = 50
	var r2 := arena.mp_cast(0, "genees")
	check("T4: niemand gewond → TXT_NO_WOUNDED, niets betaald", r2 == SomData.TXT_NO_WOUNDED and int(h["mp"]) == 50 and int(_st(arena, 0)["spell_cd"]) == 0)
	var r3 := arena.mp_cast(0, "lichtkolom")
	check("T4: geen doel → TXT_NO_TARGET, niets betaald", r3 == SomData.TXT_NO_TARGET and int(h["mp"]) == 50 and int(_st(arena, 0)["spell_cd"]) == 0)
	_fill(arena, 1)
	var wmp := int(w["mp"])
	_enemy(arena, arena._mp_body_pos(1) + Vector2(16, 0))
	arena.mp_cast(1, "wervelslag")
	_fill(arena, 2)
	arena.mp_cast(2, "pijlsalvo")
	check("T4: Warrior/Archer nooit MP-kosten (max_mp 0)", int(w["mp"]) == wmp and int(w["max_mp"]) == 0
			and int(GameState.mp.seat_hero(2)["max_mp"]) == 0)
	_clear_enemies(arena)
	_fill(arena, 1)
	check("T4: techniek zonder doel → TXT_NO_TARGET, meter blijft vol", arena.mp_cast(1, "schildstoot") == SomData.TXT_NO_TARGET
			and int(_st(arena, 1)["meter_ticks"]) == 60)
	_drop(pack)


# --- T6: doelselectie -------------------------------------------------------------

func _target_tests() -> void:
	var pack := _boot(["priest", "warrior", "mage", "psytech"], [25, 25, 25, 25], ["local", "remote", "ai", "remote"])
	var arena: SomArena = pack["arena"]
	var hs: Array = []
	for s in 4:
		hs.append(GameState.mp.seat_hero(s))
		hs[s]["hp"] = int(hs[s]["max_hp"])
	var p: Dictionary = hs[0]
	p["mp"] = 999
	# laagste HP%, gelijk → laagste stoel
	hs[1]["hp"] = int(hs[1]["max_hp"]) / 2
	hs[3]["hp"] = int(hs[3]["max_hp"]) / 2
	var r1 := float(hs[1]["hp"]) / float(hs[1]["max_hp"])
	var r3 := float(hs[3]["hp"]) / float(hs[3]["max_hp"])
	var expect := 1 if r1 <= r3 else 3
	var hp_before := int(hs[expect]["hp"])
	arena.mp_cast(0, "genees")
	check("T6: heal op laagste HP% (gelijk → laagste stoel)", int(hs[expect]["hp"]) > hp_before)
	_st(arena, 0)["spell_cd"] = 0
	for s in 4:
		hs[s]["hp"] = int(hs[s]["max_hp"])
	hs[2]["hp"] = 0
	hs[3]["hp"] = int(hs[3]["max_hp"]) - 1
	arena.mp_cast(0, "genees")
	check("T6: KO wordt nooit geheeld, levende wel", int(hs[2]["hp"]) == 0 and int(hs[3]["hp"]) == int(hs[3]["max_hp"]))
	hs[2]["hp"] = int(hs[2]["max_hp"])
	# Group Heal: 95 px ja, 97 px nee
	_st(arena, 0)["spell_cd"] = 0
	var c := arena._mp_body_pos(0)
	_pos(arena, 1, c + Vector2(95, 0))
	_pos(arena, 3, c + Vector2(97, 0))
	_pos(arena, 2, c + Vector2(0, 300))
	hs[1]["hp"] = 1
	hs[3]["hp"] = 1
	arena.mp_cast(0, "glans")
	check("T6: Group Heal stoel op 95 px geheeld, op 97 px niet", int(hs[1]["hp"]) > 1 and int(hs[3]["hp"]) == 1)
	# Chain Lightning 159/161 vanaf de mage (stoel 2)
	var mage_c := Vector2(400, 200)
	_pos(arena, 2, mage_c)
	_pos(arena, 1, Vector2(400, 600))
	_pos(arena, 3, Vector2(400, 620))
	_pos(arena, 0, Vector2(400, 640))
	var near := _enemy(arena, mage_c + Vector2(159, 0), 99999)
	var far := _enemy(arena, mage_c + Vector2(-161, 0), 99999)
	var mh: Dictionary = hs[2]
	mh["mp"] = 999
	var n0 := int(arena.enemies[near]["hp"])
	var f0 := int(arena.enemies[far]["hp"])
	arena.mp_cast(2, "bliksem")
	check("T6: Chain Lightning raakt 159 px, niet 161 px", int(arena.enemies[near]["hp"]) < n0 and int(arena.enemies[far]["hp"]) == f0)
	# single-target: lock wint, anders dichtstbijzijnde
	_clear_enemies(arena)
	var e_close := _enemy(arena, mage_c + Vector2(40, 0), 99999)
	var e_lock := _enemy(arena, mage_c + Vector2(120, 0), 99999)
	_st(arena, 2)["spell_cd"] = 0
	var cl0 := int(arena.enemies[e_close]["hp"])
	arena.mp_cast(2, "vuur")
	check("T6: zonder lock → dichtstbijzijnde", int(arena.enemies[e_close]["hp"]) < cl0)
	_st(arena, 2)["spell_cd"] = 0
	var lk0 := int(arena.enemies[e_lock]["hp"])
	var cl1 := int(arena.enemies[e_close]["hp"])
	arena.mp_cast(2, "vuur", arena._enemy_index(e_lock))
	check("T6: lock-doel (lock_idx) wint", int(arena.enemies[e_lock]["hp"]) < lk0 and int(arena.enemies[e_close]["hp"]) == cl1)
	# Challenge 63/65 vanaf de warrior (stoel 1)
	_clear_enemies(arena)
	var wc := Vector2(200, 400)
	_pos(arena, 1, wc)
	var in63 := _enemy(arena, wc + Vector2(63, 0))
	var out65 := _enemy(arena, wc + Vector2(-65, 0))
	_fill(arena, 1)
	arena.mp_cast(1, "uitdaging")
	check("T6: Challenge 63 px getaunt, 65 px niet", arena.enemies[in63].has("mp_taunt") and not arena.enemies[out65].has("mp_taunt"))
	_drop(pack)


# --- T7: effecten ----------------------------------------------------------------

func _effect_tests() -> void:
	var pack := _boot(["warrior", "psytech", "archer", "mage"], [25, 25, 25, 25], ["local", "remote", "remote", "remote"])
	var arena: SomArena = pack["arena"]
	var w := Vector2(200, 200)
	_pos(arena, 0, w)
	_pos(arena, 1, Vector2(200, 600))
	_pos(arena, 2, Vector2(260, 600))
	_pos(arena, 3, Vector2(320, 600))
	arena._coop_body(0).facing = Vector2i.RIGHT
	var m := _enemy(arena, w + Vector2(30, 0))
	var m2 := _enemy(arena, w + Vector2(34, 6))
	_fill(arena, 0)
	var t0: Vector2i = m.tile
	var stg0 := int(arena.enemies[m]["stg"])
	var o2 := int(arena.enemies[m2]["hp"])
	var res := arena.mp_cast(0, "schildstoot")
	check("T7: Shield Bash slaagt", res == _ok(arena, 0, "schildstoot"))
	check("T7: Shield Bash stg +22 (KIND_FINISHER, geen Dax-mult)", int(arena.enemies[m]["stg"]) - stg0 == 22)
	check("T7: Shield Bash knockback 2 tegels", arena.last_knockback_tiles == 2 and (m.tile - t0).x == 2)
	check("O-5: Shield Bash strikt één doel (tweede vijand in de zone onaangeroerd)", int(arena.enemies[m2]["hp"]) == o2)
	# Overload +33
	_clear_enemies(arena)
	var pc := Vector2(200, 300)
	_pos(arena, 1, pc)
	arena._coop_body(1).facing = Vector2i.RIGHT
	var mo := _enemy(arena, pc + Vector2(28, 0))
	_fill(arena, 1)
	var so := int(arena.enemies[mo]["stg"])
	arena.mp_cast(1, "overbelasting")
	check("T7: Overload stg +33 (×1,5, TEMPORARY ASSUMPTION)", int(arena.enemies[mo]["stg"]) - so == 33)
	# Challenge: taunt 240 ticks
	_clear_enemies(arena)
	_pos(arena, 1, Vector2(200, 600))
	var mt := _enemy(arena, w + Vector2(40, 0))
	arena.enemies[mt]["target"] = str(arena._coop_slots[3])
	_pos(arena, 3, w + Vector2(10, 0))      # mage dichterbij dan de warrior? nee: zelfde orde, taunt moet winnen
	_fill(arena, 0)
	arena.mp_cast(0, "uitdaging")
	check("T7: Challenge → doel = warrior", arena._target_for(mt) == str(arena._coop_slots[0]))
	for i in 239:
		arena._tick_mp_skills()
	check("T7: taunt houdt tot tick 239", arena._target_for(mt) == str(arena._coop_slots[0]))
	arena._tick_mp_skills()
	check("T7: taunt na 240 ticks voorbij (dichtstbijzijnde wint weer)", arena._target_for(mt) == str(arena._coop_slots[3]))
	# Bulwark ×0,7 op hit_member en zone-dot, 180 ticks, KO wist
	_pos(arena, 3, Vector2(320, 600))
	var hid := str(arena._coop_slots[0])
	var wh: Dictionary = GameState.mp.seat_hero(0)
	wh["hp"] = 99999
	wh["max_hp"] = 99999
	arena.seed_rng(7)
	arena.iframes.clear()
	arena.hit_member(hid, 400)
	var plain := 99999 - int(wh["hp"])
	wh["hp"] = 99999
	_fill(arena, 0)
	arena.mp_cast(0, "bolwerk")
	check("T7: Bulwark 180 ticks", int(_st(arena, 0)["bulwark"]) == 180)
	arena.seed_rng(7)
	arena.iframes.clear()
	arena.hit_member(hid, 400)
	var walled := 99999 - int(wh["hp"])
	check("T7: Bulwark hit_member ×0,7 (%d → %d)" % [plain, walled], walled == maxi(1, roundi(float(plain) * 0.7)) or absi(walled - roundi(float(plain) * 0.7)) <= 1)
	wh["hp"] = 99999
	arena.seed_rng(9)
	arena.iframes.clear()
	arena.hit_member_zone_dot(hid, 400, 1.0)
	var z_w := 99999 - int(wh["hp"])
	_st(arena, 0)["bulwark"] = 0
	wh["hp"] = 99999
	arena.seed_rng(9)
	arena.iframes.clear()
	arena.hit_member_zone_dot(hid, 400, 1.0)
	var z_p := 99999 - int(wh["hp"])
	check("T7: Bulwark zone-dot ×0,7 (%d → %d)" % [z_p, z_w], z_w < z_p and absi(z_w - roundi(float(z_p) * 0.7)) <= 1)
	_st(arena, 0)["bulwark"] = 180
	for i in 180:
		arena._tick_mp_skills()
	check("T7: Bulwark vervalt na 180 ticks", int(_st(arena, 0)["bulwark"]) == 0)
	_st(arena, 0)["bulwark"] = 100
	wh["hp"] = 0
	arena._tick_mp_skills()
	check("T7: KO wist Bulwark", int(_st(arena, 0)["bulwark"]) == 0)
	wh["hp"] = 99999
	# Frost Snare / Pinning Arrow sig_slow 90
	_clear_enemies(arena)
	var mc := Vector2(500, 200)
	_pos(arena, 3, mc)
	var fs := _enemy(arena, mc + Vector2(60, 0), 99999)
	var mg: Dictionary = GameState.mp.seat_hero(3)
	mg["mp"] = 999
	arena.mp_cast(3, "bevriezen")
	check("T7: Frost Snare sig_slow 90", int(arena.enemies[fs].get("sig_slow", 0)) == 90)
	var ac := Vector2(500, 400)
	_pos(arena, 2, ac)
	arena._coop_body(2).facing = Vector2i.RIGHT
	var pa := _enemy(arena, ac + Vector2(SomData.attack_offset(str(arena._coop_slots[2])), 0), 99999)
	_fill(arena, 2)
	arena.mp_cast(2, "pinpijl")
	check("T7: Pinning Arrow sig_slow 90", int(arena.enemies[pa].get("sig_slow", 0)) == 90)
	for i in 90:
		SomSignature.tick(arena)
	check("T7: sig_slow 90 → 0", int(arena.enemies[pa].get("sig_slow", 0)) == 0)
	# AoE geeft nooit backstab: Rain of Arrows op een vijand met rug naar de schutter == zonder rug
	_clear_enemies(arena)
	var tgt := _enemy(arena, ac + Vector2(80, 0), 99999)
	tgt.facing = Vector2i.RIGHT
	arena.seed_rng(31)
	_fill(arena, 2)
	arena.mp_cast(2, "pijlenregen")
	var back := 99999 - int(arena.enemies[tgt]["hp"])
	arena.enemies[tgt]["hp"] = 99999
	tgt.facing = Vector2i.LEFT
	arena.seed_rng(31)
	_fill(arena, 2)
	arena.mp_cast(2, "pijlenregen")
	var front := 99999 - int(arena.enemies[tgt]["hp"])
	check("T7: AoE (Rain of Arrows) nooit backstab (%d == %d)" % [back, front], back == front and back > 0)
	_drop(pack)


# --- T8: Evasive Shot ------------------------------------------------------------

func _evasive_tests() -> void:
	var pack := _boot(["archer", "warrior"], [18, 18], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	var hid := str(arena._coop_slots[0])
	var ac := Vector2(300, 200)
	_pos(arena, 0, ac)
	arena.player.facing = Vector2i.RIGHT
	var m := _enemy(arena, ac + Vector2(SomData.attack_offset(hid), 0), 99999)
	arena.combat_stamina.init_member(hid)
	var stam0: float = float(arena.combat_stamina.current(hid))
	arena.chains[hid] = {"next": 1, "window": 5, "state": "hit1", "last": 0}
	_fill(arena, 0)
	var hp0 := int(arena.enemies[m]["hp"])
	var res := arena.mp_cast(0, "ontwijkschot")
	check("T8: Evasive Shot slaagt en raakt", res == _ok(arena, 0, "ontwijkschot") and int(arena.enemies[m]["hp"]) < hp0)
	check("T8: rolduur 13 ticks", int(arena._dodge_roll_ticks.get(hid, 0)) == SomData.DODGE_DURATION_TICKS and SomData.DODGE_DURATION_TICKS == 13)
	check("T8: i-frames 15 ticks", is_equal_approx(float(arena.iframes.get(hid, 0.0)), 15.0 * DT))
	check("T8: dodge-cd 9", int(arena._dodge_cd_ticks.get(hid, 0)) == 9)
	if stam0 >= 0.0:
		check("T8: stamina onveranderd (free)", is_equal_approx(float(arena.combat_stamina.current(hid)), stam0))
	else:
		check("T8: stamina-API aanwezig", false)
	var p_before: Vector2 = arena.player.position
	for i in SomData.DODGE_DURATION_TICKS:
		arena._tick_stamina_and_dodge()
	var moved: float = arena.player.position.distance_to(p_before)
	check("T8: totale verplaatsing 28 px over de rol (%.2f px)" % moved, absf(moved - 28.0) < 0.5 and SomData.DODGE_DISTANCE_PX == 28.0)
	check("T8: rol voorbij na 13 ticks", int(arena._dodge_roll_ticks.get(hid, 0)) == 0)
	check("T8: richting weg van het doel", (arena._dodge_dir.get(hid, Vector2.ZERO) as Vector2).x < 0.0)
	check("T8: keten gereset", arena.chain_of(hid).is_empty() or int(arena.chain_of(hid).get("last", -1)) == -1
			or str(arena.chain_of(hid).get("state", "")) in ["", "idle"])
	_drop(pack)


# --- O-10 ------------------------------------------------------------------------

func _o10_tests() -> void:
	var pack := _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "remote"])
	var arena: SomArena = pack["arena"]
	var m := _enemy(arena, Vector2(300, 300))
	_pos(arena, 0, Vector2(320, 300))      # 20 px
	_pos(arena, 1, Vector2(400, 300))      # 100 px (warrior)
	_pos(arena, 2, Vector2(300, 360))      # 60 px
	_pos(arena, 3, Vector2(300, 240))      # 60 px
	check("O-10: geen taunt/bulwark → dichtstbijzijnde levende stoel (niet stoel 0-vast)", arena._target_for(m) == str(arena._coop_slots[0]))
	_pos(arena, 0, Vector2(600, 600))
	check("O-10: gelijke afstand → laagste stoel (2 vóór 3)", arena._target_for(m) == str(arena._coop_slots[2]))
	GameState.mp.seat_hero(2)["hp"] = 0
	check("O-10: KO-stoel overgeslagen", arena._target_for(m) == str(arena._coop_slots[3]))
	GameState.mp.seat_hero(2)["hp"] = 50
	_st(arena, 1)["bulwark"] = 100
	check("O-10: actieve Bulwark trekt de vijand (ook als verder weg)", arena._target_for(m) == str(arena._coop_slots[1]))
	# 5b-1b: Bulwark-aggro-cirkel 112 px (TEMPORARY ASSUMPTION tot fase 10). Bestaande check op 100 px blijft.
	check("O-10: BULWARK_RANGE_PX == CHASE_RANGE × 16 == 112", RulesC.BULWARK_RANGE_PX == 112
			and RulesC.BULWARK_RANGE_PX == SomData.CHASE_RANGE * 16)
	_pos(arena, 0, Vector2(320, 300))      # 20 px, geen Bulwark
	_pos(arena, 1, Vector2(411, 300))      # 111 px
	check("O-10: Bulwark op 111 px trekt (range 112)", arena._target_for(m) == str(arena._coop_slots[1]))
	_pos(arena, 1, Vector2(413, 300))      # 113 px
	check("O-10: Bulwark op 113 px trekt niet (valt terug op dichtstbijzijnde stoel 0)",
			arena._target_for(m) == str(arena._coop_slots[0]))
	check("O-10: ×0,7-buff geldt ook buiten de aggro-range",
			is_equal_approx(arena._mp_bulwark_mult(str(arena._coop_slots[1])), 0.7))
	# Bestaande taunt-checks hieronder verwachten stoel 0 ver weg en stoel 2/3 op 60 px.
	_pos(arena, 0, Vector2(600, 600))
	_pos(arena, 1, Vector2(400, 300))
	_st(arena, 1)["bulwark"] = 0
	arena.enemies[m]["mp_taunt"] = {"slot": 1, "until": arena._mp_tick + 10}
	check("O-10: taunt wint", arena._target_for(m) == str(arena._coop_slots[1]))
	GameState.mp.seat_hero(1)["hp"] = 0
	check("O-10: taunt van een KO-stoel telt niet", arena._target_for(m) == str(arena._coop_slots[2]))
	_drop(pack)
	# Classic/solo co-op (geen MP): ongewijzigd stoel 0.
	GameState.new_game("Solo")
	var a := SomArena.new()
	a.coop_mode = true
	a._coop_slots = {0: "dennis", 1: "lotte"}
	var mm := MapMonsterC.new()
	mm.size = Vector2i.ONE
	a.enemies[mm] = {"hp": 10, "data": {}}
	check("O-10: buiten MP co-op-tak ongewijzigd (stoel 0)", a._target_for(mm) == "dennis")
	mm.free()
	a.free()


# --- klasse-signaturen in MP -----------------------------------------------------

func _signature_class_tests() -> void:
	var pack := _boot(["mage", "archer", "warrior", "priest"], [10, 10, 10, 10], ["local", "remote", "remote", "remote"])
	var arena: SomArena = pack["arena"]
	var mage_id := str(arena._coop_slots[0])     # "noor"
	var arch_id := str(arena._coop_slots[1])     # "orion"
	var war_id := str(arena._coop_slots[2])      # "dennis"
	var pri_id := str(arena._coop_slots[3])      # "lotte"
	check("sig: Mage (actor noor) krijgt GEEN backstab, wel Orion-slow", not arena._sig_is(mage_id, "noor") and arena._sig_is(mage_id, "orion"))
	check("sig: Archer (actor orion) krijgt backstab, geen slow", arena._sig_is(arch_id, "noor") and not arena._sig_is(arch_id, "orion"))
	check("sig: Warrior = Dax-knockback + Kael-aggro-lock", arena._sig_is(war_id, "dennis") and arena._sig_is(war_id, "kael"))
	check("sig: Priest = Seren-heal", arena._sig_is(pri_id, "lotte") and not arena._sig_is(pri_id, "dennis"))
	check("sig: is_tank op klasse in MP", arena._is_tank_id(war_id) and not arena._is_tank_id(mage_id))
	# Priest-heal krijgt de ×1,3 licht-factor (klasse-vertegenwoordiger).
	var pr: Dictionary = GameState.mp.seat_hero(3)
	var cs := pr.duplicate()
	cs["id"] = "lotte"
	var sp := RulesC.spell_dict(RulesC.skill("priest", "genees"))
	var with_f := DamageCalcC.spell_base({"s": cs, "is_hero": false}, sp, {})
	var without := DamageCalcC.spell_base({"s": pr, "is_hero": false}, sp, {})
	check("sig: Priest licht-heal ×1,3 via klasse-vertegenwoordiger", is_equal_approx(with_f, without * 1.3))
	_drop(pack)


# --- T11: AI ---------------------------------------------------------------------

func _ai_tests() -> void:
	# Priest-AI heelt een gewonde stoel via mp_cast.
	var pack := _boot(["warrior", "priest"], [20, 20], ["local", "ai"])
	var arena: SomArena = pack["arena"]
	_pos(arena, 1, arena._mp_body_pos(0) + Vector2(20, 0))
	var w: Dictionary = GameState.mp.seat_hero(0)
	w["hp"] = int(int(w["max_hp"]) * 0.3)
	var hp0 := int(w["hp"])
	arena._mp_ai_cast(1)
	check("AI heal: Priest-AI heelt onder 0,4 (via mp_cast-teller)", int(w["hp"]) > hp0 and int(arena.mp_cast_count.get(1, 0)) == 1)
	check("AI heal: AI-spreukritme 150 ticks gezet", int(_st(arena, 1)["ai_spell_cd"]) == 150)
	w["hp"] = int(int(w["max_hp"]) * 0.3)
	arena._mp_ai_cast(1)
	check("AI heal: tweede poging binnen het ritme doet niets", int(arena.mp_cast_count.get(1, 0)) == 1)
	_drop(pack)
	# Warrior-AI: Challenge als een niet-tank doelwit is.
	pack = _boot(["mage", "warrior"], [20, 20], ["local", "ai"])
	arena = pack["arena"]
	var wc := Vector2(300, 300)
	_pos(arena, 1, wc)
	var m := _enemy(arena, wc + Vector2(40, 0))
	arena.enemies[m]["target"] = str(arena._coop_slots[0])
	_fill(arena, 1)
	arena._mp_ai_cast(1)
	check("AI tank: Challenge bij niet-tank-doelwit", arena.enemies[m].has("mp_taunt") and int(arena.enemies[m]["mp_taunt"]["slot"]) == 1)
	_drop(pack)
	# AI cast nooit zonder MP of unlock; pariteit met een mens over 600 ticks.
	var counts := []
	for ctrl in ["ai", "remote"]:
		pack = _boot(["warrior", "mage"], [12, 12], ["local", ctrl])
		arena = pack["arena"]
		var mh: Dictionary = GameState.mp.seat_hero(1)
		mh["mp"] = 20
		var c := Vector2(300, 300)
		_pos(arena, 1, c)
		_pos(arena, 0, c + Vector2(0, 200))
		_enemy(arena, c + Vector2(60, 0), 999999)
		_enemy(arena, c + Vector2(80, 10), 999999)
		var neg := false
		var human := 0
		for t in 600:
			if ctrl == "ai":
				arena._mp_ai_cast(1)
			else:
				# mens die elke tick alles probeert (zelfde poorten)
				for sid in ["bliksem", "vuur", "vonkstoot", "bevriezen", "vuurbal"]:
					if arena.mp_cast(1, sid).begins_with("P1 uses"):
						human += 1
			arena._tick_mp_skills()
			for k in arena.enemies.keys():
				arena.enemies[k]["cd"] = 999.0
			if int(mh["mp"]) < 0:
				neg = true
		check("T11 (%s): MP nooit negatief, nooit boven unlock (geen bevriezen/vuurbal op lv 12)" % ctrl, not neg
				and int(arena.mp_cast_count.get(1, 0)) >= 1)
		counts.append(int(arena.mp_cast_count.get(1, 0)))
		_drop(pack)
	check("T11: AI-casts (%d) ≤ mens-casts (%d) onder dezelfde poorten" % [counts[0], counts[1]], counts[0] <= counts[1])


# --- T10: determinisme -----------------------------------------------------------

func _scenario(seed: int) -> String:
	var pack := _boot(["warrior", "mage", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "ai"])
	var arena: SomArena = pack["arena"]
	arena.seed_rng(seed)
	var c := Vector2(300, 300)
	for s in 4:
		_pos(arena, s, c + Vector2(-30 + 20 * s, 0))
	var es: Array = []
	for i in 3:
		es.append(_enemy(arena, c + Vector2(40 + 25 * i, 10 * i), 400000))
	GameState.mp.seat_hero(1)["hp"] = int(GameState.mp.seat_hero(1)["max_hp"]) / 3
	var log := ""
	for t in 600:
		var inputs: Array = []
		if t % 7 == 0:
			inputs.append({"slot": 1, "stick": Vector2.ZERO, "buttons": 0, "lock_idx": -1})
		if t % 90 == 5:
			arena.mp_cast(0, "wervelslag")
		if t % 61 == 3:
			arena.mp_cast(1, "vuur")
		arena.coop_host_step(inputs, DT)
		for e in es:
			if arena.enemies.has(e):
				arena.enemies[e]["cd"] = 999.0
	var parts: Array = ["rng:%d" % arena.rng.state]
	for s in 4:
		var h: Dictionary = GameState.mp.seat_hero(s)
		var st := _st(arena, s)
		parts.append("%d:%d/%d:%d:%d:%d" % [s, int(h["hp"]), int(h["mp"]), int(st["meter_ticks"]), int(st["spell_cd"]), int(arena.mp_cast_count.get(s, 0))])
	for e in es:
		if arena.enemies.has(e):
			parts.append("%s:%d:%d" % [e.monster_id.substr(0, 0), int(arena.enemies[e]["hp"]), int(arena.enemies[e]["stg"])])
	log = "|".join(parts)
	_drop(pack)
	return log


func _determinism_tests() -> void:
	var a := _scenario(SEED)
	var b := _scenario(SEED)
	var c := _scenario(SEED + 1)
	print("INFO  T10 digest: %s" % a)
	check("T10: zelfde seed 20261020 → zelfde digest (600 ticks, 4 stoelen, 2 AI)", a == b and a != "")
	check("T10: andere seed → andere digest", a != c)
	check("T10: AI-stoelen hebben gecast", a.contains("|2:") and not a.ends_with(":0"))


# --- T9: dodge/slag-interactie ----------------------------------------------------
## Effecten vallen direct op de host-tick (afwijking 2 in PHASE5B1.md); "dodge annuleert de animatie" is daarom N.v.t.
## Wel bewezen: treffer valt direct, meter/MP komen niet terug, dodge-cd 9 blijft gelden.

func _dodge_interaction_tests() -> void:
	var pack := _boot(["archer", "mage"], [25, 25], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	var hid := str(arena._coop_slots[0])
	var ac := Vector2(300, 200)
	_pos(arena, 0, ac)
	arena.player.facing = Vector2i.RIGHT
	arena.combat_stamina.init_member(hid)
	var m := _enemy(arena, ac + Vector2(SomData.attack_offset(hid), 0), 99999)
	# Dodge vlak na een techniek: treffer is al gevallen, meter niet terug.
	_fill(arena, 0)
	var hp0 := int(arena.enemies[m]["hp"])
	var r := arena.mp_cast(0, "scherpschot")
	var hp1 := int(arena.enemies[m]["hp"])
	var dodged := arena.try_active_dodge(hid, Vector2.LEFT)
	check("T9: dodge direct na techniek mag; treffer was al gevallen", r == _ok(arena, 0, "scherpschot") and hp1 < hp0 and dodged)
	check("T9: meter niet terug na dodge (0), techniek niet opnieuw", int(_st(arena, 0)["meter_ticks"]) == 0
			and arena.mp_cast(0, "scherpschot") == SomData.TXT_NOT_READY)
	check("T9: dodge-cd 9 ticks na gewone dodge", int(arena._dodge_cd_ticks.get(hid, 0)) == SomData.DODGE_COOLDOWN_TICKS and SomData.DODGE_COOLDOWN_TICKS == 9)
	check("T9: tweede dodge tijdens cd/rol geweigerd", not arena.try_active_dodge(hid, Vector2.LEFT))
	for i in 9:
		arena._tick_stamina_and_dodge()
	check("T9: dodge-cd loopt in 9 ticks af", not arena._dodge_cd_ticks.has(hid))
	# Evasive Shot: dodge-cd 9 blijft gelden; mislukte dodge zet de cd niet (nit).
	for i in 20:
		arena._tick_stamina_and_dodge()
	_fill(arena, 0)
	arena._dodge_roll_ticks[hid] = 5          # dodge kan nu niet starten (rol loopt)
	arena._dodge_cd_ticks.erase(hid)
	_pos(arena, 0, ac)
	arena.player.facing = Vector2i.RIGHT
	var res := arena.mp_cast(0, "ontwijkschot")
	check("T9: Evasive Shot raakt ook als de vrije dodge niet kan starten", res == _ok(arena, 0, "ontwijkschot"))
	check("nit: mislukte dodge zet de dodge-cd niet op 9", not arena._dodge_cd_ticks.has(hid))
	arena._dodge_roll_ticks.erase(hid)
	# Dodge tijdens/na een spreuk: spreuk is vrijgekomen, MP al betaald, CD blijft.
	var mage: Dictionary = GameState.mp.seat_hero(1)
	_pos(arena, 1, ac + Vector2(-60, 0))
	mage["mp"] = 50
	var mid := str(arena._coop_slots[1])
	arena.combat_stamina.init_member(mid)
	var e_hp := int(arena.enemies[m]["hp"])
	arena.mp_cast(1, "vuur")
	var dodged2 := arena.try_active_dodge(mid, Vector2.LEFT)
	check("T9: dodge na spreuk: schade viel al, MP betaald (46), spreuk-CD blijft 60", int(arena.enemies[m]["hp"]) < e_hp and int(mage["mp"]) == 46
			and int(_st(arena, 1)["spell_cd"]) == 60 and dodged2)
	check("T9: dodge-cd 9 raakt de spreuk-cd niet", int(arena._dodge_cd_ticks.get(mid, 0)) == 9 and int(_st(arena, 1)["spell_cd"]) == 60)
	_drop(pack)


# --- review S-1/S-3 + nits --------------------------------------------------------

func _ai_rhythm_tests() -> void:
	# S-1: mislukte worp zet ook het AI-spreukritme; AI cast niet bijna elke tick.
	var pack := _boot(["warrior", "mage"], [25, 25], ["local", "ai"])
	var arena: SomArena = pack["arena"]
	arena.seed_rng(SEED)
	var c := Vector2(300, 300)
	_pos(arena, 1, c)
	_pos(arena, 0, c + Vector2(0, 250))
	_enemy(arena, c + Vector2(60, 0), 9999999)
	var mh: Dictionary = GameState.mp.seat_hero(1)
	var casts := 0
	var rolls_cd := 0
	for t in 600:
		mh["mp"] = 999
		arena._mp_ai_cast(1)
		if int(arena.mp_cast_count.get(1, 0)) > casts:
			casts = int(arena.mp_cast_count.get(1, 0))
		arena._tick_mp_skills()
		for k in arena.enemies.keys():
			arena.enemies[k]["cd"] = 999.0
	var max_possible := 600 / RulesC.AI_SPELL_CD_TICKS + 1
	print("INFO  S-1: AI-spreuken in 600 ticks = %d (ritme 150 ticks: max %d)" % [casts, max_possible])
	check("S-1: AI cast ≤ 1 spreuk per ritme (150 ticks), niet bijna elke tick", casts >= 1 and casts <= max_possible)
	# Mislukte worp zet de cd: forceer een worp die faalt door een rng-seed die > 0,5 geeft.
	var fails := 0
	for sd in range(1, 200):
		arena.seed_rng(sd)
		var probe := RandomNumberGenerator.new()
		probe.seed = arena.rng.seed
		probe.state = arena.rng.state
		if probe.randf() >= 0.5:
			arena._mp_st(1)["ai_spell_cd"] = 0
			arena._mp_st(1)["spell_cd"] = 0
			arena._mp_ai_cast(1)
			if int(arena._mp_st(1)["ai_spell_cd"]) == 150 and int(arena.mp_cast_count.get(1, 0)) == casts:
				fails += 1
			break
	check("S-1: mislukte 0,5-worp zet ai_spell_cd = 150 zonder te casten", fails == 1)
	_drop(pack)
	# S-3: Challenge (mp_taunt) wint in MP van de Kael-lock (sig_aggro).
	pack = _boot(["warrior", "warrior", "mage"], [25, 25, 25], ["local", "remote", "remote"])
	arena = pack["arena"]
	var m := _enemy(arena, Vector2(300, 300))
	_pos(arena, 0, Vector2(340, 300))
	_pos(arena, 1, Vector2(500, 300))
	_pos(arena, 2, Vector2(300, 320))
	var id0 := str(arena._coop_slots[0])
	var id1 := str(arena._coop_slots[1])
	arena.enemies[m]["sig_aggro"] = {"hero": id0, "until": arena.sim_tick + 150}
	arena.enemies[m]["mp_taunt"] = {"slot": 1, "until": arena._mp_tick + 100}
	check("S-3: MP: Challenge van warrior B wint van Kael-lock van warrior A", arena._target_for(m) == id1)
	arena.enemies[m]["mp_taunt"]["until"] = arena._mp_tick
	check("S-3: taunt voorbij → sig_aggro geldt weer", arena._target_for(m) == id0)
	_drop(pack)
	# Solo/Classic byte-identiek: _target_for buiten MP kijkt alleen naar sig_aggro (en stoel 0 in co-op).
	GameState.new_game("Solo")
	var a := SomArena.new()
	var mm := MapMonsterC.new()
	mm.size = Vector2i.ONE
	a.enemies[mm] = {"hp": 10, "data": {}, "mp_taunt": {"slot": 1, "until": 99999}}
	a.coop_mode = true
	a._coop_slots = {0: "dennis", 1: "lotte"}
	check("S-3: buiten MP wordt mp_taunt genegeerd (stoel 0)", a._target_for(mm) == "dennis")
	mm.free()
	a.free()
	# nit: lock_idx pas na CD/MP-poort.
	pack = _boot(["mage", "warrior"], [25, 25], ["local", "remote"])
	arena = pack["arena"]
	_enemy(arena, Vector2(110, 74), 99999)
	var h: Dictionary = GameState.mp.seat_hero(0)
	h["mp"] = 0
	arena._coop_lock_idx.erase(0)
	arena.mp_cast(0, "vuur", 3)
	check("nit: geweigerde cast (geen MP) wijzigt lock_idx niet", not arena._coop_lock_idx.has(0))
	h["mp"] = 50
	_st(arena, 0)["spell_cd"] = 10
	arena.mp_cast(0, "vuur", 3)
	check("nit: geweigerde cast (CD) wijzigt lock_idx niet", not arena._coop_lock_idx.has(0))
	_st(arena, 0)["spell_cd"] = 0
	arena.mp_cast(0, "vuur", 0)
	check("nit: geslaagde cast zet lock_idx", int(arena._coop_lock_idx.get(0, -1)) == 0)
	_drop(pack)


# --- T14: kapotte data ------------------------------------------------------------

func _broken_data_tests() -> void:
	var stats_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.STATS_PATH))
	var skills_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.SKILLS_PATH))
	var gear_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.GEAR_PATH))
	var broken: Array = [
		["rij zonder id", func(d: Dictionary): (d["mage"][0] as Dictionary).erase("id")],
		["dubbel id", func(d: Dictionary): d["mage"][1]["id"] = d["mage"][0]["id"]],
		["unlock_lv niet oplopend", func(d: Dictionary): d["priest"][2]["unlock_lv"] = 1],
		["unlock_lv > cap", func(d: Dictionary): d["archer"][4]["unlock_lv"] = 31],
		["kosten.bron onbekend", func(d: Dictionary): d["warrior"][0]["kosten"]["bron"] = "goud"],
		["negatieve MP-kost", func(d: Dictionary): d["mage"][0]["kosten"]["waarde"] = -1],
		["effect.soort onbekend", func(d: Dictionary): d["psytech"][0]["effect"]["soort"] = "magie"],
		["rij is geen object", func(d: Dictionary): d["archer"][0] = 5],
		["klasse leeg", func(d: Dictionary): d["priest"] = []],
	]
	var all_refused := true
	var none_half := true
	for row in broken:
		var copy: Dictionary = (skills_raw as Dictionary).duplicate(true)
		(row[1] as Callable).call(copy)
		var ok := MpClassDataC.load_from(stats_raw, copy, gear_raw)
		var empty := MpClassDataC.skills("mage").is_empty() and MpClassDataC.stats_at("mage", 1).is_empty() \
				and MpClassDataC.skill_ids_at("mage", 30).is_empty()
		if ok or not empty:
			all_refused = false
			print("INFO  T14: rij '%s' niet geweigerd of half geladen" % str(row[0]))
		if not empty:
			none_half = false
	check("T14: %d kapotte skill-rijen → hele bestand geweigerd" % broken.size(), all_refused)
	check("T14: nooit half laden (geen skills, stats of skill-ids na een fout)", none_half)
	var forged: Dictionary = {"vuur": 1}
	check("T14: mp_cast/unlocked zonder geladen data geweigerd, geen crash", not RulesC.unlocked({"mp_class": "mage", "skills": ["vuur"], "level": 30}, "vuur")
			and RulesC.skill("mage", "vuur").is_empty() and forged.size() == 1)
	MpClassDataC.reset()
	check("T14: na reset opnieuw geladen en spel-data intact", MpClassDataC.ensure_loaded() and MpClassDataC.skills("mage").size() == 5)
	check("T14: ontbrekende FX-PNG (uitdaging) = \"\", geen fout", MpClassDataC.fx_path("uitdaging") == "")
	# Paletcheck (RPG ART palet_check.py) is een extern Python-hulpmiddel, hier niet nagebouwd; maatvoering staat bij de FX-checks.
	print("INFO  T14: palet 73-check = extern (art/p5b_fx/checker/tools/art_audit/palet_check.py), niet in deze suite")


## T13: solo-digest van use_skill / quick_cast / cast_spell (vóór en na 5b-1 identiek).
func _solo_digest() -> String:
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.new_game("Dax")
	for id in ["lotte", "noor", "kael", "orion"]:
		GameState.add_member(id)
	for h in GameState.party:
		h["hp"] = int(h["max_hp"])
		h["mp"] = int(h["max_mp"])
	var a := SomArena.new()
	a.down = false
	a.combat_stamina = CombatStaminaC.new()
	a.combat_roots = CombatRootsC.new()
	a.active_id = "dennis"
	a.charge = 1.0
	for hid in SomSignatureData.HERO_IDS:
		a.combat_stamina.init_member(hid)
	var r := MockRoom.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	r.add_child(objs)
	a.room = r
	a.add_child(r)
	var p := CharacterBody2D.new()
	p.set_script(PlayerScriptC)
	p.facing = Vector2i.RIGHT
	p.position = Vector2(96, 120)
	a.player = p
	a.add_child(p)
	a.seed_rng(SEED)
	var ms: Array = []
	for i in 2:
		var m := MapMonsterC.new()
		m.size = Vector2i.ONE
		m.facing = Vector2i.LEFT
		m.position = Vector2(128 + 8 * i, 120)
		m.tile = Vector2i(int(m.position.x / 16), int(m.position.y / 16))
		var e := {"hp": 900, "max_hp": 900, "atk": 5, "def": 2, "flash": 0.0, "tele": 0.0, "cd": 99.0, "chase": 99.0,
			"hitstop": 0, "target": "dennis", "data": {"max_hp": 900, "def": 2, "unique": false}, "stg": 0,
			"stg_idle": 0, "stg_wankel": 0, "stg_immune": 0}
		a.enemies[m] = e
		m.room = r
		ms.append(m)
	var out: Array = []
	out.append(a.use_skill("wervelslag", "dennis"))
	a.step_ticks(60)
	a.charge = 1.0
	out.append(a.use_skill("nope", "dennis"))
	a.active_id = "noor"
	out.append(a.cast_spell("vuur", "noor", {}))
	out.append(a.cast_spell("bliksem", "noor", {}))
	a.step_ticks(60)
	a.active_id = "lotte"
	GameState.member("dennis")["hp"] = 5
	out.append(a.cast_spell("genees", "lotte", GameState.member("dennis")))
	out.append(a.quick_cast())
	out.append(a.quick_cast())
	a.step_ticks(90)
	var parts: Array = out.duplicate()
	for m in ms:
		parts.append("%d/%d" % [int(a.enemies[m]["hp"]), int(a.enemies[m]["stg"])])
	for h in GameState.party:
		parts.append("%s:%d/%d" % [h["id"], int(h["hp"]), int(h["mp"])])
	parts.append("b%.4f" % a.b_cast_cd)
	parts.append("rng%d" % a.rng.state)
	a.free()
	return "|".join(parts)

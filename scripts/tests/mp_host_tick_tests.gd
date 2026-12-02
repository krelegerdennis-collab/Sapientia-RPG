extends Node
## T1-fix: de online host tikt de wereld 1× per frame (niet 2×). Runner-only (geen tests.yml-rij).
## Meet per echt frame (SomArena._process + ActionCoopSession._host_frame) de online host tegen solo:
## stamina-regen vanaf 0 (30/60/120 frames), de 13-frame dodge-rol, vijandverplaatsing, vijand-AI-ticks en
## zone-/root-duur in echte frames. Plus: solo/Classic ongewijzigd, niet-gedreven co-op-host (alleen sim_step)
## tikt nog, en de taunt-klok (_threat_tick).
## godot --path . -- --mphosttick

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const MapMonsterC := preload("res://scripts/dungeon/map_monster.gd")
const CombatSimC := preload("res://scripts/som/combat_sim.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const GameData := preload("res://scripts/data/game_data.gd")

const DT := CombatSimC.TICK_DT
const HERO := "dennis"
const ROSTER := [
	{"slot": 0, "uid": "host", "hero_id": "dennis", "controller": "local", "room_code": "KAMER", "x": 64, "y": 80},
	{"slot": 1, "uid": "g", "hero_id": "lotte", "controller": "remote", "room_code": "KAMER", "x": 200, "y": 80},
]

var failures := 0
var passes := 0


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"

	func monsters_active() -> bool:
		return true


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
	for act in ["som_ring", "som_switch", "som_dodge", "interact", "cancel"]:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
	_compile_tests()
	_stamina_tests()
	_dodge_tests()
	_enemy_tests()
	_zone_root_tests()
	_driven_flag_tests()
	_clock_tests()
	_clear_determinism_tests()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


# --- opbouw ---------------------------------------------------------------------

## mode "solo" = geen co-op; "host" = co-op-host mét sessie die per frame _host_frame draait; "undriven" = co-op-host
## waar niemand coop_host_step aanroept (alleen sim_step).
func _boot(mode: String) -> Dictionary:
	GameState.new_game("Dax")
	GameState.add_member("lotte")
	for h in GameState.party:
		h["hp"] = int(h["max_hp"])
	var room := _Room.new()
	room.name = "TickRoom"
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
	arena.seed_rng(20261020)
	var sess: Session = null
	if mode != "solo":
		sess = Session.new()
		sess.is_host = true
		add_child(sess)
		sess.set_process(false)
		arena.setup_coop(sess, ROSTER, 0)
		sess.arena = arena
		sess.arena_drive = mode == "host"
	var ring: Node = preload("res://scripts/som/som_ring.gd").new()
	ring.arena = arena
	arena.add_child(ring)
	arena.ring = ring
	arena.active_id = HERO
	arena.combat_stamina.init_member(HERO, 0)
	return {"arena": arena, "session": sess, "room": room, "player": player, "mode": mode}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()


## Eén echt frame. solo: _process. host: _process (→ sim_step) + _host_frame (→ coop_host_step).
## undriven: alleen _process (sim_step), zoals een co-op-host zonder sessie-aandrijving.
func _frame(pack: Dictionary) -> void:
	var arena: SomArena = pack["arena"]
	arena._process(DT)
	if str(pack["mode"]) == "host":
		(pack["session"] as Session)._host_frame(DT)


func _frames(pack: Dictionary, n: int) -> void:
	for i in n:
		_frame(pack)


func _enemy(arena: SomArena, at: Vector2, cd := 100.0) -> Node:
	var m := MapMonsterC.new()
	m.size = Vector2i.ONE
	m.facing = Vector2i.LEFT
	m.position = at
	m.tile = Vector2i(int(at.x / 16), int(at.y / 16))
	m.monster_id = "t1mon"
	m.enemy_id = "dummy"
	m.moves = false
	m.room = arena.room
	m.set_process(true)
	var e := {"hp": 99999, "max_hp": 99999, "atk": 5, "def": 2, "flash": 0.0, "tele": 0.0, "cd": cd, "chase": 999.0,
		"hitstop": 0, "target": "", "exp": 0, "gold": 0, "drops": [], "pose": "idle", "pose_col": 0,
		"data": {"max_hp": 99999, "def": 2, "unique": false, "name": "Dummy"}}
	SomStagger.init_entry(e)
	arena.enemies[m] = e
	return m


func _compile_tests() -> void:
	var a := SomArena.new()
	check("compileert: coop_host_driven bestaat en staat uit", "coop_host_driven" in a and a.coop_host_driven == false)
	a.free()


# --- stamina ----------------------------------------------------------------------

func _stamina_after(mode: String, n: int) -> int:
	var pack := _boot(mode)
	_frames(pack, n)
	var v: int = (pack["arena"] as SomArena).combat_stamina.current(HERO)
	_drop(pack)
	return v


func _stamina_tests() -> void:
	for n in [30, 60, 120]:
		var want: int = mini(SomData.STAMINA_MAX, (n / SomData.STAMINA_REGEN_EVERY_TICKS) * SomData.STAMINA_REGEN_AMOUNT)
		var solo := _stamina_after("solo", n)
		var host := _stamina_after("host", n)
		print("INFO  stamina na %d frames: solo %d, host %d, model %d" % [n, solo, host, want])
		check("stamina vanaf 0 na %d frames: solo == model (%d)" % [n, want], solo == want or absi(solo - want) <= 1)
		check("stamina vanaf 0 na %d frames: online host == solo (1 tick/frame, niet 2×)" % n, host == solo)


# --- dodge-rol --------------------------------------------------------------------

func _roll(mode: String) -> Dictionary:
	var pack := _boot(mode)
	var arena: SomArena = pack["arena"]
	arena.combat_stamina.init_member(HERO)
	_frame(pack)           # klok en (host) coop_host_driven op gang
	var p0: Vector2 = arena.player.position
	var ok := arena.try_active_dodge(HERO, Vector2.RIGHT)
	var frames := 0
	while int(arena._dodge_roll_ticks.get(HERO, 0)) > 0 and frames < 60:
		_frame(pack)
		frames += 1
	var moved: float = arena.player.position.distance_to(p0)
	var iframes_left := float(arena.iframes.get(HERO, 0.0))
	_drop(pack)
	return {"ok": ok, "frames": frames, "moved": moved, "iframes": iframes_left}


func _dodge_tests() -> void:
	var s := _roll("solo")
	var h := _roll("host")
	print("INFO  dodge-rol: solo %s, host %s" % [str(s), str(h)])
	check("dodge solo: rol 13 frames, 28 px", bool(s["ok"]) and int(s["frames"]) == 13 and absf(float(s["moved"]) - 28.0) < 0.6)
	check("dodge online host: rol ook 13 frames (niet 7)", bool(h["ok"]) and int(h["frames"]) == 13)
	check("dodge online host: 28 px, gelijk aan solo", absf(float(h["moved"]) - 28.0) < 0.6 and absf(float(h["moved"]) - float(s["moved"])) < 0.01)


# --- vijand: verplaatsing en AI-ticks ------------------------------------------------

func _enemy_run(mode: String, n: int) -> Dictionary:
	var pack := _boot(mode)
	var arena: SomArena = pack["arena"]
	_frame(pack)
	var m := _enemy(arena, Vector2(240, 80), 100.0)
	m.is_moving = true
	m.target_tile = m.tile + Vector2i(12, 0)
	var x0: float = m.position.x
	var cd0 := float(arena.enemies[m]["cd"])
	var t0: int = arena.sim_tick
	_frames(pack, n)
	var out := {"moved": m.position.x - x0, "ai_ticks": (cd0 - float(arena.enemies[m]["cd"])) / DT, "sim": arena.sim_tick - t0}
	m.free()
	_drop(pack)
	return out


func _enemy_tests() -> void:
	var s := _enemy_run("solo", 30)
	var h := _enemy_run("host", 30)
	print("INFO  vijand 30 frames: solo %s, host %s" % [str(s), str(h)])
	var per_frame := MapMonsterC.WALK_SPEED * DT
	check("vijand solo: verplaatsing %.2f px na 30 frames == 30 × WALK_SPEED·dt (%.2f)" % [float(s["moved"]), 30.0 * per_frame],
			absf(float(s["moved"]) - 30.0 * per_frame) < 0.5)
	check("vijand online host: zelfde verplaatsing per frame als solo (niet 2×)", absf(float(h["moved"]) - float(s["moved"])) < 0.01)
	check("vijand-AI: host 30 ticks in 30 frames (solo %.0f)" % float(s["ai_ticks"]), roundi(float(h["ai_ticks"])) == roundi(float(s["ai_ticks"]))
			and roundi(float(h["ai_ticks"])) == 30)
	check("sim_tick loopt door op de host: +1 per frame", int(h["sim"]) == 30)
	var host_rate := float(h["ai_ticks"]) / 30.0
	print("INFO  host: %.2f wereld-tick per frame (was 1.97 vóór de fix)" % host_rate)
	check("host ≈ 1,0 tick per frame (< 1,1)", host_rate > 0.9 and host_rate < 1.1)


# --- zone- en root-duur ---------------------------------------------------------------

func _zone_root(mode: String, n: int) -> Dictionary:
	var pack := _boot(mode)
	var arena: SomArena = pack["arena"]
	_frame(pack)
	arena.combat_zones.try_spawn(0, Vector2i(900, 900), 20, 100, 1, 0.0, 1.0)
	arena.combat_roots.try_apply_root(HERO, 60)
	_frames(pack, n)
	var zl := 0
	for z in arena.combat_zones.zones_for_draw():
		zl = int(z["ticks_left"])
	var out := {"zone_left": zl, "root_left": arena.combat_roots.ticks_rooted(HERO)}
	_drop(pack)
	return out


func _zone_root_tests() -> void:
	var s := _zone_root("solo", 30)
	var h := _zone_root("host", 30)
	print("INFO  zone/root na 30 frames: solo %s, host %s" % [str(s), str(h)])
	check("zone solo: 100 → 70 na 30 frames", int(s["zone_left"]) == 70)
	check("zone online host: 70 (duurt echte frames, niet de helft)", int(h["zone_left"]) == 70)
	check("root solo: 60 → 30 na 30 frames", int(s["root_left"]) == 30)
	check("root online host: 30 (echte frames)", int(h["root_left"]) == 30)
	var h200 := _zone_root("host", 100)
	check("zone verloopt na 100 echte frames op de host", int(h200["zone_left"]) == 0 and int(h200["root_left"]) == 0)


# --- vlag en niet-gedreven host --------------------------------------------------------

func _driven_flag_tests() -> void:
	# Solo/Classic: de vlag raakt sim_step nooit.
	var solo := _boot("solo")
	var sa: SomArena = solo["arena"]
	sa.coop_host_driven = true
	var a0 := _stamina_after("solo", 40)
	_frames(solo, 40)
	check("solo: coop_host_driven heeft geen effect (coop_mode == false), stamina == solo-basis",
			sa.combat_stamina.current(HERO) == a0)
	_drop(solo)
	# Co-op-host zonder coop_host_step: sim_step tikt de wereld nog zelf.
	var und := _boot("undriven")
	var ua: SomArena = und["arena"]
	check("niet-gedreven host: coop_host_driven staat uit na setup_coop", not ua.coop_host_driven)
	_frames(und, 30)
	check("niet-gedreven host: sim_step tikt stamina zelf (30 frames → 15)", ua.combat_stamina.current(HERO) == 15)
	_drop(und)
	# Eerste coop_host_step zet de vlag; setup_coop wist hem.
	var drv := _boot("host")
	var da: SomArena = drv["arena"]
	_frame(drv)
	check("gedreven host: coop_host_step zet coop_host_driven", da.coop_host_driven)
	da.setup_coop(drv["session"], ROSTER, 0)
	check("setup_coop wist coop_host_driven", not da.coop_host_driven)
	# Gast tikt nooit (coop_host_step doet niets).
	da.coop_sim_host = false
	da.coop_host_step([], DT)
	check("gast: coop_host_step zet de vlag niet", not da.coop_host_driven)
	_drop(drv)
	# Wat in sim_step blijft: clock, iframes, charge.
	var pk := _boot("host")
	var arena: SomArena = pk["arena"]
	_frame(pk)
	arena.iframes[HERO] = 10.0 * DT
	var t0: int = arena.sim_tick
	_frames(pk, 5)
	check("host: sim_tick +5 in 5 frames", arena.sim_tick - t0 == 5)
	check("host: iframes lopen 1 tick per frame af (10 → 5)", is_equal_approx(float(arena.iframes.get(HERO, 0.0)), 5.0 * DT))
	_drop(pk)


# --- MP-host: 1 tick per frame en de taunt-klok --------------------------------------------

func _boot_mp() -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var sm: MpSession = MpSessionC.new()
	for i in 2:
		var cls := "warrior" if i == 0 else "mage"
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear(cls)})
		sm.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(sm, true)
	var room := _Room.new()
	room.name = "TickRoomMp"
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
	arena.seed_rng(20261020)
	var sess := Session.new()
	sess.is_host = true
	add_child(sess)
	sess.set_process(false)
	var roster: Array = []
	for i in 2:
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": MpClassDataC.base_hero("warrior" if i == 0 else "mage"),
				"controller": "local" if i == 0 else "remote", "room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, 0)
	sess.arena = arena
	sess.arena_drive = true
	var ring: Node = preload("res://scripts/som/som_ring.gd").new()
	ring.arena = arena
	arena.add_child(ring)
	arena.ring = ring
	return {"arena": arena, "session": sess, "room": room, "player": player, "mode": "host"}


func _drop_mp(pack: Dictionary) -> void:
	_drop(pack)
	if GameState.in_mp():
		GameState.exit_mp()


func _clock_tests() -> void:
	var pk := _boot_mp()
	var arena: SomArena = pk["arena"]
	check("MP-host: arena actief, mp_seats_live", arena.active() and arena.coop_sim_host and arena.mp_seats_live())
	var c0: int = arena.sim_tick
	var m0: int = arena.mp_skill_ticks
	_frames(pk, 60)
	var d_sim: int = arena.sim_tick - c0
	var d_mp: int = arena.mp_skill_ticks - m0
	print("INFO  MP-host, 60 frames: sim_tick +%d, coop_host_step-ticks +%d (vóór de fix: werelds-systemen 2× per frame)" % [d_sim, d_mp])
	check("MP-host: sim_tick +60 in 60 frames (klok blijft in sim_step)", d_sim == 60)
	check("MP-host: coop_host_step +60 in 60 frames", d_mp == 60)
	check("MP-host: sim_tick-delta == _mp_tick-delta (taunt-klokken lopen gelijk)", d_sim == d_mp)
	check("MP-host: _threat_tick() == _mp_tick (één klok voor taunt)", arena._threat_tick() == arena._mp_tick)
	# Taunt-duur van de page-boss-tabel in echte frames: 240 ticks = 240 frames (was 120 frames bij 2 ticks per frame).
	arena.page_threat = ThreatTable.new()
	arena.page_threat.taunt(0, arena._threat_tick())
	arena.page_threat.note_damage(1, 1000, false)
	_frames(pk, 239)
	check("page_threat-taunt: 239 frames later nog actief (kiest de tauntende stoel 0)",
			arena.page_threat.choose([0, 1], [], false, arena._threat_tick()) == 0)
	_frames(pk, 2)
	check("page_threat-taunt: 241 frames later verlopen (kiest de hoogste threat, stoel 1)",
			arena.page_threat.choose([0, 1], [], false, arena._threat_tick()) == 1)
	# mp_taunt (vijand) rekent in dezelfde teller.
	var m := _enemy(arena, Vector2(120, 80), 100.0)
	arena.enemies[m]["mp_taunt"] = {"slot": 0, "until": arena._mp_tick + 240}
	_frames(pk, 239)
	check("mp_taunt: 239 frames later nog actief (until > _mp_tick)", int(arena.enemies[m]["mp_taunt"]["until"]) > arena._mp_tick)
	_frames(pk, 2)
	check("mp_taunt: 241 frames later verlopen", int(arena.enemies[m]["mp_taunt"]["until"]) <= arena._mp_tick)
	m.free()
	_drop_mp(pk)
	# Buiten MP blijft sim_tick de klok.
	var solo := _boot("solo")
	var sa: SomArena = solo["arena"]
	check("buiten MP: _threat_tick() == sim_tick", sa._threat_tick() == sa.sim_tick)
	_frames(solo, 3)
	check("buiten MP: _threat_tick() loopt mee met sim_tick", sa._threat_tick() == sa.sim_tick and sa.sim_tick >= 3)
	_drop(solo)


# --- host-clear: determinisme (T1-nazorg) -----------------------------------------------

## Een echt host-gevecht: 4 vijanden (hp 46, def 2), de held valt elk frame aan en wordt (net als de
## tempo-meting) naast de dichtstbijzijnde vijand gezet. arena.seed_rng(seed) legt de schadespreiding vast.
## Geeft het aantal frames tot de arena leeg is, de schadelijst en hoeveel treffers stap 1/2 van de keten waren.
func _clear_run(seed: int) -> Dictionary:
	var pack := _boot("host")
	var arena: SomArena = pack["arena"]
	var sess: Session = pack["session"]
	var player: Node2D = pack["player"]
	arena.seed_rng(seed)
	sess.local_slot = 0
	var dmgs: Array = []
	var steps := {}
	arena.enemy_hit.connect(func(_m: Node, d: int) -> void: dmgs.append(d))
	var spots := [Vector2(104, 72), Vector2(104, 104), Vector2(152, 88), Vector2(152, 120)]
	for at in spots:
		var m := _enemy(arena, at, 100.0)
		arena.enemies[m]["hp"] = 46
		arena.enemies[m]["max_hp"] = 46
	_frame(pack)
	var f := 0
	while arena.enemies.size() > 0 and f < 2000:
		var best: Node = null
		var bd := INF
		for k in arena.enemies.keys():
			if is_instance_valid(k):
				var d := arena.center_of(k).distance_to(player.position)
				if d < bd:
					bd = d
					best = k
		if best != null:
			var face := Vector2i(0, -1)
			var point := player.position + Vector2(0, SomData.BODY_Y) + Vector2(face) * SomData.attack_offset(HERO)
			if arena.center_of(best).distance_to(point) > SomData.attack_reach(HERO) * 0.5:
				player.position = arena.center_of(best) - Vector2(0, SomData.BODY_Y) - Vector2(face) * SomData.attack_offset(HERO)
			player.facing = face
			arena.charge = 1.0
		sess.set_local_input(Vector2.ZERO, true, false, false, 0)
		_frame(pack)
		f += 1
		steps[int(arena.chain_of(HERO).get("last", -1))] = true
	var out := {"frames": f, "left": arena.enemies.size(), "dmgs": dmgs, "steps": steps.keys()}
	for k in arena.enemies.keys():
		if is_instance_valid(k):
			k.free()
	_drop(pack)
	return out


## De host-clear in echte frames is reproduceerbaar zodra de arena-RNG een vaste seed heeft. Zonder seed kiest
## arena._init een willekeurige RNG (rng.randomize) en varieert de schadespreiding (0,85..1,15) per run; sinds T1
## tikt de ketting-timer op de host 1x per frame, dus de afmaker (stap 3) kan een vijand met 46 hp in één slag
## doden of juist niet. Daardoor was de host-clear op 7ec9cd16 (zonder seed) 430 of 559 frames; op de basis
## (ketting verliep 2x te snel, altijd stap 1) was elke vijand steevast 2 slagen en dus schijnbaar deterministisch.
func _clear_determinism_tests() -> void:
	var runs: Array = []
	for i in 5:
		runs.append(_clear_run(20261020))
	var frames0 := int(runs[0]["frames"])
	var all_same := true
	var dmg_same := true
	for r in runs:
		if int(r["frames"]) != frames0:
			all_same = false
		if str(r["dmgs"]) != str(runs[0]["dmgs"]):
			dmg_same = false
	print("INFO  host-clear seed 20261020, 5 runs: frames %s, treffers %d" % [str(runs.map(func(r): return r["frames"])), (runs[0]["dmgs"] as Array).size()])
	check("host-clear: arena leeg binnen 2000 frames (alle 5 runs)", runs.all(func(r): return int(r["left"]) == 0 and int(r["frames"]) > 0 and int(r["frames"]) < 2000))
	check("host-clear fixed seed: 5 runs geven identiek aantal frames (%d)" % frames0, all_same)
	check("host-clear fixed seed: 5 runs geven identieke schadelijst", dmg_same)
	# Andere seed, ook 2x identiek (determinisme geldt voor elke seed, niet voor een toevalstreffer).
	var a := _clear_run(7)
	var b := _clear_run(7)
	check("host-clear seed 7: 2 runs identiek (%d frames)" % int(a["frames"]), int(a["frames"]) == int(b["frames"]) and str(a["dmgs"]) == str(b["dmgs"]))
	# De ketting loopt op de host 1x per frame (zoals solo): stap 2 en 3 (afmaker) worden bereikt. Op de basis liep het
	# kettingvenster 2x te snel af, dus elke slag was stap 1 en elke vijand steevast 2 slagen.
	var st: Array = runs[0]["steps"]
	print("INFO  host-clear kettingstappen gezien: %s" % str(st))
	check("host-clear: ketting bereikt stap 2 en afmaker (stap 3) op de host", st.has(1) and st.has(2))
	# Zonder vaste seed (spreiding 0,85..1,15) mag het aantal frames per seed verschillen; dit is alleen informatie.
	var per_seed: Array = []
	for sd in [1, 2, 3, 4, 5]:
		per_seed.append(int(_clear_run(sd)["frames"]))
	print("INFO  host-clear frames per seed 1..5: %s (variatie komt uit de schadespreiding, niet uit tick-volgorde)" % str(per_seed))


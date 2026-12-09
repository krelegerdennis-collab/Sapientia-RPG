extends Node
## MP-split 9d: heavy_release-tempo (740 ms i.p.v. finisher) en Anim.loop_from.
## Runner-only:  godot --path . -- --mpanimtimingtest
## Bestaande suites / tests.yml worden niet gewijzigd. Na de 9b-merge ook het in-run-pad:
## _pd_skill(bolwerk) loopt met loop_from. G2: 740 ms heavy_release alleen op paper-doll-MP
## (host + gast); solo / niet-paper-doll is byte-gelijk aan base (finisher 890 ms, zelfde swing_lock).
## Na 9c: gast-_pd_guest_act gebruikt ook 740 ms; lege anim_seats is geen staart (hurt-heuristiek blijft aan).

const SomArena := preload("res://scripts/som/som_arena.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")
const MpPaperdollLook := preload("res://scripts/mp/mp_paperdoll_look.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MpPaperdollSeatC := preload("res://scripts/mp/mp_paperdoll_seat.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const Codec := preload("res://scripts/net/net_codec.gd")

const HEAVY_MS := 740.0
const FINISHER_MS := 890.0
const HEAVY_HIT_MS := 310.0      # start hit_index 3: 100+160+50
const FINISHER_HIT_MS := 420.0   # start hit_index 3: 140+220+60
const GUARD_MS := [90, 160, 160, 160]
const GUARD_TOTAL := 570.0

var failures := 0
var passes := 0
var _arena: Node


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
	print("=== mp_anim_timing_tests ===")
	_arena = SomArena.new()
	_data_and_def_tests()
	_attack_anim_duration_tests()
	_solo_heavy_lock_tests()
	_loop_without_loop_from_tests()
	_loop_with_loop_from_tests()
	_pd_anim_api_tests()
	_pd_path_tests()
	_pd_guest_and_tail_tests()
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	check("SNAPSHOT_CODEC_VERSION blijft 2", Protocol.SNAPSHOT_CODEC_VERSION == 2)
	if is_instance_valid(_arena):
		_arena.free()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


func _sum(ms: Array) -> float:
	var t := 0.0
	for v in ms:
		t += float(v)
	return t


func _data_and_def_tests() -> void:
	var hr: Array = MpPaperdollLook.FRAMES["heavy_release"]["ms"]
	var fin_look: Array = MpPaperdollLook.FRAMES["finisher"]["ms"]
	var fin_step: Array = SomChainData.STEP_MS["finisher"]
	check("look heavy_release somt tot 740 ms", is_equal_approx(_sum(hr), HEAVY_MS))
	check("look finisher somt tot 890 ms (ongewijzigd)", is_equal_approx(_sum(fin_look), FINISHER_MS))
	check("STEP_MS finisher somt tot 890 ms (ongewijzigd)", is_equal_approx(_sum(fin_step), FINISHER_MS))

	var fin_def: Dictionary = _arena._attack_def("dennis", SomChainData.STEP_FINISHER)
	check("_attack_def(finisher) blijft 890 ms", is_equal_approx(_sum(fin_def.get("ms", [])), FINISHER_MS))

	var fin_swing: Dictionary = _arena._swing_anim_def("dennis", SomChainData.STEP_FINISHER, 0)
	check("_swing_anim_def(finisher, heavy=0) == _attack_def(finisher)",
			fin_swing.get("ms", []) == fin_def.get("ms", []))
	check("_swing_anim_def(finisher) somt tot 890 ms", is_equal_approx(_sum(fin_swing.get("ms", [])), FINISHER_MS))

	# solo / default (paperdoll=false): identiek aan base _attack_def(finisher)
	var heavy_solo: Dictionary = _arena._swing_anim_def("dennis", -1, 1)
	check("solo _swing_anim_def(heavy) == _attack_def(finisher) (base 890 ms)",
			heavy_solo.get("ms", []) == fin_def.get("ms", [])
			and is_equal_approx(_sum(heavy_solo.get("ms", [])), FINISHER_MS))
	check("solo _anim_seconds_def(heavy) = 0.89 s (base swing_lock)",
			is_equal_approx(_arena._anim_seconds_def("dennis", heavy_solo), FINISHER_MS / 1000.0)
			and is_equal_approx(_arena._anim_seconds_def("dennis", fin_def), FINISHER_MS / 1000.0))

	# paper-doll-MP
	var heavy: Dictionary = _arena._swing_anim_def("dennis", -1, 1, true)
	check("_swing_anim_def(heavy, paperdoll) somt tot 740 ms", is_equal_approx(_sum(heavy.get("ms", [])), HEAVY_MS))
	check("_swing_anim_def(heavy, paperdoll) ms = look heavy_release", heavy.get("ms", []) == hr)
	check("_swing_anim_def(heavy, paperdoll) houdt hit_frame van de finisher",
			int(heavy.get("hit_frame", 0)) == int(fin_def.get("hit_frame", -1)))
	check("_anim_seconds_def(paperdoll-heavy) = 0.74 s",
			is_equal_approx(_arena._anim_seconds_def("dennis", heavy), HEAVY_MS / 1000.0))

	var hit2: Dictionary = _arena._swing_anim_def("dennis", SomChainData.STEP_HIT2, 0)
	var hit2_def: Dictionary = _arena._attack_def("dennis", SomChainData.STEP_HIT2)
	check("_swing_anim_def(hit2) ongewijzigd", hit2.get("ms", []) == hit2_def.get("ms", []))

	for id in ["dennis", "lotte", "noor", "kael", "orion"]:
		var h_solo: Dictionary = _arena._swing_anim_def(id, -1, 2)
		var h_pd: Dictionary = _arena._swing_anim_def(id, -1, 2, true)
		var f: Dictionary = _arena._attack_def(id, SomChainData.STEP_FINISHER)
		check("%s solo heavy == finisher 890 ms (base)" % id,
				h_solo.get("ms", []) == f.get("ms", []) and is_equal_approx(_sum(h_solo.get("ms", [])), FINISHER_MS))
		check("%s paper-doll heavy 740 ms" % id, is_equal_approx(_sum(h_pd.get("ms", [])), HEAVY_MS))
		check("%s finisher 890 ms" % id, is_equal_approx(_sum(f.get("ms", [])), FINISHER_MS))

	# lege def (onbekende held): geen 740 opgedrongen, _anim_seconds_def valt terug op ATTACK_MS
	var empty: Dictionary = _arena._swing_anim_def("__geen_held__", -1, 1)
	check("onbekende held: heavy-def blijft leeg", empty.is_empty())
	check("onbekende held: _anim_seconds_def gebruikt ATTACK_MS",
			is_equal_approx(_arena._anim_seconds_def("__geen_held__", empty), _sum(SomData.ATTACK_MS) / 1000.0))


func _attack_anim_duration_tests() -> void:
	var body := _Body.new()
	add_child(body)
	var tex := _sheet_tex()
	var heavy_def: Dictionary = _arena._swing_anim_def("dennis", -1, 1, true)
	var heavy_anim: SomFx.Anim = SomFx.attack_anim(body, tex, heavy_def)
	heavy_anim.sim_driven = true
	check("paper-doll heavy attack_anim total_ms = 740", is_equal_approx(heavy_anim.total_ms(), HEAVY_MS))
	check("paper-doll heavy attack_anim hit_index blijft 3", heavy_anim.hit_index == 3)
	check("paper-doll heavy treffer op 310 ms", is_equal_approx(heavy_anim.start_of(heavy_anim.hit_index), HEAVY_HIT_MS))
	heavy_anim.step(HEAVY_MS / 1000.0 - 0.001)
	check("paper-doll heavy attack_anim loopt nog net voor 740 ms", not heavy_anim.is_queued_for_deletion() and not heavy_anim._done)
	heavy_anim.step(0.002)
	check("paper-doll heavy attack_anim is klaar rond 740 ms", heavy_anim._done and heavy_anim.is_queued_for_deletion())

	var solo_def: Dictionary = _arena._swing_anim_def("dennis", -1, 1)
	var solo_anim: SomFx.Anim = SomFx.attack_anim(body, tex, solo_def)
	solo_anim.sim_driven = true
	check("solo heavy look = finisher 890 ms (base)", is_equal_approx(solo_anim.total_ms(), FINISHER_MS) and solo_anim.hit_index == 3)
	check("solo heavy treffer op 420 ms (base)", is_equal_approx(solo_anim.start_of(solo_anim.hit_index), FINISHER_HIT_MS))
	solo_anim.step(HEAVY_MS / 1000.0)
	check("solo heavy loopt nog op 740 ms (niet ingekort)", not solo_anim._done and not solo_anim.is_queued_for_deletion())
	solo_anim.step((FINISHER_MS - HEAVY_MS) / 1000.0 - 0.001)
	check("solo heavy loopt nog net voor 890 ms", not solo_anim._done)
	solo_anim.step(0.002)
	check("solo heavy is klaar rond 890 ms (base)", solo_anim._done and solo_anim.is_queued_for_deletion())

	var fin_def: Dictionary = _arena._swing_anim_def("dennis", SomChainData.STEP_FINISHER, 0)
	var fin_anim: SomFx.Anim = SomFx.attack_anim(body, tex, fin_def)
	fin_anim.sim_driven = true
	check("finisher attack_anim total_ms = 890", is_equal_approx(fin_anim.total_ms(), FINISHER_MS))
	check("finisher attack_anim hit_index blijft 3", fin_anim.hit_index == 3)
	fin_anim.step(HEAVY_MS / 1000.0)
	check("finisher loopt nog op 740 ms (niet ingekort)", not fin_anim._done and not fin_anim.is_queued_for_deletion())
	fin_anim.step((FINISHER_MS - HEAVY_MS) / 1000.0 - 0.001)
	check("finisher loopt nog net voor 890 ms", not fin_anim._done)
	fin_anim.step(0.002)
	check("finisher is klaar rond 890 ms", fin_anim._done and fin_anim.is_queued_for_deletion())
	body.queue_free()


func _solo_heavy_lock_tests() -> void:
	# swing_lock van _heavy_release in solo moet de base-waarde 0.890 s zijn, niet 0.740.
	var prev_style = Settings.get_value("battle_style")
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	_arena.active_id = "dennis"
	_arena.swing_lock = 0.0
	var room := Node2D.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	_arena.room = room
	var body := _Body.new()
	add_child(body)
	_arena._heavy_release("dennis", body, 1.0, 1)
	check("solo _heavy_release swing_lock = 0.890 s (base, geen paper-doll)",
			_arena._pd_seats.is_empty() and is_equal_approx(_arena.swing_lock, FINISHER_MS / 1000.0))
	body.queue_free()
	_arena.room = null
	room.queue_free()

	# Classic: heavy_tick laat geen zware slag / lock los (pad is irrelevant, ongewijzigd).
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_CLASSIC)
	_arena.swing_lock = 0.0
	_arena.heavy_hold["dennis"] = 999
	var body2 := _Body.new()
	add_child(body2)
	var lv: int = _arena.heavy_tick("dennis", false, body2, 1.0)
	check("Classic: heavy_tick geen zware slag, swing_lock blijft 0",
			lv == 0 and is_equal_approx(_arena.swing_lock, 0.0) and not _arena.heavy_hold.has("dennis"))
	body2.queue_free()
	Settings.set_value("battle_style", prev_style)

	# G3: default loop_from 0 is het oude wrap; solo/niet-pd raakt dat niet.
	var probe := SomFx.Anim.new()
	check("Anim.loop_from default is 0 (oud gedrag, solo ongewijzigd)", probe.loop_from == 0)
	probe.free()


func _loop_without_loop_from_tests() -> void:
	# Exact het oude wrap: elapsed = fmod(elapsed, total), index 0, geen extra advance.
	var a := _raw_anim([0, 1, 2, 3], GUARD_MS, true, 0)
	a.step(GUARD_TOTAL / 1000.0)
	check("lus zonder loop_from: na 570 ms elapsed=0 index=0, blijft lopen",
			is_equal_approx(a.elapsed_ms, 0.0) and a.index == 0 and int(a.frame) == 0
			and not a.is_queued_for_deletion() and not a._done)
	a.step(0.010)
	check("lus zonder loop_from: na 580 ms elapsed=10 index=0",
			is_equal_approx(a.elapsed_ms, 10.0) and a.index == 0 and int(a.frame) == 0)

	# Grote overshoot: 700 ms -> fmod(700, 570)=130, index blijft 0 (geen advance bij wrap).
	var b := _raw_anim([0, 1, 2, 3], GUARD_MS, true, 0)
	b.step(0.700)
	check("lus zonder loop_from: overshoot 700 ms -> elapsed=130 index=0",
			is_equal_approx(b.elapsed_ms, 130.0) and b.index == 0)

	# loop_from niet gezet (default 0) == expliciet 0
	var c := _raw_anim([0, 1, 2, 3], GUARD_MS, true, 0)
	var d := SomFx.Anim.new()
	d.seq = [0, 1, 2, 3]
	d.ms = GUARD_MS.duplicate()
	d.loop = true
	d.sim_driven = true
	d.hframes = 4
	add_child(d)
	c.step(0.580)
	d.step(0.580)
	check("lus default loop_from identiek aan loop_from=0",
			is_equal_approx(c.elapsed_ms, d.elapsed_ms) and c.index == d.index)

	# loop_from -1 (FRAMES-conventie 'geen lus') gedraagt zich als 0 als loop toch aan staat
	var e := _raw_anim([0, 1, 2, 3], GUARD_MS, true, -1)
	e.step(0.570)
	check("lus met loop_from=-1 start opnieuw op frame 0",
			is_equal_approx(e.elapsed_ms, 0.0) and e.index == 0)

	# geen lus: stopt na 570 ms (bolwerk-oneshot-gedrag)
	var one := _raw_anim([0, 1, 2, 3], GUARD_MS, false, 0)
	one.step(GUARD_TOTAL / 1000.0)
	check("geen lus: stopt na 570 ms", one._done and one.is_queued_for_deletion())


func _loop_with_loop_from_tests() -> void:
	var a := _raw_anim([0, 1, 2, 3], GUARD_MS, true, 1)
	# net voor het einde van de wind-up+hold: nog in het laatste frame
	a.step((GUARD_TOTAL - 1.0) / 1000.0)
	check("guard-lus: voor 570 ms zit nog op het laatste frame (index 3)",
			a.index == 3 and not a._done and not a.is_queued_for_deletion())
	a.step(0.001)
	check("guard-lus: na 570 ms herstart op loop_from=1, elapsed=90",
			a.index == 1 and int(a.frame) == 1 and is_equal_approx(a.elapsed_ms, 90.0)
			and not a._done and not a.is_queued_for_deletion())
	a.step(0.010)
	check("guard-lus: na 580 ms nog op frame 1 (elapsed=100)",
			a.index == 1 and is_equal_approx(a.elapsed_ms, 100.0) and not a._done)
	# 160 ms verder = start van frame 2 (90+160=250)
	a.step(0.150)
	check("guard-lus: na 730 ms op frame 2",
			a.index == 2 and is_equal_approx(a.elapsed_ms, 250.0))
	# nog een hele cyclus van 480 ms vanaf loop_from: 730+480=1210, terug naar frame 1
	# huidige elapsed 250; +480 -> wrap: prefix 90 + fmod((250+480)-90, 480)=90+160? wait
	# total=570, prefix=90, cycle=480
	# elapsed becomes 250+480=730; 730 >= 570 so wrap: 90 + fmod(730-90, 480)=90+fmod(640,480)=90+160=250, index advances to 2
	# That's another full cycle ending on same frame 2. Let me step to complete cycle back to frame 1.
	# From elapsed=250 (start of frame 2), 320 ms later = 570 exactly? 250+320=570 -> wrap to 90, index 1.
	a.step(0.320)
	check("guard-lus: na een cyclus vanaf frame 2 weer op loop_from (index 1, elapsed=90)",
			a.index == 1 and is_equal_approx(a.elapsed_ms, 90.0) and not a._done
			and not a.is_queued_for_deletion())

	# blijft voorbij 570 ms lopen (bolwerk stopt niet meer na één keertje)
	var b := _raw_anim([0, 1, 2, 3], GUARD_MS, true, 1)
	b.step(1.200)
	check("guard-lus: na 1200 ms nog in leven, index in 1..3 (niet de wind-up)",
			not b._done and not b.is_queued_for_deletion() and b.index >= 1 and b.index <= 3)

	# victory: loop_from 4, 6 frames 120/90/140/110/200/200 = 860, cycle from 4 = 400
	var vic_ms := [120, 90, 140, 110, 200, 200]
	var v := _raw_anim([0, 1, 2, 3, 4, 5], vic_ms, true, 4)
	v.step(0.860)
	check("victory-lus: na 860 ms herstart op loop_from=4, elapsed=460",
			v.index == 4 and is_equal_approx(v.elapsed_ms, 460.0) and not v._done)


func _pd_anim_api_tests() -> void:
	check("skill_anims: bolwerk -> guard", MpPaperdollSeatC.skill_anim("bolwerk") == "guard")
	check("FRAMES guard loop_from = 1", int(MpPaperdollLook.FRAMES["guard"]["loop_from"]) == 1)
	check("FRAMES victory loop_from = 4", int(MpPaperdollLook.FRAMES["victory"]["loop_from"]) == 4)
	check("FRAMES hit1 loop_from = -1 (geen lus)", int(MpPaperdollLook.FRAMES["hit1"]["loop_from"]) == -1)
	var body := _Body.new()
	add_child(body)
	var img := Image.create(192, 192, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 1, 0, 1))
	var tex := ImageTexture.create_from_image(img)
	var a: SomFx.Anim = SomFx.pd_anim(body, tex, 4, 4, [0, 1, 2, 3], GUARD_MS, "SomSkillAnim", true, 1)
	a.sim_driven = true
	check("pd_anim(loop, loop_from=1) zet beide velden", a.loop and a.loop_from == 1)
	a.step(GUARD_TOTAL / 1000.0)
	check("pd_anim guard: na 570 ms herstart op loop_from=1, blijft lopen",
			a.index == 1 and is_equal_approx(a.elapsed_ms, 90.0) and not a._done
			and not a.is_queued_for_deletion())
	a.step(0.700)
	check("pd_anim guard: na 1270 ms nog in leven, index in 1..3",
			not a._done and not a.is_queued_for_deletion() and a.index >= 1 and a.index <= 3)
	var one: SomFx.Anim = SomFx.pd_anim(body, tex, 4, 4, [0, 1, 2, 3], GUARD_MS, "SomOneShot", false, 0)
	one.sim_driven = true
	one.step(GUARD_TOTAL / 1000.0)
	check("pd_anim zonder lus: stopt na 570 ms", one._done and one.is_queued_for_deletion())
	var vic: SomFx.Anim = SomFx.pd_anim(body, _sheet_tex(), 6, 1, [0, 1, 2, 3, 4, 5],
			[120, 90, 140, 110, 200, 200], "SomVictoryAnim", true, 4)
	vic.sim_driven = true
	check("pd_anim(victory) loop_from = 4", vic.loop and vic.loop_from == 4)
	vic.step(0.860)
	check("pd_anim victory: na 860 ms op frame 4, elapsed=460",
			vic.index == 4 and is_equal_approx(vic.elapsed_ms, 460.0) and not vic._done)
	body.queue_free()


## In-run 9b-pad: gebakken paper-doll, _pd_skill(bolwerk) en heavy via _swing_anim_def.
func _pd_path_tests() -> void:
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	MpPaperdollSeatC.hold_async = true
	var pack := _pd_boot()
	var arena: SomArena = pack["arena"]
	var av: Node2D = pack["avatar"]
	if av == null or arena._pd_of(av) == null:
		check("9b-pad: remote stoel met paper-doll-set", false)
		_pd_drop(pack)
		return
	for slot in arena._pd_seats:
		(arena._pd_seats[slot] as MpPaperdollSeatC).force_bake()
	arena._pd_tick()
	var seat: MpPaperdollSeatC = arena._pd_of(av)
	check("9b-pad: guard-sheet gebakken", seat != null and seat.tex("guard") != null)
	var hid := str(arena._coop_slots.get(1, ""))

	# bolwerk = guard, moet loopen met loop_from 1 voorbij 570 ms
	arena._pd_skill(av, "bolwerk")
	var g := av.get_node_or_null("SomSkillAnim") as SomFx.Anim
	check("9b _pd_skill(bolwerk): SomSkillAnim, loop, loop_from=1, 570 ms",
			g != null and g.loop and g.loop_from == 1 and is_equal_approx(g.total_ms(), GUARD_TOTAL)
			and g.texture == seat.tex("guard"))
	if g != null:
		g.sim_driven = true
		g.step(GUARD_TOTAL / 1000.0)
		check("9b bolwerk: na 570 ms herstart op loop_from=1, blijft lopen",
				g.index == 1 and is_equal_approx(g.elapsed_ms, 90.0) and not g._done
				and not g.is_queued_for_deletion())
		g.step(0.700)
		check("9b bolwerk: na 1270 ms nog in leven, index in 1..3 (niet de wind-up)",
				not g._done and not g.is_queued_for_deletion() and g.index >= 1 and g.index <= 3)

	# hit1-skill (schildstoot) blijft een one-shot
	_pd_clear(av)
	arena._pd_skill(av, "schildstoot")
	var h1 := av.get_node_or_null("SomSkillAnim") as SomFx.Anim
	check("9b _pd_skill(schildstoot): hit1, geen lus",
			h1 != null and not h1.loop and MpPaperdollSeatC.skill_anim("schildstoot") == "hit1")
	if h1 != null:
		h1.sim_driven = true
		h1.step(h1.total_ms() / 1000.0)
		check("9b schildstoot: stopt na de eigen duur", h1._done and h1.is_queued_for_deletion())

	# victory (optioneel sheet): zelfde lus-pad via _pd_pose
	_pd_clear(av)
	if seat.tex("victory") != null:
		var vpose := arena._pd_pose(av, "victory", "SomSkillAnim", [], true) as SomFx.Anim
		check("9b _pd_pose(victory): loop_from=4, blijft lopen",
				vpose != null and vpose.loop and vpose.loop_from == 4)
		if vpose != null:
			vpose.sim_driven = true
			vpose.step(0.860)
			check("9b victory: na 860 ms op loop_from (index 4)",
					vpose.index == 4 and not vpose._done and not vpose.is_queued_for_deletion())
	else:
		check("9b victory-sheet niet verplicht (optioneel); pd_anim-pad al gedekt", true)

	# heavy + finisher via het 9b-textuurpad (_swing + _pd_attack_tex + _swing_anim_def)
	_pd_clear(av)
	arena._swing(hid, av, 1.0, -1, 1)
	var hv := av.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("9b _swing(heavy): paper-doll heavy_release-sheet, 740 ms, hit_index 3",
			hv != null and hv.texture == seat.tex("heavy_release")
			and is_equal_approx(hv.total_ms(), HEAVY_MS) and hv.hit_index == 3)
	if hv != null:
		hv.sim_driven = true
		hv.step(HEAVY_MS / 1000.0 - 0.001)
		check("9b heavy: loopt nog net voor 740 ms", not hv._done)
		hv.step(0.002)
		check("9b heavy: klaar rond 740 ms", hv._done)

	_pd_clear(av)
	arena._swing(hid, av, 1.0, SomChainData.STEP_FINISHER)
	var fin := av.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("9b _swing(finisher): paper-doll finisher-sheet, 890 ms (ongewijzigd)",
			fin != null and fin.texture == seat.tex("finisher")
			and is_equal_approx(fin.total_ms(), FINISHER_MS) and fin.hit_index == 3)

	_pd_drop(pack)
	MpPaperdollSeatC.hold_async = false
	SomSignatureData.force_active = null


func _pd_guest_and_tail_tests() -> void:
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	MpPaperdollSeatC.hold_async = true

	# codec: alle rijen weggefilterd -> geen [n=0]-staart (geen anim_seats-sleutel)
	var only_bad := Codec.pack_snapshot(1, [{"slot": 0, "x": 0, "y": 0, "face": 0, "hp": 10, "mp": 10, "flags": 0}],
			[], [], [], [], [{"slot": 9, "kind": 1, "seq": 1}, {"slot": -3, "kind": 1, "seq": 1}])
	var d_bad := Codec.unpack_snapshot(only_bad)
	check("pack: alleen ongeldige slots -> geen anim_seats-sleutel (geen [n=0])", not d_bad.has("anim_seats"))
	var no_anim := Codec.pack_snapshot(1, [{"slot": 0, "x": 0, "y": 0, "face": 0, "hp": 10, "mp": 10, "flags": 0}],
			[], [], [], [], [])
	check("pack: alleen ongeldige slots byte-gelijk aan geen staart", only_bad == no_anim)

	var pack := _pd_boot(false)
	var arena: SomArena = pack["arena"]
	var av: Node2D = pack["avatar"]
	if av == null or arena._pd_of(av) == null or arena.coop_sim_host:
		check("9c-pad: gast-arena met paper-doll-set", false)
		_pd_drop(pack)
		return
	for slot in arena._pd_seats:
		(arena._pd_seats[slot] as MpPaperdollSeatC).force_bake()
	arena._pd_tick()
	var seat: MpPaperdollSeatC = arena._pd_of(av)
	var pos := Vector2(200, 200)

	# gast heavy via de staart-actie: 740 ms, paper-doll-sheet
	_pd_clear(av)
	arena._pd_guest_act(1, av, Codec.ANIM_ACT_HEAVY_RELEASE)
	var hv := av.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("9c _pd_guest_act(heavy): paper-doll heavy_release, 740 ms, hit_index 3",
			hv != null and seat != null and hv.texture == seat.tex("heavy_release")
			and is_equal_approx(hv.total_ms(), HEAVY_MS) and hv.hit_index == 3)
	if hv != null:
		hv.sim_driven = true
		hv.step(HEAVY_MS / 1000.0 - 0.001)
		check("9c gast-heavy: loopt nog net voor 740 ms", not hv._done)
		hv.step(0.002)
		check("9c gast-heavy: klaar rond 740 ms", hv._done)

	_pd_clear(av)
	arena._pd_guest_act(1, av, Codec.ANIM_ACT_FINISHER)
	var fin := av.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("9c _pd_guest_act(finisher): 890 ms ongewijzigd",
			fin != null and seat != null and fin.texture == seat.tex("finisher")
			and is_equal_approx(fin.total_ms(), FINISHER_MS) and fin.hit_index == 3)

	# lege anim_seats-sleutel is geen staart: HP-daling speelt nog 9b-hurt
	_pd_clear(av)
	var face := SomArena._coop_face_bits(Vector2i.DOWN)
	var row0 := {"slot": 1, "x": int(pos.x), "y": int(pos.y), "face": face, "hp": 150, "mp": 10, "flags": 200 << 8}
	arena.apply_coop_snapshot({"players": [row0]})
	_pd_clear(av)
	var row1 := row0.duplicate()
	row1["hp"] = 120
	arena.apply_coop_snapshot({"players": [row1], "anim_seats": []})
	var hu := av.get_node_or_null("SomHurtAnim") as SomFx.Anim
	check("gast: lege anim_seats -> 9b hurt-heuristiek blijft aan (HP-daling)",
			hu != null and seat != null and hu.texture == seat.tex("hurt"))

	# niet-lege staart zonder hurt-volgnummer: heuristiek uit
	_pd_clear(av)
	var row2 := row1.duplicate()
	row2["hp"] = 90
	arena.apply_coop_snapshot({"players": [row2], "anim_seats": [
			{"slot": 1, "kind": Codec.ANIM_ACT_HIT1, "seq": 1, "act": 1, "charge": 0,
			"guard": false, "channel": false, "hurt_seq": 0, "guard_hit": false}]})
	# eerste staart zet alleen de stand
	arena.apply_coop_snapshot({"players": [row2], "anim_seats": [
			{"slot": 1, "kind": Codec.ANIM_ACT_HIT1, "seq": 1, "act": 1, "charge": 0,
			"guard": false, "channel": false, "hurt_seq": 0, "guard_hit": false}]})
	var row3 := row2.duplicate()
	row3["hp"] = 60
	arena.apply_coop_snapshot({"players": [row3], "anim_seats": [
			{"slot": 1, "kind": Codec.ANIM_ACT_HIT1, "seq": 1, "act": 1, "charge": 0,
			"guard": false, "channel": false, "hurt_seq": 0, "guard_hit": false}]})
	check("gast: niet-lege staart zonder hurt-seq -> geen 9b-hurt bij HP-daling",
			av.get_node_or_null("SomHurtAnim") == null)

	_pd_drop(pack)
	MpPaperdollSeatC.hold_async = false
	SomSignatureData.force_active = null


func _pd_boot(host := true) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in 2:
		var cls := "warrior"
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear(cls)})
		s.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(s, true)
	var room := _PdRoom.new()
	room.name = "PdTimingRoom"
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _PdBody.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena: SomArena = SomArena.new()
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
		var cls := "warrior"
		var look: Dictionary = MpPaperdollLook.default_look(cls).duplicate()
		look["class"] = cls
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": AvatarBlob.base_hero(cls),
				"character_id": AvatarBlob.base_hero(cls), "class": cls,
				"look": AvatarBlob.encode(look), "controller": "local" if i == 0 else "remote",
				"room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, 0)
	var av: Node2D = arena._coop_body(1)
	if av != null:
		av.position = Vector2(200, 200)
	return {"arena": arena, "session": sess, "room": room, "avatar": av}


func _pd_drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _pd_clear(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		if c is SomFx.Anim or c.name == "SomKO":
			if c is SomFx.Anim:
				(c as SomFx.Anim).finish_now()
			n.remove_child(c)
			c.free()


class _PdRoom:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


class _PdBody:
	extends CharacterBody2D
	var facing := Vector2i.DOWN
	var analog_speed := 0.0
	var sprite: Sprite2D

	func _init() -> void:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)

	func set_analog(_fn: Callable, _speed: float) -> void:
		pass

	func zet_sheet(tex: Texture2D, _maat := Vector2i.ZERO) -> void:
		sprite.texture = tex
		MapSprite.pas_toe(sprite)


class _Body:
	extends Node2D
	var facing := Vector2i.DOWN


func _sheet_tex() -> Texture2D:
	var img := Image.create(288, 192, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 0, 1))
	return ImageTexture.create_from_image(img)


func _raw_anim(seq: Array, ms: Array, loop: bool, loop_from: int) -> SomFx.Anim:
	var a := SomFx.Anim.new()
	a.seq = seq.duplicate()
	a.ms = ms.duplicate()
	a.loop = loop
	a.loop_from = loop_from
	a.sim_driven = true
	a.hframes = maxi(1, seq.size())
	a.vframes = 1
	add_child(a)
	return a

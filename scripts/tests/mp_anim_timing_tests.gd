extends Node
## MP-split 9d: heavy_release-tempo (740 ms i.p.v. finisher) en Anim.loop_from.
## Runner-only:  godot --path . -- --mpanimtimingtest
## Bestaande suites / tests.yml worden niet gewijzigd.

const SomArena := preload("res://scripts/som/som_arena.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")
const MpPaperdollLook := preload("res://scripts/mp/mp_paperdoll_look.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

const HEAVY_MS := 740.0
const FINISHER_MS := 890.0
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
	_loop_without_loop_from_tests()
	_loop_with_loop_from_tests()
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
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

	var heavy: Dictionary = _arena._swing_anim_def("dennis", -1, 1)
	check("_swing_anim_def(heavy) somt tot 740 ms", is_equal_approx(_sum(heavy.get("ms", [])), HEAVY_MS))
	check("_swing_anim_def(heavy) ms = look heavy_release", heavy.get("ms", []) == hr)
	check("_swing_anim_def(heavy) houdt hit_frame van de finisher",
			int(heavy.get("hit_frame", 0)) == int(fin_def.get("hit_frame", -1)))

	var hit2: Dictionary = _arena._swing_anim_def("dennis", SomChainData.STEP_HIT2, 0)
	var hit2_def: Dictionary = _arena._attack_def("dennis", SomChainData.STEP_HIT2)
	check("_swing_anim_def(hit2) ongewijzigd", hit2.get("ms", []) == hit2_def.get("ms", []))

	check("_anim_seconds_def(heavy) = 0.74 s",
			is_equal_approx(_arena._anim_seconds_def("dennis", heavy), HEAVY_MS / 1000.0))
	check("_anim_seconds_def(finisher) = 0.89 s",
			is_equal_approx(_arena._anim_seconds_def("dennis", fin_def), FINISHER_MS / 1000.0))

	for id in ["dennis", "lotte", "noor", "kael", "orion"]:
		var h: Dictionary = _arena._swing_anim_def(id, -1, 2)
		var f: Dictionary = _arena._swing_anim_def(id, SomChainData.STEP_FINISHER, 0)
		check("%s: heavy_release 740 ms" % id, is_equal_approx(_sum(h.get("ms", [])), HEAVY_MS))
		check("%s: finisher 890 ms" % id, is_equal_approx(_sum(f.get("ms", [])), FINISHER_MS))

	# lege def (onbekende held): geen 740 opgedrongen, _anim_seconds_def valt terug op ATTACK_MS
	var empty: Dictionary = _arena._swing_anim_def("__geen_held__", -1, 1)
	check("onbekende held: heavy-def blijft leeg", empty.is_empty())
	check("onbekende held: _anim_seconds_def gebruikt ATTACK_MS",
			is_equal_approx(_arena._anim_seconds_def("__geen_held__", empty), _sum(SomData.ATTACK_MS) / 1000.0))


func _attack_anim_duration_tests() -> void:
	var body := _Body.new()
	add_child(body)
	var tex := _sheet_tex()
	var heavy_def: Dictionary = _arena._swing_anim_def("dennis", -1, 1)
	var heavy_anim: SomFx.Anim = SomFx.attack_anim(body, tex, heavy_def)
	heavy_anim.sim_driven = true
	check("heavy attack_anim total_ms = 740", is_equal_approx(heavy_anim.total_ms(), HEAVY_MS))
	check("heavy attack_anim hit_index blijft 3", heavy_anim.hit_index == 3)
	heavy_anim.step(HEAVY_MS / 1000.0 - 0.001)
	check("heavy attack_anim loopt nog net voor 740 ms", not heavy_anim.is_queued_for_deletion() and not heavy_anim._done)
	heavy_anim.step(0.002)
	check("heavy attack_anim is klaar rond 740 ms", heavy_anim._done and heavy_anim.is_queued_for_deletion())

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

extends Node
## MP-split 9e: skill-FX op het release-frame van de paper-doll-lichaamsanimatie, Archer-volleys op cast,
## remote-stoel-lock volgt de 740 ms paper-doll-heavy, en de [n=0]-nit gesloten op base.
## Runner-only:  godot --path . -- --mpskillfxtimingtest
## Bestaande suites / tests.yml worden niet gewijzigd. Solo / niet-paper-doll moet byte-gelijk aan base blijven.

const SomArena := preload("res://scripts/som/som_arena.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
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

const SLOT_WARRIOR := 0
const SLOT_ARCHER := 1
const SLOT_MAGE := 2
const CLASSES := ["warrior", "archer", "mage"]
const HEAVY_S := 0.74
const FINISHER_S := 0.89
const SOM_ARENA_PATH := "res://scripts/som/som_arena.gd"

## skill_anims.json zoals op base (2ed51d8f); alleen pijlsalvo en pijlenregen verhuizen naar "cast".
const BASE_SKILL_ANIMS := {
	"wervelslag": "finisher", "uitdaging": "cast", "schildstoot": "hit1", "bolwerk": "guard", "aardespleet": "heavy_release",
	"vuur": "cast", "vonkstoot": "cast", "bliksem": "cast", "bevriezen": "cast", "vuurbal": "cast",
	"genees": "cast", "staafstoot": "hit1", "grote_genezing": "cast", "glans": "cast", "lichtkolom": "cast",
	"vonk": "cast", "prismaring": "cast", "bliksemflits": "cast", "overbelasting": "cast", "storm": "cast",
	"scherpschot": "heavy_release", "pijlsalvo": "hit2", "pinpijl": "hit1", "ontwijkschot": "hit1", "pijlenregen": "finisher",
}
## sha256 van de functietekst op base (2ed51d8f): de solo-paden van slag, keten, lock en def.
const GOLDEN_SOLO := {
	"attack": "a160fbc99b4693616c18c2b6181d7d4843c75e49091396d70d9c2a1a58abd27d",
	"_chain_begin_hit": "47a06c93e8d260d5976a885d118b58be820c5576d20811b8fce4a7a5432cd50a",
	"_attack_def": "000439efcff15d74bf6ce58ca2e1c53ca97ef68471060d69b2c20f4b3eebd2c3",
	"_anim_seconds_def": "50450cbd80a59f083465ca938236de3a89f2b2ace601df706f4d16e06fc0b8f4",
	"_swing_anim_def": "d16cbfc8e761cf89c6200d4a5d3227658ca62dbc4a9ffdf5425fa8b04c533200",
	"_frame_lag_charge": "68d2c9cfdc78c98a91eccef79bbcfb4d62f4f48f3c8064b1b79e90405472e2ee",
	"heavy_tick": "30fd03bb712e360826c0c5e9321ab56f25c8a39d5d3766c7a49ffce6bdcd30cb",
	"chain_swing": "ad14410b78072350aaf2f05d00fdee073d74057733b010428e4357570311bd9b",
	"_land": "0ceb2307cc882dfbb9fd8def1df9a8f5e0e1bf8258c9d0f5a5d41bf268281e38",
	"_pd_attack_tex": "25f1f1c80686a60b409e4ac0dec72dd64a57eb8bb01d2b5cb6be6535836cbbf1",
}

var failures := 0
var passes := 0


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
	print("=== mp_skill_fx_timing_tests ===")
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	MpPaperdollSeatC.hold_async = true
	_data_tests()
	_solo_identity_tests()
	_host_fx_tests()
	_guest_fx_tests()
	_remote_heavy_lock_tests()
	_tail_nit_tests()
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	check("SNAPSHOT_CODEC_VERSION blijft 2", Protocol.SNAPSHOT_CODEC_VERSION == 2)
	MpPaperdollSeatC.hold_async = false
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


## Ticks tot het release-frame, onafhankelijk van de arena (60 Hz, naar boven afgerond).
func _want_ticks(anim: String) -> int:
	var spec: Dictionary = MpPaperdollLook.FRAMES[anim]
	var ms := 0.0
	for i in int(spec["release"]):
		ms += float((spec["ms"] as Array)[i])
	return int(ceil(ms * 60.0 / 1000.0 - 0.0001))


func _func_text(src: String, fname: String) -> String:
	var lines := src.split("\n")
	for i in lines.size():
		var l := lines[i]
		if l.begins_with("func %s(" % fname) or l.begins_with("static func %s(" % fname):
			var out := PackedStringArray([l])
			for j in range(i + 1, lines.size()):
				var m := lines[j]
				if m == "" or m.begins_with("\t"):
					out.append(m)
				else:
					break
			while out.size() > 0 and out[out.size() - 1] == "":
				out.remove_at(out.size() - 1)
			return "\n".join(out)
	return ""


# ------------------------------------------------------------------------------------------------- (2) data

func _data_tests() -> void:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpPaperdollSeatC.SKILL_ANIMS_PATH))
	var skills: Dictionary = (doc as Dictionary).get("skills", {}) if doc is Dictionary else {}
	check("skill_anims: pijlsalvo -> cast (was hit2)", MpPaperdollSeatC.skill_anim("pijlsalvo") == "cast")
	check("skill_anims: pijlenregen -> cast (was finisher)", MpPaperdollSeatC.skill_anim("pijlenregen") == "cast")
	var others_ok := skills.size() == BASE_SKILL_ANIMS.size()
	for sid in BASE_SKILL_ANIMS.keys():
		if sid == "pijlsalvo" or sid == "pijlenregen":
			continue
		others_ok = others_ok and str(skills.get(sid, "")) == str(BASE_SKILL_ANIMS[sid])
	check("skill_anims: alle 23 andere skills ongewijzigd t.o.v. base", others_ok)
	# Archer cast: cast_bow zodra 9a2 gemerged is, tot dan de hit2_bow-terugval; beide met een bestaande sheet.
	var res: Dictionary = MpPaperdollLook.resolve("cast", "archer")
	var want_sheet := "cast_bow" if MpPaperdollLook.sheet_for("cast", "archer") != "" else "hit2_bow"
	check("Archer cast resolvet naar %s (%s)" % [want_sheet, "cast-art" if want_sheet == "cast_bow" else "hit2-terugval, 9a2 niet in base"],
			str(res["sheet"]) == want_sheet and (want_sheet == "cast_bow" or (bool(res["fallback"]) and str(res["anim"]) == "hit2")))
	# Release-tabel (ms tot release-frame -> ticks): cast 540 ms = 33, hit2 240 ms = 15.
	check("release cast = 540 ms = 33 ticks", _want_ticks("cast") == 33)
	check("release hit2 = 240 ms = 15 ticks", _want_ticks("hit2") == 15)


# ------------------------------------------------------------------------------------------------- solo = base

func _solo_identity_tests() -> void:
	# De solo-paden van slag, keten, lock en def zijn tekstueel gelijk aan base (sha256 per functie).
	var src := FileAccess.get_file_as_string(SOM_ARENA_PATH)
	for f in GOLDEN_SOLO.keys():
		var got := _func_text(src, f).sha256_text()
		check("solo: %s onveranderd t.o.v. base (sha256)" % f, got == str(GOLDEN_SOLO[f]))
	# Gedrag zonder paper-doll: een los arena-object (geen MP, geen stoelen).
	if GameState.in_mp():
		GameState.exit_mp()
	var arena: SomArena = SomArena.new()
	var room := _room()
	add_child(room)
	arena.room = room
	add_child(arena)
	arena.set_process(false)
	var body := _Body.new()
	room.add_child(body)
	check("solo: geen paper-doll-stoelen", arena._pd_seats.is_empty() and not arena.mp_seats_live())
	for sid in BASE_SKILL_ANIMS.keys():
		if arena._mp_fx_delay_ticks(body, sid) != 0:
			check("solo: FX-uitstel 0 ticks voor %s" % sid, false)
	check("solo: FX-uitstel 0 ticks voor alle 25 skills", arena._mp_fx_delay_ticks(body, "vuur") == 0
			and arena._mp_fx_delay_ticks(null, "vuur") == 0)
	arena._mp_fx_play(0, "vuur")
	check("solo: _mp_fx_play wacht niet (geen uitstel-rij, FX direct)",
			arena._mp_fx_defer.is_empty() and arena.mp_fx_spawn_log.size() == 1 and int(arena.mp_fx_spawn_log[0]["delay"]) == 0)
	# heavy-release: lock 0.890 s (finisher), stoel-lock onaangeroerd, look 890 ms met treffer op 420 ms
	arena.active_id = "dennis"
	arena.swing_lock = 0.0
	arena._coop_slots[1] = "dennis"
	arena._heavy_release("dennis", body, 1.0, 1)
	check("solo _heavy_release: swing_lock = 0.890 s", is_equal_approx(arena.swing_lock, FINISHER_S))
	check("solo _heavy_release: _coop_swing_lock niet gezet (base)", arena._coop_swing_lock.is_empty())
	var sa := body.get_node_or_null("SomAttackAnim") as SomFx.Anim
	if sa != null:
		check("solo _swing(heavy): look 890 ms, treffer op 420 ms",
				is_equal_approx(sa.total_ms(), 890.0) and is_equal_approx(sa.start_of(sa.hit_index), 420.0))
	else:
		# geen held-sheet geladen in deze omgeving: de def blijft finisher
		var d: Dictionary = arena._swing_anim_def("dennis", -1, 1)
		check("solo heavy-def (zonder sheet in de run): finisher 890 ms", is_equal_approx(arena._anim_seconds_def("dennis", d), FINISHER_S))
	arena.free()
	room.free()


# ------------------------------------------------------------------------------------------------- (1) host-FX

func _host_fx_tests() -> void:
	var pack := _boot(true)
	var arena: SomArena = pack["arena"]
	if arena._coop_body(SLOT_ARCHER) == null or arena._pd_of(arena._coop_body(SLOT_ARCHER)) == null:
		check("host: paper-doll-stoelen opgebouwd", false)
		_drop(pack)
		return
	_bake(arena)
	var objs: Node = pack["room"].get_node("Objects")
	var cases := [[SLOT_MAGE, "vuur"], [SLOT_ARCHER, "pijlsalvo"], [SLOT_ARCHER, "pijlenregen"],
			[SLOT_WARRIOR, "schildstoot"], [SLOT_WARRIOR, "wervelslag"], [SLOT_ARCHER, "scherpschot"]]
	for c in cases:
		var slot: int = c[0]
		var sid: String = c[1]
		var body: Node2D = arena._coop_body(slot)
		var seat: MpPaperdollSeatC = arena._pd_of(body)
		_clear(body)
		_clear_fx(objs)
		arena.mp_fx_spawn_log.clear()
		var anim := MpPaperdollSeatC.skill_anim(sid)
		var want := _want_ticks(seat.effective_anim(anim))
		var t0: int = arena._mp_tick
		arena._mp_fx_start(slot, sid)
		var tag := "host %s/%s (%s -> %s)" % [CLASSES[slot], sid, anim, seat.effective_anim(anim)]
		check("%s: lichaam start direct, FX wacht %d ticks" % [tag, want],
				body.get_node_or_null("SomSkillAnim") != null and arena._mp_fx_defer.size() == 1
				and int(arena._mp_fx_defer[0]["delay"]) == want and arena.mp_fx_spawn_log.is_empty() and _fx_count(objs) == 0)
		var spawned_at := -1
		for i in want + 2:
			arena._tick_mp_skills()
			if spawned_at < 0 and arena.mp_fx_spawn_log.size() > 0:
				spawned_at = int(arena._mp_tick) - t0
				if i < want - 1:
					break
		check("%s: FX spawnt op tick %d (release-frame), niet eerder" % [tag, want], spawned_at == want)
		check("%s: spawn = release (>= release-ms, < +1 tick)" % tag, float(want) * 1000.0 / 60.0 >= _release_ms(seat.effective_anim(anim))
				and float(want - 1) * 1000.0 / 60.0 < _release_ms(seat.effective_anim(anim)))
		check("%s: uitstel-rij leeg, FX-sprite aanwezig" % tag, arena._mp_fx_defer.is_empty() and _fx_count(objs) == 1)
	# Cast-release 540 ms = 33 ticks voor de mage (cast_caster, geen terugval)
	check("host mage vuur: cast_caster, release 33 ticks", _want_ticks("cast") == 33 and arena._pd_of(arena._coop_body(SLOT_MAGE)).effective_anim("cast") == "cast")
	# bezet lichaam (slag loopt): de skill-pose speelt niet -> FX direct (geen uitstel)
	var wb: Node2D = arena._coop_body(SLOT_WARRIOR)
	_clear(wb)
	_clear_fx(objs)
	arena.mp_fx_spawn_log.clear()
	var busy := Sprite2D.new()
	busy.name = "SomAttackAnim"
	wb.add_child(busy)
	arena._mp_fx_start(SLOT_WARRIOR, "wervelslag")
	check("host: bezet lichaam -> FX direct (geen uitstel)", arena._mp_fx_defer.is_empty() and arena.mp_fx_spawn_log.size() == 1)
	wb.remove_child(busy)
	busy.free()
	# zonder release (guard/bolwerk): direct
	_clear(wb)
	arena.mp_fx_spawn_log.clear()
	arena._mp_fx_start(SLOT_WARRIOR, "bolwerk")
	check("host: bolwerk (guard, geen release) -> FX direct", arena._mp_fx_defer.is_empty() and arena.mp_fx_spawn_log.size() == 1)
	# paper-doll uit (zelfde MP-sessie, geen sheet-set): identiek aan base = direct
	var saved: Dictionary = arena._pd_seats
	arena._pd_seats = {}
	_clear(wb)
	arena.mp_fx_spawn_log.clear()
	arena._mp_fx_start(SLOT_MAGE, "vuur")
	check("MP zonder paper-doll: FX direct, geen uitstel (base)", arena._mp_fx_defer.is_empty() and arena.mp_fx_spawn_log.size() == 1
			and int(arena.mp_fx_spawn_log[0]["delay"]) == 0)
	arena._pd_seats = saved
	_drop(pack)


# ------------------------------------------------------------------------------------------------- (1) gast-FX

func _guest_fx_tests() -> void:
	var pack := _boot(false)
	var arena: SomArena = pack["arena"]
	if arena.coop_sim_host or arena._pd_of(arena._coop_body(SLOT_MAGE)) == null:
		check("gast: paper-doll-stoelen opgebouwd", false)
		_drop(pack)
		return
	_bake(arena)
	var objs: Node = pack["room"].get_node("Objects")
	var body: Node2D = arena._coop_body(SLOT_MAGE)
	var idx: int = arena._mp_skill_idx(SLOT_MAGE, "vuur")
	check("gast: vuur staat op een skillpositie", idx >= 1)
	# 60 Hz-frames: precies 33 ticks, spawn op de 33e
	_clear(body)
	_clear_fx(objs)
	arena.mp_fx_spawn_log.clear()
	arena._mp_fx_guest_edge(SLOT_MAGE, idx)
	check("gast: FX-flank -> FX wacht 33 ticks, lichaam start direct (geen staart)",
			arena._mp_fx_defer.size() == 1 and int(arena._mp_fx_defer[0]["delay"]) == 33 and body.get_node_or_null("SomSkillAnim") != null)
	var n := 0
	while arena.mp_fx_spawn_log.is_empty() and n < 60:
		arena._mp_fx_guest_step(SomArena.TICK_DT)
		n += 1
	check("gast: spawn op frame 33 (540 ms) bij 60 Hz", n == 33 and arena.mp_fx_spawn_log.size() == 1 and _fx_count(objs) == 1)
	# 30 fps-frames (2 ticks per frame): nooit vóór 540 ms, hooguit 1 frame te laat
	_clear(body)
	_clear_fx(objs)
	arena.mp_fx_spawn_log.clear()
	arena._mp_fx_seen.clear()
	arena._mp_fx_guest_edge(SLOT_MAGE, idx)
	var frames := 0
	while arena.mp_fx_spawn_log.is_empty() and frames < 60:
		arena._mp_fx_guest_step(1.0 / 30.0)
		frames += 1
	var elapsed_ms := float(frames) * 1000.0 / 30.0
	check("gast 30 fps: spawn na %d frames (%.0f ms), >= 540 ms en < 540 + 1 frame" % [frames, elapsed_ms],
			elapsed_ms >= 540.0 and elapsed_ms < 540.0 + 34.0)
	# gast met staart: lichaam komt uit _pd_guest_act, FX-uitstel is dezelfde tickformule als de host
	_clear(body)
	_clear_fx(objs)
	arena.mp_fx_spawn_log.clear()
	arena._mp_fx_seen.clear()
	arena._pd_tail_live = true
	arena._mp_fx_guest_edge(SLOT_MAGE, idx)
	check("gast met staart: FX-uitstel 33 ticks, lichaam nog niet door de FX-flank gestart",
			arena._mp_fx_defer.size() == 1 and int(arena._mp_fx_defer[0]["delay"]) == 33 and body.get_node_or_null("SomSkillAnim") == null)
	arena._pd_tail_live = false
	# host en gast: dezelfde ticks voor dezelfde skill (alle 25 skills, per klasse)
	var host_pack := _boot(true)
	var harena: SomArena = host_pack["arena"]
	_bake(harena)
	var same := true
	for c in [[SLOT_MAGE, "vuur"], [SLOT_ARCHER, "pijlsalvo"], [SLOT_ARCHER, "pijlenregen"], [SLOT_WARRIOR, "wervelslag"],
			[SLOT_WARRIOR, "schildstoot"], [SLOT_ARCHER, "scherpschot"], [SLOT_WARRIOR, "bolwerk"]]:
		var hb: Node2D = harena._coop_body(int(c[0]))
		var gb: Node2D = arena._coop_body(int(c[0]))
		_clear(hb)
		_clear(gb)
		if harena._mp_fx_delay_ticks(hb, str(c[1])) != arena._mp_fx_delay_ticks(gb, str(c[1])):
			same = false
	check("host en gast: dezelfde FX-uitstelticks per skill", same)
	_drop(host_pack)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- (3) remote-lock

func _remote_heavy_lock_tests() -> void:
	var pack := _boot(true)
	var arena: SomArena = pack["arena"]
	var body: Node2D = arena._coop_body(SLOT_ARCHER)
	if body == null or arena._pd_of(body) == null:
		check("heavy-lock: paper-doll remote stoel", false)
		_drop(pack)
		return
	_bake(arena)
	var hid := str(arena._coop_slots[SLOT_ARCHER])
	var seat: MpPaperdollSeatC = arena._pd_of(body)
	# Meting: meter-groei tijdens 60 ticks (1 s) na een ally-heavy, host-volgorde van coop_host_step (lock-decay, dan _tick_mp_skills)
	var gain_pd := _meter_gain_after_heavy(arena, hid, body, 60)
	var lock_pd := float(gain_pd["lock0"])
	print("MEASURE heavy remote paper-doll: lock=%.3f s, meter-groei in 60 ticks = %d (locked ticks %d)" % [lock_pd, gain_pd["gain"], 60 - int(gain_pd["gain"])])
	check("remote paper-doll-heavy: _coop_swing_lock = 0.740 s", is_equal_approx(lock_pd, HEAVY_S))
	var locked := 0
	var sim_lock := HEAVY_S
	for i in 60:
		sim_lock = maxf(0.0, sim_lock - SomArena.TICK_DT)
		if sim_lock > 0.0:
			locked += 1
	check("remote paper-doll-heavy: meter staat %d ticks stil (740 ms), groei %d van 60" % [locked, int(gain_pd["gain"])],
			locked >= 43 and int(gain_pd["gain"]) == 60 - locked)
	# Zelfde actie zonder paper-doll (LAN-co-op / base): lock niet gezet, meter groeit door
	var saved: Dictionary = arena._pd_seats
	arena._pd_seats = {}
	var gain_base := _meter_gain_after_heavy(arena, hid, body, 60)
	print("MEASURE heavy remote zonder paper-doll (base): lock=%.3f s, meter-groei in 60 ticks = %d" % [float(gain_base["lock0"]), gain_base["gain"]])
	check("remote zonder paper-doll: _coop_swing_lock niet gezet door loslaten (base)", is_equal_approx(float(gain_base["lock0"]), 0.0))
	check("remote zonder paper-doll: meter groeit door (60 van 60 ticks, base)", int(gain_base["gain"]) == 60)
	arena._pd_seats = saved
	# _pd_attack_tex één keer: de meegegeven textuur (of null) gaat ongewijzigd naar _swing, geen tweede lookup
	_clear(body)
	arena._swing(hid, body, 1.0, -1, 1, seat.tex("heavy_release"), true)
	var a1 := body.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("_swing(pd_known, tex): de meegegeven heavy_release-sheet speelt, 740 ms",
			a1 != null and a1.texture == seat.tex("heavy_release") and is_equal_approx(a1.total_ms(), 740.0))
	_clear(body)
	arena._swing(hid, body, 1.0, -1, 1, null, true)
	var a2 := body.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("_swing(pd_known, null): geen tweede _pd_attack_tex-lookup (geen paper-doll-sheet), 890 ms-finisher-def",
			a2 == null or (a2.texture != seat.tex("heavy_release") and is_equal_approx(a2.total_ms(), 890.0)))
	_clear(body)
	arena._swing(hid, body, 1.0, -1, 1)
	var a3 := body.get_node_or_null("SomAttackAnim") as SomFx.Anim
	check("_swing zonder hint: oud gedrag (lookup in _swing), paper-doll-sheet 740 ms",
			a3 != null and a3.texture == seat.tex("heavy_release") and is_equal_approx(a3.total_ms(), 740.0))
	_drop(pack)


## Laat een heavy los, tik daarna n host-ticks (lock-decay zoals coop_host_step, dan _tick_mp_skills) en meet de meter-groei.
func _meter_gain_after_heavy(arena: SomArena, hid: String, body: Node2D, n: int) -> Dictionary:
	var slot := SLOT_ARCHER
	_clear(body)
	arena._coop_swing_lock.clear()
	arena._mp_st(slot)["meter_ticks"] = 0
	arena.heavy_hold[hid] = 30
	arena._heavy_release(hid, body, 1.0, 1)
	var lock0 := float(arena._coop_swing_lock.get(slot, 0.0))
	var before := int(arena._mp_st(slot)["meter_ticks"])
	for i in n:
		for sl in arena._coop_swing_lock.keys():
			arena._coop_swing_lock[sl] = maxf(0.0, float(arena._coop_swing_lock[sl]) - SomArena.TICK_DT)
		arena._tick_mp_skills()
	return {"lock0": lock0, "gain": int(arena._mp_st(slot)["meter_ticks"]) - before}


# ------------------------------------------------------------------------------------------------- (4) [n=0]-nit

func _tail_nit_tests() -> void:
	var pl := [{"slot": 0, "x": 0, "y": 0, "face": 0, "hp": 10, "mp": 10, "flags": 0}]
	var only_bad := Codec.pack_snapshot(1, pl, [], [], [], [], [{"slot": 9, "kind": 1, "seq": 1}, {"slot": -3, "kind": 1, "seq": 1}])
	check("base: alleen ongeldige slots -> geen anim-staart (geen [n=0])", not Codec.unpack_snapshot(only_bad).has("anim_seats")
			and only_bad == Codec.pack_snapshot(1, pl, [], [], [], [], []))
	# Een host van vóór de fix kan [n=0] sturen: handgemaakte staart [mp n=0][anim n=0]
	var old_host := Codec.pack_snapshot(1, pl, [], [], [], [], [{"slot": 1, "kind": 1, "seq": 1}])
	old_host = old_host.slice(0, old_host.size() - 4)
	old_host.append(0)
	var d := Codec.unpack_snapshot(old_host)
	check("oude host [mp n=0][anim n=0]: decoder geeft lege anim_seats", d.has("anim_seats") and (d["anim_seats"] as Array).is_empty())
	var pack := _boot(false)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(SLOT_ARCHER)
	if av == null or arena._pd_of(av) == null:
		check("nit: gast met paper-doll-stoel", false)
		_drop(pack)
		return
	_bake(arena)
	var face := SomArena._coop_face_bits(Vector2i.DOWN)
	var row0 := {"slot": SLOT_ARCHER, "x": 200, "y": 200, "face": face, "hp": 150, "mp": 10, "flags": 200 << 8}
	arena.apply_coop_snapshot({"players": [row0]})
	_clear(av)
	var row1 := row0.duplicate()
	row1["hp"] = 120
	var snap := {"players": [row1], "anim_seats": d["anim_seats"]}
	arena.apply_coop_snapshot(snap)
	check("nit gesloten: lege staart is niet tail-live, HP-daling geeft nog 9b-hurt",
			not arena._pd_tail_live and av.get_node_or_null("SomHurtAnim") != null)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- helpers

func _release_ms(anim: String) -> float:
	var spec: Dictionary = MpPaperdollLook.FRAMES[anim]
	var ms := 0.0
	for i in int(spec["release"]):
		ms += float((spec["ms"] as Array)[i])
	return ms


func _fx_count(objs: Node) -> int:
	var n := 0
	for c in objs.get_children():
		if str(c.name).contains("MpSkillFx"):
			n += 1
	return n


func _clear_fx(objs: Node) -> void:
	for c in objs.get_children():
		if str(c.name).contains("MpSkillFx"):
			objs.remove_child(c)
			c.free()


func _bake(arena: SomArena) -> void:
	for slot in arena._pd_seats:
		(arena._pd_seats[slot] as MpPaperdollSeatC).force_bake()
	arena._pd_tick()


func _room() -> Node:
	var room := _PdRoom.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	return room


func _boot(host: bool) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var s: MpSession = MpSessionC.new()
	for i in CLASSES.size():
		var cls: String = CLASSES[i]
		var h := BuilderC.build_hero(i, cls, "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear(cls)})
		s.set_seat_hero(i, h, i == 0)
	GameState.enter_mp(s, true)
	var room := _room()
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
	for i in CLASSES.size():
		var cls: String = CLASSES[i]
		var look: Dictionary = MpPaperdollLook.default_look(cls).duplicate()
		look["class"] = cls
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": AvatarBlob.base_hero(cls),
				"character_id": AvatarBlob.base_hero(cls), "class": cls,
				"look": AvatarBlob.encode(look), "controller": "local" if i == 0 else "remote",
				"room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	arena.setup_coop(sess, roster, 0)
	for i in range(1, CLASSES.size()):
		var av: Node2D = arena._coop_body(i)
		if av != null:
			av.position = Vector2(200 + 20 * i, 200)
	return {"arena": arena, "session": sess, "room": room}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _clear(n: Node) -> void:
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


class _Body:
	extends Node2D
	var facing := Vector2i.DOWN

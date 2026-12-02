extends Node
## 5b-2 stap 2: MP-input-routing (BTN_CAST + cast_idx in de 6-byte input), host-side mp_cast via het
## inputpad, FX-puls naar guests via de snapshot-`frame`-nibble, en de T1-vervolgfix (eerste frame).
## Runner-only (geen tests.yml-rij).  godot --path . -- --mpcasttest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const RulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const MapMonsterC := preload("res://scripts/dungeon/map_monster.gd")
const TouchC := preload("res://scripts/touch_controls.gd")
const UiTouchC := preload("res://scripts/ui/ui_touch.gd")
const QuickC := preload("res://scripts/mp/mp_quick_skills.gd")
const SomHudC := preload("res://scripts/som/som_hud.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")

const DT := 1.0 / 60.0
const SEED := 20261202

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


func _boot(classes: Array, levels: Array, ctrls: Array, host := true) -> Dictionary:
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
	sess.is_host = host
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
	_codec_tests()
	_host_tests()
	_cast_edge_tests()
	_guest_fx_tests()
	_request_tests()
	_first_frame_tests()
	_meter_wire_tests()
	await _hud_tests()
	await _review_nits()
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


## Eerste positie (1-based) in de klasse-lijst van dit soort (spell/technique) die deze held heeft.
func _idx_of_kind(arena: SomArena, slot: int, want_spell: bool) -> int:
	var hero: Dictionary = arena._mp_hero(slot)
	var list := MpClassDataC.skills(RulesC.class_of(hero))
	for i in list.size():
		var sk: Dictionary = list[i]
		var id := str(sk.get("id", ""))
		if RulesC.is_spell(sk) == want_spell and RulesC.unlocked(hero, id) and str(sk.get("effect", {}).get("type", "")) != "revive":
			return i + 1
	return 0


func _cast_row(slot: int, idx: int) -> Dictionary:
	return {"slot": slot, "stick": Vector2.ZERO, "buttons": Codec.BTN_CAST, "lock_idx": -1, "cast_idx": idx}


func _snap_row(arena: SomArena, slot: int) -> Dictionary:
	var snap := Codec.unpack_snapshot(arena.coop_encode_snapshot(arena.sim_tick))
	for r in snap.get("players", []):
		if int(r.get("slot", -1)) == slot:
			return r
	return {}


func _codec_tests() -> void:
	var a := Codec.pack_input(1, Vector2(0.5, 0), Codec.BTN_ATTACK, 2, 3)
	check("codec: zonder BTN_CAST blijft byte 5 nul (ook als cast_idx meegegeven wordt)", a.size() == 6 and a[5] == 0)
	var old := Codec.unpack_input(Codec.pack_input(1, Vector2(0.5, 0), Codec.BTN_ATTACK, 2))
	check("codec: zonder BTN_CAST geen cast_idx-sleutel (zelfde dictionary als voor 5b-2)",
			not old.has("cast_idx") and old.keys().size() == 4)
	var b := Codec.pack_input(2, Vector2.ZERO, Codec.BTN_CAST, -1, 3)
	var u := Codec.unpack_input(b)
	check("codec: BTN_CAST + cast_idx 3 -> 6 bytes, byte 5 = 3, unpack geeft cast_idx 3",
			b.size() == 6 and b[5] == 3 and int(u.get("cast_idx", -1)) == 3 and (int(u["buttons"]) & Codec.BTN_CAST) != 0)
	var w := Codec.unpack_wire_input(Codec.pack_wire_input(2, Vector2.ZERO, Codec.BTN_CAST | Codec.BTN_DODGE, 4, 5))
	check("codec: wire-input round-trip houdt cast_idx 5, lock 4 en dodge-bit",
			int(w.get("cast_idx", -1)) == 5 and int(w.get("lock_idx", -9)) == 4 and (int(w["buttons"]) & Codec.BTN_DODGE) != 0)
	check("codec: BTN_CAST (32) botst niet met bestaande bits", Codec.BTN_CAST == 32 and (Codec.BTN_CAST & (Codec.BTN_ATTACK
			| Codec.BTN_RING | Codec.BTN_LOCK_TAP | Codec.BTN_DODGE | Codec.BTN_ATTACK_HELD)) == 0)
	var p15 := Codec.pack_input(1, Vector2.ZERO, Codec.BTN_CAST, -1, 15)
	var p6 := Codec.pack_input(1, Vector2.ZERO, Codec.BTN_CAST, -1, RulesC.CAST_IDX_MAX + 1)
	check("codec: pack_input clampt cast_idx op CAST_IDX_MAX (%d), niet op 15" % RulesC.CAST_IDX_MAX,
			p15[5] == RulesC.CAST_IDX_MAX and p6[5] == RulesC.CAST_IDX_MAX and p15[5] != 15)
	var raw := Codec.pack_input(1, Vector2.ZERO, Codec.BTN_CAST, -1, 3)
	raw[5] = 15
	var u15 := Codec.unpack_input(raw)
	raw[5] = RulesC.CAST_IDX_MAX + 1
	var u6 := Codec.unpack_input(raw)
	raw[5] = RulesC.CAST_IDX_MAX
	var u5 := Codec.unpack_input(raw)
	check("codec: unpack van cast_idx > CAST_IDX_MAX (15 en %d) is 0/genegeerd; %d blijft geldig" % [
			RulesC.CAST_IDX_MAX + 1, RulesC.CAST_IDX_MAX],
			int(u15.get("cast_idx", -1)) == 0 and int(u6.get("cast_idx", -1)) == 0
			and int(u5.get("cast_idx", -1)) == RulesC.CAST_IDX_MAX)


func _host_tests() -> void:
	var pack := _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "remote"])
	var arena: SomArena = pack["arena"]
	var sess: Session = pack["session"]
	var mon := _enemy(arena, Vector2(100, 96))      # doelwit binnen bereik van alle stoelen
	var si := _idx_of_kind(arena, 0, true)
	check("host: mage lv20 heeft een spell in de klasse-lijst (positie %d)" % si, si > 0)
	var hero0: Dictionary = arena._mp_hero(0)
	hero0["mp"] = int(hero0.get("max_mp", 999)) if int(hero0.get("max_mp", 0)) > 0 else 999
	var mp0 := int(hero0["mp"])
	arena._apply_coop_input(_cast_row(0, si), DT)
	check("host: BTN_CAST + cast_idx -> mp_cast (count 1, spell_cd > 0, MP omlaag)",
			int(arena.mp_cast_count.get(0, 0)) == 1 and int(arena._mp_st(0)["spell_cd"]) > 0 and int(hero0["mp"]) < mp0)
	arena._apply_coop_input(_cast_row(0, si), DT)
	check("host: tweede frame dezelfde hold is geen nieuwe poging (rising-edge; count blijft 1)",
			int(arena.mp_cast_count.get(0, 0)) == 1 and int(arena.mp_cast_attempts.get(0, 0)) == 1)
	var rej := arena.mp_cast_rejected_idx
	arena._apply_coop_input(_cast_row(0, 0), DT)
	arena._apply_coop_input(_cast_row(0, 9), DT)
	check("host: cast_idx 0 (geen flank) en 9 (buiten de lijst, één geweigerde poging) doen geen extra succes",
			arena.mp_cast_rejected_idx == rej + 1 and int(arena.mp_cast_count.get(0, 0)) == 1
			and int(arena.mp_cast_attempts.get(0, 0)) == 2)
	var row0 := _snap_row(arena, 0)
	check("FX: snapshot-rij van de caster draagt frame = skillpositie %d" % si, int(row0.get("frame", -1)) == si)
	check("FX: host logt/speelt de skill-FX (id via de klasse-lijst)", arena.mp_fx_log.size() == 1
			and str(arena.mp_fx_log[0]["id"]) == arena.mp_skill_id_at(0, si))
	check("FX: niet-castende stoel 1 heeft frame 0", int(_snap_row(arena, 1).get("frame", -1)) == 0)
	# remote stoel via het sessie-inputpad (peer -> slot), technique met volle meter
	var ti := _idx_of_kind(arena, 1, false)
	arena._mp_st(1)["meter_ticks"] = RulesC.METER_FULL_TICKS
	sess._peer_to_slot[77] = 1
	var wire := Codec.pack_wire_input(1, Vector2.ZERO, Codec.BTN_CAST, -1, ti)
	sess._handle_raw_packet(77, wire)
	arena.coop_host_step(sess._inputs.duplicate(true), DT)
	sess._inputs.clear()
	check("host: remote warrior-technique (positie %d) via wire-pakket + coop_host_step -> count 1, meter leeg" % ti,
			ti > 0 and int(arena.mp_cast_count.get(1, 0)) == 1 and int(arena._mp_st(1)["meter_ticks"]) < RulesC.METER_FULL_TICKS)
	var hero2: Dictionary = arena._mp_hero(2)
	var locked_idx := 0
	var list2 := MpClassDataC.skills(RulesC.class_of(hero2))
	var saved: Variant = hero2.get("skills", []).duplicate()
	hero2["skills"] = []
	locked_idx = 1 if list2.size() > 0 else 0
	var before := int(arena.mp_cast_count.get(2, 0))
	arena._apply_coop_input(_cast_row(2, locked_idx), DT)
	check("host: niet-ontgrendelde skill via het inputpad geweigerd", int(arena.mp_cast_count.get(2, 0)) == before)
	hero2["skills"] = saved
	for i in RulesC.FX_PULSE_TICKS:
		arena._tick_mp_skills()
	check("FX: na FX_PULSE_TICKS (%d) host-ticks is frame weer 0" % RulesC.FX_PULSE_TICKS,
			int(_snap_row(arena, 0).get("frame", -1)) == 0)
	mon.free()
	_drop(pack)


func _guest_fx_tests() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["remote", "local"], false)
	var arena: SomArena = pack["arena"]
	var got: Array = []
	arena.mp_skill_fx.connect(func(slot: int, id: String) -> void: got.append([slot, id]))
	var si := _idx_of_kind(arena, 0, true)
	var row := {"slot": 0, "x": 64, "y": 80, "face": 2, "hp": int(arena._mp_hero(0).get("hp", 1)), "flags": 0, "frame": si}
	arena.apply_coop_snapshot({"players": [row], "enemies": []})
	check("guest: frame 0 -> %d speelt de FX van de host-skill (id uit de eigen klasse-lijst)" % si,
			got.size() == 1 and int(got[0][0]) == 0 and str(got[0][1]) == arena.mp_skill_id_at(0, si))
	arena.apply_coop_snapshot({"players": [row], "enemies": []})
	check("guest: dezelfde snapshot nogmaals (interp/20 Hz) speelt niet opnieuw", got.size() == 1)
	var row0 := row.duplicate()
	row0["frame"] = 0
	arena.apply_coop_snapshot({"players": [row0], "enemies": []})
	arena.apply_coop_snapshot({"players": [row], "enemies": []})
	check("guest: na frame 0 opnieuw dezelfde positie = nieuwe cast, nieuwe FX", got.size() == 2)
	check("guest: geen mp_cast op de guest (count blijft leeg)", arena.mp_cast_count.is_empty())
	_drop(pack)


func _request_tests() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	check("aanvraag: positie 6 en 0 geweigerd", not arena.mp_request_cast(6) and not arena.mp_request_cast(0))
	check("aanvraag (host): positie 2 geaccepteerd", arena.mp_request_cast(2))
	var p1 := arena.coop_poll_local_input()
	var p2 := arena.coop_poll_local_input()
	check("aanvraag (host): BTN_CAST + cast_idx 2 precies 1 poll-frame",
			(int(p1["buttons"]) & Codec.BTN_CAST) != 0 and int(p1.get("cast_idx", 0)) == 2
			and (int(p2["buttons"]) & Codec.BTN_CAST) == 0 and not p2.has("cast_idx"))
	var sess: Session = pack["session"]
	sess.local_slot = 0
	sess.set_local_input(Vector2.ZERO, false, false, false)
	sess._inputs.clear()
	sess._collect_local_input()
	var plain: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	sess.set_local_cast(4)
	sess._collect_local_input()
	var cast: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	check("sessie: lokale rij zonder cast heeft geen cast_idx; met set_local_cast(4) BTN_CAST + cast_idx 4",
			not plain.has("cast_idx") and int(cast.get("cast_idx", 0)) == 4 and (int(cast["buttons"]) & Codec.BTN_CAST) != 0)
	sess._inputs.clear()
	sess.set_local_cast(15)
	sess._collect_local_input()
	var bad15: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	sess.set_local_cast(RulesC.CAST_IDX_MAX + 1)
	sess._collect_local_input()
	var bad6: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	sess.set_local_cast(RulesC.CAST_IDX_MAX)
	sess._collect_local_input()
	var ok5: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	sess.set_local_cast(0)
	sess._collect_local_input()
	var zero: Dictionary = sess._inputs[0]
	sess._inputs.clear()
	check("sessie: set_local_cast buiten 1..CAST_IDX_MAX is 0/genegeerd (15 en %d); %d blijft geldig, 0 zet het bit uit" % [
			RulesC.CAST_IDX_MAX + 1, RulesC.CAST_IDX_MAX],
			(int(bad15.get("buttons", 0)) & Codec.BTN_CAST) == 0 and not bad15.has("cast_idx")
			and (int(bad6.get("buttons", 0)) & Codec.BTN_CAST) == 0 and not bad6.has("cast_idx")
			and int(ok5.get("cast_idx", 0)) == RulesC.CAST_IDX_MAX and (int(ok5["buttons"]) & Codec.BTN_CAST) != 0
			and (int(zero.get("buttons", 0)) & Codec.BTN_CAST) == 0 and not zero.has("cast_idx"))
	_drop(pack)
	var gp := _boot(["mage", "warrior"], [20, 20], ["remote", "local"], false)
	var ga: SomArena = gp["arena"]
	ga.mp_request_cast(1)
	var n := 0
	for i in 5:
		if int(ga.coop_poll_local_input().get("buttons", 0)) & Codec.BTN_CAST:
			n += 1
	check("aanvraag (guest): BTN_CAST %d poll-frames vastgehouden (30 Hz input pakt hem zeker)" % RulesC.CAST_HOLD_FRAMES,
			n == RulesC.CAST_HOLD_FRAMES)
	_drop(gp)
	var solo := SomArena.new()
	add_child(solo)
	solo.set_process(false)
	check("solo: mp_request_cast weigert en coop_poll_local_input blijft {}",
			not solo.mp_request_cast(1) and solo.coop_poll_local_input().is_empty())
	solo.free()


func _first_frame_tests() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	var sess: Session = pack["session"]
	check("eerste frame: na setup_coop is coop_host_driven false", not arena.coop_host_driven)
	sess.arena_drive = false
	sess.attach_arena(arena)
	check("eerste frame: attach zonder arena_drive laat coop_host_driven false", not arena.coop_host_driven)
	sess.arena_drive = true
	sess.attach_arena(arena)
	check("eerste frame: host-sessie met arena_drive zet coop_host_driven bij attach (geen dubbele eerste tik)",
			arena.coop_host_driven)
	_drop(pack)
	var gp := _boot(["mage", "warrior"], [20, 20], ["remote", "local"], false)
	var gs: Session = gp["session"]
	gs.arena_drive = true
	gs.attach_arena(gp["arena"])
	check("eerste frame: guest-sessie zet coop_host_driven niet", not (gp["arena"] as SomArena).coop_host_driven)
	_drop(gp)


func _meter_wire_tests() -> void:
	var plain := Codec.pack_snapshot(7, [], [], [], [])
	var plain2 := Codec.pack_snapshot(7, [], [], [], [], [])
	check("B1-draad: zonder MP-stoelen geen extra bytes en geen mp_seats-sleutel",
			plain == plain2 and not Codec.unpack_snapshot(plain).has("mp_seats"))
	var rows := [{"slot": 0, "meter": 60, "spell_cd": 0}, {"slot": 2, "meter": 31, "spell_cd": 45}]
	var withmp := Codec.pack_snapshot(7, [], [], [], [], rows)
	var u := Codec.unpack_snapshot(withmp)
	check("B1-draad: MP-staart = 1 + 2 × %d bytes, round-trip meter/spell_cd per stoel" % Codec.MP_SEAT_WIRE_BYTES,
			withmp.size() == plain.size() + 1 + 2 * Codec.MP_SEAT_WIRE_BYTES and u.get("mp_seats", []) == rows)


func _rects_overlap_circle(r: Rect2, c: Vector2, rad: float) -> bool:
	var q := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
	return q.distance_to(c) < rad


## Geen overlap met A/B (tikcirkel straal × 1,25), joystick (tikcirkel), KERN-/MENU-/RUN-tikvlakken, elkaar en scherm.
func _layout_ok(tc: Control, rects: Array) -> String:
	var br := float(tc.button_radius) * 1.25
	var kern: Rect2 = UiTouchC.hit_rect(tc.kern_rect(), 4.0)
	var safe := Rect2(Vector2(tc.safe_inset.x, tc.safe_inset.y), tc.size - Vector2(tc.safe_inset.x + tc.safe_inset.z, tc.safe_inset.y + tc.safe_inset.w))
	for i in rects.size():
		var r: Rect2 = rects[i]
		if not UiTouchC.big_enough(r):
			return "knop %d < 25" % i
		if not safe.encloses(r):
			return "knop %d buiten safe area %s" % [i, str(r)]
		if _rects_overlap_circle(r, tc.a_center(), br):
			return "knop %d raakt A" % i
		if _rects_overlap_circle(r, tc.b_center(), br):
			return "knop %d raakt B" % i
		if _rects_overlap_circle(r, tc.stick_center(), tc.stick_reach()):
			return "knop %d raakt joystick" % i
		if r.intersects(kern):
			return "knop %d raakt KERN" % i
		if r.intersects(UiTouchC.hit_rect(tc.menu_rect(), 4.0)) or r.intersects(UiTouchC.hit_rect(tc.run_rect(), 2.0)):
			return "knop %d raakt MENU/RUN" % i
		for j in i:
			if r.intersects(rects[j]):
				return "knop %d raakt knop %d" % [i, j]
	return ""


## Punt 6: icoon 16×16 op (4, 4), label onder/naast (niet over icoon/knop/A/B/joystick/andere labels), in de safe area.
func _labels_ok(tc: Control, q: Control) -> String:
	var br := float(tc.button_radius) * 1.25
	var safe := Rect2(Vector2(tc.safe_inset.x, tc.safe_inset.y),
			tc.size - Vector2(tc.safe_inset.x + tc.safe_inset.z, tc.safe_inset.y + tc.safe_inset.w))
	safe.position += tc.position
	var labels: Array = []
	for i in q.buttons.size():
		var b: Dictionary = q.buttons[i]
		var r: Rect2 = b["rect"]
		var ir := QuickC.icon_rect(r)
		var lr: Rect2 = b.get("label", Rect2())
		if ir.size != Vector2(16, 16) or ir.position != r.position + Vector2(4, 4):
			return "knop %d: icoon is niet 16×16 op (4, 4) (%s)" % [i, str(ir)]
		if lr.size == Vector2.ZERO:
			return "knop %d: geen label-plek" % i
		if ir.intersects(lr):
			return "knop %d: label over het icoon" % i
		if r.intersects(lr):
			return "knop %d: label over de knop" % i
		if not safe.encloses(lr):
			return "knop %d: label buiten safe area %s" % [i, str(lr)]
		if _rects_overlap_circle(lr, tc.position + tc.a_center(), br):
			return "knop %d: label raakt A" % i
		if _rects_overlap_circle(lr, tc.position + tc.b_center(), br):
			return "knop %d: label raakt B" % i
		if _rects_overlap_circle(lr, tc.position + tc.stick_center(), tc.stick_reach()):
			return "knop %d: label raakt joystick" % i
		for j in q.buttons.size():
			if i == j:
				continue
			if lr.intersects(q.buttons[j]["rect"]):
				return "label %d raakt knop %d" % [i, j]
		for j in labels.size():
			if lr.intersects(labels[j]):
				return "label %d raakt label %d" % [i, j]
		labels.append(lr)
	return ""


func _shots_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			return str(a).substr(8)
	return ""


func _hud_tests() -> void:
	var pack := _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["local", "remote", "ai", "remote"])
	var arena: SomArena = pack["arena"]
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.2, 0.17)
	bg.size = Vector2(384, 216)
	bg.z_index = -10
	(pack["room"] as Node).add_child(bg)
	(pack["room"] as Node).move_child(bg, 0)
	var layer := CanvasLayer.new()
	layer.name = "TouchControls"
	(pack["room"] as Node).add_child(layer)
	var tc: Control = TouchC.new()
	tc.name = "Control"
	layer.add_child(tc)
	tc.analog_only = true
	tc.show_menu = true
	tc.show_run = true
	TouchC.touch_mode = true
	arena.touch = tc
	var hud: Node = SomHudC.new()
	hud.arena = arena
	arena.add_child(hud)
	arena.hud = hud
	await get_tree().process_frame
	tc.refit()
	var q: Control = arena.mp_ensure_quick_skills()
	await get_tree().process_frame
	q.refresh()
	check("A2: MP maakt de snelknoppen aan (zichtbaar met touch-HUD, %d knoppen)" % q.buttons.size(),
			q != null and q.shown() and q.buttons.size() == QuickC.MAX_BUTTONS)
	var rects: Array = []
	for b in q.buttons:
		rects.append(b["rect"])
	var all_big := true
	for r in rects:
		all_big = all_big and (r as Rect2).size.x >= 25.0 and (r as Rect2).size.y >= 25.0
	check("A2: elke knop tikvlak >= UiTouch.TOUCH_MIN (25 × 25)", all_big and rects.size() > 0)
	var why := _layout_ok(tc, rects)
	check("A2: 384×216, normale maat: geen overlap met A/B/joystick/KERN/MENU/RUN/elkaar, binnen beeld %s" % why, why == "")
	var labels_ok := true
	for b in q.buttons:
		var nm := MpClassDataC.skill_name(str(b["id"]))
		labels_ok = labels_ok and nm != "" and QuickC.short_label(str(b["id"])) == nm.split(" ")[0].substr(0, 5)
	check("A2: labels via MpClassData.skill_name (%s)" % ", ".join(q.buttons.map(func(b): return MpClassDataC.skill_name(str(b["id"])))), labels_ok)
	var lwhy := _labels_ok(tc, q)
	check("A2: icoon 16×16 op (4, 4), label onder/naast (niet over icoon/knop/A/B/joystick), in beeld %s" % lwhy, lwhy == "")
	# safe-insets + touch-maten
	var base_r := float(tc.button_radius)
	var worst := ""
	var lworst := ""
	for scale in [0.85, 1.0, 1.15]:
		for ins in [Vector4.ZERO, Vector4(24, 6, 32, 16), Vector4(0, 0, 48, 24)]:
			UiTouchC.insets_override = ins
			tc.button_radius = base_r * scale
			tc.refit()
			q.refresh()
			var rr: Array = []
			for b in q.buttons:
				rr.append(b["rect"])
			var w := _layout_ok(tc, rr)
			if w != "" and worst == "":
				worst = "schaal %.2f inset %s: %s" % [scale, str(ins), w]
			var lw := _labels_ok(tc, q)
			if lw != "" and lworst == "":
				lworst = "schaal %.2f inset %s: %s" % [scale, str(ins), lw]
	check("A2: ook bij safe-insets en touch_size 0,85/1,0/1,15 geen overlap %s" % worst, worst == "")
	check("A2: labels ook bij safe-insets en touch_size 0,85/1,0/1,15 vrij van icoon/knoppen/A/B/joystick %s" % lworst, lworst == "")
	UiTouchC.insets_override = null
	tc.button_radius = base_r
	tc.refit()
	q.refresh()
	# tik -> cast_idx
	var tap_ok := true
	for i in q.buttons.size():
		var ev := InputEventScreenTouch.new()
		ev.pressed = true
		ev.position = q.get_global_transform_with_canvas() * (q.buttons[i]["rect"] as Rect2).get_center()
		q._input(ev)
		var poll := arena.coop_poll_local_input()
		tap_ok = tap_ok and (int(poll["buttons"]) & Codec.BTN_CAST) != 0 and int(poll.get("cast_idx", 0)) == int(q.buttons[i]["idx"])
	check("A2: tik op elke knop -> BTN_CAST + juiste cast_idx (%s)" % str(q.buttons.map(func(b): return b["idx"])), tap_ok)
	var c0: Vector2 = q.get_global_transform_with_canvas() * (q.buttons[0]["rect"] as Rect2).get_center()
	check("A2: snelknop claimt zijn tik (touch_controls laat hem liggen), A-knop niet",
			q.claims_touch(c0) and not q.claims_touch(tc.get_global_transform_with_canvas() * tc.a_center()))
	# dimmen
	var spell_id := ""
	for b in q.buttons:
		if RulesC.is_spell(RulesC.skill("mage", str(b["id"]))):
			spell_id = str(b["id"])
			break
	arena._mp_st(0)["spell_cd"] = 0
	var r1 := arena.mp_skill_ready(0, spell_id)
	arena._mp_st(0)["spell_cd"] = 30
	check("A2: dimmen volgt spell_cd (klaar bij 0, niet klaar bij 30)", spell_id != "" and r1 and not arena.mp_skill_ready(0, spell_id))
	# meter B1
	arena._mp_st(0)["meter_ticks"] = 30
	arena._mp_st(1)["meter_ticks"] = RulesC.METER_FULL_TICKS
	var rows: Array = arena.coop_hud_rows()
	check("B1: HUD-rijen dragen de meter (stoel 0 = 0,5; stoel 1 = 1,0)", rows.size() >= 2 and rows[0].has("meter")
			and is_equal_approx(float(rows[0]["meter"]), 0.5) and is_equal_approx(float(rows[1]["meter"]), 1.0))
	var mr: Rect2 = hud.meter_rect(0)
	var fr: Rect2 = hud.frame_rect(0)
	check("B1: meterbalk 64 × 2, binnen het heldframe, onder de HP-balk (y+15)", mr.size == Vector2(64, 2)
			and fr.encloses(mr) and is_equal_approx(mr.position.y - fr.position.y, 15.0))
	var mover := false
	for i in rows.size():
		for r in rects:
			mover = mover or hud.meter_rect(i).intersects(r) or hud.frame_rect(i).intersects(r)
	check("B1: meter/heldframes overlappen de snelknoppen niet", not mover)
	var host_bytes := arena.coop_encode_snapshot(arena.sim_tick)
	var snap := Codec.unpack_snapshot(host_bytes)
	check("B1: host-snapshot draagt meter per stoel (stoel 0 = 30)", snap.has("mp_seats")
			and int((snap["mp_seats"] as Array)[0]["meter"]) == 30)
	# screenshots (normale maat, en safe-insets + groot)
	arena._mp_st(2)["meter_ticks"] = 12
	arena._mp_st(3)["meter_ticks"] = 48
	var dir := _shots_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		_hide_title()
		layer.layer = 12
		arena._mp_st(0)["spell_cd"] = 0      # shot 1: knoppen klaar
		await _shot(q, dir.path_join("mp_hud_a2_b1.png"))
		arena._mp_st(0)["spell_cd"] = 30     # shot 2: gedimd (gedeelde spreuk-CD)
		UiTouchC.insets_override = Vector4(24, 6, 32, 16)
		tc.button_radius = base_r * 1.15
		tc.refit()
		await _shot(q, dir.path_join("mp_hud_a2_b1_insets_groot.png"))
		UiTouchC.insets_override = null
		tc.button_radius = base_r
	_drop(pack)
	# guest: meter uit de snapshot, niet zelf gesimuleerd
	var gp := _boot(["mage", "warrior", "priest", "archer"], [20, 20, 20, 20], ["remote", "local", "ai", "remote"], false)
	var ga: SomArena = gp["arena"]
	ga._mp_st(0)["meter_ticks"] = 0
	ga.apply_coop_snapshot(snap)
	var grows: Array = ga.coop_hud_rows()
	check("B1: gast neemt de host-meter over uit de snapshot (stoel 0 -> 0,5, stoel 1 -> 1,0)", grows.size() >= 2
			and is_equal_approx(float(grows[0]["meter"]), 0.5) and is_equal_approx(float(grows[1]["meter"]), 1.0))
	_drop(gp)
	# solo
	if GameState.in_mp():
		GameState.exit_mp()
	var solo := SomArena.new()
	add_child(solo)
	solo.set_process(false)
	var shud: Node = SomHudC.new()
	shud.arena = solo
	solo.add_child(shud)
	solo.hud = shud
	await get_tree().process_frame
	check("solo: geen snelknoppen (mp_ensure_quick_skills = null, geen MpQuickSkills-node)",
			solo.mp_ensure_quick_skills() == null and shud.find_child("MpQuickSkills", true, false) == null)
	check("solo: coop_hud_rows leeg (solo-balken ongewijzigd, geen MP-meter)", solo.coop_hud_rows().is_empty())
	solo.free()
	TouchC.touch_mode = DisplayServer.is_touchscreen_available()


func _shot(q: Control, path: String) -> void:
	q.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	check("screenshot %s (%dx%d)" % [path.get_file(), img.get_width(), img.get_height()], err == OK)


## Screenshot: het titelscherm (huidige scène onder de test-runner) verbergen; alleen arena + HUD in beeld.
func _hide_title() -> void:
	var cs := get_tree().current_scene
	if cs == null or cs == self:
		return
	if cs is CanvasItem:
		(cs as CanvasItem).visible = false
	for n in cs.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false



## Review #617 (punten 1-3): refresh op signaal i.p.v. elke _process, FX-cache, CAST_IDX_MAX.
func _review_nits() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	check("HUD: mp_local_hero / mp_hero_for_seat zijn de publieke ingang",
			not arena.mp_local_hero().is_empty() and arena.mp_local_hero() == arena.mp_hero_for_seat(0)
			and arena.mp_hero_for_seat(99).is_empty())
	var list0 := MpClassDataC.skills(RulesC.class_of(arena.mp_hero_for_seat(0)))
	check("cast_idx: mp_skill_id_at begrenst op CAST_IDX_MAX (%d) én list.size() (%d)" % [RulesC.CAST_IDX_MAX, list0.size()],
			RulesC.CAST_IDX_MAX == 5 and arena.mp_skill_id_at(0, 1) != ""
			and arena.mp_skill_id_at(0, mini(list0.size(), RulesC.CAST_IDX_MAX)) != ""
			and arena.mp_skill_id_at(0, RulesC.CAST_IDX_MAX + 1) == ""
			and arena.mp_skill_id_at(0, 0) == "")
	check("FX-cache: na setup_coop zijn de skill-sheets voorgeladen (24 sheets; uitdaging heeft geen png)",
			arena._mp_fx_tex.size() == 25 and arena.mp_fx_cache_size() == 24
			and arena.mp_fx_tex("vuur") != null and arena.mp_fx_tex("uitdaging") == null)
	var sid := "vuur"
	var t1: Texture2D = arena.mp_fx_tex(sid)
	var t1_id := t1.get_instance_id() if t1 != null else 0
	arena._mp_fx_play(0, sid)
	var t2: Texture2D = arena.mp_fx_tex(sid)
	check("FX-cache: play hergebruikt dezelfde Texture2D-instantie (mp_fx_tex, geen load())",
			t1 != null and t2 != null and t2.get_instance_id() == t1_id
			and t1 == SomFx.tex(MpClassDataC.fx_path(sid)))
	# A2: refresh op signaal, niet elke _process
	var layer := CanvasLayer.new()
	layer.name = "TouchControls"
	(pack["room"] as Node).add_child(layer)
	var tc: Control = TouchC.new()
	tc.name = "Control"
	layer.add_child(tc)
	tc.analog_only = true
	TouchC.touch_mode = true
	arena.touch = tc
	var hud: Node = SomHudC.new()
	hud.arena = arena
	arena.add_child(hud)
	arena.hud = hud
	await get_tree().process_frame
	tc.refit()
	var q: Control = arena.mp_ensure_quick_skills()
	await get_tree().process_frame
	var c0 := int(q.refresh_count)
	for i in 12:
		await get_tree().process_frame
	check("A2: refresh() niet elke _process (blijft %d over 12 frames)" % c0, q.refresh_count == c0)
	# Host: spell_cd 30, één tick → 29, klaar-staat valt (signaal, dimmen)
	var spell_id := ""
	for b in q.buttons:
		if RulesC.is_spell(RulesC.skill("mage", str(b["id"]))):
			spell_id = str(b["id"])
			break
	arena._mp_st(0)["spell_cd"] = 30
	arena._tick_mp_skills()
	check("A2: tick die spell_cd 30→29 vuurt mp_quick_dirty (refresh +1) en dimt de spreuk",
			spell_id != "" and q.refresh_count == c0 + 1 and not arena.mp_skill_ready(0, spell_id))
	for i in 5:
		arena._tick_mp_skills()
	check("A2: verdere ticks terwijl CD loopt geven geen extra refresh (dim blijft)",
			q.refresh_count == c0 + 1 and not arena.mp_skill_ready(0, spell_id))
	while int(arena._mp_st(0)["spell_cd"]) > 0:
		arena._tick_mp_skills()
	check("A2: tick die spell_cd 1→0 vuurt opnieuw (refresh +1) en de spreuk is weer klaar",
			q.refresh_count == c0 + 2 and arena.mp_skill_ready(0, spell_id))
	_drop(pack)
	# Gast: snapshot met andere CD/meter vuurt hetzelfde signaal
	var gp := _boot(["mage", "warrior"], [20, 20], ["local", "remote"], false)
	var ga: SomArena = gp["arena"]
	var glayer := CanvasLayer.new()
	(gp["room"] as Node).add_child(glayer)
	var gtc: Control = TouchC.new()
	gtc.name = "Control"
	glayer.add_child(gtc)
	gtc.analog_only = true
	TouchC.touch_mode = true
	ga.touch = gtc
	var ghud: Node = SomHudC.new()
	ghud.arena = ga
	ga.add_child(ghud)
	ga.hud = ghud
	await get_tree().process_frame
	gtc.refit()
	var gq: Control = ga.mp_ensure_quick_skills()
	await get_tree().process_frame
	var gc0 := int(gq.refresh_count)
	var hp0 := int(ga._mp_hero(0).get("hp", 1))
	ga.apply_coop_snapshot({
		"players": [{"slot": 0, "x": 64, "y": 80, "face": 2, "hp": hp0, "flags": 0, "frame": 0}],
		"enemies": [],
		"mp_seats": [{"slot": 0, "meter": 0, "spell_cd": 40}, {"slot": 1, "meter": 60, "spell_cd": 0}],
	})
	check("A2: snapshot (spell_cd 40) vuurt refresh en dimt volgens de host-waarde",
			gq.refresh_count == gc0 + 1 and int(ga._mp_st(0)["spell_cd"]) == 40
			and not ga.mp_skill_ready(0, "vuur"))
	ga.apply_coop_snapshot({
		"players": [{"slot": 0, "x": 64, "y": 80, "face": 2, "hp": hp0, "flags": 0, "frame": 0}],
		"enemies": [],
		"mp_seats": [{"slot": 0, "meter": 0, "spell_cd": 40}, {"slot": 1, "meter": 60, "spell_cd": 0}],
	})
	check("A2: dezelfde snapshot nogmaals vuurt geen extra refresh", gq.refresh_count == gc0 + 1)
	_drop(gp)
	TouchC.touch_mode = DisplayServer.is_touchscreen_available()



func _idle_row(slot: int) -> Dictionary:
	return {"slot": slot, "stick": Vector2.ZERO, "buttons": 0, "lock_idx": -1}


func _cast_edge_tests() -> void:
	var pack := _boot(["mage", "warrior"], [20, 20], ["local", "remote"])
	var arena: SomArena = pack["arena"]
	var mon := _enemy(arena, Vector2(100, 96))
	var si := _idx_of_kind(arena, 0, true)
	var hero0: Dictionary = arena._mp_hero(0)
	hero0["mp"] = int(hero0.get("max_mp", 999)) if int(hero0.get("max_mp", 0)) > 0 else 999
	for i in 5:
		arena._apply_coop_input(_cast_row(0, si), DT)
	check("rising-edge: BTN_CAST 5 frames vast (gast-hold + 60 Hz-herhaal) = precies 1 mp_cast-poging",
			si > 0 and int(arena.mp_cast_attempts.get(0, 0)) == 1 and int(arena.mp_cast_count.get(0, 0)) == 1)
	# loslaten en opnieuw
	arena._apply_coop_input(_idle_row(0), DT)
	arena._apply_coop_input(_cast_row(0, si), DT)
	arena._apply_coop_input(_cast_row(0, si), DT)
	check("rising-edge: loslaten en opnieuw indrukken = 2e poging; vasthouden telt niet extra",
			int(arena.mp_cast_attempts.get(0, 0)) == 2 and int(arena.mp_cast_count.get(0, 0)) == 1)
	mon.free()
	_drop(pack)

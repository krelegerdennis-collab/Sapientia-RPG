extends Node
## MP-split fase 9b (P9_INTEGRATIE.md §3 stap 9b): paper-doll-avatar in de run. Runner-only:
##   godot --path . -- --mppaperdoll9btest
## Meet: per klasse mappen de staten van de avatar (walk, hit1/hit2/finisher, heavy, hurt/guard_hit, dodge, downed/ko,
## revive_getup, cast/skills) op de juiste sheet, frames en richting; remote stoel op de host én op de gast (afgeleid uit
## de bestaande snapshot, geen draad); lokale speler; AI-stoel (SomAlly, TEMPORARY tint); slag-FX aan de kant van de
## facing; terugval op de story-sheet zolang er gebakken wordt; geen allocaties per frame; solo ongewijzigd.
## Bestaande suites en tests.yml worden niet gewijzigd.

const SomArenaC := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const SomSignatureC := preload("res://scripts/som/som_signature.gd")
const CombatSimC := preload("res://scripts/som/combat_sim.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")
const Seat := preload("res://scripts/mp/mp_paperdoll_seat.gd")
const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const SeatCtrl := preload("res://scripts/coop/seat_controller.gd")
const SomAllyC := preload("res://scripts/som/som_ally.gd")

const DT := CombatSimC.TICK_DT
const DIRS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const DIR_NAMES: Array[String] = ["omlaag", "links", "rechts", "omhoog"]
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]

## Golden (e9198267): functies van het solo-/spelerpad die 9b NIET mag raken (sha256 van de functietekst).
const GOLDEN := {
	"res://scripts/som/som_arena.gd": {
		"pose_tex": "a9755d7e4f3029c20122cf511af7d0010edfa819feda34fdff3c1f91bb973646",
		"sheet_for": "1014bab7d2c9bc138e849a4e648f872a63f004d9cfd48df07c5d344031472e6c",
		"_laad_sheet": "52e80e73e26de53b1260fb502ca53624982d75cda05d17bd1b0d7ca2d3181cac",
		"_apply_player_sheet": "98ed2fbfc529b39dd75060388c9dca929393516672b43cd51357f93dd3c110ee",
		"attack_tex_for": "73ffc45b86ebe032aedc69eff6fb005152994516ada557715e0ac47bb41f91c7",
		"_attack_def": "000439efcff15d74bf6ce58ca2e1c53ca97ef68471060d69b2c20f4b3eebd2c3",
		"_ensure_attack_sheets": "30b932609bde509ef34a77e1a46dd8f64608f5df1899c1f0ad915e7a5dac6be3",
		"_apply_online_look_player": "35c842f4d0cd30bcefff6db303734f2fe173ff4f5e074181fde5045dbb25bd0a",
		"_anim_seconds_def": "50450cbd80a59f083465ca938236de3a89f2b2ace601df706f4d16e06fc0b8f4",
		"_land": "0ceb2307cc882dfbb9fd8def1df9a8f5e0e1bf8258c9d0f5a5d41bf268281e38",
		"_swing_facing": "ede48e9777a2342d768a0908a97bcad6e0b6bf11793c6ab0731f501a9d19f843",
		"_apply_coop_input": "b17eee657a771c3c1b588551f93ba4538b2348159b6ddb5f84c525768cae326b",
		"coop_encode_snapshot": "6f46f227ecccadd28612de8dd81642920f71783862aa9b83a059976d79fa532a",
	},
	"res://scripts/som/som_fx.gd": {
		"_hero_anim": "98d1f69df0a3c641c3fb88bc8596a50013f885e4ddab563a2e7edfc839810115",
		"attack_anim": "1fc0f3104b7f3bbb76beed3dbe2ed51f50c7dd667249c63df2304f0001d170ca",
		"hurt_pose": "88aa5447c4fbd078778ff01682c042a885b232200c8d55a155d65d946287bbed",
		"dodge_pose": "7f40f5c23e42b5de925d426539ef1d56579b4d97f08fe93e7b05a7a877e1e725",
		"set_ko": "a5e488ee29f1f3dcc6edda611ae8ec3566bd9b47d092ad6c448497dbfcbf4e3f",
		"cast6_anim": "5429eed61e95bc93573f21ddf8245e72be5b064b5189e969739d99dc07e504bf",
	},
	"res://scripts/player.gd": {
		"zet_sheet": "93f71e3105b6fce612bd9942821b731362ed62768b40c6a3c2092896610c7cb2",
		"_update_sprite": "06cd728dc99b16a74b5d1eecead37fb63379de391e537e603eaee9e6300bc321",
	},
}

var failures := 0
var passes := 0


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


## Speler-body met een echte loopsprite (zet_sheet zoals player.gd), zodat het lokale pad meetbaar is.
class _Body:
	extends CharacterBody2D
	var facing := Vector2i.DOWN
	var analog_speed := 0.0
	var sprite: Sprite2D
	var sheets_set := 0

	func _init() -> void:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)

	func set_analog(_fn: Callable, _speed: float) -> void:
		pass

	func zet_sheet(tex: Texture2D, _maat := Vector2i.ZERO) -> void:
		sprite.texture = tex
		sheets_set += 1
		MapSprite.pas_toe(sprite)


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
	print("=== mp_paperdoll_9b_tests ===")
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	Seat.hold_async = true
	_solo_unchanged_tests()
	for cls in CLASSES:
		_host_class_tests(cls)
	for cls in CLASSES:
		_guest_class_tests(cls)
	_local_and_ai_tests()
	_swing_fx_side_tests()
	_fallback_tests()
	await _async_tests()
	_alloc_tests()
	_skill_table_tests()
	await _depart_mid_fight_tests()
	_missing_avatar_body_tests()
	Seat.hold_async = false
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("MPPAPERDOLL9B %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


# ------------------------------------------------------------------------------------------------- opbouw


func _blob(cls: String, variant := 0) -> PackedByteArray:
	var look: Dictionary = Look.default_look(cls).duplicate()
	look["class"] = cls
	look["hair_color"] = (int(look["hair_color"]) + variant) % 6
	return AvatarBlob.encode(look)


## Arena: stoel 0 lokaal (local_cls), stoel 1 remote (remote_cls, met look-blob), stoel 2 AI (priest, geen blob).
func _boot(host: bool, local_cls: String, remote_cls: String, variant := 0, mp := true) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var classes := [local_cls, remote_cls, "priest"]
	if mp:
		var s: MpSession = MpSessionC.new()
		for i in 3:
			var h := BuilderC.build_hero(i, classes[i], "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear(classes[i])})
			s.set_seat_hero(i, h, i == 0)
		GameState.enter_mp(s, true)
	var room := _Room.new()
	room.name = "PdRoom"
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena: SomArena = SomArenaC.new()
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
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": AvatarBlob.base_hero(classes[i]),
				"character_id": AvatarBlob.base_hero(classes[i]), "class": classes[i],
				"look": _blob(classes[i], variant), "controller": "local" if i == 0 else "remote",
				"room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	roster.append({"slot": 2, "hero_id": AvatarBlob.base_hero("priest"), "controller": "ai", "room_code": "KAMER", "x": 40, "y": 80})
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


func _bake_all(arena: SomArena) -> void:
	for slot in arena._pd_seats:
		(arena._pd_seats[slot] as Seat).force_bake()
	arena._pd_tick()


func _clear_poses(n: Node) -> void:
	for c in n.get_children():
		if c is SomFx.Anim or c.name == "SomKO":
			if c is SomFx.Anim:
				(c as SomFx.Anim).finish_now()
			n.remove_child(c)
			c.free()


func _anim(n: Node, nm: String) -> Sprite2D:
	return n.get_node_or_null(nm) as Sprite2D


## Verwachte seq voor (anim, richting): zelfde regels als HANDOFF_P7 (rows = rij per richting, cols = cel per richting).
func _want_seq(anim: String, dir: int) -> Array:
	return Seat.frames_for(anim, dir)["seq"]


# ------------------------------------------------------------------------------------------------- host per klasse


func _host_class_tests(cls: String) -> void:
	# Eigen stoel een andere klasse: twee stoelen met dezelfde klasse delen de story-held-id (bestaande beperking, niet 9b).
	var pack := _boot(true, "mage" if cls == "warrior" else "warrior", cls)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	var tag := "host/%s" % cls
	check("%s: stoel 1 is een remote CoopAvatar met een set" % tag, av != null and av.pd != null and arena._pd_seats.has(1))
	if av == null or av.pd == null:
		_drop(pack)
		return
	var seat: Seat = av.pd
	check("%s: set heeft de stoelklasse uit GameState.mp.seat_hero (%s)" % [tag, seat.class_id], seat.class_id == cls)
	check("%s: look komt uit de roster-blob (huid/haar gelijk)" % tag, int(seat.look.get("hair_color", -1)) == int(AvatarBlob.decode(_blob(cls))["hair_color"]))
	_bake_all(arena)
	var hid := str(arena._coop_slots[1])
	check("%s: na bake: loopsprite = gebakken walk (120x128, 5x4)" % tag, av.sprite.texture == seat.walk and seat.walk != null
			and av.sprite.hframes == 5 and av.sprite.vframes == 4)
	check("%s: walk == Baker.peek_key(look, walk)" % tag, seat.walk == Baker.peek_key(seat.key, "walk"))
	check("%s: geen placeholder-tint meer op de paper-doll" % tag, av.sprite.modulate == Color.WHITE)
	check("%s: node_of(hid) is de CoopAvatar (MP)" % tag, arena.node_of(hid) == av)
	# lopen: rij = richting, kolom loopt door 1..4, stil = 0
	for i in 4:
		av.place(av.position, DIRS[i])
		var cols := {}
		for _f in 16:
			av.position += Vector2(DIRS[i]) * 2.0
			arena._pd_tick()
			cols[av.sprite.frame % 5] = true
		var row := av.sprite.frame / 5
		check("%s walk %s: rij %d, kolommen %s" % [tag, DIR_NAMES[i], row, str(cols.keys())], row == i and not cols.has(0) and cols.size() >= 3)
	for _f in Seat.IDLE_GRACE_FRAMES + 2:
		arena._pd_tick()
	check("%s walk: stilstaan = kolom 0" % tag, av.sprite.frame % 5 == 0)
	# aanvalsketen + zware slag, per richting
	var chain := {SomChainData.STEP_HIT1: "hit1", SomChainData.STEP_HIT2: "hit2", SomChainData.STEP_FINISHER: "finisher"}
	for i in 4:
		for step in chain.keys():
			_clear_poses(av)      # eerst opruimen: de treffer van de vorige slag zet facing terug (face0)
			av.place(av.position, DIRS[i])
			arena._swing(hid, av, 1.0, int(step))
			var a := _anim(av, "SomAttackAnim") as SomFx.Anim
			var want := seat.tex(chain[step])
			check("%s %s %s: sheet %s, rij %d" % [tag, chain[step], DIR_NAMES[i], Look.sheet_for(chain[step], cls), i],
					a != null and a.texture == want and want != null and a.vframes == 4 and a.hframes == 6 and int(a.seq[0]) == i * 6)
			if a != null:
				check("%s %s %s: treffer op idx 3 (timing = bestaande def)" % [tag, chain[step], DIR_NAMES[i]], a.hit_index == 3)
		_clear_poses(av)
		av.place(av.position, DIRS[i])
		arena._swing(hid, av, 1.0, -1, 1)
		var hv := _anim(av, "SomAttackAnim")
		check("%s heavy_release %s" % [tag, DIR_NAMES[i]], hv != null and hv.texture == seat.tex("heavy_release") and int((hv as SomFx.Anim).seq[0]) == i * 6)
	_clear_poses(av)
	# heavy charge (lus) + niveau-tint + stop
	av.place(av.position, Vector2i.LEFT)
	arena.heavy_hold[hid] = 50
	arena.heavy_tick(hid, true, av, 1.0)
	var ch := _anim(av, "SomHeavyCharge") as SomFx.Anim
	check("%s heavy_charge: lus op %s, rij links" % [tag, Look.sheet_for("heavy_charge", cls)], ch != null and ch.loop and ch.texture == seat.tex("heavy_charge")
			and int(ch.seq[0]) == 1 * 4 and ch.modulate != Color.WHITE)
	arena.heavy_cancel(hid)
	check("%s heavy_charge: weg na heavy_cancel, lichaam weer zichtbaar" % tag, _anim(av, "SomHeavyCharge") == null and av.sprite.visible)
	# hurt / guard_hit / dodge per richting
	var h := arena.member(hid)
	for i in 4:
		av.place(av.position, DIRS[i])
		_clear_poses(av)
		h["hp"] = 9999
		h["max_hp"] = 9999
		arena.iframes.erase(hid)
		arena.hit_member(hid, 5)
		var hu := _anim(av, "SomHurtAnim") as SomFx.Anim
		check("%s hurt %s: gebakken hurt, cel = richting" % [tag, DIR_NAMES[i]], hu != null and hu.texture == seat.tex("hurt") and hu.hframes == 4
				and hu.seq == _want_seq("hurt", i))
		_clear_poses(av)
		arena._dodge(hid)
		var dg := _anim(av, "SomDodgeAnim") as SomFx.Anim
		check("%s dodge %s" % [tag, DIR_NAMES[i]], dg != null and dg.texture == seat.tex("dodge") and dg.seq == _want_seq("dodge", i))
	_clear_poses(av)
	arena._mp_st(1)["bulwark"] = 100
	arena.iframes.erase(hid)
	av.place(av.position, Vector2i.RIGHT)
	arena.hit_member(hid, 5)
	var gh := _anim(av, "SomHurtAnim") as SomFx.Anim
	check("%s Bulwark: guard_hit i.p.v. hurt (rij rechts)" % tag, gh != null and gh.texture == seat.tex("guard_hit") and gh.vframes == 4 and int(gh.seq[0]) == 2)
	arena._mp_st(1)["bulwark"] = 0
	_clear_poses(av)
	# downed (lus) / ko (BLEED_DONE) / opstaan
	arena._coop_show_ko(1, hid, true)
	var ko := _anim(av, "SomKO")
	check("%s downed: lus van 4 frames, lichaam verborgen" % tag, ko is SomFx.Anim and ko.texture == seat.tex("downed") and (ko as SomFx.Anim).loop
			and ko.hframes == 4 and not av.sprite.visible)
	arena._pd_set_down(av, 1, true, Protocol.FLAG_DOWN | Protocol.FLAG_BLEED_DONE)
	ko = _anim(av, "SomKO")
	check("%s ko (uitgebloed): statisch ko-frame" % tag, ko != null and not (ko is SomFx.Anim) and ko.texture == seat.tex("ko"))
	arena._coop_show_ko(1, hid, false)
	var gu := _anim(av, "SomHurtAnim") as SomFx.Anim
	check("%s opstaan: revive_getup (5 frames, geen richting)" % tag, _anim(av, "SomKO") == null and gu != null and gu.texture == seat.tex("revive_getup")
			and gu.seq == [0, 1, 2, 3, 4])
	_clear_poses(av)
	# skills: lichaamsanimatie uit skill_anims.json (Warrior cast_swing, Archer cast_bow)
	var skills := MpClassDataC.skills(cls)
	for sk in skills:
		var sid := str(sk.get("id", ""))
		_clear_poses(av)
		av.place(av.position, Vector2i.UP)
		arena._mp_fx_play(1, sid)
		var want_anim := Seat.skill_anim(sid)
		var sa := _anim(av, "SomSkillAnim") as SomFx.Anim
		var eff := str(Look.resolve(want_anim, cls)["sheet"])
		check("%s skill %s -> %s (%s), rij omhoog" % [tag, sid, want_anim, eff], sa != null and sa.texture == seat.tex(want_anim)
				and sa.texture == Baker.peek_key(seat.key, eff) and int(sa.seq[0]) == int(_want_seq(Look.resolve(want_anim, cls)["anim"], 3)[0]))
	if cls == "warrior":
		check("%s: cast = cast_swing (geen hit2-terugval)" % tag, seat.tex("cast") == Baker.peek_key(seat.key, "cast_swing") and seat.tex("cast") != seat.tex("hit2"))
	elif cls == "archer":
		check("%s: cast = cast_bow (geen hit2-terugval)" % tag, seat.tex("cast") == Baker.peek_key(seat.key, "cast_bow") and seat.tex("cast") != seat.tex("hit2"))
	else:
		check("%s: cast = cast_caster" % tag, seat.tex("cast") == Baker.peek_key(seat.key, "cast_caster"))
	# skill breekt een lopende slag niet af (treffer-timing)
	_clear_poses(av)
	arena._swing(hid, av, 1.0, 0)
	var plays := arena.pd_skill_plays
	arena._mp_fx_play(1, str(skills[0].get("id", "")))
	check("%s: skill tijdens een slag start geen lichaamsanimatie" % tag, arena.pd_skill_plays == plays and _anim(av, "SomSkillAnim") == null)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- gast per klasse


func _row(slot: int, pos: Vector2, face: Vector2i, hp: int, flags := 0, frame := 0) -> Dictionary:
	return {"slot": slot, "x": int(pos.x), "y": int(pos.y), "face": SomArenaC._coop_face_bits(face), "frame": frame,
			"hp": hp, "mp": 10, "flags": flags | (200 << 8)}


func _guest_class_tests(cls: String) -> void:
	var pack := _boot(false, "mage" if cls == "warrior" else "warrior", cls)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	var tag := "gast/%s" % cls
	check("%s: gast-arena, stoel 1 is CoopAvatar met set" % tag, not arena.coop_sim_host and av != null and av.pd != null)
	if av == null or av.pd == null:
		_drop(pack)
		return
	var seat: Seat = av.pd
	check("%s: zelfde look als op de host (stoelklasse + blob)" % tag, seat.class_id == cls)
	_bake_all(arena)
	check("%s: loopsprite = gebakken walk" % tag, av.sprite.texture == seat.walk)
	var pos := Vector2(200, 200)
	for i in 4:
		var cols := {}
		for _s in 8:
			pos += Vector2(DIRS[i]) * 6.0
			arena.apply_coop_snapshot({"players": [_row(1, pos, DIRS[i], 150)]})
			for _f in 3:      # 20 Hz snapshot, 60 fps
				arena._pd_tick()
				cols[av.sprite.frame % 5] = true
		check("%s walk %s uit de snapshot: rij %d, kolommen %s" % [tag, DIR_NAMES[i], av.sprite.frame / 5, str(cols.keys())],
				av.sprite.frame / 5 == i and not cols.has(0) and cols.size() >= 3)
	for _f in Seat.IDLE_GRACE_FRAMES + 2:
		arena._pd_tick()
	check("%s walk: geen nieuwe positie = stil (kolom 0)" % tag, av.sprite.frame % 5 == 0)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 150)]})
	_clear_poses(av)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 120)]})
	var hu := _anim(av, "SomHurtAnim") as SomFx.Anim
	check("%s hurt uit HP-daling (links)" % tag, hu != null and hu.texture == seat.tex("hurt") and hu.seq == _want_seq("hurt", 1))
	_clear_poses(av)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 130)]})
	check("%s geen hurt bij HP-stijging" % tag, _anim(av, "SomHurtAnim") == null)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 0, Protocol.FLAG_DOWN)]})
	var ko := _anim(av, "SomKO")
	check("%s downed uit FLAG_DOWN (lus)" % tag, ko is SomFx.Anim and ko.texture == seat.tex("downed") and not av.sprite.visible)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 0, Protocol.FLAG_DOWN)]})
	check("%s downed: volgende snapshot laat de lus staan" % tag, _anim(av, "SomKO") == ko)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 0, Protocol.FLAG_DOWN | Protocol.FLAG_BLEED_DONE)]})
	check("%s ko uit FLAG_BLEED_DONE" % tag, _anim(av, "SomKO") != null and _anim(av, "SomKO").texture == seat.tex("ko"))
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 60)]})
	var gu := _anim(av, "SomHurtAnim")
	check("%s opstaan (down -> op): revive_getup" % tag, _anim(av, "SomKO") == null and gu != null and gu.texture == seat.tex("revive_getup"))
	_clear_poses(av)
	# skill via de bestaande FX-nibble (frame = positie in de klasse-lijst)
	var sid := arena.mp_skill_id_at(1, 1)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.RIGHT, 60, 0, 1)]})
	var sa := _anim(av, "SomSkillAnim") as SomFx.Anim
	check("%s skill %s uit de FX-nibble -> %s (rij rechts)" % [tag, sid, Seat.skill_anim(sid)], sid != "" and sa != null
			and sa.texture == seat.tex(Seat.skill_anim(sid)) and int(sa.seq[0]) == int(_want_seq(seat.effective_anim(Seat.skill_anim(sid)), 2)[0]))
	_drop(pack)


# ------------------------------------------------------------------------------------------------- lokaal + AI


func _local_and_ai_tests() -> void:
	var pack := _boot(true, "archer", "mage")
	var arena: SomArena = pack["arena"]
	var player: _Body = pack["player"]
	var seat0: Seat = arena._pd_seats.get(0)
	check("lokaal: stoel 0 heeft een set (archer)", seat0 != null and seat0.class_id == "archer")
	_bake_all(arena)
	check("lokaal: player.zet_sheet(gebakken walk)", seat0 != null and player.sprite.texture == seat0.walk and player.sprite.modulate == Color.WHITE)
	var n0 := player.sheets_set
	for _f in 30:
		arena._pd_tick()
	check("lokaal: geen herhaalde zet_sheet per frame", player.sheets_set == n0)
	player.sprite.texture = arena.sheet_for("orion")   # bv. _apply_player_sheet bij een roster-sync
	arena._pd_tick()
	check("lokaal: na een story-reset zet _pd_tick de paper-doll terug", seat0 != null and player.sprite.texture == seat0.walk)
	player.facing = Vector2i.LEFT
	arena._swing(arena.active_id, player, 1.0, 1)
	var a := _anim(player, "SomAttackAnim") as SomFx.Anim
	check("lokaal: slag van de eigen stoel = hit2_bow, rij links", a != null and seat0 != null and a.texture == seat0.tex("hit2") and int(a.seq[0]) == 6)
	_clear_poses(player)
	# AI-stoel 2: SomAlly op de host, standaardlook per klasse, TEMPORARY tint
	var ai: Node2D = arena._coop_body(2)
	check("AI: stoel 2 is een SomAlly met set", ai != null and ai.get_script() == SomAllyC and ai.pd != null)
	if ai != null and ai.get_script() == SomAllyC and ai.pd != null:
		var s2: Seat = ai.pd
		check("AI: standaardlook (geen blob) voor priest", s2.class_id == "priest" and int(s2.look.get("skin", -1)) == int(Look.DEFAULT_LOOKS["priest"]["skin"]))
		check("AI: loopsprite = gebakken walk", ai.sprite.texture == s2.walk)
		check("AI: TEMPORARY tint blijft (AI_KEEP_TINT=%s)" % str(Seat.AI_KEEP_TINT), (ai.sprite.modulate == SeatCtrl.AI_TINT) == Seat.AI_KEEP_TINT)
		ai.facing = Vector2i.RIGHT
		var cols := {}
		for _f in 16:
			ai.position += Vector2(2, 0)
			arena._pd_tick()
			cols[ai.sprite.frame % 5] = true
		check("AI: loopt via positieverschil (rij rechts, kolommen %s)" % str(cols.keys()), ai.sprite.frame / 5 == 2 and not cols.has(0))
		var hid2 := str(arena._coop_slots[2])
		arena.member(hid2)["hp"] = 9999
		arena.iframes.erase(hid2)
		arena.hit_member(hid2, 5)
		check("AI: hurt op de paper-doll", _anim(ai, "SomHurtAnim") != null and _anim(ai, "SomHurtAnim").texture == s2.tex("hurt"))
		_clear_poses(ai)
		# wissel AI -> CoopAvatar-lichaam: zelfde set (geen nieuwe bake)
		var bakes0 := Baker.bakes
		arena._free_ai_body(2)
		arena._ensure_coop_avatar(2, hid2)
		arena._pd_tick()
		var av2 := arena._coop_body(2) as CoopAvatar
		check("wissel: nieuw lichaam krijgt dezelfde set (cache, geen bake)", av2 != null and av2.pd == s2 and av2.sprite.texture == s2.walk and Baker.bakes == bakes0)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- slag-FX-kant


func _slash_nodes(objs: Node) -> Array:
	var out: Array = []
	for c in objs.get_children():
		if c is Node2D and (c as Node2D).z_index == 20:
			out.append(c)
	return out


func _swing_fx_side_tests() -> void:
	var pack := _boot(true, "warrior", "warrior")
	var arena: SomArena = pack["arena"]
	_bake_all(arena)
	var objs: Node = arena.room.get_node("Objects")
	var av := arena._coop_body(1) as CoopAvatar
	if av == null:
		check("fx: opbouw", false)
		_drop(pack)
		return
	var hid := str(arena._coop_slots[1])
	for i in 4:
		_clear_poses(av)
		av.place(av.position, DIRS[i])
		var before := _slash_nodes(objs).size()
		arena._swing(hid, av, 1.0, 0)
		var a := _anim(av, "SomAttackAnim") as SomFx.Anim
		check("fx %s: paper-doll-slag in rij %d" % [DIR_NAMES[i], i], a != null and a.texture == av.pd.tex("hit1") and int(a.seq[0]) == i * 6)
		if a != null:
			a.finish_now()      # treffer valt (zoals op het hit-frame)
		var nodes := _slash_nodes(objs)
		check("fx %s: slag-FX aangemaakt" % DIR_NAMES[i], nodes.size() > before)
		if nodes.size() > before:
			var fx: Node2D = nodes[nodes.size() - 1]
			var rel: Vector2 = fx.position - (av.position + Vector2(0, SomData.BODY_Y))
			var got := Vector2i(roundi(rel.normalized().x), roundi(rel.normalized().y))
			check("fx %s: FX ligt aan de facing-kant (rel %s)" % [DIR_NAMES[i], str(rel)], got == DIRS[i])
	_drop(pack)


# ------------------------------------------------------------------------------------------------- terugval + async


func _fallback_tests() -> void:
	var pack := _boot(true, "warrior", "psytech", 3)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	if av == null or av.pd == null:
		check("terugval: opbouw", false)
		_drop(pack)
		return
	var hid := str(arena._coop_slots[1])
	var seat: Seat = av.pd
	check("terugval: nieuwe look is nog niet gebakken (hold_async)", not seat.ready)
	for _f in 10:
		arena._pd_tick()
	check("terugval: avatar houdt de story-sheet (%s)" % hid, av.sprite.texture == arena.sheet_for(hid) and av.sprite.texture != null)
	arena._swing(hid, av, 1.0, 0)
	var a := _anim(av, "SomAttackAnim")
	check("terugval: slag met de bestaande attack-sheet (nooit null naar SomFx)", a != null and a.texture == arena.attack_tex_for(hid, arena._attack_def(hid, 0)))
	_clear_poses(av)
	arena.member(hid)["hp"] = 9999
	arena.iframes.erase(hid)
	arena.hit_member(hid, 5)
	check("terugval: hurt met de story-hurt", _anim(av, "SomHurtAnim") != null and _anim(av, "SomHurtAnim").texture == arena.pose_tex(hid, "hurt"))
	_clear_poses(av)
	arena._coop_show_ko(1, hid, true)
	check("terugval: KO met het story-ko-frame", _anim(av, "SomKO") != null and _anim(av, "SomKO").texture == arena.pose_tex(hid, "ko"))
	seat.force_bake()
	arena._pd_tick()
	check("terugval: na de bake is de loopsprite de paper-doll", av.sprite.texture == seat.walk)
	arena._coop_show_ko(1, hid, true)
	check("terugval: down-staat opnieuw -> downed-lus vervangt het story-frame", _anim(av, "SomKO") is SomFx.Anim and _anim(av, "SomKO").texture == seat.tex("downed"))
	_drop(pack)


func _async_tests() -> void:
	Seat.hold_async = false
	var t0 := Time.get_ticks_usec()
	var pack := _boot(true, "warrior", "mage", 5)
	var boot_us := Time.get_ticks_usec() - t0
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	if av == null or av.pd == null:
		check("async: opbouw", false)
		_drop(pack)
		Seat.hold_async = true
		return
	var seat: Seat = av.pd
	check("async: bake loopt op een WorkerThreadPool-taak (taak %d)" % seat.task, seat.task >= 0 or seat.ready)
	var t1 := Time.get_ticks_usec()
	arena._pd_tick()
	var tick_us := Time.get_ticks_usec() - t1
	check("async: _pd_tick tijdens het bakken blokkeert niet (%d us)" % tick_us, tick_us < 4000)
	var frames := 0
	var story := arena.sheet_for(str(arena._coop_slots[1]))
	var only_fallback := true
	while not seat.ready and frames < 1200:
		if av.sprite.texture != story:
			only_fallback = false
		await get_tree().process_frame
		arena._pd_tick()
		frames += 1
	check("async: tot klaar alleen de terugval-sheet zichtbaar", only_fallback)
	check("async: set klaar na %d frames (boot %d ms)" % [frames, boot_us / 1000], seat.ready)
	check("async: daarna de paper-doll", av.sprite.texture == seat.walk)
	_drop(pack)
	Seat.hold_async = true


# ------------------------------------------------------------------------------------------------- allocaties


func _alloc_tests() -> void:
	var pack := _boot(true, "priest", "archer")
	var arena: SomArena = pack["arena"]
	_bake_all(arena)
	var av := arena._coop_body(1) as CoopAvatar
	var ai: Node2D = arena._coop_body(2)
	for _f in 60:
		av.position += Vector2(1, 0)
		if ai != null:
			ai.position += Vector2(0, 1)
		arena._pd_tick()
	var obj0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem0 := OS.get_static_memory_usage()
	for f in 600:
		av.position += Vector2(1 if (f / 50) % 2 == 0 else -1, 0)
		if ai != null:
			ai.position += Vector2(0, 1 if (f / 40) % 2 == 0 else 0)
		arena._pd_tick()
	var obj1 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem1 := OS.get_static_memory_usage()
	check("alloc: 600 frames _pd_tick (lopen + stil): geen nieuwe objecten (%d -> %d)" % [obj0, obj1], obj1 == obj0)
	check("alloc: statisch geheugen stabiel (delta %d bytes)" % (mem1 - mem0), mem1 - mem0 <= 1024)
	var pack2 := _boot(true, "warrior", "psytech", 4)
	var arena2: SomArena = pack2["arena"]
	for _f in 30:
		arena2._pd_tick()
	var o2 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var m2 := OS.get_static_memory_usage()
	for _f in 600:
		arena2._pd_tick()
	check("alloc: terugval-pad (hold_async) 600 frames zonder objecten/geheugengroei (delta %d B)" % (OS.get_static_memory_usage() - m2),
			Performance.get_monitor(Performance.OBJECT_COUNT) == o2 and OS.get_static_memory_usage() - m2 <= 1024)
	_drop(pack2)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- solo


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


func _solo_unchanged_tests() -> void:
	for path in GOLDEN.keys():
		var src := FileAccess.get_file_as_string(path)
		var want: Dictionary = GOLDEN[path]
		for fname in want.keys():
			var got := _func_text(src, fname).sha256_text()
			check("solo: %s %s byte-identiek aan e9198267" % [path.get_file(), fname], got == str(want[fname]))
	if GameState.in_mp():
		GameState.exit_mp()
	var arena: SomArena = SomArenaC.new()
	var room := _Room.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	room.add_child(player)
	arena.room = room
	arena.player = player
	arena.active_id = "dennis"
	add_child(arena)
	arena.set_process(false)
	arena._pd_register(0, "dennis", _blob("warrior"))
	check("solo: _pd_register doet niets buiten MP", arena._pd_seats.is_empty())
	check("solo: node_of(active) = speler, node_of(ander) = ally_of", arena.node_of("dennis") == player and arena.node_of("noor") == arena.ally_of("noor"))
	check("solo: _pd_of/_pd_attack_tex/_pd_hurt/_pd_set_down/_pd_pose leeg", arena._pd_of(player) == null and arena._pd_attack_tex(player, 0, 0) == null
			and not arena._pd_hurt("dennis") and not arena._pd_set_down(player, 0, true) and arena._pd_pose(player, "hurt", "SomHurtAnim") == null)
	remove_child(arena)
	arena.free()
	remove_child(room)
	room.free()
	var pack := _boot(true, "warrior", "mage", 0, false)
	var lan: SomArena = pack["arena"]
	var av := lan._coop_body(1) as CoopAvatar
	check("LAN-co-op (geen MP): geen sets, avatar zonder pd, story-sheet", lan._pd_seats.is_empty() and av != null and av.pd == null
			and av.sprite.texture == lan.sheet_for(av.hero_id))
	_drop(pack)


# ------------------------------------------------------------------------------------------------- data


func _skill_table_tests() -> void:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(Seat.SKILL_ANIMS_PATH))
	check("skill_anims.json: geldig", doc is Dictionary and (doc as Dictionary).has("skills"))
	if not (doc is Dictionary):
		return
	check("skill_anims.json: TEMPORARY ASSUMPTION (tech-lead-besluit, v1)",
			str((doc as Dictionary).get("_status", "")).begins_with("TEMPORARY ASSUMPTION (tech-lead-besluit, v1)"))
	var skills: Dictionary = doc["skills"]
	var n := 0
	for cls in CLASSES:
		for sk in MpClassDataC.skills(cls):
			var sid := str(sk.get("id", ""))
			n += 1
			var anim := str(skills.get(sid, ""))
			check("skill_anims: %s/%s heeft een anim (%s) die de klasse kan tonen" % [cls, sid, anim], anim != ""
					and Look.REQUIRED_ANIMS.has(anim) and str(Look.resolve(anim, cls)["sheet"]) != "")
	check("skill_anims: alle %d MP-skills staan erin, niets extra (%d)" % [n, skills.size()], skills.size() == n)


# ------------------------------------------------------------------------------------------------- review nits (#664)


func _dummy_enemy(arena: SomArenaC, at: Vector2) -> MapMonster:
	var m := MapMonster.new()
	m.size = Vector2i.ONE
	m.facing = Vector2i.LEFT
	m.position = at
	m.tile = Vector2i(int(at.x / 16), int(at.y / 16))
	m.monster_id = "t1mon"
	m.enemy_id = "dummy"
	m.moves = false
	m.room = arena.room
	m.set_process(false)
	var e := {"hp": 99999, "max_hp": 99999, "atk": 5, "def": 2, "flash": 0.0, "tele": 0.0, "cd": 100.0,
			"chase": 999.0, "hitstop": 0, "target": "", "exp": 0, "gold": 0, "drops": [], "pose": "idle",
			"pose_col": 0, "data": {"max_hp": 99999, "def": 2, "unique": false, "name": "Dummy"}}
	SomStagger.init_entry(e)
	arena.room.get_node("Objects").add_child(m)
	arena.enemies[m] = e
	return m


## Remote stoel vertrekt midden in het gevecht (coop_deactivate_slot): geen vrijgegeven lichaam via
## node_of/body_of, vijanden laten het oude doel los, de paper-doll-set is vrijgegeven, geen SCRIPT ERROR.
func _depart_mid_fight_tests() -> void:
	var pack := _boot(true, "warrior", "mage")
	var arena: SomArenaC = pack["arena"]
	_bake_all(arena)
	var av: Node2D = arena._coop_body(1)
	var hid := str(arena._coop_slots.get(1, ""))
	check("vertrek: stoel 1 is remote, niet vastgehouden, met set", av != null and hid != "" and not arena._seat_hold(1)
			and arena._pd_seats.has(1) and arena.node_of(hid) == av)
	var m := _dummy_enemy(arena, av.position + Vector2(24, 0))
	arena.enemies[m]["target"] = hid
	arena.enemies[m]["sig_aggro"] = {"hero": hid, "until": arena.sim_tick + 9999}
	arena.enemies[m]["mp_taunt"] = {"slot": 1, "until": arena._mp_tick + 9999}
	arena.enemies[m]["tele"] = 0.2
	var old: Node = av
	arena.coop_deactivate_slot(1)
	arena._pd_tick()
	var n := arena.node_of(hid)
	check("vertrek: node_of geeft het oude lichaam niet terug", n != old)
	check("vertrek: node_of is null of een geldig ander lichaam", n == null or is_instance_valid(n))
	check("vertrek: body_of is INF (geen terugval op de speler)", arena.body_of(hid) == Vector2.INF)
	check("vertrek: vijand-target gewist", str(arena.enemies[m].get("target", "")) == "")
	check("vertrek: sig_aggro gewist", not arena.enemies[m].has("sig_aggro"))
	check("vertrek: mp_taunt gewist", not arena.enemies[m].has("mp_taunt"))
	check("vertrek: paper-doll-set van stoel 1 is los", not arena._pd_seats.has(1))
	check("vertrek: stoel 1 zit niet meer in _coop_slots/_coop_avatars", not arena._coop_slots.has(1)
			and not arena._coop_avatars.has(1))
	# Mid-telegraph AI-tick mag het oude id niet terugzetten en niet naar de speler toelopen.
	var ex0: float = m.position.x
	arena.enemies[m]["tele"] = 0.2
	arena.enemies[m]["target"] = hid      # also covers the AI-guard if a stale id sneaks back
	arena._enemy_ai(m, DT)
	check("vertrek: AI-tick houdt de vertrokken stoel niet als doel", str(arena.enemies[m].get("target", "")) != hid)
	check("vertrek: vijand loopt niet naar de lokale speler-positie", is_equal_approx(m.position.x, ex0))
	await get_tree().process_frame
	await get_tree().process_frame
	check("vertrek: oude CoopAvatar is vrijgegeven", not is_instance_valid(old))
	var n2 := arena.node_of(hid)
	check("vertrek: na free geeft node_of geen vrijgegeven body", n2 == null or is_instance_valid(n2))
	check("vertrek: node_of(mage) is null (unieke klasse)", n2 == null)
	check("vertrek: body_of blijft INF", arena.body_of(hid) == Vector2.INF)
	# Bake-taak netjes los (release -> orphan); wait_orphans mag geen SCRIPT ERROR geven.
	Seat.wait_orphans()
	_drop(pack)


## Stoel is gemapt maar de avatar is nog niet gespawnd: body_of mag niet stiekem player.position gebruiken.
func _missing_avatar_body_tests() -> void:
	var pack := _boot(true, "warrior", "mage")
	var arena: SomArenaC = pack["arena"]
	_bake_all(arena)
	var hid := str(arena._coop_slots.get(1, ""))
	var av: Node2D = arena._coop_body(1)
	check("ontbrekend lichaam: stoel 1 was gemapt met lichaam", hid != "" and av != null and arena._coop_slots.has(1))
	# Ontkoppel alleen het lichaam; de stoel blijft in _coop_slots en in GameState.mp.
	arena._coop_avatars.erase(1)
	if av.get_parent() != null:
		av.get_parent().remove_child(av)
	av.free()
	check("ontbrekend lichaam: stoel blijft gemapt, node_of is null", arena._coop_slots.has(1)
			and arena.node_of(hid) == null)
	var fallback := (pack["player"] as Node2D).position + Vector2(0, SomData.BODY_Y)
	check("ontbrekend lichaam: body_of is INF, niet de speler-positie", arena.body_of(hid) == Vector2.INF
			and arena.body_of(hid) != fallback)
	check("ontbrekend lichaam: _mp_body_pos is INF", arena._mp_body_pos(1) == Vector2.INF)
	var m := _dummy_enemy(arena, Vector2(200, 200))
	arena.enemies[m]["target"] = hid
	arena.enemies[m]["sig_aggro"] = {"hero": hid, "until": arena.sim_tick + 9999}
	# is_alive blijft true (stoel zit nog in de sessie) — aggro mag dit lichaam-loze doel niet houden.
	check("ontbrekend lichaam: _target_for kiest de stoel zonder lichaam niet", arena._target_for(m) != hid)
	arena._enemy_ai(m, DT)
	var tid := str(arena.enemies[m].get("target", ""))
	check("ontbrekend lichaam: vijand slaat het lichaam-loze doel over", tid != hid)
	if tid != "":
		check("ontbrekend lichaam: nieuw doel heeft een geldig lichaam", arena.node_of(tid) != null
				and is_instance_valid(arena.node_of(tid)))
	# spell_targets: zelfde INF-poort als cast_spell — geen vijand-doelen vanaf player.position.
	check("ontbrekend lichaam: spell_targets(vuur, stoel zonder lichaam) is leeg",
			arena.spell_targets("vuur", hid).is_empty())
	# Ally-tak van spell_targets: dezelfde caster-INF-poort (niet de levende party als doelen).
	check("ontbrekend lichaam: spell_targets(genees, stoel zonder lichaam) is leeg (ally-tak)",
			arena.spell_targets("genees", hid).is_empty())
	# Seren: _lowest_ally_within slaat stoelen zonder lichaam over, zodat heal-FX nooit op INF landt.
	# body() is het lokale actieve lichaam (hero-id is base_hero, niet de klasse-naam).
	var seren_from: Vector2 = arena.body()
	check("ontbrekend lichaam: lokale caster heeft een lichaam voor Seren-scan", seren_from != Vector2.INF)
	var seren_tgt: Dictionary = SomSignatureC._lowest_ally_within(arena, seren_from, 9999.0)
	check("ontbrekend lichaam: _lowest_ally_within pikt geen stoel zonder lichaam",
			str(seren_tgt.get("id", "")) != hid)
	if not seren_tgt.is_empty():
		check("ontbrekend lichaam: Seren-doel heeft een levend lichaam",
				arena.body_of(str(seren_tgt.get("id", ""))) != Vector2.INF)
	var seren_none: Dictionary = SomSignatureC._lowest_ally_within(arena, Vector2.INF, 9999.0)
	check("ontbrekend lichaam: _lowest_ally_within(from=INF) is leeg", seren_none.is_empty())
	# Challenge-taunt op een stoel zonder lichaam telt niet (zelfde poort als aggro).
	arena.enemies[m]["mp_taunt"] = {"slot": 1, "until": arena._mp_tick + 9999}
	check("ontbrekend lichaam: _mp_taunt_target vereist een levend lichaam", arena._mp_taunt_target(m) == "")
	check("ontbrekend lichaam: _target_for volgt de lichaam-loze taunt niet", arena._target_for(m) != hid)
	_drop(pack)

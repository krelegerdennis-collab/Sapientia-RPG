extends Node
## MP-split fase 5 (deel zonder klasse-data): MpCharacter, stat-sleutel + host-validatie,
## roster-draad, MpSession-stoelen, SeatController/SomArena lezen mp.seats.
## godot --path . -- --mppartytest

const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const SeatCtrl := preload("res://scripts/coop/seat_controller.gd")
const SomArenaScript := preload("res://scripts/som/som_arena.gd")
const LobbyScreen := preload("res://scripts/ui/coop_lobby_screen.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const EquipmentC := preload("res://scripts/equipment.gd")

const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]

var failures := 0
var passes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _profile(i: int, class_id: String, stat: Variant = null) -> Dictionary:
	var look := {"body": 0, "skin": i % 4, "hair": i % 6, "hair_color": i % 8, "top": i % 4,
			"top_color": i % 6, "bottom": i % 3, "bottom_color": i % 6, "head": i % 3, "class": class_id}
	var p := {"uid": "a1b2c3d%d" % i, "name": "Pl%d" % i, "class": class_id, "look": look}
	if stat != null:
		p["stat"] = stat
	return p


func _character() -> void:
	var c := MpCharacterC.from_slot({"uid": "0badf00d", "name": "Zed", "class": "archer"})
	check("nieuw personage lv 1", c.level == 1 and c.exp_total == 0)
	check("startgoud 0 (D7)", c.gold == 0)
	check("klasse blijft archer", c.class_id == "archer")
	check("startuitrusting archer: boog + T1 helm + harnas (P3/D15)", c.equip.keys().size() == 4
			and c.stat_key()["eq"] == ["mp_archer_wapen_t1", "mp_middel_helm_t1", "mp_middel_harnas_t1"])
	check("startuitrusting warrior: ook schild", MpCharacterC.from_slot({"class": "warrior"}).stat_key()["eq"]
			== ["mp_warrior_wapen_t1", "mp_zwaar_schild_t1", "mp_zwaar_helm_t1", "mp_zwaar_harnas_t1"])
	check("priest: geen schild (P3 keuze 5)", MpCharacterC.from_slot({"class": "priest"}).equip["schild"] == "")
	check("stat-sleutel lv 1", int(c.stat_key()["lv"]) == 1)
	check("onbekende klasse wordt leeg", MpCharacterC.from_slot({"class": "paladin"}).class_id == "")
	check("level 99 uit slot → cap 30", MpCharacterC.from_slot({"class": "mage", "level": 99}).level == 30)
	check("level 0 uit slot → 1", MpCharacterC.from_slot({"class": "mage", "level": 0}).level == 1)
	var bag_ok := true
	for i in 20:
		bag_ok = bag_ok and c.bag_add("mp_item_%d" % i, 1)
	check("tas neemt 20 soorten", bag_ok and c.bag_kinds() == 20)
	check("21e soort geweigerd (D7)", not c.bag_add("mp_item_20", 1) and c.bag_kinds() == 20)
	check("bestaande soort stapelt nog", c.bag_add("mp_item_3", 2) and int(c.bag["mp_item_3"]) == 3)
	check("weghalen tot 0 maakt plek", c.bag_remove("mp_item_0", 1) and c.bag_add("mp_item_20", 1))
	var slot_bag := {}
	for i in 25:
		slot_bag["mp_x_%d" % i] = 1
	check("tas uit slot kapt op 20 soorten", MpCharacterC.from_slot({"class": "mage", "bag": slot_bag}).bag_kinds() == 20)
	var lv := MpCharacterC.from_slot({"class": "warrior"})
	lv.add_exp(GameDataC.exp_for_level(10))
	check("exp → level 10", lv.level == 10)
	lv.add_exp(10000000)
	check("cap 30, exp boven de cap vervalt", lv.level == 30 and lv.exp_total == MpCharacterC.exp_cap())
	var d := lv.to_dict()
	check("to_dict → from_slot gelijk", MpCharacterC.from_slot(d).to_dict() == d)


func _stat_key() -> void:
	var ok := MpStatKeyC.sanitize("warrior", {"lv": 12, "eq": ["mp_warrior_wapen_t1", "mp_zwaar_harnas_t1"]})
	check("geldige sleutel blijft", int(ok["lv"]) == 12 and (ok["eq"] as Array).size() == 2)
	check("JSON-float 12.0 telt als 12", int(MpStatKeyC.sanitize("mage", {"lv": 12.0, "eq": []})["lv"]) == 12)
	var fb := MpStatKeyC.fallback()
	for bad in [{"lv": 31, "eq": []}, {"lv": 0}, {"lv": 2.5}, {"lv": "9"}, {"lv": 5, "eq": "x"},
			{"lv": 5, "eq": ["kort_zwaard"]}, {"lv": 5, "eq": ["mp_warrior_wapen_t1", "mp_warrior_wapen_t1"]},
			{"lv": 5, "eq": ["mp_a1", "mp_a2", "mp_a3", "mp_a4", "mp_a5"]}, {"lv": 5, "eq": ["mp_A"]},
			{"lv": 30, "eq": ["mp_warrior_wapen_t2"]}, {"lv": 30, "eq": ["mp_mage_wapen_t1"]}, "lv30", null]:
		check("host: ongeldig %s → lv 1 zonder gear" % str(bad), MpStatKeyC.sanitize("warrior", bad) == fb)
	check("priest mag geen zwaard", MpStatKeyC.sanitize("priest", {"lv": 5, "eq": ["mp_warrior_wapen_t1"]}) == fb)
	MpStatKeyC.gear_checker = func(cls: String, id: String, lvl: int) -> bool:
		return cls == "warrior" and id == "mp_warrior_wapen_t2" and lvl >= 9
	check("tier-grens: T2 vanaf lv 9", (MpStatKeyC.sanitize("warrior", {"lv": 9, "eq": ["mp_warrior_wapen_t2"]})["eq"] as Array).size() == 1)
	check("tier-grens: lv 8 → fallback", MpStatKeyC.sanitize("warrior", {"lv": 8, "eq": ["mp_warrior_wapen_t2"]}) == fb)
	MpStatKeyC.gear_checker = Callable()
	check("data: T1 voor elke klasse toegestaan op lv 1", CLASSES.all(func(c): return MpClassDataC.starter_gear(c).all(
			func(g): return MpClassDataC.gear_allowed(c, str(g), 1))))


func _class_data() -> void:
	check("klasse-data laadt (data/mp/*.json)", MpClassDataC.ensure_loaded())
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.STATS_PATH))
	var table_ok := raw is Dictionary
	for c in CLASSES:
		for lv in [1, 10, 20, 30]:
			var st := MpClassDataC.stats_at(c, lv)
			for k in MpClassDataC.STAT_KEYS:
				table_ok = table_ok and int(st.get(k, -1)) == int(raw[c][k][lv - 1])
	check("stats_at = statgroei.json (5 klassen × lv 1/10/20/30 × 7 stats)", table_ok)
	check("P2-ijkpunt warrior lv 30: 452 HP / 141 ATK", MpClassDataC.stats_at("warrior", 30)["max_hp"] == 452
			and MpClassDataC.stats_at("warrior", 30)["atk"] == 141)
	check("level boven cap → lv 30-rij", MpClassDataC.stats_at("mage", 99) == MpClassDataC.stats_at("mage", 30))
	check("rollen", MpClassDataC.role("warrior") == "Tank" and MpClassDataC.role("priest") == "Heal"
			and MpClassDataC.role("mage") == "Control" and MpClassDataC.role("archer") == "Dps")
	var five := CLASSES.all(func(c): return MpClassDataC.skills(c).size() == 5)
	check("5 skills per klasse", five)
	check("skills op lv 1 / 12 / 25", MpClassDataC.skill_ids_at("warrior", 1) == ["wervelslag"]
			and MpClassDataC.skill_ids_at("warrior", 12).size() == 3 and MpClassDataC.skill_ids_at("archer", 25).size() == 5)
	var marks := MpClassDataC.status_points()
	var has_tmp := marks.any(func(m): return m.begins_with("klasse_skills/archer/ontwijkschot/effect/dodge_status: TEMPORARY ASSUMPTION"))
	var has_fx := marks.any(func(m): return m == "klasse_skills/warrior/uitdaging/fx: OPEN")
	var has_sl := marks.any(func(m): return m.begins_with("statgroei/mage/spell_level_status"))
	check("status-markeringen opgesomd (%d), TEMPORARY/OPEN/spell_level" % marks.size(), has_tmp and has_fx and has_sl)
	check("ids definitief (geen 'placeholder' meer)", not marks.any(func(m): return m.contains("placeholder")))
	check("UI-naam = Engelse naam uit de data", MpClassDataC.skill_name("uitdaging") == "Challenge"
			and MpClassDataC.skill_name("pijlenregen") == "Rain of Arrows")
	check("spell_level lv 9 = 13, lv 30 = 45 (P2 §3.1)", MpClassDataC.spell_level_at("mage", 9) == 13 and MpClassDataC.spell_level_at("mage", 30) == 45)
	check("startwapen-namen uit data", str(MpClassDataC.gear("mp_archer_wapen_t1").get("name", "")) == "Recruit Bow"
			and int(MpClassDataC.gear("mp_priest_wapen_t1").get("mdef", 0)) == 1)
	check("Equipment kent MP-gear (solo-ids ongemoeid)", EquipmentC.item_bonus("mp_mage_wapen_t1", "mag") == 5
			and EquipmentC.is_equipment("mp_zwaar_schild_t1") and not EquipmentC.is_equipment("mp_bestaat_niet"))
	check("ontbrekende FX → leeg pad, geen fout", MpClassDataC.fx_path("uitdaging") == "")
	var stats_copy: Dictionary = (raw as Dictionary).duplicate(true)
	var skills_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.SKILLS_PATH))
	var gear_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.GEAR_PATH))
	(stats_copy["archer"]["atk"] as Array).pop_back()
	check("kapotte tabel (29 waarden) → hele bestand geweigerd", not MpClassDataC.load_from(stats_copy, skills_raw, gear_raw)
			and MpClassDataC.stats_at("archer", 1).is_empty())
	var skills_copy: Dictionary = (skills_raw as Dictionary).duplicate(true)
	skills_copy.erase("psytech")
	check("ontbrekende klasse in skills → geweigerd", not MpClassDataC.load_from(raw, skills_copy, gear_raw))
	var gear_copy: Dictionary = (gear_raw as Dictionary).duplicate(true)
	gear_copy["start_per_klasse"]["priest"]["schild"] = "mp_zwaar_schild_t1"
	check("priest met schild in startset → geweigerd", not MpClassDataC.load_from(raw, skills_raw, gear_copy)
			and MpClassDataC.starter_gear("priest").is_empty())
	MpClassDataC.reset()
	check("na reset weer geladen", MpClassDataC.ensure_loaded() and not MpClassDataC.stats_at("archer", 1).is_empty())


func _builder() -> void:
	var all_ok := true
	for c in CLASSES:
		for lv in [1, 10, 20, 30]:
			var eq := MpClassDataC.starter_gear(c)
			var h := BuilderC.build_hero(2, c, "Zed", {"lv": lv, "eq": eq})
			var st := MpClassDataC.stats_at(c, lv)
			var atk_gear := 0
			for g in eq:
				atk_gear += int(MpClassDataC.gear(str(g)).get("atk", 0))
			all_ok = all_ok and h["id"] == "mp_s2" and int(h["level"]) == lv and int(h["max_hp"]) == int(st["max_hp"])
			all_ok = all_ok and int(h["hp"]) == int(st["max_hp"]) and int(h["max_mp"]) == int(st["max_mp"])
			all_ok = all_ok and int(h["atk"]) == int(st["atk"]) + atk_gear
			all_ok = all_ok and EquipmentC.effective_stat(h, "atk") == int(h["atk"])
			all_ok = all_ok and int(h.get("spell_level", 0)) == MpClassDataC.spell_level_at(c, lv)
	check("build_hero: 5 klassen × lv 1/10/20/30 = tabel + gear", all_ok)
	var rows := [
		{"seat": 0, "class": "warrior", "name": "Ann", "controller": "local", "stat": {"lv": 12, "eq": ["mp_warrior_wapen_t1"]}},
		{"seat": 1, "class": "archer", "name": "Zed", "controller": "remote", "stat": {"lv": 6, "eq": []}},
		{"seat": 2, "class": "warrior", "name": "Bo", "controller": "remote", "stat": {"lv": 99}},
		{"seat": 3, "class": "priest", "name": "AI 1", "controller": "ai"},
	]
	var host := BuilderC.build_seats(rows)
	var guest_rows: Array = []
	for r in rows:
		var g: Dictionary = (r as Dictionary).duplicate(true)
		g["controller"] = "remote" if g["controller"] != "ai" else "ai"
		guest_rows.append(g)
	var guest := BuilderC.build_seats(guest_rows)
	check("deterministisch op 2 peers", host == guest and host.size() == 4)
	check("twee Warriors botsen niet (mp_s0 / mp_s2)", host[0]["id"] == "mp_s0" and host[2]["id"] == "mp_s2")
	check("lv 99 → lv 1 (host-validatie)", int(host[2]["level"]) == 1 and (host[2]["equip"]["wapen"] as String) == "")
	var archer: Dictionary = host[1]
	check("archer ≠ Dax/Orion: eigen id, naam, P2-stats", archer["id"] == "mp_s1" and archer["name"] == "Zed"
			and int(archer["max_hp"]) == int(MpClassDataC.stats_at("archer", 6)["max_hp"]) and archer["base_hero"] == "orion")
	var story_names := []
	for h in GameDataC.HEROES:
		story_names.append(str(h["name"]))
	check("geen story-namen", host.values().all(func(h): return not story_names.has(str(h["name"]))))
	check("AI-stoel: gemiddeld menselijk level ((12+6+1)/3=6) + startgear", int(host[3]["level"]) == 6
			and host[3]["equip"]["wapen"] == "mp_priest_wapen_t1")
	check("lv 30 mogelijk, cap 30", int(BuilderC.build_hero(0, "mage", "X", {"lv": 30, "eq": []})["level"]) == 30)
	check("onbekende klasse → geen held", BuilderC.build_hero(0, "paladin", "X", {"lv": 1}).is_empty())
	check("roster zonder stat (oude peer) → lv 1 zonder gear", int(BuilderC.build_seats([{"seat": 0, "class": "mage", "name": "Q", "controller": "local"}])[0]["level"]) == 1)
	var s := MpSessionC.new()
	BuilderC.fill_session(s, rows, 1)
	check("fill_session: eigen held = party[0]", s.player.party.size() == 1 and is_same(s.player.party[0], s.seats[1]))


func _wire() -> void:
	var plain := Codec.normalize_profile(_profile(0, "priest"))
	check("profiel zonder stat: geen stat-veld (oude peer)", bool(plain.get("ok", false)) and not plain.has("stat"))
	check("HELLO zonder stat blijft zonder stat", not Codec.hello_body(plain).has("stat"))
	var norm := Codec.normalize_profile(_profile(1, "warrior", {"lv": 7, "eq": ["mp_warrior_wapen_t1"]}))
	MpStatKeyC.gear_checker = func(_c: String, _i: String, _l: int) -> bool: return true
	check("normalize houdt geldige stat", norm.get("stat", {}) == {"lv": 7, "eq": ["mp_warrior_wapen_t1"]})
	var cheat := Codec.normalize_profile(_profile(2, "mage", {"lv": 99, "eq": []}))
	check("host: lv 99 → lv 1 (profiel blijft geldig)", bool(cheat.get("ok", false)) and cheat.get("stat", {}) == MpStatKeyC.fallback())
	var raw := Codec.encode_v2(Protocol.Kind.HELLO, Codec.hello_body(norm))
	var back := Codec.read_hello_v2(Codec.decode_v2(raw).get("body", {}))
	check("HELLO-roundtrip met stat", back.get("stat", {}) == {"lv": 7, "eq": ["mp_warrior_wapen_t1"]})
	var slots: Array[Dictionary] = []
	var long_eq := ["mp_warrior_wapen_t5_xxxxxxxxxxxxxxxxxxx", "mp_heavy_schild_t5_xxxxxxxxxxxxxxxxxxxx",
			"mp_heavy_helm_t5_xxxxxxxxxxxxxxxxxxxxxx", "mp_heavy_harnas_t5_xxxxxxxxxxxxxxxxxxxx"]
	for i in 4:
		var n := Codec.normalize_profile(_profile(i, CLASSES[i], {"lv": 30, "eq": long_eq}))
		slots.append({"seat": i, "slot": i, "uid": n["uid"], "name": n["name"], "class": n["class_id"],
				"wire_controller": Protocol.CTRL_LOCAL if i == 0 else Protocol.CTRL_REMOTE,
				"look": n["look"], "stat": n["stat"]})
	var rraw := Codec.encode_v2(Protocol.Kind.ROSTER, Codec.roster_body_from_slots(slots))
	check("roster met 4 volle stat-sleutels past (%d < %d)" % [rraw.size(), Protocol.MAX_ONLINE_PACKET_BYTES],
			rraw.size() > 0 and rraw.size() < Protocol.MAX_ONLINE_PACKET_BYTES - 2)
	var parsed := Codec.read_roster_v2(Codec.decode_v2(rraw).get("body", {}))
	var same := bool(parsed.get("ok", false)) and (parsed["seats"] as Array).size() == 4
	if same:
		for i in 4:
			same = same and (parsed["seats"][i] as Dictionary).get("stat", {}) == slots[i]["stat"]
	check("roster-roundtrip: stat per stoel gelijk op de gast", same)
	slots[1].erase("stat")
	var mixed := Codec.read_roster_v2(Codec.decode_v2(Codec.encode_v2(Protocol.Kind.ROSTER, Codec.roster_body_from_slots(slots))).get("body", {}))
	check("roster met één rij zonder stat blijft geldig", bool(mixed.get("ok", false)) and not (mixed["seats"][1] as Dictionary).has("stat"))
	MpStatKeyC.gear_checker = Callable()
	var pkt := LobbyScreen.online_packet({"uid": "0badf00d", "name": "Zed", "class": "archer", "look": {}})
	check("lobby-pakket draagt stat lv 1 + startgear", pkt.get("stat", {}) == {"lv": 1, "eq": ["mp_archer_wapen_t1", "mp_middel_helm_t1", "mp_middel_harnas_t1"]})
	check("host accepteert startgear in HELLO", Codec.normalize_profile(_profile(3, "archer", pkt["stat"])).get("stat", {}) == pkt["stat"])


func _hero(seat: int, name: String, base: String, hp: int, mp: int) -> Dictionary:
	return {"id": MpSessionC.seat_hero_id(seat), "base_hero": base, "name": name, "level": 3,
			"hp": hp, "max_hp": hp, "mp": mp, "max_mp": mp}


func _session_and_seats() -> void:
	check("seat-id mp_s2", MpSessionC.seat_hero_id(2) == "mp_s2")
	check("seat_of_id", MpSessionC.seat_of_id("mp_s3") == 3 and MpSessionC.seat_of_id("dennis") == -1
			and MpSessionC.seat_of_id("mp_s4") == -1 and MpSessionC.seat_of_id("mp_s") == -1)
	var s := MpSessionC.new()
	check("nieuwe sessie zonder stoelen", not s.has_seats())
	var own := _hero(1, "Zed", "orion", 77, 0)
	s.set_seat_hero(1, own, true)
	s.set_seat_hero(0, _hero(0, "Ann", "dennis", 90, 0))
	check("eigen held = player.party[0] (zelfde dict)", s.player.party.size() == 1 and is_same(s.player.party[0], own))
	check("seat_hero leest stoel", str(s.seat_hero(0).get("name", "")) == "Ann" and s.seat_hero(3).is_empty())
	# SeatController: vitals en naam uit de MP-held, niet uit GameData lv 1.
	var sc := SeatCtrl.new()
	sc.configure("", true, 1)
	sc.mp_heroes = s.seats
	sc.assign([{"slot": 0, "character_id": "dennis", "controller": SeatCtrl.CTRL_REMOTE, "uid": "u0"},
			{"slot": 1, "character_id": "orion", "controller": SeatCtrl.CTRL_LOCAL, "uid": "u1"}])
	check("stoel 1 max_hp uit MP-held (77)", sc.max_hp_of(1) == 77 and sc.hp_of(1) == 77)
	check("stoel 0 max_hp uit MP-held (90, niet Dax 42)", sc.max_hp_of(0) == 90)
	var names := {}
	for r in sc.hud_rows():
		names[int(r["slot"])] = str(r["name"])
	check("HUD toont personage-naam, geen story-naam", names.get(1, "") == "Zed" and names.get(0, "") == "Ann")
	var solo := SeatCtrl.new()
	solo.configure("", true, 0)
	solo.assign([{"slot": 0, "character_id": "dennis", "controller": SeatCtrl.CTRL_LOCAL, "uid": "u0"}])
	check("zonder mp_heroes: Dax lv 1 zoals vóór fase 5", solo.max_hp_of(0) == 42)
	# SomArena.member/hero via mp.seats (geen boom nodig).
	var arena: Node = SomArenaScript.new()
	arena._coop_slots = {0: "dennis", 1: "orion", 2: "dennis"}
	arena.coop_local_slot = 2
	arena.active_id = "dennis"
	check("buiten MP: oude member-pad", not arena.mp_seats_live())
	GameState.new_game("Solo")
	var solo_gold := GameState.gold
	s.set_seat_hero(2, _hero(2, "Bo", "dennis", 66, 0))
	check("enter_mp", GameState.enter_mp(s, true))
	check("in MP met stoelen: live", arena.mp_seats_live())
	check("member(seat-id)", str(arena.member("mp_s0").get("name", "")) == "Ann")
	check("dubbele klasse: eigen stoel wint", str(arena.member("dennis").get("name", "")) == "Bo")
	check("member(orion) = stoel 1", str(arena.member("orion").get("name", "")) == "Zed")
	check("onbekende held: leeg, geen Dax", arena.member("noor").is_empty())
	check("hero() = eigen stoel", str(arena.hero().get("name", "")) == "Bo")
	arena.active_id = "kael"
	check("hero() zonder stoel: leeg, geen party[0]-terugval", arena.hero().is_empty())
	GameState.exit_mp()
	check("na exit_mp: solo goud onaangetast", GameState.gold == solo_gold and not arena.mp_seats_live())
	arena.free()


func _run() -> void:
	_character()
	_stat_key()
	_class_data()
	_builder()
	_wire()
	_session_and_seats()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)

extends Node
## MP-split fase 8: MP-personagescherm via de Menu-knop in de Archive Gate (stats, uitrusten T1 <-> T2-T5, tas <= 20 soorten).
## Runner-only:
##   godot --path . -- --mpcharscreentest [--shots=<map>]
## Dekt: Menu-knop (verborgen zonder lobby/personage, opent het scherm, geen bord, geen tweede scherm, merchant en panelen dicht,
## lopen stil, touch geclaimd, sluit met de lobby) + de menu-actie; de getoonde stats = P2/P3-tabel + gear uit de JSON-bestanden
## (onafhankelijk geparsed) voor alle klassen; uitrusten T1 <-> T2-T5 (alleen eigen stukken, andere klasse/level/volle tas/
## opslagfout geweigerd), opslag in MpProgress, stat-sleutel en host-roster; tas 0/3/20 soorten; tikmaten; passen in
## 1280x720 (384x216) en portret 720x1280 (384x683); Engelse teksten; geen eigen getallen in de nieuwe scripts; solo onaangetast.
## Schrijft een eigen user://mp/progress.json en zet het oude bestand daarna terug. Zie docs/mp_split/PHASE8.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const SheetC := preload("res://scripts/mp/mp_character_sheet.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const UID := "d8c00001"
const MERCHANT_AT := Vector2(72, 122)
const LANDSCAPE := Vector2i(384, 216)
const PORTRAIT := Vector2i(384, 683)
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const SWORD3 := "mp_warrior_wapen_t3"
const SWORD4 := "mp_warrior_wapen_t4"
const SWORD5 := "mp_warrior_wapen_t5"
const HELM1 := "mp_zwaar_helm_t1"
const HELM2 := "mp_zwaar_helm_t2"
const SHIELD1 := "mp_zwaar_schild_t1"
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]

var failures := 0
var passes := 0
var _progress_backup := ""
var _progress_had := false
var _shots := ""
## Onafhankelijke kopie van de gear-data: id -> {slot, tier, wie, stats} rechtstreeks uit de JSON-bestanden.
var _gear: Dictionary = {}
var _saved_count := 0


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
	print("=== mp_char_screen_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	var party_before := JSON.stringify(GameState.party)
	var gold_before: int = GameState.gold
	_backup_progress()
	_load_gear_json()
	_data_and_slots()
	await _stats_all_classes()
	await _gear_equip()
	await _gear_edge_cases()
	await _bag_tab()
	await _touch_and_layout()
	await _gate_menu_button()
	await _gate_equip_roster()
	_texts_and_numbers()
	_restore_progress()
	if GameState.in_mp():
		GameState.exit_mp()
	UiTouch.insets_override = null
	check("solo: GameState.party en goud onaangetast", JSON.stringify(GameState.party) == party_before and GameState.gold == gold_before)
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- data -----------------------------------------------------------------------------------------

func _load_gear_json() -> void:
	for path in ["res://data/mp/startwapens.json", "res://data/mp/merchant_gear.json"]:
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		for it in (doc as Dictionary)["items"]:
			var d: Dictionary = it
			var st := {}
			for k in ["atk", "def", "mag", "mdef", "agi"]:
				if d.has(k):
					st[k] = int(d[k])
			_gear[str(d["id"])] = {"slot": str(d["slot"]), "tier": int(d["tier"]), "wie": d["wie"], "name": str(d["naam"]), "stats": st}


func _expected(class_id: String, level: int, eq: Array) -> Dictionary:
	var f: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/mp/statgroei.json"))
	var cls: Dictionary = (f as Dictionary)[class_id]
	var out := {}
	for k in ["max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]:
		out[k] = int((cls[k] as Array)[level - 1])
	for g in eq:
		for k in (_gear[g]["stats"] as Dictionary).keys():
			out[k] = int(out[k]) + int(_gear[g]["stats"][k])
	return out


func _starter(class_id: String) -> Array:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/mp/startwapens.json"))
	var row: Dictionary = (doc as Dictionary)["start_per_klasse"][class_id]
	var out: Array = []
	for s in ["wapen", "schild", "helm", "harnas"]:
		if str(row.get(s, "")) != "":
			out.append(str(row[s]))
	return out


func _data_and_slots() -> void:
	check("gear-data geladen (T1 + T2-T5)", _gear.size() >= 60 and _gear.has(SWORD1) and _gear.has(SWORD5))
	check("vakken per klasse: Warrior heeft een schild, de rest niet",
			SheetC.class_slots("warrior") == ["wapen", "schild", "helm", "harnas"]
			and ["mage", "priest", "psytech", "archer"].all(func(k): return SheetC.class_slots(k) == ["wapen", "helm", "harnas"]))
	check("tas: maximaal 20 soorten komt uit MpCharacter (D7)", MpCharacterC.BAG_MAX_KINDS == 20
			and SheetC.bag_text(MpCharacterC.new()) == "Bag 0 / 20 kinds")
	check("EXP-tekst: lv 1 'EXP 0 / 15', lv 30 'EXP MAX'", SheetC.exp_text(_char("warrior", 1)) == "EXP 0 / 15"
			and SheetC.exp_text(_char("warrior", 30)) == "EXP MAX")
	check("label AGI (zoals de merchant), geen eigen stats-tabel in het model", SheetC.STAT_NAMES["agi"] == "AGI"
			and SheetC.STAT_ORDER == ["atk", "def", "mag", "mdef", "agi"])


# --- scherm: stats --------------------------------------------------------------------------------

func _stats_all_classes() -> void:
	var all_ok := true
	var bad := ""
	for cls in CLASSES:
		for lv in [1, 9, 30]:
			var eq := _starter(cls)
			_write(UID, lv, 123, {}, null, 0 if lv == 1 else 15 * (lv - 1) * (lv - 1))
			var scr = await _screen(cls)
			var want := _expected(cls, lv, eq)
			var shown := _shown_stats(scr)
			for k in want.keys():
				if int(shown.get(k, -1)) != int(want[k]):
					all_ok = false
					bad = "%s lv%d %s: %s != %s" % [cls, lv, k, str(shown.get(k, -1)), str(want[k])]
			var texts := _label_texts(scr)
			if not texts.any(func(t): return t == "Gold 123g") or not scr.header.text.contains("Lv %d" % lv):
				all_ok = false
				bad = "%s lv%d header/gold" % [cls, lv]
			if not texts.any(func(t): return t.begins_with("%s  " % str(MpClassDataC.UI_CLASS[cls]))):
				all_ok = false
				bad = "%s lv%d class/role line" % [cls, lv]
			_free(scr)
	if not all_ok:
		print("INFO  " + bad)
	check("stats: HP/MP/ATK/DEF/MAG/MDEF/AGI = statgroei.json + gear uit de JSON, 5 klassen x lv 1/9/30; gold, level, klasse en rol", all_ok)
	_write(UID, 9, 0, {}, null, 15 * 8 * 8)
	var scr2 = await _screen("warrior")
	var texts2 := _label_texts(scr2)
	var shown2 := _shown_stats(scr2)
	check("stats lv 9: EXP-regel '960 / 1215' en gear-bonus op ATK uit het T1-zwaard", texts2.any(func(t): return t == "Lv 9   EXP 960 / 1215")
			and str(scr2.content.find_child("Stat_atk", true, false).text).contains("(+5)"))
	check("stats: tabs Stats / Gear / Bag, begint op Stats", scr2.tab == ScreenC.TAB_STATS and ScreenC.TABS == ["stats", "gear", "bag"]
			and scr2.tab_buttons.size() == 3 and shown2.size() == 7)
	_free(scr2)


func _shown_stats(scr) -> Dictionary:
	var out := {}
	for k in ["max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]:
		var l := scr.content.find_child("Stat_" + k, true, false) as Label
		if l != null:
			out[k] = int(l.text.split(" ")[1])
	return out


# --- scherm: uitrusten ----------------------------------------------------------------------------

func _gear_equip() -> void:
	_write(UID, 30, 0, {SWORD2: 1, SWORD3: 1, SWORD5: 1, "mp_mage_wapen_t2": 1}, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	scr.saved.connect(func(_u: String) -> void: _saved_count += 1)
	scr.show_gear()
	await get_tree().process_frame
	check("gear: gedragen T1 staat bovenaan (worn), eigen T2/T3/T5 uit de tas te kiezen, geen T4 (niet in bezit), geen ander-klasse stuk",
			scr.row(SWORD1, "worn") != null and scr.row(SWORD2, "equip") != null and scr.row(SWORD3, "equip") != null
			and scr.row(SWORD5, "equip") != null and scr.row(SWORD4) == null and scr.row("mp_mage_wapen_t2") == null)
	check("gear: alle vier de vakken staan er (Warrior) met een koptekst",
			["Weapon", "Shield", "Helm", "Armor"].all(func(s): return _label_texts(scr).has(s)))
	check("gear: de rij toont naam, tier en stats uit de data", scr.row(SWORD2).text.contains("Gate Sword") and scr.row(SWORD2).text.contains("T2")
			and scr.row(SWORD2).text.contains("ATK 20") and scr.row(SWORD1).text.contains("(worn)"))
	_saved_count = 0
	scr.row(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	var rec: Dictionary = MpProgressC.record(UID)
	check("equip T1 -> T2: uitgerust, T1 terug in de tas, melding, opgeslagen (MpProgress.equip), saved-signaal",
			scr.c.equip["wapen"] == SWORD2 and scr.c.bag.has(SWORD1) and not scr.c.bag.has(SWORD2) and scr.last_text == "Equipped Gate Sword."
			and (rec["equip"] as Dictionary)["wapen"] == SWORD2 and (rec["bag"] as Dictionary).has(SWORD1) and _saved_count == 1)
	check("na het wisselen: rijen verversen (T2 worn, T1 equip-baar)", scr.row(SWORD2, "worn") != null and scr.row(SWORD1, "equip") != null)
	check("stat-sleutel (wat host/gasten zien) bevat T2 en niet T1",
			(MpCharacterC.from_slot(MpProgressC.with_progress({"uid": UID, "class": "warrior"})).stat_key()["eq"] as Array).has(SWORD2)
			and not (MpCharacterC.from_slot(MpProgressC.with_progress({"uid": UID, "class": "warrior"})).stat_key()["eq"] as Array).has(SWORD1))
	scr.show_stats()
	await get_tree().process_frame
	check("stats na T2: ATK = basis lv 30 + T2 (20), uit de JSON", int(_shown_stats(scr)["atk"]) == int(_expected("warrior", 30, [SWORD2, HELM1, "mp_zwaar_harnas_t1", SHIELD1])["atk"]))
	scr.show_gear()
	_saved_count = 0
	scr.row(SWORD1).emit_signal("pressed")
	check("equip T2 -> T1 kan weer (T2 terug in de tas)", scr.c.equip["wapen"] == SWORD1 and scr.c.bag.has(SWORD2) and _saved_count == 1
			and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == SWORD1)
	var chain_ok := true
	for t in [SWORD2, SWORD3, SWORD5]:
		scr.equip_item(t)
		chain_ok = chain_ok and scr.c.equip["wapen"] == t and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == t \
				and scr.c.bag.has(SWORD1)
	check("T1 <-> elke bezeten T2-T5 (T2, T3, T5): uitgerust en bewaard, T1 blijft in de tas", chain_ok)
	_free(scr)
	var reopened = await _screen("warrior")
	check("persist: een nieuw scherm toont het uitgeruste T5-zwaard (herstart-veilig)", reopened.c.equip["wapen"] == SWORD5
			and int(_shown_stats(reopened)["atk"]) == int(_expected("warrior", 30, [SWORD5, HELM1, "mp_zwaar_harnas_t1", SHIELD1])["atk"]))
	_free(reopened)


func _gear_edge_cases() -> void:
	_write(UID, 9, 0, {SWORD2: 1, SWORD3: 1, "mp_mage_wapen_t2": 1}, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	scr.show_gear()
	var before := FileAccess.get_file_as_string(PROGRESS)
	var r: Dictionary = scr.equip_item(SWORD4)
	check("niet in bezit (T4): niet uit te rusten, melding, niets gewijzigd", not bool(r["ok"]) and scr.last_text == "You don't have that."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	r = scr.equip_item("mp_mage_wapen_t2")
	check("ander-klasse stuk in de tas: geweigerd (Not for your class)", not bool(r["ok"]) and scr.last_text == "Not for your class."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	check("T3 in de tas maar lv 9 (poort lv 14): rij grijs", scr.row(SWORD3, "equip") != null and bool(scr.row(SWORD3, "equip").get_meta("greyed", false)))
	r = scr.equip_item(SWORD3)
	check("T3 op lv 9: geweigerd (Not at your level yet), niets gewijzigd", not bool(r["ok"]) and scr.last_text == "Not at your level yet."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	scr.row(SWORD1, "worn").emit_signal("pressed")
	check("tikken op het gedragen stuk: 'Already equipped.', niets gewijzigd", scr.message_text() == "Already equipped." and FileAccess.get_file_as_string(PROGRESS) == before)
	r = scr.equip_item("mp_zwaar_helm_t9")
	check("onbekend id: geweigerd", not bool(r["ok"]) and scr.c.equip["wapen"] == SWORD1)
	_free(scr)
	# volle tas: T2 (x2) uitrusten zou T1 als 21e soort terugleggen
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	_write(UID, 9, 0, bag, {"wapen": SWORD1})
	scr = await _screen("warrior")
	scr.show_gear()
	var full_before := FileAccess.get_file_as_string(PROGRESS)
	r = scr.equip_item(SWORD2)
	check("volle tas (20 soorten, T1 zou de 21e zijn): geweigerd (Your bag is full), niets gewijzigd", not bool(r["ok"]) and scr.last_text == "Your bag is full."
			and scr.c.bag_kinds() == 20 and FileAccess.get_file_as_string(PROGRESS) == full_before)
	_free(scr)
	# opslagfout: corrupt bestand -> melding, geheugen terug van schijf
	_write(UID, 9, 0, {SWORD2: 1}, {"wapen": SWORD1})
	scr = await _screen("warrior")
	scr.show_gear()
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string("{ kapot")
	f.close()
	var saved_before := _saved_count
	r = scr.equip_item(SWORD2)
	check("opslagfout (corrupt bestand): foutmelding, geen saved-signaal, personage terug van schijf (T1 weer uitgerust)",
			not bool(r["ok"]) and str(r["reason"]) == "save_failed" and scr.last_text == "Could not save. Try again."
			and _saved_count == saved_before and scr.c.equip["wapen"] != SWORD2)
	_free(scr)
	# klasse zonder schild: Mage heeft geen Shield-sectie
	_write(UID, 9, 0, {"mp_mage_wapen_t2": 1}, null)
	scr = await _screen("mage")
	scr.show_gear()
	check("Mage: geen Shield-sectie; T2-staf in de tas uit te rusten", not _label_texts(scr).has("Shield") and _label_texts(scr).has("Helm")
			and scr.row("mp_mage_wapen_t2", "equip") != null)
	scr.equip_item("mp_mage_wapen_t2")
	check("Mage: T2 uitgerust en opgeslagen", scr.c.equip["wapen"] == "mp_mage_wapen_t2"
			and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == "mp_mage_wapen_t2")
	_free(scr)


# --- scherm: tas ----------------------------------------------------------------------------------

func _bag_tab() -> void:
	_write(UID, 9, 0, {}, null)
	var scr = await _screen("warrior")
	scr.show_bag()
	check("tas leeg: 'Bag 0 / 20 kinds' en 'Your bag is empty.'", _label_texts(scr).has("Bag 0 / 20 kinds") and _label_texts(scr).has("Your bag is empty.")
			and scr.rows().is_empty())
	_free(scr)
	_write(UID, 9, 0, {SWORD2: 1, HELM2: 2, "potion_x": 5}, null)
	scr = await _screen("warrior")
	scr.show_bag()
	check("tas 3 soorten: telling, rijen met aantal, gear (op tier) vóór de rest",
			_label_texts(scr).has("Bag 3 / 20 kinds") and scr.rows().size() == 3 and scr.rows()[0].text.contains("Gate Sword x1")
			and scr.rows()[1].text.contains("Gate Helm x2") and scr.rows()[2].text.contains("potion_x x5"))
	scr.row(SWORD2).emit_signal("pressed")
	check("tas: tik op gear = uitleg (tier, vak, stats, Gear-tab), niets gewijzigd", scr.message_text().contains("T2 Weapon") and scr.message_text().contains("ATK 20")
			and scr.message_text().contains("Gear tab") and scr.c.bag.has(SWORD2))
	scr.row("potion_x").emit_signal("pressed")
	check("tas: een niet-gear stuk meldt 'Not equipment.'", scr.message_text() == "Not equipment.")
	_free(scr)
	var many := {}
	for i in 22:
		many["kind_%02d" % i] = 1
	_write(UID, 9, 0, many, null)
	scr = await _screen("warrior")
	scr.show_bag()
	check("tas: opgeslagen 22 soorten wordt op 20 afgekapt; scherm toont 20 rijen en 'Bag 20 / 20 kinds  (full)'", scr.c.bag_kinds() == 20
			and scr.rows().size() == 20 and _label_texts(scr).any(func(t): return t == "Bag 20 / 20 kinds  (full)"))
	check("tas: een 21e soort is niet mogelijk (model)", not scr.c.bag_add("kind_extra", 1) and scr.c.bag_kinds() == 20)
	_free(scr)


# --- touch en layout ------------------------------------------------------------------------------

func _touch_and_layout() -> void:
	var bag := {SWORD2: 1, SWORD3: 1, SWORD4: 1, SWORD5: 1}
	for i in 14:
		bag["kind_%02d" % i] = 3
	_write(UID, 30, 999, bag, {"wapen": SWORD1})
	UiTouch.insets_override = Vector4(10, 6, 12, 8)
	var scr = await _screen("warrior")
	var touch_ok := true
	for t in ScreenC.TABS:
		scr._show_tab(t)
		await get_tree().process_frame
		for b in scr.rows():
			touch_ok = touch_ok and b.custom_minimum_size.y >= UiTouch.ROW_TOUCH
	check("touch: alle rijen (Gear en Bag) >= ROW_TOUCH", touch_ok)
	var tabs_ok := true
	for t in ScreenC.TABS:
		var tb: Button = scr.tab_buttons[t]
		tabs_ok = tabs_ok and tb.is_in_group("touch_row") and UiTouch.big_enough(tb.hit_rect_global())
	check("touch: tabs hebben een tikvlak >= TOUCH_MIN; Back-tikvlak >= TOUCH_MIN",
			tabs_ok and scr.back_zone.size.y >= UiTouch.TOUCH_MIN and scr.back_zone.size.x >= UiTouch.TOUCH_MIN)
	check("veilig gebied: venster en inhoud binnen de inset", is_equal_approx(scr._outer.offset_left, ScreenC.PAD_X + 10.0)
			and is_equal_approx(scr._outer.offset_right, -(ScreenC.PAD_X + 12.0)))
	_free(scr)
	UiTouch.insets_override = null
	for stage in [["landscape 1280x720", Vector2i(1280, 720), LANDSCAPE, "landscape"], ["portrait 720x1280", Vector2i(720, 1280), PORTRAIT, "portrait"]]:
		for t in ScreenC.TABS:
			var res: Dictionary = await _layout_check(str(stage[0]), stage[1], stage[2], t, str(stage[3]))
			check("layout %s, tab %s: header, lijst en hint binnen het scherm, geen overlap, geen horizontale overflow" % [str(stage[0]), t], bool(res["ok"]))
			if not bool(res["ok"]):
				print("INFO  " + str(res["why"]))


func _layout_check(label: String, px: Vector2i, logical: Vector2i, tab: String, tag: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = px
	vp.size_2d_override = logical
	vp.size_2d_override_stretch = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": "warrior"}
	vp.add_child(scr)
	for _i in 4:
		await get_tree().process_frame
	scr._show_tab(tab)
	for _i in 3:
		await get_tree().process_frame
	var view := Rect2(Vector2.ZERO, Vector2(logical))
	var why := ""
	var hr: Rect2 = scr.header_row.get_global_rect()
	var sr: Rect2 = scr._scroll.get_global_rect()
	var hn: Rect2 = scr.hint.get_global_rect()
	if not view.grow(0.5).encloses(hr):
		why = "%s header %s buiten %s" % [label, str(hr), str(view)]
	elif not view.grow(0.5).encloses(sr):
		why = "%s lijst %s buiten %s" % [label, str(sr), str(view)]
	elif not view.grow(0.5).encloses(hn):
		why = "%s hint %s buiten %s" % [label, str(hn), str(view)]
	elif hr.end.y > sr.position.y + 1.0 or sr.end.y > hn.position.y + 1.0:
		why = "%s overlap header/lijst/hint" % label
	elif scr.content.get_combined_minimum_size().x > sr.size.x + 1.0:
		why = "%s inhoud breder dan de lijst (%s > %s)" % [label, str(scr.content.get_combined_minimum_size().x), str(sr.size.x)]
	if why == "":
		for b in scr.tab_buttons.values():
			if not view.grow(0.5).encloses((b as Button).get_global_rect()):
				why = "%s tabknop buiten beeld" % label
	await _shot_vp(vp, "charscreen_%s_%s" % [tag, tab])
	vp.queue_free()
	await get_tree().process_frame
	return {"ok": why == "", "why": why}


func _shot_vp(vp: SubViewport, name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(_shots.path_join(name + ".png"))


# --- Archive Gate: Menu-knop ----------------------------------------------------------------------

func _gate_menu_button() -> void:
	_write(UID, 9, 350, {SWORD2: 1}, {"wapen": SWORD1})
	var gate = await _mp_gate()
	var btn: Button = gate.menu_button()
	check("Menu-knop bestaat in de HUD (naam MenuButton, tekst Menu), verborgen zonder lobby/personage", btn != null and btn.name == "MenuButton"
			and btn.text.strip_edges().contains("Menu") and not btn.visible)
	check("zonder lobby: open_character() weigert, geen scherm", not gate.open_character() and not gate.character_open())
	var lob := _stub_lobby(true)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	for _i in 3:
		await get_tree().process_frame
	check("met eigen personage in de lobby: knop zichtbaar, geen bord nodig (we staan niet bij een bord)", btn.visible and not gate.character_open()
			and not gate.merchant_open())
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	var row := gate.get_node("HalHud/HudRoot/ButtonRow") as Control
	var r := btn.get_global_rect()
	check("Menu-knop: tikvlak >= TOUCH_MIN, binnen het scherm, overlapt de knoppenrij niet",
			UiTouch.big_enough(r) and vp.grow(0.5).encloses(r) and not r.intersects(row.get_global_rect()))
	check("Menu-knop claimt de aanraking (joystick pakt hem niet)", gate.claims_touch(r.get_center()))
	gate.open_picker()
	btn.emit_signal("pressed")
	await get_tree().process_frame
	check("knop opent het personagescherm; het dungeonpaneel gaat dicht", gate.character_open() and not gate.picker_open()
			and gate.get_node_or_null("CharacterScreen") != null)
	var n_before: int = gate.get_children().filter(func(c): return c.name == "CharacterScreen").size()
	gate.open_character()
	gate.interact()
	check("tweede open en interact openen geen tweede scherm of winkel", gate.get_children().filter(func(c): return c.name == "CharacterScreen").size() == n_before
			and not gate.merchant_open())
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	gate.interact()
	check("bij de merchant tijdens het scherm: winkel blijft dicht", not gate.merchant_open() and gate.character_open())
	check("lopen staat stil en het scherm pakt de aanrakingen; knop verborgen", gate.coop_poll_local_input()["stick"] == Vector2.ZERO
			and gate.claims_touch(Vector2(5, 5)) and not btn.visible)
	check("het scherm krijgt naam, uid en klasse van het eigen personage", gate._character.c.uid == UID and gate._character.c.class_id == "warrior")
	gate._character.back()
	await get_tree().process_frame
	await get_tree().process_frame
	check("Back sluit het scherm; knop komt terug", not gate.character_open() and btn.visible)
	# menu-actie (toets Esc/M/Tab)
	_press_action("menu")
	await get_tree().process_frame
	await get_tree().process_frame
	_release_action("menu")
	check("de menu-actie opent het scherm ook", gate.character_open())
	_press_action("menu")
	for _i in 3:
		await get_tree().process_frame
	_release_action("menu")
	await get_tree().process_frame
	check("nog een menu-druk sluit het weer (menu = terug, geen heropening)", not gate.character_open())
	# merchant open: geen personagescherm
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	gate.interact()
	await get_tree().process_frame
	check("merchant open: open_character() weigert, knop verborgen", gate.merchant_open() and not gate.open_character() and not btn.visible)
	gate.close_merchant()
	await get_tree().process_frame
	await get_tree().process_frame
	# lobby weg -> scherm dicht
	check("na de winkel kan het scherm weer", gate.open_character())
	await get_tree().process_frame
	lob.phase = LanLobby.Phase.LOST
	await get_tree().process_frame
	await get_tree().process_frame
	check("lobby niet meer IN: het scherm sluit", not gate.character_open() and not btn.visible)
	lob.phase = LanLobby.Phase.IN
	await _hub_shots(gate, lob)
	_free_gate(gate, lob)
	# gast-rij: eigen uid
	var gate2 = await _mp_gate()
	var lob2 := _stub_lobby(false)
	(lob2.slots[0] as Dictionary)["uid"] = "d8c00002"
	lob2.local_slot = 0
	gate2.lobby = lob2
	gate2.show_rows(lob2.slots)
	check("gast: opent met het eigen uid", gate2.open_character() and gate2._character.c.uid == "d8c00002")
	_free_gate(gate2, lob2)


func _press_action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)


func _release_action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = false
	Input.parse_input_event(ev)


func _gate_equip_roster() -> void:
	_write(UID, 9, 0, {SWORD2: 1}, {"wapen": SWORD1})
	var gate = await _mp_gate()
	var lob := _stub_lobby(true)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	check("host-roster vooraf zonder T2", not _row_eq(lob).has(SWORD2))
	gate.open_character()
	gate._character.show_gear()
	gate._character.equip_item(SWORD2)
	check("uitrusten via het scherm: de host zet de eigen roster-stat bij (eq bevat T2, lv 9)", _row_eq(lob).has(SWORD2)
			and int((lob.host_party_row()["stat"] as Dictionary)["lv"]) == 9)
	gate._character.equip_item(SWORD1)
	check("terug naar T1: roster volgt (T2 weg)", not _row_eq(lob).has(SWORD2) and _row_eq(lob).has(SWORD1))
	_free_gate(gate, lob)


func _hub_shots(gate, _lob: LanLobby) -> void:
	if _shots == "":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.resize(1280, 720, Image.INTERPOLATE_NEAREST)
		img.save_png(_shots.path_join("charscreen_hub_menu_button.png"))
	gate.open_character()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	if img != null:
		img.resize(1280, 720, Image.INTERPOLATE_NEAREST)
		img.save_png(_shots.path_join("charscreen_hub_open.png"))
	gate.close_character()
	await get_tree().process_frame


# --- teksten en getallen --------------------------------------------------------------------------

func _texts_and_numbers() -> void:
	var dutch: Array[String] = ["Terug", "Kopen", "Verkopen", "Uitrust", "Goud", "Tas ", "Schild:", "Wapen:", "Geen ", "Opslaan mislukt"]
	var src := FileAccess.get_file_as_string("res://scripts/mp/mp_character_screen.gd") + FileAccess.get_file_as_string("res://scripts/mp/mp_character_sheet.gd")
	var strings: Array[String] = []
	var rx := RegEx.new()
	rx.compile("\"([^\"\\n]*)\"")
	for m in rx.search_all(src):
		strings.append(m.get_string(1))
	check("Engelse UI-teksten: geen Nederlandse woorden tussen aanhalingstekens in de twee nieuwe scripts", not dutch.any(func(d): return strings.any(func(s): return s.contains(d))))
	var num := RegEx.new()
	num.compile("\"(atk|def|mag|mdef|agi|max_hp|max_mp)\"\\s*:\\s*[0-9]")
	check("geen eigen balansgetallen: geen stat-literals in de nieuwe scripts (alles uit data via MpPartyBuilder/MpMerchantRules)",
			num.search(src) == null)
	check("TEMPORARY ASSUMPTION-namen staan in het doc (PHASE8.md)", FileAccess.file_exists("res://docs/mp_split/PHASE8.md")
			and FileAccess.get_file_as_string("res://docs/mp_split/PHASE8.md").contains("TEMPORARY ASSUMPTION"))
	check("online_hal.gd en touch_controls.gd niet aangeraakt: de hal heeft geen personagescherm",
			not FileAccess.get_file_as_string("res://scripts/coop/online_hal.gd").contains("CharacterScreen")
			and not FileAccess.get_file_as_string("res://scripts/touch_controls.gd").contains("CharacterScreen"))
	check("archive_gate.gd: haakje klein en op het scherm gericht (preload + open/close/menu-knop)",
			FileAccess.get_file_as_string("res://scripts/mp/archive_gate.gd").contains("CharacterScreenC")
			and FileAccess.get_file_as_string("res://scripts/mp/archive_gate.gd").contains("func open_character"))


# --- hulpjes --------------------------------------------------------------------------------------

func _label_texts(scr) -> Array:
	var out: Array = []
	_collect_labels(scr.content, out)
	return out


func _collect_labels(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is Label:
			out.append((ch as Label).text)
		_collect_labels(ch, out)


func _char(class_id: String, level: int) -> MpCharacter:
	return MpCharacterC.from_slot({"uid": UID, "class": class_id, "level": level})


func _screen(class_id: String):
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": class_id}
	add_child(scr)
	for _i in 3:
		await get_tree().process_frame
	return scr


func _free(scr) -> void:
	if is_instance_valid(scr):
		scr.get_parent().remove_child(scr)
		scr.free()


func _row_eq(lob: LanLobby) -> Array:
	var st: Variant = lob.host_party_row().get("stat", {})
	return ((st as Dictionary).get("eq", []) as Array) if st is Dictionary else []


func _mp_gate():
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	for _i in 3:
		await get_tree().process_frame
	return gate


func _stub_lobby(as_host: bool) -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = as_host
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": UID, "name": "Host", "class": "warrior",
		"wire_controller": "local", "caps": ["colo"], "stat": {"lv": 9, "eq": []}}])
	add_child(lob)
	return lob


func _free_gate(gate, lob: LanLobby) -> void:
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()


func _write(uid: String, level: int, gold: int, bag: Dictionary, equip: Variant, exp_total: int = 0) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var rec := MpProgressC.empty_record()
	rec["level"] = level
	rec["exp"] = exp_total
	rec["gold"] = gold
	rec["bag"] = bag.duplicate()
	if equip is Dictionary:
		rec["equip"] = (equip as Dictionary).duplicate()
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": {uid: rec}}))
	f.close()


func _backup_progress() -> void:
	_progress_had = FileAccess.file_exists(PROGRESS)
	_progress_backup = FileAccess.get_file_as_string(PROGRESS) if _progress_had else ""


func _restore_progress() -> void:
	if _progress_had:
		var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
		f.store_string(_progress_backup)
		f.close()
	elif FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	check("voortgang hersteld zoals voor de suite", FileAccess.file_exists(PROGRESS) == _progress_had
			and (not _progress_had or FileAccess.get_file_as_string(PROGRESS) == _progress_backup))

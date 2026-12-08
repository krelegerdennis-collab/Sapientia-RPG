extends Node
## MP-split fase 8: MP-personagescherm via de Menu-knop in de Archive Gate (stats, uitrusten T1 <-> T2-T5, tas <= 20 soorten, ART-frames).
## Runner-only (ART-SPEC assets/ui/mp_char/, 384x216):
##   godot --path . -- --mpcharscreentest [--shots=<map>]
## Dekt: Menu-knop (verborgen zonder lobby/personage, opent het scherm, geen bord, geen tweede scherm, merchant en panelen dicht,
## lopen stil, touch geclaimd, sluit met de lobby) + de menu-actie; de getoonde stats = P2/P3-tabel + gear uit de JSON-bestanden
## (onafhankelijk geparsed) voor alle klassen; uitrusten T1 <-> T2-T5 (alleen eigen stukken, andere klasse/level/volle tas/
## opslagfout geweigerd), opslag in MpProgress, stat-sleutel en host-roster; tas 0/3/20 soorten; tikmaten (Back/Equip >= 48x26, slots/cellen >= TOUCH_MIN); geen story-namen; schild uit voor niet-krijgers; ART-pngs laden; passen in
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
const GameDataC := preload("res://scripts/data/game_data.gd")
const MenuColors := preload("res://scripts/ui/menu_colors.gd")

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
	_art_and_names()
	await _stats_all_classes()
	await _story_names()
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
			and SheetC.bag_text(MpCharacterC.new()) == "Bag 0/20")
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
			if scr.gold_label.text != "123g" or scr.stat_values["level"].text != str(lv) \
					or scr.class_label.text != "%s  Lv %d" % [str(MpClassDataC.UI_CLASS[cls]), lv]:
				all_ok = false
				bad = "%s lv%d header/gold/level" % [cls, lv]
			_free(scr)
	if not all_ok:
		print("INFO  " + bad)
	check("stats: HP/MP/ATK/DEF/MAG/MDEF/AGI = statgroei.json + gear uit de JSON, 5 klassen x lv 1/9/30; gold, level en klasse in de header", all_ok)
	_write(UID, 9, 0, {}, null, 15 * 8 * 8)
	var scr2 = await _screen("warrior")
	check("stats lv 9: EXP '960/1215', ATK is het huidige totaal (getal, zonder haakjes), level 9; geen preview-delta zolang een gedragen vak is gekozen",
			scr2.stat_values["exp"].text == "960/1215" and scr2.stat_values["atk"].text.is_valid_int() and scr2.stat_values["level"].text == "9"
			and not (scr2.stat_deltas["atk"] as Control).visible)
	check("stats: negen rijen (Level, EXP, HP, MP, ATK, DEF, MAG, MDEF, AGI), geen SPD", scr2.stat_values.size() == 9
			and ScreenC.STAT_ROWS.map(func(r): return str(r[1])) == ["Level", "EXP", "HP", "MP", "ATK", "DEF", "MAG", "MDEF", "AGI"])
	_write(UID, 30, 0, {}, null, 99999)
	var scr3 = await _screen("warrior")
	check("stats lv 30: EXP MAX", scr3.stat_values["exp"].text == "MAX")
	_free(scr3)
	_free(scr2)


func _shown_stats(scr) -> Dictionary:
	var out := {}
	for k in ["max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]:
		var l := scr.stat_values[k] as Label
		out[k] = int(l.text.split(" ")[0])
	return out


func _delta_of(scr, key: String) -> int:
	var box: Control = scr.stat_deltas[key]
	if not box.visible:
		return 0
	var n := int((box.get_node("Text") as Label).text)
	var plus := (box.get_node("Sign/V") as ColorRect).visible
	return n if plus else -n


func _art_and_names() -> void:
	var loaded := ScreenC.ART_FILES.all(func(n): return ResourceLoader.exists(ScreenC.ART % n) and ScreenC.art(n) != null)
	check("art: alle zeven ART-bestanden (assets/ui/mp_char/) laden", loaded and ScreenC.ART_FILES.size() == 7)
	var sizes_ok: bool = ScreenC.art("charscreen_panel").get_size() == Vector2(16, 16) and ScreenC.art("charscreen_section").get_size() == Vector2(12, 12) \
			and ScreenC.art("bag_cell").get_size() == Vector2(78, 26) and ["slot_weapon", "slot_helm", "slot_armor", "slot_shield"].all(
			func(n): return ScreenC.art(n).get_size() == Vector2(140, 28))
	check("art: maten volgens de SPEC (paneel 16x16, sectie 12x12, slots 140x28 = 5 frames, tascel 78x26 = 3 frames)", sizes_ok)


func _story_names() -> void:
	_write(UID, 14, 800, {}, null)
	var scr = await _screen("warrior")
	var story: Array[String] = []
	for h in GameDataC.HEROES:
		story.append(str((h as Dictionary).get("name", "")))
	check("MP-naam in de header (geen story-naam, D1): de naam is die van het personage", scr.name_label.text == "Hero" and not story.has(scr.name_label.text)
			and not story.any(func(n): return n != "" and scr.class_label.text.contains(n)))
	_free(scr)
	var scr2 = ScreenC.new()
	scr2.slot = {"uid": UID, "name": "", "class": "mage"}
	add_child(scr2)
	for _i in 3:
		await get_tree().process_frame
	check("zonder naam: klassenaam als terugval, nooit een story-naam", scr2.name_label.text == "Mage" and not story.has(scr2.name_label.text))
	_free(scr2)


# --- scherm: uitrusten ----------------------------------------------------------------------------

func _gear_equip() -> void:
	_write(UID, 30, 0, {SWORD2: 1, SWORD3: 1, SWORD5: 1, "mp_mage_wapen_t2": 1}, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	scr.saved.connect(func(_u: String) -> void: _saved_count += 1)
	check("start: weapon-slot gekozen (selected-frame), helm/armor/shield gevuld (filled)", _slot_frame(scr, "wapen") == ScreenC.FR_SELECTED
			and _slot_frame(scr, "helm") == ScreenC.FR_FILLED and _slot_frame(scr, "harnas") == ScreenC.FR_FILLED and _slot_frame(scr, "schild") == ScreenC.FR_FILLED)
	check("gear: gedragen T1 in het wapenslot; Equip uit (al uitgerust), detailbalk toont het stuk",
			scr.slot_buttons["wapen"].get_meta("id") == SWORD1 and scr.equip_button.disabled and scr.detail_name.text == "Recruit Sword"
			and scr.detail_stats.text.contains("T1") and scr.detail_stats.text.contains("ATK 5") and scr.message_text() == "Already equipped.")
	check("bag: eigen T2/T3/T5 + het ander-klasse stuk als cellen (gear op tier, dan id), geen T4 (niet in bezit)",
			scr.cell_of(SWORD2) != null and scr.cell_of(SWORD3) != null and scr.cell_of(SWORD5) != null and scr.cell_of(SWORD4) == null
			and scr.cell_of("mp_mage_wapen_t2") != null and scr.cell_buttons[1].get_meta("id") == SWORD2 and scr.cell_buttons[0].get_meta("id") == "mp_mage_wapen_t2")
	scr.cell_of(SWORD2).emit_signal("pressed")
	check("tas-cel kiezen: detailbalk vergelijkt (T2 Weapon ATK 20, equipped: ATK 5), Equip aan, cel in selected-frame",
			scr.detail_name.text == "Gate Sword" and scr.detail_stats.text.contains("ATK 20") and scr.detail_stats.text.contains("(equipped: ATK 5)")
			and not scr.equip_button.disabled and scr.message_text() == ScreenC.HINT_EQUIP and scr.cell_of(SWORD2).get_meta("frame") == ScreenC.CELL_SELECTED)
	var d2: Dictionary = SheetC.slot_delta(scr.c, SWORD2)
	var want2 := int(Rules.item(SWORD2).get("atk", 0)) - int(Rules.item(SWORD1).get("atk", 0))
	check("preview-delta T2 vs T1: alleen ATK, en wel selected.atk - equipped.atk uit de JSON (geen eigen getallen)",
			d2 == {"atk": want2} and want2 != 0 and _delta_of(scr, "atk") == want2 and not (scr.stat_deltas["def"] as Control).visible
			and not (scr.stat_deltas["mdef"] as Control).visible and not (scr.stat_deltas["mag"] as Control).visible
			and not (scr.stat_deltas["agi"] as Control).visible)
	scr.cell_of(SWORD3).emit_signal("pressed")
	var want3 := int(Rules.item(SWORD3).get("atk", 0)) - int(Rules.item(SWORD1).get("atk", 0))
	check("preview-delta T3 (Rune Sword) vs T1: ATK = item-T3 - item-T1 uit de JSON, DEF/MDEF ongewijzigd (wapen heeft die stats niet)",
			SheetC.slot_delta(scr.c, SWORD3) == {"atk": want3} and _delta_of(scr, "atk") == want3
			and SheetC.delta_text(want3).begins_with("+") and not (scr.stat_deltas["def"] as Control).visible
			and not (scr.stat_deltas["mdef"] as Control).visible
			and (scr.stat_deltas["atk"].get_node("Text") as Label).get_theme_color("font_color") == MenuColors.BETTER)
	scr.cell_of(SWORD2).emit_signal("pressed")
	_saved_count = 0
	scr.equip_button.emit_signal("pressed")
	var rec: Dictionary = MpProgressC.record(UID)
	check("Equip T1 -> T2: uitgerust, T1 terug in de tas, melding, opgeslagen (MpProgress.equip), saved-signaal, wapenslot gekozen",
			scr.c.equip["wapen"] == SWORD2 and scr.c.bag.has(SWORD1) and not scr.c.bag.has(SWORD2) and scr.last_text == "Equipped Gate Sword."
			and (rec["equip"] as Dictionary)["wapen"] == SWORD2 and (rec["bag"] as Dictionary).has(SWORD1) and _saved_count == 1
			and scr.slot_buttons["wapen"].get_meta("id") == SWORD2 and _slot_frame(scr, "wapen") == ScreenC.FR_SELECTED and scr.equip_button.disabled)
	check("na het wisselen: T1 is een tas-cel, T2 niet meer", scr.cell_of(SWORD1) != null and scr.cell_of(SWORD2) == null)
	check("na uitrusten: preview-delta weg (gedragen vak is gekozen), ATK is het nieuwe totaal",
			not (scr.stat_deltas["atk"] as Control).visible and scr.stat_values["atk"].text.is_valid_int())
	scr.cell_of(SWORD1).emit_signal("pressed")
	var down := int(Rules.item(SWORD1).get("atk", 0)) - int(Rules.item(SWORD2).get("atk", 0))
	check("preview-delta T1 vs gedragen T2: negatief, WORSE-kleur, liggend minteken (geen plus-stengel)",
			_delta_of(scr, "atk") == down and down < 0 and SheetC.delta_text(down).begins_with("-")
			and (scr.stat_deltas["atk"].get_node("Text") as Label).get_theme_color("font_color") == MenuColors.WORSE
			and (scr.stat_deltas["atk"].get_node("Sign/H") as ColorRect).visible
			and not (scr.stat_deltas["atk"].get_node("Sign/V") as ColorRect).visible)
	scr.select_slot("wapen")
	var key: Array = MpCharacterC.from_slot(MpProgressC.with_progress({"uid": UID, "class": "warrior"})).stat_key()["eq"]
	check("stat-sleutel (wat host/gasten zien) bevat T2 en niet T1", key.has(SWORD2) and not key.has(SWORD1))
	check("stats na T2: ATK = basis lv 30 + T2 (20), uit de JSON", int(_shown_stats(scr)["atk"]) == int(_expected("warrior", 30, [SWORD2, HELM1, "mp_zwaar_harnas_t1", SHIELD1])["atk"]))
	_saved_count = 0
	scr.select_cell(scr.cell_buttons.find(scr.cell_of(SWORD1)))
	scr.press_equip()
	check("Equip T2 -> T1 kan weer (T2 terug in de tas)", scr.c.equip["wapen"] == SWORD1 and scr.c.bag.has(SWORD2) and _saved_count == 1
			and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == SWORD1)
	var chain_ok := true
	for t in [SWORD2, SWORD3, SWORD5]:
		scr.equip_item(t)
		chain_ok = chain_ok and scr.c.equip["wapen"] == t and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == t and scr.c.bag.has(SWORD1)
	check("T1 <-> elke bezeten T2-T5 (T2, T3, T5): uitgerust en bewaard, T1 blijft in de tas", chain_ok)
	_free(scr)
	var reopened = await _screen("warrior")
	check("persist: een nieuw scherm toont het uitgeruste T5-zwaard (herstart-veilig)", reopened.c.equip["wapen"] == SWORD5
			and int(_shown_stats(reopened)["atk"]) == int(_expected("warrior", 30, [SWORD5, HELM1, "mp_zwaar_harnas_t1", SHIELD1])["atk"]))
	_free(reopened)


func _slot_frame(scr, s: String) -> int:
	return int(scr.slot_buttons[s].get_meta("frame"))


func _gear_edge_cases() -> void:
	_write(UID, 9, 0, {SWORD2: 1, SWORD3: 1, "mp_mage_wapen_t2": 1}, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	var before := FileAccess.get_file_as_string(PROGRESS)
	var r: Dictionary = scr.equip_item(SWORD4)
	check("niet in bezit (T4): niet uit te rusten, melding, niets gewijzigd", not bool(r["ok"]) and scr.last_text == "You don't have that."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	r = scr.equip_item("mp_mage_wapen_t2")
	check("ander-klasse stuk in de tas: geweigerd (Not for your class)", not bool(r["ok"]) and scr.last_text == "Not for your class."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	scr.cell_of("mp_mage_wapen_t2").emit_signal("pressed")
	check("ander-klasse cel gekozen: Equip uit, hint 'Not for your class.'", scr.equip_button.disabled and scr.message_text() == "Not for your class.")
	scr.cell_of(SWORD3).emit_signal("pressed")
	check("T3 in de tas maar lv 9 (poort lv 14): Equip uit, hint 'Not at your level yet.'", scr.equip_button.disabled and scr.message_text() == "Not at your level yet.")
	r = scr.press_equip()
	check("press_equip bij een niet-uit-te-rusten cel doet niets bij de regels: geweigerd, niets gewijzigd", not bool(r["ok"]) and scr.last_text == "Not at your level yet."
			and scr.c.equip["wapen"] == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before)
	r = scr.equip_item("mp_zwaar_helm_t9")
	check("onbekend id: geweigerd", not bool(r["ok"]) and scr.c.equip["wapen"] == SWORD1)
	_free(scr)
	# volle tas: T2 (x2) uitrusten zou T1 als 21e soort terugleggen
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	_write(UID, 9, 0, bag, {"wapen": SWORD1})
	scr = await _screen("warrior")
	var full_before := FileAccess.get_file_as_string(PROGRESS)
	r = scr.equip_item(SWORD2)
	check("volle tas (20 soorten, T1 zou de 21e zijn): geweigerd (Your bag is full), niets gewijzigd", not bool(r["ok"]) and scr.last_text == "Your bag is full."
			and scr.c.bag_kinds() == 20 and FileAccess.get_file_as_string(PROGRESS) == full_before)
	_free(scr)
	# opslagfout: corrupt bestand -> melding, geheugen terug van schijf
	_write(UID, 9, 0, {SWORD2: 1}, {"wapen": SWORD1})
	scr = await _screen("warrior")
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string("{ kapot")
	f.close()
	var saved_before := _saved_count
	r = scr.equip_item(SWORD2)
	check("opslagfout (corrupt bestand): foutmelding, geen saved-signaal, personage terug van schijf (T1 weer uitgerust)",
			not bool(r["ok"]) and str(r["reason"]) == "save_failed" and scr.last_text == "Could not save. Try again."
			and _saved_count == saved_before and scr.c.equip["wapen"] != SWORD2)
	_free(scr)
	# klasse zonder schild: het schildslot blijft zichtbaar maar uit (stabiele opmaak)
	_write(UID, 9, 0, {"mp_mage_wapen_t2": 1}, null)
	scr = await _screen("mage")
	var shield: Button = scr.slot_buttons["schild"]
	check("Mage: schildslot zichtbaar maar uitgeschakeld (disabled-frame), niet te kiezen, geen focus", shield.visible and shield.disabled
			and _slot_frame(scr, "schild") == ScreenC.FR_DISABLED and shield.focus_mode == Control.FOCUS_NONE)
	shield.emit_signal("pressed")
	scr.select_slot("schild")
	check("Mage: schild kiezen doet niets (selectie blijft op het wapen)", str(scr.selected["slot"]) == "wapen")
	check("Mage: de andere drie slots zijn gewoon actief", ["wapen", "helm", "harnas"].all(func(s): return not scr.slot_buttons[s].disabled))
	scr.cell_of("mp_mage_wapen_t2").emit_signal("pressed")
	scr.equip_button.emit_signal("pressed")
	check("Mage: T2 uitgerust en opgeslagen", scr.c.equip["wapen"] == "mp_mage_wapen_t2"
			and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == "mp_mage_wapen_t2")
	_free(scr)
	var wscr = await _screen("warrior")
	check("Warrior: schildslot actief (niet disabled)", not wscr.slot_buttons["schild"].disabled and _slot_frame(wscr, "schild") != ScreenC.FR_DISABLED)
	_free(wscr)
	# leeg wapenslot: generiek zwaard-silhouet (frame 0/3 van slot_weapon) voor elke klasse
	var empties_ok := true
	for cls in CLASSES:
		_write(UID, 9, 0, {}, {"wapen": ""})
		var es = ScreenC.new()
		es.slot = {"uid": UID, "name": "E", "class": cls}
		es.c = MpCharacterC.from_slot({"uid": UID, "class": cls, "level": 9})
		es.c.equip["wapen"] = ""
		add_child(es)
		for _i in 3:
			await get_tree().process_frame
		var tex: AtlasTexture = (es.slot_buttons["wapen"].get_node("Frame") as TextureRect).texture
		empties_ok = empties_ok and tex.atlas == ScreenC.art("slot_weapon") and int(tex.region.position.x) == ScreenC.FR_SELECTED_EMPTY * ScreenC.SLOT \
				and es.detail_name.text == "Empty" and es.message_text() == ScreenC.HINT_EMPTY and es.equip_button.disabled
		_free(es)
	check("leeg wapenslot: voor elke klasse hetzelfde slot_weapon-silhouet (selected_empty), detailbalk 'Empty'", empties_ok)


# --- scherm: tas ----------------------------------------------------------------------------------

func _bag_tab() -> void:
	_write(UID, 9, 0, {}, null)
	var scr = await _screen("warrior")
	check("tas leeg: 'Bag 0/20', 20 lege cellen (empty-frame), geen focus", scr.bag_label.text == "Bag 0/20" and scr.cell_buttons.size() == 20
			and scr.cell_buttons.all(func(b): return int(b.get_meta("frame")) == ScreenC.CELL_EMPTY and b.disabled and b.focus_mode == Control.FOCUS_NONE))
	_free(scr)
	_write(UID, 9, 0, {SWORD2: 1, HELM2: 2, "potion_x": 5}, null)
	scr = await _screen("warrior")
	check("tas 3 soorten: 'Bag 3/20', cellen (gear op tier eerst), x2-badge bij aantal > 1, overige cellen leeg",
			scr.bag_label.text == "Bag 3/20" and scr.cell_buttons[0].get_meta("id") == SWORD2 and scr.cell_buttons[1].get_meta("id") == HELM2
			and scr.cell_buttons[2].get_meta("id") == "potion_x" and scr.cell_buttons[1].get_node("Badge").text == "x2"
			and scr.cell_buttons[0].get_node("Badge").text == "" and scr.cell_buttons[3].get_meta("frame") == ScreenC.CELL_EMPTY)
	scr.cell_of("potion_x").emit_signal("pressed")
	check("tas: een niet-gear stuk meldt 'Not equipment.' en Equip is uit", scr.message_text() == "Not equipment." and scr.equip_button.disabled
			and scr.c.bag.has("potion_x"))
	var many := {}
	for i in 22:
		many["kind_%02d" % i] = 1
	_free(scr)
	_write(UID, 9, 0, many, null)
	scr = await _screen("warrior")
	check("tas: opgeslagen 22 soorten wordt op 20 afgekapt; 20 gevulde cellen en 'Bag 20/20'", scr.c.bag_kinds() == 20 and scr.bag_label.text == "Bag 20/20"
			and scr.cell_buttons.all(func(b): return int(b.get_meta("frame")) != ScreenC.CELL_EMPTY))
	check("tas: een 21e soort is niet mogelijk (model)", not scr.c.bag_add("kind_extra", 1) and scr.c.bag_kinds() == 20)
	check("tas: raster 5 kolommen x 4 rijen, cellen op de SPEC-posities (oorsprong 226,51, pitch 28)", ScreenC.BAG_COLS * 4 == 20
			and scr.cell_buttons[0].position == Vector2(226, 51) and scr.cell_buttons[7].position == Vector2(226 + 2 * 28, 51 + 28) and scr.cell_buttons[19].position == Vector2(226 + 4 * 28, 51 + 3 * 28))
	_free(scr)


# --- touch en layout ------------------------------------------------------------------------------

func _touch_and_layout() -> void:
	var bag := {SWORD2: 1, SWORD3: 1, SWORD4: 1, SWORD5: 1}
	for i in 14:
		bag["kind_%02d" % i] = 3
	_write(UID, 30, 999, bag, {"wapen": SWORD1})
	UiTouch.insets_override = Vector4(10, 6, 12, 8)
	var scr = await _screen("warrior")
	var slots_ok: bool = SLOT_BTNS.all(func(s): return UiTouch.big_enough(Rect2(Vector2.ZERO, scr.slot_buttons[s].size)))
	var cells_ok: bool = scr.cell_buttons.all(func(b): return UiTouch.big_enough(Rect2(Vector2.ZERO, b.size)))
	check("touch: slots 28x28 en tascellen 26x26 zijn >= TOUCH_MIN (25); de hele rechthoek is het raakvlak", slots_ok and cells_ok
			and scr.slot_buttons["wapen"].size == Vector2(28, 28) and scr.cell_buttons[0].size == Vector2(26, 26))
	var scale_ok := 26.0 * (720.0 / 216.0) >= 78.0 and 26.0 * 3.0 >= 78.0
	check("touch: een tascel (26 eenheden) is bij schaal 3 (1152x648) 78 px en op 1280x720 87 px (>= 48 dp op een 411 dp-telefoon: 26 x 1,9 = 49 dp)", scale_ok
			and 26.0 * (411.0 / 216.0) >= 48.0)
	check("touch: Back en Equip zijn echte knoppen van minstens 48x26", scr.back_button is Button and scr.back_button.size.x >= 48.0 and scr.back_button.size.y >= 26.0
			and scr.equip_button is Button and scr.equip_button.size.x >= 48.0 and scr.equip_button.size.y >= 26.0
			and scr.back_button.custom_minimum_size.x >= 48.0 and scr.equip_button.custom_minimum_size.y >= 26.0)
	check("Back heeft zichtbare knopstijl (niet alleen tekst): zelfde section-kader + gouden lijnen als Equip, minstens 48x26, zichtbaar",
			scr.back_frame is NinePatchRect and scr.equip_frame is NinePatchRect
			and scr.back_frame.texture == ScreenC.art("charscreen_section") and scr.equip_frame.texture == ScreenC.art("charscreen_section")
			and scr.back_frame.visible and scr.back_frame.size.x >= 48.0 and scr.back_frame.size.y >= 26.0
			and scr.back_frame.size == scr.back_button.size and scr.back_frame.position == scr.back_button.position
			and scr.back_frame.get_child_count() >= 2
			and scr.back_frame.get_child(0) is ColorRect and (scr.back_frame.get_child(0) as ColorRect).size.y == 1.0
			and scr.equip_frame.get_child_count() >= 2)
	check("opmaak volgens de SPEC: slots op 145,56 / 179,56 / 145,108 / 179,108; Back 322,9; Equip 318,174",
			scr.slot_buttons["wapen"].position == Vector2(145, 56) and scr.slot_buttons["helm"].position == Vector2(179, 56)
			and scr.slot_buttons["harnas"].position == Vector2(145, 108) and scr.slot_buttons["schild"].position == Vector2(179, 108)
			and scr.back_button.position == Vector2(322, 9) and scr.equip_button.position == Vector2(318, 174))
	var safe := Rect2(10, 6, 384 - 22, 216 - 14)
	var inside := true
	for b in _interactive(scr):
		inside = inside and safe.grow(0.01).encloses(b.get_global_rect())
	check("veilig gebied (inset 10/6/12/8): elke knop ligt binnen het veilige gebied", inside)
	var edge := _stat_value_right(scr)
	check("stats: alle negen waarden delen dezelfde rechterrand (vaste kolom, zonder preview)", edge == ScreenC.STAT_VALUE_RIGHT)
	scr.cell_of(SWORD3).emit_signal("pressed")
	check("stats: dezelfde rechterrand met preview-delta (waarden schuiven niet als +27 verschijnt)",
			_stat_value_right(scr) == edge and (scr.stat_deltas["atk"] as Control).visible
			and (scr.stat_deltas["atk"] as Control).position.x >= edge)
	scr.select_slot("wapen")
	check("stats: rechterrand blijft gelijk als de preview weer verdwijnt", _stat_value_right(scr) == edge)
	scr.back_button.emit_signal("pressed")
	await get_tree().process_frame
	check("Back is een knop: sluit het scherm", not is_instance_valid(scr))
	UiTouch.insets_override = null
	for stage in [["landscape 1280x720", Vector2i(1280, 720), LANDSCAPE, "landscape"], ["portrait 720x1280", Vector2i(720, 1280), PORTRAIT, "portrait"]]:
		var res: Dictionary = await _layout_check(str(stage[0]), stage[1], stage[2], str(stage[3]))
		check("layout %s: panel, knoppen, slots, cellen en detailbalk binnen het scherm, geen overlap tussen de vakken" % str(stage[0]), bool(res["ok"]))
		if not bool(res["ok"]):
			print("INFO  " + str(res["why"]))


const SLOT_BTNS: Array[String] = ["wapen", "helm", "harnas", "schild"]

func _stat_value_right(scr) -> float:
	var edges: Array = []
	for k in ["level", "exp", "max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]:
		var l: Label = scr.stat_values[k]
		edges.append(l.position.x + l.size.x)
	if edges.is_empty() or not edges.all(func(x): return is_equal_approx(float(x), float(edges[0]))):
		return -1.0
	return float(edges[0])




func _interactive(scr) -> Array:
	var out: Array = [scr.back_button, scr.equip_button]
	for s in SLOT_BTNS:
		out.append(scr.slot_buttons[s])
	out.append_array(scr.cell_buttons)
	return out


func _layout_check(label: String, px: Vector2i, logical: Vector2i, tag: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = px
	vp.size_2d_override = logical
	vp.size_2d_override_stretch = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var bag := {SWORD2: 1, SWORD3: 1, SWORD4: 2, SWORD5: 1, HELM2: 1, "mp_zwaar_harnas_t2": 1}
	bag["mp_zwaar_schild_t2"] = 3
	bag["mp_zwaar_helm_t3"] = 3
	bag["mp_zwaar_harnas_t3"] = 3
	_write(UID, 30, 800, bag, {"wapen": SWORD1})
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": "warrior"}
	vp.add_child(scr)
	for _i in 5:
		await get_tree().process_frame
	scr.cell_of(SWORD3).emit_signal("pressed")
	for _i in 3:
		await get_tree().process_frame
	var view := Rect2(Vector2.ZERO, Vector2(logical))
	var st: Rect2 = scr.stage.get_global_rect()
	var why := ""
	if st.size != Vector2(384, 216):
		why = "%s stage %s is niet 384x216" % [label, str(st)]
	elif not view.grow(0.5).encloses(st):
		why = "%s stage %s buiten %s" % [label, str(st), str(view)]
	elif st.position != st.position.floor():
		why = "%s stage niet op hele pixels: %s" % [label, str(st.position)]
	if why == "":
		for b in _interactive(scr):
			if not st.grow(0.5).encloses((b as Control).get_global_rect()):
				why = "%s knop %s buiten de stage" % [label, str(b.name)]
	if why == "":
		var rects: Array = []
		for k in ScreenC.SECTIONS:
			rects.append(ScreenC.SECTIONS[k])
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				if (rects[i] as Rect2).intersects(rects[j]):
					why = "%s secties overlappen" % label
		for s in SLOT_BTNS:
			if not (ScreenC.SECTIONS["gear"] as Rect2).encloses(Rect2(scr.slot_buttons[s].position, scr.slot_buttons[s].size)):
				why = "%s slot %s buiten de Gear-sectie" % [label, s]
		for b in scr.cell_buttons:
			if not (ScreenC.SECTIONS["bag"] as Rect2).encloses(Rect2(b.position, b.size)):
				why = "%s cel buiten de Bag-sectie" % label
		for s in ["detail_name", "detail_stats"]:
			var l: Label = scr.get(s)
			if l.position.x + l.size.x > ScreenC.EQUIP_RECT.position.x:
				why = "%s detailtekst raakt de Equip-knop" % label
		var ids: Array = scr.stat_values.values()
		for l in ids:
			if (l as Label).position.x + (l as Label).size.x > (ScreenC.SECTIONS["stats"] as Rect2).end.x:
				why = "%s statwaarde buiten de Stats-sectie" % label
		for b in scr.stat_deltas.values():
			if (b as Control).visible and not (ScreenC.SECTIONS["stats"] as Rect2).encloses((b as Control).get_rect()):
				why = "%s preview-delta buiten de Stats-sectie" % label
	await _shot_vp(vp, "charscreen_%s" % tag)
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

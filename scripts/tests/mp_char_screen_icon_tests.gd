extends Node
## MP-split fase 8b: ART-charscreen2-iconen op het personagescherm (stat-iconen, wapen-silhouet per klasse,
## verbruiksiconen, menu-icoon). Runner-only:
##   godot --path . -- --mpcharscreeniconstest [--shots=<map>]
## De bestaande suite --mpcharscreentest blijft onaangeroerd. Zie docs/mp_split/PHASE8B.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const UID := "d8c00001"
const LANDSCAPE := Vector2i(384, 216)
const PORTRAIT := Vector2i(384, 683)
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]

var failures := 0
var passes := 0
var _progress_backup := ""
var _progress_had := false
var _shots := ""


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
	print("=== mp_char_screen_icon_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	_backup_progress()
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	_art_loads()
	await _stat_icons_and_labels()
	await _exp_not_clipped()
	await _weapon_sils()
	await _unknown_class_empty_weapon()
	await _consumable_icons()
	await _menu_icon()
	await _shots_layout()
	_restore_progress()
	if GameState.in_mp():
		GameState.exit_mp()
	UiTouch.insets_override = null
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


func _art_loads() -> void:
	check("ART_FILES blijft 7 (bestaande suite)", ScreenC.ART_FILES.size() == 7)
	var extra_ok := ScreenC.ART_FILES_EXTRA.size() == 16 and ScreenC.ART_FILES_EXTRA.all(
			func(n): return ResourceLoader.exists(ScreenC.ART % n) and ScreenC.art(n) != null)
	check("art: alle 16 charscreen2-bestanden laden", extra_ok)
	var sizes_ok := ScreenC.art("menu_icon_character").get_size() == Vector2(16, 16) \
			and ScreenC.art("slot_blank").get_size() == Vector2(84, 28)
	for n in ["stat_level", "stat_exp", "stat_hp", "stat_mp", "stat_atk", "stat_def", "stat_mag", "stat_mdef", "stat_agi"]:
		sizes_ok = sizes_ok and ScreenC.art(n).get_size() == Vector2(16, 16)
	for n in ["sil_weapon_warrior", "sil_weapon_archer", "sil_weapon_mage", "sil_weapon_priest", "sil_weapon_psytech"]:
		sizes_ok = sizes_ok and ScreenC.art(n).get_size() == Vector2(48, 16)
	check("art: maten volgens de SPEC (menu/stat 16x16, sil 48x16 = 3 frames, slot_blank 84x28 = 3 frames)", sizes_ok)


func _stat_icons_and_labels() -> void:
	_write(UID, 9, 0, {}, null, 960)
	var scr = await _screen("warrior")
	var pos_ok := true
	var i := 0
	for row in ScreenC.STAT_ROWS:
		var key := str(row[0])
		var y := ScreenC.STAT_ORIGIN.y + float(i) * ScreenC.STAT_PITCH
		var ic: TextureRect = scr.stat_icons[key]
		var lab: Label = scr.stat_labels[key]
		pos_ok = pos_ok and ic.position == Vector2(ScreenC.STAT_ICON_X, y - 2.0) and ic.size == Vector2(16, 16) \
				and ic.texture == ScreenC.art(str(ScreenC.STAT_ICON[key])) and lab.position.x == ScreenC.STAT_LABEL_X
		i += 1
	check("stat-iconen op (17, row_y-2) en labels op x=33, voor alle 9 rijen, met het juiste ART-bestand",
			pos_ok and scr.stat_icons.size() == 9 and ScreenC.STAT_LABEL_X == 33.0 and ScreenC.STAT_ICON_X == 17.0)
	_free(scr)


func _exp_not_clipped() -> void:
	# Langste echte EXP-tekst (geen eigen getallen): lv 29, cap-1, "current / exp_for_level(30)".
	var nxt := GameDataC.exp_for_level(30)
	var cur := nxt - 1
	_write(UID, 29, 0, {}, null, cur)
	var scr = await _screen("warrior")
	var lab: Label = scr.stat_values["exp"]
	var want := "%d/%d" % [cur, nxt]
	var font := lab.get_theme_font("font")
	var wide := font.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lab.get_theme_font_size("font_size")).x
	check("EXP-waarde niet afgesneden (7px, past in de waardekolom, tekst is de echte curve)",
			lab.text == want and lab.get_theme_font_size("font_size") == 7 and wide <= lab.size.x + 0.01
			and not (scr.stat_labels["exp"].position.x + _text_w(scr.stat_labels["exp"]) > lab.position.x + lab.size.x - wide + 0.5))
	_free(scr)


func _text_w(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func _weapon_sils() -> void:
	var all_ok := true
	var why := ""
	for cls in CLASSES:
		_write(UID, 9, 0, {}, {"wapen": ""})
		var scr = ScreenC.new()
		scr.slot = {"uid": UID, "name": "E", "class": cls}
		scr.c = MpCharacterC.from_slot({"uid": UID, "class": cls, "level": 9})
		scr.c.equip["wapen"] = ""
		add_child(scr)
		for _i in 3:
			await get_tree().process_frame
		var b: Button = scr.slot_buttons["wapen"]
		var fr: TextureRect = b.get_node("Frame")
		var blank: TextureRect = b.get_node("Blank")
		var sil: TextureRect = b.get_node("Sil")
		var tex: AtlasTexture = fr.texture
		# Bestaande suite eist Frame.atlas == slot_weapon + FR_SELECTED_EMPTY; die blijft gezet.
		if tex.atlas != ScreenC.art("slot_weapon") or int(tex.region.position.x) != ScreenC.FR_SELECTED_EMPTY * ScreenC.SLOT:
			all_ok = false
			why = "%s Frame is niet meer slot_weapon/selected_empty" % cls
		if not blank.visible or not sil.visible or fr.visible:
			all_ok = false
			why = "%s overlay niet zichtbaar" % cls
		var bt: AtlasTexture = blank.texture
		var st: AtlasTexture = sil.texture
		if bt.atlas != ScreenC.art("slot_blank") or int(bt.region.position.x) != 1 * ScreenC.SLOT \
				or st.atlas != ScreenC.art("sil_weapon_%s" % cls) or int(st.region.position.x) != 16 \
				or sil.position != ScreenC.SIL_POS:
			all_ok = false
			why = "%s blank/sil frame of positie" % cls
		_free(scr)
	check("leeg wapenslot: sil_weapon_<klasse> als overlay op (6,6) boven slot_blank (selected_empty), per klasse", all_ok)
	if not all_ok:
		print("INFO  " + why)
	# gevuld: sil verdwijnt
	_write(UID, 9, 0, {}, {"wapen": SWORD1})
	var filled = await _screen("warrior")
	var fb: Button = filled.slot_buttons["wapen"]
	check("gevuld wapenslot: silhouet en blank uit, Frame (slot_weapon) zichtbaar",
			fb.get_node("Frame").visible and not fb.get_node("Blank").visible and not fb.get_node("Sil").visible
			and (fb.get_node("Frame") as TextureRect).texture.atlas == ScreenC.art("slot_weapon"))
	_free(filled)
	# andere klassen, gevuld, geen sil
	_write(UID, 9, 0, {}, {"wapen": "mp_mage_wapen_t1"})
	var mage = await _screen("mage")
	check("Mage met wapen: geen silhouet", not mage.slot_buttons["wapen"].get_node("Sil").visible)
	_free(mage)


func _unknown_class_empty_weapon() -> void:
	# Geen sil_weapon_<klasse> (onbekende klasse): overlay uit, Frame blijft zichtbaar.
	_write(UID, 9, 0, {}, {"wapen": ""})
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "E", "class": "monk"}
	scr.c = MpCharacterC.from_slot({"uid": UID, "class": "monk", "level": 9})
	# from_slot zet een onbekende klasse op ""; we zetten 'monk' zodat sil_weapon_monk wordt gezocht.
	scr.c.class_id = "monk"
	scr.c.equip["wapen"] = ""
	add_child(scr)
	for _i in 3:
		await get_tree().process_frame
	var b: Button = scr.slot_buttons["wapen"]
	var fr: TextureRect = b.get_node("Frame")
	var tex: AtlasTexture = fr.texture
	check("leeg wapenslot, onbekende klasse: geen sil_weapon_monk, overlay uit, Frame zichtbaar (slot_weapon)",
			ScreenC.art("sil_weapon_monk") == null
			and fr.visible and not b.get_node("Blank").visible and not b.get_node("Sil").visible
			and tex.atlas == ScreenC.art("slot_weapon"))
	_free(scr)


func _consumable_icons() -> void:
	var bag := {}
	for id in ScreenC.CONSUMABLE_IDS:
		bag[id] = 1
	bag[SWORD2] = 1
	_write(UID, 9, 0, bag, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	var all_ok := true
	var why := ""
	check("7 verbruiks-ids en alle 7 bestanden bestaan", ScreenC.CONSUMABLE_IDS.size() == 7
			and ScreenC.CONSUMABLE_IDS.all(func(id): return ResourceLoader.exists(ScreenC.ITEM16 % id)))
	for id in ScreenC.CONSUMABLE_IDS:
		var cell: Button = scr.cell_of(id)
		if cell == null or (cell.get_node("Icon") as TextureRect).texture == null:
			all_ok = false
			why = "cel of icoon ontbreekt voor %s" % id
			continue
		var tex: Texture2D = (cell.get_node("Icon") as TextureRect).texture
		var want := ScreenC.bag_tex16(id, "", false)
		if tex != want or want == null:
			all_ok = false
			why = "verkeerde texture voor %s" % id
	check("tas: icoon van alle 7 verbruiksitems uit assets/ui/icons/items/icons16/<id>.png", all_ok)
	if not all_ok:
		print("INFO  " + why)
	# gear blijft Icons.tex16; onbekend id blijft zonder icoon
	check("tas: gear nog via Icons.tex16 (T2-zwaard heeft een icoon)",
			scr.cell_of(SWORD2) != null and (scr.cell_of(SWORD2).get_node("Icon") as TextureRect).texture != null)
	scr.c.bag_add("kind_unknown", 1)
	scr._refresh()
	check("tas: onbekend id zonder icoon (geen bestaande 16px)",
			scr.cell_of("kind_unknown") != null and (scr.cell_of("kind_unknown").get_node("Icon") as TextureRect).texture == null)
	var names_ok := true
	var once_ok := true
	why = ""
	for id in ScreenC.CONSUMABLE_IDS:
		var cell: Button = scr.cell_of(id)
		cell.emit_signal("pressed")
		var want := str((GameDataC.ITEMS[id] as Dictionary).get("name", ""))
		var blob := "%s\n%s\n%s" % [scr.detail_name.text, scr.detail_stats.text, scr.message_text()]
		if scr.detail_name.text != want or want == "" or scr.detail_name.text == id or blob.contains(id):
			names_ok = false
			why = "naam/id in de balk voor %s: '%s'" % [id, blob.replace("\n", " | ")]
		if scr.message_text() != "Not equipment." or scr.detail_stats.text == "Not equipment." \
				or scr.detail_stats.text == "Not equipment" or blob.count("Not equipment") != 1 or scr.detail_stats.text == "":
			once_ok = false
			why = "tweede regel/hint voor %s: '%s'" % [id, blob.replace("\n", " | ")]
		var desc := str((GameDataC.ITEMS[id] as Dictionary).get("desc", "")).strip_edges()
		if desc != "" and scr.detail_stats.text != desc:
			once_ok = false
			why = "desc mismatch %s" % id
		if desc == "" and not scr.detail_stats.text.begins_with("Consumable"):
			once_ok = false
			why = "geen Consumable-regel voor %s" % id
	check("detailbalk: alle 7 verbruiksitems tonen de Engelse naam uit GameData.ITEMS, geen ruwe id", names_ok)
	check("detailbalk: zinvolle tweede regel (desc of Consumable); 'Not equipment.' alleen als hint, niet dubbel", once_ok)
	if not names_ok or not once_ok:
		print("INFO  " + why)
	# kruid heeft geen desc: tweede regel is "Consumable" + effect, enkele spatie.
	var kruid_cell: Button = scr.cell_of("kruid")
	if kruid_cell != null:
		kruid_cell.emit_signal("pressed")
	check("kruid: tweede regel is 'Consumable HP 25' (enkele spatie)",
			kruid_cell != null and scr.detail_stats.text == "Consumable HP 25")
	# potion_x staat niet in GameData.ITEMS: titel is exact "Unknown item".
	scr.c.bag_add("potion_x", 1)
	scr._refresh()
	var px: Button = scr.cell_of("potion_x")
	if px != null:
		px.emit_signal("pressed")
	check("tas: potion_x toont 'Unknown item' als titel",
			px != null and scr.detail_name.text == "Unknown item")
	_free(scr)


func _menu_icon() -> void:
	_write(UID, 9, 0, {}, null)
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	var lob: LanLobby = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": UID, "name": "Host", "class": "warrior",
		"wire_controller": "local", "caps": ["colo"], "stat": {"lv": 9, "eq": []}}])
	add_child(lob)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	for _i in 4:
		await get_tree().process_frame
	var btn: Button = gate.menu_button()
	var ic: TextureRect = btn.get_node_or_null("MenuIcon")
	check("Menu-knop: icoon menu_icon_character op (3,4) 16x16, tekst blijft Menu, maat 44x25",
			btn != null and btn.text.strip_edges().contains("Menu") and btn.custom_minimum_size.x >= 44.0
			and ic != null and ic.texture == ScreenC.art("menu_icon_character") and ic.position == Vector2(3, 4)
			and ic.size == Vector2(16, 16) and ic.visible)
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()


func _shots_layout() -> void:
	var bag := {SWORD2: 1}
	for id in ScreenC.CONSUMABLE_IDS:
		bag[id] = 2 if id == "kruid" or id == "drankje" else 1
	_write(UID, 14, 800, bag, {"wapen": ""}, GameDataC.exp_for_level(14))
	for stage in [["landscape", Vector2i(1280, 720), LANDSCAPE], ["portrait", Vector2i(720, 1280), PORTRAIT]]:
		var vp := SubViewport.new()
		vp.size = stage[1]
		vp.size_2d_override = stage[2]
		vp.size_2d_override_stretch = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var scr = ScreenC.new()
		scr.slot = {"uid": UID, "name": "Hero", "class": "archer"}
		vp.add_child(scr)
		for _i in 5:
			await get_tree().process_frame
		if scr.cell_of("drankje") != null:
			scr.cell_of("drankje").emit_signal("pressed")
		for _i in 3:
			await get_tree().process_frame
		if _shots != "":
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			if img != null:
				img.save_png(_shots.path_join("charscreen_%s.png" % str(stage[0])))
			if str(stage[0]) == "landscape":
				# load_character/wire_equip vult een leeg vak met het startwapen; in het geheugen leegzetten, zoals _weapon_sils.
				scr.c.equip["wapen"] = ""
				scr._refresh()
				scr.select_slot("wapen")
				for _j in 2:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var img2 := vp.get_texture().get_image()
				if img2 != null:
					img2.save_png(_shots.path_join("charscreen_empty_weapon.png"))
		vp.queue_free()
		await get_tree().process_frame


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

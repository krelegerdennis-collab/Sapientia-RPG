extends Node
## MP-split fase 8c: unequip naar een leeg vak + Archive Gate HUD (Ready/Start/Leave >= TOUCH_MIN).
## Runner-only: godot --path . -- --mpcharscreentouchtest [--shots=<map>]
## Bestaande suites (mp_char_screen_tests.gd, mp_char_screen_icon_tests.gd) blijven onaangeroerd.
## Zie docs/mp_split/PHASE8C.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const UID := "d8c00001"
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const HELM1 := "mp_zwaar_helm_t1"
const HELM2 := "mp_zwaar_helm_t2"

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
	print("=== mp_char_screen_touch_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	_backup_progress()
	_atlas_null()
	await _unequip_rules_and_screen()
	await _bag_room()
	await _persist_empty()
	await _existing_worn_contract()
	await _hud_touch()
	await _shots_layout()
	_restore_progress()
	if GameState.in_mp():
		GameState.exit_mp()
	UiTouch.insets_override = null
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)



func _atlas_null() -> void:
	check("_atlas: ontbrekende art geeft null in plaats van een AtlasTexture zonder atlas",
			ScreenC._atlas("no_such_sheet_8c", 28, 0) == null)
	var ok := ScreenC._atlas("slot_weapon", ScreenC.SLOT, 0)
	check("_atlas: bestaande art levert een AtlasTexture met het juiste atlas",
			ok != null and ok.atlas == ScreenC.art("slot_weapon") and ok.region.size.x == ScreenC.SLOT)


func _unequip_rules_and_screen() -> void:
	_write(UID, 9, 400, {SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	check("Unequip-knop bestaat (48x26, links van Equip) en is aan bij een gedragen stuk",
			scr.unequip_button != null and scr.unequip_button.size == Vector2(48, 26)
			and scr.unequip_button.position == Vector2(268, 174) and not scr.unequip_button.disabled
			and scr.equip_button.disabled and scr.equip_button.position == Vector2(318, 174))
	check("gedragen stuk: hint blijft 'Already equipped.' (bestaande suite)", scr.message_text() == "Already equipped.")
	var gold: int = scr.c.gold
	var r: Dictionary = scr.press_unequip()
	check("T1-startwapen mag uit (geen verkoop, geen goud): ok, vak leeg, T1 in de tas",
			bool(r["ok"]) and str(scr.c.equip["wapen"]) == "" and scr.c.bag.has(SWORD1)
			and scr.c.gold == gold and gold == 400)
	check("na unequip: vak Empty, Equip en Unequip uit, bericht Unequipped + Engelse naam",
			scr.detail_name.text == "Empty" and scr.equip_button.disabled and scr.unequip_button.disabled
			and scr.last_text == "Unequipped Recruit Sword.")
	check("geen ruwe id in de unequip-tekst", not scr.last_text.contains(SWORD1))
	_free(scr)


func _bag_room() -> void:
	var full := {}
	for i in 20:
		full["kind_%02d" % i] = 1
	_write(UID, 14, 200, full, {"wapen": SWORD2, "helm": HELM1})
	var scr = await _screen("warrior")
	var gold: int = scr.c.gold
	var bag_copy: Dictionary = scr.c.bag.duplicate()
	scr.select_slot("wapen")
	var r: Dictionary = scr.press_unequip()
	check("tas vol (20 nieuwe soorten, geen stapel): weigert, niets gewijzigd, goud gelijk, 'Your bag is full.'",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.c.gold == gold
			and str(scr.c.equip["wapen"]) == SWORD2 and scr.c.bag == bag_copy
			and scr.last_text == "Your bag is full.")
	_free(scr)
	# stapelen telt als plaats: 19 vreemde soorten + het gedragen id al in de tas
	var stacked := {}
	for i in 19:
		stacked["kind_%02d" % i] = 1
	stacked[SWORD2] = 1
	_write(UID, 14, 200, stacked, {"wapen": SWORD2, "helm": HELM1})
	scr = await _screen("warrior")
	gold = int(scr.c.gold)
	scr.select_slot("wapen")
	r = scr.press_unequip()
	check("tas 20 soorten maar het stuk stapelt: unequip lukt, goud gelijk, stapel +1",
			bool(r["ok"]) and str(scr.c.equip["wapen"]) == "" and int(scr.c.bag.get(SWORD2, 0)) == 2
			and scr.c.bag_kinds() == 20 and scr.c.gold == gold)
	_free(scr)


func _persist_empty() -> void:
	_write(UID, 14, 50, {SWORD2: 1}, {"wapen": SWORD2, "helm": HELM2})
	var scr = await _screen("warrior")
	scr.select_slot("helm")
	var r: Dictionary = scr.press_unequip()
	check("T2-helm uit: ok en save_shop bewaart een leeg helm-vak",
			bool(r["ok"]) and str((MpProgressC.record(UID)["equip"] as Dictionary).get("helm", "x")) == ""
			and (MpProgressC.record(UID)["bag"] as Dictionary).has(HELM2)
			and str((MpProgressC.record(UID)["equip"] as Dictionary).get("wapen", "")) == SWORD2)
	_free(scr)
	var again = await _screen("warrior")
	check("herladen via load_character: helm blijft leeg, start-helm komt niet terug, T2-wapen blijft",
			str(again.c.equip["helm"]) == "" and str(again.c.equip["wapen"]) == SWORD2
			and again.c.bag.has(HELM2) and not again.c.bag.has(HELM1))
	_free(again)


func _existing_worn_contract() -> void:
	_write(UID, 9, 0, {SWORD2: 1}, {"wapen": SWORD1})
	var scr = await _screen("warrior")
	check("contract: start met T1-zwaard gekozen, Equip uit, 'Already equipped.'",
			scr.equip_button.disabled and scr.message_text() == "Already equipped."
			and scr.detail_name.text == "Recruit Sword")
	scr.cell_of(SWORD2).emit_signal("pressed")
	check("tasstuk gekozen: Unequip uit, Equip aan",
			scr.unequip_button.disabled and not scr.equip_button.disabled)
	_free(scr)


func _hud_touch() -> void:
	_write(UID, 9, 0, {}, {"wapen": SWORD1})
	var gate = await _mp_gate()
	var lob := _stub_lobby(true)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	for _i in 3:
		await get_tree().process_frame
	var ready: Button = gate.button_named("ReadyButton")
	var start: Button = gate.button_named("StartButton")
	var leave: Button = gate.button_named("LeaveButton")
	var h := UiTouch.TOUCH_MIN
	var tall := ready != null and start != null and leave != null \
			and ready.size.y >= h - 0.01 and start.size.y >= h - 0.01 and leave.size.y >= h - 0.01 \
			and ready.custom_minimum_size.y >= h - 0.01
	check("Archive Gate HUD: Ready/Start/Leave tikhoogte >= TOUCH_MIN", tall)
	var btn: Button = gate.menu_button()
	var row := gate.get_node("HalHud/HudRoot/ButtonRow") as Control
	var r := btn.get_global_rect()
	var vp: Rect2 = gate.get_viewport().get_visible_rect()
	check("Menu blijft tikvlak >= TOUCH_MIN, in het scherm, overlapt de (hogere) knoppenrij niet",
			btn != null and UiTouch.big_enough(r) and vp.grow(0.5).encloses(r) and not r.intersects(row.get_global_rect()))
	if _shots != "":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(_shots.path_join("8c_hud_touch.png"))
	_free_gate(gate, lob)


func _shots_layout() -> void:
	if _shots == "":
		return
	await _shot_screen("8c_unequip.png", 400, {SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1}, "wapen", false)
	await _shot_screen("8c_empty_after_unequip.png", 400, {SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1}, "wapen", true)
	var full := {}
	for i in 20:
		full["kind_%02d" % i] = 1
	await _shot_screen("8c_bag_full.png", 200, full, {"wapen": SWORD2}, "wapen", true)


func _shot_screen(name: String, gold: int, bag: Dictionary, equip: Dictionary, slot_id: String, do_unequip: bool) -> void:
	_write(UID, 14, gold, bag, equip)
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.size_2d_override = Vector2i(384, 216)
	vp.size_2d_override_stretch = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": "warrior"}
	vp.add_child(scr)
	for _i in 5:
		await get_tree().process_frame
	scr.select_slot(slot_id)
	if do_unequip:
		scr.press_unequip()
	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(_shots.path_join(name))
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


func _write(uid: String, level: int, gold: int, bag: Dictionary, equip: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var rec := MpProgressC.empty_record()
	rec["level"] = level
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

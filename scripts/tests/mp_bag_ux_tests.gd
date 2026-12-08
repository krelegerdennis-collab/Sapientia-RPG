extends Node
## MP-split fase 8e: Unequip/Equip-knoppen uit als de tas vol is (20 soorten of stapel 99).
## Runner-only: godot --path . -- --mpbaguxtest [--shots=<map>]
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE8E.md.

const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const ShopC := preload("res://scripts/mp/mp_merchant_screen.gd")

const PROGRESS := "user://mp/progress.json"
const UID := "d8e00001"
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const HELM1 := "mp_zwaar_helm_t1"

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
	print("=== mp_bag_ux_tests ===")
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	_backup_progress()
	_rules_can_equip()
	await _unequip_disabled()
	await _equip_disabled_swap()
	await _enabled_when_room()
	await _merchant_stack_swap()
	await _shots_layout()
	_restore_progress()
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


func _char(bag: Dictionary, equip: Dictionary, gold: int = 400) -> MpCharacter:
	var c := MpCharacterC.from_slot({"uid": UID, "name": "Hero", "class": "warrior", "level": 9, "gold": gold})
	c.gold = gold
	for id in bag.keys():
		c.bag_add(str(id), int(bag[id]))
	for s in MpCharacterC.EQUIP_SLOTS:
		if equip.has(s):
			c.equip[s] = str(equip[s])
	return c


func _rules_can_equip() -> void:
	var c := _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	check("can_equip: stapel 99 van het oude stuk = tas vol", Rules.can_equip(c, SWORD2) == Rules.R_BAG_FULL)
	c = _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1})
	check("can_equip: stapel 98 van het oude stuk past", Rules.can_equip(c, SWORD2) == Rules.OK)
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	c = _char(bag, {"wapen": SWORD1})
	check("can_equip: 20 soorten, T1 zou de 21e zijn = tas vol", Rules.can_equip(c, SWORD2) == Rules.R_BAG_FULL)
	c = _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": "", "helm": HELM1})
	check("can_equip: leeg vak, andere stapel 99 is geen blokkade", Rules.can_equip(c, SWORD2) == Rules.OK)


func _dimmed(b: Button, frame: NinePatchRect) -> bool:
	return b.disabled and b.focus_mode == Control.FOCUS_NONE \
			and is_equal_approx(b.modulate.a, 0.45) and is_equal_approx(frame.modulate.a, 0.45)


func _lit(b: Button, frame: NinePatchRect) -> bool:
	return not b.disabled and b.focus_mode == Control.FOCUS_ALL \
			and is_equal_approx(b.modulate.a, 1.0) and is_equal_approx(frame.modulate.a, 1.0)


func _touch_ok(scr) -> bool:
	var h := UiTouch.TOUCH_MIN
	return scr.unequip_button.size == Vector2(48, 26) and scr.equip_button.size == Vector2(48, 26) \
			and scr.unequip_button.custom_minimum_size.y >= h - 0.01 \
			and scr.equip_button.custom_minimum_size.y >= h - 0.01 \
			and scr.unequip_button.position == Vector2(268, 174) and scr.equip_button.position == Vector2(318, 174)


func _unequip_disabled() -> void:
	var full := {}
	for i in MpCharacterC.BAG_MAX_KINDS:
		full["kind_%02d" % i] = 1
	_write(UID, 9, 400, full, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	var gold: int = scr.c.gold
	var snap_bag: Dictionary = scr.c.bag.duplicate()
	check("Unequip bij 20 soorten: knop uit, chrome gedimd, hint 'Your bag is full.'",
			_dimmed(scr.unequip_button, scr.unequip_frame) and scr.equip_button.disabled
			and scr.message_text() == "Your bag is full." and _touch_ok(scr))
	var r: Dictionary = scr.press_unequip()
	check("Unequip bij 20 soorten: press weigert, niets gewijzigd, goud gelijk, 'Your bag is full.'",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.last_text == "Your bag is full."
			and str(scr.c.equip["wapen"]) == SWORD1 and scr.c.bag == snap_bag and scr.c.gold == gold)
	_free(scr)

	_write(UID, 9, 400, {SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	gold = scr.c.gold
	check("Unequip bij stapel 99: knop uit, chrome gedimd, hint 'Your bag is full.'",
			_dimmed(scr.unequip_button, scr.unequip_frame) and scr.message_text() == "Your bag is full."
			and _touch_ok(scr))
	r = scr.press_unequip()
	check("Unequip bij stapel 99: press weigert, stapel 99, vak blijft, goud gelijk",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.last_text == "Your bag is full."
			and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK and str(scr.c.equip["wapen"]) == SWORD1
			and scr.c.gold == gold)
	_free(scr)


func _equip_disabled_swap() -> void:
	_write(UID, 9, 400, {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.cell_of(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	var gold: int = scr.c.gold
	check("Equip-swap bij stapel 99 van het oude stuk: knop uit, chrome gedimd, hint 'Your bag is full.'",
			_dimmed(scr.equip_button, scr.equip_frame) and scr.unequip_button.disabled
			and scr.message_text() == "Your bag is full." and _touch_ok(scr))
	var r: Dictionary = scr.press_equip()
	check("Equip-swap bij stapel 99: press weigert, niets gewijzigd, goud gelijk, 'Your bag is full.'",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.last_text == "Your bag is full."
			and str(scr.c.equip["wapen"]) == SWORD1 and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and int(scr.c.bag[SWORD2]) == 1 and scr.c.gold == gold)
	_free(scr)

	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	_write(UID, 9, 400, bag, {"wapen": SWORD1})
	scr = await _screen("warrior")
	scr.cell_of(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	check("Equip-swap bij 20 soorten (T1 zou de 21e zijn): knop uit, hint 'Your bag is full.'",
			_dimmed(scr.equip_button, scr.equip_frame) and scr.message_text() == "Your bag is full.")
	_free(scr)


func _enabled_when_room() -> void:
	_write(UID, 9, 400, {SWORD1: MpCharacterC.BAG_MAX_STACK - 1, SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	check("plaats (stapel 98): Unequip aan, hint blijft 'Already equipped.', Equip uit",
			_lit(scr.unequip_button, scr.unequip_frame) and scr.equip_button.disabled
			and scr.message_text() == ScreenC.HINT_WORN and _touch_ok(scr))
	scr.cell_of(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	check("plaats (stapel 98): Equip aan, hint swap, Unequip uit",
			_lit(scr.equip_button, scr.equip_frame) and scr.unequip_button.disabled
			and scr.message_text() == ScreenC.HINT_EQUIP)
	_free(scr)

	# 19 vreemde soorten + het gedragen id al in de tas: stapelen telt als plaats
	var stacked := {}
	for i in 19:
		stacked["kind_%02d" % i] = 1
	stacked[SWORD1] = 1
	_write(UID, 9, 400, stacked, {"wapen": SWORD1, "helm": HELM1})
	scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	check("plaats (stapel van het gedragen stuk): Unequip aan, hint 'Already equipped.'",
			_lit(scr.unequip_button, scr.unequip_frame) and scr.message_text() == ScreenC.HINT_WORN)
	_free(scr)


func _merchant_stack_swap() -> void:
	_write(UID, 9, 400, {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var before := FileAccess.get_file_as_string(PROGRESS)
	var shop = await _shop("warrior")
	shop.show_equip()
	await get_tree().process_frame
	var gold: int = shop.c.gold
	var r: Dictionary = shop.equip_item(SWORD2)
	check("merchant equip-swap bij stapel 99: weigert bag_full, 'Your bag is full.', niets gewijzigd, goud gelijk",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and shop.last_text == "Your bag is full."
			and str(shop.c.equip["wapen"]) == SWORD1 and int(shop.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and int(shop.c.bag[SWORD2]) == 1 and shop.c.gold == gold
			and FileAccess.get_file_as_string(PROGRESS) == before)
	# _restore_scroll await' een frame; vrijgeven eerder geeft SCRIPT ERROR
	for _i in 3:
		await get_tree().process_frame
	_free(shop)

	_write(UID, 9, 400, {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1})
	shop = await _shop("warrior")
	shop.show_equip()
	await get_tree().process_frame
	gold = shop.c.gold
	shop.row(SWORD2, "equip").emit_signal("pressed")
	check("merchant equip-swap bij stapel 98: lukt, T2 uitgerust, oude stapel 99, goud gelijk",
			str(shop.c.equip["wapen"]) == SWORD2 and int(shop.c.bag.get(SWORD1, 0)) == MpCharacterC.BAG_MAX_STACK
			and not shop.c.bag.has(SWORD2) and shop.c.gold == gold
			and shop.last_text.begins_with("Equipped "))
	for _i in 3:
		await get_tree().process_frame
	_free(shop)


func _shots_layout() -> void:
	if _shots == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	var full := {}
	for i in MpCharacterC.BAG_MAX_KINDS:
		full["kind_%02d" % i] = 1
	await _shot_screen("8e_unequip_disabled_kinds.png", full, {"wapen": SWORD1, "helm": HELM1}, "wapen", "")
	await _shot_screen("8e_unequip_disabled_stack99.png", {SWORD1: MpCharacterC.BAG_MAX_STACK},
			{"wapen": SWORD1, "helm": HELM1}, "wapen", "")
	await _shot_screen("8e_equip_disabled_swap99.png", {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK},
			{"wapen": SWORD1, "helm": HELM1}, "", SWORD2)
	await _shot_screen("8e_room_enabled.png", {SWORD1: MpCharacterC.BAG_MAX_STACK - 1, SWORD2: 1},
			{"wapen": SWORD1, "helm": HELM1}, "wapen", "")


func _shot_screen(name: String, bag: Dictionary, equip: Dictionary, slot_id: String, bag_id: String) -> void:
	_write(UID, 9, 400, bag, equip)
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
	if slot_id != "":
		scr.select_slot(slot_id)
	elif bag_id != "":
		scr.cell_of(bag_id).emit_signal("pressed")
	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(_shots.path_join(name))
	vp.remove_child(scr)
	scr.free()
	remove_child(vp)
	vp.free()


func _screen(class_id: String):
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": class_id}
	add_child(scr)
	for _i in 3:
		await get_tree().process_frame
	return scr


func _shop(class_id: String):
	var shop = ShopC.new()
	shop.slot = {"uid": UID, "name": "Hero", "class": class_id}
	add_child(shop)
	for _i in 3:
		await get_tree().process_frame
	return shop


func _free(n) -> void:
	if is_instance_valid(n):
		n.get_parent().remove_child(n)
		n.free()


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

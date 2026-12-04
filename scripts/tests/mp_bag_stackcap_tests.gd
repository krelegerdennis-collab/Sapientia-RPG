extends Node
## MP-split fase 8d: tas weigert bij stapel BAG_MAX_STACK (99) op unequip en bij equip-swap.
## Runner-only: godot --path . -- --mpbagstackcaptest
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE8D.md.

const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")

const PROGRESS := "user://mp/progress.json"
const UID := "d8d00001"
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const HELM1 := "mp_zwaar_helm_t1"

var failures := 0
var passes := 0
var _progress_backup := ""
var _progress_had := false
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
	print("=== mp_bag_stackcap_tests ===")
	_backup_progress()
	_rules_unequip_stack()
	_rules_equip_swap_stack()
	_rules_kind_cap_unchanged()
	await _screen_stack_full()
	await _screen_save_failed_rollback()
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


func _snap(c: MpCharacter) -> Dictionary:
	return {"bag": c.bag.duplicate(), "equip": c.equip.duplicate(), "gold": c.gold}


func _same(c: MpCharacter, snap: Dictionary) -> bool:
	return c.bag == snap["bag"] and c.equip == snap["equip"] and c.gold == int(snap["gold"])


func _rules_unequip_stack() -> void:
	var c := _char({SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var gold := c.gold
	var snap := _snap(c)
	check("can_unequip: stapel 99 van het gedragen stuk = tas vol",
			Rules.can_unequip(c, "wapen") == Rules.R_BAG_FULL)
	var r: Dictionary = Rules.unequip(c, "wapen")
	check("unequip bij stapel 99: weigert bag_full, niets gewijzigd, goud gelijk",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and _same(c, snap) and c.gold == gold
			and int(c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK and str(c.equip["wapen"]) == SWORD1)

	c = _char({SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1})
	gold = c.gold
	check("can_unequip: stapel 98 past", Rules.can_unequip(c, "wapen") == Rules.OK)
	r = Rules.unequip(c, "wapen")
	check("unequip bij stapel 98: lukt, stapel 99, vak leeg, goud gelijk",
			bool(r["ok"]) and str(r["reason"]) == Rules.OK and str(r.get("id", "")) == SWORD1
			and int(c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK and str(c.equip["wapen"]) == ""
			and c.gold == gold and str(c.equip["helm"]) == HELM1)

	# 20 andere soorten, gedragen stuk niet in de tas: soort-cap blijft gelden
	var full := {}
	for i in MpCharacterC.BAG_MAX_KINDS:
		full["kind_%02d" % i] = 1
	c = _char(full, {"wapen": SWORD1})
	snap = _snap(c)
	check("can_unequip: 20 andere soorten, geen stapel = tas vol",
			Rules.can_unequip(c, "wapen") == Rules.R_BAG_FULL)
	r = Rules.unequip(c, "wapen")
	check("unequip bij 20 andere soorten: weigert, niets gewijzigd",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and _same(c, snap))


func _rules_equip_swap_stack() -> void:
	# Swap: T2 uit de tas, T1 gedragen, tas heeft al 99× T1 → T1 zou verloren gaan
	var c := _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var snap := _snap(c)
	var r: Dictionary = Rules.equip(c, SWORD2)
	check("equip-swap bij stapel 99 van het oude stuk: weigert bag_full, niets gewijzigd",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and _same(c, snap)
			and str(c.equip["wapen"]) == SWORD1 and int(c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and int(c.bag[SWORD2]) == 1)

	c = _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1})
	var gold := c.gold
	r = Rules.equip(c, SWORD2)
	check("equip-swap bij stapel 98 van het oude stuk: lukt, oude stapel 99, T2 uitgerust",
			bool(r["ok"]) and str(c.equip["wapen"]) == SWORD2
			and int(c.bag.get(SWORD1, 0)) == MpCharacterC.BAG_MAX_STACK and not c.bag.has(SWORD2)
			and c.gold == gold and str(c.equip["helm"]) == HELM1)

	# Leeg vak: geen old terug in de tas, ook niet als iets anders al 99 is
	c = _char({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": "", "helm": HELM1})
	r = Rules.equip(c, SWORD2)
	check("equip in leeg vak: lukt, andere stapel 99 blijft, T2 uitgerust",
			bool(r["ok"]) and str(c.equip["wapen"]) == SWORD2 and not c.bag.has(SWORD2)
			and int(c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK)

	# Zelfde id in tas en vak: eerst -1 dan +1, ook bij stapel 99
	c = _char({SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	snap = _snap(c)
	r = Rules.equip(c, SWORD1)
	check("equip van het al gedragen stuk (stapel 99): lukt, tas en vak ongewijzigd",
			bool(r["ok"]) and _same(c, snap))


func _rules_kind_cap_unchanged() -> void:
	# Bestaand pad: T2 (x2) uitrusten zou T1 als 21e soort terugleggen
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	var c := _char(bag, {"wapen": SWORD1})
	var snap := _snap(c)
	var r: Dictionary = Rules.equip(c, SWORD2)
	check("equip-swap: 20 soorten, T1 zou de 21e zijn: weigert, niets gewijzigd",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and _same(c, snap)
			and c.bag_kinds() == MpCharacterC.BAG_MAX_KINDS)


func _screen_stack_full() -> void:
	_write(UID, 9, 400, {SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	var gold: int = scr.c.gold
	var r: Dictionary = scr.press_unequip()
	check("scherm unequip bij stapel 99: 'Your bag is full.', niets gewijzigd, goud gelijk",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.last_text == "Your bag is full."
			and str(scr.c.equip["wapen"]) == SWORD1 and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and scr.c.gold == gold)
	_free(scr)

	_write(UID, 9, 400, {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	scr = await _screen("warrior")
	r = scr.equip_item(SWORD2)
	check("scherm equip-swap bij stapel 99 van het oude stuk: 'Your bag is full.', niets gewijzigd",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL and scr.last_text == "Your bag is full."
			and str(scr.c.equip["wapen"]) == SWORD1 and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and int(scr.c.bag[SWORD2]) == 1)
	_free(scr)

	_write(UID, 9, 400, {SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1})
	scr = await _screen("warrior")
	gold = scr.c.gold
	scr.select_slot("wapen")
	await get_tree().process_frame
	r = scr.press_unequip()
	check("scherm unequip bij stapel 98: lukt, stapel 99, vak leeg, goud gelijk",
			bool(r["ok"]) and str(scr.c.equip["wapen"]) == "" and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and scr.c.gold == gold and scr.last_text.begins_with("Unequipped "))
	_free(scr)


## Opslagfout waarbij het oude bestand leesbaar blijft (map niet schrijfbaar): uitrusting en tas
## komen terug zoals voor de actie. (Corrupt JSON zou load_character niet meer kunnen lezen.)
func _screen_save_failed_rollback() -> void:
	var bag := {SWORD2: 1, SWORD1: 3}
	var equip := {"wapen": SWORD1, "helm": HELM1}
	_write(UID, 9, 400, bag, equip)
	var before := FileAccess.get_file_as_string(PROGRESS)
	var scr = await _screen("warrior")
	_saved_count = 0
	scr.saved.connect(func(_u: String) -> void: _saved_count += 1)
	var dir_path := ProjectSettings.globalize_path("user://mp")
	var chmod_off := OS.execute("chmod", PackedStringArray(["a-w", dir_path]))
	check("testsetup: user://mp niet schrijfbaar gezet", chmod_off == 0)
	var r: Dictionary = scr.equip_item(SWORD2)
	var chmod_on := OS.execute("chmod", PackedStringArray(["u+w", dir_path]))
	check("testsetup: user://mp weer schrijfbaar", chmod_on == 0)
	check("opslagfout (map niet schrijfbaar): save_failed, 'Could not save. Try again.', geen saved-signaal",
			not bool(r["ok"]) and str(r["reason"]) == "save_failed" and scr.last_text == "Could not save. Try again."
			and _saved_count == 0)
	check("opslagfout: uitrusting en tas terug zoals voor de actie, bestand ongewijzigd, goud gelijk",
			str(scr.c.equip["wapen"]) == SWORD1 and str(scr.c.equip["helm"]) == HELM1
			and int(scr.c.bag.get(SWORD1, 0)) == 3 and int(scr.c.bag.get(SWORD2, 0)) == 1
			and scr.c.gold == 400 and FileAccess.get_file_as_string(PROGRESS) == before)
	_free(scr)
	# opruimen eventuele .tmp van de mislukte schrijfpoging
	var tmp := ProjectSettings.globalize_path(PROGRESS + ".tmp")
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)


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
	var dir_path := ProjectSettings.globalize_path("user://mp")
	if DirAccess.dir_exists_absolute(dir_path):
		OS.execute("chmod", PackedStringArray(["u+w", dir_path]))
	if _progress_had:
		var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
		f.store_string(_progress_backup)
		f.close()
	elif FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	check("voortgang hersteld zoals voor de suite", FileAccess.file_exists(PROGRESS) == _progress_had
			and (not _progress_had or FileAccess.get_file_as_string(PROGRESS) == _progress_backup))

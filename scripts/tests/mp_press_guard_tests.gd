extends Node
## MP-split fase 8f: press_equip/press_unequip doen niets als de knop uit staat;
## can_equip/can_unequip OK ⇔ equip/unequip slaagt zonder itemverlies.
## Runner-only: godot --path . -- --mppressguardtest
## Bestaande suites blijven onaangeroerd. Zie docs/mp_split/PHASE8F.md.

const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const MenuColorsC := preload("res://scripts/ui/menu_colors.gd")

const PROGRESS := "user://mp/progress.json"
const UID := "d8f00001"
const SWORD1 := "mp_warrior_wapen_t1"
const SWORD2 := "mp_warrior_wapen_t2"
const SWORD5 := "mp_warrior_wapen_t5"
const HELM1 := "mp_zwaar_helm_t1"
const MAGE2 := "mp_mage_wapen_t2"
const SEED := 0x08F08E01
const RANDOM_STATES := 120

var failures := 0
var passes := 0
var _progress_backup := ""
var _progress_had := false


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
	print("=== mp_press_guard_tests ===")
	_backup_progress()
	await _press_unequip_disabled()
	await _press_equip_disabled()
	await _press_equip_enabled_still_works()
	_property_crafted()
	_property_random()
	_restore_progress()
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


func _press_unequip_disabled() -> void:
	var full := {}
	for i in MpCharacterC.BAG_MAX_KINDS:
		full["kind_%02d" % i] = 1
	_write(UID, 9, 400, full, {"wapen": SWORD1, "helm": HELM1})
	var before := FileAccess.get_file_as_string(PROGRESS)
	var scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	var gold: int = scr.c.gold
	var snap_bag: Dictionary = scr.c.bag.duplicate()
	var hint: String = scr.message_text()
	var r: Dictionary = scr.press_unequip()
	check("Unequip uit (20 soorten): press weigert bag_full, geen mutatie/save, hint blijft, geen foutkleur",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL
			and hint == "Your bag is full." and scr.message_text() == hint and scr.last_text == hint
			and str(scr.c.equip["wapen"]) == SWORD1 and scr.c.bag == snap_bag and scr.c.gold == gold
			and FileAccess.get_file_as_string(PROGRESS) == before
			and scr.unequip_button.disabled
			and scr.hint.get_theme_color("font_color") == MenuColorsC.TEXT_DIM)
	_free(scr)

	_write(UID, 9, 400, {SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	before = FileAccess.get_file_as_string(PROGRESS)
	scr = await _screen("warrior")
	scr.select_slot("wapen")
	await get_tree().process_frame
	gold = scr.c.gold
	hint = scr.message_text()
	r = scr.press_unequip()
	check("Unequip uit (stapel 99): press weigert, stapel/vak/goud gelijk, geen save, hint blijft",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL
			and hint == "Your bag is full." and scr.message_text() == hint and scr.last_text == hint
			and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK and str(scr.c.equip["wapen"]) == SWORD1
			and scr.c.gold == gold and FileAccess.get_file_as_string(PROGRESS) == before
			and scr.hint.get_theme_color("font_color") == MenuColorsC.TEXT_DIM)
	_free(scr)


func _press_equip_disabled() -> void:
	_write(UID, 9, 400, {SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1})
	var before := FileAccess.get_file_as_string(PROGRESS)
	var scr = await _screen("warrior")
	scr.cell_of(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	var gold: int = scr.c.gold
	var hint: String = scr.message_text()
	var r: Dictionary = scr.press_equip()
	check("Equip uit (swap, stapel 99 van het oude stuk): press weigert, niets gewijzigd, geen save, hint blijft",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL
			and hint == "Your bag is full." and scr.message_text() == hint and scr.last_text == hint
			and str(scr.c.equip["wapen"]) == SWORD1 and int(scr.c.bag[SWORD1]) == MpCharacterC.BAG_MAX_STACK
			and int(scr.c.bag[SWORD2]) == 1 and scr.c.gold == gold
			and FileAccess.get_file_as_string(PROGRESS) == before and scr.equip_button.disabled
			and scr.hint.get_theme_color("font_color") == MenuColorsC.TEXT_DIM)
	_free(scr)

	_write(UID, 9, 0, {SWORD2: 1, SWORD5: 1, MAGE2: 1}, {"wapen": SWORD1})
	before = FileAccess.get_file_as_string(PROGRESS)
	scr = await _screen("warrior")
	scr.cell_of(SWORD5).emit_signal("pressed")
	await get_tree().process_frame
	hint = scr.message_text()
	r = scr.press_equip()
	check("Equip uit (T5 op lv 9): press weigert level, niets gewijzigd, geen save, hint blijft",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_LEVEL
			and hint == "Not at your level yet." and scr.message_text() == hint and scr.last_text == hint
			and str(scr.c.equip["wapen"]) == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before
			and scr.equip_button.disabled
			and scr.hint.get_theme_color("font_color") == MenuColorsC.TEXT_DIM)
	scr.cell_of(MAGE2).emit_signal("pressed")
	await get_tree().process_frame
	hint = scr.message_text()
	r = scr.press_equip()
	check("Equip uit (ander klasse): press weigert class, niets gewijzigd, hint blijft",
			not bool(r["ok"]) and str(r["reason"]) == Rules.R_CLASS
			and hint == "Not for your class." and scr.message_text() == hint and scr.last_text == hint
			and str(scr.c.equip["wapen"]) == SWORD1 and FileAccess.get_file_as_string(PROGRESS) == before
			and scr.hint.get_theme_color("font_color") == MenuColorsC.TEXT_DIM)
	_free(scr)


func _press_equip_enabled_still_works() -> void:
	_write(UID, 9, 400, {SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1})
	var scr = await _screen("warrior")
	scr.cell_of(SWORD2).emit_signal("pressed")
	await get_tree().process_frame
	check("Equip aan bij plaats: knop aan, hint swap",
			not scr.equip_button.disabled and scr.message_text() == ScreenC.HINT_EQUIP)
	var gold: int = scr.c.gold
	var before_count := _item_count(scr.c)
	var r: Dictionary = scr.press_equip()
	check("Equip aan: press rust T2 uit, T1 terug in de tas, goud gelijk, itemtal gelijk, opgeslagen",
			bool(r["ok"]) and str(scr.c.equip["wapen"]) == SWORD2 and scr.c.bag.has(SWORD1)
			and not scr.c.bag.has(SWORD2) and scr.c.gold == gold and _item_count(scr.c) == before_count
			and (MpProgressC.record(UID)["equip"] as Dictionary)["wapen"] == SWORD2
			and scr.last_text.begins_with("Equipped "))
	_free(scr)


func _property_crafted() -> void:
	# 20-soort-cap: T1 zou de 21e zijn bij swap of unequip.
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	var c := _make(bag, {"wapen": SWORD1}, 100, "warrior", 9)
	_assert_pair(c, "crafted: 20 soorten, swap T2 / unequip T1 weigert, niets wijzigt",
			[SWORD2], ["wapen"])

	# Stapel 99 van het oude stuk.
	c = _make({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK}, {"wapen": SWORD1, "helm": HELM1}, 50, "warrior", 9)
	_assert_pair(c, "crafted: stapel 99, swap T2 / unequip T1 weigert, niets wijzigt",
			[SWORD2], ["wapen"])

	# Stapel 98: swap en unequip moeten lukken, itemtal gelijk.
	c = _make({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK - 1}, {"wapen": SWORD1, "helm": HELM1}, 50, "warrior", 9)
	_assert_pair(c, "crafted: stapel 98, swap T2 en unequip T1 slagen zonder itemverlies",
			[SWORD2], ["wapen"])

	# Leeg wapenvak: equip T2 OK, unequip weigert.
	c = _make({SWORD2: 1}, {"wapen": "", "helm": HELM1}, 0, "warrior", 9)
	_assert_pair(c, "crafted: leeg vak, equip T2 slaagt, unequip wapen weigert",
			[SWORD2], ["wapen"])

	# T1 uittrekken naar een lege tas.
	c = _make({}, {"wapen": SWORD1, "helm": HELM1}, 10, "warrior", 9)
	_assert_pair(c, "crafted: T1 unequip naar lege tas slaagt zonder itemverlies",
			[], ["wapen", "helm"])

	# Zelfde id al uitgerust, extra in de tas: can_equip OK, geen verlies.
	c = _make({SWORD1: 1}, {"wapen": SWORD1}, 0, "warrior", 9)
	_assert_pair(c, "crafted: zelfde id opnieuw uitrusten, itemtal gelijk",
			[SWORD1], ["wapen"])

	# Verkeerde klasse / te laag level weigeren.
	c = _make({MAGE2: 1, SWORD5: 1, SWORD2: 1}, {"wapen": SWORD1}, 0, "warrior", 9)
	_assert_pair(c, "crafted: class/level-weiger en T2-swap (OK) zonder itemverlies",
			[MAGE2, SWORD5, SWORD2], ["wapen"])


func _property_random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var catalog := _catalog()
	var covered := {"kinds20": false, "stack99": false, "empty": false, "swap": false, "t1": false}
	var checks := 0
	var bad := ""
	# Gegarandeerde dekking, daarna de seeded batch.
	var states: Array[Dictionary] = [
		_state_kinds20(),
		_state_stack99(),
		_state_empty_slot(),
		_state_swap(),
		_state_t1(),
	]
	for i in RANDOM_STATES:
		states.append(_random_state(rng, catalog))
	for st in states:
		_mark_coverage(st, covered)
		var res: Dictionary = _probe_state(st)
		checks += int(res["n"])
		if bad == "" and str(res["err"]) != "":
			bad = str(res["err"])
	check("property can_equip/equip + can_unequip/unequip: %d checks over %d staten, seed 0x%X, geen itemverlies%s" % [
			checks, states.size(), SEED, "" if bad == "" else (": " + bad)],
			bad == "" and checks > 0)
	check("dekking: 20-soort-cap, stapel 99, leeg vak, swap, T1",
			bool(covered["kinds20"]) and bool(covered["stack99"]) and bool(covered["empty"])
			and bool(covered["swap"]) and bool(covered["t1"]))


func _assert_pair(c: MpCharacter, label: String, bag_ids: Array, slots: Array) -> void:
	var st := _snap(c)
	var res := _probe_ids(st, bag_ids, slots)
	check(label, str(res["err"]) == "")
	if str(res["err"]) != "":
		print("  detail: " + str(res["err"]))


func _probe_state(st: Dictionary) -> Dictionary:
	var bag_ids: Array = []
	for id in (st["bag"] as Dictionary).keys():
		if not Rules.item(str(id)).is_empty():
			bag_ids.append(str(id))
	return _probe_ids(st, bag_ids, MpCharacterC.EQUIP_SLOTS)


func _probe_ids(st: Dictionary, bag_ids: Array, slots: Array) -> Dictionary:
	var n := 0
	for id in bag_ids:
		n += 1
		var err := _probe_equip(st, str(id))
		if err != "":
			return {"n": n, "err": err}
	for s in slots:
		n += 1
		var err2 := _probe_unequip(st, str(s))
		if err2 != "":
			return {"n": n, "err": err2}
	return {"n": n, "err": ""}


func _probe_equip(st: Dictionary, id: String) -> String:
	var c := _from_snap(st)
	var why := Rules.can_equip(c, id)
	var before := _inv(c)
	var gold: int = c.gold
	var r := Rules.equip(c, id)
	if why == Rules.OK:
		if not bool(r["ok"]):
			return "can_equip OK maar equip weigert (%s) id=%s %s" % [str(r.get("reason", "")), id, _fmt(st)]
		if c.gold != gold:
			return "equip wijzigde goud id=%s %s" % [id, _fmt(st)]
		if _inv(c) != before:
			return "equip itemverlies id=%s before=%s after=%s %s" % [id, str(before), str(_inv(c)), _fmt(st)]
	else:
		if bool(r["ok"]):
			return "can_equip weigert (%s) maar equip slaagt id=%s %s" % [why, id, _fmt(st)]
		if c.bag != st["bag"] or c.equip != st["equip"] or c.gold != gold:
			return "equip weigert maar toestand wijzigde id=%s %s" % [id, _fmt(st)]
	return ""


func _probe_unequip(st: Dictionary, slot: String) -> String:
	var c := _from_snap(st)
	var why := Rules.can_unequip(c, slot)
	var before := _inv(c)
	var gold: int = c.gold
	var r := Rules.unequip(c, slot)
	if why == Rules.OK:
		if not bool(r["ok"]):
			return "can_unequip OK maar unequip weigert (%s) slot=%s %s" % [str(r.get("reason", "")), slot, _fmt(st)]
		if c.gold != gold:
			return "unequip wijzigde goud slot=%s %s" % [slot, _fmt(st)]
		if _inv(c) != before:
			return "unequip itemverlies slot=%s before=%s after=%s %s" % [slot, str(before), str(_inv(c)), _fmt(st)]
	else:
		if bool(r["ok"]):
			return "can_unequip weigert (%s) maar unequip slaagt slot=%s %s" % [why, slot, _fmt(st)]
		if c.bag != st["bag"] or c.equip != st["equip"] or c.gold != gold:
			return "unequip weigert maar toestand wijzigde slot=%s %s" % [slot, _fmt(st)]
	return ""


func _inv(c: MpCharacter) -> Dictionary:
	var d := {}
	for k in c.bag.keys():
		d[str(k)] = int(c.bag[k])
	for s in MpCharacterC.EQUIP_SLOTS:
		var id := str(c.equip[s])
		if id != "":
			d[id] = int(d.get(id, 0)) + 1
	return d


func _item_count(c: MpCharacter) -> int:
	var n := 0
	for k in c.bag.keys():
		n += int(c.bag[k])
	for s in MpCharacterC.EQUIP_SLOTS:
		if str(c.equip[s]) != "":
			n += 1
	return n


func _snap(c: MpCharacter) -> Dictionary:
	return {
		"bag": c.bag.duplicate(),
		"equip": c.equip.duplicate(),
		"gold": c.gold,
		"class": c.class_id,
		"level": c.level,
	}


func _from_snap(st: Dictionary) -> MpCharacter:
	return _make(st["bag"], st["equip"], int(st["gold"]), str(st["class"]), int(st["level"]))


func _make(bag: Dictionary, equip: Dictionary, gold: int, class_id: String, level: int) -> MpCharacter:
	var c := MpCharacterC.from_slot({
		"uid": UID, "name": "Hero", "class": class_id, "level": level, "gold": gold,
		"bag": {}, "equip": MpCharacterC.empty_equip(),
	})
	c.gold = gold
	c.bag = bag.duplicate()
	for s in MpCharacterC.EQUIP_SLOTS:
		c.equip[s] = str(equip.get(s, ""))
	return c


func _fmt(st: Dictionary) -> String:
	return "class=%s lv=%d bag=%s equip=%s gold=%s" % [
			str(st["class"]), int(st["level"]), str(st["bag"]), str(st["equip"]), str(st["gold"])]


func _catalog() -> Array[String]:
	Rules.ensure_loaded()
	var out: Array[String] = []
	for id in Rules.shop_ids():
		out.append(str(id))
	for class_id in MpClassDataC.CLASS_IDS:
		for g in MpClassDataC.starter_gear(class_id):
			var id := str(g)
			if not out.has(id):
				out.append(id)
	return out


func _state_kinds20() -> Dictionary:
	var bag := {SWORD2: 2}
	for i in 19:
		bag["fill_%02d" % i] = 1
	return _snap(_make(bag, {"wapen": SWORD1}, 7, "warrior", 9))


func _state_stack99() -> Dictionary:
	return _snap(_make({SWORD2: 1, SWORD1: MpCharacterC.BAG_MAX_STACK},
			{"wapen": SWORD1, "helm": HELM1}, 3, "warrior", 9))


func _state_empty_slot() -> Dictionary:
	return _snap(_make({SWORD2: 1}, {"wapen": "", "helm": HELM1}, 0, "warrior", 9))


func _state_swap() -> Dictionary:
	return _snap(_make({SWORD2: 1}, {"wapen": SWORD1, "helm": HELM1}, 20, "warrior", 9))


func _state_t1() -> Dictionary:
	return _snap(_make({SWORD1: 1}, {"wapen": SWORD1, "helm": HELM1}, 1, "warrior", 1))


func _mark_coverage(st: Dictionary, covered: Dictionary) -> void:
	var bag: Dictionary = st["bag"]
	var equip: Dictionary = st["equip"]
	if bag.size() >= MpCharacterC.BAG_MAX_KINDS:
		covered["kinds20"] = true
	for k in bag.keys():
		if int(bag[k]) >= MpCharacterC.BAG_MAX_STACK:
			covered["stack99"] = true
	for s in MpCharacterC.EQUIP_SLOTS:
		if str(equip.get(s, "")) == "":
			covered["empty"] = true
		var worn := str(equip.get(s, ""))
		if worn != "":
			var it := Rules.item(worn)
			if int(it.get("tier", 0)) == 1:
				covered["t1"] = true
	for id in bag.keys():
		var it2 := Rules.item(str(id))
		if it2.is_empty():
			continue
		if int(it2.get("tier", 0)) == 1:
			covered["t1"] = true
		var worn2 := str(equip.get(str(it2.get("slot", "")), ""))
		if worn2 != "" and worn2 != str(id):
			covered["swap"] = true


func _random_state(rng: RandomNumberGenerator, catalog: Array[String]) -> Dictionary:
	var class_id := str(MpClassDataC.CLASS_IDS[rng.randi() % MpClassDataC.CLASS_IDS.size()])
	var levels: Array[int] = [1, 8, 9, 13, 14, 19, 20, 24, 25, 30]
	var level: int = levels[rng.randi() % levels.size()]
	var gold := rng.randi_range(0, 5000)
	var bag := {}
	var kinds := rng.randi_range(0, MpCharacterC.BAG_MAX_KINDS)
	var pool: Array[String] = catalog.duplicate()
	# Schudden.
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var n_items := mini(kinds, pool.size())
	var use_fillers := kinds > n_items
	for i in n_items:
		var amt := 1
		var roll := rng.randi() % 10
		if roll == 0:
			amt = MpCharacterC.BAG_MAX_STACK
		elif roll == 1:
			amt = MpCharacterC.BAG_MAX_STACK - 1
		else:
			amt = rng.randi_range(1, 8)
		bag[pool[i]] = amt
	if use_fillers or (kinds > bag.size()):
		var extra := kinds - bag.size()
		for i in extra:
			bag["fill_%02d" % i] = rng.randi_range(1, 3)
	var equip := MpCharacterC.empty_equip()
	for s in MpCharacterC.EQUIP_SLOTS:
		var choice := rng.randi() % 5
		if choice == 0:
			continue
		var cand: Array[String] = []
		for id in catalog:
			if str(Rules.item(id).get("slot", "")) == s:
				cand.append(id)
		# Ook iets dat al in de tas zit, voor swaps / T1.
		for id in bag.keys():
			if str(Rules.item(str(id)).get("slot", "")) == s and not cand.has(str(id)):
				cand.append(str(id))
		if cand.is_empty():
			continue
		equip[s] = cand[rng.randi() % cand.size()]
	return _snap(_make(bag, equip, gold, class_id, level))


func _screen(class_id: String):
	var scr = ScreenC.new()
	scr.slot = {"uid": UID, "name": "Hero", "class": class_id}
	add_child(scr)
	for _i in 3:
		await get_tree().process_frame
	return scr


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

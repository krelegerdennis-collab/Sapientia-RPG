extends Node
## Wisselmenu MP-snelknoppen (BESLUIT Dennis 08:37, zoals doorgegeven door RPG FORGE).
## Runner-only.  godot --path . -- --mpquickswaptest

const SomArena := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpQuickLoadoutC := preload("res://scripts/mp/mp_quick_loadout.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const QuickC := preload("res://scripts/mp/mp_quick_skills.gd")
const SomHudC := preload("res://scripts/som/som_hud.gd")
const SwapPanel := preload("res://scripts/ui/mp_quick_swap_panel.gd")
const UiTouchC := preload("res://scripts/ui/ui_touch.gd")

const SEED := 20261202
const UID := "a1b2c3d4"

var failures := 0
var passes := 0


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


func check(label: String, ok: bool) -> void:
	if ok:
		passes += 1
		print("  OK  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_quick_swap_tests ===")
	_data_tests()
	await _panel_tests()
	_host_tests()
	await _solo_tests()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _hero(cls: String, lv: int, uid := "") -> Dictionary:
	var h := BuilderC.build_hero(0, cls, "P0", {"lv": lv, "eq": MpClassDataC.starter_gear(cls)})
	if uid != "":
		h["uid"] = uid
	return h


func _data_tests() -> void:
	var h20 := _hero("mage", 20, UID)
	var d: Array = MpQuickLoadoutC.default_slots(h20)
	check("default: eerste 3 vrijgespeelde (mage lv 20 = 1,2,3)", d == [1, 2, 3])
	var h1 := _hero("mage", 1, "bbbb1111")
	check("default lv 1: alleen skill 1, rest leeg", MpQuickLoadoutC.default_slots(h1) == [1, 0, 0])
	var swapped: Array = MpQuickLoadoutC.assign(h20, [1, 2, 3], 0, 4)
	check("wissel slot 0 → skill 4 (bevriezen, vrij)", swapped == [4, 2, 3])
	var dup: Array = MpQuickLoadoutC.assign(h20, [1, 2, 3], 2, 1)
	check("geen dubbele: skill 1 zat in slot 0 → wissel (1 en 3 ruilen)", dup == [3, 2, 1])
	var locked: Array = MpQuickLoadoutC.assign(h20, [1, 2, 3], 0, 5)
	check("niet-vrijgespeeld (vuurbal, lv 25) geweigerd", locked == [1, 2, 3])
	var bad: Array = MpQuickLoadoutC.sanitize(h20, [9, 1, 1])
	check("ongeldige data (range + dubbel) → default", bad == [1, 2, 3])
	var stale: Array = MpQuickLoadoutC.sanitize(h1, [1, 2, 3])
	check("verouderde data (2 en 3 niet vrij op lv 1) → default", stale == [1, 0, 0])
	check("gedeeltelijk leeg [1,0,0] bij 3+ vrijgespeelde → default",
			not MpQuickLoadoutC.is_clean(h20, [1, 0, 0])
			and MpQuickLoadoutC.sanitize(h20, [1, 0, 0]) == [1, 2, 3])
	check("lv 1 default [1,0,0] blijft geldig (1 vrijgespeelde, HUD-knoppen = 1)",
			MpQuickLoadoutC.is_clean(h1, [1, 0, 0])
			and MpQuickLoadoutC.sanitize(h1, [1, 0, 0]) == [1, 0, 0])
	var h6 := _hero("mage", 6, "cccc6666")
	check("lv 6 default [1,2,0] (2 vrijgespeelde, HUD-knoppen = 2)",
			MpQuickLoadoutC.default_slots(h6) == [1, 2, 0]
			and MpQuickLoadoutC.is_clean(h6, [1, 2, 0]))
	check("herschikking [2,1,0] bij 2 vrijgespeelde blijft geldig",
			MpQuickLoadoutC.is_clean(h6, [2, 1, 0])
			and MpQuickLoadoutC.sanitize(h6, [2, 1, 0]) == [2, 1, 0])
	check("gat [1,0,2] bij 2 vrijgespeelde → default",
			not MpQuickLoadoutC.is_clean(h6, [1, 0, 2])
			and MpQuickLoadoutC.sanitize(h6, [1, 0, 2]) == [1, 2, 0])
	check("assign maakt geen slot leeg (lv 1: skill 1 naar slot 1 blijft [1,0,0])",
			MpQuickLoadoutC.assign(h1, [1, 0, 0], 1, 1) == [1, 0, 0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.PATH))
	check("opslaan via user://mp/quick_slots.json", MpQuickLoadoutC.save_for(UID, h20, [4, 2, 3]))
	check("MpStore laat quick_slots.json toe", MpStoreC.pad_toegestaan(MpQuickLoadoutC.PATH)
			and MpStoreC.pad_toegestaan(MpQuickLoadoutC.PATH + ".tmp"))
	check("MpStore laat quick_slots.corrupt.json toe",
			MpStoreC.pad_toegestaan(MpQuickLoadoutC.CORRUPT_PATH)
			and MpStoreC.pad_toegestaan(MpQuickLoadoutC.CORRUPT_PATH + ".tmp"))
	var loaded: Array = MpQuickLoadoutC.load_for(UID, h20)
	check("laden geeft de opgeslagen slots", loaded == [4, 2, 3])
	# 'in-memory' via resolved na note_local_uid, zonder uid op de held
	var h_nuid := _hero("mage", 20, "")
	MpQuickLoadoutC.note_local_uid(UID)
	check("resolved via local_uid (held zonder uid)", MpQuickLoadoutC.resolved("", h_nuid) == [4, 2, 3])
	MpQuickLoadoutC.note_local_uid("")
	MpQuickLoadoutC.erase_for(UID)
	check("na wissen: weer default", MpQuickLoadoutC.load_for(UID, h20) == [1, 2, 3])
	# Corrupte file: backup + vers v1, daarna is opslaan weer mogelijk.
	MpStoreC._ensure_mp_dir()
	var cf := FileAccess.open(MpQuickLoadoutC.PATH, FileAccess.WRITE)
	check("corrupte quick_slots.json (version 0) geschreven", cf != null)
	var corrupt_body := "{\"version\":0,\"chars\":{}}"
	if cf != null:
		cf.store_string(corrupt_body)
		cf.close()
	check("save_for herstelt na corrupte file", MpQuickLoadoutC.save_for(UID, h20, [4, 2, 3]))
	check("corrupte file staat in quick_slots.corrupt.json",
			FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH)
			and FileAccess.get_file_as_string(MpQuickLoadoutC.CORRUPT_PATH) == corrupt_body)
	check("na herstel: load_for geeft de nieuwe slots in een v1-bestand",
			MpQuickLoadoutC.load_for(UID, h20) == [4, 2, 3]
			and int((JSON.parse_string(FileAccess.get_file_as_string(MpQuickLoadoutC.PATH)) as Dictionary)
					.get("version", 0)) == 1)
	var first_bak: PackedByteArray = FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH)
	var cf2 := FileAccess.open(MpQuickLoadoutC.PATH, FileAccess.WRITE)
	check("tweede corrupte quick_slots.json geschreven", cf2 != null)
	if cf2 != null:
		cf2.store_string("{\"version\":99,\"chars\":{}}")
		cf2.close()
	check("tweede herstel slaagt ook", MpQuickLoadoutC.save_for(UID, h20, [3, 2, 1]))
	check("bestaande corrupt-backup blijft byte-identiek na tweede herstel",
			FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH) == first_bak
			and first_bak == PackedByteArray(corrupt_body.to_utf8_buffer()))
	check("na tweede herstel: vers v1 met de nieuwe slots",
			MpQuickLoadoutC.load_for(UID, h20) == [3, 2, 1])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.CORRUPT_PATH))
	# Geldig v1-bestand: andere uids blijven, geen quarantaine.
	var uid2 := "eeee9999"
	var h20b := _hero("mage", 20, uid2)
	check("save_for op geldig bestand houdt andere uids",
			MpQuickLoadoutC.save_for(UID, h20, [4, 2, 3])
			and MpQuickLoadoutC.save_for(uid2, h20b, [3, 1, 2])
			and MpQuickLoadoutC.save_for(UID, h20, [2, 3, 4])
			and MpQuickLoadoutC.load_for(uid2, h20b) == [3, 1, 2]
			and MpQuickLoadoutC.load_for(UID, h20) == [2, 3, 4])
	check("geldig bestand maakt geen corrupt-backup",
			not FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH))
	MpQuickLoadoutC.erase_for(uid2)
	MpQuickLoadoutC.erase_for(UID)


func _boot(cls: String, lv: int, uid := UID) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var h := _hero(cls, lv, uid)
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, h, true)
	MpQuickLoadoutC.note_local_uid(uid)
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
	var shud: Node = SomHudC.new()
	shud.arena = arena
	arena.add_child(shud)
	arena.hud = shud
	var sess := Session.new()
	sess.is_host = true
	add_child(sess)
	sess.set_process(false)
	var roster: Array = [{"slot": 0, "uid": uid, "hero_id": MpClassDataC.base_hero(cls),
			"controller": "local", "room_code": "KAMER", "x": 64, "y": 80}]
	arena.setup_coop(sess, roster, 0)
	return {"arena": arena, "session": sess, "room": room, "hero": h}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _host_tests() -> void:
	MpQuickLoadoutC.save_for(UID, _hero("mage", 20, UID), [4, 2, 3])
	var pack := _boot("mage", 20, UID)
	var arena: SomArena = pack["arena"]
	var q: Control = arena.mp_ensure_quick_skills()
	check("snelknoppen-control bestaat in MP", q != null)
	var ents: Array = q.entries() if q != null else []
	check("entries() volgt de gekozen slots [4,2,3], niet altijd 1,2,3",
			ents.size() == 3 and int(ents[0]["idx"]) == 4 and int(ents[1]["idx"]) == 2 and int(ents[2]["idx"]) == 3)
	check("MpSkillRules: vuur vrij, vuurbal niet (lv 20)",
			MpSkillRulesC.unlocked(pack["hero"], "vuur") and not MpSkillRulesC.unlocked(pack["hero"], "vuurbal"))
	var r_bad := arena.mp_cast(0, "vuurbal", -1)
	check("host mp_cast weigert niet-vrijgespeelde skill (vuurbal → leeg)", r_bad == "")
	_drop(pack)
	MpQuickLoadoutC.erase_for(UID)
	MpQuickLoadoutC.note_local_uid("")


func _panel_tests() -> void:
	var store := MpStoreC.new()
	store.load_profile()
	# leeg slot 0
	if store.has_slot(0):
		store.clear_slot(0)
	var made: Dictionary = store.create_slot(0, "Pax", "mage")
	check("testpersonage in MpStore", bool(made.get("ok", false)) and store.has_slot(0))
	# zet level 20 in progress zodat 4 skills vrij zijn — via save_for gebruiken we hero_from_slot.
	# hero_from_slot leest progress (default lv 1). We injecteren een held in de panel na setup.
	var panel: CanvasLayer = SwapPanel.new()
	# eerst een lv-20 held bewaren zodat het paneel die toont: we patchen progress niet
	# (bestaande tests/schema). Paneel krijgt de store-held; we overschrijven _hero na setup.
	panel.setup(store, 0)
	var h20 := _hero("mage", 20, str(store.get_slot(0).get("uid", "")))
	h20["name"] = "Pax"
	panel._hero = h20
	panel._uid = str(h20.get("uid", ""))
	panel._slots = MpQuickLoadoutC.default_slots(h20)
	add_child(panel)
	await get_tree().process_frame
	await get_tree().process_frame
	var all_big := true
	var n_btn := 0
	for b in panel.find_children("*", "Button", true, false):
		n_btn += 1
		var r: Rect2 = (b as Button).get_global_rect()
		# custom_minimum_size is gezet; na layout moet minstens één zijde >= TOUCH, beide na reset
		all_big = all_big and (b as Button).custom_minimum_size.y >= UiTouchC.TOUCH_MIN
	check("paneel: knoppen tikhoogte >= TOUCH_MIN (25) (%d knoppen)" % n_btn,
			n_btn >= 3 + 1 and all_big)  # 3 slots + back (+ skills)
	check("paneel: 3 slot-knoppen + Back", panel._slot_buttons.size() == 3 and panel.find_child("Back", true, false) != null)
	# wissel via de API van het paneel
	panel._on_slot_pressed(0)
	panel._on_skill_pressed(4)
	check("paneel: slot 0 gewisseld naar 4 en opgeslagen",
			panel._slots[0] == 4 and MpQuickLoadoutC.load_for(panel._uid, h20)[0] == 4)
	check("paneel: hint 'Saved.' na geslaagde opslag", panel._hint.text == "Saved.")
	var dir := _shots_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		_hide_title()
		await _shot(dir.path_join("mp_quick_swap_panel.png"))
		# tweede: slot gekozen
		panel._on_slot_pressed(1)
		await get_tree().process_frame
		await _shot(dir.path_join("mp_quick_swap_pick.png"))
	# Ná de screenshots, zodat die het paneel na de geslaagde wissel tonen.
	# save_for false (ongeldige uid): slots in de sessie terugzetten, geen unsaved UI.
	var before: Array = panel._slots.duplicate()
	var real_uid: String = str(panel._uid)
	panel._uid = "x"
	panel._on_slot_pressed(0)
	panel._on_skill_pressed(1)
	check("paneel: hint 'Could not save.' als save_for false teruggeeft",
			panel._hint.text == "Could not save.")
	check("paneel: _slots teruggezet bij mislukte opslag",
			panel._slots == before and int(panel._slots[0]) == 4)
	check("paneel: schijf ongewijzigd na mislukte opslag",
			MpQuickLoadoutC.load_for(real_uid, h20) == [4, 2, 3])
	panel._uid = real_uid
	# Corrupte file: herstel (backup + vers v1), daarna slaagt de opslag.
	MpStoreC._ensure_mp_dir()
	var pcf := FileAccess.open(MpQuickLoadoutC.PATH, FileAccess.WRITE)
	check("corrupte quick_slots.json voor paneelherstel geschreven", pcf != null)
	if pcf != null:
		pcf.store_string("{\"version\":0,\"chars\":{}}")
		pcf.close()
	panel._on_slot_pressed(0)
	panel._on_skill_pressed(1)
	check("paneel: na corrupt-herstel 'Saved.' en slots op schijf",
			panel._hint.text == "Saved." and int(panel._slots[0]) == 1
			and MpQuickLoadoutC.load_for(panel._uid, h20)[0] == 1
			and FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.CORRUPT_PATH))
	panel._on_back()
	await get_tree().process_frame
	if store.has_slot(0):
		MpQuickLoadoutC.erase_for(str(store.get_slot(0).get("uid", "")))
		store.clear_slot(0)


func _solo_tests() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	MpQuickLoadoutC.note_local_uid("")
	var solo := SomArena.new()
	add_child(solo)
	solo.set_process(false)
	var shud: Node = SomHudC.new()
	shud.arena = solo
	solo.add_child(shud)
	solo.hud = shud
	await get_tree().process_frame
	check("solo: geen snelknoppen", solo.mp_ensure_quick_skills() == null and not solo.coop_mode)
	check("solo: geen wisselpaneel in de HUD", shud.find_child("MpQuickSwapPanel", true, false) == null)
	solo.free()


func _shots_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			return str(a).substr(8)
	return ""


func _shot(path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	check("screenshot %s (%dx%d)" % [path.get_file(), img.get_width(), img.get_height()], err == OK)


func _hide_title() -> void:
	var cs := get_tree().current_scene
	if cs == null or cs == self:
		return
	if cs is CanvasItem:
		(cs as CanvasItem).visible = false
	for n in cs.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false

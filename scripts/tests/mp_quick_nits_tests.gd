extends Node
## Review-nits #621 (bc-19968591): salvage van geldige uid-entries bij corrupt
## herstel, en erase_for op een corrupt bestand (quarantaine + vers v1).
## Runner-only.  godot --path . -- --mpquicknitstest

const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpQuickLoadoutC := preload("res://scripts/mp/mp_quick_loadout.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")

const UID_A := "aaaa1111"
const UID_B := "bbbb2222"

var failures := 0
var passes := 0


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
	print("=== mp_quick_nits_tests ===")
	_salvage_tests()
	_erase_tests()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _hero(uid: String) -> Dictionary:
	var h := BuilderC.build_hero(0, "mage", "P0", {"lv": 20, "eq": MpClassDataC.starter_gear("mage")})
	h["uid"] = uid
	return h


func _wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MpQuickLoadoutC.CORRUPT_PATH))


func _write_path(body: String) -> bool:
	MpStoreC._ensure_mp_dir()
	var f := FileAccess.open(MpQuickLoadoutC.PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(body)
	f.close()
	return true


func _v1_chars() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpQuickLoadoutC.PATH))
	if not (data is Dictionary):
		return {}
	var chars: Variant = (data as Dictionary).get("chars", {})
	return chars if chars is Dictionary else {}


func _salvage_tests() -> void:
	var ha := _hero(UID_A)
	var hb := _hero(UID_B)
	_wipe()
	var body := "{\"version\":0,\"chars\":{\"%s\":[4,2,3],\"%s\":[3,1,2],\"x\":[1,2,3],\"cccc3333\":\"nope\"}}" % [UID_A, UID_B]
	check("parsebare corrupte file (version 0, twee geldige uids) geschreven", _write_path(body))
	check("save_for herstelt en slaagt", MpQuickLoadoutC.save_for(UID_A, ha, [2, 3, 4]))
	check("backup is byte-identiek aan de corrupte file",
			FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH)
			and FileAccess.get_file_as_string(MpQuickLoadoutC.CORRUPT_PATH) == body)
	var v1: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpQuickLoadoutC.PATH))
	check("vers bestand is v1", v1 is Dictionary and int((v1 as Dictionary).get("version", 0)) == 1)
	check("huidige uid heeft de nieuwe slots", MpQuickLoadoutC.load_for(UID_A, ha) == [2, 3, 4])
	check("andere geldige uid is gered", MpQuickLoadoutC.load_for(UID_B, hb) == [3, 1, 2])
	var chars := _v1_chars()
	check("ongeldige uid en niet-array-entry niet gered",
			not chars.has("x") and not chars.has("cccc3333") and chars.size() == 2)
	var first_bak: PackedByteArray = FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH)
	check("tweede corrupte file (version 99, beide uids) geschreven",
			_write_path("{\"version\":99,\"chars\":{\"%s\":[1,2,3],\"%s\":[4,2,3]}}" % [UID_A, UID_B]))
	check("tweede save_for herstel slaagt", MpQuickLoadoutC.save_for(UID_A, ha, [4, 2, 3]))
	check("bestaande backup blijft byte-identiek",
			FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH) == first_bak)
	check("tweede herstel houdt de andere uid", MpQuickLoadoutC.load_for(UID_B, hb) == [4, 2, 3])
	# Parsebaar als JSON maar geen object: niets te redden (zelfde als kapotte JSON).
	_wipe()
	check("niet-object JSON geschreven", _write_path("[1,2,3]"))
	check("save_for herstelt ook zonder te redden entries", MpQuickLoadoutC.save_for(UID_A, ha, [4, 2, 3]))
	check("geen-object: vers v1 alleen met de opgeslagen uid",
			MpQuickLoadoutC.load_for(UID_A, ha) == [4, 2, 3]
			and _v1_chars().size() == 1
			and FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH)
			and FileAccess.get_file_as_string(MpQuickLoadoutC.CORRUPT_PATH) == "[1,2,3]")
	# Geldig v1: geen quarantaine, andere uid blijft.
	_wipe()
	check("save_for op geldig v1 houdt andere uid en maakt geen backup",
			MpQuickLoadoutC.save_for(UID_A, ha, [4, 2, 3])
			and MpQuickLoadoutC.save_for(UID_B, hb, [3, 1, 2])
			and MpQuickLoadoutC.save_for(UID_A, ha, [2, 3, 4])
			and MpQuickLoadoutC.load_for(UID_B, hb) == [3, 1, 2]
			and not FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH))
	_wipe()


func _erase_tests() -> void:
	var ha := _hero(UID_A)
	var hb := _hero(UID_B)
	_wipe()
	var body := "{\"version\":0,\"chars\":{\"%s\":[4,2,3],\"%s\":[3,1,2]}}" % [UID_A, UID_B]
	check("corrupte file voor erase_for geschreven", _write_path(body))
	MpQuickLoadoutC.erase_for(UID_A)
	check("erase_for op corrupt: backup aangemaakt, niet overschreven-logica (eerste copy)",
			FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH)
			and FileAccess.get_file_as_string(MpQuickLoadoutC.CORRUPT_PATH) == body)
	check("erase_for op corrupt schrijft vers v1 zonder gewiste uid",
			int((JSON.parse_string(FileAccess.get_file_as_string(MpQuickLoadoutC.PATH)) as Dictionary)
					.get("version", 0)) == 1
			and MpQuickLoadoutC.load_for(UID_A, ha) == [1, 2, 3]
			and MpQuickLoadoutC.load_for(UID_B, hb) == [3, 1, 2]
			and not _v1_chars().has(UID_A))
	var first_bak: PackedByteArray = FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH)
	check("tweede corrupte file voor erase_for geschreven",
			_write_path("{\"version\":99,\"chars\":{\"%s\":[2,3,4],\"%s\":[4,2,3]}}" % [UID_A, UID_B]))
	MpQuickLoadoutC.erase_for(UID_B)
	check("tweede erase_for laat eerste backup byte-identiek",
			FileAccess.get_file_as_bytes(MpQuickLoadoutC.CORRUPT_PATH) == first_bak)
	check("tweede erase_for schrijft alsnog vers v1 (B weg, A gered)",
			MpQuickLoadoutC.load_for(UID_B, hb) == [1, 2, 3]
			and MpQuickLoadoutC.load_for(UID_A, ha) == [2, 3, 4]
			and not _v1_chars().has(UID_B))
	# Geldig v1: erase is gewoon wissen, geen quarantaine.
	_wipe()
	check("geldig v1 klaarzetten",
			MpQuickLoadoutC.save_for(UID_A, ha, [4, 2, 3])
			and MpQuickLoadoutC.save_for(UID_B, hb, [3, 1, 2]))
	MpQuickLoadoutC.erase_for(UID_A)
	check("erase_for op geldig bestand: geen backup, andere uid blijft",
			not FileAccess.file_exists(MpQuickLoadoutC.CORRUPT_PATH)
			and MpQuickLoadoutC.load_for(UID_A, ha) == [1, 2, 3]
			and MpQuickLoadoutC.load_for(UID_B, hb) == [3, 1, 2])
	_wipe()

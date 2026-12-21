class_name MpStore
extends RefCounted
## MP-personages persistent in user://mp/characters.json. Geen migratie van online_profile.json (D3).
## Zelfde slot-schema als het legacy OnlineProfile (LAN); writes alleen onder user://mp/ (nooit verhaal-slots).
## Fase 14a: MP-code leest constanten/helpers hier; OnlineProfile blijft de schema-bron tot 14b/LAN-uitfasering.

signal profile_changed(index: int)

const OnlineProfile := preload("res://scripts/online/online_profile.gd")

const PATH := "user://mp/characters.json"
## MP-split fase 6: voortgang per personage (MpProgress), zelfde map en atomische schrijfweg.
const PROGRESS_PATH := "user://mp/progress.json"
## Host-eigen MP-beloningen die save_failed gaven (S-4): overleeft een app-kill.
const PENDING_PATH := "user://mp/pending_rewards.json"
const QUICK_SLOTS_PATH := "user://mp/quick_slots.json"
const QUICK_SLOTS_CORRUPT_PATH := "user://mp/quick_slots.corrupt.json"
const SLOT_COUNT := OnlineProfile.SLOT_COUNT
const NAME_MAX := OnlineProfile.NAME_MAX
const UID_HEX := OnlineProfile.UID_HEX
const LOOK_VERSION := OnlineProfile.LOOK_VERSION
const LOOK_BYTES := OnlineProfile.LOOK_BYTES
const LOOK_KEYS := OnlineProfile.LOOK_KEYS
const LOOK_MAX := OnlineProfile.LOOK_MAX
const CLASS_INFO := OnlineProfile.CLASS_INFO
const MAX_GRANTS := OnlineProfile.MAX_GRANTS

## Alleen runner (cooponlymenutest): lees legacy online_profile.json als mp-bestand ontbreekt (geen schrijfmigratie).
static var allow_legacy_read := false

var _slots: Array = [null, null, null]
var _geladen := false
var _beschermd := false
var _backup_volg := 0


static func role_for(class_id: String) -> String:
	return OnlineProfile.role_for(class_id)


static func base_hero_for(class_id: String) -> String:
	return OnlineProfile.base_hero_for(class_id)


static func default_look() -> Dictionary:
	return OnlineProfile.default_look()


static func encode_look(look: Dictionary) -> PackedByteArray:
	return OnlineProfile.encode_look(look)


static func decode_look(data: PackedByteArray) -> Dictionary:
	return OnlineProfile.decode_look(data)


func load_profile() -> Dictionary:
	_ensure_mp_dir()
	_geladen = true
	if not FileAccess.file_exists(PATH):
		if allow_legacy_read and FileAccess.file_exists(OnlineProfile.PATH):
			var legacy := FileAccess.get_file_as_bytes(OnlineProfile.PATH)
			var oud := OnlineProfile._beoordeel_bytes(legacy)
			if bool(oud.get("ok", false)):
				_slots = (oud.get("slots", _lege_slots()) as Array).duplicate(true)
				return OnlineProfile._goed()
		_slots = _lege_slots()
		return OnlineProfile._goed()
	var ruw := FileAccess.get_file_as_bytes(PATH)
	var oordeel := OnlineProfile._beoordeel_bytes(ruw)
	if bool(oordeel.get("ok", false)):
		_slots = (oordeel.get("slots", _lege_slots()) as Array).duplicate(true)
		return OnlineProfile._goed()
	_backup_ruw(ruw)
	_slots = _lege_slots()
	_beschermd = true
	return OnlineProfile._fout(str(oordeel.get("reason", "corrupt")))


func document() -> Dictionary:
	_ensure_loaded()
	return OnlineProfile._document_van(_slots)


func has_slot(index: int) -> bool:
	_ensure_loaded()
	return index >= 0 and index < SLOT_COUNT and _slots[index] != null


func get_slot(index: int) -> Dictionary:
	_ensure_loaded()
	if not has_slot(index):
		return {}
	return (_slots[index] as Dictionary).duplicate(true)


func create_slot(index: int, avatar_name: String, class_id: String, look: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	if _beschermd:
		return OnlineProfile._fout("io")
	if index < 0 or index >= SLOT_COUNT:
		return OnlineProfile._fout("index")
	if _slots[index] != null:
		return OnlineProfile._fout("occupied")
	var naam := avatar_name.strip_edges()
	if not OnlineProfile._naam_ok(naam):
		return OnlineProfile._fout("name")
	var klasse := class_id.strip_edges().to_lower()
	if not OnlineProfile.CLASS_INFO.has(klasse):
		return OnlineProfile._fout("class")
	var gebruik := OnlineProfile.default_look() if look.is_empty() else look
	if not OnlineProfile._look_ok(gebruik):
		return OnlineProfile._fout("look")
	var uid := _nieuwe_uid()
	if uid == "":
		return OnlineProfile._fout("io")
	var slot := _maak_slot(uid, naam, klasse, OnlineProfile._canon_look(gebruik))
	var vorige = _slots[index]
	_slots[index] = slot
	if not _opslaan():
		_slots[index] = vorige
		return OnlineProfile._fout("io")
	profile_changed.emit(index)
	return OnlineProfile._goed({"slot": slot.duplicate(true)})


func clear_slot(index: int) -> Dictionary:
	_ensure_loaded()
	if _beschermd:
		return OnlineProfile._fout("io")
	if index < 0 or index >= SLOT_COUNT:
		return OnlineProfile._fout("index")
	if _slots[index] == null:
		return OnlineProfile._goed()
	var vorige = _slots[index]
	_slots[index] = null
	if not _opslaan():
		_slots[index] = vorige
		return OnlineProfile._fout("io")
	profile_changed.emit(index)
	return OnlineProfile._goed()


func _ensure_loaded() -> void:
	if _geladen:
		return
	load_profile()


func _lege_slots() -> Array:
	return [null, null, null]


func _maak_slot(uid: String, naam: String, klasse: String, look: Dictionary) -> Dictionary:
	return OnlineProfile._maak_slot_static(uid, naam, klasse, look, 0, [], 0, 0, [])


func _nieuwe_uid() -> String:
	var crypto := Crypto.new()
	for _poging in 8:
		var b := crypto.generate_random_bytes(4)
		if b.size() != OnlineProfile.UID_HEX / 2:
			continue
		var uid := b.hex_encode().to_lower()
		if OnlineProfile._uid_ok(uid) and _uid_vrij(uid):
			return uid
	return ""


func _uid_vrij(uid: String) -> bool:
	for s in _slots:
		if s is Dictionary and str(s.get("uid", "")) == uid:
			return false
	return true


func _opslaan() -> bool:
	if _beschermd:
		return false
	_ensure_mp_dir()
	var tekst := JSON.stringify(OnlineProfile._document_van(_slots), "  ")
	return _schrijf_tekst(PATH, tekst)


func _backup_ruw(ruw: PackedByteArray) -> String:
	var doel := PATH + ".bak"
	if FileAccess.file_exists(doel):
		_backup_volg += 1
		doel = "user://mp/characters.%d_%d.bak" % [Time.get_ticks_msec(), _backup_volg]
	return doel if _schrijf_bytes(doel, ruw) else ""


static func _ensure_mp_dir() -> void:
	var abs := ProjectSettings.globalize_path("user://mp")
	if not DirAccess.dir_exists_absolute(abs):
		DirAccess.make_dir_recursive_absolute(abs)


static func pad_toegestaan(path: String) -> bool:
	return _pad_ok(path)


static func _pad_ok(path: String) -> bool:
	if path in OnlineProfile.VERBODEN_PADEN or path.contains("..") or path.contains("\\"):
		return false
	if path == PATH or path == PATH + ".tmp":
		return true
	if path == PROGRESS_PATH or path == PROGRESS_PATH + ".tmp":
		return true
	if path == PENDING_PATH or path == PENDING_PATH + ".tmp":
		return true
	if path == QUICK_SLOTS_PATH or path == QUICK_SLOTS_PATH + ".tmp":
		return true
	if path == QUICK_SLOTS_CORRUPT_PATH or path == QUICK_SLOTS_CORRUPT_PATH + ".tmp":
		return true
	var rest := ""
	if path.begins_with("user://mp/characters.") and path.ends_with(".bak.tmp"):
		rest = path.trim_prefix("user://mp/characters.").trim_suffix(".bak.tmp")
	elif path.begins_with("user://mp/characters.") and path.ends_with(".bak"):
		rest = path.trim_prefix("user://mp/characters.").trim_suffix(".bak")
	else:
		return false
	if rest == "json":
		return true
	if rest.is_empty():
		return false
	for i in rest.length():
		var c := rest.unicode_at(i)
		if not ((c >= 48 and c <= 57) or c == 95):
			return false
	return true


static func _verwijder(path: String) -> void:
	if not _pad_ok(path):
		push_error("MpStore wist geen vreemd pad: %s" % path)
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _schrijf_bytes(path: String, data: PackedByteArray) -> bool:
	if not _pad_ok(path):
		push_error("MpStore weigert pad: %s" % path)
		return false
	var tmp := path + ".tmp"
	_verwijder(tmp)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.flush()
	var fout := f.get_error()
	f.close()
	if fout != OK:
		_verwijder(tmp)
		return false
	return _vervang(tmp, path)


static func _schrijf_tekst(path: String, tekst: String) -> bool:
	if not _pad_ok(path):
		push_error("MpStore weigert pad: %s" % path)
		return false
	var tmp := path + ".tmp"
	_verwijder(tmp)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(tekst)
	f.flush()
	var fout := f.get_error()
	f.close()
	if fout != OK:
		_verwijder(tmp)
		return false
	if FileAccess.get_file_as_string(tmp) != tekst:
		_verwijder(tmp)
		return false
	return _vervang(tmp, path)


static func _vervang(tmp: String, path: String) -> bool:
	if not _pad_ok(tmp) or not _pad_ok(path):
		push_error("MpStore weigert pad: %s" % path)
		return false
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		_verwijder(tmp)
		return false
	return true
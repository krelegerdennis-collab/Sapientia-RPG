extends RefCounted
class_name MpQuickLoadout
## MP-snelknop-bezetting per personage (uid). Standaard de eerste 3 vrijgespeelde skills
## (BESLUIT Dennis 02-12 08:37, zoals doorgegeven door RPG FORGE).
## Persistent in user://mp/quick_slots.json via MpStore (#605-pad); characters.json onaangeroerd.
## Niet in het gevecht: het wisselpaneel zit op het titel-personagescherm.

const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")

const PATH := MpStoreC.QUICK_SLOTS_PATH
const CORRUPT_PATH := MpStoreC.QUICK_SLOTS_CORRUPT_PATH
const FORMAT_VERSION := 1
const SLOT_COUNT := 3
const EMPTY := 0

## Laatst gekozen lokaal personage (titel → run), zodat entries() de loadout vindt zonder uid op de held.
static var local_uid := ""


static func note_local_uid(uid: String) -> void:
	local_uid = uid.strip_edges().to_lower()


static func class_of(hero: Dictionary) -> String:
	return MpSkillRulesC.class_of(hero)


static func skill_id_at(hero: Dictionary, cast_idx: int) -> String:
	if cast_idx < 1 or cast_idx > MpSkillRulesC.CAST_IDX_MAX:
		return ""
	var list := MpClassDataC.skills(class_of(hero))
	if cast_idx > list.size():
		return ""
	return str((list[cast_idx - 1] as Dictionary).get("id", ""))


## Eerste SLOT_COUNT vrijgespeelde skills in klasse-volgorde, als 1-based index (0 = leeg).
## Heeft een personage minder dan 3 vrijgespeelde skills, dan is de rest leeg
## en toont de HUD evenveel knoppen als er vrijgespeelde zijn (entries() slaat 0 over).
static func default_slots(hero: Dictionary) -> Array:
	var out: Array = []
	var list := MpClassDataC.skills(class_of(hero))
	for i in list.size():
		if out.size() >= SLOT_COUNT:
			break
		var id := str((list[i] as Dictionary).get("id", ""))
		if MpSkillRulesC.unlocked(hero, id):
			out.append(i + 1)
	while out.size() < SLOT_COUNT:
		out.append(EMPTY)
	return out


## Geldig: unieke vrijgespeelde indices, geen gaten, evenveel gevulde slots als default.
## Gedeeltelijk leeg (bv. [1, 0, 0] bij 3+ vrijgespeelde) is ongeldig; sanitize valt
## terug op default (eerste 3 vrijgespeelde). Lege slots alleen achteraan, en alleen
## als default ook niet vol is (minder dan 3 vrijgespeelde skills).
static func is_clean(hero: Dictionary, slots: Array) -> bool:
	if slots.size() != SLOT_COUNT:
		return false
	var seen := {}
	var filled := 0
	var seen_empty := false
	for v in slots:
		if not (v is int or v is float):
			return false
		var n := int(v)
		if n == EMPTY:
			seen_empty = true
			continue
		if seen_empty:
			return false
		if n < 1 or n > MpSkillRulesC.CAST_IDX_MAX or seen.has(n):
			return false
		var id := skill_id_at(hero, n)
		if id == "" or not MpSkillRulesC.unlocked(hero, id):
			return false
		seen[n] = true
		filled += 1
	var expected := 0
	for v in default_slots(hero):
		if int(v) != EMPTY:
			expected += 1
	return filled == expected


## Ongeldige/verouderde/dubbele/te-lege waarden → volledige default.
static func sanitize(hero: Dictionary, raw: Variant) -> Array:
	var slots: Array = []
	if raw is Array:
		for v in raw:
			slots.append(int(v) if (v is int or v is float) else EMPTY)
	while slots.size() < SLOT_COUNT:
		slots.append(EMPTY)
	if slots.size() > SLOT_COUNT:
		slots = slots.slice(0, SLOT_COUNT)
	if is_clean(hero, slots):
		return slots
	return default_slots(hero)


static func resolved(uid: String, hero: Dictionary) -> Array:
	var id := uid.strip_edges().to_lower()
	if id == "":
		id = local_uid
	if id == "":
		id = str(hero.get("uid", "")).to_lower()
	if id == "":
		return default_slots(hero)
	return load_for(id, hero)


static func load_for(uid: String, hero: Dictionary) -> Array:
	var all := load_all()
	var rec: Variant = (all.get("chars", {}) as Dictionary).get(uid.strip_edges().to_lower(), null)
	if rec == null:
		return default_slots(hero)
	return sanitize(hero, rec)


static func save_for(uid: String, hero: Dictionary, slots: Array) -> bool:
	var clean_uid := uid.strip_edges().to_lower()
	if not _uid_ok(clean_uid):
		return false
	var clean := sanitize(hero, slots)
	var all := load_all()
	# Alleen bij reason=="corrupt": een geldig v1-bestand wordt nooit in quarantaine gezet of gewist.
	if not bool(all.get("ok", true)) and str(all.get("reason", "")) == "corrupt":
		# Backup naar quick_slots.corrupt.json (bestaande backup niet overschrijven),
		# daarna vers v1-bestand met geredde geldige uid-entries, zodat de speler
		# niet permanent op "Could not save." vastzit en andere personages niet kwijtraakt.
		if not _quarantine_corrupt():
			return false
		all = {"ok": true, "chars": all.get("chars", {})}
	var chars: Dictionary = all.get("chars", {})
	chars[clean_uid] = clean
	return _save(chars)


static func erase_for(uid: String) -> void:
	var clean_uid := uid.strip_edges().to_lower()
	if clean_uid == "":
		return
	var all := load_all()
	# Alleen bij reason=="corrupt": geldig v1 nooit in quarantaine. Zelfde regels als save_for.
	if not bool(all.get("ok", true)):
		if str(all.get("reason", "")) != "corrupt":
			return
		if not _quarantine_corrupt():
			return
		var recovered: Dictionary = all.get("chars", {})
		recovered.erase(clean_uid)
		_save(recovered)
		return
	var chars: Dictionary = all.get("chars", {})
	if chars.erase(clean_uid):
		_save(chars)


## Zet slot (0..2) op cast_idx. Al in een andere slot: wissel. Niet vrijgespeeld: ongewijzigd.
## Maakt geen slot leeg: een wissel naar een lege doel-slot wordt geweigerd.
static func assign(hero: Dictionary, current: Array, slot_i: int, cast_idx: int) -> Array:
	var slots := sanitize(hero, current)
	if slot_i < 0 or slot_i >= SLOT_COUNT:
		return slots
	var id := skill_id_at(hero, cast_idx)
	if id == "" or not MpSkillRulesC.unlocked(hero, id):
		return slots
	var other := -1
	for i in slots.size():
		if i != slot_i and int(slots[i]) == cast_idx:
			other = i
			break
	if other >= 0:
		var tmp: int = int(slots[slot_i])
		# Geen slot leegmaken: wissel met een lege doel-slot zou de andere legen.
		if tmp == EMPTY:
			return slots
		slots[slot_i] = cast_idx
		slots[other] = tmp
	else:
		slots[slot_i] = cast_idx
	return slots


static func load_all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"ok": true, "chars": {}}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (data is Dictionary) or int((data as Dictionary).get("version", 0)) != FORMAT_VERSION:
		return {"ok": false, "chars": _salvage_chars(data), "reason": "corrupt"}
	var chars_v: Variant = (data as Dictionary).get("chars", {})
	if not (chars_v is Dictionary):
		return {"ok": false, "chars": {}, "reason": "corrupt"}
	var out := {}
	for k in (chars_v as Dictionary).keys():
		var uid := str(k).to_lower()
		if not _uid_ok(uid):
			continue
		out[uid] = (chars_v as Dictionary)[k]
	return {"ok": true, "chars": out}


## Geldige uid-entries uit een verder corrupte file. Alleen als JSON een
## Dictionary is met een chars-Dictionary: bij kapotte JSON geeft parse_string
## geen Dictionary (geen parse-boom), en valt er niets te redden.
static func _salvage_chars(data: Variant) -> Dictionary:
	if not (data is Dictionary):
		return {}
	var chars_v: Variant = (data as Dictionary).get("chars", {})
	if not (chars_v is Dictionary):
		return {}
	var out := {}
	for k in (chars_v as Dictionary).keys():
		var uid := str(k).to_lower()
		if not _uid_ok(uid):
			continue
		var rec: Variant = (chars_v as Dictionary)[k]
		if not (rec is Array):
			continue
		out[uid] = rec
	return out


## Zet een corrupte quick_slots.json opzij. Bestaande backup niet overschrijven
## (de eerste is genoeg; een nieuwere corrupte file heeft weinig waarde).
## Daarna schrijft save_for alsnog een vers v1-bestand.
static func _quarantine_corrupt() -> bool:
	if not FileAccess.file_exists(PATH):
		return true
	if FileAccess.file_exists(CORRUPT_PATH):
		return true
	var ruw := FileAccess.get_file_as_bytes(PATH)
	MpStoreC._ensure_mp_dir()
	if not MpStoreC._schrijf_bytes(CORRUPT_PATH, ruw):
		return false
	return FileAccess.get_file_as_bytes(CORRUPT_PATH) == ruw


static func _save(chars: Dictionary) -> bool:
	MpStoreC._ensure_mp_dir()
	return MpStoreC._schrijf_tekst(PATH, JSON.stringify({"version": FORMAT_VERSION, "chars": chars}, "  "))


static func _uid_ok(uid: String) -> bool:
	return MpProgressC._uid_ok(uid)


## Held-dict (mp_class, level, skills, uid) uit een MpStore-slot + progress.json.
static func hero_from_slot(slot: Dictionary) -> Dictionary:
	var row := MpProgressC.with_progress(slot)
	var c := MpCharacterC.from_slot(row)
	var cls := c.class_id
	var lv := int(c.level)
	return {
		"uid": c.uid,
		"mp_class": cls,
		"class": cls,
		"level": lv,
		"name": c.name,
		"skills": MpClassDataC.skill_ids_at(cls, lv),
	}

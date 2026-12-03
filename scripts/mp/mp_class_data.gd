extends RefCounted
class_name MpClassData
## MP-split fase 5: klasse-data voor MP-helden (D1/D6: geen story-helden, eigen stats/skills).
## Bron = RPG COMBAT, ongewijzigd gekopieerd (zoals doorgegeven door RPG FORGE):
##   data/mp/statgroei.json      { <klasse>: {lv:[1..30], max_hp:[30], …, agi:[30], basis, groei, rol} }, index = lv-1 (P2)
##   data/mp/klasse_skills.json  { <klasse>: [ {id, naam, unlock_lv, kosten, effect:{…}} ] } (P1)
##   data/mp/startwapens.json    { items: [ {id, naam, slot, tier, wie, atk…} ], start_per_klasse: {<klasse>: {vak: id}} } (P3/D15)
##   data/mp/merchant_gear.json  { items: [ zelfde schema, tier 2-5 ] } (fase 11 PR B: de host accepteert gekochte T2-T5)
## Velden "<x>_status" (OPEN / TEMPORARY ASSUMPTION) worden niet aangevuld; status_points() somt ze op.
## UI-namen: de Engelse "naam" uit de data (NL-namen zijn niet besloten).

const AvatarBlobC := preload("res://scripts/net/avatar_blob.gd")

const STATS_PATH := "res://data/mp/statgroei.json"
const SKILLS_PATH := "res://data/mp/klasse_skills.json"
const GEAR_PATH := "res://data/mp/startwapens.json"
## Fase 11 PR B: T2-T5 (merchant). Zelfde schema als startwapens. Ontbreekt of klopt dit bestand niet, dan blijft
## alleen T1 geldig (waarschuwing, geen fout): de host valt dan terug op het gedrag van voor fase 11.
const SHOP_GEAR_PATH := "res://data/mp/merchant_gear.json"
const SHOP_TIERS: Array[int] = [2, 3, 4, 5]
const GEAR_SLOTS: Array[String] = ["wapen", "schild", "helm", "harnas"]
const GEAR_STATS: Array[String] = ["atk", "def", "mag", "mdef", "agi"]
const FX_DIR := "res://assets/fx/skills/%s.png"
const CLASS_IDS: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]
const STAT_KEYS: Array[String] = ["max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]
const LEVEL_CAP := 30
const ROLES: Array[String] = ["Tank", "Heal", "Control", "Dps"]
const UI_CLASS := {"warrior": "Warrior", "mage": "Mage", "priest": "Priest", "psytech": "Psytech", "archer": "Archer"}

## Tier-grens op level (P3 §3.4, D15). T1 uit startwapens, T2-T5 uit merchant_gear (fase 11 PR B).
const TIER_MIN_LEVEL := {1: 1, 2: 9, 3: 14, 4: 20, 5: 25}
static var _loaded := false
static var _ok := false
static var _error := ""
static var _stats: Dictionary = {}
static var _skills: Dictionary = {}
static var _gear: Dictionary = {}
static var _starter: Dictionary = {}
## Ids uit startwapens.json (T1). _gear bevat daarnaast de T2-T5 uit merchant_gear.json.
static var _start_ids: Dictionary = {}
static var _shop_error := ""
static var _open: Array[String] = []


## Laadt beide bestanden één keer. false = een bestand klopt niet; dan is er géén klasse-data (geen half laden).
static func ensure_loaded() -> bool:
	if _loaded:
		return _ok
	_loaded = true
	_open.clear()
	var stats := _parse(STATS_PATH)
	var skills := _parse(SKILLS_PATH)
	var gear_doc := _parse(GEAR_PATH)
	if stats.is_empty() or skills.is_empty() or gear_doc.is_empty():
		_fail("bestand ontbreekt of is geen JSON-object")
		push_error("MpClassData: %s" % _error)
		return false
	if not load_from(stats, skills, gear_doc, _parse(SHOP_GEAR_PATH)):
		push_error("MpClassData: %s" % _error)
		return false
	if _shop_error != "":
		push_warning("MpClassData: %s (alleen T1 geldig)" % _shop_error)
	return true


static func _fail(err: String) -> void:
	_loaded = true
	_ok = false
	_error = err
	_open.clear()
	_stats = {}
	_skills = {}
	_gear = {}
	_starter = {}
	_start_ids = {}


## Alleen voor tests: opnieuw laden (na reset) of met andere bestanden (load_from).
static func reset() -> void:
	_loaded = false
	_ok = false
	_error = ""
	_stats = {}
	_skills = {}
	_gear = {}
	_starter = {}
	_start_ids = {}
	_shop_error = ""
	_open.clear()


## Valideert alles; bij één fout wordt niets geladen (geen half laden).
## shop_doc (optioneel, fase 11 PR B) = merchant_gear.json. Leeg of ongeldig: alleen T1, geen fout (zie shop_error()).
static func load_from(stats: Dictionary, skills: Dictionary, gear_doc: Dictionary, shop_doc: Dictionary = {}) -> bool:
	reset()
	_loaded = true
	var err := _check_stats(stats)
	if err == "":
		err = _check_skills(skills)
	var gear := {}
	var starter := {}
	if err == "":
		err = _check_gear(gear_doc, gear, starter)
	if err != "":
		_fail(err)
		return false
	var start_ids := {}
	for id in gear.keys():
		start_ids[id] = true
	if not shop_doc.is_empty():
		var shop := {}
		_shop_error = _check_shop_gear(shop_doc, gear, shop)
		if _shop_error == "":
			gear.merge(shop)
	_stats = stats
	_skills = skills
	_gear = gear
	_starter = starter
	_start_ids = start_ids
	_ok = true
	return true


## "" = merchant_gear.json is geladen (of niet meegegeven); anders waarom alleen T1 geldt.
static func shop_error() -> String:
	return _shop_error


static func last_error() -> String:
	return _error


## Alle "<x>_status"-markeringen uit de data ("pad: waarde"): OPEN en TEMPORARY ASSUMPTION (fase 10).
static func status_points() -> Array[String]:
	ensure_loaded()
	return _open.duplicate()


static func known_class(class_id: String) -> bool:
	return CLASS_IDS.has(class_id)


static func role(class_id: String) -> String:
	if not ensure_loaded() or not _stats.has(class_id):
		return ""
	return str(_stats[class_id].get("rol", ""))


## Alleen sprite-terugval tot fase 9 (D12); nooit voor stats of skills.
static func base_hero(class_id: String) -> String:
	return AvatarBlobC.base_hero(class_id)


## Stats op level L (1..30, geklemd) uit de tabel. {} als de data niet geladen is.
static func stats_at(class_id: String, level: int) -> Dictionary:
	if not ensure_loaded() or not _stats.has(class_id):
		return {}
	var i := clampi(level, 1, LEVEL_CAP) - 1
	var out := {}
	for k in STAT_KEYS:
		out[k] = int(_stats[class_id][k][i])
	return out


## Skills van een klasse (kopie). Alleen de structuur; gebruik in SomArena is fase 5b.
static func skills(class_id: String) -> Array:
	if not ensure_loaded() or not _skills.has(class_id):
		return []
	return (_skills[class_id] as Array).duplicate(true)


## spell_level = E(L) uit statgroei.json (P2 §3.4; afronding TEMPORARY ASSUMPTION). 0 = niet in de data.
static func spell_level_at(class_id: String, level: int) -> int:
	if not ensure_loaded() or not _stats.has(class_id) or not (_stats[class_id].get("spell_level") is Array):
		return 0
	return int(_stats[class_id]["spell_level"][clampi(level, 1, LEVEL_CAP) - 1])


## Engelse UI-naam uit de data ("" = onbekend).
static func skill_name(skill_id: String) -> String:
	if not ensure_loaded():
		return ""
	for c in CLASS_IDS:
		for s in _skills[c]:
			if str(s.get("id", "")) == skill_id:
				return str(s.get("naam", ""))
	return ""


static func skill_ids_at(class_id: String, level: int) -> Array[String]:
	var out: Array[String] = []
	for s in skills(class_id):
		if int(s.get("unlock_lv", 99)) <= level:
			out.append(str(s.get("id", "")))
	return out


## FX-pad volgens de afspraak, of "" als het bestand (nog) niet bestaat. Geen fout, geen waarschuwing.
static func fx_path(skill_id: String) -> String:
	var p := FX_DIR % skill_id
	return p if ResourceLoader.exists(p) else ""


## Startset (vakvolgorde wapen/schild/helm/harnas) uit startwapens.json.
static func starter_gear(class_id: String) -> Array:
	if not ensure_loaded():
		return []
	return (_starter.get(class_id, []) as Array).duplicate()


## T1 (startwapens) en T2-T5 (merchant_gear).
static func has_gear(id: String) -> bool:
	return ensure_loaded() and _gear.has(id)


## Alleen T1 uit startwapens.json (gratis start; niet te koop).
static func has_start_gear(id: String) -> bool:
	return ensure_loaded() and _start_ids.has(id)


## Item-dict in het formaat van Equipment.item (name/slot/wie/stats).
static func gear(id: String) -> Dictionary:
	if not ensure_loaded():
		return {}
	return (_gear.get(id, {}) as Dictionary).duplicate(true)


## Host-check voor de stat-sleutel: bestaat (T1-T5), klasse mag het, tier ≤ level (P3 §3.4).
static func gear_allowed(class_id: String, id: String, level: int) -> bool:
	if not has_gear(id):
		return false
	var g: Dictionary = _gear[id]
	return class_id in (g["wie"] as Array) and level >= int(TIER_MIN_LEVEL.get(int(g["tier"]), 99))


# ---------------------------------------------------------------- validatie

static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}


static func _is_int(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and float(int(v)) == v)


static func _check_stats(d: Dictionary) -> String:
	for c in CLASS_IDS:
		var row_v: Variant = d.get(c, null)
		if not (row_v is Dictionary):
			return "statgroei: klasse %s ontbreekt" % c
		var row: Dictionary = row_v
		if not (str(row.get("rol", "")) in ROLES):
			return "statgroei: %s.rol onbekend" % c
		var lv_v: Variant = row.get("lv", null)
		if not (lv_v is Array) or (lv_v as Array).size() != LEVEL_CAP:
			return "statgroei: %s.lv moet 30 levels hebben" % c
		for i in LEVEL_CAP:
			if not _is_int(lv_v[i]) or int(lv_v[i]) != i + 1:
				return "statgroei: %s.lv[%d] moet %d zijn" % [c, i, i + 1]
		for k in STAT_KEYS:
			var arr_v: Variant = row.get(k, null)
			if not (arr_v is Array) or (arr_v as Array).size() != LEVEL_CAP:
				return "statgroei: %s.%s moet 30 waarden hebben" % [c, k]
			for i in LEVEL_CAP:
				if not _is_int(arr_v[i]) or int(arr_v[i]) < 0:
					return "statgroei: %s.%s[%d] is geen geheel getal ≥ 0" % [c, k, i]
			if k == "max_hp" and int(arr_v[0]) < 1:
				return "statgroei: %s.max_hp lv 1 < 1" % c
		if row.has("spell_level"):
			var sl: Variant = row["spell_level"]
			if not (sl is Array) or (sl as Array).size() != LEVEL_CAP or not (sl as Array).all(func(x): return _is_int(x) and int(x) >= 1):
				return "statgroei: %s.spell_level moet 30 gehele getallen ≥ 1 hebben" % c
		_collect_status("statgroei/%s" % c, row)
	return ""


## Noteert elk "<x>_status"-veld (string) op dit niveau als "pad/<x>_status: waarde".
static func _collect_status(path: String, d: Dictionary) -> void:
	for key in d.keys():
		if str(key).ends_with("_status") and d[key] is String:
			_open.append("%s/%s: %s" % [path, key, d[key]])


static func _check_gear(doc: Dictionary, gear: Dictionary, starter: Dictionary) -> String:
	var items_v: Variant = doc.get("items", null)
	if not (items_v is Array) or (items_v as Array).is_empty():
		return "startwapens: items ontbreekt"
	for it_v in items_v:
		if not (it_v is Dictionary):
			return "startwapens: item is geen object"
		var it: Dictionary = it_v
		var id := str(it.get("id", ""))
		if not id.begins_with("mp_") or not _id_ok(id) or gear.has(id):
			return "startwapens: ongeldig of dubbel id '%s'" % id
		var slot := str(it.get("slot", ""))
		if not GEAR_SLOTS.has(slot):
			return "startwapens: %s.slot '%s' onbekend" % [id, slot]
		if not _is_int(it.get("tier", null)) or not TIER_MIN_LEVEL.has(int(it["tier"])):
			return "startwapens: %s.tier ongeldig" % id
		var wie_v: Variant = it.get("wie", null)
		if not (wie_v is Array) or (wie_v as Array).is_empty() or not (wie_v as Array).all(func(w): return CLASS_IDS.has(str(w))):
			return "startwapens: %s.wie moet klasse-ids bevatten" % id
		if str(it.get("naam", "")).strip_edges() == "":
			return "startwapens: %s mist naam" % id
		var out := {"name": str(it["naam"]), "slot": slot, "tier": int(it["tier"]), "wie": (wie_v as Array).map(func(w): return str(w))}
		for st in GEAR_STATS:
			if it.has(st):
				if not _is_int(it[st]):
					return "startwapens: %s.%s is geen geheel getal" % [id, st]
				out[st] = int(it[st])
		gear[id] = out
	var start_v: Variant = doc.get("start_per_klasse", null)
	if not (start_v is Dictionary):
		return "startwapens: start_per_klasse ontbreekt"
	for c in CLASS_IDS:
		var row_v: Variant = (start_v as Dictionary).get(c, null)
		if not (row_v is Dictionary) or not (row_v as Dictionary).has("wapen"):
			return "startwapens: startset %s ontbreekt of heeft geen wapen" % c
		var lijst: Array = []
		for slot in GEAR_SLOTS:
			var gid := str((row_v as Dictionary).get(slot, ""))
			if gid == "":
				continue
			if not gear.has(gid) or str(gear[gid]["slot"]) != slot or not (c in (gear[gid]["wie"] as Array)) or int(gear[gid]["tier"]) != 1:
				return "startwapens: startset %s.%s '%s' past niet" % [c, slot, gid]
			lijst.append(gid)
		for key in (row_v as Dictionary).keys():
			if not GEAR_SLOTS.has(str(key)):
				return "startwapens: startset %s heeft onbekend vak '%s'" % [c, key]
		starter[c] = lijst
	return ""


## Fase 11 PR B: T2-T5 uit merchant_gear.json, zelfde regels als _check_gear; tier 2-5, stats ≥ 0, geen T1-id.
## Alles of niets: één fout = geen enkel T2-T5-stuk.
static func _check_shop_gear(doc: Dictionary, start: Dictionary, out_gear: Dictionary) -> String:
	var items_v: Variant = doc.get("items", null)
	if not (items_v is Array) or (items_v as Array).is_empty():
		return "merchant_gear: items ontbreekt"
	for it_v in items_v:
		if not (it_v is Dictionary):
			return "merchant_gear: item is geen object"
		var it: Dictionary = it_v
		var id := str(it.get("id", ""))
		if not id.begins_with("mp_") or not _id_ok(id) or start.has(id) or out_gear.has(id):
			return "merchant_gear: ongeldig of dubbel id '%s'" % id
		var slot := str(it.get("slot", ""))
		if not GEAR_SLOTS.has(slot):
			return "merchant_gear: %s.slot '%s' onbekend" % [id, slot]
		if not _is_int(it.get("tier", null)) or not SHOP_TIERS.has(int(it["tier"])):
			return "merchant_gear: %s.tier moet 2-5 zijn" % id
		var wie_v: Variant = it.get("wie", null)
		if not (wie_v is Array) or (wie_v as Array).is_empty() or not (wie_v as Array).all(func(w): return CLASS_IDS.has(str(w))):
			return "merchant_gear: %s.wie moet klasse-ids bevatten" % id
		if str(it.get("naam", "")).strip_edges() == "":
			return "merchant_gear: %s mist naam" % id
		var out := {"name": str(it["naam"]), "slot": slot, "tier": int(it["tier"]), "wie": (wie_v as Array).map(func(w): return str(w))}
		for st in GEAR_STATS:
			if it.has(st):
				if not _is_int(it[st]) or int(it[st]) < 0:
					return "merchant_gear: %s.%s is geen geheel getal ≥ 0" % [id, st]
				out[st] = int(it[st])
		out_gear[id] = out
	return ""


static func _check_skills(d: Dictionary) -> String:
	var seen := {}
	for c in CLASS_IDS:
		var list_v: Variant = d.get(c, null)
		if not (list_v is Array) or (list_v as Array).is_empty():
			return "klasse_skills: klasse %s ontbreekt of is leeg" % c
		var prev := 0
		for s_v in list_v:
			if not (s_v is Dictionary):
				return "klasse_skills: %s heeft een rij die geen object is" % c
			var s: Dictionary = s_v
			var id := str(s.get("id", ""))
			if not _id_ok(id) or seen.has(id):
				return "klasse_skills: %s heeft ongeldig of dubbel id '%s'" % [c, id]
			seen[id] = true
			if str(s.get("naam", "")).strip_edges() == "":
				return "klasse_skills: %s/%s mist naam" % [c, id]
			var lv_v: Variant = s.get("unlock_lv", null)
			if not _is_int(lv_v) or int(lv_v) < 1 or int(lv_v) > LEVEL_CAP or int(lv_v) < prev:
				return "klasse_skills: %s/%s unlock_lv ongeldig of niet oplopend" % [c, id]
			prev = int(lv_v)
			var kosten_v: Variant = s.get("kosten", null)
			if not (kosten_v is Dictionary) or not (str((kosten_v as Dictionary).get("bron", "")) in ["wapenmeter", "mp"]):
				return "klasse_skills: %s/%s kosten.bron moet wapenmeter of mp zijn" % [c, id]
			if str(kosten_v["bron"]) == "mp" and (not _is_int(kosten_v.get("waarde", null)) or int(kosten_v["waarde"]) < 0):
				return "klasse_skills: %s/%s MP-kosten ongeldig" % [c, id]
			var eff_v: Variant = s.get("effect", null)
			if not (eff_v is Dictionary) or not (str((eff_v as Dictionary).get("soort", "")) in ["techniek", "spreuk"]):
				return "klasse_skills: %s/%s effect.soort moet techniek of spreuk zijn" % [c, id]
			_collect_status("klasse_skills/%s/%s/kosten" % [c, id], kosten_v)
			_collect_status("klasse_skills/%s/%s/effect" % [c, id], eff_v)
			if str(s.get("fx", "")) == "OPEN":
				_open.append("klasse_skills/%s/%s/fx: OPEN" % [c, id])
	return ""


static func _id_ok(id: String) -> bool:
	if id.is_empty() or id.length() > 32:
		return false
	for i in id.length():
		var ch := id.unicode_at(i)
		if not ((ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57) or ch == 95):
			return false
	return true

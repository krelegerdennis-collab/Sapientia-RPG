extends RefCounted
class_name MpStatKey
## MP-split fase 5: stat-sleutel in HELLO/ROSTER-rij {"lv": int, "eq": [gear-id]} (PLAN §4).
## De host controleert: level 1..30 en geldige gear-ids. Ongeldig → lv 1 zonder gear.
## Additief veld binnen protocol v2: een peer zonder fase 5 negeert de sleutel (geen versie-bump,
## zie docs/mp_split/PHASE5.md).

const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")

const MAX_GEAR := 4
const GEAR_ID_MAX := 40

## Alleen voor tests: vervangt MpClassData.gear_allowed (class_id, gear_id, level) -> bool.
static var gear_checker: Callable = Callable()


static func fallback() -> Dictionary:
	return {"lv": MpCharacterC.LEVEL_MIN, "eq": []}


static func sanitize(class_id: String, raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return fallback()
	var d: Dictionary = raw
	var lv_v: Variant = d.get("lv", null)
	var lv := -1
	if lv_v is int:
		lv = lv_v
	elif lv_v is float and is_finite(lv_v) and float(int(lv_v)) == lv_v:
		lv = int(lv_v)
	if lv < MpCharacterC.LEVEL_MIN or lv > MpCharacterC.LEVEL_CAP:
		return fallback()
	var eq_v: Variant = d.get("eq", [])
	if not (eq_v is Array) or (eq_v as Array).size() > MAX_GEAR:
		return fallback()
	var eq: Array = []
	for g in eq_v:
		if not (g is String) or not _id_ok(g) or eq.has(g):
			return fallback()
		var allowed := bool(gear_checker.call(class_id, g, lv)) if gear_checker.is_valid() \
				else MpClassDataC.gear_allowed(class_id, g, lv)
		if not allowed:
			return fallback()
		eq.append(g)
	var out := {"lv": lv, "eq": eq}
	# Fase 6 (D16): optioneel colo_best per modus, geklemd 0..10; onbekende modi vallen weg.
	var cb := _colo_best(d.get("cb", null))
	if not cb.is_empty():
		out["cb"] = cb
	return out


static func _colo_best(raw: Variant) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	for m in ["easy", "normal", "hard"]:
		var v: Variant = (raw as Dictionary).get(m, 0)
		var n := 0
		if v is int:
			n = v
		elif v is float and is_finite(v) and float(int(v)) == v:
			n = int(v)
		n = clampi(n, 0, 10)
		if n > 0:
			out[m] = n
	return out


static func _id_ok(id: String) -> bool:
	if id.length() < 4 or id.length() > GEAR_ID_MAX or not id.begins_with("mp_"):
		return false
	for i in id.length():
		var c := id.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95):
			return false
	return true

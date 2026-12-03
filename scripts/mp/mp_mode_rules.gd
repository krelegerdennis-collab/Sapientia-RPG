extends RefCounted
class_name MpModeRules
## MP-split fase 10: dungeon-modi in MP (D13, P8/D15). Pure regels, geen scène, geen balanswaarden.
## - Normal opent na Easy verdieping 10, Hard na Normal verdieping 10 (D13), uit `best_floor[modus]` (MpProgress).
## - Hard start op de hoogste rustvloer r met L*(eff r) <= laagste level van de menselijke stoelen (P8 §3).
## Zie docs/mp_split/PHASE10.md.

const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpColoRulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")

const MODE_EASY := "easy"
const MODE_NORMAL := "normal"
const MODE_HARD := "hard"
## D13: modus -> [vorige modus, verdieping die je daar gehaald moet hebben].
const UNLOCK_AFTER := {"normal": ["easy", 10], "hard": ["normal", 10]}

## Wie beslist in een party?
## TEMPORARY ASSUMPTION (Forge, 2026-12-03): het progress-record van de HOST beslist (RULE_HOST), zoals bij de
## Colosseum-unlock. Forge legt dit samen met de Colosseum-unlock aan Dennis voor: zie docs/mp_split/PHASE10.md,
## "Wacht op Dennis". RULE_ALL (elke mens moet het hebben) staat klaar; daarvoor moet elke gast zijn
## best_floor meesturen (stat-sleutel "bf", nog niet op de lijn), anders is RULE_ALL voor gasten altijd dicht.
const RULE_HOST := "host"
const RULE_ALL := "all"
const PARTY_RULE := RULE_HOST


static func known(mode: String) -> bool:
	return mode == MODE_EASY or UNLOCK_AFTER.has(mode)


## best_floor = {modus: hoogste gehaalde verdieping}. Easy is altijd open; onbekend = dicht.
static func unlocked(mode: String, best_floor: Variant) -> bool:
	if mode == MODE_EASY:
		return true
	if not UNLOCK_AFTER.has(mode) or not (best_floor is Dictionary):
		return false
	var need: Array = UNLOCK_AFTER[mode]
	return _int((best_floor as Dictionary).get(str(need[0]), 0)) >= int(need[1])


static func unlocked_for_record(mode: String, record: Variant) -> bool:
	if not (record is Dictionary):
		return mode == MODE_EASY
	return unlocked(mode, (record as Dictionary).get("best_floor", {}))


## Party-regel. rows = lobby.slots; host_record = MpProgress.record(host-uid).
## RULE_ALL leest per menselijke gast-rij stat.bf (optioneel; ontbreekt = dicht).
static func party_unlocked(mode: String, rows: Array, host_record: Variant, rule: String = PARTY_RULE) -> bool:
	if not unlocked_for_record(mode, host_record):
		return false
	if rule != RULE_ALL or mode == MODE_EASY:
		return true
	for row_v in rows:
		if not (row_v is Dictionary) or not MpColoRulesC.seat_is_paid(row_v):
			continue
		var row: Dictionary = row_v
		if str(row.get("wire_controller", row.get("controller", ""))) == "local":
			continue
		var stat: Variant = row.get("stat", {})
		var bf: Variant = (stat as Dictionary).get("bf", null) if stat is Dictionary else null
		if not unlocked(mode, bf):
			return false
	return true


## Laagste level van de menselijke stoelen (stat.lv uit de roster; ontbreekt = 1). Geen mensen = 1.
## Vertrouwen: stat.lv komt uit de HELLO van de gast (MpStatKey: host klemt op 1..30). Een gast kan hiermee de
## Hard-startvloer beïnvloeden; zelfde vertrouwensmodel als de andere roster-stats (casual co-op, PLAN R9).
static func min_human_level(rows: Array) -> int:
	var lo := -1
	for row_v in rows:
		if not (row_v is Dictionary) or not MpColoRulesC.seat_is_paid(row_v):
			continue
		var stat: Variant = (row_v as Dictionary).get("stat", {})
		var lv := MpCharacterC.LEVEL_MIN
		if stat is Dictionary:
			lv = clampi(_int((stat as Dictionary).get("lv", MpCharacterC.LEVEL_MIN)), MpCharacterC.LEVEL_MIN, MpCharacterC.LEVEL_CAP)
		lo = lv if lo < 0 else mini(lo, lv)
	return maxi(MpCharacterC.LEVEL_MIN, lo)


## Startverdieping (P8 §3): Hard = hoogste rustvloer r (< laatste verdieping) met L*(eff r) <= min_level, anders 1.
## Easy/Normal: altijd 1. Leest alleen bestaande tabellen (OnlineDlsModes.is_rest, MpRewardRules.l_star/eff_mp).
static func start_floor(mode: String, min_level: int) -> int:
	if mode != MODE_HARD:
		return 1
	var best := 1
	var n := MpRewardRulesC.floors(mode)
	for r in range(1, n):
		if not OnlineDlsModes.is_rest(mode, r):
			continue
		if MpRewardRulesC.l_star(MpRewardRulesC.eff_mp(mode, r)) <= float(min_level):
			best = r
	return best


## HOOK (COMBAT vraag 3, PHASE7_PREP): extra herstel tussen rustvloeren op Normal/Hard. Nog niet besloten,
## dus 0 = niets. Niemand past dit nu toe; COMBAT vult de waarde en de run-scène roept het dan aan.
static func between_floor_heal_pct(_mode: String, _floor_no: int) -> int:
	return 0


static func _int(v: Variant) -> int:
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return 0

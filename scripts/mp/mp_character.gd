extends RefCounted
class_name MpCharacter
## MP-split fase 5: één MP-personage (PLAN §4). Los van de story: geen story-held, geen story-naam.
## Start lv 1 (D4), cap 30, goud 0 en tas max 20 soorten (D7). Persistentie van level/exp/equip/tas
## loopt via MpStore + reward-ACK (fase 6); hier alleen het model en de stat-sleutel.

const AvatarBlobC := preload("res://scripts/net/avatar_blob.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")

const LEVEL_MIN := 1
const LEVEL_CAP := 30
const BAG_MAX_KINDS := 20
const BAG_MAX_STACK := 99
## Vakken in MP (P3 §3.3): benen/laarzen/accessoire blijven leeg.
const EQUIP_SLOTS: Array[String] = ["wapen", "schild", "helm", "harnas"]

var uid := ""
var name := ""
var class_id := ""
var look: Dictionary = {}
var level := LEVEL_MIN
var exp_total := 0
var equip: Dictionary = {}
var bag: Dictionary = {}
var gold := 0
var profile_exp := 0
var best_floor: Dictionary = {}
## D16 (fase 6): hoogste ge-ACKte Colosseum-golf per modus. Alleen een host-bundel zet hem.
var colo_best: Dictionary = {}
var runs := 0
var unlocks: Array = []
var applied_grants: Array = []


func _init() -> void:
	equip = empty_equip()


static func empty_equip() -> Dictionary:
	var out := {}
	for s in EQUIP_SLOTS:
		out[s] = ""
	return out


## EXP voor level L (zelfde curve als solo: 15 × (L−1)²); boven de cap telt niets meer (P2/D15).
static func exp_cap() -> int:
	return GameDataC.exp_for_level(LEVEL_CAP)


static func clamp_level(lv: int) -> int:
	return clampi(lv, LEVEL_MIN, LEVEL_CAP)


## Uit een MpStore-slot. Velden die (nog) niet in de slot staan krijgen de startwaarde.
static func from_slot(slot: Dictionary) -> MpCharacter:
	var c := MpCharacter.new()
	c.uid = str(slot.get("uid", ""))
	c.name = str(slot.get("name", ""))
	var klasse := str(slot.get("class", slot.get("class_id", ""))).to_lower()
	c.class_id = klasse if AvatarBlobC.known_class(klasse) else ""
	var lk: Variant = slot.get("look", {})
	c.look = (lk as Dictionary).duplicate(true) if lk is Dictionary else {}
	c.level = clamp_level(_int(slot.get("level", LEVEL_MIN), LEVEL_MIN))
	c.exp_total = clampi(_int(slot.get("exp", 0), 0), 0, exp_cap())
	var eq: Variant = slot.get("equip", null)
	if eq is Dictionary:
		for s in EQUIP_SLOTS:
			c.equip[s] = str((eq as Dictionary).get(s, ""))
	else:
		# Nog geen opgeslagen uitrusting: startwapen + T1-harnas van de klasse (D5, P3/D15).
		for g in MpClassDataC.starter_gear(c.class_id):
			var slot_id := str(MpClassDataC.gear(str(g)).get("slot", ""))
			if c.equip.has(slot_id):
				c.equip[slot_id] = str(g)
	var tas: Variant = slot.get("bag", {})
	if tas is Dictionary:
		for id in (tas as Dictionary).keys():
			c.bag_add(str(id), _int((tas as Dictionary)[id], 0))
	c.gold = maxi(0, _int(slot.get("gold", 0), 0))
	c.profile_exp = maxi(0, _int(slot.get("profile_exp", 0), 0))
	var seen: Variant = slot.get("stats_seen", {})
	if seen is Dictionary:
		c.runs = maxi(0, _int((seen as Dictionary).get("runs", 0), 0))
	var bf: Variant = slot.get("best_floor", {})
	if bf is Dictionary:
		c.best_floor = (bf as Dictionary).duplicate()
	var cb: Variant = slot.get("colo_best", {})
	if cb is Dictionary:
		c.colo_best = (cb as Dictionary).duplicate()
	for key in ["unlocks", "applied_grants"]:
		var arr: Variant = slot.get(key, [])
		if arr is Array:
			c.set(key, (arr as Array).duplicate())
	return c


static func _int(v: Variant, fallback: int) -> int:
	if v is int:
		return v
	if v is float and is_finite(v) and float(int(v)) == v:
		return int(v)
	return fallback


## EXP erbij binnen de cap; alles boven exp_for_level(30) vervalt (P2 open keuze 3, D15).
## Level-ups tijdens de run horen bij fase 6 (D8); dit houdt alleen exp en level consistent.
func add_exp(amount: int) -> void:
	if amount <= 0:
		return
	exp_total = mini(exp_total + amount, exp_cap())
	while level < LEVEL_CAP and exp_total >= GameDataC.exp_for_level(level + 1):
		level += 1


func bag_kinds() -> int:
	return bag.size()


## false = 21e soort (D7) of ongeldige invoer. Stapel max BAG_MAX_STACK.
func bag_add(id: String, n: int) -> bool:
	if id == "" or n <= 0:
		return false
	if not bag.has(id) and bag.size() >= BAG_MAX_KINDS:
		return false
	bag[id] = mini(BAG_MAX_STACK, int(bag.get(id, 0)) + n)
	return true


func bag_remove(id: String, n: int) -> bool:
	if n <= 0 or int(bag.get(id, 0)) < n:
		return false
	var rest := int(bag[id]) - n
	if rest <= 0:
		bag.erase(id)
	else:
		bag[id] = rest
	return true


## Stat-sleutel voor de roster (PLAN §4): alleen wat elke peer nodig heeft om dezelfde held te bouwen.
func stat_key() -> Dictionary:
	var eq: Array = []
	for s in EQUIP_SLOTS:
		var id := str(equip.get(s, ""))
		if id != "":
			eq.append(id)
	var key := {"lv": level, "eq": eq}
	# Fase 6 (D16): colo_best gaat mee in de sleutel; de host leest het uit de roster. Leeg = weggelaten.
	if not colo_best.is_empty():
		key["cb"] = colo_best.duplicate()
	return key


func to_dict() -> Dictionary:
	return {
		"uid": uid, "name": name, "class": class_id, "look": look.duplicate(true),
		"level": level, "exp": exp_total, "equip": equip.duplicate(), "bag": bag.duplicate(),
		"gold": gold, "profile_exp": profile_exp, "best_floor": best_floor.duplicate(),
		"runs": runs, "unlocks": unlocks.duplicate(), "applied_grants": applied_grants.duplicate(),
	}

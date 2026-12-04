extends RefCounted
## MP-split fase 8: gegevens voor het MP-personagescherm (stats, uitrusting per vak, tas). Puur model, geen UI, geen opslag.
## Geen eigen getallen: stats = wat de run bouwt (MpPartyBuilder.build_hero uit de stat-sleutel: P2/P3-tabel + gear uit
## startwapens.json en merchant_gear.json); EXP = dezelfde curve als solo (GameData.exp_for_level); tasgrens = MpCharacter.
## Uitrusten loopt via MpMerchantRules.equip (zelfde klasse-/tier-poort als de merchant), opslaan via MpProgress.save_shop.

const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")

const SLOT_NAMES := {"wapen": "Weapon", "schild": "Shield", "helm": "Helm", "harnas": "Armor"}
## Zelfde labels als de merchant (AGI, niet SPD); volgorde zoals Equipment.stats().
const STAT_NAMES := {"atk": "ATK", "def": "DEF", "mag": "MAG", "mdef": "MDEF", "agi": "AGI"}
const STAT_ORDER: Array[String] = ["atk", "def", "mag", "mdef", "agi"]


## De held zoals de run hem bouwt (zelfde sleutel als HELLO/ROSTER). {} bij een onbekende klasse.
static func hero(c: MpCharacter) -> Dictionary:
	return MpPartyBuilderC.build_hero(0, c.class_id, c.name, c.stat_key())


static func class_name_of(class_id: String) -> String:
	return str(MpClassDataC.UI_CLASS.get(class_id, ""))


## Regels voor het stats-tabblad: [{key, label, value, bonus}] in de volgorde HP, MP, ATK, DEF, MAG, MDEF, AGI.
## bonus = effectieve waarde min basis (uitrusting); 0 voor HP/MP.
static func stat_lines(c: MpCharacter) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var h := hero(c)
	if h.is_empty():
		return out
	out.append({"key": "max_hp", "label": "HP", "value": int(h["max_hp"]), "bonus": 0})
	out.append({"key": "max_mp", "label": "MP", "value": int(h["max_mp"]), "bonus": 0})
	var base: Dictionary = h["base"]
	for s in STAT_ORDER:
		out.append({"key": s, "label": str(STAT_NAMES[s]), "value": int(h.get(s, 0)), "bonus": int(h.get(s, 0)) - int(base.get(s, 0))})
	return out


## Preview-delta bij een gekozen tas-stuk: {stat: nieuw - gedragen} voor hetzelfde vak, alleen stats
## die in de item-data van een van beide stukken niet-nul zijn. Leeg als het geen gear is.
## Getallen komen uit MpMerchantRules.item (startwapens.json / merchant_gear.json), geen eigen waarden.
static func slot_delta(c: MpCharacter, selected_id: String) -> Dictionary:
	var it := Rules.item(selected_id)
	if it.is_empty():
		return {}
	var worn := Rules.item(str(c.equip.get(str(it.get("slot", "")), "")))
	var out := {}
	for s in STAT_ORDER:
		var d := int(it.get(s, 0)) - int(worn.get(s, 0))
		if d != 0:
			out[s] = d
	return out


## Zichtbare delta-tekst: "+27" of "-5"; leeg bij 0.
static func delta_text(d: int) -> String:
	if d == 0:
		return ""
	return "%s%d" % ["+" if d > 0 else "", d]


## EXP-regel: "EXP 120 / 240" tot level 30, daarna "EXP MAX" (EXP boven de cap vervalt, P2/D15).
static func exp_text(c: MpCharacter) -> String:
	if c.level >= MpCharacterC.LEVEL_CAP:
		return "EXP MAX"
	return "EXP %d / %d" % [c.exp_total, GameDataC.exp_for_level(c.level + 1)]


## "EXP-waarde" voor de statrij: "120/960" tot level 30, daarna "MAX".
static func exp_value(c: MpCharacter) -> String:
	if c.level >= MpCharacterC.LEVEL_CAP:
		return "MAX"
	return "%d/%d" % [c.exp_total, GameDataC.exp_for_level(c.level + 1)]


## Vakken die deze klasse gebruikt (uit de startset: Warrior heeft een schild, de rest niet), in vakvolgorde.
static func class_slots(class_id: String) -> Array[String]:
	var seen := {}
	for g in MpClassDataC.starter_gear(class_id):
		seen[str(MpClassDataC.gear(str(g)).get("slot", ""))] = true
	var out: Array[String] = []
	for s in MpCharacterC.EQUIP_SLOTS:
		if seen.has(s):
			out.append(s)
	return out


## "ATK 20  DEF 3" uit de gear-data (alleen niet-nul stats).
static func gear_stats(id: String) -> String:
	var it := Rules.item(id)
	var parts: Array[String] = []
	for s in STAT_ORDER:
		if int(it.get(s, 0)) != 0:
			parts.append("%s %d" % [str(STAT_NAMES[s]), int(it[s])])
	return "  ".join(parts)


## Tasregels: [{id, name, count, gear, tier, slot}], gear eerst (op tier), dan de rest op id. Gedragen stukken staan niet in de tas.
static func bag_rows(c: MpCharacter) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in c.bag.keys():
		var id := str(k)
		var it := Rules.item(id)
		out.append({"id": id, "name": str(it.get("name", id)), "count": int(c.bag[k]), "gear": not it.is_empty(),
				"tier": int(it.get("tier", 0)), "slot": str(it.get("slot", ""))})
	out.sort_custom(func(a, b):
		if bool(a["gear"]) != bool(b["gear"]):
			return bool(a["gear"])
		if int(a["tier"]) != int(b["tier"]):
			return int(a["tier"]) < int(b["tier"])
		return str(a["id"]) < str(b["id"]))
	return out


static func bag_text(c: MpCharacter) -> String:
	return "Bag %d/%d" % [c.bag_kinds(), MpCharacterC.BAG_MAX_KINDS]


## Engelse naam uit GameData.ITEMS (bestaande data, niet gewijzigd). Geen id als de naam ontbreekt.
const UNKNOWN_ITEM := "Unknown item"


static func item_data(id: String) -> Dictionary:
	var it = GameDataC.ITEMS.get(id, {})
	return (it as Dictionary).duplicate() if it is Dictionary else {}


static func bag_item_name(id: String) -> String:
	var n := str(item_data(id).get("name", "")).strip_edges()
	return n if n != "" else UNKNOWN_ITEM


## Tweede regel: bestaande Engelse desc, anders "Consumable" + effect uit de item-data. Leeg bij onbekend id
## (de hint "Not equipment." blijft de enige keer).
static func bag_item_detail(id: String) -> String:
	var it := item_data(id)
	if it.is_empty():
		return ""
	var desc := str(it.get("desc", "")).strip_edges()
	if desc != "":
		return desc
	return _consumable_line(it)


static func _consumable_line(it: Dictionary) -> String:
	var parts: Array[String] = []
	if int(it.get("heal_hp", 0)) != 0:
		parts.append("HP %d" % int(it["heal_hp"]))
	if int(it.get("heal_mp", 0)) != 0:
		parts.append("MP %d" % int(it["heal_mp"]))
	return "Consumable" if parts.is_empty() else "Consumable  " + "  ".join(parts)

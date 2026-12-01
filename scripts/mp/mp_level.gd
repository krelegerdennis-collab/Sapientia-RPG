extends RefCounted
class_name MpLevel
## MP-split fase 6 (D8): live EXP en level-up van een stoel-held tijdens de run.
## Geen growth-ints (die zijn in MP leeg): bij een nieuw level komen de stats opnieuw uit
## MpClassData.stats_at (P2 §3.5). max_hp/max_mp stijgen met het verschil, hp/mp mee (KO blijft 0).
## Cap 30 en het modusplafond (Easy 10 / Normal 20 / Hard 30, D15): EXP erboven vervalt.

const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const Equipment := preload("res://scripts/equipment.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const MSG_LEVEL := "%s is now level %d!"


## Telt EXP bij hero["exp"] (geklemd op het modusplafond) en zet levels. {gained, levels, messages, unlocked}.
## unlocked = nieuw ontgrendelde skill-ids (MpPartyBuilder.sync_hero, interface voor 5b).
static func grant_exp(hero: Dictionary, amount: int, mode: String) -> Dictionary:
	var out := {"gained": 0, "levels": 0, "messages": [] as Array[String], "unlocked": [] as Array[String]}
	if hero.is_empty() or amount <= 0:
		return out
	var cur := int(hero.get("exp", 0))
	var gain := MpRewardRulesC.exp_gain(mode, cur, amount)
	if gain <= 0:
		return out
	hero["exp"] = cur + gain
	out["gained"] = gain
	var before := int(hero.get("level", 1))
	var target := MpRewardRulesC.level_for_exp(int(hero["exp"]), MpRewardRulesC.mode_level_cap(mode))
	if target > before:
		out["unlocked"] = set_level(hero, target)
		out["levels"] = target - before
		var msgs: Array[String] = out["messages"]
		for lv in range(before + 1, target + 1):
			msgs.append(MSG_LEVEL % [str(hero.get("name", "?")), lv])
	return out


## Zet het level (1..30) en herrekent stats uit de tabel. hp/mp stijgen met het verschil.
## exp_total < 0 laat hero["exp"] staan (behalve als het onder de levelgrens valt).
## Geeft de nieuw ontgrendelde skill-ids terug (MpPartyBuilder.sync_hero).
static func set_level(hero: Dictionary, level: int, exp_total: int = -1) -> Array[String]:
	var cls := str(hero.get("mp_class", ""))
	var lv := clampi(level, 1, MpRewardRulesC.LEVEL_CAP)
	if exp_total >= 0:
		hero["exp"] = exp_total
	hero["exp"] = maxi(int(hero.get("exp", 0)), GameDataC.exp_for_level(lv))
	if int(hero.get("level", 0)) == lv and hero.has("base"):
		return [] as Array[String]
	var st := MpClassDataC.stats_at(cls, lv)
	hero["level"] = lv
	if st.is_empty():
		return [] as Array[String]
	var base: Dictionary = hero.get("base", {})
	for s in Equipment.stats():
		base[s] = int(st.get(s, base.get(s, 0)))
	hero["base"] = base
	hero["pool_hp"] = int(st["max_hp"])
	hero["pool_mp"] = int(st["max_mp"])
	var fresh := MpPartyBuilderC.sync_hero(hero)
	Equipment.refresh(hero)
	return fresh

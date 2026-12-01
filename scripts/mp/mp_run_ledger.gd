extends RefCounted
class_name MpRunLedger
## MP-split fase 6 (PLAN §5): run-ledger per stoel in MpSession.ledger. Alleen de host schrijft.
## Kills tellen EXP/goud/drops hier op (niet in GameState of de story-save). Bij een vloer-clear
## en bij het run-einde gaat het ledger van een stoel als bundel de deur uit (D9) en begint opnieuw.
## Elke held krijgt het volle EXP- en goudbedrag (P8); EXP gaat live op de stoel-held (D8).

const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpLevelC := preload("res://scripts/mp/mp_level.gd")


static func empty_entry() -> Dictionary:
	return {"exp": 0, "gold": 0, "items": {}}


static func entry(session: MpSession, seat: int) -> Dictionary:
	if session == null:
		return empty_entry()
	var e: Variant = session.ledger.get(seat, null)
	if not (e is Dictionary):
		e = empty_entry()
		session.ledger[seat] = e
	return e


## Kill op vloer f: elke stoel-held krijgt EXP (live, met plafond) en goud in zijn ledger.
## {exp, gold, messages, unlocked}: exp/gold = basisbedrag van de kill; messages = level-up regels;
## unlocked = {stoel: [nieuw ontgrendelde skill-ids]} (alleen stoelen met een nieuwe skill; interface voor 5b).
static func credit_kill(session: MpSession, mode: String, f: int, troops: int, boss_kill: bool) -> Dictionary:
	var exp := MpRewardRulesC.kill_exp(mode, f, troops, boss_kill)
	var gold := MpRewardRulesC.kill_gold(mode, f, troops, boss_kill)
	var msgs: Array[String] = []
	var unlocked := {}
	if session == null:
		return {"exp": exp, "gold": gold, "messages": msgs, "unlocked": unlocked}
	for seat in _seat_ids(session):
		var e := entry(session, seat)
		var res := MpLevelC.grant_exp(session.seat_hero(seat), exp, mode)
		e["exp"] = int(e["exp"]) + int(res["gained"])
		e["gold"] = mini(MpRewardRulesC.MAX_GOLD_DELTA, int(e["gold"]) + gold)
		msgs.append_array(res["messages"])
		if not (res["unlocked"] as Array).is_empty():
			unlocked[seat] = res["unlocked"]
	return {"exp": exp, "gold": gold, "messages": msgs, "unlocked": unlocked}


## Drop: elke stoel krijgt hem in zijn ledger (eigen tas, max 20 soorten; check bij toepassen).
static func credit_item(session: MpSession, id: String, n: int = 1) -> void:
	if session == null or n <= 0 or not MpRewardRulesC._item_id_ok(id):
		return
	for seat in _seat_ids(session):
		var items: Dictionary = entry(session, seat)["items"]
		if not items.has(id) and items.size() >= MpRewardRulesC.MAX_ITEM_KINDS:
			continue
		items[id] = mini(MpRewardRulesC.MAX_ITEM_STACK, int(items.get(id, 0)) + n)


## Vloer-clear: het kisten-deel (30%) van het goudbudget erbij voor elke stoel.
static func credit_floor_clear(session: MpSession, mode: String, f: int) -> int:
	var gold := MpRewardRulesC.floor_clear_gold(mode, f)
	if session == null:
		return gold
	for seat in _seat_ids(session):
		var e := entry(session, seat)
		e["gold"] = mini(MpRewardRulesC.MAX_GOLD_DELTA, int(e["gold"]) + gold)
	return gold


## Haalt het ledger van een stoel leeg en geeft het "mp"-veld van de bundel terug.
static func take_mp(session: MpSession, seat: int, mode: String, f: int, colo_wave: int = 0) -> Dictionary:
	var e := entry(session, seat)
	var hero := session.seat_hero(seat) if session != null else {}
	var mp := {
		"mode": mode,
		"floor": f,
		"exp": int(e["exp"]),
		"gold": int(e["gold"]),
		"items": (e["items"] as Dictionary).duplicate(),
		"level": clampi(int(hero.get("level", 1)), 1, MpRewardRulesC.LEVEL_CAP),
		"colo_wave": colo_wave,
	}
	if session != null:
		session.ledger[seat] = empty_entry()
	return mp


## Host-drop of "terug naar lobby" midden op een vloer: niet-geclearde voortgang vervalt (§6).
static func discard(session: MpSession) -> void:
	if session != null:
		session.ledger.clear()


static func _seat_ids(session: MpSession) -> Array:
	var out: Array = session.seats.keys()
	out.sort()
	return out

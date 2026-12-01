extends RefCounted
class_name MpPartyBuilder
## MP-split fase 5: bouwt deterministisch de held-dict per stoel uit klasse + stat-sleutel (PLAN §4).
## Elke peer bouwt uit dezelfde roster dezelfde helden. Geen GameData.HEROES voor stats/skills (D1/D6);
## base_hero alleen als sprite-terugval (tot fase 9). Naam = personage-naam, nooit een story-naam.

const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const Equipment := preload("res://scripts/equipment.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")


## Held voor één stoel. stat = ruwe stat-sleutel (wordt opnieuw gevalideerd). {} bij onbekende klasse.
static func build_hero(seat: int, class_id: String, display_name: String, stat: Variant) -> Dictionary:
	if not MpClassDataC.known_class(class_id) or not MpClassDataC.ensure_loaded():
		return {}
	var key := MpStatKeyC.sanitize(class_id, stat)
	var lv := int(key["lv"])
	var st := MpClassDataC.stats_at(class_id, lv)
	var h := {
		"id": MpSessionC.seat_hero_id(seat),
		"seat": seat,
		"base_hero": MpClassDataC.base_hero(class_id),
		"mp_class": class_id,
		"class": str(MpClassDataC.UI_CLASS.get(class_id, "")),
		"role": MpClassDataC.role(class_id),
		"name": display_name,
		"equip_type": class_id,
		"level": lv,
		"exp": GameDataC.exp_for_level(lv),
		"max_hp": int(st["max_hp"]),
		"max_mp": int(st["max_mp"]),
		"hp": int(st["max_hp"]),
		"mp": int(st["max_mp"]),
		"pool_hp": int(st["max_hp"]),
		"pool_mp": int(st["max_mp"]),
		"spells": [],
		"skills": MpClassDataC.skill_ids_at(class_id, lv),
		# Live level-up herberekent uit de tabel (fase 6, P2 §3.5); geen growth-ints optellen.
		"growth": {},
	}
	# P2 §3.4: spreukkracht op E(L); afronding TEMPORARY ASSUMPTION (statgroei.json). Gebruik in DamageCalc = fase 5b.
	var sl := MpClassDataC.spell_level_at(class_id, lv)
	if sl > 0:
		h["spell_level"] = sl
	var base := {}
	for s in Equipment.stats():
		base[s] = int(st.get(s, 0))
	h["base"] = base
	h["equip"] = Equipment.empty_equip()
	for g in key["eq"]:
		h["equip"][str(MpClassDataC.gear(str(g)).get("slot", ""))] = str(g)
	Equipment.refresh(h)
	h["hp"] = h["max_hp"]
	h["mp"] = h["max_mp"]
	return h


## Fase 6 → 5b-interface (P5b_SPEC §7 I6-1): na een level-up skills en spell_level van het huidige level
## op de held zetten; geeft de NIEUW ontgrendelde skill-ids terug (voor toast/FX). Idempotent: een tweede
## aanroep op hetzelfde level geeft []. Alleen data; geen skill-logica, cooldowns of "spells" (dat is 5b).
static func sync_hero(hero: Dictionary) -> Array[String]:
	var cls := str(hero.get("mp_class", ""))
	var lv := clampi(int(hero.get("level", 1)), MpCharacterC.LEVEL_MIN, MpCharacterC.LEVEL_CAP)
	var old: Array = hero.get("skills", []) if hero.get("skills", []) is Array else []
	var now := MpClassDataC.skill_ids_at(cls, lv)
	var fresh: Array[String] = []
	for id in now:
		if not old.has(id):
			fresh.append(id)
	hero["skills"] = now
	var sl := MpClassDataC.spell_level_at(cls, lv)
	if sl > 0:
		hero["spell_level"] = sl
	return fresh


## Startsleutel voor een nieuw personage: lv 1 + P3-startuitrusting.
static func starter_key(class_id: String) -> Dictionary:
	return {"lv": MpCharacterC.LEVEL_MIN, "eq": MpClassDataC.starter_gear(class_id)}


## Gemiddeld menselijk level (afgerond naar beneden, min 1) voor AI-stoelen (PLAN §4).
static func ai_level(rows: Array) -> int:
	var total := 0
	var n := 0
	for r in rows:
		if not (r is Dictionary) or _controller(r) == Protocol.CTRL_AI:
			continue
		total += int(MpStatKeyC.sanitize(_class(r), r.get("stat", null))["lv"])
		n += 1
	return maxi(MpCharacterC.LEVEL_MIN, total / n) if n > 0 else MpCharacterC.LEVEL_MIN


## Alle stoelen uit lobby-rijen (slots van LanLobby: seat/slot, class/class_id, name, stat, controller).
## Mensen: hun gevalideerde sleutel. AI: gemiddeld menselijk level + startuitrusting.
static func build_seats(rows: Array) -> Dictionary:
	var out := {}
	var ai_lv := ai_level(rows)
	for r in rows:
		if not (r is Dictionary):
			continue
		var seat := int(r.get("seat", r.get("slot", -1)))
		if seat < 0 or seat >= Protocol.MAX_PLAYERS or out.has(seat):
			continue
		var cls := _class(r)
		var stat: Variant = r.get("stat", null)
		if _controller(r) == Protocol.CTRL_AI:
			var eq := MpClassDataC.starter_gear(cls).filter(func(g): return MpClassDataC.gear_allowed(cls, str(g), ai_lv))
			stat = {"lv": ai_lv, "eq": eq}
		var h := build_hero(seat, cls, str(r.get("name", r.get("display_name", ""))), stat)
		if not h.is_empty():
			out[seat] = h
	return out


## Vult de sessie: alle stoelen + de eigen held als player.party[0].
static func fill_session(session: MpSession, rows: Array, local_seat: int) -> void:
	session.seats.clear()
	var built := build_seats(rows)
	for seat in built.keys():
		session.set_seat_hero(int(seat), built[seat], int(seat) == local_seat)


static func _class(r: Dictionary) -> String:
	return str(r.get("class", r.get("class_id", "")))


static func _controller(r: Dictionary) -> String:
	return str(r.get("wire_controller", r.get("controller", "")))

extends RefCounted
class_name MpHubReset
## Fase 7, COMBAT #619 `MP_FASE7_ARCHIVE_GATE.md` §5.2 (Dennis 2-12-2026 14:46):
## bij terugkeer naar Archive Gate én bij START_GAME van de volgende run:
## HP/MP vol, KO weg, iframes/status/zones weg, `_mp_state` leeg, CoopRevive-teller 0.
## Persistent blijft wat fase 6 al bewaart (level, EXP, goud, tas, uitrusting, best_floor, …).
## `begin_run` zet de teller al op 0 bij een nieuwe run; in de hub is er geen teller nodig.
## `_mp_state` / iframes / zones leven op SomArena. apply_game_state(arena) roept
## clear_combat_ephemera ook op het echte hub- en START_GAME-pad (niet alleen in tests).

const CoopReviveC := preload("res://scripts/coop/coop_revive.gd")

const HERO_EPHEMERA: PackedStringArray = [
	"ko", "down", "iframes", "status", "zones", "bleed_ticks", "bleed_expired",
]


static func apply_session(session: MpSession) -> void:
	if session == null:
		return
	for seat in session.seats.keys():
		heal_hero(session.seat_hero(int(seat)))
	if session.player != null:
		for h in session.player.party:
			if h is Dictionary:
				heal_hero(h)


static func apply_game_state(arena: Variant = null) -> void:
	if not GameState.in_mp() or GameState.mp == null:
		return
	apply_session(GameState.mp)
	var rows: Array = []
	for seat in GameState.mp.seats.keys():
		var hero: Dictionary = GameState.mp.seat_hero(int(seat))
		if not hero.is_empty():
			rows.append(hero)
	reset_revives(rows)
	clear_combat_ephemera(arena)


static func heal_hero(hero: Dictionary) -> void:
	if hero.is_empty():
		return
	var max_hp := int(hero.get("max_hp", hero.get("hp", 0)))
	var max_mp := int(hero.get("max_mp", hero.get("mp", 0)))
	hero["hp"] = max_hp
	hero["mp"] = max_mp
	if hero.has("pool_hp"):
		hero["pool_hp"] = max_hp
	if hero.has("pool_mp"):
		hero["pool_mp"] = max_mp
	for key in HERO_EPHEMERA:
		hero.erase(key)
	hero["revives"] = 0


static func reset_revives(rows: Array) -> void:
	CoopReviveC.begin_run(rows)


## §5.2: `_mp_state` leeg (meter 0, spell-CD 0, Bulwark 0, taunt weg), iframes en zones weg.
static func clear_combat_ephemera(arena: Variant) -> void:
	clear_arena_mp_state(arena)
	if not (arena is Object):
		return
	if "iframes" in arena:
		arena.iframes = {}
	if "combat_zones" in arena and arena.combat_zones != null and arena.combat_zones.has_method("clear_all"):
		arena.combat_zones.clear_all()


static func clear_arena_mp_state(arena: Variant) -> void:
	if arena is Object and "_mp_state" in arena:
		arena._mp_state = {}
	elif arena is Dictionary:
		(arena as Dictionary)["_mp_state"] = {}

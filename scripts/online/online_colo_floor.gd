class_name OnlineColoFloor
extends RefCounted
## P5 Colosseum PR B: de arena van een co-op circuit. Eén open zaal (geen uitgangen, kisten, rustpunt,
## warper of koopman), getekend met dezelfde tegel-tekens als de DLS-generator (Gen._render), zodat
## OnlineDlsRoom/DungeonRoom hem zonder nieuwe tegels of art bouwt. Vijanden komen per golf van
## MpColoDirector; de kamer start leeg. Alleen MP: de solo-arena (scripts/arena/*) komt hier niet langs.
##
## Kamer-dict (zelfde schema als OnlineDlsFloor.build): layout/spawns/exits/monsters/chests/theme/tier,
## plus online_dls=true (SomArena.enemy_stats schaalt dan via OnlineDlsFloor.action_stats op "floor"),
## online_colo=true, online_mode, online_mode_floor=1, online_eff.

const Gen := preload("res://scripts/dungeon/dungeon100_generator.gd")
const Content := preload("res://scripts/dungeon/dungeon100_content.gd")
const MpColoRulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const MpColoDataC := preload("res://scripts/mp/mp_colo_data.gd")

const W := 24
const H := 15
## Binnenvloer: x 2..W-3, y 3..H-3 (bovenaan 3 rijen muur: top, voorkant boven, voorkant onder).
const INNER := Rect2i(2, 3, W - 4, H - 5)
const SPAWN := Vector2i(W / 2, H - 4)
const SPAWN_NAME := "ingang"
const ROOM_PREFIX := "online_colo_"


static func room_id(mode: String, seed: int) -> String:
	return "%s%s_%d" % [ROOM_PREFIX, mode, seed]


## {room, online_colo, online_mode, online_eff, spawn}. Leeg bij een onbekende modus of kapotte stub.
static func build(mode: String, seed: int, data: Dictionary) -> Dictionary:
	var c := MpColoDataC.circuit(data, mode)
	if c.is_empty():
		return {}
	var eff := MpColoRulesC.wave_eff(c.get("eff", []), 1)
	if eff <= 0:
		return {}
	var cells := PackedByteArray()
	cells.resize(W * H)
	cells.fill(Gen.WALL)
	for y in range(INNER.position.y, INNER.end.y):
		for x in range(INNER.position.x, INNER.end.x):
			cells[y * W + x] = Gen.FLOOR
	var rng := RandomNumberGenerator.new()
	rng.seed = MpColoRulesC.wave_seed(seed, mode, 0)
	# Spawn midden-onder: de "ladder"-tegels boven de spawn zijn vloer, dus geen H/h-uitgangteken.
	var layout: Array = Gen._render(rng, cells, W, H, eff, SPAWN, Gen.NO_TILE, Gen.NO_TILE)
	var room := {
		"name": "Colosseum - %s" % mode.capitalize(),
		"floor": eff,
		"tier": Content.tier_for_floor(eff),
		"layout": layout,
		"spawns": {SPAWN_NAME: [SPAWN.x, SPAWN.y, "up"]},
		"exits": {},
		"monsters": [],
		"chests": [],
		"theme": Gen.theme_for_floor(eff),
		"online_dls": true,
		"online_colo": true,
		"online_mode": mode,
		"online_mode_floor": 1,
		"online_eff": eff,
		"dungeon100_floor": eff,
	}
	return {"room": room, "online_colo": true, "online_mode": mode, "online_eff": eff, "spawn": SPAWN}


## Loopbare tegels van de zaal (rij voor rij, vaste volgorde).
static func floor_tiles(built: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var room: Dictionary = built.get("room", {})
	if room.is_empty():
		return out
	var seen := Gen.reachable_tiles(room, SPAWN)
	for y in range(INNER.position.y, INNER.end.y):
		for x in range(INNER.position.x, INNER.end.x):
			var t := Vector2i(x, y)
			if seen.has(t):
				out.append(t)
	return out


## Spawntegels voor een batch: geseed (host en tests), minstens min_dist (Chebyshev) van elke held en
## van de ingang. Te weinig plek: de afstandseis valt weg, maar nooit op een held. Gasten rekenen dit
## NIET zelf uit: de host stuurt de tegels mee in COLO_STATE.sp (heldposities verschillen per peer).
static func pick_tiles(built: Dictionary, count: int, rng_seed: int, heroes: Array, min_dist: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if count <= 0:
		return out
	var all := floor_tiles(built)
	var near: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	for t in all:
		var d := _min_dist(t, heroes + [SPAWN])
		if d == 0:
			continue
		if d >= min_dist:
			far.append(t)
		else:
			near.append(t)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_shuffle(far, rng)
	_shuffle(near, rng)
	for t in far + near:
		if out.size() >= count:
			break
		out.append(t)
	return out


## Map-monster-dict voor één spawn (zelfde velden als de DLS; boss altijd false: de baas-placeholder is
## een gewone vijand met meer HP tot COMBAT baas-scripts levert, zie stub _todo_combat).
static func monster_dict(wave: int, idx: int, entry: Dictionary, eff: int, tile: Vector2i) -> Dictionary:
	var eid := str(entry.get("enemy", ""))
	return {
		"id": "colo_w%d_%d" % [wave, idx],
		"enemy": eid,
		"group": [eid],
		"tile": [tile.x, tile.y],
		"floor": eff,
		"boss": false,
		"moves": false,
	}


static func _min_dist(t: Vector2i, others: Array) -> int:
	var best := 1 << 20
	for o in others:
		if o is Vector2i:
			var v: Vector2i = o
			best = mini(best, maxi(absi(t.x - v.x), absi(t.y - v.y)))
	return best


static func _shuffle(a: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := a[i]
		a[i] = a[j]
		a[j] = tmp

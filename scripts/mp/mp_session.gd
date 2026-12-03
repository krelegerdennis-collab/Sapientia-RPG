extends RefCounted
class_name MpSession
## MP-split fase 3: sessie-object (stoelen + ledger = placeholders; eigen player/world).

const StoryDataC := preload("res://scripts/data/story_data.gd")
const PlayerStateC := preload("res://scripts/mp/player_state.gd")
const WorldStateC := preload("res://scripts/mp/world_state.gd")

## Per stoel (int 0..3) de gebouwde MP-held (fase 5): id "mp_s<stoel>", base_hero alleen voor sprites.
## Leeg = SomArena/SeatController gedragen zich als vóór fase 5.
var seats: Dictionary = {}
## Run-ledger per stoel (fase 6+); leeg in fase 3.
var ledger: Dictionary = {}
## P5 Colosseum (D16): host-overlay per stoel {modus: hoogste uitbetaalde golf}, zie MpColoRules.
## Voorkomt een tweede eerste-clear-bonus in dezelfde kamer (de roster-`cb` staat vast vanaf het joinen).
var colo_seen: Dictionary = {}
var player: PlayerState
var world: WorldState


func _init() -> void:
	player = PlayerStateC.new()
	world = WorldStateC.new()
	world.reset_for_new_game()
	world.story_step = StoryDataC.KLAAR


## Seat-unieke held-id (PLAN R3): twee Warriors botsen niet.
static func seat_hero_id(seat: int) -> String:
	return "mp_s%d" % seat


## Stoel uit een seat-id ("mp_s2" → 2); -1 als het geen seat-id is.
static func seat_of_id(hero_id: String) -> int:
	if not hero_id.begins_with("mp_s"):
		return -1
	var rest := hero_id.substr(4)
	if rest.length() != 1 or not rest.is_valid_int():
		return -1
	var n := int(rest)
	return n if n >= 0 and n < 4 else -1


func has_seats() -> bool:
	return not seats.is_empty()


func seat_hero(seat: int) -> Dictionary:
	var h: Variant = seats.get(seat, {})
	return h if h is Dictionary else {}


## Zet de held van een stoel. De eigen stoel is ook player.party[0] (zelfde Dictionary, PLAN §4).
func set_seat_hero(seat: int, hero: Dictionary, local := false) -> void:
	seats[seat] = hero
	if local:
		player.party = [hero]

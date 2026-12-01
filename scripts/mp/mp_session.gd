extends RefCounted
class_name MpSession
## MP-split fase 3: sessie-object (stoelen + ledger = placeholders; eigen player/world).

const StoryDataC := preload("res://scripts/data/story_data.gd")
const PlayerStateC := preload("res://scripts/mp/player_state.gd")
const WorldStateC := preload("res://scripts/mp/world_state.gd")

## Per stoel hero-dicts (fase 5+); leeg in fase 3.
var seats: Dictionary = {}
## Run-ledger per stoel (fase 6+); leeg in fase 3.
var ledger: Dictionary = {}
var player: PlayerState
var world: WorldState


func _init() -> void:
	player = PlayerStateC.new()
	world = WorldStateC.new()
	world.reset_for_new_game()
	world.story_step = StoryDataC.KLAAR
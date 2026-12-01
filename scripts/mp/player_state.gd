extends RefCounted
class_name PlayerState
## Solo-spelersvoortgang (party/tas/goud/naam). MP-split fase 1: bron achter de GameState-facade.

var party: Array = []
## Rustkamer; in saves als "party_bank".
var party_bench: Array = []
var leader_id: String = "dennis"
var player_name: String = "Dax"
var inventory: Dictionary = {}
var gold: int = 0
var arena_tokens: int = 0


## Leegt party-velden voor new_game; scalars worden door GameState.new_game gezet.
func reset_for_new_game() -> void:
	party.clear()
	party_bench.clear()
	inventory.clear()
	gold = 0
	arena_tokens = 0
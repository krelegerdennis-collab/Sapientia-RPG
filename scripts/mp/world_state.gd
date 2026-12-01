extends RefCounted
class_name WorldState
## Solo-wereldvoortgang (verhaal/kaart/Codex/D100/koopman). MP-split fase 2: bron achter de GameState-facade.

const StoryDataC := preload("res://scripts/data/story_data.gd")

var bestiary: Dictionary = {}
var puzzle_latched: Dictionary = {}
var kernfragmenten: Dictionary = {}
var pending_kern_absorb: String = ""
var archief2: Dictionary = {"platen": {}}
var archief2_temp_ally: Dictionary = {}
var archief2_party_filter: String = ""
var pending_story_loss: bool = false
var archief2_lotte_join: bool = false
var archief2_last_open: Dictionary = {}
var archief2_last_leech: Dictionary = {}
var codex_pages: Array = []
var codex_active: String = ""
var codex_next_id: int = 1
var unique_done: Dictionary = {}
var dungeon100_floor: int = 0
var dungeon100_seed: int = 0
var dungeon100_checkpoint: int = 0
var dungeon100_best: int = 0
var dungeon100_warpers: Array[int] = []
var dungeon100_permanent: Dictionary = {}
var dungeon100_delivered: Dictionary = {}
var dungeon100_snapshot: Dictionary = {}
var koopman_bezoeken: int = 0
var koopman_laatste: String = ""
var koopman_token: bool = false
var koopman_gekocht: Array = []
var story_step: int = 0
var story_flags: Dictionary = {}
var time_of_day: String = "day"
var scenes_seen: Array = []
var heard_music: Array = []
var quest_progress: Dictionary = {}
var bezochte_kaarten: Array[String] = []
var echo_grot_voltooid: int = 0
var huis_herkomst: String = ""
var current_map: String = ""
var has_return_point: bool = false
var return_map: String = ""
var return_tile: Vector2i = Vector2i.ZERO
var return_facing: Vector2i = Vector2i.DOWN
var checkpoint: Dictionary = {}


## Leegt wereldvelden voor new_game; scalars/loads die side-effects hebben blijven in GameState.new_game.
func reset_for_new_game() -> void:
	huis_herkomst = ""
	bezochte_kaarten = []
	echo_grot_voltooid = 0
	bestiary.clear()
	puzzle_latched.clear()
	kernfragmenten = {}
	pending_kern_absorb = ""
	unique_done = {}
	checkpoint = {}
	story_step = StoryDataC.START
	story_flags = {}
	time_of_day = "day"
	scenes_seen = []
	heard_music = []
	quest_progress = {}
	archief2 = {"platen": {}}
	archief2_temp_ally = {}
	archief2_party_filter = ""
	pending_story_loss = false
	archief2_lotte_join = false
	archief2_last_open = {}
	archief2_last_leech = {}
	has_return_point = false
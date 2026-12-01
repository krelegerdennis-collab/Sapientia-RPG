extends Node
## MP-split fase 3: enter_mp/exit_mp, save-guards, solo-referenties, story stil.
##   godot --path . -- --mpswitchtest

const MpSession := preload("res://scripts/mp/mp_session.gd")
const StoryData := preload("res://scripts/data/story_data.gd")
const MAP := "res://scenes/maps/wilgendal.tscn"
const TILE := Vector2i(11, 14)
const FACE := Vector2i(0, -1)
const PATH_BLOCK := "user://mpswitchtest_save_1.json"
const PATH_AUTO := "user://mpswitchtest_autosave.json"

var failures := 0
var passes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _same_ref(a: Variant, b: Variant) -> bool:
	return (a is Array or a is Dictionary) and a == b


func _story_bytes_on_disk() -> int:
	var total := 0
	for p in [PATH_BLOCK, PATH_AUTO, GameState.save_path, GameState.autosave_path]:
		if p != "" and FileAccess.file_exists(p):
			total += FileAccess.get_file_as_string(p).length()
	return total


func _solo_rich_story() -> Dictionary:
	GameState._finish_preload()
	GameState.new_game("Lv116")
	GameState.join_member("lotte", 12)
	GameState.join_member("noor", 8)
	GameState.give_exp(GameState.party[0], 99999)
	GameState.gold = 4321
	GameState.add_item("drankje", 3)
	GameState.story_step = 116
	GameState.story_flags["golem_verslagen"] = true
	GameState.current_map = MAP
	GameState.set_checkpoint(MAP, TILE, FACE)
	return {
		"party_ref": GameState.party,
		"bench_ref": GameState.party_bench,
		"inv_ref": GameState.inventory,
		"flags_ref": GameState.story_flags,
		"gold": GameState.gold,
		"party_n": GameState.party.size(),
		"step": GameState.story_step,
		"state": GameState.state_data(TILE, FACE, MAP).duplicate(true),
	}


func _boundary_r1() -> void:
	check("titel-scène ok voor enter_mp", GameState._mp_switch_scene_ok(true))
	var sess := MpSession.new()
	check("enter_mp op titel", GameState.enter_mp(sess, true))
	GameState.exit_mp()
	check("niet in_mp na exit", not GameState.in_mp())


func _switch_fresh_mp(snap: Dictionary) -> void:
	var sess := MpSession.new()
	check("enter_mp", GameState.enter_mp(sess, true))
	check("in_mp", GameState.in_mp())
	check("active is mp.player", GameState.active == sess.player)
	check("world is mp.world", GameState.world == sess.world)
	check("mp party leeg", GameState.party.is_empty())
	check("mp gold 0", GameState.gold == 0)
	check("mp story_step KLAAR", GameState.story_step == StoryData.KLAAR)
	check("solo gold ongewijzigd", GameState.solo_player.gold == int(snap["gold"]))
	check("solo step 116", GameState.solo_world.story_step == 116)
	var before := _story_bytes_on_disk()
	check("save geblokkeerd", not GameState.save_game(TILE, FACE, PATH_BLOCK))
	check("autosave geblokkeerd", not GameState.autosave(TILE, FACE, "map"))
	check("achtergrond-save geblokkeerd", not GameState.autosave_on_background())
	check("geen story-bytes geschreven", _story_bytes_on_disk() == before)
	var fake := Node.new()
	fake.set("scene_file_path", MAP)
	Story.map_ready(fake)
	check("map_ready start geen event", not Story.running)
	check("story trigger stil", not Story.trigger("catastrofe"))
	GameState.story_flags["trap_test"] = true
	GameState.quest_event("nope")
	GameState.quest_sync(false)


func _exit_restore(snap: Dictionary) -> void:
	GameState.exit_mp()
	check("niet in_mp", not GameState.in_mp())
	check("active weer solo_player", GameState.active == GameState.solo_player)
	check("world weer solo_world", GameState.world == GameState.solo_world)
	check("party zelfde Array-ref", _same_ref(GameState.party, snap["party_ref"]))
	check("bench zelfde Array-ref", _same_ref(GameState.party_bench, snap["bench_ref"]))
	check("inventory zelfde Dict-ref", _same_ref(GameState.inventory, snap["inv_ref"]))
	check("story_flags zelfde Dict-ref", _same_ref(GameState.story_flags, snap["flags_ref"]))
	check("gold terug", GameState.gold == int(snap["gold"]))
	check("story_step 116", GameState.story_step == 116)
	check("party grootte", GameState.party.size() == int(snap["party_n"]))
	var nu: Dictionary = GameState.state_data(TILE, FACE, MAP)
	var oud: Dictionary = snap["state"]
	check("state_data gold", int(nu.get("gold", -1)) == int(oud.get("gold", -2)))
	var nu_step := int(nu.get("story", {}).get("step", -1))
	var oud_step := int(oud.get("story", {}).get("step", -2))
	check("state_data story.step", nu_step == oud_step)


func _run() -> void:
	_boundary_r1()
	var snap := _solo_rich_story()
	_switch_fresh_mp(snap)
	_exit_restore(snap)
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)
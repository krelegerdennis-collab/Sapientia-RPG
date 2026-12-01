extends Node
## MP-split fase 1: GameState-facade ↔ solo_player (zelfde objecten) + fase-0 golden ongewijzigd.
##   godot --path . -- --playerstatefacadetest

const Equipment := preload("res://scripts/equipment.gd")
const GoldenDir := "res://scripts/tests/golden/mp_solo_baseline/"
const MAP := "res://scenes/maps/wilgendal.tscn"
const TILE := Vector2i(11, 14)
const FACE := Vector2i(0, -1)
const PATH_MANUAL := "user://playerstatefacadetest_manual.json"

const VOLATILE_KEYS := {
	"play_time": true,
	"saved_at": true,
	"saved_unix": true,
	"heard_music": true,
}

const _NORM_PLAY_TIME := 42.5
const _NORM_SAVED_AT := "2026-01-15T12:00:00"
const _NORM_SAVED_UNIX := 1736935200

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


func _fix_play_clock() -> void:
	GameState._play_time_base = _NORM_PLAY_TIME
	GameState._clock_start_ms = Time.get_ticks_msec()


func _same_ref(a: Variant, b: Variant) -> bool:
	return (a is Array or a is Dictionary) and a == b


func _facade_identity() -> void:
	var sp: PlayerState = GameState.solo_player
	check("party zelfde Array", _same_ref(GameState.party, sp.party))
	check("party_bench zelfde Array", _same_ref(GameState.party_bench, sp.party_bench))
	check("inventory zelfde Dictionary", _same_ref(GameState.inventory, sp.inventory))
	check("leader_id gelijk", GameState.leader_id == sp.leader_id)
	check("player_name gelijk", GameState.player_name == sp.player_name)
	check("gold gelijk", GameState.gold == sp.gold)
	check("arena_tokens gelijk", GameState.arena_tokens == sp.arena_tokens)


func _facade_mutation_both_ways() -> void:
	GameState.new_game("Mut")
	var sp: PlayerState = GameState.solo_player
	var voor := int(GameState.inventory.get("drankje", 0))
	GameState.add_item("drankje", 1)
	check("inventory+= via GameState", int(sp.inventory.get("drankje", 0)) == voor + 1)
	sp.gold = 99
	check("gold via solo_player", GameState.gold == 99)
	if GameState.party.size() > 0:
		GameState.party[0]["hp"] = 7
		check("party[0].hp via GameState", int(sp.party[0].get("hp", 0)) == 7)
		sp.party[0]["hp"] = 12
		check("party[0].hp via solo_player", int(GameState.party[0].get("hp", 0)) == 12)


func _new_game_resets_solo() -> void:
	GameState.new_game("Rich")
	GameState.gold = 5000
	GameState.add_item("drankje", 5)
	GameState.join_member("noor", 3)
	check("voor reset: goud>start", GameState.gold == 5000)
	GameState.new_game("Fresh")
	check("na reset: naam", GameState.player_name == "Fresh")
	check("na reset: goud start", GameState.gold == GameState.GameData.START_GOLD)
	check("na reset: arena 0", GameState.arena_tokens == 0)
	check("na reset: party leeg+1 held", GameState.party.size() == 1)
	check("na reset: bench leeg", GameState.party_bench.is_empty())
	check("na reset: tas start", GameState.inventory == GameState.GameData.START_INVENTORY)
	check("na reset: leader dax", GameState.leader_id == GameState.MAIN_HERO)


func _apply_volatile(d: Dictionary) -> void:
	for k in VOLATILE_KEYS:
		if not d.has(k):
			continue
		match k:
			"play_time":
				d[k] = _NORM_PLAY_TIME
			"saved_at":
				d[k] = _NORM_SAVED_AT
			"saved_unix":
				d[k] = _NORM_SAVED_UNIX
			"heard_music":
				d[k] = []


func _normalize_tree(d) -> void:
	if d is Dictionary:
		_apply_volatile(d)
		for v in d.values():
			_normalize_tree(v)
	elif d is Array:
		for v in d:
			_normalize_tree(v)


func _parse_json(text: String) -> Dictionary:
	if text == "":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	return json.data


static func diff(a, b, pad := "") -> String:
	var a_num := a is int or a is float
	var b_num := b is int or b is float
	if a_num or b_num:
		return "" if a_num and b_num and float(a) == float(b) else "%s: %s != %s" % [pad, a, b]
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s.%s ontbreekt" % [pad, k]
			var d := diff(a[k], b[k], "%s.%s" % [pad, k])
			if d != "":
				return d
		for k in b:
			if not a.has(k):
				return "%s.%s extra" % [pad, k]
		return ""
	if a is Array and b is Array:
		if a.size() != b.size():
			return "%s: lengte %d != %d" % [pad, a.size(), b.size()]
		for i in a.size():
			var d := diff(a[i], b[i], "%s[%d]" % [pad, i])
			if d != "":
				return d
		return ""
	if typeof(a) != typeof(b) or a != b:
		return "%s: %s != %s" % [pad, a, b]
	return ""


func _golden_session_and_compare() -> void:
	GameState._finish_preload()
	GameState.encounter_multiplier = 0.0
	GameState.new_game("Dennis")
	GameState.join_member("lotte", 12)
	GameState.join_member("noor", 8)
	GameState.give_exp(GameState.party[0], 180)
	GameState.gold = 1234
	GameState.add_item("drankje", 2)
	var dex: Dictionary = GameState.party[0]
	GameState.add_item("kort_zwaard", 1)
	Equipment.equip(dex, GameState.inventory, "wapen", "kort_zwaard")
	GameState.story_step = 6
	GameState.story_flags["golem_verslagen"] = true
	GameState.story_flags["gesproken_gerrit"] = true
	GameState.story_flags["warper_drift_done"] = true
	GameState.mark_defeated("mosslijm")
	GameState.codex_add("mosslijm", 5)
	GameState.dungeon100_floor = 2
	GameState.dungeon100_best = 3
	GameState.current_map = MAP
	GameState.set_checkpoint(MAP, TILE, FACE)
	_fix_play_clock()
	check("golden save schrijft", GameState.save_game(TILE, FACE, PATH_MANUAL))
	var d := _parse_json(FileAccess.get_file_as_string(PATH_MANUAL))
	_normalize_tree(d)
	var got := JSON.stringify(d, "  ")
	var want_path := GoldenDir + "save_manual.json"
	check("golden bestand aanwezig", FileAccess.file_exists(want_path))
	if FileAccess.file_exists(want_path):
		var want_d := _parse_json(FileAccess.get_file_as_string(want_path))
		var dcmp := diff(want_d, d, "save")
		check("save JSON = fase-0 golden%s" % ("" if dcmp == "" else " (%s)" % dcmp), dcmp == "")
	_fix_play_clock()
	var st: Dictionary = GameState.state_data(TILE, FACE, MAP)
	_normalize_tree(st)
	var sha := JSON.stringify(st, "", true).sha256_text()
	var want_sha := FileAccess.get_file_as_string(GoldenDir + "state_data.sha256").strip_edges()
	check("state_data SHA = fase-0 golden", want_sha != "" and sha == want_sha)


func _run() -> void:
	_facade_identity()
	_facade_mutation_both_ways()
	_new_game_resets_solo()
	_golden_session_and_compare()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)
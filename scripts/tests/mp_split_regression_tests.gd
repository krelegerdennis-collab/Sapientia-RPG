extends Node
## MP-split fase 14a: regressie story → MP → run → reward → titel → Continue.
## Story-save-bytes blijven gelijk. Runner-only (geen tests.yml).
##   godot --path . -- --mpsplitregressiontest

const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const LedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const RulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const RunC := preload("res://scripts/online/online_dls_run.gd")
const OnlineProfileC := preload("res://scripts/online/online_profile.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const MAP := "res://scenes/maps/wilgendal.tscn"
const TILE := Vector2i(11, 14)
const FACE := Vector2i(0, -1)
const UID := "aabbcc14"
const GRANT := "g000000000000014"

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


func pframes(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _read_bytes(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


func _rm(path: String) -> void:
	for suffix in ["", ".tmp", ".bak", ".bak.tmp"]:
		var p: String = path + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _wipe_mp() -> void:
	_rm(MpStoreC.PATH)
	_rm(MpProgressC.PATH)
	_rm(MpStoreC.PENDING_PATH)


func _session() -> MpSession:
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "RegA", BuilderC.starter_key("warrior")), true)
	return s


func _story_ready() -> void:
	GameState._finish_preload()
	GameState.new_game("Dennis")
	GameState.join_member("lotte", 12)
	GameState.gold = 2468
	GameState.add_item("drankje", 4)
	GameState.story_step = 6
	GameState.story_flags["golem_verslagen"] = true
	GameState.story_flags["warper_drift_done"] = true
	GameState.current_map = MAP
	GameState.set_checkpoint(MAP, TILE, FACE)
	GameState._play_time_base = 42.5
	GameState._clock_start_ms = Time.get_ticks_msec()


func _c7_aliases() -> void:
	check("VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	check("SNAPSHOT_CODEC_VERSION blijft 2", Protocol.SNAPSHOT_CODEC_VERSION == 2)
	check("MpStore.NAME_MAX volgt OnlineProfile", MpStoreC.NAME_MAX == OnlineProfileC.NAME_MAX)
	check("MpStore.SLOT_COUNT volgt OnlineProfile", MpStoreC.SLOT_COUNT == OnlineProfileC.SLOT_COUNT)
	check("MpStore.LOOK_VERSION volgt OnlineProfile", MpStoreC.LOOK_VERSION == OnlineProfileC.LOOK_VERSION)
	check("MpStore.role_for warrior", MpStoreC.role_for("warrior") == OnlineProfileC.role_for("warrior"))
	var look := MpStoreC.default_look()
	check("MpStore.default_look heeft LOOK_KEYS", look.size() == MpStoreC.LOOK_KEYS.size())
	var encoded := MpStoreC.encode_look(look)
	check("MpStore look roundtrip", MpStoreC.decode_look(encoded) == look)


func _c1_wrappers() -> void:
	_story_ready()
	var gold_before := GameState.gold
	GameState._coop_snapshot_guest_solo()
	check("wrapper snapshot legt solo vast", not GameState._coop_guest_solo_snapshot.is_empty())
	GameState.gold = 1
	GameState._coop_restore_guest_solo()
	check("wrapper restore zet solo-goud terug", GameState.gold == gold_before)
	check("wrapper restore wist snapshot", GameState._coop_guest_solo_snapshot.is_empty())


func _c1_enter_mp_as_guest() -> void:
	GameState.coop_role = ""
	GameState._coop_guest_solo_snapshot = {}
	GameState._coop_guest_solo_paths = {}
	_story_ready()
	GameState.gold = 2468
	var party_n := GameState.party.size()
	var party_ids: Array[String] = []
	for h in GameState.party:
		party_ids.append(str(h.get("id", "")))
	check("gast-enter: geen snapshot vooraf", GameState._coop_guest_solo_snapshot.is_empty())
	check("gast-enter: solo goud 2468", GameState.gold == 2468)
	check("gast-enter: party niet leeg", party_n >= 2)
	GameState.coop_role = "guest"
	check("gast-enter: enter_mp", GameState.enter_mp(MpSessionC.new(), true))
	check("gast-enter: in_mp", GameState.in_mp())
	check("gast-enter: snapshot goud blijft 2468", int(GameState._coop_guest_solo_snapshot.get("gold", -1)) == 2468)
	check("gast-enter: solo_player goud 2468 tijdens MP", GameState.solo_player.gold == 2468)
	GameState.exit_mp()
	check("gast-enter: niet in_mp na exit", not GameState.in_mp())
	check("gast-enter: solo goud 2468 na exit", GameState.gold == 2468)
	check("gast-enter: party-grootte intact", GameState.party.size() == party_n)
	var ids_na: Array[String] = []
	for h in GameState.party:
		ids_na.append(str(h.get("id", "")))
	check("gast-enter: party-ids intact", ids_na == party_ids)
	GameState.coop_role = ""
	GameState._coop_guest_solo_snapshot = {}
	GameState._coop_guest_solo_paths = {}


func _story_mp_run_reward_continue() -> void:
	_wipe_mp()
	_story_ready()
	var story_path := GameState.save_path
	check("story save schrijven", GameState.save_game(TILE, FACE, story_path))
	var bytes_before := _read_bytes(story_path)
	check("story save heeft bytes", bytes_before.size() > 0)
	var gold_story := GameState.gold
	var step_story := GameState.story_step

	var store := MpStoreC.new()
	check("MP-slot aanmaken", bool(store.create_slot(0, "RegA", "warrior").get("ok", false)))
	var sess := _session()
	check("enter_mp op titel", GameState.enter_mp(sess, true))
	check("in_mp na enter", GameState.in_mp())
	check("MP gold start 0", GameState.gold == 0)
	check("solo gold onaangetast in MP", GameState.solo_player.gold == gold_story)

	RunC.start("easy", 14)
	check("run actief", RunC.active)
	LedgerC.credit_kill(sess, "easy", 1, 4, false)
	LedgerC.credit_floor_clear(sess, "easy", 1)
	var mp_bundle: Dictionary = LedgerC.take_mp(sess, 0, "easy", 1)
	var parsed: Dictionary = RulesC.read_mp(mp_bundle)
	check("run-bundel geldig", bool(parsed.get("ok", false)))
	var applied: Dictionary = MpProgressC.apply(UID, parsed, GRANT)
	check("reward applied", str(applied.get("status", "")) == "applied")
	check("MP-progress goud > 0", int(MpProgressC.record(UID).get("gold", 0)) > 0)
	check("save_game geblokkeerd in MP", not GameState.save_game(TILE, FACE, story_path))
	check("story-bytes gelijk tijdens MP", _read_bytes(story_path) == bytes_before)
	RunC.stop()

	GameState.exit_mp()
	check("niet in_mp na exit", not GameState.in_mp())
	check("solo gold terug na exit", GameState.gold == gold_story)
	check("story_step terug na exit", GameState.story_step == step_story)

	await GameState.go_to_title(true)
	await pframes(4)
	var scene_path := ""
	if get_tree().current_scene != null:
		scene_path = str(get_tree().current_scene.scene_file_path)
	check("titel na MP", scene_path == GameState.TITLE_SCENE)
	check("Continue/load_game", GameState.load_game(story_path))
	check("Continue: story-goud", GameState.gold == gold_story)
	check("Continue: story_step", GameState.story_step == step_story)
	check("Continue: story-bytes identiek", _read_bytes(story_path) == bytes_before)
	check("MP-progress blijft na Continue", int(MpProgressC.record(UID).get("gold", 0)) > 0)
	_wipe_mp()
	_rm(story_path)


func _run() -> void:
	print("=== A: protocol + MpStore-aliassen (C7) ===")
	_c7_aliases()
	print("=== B: LAN-gast wrappers (C1) ===")
	_c1_wrappers()
	print("=== B2: enter_mp/exit_mp als gast zonder eerdere snapshot ===")
	_c1_enter_mp_as_guest()
	print("=== C: story → MP → run → reward → titel → Continue ===")
	await _story_mp_run_reward_continue()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	await pframes(3)
	get_tree().quit(1 if failures else 0)

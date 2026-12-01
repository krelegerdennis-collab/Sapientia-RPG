extends Node
## MP-split fase 4: MpStore, pad-guards, geen migratie online_profile.  godot --path . -- --mpstoretest

const MpStore := preload("res://scripts/mp/mp_store.gd")
const MpSession := preload("res://scripts/mp/mp_session.gd")
const OnlineProfile := preload("res://scripts/online/online_profile.gd")
const OLD_PROFILE := "user://online_profile.json"
const STORY := "user://mpstoretest_save_1.json"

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


func _rm(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _wipe_mp_store() -> void:
	_rm(MpStore.PATH)
	_rm(MpStore.PATH + ".tmp")
	_rm(MpStore.PATH + ".bak")
	_rm(OLD_PROFILE)


func _project_coop_user_dir() -> void:
	var cfg := ConfigFile.new()
	check("project.godot laadt", cfg.load("res://project.godot") == OK)
	check("coop_only: use_custom_user_dir", bool(cfg.get_value("application", "config/use_custom_user_dir.coop_only", false)))
	var naam := str(cfg.get_value("application", "config/custom_user_dir_name.coop_only", ""))
	check("coop_only: custom_user_dir_name", not naam.is_empty())


func _forbidden_paths() -> void:
	check("save-slot geblokkeerd", not MpStore.pad_toegestaan(STORY))
	check("autosave geblokkeerd", not MpStore.pad_toegestaan("user://autosave.json"))
	check("mp-pad ok", MpStore.pad_toegestaan(MpStore.PATH))
	check("mp-tmp ok", MpStore.pad_toegestaan(MpStore.PATH + ".tmp"))
	check("direct schrijven save geweigerd", not MpStore._schrijf_tekst(STORY, "{}"))


func _no_migration() -> void:
	var prof := OnlineProfile.new()
	var ok := bool(prof.create_slot(0, "Mig", "warrior").get("ok", false))
	check("online_profile seed", ok)
	var store := MpStore.new()
	store.load_profile()
	check("MpStore negeert online_profile", not store.has_slot(0))


func _persist_and_atomic() -> void:
	_wipe_mp_store()
	var a := MpStore.new()
	check("create", bool(a.create_slot(0, "Zed", "archer").get("ok", false)))
	check("bestand bestaat", FileAccess.file_exists(MpStore.PATH))
	var b := MpStore.new()
	b.load_profile()
	check("herstel naam", b.has_slot(0) and str(b.get_slot(0).get("name", "")) == "Zed")
	check("tweede slot", bool(b.create_slot(1, "Qwe", "mage").get("ok", false)))
	var c := MpStore.new()
	c.load_profile()
	check("beide slots geladen", c.has_slot(0) and c.has_slot(1))
	var ruw := FileAccess.get_file_as_string(MpStore.PATH)
	check("json bevat versie", ruw.find("\"version\"") >= 0 and ruw.find("\"slots\"") >= 0)


func _mp_load_guards() -> void:
	GameState.new_game("Guard")
	GameState.gold = 77
	var sess := MpSession.new()
	check("enter titel", GameState.enter_mp(sess, true))
	check("load_game geblokkeerd", not GameState.load_game(STORY))
	check("apply_state geblokkeerd", not GameState.apply_state({"map": "x", "party": [{"id": "dennis"}]}))
	check("solo gold 77", GameState.solo_player.gold == 77)
	GameState.exit_mp()


func _double_enter_mp() -> void:
	var eerste := MpSession.new()
	eerste.player.gold = 5
	check("enter 1", GameState.enter_mp(eerste, true))
	var tweede := MpSession.new()
	tweede.player.gold = 99
	check("enter 2 vervangt", GameState.enter_mp(tweede, true))
	check("actieve sessie is tweede", GameState.mp == tweede and GameState.gold == 99)
	GameState.exit_mp()


func _run() -> void:
	_project_coop_user_dir()
	_forbidden_paths()
	_no_migration()
	_persist_and_atomic()
	_mp_load_guards()
	_double_enter_mp()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)
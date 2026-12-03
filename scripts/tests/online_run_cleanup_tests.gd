extends Node
## Online-run opruimen bij sessie-einde: host-pauze, RESUMED, go_to_title.
## Runner-only.  godot --path . -- --onlineruncleanuptest
## Bestaande suites worden hier niet gewijzigd.

const Run := preload("res://scripts/online/online_dls_run.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

var failures := 0
var passes := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _assert_stopped(tag: String) -> void:
	check("%s: run niet meer actief" % tag, not Run.active)
	check("%s: geen stale colo/exit/hall/revives" % tag,
			Run.kind == Run.KIND_DLS and not Run.is_colo()
			and not Run.exit_reached and not Run.returned_to_hall
			and int(Run.revive_used[0]) == 0 and int(Run.revive_used[1]) == 0)


func _start_dirty_run(colo := false) -> void:
	if colo:
		Run.start_colo("hard", 4242)
	else:
		Run.start("hard", 4242)
	Run.floor_no = 3
	Run.exit_reached = true
	Run.returned_to_hall = true
	Run.note_revive(0, 2)
	Run.note_revive(1, 1)


func _host_with_stub_lobby() -> Node:
	var lobby := Node.new()
	lobby.name = "StubLobby"
	add_child(lobby)
	GameState.coop_register_lobby(lobby)
	GameState.coop_role = "host"
	return lobby


func _wait_title() -> bool:
	for _i in 180:
		var sc := get_tree().current_scene
		if sc != null and str(sc.scene_file_path) == GameState.TITLE_SCENE and not GameState.changing_map:
			await get_tree().process_frame
			return true
		await get_tree().process_frame
	return get_tree().current_scene != null and str(get_tree().current_scene.scene_file_path) == GameState.TITLE_SCENE


func _solo_untouched() -> void:
	Run.stop()
	check("solo: geen run voor aanvang", not Run.active)
	var gold := GameState.gold
	var step := GameState.story_step
	var role := GameState.coop_role
	GameState.coop_role = ""
	GameState.coop_clear_lobby_refs()
	GameState._coop_pending_message = ""
	GameState._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check("solo-pauze: run blijft inactief", not Run.active)
	check("solo-pauze: geen pending sessie-melding", GameState._coop_pending_message == "")
	GameState._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check("solo-resume: run blijft inactief", not Run.active)
	check("solo-pauze: goud ongewijzigd", GameState.gold == gold)
	check("solo-pauze: story_step ongewijzigd", GameState.story_step == step)
	check("solo-pauze: rol ongewijzigd", GameState.coop_role == role)


func _coop_end_session_clears() -> void:
	_start_dirty_run()
	check("coop_end_session: run actief voor einde", Run.active)
	GameState.coop_role = "host"
	GameState.coop_end_session("")
	_assert_stopped("coop_end_session")
	check("coop_end_session: geen co-op-rol meer", not GameState.coop_in_session())


func _host_pause_clears() -> void:
	_start_dirty_run(true)
	var lobby := _host_with_stub_lobby()
	check("host-pauze: run actief voor notificatie", Run.active and Run.is_colo())
	GameState._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_assert_stopped("host-pauze")
	check("host-pauze: sessie beëindigd", not GameState.coop_in_session())
	check("host-pauze: gast-melding klaar voor resume",
			GameState._coop_pending_message == Protocol.SESSION_END_TEXT[Protocol.SESSION_END_HOST_PAUSED])
	if is_instance_valid(lobby):
		lobby.queue_free()


func _resumed_stays_clear() -> void:
	# Vervolg op _host_pause_clears: pending melding triggert go_to_title.
	check("resume: run nog inactief vóór RESUMED", not Run.active)
	check("resume: pending melding staat nog", GameState._coop_pending_message != "")
	GameState._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var ok: bool = await _wait_title()
	check("resume: naar titel", ok)
	_assert_stopped("na RESUMED")
	check("resume: pending melding verwerkt", GameState._coop_pending_message == "")


func _go_to_title_clears() -> void:
	_start_dirty_run()
	check("go_to_title: run actief voor vertrek", Run.active)
	# Geen open sessie: vangnet in go_to_title zelf, niet via coop_end_session.
	GameState.coop_role = ""
	GameState.coop_clear_lobby_refs()
	GameState.go_to_title(true)
	var ok: bool = await _wait_title()
	check("go_to_title: naar titel", ok)
	_assert_stopped("go_to_title")


func _run() -> void:
	print("=== online_run_cleanup_tests ===")
	_solo_untouched()
	_coop_end_session_clears()
	_host_pause_clears()
	await _resumed_stays_clear()
	await _go_to_title_clears()
	# Solo-pad naar titel (geen run): state blijft inactief.
	var gold := GameState.gold
	GameState.go_to_title(true)
	var ok: bool = await _wait_title()
	check("solo go_to_title: naar titel", ok)
	check("solo go_to_title: run blijft inactief", not Run.active)
	check("solo go_to_title: goud ongewijzigd", GameState.gold == gold)
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)

extends "res://scripts/tests/coop_playtest_tests.gd"
## --coophooktest: de mid-run opdrachten van de coopplaytest-hook (scripts/tests/coop_playtest_hook.gd)
## end-to-end: echte host + echte gast in twee Godot-processen via de relay. Hergebruikt de
## harnas-functies van --coopplaytesttest (relay, gast-proces, hal, start). Runner-only (niet in tests.yml).
## Dekt pause, kill, rejoin (dode en levende gast) en back_to_lobby (beide tegelijk), mid-verdieping
## en mid-Colosseum-golf. Geen gameplay-wijzigingen: alleen controleren dat de hook doet wat hij belooft.

const MpProgressC := preload("res://scripts/mp/mp_progress.gd")

var _hook_file := ""
var _hook_lines: PackedStringArray = []
var _progress_had := false
var _progress_backup := ""
var _progress_touched := false


func _run() -> void:
	_dir = ProjectSettings.globalize_path("user://coophook")
	DirAccess.make_dir_recursive_absolute(_dir)
	_hook_file = _dir.path_join("hook_cmds.txt")
	for p in [_hook_file, _hook_file + ".done_guest"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	# Parser: puur, geen proces nodig.
	_parser_checks()
	# Het bestand gaat via env mee naar het gast-proces (gast erft de omgeving).
	OS.set_environment(Hook.ENV_PATH, _hook_file)
	_ensure_hook()
	if await _start_relay():
		await _hook_flow()
	else:
		check("relay beschikbaar", false)
	OS.unset_environment(Hook.ENV_PATH)
	_restore_progress()
	_stop_all()
	await _frames(4)
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


func _parser_checks() -> void:
	var k := Hook.parse("kill guest @colo_wave_started:2+1.5")
	check("hook-syntax: kill guest @colo_wave_started:2+1.5", str(k.get("cmd")) == "kill" and k["target"] == "guest" and k["ev"] == "colo_wave_started" and int(k["arg"]) == 2 and is_equal_approx(float(k["delay"]), 1.5))
	var b := Hook.parse("back_to_lobby both @at:1764800000.5")
	check("hook-syntax: back_to_lobby both @at:<unix>", b["target"] == "both" and b["ev"] == "at" and is_equal_approx(float(b["arg"]), 1764800000.5))
	check("hook-syntax: standaard-target en -when", Hook.parse("pause")["target"] == "host" and Hook.parse("pause")["ev"] == "now" and Hook.parse("kill both")["target"] == "guest")
	check("hook-syntax: onbekende opdracht/when/target geeft niets", Hook.parse("dance").is_empty() and Hook.parse("pause @sometime").is_empty() and Hook.parse("pause moon").is_empty() and Hook.parse("# pause host").is_empty())


func _append(line: String) -> void:
	_hook_lines.append(line)
	var f := FileAccess.open(_hook_file, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_hook_lines) + "\n")
		f.close()


func _guest_alive() -> bool:
	return _guest_pid > 0 and OS.is_process_running(_guest_pid)


func _guest_logged(word: String) -> bool:
	for l in _guest().get("hook", []):
		if str(l).contains(word):
			return true
	return false


func _host_logged(word: String) -> bool:
	for l in _hook.fired:
		if str(l).contains(word):
			return true
	return false


## Gast zit weer in dezelfde kamer in de hal/lobby (zelfde code, 2 spelers), host zonder run.
func _both_in_room(code: String) -> bool:
	return await wait_until(func() -> bool:
		var h := _hal()
		var g := _guest()
		return h != null and h.lobby != null and h.lobby.room_code == code and h.lobby.player_count() == 2 \
				and not OnlineDlsRun.active and bool(g.get("in_hal", false)) and int(g.get("phase", -1)) == LanLobby.Phase.IN \
				and int(g.get("slot", -1)) == 1 and not bool(g.get("in_run", false))
	, 25.0)


func _ready_both(hal: OnlineHal) -> bool:
	hal.toggle_ready()
	_cmd("ready")
	return await wait_until(func() -> bool: return hal.start_enabled(), STEP)


func _hook_flow() -> void:
	OS.set_environment(Protocol.RELAY_URL_ENV, _url)
	var store := Profile.new()
	if not store.has_slot(0):
		store.create_slot(0, "Host", "priest")
	get_tree().change_scene_to_file(HAL_SCENE)
	await _frames(4)
	var hal := _hal()
	check("host: online hal is de hoofdscène", hal != null)
	if hal == null:
		return
	var code := await _host_room(hal)
	if code == "":
		return
	_spawn_guest(code, "title")
	var joined := await wait_until(func() -> bool:
		return hal.lobby != null and hal.lobby.player_count() == 2 and bool(_guest().get("in_hal", false)) and int(_guest().get("slot", -1)) == 1
	, 30.0)
	check("gast joint de kamer", joined)
	if not joined:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return

	# 1. kill (mid-verdieping, gast valt hard weg) + rejoin (host start een nieuwe gast).
	if not await _start_round(hal, "kill"):
		return
	var first_pid := _guest_pid
	_append("kill guest @now+0.5")
	_append("rejoin guest @guest_gone+1")
	var dead := await wait_until(func() -> bool: return first_pid > 0 and not OS.is_process_running(first_pid), 10.0)
	check("kill guest: gast-proces is hard weg", dead)
	check("kill guest: host logt de gebeurtenis guest_gone voor rejoin", await wait_until(func() -> bool: return _host_logged("rejoin guest @guest_gone"), 10.0))
	var back := await _both_in_room(code)
	check("rejoin guest (dood proces): nieuwe gast zit weer in dezelfde kamer", back)
	check("rejoin guest: het is een nieuw proces", _guest_pid > 0 and _guest_pid != first_pid)
	await get_tree().create_timer(2.0).timeout
	check("rejoin guest: de nieuwe gast voert de oude kill-regel niet nog eens uit", _guest_alive() and not _guest_logged("kill guest"))
	if not back:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return

	# 2. back_to_lobby both op hetzelfde moment (vaste wandklok-tijd, beide processen).
	hal = _hal()
	if hal == null or not await _start_round(hal, "b2l"):
		return
	_append("back_to_lobby both @at:%.3f" % (Time.get_unix_time_from_system() + 1.5))
	var b2l := await _both_in_room(code)
	check("back_to_lobby both: host en gast terug in dezelfde kamer (geen hang)", b2l)
	check("back_to_lobby both: beide processen hebben hem uitgevoerd", _host_logged("back_to_lobby both @at") and _guest_logged("back_to_lobby both @at"))
	if not b2l:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return

	# 3. rejoin met een levende gast (zelfde proces, eigen verbinding weg en opnieuw joinen), mid-verdieping.
	hal = _hal()
	if hal == null or not await _start_round(hal, "rejoin"):
		return
	var pid3 := _guest_pid
	hook_cmd("rejoin guest @now+0.5")
	var rej := await _both_in_room(code)
	check("rejoin guest (levend proces): gast terug in dezelfde kamer", rej)
	check("rejoin guest (levend proces): zelfde gast-proces", _guest_pid == pid3 and _guest_alive() and int(_guest().get("rejoins", 0)) == 1)
	if not rej:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return

	# 4. Colosseum: back_to_lobby both midden in golf 1, daarna kill + rejoin midden in golf 1.
	hal = _hal()
	_open_easy_circuit(hal)
	if hal == null or not await _ready_both(hal):
		check("colo: host en gast Ready", false)
		return
	hook_cmd("back_to_lobby both @colo_wave_started:1+1")
	check("colo: host drukt Start (easy)", _hal().press_start_colo("easy"))
	var colo_live := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.is_live() and OnlineDlsRun.is_colo() and bool(_guest().get("run_ready", false))
	, STEP)
	check("colo: host en gast in de arena", colo_live)
	if not colo_live:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return
	var out := await wait_until(func() -> bool:
		return _host_logged("back_to_lobby both @colo_wave_started") and _guest_logged("back_to_lobby both @colo_wave_started") \
				and not OnlineDlsRun.active and not bool(_guest().get("in_run", true))
	, 25.0)
	check("colo mid-golf: back_to_lobby both: geen van beide zit nog in de run", out)
	print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
	hook_cmd("rejoin guest @now+0.5")
	var rej2 := await _both_in_room(code)
	check("colo: gast terug in de kamer na back_to_lobby", rej2)
	if not rej2:
		return
	hal = _hal()
	if hal == null or not await _ready_both(hal):
		check("colo (2): host en gast Ready", false)
		return
	var pid_c := _guest_pid
	hook_cmd("kill guest @colo_wave_started:1+1")
	hook_cmd("rejoin guest @guest_gone+1")
	check("colo (2): host drukt Start (easy)", _hal().press_start_colo("easy"))
	var killed := await wait_until(func() -> bool: return not OS.is_process_running(pid_c), 25.0)
	check("colo mid-golf: kill guest: gast-proces hard weg", killed)
	var still := _run_scene()
	check("colo mid-golf: de run loopt voor de host door", still != null and OnlineDlsRun.is_colo())
	var respawned := await wait_until(func() -> bool: return _guest_pid != pid_c and _guest_alive(), 25.0)
	check("colo mid-golf: rejoin guest: host start een nieuw gast-proces", respawned)
	var rejoined := await wait_until(func() -> bool:
		var g := _guest()
		return int(g.get("phase", -1)) == LanLobby.Phase.IN and int(g.get("slot", -1)) >= 1
	, 25.0)
	print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
	check("colo mid-golf: de nieuwe gast heeft weer een stoel in dezelfde kamer", rejoined)
	# Terug naar de kamer voor de laatste ronde: host beëindigt de run. Een gast die midden in de golf instapte
	# staat daarna niet vanzelf meer in de kamer (waargenomen gedrag, hier niet getoetst); rejoin haalt hem terug.
	var r2 := _run_scene()
	if r2 != null and r2.leave_button() != null:
		r2.leave_button().pressed.emit()
	await get_tree().create_timer(1.5).timeout
	print("INFO  gast-staat na host-stop: %s" % JSON.stringify(_guest()))
	hook_cmd("rejoin guest @now")
	var room_again := await _both_in_room(code)
	check("colo: na de host-stop haalt rejoin de gast terug in de kamer", room_again)
	if not room_again:
		return

	# 5. pause host (app-suspend) mid-verdieping: gast krijgt de melding, run-staat wordt opgeruimd.
	hal = _hal()
	if hal == null or not await _start_round(hal, "pause"):
		return
	hook_cmd("pause host @now+0.5")
	var told := await wait_until(func() -> bool:
		var g := _guest()
		return str(g.get("message", "")).to_lower().contains("paused")
	, 15.0)
	check("pause host: gast krijgt de melding dat de host pauzeerde", told)
	check("pause host: run-staat van de host opgeruimd (OnlineDlsRun niet meer actief)", await wait_until(func() -> bool: return not OnlineDlsRun.active, 10.0))
	hook_cmd("resume host @now")
	await _frames(10)
	check("resume host: gelogd", await wait_until(func() -> bool: return _host_logged("resume host"), 5.0))


## Colosseum easy gaat open met het best_floor-record van de HOST (>= 3). Zoals mp_colo_board_tests: record schrijven,
## aan het eind terugzetten.
func _open_easy_circuit(hal: OnlineHal) -> void:
	var uid := str(hal.lobby.host_party_row().get("uid", "")).to_lower() if hal != null and hal.lobby != null else ""
	if uid == "":
		return
	var path := ProjectSettings.globalize_path(MpProgressC.PATH)
	_progress_had = FileAccess.file_exists(MpProgressC.PATH)
	_progress_backup = FileAccess.get_file_as_string(MpProgressC.PATH) if _progress_had else ""
	_progress_touched = true
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var rec := MpProgressC.empty_record()
	rec["best_floor"] = {"easy": 3}
	var f := FileAccess.open(MpProgressC.PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": {uid: rec}}))
		f.close()


func _restore_progress() -> void:
	if not _progress_touched:
		return
	if _progress_had:
		var f := FileAccess.open(MpProgressC.PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_progress_backup)
			f.close()
	elif FileAccess.file_exists(MpProgressC.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MpProgressC.PATH))
	_progress_touched = false

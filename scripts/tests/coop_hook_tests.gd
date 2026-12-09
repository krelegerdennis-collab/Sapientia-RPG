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


const SLOW := 30.0   # seconden; bovengrens per stap (we pollen op toestand). Gast-proces start/join flaket onder CPU-belasting.
const ROOM_WAIT := 45.0


func _diag(tag: String) -> void:
	var cs := get_tree().current_scene
	var r := _run_scene()
	var hl := GameState.coop_lobby()
	if hl != null:
		print("INFO  diag[%s]: host ready0=%s ready1=%s start_enabled_hal=%s" % [tag, hl.seat_ready(0), hl.seat_ready(1), _hal() != null and _hal().start_enabled()])
	print("INFO  diag[%s]: host scene=%s lobby=%s players=%s run=%s colo=%s | gast=%s" % [tag,
			cs.scene_file_path if cs != null else "-",
			GameState.coop_lobby().room_code if GameState.coop_lobby() != null else "-",
			GameState.coop_lobby().player_count() if GameState.coop_lobby() != null else -1,
			r != null, (r.colo.phase if r != null and r.colo != null else "-"), JSON.stringify(_guest())])


## Zelfde stappen en labels als --coopplaytesttest, maar met ruime bovengrenzen (SLOW i.p.v. STEP).
func _start_round(hal: OnlineHal, tag: String) -> bool:
	hal.toggle_ready()
	_cmd("ready")
	var ready := await wait_until(func() -> bool: return hal.start_enabled(), SLOW)
	check("ronde %s: host en gast Ready, Start aan" % tag, ready)
	if not ready:
		_diag("ready")
		return false
	check("ronde %s: host drukt Start" % tag, hal.press_start())
	var host_live := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.is_live()
	, SLOW)
	check("ronde %s: host laadt de online run" % tag, host_live)
	var guest_live := await wait_until(func() -> bool: return bool(_guest().get("run_ready", false)), SLOW)
	check("ronde %s: gast krijgt Start en laadt de online run" % tag, guest_live)
	if not host_live or not guest_live:
		_diag("start")
		return false
	var r := _run_scene()
	check("ronde %s: zelfde seed en verdieping (gast volgt de host)" % tag, OnlineDlsRun.active and OnlineDlsRun.floor_no == 1 and int(_guest().get("run_seed", -1)) == OnlineDlsRun.run_seed)
	check("ronde %s: Terug naar lobby-knop zichtbaar" % tag, r.leave_button() != null and r.leave_button().is_visible_in_tree())
	return true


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
	, ROOM_WAIT)


## Na een "rejoin guest" met een LEVEND gast-proces: eerst wachten tot de gast zelf meldt dat de rejoin klaar is
## (teller rejoin_done in zijn status; de oude toestand "gast in de kamer" is anders nog even waar), dan de kamer.
func _rejoined_in_room(code: String, done_before: int) -> bool:
	var done := await wait_until(func() -> bool: return int(_guest().get("rejoin_done", 0)) > done_before, ROOM_WAIT)
	return done and await _both_in_room(code)


func _rejoin_done() -> int:
	return int(_guest().get("rejoin_done", 0))


func _ready_both(hal: OnlineHal) -> bool:
	hal.toggle_ready()
	_cmd("ready")
	return await wait_until(func() -> bool: return hal.start_enabled(), SLOW)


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
	var dead := await wait_until(func() -> bool: return first_pid > 0 and not OS.is_process_running(first_pid), SLOW)
	check("kill guest: gast-proces is hard weg", dead)
	check("kill guest: host logt de gebeurtenis guest_gone voor rejoin", await wait_until(func() -> bool: return _host_logged("rejoin guest @guest_gone"), SLOW))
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
	var done3 := _rejoin_done()
	hook_cmd("rejoin guest @now+0.5")
	var rej := await _rejoined_in_room(code, done3)
	check("rejoin guest (levend proces): gast terug in dezelfde kamer", rej)
	check("rejoin guest (levend proces): zelfde gast-proces", _guest_pid == pid3 and _guest_alive() and int(_guest().get("rejoins", 0)) == 1)
	if not rej:
		print("INFO  gast-staat: %s" % JSON.stringify(_guest()))
		return

	# 4. Colosseum: back_to_lobby both midden in golf 1 (na de start gewapend, vaste tijd), daarna kill + rejoin mid-golf.
	hal = _hal()
	_open_easy_circuit(hal)
	if hal == null or not await _ready_both(hal):
		check("colo: host en gast Ready", false)
		_diag("colo ready")
		return
	check("colo: host drukt Start (easy)", _hal().press_start_colo("easy"))
	if not await _colo_wave_live():
		return
	var b2l_line := "back_to_lobby both @at:%.3f" % (Time.get_unix_time_from_system() + 1.5)
	hook_cmd(b2l_line)
	var out := await wait_until(func() -> bool:
		return _host_logged(b2l_line) and _guest_logged(b2l_line) and not OnlineDlsRun.active and not bool(_guest().get("in_run", true))
	, SLOW)
	check("colo mid-golf: back_to_lobby both: geen van beide zit nog in de run", out)
	if not out:
		_diag("colo b2l")
	var done4 := _rejoin_done()
	hook_cmd("rejoin guest @now")
	var rej2 := await _rejoined_in_room(code, done4)
	check("colo: gast terug in de kamer na back_to_lobby", rej2)
	if not rej2:
		_diag("colo rejoin")
		return
	hal = _hal()
	if hal == null or not await _ready_both(hal):
		check("colo (2): host en gast Ready", false)
		_diag("colo2 ready")
		return
	var pid_c := _guest_pid
	# Gewapend VÓÓR de start (de gebeurtenis colo_wave_started:1 moet gevangen worden); kill 2 s na het begin van de golf.
	hook_cmd("rejoin guest @guest_gone+1")
	hook_cmd("kill guest @colo_wave_started:1+2")
	check("colo (2): host drukt Start (easy)", _hal().press_start_colo("easy"))
	var wave2 := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.is_live() and OnlineDlsRun.is_colo() and r.colo != null and str(r.colo.phase) == "wave"
	, SLOW)
	check("colo (2): host staat midden in golf 1", wave2)
	if not wave2:
		_diag("colo2 wave")
	var killed := await wait_until(func() -> bool: return not OS.is_process_running(pid_c), SLOW)
	check("colo mid-golf: kill guest: gast-proces hard weg", killed)
	if not killed:
		_diag("colo kill")
	var still := _run_scene()
	check("colo mid-golf: de run loopt voor de host door", still != null and OnlineDlsRun.is_colo())
	var respawned := await wait_until(func() -> bool: return _guest_pid != pid_c and _guest_alive(), SLOW)
	check("colo mid-golf: rejoin guest: host start een nieuw gast-proces", respawned)
	var rejoined := await wait_until(func() -> bool:
		var g := _guest()
		return int(g.get("phase", -1)) == LanLobby.Phase.IN and int(g.get("slot", -1)) >= 1
	, SLOW)
	check("colo mid-golf: de nieuwe gast heeft weer een stoel in dezelfde kamer", rejoined)
	if not rejoined:
		_diag("colo kill")
	# Terug naar de kamer: host beëindigt de run. Een gast die midden in de golf instapte staat daarna niet vanzelf
	# meer in de kamer (waargenomen gedrag, hier niet getoetst); rejoin haalt hem terug.
	var r2 := _run_scene()
	if r2 != null and r2.leave_button() != null:
		r2.leave_button().pressed.emit()
	await wait_until(func() -> bool: return _run_scene() == null and not OnlineDlsRun.active, SLOW)
	var done5 := _rejoin_done()
	hook_cmd("rejoin guest @now")
	var room_again := await _rejoined_in_room(code, done5)
	check("colo: na de host-stop haalt rejoin de gast terug in de kamer", room_again)
	if not room_again:
		_diag("colo host-stop")
		return

	# 5. pause host (app-suspend) mid-verdieping: gast krijgt de melding, run-staat wordt opgeruimd.
	hal = _hal()
	if hal == null or not await _start_round(hal, "pause"):
		return
	# Oude sticky melding telt niet mee voor dit scenario.
	_cmd("clear_message_seen")
	await wait_until(func() -> bool: return str(_guest().get("last_cmd", "")) == "clear_message_seen" and str(_guest().get("message_seen", "")) == "", 5.0)
	hook_cmd("pause host @now+0.5")
	# Observable = wat de gast ECHT te zien krijgt. "message" = nu zichtbaar op het MESSAGE-scherm.
	# "message_seen" = sticky; mag alleen winnen als de gast al in de hub staat (niet in_run, scene
	# archive_gate of online_hal). hall_message alleen is NIET genoeg (nog niet getoond).
	var told := await wait_until(func() -> bool: return _pause_visible(_guest()), SLOW)
	check("pause host: gast krijgt de melding dat de host pauzeerde", told)
	var g_after := _guest()
	print("INFO  pause host: tak=%s scene=%s in_run=%s in_hal=%s message=%s message_seen=%s hall_message(nog niet getoond)=%s" % [
			_pause_branch(g_after), g_after.get("scene", "?"), g_after.get("in_run", "?"), g_after.get("in_hal", "?"),
			JSON.stringify(g_after.get("message", "")), JSON.stringify(g_after.get("message_seen", "")), JSON.stringify(g_after.get("hall_message", ""))])
	if not told:
		_diag("pause")
	check("pause host: run-staat van de host opgeruimd (OnlineDlsRun niet meer actief)", await wait_until(func() -> bool: return not OnlineDlsRun.active, SLOW))
	hook_cmd("resume host @now")
	await _frames(10)
	check("resume host: gelogd", await wait_until(func() -> bool: return _host_logged("resume host"), 5.0))



func _guest_in_hub(g: Dictionary) -> bool:
	if bool(g.get("in_run", true)):
		return false
	var scene := str(g.get("scene", ""))
	return scene.ends_with("archive_gate.tscn") or scene.ends_with("online_hal.tscn")


func _pause_visible(g: Dictionary) -> bool:
	if str(g.get("message", "")).to_lower().contains("paused"):
		return true
	return str(g.get("message_seen", "")).to_lower().contains("paused") and _guest_in_hub(g)


func _pause_branch(g: Dictionary) -> String:
	if str(g.get("message", "")).to_lower().contains("paused"):
		return "message"
	if str(g.get("message_seen", "")).to_lower().contains("paused") and _guest_in_hub(g):
		return "message_seen"
	return "geen"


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


## Colosseum draait: host in de arena, gast live in de run, en de golf zelf loopt (host: director in fase "wave").
func _colo_wave_live() -> bool:
	var live := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.is_live() and OnlineDlsRun.is_colo() and bool(_guest().get("run_ready", false))
	, SLOW)
	check("colo: host en gast in de arena", live)
	if not live:
		_diag("colo live")
		return false
	var wave := await wait_until(func() -> bool:
		var r := _run_scene()
		return r != null and r.colo != null and str(r.colo.phase) == "wave" and bool(_guest().get("in_run", false))
	, SLOW)
	check("colo: golf loopt (host in fase wave, gast in de run)", wave)
	if not wave:
		_diag("colo wave")
	return wave

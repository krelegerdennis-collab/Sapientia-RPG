extends Node
## Mid-run command hook voor --coopplaytesttest (host-proces) en --coopplaytestgast (gast-proces).
## Alleen test-harnas: geen gameplay-code. Zonder hook-bestand en zonder nieuwe opdrachten doet dit niets.
##
## SYNTAX (één opdracht per regel; lege regels en regels met # worden genegeerd):
##
##     <cmd> [host|guest|both] [@<when>[+<sec>]]
##
## cmd (target-default tussen haakjes):
##   pause          (host)   levert NOTIFICATION_APPLICATION_PAUSED aan de hele boom, zoals het OS bij app-suspend
##   resume         (host)   idem NOTIFICATION_APPLICATION_RESUMED
##   kill           (guest)  harde exit van het gast-proces (SIGKILL/TerminateProcess), geen nette disconnect
##   rejoin         (guest)  gast komt terug in dezelfde kamer. Gast leeft nog: eigen verbinding wegdoen
##                           (LEAVE) en opnieuw joinen. Gast is dood (na kill): de host start een nieuw gast-proces
##   back_to_lobby  (both)   drukt de "Back to lobby"-knop van de run (leave); host, gast of beide tegelijk.
##                           Is er (nog) geen run, dan 3 s opnieuw proberen en pas daarna overslaan (gelogd)
##   ready          (both)   zet Ready in de online hal aan/uit (zoals de knop)
##   start          (host)   host drukt Start in de online hal (alleen als Start aan staat)
## target: host | guest | both. "kill both" = alleen de gast (de host is het testproces zelf).
## when (default now):
##   now                      volgende frame
##   run_started              een online run (dungeon of Colosseum) wordt live
##   floor_started[:N]        een dungeon-verdieping wordt live (alleen verdieping N als :N is gegeven)
##   colo_wave_started[:N]    een Colosseum-golf begint (alleen golf N als :N is gegeven)
##   guest_gone               (alleen host-proces) het gast-proces is niet meer actief
##   at:<unix_sec>            vaste wandklok-tijd (Time.get_unix_time_from_system()); beide processen op één
##                            laptop vuren dan binnen een frame: "beide tegelijk"
##   +<sec>                   achtervoegsel: wacht nog <sec> seconden na de gebeurtenis, bv. @floor_started+1.5
## Een regel vuurt één keer, bij de EERSTE gebeurtenis na het inlezen (oude gebeurtenissen tellen niet mee).
## Beide processen lezen hetzelfde bestand; elk voert alleen uit wat voor zijn rol is. Bij "both" en een
## gebeurtenis zonder at: vuren ze elk op hun eigen waarneming (host en gast kunnen dus enkele frames/tientallen ms
## verschillen); gebruik @at:<t> als het echt gelijktijdig moet.
##
## VOORBEELDEN
##   kill guest @colo_wave_started:2+2        gast valt weg 2 s na het begin van golf 2
##   rejoin guest @guest_gone+1               ...en komt 1 s nadat het proces weg is terug
##   back_to_lobby both @at:1764800000.5      beide spelers drukken tegelijk op Back to lobby
##   pause host @floor_started:2+3            host-app naar de achtergrond, 3 s na het begin van verdieping 2
##   resume host @now+5                       5 s later weer terug
##
## BRON: bestand uit env COOPPLAY_HOOKCMD (of --hookcmd=<pad> bij het host-proces; de gast erft de env), en de
## gewone --cmd-regels van de gast (onbekende opdrachten gaan naar dit hook). Regels mogen worden toegevoegd
## terwijl de test loopt. Het host-proces kan ook direct submit("...") aanroepen (zie coop_playtest_tests.gd).
## Het gast-proces schrijft zijn uitgevoerde regels naar <bestand>.done_guest: een opnieuw gestart gast voert
## een regel dus niet nog eens uit. Alles wat vuurt staat in `fired` (gast-status: veld "hook"; host: INFO-regels).

const ENV_PATH := "COOPPLAY_HOOKCMD"
const VERBS := ["pause", "resume", "kill", "rejoin", "back_to_lobby", "ready", "start"]
const TARGET_DEFAULT := {
	"pause": "host", "resume": "host", "kill": "guest", "rejoin": "guest",
	"back_to_lobby": "both", "ready": "both", "start": "host",
}
const POLL_SEC := 0.2
## back_to_lobby zonder lopende run: zo lang opnieuw proberen voor we het overslaan.
const BACK_RETRY_SEC := 3.0

## "host" of "guest": de rol van dit proces.
var role := "host"
var path := ""
var fired: Array = []
## Host-proces: () -> bool (leeft het gast-proces nog?) en () -> void (nieuw gast-proces starten).
var guest_alive := Callable()
var guest_respawn := Callable()

var _lines_seen := 0
var _pending: Array = []   # {line, cmd, target, ev, arg, delay, at, fire_at, idx}
var _last_key: Dictionary = {}
var _guest_was_alive := false
var _poll := 0.0
var _next_idx := 0
var _done_file := ""
var _skip_idx: Dictionary = {}


static func env_path() -> String:
	return OS.get_environment(ENV_PATH)


func setup(p_role: String, p_path: String) -> void:
	role = p_role
	path = p_path
	process_mode = Node.PROCESS_MODE_ALWAYS
	if path != "" and role == "guest":
		_done_file = path + ".done_guest"
		# Opnieuw gestarte gast: regels die een vorige gast al uitvoerde (of liet vuren) niet herhalen.
		if FileAccess.file_exists(_done_file):
			for s in FileAccess.get_file_as_string(_done_file).split("\n", false):
				_skip_idx[int(s)] = true


## Voeg één opdrachtregel toe (vanuit code of de gast-cmd). Geeft false bij een onbekende/ongeldige regel.
func submit(line: String, idx: int = -1) -> bool:
	var e := parse(line)
	if e.is_empty():
		if line.strip_edges() != "" and not line.strip_edges().begins_with("#"):
			_log("ignored: %s" % line.strip_edges())
		return false
	if idx < 0:
		idx = 1000000 + _next_idx
		_next_idx += 1
	e["idx"] = idx
	if idx < 1000000 and _skip_idx.has(idx):
		return true
	if not _for_me(e):
		return true
	e["armed_at"] = Time.get_ticks_msec()
	e["fire_at"] = -1.0
	_pending.append(e)
	return true


## Pure parser (ook voor tests): {} bij ongeldig, anders {line, cmd, target, ev, arg, delay, at}.
static func parse(line: String) -> Dictionary:
	var toks := line.strip_edges().split(" ", false)
	if toks.is_empty() or str(toks[0]).begins_with("#"):
		return {}
	var cmd := str(toks[0])
	if not VERBS.has(cmd):
		return {}
	var target: String = TARGET_DEFAULT[cmd]
	var when := "now"
	for i in range(1, toks.size()):
		var t := str(toks[i])
		if t.begins_with("@"):
			when = t.substr(1)
		elif t == "host" or t == "guest" or t == "both":
			target = t
		else:
			return {}
	var delay := 0.0
	var plus := when.rfind("+")
	if plus > 0:
		var d := when.substr(plus + 1)
		if not d.is_valid_float():
			return {}
		delay = float(d)
		when = when.substr(0, plus)
	var ev := when
	var arg := -1.0
	if when.begins_with("at:"):
		ev = "at"
		if not when.substr(3).is_valid_float():
			return {}
		arg = float(when.substr(3))
	elif when.contains(":"):
		ev = when.get_slice(":", 0)
		var n := when.get_slice(":", 1)
		if not n.is_valid_int():
			return {}
		arg = float(n)
	if not ["now", "run_started", "floor_started", "colo_wave_started", "guest_gone", "at"].has(ev):
		return {}
	if target == "both" and cmd == "kill":
		target = "guest"
	if cmd == "rejoin" and target == "both":
		target = "guest"
	return {"line": line.strip_edges(), "cmd": cmd, "target": target, "ev": ev, "arg": arg, "delay": delay}


func _for_me(e: Dictionary) -> bool:
	var tg := str(e["target"])
	if tg == "both" or tg == role:
		return true
	# De host start een dode gast opnieuw (rejoin guest).
	return role == "host" and str(e["cmd"]) == "rejoin" and tg == "guest"


func _process(delta: float) -> void:
	_poll += delta
	if path != "" and _poll >= POLL_SEC:
		_poll = 0.0
		_read_file()
	var occurred := _events()
	var now := Time.get_ticks_msec()
	var unix := Time.get_unix_time_from_system()
	for e in _pending.duplicate():
		var due := false
		if float(e["fire_at"]) < 0.0:
			var hit := false
			match str(e["ev"]):
				"now":
					hit = true
				"at":
					hit = unix >= float(e["arg"])
				_:
					if occurred.has(e["ev"]):
						hit = float(e["arg"]) < 0.0 or int(occurred[e["ev"]]) == int(e["arg"])
			if hit:
				e["fire_at"] = float(now) + float(e["delay"]) * 1000.0
		if float(e["fire_at"]) >= 0.0 and float(now) >= float(e["fire_at"]):
			due = true
		if due:
			_pending.erase(e)
			_fire(e)


func _read_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	while _lines_seen < lines.size():
		var idx := _lines_seen
		_lines_seen += 1
		submit(str(lines[idx]), idx)


## Gebeurtenissen van dit frame: naam -> nummer (verdieping/golf; 0 = geen nummer).
func _events() -> Dictionary:
	var out := {}
	var cs := get_tree().current_scene
	var run: Node = cs if cs != null and cs.is_in_group("online_run") else null
	if run != null and run.has_method("is_live") and run.is_live():
		var sid := run.get_instance_id()
		if _changed("run_started", str(sid)):
			out["run_started"] = 0
		if OnlineDlsRun.active and not OnlineDlsRun.is_colo():
			if _changed("floor_started", "%d:%d:%d" % [sid, OnlineDlsRun.run_seed, OnlineDlsRun.floor_no]):
				out["floor_started"] = OnlineDlsRun.floor_no
		elif OnlineDlsRun.is_colo():
			var w := _colo_wave(run)
			if w > 0 and _changed("colo_wave_started", "%d:%d" % [sid, w]):
				out["colo_wave_started"] = w
	if role == "host" and guest_alive.is_valid():
		var alive := bool(guest_alive.call())
		if _guest_was_alive and not alive:
			out["guest_gone"] = 0
		_guest_was_alive = alive
	return out


static func _colo_wave(run: Node) -> int:
	# Host: de director; gast: het laatst ontvangen COLO_STATE. Alleen tijdens de golf zelf.
	var director: Variant = run.get("colo")
	if director != null and is_instance_valid(director):
		return int(director.wave) if str(director.phase) == "wave" else 0
	var st: Variant = run.get("colo_state")
	if st is Dictionary and bool((st as Dictionary).get("ok", false)) and str((st as Dictionary).get("ph", "")) == "wave":
		return int((st as Dictionary).get("w", 0))
	return 0


func _changed(ev_name: String, key: String) -> bool:
	if str(_last_key.get(ev_name, "")) == key:
		return false
	_last_key[ev_name] = key
	return true


func _fire(e: Dictionary) -> void:
	var idx := int(e["idx"])
	if role == "guest" and idx < 1000000 and _done_file != "" and not e.has("retry_until"):
		# Vóór het uitvoeren opschrijven: ook een kill laat dan een spoor na.
		var f := FileAccess.open(_done_file, FileAccess.READ_WRITE if FileAccess.file_exists(_done_file) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_string("%d\n" % idx)
			f.close()
	var cmd := str(e["cmd"])
	# Host-proces bij "rejoin guest": een levende gast regelt het zelf; dan niets doen en niets loggen.
	if role == "host" and cmd == "rejoin" and (not guest_alive.is_valid() or bool(guest_alive.call())):
		return
	if cmd == "back_to_lobby" and not _in_run():
		# Trage machine: de run is er (nog) niet; even blijven proberen i.p.v. de regel te verliezen.
		if not e.has("retry_until"):
			e["retry_until"] = Time.get_ticks_msec() + int(BACK_RETRY_SEC * 1000.0)
		if Time.get_ticks_msec() < int(e["retry_until"]):
			e["fire_at"] = float(Time.get_ticks_msec()) + 250.0
			_pending.append(e)
			return
	_log("%s (t=%.1fs)" % [e["line"], Time.get_ticks_msec() / 1000.0])
	match cmd:
		"pause":
			get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		"resume":
			get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		"kill":
			if role == "guest":
				OS.kill(OS.get_process_id())
			else:
				_log("kill: alleen de gast (host-proces blijft draaien)")
		"rejoin":
			await _rejoin()
		"back_to_lobby":
			if _in_run():
				get_tree().current_scene.leave_button().pressed.emit()
			else:
				_log("back_to_lobby: geen online run (overgeslagen)")
		"ready":
			var hal := get_tree().current_scene
			if hal is OnlineHal:
				(hal as OnlineHal).toggle_ready()
		"start":
			var hal2 := get_tree().current_scene
			if hal2 is OnlineHal and (hal2 as OnlineHal).start_enabled():
				(hal2 as OnlineHal).press_start()
			else:
				_log("start: Start staat niet aan (overgeslagen)")


func _in_run() -> bool:
	var cs := get_tree().current_scene
	return cs != null and cs.is_in_group("online_run") and cs.has_method("leave_button") and cs.leave_button() != null


func _rejoin() -> void:
	if role == "host":
		# Alleen als het gast-proces echt weg is; een levende gast regelt dit zelf.
		if guest_alive.is_valid() and not bool(guest_alive.call()) and guest_respawn.is_valid():
			await guest_respawn.call()
		return
	var owner_node := get_parent()
	if owner_node != null and owner_node.has_method("hook_rejoin"):
		await owner_node.hook_rejoin()


func _log(text: String) -> void:
	fired.append(text)
	print("INFO  hook[%s]: %s" % [role, text])

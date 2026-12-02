extends Node
## Fase 7-voorbereiding: Archive Gate als geldige MP-bestemming (gaten uit COMBAT #619).
## Runner-only.  godot --path . -- --mpp7preptest
## Geen hub-UI, geen winkel, geen modusplaten, geen art. archive_gate.tscn bestaat nog niet.

const MpSessionC := preload("res://scripts/mp/mp_session.gd")

const HALL := "res://scenes/coop/online_hal.tscn"
const GATE := "res://scenes/mp/archive_gate.tscn"
const TITLE := "res://scenes/ui/title.tscn"
const RUN := "res://scenes/online/online_run.tscn"
const STORY := "res://scenes/maps/wilgendal.tscn"

var failures := 0
var passes := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passes += 1
		print("  OK  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_p7_prep_tests ===")
	_allowlist()
	_routing()
	_enter_exit()
	_solo()
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _allowlist() -> void:
	check("constante Archive Gate-pad (PLAN §7)", GameState.ARCHIVE_GATE_SCENE == GATE)
	check("online_hal blijft een geldige MP-hub-scene", GameState.mp_is_allowed_mp_scene(HALL))
	check("archive_gate is een geldige MP-hub-scene (het gat uit #619)", GameState.mp_is_allowed_mp_scene(GATE))
	check("titel zonder allow_title geweigerd", not GameState.mp_is_allowed_mp_scene(TITLE, false))
	check("titel met allow_title toegestaan", GameState.mp_is_allowed_mp_scene(TITLE, true))
	check("dungeon-run is geen enter_mp-grens", not GameState.mp_is_allowed_mp_scene(RUN, true))
	check("verhaal-map is geen enter_mp-grens", not GameState.mp_is_allowed_mp_scene(STORY, true))
	check("leeg pad geweigerd", not GameState.mp_is_allowed_mp_scene("", true))


func _routing() -> void:
	# Scene bestaat nog niet: veilige fallback naar de huidige hal.
	check("archive_gate.tscn ontbreekt in deze branch", not GameState.mp_hub_exists()
			and not ResourceLoader.exists(GATE))
	check("mp_hub_scene valt terug op online_hal", GameState.mp_hub_scene() == HALL)
	var hub: Dictionary = GameState.mp_resolve_destination("archive_gate")
	check("verzoek archive_gate: ok + fallback-vlag", bool(hub.get("ok", false)) and bool(hub.get("fallback", false)))
	check("verzoek archive_gate: pad is de hal", str(hub.get("path", "")) == HALL)
	check("reden missing_archive_gate", str(hub.get("reason", "")) == "missing_archive_gate")
	var same: Dictionary = GameState.mp_resolve_destination(GATE)
	check("host en gast krijgen hetzelfde pad (zelfde resolver)",
			str(same.get("path", "")) == str(hub.get("path", "")) and bool(same.get("ok", false)))
	var hall: Dictionary = GameState.mp_resolve_destination(HALL)
	check("expliciet online_hal blijft online_hal (geen redirect in deze PR)",
			bool(hall.get("ok", false)) and str(hall.get("path", "")) == HALL and not bool(hall.get("fallback", true)))
	var empty: Dictionary = GameState.mp_resolve_destination("")
	check("leeg verzoek = hub (met fallback zolang de scene ontbreekt)",
			bool(empty.get("ok", false)) and str(empty.get("path", "")) == HALL)
	var bad: Dictionary = GameState.mp_resolve_destination(RUN)
	check("run-scene geweigerd (geen stille switch)", not bool(bad.get("ok", true)) and str(bad.get("path", "x")) == "")
	check("reden not_allowed", str(bad.get("reason", "")) == "not_allowed")
	var story: Dictionary = GameState.mp_resolve_destination(STORY)
	check("verhaal-map geweigerd", not bool(story.get("ok", true)) and str(story.get("reason", "")) == "not_allowed")
	var title_no: Dictionary = GameState.mp_resolve_destination(TITLE, false)
	check("titel zonder allow_title geweigerd als bestemming", not bool(title_no.get("ok", true)))
	var title_yes: Dictionary = GameState.mp_resolve_destination(TITLE, true)
	check("titel met allow_title toegestaan als bestemming",
			bool(title_yes.get("ok", false)) and str(title_yes.get("path", "")) == TITLE)


func _enter_exit() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var sess: MpSession = MpSessionC.new()
	var cur := ""
	if GameState.is_inside_tree() and GameState.get_tree().current_scene != null:
		cur = String(GameState.get_tree().current_scene.scene_file_path)
	# Zonder allow_title mag enter_mp alleen op een hub-scene (niet op de titel).
	if cur != HALL and cur != GATE:
		var refused := not GameState.enter_mp(sess, false)
		check("enter_mp zonder allow_title weigert buiten de hub (R1)", refused and not GameState.in_mp())
	else:
		check("huidige scene is al een hub (onverwacht in deze suite)", false)
	# allow_title = huidige scene is de titel (zo draait de runner meestal) → enter_mp slaagt.
	# Op een andere niet-hub-scene zou het weigeren; dat pad dekt mp_is_allowed_mp_scene(RUN).
	if cur == TITLE:
		check("enter_mp op de titel met allow_title", GameState.enter_mp(sess, true) and GameState.in_mp())
		GameState.exit_mp()
		check("exit_mp zet in_mp uit", not GameState.in_mp())
	else:
		var refused_title := not GameState.enter_mp(sess, true)
		check("enter_mp(allow_title) weigert als de huidige scene geen titel/hub is",
				refused_title and not GameState.in_mp())
	check("mp_is_allowed_mp_scene dekt precies titel+hal+gate",
			GameState.mp_is_allowed_mp_scene(HALL) and GameState.mp_is_allowed_mp_scene(GATE)
			and GameState.mp_is_allowed_mp_scene(TITLE, true)
			and not GameState.mp_is_allowed_mp_scene(RUN))


func _solo() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	check("solo: niet in_mp", not GameState.in_mp())
	check("solo: active is solo_player", GameState.active == GameState.solo_player)
	# Geen archive_gate-scene geladen, geen hub-UI aangemaakt.
	check("geen archive_gate.tscn in de boom", not ResourceLoader.exists(GATE))

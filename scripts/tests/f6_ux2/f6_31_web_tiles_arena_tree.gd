extends RefCounted
## F6-31: vijf huis_interieur-muurtegels (+ _n) in het Web-exportfilter, en
## een arena-golfwissel zonder is_inside_tree-fout (Continue via de HUD).
## Registratie: map-scan in scripts/tests/f6_ux2_tests.gd (--f6uxtest2).

const MapLightingC := preload("res://scripts/map_lighting.gd")
const ReleaseFlags := preload("res://scripts/data/release_flags.gd")
const Host := preload("res://scripts/arena/arena_host.gd")
const HALL := "res://scenes/arena/arena_hall.tscn"
const PRESETS := "res://export_presets.cfg"

const WALL_TILES := [
	"wall_cap",
	"wall_face_top",
	"wall_face_bottom",
	"wall_post_bottom",
	"wall_post_top",
]


func needs_game() -> bool:
	return false


func run(t: Node) -> void:
	_check_export_filter(t)
	_check_images(t)
	await _check_wave_change(t)


func _rel_paths() -> Array[String]:
	var out: Array[String] = []
	for n in WALL_TILES:
		out.append("assets/tiles/huis_interieur/%s.png" % n)
		out.append("assets/hd2d/tiles/huis_interieur/%s_n.png" % n)
	return out


func _check_export_filter(t: Node) -> void:
	var txt := FileAccess.get_file_as_string(PRESETS)
	t.check("export_presets.cfg leesbaar", not txt.is_empty())
	var filt := _web_include_filter(txt)
	t.check("Web include_filter aanwezig", not filt.is_empty())
	for rel in _rel_paths():
		t.check("Web-filter dekt %s" % rel, _filter_covers(filt, rel))
	for naam in ["Android", "Android arm64", "Android AAB"]:
		var other := _preset_include_filter(txt, naam)
		t.check("%s include_filter zonder huis_interieur" % naam, other != "" and "huis_interieur" not in other)


func _web_include_filter(txt: String) -> String:
	return _preset_include_filter(txt, "Web")


func _preset_include_filter(txt: String, naam: String) -> String:
	var parts := txt.split("[preset.")
	for p in parts:
		if not p.contains("name=\"%s\"" % naam):
			continue
		for line in p.split("\n"):
			var s := line.strip_edges()
			if s.begins_with("include_filter="):
				return s.trim_prefix("include_filter=").trim_prefix("\"").trim_suffix("\"")
	return ""


func _filter_covers(include_filter: String, rel_path: String) -> bool:
	for raw in include_filter.split(","):
		var pat := raw.strip_edges()
		if pat.is_empty():
			continue
		if rel_path.match(pat):
			return true
	return false


func _check_images(t: Node) -> void:
	for rel in _rel_paths():
		var path := "res://" + rel
		var img: Image = MapLightingC.image_from_res(path)
		t.check("%s laadt als Image" % rel, img != null and not img.is_empty())
		if img != null and not img.is_empty():
			t.check("%s is 16x16" % rel, img.get_width() == 16 and img.get_height() == 16)


func _check_wave_change(t: Node) -> void:
	var prev_override: int = ReleaseFlags.arena_enabled_override
	var prev_style: Variant = Settings.get_value("battle_style")
	ReleaseFlags.arena_enabled_override = 1
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	# Geen new_game/change_map: de f6uxtest2-suite is al in Wilgendal. begin()
	# moet in hetzelfde frame als add_child, anders stuurt _redirect_stale_hall
	# de current_scene naar de lobby.
	if GameState.party.is_empty():
		GameState.add_member("dennis")
	var arena: Node = Host.ensure()
	if str(arena.phase) != "lobby" and arena.has_method("abandon"):
		arena.abandon()
	arena.run_seed = 77
	var host := Node.new()
	host.name = "F6_31_HallHost"
	t.get_tree().root.add_child(host)
	var hall: Node = (load(HALL) as PackedScene).instantiate()
	host.add_child(hall)
	arena.begin()
	await t.pframes(20)
	t.check("golf 1 start", str(arena.phase) == "wave" and int(arena.wave) == 1 and hall.monsters.size() > 0)
	var ms: Array = hall.monsters.duplicate()
	for m in ms:
		if hall.som != null:
			hall.som._defeat_enemy(m)
		await t.pframes(1)
	await t.pframes(40)
	t.check("golf 1 cleared (choice)", str(arena.phase) == "choice")
	var hud := hall.get_node_or_null("ArenaHud")
	var btn: Button = hud.find_child("Continue", true, false) as Button if hud else null
	t.check("Continue-knop na golf 1", btn != null)
	if btn:
		btn.pressed.emit()
	elif arena.has_method("choose_continue"):
		arena.choose_continue.call_deferred()
	await t.pframes(25)
	t.check("golf 2 na Continue, knop al uit de boom", str(arena.phase) == "wave" and int(arena.wave) == 2)
	t.check("golf 2 heeft monsters", hall.monsters.size() > 0)
	if arena.has_method("abandon"):
		arena.abandon()
	host.queue_free()
	await t.pframes(4)
	ReleaseFlags.arena_enabled_override = prev_override
	Settings.set_value("battle_style", prev_style)
	if Dialog.is_open:
		Dialog.close()

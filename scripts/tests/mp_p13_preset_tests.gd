extends Node
## MP-split fase 13: export-preset "Android Co-op" (com.dennis.rpgprototype.coop).
## Runner-only (niet in tests.yml):  godot --path . -- --mpp13presettest
## Meet: preset bestaat en is uniek, pakket, feature coop_only, label, geen release-keystore, co-op-iconen
## bestaan met de juiste maat, en de andere presets (naam + pakket) zijn ongewijzigd. Alleen lezen.

const PRESETS := "res://export_presets.cfg"
const COOP := "Android Co-op"
const COOP_PKG := "com.dennis.rpgprototype.coop"
const COOP_LABEL := "SAPIENTIA Multiplayer"
const SOLO_PKG := "com.dennis.rpgprototype"
## Verwachte naam -> pakket van de presets die al bestonden (base 9711b73e).
const BESTAAND := {
	"Android": SOLO_PKG,
	"Android arm64": SOLO_PKG,
	"Web": "",
	"Web Co-op": "",
	"Android AAB": SOLO_PKG,
}
const ICONEN := {
	"launcher_icons/main_192x192": ["res://assets/ui/launcher/launcher_coop_main_192.png", 192],
	"launcher_icons/adaptive_foreground_432x432": ["res://assets/ui/launcher/launcher_coop_adaptive_fg_432.png", 432],
	"launcher_icons/adaptive_background_432x432": ["res://assets/ui/launcher/launcher_coop_adaptive_bg_432.png", 432],
}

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


func _run() -> void:
	var cfg := ConfigFile.new()
	check("export_presets.cfg laadt", cfg.load(PRESETS) == OK)
	var coop := ""
	var coop_n := 0
	var gezien := {}
	for sec in cfg.get_sections():
		var s := str(sec)
		if not s.begins_with("preset.") or s.ends_with(".options"):
			continue
		var naam := str(cfg.get_value(s, "name", ""))
		if naam == COOP:
			coop = s
			coop_n += 1
		else:
			gezien[naam] = str(cfg.get_value(s + ".options", "package/unique_name", ""))
	check("preset '%s' bestaat precies één keer (nu %d)" % [COOP, coop_n], coop_n == 1)
	if coop != "":
		_coop_tests(cfg, coop)
	_bestaande_tests(cfg, gezien)
	print("MPP13PRESETTEST %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	await get_tree().process_frame
	get_tree().quit(1 if failures > 0 else 0)


func _coop_tests(cfg: ConfigFile, sec: String) -> void:
	var o := sec + ".options"
	check("co-op: platform Android", str(cfg.get_value(sec, "platform", "")) == "Android")
	var pkg := str(cfg.get_value(o, "package/unique_name", ""))
	check("co-op: pakket %s (nu '%s')" % [COOP_PKG, pkg], pkg == COOP_PKG)
	check("co-op: pakket verschilt van solo %s" % SOLO_PKG, pkg != SOLO_PKG)
	check("co-op: custom_features coop_only", str(cfg.get_value(sec, "custom_features", "")) == "coop_only")
	check("co-op: label '%s'" % COOP_LABEL, str(cfg.get_value(o, "package/name", "")) == COOP_LABEL)
	var release: Array[String] = []
	for k in cfg.get_section_keys(o):
		if str(k).begins_with("keystore/release") and str(cfg.get_value(o, k, "")) != "":
			release.append(str(k))
	check("co-op: geen release-keystore ingesteld (%s)" % [release], release.is_empty())
	check("co-op: debug-keystore-velden leeg (editor-debugkey)",
			str(cfg.get_value(o, "keystore/debug", "")) == "" and str(cfg.get_value(o, "keystore/debug_user", "")) == ""
			and str(cfg.get_value(o, "keystore/debug_password", "")) == "")
	for key in ICONEN:
		var pad := str(cfg.get_value(o, key, ""))
		var verw: Array = ICONEN[key]
		check("co-op: %s == %s" % [key, verw[0]], pad == str(verw[0]))
		check("co-op: %s bestaat" % verw[0], FileAccess.file_exists(str(verw[0])))
		var img := Image.new()
		var err := img.load(ProjectSettings.globalize_path(str(verw[0])))
		check("co-op: %s is %dx%d" % [verw[0], verw[1], verw[1]],
				err == OK and img.get_width() == int(verw[1]) and img.get_height() == int(verw[1]))
	check("co-op: launcher_coop_icon_512.png bestaat",
			FileAccess.file_exists("res://assets/ui/launcher/launcher_coop_icon_512.png"))
	check("co-op: icon_coop.png bestaat", FileAccess.file_exists("res://icon_coop.png"))


func _bestaande_tests(cfg: ConfigFile, gezien: Dictionary) -> void:
	check("aantal andere presets ongewijzigd (%d)" % gezien.size(), gezien.size() == BESTAAND.size())
	for naam in BESTAAND:
		check("preset '%s' bestaat nog" % naam, gezien.has(naam))
		if gezien.has(naam) and str(BESTAAND[naam]) != "":
			check("preset '%s' pakket blijft %s" % [naam, BESTAAND[naam]], str(gezien[naam]) == str(BESTAAND[naam]))
	for sec in cfg.get_sections():
		var s := str(sec)
		if s.ends_with(".options") or str(cfg.get_value(s, "platform", "")) == "":
			continue
		var naam := str(cfg.get_value(s, "name", ""))
		if naam == COOP or str(cfg.get_value(s, "platform", "")) != "Android":
			continue
		check("preset '%s' houdt solo-launcher-icoon" % naam,
				str(cfg.get_value(s + ".options", "launcher_icons/main_192x192", "")) == "res://assets/ui/launcher/launcher_main_192.png")
		check("preset '%s' heeft geen coop_only-feature" % naam, str(cfg.get_value(s, "custom_features", "")) == "")
	check("Web Co-op houdt custom_features coop_only", _web_coop_feature(cfg) == "coop_only")


func _web_coop_feature(cfg: ConfigFile) -> String:
	for sec in cfg.get_sections():
		if not str(sec).ends_with(".options") and str(cfg.get_value(sec, "name", "")) == "Web Co-op":
			return str(cfg.get_value(sec, "custom_features", ""))
	return ""

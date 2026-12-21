extends RefCounted
class_name MpColoData
## MP-split P5 (co-op Colosseum), PR A: laadt en valideert data/mp/colosseum_circuits.json.
## Alleen LEZEN. Golven, archetypes, bazen-HP en doelregels ("target") zijn van RPG COMBAT;
## dit bestand valideert alleen de vorm. Beloningen staan hier niet (MpRewardRules.COLO_WAVES, D16).
## Sleutels die met "_" beginnen worden genegeerd (notities, TODO's voor COMBAT).
## Nog niet aangeroepen door een scene: geen runtime-effect (PR B bedraadt de run).

const GameDataC := preload("res://scripts/data/game_data.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

const PATH := "res://data/mp/colosseum_circuits.json"
const VERSION := 1
const STATUS_STUB := "stub"
const STATUS_READY := "ready"
## Golf -> archetype-sleutel van de baas (keuze 1a/7a). Alle andere golven hebben geen baas.
const BOSS_WAVES := {5: "chain_hound", 10: "the_redactor"}


## {ok, errors, data}. Ontbrekend of onleesbaar bestand = ok false.
static func load_default() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"ok": false, "errors": ["bestand ontbreekt: " + PATH], "data": {}}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var errors := validate(parsed)
	return {"ok": errors.is_empty(), "errors": errors, "data": parsed if parsed is Dictionary else {}}


static func is_ready(data: Dictionary) -> bool:
	return str(data.get("status", "")) == STATUS_READY


static func circuit(data: Dictionary, mode: String) -> Dictionary:
	var all: Variant = data.get("circuits", null)
	if not (all is Dictionary):
		return {}
	var c: Variant = (all as Dictionary).get(mode, {})
	return c if c is Dictionary else {}


## Golf n (1..10) van een circuit, of {}.
static func wave(data: Dictionary, mode: String, n: int) -> Dictionary:
	var rows: Variant = circuit(data, mode).get("waves", [])
	if not (rows is Array) or n < 1 or n > (rows as Array).size():
		return {}
	var row: Variant = (rows as Array)[n - 1]
	return row if row is Dictionary else {}


static func archetype(data: Dictionary, id: String) -> Dictionary:
	var all: Variant = data.get("archetypes", null)
	if not (all is Dictionary):
		return {}
	var a: Variant = (all as Dictionary).get(id, {})
	return a if a is Dictionary else {}


## Doelregel van een archetype: alleen LEZEN uit de stub (COMBAT vult/interpreteert). "" = onbekend.
static func target_rule(data: Dictionary, archetype_id: String) -> String:
	return str(archetype(data, archetype_id).get("target", ""))


## Baas-HP voor deze modus, of -1 als hp null is of ontbreekt. Getal >= 1 geldt voor elke modus.
static func boss_hp(data: Dictionary, archetype_id: String, mode: String) -> int:
	var a := archetype(data, archetype_id)
	if not a.has("hp") or a["hp"] == null:
		return -1
	var hp: Variant = a["hp"]
	if hp is Dictionary:
		var v: Variant = (hp as Dictionary).get(mode, null)
		if _is_int(v) and int(v) >= 1:
			return int(v)
		return -1
	if _is_num(hp) and float(hp) >= 1.0:
		return int(hp)
	return -1


## Baas-tint als Color, of null als tint null/ontbreekt/ongeldig is.
static func boss_tint(data: Dictionary, archetype_id: String) -> Variant:
	var a := archetype(data, archetype_id)
	if not a.has("tint") or a["tint"] == null:
		return null
	if a["tint"] is String and Color.html_is_valid(str(a["tint"])):
		return Color.html(str(a["tint"]))
	return null


## Alle vormfouten (leeg = geldig). Geen waarde-oordeel over balans.
static func validate(raw: Variant) -> Array[String]:
	var errs: Array[String] = []
	if not (raw is Dictionary):
		errs.append("root is geen object")
		return errs
	var d: Dictionary = raw
	if not _is_int(d.get("version", null)) or int(d["version"]) != VERSION:
		errs.append("version moet %d zijn" % VERSION)
	var status := str(d.get("status", ""))
	if status != STATUS_STUB and status != STATUS_READY:
		errs.append("status moet 'stub' of 'ready' zijn")
	var max_alive := 0
	if _is_int(d.get("max_alive", null)):
		max_alive = int(d["max_alive"])
	if max_alive < 1 or max_alive > Protocol.SNAPSHOT_ENEMY_BUDGET:
		errs.append("max_alive buiten 1..%d (snapshot-plafond)" % Protocol.SNAPSHOT_ENEMY_BUDGET)
	_check_h(d.get("h_factor", null), errs)
	_check_pause(d.get("pause", null), errs)
	_check_reinforce(d.get("reinforce", null), errs)
	var arch: Dictionary = {}
	if d.get("archetypes", null) is Dictionary:
		arch = d["archetypes"]
		_check_archetypes(arch, errs)
	else:
		errs.append("archetypes ontbreekt")
	if not (d.get("circuits", null) is Dictionary):
		errs.append("circuits ontbreekt")
		return errs
	var circuits: Dictionary = d["circuits"]
	for mode in MpRewardRulesC.MODES:
		if not (circuits.get(mode, null) is Dictionary):
			errs.append("circuit %s ontbreekt" % mode)
			continue
		_check_circuit(mode, circuits[mode], arch, max_alive, errs)
	return errs


static func _check_h(v: Variant, errs: Array[String]) -> void:
	if not (v is Array) or (v as Array).size() != Protocol.MAX_PLAYERS:
		errs.append("h_factor moet %d getallen hebben" % Protocol.MAX_PLAYERS)
		return
	var prev := 0.0
	for x in v:
		if not _is_num(x) or float(x) <= 0.0 or float(x) > 1.0 or float(x) < prev:
			errs.append("h_factor: elk getal in (0,1] en niet dalend")
			return
		prev = float(x)


static func _check_pause(v: Variant, errs: Array[String]) -> void:
	if not (v is Dictionary):
		errs.append("pause ontbreekt")
		return
	var p: Dictionary = v
	if not _int_in(p.get("sec", null), 1, 60):
		errs.append("pause.sec buiten 1..60")
	if not _int_in(p.get("heal_pct", null), 0, 100):
		errs.append("pause.heal_pct buiten 0..100")
	if not _int_in(p.get("ko_stand_pct", null), 1, 100):
		errs.append("pause.ko_stand_pct buiten 1..100")


static func _check_reinforce(v: Variant, errs: Array[String]) -> void:
	if not (v is Dictionary):
		errs.append("reinforce ontbreekt")
		return
	var r: Dictionary = v
	if not _int_in(r.get("batch_when_alive_le", null), 0, Protocol.SNAPSHOT_ENEMY_BUDGET):
		errs.append("reinforce.batch_when_alive_le buiten 0..8")
	if not _int_in(r.get("min_tiles_from_hero", null), 0, 30):
		errs.append("reinforce.min_tiles_from_hero buiten 0..30")


static func _check_archetypes(arch: Dictionary, errs: Array[String]) -> void:
	for id in arch.keys():
		var key := str(id)
		if key.begins_with("_"):
			continue
		if not (arch[id] is Dictionary):
			errs.append("archetype %s is geen object" % key)
			continue
		var a: Dictionary = arch[id]
		var en: Variant = a.get("enemy", null)
		if not (en is Dictionary):
			errs.append("archetype %s: enemy ontbreekt" % key)
		else:
			for mode in MpRewardRulesC.MODES:
				var eid := str((en as Dictionary).get(mode, ""))
				if not GameDataC.ENEMIES.has(eid):
					errs.append("archetype %s: vijand '%s' (%s) staat niet in GameData.ENEMIES" % [key, eid, mode])
		if not _is_num(a.get("hp_mult", null)) or float(a["hp_mult"]) <= 0.0:
			errs.append("archetype %s: hp_mult moet > 0 zijn" % key)
		if str(a.get("target", "")) == "":
			errs.append("archetype %s: target (doelregel, van COMBAT) ontbreekt" % key)
		if a.has("boss") and not (a["boss"] is bool):
			errs.append("archetype %s: boss moet bool zijn" % key)
		if a.has("hp") and not _hp_ok(a["hp"]):
			errs.append("archetype %s: hp moet null, >= 1, of {easy,normal,hard} met gehele getallen >= 1 zijn" % key)
		if a.has("tint") and a["tint"] != null and (not (a["tint"] is String) or not Color.html_is_valid(str(a["tint"]))):
			errs.append("archetype %s: tint moet null of geldige hex-kleur zijn" % key)
	for n in BOSS_WAVES.keys():
		var bid := str(BOSS_WAVES[n])
		if not arch.has(bid) or not (arch[bid] is Dictionary) or (arch[bid] as Dictionary).get("boss", false) != true:
			errs.append("baas-archetype %s ontbreekt of is geen boss" % bid)


static func _check_circuit(mode: String, raw: Variant, arch: Dictionary, max_alive: int, errs: Array[String]) -> void:
	var c: Dictionary = raw
	var eff: Variant = c.get("eff", null)
	if not (eff is Array) or (eff as Array).size() != 2 or not _int_in(eff[0], 1, 99) or not _int_in(eff[1], 1, 99) \
			or int(eff[0]) > int(eff[1]):
		errs.append("%s: eff moet [lo, hi] zijn (1..99, lo <= hi)" % mode)
	var dmg: Variant = c.get("dmg", null)
	if not (dmg is Dictionary) or not _is_num((dmg as Dictionary).get("troop", null)) \
			or not _is_num((dmg as Dictionary).get("boss", null)) \
			or float(dmg["troop"]) <= 0.0 or float(dmg["boss"]) <= 0.0:
		errs.append("%s: dmg.troop en dmg.boss moeten > 0 zijn" % mode)
	var waves: Variant = c.get("waves", null)
	if not (waves is Array) or (waves as Array).size() != MpRewardRulesC.COLO_WAVE_COUNT:
		errs.append("%s: precies %d golven nodig" % [mode, MpRewardRulesC.COLO_WAVE_COUNT])
		return
	for i in (waves as Array).size():
		var n := i + 1
		var wv: Variant = (waves as Array)[i]
		if not (wv is Dictionary):
			errs.append("%s golf %d is geen object" % [mode, n])
			continue
		_check_wave(mode, n, wv, arch, max_alive, errs)


static func _check_wave(mode: String, n: int, wv: Dictionary, arch: Dictionary, max_alive: int, errs: Array[String]) -> void:
	var tag := "%s golf %d" % [mode, n]
	if not _is_int(wv.get("n", null)) or int(wv["n"]) != n:
		errs.append("%s: n moet %d zijn" % [tag, n])
	if str(wv.get("name", "")) == "":
		errs.append("%s: name ontbreekt" % tag)
	var cap := 0
	if _is_int(wv.get("max_alive", null)):
		cap = int(wv["max_alive"])
	if cap < 1 or cap > mini(max_alive, Protocol.SNAPSHOT_ENEMY_BUDGET):
		errs.append("%s: max_alive buiten 1..%d" % [tag, mini(max_alive, Protocol.SNAPSHOT_ENEMY_BUDGET)])
	var spawn: Variant = wv.get("spawn", null)
	if not (spawn is Array) or (spawn as Array).is_empty():
		errs.append("%s: spawn ontbreekt of is leeg" % tag)
		return
	var bosses := 0
	for row in spawn:
		if not (row is Dictionary):
			errs.append("%s: spawn-rij is geen object" % tag)
			continue
		var a := str((row as Dictionary).get("a", ""))
		if not arch.has(a) or not (arch[a] is Dictionary):
			errs.append("%s: onbekend archetype '%s'" % [tag, a])
			continue
		if not _int_in((row as Dictionary).get("count", null), 1, 99):
			errs.append("%s: count van '%s' buiten 1..99" % [tag, a])
			continue
		if (arch[a] as Dictionary).get("boss", false) == true:
			bosses += int((row as Dictionary)["count"])
			if not BOSS_WAVES.has(n) or str(BOSS_WAVES[n]) != a:
				errs.append("%s: baas '%s' hoort niet op deze golf" % [tag, a])
	if BOSS_WAVES.has(n) and bosses != 1:
		errs.append("%s: precies 1 baas (%s) verwacht" % [tag, str(BOSS_WAVES[n])])


## null, getal >= 1, of Dictionary met precies easy/normal/hard (elk geheel getal >= 1).
static func _hp_ok(v: Variant) -> bool:
	if v == null:
		return true
	if _is_num(v) and float(v) >= 1.0:
		return true
	if not (v is Dictionary):
		return false
	var d: Dictionary = v
	if d.size() != 3:
		return false
	for mode in MpRewardRulesC.MODES:
		if not d.has(mode) or not _is_int(d[mode]) or int(d[mode]) < 1:
			return false
	return true


static func _is_num(v: Variant) -> bool:
	return (v is int) or (v is float and is_finite(v))


static func _is_int(v: Variant) -> bool:
	return (v is int) or (v is float and is_finite(v) and float(int(v)) == v)


static func _int_in(v: Variant, lo: int, hi: int) -> bool:
	return _is_int(v) and int(v) >= lo and int(v) <= hi

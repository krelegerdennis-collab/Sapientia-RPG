extends Node
## MP-split QA-soak: geseede random walk over de MP-hub-flow (Archive Gate interact, personagescherm equip/unequip/swap,
## tas op 20 soorten en stapel 99, merchant kopen/verkopen/inruilen, save/load ertussen). Alleen testcode, geen productiewijziging.
## Na elke stap: itemtelling bewaard (bag+gear), goud verandert alleen met de exacte prijs, geen onmogelijke toestand,
## save->load identiek. Elke FAIL-regel draagt seed en stap. Runner-only: godot --path . -- --mpsoaktest
## Zie docs/mp_split/QA_SOAK.md. Sinds #671 (nearest-wins) controleert de soak ook dat in de overlap-zone het dichtstbijzijnde doel wint,
## en bij gelijke afstand de productievolgorde (eerste in INTERACT_TARGETS).

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const ShopC := preload("res://scripts/mp/mp_merchant_screen.gd")
const SheetC := preload("res://scripts/mp/mp_character_sheet.gd")
const RewardC := preload("res://scripts/mp/mp_reward_rules.gd")
const GateC := preload("res://scripts/mp/archive_gate.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const GEAR_JSON := "res://data/mp/merchant_gear.json"
const PROGRESS := "user://mp/progress.json"
const UID := "50a40001"
const MAX_GOLD := 999999
const GOLD_SOFT_CAP := 20000
## Een bekende bug houdt de suite groen voor precies dat geval: {invariant-tag: [seed, ...]}. Leeg = geen bekende bugs.
## Alleen een vermelding mét issue- of PR-link én een reden; nooit stil overslaan. Elke vermelding hoort ook in de
## PR-body (KNOWN BUG, seed, stappen, link, reden). De overgeslagen schending wordt wel geprint (KNOWN).
const KNOWN_BUGS := {}
const MAX_FAIL_LINES := 12
## seed, klasse, startlevel, aantal stappen. Vaste seeds: elke run is identiek.
const RUNS := [
	{"seed": 0x50A4A001, "class": "warrior", "level": 30, "steps": 130},
	{"seed": 0x50A4A002, "class": "mage", "level": 1, "steps": 130},
	{"seed": 0x50A4A003, "class": "priest", "level": 14, "steps": 130},
	{"seed": 0x50A4A004, "class": "psytech", "level": 22, "steps": 130},
	{"seed": 0x50A4A005, "class": "archer", "level": 9, "steps": 130},
	{"seed": 0x50A4A006, "class": "warrior", "level": 25, "steps": 130},
]
const WEIGHTS := {
	"gate": 10, "rules_equip": 9, "rules_unequip": 7, "rules_buy": 11, "rules_sell": 7,
	"char_equip": 8, "char_unequip": 6, "shop_buy": 8, "shop_sell": 5, "shop_equip": 4,
	"fill_kinds": 3, "fill_stack": 4, "loot": 5, "grant": 8, "save_load": 8,
}

var failures := 0
var passes := 0
var checks := 0
var known_hits := 0
var steps_total := 0
var _progress_backup := ""
var _progress_had := false
var rng := RandomNumberGenerator.new()
var _seed := 0
var _step := 0
var _action := ""
var _run_viol := 0
var _run_lines := 0
var _cov: Dictionary = {}

var c: MpCharacter = null
var slot: Dictionary = {}
var exp_total := 0
var gate: Node = null
var lob: LanLobby = null
var _gear: Dictionary = {}
var _prices: Dictionary = {}
var _sell_pct := 50
var _sell_min := 1
var _tie_checked := false


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_soak_tests ===")
	var t0 := Time.get_ticks_msec()
	_backup_progress()
	_load_oracle()
	check("orakel: merchant_gear.json onafhankelijk gelezen (T2-T5, prijzen)", _gear.size() >= 40 and _prices.size() == 4)
	for r in RUNS:
		await _soak(int(r["seed"]), str(r["class"]), int(r["level"]), int(r["steps"]))
	_coverage()
	_restore_progress()
	var ms := Time.get_ticks_msec() - t0
	print("SOAK %d seeds, %d stappen, %d invarianten-controles, %d bekende-bug-hits, %d ms" % [RUNS.size(), steps_total, checks, known_hits, ms])
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- één seed ----------------------------------------------------------------------------------

func _soak(seed_v: int, class_id: String, level: int, steps: int) -> void:
	_seed = seed_v
	rng.seed = seed_v
	_step = 0
	_action = "setup"
	_run_viol = 0
	_run_lines = 0
	var checks0 := checks
	var gold0 := rng.randi_range(0, 1500)
	var bag := {}
	var cat := _catalog()
	for _i in rng.randi_range(3, 9):
		bag[str(cat[rng.randi() % cat.size()])] = rng.randi_range(1, 4)
	bag["mp_soak_junk_00"] = rng.randi_range(1, 5)
	_write_record(level, gold0, bag)
	slot = {"uid": UID, "name": "Soak", "class": class_id}
	c = Rules.load_character(slot)
	exp_total = _total(_state(c))
	await _make_gate(class_id)
	if not _tie_checked:
		_check_equal_distance_ties()
		_tie_checked = true
	await _probe_shop_refused()
	_inv("na setup")
	var picks: Array[String] = []
	for k in WEIGHTS.keys():
		for _i in int(WEIGHTS[k]):
			picks.append(str(k))
	for i in steps:
		_step = i + 1
		_action = picks[rng.randi() % picks.size()]
		steps_total += 1
		_cov[_action] = int(_cov.get(_action, 0)) + 1
		await _do(_action)
		_inv("na " + _action)
	_flush_and_roundtrip()
	_close_panels()
	await get_tree().process_frame
	await get_tree().process_frame
	_free_gate()
	check("seed 0x%X (%s, start lv %d): %d stappen, %d controles, geen schendingen" % [seed_v, class_id, level, steps, checks - checks0], _run_viol == 0)


func _do(a: String) -> void:
	match a:
		"gate":
			await _step_gate()
		"rules_equip":
			_equip(_pick_bag_gear(), null)
		"rules_unequip":
			_unequip(str(MpCharacterC.EQUIP_SLOTS[rng.randi() % 4]), null)
		"rules_buy":
			_buy(_pick_buy(), null)
		"rules_sell":
			_sell(_pick_bag_any(), null)
		"char_equip":
			await _char_step(true)
		"char_unequip":
			await _char_step(false)
		"shop_buy":
			await _shop_step("buy")
		"shop_sell":
			await _shop_step("sell")
		"shop_equip":
			await _shop_step("equip")
		"fill_kinds":
			_fill_kinds()
		"fill_stack":
			_fill_stack()
		"loot":
			_loot()
		"grant":
			_grant()
		"save_load":
			_flush_and_roundtrip()


# --- Archive Gate ------------------------------------------------------------------------------

func _make_gate(class_id: String) -> void:
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, class_id, "Host", BuilderC.starter_key(class_id)), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	for _i in 3:
		await get_tree().process_frame
	lob = Lobby.new()
	lob.is_host = true
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	lob.slots.assign([{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": UID, "name": "Soak", "class": class_id,
		"wire_controller": "local", "caps": ["colo"], "stat": {"lv": 9, "eq": []}}])
	add_child(lob)
	gate.lobby = lob
	gate.show_rows(lob.slots)
	for _i in 2:
		await get_tree().process_frame


func _free_gate() -> void:
	if gate != null and is_instance_valid(gate):
		gate.lobby = null
		remove_child(gate)
		gate.free()
	if lob != null and is_instance_valid(lob):
		lob.queue_free()
	gate = null
	lob = null
	if GameState.in_mp():
		GameState.exit_mp()


func _panels() -> int:
	var n := 0
	if gate.merchant_open():
		n += 1
	if gate.character_open():
		n += 1
	if gate.colo_panel_open():
		n += 1
	elif gate.picker_open():
		n += 1
	return n


func _close_panels() -> void:
	gate.close_merchant()
	gate.close_character()
	gate.close_picker()


func _near(p: Vector2, target: Vector2, margin: float) -> bool:
	return p.distance_to(target) <= GateC.BOARD_REACH - margin


func _far(p: Vector2, target: Vector2, margin: float) -> bool:
	return p.distance_to(target) > GateC.BOARD_REACH + margin


func _step_gate() -> void:
	_flush_and_roundtrip()
	_close_panels()
	await get_tree().process_frame
	await get_tree().process_frame
	var pts := _interact_points()
	var p: Vector2
	var mode := rng.randi() % 6
	if mode >= 4:
		# Overlap-zone Colosseum-bord / archivaris (68 px uit elkaar): beide binnen bereik.
		p = GateC.COLO_POINT.lerp(GateC.ARCHIVIST_POINT, rng.randf_range(0.38, 0.62)) + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
	elif mode == 0:
		p = Vector2(rng.randf_range(16.0, 367.0), rng.randf_range(48.0, 223.0))
	elif mode == 1:
		p = pts[rng.randi() % 4]
	else:
		var base: Vector2 = pts[rng.randi() % 4]
		p = base + Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-48.0, 48.0))
	gate.place_local(p)
	var near_gate := _near(p, GateC.GATE_POINT, 1.0)
	var near_colo := _near(p, GateC.COLO_POINT, 1.0)
	var near_shop := _near(p, GateC.MERCHANT_POINT, 1.0)
	var near_arch := _near(p, GateC.ARCHIVIST_POINT, 1.0)
	var only_gate := near_gate and _far(p, GateC.COLO_POINT, 1.0) and _far(p, GateC.MERCHANT_POINT, 1.0) and _far(p, GateC.ARCHIVIST_POINT, 1.0)
	var only_colo := near_colo and _far(p, GateC.GATE_POINT, 1.0) and _far(p, GateC.MERCHANT_POINT, 1.0) and _far(p, GateC.ARCHIVIST_POINT, 1.0)
	var only_shop := near_shop and _far(p, GateC.GATE_POINT, 1.0) and _far(p, GateC.COLO_POINT, 1.0) and _far(p, GateC.ARCHIVIST_POINT, 1.0)
	var none := _far(p, GateC.GATE_POINT, 1.0) and _far(p, GateC.COLO_POINT, 1.0) and _far(p, GateC.MERCHANT_POINT, 1.0) \
			and _far(p, GateC.ARCHIVIST_POINT, 1.0)
	var where := "pos=(%.1f,%.1f)" % [p.x, p.y]
	var nearest := _nearest_sure(p, pts)
	# Bitmasker MCOP moet na elke interact gelijk zijn aan het orakel (zelfde regel als ArchiveGate.interact).
	var before1 := _panel_kinds()
	var expect1 := _oracle_kinds_after_interact(before1)
	gate.interact()
	await get_tree().process_frame
	var n1 := _panels()
	var got1 := _panel_kinds()
	_viol("gate_panels", got1 == expect1, "interact: panelen %s, orakel %s, n=%d (%s)" % [got1, expect1, n1, where])
	for pair in [["only_gate", only_gate], ["only_colo", only_colo], ["only_shop", only_shop], ["none", none], ["overlap", near_gate and near_colo or near_gate and near_shop or near_colo and near_shop or near_arch and (near_gate or near_colo or near_shop)]]:
		if bool(pair[1]):
			_cov["gate:" + str(pair[0])] = int(_cov.get("gate:" + str(pair[0]), 0)) + 1
	if only_gate:
		_viol("gate_open", gate.picker_open() and n1 == 1, "alleen bij de poort: dungeonpaneel moet open (%s, panelen=%d)" % [where, n1])
	elif only_colo:
		_viol("gate_open", gate.colo_panel_open() and n1 == 1, "alleen bij het Colosseum-bord: circuitpaneel moet open (%s, panelen=%d)" % [where, n1])
	elif only_shop:
		_viol("gate_open", gate.merchant_open() and n1 == 1, "alleen bij de merchant: winkel moet open (%s, panelen=%d)" % [where, n1])
	elif none or (near_arch and not near_gate and not near_colo and not near_shop):
		_viol("gate_open", n1 == 0, "geen paneel verwacht bij niets/archivaris (%s, panelen=%d)" % [where, n1])
	if nearest != "":
		# Sinds #671: wie het dichtstbij staat wint (zeker binnen bereik en voorsprong > 1 px,
		# of bij exact gelijkspel de eerste in INTERACT_TARGETS).
		_cov["gate:nearest"] = int(_cov.get("gate:nearest", 0)) + 1
		if pts.filter(func(q): return p.distance_to(q) <= GateC.BOARD_REACH - 1.0).size() >= 2:
			_cov["gate:overlap_nearest"] = int(_cov.get("gate:overlap_nearest", 0)) + 1
		var want := {"gate": "-" + "-" + "-" + "P", "colo": "-" + "-" + "O" + "-", "merchant": "M---", "archivist": "----"}
		_viol("gate_nearest", _panel_kinds() == str(want[nearest]), "dichtstbij=%s maar panelen=%s (%s)" % [nearest, _panel_kinds(), where])
	var kinds_before := _panel_kinds()
	var expect2 := _oracle_kinds_after_interact(kinds_before)
	gate.interact()
	await get_tree().process_frame
	var n2 := _panels()
	var got2 := _panel_kinds()
	_viol("gate_panels", got2 == expect2, "tweede interact: panelen %d -> %d, soort %s -> %s, orakel %s (%s)" % [n1, n2, kinds_before, got2, expect2, where])
	if gate.merchant_open() and rng.randf() < 0.7:
		await _shop_actor_step(_gate_private_actor("merchant"))
	elif rng.randf() < 0.3:
		var was_shop: bool = gate.merchant_open()
		var opened: bool = gate.open_character()
		await get_tree().process_frame
		_viol("gate_panels", _panels() <= 1 and (not was_shop or not opened), "open_character met winkel open: %d panelen, opened=%s" % [_panels(), str(opened)])
		if gate.character_open():
			await _char_actor_step(_gate_private_actor("character"), rng.randf() < 0.6)
	_close_panels()
	await get_tree().process_frame
	await get_tree().process_frame


## Doel dat zeker het dichtstbij is: binnen bereik (marge 1 px) en minstens 1 px dichterbij dan elk ander doel
## dat binnen bereik is of zou kunnen zijn. Bij exact gelijke afstand wint de eerste in INTERACT_TARGETS
## (productievolgorde). "" als er geen eenduidig doel is (bereikgrens of bijna-gelijkspel).
func _nearest_sure(p: Vector2, pts: Array[Vector2]) -> String:
	var kinds: Array[String] = GateC.INTERACT_TARGETS
	var order: Array[int] = []
	for i in kinds.size():
		order.append(i)
	order.sort_custom(func(a, b):
		var da := p.distance_to(pts[a])
		var db := p.distance_to(pts[b])
		if is_equal_approx(da, db):
			return a < b
		return da < db
	)
	var d0 := p.distance_to(pts[order[0]])
	if d0 > GateC.BOARD_REACH - 1.0:
		return ""
	var d1 := p.distance_to(pts[order[1]])
	if is_equal_approx(d0, d1) and d1 <= GateC.BOARD_REACH - 1.0:
		return kinds[order[0]]
	if d1 <= GateC.BOARD_REACH + 1.0 and d1 - d0 <= 1.0:
		return ""
	return kinds[order[0]]


## Ankers in dezelfde volgorde als INTERACT_TARGETS (gate, colo, merchant, archivist).
func _interact_points() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for kind in GateC.INTERACT_TARGETS:
		pts.append(gate.interact_anchor(kind))
	return pts


## Bij gelijke afstand wint in productie de eerste in INTERACT_TARGETS. De enige overlap is
## Colosseum-bord / archivaris; het meetkundige midden is niet begaanbaar (bureau), maar
## interact_target is er deterministisch. Zelfde punt als --mpgateinteracttest (TIE).
func _check_equal_distance_ties() -> void:
	var mid: Vector2 = GateC.COLO_POINT.lerp(GateC.ARCHIVIST_POINT, 0.5)
	var nearest := _nearest_sure(mid, _interact_points())
	var got: String = gate.interact_target(mid)
	_cov["gate:tie"] = int(_cov.get("gate:tie", 0)) + 1
	_viol("gate_nearest", nearest == "colo" and got == "colo",
			"gelijkspel midpunt colo/archivaris: eerste in INTERACT_TARGETS is colo, nearest=%s interact_target=%s pos=(%.1f,%.1f)" % [nearest, got, mid.x, mid.y])


## ArchiveGate houdt _merchant en _character privé. De soak leest ze alleen hier;
## bij een refactor (hernoemen of inkapselen) breekt dit, en is dit de ene plek om te herstellen.
func _gate_private_actor(kind: String) -> Node:
	match kind:
		"merchant":
			return gate._merchant
		"character":
			return gate._character
		_:
			return null


func _panel_kinds() -> String:
	return "%s%s%s%s" % ["M" if gate.merchant_open() else "-", "C" if gate.character_open() else "-",
			"O" if gate.colo_panel_open() else "-", "P" if (gate.picker_open() and not gate.colo_panel_open()) else "-"]


## Verwachte bitmasker (MCOP) ná ArchiveGate.interact(), uit de bitmasker ervóór.
## Zelfde volgorde als scripts/mp/archive_gate.gd interact():
## merchant of personage open → return (niets wijzigt);
## anders TEMPORARY ASSUMPTION in archive_gate.gd: een open circuit- (O) of moduspaneel (P)
## gaat dicht via close_picker (1 -> 0) en de HUD komt terug;
## anders opent het doel onder de speler (of near_board als er geen body is).
## P is hier gelijk aan het modus-deel van _hub_panel_open(): ArchiveGate.open_picker zet
## _mode_panel zichtbaar en verbergt daarna het basis-_picker. Deze walk roept nooit alleen
## OnlineHal.open_picker aan, dus picker_open() zonder colo betekent _mode_panel.visible.
## O is colo_panel_open(). O of P dekt dus _hub_panel_open() voor elke toestand die de walk bereikt.
func _oracle_kinds_after_interact(before: String) -> String:
	if before.begins_with("M") or before.substr(1, 1) == "C":
		return before
	if before.substr(2, 1) == "O" or before.substr(3, 1) == "P":
		return "----"
	var body: Node2D = gate.local_body()
	if body == null:
		return "---P" if gate.near_board() else "----"
	return _oracle_fresh_open(str(gate.interact_target(body.position)))


func _oracle_fresh_open(target: String) -> String:
	match target:
		"gate":
			return "---P"
		"colo":
			return "--O-"
		"merchant":
			return "M---" if _oracle_merchant_can_open() else "----"
		_:
			return "----"


## Zelfde weigering als ArchiveGate.open_merchant: zonder uid én klasse op de eigen lobbyrij geen scherm.
func _oracle_merchant_can_open() -> bool:
	var lobby := gate.lobby as LanLobby
	if lobby == null:
		return false
	var row: Dictionary = {}
	for candidate in lobby.slots:
		if int(candidate.get("slot", candidate.get("seat", -1))) == int(lobby.local_slot):
			row = candidate
			break
	return str(row.get("uid", "")) != "" and str(row.get("class", row.get("class_id", ""))) != ""


## Vast stapje, buiten de geseede walk: merchant met lege uid, en apart met lege klasse.
## open_merchant weigert dan; de bitmasker blijft ----. De lobbyrij gaat daarna terug.
func _probe_shop_refused() -> void:
	var lobby := gate.lobby as LanLobby
	if lobby == null or lobby.slots.is_empty():
		_viol("gate_panels", false, "shop_refused: geen lobbyrij")
		return
	var saved: Dictionary = (lobby.slots[0] as Dictionary).duplicate(true)
	var prev_action := _action
	_action = "shop_refused"
	_close_panels()
	await get_tree().process_frame
	for blank in ["uid", "class"]:
		var row: Dictionary = saved.duplicate(true)
		row[blank] = ""
		lobby.slots[0] = row
		_close_panels()
		gate.place_local(GateC.MERCHANT_POINT)
		await get_tree().process_frame
		var before := _panel_kinds()
		var expect := _oracle_kinds_after_interact(before)
		gate.interact()
		await get_tree().process_frame
		var got := _panel_kinds()
		_cov["gate:shop_refused"] = int(_cov.get("gate:shop_refused", 0)) + 1
		_viol("gate_panels", got == "----" and expect == "----",
				"merchant geweigerd (%s leeg): panelen %s, orakel %s (verwacht ----)" % [blank, got, expect])
		_close_panels()
	lobby.slots[0] = saved.duplicate(true)
	_close_panels()
	await get_tree().process_frame
	_action = prev_action


# --- schermen -----------------------------------------------------------------------------------

func _new_char_screen():
	_flush_and_roundtrip()
	var scr = ScreenC.new()
	scr.slot = slot.duplicate()
	add_child(scr)
	for _i in 2:
		await get_tree().process_frame
	return scr


func _new_shop():
	_flush_and_roundtrip()
	var shop = ShopC.new()
	shop.slot = slot.duplicate()
	add_child(shop)
	for _i in 2:
		await get_tree().process_frame
	return shop


## Het scherm laat zijn uitgestelde verversing (await) eerst afronden; zo ontstaat er geen engine-fout door een te vroege free.
func _settle_frames() -> void:
	for _i in 3:
		await get_tree().process_frame


func _free_node(n: Node) -> void:
	if is_instance_valid(n) and n.get_parent() != null:
		n.get_parent().remove_child(n)
		n.free()


func _char_step(equip: bool) -> void:
	var scr = await _new_char_screen()
	await _char_actor_step(scr, equip)
	await _settle_frames()
	_free_node(scr)


func _shop_step(kind: String) -> void:
	var shop = await _new_shop()
	await _shop_actor_step(shop, kind)
	await _settle_frames()
	_free_node(shop)


func _char_actor_step(scr, equip: bool) -> void:
	_flush_and_roundtrip()
	scr.c = Rules.load_character(slot)
	if equip:
		_equip(_pick_bag_gear(), scr)
	else:
		_unequip(str(MpCharacterC.EQUIP_SLOTS[rng.randi() % 4]), scr)
	await get_tree().process_frame


func _shop_actor_step(shop, kind := "") -> void:
	_flush_and_roundtrip()
	shop.c = Rules.load_character(slot)
	if kind == "":
		kind = ["buy", "sell", "equip"][rng.randi() % 3]
	match kind:
		"buy":
			_buy(_pick_buy(), shop)
		"sell":
			_sell(_pick_bag_any(), shop)
		_:
			_equip(_pick_bag_gear(), shop)
	await get_tree().process_frame


# --- acties met orakel --------------------------------------------------------------------------

func _equip(id: String, actor) -> void:
	if id == "":
		_cov["skip"] = int(_cov.get("skip", 0)) + 1
		return
	var before := _state(c if actor == null else actor.c)
	var want := _o_equip(before, id)
	var r: Dictionary
	if actor == null:
		var can: String = Rules.can_equip(c, id)
		_viol("equip", (can == Rules.OK) == bool(want["ok"]), "can_equip(%s)='%s', orakel ok=%s, voor=%s" % [id, can, str(want["ok"]), _fmt(before)])
		r = Rules.equip(c, id)
	elif actor.has_method("press_equip"):
		var cell: Button = actor.cell_of(id)
		if cell == null:
			_cov["skip"] = int(_cov.get("skip", 0)) + 1
			return
		cell.emit_signal("pressed")
		r = actor.press_equip()
	else:
		r = actor.equip_item(id)
	_settle("equip " + id, r, want, before, actor, 0)


func _unequip(slot_id: String, actor) -> void:
	var before := _state(c if actor == null else actor.c)
	var want := _o_unequip(before, slot_id)
	var r: Dictionary
	if actor == null:
		var can: String = Rules.can_unequip(c, slot_id)
		_viol("unequip", (can == Rules.OK) == bool(want["ok"]), "can_unequip(%s)='%s', orakel ok=%s, voor=%s" % [slot_id, can, str(want["ok"]), _fmt(before)])
		r = Rules.unequip(c, slot_id)
	else:
		actor.select_slot(slot_id)
		if str(actor.selected["kind"]) != "slot" or str(actor.selected["slot"]) != slot_id:
			_cov["skip"] = int(_cov.get("skip", 0)) + 1
			return
		r = actor.press_unequip()
	_settle("unequip " + slot_id, r, want, before, actor, 0)


func _buy(id: String, actor) -> void:
	var before := _state(c if actor == null else actor.c)
	var trade := _pick_trade(before, id)
	var want := _o_buy(before, id, trade)
	var r: Dictionary
	if actor == null:
		var can: String = Rules.can_buy(c, id, trade)
		_viol("buy", (can == Rules.OK) == bool(want["ok"]), "can_buy(%s,trade=%s)='%s', orakel ok=%s, voor=%s" % [id, trade, can, str(want["ok"]), _fmt(before)])
		r = Rules.buy(c, id, trade)
	else:
		r = actor.buy(id, trade)
	_settle("buy %s trade=%s" % [id, trade], r, want, before, actor, 1 if trade == "" else 0)


func _sell(id: String, actor) -> void:
	if id == "":
		_cov["skip"] = int(_cov.get("skip", 0)) + 1
		return
	var before := _state(c if actor == null else actor.c)
	var want := _o_sell(before, id)
	var r: Dictionary
	if actor == null:
		var can: String = Rules.can_sell(c, id)
		_viol("sell", (can == Rules.OK) == bool(want["ok"]), "can_sell(%s)='%s', orakel ok=%s, voor=%s" % [id, can, str(want["ok"]), _fmt(before)])
		r = Rules.sell(c, id)
	else:
		r = actor.sell(id)
	_settle("sell " + id, r, want, before, actor, -1)


## Vergelijk het resultaat met het orakel (ok-vlag, hele toestand, itemtelling), controleer bij een scherm dat de
## schijf gelijk is aan het scherm, en zet dan het eigen personage gelijk aan de schijf.
func _settle(what: String, r: Dictionary, want: Dictionary, before: Dictionary, actor, dtotal: int) -> void:
	var tag := what.get_slice(" ", 0)
	var after := _state(c if actor == null else actor.c)
	var ok := bool(r.get("ok", false))
	_viol(tag, ok == bool(want["ok"]), "%s: ok=%s reden='%s', orakel ok=%s; voor=%s na=%s" % [what, str(ok), str(r.get("reason", "")), str(want["ok"]), _fmt(before), _fmt(after)])
	_viol(tag, after == want["state"], "%s: toestand wijkt af van orakel; voor=%s na=%s verwacht=%s" % [what, _fmt(before), _fmt(after), _fmt(want["state"])])
	if not ok:
		_viol(tag, str(r.get("reason", "")) != "", "%s: weigering zonder reden" % what)
	_cov[tag + (":ok" if ok else ":refused")] = int(_cov.get(tag + (":ok" if ok else ":refused"), 0)) + 1
	if ok:
		exp_total += dtotal
		if tag == "buy" and bool(want.get("trade", false)):
			_cov["buy:trade"] = int(_cov.get("buy:trade", 0)) + 1
	if actor != null:
		var disk := _state(Rules.load_character(slot))
		_viol("screen_disk", disk == after, "%s: scherm en schijf verschillen; scherm=%s schijf=%s" % [what, _fmt(after), _fmt(disk)])
		c = Rules.load_character(slot)
	else:
		_viol("memory", _state(c) == after, "%s: intern verschil" % what)


# --- setup-acties (expliciete deltas) -----------------------------------------------------------

func _fill_kinds() -> void:
	_flush_and_roundtrip()
	var before := _state(c)
	var added := 0
	var i := 0
	while c.bag.size() < MpCharacterC.BAG_MAX_KINDS and i < 40:
		var id := "mp_soak_junk_%02d" % i
		i += 1
		if not c.bag.has(id) and c.bag_add(id, 1):
			added += 1
	_viol("fill", c.bag.size() == MpCharacterC.BAG_MAX_KINDS, "tas haalt 20 soorten niet: %d" % c.bag.size())
	var snap := _state(c)
	_viol("fill", not c.bag_add("mp_soak_extra_kind", 1) and _state(c) == snap, "21e soort moet false geven zonder wijziging; voor=%s" % _fmt(snap))
	exp_total += _total(_state(c)) - _total(before)
	_cov["fill:kinds20"] = int(_cov.get("fill:kinds20", 0)) + 1
	_flush_and_roundtrip()


func _fill_stack() -> void:
	_flush_and_roundtrip()
	var id := ""
	# Helft van de keren een dubbel van een gedragen stuk (zo ontstaat "oud stuk zit al op 99" bij swap/unequip).
	var worn: Array[String] = []
	for s in MpCharacterC.EQUIP_SLOTS:
		if str(c.equip.get(s, "")) != "":
			worn.append(str(c.equip[s]))
	if not worn.is_empty() and rng.randf() < 0.5:
		id = worn[rng.randi() % worn.size()]
		if not c.bag.has(id) and c.bag.size() >= MpCharacterC.BAG_MAX_KINDS:
			_cov["skip"] = int(_cov.get("skip", 0)) + 1
			return
	else:
		if c.bag.is_empty():
			c.bag_add("mp_soak_junk_00", 1)
			exp_total += 1
		var keys := c.bag.keys()
		id = str(keys[rng.randi() % keys.size()])
	var old := int(c.bag.get(id, 0))
	var n := rng.randi_range(1, 120) if rng.randf() < 0.5 else MpCharacterC.BAG_MAX_STACK
	var ok := c.bag_add(id, n)
	_viol("fill", ok and int(c.bag[id]) == mini(MpCharacterC.BAG_MAX_STACK, old + n), "bag_add(%s,%d) op %d -> %s" % [id, n, old, str(c.bag.get(id, 0))])
	exp_total += int(c.bag[id]) - old
	if int(c.bag[id]) == MpCharacterC.BAG_MAX_STACK:
		_cov["fill:stack99"] = int(_cov.get("fill:stack99", 0)) + 1
		if worn.has(id):
			_cov["fill:worn99"] = int(_cov.get("fill:worn99", 0)) + 1
	_flush_and_roundtrip()


func _loot() -> void:
	var cat := _catalog()
	var id := str(cat[rng.randi() % cat.size()])
	var before := _state(c)
	var had := int(c.bag.get(id, 0))
	var room := had > 0 or c.bag.size() < MpCharacterC.BAG_MAX_KINDS
	var ok := c.bag_add(id, 1)
	_viol("loot", ok == room, "bag_add(%s,1) gaf %s, verwacht %s; voor=%s" % [id, str(ok), str(room), _fmt(before)])
	exp_total += int(c.bag.get(id, 0)) - had


func _grant() -> void:
	_flush_and_roundtrip()
	if rng.randf() < 0.25 and c.level < MpCharacterC.LEVEL_CAP:
		var lv := mini(MpCharacterC.LEVEL_CAP, c.level + rng.randi_range(1, 8))
		_set_record_level(lv)
		var before := _state(c)
		c = Rules.load_character(slot)
		_viol("grant", c.level == lv and _total(_state(c)) == exp_total, "level %d -> %s (voor=%s)" % [lv, str(c.level), _fmt(before)])
	elif c.gold < GOLD_SOFT_CAP:
		c.gold += rng.randi_range(100, 3000)


# --- orakel -------------------------------------------------------------------------------------
## Bewust onafhankelijke kopie van de MpMerchantRules-spec (bron: data/mp/merchant_gear.json:
## prijzen, verkooppercentage, inruil, taslimieten, enz.). Niet de productiecode.
## Als de merchant-regels wijzigen: het orakel met de hand bijwerken vanuit de spec;
## nooit MpMerchantRules of andere productielogica kopiëren. Anders test de soak zichzelf.

func _o_equip(st: Dictionary, id: String) -> Dictionary:
	var bag: Dictionary = (st["bag"] as Dictionary).duplicate()
	var eq: Dictionary = (st["equip"] as Dictionary).duplicate()
	var fail := {"ok": false, "state": st}
	if int(bag.get(id, 0)) < 1 or not _wear_ok(str(st["class"]), int(st["level"]), id):
		return fail
	var s := _slot_of(id)
	var old := str(eq.get(s, ""))
	_bag_take(bag, id)
	if old != "" and not _bag_put(bag, old):
		return fail
	eq[s] = id
	return {"ok": true, "state": _mk(st, bag, eq, int(st["gold"]))}


func _o_unequip(st: Dictionary, s: String) -> Dictionary:
	var bag: Dictionary = (st["bag"] as Dictionary).duplicate()
	var eq: Dictionary = (st["equip"] as Dictionary).duplicate()
	var fail := {"ok": false, "state": st}
	if not (s in MpCharacterC.EQUIP_SLOTS) or str(eq.get(s, "")) == "":
		return fail
	if not _bag_put(bag, str(eq[s])):
		return fail
	eq[s] = ""
	return {"ok": true, "state": _mk(st, bag, eq, int(st["gold"]))}


func _o_buy(st: Dictionary, id: String, trade: String) -> Dictionary:
	var bag: Dictionary = (st["bag"] as Dictionary).duplicate()
	var eq: Dictionary = (st["equip"] as Dictionary).duplicate()
	var fail := {"ok": false, "state": st, "trade": false}
	if not _gear.has(id) or not _wear_ok(str(st["class"]), int(st["level"]), id):
		return fail
	if bag.has(id) or eq.values().has(id):
		return fail
	var gold := int(st["gold"])
	var credit := 0
	if trade != "":
		if not _gear.has(trade) or not (bag.has(trade) or eq.values().has(trade)):
			return fail
		if str(_gear[trade]["slot"]) != str(_gear[id]["slot"]) or int(_gear[trade]["tier"]) != int(_gear[id]["tier"]) - 1:
			return fail
		credit = _o_sell_price(trade)
	var price := _o_price(id)
	if gold + credit < price:
		return fail
	if trade != "":
		gold = mini(MAX_GOLD, gold + credit)
		if bag.has(trade):
			_bag_take(bag, trade)
			if not _bag_put(bag, id):
				return fail
		else:
			eq[str(_gear[id]["slot"])] = id
	else:
		if not _bag_put(bag, id):
			return fail
	gold = maxi(0, gold - price)
	return {"ok": true, "state": _mk(st, bag, eq, gold), "trade": trade != ""}


func _o_sell(st: Dictionary, id: String) -> Dictionary:
	var bag: Dictionary = (st["bag"] as Dictionary).duplicate()
	var eq: Dictionary = (st["equip"] as Dictionary).duplicate()
	var fail := {"ok": false, "state": st}
	if int(bag.get(id, 0)) < 1 or not _gear.has(id):
		return fail
	if str(_gear[id]["slot"]) == "wapen" and str(eq.get("wapen", "")) == "" and int(bag[id]) <= 1:
		var weapons := 0
		for k in bag.keys():
			if _slot_of(str(k)) == "wapen":
				weapons += 1
		if weapons <= 1:
			return fail
	_bag_take(bag, id)
	return {"ok": true, "state": _mk(st, bag, eq, mini(MAX_GOLD, int(st["gold"]) + _o_sell_price(id)))}


func _o_price(id: String) -> int:
	return int((_prices[int(_gear[id]["tier"])] as Dictionary)[str(_gear[id]["slot"])])


func _o_sell_price(id: String) -> int:
	return maxi(_sell_min, int(_o_price(id) * _sell_pct / 100.0))


func _bag_take(bag: Dictionary, id: String) -> void:
	var rest := int(bag[id]) - 1
	if rest <= 0:
		bag.erase(id)
	else:
		bag[id] = rest


## Past in de tas zonder stil afkappen? (20 soorten, stapel 99)
func _bag_put(bag: Dictionary, id: String) -> bool:
	if int(bag.get(id, 0)) >= MpCharacterC.BAG_MAX_STACK:
		return false
	if not bag.has(id) and bag.size() >= MpCharacterC.BAG_MAX_KINDS:
		return false
	bag[id] = int(bag.get(id, 0)) + 1
	return true


func _mk(st: Dictionary, bag: Dictionary, eq: Dictionary, gold: int) -> Dictionary:
	return {"class": st["class"], "level": st["level"], "gold": gold, "bag": bag, "equip": eq}


func _slot_of(id: String) -> String:
	if _gear.has(id):
		return str(_gear[id]["slot"])
	return str(MpClassDataC.gear(id).get("slot", ""))


func _wear_ok(class_id: String, level: int, id: String) -> bool:
	if _gear.has(id):
		var g: Dictionary = _gear[id]
		return class_id in (g["wie"] as Array) and level >= int(MpClassDataC.TIER_MIN_LEVEL[int(g["tier"])])
	if MpClassDataC.has_start_gear(id):
		var t: Dictionary = MpClassDataC.gear(id)
		return class_id in (t["wie"] as Array) and level >= int(MpClassDataC.TIER_MIN_LEVEL[int(t["tier"])])
	return false


# --- invarianten --------------------------------------------------------------------------------

func _inv(when: String) -> void:
	var st := _state(c)
	var bag: Dictionary = st["bag"]
	_viol("inv_kinds", bag.size() <= MpCharacterC.BAG_MAX_KINDS, "%s: %d soorten in de tas, %s" % [when, bag.size(), _fmt(st)])
	for k in bag.keys():
		var n: Variant = bag[k]
		_viol("inv_stack", n is int and int(n) >= 1 and int(n) <= MpCharacterC.BAG_MAX_STACK, "%s: stapel %s=%s buiten 1..99" % [when, str(k), str(n)])
		_viol("inv_id", RewardC._item_id_ok(str(k)), "%s: ongeldig item-id '%s' in de tas" % [when, str(k)])
	_viol("inv_gold", typeof(st["gold"]) == TYPE_INT and int(st["gold"]) >= 0 and int(st["gold"]) <= MAX_GOLD, "%s: goud %s buiten 0..%d" % [when, str(st["gold"]), MAX_GOLD])
	var eq: Dictionary = st["equip"]
	_viol("inv_slots", eq.keys().size() == 4 and MpCharacterC.EQUIP_SLOTS.all(func(s): return eq.has(s)), "%s: vakken %s" % [when, str(eq.keys())])
	var cls_slots := SheetC.class_slots(str(st["class"]))
	for s in eq.keys():
		var id := str(eq[s])
		if id == "":
			continue
		_viol("inv_equip", _slot_of(id) == str(s) and _wear_ok(str(st["class"]), int(st["level"]), id) and s in cls_slots,
				"%s: ongeldig stuk '%s' in vak %s (klasse %s lv %s)" % [when, id, str(s), str(st["class"]), str(st["level"])])
	_viol("inv_total", _total(st) == exp_total, "%s: itemtelling bag+gear %d, verwacht %d (%s)" % [when, _total(st), exp_total, _fmt(st)])
	_viol("inv_level", int(st["level"]) >= 1 and int(st["level"]) <= MpCharacterC.LEVEL_CAP, "%s: level %s" % [when, str(st["level"])])
	if bag.size() >= MpCharacterC.BAG_MAX_KINDS:
		_cov["seen:kinds20"] = int(_cov.get("seen:kinds20", 0)) + 1
	for k in bag.keys():
		if int(bag[k]) >= MpCharacterC.BAG_MAX_STACK:
			_cov["seen:stack99"] = int(_cov.get("seen:stack99", 0)) + 1
			break


## Opslaan, teruglezen, vergelijken en bytes-idempotent: save_shop(load(save_shop(c))) schrijft dezelfde bytes.
func _flush_and_roundtrip() -> void:
	var res := MpProgressC.save_shop(UID, c)
	_viol("save", str(res.get("status", "")) == MpProgressC.STATUS_APPLIED, "save_shop status '%s'" % str(res.get("status", "")))
	var b1 := FileAccess.get_file_as_string(PROGRESS)
	var chars1: Dictionary = MpProgressC.load_all()["chars"]
	var c2 := Rules.load_character(slot)
	_viol("roundtrip", _state(c2) == _state(c), "save->load verschilt; intern=%s schijf=%s" % [_fmt(_state(c)), _fmt(_state(c2))])
	var res2 := MpProgressC.save_shop(UID, c2)
	var b2 := FileAccess.get_file_as_string(PROGRESS)
	_viol("roundtrip", str(res2.get("status", "")) == MpProgressC.STATUS_APPLIED and b1 == b2 and MpProgressC.load_all()["chars"] == chars1,
			"tweede save schrijft andere bytes (%d vs %d bytes)" % [b1.length(), b2.length()])
	c = c2
	_cov["roundtrip"] = int(_cov.get("roundtrip", 0)) + 1


func _state(ch: MpCharacter) -> Dictionary:
	return {"class": ch.class_id, "level": ch.level, "gold": ch.gold, "bag": ch.bag.duplicate(), "equip": ch.equip.duplicate()}


func _total(st: Dictionary) -> int:
	var n := 0
	for k in (st["bag"] as Dictionary).keys():
		n += int(st["bag"][k])
	for s in (st["equip"] as Dictionary).keys():
		if str(st["equip"][s]) != "":
			n += 1
	return n


func _fmt(st: Dictionary) -> String:
	return "{class=%s lv=%s gold=%s bag=%s equip=%s}" % [str(st["class"]), str(st["level"]), str(st["gold"]),
			JSON.stringify(st["bag"], "", true), JSON.stringify(st["equip"], "", true)]


## Schending van een invarianten-tag. Een seed in KNOWN_BUGS[tag] wordt geteld en geprint maar laat de suite groen.
func _viol(tag: String, ok: bool, msg: String) -> void:
	checks += 1
	if ok:
		return
	var line := "[seed=0x%X stap=%d actie=%s tag=%s] %s" % [_seed, _step, _action, tag, msg]
	if (KNOWN_BUGS.get(tag, []) as Array).has(_seed):
		known_hits += 1
		print("KNOWN " + line)
		return
	_run_viol += 1
	failures += 1
	_run_lines += 1
	if _run_lines <= MAX_FAIL_LINES:
		print("FAIL  " + line)


func _coverage() -> void:
	var need := ["gate", "rules_equip", "rules_unequip", "rules_buy", "rules_sell", "char_equip", "char_unequip", "shop_buy", "shop_sell",
			"shop_equip", "fill_kinds", "fill_stack", "loot", "grant", "save_load", "buy:ok", "buy:refused", "buy:trade", "sell:ok", "sell:refused",
			"equip:ok", "equip:refused", "unequip:ok", "unequip:refused", "seen:kinds20", "seen:stack99", "fill:worn99", "gate:only_gate", "gate:only_colo", "gate:only_shop", "gate:none", "gate:nearest", "gate:overlap_nearest", "gate:shop_refused"]
	var missing: Array[String] = []
	for k in need:
		if int(_cov.get(k, 0)) <= 0:
			missing.append(k)
	print("COVERAGE " + JSON.stringify(_cov, "", true))
	check("dekking: elke actie, geslaagd en geweigerd, 20 soorten en stapel 99 komen voor (ontbreekt: %s)" % str(missing), missing.is_empty())


# --- data en fixtures ---------------------------------------------------------------------------

## Laadt de orakel-gegevens rechtstreeks uit merchant_gear.json. Zie de kop boven de _o_*-functies:
## dit is een bewuste onafhankelijke kopie van de MpMerchantRules-spec; bij een regelwijziging
## het orakel met de hand bijwerken, nooit de productiecode kopiëren.
func _load_oracle() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GEAR_JSON))
	for it in doc["items"]:
		_gear[str(it["id"])] = {"slot": str(it["slot"]), "tier": int(it["tier"]), "wie": it["wie"]}
	for t in (doc["prices"] as Dictionary).keys():
		_prices[int(t)] = (doc["prices"][t] as Dictionary).duplicate()
	_sell_pct = int(doc["sell"]["percent"])
	_sell_min = int(doc["sell"]["min"])


func _catalog() -> Array[String]:
	var out: Array[String] = []
	for id in _gear.keys():
		out.append(str(id))
	for cl in MpClassDataC.CLASS_IDS:
		for g in MpClassDataC.starter_gear(cl):
			if not out.has(str(g)):
				out.append(str(g))
	out.append("mp_soak_junk_01")
	out.append("mp_soak_junk_02")
	return out


func _pick_bag_gear() -> String:
	var ids: Array[String] = []
	for k in c.bag.keys():
		ids.append(str(k))
	if ids.is_empty():
		return ""
	# Voorkeur voor stukken die ook echt aan kunnen (anders weigert het bijna altijd).
	var good: Array[String] = ids.filter(func(id): return _wear_ok(c.class_id, c.level, id))
	if not good.is_empty() and rng.randf() < 0.7:
		return good[rng.randi() % good.size()]
	return ids[rng.randi() % ids.size()]


func _pick_bag_any() -> String:
	var ids: Array[String] = []
	for k in c.bag.keys():
		ids.append(str(k))
	if ids.is_empty():
		return ""
	var shop: Array[String] = ids.filter(func(id): return _gear.has(id))
	if not shop.is_empty() and rng.randf() < 0.7:
		return shop[rng.randi() % shop.size()]
	return ids[rng.randi() % ids.size()]


func _pick_buy() -> String:
	var offer: Array[String] = Rules.offer(c.class_id, c.level)
	var unowned: Array[String] = offer.filter(func(id): return not Rules.owns(c, id))
	if not unowned.is_empty() and rng.randf() < 0.85:
		var cheap: Array[String] = unowned.filter(func(id): return _o_price(id) <= c.gold + 600)
		if not cheap.is_empty() and rng.randf() < 0.8:
			return cheap[rng.randi() % cheap.size()]
		return unowned[rng.randi() % unowned.size()]
	var all: Array = _gear.keys()
	return str(all[rng.randi() % all.size()])


## Inruil: meestal het juiste stuk (zelfde vak, tier-1, bezit), soms een willekeurig of geen.
func _pick_trade(st: Dictionary, id: String) -> String:
	var roll := rng.randf()
	if roll < 0.4:
		return ""
	if _gear.has(id) and roll < 0.85:
		var cands: Array[String] = []
		for k in _gear.keys():
			var g: Dictionary = _gear[k]
			if str(g["slot"]) == str(_gear[id]["slot"]) and int(g["tier"]) == int(_gear[id]["tier"]) - 1 \
					and ((st["bag"] as Dictionary).has(k) or (st["equip"] as Dictionary).values().has(k)):
				cands.append(str(k))
		if not cands.is_empty():
			return cands[rng.randi() % cands.size()]
	var all: Array = _gear.keys()
	return str(all[rng.randi() % all.size()])


func _write_record(level: int, gold: int, bag: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var rec := MpProgressC.empty_record()
	rec["level"] = level
	rec["gold"] = gold
	rec["bag"] = bag.duplicate()
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": {UID: rec}}))
	f.close()


func _set_record_level(level: int) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS))
	doc["chars"][UID]["level"] = level
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()


func _backup_progress() -> void:
	_progress_had = FileAccess.file_exists(PROGRESS)
	_progress_backup = FileAccess.get_file_as_string(PROGRESS) if _progress_had else ""


func _restore_progress() -> void:
	if _progress_had:
		var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
		f.store_string(_progress_backup)
		f.close()
	elif FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	check("voortgang hersteld zoals voor de suite", FileAccess.file_exists(PROGRESS) == _progress_had
			and (not _progress_had or FileAccess.get_file_as_string(PROGRESS) == _progress_backup))

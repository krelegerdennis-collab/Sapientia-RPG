extends Node
## MP-split fase 11 PR A: merchant-kern (regels, data T2-T5, prijzen, equip-opslag). Runner-only:
##   godot --path . -- --mpmerchanttest
## Dekt P4 §8.5 a-f, stats/ids tegen P3 + MAPPING_mp.csv, een icoon per id, equip opslaan/herladen.
## Fase 11 PR B: harnasnamen volgen startwapens.json (niet de csv), de host accepteert geldige T2-T5 en
## gekochte gear van een gast komt ongeschonden bij de host aan.
## Schrijft een eigen user://mp/progress.json en zet het oude bestand daarna terug. Zie docs/mp_split/PHASE11.md.

const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const NetCodecC := preload("res://scripts/net/net_codec.gd")

const PROGRESS := "user://mp/progress.json"
const CSV := "res://assets/ui/icons/mp/MAPPING_mp.csv"
const ICON := "res://assets/ui/icons/mp/%s.png"
const UID := "m11a0001"

## Onafhankelijke kopie van P3 §3.2/3.3 (D15), T2..T5.
const P3_WEAPONS := {
	"warrior": [{"atk": 20}, {"atk": 32}, {"atk": 48}, {"atk": 70}],
	"archer": [{"atk": 19}, {"atk": 30}, {"atk": 45}, {"atk": 66}],
	"mage": [{"atk": 5, "mag": 10}, {"atk": 8, "mag": 18}, {"atk": 12, "mag": 30}, {"atk": 18, "mag": 46}],
	"priest": [{"atk": 5, "mag": 9, "mdef": 3}, {"atk": 8, "mag": 16, "mdef": 5}, {"atk": 12, "mag": 27, "mdef": 8},
		{"atk": 18, "mag": 42, "mdef": 12}],
	"psytech": [{"atk": 16, "mag": 6}, {"atk": 26, "mag": 10}, {"atk": 40, "mag": 16}, {"atk": 58, "mag": 24}],
}
const P3_ARMOUR := {
	"mp_zwaar_schild": [{"def": 6, "mdef": 2}, {"def": 10, "mdef": 4}, {"def": 16, "mdef": 7}, {"def": 24, "mdef": 10}],
	"mp_zwaar_helm": [{"def": 4, "mdef": 4}, {"def": 7, "mdef": 7}, {"def": 11, "mdef": 11}, {"def": 16, "mdef": 16}],
	"mp_zwaar_harnas": [{"def": 9, "mdef": 6}, {"def": 15, "mdef": 10}, {"def": 24, "mdef": 17}, {"def": 36, "mdef": 25}],
	"mp_middel_helm": [{"def": 3, "mdef": 3}, {"def": 6, "mdef": 6}, {"def": 9, "mdef": 9}, {"def": 13, "mdef": 13}],
	"mp_middel_harnas": [{"def": 8, "mdef": 4}, {"def": 13, "mdef": 8}, {"def": 20, "mdef": 13}, {"def": 30, "mdef": 19}],
	"mp_licht_helm": [{"def": 2, "mdef": 5, "mag": 1}, {"def": 4, "mdef": 9, "mag": 2}, {"def": 6, "mdef": 14, "mag": 3},
		{"def": 8, "mdef": 20, "mag": 5}],
	"mp_licht_harnas": [{"def": 6, "mdef": 7, "mag": 2}, {"def": 10, "mdef": 13, "mag": 4}, {"def": 16, "mdef": 20, "mag": 6},
		{"def": 24, "mdef": 28, "mag": 9}],
}
## P4 §8.2 (D16).
const P4_PRICES := {2: {"wapen": 300, "harnas": 200, "helm": 200, "schild": 100},
	3: {"wapen": 600, "harnas": 400, "helm": 400, "schild": 200},
	4: {"wapen": 1000, "harnas": 700, "helm": 700, "schild": 350},
	5: {"wapen": 1500, "harnas": 1000, "helm": 1000, "schild": 500}}
## P4 §8.3 verkoopprijs per stuk.
const P4_SELL := {"wapen": [150, 300, 500, 750], "harnas": [100, 200, 350, 500], "helm": [100, 200, 350, 500],
	"schild": [50, 100, 175, 250]}

var failures := 0
var passes := 0
var _progress_backup := ""
var _progress_had := false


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
	print("=== mp_merchant_tests ===")
	var party_before := JSON.stringify(GameState.party)
	var gold_before: int = GameState.gold
	_backup_progress()
	_data()
	_prices()
	_sell()
	_tier_gate_and_offer()
	_bag_and_gold()
	_trade_in_and_equip()
	_persistence()
	_host_accepts()
	_host_rejects()
	_save_shop_checks_class_tier()
	_guest_to_host()
	_class_data_without_shop()
	_restore_progress()
	check("solo: GameState.party/gold onaangeroerd", JSON.stringify(GameState.party) == party_before and GameState.gold == gold_before)
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- data: P3 + MAPPING_mp.csv + iconen ----------------------------------------------------

func _csv_rows() -> Array:
	var out: Array = []
	var f := FileAccess.open(CSV, FileAccess.READ)
	if f == null:
		return out
	var header := f.get_csv_line()
	while not f.eof_reached():
		var line := f.get_csv_line()
		if line.size() < header.size() or str(line[0]).strip_edges() == "":
			continue
		var row := {}
		for i in header.size():
			row[header[i]] = line[i]
		out.append(row)
	return out


func _data() -> void:
	check("merchant_gear.json laadt zonder fout", Rules.ensure_loaded() and Rules.load_error() == "")
	var ids := Rules.shop_ids()
	check("48 koopbare items T2-T5", ids.size() == 48)
	check("geen T1 in de merchant-data", ids.all(func(id): return Rules.tier_of(id) >= 2) and not Rules.has_item("mp_warrior_wapen_t1"))
	var bad: Array = []
	for c in P3_WEAPONS.keys():
		for i in 4:
			var id := "mp_%s_wapen_t%d" % [c, i + 2]
			var it := Rules.item(id)
			if not _stats_equal(it, P3_WEAPONS[c][i]) or str(it.get("slot", "")) != "wapen" or it.get("wie", []) != [c]:
				bad.append(id)
	check("wapens T2-T5 = P3 §3.2 (alle klassen)", bad.is_empty())
	if not bad.is_empty():
		print("  afwijkend: ", bad)
	bad.clear()
	for line in P3_ARMOUR.keys():
		for i in 4:
			var id := "%s_t%d" % [line, i + 2]
			if not _stats_equal(Rules.item(id), P3_ARMOUR[line][i]):
				bad.append(id)
	check("harnas T2-T5 = P3 §3.3 (zwaar/middel/licht)", bad.is_empty())
	if not bad.is_empty():
		print("  afwijkend: ", bad)
	check("wie: zwaar = warrior, middel = archer, licht = mage/priest/psytech",
			Rules.item("mp_zwaar_schild_t3")["wie"] == ["warrior"] and Rules.item("mp_middel_harnas_t4")["wie"] == ["archer"]
			and Rules.item("mp_licht_helm_t5")["wie"] == ["mage", "priest", "psytech"])
	check("types boog/prisma blijven (P3 keuze 2)", str(Rules.item("mp_archer_wapen_t2").get("type", "")) == "boog"
			and str(Rules.item("mp_psytech_wapen_t5").get("type", "")) == "prisma")
	var rows := _csv_rows()
	check("MAPPING_mp.csv heeft 60 rijen", rows.size() == 60)
	var csv_bad: Array = []
	var no_icon: Array = []
	for r in rows:
		var id := str(r["item_id"])
		var t := int(r["tier"])
		var it := Rules.item(id)
		if it.is_empty() or int(it["tier"]) != t or str(it["slot"]) != str(r["slot"]) \
				or (it["wie"] as Array) != Array(str(r["classes"]).split("/")):
			csv_bad.append(id)
		elif t >= 2 and str(it["name"]) != _expected_name(id, str(r["proposed_name_en"])):
			csv_bad.append(id + " (naam)")
		if not ResourceLoader.exists(ICON % id):
			no_icon.append(id)
	check("alle 60 csv-ids bestaan (T1 in startwapens, T2-T5 hier) met tier/vak/klassen; T2-T5-naam = csv-voorvoegsel + T1-naam uit startwapens.json", csv_bad.is_empty())
	if not csv_bad.is_empty():
		print("  afwijkend: ", csv_bad)
	var all_ids: Array = ids.duplicate()
	for c in MpClassDataC.CLASS_IDS:
		for g in MpClassDataC.starter_gear(c):
			if not all_ids.has(g):
				all_ids.append(g)
	check("60 ids totaal (12 T1 + 48 T2-T5)", all_ids.size() == 60)
	for id in all_ids:
		if not ResourceLoader.exists(ICON % id) and not no_icon.has(id):
			no_icon.append(id)
	check("icoon assets/ui/icons/mp/<id>.png voor alle 60 ids", no_icon.is_empty())
	if not no_icon.is_empty():
		print("  geen icoon: ", no_icon)
	check("data noemt de bron per sectie", _doc_has_sources())
	_names_follow_startwapens()


## Fase 11 PR B: startwapens.json gaat voor (COMBAT 2026-12-03). Naam T2-T5 = tier-voorvoegsel uit de csv
## (Gate/Rune/Glitch/Seal) + de T1-naam zonder "Recruit" (Armor/Cap/Jacket/Hood/Robe/Helm/Shield/<wapen>).
func _expected_name(id: String, csv_name: String) -> String:
	var t1_name := str(MpClassDataC.gear(id.left(id.length() - 1) + "1").get("name", ""))
	var parts := t1_name.split(" ", false, 1)
	if parts.size() < 2:
		return "?"
	return csv_name.split(" ")[0] + " " + parts[1]


func _names_follow_startwapens() -> void:
	var want := {"mp_zwaar_harnas": "Armor", "mp_middel_helm": "Cap", "mp_middel_harnas": "Jacket", "mp_licht_helm": "Hood"}
	var prefix := ["Gate", "Rune", "Glitch", "Seal"]
	var bad: Array = []
	for line in want.keys():
		for i in 4:
			var id := "%s_t%d" % [line, i + 2]
			if str(Rules.item(id).get("name", "")) != "%s %s" % [prefix[i], want[line]]:
				bad.append(id)
	check("16 harnasnamen T2-T5 = Armor/Cap/Jacket/Hood (startwapens.json gaat voor, niet Plate/Hood/Jerkin/Cowl)", bad.is_empty())
	if not bad.is_empty():
		print("  afwijkend: ", bad)
	var old_names := false
	for id in Rules.shop_ids():
		var n := str(Rules.item(id)["name"])
		old_names = old_names or n.ends_with(" Plate") or n.ends_with(" Jerkin") or n.ends_with(" Cowl") \
				or (n.ends_with(" Hood") and id.begins_with("mp_middel_"))
	check("geen Plate/Jerkin/Cowl (en geen middel-Hood) meer in merchant_gear.json", not old_names)


func _doc_has_sources() -> bool:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(Rules.DATA_PATH))
	if not (v is Dictionary):
		return false
	var d: Dictionary = v
	return str(d.get("source", "")).contains("D15") and str(d.get("items_source", "")).contains("P3") \
			and str(d.get("prices_source", "")).contains("P4") and str(d.get("sell_source", "")).contains("§8.3")


func _stats_equal(it: Dictionary, want: Dictionary) -> bool:
	if it.is_empty():
		return false
	for st in MpClassDataC.GEAR_STATS:
		if int(it.get(st, 0)) != int(want.get(st, 0)):
			return false
	return true


# --- (a) prijzen -------------------------------------------------------------------------------

func _prices() -> void:
	var bad: Array = []
	for id in Rules.shop_ids():
		var it := Rules.item(id)
		if Rules.price(id) != int(P4_PRICES[int(it["tier"])][str(it["slot"])]):
			bad.append(id)
	check("(a) koopprijs = P4 §8.2 voor alle 48", bad.is_empty())
	var half := true
	for t in [2, 3, 4, 5]:
		half = half and Rules.price("mp_zwaar_schild_t%d" % t) * 2 == Rules.price("mp_zwaar_harnas_t%d" % t)
	check("(a) schild = 50% van een harnasstuk", half)
	var sets := {"warrior": [800, 1600, 2750, 4000], "mage": [700, 1400, 2400, 3500], "archer": [700, 1400, 2400, 3500]}
	var set_ok := true
	for c in sets.keys():
		for i in 4:
			var sum := 0
			for id in Rules.shop_ids():
				if Rules.tier_of(id) == i + 2 and c in (Rules.item(id)["wie"] as Array):
					sum += Rules.price(id)
			set_ok = set_ok and sum == int(sets[c][i])
	check("(a) setprijzen Warrior 800/1600/2750/4000, andere 700/1400/2400/3500", set_ok)
	var light_ok := true
	for c in ["priest", "psytech"]:
		for i in 4:
			var sum := 0
			var slots: Array = []
			for id in Rules.shop_ids():
				if Rules.tier_of(id) == i + 2 and c in (Rules.item(id)["wie"] as Array):
					sum += Rules.price(id)
					slots.append(str(Rules.item(id)["slot"]))
			slots.sort()
			light_ok = light_ok and sum == [700, 1400, 2400, 3500][i] and slots == ["harnas", "helm", "wapen"]
	check("(a) setprijzen Priest en Psytech 700/1400/2400/3500 (wapen + licht helm/harnas, geen schild)", light_ok)
	check("(a) T1 kost 0, onbekend -1", Rules.price("mp_warrior_wapen_t1") == 0 and Rules.price("kort_zwaard") == -1)


# --- (b) verkoop -------------------------------------------------------------------------------

func _sell() -> void:
	var bad: Array = []
	for id in Rules.shop_ids():
		var it := Rules.item(id)
		if Rules.sell_price(id) != int(P4_SELL[str(it["slot"])][int(it["tier"]) - 2]):
			bad.append(id)
	check("(b) verkoopprijs = 50% (P4 §8.3) voor alle 48", bad.is_empty())
	var c := _char("warrior", 30, 0)
	c.bag_add("mp_warrior_wapen_t1", 1)
	check("(b) T1 niet verkoopbaar (prijs 0)", Rules.sell_price("mp_warrior_wapen_t1") == 0
			and not bool(Rules.sell(c, "mp_warrior_wapen_t1")["ok"]) and c.gold == 0)
	c = _char("warrior", 30, 0)
	c.equip["helm"] = "mp_zwaar_helm_t3"
	var r := Rules.sell(c, "mp_zwaar_helm_t3")
	check("(b) uitgerust niet verkoopbaar", not bool(r["ok"]) and str(r["reason"]) == Rules.R_EQUIPPED and c.gold == 0)
	c = _char("warrior", 30, 0)
	c.bag_add("mp_zwaar_helm_t3", 1)
	r = Rules.sell(c, "mp_zwaar_helm_t3")
	check("(b) verkoop uit de tas: +200 goud, weg uit de tas", bool(r["ok"]) and c.gold == 200 and not c.bag.has("mp_zwaar_helm_t3"))
	c = _char("warrior", 30, 0)
	c.equip["wapen"] = ""
	c.bag_add("mp_warrior_wapen_t2", 1)
	r = Rules.sell(c, "mp_warrior_wapen_t2")
	check("(b) laatste wapen nooit verkoopbaar", not bool(r["ok"]) and str(r["reason"]) == Rules.R_LAST_WEAPON and c.bag.has("mp_warrior_wapen_t2"))
	c.equip["wapen"] = "mp_warrior_wapen_t1"
	check("(b) met een wapen in de hand mag het oude wapen weg", bool(Rules.sell(c, "mp_warrior_wapen_t2")["ok"]) and c.gold == 150)
	check("(b) niet in bezit = not_owned", str(Rules.sell(c, "mp_warrior_wapen_t5")["reason"]) == Rules.R_NOT_OWNED)


# --- (c) tier-poort + (f) alleen klassegear ---------------------------------------------------

func _tier_gate_and_offer() -> void:
	check("(c) lv 8: niets te koop", Rules.offer("warrior", 8).is_empty())
	var o9 := Rules.offer("warrior", 9)
	check("(c) lv 9 Warrior: T2 wapen/schild/helm/harnas", o9 == ["mp_warrior_wapen_t2", "mp_zwaar_schild_t2", "mp_zwaar_helm_t2", "mp_zwaar_harnas_t2"])
	check("(c) poorten 14/20/25: T3/T4/T5 pas dan", Rules.offer("mage", 13).size() == 3 and Rules.offer("mage", 14).size() == 6
			and Rules.offer("mage", 19).size() == 6 and Rules.offer("mage", 20).size() == 9 and Rules.offer("mage", 25).size() == 12)
	var c := _char("warrior", 8, 5000)
	var r := Rules.buy(c, "mp_warrior_wapen_t2")
	check("(c) kopen boven je level faalt zonder goudverlies", not bool(r["ok"]) and str(r["reason"]) == Rules.R_LEVEL and c.gold == 5000 and c.bag.is_empty())
	check("(f) Warrior lv 30: 16 stukken, Archer/Mage/Priest/Psytech 12", Rules.offer("warrior", 30).size() == 16
			and ["archer", "mage", "priest", "psytech"].all(func(k): return Rules.offer(k, 30).size() == 12))
	var all_own := true
	for k in MpClassDataC.CLASS_IDS:
		for id in Rules.offer(k, 30):
			all_own = all_own and k in (Rules.item(id)["wie"] as Array)
	check("(f) aanbod = alleen eigen klassewapens en klasse-harnas", all_own)
	var po := Rules.offer("priest", 30)
	check("(f) Priest: geen schild, geen zwaard", not po.any(func(id): return str(Rules.item(id)["slot"]) == "schild")
			and not po.has("mp_warrior_wapen_t2"))
	c = _char("priest", 30, 5000)
	r = Rules.buy(c, "mp_zwaar_schild_t2")
	check("(f) Priest koopt geen schild (class), goud blijft", not bool(r["ok"]) and str(r["reason"]) == Rules.R_CLASS and c.gold == 5000)
	check("(f) geen drankjes/accessoires te koop (D11, P4 5b)", not Rules.has_item("drankje") and Rules.shop_ids().all(
			func(id): return Rules.SLOT_ORDER.has(str(Rules.item(id)["slot"]))))
	check("(f) onbekend id = unknown", str(Rules.buy(c, "kort_zwaard")["reason"]) == Rules.R_UNKNOWN)


# --- (d) tas + (e) goud -----------------------------------------------------------------------

func _bag_and_gold() -> void:
	var c := _char("warrior", 30, 10000)
	for i in MpCharacterC.BAG_MAX_KINDS:
		c.bag_add("mp_vul_%d" % i, 1)
	var r := Rules.buy(c, "mp_warrior_wapen_t2")
	check("(d) tas vol (20 soorten): kopen faalt zonder goudverlies", not bool(r["ok"]) and str(r["reason"]) == Rules.R_BAG_FULL
			and c.gold == 10000 and c.bag.size() == 20)
	c.bag.erase("mp_vul_0")
	c.bag_add("mp_zwaar_helm_t2", 1)
	r = Rules.buy(c, "mp_zwaar_helm_t3", "mp_zwaar_helm_t2")
	check("(d) tas vol + inruil uit de tas: lukt (soort vrijgemaakt)", bool(r["ok"]) and c.bag.size() == 20
			and c.bag.has("mp_zwaar_helm_t3") and not c.bag.has("mp_zwaar_helm_t2") and c.gold == 10000 + 100 - 400)
	c = _char("warrior", 9, 299)
	r = Rules.buy(c, "mp_warrior_wapen_t2")
	check("(e) 299 goud voor 300: weigering, goud blijft 299", not bool(r["ok"]) and str(r["reason"]) == Rules.R_GOLD and c.gold == 299)
	c.gold = 300
	r = Rules.buy(c, "mp_warrior_wapen_t2")
	check("(e) precies genoeg: goud 0, nooit negatief", bool(r["ok"]) and c.gold == 0 and int(c.bag.get("mp_warrior_wapen_t2", 0)) == 1)
	c.gold = 1000
	r = Rules.buy(c, "mp_warrior_wapen_t2")
	check("(e) al in bezit: weigert met R_OWNED (geen tweede afschrijving, geen duplicatie)", not bool(r["ok"]) and str(r["reason"]) == Rules.R_OWNED
			and c.gold == 1000 and int(c.bag["mp_warrior_wapen_t2"]) == 1)
	c.gold = -5
	check("(e) negatief goud koopt nooit", str(Rules.can_buy(c, "mp_zwaar_helm_t2")) == Rules.R_GOLD)


# --- inruil en uitrusten ------------------------------------------------------------------------

func _trade_in_and_equip() -> void:
	var c := _char("warrior", 14, 450)
	c.equip["wapen"] = "mp_warrior_wapen_t2"
	var r := Rules.buy(c, "mp_warrior_wapen_t3", "mp_warrior_wapen_t2")
	check("inruil uitgerust T2-wapen voor T3: 450 + 150 - 600 = 0, T3 meteen in de hand", bool(r["ok"]) and c.gold == 0
			and str(c.equip["wapen"]) == "mp_warrior_wapen_t3" and not c.bag.has("mp_warrior_wapen_t3") and not Rules.owns(c, "mp_warrior_wapen_t2"))
	c = _char("warrior", 30, 5000)
	c.bag_add("mp_warrior_wapen_t2", 1)
	check("inruil verkeerde tier/vak/T1 = trade_in", str(Rules.buy(c, "mp_warrior_wapen_t4", "mp_warrior_wapen_t2")["reason"]) == Rules.R_TRADE_IN
			and str(Rules.buy(c, "mp_zwaar_helm_t3", "mp_warrior_wapen_t2")["reason"]) == Rules.R_TRADE_IN
			and str(Rules.buy(c, "mp_warrior_wapen_t2", "mp_warrior_wapen_t1")["reason"]) != Rules.OK and c.gold == 5000)
	c = _char("warrior", 9, 200)
	r = Rules.buy(c, "mp_zwaar_helm_t2")
	var e := Rules.equip(c, "mp_zwaar_helm_t2")
	check("kopen + uitrusten: T2-helm op het hoofd, T1-helm terug in de tas", bool(r["ok"]) and bool(e["ok"])
			and str(c.equip["helm"]) == "mp_zwaar_helm_t2" and int(c.bag.get("mp_zwaar_helm_t1", 0)) == 1 and not c.bag.has("mp_zwaar_helm_t2"))
	check("uitgeruste stukken tellen niet mee in de tas", c.bag.size() == 1)
	c = _char("warrior", 8, 0)
	c.bag_add("mp_zwaar_helm_t2", 1)
	check("uitrusten boven je level faalt", str(Rules.equip(c, "mp_zwaar_helm_t2")["reason"]) == Rules.R_LEVEL and str(c.equip["helm"]) == "mp_zwaar_helm_t1")
	c = _char("mage", 30, 0)
	c.bag_add("mp_zwaar_helm_t2", 1)
	check("uitrusten van andermans gear faalt (class)", str(Rules.equip(c, "mp_zwaar_helm_t2")["reason"]) == Rules.R_CLASS)
	check("uitrusten zonder bezit = not_owned", str(Rules.equip(c, "mp_licht_helm_t2")["reason"]) == Rules.R_NOT_OWNED)


# --- opslag -------------------------------------------------------------------------------------

func _persistence() -> void:
	_write_raw({UID: {"level": 14, "exp": 0, "gold": 1000, "bag": {}, "best_floor": {"easy": 10}, "colo_best": {}, "applied_grants": ["g1"]}})
	var slot := {"uid": UID, "name": "W", "class": "warrior", "look": {}}
	var before := MpProgressC.with_progress(slot)
	check("oude save zonder equip: with_progress zet geen equip-sleutel (gedrag als voorheen)", not before.has("equip"))
	var c := Rules.load_character(slot)
	check("oude save: merchant-personage heeft de startuitrusting, lv 14, 1000 goud", c.level == 14 and c.gold == 1000
			and str(c.equip["wapen"]) == "mp_warrior_wapen_t1" and str(c.equip["schild"]) == "mp_zwaar_schild_t1")
	var r := Rules.buy(c, "mp_zwaar_helm_t2")
	Rules.equip(c, "mp_zwaar_helm_t2")
	var saved := MpProgressC.save_shop(UID, c)
	check("save_shop schrijft (applied)", str(saved["status"]) == MpProgressC.STATUS_APPLIED and bool(r["ok"]))
	var rec := MpProgressC.record(UID)
	check("save_shop: goud/tas/equip opgeslagen, level/best_floor/grants ongewijzigd", int(rec["gold"]) == 800
			and int((rec["bag"] as Dictionary).get("mp_zwaar_helm_t1", 0)) == 1 and str((rec["equip"] as Dictionary).get("helm", "")) == "mp_zwaar_helm_t2"
			and int(rec["level"]) == 14 and int((rec["best_floor"] as Dictionary).get("easy", 0)) == 10 and (rec["applied_grants"] as Array) == ["g1"])
	var c2 := Rules.load_character(slot)
	check("herladen: merchant-personage draagt de T2-helm weer", str(c2.equip["helm"]) == "mp_zwaar_helm_t2" and c2.gold == 800
			and int(c2.bag.get("mp_zwaar_helm_t1", 0)) == 1)
	check("merchant-personage: stat_key().eq bevat de T2-helm (lokaal)", (c2.stat_key()["eq"] as Array).has("mp_zwaar_helm_t2"))
	var wire := MpProgressC.with_progress(slot)
	var wire_key := MpCharacterC.from_slot(wire).stat_key()
	check("over de lijn: de gekochte T2-helm gaat mee (host accepteert T2-T5)", str((wire["equip"] as Dictionary)["helm"]) == "mp_zwaar_helm_t2"
			and (wire_key["eq"] as Array).has("mp_zwaar_helm_t2"))
	check("over de lijn: host-sanitize geeft geen fallback (lv 14 + T2-helm blijven)", int(MpStatKeyC.sanitize("warrior", wire_key)["lv"]) == 14
			and (MpStatKeyC.sanitize("warrior", wire_key)["eq"] as Array).has("mp_zwaar_helm_t2"))
	var mp := {"ok": true, "mode": "easy", "exp": 5, "gold": 7, "items": {}, "floor": 3}
	var applied := MpProgressC.apply(UID, mp, "g2")
	check("bundel na save_shop houdt equip en telt goud op", str(applied["status"]) == MpProgressC.STATUS_APPLIED
			and str((MpProgressC.record(UID)["equip"] as Dictionary).get("helm", "")) == "mp_zwaar_helm_t2" and int(MpProgressC.record(UID)["gold"]) == 807)
	_write_raw({UID: {"level": 14, "gold": 0, "equip": {"helm": 7, "benen": "mp_x", "wapen": "kort_zwaard", "harnas": "mp_licht_harnas_t2",
		"schild": "mp_zwaar_schild_t9"}}})
	var c3 := Rules.load_character(slot)
	var rec3 := MpProgressC.record(UID)
	check("corrupte equip: niet-string/onbekend vak/story-id valt weg bij het lezen", not (rec3["equip"] as Dictionary).has("helm")
			and not (rec3["equip"] as Dictionary).has("benen") and not (rec3["equip"] as Dictionary).has("wapen"))
	check("corrupte equip: andermans of onbekende gear = startstuk", str(c3.equip["harnas"]) == "mp_zwaar_harnas_t1"
			and str(c3.equip["schild"]) == "mp_zwaar_schild_t1" and str(c3.equip["wapen"]) == "mp_warrior_wapen_t1" and str(c3.equip["helm"]) == "mp_zwaar_helm_t1")
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string("{kapot")
	f.close()
	var corrupt := MpProgressC.save_shop(UID, c2)
	check("corrupt progress.json: save_shop schrijft niet", str(corrupt["status"]) == MpProgressC.STATUS_SAVE_FAILED
			and FileAccess.get_file_as_string(PROGRESS) == "{kapot")
	check("save_shop weigert een ongeldige uid", str(MpProgressC.save_shop("X!", c2)["status"]) == MpProgressC.STATUS_REJECTED)


# --- fase 11 PR B: host accepteert T2-T5 ----------------------------------------------------------

func _host_accepts() -> void:
	check("MpClassData laadt merchant_gear.json zonder fout", MpClassDataC.ensure_loaded() and MpClassDataC.shop_error() == "")
	var missing: Array = []
	for id in Rules.shop_ids():
		var g := MpClassDataC.gear(id)
		var m := Rules.item(id)
		if not MpClassDataC.has_gear(id) or MpClassDataC.has_start_gear(id) or str(g.get("name", "")) != str(m["name"]) \
				or str(g.get("slot", "")) != str(m["slot"]) or int(g.get("tier", 0)) != int(m["tier"]) or g.get("wie", []) != m["wie"] \
				or not _stats_equal(g, m):
			missing.append(id)
	check("MpClassData kent alle 48 T2-T5 met dezelfde naam/vak/tier/klassen/stats als de merchant", missing.is_empty())
	if not missing.is_empty():
		print("  afwijkend: ", missing)
	check("T1 blijft has_start_gear, T2 niet", MpClassDataC.has_start_gear("mp_warrior_wapen_t1") and not MpClassDataC.has_start_gear("mp_warrior_wapen_t2"))
	var bad: Array = []
	for c in MpClassDataC.CLASS_IDS:
		for id in Rules.offer(c, 30):
			if not MpClassDataC.gear_allowed(c, id, 30):
				bad.append("%s/%s" % [c, id])
	check("host: alles wat de merchant een klasse op lv 30 aanbiedt is gear_allowed (64 stukken)", bad.is_empty()
			and MpClassDataC.CLASS_IDS.reduce(func(n, c): return n + Rules.offer(c, 30).size(), 0) == 64)
	var full := {"lv": 25, "eq": ["mp_warrior_wapen_t5", "mp_zwaar_schild_t5", "mp_zwaar_helm_t5", "mp_zwaar_harnas_t5"]}
	check("host-sanitize: Warrior lv 25 met volle T5-set blijft gelijk", MpStatKeyC.sanitize("warrior", full) == full)
	var mix := {"lv": 14, "eq": ["mp_mage_wapen_t3", "mp_licht_helm_t2", "mp_licht_harnas_t1"]}
	check("host-sanitize: Mage lv 14 met T3-staf, T2-helm, T1-gewaad blijft gelijk", MpStatKeyC.sanitize("mage", mix) == mix)
	check("host-sanitize: Priest/Psytech dragen licht T4 op lv 20", MpStatKeyC.sanitize("priest", {"lv": 20, "eq": ["mp_priest_wapen_t4", "mp_licht_harnas_t4"]})["lv"] == 20
			and MpStatKeyC.sanitize("psytech", {"lv": 20, "eq": ["mp_psytech_wapen_t4", "mp_licht_helm_t4"]})["lv"] == 20)
	check("host-sanitize: Archer lv 9 met T2-boog, T2-cap, T2-jacket blijft gelijk",
			(MpStatKeyC.sanitize("archer", {"lv": 9, "eq": ["mp_archer_wapen_t2", "mp_middel_helm_t2", "mp_middel_harnas_t2"]})["eq"] as Array).size() == 3)
	check("tier-poort op de host: T3 pas vanaf lv 14", MpStatKeyC.sanitize("warrior", {"lv": 13, "eq": ["mp_warrior_wapen_t3"]}) == MpStatKeyC.fallback()
			and int(MpStatKeyC.sanitize("warrior", {"lv": 14, "eq": ["mp_warrior_wapen_t3"]})["lv"]) == 14)
	var h := MpPartyBuilderC.build_hero(0, "warrior", "W", {"lv": 20, "eq": ["mp_warrior_wapen_t4", "mp_zwaar_harnas_t4"]})
	var h1 := MpPartyBuilderC.build_hero(0, "warrior", "W", {"lv": 20, "eq": ["mp_warrior_wapen_t1", "mp_zwaar_harnas_t1"]})
	check("host-held: T4-wapen en T4-harnas zitten in de uitrusting en tellen mee (atk/def hoger dan met T1)",
			str(h["equip"]["wapen"]) == "mp_warrior_wapen_t4" and str(h["equip"]["harnas"]) == "mp_zwaar_harnas_t4"
			and int(h["atk"]) - int(h1["atk"]) == 48 - int(MpClassDataC.gear("mp_warrior_wapen_t1").get("atk", 0))
			and int(h["def"]) > int(h1["def"]))


func _host_rejects() -> void:
	var fb := MpStatKeyC.fallback()
	var wrong := [["mage", "mp_zwaar_helm_t2"], ["priest", "mp_warrior_wapen_t3"], ["warrior", "mp_licht_harnas_t2"],
		["archer", "mp_zwaar_schild_t2"], ["psytech", "mp_mage_wapen_t2"], ["mage", "mp_middel_harnas_t5"]]
	var ok := true
	for w in wrong:
		ok = ok and MpStatKeyC.sanitize(str(w[0]), {"lv": 30, "eq": [str(w[1])]}) == fb and not MpClassDataC.gear_allowed(str(w[0]), str(w[1]), 30)
	check("host weigert andermans T2-T5 (klasse) → lv 1 zonder gear", ok)
	ok = true
	for id in ["mp_warrior_wapen_t9", "mp_zwaar_schild_t9", "mp_licht_helm_t6", "mp_warrior_wapen_t0", "mp_onbekend_t2", "mp_x"]:
		ok = ok and MpStatKeyC.sanitize("warrior", {"lv": 30, "eq": [id]}) == fb and not MpClassDataC.has_gear(id)
	check("host weigert t9/t6/t0/onbekende ids → lv 1 zonder gear", ok)
	check("host weigert T5 onder lv 25 en twee wapens", MpStatKeyC.sanitize("warrior", {"lv": 24, "eq": ["mp_warrior_wapen_t5"]}) == fb
			and MpStatKeyC.sanitize("warrior", {"lv": 30, "eq": ["mp_warrior_wapen_t2", "mp_warrior_wapen_t2"]}) == fb)


func _save_shop_checks_class_tier() -> void:
	_write_raw({UID: {"level": 9, "gold": 0}})
	var c := _char("warrior", 9, 0)
	c.equip["wapen"] = "mp_warrior_wapen_t3"
	c.equip["harnas"] = "mp_licht_harnas_t2"
	c.equip["helm"] = "mp_zwaar_helm_t2"
	c.equip["schild"] = "mp_zwaar_helm_t1"
	var saved := MpProgressC.save_shop(UID, c)
	var eq: Dictionary = MpProgressC.record(UID).get("equip", {})
	check("save_shop: T3 boven lv 9 (tier), licht harnas op Warrior (klasse) en helm in schildvak vallen weg; T2-helm blijft",
			str(saved["status"]) == MpProgressC.STATUS_APPLIED and not eq.has("wapen") and not eq.has("harnas") and not eq.has("schild")
			and str(eq.get("helm", "")) == "mp_zwaar_helm_t2")
	var row := MpProgressC.with_progress({"uid": UID, "name": "W", "class": "warrior", "look": {}})
	check("na save_shop met weggevallen vakken: over de lijn het startstuk", str(row["equip"]["wapen"]) == "mp_warrior_wapen_t1"
			and str(row["equip"]["harnas"]) == "mp_zwaar_harnas_t1" and str(row["equip"]["helm"]) == "mp_zwaar_helm_t2")


## Gast koopt bij de merchant, slaat op, en zijn HELLO-sleutel komt via JSON en de host-codec ongeschonden aan.
func _guest_to_host() -> void:
	# Online-uid = 8 hex-tekens (Protocol.UID_HEX_LEN); UID hierboven is geen hex.
	const GUID := "b11b0002"
	_write_raw({GUID: {"level": 20, "exp": 0, "gold": 5000, "bag": {}, "best_floor": {}, "colo_best": {}, "applied_grants": []}})
	var look := {"body": 0, "skin": 1, "hair": 2, "hair_color": 3, "top": 1, "top_color": 2, "bottom": 1, "bottom_color": 2, "head": 1, "class": "archer"}
	var slot := {"uid": GUID, "name": "Gast", "class": "archer", "look": look}
	var c := Rules.load_character(slot)
	var bought := true
	for id in ["mp_archer_wapen_t4", "mp_middel_helm_t3", "mp_middel_harnas_t4"]:
		bought = bought and bool(Rules.buy(c, id)["ok"]) and bool(Rules.equip(c, id)["ok"])
	var saved := MpProgressC.save_shop(GUID, c)
	var key := MpCharacterC.from_slot(MpProgressC.with_progress(slot)).stat_key()
	var want := ["mp_archer_wapen_t4", "mp_middel_helm_t3", "mp_middel_harnas_t4"]
	check("gast: kopen + uitrusten + save_shop, stat-sleutel = lv 20 met T4-boog/T3-cap/T4-jacket", bought
			and str(saved["status"]) == MpProgressC.STATUS_APPLIED and int(key["lv"]) == 20 and key["eq"] == want)
	var over_wire: Variant = JSON.parse_string(JSON.stringify({"uid": GUID, "name": "Gast", "class": "archer", "look": look, "stat": key}))
	var norm := NetCodecC.normalize_profile(over_wire)
	check("host: normalize_profile na JSON houdt de sleutel ongeschonden", bool(norm.get("ok", false))
			and int(norm["stat"]["lv"]) == 20 and norm["stat"]["eq"] == want)
	var h := MpPartyBuilderC.build_hero(1, "archer", "Gast", norm.get("stat", {}))
	check("host-held van de gast draagt de gekochte stukken", str(h["equip"]["wapen"]) == want[0] and str(h["equip"]["helm"]) == want[1]
			and str(h["equip"]["harnas"]) == want[2] and int(h["level"]) == 20)


## Zonder (of met een kapotte) merchant_gear.json kent MpClassData alleen T1; geen fout, de rest laadt.
func _class_data_without_shop() -> void:
	var stats: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.STATS_PATH))
	var skills: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.SKILLS_PATH))
	var gear: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.GEAR_PATH))
	var shop: Variant = JSON.parse_string(FileAccess.get_file_as_string(MpClassDataC.SHOP_GEAR_PATH))
	var only_t1 := MpClassDataC.load_from(stats, skills, gear)
	check("load_from zonder shop-doc: ok, alleen T1 (oud gedrag)", only_t1 and MpClassDataC.has_gear("mp_warrior_wapen_t1")
			and not MpClassDataC.has_gear("mp_warrior_wapen_t2"))
	var broken: Dictionary = (shop as Dictionary).duplicate(true)
	(broken["items"] as Array)[3]["tier"] = 7
	var ok_broken := MpClassDataC.load_from(stats, skills, gear, broken)
	check("kapotte merchant_gear (tier 7): klasse-data laadt, geen enkel T2-T5, shop_error gezet", ok_broken
			and not MpClassDataC.has_gear("mp_warrior_wapen_t2") and MpClassDataC.shop_error().contains("tier")
			and MpStatKeyC.sanitize("warrior", {"lv": 30, "eq": ["mp_warrior_wapen_t2"]}) == MpStatKeyC.fallback())
	var dup: Dictionary = (shop as Dictionary).duplicate(true)
	(dup["items"] as Array)[0]["id"] = "mp_warrior_wapen_t1"
	check("merchant_gear met een T1-id: geweigerd (geen dubbel id)", MpClassDataC.load_from(stats, skills, gear, dup)
			and not MpClassDataC.has_gear("mp_warrior_wapen_t3") and MpClassDataC.shop_error() != "")
	MpClassDataC.reset()
	check("na reset: weer T1-T5 uit de echte bestanden", MpClassDataC.ensure_loaded() and MpClassDataC.has_gear("mp_warrior_wapen_t2")
			and MpClassDataC.has_start_gear("mp_warrior_wapen_t1") and MpClassDataC.shop_error() == "")


# --- hulp ---------------------------------------------------------------------------------------

func _char(class_id: String, level: int, gold: int) -> MpCharacter:
	var c := MpCharacterC.from_slot({"uid": UID, "name": "T", "class": class_id, "level": level})
	c.level = level
	c.gold = gold
	return c


func _write_raw(chars: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": chars}))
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

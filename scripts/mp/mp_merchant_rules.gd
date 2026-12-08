extends RefCounted
class_name MpMerchantRules
## MP-split fase 11 PR A: merchant-kern (regels + data, geen UI, geen netwerk). Zie docs/mp_split/PHASE11.md.
## Data: data/mp/merchant_gear.json = T2-T5 klassewapens + harnas (P3 §3.2/3.3, D15) en de prijs-/verkooptabel
## (P4 §8.2/8.3, D16). Overgenomen, geen nieuwe getallen; COMBAT controleert de overname nog.
## T1 (gratis start) komt uit data/mp/startwapens.json via MpClassData en is niet te koop of te verkopen.
## Alleen klassewapens en klasse-harnas, geen drankjes (D11, P4 keuze 5b). Eén prijstabel voor alle modi (P4 3a).
## Alle mutaties werken op een MpCharacter en laten hem bij een weigering ongewijzigd (geen goudverlies).
## Opslaan gaat via MpProgress.save_shop. Fase 11 PR B: MpClassData leest merchant_gear.json ook, dus de host
## accepteert geldige T2-T5 in de stat-sleutel (juiste klasse, tier ≤ level). T1 = MpClassData.has_start_gear.

const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")

const DATA_PATH := "res://data/mp/merchant_gear.json"
const SLOT_ORDER: Array[String] = ["wapen", "schild", "helm", "harnas"]
const SHOP_TIERS: Array[int] = [2, 3, 4, 5]

const OK := ""
const R_UNKNOWN := "unknown"
const R_CLASS := "class"
const R_LEVEL := "level"
const R_OWNED := "owned"
const R_GOLD := "gold"
const R_BAG_FULL := "bag_full"
const R_TRADE_IN := "trade_in"
const R_NOT_OWNED := "not_owned"
const R_NOT_SELLABLE := "not_sellable"
const R_EQUIPPED := "equipped"
const R_LAST_WEAPON := "last_weapon"

static var _loaded := false
static var _ok := false
static var _error := ""
static var _items: Dictionary = {}
static var _order: Array[String] = []
static var _prices: Dictionary = {}
static var _sell_percent := 50
static var _sell_min := 1
static var _trade_delta := 1


static func ensure_loaded() -> bool:
	if _loaded:
		return _ok
	_loaded = true
	_error = _load()
	_ok = _error == ""
	if not _ok:
		push_warning("MpMerchantRules: " + _error)
	return _ok


static func load_error() -> String:
	ensure_loaded()
	return _error


## T2-T5 uit merchant_gear.json (de koopwaar). T1 hoort hier niet bij.
static func has_item(id: String) -> bool:
	return ensure_loaded() and _items.has(id)


static func shop_ids() -> Array[String]:
	ensure_loaded()
	return _order.duplicate()


## Item-dict (name/slot/tier/wie/stats) voor T2-T5 uit de merchant-data, T1 uit MpClassData. Onbekend = {}.
static func item(id: String) -> Dictionary:
	if has_item(id):
		return (_items[id] as Dictionary).duplicate(true)
	if MpClassDataC.has_start_gear(id):
		return MpClassDataC.gear(id)
	return {}


static func tier_of(id: String) -> int:
	return int(item(id).get("tier", 0))


## Koopprijs (P4 §8.2). T1 = 0 (start, gratis). Onbekend = -1.
static func price(id: String) -> int:
	if has_item(id):
		var it: Dictionary = _items[id]
		return int((_prices[int(it["tier"])] as Dictionary)[str(it["slot"])])
	if MpClassDataC.has_start_gear(id):
		return 0
	return -1


## Verkoopprijs (P4 §8.3): max(1, int(prijs * 50 / 100)), zelfde formule als ShopData.sell_price. T1/onbekend = 0.
static func sell_price(id: String) -> int:
	if not has_item(id):
		return 0
	return maxi(_sell_min, int(price(id) * _sell_percent / 100.0))


## Mag deze klasse dit dragen op dit level? (klasse in wie, level >= tier-poort P3 §3.4)
static func can_wear(class_id: String, level: int, id: String) -> bool:
	var it := item(id)
	if it.is_empty():
		return false
	return class_id in (it["wie"] as Array) and level >= int(MpClassDataC.TIER_MIN_LEVEL.get(int(it["tier"]), 99))


## Aanbod: alleen eigen klassewapens en klasse-harnas, alleen tiers waarvan de poort open is. Volgorde: tier, vak.
static func offer(class_id: String, level: int) -> Array[String]:
	var out: Array[String] = []
	for id in shop_ids():
		if can_wear(class_id, level, id):
			out.append(id)
	return out


static func owns(c: MpCharacter, id: String) -> bool:
	return c.bag.has(id) or c.equip.values().has(id)


static func _reason_for(c: MpCharacter, id: String) -> String:
	if not has_item(id):
		return R_UNKNOWN
	var it: Dictionary = _items[id]
	if not (c.class_id in (it["wie"] as Array)):
		return R_CLASS
	if c.level < int(MpClassDataC.TIER_MIN_LEVEL.get(int(it["tier"]), 99)):
		return R_LEVEL
	if owns(c, id):
		return R_OWNED
	return OK


## Kan dit gekocht worden (zonder iets te wijzigen)? "" = ja, anders de reden.
static func can_buy(c: MpCharacter, id: String, trade_in: String = "") -> String:
	var r := _reason_for(c, id)
	if r != OK:
		return r
	var credit := 0
	var frees_kind := false
	var into_slot := false
	if trade_in != "":
		r = _trade_in_reason(c, id, trade_in)
		if r != OK:
			return r
		credit = sell_price(trade_in)
		into_slot = not c.bag.has(trade_in)
		frees_kind = c.bag.has(trade_in) and int(c.bag[trade_in]) == 1
	if c.gold < 0 or c.gold + credit < price(id):
		return R_GOLD
	if not into_slot and not frees_kind and c.bag.size() >= MpCharacterC.BAG_MAX_KINDS:
		return R_BAG_FULL
	return OK


## Inruil (P4 2a): het stuk van tier t-1 in hetzelfde vak, eigen bezit (tas of uitgerust), verkoopbaar (niet T1).
static func _trade_in_reason(c: MpCharacter, id: String, trade_in: String) -> String:
	if not has_item(trade_in) or not owns(c, trade_in):
		return R_TRADE_IN
	var it: Dictionary = _items[id]
	var old: Dictionary = _items[trade_in]
	if str(old["slot"]) != str(it["slot"]) or int(old["tier"]) != int(it["tier"]) - _trade_delta:
		return R_TRADE_IN
	return OK


## Kopen. {ok, reason, gold}. Zonder inruil gaat het stuk in de tas. Met inruil wordt het oude stuk verkocht;
## was het uitgerust, dan komt het nieuwe stuk in hetzelfde vak (zo blijft er altijd een wapen).
## Weigering = niets gewijzigd. Al in bezit (tas of uitgerust): weigert met R_OWNED (geen dubbele koop, geen duplicatie).
static func buy(c: MpCharacter, id: String, trade_in: String = "") -> Dictionary:
	var r := can_buy(c, id, trade_in)
	if r != OK:
		return {"ok": false, "reason": r, "gold": c.gold}
	var p := price(id)
	if trade_in != "":
		c.gold = mini(MpRewardRulesC.MAX_GOLD_DELTA, c.gold + sell_price(trade_in))
		if c.bag.has(trade_in):
			c.bag_remove(trade_in, 1)
			c.bag_add(id, 1)
		else:
			c.equip[str(_items[id]["slot"])] = id
	else:
		c.bag_add(id, 1)
	c.gold = maxi(0, c.gold - p)
	return {"ok": true, "reason": OK, "gold": c.gold}


## Kan dit verkocht worden? Alleen uit de tas; T1 nooit; uitgerust nooit; laatste wapen nooit.
static func can_sell(c: MpCharacter, id: String) -> String:
	if not c.bag.has(id):
		return R_EQUIPPED if c.equip.values().has(id) else R_NOT_OWNED
	if not has_item(id):
		return R_NOT_SELLABLE
	if str(_items[id]["slot"]) == "wapen" and str(c.equip.get("wapen", "")) == "" and _weapons_in_bag(c) <= 1 \
			and int(c.bag[id]) <= 1:
		return R_LAST_WEAPON
	return OK


static func sell(c: MpCharacter, id: String) -> Dictionary:
	var r := can_sell(c, id)
	if r != OK:
		return {"ok": false, "reason": r, "gold": c.gold}
	c.bag_remove(id, 1)
	c.gold = mini(MpRewardRulesC.MAX_GOLD_DELTA, c.gold + sell_price(id))
	return {"ok": true, "reason": OK, "gold": c.gold}


static func _weapons_in_bag(c: MpCharacter) -> int:
	var n := 0
	for k in c.bag.keys():
		if str(item(str(k)).get("slot", "")) == "wapen":
			n += 1
	return n


## Kan dit uit de tas worden uitgerust (zonder iets te wijzigen)? "" = ja, anders de reden.
## Swap: het oude stuk moet in de tas passen (21e soort of stapel al BAG_MAX_STACK = tas vol).
## Zelfde id: eerst -1, dus altijd plaats. Leeg vak: geen oud stuk terug in de tas.
static func can_equip(c: MpCharacter, id: String) -> String:
	if not c.bag.has(id):
		return R_NOT_OWNED
	var it := item(id)
	if it.is_empty():
		return R_UNKNOWN
	if not (c.class_id in (it["wie"] as Array)):
		return R_CLASS
	if not can_wear(c.class_id, c.level, id):
		return R_LEVEL
	var old := str(c.equip.get(str(it["slot"]), ""))
	# Na bag_remove(id) moet old in de tas passen. Zelfde id: eerst -1, dus altijd plaats.
	if old != "" and old != id:
		if int(c.bag.get(old, 0)) >= MpCharacterC.BAG_MAX_STACK:
			return R_BAG_FULL
		if not c.bag.has(old) and int(c.bag[id]) > 1 and c.bag.size() >= MpCharacterC.BAG_MAX_KINDS:
			return R_BAG_FULL
	return OK


## Uitrusten uit de tas: het oude stuk gaat terug in de tas. Zelfde klasse- en tier-poort als kopen.
## Geen plaats (21e soort of stapel al BAG_MAX_STACK) = weigeren, niets wijzigen. bag_add-fout = terugdraaien.
static func equip(c: MpCharacter, id: String) -> Dictionary:
	var r := can_equip(c, id)
	if r != OK:
		return {"ok": false, "reason": r}
	var it := item(id)
	var slot := str(it["slot"])
	var old := str(c.equip.get(slot, ""))
	c.bag_remove(id, 1)
	if old != "":
		if not c.bag_add(old, 1):
			c.bag_add(id, 1)
			return {"ok": false, "reason": R_BAG_FULL}
	c.equip[slot] = id
	return {"ok": true, "reason": OK}


## Uittrekken naar een leeg vak: het gedragen stuk gaat terug in de tas als er plaats is
## (max BAG_MAX_KINDS soorten; stapelen telt als plaats, tenzij de stapel al BAG_MAX_STACK is). Geen goud.
## Tas vol = niets wijzigen. T1 mag uit (geen verkoop; T1 blijft onverkoopbaar).
static func can_unequip(c: MpCharacter, slot: String) -> String:
	if slot not in MpCharacterC.EQUIP_SLOTS:
		return R_UNKNOWN
	var id := str(c.equip.get(slot, ""))
	if id == "":
		return R_NOT_OWNED
	if not _bag_can_take(c, id):
		return R_BAG_FULL
	return OK


static func unequip(c: MpCharacter, slot: String) -> Dictionary:
	var r := can_unequip(c, slot)
	if r != OK:
		return {"ok": false, "reason": r}
	var id := str(c.equip[slot])
	var gold := c.gold
	c.equip[slot] = ""
	if not c.bag_add(id, 1):
		c.equip[slot] = id
		c.gold = gold
		return {"ok": false, "reason": R_BAG_FULL}
	c.gold = gold
	return {"ok": true, "reason": OK, "id": id}


## true als id in de tas past: bestaande stapel onder BAG_MAX_STACK, of een nieuwe soort onder BAG_MAX_KINDS.
static func _bag_can_take(c: MpCharacter, id: String) -> bool:
	if int(c.bag.get(id, 0)) >= MpCharacterC.BAG_MAX_STACK:
		return false
	if not c.bag.has(id) and c.bag.size() >= MpCharacterC.BAG_MAX_KINDS:
		return false
	return true


## Personage voor de merchant: slot + opgeslagen voortgang (ook de volledige uitrusting, gecontroleerd op klasse en
## tier; een ongeldig vak valt terug op het startstuk). Over de lijn gaat MpProgress.with_progress: sinds fase 11
## PR B accepteert de host dezelfde T2-T5, dus beide geven nu dezelfde uitrusting.
static func load_character(slot: Dictionary) -> MpCharacter:
	var row := MpProgressC.with_progress(slot)
	var rec := MpProgressC.record(str(slot.get("uid", "")))
	row.erase("equip")
	var c := MpCharacterC.from_slot(row)
	var eq_v: Variant = rec.get("equip", null)
	if eq_v is Dictionary:
		for s in MpCharacterC.EQUIP_SLOTS:
			if not (eq_v as Dictionary).has(s):
				continue
			var id := str((eq_v as Dictionary).get(s, ""))
			if id == "":
				c.equip[s] = ""
			elif str(item(id).get("slot", "")) == s and can_wear(c.class_id, c.level, id):
				c.equip[s] = id
	return c


# --- laden en valideren -----------------------------------------------------------------------

static func _load() -> String:
	_items = {}
	_order = []
	_prices = {}
	if not FileAccess.file_exists(DATA_PATH):
		return "merchant_gear.json ontbreekt"
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (v is Dictionary):
		return "merchant_gear.json is geen object"
	var doc: Dictionary = v
	for key in ["source", "items_source", "prices_source", "sell_source"]:
		if str(doc.get(key, "")).strip_edges() == "":
			return "merchant_gear: %s ontbreekt" % key
	var pr_v: Variant = doc.get("prices", null)
	if not (pr_v is Dictionary):
		return "merchant_gear: prices ontbreekt"
	for t in SHOP_TIERS:
		var row_v: Variant = (pr_v as Dictionary).get(str(t), null)
		if not (row_v is Dictionary):
			return "merchant_gear: prices.%d ontbreekt" % t
		var row := {}
		for s in SLOT_ORDER:
			var p: Variant = (row_v as Dictionary).get(s, null)
			if not MpClassDataC._is_int(p) or int(p) <= 0:
				return "merchant_gear: prices.%d.%s ongeldig" % [t, s]
			row[s] = int(p)
		_prices[t] = row
	var sell_v: Variant = doc.get("sell", null)
	if not (sell_v is Dictionary):
		return "merchant_gear: sell ontbreekt"
	var sd: Dictionary = sell_v
	if not MpClassDataC._is_int(sd.get("percent", null)) or int(sd["percent"]) <= 0 or int(sd["percent"]) >= 100:
		return "merchant_gear: sell.percent ongeldig"
	_sell_percent = int(sd["percent"])
	_sell_min = maxi(1, int(sd.get("min", 1)) if MpClassDataC._is_int(sd.get("min", null)) else 1)
	_trade_delta = int(sd.get("trade_in_tier_delta", 1)) if MpClassDataC._is_int(sd.get("trade_in_tier_delta", null)) else 1
	var items_v: Variant = doc.get("items", null)
	if not (items_v is Array) or (items_v as Array).is_empty():
		return "merchant_gear: items ontbreekt"
	for it_v in items_v:
		if not (it_v is Dictionary):
			return "merchant_gear: item is geen object"
		var it: Dictionary = it_v
		var id := str(it.get("id", ""))
		if not id.begins_with("mp_") or not MpRewardRulesC._item_id_ok(id) or _items.has(id) or MpClassDataC.has_start_gear(id):
			return "merchant_gear: ongeldig of dubbel id '%s'" % id
		var slot := str(it.get("slot", ""))
		if not SLOT_ORDER.has(slot):
			return "merchant_gear: %s.slot '%s' onbekend" % [id, slot]
		if not MpClassDataC._is_int(it.get("tier", null)) or not SHOP_TIERS.has(int(it["tier"])):
			return "merchant_gear: %s.tier moet 2-5 zijn" % id
		var wie_v: Variant = it.get("wie", null)
		if not (wie_v is Array) or (wie_v as Array).is_empty() \
				or not (wie_v as Array).all(func(w): return MpClassDataC.CLASS_IDS.has(str(w))):
			return "merchant_gear: %s.wie moet klasse-ids bevatten" % id
		if str(it.get("naam", "")).strip_edges() == "":
			return "merchant_gear: %s mist naam" % id
		var out := {"name": str(it["naam"]), "slot": slot, "tier": int(it["tier"]),
			"wie": (wie_v as Array).map(func(w): return str(w))}
		for st in MpClassDataC.GEAR_STATS:
			if it.has(st):
				if not MpClassDataC._is_int(it[st]) or int(it[st]) < 0:
					return "merchant_gear: %s.%s is geen geheel getal >= 0" % [id, st]
				out[st] = int(it[st])
		if it.has("type"):
			out["type"] = str(it["type"])
		_items[id] = out
	var ids: Array = _items.keys()
	ids.sort_custom(func(a, b):
		var ta := int(_items[a]["tier"])
		var tb := int(_items[b]["tier"])
		if ta != tb:
			return ta < tb
		var sa := SLOT_ORDER.find(str(_items[a]["slot"]))
		var sb := SLOT_ORDER.find(str(_items[b]["slot"]))
		if sa != sb:
			return sa < sb
		return str(a) < str(b))
	for id in ids:
		_order.append(str(id))
	return ""

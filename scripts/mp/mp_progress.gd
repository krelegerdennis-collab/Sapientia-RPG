extends RefCounted
class_name MpProgress
## MP-split fase 6: persistente MP-voortgang per personage (uid) in user://mp/progress.json.
## Apart van characters.json: dat slot-schema (MpStore, zelfde 8 sleutels als legacy OnlineProfile) blijft ongewijzigd.
## Schrijft alleen na een geldige bundel, atomisch via MpStore (alleen user://mp/, nooit story-saves).
## Idempotent: de grant_key gaat in applied_grants; dezelfde bundel telt nooit twee keer (D9).
## colo_best[mode] (D16) staat naast best_floor[mode]; alleen een host-bundel zet hem (max).
## Fase 11 PR A: optionele sleutel `equip` {vak: gear-id}, alleen aanwezig na een merchant-opslag (save_shop).
## Oude saves zonder `equip` blijven geldig en gedragen zich als voorheen (startuitrusting). Zie PHASE11.md.

const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")

const PATH := MpStoreC.PROGRESS_PATH
const FORMAT_VERSION := 1
## Ruim boven RewardAck.MAX_PENDING (8): een resend valt altijd binnen dit venster.
const MAX_GRANTS := 64
const MAX_CHARS := 16

const STATUS_APPLIED := "applied"
const STATUS_DUPLICATE := "duplicate"
const STATUS_REJECTED := "rejected"
const STATUS_SAVE_FAILED := "save_failed"


static func empty_record() -> Dictionary:
	return {"level": 1, "exp": 0, "gold": 0, "bag": {}, "best_floor": {}, "colo_best": {}, "applied_grants": []}


## {ok, chars, reason}. Ontbreekt het bestand: ok + leeg. Corrupt: ok=false (dan schrijven we niet).
static func load_all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"ok": true, "chars": {}}
	# JSON.new().parse i.p.v. JSON.parse_string: een corrupt bestand is een verwachte toestand (ok=false), geen
	# engine-fout in de log ("Parse JSON failed").
	var json := JSON.new()
	var data: Variant = json.data if json.parse(FileAccess.get_file_as_string(PATH)) == OK else null
	if not (data is Dictionary) or int((data as Dictionary).get("version", 0)) != FORMAT_VERSION:
		return {"ok": false, "chars": {}, "reason": "corrupt"}
	var chars_v: Variant = (data as Dictionary).get("chars", {})
	if not (chars_v is Dictionary):
		return {"ok": false, "chars": {}, "reason": "corrupt"}
	var out := {}
	for uid in (chars_v as Dictionary).keys():
		var rec_v: Variant = (chars_v as Dictionary)[uid]
		if rec_v is Dictionary and _uid_ok(str(uid)):
			out[str(uid)] = _clean(rec_v)
	return {"ok": true, "chars": out}


static func record(uid: String) -> Dictionary:
	var all := load_all()
	var rec: Variant = (all["chars"] as Dictionary).get(uid.to_lower(), null)
	return (rec as Dictionary).duplicate(true) if rec is Dictionary else empty_record()


## Slot uit MpStore + de opgeslagen voortgang (level/exp/goud/tas/best_floor/colo_best). Kopie.
static func with_progress(slot: Dictionary) -> Dictionary:
	var out := slot.duplicate(true)
	var uid := str(slot.get("uid", "")).to_lower()
	if uid == "" or not FileAccess.file_exists(PATH):
		return out
	var rec := record(uid)
	for k in ["level", "exp", "gold", "bag", "best_floor", "colo_best"]:
		out[k] = rec[k]
	if rec.has("equip"):
		out["equip"] = wire_equip(str(slot.get("class", slot.get("class_id", ""))).to_lower(), int(rec["level"]), rec["equip"])
	return out


## Fase 11 PR A: uitrusting zoals hij over de lijn mag (stat-sleutel). Per vak alleen een id dat de host accepteert
## (MpClassData.gear_allowed); anders het startstuk van dat vak. Zo stuurt een gast nooit een sleutel die de host
## afkeurt (die zou hem op lv 1 zetten). Fase 11 PR B: MpClassData kent ook T2-T5 (merchant_gear.json), dus gekochte
## T2-T5 van de juiste klasse en tier gaat nu mee in de stat-sleutel; alleen wat de host weigert valt terug.
static func wire_equip(class_id: String, level: int, raw: Variant) -> Dictionary:
	var starter := {}
	for g in MpClassDataC.starter_gear(class_id):
		starter[str(MpClassDataC.gear(str(g)).get("slot", ""))] = str(g)
	var out := {}
	for s in MpCharacterC.EQUIP_SLOTS:
		var id := str((raw as Dictionary).get(s, "")) if raw is Dictionary else ""
		var ok := id != "" and MpClassDataC.gear_allowed(class_id, id, level) and str(MpClassDataC.gear(id).get("slot", "")) == s
		out[s] = id if ok else str(starter.get(s, ""))
	return out


## Fase 11 PR A: merchant-resultaat opslaan (goud, tas, uitrusting) voor dit personage. Level/exp/best_floor/
## colo_best/applied_grants blijven zoals ze waren. {status, record}. Corrupt bestand: niet schrijven.
static func save_shop(uid: String, c: MpCharacter) -> Dictionary:
	var clean := uid.strip_edges().to_lower()
	if not _uid_ok(clean) or c == null:
		return {"status": STATUS_REJECTED, "record": {}}
	var all := load_all()
	if not bool(all.get("ok", false)):
		return {"status": STATUS_SAVE_FAILED, "record": {}}
	var chars: Dictionary = all["chars"]
	if not chars.has(clean) and chars.size() >= MAX_CHARS:
		return {"status": STATUS_REJECTED, "record": {}}
	var rec: Dictionary = (chars.get(clean, empty_record()) as Dictionary).duplicate(true)
	rec["gold"] = clampi(c.gold, 0, MpRewardRulesC.MAX_GOLD_DELTA)
	var bag := MpCharacterC.new()
	for id in c.bag.keys():
		if MpRewardRulesC._item_id_ok(str(id)):
			bag.bag_add(str(id), int(c.bag[id]))
	rec["bag"] = bag.bag
	rec["equip"] = _clean_equip_for(c.class_id, c.level, c.equip)
	chars[clean] = rec
	if not _save(chars):
		return {"status": STATUS_SAVE_FAILED, "record": {}}
	return {"status": STATUS_APPLIED, "record": rec}


## Bundel toepassen (gast én host-eigen stoel). mp = MpRewardRules.read_mp(...) (ok=true).
## {status, record}. duplicate = al toegepast: niets schrijven, wel ACK.
static func apply(uid: String, mp: Dictionary, grant_key: String) -> Dictionary:
	var clean := uid.strip_edges().to_lower()
	if not _uid_ok(clean) or not bool(mp.get("ok", false)) or grant_key == "":
		return {"status": STATUS_REJECTED, "record": {}}
	var all := load_all()
	if not bool(all.get("ok", false)):
		return {"status": STATUS_SAVE_FAILED, "record": {}}
	var chars: Dictionary = all["chars"]
	var rec: Dictionary = (chars.get(clean, empty_record()) as Dictionary).duplicate(true)
	var grants: Array = rec["applied_grants"]
	if grants.has(grant_key):
		return {"status": STATUS_DUPLICATE, "record": rec}
	if not chars.has(clean) and chars.size() >= MAX_CHARS:
		return {"status": STATUS_REJECTED, "record": {}}
	var mode := str(mp["mode"])
	var gain := MpRewardRulesC.exp_gain(mode, int(rec["exp"]), int(mp["exp"]))
	rec["exp"] = int(rec["exp"]) + gain
	rec["level"] = maxi(int(rec["level"]), MpRewardRulesC.level_for_exp(int(rec["exp"])))
	rec["gold"] = mini(MpRewardRulesC.MAX_GOLD_DELTA, int(rec["gold"]) + int(mp["gold"]))
	var c := MpCharacterC.new()
	for id in (rec["bag"] as Dictionary).keys():
		c.bag_add(str(id), int(rec["bag"][id]))
	for id in (mp["items"] as Dictionary).keys():
		c.bag_add(str(id), int(mp["items"][id]))
	rec["bag"] = c.bag
	var bf: Dictionary = rec["best_floor"]
	bf[mode] = maxi(int(bf.get(mode, 0)), int(mp["floor"]))
	if int(mp.get("colo_wave", 0)) > 0:
		var cb: Dictionary = rec["colo_best"]
		cb[mode] = MpRewardRulesC.colo_best_after(int(cb.get(mode, 0)), int(mp["colo_wave"]))
	grants.append(grant_key)
	while grants.size() > MAX_GRANTS:
		grants.pop_front()
	chars[clean] = rec
	if not _save(chars):
		return {"status": STATUS_SAVE_FAILED, "record": {}}
	return {"status": STATUS_APPLIED, "record": rec}


static func _save(chars: Dictionary) -> bool:
	MpStoreC._ensure_mp_dir()
	return MpStoreC._schrijf_tekst(PATH, JSON.stringify({"version": FORMAT_VERSION, "chars": chars}, "  "))


static func _clean(raw: Dictionary) -> Dictionary:
	var rec := empty_record()
	rec["exp"] = clampi(_int(raw.get("exp", 0)), 0, MpCharacterC.exp_cap())
	rec["level"] = clampi(maxi(_int(raw.get("level", 1)), MpRewardRulesC.level_for_exp(int(rec["exp"]))), 1, MpCharacterC.LEVEL_CAP)
	rec["gold"] = clampi(_int(raw.get("gold", 0)), 0, MpRewardRulesC.MAX_GOLD_DELTA)
	var c := MpCharacterC.new()
	var bag_v: Variant = raw.get("bag", {})
	if bag_v is Dictionary:
		for id in (bag_v as Dictionary).keys():
			if MpRewardRulesC._item_id_ok(str(id)):
				c.bag_add(str(id), _int((bag_v as Dictionary)[id]))
	rec["bag"] = c.bag
	for key in ["best_floor", "colo_best"]:
		var src_v: Variant = raw.get(key, {})
		var dst := {}
		if src_v is Dictionary:
			for m in MpRewardRulesC.MODES:
				var top := MpRewardRulesC.floors(m) if key == "best_floor" else MpRewardRulesC.COLO_WAVE_COUNT
				var v := clampi(_int((src_v as Dictionary).get(m, 0)), 0, top)
				if v > 0:
					dst[m] = v
		rec[key] = dst
	var g_v: Variant = raw.get("applied_grants", [])
	var grants: Array = []
	if g_v is Array:
		for g in g_v:
			if g is String and (g as String).length() <= 32:
				grants.append(g)
	while grants.size() > MAX_GRANTS:
		grants.pop_front()
	rec["applied_grants"] = grants
	if raw.get("equip", null) is Dictionary:
		rec["equip"] = _clean_equip(raw["equip"])
	return rec


## Alleen de vorm: bekende vakken, id = geldige mp_-id. Bij het lezen (oude/corrupte saves) controleren
## MpMerchantRules.load_character en wire_equip klasse/tier bij gebruik.
static func _clean_equip(raw: Dictionary) -> Dictionary:
	var out := {}
	for s in MpCharacterC.EQUIP_SLOTS:
		var v: Variant = raw.get(s, "")
		if v is String and (v as String) == "" and raw.has(s):
			out[s] = ""
		elif v is String and (v as String).begins_with("mp_") and MpRewardRulesC._item_id_ok(v):
			out[s] = v
	return out


## save_shop (fase 11 PR B, review #637): naast de vorm ook vak, klasse en tier ≤ level (MpClassData.gear_allowed).
## Een vak dat niet past wordt niet opgeslagen; bij gebruik geldt dan het startstuk.
## Leeg vak (na unequip) wordt als "" bewaard, zodat load_character het leeg laat.
static func _clean_equip_for(class_id: String, level: int, raw: Dictionary) -> Dictionary:
	var out := {}
	for s in MpCharacterC.EQUIP_SLOTS:
		var id := str(raw.get(s, ""))
		if id == "":
			out[s] = ""
			continue
		if s in _clean_equip(raw) and MpClassDataC.gear_allowed(class_id, id, level) and str(MpClassDataC.gear(id).get("slot", "")) == s:
			out[s] = id
	return out


static func _uid_ok(uid: String) -> bool:
	if uid.length() < 4 or uid.length() > 32:
		return false
	for i in uid.length():
		var ch := uid.unicode_at(i)
		if not ((ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57)):
			return false
	return true


static func _int(v: Variant) -> int:
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return 0

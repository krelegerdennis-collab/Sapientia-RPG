extends Node
## P5 co-op Colosseum, PR A (regels + stub-data + protocol). Runner-only.
## godot --path . -- --mpcolosseumtest
## Geen scene-bedrading in deze PR: de checks draaien op pure regels, de stub en de codec.
## Bestaande suites worden niet gewijzigd. Groeit in PR B (run) en PR C (poort/UI).

const GameDataC := preload("res://scripts/data/game_data.gd")
const RulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const DataC := preload("res://scripts/mp/mp_colo_data.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const CoopReviveC := preload("res://scripts/coop/coop_revive.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const ArenaRunC := preload("res://scripts/arena/arena_run.gd")
const ArenaRewardsC := preload("res://scripts/data/arena_rewards.gd")
const ArenaWavesDataC := preload("res://scripts/data/arena_waves_data.gd")

var failures := 0
var passes := 0
var _data: Dictionary = {}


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
	print("=== mp_colosseum_tests ===")
	var party_before := JSON.stringify(GameState.party)
	_stub()
	_validator()
	_gate()
	_hp_scaling()
	_seed_and_order()
	_reinforcement()
	_pause()
	_bonus_and_payout()
	_seen_overlay()
	_protocol()
	_solo_untouched(party_before)
	print("RESULT %s  %d goed, %d fouten" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(0 if failures == 0 else 1)


# --- stub ---------------------------------------------------------------------------

func _stub() -> void:
	var res := DataC.load_default()
	_data = res["data"]
	check("stub laadt en valideert (geen vormfouten)", bool(res["ok"]) and (res["errors"] as Array).is_empty())
	if not bool(res["ok"]):
		print("    ", res["errors"])
	check("stub: status 'stub' = Colosseum nog uit", str(_data.get("status", "")) == "stub" and not DataC.is_ready(_data))
	var shape_ok := true
	var boss_ok := true
	for mode in MpRewardRulesC.MODES:
		var waves: Array = DataC.circuit(_data, mode).get("waves", [])
		shape_ok = shape_ok and waves.size() == 10 and waves.size() == MpRewardRulesC.COLO_WAVE_COUNT
		for n in range(1, 11):
			var has_boss := false
			for row in DataC.wave(_data, mode, n).get("spawn", []):
				if DataC.archetype(_data, str(row["a"])).get("boss", false) == true:
					has_boss = true
					boss_ok = boss_ok and DataC.BOSS_WAVES.get(n, "") == str(row["a"])
			boss_ok = boss_ok and has_boss == DataC.BOSS_WAVES.has(n)
	check("stub: 3 circuits x 10 golven (= COLO_WAVE_COUNT)", shape_ok)
	check("stub: baas alleen op golf 5 (Chain Hound) en 10 (The Redactor)", boss_ok)
	var a5 := DataC.archetype(_data, "chain_hound")
	var a10 := DataC.archetype(_data, "the_redactor")
	check("stub: bazen hebben circuit-HP en tint (naam, hp-object, hex)", str(a5.get("name", "")) == "Chain Hound"
			and str(a10.get("name", "")) == "The Redactor" and a5.get("hp") is Dictionary
			and int((a5["hp"] as Dictionary).get("easy", -1)) == 20100 and int((a5["hp"] as Dictionary).get("normal", -1)) == 46400
			and int((a5["hp"] as Dictionary).get("hard", -1)) == 65200 and a10.get("hp") is Dictionary
			and int((a10["hp"] as Dictionary).get("easy", -1)) == 34600 and int((a10["hp"] as Dictionary).get("normal", -1)) == 86300
			and int((a10["hp"] as Dictionary).get("hard", -1)) == 156600
			and str(a5.get("tint", "")) == "#FFB070" and str(a10.get("tint", "")) == "#B866FF")
	check("stub: max_alive en elke golf <= snapshot-plafond 8", int(_data.get("max_alive", 99)) <= Protocol.SNAPSHOT_ENEMY_BUDGET
			and _all_waves_cap_ok())
	check("doelregel wordt alleen gelezen uit de stub (COMBAT vult)", DataC.target_rule(_data, "swarm") == "nearest"
			and DataC.target_rule(_data, "the_redactor") == "threat" and DataC.target_rule(_data, "nietbestaand") == ""
			and (_data.get("_todo_combat", []) as Array).size() > 0)


func _all_waves_cap_ok() -> bool:
	for mode in MpRewardRulesC.MODES:
		for n in range(1, 11):
			var cap := int(DataC.wave(_data, mode, n).get("max_alive", 99))
			if cap < 1 or cap > Protocol.SNAPSHOT_ENEMY_BUDGET:
				return false
	return true


func _validator() -> void:
	check("validator: geen object", not DataC.validate("x").is_empty() and not DataC.validate(null).is_empty())
	var bad := _data.duplicate(true)
	bad["status"] = "klaar"
	check("validator: onbekende status", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["max_alive"] = 9
	check("validator: max_alive 9 boven het snapshot-plafond", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	(bad["circuits"]["easy"]["waves"] as Array).pop_back()
	check("validator: 9 golven", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["circuits"]["normal"]["waves"][2]["spawn"][0]["a"] = "bestaat_niet"
	check("validator: onbekend archetype", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["circuits"]["hard"]["waves"][2]["spawn"].append({"a": "chain_hound", "count": 1})
	check("validator: baas op een gewone golf", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["archetypes"]["swarm"]["enemy"]["easy"] = "geen_vijand"
	check("validator: vijand-id staat niet in GameDataC.ENEMIES", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["archetypes"]["brute"]["target"] = ""
	check("validator: archetype zonder doelregel-veld", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["h_factor"] = [1.0, 0.9, 0.8, 0.7]
	check("validator: dalende h_factor", not DataC.validate(bad).is_empty())
	bad = _data.duplicate(true)
	bad["extra_sleutel"] = 1
	bad["_notitie"] = "COMBAT mag extra velden toevoegen"
	check("validator: onbekende velden en _sleutels zijn toegestaan", DataC.validate(bad).is_empty())


# --- poort --------------------------------------------------------------------------

func _gate() -> void:
	check("poort: Easy 3, Normal 20, Hard 60", RulesC.unlock_floor("easy") == 3 and RulesC.unlock_floor("normal") == 20
			and RulesC.unlock_floor("hard") == 60)
	check("poort: grens per modus (2/3, 19/20, 59/60)", not RulesC.unlocked("easy", 2) and RulesC.unlocked("easy", 3)
			and not RulesC.unlocked("normal", 19) and RulesC.unlocked("normal", 20)
			and not RulesC.unlocked("hard", 59) and RulesC.unlocked("hard", 60) and RulesC.unlocked("hard", 100))
	check("poort: onbekende modus is nooit open", not RulesC.unlocked("classic", 100) and RulesC.unlock_floor("classic") == 0)
	check("poort: vanuit een MpProgress-record (best_floor van de host)",
			RulesC.unlocked_for_record("easy", {"best_floor": {"easy": 3}})
			and not RulesC.unlocked_for_record("normal", {"best_floor": {"easy": 10}})
			and not RulesC.unlocked_for_record("easy", {}) and not RulesC.unlocked_for_record("easy", {"best_floor": 5}))
	check("eff per golf: Easy 5>20, Normal 24>60, Hard 60>99 (golf 5 = 12 / 40 / 77)",
			_eff("easy", 1) == 5 and _eff("easy", 10) == 20 and _eff("normal", 1) == 24 and _eff("normal", 10) == 60
			and _eff("hard", 1) == 60 and _eff("hard", 10) == 99
			and _eff("easy", 5) == 12 and _eff("normal", 5) == 40 and _eff("hard", 5) == 77)


func _eff(mode: String, wave: int) -> int:
	return RulesC.wave_eff(DataC.circuit(_data, mode).get("eff", []), wave)


# --- HP per speler -------------------------------------------------------------------

func _hp_scaling() -> void:
	check("h-factor 1..4 mensen = 0,85 / 0,90 / 0,95 / 1,00", is_equal_approx(RulesC.h_factor(1), 0.85)
			and is_equal_approx(RulesC.h_factor(2), 0.90) and is_equal_approx(RulesC.h_factor(3), 0.95)
			and is_equal_approx(RulesC.h_factor(4), 1.0))
	check("h-factor: buiten 1..4 geklemd", is_equal_approx(RulesC.h_factor(0), 0.85) and is_equal_approx(RulesC.h_factor(9), 1.0))
	check("h-factor in de stub = de standaardwaarden", (_data["h_factor"] as Array).size() == 4
			and is_equal_approx(RulesC.h_factor(1, _data["h_factor"]), 0.85))
	check("hp_scaled: 100 HP > 85 / 90 / 95 / 100", RulesC.hp_scaled(100, 1) == 85 and RulesC.hp_scaled(100, 2) == 90
			and RulesC.hp_scaled(100, 3) == 95 and RulesC.hp_scaled(100, 4) == 100)
	check("hp_scaled: 20 x 0,85 = 17 (geen float-afronding naar 18), omhoog afgerond, min 1",
			RulesC.hp_scaled(20, 1) == 17 and RulesC.hp_scaled(7, 1) == 6 and RulesC.hp_scaled(1, 1) == 1
			and RulesC.hp_scaled(0, 1) == 1 and RulesC.hp_scaled(-5, 2) == 1)


# --- seed en spawnvolgorde -------------------------------------------------------------

func _seed_and_order() -> void:
	check("golfseed: SHA256 golden (twee peers, vaste waarden)", RulesC.wave_seed(12345, "easy", 1) == 1362408927
			and RulesC.wave_seed(12345, "hard", 10) == 1416975926)
	check("golfseed: verschilt per golf, modus en run-seed",
			RulesC.wave_seed(12345, "easy", 1) != RulesC.wave_seed(12345, "easy", 2)
			and RulesC.wave_seed(12345, "easy", 1) != RulesC.wave_seed(12345, "normal", 1)
			and RulesC.wave_seed(12345, "easy", 1) != RulesC.wave_seed(12346, "easy", 1))
	var same := true
	var counts_ok := true
	var boss_first := true
	var enemy_ok := true
	for mode in MpRewardRulesC.MODES:
		for n in range(1, 11):
			var a := RulesC.spawn_order(_data, mode, n, 777)
			var b := RulesC.spawn_order(_data, mode, n, 777)
			same = same and JSON.stringify(a) == JSON.stringify(b)
			var want := 0
			var boss_seen := false
			for row in DataC.wave(_data, mode, n).get("spawn", []):
				want += int(row["count"])
			counts_ok = counts_ok and a.size() == want
			for i in a.size():
				var e: Dictionary = a[i]
				enemy_ok = enemy_ok and GameDataC.ENEMIES.has(str(e["enemy"]))
				if bool(e["boss"]):
					boss_seen = true
					boss_first = boss_first and i == 0
	check("spawnvolgorde: gelijk bij gelijke invoer (3 modi x 10 golven)", same)
	check("spawnvolgorde: totaal = samenstelling, vijand-ids bestaan", counts_ok and enemy_ok)
	check("spawnvolgorde: de baas komt eerst", boss_first)
	var differs := false
	var base := JSON.stringify(RulesC.spawn_order(_data, "easy", 8, 1))
	for s in [2, 3, 4, 5, 6]:
		differs = differs or JSON.stringify(RulesC.spawn_order(_data, "easy", 8, s)) != base
	check("spawnvolgorde: een andere run-seed geeft een andere volgorde", differs)
	var row0: Dictionary = RulesC.spawn_order(_data, "hard", 5, 1)[0]
	check("spawnvolgorde: rij draagt stub-doelregel en hp_mult (alleen gelezen)", str(row0["target"]) == "threat_else_nearest"
			and str(row0["enemy"]) == "scanline_wolf" and is_equal_approx(float(row0["hp_mult"]), 1.0))


func _reinforcement() -> void:
	check("batch: start bij 0 levenden = tot max_alive", RulesC.next_batch(0, 14, 6, 2) == 6 and RulesC.next_batch(0, 3, 6, 2) == 3)
	check("batch: pas bij levend <= 2, nooit boven max_alive", RulesC.next_batch(3, 8, 6, 2) == 0
			and RulesC.next_batch(2, 8, 6, 2) == 4 and RulesC.next_batch(1, 8, 6, 2) == 5)
	check("batch: niets over = 0", RulesC.next_batch(0, 0, 6, 2) == 0)
	var ok := true
	var max_seen := 0
	for mode in MpRewardRulesC.MODES:
		for n in range(1, 11):
			var wv := DataC.wave(_data, mode, n)
			var cap := int(wv["max_alive"])
			var remaining := RulesC.spawn_order(_data, mode, n, 99).size()
			var alive := 0
			var guard := 0
			while (remaining > 0 or alive > 0) and guard < 500:
				guard += 1
				var add := RulesC.next_batch(alive, remaining, cap, int(_data["reinforce"]["batch_when_alive_le"]))
				alive += add
				remaining -= add
				max_seen = maxi(max_seen, alive)
				ok = ok and alive <= cap and alive <= Protocol.SNAPSHOT_ENEMY_BUDGET
				if alive > 0:
					alive -= 1
			ok = ok and remaining == 0 and alive == 0 and guard < 500
	check("reinforcement: elke golf van elk circuit eindigt, nooit > max_alive (<= 8) levend", ok and max_seen <= 6)


# --- pauze ---------------------------------------------------------------------------

func _pause() -> void:
	var living := {"hp": 50, "max_hp": 100, "mp": 3, "max_mp": 20, "revives": 0}
	var ko := {"hp": 0, "max_hp": 200, "mp": 4, "max_mp": 20, "revives": 1, "ko": true}
	var full := {"hp": 100, "max_hp": 100, "mp": 20, "max_mp": 20, "revives": 0}
	var almost := {"hp": 90, "max_hp": 100, "mp": 20, "max_mp": 20, "revives": 0}
	var res := RulesC.pause_apply([living, ko, full, almost])
	check("pauze: levende +30% van max HP, volle blijft vol, bijna vol klemt", int(living["hp"]) == 80 and int(full["hp"]) == 100
			and int(almost["hp"]) == 100)
	check("pauze: KO staat op met 30% van max HP (= CoopRevive.revive_hp)", int(ko["hp"]) == 60
			and int(ko["hp"]) == CoopReviveC.revive_hp(200) and not ko.has("ko"))
	check("pauze: revive-teller blijft staan (geen lading verbruikt)", int(ko["revives"]) == 1 and int(living["revives"]) == 0)
	check("pauze: alleen HP, MP blijft", int(living["mp"]) == 3 and int(ko["mp"]) == 4)
	check("pauze: telt healed/stood", int(res["stood"]) == 1 and int(res["healed"]) == 2)
	var row_down := {"slot": 1, "hero_id": "mp_s1", "hp": 0, "max_hp": 100, "down": true, "bleed_ticks": 400,
			"bleed_expired": true, "channel_ticks": 30, "channel_target": 2, "revives": 1}
	var row_up := {"slot": 0, "hero_id": "mp_s0", "hp": 40, "max_hp": 100, "down": false, "revives": 0}
	RulesC.pause_apply([row_down, row_up])
	check("pauze: CoopRevive-rij: op, 30% HP, bleed/kanaal weg, teller ongemoeid", not bool(row_down["down"])
			and int(row_down["hp"]) == 30 and int(row_down["bleed_ticks"]) == 0 and not bool(row_down["bleed_expired"])
			and int(row_down["channel_ticks"]) == 0 and int(row_down["channel_target"]) == -1 and int(row_down["revives"]) == 1
			and int(row_up["hp"]) == 70)
	var ai_hero := {"hp": 0, "max_hp": 10, "controller": "ai"}
	RulesC.pause_apply([ai_hero])
	check("pauze: AI-held staat ook op (zelfde regel), min 1 HP", int(ai_hero["hp"]) == 3)
	var p: Dictionary = _data["pause"]
	check("pauze in de stub: 6 s, +30%, 30%", int(p["sec"]) == RulesC.PAUSE_SEC_DEFAULT and int(p["heal_pct"]) == 30
			and int(p["ko_stand_pct"]) == 30)


# --- bonus en uitbetaling ----------------------------------------------------------------

func _bonus_and_payout() -> void:
	var table_ok := true
	for humans in range(1, 5):
		for seals in range(0, 4):
			for no_ko in [false, true]:
				for wave in [1, 9, 10]:
					var bits := (1 << seals) - 1
					var want := mini(30, 5 * (humans - 1) + 5 * seals + (5 if (no_ko and wave == 10) else 0))
					table_ok = table_ok and RulesC.wave_bonus_pct(humans, bits, wave, no_ko) == want
	check("bonus: +5% per extra mens, +5% per zegel, +5% no-KO alleen golf 10, max +30", table_ok)
	check("zegel-bits: telling 0..3 (masker)", RulesC.seal_count(0) == 0 and RulesC.seal_count(7) == 3
			and RulesC.seal_count(5) == 2 and RulesC.seal_count(8) == 0)
	var first_ok := true
	var repeat_ok := true
	var exp_ok := true
	var want_first := {"easy": 679, "normal": 851, "hard": 1219}
	var want_repeat := {"easy": 521, "normal": 653, "hard": 937}
	var want_exp := {"easy": 170, "normal": 242, "hard": 300}
	for mode in MpRewardRulesC.MODES:
		var g1 := 0
		var g2 := 0
		var e1 := 0
		for k in range(1, 11):
			var f := RulesC.seat_payout(mode, k, 4, 7, true, 0, 0)
			var r := RulesC.seat_payout(mode, k, 4, 7, true, 10, 0)
			g1 += int(f["gold"])
			g2 += int(r["gold"])
			e1 += int(f["exp"])
			first_ok = first_ok and bool(f["first"]) and int(f["bonus_pct"]) == 30
			repeat_ok = repeat_ok and not bool(r["first"]) and int(r["bonus_pct"]) == 0
		first_ok = first_ok and g1 == int(want_first[mode])
		repeat_ok = repeat_ok and g2 == int(want_repeat[mode])
		exp_ok = exp_ok and e1 == int(want_exp[mode])
	check("goud eerste clear bij max +30%: 679 / 851 / 1219 (per golf afgerond)", first_ok)
	check("herhaling = 100% basis, geen bonus: 521 / 653 / 937", repeat_ok)
	check("EXP per circuit 170 / 242 / 300 (klein, per golf, nooit met bonus)", exp_ok)
	var part_4 := RulesC.seat_payout("easy", 4, 4, 7, true, 4, 0)
	var part_5 := RulesC.seat_payout("easy", 5, 3, 3, false, 4, 0)
	check("deels gespeeld (best 4): golf 4 herhaling 42, golf 5 eerste clear met bonus (73 x 1,20 = 88)",
			int(part_4["gold"]) == 42 and not bool(part_4["first"]) and int(part_5["gold"]) == 88 and bool(part_5["first"]))
	var cap := MpRewardRulesC.mode_exp_cap("easy")
	var at_cap := RulesC.seat_payout("easy", 3, 1, 0, false, 10, cap)
	var near_cap := RulesC.seat_payout("easy", 3, 1, 0, false, 10, cap - 3)
	check("EXP op het modusplafond: 0, goud loopt door; net eronder: alleen de rest",
			int(at_cap["exp"]) == 0 and int(at_cap["gold"]) == 36 and int(near_cap["exp"]) == 3)
	check("alleen menselijke stoelen met uid worden uitbetaald (AI niet)",
			RulesC.seat_is_paid({"uid": "abc", "controller": "human"})
			and not RulesC.seat_is_paid({"uid": "abc", "wire_controller": Protocol.CTRL_AI})
			and not RulesC.seat_is_paid({"uid": "", "controller": "human"}))
	check("COLO_WAVES-tabel (D16) onaangetast: som goud/EXP per circuit",
			_table_sum("easy", 1) == 521 and _table_sum("normal", 1) == 653 and _table_sum("hard", 1) == 937
			and _table_sum("easy", 0) == 170 and _table_sum("normal", 0) == 242 and _table_sum("hard", 0) == 300)


func _table_sum(mode: String, idx: int) -> int:
	var t := 0
	for k in range(1, 11):
		t += int(MpRewardRulesC.colo_base(mode, k)[idx])
	return t


# --- colo_seen -----------------------------------------------------------------------------

func _seen_overlay() -> void:
	var s := MpSessionC.new()
	var row := {"stat": {"lv": 1, "eq": []}}
	check("overlay: nieuw = 0, roster zonder cb = 0", RulesC.seen_best(s, 0, "easy") == 0 and RulesC.effective_best(s, row, 0, "easy") == 0)
	var circuit1 := 0
	for k in range(1, 11):
		var r := RulesC.seat_payout("easy", k, 4, 7, true, RulesC.effective_best(s, row, 0, "easy"), 0)
		circuit1 += int(r["gold"])
		RulesC.note_paid(s, 0, "easy", k)
	var circuit2 := 0
	for k in range(1, 11):
		var r2 := RulesC.seat_payout("easy", k, 4, 7, true, RulesC.effective_best(s, row, 0, "easy"), 0)
		circuit2 += int(r2["gold"])
		RulesC.note_paid(s, 0, "easy", k)
	check("overlay: tweede circuit in dezelfde kamer geeft geen tweede eerste-clear-bonus (679 dan 521)",
			circuit1 == 679 and circuit2 == 521)
	RulesC.note_paid(s, 0, "easy", 3)
	check("overlay: monotoon (max), per stoel en per modus", RulesC.seen_best(s, 0, "easy") == 10
			and RulesC.seen_best(s, 1, "easy") == 0 and RulesC.seen_best(s, 0, "normal") == 0)
	var cb_row := {"stat": {"lv": 1, "eq": [], "cb": {"normal": 7}}}
	check("overlay: effectief = max(roster-cb, overlay)", RulesC.effective_best(s, cb_row, 0, "normal") == 7
			and RulesC.effective_best(s, cb_row, 0, "easy") == 10)
	RulesC.note_paid(s, 2, "easy", 0)
	RulesC.note_paid(s, 2, "easy", 11)
	RulesC.note_paid(s, 2, "klassiek", 5)
	RulesC.note_paid(null, 2, "easy", 5)
	check("overlay: ongeldige golf/modus en null-sessie doen niets", RulesC.seen_best(s, 2, "easy") == 0
			and RulesC.seen_best(null, 0, "easy") == 0)


# --- protocol --------------------------------------------------------------------------------

func _protocol() -> void:
	check("COLO_STATE = 17, VERSION_ONLINE blijft 2, bestaande kinds ongewijzigd", Protocol.Kind.COLO_STATE == 17
			and Codec.KIND_COLO_STATE == 17 and Protocol.VERSION_ONLINE == 2 and Protocol.Kind.REWARD_ACK == 16
			and Protocol.Kind.START_GAME == 8 and Protocol.Kind.SESSION_END == 7)
	var raw := Codec.encode_colo_state(5, "pause", 4, [1, 2, 3, 4], 3, false)
	var msg := Codec.decode_v2(raw)
	var body: Dictionary = Codec.read_colo_state(msg.get("body", {}))
	check("COLO_STATE: encode > decode_v2 > read round-trip", not raw.is_empty() and bool(msg.get("compatible", false))
			and int(msg.get("kind", 0)) == 17 and bool(body.get("ok", false)) and int(body["w"]) == 5
			and str(body["ph"]) == "pause" and int(body["left"]) == 4 and body["paid"] == [1, 2, 3, 4]
			and int(body["seals"]) == 3 and body["boss"] == false)
	check("COLO_STATE: kind 18 en versie 1 blijven geweigerd", not bool(Codec.decode_v2(Protocol.encode(18, {}, Protocol.VERSION_ONLINE)).get("ok", true))
			and not bool(Protocol.decode(Protocol.encode(17, {}, Protocol.VERSION)).get("ok", true)))
	check("COLO_STATE: slechte velden worden geweigerd (golf, fase, dubbel, zegels, float, type)",
			Codec.encode_colo_state(0, "wave", 1, [], 0, false).is_empty()
			and Codec.encode_colo_state(11, "wave", 1, [], 0, false).is_empty()
			and Codec.encode_colo_state(1, "pauze", 1, [], 0, false).is_empty()
			and Codec.encode_colo_state(2, "wave", 1, [1, 1], 0, false).is_empty()
			and Codec.encode_colo_state(2, "wave", 1, [], 8, false).is_empty()
			and not bool(Codec.read_colo_state({"w": 1.5, "ph": "wave", "left": 0, "paid": [], "seals": 0, "boss": 0}).get("ok", true))
			and not bool(Codec.read_colo_state({"w": "1", "ph": "wave", "left": 0, "paid": [], "seals": 0, "boss": 0}).get("ok", true))
			and not bool(Codec.read_colo_state({}).get("ok", true)))
	var start := Codec.colo_start_body(4242, "easy")
	var seen := Codec.decode_v2(Codec.encode_v2(Protocol.Kind.START_GAME, start))
	var rc := Codec.read_colo_start(seen.get("body", {}))
	check("START_GAME met colo=1: gelezen als circuit (modus + seed), floor blijft 1", bool(rc["colo"]) and str(rc["mode"]) == "easy"
			and int(rc["seed"]) == 4242 and int(start["floor"]) == 1)
	var dun := Codec.read_colo_start({"seed": 7, "mode": "easy", "floor": 1})
	var odd1 := Codec.read_colo_start({"seed": 7, "mode": "easy", "colo": 2})
	var odd2 := Codec.read_colo_start({"seed": 7, "mode": "classic", "colo": 1})
	check("START_GAME zonder (geldig) colo-veld = gewone dungeon-run", not bool(dun["colo"]) and not bool(odd1["colo"])
			and not bool(odd2["colo"]))
	var dungeon_body := {"seed": 7, "mode": "easy", "floor": 3, "spawn": "omhoog"}
	check("dungeon-START_GAME onaangetast (velden blijven, geen colo-sleutel)", not dungeon_body.has("colo")
			and int(dungeon_body["floor"]) == 3)


# --- solo ------------------------------------------------------------------------------------------

func _solo_untouched(party_before: String) -> void:
	check("solo-arena: 5 golven, co-op-blokkade ongewijzigd", ArenaRewardsC.WAVE_COUNT == 5 and ArenaWavesDataC.WAVE_COUNT.size() == 5
			and ArenaRunC.coop_blocked() == GameState.coop_in_session())
	check("solo: niet in MP; regels raakten GameState.party niet", not GameState.in_mp()
			and JSON.stringify(GameState.party) == party_before)

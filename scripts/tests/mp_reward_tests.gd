extends Node
## MP-split fase 6: beloningen (PLAN §5/§6, D8/D9/D15/D16). Runner-only.
## Regels P8 (alle 160 vloerbudgetten gelijk aan p8_voorstel.csv), modusplafond, live level-up,
## run-ledger, bundel + ACK per vloer, idempotent (grant_key), disconnect (§6), D16 Colosseum-goud,
## story-goud onaangetast.
## godot --path . -- --mprewardtest

const RulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const LevelC := preload("res://scripts/mp/mp_level.gd")
const LedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const ProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const GameDataC := preload("res://scripts/data/game_data.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const RewardAckScript := preload("res://scripts/net/reward_ack.gd")
const LobbyScript := preload("res://scripts/net/lan_lobby.gd")
const LobbyScreen := preload("res://scripts/ui/coop_lobby_screen.gd")
const SomArenaScript := preload("res://scripts/som/som_arena.gd")
const RunC := preload("res://scripts/online/online_dls_run.gd")

## p8_voorstel.csv kolom exp_budget_vloer (RPG COMBAT, D15). Bron: proposals/bijlagen/p8_curve.py.
const P8_BUDGET := {
	"easy": "176,58,67,75,128,96,104,113,121,129",
	"normal": "150,26,58,32,34,36,39,83,45,47,49,51,108,57,59,62,64,133,70,72,74,76,158,82,84,87,179,93,95,97,99,204,105,107,109,112,229,118,120,122,124,254,130,132,134,137,279,143,145,147",
	"hard": "150,26,28,30,32,34,36,39,41,43,45,47,49,51,53,55,57,59,62,64,66,68,70,72,74,76,78,80,82,84,87,89,91,93,95,97,99,101,103,105,107,109,112,114,116,118,120,122,124,126,128,130,132,134,137,139,141,143,145,147,149,151,153,155,157,160,162,164,166,168,170,172,174,176,178,180,182,185,187,189,191,193,195,197,199,201,203,205,207,210,212,214,216,218,220,222,224,226,228,0",
}
const P8_TOTAL := {"easy": 1067, "normal": 5250, "hard": 12614}

const UID_HOST := "aa11bb22"
const UID_GUEST := "cc33dd44"

var failures := 0
var passes := 0
var _saved_progress: PackedByteArray = PackedByteArray()
var _had_progress := false
var _handled: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _backup_progress() -> void:
	_had_progress = FileAccess.file_exists(ProgressC.PATH)
	if _had_progress:
		_saved_progress = FileAccess.get_file_as_bytes(ProgressC.PATH)
	MpStoreC._verwijder(ProgressC.PATH)


func _restore_progress() -> void:
	MpStoreC._verwijder(ProgressC.PATH)
	if _had_progress:
		MpStoreC._schrijf_bytes(ProgressC.PATH, _saved_progress)


func _session(classes: Array) -> MpSession:
	var s: MpSession = MpSessionC.new()
	for i in classes.size():
		s.set_seat_hero(i, BuilderC.build_hero(i, str(classes[i]), "P%d" % i, BuilderC.starter_key(str(classes[i]))), i == 0)
	return s


func _mp(mode: String, f: int, exp: int, gold: int, items := {}, lv := 1, wave := 0) -> Dictionary:
	return RulesC.read_mp({"mode": mode, "floor": f, "exp": exp, "gold": gold, "items": items, "level": lv, "colo_wave": wave})


# --- P8-regels ------------------------------------------------------------------

func _rules() -> void:
	for mode in RulesC.MODES:
		var want: PackedStringArray = str(P8_BUDGET[mode]).split(",")
		var same := want.size() == RulesC.floors(mode)
		var total := 0
		var first_bad := ""
		for i in want.size():
			var b := RulesC.floor_budget(mode, i + 1)
			total += b
			if b != int(want[i]):
				same = false
				if first_bad == "":
					first_bad = " (vloer %d: %d ≠ %s)" % [i + 1, b, want[i]]
		check("P8 %s: alle vloerbudgetten = p8_voorstel.csv%s" % [mode, first_bad], same)
		check("P8 %s: totaal %d" % [mode, int(P8_TOTAL[mode])], total == int(P8_TOTAL[mode]))
	check("MP-eff Easy vloer 5 = 9", RulesC.eff_mp("easy", 5) == 9)
	check("MP-eff Normal vloer 50 = 60", RulesC.eff_mp("normal", 50) == 60)
	check("MP-eff Hard = vloer", RulesC.eff_mp("hard", 37) == 37)
	check("L*(1) = lv 1", is_equal_approx(RulesC.l_star(1), 1.0))
	check("L*(100) = cap 30", is_equal_approx(RulesC.l_star(100), 30.0) and is_equal_approx(RulesC.l_star(140), 30.0))
	check("buiten de modus: budget 0", RulesC.floor_budget("easy", 11) == 0 and RulesC.floor_budget("x", 1) == 0)
	check("modusplafond Easy 10 / Normal 20 / Hard 30", RulesC.mode_level_cap("easy") == 10
			and RulesC.mode_level_cap("normal") == 20 and RulesC.mode_level_cap("hard") == 30)
	check("EXP-plafond Easy = exp_for_level(10) = 1215", RulesC.mode_exp_cap("easy") == 1215)
	check("gewone vloer: budget gelijk per kill (176/4 = 44)", RulesC.kill_exp("easy", 1, 4, false) == 44)
	check("baasvloer Easy 10: baas 40% = 52 (csv exp_baas)", RulesC.kill_exp("easy", 10, 5, true) == 52)
	check("baasvloer Easy 10: troep 60%/n (129·0,6/5 = 15)", RulesC.kill_exp("easy", 10, 5, false) == 15)
	check("goud per kill = 70% van het kill-aandeel (44 → 31)", RulesC.kill_gold("easy", 1, 4, false) == 31)
	check("kisten-deel 30% bij vloer-clear (176 → 53)", RulesC.floor_clear_gold("easy", 1) == 53)
	check("boven het modusplafond: 0 EXP", RulesC.exp_gain("easy", 1215, 500) == 0)
	check("vlak onder het plafond: rest", RulesC.exp_gain("easy", 1200, 500) == 15)
	check("boven het plafond: goud loopt door", RulesC.kill_gold("normal", 30, 3, false) > 0)
	check("Hard: cap 30 = 12615", RulesC.exp_gain("hard", 12600, 999) == 15)
	check("level_for_exp(1215) = 10", RulesC.level_for_exp(1215) == 10 and RulesC.level_for_exp(1214) == 9)


# --- D16 Colosseum-goud ---------------------------------------------------------

func _colo() -> void:
	for mode in RulesC.MODES:
		var e := 0
		var g := 0
		for k in range(1, 11):
			var row := RulesC.colo_base(mode, k)
			e += int(row[0])
			g += int(row[1])
		var want: Array = {"easy": [170, 521], "normal": [242, 653], "hard": [300, 937]}[mode]
		check("P5 §9.3 %s: som %d EXP / %d goud" % [mode, want[0], want[1]], e == int(want[0]) and g == int(want[1]))
	check("bonus: 1 mens, geen zegel, KO = 0%", RulesC.colo_bonus_pct(1, 0, false) == 0)
	check("bonus: +5% per extra mens", RulesC.colo_bonus_pct(3, 0, false) == 10)
	check("bonus: +5% per zegel en no-KO", RulesC.colo_bonus_pct(1, 2, true) == 15)
	check("bonus max +30%", RulesC.colo_bonus_pct(4, 4, true) == 30)
	var first := RulesC.colo_wave_reward("easy", 10, 0, 30, 0)
	check("eerste clear golf 10 Easy: 115 × 1,3 = 150 goud", int(first["gold"]) == 150 and bool(first["first"]))
	check("EXP nooit met bonus (22)", int(first["exp"]) == 22)
	var again := RulesC.colo_wave_reward("easy", 10, 10, 30, 0)
	check("herhaling: 100% basis, geen bonus", int(again["gold"]) == 115 and int(again["bonus_pct"]) == 0)
	var lower := RulesC.colo_wave_reward("easy", 4, 4, 30, 0)
	check("golf k = colo_best: geen bonus (k > colo_best nodig)", int(lower["gold"]) == 42)
	var higher := RulesC.colo_wave_reward("easy", 5, 4, 20, 0)
	check("golf k > colo_best: bonus (73 × 1,2 = 88)", int(higher["gold"]) == 88)
	check("EXP op plafond: 0, goud blijft", int(RulesC.colo_wave_reward("easy", 3, 10, 0, 1215)["exp"]) == 0
			and int(RulesC.colo_wave_reward("easy", 3, 10, 0, 1215)["gold"]) == 36)
	check("na ACK: colo_best = max", RulesC.colo_best_after(4, 6) == 6 and RulesC.colo_best_after(7, 3) == 7)
	# D16: afronding per golf (besloten door RPG FORGE). P5-tabel rondde de som één keer: 677 / 849 / 1218.
	const FIRST_CLEAR := {"easy": 679, "normal": 851, "hard": 1219}
	const BASE_GOLD := {"easy": 521, "normal": 653, "hard": 937}
	for mode in RulesC.MODES:
		var first_total := 0
		var repeat_total := 0
		for k in range(1, 11):
			first_total += int(RulesC.colo_wave_reward(mode, k, 0, 30, 0)["gold"])
			# colo_best al op 10: elke golf k ≤ 10 is herhaling, 100% basis, geen bonus.
			repeat_total += int(RulesC.colo_wave_reward(mode, k, 10, 30, 0)["gold"])
		check("%s eerste clear +30%% per golf = %d" % [mode, int(FIRST_CLEAR[mode])], first_total == int(FIRST_CLEAR[mode]))
		check("%s herhaling: 100%% basis, geen bonus (%d)" % [mode, int(BASE_GOLD[mode])], repeat_total == int(BASE_GOLD[mode]))
	# De host leest colo_best uit de roster; de stat-sleutel klemt (gast kan geen 99 sturen).
	var key := MpStatKeyC.sanitize("warrior", {"lv": 3, "eq": [], "cb": {"easy": 99, "normal": 4, "zzz": 5}})
	check("stat-sleutel: cb geklemd op 10, onbekende modus weg", key.get("cb", {}) == {"easy": 10, "normal": 4})
	check("roster → colo_best (host)", RulesC.colo_best_from_row({"stat": key}, "easy") == 10
			and RulesC.colo_best_from_row({"stat": key}, "hard") == 0)
	check("stat-sleutel zonder cb blijft {lv, eq}", MpStatKeyC.sanitize("warrior", {"lv": 2, "eq": []}).keys().size() == 2)
	var c := MpCharacterC.from_slot({"class": "mage", "colo_best": {"normal": 3}})
	check("MpCharacter.colo_best → stat-sleutel cb", c.stat_key().get("cb", {}) == {"normal": 3})
	check("nieuw personage: geen cb in de sleutel", not MpCharacterC.from_slot({"class": "mage"}).stat_key().has("cb"))


# --- live level-up (D8) ---------------------------------------------------------

func _level() -> void:
	check("klasse-data geladen", MpClassDataC.ensure_loaded())
	var h := BuilderC.build_hero(0, "warrior", "Ann", BuilderC.starter_key("warrior"))
	var hp0 := int(h["max_hp"])
	h["hp"] = hp0 - 5
	var res := LevelC.grant_exp(h, 176, "easy")
	var ref := BuilderC.build_hero(0, "warrior", "Ann", {"lv": 4, "eq": BuilderC.starter_key("warrior")["eq"]})
	check("176 EXP (vloer 1) → lv 4", int(h["level"]) == 4 and int(res["levels"]) == 3)
	check("stats = tabel lv 4 (gelijk aan builder)", int(h["max_hp"]) == int(ref["max_hp"]) and int(h["atk"]) == int(ref["atk"])
			and int(h["def"]) == int(ref["def"]) and int(h["max_mp"]) == int(ref["max_mp"]))
	check("hp stijgt met het verschil", int(h["hp"]) == hp0 - 5 + (int(h["max_hp"]) - hp0))
	check("level-up melding", (res["messages"] as Array).size() == 3 and str(res["messages"][0]) == "Ann is now level 2!")
	check("skills van lv 4", h["skills"] == MpClassDataC.skill_ids_at("warrior", 4))
	# Interface 5b (P5b_SPEC I6-1): sync_hero geeft nieuw ontgrendelde ids, idempotent.
	var u := BuilderC.build_hero(0, "mage", "Mo", BuilderC.starter_key("mage"))
	var ur := LevelC.grant_exp(u, GameDataC.exp_for_level(6), "normal")
	check("level-up lv 1 → 6: nieuw ontgrendeld = [vonkstoot]", int(u["level"]) == 6 and ur["unlocked"] == ["vonkstoot"])
	check("sync_hero idempotent: tweede keer []", BuilderC.sync_hero(u).is_empty())
	u["level"] = 12
	check("sync_hero lv 12: [bliksem] + spell_level uit de tabel", BuilderC.sync_hero(u) == ["bliksem"]
			and int(u.get("spell_level", 0)) == MpClassDataC.spell_level_at("mage", 12))
	check("sync_hero zet geen spells (5b)", (u["spells"] as Array).is_empty())
	var ko := BuilderC.build_hero(1, "mage", "Bo", BuilderC.starter_key("mage"))
	ko["hp"] = 0
	LevelC.grant_exp(ko, 500, "easy")
	check("KO blijft 0 hp na level-up", int(ko["hp"]) == 0 and int(ko["level"]) > 1)
	var big := BuilderC.build_hero(2, "archer", "Cy", BuilderC.starter_key("archer"))
	var r2 := LevelC.grant_exp(big, 99999, "easy")
	check("Easy-plafond: max lv 10, exp 1215", int(big["level"]) == 10 and int(big["exp"]) == 1215 and int(r2["gained"]) == 1215)
	check("op het plafond: 0 erbij", int(LevelC.grant_exp(big, 50, "easy")["gained"]) == 0)
	LevelC.grant_exp(big, 99999, "hard")
	check("Hard: cap 30", int(big["level"]) == 30 and int(big["exp"]) == GameDataC.exp_for_level(30))
	var sync := BuilderC.build_hero(2, "archer", "Cy", BuilderC.starter_key("archer"))
	LevelC.set_level(sync, 30, GameDataC.exp_for_level(30))
	check("gast: set_level geeft dezelfde stats als de host", int(sync["max_hp"]) == int(big["max_hp"]) and int(sync["atk"]) == int(big["atk"]))


# --- ledger + arena-kill --------------------------------------------------------

func _ledger() -> void:
	var s := _session(["warrior", "mage", "archer"])
	var res := LedgerC.credit_kill(s, "easy", 1, 4, false)
	check("kill: 44 EXP / 31 goud", int(res["exp"]) == 44 and int(res["gold"]) == 31)
	var all_full := true
	for seat in [0, 1, 2]:
		var e := LedgerC.entry(s, seat)
		all_full = all_full and int(e["exp"]) == 44 and int(e["gold"]) == 31
	check("elke held de volle EXP en goud (P8)", all_full)
	for i in 3:
		LedgerC.credit_kill(s, "easy", 1, 4, false)
	check("4 kills op vloer 1 → lv 4 live (D8)", int(s.seat_hero(0)["level"]) == 4 and int(s.seat_hero(2)["level"]) == 4)
	var s6 := _session(["mage", "archer"])
	s6.seat_hero(0)["exp"] = 360
	var r6 := LedgerC.credit_kill(s6, "normal", 1, 1, false)
	check("credit_kill: unlocked per stoel ({0: [vonkstoot]}, archer zonder nieuwe skill)", r6["unlocked"] == {0: ["vonkstoot"]})
	LedgerC.credit_item(s, "potion", 2)
	LedgerC.credit_floor_clear(s, "easy", 1)
	var mp := LedgerC.take_mp(s, 1, "easy", 1)
	check("bundel stoel 1: 176 EXP, 124+53 goud, drop, lv 4", int(mp["exp"]) == 176 and int(mp["gold"]) == 177
			and mp["items"] == {"potion": 2} and int(mp["level"]) == 4)
	check("bundel is geldig (read_mp)", bool(RulesC.read_mp(mp).get("ok", false)))
	check("na take_mp: ledger leeg", int(LedgerC.entry(s, 1)["exp"]) == 0 and LedgerC.entry(s, 1)["items"].is_empty())
	check("andere stoel houdt zijn ledger", int(LedgerC.entry(s, 0)["exp"]) == 176)
	LedgerC.discard(s)
	check("host-drop/terug-naar-lobby: ongeclearde voortgang vervalt (§6)", int(LedgerC.entry(s, 0)["exp"]) == 0)
	check("read_mp weigert te veel goud / onbekende modus / rare item-id",
			not bool(RulesC.read_mp({"mode": "easy", "floor": 1, "exp": 0, "gold": 9999999, "items": {}}).get("ok", false))
			and not bool(RulesC.read_mp({"mode": "classic", "floor": 1, "exp": 0, "gold": 0, "items": {}}).get("ok", false))
			and not bool(RulesC.read_mp({"mode": "easy", "floor": 1, "exp": 0, "gold": 0, "items": {"Bad Id": 1}}).get("ok", false)))
	# Arena: host-kill in MP gaat naar het ledger, niet naar GameState.
	GameState.new_game("Solo")
	var solo_gold := GameState.gold
	var sess := _session(["warrior", "priest"])
	check("enter_mp", GameState.enter_mp(sess, true))
	RunC.start("easy", 77)
	var arena: Node = SomArenaScript.new()
	check("SomArena compileert", arena != null and arena.has_method("_mp_credit_kill"))
	if arena == null:
		GameState.exit_mp()
		return
	arena.coop_sim_host = true
	var mon := Node.new()
	var r: Dictionary = arena._mp_credit_kill(mon, {"drops": []})
	check("arena-kill (host, MP): naar het ledger", int(r["exp"]) == 176 and int(LedgerC.entry(sess, 1)["exp"]) == 176)
	check("arena-kill: toast met EXP", str(arena.last_text).begins_with("+176 EXP"))
	check("arena-kill: story-goud onaangetast", GameState.solo_player.gold == solo_gold)
	RunC.stop()
	GameState.exit_mp()
	check("na exit_mp: solo-goud gelijk", GameState.gold == solo_gold)
	mon.free()
	arena.free()


# --- MpProgress: toepassen + idempotent ---------------------------------------

func _progress() -> void:
	_backup_progress()
	var r1 := ProgressC.apply(UID_GUEST, _mp("easy", 1, 176, 177, {"potion": 2}, 4), "g000000000000001")
	check("bundel toegepast", str(r1["status"]) == "applied")
	var rec := ProgressC.record(UID_GUEST)
	check("voortgang: lv 4, 176 EXP, 177 goud, tas, best_floor", int(rec["level"]) == 4 and int(rec["exp"]) == 176
			and int(rec["gold"]) == 177 and rec["bag"] == {"potion": 2} and int(rec["best_floor"].get("easy", 0)) == 1)
	var r2 := ProgressC.apply(UID_GUEST, _mp("easy", 1, 176, 177, {"potion": 2}, 4), "g000000000000001")
	check("zelfde grant_key: duplicate", str(r2["status"]) == "duplicate")
	check("duplicate: 0 extra", int(ProgressC.record(UID_GUEST)["gold"]) == 177)
	ProgressC.apply(UID_GUEST, _mp("easy", 2, 58, 58, {}, 4), "g000000000000002")
	rec = ProgressC.record(UID_GUEST)
	check("tweede vloer telt op", int(rec["exp"]) == 234 and int(rec["gold"]) == 235 and int(rec["best_floor"]["easy"]) == 2)
	ProgressC.apply(UID_GUEST, _mp("easy", 3, 5000, 0), "g000000000000003")
	check("EXP geklemd op Easy-plafond (lv 10)", int(ProgressC.record(UID_GUEST)["exp"]) == 1215
			and int(ProgressC.record(UID_GUEST)["level"]) == 10)
	var many := {}
	for i in 25:
		many["it%02d" % i] = 1
	var bad_many := RulesC.read_mp({"mode": "easy", "floor": 1, "exp": 0, "gold": 0, "items": many})
	check("bundel met > 20 item-soorten geweigerd", not bool(bad_many.get("ok", false)))
	var bag20 := {}
	for i in 20:
		bag20["b%02d" % i] = 1
	ProgressC.apply(UID_GUEST, _mp("normal", 1, 0, 0, bag20), "g000000000000004")
	check("tas max 20 soorten (D7)", (ProgressC.record(UID_GUEST)["bag"] as Dictionary).size() == 20)
	ProgressC.apply(UID_GUEST, _mp("easy", 1, 0, 10, {}, 1, 6), "g000000000000005")
	ProgressC.apply(UID_GUEST, _mp("easy", 1, 0, 10, {}, 1, 3), "g000000000000006")
	check("colo_best[easy] = max(6, 3) na ACK", int(ProgressC.record(UID_GUEST)["colo_best"].get("easy", 0)) == 6)
	var slot := {"uid": UID_GUEST, "name": "Gus", "class": "priest", "look": {}}
	var merged := ProgressC.with_progress(slot)
	check("with_progress: level + colo_best in de slot-kopie", int(merged["level"]) == 10
			and int(merged["colo_best"]["easy"]) == 6 and not slot.has("level"))
	var pkt := LobbyScreen.online_packet(slot)
	check("online_packet: stat-sleutel lv 10 + cb uit de voortgang", int(pkt["stat"]["lv"]) == 10
			and pkt["stat"].get("cb", {}) == {"easy": 6})
	check("onbekende uid: startwaarden", int(ProgressC.record("ffff0000")["level"]) == 1)
	check("ongeldige uid geweigerd", str(ProgressC.apply("X", _mp("easy", 1, 1, 1), "g000000000000009")["status"]) == "rejected")
	check("alleen user://mp/progress.json mag", MpStoreC.pad_toegestaan(ProgressC.PATH)
			and not MpStoreC.pad_toegestaan("user://progress.json") and not MpStoreC.pad_toegestaan("user://save_1.json"))
	# Corrupt bestand: niet overschrijven.
	MpStoreC._schrijf_tekst(ProgressC.PATH, "{kapot")
	var r3 := ProgressC.apply(UID_GUEST, _mp("easy", 1, 1, 1), "g00000000000000a")
	check("corrupt progress.json: save_failed, bestand blijft", str(r3["status"]) == "save_failed"
			and FileAccess.get_file_as_string(ProgressC.PATH) == "{kapot")
	_restore_progress()


# --- S-4: host-wachtrij persistent over een app-kill -----------------------------

func _pending_queue() -> void:
	_backup_progress()
	var RunScene: GDScript = load("res://scripts/online/online_run_scene.gd")
	var path := MpStoreC.PENDING_PATH
	var had := FileAccess.file_exists(path)
	var saved := FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	MpStoreC._verwijder(path)
	MpStoreC._verwijder(path + ".tmp")
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	var bundle := _mp("easy", 1, 10, 25)
	var fail := func(_uid: String, _mpv: Dictionary, _key: String) -> Dictionary:
		return {"status": ProgressC.STATUS_SAVE_FAILED, "record": {}}
	var st: String = RunScene.mp_apply_local(RunScene.mp_local_pending, UID_HOST, bundle, "pend-k1", fail)
	check("S-4: save_failed blijft in de statische wachtrij", st == ProgressC.STATUS_SAVE_FAILED
			and RunScene.mp_local_pending.size() == 1 and str(RunScene.mp_local_pending[0]["key"]) == "pend-k1")
	check("S-4: wachtrij atomisch naar disk (pending_rewards.json)", FileAccess.file_exists(path)
			and not FileAccess.file_exists(path + ".tmp"))
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check("S-4: bestand heeft version 1 en dezelfde grant_key", disk is Dictionary
			and int((disk as Dictionary).get("version", 0)) == 1
			and ((disk as Dictionary).get("pending", []) as Array).size() == 1
			and str(((disk as Dictionary)["pending"] as Array)[0]["key"]) == "pend-k1")
	# App-kill: geheugen leeg, opnieuw laden.
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	RunScene.mp_restore_pending(true)
	check("S-4: na herladen dezelfde grant_key in de wachtrij", RunScene.mp_local_pending.size() == 1
			and str(RunScene.mp_local_pending[0]["key"]) == "pend-k1"
			and str(RunScene.mp_local_pending[0]["uid"]) == UID_HOST)
	var applied: Array = []
	var real := func(uid: String, mpv: Dictionary, key: String) -> Dictionary:
		applied.append(key)
		return ProgressC.apply(uid, mpv, key)
	var left: int = RunScene.mp_retry_local(RunScene.mp_local_pending, real)
	check("S-4: retry past toe met dezelfde grant_key, wachtrij leeg", left == 0
			and RunScene.mp_local_pending.is_empty() and applied == ["pend-k1"]
			and int(ProgressC.record(UID_HOST)["gold"]) == 25)
	var again: Dictionary = ProgressC.apply(UID_HOST, bundle, "pend-k1")
	check("S-4: dezelfde grant_key is duplicate (geen tweede grant)", str(again["status"]) == "duplicate"
			and int(ProgressC.record(UID_HOST)["gold"]) == 25)
	check("S-4: na succes is het bestand weg", not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"))
	# Corrupt bestand: log + negeren, geen crash.
	MpStoreC._schrijf_tekst(path, "{kapot")
	var q: Array = [{"uid": "x", "mp": {}, "key": "old"}]
	RunScene.mp_load_pending(q)
	check("S-4: corrupt bestand crasht niet, wachtrij leeg", q.is_empty())
	MpStoreC._verwijder(path)
	q = [{"uid": "x", "mp": {}, "key": "old"}]
	RunScene.mp_load_pending(q)
	check("S-4: ontbrekend bestand = lege wachtrij", q.is_empty())
	check("S-4: MpStore laat pending_rewards.json toe", MpStoreC.pad_toegestaan(path)
			and MpStoreC.pad_toegestaan(path + ".tmp") and not MpStoreC.pad_toegestaan("user://pending_rewards.json"))
	RunScene.mp_local_pending.clear()
	RunScene._mp_pending_loaded = false
	MpStoreC._verwijder(path)
	MpStoreC._verwijder(path + ".tmp")
	if had:
		MpStoreC._schrijf_bytes(path, saved)
	_restore_progress()


# --- bundel + ACK via de lobby (D9), disconnect (§6) ---------------------------

func _on_handled(status: String, key: String) -> void:
	_handled.append([status, key])


func _wire() -> void:
	_backup_progress()
	var host: LanLobby = LobbyScript.new()
	host.is_host = true
	host.protocol_version = Protocol.VERSION_ONLINE
	host._rewards = RewardAckScript.new()
	host.slots = [{"slot": 0, "uid": UID_HOST, "peer_id": 1}, {"slot": 1, "uid": UID_GUEST, "peer_id": 7}]
	var guest: LanLobby = LobbyScript.new()
	guest.phase = LanLobby.Phase.IN
	guest.protocol_version = Protocol.VERSION_ONLINE
	guest._online_profile = {"uid": UID_GUEST}
	guest.local_slot = 1
	guest.reward_handled.connect(_on_handled)
	var s := _session(["warrior", "priest"])
	for i in 4:
		LedgerC.credit_kill(s, "easy", 1, 4, false)
	LedgerC.credit_floor_clear(s, "easy", 1)
	var mp := LedgerC.take_mp(s, 1, "easy", 1)
	check("ongeldige mp-bundel: niet verstuurd", host.send_mp_reward(7, 5, 1, {"mode": "easy"}) == "")
	var key := host.send_mp_reward(7, 5, 1, mp)
	check("host: bundel verstuurd met grant_key", key.length() == 16)
	var pend: Array = host._rewards.unacked(UID_GUEST)
	check("pending tot ACK, met mp-veld (resend na rejoin = zelfde bundel)", pend.size() == 1 and (pend[0] as Dictionary).has("mp"))
	var wire := Codec.decode_v2(Protocol.encode(Protocol.Kind.REWARD_BUNDLE, pend[0], Protocol.VERSION_ONLINE))
	check("draad: v2 blijft (geen versie-bump), mp overleeft", bool(wire.get("compatible", false))
			and int(wire.get("version", 0)) == Protocol.VERSION_ONLINE and (wire["body"] as Dictionary).has("mp"))
	var fat := (pend[0] as Dictionary).duplicate(true)
	var fat_items := {}
	for i in RulesC.MAX_ITEM_KINDS:
		fat_items[("x%02d" % i).rpad(RulesC.ITEM_ID_MAX, "z")] = RulesC.MAX_ITEM_STACK
	fat["mp"]["items"] = fat_items
	check("grootste mp-bundel past in één online pakket",
			Protocol.encode(Protocol.Kind.REWARD_BUNDLE, fat, Protocol.VERSION_ONLINE).size() < Protocol.MAX_ONLINE_PACKET_BYTES)
	guest._on_reward_bundle(wire["body"])
	check("gast: toegepast", _handled.size() == 1 and str(_handled[0][0]) == "applied" and str(_handled[0][1]) == key)
	check("gast: voortgang geschreven (176 EXP, 177 goud)", int(ProgressC.record(UID_GUEST)["exp"]) == 176
			and int(ProgressC.record(UID_GUEST)["gold"]) == 177)
	guest._on_reward_bundle(wire["body"])
	check("resend: duplicate, wel ACK, 0 extra", str(_handled[1][0]) == "duplicate" and int(ProgressC.record(UID_GUEST)["gold"]) == 177)
	check("host: ACK haalt hem van pending", host._rewards.ack(UID_GUEST, key) and host._rewards.unacked(UID_GUEST).is_empty())
	# Drop ná de vloer-ACK: de gast houdt vloer 1; de ongeclearde vloer 2 vervalt.
	LedgerC.credit_kill(s, "easy", 2, 3, false)
	LedgerC.discard(s)
	check("drop na floor-ACK: geACKte beloning blijft", int(ProgressC.record(UID_GUEST)["exp"]) == 176)
	check("drop: vloer 2 (niet geclearde) vervalt", int(LedgerC.entry(s, 1)["exp"]) == 0)
	# Host-drop: niet-geACKte bundel staat nog pending; zonder dezelfde host-sessie gaat hij verloren.
	var lost := host.send_mp_reward(7, 5, 2, _mp_raw("easy", 2, 58, 58))
	check("onbevestigde bundel blijft pending bij de host", host._rewards.unacked(UID_GUEST).size() == 1 and lost != "")
	host.free()
	check("host weg: gast houdt alleen geACKte voortgang", int(ProgressC.record(UID_GUEST)["exp"]) == 176)
	# Andere uid dan het eigen profiel: geweigerd, geen schrijf.
	var other := (wire["body"] as Dictionary).duplicate(true)
	other["uid"] = "eeee1111"
	guest._on_reward_bundle(other)
	check("bundel voor een ander: rejected", str(_handled[_handled.size() - 1][0]) == "rejected")
	# Ongeldig mp-veld: rejected, geen ACK, niets geschreven.
	var bad := (wire["body"] as Dictionary).duplicate(true)
	bad["mp"] = {"mode": "easy", "floor": 1, "exp": -5, "gold": 1, "items": {}}
	bad["grant_key"] = "g0000000000000ff"
	guest._on_reward_bundle(bad)
	check("ongeldig mp-veld: rejected, 0 extra", str(_handled[_handled.size() - 1][0]) == "rejected"
			and int(ProgressC.record(UID_GUEST)["gold"]) == 177)
	# Gast in MP: eigen stoel-held krijgt het level uit de bundel.
	GameState.new_game("Solo")
	var solo_gold := GameState.gold
	var gs := _session(["warrior", "priest"])
	GameState.enter_mp(gs, true)
	var lv_body := (wire["body"] as Dictionary).duplicate(true)
	lv_body["grant_key"] = "g0000000000000ee"
	guest._on_reward_bundle(lv_body)
	check("gast: eigen stoel-held naar lv 4 (level-up gesynct)", int(gs.seat_hero(1)["level"]) == 4)
	GameState.exit_mp()
	check("story-goud onaangetast na MP-beloningen", GameState.gold == solo_gold)
	check("geen story-save geschreven", not FileAccess.file_exists(GameState.save_path))
	guest.free()
	_restore_progress()


func _mp_raw(mode: String, f: int, exp: int, gold: int) -> Dictionary:
	return {"mode": mode, "floor": f, "exp": exp, "gold": gold, "items": {}, "level": 1, "colo_wave": 0}


# --- START_GAME levels (D8) -----------------------------------------------------

func _start_levels() -> void:
	var host_s := _session(["warrior", "archer"])
	LevelC.grant_exp(host_s.seat_hero(1), 500, "easy")
	var scene_script := load("res://scripts/online/online_run_scene.gd")
	var scene: Node = scene_script.new()
	GameState.new_game("Solo")
	GameState.enter_mp(host_s, true)
	var body := {"seed": 1, "mode": "easy", "floor": 2, "spawn": "omhoog"}
	scene._mp_add_levels(body)
	GameState.exit_mp()
	check("START_GAME draagt mp_lv per stoel", (body.get("mp_lv", {}) as Dictionary).size() == 2)
	var guest_s := _session(["warrior", "archer"])
	GameState.enter_mp(guest_s, true)
	scene._mp_apply_levels(body)
	GameState.exit_mp()
	check("gast: stoel 1 zelfde level en max_hp als host", int(guest_s.seat_hero(1)["level"]) == int(host_s.seat_hero(1)["level"])
			and int(guest_s.seat_hero(1)["max_hp"]) == int(host_s.seat_hero(1)["max_hp"]))
	check("gast: stoel 0 ongewijzigd lv 1", int(guest_s.seat_hero(0)["level"]) == 1)
	scene.free()


func _run() -> void:
	_rules()
	_colo()
	_level()
	_ledger()
	_progress()
	_pending_queue()
	_wire()
	_start_levels()
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)

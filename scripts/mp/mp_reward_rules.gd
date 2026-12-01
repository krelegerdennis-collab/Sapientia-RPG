extends RefCounted
class_name MpRewardRules
## MP-split fase 6: pure beloningsregels (PLAN §5, D8/D9/D15/D16). Geen bestand, geen netwerk.
##
## P8 (D15, goedgekeurd): EXP-budget per verdieping volgt de curve
##   L*(eff) = 1 + (5 + 0,4·eff − 1)·29/44, max 30 (eff ≤ 1 → lv 1)
##   budget(mode, f) = round(X(L*(eff na de vloer)) − X(L*(eff bij aankomst))), X(L) = 15·(L−1)²
##   MP-eff: Easy round(1+(f−1)·19/9), Normal round(1+(f−1)·59/49), Hard f.
## Exact de rekensom van proposals/bijlagen/p8_curve.py (ook de extrapolatie op de laatste vloer
## en Hard 99 → eff 100, Hard 100 = 0). Elke held krijgt het volle budget.
## Gewone vloer: budget gelijk per kill. Baasvloer: 40% baas, 60% troep.
## Goud = budget × 1,0 per held: 70% via kills, 30% "kisten" (fase 6: bij de vloer-clear, zie PHASE6.md).
## Modusplafond EXP: Easy lv 10, Normal lv 20, Hard lv 30; erboven 0 EXP, goud loopt door.
##
## D16 (Colosseum, P5 §9.3): co-opbonus +5% per extra mens, +5% per zegel, +5% no-KO-circuit, max +30%,
## alleen als golf k > colo_best[mode] op het moment dat de host de bundel bouwt. Herhaling = 100% basis.
## EXP nooit met bonus, alleen geklemd op het modusplafond.

const GameDataC := preload("res://scripts/data/game_data.gd")

const MODE_EASY := "easy"
const MODE_NORMAL := "normal"
const MODE_HARD := "hard"
const MODES: Array[String] = [MODE_EASY, MODE_NORMAL, MODE_HARD]

const LEVEL_CAP := 30
## P8/D15: EXP-plafond per modus (level).
const MODE_LEVEL_CAP := {"easy": 10, "normal": 20, "hard": 30}
## Lengte per modus (§7.0, zelfde als OnlineReward / OnlineDlsModes).
const MODE_FLOORS := {"easy": 10, "normal": 50, "hard": 100}
## P8 variant A: baasvloeren per modus (p8_curve.py BOSS).
const BOSS_FLOORS := {
	"easy": [10],
	"normal": [9, 17, 21, 25, 33, 42, 50],
	"hard": [10, 20, 25, 30, 40, 50, 60, 70, 75, 80, 90, 99],
}
const BOSS_EXP_SHARE := 0.4
const TROOP_EXP_SHARE_BOSS_FLOOR := 0.6
const GOLD_KILL_SHARE := 0.7
const GOLD_CHEST_SHARE := 0.3

## P5 §9.3: per golf [exp, goud] (basis, ook bij herhaling).
const COLO_WAVES := {
	"easy": [[15, 26], [15, 31], [16, 36], [16, 42], [19, 73], [16, 42], [17, 47], [17, 52], [17, 57], [22, 115]],
	"normal": [[22, 33], [22, 39], [23, 46], [23, 52], [26, 91], [23, 52], [24, 59], [24, 65], [25, 72], [30, 144]],
	"hard": [[28, 47], [28, 56], [29, 66], [29, 75], [32, 131], [29, 75], [30, 84], [30, 94], [30, 103], [35, 206]],
}
const COLO_WAVE_COUNT := 10
const COLO_BONUS_STEP := 5
const COLO_BONUS_MAX := 30

const MAX_GOLD_DELTA := 999999
const MAX_ITEM_KINDS := 20
const MAX_ITEM_STACK := 99
const ITEM_ID_MAX := 40


static func known_mode(mode: String) -> bool:
	return MODE_LEVEL_CAP.has(mode)


static func floors(mode: String) -> int:
	return int(MODE_FLOORS.get(mode, 0))


static func mode_level_cap(mode: String) -> int:
	return int(MODE_LEVEL_CAP.get(mode, LEVEL_CAP))


## Totaal-EXP waarboven in deze modus niets meer telt.
static func mode_exp_cap(mode: String) -> int:
	return GameDataC.exp_for_level(mode_level_cap(mode))


static func eff_mp(mode: String, f: int) -> int:
	match mode:
		MODE_EASY:
			return roundi(1.0 + float(f - 1) * 19.0 / 9.0)
		MODE_NORMAL:
			return roundi(1.0 + float(f - 1) * 59.0 / 49.0)
		_:
			return f


static func l_star(eff: int) -> float:
	if eff <= 1:
		return 1.0
	return minf(float(LEVEL_CAP), 1.0 + (5.0 + 0.4 * float(eff) - 1.0) * 29.0 / 44.0)


static func _x(level: float) -> float:
	return 15.0 * (level - 1.0) * (level - 1.0)


## EXP-budget van vloer f (P8). 0 buiten de modus of op Hard 100.
static func floor_budget(mode: String, f: int) -> int:
	var n := floors(mode)
	if n <= 0 or f < 1 or f > n:
		return 0
	if mode == MODE_HARD and f == n:
		return 0
	var e := eff_mp(mode, f)
	var e2: int
	if f < n:
		e2 = eff_mp(mode, f + 1)
	else:
		e2 = e + (eff_mp(mode, f) - eff_mp(mode, f - 1))
	if mode == MODE_HARD and f == 99:
		e2 = 100
	return maxi(0, _round_half_even(_x(l_star(e2)) - _x(l_star(e))))


## Python round(): half naar even (p8_curve.py). Voor de budgetten komt .5 niet voor, maar zo is het gelijk.
static func _round_half_even(v: float) -> int:
	var fl := floorf(v)
	var diff := v - fl
	if is_equal_approx(diff, 0.5):
		return int(fl) if int(fl) % 2 == 0 else int(fl) + 1
	return roundi(v)


static func is_boss_floor(mode: String, f: int) -> bool:
	return (BOSS_FLOORS.get(mode, []) as Array).has(f)


## EXP van één kill. troops = aantal gewone vijanden op de vloer (min 1).
static func kill_exp(mode: String, f: int, troops: int, boss_kill: bool) -> int:
	var b := float(floor_budget(mode, f))
	var n := float(maxi(1, troops))
	if is_boss_floor(mode, f):
		return roundi(b * BOSS_EXP_SHARE) if boss_kill else roundi(b * TROOP_EXP_SHARE_BOSS_FLOOR / n)
	return roundi(b / n)


## Goud van één kill: 70% van het EXP-aandeel van die kill.
static func kill_gold(mode: String, f: int, troops: int, boss_kill: bool) -> int:
	var b := float(floor_budget(mode, f))
	var n := float(maxi(1, troops))
	var share := b / n
	if is_boss_floor(mode, f):
		share = b * BOSS_EXP_SHARE if boss_kill else b * TROOP_EXP_SHARE_BOSS_FLOOR / n
	return roundi(share * GOLD_KILL_SHARE)


## Het kisten-deel (30%) van het goudbudget; fase 6 betaalt dit bij de vloer-clear.
static func floor_clear_gold(mode: String, f: int) -> int:
	return roundi(float(floor_budget(mode, f)) * GOLD_CHEST_SHARE)


## Hoeveel van amount er bij exp_total nog bij mag (modusplafond + cap 30).
static func exp_gain(mode: String, exp_total: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var cap := mini(mode_exp_cap(mode), GameDataC.exp_for_level(LEVEL_CAP))
	return clampi(cap - maxi(0, exp_total), 0, amount)


static func level_for_exp(exp_total: int, max_level: int = LEVEL_CAP) -> int:
	var lv := 1
	while lv < mini(max_level, LEVEL_CAP) and exp_total >= GameDataC.exp_for_level(lv + 1):
		lv += 1
	return lv


# --- D16: Colosseum-goud ------------------------------------------------------

## humans = mensen in het circuit (1..4), seals = zegels, no_ko = circuit zonder KO. 0..30.
static func colo_bonus_pct(humans: int, seals: int, no_ko: bool) -> int:
	var pct := COLO_BONUS_STEP * maxi(0, humans - 1) + COLO_BONUS_STEP * maxi(0, seals)
	if no_ko:
		pct += COLO_BONUS_STEP
	return clampi(pct, 0, COLO_BONUS_MAX)


static func colo_base(mode: String, wave: int) -> Array:
	var rows: Array = COLO_WAVES.get(mode, [])
	if wave < 1 or wave > rows.size():
		return [0, 0]
	return rows[wave - 1]


## Bonus alleen als wave > colo_best (eerste clear van die golf). Herhaling = 100% basis.
## {exp, gold, bonus_pct, first}. EXP zonder bonus, geklemd met exp_gain(mode, exp_total, …).
static func colo_wave_reward(mode: String, wave: int, colo_best: int, bonus_pct: int, exp_total: int) -> Dictionary:
	var row := colo_base(mode, wave)
	var first := wave > clampi(colo_best, 0, COLO_WAVE_COUNT)
	var pct := clampi(bonus_pct, 0, COLO_BONUS_MAX) if first else 0
	var gold := int(row[1])
	if pct > 0:
		gold = roundi(float(gold) * float(100 + pct) / 100.0)
	return {"exp": exp_gain(mode, exp_total, int(row[0])), "gold": gold, "bonus_pct": pct, "first": first}


## Host: colo_best uit een roster-rij ("stat": {"cb": {mode: k}}), geklemd 0..10. Ontbreekt = 0.
static func colo_best_from_row(row: Dictionary, mode: String) -> int:
	var stat_v: Variant = row.get("stat", null)
	if not (stat_v is Dictionary):
		return 0
	var cb_v: Variant = (stat_v as Dictionary).get("cb", null)
	if not (cb_v is Dictionary):
		return 0
	return clampi(_int((cb_v as Dictionary).get(mode, 0), 0), 0, COLO_WAVE_COUNT)


## Na de ACK: colo_best = max(colo_best, k).
static func colo_best_after(colo_best: int, wave: int) -> int:
	return clampi(maxi(colo_best, wave), 0, COLO_WAVE_COUNT)


# --- MP-velden van de reward-bundle -------------------------------------------

## Valideert het optionele "mp"-veld van een REWARD_BUNDLE. {ok, mode, floor, exp, gold, items, level, colo_wave}.
## exp/gold zijn delta's (deze vloer), level is het live level van de stoel-held (alleen weergave/sync).
static func read_mp(raw: Variant) -> Dictionary:
	var fail := {"ok": false}
	if not (raw is Dictionary):
		return fail
	var d: Dictionary = raw
	var mode := str(d.get("mode", ""))
	if not known_mode(mode):
		return fail
	var fl := _int(d.get("floor", -1), -1)
	var exp := _int(d.get("exp", -1), -1)
	var gold := _int(d.get("gold", -1), -1)
	var lv := _int(d.get("level", 1), -1)
	var wave := _int(d.get("colo_wave", 0), -1)
	if fl < 0 or fl > floors(mode) or exp < 0 or exp > GameDataC.exp_for_level(LEVEL_CAP):
		return fail
	if gold < 0 or gold > MAX_GOLD_DELTA or lv < 1 or lv > LEVEL_CAP or wave < 0 or wave > COLO_WAVE_COUNT:
		return fail
	var items := {}
	var items_v: Variant = d.get("items", {})
	if not (items_v is Dictionary) or (items_v as Dictionary).size() > MAX_ITEM_KINDS:
		return fail
	for k in (items_v as Dictionary).keys():
		var id := str(k)
		var n := _int((items_v as Dictionary)[k], -1)
		if not _item_id_ok(id) or n < 1 or n > MAX_ITEM_STACK:
			return fail
		items[id] = n
	return {"ok": true, "mode": mode, "floor": fl, "exp": exp, "gold": gold, "items": items,
			"level": lv, "colo_wave": wave}


static func _item_id_ok(id: String) -> bool:
	if id.is_empty() or id.length() > ITEM_ID_MAX:
		return false
	for i in id.length():
		var c := id.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95):
			return false
	return true


static func _int(v: Variant, fallback: int) -> int:
	if v is int:
		return v
	if v is float and is_finite(v) and float(int(v)) == v:
		return int(v)
	return fallback

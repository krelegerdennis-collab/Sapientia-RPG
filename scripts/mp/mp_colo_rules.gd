extends RefCounted
class_name MpColoRules
## MP-split P5 (co-op Colosseum), PR A: pure regels voor de run-plumbing. Geen scene, geen netwerk,
## geen bestand (behalve via MpColoData). Nog door niets aangeroepen: geen runtime-effect.
##
## Hergebruikt MpRewardRules (D16, docs/mp_split/PHASE6.md): colo_bonus_pct, colo_wave_reward,
## colo_best_from_row, colo_best_after en de COLO_WAVES-tabel. Dit bestand voegt alleen toe wat ontbrak:
## poort per circuit, HP-schaling per speler, pauze (+30% HP, KO op met 30%), golfseed, spawnvolgorde,
## reinforcement-batches, zegel-bits en de host-kant `colo_seen` tegen dubbele eerste-clear-bonus.
## Alleen MP: de solo-arena (scripts/arena/*) wordt niet geraakt of aangeroepen.

const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const CoopReviveC := preload("res://scripts/coop/coop_revive.gd")
const MpColoDataC := preload("res://scripts/mp/mp_colo_data.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

## Poort per circuit (P5 keuze 2a): `best_floor[modus]` >= 3 / 20 / 60.
## Dennis, 2026-12-03 10:56 (eigen ja): het best_floor-record van de HOST beslist; gasten eronder mogen meedoen.
## Zie docs/mp_split/PHASE12.md. Normal/Hard-Colosseumplaten in de hub blijven een apart punt (PR C, wacht op Dennis).
const GATE_FLOOR := {"easy": 3, "normal": 20, "hard": 60}
## Standaardwaarden (data/mp/colosseum_circuits.json kan ze overschrijven; COMBAT kalibreert h_factor).
const H_FACTOR_DEFAULT: Array[float] = [0.85, 0.90, 0.95, 1.00]
const PAUSE_SEC_DEFAULT := 6
const PAUSE_HEAL_PCT_DEFAULT := 30
const PAUSE_KO_STAND_PCT_DEFAULT := 30
## No-KO-bonus (+5%) telt alleen op de laatste golf (D16, P5 §3.7).
const NO_KO_WAVE := 10
## Zegels per golf (host telt): bit 0 No Down, bit 1 Control, bit 2 Tank.
## Control: >= CONTROL_MIN gele windups van een Caster onderbroken, alleen golven met een Caster.
## Tank: >= TANK_PCT% van de baas/elite-treffers op de hoogste threat, alleen TANK_WAVES,
## en minstens TANK_MIN_HITS treffers (0 treffers = geen zegel). Host telt, deterministisch.
const SEAL_NO_DOWN := 1
const SEAL_CONTROL := 2
const SEAL_TANK := 4
const SEAL_MASK := 7
const TANK_WAVES: Array[int] = [5, 9, 10]
const TANK_MIN_HITS := 5
const TANK_PCT := 60
const CONTROL_MIN := 2


# --- poort ----------------------------------------------------------------------

static func unlock_floor(mode: String) -> int:
	return int(GATE_FLOOR.get(mode, 0))


## Onbekende modus = nooit open.
static func unlocked(mode: String, best_floor: int) -> bool:
	return GATE_FLOOR.has(mode) and best_floor >= int(GATE_FLOOR[mode])


## Gemak: record = MpProgress.record(uid) (of een slot met "best_floor").
static func unlocked_for_record(mode: String, record: Dictionary) -> bool:
	var bf: Variant = record.get("best_floor", {})
	if not (bf is Dictionary):
		return false
	return unlocked(mode, _to_int((bf as Dictionary).get(mode, 0)))


## eff van golf k in een circuit: round(lo + (hi - lo) * (k - 1) / 9). eff = [lo, hi].
static func wave_eff(eff: Array, wave: int) -> int:
	if eff.size() != 2:
		return 0
	var k := clampi(wave, 1, MpRewardRulesC.COLO_WAVE_COUNT)
	var lo := float(eff[0])
	var hi := float(eff[1])
	return int(round(lo + (hi - lo) * float(k - 1) / float(MpRewardRulesC.COLO_WAVE_COUNT - 1)))


# --- HP per aantal mensen ---------------------------------------------------------

## Factor voor 1..4 mensen (buiten het bereik geklemd). AI vult altijd tot 4 stoelen; alleen mensen tellen.
static func h_factor(humans: int, table: Array = []) -> float:
	var t: Array = table if table.size() == H_FACTOR_DEFAULT.size() else H_FACTOR_DEFAULT
	return float(t[clampi(humans, 1, t.size()) - 1])


## Troep- en baas-HP: max(1, ceil(basis x factor)). ATK en aantallen schalen niet.
## snappedf voorkomt dat 0,85 x 20 = 17,000000000000004 naar 18 rondt.
static func hp_scaled(base_hp: int, humans: int, table: Array = []) -> int:
	return maxi(1, ceili(snappedf(float(maxi(1, base_hp)) * h_factor(humans, table), 0.001)))


# --- pauze ----------------------------------------------------------------------

## Tussen golven: levenden +heal_pct% van max HP (alleen HP, geen MP), elke KO staat op met
## ko_stand_pct% van max HP. De revive-teller (`revives`) blijft ongemoeid: geen lading verbruikt.
## KO = hp <= 0 of `down`. Mens en AI krijgen hetzelfde. {healed, stood}.
## EEN representatie per aanroep (review PR B): of helden (GameState.mp.seats) of CoopRevive-rijen
## (SomArena.coop_down_rows), nooit beide; in de run past de host het toe op de rijen en spiegelt
## daarna alleen de HP naar de helden (OnlineRunScene._colo_pause_now). Zo wordt niemand dubbel geheeld.
static func pause_apply(units: Array, heal_pct: int = PAUSE_HEAL_PCT_DEFAULT,
		ko_stand_pct: int = PAUSE_KO_STAND_PCT_DEFAULT) -> Dictionary:
	var healed := 0
	var stood := 0
	var seen := {}
	for u in units:
		if not (u is Dictionary):
			continue
		# Dezelfde Dictionary twee keer in de lijst telt maar een keer.
		if _contains_same(seen, u as Dictionary):
			continue
		seen[seen.size()] = u
		var res := _pause_one(u as Dictionary, heal_pct, ko_stand_pct)
		healed += int(res["healed"])
		stood += int(res["stood"])
	return {"healed": healed, "stood": stood}


static func _contains_same(seen: Dictionary, d: Dictionary) -> bool:
	for v in seen.values():
		if is_same(v, d):
			return true
	return false


static func _pause_one(d: Dictionary, heal_pct: int, ko_stand_pct: int) -> Dictionary:
	var max_hp := maxi(1, int(d.get("max_hp", 1)))
	var hp := int(d.get("hp", 0))
	var ko := hp <= 0 or bool(d.get("down", false))
	if ko:
		d["hp"] = maxi(1, roundi(float(max_hp) * float(clampi(ko_stand_pct, 1, 100)) / 100.0))
		d.erase("ko")
		if d.has("down"):
			# Zelfde reset als een revive (down, bleed, kanaal), maar `revives` blijft ongemoeid.
			CoopReviveC.clear_down(d)
		return {"healed": 0, "stood": 1}
	var add := roundi(float(max_hp) * float(clampi(heal_pct, 0, 100)) / 100.0)
	if add <= 0 or hp >= max_hp:
		return {"healed": 0, "stood": 0}
	d["hp"] = mini(max_hp, hp + add)
	return {"healed": 1, "stood": 0}


# --- seed en spawnvolgorde --------------------------------------------------------

## SHA256 (niet Godot hash(): dat verschilt per platform), eerste 4 bytes, 31 bit. Zelfde stijl als OnlineReward.grant_key.
static func wave_seed(run_seed: int, mode: String, wave: int) -> int:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("colo|%d|%s|%d" % [run_seed, mode, wave]).to_utf8_buffer())
	var d := ctx.finish()
	return ((int(d[0]) << 24) | (int(d[1]) << 16) | (int(d[2]) << 8) | int(d[3])) & 0x7FFFFFFF


## Vaste spawnvolgorde van een golf: de baas eerst, de rest door een geseede Fisher-Yates.
## Elke rij {archetype, enemy, boss, hp_mult, target}. `target` is de stub-doelregel (alleen gelezen).
static func spawn_order(data: Dictionary, mode: String, wave: int, run_seed: int) -> Array:
	var wv := MpColoDataC.wave(data, mode, wave)
	var bosses: Array = []
	var rest: Array = []
	for row in wv.get("spawn", []):
		var aid := str((row as Dictionary).get("a", ""))
		var a := MpColoDataC.archetype(data, aid)
		var entry := {
			"archetype": aid,
			"enemy": str((a.get("enemy", {}) as Dictionary).get(mode, "")),
			"boss": a.get("boss", false) == true,
			"hp_mult": float(a.get("hp_mult", 1.0)),
			"target": str(a.get("target", "")),
		}
		for _i in int((row as Dictionary).get("count", 0)):
			if bool(entry["boss"]):
				bosses.append(entry.duplicate())
			else:
				rest.append(entry.duplicate())
	var rng := RandomNumberGenerator.new()
	rng.seed = wave_seed(run_seed, mode, wave)
	for i in range(rest.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = rest[i]
		rest[i] = rest[j]
		rest[j] = tmp
	return bosses + rest


## Reinforcement: hoeveel vijanden nu spawnen. Eerste batch bij 0 levenden; daarna pas als
## levend <= batch_when_alive_le. Nooit boven max_alive levend.
static func next_batch(alive: int, remaining: int, max_alive: int, batch_when_alive_le: int) -> int:
	if remaining <= 0 or alive < 0:
		return 0
	var cap := clampi(max_alive, 1, 8)
	if alive > 0 and alive > batch_when_alive_le:
		return 0
	return clampi(cap - alive, 0, remaining)


# --- zegels en uitbetaling --------------------------------------------------------

static func seal_count(bits: int) -> int:
	var b := bits & SEAL_MASK
	return (b & 1) + ((b >> 1) & 1) + ((b >> 2) & 1)


## +5% per extra mens, +5% per zegel, +5% no-KO-circuit (alleen golf 10), max +30 (MpRewardRules.colo_bonus_pct).
static func wave_bonus_pct(humans: int, seal_bits: int, wave: int, no_ko_circuit: bool) -> int:
	return MpRewardRulesC.colo_bonus_pct(humans, seal_count(seal_bits), no_ko_circuit and wave == NO_KO_WAVE)


## Beloning van één geclearde golf voor één MENSELIJKE stoel (AI-stoelen krijgen niets: niet aanroepen).
## EXP: klein per golf, geklemd op het modusplafond, nooit met bonus. Goud: herhaling 100% basis,
## bonus alleen als wave > colo_best. colo_best = effectieve waarde (zie effective_best).
## {exp, gold, bonus_pct, first, asked_pct}.
static func seat_payout(mode: String, wave: int, humans: int, seal_bits: int, no_ko_circuit: bool,
		colo_best: int, exp_total: int) -> Dictionary:
	var pct := wave_bonus_pct(humans, seal_bits, wave, no_ko_circuit)
	var res := MpRewardRulesC.colo_wave_reward(mode, wave, colo_best, pct, exp_total)
	res["asked_pct"] = pct
	return res


## Alleen menselijke stoelen met een uid krijgen een bundel (zelfde filter als OnlineRunScene._mp_pay_floor).
## AI-stoelen krijgen niets. row = lobby-slot / roster-rij.
static func seat_is_paid(row: Dictionary) -> bool:
	if str(row.get("uid", "")).strip_edges() == "":
		return false
	return str(row.get("wire_controller", row.get("controller", ""))) != Protocol.CTRL_AI


# --- colo_seen: host-overlay tegen dubbele eerste-clear-bonus (R1) -------------------
## De roster-sleutel `cb` staat vast vanaf het joinen. Wie in dezelfde kamer een tweede circuit speelt
## zou de eerste-clear-bonus nogmaals krijgen. De host houdt daarom per stoel bij wat al uitbetaald is
## (MpSession.colo_seen[stoel][modus] = hoogste golf), en rekent met max(roster-cb, overlay).
## Gezet bij het BOUWEN van de bundel (niet bij de ACK): een verloren ACK geeft nooit twee keer bonus.

static func seen_best(session: MpSession, seat: int, mode: String) -> int:
	if session == null:
		return 0
	var row: Variant = session.colo_seen.get(seat, null)
	if not (row is Dictionary):
		return 0
	return clampi(_to_int((row as Dictionary).get(mode, 0)), 0, MpRewardRulesC.COLO_WAVE_COUNT)


static func effective_best(session: MpSession, roster_row: Dictionary, seat: int, mode: String) -> int:
	return maxi(MpRewardRulesC.colo_best_from_row(roster_row, mode), seen_best(session, seat, mode))


## Monotoon (max). Onbekende modus of golf buiten 1..10 doet niets.
static func note_paid(session: MpSession, seat: int, mode: String, wave: int) -> void:
	if session == null or not MpRewardRulesC.known_mode(mode):
		return
	if wave < 1 or wave > MpRewardRulesC.COLO_WAVE_COUNT:
		return
	var row: Dictionary = session.colo_seen.get(seat, {})
	row[mode] = maxi(_to_int(row.get(mode, 0)), wave)
	session.colo_seen[seat] = row


static func _to_int(v: Variant) -> int:
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return 0

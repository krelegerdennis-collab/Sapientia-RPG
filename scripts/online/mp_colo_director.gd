class_name MpColoDirector
extends RefCounted
## P5 Colosseum PR B: host-autoritatieve golf-lus van één circuit. Puur (geen scene, geen netwerk):
## OnlineRunScene drijft hem, spawnt wat hij vraagt en stuurt state_body() als COLO_STATE naar gasten
## met de capability. Golven, aantallen, caps en reinforcement komen uit de stub (COMBAT's data,
## alleen gelezen); de beloning uit MpRewardRules.COLO_WAVES (D16) via MpColoRules.seat_payout.
##
## `paid` is van de host. Gasten krijgen hem alleen als weergave (COLO_STATE.paid); niets op een gast
## leest hem terug als autoriteit. De bundel per golf gaat via REWARD_BUNDLE + ACK (bestaand pad).

const MpColoRulesC := preload("res://scripts/mp/mp_colo_rules.gd")
const MpColoDataC := preload("res://scripts/mp/mp_colo_data.gd")
const MpRewardRulesC := preload("res://scripts/mp/mp_reward_rules.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const MpLevelC := preload("res://scripts/mp/mp_level.gd")
const Codec := preload("res://scripts/net/net_codec.gd")

const PHASE_IDLE := "idle"
const PHASE_WAVE := "wave"
const PHASE_PAUSE := "pause"
const PHASE_DONE := "done"
const WAVES := 10

var data: Dictionary = {}
var mode := "easy"
var run_seed := 0
var wave := 0
var phase := PHASE_IDLE
## Spawnvolgorde van de huidige golf (MpColoRules.spawn_order) en de volgende te spawnen index.
var order: Array = []
var next_idx := 0
## Spawn-indexen die nog leven, oplopend (= volgorde in SomArena.enemies).
var alive: Array[int] = []
var pause_left := 0.0
## Host-autoritatief: uitbetaalde golven van dit circuit.
var paid: Array[int] = []
var wave_down := false
var circuit_down := false
## Extra zegel-bits (Control/Tank) voor de huidige golf. Host telt via note_interrupt / note_tank_hit.
var seal_extra := 0
## Control: onderbroken gele Caster-windups in deze golf.
var ctl_interrupts := 0
## Tank: baas/elite-treffers in deze golf, en hoeveel daarvan op de hoogste-threat-stoel.
var tank_total := 0
var tank_on_top := 0
## Mensen nu in de kamer (live, `set_humans`). pay_wave rekent hiermee aan het einde van de golf.
var humans := 1
## Mensen waarmee de HUIDIGE golf spawnt (snapshot bij begin_wave): een gast die midden in een golf
## wegvalt verandert de HP-schaling pas vanaf de volgende golf.
var spawn_humans := 1


static func create(p_data: Dictionary, p_mode: String, p_seed: int, p_humans: int = 1) -> MpColoDirector:
	var d := MpColoDirector.new()
	d.data = p_data
	d.mode = p_mode
	d.run_seed = p_seed
	d.humans = clampi(p_humans, 1, 4)
	d.spawn_humans = d.humans
	return d


## Host: live mensental (ColoDirector.count_humans op de lobby-rijen) na roster_changed / member_left.
func set_humans(n: int) -> void:
	humans = clampi(n, 1, 4)


func valid() -> bool:
	return not MpColoDataC.circuit(data, mode).is_empty()


func start() -> void:
	paid.clear()
	circuit_down = false
	begin_wave(1)


func begin_wave(k: int) -> void:
	wave = clampi(k, 1, WAVES)
	phase = PHASE_WAVE
	order = MpColoRulesC.spawn_order(data, mode, wave, run_seed)
	next_idx = 0
	alive.clear()
	wave_down = false
	seal_extra = 0
	ctl_interrupts = 0
	tank_total = 0
	tank_on_top = 0
	pause_left = 0.0
	spawn_humans = humans


func eff() -> int:
	return MpColoRulesC.wave_eff(MpColoDataC.circuit(data, mode).get("eff", []), wave)


## Max levend in deze golf: min(golf-cap, globale cap <= 8).
func wave_cap() -> int:
	var wv := MpColoDataC.wave(data, mode, wave)
	var cap_g := clampi(int(data.get("max_alive", 8)), 1, 8)
	return clampi(int(wv.get("max_alive", cap_g)), 1, cap_g)


func batch_when_alive_le() -> int:
	var r: Variant = data.get("reinforce", {})
	return int((r as Dictionary).get("batch_when_alive_le", 2)) if r is Dictionary else 2


func min_tiles_from_hero() -> int:
	var r: Variant = data.get("reinforce", {})
	return int((r as Dictionary).get("min_tiles_from_hero", 3)) if r is Dictionary else 3


func pause_sec() -> int:
	var p: Variant = data.get("pause", {})
	return int((p as Dictionary).get("sec", MpColoRulesC.PAUSE_SEC_DEFAULT)) if p is Dictionary else MpColoRulesC.PAUSE_SEC_DEFAULT


func pause_heal_pct() -> int:
	var p: Variant = data.get("pause", {})
	return int((p as Dictionary).get("heal_pct", MpColoRulesC.PAUSE_HEAL_PCT_DEFAULT)) if p is Dictionary else MpColoRulesC.PAUSE_HEAL_PCT_DEFAULT


func pause_ko_pct() -> int:
	var p: Variant = data.get("pause", {})
	return int((p as Dictionary).get("ko_stand_pct", MpColoRulesC.PAUSE_KO_STAND_PCT_DEFAULT)) if p is Dictionary else MpColoRulesC.PAUSE_KO_STAND_PCT_DEFAULT


func h_table() -> Array:
	var t: Variant = data.get("h_factor", [])
	return t if t is Array else []


## Hoeveel nu spawnen (0 = niets). Alleen in de golf-fase.
func plan_batch() -> int:
	if phase != PHASE_WAVE:
		return 0
	return MpColoRulesC.next_batch(alive.size(), order.size() - next_idx, wave_cap(), batch_when_alive_le())


## Neemt n spawns: [{idx, entry}]. Ze tellen meteen als levend.
func take_batch(n: int) -> Array:
	var out: Array = []
	for _i in maxi(0, n):
		if next_idx >= order.size():
			break
		out.append({"idx": next_idx, "entry": order[next_idx]})
		alive.append(next_idx)
		next_idx += 1
	return out


func note_killed(idx: int) -> void:
	alive.erase(idx)


## Een stoel ging down in deze golf: geen No Down-zegel, geen no-KO-circuit.
func note_down() -> void:
	if phase != PHASE_WAVE:
		return
	wave_down = true
	circuit_down = true


## Control/Tank-bits. Andere bits worden genegeerd. Tests mogen dit nog direct aanroepen.
func note_seal(bit: int) -> void:
	if phase != PHASE_WAVE:
		return
	seal_extra |= bit & (MpColoRulesC.SEAL_CONTROL | MpColoRulesC.SEAL_TANK)


## Golf heeft minstens één Caster in de spawnvolgorde.
func wave_has_caster() -> bool:
	for row_v in order:
		if row_v is Dictionary and str((row_v as Dictionary).get("archetype", "")) == "caster":
			return true
	return false


## Host: één gele Caster-windup onderbroken. Alleen in de golf-fase en alleen als de golf een Caster heeft.
func note_interrupt() -> void:
	if phase != PHASE_WAVE or not wave_has_caster():
		return
	ctl_interrupts += 1
	if ctl_interrupts == MpColoRulesC.CONTROL_MIN:
		note_seal(MpColoRulesC.SEAL_CONTROL)


## Host: één baas/elite-treffer. on_top = de geraakte stoel had de hoogste threat.
func note_tank_hit(on_top: bool) -> void:
	if phase != PHASE_WAVE or not MpColoRulesC.TANK_WAVES.has(wave):
		return
	tank_total += 1
	if on_top:
		tank_on_top += 1


## Tank-zegel: minstens TANK_MIN_HITS treffers en >= TANK_PCT% op de top-stoel (integer, geen float).
func _maybe_tank_seal() -> void:
	if tank_total < MpColoRulesC.TANK_MIN_HITS:
		return
	if tank_on_top * 100 >= tank_total * MpColoRulesC.TANK_PCT:
		note_seal(MpColoRulesC.SEAL_TANK)


func seal_bits() -> int:
	var b := seal_extra
	if not wave_down:
		b |= MpColoRulesC.SEAL_NO_DOWN
	return b & MpColoRulesC.SEAL_MASK


func wave_cleared() -> bool:
	return phase == PHASE_WAVE and not order.is_empty() and next_idx >= order.size() and alive.is_empty()


## Golf gehaald: {wave, seal_bits, no_ko_circuit}. Daarna pauze, of klaar na golf 10.
func finish_wave() -> Dictionary:
	_maybe_tank_seal()
	var res := {"wave": wave, "seal_bits": seal_bits(), "no_ko_circuit": not circuit_down}
	if not paid.has(wave):
		paid.append(wave)
	if wave >= WAVES:
		phase = PHASE_DONE
		pause_left = 0.0
	else:
		phase = PHASE_PAUSE
		pause_left = float(pause_sec())
	return res


## true = de pauze is net voorbij en de volgende golf is begonnen.
func tick_pause(dt: float) -> bool:
	if phase != PHASE_PAUSE:
		return false
	pause_left = maxf(0.0, pause_left - maxf(0.0, dt))
	if pause_left > 0.0:
		return false
	begin_wave(wave + 1)
	return true


func boss_alive() -> bool:
	for i in alive:
		if i >= 0 and i < order.size() and bool((order[i] as Dictionary).get("boss", false)):
			return true
	return false


func left() -> int:
	match phase:
		PHASE_WAVE:
			return clampi(order.size() - next_idx + alive.size(), 0, Codec.COLO_LEFT_MAX)
		PHASE_PAUSE:
			return clampi(ceili(pause_left), 0, Codec.COLO_LEFT_MAX)
	return 0


## COLO_STATE-body (gaat door Codec.read_colo_state voor verzending in LanLobby.send_colo_state).
func state_body(spawn: Dictionary = {}) -> Dictionary:
	var ph := phase if phase != PHASE_IDLE else PHASE_WAVE
	var body := Codec.colo_state_body(maxi(1, wave), ph, left(), paid, seal_bits(), boss_alive())
	if not spawn.is_empty():
		body["sp"] = spawn
	return body


## Troep/baas-HP: base x hp_mult (stub) x h_factor(mensen). COMBAT kalibreert hp_mult/h_factor in de stub.
func hp_for(entry: Dictionary, base_max_hp: int) -> int:
	return hp_for_entry(data, entry, base_max_hp, spawn_humans)


## Zelfde berekening voor host en gast (gast toont alleen; de host-snapshot overschrijft de HP).
static func hp_for_entry(p_data: Dictionary, entry: Dictionary, base_max_hp: int, p_humans: int) -> int:
	var withmult := maxi(1, roundi(float(maxi(1, base_max_hp)) * float(entry.get("hp_mult", 1.0))))
	var t: Variant = p_data.get("h_factor", [])
	return MpColoRulesC.hp_scaled(withmult, p_humans, t if t is Array else [])


## Schade-factor uit de stub (troep/baas) - ALLEEN GELEZEN, nog niet toegepast (COMBAT, zie stub _todo_combat).
func dmg_mult(boss: bool) -> float:
	var d: Variant = MpColoDataC.circuit(data, mode).get("dmg", {})
	if not (d is Dictionary):
		return 1.0
	return float((d as Dictionary).get("boss" if boss else "troop", 1.0))


# --- uitbetaling per golf ------------------------------------------------------------

## Host: bouwt per stoel de bundel van golf k. rows = lobby.slots. Alleen menselijke stoelen met uid
## (MpColoRules.seat_is_paid); AI-stoelen krijgen niets. colo_seen wordt HIER gezet (bij het bouwen,
## niet bij de ACK). EXP gaat live op de stoel-held (zelfde plafond); floor = 0 (best_floor blijft).
## [{seat, uid, peer_id, mp, gold, exp, first}].
static func pay_wave(session: MpSession, rows: Array, p_mode: String, k: int, p_humans: int, bits: int,
		no_ko_circuit: bool) -> Array:
	var out: Array = []
	if session == null:
		return out
	for row_v in rows:
		if not (row_v is Dictionary):
			continue
		var row: Dictionary = row_v
		var seat := int(row.get("slot", row.get("seat", -1)))
		if not session.seats.has(seat):
			continue
		if not MpColoRulesC.seat_is_paid(row):
			MpRunLedgerC.take_mp(session, seat, p_mode, 0, 0)
			continue
		var hero := session.seat_hero(seat)
		var best := MpColoRulesC.effective_best(session, row, seat, p_mode)
		var res := MpColoRulesC.seat_payout(p_mode, k, p_humans, bits, no_ko_circuit, best, int(hero.get("exp", 0)))
		var gained := int(MpLevelC.grant_exp(hero, int(res["exp"]), p_mode).get("gained", 0))
		var e := MpRunLedgerC.entry(session, seat)
		e["exp"] = int(e["exp"]) + gained
		e["gold"] = mini(MpRewardRulesC.MAX_GOLD_DELTA, int(e["gold"]) + int(res["gold"]))
		MpColoRulesC.note_paid(session, seat, p_mode, k)
		var mp := MpRunLedgerC.take_mp(session, seat, p_mode, 0, k)
		out.append({"seat": seat, "uid": str(row.get("uid", "")).to_lower(), "peer_id": int(row.get("peer_id", 0)),
				"mp": mp, "gold": int(mp["gold"]), "exp": int(mp["exp"]), "first": bool(res["first"])})
	return out


## Mensen in de kamer (stoelen met een uid die geen AI zijn), 1..4.
static func count_humans(rows: Array) -> int:
	var n := 0
	for row_v in rows:
		if row_v is Dictionary and MpColoRulesC.seat_is_paid(row_v):
			n += 1
	return clampi(n, 1, 4)


## HUD-banner uit een (gelezen) COLO_STATE. Leeg = geen banner.
static func banner_text(state: Dictionary) -> String:
	if not bool(state.get("ok", false)):
		return ""
	var w := int(state.get("w", 0))
	match str(state.get("ph", "")):
		PHASE_WAVE:
			var t := "Wave %d/%d - %d left" % [w, WAVES, int(state.get("left", 0))]
			if bool(state.get("boss", false)):
				t += " - BOSS"
			return t
		PHASE_PAUSE:
			return "Wave %d cleared - next in %ds" % [w, int(state.get("left", 0))]
		PHASE_DONE:
			return "Circuit cleared!"
	return ""

class_name SomArena
extends Node
## SoM-PROEF: realtime gevecht (Secret of Mana-stijl) in één DungeonRoom. Wordt door
## dungeon_room.gd aangemaakt als SomData.room_enabled(...) waar is; anders bestaat hij niet en
## loopt alles turn-based zoals altijd. Bazen zonder BossScript starten turn-based; met BossScript (D3)
## kunnen ze in Action via register().
##
## Party: de held die je bestuurt zit in de speler-node (camera, deuren, praten); de anderen zijn
## AI-bondgenoten (som_ally.gd). SWITCH (knop/toets C) wisselt: het lichaam van de speler en dat van de
## bondgenoot ruilen van held (sprite + plek), de camera glijdt mee. KO -> automatisch naar de volgende;
## game over pas als iedereen KO is.
## Speler: analoge joystick/toetsen, A = slag met wapenmeter (SomData.CHARGE_TIME), Ring (Tab) = pauze.
## Schade: dezelfde formule als battle.gd _physical_damage (atk*mult - def/2, +/-15%, min 1).
## Buit: EXP/goud/drops gaan in GameState.party/inventory/gold (zoals een gewonnen gevecht).
## Visuals (slag-boog, "!", balkjes, cijfers) zijn PLACEHOLDERS (in code getekend).

signal enemy_hit(monster: Node, damage: int)
signal enemy_defeated(monster: Node, exp_gain: int, gold_gain: int, drops: Array)
signal player_hit(damage: int)
signal member_down(hero_id: String)
signal player_defeated
signal hero_switched(hero_id: String)
## Slag geland (bij art: aan het begin van frame SomData.ATTACK_HIT_FRAME), met het aantal treffers.
signal swing_landed(hero_id: String, hits: int)
## Spreuk komt vrij (kaart-cast frame 2 / cast6 frame 4, of meteen zonder sheet): schade/genezing is toegepast.
signal spell_released(spell_id: String, caster_id: String)
signal ring_opened
signal ring_closed
signal action_resolved(text: String)
## Begin van elke vaste stap (vóór input en AI). Voor bots/AI-stoelen en tests: input die hier wordt gezet,
## verbruikt dezelfde stap.
signal sim_ticked(tick: int)
## Online co-op: de run eindigt pas als elke stoel down is. "wipe" gaat later naar het resultaatscherm.
signal coop_run_result(kind: String)
## P5c PR 2: colo-zegels. Alleen geëmit in een online_colo-kamer op de host.
signal colo_windup_interrupted(monster: Node)
signal colo_boss_hit(slot: int, top_slot: int)

const SomData := preload("res://scripts/data/som_data.gd")
const OnlineDlsFloor := preload("res://scripts/online/online_dls_floor.gd")
const BossScript := preload("res://scripts/som/boss_script.gd")
const GolemBoss := preload("res://scripts/som/golem_boss.gd")
const GolemFight := preload("res://scripts/som/golem_fight.gd")
const GolemStoryWin := preload("res://scripts/som/golem_story_win.gd")
const GolemBossView := preload("res://scripts/som/golem_boss_view.gd")
const PageWardenBoss := preload("res://scripts/som/page_warden_boss.gd")
const PageWardenFight := preload("res://scripts/som/page_warden_fight.gd")
const PageWardenView := preload("res://scripts/som/page_warden_view.gd")
const BossPhaseMachine := preload("res://scripts/som/boss_phase_machine.gd")
const ThreatTable := preload("res://scripts/som/threat_table.gd")
const TelegraphState := preload("res://scripts/som/telegraph_state.gd")
const GameData := preload("res://scripts/data/game_data.gd")
const BerggrotData := preload("res://scripts/data/berggrot_data.gd")
const DungeonRooms := preload("res://scripts/data/dungeon_rooms.gd")
const PartyActions := preload("res://scripts/party_actions.gd")
const SpellRules := preload("res://scripts/data/spell_rules.gd")
const DamageCalc := preload("res://scripts/battle/damage_calc.gd")
const SomHud := preload("res://scripts/som/som_hud.gd")
const SomRing := preload("res://scripts/som/som_ring.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")
const SomMove := preload("res://scripts/som/som_move.gd")
const SomSlide := preload("res://scripts/som/som_slide.gd")
const SomAlly := preload("res://scripts/som/som_ally.gd")
const SomCodex := preload("res://scripts/som/som_codex.gd")
const SomTargetLock := preload("res://scripts/som/som_target_lock.gd")
const SomActionAttacks := preload("res://scripts/data/som_action_attacks.gd")
const TelegraphAttack := preload("res://scripts/som/telegraph_attack.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
const SomHeavyData := preload("res://scripts/data/som_heavy_data.gd")
const SomFeelData := preload("res://scripts/data/som_feel_data.gd")
const SomStaggerData := preload("res://scripts/data/som_stagger_data.gd")
const SomStagger := preload("res://scripts/som/som_stagger.gd")
const SomPerfectDodgeData := preload("res://scripts/data/som_perfect_dodge_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const SomSignature := preload("res://scripts/som/som_signature.gd")
const SomShakeScript := preload("res://scripts/som/som_shake.gd")
const SomChainFeelScript := preload("res://scripts/som/som_chain_feel.gd")
const SomHitReact := preload("res://scripts/som/som_hitreact.gd")
const SomSfx := preload("res://scripts/audio/som_sfx.gd")
const SomGameFeelData := preload("res://scripts/data/som_gamefeel_data.gd")
const SomDeathGlitch := preload("res://scripts/som/som_death_glitch.gd")
const SomEnemyRead := preload("res://scripts/som/som_enemy_read.gd")
const TelegraphShape := preload("res://scripts/som/telegraph_shape.gd")
const TelegraphLayer := preload("res://scripts/som/telegraph_layer.gd")
const MapSprite := preload("res://scripts/map_sprite.gd")
const CombatZones := preload("res://scripts/som/combat_zones.gd")
const CombatRoots := preload("res://scripts/som/combat_roots.gd")
const CombatStamina := preload("res://scripts/som/combat_stamina.gd")
const MpRunLedgerC := preload("res://scripts/mp/mp_run_ledger.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpQuickSkillsC := preload("res://scripts/mp/mp_quick_skills.gd")
const MpPaperdollLookC := preload("res://scripts/mp/mp_paperdoll_look.gd")
const MpPaperdollSeatC := preload("res://scripts/mp/mp_paperdoll_seat.gd")
const MpColoDataC := preload("res://scripts/mp/mp_colo_data.gd")
const OnlineDlsRunC := preload("res://scripts/online/online_dls_run.gd")
const RING_ACTION := "som_ring"
const SWITCH_ACTION := "som_switch"
const DODGE_ACTION := "som_dodge"

var room: Node
var player: CharacterBody2D
## Held die nu bestuurd wordt (in de speler-node).
var active_id := "dennis"
## Wapenmeter van de bestuurde held 0..1 (1 = 100%).
var charge := 1.0
## MapMonster -> {"hp", "max_hp", "atk", "def", "exp", "gold", "drops", "data", "cd", "tele", "chase", "flash", "target"}
var enemies := {}
var allies: Array = []
## Onkwetsbaar-tijd per held-id.
var iframes := {}
var down := false
## Arena-colosseum: wel player_defeated, geen GameState.end_battle("lose"). Default uit = WM1 ongewijzigd.
var arena_mode := false
var hud: Node
var ring: Node
## Codex vangen in Action (scripts/som/som_codex.gd)
var codex: Node
## Doel-lock (tap + auto-lock in bereik)
var target_lock: Node2D
var gauge: Node2D
## Client-only screenshake (F4).
var shake: Node
var telegraph_layer: TelegraphLayer
var combat_zones := CombatZones.new()
var combat_roots := CombatRoots.new()
var combat_stamina := CombatStamina.new()
var _dodge_roll_ticks: Dictionary = {}
var _dodge_cd_ticks: Dictionary = {}
var _dodge_dir: Dictionary = {}
## F1 perfect dodge: leeftijd roll (ticks), ICD, counter-venster, held-flits (ticks).
var _pd_age: Dictionary = {}
var _pd_icd: Dictionary = {}
var _pd_counter: Dictionary = {}
var _pd_flash: Dictionary = {}
## F3 signatures: ICD per held-id (ticks); vijand aggro/slow in enemies[m].
var _sig_icd: Dictionary = {}
## Tests: laatste signature-heal en teller.
var last_sig_heal := 0
var sig_heal_total := 0
var sig_backstab_hits := 0
## Tests: perfect-events en tellers.
var perfect_event_ticks: Array = []
var perfect_count := 0
var last_perfect_hitstop := -1
## Tests: geforceerde aanval-id voor de volgende telegraaf-windup ("" = RNG).
var forced_enemy_attack := ""
## Keuze uit het ringmenu die na het sluiten "landt": {"kind": "item"/"spell", "id", "caster"}.
var queued := {}
var _queue_t := 0.0
var touch: Control
## Autotest: vaste joystick-stand (ZERO = echte input).
var forced_joy := Vector2.ZERO
## Co-op: ring opent zonder get_tree().paused (ActionCoopSession zet dit aan).
var coop_ring_no_pause := false
var coop_mode := false
var coop_sim_host := false
## Eén keer per arena: Easy-vloerherstel (50% en, op vloer 5, rust + apply_rest).
var _easy_entry_done := false
## MP-split fase 6: gewone vijanden op deze vloer (bij de eerste kill vastgezet; -1 = nog niet).
var _mp_floor_troops := -1
var coop_local_slot := -1
## Wipe alleen als elke meewerkende stoel down is. Solo blijft arena.down + _party_down.
var coop_wiped := false
var coop_wipe_tick := -1
var _coop_tick := 0
var _coop_down: Dictionary = {}
## Zelfde `revives` als op het stoel-record, geparkeerd zolang dat record weg is.
## Alleen _coop_begin_revive_run wist dit. Geen aparte teller.
var _coop_revive_keep: Dictionary = {}
var coop_ring: CanvasLayer = null
var _coop_slots: Dictionary = {}
var _coop_avatars: Dictionary = {}
## Online stoelen (M6). Null = LAN/solo; dan blijft allies_enabled zoals het was.
var seat_controller = null
var _ai_bodies: Dictionary = {}
var _coop_lock_idx: Dictionary = {}
var _enemy_order: Array = []
var _coop_attack_cd: Dictionary = {}
## T29: per co-op-slot swing-lock (s), host-autoritatief; zelfde gate als swing_lock in single-player.
var _coop_swing_lock: Dictionary = {}
const COOP_MIN_SWING_LOCK := 0.35
var _coop_snap: Dictionary = {}
## Kaartsprites en aanvalsanimaties per held-id (geladen in setup; ontbreekt = placeholder).
var sheets := {}
var attack_texs := {}
## T26: eigen hit2/finisher-sheets per held: id -> {"hit2": Texture2D, "finisher": Texture2D}.
var step_texs := {}
## Kaart-cast sheets (SomData.MAP_CAST), één keer geladen in setup() — geen load() tijdens cast.
var map_cast_texs := {}
## Voor de autotest: laatste schade, laatste melding, tellers.
var last_enemy_damage := 0
## Client-only FX-keuze voor de volgende damage_enemy (geen sim-state).
var _pending_impact_element := ""
var _pending_chain_step := -2
var _pending_heavy_level := 0
var last_player_damage := 0
var last_hit_id := ""
var last_attacker := ""
var last_text := ""
var attacks := 0
var switches := 0
## Autotest: bondgenoten even stilzetten (false = geen AI-tick).
var allies_enabled := true
## Resterende tijd tot de volgende B-spreuk (SomData.B_CAST_COOLDOWN).
var b_cast_cd := 0.0
## Zolang de slag-animatie loopt vult de meter niet (SomData.CHARGE_AFTER_ANIM).
var swing_lock := 0.0
## Laatste slag was vol (stagger: telegraaf afbreken + knockback alleen bij 100%).
var _full_swing := true
## 3-slag aanvalsketen (SomChainData, alleen Action), per actor (held-id: speler, bondgenoot-AI, co-op-peer):
## {"next": 0 hit1 / 1 hit2 / 2 finisher, "window": venster-ticks (0 = dicht), "state": laatste staat, "last": laatste stap}.
## Elke actor heeft een eigen keten; host-autoritatief (alleen sim_step / coop_host_step tellen).
var chains: Dictionary = {}
## Opgeladen zware slag (SomHeavyData, alleen Action), per actor: held-id -> vastgehouden ticks sinds het indrukken.
var heavy_hold: Dictionary = {}
## Bondgenoot-AI die nu oplaadt: held-id -> doelniveau.
var _ai_heavy: Dictionary = {}
## Tests: aantal zware slagen en het niveau/de staat van de laatste.
var heavy_releases := 0
var last_heavy_level := 0
## Snelkoppelingen naar de keten van de bestuurde held (tests/HUD).
var chain_next: int:
	get:
		return chain_of(active_id)["next"]
var chain_window_ticks: int:
	get:
		return chain_of(active_id)["window"]
var chain_state: String:
	get:
		return chain_of(active_id)["state"]
var chain_last_step: int:
	get:
		return chain_of(active_id)["last"]
## Held waarvan de keten loopt (bestuurde held), "" = geen open keten.
var chain_owner: String:
	get:
		var c: Dictionary = chain_of(active_id)
		return active_id if int(c["next"]) != 0 or int(c["window"]) != 0 else ""
## Tests: aantal resets (venster verlopen / dodge / held gewisseld) en de laatste hitstop/knockback.
var chain_resets := 0
var last_hitstop_ticks := 0
var last_knockback_tiles := 0
var b_casts := 0
## Alleen voor tests/vergelijk-shots: held-ids waarvoor de kaart-cast uit staat (dan cast6 of direct).
var map_cast_uit: Array = []

## Eén seeded RNG voor alle toeval in dit gevecht (schade-spreiding, drops, achtervolg-start, bondgenoot-keuze,
## Codex-vangkans). Standaard willekeurig (randomize, zelfde gedrag als de globale randf); seed_rng(n) maakt een
## gevecht reproduceerbaar (--combatrngtest, COMBAT_DESIGN.md §16).
var rng := RandomNumberGenerator.new()
var rng_seed := 0

## D3 PR C: arena-hook voor de realtime Golem (kennis_beest, WM1). Standaard AAN (Dennis): in GOLEM_RT_ROOMS
## vecht de Golem realtime; zet false om turn-based te forceren (tests). Alleen GOLEM_RT_ROOMS.
static var golem_rt_enabled := true
const GOLEM_RT_ROOMS := ["archief_golemhal"]
## Wij registreerden GolemBoss in BossScript.REGISTRY (ensure_registered) -> bij _exit_tree weer weg.
var _golem_registered_here := false
## Event-log van de Golem-hook (tests/HUD): {tick, type, ...} uit GolemFight.take_events().
var golem_events: Array = []
## Tests: zette de laatste Golem-winst in deze arena de verhaal-beat (true) of was hij al gedaan (false)?
var golem_story_fired := false
## Tests: aantal keer dat _golem_strike draaide (één per attack_hit).
var golem_strike_count := 0
## Tests: aantal hit_member-aanroepen vanuit _golem_strike (schade alleen daar).
var golem_strike_hit_member_count := 0
## M9a: Page Warden alleen in online co-op (coop_mode + baas-sleutel 10). Solo blijft turn-based.
var _page_registered_here := false
var page_events: Array = []
## Log voor tests. Oudere entries vallen weg; de verwerking zelf blijft voor elke event.
const PAGE_EVENT_CAP := 64
var page_threat: ThreatTable = null
## Colo-baas/elite: vijand-node -> ThreatTable. Leeg buiten de colo. Doelkeuze blijft ongewijzigd.
var colo_threat: Dictionary = {}
## Baas/elite-treffers per stoel (terugval als alle threat 0 is).
var colo_tank_hits: Array[int] = [0, 0, 0, 0]
## Tijdens _colo_land: monsters waarvoor Control al via _colo_tg_interrupt ging.
var _colo_ctl_land_seen: Dictionary = {}
var page_strike_count := 0
var page_strike_hits := 0
var _page_range_scratch: Array = []


func _init() -> void:
	rng.randomize()


## Zet de seed van dit gevecht (0 = willekeurig, zoals voorheen).
func seed_rng(s: int) -> void:
	rng_seed = s
	if s == 0:
		rng.randomize()
	else:
		rng.seed = s


func setup(p_room: Node) -> void:
	room = p_room
	player = room.player
	name = "SomArena"
	_ensure_actions()
	# Geheugen: alleen de sheets van de party (en de reserve) vooraf; andere helden (bv. een co-op-peer) via _ensure_attack_sheets().
	for id in _held_ids_nodig():
		_ensure_attack_sheets(id)
		_laad_held_cast(id)
	# leider-behoud: de held die je met SWAP koos (GameState.leader_id), terugval Dax bij KO / niet in de party
	active_id = GameState.active_leader()
	if member(active_id).is_empty():
		active_id = str(GameState.party[0].get("id", "dennis")) if not GameState.party.is_empty() else "dennis"
	for m in room.monsters:
		register(m)
	# Action: analoge beweging + joystick, 24x32-kaartsprite, soepele camera
	touch = room.get_node_or_null("TouchControls/Control") as Control
	if touch and "joystick_mode" in touch:
		touch.joystick_mode = true
	if touch and "analog_only" in touch:
		touch.analog_only = true      # alleen joy_raw; geen move_*-stappen (anders dubbele beweging)
	player.set_analog(analog_dir, SomData.MOVE_SPEED)
	player.facing_provider = Callable(self, "_lock_facing")
	_apply_player_sheet()
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.position_smoothing_enabled = true
		cam.position_smoothing_speed = SomData.CAMERA_SMOOTH
		shake = SomShakeScript.new()
		shake.name = "SomShake"
		shake.setup(cam)
		add_child(shake)
	var objects := room.get_node("Objects")
	# Co-op: geen solo SomAlly-bondgenoten; alleen CoopAvatar per stoel.
	if not GameState.coop_in_session():
		var slot := 0
		for h in GameState.party:
			var id := str(h.get("id", ""))
			if id == active_id:
				continue
			var a: CharacterBody2D = SomAlly.new()
			objects.add_child(a)
			a.setup(self, id, slot)
			allies.append(a)
			slot += 1
	codex = SomCodex.new()
	codex.name = "SomCodex"
	codex.arena = self
	add_child(codex)
	hud = SomHud.new()
	hud.arena = self
	add_child(hud)
	ring = SomRing.new()
	ring.arena = self
	add_child(ring)
	gauge = SomFx.Gauge.new()
	gauge.arena = self
	objects.add_child(gauge)
	target_lock = SomTargetLock.new()
	target_lock.name = "SomTargetLock"
	target_lock.setup(self)
	objects.add_child(target_lock)
	telegraph_layer = TelegraphLayer.new()
	objects.add_child(telegraph_layer)
	objects.move_child(telegraph_layer, 0)
	for h in GameState.party:
		combat_stamina.init_member(str(h.get("id", "")))


## Kaartsheet van Dax via KaartStijl (#169): speler_sheet() van het gebied van deze kamer als Dax leidt
## (anders, of zonder gebied, held_sheet("Dax") = dezelfde vaste partijsheet HELD_VAST["dax"]).
## Pas als KaartStijl niets heeft: SomData.SHEETS["dennis"].
func dax_sheet_path() -> String:
	var p := ""
	if not GameState.party.is_empty() and str(GameState.party[0].get("id", "")) == "dennis":
		var gebied := KaartStijl.gebied_van_map(str(room.scene_file_path)) if room != null else ""
		p = KaartStijl.speler_sheet(gebied if gebied != "" else "wilgendal")
	if p == "" or not ResourceLoader.exists(p):
		p = KaartStijl.held_sheet("Dax")
	if p == "" or not ResourceLoader.exists(p):
		p = str(SomData.SHEETS["dennis"])
	return p


static func _ensure_actions() -> void:
	for pair in [[RING_ACTION, KEY_TAB], [SWITCH_ACTION, KEY_C], [DODGE_ACTION, KEY_X]]:
		if InputMap.has_action(pair[0]):
			continue
		InputMap.add_action(pair[0])
		var ev := InputEventKey.new()
		ev.physical_keycode = pair[1]
		InputMap.action_add_event(pair[0], ev)


## Held-pose van RPG ART ("hurt", "ko", "cast"); null = ontbreekt.
func pose_tex(id: String, kind: String) -> Texture2D:
	return SomFx.tex(str(SomData.HERO_POSES.get(id, {}).get(kind, "")))


func sheet_for(id: String) -> Texture2D:
	if not sheets.has(id) and room != null and SomData.SHEETS.has(id):
		_laad_sheet(id)
	return sheets.get(id, null)


## Held-id's waarvan deze arena kaart- en aanvalssheets nodig heeft: party + reserve, altijd Dax.
func _held_ids_nodig() -> Array[String]:
	var ids: Array[String] = ["dennis"]
	for h in GameState.party + GameState.party_bench:
		var id := str(h.get("id", ""))
		if id != "" and SomData.SHEETS.has(id) and not ids.has(id):
			ids.append(id)
	return ids


func _laad_sheet(id: String) -> void:
	var path := str(SomData.SHEETS.get(id, ""))
	if id == "dennis":
		path = dax_sheet_path()
	if path != "" and ResourceLoader.exists(path):
		sheets[id] = load(path)


## Kaart-cast (+ fx) voor een held; setup() en join_party_hero() — geen load() tijdens cast.
func _laad_held_cast(id: String) -> void:
	if map_cast_texs.has(id) or not SomData.MAP_CAST.has(id):
		return
	var mc: Dictionary = SomData.MAP_CAST[id]
	var sheet_path := str(mc.get("sheet", ""))
	if sheet_path == "" or not ResourceLoader.exists(sheet_path):
		return
	var fx_path := str(mc.get("fx", ""))
	map_cast_texs[id] = {
		"sheet": load(sheet_path),
		"fx": load(fx_path) if fx_path != "" and ResourceLoader.exists(fx_path) else null,
	}


## Held sluit aan terwijl deze arena al draait (rekruut, story join): cast-sheets + bondgenoot-body.
func join_party_hero(id: String) -> void:
	if room == null or id == "" or not GameState.has_member(id):
		return
	_laad_held_cast(id)
	if coop_mode or not allies_enabled or id == active_id or ally_of(id) != null:
		return
	if not GameState.party.any(func(h): return str(h.get("id", "")) == id):
		return
	var objects: Node = room.get_node_or_null("Objects")
	if objects == null:
		return
	var a: CharacterBody2D = SomAlly.new()
	objects.add_child(a)
	a.setup(self, id, allies.size())
	allies.append(a)


func _apply_player_sheet() -> void:
	var tex := sheet_for(active_id)
	if tex and player.has_method("zet_sheet"):
		player.zet_sheet(tex)


## Bestaande vijand-data (game_data.gd / berggrot_data.gd) met hetzelfde kamerniveau als het gevecht.
func enemy_stats(m: Node) -> Dictionary:
	# Online DLS: schaal op het "floor"-veld (eff). Solo en de WM1-sandbox gaan hier niet langs.
	# room is een Node: Object.get heeft één argument. null == true is false, zonder bool(null).
	if coop_mode and room != null and room.get("online_dls") == true:
		return OnlineDlsFloor.action_stats(m, self)
	var id: String = m.enemy_id
	var base: Dictionary = GameData.ENEMIES.get(id, {})
	if base.is_empty():
		base = BerggrotData.enemy(id)
	var d := base.duplicate(true)
	var t: int = room.tier()
	if t > 0 and not bool(d.get("unique", false)) and d.has("max_hp"):
		var in_archief: bool = DungeonRooms.ROOMS.has(room.room_id)
		d = GameData.apply_archief_tier(d, t, true, str(room.room_id)) if in_archief else GameData.apply_tier(d, t)
	if m.boss and BossScript.has_script(id):
		var n: int = GameState.party.size() if GameState.party.size() > 0 else 1
		return SomData.action_boss_stats(d, n)
	return SomData.apply_action_area(d, room.room_id, t)      # alleen Action; bazen/uniek ongewijzigd


## D3 PR C: geldt de realtime Golem-hook voor dit monster in deze kamer?
func golem_rt_applies(m: Node) -> bool:
	return golem_rt_enabled and m != null and bool(m.boss) and str(m.enemy_id) == GolemBoss.ENEMY_ID \
			and room != null and "room_id" in room and GOLEM_RT_ROOMS.has(str(room.room_id))


## M9a: Page Warden realtime alleen in online co-op, baas-sleutel 10 (niet The Voice op 99).
## Zonder coop_mode blijft de Classic-baas turn-based (geen script op "papiergeest").
func page_warden_rt_applies(m: Node) -> bool:
	if not coop_mode or m == null or not is_instance_valid(m):
		return false
	if not bool(m.get("boss")):
		return false
	if str(m.get("enemy_id")) != PageWardenBoss.ENEMY_ID:
		return false
	return int(m.get("floor_nr")) == PageWardenBoss.BOSS_KEY


## GolemFight van een geregistreerde Golem (of null).
func golem_fight_of(m: Node) -> GolemFight:
	if not enemies.has(m):
		return null
	return enemies[m].get("golem", null)


func _exit_tree() -> void:
	for m in enemies.keys():
		if enemies[m].get("golem", null) != null:
			_golem_clear_visuals(m, enemies[m])
		if enemies[m].get("page_warden", null) != null or enemies[m].get("page_view", null) != null:
			_page_clear_visuals(m, enemies[m])
	if _golem_registered_here:
		GolemBoss.unregister()
		_golem_registered_here = false
	if _page_registered_here:
		PageWardenBoss.unregister()
		_page_registered_here = false
		page_threat = null
	if not _pd_seats.is_empty():
		_pd_finish_bakes()       # MP fase 9b: lopende paper-doll-bakes afronden vóór de arena weg is


func register(m: Node) -> void:
	if m == null or enemies.has(m):
		return
	var eid := str(m.enemy_id)
	var golem_rt := golem_rt_applies(m)
	if golem_rt and not BossScript.has_script(eid):
		GolemBoss.ensure_registered()
		_golem_registered_here = true
	# Page Warden: alleen co-op + sleutel 10. Zonder die tak blijft de voorwaarde hieronder
	# byte-gelijk aan de oude baas-check (geen script → niet in Action).
	var page_rt := page_warden_rt_applies(m)
	if page_rt and not BossScript.has_script(PageWardenBoss.SCRIPT_ID):
		PageWardenBoss.ensure_registered()
		_page_registered_here = true
	if m.boss and not page_rt and not BossScript.has_script(eid):
		return
	var d := enemy_stats(m)
	if d.is_empty():
		return
	m.moves = false      # zijn eigen willekeurige wandeling uit; de AI hieronder stuurt
	var entry := {"hp": int(d.get("max_hp", 1)), "max_hp": int(d.get("max_hp", 1)), "atk": int(d.get("atk", 1)),
			"def": int(d.get("def", 0)), "exp": int(d.get("exp", 0)), "gold": int(d.get("gold", 0)),
			"drops": d.get("drops", []), "data": d, "cd": 0.6, "tele": 0.0, "chase": rng.randf() * SomData.CHASE_INTERVAL,
			"flash": 0.0, "target": ""}
	if Settings.action_battles():
		SomStagger.init_entry(entry)
	if golem_rt:
		# Fases, kern-venster, schadeplafond per fasedrempel en 90 ticks fasewissel: GolemFight (PR B).
		var fseed := rng_seed if rng_seed != 0 else hash(str(room.room_id))
		var fight := GolemFight.new(int(entry["max_hp"]), fseed)
		entry["golem"] = fight
		entry["hp"] = fight.hp()
		# Visuele telegraaf alleen (TelegraphLayer). Schade blijft uitsluitend in _golem_strike.
		entry["tg"] = TelegraphAttack.new()
		enemies[m] = entry
		_ensure_golem_view(m, entry)
		return
	if page_rt:
		# Stats uit baas-sleutel 10, niet uit de kamertier of de effectieve verdieping.
		var st := PageWardenBoss.stats_for_seats(_page_seat_count())
		entry["hp"] = int(st["max_hp"])
		entry["max_hp"] = int(st["max_hp"])
		entry["atk"] = int(st["atk"])
		entry["def"] = int(st["def"])
		entry["exp"] = int(st.get("exp", entry["exp"]))
		entry["gold"] = int(st.get("gold", entry["gold"]))
		entry["data"] = st
		entry["tg"] = TelegraphAttack.new()
		enemies[m] = entry
		# Beeld op host én gast. Alleen de host maakt het gevecht (en verbruikt daar rng.randi).
		_ensure_page_view(m, entry)
		if coop_sim_host:
			if page_threat == null:
				page_threat = ThreatTable.new()
			# Seed uit de arena-RNG (geen globale randi). Zelfde arena-seed → zelfde baas.
			var fight := PageWardenFight.new(int(entry["max_hp"]), rng.randi())
			entry["page_warden"] = fight
			entry["hp"] = fight.hp()
		return
	if SomActionAttacks.has_telegraph_attack(eid):
		var aid := SomActionAttacks.default_attack_for_enemy(eid)
		var tg := TelegraphAttack.new()
		tg.configure(SomActionAttacks.attack(aid), SomActionAttacks.cooldown_ms(room.room_id, room.tier()))
		entry["tg"] = tg
	enemies[m] = entry
	colo_bind_threat(m)


## MP-split fase 6: kill-beloning volgens P8 (budget per vloer, baasvloer 40/60) in MpSession.ledger.
## Elke stoel-held krijgt de volle EXP live (level-up, modusplafond) en het goud; drops per stoel.
func _mp_credit_kill(m: Node, e: Dictionary) -> Dictionary:
	var out := {"exp": 0, "gold": 0, "got": []}
	if not OnlineDlsRun.active or GameState.mp == null:
		return out
	# P5 Colosseum: geen kill-beloning; de host betaalt per gehaalde golf (MpColoDirector.pay_wave, D16).
	if OnlineDlsRun.is_colo():
		return out
	var boss_kill: bool = m.get("boss") == true
	if _mp_floor_troops < 0:
		var left := 0
		for k in enemies.keys():
			if is_instance_valid(k) and k.get("boss") != true:
				left += 1
		_mp_floor_troops = maxi(1, left + (0 if boss_kill else 1))
	var res := MpRunLedgerC.credit_kill(GameState.mp, OnlineDlsRun.mode, OnlineDlsRun.floor_no, _mp_floor_troops, boss_kill)
	out["exp"] = int(res["exp"])
	out["gold"] = int(res["gold"])
	var lines: Array[String] = [SomData.TXT_EXP % [out["exp"], out["gold"]]]
	lines.append_array(res["messages"])
	for d in e["drops"]:
		if typeof(d) == TYPE_DICTIONARY and GameData.ITEMS.has(str(d.get("item", ""))) and rng.randf() < float(d.get("chance", 0.0)):
			var id := str(d["item"])
			MpRunLedgerC.credit_item(GameState.mp, id, 1)
			(out["got"] as Array).append(id)
			lines.append(SomData.TXT_GOT % PartyActions.item_name(id))
	_say("\n".join(lines))
	return out


# ---------------------------------------------------------------- party
func member(id: String) -> Dictionary:
	if mp_seats_live():
		return _mp_seat_member(id)
	return GameState.member(id) if GameState.has_member(id) else {}


## De bestuurde held. In MP geen terugval op party[0]/Dax (PLAN §4).
func hero() -> Dictionary:
	var h := member(active_id)
	if h.is_empty() and not mp_seats_live() and not GameState.party.is_empty():
		return GameState.party[0]
	return h


## MP-split fase 5: in MP met gebouwde stoelen leest de arena GameState.mp.seats.
func mp_seats_live() -> bool:
	return GameState.in_mp() and GameState.mp != null and GameState.mp.has_seats()


## P5 Colosseum (gast): publieke doorgeefluik naar _defeat_enemy voor een vijand die de host niet meer heeft.
## Geen eigen logica; solo roept dit nooit aan (alleen OnlineRunScene._colo_guest_drop in een circuit).
func mp_remove_enemy(m: Node) -> void:
	_defeat_enemy(m)


## Seat-id ("mp_s1") of de arena-held-id van een stoel; bij dubbele klasse wint de eigen stoel.
func _mp_seat_member(id: String) -> Dictionary:
	var seat: int = GameState.mp.seat_of_id(id)
	if seat < 0 and str(_coop_slots.get(coop_local_slot, "")) == id:
		seat = coop_local_slot
	if seat < 0:
		for slot in _coop_slots.keys():
			if str(_coop_slots[slot]) == id:
				seat = int(slot)
				break
	return GameState.mp.seat_hero(seat) if seat >= 0 else {}


func is_alive(id: String) -> bool:
	return int(member(id).get("hp", 0)) > 0


func ally_of(id: String) -> Node:
	for a in allies:
		if a.hero_id == id:
			return a
	return null


## Node (speler of bondgenoot) van een held.
## MP fase 9b: in MP ook de remote stoel (CoopAvatar), zodat hurt/dodge/heal-gloed en body_of op het juiste lichaam
## vallen (P9 §1.3). Solo, Classic en LAN-co-op zonder MP-stoelen: ongewijzigd.
func node_of(id: String) -> Node2D:
	if id == active_id:
		return player
	if coop_mode and mp_seats_live():
		var b := _pd_seat_body(id)
		if b != null and is_instance_valid(b):
			return b
	return ally_of(id)


## Lichaamsmidden van een held-node (24x32-sprite).
## MP: als node_of null is (stoel gemapt maar avatar nog niet gespawnd, of stoel net vertrokken) geeft dit
## Vector2.INF terug — geen stille terugval op player.position. Aanroepers slaan INF over (geen doel).
## Solo / Classic / LAN-co-op: ongewijzigd (terugval op de lokale speler).
func body_of(id: String) -> Vector2:
	var n := node_of(id)
	if n != null:
		return n.position + Vector2(0, SomData.BODY_Y)
	if coop_mode and mp_seats_live():
		return Vector2.INF
	return player.position + Vector2(0, SomData.BODY_Y)


func body() -> Vector2:
	return body_of(active_id)


func party_ids() -> Array[String]:
	var out: Array[String] = []
	for h in GameState.party:
		out.append(str(h.get("id", "")))
	return out


## Levend partylid met het laagste HP-deel onder 'below' ({} = niemand).
func lowest_member(below: float) -> Dictionary:
	var best := {}
	var best_r := below
	for h in GameState.alive_heroes():
		var r := float(h["hp"]) / maxf(1.0, float(h["max_hp"]))
		if r < best_r:
			best_r = r
			best = h
	return best


## Volgende levende held in SomData.SWITCH_ORDER na 'from' ("" = niemand).
func next_alive(from: String) -> String:
	var order: Array[String] = []
	for id in SomData.SWITCH_ORDER:
		if GameState.has_member(id):
			order.append(id)
	for id in party_ids():
		if not order.has(id):
			order.append(id)
	var i := order.find(from)
	for k in range(1, order.size() + 1):
		var id := order[(i + k) % order.size()]
		if is_alive(id) and id != from:
			return id
	return ""


## SWITCH: besturing naar de volgende levende held. Speler-lichaam en bondgenoot-lichaam ruilen van held
## (sprite + plek); de camera glijdt mee. Geeft de nieuwe held-id ("" = niets gewisseld).
func switch_hero(to := "") -> String:
	var nxt := to if to != "" else next_alive(active_id)
	if nxt == "" or nxt == active_id or not is_alive(nxt):
		return ""
	var a := ally_of(nxt)
	if a == null:
		return ""
	# Alleen een echte wissel stopt de shake (een mislukte tik laat hem doorlopen).
	if shake != null:
		shake.stop()
	if a.in_wall():
		a._teleport()      # anders belandt de bestuurde held in de muur en kan hij niet meer lopen
	combat_roots.clear_member(active_id)
	combat_stamina.clear_member(active_id)
	chain_reset(active_id)       # wissel: venster en keten van beide helden meteen dicht
	chain_reset(nxt)
	var old := active_id
	var p_pos: Vector2 = player.position
	var p_face: Vector2i = player.facing
	player.position = a.position
	player.set("_target", a.position)
	player.facing = a.facing
	a.position = p_pos
	a.facing = p_face
	active_id = nxt
	GameState.set_leader(nxt)
	a.set_hero(old)
	_ensure_attack_sheets(nxt)
	_apply_player_sheet()
	var c := charge
	charge = a.charge
	a.charge = c
	switches += 1
	_say(SomData.TXT_NOW % str(hero().get("name", nxt)))
	hero_switched.emit(nxt)
	return nxt


func analog_dir() -> Vector2:
	if _dodge_roll_ticks.get(active_id, 0) > 0:
		return _dodge_dir.get(active_id, Vector2.ZERO)
	var base := Vector2.ZERO
	if forced_joy != Vector2.ZERO:
		base = SomMove.joy_to_dir(forced_joy)
	elif touch and "joy_raw" in touch and touch.joy_raw != Vector2.ZERO:
		base = SomMove.joy_to_dir(touch.joy_raw)
	else:
		base = SomMove.keys_to_dir()
	if combat_roots.blocks_movement(active_id):
		return Vector2.ZERO
	return base * _zone_slow_mult_for_id(active_id)


func _lock_facing() -> Vector2i:
	return target_lock.facing_for_player() if target_lock else Vector2i.ZERO


func _attack_suppressed() -> bool:
	return target_lock != null and int(target_lock.suppress_attack_frame) == Engine.get_process_frames()


## Schermtik op een monster (touch_controls); true = lock verwerkt, geen A/joy.
func try_lock_tap(viewport_pos: Vector2) -> bool:
	return target_lock.try_tap_viewport(viewport_pos) if target_lock else false


func active() -> bool:
	return not down and room != null and room.monsters_active() and not ring.is_open


## --- vaste simulatiestap (roadmap stap 3, COMBAT_DESIGN.md §16) ---
## De gevechtslogica (meters, iframes, wachtrij, bondgenoten, vijand-AI) loopt in vaste stappen van 1/60 s,
## los van de framerate. _process leest alleen input (per frame, zoals voorheen) en tekent; advance() zet
## frametijd om in stappen. Bij 60 fps is dat precies één stap per frame, dus gelijk aan het oude gedrag.
const CombatSim := preload("res://scripts/som/combat_sim.gd")
const TICK_HZ := CombatSim.TICK_HZ
const TICK_DT := CombatSim.TICK_DT
## Plafond per frame (geen "spiral of death" na een hapering); de rest van de achterstand vervalt.
const MAX_TICKS_PER_FRAME := CombatSim.MAX_TICKS_PER_FRAME
## Pure klok (stap 3b). sim_tick/_tick_acc blijven als namen voor tests en HUD.
var clock := CombatSim.new()
var sim_tick: int:
	get:
		return clock.tick
var _tick_acc: float:
	get:
		return clock.acc
## Animaties waarvan de arena de tijd stuurt (treffer/vrijgave op de vaste stap, niet op frametijd).
var _sim_anims: Array = []
## Input van dit frame, verbruikt door de eerstvolgende stap (zelfde volgorde als voorheen).
var _pending := {"switch": false, "attack": false, "cast": false, "dodge": false}
## Framerate-eerlijkheid van de meter: input wordt per frame gelezen, dus bij een frame van n stappen kan
## een volle meter tot n-1 stappen onopgemerkt blijven (30 fps: 1 stap per slag, en dat telt op).
## _full_ticks = stappen dat de meter al vol is; _input_frame_ticks = stappen van het frame waarin de input
## gelezen werd (vorige advance()). Bij 60 fps (of step_ticks/co-op) is dat 1, dus geen correctie.
var _full_ticks := 0
var _input_frame_ticks := 1


func _process(delta: float) -> void:
	if not _pd_seats.is_empty():
		_pd_tick()          # MP fase 9b: paper-doll-loopsprites (leeg in solo)
		_mp_fx_guest_step(delta)     # MP fase 9e: gast-FX op het release-frame (alleen met wachtende FX)
	if room == null or GameState.party.is_empty():
		return
	if coop_mode and not coop_sim_host:
		if target_lock:
			target_lock.tick(delta)
		if Input.is_action_just_pressed(RING_ACTION) and active():
			open_ring()
		return
	if Input.is_action_just_pressed(RING_ACTION) and active():
		open_ring()
		return
	if not active():
		_pending = {"switch": false, "attack": false, "cast": false, "dodge": false}
		if target_lock:
			target_lock.tick(delta)      # wist alleen de markers (arena niet actief)
		# Alleen lopende slag/cast-animaties (geen stick/A/B-input, geen vijand-AI).
		if _combat_sim_busy():
			advance_busy_anims(delta)
		return
	if Input.is_action_just_pressed(SWITCH_ACTION) and not coop_mode:
		_pending["switch"] = true
	if Input.is_action_just_pressed("interact") and Engine.get_process_frames() != ring.closed_frame \
			and not _attack_suppressed():
		_pending["attack"] = true
	_pending["hold"] = Input.is_action_pressed("interact")      # vasthouden = opladen (SomHeavyData)
	if Input.is_action_just_pressed(DODGE_ACTION):
		_pending["dodge"] = true
	if Input.is_action_just_pressed("cancel") and Engine.get_process_frames() != ring.closed_frame:
		_pending["cast"] = true
	if player:
		player.analog_speed = _analog_speed()
	advance(delta)


## Frametijd -> vaste stappen. Geeft het aantal gedraaide stappen (tests: --combattick).
func advance(delta: float) -> int:
	var n := clock.frames_to_ticks(delta)
	for i in n:
		sim_step()
	if n > 0:
		_input_frame_ticks = n
	return n


## Arena niet actief (menu/dialog): alleen animaties en wachtrij-spreuken afronden, geen input/AI.
func advance_busy_anims(delta: float) -> int:
	var n := clock.frames_to_ticks(delta)
	for i in n:
		_busy_anim_step()
	return n


func _busy_anim_step() -> void:
	var dt := TICK_DT
	clock.tick += 1
	sim_ticked.emit(clock.tick)
	swing_lock = maxf(0.0, swing_lock - dt)
	charge = CombatSim.charge_after(charge, swing_lock, SomData.CHARGE_AFTER_ANIM, SomData.CHARGE_TIME, dt)
	CombatSim.tick_down(iframes, dt)
	if not queued.is_empty():
		_queue_t -= dt
		if _queue_t <= 0.0:
			var q := queued
			queued = {}
			resolve(q)
	_sim_world(dt)


## Eén stap van 1/60 s. Zelfde volgorde als het oude _process.
func sim_step() -> void:
	var dt := TICK_DT
	# T1: een host die door de sessie gedreven wordt (coop_host_step per tick) tikt de wereld daar al; sim_step
	# slaat die systemen dan over (anders 2 ticks per frame). Solo/Classic: coop_mode == false → ongewijzigd.
	var host_driven := coop_mode and coop_sim_host and coop_host_driven
	clock.tick += 1
	sim_ticked.emit(clock.tick)
	if target_lock and not host_driven:
		target_lock.tick(dt)
	if not host_driven:
		swing_lock = maxf(0.0, swing_lock - dt)
	charge = CombatSim.charge_after(charge, swing_lock, SomData.CHARGE_AFTER_ANIM, SomData.CHARGE_TIME, dt)
	_full_ticks = _full_ticks + 1 if charge >= 1.0 else 0
	CombatSim.tick_down(iframes, dt)
	if not host_driven:
		_tick_chain()
	if _pending["switch"]:
		_pending["switch"] = false
		switch_hero()
	if _pending["dodge"]:
		_pending["dodge"] = false
		try_active_dodge(active_id, _dodge_facing_dir(active_id))
	b_cast_cd = maxf(0.0, b_cast_cd - dt)
	if _pending["attack"] and SomChainData.TAP_GATE and swing_lock > 0.0:
		_pending["attack"] = false      # F5: tik tijdens eigen slag-animatie telt niet
	if _pending["attack"]:
		_pending["attack"] = false
		attack()
		if Settings.action_battles() and is_alive(active_id):
			heavy_hold[active_id] = 0          # indrukken start de vasthoud-teller
	if _ai_heavy.has(active_id):
		# held werd bestuurd terwijl zijn bondgenoot-AI een zware slag oplaadde (wissel/active_id gezet):
		# die AI-lading hoort bij het bondgenoot-lichaam, niet loslaten als slag van de speler.
		heavy_cancel(active_id)
	heavy_tick(active_id, bool(_pending.get("hold", false)), player, 1.0)
	if _pending["cast"]:
		_pending["cast"] = false
		quick_cast()
	if not queued.is_empty():
		_queue_t -= dt
		if _queue_t <= 0.0:
			var q := queued
			queued = {}
			resolve(q)
	if allies_enabled:
		for a in allies:
			a.tick(dt)
			_tick_ally_dodge_ai(a)
		_tick_ally_heavy()
	if not host_driven:
		_tick_stamina_and_dodge()
	_tick_stagger()
	_tick_signatures()
	if not host_driven:
		_tick_perfect_dodge_pre()
	_tick_hitreact(dt)
	if host_driven:
		return        # wereld (vijand-AI, zones, roots, _sim_world, flash) tikt in coop_host_step
	for m in enemies.keys():
		if is_instance_valid(m):
			_enemy_ai(m, dt)
		else:
			enemies.erase(m)
	_tick_zones()
	_tick_roots()
	_sim_world(dt)
	_tick_perfect_flash_vis()


## Wereld op de vaste stap: tegelbeweging van de vijanden (MapMonster.sim_move) en de arena-animaties
## (SomFx.Anim.step: treffer- en vrijgaveframe). Ook voor de co-op-host (coop_host_step).
func _tick_hitreact(dt: float) -> void:
	for m in enemies.keys():
		if is_instance_valid(m) and SomHitReact.active(m):
			SomHitReact.tick(m, dt)


func _sim_world(dt: float) -> void:
	for m in enemies.keys():
		if is_instance_valid(m) and m.has_method("sim_move"):
			m.sim_driven = true
			if m.is_processing():        # pose/defeat zet set_process(false) = staat stil (zoals voorheen)
				m.sim_move(dt)
	var keep: Array = []
	for a in _sim_anims:
		if is_instance_valid(a) and not a.is_queued_for_deletion():
			a.step(dt)
			if is_instance_valid(a) and not a.is_queued_for_deletion():
				keep.append(a)
	_sim_anims = keep
	_sync_telegraph_draw()


## Animatie op de vaste stap zetten (geen eigen _process-tijd meer).
func _drive(anim: Node) -> Node:
	if anim != null and "sim_driven" in anim:
		anim.sim_driven = true
		_sim_anims.append(anim)
	return anim


## Tests/sim: n stappen zonder frametijd (input per stap: geen framecorrectie).
func step_ticks(n: int) -> void:
	_input_frame_ticks = 1
	for i in n:
		sim_step()


## B: de bestuurde held tovert zijn snelspreuk (SomData.B_MAGIC; alleen Seren/Vesper). Geeft de melding
## ("" = geen magiër of nog in cooldown).
func quick_cast() -> String:
	var spell := str(SomData.B_MAGIC.get(active_id, ""))
	if spell == "" or not is_alive(active_id) or b_cast_cd > 0.0:
		return ""
	var sp: Dictionary = GameData.SPELLS.get(spell, {})
	var text := ""
	if str(sp.get("type", "")) == "heal":
		var t := lowest_member(0.999)
		text = SomData.TXT_NO_WOUNDED if t.is_empty() else cast_spell(spell, active_id, t)
	else:
		text = cast_spell(spell, active_id, {})
	b_cast_cd = SomData.B_CAST_COOLDOWN
	b_casts += 1
	_say(text)
	action_resolved.emit(text)
	return text


# ---------------------------------------------------------------- aanvallen
## Schademultiplier van de wapenmeter (1.0 bij 100%).
static func charge_mult(c: float) -> float:
	return charge_mult_with(c, SomData.CHARGE_MIN_MULT)


## Schade x max(floor, lading); 1.0 bij een volle meter.
static func charge_mult_with(c: float, floor_mult: float) -> float:
	return 1.0 if c >= 1.0 else maxf(floor_mult, clampf(c, 0.0, 1.0))


## battle.gd _physical_damage zonder buffs/verdediging.
## r = de RNG van het gevecht; null = globale randf_range (tools/battlesim, ongewijzigd).
static func physical_damage(atk: float, def: float, mult: float, r: RandomNumberGenerator = null) -> int:
	var base := (atk - def / 2.0) * mult
	var spread := r.randf_range(0.85, 1.15) if r != null else randf_range(0.85, 1.15)
	return maxi(1, roundi(base * spread))


## Eén slag van de bestuurde held. Geeft het aantal geraakte vijanden.
func attack() -> int:
	if not is_alive(active_id):
		return 0
	attacks += 1
	var step := _chain_begin_hit(active_id)
	var mult := charge_mult(charge)
	if step > 0:
		mult = maxf(mult, SomChainData.FOLLOWUP_MIN_METER)   # F5: vervolgslag binnen venster
	if step >= 0:
		mult *= SomChainData.damage_mult(step)
	_full_swing = charge >= 1.0
	charge = _frame_lag_charge()
	swing_lock = _anim_seconds_def(active_id, _attack_def(active_id, step))
	return _swing(active_id, player, mult, step)


## Startwaarde van de meter na een slag: de stappen die de volle meter in het vorige (lange) frame al
## onopgemerkt vol stond, tellen mee (max. n-1). Zo loopt 30 fps niet elke slag een stap achter op 60 fps.
## 60 fps / step_ticks: altijd 0.0 (gelijk aan vroeger). _full_ticks telt de huidige stap mee, dus -2.
func _frame_lag_charge() -> float:
	var lag := clampi(_full_ticks - 2, 0, _input_frame_ticks - 1)
	_full_ticks = 0
	return float(lag) * TICK_DT / SomData.CHARGE_TIME


## Slag van elke actor via de keten (bondgenoot-AI, co-op-peer). base_mult = meter/vaste multiplier.
func chain_swing(id: String, n: Node2D, base_mult: float, extra_window := 0) -> int:
	var step := _chain_begin_hit(id, extra_window)
	var mult := base_mult * (SomChainData.damage_mult(step) if step >= 0 else 1.0)
	return _swing(id, n, mult, step)


# ---------------------------------------------------------------- aanvalsketen (SomChainData)
## Keten-stap voor de slag die nu begint (-1 = geen keten: Classic-stijl).
## Ketenstaat van één actor (alleen-lezen kopie als hij nog geen keten heeft).
func chain_of(id: String) -> Dictionary:
	return chains.get(id, {"next": 0, "window": 0, "state": "", "last": -1})


func _chain_begin_hit(id: String, extra_window := 0) -> int:
	if not Settings.action_battles():
		chains.erase(id)
		return -1
	var c: Dictionary = chain_of(id)
	var step := SomChainData.clamp_step(int(c["next"]))
	c["last"] = step
	c["state"] = SomChainData.state_for(step)
	c["next"] = 0 if SomChainData.is_finisher(step) else step + 1
	# venster telt na het einde van de slag-animatie; na de finisher begint de keten opnieuw
	c["window"] = 0 if SomChainData.is_finisher(step) \
			else ceili(_anim_seconds_def(id, _attack_def(id, step)) / TICK_DT - 0.0001) + SomChainData.CHAIN_WINDOW_TICKS + extra_window
	chains[id] = c
	return step


## Venster van elke actor aftellen op de vaste stap (vaste volgorde: gesorteerde ids); verlopen = hit1.
func _tick_chain() -> void:
	var ids: Array = chains.keys()
	ids.sort()
	for id in ids:
		var c: Dictionary = chains[id]
		if int(c["window"]) <= 0:
			continue
		c["window"] = int(c["window"]) - 1
		if int(c["window"]) == 0:
			chain_reset(str(id))


# ---------------------------------------------------------------- zware slag (SomHeavyData)
## Eén tick vasthouden/loslaten voor actor 'id' (alleen als het indrukken een teller startte).
## Loslaten op niveau >= 1 = zware slag. Geeft het niveau van een losgelaten zware slag (0 = geen).
func heavy_tick(id: String, held: bool, n: Node2D, base_mult: float) -> int:
	if not heavy_hold.has(id):
		return 0
	if not Settings.action_battles() or not is_alive(id) or n == null:
		heavy_hold.erase(id)
		if not _pd_seats.is_empty():
			_pd_charge_stop(n)
		return 0
	if held:
		heavy_hold[id] = mini(int(heavy_hold[id]) + 1, SomHeavyData.LEVEL_TICKS[SomHeavyData.MAX_LEVEL - 1])
		if not _pd_seats.is_empty():
			_pd_charge(id, n)        # MP fase 9b: heavy_charge-lus + niveau-tint
		return 0
	if not _pd_seats.is_empty():
		_pd_charge_stop(n)
	var lv := SomHeavyData.level_for(int(heavy_hold[id]))
	heavy_hold.erase(id)
	if lv < 1:
		return 0
	_heavy_release(id, n, base_mult, lv)
	return lv


func _heavy_release(id: String, n: Node2D, base_mult: float, lv: int) -> void:
	chain_reset(id)              # na een zware slag begint de keten weer bij hit1
	heavy_releases += 1
	last_heavy_level = lv
	var mult := base_mult * SomHeavyData.damage_mult(lv)
	# 740 ms alleen op een paper-doll-MP-stoel; solo / geen sheet = base (finisher 890 ms).
	# _pd_attack_tex één keer: dezelfde textuur gaat door naar _swing (geen tweede lookup + _pd_clear_extra).
	var pd_tex: Texture2D = _pd_attack_tex(n, -1, lv) if is_instance_valid(n) else null
	var pd := pd_tex != null
	var lock := _anim_seconds_def(id, _swing_anim_def(id, -1, lv, pd))
	if id == active_id:
		swing_lock = lock
	if pd:
		# MP fase 9e: ook de stoel-lock (host-meter, aanvalspoort) volgt de 740 ms van de paper-doll-heavy. Zonder
		# paper-doll (solo, LAN-co-op) blijft _coop_swing_lock zoals in base (niet gezet bij loslaten).
		for sl in _coop_slots.keys():
			if str(_coop_slots[sl]) == id:
				_coop_swing_lock[sl] = lock
	_swing(id, n, mult, -1, lv, pd_tex, true)


## Laadt actor 'id' nu op (vastgehouden voorbij HOLD_START_TICKS)?
func heavy_charging(id: String) -> bool:
	return heavy_hold.has(id) and SomHeavyData.charging(int(heavy_hold[id]))


func heavy_level(id: String) -> int:
	return SomHeavyData.level_for(int(heavy_hold.get(id, 0))) if heavy_hold.has(id) else 0


## Loopsnelheid-factor (1.0, of SomHeavyData.MOVE_MULT tijdens het opladen).
func heavy_move_mult(id: String) -> float:
	return SomHeavyData.MOVE_MULT if heavy_charging(id) else 1.0


func heavy_cancel(id: String) -> void:
	heavy_hold.erase(id)
	_ai_heavy.erase(id)
	if not _pd_seats.is_empty():
		_pd_charge_stop(node_of(id))


## Bondgenoot-AI: houdt vast tot het doelniveau en laat dan los (vaste volgorde: gesorteerde ids).
func _tick_ally_heavy() -> void:
	var ids: Array = _ai_heavy.keys()
	ids.sort()
	for id in ids:
		var a: Node2D = ally_of(str(id))
		if a == null or not heavy_hold.has(id):
			_ai_heavy.erase(id)
			heavy_hold.erase(id)
			continue
		var held := SomHeavyData.level_for(int(heavy_hold[id])) < int(_ai_heavy[id])
		if not held:
			_ai_heavy.erase(id)
		heavy_tick(str(id), held, a, 1.0)


## Bondgenoot-AI: tijd voor de volgende ketenslag? Venster open, eigen animatie klaar en
## SomChainData.ALLY_FOLLOWUP_TICKS in het venster gewacht (deterministisch, geen toeval).
func chain_wants_followup(id: String) -> bool:
	var c: Dictionary = chain_of(id)
	var w := int(c["window"])
	return int(c["next"]) > 0 and w > 0 and w <= SomChainData.CHAIN_WINDOW_TICKS - SomChainData.ALLY_FOLLOWUP_TICKS


## Keten terug naar hit1 (venster verlopen, dodge, held gewisseld, gevecht klaar).
## id "" = de bestuurde held; "*" = alle actors.
func chain_reset(id := "") -> void:
	if id == "*":
		var ids: Array = chains.keys()
		for k in ids:
			chain_reset(str(k))
		return
	var hid := active_id if id == "" else id
	var c: Dictionary = chain_of(hid)
	if int(c["next"]) != 0 or int(c["window"]) != 0:
		chain_resets += 1
	chains.erase(hid)


## Animatie-definitie van een slag (step -1 = de gewone slag, ongewijzigd).
func _attack_def(id: String, step: int) -> Dictionary:
	var base: Dictionary = SomData.ATTACK_ANIMS.get(id, {})
	if step < 0 or base.is_empty():
		return base
	return SomChainData.anim_def(base, step, id)


## Definitie voor _swing / swing_lock. Zonder paper-doll (solo, terugvalpad) identiek aan
## _attack_def (heavy: finisher, 890 ms) — byte-gelijk aan feature/mp-split zonder 9d.
## Alleen op een paper-doll-MP-stoel (host én gast, paperdoll=true) krijgt heavy het
## heavy_release-tempo uit MpPaperdollLook.FRAMES (740 ms). Texture en hit_frame 4 blijven
## die van de finisher. Lege def: ongewijzigd, _anim_seconds_def valt terug op SomData.ATTACK_MS.
func _swing_anim_def(id: String, step: int, heavy := 0, paperdoll := false) -> Dictionary:
	var def := _attack_def(id, SomChainData.STEP_FINISHER if heavy > 0 else step)
	if heavy <= 0 or def.is_empty() or not paperdoll:
		return def
	var ms: Array = MpPaperdollLook.FRAMES.get("heavy_release", {}).get("ms", [])
	if ms.is_empty():
		return def
	def = def.duplicate()
	def["ms"] = ms.duplicate()
	return def


## T26: laad de eigen hit2/finisher-sheets van held 'id' (SomChainData.STEP_SHEETS); ontbreekt er een: terugval.
func _laad_step_sheets(id: String) -> void:
	for step in [SomChainData.STEP_HIT2, SomChainData.STEP_FINISHER]:
		var path := SomChainData.step_sheet(id, step)
		if path != "":
			if not step_texs.has(id):
				step_texs[id] = {}
			step_texs[id][SomChainData.state_for(step)] = load(path)


## Aanvalsheets (hit1 + hit2/finisher) voor held 'id'; setup(), co-op-roster en lazy _swing.
func _ensure_attack_sheets(id: String) -> void:
	if id == "" or not SomData.ATTACK_ANIMS.has(id) or attack_texs.has(id):
		return
	_laad_sheet(id)
	var sheet := str(SomData.ATTACK_ANIMS.get(id, {}).get("sheet", ""))
	if sheet != "" and ResourceLoader.exists(sheet):
		attack_texs[id] = load(sheet)
	_laad_step_sheets(id)


## Textuur voor de slag van held 'id' met animatie-definitie 'def' (eigen stap-sheet of <held>_attack.png).
func attack_tex_for(id: String, def: Dictionary) -> Texture2D:
	var st := str(def.get("chain_state", ""))
	if def.has("sheet") and step_texs.get(id, {}).has(st):
		return step_texs[id][st]
	return attack_texs.get(id)


func _anim_seconds_def(id: String, def: Dictionary) -> float:
	# T29: zonder attack-sheet niet 0 teruggeven (dan valt de gate weg): def["ms"], anders SomData.ATTACK_MS.
	var ms: Array = def.get("ms", [])
	if ms.is_empty() and not attack_texs.has(id):
		ms = SomData.ATTACK_MS
	var tot := 0.0
	for v in ms:
		tot += float(v)
	return tot / 1000.0


## Duur (s) van de aanvalsanimatie van een held (0 zonder sheet).
func anim_seconds(id: String) -> float:
	if not attack_texs.has(id):
		return 0.0
	var tot := 0.0
	for v in SomData.ATTACK_ANIMS[id].get("ms", []):
		tot += float(v)
	return tot / 1000.0


## Slag van een held-node (speler of bondgenoot) in zijn kijkrichting. Met een aanvalssheet valt de treffer
## pas op het hit-frame (SomFx.Anim 'hit'); dan geeft dit -1 terug en volgt swing_landed. Zonder art: meteen.
## pd_known: de aanroeper (_heavy_release) heeft _pd_attack_tex al gevraagd; pd_given is dan de uitkomst.
func _swing(id: String, n: Node2D, mult: float, step := -1, heavy := 0, pd_given: Texture2D = null, pd_known := false) -> int:
	if not is_instance_valid(n):
		return _colo_land(id, n, mult, step, heavy)
	if not attack_texs.has(id) and (coop_mode or not _held_ids_nodig().has(id)):
		_ensure_attack_sheets(id)
	if attack_texs.has(id):
		# zware slag: textuur blijft de finisher-placeholder (TODO RPG ART: <held>_heavy.png).
		# Tempo: solo/geen paper-doll = finisher 890 ms (base); paper-doll-MP = 740 ms.
		var pd_tex: Texture2D = pd_given if pd_known else _pd_attack_tex(n, step, heavy)     # MP fase 9b: paper-doll-sheet van de stoel
		var def := _swing_anim_def(id, step, heavy, pd_tex != null)
		var tex: Texture2D = attack_tex_for(id, def)
		if pd_tex != null:
			tex = pd_tex
		if tex == null:
			return _colo_land(id, n, mult, step, heavy)
		var anim: Node = _drive(SomFx.attack_anim(n, tex, def))
		if anim == null:
			return _colo_land(id, n, mult, step, heavy)
		if not _pd_seats.is_empty():
			_pd_note_act(n, step, heavy)       # MP fase 9c: actie voor de anim-staart (gast speelt hem na)
		if heavy > 0:
			anim.set_meta("chain_state", SomHeavyData.state_for(heavy))
		elif step >= 0:
			anim.set_meta("chain_state", SomChainData.state_for(step))
			if Settings.action_battles() and SomChainData.is_finisher(step):
				var ghost: Node = SomChainFeelScript.attach(n, anim, id)
				_drive(ghost)
		# bondgenoot: de slag gaat de kant op waar hij begon (zijn AI kan tijdens de animatie al draaien)
		var face0: Vector2i = n.facing
		anim.hit.connect(func() -> void:
			if id != active_id and is_instance_valid(n):
				n.facing = face0
			_colo_land(id, n, mult, step, heavy), CONNECT_ONE_SHOT)
		return -1
	return _colo_land(id, n, mult, step, heavy)


## Host-only schil om _land: _land zelf blijft byte-identiek (perfect-counter doet daar een kale interrupt).
## Finisher/heavy tellen al via damage_enemy; deze schil vangt de wankel-overgang van _land.
func _colo_land(id: String, n: Node2D, mult: float, step := -1, heavy := 0) -> int:
	if not _colo_host():
		return _land(id, n, mult, step, heavy)
	var watch: Array = []
	for m in enemies.keys():
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var e: Dictionary = enemies[m]
		if str(e.get("colo_arch", "")) != "caster" or not e.has("tg"):
			continue
		if int(e.get("stg_wankel", 0)) > 0:
			continue
		var tg: TelegraphAttack = e["tg"]
		if tg.in_windup() and _telegraph_interruptible(tg.attack_id()):
			watch.append(m)
	_colo_ctl_land_seen.clear()
	var hits := _land(id, n, mult, step, heavy)
	for m in watch:
		if _colo_ctl_land_seen.has(m):
			continue
		if not enemies.has(m):
			continue
		var e2: Dictionary = enemies[m]
		if int(e2.get("stg_wankel", 0)) > 0:
			colo_windup_interrupted.emit(m)
	_colo_ctl_land_seen.clear()
	return hits


func _land(id: String, n: Node2D, mult: float, step := -1, heavy := 0) -> int:
	if not is_instance_valid(n) or not is_alive(id):
		swing_landed.emit(id, 0)
		return 0
	var f := Vector2(_swing_facing(id, n))
	var point: Vector2 = n.position + Vector2(0, SomData.BODY_Y) + f * SomData.attack_offset(id)
	var fx_parent: Node = room.get_node("Objects")
	if step >= 0 and Settings.action_battles():
		SomFx.chain_hit(fx_parent, point, f, step, id)
	else:
		SomFx.slash(fx_parent, point, f)
	var hits := 0
	var shock_feet: Vector2 = Vector2.ZERO
	var atk := float(GameState.effective_stat(member(id), "atk"))
	var use_counter := _pd_counter_active(id)
	var swing_mult := mult
	if use_counter:
		swing_mult *= SomPerfectDodgeData.COUNTER_DAMAGE_MULT
	for m in enemies.keys():
		if not is_instance_valid(m):
			continue
		if center_of(m).distance_to(point) <= SomData.attack_reach(id) + 8.0 * maxf(m.size.x, m.size.y):
			var e: Dictionary = enemies[m]
			last_attacker = id
			var stagger := swing_mult >= 1.0
			var tiles := 1
			var stop := 0
			if step >= 0:
				stagger = stagger or (SomChainData.is_finisher(step) and SomChainData.FINISHER_ALWAYS_STAGGERS)
				tiles = SomChainData.knockback_tiles(step)
				stop = SomChainData.hitstop_ticks(step)
			if heavy > 0:
				stagger = stagger or SomHeavyData.ALWAYS_STAGGERS
				tiles = SomHeavyData.knockback_tiles(heavy)
				stop = SomHeavyData.hitstop_ticks(heavy)
			if SomSignatureData.is_active() and _sig_is(id, "dennis"):
				var dk := SomSignature.dax_knockback_tiles(step, heavy)
				if dk > 0:
					tiles = dk
			if use_counter:
				stagger = true
			var num_color := SomFeelData.COL_NORMAL
			var num_scale := 1.0
			var shake_kind := ""
			if SomFeelData.ENABLED:
				if use_counter:
					num_color = SomFeelData.COL_HEAVY
					num_scale = SomPerfectDodgeData.COUNTER_NUM_SCALE
				elif heavy > 0:
					num_color = SomFeelData.COL_HEAVY
					num_scale = SomFeelData.SCALE_HEAVY2 if heavy >= 2 else 1.0
					shake_kind = "heavy2" if heavy >= 2 else "heavy1"
				elif step >= 0 and SomChainData.is_finisher(step):
					num_color = SomFeelData.COL_FINISHER_NUMBER
					num_scale = SomFeelData.SCALE_FINISHER_NUMBER
					shake_kind = "finisher"
			var stg_kind := SomStaggerData.KIND_NONE
			if step >= 0:
				stg_kind = step
			elif heavy > 0:
				stg_kind = SomStaggerData.KIND_HEAVY_L1 if heavy == 1 else SomStaggerData.KIND_HEAVY_L2
			_pending_chain_step = step
			_pending_heavy_level = heavy
			_pending_impact_element = ""
			var is_fin := step >= 0 and SomChainData.is_finisher(step) and Settings.action_battles()
			if is_fin:
				shock_feet = m.position + Vector2(0, SomData.BODY_Y)
			var strike_dir := Vector2i(roundi(f.x), roundi(f.y))
			var raw := physical_damage(atk, float(e["def"]), swing_mult, rng)
			if SomSignatureData.is_active() and _sig_is(id, "noor"):
				var adj: Dictionary = SomSignature.adjust_melee_damage(self, m, raw, strike_dir)
				if not adj.is_empty():
					raw = int(adj["dmg"])
					num_color = adj["color"]
					num_scale = float(adj["scale"])
			damage_enemy(m, raw, strike_dir, stagger, tiles, stop, num_color, num_scale, stg_kind, is_fin)
			SomSignature.after_melee_hit(self, id, m, e, step, heavy)
			if (step >= 0 and SomChainData.is_finisher(step)) or heavy >= 2:
				SomFx.dust_finisher(room.get_node("Objects"), feet_of_enemy(m))
			if use_counter:
				SomFx.counter_spark(room.get_node("Objects"), center_of(m))
			if use_counter and Settings.action_battles() and not e.has("golem"):
				if SomStagger.apply_hit(e, m, e["data"], SomStaggerData.KIND_PERFECT_COUNTER):
					SomStagger.enter_wankel(e)
					if e.has("tg"):
						(e["tg"] as TelegraphAttack).interrupt()
					e["tele"] = 0.0
			if shake_kind != "" and _feel_local_hero(id) and shake != null:
				shake.kick(shake_kind)
			hits += 1
	if shock_feet != Vector2.ZERO and hits > 0:
		SomFx.chain_shockwave(fx_parent, shock_feet)
	if use_counter and hits > 0:
		_pd_counter.erase(id)
	SomSignature.try_seren_heal(self, id, step, hits)
	swing_landed.emit(id, hits)
	SessieLog.actie_slag(id, hits)
	return hits


## Bondgenoot slaat (volle meter; som_ally.gd heeft hem al naar de vijand gedraaid).
func ally_attack(a: Node2D, _enemy: Node) -> int:
	var hid: String = a.hero_id
	if Settings.action_battles() and int(chain_of(hid)["last"]) == SomChainData.STEP_FINISHER \
			and int(chain_of(hid)["next"]) == 0 and not _ai_heavy.has(hid):
		# na de finisher laadt de AI de volgende slag op (SomHeavyData.ALLY_LEVEL); keten markeren als gebruikt
		chains.erase(hid)
		_ai_heavy[hid] = SomHeavyData.ALLY_LEVEL
		heavy_hold[hid] = 0
		return 0
	return chain_swing(hid, a, 1.0)


func center_of(m: Node) -> Vector2:
	return m.position + Vector2(0, -(m.size.y - 1) * 8.0)


func _enemy_in_attack_reach(id: String, n: Node2D, m: Node) -> bool:
	var f := Vector2(n.facing)
	var point: Vector2 = n.position + Vector2(0, SomData.BODY_Y) + f * SomData.attack_offset(id)
	return center_of(m).distance_to(point) <= SomData.attack_reach(id) + 8.0 * maxf(m.size.x, m.size.y)


func _swing_facing(id: String, n: Node2D) -> Vector2i:
	# Alleen een handmatige lock stuurt de slagrichting; auto-lock is alleen marker + strafe-facing.
	if id == active_id and target_lock and target_lock.manual:
		var m: Node = target_lock.locked_enemy()
		if m != null:
			var lf: Vector2i = target_lock.facing_for_player()
			if lf != Vector2i.ZERO:
				n.facing = lf
				return lf
	return n.facing


func _combat_sim_busy() -> bool:
	return swing_lock > 0.0 or not _sim_anims.is_empty() or not queued.is_empty()


## Dichtstbijzijnde (levende) vijand binnen 'within' px van 'from' (null = geen).
func nearest_enemy(from: Vector2, within: float) -> Node:
	var best: Node = null
	var bd := within
	for m in enemies.keys():
		if not is_instance_valid(m):
			continue
		var d := center_of(m).distance_to(from)
		if d <= bd:
			bd = d
			best = m
	return best


func _aim_caster_at(caster_id: String, m: Node) -> void:
	if m == null or not is_instance_valid(m) or caster_id != active_id:
		return
	var to: Vector2 = center_of(m) - body_of(caster_id)
	if to.length() < 0.5:
		return
	player.facing = SomMove.facing_for(to.normalized(), player.facing)


## stagger = false (slag onder 100%): wel schade, maar geen afgebroken telegraaf en geen knockback.
## knock_tiles / hitstop: aanvalsketen (SomChainData); standaard 1 tegel en geen hitstop (zoals voorheen).
func damage_enemy(m: Node, dmg: int, dir: Vector2i, stagger := true, knock_tiles := 1, hitstop := 0,
		num_color := Color(1, 1, 1), num_scale := 1.0, stg_kind := SomStaggerData.KIND_NONE, finisher_flash := false) -> void:
	var chain_step := _pending_chain_step
	var heavy_lv := _pending_heavy_level
	var impact_el := _pending_impact_element
	_pending_impact_element = ""
	_pending_chain_step = -2
	_pending_heavy_level = 0
	if not enemies.has(m):
		return
	var e: Dictionary = enemies[m]
	var golem: GolemFight = e.get("golem", null)
	var page: PageWardenFight = e.get("page_warden", null)
	if golem:
		# kern-factor, schadeplafond op de fasedrempel en onkwetsbare fasewissel zitten in GolemFight.damage()
		dmg = golem.damage(dmg)
		_golem_events(m, e, golem.take_events())
		e["hp"] = golem.hp()
		if dmg <= 0:
			last_enemy_damage = 0
			return
	elif page:
		dmg = page.damage(dmg)
		_page_events(m, e, page.take_events())
		e["hp"] = page.hp()
		if dmg <= 0:
			last_enemy_damage = 0
			return
		_page_note_damage(last_attacker, dmg)
		_colo_note_damage(m, last_attacker, dmg)
	else:
		if Settings.action_battles():
			var mult := SomStagger.damage_multiplier(e)
			if mult > 1.0:
				dmg = maxi(1, roundi(float(dmg) * mult))
				if SomFeelData.ENABLED:
					num_color = SomFeelData.COL_FINISHER
		e["hp"] = int(e["hp"]) - dmg
	e["flash"] = SomChainData.FINISHER_ENEMY_FLASH_SEC if finisher_flash else SomData.HIT_FLASH_CONTACT
	last_enemy_damage = dmg
	if page == null:
		_colo_note_damage(m, last_attacker, dmg)
	if not SomFeelData.ENABLED:
		num_color = Color(1, 1, 1)
		num_scale = 1.0
	SomFx.number(room.get_node("Objects"), center_of(m) + Vector2(0, -10), str(dmg), num_color, 0.6, num_scale)
	var at := center_of(m)
	if impact_el != "":
		SomFx.impact_spark(room.get_node("Objects"), at, impact_el)
	elif chain_step == SomChainData.STEP_HIT1 or chain_step == SomChainData.STEP_HIT2:
		SomFx.spark(room.get_node("Objects"), at)
	else:
		SomFx.impact_spark(room.get_node("Objects"), at, "fysiek")
	enemy_hit.emit(m, dmg)
	if Settings.action_battles() and not golem and stg_kind != SomStaggerData.KIND_NONE:
		var sg_mult := 1.0
		if SomSignatureData.is_active() and _sig_is(last_attacker, "dennis"):
			sg_mult = SomSignature.dax_stagger_fill_mult(chain_step, heavy_lv)
		if SomStagger.apply_hit(e, m, e["data"], stg_kind, sg_mult):
			SomStagger.enter_wankel(e)
			if e.has("tg"):
				_colo_tg_interrupt(m, e)
			e["tele"] = 0.0
	if int(e["hp"]) <= 0:
		# Geen SomHitReact op de doodsslag (bewust); fase 2 vervangt sterfbeeld door glitch-death-sheet.
		_defeat_enemy(m)
		return
	var finisher_hit := chain_step == SomChainData.STEP_FINISHER
	var wt := SomGameFeelData.weight_class_for_monster(m, e)
	SomHitReact.trigger(self, m, e, dir, wt, finisher_hit, stagger and not golem)
	last_hitstop_ticks = hitstop
	if hitstop > 0:
		e["hitstop"] = maxi(int(e.get("hitstop", 0)), hitstop)
	if not stagger or golem or page:
		return       # Golem / Page Warden: geen knockback/afgebroken telegraaf door gewone slagen (alleen kern-break)
	if e.has("tg"):
		(e["tg"] as TelegraphAttack).interrupt()
	e["tele"] = 0.0          # volle treffer = telegraaf afgebroken
	last_knockback_tiles = knock_tiles
	_knockback(m, dir, knock_tiles)


func _knockback(m: Node, dir: Vector2i, tiles := 1) -> void:
	if dir == Vector2i.ZERO or m.is_moving:
		return
	var from: Vector2 = m.position
	var dest: Vector2i = m.tile
	for i in maxi(1, tiles):
		if room.monster_can_enter(m, dest + dir) != "free":
			break
		dest += dir
	if dest != m.tile:
		m.place_at(dest, m.facing)
	var to: Vector2 = m.position
	m.position = from
	var tw := m.create_tween()
	tw.tween_property(m, "position", to, SomData.KNOCKBACK_TIME)
	if to == from:       # tegen een muur: alleen een tikje
		m.position = from + Vector2(dir) * 3.0
		tw.kill()
		m.create_tween().tween_property(m, "position", from, SomData.KNOCKBACK_TIME)


func _defeat_enemy(m: Node) -> void:
	if not enemies.has(m):
		return
	combat_zones.clear_owner(_enemy_index(m))
	var e: Dictionary = enemies[m]
	if e.has("golem"):
		_golem_clear_visuals(m, e)
	elif e.has("page_warden"):
		_page_clear_visuals(m, e)
	elif e.has("tg"):
		(e["tg"] as TelegraphAttack).cancel()
	enemies.erase(m)
	colo_threat.erase(m)
	SomEnemyRead.cancel_bang(m)
	if enemies.is_empty():
		_clear_transient_combat()
	if target_lock:
		target_lock.on_target_gone(m)
	GameState.mark_defeated(m.enemy_id)
	var gained_exp := 0
	var gained_gold := 0
	var got: Array = []
	# MP-split fase 6 (§5, D8): in MP gaat de kill naar het run-ledger (alleen de host), nooit naar story-goud.
	var mp_kill := mp_seats_live()
	if mp_kill and coop_sim_host:
		var mp_res := _mp_credit_kill(m, e)
		gained_exp = int(mp_res["exp"])
		gained_gold = int(mp_res["gold"])
		got = mp_res["got"]
	if not arena_mode and not mp_kill:
		gained_exp = int(e["exp"])
		gained_gold = int(e["gold"])
		GameState.add_gold(gained_gold)
		var lines: Array[String] = [SomData.TXT_EXP % [gained_exp, gained_gold]]
		for h in GameState.alive_heroes():
			var msgs := GameState.give_exp(h, gained_exp)
			lines.append_array(msgs)
		for d in e["drops"]:
			if typeof(d) == TYPE_DICTIONARY and GameData.ITEMS.has(str(d.get("item", ""))) and rng.randf() < float(d.get("chance", 0.0)):
				var id := str(d["item"])
				GameState.add_item(id, 1)
				got.append(id)
				lines.append(SomData.TXT_GOT % PartyActions.item_name(id))
		if not lines.is_empty():
			_say("\n".join(lines))
	if not GameState.defeated_map_monsters.has(room.room_id):
		GameState.defeated_map_monsters[room.room_id] = {}
	GameState.defeated_map_monsters[room.room_id][m.monster_id] = true
	room.monsters.erase(m)
	if e.has("golem") and _story_authority():
		# realtime Golem verslagen: dezelfde verhaal-beat als de turn-based winst (eenmalig, host)
		golem_story_fired = GolemStoryWin.apply(str(room.room_id), str(m.monster_id), str(m.enemy_id), room)
	enemy_defeated.emit(m, gained_exp, gained_gold, got)
	m.set_process(false)
	m.collision_layer = 0
	if SomGameFeelData.DEATH_GLITCH_ENABLED and room != null and room.has_node("Objects"):
		SomDeathGlitch.play(room.get_node("Objects"), self, m, e, got)
		return
	var dt := _monster_sheet(m, "death")
	if dt and m.sprite:
		# doodgaan-sheet: 4 frames x MONSTER_DEATH_MS
		_restore_monster(m, e)
		_apply_sheet(m, dt, "death")
		m.sprite.modulate = Color.WHITE
		var tw := m.create_tween()
		var dms: Array = SomData.MONSTER_SHEETS["death"]["ms"]
		for f in m.sprite.hframes:
			tw.tween_callback(func() -> void: m.sprite.frame = f)
			tw.tween_interval(float(dms[mini(f, dms.size() - 1)]) / 1000.0)
		tw.tween_callback(m.queue_free)
		return
	var tw := m.create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 0.3)
	tw.tween_callback(m.queue_free)


# ---------------------------------------------------------------- vijanden
## Sheet van RPG ART voor dit monster ("attack", "hurt", "death"); null = geen (of geen 1x1-monster).
func _hurt_seconds() -> float:
	var t := 0.0
	for v in SomData.MONSTER_SHEETS["hurt"]["ms"]:
		t += float(v)
	return t / 1000.0


func _monster_sheet(m: Node, kind: String) -> Texture2D:
	if m.placeholder or m.size != Vector2i.ONE:
		return null
	return SomFx.tex(SomData.MONSTER_SHEET_DIR + str(m.enemy_id) + "_" + kind + ".png")


## Pose tonen voor 'sec' seconden. attack: kolom col (0 opladen, 1 uithaal, 2 terug) in de rij van de
## kijkrichting; hurt: kolom = richting. Het monster staat zolang stil (zijn eigen loopanimatie uit).
func _telegraph_charge_pose(m: Node, e: Dictionary, sec: float) -> void:
	_monster_pose(m, e, "attack", 0, sec)


func _monster_pose(m: Node, e: Dictionary, kind: String, col: int, sec: float) -> void:
	var t := _monster_sheet(m, kind)
	if t == null or m.sprite == null:
		return
	if not e.has("orig"):
		e["orig"] = [m.sprite.texture, m.sprite.hframes, m.sprite.vframes, m.sprite.offset]
	m.set_process(false)
	_apply_sheet(m, t, kind)
	var spec: Dictionary = SomData.MONSTER_SHEETS[kind]
	var cols := int(spec["cols"])
	var row := mini(SomFx.dir_index(m.facing), m.sprite.vframes - 1)
	m.sprite.frame = row * m.sprite.hframes + clampi(col, 0, cols - 1)
	e["pose"] = kind
	e["pose_col"] = col
	e["pose_t"] = sec
	e["pose_el"] = 0.0


## Sheet + celindeling (uit de textuur en SomData.MONSTER_SHEETS) + offset t.o.v. de 16x16-mapsprite.
func _apply_sheet(m: Node, t: Texture2D, kind: String) -> void:
	var spec: Dictionary = SomData.MONSTER_SHEETS[kind]
	var cell: Array = spec["cell"]
	m.sprite.texture = t
	m.sprite.hframes = maxi(1, t.get_width() / int(cell[0]))
	m.sprite.vframes = maxi(1, t.get_height() / int(cell[1]))
	var o: Vector2 = (e_orig_offset(m))
	var off := Vector2(float(spec["offset"][0]), float(spec["offset"][1]))
	# gecentreerde sprite: het 16x16-midden blijft staan; de cel schuift met 'offset'
	m.sprite.offset = o + (off + Vector2(float(cell[0]), float(cell[1])) / 2.0 - Vector2(8, 8)) if m.sprite.centered else o + off


func e_orig_offset(m: Node) -> Vector2:
	var e: Dictionary = enemies.get(m, {})
	return (e["orig"][3] as Vector2) if e.has("orig") and (e["orig"] as Array).size() > 3 else m.sprite.offset


func _hurt_frame(m: Node, e: Dictionary, delta: float) -> void:
	if SomHitReact.force_hurt_flash_frame(m, e):
		return
	# 2 frames: wit (70 ms), dan rode terugslag (220 ms)
	e["pose_el"] = float(e.get("pose_el", 0.0)) + delta
	var hms: Array = SomData.MONSTER_SHEETS["hurt"]["ms"]
	var f := 1 if float(e["pose_el"]) * 1000.0 >= float(hms[0]) else 0
	m.sprite.frame = mini(SomFx.dir_index(m.facing), m.sprite.vframes - 1) * m.sprite.hframes + mini(f, m.sprite.hframes - 1)


func _restore_monster(m: Node, e: Dictionary) -> void:
	if e.has("orig") and m.sprite:
		var o: Array = e["orig"]
		m.sprite.texture = o[0]
		m.sprite.hframes = o[1]
		m.sprite.vframes = o[2]
		if o.size() > 3:
			m.sprite.offset = o[3]
		e.erase("orig")
		m._update_frame()
	e["pose"] = ""
	e["pose_t"] = 0.0
	if m.room != null:
		m.set_process(true)


func _pose_tick(m: Node, e: Dictionary, delta: float) -> void:
	if str(e.get("pose", "")) == "" or float(e.get("pose_t", 0.0)) <= 0.0:
		return
	e["pose_t"] = float(e["pose_t"]) - delta
	if float(e["pose_t"]) > 0.0 and str(e["pose"]) != "hurt":
		return
	if float(e["pose_t"]) > 0.0:
		_hurt_frame(m, e, delta)
		return
	if str(e["pose"]) == "attack" and int(e["pose_col"]) == 1:
		_monster_pose(m, e, "attack", 2, SomData.MONSTER_RETURN_MS / 1000.0)
	else:
		_restore_monster(m, e)


## Dichtstbijzijnde levende held (id) voor een vijand.
func _slot_for_hero(hero_id: String) -> int:
	for slot in _coop_slots.keys():
		if str(_coop_slots[slot]) == hero_id:
			return int(slot)
	return Protocol.NO_SLOT


func _target_for(m: Node) -> String:
	if coop_mode and mp_seats_live():
		var taunted := _mp_taunt_target(m)     # 5b-1 S-3: Challenge gaat in MP vóór sig_aggro (Kael-lock)
		if taunted != "":
			return taunted
	var aggro := SomSignature.aggro_target(self, m)
	if aggro != "":
		# MP: aggro op een stoel zonder lichaam (nog niet gespawnd / net vertrokken) telt niet als doel.
		if not (coop_mode and mp_seats_live() and node_of(aggro) == null):
			return aggro
	if coop_mode and mp_seats_live():
		return _mp_target_for(m)   # O-10, alleen MP
	if coop_mode:
		var hid: String = str(_coop_slots.get(0, "dennis"))
		if is_alive(hid):
			return hid
		return ""
	var best := ""
	var bd := 1e9
	for id in party_ids():
		if not is_alive(id) or node_of(id) == null:
			continue
		var d := center_of(m).distance_to(body_of(id))
		if d < bd:
			bd = d
			best = id
	return best


func _tick_stagger() -> void:
	if not Settings.action_battles():
		return
	if coop_mode and not coop_sim_host:
		return
	for m in enemies.keys():
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		SomStagger.tick_entry(enemies[m], enemies[m].has("golem"))


func _tick_signatures() -> void:
	SomSignature.tick(self)


func _enemy_wankel_hold(m: Node, e: Dictionary, delta: float) -> void:
	if float(e["flash"]) > 0.0:
		e["flash"] = float(e["flash"]) - delta
	_pose_tick(m, e, delta)
	if e.has("tg"):
		var tg: TelegraphAttack = e["tg"]
		if tg.is_busy():
			tg.interrupt()
	e["tele"] = 0.0
	e["cd"] = maxf(float(e["cd"]), 0.2)
	_tint(m, e)


func _enemy_ai(m: Node, delta: float) -> void:
	if not enemies.has(m):
		return
	var e: Dictionary = enemies[m]
	if int(e.get("hitstop", 0)) > 0:       # hitstop (finisher): vijand bevriest een paar ticks
		e["hitstop"] = int(e["hitstop"]) - 1
		if int(e["hitstop"]) <= 0:
			e["pd_freeze"] = false
		return
	if Settings.action_battles() and SomStaggerData.in_wankel(e):
		_enemy_wankel_hold(m, e, delta)
		return
	if e.has("golem"):
		_golem_ai(m, e, delta)
		return
	if e.has("page_warden"):
		_page_ai(m, e, delta)
		return
	if e.has("tg"):
		_enemy_ai_telegraph(m, e, delta)
		return
	if float(e["flash"]) > 0.0:
		e["flash"] = float(e["flash"]) - delta
	_pose_tick(m, e, delta)
	if m.is_stunned():
		_tint(m, e)
		return
	if float(e["tele"]) <= 0.0:
		e["target"] = _target_for(m)
	var tid := str(e["target"])
	if tid == "":
		_tint(m, e)
		return
	# MP: stoel zonder lichaam — niet stiekem naar player.position lopen/slaan.
	if coop_mode and mp_seats_live() and node_of(tid) == null:
		e["target"] = ""
		_tint(m, e)
		return
	var dist: float = center_of(m).distance_to(body_of(tid))
	if float(e["tele"]) > 0.0:
		e["tele"] = float(e["tele"]) - delta
		if float(e["tele"]) <= 0.0:
			e["cd"] = SomData.attack_cooldown(room.room_id, room.tier())
			_monster_pose(m, e, "attack", 1, SomData.MONSTER_STRIKE_MS / 1000.0)
			if dist <= SomData.ENEMY_REACH + 8.0 * (maxf(m.size.x, m.size.y) - 1.0):
				hit_member(tid, int(e["atk"]), 1.0, 0, m)
	elif float(e["cd"]) > 0.0:
		e["cd"] = float(e["cd"]) - delta
	elif dist <= SomData.ENEMY_REACH:
		e["tele"] = SomData.TELEGRAPH
		var to := body_of(tid) - center_of(m)
		m.facing = Vector2i(signi(roundi(to.x)), 0) if absf(to.x) >= absf(to.y) else Vector2i(0, signi(roundi(to.y)))
		var objs := room.get_node("Objects")
		SomEnemyRead.begin_telegraph(self, m, objs, Callable(self, "center_of"), SomData.TELEGRAPH,
				Callable(self, "_telegraph_charge_pose").bind(m, e, SomData.TELEGRAPH + 0.05))
	if dist > SomData.ENEMY_REACH - 6.0 and float(e["tele"]) <= 0.0:
		e["chase"] = float(e["chase"]) - delta
		if float(e["chase"]) <= 0.0 and not m.is_moving and dist < SomData.CHASE_RANGE * 16.0:
			e["chase"] = SomSignature.chase_interval(SomData.CHASE_INTERVAL, e)
			_step_toward(m, body_of(tid))
	_tint(m, e)


## D3 PR C: realtime Golem. Host-authoritatief: GolemFight.tick() kiest aanvallen (seeded), de arena zet
## de events om in treffers op de party (dodge-iframes gelden via hit_member), adds en beeld.
## Telegraaf/GolemBossView = alleen zichtbaar; schade uitsluitend via _golem_strike (geen tweede pad).
func _golem_ai(m: Node, e: Dictionary, delta: float) -> void:
	var fight: GolemFight = e["golem"]
	if float(e["flash"]) > 0.0:
		e["flash"] = float(e["flash"]) - delta
	_pose_tick(m, e, delta)
	fight.tick()
	_golem_events(m, e, fight.take_events())
	_golem_sync_visual(m, e, fight)
	_tint(m, e)


func _golem_events(m: Node, e: Dictionary, evs: Array) -> void:
	for ev in evs:
		var d: Dictionary = (ev as Dictionary).duplicate()
		d["tick"] = sim_tick
		golem_events.append(d)
		match str(d.get("type", "")):
			"telegraph_start":
				var a := GolemBoss.attack(str(d["id"]))
				var tid := _target_for(m)
				e["target"] = tid
				e["golem_attack"] = str(d["id"])
				var origin := center_of(m)
				# MP: body_of is Vector2.INF zonder lichaam — niet richten op de lokale speler-positie.
				var aim := body_of(tid) if tid != "" else origin
				if aim == Vector2.INF:
					aim = origin
				if str(a.get("aim", "")) == "target" and tid != "" and aim != Vector2.INF:
					origin = aim
				e["golem_origin"] = origin
				var to := aim - center_of(m)
				var dir: Vector2i = TelegraphShape.dir_from_vector(to)
				if tid != "":
					m.facing = Vector2i(signi(roundi(to.x)), 0) if absf(to.x) >= absf(to.y) else Vector2i(0, signi(roundi(to.y)))
				_golem_start_visual_telegraph(m, e, str(d["id"]), a, origin, dir, int(d["windup"]))
				var g_wu := float(d["windup"]) / float(TICK_HZ)
				if room and room.has_node("Objects"):
					var gobjs := room.get_node("Objects")
					SomEnemyRead.begin_telegraph(self, m, gobjs, Callable(self, "center_of"), g_wu,
							Callable(self, "_telegraph_charge_pose").bind(m, e, g_wu + 0.05))
			"attack_hit":
				_golem_clear_telegraph(e)
				_golem_temp_hit_flash(m)
				_monster_pose(m, e, "attack", 1, SomData.MONSTER_STRIKE_MS / 1000.0)
				_golem_strike(m, e, str(d["id"]), float(d["power"]))
			"telegraphs_cancelled":
				_golem_clear_telegraph(e)
			"phase":
				e["golem_phase"] = int(d["index"])
			"adds":
				_golem_spawn_adds(m, d.get("ids", []))


## Visuele telegraaf = exact de _golem_strike-cirkel (distance_to <= reach_px rond strike-origin).
## Geen arc/line: de schade is radiaal; de tekening volgt die zone. Geen extra windup.
func _golem_start_visual_telegraph(m: Node, e: Dictionary, attack_id: String, a: Dictionary, origin: Vector2, dir: Vector2i, windup_ticks: int) -> void:
	var reach_px := _golem_strike_reach_px(m, a)
	# Minimale def voor TelegraphAttack/Layer: altijd cirkel met strike-reach.
	var def := {
		"id": attack_id,
		"shape": "circle",
		"reach": reach_px,
		"windup_ms": GolemBoss.ticks_to_ms(windup_ticks),
		"active_ms": GolemBoss.ticks_to_ms(int(a.get("active", 1))),
		"recovery_ms": 0,
		"power": float(a.get("power", 1.0)),
		"boss": true,
	}
	var tg: TelegraphAttack = e.get("tg", null)
	if tg == null:
		tg = TelegraphAttack.new()
		e["tg"] = tg
	else:
		tg.cancel()
	var origin_i := TelegraphShape.to_px(origin)
	const SHAPE_ID := "circle"
	e["golem_tg_def"] = def
	e["golem_tg_origin"] = origin_i
	e["golem_tg_dir"] = dir
	e["golem_tg_shape"] = SHAPE_ID
	e["golem_tg_reach"] = reach_px
	tg.mirror_from_network(def, 0, TelegraphState.State.WINDUP, windup_ticks, origin_i, dir, SHAPE_ID)
	e["tele"] = float(windup_ticks) * TICK_DT


func _golem_strike_reach_px(m: Node, a: Dictionary) -> int:
	var reach := float(a.get("reach_tiles", 1.0)) * 16.0
	if str(a.get("aim", "")) != "target":
		reach += 8.0 * (maxf(m.size.x, m.size.y) - 1.0)
	return roundi(reach)


func _golem_clear_telegraph(e: Dictionary) -> void:
	if e.has("tg"):
		(e["tg"] as TelegraphAttack).cancel()
	e["tele"] = 0.0
	e.erase("golem_tg_def")
	e.erase("golem_tg_origin")
	e.erase("golem_tg_dir")
	e.erase("golem_tg_shape")
	e.erase("golem_tg_reach")


func _golem_clear_visuals(m: Node, e: Dictionary) -> void:
	_golem_clear_telegraph(e)
	var view: Node = e.get("golem_view", null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	e.erase("golem_view")
	var flash: Node = m.get_node_or_null("GolemHitFlashTemp") if m != null else null
	if flash != null:
		flash.queue_free()


func _ensure_golem_view(m: Node, e: Dictionary) -> GolemBossView:
	var existing: Node = e.get("golem_view", null)
	if existing != null and is_instance_valid(existing):
		return existing as GolemBossView
	var view := GolemBossView.new()
	view.name = "GolemBossView"
	# Geen dubbele body: map-sprite blijft; battle-body van de view uit (marker/kern/flash wel).
	view.body.visible = false
	m.add_child(view)
	e["golem_view"] = view
	return view


func _golem_sync_visual(m: Node, e: Dictionary, fight: GolemFight) -> void:
	var view := _ensure_golem_view(m, e)
	var target_local := Vector2.ZERO
	if e.has("golem_origin"):
		target_local = (e["golem_origin"] as Vector2) - m.position
	view.sync(fight, target_local)
	# Windup-ticks exact uit GolemFight (geen eigen klok, geen extra waarschuwingstijd).
	if fight.step == GolemFight.Step.WINDUP and e.has("golem_tg_def") and e.has("tg"):
		var def: Dictionary = e["golem_tg_def"]
		(e["tg"] as TelegraphAttack).mirror_from_network(
				def, 0, TelegraphState.State.WINDUP, int(fight.step_left),
				e.get("golem_tg_origin", Vector2i.ZERO), e.get("golem_tg_dir", Vector2i.DOWN),
				str(e.get("golem_tg_shape", "circle")))
		e["tele"] = float(fight.step_left) * TICK_DT
	elif fight.step != GolemFight.Step.WINDUP and e.has("golem_tg_def"):
		# Strike/recovery/stagger: telegraaf weg (attack_hit/cancel doen dit al; vang netjes af).
		if fight.step != GolemFight.Step.ACTIVE:
			_golem_clear_telegraph(e)


## Tijdelijke feedback (geen permanente attack-sheet): golem_boss_v2_hit.png als korte flash.
func _golem_temp_hit_flash(m: Node) -> void:
	const HIT_PATH := "res://assets/sprites/enemies/golem_boss_v2_hit.png"
	if m == null or not ResourceLoader.exists(HIT_PATH):
		return
	var old := m.get_node_or_null("GolemHitFlashTemp")
	if old != null:
		old.queue_free()
	var tex := load(HIT_PATH) as Texture2D
	if tex == null:
		return
	var s := Sprite2D.new()
	s.name = "GolemHitFlashTemp"
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# ~2 tegels breed t.o.v. 196 px bron
	var sc := 32.0 / float(maxi(1, tex.get_width()))
	s.scale = Vector2(sc, sc)
	if m.sprite != null:
		s.position = m.sprite.position
	m.add_child(s)
	var tw := m.create_tween()
	tw.tween_interval(float(SomData.MONSTER_STRIKE_MS) / 1000.0)
	tw.tween_callback(s.queue_free)


## Aanval landt: elke levende held binnen het bereik (tegels uit GolemBoss.ATTACKS) wordt geraakt.
## Enige schade-pad voor Golem-aanvallen (telegraaf is visual-only).
func _golem_strike(m: Node, e: Dictionary, attack_id: String, power: float) -> void:
	golem_strike_count += 1
	var a := GolemBoss.attack(attack_id)
	var origin: Vector2 = e.get("golem_origin", center_of(m))
	var reach := float(_golem_strike_reach_px(m, a))
	# Hamerslag én grote AoE (shockwave): alleen de lokale held, client-only.
	var slam := attack_id in GolemBoss.SLAM_ATTACKS or bool(a.get("large_aoe", false))
	var shook := false
	for id in party_ids():
		if is_alive(id) and node_of(id) != null and origin.distance_to(body_of(id)) <= reach:
			golem_strike_hit_member_count += 1
			hit_member(id, int(e["atk"]), power, 0, m)
			if slam and not shook and _feel_local_hero(id) and shake != null and SomFeelData.ENABLED:
				shake.kick("boss_slam")
				shook = true


func _golem_spawn_adds(m: Node, ids: Array) -> void:
	if room == null or not room.has_method("add_monster"):
		return
	var i := 0
	for id in ids:
		var off := Vector2i(-2 if i % 2 == 0 else 3, 2)
		room.add_monster({"id": "golem_add_%d_%d" % [sim_tick, i], "enemy": str(id), "tile": [m.tile.x + off.x, m.tile.y + off.y], "moves": true})
		i += 1


## Page Warden: host tikt het gevecht. Doelkeuze alleen bij telegraph_start (threat blijft plakken
## tijdens de windup). Hitstop hierboven bevriest de baas, net als de Golem.
func _page_ai(m: Node, e: Dictionary, delta: float) -> void:
	var fight: PageWardenFight = e["page_warden"]
	if float(e["flash"]) > 0.0:
		e["flash"] = float(e["flash"]) - delta
	_pose_tick(m, e, delta)
	fight.tick()
	_page_events(m, e, fight.take_events())
	if sim_tick % 60 == 0:
		_page_decay_range(m)
	_page_sync_visual(m, e, fight)
	_tint(m, e)


func _page_events(m: Node, e: Dictionary, evs: Array) -> void:
	for ev in evs:
		var d: Dictionary = (ev as Dictionary).duplicate()
		d["tick"] = sim_tick
		page_events.append(d)
		while page_events.size() > PAGE_EVENT_CAP:
			page_events.pop_front()
		match str(d.get("type", "")):
			"telegraph_start":
				var aid := str(d["id"])
				var def := PageWardenBoss.attack_px(aid)
				var ranged := bool(d.get("ranged", false))
				_page_choose_target(m, e, ranged)
				var origin := TelegraphShape.to_px(center_of(m))
				var dir := _page_aim_dir(e, origin)
				e["page_attack"] = aid
				e["page_def"] = def
				e["page_origin"] = origin
				e["page_dir"] = dir
				_page_show_telegraph(e, def, origin, dir, int(d["windup"]))
				_monster_pose(m, e, "attack", 0, float(d["windup"]) / float(TICK_HZ) + 0.05)
				if room and room.has_node("Objects"):
					SomFx.number(room.get_node("Objects"), center_of(m) + Vector2(0, -14), "!", Color(1, 0.3, 0.3), float(d["windup"]) / float(TICK_HZ))
			"attack_hit":
				# Schade op deze tick, zelfde oorsprong. De telegraaf blijft tot ACTIVE voorbij is,
				# anders ziet de gast in de snapshot alleen IDLE.
				_page_strike(e, str(d["id"]), float(d["power"]))
				_monster_pose(m, e, "attack", 1, SomData.MONSTER_STRIKE_MS / 1000.0)
			"telegraphs_cancelled", "stagger_break":
				_page_clear_telegraph(e)
			"phase":
				e["page_phase"] = int(d["index"])
			"adds":
				_page_spawn_adds(m, d.get("ids", []))


func _page_show_telegraph(e: Dictionary, def: Dictionary, origin: Vector2i, dir: Vector2i, windup_ticks: int) -> void:
	var tg: TelegraphAttack = e.get("tg", null)
	if tg == null:
		return
	tg.mirror_from_network(def, 0, TelegraphState.State.WINDUP, windup_ticks, origin, dir, str(def.get("shape", "line")))
	e["tele"] = float(windup_ticks) * TICK_DT


func _page_sync_visual(m: Node, e: Dictionary, fight: PageWardenFight) -> void:
	var view := _ensure_page_view(m, e)
	if view != null:
		view.sync(fight)
	if e.has("page_def") and e.has("tg"):
		var phase := -1
		if fight.step == PageWardenFight.Step.WINDUP:
			phase = TelegraphState.State.WINDUP
		elif fight.step == PageWardenFight.Step.ACTIVE:
			phase = TelegraphState.State.ACTIVE
		elif fight.step == PageWardenFight.Step.RECOVERY:
			phase = TelegraphState.State.RECOVERY
		if phase >= 0:
			var def: Dictionary = e["page_def"]
			(e["tg"] as TelegraphAttack).mirror_from_network(
					def, 0, phase, int(fight.step_left),
					e.get("page_origin", Vector2i.ZERO), e.get("page_dir", Vector2i.DOWN),
					str(def.get("shape", "line")))
			e["tele"] = float(fight.step_left) * TICK_DT
		else:
			_page_clear_telegraph(e)


## Treffer op de echte vorm (lijn / cirkel / kegel), niet op een vervangende cirkel.
## Iframes en perfect-dodge lopen via hit_member, net als bij de Golem.
func _page_strike(e: Dictionary, attack_id: String, power: float) -> void:
	page_strike_count += 1
	var def: Dictionary = e.get("page_def", PageWardenBoss.attack_px(attack_id))
	if def.is_empty():
		return
	var origin: Vector2i = e.get("page_origin", Vector2i.ZERO)
	var dir: Vector2i = e.get("page_dir", Vector2i.DOWN)
	var shape := TelegraphShape.from_data(str(def.get("shape", "line")), origin, dir, def)
	for slot in _coop_slots.keys():
		var id := str(_coop_slots[slot])
		var body := _page_body(int(slot))
		if body == Vector2.INF or not is_alive(id):
			continue
		if not shape.contains_i(TelegraphShape.to_px(body)):
			continue
		page_strike_hits += 1
		hit_member(id, int(e["atk"]), power, 0, true)


func _page_spawn_adds(m: Node, ids: Array) -> void:
	if room == null or not room.has_method("add_monster"):
		return
	var kept: Array = PageWardenBoss.clamp_adds(enemies.size(), ids, Protocol.SNAPSHOT_ENEMY_BUDGET)
	var i := 0
	for id in kept:
		var off := Vector2i(2 if i % 2 == 0 else -2, 2)
		room.add_monster({
			"id": "page_add_%d_%d" % [sim_tick, i],
			"enemy": str(id),
			"tile": [m.tile.x + off.x, m.tile.y + off.y],
			"moves": true,
		})
		i += 1


func _page_clear_telegraph(e: Dictionary) -> void:
	if e.has("tg"):
		(e["tg"] as TelegraphAttack).cancel()
	e["tele"] = 0.0
	e.erase("page_def")


func _page_clear_visuals(m: Node, e: Dictionary) -> void:
	_page_clear_telegraph(e)
	var view: Node = e.get("page_view", null)
	if view != null and is_instance_valid(view):
		view.queue_free()
	e.erase("page_view")
	if m != null and m.sprite:
		m.sprite.visible = true


func _ensure_page_view(m: Node, e: Dictionary) -> PageWardenView:
	var existing: Node = e.get("page_view", null)
	if existing != null and is_instance_valid(existing):
		return existing as PageWardenView
	var view := PageWardenView.new()
	view.name = "PageWardenView"
	# Voetenanker (128, 194) ligt op de oorsprong van de view. Onderkant van het blok ≈ y=8.
	view.position = Vector2(0, 8)
	m.add_child(view)
	if m.sprite:
		m.sprite.visible = false
	e["page_view"] = view
	return view


## Gast tekent de platen uit de al gemirrorde snapshot-telegraaf. Geen tick, geen threat, geen RNG.
func _page_sync_guest_visual(e: Dictionary, orbit_tick: int, pose: int) -> void:
	if e.get("page_warden", null) != null:
		return
	var view: PageWardenView = e.get("page_view", null)
	if view == null or not is_instance_valid(view):
		return
	var tg: TelegraphAttack = e.get("tg", null)
	var tele_phase := TelegraphState.State.IDLE
	var aid := ""
	if tg != null and tg.is_busy():
		tele_phase = tg.state()
		aid = tg.attack_id()
	view.sync_guest(_page_guest_phase(e), tele_phase, aid, orbit_tick, pose)


## Zichtbare staat voor de gast, in het bestaande pose-byte. Geen extra snapshot-velden.
func _page_wire_pose(e: Dictionary) -> int:
	var fight: PageWardenFight = e.get("page_warden", null)
	if fight == null:
		return 0
	var pose := 0
	if fight.step == PageWardenFight.Step.STAGGER or fight.step == PageWardenFight.Step.RECOVERY:
		pose |= PageWardenView.POSE_HIT
	if fight.core.open:
		pose |= PageWardenView.POSE_ORBIT
	if fight.is_invulnerable():
		pose |= PageWardenView.POSE_FLASH
		var left := int(fight.pm._invuln_ticks)
		var t := 1.0 - float(left) / float(BossPhaseMachine.INVULN_TICKS)
		var frame := clampi(int(t * PageWardenBoss.SPRITE_PHASE_FLASH_FRAMES), 0, PageWardenBoss.SPRITE_PHASE_FLASH_FRAMES - 1)
		pose |= frame << PageWardenView.POSE_FRAME_SHIFT
	return pose


## Zelfde drempel als fase 0 van het script (hp_until 0,50). Volle HP blijft fase 1-plaat.
func _page_guest_phase(e: Dictionary) -> int:
	var max_hp := maxi(1, int(e.get("max_hp", 1)))
	var hp := int(e.get("hp", max_hp))
	if hp >= max_hp:
		return 0
	var limit := clampi(roundi(float(max_hp) * 0.50), 0, max_hp)
	return 1 if hp <= limit else 0


func _page_seat_count() -> int:
	return clampi(_coop_slots.size(), 1, 4)


func _page_body(slot: int) -> Vector2:
	var n := _coop_body(slot)
	if n == null:
		return Vector2.INF
	return n.position + Vector2(0, SomData.BODY_Y)


func _page_aim_dir(e: Dictionary, origin: Vector2i) -> Vector2i:
	var slot := int(e.get("page_slot", Protocol.NO_SLOT))
	if slot < 0:
		return Vector2i.DOWN
	var body := _page_body(slot)
	if body == Vector2.INF:
		return Vector2i.DOWN
	var aim := TelegraphShape.to_px(body)
	var dir := TelegraphShape.dir_from_vector(Vector2(aim - origin))
	if dir == Vector2i.ZERO:
		return Vector2i.DOWN
	return dir


func _page_choose_target(m: Node, e: Dictionary, ranged: bool) -> void:
	if page_threat == null:
		page_threat = ThreatTable.new()
	var ranked := _page_living_nearest(m)
	var ids: Array = []
	var near: Array = []
	for row in ranked:
		var slot := int(row["slot"])
		ids.append(slot)
		if float(row["dist"]) <= 32.0:
			near.append(slot)
	var slot := page_threat.choose(ids, near, ranged, _threat_tick())
	e["page_slot"] = slot
	e["target"] = str(_coop_slots.get(slot, "")) if slot >= 0 else ""


func _page_living_nearest(m: Node) -> Array:
	var rows: Array = []
	for slot in _coop_slots.keys():
		var hid := str(_coop_slots[slot])
		if not is_alive(hid):
			continue
		var body := _page_body(int(slot))
		if body == Vector2.INF:
			continue
		rows.append({"slot": int(slot), "dist": center_of(m).distance_to(body)})
	rows.sort_custom(func(a, b):
		if is_equal_approx(float(a["dist"]), float(b["dist"])):
			return int(a["slot"]) < int(b["slot"])
		return float(a["dist"]) < float(b["dist"]))
	return rows


func _page_decay_range(m: Node) -> void:
	if page_threat == null:
		return
	_page_range_scratch.clear()
	var limit := float(SomData.CHASE_RANGE) * 16.0
	for slot in _coop_slots.keys():
		var hid := str(_coop_slots[slot])
		if not is_alive(hid):
			continue
		var body := _page_body(int(slot))
		if body == Vector2.INF:
			continue
		if center_of(m).distance_to(body) <= limit:
			_page_range_scratch.append(int(slot))
	page_threat.decay_out_of_range(_page_range_scratch)


func _page_note_damage(hero_id: String, amount: int) -> void:
	if page_threat == null or amount <= 0 or hero_id == "":
		return
	page_threat.note_damage(_slot_for_hero(hero_id), amount, _is_tank_id(hero_id))


func _page_note_heal(hero_id: String, amount: int) -> void:
	if amount <= 0 or hero_id == "":
		return
	if page_threat != null:
		page_threat.note_heal(_slot_for_hero(hero_id), amount, _is_tank_id(hero_id))
	_colo_note_heal(hero_id, amount)


## TODO(M6): taunt-hook. Uitdaging (Dax) roept hier later
## page_threat.taunt(_slot_for_hero(hero_id), sim_tick) aan.
## Nu niet aankoppelen: geen aanroep vanuit schade, heal of de AI.


func _page_clear_hero(hero_id: String) -> void:
	if page_threat == null or hero_id == "":
		return
	page_threat.clear_slot(_slot_for_hero(hero_id))


## Bazen die bij het laden van de kamer nog geen co-op zagen (register liep vóór setup_coop).
func _page_adopt_bosses() -> void:
	if room == null:
		return
	var pending: Array = []
	for m in room.monsters:
		if is_instance_valid(m) and page_warden_rt_applies(m) and not enemies.has(m):
			pending.append(m)
	for m in pending:
		register(m)


## Inktwurm / Inktspuw: TelegraphState + vaste shape (T4a). Zelfde cadans als de float-telegraaf.
func _enemy_ai_telegraph(m: Node, e: Dictionary, delta: float) -> void:
	if Settings.action_battles() and SomStaggerData.in_wankel(e):
		_enemy_wankel_hold(m, e, delta)
		return
	var tg: TelegraphAttack = e["tg"]
	if float(e["flash"]) > 0.0:
		e["flash"] = float(e["flash"]) - delta
	_pose_tick(m, e, delta)
	if m.is_stunned():
		if tg.is_busy():
			tg.cancel()
			e.erase("tg_attack")
		_sync_telegraph_meters(e, tg)
		_tint(m, e)
		return
	if not tg.is_busy():
		e["target"] = _target_for(m)
		e.erase("tg_attack")
	var tid := str(e["target"])
	if tid == "" or (coop_mode and mp_seats_live() and node_of(tid) == null):
		if coop_mode and mp_seats_live() and tid != "":
			e["target"] = ""
		if tg.is_busy() and tg.in_windup():
			tg.cancel()
			e.erase("tg_attack")
		_sync_telegraph_meters(e, tg)
		_tint(m, e)
		return
	var dist: float = center_of(m).distance_to(body_of(tid))
	if tg.is_busy():
		if tg.in_windup() and not is_alive(tid):
			tg.cancel()
			e.erase("tg_attack")
		else:
			tg.tick()
			if tg.entered_active_this_tick():
				_monster_pose(m, e, "attack", 1, SomData.MONSTER_STRIKE_MS / 1000.0)
				var aid := str(e.get("tg_attack", SomActionAttacks.default_attack_for_enemy(m.enemy_id)))
				var def: Dictionary = SomActionAttacks.attack(aid)
				var power := float(def.get("power", 1.0))
				var hit_pt := TelegraphShape.to_px(body_of(tid))
				if tg.hits_point_i(hit_pt):
					var root_ticks := int(def.get("root_ticks", CombatRoots.MAX_ROOT_TICKS)) if bool(def.get("applies_root", false)) else 0
					hit_member(tid, int(e["atk"]), power, root_ticks, m)
				if bool(def.get("spawns_zone", false)) and _zones_authority():
					combat_zones.try_spawn(
							_enemy_index(m),
							tg.locked_origin(),
							int(def.get("reach", 16)),
							int(def.get("zone_ticks", 120)),
							int(e["atk"]),
							float(def.get("zone_dot_power", 0.3)),
							float(def.get("zone_slow_mult", 0.6)),
					)
		_sync_telegraph_meters(e, tg)
	elif tg.can_start() and dist <= SomData.ENEMY_REACH:
		var to: Vector2 = body_of(tid) - center_of(m)
		m.facing = Vector2i(signi(roundi(to.x)), 0) if absf(to.x) >= absf(to.y) else Vector2i(0, signi(roundi(to.y)))
		var aid := forced_enemy_attack if forced_enemy_attack != "" else SomActionAttacks.pick_attack(m.enemy_id, rng)
		if forced_enemy_attack != "":
			forced_enemy_attack = ""
		var def: Dictionary = SomActionAttacks.attack(aid)
		if str(e.get("tg_attack", "")) != aid:
			tg.configure(def, SomActionAttacks.cooldown_ms(room.room_id, room.tier()))
			e["tg_attack"] = aid
		var origin: Vector2i = TelegraphShape.to_px(body_of(tid)) if str(def.get("aim", "")) == "target" else TelegraphShape.to_px(center_of(m))
		var dir: Vector2i = TelegraphShape.dir_from_vector(to)
		tg.start(origin, dir, str(def.get("shape", "line")))
		SomSignature.on_telegraph_started(e)
		_sync_telegraph_meters(e, tg)
		var tobjs := room.get_node("Objects")
		SomEnemyRead.begin_telegraph(self, m, tobjs, Callable(self, "center_of"), SomData.TELEGRAPH,
				Callable(self, "_telegraph_charge_pose").bind(m, e, SomData.TELEGRAPH + 0.05))
	else:
		_sync_telegraph_meters(e, tg)
	if dist > SomData.ENEMY_REACH - 6.0 and float(e["tele"]) <= 0.0:
		e["chase"] = float(e["chase"]) - delta
		if float(e["chase"]) <= 0.0 and not m.is_moving and dist < SomData.CHASE_RANGE * 16.0:
			e["chase"] = SomSignature.chase_interval(SomData.CHASE_INTERVAL, e)
			_step_toward(m, body_of(tid))
	_tint(m, e)


func _sync_telegraph_draw() -> void:
	if telegraph_layer == null:
		return
	telegraph_layer.sync_from_enemies(enemies, Callable(self, "_telegraph_interruptible"))
	telegraph_layer.sync_stagger_bars(enemies, Callable(self, "center_of"))
	telegraph_layer.sync_from_zones(combat_zones)
	telegraph_layer.sync_from_roots(combat_roots, _root_icon_positions())


## Verhaal-beats (vlaggen, kern) alleen op de host / solo: clients krijgen ze niet zelf.
func _story_authority() -> bool:
	return not coop_mode or coop_sim_host


func _zones_authority() -> bool:
	return not coop_mode or coop_sim_host


func _zone_slow_mult_for_id(id: String) -> float:
	if id == "" or not is_alive(id):
		return 1.0
	var p := body_of(id)
	if p == Vector2.INF:
		return 1.0      # MP: geen lichaam (nog niet gespawnd / net vertrokken)
	return combat_zones.slow_mult_at(TelegraphShape.to_px(p))


func _tick_roots() -> void:
	if not _roots_authority():
		return
	combat_roots.tick()


func _roots_authority() -> bool:
	return not coop_mode or coop_sim_host


## Visueel: FX_ROOT-onderkant op MapSprite-voetlijn (node.y + 8): body (BODY_Y -6) + 14 = +8.
const ROOT_FOOT_OFFSET_PX := 14.0


func _root_icon_positions() -> Dictionary:
	var out: Dictionary = {}
	for hid in party_ids():
		if not is_alive(hid):
			continue
		var p := body_of(hid)
		if p == Vector2.INF:
			continue    # MP: geen lichaam om het icoon op te zetten
		out[hid] = p + Vector2(0, ROOT_FOOT_OFFSET_PX)
	return out


## Dodge-hook (Combat T6): breekt root onmiddellijk en start immuniteit.
func break_root(id: String) -> void:
	if not _roots_authority():
		return
	combat_roots.break_root(id)


func _clear_transient_combat() -> void:
	if shake != null:
		shake.stop()
	combat_zones.clear_all()
	combat_roots.clear_all()
	combat_stamina.clear_all()
	_dodge_roll_ticks.clear()
	_dodge_cd_ticks.clear()
	_dodge_dir.clear()
	_pd_age.clear()
	_pd_icd.clear()
	_pd_counter.clear()
	_pd_flash.clear()
	_sig_icd.clear()
	last_sig_heal = 0
	sig_heal_total = 0
	sig_backstab_hits = 0
	perfect_count = 0
	perfect_event_ticks.clear()
	chain_reset("*")
	heavy_hold.clear()
	_ai_heavy.clear()


func _tick_zones() -> void:
	if not _zones_authority():
		return
	var dots: Array = combat_zones.tick()
	for z in dots:
		for hid in party_ids():
			if not is_alive(hid):
				continue
			var bp := body_of(hid)
			if bp == Vector2.INF:
				continue    # MP: geen lichaam, geen zone-DoT
			var px := TelegraphShape.to_px(bp)
			if combat_zones.contains_point(px, z):
				hit_member_zone_dot(hid, int(z.get("atk", 1)), float(z.get("dot_power", 0.3)))


func _telegraph_interruptible(attack_id: String) -> bool:
	# Geel alleen in de colo: enemy_attacks.gd blijft zonder interruptible-vlag (solo/DLS/Classic rood).
	if _colo_room() and (attack_id == "inktspuw" or attack_id == "inktplas"):
		return true
	var def: Dictionary = SomActionAttacks.attack(attack_id)
	return bool(def.get("interruptible", false))


## Kamerdata-vlag online_colo. Solo/DLS/Classic hebben die vlag niet.
func _colo_room() -> bool:
	return _online_colo_combat()


## Host van de colo-sim: co-op-simhost, of solo-host (buiten co-op).
func _colo_host() -> bool:
	return _colo_room() and (not coop_mode or coop_sim_host)


## interrupt() plus Control-event. Buiten de colo identiek aan een kale interrupt().
func _colo_tg_interrupt(m: Node, e: Dictionary) -> bool:
	if not e.has("tg"):
		return false
	var tg: TelegraphAttack = e["tg"]
	var aid := tg.attack_id()
	var ok := tg.interrupt()
	if ok and _colo_host() and str(e.get("colo_arch", "")) == "caster" and _telegraph_interruptible(aid):
		colo_windup_interrupted.emit(m)
		_colo_ctl_land_seen[m] = true
	return ok


## Nieuwe golf: Tank-terugval telt alleen treffers van déze golf.
func colo_reset_wave() -> void:
	colo_tank_hits = [0, 0, 0, 0]


## Host: ThreatTable voor colo-baas of elite. Doelkeuze van die vijanden wijzigt niet.
func colo_bind_threat(m: Node) -> void:
	if not _colo_host() or m == null or not enemies.has(m):
		return
	var e: Dictionary = enemies[m]
	if e.get("colo_boss", false) != true and str(e.get("colo_arch", "")) != "elite":
		return
	if not colo_threat.has(m):
		colo_threat[m] = ThreatTable.new()


func _colo_note_damage(m: Node, hero_id: String, amount: int) -> void:
	if not _colo_host() or amount <= 0 or hero_id == "" or not colo_threat.has(m):
		return
	var table: ThreatTable = colo_threat[m]
	table.note_damage(_slot_for_hero(hero_id), amount, _is_tank_id(hero_id))


func _colo_note_heal(hero_id: String, amount: int) -> void:
	if not _colo_host() or amount <= 0 or hero_id == "" or colo_threat.is_empty():
		return
	var slot := _slot_for_hero(hero_id)
	var tank := _is_tank_id(hero_id)
	for table_v in colo_threat.values():
		if table_v is ThreatTable:
			(table_v as ThreatTable).note_heal(slot, amount, tank)


## Hoogste threat; gelijke score: laagste stoel. Alles 0: stoel met de meeste baas/elite-treffers.
func _colo_top_slot(src: Node) -> int:
	var table: ThreatTable = colo_threat.get(src, null) as ThreatTable
	var best := 0
	var best_th := -1.0
	var any := false
	for s in ThreatTable.SLOTS:
		var th := table.threat_of(s) if table != null else 0.0
		if th > 0.0:
			any = true
		if th > best_th:
			best_th = th
			best = s
	if any:
		return best
	var hit_best := 0
	var hit_n := -1
	for s2 in ThreatTable.SLOTS:
		var n := int(colo_tank_hits[s2]) if s2 < colo_tank_hits.size() else 0
		if n > hit_n:
			hit_n = n
			hit_best = s2
	return hit_best


func _colo_is_tank_src(src_node: Node) -> bool:
	if src_node == null or not enemies.has(src_node):
		return false
	var e: Dictionary = enemies[src_node]
	return e.get("colo_boss", false) == true or str(e.get("colo_arch", "")) == "elite"


func _colo_note_boss_hit(hero_id: String, src_node: Node) -> void:
	if not _colo_host() or not _colo_is_tank_src(src_node):
		return
	var slot := _slot_for_hero(hero_id)
	if slot >= 0 and slot < colo_tank_hits.size():
		colo_tank_hits[slot] = int(colo_tank_hits[slot]) + 1
	var top := _colo_top_slot(src_node)
	colo_boss_hit.emit(slot, top)


func _sync_telegraph_meters(e: Dictionary, tg: TelegraphAttack) -> void:
	if tg.in_windup():
		e["tele"] = float(tg.ticks_left_in_phase()) * TICK_DT
		e["cd"] = 0.0
	elif tg.in_cooldown():
		e["tele"] = 0.0
		e["cd"] = float(tg.ticks_left_in_phase()) * TICK_DT
	else:
		e["tele"] = 0.0
		e["cd"] = 0.0


func _step_toward(m: Node, to: Vector2) -> void:
	var d: Vector2 = to - center_of(m)
	var a := Vector2i(signi(roundi(d.x)), 0)
	var b := Vector2i(0, signi(roundi(d.y)))
	if absf(d.y) > absf(d.x):
		var t := a
		a = b
		b = t
	for dir in [a, b]:
		if dir != Vector2i.ZERO and room.monster_can_enter(m, m.tile + dir) == "free":
			m.try_step(dir)
			return
	if a != Vector2i.ZERO:
		m.facing = a
		m._update_frame()


func _tint(m: Node, e: Dictionary) -> void:
	if m.sprite == null or m.is_stunned():
		return
	if bool(e.get("pd_freeze", false)) and int(e.get("hitstop", 0)) > 0:
		m.sprite.modulate = SomPerfectDodgeData.COL_FREEZE_TINT
	elif SomHitReact.contact_flash_active(m):
		m.sprite.modulate = Color.WHITE
	elif float(e["flash"]) > 0.0:
		m.sprite.modulate = Color(3, 3, 3)       # hit flash (wit, alleen zonder hurt-sheet)
	elif float(e["tele"]) > 0.0:
		var on := fmod(float(e["tele"]), 0.16) < 0.08
		m.sprite.modulate = Color(1.8, 0.5, 0.5) if on else Color.WHITE     # telegraaf: rood knipperen
	else:
		# Colo-baas houdt zijn tint in rust; buiten de colo bestaat colo_tint niet (WHITE).
		var rest: Variant = e.get("colo_tint", Color.WHITE)
		m.sprite.modulate = rest if rest is Color else Color.WHITE


## Vijand raakt de bestuurde held. src is de aanvallende vijand-node (null = onbekend,
## zelfde pad als voorheen: geen freeze-doel). Oude naam hit_player blijft voor tests.
func hit_player(atk: int, _from := Vector2.ZERO, src: Node = null) -> void:
	hit_member(active_id, atk, 1.0, 0, src)


## Troep en adds in online co-op Easy: 1.2. Baasklap en elke andere kamer: enemy_damage_mult (2.2 x gebied).
## Colosseum (alleen als room.room.online_colo): eigen basis uit de circuit-data, daarna x gebied.
func enemy_hit_mult(boss_hit: bool = false, src_node = null) -> float:
	var rid := str(room.room_id)
	var tier := int(room.tier())
	if _online_colo_combat():
		return _colo_enemy_hit_mult(src_node, rid, tier)
	if _online_easy_combat() and not boss_hit:
		return SomData.coop_enemy_damage_mult("easy", rid, tier, false)
	return SomData.enemy_damage_mult(rid, tier)


## Alleen de kamerdata-vlag; room.online_colo bestaat niet als property.
func _online_colo_combat() -> bool:
	if room == null:
		return false
	var raw: Variant = room.get("room")
	return raw is Dictionary and (raw as Dictionary).get("online_colo", false) == true


## Colo: dmg.boss als de bron een colo-baas is, anders dmg.troop. Zone-DoT heeft geen bron -> troep.
func _colo_enemy_hit_mult(src_node, rid: String, tier: int) -> float:
	var colo_data: Dictionary = {}
	if room != null and "colo_data" in room and room.colo_data is Dictionary:
		colo_data = room.colo_data
	if colo_data.is_empty():
		colo_data = MpColoDataC.load_default().get("data", {})
	var mode := OnlineDlsRunC.mode
	if mode == "":
		var raw: Variant = room.get("room") if room != null else null
		if raw is Dictionary:
			mode = str((raw as Dictionary).get("online_mode", ""))
	var dmg: Variant = MpColoDataC.circuit(colo_data, mode).get("dmg", {})
	var troop := 1.2
	var boss := 2.2
	if dmg is Dictionary:
		troop = float((dmg as Dictionary).get("troop", troop))
		boss = float((dmg as Dictionary).get("boss", boss))
	var is_boss := false
	var node := _hit_src_node(src_node)
	if node != null and enemies.has(node):
		is_boss = (enemies[node] as Dictionary).get("colo_boss", false) == true
	var base := boss if is_boss else troop
	return base * SomData.area_rule(rid, tier, "atk")


func _online_easy_combat() -> bool:
	if not coop_mode or room == null or room.get("online_dls") != true:
		return false
	var mode := ""
	var raw: Variant = room.get("room")
	if raw is Dictionary:
		mode = str((raw as Dictionary).get("online_mode", ""))
	if mode == "" and OnlineDlsRun.active:
		mode = OnlineDlsRun.mode
	return mode == "easy"


func _hit_src_node(src) -> Node:
	return src if src is Node else null


func _hit_src_boss(src) -> bool:
	# Geen bool(Variant): Godot 4.3 kent geen bool-constructor (CI golemarena*).
	if src is bool:
		return src
	if src is Node and enemies.has(src):
		var e: Dictionary = enemies[src]
		if e.get("golem", false):
			return true
		if e.get("page_warden", null) != null:
			return true
	return false


func _perfect_active() -> bool:
	return SomPerfectDodgeData.is_active() and Settings.action_battles()


func _pd_counter_active(id: String) -> bool:
	return _perfect_active() and int(_pd_counter.get(id, 0)) > 0


func _perfect_window(id: String) -> int:
	return SomPerfectDodgeData.window_for_hero(self, id)


func _tick_perfect_dodge_pre() -> void:
	if not _perfect_active():
		return
	for id in _pd_age.keys():
		if int(_dodge_roll_ticks.get(id, 0)) > 0:
			_pd_age[id] = int(_pd_age.get(id, 0)) + 1
		else:
			_pd_age.erase(id)
	var icd_rm: Array = []
	for id in _pd_icd.keys():
		var v := int(_pd_icd[id]) - 1
		if v <= 0:
			icd_rm.append(id)
		else:
			_pd_icd[id] = v
	for id in icd_rm:
		_pd_icd.erase(id)
	var ctr_rm: Array = []
	for id in _pd_counter.keys():
		var c := int(_pd_counter[id]) - 1
		if c <= 0:
			ctr_rm.append(id)
		else:
			_pd_counter[id] = c
	for id in ctr_rm:
		_pd_counter.erase(id)
	var flash_rm: Array = []
	for id in _pd_flash.keys():
		var f := int(_pd_flash[id]) - 1
		if f <= 0:
			flash_rm.append(id)
		else:
			_pd_flash[id] = f
	for id in flash_rm:
		_pd_flash.erase(id)


func _tick_perfect_flash_vis() -> void:
	if not _perfect_active() or room == null:
		return
	for id in party_ids():
		var n := node_of(id)
		if n == null or not n.has_method("get") or n.get("sprite") == null:
			continue
		var spr: CanvasItem = n.sprite
		if int(_pd_flash.get(id, 0)) > 0:
			spr.modulate = Color(3, 3, 3)
		elif float(iframes.get(id, 0.0)) <= 0.0 and spr.modulate == Color(3, 3, 3):
			spr.modulate = Color.WHITE


func _is_perfect_dodge(id: String) -> bool:
	if not _perfect_active():
		return false
	if int(_dodge_roll_ticks.get(id, 0)) <= 0:
		return false
	if int(_pd_icd.get(id, 0)) > 0:
		return false
	var age := int(_pd_age.get(id, 0))
	return age > 0 and age <= _perfect_window(id)


func _apply_perfect_dodge(id: String, src: Node) -> void:
	SomSfx.play_perfect_dodge()
	perfect_count += 1
	perfect_event_ticks.append(clock.tick)
	_pd_icd[id] = SomPerfectDodgeData.ICD_TICKS
	_pd_counter[id] = SomPerfectDodgeData.COUNTER_WINDOW_TICKS
	combat_stamina.set_current(id, mini(SomData.STAMINA_MAX, combat_stamina.current(id) + SomPerfectDodgeData.STAMINA_REFUND))
	if src != null and enemies.has(src):
		var e: Dictionary = enemies[src]
		var stop := SomPerfectDodgeData.HITSTOP_TICKS
		if e.has("golem"):
			stop = SomPerfectDodgeData.GOLEM_HITSTOP_TICKS
		if stop > 0:
			e["hitstop"] = maxi(int(e.get("hitstop", 0)), stop)
			e["pd_freeze"] = true
			last_perfect_hitstop = int(e["hitstop"])
		else:
			last_perfect_hitstop = 0
	_pd_flash[id] = SomPerfectDodgeData.FLASH_TICKS
	if _feel_local_hero(id) and shake != null and SomFeelData.ENABLED:
		shake.kick("perfect")
	if room != null and room.has_node("Objects"):
		var ring_at := body_of(id)
		if ring_at != Vector2.INF:
			SomFx.perfect_ring(room.get_node("Objects"), ring_at + Vector2(0, -12))


func hit_member(id: String, atk: int, power: float = 1.0, root_ticks: int = 0, src = null) -> void:
	if down or not is_alive(id):
		return
	# MP: geen lichaam (stoel gemapt maar avatar nog niet gespawnd, of net vertrokken): geen treffer.
	if mp_seats_live() and node_of(id) == null:
		return
	var src_node := _hit_src_node(src)
	if float(iframes.get(id, 0.0)) > 0.0:
		if _is_perfect_dodge(id):
			_apply_perfect_dodge(id, src_node)
		_dodge(id)
		return
	var h := member(id)
	var mult: float = enemy_hit_mult(_hit_src_boss(src), src_node) * maxf(0.0, power)
	if mp_seats_live():
		mult *= _mp_bulwark_mult(id)
	var dmg := maxi(1, roundi(physical_damage(float(atk), float(GameState.effective_stat(h, "def")), 1.0, rng) * mult))
	h["hp"] = maxi(0, int(h["hp"]) - dmg)
	last_player_damage = dmg
	last_hit_id = id
	iframes[id] = SomData.PLAYER_IFRAMES
	if id == active_id:
		room.start_invuln(SomData.PLAYER_IFRAMES)
	var hurt := pose_tex(id, "hurt")
	var pd_hurt := int(h["hp"]) > 0 and _pd_hurt(id)      # MP fase 9b (solo: altijd false)
	if hurt and node_of(id) and int(h["hp"]) > 0 and not pd_hurt:
		SomFx.hurt_pose(node_of(id), hurt, SomData.HURT_TIME)
	var hit_at := body_of(id)
	if hit_at != Vector2.INF:
		SomFx.number(room.get_node("Objects"), hit_at + Vector2(0, -22), str(dmg), Color(1, 0.4, 0.4))
	player_hit.emit(dmg)
	SessieLog.actie_treffer(id, dmg, int(h["hp"]))
	if root_ticks > 0 and _roots_authority():
		combat_roots.try_apply_root(id, root_ticks)
	if int(h["hp"]) <= 0:
		on_member_hp_zero(id)
	_colo_note_boss_hit(id, src_node)


## Zone-DoT (T4b): respecteert iframes, zet geen nieuwe hit-invuln.
func hit_member_zone_dot(id: String, atk: int, power: float) -> void:
	if down or not is_alive(id):
		return
	if mp_seats_live() and node_of(id) == null:
		return
	if float(iframes.get(id, 0.0)) > 0.0:
		return
	var h := member(id)
	var mult: float = enemy_hit_mult(false) * maxf(0.0, power)
	if mp_seats_live():
		mult *= _mp_bulwark_mult(id)
	var dmg := maxi(1, roundi(physical_damage(float(atk), float(GameState.effective_stat(h, "def")), 1.0, rng) * mult))
	h["hp"] = maxi(0, int(h["hp"]) - dmg)
	last_player_damage = dmg
	last_hit_id = id
	var dot_at := body_of(id)
	if dot_at != Vector2.INF:
		SomFx.number(room.get_node("Objects"), dot_at + Vector2(0, -22), str(dmg), Color(0.55, 0.45, 0.95))
	player_hit.emit(dmg)
	if int(h["hp"]) <= 0:
		on_member_hp_zero(id)


## Klap tijdens iframes: ontwijk-pose (geen schade). Telt mee in dodges (tests).
var dodges := 0
func _dodge(id: String) -> void:
	break_root(id)
	var t := pose_tex(id, "dodge")
	var n := node_of(id)
	if t == null or n == null or n.get_node_or_null("SomHurtAnim") != null or n.get_node_or_null("SomDodgeAnim") != null:
		return
	dodges += 1
	if not _pd_seats.is_empty():
		_pd_note_dodge(n)                  # MP fase 9c: anim-staart
	if _pd_pose(n, "dodge", "SomDodgeAnim", [int(SomData.DODGE_TIME * 1000.0)]) == null:
		SomFx.dodge_pose(n, t, SomData.DODGE_TIME)


func _analog_speed() -> float:
	var s := SomData.MOVE_SPEED * heavy_move_mult(active_id)
	if touch and touch.run_on() and combat_stamina.can_sprint(active_id) and not heavy_charging(active_id):
		return s * 1.5
	return s


func _dodge_facing_dir(id: String) -> Vector2:
	var raw := Vector2.ZERO
	if id == active_id:
		raw = analog_dir() if _dodge_roll_ticks.get(id, 0) <= 0 else _dodge_dir.get(id, Vector2.ZERO)
		if raw.length_squared() <= 0.01 and touch and "joy_raw" in touch:
			raw = SomMove.joy_to_dir(touch.joy_raw)
		if raw.length_squared() <= 0.01:
			raw = SomMove.keys_to_dir()
	var n := node_of(id)
	if raw.length_squared() > 0.01:
		return raw.normalized()
	if target_lock and target_lock.locked_enemy() != null:
		var from := body_of(id)
		if from != Vector2.INF:
			var away: Vector2 = from - center_of(target_lock.locked_enemy())
			if away.length_squared() > 1.0:
				return away.normalized()
	if n != null:
		return Vector2(n.facing)
	return Vector2.DOWN


func try_active_dodge(id: String, dir: Vector2, free := false) -> bool:
	if not _roots_authority() or down or not is_alive(id):
		return false
	if int(_dodge_roll_ticks.get(id, 0)) > 0 or int(_dodge_cd_ticks.get(id, 0)) > 0:
		return false
	# T29 (Dennis 13:09): een actieve dodge mag een lopende slag annuleren (swing_lock blokkeert niet meer).
	if not free and not combat_stamina.spend(id, SomData.STAMINA_DODGE_COST):
		return false
	var d := dir.normalized() if dir.length_squared() > 0.01 else _dodge_facing_dir(id)
	if d.length_squared() <= 0.01:
		d = Vector2.DOWN
	_dodge_dir[id] = d
	_dodge_roll_ticks[id] = SomData.DODGE_DURATION_TICKS
	if _perfect_active():
		_pd_age[id] = 0
	_dodge_cd_ticks[id] = SomData.DODGE_COOLDOWN_TICKS
	chain_reset(id)            # dodge annuleert de aanvalsketen van deze actor
	if id == active_id:
		swing_lock = 0.0       # T29: dodge annuleert de lopende slag
	for sl in _coop_slots.keys():
		if str(_coop_slots[sl]) == id:
			_coop_swing_lock[sl] = 0.0
	heavy_cancel(id)           # en het opladen (geen zware slag)
	iframes[id] = float(SomData.DODGE_IFRAME_TICKS) * TICK_DT
	if id == active_id and room != null and room.has_method("start_invuln"):
		room.start_invuln(float(SomData.DODGE_IFRAME_TICKS) * TICK_DT)
	_dodge(id)
	_spawn_dodge_dust(id)
	SomSfx.play_dodge()
	return true


func _room_is_wall(t: Vector2i) -> bool:
	if room != null and room.has_method("is_wall"):
		return bool(room.is_wall(t))
	return false


## Dodge-stap: zelfde logische tegel-clamp als player._process_analog (SomSlide + move_and_collide).
func _spawn_dodge_dust(id: String) -> void:
	if room == null:
		return
	var n := node_of(id)
	if n == null:
		return
	var d: Vector2 = _dodge_dir.get(id, Vector2.RIGHT)
	var flip_h := d.x < -0.01
	SomFx.dust_dodge(room.get_node("Objects"), n.position, flip_h)
	if absf(d.x) < 0.35:
		SomFx.dust_land(room.get_node("Objects"), n.position)


func _apply_dodge_motion(n: Node2D, motion: Vector2) -> void:
	if motion == Vector2.ZERO:
		return
	var wall := Callable(self, "_room_is_wall")
	var voor := n.position
	var want := SomSlide.corrigeer(voor, voor + motion, wall)
	var delta := want - n.position
	if n is CharacterBody2D and delta != Vector2.ZERO:
		(n as CharacterBody2D).move_and_collide(delta)
	n.position = SomSlide.corrigeer(voor, n.position, wall)


func _tick_stamina_and_dodge() -> void:
	if not _roots_authority():
		return
	for id in party_ids():
		if not is_alive(id):
			continue
		var sprint: bool = id == active_id and touch != null and touch.run_on() and analog_dir().length_squared() > 0.01
		combat_stamina.tick_member(id, sprint)
	for id in _dodge_cd_ticks.keys():
		var cd := int(_dodge_cd_ticks[id]) - 1
		if cd <= 0:
			_dodge_cd_ticks.erase(id)
		else:
			_dodge_cd_ticks[id] = cd
	for id in _dodge_roll_ticks.keys():
		var left := int(_dodge_roll_ticks[id])
		if left <= 0:
			continue
		var step := SomData.DODGE_DISTANCE_PX / float(SomData.DODGE_DURATION_TICKS)
		var n := node_of(id)
		if n != null:
			_apply_dodge_motion(n, _dodge_dir.get(id, Vector2.ZERO) * step)
			if n == player:
				player.set("_target", n.position)
		left -= 1
		if left <= 0:
			_dodge_roll_ticks.erase(id)
			if n != null and room != null:
				SomFx.dust_land(room.get_node("Objects"), n.position)
		else:
			_dodge_roll_ticks[id] = left


func _tick_ally_dodge_ai(ally: Node) -> void:
	if not _roots_authority() or ally == null:
		return
	var hid := str(ally.hero_id)
	if hid == "" or not is_alive(hid):
		return
	if int(_dodge_roll_ticks.get(hid, 0)) > 0:
		return
	if not combat_stamina.can_pay(hid, SomData.STAMINA_DODGE_COST):
		return
	for m in enemies.keys():
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var e: Dictionary = enemies[m]
		if not e.has("tg"):
			continue
		var tg: TelegraphAttack = e["tg"]
		if tg == null or not tg.in_windup() or tg.ticks_left_in_phase() > 8:
			continue
		var aid := str(e.get("tg_attack", ""))
		if aid == "":
			continue
		var px := TelegraphShape.to_px(ally.body())
		if not tg.hits_point_i(px):
			continue
		if rng.randf() > 0.55:
			continue
		var away: Vector2 = ally.body() - center_of(m)
		try_active_dodge(hid, away)
		return


func on_member_hp_zero(id: String) -> void:
	if coop_mode:
		_coop_sync_down_rows()
		var slot := _slot_for_hero(id)
		if slot == Protocol.NO_SLOT:
			return
		var row: Dictionary = _coop_down[slot]
		row["hp"] = 0
		if not bool(row.get("down", false)):
			CoopRevive.enter_down(row)
			_coop_show_ko(slot, id, true)
			member_down.emit(id)
		_coop_finish_wipe_check()
		return
	_member_ko(id)


func coop_down_rows() -> Array:
	var out: Array = []
	for slot in _coop_down.keys():
		out.append(_coop_down[slot])
	if allies_enabled:
		_coop_append_ally_rows(out)
	return out


func _coop_sync_down_rows() -> void:
	for slot in _coop_slots.keys():
		var s := int(slot)
		var hid := str(_coop_slots[slot])
		if not _coop_down.has(s):
			_coop_make_down_row(s, hid, CoopSeat.CONTROLLER_HUMAN)
		var row: Dictionary = _coop_down[s]
		row["active"] = true
		row["participate"] = true
		row["hero_id"] = hid
		row["character_id"] = hid
		if str(row.get("base_hero", "")) == "":
			row["base_hero"] = hid
		var body := _coop_body(s)
		if body != null:
			row["x"] = int(body.position.x)
			row["y"] = int(body.position.y)
		var h := member(hid)
		if h.is_empty():
			if not bool(row.get("hp_ready", false)):
				row["hp"] = 1
				row["max_hp"] = 1
				row["hp_ready"] = true
		else:
			row["max_hp"] = maxi(1, int(h.get("max_hp", 1)))
			row["hp_ready"] = true
			if bool(row.get("down", false)) and int(h.get("hp", 0)) > 0:
				row["hp"] = int(h["hp"])
			elif not bool(row.get("down", false)):
				row["hp"] = int(h.get("hp", 0))
		_coop_park_revives(s, row)


func _coop_park_revives(slot: int, row: Dictionary) -> void:
	var n := int(row.get("revives", 0))
	_coop_revive_keep[slot] = n
	if OnlineDlsRun.active and slot >= 0 and slot < 4:
		OnlineDlsRun.note_revive(slot, n)


func _coop_make_down_row(slot: int, hero_id: String, controller: String) -> Dictionary:
	var row := CoopSeat.make(slot, hero_id, controller)
	var n := int(_coop_revive_keep.get(slot, 0))
	if OnlineDlsRun.active:
		n = maxi(n, OnlineDlsRun.revive_of(slot))
	row["revives"] = n
	_coop_down[slot] = row
	return row


## Enige reset van de revive-teller. Rooft een nieuwe rij daarna niet alsnog terug naar 0.
func _coop_begin_revive_run() -> void:
	CoopRevive.begin_run(coop_down_rows())
	_coop_revive_keep.clear()


## AI-stoel deelt het stoel-record. SomAlly schrijft daar channel_target op.
func coop_bind_seat_row(ally: SomAlly) -> void:
	if ally == null or not ally.seat_ai or ally.seat_slot < 0:
		return
	_coop_sync_down_rows()
	var slot := ally.seat_slot
	if not _coop_down.has(slot):
		_coop_make_down_row(slot, str(ally.hero_id), CoopSeat.CONTROLLER_AI)
	var row: Dictionary = _coop_down[slot]
	row["controller"] = CoopSeat.CONTROLLER_AI
	row["active"] = true
	row["participate"] = true
	row["hero_id"] = str(ally.hero_id)
	row["character_id"] = str(ally.hero_id)
	if str(row.get("base_hero", "")) == "":
		row["base_hero"] = str(ally.hero_id)
	row["x"] = int(ally.position.x)
	row["y"] = int(ally.position.y)
	ally.coop_row = row


## Host (of de enige sim zonder sessie) past Easy-vloerherstel één keer toe.
## Vloer 1 en andere modi doen niets. Gasten schrijven niets.
func apply_online_easy_entry() -> bool:
	if _easy_entry_done or GameState.party.is_empty():
		return false
	if not _easy_entry_authority() or not _online_easy_combat():
		return false
	var floor_no := _online_floor_no()
	_coop_sync_down_rows()
	var did := OnlineDlsFloor.apply_easy_entry("easy", floor_no, GameState.party, coop_down_rows())
	if not did:
		return false
	_easy_entry_done = true
	for row in coop_down_rows():
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var slot := int(row.get("slot", -1))
		var hid := str(row.get("hero_id", ""))
		if slot >= 0 and slot < Protocol.MAX_PLAYERS:
			_coop_park_revives(slot, row)
			_coop_show_ko(slot, hid, bool(row.get("down", false)))
	_refresh_tracked_vitals()
	return true


func _easy_entry_authority() -> bool:
	if not coop_mode or GameState.coop_is_guest():
		return false
	if coop_sim_host or GameState.coop_is_host():
		return true
	return not GameState.coop_in_session()


func _online_floor_no() -> int:
	if room != null and "mode_floor" in room:
		return int(room.mode_floor)
	if room != null:
		var raw: Variant = room.get("room")
		if raw is Dictionary and (raw as Dictionary).has("online_mode_floor"):
			return int((raw as Dictionary)["online_mode_floor"])
	if OnlineDlsRun.active:
		return OnlineDlsRun.floor_no
	return 1


## Host past het online rustpunt toe. Gasten schrijven niets; de snapshot volgt.
func coop_apply_online_rest() -> bool:
	if not _online_rest_authoritative():
		return false
	_coop_sync_down_rows()
	var rows := coop_down_rows()
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY or not CoopRevive.row_active(row):
			continue
		_rest_fill_seat(row)
	# De revive-teller blijft staan. Alleen begin_run() zet `revives` terug op 0.
	CoopRevive.apply_rest(rows)
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var hid := str(row.get("hero_id", ""))
		var h := member(hid)
		if not h.is_empty():
			h["hp"] = int(row.get("hp", h.get("hp", 0)))
			if row.has("mp") and h.has("mp"):
				h["mp"] = int(row["mp"])
		var slot := int(row.get("slot", -1))
		if slot < 0 or slot >= Protocol.MAX_PLAYERS:
			continue
		_coop_park_revives(slot, row)
		_coop_show_ko(slot, hid, bool(row.get("down", false)))
		if seat_controller != null and seat_controller.tracks(slot):
			var mp := int(row.get("mp", seat_controller.mp_of(slot)))
			seat_controller.set_hp_mp(slot, int(row.get("hp", 0)), mp)
	_coop_stamp_flags()
	_coop_update_ring(rows)
	return true


func _online_rest_authoritative() -> bool:
	if not coop_mode:
		return false
	if GameState.coop_is_guest():
		return false
	if coop_sim_host:
		return true
	# Online DLS zonder sessie: deze arena is de enige sim.
	return not GameState.coop_in_session()


func _rest_fill_seat(row: Dictionary) -> void:
	var hid := CoopRevive.hero_of(row)
	var h := member(hid)
	var max_hp := maxi(1, int(row.get("max_hp", 1)))
	if not h.is_empty():
		max_hp = maxi(max_hp, int(h.get("max_hp", max_hp)))
		h["hp"] = max_hp
	row["max_hp"] = max_hp
	row["hp"] = max_hp
	var max_mp := -1
	if not h.is_empty() and (h.has("mp") or h.has("max_mp")):
		max_mp = int(h.get("max_mp", 0))
		h["mp"] = max_mp
	var slot := int(row.get("slot", -1))
	if seat_controller != null and slot >= 0 and slot < Protocol.MAX_PLAYERS and seat_controller.tracks(slot):
		var seat: Dictionary = seat_controller.seats[slot]
		if seat.has("mp") or seat.has("max_mp"):
			var seat_max := int(seat.get("max_mp", 0))
			if max_mp >= 0:
				seat_max = max_mp
			elif not h.is_empty() and h.has("max_mp"):
				seat_max = int(h["max_mp"])
			max_mp = seat_max
			seat_controller.set_hp_mp(slot, max_hp, seat_max)
	if max_mp >= 0:
		row["mp"] = max_mp
		row["max_mp"] = max_mp


func _coop_append_ally_rows(rows: Array) -> void:
	# M6: een AI-stoel hoort op slot 0..3 met controller "ai" (CoopSeat).
	# Deze tak is de bestaande SomAlly, testbaar met allies_enabled, tot M6 hem op een roster-slot zet.
	var n := 0
	for ally in allies:
		if not is_instance_valid(ally):
			continue
		# AI-stoel staat al op slot 0..3. Niet nog een rij op MAX_PLAYERS+n.
		if ally.seat_ai:
			continue
		var hid := str(ally.hero_id)
		var stored: Dictionary = ally.coop_row if ally.get("coop_row") is Dictionary else {}
		if stored.is_empty():
			stored = CoopSeat.make(Protocol.MAX_PLAYERS + n, hid, CoopSeat.CONTROLLER_ALLY)
			ally.coop_row = stored
		stored["slot"] = Protocol.MAX_PLAYERS + n
		stored["active"] = true
		stored["participate"] = true
		stored["hero_id"] = hid
		stored["character_id"] = hid
		stored["base_hero"] = hid
		stored["x"] = int(ally.position.x)
		stored["y"] = int(ally.position.y)
		var h := member(hid)
		if not h.is_empty():
			stored["max_hp"] = maxi(1, int(h.get("max_hp", 1)))
			if bool(stored.get("down", false)) and int(h.get("hp", 0)) > 0:
				stored["hp"] = int(h["hp"])
			elif not bool(stored.get("down", false)):
				stored["hp"] = int(h.get("hp", 0))
		rows.append(stored)
		n += 1


func _coop_revive_host_tick() -> void:
	if not coop_mode or not coop_sim_host or coop_wiped:
		return
	_coop_tick += 1
	_coop_sync_down_rows()
	var rows := coop_down_rows()
	var all_down := CoopRevive.step(rows, coop_wiped)
	for row in rows:
		if int(row.get("slot", 99)) >= Protocol.MAX_PLAYERS:
			var h := member(str(row.get("hero_id", "")))
			if not h.is_empty():
				h["hp"] = int(row.get("hp", 0))
			continue
		var hid := str(row.get("hero_id", ""))
		var h2 := member(hid)
		if not h2.is_empty():
			h2["hp"] = int(row.get("hp", 0))
		_coop_show_ko(int(row.get("slot", -1)), hid, bool(row.get("down", false)))
	_coop_stamp_flags()
	_coop_update_ring(rows)
	for row in rows:
		var slot := int(row.get("slot", -1))
		if slot >= 0 and slot < Protocol.MAX_PLAYERS:
			_coop_park_revives(slot, row)
	if all_down:
		_coop_finish_wipe_check()


func _coop_stamp_flags() -> void:
	for slot in _coop_down.keys():
		var row: Dictionary = _coop_down[slot]
		var low := Protocol.FLAG_RING_OPEN if ring != null and ring.is_open and int(slot) == coop_local_slot else 0
		row["flags"] = low
	var rows := coop_down_rows()
	CoopRevive.write_flags(rows)


func _coop_update_ring(rows: Array) -> void:
	var best := 0
	var pos := Vector2.ZERO
	for row in rows:
		if not bool(row.get("down", false)):
			continue
		var pct := CoopRevive.flag_progress(int(row.get("flags", 0)))
		if pct >= best:
			best = pct
			pos = Vector2(float(row.get("x", 0)), float(row.get("y", 0)))
	_coop_show_revive_ring(pos, best)


func _coop_finish_wipe_check() -> void:
	if coop_wiped:
		return
	if not CoopRevive.everyone_down(coop_down_rows()):
		return
	coop_wiped = true
	coop_wipe_tick = _coop_tick
	coop_run_result.emit(CoopRevive.RESULT_WIPE)


func _coop_input_blocked(slot: int) -> bool:
	if not _coop_down.has(slot):
		return false
	var row: Dictionary = _coop_down[slot]
	if not bool(row.get("hp_ready", false)):
		return false
	return bool(row.get("down", false)) or int(row.get("hp", 1)) <= 0


func _coop_show_ko(slot: int, hero_id: String, on: bool) -> void:
	var body := _coop_body(slot)
	if body == null:
		return
	if _pd_set_down(body, slot, on):
		return
	SomFx.set_ko(body, pose_tex(hero_id, "ko"), on)


func _coop_clear_down_hero(id: String) -> void:
	if not coop_mode:
		return
	_coop_sync_down_rows()
	var slot := _slot_for_hero(id)
	if slot == Protocol.NO_SLOT or not _coop_down.has(slot):
		return
	var row: Dictionary = _coop_down[slot]
	var h := member(id)
	if not h.is_empty():
		row["hp"] = int(h.get("hp", 0))
		row["max_hp"] = maxi(1, int(h.get("max_hp", 1)))
	if int(row.get("hp", 0)) <= 0 or not bool(row.get("down", false)):
		return
	if not CoopRevive._spend_revive(row):
		row["hp"] = 0
		if not h.is_empty():
			h["hp"] = 0
		CoopRevive.enter_down(row)
		_coop_park_revives(slot, row)
		_coop_show_ko(slot, id, true)
		return
	_coop_park_revives(slot, row)
	CoopRevive.clear_down(row)
	_coop_show_ko(slot, id, false)
	_coop_show_revive_ring(Vector2.ZERO, 0)


func _coop_apply_guest_down(slot: int, hero_id: String, body: Node2D, flags: int) -> void:
	var is_down := CoopRevive.flag_is_down(flags)
	if not _pd_set_down(body, slot, is_down, flags):
		SomFx.set_ko(body, pose_tex(hero_id, "ko"), is_down)
	if not _coop_down.has(slot):
		_coop_make_down_row(slot, hero_id, CoopSeat.CONTROLLER_HUMAN)
	var row: Dictionary = _coop_down[slot]
	row["down"] = is_down
	row["flags"] = flags
	row["x"] = int(body.position.x)
	row["y"] = int(body.position.y)
	_coop_park_revives(slot, row)


func _coop_guest_ring() -> void:
	var best := 0
	var pos := Vector2.ZERO
	for slot in _coop_down.keys():
		var row: Dictionary = _coop_down[slot]
		if not bool(row.get("down", false)):
			continue
		var pct := CoopRevive.flag_progress(int(row.get("flags", 0)))
		if pct >= best:
			best = pct
			pos = Vector2(float(row.get("x", 0)), float(row.get("y", 0)))
	_coop_show_revive_ring(pos, best)


func _ensure_coop_ring() -> void:
	if coop_ring != null and is_instance_valid(coop_ring):
		return
	if ReviveRingScript == null or not ReviveRingScript.can_instantiate():
		return
	var made: Variant = ReviveRingScript.new()
	if not (made is CanvasLayer):
		return
	coop_ring = made as CanvasLayer
	add_child(coop_ring)


func _coop_show_revive_ring(pos: Vector2, pct: int) -> void:
	_ensure_coop_ring()
	if coop_ring == null or not is_instance_valid(coop_ring):
		return
	if coop_ring.has_method("show_channel"):
		coop_ring.call("show_channel", pos, pct)


## Held KO: bondgenoot blijft liggen (som_ally.gd); bestuurde held -> wissel naar de volgende levende.
## Niemand meer over = game over.
func _feel_local_hero(id: String) -> bool:
	if coop_mode and not coop_sim_host and coop_local_slot >= 0:
		return str(_coop_slots.get(coop_local_slot, "")) == id
	return id == active_id


func _member_ko(id: String) -> void:
	_page_clear_hero(id)
	if shake != null and _feel_local_hero(id):
		shake.stop()
	combat_roots.clear_member(id)
	combat_stamina.clear_member(id)
	_say(SomData.TXT_KO % str(member(id).get("name", id)))
	member_down.emit(id)
	if GameState.alive_heroes().is_empty():
		_party_down()
		return
	if id == active_id:
		switch_hero()


## Iedereen KO: zelfde afloop als een verloren gevecht (checkpoint/respawn via GameState.end_battle).
func _party_down() -> void:
	_clear_transient_combat()
	down = true
	player.input_locked = true
	SomFx.set_ko(player, pose_tex(active_id, "ko"), true)
	_say(SomData.TXT_FALLEN % "The party")
	player_defeated.emit()
	if arena_mode:
		return
	await get_tree().create_timer(1.2).timeout
	GameState.in_battle = true
	GameState.pending_boss = false
	GameState.has_return_point = true
	GameState.return_map = GameState.current_map
	GameState.end_battle("lose")


# ---------------------------------------------------------------- ringmenu
func open_ring() -> void:
	# BESLUIT Dennis 09:13 (zoals doorgegeven door RPG FORGE): in MP is de Ring verborgen;
	# de 3 snelknoppen vervangen hem. Solo ongewijzigd.
	if coop_mode:
		return
	if ring == null or ring.is_open:
		return
	ring.open()
	ring_opened.emit()


## Door SomRing aangeroepen bij sluiten (keuze = {} als er niets gekozen is).
func on_ring_closed(choice: Dictionary) -> void:
	ring_closed.emit()
	if not choice.is_empty():
		queued = choice
		_queue_t = SomData.RING_CAST_DELAY


## Doel van een item: opstaan-item -> eerste KO-held; anders de bestuurde held als die gewond is,
## anders het levende partylid met het laagste HP-deel.
func item_target(id: String) -> Dictionary:
	if float(GameData.ITEMS.get(id, {}).get("revive", 0.0)) > 0.0:
		for h in GameState.party:
			if int(h["hp"]) <= 0:
				return h
		return hero()
	var h := hero()
	if int(h["hp"]) < int(h["max_hp"]) and int(h["hp"]) > 0:
		return h
	var low := lowest_member(1.0)
	return low if not low.is_empty() else h


## Voert een keuze uit het ringmenu uit. Geeft de melding terug.
func resolve(q: Dictionary) -> String:
	var text := ""
	if str(q.get("kind", "")) == "item":
		var target := item_target(str(q["id"]))
		var r: Dictionary = PartyActions.use_item(GameState.inventory, str(q["id"]), target)
		text = str(r.get("text", ""))
		if int(r.get("hp", 0)) > 0:
			if coop_mode:
				_coop_clear_down_hero(str(target.get("id", "")))
			var item_at := body_of(str(target.get("id", "")))
			if item_at != Vector2.INF:
				SomFx.number(room.get_node("Objects"), item_at + Vector2(0, -22), "+%d" % int(r["hp"]), Color(0.4, 1, 0.5))
			heal_glow(str(target.get("id", "")))
			_page_note_heal(active_id, int(r["hp"]))
	elif str(q.get("kind", "")) == "codex":
		var ct: Variant = q.get("target", null)
		text = codex.capture(ct if typeof(ct) == TYPE_OBJECT else null)   # ook een intussen vrijgegeven doel (boek terug)
		action_resolved.emit(text)
		return text
	elif str(q.get("kind", "")) == "skill":
		text = use_skill(str(q.get("id", "")), str(q.get("caster", "")))
	else:
		var tgt: Variant = q.get("target", null)
		var heal_t: Dictionary = member(str(tgt)) if tgt is String else {}
		var en: Node = tgt if tgt is Node else null
		text = cast_spell(str(q.get("id", "")), str(q.get("caster", "")), heal_t, en)
	_say(text)
	action_resolved.emit(text)
	return text


## Spreuk van een held (MP van de caster). damage: dichtstbijzijnde/alle vijanden bij de caster;
## heal: 'heal_target' of het levende partylid met het laagste HP-deel.
func cast_spell(spell_id: String, caster_id: String, heal_target: Dictionary, enemy_target: Node = null) -> String:
	var sp: Dictionary = GameData.SPELLS.get(spell_id, {})
	var caster := member(caster_id)
	if sp.is_empty() or caster.is_empty() or int(caster.get("hp", 0)) <= 0:
		return ""
	var cost := int(sp.get("mp", 0))
	if int(caster.get("mp", 0)) < cost:
		return SomData.TXT_NO_MP
	var kind := str(sp.get("type", ""))
	var lvl := int(caster.get("level", 1))
	var from := body_of(caster_id)
	# MP: caster zonder lichaam — geen spreuk vanaf de lokale speler-positie.
	if from == Vector2.INF:
		return ""
	if kind == "damage":
		var targets: Array = []
		if str(sp.get("target", "")) == "all_enemies":
			for m in enemies.keys():
				if is_instance_valid(m) and center_of(m).distance_to(from) <= 10.0 * 16.0:
					targets.append(m)
		elif enemy_target != null and is_instance_valid(enemy_target) and enemies.has(enemy_target):
			targets.append(enemy_target)
		elif target_lock and target_lock.locked_enemy() != null:
			targets.append(target_lock.locked_enemy())
		else:
			var best := nearest_enemy(from, 10.0 * 16.0)
			if best:
				targets.append(best)
		if targets.is_empty():
			return SomData.TXT_NO_TARGET
		if targets[0] is Node:
			_aim_caster_at(caster_id, targets[0])
		caster["mp"] = int(caster["mp"]) - cost
		_cast_then(caster_id, spell_id, func() -> void:
			for m in targets:
				if not is_instance_valid(m) or not enemies.has(m):
					continue
				var amt := DamageCalc.spell_base(
						{"s": caster, "is_hero": true, "buffs": []}, sp, {"s": enemies[m]["data"]})
				last_attacker = caster_id
				spell_effect(spell_id, feet_of_enemy(m))
				SomFx.oneshot(room.get_node("Objects"), SomData.FX_SPELL_IMPACT, feet_of_enemy(m), "SomSpellImpact", Color(1, 0.6, 0.2))
				_pending_impact_element = SomGameFeelData.impact_element_for_spell(spell_id)
				_pending_chain_step = -2
				damage_enemy(m, maxi(1, roundi(amt * rng.randf_range(0.9, 1.1))), Vector2i.ZERO, true, 1, 0,
						Color(1, 1, 1), 1.0, SomStaggerData.KIND_SPELL))
		return "%s casts %s!" % [caster.get("name", ""), sp.get("name", spell_id)]
	if kind == "heal":
		var t := heal_target
		if t.is_empty():
			t = lowest_member(1.0)
		if t.is_empty():
			t = caster
		caster["mp"] = int(caster["mp"]) - cost
		var amt := roundi(DamageCalc.spell_base({"s": caster, "is_hero": true, "buffs": []}, sp, {}))
		var expect := mini(amt, int(t["max_hp"]) - int(t["hp"]))
		var tid := str(t.get("id", ""))
		_cast_then(caster_id, spell_id, func() -> void:
			if int(t.get("hp", 0)) <= 0:
				return             # intussen KO: genezen wekt niet
			var got := PartyActions.restore(t, amt, 0)
			_page_note_heal(caster_id, int(got.x))
			var n := node_of(tid)
			# MP: geen lichaam → geen FX op player.position. Solo/Classic/LAN: bestaande terugval.
			if n == null and coop_mode and mp_seats_live():
				return
			spell_effect(spell_id, n.position if n else player.position)
			var heal_at := body_of(tid)
			if heal_at != Vector2.INF:
				SomFx.number(room.get_node("Objects"), heal_at + Vector2(0, -22), "+%d" % got.x, Color(0.4, 1, 0.5))
			heal_glow(tid))
		return "%s casts %s! %s recovers %d HP." % [caster.get("name", ""), sp.get("name", spell_id), t.get("name", ""), expect]
	return SomData.TXT_MISS_BUFF % str(sp.get("name", spell_id))


## Genees-glans (fx_heal_glow, anker (8,16)) op de voeten van een held.
func heal_glow(id: String) -> void:
	var n := node_of(id)
	# MP: geen lichaam → geen glow op de lokale speler-positie. Solo/Classic/LAN: bestaande terugval.
	if n == null and coop_mode and mp_seats_live():
		return
	var feet: Vector2 = n.position if n else player.position
	SomFx.oneshot(room.get_node("Objects"), SomData.FX_HEAL_GLOW, feet, "SomHealGlow", Color(0.4, 1, 0.5))


## Voeten (onderrand) van een vijand: onderkant van zijn onderste tegel.
func feet_of_enemy(m: Node) -> Vector2:
	return m.position + Vector2(0, 8)


func _cast_pose(id: String) -> void:
	var t := pose_tex(id, "cast")
	if t and node_of(id):
		SomFx.cast_anim(node_of(id), t)


## Cast-animatie van de caster; 'apply' draait op het vrijgavemoment, daarna spell_released.
## Eerst de kaart-cast (SomData.MAP_CAST, 24x32, loslaten op frame 2), anders cast6 (48x48, frame 4),
## zonder sheet of zonder node: meteen.
func _cast_then(caster_id: String, spell_id: String, apply: Callable) -> void:
	var n := node_of(caster_id)
	var done := func() -> void:
		apply.call()
		spell_released.emit(spell_id, caster_id)
	var circle := SomFx.tex(str(SomData.CAST_CIRCLE.get(caster_id, "")))
	match cast_kind(caster_id):
		"map":
			var mc_tex: Dictionary = map_cast_texs.get(caster_id, {})
			var sheet: Texture2D = mc_tex.get("sheet", null) as Texture2D
			var fx_tex: Texture2D = mc_tex.get("fx", null) as Texture2D
			var anim0: Node = _drive(SomFx.map_cast_anim(n, sheet, fx_tex, circle))
			anim0.hit.connect(done, CONNECT_ONE_SHOT)
		"cast6":
			var anim: Node = _drive(SomFx.cast6_anim(n, pose_tex(caster_id, "cast"), circle))
			anim.hit.connect(done, CONNECT_ONE_SHOT)
		_:
			done.call()


## Welke cast-animatie krijgt deze held? "map" (SomData.MAP_CAST, 24x32), anders "cast6" (48x48-sheet van
## 6 kolommen), anders "direct" (geen passende sheet of geen node: de spreuk komt meteen vrij).
func cast_kind(caster_id: String) -> String:
	if node_of(caster_id) == null:
		return "direct"
	if not map_cast_uit.has(caster_id) and map_cast_texs.has(caster_id):
		return "map"
	var t := pose_tex(caster_id, "cast")
	if t and t.get_width() == int(SomData.CAST6["frames"]) * int(SomData.CAST6["frame"][0]):
		return "cast6"
	return "direct"


## Spreuk-effect (SomData.SPELL_FX) onderkant-midden op 'feet'. Geeft false zonder art.
func spell_effect(spell_id: String, feet: Vector2) -> bool:
	var d := SomFx.spell_fx_def(spell_id, GameData.SPELLS.get(spell_id, {}))
	if d.is_empty():
		return false
	SomFx.oneshot(room.get_node("Objects"), d, feet, "SomSpell_" + str(d["key"]), Color.WHITE)
	return true


## Ringmenu-inhoud voor de bestuurde held: items die in het veld werken, en zijn eigen spreuken.
func ring_entries() -> Dictionary:
	var items: Array = []
	for id in GameState.inventory.keys():
		var sid := str(id)
		if GameState.item_count(sid) > 0 and GameData.ITEMS.has(sid) and PartyActions.item_block_reason(sid) == "" \
				and not bool(GameData.ITEMS[sid].get("warp", false)):
			items.append({"kind": "item", "id": sid, "label": "%s x%d" % [PartyActions.item_name(sid), GameState.item_count(sid)],
					"name": PartyActions.item_name(sid), "count": GameState.item_count(sid)})
	var skills: Array = []
	for sk in SomData.SKILLS.get(active_id, []):
		skills.append({"kind": "skill", "id": str(sk["id"]), "caster": active_id, "label": str(sk["name"]), "name": str(sk["name"])})
	var magic: Array = []
	var h := hero()
	for s in h.get("spells", []):
		var sp: Dictionary = GameData.SPELLS.get(str(s), {})
		if sp.is_empty():
			continue
		magic.append({"kind": "spell", "id": str(s), "caster": active_id,
				"label": "%s %d" % [str(sp.get("name", s)), int(sp.get("mp", 0))], "name": str(sp.get("name", s))})
	# Codex-boek (zoals de Codex-opdracht in Classic): vangen met een Leeg Boek, daarna een doel kiezen
	# Zoals andere verbruiksitems: bij 0 Lege Boeken geen ingang (geen 'x0' in de ring). De CODEX-knop blijft
	# zichtbaar zolang er pagina's zijn en meldt dan "No Blank Book left.".
	var books := GameState.item_count(SomCodex.CodexData.BOOK_ITEM)
	if SomCodex.shown() and books > 0:
		items.append({"kind": "codex", "id": "codex", "label": SomData.TXT_CODEX_ENTRY % books,
				"name": SomData.TXT_CODEX, "count": books})
	return {"items": items, "skills": skills, "magic": magic}


## Doelen voor het Codex-boek: vijanden (ook een baas, die dan weigert) binnen SPELL_RANGE, dichtstbij eerst,
## met de Classic-hint ("35%", "too strong", "won't fit", "Codex full").
func codex_targets() -> Array:
	var from := body()
	var list: Array = []
	for m in enemies.keys():
		if is_instance_valid(m) and center_of(m).distance_to(from) <= SomData.SPELL_RANGE:
			list.append(m)
	for m in room.monsters:
		if is_instance_valid(m) and bool(m.get("boss")) and not list.has(m) and center_of(m).distance_to(from) <= SomData.SPELL_RANGE:
			list.append(m)
	list.sort_custom(func(x, y): return center_of(x).distance_to(from) < center_of(y).distance_to(from))
	var out: Array = []
	for m in list:
		var nm: String = codex._name(m)
		out.append({"kind": "target", "id": str(m.monster_id), "target": m, "label": "%s %s" % [nm, codex.hint(m)], "name": nm})
	return out


## Spreuk met één doel (vijand of partylid) -> in de ring eerst een doel kiezen.
func needs_target(spell_id: String) -> bool:
	return str(GameData.SPELLS.get(spell_id, {}).get("target", "")) in ["enemy", "ally"]


## Doelen voor de doelkeuze: vijanden binnen SPELL_RANGE van de caster (dichtstbij eerst) of levende partyleden.
func spell_targets(spell_id: String, caster_id: String) -> Array:
	var sp: Dictionary = GameData.SPELLS.get(spell_id, {})
	var out: Array = []
	var from := body_of(caster_id)
	# MP: caster zonder lichaam — geen doelen (ally of vijand) vanaf de lokale speler-positie (zelfde poort als cast_spell).
	if from == Vector2.INF:
		return []
	if str(sp.get("target", "")) == "ally":
		for h in GameState.alive_heroes():
			var tid := str(h["id"])
			# MP: stoel zonder lichaam (body_of == INF) is geen genees-doel. Solo/Classic/LAN: body_of is nooit INF.
			if body_of(tid) == Vector2.INF:
				continue
			out.append({"kind": "target", "id": tid, "target": tid,
					"label": "%s %d/%d" % [h["name"], int(h["hp"]), int(h["max_hp"])], "name": str(h["name"])})
		return out
	var list: Array = []
	for m in enemies.keys():
		if is_instance_valid(m) and center_of(m).distance_to(from) <= SomData.SPELL_RANGE:
			list.append(m)
	list.sort_custom(func(x, y): return center_of(x).distance_to(from) < center_of(y).distance_to(from))
	for m in list:
		var e: Dictionary = enemies[m]
		out.append({"kind": "target", "id": str(m.monster_id), "target": m,
				"label": "%s %d" % [str(e["data"].get("name", m.enemy_id)), int(e["hp"])], "name": str(e["data"].get("name", m.enemy_id))})
	return out


## Skill uit de skill-ring (SomData.SKILLS): vraagt een volle wapenmeter en zet hem op 0.
## radius > 0 = rondom (alle vijanden binnen radius), anders een slag recht vooruit met 'mult'.
func use_skill(skill_id: String, hero_id: String) -> String:
	var sk := {}
	for s in SomData.SKILLS.get(hero_id, []):
		if str(s["id"]) == skill_id:
			sk = s
	if sk.is_empty() or not is_alive(hero_id) or hero_id != active_id:
		return ""
	if charge < 1.0:
		return SomData.TXT_NOT_READY
	charge = 0.0
	var mult := float(sk.get("mult", 1.0))
	var radius := float(sk.get("radius", 0.0))
	if radius <= 0.0:
		_swing(hero_id, player, mult)
	else:
		SomFx.spark(room.get_node("Objects"), body_of(hero_id))
		var atk := float(GameState.effective_stat(member(hero_id), "atk"))
		for m in enemies.keys():
			if is_instance_valid(m) and center_of(m).distance_to(body_of(hero_id)) <= radius:
				last_attacker = hero_id
				var e: Dictionary = enemies[m]
				var away := center_of(m) - body_of(hero_id)
				damage_enemy(m, physical_damage(atk, float(e["def"]), mult, rng),
						Vector2i(signi(roundi(away.x)), 0) if absf(away.x) >= absf(away.y) else Vector2i(0, signi(roundi(away.y))))
	return "%s uses %s!" % [member(hero_id).get("name", ""), sk["name"]]


func _say(text: String) -> void:
	last_text = text
	if hud:
		hud.toast(text)


const CoopAvatar := preload("res://scripts/coop/coop_avatar.gd")
const SeatCtrl := preload("res://scripts/coop/seat_controller.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const TelegraphSnapshot := preload("res://scripts/net/telegraph_snapshot.gd")
const CoopRevive := preload("res://scripts/coop/coop_revive.gd")
const ReviveRingScript: GDScript = preload("res://scripts/coop/coop_revive_ring.gd")
const CoopSeat := preload("res://scripts/coop/coop_seat.gd")


func setup_coop(session: Node, roster: Array, local_slot: int) -> void:
	coop_mode = true
	coop_host_driven = false
	_mp_cast_seen.clear()
	coop_local_slot = local_slot
	if session != null and "is_host" in session:
		coop_sim_host = bool(session.is_host)
	else:
		coop_sim_host = GameState.coop_is_host() and local_slot == Protocol.HOST_SLOT
	coop_ring_no_pause = true
	allies_enabled = false
	_remove_solo_party_bodies()
	_coop_slots.clear()
	_coop_lock_idx.clear()
	_coop_attack_cd.clear()
	_coop_swing_lock.clear()
	_mp_fx_defer.clear()
	_free_ai_bodies()
	seat_controller = null
	_rebuild_enemy_order()
	_clear_coop_avatars()
	if _roster_opts_seats(roster):
		_install_seats(session, roster)
	coop_sync_roster(roster)
	_sync_seat_visuals()
	if session != null and seat_controller != null and session.has_method("bind_seats"):
		session.bind_seats(seat_controller)
	if room != null and "monsters" in room:
		_page_adopt_bosses()
	_ensure_coop_ring()
	_coop_sync_down_rows()
	# Een online klim bewaart de teller op OnlineDlsRun. begin_run hier zou hem per verdieping wissen.
	if coop_sim_host and not OnlineDlsRun.active:
		_coop_begin_revive_run()
	apply_online_easy_entry()
	if not coop_sim_host:
		player.set_analog(func() -> Vector2: return Vector2.ZERO, SomData.MOVE_SPEED)
	mp_ensure_quick_skills()
	if mp_seats_live():
		_mp_fx_preload()          # 5b-2 review: skill-FX-sheets cachen vóór de eerste cast


func _roster_opts_seats(roster: Array) -> bool:
	for row in roster:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		if (row as Dictionary).has("uid") or (row as Dictionary).has("controller"):
			return true
	return false


func _roster_room(roster: Array) -> String:
	for row in roster:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var code := str((row as Dictionary).get("room_code", ""))
		if code != "":
			return code
	return ""


func _install_seats(session: Node, roster: Array) -> void:
	var sc := SeatCtrl.new()
	sc.configure(_roster_room(roster), coop_sim_host, coop_local_slot)
	if mp_seats_live():
		sc.mp_heroes = GameState.mp.seats
	if session != null and "room_code" in session and str(session.room_code) != "":
		sc.room_code = str(session.room_code)
	sc.assign(roster)
	if not sc.controller_changed.is_connected(_on_seat_controller_changed):
		sc.controller_changed.connect(_on_seat_controller_changed)
	if player != null:
		var face := Vector2(player.facing) if "facing" in player else Vector2(0, 1)
		for slot in sc.occupied_slots():
			if sc.controller_of(slot) == SeatCtrl.CTRL_LOCAL:
				sc.remember_pos(slot, player.position)
			elif not _row_has_pos(roster, slot):
				sc.remember_pos(slot, SeatCtrl.formation_around(player.position, face, slot))
	seat_controller = sc
	for slot in sc.occupied_slots():
		_coop_slots[slot] = sc.hero_of(slot)
		if sc.controller_of(slot) == SeatCtrl.CTRL_AI and coop_sim_host:
			_spawn_seat_ally(slot, sc.hero_of(slot), sc.pos_of(slot))
		elif slot == coop_local_slot:
			active_id = sc.hero_of(slot)
			_apply_player_sheet()


func _row_has_pos(roster: Array, slot: int) -> bool:
	for row in roster:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		if int((row as Dictionary).get("slot", -2)) != slot:
			continue
		return (row as Dictionary).has("x") and (row as Dictionary).has("y")
	return false


func _seat_hold(slot: int) -> bool:
	return seat_controller != null and seat_controller.holds(slot)


func _seat_is_ai(slot: int) -> bool:
	return seat_controller != null and seat_controller.controller_of(slot) == SeatCtrl.CTRL_AI


func _ai_body_locked(slot: int) -> bool:
	return _ai_bodies.has(slot) and is_instance_valid(_ai_bodies[slot])


func _seat_spawn_pos(slot: int) -> Vector2:
	if seat_controller != null:
		return seat_controller.pos_of(slot)
	if player != null:
		return player.position
	return Vector2.ZERO


func _spawn_seat_ally(slot: int, hero_id: String, pos: Vector2) -> void:
	if room == null:
		return
	var objects: Node = room.get_node_or_null("Objects")
	if objects == null:
		return
	_laad_held_cast(hero_id)
	var ally: CharacterBody2D = SomAlly.new()
	ally.name = "SeatAlly_%d" % slot
	objects.add_child(ally)
	ally.setup(self, hero_id, slot)
	ally.position = pos
	ally.seat_slot = slot
	ally.apply_ai_placeholder_look()
	allies.append(ally)
	_ai_bodies[slot] = ally
	_pd_register(slot, hero_id, PackedByteArray())
	if seat_controller != null:
		seat_controller.remember_pos(slot, pos)


func _free_ai_body(slot: int) -> void:
	if not _ai_bodies.has(slot):
		return
	var n: Node = _ai_bodies[slot]
	_ai_bodies.erase(slot)
	allies.erase(n)
	if is_instance_valid(n):
		if n is SomAlly:
			(n as SomAlly).set_paperdoll(null)
		n.queue_free()


func _free_ai_bodies() -> void:
	for slot in _ai_bodies.keys():
		_free_ai_body(int(slot))
	_ai_bodies.clear()


func _sync_seat_visuals() -> void:
	if seat_controller == null:
		return
	for slot in seat_controller.occupied_slots():
		_coop_slots[slot] = seat_controller.hero_of(slot)
		if slot == coop_local_slot:
			continue
		if coop_sim_host and seat_controller.controller_of(slot) == SeatCtrl.CTRL_AI:
			if not _ai_body_locked(slot):
				_spawn_seat_ally(slot, seat_controller.hero_of(slot), seat_controller.pos_of(slot))
			continue
		if _ai_body_locked(slot):
			continue
		_ensure_coop_avatar(slot, seat_controller.hero_of(slot))
		_tint_ai_avatar(slot)
		_pd_register(slot, seat_controller.hero_of(slot), PackedByteArray())


func _tint_ai_avatar(slot: int) -> void:
	if not _seat_is_ai(slot) or not _coop_avatars.has(slot):
		return
	var av: CoopAvatar = _coop_avatars[slot] as CoopAvatar
	if av != null and av.pd != null:
		av.pd.ai_seat = true
		# TEMPORARY ASSUMPTION (fase 9b, P9 vraag 2): AI-herkenning niet ontworpen; tint alleen met AI_KEEP_TINT.
		if av.pd.ready and av.sprite != null and av.sprite.texture == av.pd.walk and not MpPaperdollSeatC.AI_KEEP_TINT:
			return
	if av != null and av.sprite != null:
		av.sprite.modulate = SeatCtrl.AI_TINT


## Gast valt weg: stoel wordt AI op deze tick, zelfde HP/MP/positie.
func coop_guest_lost(slot: int, reason: String) -> bool:
	if seat_controller == null or not seat_controller.can_take_over(slot):
		return false
	var body := _coop_body(slot)
	var pos: Vector2 = seat_controller.pos_of(slot)
	if body != null:
		pos = body.position
	_pull_seat_vitals(slot)
	seat_controller.remember_pos(slot, pos)
	if not seat_controller.guest_lost(slot, reason):
		return false
	if coop_sim_host:
		_ensure_ai_body_at(slot, pos)
	return true


func _pull_seat_vitals(slot: int) -> void:
	if seat_controller == null:
		return
	var hid: String = str(seat_controller.hero_of(slot))
	var h := member(hid)
	if h.is_empty():
		return
	var max_hp := maxi(1, int(h.get("max_hp", seat_controller.max_hp_of(slot))))
	var max_mp := int(h.get("max_mp", seat_controller.mp_of(slot)))
	seat_controller.sync_vitals(
		slot,
		int(h.get("hp", seat_controller.hp_of(slot))),
		int(h.get("mp", seat_controller.mp_of(slot))),
		max_hp,
		max_mp,
	)


## member() is de bron. Snapshot en AI lezen daarna dezelfde stoelkopie.
func _refresh_tracked_vitals() -> void:
	if seat_controller == null:
		return
	for slot in seat_controller.occupied_slots():
		_pull_seat_vitals(int(slot))


## Rejoin of claim: AI-lichaam weg, menselijke avatar terug op dezelfde plek.
func _on_seat_controller_changed(slot: int, controller: String) -> void:
	if seat_controller == null or not coop_sim_host:
		return
	if controller == SeatCtrl.CTRL_AI or not _ai_body_locked(slot):
		return
	var pos: Vector2 = (_ai_bodies[slot] as Node2D).position
	var hero := str(seat_controller.hero_of(slot))
	_free_ai_body(slot)
	if slot == coop_local_slot:
		if player != null:
			player.position = pos
		seat_controller.remember_pos(slot, pos)
		return
	_ensure_coop_avatar(slot, hero)
	var av: Node2D = _coop_avatars.get(slot) as Node2D
	if av != null and is_instance_valid(av):
		av.position = pos
	seat_controller.remember_pos(slot, pos)


func _ensure_ai_body_at(slot: int, pos: Vector2) -> void:
	if seat_controller == null:
		return
	if _ai_body_locked(slot):
		var ally: Node2D = _ai_bodies[slot] as Node2D
		ally.position = pos
		if ally.has_method("apply_ai_placeholder_look"):
			ally.apply_ai_placeholder_look()
		seat_controller.remember_pos(slot, pos)
	else:
		_spawn_seat_ally(slot, seat_controller.hero_of(slot), pos)
	if _coop_avatars.has(slot):
		var av: Node = _coop_avatars[slot]
		_coop_avatars.erase(slot)
		if is_instance_valid(av):
			av.queue_free()


func nearest_living_player_pos(from: Vector2) -> Vector2:
	var fallback := player.position if player != null else from
	if seat_controller == null:
		return fallback
	var best := fallback
	var best_d := INF
	var found := false
	for slot in seat_controller.human_slots():
		if seat_controller.hp_of(slot) <= 0:
			continue
		var body := _human_body(slot)
		if body == null:
			continue
		var d := from.distance_to(body.position)
		if d < best_d:
			best_d = d
			best = body.position
			found = true
	if found:
		return best
	# MP AI-stoelen: geen levende mens meer -> anker op de dichtstbijzijnde levende AI-stoel,
	# anders blijven AI-stoelen > 72 px van het gevallen speler-lichaam zonder vijand.
	# Solo komt hier nooit (seat_controller == null geeft hierboven al fallback).
	return _nearest_living_ai_pos(from, fallback)


## Geen levende mens: anker = dichtstbijzijnde levende AI-stoel met lichaam (anders fallback).
func _nearest_living_ai_pos(from: Vector2, fallback: Vector2) -> Vector2:
	var best := fallback
	var best_d := INF
	for slot in seat_controller.ai_slots():
		if seat_controller.hp_of(slot) <= 0 or not _ai_body_locked(slot):
			continue
		var d := from.distance_to((_ai_bodies[slot] as Node2D).position)
		if d < best_d:
			best_d = d
			best = (_ai_bodies[slot] as Node2D).position
	return best


func _human_body(slot: int) -> Node2D:
	if slot == coop_local_slot and player != null:
		return player
	if _coop_avatars.has(slot) and is_instance_valid(_coop_avatars[slot]):
		return _coop_avatars[slot] as Node2D
	if _ai_body_locked(slot) and seat_controller != null and seat_controller.controller_of(slot) != SeatCtrl.CTRL_AI:
		return _ai_bodies[slot] as Node2D
	return null


func coop_hud_name(hero_id: String) -> String:
	if seat_controller == null:
		return ""
	for slot in seat_controller.ai_slots():
		if seat_controller.hero_of(slot) == hero_id:
			return seat_controller.hud_name(slot)
	return ""


func coop_hud_rows() -> Array:
	if seat_controller == null:
		return []
	var rows: Array = seat_controller.hud_rows()
	if mp_seats_live():
		for row in rows:
			row["meter"] = mp_meter_ratio(int(row.get("slot", 0)))      # 5b-2 D-3 B1
	return rows


## 5b-2 D-3 B1: wapenmeter 0..1 voor de HUD (host: eigen telling; gast: laatste snapshot-waarde).
func mp_meter_ratio(slot: int) -> float:
	if not mp_seats_live():
		return 0.0
	return clampf(float(_mp_st(slot)["meter_ticks"]) / float(MpSkillRulesC.METER_FULL_TICKS), 0.0, 1.0)


## 5b-2: per stoel meter + spreuk-CD voor de snapshot-staart (alleen MP-host; anders leeg = geen bytes).
func _mp_wire_seats() -> Array:
	var out: Array = []
	if not mp_seats_live() or not coop_sim_host:
		return out
	var keys: Array = _coop_slots.keys()
	keys.sort()
	for k in keys:
		var st := _mp_st(int(k))
		var row := {"slot": int(k), "meter": int(st["meter_ticks"]), "spell_cd": int(st["spell_cd"])}
		if not _pd_seats.is_empty():
			row["anim"] = _pd_anim_row(int(k))     # MP fase 9c: gaat als aparte anim-staart over de draad (NetCodec)
		out.append(row)
	return out


## 5b-2 A2: is deze skill nu bruikbaar volgens de (snapshot-)staat? Alleen voor dimmen; de host beslist.
func mp_skill_ready(slot: int, skill_id: String) -> bool:
	var hero := _mp_hero(slot)
	if hero.is_empty() or int(hero.get("hp", 0)) <= 0:
		return false
	var sk := MpSkillRulesC.skill(MpSkillRulesC.class_of(hero), skill_id)
	if sk.is_empty():
		return false
	var st := _mp_st(slot)
	if MpSkillRulesC.is_spell(sk):
		return int(st["spell_cd"]) <= 0
	return int(st["meter_ticks"]) >= MpSkillRulesC.METER_FULL_TICKS


## BESLUIT Dennis 09:13 (zoals doorgegeven door RPG FORGE): Ring-knop en Ring-invoer uit in MP.
func mp_hides_ring() -> bool:
	return coop_mode


## 5b-2 A2: snelknoppen naast Aanval (alleen MP; solo maakt deze node nooit aan).
var mp_quick: Control = null
## 5b-2 review: HUD-snelknoppen verversen op dit signaal (snapshot / CD-meter-flank), niet elke _process.
signal mp_quick_dirty
var _mp_quick_sig_seen := ""
## Skill-FX-sheets, voorgeladen bij setup_coop (id -> Texture2D / null).
var _mp_fx_tex: Dictionary = {}


func _mp_quick_sig() -> String:
	if not mp_seats_live() or coop_local_slot < 0:
		return ""
	var parts: PackedStringArray = []
	var hero := _mp_hero(coop_local_slot)
	for sk in MpClassData.skills(MpSkillRulesC.class_of(hero)):
		var id := str(sk.get("id", ""))
		parts.append("%s:%d" % [id, 1 if mp_skill_ready(coop_local_slot, id) else 0])
	return ",".join(parts)


func _mp_notify_quick() -> void:
	_mp_quick_sig_seen = _mp_quick_sig()
	mp_quick_dirty.emit()


func _mp_notify_quick_if_changed() -> void:
	var sig := _mp_quick_sig()
	if sig == _mp_quick_sig_seen:
		return
	_mp_quick_sig_seen = sig
	mp_quick_dirty.emit()


## Laadt alle klasse-skill-FX in de cache (SomFx.tex + _mp_fx_tex). Geeft het aantal geldige sheets.
func _mp_fx_preload() -> int:
	var n := 0
	for c in MpClassData.CLASS_IDS:
		for sk in MpClassData.skills(c):
			var id := str(sk.get("id", ""))
			if not _mp_fx_tex.has(id):
				var path := MpClassData.fx_path(id)
				_mp_fx_tex[id] = SomFx.tex(path) if path != "" else null
			if _mp_fx_tex[id] != null:
				n += 1
	return n


func mp_fx_tex(skill_id: String) -> Texture2D:
	if not _mp_fx_tex.has(skill_id):
		var path := MpClassData.fx_path(skill_id)
		_mp_fx_tex[skill_id] = SomFx.tex(path) if path != "" else null
	return _mp_fx_tex[skill_id]


func mp_fx_cache_size() -> int:
	var n := 0
	for t in _mp_fx_tex.values():
		if t != null:
			n += 1
	return n


func mp_ensure_quick_skills() -> Control:
	if mp_quick != null and is_instance_valid(mp_quick):
		return mp_quick
	mp_quick = null
	if not coop_mode or not mp_seats_live() or hud == null:
		return null
	mp_quick = MpQuickSkillsC.new()
	mp_quick.arena = self
	var root_c: Node = hud.get("root") if "root" in hud else null
	(root_c if root_c != null else hud).add_child(mp_quick)
	return mp_quick


func _merge_ai_inputs(inputs: Array, dt: float) -> void:
	for extra in _ai_virtual_inputs(dt):
		var slot := int(extra.get("slot", -1))
		var replaced := false
		for i in inputs.size():
			if int(inputs[i].get("slot", -1)) == slot:
				inputs[i] = extra
				replaced = true
				break
		if not replaced:
			inputs.append(extra)


func _ai_virtual_inputs(dt: float) -> Array:
	var out: Array = []
	if seat_controller == null or not coop_sim_host or not seat_controller.runs_ai():
		return out
	for slot in seat_controller.ai_slots():
		if not _ai_body_locked(slot):
			continue
		var ally: SomAlly = _ai_bodies[slot]
		ally.spell_cd = float(ally.spell_cd) - dt
		ally.charge = minf(1.0, float(ally.charge) + dt / SomData.CHARGE_TIME)
		# Revive hoort niet bij de stub-prioriteit. SomAlly start het kanaal zelf.
		if ally._coop_revive_drive(dt):
			seat_controller.remember_pos(slot, ally.position)
			continue
		var senses := _ai_senses(ally, slot)
		var inp: Dictionary = ally.coop_virtual_input(senses, rng)
		if inp.is_empty():
			continue
		inp["slot"] = slot
		if mp_seats_live():
			_mp_ai_cast(slot)  # 5b-1: klasse-skills via dezelfde mp_cast als een mens
		if int(inp.get("buttons", 0)) & Codec.BTN_ATTACK:
			ally.charge = 0.0
		var intent := str(inp.get("intent", ""))
		if intent == "heal":
			_ai_try_heal(ally)
			ally.spell_cd = SomData.ALLY_SPELL_CD
		elif intent == "damage_spell":
			ally.spell_cd = SomData.ALLY_SPELL_CD
		seat_controller.remember_pos(slot, ally.position)
		out.append(inp)
	return out


func _ai_senses(ally: CharacterBody2D, slot: int) -> Dictionary:
	_refresh_tracked_vitals()
	var anchor := nearest_living_player_pos(ally.position)
	var face := Vector2(player.facing) if player != null and "facing" in player else Vector2(0, 1)
	var enemy: Node = nearest_enemy(anchor, SomData.ALLY_ENGAGE_RANGE)
	var has_enemy := enemy != null
	var enemy_pos := center_of(enemy) if has_enemy else Vector2.ZERO
	var in_reach := false
	if has_enemy:
		in_reach = ally.body().distance_to(enemy_pos) <= SomData.attack_offset(ally.hero_id) + SomData.attack_reach(ally.hero_id) - 2.0
	var ratio := float(seat_controller.hp_of(slot)) / float(seat_controller.max_hp_of(slot))
	var low_pos := anchor
	var ally_low := false
	var downed := false
	for other in seat_controller.occupied_slots():
		if other == slot:
			continue
		var hp: int = int(seat_controller.hp_of(other))
		if hp <= 0:
			downed = true
			continue
		var part := float(hp) / float(seat_controller.max_hp_of(other))
		if part < SomData.ALLY_HEAL_BELOW:
			ally_low = true
			var b := _coop_body(other)
			if b != null:
				low_pos = b.position
	var chain := chain_wants_followup(ally.hero_id)
	return {
		"self_pos": ally.position,
		"anchor_pos": anchor,
		"anchor_facing": face,
		"slot": slot,
		"has_enemy": has_enemy,
		"enemy_pos": enemy_pos,
		"in_reach": in_reach,
		"charge_ready": ally.charge >= 1.0 or chain,
		"spell_ready": ally.spell_cd <= 0.0 and _hero_has_damage_spell(ally.hero_id),
		"chain_ready": chain,
		"hp_ratio": ratio,
		"ally_low": ally_low,
		"downed_ally": downed,
		"heal_pos": low_pos,
		"telegraph": has_enemy and _enemy_telegraphing(enemy),
		"non_tank_targeted": has_enemy and _enemy_target_is_non_tank(enemy),
		"lock_idx": _enemy_index(enemy) if has_enemy else -1,
	}


func _hero_has_damage_spell(hero_id: String) -> bool:
	var h := member(hero_id)
	var spells: Array = h.get("spells", [])
	if spells.is_empty():
		for row in GameData.HEROES:
			if str(row.get("id", "")) == hero_id:
				spells = row.get("spells", [])
				break
	for s in spells:
		var sp: Dictionary = GameData.SPELLS.get(str(s), {})
		if str(sp.get("type", "")) == "damage":
			return true
	return false


func _enemy_telegraphing(m: Node) -> bool:
	if m == null or not enemies.has(m):
		return false
	var e: Dictionary = enemies[m]
	if float(e.get("tele", 0.0)) > 0.0:
		return true
	var tg: Variant = e.get("tg", null)
	return tg != null and tg.has_method("in_windup") and bool(tg.in_windup())


func _enemy_target_is_non_tank(m: Node) -> bool:
	if m == null or not enemies.has(m):
		return false
	var tid := str(enemies[m].get("target", ""))
	if tid == "":
		return false
	return SeatCtrl.role_of(tid) != "tank"


## Bestaande genees-spreuk op de host. Geen revive: een liggende stoel blijft liggen (M8).
func _ai_try_heal(ally: CharacterBody2D) -> void:
	if ally == null:
		return
	var m := member(ally.hero_id)
	if m.is_empty():
		return
	var low := lowest_member(SomData.ALLY_HEAL_BELOW)
	if low.is_empty():
		return
	var spells: Array = m.get("spells", [])
	for s in spells:
		var sp: Dictionary = GameData.SPELLS.get(str(s), {})
		if str(sp.get("type", "")) == "heal" and int(m.get("mp", 0)) >= int(sp.get("mp", 0)):
			cast_spell(str(s), ally.hero_id, low)
			return


func coop_sync_roster(roster: Array) -> void:
	var seated: Dictionary = {}
	var looks: Dictionary = {}
	for row in roster:
		if not (row is Dictionary):
			continue
		var slot := int(row.get("slot", row.get("seat", Protocol.NO_SLOT)))
		var cid := str(row.get("character_id", ""))
		if cid == "" and str(row.get("class", "")) != "":
			cid = AvatarBlob.base_hero(str(row.get("class", "")))
		if slot == Protocol.NO_SLOT or cid == "":
			continue
		seated[slot] = cid
		_ensure_attack_sheets(cid)
		var look_v: Variant = row.get("look", PackedByteArray())
		if look_v is PackedByteArray and (look_v as PackedByteArray).size() == AvatarBlob.BYTE_COUNT:
			looks[slot] = look_v
	for slot in _coop_avatars.keys():
		if not seated.has(int(slot)):
			if _seat_hold(int(slot)):
				continue
			coop_deactivate_slot(int(slot))
	for slot in seated.keys():
		var cid: String = str(seated[slot])
		_coop_slots[int(slot)] = cid
		var look: PackedByteArray = looks.get(int(slot), PackedByteArray())
		if int(slot) == coop_local_slot:
			active_id = cid
			_apply_player_sheet()
			_apply_online_look_player(look)
			_pd_register(int(slot), cid, look)
		elif _ai_body_locked(int(slot)):
			pass
		elif _seat_is_ai(int(slot)) and coop_sim_host:
			if not _ai_bodies.has(int(slot)):
				_spawn_seat_ally(int(slot), cid, _seat_spawn_pos(int(slot)))
		else:
			_ensure_coop_avatar(int(slot), cid)
			_apply_online_look_avatar(int(slot), look)
			_tint_ai_avatar(int(slot))
			_pd_register(int(slot), cid, look)
	_prune_coop_avatar_orphans(seated)


## Placeholder-tint tot paper-doll (M2). Zonder look blijft de sheet onaangeroerd.
func _apply_online_look_player(look: PackedByteArray) -> void:
	if look.size() != AvatarBlob.BYTE_COUNT or player == null:
		return
	var decoded := AvatarBlob.decode(look)
	if not bool(decoded.get("ok", false)):
		return
	if player.sprite != null:
		player.sprite.modulate = AvatarBlob.placeholder_tint(decoded)
	player.set_meta("online_look", look)


func _apply_online_look_avatar(slot: int, look: PackedByteArray) -> void:
	if look.size() != AvatarBlob.BYTE_COUNT or not _coop_avatars.has(slot):
		return
	var av: CoopAvatar = _coop_avatars[slot] as CoopAvatar
	if av != null and is_instance_valid(av):
		av.apply_look(look)


func _prune_coop_avatar_orphans(seated: Dictionary) -> void:
	var objects: Node = room.get_node("Objects")
	for c in objects.get_children():
		if not (c is CoopAvatar):
			continue
		var av: CoopAvatar = c as CoopAvatar
		if av.slot == coop_local_slot or not seated.has(av.slot):
			if _coop_avatars.get(av.slot) == av:
				_coop_avatars.erase(av.slot)
			av.queue_free()
			continue
		if not _coop_avatars.has(av.slot):
			_coop_avatars[av.slot] = av


func coop_deactivate_slot(slot: int) -> void:
	if _seat_hold(slot):
		return
	_pd_drop(slot)
	var hid := str(_coop_slots.get(slot, ""))
	combat_roots.clear_member(hid)
	_free_ai_body(slot)
	_coop_slots.erase(slot)
	_mp_clear_departed(hid, slot)
	if not _coop_avatars.has(slot):
		return
	var n: Node = _coop_avatars[slot]
	_coop_avatars.erase(slot)
	if is_instance_valid(n):
		if n is CoopAvatar:
			(n as CoopAvatar).set_paperdoll(null)
		n.queue_free()


## MP: wis vijand-doel, sig_aggro en Challenge-taunt die nog naar een vertrokken stoel wijzen, zodat
## geen vijand het oude (vrijgegeven) lichaam of stiekem de lokale speler blijft volgen.
func _mp_clear_departed(hid: String, slot: int) -> void:
	if hid == "":
		return
	for m in enemies.keys():
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var e: Dictionary = enemies[m]
		if str(e.get("target", "")) == hid:
			e["target"] = ""
		var ag: Variant = e.get("sig_aggro", {})
		if ag is Dictionary and str(ag.get("hero", "")) == hid:
			e.erase("sig_aggro")
		var tt: Variant = e.get("mp_taunt", {})
		if tt is Dictionary and int(tt.get("slot", -1)) == slot:
			e.erase("mp_taunt")


func _remove_solo_party_bodies() -> void:
	for a in allies:
		if is_instance_valid(a):
			a.queue_free()
	allies.clear()
	if room == null:
		return
	var objects: Node = room.get_node_or_null("Objects")
	if objects == null:
		return
	for c in objects.get_children():
		if c is SomAlly:
			c.queue_free()
	var follower := objects.get_node_or_null("CodexFollower")
	if follower != null:
		follower.queue_free()


func _clear_coop_avatars() -> void:
	for slot in _coop_avatars.keys():
		coop_deactivate_slot(int(slot))
	var objects: Node = room.get_node("Objects")
	for c in objects.get_children():
		if c is CoopAvatar:
			c.queue_free()
	_coop_avatars.clear()


func _ensure_coop_avatar(slot: int, hero_id: String) -> void:
	_laad_held_cast(hero_id)
	if _coop_avatars.has(slot):
		var existing: CoopAvatar = _coop_avatars[slot] as CoopAvatar
		if is_instance_valid(existing):
			if existing.hero_id != hero_id:
				var tex := sheet_for(hero_id)
				existing.setup(slot, hero_id, tex)
			return
		_coop_avatars.erase(slot)
	var objects: Node = room.get_node("Objects")
	var named := objects.get_node_or_null("CoopAvatar_%d" % slot)
	if named is CoopAvatar:
		var reuse: CoopAvatar = named as CoopAvatar
		if reuse.is_queued_for_deletion():
			reuse.name = "CoopAvatarFreed_%d" % slot
		else:
			var tex := sheet_for(hero_id)
			reuse.setup(slot, hero_id, tex)
			_coop_avatars[slot] = reuse
			return
	_spawn_coop_avatar(slot, hero_id)


func _spawn_coop_avatar(slot: int, hero_id: String) -> void:
	var av: CoopAvatar = CoopAvatar.new()
	av.name = "CoopAvatar_%d" % slot
	var tex := sheet_for(hero_id)
	av.setup(slot, hero_id, tex)
	room.get_node("Objects").add_child(av)
	av.position = player.position + Vector2(slot * 12, 0)
	_coop_avatars[slot] = av


## Headless/tests: remote CoopAvatar-nodes (niet de lokale speler-body).
func coop_remote_avatar_count() -> int:
	_purge_invalid_coop_avatars()
	var n := 0
	for slot in _coop_avatars.keys():
		var av: Variant = _coop_avatars[slot]
		if is_instance_valid(av):
			n += 1
	return n


func coop_avatar_nodes_in_scene() -> int:
	var n := 0
	for c in room.get_node("Objects").get_children():
		if c is CoopAvatar:
			n += 1
	return n


func coop_seated_player_count(roster: Array) -> int:
	var n := 0
	for row in roster:
		if str(row.get("character_id", "")) != "" and int(row.get("slot", Protocol.NO_SLOT)) != Protocol.NO_SLOT:
			n += 1
	return n


func _party_sprite_path_set() -> Dictionary:
	var out := {}
	for p in sheets.values():
		if p is Texture2D:
			var path: String = (p as Texture2D).resource_path
			if path != "":
				out[path] = true
	for id in SomData.SHEETS.keys():
		out[str(SomData.SHEETS[id])] = true
	if sheets.has("dennis"):
		var dax: Texture2D = sheets["dennis"] as Texture2D
		if dax != null and dax.resource_path != "":
			out[dax.resource_path] = true
	return out


func _sprite_uses_party_texture(spr: Node, paths: Dictionary) -> bool:
	var tex: Texture2D = null
	if spr is Sprite2D:
		tex = (spr as Sprite2D).texture
	elif spr is AnimatedSprite2D:
		var fr := (spr as AnimatedSprite2D).sprite_frames
		if fr != null and fr.get_animation_names().size() > 0:
			tex = fr.get_frame_texture(fr.get_animation_names()[0], 0)
	if tex == null:
		return false
	var path: String = tex.resource_path
	if path != "" and paths.has(path):
		return true
	for t in sheets.values():
		if tex == t:
			return true
	return false


func _count_party_texture_sprites(node: Node, paths: Dictionary, under_canvas: bool) -> int:
	if node is CanvasLayer:
		under_canvas = true
	if node is SomArena:
		# HUD/ring/codex hangen onder SomArena, niet meetellen.
		under_canvas = true
	var n := 0
	if not under_canvas and (node is Sprite2D or node is AnimatedSprite2D):
		if _sprite_uses_party_texture(node, paths):
			n += 1
	for ch in node.get_children():
		n += _count_party_texture_sprites(ch, paths, under_canvas)
	return n


## Wereld-sprites met party-kaarttexturen (speler + CoopAvatar; geen HUD/FX).
func coop_party_texture_sprite_count() -> int:
	if room == null:
		return 0
	return _count_party_texture_sprites(room, _party_sprite_path_set(), false)


func coop_expected_remote_avatars(roster: Array) -> int:
	var n := 0
	for row in roster:
		var slot := int(row.get("slot", Protocol.NO_SLOT))
		var cid := str(row.get("character_id", ""))
		if slot == Protocol.NO_SLOT or cid == "" or slot == coop_local_slot:
			continue
		n += 1
	return n


func _purge_invalid_coop_avatars() -> void:
	for slot in _coop_avatars.keys():
		if not is_instance_valid(_coop_avatars[slot]):
			_coop_avatars.erase(slot)


func coop_avatar_seats_unique() -> bool:
	_purge_invalid_coop_avatars()
	var seats := {}
	for slot in _coop_avatars.keys():
		if seats.has(slot):
			return false
		var av: CoopAvatar = _coop_avatars[slot] as CoopAvatar
		if not is_instance_valid(av) or av.slot != int(slot):
			return false
		seats[slot] = true
	for c in room.get_node("Objects").get_children():
		if c is CoopAvatar and not _coop_avatar_tracked(c):
			return false
	return true


func _coop_avatar_tracked(node: Node) -> bool:
	for av in _coop_avatars.values():
		if av == node:
			return true
	return false


func _rebuild_enemy_order() -> void:
	_enemy_order.clear()
	for m in enemies.keys():
		if is_instance_valid(m):
			_enemy_order.append(m)


func _coop_body(slot: int) -> Node2D:
	if _ai_body_locked(slot):
		return _ai_bodies[slot] as Node2D
	if slot == coop_local_slot:
		return player
	if _coop_avatars.has(slot):
		var av: Node2D = _coop_avatars[slot] as Node2D
		if not is_instance_valid(av):
			_coop_avatars.erase(slot)
			return null
		return av
	return null


func coop_poll_local_input() -> Dictionary:
	if not coop_mode or coop_local_slot < 0:
		return {}
	var stick := analog_dir()
	var buttons := 0
	if Input.is_action_just_pressed("interact") and not _attack_suppressed():
		buttons |= Codec.BTN_ATTACK
	if Input.is_action_pressed("interact"):
		buttons |= Codec.BTN_ATTACK_HELD
	if Input.is_action_just_pressed(RING_ACTION) and not coop_mode:
		buttons |= Codec.BTN_RING
	if Input.is_action_just_pressed(DODGE_ACTION):
		buttons |= Codec.BTN_DODGE
	var lock_idx := -1
	if target_lock and target_lock.locked_enemy() != null:
		lock_idx = _enemy_index(target_lock.locked_enemy())
	var out := {"stick": stick, "buttons": buttons, "lock_idx": lock_idx}
	if _mp_cast_req_frames > 0:          # 5b-2: alleen na mp_request_cast (MP-pad); anders dezelfde rij als voorheen
		_mp_cast_req_frames -= 1
		out["buttons"] = buttons | Codec.BTN_CAST
		out["cast_idx"] = _mp_cast_req_idx
	return out


## 5b-2: lokale cast-aanvraag (positie 1..5 in de eigen klasse-lijst), los van welke HUD hem aanroept.
## De host beslist (mp_cast); een guest houdt het bit een paar frames vast zodat een 30 Hz-inputpakket
## het zeker meeneemt. De host neemt een rising-edge: één poging per hold (ook bij herhaalde frames).
var _mp_cast_req_idx := 0
var _mp_cast_req_frames := 0
## Per stoel de laatst geziene cast_idx zolang BTN_CAST vaststaat; 0 = bit was los. (5b-2 review)
var _mp_cast_seen: Dictionary = {}
## Aantal rising-edge pogingen per stoel (tests); stijgt ook als mp_cast de skill weigert.
var mp_cast_attempts: Dictionary = {}


func mp_request_cast(cast_idx: int) -> bool:
	if not coop_mode or coop_local_slot < 0 or not mp_seats_live():
		return false
	if cast_idx < 1 or cast_idx > MpSkillRulesC.CAST_IDX_MAX:
		return false
	_mp_cast_req_idx = cast_idx
	_mp_cast_req_frames = 1 if coop_sim_host else MpSkillRulesC.CAST_HOLD_FRAMES
	return true


## T1: waar zodra coop_host_step minstens één keer liep (de sessie drijft de host); dan slaat sim_step de
## wereldsystemen over. Wordt gewist door setup_coop.
var coop_host_driven := false


func coop_host_step(inputs: Array, dt: float) -> void:
	if not coop_sim_host:
		return
	coop_host_driven = true
	if seat_controller != null:
		seat_controller.begin_tick(dt)
		if seat_controller.runs_ai():
			_merge_ai_inputs(inputs, dt)
	if target_lock:
		target_lock.tick(dt)
	for inp in inputs:
		_apply_coop_input(inp, dt)
	swing_lock = maxf(0.0, swing_lock - dt)
	for sl in _coop_swing_lock.keys():
		_coop_swing_lock[sl] = maxf(0.0, float(_coop_swing_lock[sl]) - dt)
	if mp_seats_live():
		_tick_mp_skills()      # 5b-1: enige tickpad voor MP-skillstate (T1)
	_tick_chain()
	_tick_perfect_dodge_pre()
	for m in enemies.keys():
		if is_instance_valid(m):
			_enemy_ai(m, dt)
		else:
			enemies.erase(m)
	_tick_zones()
	_tick_roots()
	_tick_stamina_and_dodge()
	_sim_world(dt)
	_tick_perfect_flash_vis()
	_rebuild_enemy_order()
	_coop_revive_host_tick()


func _apply_coop_input(inp: Dictionary, dt: float) -> void:
	var slot := int(inp.get("slot", Protocol.NO_SLOT))
	if not _coop_slots.has(slot):
		return
	var body: Node2D = _coop_body(slot)
	if body == null:
		return
	if _coop_input_blocked(slot):
		return
	var stick: Vector2 = inp.get("stick", Vector2.ZERO)
	if stick.length_squared() > 0.01:
		var dir := stick.normalized()
		var hid := str(_coop_slots.get(slot, ""))
		if hid != "" and combat_roots.blocks_movement(hid):
			stick = Vector2.ZERO
		var slow := _zone_slow_mult_for_id(hid) if hid != "" else 1.0
		if stick.length_squared() > 0.01:
			body.position += dir * SomData.MOVE_SPEED * slow * heavy_move_mult(hid) * dt
		if body == player:
			body.facing = SomMove.facing_for(dir, body.facing)
		elif body is CoopAvatar:
			# remote stoel op de host: facing volgt de stick (slagrichting + snapshot-face + sprite-rij)
			(body as CoopAvatar).place(body.position, SomMove.facing_for(dir, body.facing))
	var lock_i := int(inp.get("lock_idx", -1))
	if lock_i >= 0:
		_coop_lock_idx[slot] = lock_i
	var buttons := int(inp.get("buttons", 0))
	if buttons & Codec.BTN_RING and slot == coop_local_slot and not coop_mode:
		open_ring()
	var cd := float(_coop_attack_cd.get(slot, 0.0))
	cd = maxf(0.0, cd - dt)
	_coop_attack_cd[slot] = cd
	if buttons & Codec.BTN_ATTACK and cd <= 0.0 and float(_coop_swing_lock.get(slot, 0.0)) <= 0.0:
		var hid := str(_coop_slots[slot])
		if is_alive(hid):
			chain_swing(hid, body, charge_mult(charge if slot == coop_local_slot else 1.0))
			var step := int(chain_of(hid).get("last", -1)) if Settings.action_battles() else -1
			_coop_attack_cd[slot] = 0.35
			_coop_swing_lock[slot] = maxf(COOP_MIN_SWING_LOCK, _anim_seconds_def(hid, _attack_def(hid, step)))
			if Settings.action_battles():
				heavy_hold[hid] = 0          # indrukken start de vasthoud-teller (SomHeavyData)
	var hid_h := str(_coop_slots.get(slot, ""))
	if hid_h != "":
		heavy_tick(hid_h, bool(buttons & Codec.BTN_ATTACK_HELD), body, 1.0)
	if buttons & Codec.BTN_DODGE:
		var hid2 := str(_coop_slots.get(slot, ""))
		if hid2 != "":
			var d := stick if stick.length_squared() > 0.01 else _dodge_facing_dir(hid2)
			try_active_dodge(hid2, d)
	if mp_seats_live():
		# 5b-2: rising-edge / debounce per stoel. Guest houdt BTN_CAST 3 frames vast (30 Hz);
		# de host tikt op 60 Hz en kan hetzelfde pakket herhalen. Nieuwe mp_cast alleen bij
		# flank 0→1 of bij een andere cast_idx in dezelfde hold. Loslaten zet de latch op 0.
		var ci := int(inp.get("cast_idx", 0)) if (buttons & Codec.BTN_CAST) else 0
		if ci >= 1 and ci != int(_mp_cast_seen.get(slot, 0)):
			mp_cast_attempts[slot] = int(mp_cast_attempts.get(slot, 0)) + 1
			mp_cast_from_input(slot, ci, lock_i)
		_mp_cast_seen[slot] = ci


func _enemy_index(m: Node) -> int:
	if not _enemy_order.has(m):
		_rebuild_enemy_order()
	return _enemy_order.find(m)


func coop_encode_snapshot(tick: int) -> PackedByteArray:
	_coop_sync_down_rows()
	_coop_stamp_flags()
	_refresh_tracked_vitals()
	var players: Array = []
	for slot in _coop_slots.keys():
		var body: Node2D = _coop_body(int(slot))
		if body == null:
			continue
		var hid := str(_coop_slots[slot])
		var h := member(hid)
		var flags := 0
		var slot_down := _coop_down.has(int(slot))
		if slot_down:
			flags = int((_coop_down[int(slot)] as Dictionary).get("flags", 0))
		elif ring.is_open and int(slot) == coop_local_slot:
			flags = Protocol.FLAG_RING_OPEN
		if int(_pd_counter.get(hid, 0)) > 0:
			flags |= Protocol.FLAG_PERFECT
		if not slot_down:
			var wire_max := mini(maxi(1, int(h.get("max_hp", 1))), 255)
			flags = (flags & 0xFF) | (wire_max << 8)
		var hp := int(h.get("hp", 0))
		if seat_controller != null and seat_controller.tracks(int(slot)):
			hp = seat_controller.hp_of(int(slot))
		players.append({
			"slot": int(slot),
			"x": int(body.position.x),
			"y": int(body.position.y),
			"face": _coop_face_bits(body.facing),
			"frame": _mp_fx_frame(int(slot)),
			"hp": hp,
			"mp": combat_stamina.wire_stamina(hid),
			"flags": flags,
		})
	var elist: Array = []
	_rebuild_enemy_order()
	for i in _enemy_order.size():
		var m: Node = _enemy_order[i]
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var e: Dictionary = enemies[m]
		var tid := str(e.get("target", ""))
		var tslot := _slot_for_hero(tid)
		if tslot == Protocol.NO_SLOT:
			tslot = Protocol.HOST_SLOT
		var pose := 0
		if bool(e.get("pd_freeze", false)) and int(e.get("hitstop", 0)) > 0:
			pose |= SomPerfectDodgeData.POSE_FREEZE_BIT
		var base := {
			"idx": i,
			"x": int(center_of(m).x),
			"y": int(center_of(m).y),
			"hp": int(e.get("hp", 0)),
			"pose": _page_wire_pose(e) | pose,
			"target_slot": tslot,
		}
		var tg: TelegraphAttack = e.get("tg", null)
		var row: Dictionary = TelegraphSnapshot.merge_enemy_row(base, tg, tslot)
		var wf := SomStagger.wire_fields(e, e.get("data", {}), m)
		for k in wf.keys():
			row[k] = wf[k]
		elist.append(row)
	return Codec.pack_snapshot(tick, players, elist, combat_zones.wire_rows(), combat_roots.wire_rows(_coop_slots), _mp_wire_seats())


func apply_coop_snapshot(snap: Dictionary) -> void:
	_coop_snap = snap
	if coop_sim_host:
		return
	# MP fase 9c: host met anim-staart -> exacte hurt uit de staart; zonder (oude host) of met een lege
	# anim_seats-lijst (gefilterde staart, [n=0]) het 9b-gedrag (HP-daling). Alleen een niet-lege staart
	# zet de heuristiek uit.
	var anim_tail := not (snap.get("anim_seats", []) as Array).is_empty()
	_pd_tail_live = anim_tail
	for row in snap.get("players", []):
		var slot := int(row.get("slot", Protocol.NO_SLOT))
		var body: Node2D = _coop_body(slot)
		if body == null:
			continue
		var pos := Vector2(float(row.get("x", 0)), float(row.get("y", 0)))
		var face_i := int(row.get("face", 0))
		var face := Vector2i(1, 0) if face_i == 2 else Vector2i(-1, 0) if face_i == 0 else Vector2i(0, -1) if face_i == 1 else Vector2i(0, 1)
		if body is CoopAvatar:
			(body as CoopAvatar).place(pos, face)
		else:
			body.position = pos
			body.facing = face
		var hid := str(_coop_slots.get(slot, ""))
		if not hid.is_empty():
			var h := member(hid)
			if not h.is_empty():
				var flags_i := int(row.get("flags", 0))
				var old_hp := int(h.get("hp", 0))
				var max_hp := int(h.get("max_hp", old_hp))
				if not CoopRevive.flag_is_down(flags_i):
					var wire_max := (flags_i >> 8) & 0xFF
					if wire_max > 0:
						max_hp = wire_max
						h["max_hp"] = max_hp
				var new_hp := int(row.get("hp", old_hp))
				if slot == coop_local_slot and shake != null and SomFeelData.ENABLED:
					var thresh := maxi(1, int(ceil(float(max_hp) * 0.1)))
					if old_hp - new_hp >= thresh:
						shake.kick("heavy1")
				h["hp"] = new_hp
				if new_hp < old_hp and new_hp > 0 and not CoopRevive.flag_is_down(flags_i) and not anim_tail:
					_pd_guest_hurt(body)     # MP fase 9b: gast leidt hurt af uit de HP-daling (alleen zonder 9c-staart)
				var wire_mp := int(row.get("mp", combat_stamina.current(hid)))
				combat_stamina.set_current(hid, wire_mp)
				if seat_controller != null and seat_controller.tracks(slot):
					var max_mp := int(h.get("max_mp", 0))
					seat_controller.sync_vitals(slot, new_hp, wire_mp, max_hp, max_mp)
			if not coop_sim_host:
				_coop_apply_guest_down(slot, hid, body, int(row.get("flags", 0)))
	if not coop_sim_host:
		_coop_guest_ring()
	if mp_seats_live():
		for row in snap.get("players", []):
			_mp_fx_guest_edge(int(row.get("slot", Protocol.NO_SLOT)), int(row.get("frame", 0)))
		for row in snap.get("mp_seats", []):
			# Alleen een geldige, bezette stoel: geen _mp_st() voor een onbekende index (zou anders state aanmaken).
			var slot := int(row.get("slot", Protocol.NO_SLOT))
			if slot < 0 or slot >= Protocol.MAX_PLAYERS or not _coop_slots.has(slot):
				continue
			if mp_hero_for_seat(slot).is_empty():
				continue
			var st_g := _mp_st(slot)      # gast simuleert niet: alleen de host-waarde tonen
			st_g["meter_ticks"] = int(row.get("meter", 0))
			st_g["spell_cd"] = int(row.get("spell_cd", 0))
		_mp_notify_quick_if_changed()
		if anim_tail:
			_pd_apply_tail(snap["anim_seats"])
	for row in snap.get("enemies", []):
		var idx := int(row.get("idx", -1))
		if idx < 0 or idx >= _enemy_order.size():
			continue
		var m: Node = _enemy_order[idx]
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var e: Dictionary = enemies[m]
		e["hp"] = int(row.get("hp", e["hp"]))
		var pose_i := int(row.get("pose", 0))
		e["pd_freeze"] = (pose_i & SomPerfectDodgeData.POSE_FREEZE_BIT) != 0
		SomStagger.apply_wire(e, row, m)
		_tint(m, e)
		var cx := float(row.get("x", 0))
		var cy := float(row.get("y", 0))
		m.position = Vector2(cx, cy) - Vector2(0, center_of(m).y - m.position.y)
		if not coop_sim_host and room != null:
			TelegraphSnapshot.apply_row_to_enemy(e, row, room.room_id, room.tier())
			_page_sync_guest_visual(e, int(snap.get("tick", 0)), int(row.get("pose", 0)))
	if not coop_sim_host:
		combat_zones.apply_wire_rows(snap.get("zones", []))
		combat_roots.apply_wire_rows(snap.get("roots", []), _coop_slots)
		_sync_telegraph_draw()


func coop_snapshot() -> Dictionary:
	return _coop_snap


static func _coop_face_bits(f: Vector2i) -> int:
	if f.x > 0:
		return 2
	if f.x < 0:
		return 0
	if f.y > 0:
		return 3
	return 1


# --- Fase 5b-1: klasse-skills in MP (P5b_SPEC). Alleen actief als mp_seats_live(); solo/Classic raken dit nooit. ---
# State per stoel (O-1, zoals doorgegeven door RPG FORGE). Integer ticks. Getikt op één pad: coop_host_step.
var _mp_state: Dictionary = {}
## Eigen MP-tickteller (coop_host_step): de ene klok voor taunts in MP (mp_taunt én ThreatTable, zie _threat_tick).
var _mp_tick := 0
## Teller van ALLE mp_cast-aanroepen die slaagden, per stoel (T11: AI en mens door dezelfde ingang).
var mp_cast_count: Dictionary = {}
## Tests/diagnose: hoe vaak _tick_mp_skills liep.
var mp_skill_ticks := 0


## T1: één klok voor taunt-duur. In MP de host-stap-teller (_mp_tick, +1 per coop_host_step), zodat mp_taunt en
## page_threat.taunt/choose dezelfde maat delen; buiten MP (solo/Classic/LAN-co-op) sim_tick zoals voorheen.
func _threat_tick() -> int:
	return _mp_tick if mp_seats_live() else sim_tick


func _mp_st(slot: int) -> Dictionary:
	if not _mp_state.has(slot):
		_mp_state[slot] = {"meter_ticks": 0, "spell_cd": 0, "bulwark": 0, "ai_spell_cd": 0, "last_cast_tick": -1}
	return _mp_state[slot]


func _mp_hero(slot: int) -> Dictionary:
	if not mp_seats_live():
		return {}
	return GameState.mp.seat_hero(slot)


## Publieke getter (5b-2): HUD/snelknoppen mogen _mp_hero niet aanroepen.
func mp_hero_for_seat(slot: int) -> Dictionary:
	return _mp_hero(slot)


func mp_local_hero() -> Dictionary:
	return _mp_hero(coop_local_slot)


func _mp_alive(slot: int) -> bool:
	var h := _mp_hero(slot)
	return not h.is_empty() and int(h.get("hp", 0)) > 0


## Levende stoelen, oplopend op stoelnummer (O-9), uit GameState.mp.seats.
func mp_party_slots() -> Array[int]:
	var out: Array[int] = []
	if not mp_seats_live():
		return out
	var keys: Array = GameState.mp.seats.keys()
	keys.sort()
	for k in keys:
		if _mp_alive(int(k)) and _coop_slots.has(int(k)):
			out.append(int(k))
	return out


func _mp_body_pos(slot: int) -> Vector2:
	var b := _coop_body(slot)
	if b == null:
		return Vector2.INF
	return b.position + Vector2(0, SomData.BODY_Y)


## Eén tick: telt cooldowns/buffs af en vult de meter (niet tijdens een slag-lock). Alleen vanuit coop_host_step.
func _tick_mp_skills() -> void:
	_mp_tick += 1
	mp_skill_ticks += 1
	var keys: Array = GameState.mp.seats.keys()
	keys.sort()
	for k in keys:
		var slot := int(k)
		var st := _mp_st(slot)
		st["spell_cd"] = maxi(0, int(st["spell_cd"]) - 1)
		_mp_fx_tick(slot)
		st["ai_spell_cd"] = maxi(0, int(st["ai_spell_cd"]) - 1)
		if not _mp_alive(slot):
			st["bulwark"] = 0          # KO wist Bulwark (I6-6); cooldowns blijven
			continue
		st["bulwark"] = maxi(0, int(st["bulwark"]) - 1)
		if float(_coop_swing_lock.get(slot, 0.0)) <= 0.0:
			st["meter_ticks"] = mini(MpSkillRulesC.METER_FULL_TICKS, int(st["meter_ticks"]) + 1)
	_mp_fx_flush()                     # 9e: skill-FX die op het release-frame wachtten
	_mp_notify_quick_if_changed()      # dim/meter: alleen als de klaar-staat verandert, geen refresh per frame


## Bulwark-factor op inkomende schade voor een arena-held-id (1,0 zonder buff).
func _mp_bulwark_mult(id: String) -> float:
	var slot := _mp_slot_of_id(id)
	if slot < 0 or int(_mp_st(slot)["bulwark"]) <= 0:
		return 1.0
	var sk := MpSkillRulesC.skill("warrior", "bolwerk")
	return float(MpSkillRulesC.effect(sk).get("inkomende_schade_mult", 0.7))


## Stoel van een arena-held-id ("mp_sN" of de story-id uit _coop_slots; eigen stoel wint bij dubbel).
func _mp_slot_of_id(id: String) -> int:
	var seat: int = GameState.mp.seat_of_id(id)
	if seat >= 0:
		return seat
	if str(_coop_slots.get(coop_local_slot, "")) == id:
		return coop_local_slot
	var keys: Array = _coop_slots.keys()
	keys.sort()
	for k in keys:
		if str(_coop_slots[k]) == id:
			return int(k)
	return -1


## Klasse-signatuur in MP (D15, zoals doorgegeven door RPG FORGE): story-hook 'story' geldt voor de klasse
## van de stoel. Buiten MP exact de oude vergelijking (id == story).
func _sig_is(id: String, story: String) -> bool:
	if not mp_seats_live():
		return id == story
	var slot := _mp_slot_of_id(id)
	if slot < 0:
		return false
	return MpSkillRulesC.signature_has(MpSkillRulesC.class_of(_mp_hero(slot)), story)


## Tank voor de threat-tabel: in MP op klasse (rol Tank), anders de bestaande story-check.
func _is_tank_id(id: String) -> bool:
	if not mp_seats_live():
		return PageWardenBoss.is_tank(id)
	var slot := _mp_slot_of_id(id)
	return slot >= 0 and MpSkillRulesC.role_of_hero(_mp_hero(slot)) == "tank"


## O-10 (zoals doorgegeven door RPG FORGE): in MP eerst het doel dat een actieve taunt (Challenge) afdwingt,
## dan de dichtstbijzijnde levende stoel met actieve Bulwark binnen BULWARK_RANGE_PX (TEMPORARY ASSUMPTION
## tot fase 10, 112 px = CHASE_RANGE × 16), anders de dichtstbijzijnde levende stoel. Buiten die cirkel
## trekt Bulwark niet (vijand houdt zijn doel / valt terug op de dichtstbijzijnde). Gelijke afstand: laagste
## stoel. De ×0,7-buff heeft geen afstand. Solo en Classic komen hier nooit.
## Actieve Challenge (mp_taunt) van een levende stoel: arena-held-id, anders "".
func _mp_taunt_target(m: Node) -> String:
	var e: Dictionary = enemies.get(m, {})
	var tt: Dictionary = e.get("mp_taunt", {})
	if not tt.is_empty() and int(tt.get("until", 0)) > _mp_tick:
		var ts := int(tt.get("slot", -1))
		if _mp_alive(ts) and _coop_slots.has(ts):
			var hid := str(_coop_slots[ts])
			# MP: taunt op een stoel zonder lichaam (nog niet gespawnd / net vertrokken) telt niet als doel.
			if node_of(hid) != null:
				return hid
	return ""


func _mp_target_for(m: Node) -> String:
	var taunted := _mp_taunt_target(m)
	if taunted != "":
		return taunted
	var at := center_of(m)
	var best := -1
	var bd := 1e9
	var range_sq := MpSkillRulesC.BULWARK_RANGE_PX * MpSkillRulesC.BULWARK_RANGE_PX
	for pass_i in 2:
		for slot in mp_party_slots():
			if pass_i == 0 and int(_mp_st(slot)["bulwark"]) <= 0:
				continue
			var p := _mp_body_pos(slot)
			if p == Vector2.INF:
				continue
			var dx := roundi(p.x) - roundi(at.x)
			var dy := roundi(p.y) - roundi(at.y)
			if pass_i == 0 and dx * dx + dy * dy > range_sq:
				continue
			var d := at.distance_to(p)
			if d < bd:
				bd = d
				best = slot
		if best >= 0:
			break
	return str(_coop_slots[best]) if best >= 0 else ""


func _mp_enemy_at_lock(slot: int, from: Vector2, within: float) -> Node:
	var li := int(_coop_lock_idx.get(slot, -1))
	if li < 0:
		return null
	if _enemy_order.is_empty():
		_rebuild_enemy_order()
	if li >= _enemy_order.size():
		return null
	var m: Node = _enemy_order[li]
	if m == null or not is_instance_valid(m) or not enemies.has(m):
		return null
	return m if center_of(m).distance_to(from) <= within else null


func _mp_enemies_within(from: Vector2, r: float) -> Array:
	var out: Array = []
	for m in enemies.keys():
		if is_instance_valid(m) and center_of(m).distance_to(from) <= r:
			out.append(m)
	return out


## Lock-doel binnen 'within', anders dichtstbijzijnde (nearest_enemy: gelijke afstand = laatste in volgorde).
func _mp_single_target(slot: int, from: Vector2, within: float) -> Node:
	var m := _mp_enemy_at_lock(slot, from, within)
	return m if m != null else nearest_enemy(from, within)


## Laagste HP% onder de levende stoelen (< 100 %); gelijk → laagste stoel. -1 = niemand gewond.
func _mp_lowest_slot() -> int:
	var best := -1
	var br := 1.0
	for slot in mp_party_slots():
		var h := _mp_hero(slot)
		var r := float(h["hp"]) / maxf(1.0, float(h["max_hp"]))
		if r < br:
			br = r
			best = slot
	return best


## De enige host-ingang voor MP-skills (P5b §3.2). Geeft een tekst: succes = "<naam> uses <skill>!",
## anders TXT_NOT_READY / TXT_NO_MP / TXT_NO_TARGET / TXT_NO_WOUNDED of "" (geweigerd: dood, geblokkeerd,
## niet ontgrendeld). Effecten vallen direct op deze host-tick (FX/animatie = 5b-2).
func mp_cast(slot: int, skill_id: String, lock_idx := -1) -> String:
	if not mp_seats_live() or not coop_sim_host or not _coop_slots.has(slot):
		return ""
	var hero := _mp_hero(slot)
	if hero.is_empty() or int(hero.get("hp", 0)) <= 0 or _coop_input_blocked(slot):
		return ""
	if not MpSkillRulesC.unlocked(hero, skill_id):
		return ""
	var sk := MpSkillRulesC.skill(MpSkillRulesC.class_of(hero), skill_id)
	var st := _mp_st(slot)
	var out := ""
	if MpSkillRulesC.is_spell(sk):
		if int(st["spell_cd"]) > 0:
			return SomData.TXT_NOT_READY
		if int(hero.get("mp", 0)) < MpSkillRulesC.mp_cost(sk):
			return SomData.TXT_NO_MP
		if lock_idx >= 0:
			_coop_lock_idx[slot] = lock_idx      # pas na de CD/MP-poort: een geweigerde cast wijzigt geen lock-state
		out = _mp_cast_spell(slot, hero, sk)
	else:
		if int(st["meter_ticks"]) < MpSkillRulesC.METER_FULL_TICKS:
			return SomData.TXT_NOT_READY
		if lock_idx >= 0:
			_coop_lock_idx[slot] = lock_idx
		out = _mp_cast_technique(slot, hero, sk)
	if out == _mp_ok(hero, sk):
		mp_cast_count[slot] = int(mp_cast_count.get(slot, 0)) + 1
		st["last_cast_tick"] = _mp_tick
		_mp_fx_start(slot, skill_id)
	return out


## 5b-2: positie (1..5) in de klasse-lijst van deze stoel -> skill-id ("" = buiten de lijst).
func mp_skill_id_at(slot: int, cast_idx: int) -> String:
	var hero := _mp_hero(slot)
	if hero.is_empty():
		return ""
	var list := MpClassData.skills(MpSkillRulesC.class_of(hero))
	if cast_idx < 1 or cast_idx > mini(list.size(), MpSkillRulesC.CAST_IDX_MAX):
		return ""
	return str(list[cast_idx - 1].get("id", ""))


func _mp_skill_idx(slot: int, skill_id: String) -> int:
	var hero := _mp_hero(slot)
	if hero.is_empty():
		return 0
	var list := MpClassData.skills(MpSkillRulesC.class_of(hero))
	for i in list.size():
		if str(list[i].get("id", "")) == skill_id:
			return i + 1
	return 0


## 5b-2: input-pad naar mp_cast (BTN_CAST + cast_idx). Host-authoritative: CD/MP/meter/ontgrendeling
## blijven bij mp_cast; een ongeldige positie doet niets.
func mp_cast_from_input(slot: int, cast_idx: int, lock_idx := -1) -> String:
	var id := mp_skill_id_at(slot, cast_idx)
	if id == "":
		mp_cast_rejected_idx += 1
		return ""
	return mp_cast(slot, id, lock_idx)


var mp_cast_rejected_idx := 0

## 5b-2 FX-puls: na een geslaagde cast draagt de snapshot-spelersrij `frame` = skillpositie (1..5)
## gedurende FX_PULSE_TICKS host-ticks (> 1 snapshotinterval bij 20 Hz). De guest speelt de FX op de
## flank (0 -> n of n -> m). Geen extra pakket, geen protocolwijziging.
var _mp_fx: Dictionary = {}          # slot -> {"idx": int, "ticks": int}
var _mp_fx_seen: Dictionary = {}     # guest: slot -> laatst geziene frame-waarde
## Log van afgespeelde skill-FX (host en guest) voor tests/debug; begrensd.
var mp_fx_log: Array = []
signal mp_skill_fx(slot: int, skill_id: String)


func _mp_fx_start(slot: int, skill_id: String) -> void:
	var idx := _mp_skill_idx(slot, skill_id)
	if idx <= 0:
		return
	_mp_fx[slot] = {"idx": idx, "ticks": MpSkillRulesC.FX_PULSE_TICKS}
	if not _pd_seats.is_empty():
		_pd_note_skill(slot, idx)          # MP fase 9c: skill-act in de anim-staart (gast speelt de lichaamsanimatie)
	_mp_fx_play(slot, skill_id)
	_mp_notify_quick()                 # knop dimt meteen na een geslaagde cast


func _mp_fx_tick(slot: int) -> void:
	if not _mp_fx.has(slot):
		return
	var f: Dictionary = _mp_fx[slot]
	f["ticks"] = int(f["ticks"]) - 1
	if int(f["ticks"]) <= 0:
		_mp_fx.erase(slot)


func _mp_fx_frame(slot: int) -> int:
	if _mp_fx.is_empty() or not _mp_fx.has(slot):
		return 0
	return int(_mp_fx[slot]["idx"]) & 0x0F


func _mp_fx_guest_edge(slot: int, frame: int) -> void:
	if coop_sim_host or slot == Protocol.NO_SLOT:
		return
	var prev := int(_mp_fx_seen.get(slot, 0))
	_mp_fx_seen[slot] = frame
	if frame == 0 or frame == prev:
		return
	var id := mp_skill_id_at(slot, frame)
	if id != "":
		_mp_fx_play(slot, id)


func _mp_fx_play(slot: int, skill_id: String) -> void:
	mp_fx_log.append({"slot": slot, "id": skill_id, "tick": _mp_tick})
	while mp_fx_log.size() > 32:
		mp_fx_log.pop_front()
	mp_skill_fx.emit(slot, skill_id)
	var body: Node2D = _coop_body(slot)
	# MP fase 9e: het skill-FX start op het release-frame van de paper-doll-lichaamsanimatie (host én gast dezelfde
	# tickformule), niet op t=0. Alleen met een paper-doll-stoel; anders 0 ticks = direct, zoals in base.
	var delay := _mp_fx_delay_ticks(body, skill_id)
	# MP fase 9b: lichaamsanimatie (data/mp/skill_anims.json), host + gast-flank. Fase 9c: een gast die een anim-staart
	# ontvangt speelt de lichaamsanimatie uit de skill-act van de staart (_pd_guest_act), niet ook nog uit de FX-nibble.
	if body != null and not _pd_seats.is_empty() and not (_pd_tail_live and not coop_sim_host):
		_pd_skill(body, skill_id)
	if delay > 0:
		_mp_fx_defer.append({"slot": slot, "id": skill_id, "due": _mp_fx_clock() + delay, "delay": delay})
		return
	_mp_fx_spawn(slot, skill_id, 0)


## Deferred skill-FX (MP fase 9e): {"slot", "id", "due", "delay"} in klok-ticks (_mp_fx_clock).
var _mp_fx_defer: Array = []
## Gast: eigen tick-klok (60 Hz-stap uit frametijd) voor de uitgestelde FX; de gast tikt de host-state niet.
var _mp_fx_gtick := 0
var _mp_fx_gacc := 0.0
## Tests/diagnose: werkelijk gespawnde skill-FX ({"slot","id","tick","delay"}), begrensd.
var mp_fx_spawn_log: Array = []


## Klok voor de FX-uitstel: host = _mp_tick (+1 per coop_host_step), gast = _mp_fx_gtick.
func _mp_fx_clock() -> int:
	return _mp_tick if coop_sim_host else _mp_fx_gtick


## Ticks tot het release-frame van de lichaamsanimatie van skill_id op dit lichaam (0 = direct: geen paper-doll-stoel,
## lichaam bezet door een slag/hurt/dodge (de pose speelt dan niet), sheet nog niet gebakken, of anim zonder release).
## Gebruikt de effectieve anim (terugval cast -> hit2 zolang cast_bow/cast_swing niet in de repo staan).
func _mp_fx_delay_ticks(body: Node2D, skill_id: String) -> int:
	if body == null or _pd_seats.is_empty():
		return 0
	var seat := _pd_of(body)
	if seat == null or _pd_busy(body):
		return 0
	var anim := MpPaperdollSeatC.skill_anim(skill_id)
	if seat.tex(anim) == null:
		return 0
	var spec: Dictionary = MpPaperdollLook.FRAMES.get(seat.effective_anim(anim), {})
	var rel := int(spec.get("release", -1))
	if rel <= 0:
		return 0
	var ms := 0.0
	var arr: Array = spec.get("ms", [])
	for i in mini(rel, arr.size()):
		ms += float(arr[i])
	return ceili(ms / 1000.0 / TICK_DT - 0.0001)


## Host: elke host-tick de verlopen FX spawnen. Gast: _mp_fx_guest_step(delta).
func _mp_fx_flush() -> void:
	if _mp_fx_defer.is_empty():
		return
	var now := _mp_fx_clock()
	var keep: Array = []
	for f in _mp_fx_defer:
		if int(f["due"]) <= now:
			_mp_fx_spawn(int(f["slot"]), str(f["id"]), int(f["delay"]))
		else:
			keep.append(f)
	_mp_fx_defer = keep


## Gast: frametijd -> 60 Hz-ticks (zelfde stap als de host), daarna verlopen FX spawnen. Alleen met wachtende FX.
func _mp_fx_guest_step(delta: float) -> void:
	if _mp_fx_defer.is_empty() or coop_sim_host:
		return
	_mp_fx_gacc += delta
	var n := 0
	while _mp_fx_gacc >= TICK_DT and n < MAX_TICKS_PER_FRAME:
		_mp_fx_gacc -= TICK_DT
		_mp_fx_gtick += 1
		n += 1
	if n > 0:
		_mp_fx_flush()


func _mp_fx_spawn(slot: int, skill_id: String, delay: int) -> void:
	var path := MpClassData.fx_path(skill_id)
	var body: Node2D = _coop_body(slot)
	mp_fx_spawn_log.append({"slot": slot, "id": skill_id, "tick": _mp_fx_clock(), "delay": delay})
	while mp_fx_spawn_log.size() > 32:
		mp_fx_spawn_log.pop_front()
	if path == "" or body == null or room == null or not room.has_node("Objects"):
		return
	var tex: Texture2D = mp_fx_tex(skill_id)      # cache (voorgeladen in setup_coop); geen load() bij de first-cast
	if tex == null:
		return
	var n := MpSkillRulesC.fx_frames(skill_id)
	var fw := MpSkillRulesC.fx_frame_w(skill_id, tex.get_width())
	var fh := tex.get_height()
	var d := {"sheet": path, "cell": [fw, fh], "frames": n, "ms": MpSkillRulesC.FX_MS, "anchor": [fw / 2, fh]}
	var fx := SomFx.oneshot(room.get_node("Objects"), d, body.position, "MpSkillFx", Color(1, 1, 1, 0.8))
	if fx is Sprite2D:
		var face: Vector2i = body.facing if "facing" in body else Vector2i(1, 0)
		(fx as Sprite2D).flip_h = MpSkillRulesC.fx_mirror(skill_id, face)


func _mp_ok(hero: Dictionary, sk: Dictionary) -> String:
	return "%s uses %s!" % [str(hero.get("name", "")), str(sk.get("naam", sk.get("id", "")))]


func _mp_cast_spell(slot: int, hero: Dictionary, sk: Dictionary) -> String:
	var sp := MpSkillRulesC.spell_dict(sk)
	var eff := MpSkillRulesC.effect(sk)
	var rule := MpSkillRulesC.target_rule(sk)
	var from := _mp_body_pos(slot)
	var hid := str(_coop_slots[slot])
	var cls := MpSkillRulesC.class_of(hero)
	# Klasse-vertegenwoordiger voor SpellRules.factor (priest → lotte ×1,3); is_hero false: geen solo-koopmantoken in MP.
	var cs := hero.duplicate()
	cs["id"] = str(MpSkillRulesC.FACTOR_ID.get(cls, str(hero.get("id", ""))))
	var caster := {"s": cs, "is_hero": false, "buffs": []}
	if str(sp["type"]) == "heal":
		var tgts: Array[int] = []
		if rule == "alle_levende_helden":
			var r := MpSkillRulesC.radius(sk)
			var any_wounded := false
			for s2 in mp_party_slots():
				var p := _mp_body_pos(s2)
				if p != Vector2.INF and p.distance_to(from) <= r:
					tgts.append(s2)
					var h2 := _mp_hero(s2)
					if int(h2["hp"]) < int(h2["max_hp"]):
						any_wounded = true
			if not any_wounded:
				return SomData.TXT_NO_WOUNDED
		else:
			var low := _mp_lowest_slot()
			if low < 0:
				return SomData.TXT_NO_WOUNDED
			tgts.append(low)
		_mp_pay_spell(slot, hero, sk)
		var amt := roundi(DamageCalc.spell_base(caster, sp, {}))
		for s3 in tgts:
			var got := PartyActions.restore(_mp_hero(s3), amt, 0)
			_page_note_heal(hid, int(got.x))
		return _mp_ok(hero, sk)
	var targets: Array = []
	if rule == "alle_vijanden":
		targets = _mp_enemies_within(from, MpSkillRulesC.radius(sk))
	else:
		var t := _mp_single_target(slot, from, MpSkillRulesC.SPELL_RANGE_PX)
		if t != null:
			targets.append(t)
	if targets.is_empty():
		return SomData.TXT_NO_TARGET
	_mp_pay_spell(slot, hero, sk)
	for m in targets:
		if not is_instance_valid(m) or not enemies.has(m):
			continue
		var amt := DamageCalc.spell_base(caster, sp, {"s": enemies[m]["data"]})
		last_attacker = hid
		_pending_chain_step = -2
		damage_enemy(m, maxi(1, roundi(amt * rng.randf_range(0.9, 1.1))), Vector2i.ZERO, true, 1, 0,
				Color(1, 1, 1), 1.0, SomStaggerData.KIND_SPELL)
		if eff.has("slow_ticks") and enemies.has(m) and not enemies[m].has("golem"):
			enemies[m]["sig_slow"] = int(eff["slow_ticks"])
	return _mp_ok(hero, sk)


func _mp_pay_spell(slot: int, hero: Dictionary, sk: Dictionary) -> void:
	hero["mp"] = int(hero["mp"]) - MpSkillRulesC.mp_cost(sk)
	# O-4: één gedeelde spreuk-cooldown (TEMPORARY ASSUMPTION 60 ticks); een langere skill-CD zou winnen.
	_mp_st(slot)["spell_cd"] = maxi(MpSkillRulesC.SPELL_CD_TICKS, MpSkillRulesC.cooldown_ticks(sk))


func _mp_pay_meter(slot: int) -> void:
	_mp_st(slot)["meter_ticks"] = 0
	# Techniek zet de slag-lock zoals een gewone slag (P5b §4), zodat hij niet sneller cyclet.
	_coop_swing_lock[slot] = maxf(float(_coop_swing_lock.get(slot, 0.0)), COOP_MIN_SWING_LOCK)


func _mp_strike_dir(from: Vector2, m: Node) -> Vector2i:
	var away := center_of(m) - from
	return Vector2i(signi(roundi(away.x)), 0) if absf(away.x) >= absf(away.y) else Vector2i(0, signi(roundi(away.y)))


func _mp_cast_technique(slot: int, hero: Dictionary, sk: Dictionary) -> String:
	var id := str(sk.get("id", ""))
	var eff := MpSkillRulesC.effect(sk)
	var rule := MpSkillRulesC.target_rule(sk)
	var hid := str(_coop_slots[slot])
	var body := _coop_body(slot)
	if body == null:
		return SomData.TXT_NO_TARGET
	var from := _mp_body_pos(slot)
	var mult := float(eff.get("mult", 1.0))
	var knock := int(eff.get("knockback_tegels", 1))
	var atk := float(GameState.effective_stat(hero, "atk"))
	match rule:
		"zelf":
			_mp_pay_meter(slot)
			_mp_st(slot)["bulwark"] = int(eff.get("duur_ticks", 180))
			return _mp_ok(hero, sk)
		"vijanden_in_radius":
			var hit := _mp_enemies_within(from, MpSkillRulesC.radius(sk))
			if hit.is_empty():
				return SomData.TXT_NO_TARGET
			_mp_pay_meter(slot)
			for m in hit:
				enemies[m]["mp_taunt"] = {"slot": slot, "until": _mp_tick + int(eff.get("duur_ticks", MpSkillRulesC.TAUNT_TICKS))}
				var page_fight: Variant = enemies[m].get("page_warden", null)
				if page_fight != null and page_threat != null:
					page_threat.taunt(slot, _threat_tick())
			return _mp_ok(hero, sk)
		"rondom", "rondom_doel", "vijanden_rond_doel":
			var center := from
			if rule != "rondom":
				var t := _mp_single_target(slot, from, MpSkillRulesC.SPELL_RANGE_PX)
				if t == null:
					return SomData.TXT_NO_TARGET
				center = center_of(t)
			var hit2 := _mp_enemies_within(center, MpSkillRulesC.radius(sk))
			if hit2.is_empty():
				return SomData.TXT_NO_TARGET
			_mp_pay_meter(slot)
			for m in hit2:
				if not enemies.has(m):
					continue
				last_attacker = hid
				var e: Dictionary = enemies[m]
				damage_enemy(m, physical_damage(atk, float(e["def"]), mult, rng), _mp_strike_dir(from, m), true, knock)
			return _mp_ok(hero, sk)
	# doel "1": de bestaande drie cleaven over het slagpad (_land, kijkrichting); de nieuwe vier strikt één doel (O-5).
	var zone: Array = []
	for m in enemies.keys():
		if is_instance_valid(m) and _enemy_in_attack_reach(hid, body, m):
			zone.append(m)
	if zone.is_empty():
		return SomData.TXT_NO_TARGET
	if not MpSkillRulesC.STRICT_SINGLE.has(id):
		_mp_pay_meter(slot)
		chain_reset(hid)
		_colo_land(hid, body, mult)
		return _mp_ok(hero, sk)
	var target: Node = null
	var bd := 1e9
	for m in zone:
		var d := center_of(m).distance_to(from)
		if d < bd:
			bd = d
			target = m
	_mp_pay_meter(slot)
	chain_reset(hid)
	var e2: Dictionary = enemies[target]
	var dir := Vector2i(body.facing) if "facing" in body else _mp_strike_dir(from, target)
	last_attacker = hid
	# damage_enemy (KIND_NONE) doet al een kale interrupt(); vang de gele Caster-WINDUP daarvóór.
	var colo_ctl_windup := false
	if _colo_host() and str(e2.get("colo_arch", "")) == "caster" and e2.has("tg"):
		var tg_pre: TelegraphAttack = e2["tg"]
		colo_ctl_windup = tg_pre.in_windup() and _telegraph_interruptible(tg_pre.attack_id())
	damage_enemy(target, physical_damage(atk, float(e2["def"]), mult, rng), dir, true, knock)
	if enemies.has(target):
		e2 = enemies[target]
		var fill := int(eff.get("stagger_vulling", 0))
		var fill_mult := float(eff.get("stagger_vulling_mult", 0.0))
		if (fill > 0 or fill_mult > 0.0) and not e2.has("golem"):
			var fm := 1.0 if fill > 0 else MpSkillRulesC.OVERLOAD_FILL_MULT
			if SomStagger.apply_hit(e2, target, e2["data"], SomStaggerData.KIND_FINISHER, fm):
				SomStagger.enter_wankel(e2)
				var tg_broke := false
				if e2.has("tg"):
					tg_broke = _colo_tg_interrupt(target, e2)
				# Windup was al weg door damage_enemy: toch één Control-event, geen dubbel als interrupt nog lukte.
				if colo_ctl_windup and not tg_broke:
					colo_windup_interrupted.emit(target)
				e2["tele"] = 0.0
		if eff.has("slow_ticks") and not e2.has("golem"):
			e2["sig_slow"] = int(eff["slow_ticks"])
	if str(eff.get("daarna", "")) == "gratis_dodge_terug":
		var away := from - center_of(target)
		if try_active_dodge(hid, away if away.length_squared() > 0.01 else Vector2(-Vector2(dir)), true):
			_dodge_cd_ticks[hid] = MpSkillRulesC.EVASIVE_DODGE_CD_TICKS     # alleen bij een geslaagde dodge
	return _mp_ok(hero, sk)


# --- 5b-1 AI (P5b §8): AI-stoelen roepen dezelfde mp_cast aan; alleen arena.rng. ---
func _mp_ai_cast(slot: int) -> void:
	var hero := _mp_hero(slot)
	if hero.is_empty() or int(hero.get("hp", 0)) <= 0 or _coop_input_blocked(slot):
		return
	var st := _mp_st(slot)
	var from := _mp_body_pos(slot)
	if from == Vector2.INF:
		return
	var have := MpSkillRulesC.unlocked_ids(hero)
	var role := MpSkillRulesC.role_of_hero(hero)
	var cls := MpSkillRulesC.class_of(hero)
	var meter_full := int(st["meter_ticks"]) >= MpSkillRulesC.METER_FULL_TICKS
	var spell_ok := int(st["ai_spell_cd"]) <= 0 and int(st["spell_cd"]) <= 0
	var near: Node = nearest_enemy(from, MpSkillRulesC.SPELL_RANGE_PX)
	var tele := near != null and _enemy_telegraphing(near)
	var picks: Array[String] = []
	match role:
		"tank":
			if meter_full:
				if have.has("uitdaging") and near != null and _mp_enemy_targets_non_tank(near) \
						and not _mp_enemies_within(from, 64.0).is_empty():
					picks.append("uitdaging")
				if have.has("bolwerk") and tele:
					picks.append("bolwerk")
				if _mp_enemies_within(from, 36.0).size() >= 2:
					picks.append("aardespleet")
				if _mp_enemies_within(from, 30.0).size() >= 2:
					picks.append("wervelslag")
				picks.append("schildstoot")
		"heal":
			if spell_ok:
				var low := _mp_lowest_slot()
				if low >= 0:
					var lh := _mp_hero(low)
					if float(lh["hp"]) / maxf(1.0, float(lh["max_hp"])) < MpSkillRulesC.AI_HEAL_BELOW:
						var wounded := 0
						for s2 in mp_party_slots():
							var h2 := _mp_hero(s2)
							var p := _mp_body_pos(s2)
							if p != Vector2.INF and p.distance_to(from) <= 96.0 \
									and float(h2["hp"]) / maxf(1.0, float(h2["max_hp"])) < MpSkillRulesC.AI_HEAL_BELOW:
								wounded += 1
						if wounded >= 2:
							picks.append("glans")
						picks.append("grote_genezing")
						picks.append("genees")
			if meter_full:
				picks.append("staafstoot")
		"control":
			if spell_ok and near != null:
				if tele:
					picks.append("bevriezen")
				if _mp_enemies_within(from, MpSkillRulesC.SPELL_RANGE_PX).size() >= 2:
					picks.append("bliksem")
				if rng.randf() < MpSkillRulesC.AI_DAMAGE_SPELL_CHANCE:
					picks.append("vuurbal")
					picks.append("vuur")
				else:
					st["ai_spell_cd"] = MpSkillRulesC.AI_SPELL_CD_TICKS      # mislukte worp = ook ritme (zoals solo)
			if meter_full:
				picks.append("vonkstoot")
		"dps":
			if cls == "archer":
				if meter_full and near != null:
					if tele and have.has("ontwijkschot"):
						picks.append("ontwijkschot")
					picks.append("pijlenregen")
					picks.append("pijlsalvo")
					picks.append("pinpijl")
					picks.append("scherpschot")
			else:
				if spell_ok and near != null:
					if _mp_enemies_within(from, MpSkillRulesC.SPELL_RANGE_PX).size() >= 2:
						picks.append("storm")
					if rng.randf() < MpSkillRulesC.AI_DAMAGE_SPELL_CHANCE:
						picks.append("bliksemflits")
						picks.append("vonk")
					else:
						st["ai_spell_cd"] = MpSkillRulesC.AI_SPELL_CD_TICKS
				if meter_full and not chain_wants_followup(str(_coop_slots.get(slot, ""))):
					if _mp_enemies_within(from, 32.0).size() >= 2:
						picks.append("prismaring")
					picks.append("overbelasting")
	for id in picks:
		if not have.has(id):
			continue
		var sk := MpSkillRulesC.skill(cls, id)
		if MpSkillRulesC.is_spell(sk) and int(hero.get("mp", 0)) < MpSkillRulesC.mp_cost(sk):
			continue
		var res := mp_cast(slot, id)
		if res == _mp_ok(hero, sk):
			if MpSkillRulesC.is_spell(sk):
				st["ai_spell_cd"] = MpSkillRulesC.AI_SPELL_CD_TICKS
			return


## Doel van de vijand is een stoel die geen tank is (klasse, niet story-id).
func _mp_enemy_targets_non_tank(m: Node) -> bool:
	if m == null or not enemies.has(m):
		return false
	var tid := str(enemies[m].get("target", ""))
	if tid == "":
		return false
	var s := _mp_slot_of_id(tid)
	return s >= 0 and MpSkillRulesC.role_of_hero(_mp_hero(s)) != "tank"


# --- MP-split fase 9b: paper-doll-avatar in de run (P9_INTEGRATIE.md §1.2-1.4, §4) ---------------------------------
# Alleen met MP-stoelen (mp_seats_live()). Solo, Classic en LAN-co-op komen hier nooit: _pd_seats blijft leeg en elke
# _pd_*-hulp geeft null/false, zodat de bestaande paden ongewijzigd lopen.
# Host-authoritatief: elke peer bouwt dezelfde look uit de roster-look (16 bytes) + GameState.mp.seat_hero(slot)
# (klasse, equip). Geen draad (VERSION_ONLINE blijft 2, geen snapshot-staart; dat is 9c). De gast leidt af uit de
# bestaande snapshot: lopen (positieverschil), hurt (HP-daling), downed/ko/opstaan (FLAG_DOWN, FLAG_BLEED_DONE) en
# skills (bestaande FX-nibble, _mp_fx_guest_edge). Aanvalsketen, zware slag, dodge en Bulwark-guard van een ANDERE stoel
# ziet de gast pas met de optionele anim-staart van 9c.
# Timing (hit_frame, ms, i-frames, swing-lock) blijft de bestaande def per base_hero: alleen de textuur wisselt.
# TEMPORARY ASSUMPTIONs (niet door Dennis besloten): geen gear-tiers zichtbaar (hub-look, wapen per klasse, schild bij
# Warrior); AI-stoel-herkenning niet ontworpen (MpPaperdollSeat.AI_KEEP_TINT houdt de bestaande tint, omkeerbaar).

## slot -> MpPaperdollSeat (één set per stoel, overleeft een wissel mens <-> AI).
var _pd_seats: Dictionary = {}
## Loopsprite van de lokale speler (gecachet: _pd_tick leest per frame alleen deze verwijzing).
var _pd_player_sprite: Sprite2D = null
## Tests/diagnose.
var pd_skill_plays := 0
const PD_EXTRA_POSES := ["SomSkillAnim", "SomHeavyCharge"]
const PD_CHARGE_TINT := [Color(1, 1, 1), Color(1.25, 1.15, 0.85), Color(1.5, 1.3, 0.7)]


## Lichaam van een stoel-held-id in MP (CoopAvatar, AI-SomAlly of de speler); eigen stoel wint bij dubbele klasse,
## daarna de laagste stoel. Geen allocaties (wordt in de vijand-AI per tick gebruikt via body_of).
func _pd_seat_body(id: String) -> Node2D:
	var seat: int = GameState.mp.seat_of_id(id)
	if seat < 0:
		var best := Protocol.MAX_PLAYERS
		for k in _coop_slots:
			if int(k) < best and str(_coop_slots[k]) == id:
				best = int(k)
		if best < Protocol.MAX_PLAYERS:
			seat = best
	if seat < 0:
		return null
	return _coop_body(seat)


func _pd_register(slot: int, cid: String, look_blob: PackedByteArray) -> void:
	if not mp_seats_live() or slot < 0:
		return
	var seat: MpPaperdollSeatC = _pd_seats.get(slot)
	var has_blob := look_blob.size() == AvatarBlob.BYTE_COUNT
	if seat == null or has_blob:
		var h: Dictionary = GameState.mp.seat_hero(slot)
		var cls := str(h.get("mp_class", ""))
		if cls == "":
			cls = MpPaperdollLookC.class_of(cid)
		if cls == "":
			return
		var eq: Variant = h.get("equip", {})
		var look := MpPaperdollLookC.look_for_seat(look_blob if has_blob else PackedByteArray(), cls,
				eq if eq is Dictionary else {})
		if seat == null:
			seat = MpPaperdollSeatC.new()
			_pd_seats[slot] = seat
		seat.configure(slot, cls, look)
	seat.ai_seat = _seat_is_ai(slot)
	_pd_attach(slot)


## Arena verdwijnt (vloerwissel, sessie-einde, tests): wacht op de eigen bake-taken (WorkerThreadPool-eis; anders
## draait een taak door op een script dat al vrijgegeven kan zijn). Na de eerste vloer zijn het cache-hits (geen taak).
func _pd_finish_bakes() -> void:
	for slot in _pd_seats:
		var seat: MpPaperdollSeatC = _pd_seats[slot]
		seat.finish()
	MpPaperdollSeatC.wait_orphans()


func _pd_drop(slot: int) -> void:
	var seat: MpPaperdollSeatC = _pd_seats.get(slot)
	if seat != null:
		seat.release()
	_pd_seats.erase(slot)


## Koppelt de set aan het huidige lichaam van de stoel (ook na een wissel mens <-> AI: zelfde set, geen nieuwe bake).
func _pd_attach(slot: int) -> void:
	var seat: MpPaperdollSeatC = _pd_seats.get(slot)
	var b: Node2D = _coop_body(slot)
	if seat == null or b == null:
		return
	if b == player:
		var spr: Variant = player.get("sprite")
		_pd_player_sprite = spr as Sprite2D if spr is Sprite2D else null
		_pd_apply_player(seat)
	elif b is CoopAvatar:
		(b as CoopAvatar).set_paperdoll(seat)
	elif b is SomAlly:
		b.set_paperdoll(seat)


## Lokale speler: player.zet_sheet(gebakken walk) zodra de set klaar is; player.gd animeert zelf (5 kolommen).
func _pd_apply_player(seat: MpPaperdollSeatC) -> void:
	if not seat.ready or _pd_player_sprite == null or not player.has_method("zet_sheet"):
		return
	if _pd_player_sprite.texture != seat.walk:
		player.zet_sheet(seat.walk)
	_pd_player_sprite.modulate = Color.WHITE     # de paper-doll draagt de look; geen placeholder-tint meer


## Per frame (_process): set klaar? -> loopsprite wisselen; loopkolom uit het positieverschil. Geen allocaties.
func _pd_tick() -> void:
	for slot in _pd_seats:
		var seat: MpPaperdollSeatC = _pd_seats[slot]
		var b: Node2D = _coop_body(slot)
		if b == null:
			seat.poll()
			continue
		_pd_loops(int(slot), seat, b)       # MP fase 9c: guard / revive_channel (lus); uit = geen werk
		if b == player:
			seat.poll()
			if seat.ready and _pd_player_sprite != null and _pd_player_sprite.texture != seat.walk:
				_pd_apply_player(seat)
		elif b is CoopAvatar:
			var av := b as CoopAvatar
			if av.pd != seat:
				seat.ai_seat = _seat_is_ai(int(slot))
				av.set_paperdoll(seat)
			else:
				av.pd_tick()
		elif b is SomAlly:
			if b.pd != seat:
				b.set_paperdoll(seat)
			else:
				b.pd_tick()


## Set van een lichaam (speler = eigen stoel, CoopAvatar, AI-SomAlly); null buiten MP of zonder set.
func _pd_of(n: Node) -> MpPaperdollSeatC:
	if _pd_seats.is_empty() or n == null or not is_instance_valid(n):
		return null
	var slot := -1
	if n == player:
		slot = coop_local_slot
	elif n is CoopAvatar:
		slot = (n as CoopAvatar).slot
	elif n is SomAlly:
		slot = int(n.seat_slot)
	return _pd_seats.get(slot)


## Paper-doll-overlay op lichaam n (SomFx.pd_anim). ms leeg = de P7-tijden (MpPaperdollLook.FRAMES). null = geen set of
## sheet nog niet gebakken: de aanroeper valt terug op het bestaande pad.
func _pd_pose(n: Node2D, anim: String, anim_name: String, ms := [], loop := false) -> Node:
	var seat := _pd_of(n)
	if seat == null:
		return null
	var t := seat.tex(anim)
	if t == null:
		return null
	var fr := MpPaperdollSeatC.frames_for(seat.effective_anim(anim), SomFx.dir_index(n.facing))
	if fr.is_empty():
		return null
	if SomFx.HELD_POSES.has(anim_name):
		_pd_clear_extra(n)
	var lf := 0
	if loop:
		lf = maxi(0, int((MpPaperdollLook.FRAMES.get(anim, {}) as Dictionary).get("loop_from", 0)))
	return SomFx.pd_anim(n, t, int(fr["hf"]), int(fr["vf"]), fr["seq"], ms if not ms.is_empty() else fr["ms"], anim_name, loop, lf)


## Ruimt de MP-only overlays (skill, heavy_charge) op vóór een held-pose; lichaam terug als er niets meer loopt.
func _pd_clear_extra(n: Node) -> void:
	for nm in PD_EXTRA_POSES:
		var c := n.get_node_or_null(nm)
		if c is SomFx.Anim:
			(c as SomFx.Anim).finish_now()
			c.free()


func _pd_busy(n: Node) -> bool:
	for nm in SomFx.HELD_POSES:
		if n.get_node_or_null(nm) != null:
			return true
	return n.get_node_or_null("SomKO") != null


## Slag-textuur: stap 0/1/2 -> hit1/hit2/finisher van de familie van de stoel, zware slag -> heavy_release.
func _pd_attack_tex(n: Node2D, step: int, heavy: int) -> Texture2D:
	var seat := _pd_of(n)
	if seat == null:
		return null
	_pd_clear_extra(n)
	var anim := "hit1"
	if heavy > 0:
		anim = "heavy_release"
	elif step == SomChainData.STEP_HIT2:
		anim = "hit2"
	elif step == SomChainData.STEP_FINISHER:
		anim = "finisher"
	return seat.tex(anim)


## Host: hurt (of guard_hit bij actieve Bulwark) op het lichaam van held id. false = niet afgehandeld.
func _pd_hurt(id: String) -> bool:
	if _pd_seats.is_empty():
		return false
	var n := node_of(id)
	var anim := "hurt"
	var slot := _mp_slot_of_id(id)
	if _mp_state.has(slot) and int((_mp_state[slot] as Dictionary).get("bulwark", 0)) > 0:
		anim = "guard_hit"
	var seat := _pd_of(n)
	if seat != null:
		seat.note_hurt(anim == "guard_hit")     # MP fase 9c: exacte treffer voor de anim-staart
	return _pd_pose(n, anim, "SomHurtAnim", [int(SomData.HURT_TIME * 1000.0)]) != null


## Gast zonder 9c-staart (oude host): hurt-flits afgeleid uit een HP-daling in de snapshot (kent Bulwark niet).
func _pd_guest_hurt(body: Node2D) -> void:
	if _pd_seats.is_empty() or body == null or body.get_node_or_null("SomKO") != null:
		return
	_pd_pose(body, "hurt", "SomHurtAnim", [int(SomData.HURT_TIME * 1000.0)])


## Downed (lus) / ko (BLEED_DONE, statisch) aan; uit = revive_getup één keer. false = geen set: oude set_ko-pad.
func _pd_set_down(body: Node2D, slot: int, on: bool, flags := -1) -> bool:
	var seat := _pd_of(body)
	if seat == null:
		return false
	var was := body.get_node_or_null("SomKO") != null
	if on:
		var fl := flags
		if fl < 0:
			fl = int((_coop_down.get(slot, {}) as Dictionary).get("flags", 0))
		var anim := "ko" if (fl & Protocol.FLAG_BLEED_DONE) != 0 else "downed"
		var t := seat.tex(anim)
		if t == null:
			return false
		var fr := MpPaperdollSeatC.frames_for(anim, 0)
		_pd_charge_stop(body)
		SomFx.set_ko_loop(body, t, fr["seq"], fr["ms"], true)
		return true
	if not was:
		return true
	SomFx.set_ko_loop(body, null, [], [], false)
	# opstaan: één keer revive_getup. Als SomHurtAnim (held-pose): een klap meteen daarna vervangt hem, zoals hurt.
	_pd_pose(body, "revive_getup", "SomHurtAnim")
	return true


## heavy_charge als lus zodra het opladen echt begint (SomHeavyData.charging); niveau 1/2 = tint (P7 §5, geen frames).
## Start nooit over een lopende slag/hurt/dodge heen (treffer-timing blijft van de slag).
func _pd_charge(id: String, n: Node2D) -> void:
	if not heavy_charging(id):
		return
	_pd_charge_show(n, heavy_level(id))


## heavy_charge-lus met niveau-tint (host uit heavy_hold, gast uit de anim-staart). Geen set: niets.
func _pd_charge_show(n: Node2D, level: int) -> void:
	var seat := _pd_of(n)
	if seat == null:
		return
	var c := n.get_node_or_null("SomHeavyCharge") as Sprite2D
	if c == null:
		if _pd_busy(n) or n.get_node_or_null("SomSkillAnim") != null:
			return
		c = _pd_pose(n, "heavy_charge", "SomHeavyCharge", [], true) as Sprite2D
		if c == null:
			return
	elif c is SomFx.Anim:
		var a := c as SomFx.Anim
		var dir := SomFx.dir_index(n.facing)
		var want := dir * 4
		if int(a.seq[0]) != want:
			for i in a.seq.size():
				a.seq[i] = want + i
			a.frame = int(a.seq[a.index])
	c.modulate = PD_CHARGE_TINT[clampi(level, 0, PD_CHARGE_TINT.size() - 1)]


func _pd_charge_stop(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	var c := n.get_node_or_null("SomHeavyCharge")
	if c is SomFx.Anim:
		(c as SomFx.Anim).finish_now()
		c.free()


## Skill -> lichaamsanimatie (data/mp/skill_anims.json) op host en gast. Breekt nooit een lopende slag/hurt/dodge af
## (dan zou de treffer van die slag te vroeg vallen); puur visueel.
## Guard/victory (FRAMES.loop_from >= 0) lopen door via Anim.loop_from (wind-up één keer, daarna de lus).
func _pd_skill(body: Node2D, skill_id: String) -> void:
	if _pd_of(body) == null or _pd_busy(body):
		return
	_pd_clear_extra(body)
	var anim := MpPaperdollSeatC.skill_anim(skill_id)
	var lf := int((MpPaperdollLook.FRAMES.get(anim, {}) as Dictionary).get("loop_from", -1))
	if _pd_pose(body, anim, "SomSkillAnim", [], lf >= 0) != null:
		pd_skill_plays += 1


# --- MP-split fase 9c: optionele anim-staart in de snapshot (P9_INTEGRATIE.md §1.5) ---------------------------------
# Host: vult per stoel de actie (slag/zware slag/dodge + volgnummer), opladen, Bulwark-guard, revive_channel en exacte
# treffers uit de authoritatieve staat (NetCodec.ANIM_WIRE_BYTES, layout daar). Gast: speelt die af in het 9b-pad
# (_pd_*); zonder staart (oude host) blijft alles zoals in 9b. Solo/Classic/LAN: _pd_seats leeg, nooit een staart.
## Gast: de laatste snapshot droeg een anim-staart (dan komt de skill-lichaamsanimatie uit de staart).
var _pd_tail_live := false
const PD_LOOP_GUARD := "SomGuardAnim"
const PD_LOOP_CHANNEL := "SomReviveChannel"
## Tests/diagnose (gast): afgespeelde acties en treffers uit de staart.
var pd_tail_acts := 0
var pd_tail_hurts := 0


## Host: actie-soort van een slag (stap 0/1/2 of zware slag) voor de staart.
func _pd_note_act(n: Node2D, step: int, heavy: int) -> void:
	var seat := _pd_of(n)
	if seat == null:
		return
	var kind := Codec.ANIM_ACT_HIT1
	if heavy > 0:
		kind = Codec.ANIM_ACT_HEAVY_RELEASE
	elif step == SomChainData.STEP_HIT2:
		kind = Codec.ANIM_ACT_HIT2
	elif step == SomChainData.STEP_FINISHER:
		kind = Codec.ANIM_ACT_FINISHER
	seat.note_act(kind)


## Host: klasse-skill op positie idx (1..5) van deze stoel (zelfde idx als de FX-nibble).
func _pd_note_skill(slot: int, idx: int) -> void:
	var seat: MpPaperdollSeatC = _pd_seats.get(slot)
	var kind := Codec.anim_kind_for_skill(idx)
	if seat != null and kind != Codec.ANIM_ACT_NONE:
		seat.note_act(kind)


func _pd_note_dodge(n: Node2D) -> void:
	var seat := _pd_of(n)
	if seat != null:
		seat.note_act(Codec.ANIM_ACT_DODGE)


## Host: Bulwark actief op deze stoel (zelfde bron als _mp_bulwark_mult / _pd_hurt).
func _pd_host_guard(slot: int) -> bool:
	var st: Variant = _mp_state.get(slot)
	return st is Dictionary and int((st as Dictionary).get("bulwark", 0)) > 0


## Host: deze stoel kanaliseert een revive (zelfde regel als FLAG_CHANNEL in CoopRevive.write_flags).
func _pd_host_channel(slot: int) -> bool:
	var row: Variant = _coop_down.get(slot)
	return row is Dictionary and int((row as Dictionary).get("channel_ticks", 0)) > 0 \
			and not CoopRevive.row_down(row as Dictionary)


## Host: anim-staat van één stoel voor de optionele staart. Rijdt mee op de _mp_wire_seats-rij ("anim"); NetCodec
## schrijft hem als aparte staart ná het mp_seats-blok (de 3-byte-stoelrecords blijven gelijk voor oude decoders).
## coop_encode_snapshot blijft zo ongewijzigd. Alleen met paper-doll-stoelen (MP); solo/LAN: nooit.
func _pd_anim_row(slot: int) -> Dictionary:
	var hid := str(_coop_slots.get(slot, ""))
	var seat: MpPaperdollSeatC = _pd_seats.get(slot)
	var charge := 0
	if hid != "" and heavy_charging(hid):
		charge = 1 + clampi(heavy_level(hid), 0, 2)
	return {
		"kind": seat.act_kind if seat != null else Codec.ANIM_ACT_NONE,
		"seq": seat.act_seq if seat != null else 0,
		"charge": charge,
		"guard": _pd_host_guard(slot),
		"channel": _pd_host_channel(slot),
		"hurt_seq": seat.hurt_seq if seat != null else 0,
		"guard_hit": seat.hurt_guard if seat != null else false,
	}


## Gast: staart toepassen (na spelers/down-vlaggen). De eerste staart per stoel zet alleen de stand (geen oude
## animatie afspelen); daarna start een andere act-byte de actie en een ander hurt-volgnummer de treffer.
func _pd_apply_tail(rows: Array) -> void:
	for r in rows:
		var slot := int(r.get("slot", -1))
		var seat: MpPaperdollSeatC = _pd_seats.get(slot)
		var body: Node2D = _coop_body(slot)
		if seat == null or body == null:
			continue
		var act := int(r.get("act", 0))
		if seat.tail_act >= 0 and act != seat.tail_act and int(r.get("kind", 0)) != Codec.ANIM_ACT_NONE:
			_pd_guest_act(slot, body, int(r.get("kind", 0)))
		seat.tail_act = act
		var hs := int(r.get("hurt_seq", 0))
		if seat.tail_hurt >= 0 and hs != seat.tail_hurt:
			_pd_guest_tail_hurt(slot, body, bool(r.get("guard_hit", false)))
		seat.tail_hurt = hs
		seat.tail_guard = bool(r.get("guard", false))
		seat.tail_channel = bool(r.get("channel", false))
		var charge := int(r.get("charge", 0))
		if charge > 0 and body.get_node_or_null("SomKO") == null and not _pd_busy(body):
			_pd_charge_show(body, charge - 1)
		elif charge == 0:
			_pd_charge_stop(body)


## Gast: actie uit de staart afspelen (alleen beeld; de host deed de treffer). Set nog niet klaar: de story-sheet die
## de host ook toont, maar alleen als die al geladen is (geen load() midden in de run).
func _pd_guest_act(slot: int, body: Node2D, kind: int) -> void:
	var hid := str(_coop_slots.get(slot, ""))
	pd_tail_acts += 1
	var sidx := Codec.anim_skill_idx(kind)
	if sidx > 0:
		var sid := mp_skill_id_at(slot, sidx)      # zelfde klasse-lijst als de host (GameState.mp.seat_hero)
		if sid != "":
			_pd_skill(body, sid)
		return
	if kind == Codec.ANIM_ACT_DODGE:
		if _pd_pose(body, "dodge", "SomDodgeAnim", [int(SomData.DODGE_TIME * 1000.0)]) == null:
			var dt := pose_tex(hid, "dodge")
			if dt != null:
				SomFx.dodge_pose(body, dt, SomData.DODGE_TIME)
		return
	var heavy := 1 if kind == Codec.ANIM_ACT_HEAVY_RELEASE else 0
	var step := SomChainData.STEP_HIT1
	if kind == Codec.ANIM_ACT_HIT2:
		step = SomChainData.STEP_HIT2
	elif kind == Codec.ANIM_ACT_FINISHER or heavy > 0:
		step = SomChainData.STEP_FINISHER
	var def := _swing_anim_def(hid, step, heavy, true)
	var tex := _pd_attack_tex(body, step if heavy == 0 else -1, heavy)
	if tex == null and attack_texs.has(hid):
		tex = attack_tex_for(hid, def)
	if tex != null:
		SomFx.attack_anim(body, tex, def)


## Gast: exacte treffer uit de staart (hurt of guard_hit). Liggend: niets (zelfde regel als de host).
func _pd_guest_tail_hurt(slot: int, body: Node2D, guard_hit: bool) -> void:
	if body.get_node_or_null("SomKO") != null:
		return
	pd_tail_hurts += 1
	var ms := [int(SomData.HURT_TIME * 1000.0)]
	if _pd_pose(body, "guard_hit" if guard_hit else "hurt", "SomHurtAnim", ms) != null:
		return
	var ht := pose_tex(str(_coop_slots.get(slot, "")), "hurt")
	if ht != null:
		SomFx.hurt_pose(body, ht, SomData.HURT_TIME)


## Per frame: guard-lus (Bulwark) en revive_channel-lus. Host leest de authoritatieve staat, gast de staart.
## Uit en geen lus: alleen twee opzoekingen, geen allocaties.
func _pd_loops(slot: int, seat: MpPaperdollSeatC, b: Node2D) -> void:
	var guard := false
	var chan := false
	if coop_sim_host:
		guard = _pd_host_guard(slot)
		chan = _pd_host_channel(slot)
	else:
		guard = seat.tail_guard
		chan = seat.tail_channel
	if (guard or chan) and b.get_node_or_null("SomKO") != null:
		guard = false
		chan = false
	if guard or seat.guard_node != null:
		seat.guard_node = _pd_loop(b, seat, seat.guard_node, "guard", PD_LOOP_GUARD, guard)
	if chan or seat.channel_node != null:
		seat.channel_node = _pd_loop(b, seat, seat.channel_node, "revive_channel", PD_LOOP_CHANNEL, chan)


## Eén lus-overlay aan/uit. Start nooit over een lopende slag/hurt/dodge heen (SomFx._hero_anim zou die afronden en de
## treffer te vroeg laten vallen); tijdens zo'n pose of een skill-anim is de lus verborgen en loopt hij daarna door.
## De lus begint op loop_from van MpPaperdollLook.FRAMES (guard: f1-f3; het opheffen f0 speelt niet).
## 9c snijdt seq/ms vanaf loop_from (--mpanimtailtest pinnt seq[0] == dir * hframes + loop_from) en
## roept SomFx.pd_anim(..., loop=true) aan zonder Anim.loop_from (default 0, wrap op het al-afgesneden
## eerste frame). Het 9d-pad _pd_pose / _pd_skill geeft de volledige seq door plus Anim.loop_from;
## die twee paden niet mengen.
func _pd_loop(b: Node2D, seat: MpPaperdollSeatC, node: Node, anim: String, anim_name: String, on: bool) -> Node:
	var a: SomFx.Anim = null
	if node != null and is_instance_valid(node) and not node.is_queued_for_deletion() and node.get_parent() == b:
		a = node as SomFx.Anim
	if not on:
		if a != null:
			a.finish_now()
			a.free()
		return null
	var hidden := _pd_busy(b) or b.get_node_or_null("SomSkillAnim") != null
	var dir := SomFx.dir_index(b.facing)
	if a == null:
		if _pd_busy(b):
			return null
		var t := seat.tex(anim)
		if t == null:
			return null
		var fr := MpPaperdollSeatC.frames_for(seat.effective_anim(anim), dir)
		if fr.is_empty():
			return null
		var lf := maxi(0, int((MpPaperdollLookC.FRAMES.get(anim, {}) as Dictionary).get("loop_from", 0)))
		var seq: Array = (fr["seq"] as Array).slice(lf)
		var ms: Array = (fr["ms"] as Array).slice(lf)
		if seq.is_empty():
			return null
		a = SomFx.pd_anim(b, t, int(fr["hf"]), int(fr["vf"]), seq, ms, anim_name, true)
		a.set_meta("pd_loop_from", lf)
	else:
		var hf := a.hframes
		var lf := int(a.get_meta("pd_loop_from", 0))
		var want := (dir if a.vframes > 1 else 0) * hf + lf
		if int(a.seq[0]) != want:
			for i in a.seq.size():
				a.seq[i] = want + i
			a.frame = int(a.seq[a.index])
	a.visible = not hidden
	return a

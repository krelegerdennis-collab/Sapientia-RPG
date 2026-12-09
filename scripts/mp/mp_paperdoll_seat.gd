extends RefCounted
class_name MpPaperdollSeat
## MP-split fase 9b (P9_INTEGRATIE.md §1.2-1.4): de gebakken paper-doll-set van één stoel in de run.
## Eén object per stoel (niet per lichaam): bij een wissel mens <-> AI krijgt het nieuwe lichaam dezelfde set
## (cache-hit, geen nieuwe bake). Alleen voor MP-stoelen (SomArena.mp_seats_live()); solo raakt dit nooit.
##
## 60 fps-pad: bakken gebeurt op een WorkerThreadPool-taak (PaperDollBaker.bake_sheets_async). Zolang de set niet klaar
## is, houdt het lichaam zijn huidige (story-)sheet: de terugval. drive() alloceert niets per frame (alleen ints/floats en
## de al opgeslagen texturen); poll() kijkt alleen naar de taakstatus tot de taak klaar is.
##
## TEMPORARY ASSUMPTION (niet door Dennis besloten, P9 vraag 1): geen gear-tiers zichtbaar in de run. Look = hub-look,
##   wapen per klasse, schild bij Warrior (MpPaperdollLook.look_for_seat negeert `equip`).
## TEMPORARY ASSUMPTION (P9 vraag 2): AI-stoel-herkenning is NIET ontworpen. Minimaal en omkeerbaar: AI_KEEP_TINT houdt de
##   bestaande grijs-cyaan tint (SeatController.AI_TINT) op de paper-doll-loopsprite. Zet op false om de tint weg te laten.

const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")
const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const MapSprite := preload("res://scripts/map_sprite.gd")
const SeatCtrl := preload("res://scripts/coop/seat_controller.gd")

const SKILL_ANIMS_PATH := "res://data/mp/skill_anims.json"
## TEMPORARY ASSUMPTION (vraag 2, niet ontworpen): AI-stoelen houden de bestaande tint. Omkeerbaar met één regel.
const AI_KEEP_TINT := true
const DIR_ROW := {Vector2i.DOWN: 0, Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3}
## Loopcyclus van de 5-koloms kaart-sheet (MapSprite.walk_cycle(5)); kolom 0 = stilstaan. Zelfde stap als player.gd (8 px).
const WALK_CYCLE: Array[int] = [1, 2, 3, 4]
const WALK_STEP_PX := 8.0
## Frames zonder beweging voordat de avatar stil staat: de gast krijgt posities op 20 Hz (elke ~3 frames bij 60 fps).
const IDLE_GRACE_FRAMES := 8

## Tests: geen async-bake starten (de set blijft "aan het bakken" tot force_bake()).
static var hold_async := false
## Taken van vervangen sets: die moeten nog één keer gewacht worden (WorkerThreadPool-eis), zonder te blokkeren.
static var _orphan_tasks: Array[int] = []
static var _skill_doc: Dictionary = {}

var slot := -1
var class_id := ""
var look: Dictionary = {}
var key := ""
var ai_seat := false
var task := -1
var ready := false
## anim -> Texture2D (effectieve sheet na terugval; zie Look.resolve). Pas gevuld als de sheet echt bestaat.
var texs: Dictionary = {}
var walk: Texture2D = null
var walk_col := 0
var _walk_dist := 0.0
var _still := 0
var _last_pos := Vector2.INF

# --- MP fase 9c: animatiestaat voor de optionele snapshot-staart (NetCodec.ANIM_WIRE_BYTES) ---
## Host: laatste actie (NetCodec.ANIM_ACT_*) + volgnummer mod 16; exacte treffers (mod 8) + of het guard_hit was.
var act_kind := 0
var act_seq := 0
var hurt_seq := 0
var hurt_guard := false
## Gast: laatst geziene act-byte / hurt-volgnummer (-1 = nog niets gezien: de eerste staart start geen animatie).
var tail_act := -1
var tail_hurt := -1
var tail_guard := false
var tail_channel := false
## MP fase 11: lazy sheets (Look.LAZY_ANIM_CLASSES) die bij het eerste gebruik async gebakken worden. sheet -> taak-id (-1 = klaar/afgehandeld).
var _lazy_tasks: Dictionary = {}
## Lussen (guard, revive_channel) op het huidige lichaam; null = uit.
var guard_node: Node = null
var channel_node: Node = null


## Zet look + klasse. Geeft true als de set veranderde (nieuwe look-sleutel). Start de async-bake als niet alles al in de
## baker-cache staat (de hub bakt walk/attack/hurt/dodge/ko al; de rest is meestal ook al warm na de eerste vloer).
func configure(p_slot: int, p_class: String, p_look: Dictionary) -> bool:
	var k := Baker.look_key(p_look)
	slot = p_slot
	if k == key and p_class == class_id:
		return false
	release()
	class_id = p_class
	look = p_look.duplicate()
	key = k
	texs.clear()
	_lazy_tasks.clear()
	walk = null
	ready = false
	if _collect():
		return true
	if not hold_async:
		task = Baker.bake_sheets_async(look, Look.required_sheets(class_id))
	return true


## Niet-blokkerend: true op het moment dat de set klaar raakt.
func poll() -> bool:
	if ready:
		return false
	if not _orphan_tasks.is_empty():
		_drain_orphans()
	if task < 0:
		return false      # geen taak (hold_async, of de bake leverde niet alles): terugval blijft, geen werk per frame
	if not WorkerThreadPool.is_task_completed(task):
		return false
	WorkerThreadPool.wait_for_task_completion(task)
	task = -1
	return _collect()


## Tests / hub: synchroon bakken (nooit in de run aanroepen).
func force_bake() -> bool:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
	Baker.bake_sheets(look, Look.required_sheets(class_id))
	return _collect()


## Blokkerend: lopende taak afronden (arena-teardown, nooit per frame). De set wordt daarna klaar als alles er is.
func finish() -> void:
	for sheet in _lazy_tasks:
		if int(_lazy_tasks[sheet]) >= 0:
			WorkerThreadPool.wait_for_task_completion(int(_lazy_tasks[sheet]))
			_lazy_tasks[sheet] = -1
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		_collect()


static func wait_orphans() -> void:
	for t in _orphan_tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_orphan_tasks.clear()


## Laat een lopende taak los zonder te wachten (wordt later afgerond in poll()).
func release() -> void:
	for sheet in _lazy_tasks:
		if int(_lazy_tasks[sheet]) >= 0:
			_orphan_tasks.append(int(_lazy_tasks[sheet]))
	_lazy_tasks.clear()
	if task >= 0:
		_orphan_tasks.append(task)
		task = -1


## Textuur voor een animatie (sheet uit Look.resolve: cast is cast_swing, cast_bow of cast_caster), of null als die
## sheet nog niet gebakken is. Alleen bij gebeurtenissen aanroepen (niet per frame).
func tex(anim: String) -> Texture2D:
	var hit: Variant = texs.get(anim)
	if hit is Texture2D:
		return hit
	if key == "":
		return null
	var sheet := str(Look.resolve(anim, class_id)["sheet"])
	if sheet == "":
		return null
	var t := Baker.peek_key(key, sheet)
	if t == null and Look.is_lazy_anim(anim):
		# P11 lazy-bake: eerste gebruik start de bake (async, eenmalig per sheet); tot dan null = de aanroeper valt terug.
		_lazy_step(sheet)
		t = Baker.peek_key(key, sheet)
	if t != null:
		texs[anim] = t
	return t


## Start de async-bake van een lazy sheet (eenmalig), of rondt een klare taak af. Niet blokkerend. Geen taak in hold_async (tests).
func _lazy_step(sheet: String) -> void:
	if not _lazy_tasks.has(sheet):
		if hold_async or look.is_empty():
			return
		var tid_new := Baker.bake_sheets_async(look, PackedStringArray([sheet]))
		if tid_new >= 0:   # -1 = taak niet gestart: niet als klaar markeren, een volgende tex() probeert opnieuw
			_lazy_tasks[sheet] = tid_new
		return
	var tid := int(_lazy_tasks[sheet])
	if tid >= 0 and WorkerThreadPool.is_task_completed(tid):
		WorkerThreadPool.wait_for_task_completion(tid)
		_lazy_tasks[sheet] = -1


## Effectieve anim (na terugval) voor de frame-tabel.
func effective_anim(anim: String) -> String:
	return str(Look.resolve(anim, class_id)["anim"])


## Frame-reeks voor _hero_anim: {"hf", "vf", "seq", "ms"} voor (anim, richting). {} als de anim onbekend is.
## seq-indexen zijn rij * hframes + kolom, zoals Sprite2D.frame.
static func frames_for(anim: String, dir: int) -> Dictionary:
	var spec: Dictionary = Look.FRAMES.get(anim, {})
	if spec.is_empty():
		return {}
	var n := int(spec["frames"])
	var ms: Array = (spec["ms"] as Array).duplicate()
	var seq: Array = []
	match str(spec["axis"]):
		"rows":
			for i in n:
				seq.append(dir * n + i)
			return {"hf": n, "vf": 4, "seq": seq, "ms": ms}
		"cols":
			return {"hf": 4, "vf": 1, "seq": [dir], "ms": ms}
		_:
			for i in n:
				seq.append(i)
			return {"hf": n, "vf": 1, "seq": seq, "ms": ms}


## Per frame (via SomArena._pd_tick): wissel naar de gebakken loopsprite zodra die klaar is en kies de loopkolom uit het
## positieverschil (host én gast; lopen zit niet in de anim-staart van 9c). Geen allocaties.
func drive(sprite: Sprite2D, pos: Vector2, facing: Vector2i) -> bool:
	if sprite == null:
		return false
	if not ready:
		poll()
		if not ready:
			return false
	if sprite.texture != walk:
		sprite.texture = walk
		MapSprite.pas_toe(sprite)
		sprite.modulate = SeatCtrl.AI_TINT if (ai_seat and AI_KEEP_TINT) else Color.WHITE
	walk_tick(pos)
	MapSprite.zet_frame(sprite, int(DIR_ROW.get(facing, 0)), walk_col)
	return true


## Loopkolom uit de verplaatsing sinds de vorige aanroep (zelfde stap als player.gd: elke 8 px een kolom verder).
func walk_tick(pos: Vector2) -> int:
	if _last_pos == Vector2.INF:
		_last_pos = pos
	var d := pos.distance_to(_last_pos)
	_last_pos = pos
	if d > 0.05:
		_walk_dist += d
		_still = 0
	else:
		_still += 1
		if _still > IDLE_GRACE_FRAMES:
			_walk_dist = 0.0
	if _still > IDLE_GRACE_FRAMES:
		walk_col = 0
	else:
		walk_col = WALK_CYCLE[int(_walk_dist / WALK_STEP_PX) % WALK_CYCLE.size()]
	return walk_col


## Host (fase 9c): een nieuwe actie van deze stoel begint (slag, zware slag, dodge).
func note_act(kind: int) -> void:
	act_kind = kind
	act_seq = (act_seq + 1) % 16


## Host (fase 9c): exacte treffer op deze stoel (guard = Bulwark ving hem op: guard_hit).
func note_hurt(guard: bool) -> void:
	hurt_seq = (hurt_seq + 1) % 8
	hurt_guard = guard


## Skill -> lichaamsanimatie (data/mp/skill_anims.json). Onbekende skill: "cast".
static func skill_anim(skill_id: String) -> String:
	if _skill_doc.is_empty():
		_skill_doc = {"skills": {}}
		var f := FileAccess.open(SKILL_ANIMS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_skill_doc = parsed
	var skills: Dictionary = _skill_doc.get("skills", {})
	return str(skills.get(skill_id, _skill_doc.get("default", "cast")))


func _collect() -> bool:
	for anim in Look.REQUIRED_ANIMS:
		if tex(anim) == null:
			return false
	walk = texs["walk"]
	ready = true
	return true


static func _drain_orphans() -> void:
	var keep: Array[int] = []
	for t in _orphan_tasks:
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
		else:
			keep.append(t)
	_orphan_tasks = keep

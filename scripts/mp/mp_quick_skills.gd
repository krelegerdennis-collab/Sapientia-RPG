extends Control
## 5b-2 D-2 = A2 (Dennis 02-12 07:37): 2-3 snelknoppen naast Aanval om MP-klasse-skills te casten. Geen Ring.
## Alleen MP (SomArena.mp_ensure_quick_skills maakt deze node; solo nooit). Tik = SomArena.mp_request_cast
## (BTN_CAST + cast_idx); de host beslist. Dimmen = niet klaar volgens de (snapshot-)staat.
## Plaatsing: een boog links/boven van B, afgeleid van touch_controls.gd (a_center/b_center/button_radius,
## dus mee met touch_size en safe-insets). Tikvlak = zichtbare knop = UiTouch.TOUCH_MIN (25 × 25).
## Icoon = RPG ART-sheets (Dennis 02-12 10:02 ja, zoals doorgegeven door RPG FORGE):
## assets/ui/icons/mp_skills/<klasse>.png (80×16) + assets/ui/knop_mp_snel.png (50×25, 2 frames).
## Icoon voor cast_idx n op x=(n-1)*16 (n begint bij 1); 16×16 op (4, 4) in het 25×25-kader.
## Nearest-filtering, AtlasTexture-regio. Magenta "PH" blijft fallback als een texture ontbreekt.
## Bezetting: MpQuickLoadout (default = eerste 3 vrijgespeelde; wisselmenu op het titel-personagescherm).

const UiTouchC := preload("res://scripts/ui/ui_touch.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpQuickLoadoutC := preload("res://scripts/mp/mp_quick_loadout.gd")
const THEME := preload("res://assets/theme.tres")

const MAX_BUTTONS := 3
const SIZE := UiTouchC.TOUCH_MIN      # 25: zichtbaar = tikvlak
const GAP := 3.0
const PLACEHOLDER := Color(1.0, 0.0, 1.0)
const ICON_PX := 16
const SHEET_SIZE := Vector2(80, 16)
const KNOP_SIZE := Vector2(50, 25)
const FRAME_SIZE := Vector2(25, 25)
## LEESMIJ / RPG COMBAT: icoon n (cast_idx, 1-based) op x=(n-1)*16 in de 80×16-sheet.
const CAST_IDX_COUNT := 5
## knop_mp_snel.png: frame 0 normaal (x 0..24), frame 1 ingedrukt (x 25..49).
const FRAME_PRESSED_X := 25.0

const SHEETS := {
	"warrior": preload("res://assets/ui/icons/mp_skills/warrior.png"),
	"mage": preload("res://assets/ui/icons/mp_skills/mage.png"),
	"priest": preload("res://assets/ui/icons/mp_skills/priest.png"),
	"psytech": preload("res://assets/ui/icons/mp_skills/psytech.png"),
	"archer": preload("res://assets/ui/icons/mp_skills/archer.png"),
}
const KNOP := preload("res://assets/ui/knop_mp_snel.png")
## Icoon-slot in het 25×25-frame (RPG ART): 16×16 op (4, 4). Het skill-label komt eronder of ernaast,
## nooit over dit slot of over het magenta kader.
const ICON_POS := Vector2(4, 4)
const ICON_SIZE := Vector2(16, 16)
const LABEL_H := 8.0
const LABEL_GAP := 2.0

var arena: Node = null
## Laatste geplaatste knoppen: [{"rect": Rect2, "idx": int, "id": String}] (HUD-eenheden).
var buttons: Array = []
var tap_count := 0
## Hoe vaak refresh() liep (tests: mag niet elke _process stijgen).
var refresh_count := 0
## Ingedrukte knopindex (−1 = geen); toont frame 1 van knop_mp_snel.
var _held_i := -1
## Atlas-cache: "class:idx" -> AtlasTexture.
var _atlas_cache: Dictionary = {}
## Tests: deze klasse-id levert geen sheet (fallback PH). Leeg = uit.
var test_missing_class := ""


func _ready() -> void:
	name = "MpQuickSkills"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_to_group("touch_priority")
	add_to_group("touch_safe_inset")      # layout volgt refit()/insets, niet elke frame
	if arena != null and arena.has_signal("mp_quick_dirty"):
		if not arena.mp_quick_dirty.is_connected(_on_mp_quick_dirty):
			arena.mp_quick_dirty.connect(_on_mp_quick_dirty)
	refresh()
	visible = shown()


func _touch() -> Control:
	return arena.touch if arena != null and "touch" in arena else null


func _slot() -> int:
	return int(arena.coop_local_slot) if arena != null else -1


func _class_id() -> String:
	if arena == null or not arena.has_method("mp_local_hero"):
		return ""
	return MpSkillRulesC.class_of(arena.mp_local_hero())


## Sheet voor een klasse, of null (dan PH-fallback). test_missing_class slaat de preload over.
func sheet_for(class_id: String) -> Texture2D:
	if class_id == "" or class_id == test_missing_class:
		return null
	var tex: Variant = SHEETS.get(class_id, null)
	return tex if tex is Texture2D else null


func knop_tex() -> Texture2D:
	if test_missing_class == "*knop*":
		return null
	return KNOP


## Icoon-regio: cast_idx n (1..5) op x=(n-1)*16, 16×16.
static func icon_region(cast_idx: int) -> Rect2:
	if cast_idx < 1 or cast_idx > CAST_IDX_COUNT:
		return Rect2()
	return Rect2(float((cast_idx - 1) * ICON_PX), 0.0, float(ICON_PX), float(ICON_PX))


## Kaderframe in knop_mp_snel.png (LEESMIJ).
static func frame_region(pressed: bool) -> Rect2:
	return Rect2(FRAME_PRESSED_X if pressed else 0.0, 0.0, FRAME_SIZE.x, FRAME_SIZE.y)


func clear_atlas_cache() -> void:
	_atlas_cache.clear()


## AtlasTexture voor (klasse, cast_idx), of null als de sheet/regio ontbreekt.
func icon_atlas(class_id: String, cast_idx: int) -> AtlasTexture:
	var region := icon_region(cast_idx)
	var sheet := sheet_for(class_id)
	if sheet == null or region.size == Vector2.ZERO:
		return null
	if sheet.get_width() < int(region.end.x) or sheet.get_height() < int(region.end.y):
		return null
	var key := "%s:%d" % [class_id, cast_idx]
	if _atlas_cache.has(key):
		var cached: Variant = _atlas_cache[key]
		return cached if cached is AtlasTexture else null
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = region
	at.filter_clip = true
	_atlas_cache[key] = at
	return at


## Zichtbaar alleen in MP met de touch-HUD in beeld.
func shown() -> bool:
	var tc := _touch()
	if arena == null or not bool(arena.coop_mode) or not arena.mp_seats_live() or tc == null:
		return false
	return tc.is_visible_in_tree() and bool(tc.get_script().get("touch_mode"))


## Skill-ids (positie 1..5) die een knop krijgen: gekozen slots, anders de default eerste 3.
func entries() -> Array:
	var out: Array = []
	if arena == null or not arena.mp_seats_live():
		return out
	var hero: Dictionary = arena.mp_local_hero()
	if hero.is_empty():
		return out
	var uid := str(hero.get("uid", ""))
	var idxs: Array = MpQuickLoadoutC.resolved(uid, hero)
	for v in idxs:
		var idx := int(v)
		if idx <= 0:
			continue
		var id := MpQuickLoadoutC.skill_id_at(hero, idx)
		if id != "":
			out.append({"idx": idx, "id": id})
		if out.size() >= MAX_BUTTONS:
			break
	return out


## Knoprechthoeken in HUD-eenheden: Q1 links van B, Q2 boven/links van B, Q3 links van Q2 boven Q1.
func layout_rects(n: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var tc := _touch()
	if tc == null:
		return out
	var br := float(tc.button_radius) * 1.25      # B-tikvlak (touch_controls: straal × 1,25)
	var b: Vector2 = tc.position + tc.b_center()
	var q1 := Rect2(Vector2(b.x - br - GAP - SIZE, b.y - SIZE / 2.0), Vector2(SIZE, SIZE))
	var q2 := Rect2(Vector2(b.x - GAP - SIZE, b.y - br - GAP - SIZE), Vector2(SIZE, SIZE))
	# ook vrij van het KERN-tikvlak boven A (altijd meegerekend, ook als KERN in deze kamer verborgen is)
	var kern_hit: Rect2 = UiTouchC.hit_rect(tc.kern_rect(), 4.0)
	kern_hit.position += tc.position
	q2.position.x = minf(q2.position.x, kern_hit.position.x - GAP - SIZE)
	var q3 := Rect2(Vector2(q2.position.x - GAP - SIZE, q1.position.y - GAP - SIZE), Vector2(SIZE, SIZE))
	var bottom: float = tc.position.y + tc.size.y - float(tc.safe_inset.w) - 1.0
	if q1.end.y > bottom:
		q1.position.y = bottom - SIZE
	for r in [q1, q2, q3].slice(0, n):
		out.append(r)
	return out


func refresh() -> void:
	refresh_count += 1
	buttons.clear()
	var ents := entries()
	var rects := layout_rects(ents.size())
	var blocked: Array = []
	for r in rects:
		blocked.append(r)
	for i in mini(ents.size(), rects.size()):
		var id := str(ents[i]["id"])
		var lr := place_label(rects[i], id, blocked)
		buttons.append({"rect": rects[i], "idx": int(ents[i]["idx"]), "id": id, "label": lr})
		if lr.size != Vector2.ZERO:
			blocked.append(lr)
	queue_redraw()


## Snapshot, CD/meter-flank, of safe-inset-refit: opnieuw leggen + tekenen. Niet elke frame.
func _on_mp_quick_dirty() -> void:
	visible = shown()
	if visible:
		refresh()


## touch_safe_inset (UiTouch.insets_override / schermwissel).
func refit() -> void:
	if shown():
		refresh()
	else:
		visible = false


func _process(_delta: float) -> void:
	# Alleen de zichtbaarheid volgen (touch_mode aan/uit). Geen refresh() per frame;
	# dimmen gebeurt in _draw via mp_skill_ready, en queue_redraw volgt mp_quick_dirty.
	var on := shown()
	if visible == on:
		return
	visible = on
	if on:
		refresh()


## Valt deze tik (viewport-coördinaten) op een snelknop? Dan laat touch_controls.gd hem liggen.
func claims_touch(viewport_pos: Vector2) -> bool:
	return button_at(_to_local(viewport_pos)) >= 0


func _to_local(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos


func button_at(p: Vector2) -> int:
	if not shown():
		return -1
	for i in buttons.size():
		if (buttons[i]["rect"] as Rect2).has_point(p):
			return i
	return -1


## Tik op knop i -> BTN_CAST + cast_idx via de arena. true = aanvraag gezet.
func tap(i: int) -> bool:
	if i < 0 or i >= buttons.size() or arena == null:
		return false
	tap_count += 1
	return arena.mp_request_cast(int(buttons[i]["idx"]))


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch):
		return
	if event.pressed:
		var i := button_at(_to_local(event.position))
		if i >= 0:
			_held_i = i
			tap(i)
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif _held_i >= 0:
		_held_i = -1
		queue_redraw()


func _draw() -> void:
	var f: Font = THEME.default_font if THEME.default_font else ThemeDB.fallback_font
	var cls := _class_id()
	var knop := knop_tex()
	for i in buttons.size():
		var b: Dictionary = buttons[i]
		var r: Rect2 = b["rect"]
		var id := str(b["id"])
		var idx := int(b["idx"])
		var ready := bool(arena.mp_skill_ready(_slot(), id)) if arena != null else true
		var a := 1.0 if ready else 0.4
		var col := Color(1, 1, 1, a)
		var pressed := i == _held_i
		if knop != null:
			draw_texture_rect_region(knop, r, frame_region(pressed), col)
		else:
			draw_rect(r, Color(0.05, 0.05, 0.1, 0.75 * a))
			draw_rect(r, Color(PLACEHOLDER, 0.9 * a), false, 1.0)
		var icon := icon_rect(r)
		var at: AtlasTexture = icon_atlas(cls, idx)
		if at != null:
			draw_texture_rect(at, icon, false, col)
		else:
			# PLACEHOLDER-fallback (magenta PH) als de sheet of regio ontbreekt.
			draw_rect(icon, Color(PLACEHOLDER, 0.35 * a))
			draw_rect(icon, Color(PLACEHOLDER, a), false, 1.0)
			draw_string(f, icon.position + Vector2(0, 12), "PH", HORIZONTAL_ALIGNMENT_CENTER, ICON_SIZE.x, 8, Color(1, 1, 1, a))
			if knop != null:
				draw_rect(r, Color(PLACEHOLDER, 0.9 * a), false, 1.0)
		# Skill-label onder of naast de knop, niet over het icoon (y+22 viel erin).
		var lr: Rect2 = b.get("label", Rect2())
		if lr.size != Vector2.ZERO:
			draw_string(f, Vector2(lr.position.x, lr.position.y + LABEL_H), short_label(id),
					HORIZONTAL_ALIGNMENT_CENTER, lr.size.x, 8, Color(1, 1, 1, a))


## Icoon-slot: 16×16 op (4, 4) in het 25×25-frame.
static func icon_rect(r: Rect2) -> Rect2:
	return Rect2(r.position + ICON_POS, ICON_SIZE)


## Label uit MpClassData.skill_name (eerste woord, max 5 tekens).
static func short_label(skill_id: String) -> String:
	var n := MpClassData.skill_name(skill_id)
	var w := n.split(" ")[0] if n != "" else skill_id
	return w.substr(0, 5)


func _font() -> Font:
	return THEME.default_font if THEME.default_font else ThemeDB.fallback_font


func label_extent(skill_id: String) -> Vector2:
	var t := short_label(skill_id)
	var f := _font()
	var w := 8.0
	if f != null:
		w = ceili(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x) + 2.0
	return Vector2(maxf(8.0, w), LABEL_H)


func _label_candidates(r: Rect2, sz: Vector2) -> Array[Rect2]:
	var g := LABEL_GAP
	var mx := r.position.x + (r.size.x - sz.x) / 2.0
	var my := r.position.y + (r.size.y - sz.y) / 2.0
	return [
		Rect2(Vector2(mx, r.end.y + g), sz),                 # onder
		Rect2(Vector2(r.position.x - g - sz.x, my), sz),     # links
		Rect2(Vector2(r.end.x + g, my), sz),                 # rechts
		Rect2(Vector2(mx, r.position.y - g - sz.y), sz),     # boven (laatste redmiddel)
	]


func _overlaps_circle(r: Rect2, c: Vector2, rad: float) -> bool:
	var q := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
	return q.distance_to(c) < rad


func _label_blocked(lr: Rect2, blocked: Array) -> bool:
	var tc := _touch()
	if tc == null:
		return true
	var safe := Rect2(Vector2(tc.safe_inset.x, tc.safe_inset.y),
			tc.size - Vector2(tc.safe_inset.x + tc.safe_inset.z, tc.safe_inset.y + tc.safe_inset.w))
	safe.position += tc.position
	if not safe.encloses(lr):
		return true
	var br := float(tc.button_radius) * 1.25
	if _overlaps_circle(lr, tc.position + tc.a_center(), br):
		return true
	if _overlaps_circle(lr, tc.position + tc.b_center(), br):
		return true
	if _overlaps_circle(lr, tc.position + tc.stick_center(), tc.stick_reach()):
		return true
	var kern: Rect2 = UiTouchC.hit_rect(tc.kern_rect(), 4.0)
	kern.position += tc.position
	var menu: Rect2 = UiTouchC.hit_rect(tc.menu_rect(), 4.0)
	menu.position += tc.position
	var runr: Rect2 = UiTouchC.hit_rect(tc.run_rect(), 2.0)
	runr.position += tc.position
	if lr.intersects(kern) or lr.intersects(menu) or lr.intersects(runr):
		return true
	for item in blocked:
		if lr.intersects(item):
			return true
	return false


## Eerste vrije plek onder of naast (dan boven) de knop. Lege Rect2 als niets past.
func place_label(r: Rect2, skill_id: String, blocked: Array) -> Rect2:
	for cand in _label_candidates(r, label_extent(skill_id)):
		if not _label_blocked(cand, blocked):
			return cand
	return Rect2()

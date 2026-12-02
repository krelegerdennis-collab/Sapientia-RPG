extends Control
## 5b-2 D-2 = A2 (Dennis 02-12 07:37): 2-3 snelknoppen naast Aanval om MP-klasse-skills te casten. Geen Ring.
## Alleen MP (SomArena.mp_ensure_quick_skills maakt deze node; solo nooit). Tik = SomArena.mp_request_cast
## (BTN_CAST + cast_idx); de host beslist. Dimmen = niet klaar volgens de (snapshot-)staat.
## Plaatsing: een boog links/boven van B, afgeleid van touch_controls.gd (a_center/b_center/button_radius,
## dus mee met touch_size en safe-insets). Tikvlak = zichtbare knop = UiTouch.TOUCH_MIN (25 × 25).
## Icoon = PLACEHOLDER (magenta rand + "PH"); definitieve art: RPG ART (zie docs/mp_split/PHASE5B2.md).
## TEMPORARY ASSUMPTION: de knoppen tonen de eerste MAX_BUTTONS ontgrendelde skills in klasse-volgorde.

const UiTouchC := preload("res://scripts/ui/ui_touch.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const THEME := preload("res://assets/theme.tres")

const MAX_BUTTONS := 3
const SIZE := UiTouchC.TOUCH_MIN      # 25: zichtbaar = tikvlak
const GAP := 3.0
const PLACEHOLDER := Color(1.0, 0.0, 1.0)

var arena: Node = null
## Laatste geplaatste knoppen: [{"rect": Rect2, "idx": int, "id": String}] (HUD-eenheden).
var buttons: Array = []
var tap_count := 0


func _ready() -> void:
	name = "MpQuickSkills"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_to_group("touch_priority")
	refresh()


func _touch() -> Control:
	return arena.touch if arena != null and "touch" in arena else null


func _slot() -> int:
	return int(arena.coop_local_slot) if arena != null else -1


## Zichtbaar alleen in MP met de touch-HUD in beeld.
func shown() -> bool:
	var tc := _touch()
	if arena == null or not bool(arena.coop_mode) or not arena.mp_seats_live() or tc == null:
		return false
	return tc.is_visible_in_tree() and bool(tc.get_script().get("touch_mode"))


## Skill-ids (positie 1..5) die een knop krijgen.
func entries() -> Array:
	var out: Array = []
	if arena == null or not arena.mp_seats_live():
		return out
	var hero: Dictionary = arena._mp_hero(_slot())
	if hero.is_empty():
		return out
	var list := MpClassData.skills(MpSkillRulesC.class_of(hero))
	for i in list.size():
		var id := str(list[i].get("id", ""))
		if MpSkillRulesC.unlocked(hero, id):
			out.append({"idx": i + 1, "id": id})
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
	buttons.clear()
	var ents := entries()
	var rects := layout_rects(ents.size())
	for i in mini(ents.size(), rects.size()):
		buttons.append({"rect": rects[i], "idx": int(ents[i]["idx"]), "id": str(ents[i]["id"])})


func _process(_delta: float) -> void:
	visible = shown()
	if visible:
		refresh()
		queue_redraw()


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
	if not (event is InputEventScreenTouch) or not event.pressed:
		return
	var i := button_at(_to_local(event.position))
	if i >= 0:
		tap(i)
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var f: Font = THEME.default_font if THEME.default_font else ThemeDB.fallback_font
	for b in buttons:
		var r: Rect2 = b["rect"]
		var id := str(b["id"])
		var ready := bool(arena.mp_skill_ready(_slot(), id))
		var a := 1.0 if ready else 0.4
		draw_rect(r, Color(0.05, 0.05, 0.1, 0.75 * a))
		# PLACEHOLDER-icoon: magenta rand + "PH" (geen definitieve art)
		var icon := Rect2(r.position + Vector2(6, 2), Vector2(13, 11))
		draw_rect(icon, Color(PLACEHOLDER, 0.35 * a))
		draw_rect(icon, Color(PLACEHOLDER, a), false, 1.0)
		draw_string(f, icon.position + Vector2(1, 8), "PH", HORIZONTAL_ALIGNMENT_CENTER, 11, 8, Color(1, 1, 1, a))
		draw_rect(r, Color(PLACEHOLDER, 0.9 * a), false, 1.0)
		draw_string(f, r.position + Vector2(0, 22), short_label(id), HORIZONTAL_ALIGNMENT_CENTER, SIZE, 8,
				Color(1, 1, 1, a))


## Label uit MpClassData.skill_name (eerste woord, max 5 tekens zodat het in 25 eenheden past).
static func short_label(skill_id: String) -> String:
	var n := MpClassData.skill_name(skill_id)
	var w := n.split(" ")[0] if n != "" else skill_id
	return w.substr(0, 5)

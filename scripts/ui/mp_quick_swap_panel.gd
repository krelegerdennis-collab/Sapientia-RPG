extends CanvasLayer
## Wisselmenu voor de 3 MP-snelknoppen. Alleen buiten gevecht, op het titel-personagescherm
## (BESLUIT Dennis 02-12 08:37, zoals doorgegeven door RPG FORGE).
## Engels, zoals de omliggende MP-UI (New character / Del / Back). Skillnamen: MpClassData.skill_name.
## Iconen: RPG ART-sheets (zelfde als de snelknoppen, #620); magenta PH alleen als fallback.

signal closed()
signal loadout_changed()

const UiMenu := preload("res://scripts/ui/ui_menu.gd")
const UiStyleC := preload("res://scripts/ui/ui_style.gd")
const UiTouchC := preload("res://scripts/ui/ui_touch.gd")
const MpStoreC := preload("res://scripts/mp/mp_store.gd")
const MpQuickLoadoutC := preload("res://scripts/mp/mp_quick_loadout.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const QuickSkillsC := preload("res://scripts/mp/mp_quick_skills.gd")

const LAYER := 21
const TOUCH := UiTouchC.TOUCH_MIN
const PH := Color(1.0, 0.0, 1.0)
const ICON_PX := 16

var slot_index := 0
var _store: MpStore = null
var _hero: Dictionary = {}
var _uid := ""
var _slots: Array = []
var _picked := 0          # 0..2, welke snelknop-slot wordt gewijzigd
var _slot_buttons: Array[Button] = []
var _skill_buttons: Array[Button] = []
var _hint: Label
var _box: PanelContainer


func _ready() -> void:
	layer = LAYER
	name = "MpQuickSwapPanel"
	var root := Control.new()
	root.theme = load(UiMenu.THEME_PATH)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	_box = UiMenu.panel()
	_box.name = "Panel"
	root.add_child(_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_box.add_child(col)
	var who := str(_hero.get("name", ""))
	var title := "Quick Skills" if who == "" else "Quick Skills — %s" % who
	col.add_child(UiMenu.label(title, UiStyleC.HILITE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	col.add_child(row)
	for i in MpQuickLoadoutC.SLOT_COUNT:
		var b := UiMenu.button("")
		b.name = "Slot%d" % (i + 1)
		b.custom_minimum_size = Vector2(TOUCH * 2.0, TOUCH)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.texture_filter = Control.TEXTURE_FILTER_NEAREST
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", ICON_PX)
		b.pressed.connect(_on_slot_pressed.bind(i))
		row.add_child(b)
		_slot_buttons.append(b)
	_hint = UiMenu.label("Tap a slot, then a skill.", UiStyleC.TEXT_DIM)
	col.add_child(_hint)
	# Twee kolommen zodat 5 skills + slots + Back in 216px hoogte passen.
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	col.add_child(list)
	var skills: Array = MpClassDataC.skills(MpQuickLoadoutC.class_of(_hero))
	var skill_row: HBoxContainer = null
	for i in skills.size():
		if i % 2 == 0:
			skill_row = HBoxContainer.new()
			skill_row.add_theme_constant_override("separation", 3)
			list.add_child(skill_row)
		var id := str((skills[i] as Dictionary).get("id", ""))
		var b := UiMenu.button("")
		b.name = "Skill%d" % (i + 1)
		b.custom_minimum_size = Vector2(TOUCH * 4.0, TOUCH)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.texture_filter = Control.TEXTURE_FILTER_NEAREST
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", ICON_PX)
		b.pressed.connect(_on_skill_pressed.bind(i + 1))
		UiMenu.set_label(b, MpClassDataC.skill_name(id))
		skill_row.add_child(b)
		_skill_buttons.append(b)
	var back := UiMenu.button("Back")
	back.name = "Back"
	back.custom_minimum_size = Vector2(0, TOUCH)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(_on_back)
	col.add_child(back)
	_refresh()
	_center_box.call_deferred(_box, root)


func setup(store: MpStore, index: int) -> void:
	_store = store
	slot_index = index
	if _store == null:
		_store = MpStoreC.new()
	if not _store.document().has("slots"):
		_store.load_profile()
	var row: Dictionary = _store.get_slot(index) if _store.has_slot(index) else {}
	_hero = MpQuickLoadoutC.hero_from_slot(row)
	_uid = str(_hero.get("uid", ""))
	_slots = MpQuickLoadoutC.resolved(_uid, _hero)
	_picked = 0


func _refresh() -> void:
	for i in _slot_buttons.size():
		var b: Button = _slot_buttons[i]
		var idx := int(_slots[i]) if i < _slots.size() else 0
		var id := MpQuickLoadoutC.skill_id_at(_hero, idx)
		var nm := MpClassDataC.skill_name(id) if id != "" else "—"
		var slot_icon := _icon_tex(idx)
		b.icon = slot_icon
		var slot_label := "%d %s" % [i + 1, nm]
		if slot_icon == null and idx > 0:
			slot_label = "PH %s" % slot_label
		UiMenu.set_label(b, slot_label)
		b.disabled = false
		b.modulate = Color(1.2, 1.15, 0.6) if i == _picked else Color.WHITE
	for i in _skill_buttons.size():
		var b: Button = _skill_buttons[i]
		var idx := i + 1
		var id := MpQuickLoadoutC.skill_id_at(_hero, idx)
		var unlocked := id != "" and MpSkillRulesC.unlocked(_hero, id)
		b.disabled = not unlocked
		var used := _slots.has(idx)
		var mark := "  [slot]" if used else ""
		var skill_icon := _icon_tex(idx)
		b.icon = skill_icon
		var skill_label := "%s%s" % [MpClassDataC.skill_name(id), mark]
		if skill_icon == null:
			skill_label = "PH  %s" % skill_label
		UiMenu.set_label(b, skill_label)
		b.modulate = Color(0.7, 0.7, 0.7) if not unlocked else Color.WHITE



func _icon_tex(cast_idx: int) -> Texture2D:
	var region: Rect2 = QuickSkillsC.icon_region(cast_idx)
	if region.size == Vector2.ZERO:
		return null
	var cls := MpQuickLoadoutC.class_of(_hero)
	var sheet: Variant = QuickSkillsC.SHEETS.get(cls, null)
	if not (sheet is Texture2D):
		return null
	var tex: Texture2D = sheet
	if tex.get_width() < int(region.end.x) or tex.get_height() < int(region.end.y):
		return null
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = region
	at.filter_clip = true
	return at


func _on_slot_pressed(i: int) -> void:
	_picked = i
	_hint.text = "Choose a skill for slot %d." % (i + 1)
	_refresh()


func _on_skill_pressed(cast_idx: int) -> void:
	var next: Array = MpQuickLoadoutC.assign(_hero, _slots, _picked, cast_idx)
	if next == _slots:
		_hint.text = "That skill isn't available."
		return
	var previous: Array = _slots.duplicate()
	_slots = next
	var saved := true
	if _uid != "":
		saved = MpQuickLoadoutC.save_for(_uid, _hero, _slots)
	if not saved:
		_slots = previous
		_hint.text = "Could not save."
		_refresh()
		return
	loadout_changed.emit()
	_hint.text = "Saved."
	_refresh()


func _on_back() -> void:
	closed.emit()
	queue_free()


func _center_box(box: PanelContainer, root: Control) -> void:
	box.reset_size()
	var vp := root.size
	if vp == Vector2.ZERO:
		vp = get_viewport().get_visible_rect().size
	box.position = ((vp - box.size) / 2.0).round()
	# binnen 384×216 blijven
	box.position.x = clampf(box.position.x, 2, maxf(2, vp.x - box.size.x - 2))
	box.position.y = clampf(box.position.y, 2, maxf(2, vp.y - box.size.y - 2))

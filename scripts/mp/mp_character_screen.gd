extends "res://scripts/ui/menu_screen.gd"
## MP-split fase 8: MP-personagescherm in de Archive Gate (touch-first, Engelse teksten), gebouwd op de ART-SPEC
## (assets/ui/mp_char/, 384x216, alles op hele pixels). Opent via de Menu-knop, geen bord. Eén scherm: Stats | Gear (4 vakken) |
## Bag (5x4 = 20 soorten), onderaan een detailbalk met Equip. In portret blijft de 384x216-opmaak in het midden staan.
## Alleen weergave + uitrusten: de regels zitten in MpMerchantRules.equip (zelfde klasse-/tier-poort als de merchant), de opslag
## in MpProgress.save_shop, de getallen in MpCharacterSheet (P2/P3/P4-data, geen eigen waarden). Naam = de MP-naam (geen story-naam, D1).
## Na elk geslaagd uitrusten wordt meteen opgeslagen en komt `saved(uid)`; de Archive Gate zet daarop de roster-stat bij.
## Tikken of focus op een vak/cel kiest het (detailbalk); Equip wisselt het gekozen tas-stuk met het gedragen stuk.
## Solo (EquipmentScreen/ItemsScreen) blijft onaangeroerd. Zie docs/mp_split/PHASE8.md.

signal saved(uid: String)

const Sheet := preload("res://scripts/mp/mp_character_sheet.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const Icons := preload("res://scripts/mp/mp_item_icons.gd")

const ART := "res://assets/ui/mp_char/%s.png"
const ART_FILES: Array[String] = ["charscreen_panel", "charscreen_section", "slot_weapon", "slot_helm", "slot_armor", "slot_shield", "bag_cell"]
## Aanvulling ART charscreen2 (16 bestanden). Niet in ART_FILES: de bestaande suite eist size() == 7.
const ART_FILES_EXTRA: Array[String] = ["menu_icon_character", "slot_blank",
		"sil_weapon_warrior", "sil_weapon_archer", "sil_weapon_mage", "sil_weapon_priest", "sil_weapon_psytech",
		"stat_level", "stat_exp", "stat_hp", "stat_mp", "stat_atk", "stat_def", "stat_mag", "stat_mdef", "stat_agi"]
const ITEM16 := "res://assets/ui/icons/items/icons16/%s.png"
const CONSUMABLE_IDS: Array[String] = ["drankje", "toverwater", "kruid", "sterk_drankje", "toverbrouwsel", "elixer", "gloeiende_inktfles"]
const STAT_ICON := {"level": "stat_level", "exp": "stat_exp", "max_hp": "stat_hp", "max_mp": "stat_mp",
		"atk": "stat_atk", "def": "stat_def", "mag": "stat_mag", "mdef": "stat_mdef", "agi": "stat_agi"}
## Slot-frames (x = index * SLOT) en tascel-frames (x = index * CELL) uit de ART-SPEC.
const SLOT := 28
const FR_EMPTY := 0
const FR_FILLED := 1
const FR_SELECTED := 2
const FR_SELECTED_EMPTY := 3
const FR_DISABLED := 4
const CELL := 26
const CELL_NORMAL := 0
const CELL_EMPTY := 1
const CELL_SELECTED := 2
const STAGE := Vector2(384, 216)
const PANEL := Rect2(8, 4, 368, 208)
const SECTIONS := {"stats": Rect2(13, 37, 120, 129), "gear": Rect2(137, 37, 78, 129), "bag": Rect2(219, 37, 152, 129), "detail": Rect2(13, 168, 358, 38)}
const SECTION_TITLES := {"stats": Vector2(20, 41), "gear": Vector2(144, 41), "bag": Vector2(226, 41)}
const SLOT_POS := {"wapen": Vector2(145, 56), "helm": Vector2(179, 56), "harnas": Vector2(145, 108), "schild": Vector2(179, 108)}
const SLOT_ART := {"wapen": "slot_weapon", "helm": "slot_helm", "harnas": "slot_armor", "schild": "slot_shield"}
const SLOT_ORDER: Array[String] = ["wapen", "helm", "harnas", "schild"]
const BAG_ORIGIN := Vector2(226, 51)
const BAG_COLS := 5
const BAG_PITCH := 28
const STAT_ORIGIN := Vector2(20, 53)
const STAT_PITCH := 12
const STAT_LABEL_X := 33.0
const STAT_ICON_X := 17.0
const SIL_POS := Vector2(6, 6)
const STAT_RIGHT := 127.0
## Vaste kolom voor de preview-delta; alle negen waarden rechts uitlijnen op STAT_VALUE_RIGHT, ook zonder delta.
const STAT_DELTA_W := 30.0
const STAT_VALUE_RIGHT := STAT_RIGHT - STAT_DELTA_W
const BACK_RECT := Rect2(322, 9, 48, 26)
const EQUIP_RECT := Rect2(318, 174, 48, 26)
## Links van Equip, zelfde maat. TEMPORARY ASSUMPTION: nieuwe knop "Unequip".
const UNEQUIP_RECT := Rect2(268, 174, 48, 26)
const DETAIL_CELL := Vector2(18, 174)
const GOLD4 := Color8(224, 176, 64)
const GOLD2 := Color8(110, 62, 16)
const INK2 := Color8(24, 20, 32)
const HINT_EQUIP := "Tap Equip to swap. Old piece returns to bag."
const HINT_WORN := "Already equipped."
const HINT_EMPTY := "Empty slot. Pick a piece from your bag."
const HINT_NO_SLOT := "Your class has no shield."
const HINT_DEFAULT := "Tap a slot or a bag piece."
const MSG_SAVE_FAILED := "Could not save. Try again."
const REASONS := {
	Rules.R_NOT_OWNED: "You don't have that.",
	Rules.R_CLASS: "Not for your class.",
	Rules.R_LEVEL: "Not at your level yet.",
	Rules.R_BAG_FULL: "Your bag is full.",
	Rules.R_UNKNOWN: "Can't equip that.",
}
const STAT_ROWS := [["level", "Level"], ["exp", "EXP"], ["max_hp", "HP"], ["max_mp", "MP"], ["atk", "ATK"], ["def", "DEF"],
		["mag", "MAG"], ["mdef", "MDEF"], ["agi", "AGI"]]

static var _tex_cache: Dictionary = {}

## Slot (uid, name, class, look) van het eigen personage. Vóór add_child zetten.
var slot: Dictionary = {}
## Het personage zoals de merchant het ziet (MpMerchantRules.load_character). Tests mogen het vooraf zetten.
var c: MpCharacter = null
var last_text := ""
var stage: Control
var name_label: Label
var class_label: Label
var gold_label: Label
var bag_label: Label
var stat_values: Dictionary = {}
var stat_labels: Dictionary = {}
var stat_icons: Dictionary = {}
var stat_deltas: Dictionary = {}
var back_frame: NinePatchRect
var equip_frame: NinePatchRect
var slot_buttons: Dictionary = {}
var cell_buttons: Array[Button] = []
var equip_button: Button
var unequip_button: Button
var unequip_frame: NinePatchRect
var detail_icon: TextureRect
var detail_name: Label
var detail_stats: Label
## Gekozen: {"kind": "slot"|"bag"|"", "slot": vak, "index": cel, "id": item-id}
var selected: Dictionary = {"kind": "", "slot": "", "index": -1, "id": ""}
var _dim: ColorRect


func _build() -> void:
	if c == null:
		c = Rules.load_character(slot)
	_bg.visible = false
	_outer.visible = false
	back_zone.visible = false
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(INK2.r, INK2.g, INK2.b, 0.97)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_dim)
	stage = Control.new()
	stage.name = "Stage"
	stage.size = STAGE
	stage.custom_minimum_size = STAGE
	stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(stage)
	root.resized.connect(_center_stage)
	_build_frames()
	_build_header()
	_build_stats()
	_build_gear()
	_build_bag()
	_build_detail()
	hint = _hint_label
	hint_text = HINT_DEFAULT
	_center_stage()
	_select_slot("wapen")
	_refresh()
	if slot_buttons["wapen"] != null:
		(slot_buttons["wapen"] as Button).grab_focus()


## Het 384x216-vlak midden in het veilige gebied (portret/breed: lege rand eromheen, nooit geschaald).
func _center_stage() -> void:
	if stage == null:
		return
	var ins := UiTouchC.insets(root.get_viewport())
	var avail := root.size - Vector2(ins.x + ins.z, ins.y + ins.w)
	stage.position = (Vector2(ins.x, ins.y) + (avail - STAGE) / 2.0).floor()


func _apply_safe_area() -> void:
	super._apply_safe_area()
	_center_stage()


static func art(name: String) -> Texture2D:
	var p := ART % name
	if not _tex_cache.has(p):
		_tex_cache[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[p] as Texture2D


## Tas-icoon: gear via Icons.tex16, verbruiksitems via assets/ui/icons/items/icons16/<id>.png, anders null.
static func bag_tex16(id: String, slot: String, is_gear: bool) -> Texture2D:
	if is_gear:
		return Icons.tex16(id, slot)
	var p := ITEM16 % id
	if not _tex_cache.has(p):
		_tex_cache[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[p] as Texture2D


func _blank_index(fr: int) -> int:
	if fr == FR_SELECTED_EMPTY:
		return 1
	if fr == FR_DISABLED:
		return 2
	return 0


func _refresh_weapon_sil(b: Button, slot_id: String, id: String, fr: int) -> void:
	if slot_id != "wapen" or not b.has_node("Blank"):
		return
	var sil_name := "sil_weapon_%s" % c.class_id
	var use_sil := id == "" and art(sil_name) != null
	(b.get_node("Frame") as TextureRect).visible = not use_sil
	var blank := b.get_node("Blank") as TextureRect
	var sil := b.get_node("Sil") as TextureRect
	blank.visible = use_sil
	sil.visible = use_sil
	if use_sil:
		var i := _blank_index(fr)
		blank.texture = _atlas("slot_blank", SLOT, i)
		blank.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sil.texture = _atlas(sil_name, Icons.SIZE16, i)
		sil.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sil.position = SIL_POS


static func _atlas(sheet: String, frame_w: int, frame: int) -> AtlasTexture:
	var tex := art(sheet)
	if tex == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(frame * frame_w, 0, frame_w, tex.get_height())
	return at


func _patch(tex_name: String, margin: int, rect: Rect2) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = art(tex_name)
	n.patch_margin_left = margin
	n.patch_margin_top = margin
	n.patch_margin_right = margin
	n.patch_margin_bottom = margin
	n.position = rect.position
	n.size = rect.size
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n


## Zichtbaar knopkader (zelfde 9-slice + gouden lijnen als Equip), achter een platte knop.
func _button_frame(rect: Rect2, node_name: String) -> NinePatchRect:
	var frame := _patch("charscreen_section", 3, rect)
	frame.name = node_name
	stage.add_child(frame)
	for yy in [rect.position.y + 2.0, rect.end.y - 3.0]:
		var gl := ColorRect.new()
		gl.color = GOLD2
		gl.position = Vector2(3, yy - rect.position.y)
		gl.size = Vector2(rect.size.x - 6.0, 1)
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(gl)
	return frame


func _text(text: String, pos: Vector2, color: Color, size: int, width := 0.0) -> Label:
	var l := UiMenu.label(text, color, size)
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		l.custom_minimum_size.x = width
		l.size.x = width
		l.clip_text = true
	return l


func _build_frames() -> void:
	var panel := _patch("charscreen_panel", 5, PANEL)
	panel.name = "Panel"
	stage.add_child(panel)
	for k in SECTIONS:
		var s := _patch("charscreen_section", 3, SECTIONS[k])
		s.name = "Section_" + str(k)
		stage.add_child(s)
	var line := ColorRect.new()
	line.name = "HeaderLine"
	line.color = GOLD2
	line.position = Vector2(16, 34)
	line.size = Vector2(BACK_RECT.position.x - 18.0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(line)
	for k in SECTION_TITLES:
		var t := _text(str(k).capitalize(), SECTION_TITLES[k], GOLD4, 7)
		t.name = "Title_" + str(k)
		stage.add_child(t)


func _build_header() -> void:
	name_label = _text("", Vector2(20, 17), GOLD4, 8)
	name_label.name = "CharName"
	stage.add_child(name_label)
	class_label = _text("", Vector2(20, 17), MenuColors.TEXT, 8)
	class_label.name = "CharClass"
	stage.add_child(class_label)
	gold_label = _text("", Vector2(190, 17), GOLD4, 8)
	gold_label.name = "Gold"
	stage.add_child(gold_label)
	bag_label = _text("", Vector2(240, 17), MenuColors.TEXT_DIM, 8)
	bag_label.name = "BagCount"
	stage.add_child(bag_label)
	back_frame = _button_frame(BACK_RECT, "BackFrame")
	back_button = _flat_button("Back", BACK_RECT)
	back_button.name = "BackButton"
	back_button.pressed.connect(back)
	UiSfx.tag(back_button, UiSfx.CANCEL)
	stage.add_child(back_button)


## Knop zonder eigen tekening: de tekst staat als Label erop, het raakvlak is de hele rechthoek.
func _flat_button(text: String, rect: Rect2) -> Button:
	var b := Button.new()
	b.flat = true
	b.position = rect.position
	b.size = rect.size
	b.custom_minimum_size = rect.size
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	if text != "":
		var l := UiMenu.label(text, MenuColors.TEXT, 8)
		l.name = "Text"
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		b.focus_entered.connect(func() -> void: l.add_theme_color_override("font_color", GOLD4))
		b.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", MenuColors.TEXT))
	return b


func _build_stats() -> void:
	var y := STAT_ORIGIN.y
	for row in STAT_ROWS:
		var key := str(row[0])
		var ic := TextureRect.new()
		ic.name = "StatIcon_" + key
		ic.position = Vector2(STAT_ICON_X, y - 2.0)
		ic.size = Vector2(Icons.SIZE16, Icons.SIZE16)
		ic.texture = art(str(STAT_ICON.get(key, "")))
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(ic)
		stat_icons[key] = ic
		var lab := _text(str(row[1]), Vector2(STAT_LABEL_X, y), MenuColors.TEXT_DIM, 8)
		lab.name = "StatLabel_" + key
		stage.add_child(lab)
		stat_labels[key] = lab
		var val_size := 7 if key == "exp" else 8
		var val := _text("", Vector2(STAT_ORIGIN.x, y), MenuColors.TEXT, val_size, STAT_VALUE_RIGHT - STAT_ORIGIN.x)
		val.name = "Stat_" + key
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stage.add_child(val)
		stat_values[key] = val
		if key in Sheet.STAT_ORDER:
			var box := Control.new()
			box.name = "StatDelta_" + key
			box.position = Vector2(STAT_VALUE_RIGHT + 1.0, y)
			box.size = Vector2(STAT_DELTA_W - 1.0, 10)
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sign := Control.new()
			sign.name = "Sign"
			sign.position = Vector2(0, 1)
			sign.size = Vector2(5, 7)
			sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sign.add_child(_bar("H", Vector2(0, 3), Vector2(5, 1), MenuColors.BETTER))
			sign.add_child(_bar("V", Vector2(2, 1), Vector2(1, 5), MenuColors.BETTER))
			box.add_child(sign)
			var dlab := _text("", Vector2(6, 0), MenuColors.BETTER, 8, 22)
			dlab.name = "Text"
			dlab.add_theme_constant_override("shadow_offset_x", 0)
			dlab.add_theme_constant_override("shadow_offset_y", 0)
			box.add_child(dlab)
			stage.add_child(box)
			stat_deltas[key] = box
		y += STAT_PITCH


func _bar(name: String, pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = name
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_gear() -> void:
	for s in SLOT_ORDER:
		var b := _flat_button("", Rect2(SLOT_POS[s], Vector2(SLOT, SLOT)))
		b.name = "Slot_" + s
		b.set_meta("slot", s)
		var fr := TextureRect.new()
		fr.name = "Frame"
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.size = Vector2(SLOT, SLOT)
		b.add_child(fr)
		if s == "wapen":
			var blank := TextureRect.new()
			blank.name = "Blank"
			blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
			blank.size = Vector2(SLOT, SLOT)
			blank.visible = false
			b.add_child(blank)
			var sil := TextureRect.new()
			sil.name = "Sil"
			sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sil.position = SIL_POS
			sil.size = Vector2(Icons.SIZE16, Icons.SIZE16)
			sil.visible = false
			b.add_child(sil)
		var ic := TextureRect.new()
		ic.name = "Icon"
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(6, 6)
		ic.size = Vector2(Icons.SIZE16, Icons.SIZE16)
		b.add_child(ic)
		var cap := _text(str(Sheet.SLOT_NAMES[s]), Vector2(-8, SLOT + 3), MenuColors.TEXT_DIM, 7, SLOT + 16)
		cap.name = "Caption"
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(cap)
		b.pressed.connect(_select_slot.bind(s))
		b.focus_entered.connect(_select_slot.bind(s))
		stage.add_child(b)
		slot_buttons[s] = b


func _build_bag() -> void:
	for i in MpCharacterC.BAG_MAX_KINDS:
		var pos := BAG_ORIGIN + Vector2((i % BAG_COLS) * BAG_PITCH, (i / BAG_COLS) * BAG_PITCH)
		var b := _flat_button("", Rect2(pos, Vector2(CELL, CELL)))
		b.name = "Cell_%d" % i
		b.set_meta("index", i)
		var fr := TextureRect.new()
		fr.name = "Frame"
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.size = Vector2(CELL, CELL)
		b.add_child(fr)
		var ic := TextureRect.new()
		ic.name = "Icon"
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(5, 5)
		ic.size = Vector2(Icons.SIZE16, Icons.SIZE16)
		b.add_child(ic)
		var badge := _text("", Vector2(CELL - 14, CELL - 10), MenuColors.TEXT, 7, 13)
		badge.name = "Badge"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_constant_override("outline_size", 1)
		badge.add_theme_color_override("font_outline_color", INK2)
		b.add_child(badge)
		b.pressed.connect(_select_cell.bind(i))
		b.focus_entered.connect(_select_cell.bind(i))
		stage.add_child(b)
		cell_buttons.append(b)


var _hint_label: Label


func _build_detail() -> void:
	var cell := TextureRect.new()
	cell.name = "DetailCell"
	cell.texture = _atlas("bag_cell", CELL, CELL_NORMAL)
	cell.position = DETAIL_CELL
	cell.size = Vector2(CELL, CELL)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(cell)
	detail_icon = TextureRect.new()
	detail_icon.name = "DetailIcon"
	detail_icon.position = DETAIL_CELL + Vector2(5, 5)
	detail_icon.size = Vector2(Icons.SIZE16, Icons.SIZE16)
	detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(detail_icon)
	var w := UNEQUIP_RECT.position.x - 51.0 - 6.0
	detail_name = _text("", Vector2(51, 172), GOLD4, 8, w)
	detail_name.name = "DetailName"
	stage.add_child(detail_name)
	detail_stats = _text("", Vector2(51, 182), MenuColors.TEXT, 8, w)
	detail_stats.name = "DetailStats"
	stage.add_child(detail_stats)
	_hint_label = _text(HINT_DEFAULT, Vector2(51, 192), MenuColors.TEXT_DIM, 7, w)
	_hint_label.name = "DetailHint"
	stage.add_child(_hint_label)
	unequip_frame = _button_frame(UNEQUIP_RECT, "UnequipFrame")
	unequip_button = _flat_button("Unequip", UNEQUIP_RECT)
	unequip_button.name = "UnequipButton"
	unequip_button.pressed.connect(press_unequip)
	stage.add_child(unequip_button)
	equip_frame = _button_frame(EQUIP_RECT, "EquipFrame")
	equip_button = _flat_button("Equip", EQUIP_RECT)
	equip_button.name = "EquipButton"
	equip_button.pressed.connect(press_equip)
	stage.add_child(equip_button)


# --- selectie --------------------------------------------------------------------------------

func _select_slot(s: String) -> void:
	var b := slot_buttons.get(s) as Button
	if b != null and b.disabled:
		return
	selected = {"kind": "slot", "slot": s, "index": -1, "id": str(c.equip.get(s, ""))}
	_refresh_selection()


func _select_cell(i: int) -> void:
	var rows := Sheet.bag_rows(c)
	if i < 0 or i >= rows.size():
		return
	selected = {"kind": "bag", "slot": str(rows[i]["slot"]), "index": i, "id": str(rows[i]["id"])}
	_refresh_selection()


func select_slot(s: String) -> void:
	_select_slot(s)


func select_cell(i: int) -> void:
	_select_cell(i)


## Cel (Button) van een tas-item; null als het niet in de tas ligt.
func cell_of(id: String) -> Button:
	var rows := Sheet.bag_rows(c)
	for i in rows.size():
		if str(rows[i]["id"]) == id:
			return cell_buttons[i]
	return null


func _slot_for_class(s: String) -> bool:
	return s in Sheet.class_slots(c.class_id)


# --- verversen -------------------------------------------------------------------------------

func _refresh() -> void:
	var who := c.name if c.name != "" else Sheet.class_name_of(c.class_id)
	name_label.text = who
	class_label.text = "%s  Lv %d" % [Sheet.class_name_of(c.class_id), c.level]
	class_label.position.x = name_label.position.x + _text_width(name_label) + 8.0
	gold_label.text = "%dg" % c.gold
	bag_label.text = Sheet.bag_text(c)
	header.text = who
	var lines: Dictionary = {}
	for l in Sheet.stat_lines(c):
		lines[str(l["key"])] = l
	(stat_values["level"] as Label).text = str(c.level)
	(stat_values["exp"] as Label).text = Sheet.exp_value(c)
	for k in ["max_hp", "max_mp", "atk", "def", "mag", "mdef", "agi"]:
		var line: Dictionary = lines.get(k, {})
		(stat_values[k] as Label).text = "" if line.is_empty() else str(int(line["value"]))
	_refresh_selection()


func _text_width(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func _refresh_selection() -> void:
	var rows := Sheet.bag_rows(c)
	if str(selected["kind"]) == "bag" and (int(selected["index"]) >= rows.size() or str(rows[int(selected["index"])]["id"]) != str(selected["id"])):
		selected = {"kind": "slot", "slot": str(selected["slot"]), "index": -1, "id": str(c.equip.get(str(selected["slot"]), ""))}
	for s in SLOT_ORDER:
		var b: Button = slot_buttons[s]
		var has_slot := _slot_for_class(s)
		var id := str(c.equip.get(s, "")) if has_slot else ""
		var sel := str(selected["kind"]) == "slot" and str(selected["slot"]) == s
		var fr := FR_DISABLED
		if has_slot:
			fr = (FR_SELECTED if id != "" else FR_SELECTED_EMPTY) if sel else (FR_FILLED if id != "" else FR_EMPTY)
		b.disabled = not has_slot
		b.focus_mode = Control.FOCUS_ALL if has_slot else Control.FOCUS_NONE
		b.set_meta("frame", fr)
		b.set_meta("id", id)
		(b.get_node("Frame") as TextureRect).texture = _atlas(str(SLOT_ART[s]), SLOT, fr)
		_refresh_weapon_sil(b, s, id, fr)
		var ic := b.get_node("Icon") as TextureRect
		ic.texture = Icons.tex16(id, s) if id != "" else null
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in cell_buttons.size():
		var b: Button = cell_buttons[i]
		var filled := i < rows.size()
		var sel := str(selected["kind"]) == "bag" and int(selected["index"]) == i
		var fr := CELL_SELECTED if sel else (CELL_NORMAL if filled else CELL_EMPTY)
		b.set_meta("frame", fr)
		b.set_meta("id", str(rows[i]["id"]) if filled else "")
		b.disabled = not filled
		b.focus_mode = Control.FOCUS_ALL if filled else Control.FOCUS_NONE
		(b.get_node("Frame") as TextureRect).texture = _atlas("bag_cell", CELL, fr)
		var ic := b.get_node("Icon") as TextureRect
		var badge := b.get_node("Badge") as Label
		ic.texture = null
		badge.text = ""
		if filled:
			var id := str(rows[i]["id"])
			ic.texture = bag_tex16(id, str(rows[i]["slot"]), bool(rows[i]["gear"]))
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			if int(rows[i]["count"]) > 1:
				badge.text = "x%d" % int(rows[i]["count"])
	_refresh_deltas()
	_refresh_detail()


func _refresh_deltas() -> void:
	var d: Dictionary = {}
	if str(selected["kind"]) == "bag":
		d = Sheet.slot_delta(c, str(selected["id"]))
	for k in Sheet.STAT_ORDER:
		var box: Control = stat_deltas[k]
		var n := int(d.get(k, 0))
		var col := MenuColors.BETTER if n > 0 else MenuColors.WORSE
		box.visible = n != 0
		(box.get_node("Text") as Label).text = str(absi(n)) if n != 0 else ""
		(box.get_node("Text") as Label).add_theme_color_override("font_color", col)
		var sign := box.get_node("Sign") as Control
		sign.visible = n > 0
		for ch in sign.get_children():
			(ch as ColorRect).color = col
		# bij een daling: het minteken is een liggende balk (het plus-glyph is bij 8px + schaduw onleesbaar)
		if n < 0:
			sign.visible = true
			(sign.get_node("H") as ColorRect).visible = true
			(sign.get_node("V") as ColorRect).visible = false
		else:
			(sign.get_node("H") as ColorRect).visible = n > 0
			(sign.get_node("V") as ColorRect).visible = n > 0


func _refresh_detail() -> void:
	clear_message()
	var id := str(selected["id"])
	var kind := str(selected["kind"])
	var can := false
	var can_off := false
	detail_icon.texture = null
	if kind == "":
		detail_name.text = ""
		detail_stats.text = ""
		set_hint(HINT_DEFAULT)
	elif id == "":
		detail_name.text = "Empty"
		detail_stats.text = str(Sheet.SLOT_NAMES.get(str(selected["slot"]), ""))
		set_hint(HINT_EMPTY)
	else:
		var it := Rules.item(id)
		if it.is_empty():
			detail_name.text = Sheet.bag_item_name(id)
			detail_stats.text = Sheet.bag_item_detail(id)
			set_hint("Not equipment.")
			detail_icon.texture = bag_tex16(id, "", false)
			detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		else:
			detail_icon.texture = Icons.tex16(id, str(it["slot"]))
			detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			detail_name.text = str(it["name"])
			var txt := "T%d %s  %s" % [int(it["tier"]), str(Sheet.SLOT_NAMES.get(str(it["slot"]), "")), Sheet.gear_stats(id)]
			if kind == "bag":
				var worn := str(c.equip.get(str(it["slot"]), ""))
				txt += "  (equipped: %s)" % (Sheet.gear_stats(worn) if worn != "" else "none")
				var why := Rules.can_equip(c, id)
				can = why == Rules.OK
				set_hint(HINT_EQUIP if can else str(REASONS.get(why, REASONS[Rules.R_UNKNOWN])))
			else:
				# Fase 8e: Unequip uit als can_unequip faalt (20 soorten of stapel 99); hint "Your bag is full."
				var why_off := Rules.can_unequip(c, str(selected["slot"]))
				can_off = why_off == Rules.OK
				set_hint(str(REASONS[Rules.R_BAG_FULL]) if why_off == Rules.R_BAG_FULL else HINT_WORN)
			detail_stats.text = txt
	_set_action(equip_button, equip_frame, can)
	_set_action(unequip_button, unequip_frame, can_off)


## Zichtbaar uit: bestaande chrome (9-slice-kader + gouden lijnen) mee gedimd, tikvlak blijft 48x26.
func _set_action(b: Button, frame: NinePatchRect, on: bool) -> void:
	b.disabled = not on
	b.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
	var m := Color(1, 1, 1, 1.0 if on else 0.45)
	b.modulate = m
	if frame != null:
		frame.modulate = m


## Equip-knop: het gekozen tas-stuk uitrusten.
## Fase 8f: als de knop uit staat, ook bij directe aanroep (tests) niets wijzigen, niet opslaan, geen _say.
## De disabled-staat van Equip/Unequip wordt in _refresh_detail ververst; de early return hier is alleen een wacht.
func press_equip() -> Dictionary:
	if str(selected["kind"]) != "bag":
		return {"ok": false, "reason": "nothing_selected"}
	if equip_button.disabled:
		return _press_disabled(Rules.can_equip(c, str(selected["id"])))
	return equip_item(str(selected["id"]))


## Unequip-knop: het gekozen gedragen stuk terug in de tas, vak leeg. Geen goud. Via Rules.unequip + save_shop.
## Fase 8f: als de knop uit staat, ook bij directe aanroep (tests) niets wijzigen, niet opslaan, geen _say.
## De disabled-staat van Equip/Unequip wordt in _refresh_detail ververst; de early return hier is alleen een wacht.
func press_unequip() -> Dictionary:
	if str(selected["kind"]) != "slot":
		return {"ok": false, "reason": "nothing_selected"}
	if unequip_button.disabled:
		return _press_disabled(Rules.can_unequip(c, str(selected["slot"])))
	return unequip_slot(str(selected["slot"]))


## Weiger zonder mutatie/save/sfx; de bestaande hint blijft staan. last_text volgt de zichtbare hint
## zodat bestaande suites die last_text inspecteren groen blijven.
func _press_disabled(why: String) -> Dictionary:
	last_text = message_text()
	return {"ok": false, "reason": why if why != Rules.OK else "disabled"}


func unequip_slot(slot_id: String) -> Dictionary:
	var r := Rules.unequip(c, slot_id)
	if not bool(r["ok"]):
		_say(str(REASONS.get(str(r["reason"]), "Can't do that.")), false)
		return r
	var taken := str(r.get("id", ""))
	var label := str(Rules.item(taken).get("name", taken))
	if _persist():
		selected = {"kind": "slot", "slot": slot_id, "index": -1, "id": ""}
		_refresh()
		(slot_buttons[slot_id] as Button).grab_focus()
		_say("Unequipped %s." % label, true)
	else:
		_say(MSG_SAVE_FAILED, false)
		r = r.duplicate()
		r["ok"] = false
		r["reason"] = "save_failed"
		_refresh()
	return r


## Uitrusten uit de tas (alleen eigen stukken; niet-bezit/andere klasse/te laag level wordt geweigerd). Slaat bij succes
## meteen op. Geeft het regel-resultaat {ok, reason}.
func equip_item(id: String) -> Dictionary:
	var r := Rules.equip(c, id)
	if not bool(r["ok"]):
		_say(str(REASONS.get(str(r["reason"]), "Can't do that.")), false)
		return r
	var slot_id := str(Rules.item(id).get("slot", ""))
	if _persist():
		selected = {"kind": "slot", "slot": slot_id, "index": -1, "id": id}
		_refresh()
		(slot_buttons[slot_id] as Button).grab_focus()
		_say("Equipped %s." % str(Rules.item(id).get("name", id)), true)
	else:
		_say(MSG_SAVE_FAILED, false)
		r = r.duplicate()
		r["ok"] = false
		r["reason"] = "save_failed"
		_refresh()
	return r


## Zelfde opslag als de merchant: MpProgress.save_shop. Lukt dat niet, dan wordt het personage terug van schijf gelezen
## (de regels hadden het in het geheugen al gewijzigd).
func _persist() -> bool:
	var res := MpProgressC.save_shop(c.uid, c)
	if str(res.get("status", "")) == MpProgressC.STATUS_APPLIED:
		saved.emit(c.uid)
		return true
	c = Rules.load_character(slot)
	return false


func _say(text: String, good: bool) -> void:
	last_text = text
	show_message(text, MenuColors.INFO if good else MenuColors.WORSE)
	UiSfx.play(UiSfx.COINS if good else UiSfx.ERROR)

extends "res://scripts/ui/menu_screen.gd"
## MP-split fase 8: MP-personagescherm in de Archive Gate (touch-first, Engelse teksten). Opent via de Menu-knop, geen bord.
## Tabs: Stats | Gear | Bag. Alleen weergave + uitrusten: de regels zitten in MpMerchantRules.equip (zelfde klasse-/tier-poort
## als de merchant), de opslag in MpProgress.save_shop, de getallen in MpCharacterSheet (P2/P3/P4-data, geen eigen waarden).
## Na elk geslaagd uitrusten wordt meteen opgeslagen en komt `saved(uid)`; de Archive Gate zet daarop de roster-stat bij
## (zelfde pad als na een merchant-actie). Solo (EquipmentScreen/ItemsScreen) blijft onaangeroerd. Zie docs/mp_split/PHASE8.md.

signal saved(uid: String)

const Sheet := preload("res://scripts/mp/mp_character_sheet.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const Icons := preload("res://scripts/mp/mp_item_icons.gd")

const TAB_STATS := "stats"
const TAB_GEAR := "gear"
const TAB_BAG := "bag"
const TABS: Array[String] = [TAB_STATS, TAB_GEAR, TAB_BAG]
const TAB_NAMES := {"stats": "Stats", "gear": "Gear", "bag": "Bag"}
const HINTS := {
	"stats": "Your hero as the run builds it. Back to leave.",
	"gear": "Tap a piece to equip it. Buy more at the merchant.",
	"bag": "Gear in your bag is equipped on the Gear tab.",
}
const TAB_W := 40
const MSG_SAVE_FAILED := "Could not save. Try again."
const REASONS := {
	Rules.R_NOT_OWNED: "You don't have that.",
	Rules.R_CLASS: "Not for your class.",
	Rules.R_LEVEL: "Not at your level yet.",
	Rules.R_BAG_FULL: "Your bag is full.",
	Rules.R_UNKNOWN: "Can't equip that.",
}

## Slot (uid, name, class, look) van het eigen personage. Vóór add_child zetten.
var slot: Dictionary = {}
## Het personage zoals de merchant het ziet (MpMerchantRules.load_character). Tests mogen het vooraf zetten.
var c: MpCharacter = null
var tab := TAB_STATS
var last_text := ""
var tab_buttons: Dictionary = {}
var _scroll: ScrollContainer


func _build() -> void:
	if c == null:
		c = Rules.load_character(slot)
	_build_tabs()
	_wrap_scroll()
	_show_tab(TAB_STATS)


func _build_tabs() -> void:
	var at := back_button.get_index()
	for t in TABS:
		var tb := touch_row(UiMenu.button(str(TAB_NAMES[t])))
		tb.name = "Tab_" + t
		tb.custom_minimum_size = Vector2(TAB_W, ROW_H)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(_show_tab.bind(t))
		header_row.add_child(tb)
		header_row.move_child(tb, at)
		at += 1
		tab_buttons[t] = tb


func _wrap_scroll() -> void:
	var outer := content.get_parent()
	var at := content.get_index()
	_scroll = ScrollContainer.new()
	_scroll.name = "CharacterScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 6
	_scroll.follow_focus = true
	outer.remove_child(content)
	content.size_flags_vertical = Control.SIZE_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	outer.add_child(_scroll)
	outer.move_child(_scroll, at)


# --- tabs ------------------------------------------------------------------------------------

func _show_tab(t: String) -> void:
	tab = t
	set_hint(str(HINTS[t]))
	_refresh()


func show_stats() -> void:
	_show_tab(TAB_STATS)


func show_gear() -> void:
	_show_tab(TAB_GEAR)


func show_bag() -> void:
	_show_tab(TAB_BAG)


func _refresh() -> void:
	var sv := _scroll.scroll_vertical if _scroll != null else 0
	for t in tab_buttons:
		var tb: Button = tab_buttons[t]
		tb.add_theme_color_override("font_color", MenuColors.TITLE if t == tab else MenuColors.TEXT_DIM)
		UiMenu.set_label(tb, ("[%s]" if t == tab else "%s") % str(TAB_NAMES[t]))
	var who := c.name if c.name != "" else Sheet.class_name_of(c.class_id)
	header.text = "%s  Lv %d" % [who, c.level]
	for ch in content.get_children():
		content.remove_child(ch)
		ch.queue_free()
	match tab:
		TAB_GEAR:
			_fill_gear()
		TAB_BAG:
			_fill_bag()
		_:
			_fill_stats()
	_focus_first()
	_restore_scroll.call_deferred(sv)


func _restore_scroll(sv: int) -> void:
	if not is_inside_tree():
		return
	# Verbonden aan een methode van dit scherm: wordt het scherm ondertussen vrijgegeven, dan vervalt de verbinding vanzelf.
	get_tree().process_frame.connect(_apply_scroll.bind(sv), CONNECT_ONE_SHOT)


func _apply_scroll(sv: int) -> void:
	if _scroll != null and is_instance_valid(_scroll):
		_scroll.scroll_vertical = sv


func _focus_first() -> void:
	for ch in content.get_children():
		if ch is Button and (ch as Button).focus_mode != Control.FOCUS_NONE:
			(ch as Button).grab_focus()
			return


# --- Stats -----------------------------------------------------------------------------------

func _fill_stats() -> void:
	var role := MpClassDataC.role(c.class_id)
	content.add_child(UiMenu.label("%s  %s" % [Sheet.class_name_of(c.class_id), role], MenuColors.TITLE))
	content.add_child(UiMenu.label("Lv %d   %s" % [c.level, Sheet.exp_text(c)], MenuColors.TEXT))
	content.add_child(UiMenu.label("Gold %dg" % c.gold, MenuColors.TEXT))
	var grid := GridContainer.new()
	grid.name = "StatGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line in Sheet.stat_lines(c):
		var l := UiMenu.label(Sheet.stat_text(line), MenuColors.TEXT)
		l.name = "Stat_" + str(line["key"])
		l.set_meta("stat", str(line["key"]))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
	content.add_child(grid)


# --- Gear ------------------------------------------------------------------------------------

func _fill_gear() -> void:
	for s in Sheet.class_slots(c.class_id):
		content.add_child(UiMenu.label(str(Sheet.SLOT_NAMES.get(s, s)), MenuColors.TEXT_DIM))
		var rows := Sheet.gear_rows(c, s)
		if rows.is_empty():
			content.add_child(UiMenu.label("  Empty", MenuColors.TEXT_DIM))
			continue
		for r in rows:
			var id := str(r["id"])
			var text := "%s  T%d  %s" % [str(r["name"]), int(r["tier"]), Sheet.gear_stats(id)]
			var worn := bool(r["worn"])
			if worn:
				text += "  (worn)"
			var b := _row(text, id, "worn" if worn else "equip")
			if worn:
				b.pressed.connect(func() -> void: show_message("Already equipped.", MenuColors.INFO))
				_grey(b)
			else:
				b.pressed.connect(_on_equip.bind(id))
				if not bool(r["can_equip"]):
					_grey(b)
			content.add_child(b)


func _on_equip(id: String) -> void:
	equip_item(id)


## Uitrusten uit de tas (alleen eigen stukken; niet-bezit/andere klasse/te laag level wordt geweigerd). Slaat bij succes
## meteen op. Geeft het regel-resultaat {ok, reason}.
func equip_item(id: String) -> Dictionary:
	var r := Rules.equip(c, id)
	if not bool(r["ok"]):
		_say(str(REASONS.get(str(r["reason"]), "Can't do that.")), false)
		return r
	if _persist():
		_say("Equipped %s." % str(Rules.item(id).get("name", id)), true)
	else:
		_say(MSG_SAVE_FAILED, false)
		r = r.duplicate()
		r["ok"] = false
		r["reason"] = "save_failed"
	_refresh()
	return r


# --- Bag -------------------------------------------------------------------------------------

func _fill_bag() -> void:
	var full := c.bag_kinds() >= MpCharacterC.BAG_MAX_KINDS
	var l := UiMenu.label(Sheet.bag_text(c) + ("  (full)" if full else ""), MenuColors.WORSE if full else MenuColors.TEXT_DIM)
	l.name = "BagCount"
	content.add_child(l)
	var rows := Sheet.bag_rows(c)
	if rows.is_empty():
		content.add_child(UiMenu.label("Your bag is empty.", MenuColors.TEXT_DIM))
		return
	for r in rows:
		var id := str(r["id"])
		var b := _row("%s x%d" % [str(r["name"]), int(r["count"])], id, "bag")
		b.pressed.connect(_on_bag_row.bind(id))
		content.add_child(b)


func _on_bag_row(id: String) -> void:
	var it := Rules.item(id)
	if it.is_empty():
		show_message("Not equipment.", MenuColors.INFO)
		return
	show_message("T%d %s  %s. Equip it on the Gear tab." % [int(it["tier"]), str(Sheet.SLOT_NAMES.get(str(it["slot"]), "")),
			Sheet.gear_stats(id)], MenuColors.INFO)


# --- opslaan en meldingen --------------------------------------------------------------------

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


## Regel op tikmaat (ROW_TOUCH), 16px-icoon (categorie-icoon als het item geen eigen icoon heeft).
func _row(text: String, id: String, kind: String) -> Button:
	var b := UiMenu.button(text)
	b.custom_minimum_size.y = UiTouchC.ROW_TOUCH
	b.clip_text = true
	b.set_meta("id", id)
	b.set_meta("kind", kind)
	var it := Rules.item(id)
	var tex: Texture2D = Icons.tex16(id, str(it.get("slot", ""))) if not it.is_empty() else null
	if tex != null:
		b.icon = tex
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", Icons.SIZE16)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return b


## Voor tests: de rijen van het huidige tabblad.
func rows() -> Array[Button]:
	var out: Array[Button] = []
	for ch in content.get_children():
		if ch is Button and ch.has_meta("id"):
			out.append(ch)
	return out


func row(id: String, kind: String = "") -> Button:
	for b in rows():
		if str(b.get_meta("id")) == id and (kind == "" or str(b.get_meta("kind")) == kind):
			return b
	return null

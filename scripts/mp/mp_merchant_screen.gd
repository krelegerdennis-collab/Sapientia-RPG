extends "res://scripts/ui/menu_screen.gd"
## MP-split fase 11: merchant-scherm in de Archive Gate (touch-first, Engelse teksten). Zie docs/mp_split/PHASE11.md.
## Alle regels zitten in MpMerchantRules (kopen/verkopen/uitrusten/inruil), opslag in MpProgress.save_shop.
## Dit scherm doet alleen de weergave en roept die aan; solo (ShopScreen/ShopData/ItemIcons) blijft onaangeroerd.
## Tabs: Buy | Sell | Equip (geen drankjes in v1, P4 keuze 5b). Hogere tiers staan zichtbaar met slot-icoon en het
## level waarop ze opengaan, maar zijn niet te koop. Inruil is een eigen knop ("Trade in ..."), nooit automatisch.
## Na elke geslaagde actie wordt meteen opgeslagen en komt `saved(uid)`; de Archive Gate zet daarop de eigen
## host-rij bij (gasten: pas bij de volgende HELLO, PR C).

signal saved(uid: String)

const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const Icons := preload("res://scripts/mp/mp_item_icons.gd")

const TAB_BUY := "buy"
const TAB_SELL := "sell"
const TAB_EQUIP := "equip"
const TABS: Array[String] = [TAB_BUY, TAB_SELL, TAB_EQUIP]
const TAB_NAMES := {"buy": "Buy", "sell": "Sell", "equip": "Equip"}
const HINTS := {
	"buy": "Tap to buy. Trade in swaps your old piece.",
	"sell": "Tap an item to sell it. Back to leave.",
	"equip": "Tap an item to equip it. Back to leave.",
}
const SLOT_NAMES := {"wapen": "Weapon", "schild": "Shield", "helm": "Helm", "harnas": "Armor"}
const STAT_NAMES := {"atk": "ATK", "def": "DEF", "mag": "MAG", "mdef": "MDEF", "agi": "AGI"}
const STAT_ORDER: Array[String] = ["atk", "def", "mag", "mdef", "agi"]
const TAB_W := 40
const MSG_SAVE_FAILED := "Could not save. Try again."

## Slot (uid, name, class, look) van het eigen personage. Vóór add_child zetten.
var slot: Dictionary = {}
## Het personage zoals de merchant het ziet (MpMerchantRules.load_character). Tests mogen het vooraf zetten.
var c: MpCharacter = null
var tab := TAB_BUY
var last_text := ""
var tab_buttons: Dictionary = {}
var detail_row: HBoxContainer
var detail_frame: NinePatchRect
var detail_icon: TextureRect
var detail_name: Label
var detail_desc: Label
var detail_price: Label
var _scroll: ScrollContainer


func _build() -> void:
	if c == null:
		c = Rules.load_character(slot)
	_build_tabs()
	_wrap_scroll()
	_ensure_detail()
	_show_tab(TAB_BUY)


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
	_scroll.name = "MerchantScroll"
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


func _ensure_detail() -> void:
	# ART-voorstel: NinePatchRect 344x38 op (19,151), icoon (22,154), tekst x=57 (384x216, geen inset).
	# We houden het kader in de bestaande _outer-stroom (veilig gebied, geen overlap met lijst/hint);
	# hoogte 38, 9-slice 3, icoon 32px, 3px tussen icoon en tekst (zelfde verhouding).
	detail_frame = NinePatchRect.new()
	detail_frame.name = "ItemDetailFrame"
	detail_frame.texture = Icons.detail_frame()
	detail_frame.patch_margin_left = Icons.FRAME_SLICE
	detail_frame.patch_margin_top = Icons.FRAME_SLICE
	detail_frame.patch_margin_right = Icons.FRAME_SLICE
	detail_frame.patch_margin_bottom = Icons.FRAME_SLICE
	detail_frame.custom_minimum_size = Vector2(0, 38)
	detail_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_row = HBoxContainer.new()
	detail_row.name = "ItemDetail"
	detail_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	detail_row.offset_left = Icons.FRAME_SLICE
	detail_row.offset_top = Icons.FRAME_SLICE
	detail_row.offset_right = -Icons.FRAME_SLICE
	detail_row.offset_bottom = -Icons.FRAME_SLICE
	detail_row.add_theme_constant_override("separation", 3)
	detail_icon = _make_rect(Icons.SIZE32)
	detail_icon.name = "DetailIcon"
	detail_row.add_child(detail_icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	detail_name = UiMenu.label("", MenuColors.TITLE)
	detail_name.clip_text = true
	detail_desc = UiMenu.label("", MenuColors.TEXT_DIM)
	detail_desc.clip_text = true
	detail_price = UiMenu.label("", MenuColors.TEXT_DIM)
	detail_price.clip_text = true
	col.add_child(detail_name)
	col.add_child(detail_desc)
	col.add_child(detail_price)
	detail_row.add_child(col)
	detail_frame.add_child(detail_row)
	_outer.add_child(detail_frame)
	_outer.move_child(detail_frame, hint.get_index())
	_show_detail("")


## 32px-vak voor het echte 32px-icoon (nearest). Ontbreekt het bestand, dan 16px 2x (MpItemIcons.tex32).
static func _make_rect(px: int) -> TextureRect:
	var r := TextureRect.new()
	r.custom_minimum_size = Vector2(px, px)
	r.size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- tabs ------------------------------------------------------------------------------------

func _show_tab(t: String) -> void:
	tab = t
	set_hint(str(HINTS[t]))
	_refresh()


func show_buy() -> void:
	_show_tab(TAB_BUY)


func show_sell() -> void:
	_show_tab(TAB_SELL)


func show_equip() -> void:
	_show_tab(TAB_EQUIP)


func _refresh() -> void:
	var sv := _scroll.scroll_vertical if _scroll != null else 0
	for t in tab_buttons:
		var tb: Button = tab_buttons[t]
		tb.add_theme_color_override("font_color", MenuColors.TITLE if t == tab else MenuColors.TEXT_DIM)
		UiMenu.set_label(tb, ("[%s]" if t == tab else "%s") % str(TAB_NAMES[t]))
	header.text = "Merchant  Lv %d  %dg" % [c.level, c.gold]
	for ch in content.get_children():
		content.remove_child(ch)
		ch.queue_free()
	match tab:
		TAB_SELL:
			_fill_sell()
		TAB_EQUIP:
			_fill_equip()
		_:
			_fill_buy()
	_show_detail("")
	_focus_first()
	_restore_scroll.call_deferred(sv)


func _restore_scroll(sv: int) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if _scroll != null and is_instance_valid(_scroll):
		_scroll.scroll_vertical = sv


func _focus_first() -> void:
	for ch in content.get_children():
		if ch is Button and (ch as Button).focus_mode != Control.FOCUS_NONE:
			(ch as Button).grab_focus()
			return


# --- Buy -------------------------------------------------------------------------------------

## Alle koopwaar voor deze klasse (ook de tiers die nog dicht zijn; die zijn alleen te zien).
func buy_ids() -> Array[String]:
	var out: Array[String] = []
	for id in Rules.shop_ids():
		if c.class_id in (Rules.item(id)["wie"] as Array):
			out.append(id)
	return out


## Het t-1-stuk in hetzelfde vak dat je al hebt (tas of uitgerust) en verkoopbaar is. "" = geen.
func trade_in_for(id: String) -> String:
	var it := Rules.item(id)
	for old in Rules.shop_ids():
		var o := Rules.item(old)
		if str(o["slot"]) == str(it["slot"]) and int(o["tier"]) == int(it["tier"]) - 1 \
				and c.class_id in (o["wie"] as Array) and Rules.owns(c, old):
			return old
	return ""


func _fill_buy() -> void:
	var ids := buy_ids()
	if ids.is_empty():
		content.add_child(UiMenu.label("Nothing for sale.", MenuColors.TEXT_DIM))
		return
	var tier := 0
	for id in ids:
		var t := Rules.tier_of(id)
		if t != tier:
			tier = t
			var gate_lv := int(MpClassDataC.TIER_MIN_LEVEL.get(t, 99))
			content.add_child(UiMenu.label("Tier %d  (level %d)" % [t, gate_lv], MenuColors.TEXT_DIM))
		var why := Rules.can_buy(c, id)
		var nm := str(Rules.item(id)["name"])
		var text := "%s  %dg" % [nm, Rules.price(id)]
		var locked := why == Rules.R_LEVEL
		if locked:
			text = "%s  Lv %d" % [nm, int(MpClassDataC.TIER_MIN_LEVEL.get(Rules.tier_of(id), 99))]
		elif why == Rules.R_OWNED:
			text = "%s  Owned" % nm
		var b := _row(text, id, "buy", locked)
		b.pressed.connect(_on_buy.bind(id))
		if why != Rules.OK:
			_grey(b)  # dicht, in bezit, te weinig goud, tas vol: grijs (tikken geeft nog steeds de reden)
		content.add_child(b)
		if why == Rules.R_LEVEL or why == Rules.R_OWNED:
			continue
		var old := trade_in_for(id)
		if old != "":
			var net := Rules.price(id) - Rules.sell_price(old)
			var tb := _row("  Trade in %s  %dg" % [str(Rules.item(old)["name"]), net], id, "trade", false)
			tb.set_meta("trade_in", old)
			tb.pressed.connect(_on_trade.bind(id, old))
			if Rules.can_buy(c, id, old) != Rules.OK:
				_grey(tb)
			content.add_child(tb)


func _on_buy(id: String) -> void:
	var why := Rules.can_buy(c, id)
	if why != Rules.OK:
		_refuse(why, id)
		return
	buy(id)


func _on_trade(id: String, old: String) -> void:
	var why := Rules.can_buy(c, id, old)
	if why != Rules.OK:
		_refuse(why, id)
		return
	buy(id, old)


## Kopen (met trade_in alleen via de "Trade in"-knop). Slaat bij succes meteen op. Geeft het regel-resultaat.
func buy(id: String, trade_in: String = "") -> Dictionary:
	var r := Rules.buy(c, id, trade_in)
	if not bool(r["ok"]):
		_refuse(str(r["reason"]), id)
		return r
	var nm := str(Rules.item(id).get("name", id))
	if trade_in != "":
		return _done(r, "Traded in %s for %s." % [str(Rules.item(trade_in).get("name", trade_in)), nm])
	return _done(r, "Bought %s. Equip it on the Equip tab." % nm)


# --- Sell ------------------------------------------------------------------------------------

func sell_ids() -> Array[String]:
	var out: Array[String] = []
	for k in c.bag.keys():
		if not Rules.item(str(k)).is_empty():
			out.append(str(k))
	out.sort_custom(func(a, b): return _sort_gear(a, b))
	return out


func _sort_gear(a: String, b: String) -> bool:
	var ta := Rules.tier_of(a)
	var tb := Rules.tier_of(b)
	if ta != tb:
		return ta < tb
	return a < b


func _fill_sell() -> void:
	var ids := sell_ids()
	if ids.is_empty():
		content.add_child(UiMenu.label("Nothing to sell.", MenuColors.TEXT_DIM))
		return
	for id in ids:
		var it := Rules.item(id)
		var n := int(c.bag[id])
		var why := Rules.can_sell(c, id)
		var text := "%s x%d  %dg" % [str(it["name"]), n, Rules.sell_price(id)] if why == Rules.OK \
				else "%s x%d" % [str(it["name"]), n]
		var b := _row(text, id, "sell", false)
		b.pressed.connect(_on_sell.bind(id))
		if why != Rules.OK:
			_grey(b)
		content.add_child(b)


func _on_sell(id: String) -> void:
	var why := Rules.can_sell(c, id)
	if why != Rules.OK:
		_refuse(why, id)
		return
	sell(id)


func sell(id: String) -> Dictionary:
	var r := Rules.sell(c, id)
	if not bool(r["ok"]):
		_refuse(str(r["reason"]), id)
		return r
	return _done(r, "Sold %s for %dg." % [str(Rules.item(id).get("name", id)), Rules.sell_price(id)])


# --- Equip -----------------------------------------------------------------------------------

func _fill_equip() -> void:
	for s in MpCharacterC.EQUIP_SLOTS:
		var eid := str(c.equip.get(s, ""))
		if eid == "":
			continue
		var b := _row("%s: %s" % [str(SLOT_NAMES[s]), str(Rules.item(eid).get("name", eid))], eid, "worn", false)
		b.pressed.connect(func() -> void:
			show_message("Already equipped.", MenuColors.INFO))
		_grey(b)
		content.add_child(b)
	var any := false
	for id in sell_ids():
		var it := Rules.item(id)
		if not (c.class_id in (it["wie"] as Array)):
			continue
		any = true
		var ok := Rules.can_wear(c.class_id, c.level, id)
		var b := _row("%s  (%s)" % [str(it["name"]), str(SLOT_NAMES.get(str(it["slot"]), ""))], id, "equip", not ok)
		b.pressed.connect(_on_equip.bind(id))
		if not ok:
			_grey(b)
		content.add_child(b)
	if not any:
		content.add_child(UiMenu.label("Nothing else to equip.", MenuColors.TEXT_DIM))


func _on_equip(id: String) -> void:
	equip_item(id)


func equip_item(id: String) -> Dictionary:
	var r := Rules.equip(c, id)
	if not bool(r["ok"]):
		_refuse(str(r["reason"]), id)
		return r
	return _done(r, "Equipped %s." % str(Rules.item(id).get("name", id)))


# --- opslaan en meldingen --------------------------------------------------------------------

## Geslaagde actie: meteen opslaan (MpProgress.save_shop), dan melding en verversen. Lukt opslaan niet, dan wordt het
## personage terug van schijf gelezen (de regels hadden het in het geheugen al gewijzigd) en komt er een foutmelding.
func _done(r: Dictionary, text: String) -> Dictionary:
	if _persist():
		_say(text, true)
	else:
		_say(MSG_SAVE_FAILED, false)
		r = r.duplicate()
		r["ok"] = false
		r["reason"] = "save_failed"
	_refresh()
	return r


func _persist() -> bool:
	var res := MpProgressC.save_shop(c.uid, c)
	if str(res.get("status", "")) == MpProgressC.STATUS_APPLIED:
		saved.emit(c.uid)
		return true
	c = Rules.load_character(slot)
	return false


func _refuse(why: String, id: String) -> void:
	_say(reason_text(why, id), false)


func _say(text: String, good: bool) -> void:
	last_text = text
	show_message(text, MenuColors.INFO if good else MenuColors.WORSE)
	UiSfx.play(UiSfx.COINS if good else UiSfx.ERROR)


static func reason_text(why: String, id: String = "") -> String:
	match why:
		Rules.R_LEVEL:
			return "Unlocks at level %d." % int(MpClassDataC.TIER_MIN_LEVEL.get(Rules.tier_of(id), 99))
		Rules.R_OWNED:
			return "You already own this."
		Rules.R_GOLD:
			return "Not enough gold."
		Rules.R_BAG_FULL:
			return "Your bag is full."
		Rules.R_CLASS:
			return "Not for your class."
		Rules.R_TRADE_IN:
			return "Can't trade that in."
		Rules.R_NOT_OWNED:
			return "You don't have that."
		Rules.R_NOT_SELLABLE:
			return "Starter gear can't be sold."
		Rules.R_EQUIPPED:
			return "Equipped gear can't be sold."
		Rules.R_LAST_WEAPON:
			return "That's your last weapon."
		Rules.R_UNKNOWN:
			return "Not for sale."
	return "Can't do that."


# --- rijen en detail -------------------------------------------------------------------------

## Regel op tikmaat (ROW_TOUCH), 16px-icoon (slot-icoon voor een dichte tier), detail bij focus.
func _row(text: String, id: String, kind: String, locked: bool) -> Button:
	var b := UiMenu.button(text)
	b.custom_minimum_size.y = UiTouchC.ROW_TOUCH
	b.set_meta("id", id)
	b.set_meta("kind", kind)
	var tex: Texture2D = Icons.lock16() if locked else Icons.tex16(id, str(Rules.item(id).get("slot", "")))
	if tex != null:
		b.icon = tex
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", Icons.SIZE16)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.focus_entered.connect(_show_detail.bind(id))
	b.pressed.connect(_show_detail.bind(id))
	return b


func _show_detail(id: String) -> void:
	if detail_icon == null:
		return
	if id == "":
		detail_icon.texture = null
		detail_icon.visible = false
		detail_name.text = ""
		detail_desc.text = ""
		detail_price.text = ""
		return
	var it := Rules.item(id)
	if it.is_empty():
		_show_detail("")
		return
	detail_icon.texture = Icons.tex32(id, str(it["slot"]))
	detail_icon.visible = detail_icon.texture != null
	detail_name.text = str(it["name"])
	var stats: Array[String] = []
	for k in STAT_ORDER:
		if int(it.get(k, 0)) != 0:
			stats.append("%s %d" % [str(STAT_NAMES[k]), int(it[k])])
	detail_desc.text = "T%d %s  %s" % [int(it["tier"]), str(SLOT_NAMES.get(str(it["slot"]), "")), "  ".join(stats)]
	if Rules.has_item(id):
		var lv := int(MpClassDataC.TIER_MIN_LEVEL.get(int(it["tier"]), 99))
		detail_price.text = "Buy %dg  Sell %dg%s" % [Rules.price(id), Rules.sell_price(id),
				"  Unlocks at lv %d" % lv if c.level < lv else ""]
	else:
		detail_price.text = "Starter gear"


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

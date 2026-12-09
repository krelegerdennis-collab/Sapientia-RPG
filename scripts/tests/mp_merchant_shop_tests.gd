extends Node
## MP-split fase 11: merchant-scherm in de Archive Gate (Buy/Sell/Equip, T2-T5, tiers met slot, inruilknop, opslag,
## host-roster). Runner-only:
##   godot --path . -- --mpmerchantshoptest [--shots=<map>]
## Dekt: interact bij de merchant opent het scherm direct (geen gesprek), touch (ROW_TOUCH, veilig gebied), Engelse
## teksten, hogere tiers zichtbaar met slot en unlock-level (niet te koop), kopen/verkopen/uitrusten + meteen opslaan,
## inruil alleen via de eigen knop, opslagfout, host zet de eigen roster-stat bij, gast stuurt de nieuwe stat via HELLO (PR C), te weinig goud = grijs, dubbeltik veilig,
## echte relay (ROSTER opnieuw verstuurd), solo onaangetast. Regels/data zelf: --mpmerchanttest.
## Schrijft een eigen user://mp/progress.json en zet het oude bestand daarna terug. Zie docs/mp_split/PHASE11.md.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const Lobby := preload("res://scripts/net/lan_lobby.gd")
const Profile := preload("res://scripts/online/online_profile.gd")
const Rules := preload("res://scripts/mp/mp_merchant_rules.gd")
const MpProgressC := preload("res://scripts/mp/mp_progress.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const ScreenC := preload("res://scripts/mp/mp_merchant_screen.gd")
const IconsC := preload("res://scripts/mp/mp_item_icons.gd")

const GATE := "res://scenes/mp/archive_gate.tscn"
const PROGRESS := "user://mp/progress.json"
const RELAY_DIR := "res://relay"
const STEP := 8.0
const HOST_UID := "d11a0001"
const GUEST_UID := "d11a0002"
const MERCHANT_AT := Vector2(72, 122)
const ARCHIVIST_AT := Vector2(296, 116)
const SWORD2 := "mp_warrior_wapen_t2"
const SWORD3 := "mp_warrior_wapen_t3"
const SWORD1 := "mp_warrior_wapen_t1"
const HOST_PROFILE := {"uid": HOST_UID, "name": "Host", "class": "warrior", "stat": {"lv": 20, "eq": []}, "look": {
	"body": 0, "skin": 0, "hair": 1, "hair_color": 1, "top": 0, "top_color": 1,
	"bottom": 0, "bottom_color": 2, "head": 0, "class": "warrior"}}

var failures := 0
var passes := 0
var _relay_pid := 0
var _port := 0
var _url := ""
var _nodes: Array[Node] = []
var _progress_backup := ""
var _progress_had := false
var _shots := ""


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	print("=== mp_merchant_shop_tests ===")
	OS.unset_environment(Protocol.RELAY_URL_ENV)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shots="):
			_shots = str(a).substr(8)
	var party_before := JSON.stringify(GameState.party)
	var gold_before: int = GameState.gold
	_backup_progress()
	_data_and_decisions()
	await _screen_buy()
	await _screen_trade_in()
	await _screen_sell_equip()
	await _screen_save_failure()
	await _screen_touch_layout()
	await _screen_grey_double_tap()
	await _gate_host()
	await _gate_guest()
	_lobby_stat()
	if await _start_relay():
		await _relay_flow()
	_stop_relay()
	_solo_untouched()
	_restore_progress()
	if GameState.in_mp():
		GameState.exit_mp()
	UiTouch.insets_override = null
	check("solo: GameState.party en goud onaangetast", JSON.stringify(GameState.party) == party_before and GameState.gold == gold_before)
	var ok := failures == 0
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if ok else "FAIL", passes, failures])
	get_tree().quit(0 if ok else 1)


# --- besluiten P4 (regels/data zijn al gemerged; hier alleen dat het scherm ze volgt) -------------------

func _data_and_decisions() -> void:
	check("P4: prijstabel en verkoop komen uit merchant_gear.json (één tabel, schild 50%, 50% verkoop)",
			Rules.ensure_loaded() and Rules.price("mp_zwaar_schild_t2") == 100 and Rules.price("mp_zwaar_helm_t2") == 200
			and Rules.price(SWORD2) == 300 and Rules.sell_price(SWORD2) == 150)
	check("P4 5b: geen drankjes in v1: alle koopwaar is wapen/schild/helm/harnas",
			Rules.shop_ids().all(func(id): return Rules.SLOT_ORDER.has(str(Rules.item(id)["slot"]))))
	check("P4 4a: merchant alleen in de Archive Gate (niet in OnlineHal/hal, niet in solo)",
			not FileAccess.get_file_as_string("res://scripts/coop/online_hal.gd").contains("MerchantScreen")
			and FileAccess.get_file_as_string("res://scripts/mp/archive_gate.gd").contains("MerchantScreenC"))
	check("tabs: alleen Buy / Sell / Equip", ScreenC.TABS == ["buy", "sell", "equip"])
	var ids32: Array = _icon32_ids()
	check("32px-set: alle 60 ids uit de 16px-set hebben een echt 32x32-bestand", ids32.size() == 60
			and ids32.all(_has_tex32) and IconsC.has_icon32(SWORD2) and IconsC.tex32(SWORD2).get_width() == 32
			and IconsC.tex32(SWORD2).get_height() == 32)
	check("detailkader aanwezig (16x16, 9-slice 3)", IconsC.detail_frame() != null
			and IconsC.detail_frame().get_width() == 16 and IconsC.detail_frame().get_height() == 16)
	check("geen PLACEHOLDER-markering meer in icon- of schermcode",
			not FileAccess.get_file_as_string("res://scripts/mp/mp_item_icons.gd").contains("PLACEHOLDER")
			and not FileAccess.get_file_as_string("res://scripts/mp/mp_merchant_screen.gd").contains("PLACEHOLDER"))


# --- scherm: Buy ---------------------------------------------------------------------------------

func _screen_buy() -> void:
	_write_rec(HOST_UID, 1, 5000)
	var shop = await _shop("warrior")
	var want := Rules.shop_ids().filter(func(id): return "warrior" in (Rules.item(id)["wie"] as Array))
	var buy_rows: Array = shop.rows().filter(func(b): return str(b.get_meta("kind")) == "buy")
	check("lv 1: alle klasse-stukken staan erin (ook dichte tiers), geen andere klasse", buy_rows.size() == want.size()
			and shop.row("mp_mage_wapen_t2") == null and shop.row("mp_archer_wapen_t2") == null)
	check("lv 1: een dichte tier toont slot-icoon en het unlock-level (T2 Lv 9, T5 Lv 25)",
			shop.row(SWORD2).icon == IconsC.lock16() and str(shop.row(SWORD2).get_meta("label")).contains("Lv 9")
			and str(shop.row("mp_warrior_wapen_t5").get_meta("label")).contains("Lv 25"))
	check("tier-kopregels met het level", _labels(shop).any(func(t): return t.contains("Tier 2") and t.contains("level 9"))
			and _labels(shop).any(func(t): return t.contains("Tier 5") and t.contains("level 25")))
	shop.row(SWORD2).emit_signal("pressed")
	check("dichte tier: niet te koop, melding met level, niets gewijzigd",
			shop.last_text == "Unlocks at level 9." and shop.c.gold == 5000 and shop.c.bag.is_empty()
			and MpProgressC.record(HOST_UID)["gold"] == 5000)
	check("geen inruilregel bij een dichte tier", shop.rows().all(func(b): return str(b.get_meta("kind")) != "trade"))
	check("header toont level en goud", shop.header.text.contains("Lv 1") and shop.header.text.contains("5000g"))
	_free(shop)
	_write_rec(HOST_UID, 9, 350)
	shop = await _shop("warrior")
	check("lv 9: T2 open met prijs, T3 nog dicht", str(shop.row(SWORD2).get_meta("label")).contains("300g")
			and shop.row(SWORD2).icon != IconsC.lock16() and shop.row(SWORD3).icon == IconsC.lock16()
			and str(shop.row(SWORD3).get_meta("label")).contains("Lv 14"))
	shop.row(SWORD2).grab_focus()
	var tex: Texture2D = shop.detail_icon.texture
	check("detail bij focus: naam, T2 Weapon + ATK 20, Buy/Sell-prijs; echt 32px-icoon in een 32px-vak",
			shop.detail_name.text == "Gate Sword" and shop.detail_desc.text.contains("ATK 20") and shop.detail_desc.text.contains("Weapon")
			and shop.detail_price.text.contains("Buy 300g") and shop.detail_price.text.contains("Sell 150g")
			and tex != null and tex.get_width() == 32 and tex.get_height() == 32 and tex == IconsC.tex32(SWORD2)
			and shop.detail_icon.custom_minimum_size == Vector2(32, 32)
			and shop.detail_icon.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and shop.detail_icon.visible)
	check("detailkader om het paneel (NinePatchRect 9-slice 3, hoogte 38)", shop.detail_frame != null
			and shop.detail_frame.texture == IconsC.detail_frame()
			and shop.detail_frame.patch_margin_left == 3 and shop.detail_frame.patch_margin_top == 3
			and shop.detail_frame.patch_margin_right == 3 and shop.detail_frame.patch_margin_bottom == 3
			and shop.detail_frame.custom_minimum_size.y == 38.0)
	await _shot("merchant_detail_32")
	check("detail van een dichte tier meldt het unlock-level", _detail_after(shop, SWORD3).contains("Unlocks at lv 14"))
	var saved_uid := [""]
	shop.saved.connect(func(u: String) -> void: saved_uid[0] = u)
	shop.row(SWORD2).emit_signal("pressed")
	var rec := MpProgressC.record(HOST_UID)
	check("kopen: goud eraf, in de tas, meteen opgeslagen, saved(uid) afgegeven, Engelse melding",
			shop.c.gold == 50 and shop.c.bag.has(SWORD2) and int(rec["gold"]) == 50 and (rec["bag"] as Dictionary).has(SWORD2)
			and saved_uid[0] == HOST_UID and shop.last_text == "Bought Gate Sword. Equip it on the Equip tab.")
	check("na kopen: 'Owned', geen nieuwe koop", str(shop.row(SWORD2).get_meta("label")).contains("Owned"))
	shop.row(SWORD2).emit_signal("pressed")
	check("al in bezit: melding, geen afschrijving", shop.last_text == "You already own this." and shop.c.gold == 50
			and int(MpProgressC.record(HOST_UID)["gold"]) == 50)
	var shield := "mp_zwaar_schild_t2"
	shop.row(shield).emit_signal("pressed")
	check("te weinig goud: melding, niets gewijzigd (ook niet op schijf)", shop.last_text == "Not enough gold." and shop.c.gold == 50
			and not shop.c.bag.has(shield) and int(MpProgressC.record(HOST_UID)["gold"]) == 50)
	saved_uid[0] = ""
	shop.row(shield).emit_signal("pressed")
	check("een geweigerde actie geeft geen saved()", saved_uid[0] == "")
	_free(shop)
	# volle tas
	var full := {}
	var n := 0
	for id in Rules.shop_ids():
		if not ("warrior" in (Rules.item(id)["wie"] as Array)) and n < MpCharacterC.BAG_MAX_KINDS:
			full[id] = 1
			n += 1
	_write_rec(HOST_UID, 9, 5000, full)
	shop = await _shop("warrior")
	shop.row(SWORD2).emit_signal("pressed")
	check("volle tas: melding, niet gekocht", shop.last_text == "Your bag is full." and shop.c.gold == 5000 and not shop.c.bag.has(SWORD2))
	_free(shop)
	# andere klasse: eigen aanbod
	_write_rec(HOST_UID, 30, 5000)
	shop = await _shop("mage")
	check("mage: eigen wapen + licht harnas, geen zwaar schild", shop.row("mp_mage_wapen_t5") != null and shop.row("mp_licht_harnas_t5") != null
			and shop.row("mp_zwaar_schild_t2") == null and shop.row(SWORD2) == null)
	_free(shop)


# --- scherm: inruil ------------------------------------------------------------------------------

func _screen_trade_in() -> void:
	_write_rec(HOST_UID, 14, 1000, {}, {"wapen": SWORD2})
	var shop = await _shop("warrior")
	var tr: Button = shop.row(SWORD3, "trade")
	check("inruilknop onder T3 als je T2 (uitgerust) hebt; netto = prijs - verkoopwaarde",
			tr != null and str(tr.get_meta("label")).contains("Trade in Gate Sword") and str(tr.get_meta("label")).contains("450g")
			and str(tr.get_meta("trade_in")) == SWORD2)
	check("geen inruilknop voor T2 (T1 is niet verkoopbaar)", shop.row(SWORD2, "trade") == null)
	shop.row(SWORD3, "buy").emit_signal("pressed")
	check("gewone koop ruilt NOOIT automatisch in: T3 in de tas, T2 blijft uitgerust, goud -600",
			shop.c.bag.has(SWORD3) and str(shop.c.equip["wapen"]) == SWORD2 and shop.c.gold == 400
			and str(MpProgressC.record(HOST_UID)["equip"]["wapen"]) == SWORD2)
	_free(shop)
	_write_rec(HOST_UID, 14, 1000, {}, {"wapen": SWORD2})
	shop = await _shop("warrior")
	shop.row(SWORD3, "trade").emit_signal("pressed")
	var rec := MpProgressC.record(HOST_UID)
	check("Trade in: T3 komt in het vak, T2 verkocht, goud 1000 + 150 - 600 = 550, opgeslagen",
			str(shop.c.equip["wapen"]) == SWORD3 and not shop.c.bag.has(SWORD2) and shop.c.gold == 550
			and str(rec["equip"]["wapen"]) == SWORD3 and int(rec["gold"]) == 550
			and shop.last_text == "Traded in Gate Sword for Rune Sword.")
	_free(shop)
	_write_rec(HOST_UID, 14, 100, {}, {"wapen": SWORD2})
	shop = await _shop("warrior")
	shop.row(SWORD3, "trade").emit_signal("pressed")
	check("inruil met te weinig goud (100 + 150 < 600): weigert, niets gewijzigd", shop.last_text == "Not enough gold."
			and str(shop.c.equip["wapen"]) == SWORD2 and shop.c.gold == 100)
	_free(shop)


# --- scherm: Sell en Equip -----------------------------------------------------------------------

func _screen_sell_equip() -> void:
	_write_rec(HOST_UID, 14, 0, {SWORD2: 1, SWORD1: 1}, {"wapen": SWORD3})
	var shop = await _shop("warrior")
	shop.show_sell()
	check("Sell-tab toont de tas met verkoopprijs; T1 zonder prijs", shop.row(SWORD2) != null and str(shop.row(SWORD2).get_meta("label")).contains("150g")
			and shop.row(SWORD1) != null and not str(shop.row(SWORD1).get_meta("label")).contains("g"))
	shop.row(SWORD1).emit_signal("pressed")
	check("T1 verkopen: melding, niets gewijzigd", shop.last_text == "Starter gear can't be sold." and shop.c.gold == 0 and shop.c.bag.has(SWORD1))
	shop.row(SWORD2).emit_signal("pressed")
	check("T2 verkopen: +150, uit de tas, opgeslagen", shop.c.gold == 150 and not shop.c.bag.has(SWORD2)
			and int(MpProgressC.record(HOST_UID)["gold"]) == 150 and shop.last_text == "Sold Gate Sword for 150g.")
	var r: Dictionary = shop.sell(SWORD3)
	check("uitgerust stuk verkopen: geweigerd met Engelse melding", not bool(r["ok"]) and shop.last_text == "Equipped gear can't be sold." and shop.c.gold == 150)
	shop.show_equip()
	check("Equip-tab: eerst wat je draagt, dan tas-stukken", shop.row(SWORD3, "worn") != null and shop.row(SWORD1, "equip") != null)
	shop.row(SWORD1, "equip").emit_signal("pressed")
	var rec := MpProgressC.record(HOST_UID)
	check("uitrusten: T1 in het vak, T3 terug in de tas, opgeslagen", str(shop.c.equip["wapen"]) == SWORD1 and shop.c.bag.has(SWORD3)
			and str(rec["equip"]["wapen"]) == SWORD1 and (rec["bag"] as Dictionary).has(SWORD3))
	shop.row(SWORD3, "equip").emit_signal("pressed")
	check("T3 uitrusten op lv 14 mag; stat-sleutel (zoals HELLO) bevat T3, niet T1",
			str(shop.c.equip["wapen"]) == SWORD3 and _wire_eq().has(SWORD3) and not _wire_eq().has(SWORD1))
	_free(shop)
	_write_rec(HOST_UID, 9, 0, {SWORD3: 1})
	shop = await _shop("warrior")
	shop.show_equip()
	shop.row(SWORD3, "equip").emit_signal("pressed")
	check("tier boven level uitrusten: melding met level, niets gewijzigd", shop.last_text == "Unlocks at level 14." and shop.c.bag.has(SWORD3))
	var worn: Button = shop.row(SWORD1, "worn")
	worn.emit_signal("pressed")
	check("een gedragen stuk: 'Already equipped.'", shop.message_text() == "Already equipped.")
	_free(shop)
	var msgs: Array[String] = ["Bought Gate Sword. Equip it on the Equip tab.", ScreenC.MSG_SAVE_FAILED]
	for why in [Rules.R_GOLD, Rules.R_BAG_FULL, Rules.R_OWNED, Rules.R_CLASS, Rules.R_TRADE_IN, Rules.R_NOT_SELLABLE,
			Rules.R_EQUIPPED, Rules.R_LAST_WEAPON, Rules.R_NOT_OWNED, Rules.R_UNKNOWN, Rules.R_LEVEL]:
		msgs.append(ScreenC.reason_text(str(why), SWORD2))
	check("alle meldingen zijn Engels (ASCII, geen Nederlandse woorden)", msgs.all(_english))


func _english(t: String) -> bool:
	return t.to_ascii_buffer().size() == t.length() and not (" niet" in t or " goud" in t or "Te " in t or " je " in t)


func _tabs_ok(shop) -> bool:
	for t in ["buy", "sell", "equip"]:
		if not shop.tab_buttons.has(t) or not (shop.tab_buttons[t] as Button).is_in_group("touch_row"):
			return false
	return true


func _wire_eq() -> Array:
	var row := {"uid": HOST_UID, "class": "warrior"}
	return MpCharacterC.from_slot(MpProgressC.with_progress(row)).stat_key()["eq"]


# --- scherm: opslagfout --------------------------------------------------------------------------

func _screen_save_failure() -> void:
	_write_rec(HOST_UID, 9, 350)
	var shop = await _shop("warrior")
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string("{kapot")
	f.close()
	var got := [false]
	shop.saved.connect(func(_u: String) -> void: got[0] = true)
	var r: Dictionary = shop.buy(SWORD2)
	check("opslag mislukt (corrupt bestand): foutmelding, geen saved(), bestand blijft ongemoeid, personage terug van schijf",
			not bool(r["ok"]) and str(r["reason"]) == "save_failed" and shop.last_text == "Could not save. Try again." and not got[0]
			and FileAccess.get_file_as_string(PROGRESS) == "{kapot" and not shop.c.bag.has(SWORD2))
	_free(shop)


# --- scherm: touch en indeling -------------------------------------------------------------------

func _screen_touch_layout() -> void:
	_write_rec(HOST_UID, 14, 800, {SWORD1: 1}, {"wapen": SWORD2})
	UiTouch.insets_override = Vector4(10, 6, 12, 8)
	var shop = await _shop("warrior")
	var vp: Rect2 = shop.root.get_viewport().get_visible_rect()
	var rows: Array[Button] = shop.rows()
	check("rijen op tikmaat (>= ROW_TOUCH) en iets te kiezen", not rows.is_empty() and rows.all(func(b): return b.custom_minimum_size.y >= UiTouch.ROW_TOUCH))
	check("tabs Buy/Sell/Equip met tikvlak (touch_row), Back-knop aanwezig", _tabs_ok(shop) and shop.back_button != null)
	check("veilig gebied: venster en inhoud binnen de inset", is_equal_approx(shop._outer.offset_left, ScreenC.PAD_X + 10.0)
			and is_equal_approx(shop._outer.offset_right, -(ScreenC.PAD_X + 12.0)))
	await get_tree().process_frame
	await get_tree().process_frame
	check("lijst, detail en hint passen binnen het scherm en overlappen niet", shop._scroll.get_global_rect().end.y <= shop.detail_row.get_global_rect().position.y + 1.0
			and shop.detail_row.get_global_rect().end.y <= shop.hint.get_global_rect().position.y + 1.0
			and shop.hint.get_global_rect().end.y <= vp.end.y + 1.0 and shop.header_row.get_global_rect().end.x <= vp.end.x + 1.0)
	await get_tree().process_frame
	shop._scroll.ensure_control_visible(shop.row(SWORD3, "trade"))
	await get_tree().process_frame
	await _shot("merchant_buy_lv14_trade_in")
	shop.show_sell()
	await _shot("merchant_sell")
	shop.back()
	await get_tree().process_frame
	check("Back sluit het scherm", not is_instance_valid(shop) or shop.is_queued_for_deletion())
	UiTouch.insets_override = null
	_write_rec(HOST_UID, 1, 0)
	shop = await _shop("warrior")
	await _shot("merchant_buy_lv1_locked")
	_free(shop)


# --- scherm: grijs bij te weinig goud, dubbeltik (PR C, optioneel) -------------------------------

func _screen_grey_double_tap() -> void:
	var shield := "mp_zwaar_schild_t2"
	_write_rec(HOST_UID, 9, 150)
	var shop = await _shop("warrior")
	check("te weinig goud (150): het T2-zwaard (300g) is grijs, het schild (100g) niet",
			bool(shop.row(SWORD2).get_meta("greyed", false)) and not bool(shop.row(shield).get_meta("greyed", false)))
	check("een dichte tier en een bezit-rij blijven ook grijs", bool(shop.row(SWORD3).get_meta("greyed", false)))
	shop.row(SWORD2).emit_signal("pressed")
	check("grijs maar tikbaar: geeft de reden, niets gewijzigd", shop.last_text == "Not enough gold." and shop.c.gold == 150 and not shop.c.bag.has(SWORD2))
	_free(shop)
	_write_rec(HOST_UID, 9, 5000)
	shop = await _shop("warrior")
	check("genoeg goud: niets grijs behalve dichte tiers", not bool(shop.row(SWORD2).get_meta("greyed", false))
			and not bool(shop.row(shield).get_meta("greyed", false)) and bool(shop.row(SWORD3).get_meta("greyed", false)))
	_free(shop)
	# dubbeltik: twee 'pressed' op dezelfde (net verwijderde) knop in dezelfde frame
	_write_rec(HOST_UID, 9, 350)
	shop = await _shop("warrior")
	var saves := [0]
	shop.saved.connect(func(_u: String) -> void: saves[0] += 1)
	var btn: Button = shop.row(SWORD2)
	btn.emit_signal("pressed")
	btn.emit_signal("pressed")
	check("dubbeltik op Buy: eenmaal betaald (350 - 300), eenmaal in de tas, eenmaal opgeslagen",
			shop.c.gold == 50 and int(shop.c.bag.get(SWORD2, 0)) == 1 and int(MpProgressC.record(HOST_UID)["gold"]) == 50 and saves[0] == 1
			and shop.last_text == "You already own this.")
	_free(shop)
	_write_rec(HOST_UID, 14, 1000, {}, {"wapen": SWORD2})
	shop = await _shop("warrior")
	saves[0] = 0
	shop.saved.connect(func(_u: String) -> void: saves[0] += 1)
	var tb: Button = shop.row(SWORD3, "trade")
	tb.emit_signal("pressed")
	tb.emit_signal("pressed")
	check("dubbeltik op Trade in: eenmaal ingeruild (goud 550, T3 uitgerust, T2 weg), niet twee keer",
			shop.c.gold == 550 and str(shop.c.equip["wapen"]) == SWORD3 and not shop.c.bag.has(SWORD2) and not shop.c.bag.has(SWORD3) and saves[0] == 1)
	_free(shop)
	_write_rec(HOST_UID, 14, 0, {SWORD2: 1}, {"wapen": SWORD3})
	shop = await _shop("warrior")
	shop.show_sell()
	var sb: Button = shop.row(SWORD2)
	sb.emit_signal("pressed")
	sb.emit_signal("pressed")
	check("dubbeltik op Sell: eenmaal verkocht (+150), de tweede tik vindt niets meer", shop.c.gold == 150 and not shop.c.bag.has(SWORD2)
			and int(MpProgressC.record(HOST_UID)["gold"]) == 150 and shop.last_text == "You don't have that.")
	_free(shop)


# --- Archive Gate, host --------------------------------------------------------------------------

func _gate_host() -> void:
	_write_rec(HOST_UID, 9, 350)
	var gate = await _mp_gate()
	var lob := _stub_lobby(true, [])
	gate.lobby = lob
	gate.show_rows(lob.slots)
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	check("merchant: interact opent het scherm direct (geen gesprek, geen 'isn't open yet')", _open_ok(gate) and gate.last_notice != ArchiveGate.MSG_MERCHANT)
	check("tijdens de winkel: lijst toont de T2-stukken van de klasse", gate.merchant_open() and gate._merchant.row(SWORD2) != null)
	var n_before: int = gate.get_children().filter(func(c): return c.name == "MerchantScreen").size()
	gate.interact()
	check("tweede interact opent geen tweede scherm", gate.get_children().filter(func(c): return c.name == "MerchantScreen").size() == n_before)
	check("lopen staat stil en de winkel pakt de aanrakingen", gate.coop_poll_local_input()["stick"] == Vector2.ZERO and gate.claims_touch(Vector2(5, 5)))
	check("dungeon- en circuitpaneel dicht zolang de winkel open is", not gate.picker_open() and not gate.colo_panel_open())
	# kopen + uitrusten -> host-rij
	gate._merchant.buy(SWORD2)
	check("kopen (alleen in de tas) verandert de roster-stat niet", not _row_eq(lob).has(SWORD2))
	gate._merchant.equip_item(SWORD2)
	check("uitrusten: de host zet de eigen roster-stat bij (stat.eq bevat T2, lv 9)", _row_eq(lob).has(SWORD2)
			and int((lob.host_party_row()["stat"] as Dictionary)["lv"]) == 9)
	gate.close_merchant()
	await get_tree().process_frame
	check("close_merchant sluit het scherm", not gate.merchant_open())
	gate.place_local(ARCHIVIST_AT + Vector2(0, 12))
	gate.interact()
	check("archivaris blijft dicht (zelfde melding als voorheen)", gate._last_notice_kind == "archivist" and gate.last_notice == "The archivist has nothing for you yet.")
	gate.place_local(Vector2(176, 150))
	gate.interact()
	check("ver van de merchant: niets opent", not gate.merchant_open())
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	gate.interact()
	check("opnieuw openen na sluiten werkt", gate.merchant_open())
	lob.phase = LanLobby.Phase.LOST
	await get_tree().process_frame
	await get_tree().process_frame
	check("lobby weg tijdens de winkel: scherm sluit vanzelf", not gate.merchant_open())
	_free_gate(gate, lob)
	# zonder eigen personage in de lobby
	gate = await _mp_gate()
	lob = _stub_lobby(true, [])
	(lob.slots[0] as Dictionary).erase("class")
	gate.lobby = lob
	gate.show_rows(lob.slots)
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	gate.interact()
	check("zonder klasse/uid in de lobby: geen scherm, nette Engelse melding", not gate.merchant_open() and gate.last_notice == ArchiveGate.MSG_MERCHANT)
	_free_gate(gate, lob)


# --- Archive Gate, gast --------------------------------------------------------------------------

func _gate_guest() -> void:
	_write_rec(GUEST_UID, 9, 350)
	var gate = await _mp_gate()
	var lob := _stub_lobby(false, [{"slot": 1, "seat": 1, "peer_id": 0, "uid": GUEST_UID, "name": "Guest", "class": "warrior",
		"wire_controller": "remote", "stat": {"lv": 9, "eq": []}}])
	lob.local_slot = 1
	(lob.slots[0] as Dictionary)["peer_id"] = 0
	gate.lobby = lob
	gate.show_rows(lob.slots)
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	check("gast: eigen record-uid in de winkel (niet die van de host)", _open_ok(gate) and gate._merchant.c.uid == GUEST_UID)
	gate._merchant.buy(SWORD2)
	gate._merchant.equip_item(SWORD2)
	check("gast: opgeslagen onder het eigen uid", (MpProgressC.record(GUEST_UID)["equip"] as Dictionary).get("wapen", "") == SWORD2)
	check("gast zonder echte verbinding (stub): niets te versturen, de roster blijft ongewijzigd", not (((lob.slots[1] as Dictionary)["stat"] as Dictionary)["eq"] as Array).has(SWORD2))
	check("gast: de volgende HELLO (online_packet) draagt wel de nieuwe uitrusting",
			(CoopLobbyScreen.online_packet({"uid": GUEST_UID, "name": "Guest", "class": "warrior"})["stat"]["eq"] as Array).has(SWORD2))
	_free_gate(gate, lob)


# --- LanLobby.set_host_stat ----------------------------------------------------------------------

func _lobby_stat() -> void:
	var lob := _stub_lobby(true, [])
	var changed := [0]
	lob.roster_changed.connect(func() -> void: changed[0] += 1)
	check("set_host_stat: geldige stat (lv 20 + T2) wordt gezet", lob.set_host_stat({"lv": 20, "eq": [SWORD2]})
			and ((lob.host_party_row()["stat"] as Dictionary)["eq"] as Array) == [SWORD2] and changed[0] == 1)
	check("set_host_stat: zelfde stat = geen wijziging, geen nieuwe roster", not lob.set_host_stat({"lv": 20, "eq": [SWORD2]}) and changed[0] == 1)
	check("set_host_stat: T5 op lv 5 wordt gesaneerd zoals bij HELLO (lv 1, geen gear)",
			lob.set_host_stat({"lv": 5, "eq": ["mp_warrior_wapen_t5"]}) and (lob.host_party_row()["stat"] as Dictionary) == {"lv": 1, "eq": []})
	lob.is_host = false
	check("set_host_stat: een gast kan het niet", not lob.set_host_stat({"lv": 20, "eq": [SWORD2]}))
	lob.free()


# --- relay: host zet bij, ROSTER opnieuw; gast stuurt HELLO (PR C), host ziet het ------------------------------

func _relay_flow() -> void:
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var store: OnlineProfile = Profile.new()
	store.load_profile()
	store.create_slot(0, "Neo", "mage")
	var guest_uid := str(store.get_slot(0).get("uid", ""))
	_write_rec(HOST_UID, 20, 5000)
	_write_rec(guest_uid, 20, 5000, {}, null, false)
	var host := _lobby("ShopHost")
	check("host v2 start", host.host_relay_v2(_url, HOST_PROFILE) == OK)
	if not await _wait(func() -> bool: return host.room_code != ""):
		check("kamercode", false)
		return
	var g1 := _lobby("ShopGuest")
	g1.profile_store = store
	g1.join_relay_v2(_url, host.room_code, _packet(store.get_slot(0)))
	var full := await _wait(func() -> bool: return host.player_count() == 2 and g1.phase == LanLobby.Phase.IN)
	check("relay: host + gast", full)
	if not full:
		return
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	await get_tree().process_frame
	gate.lobby = host
	gate.show_rows(host.slots)
	gate.place_local(MERCHANT_AT + Vector2(0, 12))
	gate.interact()
	check("relay: host opent de winkel", gate.merchant_open())
	gate._merchant.buy(SWORD2)
	await get_tree().create_timer(0.4).timeout
	check("relay: kopen alleen (tas) brengt T2 nog niet bij de gast (de stat-sleutel telt alleen wat uitgerust is)", not _guest_view_eq(g1, HOST_UID).has(SWORD2))
	gate._merchant.equip_item(SWORD2)
	var got := await _wait(func() -> bool: return _guest_view_eq(g1, HOST_UID).has(SWORD2))
	check("relay: na uitrusten stuurt de host de ROSTER opnieuw: de gast ziet T2 op de host-rij", got)
	var host_row := host.host_party_row()
	check("relay: host-rij en gast-roster zijn gelijk (lv 20, T2)", got and (host_row["stat"] as Dictionary)["eq"] == _guest_view_eq(g1, HOST_UID))
	gate.close_merchant()
	await get_tree().process_frame
	# gast winkelt: de nieuwe stat gaat in een HELLO naar de host (PR C)
	var gate_g = (load(GATE) as PackedScene).instantiate()
	gate_g.auto_lobby = false
	add_child(gate_g)
	await get_tree().process_frame
	gate_g.lobby = g1
	gate_g.show_rows(g1.slots)
	gate_g.place_local(MERCHANT_AT + Vector2(0, 12))
	gate_g.interact()
	check("relay: gast opent de winkel", gate_g.merchant_open() and gate_g._merchant.c.uid == guest_uid)
	var weapon := "mp_mage_wapen_t2"
	gate_g._merchant.buy(weapon)
	gate_g._merchant.equip_item(weapon)
	var host_sees := await _wait(func() -> bool: return _host_view_eq(host, guest_uid).has(weapon))
	check("relay (PR C): de gast kocht en rustte uit; de host ziet het zonder rejoin (host-roster heeft T2 op de gast-rij)",
			host_sees and (MpProgressC.record(guest_uid)["equip"] as Dictionary).get("wapen", "") == weapon)
	check("relay (PR C): de gast ziet het ook op de eigen rij na de ROSTER van de host", await _wait(func() -> bool: return _guest_view_eq(g1, guest_uid).has(weapon)))
	gate_g.lobby = null
	remove_child(gate_g)
	gate_g.free()
	gate.lobby = null
	remove_child(gate)
	gate.free()
	GameState.exit_mp()


func _host_view_eq(host: LanLobby, uid: String) -> Array:
	return _guest_view_eq(host, uid)


func _guest_view_eq(g: LanLobby, uid: String) -> Array:
	for row in g.slots:
		if str(row.get("uid", "")) == uid and row.get("stat", null) is Dictionary:
			return ((row["stat"] as Dictionary).get("eq", []) as Array).duplicate()
	return []


# --- solo ----------------------------------------------------------------------------------------

func _solo_untouched() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var solo_files := ["res://scripts/ui/shop_screen.gd", "res://scripts/data/shop_data.gd", "res://scripts/npc.gd",
		"res://scripts/data/item_icons.gd", "res://assets/ui/icons/items/MAPPING.csv"]
	check("solo-winkel en solo-iconen kennen de MP-merchant niet (geen verwijzing naar MpMerchant/MpItemIcons/mp_merchant)",
			solo_files.all(_no_mp_refs))
	check("MP-iconen komen uit eigen map assets/ui/icons/mp/ (alle 48 koopstukken aanwezig)", IconsC.has_icon(SWORD2)
			and Rules.shop_ids().all(_has_icon))


# --- hulp ----------------------------------------------------------------------------------------

func _no_mp_refs(p: String) -> bool:
	var t := FileAccess.get_file_as_string(p)
	return not t.contains("MpMerchant") and not t.contains("MpItemIcons") and not t.contains("mp_merchant")


func _has_icon(id: String) -> bool:
	return IconsC.has_icon(id)


func _icon32_ids() -> Array:
	var out: Array = []
	var d := DirAccess.open("res://assets/ui/icons/mp")
	if d == null:
		return out
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n.ends_with(".png"):
			out.append(n.get_basename())
		n = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


func _has_tex32(id: String) -> bool:
	var t: Texture2D = IconsC.tex32(id)
	return IconsC.has_icon32(id) and t != null and t.get_width() == 32 and t.get_height() == 32


func _open_ok(gate) -> bool:
	gate.interact()
	return gate.merchant_open()


func _labels(shop) -> Array:
	var out: Array = []
	for ch in shop.content.get_children():
		if ch is Label:
			out.append((ch as Label).text)
	return out


func _detail_after(shop, id: String) -> String:
	shop.row(id).grab_focus()
	return shop.detail_price.text


func _row_eq(lob: LanLobby) -> Array:
	var st: Variant = lob.host_party_row().get("stat", {})
	return ((st as Dictionary).get("eq", []) as Array) if st is Dictionary else []


func _shop(class_id: String):
	var shop = ScreenC.new()
	shop.slot = {"uid": HOST_UID, "name": "T", "class": class_id}
	add_child(shop)
	for _i in 3:
		await get_tree().process_frame
	return shop


func _free(shop) -> void:
	if is_instance_valid(shop):
		remove_child(shop)
		shop.free()


func _mp_gate():
	var s: MpSession = MpSessionC.new()
	s.set_seat_hero(0, BuilderC.build_hero(0, "warrior", "Host", BuilderC.starter_key("warrior")), true)
	if GameState.in_mp():
		GameState.exit_mp()
	GameState.enter_mp(s, true)
	var gate = (load(GATE) as PackedScene).instantiate()
	gate.auto_lobby = false
	add_child(gate)
	for _i in 3:
		await get_tree().process_frame
	return gate


func _stub_lobby(as_host: bool, extra: Array) -> LanLobby:
	var lob: LanLobby = Lobby.new()
	lob.is_host = as_host
	lob.local_slot = 0
	lob.protocol_version = Protocol.VERSION_ONLINE
	lob.phase = LanLobby.Phase.IN
	var rows: Array = [{"slot": 0, "seat": 0, "peer_id": Protocol.HOST_PEER_ID, "uid": HOST_UID, "name": "Host", "class": "warrior",
		"wire_controller": "local", "caps": ["colo"], "stat": {"lv": 9, "eq": []}}]
	rows.append_array(extra)
	lob.slots.assign(rows)
	add_child(lob)
	return lob


func _free_gate(gate, lob: LanLobby) -> void:
	gate.lobby = null
	remove_child(gate)
	gate.free()
	lob.queue_free()
	if GameState.in_mp():
		GameState.exit_mp()


func _write_rec(uid: String, level: int, gold: int, bag: Dictionary = {}, equip: Variant = null, replace_all: bool = true) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://mp"))
	var chars := {}
	if not replace_all and FileAccess.file_exists(PROGRESS):
		var prev: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS))
		if prev is Dictionary and (prev as Dictionary).get("chars", null) is Dictionary:
			chars = (prev as Dictionary)["chars"]
	var rec := MpProgressC.empty_record()
	rec["level"] = level
	rec["gold"] = gold
	rec["bag"] = bag.duplicate()
	if equip is Dictionary:
		rec["equip"] = (equip as Dictionary).duplicate()
	chars[uid] = rec
	var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": MpProgressC.FORMAT_VERSION, "chars": chars}))
	f.close()


func _backup_progress() -> void:
	_progress_had = FileAccess.file_exists(PROGRESS)
	_progress_backup = FileAccess.get_file_as_string(PROGRESS) if _progress_had else ""


func _restore_progress() -> void:
	if _progress_had:
		var f := FileAccess.open(PROGRESS, FileAccess.WRITE)
		f.store_string(_progress_backup)
		f.close()
	elif FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	check("voortgang hersteld zoals voor de suite", FileAccess.file_exists(PROGRESS) == _progress_had
			and (not _progress_had or FileAccess.get_file_as_string(PROGRESS) == _progress_backup))


func _shot(name: String) -> void:
	if _shots == "":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_shots.path_join(name + ".png"))


func _wait(pred: Callable, seconds: float = STEP) -> bool:
	var left := seconds
	while left > 0.0:
		if pred.call():
			return true
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		left -= float(Time.get_ticks_msec() - before) / 1000.0
	return pred.call()


func _packet(slot: Dictionary) -> Dictionary:
	var class_id := str(slot.get("class", ""))
	var look: Dictionary = (slot.get("look", {}) as Dictionary).duplicate() if slot.get("look", {}) is Dictionary else {}
	look["class"] = class_id
	return {"uid": str(slot.get("uid", "")), "name": str(slot.get("name", "")), "class": class_id, "look": look}


func _lobby(node_name: String) -> LanLobby:
	var lobby: LanLobby = Lobby.new()
	lobby.name = node_name
	add_child(lobby)
	_nodes.append(lobby)
	return lobby


func _start_relay() -> bool:
	var dir := ProjectSettings.globalize_path(RELAY_DIR)
	var out: Array = []
	if OS.execute("node", ["--version"], out) != 0:
		check("node gevonden", false)
		return false
	if not DirAccess.dir_exists_absolute(dir.path_join("node_modules/ws")):
		var npm_out: Array = []
		if OS.execute("npm", ["ci", "--prefix", dir, "--no-audit", "--no-fund", "--silent"], npm_out, true) != 0:
			check("npm ci in relay/", false)
			return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 1111
	for i in 40:
		var port := rng.randi_range(50000, 58000)
		var probe := TCPServer.new()
		if probe.listen(port, "127.0.0.1") == OK:
			probe.stop()
			_port = port
			break
	if _port == 0:
		check("vrije poort", false)
		return false
	OS.set_environment("RELAY_QUIET", "1")
	_relay_pid = OS.create_process("node", [dir.path_join("server.js"), "--port=%d" % _port])
	if _relay_pid <= 0:
		check("relay-proces gestart", false)
		return false
	_url = "ws://127.0.0.1:%d" % _port
	var up := await _wait(_relay_accepts_tcp, 10.0)
	check("relay luistert", up)
	return up


func _relay_accepts_tcp() -> bool:
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host("127.0.0.1", _port) != OK:
		return false
	for i in 50:
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			break
		OS.delay_msec(10)
	var ok := tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED
	tcp.disconnect_from_host()
	return ok


func _stop_relay() -> void:
	for n in _nodes:
		if is_instance_valid(n) and n.has_method("close"):
			n.close()
			n.queue_free()
	_nodes.clear()
	if _relay_pid > 0:
		OS.kill(_relay_pid)
		_relay_pid = 0

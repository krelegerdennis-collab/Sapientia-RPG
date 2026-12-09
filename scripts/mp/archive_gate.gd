class_name ArchiveGate
extends OnlineHal
## MP-split fase 7: Archive Gate-hub. Zelfde lobby/ready/start als OnlineHal,
## op de goedgekeurde P6-layout. Geen gevecht. Easy is de werkende dungeon-modus.
## Fase 11: de merchant (MERCHANT_POINT) opent het merchant-scherm (MpMerchantScreen: Buy/Sell/Equip, T2-T5). Na een
## aankoop zet de HOST de eigen roster-stat bij (LanLobby.set_host_stat); een GAST stuurt de nieuwe stat in het bestaande
## HELLO-pakket (LanLobby.refresh_own_stat, PR C) en de host stuurt ROSTER opnieuw.
## Fase 12 PR C: Colosseum-bord op de gereserveerde plek (layout "reserved", 32x32 aan de muur rechtsboven) met een
## circuitpaneel (Easy/Normal/Hard). Altijd zichtbaar; dichte circuits tonen het lock-frame (zoals Normal/Hard).
## Open = OnlineHal.colo_plate_open (host-record, RULE_HOST; elke mens heeft "colo"). Start via press_start_colo.

const MpHubResetC := preload("res://scripts/mp/mp_hub_reset.gd")
const MerchantScreenC := preload("res://scripts/mp/mp_merchant_screen.gd")
const CharacterScreenC := preload("res://scripts/mp/mp_character_screen.gd")
const MpCharacterC := preload("res://scripts/mp/mp_character.gd")
const LAYOUT_PATH := "res://data/mp/archive_gate_A_layout.json"
const WINDOW_TEX := preload("res://assets/ui/window.png")
const LOCK_PATH := "res://assets/ui/mp_hub/icon_lock_16.png"
const PLATE_PATHS := {
	"easy": "res://assets/ui/mp_hub/mode_plate_easy.png",
	"normal": "res://assets/ui/mp_hub/mode_plate_normal.png",
	"hard": "res://assets/ui/mp_hub/mode_plate_hard.png",
}
const PLATE_SIZE := Vector2(64, 48)
const LABEL_WELL := Rect2(6, 32, 52, 12)  # x6..57, y32..44
const PANEL_SIZE := Vector2(214, 96)
const PLATE_POS := [Vector2(7, 17), Vector2(73, 17), Vector2(139, 17)]
const GATE_POINT := Vector2(192, 88)
const MERCHANT_POINT := Vector2(72, 122)
const ARCHIVIST_POINT := Vector2(296, 116)
const CAMERA_CENTER := Vector2(192, 112)
## Alleen als er (nog) geen eigen personage in de lobby is (geen uid/klasse): dan kan het scherm niet openen.
const MSG_MERCHANT := "The merchant isn't open yet."
## Fase 8: knop "Menu" (rechtsboven, onder de knoppenrij) en de menu-actie openen het personagescherm (geen bord).
const MENU_BTN_SIZE := Vector2(44, 25)
## Onder de knoppenrij (x-marge 2). y wordt in _build_menu_button van de rij-onderkant genomen.
const MENU_BTN_POS := Vector2(2, 22)
## P10 HUD variant B (RAAD-19): ButtonRow + Menu in de Archive Gate naar links, zodat het 32x32 Colosseum-muurbord
## vrij blijft als geen colo-/moduspaneel open is. De verschuiving wordt bij runtime berekend (zie _shift_gate_hud).
## Marges in stage-px: tussen HUD-rechts en bord-links, en tussen HUD-links en de linkerrand van de viewport.
const GATE_HUD_BOARD_MARGIN := 2.0
const GATE_HUD_EDGE_MARGIN := 2.0
const MSG_ARCHIVIST := "The archivist has nothing for you yet."
const COLO_BOARD_PATH := "res://assets/sprites/mp_hub/colosseum_board.png"
const COLO_BOARD_FRAME := Vector2i(32, 32)
const COLO_BOARD_FRAMES := 2
const COLO_BOARD_MS := 400
## Onder-midden van layout reserved.colosseum_board [320, 16, 352, 48].
const COLO_BOARD_POS := Vector2(336, 48)
## Waar de speler staat om het bord te gebruiken (onder het bord, rechts van het archivarisbureau).
const COLO_POINT := Vector2(340, 64)
## TEMPORARY ASSUMPTION: bij overlap van interact-cirkels (BOARD_REACH) wint
## het dichtstbijzijnde doel. Bij gelijke afstand geldt deze volgorde (de
## oude first-match-keten).
const INTERACT_TARGETS: Array[String] = ["gate", "colo", "merchant", "archivist"]
## RAAD-19 option B: floor pads + corner brackets for Colosseum and archivist only.
const CUE_PAD_ACTIVE_PATH := "res://assets/ui/mp_hub/interact_pad_active.png"
const CUE_PAD_RANGE_PATH := "res://assets/ui/mp_hub/interact_pad_range.png"
const CUE_BRACKET_PATH := "res://assets/ui/mp_hub/interact_brackets.png"
const CUE_PAD_SIZE := Vector2(24, 12)
const CUE_PAD_FRAMES := 4
const CUE_PAD_FRAME_MS := 160
## Top-left of the 24x12 pad. Archivaris: default formula anchor-(12,6). Colosseum: SPEC offset (12,0) so the pad sits on the wood at (328, 64), not on the platform lip.
const CUE_PAD_POS := {
	"colo": Vector2(328, 64),
	"archivist": Vector2(284, 110),
}
## Target boxes [x0,y0,x1,y1) exclusive, room px. Brackets use inset 2.
const CUE_BOX := {
	"colo": Rect2(320, 16, 32, 32),
	"archivist": Rect2(272, 58, 48, 48),
}
const CUE_BRACKET_CELL := 12
const CUE_BRACKET_INSET := 2
const CUE_BRACKET_CORNERS: Array[String] = ["tl", "tr", "bl", "br"]
const CUE_KINDS: Array[String] = ["colo", "archivist"]
const COLO_MODES: Array[String] = ["easy", "normal", "hard"]
const MSG_COLO_LOCKED := "The Colosseum is locked."
const MSG_COLO_GUEST := "The host picks the circuit."
const MSG_COLO_WAIT := "Everyone must be ready first."
## Review #639: shown to a guest opening the panel while the host has no circuit unlocked yet (or is an old host).
const MSG_COLO_HOST_LOCKED := "The host hasn't unlocked this mode yet."
const FRAME_NORMAL := 0
const FRAME_PRESSED := 1
const FRAME_LOCKED := 2
const FRAME_SELECTED := 3

const GATE_SPAWNS: Array[Vector2] = [
	Vector2(176, 144), Vector2(208, 144), Vector2(176, 176), Vector2(208, 176),
]

var _layout: Dictionary = {}
var _colliders: Array[Rect2] = []
var _anim_sprites: Array[Sprite2D] = []
var _mode_panel: Control
var _plate_views: Dictionary = {}
var _last_notice_kind := ""
var _colo_panel: Control
var _colo_views: Dictionary = {}
var _colo_board: Sprite2D
var _colo_lock: Sprite2D
var _merchant: Node
var _character: Node
var _menu_btn: Button
var _cue_pads: Dictionary = {}
var _cue_brackets: Dictionary = {}
var _cue_prev: Dictionary = {}
var _pad_pulse_acc := 0.0
var _pad_pulse_frame := 0
var _panel_dismiss: Control
## Laatst toegepaste verberg-staat van _sync_panel_hud; null = nog niet toegepast.
var _panel_hud_hide_applied: Variant = null
## Basis-offsets (vóór verschuiving) van ButtonRow en Menu; x = offset_left, y = offset_right.
var _gate_hud_base: Dictionary = {}
var _gate_hud_shift := 0.0
## TEMPORARY ASSUMPTION: past de HUD niet tussen linkerrand/touch-knoppen en het bord, dan wint "op het scherm
## blijven" (en joystick/A/B vrij): de verschuiving wordt begrensd en er blijft bord-overlap over.
var _gate_hud_shift_clamped := false
var _gate_hud_shift_queued := false


func _ready() -> void:
	_load_layout()
	_build_room()
	super._ready()
	if _camera != null:
		_camera.position = CAMERA_CENTER
	_style_mode_panel()
	_style_colo_panel()
	_build_panel_dismiss()
	_fit_hud_touch()
	_build_menu_button()
	_queue_gate_hud_shift()
	_sync_panel_hud()
	MpHubResetC.apply_game_state()


func _process(delta: float) -> void:
	super._process(delta)
	_tick_anims(delta)
	_sync_interact_cues(delta)
	if (merchant_open() or character_open()) and (lobby == null or lobby.phase != LanLobby.Phase.IN):
		close_merchant()
		close_character()
	# Zelfde regel als merchant/personage: geen lobby of fase != IN sluit het paneel en zet de HUD terug.
	if _hub_panel_open() and (lobby == null or lobby.phase != LanLobby.Phase.IN):
		close_picker()
	if _hub_panel_open() and Input.is_action_just_pressed("cancel"):
		close_picker()
	elif Input.is_action_just_pressed("menu"):
		open_character()
	_sync_menu_button()


func spawn_position(seat: int) -> Vector2:
	return GATE_SPAWNS[seat] if seat >= 0 and seat < GATE_SPAWNS.size() else GATE_SPAWNS[0]


func _boot_bounds() -> void:
	_walk_rect = Rect2(16, 48, 352, 176)
	_blocks = true


func _blocked(at: Vector2) -> bool:
	var exit := Rect2(176, 208, 32, 16)
	if exit.has_point(at):
		return false
	if at.x < 16.0 or at.x >= 368.0 or at.y < 48.0 or at.y >= 224.0:
		return true
	for r in _colliders:
		if r.has_point(at):
			return true
	return false


func _tile_solid(_at: Vector2) -> bool:
	return false


func interact_anchor(kind: String) -> Vector2:
	match kind:
		"gate":
			return GATE_POINT
		"colo":
			return COLO_POINT
		"merchant":
			return MERCHANT_POINT
		"archivist":
			return ARCHIVIST_POINT
		_:
			return Vector2.INF


## Dichtstbijzijnde doel binnen BOARD_REACH; "" als er niets in bereik is.
## Gelijke afstand: eerste in INTERACT_TARGETS.
func interact_target(at: Vector2) -> String:
	var best := ""
	var best_d := INF
	for kind in INTERACT_TARGETS:
		var d := at.distance_to(interact_anchor(kind))
		if d <= BOARD_REACH and d < best_d:
			best = kind
			best_d = d
	return best


func interact() -> void:
	if merchant_open() or character_open():
		return
	# TEMPORARY ASSUMPTION: interact sluit een open circuit- of moduspaneel en zet de HUD terug.
	if _hub_panel_open():
		close_picker()
		return
	var body := local_body()
	if body == null:
		if near_board():
			open_picker()
		return
	match interact_target(body.position):
		"gate":
			open_picker()
		"colo":
			open_colo_panel()
		"merchant":
			if not open_merchant():
				_last_notice_kind = "merchant"
				show_notice(MSG_MERCHANT)
		"archivist":
			_last_notice_kind = "archivist"
			show_notice(MSG_ARCHIVIST)


func open_picker() -> void:
	if _colo_panel != null:
		_colo_panel.visible = false
	if _mode_panel != null:
		_mode_panel.visible = true
	super.open_picker()
	if _picker != null:
		_picker.visible = false
	_refresh_plates()
	_sync_panel_hud()


func close_picker() -> void:
	if _mode_panel != null:
		_mode_panel.visible = false
	if _colo_panel != null:
		_colo_panel.visible = false
	super.close_picker()
	_sync_panel_hud()


func picker_open() -> bool:
	return (_mode_panel != null and _mode_panel.visible) or colo_panel_open() or super.picker_open()


## Fase 12 PR C: circuitpaneel van het Colosseum-bord (host en gast; alleen de host kan een open circuit kiezen).
func open_colo_panel() -> void:
	if _colo_panel == null:
		return
	if _mode_panel != null:
		_mode_panel.visible = false
	_colo_panel.visible = true
	_refresh_colo()
	if not COLO_MODES.any(func(m): return colo_plate_open(m)):
		if lobby != null and not lobby.is_host:
			_last_notice_kind = "colo_host_locked"
			show_notice(MSG_COLO_HOST_LOCKED)
		else:
			_last_notice_kind = "colo_locked"
			show_notice(MSG_COLO_LOCKED)
	_sync_panel_hud()


func colo_panel_open() -> bool:
	return _colo_panel != null and _colo_panel.visible


## Fase 11: het merchant-scherm (direct, geen gesprek). Alleen met een eigen personage in de lobby (uid + klasse).
func open_merchant() -> bool:
	if merchant_open():
		return true
	if character_open():
		return false
	var row := _local_row()
	var uid := str(row.get("uid", ""))
	var cls := str(row.get("class", row.get("class_id", "")))
	if uid == "" or cls == "":
		return false
	if _mode_panel != null:
		_mode_panel.visible = false
	if _colo_panel != null:
		_colo_panel.visible = false
	_sync_panel_hud()
	var shop = MerchantScreenC.new()
	shop.name = "MerchantScreen"
	shop.slot = {"uid": uid, "name": str(row.get("name", "")), "class": cls}
	shop.saved.connect(_on_merchant_saved)
	shop.closed.connect(func() -> void: _merchant = null)
	add_child(shop)
	shop.quiet()
	_merchant = shop
	return true


## Fase 8: het personagescherm (stats, uitrusting, tas). Zelfde voorwaarde als de merchant: eigen personage in de lobby.
func open_character() -> bool:
	if character_open():
		return true
	if merchant_open() or lobby == null or lobby.phase != LanLobby.Phase.IN:
		return false
	var row := _local_row()
	var uid := str(row.get("uid", ""))
	var cls := str(row.get("class", row.get("class_id", "")))
	if uid == "" or cls == "":
		return false
	if _mode_panel != null:
		_mode_panel.visible = false
	if _colo_panel != null:
		_colo_panel.visible = false
	_sync_panel_hud()
	var screen = CharacterScreenC.new()
	screen.name = "CharacterScreen"
	screen.slot = {"uid": uid, "name": str(row.get("name", "")), "class": cls}
	screen.saved.connect(_on_merchant_saved)
	screen.closed.connect(func() -> void: _character = null)
	add_child(screen)
	screen.quiet()
	_character = screen
	return true


func character_open() -> bool:
	return _character != null and is_instance_valid(_character) and not _character.is_queued_for_deletion()


func close_character() -> void:
	if character_open():
		_character.close()
	_character = null


func menu_button() -> Button:
	return _menu_btn


## Circuitpaneel of dungeon-moduspaneel zichtbaar.
func _hub_panel_open() -> bool:
	return colo_panel_open() or (_mode_panel != null and _mode_panel.visible)


## Verberg Ready/Start/Leave zolang een hub-paneel open is; herstel bij sluiten.
## Menu volgt in _sync_menu_button. Het sluitvlak vangt tikken buiten het 214x96-paneel.
func _sync_panel_hud() -> void:
	var hide := _hub_panel_open()
	if _panel_hud_hide_applied != null and bool(_panel_hud_hide_applied) == hide:
		return
	_panel_hud_hide_applied = hide
	if _row != null:
		_row.visible = not hide
	if _panel_dismiss != null:
		_panel_dismiss.visible = hide


## Volledig sluitvlak onder de panelen (boven de kamer). Onzichtbaar; vangt tikken.
func _build_panel_dismiss() -> void:
	var root := _hud.get_node_or_null("HudRoot") as Control if _hud != null else null
	if root == null or _panel_dismiss != null:
		return
	_panel_dismiss = Control.new()
	_panel_dismiss.name = "PanelDismiss"
	_panel_dismiss.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_dismiss.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_dismiss.visible = false
	_panel_dismiss.gui_input.connect(_on_panel_dismiss_gui)
	root.add_child(_panel_dismiss)
	# Onder ModePanel/ColoPanel houden, zodat de platen tikbaar blijven.
	var idx := root.get_child_count() - 1
	for n in [_mode_panel, _colo_panel]:
		if n != null and n.get_parent() == root:
			idx = mini(idx, n.get_index())
	root.move_child(_panel_dismiss, maxi(0, idx))


## TEMPORARY ASSUMPTION: een tik buiten het 214x96-paneel sluit het en zet de HUD terug.
func _on_panel_dismiss_gui(event: InputEvent) -> void:
	if not _hub_panel_open():
		return
	var tap := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		tap = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		tap = (event as InputEventScreenTouch).pressed
	if not tap:
		return
	close_picker()
	var vp := _panel_dismiss.get_viewport() if _panel_dismiss != null else get_viewport()
	if vp != null:
		vp.set_input_as_handled()


## Archive Gate HUD: Ready/Start/Leave minstens TOUCH_MIN hoog. Emote-knoppen blijven 18.
## De knoppenrij groeit naar beneden; de Menu-knop schuift mee (geen overlap, bestaande suite).
func _fit_hud_touch() -> void:
	var h := UiTouch.TOUCH_MIN
	for btn in [_ready_btn, _start_btn, _leave_btn]:
		if btn != null:
			var m: Vector2 = btn.custom_minimum_size
			btn.custom_minimum_size = Vector2(m.x, maxf(m.y, h))
	if _row != null:
		_row.offset_top = 2.0
		_row.offset_bottom = 2.0 + h


## "Menu"-knop in de HUD, onder de knoppenrij rechtsboven (tikvlak >= UiTouch.TOUCH_MIN, binnen het veilige gebied).
func _build_menu_button() -> void:
	var root := _hud.get_node_or_null("HudRoot") as Control if _hud != null else null
	if root == null:
		return
	var ins := UiTouch.insets(root.get_viewport())
	var pos := MENU_BTN_POS
	if _row != null:
		pos = Vector2(MENU_BTN_POS.x, _row.offset_bottom)
	_menu_btn = _text_button("Menu", "MenuButton")
	_menu_btn.custom_minimum_size = MENU_BTN_SIZE
	_menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_menu_btn.offset_left = -(MENU_BTN_SIZE.x + pos.x + ins.z)
	_menu_btn.offset_right = -(pos.x + ins.z)
	_menu_btn.offset_top = pos.y + ins.y
	_menu_btn.offset_bottom = pos.y + MENU_BTN_SIZE.y + ins.y
	_menu_btn.pressed.connect(open_character)
	_menu_btn.visible = false
	var ic := TextureRect.new()
	ic.name = "MenuIcon"
	ic.texture = CharacterScreenC.art("menu_icon_character")
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.position = Vector2(3, 4)
	ic.size = Vector2(16, 16)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_btn.add_child(ic)
	# Eigen label rechts van het icoon; knoptekst blijft "Menu" maar is onzichtbaar, zodat de 44x25-maat niet groeit.
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		_menu_btn.add_theme_color_override(k, Color(0, 0, 0, 0))
	var lab := Label.new()
	lab.name = "MenuText"
	lab.text = "Menu"
	lab.position = Vector2(20, 5)
	lab.add_theme_font_size_override("font_size", 10)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_btn.add_child(lab)
	root.add_child(_menu_btn)


## Plant een herberekening aan het eind van het frame, zodat offsets, viewport en bord dezelfde maat hebben.
## Meerdere aanvragen in één frame worden samengevoegd. Ook bij viewport size_changed.
func _queue_gate_hud_shift() -> void:
	if _gate_hud_shift_queued:
		return
	_gate_hud_shift_queued = true
	_run_queued_gate_hud_shift.call_deferred()


func _run_queued_gate_hud_shift() -> void:
	# De canvas-transformatie van het bord (camera) is pas na het tekenen van het frame bijgewerkt.
	_gate_hud_shift_queued = false
	await RenderingServer.frame_post_draw
	if is_inside_tree():
		_shift_gate_hud()



## P10 HUD variant B: verschuif ButtonRow en Menu naar links (alleen deze gate; OnlineHal ongewijzigd).
## Doel: HUD-rechts <= bord-links - GATE_HUD_BOARD_MARGIN, maar HUD-links >= viewportrand + GATE_HUD_EDGE_MARGIN
## en geen overlap met joystick/A/B. Geen verticale overlap met het bord, of HUD al links van het bord => verschuiving 0.
func _shift_gate_hud() -> void:
	if _row == null and _menu_btn == null:
		return
	if _gate_hud_base.is_empty():
		for c: Control in [_row, _menu_btn]:
			if c != null:
				_gate_hud_base[c] = Vector2(c.offset_left, c.offset_right)
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_queue_gate_hud_shift):
			vp.size_changed.connect(_queue_gate_hud_shift)
	var shift := 0.0
	_gate_hud_shift_clamped = false
	var hud := _gate_hud_base_rect()
	var board := _gate_board_screen_rect()
	if hud.has_area() and board.has_area() and _gate_ranges_overlap(hud.position.y, hud.end.y, board.position.y, board.end.y):
		var need := hud.end.x - (board.position.x - GATE_HUD_BOARD_MARGIN)
		if need > 0.0:
			var limit := _gate_hud_left_limit(hud)
			shift = minf(need, maxf(0.0, limit))
			_gate_hud_shift_clamped = shift < need - 0.01
	_gate_hud_shift = shift
	for c: Control in _gate_hud_base:
		var base: Vector2 = _gate_hud_base[c]
		c.offset_left = base.x - shift
		c.offset_right = base.y - shift


## Huidige verschuiving (stage-px naar links) en of die begrensd is.
func gate_hud_shift() -> float:
	return _gate_hud_shift


func gate_hud_shift_clamped() -> bool:
	return _gate_hud_shift_clamped


## HUD-rechthoek (rij + Menu) in stage-coördinaten zoals zonder verschuiving.
func _gate_hud_base_rect() -> Rect2:
	var acc := Rect2()
	var any := false
	for c: Control in _gate_hud_base:
		var base: Vector2 = _gate_hud_base[c]
		var cur := c.get_global_rect()
		var parent := c.get_parent() as Control
		var pr := parent.get_global_rect() if parent != null else get_viewport().get_visible_rect()
		var left := pr.position.x + pr.size.x * c.anchor_left + base.x
		var right := pr.position.x + pr.size.x * c.anchor_right + base.y
		var r := Rect2(left, cur.position.y, right - left, cur.size.y)
		acc = r if not any else acc.merge(r)
		any = true
	return acc


## Hoeveel de HUD naar links mag: tot linkerrand + marge, en tot rechts van joystick/A/B als die verticaal overlappen.
func _gate_hud_left_limit(hud: Rect2) -> float:
	var vp := get_viewport().get_visible_rect()
	# Notch/safe area links: zelfde API als de Menu-knop (_build_menu_button gebruikt UiTouch.insets(...).z rechts).
	var ins := UiTouch.insets(get_viewport())
	var min_left := vp.position.x + ins.x + GATE_HUD_EDGE_MARGIN
	var touch := get_node_or_null("TouchControls/Control") as Control
	if touch != null and touch.has_method("button_rects"):
		var xf := touch.get_global_transform_with_canvas()
		for tr in touch.button_rects():
			var r: Rect2 = tr
			var sr := Rect2(xf * r.position, r.size * xf.get_scale())
			if _gate_ranges_overlap(hud.position.y, hud.end.y, sr.position.y, sr.end.y) and sr.position.x < hud.end.x:
				min_left = maxf(min_left, sr.end.x + GATE_HUD_EDGE_MARGIN)
	return hud.position.x - min_left


func _gate_ranges_overlap(a0: float, a1: float, b0: float, b1: float) -> bool:
	return a0 < b1 and b0 < a1


## Het Colosseum-muurbord in stage-coördinaten (canvas-transformatie inclusief camera).
func _gate_board_screen_rect() -> Rect2:
	var s := _colo_board
	if s == null or not is_instance_valid(s):
		s = get_node_or_null("Objects/colosseum_board") as Sprite2D
	if s == null:
		return Rect2()
	var r := s.get_rect()
	var xf := s.get_global_transform_with_canvas()
	var pts := [xf * r.position, xf * (r.position + Vector2(r.size.x, 0.0)),
			xf * (r.position + Vector2(0.0, r.size.y)), xf * r.end]
	var mn: Vector2 = pts[0]
	var mx: Vector2 = pts[0]
	for p in pts:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
	return Rect2(mn, mx - mn)


## Alleen zichtbaar als er een eigen personage in de lobby is (zelfde voorwaarde als open_character), niet tijdens een scherm.
func _sync_menu_button() -> void:
	if _menu_btn == null:
		return
	var row := _local_row()
	var ready_ := lobby != null and lobby.phase == LanLobby.Phase.IN and str(row.get("uid", "")) != "" \
			and str(row.get("class", row.get("class_id", ""))) != ""
	_menu_btn.visible = ready_ and not merchant_open() and not character_open() and not _hub_panel_open()
	_sync_panel_hud()


func merchant_open() -> bool:
	return _merchant != null and is_instance_valid(_merchant) and not _merchant.is_queued_for_deletion()


func close_merchant() -> void:
	if merchant_open():
		_merchant.close()
	_merchant = null


## De eigen rij in de lobby (stoel = local_slot). Leeg zonder lobby.
func _local_row() -> Dictionary:
	if lobby == null:
		return {}
	for row in lobby.slots:
		if int(row.get("slot", row.get("seat", -1))) == lobby.local_slot:
			return row
	return {}


## Na een aankoop/verkoop/uitrusten: de stat-sleutel uit de opgeslagen voortgang (zoals bij HELLO) gaat naar de lobby.
## Host: zet de eigen roster-rij bij en stuurt ROSTER opnieuw (PR B). Gast (PR C): stuurt de nieuwe stat in het bestaande
## HELLO-pakket naar de host; die saneert en stuurt ROSTER opnieuw, zodat host en andere gasten het zien. Alleen bij een wijziging.
func _on_merchant_saved(uid: String) -> void:
	if lobby == null:
		return
	var row := _local_row()
	if str(row.get("uid", "")) != uid:
		return
	var slot_row := {"uid": uid, "class": str(row.get("class", row.get("class_id", "")))}
	var stat: Dictionary = MpCharacterC.from_slot(MpProgressC.with_progress(slot_row)).stat_key()
	if lobby.is_host:
		lobby.set_host_stat(stat)
	else:
		lobby.refresh_own_stat(stat)


func coop_poll_local_input() -> Dictionary:
	if merchant_open() or character_open():
		return {"stick": Vector2.ZERO, "buttons": 0, "lock_idx": -1}
	return super.coop_poll_local_input()


func _on_start_game() -> void:
	close_merchant()
	close_character()
	super._on_start_game()


func claims_touch(viewport_pos: Vector2) -> bool:
	if merchant_open() or character_open():
		return true
	if _hub_panel_open():
		# Verborgen HUD-knoppen claimen niet; het sluitvlak + paneel wel (tik sluit of kiest een circuit).
		return true
	if _menu_btn != null and _menu_btn.is_visible_in_tree() and _menu_btn.get_global_rect().has_point(viewport_pos):
		return true
	if super.claims_touch(viewport_pos):
		return true
	return false


func _launch_run(body: Dictionary) -> void:
	MpHubResetC.apply_game_state()
	super._launch_run(body)


func _resume_lobby(lob: LanLobby) -> void:
	super._resume_lobby(lob)
	MpHubResetC.apply_game_state()


func _refresh_hud() -> void:
	super._refresh_hud()
	_refresh_plates()
	_refresh_colo()


# --- kamer -------------------------------------------------------------------

func _load_layout() -> void:
	if not FileAccess.file_exists(LAYOUT_PATH):
		return
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	_layout = v if v is Dictionary else {}
	_colliders.clear()
	var col: Variant = _layout.get("colliders", {})
	if col is Dictionary:
		for key in ["walls", "props"]:
			var rows: Variant = col.get(key, [])
			if not (rows is Array):
				continue
			for row in rows:
				if row is Array and (row as Array).size() >= 4:
					var a: Array = row
					_colliders.append(Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1])))


func _build_room() -> void:
	_paint_tiles()
	_place_props()
	_place_colo_board()
	_place_npcs()
	_place_interact_cues()
	var board := get_node_or_null("Objects/BordWarp") as Node2D
	if board != null:
		board.position = GATE_POINT


func _paint_tiles() -> void:
	if _ground == null:
		_ground = get_node_or_null("Ground") as TileMapLayer
	if _ground == null:
		return
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tiles: Variant = _layout.get("tiles", [])
	var atlases: Variant = _layout.get("atlases", {})
	if not (tiles is Array) or not (atlases is Dictionary):
		return
	var ts := TileSet.new()
	ts.tile_size = Vector2i(16, 16)
	var source_ids: Dictionary = {}
	var sources: Dictionary = {}
	for key in ["D", "L", "G"]:
		var info: Variant = atlases.get(key, {})
		if not (info is Dictionary):
			continue
		var path := str((info as Dictionary).get("path", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		var src := TileSetAtlasSource.new()
		src.texture = tex
		src.texture_region_size = Vector2i(16, 16)
		source_ids[key] = ts.add_source(src)
		sources[key] = src
	_ground.tile_set = ts
	var used: Dictionary = {}
	for y in (tiles as Array).size():
		var row: Variant = tiles[y]
		if not (row is Array):
			continue
		for x in (row as Array).size():
			var cell := str(row[x])
			if cell.length() < 2:
				continue
			var atlas := cell.substr(0, 1)
			if not source_ids.has(atlas) or not cell.substr(1).is_valid_int():
				continue
			var idx := int(cell.substr(1))
			var cols := int((atlases[atlas] as Dictionary).get("columns", 16))
			var coords := Vector2i(idx % cols, int(idx / cols))
			var src: TileSetAtlasSource = sources[atlas]
			var mark := "%s:%d:%d" % [atlas, coords.x, coords.y]
			if not used.has(mark):
				if not src.has_tile(coords):
					src.create_tile(coords)
				used[mark] = true
			_ground.set_cell(Vector2i(x, y), int(source_ids[atlas]), coords)


func _place_props() -> void:
	var objects := get_node_or_null("Objects") as Node2D
	if objects == null:
		return
	var props: Variant = _layout.get("props", [])
	if not (props is Array):
		return
	for raw in props:
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		# Fase 12 PR C: het Colosseum-bord plaatst _place_colo_board (gereserveerde plek), niet de props-lijst.
		if str(p.get("id", "")).begins_with("colosseum"):
			continue
		var path := str(p.get("file", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		var frame: Array = p.get("frame", [16, 16]) if p.get("frame", []) is Array else [16, 16]
		var fw := int(frame[0]) if frame.size() > 0 else 16
		var fh := int(frame[1]) if frame.size() > 1 else 16
		var frames := int(p.get("frames", 1))
		var s := Sprite2D.new()
		s.name = str(p.get("id", "prop"))
		s.texture = tex
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.centered = true
		s.hframes = maxi(1, frames)
		s.vframes = 1
		s.frame = 0
		s.offset = Vector2(0, -float(fh) * 0.5)
		var pos: Array = p.get("position", [p.get("cx", 0), p.get("bottom", 0)]) if p.get("position", []) is Array else [0, 0]
		s.position = Vector2(float(pos[0]), float(pos[1] if pos.size() > 1 else 0))
		objects.add_child(s)
		var period := int(p.get("fps_ms", 0))
		if frames > 1:
			if period <= 0:
				period = 200
			s.set_meta("anim_ms", period)
			s.set_meta("anim_acc", 0.0)
			_anim_sprites.append(s)


func _place_npcs() -> void:
	var objects := get_node_or_null("Objects") as Node2D
	if objects == null:
		return
	var npcs: Variant = _layout.get("npcs", [])
	if not (npcs is Array):
		return
	for raw in npcs:
		if not (raw is Dictionary):
			continue
		var n: Dictionary = raw
		var path := str(n.get("sheet_idle", n.get("sheet_walk", "")))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		var frame: Array = n.get("frame", [24, 32]) if n.get("frame", []) is Array else [24, 32]
		var fw := int(frame[0]) if frame.size() > 0 else 24
		var fh := int(frame[1]) if frame.size() > 1 else 32
		var s := Sprite2D.new()
		s.name = str(n.get("id", "npc"))
		s.texture = tex
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.centered = true
		var tw := tex.get_width()
		var th := tex.get_height()
		s.hframes = maxi(1, int(tw / fw)) if fw > 0 else 1
		s.vframes = maxi(1, int(th / fh)) if fh > 0 else 1
		s.frame = 0
		s.offset = Vector2(0, -float(fh) * 0.5)
		var feet: Array = n.get("feet", [0, 0]) if n.get("feet", []) is Array else [0, 0]
		s.position = Vector2(float(feet[0]), float(feet[1] if feet.size() > 1 else 0))
		objects.add_child(s)
		var period := int(n.get("idle_ms", 600))
		if s.hframes > 1:
			s.set_meta("anim_ms", period if period > 0 else 600)
			s.set_meta("anim_acc", 0.0)
			s.set_meta("anim_row", 0)
			_anim_sprites.append(s)


func _tick_anims(delta: float) -> void:
	for s in _anim_sprites:
		if s == null or not is_instance_valid(s):
			continue
		var ms := int(s.get_meta("anim_ms", 0))
		if ms <= 0:
			continue
		var acc := float(s.get_meta("anim_acc", 0.0)) + delta * 1000.0
		if acc < float(ms):
			s.set_meta("anim_acc", acc)
			continue
		s.set_meta("anim_acc", acc - float(ms))
		var row := int(s.get_meta("anim_row", 0))
		var col := s.frame % s.hframes
		col = (col + 1) % s.hframes
		s.frame = row * s.hframes + col


# --- modus-platen ------------------------------------------------------------

## Nieuw-gecommitte PNG's hebben in een verse boom nog geen .import;
## Image.load werkt altijd en houdt Nearest op de node.
func _load_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is Texture2D:
			return loaded
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load(path) != OK:
		return null
	return ImageTexture.create_from_image(img)



func _style_mode_panel() -> void:
	if _hud == null:
		return
	var root := _hud.get_node_or_null("HudRoot") as Control
	if root == null:
		return
	if _picker != null:
		_picker.visible = false
	_mode_panel = Control.new()
	_mode_panel.name = "ModePanel"
	_mode_panel.visible = false
	_mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_mode_panel)
	_mode_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_mode_panel.anchor_right = 0.0
	_mode_panel.anchor_bottom = 0.0
	_mode_panel.position = Vector2(85, 56)
	_mode_panel.size = PANEL_SIZE
	_mode_panel.custom_minimum_size = PANEL_SIZE
	var window := NinePatchRect.new()
	window.name = "Window"
	window.texture = WINDOW_TEX
	window.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mode_panel.add_child(window)
	window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	window.anchor_right = 0.0
	window.anchor_bottom = 0.0
	window.position = Vector2.ZERO
	window.size = PANEL_SIZE
	window.patch_margin_left = 5
	window.patch_margin_top = 5
	window.patch_margin_right = 5
	window.patch_margin_bottom = 5
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var modes := ["easy", "normal", "hard"]
	for i in modes.size():
		_add_plate(modes[i], PLATE_POS[i])
	_refresh_plates()


func _add_plate(mode: String, pos: Vector2) -> void:
	var tex := _load_tex(str(PLATE_PATHS.get(mode, "")))
	if tex == null:
		return
	var btn := TextureButton.new()
	btn.name = "Mode%s" % str(mode).capitalize()
	btn.position = pos
	btn.size = PLATE_SIZE
	btn.custom_minimum_size = PLATE_SIZE
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.focus_mode = Control.FOCUS_NONE
	btn.texture_normal = _plate_frame(tex, FRAME_NORMAL)
	btn.texture_pressed = _plate_frame(tex, FRAME_PRESSED)
	btn.texture_disabled = _plate_frame(tex, FRAME_LOCKED)
	btn.pressed.connect(_on_mode_pressed.bind(mode))
	_mode_panel.add_child(btn)
	var label := Label.new()
	label.name = "Label"
	label.position = Vector2(LABEL_WELL.position.x, LABEL_WELL.position.y)
	label.size = LABEL_WELL.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 7)
	label.text = str(mode).capitalize()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(label)
	btn.disabled = mode_locked(mode)
	_mode_btns[mode] = btn
	_plate_views[mode] = {"btn": btn, "tex": tex, "label": label}


func _plate_frame(tex: Texture2D, frame: int) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = tex
	a.filter_clip = true
	a.region = Rect2(float(clampi(frame, 0, 3) * 64), 0, 64, 48)
	return a


func _refresh_plates() -> void:
	for mode in _plate_views.keys():
		var view: Dictionary = _plate_views[mode]
		var btn := view.get("btn") as TextureButton
		var tex := view.get("tex") as Texture2D
		if btn == null or tex == null:
			continue
		var is_locked := mode_locked(str(mode))
		var can_pick := (not is_locked) and lobby != null and lobby.is_host
		btn.disabled = not can_pick
		var chosen := (not is_locked) and lobby != null and lobby.sim_mode == str(mode)
		var frame := FRAME_LOCKED if is_locked else (FRAME_SELECTED if chosen else FRAME_NORMAL)
		# Easy zonder host: visueel ontgrendeld (niet de lock-frame), wel niet klikbaar.
		btn.texture_normal = _plate_frame(tex, frame)
		btn.texture_disabled = _plate_frame(tex, FRAME_LOCKED if is_locked else frame)


# --- Colosseum-bord (fase 12 PR C) -------------------------------------------

## Bestaande art (#624): colosseum_board.png 64x32 = 2 frames van 32x32. Lock-icoon erboven als alles dicht is.
func _place_colo_board() -> void:
	var objects := get_node_or_null("Objects") as Node2D
	if objects == null or objects.get_node_or_null("colosseum_board") != null:
		return
	var tex := _load_tex(COLO_BOARD_PATH)
	if tex == null:
		return
	var s := Sprite2D.new()
	s.name = "colosseum_board"
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.centered = true
	s.hframes = COLO_BOARD_FRAMES
	s.vframes = 1
	s.frame = 0
	s.offset = Vector2(0, -float(COLO_BOARD_FRAME.y) * 0.5)
	s.position = COLO_BOARD_POS
	objects.add_child(s)
	s.set_meta("anim_ms", COLO_BOARD_MS)
	s.set_meta("anim_acc", 0.0)
	_anim_sprites.append(s)
	_colo_board = s
	var lock_tex := _load_tex(LOCK_PATH)
	if lock_tex != null:
		var lk := Sprite2D.new()
		lk.name = "Lock"
		lk.texture = lock_tex
		lk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lk.centered = true
		lk.position = Vector2(0, -float(COLO_BOARD_FRAME.y) * 0.5)
		s.add_child(lk)
		_colo_lock = lk


func _style_colo_panel() -> void:
	if _hud == null:
		return
	var root := _hud.get_node_or_null("HudRoot") as Control
	if root == null:
		return
	_colo_panel = Control.new()
	_colo_panel.name = "ColoPanel"
	_colo_panel.visible = false
	_colo_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_colo_panel)
	_colo_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_colo_panel.anchor_right = 0.0
	_colo_panel.anchor_bottom = 0.0
	_colo_panel.position = Vector2(85, 56)
	_colo_panel.size = PANEL_SIZE
	_colo_panel.custom_minimum_size = PANEL_SIZE
	var window := NinePatchRect.new()
	window.name = "Window"
	window.texture = WINDOW_TEX
	window.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_colo_panel.add_child(window)
	window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	window.anchor_right = 0.0
	window.anchor_bottom = 0.0
	window.position = Vector2.ZERO
	window.size = PANEL_SIZE
	window.patch_margin_left = 5
	window.patch_margin_top = 5
	window.patch_margin_right = 5
	window.patch_margin_bottom = 5
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	title.name = "Title"
	title.position = Vector2(7, 4)
	title.size = Vector2(PANEL_SIZE.x - 14, 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 7)
	title.text = "Colosseum"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colo_panel.add_child(title)
	for i in COLO_MODES.size():
		_add_colo_plate(COLO_MODES[i], PLATE_POS[i])
	_refresh_colo()


func _add_colo_plate(mode: String, pos: Vector2) -> void:
	var tex := _load_tex(str(PLATE_PATHS.get(mode, "")))
	if tex == null:
		return
	var btn := TextureButton.new()
	btn.name = "Colo%s" % mode.capitalize()
	btn.position = pos
	btn.size = PLATE_SIZE
	btn.custom_minimum_size = PLATE_SIZE
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.focus_mode = Control.FOCUS_NONE
	btn.texture_normal = _plate_frame(tex, FRAME_LOCKED)
	btn.texture_pressed = _plate_frame(tex, FRAME_PRESSED)
	btn.texture_disabled = _plate_frame(tex, FRAME_LOCKED)
	btn.disabled = true
	btn.pressed.connect(_on_colo_pressed.bind(mode))
	_colo_panel.add_child(btn)
	var label := Label.new()
	label.name = "Label"
	label.position = Vector2(LABEL_WELL.position.x, LABEL_WELL.position.y)
	label.size = LABEL_WELL.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 7)
	label.text = mode.capitalize()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(label)
	_colo_views[mode] = {"btn": btn, "tex": tex, "label": label}


## Open = normale frame (host klikbaar, gast niet); dicht = lock-frame en uitgeschakeld. Bord-lock als alles dicht is.
func _refresh_colo() -> void:
	var any_open := false
	for mode in _colo_views.keys():
		var view: Dictionary = _colo_views[mode]
		var btn := view.get("btn") as TextureButton
		var tex := view.get("tex") as Texture2D
		if btn == null or tex == null:
			continue
		var open := colo_plate_open(str(mode))
		any_open = any_open or open
		var frame := FRAME_NORMAL if open else FRAME_LOCKED
		btn.disabled = not (open and lobby != null and lobby.is_host)
		btn.texture_normal = _plate_frame(tex, frame)
		btn.texture_disabled = _plate_frame(tex, frame)
	if _colo_lock != null:
		_colo_lock.visible = not any_open


## Alleen de host start; een dicht circuit of een niet-klare party start niets (press_start_colo bewaakt ook de caps).
## Review #639: start alleen een circuit waarvan de plaat open is (zelfde bron als het paneel), anders weigeren.
func press_start_colo(mode: String) -> bool:
	if not colo_plate_open(mode):
		return false
	return super.press_start_colo(mode)


func _on_colo_pressed(mode: String) -> void:
	if lobby == null or not lobby.is_host:
		_last_notice_kind = "colo_guest"
		show_notice(MSG_COLO_GUEST)
		return
	if not colo_plate_open(mode):
		_last_notice_kind = "colo_locked"
		show_notice(MSG_COLO_LOCKED)
		return
	if not press_start_colo(mode):
		_last_notice_kind = "colo_wait"
		show_notice(MSG_COLO_WAIT)


# --- Interact-cues (RAAD-19 option B) ----------------------------------------

## "none" / "in_range" / "active" for Colosseum or archivist. Uses interact_target; does not change it.
func cue_state(kind: String, at: Vector2 = Vector2.INF) -> String:
	if at == Vector2.INF:
		var body := local_body()
		if body == null:
			return "none"
		at = body.position
	var active := interact_target(at)
	return _cue_state_for(kind, at, active)


func cue_pad_pos(kind: String) -> Vector2:
	return CUE_PAD_POS[kind] if CUE_PAD_POS.has(kind) else Vector2.INF


func cue_box(kind: String) -> Rect2:
	return CUE_BOX[kind] if CUE_BOX.has(kind) else Rect2()


func cue_bracket_corner_pos(kind: String, corner: String) -> Vector2:
	if not CUE_BOX.has(kind):
		return Vector2.INF
	var box: Rect2 = CUE_BOX[kind]
	var x0 := box.position.x
	var y0 := box.position.y
	var x1 := box.end.x
	var y1 := box.end.y
	var cell := float(CUE_BRACKET_CELL)
	var inset := float(CUE_BRACKET_INSET)
	match corner:
		"tl":
			return Vector2(x0 - inset, y0 - inset)
		"tr":
			return Vector2(x1 - cell + inset, y0 - inset)
		"bl":
			return Vector2(x0 - inset, y1 - cell + inset)
		"br":
			return Vector2(x1 - cell + inset, y1 - cell + inset)
		_:
			return Vector2.INF


func cue_pad(kind: String) -> Sprite2D:
	return _cue_pads.get(kind) as Sprite2D


func cue_bracket(kind: String, corner: String) -> Sprite2D:
	return _cue_brackets.get("%s_%s" % [kind, corner]) as Sprite2D


func sync_interact_cues(delta: float = 0.0) -> void:
	_sync_interact_cues(delta)


func _cue_state_for(kind: String, at: Vector2, active: String) -> String:
	if not (kind in CUE_KINDS) or at == Vector2.INF:
		return "none"
	if at.distance_to(interact_anchor(kind)) > BOARD_REACH:
		return "none"
	if active == kind:
		return "active"
	return "in_range"


func _place_interact_cues() -> void:
	if not _cue_pads.is_empty():
		return
	var floor := get_node_or_null("FloorCues") as Node2D
	if floor == null:
		floor = Node2D.new()
		floor.name = "FloorCues"
		add_child(floor)
		var objects_ref := get_node_or_null("Objects")
		if objects_ref != null:
			move_child(floor, objects_ref.get_index())
	var pad_active := _load_tex(CUE_PAD_ACTIVE_PATH)
	var pad_range := _load_tex(CUE_PAD_RANGE_PATH)
	var brackets := _load_tex(CUE_BRACKET_PATH)
	for kind in CUE_KINDS:
		var pad := Sprite2D.new()
		pad.name = "CuePad_%s" % kind
		pad.centered = false
		pad.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pad.position = cue_pad_pos(kind)
		pad.visible = false
		pad.set_meta("tex_active", pad_active)
		pad.set_meta("tex_range", pad_range)
		floor.add_child(pad)
		_cue_pads[kind] = pad
		var i := 0
		for corner in CUE_BRACKET_CORNERS:
			var top_left := cue_bracket_corner_pos(kind, corner)
			var spr := Sprite2D.new()
			spr.name = "CueBracket_%s_%s" % [kind, corner]
			spr.centered = false
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			spr.texture = brackets
			spr.hframes = CUE_BRACKET_CORNERS.size()
			spr.vframes = 1
			spr.frame = i
			# position.y is the corner bottom so y-sort uses sort_y = corner.y + 12
			spr.position = Vector2(top_left.x, top_left.y + float(CUE_BRACKET_CELL))
			spr.offset = Vector2(0, -float(CUE_BRACKET_CELL))
			spr.visible = false
			var objects := get_node_or_null("Objects") as Node2D
			if objects != null:
				objects.add_child(spr)
			else:
				floor.add_child(spr)
			_cue_brackets["%s_%s" % [kind, corner]] = spr
			i += 1
	_sync_interact_cues(0.0)


func _apply_cue(kind: String, state: String, entered: bool) -> void:
	var pad := cue_pad(kind)
	if pad == null:
		return
	var show_pad := state != "none"
	pad.visible = show_pad
	if state == "active":
		var tex: Texture2D = pad.get_meta("tex_active")
		pad.texture = tex
		pad.hframes = CUE_PAD_FRAMES
		pad.vframes = 1
		if entered:
			pad.frame = 0
		else:
			pad.frame = _pad_pulse_frame
	elif state == "in_range":
		pad.frame = 0
		pad.hframes = 1
		pad.vframes = 1
		pad.texture = pad.get_meta("tex_range")
	var show_brackets := state == "active"
	for corner in CUE_BRACKET_CORNERS:
		var spr := cue_bracket(kind, corner)
		if spr != null:
			spr.visible = show_brackets


func _sync_interact_cues(delta: float) -> void:
	var body := local_body()
	var at := body.position if body != null else Vector2.INF
	var active := "" if at == Vector2.INF else interact_target(at)
	var any_active := false
	for kind in CUE_KINDS:
		var state := _cue_state_for(kind, at, active)
		var prev := str(_cue_prev.get(kind, ""))
		if state == "active" and prev != "active":
			_pad_pulse_acc = 0.0
			_pad_pulse_frame = 0
		_apply_cue(kind, state, prev != state)
		if state == "active":
			any_active = true
		_cue_prev[kind] = state
	if any_active:
		_pad_pulse_acc += delta * 1000.0
		while _pad_pulse_acc >= float(CUE_PAD_FRAME_MS):
			_pad_pulse_acc -= float(CUE_PAD_FRAME_MS)
			_pad_pulse_frame = (_pad_pulse_frame + 1) % CUE_PAD_FRAMES
		for kind in CUE_KINDS:
			if str(_cue_prev.get(kind, "")) == "active":
				var pad := cue_pad(kind)
				if pad != null and pad.visible:
					pad.frame = _pad_pulse_frame
	else:
		_pad_pulse_acc = 0.0
		_pad_pulse_frame = 0

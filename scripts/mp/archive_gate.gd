class_name ArchiveGate
extends OnlineHal
## MP-split fase 7: Archive Gate-hub. Zelfde lobby/ready/start als OnlineHal,
## op de goedgekeurde P6-layout. Geen gevecht, geen Colosseum-bord (fase 12),
## geen merchant-winkel (fase 11). Easy is de werkende dungeon-modus.

const MpHubResetC := preload("res://scripts/mp/mp_hub_reset.gd")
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
const MSG_MERCHANT := "The merchant isn't open yet."
const MSG_ARCHIVIST := "The archivist has nothing for you yet."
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


func _ready() -> void:
	_load_layout()
	_build_room()
	super._ready()
	if _camera != null:
		_camera.position = CAMERA_CENTER
	_style_mode_panel()
	MpHubResetC.apply_game_state()


func _process(delta: float) -> void:
	super._process(delta)
	_tick_anims(delta)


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


func interact() -> void:
	var body := local_body()
	if body == null:
		if near_board():
			open_picker()
		return
	var at: Vector2 = body.position
	if at.distance_to(GATE_POINT) <= BOARD_REACH:
		open_picker()
		return
	if at.distance_to(MERCHANT_POINT) <= BOARD_REACH:
		_last_notice_kind = "merchant"
		show_notice(MSG_MERCHANT)
		return
	if at.distance_to(ARCHIVIST_POINT) <= BOARD_REACH:
		_last_notice_kind = "archivist"
		show_notice(MSG_ARCHIVIST)
		return


func open_picker() -> void:
	if _mode_panel != null:
		_mode_panel.visible = true
	super.open_picker()
	if _picker != null:
		_picker.visible = false
	_refresh_plates()


func close_picker() -> void:
	if _mode_panel != null:
		_mode_panel.visible = false
	super.close_picker()


func picker_open() -> bool:
	return (_mode_panel != null and _mode_panel.visible) or super.picker_open()


func claims_touch(viewport_pos: Vector2) -> bool:
	if super.claims_touch(viewport_pos):
		return true
	if _mode_panel != null and _mode_panel.visible and _mode_panel.get_global_rect().has_point(viewport_pos):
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
	_place_npcs()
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
		# Fase 12: Colosseum-bord niet plaatsen, ook als de layout hem later krijgt.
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
	btn.disabled = LOCKED_MODES.has(mode)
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
		var is_locked := LOCKED_MODES.has(str(mode))
		var can_pick := (not is_locked) and lobby != null and lobby.is_host
		btn.disabled = not can_pick
		var chosen := (not is_locked) and lobby != null and lobby.sim_mode == str(mode)
		var frame := FRAME_LOCKED if is_locked else (FRAME_SELECTED if chosen else FRAME_NORMAL)
		# Easy zonder host: visueel ontgrendeld (niet de lock-frame), wel niet klikbaar.
		btn.texture_normal = _plate_frame(tex, frame)
		btn.texture_disabled = _plate_frame(tex, FRAME_LOCKED if is_locked else frame)

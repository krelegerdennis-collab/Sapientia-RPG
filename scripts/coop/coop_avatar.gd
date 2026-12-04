class_name CoopAvatar
extends CharacterBody2D
## Visuele stand-in voor een remote co-op stoel (host simuleert, gasten tekenen).

const MapSprite := preload("res://scripts/map_sprite.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const MpPaperdollSeatC := preload("res://scripts/mp/mp_paperdoll_seat.gd")

const DIR_ROW := {Vector2i.DOWN: 0, Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3}

var slot: int = -1
var hero_id := ""
var facing := Vector2i.DOWN
var sprite: Sprite2D
## Protocol-v2 look (16 bytes). Leeg bij een LAN-stoel.
var look_blob := PackedByteArray()
## MP fase 9b: gebakken paper-doll-set van deze stoel (null = hal, LAN-co-op of solo: alles zoals voorheen).
var pd: MpPaperdollSeatC = null


func setup(p_slot: int, p_hero_id: String, tex: Texture2D) -> void:
	slot = p_slot
	hero_id = p_hero_id
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
	sprite.texture = tex
	MapSprite.pas_toe(sprite)
	collision_layer = 0
	collision_mask = 0
	_update_frame()


## Tint uit de look. De sheet blijft de klasse-held tot de paper-doll (M2).
func apply_look(blob: PackedByteArray) -> void:
	look_blob = blob
	if pd != null and pd.ready and sprite != null and sprite.texture == pd.walk:
		return            # fase 9b: de paper-doll draagt de look zelf, geen tint
	var decoded := AvatarBlob.decode(blob)
	if not bool(decoded.get("ok", false)) or sprite == null:
		return
	sprite.modulate = AvatarBlob.placeholder_tint(decoded)


func place(pos: Vector2, face: Vector2i) -> void:
	position = pos
	facing = face
	_update_frame()


## MP fase 9b: koppel de paper-doll-set van de stoel (SomArena). Wisselt pas van sheet als de set gebakken is.
func set_paperdoll(seat: MpPaperdollSeatC) -> void:
	pd = seat
	pd_tick()


## Per frame vanuit SomArena._pd_tick: loopsprite + loopkolom uit het positieverschil (host en gast). Zonder set: niets.
func pd_tick() -> void:
	if pd != null:
		pd.drive(sprite, position, facing)


func _update_frame() -> void:
	if sprite == null or sprite.texture == null:
		return
	var rij: int = int(DIR_ROW.get(facing, 0))
	if pd != null and pd.ready and sprite.texture == pd.walk:
		MapSprite.zet_frame(sprite, rij, pd.walk_col)
		return
	MapSprite.zet_frame(sprite, rij, 1)

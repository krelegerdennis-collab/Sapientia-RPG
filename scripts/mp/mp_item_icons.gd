extends RefCounted
class_name MpItemIcons
## MP-split fase 11/13 (merchant-scherm): iconen voor MP-gear (T1-T5).
## 16px: assets/ui/icons/mp/<id>.png (lijstrijen). 32px: assets/ui/icons/mp32/<id>.png (detailpaneel, RPG ART).
## Los van ItemIcons/MAPPING.csv (solo blijft byte-identiek). Geen 16px-bestand: categorie-icoon (wapen/harnas).
## Ontbreekt een 32px-bestand: fallback is het 16px-icoon, 2x met nearest in het 32px-vak.

const DIR := "res://assets/ui/icons/mp/%s.png"
const DIR32 := "res://assets/ui/icons/mp32/%s.png"
const CAT_WAPEN := "res://assets/ui/icons/cat_wapen.png"
const CAT_HARNAS := "res://assets/ui/icons/cat_harnas.png"
const LOCK_PATH := "res://assets/ui/mp_hub/icon_lock_16.png"
const FRAME_PATH := "res://assets/ui/mp_hub/merchant_detail_frame.png"
const SIZE16 := 16
const SIZE32 := 32
## 9-slice van het detailkader (RPG ART, 16x16).
const FRAME_SLICE := 3

static var _cache: Dictionary = {}


static func path16(id: String) -> String:
	return DIR % id


static func path32(id: String) -> String:
	return DIR32 % id


static func has_icon(id: String) -> bool:
	return ResourceLoader.exists(path16(id))


static func has_icon32(id: String) -> bool:
	return ResourceLoader.exists(path32(id))


## 16px-icoon. Onbekend/ontbrekend: categorie-icoon van het vak (null als dat ook ontbreekt).
static func tex16(id: String, slot: String = "") -> Texture2D:
	var p := path16(id)
	if not ResourceLoader.exists(p):
		p = CAT_WAPEN if slot == "wapen" else CAT_HARNAS
	return _tex(p)


static func lock16() -> Texture2D:
	return _tex(LOCK_PATH)


## 32px-detailicoon uit mp32/. Ontbreekt het bestand: 16px (het TextureRect schaalt nearest naar 32).
static func tex32(id: String, slot: String = "") -> Texture2D:
	var p := path32(id)
	if ResourceLoader.exists(p):
		return _tex(p)
	return tex16(id, slot)


## Optioneel detailkader (16x16, 9-slice FRAME_SLICE). null als het bestand ontbreekt.
static func detail_frame() -> Texture2D:
	return _tex(FRAME_PATH)


static func _tex(p: String) -> Texture2D:
	if not ResourceLoader.exists(p):
		return null
	if not _cache.has(p):
		_cache[p] = load(p)
	return _cache[p] as Texture2D

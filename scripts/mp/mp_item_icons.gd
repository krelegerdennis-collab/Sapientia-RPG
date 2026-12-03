extends RefCounted
class_name MpItemIcons
## MP-split fase 11 (merchant-scherm): iconen voor MP-gear (T1-T5) uit assets/ui/icons/mp/<id>.png (RPG ART, 16x16).
## Los van ItemIcons/MAPPING.csv (solo blijft byte-identiek). Geen bestand: categorie-icoon (wapen/harnas).
## PLACEHOLDER: er zijn alleen 16px-iconen. Het 32px-detailicoon is dezelfde 16px, 2x met nearest-filter
## (tex32_placeholder); vervang door echte 32px-art zodra RPG ART die levert (zelfde bestandsnaam in icons/mp32/).

const DIR := "res://assets/ui/icons/mp/%s.png"
const CAT_WAPEN := "res://assets/ui/icons/cat_wapen.png"
const CAT_HARNAS := "res://assets/ui/icons/cat_harnas.png"
const LOCK_PATH := "res://assets/ui/mp_hub/icon_lock_16.png"
const SIZE16 := 16
## Detailvak: 32 = 2 x 16 (PLACEHOLDER, zie boven).
const SIZE32 := 32

static var _cache: Dictionary = {}


static func path16(id: String) -> String:
	return DIR % id


static func has_icon(id: String) -> bool:
	return ResourceLoader.exists(path16(id))


## 16px-icoon. Onbekend/ontbrekend: categorie-icoon van het vak (null als dat ook ontbreekt).
static func tex16(id: String, slot: String = "") -> Texture2D:
	var p := path16(id)
	if not ResourceLoader.exists(p):
		p = CAT_WAPEN if slot == "wapen" else CAT_HARNAS
	return _tex(p)


static func lock16() -> Texture2D:
	return _tex(LOCK_PATH)


## PLACEHOLDER 32px: de 16px-textuur, door het detail-TextureRect (EXPAND_IGNORE_SIZE, nearest) 2x vergroot.
static func tex32_placeholder(id: String, slot: String = "") -> Texture2D:
	return tex16(id, slot)


static func _tex(p: String) -> Texture2D:
	if not ResourceLoader.exists(p):
		return null
	if not _cache.has(p):
		_cache[p] = load(p)
	return _cache[p] as Texture2D

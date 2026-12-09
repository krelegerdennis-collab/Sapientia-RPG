extends RefCounted
class_name MpPaperdollLook
## MP-split fase 9a (P9_INTEGRATIE.md §1.1): look per stoel + animatie -> sheet voor de paper-doll in de run.
## Pure functies en data; geen scene-, arena- of netwerkcode. De baker blijft gear-onwetend.
##
## TEMPORARY ASSUMPTION (niet door Dennis besloten, vraag 1): in de run zijn GEEN gear-tiers zichtbaar (v1). Look = de
##   hub-look, wapen per klasse (CLASS_WEAPON in de baker), schild alleen bij Warrior in guard/guard_hit. `equip` wordt
##   daarom genegeerd; de look-sleutel verandert niet met gear.
## TEMPORARY ASSUMPTION (vraag 2): hier is niets ontworpen voor het herkennen van AI-stoelen. Een stoel zonder look-blob
##   (AI) krijgt alleen een vaste standaardlook per klasse (DEFAULT_LOOKS); tint, label of icoon blijven open.
## Cast: casters delen `cast_caster`; Warrior gebruikt `cast_swing`, Archer `cast_bow` (fase 9a2, ART 4-12-2026).
## FALLBACK_ANIM is leeg: er is geen animatie meer zonder eigen sheet. (Eerder: cast→hit2 voor Warrior/Archer.)

const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const AvatarBlobC := preload("res://scripts/net/avatar_blob.gd")

const CLASS_IDS: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]
## Volgorde van de rijen in 4-richtingen-sheets (zelfde als "directions" in paper_doll_layers.json).
const DIRS: Array[String] = ["down", "left", "right", "up"]

## Pose-familie per klasse (HANDOFF_P7: swing = zwaard/scepter, bow = boog, prism = staf/psy).
const FAMILY := {
	"warrior": "swing", "priest": "swing", "archer": "bow", "mage": "prism", "psytech": "prism",
}
## Gedeelde cast-sheet voor mage/priest/psytech. Warrior/Archer hebben een eigen familie-sheet.
const CASTERS: Array[String] = ["mage", "priest", "psytech"]
const CAST_SHEET := "cast_caster"

## Welke animaties de avatar in de run nodig heeft (v1). victory is niet verplicht (geen trigger, buiten v1-scope).
const REQUIRED_ANIMS: Array[String] = [
	"walk", "hurt", "dodge", "ko", "hit1", "hit2", "finisher", "heavy_charge", "heavy_release",
	"guard", "guard_hit", "cast", "downed", "revive_channel", "revive_getup",
]
const OPTIONAL_ANIMS: Array[String] = ["victory"]
## Anim zonder eigen sheet voor deze klasse -> bestaande anim. Leeg sinds fase 9a2 (cast heeft nu art voor alle klassen).
const FALLBACK_ANIM := {}

## Sheetnaam per anim; "{fam}" = familie. "hit1" van de swing-familie is de bestaande hub-sheet "attack".
const ANIM_SHEET := {
	"walk": "walk", "hurt": "hurt", "dodge": "dodge", "ko": "ko",
	"hit1": "hit1_{fam}", "hit2": "hit2_{fam}", "finisher": "finisher_{fam}",
	"heavy_charge": "heavy_charge_{fam}", "heavy_release": "heavy_release_{fam}",
	"guard": "guard_{fam}", "guard_hit": "guard_hit_{fam}", "victory": "victory_{fam}",
	"cast": "cast_caster", "downed": "downed",
	"revive_channel": "revive_channel", "revive_getup": "revive_getup",
	# MP fase 11 (lazy): vaste sheetnamen i.p.v. "{fam}" (aimed/evade bestaan alleen als bow, bash alleen als swing).
	"bash": "bash_swing", "aimed": "aimed_bow", "evade": "evade_bow", "cast_forward": "cast_forward_caster",
}

## MP fase 11 (P11 skill-poses, RPG ART RAAD-20, SPEC §3): lazy anims. NIET in REQUIRED_ANIMS (required_sheets()/lazy_sheets() blijven
## gelijk, mp_paperdoll_9a_tests onveranderd): de sheet wordt bij het eerste gebruik gebakken (MpPaperdollSeat.tex), nooit bij de start.
## Klassen per lazy anim = de familie waarvoor de art bestaat; voor andere klassen is er geen sheet en geen terugval.
const LAZY_ANIM_CLASSES := {
	"bash": ["warrior", "priest"],
	"aimed": ["archer"],
	"evade": ["archer"],
	"cast_forward": ["mage", "priest", "psytech"],
}

## Frame-gegevens (HANDOFF_P7 tabel). axis = waar de richting zit: "rows" (down,left,right,up), "cols" (hurt/dodge: een cel per
## richting), "none" (geen richtingen: ko, downed, revive_getup, victory = alleen down). frames = frames per richting.
## ms = duur per frame; loop_from = frame waar de lus begint (-1 = geen lus); release = frame van de treffer (-1 = n.v.t.).
const FRAMES := {
	"walk": {"frames": 5, "axis": "rows", "ms": [], "loop_from": 1, "release": -1},
	"hurt": {"frames": 1, "axis": "cols", "ms": [250], "loop_from": -1, "release": -1},
	"dodge": {"frames": 1, "axis": "cols", "ms": [220], "loop_from": -1, "release": -1},
	"ko": {"frames": 1, "axis": "none", "ms": [], "loop_from": -1, "release": -1},
	"hit1": {"frames": 6, "axis": "rows", "ms": [120, 180, 50, 110, 90, 160], "loop_from": -1, "release": 3},
	"hit2": {"frames": 6, "axis": "rows", "ms": [80, 120, 40, 90, 70, 120], "loop_from": -1, "release": 3},
	"finisher": {"frames": 6, "axis": "rows", "ms": [140, 220, 60, 140, 110, 220], "loop_from": -1, "release": 3},
	"heavy_charge": {"frames": 4, "axis": "rows", "ms": [140, 140, 140, 140], "loop_from": 0, "release": -1},
	"heavy_release": {"frames": 6, "axis": "rows", "ms": [100, 160, 50, 120, 110, 200], "loop_from": -1, "release": 3},
	"guard": {"frames": 4, "axis": "rows", "ms": [90, 160, 160, 160], "loop_from": 1, "release": -1},
	"guard_hit": {"frames": 1, "axis": "rows", "ms": [140], "loop_from": -1, "release": -1},
	"cast": {"frames": 6, "axis": "rows", "ms": [160, 180, 200, 120, 160, 200], "loop_from": -1, "release": 3},
	"downed": {"frames": 4, "axis": "none", "ms": [320, 200, 280, 200], "loop_from": 0, "release": -1},
	"revive_channel": {"frames": 2, "axis": "rows", "ms": [200, 200], "loop_from": 0, "release": -1},
	"revive_getup": {"frames": 5, "axis": "none", "ms": [200, 160, 140, 140, 140], "loop_from": -1, "release": -1},
	"bash": {"frames": 6, "axis": "rows", "ms": [120, 180, 50, 110, 90, 160], "loop_from": -1, "release": 3},
	"aimed": {"frames": 6, "axis": "rows", "ms": [120, 160, 240, 100, 120, 160], "loop_from": -1, "release": 3},
	"evade": {"frames": 6, "axis": "rows", "ms": [100, 140, 80, 110, 90, 160], "loop_from": -1, "release": 3},
	"cast_forward": {"frames": 6, "axis": "rows", "ms": [160, 180, 200, 120, 160, 200], "loop_from": -1, "release": 3},
	"victory": {"frames": 6, "axis": "none", "ms": [120, 90, 140, 110, 200, 200], "loop_from": 4, "release": -1},
}

## TEMPORARY ASSUMPTION: standaardlook per klasse voor stoelen zonder look-blob (AI). Alleen geldige AvatarBlob-waarden.
const DEFAULT_LOOKS := {
	"warrior": {"body": 0, "skin": 1, "hair": 0, "hair_color": 1, "top": 2, "top_color": 1, "bottom": 0, "bottom_color": 0, "head": 0},
	"mage": {"body": 0, "skin": 0, "hair": 1, "hair_color": 4, "top": 3, "top_color": 5, "bottom": 1, "bottom_color": 5, "head": 2},
	"priest": {"body": 0, "skin": 2, "hair": 2, "hair_color": 2, "top": 3, "top_color": 4, "bottom": 1, "bottom_color": 4, "head": 1},
	"psytech": {"body": 0, "skin": 3, "hair": 4, "hair_color": 5, "top": 1, "top_color": 3, "bottom": 2, "bottom_color": 2, "head": 0},
	"archer": {"body": 0, "skin": 1, "hair": 3, "hair_color": 3, "top": 0, "top_color": 2, "bottom": 0, "bottom_color": 3, "head": 1},
}


## Klasse-id (ook story-held-ids zoals "dennis"); "" als onbekend.
static func class_of(raw: Variant) -> String:
	return Baker.class_id(raw)


static func family_for(class_id: Variant) -> String:
	return str(FAMILY.get(class_of(class_id), ""))


static func has_cast_sheet(class_id: Variant) -> bool:
	var cls := class_of(class_id)
	if CASTERS.has(cls):
		return true
	var fam := str(FAMILY.get(cls, ""))
	return fam == "swing" or fam == "bow"


## Lazy anim (P11): sheet wordt pas bij eerste gebruik gebakken.
static func is_lazy_anim(anim: String) -> bool:
	return LAZY_ANIM_CLASSES.has(anim)


## Sheet-sleutel voor (anim, klasse) zonder terugval; "" als er voor deze klasse geen art is.
static func sheet_for(anim: String, class_id: Variant) -> String:
	if not ANIM_SHEET.has(anim):
		return ""
	var cls := class_of(class_id)
	if cls == "":
		return ""
	if anim == "cast":
		if CASTERS.has(cls):
			return CAST_SHEET
		var fam := str(FAMILY.get(cls, ""))
		if fam == "swing" or fam == "bow":
			return "cast_%s" % fam
		return ""
	if LAZY_ANIM_CLASSES.has(anim) and not (LAZY_ANIM_CLASSES[anim] as Array).has(cls):
		return ""
	var fam := str(FAMILY.get(cls, ""))
	var sheet := str(ANIM_SHEET[anim]).replace("{fam}", fam)
	if sheet == "hit1_swing":
		return "attack"
	return sheet


## {"anim": effectieve anim, "sheet": sheet, "fallback": bool}. Zonder art en zonder terugval is sheet "".
static func resolve(anim: String, class_id: Variant) -> Dictionary:
	var sheet := sheet_for(anim, class_id)
	if sheet != "":
		return {"anim": anim, "sheet": sheet, "fallback": false}
	var alt := str(FALLBACK_ANIM.get(anim, ""))
	if alt != "":
		return {"anim": alt, "sheet": sheet_for(alt, class_id), "fallback": true}
	return {"anim": anim, "sheet": "", "fallback": false}


## Alle sheets die de v1-avatar voor deze klasse nodig heeft (zonder dubbelen, in REQUIRED_ANIMS-volgorde).
static func required_sheets(class_id: Variant, with_optional: bool = false) -> PackedStringArray:
	var out := PackedStringArray()
	var anims: Array[String] = REQUIRED_ANIMS.duplicate()
	if with_optional:
		anims.append_array(OPTIONAL_ANIMS)
	for anim in anims:
		var sheet := str(resolve(anim, class_id)["sheet"])
		if sheet != "" and out.find(sheet) < 0:
			out.append(sheet)
	return out


## Sheets die al in de hub-bake zitten (PaperDollBaker.SHEET_LIST): walk, attack (= hit1 swing), hurt, dodge, ko.
static func hub_sheets(class_id: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	for sheet in required_sheets(class_id):
		if Baker.SHEET_LIST.has(sheet):
			out.append(sheet)
	return out


## De rest: lazy te bakken (Baker.bake_sheets / bake_sheets_async), bij voorkeur in de hub voor START_GAME.
static func lazy_sheets(class_id: Variant, with_optional: bool = false) -> PackedStringArray:
	var out := PackedStringArray()
	for sheet in required_sheets(class_id, with_optional):
		if not Baker.SHEET_LIST.has(sheet):
			out.append(sheet)
	return out


## Richtingsrij van een vector (down/left/right/up); alles zonder duidelijke as telt als down.
static func dir_index(facing: Vector2i) -> int:
	if facing.y < 0 and absi(facing.y) >= absi(facing.x):
		return 3
	if facing.x < 0 and absi(facing.x) > absi(facing.y):
		return 1
	if facing.x > 0 and absi(facing.x) > absi(facing.y):
		return 2
	return 0


## Cel in de sheet voor (anim, richting 0..3, frame). Rect2i() (leeg) als de combinatie niet bestaat.
## Walk-cellen zijn 24x32, de rest 48x48. Richting wordt genegeerd bij axis "none" (alleen down bestaat).
static func cell_rect(anim: String, dir: int, frame: int) -> Rect2i:
	var spec: Dictionary = FRAMES.get(anim, {})
	if spec.is_empty() or dir < 0 or dir > 3 or frame < 0 or frame >= int(spec["frames"]):
		return Rect2i()
	var cw := 24 if anim == "walk" else 48
	var ch := 32 if anim == "walk" else 48
	match str(spec["axis"]):
		"rows":
			return Rect2i(frame * cw, dir * ch, cw, ch)
		"cols":
			return Rect2i(dir * cw, 0, cw, ch)
		_:
			return Rect2i(frame * cw, 0, cw, ch)


## Verwacht sheetformaat voor een anim uit FRAMES (kolommen x rijen x celgrootte).
static func expected_sheet_size(anim: String) -> Vector2i:
	var spec: Dictionary = FRAMES.get(anim, {})
	if spec.is_empty():
		return Vector2i.ZERO
	var cw := 24 if anim == "walk" else 48
	var ch := 32 if anim == "walk" else 48
	var frames := int(spec["frames"])
	match str(spec["axis"]):
		"rows":
			return Vector2i(frames * cw, 4 * ch)
		"cols":
			return Vector2i(4 * cw, ch)
		_:
			return Vector2i(frames * cw, ch)


## Look-dict voor de baker (zelfde velden als online_hal._look_dict). look_blob = 16-byte AvatarBlob of een Dictionary;
## leeg/ongeldig (AI-stoel) -> DEFAULT_LOOKS[klasse]. `_equip` wordt in v1 genegeerd (TEMPORARY ASSUMPTION, zie boven).
static func look_for_seat(look_blob: Variant, class_id: Variant, _equip: Dictionary = {}) -> Dictionary:
	var cls := class_of(class_id)
	if look_blob is PackedByteArray:
		var decoded := AvatarBlobC.decode(look_blob)
		if bool(decoded.get("ok", false)):
			var from_blob := {}
			for k in ["body", "skin", "hair", "hair_color", "top", "top_color", "bottom", "bottom_color", "head"]:
				from_blob[k] = int(decoded[k])
			from_blob["class"] = str(decoded.get("class_id", cls))
			return from_blob
	elif look_blob is Dictionary and not (look_blob as Dictionary).is_empty():
		var copy: Dictionary = (look_blob as Dictionary).duplicate()
		if cls != "":
			copy["class"] = cls
		return copy
	return default_look(cls)


static func default_look(class_id: Variant) -> Dictionary:
	var cls := class_of(class_id)
	var base: Dictionary = DEFAULT_LOOKS.get(cls, DEFAULT_LOOKS["warrior"])
	var out := base.duplicate()
	out["class"] = cls if cls != "" else "warrior"
	return out


## Eager (hub): de 5 hub-sheets via Baker.bake(look) (cache-hit als de hub al bakte) + de lazy sheets achter elkaar.
static func bake_all(look: Dictionary, class_id: Variant) -> Dictionary:
	var out: Dictionary = Baker.bake(look)
	var lazy: Dictionary = Baker.bake_sheets(look, lazy_sheets(class_id))
	for k in lazy:
		out[k] = lazy[k]
	return out


## Alleen kijken, nooit bakken of wachten (60 fps-pad): textuur voor (look-sleutel, anim, klasse) of null. Gebruik
## resolve() zelf als je de effectieve anim (terugval) wilt weten.
static func peek(look_key: String, anim: String, class_id: Variant) -> Texture2D:
	var sheet := str(resolve(anim, class_id)["sheet"])
	if sheet == "":
		return null
	return Baker.peek_key(look_key, sheet)

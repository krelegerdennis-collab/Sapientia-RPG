extends Node
## MP fase 9a2: echte cast-art voor Warrior (cast_swing) en Archer (cast_bow). Runner-only (niet in tests.yml):
##   godot --path . -- --mppaperdollcasttest
## Meet: (1) sheet_for/resolve gebruikt de echte sheets (geen hit2-terugval), (2) elke klasse x 4 richtingen x 6 frames
## met timing 160/180/200/120/160/200 en release idx 3, gevulde cellen, (3) cache, (4) hub-bake SHA256 byte-identiek
## (dezelfde 30 hashes als --mppaperdoll9atest / c14b1f0f). Bestaande tests, waaronder mp_paperdoll_9a_tests.gd, blijven
## ongewijzigd.

const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")

const LOOKS := [
	{"skin": 2, "hair": 3, "hair_color": 5, "top": 1, "top_color": 0, "bottom": 2, "bottom_color": 4, "head": 1, "head_color": 1, "class": "priest"},
	{"skin": 0, "hair": 0, "hair_color": 0, "top": 0, "top_color": 0, "bottom": 0, "bottom_color": 0, "head": 0, "head_color": 0, "class": "warrior"},
	{"skin": 1, "hair": 1, "hair_color": 2, "top": 2, "top_color": 3, "bottom": 1, "bottom_color": 1, "head": 2, "head_color": 2, "class": "mage"},
	{"skin": 3, "hair": 5, "hair_color": 7, "top": 3, "top_color": 5, "bottom": 2, "bottom_color": 2, "head": 0, "head_color": 0, "class": "psytech"},
	{"skin": 2, "hair": 4, "hair_color": 4, "top": 1, "top_color": 2, "bottom": 0, "bottom_color": 3, "head": 1, "head_color": 3, "class": "archer", "cape": "rood"},
	{"skin": "licht", "hair": -1, "top": -1, "bottom": -1, "head": -1, "class": ""},
]

const GOLDEN := [
	[
		"9116155328c1cb88d238cfea7f9b092b0dc6f953c9a6f358a2ff8258510782fd",  # walk
		"02614df7dbd4fc08bbeb2f955464d63845c25c5a009ddbd10c482898a876b28d",  # attack
		"e212bbf3cd56afd5a0d95c8439e510da27f190040749932189b2048a0e88569c",  # hurt
		"2fb0ade79c1f9ee95563c5c3c4901ff2ad8c80d6b8c93c995b6fcd37b35e10b8",  # dodge
		"470f3e394a48119625bf6524c07c0fd23fe8e13ad7f94a4e98cb983405a88287",  # ko
	],
	[
		"44e30cbafdf3adebd028d707f1b8777e891556ea257842e7c4b3f64d7dede50e",  # walk
		"a2369bde40ee1f25357bd327e70912ee43c9ea0cc039f729a77383c938decbc6",  # attack
		"8dd17ca00ecbbf4e3270ea036d61462aa62fe405a6fd786e26a488ce9d394eef",  # hurt
		"bf1dafae4a0d08bb08b3effb774a2bd2a562eff84ed560fb8f90c98b1bbbdf77",  # dodge
		"a92cc6e44f925e3795fb04f453db22b982e9db915903001852b91121fb7cb918",  # ko
	],
	[
		"1392a865f5b46a47a5ef815aa0ba71fd5462b91887ed8fe5519c916f47ebc9ce",  # walk
		"85bd83882d84c76952d39a6bf5dd3379f3164d9191f1000ec91c7f1b0e85cfd5",  # attack
		"f6fe7cd87e779e6d7d607b3b9ad6973ae37a066a3088f41f09fd6dc7848e85c2",  # hurt
		"eb29fec8bb46a7cddae9915306c67f47ebbbcccd2c0c333ff2d1a01c8cd0e44b",  # dodge
		"d0a3be19dbff1af2ab1b3864220c2f5ed9f55bb4fa9da3147001301b5ca2d764",  # ko
	],
	[
		"6f28452ac080868c3900553041a8b1b06687b951e0846bc77909031ba7e61620",  # walk
		"6ce046c870ed2898cdde5987755910d0ae61ba7d044cf98856c3a9e8518519b2",  # attack
		"e7ef9579828b1a81ccc28ca163234be5ed0eb63248f5e963fd815a7f8448f1ff",  # hurt
		"4b9f5e1211224d270c086e7350529e1dc15b2877df00efeeaa1b0589db544334",  # dodge
		"7702ad9b6f9e1e09a66c6bc37a91e9859e37ddf07df76740a84cc924af9c791a",  # ko
	],
	[
		"4137202a73276524fac66ccf49d8b490f845f4019a7fd5567c0c89b75262d867",  # walk
		"0caaf5d62e135231275b23e752f4f18e5eaf1c81a65f881a7408d5874b1cacc1",  # attack
		"bb089193526b789598a3e1638589598b6ec0ff97fba69012343c923578a543a3",  # hurt
		"89ddf9c216b5bb9b9097e933f702b04fdf1c2980a6a15efaa037409499875f29",  # dodge
		"dbf8c19b025f0b384187ca352ac8f3499e63038c11b5b909e8f6a8a56fb47606",  # ko
	],
	[
		"965766366645c2c6c7689f3f0079cad251da4a1378e17c33c4aaccab9e76b82d",  # walk
		"4a1b8266a1cb7516cd3785e73a415848d305e772ed8c88e5b5baeaa73bc97d1b",  # attack
		"acdb74e9f280f4e50a112d5cdbc042d823183cb35208436bc926af1b5e081984",  # hurt
		"97a37984d94e382ef1369b28fa1ffb4fb2fba85e90c2745be5679037bf605bed",  # dodge
		"562308b196e0845b86a75cc94041eb87086f3bee9b814f9ae2451b9f3134463a",  # ko
	],
]

var failures := 0
var passes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _run() -> void:
	_mapping_tests()
	_hub_identical_tests()
	_cast_frame_tests()
	_cache_tests()
	print("MPPAPERDOLLCAST %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)


func _mapping_tests() -> void:
	check("casters blijven op cast_caster", Look.sheet_for("cast", "mage") == "cast_caster" and Look.sheet_for("cast", "priest") == "cast_caster" and Look.sheet_for("cast", "psytech") == "cast_caster")
	check("Warrior = cast_swing, Archer = cast_bow (geen lege sheet, geen hit2)", Look.sheet_for("cast", "warrior") == "cast_swing" and Look.sheet_for("cast", "archer") == "cast_bow")
	var w := Look.resolve("cast", "warrior")
	var a := Look.resolve("cast", "archer")
	check("resolve: geen terugval, echte sheet", not bool(w["fallback"]) and w["anim"] == "cast" and w["sheet"] == "cast_swing" and not bool(a["fallback"]) and a["anim"] == "cast" and a["sheet"] == "cast_bow")
	check("FALLBACK_ANIM heeft geen cast meer", not Look.FALLBACK_ANIM.has("cast"))
	check("has_cast_sheet voor alle vijf klassen", Look.has_cast_sheet("warrior") and Look.has_cast_sheet("archer") and Look.has_cast_sheet("mage") and Look.has_cast_sheet("priest") and Look.has_cast_sheet("psytech"))
	check("alle vijf klassen hebben 15 vereiste sheets (cast telt mee)", Look.required_sheets("warrior").size() == 15 and Look.required_sheets("archer").size() == 15 and Look.required_sheets("mage").size() == 15 and Look.required_sheets("priest").size() == 15 and Look.required_sheets("psytech").size() == 15)
	check("lazy sheets bevatten de nieuwe cast-sheets", Look.lazy_sheets("warrior").find("cast_swing") >= 0 and Look.lazy_sheets("archer").find("cast_bow") >= 0 and Look.lazy_sheets("warrior").find("cast_bow") < 0 and Look.lazy_sheets("mage").find("cast_caster") >= 0 and Look.lazy_sheets("priest").find("cast_swing") < 0)
	var spec: Dictionary = Look.FRAMES["cast"]
	var ms: Array = spec["ms"]
	check("cast: 6 frames, release idx 3, ms 160/180/200/120/160/200", int(spec["frames"]) == 6 and int(spec["release"]) == 3 and ms == [160, 180, 200, 120, 160, 200] and str(spec["axis"]) == "rows")
	check("cast-sheetmaat 288x192 (6x4, cel 48x48)", Look.expected_sheet_size("cast") == Vector2i(288, 192) and Baker.sheet_size("cast_swing") == Vector2i(288, 192) and Baker.sheet_size("cast_bow") == Vector2i(288, 192) and Baker.sheet_size("cast_caster") == Vector2i(288, 192))
	check("SHEETS/MP_SHEET_LIST kennen cast_swing en cast_bow; niet in SHEET_LIST", Baker.SHEETS.has("cast_swing") and Baker.SHEETS.has("cast_bow") and Baker.MP_SHEET_LIST.find("cast_swing") >= 0 and Baker.MP_SHEET_LIST.find("cast_bow") >= 0 and Baker.SHEET_LIST.find("cast_swing") < 0 and Baker.SHEET_LIST.find("cast_bow") < 0 and ",".join(Baker.SHEET_LIST) == "walk,attack,hurt,dodge,ko")
	# Priest gebruikt geen scepter op cast_swing.
	var pri := Look.look_for_seat({}, "priest")
	check("Priest-look bakt geen scepter op cast_swing (geen pad in het manifest)", Baker.layer_source(pri, "wapen", "cast_swing") == "" and Baker.layer_source(pri, "wapen", "cast_caster") != "")
	var war := Look.look_for_seat({}, "warrior")
	check("Warrior-look heeft wapen_zwaard op cast_swing, geen scepter", Baker.layer_source(war, "wapen", "cast_swing").ends_with("wapen_zwaard.png"))
	check("cell_rect: 4 richtingen x 6 frames, release-cel idx 3", Look.cell_rect("cast", 0, 3) == Rect2i(144, 0, 48, 48) and Look.cell_rect("cast", 1, 3) == Rect2i(144, 48, 48, 48) and Look.cell_rect("cast", 2, 3) == Rect2i(144, 96, 48, 48) and Look.cell_rect("cast", 3, 3) == Rect2i(144, 144, 48, 48) and Look.cell_rect("cast", 0, 6) == Rect2i() and Look.cell_rect("cast", 4, 0) == Rect2i())
	# Manifest-maten.
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(Baker.LAYERS_PATH))
	var sheets: Dictionary = (manifest as Dictionary).get("sheets", {})
	var ok := true
	for sid in ["cast_swing", "cast_bow"]:
		var got: Dictionary = sheets.get(sid, {})
		if int(got.get("w", 0)) != 288 or int(got.get("h", 0)) != 192 or int(got.get("cols", 0)) != 6 or int(got.get("rows", 0)) != 4 or int(got.get("cw", 0)) != 48 or int(got.get("ch", 0)) != 48:
			ok = false
	check("json-sheetmaten cast_swing/cast_bow = 288x192, 6x4, cel 48x48", ok)


func _hub_identical_tests() -> void:
	var sids := PackedStringArray(["walk", "attack", "hurt", "dodge", "ko"])
	var ident := 0
	var bad := PackedStringArray()
	for i in LOOKS.size():
		for j in sids.size():
			var h := Baker.image_hash(Baker.image_for(LOOKS[i], sids[j]))
			if h == str(GOLDEN[i][j]):
				ident += 1
			else:
				bad.append("look%d/%s" % [i, sids[j]])
	check("hub-bake byte-identiek (30 hashes): %d/30 (afwijking: %s)" % [ident, ", ".join(bad)], bad.is_empty() and ident == 30)
	var ident2 := 0
	var bad2 := PackedStringArray()
	for i in LOOKS.size():
		var baked: Dictionary = Baker.bake(LOOKS[i])
		check("Baker.bake blijft 5 hub-sheets", baked.size() == 5)
		for j in sids.size():
			var tex: Texture2D = baked[sids[j]]
			if Baker.image_hash(tex.get_image()) == str(GOLDEN[i][j]):
				ident2 += 1
			else:
				bad2.append("look%d/%s" % [i, sids[j]])
	check("Baker.bake(look) (parallel) dezelfde 30 hashes (afwijking: %s)" % ", ".join(bad2), bad2.is_empty() and ident2 == 30)


func _cast_frame_tests() -> void:
	# LOOKS[1] = warrior, LOOKS[4] = archer, LOOKS[2] = mage (bestaande cast_caster als regressie).
	var cases := [
		{"look": LOOKS[1], "cls": "warrior", "sheet": "cast_swing"},
		{"look": LOOKS[4], "cls": "archer", "sheet": "cast_bow"},
		{"look": LOOKS[2], "cls": "mage", "sheet": "cast_caster"},
	]
	var palette_failed := 0
	for c in cases:
		var look: Dictionary = c["look"]
		var cls := str(c["cls"])
		var sheet := str(c["sheet"])
		var baked: Dictionary = Baker.bake_sheets(look, PackedStringArray([sheet]))
		check("%s: bake levert %s" % [cls, sheet], baked.has(sheet) and baked[sheet] is Texture2D)
		if not baked.has(sheet):
			continue
		var tex: Texture2D = baked[sheet]
		var want := Vector2i(288, 192)
		check("%s: textuur 288x192" % cls, Vector2i(tex.get_width(), tex.get_height()) == want)
		var img := tex.get_image()
		var cell_bad := PackedStringArray()
		var combos := 0
		for d in 4:
			for f in 6:
				var rect := Look.cell_rect("cast", d, f)
				combos += 1
				if rect.size != Vector2i(48, 48) or not Rect2i(Vector2i.ZERO, want).encloses(rect) or not _has_pixels(img, rect):
					cell_bad.append("%s d%d f%d" % [cls, d, f])
		check("%s: 4 richtingen x 6 frames = %d gevulde cellen 48x48 (%s)" % [cls, combos, ", ".join(cell_bad)], cell_bad.is_empty() and combos == 24)
		# Wapenlaag aanwezig (behalve als de look geen wapen heeft — deze looks hebben een klasse).
		var wpn := Baker.layer_source(look, "wapen", sheet)
		check("%s: wapenbron bestaat voor %s (%s)" % [cls, sheet, wpn], wpn != "" and FileAccess.file_exists(wpn))
		if not _palette_ok(img):
			palette_failed += 1
			print("  buiten palet: ", cls, "/", sheet)
		# Release-frame (idx 3) heeft pixels in elke richting — de impact-pose.
		var rel_ok := true
		for d in 4:
			if not _has_pixels(img, Look.cell_rect("cast", d, 3)):
				rel_ok = false
		check("%s: release-frame (idx 3) heeft pixels in alle 4 richtingen" % cls, rel_ok)
	check("gebakken cast-sheets binnen het masterpalet", palette_failed == 0)
	# Warrior-cast verschilt van hit2 (echte art, geen terugval-kopie).
	var war: Dictionary = LOOKS[1]
	var hit2: Texture2D = Baker.bake_sheets(war, PackedStringArray(["hit2_swing"]))["hit2_swing"]
	var cast: Texture2D = Baker.peek_sheet(war, "cast_swing")
	check("Warrior cast_swing is niet identiek aan hit2_swing (echte art)", Baker.image_hash(cast.get_image()) != Baker.image_hash(hit2.get_image()))
	var arc: Dictionary = LOOKS[4]
	var hit2b: Texture2D = Baker.bake_sheets(arc, PackedStringArray(["hit2_bow"]))["hit2_bow"]
	var castb: Texture2D = Baker.bake_sheets(arc, PackedStringArray(["cast_bow"]))["cast_bow"]
	check("Archer cast_bow is niet identiek aan hit2_bow (echte art)", Baker.image_hash(castb.get_image()) != Baker.image_hash(hit2b.get_image()))


func _cache_tests() -> void:
	var look := {"skin": 1, "hair": 0, "hair_color": 1, "top": 2, "top_color": 1, "bottom": 0, "bottom_color": 0, "head": 0, "class": "warrior"}
	var key := Baker.look_key(look)
	check("peek op nooit gebakken cast_swing is null (bakt/wacht niet)", Baker.peek_sheet(look, "cast_swing") == null and Look.peek(key, "cast", "warrior") == null)
	var paint0 := Baker.warm_layer_paint_count()
	var bytes0 := Baker.warm_bytes_path_count()
	Baker.reset_stats()
	var first := Baker.bake_sheets(look, PackedStringArray(["cast_swing"]))
	check("eerste bake: 1 bak, 0 hits", first.has("cast_swing") and Baker.bakes == 1 and Baker.cache_hits == 0)
	check("lazy cast-bake laat geen laag-paint- of bytes-cache achter", Baker.warm_layer_paint_count() == paint0 and Baker.warm_bytes_path_count() == bytes0)
	Baker.reset_stats()
	var second := Baker.bake_sheets(look, PackedStringArray(["cast_swing"]))
	check("tweede bake: zelfde texture, alleen cache-hit", second["cast_swing"] == first["cast_swing"] and Baker.bakes == 0 and Baker.cache_hits == 1)
	check("peek geeft de gebakken textuur (Warrior-cast)", Baker.peek_sheet(look, "cast_swing") == first["cast_swing"] and Look.peek(key, "cast", "warrior") == first["cast_swing"])
	Baker.clear_cache()
	check("clear_cache ruimt de cast-textuur op", Baker.peek_sheet(look, "cast_swing") == null)
	var again := Baker.bake_sheets(look, PackedStringArray(["cast_swing"]))
	check("opnieuw bakken geeft dezelfde pixels", Baker.image_hash((again["cast_swing"] as Texture2D).get_image()) == Baker.image_hash((first["cast_swing"] as Texture2D).get_image()))
	# Hub-bake tijdens/na cast-bake blijft byte-identiek.
	var ident := 0
	for j in 5:
		if Baker.image_hash(Baker.image_for(LOOKS[1], ["walk", "attack", "hurt", "dodge", "ko"][j])) == str(GOLDEN[1][j]):
			ident += 1
	check("hub-bake na cast-bake blijft byte-identiek (warrior-look, 5 hashes)", ident == 5)


func _has_pixels(img: Image, rect: Rect2i) -> bool:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if img.get_pixel(x, y).a > 0.0:
				return true
	return false


func _palette_ok(img: Image) -> bool:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a8 != 0 and not Baker.palette_has(c):
				return false
	return true

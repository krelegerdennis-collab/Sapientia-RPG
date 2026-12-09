extends Node
## MP fase 9a: paper-doll baker levert de MP-animaties (P9_INTEGRATIE.md §3 stap 9a). Runner-only (niet in tests.yml):
##   godot --path . -- --mppaperdoll9atest
## Meet: (1) elke klasse x vereiste anim x 4 richtingen bakt met de juiste maat/framegetallen en een gevuld frame,
## (2) de bestaande hub-bake is byte-identiek (SHA256-gouden waarden van c14b1f0f, vóór deze wijziging),
## (3) cache (bake_sheets, peek, geen laag-/Image-cache voor lazy sheets), (4) look-mapper, schild, terugval.
## Bestaande tests en tests.yml blijven ongewijzigd.

const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")
const AvatarBlobC := preload("res://scripts/net/avatar_blob.gd")

const BAKE_MS_LIMIT_LOCAL := 120.0   # gemiddeld per lazy sheet (cold: lagen decoderen + herkleuren, geen warme caches)
const BAKE_MS_LIMIT_CI := 300.0

## Zelfde looks als /workspace/mp9a_notes/dump_golden.gd (draaide op c14b1f0f).
const LOOKS := [
	{"skin": 2, "hair": 3, "hair_color": 5, "top": 1, "top_color": 0, "bottom": 2, "bottom_color": 4, "head": 1, "head_color": 1, "class": "priest"},
	{"skin": 0, "hair": 0, "hair_color": 0, "top": 0, "top_color": 0, "bottom": 0, "bottom_color": 0, "head": 0, "head_color": 0, "class": "warrior"},
	{"skin": 1, "hair": 1, "hair_color": 2, "top": 2, "top_color": 3, "bottom": 1, "bottom_color": 1, "head": 2, "head_color": 2, "class": "mage"},
	{"skin": 3, "hair": 5, "hair_color": 7, "top": 3, "top_color": 5, "bottom": 2, "bottom_color": 2, "head": 0, "head_color": 0, "class": "psytech"},
	{"skin": 2, "hair": 4, "hair_color": 4, "top": 1, "top_color": 2, "bottom": 0, "bottom_color": 3, "head": 1, "head_color": 3, "class": "archer", "cape": "rood"},
	{"skin": "licht", "hair": -1, "top": -1, "bottom": -1, "head": -1, "class": ""},
]

## SHA256 (Baker.image_hash(Baker.image_for(look, sheet))) per look, in de volgorde walk, attack, hurt, dodge, ko.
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
var is_ci := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	is_ci = OS.get_environment("CI") != ""
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if ok:
		passes += 1
	else:
		failures += 1


func _run() -> void:
	_data_tests()
	_hub_identical_tests()
	_look_tests()
	_mapping_tests()
	_bake_matrix_tests()
	_overlay_tests()
	_cache_tests()
	await _async_tests()
	print("MPPAPERDOLL9A %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)


func _data_tests() -> void:
	check("SHEET_LIST blijft de 5 hub-sheets", ",".join(Baker.SHEET_LIST) == "walk,attack,hurt,dodge,ko")
	check("laagvolgorde blijft 10 lagen (schild is een overlay, geen ORDER-laag)", Baker.layer_order().size() == 10 and Baker.layer_order()[9] == "wapen")
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(Baker.LAYERS_PATH))
	check("manifest laadt", manifest is Dictionary)
	var sheets: Dictionary = (manifest as Dictionary).get("sheets", {}) if manifest is Dictionary else {}
	var all_ids := PackedStringArray(Baker.SHEET_LIST)
	all_ids.append_array(Baker.MP_SHEET_LIST)
	var sizes_ok := true
	for sid in all_ids:
		var want := Baker.sheet_size(sid)
		var got: Dictionary = sheets.get(sid, {})
		if want == Vector2i.ZERO or int(got.get("w", -1)) != want.x or int(got.get("h", -1)) != want.y:
			sizes_ok = false
			print("  maat fout: ", sid)
		elif int(got.get("cols", 0)) * int(got.get("cw", 0)) != want.x or int(got.get("rows", 0)) * int(got.get("ch", 0)) != want.y:
			sizes_ok = false
			print("  cellen kloppen niet: ", sid)
	check("json-sheetmaten = baker voor %d sheets (5 hub + %d MP)" % [all_ids.size(), Baker.MP_SHEET_LIST.size()], sizes_ok)
	check("elke MP-sheet staat in SHEETS", _all_in(Baker.MP_SHEET_LIST, Baker.SHEETS))
	# Elke laag-optie met een pad voor een MP-sheet wijst naar een bestaand PNG met de sheetmaat.
	var layers: Dictionary = (manifest as Dictionary).get("layers", {}) if manifest is Dictionary else {}
	var paths := 0
	var bad := PackedStringArray()
	for lname in layers:
		var opts: Dictionary = layers[lname].get("options", {})
		for oid in opts:
			for sid in Baker.MP_SHEET_LIST:
				var p := str((opts[oid] as Dictionary).get(sid, ""))
				if p == "":
					continue
				paths += 1
				var img := Image.new()
				if not FileAccess.file_exists(p) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK:
					bad.append(p)
				elif Vector2i(img.get_width(), img.get_height()) != Baker.sheet_size(sid):
					bad.append(p)
	check("%d MP-laagpaden bestaan en hebben de sheetmaat (fout: %s)" % [paths, ", ".join(bad)], paths > 500 and bad.is_empty())
	var ov: Dictionary = (manifest as Dictionary).get("overlays", {}) if manifest is Dictionary else {}
	var sh_paths: Dictionary = ov.get("schild", {}).get("sheets", {})
	check("schild-overlay alleen voor guard_swing en guard_hit_swing", sh_paths.keys().size() == 2 and sh_paths.has("guard_swing") and sh_paths.has("guard_hit_swing"))


func _all_in(list: PackedStringArray, dict: Dictionary) -> bool:
	for k in list:
		if not dict.has(k):
			return false
	return true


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
	check("hub-bake byte-identiek aan c14b1f0f: %d/%d sheet-hashes (afwijking: %s)" % [ident, LOOKS.size() * sids.size(), ", ".join(bad)], bad.is_empty())
	# Volledige avatar-bake (5 parallelle taken, hurt+dodge delen een maat): zelfde pixels als de losse sheets.
	var ident2 := 0
	var bad2 := PackedStringArray()
	for i in LOOKS.size():
		var baked: Dictionary = Baker.bake(LOOKS[i])
		for j in sids.size():
			var tex: Texture2D = baked[sids[j]]
			if Baker.image_hash(tex.get_image()) == str(GOLDEN[i][j]):
				ident2 += 1
			else:
				bad2.append("look%d/%s" % [i, sids[j]])
	check("Baker.bake(look) (parallel) geeft dezelfde pixels: %d/%d (afwijking: %s)" % [ident2, LOOKS.size() * sids.size(), ", ".join(bad2)], bad2.is_empty())
	check("Baker.bake(look) bakt nog steeds precies 5 sheets", (Baker.bake(LOOKS[0]) as Dictionary).size() == 5)


func _look_tests() -> void:
	# Blob -> zelfde look-sleutel als het hub-pad (online_hal._look_dict).
	var src := {"body": 0, "skin": 2, "hair": 3, "hair_color": 5, "top": 1, "top_color": 4, "bottom": 2, "bottom_color": 1, "head": 1, "class": "archer"}
	var blob := AvatarBlobC.encode(src)
	check("blob is 16 bytes", blob.size() == 16)
	var decoded := AvatarBlobC.decode(blob)
	decoded["class"] = str(decoded.get("class_id", "archer"))   # exact zoals online_hal._look_dict
	var mine := Look.look_for_seat(blob, "archer")
	check("look_for_seat(blob) = hub-look (zelfde look_key)", Baker.look_key(mine) == Baker.look_key(decoded))
	check("look_for_seat(blob) bakt dezelfde walk-sheet als de hub", Baker.image_hash(Baker.image_for(mine, "walk")) == Baker.image_hash(Baker.image_for(decoded, "walk")))
	# TEMPORARY ASSUMPTION: gear verandert de look niet.
	var k0 := Baker.look_key(Look.look_for_seat(blob, "archer", {}))
	var k1 := Baker.look_key(Look.look_for_seat(blob, "archer", {"wapen": "t5_boog", "harnas": "t5_zwaar", "helm": "t5_helm", "schild": "t5_schild"}))
	check("gear/equip verandert de look-sleutel niet (v1: geen tiers in de run)", k0 == k1)
	# AI-stoel zonder blob: vaste standaardlook per klasse, geldige AvatarBlob-waarden, per klasse een eigen wapen.
	var keys := {}
	var ai_ok := true
	for cls in Look.CLASS_IDS:
		var look := Look.look_for_seat(PackedByteArray(), cls)
		var enc := AvatarBlobC.encode(look)
		if enc.size() != 16 or str(look.get("class", "")) != cls:
			ai_ok = false
		keys[Baker.look_key(look)] = true
		if Baker.look_key(Look.look_for_seat(PackedByteArray(), cls)) != Baker.look_key(look):
			ai_ok = false
	check("AI-stoel (geen blob): geldige standaardlook per klasse, deterministisch", ai_ok)
	check("5 klassen = 5 verschillende standaardlooks", keys.size() == 5)
	check("ongeldige blob valt terug op de standaardlook", Baker.look_key(Look.look_for_seat(PackedByteArray([1, 2, 3]), "mage")) == Baker.look_key(Look.default_look("mage")))
	check("story-held-id mapt naar klasse (dennis = warrior)", Look.class_of("dennis") == "warrior" and Look.family_for("orion") == "bow")


func _mapping_tests() -> void:
	check("familie per klasse", Look.family_for("warrior") == "swing" and Look.family_for("priest") == "swing" and Look.family_for("archer") == "bow" and Look.family_for("mage") == "prism" and Look.family_for("psytech") == "prism")
	check("hit1 swing = bestaande hub-sheet 'attack'", Look.sheet_for("hit1", "warrior") == "attack" and Look.sheet_for("hit1", "priest") == "attack")
	check("hit1 bow/prism hebben eigen sheet", Look.sheet_for("hit1", "archer") == "hit1_bow" and Look.sheet_for("hit1", "mage") == "hit1_prism" and Look.sheet_for("hit1", "psytech") == "hit1_prism")
	check("cast-sheet: casters cast_caster, Warrior cast_swing, Archer cast_bow", Look.sheet_for("cast", "mage") == "cast_caster" and Look.sheet_for("cast", "priest") == "cast_caster" and Look.sheet_for("cast", "psytech") == "cast_caster" and Look.sheet_for("cast", "warrior") == "cast_swing" and Look.sheet_for("cast", "archer") == "cast_bow")
	var fb := Look.resolve("cast", "warrior")
	var fb_a := Look.resolve("cast", "archer")
	check("cast voor Warrior/Archer gebruikt eigen sheet (geen hit2-terugval)", fb["fallback"] == false and fb["anim"] == "cast" and fb["sheet"] == "cast_swing" and fb_a["fallback"] == false and fb_a["anim"] == "cast" and fb_a["sheet"] == "cast_bow")
	check("onbekende anim/klasse geeft lege sheet", Look.sheet_for("nope", "mage") == "" and Look.sheet_for("hit1", "nope") == "")
	var every := true
	for cls in Look.CLASS_IDS:
		for sheet in Look.required_sheets(cls, true):
			if not Baker.SHEETS.has(sheet):
				every = false
	check("elke vereiste sheet is een bekende baker-sheet", every)
	check("lazy sheets = vereist min hub-sheets", Look.lazy_sheets("warrior").size() + Look.hub_sheets("warrior").size() == Look.required_sheets("warrior").size() and Look.hub_sheets("warrior").size() == 5)
	check("alle vijf klassen hebben 15 verplichte sheets", Look.required_sheets("mage").size() == 15 and Look.required_sheets("priest").size() == 15 and Look.required_sheets("psytech").size() == 15 and Look.required_sheets("warrior").size() == 15 and Look.required_sheets("archer").size() == 15)
	# Framegegevens.
	var frames_ok := true
	for anim in Look.FRAMES:
		var spec: Dictionary = Look.FRAMES[anim]
		var ms: Array = spec["ms"]
		if not ms.is_empty() and ms.size() != int(spec["frames"]):
			frames_ok = false
		var sheet := str(Look.ANIM_SHEET[anim]).replace("{fam}", "swing")
		if sheet == "hit1_swing":
			sheet = "attack"
		if Baker.sheet_size(sheet) != Look.expected_sheet_size(anim):
			frames_ok = false
			print("  framematen: ", anim, " ", Baker.sheet_size(sheet), " vs ", Look.expected_sheet_size(anim))
	check("FRAMES: ms-lijst = framegetal en sheetmaat = kolommen x rijen x cel", frames_ok)
	var rel_ok := true
	for anim in ["hit1", "hit2", "finisher", "heavy_release", "cast"]:
		if int(Look.FRAMES[anim]["release"]) != 3 or int(Look.FRAMES[anim]["frames"]) != 6:
			rel_ok = false
	check("6-frame-aanvallen: release op idx 3", rel_ok)
	check("dir_index: down/left/right/up", Look.dir_index(Vector2i.DOWN) == 0 and Look.dir_index(Vector2i.LEFT) == 1 and Look.dir_index(Vector2i.RIGHT) == 2 and Look.dir_index(Vector2i.UP) == 3 and Look.dir_index(Vector2i.ZERO) == 0)
	check("cell_rect: rij = richting, kolom = frame; walk 24x32; hurt = kolom per richting", Look.cell_rect("hit1", 2, 3) == Rect2i(144, 96, 48, 48) and Look.cell_rect("walk", 1, 4) == Rect2i(96, 32, 24, 32) and Look.cell_rect("hurt", 3, 0) == Rect2i(144, 0, 48, 48) and Look.cell_rect("hit1", 0, 6) == Rect2i() and Look.cell_rect("ko", 3, 0) == Rect2i(0, 0, 48, 48))


func _bake_matrix_tests() -> void:
	var total_ms := 0.0
	var sheets_baked := 0
	var palette_failed := 0
	for i in 5:
		var look: Dictionary = LOOKS[i]
		var cls := str(look["class"])
		var t0 := Time.get_ticks_usec()
		var baked: Dictionary = Look.bake_all(look, cls)
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		var lazy := Look.lazy_sheets(cls)
		total_ms += dt
		sheets_baked += lazy.size()
		var cell_bad := PackedStringArray()
		var size_bad := PackedStringArray()
		var weapon_bad := PackedStringArray()
		var combos := 0
		for anim in Look.REQUIRED_ANIMS:
			var res := Look.resolve(anim, cls)
			var sheet := str(res["sheet"])
			if sheet == "" or not baked.has(sheet):
				size_bad.append("%s/%s: geen sheet" % [cls, anim])
				continue
			var eff := str(res["anim"])
			var tex: Texture2D = baked[sheet]
			var want := Look.expected_sheet_size(eff)
			if Vector2i(tex.get_width(), tex.get_height()) != want or want != Baker.sheet_size(sheet):
				size_bad.append("%s/%s" % [cls, anim])
				continue
			var img := tex.get_image()
			if sheet != "walk" and sheet != "ko" and sheet != "downed" and sheet != "revive_channel" and sheet != "revive_getup" and Baker.layer_source(look, "wapen", sheet) == "":
				# schild/wapen-bron ontbreekt voor deze sheet: dan is er geen wapenlaag getekend
				weapon_bad.append("%s/%s" % [cls, sheet])
			for d in 4:
				for f in int(Look.FRAMES[eff]["frames"]):
					var rect := Look.cell_rect(eff, d, f)
					combos += 1
					if rect.size == Vector2i.ZERO or not Rect2i(Vector2i.ZERO, want).encloses(rect) or not _has_pixels(img, rect):
						cell_bad.append("%s/%s d%d f%d" % [cls, eff, d, f])
		check("%s: %d anims x 4 richtingen x frames = %d cellen, maten kloppen" % [cls, Look.REQUIRED_ANIMS.size(), combos], size_bad.is_empty() and combos > 150)
		check("%s: geen lege cel (%s)" % [cls, ", ".join(cell_bad.slice(0, 6))], cell_bad.is_empty())
		check("%s: wapenlaag-bron bestaat in elke gevechtssheet (%s)" % [cls, ", ".join(weapon_bad)], weapon_bad.is_empty())
		check("%s: hub-sheets zitten in dezelfde set (walk/attack/hurt/dodge/ko)" % cls, baked.has("walk") and baked.has("attack") and baked.has("ko"))
		# Palet: alles wat de baker schrijft zit in het masterpalet (nieuwe sheets: alleen bij 2 looks, kost tijd).
		if i == 1 or i == 2:
			for sheet in lazy:
				if not _palette_ok((baked[sheet] as Texture2D).get_image()):
					palette_failed += 1
					print("  buiten palet: ", cls, "/", sheet)
	check("alle gebakken MP-sheets (warrior, mage) binnen het masterpalet", palette_failed == 0)
	var avg := total_ms / float(maxi(1, sheets_baked))
	print("INFO  lazy bake gemiddeld %.1f ms per sheet (%d sheets, 5 looks, cold; totaal %.0f ms)" % [avg, sheets_baked, total_ms])
	check("bake-tijd per lazy sheet onder de limiet (%.0f ms)" % (BAKE_MS_LIMIT_CI if is_ci else BAKE_MS_LIMIT_LOCAL), avg < (BAKE_MS_LIMIT_CI if is_ci else BAKE_MS_LIMIT_LOCAL))


func _overlay_tests() -> void:
	var war: Dictionary = LOOKS[1]
	var pri: Dictionary = LOOKS[0]
	var arc: Dictionary = LOOKS[4]
	var sz := Baker.sheet_size("guard_swing")
	check("schild: Warrior ja in guard_swing", Baker._overlay_images(war, "guard_swing", sz).size() == 1)
	check("schild: Warrior ja in guard_hit_swing", Baker._overlay_images(war, "guard_hit_swing", Baker.sheet_size("guard_hit_swing")).size() == 1)
	check("schild: Priest (scepter) nee", Baker._overlay_images(pri, "guard_swing", sz).is_empty())
	check("schild: Archer nee, ook niet in guard_bow", Baker._overlay_images(arc, "guard_bow", Baker.sheet_size("guard_bow")).is_empty())
	check("schild: Warrior niet in hit2_swing/attack", Baker._overlay_images(war, "hit2_swing", Baker.sheet_size("hit2_swing")).is_empty() and Baker._overlay_images(war, "attack", Baker.sheet_size("attack")).is_empty())
	# Schildpixels staan echt in de gebakken guard-sheet (bovenop, niet alleen geladen).
	var shield := Image.new()
	shield.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/sprites/paperdoll/schild_warrior/schild.png"))
	var baked := (Baker.bake_sheets(war, PackedStringArray(["guard_swing"]))["guard_swing"] as Texture2D).get_image()
	var sh_px := 0
	var covered := 0
	for y in shield.get_height():
		for x in shield.get_width():
			if shield.get_pixel(x, y).a > 0.5:
				sh_px += 1
				if baked.get_pixel(x, y).a > 0.5:
					covered += 1
	check("schild-pixels (%d) liggen in de gebakken guard_swing" % sh_px, sh_px > 100 and covered == sh_px)
	var no_shield := (Baker.bake_sheets(pri, PackedStringArray(["guard_swing"]))["guard_swing"] as Texture2D).get_image()
	check("Priest-guard verschilt van Warrior-guard (wapen/schild)", Baker.image_hash(baked) != Baker.image_hash(no_shield))


func _cache_tests() -> void:
	# Verse look, nog nooit gebakken.
	var look := {"skin": 1, "hair": 2, "hair_color": 6, "top": 2, "top_color": 2, "bottom": 1, "bottom_color": 2, "head": 1, "head_color": 0, "class": "mage"}
	var key := Baker.look_key(look)
	check("peek op een nooit gebakken look geeft null (bakt/wacht niet)", Baker.peek_sheet(look, "cast_caster") == null and Look.peek(key, "cast", "mage") == null)
	var lazy := Look.lazy_sheets("mage")
	var paint0 := Baker.warm_layer_paint_count()
	var bytes0 := Baker.warm_bytes_path_count()
	Baker.reset_stats()
	var first := Baker.bake_sheets(look, lazy)
	check("eerste bake: %d sheets, %d bakes geteld, 0 hits" % [lazy.size(), Baker.bakes], first.size() == lazy.size() and Baker.bakes == lazy.size() and Baker.cache_hits == 0)
	check("lazy bake laat geen laag-paint-cache of bytes-cache achter (geheugen)", Baker.warm_layer_paint_count() == paint0 and Baker.warm_bytes_path_count() == bytes0)
	var img_cached := false
	for sid in lazy:
		if Baker._images.has("%s#%s" % [key, sid]) or Baker._recolored.has("%s#%s" % [key, sid]):
			img_cached = true
	check("lazy bake houdt geen CPU-Image vast (alleen de textuur)", not img_cached)
	Baker.reset_stats()
	var second := Baker.bake_sheets(look, lazy)
	var same := true
	for sid in lazy:
		if first[sid] != second[sid]:
			same = false
	check("tweede bake: zelfde texture-instanties, alleen cache-hits (%d hits, %d bakes)" % [Baker.cache_hits, Baker.bakes], same and Baker.bakes == 0 and Baker.cache_hits == lazy.size())
	check("peek geeft de gebakken textuur terug", Baker.peek_sheet(look, "cast_caster") == first["cast_caster"] and Look.peek(key, "cast", "mage") == first["cast_caster"] and Look.peek(key, "hit1", "mage") == first["hit1_prism"])
	# clear_cache gooit de lazy texturen weg (geheugen terug), warme caches blijven.
	Baker.clear_cache()
	check("clear_cache ruimt de lazy texturen op", Baker.peek_sheet(look, "cast_caster") == null)
	# Zelfde look, zelfde pixels na opnieuw bakken (deterministisch).
	var again := Baker.bake_sheets(look, PackedStringArray(["cast_caster"]))
	check("opnieuw bakken geeft dezelfde pixels", Baker.image_hash((again["cast_caster"] as Texture2D).get_image()) == Baker.image_hash((first["cast_caster"] as Texture2D).get_image()))
	var rb := Baker.bake_sheets(look, PackedStringArray(["nope", "", "hit2_prism"]))
	check("onbekende sheetnamen worden overgeslagen", rb.size() == 1 and rb.has("hit2_prism"))
	# Aparte looks delen geen cache-sleutel.
	var other := look.duplicate()
	other["hair_color"] = 1
	check("andere look = andere cache-sleutel (peek null)", Baker.peek_sheet(other, "hit2_prism") == null)
	# Equip midden in de run bestaat niet: de sleutel bevriest (zelfde look => zelfde sleutel).
	check("look-sleutel is stabiel", Baker.look_key(look) == key)


func _async_tests() -> void:
	var look := {"skin": 3, "hair": 0, "hair_color": 3, "top": 0, "top_color": 4, "bottom": 2, "bottom_color": 1, "head": 0, "head_color": 0, "class": "archer"}
	var sheets := Look.lazy_sheets("archer")
	var task := Baker.bake_sheets_async(look, sheets)
	var waited := 0
	while not WorkerThreadPool.is_task_completed(task) and waited < 600:
		await get_tree().process_frame
		waited += 1
	WorkerThreadPool.wait_for_task_completion(task)
	var ready := true
	for sid in sheets:
		if Baker.peek_sheet(look, sid) == null:
			ready = false
	check("async-bake: alle %d lazy sheets staan klaar via peek" % sheets.size(), ready)
	# Zelfde pixels als synchroon componeren.
	var ok := true
	for sid in ["hit1_bow", "guard_bow", "downed"]:
		var a := Baker.image_hash((Baker.peek_sheet(look, sid)).get_image())
		var b := Baker.image_hash(Baker._compose(look, sid))
		if a != b:
			ok = false
	check("async-bake geeft dezelfde pixels als synchroon", ok)
	# Hub-bake tijdens een lopende async-bake blijft byte-identiek (gedeelde compose-buffers onder slot).
	var look2 := {"skin": 1, "hair": 3, "hair_color": 2, "top": 3, "top_color": 1, "bottom": 1, "bottom_color": 0, "head": 2, "head_color": 1, "class": "psytech"}
	var task2 := Baker.bake_sheets_async(look2, Look.lazy_sheets("psytech"))
	var hub_hash := PackedStringArray()
	for sid in ["walk", "attack", "hurt", "dodge", "ko"]:
		hub_hash.append(Baker.image_hash(Baker.image_for(LOOKS[1], sid)))
	WorkerThreadPool.wait_for_task_completion(task2)
	var same := true
	for j in 5:
		if hub_hash[j] != str(GOLDEN[1][j]):
			same = false
	check("hub-bake tijdens async-bake blijft byte-identiek", same)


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

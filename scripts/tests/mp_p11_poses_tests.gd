extends Node
## MP-split fase 11 (P11 skill-poses, RPG ART RAAD-20): 108 nieuwe paper-doll-PNG's + LAZY-BAKE van bash/aimed/evade/cast_forward.
## Runner-only (niet in tests.yml):  godot --path . -- --mpp11posestest
## Meet: (1) 108 bestanden laden met maat 288x192 / 6 kolommen x 4 rijen, (2) lazy-bake pas bij eerste gebruik, nooit bij de start,
## (3) terugval (null, geen taak) bij ontbrekende/niet-gebakken textuur, onjuiste klasse, hold_async, (4) solo-goldens (sha256 van gebakken
## hub- en vereiste sheets + gedrag van Look.resolve/sheet_for/required_sheets op base 4881c580) zijn onveranderd.
## Bestaande tests, tests.yml en mp_paperdoll_9a_tests blijven ongewijzigd.

const Baker := preload("res://scripts/online/paper_doll_baker.gd")
const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")
const SeatC := preload("res://scripts/mp/mp_paperdoll_seat.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")

const NEW_SHEETS := ["bash_swing", "aimed_bow", "evade_bow", "cast_forward_caster"]
const NEW_ANIMS := ["bash", "aimed", "evade", "cast_forward"]
const SHEET_FILES := {"bash_swing": 27, "aimed_bow": 26, "evade_bow": 26, "cast_forward_caster": 28}
const OVERLAY := "res://assets/sprites/paperdoll/schild_warrior/schild_bash_swing.png"
const PD_DIR := "res://assets/sprites/paperdoll/"

const LOOKS := [
	{"skin": 2, "hair": 3, "hair_color": 5, "top": 1, "top_color": 0, "bottom": 2, "bottom_color": 4, "head": 1, "head_color": 1, "class": "priest"},
	{"skin": 0, "hair": 0, "hair_color": 0, "top": 0, "top_color": 0, "bottom": 0, "bottom_color": 0, "head": 0, "head_color": 0, "class": "warrior"},
	{"skin": 1, "hair": 1, "hair_color": 2, "top": 2, "top_color": 3, "bottom": 1, "bottom_color": 1, "head": 2, "head_color": 2, "class": "mage"},
	{"skin": 3, "hair": 5, "hair_color": 7, "top": 3, "top_color": 5, "bottom": 2, "bottom_color": 2, "head": 0, "head_color": 0, "class": "psytech"},
	{"skin": 2, "hair": 4, "hair_color": 4, "top": 1, "top_color": 2, "bottom": 0, "bottom_color": 3, "head": 1, "head_color": 3, "class": "archer", "cape": "rood"},
]
const OLD_ANIMS := ["walk", "hurt", "dodge", "ko", "hit1", "hit2", "finisher", "heavy_charge", "heavy_release", "guard", "guard_hit", "cast", "downed", "revive_channel", "revive_getup", "victory", "nope"]

## Solo-goldens, gedumpt op base 4881c580 (feature/mp-split incl. #663 cast_swing/cast_bow, vóór de P11-wijziging) met dezelfde berekening als _solo_lines(): sha256 van de gebakken pixels
## per klasse x vereiste sheet (hub + lazy) + een digest over het gedrag van Look.resolve/sheet_for/required/hub/lazy_sheets/FRAMES/cell_rect.
const GOLDEN_SOLO: Array[String] = [
	"priest/walk 9116155328c1cb88d238cfea7f9b092b0dc6f953c9a6f358a2ff8258510782fd",
	"priest/hurt e212bbf3cd56afd5a0d95c8439e510da27f190040749932189b2048a0e88569c",
	"priest/dodge 2fb0ade79c1f9ee95563c5c3c4901ff2ad8c80d6b8c93c995b6fcd37b35e10b8",
	"priest/ko 470f3e394a48119625bf6524c07c0fd23fe8e13ad7f94a4e98cb983405a88287",
	"priest/attack 02614df7dbd4fc08bbeb2f955464d63845c25c5a009ddbd10c482898a876b28d",
	"priest/hit2_swing e707b8fcb9cac5b30e648cea62f520cca9576caff7d9fe88e20b5214e931e441",
	"priest/finisher_swing b4ece77b6fe11dc9e2e1c67a54471888c50f588153951b425d07fd6cf82f06c9",
	"priest/heavy_charge_swing 52aa1389b798ed134993eeda5f121578221745002b683fef36d3dd5032cc154d",
	"priest/heavy_release_swing 72c0d8e2368d2a93071b68c92f8c8278508b637171e7d90a1cf523105206784e",
	"priest/guard_swing 814f92be1a82ad31f9bb45346d7e0191a797de4979f1eed52ee59599afbf22de",
	"priest/guard_hit_swing 21c29593e36c0a6ec43035faf921d000e0994133c712999657baf1833aceac19",
	"priest/cast_caster a7a7307a021206ade1c41f04a84698a3c4d0f550a7fd4efc8e91d34db7a36c26",
	"priest/downed 46ed242773eaae2517ab6458f9e64831c452396c2717748b12bd16652004d0e5",
	"priest/revive_channel a96ddb755585d887a6eb9ed11680e44abecadf6b5c0c0af14aeedb6dab692098",
	"priest/revive_getup 2e01e54e5ba31119c7a309219d19a9fbee05dea380e2926c4e14931fce92a6fd",
	"priest/victory_swing 0fed98d3dc48c215ee49dc97dbe3632b5381fc3da213a00ad3587587718f2b0e",
	"warrior/walk 44e30cbafdf3adebd028d707f1b8777e891556ea257842e7c4b3f64d7dede50e",
	"warrior/hurt 8dd17ca00ecbbf4e3270ea036d61462aa62fe405a6fd786e26a488ce9d394eef",
	"warrior/dodge bf1dafae4a0d08bb08b3effb774a2bd2a562eff84ed560fb8f90c98b1bbbdf77",
	"warrior/ko a92cc6e44f925e3795fb04f453db22b982e9db915903001852b91121fb7cb918",
	"warrior/attack a2369bde40ee1f25357bd327e70912ee43c9ea0cc039f729a77383c938decbc6",
	"warrior/hit2_swing 8702bd550d0931a17dcc84760d4782c9cf78dd57a537e43517d708d63ff04952",
	"warrior/finisher_swing fc85ec8e83f419e09b3c6b9d6f9777a00f0ad3054a39013917c116ff922455c3",
	"warrior/heavy_charge_swing 81c7a77b03520b353e6b01e3a7d63c048bb5e121a4b04eb99396eb2fc6dc0d5b",
	"warrior/heavy_release_swing d85bee8be34b691bfb1b9189172ee811eeb0a0b0608b6e653a438260693f2e4a",
	"warrior/guard_swing 5afaddccb1c4e1b0d4ebc9afb37b02561a6db2da9eea879402dd0233b3f98fc4",
	"warrior/guard_hit_swing 5d5a6e37fe912b7be45c4233133485c21cbfe735e386b672d60bd406620dfb25",
	"warrior/cast_swing eda09e7b26fdc368fa99207de3ad51081b1656465ee7d23258e704940dc16e4d",
	"warrior/downed 359dc2db788fb2173fd9d36f9cc0eac217dfaae721de1e9d36f9994d97f4381d",
	"warrior/revive_channel 7cfca4a2b1f7ae64ef1d8562b3e1916201719561094f4eed228be02bc1693502",
	"warrior/revive_getup 4c04a5b8d3139ca416e41f86f3efa53673dd951eb4c825fddf8a8926b00bd8de",
	"warrior/victory_swing f70f81d877f2368a2637c1af77445a167a93bfbd77c383ec7537fe9a4ba9d500",
	"mage/walk 1392a865f5b46a47a5ef815aa0ba71fd5462b91887ed8fe5519c916f47ebc9ce",
	"mage/hurt f6fe7cd87e779e6d7d607b3b9ad6973ae37a066a3088f41f09fd6dc7848e85c2",
	"mage/dodge eb29fec8bb46a7cddae9915306c67f47ebbbcccd2c0c333ff2d1a01c8cd0e44b",
	"mage/ko d0a3be19dbff1af2ab1b3864220c2f5ed9f55bb4fa9da3147001301b5ca2d764",
	"mage/hit1_prism 6d1de4193bf8cfacca6b301d02ddb401ec0441585c79d8c029df186da764a19e",
	"mage/hit2_prism 49dd62300ae4725b9934521850f668b26b5227b6af3b7efeb9dbe12e74034a93",
	"mage/finisher_prism be886c8b465c64e738d6af151ba4215ea985437e65ab642d62e1830c34af97c6",
	"mage/heavy_charge_prism f2ff85b7364e76757b733f479dd00b593cc535b58b38ce4d81ebfa5ff001076f",
	"mage/heavy_release_prism c97372fef5dcb284164e4c69c029c1ea2e21f64f63812d1b1bce6418e5b60a12",
	"mage/guard_prism b746b14e33e5247a78945f574002140754d31133a0b7cf3c42f6ba0405e3b003",
	"mage/guard_hit_prism e1c74fc4834a1d291bcce9f08f84f371da86a08333fd09b9af1144ce185d7910",
	"mage/cast_caster 867ca7a5561f69ffc0fd7ccf52618003912c5ddb9fa50aa64bc1dcf58df07eaf",
	"mage/downed 4bce4ed60df32c3267a632841ea4195b767caec4c5c15bec658b8e23e6d93e4b",
	"mage/revive_channel ad3f909e377d9ce8ea2de9783de22a255dcdb85ced48dc14c4b9f294d64e2789",
	"mage/revive_getup 9d97cbe5ecfe8779ac4e81a9d2f216b3478ebc6e85184b6cc6d628dea42b84bd",
	"mage/victory_prism 87b5e7f3317c2762a2e575e4289c7e74dbce6f4f8d6ae480708e391c33c2c0b2",
	"psytech/walk 6f28452ac080868c3900553041a8b1b06687b951e0846bc77909031ba7e61620",
	"psytech/hurt e7ef9579828b1a81ccc28ca163234be5ed0eb63248f5e963fd815a7f8448f1ff",
	"psytech/dodge 4b9f5e1211224d270c086e7350529e1dc15b2877df00efeeaa1b0589db544334",
	"psytech/ko 7702ad9b6f9e1e09a66c6bc37a91e9859e37ddf07df76740a84cc924af9c791a",
	"psytech/hit1_prism 141dc9e6590394ec8859d1b94b1200713cb84e24d709a709cf76e98d1134d1d4",
	"psytech/hit2_prism fbe5dbad33c2b63b2997fcc9da9ba77b425a4663d59432f46687441aef1788a8",
	"psytech/finisher_prism 3a76a582737efccc97395ee112b7b81966ec3a31a5a25aec1e8717cd06095348",
	"psytech/heavy_charge_prism 32187ab0f2ffc584ecdce2517fb89fe3d7db19772f0032e184776c50244e5aa0",
	"psytech/heavy_release_prism b31bc2587bf5b0e7ac58b9635fc2f7f7a83be6ef4f5c0b30912859fb10bf0e7e",
	"psytech/guard_prism 09c198e9501310a4f219a5b85d66951ac5340bc9b4dc054556e0eb3964d4b8d7",
	"psytech/guard_hit_prism 86afc0adb3e56d2a0505d0ff331d21589b3173773daa68057255d89e6cf890d7",
	"psytech/cast_caster ecd09c651f52772130db8f4cfb4316c4313972ede639f0233885f3f7d12b445e",
	"psytech/downed 6954fd437772b69fc59c1bfb32f3a7f8d71873d39c16930e66764ee609ce1752",
	"psytech/revive_channel 0ec363bee04abf0e622c018b49eed400757e671fd679def12eea7e31fb377b30",
	"psytech/revive_getup 661c6b7e5264565a5ed53f8a9c2f89cec20dee81f24008318994d6be862b9fe7",
	"psytech/victory_prism 01a2043b6974de9218a54314626874280267accfdafe151881137184e213c303",
	"archer/walk 4137202a73276524fac66ccf49d8b490f845f4019a7fd5567c0c89b75262d867",
	"archer/hurt bb089193526b789598a3e1638589598b6ec0ff97fba69012343c923578a543a3",
	"archer/dodge 89ddf9c216b5bb9b9097e933f702b04fdf1c2980a6a15efaa037409499875f29",
	"archer/ko dbf8c19b025f0b384187ca352ac8f3499e63038c11b5b909e8f6a8a56fb47606",
	"archer/hit1_bow e1e88bcc97d5d64793372b4b58552f1b2ef9236cbcbac4be17031095e42d6303",
	"archer/hit2_bow 5fc3aff400b9c6ad1e888f13a1dad2f6befa8c563e7e8bbd2e4e302236b540cc",
	"archer/finisher_bow beb2ad716efb06853a1ede6b703e65720ef97b0ba770781c8916bc1ca9cd0103",
	"archer/heavy_charge_bow 2d2778f6d3e2547c8f680936be63283bfc7d90cb688d7cd97d033c20ed6df521",
	"archer/heavy_release_bow 739128eb8200a4413e549c75abe28d9e2418414572d4cca3115142322aaf0a1a",
	"archer/guard_bow 295f93a236a79fddd0565cf3506d0a14df19e8e9fbc303cd73bf03157944f5b6",
	"archer/guard_hit_bow 579a0b83094cebc409edc1cb5a8ed1a55082017c546d4c75514100295e57c42b",
	"archer/cast_bow 94f12360643ca89bb5151da7d243570603031639ed1a9be6f75c7d82af9063f5",
	"archer/downed 606e59dbc5a995e75a0c4ba12d1b5efc8b24c1cfdf7acccb2799297a6587050d",
	"archer/revive_channel 05c5103617dff4cfb3c98dd85572376d89ef658aa951e7eca2b59d8218a42c17",
	"archer/revive_getup 5b080355b476fdd2f34320e81edd59fbfcaae8849971b151f63e654de35dee53",
	"archer/victory_bow 116f7187f884765cf6cd7284c48f7677d54ebb230a411521a6b9ffb97506d9f9",
	"BEHAVIOR 570336c761f77ff50898ef14361c9457efd9140f563cc576e552f31bb32117cb"
]

var failures := 0
var passes := 0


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
	print("=== mp_p11_poses_tests ===")
	_data_tests()
	_file_tests()
	_solo_golden_tests()
	_lazy_tests()
	_fallback_tests()
	SeatC.hold_async = false
	print("MPP11POSES %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FOUT", passes, failures])
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)


# ------------------------------------------------------------------------------------------------- data

func _data_tests() -> void:
	check("VERSION_ONLINE blijft 2 (geen wire-wijziging)", Protocol.VERSION_ONLINE == 2)
	check("SHEET_LIST blijft de 5 hub-sheets", ",".join(Baker.SHEET_LIST) == "walk,attack,hurt,dodge,ko")
	var ok := true
	for sid in NEW_SHEETS:
		ok = ok and Baker.SHEETS.has(sid) and Baker.sheet_size(sid) == Vector2i(288, 192) and Baker.MP_SHEET_LIST.has(sid) and not Baker.SHEET_LIST.has(sid)
	check("4 nieuwe sheets in SHEETS (288x192) en MP_SHEET_LIST, niet in SHEET_LIST", ok)
	var req_ok := true
	for a in NEW_ANIMS:
		req_ok = req_ok and not Look.REQUIRED_ANIMS.has(a) and not Look.OPTIONAL_ANIMS.has(a) and Look.is_lazy_anim(a)
	check("nieuwe anims staan NIET in REQUIRED_ANIMS/OPTIONAL_ANIMS (lazy)", req_ok and Look.REQUIRED_ANIMS.size() == 15)
	var rs_ok := true
	for cls in Look.CLASS_IDS:
		for sheet in Look.required_sheets(cls, true):
			rs_ok = rs_ok and not NEW_SHEETS.has(sheet)
		for sheet in Look.lazy_sheets(cls, true):
			rs_ok = rs_ok and not NEW_SHEETS.has(sheet)
	check("required_sheets/lazy_sheets bevatten geen nieuwe sheet (tellingen 15 per klasse blijven)", rs_ok and Look.required_sheets("warrior").size() == 15 and Look.required_sheets("archer").size() == 15 and Look.required_sheets("mage").size() == 15)
	var ms_ok := true
	var want_ms := {
		"bash": [120, 180, 50, 110, 90, 160], "aimed": [120, 160, 240, 100, 120, 160],
		"evade": [100, 140, 80, 110, 90, 160], "cast_forward": [160, 180, 200, 120, 160, 200],
	}
	for a in NEW_ANIMS:
		var spec: Dictionary = Look.FRAMES[a]
		ms_ok = ms_ok and int(spec["frames"]) == 6 and str(spec["axis"]) == "rows" and int(spec["loop_from"]) == -1 and int(spec["release"]) == 3 \
				and (spec["ms"] as Array) == (want_ms[a] as Array) and Look.expected_sheet_size(a) == Vector2i(288, 192) \
				and Baker.sheet_size(str(Look.ANIM_SHEET[a])) == Look.expected_sheet_size(a)
	check("FRAMES bash/aimed/evade/cast_forward: 6 frames, rows, release 3, ms uit SPEC, sheetmaat 288x192", ms_ok)
	check("cell_rect aimed d2 f3 = (144,96,48,48); f6 bestaat niet", Look.cell_rect("aimed", 2, 3) == Rect2i(144, 96, 48, 48) and Look.cell_rect("aimed", 0, 6) == Rect2i())
	var sheets_ok := (Look.sheet_for("bash", "warrior") == "bash_swing" and Look.sheet_for("bash", "priest") == "bash_swing"
			and Look.sheet_for("aimed", "archer") == "aimed_bow" and Look.sheet_for("evade", "archer") == "evade_bow"
			and Look.sheet_for("cast_forward", "mage") == "cast_forward_caster" and Look.sheet_for("cast_forward", "priest") == "cast_forward_caster"
			and Look.sheet_for("cast_forward", "psytech") == "cast_forward_caster")
	check("sheet_for: bash swing, aimed/evade bow, cast_forward casters", sheets_ok)
	var none_ok := true
	for pair in [["bash", "archer"], ["bash", "mage"], ["bash", "psytech"], ["aimed", "warrior"], ["aimed", "mage"], ["evade", "priest"],
			["cast_forward", "warrior"], ["cast_forward", "archer"], ["bash", "nope"]]:
		var r: Dictionary = Look.resolve(str(pair[0]), pair[1])
		none_ok = none_ok and Look.sheet_for(str(pair[0]), pair[1]) == "" and str(r["sheet"]) == "" and not bool(r["fallback"])
	check("verkeerde klasse of onbekend: geen sheet, geen terugval", none_ok)
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(Baker.LAYERS_PATH))
	var msheets: Dictionary = (manifest as Dictionary).get("sheets", {}) if manifest is Dictionary else {}
	var json_ok := manifest is Dictionary
	for sid in NEW_SHEETS:
		var g: Dictionary = msheets.get(sid, {})
		json_ok = json_ok and int(g.get("w", 0)) == 288 and int(g.get("h", 0)) == 192 and int(g.get("cols", 0)) == 6 and int(g.get("rows", 0)) == 4 and int(g.get("cw", 0)) == 48
	check("paper_doll_layers.json: 4 sheets 288x192, 6x4 cellen van 48", json_ok)
	var ov: Dictionary = (manifest as Dictionary).get("overlays", {}).get("schild", {}).get("sheets", {}) if manifest is Dictionary else {}
	# SPEC §3.3 wil ook overlays.schild.sheets.bash_swing, maar mp_paperdoll_9a_tests:146 eist exact 2 overlay-sheets (bestaande test,
	# onaangeraakt): de overlay-regel wacht op akkoord (zie docs). Het PNG staat wel in de repo.
	check("schild-overlay: json houdt de 2 bestaande sheets (bash_swing-overlay wacht op test-akkoord)", ov.keys().size() == 2 and not ov.has("bash_swing") and FileAccess.file_exists(OVERLAY))
	var hw := FileAccess.get_file_as_string("res://tools/handwerk.txt")
	var in_hw := 0
	for sid in NEW_SHEETS:
		in_hw += hw.count("assets/sprites/paperdoll/%s/" % sid)
	check("tools/handwerk.txt: 108 nieuwe paden (107 lagen + 1 overlay)", in_hw == 107 and hw.contains("assets/sprites/paperdoll/schild_warrior/schild_bash_swing.png"))


# ------------------------------------------------------------------------------------------------- 108 bestanden

func _load_png(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return img


func _file_tests() -> void:
	var total := 0
	var bad := PackedStringArray()
	var layer_files := 0
	for sid in NEW_SHEETS:
		var files := PackedStringArray()
		for f in DirAccess.get_files_at(PD_DIR + sid):
			if f.ends_with(".png"):
				files.append(f)
		check("%s: %d PNG's" % [sid, SHEET_FILES[sid]], files.size() == int(SHEET_FILES[sid]))
		layer_files += files.size()
		for f in files:
			var img := _load_png(PD_DIR + sid + "/" + f)
			total += 1
			var cols := 0
			var rows := 0
			if img != null:
				cols = img.get_width() / 48
				rows = img.get_height() / 48
			if img == null or img.get_width() != 288 or img.get_height() != 192 or cols != int(Look.FRAMES[NEW_ANIMS[NEW_SHEETS.find(sid)]]["frames"]) or rows != 4:
				bad.append(sid + "/" + f)
	var ov := _load_png(OVERLAY)
	total += 1
	if ov == null or ov.get_width() != 288 or ov.get_height() != 192:
		bad.append("schild_bash_swing.png")
	check("alle %d bestanden laden, 288x192 = 6 frames x 4 richtingen (%s)" % [total, ", ".join(bad.slice(0, 5))], total == 108 and bad.is_empty())
	# Elk pad in de json voor de nieuwe sheets wijst naar een bestaand bestand.
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Baker.LAYERS_PATH))
	var refs := 0
	var missing := PackedStringArray()
	for lname in manifest["layers"]:
		for oid in (manifest["layers"][lname]["options"] as Dictionary):
			for sid in NEW_SHEETS:
				var p := str((manifest["layers"][lname]["options"][oid] as Dictionary).get(sid, ""))
				if p == "":
					continue
				refs += 1
				if not FileAccess.file_exists(p):
					missing.append(p)
	check("json-optiepaden voor de 4 nieuwe sheets: %d verwijzingen, alle bestaan (%s)" % [refs, ", ".join(missing.slice(0, 3))], refs == 107 and missing.is_empty())


# ------------------------------------------------------------------------------------------------- solo = base

func _solo_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for look in LOOKS:
		var cls := str(look["class"])
		var req := Look.required_sheets(cls, true)
		Look.bake_all(look, cls)
		Baker.bake_sheets(look, req)
		for sid in req:
			var t: Texture2D = Baker.peek_key(Baker.look_key(look), sid)
			lines.append("%s/%s %s" % [cls, sid, Baker.image_hash(t.get_image())])
	var beh := PackedStringArray()
	for cls in ["warrior", "mage", "priest", "psytech", "archer", "dennis", "noor", "lotte", "kael", "orion", "nope"]:
		for a in OLD_ANIMS:
			var r: Dictionary = Look.resolve(a, cls)
			beh.append("%s|%s|%s|%s|%s|%s" % [cls, a, Look.sheet_for(a, cls), r["anim"], r["sheet"], r["fallback"]])
		beh.append("%s|req|%s|hub|%s|lazy|%s|opt|%s" % [cls, ",".join(Look.required_sheets(cls)), ",".join(Look.hub_sheets(cls)), ",".join(Look.lazy_sheets(cls)), ",".join(Look.required_sheets(cls, true))])
	for a in OLD_ANIMS:
		beh.append("%s|%s|%s|%s" % [a, str(Look.FRAMES.get(a, {})), Look.expected_sheet_size(a), Look.cell_rect(a, 2, 3)])
	beh.append("hubfiles " + ",".join(Baker.SHEET_LIST))
	lines.append("BEHAVIOR " + "\n".join(beh).sha256_text())
	return lines


func _solo_golden_tests() -> void:
	var got := _solo_lines()
	check("solo-golden: %d regels (5 looks x vereiste sheets + gedrag)" % GOLDEN_SOLO.size(), got.size() == GOLDEN_SOLO.size())
	var diff := PackedStringArray()
	for i in mini(got.size(), GOLDEN_SOLO.size()):
		if got[i] != GOLDEN_SOLO[i]:
			diff.append(got[i].get_slice(" ", 0))
	check("solo-golden: gebakken hub- en vereiste sheets + Look-gedrag byte-identiek aan base (%s)" % ", ".join(diff.slice(0, 5)), diff.is_empty() and got.size() == GOLDEN_SOLO.size())
	# Na alle bake_all/bake_sheets-aanroepen hierboven (hub-pad + vereiste sheets) is geen enkele nieuwe sheet gebakken.
	var touched := 0
	for look in LOOKS:
		for sid in NEW_SHEETS:
			if Baker.peek_key(Baker.look_key(look), sid) != null:
				touched += 1
	check("lazy: bake_all/bake_sheets(vereist) bakken GEEN nieuwe sheet (start/hub-pad)", touched == 0)


# ------------------------------------------------------------------------------------------------- lazy-bake

func _seat(look: Dictionary) -> SeatC:
	var seat := SeatC.new()
	seat.configure(0, str(look["class"]), look)
	return seat


func _wait_lazy(seat: SeatC) -> void:
	seat.finish()


func _lazy_tests() -> void:
	SeatC.hold_async = false
	for cls_idx in [4, 1, 0, 2, 3]:
		var look: Dictionary = LOOKS[cls_idx]
		var cls := str(look["class"])
		var seat := _seat(look)
		seat.finish()
		check("%s: set klaar (alleen vereiste sheets), geen lazy-taak bij configure" % cls, seat.ready and seat._lazy_tasks.is_empty())
		for a in NEW_ANIMS:
			var sheet := Look.sheet_for(a, cls)
			if sheet == "":
				continue
			var before := Baker.peek_key(seat.key, sheet)
			var first := seat.tex(a)
			var started: bool = seat._lazy_tasks.has(sheet)
			check("%s/%s: voor eerste gebruik niet gebakken; eerste tex() = null en start 1 taak" % [cls, a], before == null and first == null and started)
			var n_tasks: int = seat._lazy_tasks.size()
			seat.tex(a)
			check("%s/%s: tweede tex() start geen tweede taak" % [cls, a], seat._lazy_tasks.size() == n_tasks)
			_wait_lazy(seat)
			var t := seat.tex(a)
			var img: Image = t.get_image() if t != null else null
			check("%s/%s: na de bake een 288x192-textuur = Baker-cache; effectieve anim = zichzelf" % [cls, a],
					t != null and t == Baker.peek_key(seat.key, sheet) and img != null and img.get_width() == 288 and img.get_height() == 192 and seat.effective_anim(a) == a)
			var filled := 0
			for d in 4:
				for f in 6:
					var rect := Look.cell_rect(a, d, f)
					var cell := img.get_region(rect) if img != null else null
					if cell != null and not cell.is_invisible():
						filled += 1
			check("%s/%s: alle 24 cellen gevuld" % [cls, a], filled == 24)
			check("%s/%s: seat.texs cachet, geen extra taak" % [cls, a], seat.texs.get(a) == t and int(seat._lazy_tasks[sheet]) == -1)
		seat.release()
		SeatC.wait_orphans()
	var wl: Dictionary = LOOKS[1]
	var wt: Texture2D = Baker.peek_key(Baker.look_key(wl), "bash_swing")
	check("warrior bash_swing gebakken met zwaard-bron uit json", wt != null and Baker.layer_source(wl, "wapen", "bash_swing") != "")


func _fallback_tests() -> void:
	# hold_async: geen taak, geen textuur, geen crash.
	SeatC.hold_async = true
	var archer: Dictionary = LOOKS[4].duplicate()
	archer["skin"] = 3   # andere look-sleutel: nog niets gebakken voor de nieuwe sheets
	var seat := SeatC.new()
	seat.configure(1, "archer", archer)
	check("hold_async: tex(aimed) = null, geen taak gestart", seat.tex("aimed") == null and seat._lazy_tasks.is_empty())
	check("hold_async: tex(evade) = null", seat.tex("evade") == null)
	SeatC.hold_async = false
	# Verkeerde klasse: geen sheet, geen taak, geen terugval.
	var wseat := SeatC.new()
	wseat.configure(0, "warrior", LOOKS[1])
	check("warrior: tex(aimed) / tex(evade) / tex(cast_forward) = null zonder taak", wseat.tex("aimed") == null and wseat.tex("evade") == null and wseat.tex("cast_forward") == null and wseat._lazy_tasks.is_empty())
	var aseat := SeatC.new()
	aseat.configure(1, "archer", LOOKS[4])
	check("archer: tex(bash) / tex(cast_forward) = null zonder taak", aseat.tex("bash") == null and aseat.tex("cast_forward") == null and aseat._lazy_tasks.is_empty())
	check("cast_forward voor warrior/archer: geen terugval-anim", str(Look.resolve("cast_forward", "warrior")["sheet"]) == "" and wseat.effective_anim("cast_forward") == "cast_forward")
	# Geen look-sleutel: null.
	var empty := SeatC.new()
	check("seat zonder look: tex(bash) = null, geen taak", empty.tex("bash") == null and empty._lazy_tasks.is_empty())
	# Baker slaat een onbekende sheet over; geen textuur voor een ontbrekende sheet.
	var out := Baker.bake_sheets(LOOKS[4], PackedStringArray(["bash_nope", ""]))
	check("Baker.bake_sheets: onbekende sheet geeft niets terug (geen crash)", out.is_empty())
	check("peek_key van niet-gebakken lazy sheet = null", Baker.peek_key("geen-look", "aimed_bow") == null)
	# Een laag-bestand ontbreekt: _layer_source/ _compose valt niet om voor sheets zonder pad (mage heeft geen bash_swing-wapen).
	check("mage heeft geen bash_swing-wapenbron (sheet_for geeft '')", Baker.layer_source(LOOKS[2], "wapen", "bash_swing") == "" and Look.sheet_for("bash", "mage") == "")
	for s in [seat, wseat, aseat, empty]:
		s.release()
	SeatC.wait_orphans()

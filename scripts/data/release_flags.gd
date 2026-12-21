extends RefCounted
## WM1-releasevlaggen (content-lock-besluiten van Dennis, 24 okt 2026: H1, H2, H3, H11).
## Alles hier is een CUT: de content blijft in de repo en in de tests, alleen de route erheen
## gaat dicht. Terugzetten = de vlag op false (of, voor de relay, een URL instellen).
##
##   hub_cut     H3  Training Hall, Workshop, Exchange en Core: deur blijft dicht (ook op level).
##               H2  hub-nissen codex_nis en sapientia_schot: deur blijft dicht.
##   online_cut  H11 PvP- en Co-op-knop op het titelscherm verborgen zolang er geen relay-URL is.
##   dev-kamers  H1  archief_test en kern_demo: geen route in een release-build (niet-debug).
##
## De vlaggen zijn static var, zodat een testsuite ze kan omzetten en terugzetten.

const HUB_ROOMS_CUT: Array[String] = ["trainingshal", "werkplaats", "handelskamer", "kern"]
const HUB_NICHES_CUT: Array[String] = ["codex_nis", "sapientia_schot"]
const DEV_SCENES: Array[String] = [
	"res://scenes/maps/archief_test.tscn",
	"res://scenes/maps/kern_demo.tscn",
]

## Waar een relay-URL vandaan komt (eerste die gevuld is): ProjectSettings, dan omgevingsvariabele.
const RELAY_SETTING := "sapientia/net/relay_url"
const RELAY_ENV := "SAPIENTIA_RELAY_URL"

static var hub_cut := true
## Co-op-release op coop/easy: online open (WM1 solo-RC op finish/wm1 blijft online_cut true).
static var online_cut := false
## Testhaak: -1 = echt (OS.is_debug_build()), 0 = doen alsof release, 1 = doen alsof debug.
static var debug_build_override := -1
## Testhaak: null = niets, anders vervangt dit de relay-URL uit de instellingen.
static var relay_url_override: Variant = null
## Testhaak voor co-op-only titelmenu (-1 = OS.has_feature("coop_only"), 0/1 = forceer).
static var coop_only_override := -1


static func is_debug_build() -> bool:
	if debug_build_override >= 0:
		return debug_build_override == 1
	return OS.is_debug_build()


## H3: deze hubkamer gaat in WM1 niet open.
static func hub_room_cut(room_id: String) -> bool:
	return hub_cut and HUB_ROOMS_CUT.has(room_id)


## H2: deze hub-nis gaat in WM1 niet open.
static func hub_niche_cut(room_id: String) -> bool:
	return hub_cut and HUB_NICHES_CUT.has(room_id)


## H1: dev-testkamers (archief_test, kern_demo) bestaan alleen in debug-builds als route.
static func dev_scene_blocked(scene_path: String) -> bool:
	return DEV_SCENES.has(scene_path) and not is_debug_build()


## Alleen debug-builds mogen naar een dev-kamer (F4 in map.gd).
static func dev_rooms_allowed() -> bool:
	return is_debug_build()


static func relay_url() -> String:
	if relay_url_override != null:
		return str(relay_url_override).strip_edges()
	var url := ""
	if ProjectSettings.has_setting(RELAY_SETTING):
		url = str(ProjectSettings.get_setting_with_override(RELAY_SETTING)).strip_edges()
	if url == "":
		url = OS.get_environment(RELAY_ENV).strip_edges()
	return url


## H11: PvP- en Co-op-knop zichtbaar? Met online_cut alleen als er een relay-URL is.
static func online_buttons_visible() -> bool:
	if not online_cut:
		return true
	return relay_url() != ""


## Web-export 'Web Co-op': titel toont alleen multiplayer (feature tag coop_only).
## Poppetjes: MP-slots via MpStore (user://mp/characters.json), 3 slots, los van verhaal-saves. LAN houdt OnlineProfile.
const COOP_ONLY_PLAYER_LABEL := "Multiplayer"
static func coop_only_mode() -> bool:
	if coop_only_override >= 0:
		return coop_only_override == 1
	return OS.has_feature("coop_only")


## Speler-tekst op titel/lobby: in co-op-only altijd 'Multiplayer', anders ongewijzigd.
static func coop_lobby_menu_title(online: bool) -> String:
	if coop_only_mode():
		return COOP_ONLY_PLAYER_LABEL
	return "Co-op (LAN / Online)" if online else "Co-op (LAN)"


## Testhaak voor Beta Test, End State en SoM op het titelscherm.
## -1 = standaard, 0 = verborgen, 1 = zichtbaar. Een testsuite zet hem tijdelijk om.
static var test_menu_override := -1


## Standaard uit. Aan tijdens een testsuite (GameState.test_modus), zodat bestaande
## tests de knoppen houden, of in een debug-build met --testmenu.
static func test_menu_buttons_visible() -> bool:
	return test_menu_from(test_menu_override, GameState.test_modus, OS.get_cmdline_user_args(), is_debug_build())


static func test_menu_from(override: int, in_test: bool, args: PackedStringArray, debug: bool) -> bool:
	if override >= 0:
		return override == 1
	if in_test:
		return true
	return args.has("--testmenu") and debug


## Colosseum op WM1. Uit = geen wereldkaart-ingang en geen arena-gedrag.
## Live voor WM1 (akkoord Dennis 25-11). Override is alleen een testhaak
## (-1 = de const, 0 = uit, 1 = aan), zelfde patroon als test_menu_override.
const ARENA_ENABLED := true
static var arena_enabled_override := -1


static func arena_enabled() -> bool:
	if arena_enabled_override >= 0:
		return arena_enabled_override == 1
	return ARENA_ENABLED

extends RefCounted
## Fase 5b-1 (P5b_SPEC §3.1, §4, §5, §6): pure regels voor klasse-skills in MP. Geen arena-afhankelijkheid.
## Eén bron voor tests én SomArena.mp_cast. Alle tijden in integer ticks (60 Hz).
## Waarden komen uit data/mp/klasse_skills.json via MpClassData; hier staan alleen de omrekening en de
## spec-constanten die (nog) niet in de JSON staan. TEMPORARY ASSUMPTION waar zo gelabeld (kalibratie fase 10).

const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpPartyBuilderC := preload("res://scripts/mp/mp_party_builder.gd")

const TICKS_PER_SECOND := 60
## Volle wapenmeter = poort voor technieken (som_data.gd CHARGE_TIME 1,0 s = 60 ticks).
const METER_FULL_TICKS := 60
## TEMPORARY ASSUMPTION (P5b §4, O-4): één spreuk-cooldown van 60 ticks, gedeeld over alle spreuken van de stoel.
const SPELL_CD_TICKS := 60
## SomData.SPELL_RANGE: bereik van single-target-spreuken en doel van "rond doel"-technieken.
const SPELL_RANGE_PX := 160.0
## AI-spreukritme = SomData.ALLY_SPELL_CD 2,5 s.
const AI_SPELL_CD_TICKS := 150
## SomData.ALLY_HEAL_BELOW.
const AI_HEAL_BELOW := 0.4
## SomData.ALLY_DAMAGE_SPELL_CHANCE.
const AI_DAMAGE_SPELL_CHANCE := 0.5
## Evasive Shot: dodge-cooldown blijft gelden (SomData.DODGE_COOLDOWN_TICKS); staat niet in de JSON.
const EVASIVE_DODGE_CD_TICKS := 9
## TEMPORARY ASSUMPTION (P5b §3.3): Overload = KIND_FINISHER met fill_mult 1,5 (= 33).
const OVERLOAD_FILL_MULT := 1.5
## Taunt-duur: JSON uitdaging.duur_ticks 240 = ThreatTable.TAUNT_TICKS.
const TAUNT_TICKS := 240
## TEMPORARY ASSUMPTION tot fase 10 (COMBAT, gebouwd in 5b-1b): O-10-pass "dichtstbijzijnde levende
## stoel met Bulwark" is een cirkel van SomData.CHASE_RANGE tegels (7 × 16 = 112 px). De ×0,7-buff
## heeft geen afstand. som_data.gd wordt niet aangepast; de waarde is hiervan afgeleid.
const BULWARK_RANGE_PX := 112   # SomData.CHASE_RANGE * 16; som_data.gd niet aanraken
## O-5: deze vier "1"-technieken raken strikt één doel. De bestaande drie (vonkstoot, staafstoot,
## scherpschot) houden de cleave van het slagpad (pariteit met solo use_skill).
const STRICT_SINGLE: Array[String] = ["schildstoot", "overbelasting", "pinpijl", "ontwijkschot"]
## Klasse-vertegenwoordiger voor SpellRules.factor (×1,3 licht-heal van de Priest; P5b §5).
const FACTOR_ID := {"priest": "lotte"}
## Klasse-signaturen (D15, klasse_skills.json _signatures) uitgedrukt in de bestaande story-hooks.
## psytech: nieuwe signatuur (stagger ×1,4 keten) is NIET gebouwd in 5b-1 (open punt).
const SIGNATURE_HOOKS := {
	"warrior": ["dennis", "kael"],
	"mage": ["orion"],
	"priest": ["lotte"],
	"archer": ["noor"],
	"psytech": [],
}

## FX-sheets (RPG ART #612, assets/fx/skills/<id>.png): horizontaal, hoogte 48; framebreedte = breedte / fx_frames
## (48 voor alle sheets behalve vonk: 160 px / 5 = 32). Afspraken zoals
## doorgegeven door RPG FORGE: standaard 4 frames, vonk 5; spiegelen (flip_h) op kijkrichting alleen voor
## de vier gerichte technieken hieronder. uitdaging heeft (nog) geen sheet: fx_path("uitdaging") == "".
## Het tekenen/afspelen zelf (FX-puls naar gasten) is 5b-2; dit zijn alleen de metadata.
const FX_FRAME_PX := 48
const FX_FRAMES_DEFAULT := 4
const FX_FRAMES := {"vonk": 5}
const FX_FLIP_H: Array[String] = ["vonkstoot", "schildstoot", "scherpschot", "ontwijkschot"]

const KIND_TECH := "techniek"
const KIND_SPELL := "spreuk"


## seconden → ticks op één plek.
static func ticks(seconds: float) -> int:
	return roundi(seconds * float(TICKS_PER_SECOND))


## Skill-rij uit de klasse-lijst ({} = onbekend voor deze klasse).
static func skill(class_id: String, skill_id: String) -> Dictionary:
	for s in MpClassDataC.skills(class_id):
		if str(s.get("id", "")) == skill_id:
			return s
	return {}


static func class_of(hero: Dictionary) -> String:
	return str(hero.get("mp_class", ""))


## Host-check (P5b §3.2 stap 2): skill staat in hero["skills"] én unlock_lv ≤ hero.level.
static func unlocked(hero: Dictionary, skill_id: String) -> bool:
	var sk := skill(class_of(hero), skill_id)
	if sk.is_empty():
		return false
	var have: Variant = hero.get("skills", [])
	if not (have is Array) or not (have as Array).has(skill_id):
		return false
	return int(sk.get("unlock_lv", 99)) <= int(hero.get("level", 1))


static func kind(sk: Dictionary) -> String:
	return str((sk.get("effect", {}) as Dictionary).get("soort", ""))


static func is_spell(sk: Dictionary) -> bool:
	return kind(sk) == KIND_SPELL


static func effect(sk: Dictionary) -> Dictionary:
	var e: Variant = sk.get("effect", {})
	return e if e is Dictionary else {}


static func target_rule(sk: Dictionary) -> String:
	return str(effect(sk).get("doel", ""))


static func radius(sk: Dictionary) -> float:
	return float(effect(sk).get("radius_px", 0.0))


## MP-kosten (0 voor technieken: die betalen met de meter).
static func mp_cost(sk: Dictionary) -> int:
	var k: Dictionary = sk.get("kosten", {})
	if str(k.get("bron", "")) != "mp":
		return 0
	return int(k.get("waarde", 0))


## Extra cooldown in ticks. Spreuk: cooldown_s (1,0 → 60, TEMPORARY ASSUMPTION, gedeeld). Techniek: cooldown_ticks (0).
static func cooldown_ticks(sk: Dictionary) -> int:
	var k: Dictionary = sk.get("kosten", {})
	if k.has("cooldown_ticks"):
		return int(k["cooldown_ticks"])
	if k.has("cooldown_s"):
		return ticks(float(k["cooldown_s"]))
	return 0


## Spreuk-dict in het formaat van GameData.SPELLS (voor DamageCalc.spell_base); waarden uit de JSON.
static func spell_dict(sk: Dictionary) -> Dictionary:
	var e := effect(sk)
	return {
		"name": str(sk.get("naam", "")),
		"mp": mp_cost(sk),
		"type": str(e.get("type", "")),
		"power": e.get("power", 0),
		"power_per_level": e.get("power_per_level", 0),
		"element": str(e.get("element", "")),
	}


## Rol in kleine letters (tank/heal/control/dps) uit de klasse.
static func role_of_hero(hero: Dictionary) -> String:
	return MpClassDataC.role(class_of(hero)).to_lower()


## Spec-orakel (P5b §5): spell_level(L) = (2·(29 + 44·(L−1)) + 29) / 58. De arena leest de tabel (hero["spell_level"]).
static func spell_level_formula(level: int) -> int:
	var l := clampi(level, 1, MpClassDataC.LEVEL_CAP)
	return (2 * (29 + 44 * (l - 1)) + 29) / 58


## I6-1: delegeert naar fase 6 (MpPartyBuilder.sync_hero). Vult bewust GEEN hero["spells"]
## (dat zou de Ring veranderen; Ring/quick-knop = D-2, 5b-2).
static func sync_hero(hero: Dictionary) -> Array[String]:
	return MpPartyBuilderC.sync_hero(hero)


## Ontgrendelde skill-ids van deze held in klasse-volgorde.
static func unlocked_ids(hero: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for s in MpClassDataC.skills(class_of(hero)):
		var id := str(s.get("id", ""))
		if unlocked(hero, id):
			out.append(id)
	return out


## Signatuur-hook (story-id) actief voor deze klasse?
static func signature_has(class_id: String, story_id: String) -> bool:
	return (SIGNATURE_HOOKS.get(class_id, []) as Array).has(story_id)


## 5b-2 HUD: BESLUIT Dennis 07:37 A2 snelknoppen, 07:38 B1 meter, 08:37 eerste 3 vrijgespeelde
## skills, 09:13 Ring verborgen in MP (zoals doorgegeven door RPG FORGE). Engelse skillnamen: 06:43.
## TEMPORARY ASSUMPTION (niet door Dennis vastgelegd): guest houdt BTN_CAST 3 frames vast (30 Hz);
## de snapshot-FX-puls staat 6 host-ticks; 70 ms per FX-frame. cast_idx = positie 1..5 in de klasse-lijst.
const CAST_IDX_MAX := 5
const CAST_HOLD_FRAMES := 3
const FX_PULSE_TICKS := 6
const FX_MS := 70


static func fx_frames(skill_id: String) -> int:
	return int(FX_FRAMES.get(skill_id, FX_FRAMES_DEFAULT))


static func fx_flip_h(skill_id: String) -> bool:
	return FX_FLIP_H.has(skill_id)


## Spiegelen voor deze skill bij deze kijkrichting (alleen de FX_FLIP_H-set, naar links = gespiegeld).
static func fx_mirror(skill_id: String, facing: Vector2i) -> bool:
	return fx_flip_h(skill_id) and facing.x < 0


## Framebreedte uit de sheetbreedte (vonk 160/5 = 32, de rest 192/4 = 48).
static func fx_frame_w(skill_id: String, sheet_w: int) -> int:
	return sheet_w / maxi(1, fx_frames(skill_id))

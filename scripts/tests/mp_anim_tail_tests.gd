extends Node
## MP-split fase 9c (P9_INTEGRATIE.md §1.5, §3 stap 9c): optionele anim-staart in de snapshot. Runner-only:
##   godot --path . -- --mpanimtailtest
## Meet: round-trip van elk anim-veld (actie + volgnummer, opladen, Bulwark-guard, guard_hit, revive_channel, exacte
## hurt); een oude decoder (de pre-9c unpack_snapshot, runtime gecompileerd uit de huidige tekst zonder het 9c-blok en
## hash-gelijk aan e12896af) negeert de staart met identiek resultaat; lege mp_seats -> [n=0] vóór de staart; host vult
## de staart uit de authoritatieve staat; gast speelt hem af in het 9b-pad; nieuwe gast + oude host = 9b-gedrag;
## bytebudget per snapshot; geen allocaties per frame; solo/LAN ongewijzigd (geen staart, byte-gelijk).
## Bestaande suites en tests.yml worden niet gewijzigd.

const SomArenaC := preload("res://scripts/som/som_arena.gd")
const Session := preload("res://scripts/net/action_coop_session.gd")
const Codec := preload("res://scripts/net/net_codec.gd")
const Protocol := preload("res://scripts/net/net_protocol.gd")
const RelayPeerC := preload("res://scripts/net/relay_peer.gd")
const MpClassDataC := preload("res://scripts/mp/mp_class_data.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")
const MpSessionC := preload("res://scripts/mp/mp_session.gd")
const BuilderC := preload("res://scripts/mp/mp_party_builder.gd")
const SomData := preload("res://scripts/data/som_data.gd")
const SomFx := preload("res://scripts/som/som_fx.gd")
const SomChainData := preload("res://scripts/data/som_chain_data.gd")
const SomSignatureData := preload("res://scripts/data/som_signature_data.gd")
const SomSignatureC := preload("res://scripts/som/som_signature.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const Look := preload("res://scripts/mp/mp_paperdoll_look.gd")
const Seat := preload("res://scripts/mp/mp_paperdoll_seat.gd")
const MapSprite := preload("res://scripts/map_sprite.gd")

const DIRS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const DIR_NAMES: Array[String] = ["omlaag", "links", "rechts", "omhoog"]
const CLASSES: Array[String] = ["warrior", "mage", "priest", "psytech", "archer"]
const KIND_ANIM := {1: "hit1", 2: "hit2", 3: "finisher", 4: "heavy_release", 5: "dodge"}
const CODEC_PATH := "res://scripts/net/net_codec.gd"
## sha256 van de functietekst op e12896af (9b-head). unpack_snapshot: huidige tekst zonder het 9c-blok moet gelijk zijn.
const GOLDEN_OLD := {
	"unpack_snapshot": "4e0f8d5de04441f686f4bde9dd1f9eef6b0d0aeeeb9d2f1b520ac3f62d49dfee",
	"_unpack_player": "fefe8c7341b3f7246e46fee9047e16b2c7a55eacc8ce256b138a6e06cb00f28c",
	"_pack_snapshot_version": "01126bc57d54ce9b04bfaac4b56ba22086c1353a46db988c15bca1c2f750e197",
	"_pack_player": "bf4946718a075b01a31a5f073b4a994ea986427e61253def9c8bae04f61fd60d",
}

var failures := 0
var passes := 0
var _old_codec: GDScript = null


class _Room:
	extends "res://scripts/tests/perfect_dodge_mock_room.gd"
	var active := true

	func monsters_active() -> bool:
		return active


class _Body:
	extends CharacterBody2D
	var facing := Vector2i.DOWN
	var analog_speed := 0.0
	var sprite: Sprite2D

	func _init() -> void:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)

	func set_analog(_fn: Callable, _speed: float) -> void:
		pass

	func zet_sheet(tex: Texture2D, _maat := Vector2i.ZERO) -> void:
		sprite.texture = tex
		MapSprite.pas_toe(sprite)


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
	print("=== mp_anim_tail_tests ===")
	Settings.set_value("battle_style", Settings.BATTLE_STYLE_ACTION)
	SomSignatureData.force_active = true
	Seat.hold_async = true
	_codec_field_tests()
	_codec_old_decoder_tests()
	_codec_empty_seats_tests()
	_codec_budget_tests()
	for cls in CLASSES:
		_host_fill_tests(cls)
	_host_loop_tests()
	for cls in CLASSES:
		_guest_tail_tests(cls)
	for cls in CLASSES:
		_skill_act_tests(cls)
	_wire_roundtrip_tests()
	_old_host_tests()
	_alloc_tests()
	_bodyless_guard_tests()
	_solo_tests()
	Seat.hold_async = false
	if GameState.in_mp():
		GameState.exit_mp()
	SomSignatureData.force_active = null
	print("MPANIMTAIL %d PASS, %d FAIL" % [passes, failures])
	print("RESULT %s (%d goed, %d fouten)" % ["OK" if failures == 0 else "FAIL", passes, failures])
	get_tree().quit(1 if failures else 0)


# ------------------------------------------------------------------------------------------------- hulp


func _players(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"slot": i, "x": 100 + i * 10, "y": 80 - i, "face": i % 4, "frame": (i * 3) % 16, "hp": 120 - i,
				"mp": 40 + i, "flags": (i & 1) * Protocol.FLAG_DOWN | (90 << 8)})
	return out


func _enemies(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"idx": i, "x": 50 + i * 7, "y": 60 + i * 3, "hp": 300 - i, "pose": 0, "target_slot": i % 4})
	return out


func _zones(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"x": 10 * i, "y": 20, "r": 16, "ticks": 30, "kind": 1})
	return out


func _mp_rows(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"slot": i, "meter": 10 + i, "spell_cd": 3 * i})
	return out


func _anim_row(slot: int, kind: int, seq: int, charge := 0, guard := false, channel := false, hurt_seq := 0, guard_hit := false) -> Dictionary:
	return {"slot": slot, "kind": kind, "seq": seq, "charge": charge, "guard": guard, "channel": channel,
			"hurt_seq": hurt_seq, "guard_hit": guard_hit}


## Zoals de gast hem krijgt: door de codec (pack -> unpack).
func _wire_row(slot: int, kind: int, seq: int, charge := 0, guard := false, channel := false, hurt_seq := 0, guard_hit := false) -> Dictionary:
	var b := Codec.pack_anim_bytes(_anim_row(slot, kind, seq, charge, guard, channel, hurt_seq, guard_hit))
	return Codec.unpack_anim_bytes(slot, b.x, b.y)


func _func_text(src: String, fname: String) -> String:
	var lines := src.split("\n")
	for i in lines.size():
		var l := lines[i]
		if l.begins_with("func %s(" % fname) or l.begins_with("static func %s(" % fname):
			var out := PackedStringArray([l])
			for j in range(i + 1, lines.size()):
				var m := lines[j]
				if m == "" or m.begins_with("\t"):
					out.append(m)
				else:
					break
			while out.size() > 0 and out[out.size() - 1] == "":
				out.remove_at(out.size() - 1)
			return "\n".join(out)
	return ""


## Huidige functietekst zonder het 9c-blok (van "# MP fase 9c:" t/m 'out["anim_seats"] = anim_seats').
func _strip_9c(text: String) -> String:
	var out := PackedStringArray()
	var skip := false
	for l in text.split("\n"):
		if l.contains("# MP fase 9c:"):
			skip = true
		if not skip:
			out.append(l)
		if skip and l.contains("out[\"anim_seats\"] = anim_seats"):
			skip = false
	return "\n".join(out)


## De pre-9c decoder: unpack_snapshot zonder het 9c-blok, runtime gecompileerd (extends net_codec voor de helpers).
func _old_decoder() -> GDScript:
	if _old_codec != null:
		return _old_codec
	var body := _strip_9c(_func_text(FileAccess.get_file_as_string(CODEC_PATH), "unpack_snapshot"))
	var gs := GDScript.new()
	gs.source_code = "extends \"%s\"\n\n\n%s\n" % [CODEC_PATH, body.replace("static func unpack_snapshot(", "static func old_unpack_snapshot(")]
	if gs.reload() != OK:
		return null
	_old_codec = gs
	return gs


func _old_unpack(raw: PackedByteArray) -> Dictionary:
	var gs := _old_decoder()
	if gs == null:
		return {"error": true}
	return gs.call("old_unpack_snapshot", raw)


func _without_anim(d: Dictionary) -> Dictionary:
	var c := d.duplicate(true)
	c.erase("anim_seats")
	return c


# ------------------------------------------------------------------------------------------------- codec


func _codec_field_tests() -> void:
	check("versie: VERSION_ONLINE blijft 2", Protocol.VERSION_ONLINE == 2)
	check("versie: SNAPSHOT_CODEC_VERSION blijft 2", Protocol.SNAPSHOT_CODEC_VERSION == 2 and Codec.CODEC_VERSION == 2)
	check("versie: MP_SEAT_WIRE_BYTES / PLAYER_SIZE ongewijzigd (3 / 11)", Codec.MP_SEAT_WIRE_BYTES == 3 and Codec.PLAYER_SIZE == 11)
	# elk veld afzonderlijk, alle waarden
	var bad := 0
	var n := 0
	for kind in range(0, Codec.ANIM_ACT_MAX + 1):
		for seq in 16:
			var r := Codec.unpack_anim_bytes(2, Codec.pack_anim_bytes(_anim_row(2, kind, seq)).x, 0)
			n += 1
			if int(r["kind"]) != kind or int(r["seq"]) != seq:
				bad += 1
	check("round-trip: actie-soort 0..%d x volgnummer 0..15 (%d combinaties, %d fout)" % [Codec.ANIM_ACT_MAX, n, bad], bad == 0)
	bad = 0
	n = 0
	for charge in 4:
		for g in 2:
			for ch in 2:
				for hs in 8:
					for gh in 2:
						var want := _anim_row(1, Codec.ANIM_ACT_HIT2, 9, charge, g == 1, ch == 1, hs, gh == 1)
						var b := Codec.pack_anim_bytes(want)
						var r := Codec.unpack_anim_bytes(1, b.x, b.y)
						n += 1
						if int(r["charge"]) != charge or bool(r["guard"]) != (g == 1) or bool(r["channel"]) != (ch == 1) \
								or int(r["hurt_seq"]) != hs or bool(r["guard_hit"]) != (gh == 1) or int(r["kind"]) != 2 or int(r["seq"]) != 9:
							bad += 1
	check("round-trip: opladen x guard x channel x hurt-volgnummer x guard_hit (%d combinaties, %d fout)" % [n, bad], bad == 0)
	check("bits: act = soort | seq<<4", Codec.pack_anim_bytes(_anim_row(0, 3, 5)).x == (3 | (5 << 4)))
	check("bits: st = charge | guard 4 | channel 8 | hurt<<4 | guard_hit 128",
			Codec.pack_anim_bytes(_anim_row(0, 0, 0, 2, true, true, 5, true)).y == (2 | 4 | 8 | (5 << 4) | 128))
	check("volgnummers lopen rond (seq 17 -> 1, hurt 9 -> 1)", Codec.pack_anim_bytes(_anim_row(0, 1, 17, 0, false, false, 9)) == Vector2i(1 | (1 << 4), 1 << 4))
	check("onbekende soort (11..15) leest als geen actie", int(Codec.unpack_anim_bytes(0, 0x3B, 0)["kind"]) == Codec.ANIM_ACT_NONE
			and int(Codec.unpack_anim_bytes(0, 0x0F, 0)["kind"]) == Codec.ANIM_ACT_NONE)
	check("ongeldige soort bij pack -> geen actie", Codec.pack_anim_bytes(_anim_row(0, 12, 0)).x & 0x0F == 0
			and Codec.pack_anim_bytes(_anim_row(0, Codec.ANIM_ACT_MAX + 1, 0)).x & 0x0F == 0)
	var skill_map_ok := Codec.ANIM_ACT_MAX == 10 and Codec.anim_kind_for_skill(0) == Codec.ANIM_ACT_NONE and Codec.anim_kind_for_skill(6) == Codec.ANIM_ACT_NONE
	for idx in range(1, 6):
		skill_map_ok = skill_map_ok and Codec.anim_kind_for_skill(idx) == 5 + idx and Codec.anim_skill_idx(5 + idx) == idx
	for k in range(0, 6):
		skill_map_ok = skill_map_ok and Codec.anim_skill_idx(k) == 0
	check("skill-act: soort 6..10 = skillpositie 1..5 (0 extra bytes), 0/6+ en slag-soorten = geen skill", skill_map_ok)
	check("charge geklemd op 0..3", Codec.pack_anim_bytes(_anim_row(0, 0, 0, 9)).y & 3 == 3)
	# volledige snapshot met staart (expliciete parameter én de host-route via mp_seats-rij "anim")
	var anim := [_anim_row(0, 1, 3, 0, false, false, 2), _anim_row(1, 4, 15, 3, true, false, 7, true),
			_anim_row(2, 5, 0, 1, false, true, 0), _anim_row(3, 0, 8, 0, true, true, 4)]
	var raw := Codec.pack_snapshot(77, _players(4), _enemies(3), _zones(2), [], _mp_rows(4), anim)
	var d := Codec.unpack_snapshot(raw)
	var rows: Array = d.get("anim_seats", [])
	var ok := rows.size() == 4
	for i in mini(rows.size(), 4):
		var w: Dictionary = anim[i]
		var g: Dictionary = rows[i]
		for k in ["slot", "kind", "seq", "charge", "guard", "channel", "hurt_seq", "guard_hit"]:
			if g.get(k) != w.get(k):
				ok = false
				print("  verschil stoel %d %s: %s != %s" % [i, k, str(g.get(k)), str(w.get(k))])
	check("snapshot: 4 anim-rijen komen exact terug", ok)
	check("snapshot: mp_seats ongewijzigd ernaast", d.get("mp_seats", []) == [{"slot": 0, "meter": 10, "spell_cd": 0}, {"slot": 1, "meter": 11, "spell_cd": 3},
			{"slot": 2, "meter": 12, "spell_cd": 6}, {"slot": 3, "meter": 13, "spell_cd": 9}])
	var mp_with := _mp_rows(4)
	for i in 4:
		var a: Dictionary = (anim[i] as Dictionary).duplicate()
		a.erase("slot")
		mp_with[i]["anim"] = a
	var raw2 := Codec.pack_snapshot(77, _players(4), _enemies(3), _zones(2), [], mp_with)
	check("host-route: anim op de mp_seats-rij geeft dezelfde bytes", raw2 == raw)
	check("host-route: Codec.anim_rows_of laat de mp_seats-rij heel", not mp_with[0].has("slot") or mp_with[0]["anim"].has("slot") == false)
	var raw_plain := Codec.pack_snapshot(77, _players(4), _enemies(3), _zones(2), [], _mp_rows(4))
	check("zonder anim: pre-9c bytes (geen staart)", raw_plain.size() == raw.size() - (1 + 4 * Codec.ANIM_WIRE_BYTES)
			and raw.slice(0, raw_plain.size()) == raw_plain and not Codec.unpack_snapshot(raw_plain).has("anim_seats"))
	# afgekapte staart: alles-of-niets (geen half beeld); de rest van de snapshot blijft intact
	var cut := raw.slice(0, raw.size() - 2)
	var dc := Codec.unpack_snapshot(cut)
	check("afgekapt (-2 bytes): geen anim_seats-sleutel (alles-of-niets), rest intact", not dc.has("anim_seats") and dc.get("players") == d.get("players")
			and dc.get("mp_seats") == d.get("mp_seats"))
	var short_ok := true
	for cut_n in range(1, 1 + 4 * Codec.ANIM_WIRE_BYTES):
		var dd := Codec.unpack_snapshot(raw.slice(0, raw.size() - cut_n))
		short_ok = short_ok and not dd.has("anim_seats") and dd.get("mp_seats") == d.get("mp_seats")
	check("afgekapt met 1..%d bytes: nooit een anim_seats die korter is dan n" % (4 * Codec.ANIM_WIRE_BYTES), short_ok)
	var n_only := raw.slice(0, raw_plain.size() + 1)
	check("alleen de n-byte (n = 4, geen records): geen anim_seats", not Codec.unpack_snapshot(n_only).has("anim_seats"))
	var trail := raw.duplicate()
	trail.append_array(PackedByteArray([9, 9, 9]))
	check("volledige staart + extra bytes erachter (latere uitbreiding): anim_seats volledig", (Codec.unpack_snapshot(trail).get("anim_seats", []) as Array).size() == 4)
	var bad_n := raw_plain.duplicate()
	bad_n.append_array(PackedByteArray([5, 0, 1, 0, 1, 1, 0, 2, 1, 0, 3, 1, 0, 0, 0, 0]))
	check("n > MAX_PLAYERS (5): ongeldig, geen anim_seats", not Codec.unpack_snapshot(bad_n).has("anim_seats"))
	# ongeldige slot: rij overslaan (pack klemt/zendt nooit zo'n rij; decoder is robuust tegen een kapotte host)
	var bad_slot := raw_plain.duplicate()
	bad_slot.append_array(PackedByteArray([3, 0, 1 | (1 << 4), 0, 7, 2 | (2 << 4), 0, 255, 3, 0]))
	var ds := Codec.unpack_snapshot(bad_slot)
	var slots: Array = []
	for r in ds.get("anim_seats", []):
		slots.append(int(r["slot"]))
	check("decoder: slot 7 en 255 overgeslagen, slot 0 behouden (%s)" % str(slots), ds.has("anim_seats") and slots == [0])
	var pk := Codec.pack_snapshot(1, [], [], [], [], [], [_anim_row(9, 1, 1), _anim_row(-3, 1, 1), _anim_row(2, 1, 1)])
	var pks: Array = []
	for r in Codec.unpack_snapshot(pk).get("anim_seats", []):
		pks.append(int(r["slot"]))
	check("pack: ongeldige slots niet verzonden (%s)" % str(pks), pks == [2])
	var cut_mp := raw_plain.slice(0, raw_plain.size() - 1)
	check("afgekapt mp_seats-blok: geen anim-staart gelezen", not Codec.unpack_snapshot(cut_mp).has("anim_seats"))


func _codec_old_decoder_tests() -> void:
	var src := FileAccess.get_file_as_string(CODEC_PATH)
	for f in GOLDEN_OLD.keys():
		var got := _strip_9c(_func_text(src, f)).sha256_text()
		check("oude decoder: %s zonder 9c-blok = e12896af (sha256)" % f, got == str(GOLDEN_OLD[f]))
	check("oude decoder: runtime gecompileerd", _old_decoder() != null)
	var cases := [
		["4 stoelen + 8 vijanden + zones/roots", _players(4), _enemies(8), _zones(6), [{"slot": 1, "ticks": 20, "kind": 2}], _mp_rows(4)],
		["2 stoelen, geen vijanden", _players(2), [], [], [], _mp_rows(2)],
		["mp_seats leeg (n = 0)", _players(3), _enemies(2), [], [], []],
	]
	for c in cases:
		var anim := [_anim_row(0, 2, 6, 2, true, false, 3, true), _anim_row(1, 5, 1, 0, false, true, 1)]
		var with_tail := Codec.pack_snapshot(901, c[1], c[2], c[3], c[4], c[5], anim)
		var without := Codec.pack_snapshot(901, c[1], c[2], c[3], c[4], c[5])
		var old_with := _old_unpack(with_tail)
		var old_without := _old_unpack(without)
		var new_with := Codec.unpack_snapshot(with_tail)
		if (c[5] as Array).is_empty():
			# n = 0-blok: de oude decoder ziet een lege mp_seats-lijst (de enige lezer, apply_coop_snapshot, doet
			# snap.get("mp_seats", []): leeg == ontbrekend). Verder identiek.
			var ow := old_with.duplicate(true)
			check("oude decoder (%s): alleen mp_seats = [] extra" % c[0], ow.get("mp_seats", null) == [] and not old_without.has("mp_seats"))
			ow.erase("mp_seats")
			check("oude decoder (%s): met staart == zonder staart (rest)" % c[0], ow == old_without and not ow.is_empty())
		else:
			check("oude decoder (%s): met staart == zonder staart" % c[0], old_with == old_without and not old_with.is_empty())
		check("oude decoder (%s): == nieuwe decoder zonder anim_seats" % c[0], old_with == _without_anim(new_with))
		check("oude decoder (%s): kent geen anim_seats" % c[0], not old_with.has("anim_seats") and new_with.has("anim_seats"))
		if (c[5] as Array).is_empty():
			check("oude decoder (%s): leest n = 0 als lege mp_seats" % c[0], old_with.get("mp_seats", null) == [])
		else:
			check("oude decoder (%s): mp_seats gelijk" % c[0], old_with.get("mp_seats") == new_with.get("mp_seats"))
	# solo/LAN-snapshot (geen MP-stoelen, geen staart): oud en nieuw identiek
	var solo := Codec.pack_snapshot(5, _players(2), _enemies(4), _zones(1), [])
	check("solo-snapshot: oude == nieuwe decoder, geen mp_seats/anim_seats", _old_unpack(solo) == Codec.unpack_snapshot(solo)
			and not Codec.unpack_snapshot(solo).has("mp_seats"))


func _codec_empty_seats_tests() -> void:
	var anim := [_anim_row(0, 1, 1, 0, false, false, 1)]
	var base := Codec.pack_snapshot(3, _players(1), [], [], [])
	var raw := Codec.pack_snapshot(3, _players(1), [], [], [], [], anim)
	check("lege mp_seats: eerst [n=0], dan de staart", raw.size() == base.size() + 1 + 1 + Codec.ANIM_WIRE_BYTES
			and raw.slice(0, base.size()) == base and int(raw[base.size()]) == 0 and int(raw[base.size() + 1]) == 1)
	var d := Codec.unpack_snapshot(raw)
	check("lege mp_seats: nieuwe decoder -> mp_seats [] + 1 anim-rij", d.get("mp_seats", null) == [] and (d.get("anim_seats", []) as Array).size() == 1
			and int(d["anim_seats"][0]["kind"]) == 1)
	check("lege mp_seats + lege staart: geen extra byte (solo/LAN)", Codec.pack_snapshot(3, _players(1), [], [], [], [], []) == base)
	var only_mp := Codec.pack_snapshot(3, _players(1), [], [], [], _mp_rows(1))
	check("mp_seats zonder anim: exact het 5b-2-blok, geen staart", only_mp.size() == base.size() + 1 + 3 and not Codec.unpack_snapshot(only_mp).has("anim_seats"))
	var zero := Codec.pack_snapshot(3, _players(1), [], [], [], _mp_rows(1), [])
	check("anim-staart met n = 0 bestaat niet (lege lijst = geen staart)", zero == only_mp)


func _codec_budget_tests() -> void:
	var anim: Array = []
	for i in 4:
		anim.append(_anim_row(i, 3, 15, 3, true, true, 7, true))
	var roots: Array = []
	for i in 4:
		roots.append({"slot": i, "ticks": 30, "kind": 1})
	var full_plain := Codec.pack_snapshot(65535, _players(4), _enemies(8), _zones(6), roots, _mp_rows(4))
	var full := Codec.pack_snapshot(65535, _players(4), _enemies(8), _zones(6), roots, _mp_rows(4), anim)
	var tail := full.size() - full_plain.size()
	check("budget: staart bij 4 stoelen = %d bytes (= 1 + 4 x %d = SNAPSHOT_ANIM_TAIL_MAX_BYTES %d)" % [tail, Codec.ANIM_WIRE_BYTES, Protocol.SNAPSHOT_ANIM_TAIL_MAX_BYTES],
			tail == 13 and tail == Protocol.SNAPSHOT_ANIM_TAIL_MAX_BYTES)
	check("budget: volle snapshot %d bytes (was %d) < relay-payload %d en < MAX_PACKET_BYTES %d" % [full.size(), full_plain.size(),
			RelayPeerC.MAX_PAYLOAD_BYTES, Protocol.MAX_PACKET_BYTES], full.size() < RelayPeerC.MAX_PAYLOAD_BYTES and full.size() < Protocol.MAX_PACKET_BYTES)
	var bps := tail * Protocol.SNAPSHOT_HZ
	check("budget: staart kost %d B/s per gast op %d Hz (<= 300)" % [bps, Protocol.SNAPSHOT_HZ], bps <= 300)
	check("budget: meer dan 4 rijen wordt geklemd op MAX_PLAYERS", Codec.pack_snapshot(1, [], [], [], [], [], anim + anim).size()
			== Codec.pack_snapshot(1, [], [], [], [], [], anim).size())
	check("budget: snapshot_payload_bytes() standaard (solo/LAN, 218 B waar bestaande tests op staan) ongewijzigd", Protocol.snapshot_payload_bytes() == 5 + 44 + 168 + 1)
	var with_tails := Protocol.snapshot_payload_bytes(Protocol.SNAPSHOT_CODEC_VERSION, true)
	check("budget: snapshot_payload_bytes(mp_tails) = %d = 218 + mp_seats 13 + anim-staart 13" % with_tails,
			with_tails == 218 + Protocol.SNAPSHOT_MP_SEATS_MAX_BYTES + Protocol.SNAPSHOT_ANIM_TAIL_MAX_BYTES and with_tails == 244
			and Protocol.SNAPSHOT_MP_TAILS_MAX_BYTES == 26)
	# elke MP-snapshot (vol: 4 stoelen, 8 vijanden, alle skill-acts) valt binnen de schatting mét staart
	var skill_anim: Array = []
	for i in 4:
		skill_anim.append(_anim_row(i, Codec.ANIM_ACT_SKILL_5, 15, 3, true, true, 7, true))
	var skill_full := Codec.pack_snapshot(901, _players(4), _enemies(8), [], [], _mp_rows(4), skill_anim)
	var skill_tail := skill_full.size() - Codec.pack_snapshot(901, _players(4), _enemies(8), [], [], _mp_rows(4)).size()
	check("budget: 4 skill-acts kosten %d bytes (= max %d, geen extra byte voor de skill)" % [skill_tail, Protocol.SNAPSHOT_ANIM_TAIL_MAX_BYTES],
			skill_tail == Protocol.SNAPSHOT_ANIM_TAIL_MAX_BYTES and skill_full.size() <= with_tails + 1 + 7 * 4)
	check("budget: uplink met MP-staarten %d B/s" % Protocol.host_uplink_bytes_per_sec(true),
			Protocol.host_uplink_bytes_per_sec(true) == (244 + Protocol.UDP_OVERHEAD_BYTES) * Protocol.SNAPSHOT_HZ * Protocol.MAX_REMOTE
			and Protocol.host_uplink_bytes_per_sec() == 15960 and Protocol.host_uplink_bytes_per_sec(true) < 16 * 1024 + 2048)


# ------------------------------------------------------------------------------------------------- opbouw arena


func _blob(cls: String, variant := 0) -> PackedByteArray:
	var look: Dictionary = Look.default_look(cls).duplicate()
	look["class"] = cls
	look["hair_color"] = (int(look["hair_color"]) + variant) % 6
	return AvatarBlob.encode(look)


## Stoel 0 lokaal, stoel 1 remote (remote_cls, look-blob), stoel 2 AI (priest).
func _boot(host: bool, local_cls: String, remote_cls: String, mp := true) -> Dictionary:
	if GameState.in_mp():
		GameState.exit_mp()
	var classes := [local_cls, remote_cls, "priest"]
	if mp:
		var s: MpSession = MpSessionC.new()
		for i in 3:
			var h := BuilderC.build_hero(i, classes[i], "P%d" % i, {"lv": 20, "eq": MpClassDataC.starter_gear(classes[i])})
			s.set_seat_hero(i, h, i == 0)
		GameState.enter_mp(s, true)
	var room := _Room.new()
	room.name = "TailRoom"
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	player.position = Vector2(64, 80)
	room.add_child(player)
	var arena: SomArena = SomArenaC.new()
	arena.room = room
	arena.player = player
	add_child(arena)
	arena.set_process(false)
	arena.seed_rng(20261204)
	var sess := Session.new()
	sess.is_host = host
	add_child(sess)
	sess.set_process(false)
	var roster: Array = []
	for i in 2:
		roster.append({"slot": i, "uid": "u%d" % i, "hero_id": AvatarBlob.base_hero(classes[i]),
				"character_id": AvatarBlob.base_hero(classes[i]), "class": classes[i],
				"look": _blob(classes[i]), "controller": "local" if i == 0 else "remote",
				"room_code": "KAMER", "x": 64 + 24 * i, "y": 80})
	roster.append({"slot": 2, "hero_id": AvatarBlob.base_hero("priest"), "controller": "ai", "room_code": "KAMER", "x": 40, "y": 80})
	arena.setup_coop(sess, roster, 0)
	var av: Node2D = arena._coop_body(1)
	if av != null:
		av.position = Vector2(200, 200)
	return {"arena": arena, "session": sess, "room": room, "player": player}


func _drop(pack: Dictionary) -> void:
	for k in ["session", "arena", "room"]:
		var n: Node = pack.get(k, null)
		if n != null and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	if GameState.in_mp():
		GameState.exit_mp()


func _bake_all(arena: SomArena) -> void:
	for slot in arena._pd_seats:
		(arena._pd_seats[slot] as Seat).force_bake()
	arena._pd_tick()


func _clear_poses(n: Node) -> void:
	for c in n.get_children():
		if c is SomFx.Anim or c.name == "SomKO":
			if c is SomFx.Anim:
				(c as SomFx.Anim).finish_now()
			n.remove_child(c)
			c.free()


func _anim(n: Node, nm: String) -> Sprite2D:
	return n.get_node_or_null(nm) as Sprite2D


func _tail_of(arena: SomArena, slot: int, tick := 1) -> Dictionary:
	var d := Codec.unpack_snapshot(arena.coop_encode_snapshot(tick))
	for r in d.get("anim_seats", []):
		if int(r["slot"]) == slot:
			return r
	return {}


# ------------------------------------------------------------------------------------------------- host vult de staart


func _host_fill_tests(cls: String) -> void:
	var pack := _boot(true, "mage" if cls == "warrior" else "warrior", cls)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	var tag := "host/%s" % cls
	if av == null or av.pd == null:
		check("%s: opbouw" % tag, false)
		_drop(pack)
		return
	_bake_all(arena)
	var hid := str(arena._coop_slots[1])
	var d0 := Codec.unpack_snapshot(arena.coop_encode_snapshot(1))
	var rows: Array = d0.get("anim_seats", [])
	check("%s: snapshot draagt een anim-staart, één rij per stoel (%d)" % [tag, rows.size()], rows.size() == arena._coop_slots.size()
			and (d0.get("mp_seats", []) as Array).size() == rows.size())
	var r0 := _tail_of(arena, 1)
	check("%s: rust: geen actie, geen opladen/guard/channel" % tag, int(r0.get("kind", -1)) == 0 and int(r0.get("charge", -1)) == 0
			and not bool(r0.get("guard", true)) and not bool(r0.get("channel", true)))
	var seq := int(r0.get("seq", 0))
	var steps := [[SomChainData.STEP_HIT1, 0, Codec.ANIM_ACT_HIT1], [SomChainData.STEP_HIT2, 0, Codec.ANIM_ACT_HIT2],
			[SomChainData.STEP_FINISHER, 0, Codec.ANIM_ACT_FINISHER], [-1, 2, Codec.ANIM_ACT_HEAVY_RELEASE]]
	for st in steps:
		_clear_poses(av)
		arena._swing(hid, av, 1.0, int(st[0]), int(st[1]))
		var r := _tail_of(arena, 1)
		seq = (seq + 1) % 16
		check("%s: %s -> soort %d, volgnummer %d" % [tag, KIND_ANIM[int(st[2])], int(st[2]), seq], int(r.get("kind", -1)) == int(st[2]) and int(r.get("seq", -1)) == seq)
	_clear_poses(av)
	arena._swing(hid, av, 1.0, SomChainData.STEP_HIT1)
	_clear_poses(av)
	arena._swing(hid, av, 1.0, SomChainData.STEP_HIT1)
	seq = (seq + 2) % 16
	check("%s: twee keer hit1 -> zelfde soort, volgnummer +2 (gast ziet beide)" % tag, int(_tail_of(arena, 1).get("seq", -1)) == seq)
	_clear_poses(av)
	arena._dodge(hid)
	seq = (seq + 1) % 16
	var rd := _tail_of(arena, 1)
	check("%s: dodge -> soort 5" % tag, int(rd.get("kind", -1)) == Codec.ANIM_ACT_DODGE and int(rd.get("seq", -1)) == seq)
	_clear_poses(av)
	# opladen: niveau 0..2 uit heavy_hold
	arena.heavy_hold[hid] = 50
	arena.heavy_tick(hid, true, av, 1.0)
	var lv := arena.heavy_level(hid)
	var rc := _tail_of(arena, 1)
	check("%s: opladen -> charge = 1 + niveau (%d)" % [tag, lv], arena.heavy_charging(hid) and int(rc.get("charge", -1)) == 1 + lv)
	arena.heavy_hold[hid] = 9999
	arena.heavy_tick(hid, true, av, 1.0)
	check("%s: maximaal opladen -> charge 3" % tag, int(_tail_of(arena, 1).get("charge", -1)) == 1 + arena.heavy_level(hid) and arena.heavy_level(hid) == 2)
	arena.heavy_cancel(hid)
	check("%s: na heavy_cancel charge 0" % tag, int(_tail_of(arena, 1).get("charge", -1)) == 0)
	# exacte hurt + guard_hit (Bulwark)
	var h := arena.member(hid)
	h["hp"] = 9999
	h["max_hp"] = 9999
	var hs := int(_tail_of(arena, 1).get("hurt_seq", 0))
	arena.iframes.erase(hid)
	arena.hit_member(hid, 5)
	var rh := _tail_of(arena, 1)
	check("%s: treffer -> hurt-volgnummer +1, geen guard_hit" % tag, int(rh.get("hurt_seq", -1)) == (hs + 1) % 8 and not bool(rh.get("guard_hit", true)))
	_clear_poses(av)
	arena._mp_st(1)["bulwark"] = 100
	arena.iframes.erase(hid)
	arena.hit_member(hid, 5)
	var rg := _tail_of(arena, 1)
	check("%s: Bulwark -> guard-bit + treffer als guard_hit" % tag, bool(rg.get("guard", false)) and bool(rg.get("guard_hit", false))
			and int(rg.get("hurt_seq", -1)) == (hs + 2) % 8)
	arena._mp_st(1)["bulwark"] = 0
	check("%s: Bulwark voorbij -> guard-bit uit" % tag, not bool(_tail_of(arena, 1).get("guard", true)))
	_clear_poses(av)
	# revive_channel: zelfde regel als FLAG_CHANNEL (channel_ticks > 0, niet zelf liggend)
	arena._coop_sync_down_rows()
	var row: Dictionary = arena._coop_down[1]
	row["channel_ticks"] = 12
	row["channel_target"] = 2
	check("%s: kanaliseren -> channel-bit" % tag, bool(_tail_of(arena, 1).get("channel", false)))
	row["channel_ticks"] = 0
	row["channel_target"] = -1
	check("%s: kanaal weg -> channel-bit uit" % tag, not bool(_tail_of(arena, 1).get("channel", true)))
	# andere stoelen: eigen staat (stoel 0 = host-speler, stoel 2 = AI)
	var p := arena.player
	arena._swing(arena.active_id, p, 1.0, SomChainData.STEP_HIT2)
	check("%s: slag van de host-speler -> stoel 0 hit2" % tag, int(_tail_of(arena, 0).get("kind", -1)) == Codec.ANIM_ACT_HIT2)
	check("%s: stoel 1 houdt zijn eigen laatste actie" % tag, int(_tail_of(arena, 1).get("kind", -1)) == Codec.ANIM_ACT_DODGE)
	_clear_poses(p)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- lussen (host)


func _host_loop_tests() -> void:
	var pack := _boot(true, "mage", "warrior")
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	if av == null or av.pd == null:
		check("lus: opbouw", false)
		_drop(pack)
		return
	_bake_all(arena)
	var seat: Seat = av.pd
	var hid := str(arena._coop_slots[1])
	var gspec: Dictionary = Look.FRAMES["guard"]
	var lf := int(gspec["loop_from"])
	arena._mp_st(1)["bulwark"] = 100
	for i in 4:
		av.place(av.position, DIRS[i])
		arena._pd_tick()
		var g := _anim(av, arena.PD_LOOP_GUARD) as SomFx.Anim
		var want: Array = []
		for f in range(lf, int(gspec["frames"])):
			want.append(i * int(gspec["frames"]) + f)
		check("guard-lus %s: %s, frames %s (loop_from %d), lichaam verborgen" % [DIR_NAMES[i], Look.sheet_for("guard", "warrior"), str(want), lf],
				g != null and g.loop and g.texture == seat.tex("guard") and g.seq == want and g.visible and not av.sprite.visible)
	var g0 := _anim(av, arena.PD_LOOP_GUARD)
	arena._swing(hid, av, 1.0, SomChainData.STEP_HIT1)
	arena._pd_tick()
	check("guard-lus: tijdens een slag verborgen, slag niet afgebroken", g0 != null and is_instance_valid(g0) and not g0.visible
			and _anim(av, "SomAttackAnim") != null and not (_anim(av, "SomAttackAnim") as SomFx.Anim).hit_done)
	_clear_poses_except(av, arena.PD_LOOP_GUARD)
	arena._pd_tick()
	check("guard-lus: na de slag weer zichtbaar (zelfde node)", _anim(av, arena.PD_LOOP_GUARD) == g0 and g0.visible)
	arena._mp_st(1)["bulwark"] = 0
	arena._pd_tick()
	check("guard-lus: Bulwark voorbij -> weg, lichaam zichtbaar", _anim(av, arena.PD_LOOP_GUARD) == null and av.sprite.visible and seat.guard_node == null)
	# guard start niet over een lopende slag heen
	_clear_poses(av)
	arena._swing(hid, av, 1.0, SomChainData.STEP_HIT1)
	var atk := _anim(av, "SomAttackAnim") as SomFx.Anim
	arena._mp_st(1)["bulwark"] = 100
	arena._pd_tick()
	check("guard-lus: start niet midden in een slag (treffer valt niet vroeg)", _anim(av, arena.PD_LOOP_GUARD) == null and atk != null and not atk.hit_done)
	arena._mp_st(1)["bulwark"] = 0
	_clear_poses(av)
	arena._pd_tick()
	# revive_channel
	arena._coop_sync_down_rows()
	var row: Dictionary = arena._coop_down[1]
	row["channel_ticks"] = 5
	row["channel_target"] = 2
	av.place(av.position, Vector2i.RIGHT)
	arena._pd_tick()
	var c := _anim(av, arena.PD_LOOP_CHANNEL) as SomFx.Anim
	check("revive_channel-lus: 2 frames rij rechts, lus", c != null and c.loop and c.texture == seat.tex("revive_channel") and c.seq == [4, 5])
	row["channel_ticks"] = 0
	arena._pd_tick()
	check("revive_channel-lus: weg als het kanaal stopt", _anim(av, arena.PD_LOOP_CHANNEL) == null and av.sprite.visible)
	# downed wint van de lussen
	arena._mp_st(1)["bulwark"] = 100
	arena._pd_tick()
	arena._coop_show_ko(1, hid, true)
	arena._pd_tick()
	check("lussen: liggend -> geen guard-lus", _anim(av, arena.PD_LOOP_GUARD) == null and _anim(av, "SomKO") != null)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- skill-act in de staart


func _skill_act_tests(cls: String) -> void:
	var tag := "skill-act/%s" % cls
	var ids: Array = []
	for sk in MpClassDataC.skills(cls):
		ids.append(str(sk.get("id", "")))
	# host: elke cast zet de skill-act (soort 5 + idx, volgnummer loopt op) en laat de rest van de staart staan
	var hp := _boot(true, "mage" if cls == "warrior" else "warrior", cls)
	var host: SomArena = hp["arena"]
	var hav := host._coop_body(1) as CoopAvatar
	if hav == null or hav.pd == null or ids.size() < 5:
		check("%s: opbouw" % tag, false)
		_drop(hp)
		return
	_bake_all(host)
	var hseat: Seat = hav.pd
	var before := _tail_of(host, 1)
	check("%s host: geen cast -> geen skill-act" % tag, int(before.get("kind", -1)) == Codec.ANIM_ACT_NONE)
	var seq_prev := int(before.get("seq", 0))
	var host_ok := true
	for i in 5:
		host._mp_fx_start(1, ids[i])
		var t := _tail_of(host, 1, 2 + i)
		var seq_now := int(t.get("seq", -1))
		host_ok = host_ok and int(t.get("kind", -1)) == 6 + i and Codec.anim_skill_idx(int(t["kind"])) == i + 1 and seq_now == (seq_prev + 1) % 16
		seq_prev = seq_now
	check("%s host: _mp_fx_start(%s) -> soort 6..10, volgnummer +1 per cast" % [tag, str(ids)], host_ok)
	var one := host.coop_encode_snapshot(9)
	check("%s host: snapshot met skill-act <= relay-payload en staart <= 13 B" % tag, one.size() < RelayPeerC.MAX_PAYLOAD_BYTES
			and one.size() < Protocol.MAX_PACKET_BYTES)
	# echte cast via mp_cast (host-pad zoals in het spel): meter/MP vol, daarna staat de act er
	var st: Dictionary = host._mp_st(1)
	st["meter_ticks"] = MpSkillRulesC.METER_FULL_TICKS
	st["spell_cd"] = 0
	var hero := host._mp_hero(1)
	hero["mp"] = 999
	var seq0 := int(_tail_of(host, 1, 20).get("seq", 0))
	var cast_ok := false
	var cast_id := ""
	for id in ids:
		st["meter_ticks"] = MpSkillRulesC.METER_FULL_TICKS
		st["spell_cd"] = 0
		var before_casts := int(host.mp_cast_count.get(1, 0))
		host.mp_cast(1, id)
		if int(host.mp_cast_count.get(1, 0)) > before_casts:
			cast_ok = true
			cast_id = id
			break
	var tc := _tail_of(host, 1, 21)
	# zonder vijand in de run slaagt alleen een zelf-buff echt (Warrior: Bulwark); de rest is al via _mp_fx_start gedekt
	if cls == "warrior":
		check("%s host: echte mp_cast(%s) zet de skill-act + guard-bit in de staart" % [tag, cast_id], cast_ok and int(tc.get("kind", -1)) == 5 + host._mp_skill_idx(1, cast_id)
				and int(tc.get("seq", -1)) == (seq0 + 1) % 16 and cast_id == "bolwerk" and bool(tc.get("guard", false)))
	_drop(hp)
	# gast: speelt de lichaamsanimatie uit de staart, één keer (de FX-nibble in dezelfde snapshot speelt hem niet óók)
	var gp := _boot(false, "mage" if cls == "warrior" else "warrior", cls)
	var arena: SomArena = gp["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	if av == null or av.pd == null:
		check("%s gast: opbouw" % tag, false)
		_drop(gp)
		return
	_bake_all(arena)
	var seat: Seat = av.pd
	var pos := Vector2(200, 200)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, Codec.ANIM_ACT_NONE, 3)]))
	var seq := 3
	var seen: Dictionary = {}
	var guest_ok := true
	var once_ok := true
	var fx0: int = arena.mp_fx_log.size()
	for i in 5:
		_clear_poses(av)
		seq = (seq + 1) % 16
		var plays := arena.pd_skill_plays
		var ta := arena.pd_tail_acts
		arena.apply_coop_snapshot(_snap([_row(1, pos, DIRS[i % 4], 150, 0, i + 1)], [_wire_row(1, 6 + i, seq, 0, false, false, 0)]))
		var want_anim := Seat.skill_anim(ids[i])
		var sa := _anim(av, "SomSkillAnim") as SomFx.Anim
		var want := seat.tex(want_anim)
		seen[want_anim] = true
		guest_ok = guest_ok and sa != null and want != null and sa.texture == want and arena.pd_tail_acts == ta + 1
		once_ok = once_ok and arena.pd_skill_plays == plays + 1
	check("%s gast: skill-act -> SomSkillAnim met de skill-sheet (%s)" % [tag, str(seen.keys())], guest_ok)
	check("%s gast: lichaamsanimatie 1x per cast (staart + FX-nibble dubbelen niet), FX-flank blijft draaien" % tag,
			once_ok and arena.mp_fx_log.size() > fx0)
	# zelfde act-byte: geen herstart; busy (lopende slag) wordt niet onderbroken
	_clear_poses(av)
	var again := arena.pd_skill_plays
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150, 0, 5)], [_wire_row(1, 10, seq, 0, false, false, 0)]))
	check("%s gast: zelfde skill-byte -> geen herstart" % tag, arena.pd_skill_plays == again and _anim(av, "SomSkillAnim") == null)
	seq = (seq + 1) % 16
	arena._swing(str(arena._coop_slots[1]), av, 1.0, SomChainData.STEP_HIT1)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150, 0, 4)], [_wire_row(1, 9, seq, 0, false, false, 0)]))
	check("%s gast: skill tijdens een lopende slag onderbreekt die niet" % tag, _anim(av, "SomSkillAnim") == null and _anim(av, "SomAttackAnim") != null
			and not (_anim(av, "SomAttackAnim") as SomFx.Anim).hit_done)
	# nieuw volgnummer = precies één keer afspelen, ook als hetzelfde pakket nog eens binnenkomt
	_clear_poses(av)
	seq = (seq + 1) % 16
	var plays2 := arena.pd_skill_plays
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, 6, seq, 0, false, false, 0)]))
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, 6, seq, 0, false, false, 0)]))
	check("%s gast: skill-act speelt precies 1x per nieuw volgnummer (herhaald pakket = geen tweede keer)" % tag, arena.pd_skill_plays == plays2 + 1)
	if cls == "warrior":
		_bolwerk_guest_tests(arena, av, seat, ids, pos, (seq + 1) % 16)
	_drop(gp)
	# oude host (geen staart): de FX-nibble speelt de lichaamsanimatie nog (9b)
	var op := _boot(false, "mage" if cls == "warrior" else "warrior", cls)
	var oa: SomArena = op["arena"]
	var oav := oa._coop_body(1) as CoopAvatar
	if oav != null and oav.pd != null:
		_bake_all(oa)
		oa.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.DOWN, 150)], "mp_seats": []})
		_clear_poses(oav)
		var p0 := oa.pd_skill_plays
		oa.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.DOWN, 150, 0, 2)], "mp_seats": []})
		check("%s oude host (geen staart): FX-nibble speelt de lichaamsanimatie (9b-gedrag)" % tag, oa.pd_skill_plays == p0 + 1 and _anim(oav, "SomSkillAnim") != null
				and not oa._pd_tail_live)
	_drop(op)


## Bolwerk (Warrior): skill-act 'guard' speelt als eenmalige inzet; de guard-lus komt uit de guard-bit en neemt het over.
func _bolwerk_guest_tests(arena: SomArena, av: CoopAvatar, seat: Seat, ids: Array, pos: Vector2, seq: int) -> void:
	var idx := ids.find("bolwerk") + 1
	if idx <= 0:
		check("skill-act/warrior: bolwerk staat in de klasse-lijst", false)
		return
	_clear_poses(av)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.RIGHT, 150, 0, idx)], [_wire_row(1, 5 + idx, seq, 0, true, false, 0)]))
	var sa := _anim(av, "SomSkillAnim") as SomFx.Anim
	arena._pd_tick()
	var g := _anim(av, arena.PD_LOOP_GUARD) as SomFx.Anim
	check("bolwerk gast: skill-act = guard-sheet (SomSkillAnim), guard-lus bestaat maar wacht verborgen", sa != null and sa.texture == seat.tex("guard")
			and g != null and g.loop and not g.visible)
	_clear_poses_except(av, arena.PD_LOOP_GUARD)
	arena._pd_tick()
	var gf := int(Look.FRAMES["guard"]["frames"])
	check("bolwerk gast: na de inzet draait de guard-lus (rij rechts, vanaf loop_from) zolang de guard-bit staat",
			g != null and is_instance_valid(g) and g.visible and g.texture == seat.tex("guard") and int(g.seq[0]) == 2 * gf + int(Look.FRAMES["guard"]["loop_from"]))
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.RIGHT, 150)], [_wire_row(1, 5 + idx, seq, 0, false, false, 0)]))
	arena._pd_tick()
	check("bolwerk gast: guard-bit uit -> lus weg", _anim(av, arena.PD_LOOP_GUARD) == null and av.sprite.visible)



func _clear_poses_except(n: Node, keep: String) -> void:
	for c in n.get_children():
		if c is SomFx.Anim and c.name != keep:
			(c as SomFx.Anim).finish_now()
			n.remove_child(c)
			c.free()


# ------------------------------------------------------------------------------------------------- gast speelt de staart


func _row(slot: int, pos: Vector2, face: Vector2i, hp: int, flags := 0, frame := 0) -> Dictionary:
	return {"slot": slot, "x": int(pos.x), "y": int(pos.y), "face": SomArenaC._coop_face_bits(face), "frame": frame,
			"hp": hp, "mp": 10, "flags": flags | (200 << 8)}


func _snap(players: Array, tail: Array) -> Dictionary:
	return {"players": players, "mp_seats": [], "anim_seats": tail}


func _guest_tail_tests(cls: String) -> void:
	var pack := _boot(false, "mage" if cls == "warrior" else "warrior", cls)
	var arena: SomArena = pack["arena"]
	var av := arena._coop_body(1) as CoopAvatar
	var tag := "gast/%s" % cls
	if av == null or av.pd == null or arena.coop_sim_host:
		check("%s: opbouw" % tag, false)
		_drop(pack)
		return
	_bake_all(arena)
	var seat: Seat = av.pd
	var pos := Vector2(200, 200)
	# eerste staart: alleen de stand (geen oude animatie)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, Codec.ANIM_ACT_FINISHER, 7, 0, false, false, 3)]))
	check("%s: eerste staart speelt niets af" % tag, _anim(av, "SomAttackAnim") == null and _anim(av, "SomHurtAnim") == null and arena.pd_tail_acts == 0)
	var seq := 7
	for i in 4:
		for kind in [Codec.ANIM_ACT_HIT1, Codec.ANIM_ACT_HIT2, Codec.ANIM_ACT_FINISHER, Codec.ANIM_ACT_HEAVY_RELEASE]:
			_clear_poses(av)
			seq = (seq + 1) % 16
			arena.apply_coop_snapshot(_snap([_row(1, pos, DIRS[i], 150)], [_wire_row(1, kind, seq, 0, false, false, 3)]))
			var a := _anim(av, "SomAttackAnim") as SomFx.Anim
			var want := seat.tex(KIND_ANIM[kind])
			check("%s %s %s: sheet %s, rij %d, 6 frames" % [tag, KIND_ANIM[kind], DIR_NAMES[i], Look.sheet_for(KIND_ANIM[kind], cls), i],
					a != null and want != null and a.texture == want and int(a.seq[0]) == i * 6 and a.seq.size() == 6)
		_clear_poses(av)
		seq = (seq + 1) % 16
		arena.apply_coop_snapshot(_snap([_row(1, pos, DIRS[i], 150)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 3)]))
		var dg := _anim(av, "SomDodgeAnim") as SomFx.Anim
		check("%s dodge %s" % [tag, DIR_NAMES[i]], dg != null and dg.texture == seat.tex("dodge") and dg.seq == Seat.frames_for("dodge", i)["seq"])
	_clear_poses(av)
	var plays := arena.pd_tail_acts
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 3)]))
	check("%s: zelfde act-byte -> geen herstart" % tag, arena.pd_tail_acts == plays and _anim(av, "SomDodgeAnim") == null)
	seq = (seq + 1) % 16
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 150)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 3)]))
	check("%s: zelfde soort, nieuw volgnummer -> opnieuw" % tag, arena.pd_tail_acts == plays + 1 and _anim(av, "SomDodgeAnim") != null)
	_clear_poses(av)
	# exacte hurt: HP-daling zonder hurt-volgnummer = geen hurt (heuristiek uit); volgnummer = hurt, ook zonder HP-daling
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 120)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 3)]))
	check("%s: HP-daling zonder treffer in de staart -> geen hurt (9b-heuristiek uit)" % tag, _anim(av, "SomHurtAnim") == null)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 120)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 4)]))
	var hu := _anim(av, "SomHurtAnim") as SomFx.Anim
	check("%s: exacte hurt uit de staart (links)" % tag, hu != null and hu.texture == seat.tex("hurt") and hu.seq == Seat.frames_for("hurt", 1)["seq"])
	_clear_poses(av)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.RIGHT, 110)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, true, false, 5, true)]))
	var gh := _anim(av, "SomHurtAnim") as SomFx.Anim
	check("%s: guard_hit uit de staart (rij rechts)" % tag, gh != null and gh.texture == seat.tex("guard_hit") and int(gh.seq[0]) == 2)
	_clear_poses(av)
	arena._pd_tick()
	var g := _anim(av, arena.PD_LOOP_GUARD) as SomFx.Anim
	var gf := int(Look.FRAMES["guard"]["frames"])
	check("%s: guard-bit -> guard-lus (rij rechts, vanaf loop_from)" % tag, g != null and g.loop and g.texture == seat.tex("guard")
			and int(g.seq[0]) == 2 * gf + int(Look.FRAMES["guard"]["loop_from"]))
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.UP, 110)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, true, false, 5, true)]))
	arena._pd_tick()
	check("%s: guard-lus draait mee met de facing (omhoog)" % tag, g != null and is_instance_valid(g) and int(g.seq[0]) == 3 * gf + int(Look.FRAMES["guard"]["loop_from"]))
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.UP, 110)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 0, false, false, 5, true)]))
	arena._pd_tick()
	check("%s: guard-bit uit -> lus weg, lichaam zichtbaar" % tag, _anim(av, arena.PD_LOOP_GUARD) == null and av.sprite.visible)
	# opladen
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 110)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 2, false, false, 5)]))
	var ch := _anim(av, "SomHeavyCharge") as SomFx.Anim
	check("%s: opladen niveau 1 -> heavy_charge-lus, rij links, tint" % tag, ch != null and ch.loop and ch.texture == seat.tex("heavy_charge")
			and int(ch.seq[0]) == 4 and ch.modulate == arena.PD_CHARGE_TINT[1])
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 110)], [_wire_row(1, Codec.ANIM_ACT_DODGE, seq, 3, false, false, 5)]))
	check("%s: niveau 2 -> zelfde lus, sterkere tint" % tag, _anim(av, "SomHeavyCharge") == ch and ch.modulate == arena.PD_CHARGE_TINT[2])
	seq = (seq + 1) % 16
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 110)], [_wire_row(1, Codec.ANIM_ACT_HEAVY_RELEASE, seq, 0, false, false, 5)]))
	check("%s: loslaten -> lus weg, heavy_release speelt" % tag, _anim(av, "SomHeavyCharge") == null and _anim(av, "SomAttackAnim") != null
			and _anim(av, "SomAttackAnim").texture == seat.tex("heavy_release"))
	_clear_poses(av)
	# revive_channel
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 110)], [_wire_row(1, Codec.ANIM_ACT_HEAVY_RELEASE, seq, 0, false, true, 5)]))
	arena._pd_tick()
	var c := _anim(av, arena.PD_LOOP_CHANNEL) as SomFx.Anim
	check("%s: channel-bit -> revive_channel-lus (rij omlaag)" % tag, c != null and c.loop and c.texture == seat.tex("revive_channel") and c.seq == [0, 1])
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 110)], [_wire_row(1, Codec.ANIM_ACT_HEAVY_RELEASE, seq, 0, false, false, 5)]))
	arena._pd_tick()
	check("%s: channel-bit uit -> lus weg" % tag, _anim(av, arena.PD_LOOP_CHANNEL) == null)
	# liggend: treffer uit de staart speelt niet; downed blijft
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.DOWN, 0, Protocol.FLAG_DOWN)], [_wire_row(1, Codec.ANIM_ACT_HEAVY_RELEASE, seq, 0, true, true, 6)]))
	arena._pd_tick()
	check("%s: liggend: geen hurt/guard/channel over de downed-lus" % tag, _anim(av, "SomKO") != null and _anim(av, "SomHurtAnim") == null
			and _anim(av, arena.PD_LOOP_GUARD) == null and _anim(av, arena.PD_LOOP_CHANNEL) == null)
	# eigen stoel (0) op de gast: de gast voorspelt geen slagen, dus ook die komen uit de staart
	var p: _Body = pack["player"]
	arena.apply_coop_snapshot(_snap([_row(0, p.position, Vector2i.RIGHT, 150)], [_wire_row(0, Codec.ANIM_ACT_NONE, 0)]))
	arena.apply_coop_snapshot(_snap([_row(0, p.position, Vector2i.RIGHT, 150)], [_wire_row(0, Codec.ANIM_ACT_HIT1, 1)]))
	var s0: Seat = arena._pd_seats.get(0)
	var pa := _anim(p, "SomAttackAnim") as SomFx.Anim
	check("%s: eigen stoel uit de staart (hit1, rij rechts)" % tag, pa != null and s0 != null and pa.texture == s0.tex("hit1") and int(pa.seq[0]) == 12)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- draad: host -> bytes -> gast


func _wire_roundtrip_tests() -> void:
	var hp := _boot(true, "mage", "warrior")
	var host: SomArena = hp["arena"]
	_bake_all(host)
	var hav := host._coop_body(1) as CoopAvatar
	var hid := str(host._coop_slots[1])
	hav.place(Vector2(200, 200), Vector2i.LEFT)
	var raws: Array = [host.coop_encode_snapshot(1)]
	_clear_poses(hav)
	host._swing(hid, hav, 1.0, SomChainData.STEP_FINISHER)
	raws.append(host.coop_encode_snapshot(2))
	_clear_poses(hav)
	host._mp_st(1)["bulwark"] = 100
	host.iframes.erase(hid)
	host.member(hid)["hp"] = 9999
	host.member(hid)["max_hp"] = 9999
	host.hit_member(hid, 5)
	raws.append(host.coop_encode_snapshot(3))
	_clear_poses(hav)
	_drop(hp)
	var gp := _boot(false, "mage", "warrior")
	var guest: SomArena = gp["arena"]
	_bake_all(guest)
	var gav := guest._coop_body(1) as CoopAvatar
	var seat: Seat = gav.pd
	guest.apply_coop_snapshot(Codec.unpack_snapshot(raws[0]))
	check("draad: eerste snapshot zet de stand", _anim(gav, "SomAttackAnim") == null)
	guest.apply_coop_snapshot(Codec.unpack_snapshot(raws[1]))
	var a := _anim(gav, "SomAttackAnim") as SomFx.Anim
	check("draad: finisher van de host speelt op de gast (rij links)", a != null and a.texture == seat.tex("finisher") and int(a.seq[0]) == 6)
	_clear_poses(gav)
	guest.apply_coop_snapshot(Codec.unpack_snapshot(raws[2]))
	var gh := _anim(gav, "SomHurtAnim")
	check("draad: Bulwark-treffer = guard_hit op de gast", gh != null and gh.texture == seat.tex("guard_hit"))
	_clear_poses(gav)
	guest._pd_tick()
	check("draad: Bulwark -> guard-lus op de gast", _anim(gav, guest.PD_LOOP_GUARD) != null)
	# dezelfde bytes door de oude decoder: zelfde spelers/vijanden/mp_seats, geen anim_seats
	var old := _old_unpack(raws[1])
	check("draad: oude gast leest de host-snapshot gelijk (zonder staart)", old == _without_anim(Codec.unpack_snapshot(raws[1])) and not old.has("anim_seats"))
	_drop(gp)


# ------------------------------------------------------------------------------------------------- oude host -> 9b-gedrag


func _old_host_tests() -> void:
	var pack := _boot(false, "mage", "warrior")
	var arena: SomArena = pack["arena"]
	_bake_all(arena)
	var av := arena._coop_body(1) as CoopAvatar
	var seat: Seat = av.pd
	var pos := Vector2(200, 200)
	# oude host: snapshot met mp_seats maar zonder staart (bytes zoals pre-9c)
	var players := [_row(1, pos, Vector2i.LEFT, 150)]
	var raw := Codec.pack_snapshot(1, players, [], [], [], [{"slot": 1, "meter": 0, "spell_cd": 0}])
	var d := Codec.unpack_snapshot(raw)
	check("oude host: geen anim_seats-sleutel", not d.has("anim_seats"))
	arena.apply_coop_snapshot(d)
	_clear_poses(av)
	players = [_row(1, pos, Vector2i.LEFT, 120)]
	arena.apply_coop_snapshot(Codec.unpack_snapshot(Codec.pack_snapshot(2, players, [], [], [], [{"slot": 1, "meter": 0, "spell_cd": 0}])))
	var hu := _anim(av, "SomHurtAnim")
	check("oude host: hurt uit de HP-daling (9b)", hu != null and hu.texture == seat.tex("hurt") and arena.pd_tail_hurts == 0)
	_clear_poses(av)
	arena._pd_tick()
	check("oude host: geen staart -> geen acties/lussen", arena.pd_tail_acts == 0 and _anim(av, arena.PD_LOOP_GUARD) == null
			and seat.tail_act == -1 and seat.tail_hurt == -1)
	arena.apply_coop_snapshot({"players": [_row(1, pos, Vector2i.LEFT, 120)]})
	check("oude host: snapshot zonder mp_seats ook 9b (geen staart, geen crash)", arena.pd_tail_acts == 0)
	_drop(pack)


# ------------------------------------------------------------------------------------------------- allocaties


func _alloc_tests() -> void:
	var pack := _boot(false, "priest", "warrior")
	var arena: SomArena = pack["arena"]
	_bake_all(arena)
	var av := arena._coop_body(1) as CoopAvatar
	var pos := Vector2(200, 200)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 150)], [_wire_row(1, 0, 0, 0, true, false, 0)]))
	for _f in 60:
		av.position += Vector2(1, 0)
		arena._pd_tick()
	var g := _anim(av, arena.PD_LOOP_GUARD)
	var obj0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem0 := OS.get_static_memory_usage()
	for f in 600:
		av.position += Vector2(1 if (f / 50) % 2 == 0 else -1, 0)
		arena._pd_tick()
	check("alloc: 600 frames met guard-lus: geen nieuwe objecten (%d -> %d)" % [obj0, Performance.get_monitor(Performance.OBJECT_COUNT)],
			g != null and Performance.get_monitor(Performance.OBJECT_COUNT) == obj0)
	check("alloc: statisch geheugen stabiel (delta %d B)" % (OS.get_static_memory_usage() - mem0), OS.get_static_memory_usage() - mem0 <= 1024)
	arena.apply_coop_snapshot(_snap([_row(1, pos, Vector2i.LEFT, 150)], [_wire_row(1, 0, 0, 0, false, false, 0)]))
	arena._pd_tick()
	var obj1 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem1 := OS.get_static_memory_usage()
	for _f in 600:
		arena._pd_tick()
	check("alloc: 600 frames zonder lussen: geen objecten/geheugengroei (delta %d B)" % (OS.get_static_memory_usage() - mem1),
			Performance.get_monitor(Performance.OBJECT_COUNT) == obj1 and OS.get_static_memory_usage() - mem1 <= 1024)
	_drop(pack)
	# host: tick met Bulwark-lus
	var hp := _boot(true, "mage", "warrior")
	var host: SomArena = hp["arena"]
	_bake_all(host)
	host._mp_st(1)["bulwark"] = 100000
	for _f in 30:
		host._pd_tick()
	var o2 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var m2 := OS.get_static_memory_usage()
	for _f in 600:
		host._pd_tick()
	check("alloc: host 600 frames met guard-lus (delta %d B)" % (OS.get_static_memory_usage() - m2),
			Performance.get_monitor(Performance.OBJECT_COUNT) == o2 and OS.get_static_memory_usage() - m2 <= 1024)
	_drop(hp)


# ------------------------------------------------------------------------------------------------- solo


func _solo_tests() -> void:
	if GameState.in_mp():
		GameState.exit_mp()
	var arena: SomArena = SomArenaC.new()
	var room := _Room.new()
	var objs := Node2D.new()
	objs.name = "Objects"
	room.add_child(objs)
	add_child(room)
	var player := _Body.new()
	room.add_child(player)
	arena.room = room
	arena.player = player
	arena.active_id = "dennis"
	add_child(arena)
	arena.set_process(false)
	check("solo: _mp_wire_seats leeg (dus nooit een staart)", arena._mp_wire_seats().is_empty() and arena._pd_seats.is_empty())
	arena._swing("dennis", player, 1.0, 0)
	arena._dodge("dennis")
	check("solo: slag/dodge maken geen staat (geen sets)", arena._pd_seats.is_empty())
	remove_child(arena)
	arena.free()
	remove_child(room)
	room.free()
	var pack := _boot(true, "warrior", "mage", false)
	var lan: SomArena = pack["arena"]
	var raw := lan.coop_encode_snapshot(4)
	var d := Codec.unpack_snapshot(raw)
	check("LAN-co-op (geen MP): snapshot zonder mp_seats en zonder staart", not d.has("mp_seats") and not d.has("anim_seats")
			and _old_unpack(raw) == d)
	var hid := str(lan._coop_slots.get(1, ""))
	var av := lan._coop_body(1)
	if av != null and hid != "":
		lan._swing(hid, av, 1.0, 0)
	check("LAN-co-op: na een slag nog steeds geen staart", not Codec.unpack_snapshot(lan.coop_encode_snapshot(5)).has("anim_seats"))
	_drop(pack)


# ------------------------------------------------------------------------------------------------- runtime guards (review nits)


func _dummy_enemy(arena: SomArenaC, at: Vector2) -> MapMonster:
	var m := MapMonster.new()
	m.size = Vector2i.ONE
	m.facing = Vector2i.LEFT
	m.position = at
	m.tile = Vector2i(int(at.x / 16), int(at.y / 16))
	m.monster_id = "t1mon"
	m.enemy_id = "dummy"
	m.moves = false
	m.room = arena.room
	m.set_process(false)
	var e := {"hp": 99999, "max_hp": 99999, "atk": 5, "def": 2, "flash": 0.0, "tele": 0.0, "cd": 100.0,
			"chase": 999.0, "hitstop": 0, "target": "", "exp": 0, "gold": 0, "drops": [], "pose": "idle",
			"pose_col": 0, "data": {"max_hp": 99999, "def": 2, "unique": false, "name": "Dummy"}}
	SomStagger.init_entry(e)
	arena.room.get_node("Objects").add_child(m)
	arena.enemies[m] = e
	return m


## Review nits: (a) aggro_target eist in MP node_of != null; (b) spell_targets ally-tak slaat stoelen zonder lichaam over.
func _party_from_seats(arena: SomArena) -> Array:
	var prev: Array = GameState.party.duplicate()
	var party: Array = []
	for slot in arena._coop_slots:
		var hid := str(arena._coop_slots[slot])
		var h: Dictionary = {}
		if arena.mp_seats_live():
			h = GameState.mp.seat_hero(int(slot)).duplicate()
		if h.is_empty():
			h = {"id": hid, "name": hid, "hp": 50, "max_hp": 50}
		elif str(h.get("id", "")) == "":
			h["id"] = hid
		if int(h.get("hp", 0)) <= 0:
			h["hp"] = maxi(1, int(h.get("max_hp", 50)))
		party.append(h)
	GameState.party = party
	return prev


func _bodyless_guard_tests() -> void:
	var pack := _boot(true, "warrior", "mage")
	var arena: SomArena = pack["arena"]
	_bake_all(arena)
	var hid := str(arena._coop_slots.get(1, ""))
	var av: Node2D = arena._coop_body(1)
	var local_id := str(arena._coop_slots.get(0, arena.active_id))
	var remote_mp := MpSessionC.seat_hero_id(1)
	check("guard: stoel 1 is gemapt met lichaam (hid en mp_s1)", hid != "" and av != null
			and arena.node_of(hid) == av and arena.node_of(remote_mp) == av)
	check("guard: lokale stoel heeft een lichaam", arena.body_of(local_id) != Vector2.INF)
	var prev := _party_from_seats(arena)
	var m := _dummy_enemy(arena, Vector2(200, 200))
	arena.enemies[m]["sig_aggro"] = {"hero": hid, "until": arena.sim_tick + 9999}
	check("guard (a): aggro_target met lichaam is de remote stoel", SomSignatureC.aggro_target(arena, m) == hid)
	# Ally-tak mét lichaam: party-id is de MP-seat-id; body_of("mp_s1") is het remote lichaam.
	var ids_ok: Array = []
	for row in arena.spell_targets("genees", local_id):
		ids_ok.append(str(row.get("id", "")))
	check("guard (b): spell_targets(genees, lokale caster) bevat mp_s1 zolang die een lichaam heeft",
			ids_ok.has(remote_mp) and not ids_ok.is_empty())
	# Ontkoppel alleen het lichaam; de stoel blijft in _coop_slots en is_alive (zelfde opbouw als 9b).
	arena._coop_avatars.erase(1)
	if av.get_parent() != null:
		av.get_parent().remove_child(av)
	av.free()
	check("guard: stoel blijft gemapt, node_of is null, body_of is INF", arena._coop_slots.has(1)
			and arena.node_of(hid) == null and arena.node_of(remote_mp) == null
			and arena.body_of(hid) == Vector2.INF and arena.body_of(remote_mp) == Vector2.INF
			and arena.is_alive(hid))
	check("guard (a): aggro_target in MP eist node_of != null (leeg ondanks is_alive)",
			SomSignatureC.aggro_target(arena, m) == "")
	var ids: Array = []
	for row in arena.spell_targets("genees", local_id):
		ids.append(str(row.get("id", "")))
	check("guard (b): spell_targets ally-tak slaat mp_s1 zonder lichaam over (body_of == INF)",
			not ids.has(remote_mp))
	check("guard (b): overgebleven genees-doelen hebben een lichaam", not ids.is_empty())
	for tid in ids:
		check("guard (b): doel %s heeft een lichaam" % tid, arena.body_of(tid) != Vector2.INF)
	GameState.party = prev
	_drop(pack)
	# LAN-co-op (geen MP-stoelen): de node_of-poort geldt niet, aggro blijft de held.
	var lanpack := _boot(true, "warrior", "mage", false)
	var lan: SomArena = lanpack["arena"]
	var lhid := str(lan._coop_slots.get(1, ""))
	var lav := lan._coop_body(1)
	check("guard (a) LAN: geen MP-stoelen, remote lichaam bestaat", not lan.mp_seats_live() and lhid != "" and lav != null)
	var lprev := _party_from_seats(lan)
	var lm := _dummy_enemy(lan, Vector2(200, 200))
	lan.enemies[lm]["sig_aggro"] = {"hero": lhid, "until": lan.sim_tick + 9999}
	check("guard (a) LAN: is_alive en aggro_target blijven de held (poort alleen in MP)",
			lhid != "" and lan.is_alive(lhid) and SomSignatureC.aggro_target(lan, lm) == lhid)
	GameState.party = lprev
	_drop(lanpack)


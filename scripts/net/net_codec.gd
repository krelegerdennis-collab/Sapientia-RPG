class_name NetCodec
extends RefCounted
## Binair inpakken voor Action-co-op (docs/fase_b/ARCHITECTUUR.md, net_protocol.gd).
## Protocol v2 (online): JSON-kinds naast de binaire INPUT/SNAPSHOT. LAN blijft v1.

const Protocol := preload("res://scripts/net/net_protocol.gd")
const AvatarBlob := preload("res://scripts/net/avatar_blob.gd")
const EmoteTable := preload("res://scripts/net/emote_table.gd")
const MpStatKeyC := preload("res://scripts/mp/mp_stat_key.gd")
const MpSkillRulesC := preload("res://scripts/mp/mp_skill_rules.gd")

## Zelfde nummers als NetProtocol.Kind. Hier zodat encode/decode van v2 op één plek staat.
const KIND_READY := 9
const KIND_SIM_SELECT := 10
const KIND_RUN_RESULT := 11
const KIND_REWARD_BUNDLE := 12
const KIND_HOST_PAUSED := 13
const KIND_EMOTE := 14
const KIND_VOTE := 15
const KIND_REWARD_ACK := 16
## P5 Colosseum: HUD-state host -> gast. Zie Protocol.Kind.COLO_STATE (alleen naar peers die het kennen).
const KIND_COLO_STATE := 17
## 'g' + 15 hex. Past in M1 applied_grants (max 16 tekens).
const GRANT_KEY_LEN := 16

const SIM_ID := "dls"
const MODES: Array[String] = ["easy", "normal", "hard"]
const VOTE_CHOICE_MAX := 7
const UNLOCK_MAX := 8
const UNLOCK_TOKEN_MAX := 16
const TelegraphSnapshot := preload("res://scripts/net/telegraph_snapshot.gd")
const ZONE_WIRE_BYTES := TelegraphSnapshot.ZONE_WIRE_BYTES
const ROOT_WIRE_BYTES := TelegraphSnapshot.ROOT_WIRE_BYTES
const MAX_ZONES_WIRE := 6
const MAX_ROOTS_WIRE := 4
const INPUT_SIZE := Protocol.INPUT_BYTES
const PLAYER_SIZE := Protocol.SNAPSHOT_PLAYER_BYTES
const ENEMY_SIZE := Protocol.SNAPSHOT_ENEMY_BYTES_V1
const HEADER_SIZE := Protocol.SNAPSHOT_HEADER_BYTES
const CODEC_VERSION := Protocol.SNAPSHOT_CODEC_VERSION

const BTN_ATTACK := 1
const BTN_RING := 2
const BTN_LOCK_TAP := 4
const BTN_DODGE := 8
## Aanvalsknop wordt vastgehouden (zware slag opladen, SomHeavyData).
const BTN_ATTACK_HELD := 16
## 5b-2: MP-klasse-skill (flank, zoals BTN_ATTACK). cast_idx (1..5 = positie in de klasse-lijst) zit in byte 5.
## Zonder dit bit blijft byte 5 nul: oude clients en niet-MP-input zijn byte-gelijk.
const BTN_CAST := 32


static func pack_wire_input(slot: int, stick: Vector2, buttons: int, lock_idx: int, cast_idx := 0) -> PackedByteArray:
	var body := pack_input(slot, stick, buttons, lock_idx, cast_idx)
	var wire := PackedByteArray()
	wire.append(Protocol.BinKind.INPUT)
	wire.append_array(body)
	return wire


static func unpack_wire_input(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 1 + INPUT_SIZE or int(raw[0]) != Protocol.BinKind.INPUT:
		return {}
	return unpack_input(raw.slice(1))


static func pack_input(slot: int, stick: Vector2, buttons: int, lock_idx: int, cast_idx := 0) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(INPUT_SIZE)
	buf[0] = clampi(slot, 0, Protocol.MAX_PLAYERS - 1)
	buf[1] = _clamp_stick(stick.x)
	buf[2] = _clamp_stick(stick.y)
	buf[3] = buttons & 0xFF
	buf[4] = clampi(lock_idx, -1, Protocol.SNAPSHOT_ENEMY_BUDGET - 1) & 0xFF
	buf[5] = clampi(cast_idx, 0, MpSkillRulesC.CAST_IDX_MAX) if buttons & BTN_CAST else 0
	return buf


static func unpack_input(raw: PackedByteArray) -> Dictionary:
	if raw.size() < INPUT_SIZE:
		return {}
	var out := {
		"slot": int(raw[0]),
		"stick": Vector2(_unpack_stick(raw[1]), _unpack_stick(raw[2])),
		"buttons": int(raw[3]),
		"lock_idx": int(raw[4]) if int(raw[4]) < 128 else int(raw[4]) - 256,
	}
	# 5b-2: alleen met BTN_CAST een cast_idx-sleutel (zonder dat bit blijft de dictionary zoals voorheen).
	# Waarde buiten 1..CAST_IDX_MAX (nu 5) wordt 0 = genegeerd; niet naar 15 clampen.
	if int(raw[3]) & BTN_CAST:
		var ci := int(raw[5])
		out["cast_idx"] = ci if ci >= 1 and ci <= MpSkillRulesC.CAST_IDX_MAX else 0
	return out


static func pack_snapshot(tick: int, players: Array, enemies: Array, zones: Array = [], roots: Array = [], mp_seats: Array = [], anim_seats: Array = []) -> PackedByteArray:
	var buf := _pack_snapshot_version(tick, players, enemies, CODEC_VERSION, zones, roots)
	# Ongeldige slots eruit vóór de beslissing of er een staart volgt, anders blijft een [n=0]-mp_seats
	# achter zonder anim (en _pack_anim_tail zou anders [n=0] schrijven).
	var anim_rows := _valid_anim_rows(anim_seats if not anim_seats.is_empty() else anim_rows_of(mp_seats))
	if mp_seats.is_empty() and anim_rows.is_empty():
		return buf
	# MP fase 9c: met een anim-staart komt het [n]-blok van mp_seats er altijd vóór (ook n = 0), zodat een oude
	# decoder de anim-staart nooit als mp_seats leest.
	# 5b-2 (D-3 B1): optionele MP-staart na de roots: [n] + n × [slot, meter_ticks, spell_cd]. Alleen in MP;
	# zonder MP-stoelen geen enkel extra byte. Oudere decoders lezen na de roots niets meer en negeren hem.
	var n := mini(mp_seats.size(), Protocol.MAX_PLAYERS)
	var off := buf.size()
	buf.resize(off + 1 + n * MP_SEAT_WIRE_BYTES)
	buf[off] = n
	off += 1
	for i in n:
		var r: Dictionary = mp_seats[i]
		buf[off] = clampi(int(r.get("slot", 0)), 0, Protocol.MAX_PLAYERS - 1)
		buf[off + 1] = clampi(int(r.get("meter", 0)), 0, 255)
		buf[off + 2] = clampi(int(r.get("spell_cd", 0)), 0, 255)
		off += MP_SEAT_WIRE_BYTES
	if anim_rows.is_empty():
		return buf
	_pack_anim_tail(buf, anim_rows)
	return buf


## 5b-2: bytes per MP-stoel in de optionele snapshot-staart.
const MP_SEAT_WIRE_BYTES := 3

# --- MP fase 9c: optionele anim-staart ná het mp_seats-blok (P9_INTEGRATIE.md §1.5) --------------------------------
# Additief, zelfde patroon als HELLO-caps: VERSION_ONLINE en SNAPSHOT_CODEC_VERSION blijven 2. Decoders van vóór 9c
# lezen na mp_seats niets meer (unpack_snapshot keerde daar terug) en negeren de staart. Zonder MP-stoelen (solo, LAN,
# Classic) wordt hij nooit geschreven: geen enkel extra byte.
#
# Layout: [n] + n × [slot, act, st]   (n <= MAX_PLAYERS, ANIM_WIRE_BYTES = 3 per stoel; 4 stoelen = 13 bytes)
#   slot  u8   0..3 (de decoder slaat een rij met slot > 3 over)
#   act   u8   bits 0-3 = actie-soort (ANIM_ACT_*; 11..15 gereserveerd = geen), bits 4-7 = volgnummer mod 16.
#              Soort 1..5 = slag/zware slag/dodge, soort 6..10 = klasse-skill op positie 1..5 (ANIM_ACT_SKILL_1 + idx - 1;
#              idx = positie in de klasse-lijst, dezelfde als de FX-nibble; de gast leest het skill-id uit mp_skill_id_at).
#              Het volgnummer telt op bij elke nieuwe actie van de stoel (ook dezelfde soort), zodat de gast de start
#              ziet als flank; een gemist pakket verliest niets zolang er < 16 acties tussen twee snapshots zitten.
#   st    u8   bits 0-1 = opladen (0 = niet, 1..3 = heavy-niveau 0..2), bit 2 = Bulwark-guard actief,
#              bit 3 = revive_channel (deze stoel kanaliseert), bits 4-6 = hurt-volgnummer mod 8 (exacte treffer),
#              bit 7 = de laatste treffer was guard_hit (Bulwark).
# Alles-of-niets in de decoder: een afgekapte staart (minder bytes dan n records, of n > MAX_PLAYERS) geeft géén
# "anim_seats"-sleutel, zodat de gast op 9b-gedrag terugvalt i.p.v. een half beeld te spelen.
# Kosten per snapshot (max): 1 + 4 x 3 = 13 bytes (SNAPSHOT_ANIM_TAIL_MAX_BYTES); de skill-acts zitten in dezelfde act-byte
# en kosten dus 0 extra bytes. Zonder MP-stoelen 0 bytes. Elke snapshot (geen change-only sending): 13 B x 20 Hz = 260 B/s per gast.
# Uitbreiden: niet de recordgrootte wijzigen (dan verschuift een 9c-decoder), maar weer een staart erachter.
const ANIM_WIRE_BYTES := 3
const ANIM_ACT_NONE := 0
const ANIM_ACT_HIT1 := 1
const ANIM_ACT_HIT2 := 2
const ANIM_ACT_FINISHER := 3
const ANIM_ACT_HEAVY_RELEASE := 4
const ANIM_ACT_DODGE := 5
## Klasse-skill op positie 1..5 (= soort 6..10); zie mp_skill_id_at.
const ANIM_ACT_SKILL_1 := 6
const ANIM_ACT_SKILL_5 := 10
const ANIM_ACT_MAX := 10
const ANIM_SEQ_MOD := 16
const ANIM_HURT_SEQ_MOD := 8
const ANIM_ST_GUARD := 4
const ANIM_ST_CHANNEL := 8
const ANIM_ST_GUARD_HIT := 128


static func anim_kind_for_skill(idx: int) -> int:
	return ANIM_ACT_SKILL_1 + idx - 1 if idx >= 1 and idx <= 5 else ANIM_ACT_NONE


## Skillpositie 1..5 van een actie-soort, of 0 als het geen skill-act is.
static func anim_skill_idx(kind: int) -> int:
	return kind - ANIM_ACT_SKILL_1 + 1 if kind >= ANIM_ACT_SKILL_1 and kind <= ANIM_ACT_SKILL_5 else 0


## Eén anim-record als 2 bytes (act, st) uit een rij {kind, seq, charge, guard, channel, hurt_seq, guard_hit}.
static func pack_anim_bytes(r: Dictionary) -> Vector2i:
	var kind := int(r.get("kind", ANIM_ACT_NONE))
	if kind < 0 or kind > ANIM_ACT_MAX:
		kind = ANIM_ACT_NONE
	var act := (kind & 0x0F) | ((posmod(int(r.get("seq", 0)), ANIM_SEQ_MOD) & 0x0F) << 4)
	var st := clampi(int(r.get("charge", 0)), 0, 3)
	if bool(r.get("guard", false)):
		st |= ANIM_ST_GUARD
	if bool(r.get("channel", false)):
		st |= ANIM_ST_CHANNEL
	st |= (posmod(int(r.get("hurt_seq", 0)), ANIM_HURT_SEQ_MOD) & 0x07) << 4
	if bool(r.get("guard_hit", false)):
		st |= ANIM_ST_GUARD_HIT
	return Vector2i(act, st)


static func unpack_anim_bytes(slot: int, act: int, st: int) -> Dictionary:
	var kind := act & 0x0F
	return {
		"slot": slot,
		"kind": kind if kind <= ANIM_ACT_MAX else ANIM_ACT_NONE,
		"seq": (act >> 4) & 0x0F,
		"act": act & 0xFF,
		"charge": st & 0x03,
		"guard": (st & ANIM_ST_GUARD) != 0,
		"channel": (st & ANIM_ST_CHANNEL) != 0,
		"hurt_seq": (st >> 4) & 0x07,
		"guard_hit": (st & ANIM_ST_GUARD_HIT) != 0,
	}


## Host-pad: de anim-staat rijdt mee op de mp_seats-rij als optionele sleutel "anim" (SomArena._mp_wire_seats). Leeg als
## geen enkele rij hem heeft: dan geen staart (pre-9c byte-gelijk).
static func anim_rows_of(mp_seats: Array) -> Array:
	var out: Array = []
	for r in mp_seats:
		if r is Dictionary and (r as Dictionary).has("anim"):
			var a: Dictionary = (r["anim"] as Dictionary).duplicate()
			a["slot"] = int(r.get("slot", 0))
			out.append(a)
	return out


static func _valid_anim_rows(anim_seats: Array) -> Array:
	var rows: Array = []
	for r in anim_seats:
		if not r is Dictionary:
			continue
		var slot := int((r as Dictionary).get("slot", -1))
		if slot >= 0 and slot < Protocol.MAX_PLAYERS and rows.size() < Protocol.MAX_PLAYERS:
			rows.append(r)          # ongeldige slot: niet verzenden (de decoder slaat hem ook over)
	return rows


static func _pack_anim_tail(buf: PackedByteArray, anim_seats: Array) -> void:
	var rows := _valid_anim_rows(anim_seats)
	if rows.is_empty():
		return                     # geen [n=0]: gast zou anders een lege anim_seats als staart zien
	var off := buf.size()
	buf.resize(off + 1 + rows.size() * ANIM_WIRE_BYTES)
	buf[off] = rows.size()
	off += 1
	for r in rows:
		var b := pack_anim_bytes(r)
		buf[off] = int(r["slot"])
		buf[off + 1] = b.x
		buf[off + 2] = b.y
		off += ANIM_WIRE_BYTES


static func pack_snapshot_v0(tick: int, players: Array, enemies: Array) -> PackedByteArray:
	return _pack_snapshot_version(tick, players, enemies, 0, [], [])


static func _pack_snapshot_version(tick: int, players: Array, enemies: Array, codec_version: int, zones: Array, roots: Array) -> PackedByteArray:
	var buf := PackedByteArray()
	var pc := mini(players.size(), Protocol.MAX_PLAYERS)
	var ec := mini(enemies.size(), Protocol.SNAPSHOT_ENEMY_BUDGET)
	var enemy_sz := _enemy_wire_bytes(codec_version)
	var zc := mini(zones.size(), MAX_ZONES_WIRE) if codec_version > 0 else 0
	var rc := mini(roots.size(), MAX_ROOTS_WIRE) if codec_version > 0 else 0
	var zone_tail := (1 + zc * ZONE_WIRE_BYTES) if codec_version > 0 else 0
	var root_tail := (1 + rc * ROOT_WIRE_BYTES) if codec_version > 0 else 0
	buf.resize(HEADER_SIZE + pc * PLAYER_SIZE + ec * enemy_sz + zone_tail + root_tail)
	buf[0] = Protocol.BinKind.SNAPSHOT
	buf[1] = tick & 0xFF
	buf[2] = (tick >> 8) & 0xFF
	buf[3] = (pc & 0x0F) | ((codec_version & 0x0F) << 4)
	buf[4] = ec
	var off := HEADER_SIZE
	for i in pc:
		off = _pack_player(buf, off, players[i])
	for i in ec:
		off = _pack_enemy(buf, off, enemies[i], codec_version)
	if codec_version > 0:
		buf[off] = zc
		off += 1
		for i in zc:
			off = _pack_zone(buf, off, zones[i])
		buf[off] = rc
		off += 1
		for i in rc:
			off = _pack_root(buf, off, roots[i])
	return buf


static func unpack_snapshot(raw: PackedByteArray) -> Dictionary:
	if raw.size() < HEADER_SIZE or int(raw[0]) != Protocol.BinKind.SNAPSHOT:
		return {}
	var tick := int(raw[1]) | (int(raw[2]) << 8)
	var codec_version := (int(raw[3]) >> 4) & 0x0F
	var pc := int(raw[3]) & 0x0F
	var ec := int(raw[4])
	if codec_version > CODEC_VERSION:
		return {}
	var enemy_sz := _enemy_wire_bytes(codec_version)
	var need := HEADER_SIZE + pc * PLAYER_SIZE + ec * enemy_sz
	if raw.size() < need:
		return {}
	var off := HEADER_SIZE
	var players: Array = []
	for i in pc:
		var row: Dictionary = {}
		off = _unpack_player(raw, off, row)
		players.append(row)
	var enemies: Array = []
	for i in ec:
		var row: Dictionary = {}
		off = _unpack_enemy(raw, off, row, codec_version)
		enemies.append(row)
	var zones: Array = []
	var roots: Array = []
	if codec_version > 0 and raw.size() > off:
		var zc := int(raw[off])
		off += 1
		for i in mini(zc, MAX_ZONES_WIRE):
			if raw.size() < off + ZONE_WIRE_BYTES:
				break
			var zrow: Dictionary = {}
			off = _unpack_zone(raw, off, zrow)
			zones.append(zrow)
	if codec_version > 0 and raw.size() > off:
		var rc := int(raw[off])
		off += 1
		for i in mini(rc, MAX_ROOTS_WIRE):
			if raw.size() < off + ROOT_WIRE_BYTES:
				break
			var rrow: Dictionary = {}
			off = _unpack_root(raw, off, rrow)
			roots.append(rrow)
	var out := {"tick": tick, "codec_version": codec_version, "players": players, "enemies": enemies, "zones": zones, "roots": roots}
	if codec_version > 0 and raw.size() > off:
		var mc := mini(int(raw[off]), Protocol.MAX_PLAYERS)
		off += 1
		var mp_seats: Array = []
		for i in mc:
			if raw.size() < off + MP_SEAT_WIRE_BYTES:
				break
			mp_seats.append({"slot": int(raw[off]), "meter": int(raw[off + 1]), "spell_cd": int(raw[off + 2])})
			off += MP_SEAT_WIRE_BYTES
		out["mp_seats"] = mp_seats
		# MP fase 9c: optionele anim-staart (zie ANIM_WIRE_BYTES). Alleen na een volledig mp_seats-blok; de sleutel
		# "anim_seats" bestaat alleen als de host hem stuurde EN hij compleet is (oude host of afgekapt: geen sleutel =
		# 9b-gedrag op de gast). Rijen met een ongeldige slot worden overgeslagen.
		if mp_seats.size() == mc and raw.size() > off:
			var ac := int(raw[off])
			off += 1
			if ac <= Protocol.MAX_PLAYERS and raw.size() >= off + ac * ANIM_WIRE_BYTES:
				var anim_seats: Array = []
				for i in ac:
					var aslot := int(raw[off])
					if aslot < Protocol.MAX_PLAYERS:
						anim_seats.append(unpack_anim_bytes(aslot, int(raw[off + 1]), int(raw[off + 2])))
					off += ANIM_WIRE_BYTES
				out["anim_seats"] = anim_seats
	return out


static func _enemy_wire_bytes(codec_version: int) -> int:
	if codec_version <= 0:
		return Protocol.SNAPSHOT_ENEMY_BYTES_V0
	if codec_version <= 1:
		return Protocol.SNAPSHOT_ENEMY_BYTES_V1
	return Protocol.SNAPSHOT_ENEMY_BYTES_V2


## Down-staat zit in het bestaande flags-woord (11 bytes per speler, offset 9).
## Zie NetProtocol.FLAG_DOWN / FLAG_CHANNEL / FLAG_BLEED_DONE.
## Liggend: hoge byte = revive-voortgang 0..100. Staand: hoge byte = max_hp (1..255, som_arena.gd).
## Geen los veld, geen RUN_RESULT:
## dat pakket is van M3 en hoort niet in deze snapshot.
## 5b-2: in co-op draagt de `frame`-nibble (hoge 4 bits van byte 5, waarde 0..15) de MP-skill-FX-puls.
## 0 = rust, 1..5 = positie in de klasse-lijst (`cast_idx`) zolang de host FX_PULSE_TICKS aanhoudt.
## Dit is géén animatieframe van de held. Als later echte animatieframes over de draad moeten, deze
## nibble niet hergebruiken: voeg een apart veld/byte toe en bump de snapshot-protocolversie
## (`codec_version` in de snapshot-header).
static func _pack_player(buf: PackedByteArray, off: int, p: Dictionary) -> int:
	buf[off] = int(p.get("slot", 0)) & 0xFF
	_write_i16(buf, off + 1, int(p.get("x", 0)))
	_write_i16(buf, off + 3, int(p.get("y", 0)))
	var face := clampi(int(p.get("face", 0)), 0, 15)
	var frame := clampi(int(p.get("frame", 0)), 0, 15)
	buf[off + 5] = (face & 0x0F) | ((frame & 0x0F) << 4)
	_write_u16(buf, off + 6, int(p.get("hp", 0)))
	buf[off + 8] = clampi(int(p.get("mp", 0)), 0, 255)
	_write_u16(buf, off + 9, int(p.get("flags", 0)))
	return off + PLAYER_SIZE


static func _unpack_player(raw: PackedByteArray, off: int, out: Dictionary) -> int:
	out["slot"] = int(raw[off])
	out["x"] = _read_i16(raw, off + 1)
	out["y"] = _read_i16(raw, off + 3)
	var fb := int(raw[off + 5])
	out["face"] = fb & 0x0F
	out["frame"] = (fb >> 4) & 0x0F
	out["hp"] = _read_u16(raw, off + 6)
	out["mp"] = int(raw[off + 8])
	out["flags"] = _read_u16(raw, off + 9)
	return off + PLAYER_SIZE


static func _pack_enemy(buf: PackedByteArray, off: int, e: Dictionary, codec_version: int) -> int:
	buf[off] = int(e.get("idx", 0)) & 0xFF
	_write_i16(buf, off + 1, int(e.get("x", 0)))
	_write_i16(buf, off + 3, int(e.get("y", 0)))
	_write_u16(buf, off + 5, int(e.get("hp", 0)))
	buf[off + 7] = clampi(int(e.get("pose", 0)), 0, 255)
	buf[off + 8] = clampi(int(e.get("target_slot", 0)), 0, Protocol.MAX_PLAYERS - 1)
	var end := off + Protocol.SNAPSHOT_ENEMY_BYTES_V0
	if codec_version <= 0:
		return end
	buf[off + 9] = clampi(int(e.get("atk_id", 0)), 0, 255)
	buf[off + 10] = clampi(int(e.get("phase", 0)), 0, 255)
	buf[off + 11] = clampi(int(e.get("t", 0)), 0, 255)
	_write_i16(buf, off + 12, int(e.get("ox", 0)))
	_write_i16(buf, off + 14, int(e.get("oy", 0)))
	_write_i16(buf, off + 16, int(e.get("dir_x", 0)))
	_write_i16(buf, off + 18, int(e.get("dir_y", 0)))
	var end_v1 := off + Protocol.SNAPSHOT_ENEMY_BYTES_V1
	if codec_version <= 1:
		return end_v1
	buf[off + 20] = clampi(int(e.get("stg", 0)), 0, 255)
	return off + Protocol.SNAPSHOT_ENEMY_BYTES_V2


static func _unpack_enemy(raw: PackedByteArray, off: int, out: Dictionary, codec_version: int) -> int:
	out["idx"] = int(raw[off])
	out["x"] = _read_i16(raw, off + 1)
	out["y"] = _read_i16(raw, off + 3)
	out["hp"] = _read_u16(raw, off + 5)
	out["pose"] = int(raw[off + 7])
	out["target_slot"] = int(raw[off + 8])
	var end := off + Protocol.SNAPSHOT_ENEMY_BYTES_V0
	if codec_version <= 0:
		out["atk_id"] = 0
		out["phase"] = 0
		out["t"] = 0
		out["zones"] = []
		return end
	out["atk_id"] = int(raw[off + 9])
	out["phase"] = int(raw[off + 10])
	out["t"] = int(raw[off + 11])
	out["ox"] = _read_i16(raw, off + 12)
	out["oy"] = _read_i16(raw, off + 14)
	out["dir_x"] = _read_i16(raw, off + 16)
	out["dir_y"] = _read_i16(raw, off + 18)
	out["zones"] = []
	end = off + Protocol.SNAPSHOT_ENEMY_BYTES_V1
	if codec_version <= 1:
		out["stg"] = 0
		return end
	out["stg"] = int(raw[off + 20])
	end = off + Protocol.SNAPSHOT_ENEMY_BYTES_V2
	return end


static func _clamp_stick(v: float) -> int:
	return clampi(roundi(v * 127.0), -127, 127)


static func _unpack_stick(b: int) -> float:
	var s := b if b < 128 else b - 256
	return float(s) / 127.0


static func _write_i16(buf: PackedByteArray, off: int, v: int) -> void:
	var u := v if v >= 0 else 65536 + v
	buf[off] = u & 0xFF
	buf[off + 1] = (u >> 8) & 0xFF


static func _read_i16(buf: PackedByteArray, off: int) -> int:
	var u := int(buf[off]) | (int(buf[off + 1]) << 8)
	return u if u < 32768 else u - 65536


static func _write_u16(buf: PackedByteArray, off: int, v: int) -> void:
	var u := clampi(v, 0, 65535)
	buf[off] = u & 0xFF
	buf[off + 1] = (u >> 8) & 0xFF


static func _read_u16(buf: PackedByteArray, off: int) -> int:
	return int(buf[off]) | (int(buf[off + 1]) << 8)


static func _pack_zone(buf: PackedByteArray, off: int, z: Dictionary) -> int:
	buf[off] = clampi(int(z.get("owner_idx", 0)), 0, 255)
	_write_i16(buf, off + 1, int(z.get("ox", 0)))
	_write_i16(buf, off + 3, int(z.get("oy", 0)))
	buf[off + 5] = clampi(int(z.get("r", 0)), 0, 255)
	buf[off + 6] = clampi(int(z.get("ticks_left", 0)), 0, 255)
	buf[off + 7] = clampi(int(z.get("shape", 1)), 0, 255)
	return off + ZONE_WIRE_BYTES


static func _unpack_zone(raw: PackedByteArray, off: int, out: Dictionary) -> int:
	out["owner_idx"] = int(raw[off])
	out["ox"] = _read_i16(raw, off + 1)
	out["oy"] = _read_i16(raw, off + 3)
	out["r"] = int(raw[off + 5])
	out["ticks_left"] = int(raw[off + 6])
	out["shape"] = int(raw[off + 7])
	return off + ZONE_WIRE_BYTES


static func _pack_root(buf: PackedByteArray, off: int, r: Dictionary) -> int:
	buf[off] = clampi(int(r.get("slot", 0)), 0, Protocol.MAX_PLAYERS - 1)
	buf[off + 1] = clampi(int(r.get("root_ticks", 0)), 0, 255)
	buf[off + 2] = clampi(int(r.get("immune_ticks", 0)), 0, 255)
	return off + ROOT_WIRE_BYTES


static func _unpack_root(raw: PackedByteArray, off: int, out: Dictionary) -> int:
	out["slot"] = int(raw[off])
	out["root_ticks"] = int(raw[off + 1])
	out["immune_ticks"] = int(raw[off + 2])
	return off + ROOT_WIRE_BYTES


# --- protocol v2 (online). LAN-decode in NetProtocol blijft versie 1. -----------------

static func encode_v2(kind: int, body: Dictionary) -> PackedByteArray:
	if kind < Protocol.Kind.HELLO or kind > Protocol.Kind.COLO_STATE:
		return PackedByteArray()
	var raw := Protocol.encode(kind, body, Protocol.VERSION_ONLINE)
	if raw.is_empty() or raw.size() >= Protocol.MAX_ONLINE_PACKET_BYTES:
		return PackedByteArray()
	return raw


## Zelfde vorm als NetProtocol.decode. Alleen VERSION_ONLINE is compatible.
## Versie 1 (oude build) is leesbaar met reason VERSION, zodat de host REFUSE kan sturen.
static func decode_v2(raw: PackedByteArray) -> Dictionary:
	var fail := {
		"ok": false,
		"compatible": false,
		"version": 0,
		"kind": 0,
		"body": {},
		"reason": Protocol.Refuse.BAD_PACKET,
	}
	if raw.is_empty() or raw.size() >= Protocol.MAX_ONLINE_PACKET_BYTES:
		return fail
	var text := raw.get_string_from_utf8()
	if not text.begins_with("{"):
		return fail
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return fail
	var data: Dictionary = parsed
	if str(data.get("game", "")) != Protocol.GAME_ID:
		return fail
	var version := int(data.get("v", 0))
	var kind := int(data.get("kind", 0))
	var body_v: Variant = data.get("body", {})
	var body: Dictionary = body_v if body_v is Dictionary else {}
	if version != Protocol.VERSION_ONLINE:
		return {
			"ok": true,
			"compatible": false,
			"version": version,
			"kind": kind,
			"body": body,
			"reason": Protocol.Refuse.VERSION,
		}
	if kind < Protocol.Kind.HELLO or kind > Protocol.Kind.COLO_STATE or not (body_v is Dictionary):
		return fail
	return {
		"ok": true,
		"compatible": true,
		"version": version,
		"kind": kind,
		"body": body,
		"reason": Protocol.Refuse.NONE,
	}


static func look_to_wire(look: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(look)


static func look_from_wire(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text.strip_edges())


static func clean_online_name(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var ch := raw.substr(i, 1)
		if ch.unicode_at(0) < 32:
			continue
		out += ch
		if out.length() >= Protocol.ONLINE_NAME_MAX:
			break
	return out.strip_edges()


## Profiel of HELLO-body. look mag een dictionary, een blob of base64 zijn.
## {ok, uid, name, class_id, look}.
static func normalize_profile(profile: Dictionary) -> Dictionary:
	var uid := str(profile.get("uid", "")).strip_edges().to_lower()
	var name := clean_online_name(str(profile.get("name", "")))
	var class_id := str(profile.get("class", ""))
	var look := _coerce_look(profile.get("look", PackedByteArray()), class_id)
	var decoded := AvatarBlob.decode(look)
	if not _valid_uid(uid) or name == "" or not AvatarBlob.known_class(class_id):
		return {"ok": false}
	if not bool(decoded.get("ok", false)) or str(decoded.get("class_id", "")) != class_id:
		return {"ok": false}
	var out := {
		"ok": true,
		"uid": uid,
		"name": name,
		"class_id": class_id,
		"look": look,
	}
	# MP-split fase 5: stat-sleutel alleen als de afzender hem stuurt (additief in v2; host valideert).
	if profile.has("stat"):
		out["stat"] = MpStatKeyC.sanitize(class_id, profile["stat"])
	# P5 PR B: capability-lijst alleen als de afzender hem stuurt (additief; onbekende waarden vallen weg).
	if profile.has("caps"):
		var caps := sanitize_caps(profile["caps"])
		if not caps.is_empty():
			out["caps"] = caps
	# Fase 10: apart optioneel veld modes_v (alleen een geheel getal >= 1 telt; anders weg).
	var mv := sanitize_modes_v(profile.get(Protocol.MODES_FIELD, null))
	if mv > 0:
		out[Protocol.MODES_FIELD] = mv
	# Review #636: host-unlock-staat (alleen zinvol op de host-rij; de ontvanger leest hem alleen daar).
	if profile.has(Protocol.MODES_OPEN_FIELD):
		out[Protocol.MODES_OPEN_FIELD] = sanitize_modes_open(profile[Protocol.MODES_OPEN_FIELD])
	if profile.has(Protocol.COLO_OPEN_FIELD):
		out[Protocol.COLO_OPEN_FIELD] = sanitize_colo_open(profile[Protocol.COLO_OPEN_FIELD])
	return out


static func hello_body(norm: Dictionary) -> Dictionary:
	var look: PackedByteArray = norm.get("look", PackedByteArray())
	var body := {
		"uid": str(norm.get("uid", "")),
		"name": str(norm.get("name", "")),
		"class": str(norm.get("class_id", "")),
		"look": look_to_wire(look),
	}
	if norm.has("stat"):
		body["stat"] = (norm["stat"] as Dictionary).duplicate(true)
	# P5 PR B: deze build kent COLO_STATE en START_GAME.colo. Oude hosts negeren het veld.
	body["caps"] = LOCAL_CAPS.duplicate()
	# Fase 10: deze build start Normal/Hard echt. Apart veld, caps blijft ["colo"].
	body[Protocol.MODES_FIELD] = Protocol.MODES_V
	return body


static func read_hello_v2(body: Dictionary) -> Dictionary:
	return normalize_profile(body)


static func roster_body_from_slots(slots: Array) -> Dictionary:
	var roster: Array = []
	for row in slots:
		if not (row is Dictionary):
			continue
		var d: Dictionary = row
		var look: PackedByteArray = d.get("look", PackedByteArray())
		roster.append({
			"seat": int(d.get("seat", d.get("slot", -1))),
			"uid": str(d.get("uid", "")),
			"name": str(d.get("name", "")),
			"class": str(d.get("class", "")),
			"controller": str(d.get("wire_controller", d.get("controller", ""))),
			"look": look_to_wire(look),
		})
		if d.get("stat", null) is Dictionary:
			roster[roster.size() - 1]["stat"] = (d["stat"] as Dictionary).duplicate(true)
		var caps := sanitize_caps(d.get("caps", []))
		if not caps.is_empty():
			roster[roster.size() - 1]["caps"] = caps
		var mv := sanitize_modes_v(d.get(Protocol.MODES_FIELD, null))
		if mv > 0:
			roster[roster.size() - 1][Protocol.MODES_FIELD] = mv
		if d.has(Protocol.MODES_OPEN_FIELD):
			roster[roster.size() - 1][Protocol.MODES_OPEN_FIELD] = sanitize_modes_open(d[Protocol.MODES_OPEN_FIELD])
		if d.has(Protocol.COLO_OPEN_FIELD):
			roster[roster.size() - 1][Protocol.COLO_OPEN_FIELD] = sanitize_colo_open(d[Protocol.COLO_OPEN_FIELD])
	return {"roster": roster}


## {ok, seats: [{seat, uid, name, class_id, controller, look}]}.
static func read_roster_v2(body: Dictionary) -> Dictionary:
	var raw_v: Variant = body.get("roster", null)
	if not (raw_v is Array):
		return {"ok": false, "seats": []}
	var raw: Array = raw_v
	if raw.size() > Protocol.MAX_PLAYERS:
		return {"ok": false, "seats": []}
	var seats: Array = []
	var seen_seat := {}
	var seen_uid := {}
	for item in raw:
		if not (item is Dictionary):
			return {"ok": false, "seats": []}
		var row: Dictionary = item
		if not _is_number(row.get("seat", null)):
			return {"ok": false, "seats": []}
		var seat := int(row.get("seat", -1))
		if not _seat_ok(seat) or seen_seat.has(seat):
			return {"ok": false, "seats": []}
		var ctrl := str(row.get("controller", ""))
		if ctrl != Protocol.CTRL_LOCAL and ctrl != Protocol.CTRL_REMOTE and ctrl != Protocol.CTRL_AI:
			return {"ok": false, "seats": []}
		var norm := normalize_profile(row)
		if not bool(norm.get("ok", false)):
			return {"ok": false, "seats": []}
		var uid := str(norm.get("uid", ""))
		if seen_uid.has(uid):
			return {"ok": false, "seats": []}
		seen_seat[seat] = true
		seen_uid[uid] = true
		seats.append({
			"seat": seat,
			"uid": uid,
			"name": str(norm.get("name", "")),
			"class_id": str(norm.get("class_id", "")),
			"controller": ctrl,
			"look": norm.get("look", PackedByteArray()),
		})
		if norm.has("stat"):
			seats[seats.size() - 1]["stat"] = norm["stat"]
		if norm.has("caps"):
			seats[seats.size() - 1]["caps"] = norm["caps"]
		if norm.has(Protocol.MODES_FIELD):
			seats[seats.size() - 1][Protocol.MODES_FIELD] = norm[Protocol.MODES_FIELD]
		# Review #636 ronde 2: modes_open hoort alleen op de host-rij (wire "local"); op andere rijen al bij het parsen weg.
		if ctrl == Protocol.CTRL_LOCAL and norm.has(Protocol.MODES_OPEN_FIELD):
			seats[seats.size() - 1][Protocol.MODES_OPEN_FIELD] = norm[Protocol.MODES_OPEN_FIELD]
		# Fase 12 PR C: colo_open idem, alleen op de host-rij.
		if ctrl == Protocol.CTRL_LOCAL and norm.has(Protocol.COLO_OPEN_FIELD):
			seats[seats.size() - 1][Protocol.COLO_OPEN_FIELD] = norm[Protocol.COLO_OPEN_FIELD]
	return {"ok": true, "seats": seats}


## Gast ziet de eigen stoel als local; ai blijft ai; de rest is remote.
static func view_controller(wire: String, seat: int, local_seat: int) -> String:
	if wire == Protocol.CTRL_AI:
		return Protocol.CTRL_AI
	if local_seat != Protocol.NO_SLOT and seat == local_seat:
		return Protocol.CTRL_LOCAL
	return Protocol.CTRL_REMOTE


static func encode_ready(seat: int, ready: bool) -> PackedByteArray:
	if not _seat_ok(seat):
		return PackedByteArray()
	return encode_v2(KIND_READY, {"seat": seat, "ready": ready})


static func read_ready(body: Dictionary) -> Dictionary:
	if not _seat_field(body) or not (body.get("ready", null) is bool):
		return {"ok": false}
	return {"ok": true, "seat": int(body["seat"]), "ready": bool(body["ready"])}


static func encode_sim_select(sim: String, mode: String) -> PackedByteArray:
	if sim != SIM_ID or not MODES.has(mode):
		return PackedByteArray()
	return encode_v2(KIND_SIM_SELECT, {"sim": sim, "mode": mode})


static func read_sim_select(body: Dictionary) -> Dictionary:
	var sim := str(body.get("sim", ""))
	var mode := str(body.get("mode", ""))
	if sim != SIM_ID or not MODES.has(mode):
		return {"ok": false}
	return {"ok": true, "sim": sim, "mode": mode}


static func encode_run_result(floors: int, kills: int, revives: int, mode: String) -> PackedByteArray:
	if floors < 0 or kills < 0 or revives < 0 or not MODES.has(mode):
		return PackedByteArray()
	return encode_v2(KIND_RUN_RESULT, {
		"floors": floors,
		"kills": kills,
		"revives": revives,
		"mode": mode,
	})


static func read_run_result(body: Dictionary) -> Dictionary:
	if not MODES.has(str(body.get("mode", ""))):
		return {"ok": false}
	if not _nonneg(body, "floors") or not _nonneg(body, "kills") or not _nonneg(body, "revives"):
		return {"ok": false}
	return {
		"ok": true,
		"floors": int(body["floors"]),
		"kills": int(body["kills"]),
		"revives": int(body["revives"]),
		"mode": str(body["mode"]),
	}


static func encode_reward_bundle(uid: String, session_id: int, host_tick: int, profile_exp: int, unlocks: Array, grant_key: String = "") -> PackedByteArray:
	if not _valid_uid(uid.to_lower()) or session_id < 0 or host_tick < 0 or profile_exp < 0:
		return PackedByteArray()
	if unlocks.size() > UNLOCK_MAX:
		return PackedByteArray()
	if grant_key != "" and not valid_grant_key(grant_key):
		return PackedByteArray()
	var clean: Array = []
	for item in unlocks:
		var token := str(item)
		if not _token(token):
			return PackedByteArray()
		clean.append(token)
	var body := {
		"uid": uid.to_lower(),
		"session_id": session_id,
		"host_tick": host_tick,
		"profile_exp": profile_exp,
		"unlocks": clean,
	}
	if grant_key != "":
		body["grant_key"] = grant_key
	return encode_v2(KIND_REWARD_BUNDLE, body)


static func read_reward_bundle(body: Dictionary) -> Dictionary:
	var uid := str(body.get("uid", "")).to_lower()
	if not _valid_uid(uid):
		return {"ok": false}
	if not _nonneg(body, "session_id") or not _nonneg(body, "host_tick") or not _nonneg(body, "profile_exp"):
		return {"ok": false}
	var unlocks_v: Variant = body.get("unlocks", null)
	if not (unlocks_v is Array):
		return {"ok": false}
	var unlocks: Array = unlocks_v
	if unlocks.size() > UNLOCK_MAX:
		return {"ok": false}
	var clean: Array[String] = []
	for item in unlocks:
		if not (item is String) or not _token(str(item)):
			return {"ok": false}
		clean.append(str(item))
	var grant_key := ""
	if body.has("grant_key"):
		grant_key = str(body.get("grant_key", ""))
		if not valid_grant_key(grant_key):
			return {"ok": false}
	return {
		"ok": true,
		"uid": uid,
		"session_id": int(body["session_id"]),
		"host_tick": int(body["host_tick"]),
		"profile_exp": int(body["profile_exp"]),
		"unlocks": clean,
		"grant_key": grant_key,
	}


static func valid_grant_key(key: String) -> bool:
	if key.length() != GRANT_KEY_LEN or not key.begins_with("g"):
		return false
	for i in range(1, GRANT_KEY_LEN):
		var c := key.unicode_at(i)
		var hex := (c >= 48 and c <= 57) or (c >= 97 and c <= 102)
		if not hex:
			return false
	return true


static func encode_reward_ack(grant_key: String) -> PackedByteArray:
	if not valid_grant_key(grant_key):
		return PackedByteArray()
	return encode_v2(KIND_REWARD_ACK, {"grant_key": grant_key})


static func read_reward_ack(body: Dictionary) -> Dictionary:
	var key := str(body.get("grant_key", ""))
	if not valid_grant_key(key):
		return {"ok": false}
	return {"ok": true, "grant_key": key}


static func encode_host_paused(paused: bool) -> PackedByteArray:
	return encode_v2(KIND_HOST_PAUSED, {"paused": paused})


static func read_host_paused(body: Dictionary) -> Dictionary:
	if not (body.get("paused", null) is bool):
		return {"ok": false}
	return {"ok": true, "paused": bool(body["paused"])}


static func emote_body(seat: int, emote_id: int) -> Dictionary:
	return {"seat": seat, "emote_id": emote_id}


static func encode_emote(seat: int, emote_id: int) -> PackedByteArray:
	if not _seat_ok(seat) or not EmoteTable.valid_id(emote_id):
		return PackedByteArray()
	return encode_v2(KIND_EMOTE, emote_body(seat, emote_id))


static func read_emote(body: Dictionary) -> Dictionary:
	if not _seat_field(body) or not _is_number(body.get("emote_id", null)):
		return {"ok": false}
	var emote_id := int(body.get("emote_id", -1))
	if not EmoteTable.valid_id(emote_id):
		return {"ok": false}
	return {"ok": true, "seat": int(body["seat"]), "emote_id": emote_id}


static func encode_vote(seat: int, choice: int) -> PackedByteArray:
	if not _seat_ok(seat) or choice < 0 or choice > VOTE_CHOICE_MAX:
		return PackedByteArray()
	return encode_v2(KIND_VOTE, {"seat": seat, "choice": choice})


static func read_vote(body: Dictionary) -> Dictionary:
	if not _seat_field(body) or not _is_number(body.get("choice", null)):
		return {"ok": false}
	var choice := int(body.get("choice", -1))
	if choice < 0 or choice > VOTE_CHOICE_MAX:
		return {"ok": false}
	return {"ok": true, "seat": int(body["seat"]), "choice": choice}


static func _coerce_look(v: Variant, class_id: String) -> PackedByteArray:
	if v is PackedByteArray:
		return v
	if v is String:
		return look_from_wire(str(v))
	if v is Dictionary:
		var d: Dictionary = (v as Dictionary).duplicate()
		if str(d.get("class", "")) == "":
			d["class"] = class_id
		return AvatarBlob.encode(d)
	return PackedByteArray()


static func _valid_uid(uid: String) -> bool:
	if uid.length() != Protocol.UID_HEX_LEN:
		return false
	for i in uid.length():
		var c := uid.unicode_at(i)
		var hex := (c >= 48 and c <= 57) or (c >= 97 and c <= 102)
		if not hex:
			return false
	return true


static func _token(text: String) -> bool:
	if text == "" or text.length() > UNLOCK_TOKEN_MAX:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 97 and c <= 122) or c == 95
		if not ok:
			return false
	return true


static func _seat_ok(seat: int) -> bool:
	return seat >= 0 and seat < Protocol.MAX_PLAYERS


static func _seat_field(body: Dictionary) -> bool:
	return _is_number(body.get("seat", null)) and _seat_ok(int(body.get("seat", -1)))


static func _is_number(v: Variant) -> bool:
	return v is int or v is float


static func _nonneg(body: Dictionary, key: String) -> bool:
	var v: Variant = body.get(key, null)
	if not _is_number(v):
		return false
	var n := int(v)
	return n >= 0 and float(v) == float(n)

# --- P5 Colosseum (PR A: alleen codec, nog niets verstuurd) ----------------------------

const COLO_PHASES: Array[String] = ["wave", "pause", "done"]
const COLO_WAVE_MAX := 10
const COLO_LEFT_MAX := 999


## START_GAME-body van een circuit: gewone run-velden + optioneel "colo": 1 (floor blijft 1).
## Een build zonder dit veld negeert het en start een dungeon: de host moet dus eerst weten dat
## elke gast het kent (PR B, capability), anders niet starten.
static func colo_start_body(seed_value: int, mode: String) -> Dictionary:
	return {"seed": seed_value, "mode": mode, "floor": 1, "colo": 1}


## {ok, colo, mode, seed}. Zonder (geldig) colo-veld: colo=false, de dungeon-regels gelden.
static func read_colo_start(body: Dictionary) -> Dictionary:
	var mode := str(body.get("mode", ""))
	var flag: Variant = body.get("colo", 0)
	var is_colo := _whole(flag) and int(flag) == 1 and MODES.has(mode)
	return {"ok": true, "colo": is_colo, "mode": mode, "seed": int(body.get("seed", 0)) if _whole(body.get("seed", 0)) else 0}


## COLO_STATE-body: w = golf 1..10, ph = wave|pause|done, left = seconden pauze of vijanden over,
## paid = uitbetaalde golven, seals = bits 0..7 (No Down / Control / Tank), boss = baas leeft.
static func colo_state_body(wave: int, phase: String, left: int, paid: Array, seals: int, boss: bool) -> Dictionary:
	return {"w": wave, "ph": phase, "left": left, "paid": paid.duplicate(), "seals": seals, "boss": 1 if boss else 0}


static func encode_colo_state(wave: int, phase: String, left: int, paid: Array, seals: int, boss: bool) -> PackedByteArray:
	if read_colo_state(colo_state_body(wave, phase, left, paid, seals, boss)).get("ok", false) != true:
		return PackedByteArray()
	return encode_v2(KIND_COLO_STATE, colo_state_body(wave, phase, left, paid, seals, boss))


## Strikte validatie (de gast vertrouwt niets): {ok, w, ph, left, paid, seals, boss}.
static func read_colo_state(body: Dictionary) -> Dictionary:
	var fail := {"ok": false}
	for key in ["w", "left", "seals", "boss"]:
		if not _whole(body.get(key, null)):
			return fail
	var w := int(body["w"])
	var phase := str(body.get("ph", ""))
	var left := int(body["left"])
	var seals := int(body["seals"])
	var boss := int(body["boss"])
	if w < 1 or w > COLO_WAVE_MAX or not COLO_PHASES.has(phase) or left < 0 or left > COLO_LEFT_MAX \
			or seals < 0 or seals > 7 or (boss != 0 and boss != 1):
		return fail
	var paid_v: Variant = body.get("paid", null)
	if not (paid_v is Array) or (paid_v as Array).size() > COLO_WAVE_MAX:
		return fail
	var paid: Array = []
	for x in paid_v:
		if not _whole(x) or int(x) < 1 or int(x) > COLO_WAVE_MAX or paid.has(int(x)):
			return fail
		paid.append(int(x))
	var out := {"ok": true, "w": w, "ph": phase, "left": left, "paid": paid, "seals": seals, "boss": boss == 1}
	# PR B: optionele spawn-staart. Aanwezig maar ongeldig = hele pakket ongeldig.
	if body.has("sp"):
		var sp := read_colo_spawn(body["sp"])
		if not bool(sp.get("ok", false)):
			return fail
		out["sp"] = sp
	return out


## Heel getal (JSON levert floats): 3 en 3.0 ja, 3.5 nee.
static func _whole(v: Variant) -> bool:
	return (v is int) or (v is float and is_finite(v) and float(int(v)) == v)


# --- P5 Colosseum PR B: capability en spawn-staart ---------------------------------------

## Wat deze build kan. Alleen bekende waarden gaan over de draad.
const LOCAL_CAPS: Array[String] = ["colo"]
const KNOWN_CAPS: Array[String] = ["colo"]
const CAPS_MAX := 8


## Lijst van bekende, unieke capability-strings (max CAPS_MAX). Alles anders valt weg.
static func sanitize_caps(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw is Array):
		return out
	for v in raw:
		if out.size() >= CAPS_MAX:
			break
		if not (v is String):
			continue
		var c := (v as String).strip_edges().to_lower()
		if KNOWN_CAPS.has(c) and not out.has(c):
			out.append(c)
	return out


static func has_cap(row: Dictionary, cap: String) -> bool:
	return sanitize_caps(row.get("caps", [])).has(cap)


## Max tegels per batch in de spawn-staart (= max levend).
const COLO_SPAWN_MAX := 8
const COLO_SPAWN_INDEX_MAX := 63
const COLO_TILE_MAX := 255


## Optionele spawn-staart "sp" van COLO_STATE: {alive: [spawn-index...], t: [[x,y]...]} (even lang).
## alive = spawn-indexen van de huidige golf die op de host leven, oplopend (= volgorde van
## SomArena._enemy_order); t = hun spawntegel. Zelfstandig: een gast die laat laadt of een pakket mist,
## spawnt wat ontbreekt en ruimt op wat niet meer leeft. {ok, alive, tiles} of {ok: false}.
static func read_colo_spawn(raw: Variant) -> Dictionary:
	var fail := {"ok": false}
	if not (raw is Dictionary):
		return fail
	var d: Dictionary = raw
	var t_v: Variant = d.get("t", null)
	var a_v: Variant = d.get("alive", null)
	if not (t_v is Array) or not (a_v is Array):
		return fail
	if (a_v as Array).size() > COLO_SPAWN_MAX or (t_v as Array).size() != (a_v as Array).size():
		return fail
	var alive: Array = []
	var last := -1
	for v in a_v:
		if not _whole(v) or int(v) <= last or int(v) > COLO_SPAWN_INDEX_MAX:
			return fail
		last = int(v)
		alive.append(last)
	var tiles: Array = []
	for p in t_v:
		if not (p is Array) or (p as Array).size() != 2 or not _whole(p[0]) or not _whole(p[1]):
			return fail
		var x := int(p[0])
		var y := int(p[1])
		if x < 0 or y < 0 or x > COLO_TILE_MAX or y > COLO_TILE_MAX:
			return fail
		tiles.append(Vector2i(x, y))
	return {"ok": true, "alive": alive, "tiles": tiles}


static func colo_spawn_body(alive: Array, tiles: Array) -> Dictionary:
	var t: Array = []
	for p in tiles:
		var v: Vector2i = p
		t.append([v.x, v.y])
	return {"alive": alive.duplicate(), "t": t}


# --- MP fase 10: apart optioneel veld modes_v (geen caps-wijziging) -------------------------

const MODES_V_MAX := 255


## Geheel getal 1..MODES_V_MAX; al het andere = 0 (= niet aangekondigd).
static func sanitize_modes_v(raw: Variant) -> int:
	if not _whole(raw):
		return 0
	var n := int(raw)
	return n if n >= 1 and n <= MODES_V_MAX else 0


## Kondigt deze lobby-rij fase 10 (Normal/Hard echt starten) aan? Bewust >= MODES_V (niet ==): modes_v is een
## feature-niveau en elk hoger niveau is een achterwaarts-compatibele superset (Protocol.MODES_FIELD). Zo blijft
## een latere v2-gast startbaar voor deze host; iets brekends krijgt een nieuw veld.
static func has_modes(row: Dictionary) -> bool:
	return sanitize_modes_v(row.get(Protocol.MODES_FIELD, null)) >= Protocol.MODES_V


## Fase 12 PR C: Colosseum-unlock-lijst van de host. Alleen "easy"/"normal"/"hard", geen dubbele, vaste volgorde.
static func sanitize_colo_open(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw is Array):
		return out
	for m in ["easy", "normal", "hard"]:
		if (raw as Array).has(m):
			out.append(m)
	return out


## Review #636: host-unlock-lijst. Alleen "normal"/"hard", geen dubbele, in vaste volgorde. Al het andere valt weg.
static func sanitize_modes_open(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw is Array):
		return out
	for m in ["normal", "hard"]:
		if (raw as Array).has(m):
			out.append(m)
	return out

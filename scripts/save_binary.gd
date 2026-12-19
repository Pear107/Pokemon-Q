extends RefCounted

## 原版《宝可梦 绿宝石》128 KiB Flash 存档（BPEE）二进制互通与加密实现。
## 依据 /tmp/pokeemerald：
##   include/save.h / src/save.c：32 扇区 × 0x1000（3968 数据 + 128 页脚），
##     Slot1 0–13 / Slot2 14–27（SaveBlock2 0、SaveBlock1 1–4、PokemonStorage 5–13），
##     28–29 HallOfFame、30 Trainer Hill、31 Recorded Battle；
##     页脚 id(u16) @0xFF4、checksum(u16) @0xFF6、signature(0x08012025) @0xFF8、counter(u32) @0xFFC；
##     CalculateChecksum 按小端 u32 累加折半 u16；
##   src/load_save.c / money.c / coins.c / item.c / overworld.c / berry_powder.c：
##     SaveBlock2.encryptionKey 与 XOR 加密字段（money u32 / coins u16 / 背包数量 u16 /
##     gameStats u32 / 树果粉 u32）；
##   src/pokemon.c：BoxPokemon 80B / Pokemon 100B、personality ^ otId 加密的 4×12B 子结构、
##     子结构按 personality % 24 排列、校验和为子结构 u16 和；
##   src/hall_of_fame.c：HallOfFameTeam[50] × 6 × 20B（sector 28–29，id=校验和）。
## 另有 data/charmap.json（GBA 文本）、data/save_constants.json（flags/vars/gameStats/trainers/maps）、
## data/items.json / data/names.json / data/pokemon.json / data/moves.json。
## 说明：SaveBlock1 中本作未建模的系统字段（秘密基地、树果、TV、装饰、邮件等）以 0 填充；
## 对应本作扩展系统状态不跨越卡带边界（仅核心进度、队伍、PC、背包、图鉴、旗标/变量、殿堂）。

const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleCalc = preload("res://scripts/battle_calc.gd")

const SAVE_FILE_SIZE := 0x20000
const SECTOR_DATA_SIZE := 3968
const SECTOR_SIZE := 4096
const SECTOR_SIGNATURE := 0x08012025
const NUM_SECTORS_PER_SLOT := 14
const NUM_SAVE_SLOTS := 2
const NUM_SECTORS := 32
const SB2_SIZE := 0xF2C
const SB1_SIZE := 0x3D88
const STORAGE_SIZE := 0x83D0
const BOX_COUNT := 14
const BOX_SIZE := 30
const BOX_MON_SIZE := 80
const PARTY_MON_SIZE := 100
const HOF_TEAM_COUNT := 50
const HOF_TEAM_SIZE := 6
const HOF_MON_SIZE := 20
const HOF_BYTES := SECTOR_DATA_SIZE * 2
const DEX_FLAG_BYTES := 52
const VARS_START := 0x4000
const VARS_COUNT := 256
const TRAINER_FLAGS_START := 0x500
const GAME_STATS_COUNT := 64

const BAG_LAYOUT := [
	{"pocket": "items", "off": 0x560, "cap": 30},
	{"pocket": "key", "off": 0x5D8, "cap": 30},
	{"pocket": "balls", "off": 0x650, "cap": 16},
	{"pocket": "tmhm", "off": 0x690, "cap": 64},
	{"pocket": "berries", "off": 0x790, "cap": 46},
]

## GetSubstruct: 下标 = personality % 24，值 = [type0 物理槽, type1, type2, type3]
const SUBSTRUCT_ORDER := [
	[0, 1, 2, 3], [0, 1, 3, 2], [0, 2, 1, 3], [0, 3, 1, 2], [0, 2, 3, 1], [0, 3, 2, 1],
	[1, 0, 2, 3], [1, 0, 3, 2], [2, 0, 1, 3], [3, 0, 1, 2], [2, 0, 3, 1], [3, 0, 2, 1],
	[1, 2, 0, 3], [1, 3, 0, 2], [2, 1, 0, 3], [3, 1, 0, 2], [2, 3, 0, 1], [3, 2, 0, 1],
	[1, 2, 3, 0], [1, 3, 2, 0], [2, 1, 3, 0], [3, 1, 2, 0], [2, 3, 1, 0], [3, 2, 1, 0],
]

## 原版缎带位定义（struct PokemonSubstruct3 的 ribbons u32）
const SINGLE_RIBBONS := {
	"CHAMPION_RIBBON": 15, "WINNING_RIBBON": 16, "VICTORY_RIBBON": 17, "ARTIST_RIBBON": 18,
	"EFFORT_RIBBON": 19, "MARINE_RIBBON": 20, "LAND_RIBBON": 21, "SKY_RIBBON": 22,
	"COUNTRY_RIBBON": 23, "NATIONAL_RIBBON": 24, "EARTH_RIBBON": 25, "WORLD_RIBBON": 26,
}
const CONTEST_CATS := ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]
const CONTEST_RANKS := ["NORMAL", "SUPER", "HYPER", "MASTER"]

static var _data_cache: Dictionary = {}

# ---------------------------------------------------------------------------
# 字节读写（Array 缓冲，确保按引用修改）
# ---------------------------------------------------------------------------
static func _new_buf(n: int) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(0)
	return a

static func _w8(b: Array, o: int, v: int) -> void:
	b[o] = int(v) & 0xFF

static func _w16(b: Array, o: int, v: int) -> void:
	var x := int(v) & 0xFFFF
	b[o] = x & 0xFF
	b[o + 1] = (x >> 8) & 0xFF

static func _w32(b: Array, o: int, v: int) -> void:
	var x := int(v) & 0xFFFFFFFF
	b[o] = x & 0xFF
	b[o + 1] = (x >> 8) & 0xFF
	b[o + 2] = (x >> 16) & 0xFF
	b[o + 3] = (x >> 24) & 0xFF

static func _r8(b: Array, o: int) -> int:
	return int(b[o]) & 0xFF

static func _r16(b: Array, o: int) -> int:
	return (int(b[o]) & 0xFF) | ((int(b[o + 1]) & 0xFF) << 8)

static func _r32(b: Array, o: int) -> int:
	return (int(b[o]) & 0xFF) | ((int(b[o + 1]) & 0xFF) << 8) | ((int(b[o + 2]) & 0xFF) << 16) | ((int(b[o + 3]) & 0xFF) << 24)

static func _copy_to(dst: Array, doff: int, src: Array, soff: int, n: int) -> void:
	for i in range(n):
		dst[doff + i] = int(src[soff + i]) & 0xFF

# ---------------------------------------------------------------------------
# 数据表
# ---------------------------------------------------------------------------
static func _read_json(path: String):
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)

static func _data() -> Dictionary:
	if not _data_cache.is_empty():
		return _data_cache
	var d := {
		"chars": {}, "decode": {}, "species_ids": {}, "species_by_id": {},
		"natdex_by_species": {}, "species_by_natdex": {},
		"moves": {}, "moves_by_id": {}, "move_pp": {},
		"item_id": {}, "item_key": {}, "item_pocket": {}, "item_name": {},
		"flags": {}, "flag_names": {}, "vars": {}, "var_names": {},
		"game_stats": {}, "trainers": {}, "trainer_by_id": {}, "maps": {}, "map_by_gn": {},
	}
	var cm = _read_json("res://data/charmap.json")
	if cm is Dictionary:
		var chars_v = (cm as Dictionary).get("chars", {})
		if chars_v is Dictionary:
			for ch in (chars_v as Dictionary).keys():
				var hx := str((chars_v as Dictionary)[ch])
				if hx.length() <= 2 and hx.is_valid_hex_number(false):
					var code := hx.hex_to_int() & 0xFF
					(d["chars"] as Dictionary)[str(ch)] = code
					(d["decode"] as Dictionary)[code] = str(ch)
	var names = _read_json("res://data/names.json")
	if names is Dictionary:
		var nd := names as Dictionary
		var sps_v = nd.get("species", {})
		if sps_v is Dictionary:
			for sp in (sps_v as Dictionary).keys():
				var rec = (sps_v as Dictionary)[sp]
				if rec is Dictionary:
					var sid := int((rec as Dictionary).get("id", 0))
					if sid > 0:
						(d["species_ids"] as Dictionary)[str(sp).to_upper()] = sid
						if not (d["species_by_id"] as Dictionary).has(sid):
							(d["species_by_id"] as Dictionary)[sid] = str(sp).to_upper()
		var mvs_v = nd.get("moves", {})
		if mvs_v is Dictionary:
			for mv in (mvs_v as Dictionary).keys():
				var mrec = (mvs_v as Dictionary)[mv]
				if mrec is Dictionary:
					var mid := int((mrec as Dictionary).get("id", 0))
					if mid > 0:
						var mn := str(mv).to_upper().replace("MOVE_", "")
						(d["moves"] as Dictionary)[mn] = mid
						(d["moves_by_id"] as Dictionary)[mid] = mn
	var pkm = _read_json("res://data/pokemon.json")
	if pkm is Dictionary:
		var spv = (pkm as Dictionary).get("species", {})
		if spv is Dictionary:
			for sp in (spv as Dictionary).keys():
				var rec2 = (spv as Dictionary)[sp]
				if rec2 is Dictionary:
					var nat := int((rec2 as Dictionary).get("national_dex", 0))
					if nat > 0:
						var sn := str(sp).to_upper()
						(d["natdex_by_species"] as Dictionary)[sn] = nat
						if not (d["species_by_natdex"] as Dictionary).has(nat):
							(d["species_by_natdex"] as Dictionary)[nat] = sn
	var mvd = _read_json("res://data/moves.json")
	if mvd is Dictionary:
		var mm = (mvd as Dictionary).get("moves", {})
		if mm is Dictionary:
			for mk in (mm as Dictionary).keys():
				var mr = (mm as Dictionary)[mk]
				if mr is Dictionary:
					(d["move_pp"] as Dictionary)[str(mk).to_upper()] = int((mr as Dictionary).get("pp", 0))
	var itd = _read_json("res://data/items.json")
	if itd is Dictionary:
		var items_v = (itd as Dictionary).get("items", {})
		if items_v is Dictionary:
			(d["item_id"] as Dictionary)["NONE"] = 0
			(d["item_key"] as Dictionary)[0] = "ITEM_NONE"
			for ik in (items_v as Dictionary).keys():
				var ir = (items_v as Dictionary)[ik]
				if not (ir is Dictionary):
					continue
				var iid := int((ir as Dictionary).get("id", 0))
				var ikey := str(ik).to_upper()
				var canon := "ITEM_" + ikey
				var tmv := str((ir as Dictionary).get("tm_move", ""))
				if ikey.begins_with("TM") and tmv != "":
					canon = "ITEM_TM_" + tmv.to_upper()
				elif ikey.begins_with("HM") and tmv != "":
					canon = "ITEM_HM_" + tmv.to_upper()
				(d["item_id"] as Dictionary)[ikey] = iid
				(d["item_id"] as Dictionary)[canon.substr(5)] = iid
				if tmv != "":
					(d["item_id"] as Dictionary)["TM_" + tmv.to_upper()] = iid
					(d["item_id"] as Dictionary)["HM_" + tmv.to_upper()] = iid
				(d["item_key"] as Dictionary)[iid] = canon
				(d["item_pocket"] as Dictionary)[iid] = str((ir as Dictionary).get("pocket", "items"))
				(d["item_name"] as Dictionary)[iid] = str((ir as Dictionary).get("name", ikey))
	var sc = _read_json("res://data/save_constants.json")
	if sc is Dictionary:
		var scd := sc as Dictionary
		var fl = scd.get("flags", {})
		if fl is Dictionary:
			for k in (fl as Dictionary).keys():
				var v := int((fl as Dictionary)[k])
				(d["flags"] as Dictionary)[str(k)] = v
				if not (d["flag_names"] as Dictionary).has(v):
					(d["flag_names"] as Dictionary)[v] = str(k)
		var vs = scd.get("vars", {})
		if vs is Dictionary:
			for k2 in (vs as Dictionary).keys():
				var v2 := int((vs as Dictionary)[k2])
				(d["vars"] as Dictionary)[str(k2)] = v2
				(d["var_names"] as Dictionary)[v2] = str(k2)
		var gs2 = scd.get("game_stats", {})
		if gs2 is Dictionary:
			for k3 in (gs2 as Dictionary).keys():
				(d["game_stats"] as Dictionary)[str(k3)] = int((gs2 as Dictionary)[k3])
		var tr = scd.get("trainers", {})
		if tr is Dictionary:
			for k4 in (tr as Dictionary).keys():
				var v4 := int((tr as Dictionary)[k4])
				(d["trainers"] as Dictionary)[str(k4)] = v4
				if not (d["trainer_by_id"] as Dictionary).has(v4):
					(d["trainer_by_id"] as Dictionary)[v4] = str(k4)
		var mp = scd.get("maps", {})
		if mp is Dictionary:
			for k5 in (mp as Dictionary).keys():
				var mv5 = (mp as Dictionary)[k5]
				if mv5 is Dictionary:
					var grp := int((mv5 as Dictionary).get("group", 0))
					var num := int((mv5 as Dictionary).get("num", 0))
					(d["maps"] as Dictionary)[str(k5)] = {"group": grp, "num": num}
					(d["map_by_gn"] as Dictionary)[(grp << 8) | num] = str(k5)
	_data_cache = d
	return d

# ---------------------------------------------------------------------------
# GBA 文本编解码
# ---------------------------------------------------------------------------
static func encode_gba_name(text: String, max_len: int, with_eos: bool = true) -> Array:
	var d := _data()
	var chars: Dictionary = d["chars"] as Dictionary
	var out: Array = []
	var up := text
	for i in range(up.length()):
		if out.size() >= max_len:
			break
		var ch := up[i]
		var code := 0
		if chars.has(ch):
			code = int(chars[ch])
		elif ch == " ":
			code = 0
		if code > 0xFF:
			code = 0
		out.append(code)
	if with_eos and out.size() < max_len:
		out.append(0xFF)
	while out.size() < max_len:
		out.append(0)
	return out

static func decode_gba_name(buf: Array, off: int, max_len: int) -> String:
	var d := _data()
	var dec: Dictionary = d["decode"] as Dictionary
	var s := ""
	for i in range(max_len):
		var b := _r8(buf, off + i)
		if b == 0xFF or b == 0:
			break
		if dec.has(b):
			s += str(dec[b])
	return s

# ---------------------------------------------------------------------------
# 道具 / 物种 / 招式工具
# ---------------------------------------------------------------------------
static func resolve_item_id(raw: String) -> int:
	var d := _data()
	var key := raw.strip_edges().to_upper()
	if key.begins_with("ITEM_"):
		key = key.substr(5)
	if key == "" or key == "NONE" or key == "0":
		return 0
	var m: Dictionary = d["item_id"] as Dictionary
	if m.has(key):
		return int(m[key])
	return 0

static func item_key_from_id(id: int) -> String:
	var d := _data()
	var m: Dictionary = d["item_key"] as Dictionary
	if m.has(id):
		return str(m[id])
	return "ITEM_NONE"

static func _encode_mon_ribbon_word(mon: Dictionary) -> int:
	var word := 0
	var ribs = mon.get("ribbons", [])
	var set_ribs: Dictionary = {}
	if ribs is Array:
		for r in (ribs as Array):
			set_ribs[str(r).to_upper()] = true
	for ci in range(CONTEST_CATS.size()):
		var cat := str(CONTEST_CATS[ci])
		var val := 0
		for ri in range(CONTEST_RANKS.size()):
			var rn := "%s_RIBBON_%s" % [cat, CONTEST_RANKS[ri]]
			if set_ribs.has(rn):
				val = ri + 1
		word |= (val & 0x7) << (ci * 3)
	for rn2 in SINGLE_RIBBONS.keys():
		if set_ribs.has(str(rn2)):
			word |= 1 << int(SINGLE_RIBBONS[rn2])
	return word & 0xFFFFFFFF

static func _decode_ribbons(word: int) -> Array:
	var out: Array = []
	for ci in range(CONTEST_CATS.size()):
		var val := (word >> (ci * 3)) & 0x7
		for ri in range(mini(val, 4)):
			out.append("%s_RIBBON_%s" % [CONTEST_CATS[ci], CONTEST_RANKS[ri]])
	for rn in SINGLE_RIBBONS.keys():
		if ((word >> int(SINGLE_RIBBONS[rn])) & 1) != 0:
			out.append(str(rn))
	return out

static func _mon_evs(mon: Dictionary) -> Dictionary:
	var ev = mon.get("evs", {})
	var src: Dictionary = ev as Dictionary if ev is Dictionary else {}
	var out := {}
	for k in ["hp", "attack", "defense", "speed", "sp_attack", "sp_defense"]:
		out[k] = clampi(int(src.get(k, 0)), 0, 255)
	return out

static func _mon_ivs(mon: Dictionary) -> Dictionary:
	var iv = mon.get("ivs", {})
	var src: Dictionary = iv as Dictionary if iv is Dictionary else {}
	var out := {}
	for k in ["hp", "attack", "defense", "speed", "sp_attack", "sp_defense"]:
		out[k] = clampi(int(src.get(k, 31)) if src.has(k) else 31, 0, 31)
	return out

static func mon_nature_name(mon: Dictionary) -> String:
	var pid := int(mon.get("personality", 0)) & 0xFFFFFFFF
	var idx := pid % 25
	return str((BreedingCalc.NATURES[idx] as Dictionary).get("name", "HARDY"))

static func _is_shiny(ot_id: int, pid: int) -> bool:
	var v := ((ot_id >> 16) & 0xFFFF) ^ (ot_id & 0xFFFF) ^ ((pid >> 16) & 0xFFFF) ^ (pid & 0xFFFF)
	return v < 8

# ---------------------------------------------------------------------------
# 宝可梦编码（BoxPokemon 80B / Pokemon 100B）
# ---------------------------------------------------------------------------
static func encode_box_mon(mon: Dictionary, ctx: Dictionary = {}) -> Array:
	var d := _data()
	var out := _new_buf(BOX_MON_SIZE)
	if mon.is_empty():
		return out
	var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
	var sid := int((d["species_ids"] as Dictionary).get(sp, 0))
	if sid <= 0:
		return out
	var pid := int(mon.get("personality", 0)) & 0xFFFFFFFF
	var otid := int(mon.get("ot_id", ctx.get("player_trainer_id", 0))) & 0xFFFFFFFF
	_w32(out, 0, pid)
	_w32(out, 4, otid)
	var nick := str(mon.get("nickname", sp))
	var nbuf := encode_gba_name(nick, 10, true)
	_copy_to(out, 8, nbuf, 0, 10)
	_w8(out, 18, 2)  # LANGUAGE_ENGLISH
	var flags := 0x02  # hasSpecies
	if bool(mon.get("egg", false)):
		flags |= 0x04
	if bool(mon.get("is_bad_egg", false)):
		flags |= 0x01
	_w8(out, 19, flags)
	var ot_name := str(mon.get("ot_name", ctx.get("player_name", "")))
	var obuf := encode_gba_name(ot_name, 7, false)
	_copy_to(out, 20, obuf, 0, 7)
	_w8(out, 27, 0)
	# 四个 12 字节逻辑子结构
	var growth := _new_buf(12)
	_w16(growth, 0, sid)
	_w16(growth, 2, resolve_item_id(str(mon.get("item", "ITEM_NONE"))))
	var rec: Dictionary = (d.get("species_detail", {}) as Dictionary).get(sp, {}) as Dictionary
	var lv := clampi(int(mon.get("level", 1)), 1, 100)
	var growth_rate := str(mon.get("growth_rate", ctx.get("growth_rate", "")))
	if growth_rate == "":
		growth_rate = _growth_rate(sp)
	_w32(growth, 4, BattleCalc.exp_for_level(growth_rate, lv))
	_w8(growth, 8, int(mon.get("pp_bonuses", 0)) & 0xFF)
	_w8(growth, 9, clampi(int(mon.get("friendship", 70)), 0, 255))
	var attacks := _new_buf(12)
	var moves_v = mon.get("moves", [])
	var moves: Array = moves_v as Array if moves_v is Array else []
	for mi in range(4):
		var mid := 0
		var pp := 0
		if mi < moves.size():
			var mraw := str(moves[mi]).to_upper().replace("MOVE_", "")
			mid = int((d["moves"] as Dictionary).get(mraw, 0))
			pp = int((d["move_pp"] as Dictionary).get(mraw, 0))
		_w16(attacks, mi * 2, mid)
		_w8(attacks, 8 + mi, clampi(pp, 0, 255))
	var evs := _mon_ivs(mon)
	var evd := _mon_evs(mon)
	var cond := _new_buf(12)
	_w8(cond, 0, int(evd["hp"]))
	_w8(cond, 1, int(evd["attack"]))
	_w8(cond, 2, int(evd["defense"]))
	_w8(cond, 3, int(evd["speed"]))
	_w8(cond, 4, int(evd["sp_attack"]))
	_w8(cond, 5, int(evd["sp_defense"]))
	_w8(cond, 6, clampi(int(mon.get("contest_cool", 0)), 0, 255))
	_w8(cond, 7, clampi(int(mon.get("contest_beauty", 0)), 0, 255))
	_w8(cond, 8, clampi(int(mon.get("contest_cute", 0)), 0, 255))
	_w8(cond, 9, clampi(int(mon.get("contest_smart", 0)), 0, 255))
	_w8(cond, 10, clampi(int(mon.get("contest_tough", 0)), 0, 255))
	_w8(cond, 11, clampi(int(mon.get("sheen", 0)), 0, 255))
	var misc := _new_buf(12)
	_w8(misc, 0, int(mon.get("pokerus", 0)) & 0xFF)
	_w8(misc, 1, int(mon.get("met_location", 0)) & 0xFF)
	var met_u16 := (clampi(int(mon.get("met_level", lv)), 0, 127) & 0x7F) \
		| ((int(mon.get("met_game", 3)) & 0xF) << 7) \
		| ((int(mon.get("pokeball", 4)) & 0xF) << 11) \
		| ((int(mon.get("ot_gender", 0)) & 1) << 15)
	_w16(misc, 2, met_u16)
	var ivword := (int(evs["hp"]) & 0x1F) \
		| ((int(evs["attack"]) & 0x1F) << 5) \
		| ((int(evs["defense"]) & 0x1F) << 10) \
		| ((int(evs["speed"]) & 0x1F) << 15) \
		| ((int(evs["sp_attack"]) & 0x1F) << 20) \
		| ((int(evs["sp_defense"]) & 0x1F) << 25) \
		| ((1 if bool(mon.get("egg", false)) else 0) << 30) \
		| ((int(mon.get("ability_num", 0)) & 1) << 31)
	_w32(misc, 4, ivword)
	_w32(misc, 8, _encode_mon_ribbon_word(mon))
	# 校验和：四个逻辑子结构 u16 之和
	var csum := 0
	for chunk in [growth, attacks, cond, misc]:
		for i in range(6):
			csum = (csum + _r16(chunk, i * 2)) & 0xFFFF
	_w16(out, 28, csum)
	_w16(out, 30, 0)
	# 按 personality % 24 排列并 XOR (personality ^ otId)
	var order: Array = SUBSTRUCT_ORDER[pid % 24] as Array
	var chunks: Array = [growth, attacks, cond, misc]
	var secure := _new_buf(48)
	for t in range(4):
		var pslot := int(order[t])
		_copy_to(secure, pslot * 12, chunks[t] as Array, 0, 12)
	var key := pid ^ otid
	for wi in range(12):
		var woff := wi * 4
		_w32(secure, woff, _r32(secure, woff) ^ key)
	_copy_to(out, 32, secure, 0, 48)
	return out

static func decode_box_mon(buf: Array, off: int) -> Dictionary:
	var d := _data()
	if off + BOX_MON_SIZE > buf.size():
		return {}
	var pid := _r32(buf, off)
	var otid := _r32(buf, off + 4)
	var nich := decode_gba_name(buf, off + 8, 10)
	var flags := _r8(buf, off + 19)
	if (flags & 0x02) == 0:
		return {}
	var otname := decode_gba_name(buf, off + 20, 7)
	var stored_csum := _r16(buf, off + 28)
	var secure := _new_buf(48)
	_copy_to(secure, 0, buf, off + 32, 48)
	var key := pid ^ otid
	for wi in range(12):
		var woff := wi * 4
		_w32(secure, woff, _r32(secure, woff) ^ key)
	var order: Array = SUBSTRUCT_ORDER[pid % 24] as Array
	var chunks: Array = []
	for t in range(4):
		var c := _new_buf(12)
		_copy_to(c, 0, secure, int(order[t]) * 12, 12)
		chunks.append(c)
	var csum := 0
	for chunk in chunks:
		for i in range(6):
			csum = (csum + _r16(chunk as Array, i * 2)) & 0xFFFF
	if csum != stored_csum:
		return {}
	var growth: Array = chunks[0] as Array
	var attacks: Array = chunks[1] as Array
	var cond: Array = chunks[2] as Array
	var misc: Array = chunks[3] as Array
	var sid := _r16(growth, 0)
	if sid <= 0:
		return {}
	var sp := str((d["species_by_id"] as Dictionary).get(sid, ""))
	if sp == "":
		return {}
	var item_id := _r16(growth, 2)
	var exp_val := _r32(growth, 4)
	var growth_rate := _growth_rate(sp)
	var lv := _level_from_exp(growth_rate, exp_val)
	var moves: Array = []
	for mi in range(4):
		var mid := _r16(attacks, mi * 2)
		if mid > 0:
			var mn := str((d["moves_by_id"] as Dictionary).get(mid, ""))
			if mn != "" and mn != "NONE":
				moves.append(mn)
	var evs := {
		"hp": _r8(cond, 0), "attack": _r8(cond, 1), "defense": _r8(cond, 2),
		"speed": _r8(cond, 3), "sp_attack": _r8(cond, 4), "sp_defense": _r8(cond, 5),
	}
	var ivword := _r32(misc, 4)
	var ivs := {
		"hp": (ivword >> 0) & 0x1F, "attack": (ivword >> 5) & 0x1F,
		"defense": (ivword >> 10) & 0x1F, "speed": (ivword >> 15) & 0x1F,
		"sp_attack": (ivword >> 20) & 0x1F, "sp_defense": (ivword >> 25) & 0x1F,
	}
	var met_u16 := _r16(misc, 2)
	var mon := {
		"species": sp, "level": lv, "nickname": nich if nich != "" else sp,
		"item": item_key_from_id(item_id) if item_id != 0 else "ITEM_NONE",
		"friendship": _r8(growth, 9), "moves": moves,
		"personality": pid, "ot_id": otid,
		"shiny": _is_shiny(otid, pid),
		"evs": evs, "ivs": ivs,
		"contest_cool": _r8(cond, 6), "contest_beauty": _r8(cond, 7),
		"contest_cute": _r8(cond, 8), "contest_smart": _r8(cond, 9),
		"contest_tough": _r8(cond, 10), "sheen": _r8(cond, 11),
		"ribbons": _decode_ribbons(_r32(misc, 8)),
		"nature": mon_nature_name({"personality": pid}),
	}
	if (flags & 0x04) != 0 or ((ivword >> 30) & 1) != 0:
		mon["egg"] = true
	if otname != "":
		mon["ot_name"] = otname
	if _r8(misc, 0) != 0:
		mon["pokerus"] = _r8(misc, 0)
	if _r8(misc, 1) != 0:
		mon["met_location"] = _r8(misc, 1)
	var mlv := met_u16 & 0x7F
	if mlv != 0:
		mon["met_level"] = mlv
	if ((met_u16 >> 15) & 1) != 0:
		mon["ot_gender"] = 1
	if ((ivword >> 31) & 1) != 0:
		mon["ability_num"] = 1
	if _r32(misc, 8) != 0:
		mon["_ribbon_word"] = _r32(misc, 8)
	return mon

static func _growth_rate(sp: String) -> String:
	var d := _data()
	if not d.has("_pkm_cache"):
		var pkm = _read_json("res://data/pokemon.json")
		var cache := {}
		if pkm is Dictionary:
			var spv = (pkm as Dictionary).get("species", {})
			if spv is Dictionary:
				for k in (spv as Dictionary).keys():
					var r = (spv as Dictionary)[k]
					if r is Dictionary:
						cache[str(k).to_upper()] = str((r as Dictionary).get("growth_rate", "medium_fast"))
		(d["_pkm_cache"]) = cache
	return str((d["_pkm_cache"] as Dictionary).get(sp.to_upper(), "medium_fast"))

static func _level_from_exp(growth_rate: String, exp_val: int) -> int:
	var lo := 1
	var hi := 100
	var ans := 1
	while lo <= hi:
		var mid := (lo + hi) / 2
		if BattleCalc.exp_for_level(growth_rate, mid) <= exp_val:
			ans = mid
			lo = mid + 1
		else:
			hi = mid - 1
	return ans

static func encode_party_mon(mon: Dictionary, ctx: Dictionary = {}) -> Array:
	var out := _new_buf(PARTY_MON_SIZE)
	var box := encode_box_mon(mon, ctx)
	_copy_to(out, 0, box, 0, 80)
	var lv := clampi(int(mon.get("level", 1)), 1, 100)
	_w8(out, 84, lv)
	_w8(out, 85, 0)
	if str(mon.get("species", "")) != "":
		var d := _data()
		var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
		var rec = _species_rec(sp)
		if not rec.is_empty():
			var nature := mon_nature_name(mon)
			var stats := BreedingCalc.calc_stats(rec, lv, nature, _mon_ivs(mon), _mon_evs(mon))
			var maxhp := maxi(1, int(stats.get("hp", 1)))
			var hp := clampi(int(mon.get("hp", maxhp)), 0, maxhp)
			_w16(out, 86, hp)
			_w16(out, 88, maxhp)
			_w16(out, 90, int(stats.get("attack", 0)))
			_w16(out, 92, int(stats.get("defense", 0)))
			_w16(out, 94, int(stats.get("speed", 0)))
			_w16(out, 96, int(stats.get("sp_attack", 0)))
			_w16(out, 98, int(stats.get("sp_defense", 0)))
	return out

static func _species_rec(sp: String) -> Dictionary:
	var d := _data()
	if not d.has("_pkm_detail"):
		var pkm = _read_json("res://data/pokemon.json")
		var cache := {}
		if pkm is Dictionary:
			var spv = (pkm as Dictionary).get("species", {})
			if spv is Dictionary:
				for k in (spv as Dictionary).keys():
					var r = (spv as Dictionary)[k]
					if r is Dictionary:
						cache[str(k).to_upper()] = r
		d["_pkm_detail"] = cache
	return (d["_pkm_detail"] as Dictionary).get(sp.to_upper(), {}) as Dictionary

static func decode_party_mon(buf: Array, off: int) -> Dictionary:
	var mon := decode_box_mon(buf, off)
	if mon.is_empty():
		return {}
	if off + PARTY_MON_SIZE <= buf.size():
		var lv := _r8(buf, off + 84)
		if lv >= 1 and lv <= 100:
			mon["level"] = lv
		var hp := _r16(buf, off + 86)
		var maxhp := _r16(buf, off + 88)
		if maxhp > 0 and hp < maxhp:
			mon["hp"] = hp
	return mon

# ---------------------------------------------------------------------------
# SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame 块序列化
# ---------------------------------------------------------------------------
static func _dex_bits(pokedex: Dictionary) -> Dictionary:
	var d := _data()
	var owned := _new_buf(DEX_FLAG_BYTES)
	var seen := _new_buf(DEX_FLAG_BYTES)
	var nat_map: Dictionary = d["natdex_by_species"] as Dictionary
	var own_v = pokedex.get("owned", {})
	if own_v is Dictionary:
		for sp in (own_v as Dictionary).keys():
			if not bool((own_v as Dictionary)[sp]):
				continue
			var nat := int(nat_map.get(str(sp).to_upper(), 0))
			if nat <= 0:
				continue
			var bi := (nat - 1) / 8
			var bit := 1 << ((nat - 1) % 8)
			if bi >= 0 and bi < DEX_FLAG_BYTES:
				owned[bi] = int(owned[bi]) | bit
				seen[bi] = int(seen[bi]) | bit
	var seen_v = pokedex.get("seen", {})
	if seen_v is Dictionary:
		for sp2 in (seen_v as Dictionary).keys():
			if not bool((seen_v as Dictionary)[sp2]):
				continue
			var nat2 := int(nat_map.get(str(sp2).to_upper(), 0))
			if nat2 <= 0:
				continue
			var bi2 := (nat2 - 1) / 8
			var bit2 := 1 << ((nat2 - 1) % 8)
			if bi2 >= 0 and bi2 < DEX_FLAG_BYTES:
				seen[bi2] = int(seen[bi2]) | bit2
	return {"owned": owned, "seen": seen}

static func _put_flag_bit(flags: Array, flag_id: int, flag_count: int) -> void:
	if flag_id < 0 or flag_id >= flag_count:
		return
	var bi := flag_id / 8
	if bi < 0 or bi >= flags.size():
		return
	flags[bi] = int(flags[bi]) | (1 << (flag_id % 8))

static func _build_blocks(doc: Dictionary, key: int) -> Dictionary:
	var d := _data()
	var sb2_src: Dictionary = (doc.get("SaveBlock2", {}) as Dictionary) if (doc.get("SaveBlock2") is Dictionary) else {}
	var sb1_src: Dictionary = (doc.get("SaveBlock1", {}) as Dictionary) if (doc.get("SaveBlock1") is Dictionary) else {}
	var st_src: Dictionary = (doc.get("PokemonStorage", {}) as Dictionary) if (doc.get("PokemonStorage") is Dictionary) else {}
	var systems: Dictionary = {}
	if sb1_src.get("systems") is Dictionary:
		systems = (sb1_src["systems"] as Dictionary)
	elif doc.get("systems") is Dictionary:
		systems = doc["systems"] as Dictionary
	var flags_src: Dictionary = (sb1_src.get("flags", {})) as Dictionary if sb1_src.get("flags") is Dictionary else {}
	if flags_src.is_empty() and doc.get("flags") is Dictionary:
		flags_src = doc["flags"] as Dictionary
	var vars_src: Dictionary = (sb1_src.get("vars", {})) as Dictionary if sb1_src.get("vars") is Dictionary else {}
	if vars_src.is_empty() and doc.get("vars") is Dictionary:
		vars_src = doc["vars"] as Dictionary
	var pokedex: Dictionary = (sb2_src.get("pokedex", {})) as Dictionary if sb2_src.get("pokedex") is Dictionary else {}
	var name := str(sb2_src.get("player_name", doc.get("player_name", "")))
	var gender := str(sb2_src.get("player_gender", doc.get("player_gender", "MALE")))
	var tid := int(sb2_src.get("player_trainer_id", doc.get("player_trainer_id", 0))) & 0xFFFFFFFF
	var pt: Dictionary = (sb2_src.get("play_time", {})) as Dictionary if sb2_src.get("play_time") is Dictionary else {}
	var special: Dictionary = (sb2_src.get("special_save_warp_flags", {})) as Dictionary if sb2_src.get("special_save_warp_flags") is Dictionary else {}
	var is_national := bool(flags_src.get("FLAG_SYS_NATIONAL_DEX", false))

	# ---- SaveBlock2 (0xF2C) ----
	var sb2 := _new_buf(SB2_SIZE)
	var nbuf := encode_gba_name(name, 8, true)
	_copy_to(sb2, 0, nbuf, 0, 8)
	_w8(sb2, 0x08, 1 if gender == "FEMALE" else 0)
	var sf := 0
	if bool(special.get("continue_game_warp", true)):
		sf |= 0x01
	if bool(special.get("champion_savewarp", false)):
		sf |= 0x80
	_w8(sb2, 0x09, sf)
	_w32(sb2, 0x0A, tid)
	_w16(sb2, 0x0E, clampi(int(pt.get("hours", 0)), 0, 999))
	_w8(sb2, 0x10, clampi(int(pt.get("minutes", 0)), 0, 59))
	_w8(sb2, 0x11, clampi(int(pt.get("seconds", 0)), 0, 59))
	_w8(sb2, 0x12, clampi(int(pt.get("vblanks", 0)), 0, 59))
	_w8(sb2, 0x13, 0)
	_w16(sb2, 0x14, 0x0000)
	_w8(sb2, 0x18, 0)  # order
	_w8(sb2, 0x19, 1 if is_national else 0)  # mode
	_w8(sb2, 0x1A, 0xDA if is_national else 0)  # nationalMagic
	_w8(sb2, 0x1B, 0)
	_w32(sb2, 0x1C, 0)
	_w32(sb2, 0x20, 0)
	_w32(sb2, 0x24, 0)
	var dex := _dex_bits(pokedex)
	_copy_to(sb2, 0x28, dex["owned"] as Array, 0, DEX_FLAG_BYTES)
	_copy_to(sb2, 0x5C, dex["seen"] as Array, 0, DEX_FLAG_BYTES)
	var clk: Dictionary = (systems.get("clock", {})) as Dictionary if systems.get("clock") is Dictionary else {}
	var days := int(clk.get("day", 0))
	_w16(sb2, 0x98, days & 0xFFFF)
	_w8(sb2, 0x9A, int(clk.get("hour", 0)) & 0xFF)
	_w8(sb2, 0x9B, int(clk.get("minute", 0)) & 0xFF)
	_w8(sb2, 0x9C, 0)
	_copy_to(sb2, 0xA0, sb2, 0x98, 8)
	_w32(sb2, 0xA8, 0)
	_w32(sb2, 0xAC, key)
	# BerryCrush.berryPowderAmount 位于 0x1EC + 8 = 0x1F4，加密存储（powder ^ key）
	var powder_val := int(doc.get("berry_powder", 0)) & 0xFFFFFFFF
	_w32(sb2, 0x1F4, (powder_val ^ key) & 0xFFFFFFFF)

	# ---- SaveBlock1 (0x3D88) ----
	var sb1 := _new_buf(SB1_SIZE)
	var map_name := str(sb1_src.get("map", doc.get("map", "")))
	var sx := int(sb1_src.get("x", doc.get("x", 0)))
	var sy := int(sb1_src.get("y", doc.get("y", 0)))
	_w16(sb1, 0x00, sx & 0xFFFF)
	_w16(sb1, 0x02, sy & 0xFFFF)
	var mg := 0
	var mn := 0
	if (d["maps"] as Dictionary).has(map_name):
		var mp: Dictionary = (d["maps"] as Dictionary)[map_name] as Dictionary
		mg = int(mp.get("group", 0))
		mn = int(mp.get("num", 0))
	for woff2 in [0x04, 0x0C, 0x14, 0x1C, 0x24]:
		_w8(sb1, woff2 + 0, mg & 0xFF)
		_w8(sb1, woff2 + 1, mn & 0xFF)
		_w8(sb1, woff2 + 2, 0xFF)  # WARP_ID_NONE
		_w8(sb1, woff2 + 3, 0)
		_w16(sb1, woff2 + 4, sx & 0xFFFF)
		_w16(sb1, woff2 + 6, sy & 0xFFFF)
	_w16(sb1, 0x2C, 0)
	_w8(sb1, 0x2E, 0)
	_w8(sb1, 0x2F, 0)
	_w8(sb1, 0x30, 0)
	_w16(sb1, 0x32, 0)
	var party_v = sb1_src.get("party", doc.get("party", []))
	var party: Array = party_v as Array if party_v is Array else []
	_w8(sb1, 0x234, mini(party.size(), 6))
	var ctx := {"player_name": name, "player_trainer_id": tid}
	for pi in range(mini(party.size(), 6)):
		if party[pi] is Dictionary:
			var pbuf := encode_party_mon(party[pi] as Dictionary, ctx)
			_copy_to(sb1, 0x238 + pi * PARTY_MON_SIZE, pbuf, 0, PARTY_MON_SIZE)
	var money_val := int(sb1_src.get("money", doc.get("money", 3000))) & 0xFFFFFFFF
	_w32(sb1, 0x490, money_val ^ (key & 0xFFFFFFFF))
	var coins_val := int(sb1_src.get("coins", doc.get("coins", 0))) & 0xFFFF
	_w16(sb1, 0x494, coins_val ^ (key & 0xFFFF))
	# PC 道具（50 槽）未建模 → 0
	# 背包五口袋
	var bag_v = sb1_src.get("bag", doc.get("bag", {}))
	var bag: Dictionary = bag_v as Dictionary if bag_v is Dictionary else {}
	var by_pocket := {"items": [], "key": [], "balls": [], "tmhm": [], "berries": []}
	for ik in bag.keys():
		var qty := int(bag[ik])
		if qty <= 0:
			continue
		var iid := resolve_item_id(str(ik))
		if iid <= 0:
			continue
		var pk := str((d["item_pocket"] as Dictionary).get(iid, "items"))
		if not by_pocket.has(pk):
			pk = "items"
		(by_pocket[pk] as Array).append({"id": iid, "qty": clampi(qty, 1, 999)})
	for peg in BAG_LAYOUT:
		var parr: Array = by_pocket[str(peg["pocket"])] as Array
		parr.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
		var cap := int(peg["cap"])
		var off := int(peg["off"])
		for si in range(mini(parr.size(), cap)):
			var it: Dictionary = parr[si] as Dictionary
			_w16(sb1, off + si * 4, int(it["id"]))
			_w16(sb1, off + si * 4 + 2, int(it["qty"]) ^ (key & 0xFFFF))
	# 图鉴 seen1 / seen2 与 SaveBlock2.seen 保持一致
	_copy_to(sb1, 0x988, dex["seen"] as Array, 0, DEX_FLAG_BYTES)
	_copy_to(sb1, 0x3B24, dex["seen"] as Array, 0, DEX_FLAG_BYTES)
	# 旗标位图（0x1270，300 字节 = 2400 flags）
	var flag_count := int(d.get("flags_count", 2400))
	var flag_bytes := (flag_count + 7) / 8
	var flags_bin := _new_buf(flag_bytes)
	var flag_map: Dictionary = d["flags"] as Dictionary
	var trainer_map: Dictionary = d["trainers"] as Dictionary
	for fk in flags_src.keys():
		if not bool(flags_src[fk]):
			continue
		var fname := str(fk)
		if fname.begins_with("TRAINER_FLAG:"):
			var tn := fname.substr(13)
			if not tn.begins_with("TRAINER_"):
				tn = "TRAINER_" + tn
			if trainer_map.has(tn):
				_put_flag_bit(flags_bin, TRAINER_FLAGS_START + int(trainer_map[tn]), flag_count)
		elif flag_map.has(fname):
			_put_flag_bit(flags_bin, int(flag_map[fname]), flag_count)
	_copy_to(sb1, 0x1270, flags_bin, 0, mini(flag_bytes, SB1_SIZE - 0x1270))
	# 变量（0x139C，256 × u16，仅 0x4000..0x40FF 存盘）
	var var_map: Dictionary = d["vars"] as Dictionary
	for vk in vars_src.keys():
		var vname := str(vk)
		if var_map.has(vname):
			var vid := int(var_map[vname])
			var idx := vid - VARS_START
			if idx >= 0 and idx < VARS_COUNT:
				_w16(sb1, 0x139C + idx * 2, int(vars_src[vk]) & 0xFFFF)
	# 游戏统计（0x159C，64 × u32，全部 XOR key）
	var recs: Dictionary = (systems.get("records", {})) as Dictionary if systems.get("records") is Dictionary else {}
	var stat_vals := {}
	for si in range(GAME_STATS_COUNT):
		stat_vals[si] = 0
	var gsmap: Dictionary = d["game_stats"] as Dictionary
	var map_recs := {
		"GAME_STAT_STEPS": "steps", "GAME_STAT_TRAINER_BATTLES": "trainers_defeated",
		"GAME_STAT_POKEMON_CAPTURES": "caught_total", "GAME_STAT_WON_CONTEST": "contests_won",
		"GAME_STAT_POKEBLOCKS": "pokeblocks_made", "GAME_STAT_POKEMON_TRADES": "trades",
		"GAME_STAT_LINK_BATTLE_WINS": "link_wins", "GAME_STAT_LINK_BATTLE_LOSSES": "link_losses",
		"GAME_STAT_ENTERED_HOF": "game_clear_count",
	}
	for gname in map_recs.keys():
		if gsmap.has(gname):
			var rec_key := str(map_recs[gname])
			if recs.has(rec_key):
				var idx2 := int(gsmap[gname])
				if idx2 >= 0 and idx2 < GAME_STATS_COUNT:
					stat_vals[idx2] = int(recs[rec_key]) & 0xFFFFFFFF
	for si2 in range(GAME_STATS_COUNT):
		_w32(sb1, 0x159C + si2 * 4, (int(stat_vals[si2]) & 0xFFFFFFFF) ^ (key & 0xFFFFFFFF))

	# ---- PokemonStorage (0x83D0 = 14×30×80 + 命名/壁纸) ----
	var st := _new_buf(STORAGE_SIZE)
	var pc: Dictionary = st_src
	if pc.is_empty() and systems.get("pc") is Dictionary:
		pc = systems["pc"] as Dictionary
	var cur_box := int(pc.get("current_box", 0))
	_w8(st, 0, cur_box & 0xFF)
	var boxes_v = pc.get("boxes", [])
	var boxes: Array = boxes_v as Array if boxes_v is Array else []
	for bi in range(mini(boxes.size(), BOX_COUNT)):
		var box = boxes[bi]
		if not (box is Dictionary):
			continue
		var boxd := box as Dictionary
		var bname := str(boxd.get("name", "BOX %d" % (bi + 1)))
		var bnbuf := encode_gba_name(bname, 9, true)
		_copy_to(st, 0x8344 + bi * 9, bnbuf, 0, 9)
		var slots_v = boxd.get("slots", [])
		var slots: Array = slots_v as Array if slots_v is Array else []
		for si3 in range(mini(slots.size(), BOX_SIZE)):
			if not (slots[si3] is Dictionary):
				continue
			var mbuf := encode_box_mon(slots[si3] as Dictionary, ctx)
			var soff := 0x04 + (bi * BOX_SIZE + si3) * BOX_MON_SIZE
			_copy_to(st, soff, mbuf, 0, BOX_MON_SIZE)
	for bi2 in range(BOX_COUNT):
		_w8(st, 0x83C2 + bi2, bi2 % 16)

	# ---- HallOfFame（sector 28–29，50 队 × 6 只 × 20B） ----
	var hof := _new_buf(HOF_BYTES)
	var teams_v = []
	if doc.get("HallOfFame") is Dictionary:
		var hof_src := doc["HallOfFame"] as Dictionary
		if hof_src.get("teams") is Array:
			teams_v = (hof_src["teams"] as Array).duplicate(true)
	var hof_has := false
	if not teams_v.is_empty():
		hof_has = true
	for ti in range(mini(teams_v.size(), HOF_TEAM_COUNT)):
		var team_v = teams_v[ti]
		if not (team_v is Array):
			continue
		var team: Array = team_v as Array
		for mi2 in range(mini(team.size(), HOF_TEAM_SIZE)):
			if not (team[mi2] is Dictionary):
				continue
			var hm := team[mi2] as Dictionary
			var hoff := (ti * HOF_TEAM_SIZE + mi2) * HOF_MON_SIZE
			var htid := int(hm.get("tid", hm.get("ot_id", tid))) & 0xFFFFFFFF
			var hpid := int(hm.get("personality", 0)) & 0xFFFFFFFF
			_w32(hof, hoff + 0, htid)
			_w32(hof, hoff + 4, hpid)
			var hsid := int((d["species_ids"] as Dictionary).get(str(hm.get("species", "")).to_upper(), 0)) & 0x1FF
			var hlv := clampi(int(hm.get("level", 1)), 0, 127) & 0x7F
			_w16(hof, hoff + 8, hsid | (hlv << 9))
			var hnb := encode_gba_name(str(hm.get("nickname", hm.get("species", ""))), 10, false)
			_copy_to(hof, hoff + 10, hnb, 0, 10)
	if not hof_has and bool(recs.get("game_clear", false)):
		# 通关后尚无 teams 时，以当前队伍生成第 1 支殿堂队伍
		hof_has = party.size() > 0
		for mi3 in range(mini(party.size(), HOF_TEAM_SIZE)):
			if not (party[mi3] is Dictionary):
				continue
			var pm := party[mi3] as Dictionary
			var hoff2 := mi3 * HOF_MON_SIZE
			_w32(hof, hoff2 + 0, int(pm.get("ot_id", tid)) & 0xFFFFFFFF)
			_w32(hof, hoff2 + 4, int(pm.get("personality", 0)) & 0xFFFFFFFF)
			var hsid2 := int((d["species_ids"] as Dictionary).get(str(pm.get("species", "")).to_upper(), 0)) & 0x1FF
			var hlv2 := clampi(int(pm.get("level", 1)), 0, 127) & 0x7F
			_w16(hof, hoff2 + 8, hsid2 | (hlv2 << 9))
			var hnb2 := encode_gba_name(str(pm.get("nickname", pm.get("species", ""))), 10, false)
			_copy_to(hof, hoff2 + 10, hnb2, 0, 10)
	return {"sb2": sb2, "sb1": sb1, "st": st, "hof": hof, "hof_has": hof_has, "dex": dex}

# ---------------------------------------------------------------------------
# 导出 128 KiB .sav
# ---------------------------------------------------------------------------
static func _sector_checksum(buf: Array, off: int, size: int) -> int:
	var total := 0
	var i := 0
	while i + 4 <= size:
		total = (total + _r32(buf, off + i)) & 0xFFFFFFFF
		i += 4
	return ((total >> 16) + total) & 0xFFFF

static func _logical_size(sector_id: int) -> int:
	if sector_id == 0:
		return SB2_SIZE
	if sector_id >= 1 and sector_id <= 4:
		var off := (sector_id - 1) * SECTOR_DATA_SIZE
		return mini(SECTOR_DATA_SIZE, SB1_SIZE - off)
	if sector_id >= 5 and sector_id <= 13:
		var off2 := (sector_id - 5) * SECTOR_DATA_SIZE
		return mini(SECTOR_DATA_SIZE, STORAGE_SIZE - off2)
	return 0

static func _write_sector(out: Array, phys_sector: int, sector_id: int, src: Array, src_off: int, logical_size: int, counter: int) -> void:
	var base := phys_sector * SECTOR_SIZE
	for i in range(logical_size):
		out[base + i] = int(src[src_off + i]) & 0xFF
	var csum := _sector_checksum(src, src_off, logical_size)
	_w16(out, base + 0xFF4, sector_id)
	_w16(out, base + 0xFF6, csum)
	_w32(out, base + 0xFF8, SECTOR_SIGNATURE)
	_w32(out, base + 0xFFC, counter & 0xFFFFFFFF)

static func _write_hof_sector(out: Array, phys_sector: int, hof: Array, src_off: int) -> void:
	var base := phys_sector * SECTOR_SIZE
	for i in range(SECTOR_DATA_SIZE):
		out[base + i] = int(hof[src_off + i]) & 0xFF
	var csum := _sector_checksum(hof, src_off, SECTOR_DATA_SIZE)
	_w16(out, base + 0xFF4, csum)  # HandleWriteSectorNBytes: id = checksum
	_w16(out, base + 0xFF6, 0)
	_w32(out, base + 0xFF8, SECTOR_SIGNATURE)
	_w32(out, base + 0xFFC, 0)

static func _write_save_slot(out: Array, blocks: Dictionary, counter: int) -> int:
	var d := _data()
	var slot_index := counter % NUM_SAVE_SLOTS
	var slot_offset := slot_index * NUM_SECTORS_PER_SLOT
	for sid in range(NUM_SECTORS_PER_SLOT):
		var size := _logical_size(sid)
		var src: Array
		var soff := 0
		if sid == 0:
			src = blocks["sb2"] as Array
		elif sid <= 4:
			src = blocks["sb1"] as Array
			soff = (sid - 1) * SECTOR_DATA_SIZE
		else:
			src = blocks["st"] as Array
			soff = (sid - 5) * SECTOR_DATA_SIZE
		_write_sector(out, slot_offset + sid, sid, src, soff, size, counter)
	return slot_index

static func export_sav(doc: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var sb2_src: Dictionary = (doc.get("SaveBlock2", {}) as Dictionary) if (doc.get("SaveBlock2") is Dictionary) else {}
	var key := 0
	if opts.has("encryption_key"):
		key = int(opts["encryption_key"]) & 0xFFFFFFFF
	elif sb2_src.has("encryption_key"):
		key = int(sb2_src.get("encryption_key", 0)) & 0xFFFFFFFF
	var counter := 1
	if opts.has("counter") and int(opts["counter"]) >= 1:
		counter = int(opts["counter"]) & 0xFFFFFFFF
	else:
		counter = maxi(1, int(doc.get("counter", 1)))
	var blocks := _build_blocks(doc, key)
	var out := _new_buf(SAVE_FILE_SIZE)
	var slot_written := _write_save_slot(out, blocks, counter)
	var backup_written := -1
	if opts.get("backup") is Dictionary and counter > 1:
		var bkey := key
		var bsb2: Dictionary = ((opts["backup"] as Dictionary).get("SaveBlock2", {}) as Dictionary) if ((opts["backup"] as Dictionary).get("SaveBlock2") is Dictionary) else {}
		if bsb2.has("encryption_key"):
			bkey = int(bsb2.get("encryption_key", key)) & 0xFFFFFFFF
		var bblocks := _build_blocks(opts["backup"] as Dictionary, bkey)
		backup_written = _write_save_slot(out, bblocks, counter - 1)
	if bool(blocks.get("hof_has", false)):
		_write_hof_sector(out, 28, blocks["hof"] as Array, 0)
		_write_hof_sector(out, 29, blocks["hof"] as Array, SECTOR_DATA_SIZE)
	var packed := PackedByteArray()
	packed.resize(SAVE_FILE_SIZE)
	for i in range(SAVE_FILE_SIZE):
		packed[i] = int(out[i]) & 0xFF
	return {
		"ok": true, "bytes": packed, "size": SAVE_FILE_SIZE, "counter": counter,
		"slot": slot_written + 1, "backup_slot": backup_written + 1 if backup_written >= 0 else 0,
		"encryption_key": key, "hof_written": bool(blocks.get("hof_has", false)),
	}

# ---------------------------------------------------------------------------
# 导入 128 KiB .sav
# ---------------------------------------------------------------------------
static func _read_sectors_to_blocks(bytes_arr: Array, slot_index: int) -> Dictionary:
	var d := _data()
	var slot_offset := slot_index * NUM_SECTORS_PER_SLOT
	var ok_flags := 0
	var sig_seen := false
	var counter := 0
	var chunks := {}
	for i in range(NUM_SECTORS_PER_SLOT):
		var base := (slot_offset + i) * SECTOR_SIZE
		if base + SECTOR_SIZE > bytes_arr.size():
			continue
		var sig := _r32(bytes_arr, base + 0xFF8)
		if sig != SECTOR_SIGNATURE:
			continue
		sig_seen = true
		var sid := _r16(bytes_arr, base + 0xFF4)
		if sid < 0 or sid >= NUM_SECTORS_PER_LOCAL_SLOT_CAP:
			continue
		var logical := _logical_size(sid)
		if logical <= 0:
			continue
		var csum_stored := _r16(bytes_arr, base + 0xFF6)
		var data_arr := _new_buf(SECTOR_DATA_SIZE)
		_copy_to(data_arr, 0, bytes_arr, base, SECTOR_DATA_SIZE)
		var csum_calc := _sector_checksum(data_arr, 0, logical)
		if csum_stored != csum_calc:
			continue
		ok_flags |= (1 << sid)
		counter = _r32(bytes_arr, base + 0xFFC)
		chunks[sid] = data_arr
	if not sig_seen:
		return {"status": "empty"}
	if ok_flags != ((1 << NUM_SECTORS_PER_SLOT) - 1):
		return {"status": "invalid", "ok_flags": ok_flags, "counter": counter}
	var sb2 := _new_buf(SB2_SIZE)
	var sb1 := _new_buf(SB1_SIZE)
	var st := _new_buf(STORAGE_SIZE)
	_copy_to(sb2, 0, chunks[0] as Array, 0, SB2_SIZE)
	for sid2 in range(1, 5):
		var off := (sid2 - 1) * SECTOR_DATA_SIZE
		var sz := _logical_size(sid2)
		_copy_to(sb1, off, chunks[sid2] as Array, 0, sz)
	for sid3 in range(5, 14):
		var off3 := (sid3 - 5) * SECTOR_DATA_SIZE
		var sz3 := _logical_size(sid3)
		_copy_to(st, off3, chunks[sid3] as Array, 0, sz3)
	return {"status": "ok", "counter": counter, "sb2": sb2, "sb1": sb1, "st": st}

const NUM_SECTORS_PER_LOCAL_SLOT_CAP := 14

static func _read_hof(bytes_arr: Array) -> Array:
	var out: Array = []
	var halves: Array = []
	for hi in range(2):
		var base := (28 + hi) * SECTOR_SIZE
		if base + SECTOR_SIZE > bytes_arr.size():
			halves.append(_new_buf(SECTOR_DATA_SIZE))
			continue
		if _r32(bytes_arr, base + 0xFF8) != SECTOR_SIGNATURE:
			halves.append(_new_buf(SECTOR_DATA_SIZE))
			continue
		var data_arr := _new_buf(SECTOR_DATA_SIZE)
		_copy_to(data_arr, 0, bytes_arr, base, SECTOR_DATA_SIZE)
		var idv := _r16(bytes_arr, base + 0xFF4)
		if idv != _sector_checksum(data_arr, 0, SECTOR_DATA_SIZE):
			halves.append(_new_buf(SECTOR_DATA_SIZE))
			continue
		halves.append(data_arr)
	var hof := _new_buf(HOF_BYTES)
	_copy_to(hof, 0, halves[0] as Array, 0, SECTOR_DATA_SIZE)
	_copy_to(hof, SECTOR_DATA_SIZE, halves[1] as Array, 0, SECTOR_DATA_SIZE)
	var d := _data()
	for ti in range(HOF_TEAM_COUNT):
		var team: Array = []
		for mi in range(HOF_TEAM_SIZE):
			var hoff := (ti * HOF_TEAM_SIZE + mi) * HOF_MON_SIZE
			var htid := _r32(hof, hoff)
			var hpid := _r32(hof, hoff + 4)
			var packed := _r16(hof, hoff + 8)
			var hsid := packed & 0x1FF
			var hlv := (packed >> 9) & 0x7F
			if hsid != 0:
				var hsp := str((d["species_by_id"] as Dictionary).get(hsid, ""))
				team.append({
					"tid": htid, "personality": hpid, "species": hsp, "level": hlv,
					"nickname": decode_gba_name(hof, hoff + 10, 10),
				})
		if not team.is_empty():
			out.append(team)
	if out.size() > HOF_TEAM_COUNT:
		out.resize(HOF_TEAM_COUNT)
	return out

static func _bits_to_species_list(buf: Array, off: int, mask_buf: Array = []) -> Array:
	var d := _data()
	var out: Array = []
	var nat_map: Dictionary = d["species_by_natdex"] as Dictionary
	for bi in range(DEX_FLAG_BYTES):
		var b := _r8(buf, off + bi)
		if not mask_buf.is_empty():
			b &= _r8(mask_buf, bi)
		for bit in range(8):
			if (b & (1 << bit)) == 0:
				continue
			var nat := bi * 8 + bit + 1
			if nat_map.has(nat):
				out.append(str(nat_map[nat]))
	return out

static func _decode_sb1(sb2: Array, sb1: Array, st: Array, hof_teams: Array) -> Dictionary:
	var d := _data()
	# SaveBlock2
	var name := decode_gba_name(sb2, 0x00, 8)
	var gender := "FEMALE" if _r8(sb2, 0x08) == 1 else "MALE"
	var sf := _r8(sb2, 0x09)
	var special := {"continue_game_warp": (sf & 0x01) != 0, "champion_savewarp": (sf & 0x80) != 0}
	var tid := _r32(sb2, 0x0A)
	var hours := _r16(sb2, 0x0E)
	var minutes := _r8(sb2, 0x10)
	var seconds := _r8(sb2, 0x11)
	var vblanks := _r8(sb2, 0x12)
	var key := _r32(sb2, 0xAC)
	var mode := _r8(sb2, 0x19)
	var nat_magic := _r8(sb2, 0x1A)
	# 旗标（先解码，供全国图鉴 / 通关 / 训练家计数使用）
	var flag_count := int(d.get("flags_count", 2400))
	var flag_bytes := (flag_count + 7) / 8
	var flags := {}
	var flag_names: Dictionary = d["flag_names"] as Dictionary
	var trainer_by_id: Dictionary = d["trainer_by_id"] as Dictionary
	for bi in range(mini(flag_bytes, SB1_SIZE - 0x1270)):
		var b := _r8(sb1, 0x1270 + bi)
		if b == 0:
			continue
		for bit in range(8):
			if (b & (1 << bit)) == 0:
				continue
			var fid := bi * 8 + bit
			if fid >= TRAINER_FLAGS_START and fid < TRAINER_FLAGS_START + 864:
				var tnum := fid - TRAINER_FLAGS_START
				if trainer_by_id.has(tnum):
					flags["TRAINER_FLAG:" + str(trainer_by_id[tnum])] = true
			elif flag_names.has(fid):
				flags[str(flag_names[fid])] = true
	# 变量
	var vars := {}
	var var_names: Dictionary = d["var_names"] as Dictionary
	for idx in range(VARS_COUNT):
		var v := _r16(sb1, 0x139C + idx * 2)
		if v != 0:
			var abs_id := VARS_START + idx
			if var_names.has(abs_id):
				vars[str(var_names[abs_id])] = v
	# 图鉴：seen 需 SaveBlock2.seen == SaveBlock1.seen1 == seen2；owned 需与 seen 一致
	var sb2_seen := _new_buf(DEX_FLAG_BYTES)
	var sb2_owned := _new_buf(DEX_FLAG_BYTES)
	_copy_to(sb2_seen, 0, sb2, 0x5C, DEX_FLAG_BYTES)
	_copy_to(sb2_owned, 0, sb2, 0x28, DEX_FLAG_BYTES)
	var seen_mask := _new_buf(DEX_FLAG_BYTES)
	for i in range(DEX_FLAG_BYTES):
		var sv := _r8(sb2_seen, i) & _r8(sb1, 0x988 + i) & _r8(sb1, 0x3B24 + i)
		seen_mask[i] = sv
	var owned_mask := _new_buf(DEX_FLAG_BYTES)
	for i2 in range(DEX_FLAG_BYTES):
		owned_mask[i2] = _r8(sb2_owned, i2) & _r8(seen_mask, i2)
	var seen_list := _bits_to_species_list(seen_mask, 0)
	var owned_list := _bits_to_species_list(owned_mask, 0)
	var pdx_seen := {}
	var pdx_owned := {}
	for sp in seen_list:
		pdx_seen[sp] = true
	for sp2 in owned_list:
		pdx_owned[sp2] = true
	var pokedex := {"seen": pdx_seen, "owned": pdx_owned}

	# Step 1 位置 / 地图
	var map_name := ""
	var map_gn := -1
	for woff in [0x04, 0x0C, 0x14]:
		var g := _r8(sb1, woff)
		if g >= 0x80:
			g -= 0x100
		var n := _r8(sb1, woff + 1)
		if n >= 0x80:
			n -= 0x100
		var gn := (g << 8) | (n & 0xFF)
		if (d["map_by_gn"] as Dictionary).has(gn):
			map_gn = gn
			map_name = str((d["map_by_gn"] as Dictionary)[gn])
			break
	var px := _r16(sb1, 0x00)
	if px >= 0x8000:
		px -= 0x10000
	var py := _r16(sb1, 0x02)
	if py >= 0x8000:
		py -= 0x10000
	# 队伍
	var party: Array = []
	var party_count := clampi(_r8(sb1, 0x234), 0, 6)
	var ctx := {"player_name": name, "player_trainer_id": tid}
	for pi in range(party_count):
		var pm := decode_party_mon(sb1, 0x238 + pi * PARTY_MON_SIZE)
		if not pm.is_empty():
			party.append(pm)
	# 金钱 / 游戏币（XOR key 解密）
	var money := _r32(sb1, 0x490) ^ key
	var coins := _r16(sb1, 0x494) ^ (key & 0xFFFF)
	# 背包
	var bag := {}
	for peg in BAG_LAYOUT:
		var cap := int(peg["cap"])
		var off := int(peg["off"])
		for si in range(cap):
			var iid := _r16(sb1, off + si * 4)
			if iid == 0:
				continue
			var qty := (_r16(sb1, off + si * 4 + 2) ^ (key & 0xFFFF)) & 0xFFFF
			if qty <= 0:
				continue
			var ik := item_key_from_id(iid)
			if ik != "ITEM_NONE":
				bag[ik] = int(bag.get(ik, 0)) + qty
	# 游戏统计（XOR key 解密）
	var recs := {}
	var gsmap: Dictionary = d["game_stats"] as Dictionary
	var inv_stats := {}
	for gn2 in gsmap.keys():
		inv_stats[int(gsmap[gn2])] = str(gn2)
	var stat_dec := {}
	for si2 in range(GAME_STATS_COUNT):
		stat_dec[si2] = (_r32(sb1, 0x159C + si2 * 4) ^ key) & 0xFFFFFFFF
	var stat_recs := {
		"GAME_STAT_STEPS": "steps", "GAME_STAT_TRAINER_BATTLES": "trainers_defeated",
		"GAME_STAT_POKEMON_CAPTURES": "caught_total", "GAME_STAT_WON_CONTEST": "contests_won",
		"GAME_STAT_POKEBLOCKS": "pokeblocks_made", "GAME_STAT_POKEMON_TRADES": "trades",
		"GAME_STAT_LINK_BATTLE_WINS": "link_wins", "GAME_STAT_LINK_BATTLE_LOSSES": "link_losses",
		"GAME_STAT_ENTERED_HOF": "game_clear_count",
	}
	for sname in stat_recs.keys():
		if gsmap.has(sname):
			var idx3 := int(gsmap[sname])
			var v3 := int(stat_dec.get(idx3, 0))
			if v3 > 0:
				recs[str(stat_recs[sname])] = v3
	var trainer_defeated_cnt := 0
	for fid2 in range(TRAINER_FLAGS_START, TRAINER_FLAGS_START + 864):
		if fid2 < flag_count:
			var bi2 := fid2 / 8
			if bi2 < flag_bytes and (_r8(sb1, 0x1270 + bi2) & (1 << (fid2 % 8))) != 0:
				trainer_defeated_cnt += 1
	if trainer_defeated_cnt > 0:
		recs["trainers_defeated"] = trainer_defeated_cnt
	var powder_dec := (_r32(sb2, 0x1F4) ^ key) & 0xFFFFFFFF
	var game_clear_flag := bool(flags.get("FLAG_SYS_GAME_CLEAR", false))
	if game_clear_flag:
		recs["game_clear"] = true
		if int(recs.get("game_clear_count", 0)) == 0:
			recs["game_clear_count"] = 1
	if bool(special.get("champion_savewarp", false)):
		recs["champion_savewarp"] = true
	if bool(flags.get("FLAG_SYS_RIBBON_GET", false)):
		recs["champion_ribbons"] = maxi(1, int(recs.get("champion_ribbons", 0)))
	# 玩家 PC / 箱子
	var cur_box := _r8(st, 0)
	var boxes: Array = []
	for bi3 in range(BOX_COUNT):
		var bname := decode_gba_name(st, 0x8344 + bi3 * 9, 9)
		if bname == "":
			bname = "BOX %d" % (bi3 + 1)
		var slots: Array = []
		slots.resize(BOX_SIZE)
		slots.fill(null)
		for si3 in range(BOX_SIZE):
			var moff := 0x04 + (bi3 * BOX_SIZE + si3) * BOX_MON_SIZE
			var bm := decode_box_mon(st, moff)
			if not bm.is_empty():
				slots[si3] = bm
		boxes.append({"name": bname, "slots": slots})
	var pc := {"current_box": clampi(cur_box, 0, BOX_COUNT - 1), "boxes": boxes}
	var frontier: Dictionary = {}
	var systems := {
		"version": 2, "pokedex": pokedex, "pc": pc, "frontier": frontier, "records": recs,
		"berry_powder": powder_dec,
	}
	var hof := {"records": recs.duplicate(true), "flag_game_clear": game_clear_flag}
	if not hof_teams.is_empty():
		hof["teams"] = hof_teams
	var play_time_text := "%d:%02d" % [hours, minutes]
	var sb2_out := {
		"player_name": name, "player_gender": gender,
		"player_trainer_id": tid,
		"play_time": {"hours": hours, "minutes": minutes, "seconds": seconds, "vblanks": vblanks, "maxed": hours >= 999},
		"pokedex": pokedex, "frontier": frontier,
		"special_save_warp_flags": special,
		"encryption_key": key,
		"berry_powder": powder_dec,
		"rng_state": "0",
	}
	var sb1_out := {
		"map": map_name, "x": px, "y": py, "dir": 1,
		"vars": vars, "flags": flags, "party": party, "bag": bag,
		"money": money, "coins": coins, "starter_choice": -1,
		"systems": {"version": 2, "daycare": {}, "berries": {}, "pokeblocks": [], "records": recs,
			"clock": {}, "secret_base": {}, "ferry": {}, "safari": {}, "trick_house": {},
			"tent": {}, "ecard": {}, "mystery": {}, "shiny_rolls": [], "trade_log": [],
			"last_contest": {}, "frontier": {}, "pc": pc, "pokedex": pokedex},
	}
	var doc := {
		"slot": 1, "player_name": name, "player_gender": gender,
		"map": map_name, "x": px, "y": py, "dir": 1,
		"vars": vars, "flags": flags, "party": party, "bag": bag, "money": money,
		"player_trainer_id": tid, "play_time": play_time_text,
		"starter_choice": -1,
		"systems": {"version": 2, "pokedex": pokedex, "pc": pc, "records": recs},
		"SaveBlock2": sb2_out, "SaveBlock1": sb1_out,
		"PokemonStorage": pc, "HallOfFame": hof,
	}
	if powder_dec != 0:
		doc["berry_powder"] = powder_dec
	return {
		"doc": doc, "player_name": name, "player_gender": gender, "player_trainer_id": tid,
		"map": map_name, "x": px, "y": py, "money": money, "coins": coins,
		"party_count": party.size(), "bag_items": bag.size(),
		"flags_count": flags.size(), "vars_count": vars.size(),
		"pokedex_seen": pdx_seen.size(), "pokedex_owned": pdx_owned.size(),
		"pc_count": _pc_count_from_pc(pc), "hof_teams": hof_teams.size(),
		"encryption_key": key, "is_national": mode == 1 or nat_magic == 0xDA,
	}

static func _pc_count_from_pc(pc: Dictionary) -> int:
	var n := 0
	var boxes_v = pc.get("boxes", [])
	if boxes_v is Array:
		for b in (boxes_v as Array):
			if b is Dictionary and (b as Dictionary).get("slots") is Array:
				for s in ((b as Dictionary)["slots"] as Array):
					if s is Dictionary and str((s as Dictionary).get("species", "")) != "":
						n += 1
	return n

static func import_sav(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() != SAVE_FILE_SIZE:
		return {"ok": false, "error": "bad_size", "size": bytes.size()}
	var arr := Array(bytes)
	var slot_results: Array = []
	var best: Dictionary = {}
	var valid_count := 0
	for si in range(NUM_SAVE_SLOTS):
		var r := _read_sectors_to_blocks(arr, si)
		slot_results.append({"slot": si + 1, "status": str(r.get("status", "")), "counter": int(r.get("counter", 0))})
		if str(r.get("status", "")) == "ok":
			valid_count += 1
			if best.is_empty() or int(r.get("counter", 0)) > int(best.get("counter", 0)):
				best = r
				best["slot_index"] = si
	if best.is_empty():
		var both_empty := true
		for sr in slot_results:
			if str((sr as Dictionary).get("status", "")) != "empty":
				both_empty = false
		return {"ok": false, "error": "empty" if both_empty else "corrupt", "slots": slot_results}
	var hof_teams := _read_hof(arr)
	var core := _decode_sb1(best["sb2"] as Array, best["sb1"] as Array, best["st"] as Array, hof_teams)
	var doc: Dictionary = core["doc"] as Dictionary
	doc["slot"] = 1
	return {
		"ok": true, "data": doc, "slot": int(best.get("slot_index", 0)) + 1,
		"counter": int(best.get("counter", 0)), "slots": slot_results,
		"player_name": core["player_name"], "player_gender": core["player_gender"],
		"player_trainer_id": core["player_trainer_id"], "map": core["map"],
		"x": core["x"], "y": core["y"], "money": core["money"],
		"party_count": core["party_count"], "pc_count": core["pc_count"],
		"pokedex_seen": core["pokedex_seen"], "pokedex_owned": core["pokedex_owned"],
		"hof_teams": core["hof_teams"], "encryption_key": core["encryption_key"],
		"coins": core["coins"], "is_national": core["is_national"],
	}

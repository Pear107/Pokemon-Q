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
## 另有 data/charmap.json（GBA 文本）、data/save_constants.json（flags/vars/gameStats/trainers/maps/
## berry_trees/decorations/decoration_categories）、data/items.json / data/names.json /
## data/pokemon.json / data/moves.json / data/berries.json。
## 已建模字段：SaveBlock2 options/图鉴扩展/时钟/BP 与连胜；SaveBlock1 PC 道具、注册道具、方块、
## 树果地 128 槽、培育屋（2 槽 + 蛋 + 步数）、秘密基地（装饰 + 位置）、装饰库存 8 分类、
## 连接对战记录、巡回者、山丘时间、训练家名册等；装扮/邮件/TV/EventObject/神秘礼物等保持 0。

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
# ---- 特殊扇区 30/31（TryWriteSpecialSaveSector: u32 哨兵 0xB39D + 4092 字节源数据）----
const SPECIAL_SECTOR_SENTINEL := 0xB39D
const SPECIAL_SECTOR_DATA_SIZE := 4092
const TRAINER_HILL_FLOORS := 4
const TRAINER_HILL_TRAINERS_PER_FLOOR := 2
const TRAINER_HILL_TRAINER_SIZE := 0x148
const TRAINER_HILL_FLOOR_MAP_SIZE := 0x124
const TRAINER_HILL_FLOOR_SIZE := 0x3B8
const BATTLE_TOWER_MON_SIZE := 0x2C
const RECORDED_BATTLE_SIZE := 0xF80
const RECORDED_BATTLE_RECORD_SIZE := 664
# ---- 对象事件（SaveBlock1 @0xA30）与对象事件模板（@0xC70）----
const OBJECT_EVENTS_COUNT := 16
const OBJECT_EVENT_SIZE := 0x24
const OBJECT_EVENT_TEMPLATES_COUNT := 64
const OBJECT_EVENT_TEMPLATE_SIZE := 0x18
# ---- SaveBlock1 其余字段（偏移按 /tmp/pokeemerald 源码 + ARM -mabi=apcs-gnu 编译核对）----
const TV_SHOWS_COUNT := 25
const TV_SHOW_SIZE := 0x24
const POKE_NEWS_COUNT := 16
const MAIL_COUNT := 16
const MAIL_SIZE := 0x22
const CONTEST_WINNERS_COUNT := 13
const CONTEST_WINNER_SIZE := 0x20
const DEWFORD_TRENDS_COUNT := 5
const WONDER_NEWS_SIZE := 0x1BC
const WONDER_CARD_SIZE := 0x14C
const MYSTERY_GIFT_SIZE := 0x36C
const ENIGMA_BERRY_SIZE := 0x34
const RAM_SCRIPT_SIZE := 0x3EC
const TRAINER_HILL_MODES := 4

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

## 读出一段缓冲区并编码为 base64（用于原样保留对象事件等游戏运行时结构）
static func _slice_b64(buf: Array, off: int, size: int) -> String:
	var pb := PackedByteArray()
	pb.resize(size)
	for i in range(size):
		pb[i] = int(buf[off + i]) & 0xFF
	return Marshalls.raw_to_base64(pb)

static func _all_zero(buf: Array, off: int, size: int) -> bool:
	for i in range(size):
		if (int(buf[off + i]) & 0xFF) != 0:
			return false
	return true

## 将 base64 字符串或字节数组写入缓冲区（超出 cap 截断）
static func _write_raw_bytes(buf: Array, off: int, src, cap: int) -> void:
	if src is String:
		var txt := str(src)
		if txt == "":
			return
		var pb := Marshalls.base64_to_raw(txt)
		for i in range(mini(pb.size(), cap)):
			buf[off + i] = int(pb[i]) & 0xFF
	elif src is Array:
		var arr := src as Array
		for i in range(mini(arr.size(), cap)):
			buf[off + i] = int(arr[i]) & 0xFF

## 固定长度 GBA 文本：空串按全 0 padding 写入，非空串写字符 + 0xFF 终止符 + 0 padding。
static func _encode_text_block(text: String, size: int) -> Array:
	var out := _new_buf(size)
	if text == "":
		return out
	var nb := encode_gba_name(text, size, true)
	_copy_to(out, 0, nb, 0, size)
	return out

## 解码固定长度文本并写入字典；若原字节不是该文本的规范编码（如非零 padding / 非规范终止），
## 追加 `<key>_raw`（base64）保证往返逐字节一致。
static func _put_decoded_text(dst: Dictionary, key: String, buf: Array, off: int, size: int) -> void:
	var txt := decode_gba_name(buf, off, size)
	dst[key] = txt
	var canon := _encode_text_block(txt, size)
	for i in range(size):
		if int(canon[i]) != (int(buf[off + i]) & 0xFF):
			dst[key + "_raw"] = _slice_b64(buf, off, size)
			break

static func _write_decoded_text(buf: Array, off: int, size: int, d: Dictionary, key: String) -> void:
	var rawv = d.get(key + "_raw", null)
	if (rawv is String and str(rawv) != "") or rawv is Array:
		_write_raw_bytes(buf, off, rawv, size)
	else:
		var canon := _encode_text_block(str(d.get(key, "")), size)
		_copy_to(buf, off, canon, 0, size)

static func _put_decoded_text_lines(dst: Dictionary, key: String, buf: Array, off: int, count: int, line_size: int) -> void:
	var texts: Array = []
	var raws: Array = []
	var any_raw := false
	for i in range(count):
		var line_off := off + i * line_size
		var txt := decode_gba_name(buf, line_off, line_size)
		texts.append(txt)
		var canon := _encode_text_block(txt, line_size)
		var diff := false
		for j in range(line_size):
			if int(canon[j]) != (int(buf[line_off + j]) & 0xFF):
				diff = true
				break
		raws.append(_slice_b64(buf, line_off, line_size) if diff else "")
		if diff:
			any_raw = true
	dst[key] = texts
	if any_raw:
		dst[key + "_raw"] = raws

static func _write_decoded_text_lines(buf: Array, off: int, count: int, line_size: int, d: Dictionary, key: String) -> void:
	var texts_v = d.get(key, [])
	var raws_v = d.get(key + "_raw", [])
	for i in range(count):
		var line_off := off + i * line_size
		var raw_s := ""
		if raws_v is Array and i < (raws_v as Array).size():
			raw_s = str((raws_v as Array)[i])
		if raw_s != "":
			_write_raw_bytes(buf, line_off, raw_s, line_size)
		else:
			var txt := ""
			if texts_v is Array and i < (texts_v as Array).size():
				txt = str((texts_v as Array)[i])
			var canon := _encode_text_block(txt, line_size)
			_copy_to(buf, line_off, canon, 0, line_size)

## 宝可梦昵称编码：空昵称若带有导入时保留的原始字节（如全 0 等非规范 pad），原样写回。
static func _encode_mon_nickname(mon: Dictionary, default_name: String, length: int, with_eos: bool = true) -> Array:
	var nick := str(mon.get("nickname", default_name))
	if nick == "":
		var rawv = mon.get("nickname_raw", "")
		if (rawv is String and str(rawv) != "") or rawv is Array:
			var out := _new_buf(length)
			_write_raw_bytes(out, 0, rawv, length)
			return out
	return encode_gba_name(nick, length, with_eos)

## 空昵称原始字节与规范编码（with_eos -> FF 00...，否则全 0）不同时追加 nickname_raw 以保留。
static func _put_empty_nickname_raw(dst: Dictionary, buf: Array, off: int, length: int, with_eos: bool) -> void:
	if str(dst.get("nickname", "")) != "":
		return
	var canon := encode_gba_name("", length, with_eos)
	for i in range(length):
		if int(canon[i]) != (int(buf[off + i]) & 0xFF):
			dst["nickname_raw"] = _slice_b64(buf, off, length)
			return

static func _arr_int(src, idx: int, default_val: int = 0) -> int:
	if src is Array and idx >= 0 and idx < (src as Array).size():
		return int((src as Array)[idx])
	return default_val

static func _dget_int(d: Dictionary, key: String, default_val: int = 0) -> int:
	if d.has(key):
		return int(d[key])
	return default_val

static func _byte_sum(buf: Array, off: int, size: int) -> int:
	var total := 0
	for i in range(size):
		total = (total + (int(buf[off + i]) & 0xFF)) & 0xFFFFFFFF
	return total

static func _write_name_if(buf: Array, off: int, max_len: int, text: String) -> void:
	if text == "":
		return
	var nb := encode_gba_name(text, max_len, true)
	_copy_to(buf, off, nb, 0, max_len)

static func _resolve_species_id(raw) -> int:
	if raw is int or raw is float:
		return int(raw) & 0xFFFF
	var d := _data()
	var s := str(raw).strip_edges().to_upper()
	if s == "" or s == "NONE" or s == "SPECIES_NONE":
		return 0
	if s.begins_with("SPECIES_"):
		s = s.substr(8)
	if s.is_valid_int():
		return int(s) & 0xFFFF
	return int((d["species_ids"] as Dictionary).get(s, 0)) & 0xFFFF

static func _resolve_move_id(raw) -> int:
	if raw is int or raw is float:
		return int(raw) & 0xFFFF
	var d := _data()
	var s := str(raw).strip_edges().to_upper()
	if s == "" or s == "NONE" or s == "MOVE_NONE":
		return 0
	if s.begins_with("MOVE_"):
		s = s.substr(5)
	if s.is_valid_int():
		return int(s) & 0xFFFF
	return int((d["moves"] as Dictionary).get(s, 0)) & 0xFFFF

static func _resolve_item_field(raw) -> int:
	if raw is int or raw is float:
		return int(raw) & 0xFFFF
	var s := str(raw).strip_edges().to_upper()
	if s == "" or s == "NONE" or s == "ITEM_NONE":
		return 0
	var r := resolve_item_id(s)
	if r > 0:
		return r
	if s.begins_with("ITEM_"):
		s = s.substr(5)
	if s.is_valid_int():
		return int(s) & 0xFFFF
	return 0

static func _move_field_from_id(mid: int) -> String:
	if mid == 0:
		return ""
	var mn := str((_data()["moves_by_id"] as Dictionary).get(mid, ""))
	return mn if mn != "" else str(mid)

static func _item_field_from_id(iid: int) -> String:
	if iid == 0:
		return "ITEM_NONE"
	var k := item_key_from_id(iid)
	if k == "ITEM_NONE":
		return "ITEM_%d" % iid
	return k

# ---------------------------------------------------------------------------
# 对象事件（16 × 0x24）与对象事件模板（64 × 0x18）逐字段编解码
# ---------------------------------------------------------------------------
static func _decode_object_event(buf: Array, off: int) -> Dictionary:
	var f := _r32(buf, off)
	var dirs := _r16(buf, off + 0x18)
	var rr := (dirs >> 8) & 0xFF
	var elev := _r8(buf, off + 0x0B)
	return {
		"active": (f & 1) != 0,
		"single_movement_active": (f & 2) != 0,
		"trigger_ground_effects_on_move": (f & 4) != 0,
		"trigger_ground_effects_on_stop": (f & 8) != 0,
		"disable_covering_ground_effects": (f & 16) != 0,
		"landing_jump": (f & 32) != 0,
		"held_movement_active": (f & 64) != 0,
		"held_movement_finished": (f & 128) != 0,
		"frozen": (f & 256) != 0,
		"facing_direction_locked": (f & 512) != 0,
		"disable_anim": (f & 1024) != 0,
		"enable_anim": (f & 2048) != 0,
		"inanimate": (f & 4096) != 0,
		"invisible": (f & 8192) != 0,
		"off_screen": (f & 16384) != 0,
		"tracked_by_camera": (f & 32768) != 0,
		"is_player": (f & 65536) != 0,
		"has_reflection": (f & 131072) != 0,
		"in_short_grass": (f & 262144) != 0,
		"in_shallow_flowing_water": (f & 524288) != 0,
		"in_sand_pile": (f & 1048576) != 0,
		"in_hot_springs": (f & 2097152) != 0,
		"has_shadow": (f & 4194304) != 0,
		"sprite_anim_paused_backup": (f & 8388608) != 0,
		"sprite_affine_anim_paused_backup": (f & 16777216) != 0,
		"disable_jump_landing_ground_effect": (f & 33554432) != 0,
		"fixed_priority": (f & 67108864) != 0,
		"hide_reflection": (f & 134217728) != 0,
		"flags_padding": (f >> 28) & 0xF,
		"sprite_id": _r8(buf, off + 0x04),
		"graphics_id": _r8(buf, off + 0x05),
		"movement_type": _r8(buf, off + 0x06),
		"trainer_type": _r8(buf, off + 0x07),
		"local_id": _r8(buf, off + 0x08),
		"map_num": _r8(buf, off + 0x09),
		"map_group": _r8(buf, off + 0x0A),
		"current_elevation": elev & 0xF,
		"previous_elevation": (elev >> 4) & 0xF,
		"initial_x": _r16s(buf, off + 0x0C),
		"initial_y": _r16s(buf, off + 0x0E),
		"current_x": _r16s(buf, off + 0x10),
		"current_y": _r16s(buf, off + 0x12),
		"previous_x": _r16s(buf, off + 0x14),
		"previous_y": _r16s(buf, off + 0x16),
		"facing_direction": dirs & 0xF,
		"movement_direction": (dirs >> 4) & 0xF,
		"range_x": rr & 0xF,
		"range_y": (rr >> 4) & 0xF,
		"field_effect_sprite_id": _r8(buf, off + 0x1A),
		"warp_arrow_sprite_id": _r8(buf, off + 0x1B),
		"movement_action_id": _r8(buf, off + 0x1C),
		"trainer_range_berry_tree_id": _r8(buf, off + 0x1D),
		"current_metatile_behavior": _r8(buf, off + 0x1E),
		"previous_metatile_behavior": _r8(buf, off + 0x1F),
		"previous_movement_direction": _r8(buf, off + 0x20),
		"direction_sequence_index": _r8(buf, off + 0x21),
		"player_copyable_movement": _r8(buf, off + 0x22),
		"padding": _r8(buf, off + 0x23),
	}

static func _encode_object_event(buf: Array, off: int, e: Dictionary) -> void:
	var f := 0
	var bit_keys := [
		"active", "single_movement_active", "trigger_ground_effects_on_move",
		"trigger_ground_effects_on_stop", "disable_covering_ground_effects",
		"landing_jump", "held_movement_active", "held_movement_finished",
		"frozen", "facing_direction_locked", "disable_anim", "enable_anim",
		"inanimate", "invisible", "off_screen", "tracked_by_camera",
		"is_player", "has_reflection", "in_short_grass", "in_shallow_flowing_water",
		"in_sand_pile", "in_hot_springs", "has_shadow", "sprite_anim_paused_backup",
		"sprite_affine_anim_paused_backup", "disable_jump_landing_ground_effect",
		"fixed_priority", "hide_reflection",
	]
	for bi in range(bit_keys.size()):
		if bool(e.get(str(bit_keys[bi]), false)):
			f |= (1 << bi)
	f |= (int(e.get("flags_padding", 0)) & 0xF) << 28
	_w32(buf, off, f)
	_w8(buf, off + 0x04, int(e.get("sprite_id", 0)))
	_w8(buf, off + 0x05, int(e.get("graphics_id", 0)))
	_w8(buf, off + 0x06, int(e.get("movement_type", 0)))
	_w8(buf, off + 0x07, int(e.get("trainer_type", 0)))
	_w8(buf, off + 0x08, int(e.get("local_id", 0)))
	_w8(buf, off + 0x09, int(e.get("map_num", 0)))
	_w8(buf, off + 0x0A, int(e.get("map_group", 0)))
	_w8(buf, off + 0x0B, (int(e.get("current_elevation", 0)) & 0xF) | ((int(e.get("previous_elevation", 0)) & 0xF) << 4))
	_w16(buf, off + 0x0C, int(e.get("initial_x", 0)))
	_w16(buf, off + 0x0E, int(e.get("initial_y", 0)))
	_w16(buf, off + 0x10, int(e.get("current_x", 0)))
	_w16(buf, off + 0x12, int(e.get("current_y", 0)))
	_w16(buf, off + 0x14, int(e.get("previous_x", 0)))
	_w16(buf, off + 0x16, int(e.get("previous_y", 0)))
	var dirs := (int(e.get("facing_direction", 0)) & 0xF) \
		| ((int(e.get("movement_direction", 0)) & 0xF) << 4) \
		| ((int(e.get("range_x", 0)) & 0xF) << 8) \
		| ((int(e.get("range_y", 0)) & 0xF) << 12)
	_w16(buf, off + 0x18, dirs)
	_w8(buf, off + 0x1A, int(e.get("field_effect_sprite_id", 0)))
	_w8(buf, off + 0x1B, int(e.get("warp_arrow_sprite_id", 0)))
	_w8(buf, off + 0x1C, int(e.get("movement_action_id", 0)))
	_w8(buf, off + 0x1D, int(e.get("trainer_range_berry_tree_id", 0)))
	_w8(buf, off + 0x1E, int(e.get("current_metatile_behavior", 0)))
	_w8(buf, off + 0x1F, int(e.get("previous_metatile_behavior", 0)))
	_w8(buf, off + 0x20, int(e.get("previous_movement_direction", 0)))
	_w8(buf, off + 0x21, int(e.get("direction_sequence_index", 0)))
	_w8(buf, off + 0x22, int(e.get("player_copyable_movement", 0)))
	_w8(buf, off + 0x23, int(e.get("padding", 0)))

static func _encode_object_events(src) -> Array:
	var buf := _new_buf(OBJECT_EVENTS_COUNT * OBJECT_EVENT_SIZE)
	if src is Array:
		var arr := src as Array
		if arr.is_empty():
			return buf
		if arr[0] is int or arr[0] is float:
			_write_raw_bytes(buf, 0, arr, buf.size())
			return buf
		for i in range(mini(arr.size(), OBJECT_EVENTS_COUNT)):
			if arr[i] is Dictionary:
				_encode_object_event(buf, i * OBJECT_EVENT_SIZE, arr[i] as Dictionary)
	elif src is String:
		_write_raw_bytes(buf, 0, src, buf.size())
	return buf

static func _decode_object_event_template(buf: Array, off: int) -> Dictionary:
	var rng := _r16(buf, off + 0x0A)
	return {
		"local_id": _r8(buf, off + 0x00),
		"graphics_id": _r8(buf, off + 0x01),
		"kind": _r8(buf, off + 0x02),
		"padding1": _r8(buf, off + 0x03),
		"x": _r16s(buf, off + 0x04),
		"y": _r16s(buf, off + 0x06),
		"elevation": _r8(buf, off + 0x08),
		"movement_type": _r8(buf, off + 0x09),
		"movement_range_x": rng & 0xF,
		"movement_range_y": (rng >> 4) & 0xF,
		"padding2": (rng >> 8) & 0xFF,
		"trainer_type": _r16(buf, off + 0x0C),
		"trainer_range_berry_tree_id": _r16(buf, off + 0x0E),
		"script": _r32(buf, off + 0x10),
		"flag_id": _r16(buf, off + 0x14),
		"padding3": _r16(buf, off + 0x16),
	}

static func _encode_object_event_template(buf: Array, off: int, t: Dictionary) -> void:
	_w8(buf, off + 0x00, int(t.get("local_id", 0)))
	_w8(buf, off + 0x01, int(t.get("graphics_id", 0)))
	_w8(buf, off + 0x02, int(t.get("kind", 0)))
	_w8(buf, off + 0x03, int(t.get("padding1", 0)))
	_w16(buf, off + 0x04, int(t.get("x", 0)))
	_w16(buf, off + 0x06, int(t.get("y", 0)))
	_w8(buf, off + 0x08, int(t.get("elevation", 0)))
	_w8(buf, off + 0x09, int(t.get("movement_type", 0)))
	var rng := (int(t.get("movement_range_x", 0)) & 0xF) \
		| ((int(t.get("movement_range_y", 0)) & 0xF) << 4) \
		| ((int(t.get("padding2", 0)) & 0xFF) << 8)
	_w16(buf, off + 0x0A, rng)
	_w16(buf, off + 0x0C, int(t.get("trainer_type", 0)))
	_w16(buf, off + 0x0E, int(t.get("trainer_range_berry_tree_id", 0)))
	_w32(buf, off + 0x10, int(t.get("script", 0)))
	_w16(buf, off + 0x14, int(t.get("flag_id", 0)))
	_w16(buf, off + 0x16, int(t.get("padding3", 0)))

static func _encode_object_event_templates(src) -> Array:
	var buf := _new_buf(OBJECT_EVENT_TEMPLATES_COUNT * OBJECT_EVENT_TEMPLATE_SIZE)
	if src is Array:
		var arr := src as Array
		if arr.is_empty():
			return buf
		if arr[0] is int or arr[0] is float:
			_write_raw_bytes(buf, 0, arr, buf.size())
			return buf
		for i in range(mini(arr.size(), OBJECT_EVENT_TEMPLATES_COUNT)):
			if arr[i] is Dictionary:
				_encode_object_event_template(buf, i * OBJECT_EVENT_TEMPLATE_SIZE, arr[i] as Dictionary)
	elif src is String:
		_write_raw_bytes(buf, 0, src, buf.size())
	return buf

# ---------------------------------------------------------------------------
# 扇区 30（Trainer Hill Challenge）与扇区 31（Recorded Battle）逐字段编解码
# ---------------------------------------------------------------------------
static func _decode_battle_tower_mon(buf: Array, off: int) -> Dictionary:
	var d := _data()
	var sid := _r16(buf, off + 0)
	var sp := ""
	if sid != 0:
		sp = str((d["species_by_id"] as Dictionary).get(sid, str(sid)))
	var moves: Array = []
	for mi in range(4):
		moves.append(_move_field_from_id(_r16(buf, off + 4 + mi * 2)))
	var ivw := _r32(buf, off + 24)
	return {
		"species": sp,
		"held_item": _item_field_from_id(_r16(buf, off + 2)),
		"moves": moves,
		"level": _r8(buf, off + 12),
		"pp_bonuses": _r8(buf, off + 13),
		"evs": {
			"hp": _r8(buf, off + 14), "attack": _r8(buf, off + 15),
			"defense": _r8(buf, off + 16), "speed": _r8(buf, off + 17),
			"sp_attack": _r8(buf, off + 18), "sp_defense": _r8(buf, off + 19),
		},
		"ot_id": _r32(buf, off + 20),
		"ivs": {
			"hp": (ivw >> 0) & 0x1F, "attack": (ivw >> 5) & 0x1F,
			"defense": (ivw >> 10) & 0x1F, "speed": (ivw >> 15) & 0x1F,
			"sp_attack": (ivw >> 20) & 0x1F, "sp_defense": (ivw >> 25) & 0x1F,
		},
		"iv_gap": (ivw >> 30) & 1,
		"ability_num": (ivw >> 31) & 1,
		"personality": _r32(buf, off + 28),
		"nickname": decode_gba_name(buf, off + 32, 11),
		"friendship": _r8(buf, off + 43),
	}

static func _encode_battle_tower_mon(buf: Array, off: int, m: Dictionary) -> void:
	_w16(buf, off + 0, _resolve_species_id(m.get("species", "")))
	_w16(buf, off + 2, _resolve_item_field(m.get("held_item", "ITEM_NONE")))
	var moves_v = m.get("moves", [])
	if moves_v is Array:
		var moves := moves_v as Array
		for mi in range(mini(moves.size(), 4)):
			_w16(buf, off + 4 + mi * 2, _resolve_move_id(moves[mi]))
	_w8(buf, off + 12, int(m.get("level", 0)))
	_w8(buf, off + 13, int(m.get("pp_bonuses", 0)))
	var evs: Dictionary = m.get("evs", {}) as Dictionary if m.get("evs") is Dictionary else {}
	_w8(buf, off + 14, int(evs.get("hp", 0)))
	_w8(buf, off + 15, int(evs.get("attack", 0)))
	_w8(buf, off + 16, int(evs.get("defense", 0)))
	_w8(buf, off + 17, int(evs.get("speed", 0)))
	_w8(buf, off + 18, int(evs.get("sp_attack", 0)))
	_w8(buf, off + 19, int(evs.get("sp_defense", 0)))
	_w32(buf, off + 20, int(m.get("ot_id", 0)))
	var ivs: Dictionary = m.get("ivs", {}) as Dictionary if m.get("ivs") is Dictionary else {}
	var ivw := (int(ivs.get("hp", 0)) & 0x1F) \
		| ((int(ivs.get("attack", 0)) & 0x1F) << 5) \
		| ((int(ivs.get("defense", 0)) & 0x1F) << 10) \
		| ((int(ivs.get("speed", 0)) & 0x1F) << 15) \
		| ((int(ivs.get("sp_attack", 0)) & 0x1F) << 20) \
		| ((int(ivs.get("sp_defense", 0)) & 0x1F) << 25) \
		| ((int(m.get("iv_gap", 0)) & 1) << 30) \
		| ((int(m.get("ability_num", 0)) & 1) << 31)
	_w32(buf, off + 24, ivw)
	_w32(buf, off + 28, int(m.get("personality", 0)))
	_write_name_if(buf, off + 32, 11, str(m.get("nickname", "")))
	_w8(buf, off + 43, int(m.get("friendship", 0)))

static func _decode_trainer_hill_trainer(buf: Array, off: int) -> Dictionary:
	var speeches: Array = []
	for si in range(4):
		var arr: Array = []
		for wi in range(6):
			arr.append(_r16(buf, off + 16 + si * 12 + wi * 2))
		speeches.append(arr)
	var mons: Array = []
	for mi in range(6):
		mons.append(_decode_battle_tower_mon(buf, off + 64 + mi * BATTLE_TOWER_MON_SIZE))
	return {
		"name": decode_gba_name(buf, off, 11),
		"facility_class": _r8(buf, off + 11),
		"unused": _r32(buf, off + 12),
		"speech_before": speeches[0], "speech_win": speeches[1],
		"speech_lose": speeches[2], "speech_after": speeches[3],
		"mons": mons,
	}

static func _encode_trainer_hill_trainer(buf: Array, off: int, t: Dictionary) -> void:
	_write_name_if(buf, off, 11, str(t.get("name", "")))
	_w8(buf, off + 11, int(t.get("facility_class", 0)))
	_w32(buf, off + 12, int(t.get("unused", 0)))
	var speech_keys := ["speech_before", "speech_win", "speech_lose", "speech_after"]
	for si in range(4):
		var sv = t.get(str(speech_keys[si]), [])
		if sv is Array:
			var sa := sv as Array
			for wi in range(mini(sa.size(), 6)):
				_w16(buf, off + 16 + si * 12 + wi * 2, int(sa[wi]))
	var mons_v = t.get("mons", [])
	if mons_v is Array:
		var mons := mons_v as Array
		for mi in range(mini(mons.size(), 6)):
			if mons[mi] is Dictionary:
				_encode_battle_tower_mon(buf, off + 64 + mi * BATTLE_TOWER_MON_SIZE, mons[mi] as Dictionary)

static func _decode_trainer_hill_floor_map(buf: Array, off: int) -> Dictionary:
	var meta: Array = []
	for i in range(256):
		meta.append(_r8(buf, off + i))
	var coll: Array = []
	for ci in range(16):
		coll.append(_r16(buf, off + 0x100 + ci * 2))
	return {
		"metatile_data": meta,
		"collision_data": coll,
		"trainer_coords": [_r8(buf, off + 0x120), _r8(buf, off + 0x121)],
		"trainer_directions": _r8(buf, off + 0x122),
		"trainer_ranges": _r8(buf, off + 0x123),
	}

static func _encode_trainer_hill_floor_map(buf: Array, off: int, m: Dictionary) -> void:
	var meta_v = m.get("metatile_data", [])
	if meta_v is String:
		var pb := Marshalls.base64_to_raw(str(meta_v))
		for i in range(mini(pb.size(), 256)):
			buf[off + i] = int(pb[i]) & 0xFF
	elif meta_v is Array:
		var ma := meta_v as Array
		for i in range(mini(ma.size(), 256)):
			buf[off + i] = int(ma[i]) & 0xFF
	var coll_v = m.get("collision_data", [])
	if coll_v is Array:
		var ca := coll_v as Array
		for ci in range(mini(ca.size(), 16)):
			_w16(buf, off + 0x100 + ci * 2, int(ca[ci]))
	var tc_v = m.get("trainer_coords", [])
	if tc_v is Array:
		var tc := tc_v as Array
		for ti in range(mini(tc.size(), 2)):
			_w8(buf, off + 0x120 + ti, int(tc[ti]))
	_w8(buf, off + 0x122, int(m.get("trainer_directions", 0)))
	_w8(buf, off + 0x123, int(m.get("trainer_ranges", 0)))

static func _decode_trainer_hill_floor(buf: Array, off: int) -> Dictionary:
	return {
		"trainer_num1": _r8(buf, off + 0),
		"trainer_num2": _r8(buf, off + 1),
		"padding": _r16(buf, off + 2),
		"trainers": [
			_decode_trainer_hill_trainer(buf, off + 4),
			_decode_trainer_hill_trainer(buf, off + 4 + TRAINER_HILL_TRAINER_SIZE),
		],
		"map": _decode_trainer_hill_floor_map(buf, off + 0x294),
	}

static func _encode_trainer_hill_floor(buf: Array, off: int, f: Dictionary) -> void:
	_w8(buf, off + 0, int(f.get("trainer_num1", 0)))
	_w8(buf, off + 1, int(f.get("trainer_num2", 0)))
	_w16(buf, off + 2, int(f.get("padding", 0)))
	var tr_v = f.get("trainers", [])
	if tr_v is Array:
		var tr := tr_v as Array
		for ti in range(mini(tr.size(), 2)):
			if tr[ti] is Dictionary:
				_encode_trainer_hill_trainer(buf, off + 4 + ti * TRAINER_HILL_TRAINER_SIZE, tr[ti] as Dictionary)
	var map_v = f.get("map", {})
	if map_v is Dictionary:
		_encode_trainer_hill_floor_map(buf, off + 0x294, map_v as Dictionary)

static func _decode_trainer_hill_challenge(src: Array) -> Dictionary:
	var csum := _r32(src, 4)
	var calc := _byte_sum(src, 8, TRAINER_HILL_FLOORS * TRAINER_HILL_FLOOR_SIZE)
	var floors: Array = []
	for fi in range(TRAINER_HILL_FLOORS):
		floors.append(_decode_trainer_hill_floor(src, 8 + fi * TRAINER_HILL_FLOOR_SIZE))
	return {
		"num_trainers": _r8(src, 0), "unused1": _r8(src, 1), "num_floors": _r8(src, 2),
		"padding": _r8(src, 3),
		"checksum": csum, "checksum_valid": csum == calc,
		"floors": floors,
	}

static func _encode_trainer_hill_challenge(d: Dictionary) -> Array:
	var src := _new_buf(SPECIAL_SECTOR_DATA_SIZE)
	_w8(src, 0, int(d.get("num_trainers", 0)))
	_w8(src, 1, int(d.get("unused1", 0)))
	_w8(src, 2, int(d.get("num_floors", 0)))
	_w8(src, 3, int(d.get("padding", 0)))
	var floors_v = d.get("floors", [])
	if floors_v is Array:
		var floors := floors_v as Array
		for fi in range(mini(floors.size(), TRAINER_HILL_FLOORS)):
			if floors[fi] is Dictionary:
				_encode_trainer_hill_floor(src, 8 + fi * TRAINER_HILL_FLOOR_SIZE, floors[fi] as Dictionary)
	var recalc := bool(d.get("recalc_checksum", false)) or not d.has("checksum")
	if recalc:
		_w32(src, 4, _byte_sum(src, 8, TRAINER_HILL_FLOORS * TRAINER_HILL_FLOOR_SIZE))
	else:
		_w32(src, 4, int(d.get("checksum", 0)))
	return src

static func _decode_recorded_mon(buf: Array, off: int) -> Dictionary:
	if _all_zero(buf, off, PARTY_MON_SIZE):
		return {}
	var mon := decode_party_mon(buf, off)
	if mon.is_empty():
		return {"raw": _slice_b64(buf, off, PARTY_MON_SIZE)}
	mon["status"] = _r32(buf, off + 80)
	mon["level"] = _r8(buf, off + 84)
	mon["mail"] = _r8(buf, off + 85)
	mon["hp"] = _r16(buf, off + 86)
	mon["max_hp"] = _r16(buf, off + 88)
	mon["attack"] = _r16(buf, off + 90)
	mon["defense"] = _r16(buf, off + 92)
	mon["speed"] = _r16(buf, off + 94)
	mon["sp_attack"] = _r16(buf, off + 96)
	mon["sp_defense"] = _r16(buf, off + 98)
	return mon

static func _encode_recorded_mon(buf: Array, off: int, mon: Dictionary) -> void:
	if mon.has("raw"):
		var txt := str(mon.get("raw", ""))
		if txt != "":
			var pb := Marshalls.base64_to_raw(txt)
			for i in range(mini(pb.size(), PARTY_MON_SIZE)):
				buf[off + i] = int(pb[i]) & 0xFF
		return
	var ctx := {"player_name": str(mon.get("ot_name", "")), "player_trainer_id": int(mon.get("ot_id", 0))}
	var pm := encode_party_mon(mon, ctx)
	_copy_to(buf, off, pm, 0, PARTY_MON_SIZE)
	_w32(buf, off + 80, int(mon.get("status", 0)))
	if mon.has("level"):
		_w8(buf, off + 84, int(mon.get("level", 0)))
	_w8(buf, off + 85, int(mon.get("mail", 0)))
	var stat_defs := [
		["hp", 86], ["max_hp", 88], ["attack", 90], ["defense", 92],
		["speed", 94], ["sp_attack", 96], ["sp_defense", 98],
	]
	for sd in stat_defs:
		var key := str((sd as Array)[0])
		if mon.has(key):
			_w16(buf, off + int((sd as Array)[1]), int(mon[key]))

static func _decode_recorded_battle(src: Array) -> Dictionary:
	var pp: Array = []
	for i in range(6):
		var m := _decode_recorded_mon(src, 0 + i * PARTY_MON_SIZE)
		if not m.is_empty():
			pp.append(m)
	var op: Array = []
	for i2 in range(6):
		var m2 := _decode_recorded_mon(src, 600 + i2 * PARTY_MON_SIZE)
		if not m2.is_empty():
			op.append(m2)
	var names: Array = []
	for i3 in range(4):
		names.append(decode_gba_name(src, 1200 + i3 * 8, 8))
	var genders: Array = []
	var tids: Array = []
	var langs: Array = []
	var battlers: Array = []
	for i4 in range(4):
		genders.append(_r8(src, 1232 + i4))
		tids.append(_r32(src, 1236 + i4 * 4))
		langs.append(_r8(src, 1252 + i4))
		battlers.append(_r8(src, 1264 + i4))
	var opt_byte := _r8(src, 1279)
	var speech: Array = []
	for wi in range(6):
		speech.append(_r16(src, 1294 + wi * 2))
	var records: Array = []
	for bi in range(4):
		records.append(_slice_b64(src, 1308 + bi * RECORDED_BATTLE_RECORD_SIZE, RECORDED_BATTLE_RECORD_SIZE))
	var csum := _r32(src, 3964)
	var calc := _byte_sum(src, 0, 3964)
	return {
		"player_party": pp, "opponent_party": op,
		"players_name": names, "players_gender": genders,
		"players_trainer_id": tids, "players_language": langs,
		"rng_seed": _r32(src, 1256), "battle_flags": _r32(src, 1260),
		"players_battler": battlers,
		"opponent_a": _r16(src, 1268), "opponent_b": _r16(src, 1270),
		"partner_id": _r16(src, 1272), "multiplayer_id": _r16(src, 1274),
		"lvl_mode": _r8(src, 1276), "frontier_facility": _r8(src, 1277),
		"frontier_brain_symbol": _r8(src, 1278),
		"battle_scene": opt_byte & 1, "text_speed": (opt_byte >> 1) & 0x7,
		"options_padding": (opt_byte >> 4) & 0xF,
		"ai_scripts": _r32(src, 1280),
		"record_mix_friend_name": decode_gba_name(src, 1284, 8),
		"record_mix_friend_class": _r8(src, 1292),
		"apprentice_id": _r8(src, 1293),
		"easy_chat_speech": speech,
		"record_mix_friend_language": _r8(src, 1306),
		"apprentice_language": _r8(src, 1307),
		"battle_record": records,
		"checksum": csum, "checksum_valid": csum == calc,
	}

static func _encode_recorded_battle(d: Dictionary) -> Array:
	var src := _new_buf(SPECIAL_SECTOR_DATA_SIZE)
	var pp_v = d.get("player_party", [])
	if pp_v is Array:
		var pp := pp_v as Array
		for i in range(mini(pp.size(), 6)):
			if pp[i] is Dictionary:
				_encode_recorded_mon(src, 0 + i * PARTY_MON_SIZE, pp[i] as Dictionary)
	var op_v = d.get("opponent_party", [])
	if op_v is Array:
		var op := op_v as Array
		for i2 in range(mini(op.size(), 6)):
			if op[i2] is Dictionary:
				_encode_recorded_mon(src, 600 + i2 * PARTY_MON_SIZE, op[i2] as Dictionary)
	var names_v = d.get("players_name", [])
	if names_v is Array:
		var names := names_v as Array
		for i3 in range(mini(names.size(), 4)):
			_write_name_if(src, 1200 + i3 * 8, 8, str(names[i3]))
	var genders_v = d.get("players_gender", [])
	if genders_v is Array:
		var ga := genders_v as Array
		for i4 in range(mini(ga.size(), 4)):
			_w8(src, 1232 + i4, int(ga[i4]))
	var tids_v = d.get("players_trainer_id", [])
	if tids_v is Array:
		var ta := tids_v as Array
		for i5 in range(mini(ta.size(), 4)):
			_w32(src, 1236 + i5 * 4, int(ta[i5]))
	var langs_v = d.get("players_language", [])
	if langs_v is Array:
		var la := langs_v as Array
		for i6 in range(mini(la.size(), 4)):
			_w8(src, 1252 + i6, int(la[i6]))
	_w32(src, 1256, int(d.get("rng_seed", 0)))
	_w32(src, 1260, int(d.get("battle_flags", 0)))
	var bat_v = d.get("players_battler", [])
	if bat_v is Array:
		var ba := bat_v as Array
		for i7 in range(mini(ba.size(), 4)):
			_w8(src, 1264 + i7, int(ba[i7]))
	_w16(src, 1268, int(d.get("opponent_a", 0)))
	_w16(src, 1270, int(d.get("opponent_b", 0)))
	_w16(src, 1272, int(d.get("partner_id", 0)))
	_w16(src, 1274, int(d.get("multiplayer_id", 0)))
	_w8(src, 1276, int(d.get("lvl_mode", 0)))
	_w8(src, 1277, int(d.get("frontier_facility", 0)))
	_w8(src, 1278, int(d.get("frontier_brain_symbol", 0)))
	var opt_byte := (int(d.get("battle_scene", 0)) & 1) \
		| ((int(d.get("text_speed", 0)) & 0x7) << 1) \
		| ((int(d.get("options_padding", 0)) & 0xF) << 4)
	_w8(src, 1279, opt_byte)
	_w32(src, 1280, int(d.get("ai_scripts", 0)))
	_write_name_if(src, 1284, 8, str(d.get("record_mix_friend_name", "")))
	_w8(src, 1292, int(d.get("record_mix_friend_class", 0)))
	_w8(src, 1293, int(d.get("apprentice_id", 0)))
	var sp_v = d.get("easy_chat_speech", [])
	if sp_v is Array:
		var spa := sp_v as Array
		for wi in range(mini(spa.size(), 6)):
			_w16(src, 1294 + wi * 2, int(spa[wi]))
	_w8(src, 1306, int(d.get("record_mix_friend_language", 0)))
	_w8(src, 1307, int(d.get("apprentice_language", 0)))
	var br_v = d.get("battle_record", [])
	if br_v is Array:
		var bra := br_v as Array
		for bi in range(mini(bra.size(), 4)):
			var boff := 1308 + bi * RECORDED_BATTLE_RECORD_SIZE
			if bra[bi] is String:
				var txt := str(bra[bi])
				if txt != "":
					var pb := Marshalls.base64_to_raw(txt)
					for j in range(mini(pb.size(), RECORDED_BATTLE_RECORD_SIZE)):
						src[boff + j] = int(pb[j]) & 0xFF
			elif bra[bi] is Array:
				var ba2 := bra[bi] as Array
				for j2 in range(mini(ba2.size(), RECORDED_BATTLE_RECORD_SIZE)):
					src[boff + j2] = int(ba2[j2]) & 0xFF
	var recalc := bool(d.get("recalc_checksum", false)) or not d.has("checksum")
	if recalc:
		_w32(src, 3964, _byte_sum(src, 0, 3964))
	else:
		_w32(src, 3964, int(d.get("checksum", 0)))
	return src

static func _write_special_sector(out: Array, phys_sector: int, src: Array) -> void:
	var base := phys_sector * SECTOR_SIZE
	_w32(out, base, SPECIAL_SECTOR_SENTINEL)
	for i in range(SPECIAL_SECTOR_DATA_SIZE):
		out[base + 4 + i] = int(src[i]) & 0xFF

static func _read_special_sector_src(arr: Array, phys_sector: int) -> Array:
	var base := phys_sector * SECTOR_SIZE
	if base + SECTOR_SIZE > arr.size():
		return []
	if _r32(arr, base) != SPECIAL_SECTOR_SENTINEL:
		return []
	var src := _new_buf(SPECIAL_SECTOR_DATA_SIZE)
	for i in range(SPECIAL_SECTOR_DATA_SIZE):
		src[i] = int(arr[base + 4 + i]) & 0xFF
	return src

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
		"berry_trees": {}, "berry_tree_by_id": {}, "berry_recs": {}, "berry_key_by_id": {},
		"decorations": {}, "decor_by_id": {}, "decor_cat": {},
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
		var bt = scd.get("berry_trees", {})
		if bt is Dictionary:
			for kb in (bt as Dictionary).keys():
				var ib := int((bt as Dictionary)[kb])
				(d["berry_trees"] as Dictionary)[str(kb)] = ib
				if not (d["berry_tree_by_id"] as Dictionary).has(ib):
					(d["berry_tree_by_id"] as Dictionary)[ib] = str(kb)
		var dc = scd.get("decorations", {})
		if dc is Dictionary:
			for kd in (dc as Dictionary).keys():
				var idd := int((dc as Dictionary)[kd])
				(d["decorations"] as Dictionary)[str(kd)] = idd
				if not (d["decor_by_id"] as Dictionary).has(idd):
					(d["decor_by_id"] as Dictionary)[idd] = str(kd)
		var dcc = scd.get("decoration_categories", {})
		if dcc is Dictionary:
			for kc in (dcc as Dictionary).keys():
				(d["decor_cat"] as Dictionary)[int(str(kc))] = str((dcc as Dictionary)[kc]).to_upper()
	var bd = _read_json("res://data/berries.json")
	if bd is Dictionary:
		var bsv = (bd as Dictionary).get("berries", {})
		if bsv is Dictionary:
			for kb2 in (bsv as Dictionary).keys():
				var br = (bsv as Dictionary)[kb2]
				if br is Dictionary:
					var bid := int((br as Dictionary).get("id", 0))
					var bkey := str(kb2).to_upper()
					(d["berry_recs"] as Dictionary)[bkey] = br
					if bid > 0 and not (d["berry_key_by_id"] as Dictionary).has(bid):
						(d["berry_key_by_id"] as Dictionary)[bid] = bkey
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
		if b == 0xFF:
			break
		if b == 0:
			s += " "
		elif dec.has(b):
			s += str(dec[b])
	s = s.rstrip(" ")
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
# 有符号读 / 时钟 / 装饰 / 培育屋蛋辅助
# ---------------------------------------------------------------------------
static func _r8s(b: Array, o: int) -> int:
	var v := _r8(b, o)
	return v - 256 if v >= 128 else v

static func _r16s(b: Array, o: int) -> int:
	var v := _r16(b, o)
	return v - 65536 if v >= 32768 else v

## struct Time（8B 槽位）：s16 days@0 / s8 hours@2 / s8 minutes@3 / s8 seconds@4
static func _write_time(buf: Array, off: int, days: int, hour: int, minute: int, second: int) -> void:
	_w16(buf, off, days & 0xFFFF)
	_w8(buf, off + 2, hour & 0xFF)
	_w8(buf, off + 3, minute & 0xFF)
	_w8(buf, off + 4, second & 0xFF)

static func _read_time(buf: Array, off: int) -> Dictionary:
	return {"day": _r16s(buf, off), "hour": _r8s(buf, off + 2), "minute": _r8s(buf, off + 3), "second": _r8s(buf, off + 4)}

static func _resolve_decor_id(raw_v) -> int:
	var d := _data()
	var decs: Dictionary = d["decorations"] as Dictionary
	if raw_v is int or raw_v is float:
		return int(raw_v) & 0xFF
	var s := str(raw_v).strip_edges()
	if s == "" or s == "0" or s == "DECOR_NONE":
		return 0
	if s.begins_with("DECOR:"):
		var num := s.substr(6)
		if num.is_valid_int():
			return int(num) & 0xFF
	var up := s.to_upper()
	if decs.has(up):
		return int(decs[up]) & 0xFF
	if up.begins_with("DECOR_") and decs.has(up):
		return int(decs[up]) & 0xFF
	# 常见裸名（如 ATTRACT_MAT）补前缀
	if decs.has("DECOR_" + up):
		return int(decs["DECOR_" + up]) & 0xFF
	return 0

static func _decor_key_name(id: int) -> String:
	var d := _data()
	if (d["decor_by_id"] as Dictionary).has(id):
		return str((d["decor_by_id"] as Dictionary)[id])
	return "DECOR_%d" % id

static func _resolve_pc_items(items) -> Dictionary:
	var out := {}
	if not (items is Dictionary):
		return out
	for k in (items as Dictionary).keys():
		var q := int((items as Dictionary)[k])
		if q <= 0:
			continue
		var iid := resolve_item_id(str(k))
		if iid <= 0:
			continue
		out[iid] = int(out.get(iid, 0)) + q
	return out

const POKEBLOCK_COLOR_KEYS := [
	"NONE", "RED", "BLUE", "PINK", "GREEN", "YELLOW", "PURPLE", "INDIGO", "BROWN",
	"LIGHT_BLUE", "OLIVE", "GRAY", "BLACK", "WHITE", "GOLD",
]
const POKEBLOCK_COLOR_TEXT := [
	"NONE", "Red", "Blue", "Pink", "Green", "Yellow", "Purple", "Indigo", "Brown",
	"Light Blue", "Olive", "Gray", "Black", "White", "Gold",
]
## 项目 egg_ready 标记：offspringPersonality = 0xA5 | (speciesId << 8) | 1（对原版仅视作随机个性值）
static func _encode_egg_personality(species_id: int) -> int:
	return (0xA5000001 | ((species_id & 0xFFFF) << 8)) & 0xFFFFFFFF

static func _decode_egg_species(pid: int, mons: Array) -> String:
	var d := _data()
	if (pid & 0xFF000001) == 0xA5000001:
		var sid := (pid >> 8) & 0xFFFF
		var sp := str((d["species_by_id"] as Dictionary).get(sid, ""))
		if sp != "":
			return sp
	# 原版随机个性值：按父母种类近似还原蛋种
	if mons.is_empty():
		return ""
	var mother := str((mons[0] as Dictionary).get("species", "")).to_upper().replace("SPECIES_", "")
	if mons.size() >= 2:
		var b := str((mons[1] as Dictionary).get("species", "")).to_upper().replace("SPECIES_", "")
		if mother == "DITTO" and b != "":
			mother = b
		elif b == "DITTO":
			pass
	match mother:
		"MARILL", "AZUMARILL":
			return "MARILL"
		"JIGGLYPUFF", "WIGGLYTUFF":
			return "IGGLYBUFF"
		"PIKACHU", "RAICHU":
			return "PICHU"
		"WOBBUFFET":
			return "WOBBUFFET"
		"CLEFAIRY", "CLEFABLE":
			return "CLEFFA"
		"TOGEPI", "TOGETIC":
			return "TOGEPI"
		"HITMONLEE", "HITMONCHAN", "HITMONTOP":
			return "TYROGUE"
		"JYNX":
			return "SMOOCHUM"
		"ELECTABUZZ":
			return "ELEKID"
		"MAGMAR":
			return "MAGBY"
	return mother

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
	var nbuf := _encode_mon_nickname(mon, sp, 10, true)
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
		"species": sp, "level": lv, "nickname": nich,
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
	_put_empty_nickname_raw(mon, buf, off + 8, 10, true)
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

static func _decode_sb1_extras(sb1: Array) -> Dictionary:
	var out := {}
	# mapView[0x100] @0x34
	var mv: Array = []
	for i in range(256):
		mv.append(_r16(sb1, 0x34 + i * 2))
	out["map_view"] = mv
	# berryBlenderRecords[3] @0x9BC / unused_9C2[6] / rematch @0x9C8..0xA2D / padding @0xA2E
	out["berry_blender_records"] = [_r16(sb1, 0x9BC), _r16(sb1, 0x9BE), _r16(sb1, 0x9C0)]
	if not _all_zero(sb1, 0x9C2, 6):
		out["unused_9c2"] = _slice_b64(sb1, 0x9C2, 6)
	out["trainer_rematch_step_counter"] = _r16(sb1, 0x9C8)
	var rem: Array = []
	for i in range(100):
		rem.append(_r8(sb1, 0x9CA + i))
	out["trainer_rematches"] = rem
	if not _all_zero(sb1, 0xA2E, 2):
		out["padding_a2e"] = _slice_b64(sb1, 0xA2E, 2)
	# TVShow tvShows[25] @0x27CC (0x24 each；kind/active + 34B 原样 data 以覆盖并集各变体)
	var tvs: Array = []
	for i in range(TV_SHOWS_COUNT):
		var o := 0x27CC + i * TV_SHOW_SIZE
		if _all_zero(sb1, o, TV_SHOW_SIZE):
			tvs.append({})
		else:
			tvs.append({"kind": _r8(sb1, o), "active": _r8(sb1, o + 1), "data": _slice_b64(sb1, o + 2, 34)})
	out["tv_shows"] = tvs
	# PokeNews pokeNews[16] @0x2B50 (4B：kind/state/dayCountdown)
	var pns: Array = []
	for i in range(POKE_NEWS_COUNT):
		var o := 0x2B50 + i * 4
		if _all_zero(sb1, o, 4):
			pns.append({})
		else:
			pns.append({"kind": _r8(sb1, o), "state": _r8(sb1, o + 1), "day_countdown": _r16(sb1, o + 2)})
	out["poke_news"] = pns
	# 131 号道路大爆发 @0x2B90
	var obo := 0x2B90
	var ob := {
		"pokemon_species": _r16(sb1, obo), "location_map_num": _r8(sb1, obo + 2),
		"location_map_group": _r8(sb1, obo + 3), "pokemon_level": _r8(sb1, obo + 4),
		"unused1": _r8(sb1, obo + 5), "unused2": _r16(sb1, obo + 6),
		"pokemon_moves": [_r16(sb1, obo + 8), _r16(sb1, obo + 10), _r16(sb1, obo + 12), _r16(sb1, obo + 14)],
		"unused3": _r8(sb1, obo + 16), "pokemon_probability": _r8(sb1, obo + 17),
		"days_left": _r16(sb1, obo + 18),
	}
	out["outbreak"] = ob
	# GabbyAndTyData @0x2BA4 (12B)
	var gbo := 0x2BA4
	var gba := _r8(sb1, gbo + 10)
	var gbb := _r8(sb1, gbo + 11)
	out["gabby_and_ty"] = {
		"mon1": _r16(sb1, gbo), "mon2": _r16(sb1, gbo + 2), "last_move": _r16(sb1, gbo + 4),
		"quote": _r16(sb1, gbo + 6), "map_num": _r8(sb1, gbo + 8), "battle_num": _r8(sb1, gbo + 9),
		"battle_took_more_than_one_turn": gba & 1, "player_lost_a_mon": (gba >> 1) & 1,
		"player_used_healing_item": (gba >> 2) & 1, "player_threw_a_ball": (gba >> 3) & 1,
		"on_air": (gba >> 4) & 1, "val_a_5": (gba >> 5) & 7,
		"battle_took_more_than_one_turn2": gbb & 1, "player_lost_a_mon2": (gbb >> 1) & 1,
		"player_used_healing_item2": (gbb >> 2) & 1, "player_threw_a_ball2": (gbb >> 3) & 1,
		"val_b_4": (gbb >> 4) & 0xF,
	}
	# Easy Chat 四组 6×u16 @0x2BB0..0x2BDF
	for ecd in [
		["easy_chat_profile", 0x2BB0], ["easy_chat_battle_start", 0x2BBC],
		["easy_chat_battle_won", 0x2BC8], ["easy_chat_battle_lost", 0x2BD4],
	]:
		var eca: Array = []
		var eco := int((ecd as Array)[1])
		for eci in range(6):
			eca.append(_r16(sb1, eco + eci * 2))
		out[str((ecd as Array)[0])] = eca
	# Mail mail[16] @0x2BE0 (0x22 each)
	var mails: Array = []
	for i in range(MAIL_COUNT):
		var o := 0x2BE0 + i * MAIL_SIZE
		if _all_zero(sb1, o, MAIL_SIZE):
			mails.append({})
			continue
		var md := {}
		var words: Array = []
		for wi in range(9):
			words.append(_r16(sb1, o + wi * 2))
		md["words"] = words
		_put_decoded_text(md, "player_name", sb1, o + 0x12, 8)
		md["trainer_id"] = _r32(sb1, o + 0x1A)
		md["species"] = _r16(sb1, o + 0x1E)
		md["item_id"] = _r16(sb1, o + 0x20)
		mails.append(md)
	out["mail"] = mails
	# unlockedTrendySayings[5] @0x2E20 + padding5[3] @0x2E25
	var tsa: Array = []
	for i in range(5):
		tsa.append(_r8(sb1, 0x2E20 + i))
	out["unlocked_trendy_sayings"] = tsa
	if not _all_zero(sb1, 0x2E25, 3):
		out["padding_2e25"] = _slice_b64(sb1, 0x2E25, 3)
	# OldMan @0x2E28 (0x40 union；id + 63B raw)
	if not _all_zero(sb1, 0x2E28, 0x40):
		out["old_man"] = {"id": _r8(sb1, 0x2E28), "raw": _slice_b64(sb1, 0x2E29, 0x3F)}
	# DewfordTrend dewfordTrends[5] @0x2E68 (8B each)
	var dts: Array = []
	for i in range(DEWFORD_TRENDS_COUNT):
		var o := 0x2E68 + i * 8
		if _all_zero(sb1, o, 8):
			dts.append({})
			continue
		var w0 := _r16(sb1, o)
		dts.append({
			"trendiness": w0 & 0x7F, "max_trendiness": (w0 >> 7) & 0x7F,
			"gaining_trendiness": (w0 >> 14) & 1, "unused_bit": (w0 >> 15) & 1,
			"rand": _r16(sb1, o + 2), "words": [_r16(sb1, o + 4), _r16(sb1, o + 6)],
		})
	out["dewford_trends"] = dts
	# ContestWinner contestWinners[13] @0x2E90 (0x20 each)
	var cws: Array = []
	for i in range(CONTEST_WINNERS_COUNT):
		var o := 0x2E90 + i * CONTEST_WINNER_SIZE
		if _all_zero(sb1, o, CONTEST_WINNER_SIZE):
			cws.append({})
			continue
		var cw := {
			"personality": _r32(sb1, o), "trainer_id": _r32(sb1, o + 4),
			"species": _r16(sb1, o + 8), "contest_category": _r8(sb1, o + 10),
			"contest_rank": _r8(sb1, o + 30), "padding": _r8(sb1, o + 31),
		}
		_put_decoded_text(cw, "mon_name", sb1, o + 11, 11)
		_put_decoded_text(cw, "trainer_name", sb1, o + 22, 8)
		cws.append(cw)
	out["contest_winners"] = cws
	# externalEventData @0x31B3 (20B packed) / externalEventFlags @0x31C7 (21B)
	if not _all_zero(sb1, 0x31B3, 20):
		var e := {}
		var u1: Array = []
		for i in range(7):
			u1.append(_r8(sb1, 0x31B3 + i))
		var w1 := _r32(sb1, 0x31B3 + 7)
		var w2 := _r32(sb1, 0x31B3 + 11)
		var u4: Array = []
		for i in range(5):
			u4.append(_r8(sb1, 0x31B3 + 15 + i))
		e["unknown1"] = u1
		e["unknown2"] = w1 & 0xFF
		e["current_poke_coupons"] = (w1 >> 8) & 0xFFFFFF
		e["got_gold_poke_coupon_title_reward"] = w2 & 1
		e["got_silver_poke_coupon_title_reward"] = (w2 >> 1) & 1
		e["got_bronze_poke_coupon_title_reward"] = (w2 >> 2) & 1
		e["received_aget_to_celebi"] = (w2 >> 3) & 1
		e["unknown3"] = (w2 >> 4) & 0xF
		e["total_earned_poke_coupons"] = (w2 >> 8) & 0xFFFFFF
		e["unknown4"] = u4
		out["external_event_data"] = e
	if not _all_zero(sb1, 0x31C7, 21):
		var b0 := _r8(sb1, 0x31C7)
		var uf: Array = []
		for i in range(20):
			uf.append(_r8(sb1, 0x31C7 + 1 + i))
		out["external_event_flags"] = {
			"used_box_rs": b0 & 1, "box_rs_eggs_unlocked": (b0 >> 1) & 3,
			"byte0_padding": b0 & 0xF8, "unknown_flags": uf,
		}
	# EnigmaBerry @0x31F8 (0x34)
	if not _all_zero(sb1, 0x31F8, ENIGMA_BERRY_SIZE):
		var eb := {}
		var ebo := 0x31F8
		_put_decoded_text(eb, "berry_name", sb1, ebo, 7)
		eb["firmness"] = _r8(sb1, ebo + 7)
		eb["size"] = _r16(sb1, ebo + 8)
		eb["max_yield"] = _r8(sb1, ebo + 10)
		eb["min_yield"] = _r8(sb1, ebo + 11)
		eb["description1"] = _r32(sb1, ebo + 12)
		eb["description2"] = _r32(sb1, ebo + 16)
		eb["stage_duration"] = _r8(sb1, ebo + 20)
		eb["spicy"] = _r8(sb1, ebo + 21)
		eb["dry"] = _r8(sb1, ebo + 22)
		eb["sweet"] = _r8(sb1, ebo + 23)
		eb["bitter"] = _r8(sb1, ebo + 24)
		eb["sour"] = _r8(sb1, ebo + 25)
		eb["smoothness"] = _r8(sb1, ebo + 26)
		eb["padding"] = _r8(sb1, ebo + 27)
		var ief: Array = []
		for i in range(18):
			ief.append(_r8(sb1, ebo + 28 + i))
		eb["item_effect"] = ief
		eb["hold_effect"] = _r8(sb1, ebo + 46)
		eb["hold_effect_param"] = _r8(sb1, ebo + 47)
		eb["checksum"] = _r32(sb1, ebo + 48)
		out["enigma_berry"] = eb
	# MysteryGiftSave @0x322C (0x36C)
	if not _all_zero(sb1, 0x322C, MYSTERY_GIFT_SIZE):
		var mg := {}
		var mgb := 0x322C
		mg["news_crc"] = _r32(sb1, mgb)
		var news := {}
		var nb := mgb + 4
		news["id"] = _r16(sb1, nb)
		news["send_type"] = _r8(sb1, nb + 2)
		news["bg_type"] = _r8(sb1, nb + 3)
		_put_decoded_text(news, "title_text", sb1, nb + 4, 40)
		_put_decoded_text_lines(news, "body_text", sb1, nb + 0x2C, 10, 40)
		mg["news"] = news
		mg["card_crc"] = _r32(sb1, mgb + 0x1C0)
		var card := {}
		var cb := mgb + 0x1C4
		card["flag_id"] = _r16(sb1, cb)
		card["icon_species"] = _r16(sb1, cb + 2)
		card["id_number"] = _r32(sb1, cb + 4)
		var ctf := _r8(sb1, cb + 8)
		card["type"] = ctf & 3
		card["bg_type"] = (ctf >> 2) & 0xF
		card["send_type"] = (ctf >> 6) & 3
		card["max_stamps"] = _r8(sb1, cb + 9)
		_put_decoded_text(card, "title_text", sb1, cb + 0x0A, 40)
		_put_decoded_text(card, "subtitle_text", sb1, cb + 0x32, 40)
		_put_decoded_text_lines(card, "body_text", sb1, cb + 0x5A, 4, 40)
		_put_decoded_text(card, "footer_line1_text", sb1, cb + 0xFA, 40)
		_put_decoded_text(card, "footer_line2_text", sb1, cb + 0x122, 40)
		card["padding"] = _r16(sb1, cb + 0x14A)
		mg["card"] = card
		mg["card_metadata_crc"] = _r32(sb1, mgb + 0x310)
		var cm := {}
		var cmb := mgb + 0x314
		cm["battles_won"] = _r16(sb1, cmb)
		cm["battles_lost"] = _r16(sb1, cmb + 2)
		cm["num_trades"] = _r16(sb1, cmb + 4)
		cm["icon_species"] = _r16(sb1, cmb + 6)
		var stamps: Array = []
		for si in range(2):
			var row: Array = []
			for sj in range(7):
				row.append(_r16(sb1, cmb + 8 + (si * 7 + sj) * 2))
			stamps.append(row)
		cm["stamp_data"] = stamps
		mg["card_metadata"] = cm
		var qw: Array = []
		for i in range(4):
			qw.append(_r16(sb1, mgb + 0x338 + i * 2))
		mg["questionnaire_words"] = qw
		var nmb := mgb + 0x340
		var nmf := _r8(sb1, nmb)
		var nm := {
			"news_type": nmf & 3, "sent_reward_counter": (nmf >> 2) & 7,
			"reward_counter": (nmf >> 5) & 7, "berry": _r8(sb1, nmb + 1),
			"padding": _r16(sb1, nmb + 2),
		}
		mg["news_metadata"] = nm
		var tids: Array = []
		for ti in range(2):
			var row: Array = []
			for tj in range(5):
				row.append(_r32(sb1, mgb + 0x344 + (ti * 5 + tj) * 4))
			tids.append(row)
		mg["trainer_ids"] = tids
		out["mystery_gift"] = mg
	# unused_3598[0x180] @0x3598 / ramScript @0x3728 / recordMixingGift @0x3B14 / unused_3D5A
	if not _all_zero(sb1, 0x3598, 0x180):
		out["unused_3598"] = _slice_b64(sb1, 0x3598, 0x180)
	if not _all_zero(sb1, 0x3728, RAM_SCRIPT_SIZE):
		var rsb := 0x3728
		out["ram_script"] = {
			"checksum": _r32(sb1, rsb), "magic": _r8(sb1, rsb + 4),
			"map_group": _r8(sb1, rsb + 5), "map_num": _r8(sb1, rsb + 6),
			"local_id": _r8(sb1, rsb + 7), "script": _slice_b64(sb1, rsb + 8, 995),
			"padding": _r8(sb1, rsb + 1003),
		}
	if not _all_zero(sb1, 0x3B14, 16):
		out["record_mixing_gift"] = {
			"checksum": _r32(sb1, 0x3B14), "unk0": _r8(sb1, 0x3B18),
			"quantity": _r8(sb1, 0x3B19), "item_id": _r16(sb1, 0x3B1A),
			"filler4": _slice_b64(sb1, 0x3B1C, 8),
		}
	if not _all_zero(sb1, 0x3B58, 0x40):
		out["lilycove_lady"] = {"id": _r8(sb1, 0x3B58), "raw": _slice_b64(sb1, 0x3B59, 0x3F)}
	# registeredTexts[10][21] @0x3C88
	var rts: Array = []
	for i in range(10):
		var ro := 0x3C88 + i * 21
		if _all_zero(sb1, ro, 21):
			rts.append({})
		else:
			var rd := {}
			_put_decoded_text(rd, "text", sb1, ro, 21)
			rts.append(rd)
	out["registered_texts"] = rts
	if not _all_zero(sb1, 0x3D5A, 10):
		out["unused_3d5a"] = _slice_b64(sb1, 0x3D5A, 10)
	# WaldaPhrase @0x3D70 (0x18)
	if not _all_zero(sb1, 0x3D70, 0x18):
		var wp := {"colors": [_r16(sb1, 0x3D70), _r16(sb1, 0x3D72)]}
		_put_decoded_text(wp, "text", sb1, 0x3D74, 16)
		wp["icon_id"] = _r8(sb1, 0x3D84)
		wp["pattern_id"] = _r8(sb1, 0x3D85)
		wp["pattern_unlocked"] = _r8(sb1, 0x3D86)
		wp["padding"] = _r8(sb1, 0x3D87)
		out["walda_phrase"] = wp
	return out

static func _encode_sb1_extras(sb1: Array, src: Dictionary, doc: Dictionary) -> void:
	# mapView[0x100]
	var mv_src = src.get("map_view", doc.get("map_view", null))
	if mv_src is Array:
		for i in range(mini((mv_src as Array).size(), 256)):
			_w16(sb1, 0x34 + i * 2, int((mv_src as Array)[i]) & 0xFFFF)
	# berryBlenderRecords / unused_9C2 / trainerRematches / padding
	var bbr = src.get("berry_blender_records", doc.get("berry_blender_records", null))
	if bbr is Array:
		for i in range(mini((bbr as Array).size(), 3)):
			_w16(sb1, 0x9BC + i * 2, int((bbr as Array)[i]) & 0xFFFF)
	var u9c2 = src.get("unused_9c2", doc.get("unused_9c2", null))
	if u9c2 != null:
		_write_raw_bytes(sb1, 0x9C2, u9c2, 6)
	var trsc = src.get("trainer_rematch_step_counter", doc.get("trainer_rematch_step_counter", null))
	if trsc != null:
		_w16(sb1, 0x9C8, int(trsc) & 0xFFFF)
	var rem_src = src.get("trainer_rematches", doc.get("trainer_rematches", null))
	if rem_src is Array:
		for i in range(mini((rem_src as Array).size(), 100)):
			_w8(sb1, 0x9CA + i, int((rem_src as Array)[i]) & 0xFF)
	var pa2e = src.get("padding_a2e", doc.get("padding_a2e", null))
	if pa2e != null:
		_write_raw_bytes(sb1, 0xA2E, pa2e, 2)
	# TVShows
	var tvs_src = src.get("tv_shows", doc.get("tv_shows", null))
	if tvs_src is Array:
		for i in range(mini((tvs_src as Array).size(), TV_SHOWS_COUNT)):
			var ev = (tvs_src as Array)[i]
			if not (ev is Dictionary):
				continue
			var ed: Dictionary = ev as Dictionary
			if ed.is_empty():
				continue
			var o := 0x27CC + i * TV_SHOW_SIZE
			_w8(sb1, o, int(ed.get("kind", 0)) & 0xFF)
			_w8(sb1, o + 1, int(ed.get("active", 0)) & 0xFF)
			_write_raw_bytes(sb1, o + 2, ed.get("data", null), 34)
	elif tvs_src is String and str(tvs_src) != "":
		_write_raw_bytes(sb1, 0x27CC, tvs_src, TV_SHOWS_COUNT * TV_SHOW_SIZE)
	# PokeNews
	var pns_src = src.get("poke_news", doc.get("poke_news", null))
	if pns_src is Array:
		for i in range(mini((pns_src as Array).size(), POKE_NEWS_COUNT)):
			var pv = (pns_src as Array)[i]
			if not (pv is Dictionary):
				continue
			var pd: Dictionary = pv as Dictionary
			if pd.is_empty():
				continue
			var o := 0x2B50 + i * 4
			_w8(sb1, o, int(pd.get("kind", 0)) & 0xFF)
			_w8(sb1, o + 1, int(pd.get("state", 0)) & 0xFF)
			_w16(sb1, o + 2, int(pd.get("day_countdown", 0)) & 0xFFFF)
	# 大爆发
	var ob_v = src.get("outbreak", doc.get("outbreak", null))
	if ob_v is Dictionary:
		var ob := ob_v as Dictionary
		var obo := 0x2B90
		_w16(sb1, obo, int(ob.get("pokemon_species", 0)) & 0xFFFF)
		_w8(sb1, obo + 2, int(ob.get("location_map_num", 0)) & 0xFF)
		_w8(sb1, obo + 3, int(ob.get("location_map_group", 0)) & 0xFF)
		_w8(sb1, obo + 4, int(ob.get("pokemon_level", 0)) & 0xFF)
		_w8(sb1, obo + 5, int(ob.get("unused1", 0)) & 0xFF)
		_w16(sb1, obo + 6, int(ob.get("unused2", 0)) & 0xFFFF)
		var obm = ob.get("pokemon_moves", [])
		if obm is Array:
			for i in range(mini((obm as Array).size(), 4)):
				_w16(sb1, obo + 8 + i * 2, int((obm as Array)[i]) & 0xFFFF)
		_w8(sb1, obo + 16, int(ob.get("unused3", 0)) & 0xFF)
		_w8(sb1, obo + 17, int(ob.get("pokemon_probability", 0)) & 0xFF)
		_w16(sb1, obo + 18, int(ob.get("days_left", 0)) & 0xFFFF)
	# GabbyAndTy
	var gb_v = src.get("gabby_and_ty", doc.get("gabby_and_ty", null))
	if gb_v is Dictionary:
		var gb := gb_v as Dictionary
		var gbo := 0x2BA4
		_w16(sb1, gbo, int(gb.get("mon1", 0)) & 0xFFFF)
		_w16(sb1, gbo + 2, int(gb.get("mon2", 0)) & 0xFFFF)
		_w16(sb1, gbo + 4, int(gb.get("last_move", 0)) & 0xFFFF)
		_w16(sb1, gbo + 6, int(gb.get("quote", 0)) & 0xFFFF)
		_w8(sb1, gbo + 8, int(gb.get("map_num", 0)) & 0xFF)
		_w8(sb1, gbo + 9, int(gb.get("battle_num", 0)) & 0xFF)
		var gba := (int(gb.get("battle_took_more_than_one_turn", 0)) & 1) \
			| ((int(gb.get("player_lost_a_mon", 0)) & 1) << 1) \
			| ((int(gb.get("player_used_healing_item", 0)) & 1) << 2) \
			| ((int(gb.get("player_threw_a_ball", 0)) & 1) << 3) \
			| ((int(gb.get("on_air", 0)) & 1) << 4) \
			| ((int(gb.get("val_a_5", 0)) & 7) << 5)
		var gbb := (int(gb.get("battle_took_more_than_one_turn2", 0)) & 1) \
			| ((int(gb.get("player_lost_a_mon2", 0)) & 1) << 1) \
			| ((int(gb.get("player_used_healing_item2", 0)) & 1) << 2) \
			| ((int(gb.get("player_threw_a_ball2", 0)) & 1) << 3) \
			| ((int(gb.get("val_b_4", 0)) & 0xF) << 4)
		_w8(sb1, gbo + 10, gba & 0xFF)
		_w8(sb1, gbo + 11, gbb & 0xFF)
	# Easy Chat
	for ecd in [
		["easy_chat_profile", 0x2BB0], ["easy_chat_battle_start", 0x2BBC],
		["easy_chat_battle_won", 0x2BC8], ["easy_chat_battle_lost", 0x2BD4],
	]:
		var ek := str((ecd as Array)[0])
		var eco := int((ecd as Array)[1])
		var eca = src.get(ek, doc.get(ek, null))
		if eca is Array:
			for eci in range(mini((eca as Array).size(), 6)):
				_w16(sb1, eco + eci * 2, int((eca as Array)[eci]) & 0xFFFF)
	# Mail
	var mails_src = src.get("mail", doc.get("mail", null))
	if mails_src is Array:
		for i in range(mini((mails_src as Array).size(), MAIL_COUNT)):
			var mv = (mails_src as Array)[i]
			if not (mv is Dictionary):
				continue
			var md: Dictionary = mv as Dictionary
			if md.is_empty():
				continue
			var o := 0x2BE0 + i * MAIL_SIZE
			var words_v = md.get("words", [])
			if words_v is Array:
				for wi in range(mini((words_v as Array).size(), 9)):
					_w16(sb1, o + wi * 2, int((words_v as Array)[wi]) & 0xFFFF)
			_write_decoded_text(sb1, o + 0x12, 8, md, "player_name")
			_w32(sb1, o + 0x1A, int(md.get("trainer_id", 0)) & 0xFFFFFFFF)
			_w16(sb1, o + 0x1E, int(md.get("species", 0)) & 0xFFFF)
			_w16(sb1, o + 0x20, int(md.get("item_id", 0)) & 0xFFFF)
	# Trendy sayings + padding
	var tsa_src = src.get("unlocked_trendy_sayings", doc.get("unlocked_trendy_sayings", null))
	if tsa_src is Array:
		for i in range(mini((tsa_src as Array).size(), 5)):
			_w8(sb1, 0x2E20 + i, int((tsa_src as Array)[i]) & 0xFF)
	var p2e = src.get("padding_2e25", doc.get("padding_2e25", null))
	if p2e != null:
		_write_raw_bytes(sb1, 0x2E25, p2e, 3)
	# OldMan
	var om_v = src.get("old_man", doc.get("old_man", null))
	if om_v is Dictionary:
		var om := om_v as Dictionary
		_w8(sb1, 0x2E28, int(om.get("id", 0)) & 0xFF)
		_write_raw_bytes(sb1, 0x2E29, om.get("raw", null), 0x3F)
	# DewfordTrend
	var dts_src = src.get("dewford_trends", doc.get("dewford_trends", null))
	if dts_src is Array:
		for i in range(mini((dts_src as Array).size(), DEWFORD_TRENDS_COUNT)):
			var dv = (dts_src as Array)[i]
			if not (dv is Dictionary):
				continue
			var dd: Dictionary = dv as Dictionary
			if dd.is_empty():
				continue
			var o := 0x2E68 + i * 8
			var w0 := (int(dd.get("trendiness", 0)) & 0x7F) \
				| ((int(dd.get("max_trendiness", 0)) & 0x7F) << 7) \
				| ((int(dd.get("gaining_trendiness", 0)) & 1) << 14) \
				| ((int(dd.get("unused_bit", 0)) & 1) << 15)
			_w16(sb1, o, w0 & 0xFFFF)
			_w16(sb1, o + 2, int(dd.get("rand", 0)) & 0xFFFF)
			var dw = dd.get("words", [])
			if dw is Array:
				for wi in range(mini((dw as Array).size(), 2)):
					_w16(sb1, o + 4 + wi * 2, int((dw as Array)[wi]) & 0xFFFF)
	# ContestWinner
	var cws_src = src.get("contest_winners", doc.get("contest_winners", null))
	if cws_src is Array:
		for i in range(mini((cws_src as Array).size(), CONTEST_WINNERS_COUNT)):
			var cv = (cws_src as Array)[i]
			if not (cv is Dictionary):
				continue
			var cd: Dictionary = cv as Dictionary
			if cd.is_empty():
				continue
			var o := 0x2E90 + i * CONTEST_WINNER_SIZE
			_w32(sb1, o, int(cd.get("personality", 0)) & 0xFFFFFFFF)
			_w32(sb1, o + 4, int(cd.get("trainer_id", 0)) & 0xFFFFFFFF)
			_w16(sb1, o + 8, int(cd.get("species", 0)) & 0xFFFF)
			_w8(sb1, o + 10, int(cd.get("contest_category", 0)) & 0xFF)
			_write_decoded_text(sb1, o + 11, 11, cd, "mon_name")
			_write_decoded_text(sb1, o + 22, 8, cd, "trainer_name")
			_w8(sb1, o + 30, int(cd.get("contest_rank", 0)) & 0xFF)
			_w8(sb1, o + 31, int(cd.get("padding", 0)) & 0xFF)
	# ExternalEventData
	var eed_v = src.get("external_event_data", doc.get("external_event_data", null))
	if eed_v is Dictionary:
		var eed := eed_v as Dictionary
		var u1 = eed.get("unknown1", [])
		if u1 is Array:
			for i in range(mini((u1 as Array).size(), 7)):
				_w8(sb1, 0x31B3 + i, int((u1 as Array)[i]) & 0xFF)
		var w1 := (int(eed.get("unknown2", 0)) & 0xFF) \
			| ((int(eed.get("current_poke_coupons", 0)) & 0xFFFFFF) << 8)
		_w32(sb1, 0x31B3 + 7, w1 & 0xFFFFFFFF)
		var w2 := (int(eed.get("got_gold_poke_coupon_title_reward", 0)) & 1) \
			| ((int(eed.get("got_silver_poke_coupon_title_reward", 0)) & 1) << 1) \
			| ((int(eed.get("got_bronze_poke_coupon_title_reward", 0)) & 1) << 2) \
			| ((int(eed.get("received_aget_to_celebi", 0)) & 1) << 3) \
			| ((int(eed.get("unknown3", 0)) & 0xF) << 4) \
			| ((int(eed.get("total_earned_poke_coupons", 0)) & 0xFFFFFF) << 8)
		_w32(sb1, 0x31B3 + 11, w2 & 0xFFFFFFFF)
		var u4 = eed.get("unknown4", [])
		if u4 is Array:
			for i in range(mini((u4 as Array).size(), 5)):
				_w8(sb1, 0x31B3 + 15 + i, int((u4 as Array)[i]) & 0xFF)
	# ExternalEventFlags
	var eef_v = src.get("external_event_flags", doc.get("external_event_flags", null))
	if eef_v is Dictionary:
		var eef := eef_v as Dictionary
		var b0 := (int(eef.get("used_box_rs", 0)) & 1) \
			| ((int(eef.get("box_rs_eggs_unlocked", 0)) & 3) << 1) \
			| (int(eef.get("byte0_padding", 0)) & 0xF8)
		_w8(sb1, 0x31C7, b0 & 0xFF)
		var uf = eef.get("unknown_flags", [])
		if uf is Array:
			for i in range(mini((uf as Array).size(), 20)):
				_w8(sb1, 0x31C8 + i, int((uf as Array)[i]) & 0xFF)
	# EnigmaBerry
	var eb_v = src.get("enigma_berry", doc.get("enigma_berry", null))
	if eb_v is Dictionary:
		var eb := eb_v as Dictionary
		if not eb.is_empty():
			var ebo := 0x31F8
			_write_decoded_text(sb1, ebo, 7, eb, "berry_name")
			_w8(sb1, ebo + 7, _dget_int(eb, "firmness"))
			_w16(sb1, ebo + 8, _dget_int(eb, "size"))
			_w8(sb1, ebo + 10, _dget_int(eb, "max_yield"))
			_w8(sb1, ebo + 11, _dget_int(eb, "min_yield"))
			_w32(sb1, ebo + 12, _dget_int(eb, "description1"))
			_w32(sb1, ebo + 16, _dget_int(eb, "description2"))
			_w8(sb1, ebo + 20, _dget_int(eb, "stage_duration"))
			_w8(sb1, ebo + 21, _dget_int(eb, "spicy"))
			_w8(sb1, ebo + 22, _dget_int(eb, "dry"))
			_w8(sb1, ebo + 23, _dget_int(eb, "sweet"))
			_w8(sb1, ebo + 24, _dget_int(eb, "bitter"))
			_w8(sb1, ebo + 25, _dget_int(eb, "sour"))
			_w8(sb1, ebo + 26, _dget_int(eb, "smoothness"))
			_w8(sb1, ebo + 27, _dget_int(eb, "padding"))
			var ief_v = eb.get("item_effect", [])
			if ief_v is Array:
				for i in range(mini((ief_v as Array).size(), 18)):
					_w8(sb1, ebo + 28 + i, int((ief_v as Array)[i]) & 0xFF)
			_w8(sb1, ebo + 46, _dget_int(eb, "hold_effect"))
			_w8(sb1, ebo + 47, _dget_int(eb, "hold_effect_param"))
			_w32(sb1, ebo + 48, _dget_int(eb, "checksum"))
	# MysteryGiftSave
	var mg_v = src.get("mystery_gift", doc.get("mystery_gift", null))
	if mg_v is Dictionary:
		var mg := mg_v as Dictionary
		if not mg.is_empty():
			var mgb := 0x322C
			_w32(sb1, mgb, _dget_int(mg, "news_crc"))
			var news_v = mg.get("news", {})
			if news_v is Dictionary:
				var news: Dictionary = news_v as Dictionary
				var nb := mgb + 4
				_w16(sb1, nb, _dget_int(news, "id"))
				_w8(sb1, nb + 2, _dget_int(news, "send_type"))
				_w8(sb1, nb + 3, _dget_int(news, "bg_type"))
				_write_decoded_text(sb1, nb + 4, 40, news, "title_text")
				_write_decoded_text_lines(sb1, nb + 0x2C, 10, 40, news, "body_text")
			_w32(sb1, mgb + 0x1C0, _dget_int(mg, "card_crc"))
			var card_v = mg.get("card", {})
			if card_v is Dictionary:
				var card: Dictionary = card_v as Dictionary
				var cb := mgb + 0x1C4
				_w16(sb1, cb, _dget_int(card, "flag_id"))
				_w16(sb1, cb + 2, _dget_int(card, "icon_species"))
				_w32(sb1, cb + 4, _dget_int(card, "id_number"))
				var ctf := (_dget_int(card, "type") & 3) \
					| ((_dget_int(card, "bg_type") & 0xF) << 2) \
					| ((_dget_int(card, "send_type") & 3) << 6)
				_w8(sb1, cb + 8, ctf & 0xFF)
				_w8(sb1, cb + 9, _dget_int(card, "max_stamps"))
				_write_decoded_text(sb1, cb + 0x0A, 40, card, "title_text")
				_write_decoded_text(sb1, cb + 0x32, 40, card, "subtitle_text")
				_write_decoded_text_lines(sb1, cb + 0x5A, 4, 40, card, "body_text")
				_write_decoded_text(sb1, cb + 0xFA, 40, card, "footer_line1_text")
				_write_decoded_text(sb1, cb + 0x122, 40, card, "footer_line2_text")
				_w16(sb1, cb + 0x14A, _dget_int(card, "padding"))
			_w32(sb1, mgb + 0x310, _dget_int(mg, "card_metadata_crc"))
			var cm_v = mg.get("card_metadata", {})
			if cm_v is Dictionary:
				var cm: Dictionary = cm_v as Dictionary
				var cmb := mgb + 0x314
				_w16(sb1, cmb, _dget_int(cm, "battles_won"))
				_w16(sb1, cmb + 2, _dget_int(cm, "battles_lost"))
				_w16(sb1, cmb + 4, _dget_int(cm, "num_trades"))
				_w16(sb1, cmb + 6, _dget_int(cm, "icon_species"))
				var st_v = cm.get("stamp_data", [])
				if st_v is Array:
					for si in range(mini((st_v as Array).size(), 2)):
						var row_v = (st_v as Array)[si]
						if row_v is Array:
							for sj in range(mini((row_v as Array).size(), 7)):
								_w16(sb1, cmb + 8 + (si * 7 + sj) * 2, int((row_v as Array)[sj]) & 0xFFFF)
			var qw_v = mg.get("questionnaire_words", [])
			if qw_v is Array:
				for i in range(mini((qw_v as Array).size(), 4)):
					_w16(sb1, mgb + 0x338 + i * 2, int((qw_v as Array)[i]) & 0xFFFF)
			var nm_v = mg.get("news_metadata", {})
			if nm_v is Dictionary:
				var nm: Dictionary = nm_v as Dictionary
				var nmf := (_dget_int(nm, "news_type") & 3) \
					| ((_dget_int(nm, "sent_reward_counter") & 7) << 2) \
					| ((_dget_int(nm, "reward_counter") & 7) << 5)
				_w8(sb1, mgb + 0x340, nmf & 0xFF)
				_w8(sb1, mgb + 0x341, _dget_int(nm, "berry"))
				_w16(sb1, mgb + 0x342, _dget_int(nm, "padding"))
			var tids_v = mg.get("trainer_ids", [])
			if tids_v is Array:
				for ti in range(mini((tids_v as Array).size(), 2)):
					var row_v2 = (tids_v as Array)[ti]
					if row_v2 is Array:
						for tj in range(mini((row_v2 as Array).size(), 5)):
							_w32(sb1, mgb + 0x344 + (ti * 5 + tj) * 4, int((row_v2 as Array)[tj]) & 0xFFFFFFFF)
	# unused_3598 / ramScript / recordMixingGift / lilycoveLady / registeredTexts / unused_3D5A / waldaPhrase
	var u3598 = src.get("unused_3598", doc.get("unused_3598", null))
	if u3598 != null:
		_write_raw_bytes(sb1, 0x3598, u3598, 0x180)
	var ram_v = src.get("ram_script", doc.get("ram_script", null))
	if ram_v is Dictionary:
		var ram := ram_v as Dictionary
		if not ram.is_empty():
			var rsb := 0x3728
			_w32(sb1, rsb, _dget_int(ram, "checksum"))
			_w8(sb1, rsb + 4, _dget_int(ram, "magic"))
			_w8(sb1, rsb + 5, _dget_int(ram, "map_group"))
			_w8(sb1, rsb + 6, _dget_int(ram, "map_num"))
			_w8(sb1, rsb + 7, _dget_int(ram, "local_id"))
			_write_raw_bytes(sb1, rsb + 8, ram.get("script", null), 995)
			_w8(sb1, rsb + 1003, _dget_int(ram, "padding"))
	var rmg_v = src.get("record_mixing_gift", doc.get("record_mixing_gift", null))
	if rmg_v is Dictionary:
		var rmg := rmg_v as Dictionary
		if not rmg.is_empty():
			_w32(sb1, 0x3B14, _dget_int(rmg, "checksum"))
			_w8(sb1, 0x3B18, _dget_int(rmg, "unk0"))
			_w8(sb1, 0x3B19, _dget_int(rmg, "quantity"))
			_w16(sb1, 0x3B1A, _dget_int(rmg, "item_id"))
			_write_raw_bytes(sb1, 0x3B1C, rmg.get("filler4", null), 8)
	var ll_v = src.get("lilycove_lady", doc.get("lilycove_lady", null))
	if ll_v is Dictionary:
		var ll := ll_v as Dictionary
		_w8(sb1, 0x3B58, _dget_int(ll, "id"))
		_write_raw_bytes(sb1, 0x3B59, ll.get("raw", null), 0x3F)
	var rts_src = src.get("registered_texts", doc.get("registered_texts", null))
	if rts_src is Array:
		for i in range(mini((rts_src as Array).size(), 10)):
			var rv = (rts_src as Array)[i]
			if not (rv is Dictionary):
				continue
			var rd: Dictionary = rv as Dictionary
			if rd.is_empty():
				continue
			_write_decoded_text(sb1, 0x3C88 + i * 21, 21, rd, "text")
	var u3d = src.get("unused_3d5a", doc.get("unused_3d5a", null))
	if u3d != null:
		_write_raw_bytes(sb1, 0x3D5A, u3d, 10)
	var wp_v = src.get("walda_phrase", doc.get("walda_phrase", null))
	if wp_v is Dictionary:
		var wp := wp_v as Dictionary
		if not wp.is_empty():
			var wpc = wp.get("colors", [])
			if wpc is Array:
				for i in range(mini((wpc as Array).size(), 2)):
					_w16(sb1, 0x3D70 + i * 2, int((wpc as Array)[i]) & 0xFFFF)
			_write_decoded_text(sb1, 0x3D74, 16, wp, "text")
			_w8(sb1, 0x3D84, _dget_int(wp, "icon_id"))
			_w8(sb1, 0x3D85, _dget_int(wp, "pattern_id"))
			_w8(sb1, 0x3D86, _dget_int(wp, "pattern_unlocked"))
			_w8(sb1, 0x3D87, _dget_int(wp, "padding"))

## 将导入存档保留的完整背包槽位（bag_slots）与当前背包聚合对账，尽量贴近原版 AddBagItem/RemoveBagItem：
## - 槽位聚合仍与背包一致时原样返回（保留原槽序/重复叠放/空槽残留 quantity 密文语义）；
## - 背包变化时：移除物品的槽位清空为 quantity=0（原版移除行为）；仍存在的物品保留原槽位并更新数量；
##   新增/溢出物品写入首个空槽（原版添加行为）；未被触碰的空槽保留其残留 quantity。
static func reconcile_bag_slots(bag_slots_src: Dictionary, bag_v: Dictionary) -> Dictionary:
	var d := _data()
	var item_pocket: Dictionary = d["item_pocket"] as Dictionary
	var out: Dictionary = {}
	for peg in BAG_LAYOUT:
		var pkey := str(peg["pocket"])
		var cap := int(peg["cap"])
		var base_arr = bag_slots_src.get(pkey, [])
		var slots: Array = []
		for si in range(cap):
			var iid := 0
			var qty := 0
			if base_arr is Array and si < (base_arr as Array).size():
				var sv = (base_arr as Array)[si]
				if sv is Dictionary:
					var sd := sv as Dictionary
					iid = int(sd.get("item_id", sd.get("id", 0))) & 0xFFFF
					qty = int(sd.get("quantity", sd.get("qty", 0))) & 0xFFFF
				else:
					iid = int(sv) & 0xFFFF
			slots.append({"item_id": iid, "quantity": qty})
		var want: Dictionary = {}
		for ik in bag_v.keys():
			var q := int(bag_v[ik])
			if q <= 0:
				continue
			var iid2 := resolve_item_id(str(ik))
			if iid2 <= 0:
				continue
			var pk := str(item_pocket.get(iid2, "items"))
			if pk != pkey:
				continue
			want[iid2] = int(want.get(iid2, 0)) + q
		var derived: Dictionary = {}
		for sl in slots:
			var siid := int(sl["item_id"])
			if siid != 0:
				derived[siid] = int(derived.get(siid, 0)) + int(sl["quantity"])
		var same := derived.size() == want.size()
		if same:
			for wid in want.keys():
				if int(derived.get(wid, -1)) != int(want[wid]):
					same = false
					break
		if same:
			out[pkey] = slots
			continue
		var remaining: Dictionary = want.duplicate(true)
		# 仍在背包中的已有槽位保留位置并更新数量；已从背包移除的槽位按原版清空 quantity=0
		for sl2 in slots:
			var siid2 := int(sl2["item_id"])
			if siid2 == 0:
				continue
			if not remaining.has(siid2) or int(remaining[siid2]) <= 0:
				sl2["item_id"] = 0
				sl2["quantity"] = 0
				continue
			var rem := int(remaining[siid2])
			var take := mini(rem, 999)
			sl2["quantity"] = take
			remaining[siid2] = rem - take
		# 新物品/溢出数量按 id 顺序写入首个空槽（空槽残留 quantity 被新物品覆盖）
		var new_ids: Array = want.keys()
		new_ids.sort()
		for wid2 in new_ids:
			var rem2 := int(remaining.get(wid2, 0))
			if rem2 <= 0:
				continue
			for sl3 in slots:
				if rem2 <= 0:
					break
				if int(sl3["item_id"]) != 0:
					continue
				var take2 := mini(rem2, 999)
				sl3["item_id"] = int(wid2)
				sl3["quantity"] = take2
				rem2 -= take2
			remaining[wid2] = rem2
		out[pkey] = slots
	return out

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
	# 选项（optionsButtonMode @0x13、options u16 @0x14 位域）；缺省同原版 new_game：MID/框0/MONO/SHIFT/开动画/不缩放
	var opt_src: Dictionary = (sb2_src.get("options", {})) as Dictionary if sb2_src.get("options") is Dictionary else {}
	var opt_raw := 0x0001
	if opt_src.has("raw"):
		opt_raw = int(opt_src["raw"]) & 0xFFFF
	elif not opt_src.is_empty():
		opt_raw = (clampi(int(opt_src.get("text_speed", 1)), 0, 7) & 0x7) \
			| ((clampi(int(opt_src.get("window_frame", 0)), 0, 31) & 0x1F) << 3) \
			| ((int(opt_src.get("sound", 0)) & 1) << 8) \
			| ((int(opt_src.get("battle_style", 0)) & 1) << 9) \
			| ((int(opt_src.get("battle_scene_off", 0)) & 1) << 10) \
			| ((int(opt_src.get("map_zoom", 0)) & 1) << 11)
	var opt_btn := int(opt_src.get("button_mode", sb2_src.get("options_button_mode", 0))) & 0xFF
	_w8(sb2, 0x13, opt_btn)
	_w16(sb2, 0x14, opt_raw)
	_w8(sb2, 0x18, int(pokedex.get("order", 0)) & 0xFF)  # order
	_w8(sb2, 0x19, int(pokedex.get("mode", 1 if is_national else 0)) & 0xFF)
	_w8(sb2, 0x1A, int(pokedex.get("national_magic", 0xDA if is_national else 0)) & 0xFF)
	_w8(sb2, 0x1B, int(pokedex.get("unknown2", 0)) & 0xFF)
	_w32(sb2, 0x1C, int(pokedex.get("unown_personality", 0)) & 0xFFFFFFFF)
	_w32(sb2, 0x20, int(pokedex.get("spinda_personality", 0)) & 0xFFFFFFFF)
	_w32(sb2, 0x24, int(pokedex.get("unknown3", 0)) & 0xFFFFFFFF)
	var dex := _dex_bits(pokedex)
	_copy_to(sb2, 0x28, dex["owned"] as Array, 0, DEX_FLAG_BYTES)
	_copy_to(sb2, 0x5C, dex["seen"] as Array, 0, DEX_FLAG_BYTES)
	var clk: Dictionary = (systems.get("clock", {})) as Dictionary if systems.get("clock") is Dictionary else {}
	var days := int(clk.get("day", 0))
	var clk_sec := int(clk.get("seconds", int(float(clk.get("acc", 0.0)))))
	_write_time(sb2, 0x98, days, int(clk.get("hour", 0)), int(clk.get("minute", 0)), clampi(clk_sec, 0, 59))
	_copy_to(sb2, 0xA0, sb2, 0x98, 8)
	_w32(sb2, 0xA8, int(sb2_src.get("gcn_link_flags", 0)) & 0xFFFFFFFF)
	_w32(sb2, 0xAC, key)
	# BerryCrush.berryPowderAmount 位于 0x1EC + 8 = 0x1F4，加密存储（powder ^ key）
	var powder_val := int(doc.get("berry_powder", 0)) & 0xFFFFFFFF
	_w32(sb2, 0x1F4, (powder_val ^ key) & 0xFFFFFFFF)
	# BattleFrontier（@0x64C）：BP/卡片BP/对战计数 + 各设施当前连胜（[0][0] 单打 Lv50 槽）
	var fr_src: Dictionary = (systems.get("frontier", {})) as Dictionary if systems.get("frontier") is Dictionary else {}
	var fr_bp := clampi(int(fr_src.get("bp", 0)), 0, 65535)
	_w16(sb2, 0xEB8, fr_bp)
	_w16(sb2, 0xEBA, clampi(int(fr_src.get("card_bp", fr_bp)), 0, 65535))
	_w32(sb2, 0xEBC, int(fr_src.get("battles", 0)) & 0xFFFFFFFF)
	var streaks_src: Dictionary = (fr_src.get("streaks", {})) as Dictionary if fr_src.get("streaks") is Dictionary else {}
	var streak_offs := {
		"tower": [0xCE0, 8], "dome": [0xD0C, 4], "palace": [0xDC8, 4],
		"arena": [0xDDA, 2], "factory": [0xDE2, 4], "pike": [0xE04, 2], "pyramid": [0xE1A, 2],
	}
	for sk in streak_offs.keys():
		if streaks_src.has(sk):
			var soff := int((streak_offs[sk] as Array)[0])
			_w16(sb2, soff, clampi(int(streaks_src[sk]), 0, 65535))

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
	_w16(sb1, 0x2C, int(sb1_src.get("saved_music", 0)) & 0xFFFF)
	_w8(sb1, 0x2E, int(sb1_src.get("weather", 0)) & 0xFF)
	_w8(sb1, 0x2F, int(sb1_src.get("weather_cycle_stage", 0)) & 0xFF)
	_w8(sb1, 0x30, int(sb1_src.get("flash_level", 0)) & 0xFF)
	_w16(sb1, 0x32, int(sb1_src.get("map_layout_id", 0)) & 0xFFFF)
	# 对象事件（0xA30，OBJECT_EVENTS_COUNT=16 × 0x24）与对象事件模板（0xC70，64 × 0x18）逐字段编码；
	# 真实卡带存档用它继续游戏（specialSaveWarpFlags 无 continue_game_warp 时由存档对象生成玩家/NPC）。
	# 兼容旧文档：Array 字典逐字段 / base64 字符串或字节数组原样写入；缺省为 0。
	var oe_buf := _encode_object_events(sb1_src.get("object_events", doc.get("object_events", null)))
	_copy_to(sb1, 0xA30, oe_buf, 0, OBJECT_EVENTS_COUNT * OBJECT_EVENT_SIZE)
	var oet_buf := _encode_object_event_templates(sb1_src.get("object_event_templates", doc.get("object_event_templates", null)))
	_copy_to(sb1, 0xC70, oet_buf, 0, OBJECT_EVENT_TEMPLATES_COUNT * OBJECT_EVENT_TEMPLATE_SIZE)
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
	_w16(sb1, 0x496, resolve_item_id(str(sb1_src.get("registered_item", "ITEM_NONE"))) & 0xFFFF)
	# PC 道具（50 槽 × ItemSlot{u16 itemId, u16 quantity}；quantity 原版不加密 GetPCItemQuantity）
	var pc_item_src = sb1_src.get("pc_items", doc.get("pc_items", {}))
	var pc_item_map := _resolve_pc_items(pc_item_src)
	var pc_item_ids: Array = pc_item_map.keys()
	pc_item_ids.sort()
	for pii in range(mini(pc_item_ids.size(), 50)):
		var piid := int(pc_item_ids[pii])
		var poff2 := 0x498 + pii * 4
		_w16(sb1, poff2, piid & 0xFFFF)
		_w16(sb1, poff2 + 2, clampi(int(pc_item_map[piid]), 1, 65535))
	# 背包五口袋：优先使用完整槽位（保留原版槽序与空槽残留密文），否则按 bag 字典打包并把空槽写成加密 0
	var bag_slots_src = sb1_src.get("bag_slots", doc.get("bag_slots", null))
	var bag_from_slots := false
	if bag_slots_src is Dictionary and not (bag_slots_src as Dictionary).is_empty():
		bag_from_slots = true
		for peg in BAG_LAYOUT:
			var pkey := str(peg["pocket"])
			var cap := int(peg["cap"])
			var off := int(peg["off"])
			var slots_v = (bag_slots_src as Dictionary).get(pkey, [])
			for si in range(cap):
				var iid := 0
				var qty := 0
				if slots_v is Array and si < (slots_v as Array).size():
					var sv = (slots_v as Array)[si]
					if sv is Dictionary:
						var sd: Dictionary = sv as Dictionary
						iid = int(sd.get("item_id", sd.get("id", 0))) & 0xFFFF
						qty = int(sd.get("quantity", sd.get("qty", 0))) & 0xFFFF
					else:
						iid = int(sv) & 0xFFFF
				_w16(sb1, off + si * 4, iid)
				_w16(sb1, off + si * 4 + 2, (qty ^ (key & 0xFFFF)) & 0xFFFF)
	if not bag_from_slots:
		var bag_v = sb1_src.get("bag", doc.get("bag", {}))
		var bag: Dictionary = bag_v as Dictionary if bag_v is Dictionary else {}
		var by_pocket := {"items": [], "key": [], "balls": [], "tmhm": [], "berries": []}
		for ik in bag.keys():
			var qty2 := int(bag[ik])
			if qty2 <= 0:
				continue
			var iid2 := resolve_item_id(str(ik))
			if iid2 <= 0:
				continue
			var pk := str((d["item_pocket"] as Dictionary).get(iid2, "items"))
			if not by_pocket.has(pk):
				pk = "items"
			(by_pocket[pk] as Array).append({"id": iid2, "qty": clampi(qty2, 1, 999)})
		for peg in BAG_LAYOUT:
			var parr: Array = by_pocket[str(peg["pocket"])] as Array
			parr.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
			var cap := int(peg["cap"])
			var off := int(peg["off"])
			for si in range(mini(parr.size(), cap)):
				var it: Dictionary = parr[si] as Dictionary
				_w16(sb1, off + si * 4, int(it["id"]))
				_w16(sb1, off + si * 4 + 2, (int(it["qty"]) ^ (key & 0xFFFF)) & 0xFFFF)
			for si2 in range(mini(parr.size(), cap), cap):
				_w16(sb1, off + si2 * 4, 0)
				_w16(sb1, off + si2 * 4 + 2, key & 0xFFFF)
	# 宝方块（0x848，40 × 8B：color/spicy/dry/sweet/bitter/sour/feel + pad）
	var pbs_src_v = systems.get("pokeblocks", [])
	if pbs_src_v is Array:
		for pbi in range(mini((pbs_src_v as Array).size(), 40)):
			var pbv = (pbs_src_v as Array)[pbi]
			if not (pbv is Dictionary):
				continue
			var pbd := pbv as Dictionary
			var pboff := 0x848 + pbi * 8
			_w8(sb1, pboff + 0, int(pbd.get("color", 0)) & 0xFF)
			_w8(sb1, pboff + 1, clampi(int(pbd.get("spicy", 0)), 0, 255))
			_w8(sb1, pboff + 2, clampi(int(pbd.get("dry", 0)), 0, 255))
			_w8(sb1, pboff + 3, clampi(int(pbd.get("sweet", 0)), 0, 255))
			_w8(sb1, pboff + 4, clampi(int(pbd.get("bitter", 0)), 0, 255))
			_w8(sb1, pboff + 5, clampi(int(pbd.get("sour", 0)), 0, 255))
			_w8(sb1, pboff + 6, clampi(int(pbd.get("feel", 0)), 0, 255))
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
	var gs_all_src = sb1_src.get("game_stats_all", doc.get("game_stats_all", null))
	if gs_all_src is Array:
		for si in range(mini((gs_all_src as Array).size(), GAME_STATS_COUNT)):
			stat_vals[si] = int((gs_all_src as Array)[si]) & 0xFFFFFFFF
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
	# 联机平局 = link_battles - wins - losses（项目若提供 link_battles）
	if gsmap.has("GAME_STAT_LINK_BATTLE_DRAWS"):
		var lw := int(recs.get("link_wins", 0))
		var ll := int(recs.get("link_losses", 0))
		var lb := int(recs.get("link_battles", 0))
		var draws_v := int(recs.get("link_draws", maxi(0, lb - lw - ll)))
		var idxd := int(gsmap["GAME_STAT_LINK_BATTLE_DRAWS"])
		if idxd >= 0 and idxd < GAME_STATS_COUNT:
			stat_vals[idxd] = draws_v & 0xFFFFFFFF
	# 树果采摘 / 孵蛋 / 钓鱼 / 进化 / 华丽大赛参赛等已有记录项
	var extra_stats := {
		"GAME_STAT_PLANTED_BERRIES": "berries_planted",
		"GAME_STAT_HATCHED_EGGS": "hatched_eggs",
		"GAME_STAT_EVOLVED_POKEMON": "evolved_pokemon",
		"GAME_STAT_ENTERED_CONTEST": "contests_entered",
		"GAME_STAT_RECEIVED_RIBBONS": "ribbons_received",
	}
	for gname2 in extra_stats.keys():
		var rk2 := str(extra_stats[gname2])
		if gsmap.has(gname2) and recs.has(rk2):
			var idxe := int(gsmap[gname2])
			if idxe >= 0 and idxe < GAME_STATS_COUNT:
				stat_vals[idxe] = int(recs[rk2]) & 0xFFFFFFFF
	for si2 in range(GAME_STATS_COUNT):
		_w32(sb1, 0x159C + si2 * 4, (int(stat_vals[si2]) & 0xFFFFFFFF) ^ (key & 0xFFFFFFFF))
	# 树果地（0x169C，128 × 8B：berry, stage:7|stopGrowth:1, u16 minutes, yield,
	#   regrowth:4|watered1..4，末 2B 对齐填充）
	var berries_sys: Dictionary = (systems.get("berries", {})) as Dictionary if systems.get("berries") is Dictionary else {}
	var plots_src: Dictionary = (berries_sys.get("plots", {})) as Dictionary if berries_sys.get("plots") is Dictionary else {}
	var btree_ids: Dictionary = d["berry_trees"] as Dictionary
	for site_k in plots_src.keys():
		var site_s := str(site_k)
		if not btree_ids.has(site_s):
			continue
		var tidx := int(btree_ids[site_s])
		if tidx < 0 or tidx >= 128:
			continue
		var pv = plots_src[site_k]
		if not (pv is Dictionary):
			continue
		var plotd := pv as Dictionary
		var brec: Dictionary = (d["berry_recs"] as Dictionary).get(str(plotd.get("berry", "")).to_upper(), {}) as Dictionary
		var bid2 := int(brec.get("id", 0)) & 0xFF
		if bid2 <= 0:
			continue
		var bst := clampi(int(plotd.get("stage", 0)), 0, 127)
		var bstop := 1 if bool(plotd.get("stop_growth", false)) else 0
		var boff := 0x169C + tidx * 8
		_w8(sb1, boff + 0, bid2)
		_w8(sb1, boff + 1, (bst & 0x7F) | (bstop << 7))
		var bmins := 0 if bst >= 5 else clampi(int(plotd.get("minutes_left", 0)), 0, 65535)
		_w16(sb1, boff + 2, bmins)
		_w8(sb1, boff + 4, clampi(int(plotd.get("yield", 0)), 0, 255))
		var bregr := int(plotd.get("regrowth", 0)) & 0xF
		var bwbits := 0
		var wv = plotd.get("watered", [])
		if wv is Array:
			for wi2 in range(4):
				if wi2 < (wv as Array).size() and bool((wv as Array)[wi2]):
					bwbits |= 1 << (4 + wi2)
		_w8(sb1, boff + 5, bregr | bwbits)
	# 秘密基地（0x1A9C，20 × 0xA0，仅建模 0 号位 + 其余基地基础信息）
	var sbsys: Dictionary = (systems.get("secret_base", {})) as Dictionary if systems.get("secret_base") is Dictionary else {}
	var sb_decs_src = sbsys.get("decorations", [])
	var sb0 := 0x1A9C
	var sb0_any := (not (sb_decs_src is Array) or not (sb_decs_src as Array).is_empty()) or str(sbsys.get("owner", "")) != ""
	if sb0_any:
		_w8(sb1, sb0 + 0, 0)  # secretBaseId（保留 0 号；项目以 map 字符串定位）
		_w8(sb1, sb0 + 1, 0x01)  # toRegister=1
		var sowner := str(sbsys.get("owner", name))
		var snb := encode_gba_name(sowner, 7, false)
		_copy_to(sb1, sb0 + 2, snb, 0, 7)
		_w32(sb1, sb0 + 9, tid)
		_w8(sb1, sb0 + 13, 2)  # LANGUAGE_ENGLISH
		var regv = sbsys.get("registry", [])
		_w16(sb1, sb0 + 14, mini((regv as Array).size() if regv is Array else 0, 65535))
		_w8(sb1, sb0 + 16, 0)
		if sb_decs_src is Array:
			for sdi in range(mini((sb_decs_src as Array).size(), 16)):
				var did := _resolve_decor_id((sb_decs_src as Array)[sdi])
				if did > 0:
					_w8(sb1, sb0 + 18 + sdi, did)
					_w8(sb1, sb0 + 34 + sdi, sdi)
	# 玩家房间装饰 + 装饰库存（8 分类紧凑数组）
	var dec_src = sb1_src.get("decorations", doc.get("decorations", {}))
	var dec_by_cat := {"DESK": [], "CHAIR": [], "PLANT": [], "ORNAMENT": [], "MAT": [], "POSTER": [], "DOLL": [], "CUSHION": []}
	if dec_src is Dictionary:
		var dec_ids: Array = []
		for dk in (dec_src as Dictionary).keys():
			var did2 := _resolve_decor_id(dk)
			if did2 <= 0:
				did2 = _resolve_decor_id((dec_src as Dictionary)[dk])
			if did2 > 0 and not dec_ids.has(did2):
				dec_ids.append(did2)
		dec_ids.sort()
		for did3_v in dec_ids:
			var did3 := int(did3_v)
			var cat := str((d["decor_cat"] as Dictionary).get(did3, ""))
			if dec_by_cat.has(cat):
				(dec_by_cat[cat] as Array).append(did3)
	var decor_layout := [
		["DESK", 0x2734, 10], ["CHAIR", 0x273E, 10], ["PLANT", 0x2748, 10], ["ORNAMENT", 0x2752, 30],
		["MAT", 0x2770, 30], ["POSTER", 0x278E, 10], ["DOLL", 0x2798, 40], ["CUSHION", 0x27C0, 10],
	]
	for dli in decor_layout:
		var catk := str(dli[0])
		var dlo := int(dli[1])
		var dlc := int(dli[2])
		var dlarr: Array = dec_by_cat[catk] as Array
		for di2 in range(mini(dlarr.size(), dlc)):
			_w8(sb1, dlo + di2, int(dlarr[di2]) & 0xFF)
	# 培育屋（0x3030，DayCare 0x120 = 2×DaycareMon 0x8C + offspringPersonality + stepCounter）
	var dc_src: Dictionary = (systems.get("daycare", {})) as Dictionary if systems.get("daycare") is Dictionary else {}
	var dc_mons = dc_src.get("mons", [])
	var dc_any := (dc_mons is Array and not (dc_mons as Array).is_empty()) or bool(dc_src.get("egg_ready", false))
	if dc_any:
		var dc_base := 0x3030
		for dci in range(2):
			if dc_mons is Array and dci < (dc_mons as Array).size() and (dc_mons as Array)[dci] is Dictionary:
				var dcmon := (dc_mons as Array)[dci] as Dictionary
				var mbuf2 := encode_box_mon(dcmon, ctx)
				_copy_to(sb1, dc_base + dci * 0x8C, mbuf2, 0, 80)
				var mmoff := dc_base + dci * 0x8C + 0x50
				var pnb2 := encode_gba_name(name, 8, true)
				_copy_to(sb1, mmoff + 0x12, pnb2, 0, 8)
				_w32(sb1, mmoff + 0x1A, tid)
				var dsid := int((d["species_ids"] as Dictionary).get(str(dcmon.get("species", "")).to_upper(), 0))
				_w16(sb1, mmoff + 0x1E, dsid & 0xFFFF)
				_w16(sb1, mmoff + 0x20, resolve_item_id(str(dcmon.get("item", "ITEM_NONE"))) & 0xFFFF)
				var onb2 := encode_gba_name(str(dcmon.get("ot_name", name)), 8, true)
				_copy_to(sb1, mmoff + 0x24, onb2, 0, 8)
				var mnb2 := _encode_mon_nickname(dcmon, str(dcmon.get("species", "")), 11, true)
				_copy_to(sb1, mmoff + 0x2C, mnb2, 0, 11)
				_w8(sb1, mmoff + 0x37, 0x22)  # gameLanguage=2 / monLanguage=2
				_w32(sb1, dc_base + dci * 0x8C + 0x88, int(dc_src.get("steps", 0)) & 0xFFFFFFFF)
		var dcoff_pers := dc_base + 0x118
		var dcoff_step := dc_base + 0x11C
		if bool(dc_src.get("egg_ready", false)):
			var esid := int((d["species_ids"] as Dictionary).get(str(dc_src.get("egg_species", "")).to_upper(), 0))
			_w32(sb1, dcoff_pers, _encode_egg_personality(esid))
		_w8(sb1, dcoff_step, int(dc_src.get("steps", 0)) & 0xFF)
	# 联机对战记录（0x3150：5 × 16B + languages[5]）
	var lbr_src_v = sb1_src.get("link_battle_records", [])
	var lbr_entries: Array = []
	if lbr_src_v is Array:
		for le in (lbr_src_v as Array):
			if le is Dictionary:
				lbr_entries.append(le)
	if lbr_entries.is_empty():
		var lw2 := int(recs.get("link_wins", 0))
		var ll2 := int(recs.get("link_losses", 0))
		var lb2 := int(recs.get("link_battles", 0))
		var ld2 := int(recs.get("link_draws", maxi(0, lb2 - lw2 - ll2)))
		if lw2 + ll2 + ld2 > 0:
			lbr_entries.append({"name": name, "trainer_id": 0, "wins": lw2, "losses": ll2, "draws": ld2})
	for lbri in range(mini(lbr_entries.size(), 5)):
		var lbe: Dictionary = lbr_entries[lbri] as Dictionary
		var lboff := 0x3150 + lbri * 16
		var lnb := encode_gba_name(str(lbe.get("name", "")), 8, true)
		_copy_to(sb1, lboff, lnb, 0, 8)
		_w16(sb1, lboff + 8, int(lbe.get("trainer_id", 0)) & 0xFFFF)
		_w16(sb1, lboff + 10, clampi(int(lbe.get("wins", 0)), 0, 65535))
		_w16(sb1, lboff + 12, clampi(int(lbe.get("losses", 0)), 0, 65535))
		_w16(sb1, lboff + 14, clampi(int(lbe.get("draws", 0)), 0, 65535))
		_w8(sb1, 0x3150 + 0x50 + lbri, 2)
	# 礼物缎带（0x31A8，11 字节位图）
	var gr_v = sb1_src.get("gift_ribbons", [])
	if gr_v is Array:
		for gri in range(mini((gr_v as Array).size(), 11)):
			_w8(sb1, 0x31A8 + gri, int((gr_v as Array)[gri]) & 0xFF)
	# 巡回者（0x31DC，28B）
	var roam: Dictionary = (sb1_src.get("roamer", {})) as Dictionary if sb1_src.get("roamer") is Dictionary else {}
	if not roam.is_empty():
		_w32(sb1, 0x31DC + 0, int(roam.get("ivs", 0)) & 0xFFFFFFFF)
		_w32(sb1, 0x31DC + 4, int(roam.get("personality", 0)) & 0xFFFFFFFF)
		var rsp = roam.get("species", 0)
		var rsid := int(rsp) if (rsp is int or rsp is float) else int((d["species_ids"] as Dictionary).get(str(rsp).to_upper(), 0))
		_w16(sb1, 0x31DC + 8, rsid & 0xFFFF)
		_w16(sb1, 0x31DC + 10, int(roam.get("hp", 0)) & 0xFFFF)
		_w8(sb1, 0x31DC + 12, int(roam.get("level", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 13, int(roam.get("status", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 14, int(roam.get("cool", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 15, int(roam.get("beauty", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 16, int(roam.get("cute", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 17, int(roam.get("smart", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 18, int(roam.get("tough", 0)) & 0xFF)
		_w8(sb1, 0x31DC + 19, 1 if bool(roam.get("active", false)) else 0)
	# 训练家名册（0x3B98，20 × 12B：u32 trainerId + name[8]）与山丘时间（0x3718，3 × u32）
	var tnr_v = sb1_src.get("trainer_name_records", [])
	if tnr_v is Array:
		for tni in range(mini((tnr_v as Array).size(), 20)):
			if not ((tnr_v as Array)[tni] is Dictionary):
				continue
			var tnr: Dictionary = (tnr_v as Array)[tni] as Dictionary
			var tnoff := 0x3B98 + tni * 12
			_w32(sb1, tnoff, int(tnr.get("trainer_id", 0)) & 0xFFFFFFFF)
			var tnnb := encode_gba_name(str(tnr.get("name", "")), 8, true)
			_copy_to(sb1, tnoff + 4, tnnb, 0, 8)
	var tht_v = sb1_src.get("trainer_hill_times", [])
	if tht_v is Array:
		for thi in range(mini((tht_v as Array).size(), TRAINER_HILL_MODES)):
			_w32(sb1, 0x3718 + thi * 4, int((tht_v as Array)[thi]) & 0xFFFFFFFF)
	var th_v = sb1_src.get("trainer_hill", {})
	if th_v is Dictionary and not (th_v as Dictionary).is_empty():
		var thd := th_v as Dictionary
		_w32(sb1, 0x3D64, int(thd.get("timer", 0)) & 0xFFFFFFFF)
		_w32(sb1, 0x3D68, int(thd.get("best_time", 0)) & 0xFFFFFFFF)
		_w8(sb1, 0x3D6C, int(thd.get("unk", 0)) & 0xFF)
		_w8(sb1, 0x3D6D, int(thd.get("unused", 0)) & 0xFF)
		_w16(sb1, 0x3D6E, int(thd.get("flags", 0)) & 0xFFFF)
	# SaveBlock1 其余字段（mapView / TV / 新闻 / 大爆发 / GabbyAndTy / EasyChat / 邮件 / 趋势 / 竞赛 /
	# 外部事件 / 谜之果 / 神秘礼物 / RAM 脚本 / 混合礼物 / 百货与注册文本 / Walda 等）
	_encode_sb1_extras(sb1, sb1_src, doc)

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
			var hnb := _encode_mon_nickname(hm, str(hm.get("species", "")), 10, false)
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
			var hnb2 := _encode_mon_nickname(pm, str(pm.get("species", "")), 10, false)
			_copy_to(hof, hoff2 + 10, hnb2, 0, 10)
	var blocks := {"sb2": sb2, "sb1": sb1, "st": st, "hof": hof, "hof_has": hof_has, "dex": dex}
	if doc.get("TrainerHillChallenge") is Dictionary:
		blocks["trainer_hill_challenge"] = _encode_trainer_hill_challenge(doc["TrainerHillChallenge"] as Dictionary)
	if doc.get("RecordedBattle") is Dictionary:
		blocks["recorded_battle"] = _encode_recorded_battle(doc["RecordedBattle"] as Dictionary)
	return blocks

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
	if blocks.has("trainer_hill_challenge"):
		_write_special_sector(out, 30, blocks["trainer_hill_challenge"] as Array)
	if blocks.has("recorded_battle"):
		_write_special_sector(out, 31, blocks["recorded_battle"] as Array)
	var packed := PackedByteArray()
	packed.resize(SAVE_FILE_SIZE)
	for i in range(SAVE_FILE_SIZE):
		packed[i] = int(out[i]) & 0xFF
	return {
		"ok": true, "bytes": packed, "size": SAVE_FILE_SIZE, "counter": counter,
		"slot": slot_written + 1, "backup_slot": backup_written + 1 if backup_written >= 0 else 0,
		"encryption_key": key, "hof_written": bool(blocks.get("hof_has", false)),
		"trainer_hill_challenge_written": blocks.has("trainer_hill_challenge"),
		"recorded_battle_written": blocks.has("recorded_battle"),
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
				var hof_ent := {
					"tid": htid, "personality": hpid, "species": hsp, "level": hlv,
					"nickname": decode_gba_name(hof, hoff + 10, 10),
				}
				_put_empty_nickname_raw(hof_ent, hof, hoff + 10, 10, false)
				team.append(hof_ent)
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
	var opt_btn := _r8(sb2, 0x13)
	var opt_raw := _r16(sb2, 0x14)
	var options := {
		"button_mode": opt_btn, "raw": opt_raw,
		"text_speed": opt_raw & 0x7, "window_frame": (opt_raw >> 3) & 0x1F,
		"sound": (opt_raw >> 8) & 1, "battle_style": (opt_raw >> 9) & 1,
		"battle_scene_off": (opt_raw >> 10) & 1, "map_zoom": (opt_raw >> 11) & 1,
	}
	var clk_local := _read_time(sb2, 0x98)
	var dex_order := _r8(sb2, 0x18)
	var dex_unown := _r32(sb2, 0x1C)
	var dex_spinda := _r32(sb2, 0x20)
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
	var pokedex := {"seen": pdx_seen, "owned": pdx_owned,
		"order": dex_order, "mode": mode, "national_magic": nat_magic,
		"unown_personality": dex_unown, "spinda_personality": dex_spinda}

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
	# 背包完整槽位（含未使用槽位的 quantity 残留密文解码值，重写时按当前 key 重新加密可逐字节还原）
	var bag_slots := {}
	for peg2 in BAG_LAYOUT:
		var pkey2 := str(peg2["pocket"])
		var cap2 := int(peg2["cap"])
		var off2 := int(peg2["off"])
		var slot_arr: Array = []
		for si4 in range(cap2):
			var iid4 := _r16(sb1, off2 + si4 * 4)
			var qty4 := (_r16(sb1, off2 + si4 * 4 + 2) ^ (key & 0xFFFF)) & 0xFFFF
			slot_arr.append({"item_id": iid4, "quantity": qty4})
		bag_slots[pkey2] = slot_arr
	# 游戏统计（XOR key 解密）
	var recs := {}
	var gsmap: Dictionary = d["game_stats"] as Dictionary
	var inv_stats := {}
	for gn2 in gsmap.keys():
		inv_stats[int(gsmap[gn2])] = str(gn2)
	var stat_dec := {}
	var game_stats_all: Array = []
	for si2 in range(GAME_STATS_COUNT):
		var stat_v2 := (_r32(sb1, 0x159C + si2 * 4) ^ key) & 0xFFFFFFFF
		stat_dec[si2] = stat_v2
		game_stats_all.append(stat_v2)
	var stat_recs := {
		"GAME_STAT_STEPS": "steps", "GAME_STAT_TRAINER_BATTLES": "trainers_defeated",
		"GAME_STAT_POKEMON_CAPTURES": "caught_total", "GAME_STAT_WON_CONTEST": "contests_won",
		"GAME_STAT_POKEBLOCKS": "pokeblocks_made", "GAME_STAT_POKEMON_TRADES": "trades",
		"GAME_STAT_LINK_BATTLE_WINS": "link_wins", "GAME_STAT_LINK_BATTLE_LOSSES": "link_losses",
		"GAME_STAT_ENTERED_HOF": "game_clear_count",
		"GAME_STAT_LINK_BATTLE_DRAWS": "__link_draws",
		"GAME_STAT_PLANTED_BERRIES": "berries_planted",
		"GAME_STAT_HATCHED_EGGS": "hatched_eggs",
		"GAME_STAT_EVOLVED_POKEMON": "evolved_pokemon",
		"GAME_STAT_ENTERED_CONTEST": "contests_entered",
		"GAME_STAT_RECEIVED_RIBBONS": "ribbons_received",
	}
	var link_draws_v := 0
	for sname in stat_recs.keys():
		if gsmap.has(sname):
			var idx3 := int(gsmap[sname])
			var v3 := int(stat_dec.get(idx3, 0))
			if v3 > 0:
				var rkey3 := str(stat_recs[sname])
				if rkey3 == "__link_draws":
					link_draws_v = v3
				else:
					recs[rkey3] = v3
	if link_draws_v > 0:
		recs["link_draws"] = link_draws_v
	if recs.has("link_wins") or recs.has("link_losses"):
		var lb_sum := int(recs.get("link_wins", 0)) + int(recs.get("link_losses", 0)) + link_draws_v
		if lb_sum > 0:
			recs["link_battles"] = maxi(int(recs.get("link_battles", 0)), lb_sum)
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

	# PC 道具（50 槽，quantity 不加密）
	var pc_items := {}
	for pii in range(50):
		var piid := _r16(sb1, 0x498 + pii * 4)
		if piid == 0:
			continue
		var pq := _r16(sb1, 0x498 + pii * 4 + 2)
		if pq <= 0:
			continue
		var pik := item_key_from_id(piid)
		if pik != "ITEM_NONE":
			pc_items[pik] = int(pc_items.get(pik, 0)) + pq
	var registered_item := item_key_from_id(_r16(sb1, 0x496)) if _r16(sb1, 0x496) != 0 else "ITEM_NONE"

	# 宝方块（40 × 8B）
	var pokeblocks_dec: Array = []
	for pbi2 in range(40):
		var pboff2 := 0x848 + pbi2 * 8
		var pb_col := _r8(sb1, pboff2)
		var pb_sp := _r8(sb1, pboff2 + 1)
		var pb_dr := _r8(sb1, pboff2 + 2)
		var pb_sw := _r8(sb1, pboff2 + 3)
		var pb_bi := _r8(sb1, pboff2 + 4)
		var pb_so := _r8(sb1, pboff2 + 5)
		var pb_fe := _r8(sb1, pboff2 + 6)
		if pb_col == 0 and pb_sp == 0 and pb_dr == 0 and pb_sw == 0 and pb_bi == 0 and pb_so == 0 and pb_fe == 0:
			continue
		var lvl := maxi(maxi(maxi(pb_sp, pb_dr), maxi(pb_sw, pb_bi)), pb_so)
		pokeblocks_dec.append({
			"color": pb_col if pb_col < POKEBLOCK_COLOR_KEYS.size() else 0,
			"color_key": str(POKEBLOCK_COLOR_KEYS[pb_col] if pb_col < POKEBLOCK_COLOR_KEYS.size() else "NONE"),
			"color_name": str(POKEBLOCK_COLOR_TEXT[pb_col] if pb_col < POKEBLOCK_COLOR_TEXT.size() else "NONE"),
			"spicy": pb_sp, "dry": pb_dr, "sweet": pb_sw, "bitter": pb_bi, "sour": pb_so,
			"feel": pb_fe, "level": lvl, "berries": [],
		})

	# 树果地（128 × 8B）
	var plots_dec := {}
	var btree_rev: Dictionary = d["berry_tree_by_id"] as Dictionary
	var bkey_by_id: Dictionary = d["berry_key_by_id"] as Dictionary
	for tidx2 in range(128):
		var boff2 := 0x169C + tidx2 * 8
		var bid3 := _r8(sb1, boff2)
		if bid3 == 0:
			continue
		var site2 := str(btree_rev.get(tidx2, ""))
		var bkey2 := str(bkey_by_id.get(bid3, ""))
		if site2 == "" or bkey2 == "":
			continue
		var bsbyte2 := _r8(sb1, boff2 + 1)
		var bstage2 := bsbyte2 & 0x7F
		var bstop2 := ((bsbyte2 >> 7) & 1) != 0
		var bmins2 := _r16(sb1, boff2 + 2)
		var byield := _r8(sb1, boff2 + 4)
		var bwb2 := _r8(sb1, boff2 + 5)
		var plot2 := {
			"berry": bkey2, "stage": bstage2, "minutes_left": bmins2,
			"watered": [bool(bwb2 & 0x10), bool(bwb2 & 0x20), bool(bwb2 & 0x40), bool(bwb2 & 0x80)],
			"yield": byield, "planted_at": 0,
		}
		if bstop2:
			plot2["stop_growth"] = true
		var bregr2 := bwb2 & 0xF
		if bregr2 != 0:
			plot2["regrowth"] = bregr2
		plots_dec[site2] = plot2

	# 装饰库存（8 分类紧凑数组）与秘密基地
	var decorations_dec := {}
	var decor_arrays := [
		[0x2734, 10], [0x273E, 10], [0x2748, 10], [0x2752, 30],
		[0x2770, 30], [0x278E, 10], [0x2798, 40], [0x27C0, 10],
	]
	for da in decor_arrays:
		var dao := int((da as Array)[0])
		var dac := int((da as Array)[1])
		for dai in range(dac):
			var did4 := _r8(sb1, dao + dai)
			if did4 > 0:
				decorations_dec["DECOR:%d" % did4] = _decor_key_name(did4)
	var secret_base_dec := {"id": "", "map": "", "owner": "", "decorations": [], "other_bases": [], "registry": []}
	var sb0 := 0x1A9C
	var sb0_id := _r8(sb1, sb0)
	var sb0_owner := decode_gba_name(sb1, sb0 + 2, 7)
	var sb0_decs: Array = []
	for sdi2 in range(16):
		var sdid := _r8(sb1, sb0 + 18 + sdi2)
		if sdid > 0:
			sb0_decs.append(_decor_key_name(sdid))
	if sb0_id != 0 or sb0_owner != "" or not sb0_decs.is_empty():
		secret_base_dec["id"] = "base_%d" % sb0_id
		secret_base_dec["owner"] = sb0_owner
		secret_base_dec["decorations"] = sb0_decs
		var reg_n2 := _r16(sb1, sb0 + 14)
		var reg_l2: Array = []
		for rgi in range(mini(reg_n2, 20)):
			reg_l2.append(rgi)
		secret_base_dec["registry"] = reg_l2
	for obi in range(1, 20):
		var obase := sb0 + obi * 0xA0
		var ob_id := _r8(sb1, obase)
		var ob_owner := decode_gba_name(sb1, obase + 2, 7)
		var ob_decs: Array = []
		for odi in range(16):
			var odid := _r8(sb1, obase + 18 + odi)
			if odid > 0:
				ob_decs.append(_decor_key_name(odid))
		if ob_id != 0 or ob_owner != "" or not ob_decs.is_empty():
			(secret_base_dec["other_bases"] as Array).append({"id": ob_id, "owner": ob_owner, "decorations": ob_decs})

	# 培育屋（DayCare @0x3030）
	var daycare_mons: Array = []
	for dci2 in range(2):
		var dcbase2 := 0x3030 + dci2 * 0x8C
		var dcmon2 := decode_box_mon(sb1, dcbase2)
		if not dcmon2.is_empty():
			daycare_mons.append(dcmon2)
	var dc_steps2 := _r8(sb1, 0x3030 + 0x11C)
	var dc_pid2 := _r32(sb1, 0x3030 + 0x118)
	var dc_egg_ready2 := dc_pid2 != 0
	var daycare_dec := {
		"mons": daycare_mons, "steps": dc_steps2, "egg_ready": dc_egg_ready2,
		"egg_species": _decode_egg_species(dc_pid2, daycare_mons) if dc_egg_ready2 else "",
	}

	# 联机对战记录（5 × 16B + languages[5]）
	var lbr_dec: Array = []
	var lbr_sw := 0
	var lbr_sl := 0
	var lbr_sd := 0
	for lbi in range(5):
		var lboff2 := 0x3150 + lbi * 16
		var lnm := decode_gba_name(sb1, lboff2, 8)
		var ltid2 := _r16(sb1, lboff2 + 8)
		var lwins := _r16(sb1, lboff2 + 10)
		var lloss := _r16(sb1, lboff2 + 12)
		var ldraw := _r16(sb1, lboff2 + 14)
		if lnm != "" or ltid2 != 0 or lwins + lloss + ldraw > 0:
			lbr_dec.append({"name": lnm, "trainer_id": ltid2, "wins": lwins, "losses": lloss, "draws": ldraw})
			lbr_sw += lwins
			lbr_sl += lloss
			lbr_sd += ldraw
	if lbr_sw + lbr_sl > 0:
		if not recs.has("link_wins") and lbr_sw > 0:
			recs["link_wins"] = lbr_sw
		if not recs.has("link_losses") and lbr_sl > 0:
			recs["link_losses"] = lbr_sl
	if lbr_sw + lbr_sl + lbr_sd > 0:
		recs["link_battles"] = maxi(int(recs.get("link_battles", 0)), lbr_sw + lbr_sl + lbr_sd)
	if lbr_sd > 0 and not recs.has("link_draws"):
		recs["link_draws"] = lbr_sd

	# 礼物缎带 / 巡回者 / 训练家名册 / 山丘
	var gift_ribbons_dec: Array = []
	var gift_any := false
	for gri2 in range(11):
		var grv := _r8(sb1, 0x31A8 + gri2)
		gift_ribbons_dec.append(grv)
		if grv != 0:
			gift_any = true
	var roamer_dec: Dictionary = {}
	var rm_ivs := _r32(sb1, 0x31DC)
	var rm_pid := _r32(sb1, 0x31DC + 4)
	var rm_sp := _r16(sb1, 0x31DC + 8)
	var rm_hp := _r16(sb1, 0x31DC + 10)
	var rm_lv := _r8(sb1, 0x31DC + 12)
	var rm_status := _r8(sb1, 0x31DC + 13)
	var rm_active := _r8(sb1, 0x31DC + 19) != 0
	if rm_active or rm_ivs != 0 or rm_pid != 0 or rm_sp != 0:
		var rm_sp_name := str((d["species_by_id"] as Dictionary).get(rm_sp, ""))
		roamer_dec = {
			"ivs": rm_ivs, "personality": rm_pid,
			"species": rm_sp_name if rm_sp_name != "" else rm_sp,
			"hp": rm_hp, "level": rm_lv, "status": rm_status,
			"cool": _r8(sb1, 0x31DC + 14), "beauty": _r8(sb1, 0x31DC + 15),
			"cute": _r8(sb1, 0x31DC + 16), "smart": _r8(sb1, 0x31DC + 17),
			"tough": _r8(sb1, 0x31DC + 18), "active": rm_active,
		}
	var tnr_dec: Array = []
	for tni2 in range(20):
		var tnoff2 := 0x3B98 + tni2 * 12
		var tn_id := _r32(sb1, tnoff2)
		var tn_name := decode_gba_name(sb1, tnoff2 + 4, 8)
		if tn_id != 0 or tn_name != "":
			tnr_dec.append({"trainer_id": tn_id, "name": tn_name})
	var tht_dec: Array = []
	var tht_any := false
	for thi2 in range(TRAINER_HILL_MODES):
		var thv := _r32(sb1, 0x3718 + thi2 * 4)
		tht_dec.append(thv)
		if thv != 0:
			tht_any = true
	var th_dec: Dictionary = {}
	var th_timer := _r32(sb1, 0x3D64)
	var th_best := _r32(sb1, 0x3D68)
	var th_unk := _r8(sb1, 0x3D6C)
	var th_unused := _r8(sb1, 0x3D6D)
	var th_flags := _r16(sb1, 0x3D6E)
	if th_timer != 0 or th_best != 0 or th_unk != 0 or th_unused != 0 or th_flags != 0:
		th_dec = {"timer": th_timer, "best_time": th_best, "unk": th_unk,
			"unused": th_unused, "flags": th_flags}

	# 开拓区（SB2 BattleFrontier @0x64C）：BP / 卡片BP / 对战数 / 各设施当前连胜（取各模式最大值）
	var frontier := {"bp": _r16(sb2, 0xEB8), "symbols": {}, "streaks": {}}
	var fcard2 := _r16(sb2, 0xEBA)
	if fcard2 != int(frontier["bp"]):
		frontier["card_bp"] = fcard2
	var fbattles2 := _r32(sb2, 0xEBC)
	if fbattles2 != 0:
		frontier["battles"] = fbattles2
	var fstreak_specs := [
		["tower", 0xCE0, 8], ["dome", 0xD0C, 4], ["palace", 0xDC8, 4],
		["arena", 0xDDA, 2], ["factory", 0xDE2, 4], ["pike", 0xE04, 2], ["pyramid", 0xE1A, 2],
	]
	var fstreaks_dec := {}
	for fspec in fstreak_specs:
		var fkey := str((fspec as Array)[0])
		var fo := int((fspec as Array)[1])
		var fn := int((fspec as Array)[2])
		var fmax := 0
		for fi in range(fn):
			fmax = maxi(fmax, _r16(sb2, fo + fi * 2))
		if fmax > 0:
			fstreaks_dec[fkey] = fmax
	frontier["streaks"] = fstreaks_dec

	var clk_dec := {
		"hour": int(clk_local["hour"]), "minute": int(clk_local["minute"]),
		"day": int(clk_local["day"]), "acc": float(clk_local["second"]),
		"set": (int(clk_local["day"]) != 0 or int(clk_local["hour"]) != 0 or int(clk_local["minute"]) != 0 or int(clk_local["second"]) != 0),
	}
	var play_time_dict := {"hours": hours, "minutes": minutes, "seconds": seconds, "vblanks": vblanks, "maxed": hours >= 999}
	var systems := {
		"version": 2, "clock": clk_dec, "play_time": play_time_dict,
		"pokedex": pokedex, "pc": pc, "daycare": daycare_dec,
		"berries": {"plots": plots_dec}, "pokeblocks": pokeblocks_dec,
		"secret_base": secret_base_dec, "frontier": frontier, "records": recs,
		"berry_powder": powder_dec,
	}
	var hof := {"records": recs.duplicate(true), "flag_game_clear": game_clear_flag}
	if not hof_teams.is_empty():
		hof["teams"] = hof_teams
	var play_time_text := "%d:%02d" % [hours, minutes]
	var sb2_out := {
		"player_name": name, "player_gender": gender,
		"player_trainer_id": tid,
		"play_time": play_time_dict,
		"pokedex": pokedex, "frontier": frontier,
		"special_save_warp_flags": special,
		"options": options,
		"local_time_offset": clk_local,
		"encryption_key": key,
		"berry_powder": powder_dec,
		"rng_state": "0",
	}
	var sb1_out := {
		"map": map_name, "x": px, "y": py, "dir": 1,
		"registered_item": registered_item,
		"pc_items": pc_items, "decorations": decorations_dec,
		"saved_music": _r16(sb1, 0x2C), "weather": _r8(sb1, 0x2E),
		"weather_cycle_stage": _r8(sb1, 0x2F), "flash_level": _r8(sb1, 0x30),
		"map_layout_id": _r16(sb1, 0x32),
		"vars": vars, "flags": flags, "party": party, "bag": bag,
		"bag_slots": bag_slots, "game_stats_all": game_stats_all,
		"money": money, "coins": coins, "starter_choice": -1,
		"systems": systems,
	}
	if not lbr_dec.is_empty():
		sb1_out["link_battle_records"] = lbr_dec
	if gift_any:
		sb1_out["gift_ribbons"] = gift_ribbons_dec
	if not roamer_dec.is_empty():
		sb1_out["roamer"] = roamer_dec
	if not tnr_dec.is_empty():
		sb1_out["trainer_name_records"] = tnr_dec
	if tht_any:
		sb1_out["trainer_hill_times"] = tht_dec
	if not th_dec.is_empty():
		sb1_out["trainer_hill"] = th_dec
	# 对象事件 / 对象事件模板：非全 0 时逐字段解码（继续游戏时玩家/NPC 生成依赖它们）
	if not _all_zero(sb1, 0xA30, OBJECT_EVENTS_COUNT * OBJECT_EVENT_SIZE):
		var oe_list: Array = []
		for oei in range(OBJECT_EVENTS_COUNT):
			oe_list.append(_decode_object_event(sb1, 0xA30 + oei * OBJECT_EVENT_SIZE))
		sb1_out["object_events"] = oe_list
	if not _all_zero(sb1, 0xC70, OBJECT_EVENT_TEMPLATES_COUNT * OBJECT_EVENT_TEMPLATE_SIZE):
		var oet_list: Array = []
		for oeti in range(OBJECT_EVENT_TEMPLATES_COUNT):
			oet_list.append(_decode_object_event_template(sb1, 0xC70 + oeti * OBJECT_EVENT_TEMPLATE_SIZE))
		sb1_out["object_event_templates"] = oet_list
	# 其余未建模区段（mapView/TV/新闻/邮件/趋势/竞赛/外部事件/谜之果/神秘礼物/RAM 脚本/注册文本/Walda 等）逐字段解码
	var sb1_extras := _decode_sb1_extras(sb1)
	for eks in sb1_extras.keys():
		sb1_out[eks] = sb1_extras[eks]
	if _r32(sb2, 0xA8) != 0:
		sb2_out["gcn_link_flags"] = _r32(sb2, 0xA8)
	var doc := {
		"slot": 1, "player_name": name, "player_gender": gender,
		"map": map_name, "x": px, "y": py, "dir": 1,
		"vars": vars, "flags": flags, "party": party, "bag": bag, "money": money,
		"player_trainer_id": tid, "play_time": play_time_text,
		"starter_choice": -1,
		"pc_items": pc_items, "decorations": decorations_dec,
		"systems": systems.duplicate(true),
		"SaveBlock2": sb2_out, "SaveBlock1": sb1_out,
		"PokemonStorage": pc, "HallOfFame": hof,
	}
	if powder_dec != 0:
		doc["berry_powder"] = powder_dec
	if sb1_out.has("object_events"):
		doc["object_events"] = (sb1_out["object_events"] as Array).duplicate(true)
	if sb1_out.has("object_event_templates"):
		doc["object_event_templates"] = (sb1_out["object_event_templates"] as Array).duplicate(true)
	return {
		"doc": doc, "player_name": name, "player_gender": gender, "player_trainer_id": tid,
		"map": map_name, "x": px, "y": py, "money": money, "coins": coins,
		"party_count": party.size(), "bag_items": bag.size(),
		"flags_count": flags.size(), "vars_count": vars.size(),
		"pokedex_seen": pdx_seen.size(), "pokedex_owned": pdx_owned.size(),
		"pc_count": _pc_count_from_pc(pc), "hof_teams": hof_teams.size(),
		"encryption_key": key, "is_national": mode == 1 or nat_magic == 0xDA,
		"pc_items": pc_items.size(), "decorations": decorations_dec.size(),
		"berries": plots_dec.size(), "pokeblocks": pokeblocks_dec.size(),
		"daycare_mons": daycare_mons.size(), "daycare_egg": dc_egg_ready2,
		"frontier_bp": int(frontier["bp"]),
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
	var thc_src := _read_special_sector_src(arr, 30)
	var thc_present := not thc_src.is_empty()
	if thc_present:
		doc["TrainerHillChallenge"] = _decode_trainer_hill_challenge(thc_src)
	var rb_src := _read_special_sector_src(arr, 31)
	var rb_present := not rb_src.is_empty()
	if rb_present:
		doc["RecordedBattle"] = _decode_recorded_battle(rb_src)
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
		"pc_items": core.get("pc_items", 0), "decorations": core.get("decorations", 0),
		"berries": core.get("berries", 0), "pokeblocks": core.get("pokeblocks", 0),
		"daycare_mons": core.get("daycare_mons", 0), "daycare_egg": core.get("daycare_egg", false),
		"frontier_bp": core.get("frontier_bp", 0),
		"trainer_hill_challenge": thc_present, "recorded_battle": rb_present,
	}

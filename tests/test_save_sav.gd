extends SceneTree

## 原版加密 + GBA 卡带 .sav 互通专项回归：
##  1) 128 KiB 布局 / 32 扇区×0x1000 / 扇区页脚 id·checksum·signature·counter / 逻辑尺寸与校验和；
##  2) encryptionKey 生成与轮换、加密字段 XOR（money / coins / 背包数量 / gameStats / berryPowder /
##     宝可梦 48B secure 子结构按 personality%24 排列再 XOR (personality^otId)）；
##  3) 双槽轮转与备份槽、扇区损坏回退、坏档/空档/尺寸错误；
##  4) 导入还原（姓名/性别/ID/地图坐标/队伍/PC/背包/图鉴/旗标/变量/统计/殿堂扇区）；
##  5) 扩展字段建模：options/时钟、培育屋（2 槽+蛋+步数）、树果地 128 槽、宝方块 40 槽、
##     PC 道具 50 槽（数量不加密）、装饰库存 8 分类、秘密基地、开拓区 BP/连胜、联机记录、
##     巡回者/礼物缎带/训练家名册/山丘；
##  6) 接入项目流程：system_save_game 同步写 .sav、主菜单 CONTINUE 识别 .sav 回退、system_load_sav/import_sav。
## 运行: godot --headless --path . --script tests/test_save_sav.gd

const GS = preload("res://scripts/game_systems.gd")
const SB = preload("res://scripts/save_binary.gd")
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"
const BIRCH_SCENE := "res://scenes/birch_speech.tscn"
const JSON_PATH := "/tmp/hoenn_sav_test.json"
const JSON_PATH2 := "/tmp/hoenn_sav_test2.json"

var _pass: int = 0
var _fail: int = 0

func _init() -> void:
	await _run()
	print("结果: %d PASS / %d FAIL" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  OK   ", msg)
	else:
		_fail += 1
		print("  FAIL ", msg)

func _clean(path: String) -> void:
	var base := path.substr(0, path.length() - 5) if path.to_lower().ends_with(".json") else path
	for p in [path, path + ".bak", path + ".tmp", base + ".sav", base + ".sav.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _clear_engine_metas() -> void:
	for m in ["overworld_gs", "overworld_vars", "overworld_flags", "overworld_bag", "overworld_money",
			"overworld_trainer_id", "overworld_post_battle_warp", "overworld_battle_resume",
			"battle_result", "battle_result_gs", "overworld_dynamic_warp", "overworld_start_map",
			"overworld_player_name", "overworld_player_gender", "overworld_return_map",
			"overworld_load_save", "show_main_menu", "overworld_new_game"]:
		if Engine.has_meta(m):
			Engine.remove_meta(m)

func _spawn_ow() -> Node:
	var ow: Node = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	root.add_child(ow)
	return ow

func _u16(a: PackedByteArray, off: int) -> int:
	return int(a[off]) | (int(a[off + 1]) << 8)

func _u32(a: PackedByteArray, off: int) -> int:
	return int(a[off]) | (int(a[off + 1]) << 8) | (int(a[off + 2]) << 16) | (int(a[off + 3]) << 24)

func _calc_csum(a: PackedByteArray, off: int, size: int) -> int:
	var total := 0
	var i := 0
	while i + 4 <= size:
		total = (total + _u32(a, off + i)) & 0xFFFFFFFF
		i += 4
	return ((total >> 16) + total) & 0xFFFF

func _pattern_bytes(n: int, seed: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	for i in range(n):
		b[i] = (i * 13 + seed) & 0xFF
	return b

func _pattern_b64(n: int, seed: int) -> String:
	return Marshalls.raw_to_base64(_pattern_bytes(n, seed))

func _logical_size(sid: int) -> int:
	if sid == 0:
		return 0xF2C
	if sid <= 4:
		return mini(3968, 0x3D88 - (sid - 1) * 3968)
	if sid <= 13:
		return mini(3968, 0x83D0 - (sid - 5) * 3968)
	return 0

## 将逻辑偏移映射到物理槽字节偏移（slot_index = counter % 2）
func _phys(slot_index: int, sid: int, off_in_logical: int) -> int:
	if sid == 0:
		return slot_index * 14 * 4096 + off_in_logical
	if sid <= 4:
		var pos := (sid - 1) * 3968 + off_in_logical
		return slot_index * 14 * 4096 + (1 + pos / 3968) * 4096 + (pos % 3968)
	var pos2 := (sid - 5) * 3968 + off_in_logical
	return slot_index * 14 * 4096 + (5 + pos2 / 3968) * 4096 + (pos2 % 3968)

func _run() -> void:
	await process_frame
	await _test_export_format_encryption()
	await _test_key_rotation_and_import()
	await _test_dual_slot_fallback()
	await _test_unmodeled_fields()
	await _test_empty_nickname_raw()
	await _test_bag_residual_ciphertext()
	await _test_overworld_integration()
	_clear_engine_metas()

# ---------------------------------------------------------------------------
# 1. 导出格式 / 页脚 / 校验和 / 加密字段 / 宝可梦子结构 / 殿堂扇区
# ---------------------------------------------------------------------------
func _test_export_format_encryption() -> void:
	_clean(JSON_PATH)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x2468, "map": "LittlerootTown", "x": 10, "y": 8, "dir": 2})
	ow.call("step_frames", 15)
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", true)
	ow.call("set_var", "VAR_LITTLEROOT_INTRO_STATE", 777)
	ow.call("system_gain_mon", "TORCHIC", 8, {"source": "starter"})
	ow.call("system_gain_mon", "PIKACHU", 12, {"source": "wild"})
	ow.call("system_mark_pokedex_seen", "ZIGZAGOON")
	var vm: Object = ow.get("_vm") as Object
	(vm.get("bag") as Dictionary)["ITEM_POTION"] = 7
	(vm.get("bag") as Dictionary)["ITEM_SUPER_POTION"] = 2
	vm.set("money", 4567)
	vm.set("coins", 321)
	var gs: Dictionary = ow.get("_gs") as Dictionary
	GS.pc_add_mon(gs, {"species": "ZIGZAGOON", "level": 7, "ot_id": 0x220D2468})
	(gs.get("records", {}) as Dictionary)["steps"] = 1234
	ow.call("_vm_special_set_champion_savewarp", vm)
	ow.call("_vm_special_game_clear", vm)
	ow.call("step_frames", 20)
	var sr: Dictionary = ow.call("system_save_game", 1, JSON_PATH)
	_check(bool(sr.get("ok", false)) and int(sr.get("counter", -1)) == 1 and FileAccess.file_exists(JSON_PATH),
		"system_save_game 写入 JSON（counter=1）")
	_check(bool(sr.get("sav_ok", false)) and str(sr.get("sav_path", "")) == "/tmp/hoenn_sav_test.sav"
		and FileAccess.file_exists("/tmp/hoenn_sav_test.sav"),
		"system_save_game 同步导出同名原版 .sav（/tmp/hoenn_sav_test.sav）")
	var sav := FileAccess.get_file_as_bytes("/tmp/hoenn_sav_test.sav")
	_check(sav.size() == 0x20000 and int(sr.get("sav_bytes", 0)) == 0x20000 and bool(sr.get("hof_written", false)),
		"卡带文件大小 128 KiB（0x20000）且写入殿堂扇区")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) as Dictionary
	var sb2: Dictionary = doc.get("SaveBlock2", {}) as Dictionary
	var key := int(sb2.get("encryption_key", 0)) & 0xFFFFFFFF
	_check(key != 0, "JSON 存档 SaveBlock2.encryption_key 非零（0x%08X）" % key)
	var slot_index := 1  # counter=1 → slot 1（第 2 个物理槽）
	var base := slot_index * 14 * 4096
	var footers_ok := true
	var csum_ok := true
	for sid in range(14):
		var fb := base + sid * 4096
		if _u16(sav, fb + 0xFF4) != sid or _u32(sav, fb + 0xFF8) != 0x08012025 or _u32(sav, fb + 0xFFC) != 1:
			footers_ok = false
		var lsize := _logical_size(sid)
		if _u16(sav, fb + 0xFF6) != _calc_csum(sav, fb, lsize):
			csum_ok = false
	# 另一槽（counter 0 槽）应为空
	var other_base := 0
	var other_empty := true
	for sid in range(14):
		var ob := other_base + sid * 4096
		if _u32(sav, ob + 0xFF8) != 0:
			other_empty = false
	_check(footers_ok, "主槽 14 扇区页脚：id=0..13 / signature=0x08012025 / counter=1")
	_check(csum_ok, "主槽 14 扇区 checksum 与 CalculateChecksum(逻辑尺寸) 一致（含末扇区截短尺寸 3848 / 2000）")
	_check(other_empty, "未使用物理槽保持全 0（无签名）")
	_check(_u32(sav, base + 0xAC) == key and _u32(sav, base + 0x1F4) == key,
		"SaveBlock2 0xAC=encryptionKey、0x1F4=berryPowder(0^key) 以 XOR 密文落盘")
	_check(_u32(sav, _phys(slot_index, 1, 0x490)) == (4567 ^ key)
		and _u16(sav, _phys(slot_index, 1, 0x494)) == (321 ^ (key & 0xFFFF)),
		"SaveBlock1 money / coins 以 key XOR 加密存储")
	# 背包：找到 POTION 槽位
	var potion_id := SB.resolve_item_id("ITEM_POTION")
	var super_id := SB.resolve_item_id("ITEM_SUPER_POTION")
	var bag_plain_total := 0
	var bag_enc_ok := false
	for si in range(30):
		var iid := _u16(sav, _phys(slot_index, 1, 0x560 + si * 4))
		if iid == potion_id:
			var q := _u16(sav, _phys(slot_index, 1, 0x560 + si * 4 + 2))
			if q == (7 ^ (key & 0xFFFF)):
				bag_enc_ok = true
			if q == 7:
				bag_plain_total += 1
	_check(bag_enc_ok and bag_plain_total <= 1, "背包道具数量 XOR key 低 16 位加密（ITEM_POTION=7）")
	var stats_map: Dictionary = (SB._data()["game_stats"] as Dictionary)
	var steps_idx := int(stats_map.get("GAME_STAT_STEPS", -1))
	_check(steps_idx >= 0 and _u32(sav, _phys(slot_index, 1, 0x159C + steps_idx * 4)) == (1234 ^ key),
		"gameStats[GAME_STAT_STEPS] 以 key XOR 加密（1234）")
	# 宝可梦：队伍第 1 只（TORCHIC）secure 子结构
	var mon_off := _phys(slot_index, 1, 0x238)
	var pid := _u32(sav, mon_off)
	var otid := _u32(sav, mon_off + 4)
	var stored_csum := _u16(sav, mon_off + 28)
	var xk := pid ^ otid
	var order: Array = SB.SUBSTRUCT_ORDER[pid % 24] as Array
	var chunks: Array = []
	for t in range(4):
		var pslot := int(order[t])
		var chunk: Array = []
		for wi in range(3):
			var wo := mon_off + 32 + pslot * 12 + wi * 4
			chunk.append(_u32(sav, wo) ^ xk)
		chunks.append(chunk)
	var sum16 := 0
	for ch in chunks:
		for w in (ch as Array):
			sum16 = (sum16 + (int(w) & 0xFFFF) + ((int(w) >> 16) & 0xFFFF)) & 0xFFFF
	var growth0: int = int((chunks[0] as Array)[0])
	var species_id := growth0 & 0xFFFF
	_check(species_id == 280 and sum16 == stored_csum,
		"BoxPokemon secure 48B 按 personality%%24 排列并以 personality^otId XOR；子结构校验和一致（species=%d TORCHIC）" % species_id)
	# 未加密头部：昵称/语言/OT 名
	_check(int(sav[mon_off + 18]) == 2, "BoxPokemon language=LANGUAGE_ENGLISH(2) 明文")
	# 殿堂扇区 28/29
	var fb28 := 28 * 4096
	var fb29 := 29 * 4096
	var hof_csum28 := _calc_csum(sav, fb28, 3968)
	var hof_csum29 := _calc_csum(sav, fb29, 3968)
	_check(_u32(sav, fb28 + 0xFF8) == 0x08012025 and _u32(sav, fb29 + 0xFF8) == 0x08012025
		and _u16(sav, fb28 + 0xFF4) == hof_csum28 and _u16(sav, fb29 + 0xFF4) == hof_csum29
		and _u16(sav, fb28 + 0xFF6) == 0 and _u16(sav, fb29 + 0xFF6) == 0
		and _u32(sav, fb28 + 0xFFC) == 0 and _u32(sav, fb29 + 0xFFC) == 0,
		"殿堂扇区 28/29：id=CalculateChecksum(data,3968)、checksum=0、signature、counter=0")
	var hof_species := _u16(sav, fb28 + 8) & 0x1FF
	var hof_lv := (_u16(sav, fb28 + 8) >> 9) & 0x7F
	_check(hof_species == 280 and hof_lv == 8, "殿堂第 1 队第 1 只：species=280(TORCHIC) Lv=8（tid/personality/昵称 20B 记录）")
	# 导出 API 结果
	ow.queue_free()
	await process_frame

func _test_key_rotation_and_import() -> void:
	var rdoc := GS.read_save(JSON_PATH)
	_check(bool(rdoc.get("ok", false)), "读取存档文档供导出/导入验证")
	var doc: Dictionary = rdoc["data"] as Dictionary
	var old_key := int(((doc.get("SaveBlock2", {}) as Dictionary).get("encryption_key", 0))) & 0xFFFFFFFF
	var new_key := (old_key ^ 0xDEADBEEF) & 0xFFFFFFFF
	var ex_old := SB.export_sav(doc, {"counter": 3})
	var ex_new := SB.export_sav(doc, {"counter": 3, "encryption_key": new_key})
	_check(bool(ex_old.get("ok", false)) and bool(ex_new.get("ok", false))
		and int(ex_old.get("size", 0)) == 0x20000 and int(ex_new.get("size", 0)) == 0x20000
		and int(ex_old.get("slot", 0)) == 2 and int(ex_new.get("slot", 0)) == 2,
		"export_sav(counter=3) 写入物理槽 2（1 基）且尺寸 128 KiB")
	var a := ex_old["bytes"] as PackedByteArray
	var b := ex_new["bytes"] as PackedByteArray
	# 轮换密钥等价于对密文字段 XOR old^new（ApplyNewEncryptionKeyToAllEncryptedData）
	var slot3 := 3 % 2
	var idx := slot3 * 14 * 4096 + 0xAC
	_check(_u32(b, idx) == new_key and _u32(a, idx) == old_key,
		"SaveBlock2.encryptionKey 随轮换写入新密钥（0x%08X→0x%08X）" % [old_key, new_key])
	var money_off := _phys(1, 1, 0x490)
	var delta := old_key ^ new_key
	_check((_u32(b, money_off) ^ _u32(a, money_off)) == delta
		and (_u16(b, _phys(1, 1, 0x494)) ^ _u16(a, _phys(1, 1, 0x494))) == (delta & 0xFFFF),
		"密钥轮换后 money/coins 密文按旧^新差分变化（重加密等价于 XOR oldKey^newKey）")
	# 未加密区域（姓名/昵称）不变
	var name_diff := false
	for i in range(8):
		if a[2 * 14 * 4096 + i] != b[2 * 14 * 4096 + i]:
			name_diff = true
	_check(not name_diff, "未加密字段（playerName）在密钥轮换后不变")
	# 导入（用原密钥导出 counter=1 的卡带文件）
	var ex1 := SB.export_sav(doc, {"counter": 1})
	var imp := SB.import_sav(ex1["bytes"] as PackedByteArray)
	_check(bool(imp.get("ok", false)) and int(imp.get("counter", 0)) == 1
		and int(imp.get("encryption_key", 0)) == old_key,
		"import_sav：校验通过、counter=1、还原 encryptionKey")
	_check(str(imp.get("player_name", "")) == "MAY" and str(imp.get("player_gender", "")) == "FEMALE"
		and int(imp.get("player_trainer_id", 0)) == int(doc.get("player_trainer_id", -1))
		and str(imp.get("map", "")) == "LittlerootTown" and int(imp.get("x", -1)) == 10
		and int(imp.get("y", -1)) == 8,
		"导入还原：MAY/FEMALE/完整训练家 ID/LittlerootTown (10,8)")
	_check(int(imp.get("money", -1)) == 4567 and int(imp.get("coins", -1)) == 321
		and int(imp.get("party_count", -1)) == 2 and int(imp.get("pc_count", -1)) == 1
		and int(imp.get("hof_teams", -1)) == 1,
		"导入还原：¥4567 / 游戏币 321 / 队伍 2 只 / PC 1 只 / 殿堂 1 队")
	var idoc: Dictionary = imp["data"] as Dictionary
	var isb1: Dictionary = idoc.get("SaveBlock1", {}) as Dictionary
	var iflags: Dictionary = isb1.get("flags", {}) as Dictionary
	var ivars: Dictionary = isb1.get("vars", {}) as Dictionary
	var ibag: Dictionary = isb1.get("bag", {}) as Dictionary
	var iparty: Array = isb1.get("party", []) as Array
	var ipdx: Dictionary = ((idoc.get("SaveBlock2", {}) as Dictionary).get("pokedex", {})) as Dictionary
	_check(bool(iflags.get("FLAG_SYS_POKEDEX_GET", false)) and bool(iflags.get("FLAG_SYS_NATIONAL_DEX", false))
		and bool(iflags.get("FLAG_SYS_GAME_CLEAR", false)) and int(ivars.get("VAR_LITTLEROOT_INTRO_STATE", 0)) == 777,
		"导入还原旗标（图鉴/全国图鉴/通关）与变量 VAR_LITTLEROOT_INTRO_STATE=777")
	_check(int(ibag.get("ITEM_POTION", 0)) == 7 and int(ibag.get("ITEM_SUPER_POTION", 0)) == 2,
		"导入还原背包 ITEM_POTION=7 / ITEM_SUPER_POTION=2")
	_check(iparty.size() == 2 and str((iparty[0] as Dictionary).get("species", "")) == "TORCHIC"
		and int((iparty[0] as Dictionary).get("level", 0)) == 8
		and str((iparty[1] as Dictionary).get("species", "")) == "PIKACHU",
		"导入还原队伍 TORCHIC Lv8 + PIKACHU Lv12（子结构解密/等级由经验还原）")
	_check((ipdx.get("seen", {}) as Dictionary).has("ZIGZAGOON")
		and (ipdx.get("owned", {}) as Dictionary).has("TORCHIC")
		and bool(((((idoc.get("SaveBlock2", {}) as Dictionary).get("special_save_warp_flags", {})) as Dictionary).get("champion_savewarp", false))),
		"导入还原图鉴 seen/owned 与 champion_savewarp")
	var ipc: Dictionary = idoc.get("PokemonStorage", {}) as Dictionary
	var pc_species := ""
	for bx in (ipc.get("boxes", []) as Array):
		for sl in ((bx as Dictionary).get("slots", []) as Array):
			if sl is Dictionary and str((sl as Dictionary).get("species", "")) != "":
				pc_species = str((sl as Dictionary).get("species", ""))
	_check(pc_species == "ZIGZAGOON" and GS.pc_count(((idoc.get("SaveBlock1", {}) as Dictionary).get("systems", {}) as Dictionary)) >= 0,
		"导入还原 PC 箱内宝可梦 ZIGZAGOON")
	var ihof: Dictionary = idoc.get("HallOfFame", {}) as Dictionary
	var iteams: Array = ihof.get("teams", []) as Array
	_check(iteams.size() == 1 and str(((iteams[0] as Array)[0] as Dictionary).get("species", "")) == "TORCHIC",
		"导入还原 HallOfFame.teams 第 1 队（TORCHIC）")
	# berryPowder 与多队殿堂往返
	var doc_p: Dictionary = doc.duplicate(true)
	doc_p["berry_powder"] = 4321
	var t1: Array = (((doc.get("HallOfFame", {}) as Dictionary).get("teams", []) as Array)[0]) as Array
	var t2: Array = t1.duplicate(true)
	if t2.size() > 0:
		(t2[0] as Dictionary)["species"] = "MUDKIP"
		(t2[0] as Dictionary)["level"] = 9
	(doc_p["HallOfFame"] as Dictionary)["teams"] = [t1, t2]
	var imp_extra := SB.import_sav((SB.export_sav(doc_p, {"counter": 1})["bytes"]) as PackedByteArray)
	var extra_doc: Dictionary = imp_extra["data"] as Dictionary
	var extra_teams: Array = ((extra_doc.get("HallOfFame", {}) as Dictionary).get("teams", [])) as Array
	_check(bool(imp_extra.get("ok", false)) and int(imp_extra.get("hof_teams", 0)) == 2
		and int(extra_doc.get("berry_powder", 0)) == 4321
		and extra_teams.size() == 2
		and str(((extra_teams[1] as Array)[0] as Dictionary).get("species", "")) == "MUDKIP"
		and int(((extra_teams[1] as Array)[0] as Dictionary).get("level", 0)) == 9,
		"berryPowderAmount XOR 往返（4321）与殿堂 2 队（第 2 队 MUDKIP Lv9）扇区解编码")
	# 导入文档继续走项目 normalize_state + 写回 JSON 往返
	var gs_norm: Dictionary = GS.normalize_state((idoc.get("SaveBlock1", {}) as Dictionary).get("systems", {}))
	_check(int((gs_norm.get("records", {}) as Dictionary).get("steps", 0)) == 1234
		and (gs_norm.get("records", {}) as Dictionary).has("contests_won")
		and (gs_norm.get("frontier", {}) as Dictionary).has("symbols"),
		"导入文档 systems 经 normalize_state 补齐默认键且保留 records.steps=1234")

func _test_dual_slot_fallback() -> void:
	var doc_a: Dictionary = (GS.read_save(JSON_PATH)["data"] as Dictionary).duplicate(true)
	var doc_b: Dictionary = doc_a.duplicate(true)
	(doc_b["SaveBlock2"] as Dictionary)["player_name"] = "BRENDAN"
	(doc_b["SaveBlock1"] as Dictionary)["money"] = 9999
	(doc_b["SaveBlock2"] as Dictionary)["encryption_key"] = 0x1234ABCD
	# counter=2 主槽（slot 0），backup=counter1 写另一槽（slot 1）
	var ex := SB.export_sav(doc_b, {"counter": 2, "backup": doc_a})
	var bytes := ex["bytes"] as PackedByteArray
	_check(bool(ex.get("ok", false)) and int(ex.get("slot", 0)) == 1 and int(ex.get("backup_slot", 0)) == 2,
		"双槽写入：counter=2 → 物理槽 1，备份 counter=1 → 物理槽 2")
	var imp := SB.import_sav(bytes)
	_check(bool(imp.get("ok", false)) and int(imp.get("counter", 0)) == 2
		and str(imp.get("player_name", "")) == "BRENDAN" and int(imp.get("money", -1)) == 9999,
		"import_sav 取 counter 较大的主槽（BRENDAN / ¥9999 / counter=2）")
	# 破坏主槽扇区 3 的校验和（仅翻转数据字节 → checksum 不匹配）
	var bad := bytes.duplicate()
	var corrupt_off := 0 * 14 * 4096 + 3 * 4096 + 5
	bad[corrupt_off] = (bad[corrupt_off] ^ 0x55) & 0xFF
	var imp2 := SB.import_sav(bad)
	_check(bool(imp2.get("ok", false)) and int(imp2.get("counter", 0)) == 1
		and str(imp2.get("player_name", "")) == "MAY" and int(imp2.get("money", -1)) == 4567
		and str(((imp2.get("slots", []) as Array)[0] as Dictionary).get("status", "")) == "invalid",
		"主槽单扇区校验失败 → 整槽无效，自动回退备份槽（MAY / ¥4567 / counter=1）")
	# 两槽都坏 → corrupt
	var bad2 := bad.duplicate()
	var corrupt_off2 := 1 * 14 * 4096 + 7 * 4096 + 10
	bad2[corrupt_off2] = (bad2[corrupt_off2] ^ 0x33) & 0xFF
	var imp3 := SB.import_sav(bad2)
	_check(not bool(imp3.get("ok", true)) and str(imp3.get("error", "")) == "corrupt",
		"双槽均损坏 → 导入失败 error=corrupt")
	var zero := PackedByteArray()
	zero.resize(0x20000)
	var imp4 := SB.import_sav(zero)
	_check(not bool(imp4.get("ok", true)) and str(imp4.get("error", "")) == "empty",
		"全 0 卡带 → error=empty")
	var imp5 := SB.import_sav(PackedByteArray([1, 2, 3]))
	_check(not bool(imp5.get("ok", true)) and str(imp5.get("error", "")) == "bad_size",
		"长度非 128 KiB → error=bad_size")
	_check(ex["bytes"] is PackedByteArray and bytes.size() == 0x20000, "export_sav 返回 PackedByteArray 128 KiB")

# ---------------------------------------------------------------------------
# 3.5 扩展字段建模往返（树果地 / 培育屋 / PC 道具 / 宝方块 / 装饰 / 开拓区 / 选项等）
# ---------------------------------------------------------------------------
func _test_unmodeled_fields() -> void:
	_clean(JSON_PATH)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x2468, "map": "LittlerootTown", "x": 10, "y": 8, "dir": 2})
	ow.call("step_frames", 15)
	ow.set("player_name", "BRENDAN")
	var vm: Object = ow.get("_vm") as Object
	var gs: Dictionary = ow.get("_gs") as Dictionary
	GS.clock_set(gs, 14, 35, 2)
	(gs["clock"] as Dictionary)["acc"] = 42.0
	var dc: Dictionary = gs["daycare"] as Dictionary
	dc["mons"] = [
		{"species": "PIKACHU", "level": 20, "personality": 0x12345678, "ot_id": 0x220D2468,
			"item": "ITEM_LIGHT_BALL", "friendship": 70, "moves": ["MOVE_THUNDERBOLT"],
			"evs": {}, "ivs": {}, "nickname": "SPARKY", "ot_name": "BRENDAN"},
		{"species": "DITTO", "level": 18, "personality": 0x87654321, "ot_id": 0x220D2468,
			"item": "ITEM_NONE", "friendship": 70, "moves": [], "evs": {}, "ivs": {}},
	]
	dc["steps"] = 123
	dc["egg_ready"] = true
	dc["egg_species"] = "PICHU"
	(gs["berries"] as Dictionary)["plots"] = {
		"BERRY_TREE_ROUTE_102_ORAN": {"berry": "ORAN_BERRY", "stage": 3, "minutes_left": 77,
			"watered": [true, true, false, false], "yield": 0, "planted_at": 100},
		"BERRY_TREE_ROUTE_102_PECHA": {"berry": "PECHA_BERRY", "stage": 5, "minutes_left": 0,
			"watered": [true, true, true, true], "yield": 3, "planted_at": 100},
	}
	gs["pokeblocks"] = [
		{"color": 2, "color_key": "BLUE", "color_name": "Blue", "spicy": 10, "dry": 20,
			"sweet": 5, "bitter": 0, "sour": 0, "feel": 30, "level": 20, "berries": ["CHESTO_BERRY"]},
		{"color": 14, "color_key": "GOLD", "color_name": "Gold", "spicy": 51, "dry": 60,
			"sweet": 0, "bitter": 0, "sour": 0, "feel": 12, "level": 60, "berries": []},
	]
	(gs["secret_base"] as Dictionary)["owner"] = "BRENDAN"
	(gs["secret_base"] as Dictionary)["decorations"] = ["DECOR_ATTRACT_MAT", "DECOR_AZURILL_DOLL"]
	(gs["frontier"] as Dictionary)["bp"] = 456
	(gs["frontier"] as Dictionary)["streaks"] = {"tower": 57, "arena": 3, "factory": 12}
	var recs: Dictionary = gs["records"] as Dictionary
	recs["steps"] = 555
	recs["trades"] = 4
	recs["pokeblocks_made"] = 9
	recs["caught_total"] = 8
	recs["contests_won"] = 2
	recs["game_clear_count"] = 2
	recs["link_wins"] = 12
	recs["link_losses"] = 5
	recs["link_battles"] = 20
	recs["berries_planted"] = 6
	recs["hatched_eggs"] = 3
	recs["evolved_pokemon"] = 4
	recs["contests_entered"] = 7
	recs["ribbons_received"] = 8
	(vm.get("pc_items") as Dictionary)["ITEM_RARE_CANDY"] = 4
	(vm.get("pc_items") as Dictionary)["ITEM_MASTER_BALL"] = 1
	(vm.get("decorations") as Dictionary)["DECOR:63"] = "DECOR_ATTRACT_MAT"
	(vm.get("decorations") as Dictionary)["DECOR:95"] = "DECOR_AZURILL_DOLL"
	(vm.get("decorations") as Dictionary)["DECOR:23"] = "DECOR_BIG_PLANT"
	vm.set("money", 5555)
	var sr: Dictionary = ow.call("system_save_game", 1, JSON_PATH)
	_check(bool(sr.get("ok", false)) and bool(sr.get("sav_ok", false)),
		"扩展字段存档：JSON 与伴随 .sav 生成")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) as Dictionary
	var sb1_saved: Dictionary = doc["SaveBlock1"] as Dictionary
	_check((sb1_saved.get("pc_items", {}) as Dictionary).size() == 2
		and (sb1_saved.get("decorations", {}) as Dictionary).size() == 3,
		"SaveBlock1 JSON 携带 pc_items（2 种）与 decorations（3 件）")
	# 在 JSON 中补充原版独有/可选字段再导出
	(doc["SaveBlock2"] as Dictionary)["options"] = {
		"text_speed": 2, "window_frame": 4, "sound": 1, "battle_style": 1,
		"battle_scene_off": 1, "map_zoom": 1, "button_mode": 2,
	}
	sb1_saved["registered_item"] = "ITEM_MACH_BIKE"
	sb1_saved["link_battle_records"] = [{"name": "MAY", "trainer_id": 0x4444, "wins": 12, "losses": 5, "draws": 3}]
	sb1_saved["roamer"] = {
		"ivs": 0x11223344, "personality": 0x55667788, "species": "LATIOS", "hp": 150,
		"level": 40, "status": 0, "cool": 10, "beauty": 20, "cute": 30, "smart": 40,
		"tough": 50, "active": true,
	}
	sb1_saved["trainer_name_records"] = [{"trainer_id": 0x5555, "name": "WALLY"}]
	sb1_saved["trainer_hill_times"] = [123, 456, 789, 1011]
	sb1_saved["trainer_hill"] = {"timer": 321, "best_time": 654, "unk": 7, "unused": 9, "flags": 0x1234}
	sb1_saved["gift_ribbons"] = [1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1]
	# 其余 SaveBlock1 区段：mapView / 背包完整槽位 / 全量 gameStats / TV / 新闻 / 大爆发 / GabbyAndTy /
	# EasyChat / 邮件 / 趋势 / 竞赛冠军 / 外部事件 / 谜之果 / 神秘礼物 / RAM 脚本 / 混合礼物 / 注册文本 / Walda
	var mv_fix: Array = []
	for mvi in range(256):
		mv_fix.append((mvi * 7 + 3) & 0xFFFF)
	sb1_saved["map_view"] = mv_fix
	sb1_saved["berry_blender_records"] = [100, 200, 300]
	sb1_saved["unused_9c2"] = _pattern_b64(6, 5)
	var trm_fix: Array = []
	for tri in range(100):
		trm_fix.append((tri * 3 + 1) & 0xFF)
	sb1_saved["trainer_rematch_step_counter"] = 4321
	sb1_saved["trainer_rematches"] = trm_fix
	sb1_saved["padding_a2e"] = _pattern_b64(2, 9)
	var tvs_fix: Array = []
	for tvi in range(25):
		tvs_fix.append({})
	tvs_fix[5] = {"kind": 0x1A, "active": 0, "data": _pattern_b64(34, 33)}
	sb1_saved["tv_shows"] = tvs_fix
	var pns_fix: Array = []
	for pni in range(16):
		pns_fix.append({})
	pns_fix[2] = {"kind": 3, "state": 4, "day_countdown": 567}
	sb1_saved["poke_news"] = pns_fix
	sb1_saved["outbreak"] = {
		"pokemon_species": 25, "location_map_num": 18, "location_map_group": 1,
		"pokemon_level": 35, "unused1": 0x11, "unused2": 0x2233,
		"pokemon_moves": [84, 85, 98, 231], "unused3": 0x44,
		"pokemon_probability": 60, "days_left": 7,
	}
	sb1_saved["gabby_and_ty"] = {
		"mon1": 101, "mon2": 102, "last_move": 103, "quote": 104,
		"map_num": 5, "battle_num": 6,
		"battle_took_more_than_one_turn": 1, "player_lost_a_mon": 0,
		"player_used_healing_item": 1, "player_threw_a_ball": 0, "on_air": 1, "val_a_5": 5,
		"battle_took_more_than_one_turn2": 0, "player_lost_a_mon2": 1,
		"player_used_healing_item2": 0, "player_threw_a_ball2": 1, "val_b_4": 0xA,
	}
	sb1_saved["easy_chat_profile"] = [1, 2, 3, 4, 5, 6]
	sb1_saved["easy_chat_battle_start"] = [11, 12, 13, 14, 15, 16]
	sb1_saved["easy_chat_battle_won"] = [21, 22, 23, 24, 25, 26]
	sb1_saved["easy_chat_battle_lost"] = [31, 32, 33, 34, 35, 36]
	var mail_fix: Array = []
	for mli in range(16):
		mail_fix.append({})
	mail_fix[1] = {
		"words": [10, 20, 30, 40, 50, 60, 70, 80, 90], "player_name": "MAY",
		"trainer_id": 0x12345678, "species": int(SB._data()["species_ids"]["PIKACHU"]),
		"item_id": SB.resolve_item_id("ITEM_POTION"),
	}
	sb1_saved["mail"] = mail_fix
	sb1_saved["unlocked_trendy_sayings"] = [1, 0, 1, 0, 1]
	sb1_saved["padding_2e25"] = _pattern_b64(3, 21)
	sb1_saved["old_man"] = {"id": 7, "raw": _pattern_b64(0x3F, 23)}
	var dft_fix: Array = []
	for dfi in range(5):
		dft_fix.append({})
	dft_fix[1] = {"trendiness": 55, "max_trendiness": 77, "gaining_trendiness": 1,
		"unused_bit": 0, "rand": 1234, "words": [11, 22]}
	sb1_saved["dewford_trends"] = dft_fix
	var cws_fix: Array = []
	for cwi in range(13):
		cws_fix.append({})
	cws_fix[0] = {"personality": 0x0A0B0C0D, "trainer_id": 0x11121314,
		"species": int(SB._data()["species_ids"]["PIKACHU"]), "contest_category": 2,
		"mon_name": "SPARKY", "trainer_name": "MAY", "contest_rank": 3, "padding": 5}
	sb1_saved["contest_winners"] = cws_fix
	sb1_saved["external_event_data"] = {
		"unknown1": [1, 2, 3, 4, 5, 6, 7], "unknown2": 0xAB,
		"current_poke_coupons": 0x123456, "got_gold_poke_coupon_title_reward": 1,
		"got_silver_poke_coupon_title_reward": 0, "got_bronze_poke_coupon_title_reward": 1,
		"received_aget_to_celebi": 1, "unknown3": 0x9,
		"total_earned_poke_coupons": 0x654321, "unknown4": [9, 8, 7, 6, 5],
	}
	sb1_saved["external_event_flags"] = {
		"used_box_rs": 1, "box_rs_eggs_unlocked": 2, "byte0_padding": 0xA8,
		"unknown_flags": [2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 1, 3, 5, 7, 9, 11, 13, 15, 17, 19],
	}
	sb1_saved["enigma_berry"] = {
		"berry_name": "ENIGMA", "firmness": 4, "size": 123, "max_yield": 6, "min_yield": 2,
		"description1": 0x11223344, "description2": 0x55667788, "stage_duration": 24,
		"spicy": 10, "dry": 20, "sweet": 30, "bitter": 40, "sour": 50, "smoothness": 60,
		"padding": 0x77, "item_effect": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18],
		"hold_effect": 5, "hold_effect_param": 6, "checksum": 0xDEADBEEF,
	}
	var mg_body: Array = []
	for mgbi in range(10):
		mg_body.append(("LINE%d" % mgbi) if mgbi < 2 else "")
	var card_body: Array = []
	for mcbi in range(4):
		card_body.append(("CARD LINE %d" % mcbi) if mcbi < 2 else "")
	var stamps_fix: Array = []
	for msi in range(2):
		var srow: Array = []
		for msj in range(7):
			srow.append(msi * 10 + msj + 1)
		stamps_fix.append(srow)
	var tids_fix: Array = []
	for mti in range(2):
		var trow: Array = []
		for mtj in range(5):
			trow.append(0x10000000 + mti * 100 + mtj)
		tids_fix.append(trow)
	sb1_saved["mystery_gift"] = {
		"news_crc": 0x01020304,
		"news": {"id": 77, "send_type": 1, "bg_type": 2, "title_text": "MYSTERY NEWS",
			"body_text": mg_body},
		"card_crc": 0x05060708,
		"card": {"flag_id": 99, "icon_species": 25, "id_number": 0x090A0B0C,
			"type": 2, "bg_type": 5, "send_type": 1, "max_stamps": 4,
			"title_text": "CARD TITLE", "subtitle_text": "SUBTITLE",
			"body_text": card_body, "footer_line1_text": "FOOT1",
			"footer_line2_text": "FOOT2", "padding": 0x33},
		"card_metadata_crc": 0x0D0E0F10,
		"card_metadata": {"battles_won": 12, "battles_lost": 3, "num_trades": 4,
			"icon_species": 25, "stamp_data": stamps_fix},
		"questionnaire_words": [501, 502, 503, 504],
		"news_metadata": {"news_type": 2, "sent_reward_counter": 5,
			"reward_counter": 3, "berry": 17, "padding": 0x1234},
		"trainer_ids": tids_fix,
	}
	sb1_saved["unused_3598"] = _pattern_b64(0x180, 41)
	sb1_saved["ram_script"] = {"checksum": 0xCAFEBABE, "magic": 1, "map_group": 2,
		"map_num": 3, "local_id": 4, "script": _pattern_b64(995, 43), "padding": 0x55}
	sb1_saved["record_mixing_gift"] = {"checksum": 0x13572468, "unk0": 1, "quantity": 2,
		"item_id": SB.resolve_item_id("ITEM_POTION"), "filler4": _pattern_b64(8, 47)}
	sb1_saved["lilycove_lady"] = {"id": 3, "raw": _pattern_b64(0x3F, 51)}
	var rts_fix: Array = []
	for rti in range(10):
		rts_fix.append({})
	rts_fix[0] = {"text": "HELLO"}
	rts_fix[3] = {"text": "WORLD"}
	sb1_saved["registered_texts"] = rts_fix
	sb1_saved["unused_3d5a"] = _pattern_b64(10, 55)
	sb1_saved["walda_phrase"] = {"colors": [1, 2], "text": "WALDA", "icon_id": 9,
		"pattern_id": 8, "pattern_unlocked": 1, "padding": 0x5A}
	var bag_slots_fix: Dictionary = {}
	var pocket_caps := {"items": 30, "key": 30, "balls": 16, "tmhm": 64, "berries": 46}
	for pkey in pocket_caps.keys():
		var arrp: Array = []
		for bsi in range(int(pocket_caps[pkey])):
			arrp.append({"item_id": 0, "quantity": 0})
		bag_slots_fix[pkey] = arrp
	(bag_slots_fix["items"] as Array)[0] = {"item_id": SB.resolve_item_id("ITEM_POTION"), "quantity": 7}
	(bag_slots_fix["items"] as Array)[1] = {"item_id": 0, "quantity": 0x24A4}
	(bag_slots_fix["items"] as Array)[2] = {"item_id": 0, "quantity": 0x1234}
	(bag_slots_fix["key"] as Array)[2] = {"item_id": SB.resolve_item_id("ITEM_MACH_BIKE"), "quantity": 1}
	(bag_slots_fix["balls"] as Array)[0] = {"item_id": 0, "quantity": 0x5555}
	sb1_saved["bag_slots"] = bag_slots_fix
	var gsa_fix: Array = []
	for gsi in range(64):
		gsa_fix.append(0)
	gsa_fix[0] = 2
	gsa_fix[1] = 987
	gsa_fix[50] = 0x10203040
	sb1_saved["game_stats_all"] = gsa_fix
	(doc["SaveBlock2"] as Dictionary)["gcn_link_flags"] = 0x0C0C0001
	# 对象事件（16 槽）与对象事件模板（64 槽）逐字段构造 + 原版正常存档 specialSaveWarpFlags=0
	var oe_src: Array = []
	for oei in range(16):
		oe_src.append({})
	oe_src[0] = {
		"active": true, "held_movement_finished": true, "is_player": true, "has_shadow": true,
		"tracked_by_camera": true, "flags_padding": 5,
		"sprite_id": 0, "graphics_id": 0, "movement_type": 11, "trainer_type": 0,
		"local_id": 255, "map_num": 9, "map_group": 0,
		"current_elevation": 3, "previous_elevation": 3,
		"initial_x": 17, "initial_y": 15, "current_x": 17, "current_y": 15,
		"previous_x": 16, "previous_y": 14, "facing_direction": 4, "movement_direction": 3,
		"range_x": 2, "range_y": 1,
		"field_effect_sprite_id": 33, "warp_arrow_sprite_id": 34, "movement_action_id": 35,
		"trainer_range_berry_tree_id": 36, "current_metatile_behavior": 37,
		"previous_metatile_behavior": 38, "previous_movement_direction": 39,
		"direction_sequence_index": 40, "player_copyable_movement": 41, "padding": 7,
	}
	oe_src[1] = {
		"active": true, "graphics_id": 6, "movement_type": 2, "local_id": 1,
		"map_num": 9, "map_group": 0, "current_elevation": 3, "previous_elevation": 3,
		"initial_x": -2, "initial_y": 17, "current_x": 23, "current_y": 16,
		"previous_x": 23, "previous_y": 16, "facing_direction": 2, "movement_direction": 4,
		"range_x": 1, "range_y": 1, "field_effect_sprite_id": 255, "padding": 0,
	}
	var oet_src: Array = []
	for oeti in range(64):
		oet_src.append({})
	oet_src[0] = {
		"local_id": 1, "graphics_id": 6, "kind": 0, "x": 16, "y": 10, "elevation": 3,
		"movement_type": 2, "movement_range_x": 1, "movement_range_y": 2,
		"trainer_type": 0, "trainer_range_berry_tree_id": 0,
		"script": 0x0820564C, "flag_id": 0, "padding1": 0, "padding2": 0, "padding3": 0,
	}
	oet_src[8] = {"script": 0x00100007}
	oet_src[63] = {
		"local_id": 7, "graphics_id": 64, "kind": 0, "x": -1, "y": 20, "elevation": 5,
		"movement_type": 10, "movement_range_x": 15, "movement_range_y": 3,
		"padding2": 0xAB, "trainer_type": 0x1234, "trainer_range_berry_tree_id": 0x5678,
		"script": 0x08208871, "flag_id": 0x0666, "padding1": 0x5A, "padding3": 0xBEEF,
	}
	sb1_saved["object_events"] = oe_src
	sb1_saved["object_event_templates"] = oet_src
	# 扇区 30 Trainer Hill Challenge：2 层挑战（第 1 层含 2 名训练家，第 1 名带 1 只 BattleTowerPokemon 与平台地图）
	var meta_pattern: Array = []
	for mi in range(256):
		meta_pattern.append((mi * 3 + 1) & 0xFF)
	doc["TrainerHillChallenge"] = {
		"num_trainers": 3, "unused1": 5, "num_floors": 2, "padding": 0x5A,
		"floors": [
			{
				"trainer_num1": 11, "trainer_num2": 12, "padding": 0x1234,
				"trainers": [
					{
						"name": "ARIEL", "facility_class": 34, "unused": 0,
						"speech_before": [1, 2, 3, 4, 5, 6],
						"speech_win": [7, 0, 0, 0, 0, 0],
						"speech_lose": [8, 0, 0, 0, 0, 0],
						"speech_after": [9, 0, 0, 0, 0, 0],
						"mons": [{
							"species": "PIKACHU", "held_item": "ITEM_LIGHT_BALL",
							"moves": ["MOVE_THUNDERBOLT", "MOVE_QUICK_ATTACK", "", ""],
							"level": 50, "pp_bonuses": 3,
							"evs": {"hp": 4, "attack": 252, "defense": 0, "speed": 252, "sp_attack": 0, "sp_defense": 0},
							"ot_id": 0x10000000,
							"ivs": {"hp": 31, "attack": 30, "defense": 29, "speed": 28, "sp_attack": 27, "sp_defense": 26},
							"iv_gap": 0, "ability_num": 1, "personality": 0x12345678,
							"nickname": "SPARKY", "friendship": 70,
						}],
					},
					{"name": "BRIAN", "facility_class": 35, "unused": 1, "speech_before": [10, 0, 0, 0, 0, 0],
						"mons": [{"species": "GEODUDE", "held_item": "ITEM_NONE", "level": 50,
							"evs": {"attack": 252}, "ivs": {"hp": 20}, "personality": 2, "nickname": "ROCK", "friendship": 70}]},
				],
				"map": {
					"metatile_data": meta_pattern,
					"collision_data": [0x0102, 0x0304, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18],
					"trainer_coords": [0x21, 0x32],
					"trainer_directions": 0x12, "trainer_ranges": 0x34,
				},
			},
			{"trainer_num1": 13, "trainer_num2": 0, "trainers": [{"name": "CARA", "facility_class": 36}],
				"map": {"metatile_data": meta_pattern.slice(0, 16), "collision_data": [1, 2],
					"trainer_coords": [0x44, 0], "trainer_directions": 0x56, "trainer_ranges": 0x78}},
		],
	}
	# 扇区 31 Recorded Battle：队伍 1 只 + 4 玩家信息 + 录制对战动作流（4×664B）
	var br_bytes := PackedByteArray()
	br_bytes.resize(664)
	for bri in range(664):
		br_bytes[bri] = (bri * 13 + 7) & 0xFF
	var br_b64 := Marshalls.raw_to_base64(br_bytes)
	doc["RecordedBattle"] = {
		"player_party": [{
			"species": "PIKACHU", "level": 25, "personality": 0x12345678, "ot_id": 0x10000000,
			"ot_name": "BRENDAN", "nickname": "SPARKY", "item": "ITEM_LIGHT_BALL",
			"moves": ["MOVE_THUNDERBOLT", "MOVE_QUICK_ATTACK"], "friendship": 70,
			"evs": {"speed": 252, "sp_attack": 252}, "ivs": {"hp": 31, "speed": 31},
			"status": 0x0000000F, "mail": 2, "hp": 40, "max_hp": 50, "attack": 12,
			"defense": 13, "speed": 14, "sp_attack": 15, "sp_defense": 16,
		}],
		"opponent_party": [],
		"players_name": ["BRENDAN", "MAY", "", ""],
		"players_gender": [0, 1, 0, 0],
		"players_trainer_id": [0x11111111, 0x22222222, 0, 0],
		"players_language": [2, 2, 0, 0],
		"rng_seed": 0xDEADBEEF, "battle_flags": 0x00000014,
		"players_battler": [0, 1, 2, 3],
		"opponent_a": 0x1234, "opponent_b": 0x5678,
		"partner_id": 0x9ABC, "multiplayer_id": 0xDEF0,
		"lvl_mode": 1, "frontier_facility": 2, "frontier_brain_symbol": 3,
		"battle_scene": 1, "text_speed": 5, "options_padding": 0xA,
		"ai_scripts": 0xCAFEBABE,
		"record_mix_friend_name": "WALLY", "record_mix_friend_class": 7, "apprentice_id": 8,
		"easy_chat_speech": [11, 22, 33, 44, 55, 66],
		"record_mix_friend_language": 2, "apprentice_language": 3,
		"battle_record": [br_b64],
	}
	(doc["SaveBlock2"] as Dictionary)["special_save_warp_flags"] = {
		"continue_game_warp": false, "champion_savewarp": false,
	}
	var key := int(((doc["SaveBlock2"] as Dictionary).get("encryption_key", 0))) & 0xFFFFFFFF
	var ex: Dictionary = SB.export_sav(doc, {"counter": 1})
	_check(bool(ex.get("ok", false)), "扩展字段导出 128 KiB .sav")
	var sav := ex["bytes"] as PackedByteArray
	var slot := 1  # counter=1 → 物理槽 1
	# 原始字节核对
	_check(_u16(sav, _phys(slot, 0, 0x14)) == 0x0F22
		and int(sav[_phys(slot, 0, 0x13)]) == 2
		and _u16(sav, _phys(slot, 0, 0x98)) == 2
		and int(sav[_phys(slot, 0, 0x9C)]) == 42,
		"SaveBlock2：options raw=0x0F22/button=2、localTimeOffset 2 日 14:35:42 落盘")
	_check(_u16(sav, _phys(slot, 0, 0xEB8)) == 456,
		"SaveBlock2.BattleFrontier.battlePoints=456")
	var streak_abs_ok := _u16(sav, _phys(slot, 0, 0xCE0)) == 57 \
		and _u16(sav, _phys(slot, 0, 0xDDA)) == 3 \
		and _u16(sav, _phys(slot, 0, 0xDE2)) == 12
	_check(streak_abs_ok, "BattleFrontier 连胜：tower=57@0xCE0 / arena=3@0xDDA / factory=12@0xDE2")
	# PC 道具（不加密）
	var pid_master := SB.resolve_item_id("ITEM_MASTER_BALL")
	var pid_candy := SB.resolve_item_id("ITEM_RARE_CANDY")
	var pc_plain_ok := false
	var pc_plain_count := 0
	for pi in range(50):
		var iid2 := _u16(sav, _phys(slot, 1, 0x498 + pi * 4))
		var q2 := _u16(sav, _phys(slot, 1, 0x498 + pi * 4 + 2))
		if iid2 == pid_master and q2 == 1:
			pc_plain_ok = true
		if iid2 == pid_candy and q2 == 4:
			pc_plain_ok = true
		if iid2 == pid_master or iid2 == pid_candy:
			pc_plain_count += 1
	_check(pc_plain_ok and pc_plain_count == 2,
		"PC 道具 50 槽：MASTER_BALL=1 / RARE_CANDY=4 明文数量（GetPCItemQuantity 不 XOR）")
	_check(_u16(sav, _phys(slot, 1, 0x496)) == SB.resolve_item_id("ITEM_MACH_BIKE"),
		"SaveBlock1.registeredItem=ITEM_MACH_BIKE")
	# 新增其余区段原始落盘（mapView / 槽位数量密文 / gameStats / TV / 外部事件 / 邮件 / 山丘等）
	var key_lo := key & 0xFFFF
	_check(_u16(sav, _phys(slot, 1, 0x34 + 10 * 2)) == 73
		and _u16(sav, _phys(slot, 1, 0x34 + 255 * 2)) == ((255 * 7 + 3) & 0xFFFF)
		and _u16(sav, _phys(slot, 1, 0x9BC)) == 100 and _u16(sav, _phys(slot, 1, 0x9C8)) == 4321
		and int(sav[_phys(slot, 1, 0x9CA)]) == 1 and int(sav[_phys(slot, 1, 0xA2D)]) == ((99 * 3 + 1) & 0xFF),
		"mapView[256]@0x34 与 berryBlenderRecords/unused_9C2/rematch@0x9BC..0xA2D 落盘")
	_check(int(sav[_phys(slot, 1, 0x27CC + 5 * 0x24)]) == 0x1A
		and int(sav[_phys(slot, 1, 0x27CC + 5 * 0x24 + 1)]) == 0
		and int(sav[_phys(slot, 1, 0x27CC + 5 * 0x24 + 2)]) == 33
		and int(sav[_phys(slot, 1, 0x27CC + 5 * 0x24 + 35)]) == ((33 * 13 + 33) & 0xFF)
		and int(sav[_phys(slot, 1, 0x2B50 + 2 * 4)]) == 3
		and _u16(sav, _phys(slot, 1, 0x2B50 + 2 * 4 + 2)) == 567
		and _u16(sav, _phys(slot, 1, 0x2B90)) == 25
		and _u16(sav, _phys(slot, 1, 0x2B90 + 14)) == 231
		and _u16(sav, _phys(slot, 1, 0x2B90 + 18)) == 7,
		"TVShows[5]@0x2880 kind/active/data 与 PokeNews[2]/Outbreak 落盘")
	_check(_u16(sav, _phys(slot, 1, 0x2BA4)) == 101
		and int(sav[_phys(slot, 1, 0x2BA4 + 10)]) == 0xB5
		and int(sav[_phys(slot, 1, 0x2BA4 + 11)]) == 0xAA
		and _u16(sav, _phys(slot, 1, 0x2BB0)) == 1 and _u16(sav, _phys(slot, 1, 0x2BD4 + 10)) == 36
		and _u16(sav, _phys(slot, 1, 0x2BE0 + 0x22)) == 10
		and _u16(sav, _phys(slot, 1, 0x2BE0 + 0x22 + 0x1A)) == 0x5678
		and _u16(sav, _phys(slot, 1, 0x2BE0 + 0x22 + 0x1E)) == int(SB._data()["species_ids"]["PIKACHU"]),
		"GabbyAndTy 两个 bitfield 字节 / EasyChat 四组 / Mail[1] 逐字段落盘")
	_check(int(sav[_phys(slot, 1, 0x2E25)]) == ((0 * 13 + 21) & 0xFF)
		and int(sav[_phys(slot, 1, 0x2E28)]) == 7
		and int(sav[_phys(slot, 1, 0x2E29)]) == 23
		and _u16(sav, _phys(slot, 1, 0x2E68 + 8)) == (55 | (77 << 7) | (1 << 14))
		and _u32(sav, _phys(slot, 1, 0x2E90)) == 0x0A0B0C0D
		and _u32(sav, _phys(slot, 1, 0x2E90 + 4)) == 0x11121314,
		"trendySayings/padding_2E25/OldMan/DewfordTrend[1]/ContestWinner[0] 落盘")
	_check(int(sav[_phys(slot, 1, 0x31C7)]) == (1 | (2 << 1) | 0xA8)
		and int(sav[_phys(slot, 1, 0x31C8)]) == 2
		and _u32(sav, _phys(slot, 1, 0x31B3 + 7)) == (0xAB | (0x123456 << 8))
		and _u32(sav, _phys(slot, 1, 0x31F8 + 48)) == 0xDEADBEEF
		and _u32(sav, _phys(slot, 1, 0x322C)) == 0x01020304
		and _u16(sav, _phys(slot, 1, 0x322C + 0x1C4)) == 99
		and _u32(sav, _phys(slot, 1, 0x322C + 0x310)) == 0x0D0E0F10
		and _u32(sav, _phys(slot, 1, 0x322C + 0x344)) == 0x10000000,
		"ExternalEventData/Flags（byte0=0xAB 掩码）/EnigmaBerry/MysteryGift 头与卡落盘")
	_check(int(sav[_phys(slot, 1, 0x3598)]) == 41
		and _u32(sav, _phys(slot, 1, 0x3728)) == 0xCAFEBABE
		and _u32(sav, _phys(slot, 1, 0x3B14)) == 0x13572468
		and int(sav[_phys(slot, 1, 0x3B58)]) == 3
		and int(sav[_phys(slot, 1, 0x3D5A)]) == 55
		and _u16(sav, _phys(slot, 1, 0x3D70)) == 1 and _u16(sav, _phys(slot, 1, 0x3D72)) == 2
		and int(sav[_phys(slot, 1, 0x3D84)]) == 9,
		"unused_3598/RamScript/RecordMixingGift/LilycoveLady/unused_3D5A/WaldaPhrase 落盘")
	_check(_u32(sav, _phys(slot, 1, 0x159C)) == (2 ^ key)
		and _u32(sav, _phys(slot, 1, 0x159C + 4)) == (987 ^ key)
		and _u32(sav, _phys(slot, 1, 0x159C + 50 * 4)) == (0x10203040 ^ key)
		and _u16(sav, _phys(slot, 1, 0x560 + 2)) == (7 ^ key_lo)
		and _u16(sav, _phys(slot, 1, 0x560 + 6)) == (0x24A4 ^ key_lo)
		and _u16(sav, _phys(slot, 1, 0x5D8 + 2 * 4)) == SB.resolve_item_id("ITEM_MACH_BIKE")
		and _u16(sav, _phys(slot, 1, 0x5D8 + 2 * 4 + 2)) == (1 ^ key_lo),
		"gameStats 全 64 项 XOR 加密（idx0=2/idx1=987/idx50）与 bag_slots 含空槽残留密文 0xA117")
	_check(int(sav[_phys(slot, 1, 0x3724)]) == (1011 & 0xFF)
		and int(sav[_phys(slot, 1, 0x3D6D)]) == 9 and _u16(sav, _phys(slot, 1, 0x3D6E)) == 0x1234,
		"TrainerHillTimes[3]=1011 与 TrainerHill.unused/flags 落盘")
	# 树果地（站点编号：ROUTE_102_ORAN=2、ROUTE_102_PECHA=1）
	var oran_idx := int((SB._data()["berry_trees"] as Dictionary)["BERRY_TREE_ROUTE_102_ORAN"])
	var pecha_idx := int((SB._data()["berry_trees"] as Dictionary)["BERRY_TREE_ROUTE_102_PECHA"])
	var ob := _phys(slot, 1, 0x169C + oran_idx * 8)
	var pb := _phys(slot, 1, 0x169C + pecha_idx * 8)
	_check(int(sav[ob]) == 7 and int(sav[ob + 1]) == 3
		and _u16(sav, ob + 2) == 77 and int(sav[ob + 4]) == 0 and int(sav[ob + 5]) == 0x30,
		"BerryTree ORAN：berry=7 stage=3 minutes=77 yield=0 watered1/2=1（0x30）")
	_check(int(sav[pb]) == 3 and int(sav[pb + 1]) == 5
		and _u16(sav, pb + 2) == 0 and int(sav[pb + 4]) == 3 and int(sav[pb + 5]) == 0xF0,
		"BerryTree PECHA：berry=3 stage=5 minutes=0 yield=3 watered1..4=1（0xF0）")
	# 宝方块
	var pbo := _phys(slot, 1, 0x848)
	_check(int(sav[pbo]) == 2 and int(sav[pbo + 1]) == 10 and int(sav[pbo + 2]) == 20
		and int(sav[pbo + 3]) == 5 and int(sav[pbo + 6]) == 30
		and int(sav[pbo + 8]) == 14 and int(sav[pbo + 8 + 1]) == 51 and int(sav[pbo + 8 + 6]) == 12,
		"Pokeblock 0x848 ×8B：color/spicy/dry/sweet/feel 与第 2 个 GOLD 方块")
	# 培育屋
	var dco := _phys(slot, 1, 0x3030)
	var pichu_sid := int(SB._data()["species_ids"]["PICHU"])
	_check(_u32(sav, dco) == 0x12345678 and _u32(sav, dco + 4) == 0x220D2468
		and _u32(sav, dco + 0x8C) == 0x87654321
		and int(sav[dco + 0x118]) == 0x01 and int(sav[dco + 0x119]) == (pichu_sid & 0xFF)
		and int(sav[dco + 0x11A]) == ((pichu_sid >> 8) & 0xFF)
		and int(sav[dco + 0x11C]) == 123,
		"DayCare：2 槽 BoxPokemon 明文头 + offspringPersonality 标记(0xA5|pid<<8|PICHU) + stepCounter=123")
	_check(_u32(sav, dco + 0x88) == 123 and _u32(sav, dco + 0x8C + 0x88) == 123,
		"DaycareMon.steps=123 同步写入两槽")
	# 装饰库存 + 秘密基地
	var plant_has := false
	var mat_has := false
	var doll_has := false
	for doi in range(10):
		if int(sav[_phys(slot, 1, 0x2748 + doi)]) == 23:
			plant_has = true
	for doi2 in range(30):
		if int(sav[_phys(slot, 1, 0x2770 + doi2)]) == 63:
			mat_has = true
	for doi3 in range(40):
		if int(sav[_phys(slot, 1, 0x2798 + doi3)]) == 95:
			doll_has = true
	_check(plant_has and mat_has and doll_has,
		"装饰库存分类：PLANT=BIG_PLANT(23) / MAT=ATTRACT_MAT(63) / DOLL=AZURILL_DOLL(95)")
	var sbo := _phys(slot, 1, 0x1A9C)
	_check(int(sav[sbo + 18]) == 63 and int(sav[sbo + 19]) == 95
		and int(sav[sbo + 34]) == 0 and int(sav[sbo + 35]) == 1,
		"SecretBase[0].decorations/decorationPositions：ATTRACT_MAT@0、AZURILL_DOLL@1")
	# 联机记录 / 礼物缎带 / 巡回者 / 训练家名册 / 山丘
	var lbo := _phys(slot, 1, 0x3150)
	var nm_may := SB.encode_gba_name("MAY", 8, true)
	_check(int(sav[lbo]) == int(nm_may[0]) and int(sav[lbo + 1]) == int(nm_may[1])
		and int(sav[lbo + 2]) == int(nm_may[2])
		and _u16(sav, lbo + 8) == 0x4444 and _u16(sav, lbo + 10) == 12
		and _u16(sav, lbo + 12) == 5 and _u16(sav, lbo + 14) == 3,
		"LinkBattleRecords[0]：MAY 名称（GBA 文本）+ tid=0x4444 / 12-5-3")
	_check(int(sav[_phys(slot, 1, 0x31A8)]) == 1 and int(sav[_phys(slot, 1, 0x31AA)]) == 1,
		"giftRibbons[11] 位图落盘")
	var rmo := _phys(slot, 1, 0x31DC)
	_check(_u32(sav, rmo) == 0x11223344 and _u32(sav, rmo + 4) == 0x55667788
		and _u16(sav, rmo + 8) == SB._data()["species_ids"]["LATIOS"]
		and _u16(sav, rmo + 10) == 150 and int(sav[rmo + 12]) == 40 and int(sav[rmo + 19]) == 1,
		"Roamer：ivs/personality/LATIOS/hp150/Lv40/active=1")
	var nm_wally := SB.encode_gba_name("WALLY", 8, true)
	_check(int(sav[_phys(slot, 1, 0x3B98 + 4)]) == int(nm_wally[0])
		and int(sav[_phys(slot, 1, 0x3B98 + 5)]) == int(nm_wally[1])
		and _u32(sav, _phys(slot, 1, 0x3B98)) == 0x5555
		and _u32(sav, _phys(slot, 1, 0x3718)) == 123,
		"TrainerNameRecord WALLY（GBA 文本）+ TrainerHillTimes[0]=123")
	# 对象事件 / 对象事件模板逐字段落盘 + specialSaveWarpFlags=0
	var oe0_flags := _u32(sav, _phys(slot, 1, 0xA30))
	var oe0_off := _phys(slot, 1, 0xA30)
	var oe1_off := _phys(slot, 1, 0xA30 + 0x24)
	var oet0_off := _phys(slot, 1, 0xC70)
	var oet8_off := _phys(slot, 1, 0xC70 + 8 * 24)
	var oet63_off := _phys(slot, 1, 0xC70 + 63 * 24)
	_check(int(sav[_phys(slot, 0, 0x09)]) == 0
		and oe0_flags == 0x50418081
		and int(sav[oe0_off + 6]) == 11 and int(sav[oe0_off + 8]) == 255
		and int(sav[oe0_off + 0x0B]) == 0x33
		and _u16(sav, oe0_off + 0x0C) == 17 and _u16(sav, oe0_off + 0x18) == 0x1234
		and int(sav[oe0_off + 0x1A]) == 33 and int(sav[oe0_off + 0x22]) == 41
		and int(sav[oe0_off + 0x23]) == 7
		and int(sav[oe1_off + 5]) == 6 and int(sav[oe1_off + 8]) == 1
		and _u16(sav, oe1_off + 0x0C) == 0xFFFE and _u16(sav, oe1_off + 0x0E) == 17,
		"objectEvents@0xA30 逐字段落盘：slot0 flags=0x50418081/坐标/elev/range/padding，slot1 anim_x=-2")
	_check(int(sav[oet0_off]) == 1 and int(sav[oet0_off + 1]) == 6
		and _u16(sav, oet0_off + 4) == 16 and _u16(sav, oet0_off + 6) == 10
		and int(sav[oet0_off + 0x0A]) == 0x21
		and _u32(sav, oet0_off + 0x10) == 0x0820564C
		and _u32(sav, oet8_off + 0x10) == 0x00100007
		and int(sav[oet63_off]) == 7 and int(sav[oet63_off + 1]) == 64
		and _u16(sav, oet63_off + 4) == 0xFFFF and _u16(sav, oet63_off + 6) == 20
		and int(sav[oet63_off + 0x0B]) == 0xAB and _u16(sav, oet63_off + 0x0C) == 0x1234
		and _u16(sav, oet63_off + 0x0E) == 0x5678 and _u32(sav, oet63_off + 0x10) == 0x08208871
		and _u16(sav, oet63_off + 0x14) == 0x0666 and _u16(sav, oet63_off + 0x16) == 0xBEEF,
		"objectEventTemplates@0xC70 逐字段落盘：slot0 平台/范围/脚本，slot8 脚本指针，slot63 padding/负坐标")
	# 扇区 30 / 31 原始落盘（哨兵 0xB39D + 4 字节头 + 逐字段 + 字节和校验）
	_check(bool(ex.get("trainer_hill_challenge_written", false))
		and bool(ex.get("recorded_battle_written", false)), "导出标记写入扇区 30/31")
	var thc_base := 30 * 4096
	var rb_base := 31 * 4096
	var thc_src: Array = []
	for ti in range(4092):
		thc_src.append(int(sav[thc_base + 4 + ti]))
	var rb_src: Array = []
	for ri in range(4092):
		rb_src.append(int(sav[rb_base + 4 + ri]))
	var pika_id := int(SB._data()["species_ids"]["PIKACHU"])
	var tbolt_id := int(SB._data()["moves"]["THUNDERBOLT"])
	var lightball_id := SB.resolve_item_id("ITEM_LIGHT_BALL")
	_check(_u32(sav, thc_base) == 0xB39D and int(sav[thc_base + 4]) == 3
		and int(sav[thc_base + 5]) == 5 and int(sav[thc_base + 6]) == 2
		and int(sav[thc_base + 7]) == 0x5A and _u16(sav, thc_base + 14) == 0x1234
		and _u32(sav, thc_base + 8) == SB._byte_sum(thc_src, 8, 4 * 952),
		"扇区 30 TrainerHillChallenge：哨兵 0xB39D / numTrainers3 unused1=5 numFloors2 / padding / floors 字节和校验")
	_check(int(sav[thc_base + 4 + 8]) == 11 and int(sav[thc_base + 4 + 9]) == 12
		and int(sav[thc_base + 4 + 12]) == int(SB.encode_gba_name("ARIEL", 11, true)[0])
		and int(sav[thc_base + 4 + 23]) == 34
		and _u16(sav, thc_base + 4 + 28) == 1 and _u16(sav, thc_base + 4 + 40) == 7
		and _u16(sav, thc_base + 4 + 64) == 9
		and _u16(sav, thc_base + 4 + 76) == pika_id
		and _u16(sav, thc_base + 4 + 78) == lightball_id
		and _u16(sav, thc_base + 4 + 80) == tbolt_id
		and int(sav[thc_base + 4 + 88]) == 50 and int(sav[thc_base + 4 + 89]) == 3
		and int(sav[thc_base + 4 + 90]) == 4 and int(sav[thc_base + 4 + 91]) == 252
		and _u32(sav, thc_base + 4 + 96) == 0x10000000
		and _u32(sav, thc_base + 4 + 104) == 0x12345678,
		"扇区 30 Floor0/Trainer0：ARIEL/class34/发言/BattleTowerPokemon PIKACHU Lv50 个体与努力值")
	_check(int(sav[thc_base + 4 + 668]) == 1 and int(sav[thc_base + 4 + 669]) == 4
		and _u16(sav, thc_base + 4 + 924) == 0x0102
		and int(sav[thc_base + 4 + 956]) == 0x21 and int(sav[thc_base + 4 + 957]) == 0x32
		and int(sav[thc_base + 4 + 958]) == 0x12 and int(sav[thc_base + 4 + 959]) == 0x34,
		"扇区 30 Floor0.map：metatile/collision/trainerCoords/directions/ranges")
	_check(_u32(sav, rb_base) == 0xB39D
		and int(sav[rb_base + 1204]) == int(SB.encode_gba_name("BRENDAN", 8, true)[0])
		and _u32(sav, rb_base + 4 + 1256) == 0xDEADBEEF
		and _u32(sav, rb_base + 4 + 1260) == 0x00000014
		and int(sav[rb_base + 4 + 1279]) == 0xAB
		and _u32(sav, rb_base + 4 + 3964) == SB._byte_sum(rb_src, 0, 3964),
		"扇区 31 RecordedBattle：哨兵/玩家名/rngSeed/battleFlags/scene+textSpeed/checksum")
	# 解码往返
	var imp: Dictionary = SB.import_sav(sav)
	_check(bool(imp.get("ok", false)) and int(imp.get("frontier_bp", -1)) == 456
		and int(imp.get("pc_items", -1)) == 2 and int(imp.get("decorations", -1)) == 3
		and int(imp.get("berries", -1)) == 2 and int(imp.get("pokeblocks", -1)) == 2
		and int(imp.get("daycare_mons", -1)) == 2 and bool(imp.get("daycare_egg", false))
		and bool(imp.get("trainer_hill_challenge", false)) and bool(imp.get("recorded_battle", false)),
		"import_sav 摘要：BP456 / PC2 / 装饰3 / 树果2 / 方块2 / 培育屋2+蛋 / 扇区30+31")
	var idoc: Dictionary = imp["data"] as Dictionary
	var isb2: Dictionary = idoc["SaveBlock2"] as Dictionary
	var isb1: Dictionary = idoc["SaveBlock1"] as Dictionary
	var isys: Dictionary = isb1["systems"] as Dictionary
	var iopts: Dictionary = isb2["options"] as Dictionary
	# 扇区 30 / 31 解码往返
	var thc_dec: Dictionary = idoc.get("TrainerHillChallenge", {}) as Dictionary
	var thc_floors: Array = thc_dec.get("floors", []) as Array
	var thc_fl0: Dictionary = thc_floors[0] as Dictionary if thc_floors.size() > 0 else {}
	var thc_t0: Dictionary = (thc_fl0.get("trainers", []) as Array)[0] as Dictionary if (thc_fl0.get("trainers", []) as Array).size() > 0 else {}
	var thc_mons: Array = thc_t0.get("mons", []) as Array
	var thc_m0: Dictionary = thc_mons[0] as Dictionary if thc_mons.size() > 0 else {}
	var thc_map0: Dictionary = thc_fl0.get("map", {}) as Dictionary
	_check(int(thc_dec.get("num_trainers", 0)) == 3 and int(thc_dec.get("unused1", 0)) == 5
		and int(thc_dec.get("num_floors", 0)) == 2 and int(thc_dec.get("padding", 0)) == 0x5A
		and bool(thc_dec.get("checksum_valid", false))
		and thc_floors.size() == 4
		and int(thc_fl0.get("trainer_num1", 0)) == 11 and int(thc_fl0.get("trainer_num2", 0)) == 12
		and int(thc_fl0.get("padding", 0)) == 0x1234
		and str(thc_t0.get("name", "")) == "ARIEL" and int(thc_t0.get("facility_class", 0)) == 34
		and (thc_t0.get("speech_before", []) as Array) == [1, 2, 3, 4, 5, 6]
		and (thc_t0.get("speech_win", []) as Array)[0] == 7
		and (thc_t0.get("speech_after", []) as Array)[0] == 9
		and thc_mons.size() == 6
		and str(thc_m0.get("species", "")) == "PIKACHU"
		and str(thc_m0.get("held_item", "")) == "ITEM_LIGHT_BALL"
		and (thc_m0.get("moves", []) as Array) == ["THUNDERBOLT", "QUICK_ATTACK", "", ""]
		and int(thc_m0.get("level", 0)) == 50 and int(thc_m0.get("pp_bonuses", 0)) == 3
		and int((thc_m0.get("evs", {}) as Dictionary).get("attack", 0)) == 252
		and int((thc_m0.get("ivs", {}) as Dictionary).get("sp_defense", 0)) == 26
		and int(thc_m0.get("ability_num", 0)) == 1
		and int(thc_m0.get("personality", 0)) == 0x12345678
		and str(thc_m0.get("nickname", "")) == "SPARKY" and int(thc_m0.get("friendship", 0)) == 70
		and (thc_map0.get("metatile_data", []) as Array).size() == 256
		and int((thc_map0.get("metatile_data", []) as Array)[1]) == 4
		and (thc_map0.get("collision_data", []) as Array)[0] == 0x0102
		and (thc_map0.get("trainer_coords", []) as Array) == [0x21, 0x32]
		and int(thc_map0.get("trainer_directions", 0)) == 0x12
		and int(thc_map0.get("trainer_ranges", 0)) == 0x34,
		"导入还原扇区 30 TrainerHillChallenge：头/2 层/2 训练家/ARIEL/发言/6 槽 BattleTowerPokemon/平台地图")
	var rb_dec: Dictionary = idoc.get("RecordedBattle", {}) as Dictionary
	var rb_pp: Array = rb_dec.get("player_party", []) as Array
	var rb_mon: Dictionary = rb_pp[0] as Dictionary if rb_pp.size() > 0 else {}
	var rb_recs: Array = rb_dec.get("battle_record", []) as Array
	_check(rb_pp.size() == 1 and str(rb_mon.get("species", "")) == "PIKACHU"
		and int(rb_mon.get("level", 0)) == 25 and int(rb_mon.get("status", 0)) == 0x0F
		and int(rb_mon.get("mail", 0)) == 2 and int(rb_mon.get("hp", 0)) == 40
		and int(rb_mon.get("max_hp", 0)) == 50 and int(rb_mon.get("attack", 0)) == 12
		and int(rb_mon.get("defense", 0)) == 13 and int(rb_mon.get("speed", 0)) == 14
		and int(rb_mon.get("sp_attack", 0)) == 15 and int(rb_mon.get("sp_defense", 0)) == 16,
		"导入还原扇区 31 RecordedBattle.player_party：PIKACHU Lv25/status/mail/hp..sp_defense")
	_check((rb_dec.get("players_name", []) as Array) == ["BRENDAN", "MAY", "", ""]
		and (rb_dec.get("players_gender", []) as Array) == [0, 1, 0, 0]
		and int((rb_dec.get("players_trainer_id", []) as Array)[0]) == 0x11111111
		and int((rb_dec.get("players_trainer_id", []) as Array)[1]) == 0x22222222
		and (rb_dec.get("players_language", []) as Array) == [2, 2, 0, 0]
		and int(rb_dec.get("rng_seed", 0)) == 0xDEADBEEF
		and int(rb_dec.get("battle_flags", 0)) == 0x00000014
		and (rb_dec.get("players_battler", []) as Array) == [0, 1, 2, 3]
		and int(rb_dec.get("opponent_a", 0)) == 0x1234 and int(rb_dec.get("opponent_b", 0)) == 0x5678
		and int(rb_dec.get("partner_id", 0)) == 0x9ABC and int(rb_dec.get("multiplayer_id", 0)) == 0xDEF0
		and int(rb_dec.get("lvl_mode", 0)) == 1 and int(rb_dec.get("frontier_facility", 0)) == 2
		and int(rb_dec.get("frontier_brain_symbol", 0)) == 3
		and int(rb_dec.get("battle_scene", 0)) == 1 and int(rb_dec.get("text_speed", 0)) == 5
		and int(rb_dec.get("options_padding", 0)) == 0xA
		and int(rb_dec.get("ai_scripts", 0)) == 0xCAFEBABE
		and str(rb_dec.get("record_mix_friend_name", "")) == "WALLY"
		and int(rb_dec.get("record_mix_friend_class", 0)) == 7
		and int(rb_dec.get("apprentice_id", 0)) == 8
		and (rb_dec.get("easy_chat_speech", []) as Array) == [11, 22, 33, 44, 55, 66]
		and int(rb_dec.get("record_mix_friend_language", 0)) == 2
		and int(rb_dec.get("apprentice_language", 0)) == 3
		and rb_recs.size() == 4 and str(rb_recs[0]) == br_b64
		and bool(rb_dec.get("checksum_valid", false)),
		"导入还原扇区 31 RecordedBattle：4 玩家/ID/rngSeed/battleFlags/scene+textSpeed/AI/混合名/语音/4×664B 录制流/校验")
	# 用导入文档直接重导出，扇区 30/31 字节必须完全一致（逐字段无损往返）
	var reex: Dictionary = SB.export_sav(idoc, {"counter": 1})
	var resav: PackedByteArray = reex["bytes"] as PackedByteArray
	var special_same := true
	for psi in range(30 * 4096, 32 * 4096):
		if int(resav[psi]) != int(sav[psi]):
			special_same = false
			break
	_check(special_same, "导入文档重导出：扇区 30/31（哨兵+全部字段+校验）逐字节一致")
	var sb1_same := true
	var sb1_diff_at := -1
	for sbi in range(0x3D88):
		if int(sav[_phys(slot, 1, sbi)]) != int(resav[_phys(slot, 1, sbi)]):
			sb1_same = false
			sb1_diff_at = sbi
			break
	if not sb1_same:
		print("  SaveBlock1 首个差异偏移=0x%X 原=%d 新=%d" % [sb1_diff_at, int(sav[_phys(slot, 1, sb1_diff_at)]), int(resav[_phys(slot, 1, sb1_diff_at)])])
	_check(sb1_same, "导入文档重导出：SaveBlock1 0x3D88 全字节一致（逐字段解码再由文档重编码）")
	_check(int(iopts.get("raw", 0)) == 0x0F22 and int(iopts.get("text_speed", -1)) == 2
		and int(iopts.get("window_frame", -1)) == 4 and int(iopts.get("sound", -1)) == 1
		and int(iopts.get("battle_style", -1)) == 1 and int(iopts.get("battle_scene_off", -1)) == 1
		and int(iopts.get("map_zoom", -1)) == 1 and int(iopts.get("button_mode", -1)) == 2,
		"导入还原 options：raw=0x0F22 / speed2 / frame4 / stereo / SET / 关动画 / 缩放 / L=A")
	var iclk: Dictionary = isys["clock"] as Dictionary
	_check(int(iclk.get("day", -1)) == 2 and int(iclk.get("hour", -1)) == 14
		and int(iclk.get("minute", -1)) == 35 and int(float(iclk.get("acc", 0.0))) == 42,
		"导入还原 clock：2 日 14:35:42")
	var idc: Dictionary = isys["daycare"] as Dictionary
	var idmons: Array = idc.get("mons", []) as Array
	_check(idmons.size() == 2
		and str((idmons[0] as Dictionary).get("species", "")) == "PIKACHU"
		and int((idmons[0] as Dictionary).get("level", 0)) == 20
		and str((idmons[0] as Dictionary).get("nickname", "")) == "SPARKY"
		and str((idmons[1] as Dictionary).get("species", "")) == "DITTO"
		and int(idc.get("steps", -1)) == 123 and bool(idc.get("egg_ready", false))
		and str(idc.get("egg_species", "")) == "PICHU",
		"导入还原培育屋：PIKACHU Lv20 SPARKY + DITTO / steps123 / 蛋=PICHU")
	var iplots: Dictionary = ((isys["berries"] as Dictionary).get("plots", {})) as Dictionary
	var ioran: Dictionary = iplots.get("BERRY_TREE_ROUTE_102_ORAN", {}) as Dictionary
	var ipecha: Dictionary = iplots.get("BERRY_TREE_ROUTE_102_PECHA", {}) as Dictionary
	_check(str(ioran.get("berry", "")) == "ORAN_BERRY" and int(ioran.get("stage", -1)) == 3
		and int(ioran.get("minutes_left", -1)) == 77
		and (ioran.get("watered", []) as Array) == [true, true, false, false]
		and str(ipecha.get("berry", "")) == "PECHA_BERRY" and int(ipecha.get("stage", -1)) == 5
		and int(ipecha.get("yield", -1)) == 3
		and (ipecha.get("watered", []) as Array) == [true, true, true, true],
		"导入还原树果地：ORAN 阶段3/77分/前两次浇水，PECHA 阶段5/产量3/四次浇水")
	var ipbs: Array = isys["pokeblocks"] as Array
	_check(ipbs.size() == 2
		and int((ipbs[0] as Dictionary).get("color", -1)) == 2
		and str((ipbs[0] as Dictionary).get("color_key", "")) == "BLUE"
		and int((ipbs[0] as Dictionary).get("spicy", -1)) == 10
		and int((ipbs[0] as Dictionary).get("level", -1)) == 20
		and int((ipbs[1] as Dictionary).get("color", -1)) == 14
		and str((ipbs[1] as Dictionary).get("color_name", "")) == "Gold"
		and int((ipbs[1] as Dictionary).get("feel", -1)) == 12,
		"导入还原宝方块：BLUE(10/20/5/feel30/level20) + GOLD(51/feel12)")
	var ipcitems: Dictionary = isb1["pc_items"] as Dictionary
	_check(int(ipcitems.get("ITEM_RARE_CANDY", 0)) == 4
		and int(ipcitems.get("ITEM_MASTER_BALL", 0)) == 1 and ipcitems.size() == 2,
		"导入还原 pc_items：RARE_CANDY=4 / MASTER_BALL=1")
	var idecor: Dictionary = isb1["decorations"] as Dictionary
	_check(str(idecor.get("DECOR:63", "")) == "DECOR_ATTRACT_MAT"
		and str(idecor.get("DECOR:95", "")) == "DECOR_AZURILL_DOLL"
		and str(idecor.get("DECOR:23", "")) == "DECOR_BIG_PLANT" and idecor.size() == 3,
		"导入还原装饰库存：DECOR:63/95/23 -> DECOR_* 键名")
	var isb: Dictionary = isys["secret_base"] as Dictionary
	_check((isb.get("decorations", []) as Array) == ["DECOR_ATTRACT_MAT", "DECOR_AZURILL_DOLL"]
		and str(isb.get("owner", "")) == "BRENDAN",
		"导入还原秘密基地：owner=BRENDAN + 2 件装饰")
	var ifr: Dictionary = isys["frontier"] as Dictionary
	var ifrs: Dictionary = ifr.get("streaks", {}) as Dictionary
	_check(int(ifr.get("bp", -1)) == 456 and int(ifrs.get("tower", -1)) == 57
		and int(ifrs.get("arena", -1)) == 3 and int(ifrs.get("factory", -1)) == 12,
		"导入还原开拓区：BP456 / 连胜 tower57 arena3 factory12")
	var irecs: Dictionary = isys["records"] as Dictionary
	_check(int(irecs.get("steps", -1)) == 555 and int(irecs.get("trades", -1)) == 4
		and int(irecs.get("link_wins", -1)) == 12 and int(irecs.get("link_losses", -1)) == 5
		and int(irecs.get("link_battles", -1)) == 20 and int(irecs.get("link_draws", -1)) == 3
		and int(irecs.get("berries_planted", -1)) == 6 and int(irecs.get("hatched_eggs", -1)) == 3
		and int(irecs.get("evolved_pokemon", -1)) == 4 and int(irecs.get("contests_entered", -1)) == 7
		and int(irecs.get("ribbons_received", -1)) == 8,
		"导入还原 records：steps/trades/link 12-5-3(总20)/berries/eggs/evolve/contest/ribbons")
	_check(str(isb1.get("registered_item", "")) == "ITEM_MACH_BIKE"
		and (isb1.get("link_battle_records", []) as Array).size() == 1
		and int(((isb1["link_battle_records"] as Array)[0] as Dictionary).get("draws", -1)) == 3
		and int((isb1.get("gift_ribbons", []) as Array)[0]) == 1
		and str((isb1.get("roamer", {}) as Dictionary).get("species", "")) == "LATIOS"
		and bool((isb1.get("roamer", {}) as Dictionary).get("active", false))
		and str((((isb1.get("trainer_name_records", []) as Array)[0]) as Dictionary).get("name", "")) == "WALLY"
		and int((isb1.get("trainer_hill_times", []) as Array)[0]) == 123
		and int((isb1.get("trainer_hill", {}) as Dictionary).get("best_time", -1)) == 654
		and (isb1.get("object_events", []) as Array).size() == 16
		and bool((((isb1.get("object_events", []) as Array)[0]) as Dictionary).get("active", false))
		and bool((((isb1.get("object_events", []) as Array)[0]) as Dictionary).get("is_player", false))
		and int((((isb1.get("object_events", []) as Array)[0]) as Dictionary).get("range_y", -1)) == 1
		and int((((isb1.get("object_events", []) as Array)[1]) as Dictionary).get("initial_x", 0)) == -2
		and (isb1.get("object_event_templates", []) as Array).size() == 64
		and int((((isb1.get("object_event_templates", []) as Array)[0]) as Dictionary).get("script", 0)) == 0x0820564C
		and int((((isb1.get("object_event_templates", []) as Array)[8]) as Dictionary).get("script", 0)) == 0x00100007
		and int((((isb1.get("object_event_templates", []) as Array)[63]) as Dictionary).get("padding3", 0)) == 0xBEEF
		and not bool(((isb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", true))),
		"导入还原注册道具/联机记录/缎带/巡回者/训练家名册/山丘 + 对象事件/模板逐字段 + sf continue=false")
	# 新增区段解码还原
	var i_tvs: Array = isb1.get("tv_shows", []) as Array
	var i_tv5: Dictionary = i_tvs[5] as Dictionary if i_tvs.size() == 25 else {}
	_check((isb1.get("map_view", []) as Array).size() == 256
		and int((isb1.get("map_view", []) as Array)[10]) == 73
		and int((isb1.get("trainer_rematch_step_counter", -1))) == 4321
		and int((isb1.get("trainer_rematches", []) as Array)[99]) == ((99 * 3 + 1) & 0xFF)
		and i_tvs.size() == 25 and int(i_tv5.get("kind", -1)) == 0x1A
		and str(i_tv5.get("data", "")) == _pattern_b64(34, 33)
		and int(((isb1.get("poke_news", []) as Array)[2] as Dictionary).get("day_countdown", -1)) == 567
		and int((isb1.get("outbreak", {}) as Dictionary).get("pokemon_probability", -1)) == 60
		and ((isb1.get("outbreak", {}) as Dictionary).get("pokemon_moves", []) as Array) == [84, 85, 98, 231],
		"导入还原 mapView[256]/rematch/TVShows[5] raw data/PokeNews[2]/Outbreak")
	var i_gb: Dictionary = isb1.get("gabby_and_ty", {}) as Dictionary
	var i_mail: Dictionary = (isb1.get("mail", []) as Array)[1] as Dictionary
	var i_dt: Dictionary = (isb1.get("dewford_trends", []) as Array)[1] as Dictionary
	var i_cw: Dictionary = (isb1.get("contest_winners", []) as Array)[0] as Dictionary
	_check(int(i_gb.get("val_a_5", -1)) == 5 and int(i_gb.get("val_b_4", -1)) == 0xA
		and (isb1.get("easy_chat_battle_lost", []) as Array) == [31, 32, 33, 34, 35, 36]
		and str(i_mail.get("player_name", "")) == "MAY"
		and int(i_mail.get("trainer_id", -1)) == 0x12345678
		and int(i_mail.get("item_id", -1)) == SB.resolve_item_id("ITEM_POTION")
		and int(i_dt.get("trendiness", -1)) == 55 and int(i_dt.get("max_trendiness", -1)) == 77
		and str(i_cw.get("mon_name", "")) == "SPARKY" and str(i_cw.get("trainer_name", "")) == "MAY"
		and int(i_cw.get("contest_rank", -1)) == 3,
		"导入还原 GabbyAndTy/EasyChat/Mail[1]/DewfordTrend[1]/ContestWinner[0]")
	var i_eed: Dictionary = isb1.get("external_event_data", {}) as Dictionary
	var i_eef: Dictionary = isb1.get("external_event_flags", {}) as Dictionary
	var i_eb: Dictionary = isb1.get("enigma_berry", {}) as Dictionary
	var i_mg: Dictionary = isb1.get("mystery_gift", {}) as Dictionary
	_check(int(i_eed.get("current_poke_coupons", -1)) == 0x123456
		and int(i_eed.get("total_earned_poke_coupons", -1)) == 0x654321
		and int(i_eef.get("used_box_rs", -1)) == 1 and int(i_eef.get("box_rs_eggs_unlocked", -1)) == 2
		and int(i_eef.get("byte0_padding", -1)) == 0xA8
		and str(i_eb.get("berry_name", "")) == "ENIGMA" and int(i_eb.get("checksum", -1)) == 0xDEADBEEF
		and (i_eb.get("item_effect", []) as Array).size() == 18
		and int(i_mg.get("news_crc", -1)) == 0x01020304
		and str(((i_mg.get("news", {}) as Dictionary).get("title_text", ""))) == "MYSTERY NEWS"
		and str(((i_mg.get("card", {}) as Dictionary).get("footer_line2_text", ""))) == "FOOT2"
		and (i_mg.get("questionnaire_words", []) as Array) == [501, 502, 503, 504]
		and int(((i_mg.get("news_metadata", {}) as Dictionary).get("reward_counter", -1))) == 3
		and int(((i_mg.get("trainer_ids", []) as Array)[1] as Array)[4]) == 0x10000068,
		"导入还原 ExternalEventData/Flags/EnigmaBerry/MysteryGift 嵌套字段")
	_check(str(isb1.get("unused_3598", "")) == _pattern_b64(0x180, 41)
		and int((isb1.get("ram_script", {}) as Dictionary).get("checksum", -1)) == 0xCAFEBABE
		and str((isb1.get("ram_script", {}) as Dictionary).get("script", "")) == _pattern_b64(995, 43)
		and int((isb1.get("record_mixing_gift", {}) as Dictionary).get("checksum", -1)) == 0x13572468
		and str((isb1.get("lilycove_lady", {}) as Dictionary).get("raw", "")) == _pattern_b64(0x3F, 51)
		and str(((isb1.get("registered_texts", []) as Array)[0] as Dictionary).get("text", "")) == "HELLO"
		and str(((isb1.get("registered_texts", []) as Array)[3] as Dictionary).get("text", "")) == "WORLD"
		and str(isb1.get("unused_3d5a", "")) == _pattern_b64(10, 55)
		and str((isb1.get("walda_phrase", {}) as Dictionary).get("text", "")) == "WALDA"
		and int((isb1.get("walda_phrase", {}) as Dictionary).get("pattern_id", -1)) == 8,
		"导入还原 unused_3598/RamScript/RecordMixingGift/LilycoveLady/RegisteredTexts/Walda")
	var i_gsa: Array = isb1.get("game_stats_all", []) as Array
	var i_bags: Dictionary = isb1.get("bag_slots", {}) as Dictionary
	var i_bag_items: Array = i_bags.get("items", []) as Array
	_check(i_gsa.size() == 64 and int(i_gsa[0]) == 2 and int(i_gsa[1]) == 987
		and int(i_gsa[50]) == 0x10203040
		and i_bags.size() == 5 and i_bag_items.size() == 30
		and int((i_bag_items[0] as Dictionary).get("item_id", 0)) == SB.resolve_item_id("ITEM_POTION")
		and int((i_bag_items[0] as Dictionary).get("quantity", -1)) == 7
		and int((i_bag_items[1] as Dictionary).get("item_id", -1)) == 0
		and int((i_bag_items[1] as Dictionary).get("quantity", -1)) == 0x24A4
		and int((isb1.get("trainer_hill", {}) as Dictionary).get("unused", -1)) == 9
		and int((isb1.get("trainer_hill", {}) as Dictionary).get("flags", -1)) == 0x1234
		and int((isb1.get("trainer_hill_times", []) as Array)[3]) == 1011,
		"导入还原 game_stats_all[64]/bag_slots（含空槽残留 0x24A4）/TrainerHill 4 模式与 flags")
	var empty_nick_buf: Array = SB.encode_box_mon({"species": "TORCHIC", "nickname": ""})
	var empty_nick_dec: Dictionary = SB.decode_box_mon(empty_nick_buf, 0)
	_check(str(empty_nick_dec.get("nickname", "x")) == "",
		"空昵称宝可梦保留空昵称（不再回退物种名）")
	# 回填 overworld VM 状态
	ow.call("_apply_save_document", idoc, 1, JSON_PATH, false)
	_check((vm.get("pc_items") as Dictionary).size() == 2
		and int((vm.get("pc_items") as Dictionary).get("ITEM_RARE_CANDY", 0)) == 4
		and (vm.get("decorations") as Dictionary).size() == 3
		and str((vm.get("decorations") as Dictionary).get("DECOR:95", "")) == "DECOR_AZURILL_DOLL",
		"_apply_save_document 回填 VM：pc_items 2 种 / decorations 3 件")
	_check(ow.get("_sav_object_events") is Array
		and (ow.get("_sav_object_events") as Array).size() == 16
		and int(((ow.get("_sav_object_events") as Array)[0] as Dictionary).get("map_num", -1)) == 9
		and ow.get("_sav_object_event_templates") is Array
		and (ow.get("_sav_object_event_templates") as Array).size() == 64
		and int(((ow.get("_sav_object_event_templates") as Array)[63] as Dictionary).get("flag_id", 0)) == 0x0666
		and str(ow.get("_sav_object_map")) == "LittlerootTown"
		and bool(ow.get("_continue_game_warp")) == false,
		"_apply_save_document 记录逐字段对象事件/模板、来源地图与 continue_game_warp=false")
	var pl: Dictionary = ow.call("_save_build_payload", 1) as Dictionary
	var pl_sb1: Dictionary = pl["SaveBlock1"] as Dictionary
	var pl_sb2: Dictionary = pl["SaveBlock2"] as Dictionary
	_check(pl_sb1.get("object_events") is Array
		and (pl_sb1.get("object_events") as Array).size() == 16
		and int(((pl_sb1.get("object_events") as Array)[1] as Dictionary).get("initial_x", 0)) == -2
		and pl_sb1.get("object_event_templates") is Array
		and (pl_sb1.get("object_event_templates") as Array).size() == 64
		and int(((pl_sb1.get("object_event_templates") as Array)[0] as Dictionary).get("script", 0)) == 0x0820564C
		and ((pl_sb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", true) == false),
		"_save_build_payload 同图保存保留逐字段对象事件/模板与 continue_game_warp=false")
	_check((ow.get("_sav_sb1_extras") as Dictionary).has("bag_slots")
		and ((ow.get("_sav_sb1_extras") as Dictionary).get("map_view", []) as Array).size() == 256
		and ((ow.get("_sav_sb1_extras") as Dictionary).get("tv_shows", []) as Array).size() == 25
		and ((ow.get("_sav_sb1_extras") as Dictionary).get("game_stats_all", []) as Array).size() == 64,
		"_apply_save_document 记录其余 SaveBlock1 区段（bag_slots/map_view/tv_shows/game_stats_all）")
	_check(pl_sb1.get("bag_slots") is Dictionary
		and ((pl_sb1.get("bag_slots") as Dictionary).get("items", []) as Array).size() == 30
		and int((((pl_sb1.get("bag_slots") as Dictionary).get("items", []) as Array)[1] as Dictionary).get("quantity", -1)) == 0x24A4
		and int((pl_sb1.get("map_view", []) as Array)[10]) == 73
		and ((pl_sb1.get("tv_shows", []) as Array)[5] as Dictionary).get("kind", -1) == 0x1A
		and int((pl_sb1.get("game_stats_all", []) as Array)[0]) == 2
		and str(((pl_sb1.get("registered_texts", []) as Array)[0] as Dictionary).get("text", "")) == "HELLO"
		and int((pl_sb1.get("walda_phrase", {}) as Dictionary).get("pattern_id", -1)) == 8,
		"_save_build_payload 保留其余 SaveBlock1 区段并透传")
	# 运行期改动背包后保存：槽位对账，未被触碰空槽的残留 quantity 保留，移除槽位归零
	var vm_bag_test: Dictionary = vm.get("bag") as Dictionary
	vm_bag_test["ITEM_SUPER_POTION"] = 4
	vm_bag_test.erase("ITEM_MACH_BIKE")
	var pl_bagchg: Dictionary = ow.call("_save_build_payload", 1) as Dictionary
	var pl_bagchg_slots: Dictionary = ((pl_bagchg["SaveBlock1"] as Dictionary).get("bag_slots", {})) as Dictionary
	var pl_chg_items: Array = pl_bagchg_slots.get("items", []) as Array
	var pl_chg_key: Array = pl_bagchg_slots.get("key", []) as Array
	var pl_chg_balls: Array = pl_bagchg_slots.get("balls", []) as Array
	_check(pl_chg_items.size() == 30 and pl_chg_key.size() == 30 and pl_chg_balls.size() == 16
		and int((pl_chg_items[1] as Dictionary).get("item_id", 0)) == SB.resolve_item_id("ITEM_SUPER_POTION")
		and int((pl_chg_items[1] as Dictionary).get("quantity", -1)) == 4
		and int((pl_chg_items[2] as Dictionary).get("item_id", -1)) == 0
		and int((pl_chg_items[2] as Dictionary).get("quantity", -1)) == 0x1234
		and int((pl_chg_key[2] as Dictionary).get("item_id", -1)) == 0
		and int((pl_chg_key[2] as Dictionary).get("quantity", -1)) == 0
		and int((pl_chg_balls[0] as Dictionary).get("item_id", -1)) == 0
		and int((pl_chg_balls[0] as Dictionary).get("quantity", -1)) == 0x5555,
		"_save_build_payload 运行期改背包后对账 bag_slots：新物品写入空槽/未触碰空槽残留 0x1234 与 0x5555 保留/移除槽位归零")
	_check(pl.get("TrainerHillChallenge") is Dictionary and pl.get("RecordedBattle") is Dictionary
		and int((pl.get("TrainerHillChallenge") as Dictionary).get("num_trainers", 0)) == 3
		and (pl.get("RecordedBattle") as Dictionary).get("rng_seed", 0) == 0xDEADBEEF,
		"_apply_save_document / _save_build_payload 保留扇区 30/31 字段")
	# 换图后不再沿用旧对象事件，并强制 continue_game_warp=true（让 ROM 用新地图头模板）
	ow.set("_cur_name", "OldaleTown")
	var pl2: Dictionary = ow.call("_save_build_payload", 1) as Dictionary
	var pl2_sb1: Dictionary = pl2["SaveBlock1"] as Dictionary
	var pl2_sb2: Dictionary = pl2["SaveBlock2"] as Dictionary
	_check(not pl2_sb1.has("object_events") and not pl2_sb1.has("object_event_templates")
		and ((pl2_sb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", false) == true),
		"_save_build_payload 换图后丢弃旧对象事件并强制 continue_game_warp=true")
	ow.queue_free()
	await process_frame

# ---------------------------------------------------------------------------
# 3.9 空昵称原始字节独立修复（规范 FF 与全 0/非规范 padding 均往返保留）
# ---------------------------------------------------------------------------
func _test_empty_nickname_raw() -> void:
	var canon := SB.encode_box_mon({"species": "TORCHIC", "nickname": "", "level": 5,
		"personality": 0x12345678, "ot_id": 0x2468ACE0})
	var dec_canon := SB.decode_box_mon(canon, 0)
	_check(str(dec_canon.get("nickname", "x")) == "" and not dec_canon.has("nickname_raw")
		and int(canon[8]) == 0xFF,
		"空昵称规范编码 FF 00...：解码为空串且无需 raw 回退")
	var zero := canon.duplicate(true)
	for i in range(10):
		zero[8 + i] = 0
	var dec_zero := SB.decode_box_mon(zero, 0)
	var enc_zero := SB.encode_box_mon(dec_zero)
	var same_zero := true
	for i in range(80):
		if int(zero[i]) != int(enc_zero[i]):
			same_zero = false
			break
	_check(str(dec_zero.get("nickname", "x")) == ""
		and str(dec_zero.get("nickname_raw", "")) != ""
		and enc_zero[8] == 0 and enc_zero[17] == 0 and same_zero,
		"空昵称原始字节全 0（非规范 padding）：解码仍为空串，重编码按 nickname_raw 逐字节还原且不回退物种名")

# ---------------------------------------------------------------------------
# 3.95 背包空槽残留密文独立修复（槽位对账保留未触碰空槽 quantity，支持运行期改背包）
# ---------------------------------------------------------------------------
func _test_bag_residual_ciphertext() -> void:
	var caps := {"items": 30, "key": 30, "balls": 16, "tmhm": 64, "berries": 46}
	var base_slots: Dictionary = {}
	for pkey in caps.keys():
		var arr: Array = []
		for i in range(int(caps[pkey])):
			arr.append({"item_id": 0, "quantity": 0})
		base_slots[pkey] = arr
	var potion_id := SB.resolve_item_id("ITEM_POTION")
	var super_id := SB.resolve_item_id("ITEM_SUPER_POTION")
	var bike_id := SB.resolve_item_id("ITEM_MACH_BIKE")
	var oran_id := SB.resolve_item_id("ITEM_ORAN_BERRY")
	(base_slots["items"] as Array)[0] = {"item_id": potion_id, "quantity": 7}
	(base_slots["items"] as Array)[1] = {"item_id": 0, "quantity": 0x24A4}
	(base_slots["items"] as Array)[2] = {"item_id": 0, "quantity": 0x1234}
	(base_slots["key"] as Array)[1] = {"item_id": bike_id, "quantity": 1}
	(base_slots["key"] as Array)[2] = {"item_id": 0, "quantity": 0xABCD}
	(base_slots["balls"] as Array)[0] = {"item_id": 0, "quantity": 0x5555}
	# 未变化：槽序/空槽残留原样保留
	var rec_same := SB.reconcile_bag_slots(base_slots, {"ITEM_POTION": 7, "ITEM_MACH_BIKE": 1})
	var same_items: Array = rec_same["items"] as Array
	var same_key: Array = rec_same["key"] as Array
	_check(int((same_items[1] as Dictionary).get("quantity", -1)) == 0x24A4
		and int((same_items[2] as Dictionary).get("quantity", -1)) == 0x1234
		and int((same_key[2] as Dictionary).get("quantity", -1)) == 0xABCD
		and int((rec_same["balls"] as Array)[0].get("quantity", -1)) == 0x5555,
		"reconcile_bag_slots 未变化时原样保留空槽残留 quantity（0x24A4/0x1234/0xABCD/0x5555）")
	# 变化：新增物品占首个空槽、移除槽位归零、其他未触碰空槽残留保留
	var rec_chg := SB.reconcile_bag_slots(base_slots, {"ITEM_POTION": 7, "ITEM_SUPER_POTION": 5, "ITEM_ORAN_BERRY": 2})
	var chg_items: Array = rec_chg["items"] as Array
	var chg_key: Array = rec_chg["key"] as Array
	var chg_balls: Array = rec_chg["balls"] as Array
	var chg_berries: Array = rec_chg["berries"] as Array
	_check(int((chg_items[0] as Dictionary).get("item_id", 0)) == potion_id
		and int((chg_items[0] as Dictionary).get("quantity", -1)) == 7
		and int((chg_items[1] as Dictionary).get("item_id", 0)) == super_id
		and int((chg_items[1] as Dictionary).get("quantity", -1)) == 5
		and int((chg_items[2] as Dictionary).get("item_id", -1)) == 0
		and int((chg_items[2] as Dictionary).get("quantity", -1)) == 0x1234
		and int((chg_key[1] as Dictionary).get("item_id", -1)) == 0
		and int((chg_key[1] as Dictionary).get("quantity", -1)) == 0
		and int((chg_key[2] as Dictionary).get("quantity", -1)) == 0xABCD
		and int((chg_balls[0] as Dictionary).get("quantity", -1)) == 0x5555
		and int((chg_berries[0] as Dictionary).get("item_id", 0)) == oran_id
		and int((chg_berries[0] as Dictionary).get("quantity", -1)) == 2,
		"reconcile_bag_slots 变化时：新物品写入首个空槽/移除槽位 quantity=0/未触碰空槽残留（0x1234、0xABCD、0x5555）保留")

# ---------------------------------------------------------------------------
# 4. 项目运行流程集成：伴随 .sav / 双槽轮转 / 主菜单 CONTINUE 回退 / 导入
# ---------------------------------------------------------------------------
func _test_overworld_integration() -> void:
	_clean(JSON_PATH)
	_clean(JSON_PATH2)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x1357, "map": "LittlerootTown", "x": 4, "y": 6, "dir": 3})
	ow.call("step_frames", 10)
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("system_gain_mon", "MUDKIP", 9, {"source": "starter"})
	ow.call("step_frames", 20)
	var vm: Object = ow.get("_vm") as Object
	vm.set("money", 1111)
	(vm.get("bag") as Dictionary)["ITEM_POTION"] = 3
	var k_before := int(ow.get("_encryption_key"))
	var sr1: Dictionary = ow.call("system_save_game", 1, JSON_PATH)
	var doc1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) as Dictionary
	var k1 := int((doc1.get("SaveBlock2", {}) as Dictionary).get("encryption_key", 0))
	_check(bool(sr1.get("ok", false)) and bool(sr1.get("sav_ok", false)) and k1 != 0 and k1 == k_before,
		"首次存档：JSON 与 .sav 同步，SaveBlock2.encryption_key 为本次密钥 0x%08X" % k1)
	# 第二次存档：密钥轮换 + 双槽备份
	ow.call("_rotate_encryption_key")
	vm.set("money", 2222)
	var sr2: Dictionary = ow.call("system_save_game", 1, JSON_PATH)
	var doc2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) as Dictionary
	var k2 := int((doc2.get("SaveBlock2", {}) as Dictionary).get("encryption_key", 0))
	_check(bool(sr2.get("ok", false)) and int(sr2.get("counter", 0)) == 2 and k2 != 0 and k2 != k1
		and bool(sr2.get("sav_ok", false)) and int(sr2.get("sav_slot", 0)) == 1
		and int(sr2.get("sav_backup_slot", 0)) == 2,
		"二次存档：counter=2、密钥轮换（0x%08X→0x%08X）、.sav 主槽 1 + 备份槽 2" % [k1, k2])
	var sav_bytes := FileAccess.get_file_as_bytes("/tmp/hoenn_sav_test.sav")
	var imp := SB.import_sav(sav_bytes)
	_check(bool(imp.get("ok", false)) and int(imp.get("counter", 0)) == 2 and int(imp.get("money", -1)) == 2222
		and int(imp.get("encryption_key", 0)) == k2,
		"伴随 .sav 导入取新槽：counter=2 / ¥2222 / 新密钥")
	# 破坏伴随 .sav 主槽后回退旧槽（¥1111）
	var corrupt := sav_bytes.duplicate()
	corrupt[0 * 14 * 4096 + 0xFFC] = 0xFF  # 改 counter 之外，破坏扇区 0 页脚签名
	corrupt[0 * 14 * 4096 + 0xFF8] = 0x00
	var imp_bak := SB.import_sav(corrupt)
	_check(bool(imp_bak.get("ok", false)) and int(imp_bak.get("counter", 0)) == 1
		and int(imp_bak.get("money", -1)) == 1111,
		"伴随 .sav 主槽损坏 → 取备份槽（counter=1 / ¥1111）")
	# 地图切换轮换密钥
	var k_map_now := int(ow.get("_encryption_key"))
	ow.call("start_map", "LittlerootTown", {"run_scripts": false})
	var k_map_after := int(ow.get("_encryption_key"))
	_check(k_map_after != 0 and k_map_after != k_map_now, "地图加载（start_map）按原版轮换 encryptionKey")
	ow.queue_free()
	await process_frame

	# 删除 JSON 主/备，仅留原版 .sav：主菜单应识别 CONTINUE 并读档恢复
	DirAccess.remove_absolute(ProjectSettings.globalize_path(JSON_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(JSON_PATH + ".bak"))
	_clear_engine_metas()
	Engine.set_meta("show_main_menu", true)
	var bs: Node = (load(BIRCH_SCENE) as PackedScene).instantiate()
	bs.set("change_scene_on_start", false)
	bs.set("save_path_override", JSON_PATH)
	root.add_child(bs)
	await process_frame
	bs.set_process(false)
	_check(str(bs.call("get_main_menu_items")) == str(["CONTINUE", "NEW GAME"]),
		"JSON 不存在但同名 .sav 有效：主菜单仍显示 CONTINUE / NEW GAME")
	bs.call("step_frames", 30)
	bs.call("confirm_main_menu")
	var meta = Engine.get_meta("overworld_load_save", {})
	bs.queue_free()
	await process_frame
	_clear_engine_metas()
	Engine.set_meta("overworld_load_save", meta)
	var ow2 := _spawn_ow()
	await process_frame
	await process_frame
	ow2.call("step_frames", 20)
	var tc2: Dictionary = ow2.call("get_trainer_card_state") as Dictionary
	var party2: Array = ow2.call("get_player_party") as Array
	var vm2: Object = ow2.get("_vm") as Object
	_check(str(ow2.call("get_current_map_name")) == "LittlerootTown" and (ow2.get("_ptile") as Vector2i) == Vector2i(4, 6)
		and int(ow2.get("_pdir")) == 1 and str(tc2.get("name", "")) == "MAY"
		and str(tc2.get("gender", "")) == "FEMALE" and int(vm2.get("money")) == 2222
		and int((vm2.get("bag") as Dictionary).get("ITEM_POTION", 0)) == 3
		and party2.size() == 1 and str((party2[0] as Dictionary).get("species", "")) == "MUDKIP"
		and int(ow2.get("_encryption_key")) != 0,
		"仅 .sav 时 CONTINUE 读档恢复：LittlerootTown (4,6) 朝南(卡带无朝向→默认) / MAY / ¥2222 / 背包 / MUDKIP / 新密钥")
	# 自动重新保存后重新生成 JSON 与伴随 .sav
	var sr3: Dictionary = ow2.call("system_save_game", 1, JSON_PATH)
	_check(bool(sr3.get("ok", false)) and FileAccess.file_exists(JSON_PATH) and bool(sr3.get("sav_ok", false)),
		".sav 读档后可正常重新存档（重建 JSON 与伴随 .sav）")
	ow2.queue_free()
	await process_frame
	# system_import_sav 落成 JSON 槽位 2 + list_saves/has_valid_save
	_clear_engine_metas()
	var ow3 := _spawn_ow()
	await process_frame
	await process_frame
	var imp_res: Dictionary = ow3.call("system_import_sav", "/tmp/hoenn_sav_test.sav", 2, JSON_PATH2)
	_check(bool(imp_res.get("ok", false)) and FileAccess.file_exists(JSON_PATH2)
		and str(imp_res.get("player_name", "")) == "MAY",
		"system_import_sav：原版 .sav 导入为项目 v2 JSON 槽位（MAY）")
	var exp_res: Dictionary = ow3.call("system_export_sav", 2, JSON_PATH2, "/tmp/hoenn_sav_test2.sav")
	_check(bool(exp_res.get("ok", false)) and FileAccess.file_exists("/tmp/hoenn_sav_test2.sav")
		and int(exp_res.get("bytes", 0)) == 0x20000,
		"system_export_sav：从 JSON 存档导出原版 .sav（128 KiB）")
	_check(GS.has_valid_save(JSON_PATH2) and GS.has_valid_save("/tmp/hoenn_sav_test2.sav"),
		"has_valid_save 同时识别 JSON 存档与 .sav 卡带")
	var ldir := "/tmp/hoenn_sav_list"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ldir))
	for lf in ["save_2.json", "save_2.sav", "save_2.json.bak", "save_3.sav", "save_3.json"]:
		if FileAccess.file_exists(ldir.path_join(lf)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(ldir.path_join(lf)))
	var ldoc: Dictionary = (GS.read_save(JSON_PATH2)["data"] as Dictionary).duplicate(true)
	GS.write_save(ldir.path_join("save_2.json"), ldoc)
	GS.write_sav_file(ldir.path_join("save_2.sav"), ldoc, {"counter": 1})
	GS.write_sav_file(ldir.path_join("save_3.sav"), ldoc, {"counter": 1})
	var listed: Array = GS.list_saves(ldir)
	var found2 := false
	var found3 := false
	for e in listed:
		if e is Dictionary and int((e as Dictionary).get("slot", -1)) == 2:
			found2 = bool((e as Dictionary).get("has_sav", false))
		if e is Dictionary and int((e as Dictionary).get("slot", -1)) == 3:
			found3 = bool((e as Dictionary).get("from_sav", false))
	_check(listed.size() == 2 and found2 and found3,
		"list_saves：JSON 槽附带 has_sav，仅 .sav 槽（save_3.sav）以 from_sav 纳入列表")
	for lf2 in ["save_2.json", "save_2.sav", "save_2.json.bak", "save_3.sav", "save_3.json"]:
		if FileAccess.file_exists(ldir.path_join(lf2)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(ldir.path_join(lf2)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ldir))
	ow3.queue_free()
	await process_frame
	_clean(JSON_PATH)
	_clean(JSON_PATH2)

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
	sb1_saved["trainer_hill_times"] = [123, 456, 789]
	sb1_saved["trainer_hill"] = {"timer": 321, "best_time": 654, "unk": 7}
	sb1_saved["gift_ribbons"] = [1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1]
	(doc["SaveBlock2"] as Dictionary)["gcn_link_flags"] = 0x0C0C0001
	# 对象事件 / 对象事件模板原字节 + 原版正常存档的 specialSaveWarpFlags=0（不强制 continue warp）
	var oe_bytes := PackedByteArray()
	oe_bytes.resize(0x240)
	for oei in range(0x240):
		oe_bytes[oei] = (oei * 7 + 3) & 0xFF
	var oet_bytes := PackedByteArray()
	oet_bytes.resize(0x600)
	for oeti in range(0x600):
		oet_bytes[oeti] = (oeti * 11 + 5) & 0xFF
	var oe_b64 := Marshalls.raw_to_base64(oe_bytes)
	var oet_b64 := Marshalls.raw_to_base64(oet_bytes)
	sb1_saved["object_events"] = oe_b64
	sb1_saved["object_event_templates"] = oet_b64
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
	# 对象事件 / 模板原字节 + specialSaveWarpFlags=0
	_check(int(sav[_phys(slot, 0, 0x09)]) == 0
		and int(sav[_phys(slot, 1, 0xA30)]) == 3 and int(sav[_phys(slot, 1, 0xA31)]) == 10
		and int(sav[_phys(slot, 1, 0xC70)]) == 5 and int(sav[_phys(slot, 1, 0xC71)]) == 16
		and int(sav[_phys(slot, 1, 0xC70 + 0x5FF)]) == ((0x5FF * 11 + 5) & 0xFF),
		"objectEvents@0xA30 / objectEventTemplates@0xC70 原字节落盘 + sf=0x00")
	# 解码往返
	var imp: Dictionary = SB.import_sav(sav)
	_check(bool(imp.get("ok", false)) and int(imp.get("frontier_bp", -1)) == 456
		and int(imp.get("pc_items", -1)) == 2 and int(imp.get("decorations", -1)) == 3
		and int(imp.get("berries", -1)) == 2 and int(imp.get("pokeblocks", -1)) == 2
		and int(imp.get("daycare_mons", -1)) == 2 and bool(imp.get("daycare_egg", false)),
		"import_sav 摘要：BP456 / PC2 / 装饰3 / 树果2 / 方块2 / 培育屋2+蛋")
	var idoc: Dictionary = imp["data"] as Dictionary
	var isb2: Dictionary = idoc["SaveBlock2"] as Dictionary
	var isb1: Dictionary = idoc["SaveBlock1"] as Dictionary
	var isys: Dictionary = isb1["systems"] as Dictionary
	var iopts: Dictionary = isb2["options"] as Dictionary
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
		and str(isb1.get("object_events", "")) == oe_b64
		and str(isb1.get("object_event_templates", "")) == oet_b64
		and not bool(((isb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", true))),
		"导入还原注册道具/联机记录/缎带/巡回者/训练家名册/山丘 + 对象事件/模板字节 + sf continue=false")
	# 回填 overworld VM 状态
	ow.call("_apply_save_document", idoc, 1, JSON_PATH, false)
	_check((vm.get("pc_items") as Dictionary).size() == 2
		and int((vm.get("pc_items") as Dictionary).get("ITEM_RARE_CANDY", 0)) == 4
		and (vm.get("decorations") as Dictionary).size() == 3
		and str((vm.get("decorations") as Dictionary).get("DECOR:95", "")) == "DECOR_AZURILL_DOLL",
		"_apply_save_document 回填 VM：pc_items 2 种 / decorations 3 件")
	_check(str(ow.get("_sav_object_events")) == oe_b64
		and str(ow.get("_sav_object_event_templates")) == oet_b64
		and str(ow.get("_sav_object_map")) == "LittlerootTown"
		and bool(ow.get("_continue_game_warp")) == false,
		"_apply_save_document 记录原版对象事件/模板、来源地图与 continue_game_warp=false")
	var pl: Dictionary = ow.call("_save_build_payload", 1) as Dictionary
	var pl_sb1: Dictionary = pl["SaveBlock1"] as Dictionary
	var pl_sb2: Dictionary = pl["SaveBlock2"] as Dictionary
	_check(str(pl_sb1.get("object_events", "")) == oe_b64
		and str(pl_sb1.get("object_event_templates", "")) == oet_b64
		and ((pl_sb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", true) == false),
		"_save_build_payload 同图保存保留原对象事件/模板与 continue_game_warp=false")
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

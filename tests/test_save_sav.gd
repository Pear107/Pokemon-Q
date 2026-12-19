extends SceneTree

## 原版加密 + GBA 卡带 .sav 互通专项回归：
##  1) 128 KiB 布局 / 32 扇区×0x1000 / 扇区页脚 id·checksum·signature·counter / 逻辑尺寸与校验和；
##  2) encryptionKey 生成与轮换、加密字段 XOR（money / coins / 背包数量 / gameStats / berryPowder /
##     宝可梦 48B secure 子结构按 personality%24 排列再 XOR (personality^otId)）；
##  3) 双槽轮转与备份槽、扇区损坏回退、坏档/空档/尺寸错误；
##  4) 导入还原（姓名/性别/ID/地图坐标/队伍/PC/背包/图鉴/旗标/变量/统计/殿堂扇区）；
##  5) 接入项目流程：system_save_game 同步写 .sav、主菜单 CONTINUE 识别 .sav 回退、system_load_sav/import_sav。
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

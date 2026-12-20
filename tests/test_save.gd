extends SceneTree

## 存档系统专项回归：v2 分区结构（SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame）、
## 校验和 / 备份回退 / 双槽式计数器、主菜单 CONTINUE / NEW GAME 启动流程、
## 主世界 F5 存档确认流程、通关（HallOfFame / GameClear / SetChampionSaveWarp）存档操作。
## 运行: godot --headless --path . --script tests/test_save.gd

const GS = preload("res://scripts/game_systems.gd")
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"
const BIRCH_SCENE := "res://scenes/birch_speech.tscn"

var _pass: int = 0
var _fail: int = 0

func _init() -> void:
	await _run()
	print("结果: %d PASS / %d FAIL" % [_pass, _fail])
	quit()

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", msg)

func _clean(path: String) -> void:
	for p in [path, path + ".bak", path + ".tmp", path.get_basename() + ".sav"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _spawn_ow(start_map: String = "") -> Node:
	var ow: Node = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", start_map)
	root.add_child(ow)
	return ow

func _clear_engine_metas() -> void:
	for m in ["overworld_gs", "overworld_vars", "overworld_flags", "overworld_bag", "overworld_money",
			"overworld_trainer_id", "overworld_post_battle_warp", "overworld_battle_resume",
			"battle_result", "battle_result_gs", "overworld_dynamic_warp", "overworld_start_map",
			"overworld_player_name", "overworld_player_gender", "overworld_return_map",
			"overworld_load_save", "show_main_menu"]:
		if Engine.has_meta(m):
			Engine.remove_meta(m)

func _main_menu_items() -> Array:
	return ["CONTINUE", "NEW GAME"]

func _run() -> void:
	await process_frame
	await _test_format_and_integrity()
	await _test_overworld_roundtrip_and_restart()
	await _test_save_menu()
	await _test_main_menu_startup()
	await _test_hall_of_fame_save()
	_clear_engine_metas()

# ---------------------------------------------------------------------------
# 1. 存档格式 / 校验和 / 备份回退 / 兼容 v1
# ---------------------------------------------------------------------------
func _test_format_and_integrity() -> void:
	var p := "/tmp/hoenn_save_unit.json"
	_clean(p)
	var payload := {"slot": 1, "player_name": "MAY", "map": "LittlerootTown", "x": 3, "y": 4, "dir": 3,
		"systems": GS.default_state()}
	var w1: Dictionary = GS.write_save(p, payload)
	_check(bool(w1.get("ok", false)) and int(w1.get("counter", -1)) == 1 and FileAccess.file_exists(p),
		"v2 写入：成功、counter=1、生成文件")
	var doc1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p)) as Dictionary
	_check(int(doc1.get("version", -1)) == 2 and str(doc1.get("magic", "")) == "HOENN_SAVE"
		and doc1.has("checksum") and int(doc1.get("checksum", -1)) == GS.save_checksum(doc1)
		and bool(w1.get("bytes", 0)) and int(w1.get("bytes", 0)) == FileAccess.get_file_as_bytes(p).size(),
		"v2 文件头：magic / version=2 / 原版口径 u16 校验和与文件字节数一致")
	_check(GS.save_checksum({"a": 1, "b": "x"}) == GS.save_checksum({"b": "x", "a": 1})
		and GS.save_checksum({"a": 1}) != GS.save_checksum({"a": 2}),
		"校验和按键排序稳定、内容变化时改变")
	var r1: Dictionary = GS.read_save(p)
	_check(bool(r1.get("ok", false)) and str(((r1.get("data", {}) as Dictionary).get("player_name", ""))) == "MAY"
		and not bool(r1.get("from_backup", false)), "v2 读回成功（非备份）")
	# 第二次保存：counter 递增，旧主存档进 .bak
	payload["player_name"] = "BRENDAN"
	var w2: Dictionary = GS.write_save(p, payload)
	_check(bool(w2.get("ok", false)) and int(w2.get("counter", -1)) == 2
		and FileAccess.file_exists(p + ".bak"),
		"二次保存：counter=2，上一份有效主存档保留为 .bak")
	var rb: Dictionary = GS.read_save(p + ".bak")
	_check(bool(rb.get("ok", false)) and int(((rb.get("data", {}) as Dictionary).get("counter", 0))) == 1
		and str(((rb.get("data", {}) as Dictionary).get("player_name", ""))) == "MAY",
		".bak 内容为上一份存档（counter=1 / MAY）")
	# 损坏主存档 → 自动回退 .bak
	var badf := FileAccess.open(p, FileAccess.WRITE)
	badf.store_string(JSON.stringify({"magic": "HOENN_SAVE", "version": 2, "checksum": 999, "player_name": "BAD"}))
	badf.close()
	var rfb: Dictionary = GS.read_save(p)
	_check(bool(rfb.get("ok", false)) and bool(rfb.get("from_backup", false))
		and str(rfb.get("fallback_error", "")) == "bad_checksum"
		and str(((rfb.get("data", {}) as Dictionary).get("player_name", ""))) == "MAY",
		"主存档校验失败时 read_save 自动回退 .bak 并标记 from_backup")
	# 校验和被篡改 → 判为坏档（无 .bak 时直接失败）
	_check(GS.delete_save(p) and not FileAccess.file_exists(p) and not FileAccess.file_exists(p + ".bak")
		and not FileAccess.file_exists(p + ".tmp"), "delete_save 同时清理主存档 / .bak / .tmp")
	var tamper := {"magic": "HOENN_SAVE", "version": 2, "slot": 1, "checksum": 12345, "x": 1}
	var tf := FileAccess.open(p, FileAccess.WRITE)
	tf.store_string(JSON.stringify(tamper))
	tf.close()
	_check(str(GS.read_save(p).get("error", "")) == "bad_checksum", "校验和不匹配返回 bad_checksum")
	_clean(p)
	# v1 兼容
	var v1 := {"magic": "HOENN_SAVE", "version": 1, "slot": 2, "player_name": "OLD", "map": "PetalburgCity"}
	var vf := FileAccess.open(p, FileAccess.WRITE)
	vf.store_string(JSON.stringify(v1))
	vf.close()
	var rv1: Dictionary = GS.read_save(p)
	_check(bool(rv1.get("ok", false)) and str(((rv1.get("data", {}) as Dictionary).get("player_name", ""))) == "OLD",
		"v1 旧存档（无 checksum）仍可读取兼容")
	_clean(p)

# ---------------------------------------------------------------------------
# 2. 主世界存档分区结构 + 重启（新实例/清空 Engine meta）读取恢复
# ---------------------------------------------------------------------------
func _test_overworld_roundtrip_and_restart() -> void:
	var sp := "/tmp/hoenn_save_roundtrip.json"
	_clean(sp)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x5A3C, "map": "LittlerootTown", "x": 10, "y": 8, "dir": 2})
	ow.call("step_frames", 20)
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("set_var", "VAR_SAVE_TEST", 777)
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", true)
	ow.call("system_gain_mon", "TORCHIC", 8, {"source": "starter"})
	ow.call("system_gain_mon", "PIKACHU", 12, {"source": "wild"})
	ow.call("system_mark_pokedex_seen", "ZIGZAGOON")
	var vm: Object = ow.get("_vm") as Object
	(vm.get("bag") as Dictionary)["ITEM_POTION"] = 7
	vm.set("money", 4567)
	ow.set("starter_choice", 1)
	var gs: Dictionary = ow.get("_gs") as Dictionary
	GS.pc_add_mon(gs, {"species": "ZIGZAGOON", "level": 7, "ot_id": 0x220D5A3C})
	var pc_before: int = GS.pc_count(gs)
	ow.call("_vm_special_set_champion_savewarp", vm)
	ow.call("step_frames", 150)
	var pt_before: Dictionary = GS.play_time_values(gs)
	var rng_before: int = int((ow.get("_gs_rng") as RandomNumberGenerator).state)
	var sr: Dictionary = ow.call("system_save_game", 1, sp)
	_check(bool(sr.get("ok", false)) and int(sr.get("counter", -1)) == 1 and FileAccess.file_exists(sp),
		"主世界 system_save_game 写入成功（counter=1）")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sp)) as Dictionary
	_check(int(doc.get("version", -1)) == 2 and doc.has("checksum")
		and int(doc.get("checksum", -1)) == GS.save_checksum(doc),
		"主世界存档为 v2 且校验和正确")
	var sb2: Dictionary = doc.get("SaveBlock2", {}) as Dictionary
	var sb1: Dictionary = doc.get("SaveBlock1", {}) as Dictionary
	var pst: Dictionary = doc.get("PokemonStorage", {}) as Dictionary
	var hof: Dictionary = doc.get("HallOfFame", {}) as Dictionary
	_check(sb2.has("player_name") and sb2.has("player_gender") and sb2.has("player_trainer_id")
		and (sb2.get("play_time") is Dictionary) and (sb2.get("pokedex") is Dictionary)
		and (sb2.get("special_save_warp_flags") is Dictionary) and sb2.has("rng_state"),
		"SaveBlock2 分区：姓名 / 性别 / 完整训练家 ID / 游戏时间 / 图鉴 / 特殊存档点 / RNG")
	_check(str(sb2.get("player_name", "")) == "MAY" and str(sb2.get("player_gender", "")) == "FEMALE"
		and int(sb2.get("player_trainer_id", 0)) == int(ow.get("player_trainer_id"))
		and bool((sb2.get("special_save_warp_flags") as Dictionary).get("champion_savewarp", false))
		and int(((sb2.get("play_time", {}) as Dictionary).get("seconds", 0))) == int(pt_before.get("seconds", -1)),
		"SaveBlock2 字段值：MAY / FEMALE / 完整 ID / champion_savewarp / 游戏秒数 %d" % int(pt_before.get("seconds", 0)))
	_check((sb2.get("pokedex", {}) as Dictionary).get("owned", {}) is Dictionary
		and ((sb2.get("pokedex", {}) as Dictionary).get("owned", {}) as Dictionary).has("TORCHIC"),
		"SaveBlock2.pokedex 记录 owned（TORCHIC）")
	_check(sb1.has("map") and sb1.has("x") and sb1.has("y") and sb1.has("dir")
		and (sb1.get("vars") is Dictionary) and (sb1.get("flags") is Dictionary)
		and (sb1.get("party") is Array) and (sb1.get("bag") is Dictionary)
		and sb1.has("money") and sb1.has("starter_choice") and (sb1.get("systems") is Dictionary)
		and not (sb1.get("systems") as Dictionary).has("pokedex")
		and not (sb1.get("systems") as Dictionary).has("pc"),
		"SaveBlock1 分区：地图坐标朝向 / vars / flags / party / bag / money / starter_choice / systems（不含 pokedex、pc）")
	_check(str(sb1.get("map", "")) == "LittlerootTown" and int(sb1.get("x", -1)) == 10
		and int(sb1.get("y", -1)) == 8 and int(sb1.get("dir", -1)) == 2
		and int(sb1.get("money", -1)) == 4567 and int(sb1.get("starter_choice", -1)) == 1
		and int((sb1.get("vars") as Dictionary).get("VAR_SAVE_TEST", 0)) == 777,
		"SaveBlock1 字段值：LittlerootTown (10,8) dir=2 / ¥4567 / starter_choice=1 / VAR_SAVE_TEST=777")
	_check((pst.get("boxes") is Array) and (pst.get("boxes") as Array).size() == 14
		and pst.has("current_box") and (hof.get("records") is Dictionary)
		and bool(hof.get("flag_game_clear", true)) == false,
		"PokemonStorage 14 箱 + current_box；HallOfFame 记录通关标记（未通关=false）")
	_check(int(doc.get("player_trainer_id", 0)) == int(ow.get("player_trainer_id"))
		and (doc.get("systems") as Dictionary).has("pokedex"),
		"顶层保留兼容镜像键 player_trainer_id / systems.pokedex")
	ow.queue_free()
	await process_frame

	# 模拟进程重启：清空全部 Engine meta，创建全新主世界并通过 overworld_load_save 启动
	_clear_engine_metas()
	Engine.set_meta("overworld_load_save", {"slot": 1, "path": sp})
	var ow2 := _spawn_ow()
	await process_frame
	await process_frame
	ow2.call("step_frames", 20)
	var tc2: Dictionary = ow2.call("get_trainer_card_state")
	var pd2: Dictionary = ow2.call("get_pokedex_state")
	var party2: Array = ow2.call("get_player_party") as Array
	var gs2: Dictionary = ow2.get("_gs") as Dictionary
	var vm2: Object = ow2.get("_vm") as Object
	var pt2: Dictionary = GS.play_time_values(gs2)
	_check(not Engine.has_meta("overworld_load_save") and str(ow2.call("get_current_map_name")) == "LittlerootTown"
		and (ow2.get("_ptile") as Vector2i) == Vector2i(10, 8) and int(ow2.get("_pdir")) == 2,
		"重启后 overworld_load_save 启动：落点 LittlerootTown (10,8) 朝南")
	_check(int(ow2.get("player_trainer_id")) == int(tc2.get("trainer_id_full", -1))
		and int(ow2.get("player_trainer_id")) == int(doc.get("player_trainer_id", 0))
		and int(tc2.get("trainer_id", -1)) == 0x5A3C and str(tc2.get("name", "")) == "MAY"
		and str(tc2.get("gender", "")) == "FEMALE",
		"重启后恢复：完整训练家 ID / 卡面 IDNo.%05d / 姓名 MAY / 性别 FEMALE" % int(tc2.get("trainer_id", 0)))
	_check(int((ow2.call("get_vars") as Dictionary).get("VAR_SAVE_TEST", 0)) == 777
		and bool((ow2.call("get_flags") as Dictionary).get("FLAG_SYS_POKEDEX_GET", false))
		and int(vm2.get("money")) == 4567 and int((vm2.get("bag") as Dictionary).get("ITEM_POTION", 0)) == 7
		and party2.size() == 2 and str((party2[0] as Dictionary).get("species", "")) == "TORCHIC"
		and str((party2[1] as Dictionary).get("species", "")) == "PIKACHU",
		"重启后恢复：VAR_SAVE_TEST=777 / 图鉴旗标 / 金钱 4567 / 背包 ITEM_POTION=7 / 队伍 TORCHIC+PIKACHU")
	_check(int(pd2.get("hoenn_seen", -1)) == 3 and int(pd2.get("hoenn_own", -1)) == 2
		and int(pd2.get("national_own", -1)) == 2 and int(GS.pc_count(gs2)) == pc_before
		and int(ow2.get("starter_choice")) == 1 and bool(ow2.get("_champion_savewarp")),
		"重启后恢复：图鉴 seen/own / PC %d 只 / starter_choice=1 / 冠军存档点" % pc_before)
	_check(int(pt2.get("seconds", -1)) >= int(pt_before.get("seconds", -1))
		and int(pt2.get("seconds", -1)) <= int(pt_before.get("seconds", 0)) + 2
		and int((ow2.get("_gs_rng") as RandomNumberGenerator).state) == rng_before
		and int(((sb2.get("play_time", {}) as Dictionary).get("seconds", -1))) == int(pt_before.get("seconds", -2)),
		"重启后恢复：游戏时间秒数（存档 %d → 读档 %d）/ RNG state 精确恢复" % [int(pt_before.get("seconds", 0)), int(pt2.get("seconds", 0))])
	ow2.queue_free()
	await process_frame
	_clean(sp)

# ---------------------------------------------------------------------------
# 3. 主世界 F5 存档确认框流程
# ---------------------------------------------------------------------------
func _test_save_menu() -> void:
	var sp := "/tmp/hoenn_save_menu.json"
	_clean(sp)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x7777, "map": "LittlerootTown", "x": 5, "y": 6, "dir": 2})
	ow.call("step_frames", 20)
	ow.set("save_menu_path_override", sp)
	ow.set("player_name", "BRENDAN")
	ow.set("use_input", true)
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_F5
	ow.call("_unhandled_input", ev)
	_check(bool(ow.call("is_save_menu_open")) and int((ow.call("get_save_menu_state") as Dictionary).get("cursor", -1)) == 0,
		"按 F5 打开存档确认框（Would you like to save the game? 光标默认 YES）")
	ow.call("save_menu_move", 1)
	_check(int((ow.call("get_save_menu_state") as Dictionary).get("cursor", -1)) == 1, "下键把光标移到 NO")
	var cres: Dictionary = ow.call("save_menu_confirm")
	_check(not bool(cres.get("ok", true)) and str(cres.get("error", "")) == "cancelled"
		and not bool(ow.call("is_save_menu_open")) and not FileAccess.file_exists(sp),
		"光标在 NO 时确认：取消存档、不写文件")
	ev = InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_F5
	ow.call("_unhandled_input", ev)
	ow.call("save_menu_confirm")
	var st: Dictionary = ow.call("get_save_menu_state") as Dictionary
	_check(FileAccess.file_exists(sp) and not bool(ow.call("is_save_menu_open"))
		and str(st.get("result_text", "")) == "BRENDAN saved the game."
		and int(st.get("result_frames", 0)) > 0,
		"光标在 YES 时确认：写入存档并显示“BRENDAN saved the game.”提示")
	ow.call("step_frames", 121)
	_check(int((ow.call("get_save_menu_state") as Dictionary).get("result_frames", -1)) == 0,
		"存档结果提示 120 帧后自动消失")
	ow.set("_dialog_open", true)
	_check(not bool(ow.call("open_save_menu")), "对话打开时禁止打开存档菜单")
	ow.set("_dialog_open", false)
	ow.set("use_input", false)
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sp)) as Dictionary
	_check(int(doc.get("version", -1)) == 2 and int(doc.get("slot", -1)) == 1
		and str((doc.get("SaveBlock1", {}) as Dictionary).get("map", "")) == "LittlerootTown",
		"存档菜单写入 v2 分区文件（slot=1 / 当前地图）")
	ow.queue_free()
	await process_frame
	_clean(sp)

# ---------------------------------------------------------------------------
# 4. 启动流程：标题后主菜单 CONTINUE / NEW GAME
# ---------------------------------------------------------------------------
func _test_main_menu_startup() -> void:
	var sp := "/tmp/hoenn_save_menu_start.json"
	_clean(sp)
	# 先造一份有效存档（MAY / LittlerootTown (10,8)）
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x2468, "map": "LittlerootTown", "x": 10, "y": 8, "dir": 3})
	ow.call("step_frames", 10)
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("set_var", "VAR_SAVE_TEST", 888)
	ow.call("system_save_game", 1, sp)
	ow.queue_free()
	await process_frame
	_clear_engine_metas()

	# 存在存档 → 主菜单显示 CONTINUE / NEW GAME；淡入后 CONFIRM → 切到 overworld 读档
	Engine.set_meta("show_main_menu", true)
	var bs: Node = (load(BIRCH_SCENE) as PackedScene).instantiate()
	bs.set("change_scene_on_start", false)
	bs.set("save_path_override", sp)
	root.add_child(bs)
	await process_frame
	bs.set_process(false)
	_check(str(bs.call("get_stage")) == "menu"
		and str(bs.call("get_main_menu_items")) == str(["CONTINUE", "NEW GAME"])
		and int((bs.call("get_main_menu_state") as Dictionary).get("cursor", -1)) == 0,
		"标题后主菜单：存在存档时显示 CONTINUE / NEW GAME（光标默认 CONTINUE）")
	var bgc: Color = bs.call("get_main_menu_bg_color")
	_check(str((bs.call("get_main_menu_state") as Dictionary).get("bg_gender", "")) == "FEMALE"
		and bgc == Color8(255, 24, 173),
		"主菜单底色随存档性别：女存档 → 粉 RGB(31,3,21)（实际 %s）" % str(bgc))
	bs.call("step_frames", 30)
	bs.call("move_main_menu", 1)
	_check(int((bs.call("get_main_menu_state") as Dictionary).get("cursor", -1)) == 1, "主菜单下键移到 NEW GAME")
	bs.call("move_main_menu", 1)
	_check(int((bs.call("get_main_menu_state") as Dictionary).get("cursor", -1)) == 0, "主菜单继续下键回卷到 CONTINUE")
	bs.call("confirm_main_menu")
	var cont_meta = Engine.get_meta("overworld_load_save", {})
	_check(str(bs.call("get_stage")) == "done" and bool(bs.call("is_scene_switch_scheduled"))
		and cont_meta is Dictionary and int((cont_meta as Dictionary).get("slot", -1)) == 1
		and str((cont_meta as Dictionary).get("path", "")) == sp,
		"主菜单 CONTINUE：写入 overworld_load_save（slot=1 / path）并调度进入主世界")
	bs.queue_free()
	await process_frame

	# 主世界消费 CONTINUE 元数据并读档
	var ow2 := _spawn_ow()
	await process_frame
	await process_frame
	ow2.call("step_frames", 20)
	_check(not Engine.has_meta("overworld_load_save") and str(ow2.call("get_current_map_name")) == "LittlerootTown"
		and int((ow2.call("get_vars") as Dictionary).get("VAR_SAVE_TEST", 0)) == 888
		and str((ow2.call("get_trainer_card_state") as Dictionary).get("name", "")) == "MAY",
		"主世界 _ready 消费 overworld_load_save：读档落回 LittlerootTown / VAR_SAVE_TEST=888 / MAY")
	ow2.queue_free()
	await process_frame

	# 无存档 → 主菜单仅 NEW GAME；确认后进入新游戏开场（不设置读档 meta）
	_clear_engine_metas()
	var missing := "/tmp/hoenn_save_no_such.json"
	_clean(missing)
	Engine.set_meta("show_main_menu", true)
	var bs2: Node = (load(BIRCH_SCENE) as PackedScene).instantiate()
	bs2.set("change_scene_on_start", false)
	bs2.set("save_path_override", missing)
	root.add_child(bs2)
	await process_frame
	bs2.set_process(false)
	_check(str(bs2.call("get_stage")) == "menu"
		and str(bs2.call("get_main_menu_items")) == str(["NEW GAME"]),
		"主菜单：无存档时仅显示 NEW GAME")
	var bgc2: Color = bs2.call("get_main_menu_bg_color")
	_check(str((bs2.call("get_main_menu_state") as Dictionary).get("bg_gender", "")) == "MALE"
		and bgc2 == Color8(33, 132, 255),
		"主菜单底色无存档默认男：蓝 RGB(4,16,31)（实际 %s）" % str(bgc2))
	bs2.call("step_frames", 30)
	bs2.call("confirm_main_menu")
	_check(str(bs2.call("get_stage")) == "intro" and not Engine.has_meta("overworld_load_save"),
		"主菜单 NEW GAME：进入小田卷新游戏开场 intro（不触发读档）")
	bs2.queue_free()
	await process_frame

	# 直接实例化（无 show_main_menu 元数据）保持原流程：初始 intro
	var bs3: Node = (load(BIRCH_SCENE) as PackedScene).instantiate()
	bs3.set("change_scene_on_start", false)
	root.add_child(bs3)
	await process_frame
	bs3.set_process(false)
	_check(str(bs3.call("get_stage")) == "intro", "直接进入小田卷开场（无主菜单元数据）仍从 intro 开始（向后兼容）")
	bs3.queue_free()
	await process_frame
	_clean(sp)

# ---------------------------------------------------------------------------
# 5. 通关流程对存档的操作（SetChampionSaveWarp / GameClear 自动存档 / 读档）
# ---------------------------------------------------------------------------
func _test_hall_of_fame_save() -> void:
	var sp := "/tmp/hoenn_save_hof.json"
	_clean(sp)
	_clear_engine_metas()
	var ow := _spawn_ow()
	await process_frame
	await process_frame
	ow.call("system_new_game", {"trainer_id_low": 0x1357, "map": "LittlerootTown", "x": 6, "y": 5, "dir": 2})
	ow.call("step_frames", 10)
	ow.call("system_gain_mon", "BLAZIKEN", 60, {"source": "starter"})
	var vm: Object = ow.get("_vm") as Object
	ow.call("_vm_special_set_champion_savewarp", vm)
	ow.set("save_auto_path_override", sp)
	ow.set("auto_save_on_hof", true)
	ow.set("change_scene_on_close", true)
	ow.call("_vm_special_game_clear", vm)
	ow.set("change_scene_on_close", false)
	_check(FileAccess.file_exists(sp), "通关（GameClear）在真实运行链路自动写入存档（HallOfFame 保存）")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sp)) as Dictionary
	var sb2: Dictionary = doc.get("SaveBlock2", {}) as Dictionary
	var sb1: Dictionary = doc.get("SaveBlock1", {}) as Dictionary
	var cw: Dictionary = sb1.get("continue_game_warp", {}) as Dictionary
	var hof: Dictionary = doc.get("HallOfFame", {}) as Dictionary
	var recs: Dictionary = (hof.get("records", {}) as Dictionary)
	_check(int(doc.get("version", -1)) == 2 and int(doc.get("checksum", -1)) == GS.save_checksum(doc)
		and bool(((sb2.get("special_save_warp_flags", {}) as Dictionary).get("champion_savewarp", false)))
		and bool(((sb2.get("special_save_warp_flags", {}) as Dictionary).get("continue_game_warp", false)))
		and bool(hof.get("flag_game_clear", false)) and bool(recs.get("game_clear", false))
		and int(recs.get("game_clear_count", 0)) == 1 and int(recs.get("champion_ribbons", 0)) == 1,
		"通关存档内容：v2 校验 / champion_savewarp / continue_game_warp / HallOfFame.flag_game_clear / records（clear=1, ribbons=1）")
	_check(str(cw.get("map", "")) == "LittlerootTown_BrendansHouse_2F" and int(cw.get("x", -1)) == 4 and int(cw.get("y", -1)) == 2
		and sb1.has("last_heal_location"),
		"通关存档写入 continue_game_warp=自家 2F (4,2)（男）与 last_heal_location")
	var party_arr: Array = (doc.get("SaveBlock1", {}) as Dictionary).get("party", []) as Array
	var has_rib := party_arr.size() == 1 and ((party_arr[0] as Dictionary).get("ribbons", []) as Array).has("CHAMPION_RIBBON")
	_check(has_rib, "通关存档队伍已带 CHAMPION_RIBBON")
	ow.queue_free()
	await process_frame

	# 重启后读档验证通关状态
	_clear_engine_metas()
	Engine.set_meta("overworld_load_save", {"slot": 1, "path": sp})
	var ow2 := _spawn_ow()
	await process_frame
	await process_frame
	ow2.call("step_frames", 20)
	var flags2: Dictionary = ow2.call("get_flags") as Dictionary
	var tc2: Dictionary = ow2.call("get_trainer_card_state") as Dictionary
	var recs2: Dictionary = ((ow2.get("_gs") as Dictionary).get("records", {}) as Dictionary)
	var party2: Array = ow2.call("get_player_party") as Array
	_check(bool(flags2.get("FLAG_SYS_GAME_CLEAR", false)) and bool(flags2.get("FLAG_SYS_RIBBON_GET", false))
		and bool(ow2.get("_champion_savewarp")) and bool(recs2.get("game_clear", false))
		and int(recs2.get("champion_ribbons", 0)) == 1
		and party2.size() == 1 and ((party2[0] as Dictionary).get("ribbons", []) as Array).has("CHAMPION_RIBBON")
		and int(tc2.get("badges", -1)) == 0,
		"通关存档重启读档：FLAG_SYS_GAME_CLEAR / FLAG_SYS_RIBBON_GET / 冠军存档点 / records / 冠军缎带保留")
	_check(str(ow2.call("get_current_map_name")) == "LittlerootTown_BrendansHouse_2F" and ow2.call("get_player_tile") == Vector2i(4, 2)
		and not bool(ow2.get("_continue_game_warp")) and str(ow2.get("_continue_warp_map")) == "",
		"通关后 CONTINUE 读档按继续 warp 落自家 2F (4,2)，并消费清空继续点")
	# 继续点消费后再存档不得残留旧 continueGameWarp
	var sp_after := "/tmp/hoenn_save_hof_after.json"
	_clean(sp_after)
	ow2.call("system_save_game", 2, sp_after)
	if not FileAccess.file_exists(sp_after):
		await process_frame
		ow2.call("system_save_game", 2, sp_after)
	if FileAccess.file_exists(sp_after):
		var doc_after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sp_after)) as Dictionary
		var cw_after: Dictionary = ((doc_after.get("SaveBlock1", {}) as Dictionary).get("continue_game_warp", {}) as Dictionary)
		_check(str(cw_after.get("map", "x")) == "", "继续 warp 消费后再存档 continue_game_warp.map 为空（不残留）")
	else:
		_check(false, "继续 warp 消费后再存档应成功落盘")
	_clean(sp_after)
	ow2.queue_free()
	await process_frame

	# 女性通关：继续 warp 指向主角家 MaysHouse 2F (4,2)
	var spf := "/tmp/hoenn_save_hof_f.json"
	_clean(spf)
	_clear_engine_metas()
	var owf := _spawn_ow()
	await process_frame
	await process_frame
	owf.set("player_gender", "FEMALE")
	owf.call("system_new_game", {"trainer_id_low": 0x2468, "map": "LittlerootTown", "x": 6, "y": 5, "dir": 2})
	owf.call("step_frames", 10)
	owf.call("system_gain_mon", "BLAZIKEN", 60, {"source": "starter"})
	owf.set("save_auto_path_override", spf)
	owf.set("auto_save_on_hof", true)
	owf.set("change_scene_on_close", true)
	owf.call("_vm_special_game_clear", owf.get("_vm") as Object)
	owf.set("change_scene_on_close", false)
	var docf: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(spf)) as Dictionary
	var cwf: Dictionary = ((docf.get("SaveBlock1", {}) as Dictionary).get("continue_game_warp", {}) as Dictionary)
	_check(FileAccess.file_exists(spf) and str(cwf.get("map", "")) == "LittlerootTown_MaysHouse_2F"
		and int(cwf.get("x", -1)) == 4 and int(cwf.get("y", -1)) == 2,
		"女性通关存档 continue_game_warp=主角家 MaysHouse 2F (4,2)")
	owf.queue_free()
	await process_frame
	_clean(spf)
	_clean(sp)

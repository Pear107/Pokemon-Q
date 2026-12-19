extends SceneTree

## 跨进程重启读档验证（两个独立 Godot 进程）：
##   godot --headless --path . --script tests/test_save_restart.gd -- write
##   godot --headless --path . --script tests/test_save_restart.gd -- read
## write：经 overworld_new_game 正常新游戏链路创建档案 → 游玩状态 → 存档到 /tmp/hoenn_restart_save.json
## read ：全新进程经 标题主菜单（show_main_menu）→ CONTINUE → overworld_load_save → 恢复并断言全部状态

const GS = preload("res://scripts/game_systems.gd")
const SAVE_PATH := "/tmp/hoenn_restart_save.json"
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"
const BIRCH_SCENE := "res://scenes/birch_speech.tscn"
const LOW_ID := 0x4E2D

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("  OK   ", msg)
	else:
		_fail += 1
		print("  FAIL ", msg)

func _clean() -> void:
	for p in [SAVE_PATH, SAVE_PATH + ".bak", SAVE_PATH + ".tmp", SAVE_PATH.get_basename() + ".sav"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := str(args[0]) if args.size() > 0 else ""
	await process_frame
	await process_frame
	if mode == "write":
		await _phase_write()
	elif mode == "read":
		await _phase_read()
	else:
		print("usage: -- write|read")
		quit(2)
		return
	print("PHASE %s: %d PASS / %d FAIL" % [mode.to_upper(), _pass, _fail])
	quit(0 if _fail == 0 else 1)

func _phase_write() -> void:
	_clean()
	for m in ["overworld_gs", "overworld_vars", "overworld_flags", "overworld_bag", "overworld_money",
			"overworld_trainer_id", "battle_result", "battle_result_gs", "overworld_load_save", "show_main_menu"]:
		if Engine.has_meta(m):
			Engine.remove_meta(m)
	# 正常新游戏链路：标题 → 开场 → overworld 通过 overworld_new_game 触发 NewGameInitData
	Engine.set_meta("overworld_new_game", {"trainer_id_low": 0x4E2D, "map": "LittlerootTown", "x": 10, "y": 8, "dir": 2})
	var ow: Node = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 15)
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", true)
	ow.call("set_var", "VAR_RESTART_TEST", 4242)
	ow.call("system_gain_mon", "MUDKIP", 9, {"source": "starter"})
	ow.call("system_gain_mon", "RALTS", 7, {"source": "wild"})
	ow.call("system_mark_pokedex_seen", "POOCHYENA")
	var vm: Object = ow.get("_vm") as Object
	(vm.get("bag") as Dictionary)["ITEM_SUPER_POTION"] = 3
	vm.set("money", 6789)
	var gs: Dictionary = ow.get("_gs") as Dictionary
	GS.pc_add_mon(gs, {"species": "ZIGZAGOON", "level": 4, "ot_id": 0x220D4E2D})
	ow.call("_vm_special_set_champion_savewarp", vm)
	ow.call("step_frames", 65)
	var sr: Dictionary = ow.call("system_save_game", 1, SAVE_PATH)
	_check(bool(sr.get("ok", false)) and int(sr.get("counter", -1)) == 1 and FileAccess.file_exists(SAVE_PATH),
		"write 进程：system_save_game 成功（counter=1）")
	var exp_full := int(GS.generate_trainer_id(LOW_ID).get("full", 0))
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown" and int(ow.get("player_trainer_id")) == exp_full
		and str(ow.get("player_name")) == "MAY" and int(vm.get("money")) == 6789,
		"write 进程：ID 0x%08X / MAY / ¥6789 已写入（map=LittlerootTown）" % exp_full)
	ow.queue_free()
	await process_frame

func _phase_read() -> void:
	_check(FileAccess.file_exists(SAVE_PATH), "全新进程可见磁盘存档文件")
	# 主菜单（标题后）：读取存档列表并选择 CONTINUE
	Engine.set_meta("show_main_menu", true)
	var bs: Node = (load(BIRCH_SCENE) as PackedScene).instantiate()
	bs.set("change_scene_on_start", false)
	bs.set("save_path_override", SAVE_PATH)
	root.add_child(bs)
	await process_frame
	bs.set_process(false)
	bs.call("step_frames", 30)
	var items: Array = bs.call("get_main_menu_items") as Array
	_check(str(bs.call("get_stage")) == "menu" and items.has("CONTINUE") and items.has("NEW GAME"),
		"read 进程：主菜单检测到磁盘存档并显示 CONTINUE / NEW GAME")
	bs.call("confirm_main_menu")
	var meta = Engine.get_meta("overworld_load_save", {})
	_check(meta is Dictionary and str((meta as Dictionary).get("path", "")) == SAVE_PATH,
		"read 进程：CONTINUE 设置 overworld_load_save → %s" % SAVE_PATH)
	bs.queue_free()
	await process_frame
	# 主世界 _ready 读取存档并进入原地图
	var ow: Node = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 20)
	var tc: Dictionary = ow.call("get_trainer_card_state")
	var pd: Dictionary = ow.call("get_pokedex_state")
	var party: Array = ow.call("get_player_party") as Array
	var gs: Dictionary = ow.get("_gs") as Dictionary
	var vm: Object = ow.get("_vm") as Object
	_check(not Engine.has_meta("overworld_load_save") and str(ow.call("get_current_map_name")) == "LittlerootTown"
		and (ow.get("_ptile") as Vector2i) == Vector2i(10, 8) and int(ow.get("_pdir")) == 2,
		"read 进程：新进程读档落点 LittlerootTown (10,8) dir=2")
	var exp_full2 := int(GS.generate_trainer_id(LOW_ID).get("full", 0))
	_check(int(ow.get("player_trainer_id")) == exp_full2 and int(tc.get("trainer_id", -1)) == LOW_ID
		and str(tc.get("name", "")) == "MAY" and str(tc.get("gender", "")) == "FEMALE",
		"read 进程：完整训练家 ID 0x%08X / 卡面 IDNo.%05d / MAY / FEMALE" % [int(ow.get("player_trainer_id")), int(tc.get("trainer_id", 0))])
	_check(int((ow.call("get_vars") as Dictionary).get("VAR_RESTART_TEST", 0)) == 4242
		and bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_POKEDEX_GET", false))
		and int(vm.get("money")) == 6789
		and int((vm.get("bag") as Dictionary).get("ITEM_SUPER_POTION", 0)) == 3
		and party.size() == 2 and str((party[0] as Dictionary).get("species", "")) == "MUDKIP"
		and str((party[1] as Dictionary).get("species", "")) == "RALTS",
		"read 进程：VAR_RESTART_TEST=4242 / 图鉴旗标 / ¥6789 / ITEM_SUPER_POTION=3 / 队伍 MUDKIP+RALTS")
	_check(int(pd.get("hoenn_seen", -1)) == 3 and int(pd.get("hoenn_own", -1)) == 2
		and int(GS.pc_count(gs)) == 1 and bool(ow.get("_champion_savewarp")),
		"read 进程：图鉴 seen=3 own=2 / PC 1 只 / 冠军存档点恢复")
	ow.queue_free()
	await process_frame

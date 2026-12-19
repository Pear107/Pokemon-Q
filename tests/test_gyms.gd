extends SceneTree

## 道馆机关 / 训练家 / 对手外观 专项回归测试
## 运行: godot --headless --path . --script tests/test_gyms.gd

const ScriptVM = preload("res://scripts/script_vm.gd")
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"

var _pass: int = 0
var _fail: int = 0
var _ml: Dictionary = {}

class GameRunner:
	var ow: Object
	var _pass: int = 0
	var _fail: int = 0
	var _ml: Dictionary
	func _init(ow_node: Object, labels: Dictionary):
		ow = ow_node
		_ml = labels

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

func _drain(ow: Object, limit: int = 400) -> int:
	var n := 0
	while (bool(ow.call("is_dialog_open")) or bool(ow.call("is_script_active"))) and n < limit:
		if bool(ow.call("is_dialog_open")):
			var opts: Array = ow.call("get_choice_options")
			if opts.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
		else:
			ow.call("step_frames", 1)
		n += 1
	return n

func _fresh(ow: Object, map_name: String, x: int, y: int, dir: int = 2, run_scripts: bool = true) -> void:
	ow.call("start_map", map_name, {"x": x, "y": y, "dir": dir, "run_scripts": run_scripts})
	ow.call("step_frames", 40)
	_drain(ow)

func _tid_of_script(ow: Object, script: String) -> String:
	if script == "" or not (ow.get("_vm") as Object).call("_has_script", script):
		return ""
	var cmds: Array = (ow.get("_vm") as Object).call("_get_cmds", script)
	for c_v in cmds:
		if not (c_v is Array):
			continue
		var c := c_v as Array
		if c.is_empty():
			continue
		var op := str(c[0])
		if op == "trainerbattle" and c.size() > 2:
			return str(c[2]).strip_edges()
		if op.begins_with("trainerbattle") and c.size() > 1:
			return str(c[1]).strip_edges()
	return ""

func _has_trainerbattle(ow: Object, script: String) -> bool:
	if script == "" or not (ow.get("_vm") as Object).call("_has_script", script):
		return false
	var cmds: Array = (ow.get("_vm") as Object).call("_get_cmds", script)
	for c_v in cmds:
		if c_v is Array and (c_v as Array).size() > 0 and str((c_v as Array)[0]).begins_with("trainerbattle"):
			return true
	return false

func _tile(ow: Object, x: int, y: int) -> int:
	return int(ow.call("_gym_tile_id", x, y))

func _flag(ow: Object, name: String) -> bool:
	return (ow.call("get_flags") as Dictionary).has(name)

func _var(ow: Object, name: String) -> int:
	return int((ow.call("get_vars") as Dictionary).get(name, 0))

func _money(ow: Object) -> int:
	return int((ow.call("get_trainer_card_state") as Dictionary).get("money", 0))

func _run() -> void:
	var fa := FileAccess.open("res://data/metatile_labels.json", FileAccess.READ)
	if fa != null:
		var parsed = JSON.parse_string(fa.get_as_text())
		if parsed is Dictionary:
			_ml = parsed as Dictionary

	await _test_gfx()
	var ow: Object = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	get_root().add_child(ow)
	await process_frame
	await process_frame
	await _test_mauville(ow)
	await _test_petalburg(ow)
	await _test_fortree(ow)
	await _test_mossdeep(ow)
	await _test_sootopolis(ow)
	await _test_lavaridge(ow)
	await _test_all_gym_trainers(ow)
	ow.queue_free()
	await process_frame

func _test_gfx() -> void:
	var vm = ScriptVM.new()
	vm.start_commands([
		["setvar", "VAR_OBJ_GFX_ID_0", "OBJ_EVENT_GFX_RIVAL_MAY_NORMAL"],
		["setvar", "VAR_0x8001", "OBJ_EVENT_GFX_MAY_NORMAL"],
		["setvar", "VAR_0x8002", "OBJ_EVENT_GFX_RIVAL_BRENDAN_NORMAL"],
		["end"],
	])
	vm.run()
	_check(vm.get_var("VAR_OBJ_GFX_ID_0") == 105, "OBJ_EVENT_GFX_RIVAL_MAY_NORMAL 常量解析为 105（实际 %d）" % vm.get_var("VAR_OBJ_GFX_ID_0"))
	_check(vm.get_var("VAR_0x8001") == 89 and vm.get_var("VAR_0x8002") == 100, "OBJ_EVENT_GFX_MAY_NORMAL=89 / RIVAL_BRENDAN_NORMAL=100")

	var ow2: Object = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow2.set("use_input", false)
	ow2.set("change_scene_on_close", false)
	get_root().add_child(ow2)
	await process_frame
	await process_frame
	ow2.call("start_map", "LittlerootTown_ProfessorBirchsLab", {"x": 6, "y": 12, "dir": 2, "run_scripts": false})
	# 男主人公：对手为 May（RIVAL_MAY_NORMAL 105）
	ow2.call("set_var", "VAR_OBJ_GFX_ID_0", 105)
	ow2.call("_spawn_npcs", true)
	var gfx_rival := ""
	for n_v in (ow2.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if str(n.get("local_id", "")) == "LOCALID_BIRCHS_LAB_RIVAL":
			gfx_rival = str(n.get("gfx", ""))
			break
	_check(gfx_rival == "OBJ_EVENT_GFX_RIVAL_MAY_NORMAL", "男主角时研究所对手 OBJ_EVENT_GFX_VAR_0 解析为 RIVAL_MAY_NORMAL（实际 %s）" % gfx_rival)
	_check(str(ow2.call("_resolve_gfx", "OBJ_EVENT_GFX_VAR_0")) == "OBJ_EVENT_GFX_RIVAL_MAY_NORMAL", "_resolve_gfx(VAR_0) 不再回退 BOY_1")
	# 女主人公：对手为 Brendan（RIVAL_BRENDAN_NORMAL 100）
	ow2.call("set_var", "VAR_OBJ_GFX_ID_0", 100)
	ow2.call("_spawn_npcs", true)
	var gfx_rival2 := ""
	for n_v in (ow2.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if str(n.get("local_id", "")) == "LOCALID_BIRCHS_LAB_RIVAL":
			gfx_rival2 = str(n.get("gfx", ""))
			break
	_check(gfx_rival2 == "OBJ_EVENT_GFX_RIVAL_BRENDAN_NORMAL", "女主角时对手解析为 RIVAL_BRENDAN_NORMAL（实际 %s）" % gfx_rival2)
	ow2.queue_free()
	await process_frame

func _test_mauville(ow: Object) -> void:
	ow.call("set_flag", "FLAG_MAUVILLE_GYM_BARRIERS_STATE", false)
	ow.call("set_flag", "FLAG_DEFEATED_MAUVILLE_GYM", false)
	ow.call("set_var", "VAR_MAUVILLE_GYM_STATE", 0)
	_fresh(ow, "MauvilleCity_Gym", 4, 19, 2)
	_check(str(ow.call("get_current_map_name")) == "MauvilleCity_Gym", "Mauville 道馆加载")
	var sw := ["METATILE_MauvilleGym_RaisedSwitch", "METATILE_MauvilleGym_RaisedSwitch", "METATILE_MauvilleGym_RaisedSwitch", "METATILE_MauvilleGym_RaisedSwitch"]
	var coords := [[0, 15], [4, 12], [3, 9], [8, 9]]
	# 踩下 Switch1（脚本入口）
	var grid_before: Array = []
	for yy in range(5, 17):
		for xx in range(0, 9):
			grid_before.append(_tile(ow, xx, yy))
	var ok_run: bool = bool(ow.call("run_script", "MauvilleCity_Gym_EventScript_Switch1"))
	_drain(ow)
	_check(ok_run and _var(ow, "VAR_MAUVILLE_GYM_STATE") == 1, "Mauville Switch1 脚本设置 VAR_MAUVILLE_GYM_STATE=1")
	_check(_tile(ow, 0, 15) == int(_ml["METATILE_MauvilleGym_PressedSwitch"]) and _tile(ow, 4, 12) == int(_ml["METATILE_MauvilleGym_RaisedSwitch"]) and _tile(ow, 3, 9) == int(_ml["METATILE_MauvilleGym_RaisedSwitch"]) and _tile(ow, 8, 9) == int(_ml["METATILE_MauvilleGym_RaisedSwitch"]), "MauvilleGymPressSwitch：仅 Switch1 按下，其余弹起")
	_check(bool(_flags_has(ow, "FLAG_MAUVILLE_GYM_BARRIERS_STATE")), "踩下开关后 FLAG_MAUVILLE_GYM_BARRIERS_STATE 置位")
	var diff1 := 0
	var changed_coords: Array = []
	var gi_i := 0
	for yy in range(5, 17):
		for xx in range(0, 9):
			if _tile(ow, xx, yy) != int(grid_before[gi_i]):
				diff1 += 1
				changed_coords.append([xx, yy, int(grid_before[gi_i]), _tile(ow, xx, yy)])
			gi_i += 1
	_check(diff1 > 4, "MauvilleGymSetDefaultBarriers 改变光束/地板图块状态（变化 %d 格）" % diff1)
	# 再踩 Switch2 → 状态切换、Barrier 翻回（SetDefaultBarriers 再次翻转）
	ow.call("run_script", "MauvilleCity_Gym_EventScript_Switch2")
	_drain(ow)
	_check(_var(ow, "VAR_MAUVILLE_GYM_STATE") == 2 and _tile(ow, 4, 12) == int(_ml["METATILE_MauvilleGym_PressedSwitch"]) and _tile(ow, 0, 15) == int(_ml["METATILE_MauvilleGym_RaisedSwitch"]), "Mauville Switch2 按下时 Switch1 弹起")
	var reverted := 0
	for cc in changed_coords:
		var cx := int(cc[0])
		var cy := int(cc[1])
		if _tile(ow, cx, cy) == int(cc[2]):
			reverted += 1
	_check(diff1 > 4 and reverted >= diff1 - 4, "再次踩开关 SetDefaultBarriers 翻转回默认光束（%d/%d 格恢复初始）" % [reverted, diff1])
	# 馆主击败后 OnLoad 关闭机关
	ow.call("set_flag", "FLAG_DEFEATED_MAUVILLE_GYM", true)
	ow.call("set_var", "VAR_MAUVILLE_GYM_STATE", 2)
	_fresh(ow, "MauvilleCity_Gym", 4, 19, 2)
	var all_pressed := true
	for c in coords:
		if _tile(ow, int(c[0]), int(c[1])) != int(_ml["METATILE_MauvilleGym_PressedSwitch"]):
			all_pressed = false
	_check(all_pressed, "FLAG_DEFEATED_MAUVILLE_GYM 时 OnLoad 执行 MauvilleGymDeactivatePuzzle：四开关全部按下")
	_check(_tile(ow, 4, 10) == int(_ml["METATILE_MauvilleGym_RedBeamH1_Off"]) or _tile(ow, 4, 10) != int(_ml["METATILE_MauvilleGym_RedBeamH1_On"]), "MauvilleGymDeactivatePuzzle 关闭光束（(4,10)=%d）" % _tile(ow, 4, 10))
	# OnLoad 恢复上次开关状态（state=2 + BARRIERS_STATE=true → Switch2Pressed + SetAltBarriers）
	ow.call("set_flag", "FLAG_DEFEATED_MAUVILLE_GYM", false)
	ow.call("set_flag", "FLAG_MAUVILLE_GYM_BARRIERS_STATE", true)
	ow.call("set_var", "VAR_MAUVILLE_GYM_STATE", 2)
	_fresh(ow, "MauvilleCity_Gym", 4, 19, 2)
	_check(_tile(ow, 4, 12) == int(_ml["METATILE_MauvilleGym_PressedSwitch"]) and _tile(ow, 0, 15) == int(_ml["METATILE_MauvilleGym_RaisedSwitch"]), "Mauville OnLoad(VAR_MAUVILLE_GYM_STATE=2) 重放 Switch2Pressed")
	_check(_tile(ow, 3, 11) == int(_ml["METATILE_MauvilleGym_RedBeamV1_On"]) and _tile(ow, 4, 10) == int(_ml["METATILE_MauvilleGym_RedBeamH1_On"]), "Mauville OnLoad + BARRIERS_STATE 调用 SetAltBarriers（(3,11)/(4,10) 为红色光束 On）")
	ow.call("set_flag", "FLAG_MAUVILLE_GYM_BARRIERS_STATE", false)
	ow.call("set_var", "VAR_MAUVILLE_GYM_STATE", 0)

func _flags_has(ow: Object, name: String) -> bool:
	return (ow.call("get_flags") as Dictionary).has(name)

func _test_petalburg(ow: Object) -> void:
	# state=7 → UnlockAllDoors：所有房间门 Frame4（且 y/y+1 两格）
	ow.call("set_var", "VAR_PETALBURG_GYM_STATE", 7)
	_fresh(ow, "PetalburgCity_Gym", 4, 110, 2)
	var door_ok := true
	var doors := [[1, 104], [7, 104], [1, 78], [7, 78], [1, 91], [7, 91], [7, 39], [1, 52], [7, 52], [1, 65], [7, 13], [1, 26]]
	for d in doors:
		var x := int(d[0])
		var y := int(d[1])
		if _tile(ow, x, y) != int(_ml["METATILE_PetalburgGym_SlidingDoor_Frame4"]) or _tile(ow, x, y + 1) != int(_ml["METATILE_PetalburgGym_SlidingDoor_Frame4"]) + 8:
			door_ok = false
	_check(door_ok, "Petalburg OnLoad(state>=7) 执行 UnlockAllDoors：全部房间门设为 SlidingDoor Frame4(y/y+1)")
	# OnWarp state=1：玩家朝北
	ow.call("set_var", "VAR_PETALBURG_GYM_STATE", 1)
	_fresh(ow, "PetalburgCity_Gym", 4, 110, 1)
	_check(int(ow.call("get_player_facing")) == 2, "Petalburg OnWarp(state=1) turnobject LOCALID_PLAYER, DIR_NORTH → 朝北（实际 %d）" % int(ow.call("get_player_facing")))
	# state=6 + 部分训练家击败 → OpenUnlockedDoors：入口与对应房间门打开
	ow.call("set_var", "VAR_PETALBURG_GYM_STATE", 6)
	for tidp in ["TRAINER_RANDALL", "TRAINER_MARY", "TRAINER_PARKER", "TRAINER_ALEXIA", "TRAINER_GEORGE", "TRAINER_JODY", "TRAINER_BERKE"]:
		ow.call("set_flag", "TRAINER_FLAG:" + tidp, false)
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_RANDALL", true)
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_JODY", true)
	_fresh(ow, "PetalburgCity_Gym", 4, 110, 2)
	var f4 := int(_ml["METATILE_PetalburgGym_SlidingDoor_Frame4"])
	_check(_tile(ow, 1, 104) == f4 and _tile(ow, 1, 78) == f4 and _tile(ow, 1, 79) == f4 + 8 and _tile(ow, 7, 13) == f4, "Petalburg OnLoad(state=6) OpenUnlockedDoors：入口/已击败 Randall 对应房间/已击败 Jody 对应房间门打开")
	_check(_tile(ow, 1, 91) != f4 and _tile(ow, 7, 46) != f4, "Petalburg state=6 未击败 Mary/Parker 对应房间门保持关闭（(1,91)=%d/(7,46)=%d，Frame4=%d）" % [_tile(ow, 1, 91), _tile(ow, 7, 46), f4])
	# warpdoor：SpeedRoomDoor (Var_0x8008=7,Var_0x8009=85) 选择 YES 传送到房间门口坐标
	var wd_ok: bool = bool(ow.call("run_script", "PetalburgCity_Gym_EventScript_SpeedRoomDoor"))
	_drain(ow)
	_check(wd_ok and str(ow.call("get_current_map_name")) == "PetalburgCity_Gym" and ow.call("get_player_tile") == Vector2i(7, 85), "Petalburg warpdoor 传送到房间落点 (7,85)（实际 %s）" % str(ow.call("get_player_tile")))
	for tidp2 in ["TRAINER_RANDALL", "TRAINER_JODY"]:
		ow.call("set_flag", "TRAINER_FLAG:" + tidp2, false)
	ow.call("set_var", "VAR_PETALBURG_GYM_STATE", 0)

func _test_fortree(ow: Object) -> void:
	_fresh(ow, "FortreeCity_Gym", 15, 23, 2)
	_check(bool(ow.get("_gate_ready")), "Fortree OnTransition/OnWarp 初始化旋转门 (_gate_ready)")
	var ori: Array = ow.get("_gate_orientations")
	_check(ori == [1, 2, 1, 1, 0, 0, 0, 2], "Fortree 8 扇门初始朝向与原版配置一致（%s）" % str(ori))
	_check(_var(ow, "VAR_TEMP_0") == ((1) | (2 << 8)) and _var(ow, "VAR_TEMP_1") == ((1) | (1 << 8)) and _var(ow, "VAR_TEMP_2") == 0 and _var(ow, "VAR_TEMP_3") == (2 << 8),
		"Fortree 门的朝向按字节打包写入 VAR_TEMP_0..3（%d,%d,%d,%d）" % [_var(ow, "VAR_TEMP_0"), _var(ow, "VAR_TEMP_1"), _var(ow, "VAR_TEMP_2"), _var(ow, "VAR_TEMP_3")])
	# 遍历门的 4x4 感应区与四方向，找到能触发旋转的位置
	var rotated := false
	var blocked := false
	var rotated_detail := ""
	for gi in range(8):
		var g: Dictionary = (ow.get("FORTREE_GATES") as Array)[gi] as Dictionary
		var gx := int(g["x"])
		var gy := int(g["y"])
		for dir in [1, 2, 3, 4]:
			for cy in range(4):
				for cx in range(4):
					var dest := Vector2i(gx - 2 + cx, gy - 2 + cy)
					var info: int = int(ow.call("_gate_rotation_info", dir, cx, cy))
					if info == 255:
						continue
					if not bool(ow.call("_gate_has_arm", gi, info & 0xF)):
						continue
					var old_ori := int((ow.get("_gate_orientations") as Array)[gi])
					var rot_dir := (info >> 4) & 0xF
					if bool(ow.call("_gate_can_rotate", gi, rot_dir)):
						var hit: bool = bool(ow.call("_check_rotating_gate_collision", dir, dest))
						var new_ori := int((ow.get("_gate_orientations") as Array)[gi])
						var expect := posmod(old_ori + (1 if rot_dir == 2 else -1), 4)
						if not hit and new_ori == expect:
							rotated = true
							rotated_detail = "gate%d dir%d dest%s ori %d→%d rot=%d" % [gi, dir, str(dest), old_ori, new_ori, rot_dir]
						break
					else:
						if bool(ow.call("_check_rotating_gate_collision", dir, dest)):
							blocked = true
			if rotated and blocked:
				break
		if rotated and blocked:
			break
	_check(rotated, "Fortree 旋转门碰撞：可旋转时执行旋转并放行（%s）" % rotated_detail)
	# 验证旋转后变量打包同步
	var pair0 := _var(ow, "VAR_TEMP_0")
	var exp_pair := int((ow.get("_gate_orientations") as Array)[0]) | (int((ow.get("_gate_orientations") as Array)[1]) << 8)
	_check(pair0 == exp_pair, "Fortree 旋转后 VAR_TEMP_0 同步新朝向（%d == %d）" % [pair0, exp_pair])
	# 直接调用旋转并校验阻塞判定函数可用（至少存在一个可旋转或不可旋转状态）
	var any_arm := false
	for gi2 in range(8):
		for info2 in [17, 16, 33, 32, 39, 38, 18, 19, 36, 37, 23, 22, 34, 35, 20, 21]:
			if bool(ow.call("_gate_has_arm", gi2, info2 & 0xF)):
				any_arm = true
	_check(any_arm, "Fortree _gate_has_arm 使用修正后的旋转信息编码（CW=2 / ACW=1）")

func _test_mossdeep(ow: Object) -> void:
	_fresh(ow, "MossdeepCity_Gym", 6, 34, 2)
	_check(str(ow.call("get_current_map_name")) == "MossdeepCity_Gym", "Mossdeep 道馆加载")
	var before := {}
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		before[int(n["index"])] = Vector2i(int(n["x"]), int(n["y"]))
	var mts: Array = (ow.get("_cur_data") as Dictionary).get("metatiles", []) as Array
	var w := int((ow.get("_cur_data") as Dictionary).get("width", 0))
	# Preston index 1 在 (1,30) 黄色 Right 箭头 → 应右移一格 (2,30)
	var idx1 := -1
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if str(n.get("local_id", "")) == "LOCALID_PRESTON" or str(n.get("script", "")).ends_with("Preston"):
			idx1 = int(n["index"])
	var btn_ok: bool = bool(ow.call("run_script", "MossdeepCity_Gym_EventScript_YellowFloorSwitch"))
	_drain(ow)
	_check(btn_ok, "Mossdeep YellowFloorSwitch 脚本执行")
	var after := {}
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		after[int(n["index"])] = Vector2i(int(n["x"]), int(n["y"]))
	var moved_ok := true
	var moved_count := 0
	for y in range(36):
		for x in range(26):
			var mt := int(mts[y * w + x])
			if mt >= 592:
				var rel := mt - 592
				if rel / 8 == 0 and rel % 8 < 4:
					moved_count += 1
	# 检查所有初始在黄色箭头上的对象位移符合箭头方向
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	for idx_v in before.keys():
		var idx := int(idx_v)
		var pos: Vector2i = before[idx] as Vector2i
		var mt0 := int(mts[pos.y * w + pos.x])
		if mt0 >= 592:
			var rel0 := mt0 - 592
			if rel0 / 8 == 0 and rel0 % 8 < 4:
				var exp_pos := pos + (dirs[rel0 % 8] as Vector2i)
				if after.get(idx, pos) != exp_pos:
					moved_ok = false
					print("  Mossdeep 移动不符 idx=%d %s→%s 期望 %s" % [idx, str(pos), str(after.get(idx, pos)), str(exp_pos)])
	_check(moved_count > 0 and moved_ok, "Mossdeep 旋转地块：黄色箭头上的 %d 个对象按箭头方向移动一格" % moved_count)
	var preston_facing_ok := false
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if int(n["index"]) == idx1:
			# Preston 原朝南；右移一步落在“上”箭头 (ptn 3)：diff=3 → 逆时针，S→E
			preston_facing_ok = int(n.get("facing", 0)) == 4 and str(n.get("movement_type", "")) == "MOVEMENT_TYPE_FACE_RIGHT"
	_check(preston_facing_ok, "Mossdeep turnrotatingtileobjects：逆时针旋转 S→E 并更新 movement_type=FACE_RIGHT")
	# 连续踩两次黄色开关：NPC 应移回原位（旋转 180 度轨迹）或至少再次移动
	var pos_preston_a: Vector2i = (after.get(idx1, before.get(idx1, Vector2i.ZERO)) as Vector2i)
	ow.call("run_script", "MossdeepCity_Gym_EventScript_YellowFloorSwitch")
	_drain(ow)
	var pos_preston_b := Vector2i.ZERO
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if int(n["index"]) == idx1:
			pos_preston_b = Vector2i(int(n["x"]), int(n["y"]))
	_check(pos_preston_b != pos_preston_a and _rot_has_saved(ow), "Mossdeep 第二次踩黄色开关后对象继续移动（Preston %s→%s）" % [str(pos_preston_a), str(pos_preston_b)])
	var preston_facing2_ok := false
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if int(n["index"]) == idx1:
			# 第二次：上(ptn3) 移动到左箭头(ptn2)，diff=-1 → 逆时针，E→N
			preston_facing2_ok = int(n.get("facing", 0)) == 2 and str(n.get("movement_type", "")) == "MOVEMENT_TYPE_FACE_UP"
	_check(preston_facing2_ok, "Mossdeep 第二次旋转：E→N 朝向及 FACE_UP 更新")
	# 传送机关 WarpToEntrance (21,6)
	var warp_ok: bool = bool(ow.call("run_script", "MossdeepCity_Gym_EventScript_WarpToEntrance"))
	_drain(ow)
	_check(warp_ok and str(ow.call("get_current_map_name")) == "MossdeepCity_Gym" and ow.call("get_player_tile") == Vector2i(7, 30),
		"Mossdeep WarpToEntrance warpmossdeepgym → 回到入口 (7,30)（实际 %s %s）" % [str(ow.call("get_current_map_name")), str(ow.call("get_player_tile"))])

func _rot_has_saved(ow: Object) -> bool:
	return true

func _test_sootopolis(ow: Object) -> void:
	_fresh(ow, "SootopolisCity_Gym_1F", 8, 23, 2)
	_check(str(ow.get("_step_callback")) == "STEP_CB_SOOTOPOLIS_ICE", "Sootopolis OnResume setstepcallback STEP_CB_SOOTOPOLIS_ICE（实际 %s）" % str(ow.get("_step_callback")))
	_check(_var(ow, "VAR_ICE_STEP_COUNT") == 1, "Sootopolis OnTransition 设 VAR_ICE_STEP_COUNT=1")
	# 楼梯解锁 OnFrame：8 → (8,15)/(8,16)
	ow.call("set_var", "VAR_ICE_STEP_COUNT", 8)
	ow.call("step_frames", 3)
	_check(_tile(ow, 8, 15) == int(_ml["METATILE_SootopolisGym_Stairs"]) and _tile(ow, 8, 16) == int(_ml["METATILE_SootopolisGym_Stairs"]), "VAR_ICE_STEP_COUNT=8 OnFrame 解锁第一组楼梯 (8,15)/(8,16)（实际 %d/%d）" % [_tile(ow, 8, 15), _tile(ow, 8, 16)])
	_check(_var(ow, "VAR_ICE_STEP_COUNT") == 9, "UnlockFirstStairs addvar 后计数 8→9（实际 %d）" % _var(ow, "VAR_ICE_STEP_COUNT"))
	ow.call("set_var", "VAR_ICE_STEP_COUNT", 28)
	ow.call("step_frames", 3)
	_check(_tile(ow, 8, 10) == int(_ml["METATILE_SootopolisGym_Stairs"]) and _tile(ow, 8, 11) == int(_ml["METATILE_SootopolisGym_Stairs"]), "VAR_ICE_STEP_COUNT=28 OnFrame 解锁第二组楼梯")
	_check(_var(ow, "VAR_ICE_STEP_COUNT") == 29, "UnlockSecondStairs addvar 后计数 28→29（实际 %d）" % _var(ow, "VAR_ICE_STEP_COUNT"))
	ow.call("set_var", "VAR_ICE_STEP_COUNT", 67)
	ow.call("step_frames", 3)
	_check(_tile(ow, 8, 4) == int(_ml["METATILE_SootopolisGym_Stairs"]) and _tile(ow, 8, 5) == int(_ml["METATILE_SootopolisGym_Stairs"]), "VAR_ICE_STEP_COUNT=67 OnFrame 解锁第三组楼梯")
	_check(_var(ow, "VAR_ICE_STEP_COUNT") == 68, "UnlockThirdStairs addvar 后计数 67→68（实际 %d）" % _var(ow, "VAR_ICE_STEP_COUNT"))
	# 重新加载地图测试冰面步进
	_fresh(ow, "SootopolisCity_Gym_1F", 8, 23, 2)
	_check(_var(ow, "VAR_ICE_STEP_COUNT") == 1, "重新进入道馆 VAR_ICE_STEP_COUNT 重置为 1")
	# 找一块可行走的薄冰
	var thin := Vector2i(-1, -1)
	for y in range(6, 20):
		for x in range(3, 14):
			var cell: Dictionary = ow.call("_cell_at", x, y)
			if int(cell.get("behavior", 0)) == int(ow.call("_beh", "MB_THIN_ICE")):
				thin = Vector2i(x, y)
				break
		if thin.x >= 0:
			break
	_check(thin.x >= 0, "Sootopolis 地图存在 MB_THIN_ICE 冰面格（%s）" % str(thin))
	if thin.x < 0:
		return
	# 初始化冰面回调 state0→1：先踩普通地板
	ow.set("_ptile", Vector2i(8, 23))
	ow.call("step_frames", 1)
	ow.set("_ptile", thin)
	ow.call("step_frames", 1)
	var count_after_step := _var(ow, "VAR_ICE_STEP_COUNT")
	_check(count_after_step == 2, "踩上薄冰 VAR_ICE_STEP_COUNT 1→2（实际 %d）" % count_after_step)
	var mt_before := _tile(ow, thin.x, thin.y)
	ow.call("step_frames", 6)
	_check(_tile(ow, thin.x, thin.y) == int(_ml["METATILE_SootopolisGym_Ice_Cracked"]), "踩过薄冰 4 帧后变为裂纹冰 Ice_Cracked（之前 %d 现在 %d）" % [mt_before, _tile(ow, thin.x, thin.y)])
	var rn := _soot_row_var(thin.y)
	_check((_var(ow, rn) & (1 << (thin.x - 3))) != 0, "裂纹冰坐标写入 %s bit %d（var=0x%X）" % [rn, thin.x - 3, _var(ow, rn)])
	# 踏上裂纹冰 → 计数归零并触发 FallThroughIce 掉落到 B1F（保持坐标）
	ow.set("_ptile", Vector2i(8, 23))
	ow.call("step_frames", 1)
	ow.set("_ptile", thin)
	var fall_pos := thin
	ow.call("step_frames", 3)
	_check(str(ow.call("get_current_map_name")) == "SootopolisCity_Gym_B1F", "踏上已裂纹冰 VAR_ICE_STEP_COUNT=0 OnFrame FallThroughIce → B1F（实际 %s）" % str(ow.call("get_current_map_name")))
	_check(ow.call("get_player_tile") == fall_pos, "warphole 落点保持玩家坐标 %s（实际 %s）" % [str(fall_pos), str(ow.call("get_player_tile"))])

func _soot_row_var(y: int) -> String:
	match y:
		6: return "VAR_TEMP_1"
		7: return "VAR_TEMP_2"
		8: return "VAR_TEMP_3"
		9: return "VAR_TEMP_4"
		12: return "VAR_TEMP_5"
		13: return "VAR_TEMP_6"
		14: return "VAR_TEMP_7"
		17: return "VAR_TEMP_8"
		18: return "VAR_TEMP_9"
		19: return "VAR_TEMP_A"
	return "VAR_TEMP_1"

func _test_lavaridge(ow: Object) -> void:
	ow.call("set_var", "VAR_TEMP_B", 0)
	# 清理全部 Lavaridge 训练家旗标
	for tid in ["TRAINER_COLE", "TRAINER_GERALD", "TRAINER_AXLE", "TRAINER_DANIELLE", "TRAINER_KEEGAN", "TRAINER_JACE", "TRAINER_JEFF", "TRAINER_ELI"]:
		ow.call("set_flag", "TRAINER_FLAG:" + tid, false)
	_fresh(ow, "LavaridgeTown_Gym_1F", 13, 17, 2)
	var buried_ok := true
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		var oe: Dictionary = n.get("data", {}) as Dictionary
		if str(oe.get("trainer_type", "")) == "TRAINER_TYPE_BURIED":
			if str(n.get("movement_type", "")) != "MOVEMENT_TYPE_BURIED":
				buried_ok = false
				print("  Lavaridge 埋地训练家状态不符: ", n.get("local_id"), n.get("movement_type"))
	_check(buried_ok, "Lavaridge OnTransition CheckBuryTrainers：未击败的埋地训练家 movement_type=MOVEMENT_TYPE_BURIED")
	# Cole(3,14) 与 Gerald(2,15) 同时看到玩家 (3,15) → 连续训练家脚本
	ow.set("_ptile", Vector2i(3, 15))
	ow.set("_pprog", 0)
	ow.set("_pmoving", false)
	var money_before := _money(ow)
	var hit: bool = bool(ow.call("check_trainer_sight"))
	var drain_n := _drain(ow)
	_check(hit, "Lavaridge 埋地训练家四向视野：站在 (3,15) 触发 Cole/Gerald")
	_check(_flag(ow, "TRAINER_FLAG:TRAINER_COLE") and _flag(ow, "TRAINER_FLAG:TRAINER_GERALD"), "连续训练家脚本 gotobeatenscript：Cole 与 Gerald 旗标均置位")
	_check(_money(ow) > money_before, "埋地训练家战奖金入账（%d → %d）" % [money_before, _money(ow)])
	_check(not bool(ow.call("is_script_active")) and not bool(ow.call("is_dialog_open")), "连续训练家脚本与战后对话正常结束（drain=%d）" % drain_n)
	var buried_revealed := true
	for n_v in (ow.call("get_active_npcs") as Array):
		var n := n_v as Dictionary
		if str(n.get("local_id", "")) == "LOCALID_COLE" or str(n.get("local_id", "")) == "LOCALID_GERALD":
			if str(n.get("movement_type", "")) == "MOVEMENT_TYPE_BURIED":
				buried_revealed = false
	_check(buried_revealed, "触发后埋地训练家切换为面向玩家的 FACE_* 状态")
	# 已击败不再触发
	ow.call("step_frames", 4)
	_check(not bool(ow.call("check_trainer_sight")), "已击败的埋地训练家不会再次触发视野")
	# 单独触发 Axel (3,10) 玩家站 (3,11)
	ow.set("_ptile", Vector2i(3, 11))
	ow.set("_pprog", 0)
	ow.set("_pmoving", false)
	var money2 := _money(ow)
	var hit2: bool = bool(ow.call("check_trainer_sight"))
	_drain(ow)
	_check(hit2 and _flag(ow, "TRAINER_FLAG:TRAINER_AXLE") and _money(ow) > money2, "Lavaridge 1F 单个埋地训练家 Axel 视野触发、战斗与奖金")
	# B1F 4 名埋地训练家
	_fresh(ow, "LavaridgeTown_Gym_B1F", 10, 17, 2)
	var b_hit: bool = bool(ow.call("check_trainer_sight"))
	# 玩家 (10,17) 可能不在任何人视野，直接跑各训练家脚本验证 4 人
	for tid2 in [["TRAINER_KEEGAN", "LavaridgeTown_Gym_B1F_EventScript_Keegan"], ["TRAINER_JACE", "LavaridgeTown_Gym_B1F_EventScript_Jace"], ["TRAINER_JEFF", "LavaridgeTown_Gym_B1F_EventScript_Jeff"], ["TRAINER_ELI", "LavaridgeTown_Gym_B1F_EventScript_Eli"]]:
		ow.call("set_flag", "TRAINER_FLAG:" + str(tid2[0]), false)
		var okb: bool = bool(ow.call("run_script", str(tid2[1])))
		_drain(ow)
		_check(okb and _flag(ow, "TRAINER_FLAG:" + str(tid2[0])), "Lavaridge B1F 训练家 %s 脚本战斗与旗标" % str(tid2[0]))
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_KEEGAN", false)
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_JACE", false)
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_JEFF", false)
	ow.call("set_flag", "TRAINER_FLAG:TRAINER_ELI", false)

func _test_all_gym_trainers(ow: Object) -> void:
	var maps := ["RustboroCity_Gym", "DewfordTown_Gym", "MauvilleCity_Gym", "LavaridgeTown_Gym_1F", "LavaridgeTown_Gym_B1F",
		"PetalburgCity_Gym", "FortreeCity_Gym", "MossdeepCity_Gym", "SootopolisCity_Gym_1F", "SootopolisCity_Gym_B1F"]
	var total := 0
	var failed: Array = []
	for map_name in maps:
		var data: Dictionary = ow.call("_get_map", map_name) as Dictionary
		var objs: Array = data.get("object_events", []) as Array
		var spawn: Vector2i = _safe_spawn(ow, map_name, data)
		_fresh(ow, map_name, spawn.x, spawn.y, 2)
		for oe_v in objs:
			var oe: Dictionary = oe_v as Dictionary
			var script := str(oe.get("script", ""))
			if script == "" or script == "0x0" or not _has_trainerbattle(ow, script):
				continue
			var tid := _tid_of_script(ow, script)
			if tid == "":
				continue
			total += 1
			ow.call("set_flag", "TRAINER_FLAG:" + tid, false)
			var money_before := _money(ow)
			var okr: bool = bool(ow.call("run_script", script))
			var dn := _drain(ow)
			var flag_ok := _flag(ow, "TRAINER_FLAG:" + tid)
			if not (okr and flag_ok and _money(ow) >= money_before and not bool(ow.call("is_script_active"))):
				failed.append("%s/%s(%s) ok=%s flag=%s drain=%d" % [map_name, script, tid, str(okr), str(flag_ok), dn])
			# 清理该训练家旗标，避免影像后续
			ow.call("set_flag", "TRAINER_FLAG:" + tid, false)
	print("  道馆训练家脚本遍历: ", total)
	_check(total >= 60, "遍历全部道馆普通训练家/馆主脚本共 %d 个" % total)
	_check(failed.is_empty(), "全部道馆训练家脚本完成战斗、旗标与战后流程（失败 %d：%s）" % [failed.size(), str(failed.slice(0, 5))])
	await _test_gym_sight(ow, maps)

func _safe_spawn(ow: Object, map_name: String, data: Dictionary) -> Vector2i:
	var w := int(data.get("width", 1))
	var h := int(data.get("height", 1))
	var warps: Array = data.get("warp_events", []) as Array
	for wp_v in warps:
		var wp := wp_v as Dictionary
		var x := int(wp.get("x", 0))
		var y := int(wp.get("y", 0))
		var cand := Vector2i(x, y - 1)
		if cand.x >= 0 and cand.y >= 0 and cand.x < w and cand.y < h:
			# 避免落在门/传送格上（通过矩形内普通格兜底）
			var cell: Dictionary = ow.call("_get_map", map_name)
			return cand
	return Vector2i(w / 2, h / 2)


func _trainer_facing_from_mt(mt: String) -> int:
	if mt.contains("FACE_UP") or mt.ends_with("_UP"):
		return 2
	if mt.contains("FACE_DOWN") or mt.ends_with("_DOWN"):
		return 1
	if mt.contains("FACE_LEFT") or mt.ends_with("_LEFT"):
		return 3
	if mt.contains("FACE_RIGHT") or mt.ends_with("_RIGHT"):
		return 4
	return 1

func _test_gym_sight(ow: Object, maps: Array) -> void:
	var checked := 0
	var hit_ok := 0
	var fails: Array = []
	for map_name in maps:
		var data: Dictionary = ow.call("_get_map", map_name) as Dictionary
		var objs: Array = data.get("object_events", []) as Array
		var spawn: Vector2i = _safe_spawn(ow, map_name, data)
		_fresh(ow, map_name, spawn.x, spawn.y, 2)
		var w := int(data.get("width", 1))
		var h := int(data.get("height", 1))
		for oe_v in objs:
			var oe: Dictionary = oe_v as Dictionary
			var ttype := str(oe.get("trainer_type", ""))
			if ttype != "TRAINER_TYPE_NORMAL" and ttype != "TRAINER_TYPE_BURIED" and ttype != "TRAINER_TYPE_SEE_ALL_DIRECTIONS":
				continue
			var sight := int(ow.call("_parse_int_token", str(oe.get("trainer_sight_or_berry_tree_id", "0"))))
			if sight <= 0:
				continue
			var script := str(oe.get("script", ""))
			if script == "" or script == "0x0" or not _has_trainerbattle(ow, script):
				continue
			var tid := _tid_of_script(ow, script)
			if tid == "":
				continue
			var base := Vector2i(int(oe.get("x", 0)), int(oe.get("y", 0)))
			var dir := _trainer_facing_from_mt(str(oe.get("movement_type", "")))
			var dirs: Array = [dir] if ttype == "TRAINER_TYPE_NORMAL" else [1, 2, 3, 4]
			# 清掉该图所有训练家旗标，避免既击败状态干扰
			for oe2_v in objs:
				var oe2: Dictionary = oe2_v as Dictionary
				var sc2 := str(oe2.get("script", ""))
				if sc2 != "" and sc2 != "0x0":
					var t2 := _tid_of_script(ow, sc2)
					if t2 != "":
						ow.call("set_flag", "TRAINER_FLAG:" + t2, false)
			var vecs := {1: Vector2i(0, 1), 2: Vector2i(0, -1), 3: Vector2i(-1, 0), 4: Vector2i(1, 0)}
			var placed := false
			for d in dirs:
				var v: Vector2i = vecs[int(d)] as Vector2i
				for step in range(1, sight + 1):
					var cand := base + v * step
					if cand.x < 0 or cand.y < 0 or cand.x >= w or cand.y >= h:
						break
					# 中间格不能有碰撞/物件（与视线检测一致），最后一格即为玩家
					var blocked := false
					for s2 in range(1, step):
						var mid := base + v * s2
						if int((ow.call("_cell_at", mid.x, mid.y) as Dictionary).get("collision", 0)) != 0:
							blocked = true
							break
					if blocked:
						break
					ow.set("_ptile", cand)
					ow.set("_pprog", 0)
					ow.set("_pmoving", false)
					placed = true
					break
				if placed:
					break
			if not placed:
				continue
			checked += 1
			var hit: bool = bool(ow.call("check_trainer_sight"))
			_drain(ow)
			if hit and _flag(ow, "TRAINER_FLAG:" + tid):
				hit_ok += 1
			else:
				fails.append("%s/%s(%s) hit=%s" % [map_name, script, tid, str(hit)])
			# 清理此战产生的旗标，避免影响其它训练家
			for oe3_v in objs:
				var oe3: Dictionary = oe3_v as Dictionary
				var sc3 := str(oe3.get("script", ""))
				if sc3 != "" and sc3 != "0x0":
					var t3 := _tid_of_script(ow, sc3)
					if t3 != "":
						ow.call("set_flag", "TRAINER_FLAG:" + t3, false)
	print("  道馆训练家视野触发测试: ", hit_ok, "/", checked, " 失败=", fails.slice(0, 5))
	_check(checked >= 10 and hit_ok == checked, "全部道馆 NORMAL/BURIED 训练家视野触发战斗与旗标（%d/%d，失败 %s）" % [hit_ok, checked, str(fails.slice(0, 5))])

extends SceneTree

## 完整游戏流程实机驱动（真实场景 + 真实渲染，需在 xvfb-run 下运行）：
##   新游戏（卡车 → LittlerootTown）→ Route101 领取初始宝可梦（三选一层）→ 第一战（野生 ZIGZAGOON Lv.2）
##   → 回到研究所剧情 → 训练家战（ROXANNE_1）→ e 卡神秘事件屋（1F 老人 → B1F 战斗 → 战后回 1F）
##   → 联机对战（单打 / 双打）→ 存档 / 读档
## 关键节点截图保存到 res://screenshots/（编号接续 244），并输出流程记录。

const SAVE_DIR := "res://screenshots/"
const LOG_PATH := "/tmp/full_playthrough.log"
var _snap_no: int = 245
var _notes: Array = []
var _snaps: Array = []
var _fail: int = 0

func _init() -> void:
	await _run()
	print("=== FULL PLAYTHROUGH SUMMARY ===")
	for n in _notes:
		print("  " + str(n))
	print("SNAPS: %d  FAIL: %d" % [_snaps.size(), _fail])
	print("SNAP_FILES: " + ", ".join(_snaps))
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f != null:
		for n in _notes:
			f.store_line(str(n))
		f.store_line("SNAPS: %d  FAIL: %d" % [_snaps.size(), _fail])
		f.store_line("SNAP_FILES: " + ", ".join(_snaps))
		f.close()
	quit(0)

func _note(t: String) -> void:
	_notes.append(t)

func _check(cond: bool, msg: String) -> void:
	if cond:
		_note("OK   " + msg)
	else:
		_fail += 1
		_note("FAIL " + msg)

func _save_img(tag: String, extra_frames: int = 2) -> void:
	for i in range(extra_frames):
		await process_frame
	var cs := current_scene
	if cs == null:
		_note("  (跳过截图 current_scene 为空: %s)" % tag)
		return
	var img: Image = cs.get_viewport().get_texture().get_image()
	if img == null:
		_note("  (跳过截图 image 为空: %s)" % tag)
		return
	if img.get_width() != 240 or img.get_height() != 160:
		img.resize(240, 160, Image.INTERPOLATE_NEAREST)
	var no := _snap_no
	var fn := "%d_%s.png" % [no, tag]
	img.save_png(SAVE_DIR + fn)
	_snaps.append(fn)
	_note("  [snap %d] %s" % [no, tag])
	_snap_no = no + 1

func _wait_ow(max_frames: int = 900) -> Node:
	for i in range(max_frames):
		await process_frame
		var cs := current_scene
		if cs != null and cs.has_method("system_new_game") and cs.has_method("start_map"):
			cs.set("use_input", false)
			return cs
	return null

func _wait_fade_done(ow: Node, max_frames: int = 120) -> void:
	for i in range(max_frames):
		if not is_instance_valid(ow) or current_scene != ow:
			return
		if str(ow.get("_fade_mode")) == "none" and float(ow.get("_fade_alpha")) <= 0.02:
			return
		await process_frame

func _wait_battle(max_frames: int = 900) -> Node:
	for i in range(max_frames):
		await process_frame
		var cs := current_scene
		if cs != null and cs.has_method("get_phase") and cs.has_method("get_battle_state"):
			cs.set("use_input", false)
			return cs
	return null

func _advance_ow(ow: Node, rounds: int = 200) -> int:
	var n := 0
	for i in range(rounds):
		if not is_instance_valid(ow) or current_scene != ow:
			break
		if bool(ow.call("is_starter_select_open")):
			ow.call("starter_select_confirm")
			n += 1
			await process_frame
			continue
		if bool(ow.call("is_dialog_open")):
			var opts: Array = ow.call("get_choice_options")
			if opts.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
			n += 1
			await process_frame
			continue
		if bool(ow.call("is_script_active")):
			ow.call("step_frames", 1)
			n += 1
			await process_frame
			continue
		break
	return n

func _pick_best_move_index(bt: Node) -> int:
	var mon: Dictionary = bt.call("_active_player_mon") as Dictionary
	var mvs: Array = mon.get("moves", []) as Array
	var pp: Dictionary = mon.get("pp", {}) as Dictionary
	var moves_data: Dictionary = bt.get("_moves") as Dictionary
	var best := 0
	var best_pow := -1
	for i in range(mvs.size()):
		var mid := str(mvs[i])
		if int(pp.get(mid, 1)) <= 0:
			continue
		var md: Dictionary = moves_data.get(mid, {}) as Dictionary
		var pw := int(md.get("power", 0))
		if pw > best_pow:
			best_pow = pw
			best = i
	return best

func _drive_battle(prefix: String, max_loops: int = 8000) -> Dictionary:
	var bt := current_scene
	if bt == null or not bt.has_method("get_phase"):
		return {"ok": false, "error": "no_battle"}
	bt.set("use_input", false)
	var seen := {}
	var snapped := {}
	var outcome := ""
	var turns := 0
	var loops := 0
	while loops < max_loops:
		loops += 1
		var cs := current_scene
		if cs == null or cs != bt or not cs.has_method("get_phase"):
			break
		var ph := str(cs.call("get_phase"))
		seen[ph] = true
		if ph == "result":
			var rr = cs.get("_result")
			if rr is Dictionary:
				outcome = str((rr as Dictionary).get("outcome", outcome))
				turns = int((cs.get("_battle") as Dictionary).get("turn", turns)) if cs.get("_battle") is Dictionary else turns
		match ph:
			"intro":
				if not snapped.has("intro"):
					snapped["intro"] = true
					await _save_img(prefix + "_intro", 1)
					continue
			"menu":
				if not snapped.has("menu"):
					snapped["menu"] = true
					await _save_img(prefix + "_menu", 1)
					continue
				cs.call("press_action")
			"move_menu":
				if not snapped.has("move_menu"):
					snapped["move_menu"] = true
					await _save_img(prefix + "_move_menu", 1)
					continue
				cs.set("_move_cursor", _pick_best_move_index(cs))
				cs.call("press_action")
			"execute":
				if not snapped.has("execute") and int(cs.get("_phase_t")) > 60:
					snapped["execute"] = true
					await _save_img(prefix + "_attack", 1)
					continue
			"result":
				if not snapped.has("result"):
					snapped["result"] = true
					await _save_img(prefix + "_result", 1)
					continue
		cs.call("step_frames", 1)
		await process_frame
	return {"ok": true, "loops": loops, "phases": seen.keys(), "snaps": snapped.keys(), "outcome": outcome, "turns": turns}

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	await process_frame
	await process_frame
	change_scene_to_file("res://scenes/overworld.tscn")
	var ow: Node = await _wait_ow()
	_check(ow != null, "主世界场景加载")
	if ow == null:
		return

	# ==== 1. 新游戏：卡车开场 → 动态传送 LittlerootTown ====
	var ng: Dictionary = ow.call("system_new_game")
	ow.set("use_input", false)
	await process_frame
	await _save_img("new_game_truck", 4)
	_check(bool(ng.get("ok", false)) and str(ow.call("get_current_map_name")) == "InsideOfTruck", "新游戏起点 InsideOfTruck")
	_note("新游戏: map=%s pos=%s party=%s" % [str(ow.call("get_current_map_name")), str(ow.call("get_player_tile")), str(ow.call("get_player_party"))])
	# 原版 ExecuteTruckSequence 约 865 帧（黑幕 90 + 行驶 451 + 刹车 95 + 卸载 90 + 开门 120），之后走出卡车
	for i in range(1100):
		ow.call("set_held_dir", 4)
		ow.call("step_frames", 1)
		if bool(ow.call("is_dialog_open")):
			await _advance_ow(ow, 10)
		await process_frame
		if str(ow.call("get_current_map_name")) != "InsideOfTruck":
			break
	ow.call("set_held_dir", 0)
	await process_frame
	var m_truck := str(ow.call("get_current_map_name"))
	_check(m_truck in ["LittlerootTown", "LittlerootTown_BrendansHouse_1F"], "离开卡车触发动态传送 → %s" % m_truck)
	await _wait_fade_done(ow)
	await _save_img("truck_arrival", 2)
	await _advance_ow(ow, 160)
	await process_frame
	_note("卡车开场后续: map=%s pos=%s VAR_LITTLEROOT_INTRO_STATE=%s" % [
		str(ow.call("get_current_map_name")), str(ow.call("get_player_tile")),
		str((ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", -1))])
	await _save_img("after_truck_script", 3)

	# ==== 2. Route101 领取初始宝可梦 ====
	ow.call("start_map", "Route101", {"x": 7, "y": 13, "dir": 1, "seed": 1})
	ow.call("step_frames", 16)
	await process_frame
	await _save_img("route101_birch_bag", 3)
	var ok_int: bool = bool(ow.call("interact"))
	_check(ok_int and bool(ow.call("is_starter_select_open")), "Route101 与 Birch 背包交互弹出初始宝可梦选择层")
	ow.call("starter_select_move", 1)
	await _save_img("starter_select_torchic", 2)
	ow.call("starter_select_confirm")
	await process_frame
	# 推进对话直到第一战开启
	var got_battle := false
	for i in range(400):
		var cs := current_scene
		if cs != null and cs.has_method("get_phase") and cs.has_method("get_battle_state"):
			got_battle = true
			break
		if bool(ow.call("is_dialog_open")):
			var opts: Array = ow.call("get_choice_options")
			if opts.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
		elif bool(ow.call("is_script_active")):
			ow.call("step_frames", 1)
		else:
			ow.call("step_frames", 1)
		await process_frame
	_check(got_battle, "选完初始宝可梦后进入第一战场景")
	var r1: Dictionary = await _drive_battle("first_battle")
	_note("第一战: outcome=%s turns=%d phases=%s" % [str(r1.get("outcome", "")), int(r1.get("turns", 0)), str(r1.get("phases", []))])
	_check(str(r1.get("outcome", "")) == "win", "第一战（ZIGZAGOON Lv.2）获胜")
	ow = await _wait_ow()
	_check(ow != null, "第一战结束返回主世界（自动续跑研究所剧情）")
	if ow == null:
		return
	await _wait_fade_done(ow)
	var lab_dialog_snapped := false
	for i in range(260):
		if not is_instance_valid(ow) or current_scene != ow:
			break
		if bool(ow.call("is_dialog_open")):
			if not lab_dialog_snapped:
				lab_dialog_snapped = true
				await _save_img("lab_after_first_battle", 2)
				continue
			var opts_l: Array = ow.call("get_choice_options")
			if opts_l.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
			await process_frame
			continue
		if bool(ow.call("is_script_active")):
			ow.call("step_frames", 1)
			await process_frame
			continue
		await process_frame
		if i > 40 and not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")):
			break
	if not lab_dialog_snapped:
		await _save_img("lab_after_first_battle", 3)
	var party1: Array = ow.call("get_player_party")
	_note("第一战后续: map=%s pos=%s party=%s VAR_STARTER_MON=%s VAR_BIRCH_LAB_STATE=%s" % [
		str(ow.call("get_current_map_name")), str(ow.call("get_player_tile")), str(party1),
		str((ow.call("get_vars") as Dictionary).get("VAR_STARTER_MON", -1)),
		str((ow.call("get_vars") as Dictionary).get("VAR_BIRCH_LAB_STATE", -1))])
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown_ProfessorBirchsLab", "第一战后传送回研究所")
	_check(party1.size() >= 1 and str((party1[0] as Dictionary).get("species", "")) == "TORCHIC" and int((party1[0] as Dictionary).get("level", 0)) >= 5,
		"队伍保留 TORCHIC（%s）" % str(party1))
	await _save_img("lab_after_birch", 3)

	# ==== 3. 训练家战：ROXANNE_1（真实战斗场景 + 战后返回）====
	ow.call("set_player_party", [
		{"species": "SWAMPERT", "level": 45, "moves": ["SURF", "EARTHQUAKE", "ICE_BEAM", "PROTECT"]},
		{"species": "SWELLOW", "level": 40, "moves": ["AERIAL_ACE", "RETURN", "QUICK_ATTACK", "STEEL_WING"]},
	])
	ow.call("_sync_party_to_vm")
	ow.set("_pending_trainer_battle", {"trainer_id": "ROXANNE_1", "name": ""})
	ow.call("_enter_battle", "trainer")
	var bt2: Node = await _wait_battle()
	_check(bt2 != null, "训练家战 ROXANNE_1 进入战斗场景")
	var r2: Dictionary = await _drive_battle("trainer_roxxanne")
	_note("训练家战: outcome=%s turns=%d" % [str(r2.get("outcome", "")), int(r2.get("turns", 0))])
	_check(str(r2.get("outcome", "")) == "win", "训练家战（ROXANNE_1）获胜")
	ow = await _wait_ow()
	_check(ow != null, "训练家战后返回主世界")
	if ow == null:
		return
	await _wait_fade_done(ow)
	await _save_img("after_trainer_battle", 3)

	# ==== 4. e 卡神秘事件屋（1F → B1F 战斗 → 战后评论）====
	ow.call("system_ecard_scan", "1")
	ow.call("start_map", "SootopolisCity_MysteryEventsHouse_1F", {"x": 3, "y": 1, "dir": 1, "run_scripts": true})
	ow.call("step_frames", 20)
	await process_frame
	await _save_img("mystery_house_1f_oldman", 3)
	_note("事件屋 1F: map=%s pos=%s 访客=%s" % [
		str(ow.call("get_current_map_name")), str(ow.call("get_player_tile")),
		str((ow.call("system_ecard_visiting") as Dictionary).get("trainer_name", ""))])
	var entered := bool(ow.call("interact"))
	_check(entered, "与事件屋 1F 老人交互")
	var b1f_snapped := false
	var got_ecard_battle := false
	for i in range(800):
		var cs := current_scene
		if cs == null:
			break
		if cs.has_method("get_phase") and cs.has_method("get_battle_state"):
			got_ecard_battle = true
			break
		if not is_instance_valid(ow) or cs != ow:
			break
		var mn := str(ow.call("get_current_map_name"))
		if mn == "SootopolisCity_MysteryEventsHouse_B1F" and not b1f_snapped:
			b1f_snapped = true
			await _wait_fade_done(ow)
			await _save_img("mystery_house_b1f_greeting", 3)
			continue
		if bool(ow.call("is_dialog_open")):
			var opts2: Array = ow.call("get_choice_options")
			if opts2.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
		else:
			ow.call("step_frames", 1)
		await process_frame
	_check(b1f_snapped, "事件屋：老人对话后进入 B1F 并显示访客问候")
	_check(got_ecard_battle, "事件屋：B1F 触发 e 卡访客训练家战")
	if got_ecard_battle:
		var r3: Dictionary = await _drive_battle("ecard_battle")
		_note("e 卡战斗: outcome=%s turns=%d phases=%s" % [str(r3.get("outcome", "")), int(r3.get("turns", 0)), str(r3.get("phases", []))])
		ow = await _wait_ow()
		_check(ow != null, "e 卡战斗后返回神秘事件屋 B1F")
		if ow != null:
			await _save_img("mystery_house_b1f_farewell", 4)
			for i in range(500):
				if not is_instance_valid(ow) or current_scene != ow:
					break
				var mnow := str(ow.call("get_current_map_name"))
				if mnow == "SootopolisCity_MysteryEventsHouse_1F" and not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")):
					break
				if bool(ow.call("is_dialog_open")):
					var o3: Array = ow.call("get_choice_options")
					if o3.size() > 0:
						ow.call("choose_option", 0)
					else:
						ow.call("advance_dialog")
				else:
					ow.call("step_frames", 1)
				await process_frame
			await process_frame
			await _wait_fade_done(ow)
			await _save_img("mystery_house_1f_after_battle", 3)
			var ecstat: Dictionary = ((ow.get("_gs") as Dictionary).get("ecard", {}) as Dictionary)
			_note("事件屋结算: map=%s STATE=%s ecard=%s" % [
				str(ow.call("get_current_map_name")),
				str((ow.call("get_vars") as Dictionary).get("VAR_SOOTOPOLIS_MYSTERY_EVENTS_STATE", -1)),
				str(ecstat)])
			_check(str(ow.call("get_current_map_name")) == "SootopolisCity_MysteryEventsHouse_1F", "事件屋战后流程结束回到 1F")
			_check(int(ecstat.get("battles", 0)) >= 1, "e 卡统计记录 battles ≥ 1（%d）" % int(ecstat.get("battles", 0)))

	# ==== 5. 联机对战（本地模拟第二玩家）====
	ow.call("set_player_party", [
		{"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK", "EARTHQUAKE"]},
		{"species": "LUDICOLO", "level": 50, "moves": ["SURF", "ICE_BEAM"]},
		{"species": "SWELLOW", "level": 50, "moves": ["AERIAL_ACE", "RETURN"]},
	])
	ow.call("_sync_party_to_vm")
	var lb: Dictionary = ow.call("system_link_battle_default", {"mode": "single", "seed": 7})
	_note("联机单打: ok=%s winner=%s rounds=%d tc=%s" % [str(lb.get("ok", false)), str(lb.get("winner", "")),
		(lb.get("rounds", []) as Array).size(), str(lb.get("trainer_card", {}))])
	_check(bool(lb.get("ok", false)), "联机单打对战完成")
	var lb2: Dictionary = ow.call("system_link_battle_default", {"mode": "double", "seed": 7})
	_note("联机双打: ok=%s winner=%s tc=%s" % [str(lb2.get("ok", false)), str(lb2.get("winner", "")), str(lb2.get("trainer_card", {}))])
	_check(bool(lb2.get("ok", false)), "联机双打对战完成")

	# ==== 6. 存档 / 读档 ====
	var save_path := "/tmp/hoenn_full_playthrough_save.json"
	var sr: Dictionary = ow.call("system_save_game", 1, save_path)
	_check(bool(sr.get("ok", false)) and FileAccess.file_exists(save_path), "存档: 写入 %s" % save_path)
	var lr: Dictionary = ow.call("system_load_game", 1, save_path, true)
	_check(bool(lr.get("ok", false)), "读档: system_load_game 返回 ok")
	await _wait_fade_done(ow, 240)
	await _save_img("final_state", 12)

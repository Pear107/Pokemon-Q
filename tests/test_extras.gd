extends SceneTree

## 华丽大赛 / Easy Chat / Union Room 三项功能测试（含性别逻辑）。
## 运行：godot --headless --path . -s tests/test_extras.gd

const OVERWORLD_SCENE := "res://scenes/overworld.tscn"

var _pass := 0
var _fail := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", msg)


func _init() -> void:
	await _run()
	quit()


func _clear_metas() -> void:
	for m in ["overworld_gs", "overworld_vars", "overworld_flags", "overworld_bag", "overworld_money",
			"overworld_trainer_id", "battle_result", "battle_result_gs", "overworld_load_save",
			"show_main_menu", "overworld_player_name", "overworld_player_gender"]:
		if Engine.has_meta(m):
			Engine.remove_meta(m)


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if parsed is Dictionary else {}


func _run() -> void:
	var root := get_root()
	await process_frame
	_clear_metas()
	await _test_data()
	var ow: Node = (load(OVERWORLD_SCENE) as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "LittlerootTown")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 5)
	await _test_easy_chat(ow)
	await _test_union_room(ow)
	await _test_contest_ui(ow)
	ow.queue_free()
	await process_frame
	print("结果: %d PASS / %d FAIL" % [_pass, _fail])


func _test_data() -> void:
	var ec := _read_json("res://data/easy_chat.json")
	var groups: Array = ec.get("groups", []) as Array
	var total := 0
	for g in groups:
		total += ((g as Dictionary).get("words", []) as Array).size()
	_check(groups.size() == 22 and total == 1815, "easy_chat.json: 22 个词组 / 1815 个词条（实际 %d / %d）" % [groups.size(), total])
	var defs: Dictionary = ec.get("defaults", {}) as Dictionary
	_check((defs.get("profile", []) as Array).size() == 4 and (defs.get("battle_start", []) as Array).size() == 6
		and (defs.get("battle_won", []) as Array).size() == 6 and (defs.get("battle_lost", []) as Array).size() == 6,
		"easy_chat.json: 默认短语长度 profile 4 / 其它 6")
	var ur := _read_json("res://data/union_room.json")
	var arrs: Dictionary = ur.get("arrays", {}) as Dictionary
	var hi: Array = arrs.get("sHiDoSomethingTexts", []) as Array
	_check(hi.size() == 2 and (hi[0] as Array).size() == 2 and str((hi[0] as Array)[0]) != str((hi[0] as Array)[1]),
		"union_room.json: sHiDoSomethingTexts[2][2] 男女台词不同")
	var cr: Array = arrs.get("sChatReactionTexts", []) as Array
	_check(cr.size() == 2 and (cr[0] as Array).size() == 4 and (cr[1] as Array).size() == 4
		and str((cr[0] as Array)[0]) != str((cr[1] as Array)[0]),
		"union_room.json: sChatReactionTexts[2][4] 男女聊天回应不同")


func _test_easy_chat(ow: Node) -> void:
	ow.set("_sav_sb1_extras", {})
	ow.set("player_name", "BRENDAN")
	ow.set("player_gender", "MALE")
	_check(bool(ow.call("open_easy_chat")), "Easy Chat: 打开成功")
	var st: Dictionary = ow.call("get_easy_chat_state")
	_check(bool(st.get("open", false)) and str(st.get("page", "")) == "mode", "Easy Chat: 初始页面 mode")
	_check(str(st.get("avatar_gfx", "")) == "RIVAL_BRENDAN_NORMAL" and str(st.get("avatar_pic", "")) == "brendan",
		"Easy Chat 性别: 男 → RIVAL_BRENDAN_NORMAL / brendan（实际 %s）" % str(st.get("avatar_gfx", "")))
	var phrases: Array = st.get("mode_phrases", []) as Array
	_check(phrases.size() == 4 and str(phrases[0]) == "I AM A POKéMON FRIEND" and str(phrases[1]) == "ARE YOU READY? HERE I COME!",
		"Easy Chat: 默认短语文案与原文一致（%s / %s）" % [str(phrases[0]), str(phrases[1])])
	# 进入编辑 → 打开词组 → 右移到下一组 → 选词
	ow.call("easy_chat_handle_key", KEY_Z)
	st = ow.call("get_easy_chat_state")
	_check(str(st.get("page", "")) == "edit" and str(st.get("text", "")) == "I AM A POKéMON FRIEND", "Easy Chat: A 进入 PROFILE 编辑页")
	ow.call("easy_chat_handle_key", KEY_Z)
	st = ow.call("get_easy_chat_state")
	_check(str(st.get("page", "")) == "words" and int(st.get("group_cursor", -1)) == 5, "Easy Chat: A 打开词条选择（当前词 I AM 所在 PEOPLE 词组）")
	var g0 := str(st.get("group_name", ""))
	ow.call("easy_chat_handle_key", KEY_RIGHT)
	st = ow.call("get_easy_chat_state")
	_check(int(st.get("group_cursor", -1)) == 6 and str(st.get("group_name", "")) != g0, "Easy Chat: 右键切到下一词组（%s）" % str(st.get("group_name", "")))
	ow.call("easy_chat_handle_key", KEY_Z)
	st = ow.call("get_easy_chat_state")
	var ids: Array = st.get("ids", []) as Array
	var ex: Dictionary = ow.get("_sav_sb1_extras")
	var saved: Array = (ex.get("easy_chat_profile", []) as Array) if ex.get("easy_chat_profile") is Array else []
	_check(str(st.get("page", "")) == "edit" and ids.size() == 6 and int(ids[0]) != 0 and saved.size() == 6 and int(saved[0]) == int(ids[0]),
		"Easy Chat: 选词写入槽 0 并存入 SaveBlock1 easy_chat_profile（%s）" % str(saved))
	_check(str(st.get("text", "")) != "I AM A POKéMON FRIEND", "Easy Chat: 短语文本随选词更新（%s）" % str(st.get("text", "")))
	# 填满 4 个槽，确认 4 词 PROFILE 保存
	for _i in range(3):
		ow.call("easy_chat_handle_key", KEY_Z)
		ow.call("easy_chat_handle_key", KEY_Z)
		ow.call("easy_chat_handle_key", KEY_BACKSPACE)
	ow.call("easy_chat_handle_key", KEY_BACKSPACE)
	st = ow.call("get_easy_chat_state")
	_check(str(st.get("page", "")) == "mode", "Easy Chat: B 返回模式选择页")
	ow.call("close_easy_chat")
	# 女角色头像
	ow.set("player_gender", "FEMALE")
	ow.call("open_easy_chat")
	st = ow.call("get_easy_chat_state")
	_check(str(st.get("avatar_gfx", "")) == "RIVAL_MAY_NORMAL" and str(st.get("avatar_pic", "")) == "may",
		"Easy Chat 性别: 女 → RIVAL_MAY_NORMAL / may（实际 %s）" % str(st.get("avatar_gfx", "")))
	# BATTLE START 6 槽长
	ow.call("set_easy_chat_state", {"mode": 1, "page": "edit"})
	st = ow.call("get_easy_chat_state")
	_check(str(st.get("text", "")) == "ARE YOU READY? HERE I COME!", "Easy Chat: BATTLE START 默认短语")
	ow.call("close_easy_chat")
	ow.set("player_gender", "MALE")


func _test_union_room(ow: Node) -> void:
	ow.set("player_gender", "MALE")
	ow.set("player_name", "BRENDAN")
	ow.call("set_player_party", [{"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK"]}])
	_check(bool(ow.call("open_union_room")), "Union Room: 打开成功")
	var st: Dictionary = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "lobby" and str(st.get("player_gfx", "")) == "LINK_BRENDAN",
		"Union Room 性别: 男主 gfx = LINK_BRENDAN")
	var peers: Array = st.get("peers", []) as Array
	var male_i := -1
	var female_i := -1
	for i in range(peers.size()):
		var g := str((peers[i] as Dictionary).get("gender", ""))
		if g == "MALE" and male_i < 0:
			male_i = i
		elif g == "FEMALE" and female_i < 0:
			female_i = i
	_check(peers.size() == 3 and male_i >= 0 and female_i >= 0, "Union Room: 3 名本地模拟玩家包含男/女性别（男 #%d 女 #%d）" % [male_i, female_i])
	# 选择男性玩家 → 问候语用男性分支
	ow.call("set_union_room_state", {"cursor": male_i})
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	var male_intro := str(st.get("intro_text", ""))
	_check(str(st.get("page", "")) == "peer" and male_intro.begins_with("Hiya!") and str((st.get("peer", {}) as Dictionary).get("gender", "")) == "MALE",
		"Union Room 性别: 男性玩家问候语（%s）" % male_intro.substr(0, 24))
	# 返回大厅，选女性玩家 → 女性分支问候语
	ow.call("union_room_handle_key", KEY_X)
	ow.call("set_union_room_state", {"cursor": female_i})
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	var female_intro := str(st.get("intro_text", ""))
	_check(str(st.get("page", "")) == "peer" and female_intro.begins_with("Hello!") and str((st.get("peer", {}) as Dictionary).get("gender", "")) == "FEMALE",
		"Union Room 性别: 女性玩家问候语（%s）" % female_intro.substr(0, 24))
	_check(male_intro != female_intro, "Union Room 性别: 男女问候语不同")
	# 女性玩家 GREETINGS → 原版女性训练家卡台词 + 反应
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	var d0: Dictionary = st.get("dialog", {}) as Dictionary
	_check(str(st.get("page", "")) == "dialog" and str(d0.get("text", "")).begins_with("As my introduction"), "Union Room 性别: 女性 GREETINGS 用 sText_WaitOrShowCardTexts[FEMALE][3]")
	ow.call("union_room_handle_key", KEY_Z)
	ow.call("union_room_handle_key", KEY_Z)
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "card", "Union Room: GREETINGS 后展示对方训练家卡")
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "peer", "Union Room: 训练家卡 A 返回交互菜单")
	# CHAT：对话 → 进入聊天 → 发送短语 → 对方按女性性别回应
	ow.call("union_room_handle_key", KEY_DOWN)
	ow.call("union_room_handle_key", KEY_DOWN)
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "dialog" and str(st.get("dialog_next", "")) == "chat", "Union Room: CHAT 先播放对方等待台词")
	ow.call("union_room_handle_key", KEY_Z)
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "chat" and (st.get("chat_log", []) as Array).size() == 1, "Union Room: 进入聊天页（已带入玩家 Easy Chat 短语）")
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	var log_arr: Array = st.get("chat_log", []) as Array
	var reply: Dictionary = log_arr[log_arr.size() - 1] as Dictionary if not log_arr.is_empty() else {}
	var ur_data := _read_json("res://data/union_room.json")
	var female_replies: Array = (((ur_data.get("arrays", {}) as Dictionary).get("sChatReactionTexts", []) as Array)[1] as Array)
	var reply_matched := false
	for fr in female_replies:
		if str(fr).strip_edges() != "" and str(reply.get("text", "")) == str(fr).strip_edges():
			reply_matched = true
	_check(str(reply.get("speaker", "")) == "PEER" and str(reply.get("gender", "")) == "FEMALE" and reply_matched,
		"Union Room 性别: 女性聊天回应来自 sChatReactionTexts[FEMALE]（%s）" % str(reply.get("text", "")).substr(0, 24))
	var stats: Dictionary = st.get("stats", {}) as Dictionary
	_check(int(stats.get("chats", 0)) >= 1 and int(stats.get("greetings", 0)) >= 1 and (stats.get("met", []) as Array).size() >= 1,
		"Union Room: 统计写入 records.union_room（greetings=%d chats=%d）" % [int(stats.get("greetings", 0)), int(stats.get("chats", 0))])
	# 退出聊天 → B 结束
	ow.call("union_room_handle_key", KEY_BACKSPACE)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "dialog", "Union Room: B 结束聊天显示 ChatEnded")
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(str(st.get("page", "")) == "peer", "Union Room: ChatEnded 后回到交互菜单")
	# 再次进入同一玩家 → 使用“再次见面”台词 sHiDoSomethingTexts[1]
	ow.call("union_room_handle_key", KEY_X)
	ow.call("set_union_room_state", {"cursor": female_i})
	ow.call("union_room_handle_key", KEY_Z)
	st = ow.call("get_union_room_state")
	_check(bool(st.get("intro_again", false)) and str(st.get("intro_text", "")).contains("we meet again") == false and str(st.get("intro_text", "")).contains("Oh!") == true,
		"Union Room 性别: 再次见面走 sHiDoSomethingTexts[1][FEMALE]（%s）" % str(st.get("intro_text", "")).substr(0, 30))
	ow.call("union_room_handle_key", KEY_X)
	ow.call("close_union_room")
	# 女玩家 gfx
	ow.set("player_gender", "FEMALE")
	ow.call("open_union_room")
	st = ow.call("get_union_room_state")
	_check(str(st.get("player_gfx", "")) == "LINK_MAY", "Union Room 性别: 女主 gfx = LINK_MAY")
	ow.call("close_union_room")
	ow.set("player_gender", "MALE")


func _run_contest_category(ow: Node, cat_steps: int) -> void:
	ow.call("open_contest_ui")
	for _i in range(cat_steps):
		ow.call("contest_ui_handle_key", KEY_DOWN)
	ow.call("contest_ui_handle_key", KEY_Z)   # 选类别
	ow.call("contest_ui_handle_key", KEY_Z)   # 选 NORMAL
	ow.call("contest_ui_handle_key", KEY_Z)   # 选队首宝可梦
	ow.call("contest_ui_handle_key", KEY_Z)   # 确认 YES
	for _r in range(5):
		ow.call("contest_ui_handle_key", KEY_Z)   # 选招
		ow.call("contest_ui_handle_key", KEY_Z)   # 看结果继续


func _test_contest_ui(ow: Node) -> void:
	ow.call("reset_system_state")
	ow.set("_sav_sb1_extras", {})
	ow.set("player_name", "MAY")
	ow.set("player_gender", "FEMALE")
	ow.call("set_player_party", [{
		"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK", "FLAMETHROWER"],
		"contest_cool": 200, "sheen": 0, "friendship": 70, "ribbons": [],
	}])
	_check(bool(ow.call("open_contest_ui")), "华丽大赛: 打开成功")
	var st: Dictionary = ow.call("get_contest_ui_state")
	_check(str(st.get("page", "")) == "category" and str(st.get("player_gfx", "")) == "LINK_MAY" and str(st.get("player_gender", "")) == "FEMALE",
		"华丽大赛 性别: 女主 player_gfx = LINK_MAY")
	# 晋级检查：SUPER 无 COOL NORMAL 缎带 → 提示需要缎带
	ow.call("set_contest_ui_state", {"page": "mon", "category_idx": 0, "rank_idx": 1})
	ow.call("contest_ui_handle_key", KEY_Z)
	st = ow.call("get_contest_ui_state")
	_check(str(st.get("page", "")) == "msg" and str(st.get("msg", "")).contains("COOL NORMAL RIBBON"), "华丽大赛: 无前一级缎带时拒绝 SUPER 入场（%s）" % str(st.get("msg", "")))
	ow.call("contest_ui_handle_key", KEY_Z)
	ow.call("close_contest_ui")
	# 完整跑 COOL NORMAL（女角色）
	ow.call("reset_system_state")
	ow.call("set_player_party", [{
		"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK", "FLAMETHROWER"],
		"contest_cool": 200, "sheen": 0, "friendship": 70, "ribbons": [],
	}])
	_run_contest_category(ow, 0)
	st = ow.call("get_contest_ui_state")
	var res: Dictionary = st.get("result", {}) as Dictionary
	var contestants: Array = st.get("contestants", []) as Array
	var rounds: Array = st.get("picks", []) as Array
	_check(str(st.get("page", "")) == "results" and not res.is_empty(), "华丽大赛: 5 回合后进入结果页")
	_check(rounds.size() == 5 and int(st.get("round", 0)) == 5, "华丽大赛: 完成 5 回合选招")
	_check(contestants.size() == 4 and str((contestants[0] as Dictionary).get("gender", "")) == "FEMALE"
		and (contestants[0] as Dictionary).get("gfx", "") == "LINK_MAY",
		"华丽大赛 性别: 玩家条目 0 号为 FEMALE / LINK_MAY")
	var m_cnt := 0
	for c_v in contestants:
		if str((c_v as Dictionary).get("gender", "")) == "MALE":
			m_cnt += 1
	_check(m_cnt >= 1 and m_cnt <= 3, "华丽大赛 性别: 对手含男性（%d/3）且各有性别化训练家类型" % m_cnt)
	_check(str(res.get("player_gender", "")) == "FEMALE" and str(res.get("trainer_gfx", "")) == "LINK_MAY",
		"华丽大赛 性别: 结果带 player_gender=FEMALE / trainer_gfx=LINK_MAY")
	var gs: Dictionary = ow.call("get_system_state")
	var lc: Dictionary = gs.get("last_contest", {}) as Dictionary
	_check(str(lc.get("player_gender", "")) == "FEMALE" and str(lc.get("trainer_gfx", "")) == "LINK_MAY"
		and (lc.get("contestants", []) as Array).size() == 4 and (lc.get("rounds", []) as Array).size() == 5,
		"华丽大赛: last_contest 持久化性别/参赛者/5 回合")
	ow.call("contest_ui_handle_key", KEY_Z)
	_check(not bool(ow.call("is_contest_ui_open")), "华丽大赛: 结果页 A 关闭")
	# 男角色：gfx / 结果
	ow.call("reset_system_state")
	ow.set("player_name", "BRENDAN")
	ow.set("player_gender", "MALE")
	ow.call("set_player_party", [{
		"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK"],
		"contest_cool": 200, "sheen": 0, "friendship": 70, "ribbons": [],
	}])
	ow.call("open_contest_ui")
	st = ow.call("get_contest_ui_state")
	_check(str(st.get("player_gfx", "")) == "LINK_BRENDAN", "华丽大赛 性别: 男主 player_gfx = LINK_BRENDAN")
	_run_contest_category(ow, 0)
	st = ow.call("get_contest_ui_state")
	res = st.get("result", {}) as Dictionary
	contestants = st.get("contestants", []) as Array
	_check(str(res.get("trainer_gfx", "")) == "LINK_BRENDAN" and str(res.get("player_gender", "")) == "MALE"
		and str((contestants[0] as Dictionary).get("gfx", "")) == "LINK_BRENDAN",
		"华丽大赛 性别: 男主结算 trainer_gfx = LINK_BRENDAN")
	_check(bool(res.get("won", false)) and str(res.get("ribbon", "")) == "COOL_RIBBON_NORMAL",
		"华丽大赛: 高条件宝可梦 COOL NORMAL 夺冠并获 COOL_RIBBON_NORMAL")
	ow.call("contest_ui_handle_key", KEY_Z)
	# 直接结算接口也带性别
	var direct: Dictionary = ow.call("system_contest", 0, "cool", 0)
	_check(bool(direct.get("ok", false)) and str(direct.get("player_gender", "")) == "MALE" and str(direct.get("trainer_gfx", "")) == "LINK_BRENDAN",
		"华丽大赛: overworld.system_contest 结果带性别（MALE / LINK_BRENDAN）")
	ow.set("player_gender", "MALE")

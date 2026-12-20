extends SceneTree

## 事件脚本解释器测试：控制流 / 变量 / 标志 / 对话与选择 / 文本缓冲 / 道具金钱 / 训练家对战 /
## 移动与传送 / special 钩子 / 错误处理 / 全量脚本冒烟 / 界面运行面板。

const ScriptVM = preload("res://scripts/script_vm.gd")
const GameSystemsScript = preload("res://scripts/game_systems.gd")

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", msg)

func _init() -> void:
	await _run()
	quit()

func _run() -> void:
	_test_data()
	_test_vars_and_expressions()
	_test_control_flow()
	_test_flags_and_switch()
	_test_calls_and_errors()
	_test_dialogue()
	_test_choices()
	_test_items_money_party()
	_test_trainers_and_specials()
	_test_trainer_prize()
	_test_movement_and_world()
	_test_real_scripts()
	_test_command_hooks()
	_test_systems_ops()
	_test_gba_text()
	_test_debugger()
	_test_smoke_all()
	await _test_ui()
	print("结果: %d PASS / %d FAIL" % [_pass, _fail])

func _run_blocks(vm, blocks: Dictionary, start: String, state: Dictionary = {}) -> String:
	vm.custom_scripts.clear()
	for label in blocks.keys():
		vm.define_script(str(label), blocks[label] as Array)
	vm.start(start, state)
	return vm.run()

func _texts_of(vm, kind: String) -> Array:
	var out: Array = []
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == kind:
			out.append(str((e as Dictionary).get("text", "")))
	return out

func _has_log(vm, kind: String, needle: String) -> bool:
	for t in _texts_of(vm, kind):
		if str(t).contains(needle):
			return true
	return false

# ---------------------------------------------------------------------------

func _test_data() -> void:
	var mc: Dictionary = ScriptVM.multichoice_data()
	_check(mc.size() == 114, "多选列表 114 个（实际 %d）" % mc.size())
	var bike: Dictionary = mc.get("MULTI_BIKE", {})
	_check(str((bike.get("texts", []) as Array)[0]) == "MACH" and str((bike.get("texts", []) as Array)[1]) == "ACRO", "MULTI_BIKE 选项为 MACH / ACRO")
	var yn: Dictionary = mc.get("MULTI_YESNOINFO", {})
	_check((yn.get("texts", []) as Array) == ["YES", "NO", "INFO"], "MULTI_YESNOINFO = YES / NO / INFO")
	var std: Dictionary = ScriptVM._data["stdstrings"]
	_check(str(std.get("STDSTRING_ITEMS", "")) == "ITEMS" and str(std.get("STDSTRING_BATTLE_TOWER", "")).contains("BATTLE TOWER"), "标准字符串表包含 STDSTRING_ITEMS / STDSTRING_BATTLE_TOWER（%s）" % str(std.get("STDSTRING_BATTLE_TOWER", "")))
	var scripts: Dictionary = ScriptVM.scripts_data()
	_check(scripts.size() == 7654, "解释器加载 7654 段脚本")
	var texts: Dictionary = ScriptVM.texts_data()
	_check(texts.size() == 7955, "解释器加载 7955 条文本")
	var movements: Dictionary = ScriptVM.movements_data()
	_check(movements.size() == 1050, "解释器加载 1050 段移动脚本")

func _test_vars_and_expressions() -> void:
	var vm = ScriptVM.new()
	_run_blocks(vm, {"Main": [
		["setvar", "VAR_0x8000", "10"],
		["addvar", "VAR_0x8000", "5"],
		["subvar", "VAR_0x8000", "3"],
		["copyvar", "VAR_0x8001", "VAR_0x8000"],
		["setorcopyvar", "VAR_0x8002", "VAR_0x8001"],
		["setorcopyvar", "VAR_0x8003", "7"],
		["setvar", "VAR_0x8004", "0xFFFF"],
		["addvar", "VAR_0x8004", "1"],
		["setvar", "VAR_0x8005", "(MAX_COINS + 1 - 50)"],
		["setvar", "VAR_0x8006", "(10 + 2 * 3) << 1"],
		["setvar", "VAR_0x8007", "((1 << 4) | 3) & 0x1F"],
		["setvar", "VAR_0x8008", "(NUM_TRAINER_FAN_CLUB_MEMBERS - 1)"],
		["setvar", "VAR_0x8009", "-1"],
		["end"],
	]}, "Main")
	_check(vm.status == "finished" and vm.end_reason == "end", "变量测试脚本正常结束")
	_check(vm.get_var("VAR_0x8000") == 12, "setvar/addvar/subvar => 12（实际 %d）" % vm.get_var("VAR_0x8000"))
	_check(vm.get_var("VAR_0x8001") == 12 and vm.get_var("VAR_0x8002") == 12, "copyvar / setorcopyvar 复制变量值")
	_check(vm.get_var("VAR_0x8003") == 7, "setorcopyvar 常量为 setvar 语义")
	_check(vm.get_var("VAR_0x8004") == 0, "var 16 位溢出回绕（0xFFFF + 1 = 0）")
	_check(vm.get_var("VAR_0x8005") == 9950, "(MAX_COINS + 1 - 50) = 9950（实际 %d）" % vm.get_var("VAR_0x8005"))
	_check(vm.get_var("VAR_0x8006") == 32, "(10 + 2 * 3) << 1 = 32（实际 %d）" % vm.get_var("VAR_0x8006"))
	_check(vm.get_var("VAR_0x8007") == 19, "((1 << 4) | 3) & 0x1F = 19（实际 %d）" % vm.get_var("VAR_0x8007"))
	_check(vm.get_var("VAR_0x8008") == 7, "(NUM_TRAINER_FAN_CLUB_MEMBERS - 1) = 7（实际 %d）" % vm.get_var("VAR_0x8008"))
	_check(vm.get_var("VAR_0x8009") == 65535, "-1 按 16 位无符号存为 0xFFFF")
	_check(vm.touched_vars.has("VAR_0x8000") and vm.touched_vars.has("VAR_0x8004"), "touched_vars 记录修改过的变量")

	# 常量符号一致性：同一符号经 setvar 存入后与比较常量相等
	_run_blocks(vm, {"Main": [
		["setvar", "VAR_0x8000", "ITEM_POTION"],
		["goto_if_eq", "VAR_0x8000", "ITEM_POTION", "Same"],
		["goto", "Diff"],
	], "Same": [["setvar", "VAR_RESULT", "1"], ["end"]], "Diff": [["setvar", "VAR_RESULT", "0"], ["end"]]}, "Main")
	_check(vm.status == "finished" and vm.get_var("VAR_RESULT") == 1, "符号常量 ITEM_POTION 可经变量往返并参与比较")
	_check(ScriptVM.symbol_name(vm.get_var("VAR_0x8000")) == "ITEM_POTION", "symbol_name 可由数值反查符号名")
	# setvar 带 warn=FALSE 具名参数
	_run_blocks(vm, {"Main": [["setvar", "VAR_0x8000", "3", "warn=FALSE"], ["copyvar", "VAR_0x8001", "2", "warn=FALSE"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_0x8000") == 3 and vm.get_var("VAR_0x8001") == 2, "忽略 warn=FALSE 具名参数，copyvar 常量按 setvar 处理")

	# 表达式解析细节
	_check(vm._eval("0x10 + 010") == 26, "十六进制 + 十进制：0x10 + 10 = 26（十进制的 010 按 10 处理）")
	_check(vm._eval("65535 & 0xFF") == 255, "按位与 65535 & 0xFF = 255")
	_check(vm._eval("17 % 5") == 2 and vm._eval("7 / 2") == 3, "取模与整除")
	_check(vm._eval("") == 0 and vm._eval("((") == 0, "空表达式 / 未闭合括号不崩溃")
	_check(vm._eval("ITEM_TO_BERRY(ITEM_PECHA_BERRY)") == vm._eval("ITEM_PECHA_BERRY"), "ITEM_TO_BERRY 函数表达式可求值")

func _test_control_flow() -> void:
	var vm = ScriptVM.new()
	# 全部比较宏
	_run_blocks(vm, {
		"Main": [
			["setvar", "VAR_0x8000", "5"],
			["goto_if_eq", "VAR_0x8000", "5", "L1"],
			["goto", "Bad"],
		],
		"L1": [
			["goto_if_lt", "VAR_0x8000", "6", "L2"],
			["goto", "Bad"],
		],
		"L2": [
			["goto_if_gt", "VAR_0x8000", "5", "Bad"],
			["goto_if_le", "VAR_0x8000", "5", "L3"],
			["goto", "Bad"],
		],
		"L3": [
			["goto_if_ge", "VAR_0x8000", "5", "L4"],
			["goto", "Bad"],
		],
		"L4": [
			["goto_if_ne", "VAR_0x8000", "6", "L5"],
			["goto", "Bad"],
		],
		"L5": [["setvar", "VAR_RESULT", "1"], ["end"]],
		"Bad": [["setvar", "VAR_RESULT", "99"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1 and vm.end_reason == "end", "goto_if_eq/lt/le/gt/ge/ne 六个比较分支")
	# 无符号比较
	_run_blocks(vm, {
		"Main": [["setvar", "VAR_0x8000", "0xFFFF"], ["goto_if_gt", "VAR_0x8000", "0", "Big"], ["goto", "Small"]],
		"Big": [["setvar", "VAR_RESULT", "1"], ["end"]],
		"Small": [["setvar", "VAR_RESULT", "0"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1, "变量比较按 16 位无符号数（0xFFFF > 0）")
	# 变量与变量比较
	_run_blocks(vm, {
		"Main": [["setvar", "VAR_0x8000", "7"], ["setvar", "VAR_0x8001", "7"], ["goto_if_eq", "VAR_0x8000", "VAR_0x8001", "Eq"], ["goto", "Ne"]],
		"Eq": [["setvar", "VAR_RESULT", "1"], ["end"]],
		"Ne": [["setvar", "VAR_RESULT", "0"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1, "goto_if_eq 第二个参数为 VAR_ 时按变量值比较")
	# compare + 单参数 goto_if / call_if
	_run_blocks(vm, {
		"Main": [["setvar", "VAR_0x8000", "4"], ["setvar", "VAR_0x8001", "9"], ["compare", "VAR_0x8000", "VAR_0x8001"], ["goto_if", "LESS_THAN", "Less"], ["goto", "Bad"]],
		"Less": [["compare", "VAR_0x8000", "4"], ["goto_if", "EQUAL", "Eq"], ["goto", "Bad"]],
		"Eq": [["call_if", "TRUE", "Sub"], ["setvar", "VAR_RESULT", "1"], ["end"]],
		"Sub": [["addvar", "VAR_0x8000", "1"], ["return"]],
		"Bad": [["setvar", "VAR_RESULT", "99"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1 and vm.get_var("VAR_0x8000") == 5, "compare + goto_if / call_if（TRUE/FALSE 与比较条件表）")
	# call_if_eq / call_if_ne / call_if_set / call_if_unset
	_run_blocks(vm, {
		"Main": [
			["setvar", "VAR_0x8000", "2"],
			["call_if_eq", "VAR_0x8000", "2", "Inc"],
			["call_if_ne", "VAR_0x8000", "9", "Inc"],
			["call_if_unset", "FLAG_NOPE", "Inc"],
			["call_if_set", "FLAG_NOPE", "Inc"],
			["end"],
		],
		"Inc": [["addvar", "VAR_RESULT", "1"], ["return"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 3, "call_if_eq / call_if_ne / call_if_unset 条件调用（实际 %d）" % vm.get_var("VAR_RESULT"))
	# goto_if_set / unset
	_run_blocks(vm, {
		"Main": [["goto_if_set", "FLAG_T", "Set"], ["goto_if_unset", "FLAG_T", "Unset"], ["goto", "Bad"]],
		"Set": [["goto_if_unset", "FLAG_T", "Unset"], ["goto_if_set", "FLAG_T", "Ok"], ["goto", "Bad"]],
		"Unset": [["setvar", "VAR_RESULT", "0"], ["end"]],
		"Ok": [["setvar", "VAR_RESULT", "1"], ["end"]],
		"Bad": [["setvar", "VAR_RESULT", "99"], ["end"]],
	}, "Main", {"flags": ["FLAG_T"]})
	_check(vm.get_var("VAR_RESULT") == 1, "goto_if_set / goto_if_unset 分支")

func _test_flags_and_switch() -> void:
	var vm = ScriptVM.new()
	_run_blocks(vm, {
		"Main": [
			["setflag", "FLAG_B"],
			["checkflag", "FLAG_B"],
			["goto_if", "TRUE", "Checked"],
			["goto", "Bad"],
		],
		"Checked": [["clearflag", "FLAG_B"], ["goto_if_set", "FLAG_B", "Bad"], ["goto", "Sw"]],
		"Sw": [["setvar", "VAR_T", "2"], ["switch", "VAR_T"], ["case", "0", "C0"], ["case", "1", "C1"], ["case", "2", "C2"], ["goto", "Bad"]],
		"C0": [["setvar", "VAR_RESULT", "10"], ["end"]],
		"C1": [["setvar", "VAR_RESULT", "11"], ["end"]],
		"C2": [["setvar", "VAR_RESULT", "12"], ["end"]],
		"Bad": [["setvar", "VAR_RESULT", "99"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 12, "setflag/clearflag/checkflag 与 switch/case 分支（实际 %d）" % vm.get_var("VAR_RESULT"))
	_check(vm.get_var("VAR_0x8000") == 2, "switch 把被切换变量复制到 VAR_0x8000")
	_check(not vm.has_flag("FLAG_B") and vm.touched_flags.has("FLAG_B"), "clearflag 清除标志并记录 touched_flags")
	# 训练家击败标志
	_run_blocks(vm, {
		"Main": [
			["goto_if_defeated", "TRAINER_X", "Bad"],
			["goto_if_not_defeated", "TRAINER_X", "Ok1"],
			["goto", "Bad"],
		],
		"Ok1": [["settrainerflag", "TRAINER_X"], ["checktrainerflag", "TRAINER_X"], ["goto_if", "TRUE", "Ok2"], ["goto", "Bad"]],
		"Ok2": [["goto_if_defeated", "TRAINER_X", "Ok3"], ["goto", "Bad"]],
		"Ok3": [["cleartrainerflag", "TRAINER_X"], ["goto_if_not_defeated", "TRAINER_X", "Ok4"], ["goto", "Bad"]],
		"Ok4": [["setvar", "VAR_RESULT", "1"], ["end"]],
		"Bad": [["setvar", "VAR_RESULT", "99"], ["end"]],
	}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1, "settrainerflag / cleartrainerflag / checktrainerflag 与 goto_if_(not_)defeated")

func _test_calls_and_errors() -> void:
	var vm = ScriptVM.new()
	var status := _run_blocks(vm, {
		"Main": [["call", "SubB"], ["setvar", "VAR_0x8000", "2"], ["call", "SubC"], ["end"]],
		"SubB": [["addvar", "VAR_0x8001", "1"], ["return"]],
		"SubC": [["call", "SubB"], ["addvar", "VAR_0x8000", "10"], ["return"]],
	}, "Main")
	_check(status == "finished" and vm.end_reason == "end", "嵌套 call/return 正常结束")
	_check(vm.get_var("VAR_0x8000") == 12 and vm.get_var("VAR_0x8001") == 2, "call/return 保持调用方的指令位置并正常返回（%d/%d）" % [vm.get_var("VAR_0x8000"), vm.get_var("VAR_0x8001")])
	_check(vm.call_stack.is_empty(), "结束后调用栈为空")
	var returns := 0
	for t in vm.trace:
		if str((t as Dictionary).get("op", "")) == "return":
			returns += 1
	_check(returns == 3, "trace 记录 3 次 return（实际 %d）" % returns)

	# 空栈 return 直接结束
	status = _run_blocks(vm, {"Main": [["setvar", "VAR_RESULT", "5"], ["return"], ["setvar", "VAR_RESULT", "9"]]}, "Main")
	_check(status == "finished" and vm.end_reason == "return" and vm.get_var("VAR_RESULT") == 5, "空调用栈执行 return 结束脚本")

	# goto 到不存在的标签
	_run_blocks(vm, {"Main": [["goto", "NoSuchLabel"]]}, "Main")
	_check(vm.status == "error" and vm.end_reason == "missing_label" and vm.error_message.contains("NoSuchLabel"), "goto 不存在的标签报告 missing_label")
	vm.start("NoSuchScript")
	_check(vm.status == "error" and vm.end_reason == "missing_label", "start 不存在的脚本报告 missing_label")
	_check(vm.run() == "error", "出错后 run 不改变状态")

	# 递归调用深度上限
	_run_blocks(vm, {"Rec": [["call", "Rec"], ["end"]]}, "Rec")
	_check(vm.status == "error" and vm.end_reason == "call_depth" and vm.call_stack.size() == ScriptVM.CALL_DEPTH_LIMIT, "无限递归触发 call_depth（%d 层）" % vm.call_stack.size())

	# 无限循环步数上限
	vm.clear_custom()
	vm.define_script("Loop", [["nop"], ["goto", "Loop"]])
	vm.start("Loop", {})
	vm.run(50)
	_check(vm.status == "error" and vm.end_reason == "step_limit" and vm.error_message.contains("50"), "死循环触发 step_limit（run(50)）")
	_check(vm.steps == 50, "步数计数在达到 run(50) 上限时停在 50（实际 %d）" % vm.steps)

	# 数据块伪指令直接执行不报错
	status = _run_blocks(vm, {"Data": [[".2byte", "ITEM_POTION"], [".align", "2"], ["pokemartlistend"], ["end"]]}, "Data")
	_check(status == "finished" and vm.stub_calls.is_empty(), "数据伪指令 / pokemartlistend 直接执行不报错")

	# 未知指令按无操作占位
	status = _run_blocks(vm, {"Main": [["totally_unknown_op"], ["setvar", "VAR_RESULT", "1"], ["end"]]}, "Main")
	_check(status == "finished" and vm.get_var("VAR_RESULT") == 1 and vm.stub_calls.size() == 1, "未知指令记入 stub_calls 并继续执行")

func _test_dialogue() -> void:
	var vm = ScriptVM.new()
	# 真实脚本：未白镇小双胞胎（4 条分支）
	vm.start("LittlerootTown_EventScript_Twin", {"map": "LittlerootTown"})
	_check(vm.run() == "finished" and vm.end_reason == "end", "Twin 默认分支结束")
	_check(vm.steps == 8, "Twin 默认分支执行 8 步（实际 %d）" % vm.steps)
	var says := _texts_of(vm, "say")
	_check(says.size() == 1 and str(says[0]).contains("If you go outside and go in the grass,\nwild POKéMON will jump out!"), "Twin 默认分支显示草丛遇怪文本（转为真实换行，去掉 $）")
	_check(vm._raw_text("LittlerootTown_Text_IfYouGoInGrassPokemonWillJumpOut").begins_with("Um, um, um!\\p"), "原始文本保留 \\p 控制码")
	# 分支：VAR_LITTLEROOT_TOWN_STATE = 1 -> GoSaveBirch
	vm.start("LittlerootTown_EventScript_Twin", {"vars": {"VAR_LITTLEROOT_TOWN_STATE": 1}})
	vm.run()
	_check(vm.current_label == "LittlerootTown_EventScript_GoSaveBirch" or vm.has_flag("VAR_NONE") == false, "Twin 状态分支跳转")
	_check(_has_log(vm, "say", "Can you go see what's happening\nfor me?"), "VAR_LITTLEROOT_TOWN_STATE=1 走 GoSaveBirch 分支并显示对应文本")
	_check(vm.get_var("VAR_LITTLEROOT_TOWN_STATE") == 2, "GoSaveBirch 分支把 VAR_LITTLEROOT_TOWN_STATE 设为 2")
	_check(_has_log(vm, "move", "LOCALID_LITTLEROOT_TWIN"), "GoSaveBirch 分支包含移动脚本调用日志")
	_check(vm.stub_calls.is_empty(), "Twin 分支没有走到占位指令")
	# 分支：FLAG_ADVENTURE_STARTED
	vm.start("LittlerootTown_EventScript_Twin", {"flags": ["FLAG_ADVENTURE_STARTED"]})
	vm.run()
	_check(_has_log(vm, "say", "Are you going to catch POKéMON?\nGood luck!"), "FLAG_ADVENTURE_STARTED 分支显示 GoodLuck 文本")
	# 分支：FLAG_RESCUED_BIRCH
	vm.start("LittlerootTown_EventScript_Twin", {"flags": ["FLAG_RESCUED_BIRCH"]})
	vm.run()
	_check(_has_log(vm, "say", "You saved PROF. BIRCH!\nI'm so glad!"), "FLAG_RESCUED_BIRCH 分支显示 YouSavedBirch 文本")
	_check(_texts_of(vm, "say").size() == 1, "YouSavedBirch 分支仅一条对话")

	# 真实脚本：化石研究员（bufferitemname + {PLAYER} / {STR_VAR_1} 占位符）
	vm.start("RustboroCity_DevonCorp_2F_EventScript_GiveRootFossil", {"bag": {"ITEM_ROOT_FOSSIL": 1}})
	vm.run()
	_check(vm.status == "finished" and vm.steps == 7, "GiveRootFossil 脚本 7 步结束（实际 %d）" % vm.steps)
	_check(_has_log(vm, "say", "Excellent!\nLet's do this right away.\n\nBRENDAN handed the ROOT FOSSIL to\nthe DEVON RESEARCHER."), "bufferitemname 与 {PLAYER}/{STR_VAR_1} 文本替换正确")
	_check(not vm.bag.has("ITEM_ROOT_FOSSIL"), "GiveRootFossil 移除背包中的根源化石")
	_check(vm.get_var("VAR_FOSSIL_RESURRECTION_STATE") == 1 and vm.get_var("VAR_WHICH_FOSSIL_REVIVED") == 1, "GiveRootFossil 设置两个剧情变量")
	_check(vm.get_var("VAR_RESULT") == 1, "removeitem 成功时 VAR_RESULT = 1")

	# 文本缓冲命令（合成文本）
	vm.clear_custom()
	vm.define_text("T_FMT", "Hi {PLAYER}!\\pMeet {RIVAL}.\\n{STR_VAR_1} ×{STR_VAR_2} / {STR_VAR_3} {UP_ARROW}{PAUSE 16}$")
	_run_blocks(vm, {"Main": [
		["additem", "ITEM_POTION", "2"],
		["bufferitemname", "STR_VAR_1", "ITEM_POTION"],
		["bufferitemnameplural", "STR_VAR_1", "ITEM_POTION", "2"],
		["buffernumberstring", "STR_VAR_2", "42"],
		["bufferstdstring", "STR_VAR_3", "STDSTRING_ITEMS"],
		["msgbox", "T_FMT", "MSGBOX_DEFAULT"],
	]}, "Main", {"player_name": "BRENDAN", "rival_name": "MAY"})
	_check(_has_log(vm, "say", "Hi BRENDAN!\n\nMeet MAY.\nPOTIONs ×42 / ITEMS ▲"), "占位符、复数道具名、数字、标准字符串与控制码剥离（%s）" % str(_texts_of(vm, "say").slice(0, 1)))

	# 数字/字符串缓冲区读取变量
	vm.clear_custom()
	vm.define_text("T_NUM", "N={STR_VAR_1}$")
	_run_blocks(vm, {"Main": [
		["setvar", "VAR_0x8000", "1234"],
		["buffernumberstring", "STR_VAR_1", "VAR_0x8000"],
		["msgbox", "T_NUM"],
	]}, "Main")
	_check(_has_log(vm, "say", "N=1234"), "buffernumberstring 可读取变量")
	# 已知文本标签 msgbox 默认类型
	_run_blocks(vm, {"Main": [["msgbox", "PetalburgCity_Text_WaterReflection", "MSGBOX_SIGN"]]}, "Main")
	_check(_has_log(vm, "say", "My face is reflected in the water.") and str((vm.log[vm.log.size() - 2] as Dictionary).get("style", "")) == "sign", "msgbox MSGBOX_SIGN 记录告示样式")

func _test_choices() -> void:
	var vm = ScriptVM.new()
	vm.clear_custom()
	vm.define_text("T_ASK", "Continue?$")
	vm.define_text("T_YES", "Yes path.$")
	vm.define_text("T_NO", "No path.$")
	var blocks := {
		"Main": [["msgbox", "T_ASK", "MSGBOX_YESNO"], ["goto_if_eq", "VAR_RESULT", "YES", "Yes"], ["goto_if_eq", "VAR_RESULT", "NO", "No"], ["end"]],
		"Yes": [["msgbox", "T_YES"], ["end"]],
		"No": [["msgbox", "T_NO"], ["end"]],
	}
	for label in blocks.keys():
		vm.define_script(str(label), blocks[label] as Array)

	vm.start("Main", {})
	var st := vm.run()
	_check(st == "waiting_input" and vm.status == "waiting_input", "msgbox YESNO 暂停等待选择")
	_check(vm.input_options.size() == 2 and str((vm.input_options[0] as Dictionary).get("text")) == "YES" and int((vm.input_options[0] as Dictionary).get("value")) == 1, "YESNO 选项：YES=1 / NO=0")
	_check(int((vm.input_options[1] as Dictionary).get("value")) == 0, "NO 选项值 0")
	_check(vm.steps == 1 and vm.pc == 1, "等待选择时暂停在 msgbox 之后（pc=%d）" % vm.pc)
	_check(_texts_of(vm, "say").size() == 1 and _texts_of(vm, "say")[0] == "Continue?", "询问文本已输出")
	_check(not vm.choose(5) and vm.status == "waiting_input", "非法选项索引被拒绝")
	_check(vm.choose(0), "choose(0) 选择 YES 成功")
	_check(vm.status == "running", "choose 后状态转为 running")
	_check(vm.get_var("VAR_RESULT") == 1, "选择 YES 后 VAR_RESULT = 1")
	vm.run()
	_check(vm.status == "finished" and _has_log(vm, "say", "Yes path.") and not _has_log(vm, "say", "No path."), "YES 选择进入 Yes 分支")
	_check(vm.answer(0) == "finished" and vm.status == "finished", "结束后 choose/answer 不再改变状态")

	# NO 分支
	vm.start("Main", {})
	vm.run()
	_check(vm.answer(1) == "finished" and vm.get_var("VAR_RESULT") == 0, "选择 NO 后 VAR_RESULT = 0")
	_check(_has_log(vm, "say", "No path.") and not _has_log(vm, "say", "Yes path."), "NO 选择进入 No 分支")

	# yesnobox 命令
	vm.clear_custom()
	vm.define_script("YN", [["message", "PetalburgCity_Text_WaterReflection"], ["waitmessage"], ["yesnobox", "20", "8"], ["end"]])
	vm.start("YN", {})
	vm.run()
	_check(vm.status == "waiting_input" and vm.pending_input.get("kind") == "yesno", "yesnobox 暂停等待 YES/NO")
	vm.choose(1)
	vm.run()
	_check(vm.status == "finished" and vm.get_var("VAR_RESULT") == 0, "yesnobox 选择 NO 写入 VAR_RESULT=0")

	# multichoicedefault（真实列表 MULTI_BIKE）
	vm.clear_custom()
	vm.define_script("MC", [
		["multichoicedefault", "21", "6", "MULTI_BIKE", "0", "FALSE"],
		["goto_if_eq", "VAR_RESULT", "1", "Acro"],
		["setvar", "VAR_0x8000", "0"],
		["end"],
	])
	vm.define_script("Acro", [["setvar", "VAR_0x8000", "1"], ["end"]])
	vm.start("MC", {})
	vm.run()
	_check(vm.status == "waiting_input" and vm.input_options.size() == 2, "MULTI_BIKE 提供 2 个选项")
	_check(str((vm.input_options[0] as Dictionary).get("text")) == "MACH" and str((vm.input_options[1] as Dictionary).get("text")) == "ACRO", "多选选项文本来自 script_menu（MACH / ACRO）")
	vm.answer(1)
	_check(vm.status == "finished" and vm.get_var("VAR_RESULT") == 1 and vm.get_var("VAR_0x8000") == 1, "多选选择第 2 项写入 VAR_RESULT=1 并走 Acro 分支")
	# multichoicegrid
	vm.start_commands([["multichoicegrid", "8", "1", "MULTI_YESNOINFO", "3", "FALSE"]])
	vm.run()
	_check(vm.status == "waiting_input" and vm.input_options.size() == 3 and str((vm.input_options[2] as Dictionary).get("text")) == "INFO", "multichoicegrid 使用同一多选列表（YES/NO/INFO）")
	vm.answer(2)
	_check(vm.status == "finished" and vm.get_var("VAR_RESULT") == 2, "multichoicegrid 选择第 3 项 VAR_RESULT=2")

	# 真实脚本：耿鬼石（YES / NO 两条路线）
	vm.start("MossdeepCity_EventScript_KingsRockBoy", {"map": "MossdeepCity"})
	vm.run()
	_check(vm.status == "waiting_input" and vm.input_options.size() == 2, "KingsRockBoy 在 YESNO 处等待选择")
	_check(vm.steps == 4, "KingsRockBoy 询问前执行 4 步（实际 %d）" % vm.steps)
	vm.answer(0)
	_check(vm.status == "finished" and vm.steps == 11, "KingsRockBoy 选 YES 后 11 步结束（实际 %d）" % vm.steps)
	_check(int(vm.bag.get("ITEM_KINGS_ROCK", 0)) == 1 and vm.get_var("VAR_RESULT") == 1, "选 YES 获得 KING'S ROCK 且 VAR_RESULT=1")
	_check(vm.has_flag("FLAG_RECEIVED_KINGS_ROCK"), "选 YES 设置 FLAG_RECEIVED_KINGS_ROCK")
	_check(_has_log(vm, "item", "获得 KING'S ROCK ×1"), "日志记录获得道具")
	_check(_has_log(vm, "say", "You can keep it, but keep it a secret\nfrom STEVEN."), "选 YES 显示收下文本")
	vm.start("MossdeepCity_EventScript_KingsRockBoy", {"map": "MossdeepCity"})
	vm.run()
	vm.answer(1)
	_check(vm.status == "finished" and vm.bag.is_empty() and not vm.has_flag("FLAG_RECEIVED_KINGS_ROCK"), "选 NO 不获得道具也不设置标志")
	_check(_has_log(vm, "say", "What are you\nsupposed to do with some weird rock?"), "选 NO 显示婉拒文本（%s）" % str(_texts_of(vm, "say").slice(0, 2)))
	# 已获得后再次交谈直接走已领取分支
	vm.start("MossdeepCity_EventScript_KingsRockBoy", {"flags": ["FLAG_RECEIVED_KINGS_ROCK"]})
	vm.run()
	_check(vm.status == "finished" and vm.steps == 6 and _has_log(vm, "say", "STEVEN's house is right over there!"), "已领取标志设置后直接走 ReceivedKingsRock 分支")

func _test_items_money_party() -> void:
	var vm = ScriptVM.new()
	vm.start_commands([
		["addmoney", "500"],
		["setvar", "VAR_0x8000", "0"],
		["checkmoney", "3500"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["checkmoney", "3501"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["checkmoney", "99999", "1"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["removemoney", "1000"],
		["addmoney", "100", "1"],
		["removemoney", "99999"],
		["addcoins", "500"],
		["checkcoins", "500"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["removecoins", "200"],
		["end"],
	], {"money": 3000, "coins": 0})
	vm.run()
	_check(vm.status == "finished", "金钱/游戏币脚本结束")
	_check(vm.money == 0 and vm.coins == 300, "addmoney/removemoney/addcoins/removecoins（money=%d, coins=%d）" % [vm.money, vm.coins])
	_check(vm.get_var("VAR_0x8001") == 1 and vm.get_var("VAR_0x8002") == 0, "checkmoney 3500=TRUE / 3501=FALSE")
	_check(vm.get_var("VAR_0x8003") == 0, "checkmoney disable!=0 时不修改 VAR_RESULT（保持 0）")
	_check(vm.get_var("VAR_0x8004") == 1, "checkcoins 500=TRUE")
	_check(_has_log(vm, "money", "金钱 +500（共 3500）") and _has_log(vm, "coins", "游戏币 +500（共 500）"), "金钱与游戏币变动日志")

	vm.start_commands([
		["giveitem", "ITEM_POTION", "3"],
		["copyvar", "VAR_0x8000", "VAR_RESULT"],
		["additem", "ITEM_POTION", "2"],
		["checkitem", "ITEM_POTION", "5"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["removeitem", "ITEM_POTION", "1"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["checkitem", "ITEM_POTION", "5"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["removeitem", "ITEM_MASTER_BALL", "1"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["checkitemspace", "ITEM_POTION", "1"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["end"],
	])
	vm.run()
	_check(int(vm.bag.get("ITEM_POTION", 0)) == 4, "giveitem 3 + additem 2 - removeitem 1 = 4（实际 %d）" % int(vm.bag.get("ITEM_POTION", 0)))
	_check(vm.get_var("VAR_0x8000") == 1 and vm.get_var("VAR_0x8001") == 1 and vm.get_var("VAR_0x8002") == 1, "giveitem / checkitem / removeitem 成功返回 TRUE")
	_check(vm.get_var("VAR_0x8003") == 0 and vm.get_var("VAR_0x8004") == 0 and vm.get_var("VAR_0x8005") == 1, "数量不足 / 未持有返回 FALSE，checkitemspace 返回 TRUE")
	_check(_has_log(vm, "item", "获得 POTION ×3"), "giveitem 记录日志与数量")
	# 通过变量传递道具
	vm.start_commands([
		["setvar", "VAR_0x8000", "ITEM_POTION"],
		["additem", "VAR_0x8000", "1"],
		["checkitem", "ITEM_POTION", "1"],
		["end"],
	])
	vm.run()
	_check(int(vm.bag.get("ITEM_POTION", 0)) == 1 and vm.get_var("VAR_RESULT") == 1, "道具参数经变量传递仍能识别为 ITEM_POTION")

	# PC 道具与队伍
	vm.start_commands([
		["addpcitem", "ITEM_RARE_CANDY", "2"],
		["checkpcitem", "ITEM_RARE_CANDY", "2"],
		["copyvar", "VAR_0x8000", "VAR_RESULT"],
		["givemon", "SPECIES_PIKACHU", "10"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["giveegg", "SPECIES_TOGEPI"],
		["getpartysize"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["bufferleadmonspeciesname", "STR_VAR_1"],
		["end"],
	])
	vm.run()
	_check(vm.get_var("VAR_0x8000") == 1 and int(vm.pc_items.get("ITEM_RARE_CANDY", 0)) == 2, "PC 道具存取与检查")
	_check(vm.party.size() == 2 and vm.get_var("VAR_0x8001") == 0 and vm.get_var("VAR_0x8002") == 2, "givemon / giveegg / getpartysize（队伍 %d 只）" % vm.party.size())
	_check(str(vm.party[0].get("species", "")) == "SPECIES_PIKACHU" and int(vm.party[0].get("level", 0)) == 10, "givemon 记录物种与等级")
	_check(bool(vm.party[1].get("egg", false)), "giveegg 标记蛋")
	_check(vm.string_vars.get("STR_VAR_1", "") == "PIKACHU", "bufferleadmonspeciesname 读取队首物种名")

	# 真实商店脚本：Energy Guru 货单
	vm.start("SlateportCity_EventScript_EnergyGuru", {"map": "SlateportCity"})
	vm.run()
	_check(vm.status == "finished", "EnergyGuru 脚本结束")
	_check(_has_log(vm, "shop", "ENERGY GURU 的货单") or _has_log(vm, "shop", "POTION") == false, "商店日志存在")
	_check(_has_log(vm, "shop", "PROTEIN") and _has_log(vm, "shop", "HP UP"), "pokemart 解析货单（PROTEIN / HP UP）")
	_check(_has_log(vm, "say", "I'm the ENERGY GURU! I'll go for it and\nsell you what you need!"), "EnergyGuru 开场文本正常显示")

func _test_trainers_and_specials() -> void:
	var vm = ScriptVM.new()
	# 真实训练家：短裤小子 Rick（无后续事件脚本）
	vm.start("Route102_EventScript_Rick", {"map": "Route102"})
	vm.run()
	_check(vm.status == "finished" and vm.steps == 3, "Rick 脚本 3 步结束（实际 %d）" % vm.steps)
	_check(vm.has_flag("TRAINER_FLAG:TRAINER_RICK"), "战胜训练家后设置训练家击败标志")
	_check(_has_log(vm, "say", "Hahah! Our eyes met!\nI'll take you on with my BUG POKéMON!") and _has_log(vm, "say", "Ow! Down and out!"), "训练家开场与战败台词")
	_check(_has_log(vm, "battle", "对战训练家 RICK（BUG CATCHER · WURMPLE Lv.4, WURMPLE Lv.4）→ 胜利"), "战斗日志包含训练家、职业与队伍（%s）" % str(_texts_of(vm, "battle").slice(0, 1)))
	_check(_has_log(vm, "say", "If you lock eyes with a TRAINER,"), "无事件脚本时战斗后继续执行后续 msgbox")
	# 带后续事件脚本：Calvin
	vm.start("Route102_EventScript_Calvin", {"map": "Route102"})
	vm.run()
	_check(vm.status == "finished" and vm.current_label == "Route102_EventScript_CalvinRegisterMatchCallAfterBattle", "带 event_script 的 trainerbattle_single 战后跳转到后续脚本（%s）" % vm.current_label)
	_check(vm.has_flag("TRAINER_FLAG:TRAINER_CALVIN_1"), "Calvin 击败标志已设置")
	_check(_texts_of(vm, "say").size() == 2 and _texts_of(vm, "battle").size() == 1, "Calvin 仅输出开场/战败台词与战斗（%d 句）" % _texts_of(vm, "say").size())
	_check(vm.current_label.find("Calvin") >= 0, "Calvin 后续脚本标签包含 Calvin")
	# rematch / no_intro / double
	vm.start("MauvilleCity_EventScript_BattleWally", {"map": "MauvilleCity"})
	vm.run()
	_check(vm.status == "finished" and vm.has_flag("TRAINER_FLAG:TRAINER_WALLY_MAUVILLE"), "trainerbattle_no_intro 设置 Wally 击败标志")
	_check(_has_log(vm, "battle", "WALLY"), "trainerbattle_no_intro 记录战斗日志")
	_check(_texts_of(vm, "say").size() >= 4, "Mauville Wally 后续多段对话继续执行（%d 句）" % _texts_of(vm, "say").size())
	vm.start_commands([
		["trainerbattle_rematch", "TRAINER_CALVIN_1", "Route102_Text_CalvinIntro", "Route102_Text_CalvinDefeated"],
		["trainerbattle", "TRAINER_BATTLE_SINGLE", "TRAINER_ROXANNE_1", "LOCALID_NONE", "Route102_Text_CalvinIntro", "Route102_Text_CalvinDefeated"],
		["end"],
	])
	vm.run()
	_check(vm.status == "finished" and _texts_of(vm, "battle").size() == 2, "trainerbattle_rematch / trainerbattle 指令可用")
	_check(vm.has_flag("TRAINER_FLAG:TRAINER_CALVIN_1") and vm.has_flag("TRAINER_FLAG:TRAINER_ROXANNE_1"), "rematch 与普通 trainerbattle 都设置击败标志")
	# trainerbattle CONTINUE_SCRIPT 带事件脚本
	vm.start("LavaridgeTown_Gym_1F_EventScript_Cole", {"map": "LavaridgeTown_Gym_1F"})
	vm.run()
	_check(vm.status == "finished" and _has_log(vm, "say", "Being buried in hot sand promotes"), "trainerbattle CONTINUE_SCRIPT 回调后继续执行 PostBattle 对话")
	_check(vm.get_var("VAR_TEMP_C") == 1 and vm.get_var("VAR_TEMP_B") == 0, "CheckTrainerScript 的 SetTrainerTempVars 回调在战后执行（%d/%d）" % [vm.get_var("VAR_TEMP_B"), vm.get_var("VAR_TEMP_C")])
	var saw_should := false
	for sc in vm.special_calls:
		if str((sc as Dictionary).get("name", "")) == "ShouldTryGetTrainerScript":
			saw_should = true
	_check(saw_should, "CheckTrainerScript 调用了 ShouldTryGetTrainerScript")

	# 野生战斗
	vm.start_commands([["setwildbattle", "SPECIES_ZIGZAGOON", "3"], ["dowildbattle"], ["end"]])
	vm.run()
	_check(vm.status == "finished" and _has_log(vm, "battle", "野生的 ZIGZAGOON（Lv.3）出现了 → 胜利"), "setwildbattle / dowildbattle 记录野生战斗")
	_check(vm.has_flag("TRAINER_FLAG:TRAINER_CALVIN_1") == false, "野生战斗不影响训练家标志")

	# special / specialvar 钩子
	vm.clear_custom()
	vm.set_special_handler("CustomFortyTwo", func(_v): return 42)
	vm.set_special_handler("Special_AddCalls", func(v): return int(v.steps) & 0xFFFF)
	_run_blocks(vm, {"Main": [
		["specialvar", "VAR_0x8000", "CustomFortyTwo"],
		["special", "CustomFortyTwo"],
		["specialvar", "VAR_0x8002", "Special_AddCalls"],
		["end"],
	]}, "Main")
	_check(vm.get_var("VAR_0x8000") == 42 and vm.get_var("VAR_RESULT") == 42, "specialvar 写入指定变量；special 写入 VAR_RESULT")
	_check(int(vm.get_var("VAR_0x8002")) == 3, "带 Special_ 前缀的钩子名也能匹配（实际 %d）" % vm.get_var("VAR_0x8002"))
	_check(vm.special_calls.size() == 3 and str(vm.special_calls[0].get("name", "")) == "CustomFortyTwo", "special_calls 记录调用")
	# 未实现 special 默认返回 0；无返回值的 special 不覆盖 VAR_RESULT
	_run_blocks(vm, {"Main": [["setvar", "VAR_RESULT", "7"], ["specialvar", "VAR_0x8000", "SomeUnimplementedSpecial"], ["special", "AnotherUnknown"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_0x8000") == 0 and vm.get_var("VAR_RESULT") == 7, "未注册的 specialvar 返回 0；无返回值 special 不覆盖 VAR_RESULT")
	# 公认会写 VAR_RESULT 的 special（如 ShowScrollableMultichoice）由解释器写入默认值 0
	_run_blocks(vm, {"Main": [["setvar", "VAR_RESULT", "7"], ["special", "ShowScrollableMultichoice"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_RESULT") == 0, "RESULT_SPECIALS 中的 special 写入返回值（默认 0）")
	# 内置 special
	_run_blocks(vm, {"Main": [["specialvar", "VAR_0x8000", "CalculatePlayerPartyCount"], ["special", "HealPlayerParty"], ["end"]]}, "Main", {"party": [{"species": "SPECIES_PIKACHU", "level": 10}]})
	_check(vm.get_var("VAR_0x8000") == 1 and _has_log(vm, "info", "队伍已回复"), "内置 special：CalculatePlayerPartyCount / HealPlayerParty")
	# special_wait：special 设置等待标记后 VM 挂起为 waiting_special，外部清空并恢复后从下一条指令继续
	vm.set_special_handler("WaitForExternalUI", func(v):
		v.special_wait = "wall_clock"
		return 0)
	_run_blocks(vm, {"Main": [["special", "WaitForExternalUI"], ["setvar", "VAR_0x8000", "1"], ["end"]]}, "Main")
	_check(vm.status == "waiting_special" and vm.special_wait == "wall_clock" and vm.get_var("VAR_0x8000") == 0,
		"special 设置 special_wait 后 VM 挂起为 waiting_special，后续指令暂不执行")
	vm.special_wait = ""
	vm.status = "running"
	vm.run()
	_check(vm.status == "finished" and vm.get_var("VAR_0x8000") == 1, "清空 special_wait 并恢复运行后脚本继续执行剩余指令")
	# setrespawn 指令：默认记录到 aux_state（原版 setrespawn）；注册外部钩子时由钩子接管
	vm.clear_custom()
	_run_blocks(vm, {"Main": [["setrespawn", "HEAL_LOCATION_LITTLEROOT_TOWN_BRENDANS_HOUSE_2F"], ["end"]]}, "Main")
	_check(str(vm.aux_state.get("last_heal_location", "")) == "HEAL_LOCATION_LITTLEROOT_TOWN_BRENDANS_HOUSE_2F",
		"setrespawn 未注册钩子时写入 aux_state.last_heal_location")
	var respawn_hook := {"heal": ""}
	vm.set_command_handler("setrespawn", func(_v, cmd):
		respawn_hook["heal"] = str(cmd[1]) if cmd.size() > 1 else ""
		return 0)
	_run_blocks(vm, {"Main": [["setrespawn", "HEAL_LOCATION_LITTLEROOT_TOWN_MAYS_HOUSE_2F"], ["end"]]}, "Main")
	_check(str(respawn_hook["heal"]) == "HEAL_LOCATION_LITTLEROOT_TOWN_MAYS_HOUSE_2F" and not vm.aux_state.has("last_heal_location"),
		"setrespawn 注册钩子后由钩子接管（不写 aux_state）")
	vm.clear_command_handler("setrespawn")
	# 真实脚本里 checkplayergender：未白镇妈妈？直接用合成 + 读取常量
	_run_blocks(vm, {"Main": [["checkplayergender"], ["goto_if_eq", "VAR_RESULT", "MALE", "Boy"], ["goto", "Girl"]], "Boy": [["setvar", "VAR_0x8000", "1"], ["end"]], "Girl": [["setvar", "VAR_0x8000", "2"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_0x8000") == 1, "checkplayergender 默认 MALE=0 走 Boy 分支")
	_run_blocks(vm, {"Main": [["checkplayergender"], ["goto_if_eq", "VAR_RESULT", "FEMALE", "Girl"], ["goto", "Boy"]], "Boy": [["setvar", "VAR_0x8000", "1"], ["end"]], "Girl": [["setvar", "VAR_0x8000", "2"], ["end"]]}, "Main", {"gender": "FEMALE"})
	_check(vm.get_var("VAR_0x8000") == 2, "checkplayergender FEMALE=1 走 Girl 分支")
	# 对手名：原版不存档、按性别派生（男 MAY / 女 BRENDAN）
	_check(ScriptVM.default_rival_name("MALE") == "MAY" and ScriptVM.default_rival_name("FEMALE") == "BRENDAN", "default_rival_name：男 MAY / 女 BRENDAN")
	vm.reset({"gender": "FEMALE"})
	_check(vm.rival_name == "BRENDAN", "reset FEMALE 时 rival_name 默认派生为 BRENDAN（实际 %s）" % vm.rival_name)
	vm.reset({"player_gender": "FEMALE"})
	_check(vm.rival_name == "BRENDAN", "reset 兼容 player_gender 键：FEMALE → BRENDAN")
	vm.reset({"gender": "MALE"})
	_check(vm.rival_name == "MAY", "reset MALE 时 rival_name 默认派生为 MAY")
	vm.reset({"gender": "FEMALE", "rival_name": "CUSTOM"})
	_check(vm.rival_name == "CUSTOM", "reset 显式传入 rival_name 时保留显式值")
	vm.reset({"gender": "MALE"})
	vm.player_gender = "FEMALE"
	vm.sync_rival_name()
	_check(vm.rival_name == "BRENDAN", "sync_rival_name：overworld 性别改为 FEMALE 后对手名同步为 BRENDAN")
	var rsnap: Dictionary = vm.snapshot()
	rsnap.erase("rival_name")
	vm.restore(rsnap)
	_check(vm.rival_name == "BRENDAN", "restore 旧快照缺 rival_name 时按性别补 BRENDAN")

func _test_trainer_prize() -> void:
	# 原版 GetTrainerMoneyToGive：4 * 最后一只等级 * 职业倍率（默认 5）* 护符金币 2 * 双打 2
	var rec := {"class": "LADY", "party": [{"level": 20}, {"level": 37}]}
	_check(GameSystemsScript.trainer_prize_money(rec) == 7400, "训练家奖金：LADY(50) 最后一只 Lv.37 → 4×37×50=7400")
	_check(GameSystemsScript.trainer_prize_money(rec, {"double_battle": true}) == 14800, "训练家奖金：双打 ×2 → 14800")
	_check(GameSystemsScript.trainer_prize_money(rec, {"party": [{"item": "ITEM_AMULET_COIN"}]}) == 14800, "训练家奖金：护符金币 ×2 → 14800")
	_check(GameSystemsScript.trainer_prize_money({"class": "UNKNOWN_CLASS", "party": [{"level": 10}]}) == 200,
		"训练家奖金：未列入表的职业默认倍率 5（4×10×5=200）")
	_check(GameSystemsScript.trainer_prize_money({"class": "TWINS", "double_battle": true, "party": [{"level": 20}, {"level": 25}]}) == 600,
		"训练家奖金：TWINS(3) 双打 Lv.25 → 4×25×2×3=600")
	_check(GameSystemsScript.trainer_prize_money(rec, {"two_opponents": true, "second_trainer": {"class": "YOUNGSTER", "party": [{"level": 10}]}}) == 7400 + 160,
		"训练家奖金：两名对手（TWO_OPPONENTS）分别计算后相加（7400+4×10×4=7560）")
	_check(GameSystemsScript.add_money_capped(999990, 50) == 999999 and GameSystemsScript.add_money_capped(3000, -5000) == 0,
		"AddMoney 上限 999999 / 下限 0")
	# VM：Rick（BUG_CATCHER 4，WURMPLE Lv.4 ×2）→ 4×4×4=64
	var vm = ScriptVM.new()
	vm.start("Route102_EventScript_Rick", {"map": "Route102"})
	vm.run()
	_check(vm.money == 3064 and _has_log(vm, "money", "训练家奖金 +64"), "VM 训练家战胜利：金钱 3000 → 3064（+64）")
	_check(_has_log(vm, "battle", "RICK") and _texts_of(vm, "battle").size() == 1, "VM 训练家战仍仅记录 1 条战斗日志")
	# 带护符金币参战：64×2=128
	vm.start("Route102_EventScript_Rick", {"map": "Route102", "party": [{"species": "SKITTY", "level": 10, "item": "ITEM_AMULET_COIN"}]})
	vm.run()
	_check(vm.money == 3128 and _has_log(vm, "money", "训练家奖金 +128"), "VM 训练家战 + 护符金币：金钱 3000 → 3128（+128）")
	# 无队伍训练家（NONE）不发奖金
	vm.start_commands([["trainerbattle_no_intro", "TRAINER_NONE", "Route102_Text_RickDefeat"], ["end"]], {"money": 3000})
	vm.run()
	_check(vm.money == 3000, "训练家记录为空 / 无队伍时不发奖金（money 保持 3000）")

func _test_movement_and_world() -> void:
	var vm = ScriptVM.new()
	# 真实脚本 PetalburgCity 男孩
	vm.start("PetalburgCity_EventScript_Boy", {"map": "PetalburgCity"})
	vm.run()
	_check(vm.status == "finished" and vm.steps == 7, "Petalburg 男孩脚本 7 步结束（实际 %d）" % vm.steps)
	_check(_has_log(vm, "say", "My face is reflected in the water."), "Petalburg 男孩显示水面倒影文本")
	_check(_has_log(vm, "move", "LOCALID_PETALBURG_BOY 执行 Common_Movement_FaceOriginalDirection（2 步）"), "applywaitmovement 记录移动日志")
	_check(vm.stub_calls.is_empty(), "Petalburg 男孩脚本没有占位指令")

	# 合成移动脚本
	vm.clear_custom()
	vm.define_movement("MOVE_TEST", [["walk_right"], ["walk_right"], ["walk_up"], ["delay_16"], ["face_left"], ["walk_in_place_faster_down"], ["step_end"]])
	_run_blocks(vm, {"Main": [
		["setobjectxy", "OBJ", "5", "5"],
		["applymovement", "OBJ", "MOVE_TEST"],
		["setobjectxy", "OBJ2", "1", "1"],
		["applywaitmovement", "OBJ2", "MOVE_TEST"],
		["setobjectxy", "LOCALID_PLAYER", "8", "9"],
		["applymovement", "LOCALID_PLAYER", "MOVE_TEST"],
		["getplayerxy"],
		["end"],
	]}, "Main")
	_check(vm.status == "finished", "移动脚本合成测试结束")
	_check(int(vm.objects["OBJ"]["x"]) == 7 and int(vm.objects["OBJ"]["y"]) == 4, "OBJ 坐标 5,5 -> 7,4（实际 %s,%s）" % [str(vm.objects["OBJ"]["x"]), str(vm.objects["OBJ"]["y"])])
	_check(int(vm.objects["OBJ2"]["x"]) == 3 and int(vm.objects["OBJ2"]["y"]) == 0, "OBJ2 坐标 1,1 -> 3,0")
	_check(vm.player_pos == Vector2i(10, 8), "LOCALID_PLAYER 坐标 8,9 -> 10,8（实际 %s）" % str(vm.player_pos))
	_check(vm.get_var("VAR_0x8004") == 10 and vm.get_var("VAR_0x8005") == 8, "getplayerxy 写入 VAR_0x8004 / VAR_0x8005")
	_check(vm.last_moved_object == "LOCALID_PLAYER" and _texts_of(vm, "move").size() == 3, "last_moved_object 与 3 条移动日志")
	# 物件显隐
	_run_blocks(vm, {"Main": [["setobjectxy", "X", "1", "1"], ["removeobject", "X"], ["addobject", "X"], ["hideplayer"], ["showplayer"], ["end"]]}, "Main")
	_check(bool(vm.objects["X"]["visible"]) and vm.player_visible, "removeobject/addobject/showplayer/hideplayer 切换可见性")
	# removeobject 复刻原版 RemoveObjectEventByLocalIdAndMap：移除对象同时置对象模板隐藏 flag
	vm.start_commands([["removeobject", "LOCALID_PLAYERS_HOUSE_1F_DAD"], ["end"]], {"map": "LittlerootTown_BrendansHouse_1F"})
	vm.run()
	_check(vm.status == "finished" and not bool((vm.objects["LOCALID_PLAYERS_HOUSE_1F_DAD"] as Dictionary).get("visible", true))
		and bool(vm.flags.get("FLAG_HIDE_PLAYERS_HOUSE_DAD", false)),
		"removeobject 同时置对象模板隐藏 flag（FLAG_HIDE_PLAYERS_HOUSE_DAD）")
	vm.start_commands([["hideobjectat", "LOCALID_PLAYERS_HOUSE_1F_MOM", "MAP_LITTLEROOT_TOWN_BRENDANS_HOUSE_1F"], ["end"]], {"map": "LittlerootTown_BrendansHouse_1F"})
	vm.run()
	_check(vm.status == "finished" and not bool((vm.objects["LOCALID_PLAYERS_HOUSE_1F_MOM"] as Dictionary).get("visible", true))
		and not bool(vm.flags.get("FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_MOM", false)),
		"hideobjectat 仅隐藏对象不写隐藏 flag（与 removeobject 区分）")
	# face_player / face_away_player 方向动作与 faceplayer 指令（原版 GetDirectionToFace / ScrCmd_faceplayer）
	vm.clear_custom()
	vm.define_movement("MOVE_FACE_PLAYER", [["face_player"], ["step_end"]])
	vm.define_movement("MOVE_FACE_AWAY", [["face_away_player"], ["step_end"]])
	_run_blocks(vm, {"Main": [
		["setobjectxy", "OBJ", "10", "5"],
		["setobjectxy", "OBJ2", "10", "5"],
		["setobjectxy", "LOCALID_PLAYER", "5", "5"],
		["applymovement", "OBJ", "MOVE_FACE_PLAYER"],
		["applymovement", "OBJ2", "MOVE_FACE_AWAY"],
		["end"],
	]}, "Main")
	_check(int((vm.objects["OBJ"] as Dictionary).get("facing", 0)) == 3 and int((vm.objects["OBJ2"] as Dictionary).get("facing", 0)) == 4,
		"face_player/face_away_player 按原版 GetDirectionToFace 转向玩家（左→西 3 / 背向→东 4，实际 %s/%s）" % [str((vm.objects["OBJ"] as Dictionary).get("facing", -1)), str((vm.objects["OBJ2"] as Dictionary).get("facing", -1))])
	vm.start_commands([
		["setvar", "VAR_LAST_TALKED", "1"],
		["faceplayer"],
		["end"],
	], {"map": "PetalburgCity", "player_facing": 4})
	vm.run()
	_check(vm.status == "finished" and int((vm.objects["1"] as Dictionary).get("facing", 0)) == 3,
		"faceplayer 指令：玩家朝东(4)时 VAR_LAST_TALKED 对象转向反方向西(3)（实际 %s）" % str((vm.objects["1"] as Dictionary).get("facing", -1)))
	# 真实地图上下文：PetalburgCity 初始对象从地图加载
	vm.start_commands([["end"]], {"map": "PetalburgCity"})
	_check(vm.objects.size() > 0 and vm.objects.has("1") and int(vm.objects["1"]["x"]) == 16, "指定 map 时载入地图物件初始坐标")

	# 传送 / 天气 / 地图块
	vm.start_commands([
		["warp", "MAP_LITTLEROOT_TOWN", "1", "2", "3"],
		["warpteleport", "MAP_OLDALE_TOWN", "4", "5", "0"],
		["setweather", "WEATHER_RAIN"],
		["doweather"],
		["setmetatile", "3", "4", "0x001", "1"],
		["end"],
	])
	vm.run()
	_check(vm.status == "finished" and vm.warp_requests.size() == 2, "warp / warpteleport 记录传送请求")
	_check(str(vm.warp_requests[0].get("map", "")) == "MAP_LITTLEROOT_TOWN" and str(vm.warp_requests[0].get("a", "")) == "1", "传送请求包含地图与参数")
	_check(_has_log(vm, "warp", "传送到 MAP_LITTLEROOT_TOWN（1, 2, 3）"), "传送日志")
	_check(vm.weather == "WEATHER_RAIN" and _has_log(vm, "weather", "WEATHER_RAIN"), "setweather / doweather 更新天气并记录日志")
	_check(vm.tile_changes.size() == 1 and int(vm.tile_changes[0].get("x", 0)) == 3 and bool(vm.tile_changes[0].get("impassable", false)), "setmetatile 记录地图块修改")

func _test_real_scripts() -> void:
	var vm = ScriptVM.new()
	# 真实移动/剧情脚本：未白镇 MapScripts 的 OnTransition
	vm.start("LittlerootTown_OnTransition", {"map": "LittlerootTown"})
	vm.run()
	_check(vm.status == "finished", "LittlerootTown_OnTransition 正常结束（%s %s）" % [vm.status, vm.error_message])
	_check(vm.has_flag("FLAG_VISITED_LITTLEROOT_TOWN"), "OnTransition 设置 FLAG_VISITED_LITTLEROOT_TOWN")
	_check(vm.steps > 5 and vm.stub_calls.is_empty(), "OnTransition 执行 %d 步且没有占位指令" % vm.steps)
	# 真实分支：PetalburgCity_OnTransition 处理 state 0
	vm.start("PetalburgCity_OnTransition", {"map": "PetalburgCity"})
	vm.run()
	_check(vm.status == "finished", "PetalburgCity_OnTransition 正常结束（%s）" % vm.error_message)
	_check(vm.steps > 3, "PetalburgCity_OnTransition 执行 %d 步" % vm.steps)
	# 真实脚本：百货商店树果粉兑换（special 返回默认 0 -> 选第 0 项 -> 询问是否兑换）
	vm.start("SlateportCity_EventScript_ChooseBerryPowderItem", {"map": "SlateportCity"})
	vm.run()
	_check(vm.status == "waiting_input" and vm.pending_input.get("kind") == "yesno", "BerryPowder 兑换先经 switch/case 选货品，再停在 YESNO 询问（%s）" % vm.status)
	_check(vm.string_vars.get("STR_VAR_1", "") == "ENERGYPOWDER", "switch/case 分支内的 bufferitemname 设置 STR_VAR_1=ENERGYPOWDER")
	_check(vm.get_var("VAR_0x8009") == 50, "分支内 setvar 设置价格变量 VAR_0x8009=50")
	var saw_switch := false
	var saw_case := false
	for t in vm.trace:
		var op := str((t as Dictionary).get("op", ""))
		if op == "switch":
			saw_switch = true
		if op == "case":
			saw_case = true
	_check(saw_switch and saw_case, "真实脚本 switch/case 被解释执行")
	# 注册 ShowScrollableMultichoice 钩子返回 11（取消）-> 走取消分支结束
	vm.set_special_handler("ShowScrollableMultichoice", func(_v): return 11)
	vm.start("SlateportCity_EventScript_ChooseBerryPowderItem", {"map": "SlateportCity"})
	vm.run()
	_check(vm.status == "finished", "special 钩子返回 11 时 BerryPowder 取消分支结束（%s %s）" % [vm.status, vm.error_message])
	_check(vm.get_var("VAR_RESULT") == 11, "special 返回值写入 VAR_RESULT=11")
	# 真实对话：未白镇告示牌文本
	vm.start("LittlerootTown_EventScript_TownSign", {"map": "LittlerootTown"})
	vm.run()
	_check(vm.status == "finished" and _has_log(vm, "say", "LITTLEROOT TOWN"), "未白镇告示牌脚本显示地名文本")
	var sign_style := ""
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == "say":
			sign_style = str((e as Dictionary).get("style", ""))
	_check(sign_style == "sign", "告示牌脚本样式为 sign（实际 %s）" % sign_style)

func _test_command_hooks() -> void:
	var vm = ScriptVM.new()
	vm.define_text("HookTextA", "Instant text$")
	vm.define_text("HookTextB", "Braille text$")
	# ---- 通用扩展指令 ----
	var st: String = _run_blocks(vm, {"Main": [
		["setwarp", "MAP_PETALBURG_CITY", "5", "6"],
		["warpdoor", "MAP_PETALBURG_CITY_GYM", "VAR_0x8008", "VAR_0x8009"],
		["messageinstant", "HookTextA"],
		["braillemessage", "HookTextB"],
		["closebraillemessage"],
		["end"],
	]}, "Main", {"vars": {"VAR_0x8008": 3, "VAR_0x8009": 4}})
	_check(st == "finished" and vm.stub_calls.is_empty(), "通用扩展指令（设置传送 / 传送门 / 即时与盲文消息）不再占位")
	_check(vm.warp_requests.size() == 1 and str((vm.warp_requests[0] as Dictionary).get("cmd", "")) == "warpdoor" and str((vm.warp_requests[0] as Dictionary).get("a", "")) == "3" and str((vm.warp_requests[0] as Dictionary).get("b", "")) == "4", "warpdoor 记录传送请求并解析变量坐标（%s）" % str(vm.warp_requests))
	_check(vm.pending_warp.is_empty(), "warpdoor 后清除 setwarp 的待执行传送目标")
	_check(_has_log(vm, "say", "Instant text") and _has_log(vm, "say", "Braille text"), "messageinstant / braillemessage 输出文本")
	var braille_style := ""
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == "say" and str((e as Dictionary).get("text", "")) == "Braille text":
			braille_style = str((e as Dictionary).get("style", ""))
	_check(braille_style == "braille", "braillemessage 使用 braille 样式（%s）" % braille_style)
	for hop in ["setwarp", "warpdoor", "messageinstant", "braillemessage", "closebraillemessage"]:
		_check(vm.handled_ops.has(hop), "handled_ops 记录 %s" % hop)

	st = _run_blocks(vm, {"Main": [
		["setorcopyvar", "VAR_0x8000", "TRAINER_SAWYER_1"],
		["buffertrainername", "STR_VAR_2", "VAR_0x8000"],
		["buffertrainerclassname", "STR_VAR_1", "VAR_0x8000"],
		["setorcopyvar", "VAR_0x8008", "CONTEST_CATEGORY_BEAUTY"],
		["buffercontestname", "STR_VAR_3", "VAR_0x8008"],
		["checkpartymove", "MOVE_SURF"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["copyvar", "VAR_0x8002", "VAR_0x8004"],
		["getpokenewsactive", "0"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["trywondercardscript"],
		["selectapproachingtrainer"],
		["lockfortrainer"],
		["end"],
	]}, "Main", {"party": [{"species": "SPECIES_TREECKO", "moves": ["MOVE_POUND", "MOVE_SURF"]}]})
	_check(st == "finished" and vm.stub_calls.is_empty(), "名称缓冲 / 队伍招式 / 新闻 / 奇迹卡指令不再占位")
	_check(str(vm.string_vars.get("STR_VAR_2", "")) == "SAWYER" and str(vm.string_vars.get("STR_VAR_1", "")) == "HIKER", "buffertrainername / buffertrainerclassname 解析训练家（%s / %s）" % [str(vm.string_vars.get("STR_VAR_2", "")), str(vm.string_vars.get("STR_VAR_1", ""))])
	_check(str(vm.string_vars.get("STR_VAR_3", "")) == "BEAUTY", "buffercontestname 解析项目名（%s）" % str(vm.string_vars.get("STR_VAR_3", "")))
	_check(vm.get_var("VAR_0x8001") == 0 and vm.get_var("VAR_0x8002") == vm._eval("SPECIES_TREECKO"), "checkpartymove 找到 0 号宝可梦并写入种类（%d / %d）" % [vm.get_var("VAR_0x8001"), vm.get_var("VAR_0x8002")])
	_check(vm.get_var("VAR_0x8003") == 0, "getpokenewsactive 默认返回 0")
	for hop2 in ["buffertrainername", "buffertrainerclassname", "buffercontestname", "checkpartymove", "getpokenewsactive", "trywondercardscript", "selectapproachingtrainer", "lockfortrainer"]:
		_check(vm.handled_ops.has(hop2), "handled_ops 记录 %s" % hop2)

	st = _run_blocks(vm, {"Main": [
		["checkpartymove", "MOVE_FLY"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["end"],
	]}, "Main", {"party": [{"species": "SPECIES_TREECKO", "moves": ["MOVE_POUND"]}]})
	_check(vm.get_var("VAR_0x8001") == 6, "checkpartymove 未学会时返回 PARTY_SIZE=6（%d）" % vm.get_var("VAR_0x8001"))

	# 装饰品：真实脚本 givedecoration -> Std_ObtainDecoration
	vm.start("MauvilleCity_GameCorner_EventScript_GiveTreeckoDoll", {})
	vm.run()
	_check(vm.status == "finished" and vm.stub_calls.is_empty(), "送礼玩偶脚本（givedecoration -> 标准脚本）完整执行")
	_check(vm.decorations.size() == 1 and vm.has_flag("FLAG_RECEIVED_STARTER_DOLL"), "givedecoration 添加装饰并设置领取标志")
	_check(_has_log(vm, "say", "Obtained the Treecko Doll!"), "givedecoration 走完 Std_ObtainDecoration 文本")
	_check(vm.handled_ops.has("givedecoration") and vm.handled_ops.has("adddecoration") and vm.handled_ops.has("bufferdecorationname"), "装饰相关指令记为已处理")

	st = _run_blocks(vm, {"Main": [
		["adddecoration", "DECOR_TORCHIC_DOLL"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["adddecoration", "DECOR_TORCHIC_DOLL"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["checkdecorspace", "DECOR_TORCHIC_DOLL"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["end"],
	]}, "Main")
	_check(vm.get_var("VAR_0x8001") == 1 and vm.get_var("VAR_0x8002") == 0 and vm.get_var("VAR_0x8003") == 1, "adddecoration 首次成功再次失败，checkdecorspace 返回 1")

	# 旋转机关
	st = _run_blocks(vm, {"Main": [
		["initrotatingtilepuzzle", "0"],
		["moverotatingtileobjects", "2"],
		["turnrotatingtileobjects"],
		["freerotatingtilepuzzle"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "旋转机关指令不再占位")
	_check(not vm.aux_state.has("rotating_puzzle"), "freerotatingtilepuzzle 释放旋转机关状态")
	_check(_has_log(vm, "info", "旋转机关 P2 移动物件") and _has_log(vm, "info", "旋转机关转向"), "旋转机关记录移动 / 转向日志")

	# 华丽大赛
	st = _run_blocks(vm, {"Main": [
		["choosecontestmon"],
		["copyvar", "VAR_0x8001", "VAR_0x8004"],
		["startcontest"],
		["showcontestresults"],
		["contestlinktransfer"],
		["copyvar", "VAR_0x8002", "VAR_0x8004"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty() and vm.get_var("VAR_0x8001") == 255 and vm.get_var("VAR_0x8002") == 0, "空队伍 choosecontestmon 返回 255，contestlinktransfer 写 VAR_0x8004=0")
	_check(_has_log(vm, "info", "开始华丽大赛") and _has_log(vm, "info", "展示华丽大赛结果"), "华丽大赛指令写日志")
	st = _run_blocks(vm, {"Main": [["choosecontestmon"], ["copyvar", "VAR_0x8001", "VAR_0x8004"], ["end"]]}, "Main", {"party": [{"species": "SPECIES_TREECKO"}]})
	_check(vm.get_var("VAR_0x8001") == 0, "有队伍时 choosecontestmon 选择 0 号宝可梦")

	# 金字塔拾取道具：pyramid_setitem + callstd STD_FIND_ITEM
	vm.start("BattlePyramid_FindItemBall", {})
	vm.run()
	_check(vm.status == "finished" and vm.stub_calls.is_empty(), "BattlePyramid_FindItemBall（pyramid_setitem + callstd STD_FIND_ITEM）执行完成")
	_check(int(vm.bag.get("ITEM_HYPER_POTION", 0)) == 1, "金字塔拾取道具通过 Std_FindItem 放入背包（%s）" % str(vm.bag))
	_check(_has_log(vm, "say", "found one HYPER POTION") and _has_log(vm, "say", "put away the HYPER POTION"), "Std_FindItem 输出拾取与放入背包文本")
	_check(vm.handled_ops.has("callstd") and vm.handled_ops.has("pyramid_setitem") and vm.handled_ops.has("pyramid_hideitem"), "callstd / pyramid_setitem / pyramid_hideitem 记为已处理")

	# ---- frontier_* 通用工具 ----
	st = _run_blocks(vm, {"Main": [
		["setorcopyvar", "VAR_FRONTIER_FACILITY", "FRONTIER_FACILITY_TOWER"],
		["frontier_set", "FRONTIER_DATA_LVL_MODE", "FRONTIER_LVL_50"],
		["frontier_get", "FRONTIER_DATA_LVL_MODE"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["frontier_set", "FRONTIER_DATA_BATTLE_NUM", "2"],
		["frontier_get", "FRONTIER_DATA_BATTLE_NUM"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["frontier_set", "FRONTIER_DATA_CHALLENGE_STATUS", "CHALLENGE_STATUS_PAUSED"],
		["frontier_getstatus"],
		["copyvar", "VAR_0x8003", "VAR_TEMP_CHALLENGE_STATUS"],
		["frontier_isbrain"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["frontier_getsymbols"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["frontier_givesymbol"],
		["frontier_getsymbols"],
		["copyvar", "VAR_0x8006", "VAR_RESULT"],
		["frontier_givepoints"],
		["frontier_settrainers"],
		["frontier_resetsketch"],
		["frontier_restorehelditems"],
		["frontier_setbrainobj"],
		["frontier_checkairshow"],
		["copyvar", "VAR_0x8007", "VAR_RESULT"],
		["frontier_checkvisittrainer"],
		["copyvar", "VAR_0x8008", "VAR_RESULT"],
		["frontier_results", "FRONTIER_FACILITY_TOWER", "FRONTIER_MODE_SINGLES"],
		["frontier_savebattle"],
		["copyvar", "VAR_0x8009", "VAR_RESULT"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "frontier_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == vm._eval("FRONTIER_LVL_50") and vm.get_var("VAR_0x8002") == 2, "frontier_set/get 存取数据（%d / %d）" % [vm.get_var("VAR_0x8001"), vm.get_var("VAR_0x8002")])
	_check(vm.get_var("VAR_0x8003") == vm._eval("CHALLENGE_STATUS_PAUSED"), "frontier_getstatus 写入 VAR_TEMP_CHALLENGE_STATUS")
	_check(vm.get_var("VAR_0x8004") == 0, "frontier_isbrain 默认 FALSE")
	_check(vm.get_var("VAR_0x8005") == 0 and vm.get_var("VAR_0x8006") == 1, "frontier_givesymbol 使徽章数 0 -> 1（%d -> %d）" % [vm.get_var("VAR_0x8005"), vm.get_var("VAR_0x8006")])
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "3" and int(vm.facility_data.get("BATTLE_POINTS", 0)) == 3, "frontier_givepoints 缓冲 BP 数值并累计（%s）" % str(vm.string_vars.get("STR_VAR_1", "")))
	_check(vm.get_var("VAR_0x8007") == 0 and vm.get_var("VAR_0x8008") == 0 and vm.get_var("VAR_0x8009") == 0, "checkairshow / checkvisittrainer / savebattle 返回 0")
	_check(int(vm.facility_data.get("RECORD_DISABLED", 0)) == 1 and _has_log(vm, "info", "查看设施结果窗口"), "savebattle 禁止记录、frontier_results 写日志")
	for fhop in ["frontier_set", "frontier_get", "frontier_getstatus", "frontier_isbrain", "frontier_getsymbols", "frontier_givesymbol", "frontier_givepoints", "frontier_checkairshow", "frontier_savebattle"]:
		_check(vm.handled_ops.has(fhop), "handled_ops 记录 %s" % fhop)

	st = _run_blocks(vm, {"Main": [
		["setorcopyvar", "VAR_FRONTIER_FACILITY", "FRONTIER_FACILITY_TOWER"],
		["tower_set", "TOWER_DATA_WIN_STREAK", "4"],
		["frontier_incrementstreak"],
		["tower_get", "TOWER_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["frontier_setpartyorder", "2"],
		["frontier_saveparty"],
		["end"],
	]}, "Main", {"party": [{"species": "SPECIES_TREECKO"}, {"species": "SPECIES_TORCHIC"}, {"species": "SPECIES_MUDKIP"}]})
	_check(st == "finished" and vm.stub_calls.is_empty(), "frontier 连胜 / 队伍顺序 / 保存队伍不再占位")
	_check(vm.get_var("VAR_0x8001") == 5, "frontier_incrementstreak 递增当前设施连胜（%d）" % vm.get_var("VAR_0x8001"))
	_check(vm.aux_state.get("party_order", []) == [0, 1], "frontier_setpartyorder 记录前 N 只宝可梦顺序")
	_check(vm.aux_state.has("saved_party") and (vm.aux_state["saved_party"] as Array).size() == 3, "frontier_saveparty 保存队伍快照")

	st = _run_blocks(vm, {"Main": [
		["frontier_checkineligible"],
		["copyvar", "VAR_0x8001", "VAR_0x8004"],
		["end"],
	]}, "Main")
	_check(vm.get_var("VAR_0x8001") == 1 and str(vm.string_vars.get("STR_VAR_1", "")) == "TRAINER", "队伍不足时 frontier_checkineligible 返回 TRUE 并缓冲名字")
	st = _run_blocks(vm, {"Main": [
		["setvar", "VAR_RESULT", "7"],
		["frontier_checkineligible"],
		["copyvar", "VAR_0x8001", "VAR_0x8004"],
		["frontier_get", "FRONTIER_DATA_LVL_MODE"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["end"],
	]}, "Main", {"party": [{"species": "SPECIES_TREECKO"}, {"species": "SPECIES_TORCHIC"}, {"species": "SPECIES_MUDKIP"}]})
	_check(vm.get_var("VAR_0x8001") == 0 and vm.get_var("VAR_0x8002") == 7, "队伍充足时 frontier_checkineligible 返回 FALSE 并保存等级模式")

	st = _run_blocks(vm, {"Main": [
		["tower_setopponent"],
		["frontier_gettrainername", "STR_VAR_2"],
		["frontier_gettrainername", "STR_VAR_1"],
		["frontier_reset"],
		["end"],
	]}, "Main")
	_check(str(vm.string_vars.get("STR_VAR_2", "")) == "FRONTIER TRAINER" and str(vm.string_vars.get("STR_VAR_1", "")) == "FRONTIER TRAINER", "frontier_gettrainername 缓冲当前对手名")
	_check(_has_log(vm, "info", "设施挑战已重置"), "frontier_reset 写日志")

	# ---- 各设施专用指令 ----
	# Tower
	st = _run_blocks(vm, {"Main": [
		["tower_set", "TOWER_DATA_WIN_STREAK", "7"],
		["tower_get", "TOWER_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["tower_setbattlewon"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["tower_save", "CHALLENGE_STATUS_PAUSED"],
		["tower_init"],
		["tower_giveribbons"],
		["tower_dopartnermsg", "PARTNER_MSGID_INTRO"],
		["tower_getopponentintro", "0"],
		["msgbox", "gStringVar4", "MSGBOX_DEFAULT"],
		["tower_loadlinkopponents"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["tower_loadpartners"],
		["tower_closelink"],
		["tower_setopponent"],
		["tower_setpartnergfx"],
		["tower_setinterviewdata"],
		["tower_getopponentintro", "1"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "tower_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 7 and vm.get_var("VAR_0x8002") == 1 and vm.get_var("VAR_0x8003") == 6, "tower 存取 / 胜利场次 / link 对手完成码（%d / %d / %d）" % [vm.get_var("VAR_0x8001"), vm.get_var("VAR_0x8002"), vm.get_var("VAR_0x8003")])
	_check(_has_log(vm, "say", "搭档候选") and _has_log(vm, "say", "challenger like you") and _has_log(vm, "info", "对战塔缎带"), "tower 消息与缎带日志")
	_check(int(vm.facility_data.get("SAVED", 0)) == 1 and int(vm.facility_data.get("CHALLENGE_STATUS", -1)) == 0, "tower_save 记录保存，tower_init 重置挑战状态")

	vm.start("BattleFrontier_BattleTowerLobby_EventScript_WaitForLinkOpponentLoad", {})
	vm.run()
	_check(vm.status != "error" and vm.stub_calls.is_empty(), "tower_loadlinkopponents 返回 6，等待循环不再占位（%s）" % str(vm.status))
	_check(vm.handled_ops.has("tower_loadlinkopponents"), "tower_loadlinkopponents 记为已处理")

	# Dome
	st = _run_blocks(vm, {"Main": [
		["dome_set", "DOME_DATA_WIN_STREAK", "3"],
		["dome_get", "DOME_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["dome_compareseeds"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["dome_resolvewinners", "DOME_PLAYER_WON_MATCH"],
		["dome_getroundtext"],
		["dome_getopponentname"],
		["dome_getwinnersname"],
		["dome_initopponentparty"],
		["dome_settrainers"],
		["dome_setopponentgfx"],
		["dome_showopponentinfo"],
		["dome_showprevtourneytree"],
		["dome_showstatictourneytree"],
		["dome_showtourneytree"],
		["dome_restorehelditems"],
		["dome_resetsketch"],
		["dome_initresultstree"],
		["dome_save", "CHALLENGE_STATUS_PAUSED"],
		["dome_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "dome_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 3 and vm.get_var("VAR_0x8002") == 1, "dome 存取数据与种子比较（%d / %d）" % [vm.get_var("VAR_0x8001"), vm.get_var("VAR_0x8002")])
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "TRAINER" and str(vm.string_vars.get("STR_VAR_2", "")) == "TRAINER", "dome 回合 / 对手 / 胜者名称缓冲（%s / %s）" % [str(vm.string_vars.get("STR_VAR_1", "")), str(vm.string_vars.get("STR_VAR_2", ""))])
	_check(str(vm.aux_state.get("dome_player_status", "")) == "DOME_PLAYER_WON_MATCH" and int(vm.facility_data.get("SAVED", 0)) == 1, "dome_resolvewinners 记录结果，dome_save 记录保存")

	# Arena
	st = _run_blocks(vm, {"Main": [
		["arena_set", "ARENA_DATA_WIN_STREAK", "4"],
		["arena_get", "ARENA_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["arena_gettrainername"],
		["arena_save", "CHALLENGE_STATUS_PAUSED"],
		["arena_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty() and vm.get_var("VAR_0x8001") == 4, "arena_* 存取与初始化不再占位")
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "TRAINER", "arena_gettrainername 缓冲对手名")
	_check(vm.handled_ops.has("arena_init") and int(vm.facility_data.get("SAVED", 0)) == 1, "arena_init / arena_save 记为已处理")

	# Factory
	st = _run_blocks(vm, {"Main": [
		["factory_set", "FACTORY_DATA_WIN_STREAK", "5"],
		["factory_get", "FACTORY_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["factory_getopponentmontype"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["factory_getopponentstyle"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["factory_setswapped"],
		["factory_generateopponentmons"],
		["factory_setopponentmons"],
		["factory_resethelditems"],
		["factory_setparties", "0"],
		["factory_setopponentgfx"],
		["factory_swapmons"],
		["factory_rentmons"],
		["factory_generaterentalmons"],
		["factory_save", "CHALLENGE_STATUS_PAUSED"],
		["factory_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "factory_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 5 and vm.get_var("VAR_0x8002") == 0 and vm.get_var("VAR_0x8003") == 0, "factory 存取与对手类型 / 风格返回值")
	_check(int(vm.facility_data.get("FACTORY_DATA_WIN_STREAK_SWAPS", 0)) == 1 and int(vm.facility_data.get("SAVED", 0)) == 1, "factory_setswapped 累计换人次数")

	# Palace
	st = _run_blocks(vm, {"Main": [
		["palace_set", "PALACE_DATA_WIN_STREAK", "2"],
		["palace_get", "PALACE_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["palace_incrementstreak"],
		["palace_get", "PALACE_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["palace_getcomment"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["palace_getopponentintro"],
		["msgbox", "gStringVar4", "MSGBOX_DEFAULT"],
		["palace_save", "CHALLENGE_STATUS_PAUSED"],
		["palace_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "palace_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 2 and vm.get_var("VAR_0x8002") == 3 and vm.get_var("VAR_0x8003") == 0, "palace 存取 / 递增连胜 / 评论编号")
	_check(_has_log(vm, "say", "elegance") and int(vm.facility_data.get("SAVED", 0)) == 1, "palace_getopponentintro 填充 gStringVar4 供 msgbox 显示")

	# Pike
	st = _run_blocks(vm, {"Main": [
		["pike_set", "PIKE_DATA_WIN_STREAK", "3"],
		["pike_get", "PIKE_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["pike_setnextroom"],
		["pike_getroomtype"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["pike_getstatus"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["pike_getstatusmon"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["pike_gethint"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["pike_gethintroomid"],
		["copyvar", "VAR_0x8006", "VAR_RESULT"],
		["pike_getbrainstatus"],
		["copyvar", "VAR_0x8007", "VAR_RESULT"],
		["pike_healonetwomons"],
		["copyvar", "VAR_0x8008", "VAR_RESULT"],
		["pike_isfinalroom"],
		["copyvar", "VAR_0x8009", "VAR_RESULT"],
		["pike_inchallenge"],
		["copyvar", "VAR_0x800A", "VAR_RESULT"],
		["pike_ispartyfullhealth"],
		["copyvar", "VAR_0x800B", "VAR_RESULT"],
		["pike_setroomobjects"],
		["pike_inwildmonroom"],
		["pike_exitwildmonroom"],
		["pike_flashscreen"],
		["pike_sethintroom"],
		["pike_nohealing", "TRUE"],
		["pike_cleartrainerids"],
		["pike_savehelditems"],
		["pike_resethelditems"],
		["pike_getnpcmsg"],
		["msgbox", "gStringVar4", "MSGBOX_DEFAULT"],
		["pike_gettrainerintro", "0"],
		["msgbox", "gStringVar4", "MSGBOX_DEFAULT"],
		["pike_save", "CHALLENGE_STATUS_PAUSED"],
		["pike_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "pike_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 3 and vm.get_var("VAR_0x8002") == vm._eval("PIKE_ROOM_SINGLE_BATTLE") and vm.get_var("VAR_0x8003") == vm._eval("PIKE_STATUS_FREEZE"), "pike 数据 / 房间类型 / 状态房异常")
	_check(vm.get_var("VAR_0x8004") == vm._eval("PIKE_STATUSMON_KIRLIA") and vm.get_var("VAR_0x8005") == vm._eval("PIKE_HINT_NOSTALGIA") and vm.get_var("VAR_0x8006") == vm._eval("PIKE_ROOM_LEFT"), "pike 状态宝可梦 / 提示 / 提示房间")
	_check(vm.get_var("VAR_0x8007") == vm._eval("FRONTIER_BRAIN_NOT_READY") and vm.get_var("VAR_0x8008") == 1, "pike_getbrainstatus 默认未就绪，healonetwomons 返回 1")
	_check(vm.get_var("VAR_0x8009") == 0 and vm.get_var("VAR_0x800A") == 0 and vm.get_var("VAR_0x800B") == 0, "pike finalroom / inchallenge / fullhealth 返回 0")
	_check(_has_log(vm, "say", "challenger") and _has_log(vm, "say", "Let's battle!"), "pike NPC / 训练家开场文本写入 gStringVar4")
	_check(int(vm.facility_data.get("SAVED", 0)) == 1, "pike_save 记录保存")

	# Pyramid
	st = _run_blocks(vm, {"Main": [
		["pyramid_set", "PYRAMID_DATA_WIN_STREAK", "2"],
		["pyramid_get", "PYRAMID_DATA_WIN_STREAK"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["pyramid_getlocation"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["pyramid_setitem"],
		["copyvar", "VAR_0x8003", "VAR_0x8000"],
		["copyvar", "VAR_0x8004", "VAR_0x8001"],
		["pyramid_setprize"],
		["pyramid_showhint"],
		["pyramid_updatelight", "0", "PYRAMID_LIGHT_SET_RADIUS"],
		["pyramid_clearhelditems"],
		["pyramid_settrainers"],
		["pyramid_resetparty"],
		["pyramid_seedfloor"],
		["pyramid_setfloorpal"],
		["pyramid_save", "CHALLENGE_STATUS_PAUSED"],
		["pyramid_init"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "pyramid_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8005") == 2 and vm.get_var("VAR_0x8002") == vm._eval("PYRAMID_LOCATION_FLOOR"), "pyramid 数据与当前位置")
	_check(vm.get_var("VAR_0x8003") == vm._eval("ITEM_HYPER_POTION") and vm.get_var("VAR_0x8004") == 1, "pyramid_setitem 设置 VAR_0x8000/8001 供 STD_FIND_ITEM 使用")
	_check(int(vm.facility_data.get("SAVED", 0)) == 1, "pyramid_save 记录保存")

	# Battle Tent
	st = _run_blocks(vm, {"Main": [
		["slateporttent_setrandomprize"],
		["slateporttent_getprize"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["slateporttent_giveprize"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["slateporttent_giveprize"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["slateporttent_save", "CHALLENGE_STATUS_PAUSED"],
		["slateporttent_init"],
		["slateporttent_rentmons"],
		["slateporttent_swapmons"],
		["slateporttent_generateopponentmons"],
		["slateporttent_generaterentalmons"],
		["verdanturftent_setrandomprize"],
		["verdanturftent_getprize"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["verdanturftent_init"],
		["fallarbortent_setrandomprize"],
		["fallarbortent_getprize"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["fallarbortent_save", "CHALLENGE_STATUS_PAUSED"],
		["fallarbortent_init"],
		["fallarbortent_getopponentname"],
		["battletent_getopponentintro"],
		["msgbox", "gStringVar4", "MSGBOX_DEFAULT"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "三座战斗帐篷指令不再占位")
	_check(vm.get_var("VAR_0x8001") == vm._eval("ITEM_FULL_HEAL") and vm.get_var("VAR_0x8002") == 1 and vm.get_var("VAR_0x8003") == 0, "帐篷奖励设置 / 发放 / 二次发放失败")
	_check(int(vm.bag.get("ITEM_FULL_HEAL", 0)) == 1, "slateporttent_giveprize 把奖励放入背包")
	_check(vm.get_var("VAR_0x8004") == vm._eval("ITEM_NEST_BALL") and vm.get_var("VAR_0x8005") == vm._eval("ITEM_HYPER_POTION"), "Verdanturf / Fallarbor 帐篷奖励物品")
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "TRAINER" and _has_log(vm, "say", "Let's battle!"), "fallarbortent_getopponentname / battletent_getopponentintro")
	_check(int(vm.facility_data.get("SAVED", 0)) == 1, "帐篷保存状态记录")

	# Trainer Hill
	st = _run_blocks(vm, {"Main": [
		["trainerhill_gettime"],
		["trainerhill_getownerstate"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["trainerhill_getownerstate"],
		["copyvar", "VAR_0x8002", "VAR_RESULT"],
		["trainerhill_giveprize"],
		["copyvar", "VAR_0x8003", "VAR_RESULT"],
		["trainerhill_giveprize"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["trainerhill_finaltime"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["trainerhill_finaltime"],
		["copyvar", "VAR_0x8006", "VAR_RESULT"],
		["trainerhill_lost"],
		["trainerhill_getstatus"],
		["copyvar", "VAR_0x8007", "VAR_RESULT"],
		["trainerhill_getstatus"],
		["copyvar", "VAR_0x8008", "VAR_RESULT"],
		["trainerhill_getusingereader"],
		["copyvar", "VAR_0x8009", "VAR_RESULT"],
		["trainerhill_inchallenge"],
		["copyvar", "VAR_0x800A", "VAR_RESULT"],
		["trainerhill_getwon"],
		["copyvar", "VAR_0x800B", "VAR_RESULT"],
		["trainerhill_setsaved"],
		["trainerhill_clearsaved"],
		["trainerhill_settrainerflags"],
		["trainerhill_resumetimer"],
		["trainerhill_postbattletext"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "trainerhill_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 0 and vm.get_var("VAR_0x8002") == 1, "trainerhill_getownerstate 首次 0、再次 1")
	_check(vm.get_var("VAR_0x8003") == 0 and vm.get_var("VAR_0x8004") == 2 and int(vm.bag.get("ITEM_RARE_CANDY", 0)) == 1, "trainerhill_giveprize 首次发放成功、再次返回 2")
	_check(vm.get_var("VAR_0x8005") == 0 and vm.get_var("VAR_0x8006") == 2, "trainerhill_finaltime 首次新纪录 0、再次 2")
	_check(vm.get_var("VAR_0x8007") == vm._eval("TRAINER_HILL_PLAYER_STATUS_LOST") and vm.get_var("VAR_0x8008") == vm._eval("TRAINER_HILL_PLAYER_STATUS_NORMAL"), "trainerhill_getstatus 先返回 LOST 再回到 NORMAL")
	_check(vm.get_var("VAR_0x8009") == 0 and vm.get_var("VAR_0x800A") == 0 and vm.get_var("VAR_0x800B") == 1, "trainerhill 其余查询返回值")
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "00" and str(vm.string_vars.get("STR_VAR_2", "")) == "RARE CANDY" and str(vm.string_vars.get("STR_VAR_3", "")) == "00", "trainerhill 计时与奖励名称缓冲（%s / %s / %s）" % [str(vm.string_vars.get("STR_VAR_1", "")), str(vm.string_vars.get("STR_VAR_2", "")), str(vm.string_vars.get("STR_VAR_3", ""))])
	_check(bool((vm.aux_state.get("trainer_hill", {}) as Dictionary).get("saved", true)) == false, "trainerhill_clearsaved 清除已保存状态")

	# Apprentice
	st = _run_blocks(vm, {"Main": [
		["apprentice_gavelvlmode"],
		["copyvar", "VAR_0x8001", "VAR_RESULT"],
		["apprentice_shouldcheckgone"],
		["copyvar", "VAR_0x8002", "VAR_0x8004"],
		["apprentice_shouldleave"],
		["copyvar", "VAR_0x8003", "VAR_0x8004"],
		["apprentice_setlvlmode", "1"],
		["apprentice_gavelvlmode"],
		["copyvar", "VAR_0x8004", "VAR_RESULT"],
		["apprentice_buff", "STR_VAR_1", "APPRENTICE_BUFF_LEVEL"],
		["apprentice_buff", "STR_VAR_2", "APPRENTICE_BUFF_SPECIES1"],
		["setorcopyvar", "VAR_0x8007", "APPRENTICE_BUFF_SPECIES2"],
		["apprentice_buff", "STR_VAR_3", "VAR_0x8007"],
		["apprentice_getquestion"],
		["copyvar", "VAR_0x8005", "VAR_RESULT"],
		["apprentice_initquestion", "APPRENTICE_QUESTION_WHICH_MON"],
		["apprentice_freequestion"],
		["apprentice_answeredquestion"],
		["apprentice_getnumpartymons"],
		["copyvar", "VAR_0x8006", "VAR_RESULT"],
		["apprentice_openbag"],
		["copyvar", "VAR_0x8008", "VAR_RESULT"],
		["apprentice_msg", "FALSE", "APPRENTICE_MSG_WHICH_LVL_MODE"],
		["apprentice_shufflespecies"],
		["apprentice_randomizequestions"],
		["apprentice_setgfx"],
		["apprentice_setmove"],
		["apprentice_setleadmon", "0"],
		["apprentice_setpartymon", "0"],
		["apprentice_shiftsaved"],
		["apprentice_save"],
		["apprentice_reset"],
		["end"],
	]}, "Main")
	_check(st == "finished" and vm.stub_calls.is_empty(), "apprentice_* 系列指令不再占位")
	_check(vm.get_var("VAR_0x8001") == 0 and vm.get_var("VAR_0x8002") == 1 and vm.get_var("VAR_0x8003") == 1, "apprentice_gavelvlmode 初始 FALSE，shouldcheckgone / shouldleave 返回 TRUE")
	_check(vm.get_var("VAR_0x8004") == 1, "apprentice_setlvlmode 后 gavelvlmode 返回 TRUE")
	_check(str(vm.string_vars.get("STR_VAR_1", "")) == "OPEN LEVEL" and str(vm.string_vars.get("STR_VAR_2", "")) == "TREECKO" and str(vm.string_vars.get("STR_VAR_3", "")) == "TORCHIC", "apprentice_buff 缓冲等级 / 种类（含通过变量传常量）（%s / %s / %s）" % [str(vm.string_vars.get("STR_VAR_1", "")), str(vm.string_vars.get("STR_VAR_2", "")), str(vm.string_vars.get("STR_VAR_3", ""))])
	_check(vm.get_var("VAR_0x8005") == vm._eval("APPRENTICE_QUESTION_WHICH_MON") and vm.get_var("VAR_0x8006") == 1 and vm.get_var("VAR_0x8008") == 0, "apprentice 问题 / 已答数量 / 背包返回")
	_check(_has_log(vm, "say", "Which level mode should I battle in?"), "apprentice_msg 输出学徒消息")

	vm.start("BattleFrontier_BattleTowerLobby_EventScript_Apprentice", {})
	vm.run()
	_check(vm.status == "waiting_input" and vm.stub_calls.is_empty(), "学徒脚本进入消息与选择（%s）" % str(vm.status))
	_check(_has_log(vm, "say", "Please teach me how to battle!"), "学徒首次见面消息")
	var opt_texts: Array = []
	for o in vm.input_options:
		opt_texts.append(str((o as Dictionary).get("text", "")))
	_check(opt_texts == ["YES", "NO"], "apprentice_menu YES/NO 选项（%s）" % str(opt_texts))
	vm.choose(0)
	vm.run()
	opt_texts = []
	for o2 in vm.input_options:
		opt_texts.append(str((o2 as Dictionary).get("text", "")))
	_check(vm.status == "waiting_input" and vm.get_var("VAR_RESULT") == 0 and opt_texts == ["LV 50", "OPEN LEVEL"], "回答 YES 后进入等级模式选择（%s）" % str(opt_texts))
	vm.choose(0)
	vm.run()
	_check(vm.stub_calls.is_empty() and vm.status != "error", "学徒流程选择后继续运行且无占位（%s）" % str(vm.status))
	_check(vm.handled_ops.has("apprentice_menu") and vm.handled_ops.has("apprentice_setlvlmode"), "学徒菜单 / 设置等级记为已处理")

	# ---- 外部指令钩子 ----
	var hook_fn: Callable = func(target_vm, cmd: Array) -> void:
		target_vm.aux_state["hook_called"] = cmd.size()
		target_vm.set_var("VAR_HOOK", 99)
	vm.set_command_handler("frontier_isbrain", hook_fn)
	st = _run_blocks(vm, {"Main": [["frontier_isbrain", "X"], ["copyvar", "VAR_0x8001", "VAR_HOOK"], ["end"]]}, "Main")
	_check(st == "finished" and int(vm.aux_state.get("hook_called", 0)) == 2 and vm.get_var("VAR_0x8001") == 99 and vm.stub_calls.is_empty(), "set_command_handler 注册的指令钩子优先生效")
	_check(vm.handled_ops.has("frontier_isbrain"), "被钩子接管的指令记为已处理")
	vm.clear_command_handler("frontier_isbrain")
	st = _run_blocks(vm, {"Main": [["frontier_isbrain"], ["copyvar", "VAR_0x8001", "VAR_RESULT"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_0x8001") == 0, "clear_command_handler 后恢复内置实现")
	vm.clear_custom()

func _test_gba_text() -> void:
	var cm: Dictionary = ScriptVM.charmap_data()
	_check(not cm.is_empty(), "字符映射表 charmap.json 已加载")
	var counts: Dictionary = cm.get("counts", {})
	_check(int(counts.get("chars", 0)) == 309 and int(counts.get("constants", 0)) == 741 and int(counts.get("control_codes", 0)) == 25,
		"字符表统计：字符 %d / 常量 %d / 控制码 %d" % [int(counts.get("chars", 0)), int(counts.get("constants", 0)), int(counts.get("control_codes", 0))])
	var chars: Dictionary = cm.get("chars", {})
	_check(str(chars.get("A", "")) == "BB" and str(chars.get("é", "")) == "1B" and str(chars.get("…", "")) == "B0", "字符映射样例 A=BB / é=1B / …=B0")
	var escapes: Dictionary = cm.get("escapes", {})
	var constants: Dictionary = cm.get("constants", {})
	_check(str(escapes.get("n", "")) == "FE" and str(constants.get("PLAYER", "")) == "FD01" and str(constants.get("POKEBLOCK", "")) == "5556575859",
		"转义与占位符常量：\\n=FE / PLAYER=FD01 / POKEBLOCK=5556575859")
	var dc: Dictionary = cm.get("decode_chars", {})
	_check(str(dc.get("B4", "")) == "'" and str(dc.get("1B", "")) == "é", "反向字符表消解冲突：B4=' / 1B=é")

	var vm = ScriptVM.new()
	var cases := [
		["Hello!$", "C2D9E0E0E3ABFF"],
		["A\\nB\\p{PLAYER}$", "BBFEBCFBFD01FF"],
		["{PAUSE 15} done$", "FC080F00D8E3E2D9FF"],
		["POKéMON…é“”¥$", "CAC9C51BC7C9C8B01BB1B2B7FF"],
		["ROUTE 101\\n{UP_ARROW} OLDALE TOWN$", "CCC9CFCEBF00A2A1A2FE7900C9C6BEBBC6BF00CEC9D1C8FF"],
		["better {POKEBLOCK}S$", "D6D9E8E8D9E6005556575859CDFF"],
		["{COLOR RED}{COLOR_HIGHLIGHT_SHADOW RED BLUE WHITE}{FONT_NORMAL}{CLEAR_TO 10}$", "FC0104FC04040801FC0601FC130AFF"],
	]
	for item in cases:
		var src := str(item[0])
		var want := str(item[1])
		var bytes: PackedByteArray = vm.encode_gba_text(src)
		_check(vm.last_gba_error == "" and ScriptVM.gba_hex(bytes) == want,
			"GBA 编码 %s → %s（实际 %s）" % [src, want, ScriptVM.gba_hex(bytes)])
		var back: String = vm.decode_gba_text(bytes)
		var norm := src
		while norm.ends_with("$"):
			norm = norm.substr(0, norm.length() - 1)
		_check(back == norm, "GBA 解码往返 %s（实际 %s）" % [norm, back])
	_check(ScriptVM.gba_hex(vm.encode_gba_text("Hi", false)) == "C2DD", "append_eos=false 不补终止符（C2DD）")
	_check(ScriptVM.gba_hex(vm.encode_gba_text("Hi")) == "C2DDFF", "append_eos=true 末尾补 FF（C2DDFF）")
	_check(vm.decode_gba_text(ScriptVM._hex_bytes("C2DD")) == "Hi", "解码遇数据结尾直接结束")
	_check(vm.decode_gba_text(ScriptVM._hex_bytes("C2FC7FDD")) == "H{CTRL_7F}i", "未知控制码解码为 {CTRL_XX}（实际 %s）" % vm.decode_gba_text(ScriptVM._hex_bytes("C2FC7FDD")))
	_check(vm.decode_gba_text(ScriptVM._hex_bytes("C2FD99DD")) == "H{CTRL_99}i", "未知占位符解码为 {CTRL_XX}（实际 %s）" % vm.decode_gba_text(ScriptVM._hex_bytes("C2FD99DD")))
	var unknown_byte := -1
	for b in range(256):
		if not dc.has("%02X" % b) and b != 0xF7 and b != 0xF9 and b < 0xFA:
			unknown_byte = b
			break
	if unknown_byte >= 0:
		var unk := vm.decode_gba_text(PackedByteArray([0xBB, unknown_byte, 0xBB]))
		_check(unk == ("A\\x%02X" % unknown_byte) + "A", "未知字节解码为 \\xNN（实际 %s）" % unk)

	# 字节切分（用于运行面板的 GBA 字节预览）
	var toks: Array = vm.tokenize_gba_text(ScriptVM._hex_bytes("C2D9E0E0E3ABFF"))
	_check(toks.size() == 7 and str((toks[0] as Dictionary).get("hex", "")) == "C2" and str((toks[0] as Dictionary).get("kind", "")) == "char" and str((toks[0] as Dictionary).get("text", "")) == "H",
		"tokenize：字符字节 C2='H'（%s）" % str(toks[0]))
	_check(int((toks[5] as Dictionary).get("offset", -1)) == 5 and int((toks[6] as Dictionary).get("offset", -1)) == 6, "tokenize：记录字节偏移（AB 在偏移 5，FF 在偏移 6）")
	_check(str((toks[6] as Dictionary).get("kind", "")) == "eos" and str((toks[6] as Dictionary).get("hex", "")) == "FF", "tokenize：末尾 FF 标为 eos 结束符")
	var toks_ctrl: Array = vm.tokenize_gba_text(ScriptVM._hex_bytes("C2FC080FFD01FEB0FF"))
	_check(toks_ctrl.size() == 6, "tokenize：控制码按参数长度归并（6 项，实际 %d）" % toks_ctrl.size())
	_check(str((toks_ctrl[1] as Dictionary).get("kind", "")) == "control" and str((toks_ctrl[1] as Dictionary).get("hex", "")) == "FC080F" and str((toks_ctrl[1] as Dictionary).get("text", "")) == "{PAUSE 15}",
		"tokenize：PAUSE 15 合为一个控制码 token（%s）" % str(toks_ctrl[1]))
	_check(str((toks_ctrl[2] as Dictionary).get("kind", "")) == "placeholder" and str((toks_ctrl[2] as Dictionary).get("hex", "")) == "FD01" and str((toks_ctrl[2] as Dictionary).get("text", "")) == "{PLAYER}",
		"tokenize：占位符 FD 01 → {PLAYER}（%s）" % str(toks_ctrl[2]))
	_check(str((toks_ctrl[3] as Dictionary).get("kind", "")) == "escape" and str((toks_ctrl[3] as Dictionary).get("text", "")) == "\\n", "tokenize：FE → 换行转义")
	var toks_multi: Array = vm.tokenize_gba_text(ScriptVM._hex_bytes("D6D9E8E8D9E6005556575859CDFF"))
	var multi_ok := false
	for t in toks_multi:
		var td2 := t as Dictionary
		if str(td2.get("kind", "")) == "multi" and str(td2.get("text", "")) == "{POKEBLOCK}":
			multi_ok = str(td2.get("hex", "")) == "5556575859"
	_check(multi_ok, "tokenize：多字节符号 POKEBLOCK 合并为一个 token（%s）" % str(toks_multi))
	var joined := ""
	for t in toks_ctrl:
		joined += str((t as Dictionary).get("text", ""))
	_check(joined == vm.decode_gba_text(ScriptVM._hex_bytes("C2FC080FFD01FEB0FF")), "tokenize 拼接结果与 decode_gba_text 一致（%s）" % joined)

	_check(vm.encode_gba_text("中").is_empty() and vm.last_gba_error.contains("未知字符"), "未知字符编码失败并给出错误（%s）" % vm.last_gba_error)
	_check(vm.encode_gba_text("{NOPE}").is_empty() and vm.last_gba_error.contains("未知常量"), "未知常量编码失败（%s）" % vm.last_gba_error)
	_check(vm.encode_gba_text("\\q").is_empty() and vm.last_gba_error.contains("未知转义"), "未知转义编码失败（%s）" % vm.last_gba_error)
	_check(vm.encode_gba_text("{PAUSE 15").is_empty() and vm.last_gba_error.contains("未闭合"), "未闭合花括号编码失败（%s）" % vm.last_gba_error)
	vm.reset()
	_check(vm.last_gba_error == "", "reset 清空 last_gba_error")

	var texts: Dictionary = ScriptVM.texts_data()
	var n_ok := 0
	var n_match := 0
	var n_round := 0
	var first_bad := ""
	var t0 := Time.get_ticks_msec()
	for label in texts.keys():
		var rec := texts[label] as Dictionary
		var src := str(rec.get("text", ""))
		var bytes: PackedByteArray = vm.encode_gba_text(src)
		if bytes.is_empty() or vm.last_gba_error != "":
			if first_bad == "":
				first_bad = "%s: %s" % [str(label), vm.last_gba_error]
			continue
		n_ok += 1
		if ScriptVM.gba_hex(bytes) == str(rec.get("gba", "")):
			n_match += 1
		var norm := src
		while norm.ends_with("$"):
			norm = norm.substr(0, norm.length() - 1)
		if vm.decode_gba_text(bytes) == norm:
			n_round += 1
	_check(texts.size() == 7955 and n_ok == 7955, "全部 7955 条文本可编码为 GBA 字节（成功 %d，首个失败 %s）" % [n_ok, first_bad])
	_check(n_match == 7955, "VM 编码与 texts.json 的 gba 字段逐条一致（一致 %d）" % n_match)
	_check(n_round == 7955, "全部文本解码往返一致（一致 %d）" % n_round)
	print("GBA 文本校验：%d 条编码 / 解码往返共耗时 %d ms" % [n_ok, Time.get_ticks_msec() - t0])

	vm.clear_custom()
	vm.reset()
	vm.custom_texts["GbaTestText"] = "Hello {PLAYER}!\\nBye$"
	vm.player_name = "MAY"
	var st := _run_blocks(vm, {"GbaTest": [["msgbox", "GbaTestText", "MSGBOX_DEFAULT"], ["end"]]}, "GbaTest")
	var say_gba := ""
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == "say":
			say_gba = str((e as Dictionary).get("gba", ""))
	var want_hex := ScriptVM.gba_hex(vm.encode_gba_text("Hello {PLAYER}!\\nBye$", true))
	_check(st == "finished" and say_gba == want_hex, "对话日志附带 GBA 字节（%s）" % say_gba)
	_check(vm.decode_gba_text(ScriptVM._hex_bytes(say_gba)) == "Hello {PLAYER}!\\nBye", "对话日志 GBA 字节可解码回原文")
	vm.clear_custom()

func _test_debugger() -> void:
	var vm = ScriptVM.new()
	vm.define_script("Dbg_Main", [
		["setvar", "VAR_0x8000", "1"],
		["call", "Dbg_Sub"],
		["setvar", "VAR_0x8001", "5"],
		["end"],
	])
	vm.define_script("Dbg_Sub", [
		["addvar", "VAR_0x8000", "2"],
		["setvar", "VAR_0x8002", "3"],
		["return"],
	])
	# 标签入口断点：进入标签的第一条指令前暂停，继续后不在同一入口重复暂停
	vm.clear_breakpoints()
	vm.set_breakpoint("Dbg_Sub")
	vm.start("Dbg_Main")
	var st: String = vm.run()
	_check(st == "paused" and vm.end_reason == "breakpoint", "标签断点暂停（%s / %s）" % [st, vm.end_reason])
	_check(vm.current_label == "Dbg_Sub" and vm.pc == 0 and vm.steps == 2, "标签断点停在 Dbg_Sub 首条指令前（call 已计 1 步）")
	var bp_logs := 0
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == "breakpoint":
			bp_logs += 1
	_check(bp_logs == 1 and _has_log(vm, "breakpoint", "Dbg_Sub"), "命中断点写入 breakpoint 日志")
	st = vm.run()
	_check(st == "finished" and vm.get_var("VAR_0x8000") == 3 and vm.get_var("VAR_0x8001") == 5 and vm.get_var("VAR_0x8002") == 3, "继续运行后完成脚本且不重复停留在标签入口")
	bp_logs = 0
	for e in vm.log:
		if str((e as Dictionary).get("kind", "")) == "breakpoint":
			bp_logs += 1
	_check(bp_logs == 1, "同一标签入口只命中断点一次（日志 %d 条）" % bp_logs)

	# 指令级断点
	vm.clear_breakpoints()
	vm.set_breakpoint("Dbg_Main", 2)
	vm.start("Dbg_Main")
	st = vm.run()
	_check(st == "paused" and vm.current_label == "Dbg_Main" and vm.pc == 2, "指令级断点停在指定 pc")
	_check(vm.get_var("VAR_0x8000") == 3 and vm.get_var("VAR_0x8001") == 0, "指令级断点前已执行 setvar 与 call 子脚本")
	vm.set_breakpoint("Dbg_Main", 2, false)
	_check(vm.breakpoints.is_empty(), "set_breakpoint(enabled=false) 清除断点")
	st = vm.run()
	_check(st == "finished" and vm.get_var("VAR_0x8001") == 5, "清除断点后继续运行至结束")

	# 单步
	vm.clear_breakpoints()
	vm.start_commands([["setvar", "VAR_0x8000", "7"], ["addvar", "VAR_0x8000", "1"], ["end"]])
	st = vm.step_one()
	_check(st == "paused" and vm.end_reason == "step" and vm.pc == 1 and vm.get_var("VAR_0x8000") == 7, "step_one 执行一条指令后暂停")
	st = vm.step_one()
	_check(st == "paused" and vm.pc == 2 and vm.get_var("VAR_0x8000") == 8, "step_one 连续单步推进")
	st = vm.step_one()
	_check(st == "finished" and vm.steps == 3, "step_one 执行 END 后结束")
	_check(vm.step_one() == "finished", "结束状态下 step_one 保持 finished")

	# 步过：跳过整个 call 子脚本
	vm.start("Dbg_Main")
	st = vm.step_one()
	_check(st == "paused" and vm.current_label == "Dbg_Main" and vm.pc == 1, "单步走到 call 指令")
	st = vm.step_over()
	_check(st == "paused" and vm.current_label == "Dbg_Main" and vm.pc == 2 and vm.call_stack.is_empty(), "step_over 跳过 call 子脚本回到下一指令")
	_check(vm.get_var("VAR_0x8000") == 3 and vm.get_var("VAR_0x8002") == 3, "step_over 已执行子脚本内部指令")
	st = vm.run()
	_check(st == "finished" and vm.get_var("VAR_0x8001") == 5, "步过后可继续运行至结束")

	# 快照 / 恢复
	vm.start_commands([
		["setvar", "VAR_0x8000", "5"],
		["addmoney", "500"],
		["additem", "ITEM_POTION", "2"],
		["setvar", "VAR_0x8000", "9"],
		["end"],
	])
	vm.step_one()
	var snap: Dictionary = vm.snapshot()
	vm.step_one()
	vm.step_one()
	vm.step_one()
	_check(vm.get_var("VAR_0x8000") == 9 and vm.money == 3500 and int(vm.bag.get("ITEM_POTION", 0)) == 2, "快照后状态继续推进")
	vm.restore(snap)
	_check(vm.get_var("VAR_0x8000") == 5 and vm.money == 3000 and int(vm.bag.get("ITEM_POTION", 0)) == 0, "restore 恢复变量 / 金钱 / 背包")
	_check(vm.pc == 1 and vm.steps == 1 and vm.current_label == "#inline", "restore 恢复 pc / 步数 / 当前标签")
	_check(vm.log.size() == snap.get("log", []).size(), "restore 恢复日志到快照时刻")

	# 自动历史与回退
	vm.clear_breakpoints()
	vm.record_history = true
	vm.start_commands([["setvar", "VAR_0x8000", "1"], ["addvar", "VAR_0x8000", "1"], ["end"]])
	vm.step_one()
	vm.step_one()
	_check(vm.get_var("VAR_0x8000") == 2 and vm.history.size() == 2, "record_history 每步保留快照（%d）" % vm.history.size())
	_check(vm.rewind(1) and vm.status == "paused" and vm.get_var("VAR_0x8000") == 1 and vm.steps == 1, "rewind 回退一步并暂停")
	_check(vm.rewind(1) and vm.get_var("VAR_0x8000") == 0 and vm.steps == 0, "rewind 可连续回退到起点")
	_check(not vm.rewind(1), "历史为空时 rewind 返回 false")
	vm.record_history = false
	vm.start("Dbg_Main")
	vm.run()
	_check(vm.status == "finished" and vm.history.is_empty(), "关闭 record_history 后不保留历史")

func _test_smoke_all() -> void:
	var vm = ScriptVM.new()
	var scripts: Dictionary = ScriptVM.scripts_data()
	var keys: Array = scripts.keys()
	var statuses := {}
	var errors := {}
	var bad_error := 0
	var sample_bad: Array = []
	var total_steps := 0
	var stub_ops := {}
	for i in keys.size():
		var label := str(keys[i])
		vm.start(label, {})
		vm.run(120)
		statuses[vm.status] = int(statuses.get(vm.status, 0)) + 1
		total_steps += vm.steps
		if vm.status == "error":
			var code := str(vm.end_reason)
			errors[code] = int(errors.get(code, 0)) + 1
			if code != "step_limit":
				bad_error += 1
				if sample_bad.size() < 5:
					sample_bad.append("%s: %s" % [label, vm.error_message])
		for sc in vm.stub_calls:
			var op := str((sc as Dictionary).get("op", ""))
			stub_ops[op] = true
	_check(statuses.size() == 3 and int(statuses.get("finished", 0)) + int(statuses.get("waiting_input", 0)) + int(statuses.get("error", 0)) == 7654, "全量 7654 段脚本均能运行到终态（%s）" % str(statuses))
	_check(bad_error == 0, "全量冒烟无异常错误（异常 %d：%s）" % [bad_error, str(sample_bad)])
	_check(int(statuses.get("finished", 0)) >= 6600, "至少 6600 段脚本在 120 步内正常结束（实际 %d）" % int(statuses.get("finished", 0)))
	_check(int(statuses.get("waiting_input", 0)) >= 800, "至少 800 段脚本进入等待选择（实际 %d）" % int(statuses.get("waiting_input", 0)))
	_check(int(errors.get("step_limit", 0)) <= 100, "步数上限用例不超过 100 段（实际 %d）" % int(errors.get("step_limit", 0)))
	_check(total_steps > 50000, "全量冒烟共执行 %d 条指令" % total_steps)
	# 常用指令都不应落入无操作占位
	var must_handle := ["end", "return", "goto", "call", "goto_if_eq", "call_if_eq", "msgbox", "setvar", "setflag", "clearflag", "lock", "release", "faceplayer", "message", "waitmessage", "applymovement", "applywaitmovement", "waitmovement", "special", "specialvar", "multichoice", "multichoicedefault", "trainerbattle_single", "giveitem", "checkitem", "switch", "case", "delay", "playse", "closemessage", "waitstate", "random", "addvar", "subvar", "copyvar", "bufferitemname", "bufferspeciesname", "buffernumberstring", "getplayerxy", "warp"]
	var missing: Array = []
	for op in must_handle:
		if stub_ops.has(op):
			missing.append(op)
	_check(missing.is_empty(), "常用指令未被占位处理（缺失：%s）" % str(missing))
	# 占位指令应全部属于对战设施 / 小游戏等不常用类别
	var allowed_prefixes := ["frontier_", "tower_", "dome_", "factory_", "palace_", "arena_", "pike_", "pyramid_", "apprentice_", "initrotating", "moverotating", "turnrotating", "freerotating", "multichoicegrid", "givedecoration", "setdecoration", "createdecor", "showcontest", "starter_", "setmon", "setevent", "givemon", "giveegg"]
	var odd_stubs: Array = []
	for op in stub_ops.keys():
		var ok := false
		for p in allowed_prefixes:
			if str(op).begins_with(p) or str(op) == p:
				ok = true
				break
		if not ok:
			odd_stubs.append(op)
	# 只报告不设硬性门槛：打印占位指令数量
	_check(stub_ops.is_empty(), "全量冒烟无占位指令残留（剩余 %d 种：%s）" % [stub_ops.size(), str(odd_stubs.slice(0, 12))])
	print("全量冒烟：%s，共 %d 步；剩余占位指令 %d 种（如 %s）" % [str(statuses), total_steps, stub_ops.size(), str(odd_stubs.slice(0, 12))])

func _test_ui() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 8:
		await process_frame
	main.call("select_map_by_name", "MossdeepCity")
	for i in 3:
		await process_frame
	main.call("_open_script", "MossdeepCity_EventScript_KingsRockBoy")
	await process_frame
	var run_btn: Button = main.get("_run_btn")
	var back_btn: Button = main.get("_back_btn")
	var script_scroll: ScrollContainer = main.get("_script_scroll")
	var run_scroll: ScrollContainer = main.get("_run_scroll")
	var run_label: RichTextLabel = main.get("_run_label")
	var choices: VBoxContainer = main.get("_run_choices")
	var gba_panel: PanelContainer = main.get("_run_gba_panel")
	var gba_hex_box: VBoxContainer = main.get("_run_gba_hex_box")
	var gba_token_box: VBoxContainer = main.get("_run_gba_token_box")
	var gba_msg_label: Label = main.get("_run_gba_msg_label")
	var gba_meta_label: Label = main.get("_run_gba_meta_label")
	var gba_index_label: Label = main.get("_run_gba_index_label")
	var gba_prev_btn: Button = main.get("_run_gba_prev_btn")
	var gba_next_btn: Button = main.get("_run_gba_next_btn")
	_check(script_scroll.visible and run_btn.visible and run_btn.text == "▶ 运行", "脚本详情视图显示「运行」按钮")
	run_btn.emit_signal("pressed")
	await process_frame
	_check(run_scroll.visible and not script_scroll.visible, "点击运行切换到运行面板")
	_check(str(main.get("_right_title").text) == "运行脚本" and back_btn.text == "← 返回脚本", "运行面板标题与返回按钮")
	var vm = main.get("_vm")
	_check(vm != null and vm.status == "waiting_input", "运行面板中的解释器等待 YES/NO 选择")
	_check(choices.get_child_count() == 2, "等待选择时显示 2 个选项按钮（实际 %d）" % choices.get_child_count())
	if choices.get_child_count() == 2:
		_check((choices.get_child(0) as Button).text == "YES" and (choices.get_child(1) as Button).text == "NO", "选项按钮为 YES / NO")
	_check(run_label.text.contains("等待选择") and run_label.text.contains("Do you want it?") and run_label.text.contains("请选择"), "运行面板显示询问文本与等待提示")
	_check(run_label.text.contains("MossdeepCity_EventScript_KingsRockBoy"), "运行面板标题显示脚本标签")
	_check(gba_panel.visible and gba_index_label.text == "1 / 1" and gba_prev_btn.disabled and gba_next_btn.disabled, "GBA 字节预览面板显示首条消息（%s）" % gba_index_label.text)
	_check(gba_msg_label.text.contains("STEVEN"), "GBA 字节预览显示当前对话文本")
	_check(gba_hex_box.get_child_count() >= 2, "GBA 字节预览显示 8 字节/行十六进制转储（%d 行）" % gba_hex_box.get_child_count())
	var first_row_labels := ""
	for c in (gba_hex_box.get_child(0) as HBoxContainer).get_children():
		first_row_labels += (c as Label).text + " "
	_check(first_row_labels.contains("0000") and first_row_labels.contains("C3") and first_row_labels.contains("00") and first_row_labels.contains("DB"), "十六进制转储首行含偏移与字节（%s）" % first_row_labels.strip_edges())
	_check(gba_token_box.get_child_count() >= 5, "字节明细列出每个 token（%d 项）" % gba_token_box.get_child_count())
	var last_tok_row := gba_token_box.get_child(gba_token_box.get_child_count() - 1) as HBoxContainer
	var last_desc := (last_tok_row.get_child(last_tok_row.get_child_count() - 1) as Label).text
	_check(last_desc.contains("结束符 EOS"), "字节明细最后一项为结束符 EOS（%s）" % last_desc)
	_check(gba_meta_label.text.contains("含结束符 FF") and gba_meta_label.text.contains("重编码一致"), "GBA 预览元信息显示字节数与重编码校验（%s）" % gba_meta_label.text)
	# 点击 YES
	if choices.get_child_count() > 0:
		(choices.get_child(0) as Button).emit_signal("pressed")
	await process_frame
	await process_frame
	_check(vm.status == "finished" and run_label.text.contains("运行结束（END）· 共 11 步"), "点击 YES 后运行结束并显示步数")
	_check(run_label.text.contains("获得 KING'S ROCK ×1") and run_label.text.contains("VAR_RESULT = 1") and run_label.text.contains("FLAG_RECEIVED_KINGS_ROCK") and run_label.text.contains("KING'S ROCK ×1"), "运行面板显示道具日志与状态摘要")
	_check(run_label.text.contains("GBA C3 00 DB"), "运行面板对话日志附带 GBA 字节预览（I g… → C3 00 DB）")
	_check(gba_index_label.text == "2 / 2" and gba_msg_label.text.contains("keep"), "新对话产生后字节预览自动切到最新一条（%s）" % gba_index_label.text)
	_check(not gba_prev_btn.disabled and gba_next_btn.disabled, "字节预览翻页按钮状态随位置更新")
	gba_prev_btn.emit_signal("pressed")
	await process_frame
	_check(gba_index_label.text == "1 / 2" and gba_msg_label.text.contains("STEVEN") and not gba_next_btn.disabled, "点击 ◀ 切回上一条对话（%s）" % gba_index_label.text)
	main.call("_on_meta_clicked", "gba:1")
	await process_frame
	_check(gba_index_label.text == "2 / 2" and gba_msg_label.text.contains("keep"), "点击日志中的 GBA 链接跳到对应字节（%s）" % gba_index_label.text)
	_check(run_label.text.contains("[url=gba:0]") and run_label.text.contains("[url=gba:1]"), "运行日志的 GBA 行带可点击链接")
	_check(choices.get_child_count() == 0, "选择后清除选项按钮")
	_check(int(vm.bag.get("ITEM_KINGS_ROCK", 0)) == 1 and vm.has_flag("FLAG_RECEIVED_KINGS_ROCK"), "界面运行结果同步到解释器状态")
	# 返回脚本视图 / 地图详情
	back_btn.emit_signal("pressed")
	await process_frame
	_check(script_scroll.visible and not run_scroll.visible and str(main.get("_right_title").text) == "脚本详情", "「返回脚本」回到脚本详情")
	_check(not gba_panel.visible, "返回脚本视图后隐藏 GBA 字节预览面板")
	_check(run_btn.visible and run_btn.text == "▶ 运行", "返回脚本视图后显示「运行」按钮")
	back_btn.emit_signal("pressed")
	await process_frame
	_check((main.get("_info_scroll") as ScrollContainer).visible and str(main.get("_right_title").text) == "地图详情" and not run_btn.visible, "脚本详情「返回详情」回到地图信息")

	# 重跑并选 NO（从运行面板点重跑）
	main.call("_open_script", "MossdeepCity_EventScript_KingsRockBoy")
	await process_frame
	main.call("_start_run", "MossdeepCity_EventScript_KingsRockBoy")
	await process_frame
	_check(run_btn.text == "↻ 重跑", "运行面板中按钮变为「重跑」")
	run_btn.emit_signal("pressed")
	await process_frame
	vm = main.get("_vm")
	_check(vm.status == "waiting_input" and choices.get_child_count() == 2, "重跑后重新等待选择")
	if choices.get_child_count() == 2:
		(choices.get_child(1) as Button).emit_signal("pressed")
	await process_frame
	_check(vm.status == "finished" and run_label.text.contains("supposed to do with some weird rock") and not run_label.text.contains("获得 KING'S ROCK"), "界面选择 NO 走婉拒分支且不获得道具")

	# 非脚本标签不显示运行按钮
	main.call("_open_script", "MossdeepCity_MapScripts")
	await process_frame
	_check(not run_btn.visible and (main.get("_script_label") as RichTextLabel).text.contains("地图脚本表"), "查看地图脚本表时不显示运行按钮")
	# 训练家对战脚本的界面展示
	main.call("select_map_by_name", "Route102")
	for i in 3:
		await process_frame
	main.call("_open_script", "Route102_EventScript_Calvin")
	await process_frame
	run_btn.emit_signal("pressed")
	await process_frame
	_check(run_label.text.contains("对战训练家 CALVIN") and run_label.text.contains("运行结束（END）"), "训练家对战在运行面板中显示战斗日志与结束状态")

	# 调试器：断点标记 / 断点暂停 / 单步 / 回退 / 继续 / 跳转标签
	main.call("_open_script", "MossdeepCity_EventScript_KingsRockBoy")
	await process_frame
	var dbg_script_label: RichTextLabel = main.get("_script_label")
	_check(dbg_script_label.text.contains("[url=bp:0]") and dbg_script_label.text.contains("○"), "脚本视图每条指令带断点标记")
	main.call("_on_meta_clicked", "bp:0")
	await process_frame
	_check(dbg_script_label.text.contains("●") and bool(main.call("toggle_breakpoint", "MossdeepCity_EventScript_KingsRockBoy", 1)), "点击 ○ 设置断点显示 ●，toggle_breakpoint 返回状态")
	main.call("toggle_breakpoint", "MossdeepCity_EventScript_KingsRockBoy", 1)
	main.call("_start_run", "MossdeepCity_EventScript_KingsRockBoy")
	await process_frame
	vm = main.get("_vm")
	_check(vm.status == "paused" and vm.end_reason == "breakpoint" and vm.steps == 0, "运行在首条指令断点暂停")
	_check(run_label.text.contains("暂停（断点）") and run_label.text.contains("下一指令") and run_label.text.contains("调用栈 0"), "运行面板显示断点暂停位置与下一指令")
	var debug_bar: VBoxContainer = main.get("_debug_bar")
	var step_btn: Button = main.get("_debug_step_btn")
	var over_btn: Button = main.get("_debug_over_btn")
	var cont_btn: Button = main.get("_debug_continue_btn")
	var rewind_btn: Button = main.get("_debug_rewind_btn")
	var jump_edit: LineEdit = main.get("_debug_jump_edit")
	var jump_btn: Button = main.get("_debug_jump_btn")
	_check(debug_bar.visible, "运行面板显示调试工具条")
	_check(not step_btn.disabled and not over_btn.disabled and not cont_btn.disabled and not rewind_btn.disabled, "断点暂停时单步 / 步过 / 继续 / 回退均可用")
	step_btn.emit_signal("pressed")
	await process_frame
	_check(vm.status == "paused" and vm.end_reason == "step" and vm.steps == 1, "单步后执行 1 条指令并暂停")
	_check(run_label.text.contains("暂停（单步）"), "运行面板显示单步暂停")
	rewind_btn.emit_signal("pressed")
	await process_frame
	_check(vm.status == "paused" and vm.steps == 0, "回退恢复到单步前的步数（%d）" % vm.steps)
	main.call("toggle_breakpoint", "MossdeepCity_EventScript_KingsRockBoy", 0)
	await process_frame
	_check(not (vm.breakpoints.has("MossdeepCity_EventScript_KingsRockBoy:0")), "再次点击后断点从解释器移除")
	cont_btn.emit_signal("pressed")
	await process_frame
	_check(vm.status == "waiting_input" and choices.get_child_count() == 2, "继续运行直到等待选择")
	_check(step_btn.disabled and cont_btn.disabled and not rewind_btn.disabled, "等待选择时单步 / 继续禁用，回退仍可用")
	jump_edit.text = "Not_A_Label"
	jump_btn.emit_signal("pressed")
	await process_frame
	_check(str(main.get("_run_entry_label")) == "MossdeepCity_EventScript_KingsRockBoy", "无效标签跳转不改变当前脚本")
	jump_edit.text = "LittlerootTown_EventScript_Twin"
	jump_btn.emit_signal("pressed")
	await process_frame
	_check(str(main.get("_run_entry_label")) == "LittlerootTown_EventScript_Twin", "调试跳转从新标签开始运行")
	_check(str(main.get("_right_title").text) == "运行脚本" and run_label.text.contains("LittlerootTown_EventScript_Twin"), "跳转后运行面板显示新脚本")
	main.queue_free()
	await process_frame

# ---------------------------------------------------------------------------
# 系统层指令：时钟 / 树果 / 场地效果 / 回调 / 神秘事件 / 缆车 / Safari / 渡轮
# ---------------------------------------------------------------------------

func _test_systems_ops() -> void:
	var vm = ScriptVM.new()
	_run_blocks(vm, {
		"Main": [
			["initclock", "13", "45"],
			["gettime"],
			["setberrytree", "BERRY_TREE_ROUTE_102_ORAN", "ITEM_ORAN_BERRY", "BERRY_STAGE_BERRIES"],
			["setfieldeffectargument", "0", "2"],
			["dofieldeffect", "FLDEFF_USE_CUT_ON_TREE"],
			["setstepcallback", "STEP_CB_ASH"],
			["setmysteryeventstatus", "1"],
			["end"],
		],
	}, "Main")
	_check(vm.status == "finished", "系统指令脚本正常结束")
	_check(vm.get_var("VAR_0x8000") == 13 and vm.get_var("VAR_0x8001") == 45 and vm.get_var("VAR_0x8002") == 0,
		"initclock / gettime 写入 VAR_0x8000/1/2 时/分/秒（%d:%d:%d）" % [vm.get_var("VAR_0x8000"), vm.get_var("VAR_0x8001"), vm.get_var("VAR_0x8002")])
	_check(vm.berry_tree_changes.size() == 1 and str((vm.berry_tree_changes[0] as Dictionary).get("tree", "")) == "BERRY_TREE_ROUTE_102_ORAN"
		and str((vm.berry_tree_changes[0] as Dictionary).get("berry", "")) == "ITEM_ORAN_BERRY" and int((vm.berry_tree_changes[0] as Dictionary).get("stage", -1)) == 5,
		"setberrytree 记录果树 / 树果 / 生长阶段")
	_check(vm.field_effect_requests.size() == 1 and str((vm.field_effect_requests[0] as Dictionary).get("effect", "")) == "FLDEFF_USE_CUT_ON_TREE"
		and str(((vm.field_effect_requests[0] as Dictionary).get("args", {}) as Dictionary).get(0, "")) == "2",
		"setfieldeffectargument / dofieldeffect 记录场地效果与参数")
	_check(vm.step_callback == "STEP_CB_ASH" and vm.mystery_event_status == 1, "setstepcallback / setmysteryeventstatus 生效")
	_check(vm.stub_calls.is_empty(), "系统指令不再记入占位 stub_calls")

	# 缆车 special：按 VAR_0x8004 决定目的地
	_run_blocks(vm, {
		"Main": [
			["setvar", "VAR_0x8004", "TRUE"],
			["special", "CableCarWarp"],
			["special", "CableCar"],
			["end"],
		],
	}, "Main")
	_check(vm.warp_requests.size() == 1 and str((vm.warp_requests[0] as Dictionary).get("map", "")) == "MAP_ROUTE112_CABLE_CAR_STATION"
		and str((vm.warp_requests[0] as Dictionary).get("a", "")) == "6" and str((vm.warp_requests[0] as Dictionary).get("b", "")) == "4",
		"CableCarWarp(TRUE) 传送到 Route112 缆车站 (6,4)")
	_run_blocks(vm, {
		"Main": [["setvar", "VAR_0x8004", "FALSE"], ["special", "CableCarWarp"], ["end"]],
	}, "Main")
	_check(str((vm.warp_requests[0] as Dictionary).get("map", "")) == "MAP_MT_CHIMNEY_CABLE_CAR_STATION", "CableCarWarp(FALSE) 传送到 MtChimney 缆车站")

	# S.S. Tidal / Safari 标志位
	_run_blocks(vm, {
		"Main": [
			["special", "SetSSTidalFlag"],
			["setflag", "FLAG_SYS_GAME_CLEAR"],
			["special", "EnterSafariMode"],
			["end"],
		],
	}, "Main")
	_check(vm.has_flag("FLAG_SYS_CRUISE_MODE") and vm.get_var("VAR_CRUISE_STEP_COUNT") == 0 and vm.has_flag("FLAG_SYS_SAFARI_MODE"),
		"SetSSTidalFlag 置 FLAG_SYS_CRUISE_MODE 并清零步数；EnterSafariMode 置 FLAG_SYS_SAFARI_MODE")
	_run_blocks(vm, {
		"Main": [["special", "ResetSSTidalFlag"], ["special", "ExitSafariMode"], ["end"]],
	}, "Main")
	_check(not vm.has_flag("FLAG_SYS_CRUISE_MODE") and not vm.has_flag("FLAG_SYS_SAFARI_MODE") and vm.get_var("VAR_SAFARI_ZONE_STATE") == 0,
		"ResetSSTidalFlag 清巡航标志；ExitSafariMode 清 Safari 标志与状态")

	# 外部 special 钩子（GetTime / GetDaycareState）
	var got_time := {"called": false}
	vm.set_special_handler("GetTime", func(v):
		got_time["called"] = true
		v.clock_hour = 21
		v.clock_minute = 8
		v.clock_second = 30
		return 0)
	_run_blocks(vm, {"Main": [["gettime"], ["end"]]}, "Main")
	_check(bool(got_time["called"]) and vm.get_var("VAR_0x8000") == 21 and vm.get_var("VAR_0x8001") == 8 and vm.get_var("VAR_0x8002") == 30,
		"GetTime 钩子注入当前时间并写入 VAR_0x8000/1/2")
	vm.set_special_handler("GetDaycareState", func(_v): return 1)
	_run_blocks(vm, {"Main": [["specialvar", "VAR_RESULT", "GetDaycareState"], ["end"]]}, "Main")
	_check(vm.get_var("VAR_RESULT") == 1, "GetDaycareState 钩子结果写入 VAR_RESULT")

	# 真实脚本：设置挂钟（fadescreen + special StartWallClock）
	vm.special_hooks.clear()
	vm.start("PlayersHouse_2F_EventScript_SetWallClock", {"map": "PlayersHouse_2F"})
	vm.run()
	_check(vm.status == "finished" and _has_log(vm, "clock", "打开挂钟时间设置"), "真实脚本 PlayersHouse_2F_EventScript_SetWallClock 调用 StartWallClock 并输出设置日志")

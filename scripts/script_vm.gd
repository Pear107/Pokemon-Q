extends RefCounted

const GameSystemsScript = preload("res://scripts/game_systems.gd")

const DIR_S := 1
const DIR_N := 2
const DIR_W := 3
const DIR_E := 4

## 宝可梦绿宝石（BPEE）事件脚本解释器。
##
## 直接解释 data/scripts/ 下导出的事件脚本（宏调用级指令），提供：
##   * 事件变量（VAR_*）、标志位（FLAG_*）、训练家击败标志、16 位运算与表达式evaluation
##   * 顺序 / 条件跳转、call / return 栈、switch / case
##   * 对话 msgbox / message / yesnobox / multichoice（可暂停等待选择）、文本占位符与缓冲区
##   * 背包 / PC 道具、金钱、游戏币、队伍（givemon / setwildbattle / trainerbattle 模拟胜利）
##   * 移动脚本模拟（更新对象坐标）、物件显隐 / 位置、天气、传送请求、地图块修改记录
##   * special / specialvar 外部钩子（可注册 Callable，未实现的按 0 返回）
##   * 其余不常用指令按「记入 trace 的无操作占位」处理，保证任意脚本都能安全跑完
##
## 用法：
##   var vm = preload("res://scripts/script_vm.gd").new()
##   vm.start("LittlerootTown_EventScript_Twin", {"map": "LittlerootTown"})
##   vm.run()
##   while vm.status == "waiting_input":
##       vm.choose(0)   # 0 = YES / 第一个选项
##       vm.run()
##   print(vm.log)

const CMP_LESS := 0
const CMP_EQUAL := 1
const CMP_GREATER := 2

const COND_TABLE := {
	0: [true, false, false],   # LESS_THAN / FALSE
	1: [false, true, false],   # EQUAL / TRUE
	2: [false, false, true],   # GREATER_THAN
	3: [true, true, false],    # LESS_THAN_OR_EQUAL
	4: [false, true, true],    # GREATER_THAN_OR_EQUAL
	5: [true, false, true],    # NOT_EQUAL
}

const CONST_VALUES := {
	"TRUE": 1, "FALSE": 0, "YES": 1, "NO": 0, "MALE": 0, "FEMALE": 1, "LESS_THAN": 0, "EQUAL": 1, "GREATER_THAN": 2, "LESS_THAN_OR_EQUAL": 3, "GREATER_THAN_OR_EQUAL": 4, "NOT_EQUAL": 5, "MAX_COINS": 9999, "MAX_MONEY": 999999, "NUM_TRAINER_FAN_CLUB_MEMBERS": 8, "MAX_PARTY_SIZE": 6, "PARTY_SIZE": 6, "MSGBOX_DEFAULT": 4, "MSGBOX_YESNO": 5, "MSGBOX_NPC": 2, "MSGBOX_SIGN": 3, "MSGBOX_AUTOCLOSE": 6, "MSGBOX_GETPOINTS": 9, "MSGBOX_POKENAV": 10, "MON_GIVEN_TO_PARTY": 0, "MON_GIVEN_TO_PC": 1, "MON_CANT_GIVE": 2, "LOCALID_PLAYER": 255, "MULTI_PARTY_SIZE": 3, "FRONTIER_PARTY_SIZE": 3, "FRONTIER_DOUBLES_PARTY_SIZE": 4, "FRONTIER_MULTI_PARTY_SIZE": 2,
	"DIR_SOUTH": 1, "DIR_NORTH": 2, "DIR_WEST": 3, "DIR_EAST": 4,
	"SPECIAL_BATTLE_EREADER": 2, "SPECIAL_BATTLE_TOWER": 0, "SPECIAL_BATTLE_SECRET_BASE": 1,
	"SPECIAL_BATTLE_DOME": 3, "SPECIAL_BATTLE_PALACE": 4, "SPECIAL_BATTLE_ARENA": 5,
	"SPECIAL_BATTLE_FACTORY": 6, "SPECIAL_BATTLE_PIKE_SINGLE": 7, "SPECIAL_BATTLE_STEVEN": 8,
	"SPECIAL_BATTLE_PIKE_DOUBLE": 9, "SPECIAL_BATTLE_PYRAMID": 10,
	"LINKUP_ONGOING": 0, "LINKUP_SUCCESS": 1, "LINKUP_SOMEONE_NOT_READY": 2, "LINKUP_DIFF_SELECTIONS": 3,
	"LINKUP_WRONG_NUM_PLAYERS": 4, "LINKUP_FAILED": 5, "LINKUP_CONNECTION_ERROR": 6,
	"USING_SINGLE_BATTLE": 1, "USING_DOUBLE_BATTLE": 2, "USING_TRADE_CENTER": 3,
	"USING_RECORD_CORNER": 4, "USING_MULTI_BATTLE": 5, "USING_UNION_ROOM": 6,
	"USING_BERRY_CRUSH": 7, "USING_MINIGAME": 8, "USING_BATTLE_TOWER": 9,
	"PLAYER_HAS_TWO_USABLE_MONS": 0, "LINK_GROUP_SINGLE_BATTLE": 0, "LINK_GROUP_DOUBLE_BATTLE": 1, "LINK_GROUP_MULTI_BATTLE": 2,
	"B_OUTCOME_WON": 1, "B_OUTCOME_LOST": 2, "B_OUTCOME_DREW": 3, "B_OUTCOME_RAN": 4,
	"B_OUTCOME_PLAYER_TELEPORTED": 5, "B_OUTCOME_MON_FLED": 6, "B_OUTCOME_CAUGHT": 7,
	"B_OUTCOME_NO_SAFARI_BALLS": 8, "B_OUTCOME_FORFEITED": 9, "B_OUTCOME_MON_TELEPORTED": 10,
	"BERRY_STAGE_NO_BERRY": 0, "BERRY_STAGE_PLANTED": 1, "BERRY_STAGE_SPROUTED": 2, "BERRY_STAGE_TALLER": 3,
	"BERRY_STAGE_FLOWERING": 4, "BERRY_STAGE_BERRIES": 5, "BERRY_STAGE_SPARKLING": 255,
	"CONTEST_CATEGORY_COOL": 0, "CONTEST_CATEGORY_BEAUTY": 1, "CONTEST_CATEGORY_CUTE": 2,
	"CONTEST_CATEGORY_SMART": 3, "CONTEST_CATEGORY_TOUGH": 4, "CONTEST_CATEGORIES_COUNT": 5,
	"CONTEST_RANK_NORMAL": 0, "CONTEST_RANK_SUPER": 1, "CONTEST_RANK_HYPER": 2, "CONTEST_RANK_MASTER": 3, "CONTEST_RANK_LINK": 4,
	"CONTEST_TYPE_NPC_NORMAL": 1, "CONTEST_TYPE_NPC_SUPER": 2, "CONTEST_TYPE_NPC_HYPER": 3, "CONTEST_TYPE_NPC_MASTER": 4, "CONTEST_TYPE_LINK": 5,
	"FRONTIER_LVL_50": 0, "FRONTIER_LVL_OPEN": 1, "FRONTIER_LVL_TENT": 2,
	"FRONTIER_MODE_SINGLES": 0, "FRONTIER_MODE_DOUBLES": 1, "FRONTIER_MODE_MULTIS": 2, "FRONTIER_MODE_LINK_MULTIS": 3,
	"FRONTIER_BRAIN_NOT_READY": 0, "FRONTIER_BRAIN_SILVER": 1, "FRONTIER_BRAIN_GOLD": 2,
	"FRONTIER_BRAIN_STREAK": 3, "FRONTIER_BRAIN_STREAK_LONG": 4,
	"SS_TIDAL_BOARD_SLATEPORT": 1, "SS_TIDAL_DEPART_SLATEPORT": 2, "SS_TIDAL_HALFWAY_LILYCOVE": 3,
	"SS_TIDAL_LAND_LILYCOVE": 4, "SS_TIDAL_BOARD_LILYCOVE": 5, "SS_TIDAL_DEPART_LILYCOVE": 6,
	"SS_TIDAL_HALFWAY_SLATEPORT": 7, "SS_TIDAL_LAND_SLATEPORT": 8, "SS_TIDAL_EXIT_CURRENTS_RIGHT": 9, "SS_TIDAL_EXIT_CURRENTS_LEFT": 10,
	"MULTI_B_PRESSED": 127, "POCKET_ITEMS": 1, "POCKET_POKE_BALLS": 2, "POCKET_TM_HM": 3, "POCKET_BERRIES": 4, "POCKET_KEY_ITEMS": 5,
	"CHALLENGE_STATUS_SAVING": 1, "CHALLENGE_STATUS_PAUSED": 2, "CHALLENGE_STATUS_WON": 3, "CHALLENGE_STATUS_LOST": 4,
}

# 通过 gSpecialVar_Result 输出结果的 special（非 specialvar）：无钩子 / 未实现时写 VAR_RESULT=0 占位
const RESULT_SPECIALS := [
	"ShowScrollableMultichoice", "ChoosePartyForBattleFrontier", "BufferFanClubTrainerName",
	"SetBattledOwnerFromResult", "InterviewBefore", "DoSpecialTrainerBattle",
	"ChooseHalfPartyForBattle", "BattleSetup_StartLegendaryBattle",
	"ShowFrontierExchangeCornerItemIconWindow", "CloseFrontierExchangeCornerItemIconWindow",
	"HasEnoughMonsForDoubleBattle", "BufferMonNickname", "ChoosePartyMon",
	"StartRegiBattle", "GetDewfordHallPaintingNameIndex", "ShouldTryGetTrainerScript",
	"IsSelectedMonEgg", "TryEnterContestMon", "ScriptMenu_CreateLilycoveSSTidalMultichoice",
	"GetLilycoveSSTidalSelection", "CheckPlayerHasSecretBase", "TryBattleLinkup",
	"ChooseMonForWirelessMinigame", "PlayBardSong", "GiddyShouldTellAnotherTale",
	"ShowDaycareLevelMenu", "SetQuizLadyState_Complete", "TakeBerryPowder",
	"PrintPlayerBerryPowderAmount", "FinishCyclingRoadChallenge", "IsGrassTypeInParty",
	"IsTrendyPhraseBoring", "BufferDeepLinkPhrase", "ChooseMonForMoveRelearner",
	"IsMonOTIDNotPlayers", "BufferTMHMMoveName",
]

const CALL_DEPTH_LIMIT := 64
const MAX_ITEM_COUNT := 999
const DEFAULT_RUN_STEPS := 20000

# 脚本文件内 .set 别名（仅列出脚本执行时会用到的少量项）
const VAR_ALIASES := {
	"ITEMID": "VAR_0x8000", "AMOUNT": "VAR_0x8001", "NUM_OPPONENTS": "VAR_0x8009",
}

# gStdScripts 索引表（STD_* / MSGBOX_* 宏参数 -> 标准脚本标签）
const STD_SCRIPT_LIST := [
	"Std_ObtainItem", "Std_FindItem", "Std_MsgboxNPC", "Std_MsgboxSign",
	"Std_MsgboxDefault", "Std_MsgboxYesNo", "Std_MsgboxAutoclose",
	"Std_ObtainDecoration", "Std_RegisteredInMatchCall", "Std_MsgboxGetPoints",
	"Std_MsgboxPokenav",
]
const STD_SCRIPTS := {
	"STD_OBTAIN_ITEM": "Std_ObtainItem", "STD_FIND_ITEM": "Std_FindItem",
	"STD_OBTAIN_DECORATION": "Std_ObtainDecoration", "STD_REGISTER_MATCH_CALL": "Std_RegisteredInMatchCall",
	"MSGBOX_NPC": "Std_MsgboxNPC", "MSGBOX_SIGN": "Std_MsgboxSign", "MSGBOX_DEFAULT": "Std_MsgboxDefault",
	"MSGBOX_YESNO": "Std_MsgboxYesNo", "MSGBOX_AUTOCLOSE": "Std_MsgboxAutoclose",
	"MSGBOX_GETPOINTS": "Std_MsgboxGetPoints", "MSGBOX_POKENAV": "Std_MsgboxPokenav",
}

# 静态数据缓存（整个进程只解析一次 JSON）
static var _data: Dictionary = {}
static var _data_ready: bool = false
static var _map_cache: Dictionary = {}
static var _eval_cache: Dictionary = {}
static var _sym_ids: Dictionary = {}
static var _sym_names: Dictionary = {}
static var _control_re: RegEx = null
static var _token_re: RegEx = null
static var _charmap: Dictionary = {}
static var _charmap_ready: bool = false
static var _charmap_multi: Array = []   # 多字节命名符号 [{bytes: PackedByteArray, name: String}]（长→短）
static var _gfx_consts: Dictionary = {} # OBJ_EVENT_GFX_* -> 编号（data/overworld/gfx_ids.json）
static var _gfx_consts_ready: bool = false

# ---- 运行状态 ----
var status: String = "idle"          # idle / running / waiting_input / finished / error
var end_reason: String = ""          # end / return / end_of_script / step_limit / error code
var error_message: String = ""
var steps: int = 0
var current_label: String = ""
var current_cmds: Array = []
var pc: int = 0
var call_stack: Array = []
var comparison_result: int = 0

var vars: Dictionary = {}
var flags: Dictionary = {}
var string_vars: Dictionary = {}
var bag: Dictionary = {}
var pc_items: Dictionary = {}
var money: int = 3000
var coins: int = 0
var party: Array = []
var objects: Dictionary = {}
var tile_changes: Array = []
var tile_change_gen: int = 0   # 每次 reset 递增，供 overworld 重置消费游标
var warp_requests: Array = []
var weather: String = ""
var wild_battle: Dictionary = {}
var battle_requests: Array = []   # 脚本触发的真实战斗请求（供 overworld 切入战斗场景）
var battle_cont_frames: Array = []  # CONTINUE_SCRIPT 战后回调返回帧
var last_battle_outcome: int = 0
var player_trainer_id: int = 12345
# ---- 绿宝石系统指令状态（时钟 / 场地效果 / 树果树 / 选项回调 / 神秘事件） ----
var clock_hour: int = 10
var clock_minute: int = 0
var clock_second: int = 0
var field_effect_args: Dictionary = {}
var field_effect_requests: Array = []
var berry_tree_changes: Array = []
var step_callback: String = ""
var mystery_event_status: int = 0
var player_pos: Vector2i = Vector2i.ZERO
var player_facing: int = DIR_S
var player_visible: bool = true
var player_gender: String = "MALE"
var player_name: String = "BRENDAN"
var rival_name: String = "MAY"
var current_map: String = ""
var map_data: Dictionary = {}
var script_args: Array = [0, 0, 0, 0]
var last_item: String = ""
var last_moved_object: String = ""
var runtime_text: String = ""        # gStringVar4 运行时文本缓冲区
var last_gba_error: String = ""      # 最近一次 encode_gba_text 的错误信息（成功为空）
var pending_warp: Dictionary = {}    # setwarp 设置的待执行传送目标
var facility_data: Dictionary = {}   # 对战设施 / 开拓区数据（*_set / *_get 存取）
var aux_state: Dictionary = {}       # 学徒 / 训练家山丘 / 旋转机关 / 华丽大赛等辅助状态
var map_layout_index: String = ""    # 当前地图布局（setmaplayoutindex，跨脚本会话保持，切图时由 overworld 重置）
var decorations: Dictionary = {}     # 已拥有的装饰品

var log: Array = []                  # 面向界面的叙事日志（对话 / 道具 / 战斗 / 状态变化…）
var trace: Array = []                # 每条指令的执行轨迹
var special_calls: Array = []        # special / specialvar 调用记录
var stub_calls: Array = []           # 走到无操作占位处理的指令
var handled_ops: Dictionary = {}     # 实际执行过的显式处理指令
var touched_vars: Dictionary = {}
var touched_flags: Dictionary = {}

var input_options: Array = []        # 等待选择时的按钮选项 [{text, value}]
var pending_input: Dictionary = {}
var special_wait: String = ""      # 非空时 special 执行后挂起 VM（如挂钟界面），等待外部恢复

# ---- 调试：断点 / 单步 / 快照 ----
var breakpoints: Dictionary = {}     # "label"（标签入口）或 "label:pc"（指令下标）-> true
var record_history: bool = false     # 为 true 时每步自动保留快照（重跑 / 回退用）
var history_limit: int = 100
var history: Array = []              # 快照栈（不随 reset 以外的状态复制）
var _bp_armed_label: String = ""     # 刚命中的标签断点（避免恢复后在同一标签入口反复停下）
var _bp_skip_key: String = ""        # 刚命中的标签:pc 断点

# 测试 / 扩展：覆盖或新增脚本、文本、移动脚本
var custom_scripts: Dictionary = {}
var custom_texts: Dictionary = {}
var custom_movements: Dictionary = {}
var special_hooks: Dictionary = {}   # special 名 -> Callable(vm) -> int
var command_hooks: Dictionary = {}   # 指令名 -> Callable(vm, cmd_array)

var rng := RandomNumberGenerator.new()

# 表达式解析临时状态
var _ep_src: String = ""
var _ep_pos: int = 0


# ---------------------------------------------------------------------------
# 静态数据加载
# ---------------------------------------------------------------------------

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


static func ensure_data() -> void:
	if _data_ready:
		return
	_data_ready = true
	var sd := _read_json("res://data/scripts/scripts.json")
	var md := _read_json("res://data/scripts/movements.json")
	var td := _read_json("res://data/scripts/texts.json")
	var tb := _read_json("res://data/scripts/tables.json")
	var idx := _read_json("res://data/scripts/index.json")
	var mc := _read_json("res://data/scripts/multichoice.json")
	var names := _read_json("res://data/names.json")
	var trainers_doc := _read_json("res://data/trainers.json")
	var map_index := _read_json("res://data/maps_index.json")

	var trainer_map := {}
	var trainers_list = trainers_doc.get("trainers", [])
	if trainers_list is Array:
		for t in trainers_list:
			if t is Dictionary:
				trainer_map[str((t as Dictionary).get("id", ""))] = t
	var maps_by_name := {}
	for m in map_index.get("maps", []):
		if m is Dictionary:
			maps_by_name[str((m as Dictionary).get("name", ""))] = m

	var scripts_map: Dictionary = sd.get("scripts", {}) if sd.get("scripts") is Dictionary else {}
	# 计算每个脚本块在同一源文件中的顺序后继（用于汇编级 fall-through）与纯数据块
	var by_file: Dictionary = {}
	var data_only_ops := {".byte": true, ".2byte": true, ".4byte": true, ".short": true,
		".word": true, ".align": true, ".balign": true, "pokemartlistend": true}
	var data_only: Dictionary = {}
	for label in scripts_map.keys():
		var rec = scripts_map[label]
		if not (rec is Dictionary):
			continue
		var rd := rec as Dictionary
		var src_file := str(rd.get("file", ""))
		if not by_file.has(src_file):
			by_file[src_file] = []
		(by_file[src_file] as Array).append({"line": int(rd.get("line", 0)), "label": str(label)})
		var all_data := true
		var cmds: Array = rd.get("cmds", []) if rd.get("cmds", []) is Array else []
		for ce in cmds:
			if not (ce is Array) or (ce as Array).is_empty():
				continue
			if not data_only_ops.has(str((ce as Array)[0])):
				all_data = false
				break
		if all_data:
			data_only[str(label)] = true
	var next_label: Dictionary = {}
	for src_file in by_file.keys():
		var arr: Array = by_file[src_file] as Array
		arr.sort_custom(func(a, b): return int((a as Dictionary)["line"]) < int((b as Dictionary)["line"]))
		for i in range(arr.size() - 1):
			var cur_lbl := str((arr[i] as Dictionary)["label"])
			var nxt_lbl := str((arr[i + 1] as Dictionary)["label"])
			if int((arr[i] as Dictionary)["line"]) < int((arr[i + 1] as Dictionary)["line"]):
				next_label[cur_lbl] = nxt_lbl

	_data = {
		"scripts": scripts_map,
		"next_label": next_label,
		"data_only": data_only, "movements": md.get("movements", {}) if md.get("movements") is Dictionary else {}, "texts": td.get("texts", {}) if td.get("texts") is Dictionary else {}, "tables": tb.get("tables", {}) if tb.get("tables") is Dictionary else {}, "commands": idx.get("commands", {}) if idx.get("commands") is Dictionary else {}, "movement_commands": idx.get("movement_commands", {}) if idx.get("movement_commands") is Dictionary else {}, "multichoice": mc.get("lists", {}) if mc.get("lists") is Dictionary else {}, "stdstrings": mc.get("stdstrings", {}) if mc.get("stdstrings") is Dictionary else {}, "names": names, "trainers": trainer_map, "maps": maps_by_name,
	}


static func scripts_data() -> Dictionary:
	ensure_data()
	return _data["scripts"] as Dictionary


## 原版 NewGameInitData → RunScriptImmediately(EventScript_ResetAllMapFlags)：
## 收集该脚本里所有 setflag 作为新游戏初始隐藏旗标（尚未登场的人物 / 物件默认隐藏）。
static func initial_map_flags() -> Dictionary:
	ensure_data()
	var out := {}
	var rec = (_data["scripts"] as Dictionary).get("EventScript_ResetAllMapFlags")
	if rec is Dictionary:
		var cmds: Array = (rec as Dictionary).get("cmds", []) as Array
		for c in cmds:
			if c is Array and (c as Array).size() >= 2 and str((c as Array)[0]) == "setflag":
				out[str((c as Array)[1])] = true
	return out


static func texts_data() -> Dictionary:
	ensure_data()
	return _data["texts"] as Dictionary


static func movements_data() -> Dictionary:
	ensure_data()
	return _data["movements"] as Dictionary


static func multichoice_data() -> Dictionary:
	ensure_data()
	return _data["multichoice"] as Dictionary


## 加载 GBA 字符集映射（data/charmap.json，由 pokeemerald/charmap.txt 导出）。
static func charmap_data() -> Dictionary:
	if _charmap_ready:
		return _charmap
	_charmap_ready = true
	_charmap = _read_json("res://data/charmap.json")
	var multi_map: Dictionary = {}
	if _charmap.get("multi_symbols") is Dictionary:
		multi_map = _charmap.get("multi_symbols") as Dictionary
	var arr: Array = []
	for hx in multi_map.keys():
		arr.append({"bytes": _hex_bytes(str(hx)), "name": str(multi_map[hx])})
	arr.sort_custom(func(a, b): return ((a as Dictionary)["bytes"] as PackedByteArray).size() > ((b as Dictionary)["bytes"] as PackedByteArray).size())
	_charmap_multi = arr
	return _charmap


static func _hex_bytes(hx: String) -> PackedByteArray:
	var out := PackedByteArray()
	var s := hx.strip_edges()
	var i := 1
	while i < s.length():
		out.append(s.substr(i - 1, 2).hex_to_int())
		i += 2
	return out


static func _byte_hex(b: int) -> String:
	return "%02X" % (b & 0xFF)


## GBA 字节 → 大写无分隔十六进制串（如 "C2D9E0FF"）。
static func gba_hex(bytes: PackedByteArray) -> String:
	var parts := PackedStringArray()
	for b in bytes:
		parts.append(_byte_hex(b))
	return "".join(parts)


## 源码文本 → GBA 字符字节（按 charmap.txt 映射）。
## 支持 \n \p \l 等转义、{PLAYER} 等占位符、{PAUSE 15} 等带参数控制码；失败返回空并写 last_gba_error。
func encode_gba_text(text: String, append_eos: bool = true) -> PackedByteArray:
	last_gba_error = ""
	var cm: Dictionary = charmap_data()
	if cm.is_empty():
		last_gba_error = "charmap.json 未加载"
		return PackedByteArray()
	var chars: Dictionary = cm.get("chars", {})
	var escapes: Dictionary = cm.get("escapes", {})
	var constants: Dictionary = cm.get("constants", {})
	var out := PackedByteArray()
	var i := 0
	var n := text.length()
	while i < n:
		var ch := text[i]
		if ch == "\\":
			if i + 1 >= n:
				last_gba_error = "反斜杠后缺少转义字符（位置 %d）" % i
				return PackedByteArray()
			var nxt := text[i + 1]
			var hx := str(escapes.get(nxt, ""))
			if hx == "" and (nxt == "\"" or nxt == "\\"):
				hx = str(chars.get(nxt, ""))
			if hx == "":
				last_gba_error = "未知转义 \\%s（位置 %d）" % [nxt, i]
				return PackedByteArray()
			out.append_array(_hex_bytes(hx))
			i += 2
			continue
		if ch == "{":
			var j := text.find("}", i)
			if j < 0:
				last_gba_error = "未闭合的 {（位置 %d）" % i
				return PackedByteArray()
			var inner := text.substr(i + 1, j - i - 1).strip_edges()
			if inner == "":
				last_gba_error = "空的 {}（位置 %d）" % i
				return PackedByteArray()
			var toks: PackedStringArray = inner.split(" ", false)
			for tok in toks:
				var tk := str(tok).strip_edges()
				if tk == "":
					continue
				var hx2 := str(constants.get(tk, ""))
				if hx2 != "":
					out.append_array(_hex_bytes(hx2))
					continue
				var val := 0
				var size := 1
				if tk.begins_with("0x") or tk.begins_with("0X"):
					var digits := tk.substr(2)
					if digits.length() == 2:
						size = 1
					elif digits.length() == 4:
						size = 2
					elif digits.length() == 8:
						size = 4
					else:
						last_gba_error = "非法十六进制字面量 %s（位置 %d）" % [tk, i]
						return PackedByteArray()
					if not digits.is_valid_hex_number(false):
						last_gba_error = "非法十六进制字面量 %s（位置 %d）" % [tk, i]
						return PackedByteArray()
					val = digits.hex_to_int()
				elif tk.is_valid_int():
					val = tk.to_int()
					if val >= 0x10000:
						size = 4
					elif val >= 0x100:
						size = 2
					else:
						size = 1
				else:
					last_gba_error = "未知常量 %s（位置 %d）" % [tk, i]
					return PackedByteArray()
				for bi in size:
					out.append((val >> (8 * bi)) & 0xFF)
			i = j + 1
			continue
		var hxc := str(chars.get(ch, ""))
		if hxc == "":
			last_gba_error = "未知字符 U+%04X %s（位置 %d）" % [ch.unicode_at(0), ch, i]
			return PackedByteArray()
		out.append_array(_hex_bytes(hxc))
		i += 1
	if append_eos and (out.is_empty() or out[out.size() - 1] != 0xFF):
		out.append(0xFF)
	return out


## 把 GBA 字符字节切分为 token 列表（用于字节预览界面）。
## 每项：{offset, hex, text, kind}，kind 为 char / escape / placeholder / control / symbol / multi / eos / unknown；
## 遇到 FF 结束符会追加一条 kind=eos 的项并停止。
func tokenize_gba_text(bytes: PackedByteArray) -> Array:
	var cm: Dictionary = charmap_data()
	var out: Array = []
	if cm.is_empty():
		return out
	var decode_chars: Dictionary = cm.get("decode_chars", {})
	var syms: Dictionary = cm.get("named_symbols", {})
	var ph: Dictionary = cm.get("placeholders", {})
	var ctrl: Dictionary = cm.get("control_codes", {})
	var colors: Dictionary = cm.get("color_names", {})
	var fonts: Dictionary = cm.get("font_names", {})
	var i := 0
	var n := bytes.size()
	while i < n:
		var start := i
		var b := bytes[i]
		if b == 0xFF:
			out.append({"offset": start, "hex": "FF", "text": "", "kind": "eos"})
			break
		if b == 0xFE or b == 0xFB or b == 0xFA:
			var esc := "\\n" if b == 0xFE else ("\\p" if b == 0xFB else "\\l")
			out.append({"offset": start, "hex": _byte_hex(b), "text": esc, "kind": "escape"})
			i += 1
			continue
		if b == 0xFD and i + 1 < n:
			var pk := _byte_hex(bytes[i + 1])
			out.append({"offset": start, "hex": "FD" + pk, "text": "{" + str(ph.get(pk, "CTRL_" + pk)) + "}", "kind": "placeholder"})
			i += 2
			continue
		if b == 0xFC and i + 1 < n:
			var code := _byte_hex(bytes[i + 1])
			var info = ctrl.get(code)
			if info is Dictionary:
				var inf := info as Dictionary
				var nargs := int(inf.get("args", 0))
				var args: Array = []
				for k in nargs:
					if i + 2 + k < n:
						args.append(int(bytes[i + 2 + k]))
				var hx_parts := "FC" + code
				for k in nargs:
					if i + 2 + k < n:
						hx_parts += _byte_hex(bytes[i + 2 + k])
				out.append({"offset": start, "hex": hx_parts, "text": _format_gba_ctrl(str(inf.get("name", "")), args, colors, fonts), "kind": "control"})
				i += 2 + nargs
			else:
				out.append({"offset": start, "hex": "FC" + code, "text": "{CTRL_" + code + "}", "kind": "control"})
				i += 2
			continue
		if b == 0xF9 and i + 1 < n:
			var nm9 := str(syms.get("F9" + _byte_hex(bytes[i + 1]), ""))
			if nm9 != "":
				out.append({"offset": start, "hex": "F9" + _byte_hex(bytes[i + 1]), "text": "{" + nm9 + "}", "kind": "symbol"})
				i += 2
				continue
		var hx := _byte_hex(b)
		var nm := str(syms.get(hx, ""))
		if nm != "":
			out.append({"offset": start, "hex": hx, "text": "{" + nm + "}", "kind": "symbol"})
			i += 1
			continue
		var matched := false
		for rec in _charmap_multi:
			var rd := rec as Dictionary
			var raw: PackedByteArray = rd.get("bytes", PackedByteArray())
			if i + raw.size() <= n and raw.size() > 0:
				var ok := true
				for k in raw.size():
					if bytes[i + k] != raw[k]:
						ok = false
						break
				if ok:
					out.append({"offset": start, "hex": gba_hex(raw), "text": "{" + str(rd.get("name", "")) + "}", "kind": "multi"})
					i += raw.size()
					matched = true
					break
		if matched:
			continue
		var chc := str(decode_chars.get(hx, ""))
		if chc != "":
			out.append({"offset": start, "hex": hx, "text": chc, "kind": "char"})
			i += 1
			continue
		out.append({"offset": start, "hex": hx, "text": "\\x" + hx, "kind": "unknown"})
		i += 1
	return out


## GBA 字符字节 → 源码文本形式（遇 FF 终止，不追加结尾 $；未知控制码输出 {CTRL_XX}）。
func decode_gba_text(bytes: PackedByteArray) -> String:
	var out := ""
	for tok in tokenize_gba_text(bytes):
		out += str((tok as Dictionary).get("text", ""))
	return out


func _format_gba_ctrl(name: String, args: Array, colors: Dictionary, fonts: Dictionary) -> String:
	if args.is_empty():
		return "{" + name + "}"
	if name == "COLOR" or name == "HIGHLIGHT" or name == "SHADOW":
		var key := _byte_hex(int(args[0]))
		var val := str(colors.get(key, ""))
		return "{%s %s}" % [name, val if val != "" else str(int(args[0]))]
	if name == "COLOR_HIGHLIGHT_SHADOW":
		var parts: Array[String] = []
		for a in args:
			var k2 := _byte_hex(int(a))
			parts.append(str(colors.get(k2, str(int(a)))))
		return "{%s %s}" % [name, " ".join(parts)]
	if name == "FONT":
		var fk := _byte_hex(int(args[0]))
		var fv := str(fonts.get(fk, ""))
		return "{" + (fv if fv != "" else "FONT " + str(int(args[0]))) + "}"
	if (name == "PLAY_BGM" or name == "PLAY_SE") and args.size() == 2:
		return "{%s %d}" % [name, int(args[0]) | (int(args[1]) << 8)]
	var nums: Array[String] = []
	for a in args:
		nums.append(str(int(a)))
	return "{%s %s}" % [name, " ".join(nums)]


static func _symbol_id(s: String) -> int:
	if _sym_ids.has(s):
		return int(_sym_ids[s])
	var h: int = (absi(s.hash()) % 65534) + 1
	var guard := 0
	while _sym_names.has(h) and str(_sym_names[h]) != s and guard < 200:
		h = (h % 65534) + 1
		guard += 1
	_sym_ids[s] = h
	_sym_names[h] = s
	return h


static func symbol_name(value: int) -> String:
	return str(_sym_names.get(value & 0xFFFF, ""))


# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

func _init() -> void:
	ensure_data()
	rng.randomize()
	reset()


func define_script(label: String, cmds: Array) -> void:
	custom_scripts[label] = cmds.duplicate(true)


func define_text(label: String, raw: String) -> void:
	custom_texts[label] = raw


func define_movement(label: String, steps: Array) -> void:
	custom_movements[label] = steps.duplicate(true)


func clear_custom() -> void:
	custom_scripts.clear()
	custom_texts.clear()
	custom_movements.clear()


func set_special_handler(name: String, handler: Callable) -> void:
	special_hooks[name] = handler


## 为任意脚本指令注册外部钩子（先于内置实现执行）：handler(vm, cmd) -> void。
func set_command_handler(op: String, handler: Callable) -> void:
	command_hooks[op] = handler


func clear_command_handler(op: String) -> void:
	command_hooks.erase(op)


## 重置全部可变状态（自定义脚本 / 钩子保留）。state 可给出初始变量、标志、背包、地图等。
## 原版没有独立的对手名存档字段：对手名由主角性别派生——男 → MAY、女 → BRENDAN
## （string_util.c::ExpandPlaceholder_RivalName；对手是异性主角）。
static func default_rival_name(gender: String) -> String:
	return "MAY" if str(gender).to_upper() != "FEMALE" else "BRENDAN"


## 按当前 player_gender 重新派生 rival_name（overworld 读档/新游戏同步主角后调用）。
func sync_rival_name() -> void:
	rival_name = default_rival_name(player_gender)


func reset(state: Dictionary = {}) -> void:
	status = "idle"
	end_reason = ""
	error_message = ""
	steps = 0
	current_label = ""
	current_cmds = []
	pc = 0
	call_stack.clear()
	comparison_result = 0
	vars.clear()
	flags.clear()
	string_vars.clear()
	bag.clear()
	pc_items.clear()
	money = 3000
	coins = 0
	party.clear()
	objects.clear()
	tile_changes.clear()
	tile_change_gen += 1
	warp_requests.clear()
	weather = ""
	wild_battle = {}
	battle_requests.clear()
	battle_cont_frames.clear()
	last_battle_outcome = 0
	player_trainer_id = 12345
	clock_hour = 10
	clock_minute = 0
	clock_second = 0
	field_effect_args.clear()
	field_effect_requests.clear()
	berry_tree_changes.clear()
	step_callback = ""
	mystery_event_status = 0
	player_pos = Vector2i.ZERO
	player_facing = DIR_S
	player_visible = true
	special_wait = ""
	player_gender = "MALE"
	player_name = "BRENDAN"
	rival_name = "MAY"
	current_map = ""
	map_data = {}
	script_args = [0, 0, 0, 0]
	last_item = ""
	last_moved_object = ""
	runtime_text = ""
	last_gba_error = ""
	pending_warp = {}
	facility_data.clear()
	aux_state.clear()
	decorations.clear()
	log.clear()
	trace.clear()
	special_calls.clear()
	stub_calls.clear()
	handled_ops.clear()
	touched_vars.clear()
	touched_flags.clear()
	input_options = []
	pending_input = {}
	history.clear()
	_bp_armed_label = ""
	_bp_skip_key = ""
	for sv in ["STR_VAR_1", "STR_VAR_2", "STR_VAR_3"]:
		string_vars[sv] = ""

	player_name = str(state.get("player_name", "BRENDAN"))
	player_gender = str(state.get("gender", state.get("player_gender", "MALE"))).to_upper()
	if player_gender != "FEMALE":
		player_gender = "MALE"
	rival_name = str(state.get("rival_name", default_rival_name(player_gender)))
	money = int(state.get("money", 3000))
	player_trainer_id = int(state.get("player_trainer_id", 12345))
	coins = int(state.get("coins", 0))
	player_pos = Vector2i(int(state.get("player_x", 0)), int(state.get("player_y", 0)))
	player_facing = int(state.get("player_facing", 1))
	if state.has("seed"):
		rng.seed = int(state["seed"])
	else:
		rng.randomize()
	weather = str(state.get("weather", ""))
	if state.has("bag") and state["bag"] is Dictionary:
		for k in (state["bag"] as Dictionary).keys():
			bag[_resolve_item_token(str(k))] = int((state["bag"] as Dictionary)[k])
	if state.has("party") and state["party"] is Array:
		for p in state["party"]:
			if p is Dictionary:
				party.append((p as Dictionary).duplicate(true))
	if state.has("strings") and state["strings"] is Dictionary:
		for k in (state["strings"] as Dictionary).keys():
			string_vars[str(k)] = str((state["strings"] as Dictionary)[k])
	if state.has("map"):
		_load_map_context(str(state["map"]))
	if state.has("object_overrides") and state["object_overrides"] is Dictionary:
		for ok_v in (state["object_overrides"] as Dictionary).keys():
			var ok := str(ok_v)
			if not objects.has(ok) or not (objects[ok] is Dictionary):
				continue
			var ovd = (state["object_overrides"] as Dictionary)[ok_v]
			if not (ovd is Dictionary):
				continue
			var oo := objects[ok] as Dictionary
			for of in ["x", "y", "perm_x", "perm_y", "facing", "movement_type", "visible"]:
				if (ovd as Dictionary).has(of):
					oo[of] = (ovd as Dictionary)[of]
	if state.has("npcs") and state["npcs"] is Array:
		for n_v in (state["npcs"] as Array):
			if not (n_v is Dictionary):
				continue
			var nd := n_v as Dictionary
			var nkeys: Array[String] = [str(int(nd.get("index", 0)) + 1)]
			var nlid := str(nd.get("local_id", ""))
			if nlid != "":
				nkeys.push_front(nlid)
			for nk in nkeys:
				if objects.has(nk) and objects[nk] is Dictionary:
					var no := objects[nk] as Dictionary
					no["x"] = int(nd.get("x", 0))
					no["y"] = int(nd.get("y", 0))
					no["visible"] = bool(nd.get("visible", true))
					if nd.has("facing"):
						no["facing"] = int(nd["facing"])
					if nd.has("movement_type"):
						no["movement_type"] = str(nd["movement_type"])
					break
	if state.has("vars") and state["vars"] is Dictionary:
		for k in (state["vars"] as Dictionary).keys():
			vars[_var_key(str(k))] = int((state["vars"] as Dictionary)[k]) & 0xFFFF
	if state.has("flags"):
		if state["flags"] is Array:
			for f in state["flags"]:
				flags[str(f)] = true
		elif state["flags"] is Dictionary:
			for k in (state["flags"] as Dictionary).keys():
				if bool((state["flags"] as Dictionary)[k]):
					flags[str(k)] = true
	touched_vars.clear()
	touched_flags.clear()


func _load_map_context(map_name: String) -> void:
	current_map = map_name
	if _map_cache.has(map_name):
		map_data = _map_cache[map_name] as Dictionary
	else:
		var entry: Dictionary = (_data.get("maps", {}) as Dictionary).get(map_name, {})
		var path := "res://data/"
		if entry.is_empty():
			path += "maps/" + map_name + ".json"
		else:
			path += str(entry.get("file", "maps/" + map_name + ".json"))
		map_data = _read_json(path)
		_map_cache[map_name] = map_data
	objects.clear()
	var objs: Array = map_data.get("object_events", []) if map_data.get("object_events", []) is Array else []
	for i in objs.size():
		if objs[i] is Dictionary:
			var o := objs[i] as Dictionary
			var rec := {
				"x": int(o.get("x", 0)), "y": int(o.get("y", 0)), "visible": true, "name": str(o.get("local_id", "")),
				"flag": str(o.get("flag", "0")),
			}
			objects[str(i + 1)] = rec
			if str(o.get("local_id", "")) != "":
				objects[str(o.get("local_id", ""))] = rec


## 开始运行一个脚本标签。可附带初始状态（同 reset）。
func start(label: String, state: Dictionary = {}) -> void:
	reset(state)
	_emit_log({"kind": "start", "text": label, "label": label})
	_goto_label(label)
	if status == "error":
		return
	status = "running"


## 直接以内联指令序列开始（测试 / 调试）。
func start_commands(cmds: Array, state: Dictionary = {}) -> void:
	reset(state)
	_emit_log({"kind": "start", "text": "#inline", "label": "#inline"})
	current_label = "#inline"
	current_cmds = cmds
	pc = 0
	status = "running"


# ---------------------------------------------------------------------------
# 执行主循环
# ---------------------------------------------------------------------------

## 连续执行直到结束 / 等待输入 / 出错 / 命中断点；max_steps 为本次调用的步数上限（防死循环）。
## 处于 paused 状态时调用会从暂停处继续（按「继续」）。
func run(max_steps: int = DEFAULT_RUN_STEPS) -> String:
	if status == "paused":
		status = "running"
	if status != "running":
		return status
	var executed := 0
	while status == "running":
		if pc < 0 or pc >= current_cmds.size():
			_fallthrough_or_finish()
			if status != "running":
				break
		if executed >= max_steps:
			_error("step_limit", "脚本在 %d 步内未结束（可能存在无限循环）" % max_steps)
			break
		var bp := _hit_breakpoint()
		if bp != "":
			_pause_breakpoint(bp)
			break
		_step_once()
		executed += 1
	return status


## 单步：执行一条指令后停在 paused（若该指令触发等待选择 / 结束 / 出错则保持对应状态）。
func step_one() -> String:
	if status != "paused" and status != "running":
		return status
	status = "running"
	if pc < 0 or pc >= current_cmds.size():
		if record_history:
			_push_history()
		_fallthrough_or_finish()
	else:
		_step_once()
	if status == "running":
		status = "paused"
		end_reason = "step"
	return status


## 步过：当前指令进入子脚本（call / callstd 等）时，连续单步直到调用栈回到原深度。
func step_over() -> String:
	if status != "paused" and status != "running":
		return status
	var depth := call_stack.size()
	step_one()
	var guard := 0
	while status == "paused" and call_stack.size() > depth and guard < 10000:
		step_one()
		guard += 1
	return status


## 设置 / 清除断点。pc < 0 表示标签入口断点（在该标签的第一条指令前停下）。
func set_breakpoint(label: String, pc: int = -1, enabled: bool = true) -> void:
	if label == "":
		return
	var key := label if pc < 0 else "%s:%d" % [label, pc]
	if enabled:
		breakpoints[key] = true
	else:
		breakpoints.erase(key)


func clear_breakpoints() -> void:
	breakpoints.clear()


func _hit_breakpoint() -> String:
	if breakpoints.is_empty():
		return ""
	var key := "%s:%d" % [current_label, pc]
	if breakpoints.has(key) and _bp_skip_key != key:
		return key
	if breakpoints.has(current_label) and _bp_armed_label != current_label:
		return current_label
	return ""


func _pause_breakpoint(key: String) -> void:
	status = "paused"
	end_reason = "breakpoint"
	_bp_skip_key = key
	_bp_armed_label = current_label
	_emit_log({"kind": "breakpoint", "label": current_label, "pc": pc, "text": key, "step": steps})


func _push_history() -> void:
	history.append(snapshot())
	if history.size() > history_limit:
		history.pop_front()


## 完整运行状态快照（可交给 restore 恢复）。
func snapshot() -> Dictionary:
	return {
		"status": status, "end_reason": end_reason, "error_message": error_message,
		"steps": steps, "current_label": current_label, "current_cmds": current_cmds,
		"pc": pc, "call_stack": call_stack.duplicate(true), "comparison_result": comparison_result,
		"vars": vars.duplicate(true), "flags": flags.duplicate(true), "string_vars": string_vars.duplicate(true),
		"bag": bag.duplicate(true), "pc_items": pc_items.duplicate(true), "money": money, "coins": coins,
		"party": party.duplicate(true), "objects": objects.duplicate(true),
		"tile_changes": tile_changes.duplicate(true), "warp_requests": warp_requests.duplicate(true),
		"weather": weather, "wild_battle": wild_battle.duplicate(true),
		"player_pos": player_pos, "player_facing": player_facing, "player_visible": player_visible, "player_gender": player_gender,
		"player_name": player_name, "rival_name": rival_name, "current_map": current_map, "map_data": map_data,
		"script_args": script_args.duplicate(true), "last_item": last_item,
		"last_moved_object": last_moved_object, "runtime_text": runtime_text, "last_gba_error": last_gba_error,
		"pending_warp": pending_warp.duplicate(true), "facility_data": facility_data.duplicate(true),
		"aux_state": aux_state.duplicate(true), "map_layout_index": map_layout_index, "decorations": decorations.duplicate(true),
		"log": log.duplicate(true), "trace": trace.duplicate(true),
		"special_calls": special_calls.duplicate(true), "stub_calls": stub_calls.duplicate(true),
		"handled_ops": handled_ops.duplicate(true), "touched_vars": touched_vars.duplicate(true),
		"touched_flags": touched_flags.duplicate(true), "input_options": input_options.duplicate(true),
		"pending_input": pending_input.duplicate(true), "special_wait": special_wait, "rng_state": rng.state,
	}


func restore(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	status = str(snap.get("status", "idle"))
	end_reason = str(snap.get("end_reason", ""))
	error_message = str(snap.get("error_message", ""))
	steps = int(snap.get("steps", 0))
	current_label = str(snap.get("current_label", ""))
	var cmds = snap.get("current_cmds", [])
	current_cmds = cmds as Array if cmds is Array else []
	pc = int(snap.get("pc", 0))
	var cs = snap.get("call_stack", [])
	call_stack = (cs as Array).duplicate(true) if cs is Array else []
	comparison_result = int(snap.get("comparison_result", 0))
	vars = _dup_dict(snap.get("vars", {}))
	flags = _dup_dict(snap.get("flags", {}))
	string_vars = _dup_dict(snap.get("string_vars", {}))
	bag = _dup_dict(snap.get("bag", {}))
	pc_items = _dup_dict(snap.get("pc_items", {}))
	money = int(snap.get("money", 0))
	coins = int(snap.get("coins", 0))
	party = _dup_array(snap.get("party", []))
	objects = _dup_dict(snap.get("objects", {}))
	tile_changes = _dup_array(snap.get("tile_changes", []))
	warp_requests = _dup_array(snap.get("warp_requests", []))
	weather = str(snap.get("weather", ""))
	wild_battle = _dup_dict(snap.get("wild_battle", {}))
	player_pos = snap.get("player_pos", Vector2i.ZERO) as Vector2i
	player_facing = int(snap.get("player_facing", 1))
	player_visible = bool(snap.get("player_visible", true))
	player_gender = str(snap.get("player_gender", "MALE")).to_upper()
	if player_gender != "FEMALE":
		player_gender = "MALE"
	player_name = str(snap.get("player_name", "BRENDAN"))
	rival_name = str(snap.get("rival_name", default_rival_name(player_gender)))
	current_map = str(snap.get("current_map", ""))
	var md = snap.get("map_data", {})
	map_data = md as Dictionary if md is Dictionary else {}
	script_args = _dup_array(snap.get("script_args", [0, 0, 0, 0]))
	last_item = str(snap.get("last_item", ""))
	last_moved_object = str(snap.get("last_moved_object", ""))
	runtime_text = str(snap.get("runtime_text", ""))
	last_gba_error = str(snap.get("last_gba_error", ""))
	pending_warp = _dup_dict(snap.get("pending_warp", {}))
	facility_data = _dup_dict(snap.get("facility_data", {}))
	aux_state = _dup_dict(snap.get("aux_state", {}))
	map_layout_index = str(snap.get("map_layout_index", ""))
	decorations = _dup_dict(snap.get("decorations", {}))
	log = _dup_array(snap.get("log", []))
	trace = _dup_array(snap.get("trace", []))
	special_calls = _dup_array(snap.get("special_calls", []))
	stub_calls = _dup_array(snap.get("stub_calls", []))
	handled_ops = _dup_dict(snap.get("handled_ops", {}))
	touched_vars = _dup_dict(snap.get("touched_vars", {}))
	touched_flags = _dup_dict(snap.get("touched_flags", {}))
	input_options = _dup_array(snap.get("input_options", []))
	pending_input = _dup_dict(snap.get("pending_input", {}))
	special_wait = str(snap.get("special_wait", ""))
	if snap.has("rng_state"):
		rng.state = int(snap["rng_state"])
	_bp_armed_label = ""
	_bp_skip_key = ""


func _dup_dict(v: Variant) -> Dictionary:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return {}


func _dup_array(v: Variant) -> Array:
	if v is Array:
		return (v as Array).duplicate(true)
	return []


## 回退 steps_back 步（依赖 record_history 自动快照，或调用方自行压栈）。
func rewind(steps_back: int = 1) -> bool:
	var done := false
	for i in maxi(steps_back, 0):
		if history.is_empty():
			break
		var snap: Dictionary = history.pop_back() as Dictionary
		restore(snap)
		done = true
	if done and status == "running":
		status = "paused"
		end_reason = "rewind"
	return done


## 回答当前的 yesnobox / msgbox YESNO / multichoice 选择。index 从 0 开始（YESNO: 0=YES, 1=NO）。
func choose(index: int) -> bool:
	if status != "waiting_input":
		return false
	var opts: Array = pending_input.get("options", [])
	if index < 0 or index >= opts.size():
		return false
	if record_history:
		_push_history()
	var opt: Dictionary = opts[index] as Dictionary
	var var_name := str(pending_input.get("var", "VAR_RESULT"))
	var val := int(opt.get("value", index)) & 0xFFFF
	_emit_log({
		"kind": "choose", "text": str(opt.get("text", "")), "index": index, "value": val, "var": var_name, "step": steps,
	})
	set_var(var_name, val)
	pending_input = {}
	input_options = []
	status = "running"
	return true


## choose + run 的便捷封装。
func answer(index: int, max_steps: int = DEFAULT_RUN_STEPS) -> String:
	if not choose(index):
		return status
	return run(max_steps)


## 汇编级顺序落入：脚本块末尾没有 end / return / goto 时，继续执行同一源文件中的下一个标签。
func _fallthrough_or_finish() -> void:
	if current_label != "#inline" and not (_data["data_only"] as Dictionary).has(current_label):
		var nxt := str((_data["next_label"] as Dictionary).get(current_label, ""))
		if nxt != "" and _has_script(nxt):
			current_label = nxt
			current_cmds = _get_cmds(nxt)
			pc = 0
			_bp_armed_label = ""
			return
	_finish("end_of_script")


func _step_once() -> void:
	if record_history:
		_push_history()
	if pc < 0 or pc >= current_cmds.size():
		_fallthrough_or_finish()
		return
	var c: Array = current_cmds[pc] as Array
	pc += 1
	steps += 1
	var op := ""
	if c.size() > 0:
		op = str(c[0])
	trace.append({
		"step": steps, "label": current_label, "pc": pc - 1, "op": op, "args": c.slice(1) if c.size() > 1 else [],
	})
	_exec(c, op)
	_bp_skip_key = ""


func _finish(reason: String) -> void:
	if reason == "end" and not battle_cont_frames.is_empty():
		var bf := battle_cont_frames.pop_back() as Dictionary
		current_label = str(bf.get("label", ""))
		current_cmds = bf.get("cmds", []) as Array
		pc = int(bf.get("pc", 0))
		status = "running"
		return
	status = "finished"
	end_reason = reason
	pending_input = {}
	input_options = []
	_emit_log({"kind": "end", "reason": reason, "steps": steps})


func _error(code: String, message: String) -> void:
	status = "error"
	end_reason = code
	error_message = message
	pending_input = {}
	input_options = []
	_emit_log({"kind": "error", "code": code, "text": message, "step": steps})


func _emit_log(entry: Dictionary) -> void:
	if not entry.has("step"):
		entry["step"] = steps
	log.append(entry)


func _arg(c: Array, index: int, default_value: String = "") -> String:
	# 跳过 loadword/copyvar 的具名可选参数（如 warn=FALSE）不算位置参数：
	# 这里直接按位置取，遇到 key=value 形式（参数本身）由调用方处理。
	if index < c.size():
		return str(c[index])
	return default_value


func _positional_args(c: Array) -> Array:
	var out: Array = []
	for i in range(1, c.size()):
		var a := str(c[i])
		if a.contains("=") and not a.contains(" ") and not a.begins_with("\""):
			continue
		out.append(a)
	return out


# ---------------------------------------------------------------------------
# 脚本跳转与调用栈
# ---------------------------------------------------------------------------

func _has_script(label: String) -> bool:
	return custom_scripts.has(label) or (_data["scripts"] as Dictionary).has(label)


func _get_cmds(label: String) -> Array:
	if custom_scripts.has(label):
		return custom_scripts[label] as Array
	var rec = (_data["scripts"] as Dictionary).get(label)
	if rec is Dictionary:
		var cmds = (rec as Dictionary).get("cmds", [])
		if cmds is Array:
			return cmds as Array
	return []


func _goto_label(label: String) -> void:
	if label == "":
		_error("missing_label", "跳转目标为空")
		return
	if not _has_script(label):
		_error("missing_label", "找不到脚本标签: " + label)
		return
	current_label = label
	current_cmds = _get_cmds(label)
	pc = 0
	_bp_armed_label = ""


func _do_call(label: String) -> void:
	if not _has_script(label):
		_error("missing_label", "找不到脚本标签: " + label)
		return
	if call_stack.size() >= CALL_DEPTH_LIMIT:
		_error("call_depth", "调用栈超过 %d 层" % CALL_DEPTH_LIMIT)
		return
	call_stack.append({"label": current_label, "cmds": current_cmds, "pc": pc})
	_goto_label(label)


func _do_return() -> void:
	if call_stack.is_empty():
		_finish("return")
		return
	var frame: Dictionary = call_stack.pop_back() as Dictionary
	current_label = str(frame["label"])
	current_cmds = frame["cmds"] as Array
	pc = int(frame["pc"])
	_bp_armed_label = ""


# ---------------------------------------------------------------------------
# 变量 / 标志 / 表达式
# ---------------------------------------------------------------------------

func _var_key(tok: String) -> String:
	var t := tok.strip_edges()
	if VAR_ALIASES.has(t):
		return str(VAR_ALIASES[t])
	if t.begins_with("VAR_"):
		return t
	return "VAR_" + t


func _is_var_ref(tok: String) -> bool:
	var t := tok.strip_edges()
	return t.begins_with("VAR_") or VAR_ALIASES.has(t)


func get_var(tok: String) -> int:
	return int(vars.get(_var_key(tok), 0)) & 0xFFFF


func set_var(tok: String, value: int, track: bool = true) -> void:
	var key := _var_key(tok)
	var v := value & 0xFFFF
	vars[key] = v
	if track:
		touched_vars[key] = v


func _value(tok: String) -> int:
	if _is_var_ref(tok):
		return get_var(tok)
	return _eval(tok)


func set_flag(tok: String, value: bool = true, track: bool = true) -> void:
	var key := tok.strip_edges()
	if value:
		flags[key] = true
	else:
		flags.erase(key)
	if track:
		touched_flags[key] = value


func has_flag(tok: String) -> bool:
	return bool(flags.get(tok.strip_edges(), false))


func _trainer_flag_key(trainer: String) -> String:
	return "TRAINER_FLAG:" + trainer.strip_edges()


func _trainer_id(tok: String) -> String:
	var t := tok.strip_edges()
	if t.begins_with("TRAINER_"):
		return t.substr(8)
	return t


func _trainer_record(tok: String) -> Dictionary:
	var rec = (_data["trainers"] as Dictionary).get(_trainer_id(tok))
	return rec as Dictionary if rec is Dictionary else {}


func _trainer_display(tok: String) -> String:
	var rec := _trainer_record(tok)
	var nm := str(rec.get("name", ""))
	if nm != "":
		return nm
	return _trainer_id(tok).capitalize()


func _do_compare(a: String, b: String) -> void:
	var va := 0
	var vb := 0
	if _is_var_ref(a):
		va = get_var(a)
	else:
		va = _eval(a)
	if _is_var_ref(b):
		vb = get_var(b)
	else:
		vb = _eval(b)
	if va < vb:
		comparison_result = CMP_LESS
	elif va > vb:
		comparison_result = CMP_GREATER
	else:
		comparison_result = CMP_EQUAL


func _cond_code(tok: String) -> int:
	var t := tok.strip_edges()
	match t:
		"TRUE", "EQUAL": return 1
		"FALSE", "LESS_THAN": return 0
		"GREATER_THAN": return 2
		"LESS_THAN_OR_EQUAL": return 3
		"GREATER_THAN_OR_EQUAL": return 4
		"NOT_EQUAL": return 5
	if CONST_VALUES.has(t):
		return int(CONST_VALUES[t])
	return _eval(t) % 6


func _cond_holds(condition_code: int) -> bool:
	if not COND_TABLE.has(condition_code):
		return false
	var row: Array = COND_TABLE[condition_code] as Array
	return bool(row[comparison_result])


func _cmp_suffix_code(suffix: String) -> int:
	match suffix:
		"eq": return 1
		"ne": return 5
		"lt": return 0
		"le": return 3
		"gt": return 2
		"ge": return 4
	return 0


# ---- 表达式求值（递归下降，支持 16 位整数算术与常量符号） ----

func _eval(expr: String) -> int:
	var s := expr.strip_edges()
	if s == "":
		return 0
	if _eval_cache.has(s):
		return int(_eval_cache[s])
	_ep_src = s
	_ep_pos = 0
	var v := _ep_bit_or()
	var r := v & 0xFFFF
	_eval_cache[s] = r
	return r


func _ep_peek(ch: String) -> bool:
	return _ep_pos < _ep_src.length() and _ep_src[_ep_pos] == ch


func _ep_skip() -> void:
	while _ep_pos < _ep_src.length() and (_ep_src[_ep_pos] == " " or _ep_src[_ep_pos] == "\t"):
		_ep_pos += 1


func _ep_bit_or() -> int:
	var v := _ep_bit_xor()
	while true:
		_ep_skip()
		if _ep_peek("|"):
			_ep_pos += 1
			v = v | _ep_bit_xor()
		else:
			break
	return v


func _ep_bit_xor() -> int:
	var v := _ep_bit_and()
	while true:
		_ep_skip()
		if _ep_peek("^"):
			_ep_pos += 1
			v = v ^ _ep_bit_and()
		else:
			break
	return v


func _ep_bit_and() -> int:
	var v := _ep_shift()
	while true:
		_ep_skip()
		if _ep_peek("&") and not _ep_peek("&&"):
			_ep_pos += 1
			v = v & _ep_shift()
		else:
			break
	return v


func _ep_shift() -> int:
	var v := _ep_add()
	while true:
		_ep_skip()
		if _ep_src.substr(_ep_pos, 2) == "<<":
			_ep_pos += 2
			v = v << _ep_add()
		elif _ep_src.substr(_ep_pos, 2) == ">>":
			_ep_pos += 2
			v = v >> _ep_add()
		else:
			break
	return v


func _ep_add() -> int:
	var v := _ep_mul()
	while true:
		_ep_skip()
		if _ep_peek("+"):
			_ep_pos += 1
			v = v + _ep_mul()
		elif _ep_peek("-"):
			_ep_pos += 1
			v = v - _ep_mul()
		else:
			break
	return v


func _ep_mul() -> int:
	var v := _ep_unary()
	while true:
		_ep_skip()
		if _ep_peek("*"):
			_ep_pos += 1
			v = v * _ep_unary()
		elif _ep_peek("/"):
			_ep_pos += 1
			var d := _ep_unary()
			v = 0 if d == 0 else int(v / d)
		elif _ep_peek("%"):
			_ep_pos += 1
			var m := _ep_unary()
			v = 0 if m == 0 else v % m
		else:
			break
	return v


func _ep_unary() -> int:
	_ep_skip()
	if _ep_peek("-"):
		_ep_pos += 1
		return -_ep_unary()
	if _ep_peek("+"):
		_ep_pos += 1
		return _ep_unary()
	if _ep_peek("~"):
		_ep_pos += 1
		return ~_ep_unary()
	if _ep_peek("!"):
		_ep_pos += 1
		return 0 if _ep_unary() != 0 else 1
	return _ep_atom()


func _ep_atom() -> int:
	_ep_skip()
	if _ep_pos >= _ep_src.length():
		return 0
	var c := _ep_src[_ep_pos]
	if c == "(":
		_ep_pos += 1
		var v := _ep_bit_or()
		_ep_skip()
		if _ep_peek(")"):
			_ep_pos += 1
		return v
	if c == "\"":
		# 字符串字面量不参与数值运算
		_ep_pos += 1
		while _ep_pos < _ep_src.length() and _ep_src[_ep_pos] != "\"":
			_ep_pos += 1
		_ep_pos += 1
		return 0
	if c == "-" or c == "+" or (c >= "0" and c <= "9"):
		var start := _ep_pos
		if _ep_src.substr(_ep_pos, 2).to_lower() == "0x":
			_ep_pos += 2
			while _ep_pos < _ep_src.length() and _is_hex(_ep_src[_ep_pos]):
				_ep_pos += 1
			var hexs := _ep_src.substr(start + 2, _ep_pos - start - 2)
			if hexs == "":
				return 0
			return hexs.hex_to_int()
		while _ep_pos < _ep_src.length() and _ep_src[_ep_pos] >= "0" and _ep_src[_ep_pos] <= "9":
			_ep_pos += 1
		if _ep_pos == start:
			_ep_pos += 1
			return 0
		return _ep_src.substr(start, _ep_pos - start).to_int()
	if (c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or c == "_":
		var start := _ep_pos
		while _ep_pos < _ep_src.length():
			var ch := _ep_src[_ep_pos]
			if (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
				_ep_pos += 1
			else:
				break
		var ident := _ep_src.substr(start, _ep_pos - start)
		_ep_skip()
		if _ep_peek("("):
			_ep_pos += 1
			var arg := _ep_bit_or()
			_ep_skip()
			if _ep_peek(")"):
				_ep_pos += 1
			return _eval_func(ident, arg)
		return _const_value(ident)
	_ep_pos += 1
	return 0


func _is_hex(ch: String) -> bool:
	return (ch >= "0" and ch <= "9") or (ch >= "a" and ch <= "f") or (ch >= "A" and ch <= "F")


func _eval_func(name: String, arg: int) -> int:
	match name:
		"ITEM_TO_BERRY":
			return arg
		"MAP_NUM", "MAP_GROUP":
			return _symbol_id(name + "(#" + str(arg) + ")")
	return _symbol_id(name + "(#" + str(arg) + ")")


func _const_value(ident: String) -> int:
	if CONST_VALUES.has(ident):
		return int(CONST_VALUES[ident]) & 0xFFFF
	if ident.begins_with("OBJ_EVENT_GFX_"):
		if not _gfx_consts_ready:
			_gfx_consts_ready = true
			var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/overworld/gfx_ids.json"))
			if raw is Dictionary:
				for k in (raw as Dictionary).keys():
					_gfx_consts["OBJ_EVENT_GFX_" + str(k)] = int((raw as Dictionary)[k])
		if _gfx_consts.has(ident):
			return int(_gfx_consts[ident]) & 0xFFFF
	return _symbol_id(ident)


# ---------------------------------------------------------------------------
# 文本 / 字符串变量
# ---------------------------------------------------------------------------

func _raw_text(label: String) -> String:
	if label == "":
		return ""
	if label == "gStringVar4":
		return runtime_text
	if label == "gStringVar1":
		return str(string_vars.get("STR_VAR_1", ""))
	if label == "gStringVar2":
		return str(string_vars.get("STR_VAR_2", ""))
	if label == "gStringVar3":
		return str(string_vars.get("STR_VAR_3", ""))
	if custom_texts.has(label):
		return str(custom_texts[label])
	var rec = (_data["texts"] as Dictionary).get(label)
	if rec is Dictionary:
		return str((rec as Dictionary).get("text", ""))
	return ""


func _resolve_text_arg(arg: String) -> String:
	var a := arg.strip_edges()
	if a == "NULL" or a == "":
		var reg = script_args[0]
		if typeof(reg) == TYPE_STRING:
			return str(reg)
		return ""
	return a


func _format_text(raw: String) -> String:
	var s := raw
	if s.ends_with("$"):
		s = s.substr(0, s.length() - 1)
	s = s.replace("\\p", "\n\n").replace("\\n", "\n").replace("\\l", "")
	s = s.replace("\\e", "…")
	s = s.replace("{PLAYER}", player_name)
	# 原版 ExpandPlaceholder_RivalName：男主→对手 MAY，女主→对手 BRENDAN（对手固定为另一性别）
	s = s.replace("{RIVAL}", default_rival_name(player_gender))
	s = s.replace("{STR_VAR_1}", str(string_vars.get("STR_VAR_1", "")))
	s = s.replace("{STR_VAR_2}", str(string_vars.get("STR_VAR_2", "")))
	s = s.replace("{STR_VAR_3}", str(string_vars.get("STR_VAR_3", "")))
	s = s.replace("{POKEBLOCK}", "POKéBLOCK")
	s = s.replace("{KUN}", "")
	s = s.replace("{UP_ARROW}", "▲").replace("{DOWN_ARROW}", "▼")
	s = s.replace("{LEFT_ARROW}", "◀").replace("{RIGHT_ARROW}", "▶")
	s = s.replace("{PLUS}", "+").replace("{POKE}", "POKé")
	if _control_re == null:
		_control_re = RegEx.new()
		_control_re.compile("\\{[^}]*\\}")
	s = _control_re.sub(s, "", true)
	return s


func _msgbox_style(mtype: String) -> String:
	match mtype:
		"MSGBOX_SIGN": return "sign"
		"MSGBOX_NPC": return "npc"
		"MSGBOX_YESNO": return "yesno"
		"MSGBOX_AUTOCLOSE": return "auto"
		"MSGBOX_GETPOINTS": return "points"
		"MSGBOX_POKENAV": return "pokenav"
	return "dialog"


func _emit_say(label: String, style: String = "dialog") -> void:
	var raw := _raw_text(label)
	var text := _format_text(raw)
	var entry := {"kind": "say", "text": text, "label": label, "style": style}
	var gba := encode_gba_text(raw, true)
	if gba.size() > 0 and last_gba_error == "":
		entry["gba"] = gba_hex(gba)
	_emit_log(entry)


## 以运行时文本（非文本表标签）发出对话日志，并附带 GBA 编码字节。
func _emit_say_raw(raw: String, style: String = "dialog") -> void:
	var entry := {"kind": "say", "text": _format_text(raw), "style": style}
	var gba := encode_gba_text(raw, true)
	if gba.size() > 0 and last_gba_error == "":
		entry["gba"] = gba_hex(gba)
	_emit_log(entry)


func _request_input(kind: String, options: Array, var_name: String = "VAR_RESULT", prompt: String = "") -> void:
	var opts: Array = []
	for o in options:
		if o is Dictionary:
			opts.append((o as Dictionary).duplicate())
	input_options = opts
	pending_input = {"kind": kind, "options": opts, "var": var_name, "prompt": prompt}
	status = "waiting_input"


func _buffer_string(strvar: String, text: String) -> void:
	string_vars[strvar.strip_edges()] = text


func _item_display(tok: String) -> String:
	var key := _resolve_item_token(tok)
	var short := key
	if short.begins_with("ITEM_"):
		short = short.substr(5)
	var items: Dictionary = (_data["names"] as Dictionary).get("items", {})
	if items.has(short):
		var rec = items[short]
		if rec is Dictionary and str((rec as Dictionary).get("name", "")) != "":
			return str((rec as Dictionary).get("name", ""))
	if key.begins_with("ITEM_#"):
		return key
	return short.replace("_", " ")


func _species_display(tok: String) -> String:
	var t := tok.strip_edges()
	if t.begins_with("SPECIES_"):
		t = t.substr(8)
	var species: Dictionary = (_data["names"] as Dictionary).get("species", {})
	if species.has(t):
		var rec = species[t]
		if rec is Dictionary and str((rec as Dictionary).get("name", "")) != "":
			return str((rec as Dictionary).get("name", ""))
	return t.replace("_", " ")


func _resolve_item_token(tok: String) -> String:
	var t := tok.strip_edges()
	if _is_var_ref(t):
		var v := get_var(t)
		var sym := symbol_name(v)
		if sym.begins_with("ITEM_"):
			return sym
		# 尝试按数值 ID 映射
		var items: Dictionary = (_data["names"] as Dictionary).get("items", {})
		for k in items.keys():
			var rec = items[k]
			if rec is Dictionary and int((rec as Dictionary).get("id", -1)) == v:
				return "ITEM_" + str(k)
		return "ITEM_#" + str(v)
	if t.begins_with("ITEM_"):
		return t
	if t == "" or t == "0" or t.to_upper() == "ITEM_NONE":
		return "ITEM_NONE"
	if t.substr(0, 2).to_lower() == "0x" or (t[0] >= "0" and t[0] <= "9"):
		var val := _eval(t)
		var items2: Dictionary = (_data["names"] as Dictionary).get("items", {})
		for k in items2.keys():
			var rec2 = items2[k]
			if rec2 is Dictionary and int((rec2 as Dictionary).get("id", -1)) == val:
				return "ITEM_" + str(k)
		return "ITEM_#" + str(val)
	return "ITEM_" + t


func _resolve_species_token(tok: String) -> String:
	var t := tok.strip_edges()
	if _is_var_ref(t):
		var sym := symbol_name(get_var(t))
		if sym.begins_with("SPECIES_"):
			return sym
		return sym
	if t.begins_with("SPECIES_"):
		return t
	return "SPECIES_" + t


func _has_berry() -> bool:
	for k in bag.keys():
		if str(k).contains("BERRY") and int(bag[k]) > 0:
			return true
	return false


# ---------------------------------------------------------------------------
# 指令分发
# ---------------------------------------------------------------------------

func _exec(c: Array, op: String) -> void:
	# 比较分支宏族：goto_if_* / call_if_*
	if op.begins_with("goto_if_") or op.begins_with("call_if_"):
		var is_call := op.begins_with("call_if_")
		var suffix := op.substr(8)
		if suffix in ["eq", "ne", "lt", "le", "gt", "ge"]:
			handled_ops[op] = true
			_exec_compare_branch(is_call, _cmp_suffix_code(suffix), c)
			return

	match op:
		# ---- 控制流 ----
		"end":
			handled_ops[op] = true
			_finish("end")
		"return":
			handled_ops[op] = true
			_do_return()
		"nop", "nop1":
			handled_ops[op] = true
		"goto":
			handled_ops[op] = true
			_goto_label(_arg(c, 1))
		"call":
			handled_ops[op] = true
			_do_call(_arg(c, 1))
		"goto_if", "call_if":
			handled_ops[op] = true
			var cond := _cond_code(_arg(c, 1, "FALSE"))
			if _cond_holds(cond):
				if op == "goto_if":
					_goto_label(_arg(c, 2))
				else:
					_do_call(_arg(c, 2))
		"goto_if_set", "goto_if_unset", "call_if_set", "call_if_unset":
			handled_ops[op] = true
			var fl := has_flag(_arg(c, 1))
			var want_set := op.ends_with("_set") and not op.ends_with("_unset")
			if fl == want_set:
				if op.begins_with("goto"):
					_goto_label(_arg(c, 2))
				else:
					_do_call(_arg(c, 2))
		"goto_if_defeated", "goto_if_not_defeated", "call_if_defeated", "call_if_not_defeated":
			handled_ops[op] = true
			var defeated := has_flag(_trainer_flag_key(_arg(c, 1)))
			var want_def := op.contains("_not_defeated") == false
			if defeated == want_def:
				if op.begins_with("goto"):
					_goto_label(_arg(c, 2))
				else:
					_do_call(_arg(c, 2))
		"compare":
			handled_ops[op] = true
			_do_compare(_arg(c, 1), _arg(c, 2))
		"trycompare":
			handled_ops[op] = true
			var jop := _arg(c, 1, "goto_if")
			var jcond := _cond_code(_arg(c, 2, "EQUAL"))
			var jargs := _positional_args(c)
			if jargs.size() >= 5:
				_do_compare(jargs[2], jargs[3])
				if _cond_holds(jcond):
					if jop == "call_if":
						_do_call(jargs[4])
					else:
						_goto_label(jargs[4])
		"switch":
			handled_ops[op] = true
			set_var("VAR_0x8000", get_var(_arg(c, 1)))
		"case":
			handled_ops[op] = true
			_do_compare("VAR_0x8000", _arg(c, 1))
			if _cond_holds(1):
				_goto_label(_arg(c, 2))

		# ---- 变量 / 标志 ----
		"setvar":
			handled_ops[op] = true
			set_var(_arg(c, 1), _eval(_arg(c, 2)))
		"addvar":
			handled_ops[op] = true
			var av := _arg(c, 1)
			set_var(av, get_var(av) + _eval(_arg(c, 2)))
		"subvar":
			handled_ops[op] = true
			var sv := _arg(c, 1)
			set_var(sv, get_var(sv) - _eval(_arg(c, 2)))
		"copyvar":
			handled_ops[op] = true
			var src := _arg(c, 2)
			if _is_var_ref(src):
				set_var(_arg(c, 1), get_var(src))
			else:
				set_var(_arg(c, 1), _eval(src))
		"setorcopyvar":
			handled_ops[op] = true
			var src2 := _arg(c, 2)
			if _is_var_ref(src2):
				set_var(_arg(c, 1), get_var(src2))
			else:
				set_var(_arg(c, 1), _eval(src2))
		"loadword", "loadbyte":
			handled_ops[op] = true
			var slot := int(_eval(_arg(c, 1, "0")))
			if slot >= 0 and slot < script_args.size():
				script_args[slot] = _arg(c, 2)
		"setflag":
			handled_ops[op] = true
			set_flag(_arg(c, 1), true)
		"clearflag":
			handled_ops[op] = true
			set_flag(_arg(c, 1), false)
		"checkflag":
			handled_ops[op] = true
			comparison_result = CMP_EQUAL if has_flag(_arg(c, 1)) else CMP_LESS
		"settrainerflag":
			handled_ops[op] = true
			set_flag(_trainer_flag_key(_arg(c, 1)), true)
		"cleartrainerflag":
			handled_ops[op] = true
			set_flag(_trainer_flag_key(_arg(c, 1)), false)
		"checktrainerflag":
			handled_ops[op] = true
			comparison_result = CMP_EQUAL if has_flag(_trainer_flag_key(_arg(c, 1))) else CMP_LESS
		"random":
			handled_ops[op] = true
			var lim := _value(_arg(c, 1, "1"))
			set_var("VAR_RESULT", 0 if lim <= 0 else rng.randi_range(0, lim - 1))
		"getplayerxy":
			handled_ops[op] = true
			set_var("VAR_0x8004", player_pos.x)
			set_var("VAR_0x8005", player_pos.y)
		"getpartysize":
			handled_ops[op] = true
			set_var("VAR_RESULT", party.size())
		"checkplayergender":
			handled_ops[op] = true
			set_var("VAR_RESULT", 0 if player_gender == "MALE" else 1)

		# ---- 对话 / 文本 ----
		"msgbox":
			handled_ops[op] = true
			var text_label := _resolve_text_arg(_arg(c, 1))
			var mtype := _arg(c, 2, "MSGBOX_DEFAULT")
			_emit_say(text_label, _msgbox_style(mtype))
			if mtype == "MSGBOX_YESNO":
				_request_input("yesno", [{"text": "YES", "value": 1}, {"text": "NO", "value": 0}], "VAR_RESULT", text_label)
		"message", "messageautoscroll":
			handled_ops[op] = true
			_emit_say(_resolve_text_arg(_arg(c, 1)), "dialog")
		"braillemsgbox":
			handled_ops[op] = true
			_emit_say(_resolve_text_arg(_arg(c, 1)), "braille")
		"pokenavcall":
			handled_ops[op] = true
			_emit_say(_resolve_text_arg(_arg(c, 1)), "pokenav")
		"closemessage", "waitmessage", "waitbuttonpress", "waitstate":
			handled_ops[op] = true
		"yesnobox":
			handled_ops[op] = true
			_request_input("yesno", [{"text": "YES", "value": 1}, {"text": "NO", "value": 0}], "VAR_RESULT", "yesnobox")
		"multichoice", "multichoicedefault", "multichoicegrid":
			handled_ops[op] = true
			var mid := _arg(c, 3)
			var entry = (_data["multichoice"] as Dictionary).get(mid)
			var opts2: Array = []
			if entry is Dictionary:
				var txts: Array = (entry as Dictionary).get("texts", [])
				for i in txts.size():
					opts2.append({"text": _format_text(str(txts[i])), "value": i})
			else:
				opts2.append({"text": mid, "value": 0})
			_request_input("multichoice", opts2, "VAR_RESULT", mid)
		"bufferitemname", "bufferitemnameplural":
			handled_ops[op] = true
			var nm := _item_display(_arg(c, 2))
			if op.ends_with("plural"):
				var qty := _value(_arg(c, 3, "1"))
				if qty != 1 and not nm.ends_with("S"):
					nm += "s"
			_buffer_string(_arg(c, 1), nm)
		"bufferspeciesname":
			handled_ops[op] = true
			var stok := _arg(c, 2)
			var sdisp := _species_display(_resolve_species_token(stok) if _is_var_ref(stok) else stok)
			_buffer_string(_arg(c, 1), sdisp)
		"bufferleadmonspeciesname":
			handled_ops[op] = true
			var lead := "NONE"
			if party.size() > 0 and party[0] is Dictionary:
				lead = _species_display(str((party[0] as Dictionary).get("species", "NONE")))
			_buffer_string(_arg(c, 1), lead)
		"buffernumberstring":
			handled_ops[op] = true
			_buffer_string(_arg(c, 1), str(_value(_arg(c, 2, "0"))))
		"bufferstdstring":
			handled_ops[op] = true
			var std_map: Dictionary = _data["stdstrings"] as Dictionary
			_buffer_string(_arg(c, 1), str(std_map.get(_arg(c, 2), _arg(c, 2))))
		"bufferstring":
			handled_ops[op] = true
			var lab := _arg(c, 2)
			_buffer_string(_arg(c, 1), _format_text(_raw_text(lab)) if _raw_text(lab) != "" else lab)
		"buffermovename":
			handled_ops[op] = true
			_buffer_string(_arg(c, 1), _arg(c, 2).replace("MOVE_", "").capitalize())
		"bufferpartymonnick":
			handled_ops[op] = true
			var slot_idx := _value(_arg(c, 2, "0"))
			var nick := "?"
			if slot_idx >= 0 and slot_idx < party.size() and party[slot_idx] is Dictionary:
				var pm := party[slot_idx] as Dictionary
				nick = str(pm.get("nickname", _species_display(str(pm.get("species", "")))))
			_buffer_string(_arg(c, 1), nick)
		"bufferdecorationname":
			handled_ops[op] = true
			var dname := _tok_name(_arg(c, 2))
			if dname.begins_with("DECOR_"):
				dname = dname.substr(6)
			_buffer_string(_arg(c, 1), dname.capitalize())
		"bufferboxname":
			handled_ops[op] = true
			_buffer_string(_arg(c, 1), "BOX " + str(max(1, _value(_arg(c, 2, "0")) + 1)))

		# ---- 锁定 / 动作控制 ----
		"lock", "lockall", "release", "releaseall":
			handled_ops[op] = true
		"faceplayer":
			# 原版 ScrCmd_faceplayer：gSelectedObjectEvent（VAR_LAST_TALKED）面向玩家所朝的反方向
			# （旧实现当无操作，脚本里单独 faceplayer 时 NPC 不会转向玩家）
			handled_ops[op] = true
			var fp_lid := str(get_var("VAR_LAST_TALKED"))
			var fp_key := _object_key(fp_lid)
			if fp_key != "" and fp_key != "0" and objects.has(fp_key) and objects[fp_key] is Dictionary:
				var fp_dir := 0
				match player_facing:
					DIR_S: fp_dir = DIR_N
					DIR_N: fp_dir = DIR_S
					DIR_W: fp_dir = DIR_E
					DIR_E: fp_dir = DIR_W
				if fp_dir != 0:
					(objects[fp_key] as Dictionary)["facing"] = fp_dir

		# ---- 移动 / 物件 ----
		"applymovement", "applywaitmovement":
			handled_ops[op] = true
			_apply_movement(_arg(c, 1), _arg(c, 2))
		"waitmovement", "delay":
			handled_ops[op] = true
		"setobjectxy", "setobjectxyperm":
			handled_ops[op] = true
			_set_object_xy(_arg(c, 1), _value(_arg(c, 2, "0")), _value(_arg(c, 3, "0")))
		"copyobjectxytoperm":
			handled_ops[op] = true
			_copy_object_xy_to_perm(_arg(c, 1))
		"turnobject":
			handled_ops[op] = true
			var tdir := _tok_name(_arg(c, 2))
			var tfacing := 0
			if tdir.contains("NORTH") or tdir.contains("UP"):
				tfacing = DIR_N
			elif tdir.contains("SOUTH") or tdir.contains("DOWN"):
				tfacing = DIR_S
			elif tdir.contains("WEST") or tdir.contains("LEFT"):
				tfacing = DIR_W
			elif tdir.contains("EAST") or tdir.contains("RIGHT"):
				tfacing = DIR_E
			if tfacing != 0:
				var tlid := _object_key(_arg(c, 1))
				if tlid == "LOCALID_PLAYER" or tlid == "255":
					player_facing = tfacing
				else:
					if not objects.has(tlid):
						objects[tlid] = {"x": 0, "y": 0, "visible": true, "name": tlid}
					(objects[tlid] as Dictionary)["facing"] = tfacing
		"setobjectmovementtype":
			handled_ops[op] = true
			var mlid := _object_key(_arg(c, 1))
			var mtype := _tok_name(_arg(c, 2))
			var mface := 0
			if mtype.contains("FACE_UP") or mtype.ends_with("UP"):
				mface = DIR_N
			elif mtype.contains("FACE_DOWN") or mtype.ends_with("DOWN"):
				mface = DIR_S
			elif mtype.contains("FACE_LEFT") or mtype.ends_with("LEFT"):
				mface = DIR_W
			elif mtype.contains("FACE_RIGHT") or mtype.ends_with("RIGHT"):
				mface = DIR_E
			if not objects.has(mlid):
				objects[mlid] = {"x": 0, "y": 0, "visible": true, "name": mlid}
			(objects[mlid] as Dictionary)["movement_type"] = mtype
			if mface != 0:
				(objects[mlid] as Dictionary)["facing"] = mface
		"setobjectsubpriority", "resetobjectsubpriority", "createvobject", "turnvobject":
			handled_ops[op] = true
		"addobject", "removeobject", "showobjectat", "hideobjectat", "showplayer", "hideplayer":
			handled_ops[op] = true
			_set_object_visible(op, c)

		# ---- 背包 / 金钱 / 队伍 ----
		"giveitem", "finditem":
			handled_ops[op] = true
			var gkey := _resolve_item_token(_arg(c, 1))
			var gqty := _value(_arg(c, 2, "1"))
			if gqty < 1:
				gqty = 1
			var ok := _add_item(gkey, gqty)
			set_var("VAR_RESULT", 1 if ok else 0)
			if ok:
				last_item = gkey
				var verb := "获得" if op == "giveitem" else "拾取"
				_emit_log({"kind": "item", "text": "%s %s ×%d" % [verb, _item_display(gkey), gqty], "item": gkey, "qty": gqty})
		"additem":
			handled_ops[op] = true
			var akey := _resolve_item_token(_arg(c, 1))
			var aqty := _value(_arg(c, 2, "1"))
			var aok := _add_item(akey, aqty if aqty > 0 else 1)
			set_var("VAR_RESULT", 1 if aok else 0)
		"removeitem":
			handled_ops[op] = true
			var rkey := _resolve_item_token(_arg(c, 1))
			var rqty := _value(_arg(c, 2, "1"))
			if int(bag.get(rkey, 0)) >= rqty and rqty > 0:
				bag[rkey] = int(bag.get(rkey, 0)) - rqty
				if int(bag[rkey]) <= 0:
					bag.erase(rkey)
				set_var("VAR_RESULT", 1)
			else:
				set_var("VAR_RESULT", 0)
		"checkitem":
			handled_ops[op] = true
			var ckey := _resolve_item_token(_arg(c, 1))
			var cqty := _value(_arg(c, 2, "1"))
			set_var("VAR_RESULT", 1 if int(bag.get(ckey, 0)) >= cqty else 0)
		"checkitemspace":
			handled_ops[op] = true
			set_var("VAR_RESULT", 1)
		"checkitemtype":
			handled_ops[op] = true
			var ct_key := _resolve_item_token(_arg(c, 1))
			var ct_pocket := "POCKET_ITEMS"
			if ct_key.begins_with("ITEM_TM") or ct_key.begins_with("ITEM_HM"):
				ct_pocket = "POCKET_TM_HM"
			elif ct_key.contains("BERRY"):
				ct_pocket = "POCKET_BERRIES"
			set_var("VAR_RESULT", _eval(ct_pocket))
		"addpcitem":
			handled_ops[op] = true
			var pkey := _resolve_item_token(_arg(c, 1))
			var pqty := _value(_arg(c, 2, "1"))
			pc_items[pkey] = int(pc_items.get(pkey, 0)) + pqty
			set_var("VAR_RESULT", 1)
		"checkpcitem":
			handled_ops[op] = true
			var pckey := _resolve_item_token(_arg(c, 1))
			var pcqty := _value(_arg(c, 2, "1"))
			set_var("VAR_RESULT", 1 if int(pc_items.get(pckey, 0)) >= pcqty else 0)
		"addmoney":
			handled_ops[op] = true
			if _value(_arg(c, 2, "0")) == 0:
				var mv := _value(_arg(c, 1, "0"))
				money = min(999999, money + mv)
				if mv != 0:
					_emit_log({"kind": "money", "text": "金钱 +%d（共 %d）" % [mv, money], "value": money})
		"removemoney":
			handled_ops[op] = true
			if _value(_arg(c, 2, "0")) == 0:
				var rmv := _value(_arg(c, 1, "0"))
				money = max(0, money - rmv)
				if rmv != 0:
					_emit_log({"kind": "money", "text": "金钱 -%d（共 %d）" % [rmv, money], "value": money})
		"checkmoney":
			handled_ops[op] = true
			if _value(_arg(c, 2, "0")) != 0:
				pass
			else:
				set_var("VAR_RESULT", 1 if money >= _value(_arg(c, 1, "0")) else 0)
		"setmoney":
			handled_ops[op] = true
			money = clamp(_value(_arg(c, 1, "0")), 0, 999999)
		"addcoins":
			handled_ops[op] = true
			coins = min(9999, coins + _value(_arg(c, 1, "0")))
			_emit_log({"kind": "coins", "text": "游戏币 +%d（共 %d）" % [_value(_arg(c, 1, "0")), coins], "value": coins})
		"removecoins":
			handled_ops[op] = true
			var rcv := _value(_arg(c, 1, "0"))
			coins = max(0, coins - rcv)
			_emit_log({"kind": "coins", "text": "游戏币 -%d（共 %d）" % [rcv, coins], "value": coins})
		"checkcoins":
			handled_ops[op] = true
			set_var("VAR_RESULT", 1 if coins >= _value(_arg(c, 1, "0")) else 0)
		"givemon":
			handled_ops[op] = true
			var gsp := _resolve_species_token(_arg(c, 1))
			var glv := _value(_arg(c, 2, "5"))
			var gitem := _resolve_item_token(_arg(c, 3, "ITEM_NONE"))
			var nick := _species_display(gsp)
			party.append({"species": gsp, "level": glv, "item": gitem, "nickname": nick, "ot_id": player_trainer_id})
			set_var("VAR_RESULT", 0)
			_emit_log({"kind": "party", "text": "获得宝可梦 %s Lv.%d" % [nick, glv], "species": gsp, "level": glv})
		"giveegg":
			handled_ops[op] = true
			var esp := _resolve_species_token(_arg(c, 1))
			var enick := _species_display(esp) + " 的蛋"
			party.append({"species": esp, "level": 5, "item": "ITEM_NONE", "nickname": enick, "egg": true, "ot_id": player_trainer_id})
			set_var("VAR_RESULT", 0)
			_emit_log({"kind": "party", "text": "获得 %s" % enick, "species": esp, "level": 5})
		"setwildbattle":
			handled_ops[op] = true
			wild_battle = {
				"species": _resolve_species_token(_arg(c, 1)), "level": _value(_arg(c, 2, "5")), "item": _resolve_item_token(_arg(c, 3, "ITEM_NONE")),
			}
		"dowildbattle":
			handled_ops[op] = true
			var wsp := str(wild_battle.get("species", "SPECIES_NONE"))
			var wlv := int(wild_battle.get("level", 5))
			var wname := _species_display(wsp)
			last_battle_outcome = 1
			battle_requests.append({"kind": "wild", "species": wsp, "level": wlv, "item": str(wild_battle.get("item", "ITEM_NONE")), "method": "static"})
			_emit_log({"kind": "battle", "wild": true, "text": "野生的 %s（Lv.%d）出现了 → 胜利" % [wname, wlv],
				"species": wsp, "level": wlv})

		# ---- 训练家对战（模拟玩家胜利） ----
		"trainerbattle_single", "trainerbattle_rematch", "trainerbattle_no_intro":
			handled_ops[op] = true
			var t_id := _arg(c, 1)
			var t_intro := ""
			var t_lose := ""
			if op == "trainerbattle_no_intro":
				t_lose = _arg(c, 2)
			else:
				t_intro = _arg(c, 2)
				t_lose = _arg(c, 3)
			var t_event := ""
			if op == "trainerbattle_single" and c.size() > 4:
				var cand := str(c[4])
				if cand != "FALSE" and cand != "TRUE" and _has_script(cand):
					t_event = cand
			_trainer_battle(t_id, t_intro, t_lose, t_event)
		"trainerbattle":
			handled_ops[op] = true
			var mode := _arg(c, 1)
			var tr := _arg(c, 2)
			var intro := _arg(c, 4)
			var lose := _arg(c, 5)
			var ev := ""
			if c.size() > 6:
				var last := str(c[c.size() - 1])
				if last != "FALSE" and last != "TRUE" and _has_script(last):
					ev = last
			var cont := mode.contains("CONTINUE_SCRIPT")
			if cont and ev == "":
				# 6 参数形式（单打/双打等）：event_script 位于最后
				if c.size() >= 8 and _has_script(str(c[7])):
					ev = str(c[7])
			_trainer_battle(tr, intro, lose, ev, cont)
		"trainerbattle_double", "trainerbattle_rematch_double":
			handled_ops[op] = true
			var trd := _arg(c, 1)
			var introd := _arg(c, 2)
			var losed := _arg(c, 3)
			var evd := ""
			for argi in range(4, c.size()):
				var ca := str(c[argi])
				if ca != "FALSE" and ca != "TRUE" and _has_script(ca):
					evd = ca
			_trainer_battle(trd, introd, losed, evd)
		"dotrainerbattle", "gotopostbattlescript":
			handled_ops[op] = true
		"gotobeatenscript":
			handled_ops[op] = true
			if special_hooks.has("GotBeatenScript"):
				int((special_hooks["GotBeatenScript"] as Callable).call(self))

		# ---- 传送 / 世界 ----
		"warp", "warpteleport", "warpsilent":
			handled_ops[op] = true
			var wmap := _arg(c, 1)
			var wa := _value_text(_arg(c, 2, "0"))
			var wb := _value_text(_arg(c, 3, "0"))
			var wc := _value_text(_arg(c, 4, "0"))
			warp_requests.append({"cmd": op, "map": wmap, "a": wa, "b": wb, "c": wc})
			_emit_log({"kind": "warp", "text": "传送到 %s（%s, %s, %s）" % [wmap, wa, wb, wc], "map": wmap})
		"setdynamicwarp":
			handled_ops[op] = true
			aux_state["dynamic_warp"] = {
				"map": _arg(c, 1), "x": _value_text(_arg(c, 2, "0")), "y": _value_text(_arg(c, 3, "0")),
			}
		"setwarpdestination", "setdivewarp", "setescapewarp", "setholewarp":
			handled_ops[op] = true
		"setrespawn":
			handled_ops[op] = true
			if command_hooks.has("setrespawn"):
				int((command_hooks["setrespawn"] as Callable).call(self, c))
			else:
				aux_state["last_heal_location"] = _arg(c, 1)
		"setweather":
			handled_ops[op] = true
			weather = _arg(c, 1)
		"resetweather":
			handled_ops[op] = true
			weather = ""
		"doweather":
			handled_ops[op] = true
			if weather != "":
				_emit_log({"kind": "weather", "text": "天气变为 %s" % weather, "weather": weather})
		"setmetatile":
			handled_ops[op] = true
			tile_changes.append({
				"x": _value(_arg(c, 1, "0")), "y": _value(_arg(c, 2, "0")), "metatile": _arg(c, 3), "impassable": _value(_arg(c, 4, "0")) != 0,
			})
		"pokemart":
			handled_ops[op] = true
			var goods := _market_items(_arg(c, 1))
			var names_list: Array = []
			for it in goods:
				names_list.append(_item_display(str(it)))
			_emit_log({"kind": "shop", "text": "商店货单：%s" % "、".join(names_list), "goods": goods})
		"pokemartdecoration", "pokemartdecoration2", "pokemartlistend":
			handled_ops[op] = true

		# ---- special ----
		"special":
			handled_ops[op] = true
			var sname := _arg(c, 1)
			var sres := _call_special(sname)
			var snorm := sname.substr(8) if sname.begins_with("Special_") else sname
			# 只有注册了钩子或已知输出结果的 special 才写 VAR_RESULT；无返回值的 special 不覆盖 VAR_RESULT
			if special_hooks.has(sname) or special_hooks.has(snorm) or RESULT_SPECIALS.has(snorm):
				set_var("VAR_RESULT", sres)
			if special_wait != "":
				status = "waiting_special"
		"specialvar":
			handled_ops[op] = true
			var outv := _arg(c, 1)
			var sres2 := _call_special(_arg(c, 2))
			set_var(outv, sres2)
			if special_wait != "":
				status = "waiting_special"

		# ---- 声音 / 画面 / 其它（无画面模拟） ----
		"playse", "waitse", "playfanfare", "waitfanfare", "playbgm", "savebgm", "fadedefaultbgm", "fadenewbgm", "fadeoutbgm", "fadeinbgm", "playmoncry", "waitmoncry", "fadescreen", "fadescreenspeed", "fadescreenswapbuffers", "opendoor", "closedoor", "waitdooranim", "animateflash", "setflashlevel", "playslotmachine", "showmonpic", "hidemonpic", "showcontestpainting", "dofieldeffectsparkle", "incrementgamestat", "showmoneybox", "updatemoneybox", "hidemoneybox", "showcoinsbox", "updatecoinsbox", "hidecoinsbox", "erasebox", "hidebox", "createvobject_at", "destroyvobject", "register_matchcall", "setmonmetlocation", "seteventmon":
			handled_ops[op] = true

		# ---- 数据伪指令（脚本数据块被直接执行时） ----
		".byte", ".2byte", ".4byte", ".short", ".word", ".align", ".balign":
			handled_ops[op] = true

		_:
			# 先尝试外部指令钩子与内置指令钩子（对战设施 / 学徒 / 小游戏等）
			if _exec_command_hook(op, c):
				handled_ops[op] = true
				return
			# 其余未知指令按无操作占位记录
			stub_calls.append({"op": op, "label": current_label, "pc": pc - 1})


# ---------------------------------------------------------------------------
# 指令钩子：外部钩子优先，其次内置实现（对战设施 / 学徒 / 训练家山丘 / 通用扩展指令）
# ---------------------------------------------------------------------------

func _exec_command_hook(op: String, c: Array) -> bool:
	if command_hooks.has(op):
		var handler = command_hooks[op]
		if handler is Callable:
			(handler as Callable).call(self, c)
		return true
	return _exec_builtin_hook(op, c)


func _exec_builtin_hook(op: String, c: Array) -> bool:
	if _hook_general(op, c):
		return true
	if op.begins_with("frontier_"):
		return _hook_frontier(op, c)
	if op.begins_with("tower_"):
		return _hook_facility("tower", op, c)
	if op.begins_with("dome_"):
		return _hook_facility("dome", op, c)
	if op.begins_with("arena_"):
		return _hook_facility("arena", op, c)
	if op.begins_with("factory_"):
		return _hook_facility("factory", op, c)
	if op.begins_with("palace_"):
		return _hook_facility("palace", op, c)
	if op.begins_with("pike_"):
		return _hook_facility("pike", op, c)
	if op.begins_with("pyramid_"):
		return _hook_facility("pyramid", op, c)
	if op.begins_with("slateporttent_"):
		return _hook_facility("slateporttent", op, c)
	if op.begins_with("verdanturftent_"):
		return _hook_facility("verdanturftent", op, c)
	if op.begins_with("fallarbortent_"):
		return _hook_facility("fallarbortent", op, c)
	if op.begins_with("battletent_"):
		return _hook_tent_extra("battletent", op, c)
	if op.begins_with("trainerhill_"):
		return _hook_trainerhill(op, c)
	if op.begins_with("apprentice_"):
		return _hook_apprentice(op, c)
	return false


func _aux_dict(key: String) -> Dictionary:
	if not aux_state.has(key) or not (aux_state[key] is Dictionary):
		aux_state[key] = {}
	return aux_state[key] as Dictionary


func _tok_name(tok: String) -> String:
	var t := tok.strip_edges()
	if t == "":
		return ""
	if _is_var_ref(t):
		return symbol_name(get_var(t))
	if (t[0] >= "0" and t[0] <= "9") or t.substr(0, 2).to_lower() == "0x":
		return symbol_name(_eval(t))
	return t


func _norm_strvar(tok: String) -> String:
	var t := tok.strip_edges()
	match t:
		"0", "STR_VAR_1": return "STR_VAR_1"
		"1", "STR_VAR_2": return "STR_VAR_2"
		"2", "STR_VAR_3": return "STR_VAR_3"
	return t


func _facility_family() -> String:
	var nm := symbol_name(get_var("VAR_FRONTIER_FACILITY")).to_lower()
	if nm.begins_with("frontier_facility_"):
		return nm.substr(18)
	return ""


func _facility_prefix() -> String:
	match _facility_family():
		"tower": return "TOWER"
		"dome": return "DOME"
		"palace": return "PALACE"
		"arena": return "ARENA"
		"factory": return "FACTORY"
		"pike": return "PIKE"
		"pyramid": return "PYRAMID"
	return ""


func _facility_data_key(data: String) -> String:
	match data:
		"FRONTIER_DATA_CHALLENGE_STATUS": return "CHALLENGE_STATUS"
		"FRONTIER_DATA_LVL_MODE": return "LVL_MODE"
		"FRONTIER_DATA_BATTLE_NUM": return "BATTLE_NUM"
		"FRONTIER_DATA_PAUSED": return "PAUSED"
		"FRONTIER_DATA_BATTLE_OUTCOME": return "BATTLE_OUTCOME"
		"FRONTIER_DATA_RECORD_DISABLED": return "RECORD_DISABLED"
		"FRONTIER_DATA_SELECTED_MON_ORDER": return "SELECTED_MON_ORDER"
		"FRONTIER_DATA_HEARD_BRAIN_SPEECH": return "HEARD_BRAIN_SPEECH:" + _facility_family()
	return data


func _fac_get(key: String, default_value: int = 0) -> int:
	return int(facility_data.get(key, default_value)) & 0xFFFF


func _fac_set(key: String, value: int) -> void:
	facility_data[key] = value & 0xFFFF


func _fac_save(status_value: int) -> void:
	_fac_set("CHALLENGE_STATUS", status_value)
	_fac_set("SAVED", 1)
	set_var("VAR_TEMP_CHALLENGE_STATUS", 0)


func _fac_init() -> void:
	_fac_set("CHALLENGE_STATUS", 0)
	_fac_set("BATTLE_NUM", 0)
	_fac_set("PAUSED", 0)


func _opponent_display() -> String:
	return str(aux_state.get("opponent_name", "TRAINER"))


func _trainer_class_display(tok: String) -> String:
	var rec := _trainer_record(tok)
	var cls := str(rec.get("class_name", ""))
	if cls != "":
		return cls
	return _trainer_id(tok).replace("_", " ")


func _set_party_order(count: int) -> void:
	var out: Array = []
	var lim: int = min(max(count, 0), party.size())
	for i in range(lim):
		out.append(i)
	aux_state["party_order"] = out


func _do_warp_hook(op: String, c: Array) -> void:
	var wmap := _arg(c, 1)
	var wa := _value_text(_arg(c, 2, "0"))
	var wb := _value_text(_arg(c, 3, "0"))
	var wc := _value_text(_arg(c, 4, "0"))
	if op == "warphole":
		# 原版 ScrCmd_warphole：落到目标地图时保持当前玩家坐标
		wa = str(player_pos.x)
		wb = str(player_pos.y)
		wc = "0"
	warp_requests.append({"cmd": op, "map": wmap, "a": wa, "b": wb, "c": wc})
	_emit_log({"kind": "warp", "text": "传送到 %s（%s, %s, %s）" % [wmap, wa, wb, wc], "map": wmap})
	pending_warp = {}


func _hook_general(op: String, c: Array) -> bool:
	match op:
		"setwarp":
			pending_warp = {
				"map": _arg(c, 1), "a": _value_text(_arg(c, 2, "0")),
				"b": _value_text(_arg(c, 3, "0")), "c": _value_text(_arg(c, 4, "0")),
			}
			_emit_log({"kind": "info", "text": "设置传送目标：%s（%s, %s）" % [str(pending_warp["map"]), str(pending_warp["a"]), str(pending_warp["b"])]})
		"warpdoor", "warpwhitefade", "warpmossdeepgym", "warphole":
			_do_warp_hook(op, c)
		"messageinstant":
			_emit_say(_resolve_text_arg(_arg(c, 1)), "dialog")
		"braillemessage":
			_emit_say(_resolve_text_arg(_arg(c, 1)), "braille")
		"closebraillemessage":
			pass
		"buffertrainername":
			var tn_sv := _norm_strvar(_arg(c, 1))
			var tn_tok := _tok_name(_arg(c, 2))
			_buffer_string(tn_sv, _trainer_display(tn_tok))
		"buffertrainerclassname":
			var tc_sv := _norm_strvar(_arg(c, 1))
			var tc_tok := _tok_name(_arg(c, 2))
			_buffer_string(tc_sv, _trainer_class_display(tc_tok))
		"buffercontestname":
			var cn_sv := _norm_strvar(_arg(c, 1))
			var cname := _tok_name(_arg(c, 2)).to_upper()
			var clabel := "COOL"
			var matched := false
			for k in ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]:
				if cname.contains(str(k)):
					clabel = str(k)
					matched = true
					break
			if not matched:
				var cidx := _value(_arg(c, 2, "0")) % 5
				var clist := ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]
				clabel = str(clist[cidx])
			_buffer_string(cn_sv, clabel)
		"checkpartymove":
			var mv_tok := _tok_name(_arg(c, 1))
			var mv_found := 6
			var mv_species := 0
			for i in party.size():
				if mv_found != 6:
					break
				if not (party[i] is Dictionary):
					continue
				var pm: Dictionary = party[i] as Dictionary
				var pm_moves: Array = pm.get("moves", []) if pm.get("moves", []) is Array else []
				for m in pm_moves:
					var mt := str(m)
					var a_name := mt.substr(5) if mt.begins_with("MOVE_") else mt
					var b_name := mv_tok.substr(5) if mv_tok.begins_with("MOVE_") else mv_tok
					if a_name == b_name:
						mv_found = i
						mv_species = _eval(str(pm.get("species", "SPECIES_NONE")))
						break
			set_var("VAR_RESULT", mv_found)
			if mv_found != 6:
				set_var("VAR_0x8004", mv_species)
		"getpokenewsactive":
			set_var("VAR_RESULT", 0)
		"initclock":
			clock_hour = posmod(_value(_arg(c, 1, "0")), 24)
			clock_minute = posmod(_value(_arg(c, 2, "0")), 60)
			clock_second = 0
			_emit_log({"kind": "clock", "text": "时钟初始化为 %02d:%02d" % [clock_hour, clock_minute], "hour": clock_hour, "minute": clock_minute})
		"gettime":
			# 原版将 VAR_0x8000/1/2 写为当前时/分/秒
			if special_hooks.has("GetTime"):
				(int((special_hooks["GetTime"] as Callable).call(self)))
			set_var("VAR_0x8000", clock_hour)
			set_var("VAR_0x8001", clock_minute)
			set_var("VAR_0x8002", clock_second)
		"dotimebasedevents":
			# 触发时间事件（树果生长 / 树果大师 / 彩票等）；外部可绑 on_time_based 处理
			if special_hooks.has("DotimeBasedEvents"):
				(int((special_hooks["DotimeBasedEvents"] as Callable).call(self)))
			_emit_log({"kind": "time_events", "text": "检查时间事件", "hour": clock_hour, "minute": clock_minute})
		"setberrytree":
			var btree := _tok_name(_arg(c, 1))
			var bberry_raw := _arg(c, 2)
			var bberry := _tok_name(bberry_raw)
			var bstage_tok := _arg(c, 3, "0")
			var bstage := _value(bstage_tok)
			match bstage_tok.strip_edges().to_upper():
				"BERRY_STAGE_NO_BERRY", "BERRY_STAGE_0": bstage = 0
				"BERRY_STAGE_PLANTED", "BERRY_STAGE_1": bstage = 1
				"BERRY_STAGE_SPROUTED", "BERRY_STAGE_2": bstage = 2
				"BERRY_STAGE_TALLER", "BERRY_STAGE_3": bstage = 3
				"BERRY_STAGE_FLOWERING", "BERRY_STAGE_4": bstage = 4
				"BERRY_STAGE_BERRIES", "BERRY_STAGE_5": bstage = 5
				"BERRY_STAGE_SPARKLING": bstage = 255
			var rec := {"tree": btree, "berry": bberry, "stage": bstage}
			berry_tree_changes.append(rec)
			if special_hooks.has("SetBerryTree"):
				(int((special_hooks["SetBerryTree"] as Callable).call(self)))
				_emit_log({"kind": "berry_tree", "tree": btree, "berry": bberry, "stage": bstage, "text": "设置树果 %s → %s（阶段 %d）" % [btree, bberry, bstage]})
			else:
				_emit_log({"kind": "berry_tree", "tree": btree, "berry": bberry, "stage": bstage, "text": "设置树果 %s → %s（阶段 %d）" % [btree, bberry, bstage]})
		"setfieldeffectargument":
			var fea_i := _value(_arg(c, 1, "0"))
			field_effect_args[fea_i] = _arg(c, 2, "0")
		"dofieldeffect":
			var fe_name := _tok_name(_arg(c, 1))
			var req := {"effect": fe_name, "args": field_effect_args.duplicate(true)}
			field_effect_requests.append(req)
			if special_hooks.has("DoFieldEffect"):
				(int((special_hooks["DoFieldEffect"] as Callable).call(self)))
			_emit_log({"kind": "field_effect", "effect": fe_name, "args": field_effect_args.duplicate(true), "text": "场地效果 %s" % fe_name})
		"waitfieldeffect":
			pass
		"setstepcallback":
			step_callback = _tok_name(_arg(c, 1))
			if special_hooks.has("SetStepCallback"):
				(int((special_hooks["SetStepCallback"] as Callable).call(self)))
			_emit_log({"kind": "step_callback", "callback": step_callback, "text": "步进回调 %s" % step_callback})
		"setmysteryeventstatus":
			mystery_event_status = _value(_arg(c, 1, "0"))
			if special_hooks.has("SetMysteryEventStatus"):
				(int((special_hooks["SetMysteryEventStatus"] as Callable).call(self)))
			_emit_log({"kind": "mystery", "status": mystery_event_status, "text": "神秘事件状态 %d" % mystery_event_status})
		"setmaplayoutindex":
			map_layout_index = _tok_name(_arg(c, 1))
			aux_state["map_layout"] = map_layout_index
			_emit_log({"kind": "layout", "layout": map_layout_index, "text": "地图布局 %s" % map_layout_index})
		"givedecoration":
			set_var("VAR_0x8000", _value(_arg(c, 1)))
			if _has_script("Std_ObtainDecoration"):
				_do_call("Std_ObtainDecoration")
		"adddecoration":
			var decor_arg := _arg(c, 1)
			var decor_val := _value(decor_arg)
			var decor_key := "DECOR:%d" % decor_val
			var decor_ok := not decorations.has(decor_key)
			if decor_ok:
				decorations[decor_key] = symbol_name(decor_val) if symbol_name(decor_val) != "" else decor_arg
			set_var("VAR_RESULT", 1 if decor_ok else 0)
		"checkdecorspace":
			set_var("VAR_RESULT", 1)
		"initrotatingtilepuzzle":
			var is_trick := _value(_arg(c, 1, "0")) != 0
			aux_state["rotating_puzzle"] = {"active": true, "trick_house": is_trick, "puzzle": 0, "turns": 0}
			aux_state["rotating_events"] = [{"op": "init", "trick": is_trick}]
		"freerotatingtilepuzzle":
			aux_state.erase("rotating_puzzle")
			var rqf = aux_state.get("rotating_events", [])
			if rqf is Array:
				(rqf as Array).append({"op": "free"})
				aux_state["rotating_events"] = rqf
		"moverotatingtileobjects":
			var rp1 := _aux_dict("rotating_puzzle")
			rp1["active"] = true
			rp1["puzzle"] = _value(_arg(c, 1, "0"))
			rp1["turns"] = int(rp1.get("turns", 0)) + 1
			var rq1 = aux_state.get("rotating_events", [])
			if rq1 is Array:
				(rq1 as Array).append({"op": "move", "puzzle": int(rp1["puzzle"])})
				aux_state["rotating_events"] = rq1
			_emit_log({"kind": "info", "text": "旋转机关 P%d 移动物件（第 %d 次）" % [int(rp1["puzzle"]), int(rp1["turns"])]})
		"turnrotatingtileobjects":
			var rp2 := _aux_dict("rotating_puzzle")
			rp2["active"] = true
			rp2["turns"] = int(rp2.get("turns", 0)) + 1
			var rq2 = aux_state.get("rotating_events", [])
			if rq2 is Array:
				(rq2 as Array).append({"op": "turn"})
				aux_state["rotating_events"] = rq2
			_emit_log({"kind": "info", "text": "旋转机关转向（第 %d 次）" % int(rp2["turns"])})
		"choosecontestmon":
			if party.size() > 0:
				set_var("VAR_0x8004", 0)
			else:
				set_var("VAR_0x8004", 0xFF)
		"startcontest":
			aux_state["contest_started"] = true
			_emit_log({"kind": "info", "text": "开始华丽大赛"})
		"showcontestresults":
			_emit_log({"kind": "info", "text": "展示华丽大赛结果"})
		"contestlinktransfer":
			set_var("VAR_0x8004", 0)
			_emit_log({"kind": "info", "text": "华丽大赛连接传输"})
		"trywondercardscript", "selectapproachingtrainer", "lockfortrainer":
			pass
		"callstd":
			var fn := _arg(c, 1).strip_edges()
			var target := ""
			if STD_SCRIPTS.has(fn):
				target = str(STD_SCRIPTS[fn])
			elif fn.is_valid_int():
				var idx := fn.to_int()
				if idx >= 0 and idx < STD_SCRIPT_LIST.size():
					target = str(STD_SCRIPT_LIST[idx])
			if target != "" and _has_script(target):
				_do_call(target)
			elif _has_script(fn):
				_do_call(fn)
		_:
			return false
	return true


# ---- 通用设施数据访问（*_set / *_get / *_save / *_init） ----

func _hook_facility(family: String, op: String, c: Array) -> bool:
	if op == family + "_set":
		var data := _arg(c, 1)
		var key := _facility_data_key(data)
		if c.size() > 2:
			_fac_set(key, _value(_arg(c, 2)))
		elif data == "FRONTIER_DATA_SELECTED_MON_ORDER" or data.ends_with("_DATA_SELECTED_MONS"):
			_set_party_order(max(party.size(), 3))
		return true
	if op == family + "_get":
		var data2 := _arg(c, 1)
		set_var("VAR_RESULT", _fac_get(_facility_data_key(data2), 0))
		return true
	if op == family + "_save":
		_fac_save(_value(_arg(c, 1, "0")))
		set_var("VAR_TEMP_CHALLENGE_STATUS", 0)
		return true
	if op == family + "_init":
		_fac_init()
		return true
	match family:
		"tower": return _hook_tower(op, c)
		"dome": return _hook_dome(op, c)
		"arena": return _hook_arena(op, c)
		"factory": return _hook_factory(op, c)
		"palace": return _hook_palace(op, c)
		"pike": return _hook_pike(op, c)
		"pyramid": return _hook_pyramid(op, c)
		"slateporttent": return _hook_tent("slateporttent", op, c)
		"verdanturftent": return _hook_tent("verdanturftent", op, c)
		"fallarbortent": return _hook_tent("fallarbortent", op, c)
	return false


# ---- 开拓区通用工具（frontier_*） ----

func _hook_frontier(op: String, c: Array) -> bool:
	match op:
		"frontier_get":
			var fdata := _arg(c, 1)
			var fkey := _facility_data_key(fdata)
			var fval := _fac_get(fkey, 0)
			if fdata == "FRONTIER_DATA_BATTLE_OUTCOME":
				_fac_set(fkey, 0)
			elif fkey.begins_with("HEARD_BRAIN_SPEECH:"):
				fval = 1 if fval != 0 else 0
			set_var("VAR_RESULT", fval)
		"frontier_set":
			var fdata2 := _arg(c, 1)
			var fkey2 := _facility_data_key(fdata2)
			if fdata2 == "FRONTIER_DATA_SELECTED_MON_ORDER":
				_set_party_order(3)
			elif fdata2 == "FRONTIER_DATA_HEARD_BRAIN_SPEECH":
				_fac_set(fkey2, 1)
			elif c.size() > 2:
				_fac_set(fkey2, _value(_arg(c, 2)))
		"frontier_setpartyorder":
			var psize := _value(_arg(c, 1, "3"))
			_set_party_order(psize)
		"frontier_saveparty":
			aux_state["saved_party"] = party.duplicate(true)
			_fac_set("PARTY_SAVED", 1)
		"frontier_resetsketch":
			_fac_set("SKETCH_RESET", 1)
		"frontier_restorehelditems":
			_fac_set("HELD_ITEMS_RESTORED", 1)
		"frontier_checkairshow":
			set_var("VAR_RESULT", 0)
		"frontier_getbrainstatus":
			set_var("VAR_RESULT", _fac_get("FRONTIER_BRAIN_STATUS", _eval("FRONTIER_BRAIN_NOT_READY")))
		"frontier_isbrain":
			set_var("VAR_RESULT", 1 if _fac_get("OPPONENT_IS_BRAIN", 0) != 0 else 0)
		"frontier_givepoints":
			var fpts := _fac_get("POINTS_LAST_AWARD", 3)
			if fpts <= 0:
				fpts = 3
			var fbp := _fac_get("BATTLE_POINTS", 0) + fpts
			if fbp > 9999:
				fbp = 9999
			_fac_set("BATTLE_POINTS", fbp)
			_buffer_string("STR_VAR_1", str(fpts))
			_emit_log({"kind": "info", "text": "获得 %d BP（共 %d）" % [fpts, fbp]})
		"frontier_getsymbols":
			set_var("VAR_RESULT", _fac_get("SYMBOLS:" + _facility_family(), 0))
		"frontier_givesymbol":
			var sym_fam := _facility_family()
			var sym_cnt := _fac_get("SYMBOLS:" + sym_fam, 0)
			if sym_cnt < 2:
				sym_cnt += 1
			_fac_set("SYMBOLS:" + sym_fam, sym_cnt)
			_emit_log({"kind": "info", "text": "获得设施徽章（%s，%d/2）" % [sym_fam, sym_cnt]})
		"frontier_getstatus":
			var stv := _fac_get("CHALLENGE_STATUS", 0)
			set_var("VAR_TEMP_CHALLENGE_STATUS", 0xFF if stv == 0 else stv)
		"frontier_results":
			_emit_log({"kind": "info", "text": "查看设施结果窗口：%s" % _arg(c, 1)})
		"frontier_reset":
			_fac_set("CHALLENGE_STATUS", 0)
			_fac_set("BATTLE_NUM", 0)
			_fac_set("PAUSED", 0)
			_emit_log({"kind": "info", "text": "设施挑战已重置"})
		"frontier_savebattle":
			_fac_set("RECORD_DISABLED", 1)
			set_var("VAR_RESULT", 0)
		"frontier_setbrainobj":
			_fac_set("BRAIN_OBJ_FACILITY", get_var("VAR_FRONTIER_FACILITY"))
		"frontier_settrainers":
			_fac_set("TRAINERS_LOADED", 1)
		"frontier_incrementstreak":
			var inc_pref := _facility_prefix()
			if inc_pref != "":
				var skey := inc_pref + "_DATA_WIN_STREAK"
				var sval := _fac_get(skey, 0)
				if sval < 9999:
					_fac_set(skey, sval + 1)
		"frontier_gettrainername":
			_buffer_string(_norm_strvar(_arg(c, 1)), _opponent_display())
		"frontier_checkineligible":
			var need_mons := 3
			if party.size() < need_mons:
				set_var("VAR_0x8004", 1)
				_buffer_string("STR_VAR_1", "TRAINER")
			else:
				set_var("VAR_0x8004", 0)
				_fac_set("LVL_MODE", get_var("VAR_RESULT"))
		"frontier_checkvisittrainer":
			set_var("VAR_RESULT", 0)
		_:
			return false
	return true


# ---- 各设施专用钩子 ----

func _hook_tower(op: String, c: Array) -> bool:
	match op:
		"tower_loadlinkopponents":
			set_var("VAR_RESULT", 6)
		"tower_dopartnermsg":
			runtime_text = "（搭档候选消息：%s）" % _arg(c, 1)
			_emit_say_raw(runtime_text)
		"tower_setopponent":
			aux_state["opponent_name"] = "FRONTIER TRAINER"
		"tower_getopponentintro":
			var who := _arg(c, 1, "0")
			runtime_text = "I've been waiting for a challenger like you!" if who == "0" else "Let's give it our all!"
		"tower_giveribbons":
			_emit_log({"kind": "info", "text": "获得对战塔缎带"})
		"tower_setbattlewon":
			var bn := _fac_get("BATTLE_NUM", 0) + 1
			_fac_set("BATTLE_NUM", bn)
			set_var("VAR_RESULT", bn)
		"tower_setinterviewdata", "tower_setpartnergfx", "tower_loadpartners", "tower_closelink":
			pass
		_:
			return false
	return true


func _hook_dome(op: String, c: Array) -> bool:
	match op:
		"dome_getroundtext":
			_buffer_string("STR_VAR_1", "ROUND 1")
		"dome_getopponentname":
			_buffer_string("STR_VAR_1", "ROUND 1")
			_buffer_string("STR_VAR_2", _opponent_display())
		"dome_getwinnersname":
			_buffer_string("STR_VAR_1", str(aux_state.get("dome_winner", "TRAINER")))
		"dome_compareseeds":
			set_var("VAR_RESULT", 1)
		"dome_resolvewinners":
			aux_state["dome_player_status"] = _arg(c, 1)
		"dome_initopponentparty", "dome_settrainers", "dome_setopponentgfx", "dome_restorehelditems", "dome_resetsketch", "dome_initresultstree", "dome_showopponentinfo", "dome_showprevtourneytree", "dome_showstatictourneytree", "dome_showtourneytree":
			pass
		_:
			return false
	return true


func _hook_arena(op: String, c: Array) -> bool:
	match op:
		"arena_gettrainername":
			_buffer_string("STR_VAR_1", _opponent_display())
		_:
			return false
	return true


func _hook_factory(op: String, c: Array) -> bool:
	match op:
		"factory_getopponentmontype":
			set_var("VAR_RESULT", 0)
		"factory_getopponentstyle":
			set_var("VAR_RESULT", 0)
		"factory_setswapped":
			_fac_set("FACTORY_DATA_WIN_STREAK_SWAPS", _fac_get("FACTORY_DATA_WIN_STREAK_SWAPS", 0) + 1)
		"factory_generateopponentmons", "factory_setopponentmons", "factory_resethelditems", "factory_setparties", "factory_setopponentgfx", "factory_swapmons", "factory_rentmons", "factory_generaterentalmons":
			pass
		_:
			return false
	return true


func _hook_palace(op: String, c: Array) -> bool:
	match op:
		"palace_getopponentintro":
			runtime_text = "Let's battle with elegance!"
		"palace_incrementstreak":
			var pval := _fac_get("PALACE_DATA_WIN_STREAK", 0)
			if pval < 9999:
				_fac_set("PALACE_DATA_WIN_STREAK", pval + 1)
		"palace_getcomment":
			set_var("VAR_RESULT", 0)
		_:
			return false
	return true


func _hook_pike(op: String, c: Array) -> bool:
	var pstate := _aux_dict("pike")
	match op:
		"pike_setnextroom":
			pstate["room_type"] = _eval("PIKE_ROOM_SINGLE_BATTLE")
		"pike_getroomtype":
			set_var("VAR_RESULT", int(pstate.get("room_type", _eval("PIKE_ROOM_SINGLE_BATTLE"))))
		"pike_isfinalroom":
			set_var("VAR_RESULT", 0)
		"pike_setroomobjects":
			pass
		"pike_inwildmonroom":
			pstate["in_wild_mon_room"] = 1
		"pike_exitwildmonroom":
			pstate["in_wild_mon_room"] = 0
		"pike_getstatus":
			set_var("VAR_RESULT", _eval("PIKE_STATUS_FREEZE"))
		"pike_getstatusmon":
			set_var("VAR_RESULT", _eval("PIKE_STATUSMON_KIRLIA"))
		"pike_getnpcmsg":
			runtime_text = "Hello there, challenger!"
		"pike_flashscreen":
			pass
		"pike_inchallenge":
			set_var("VAR_RESULT", 0)
		"pike_sethintroom":
			pstate["hint_room"] = 1
		"pike_gethintroomid":
			set_var("VAR_RESULT", _eval("PIKE_ROOM_LEFT"))
		"pike_gethint":
			set_var("VAR_RESULT", _eval("PIKE_HINT_NOSTALGIA"))
		"pike_cleartrainerids":
			pstate["trainer_ids_cleared"] = 1
		"pike_gettrainerintro":
			runtime_text = "Let's battle!"
		"pike_getbrainstatus":
			set_var("VAR_RESULT", _eval("FRONTIER_BRAIN_NOT_READY"))
		"pike_prequeenheal":
			set_var("VAR_RESULT", 0)
		"pike_nohealing":
			pstate["no_healing"] = _value(_arg(c, 1, "0"))
		"pike_ispartyfullhealth":
			set_var("VAR_RESULT", 0)
		"pike_healonetwomons":
			set_var("VAR_RESULT", 1)
		"pike_savehelditems", "pike_resethelditems":
			pstate["held_items_saved"] = 1
		_:
			return false
	return true


func _hook_pyramid(op: String, c: Array) -> bool:
	match op:
		"pyramid_setitem":
			set_var("VAR_0x8000", _eval("ITEM_HYPER_POTION"))
			set_var("VAR_0x8001", 1)
		"pyramid_getlocation":
			set_var("VAR_RESULT", _eval("PYRAMID_LOCATION_FLOOR"))
		"pyramid_setprize":
			_fac_set("PYRAMID_DATA_PRIZE", _eval("ITEM_NUGGET"))
		"pyramid_updatelight", "pyramid_clearhelditems", "pyramid_settrainers", "pyramid_resetparty", "pyramid_seedfloor", "pyramid_showhint", "pyramid_setfloorpal", "pyramid_hideitem":
			pass
		_:
			return false
	return true


func _hook_tent(kind: String, op: String, c: Array) -> bool:
	var prize_item := "ITEM_FULL_HEAL"
	if kind == "verdanturftent":
		prize_item = "ITEM_NEST_BALL"
	elif kind == "fallarbortent":
		prize_item = "ITEM_HYPER_POTION"
	var pkey := "TENT_PRIZE:" + kind
	var rest := op.substr((kind + "_").length())
	match rest:
		"getprize":
			set_var("VAR_RESULT", _fac_get(pkey, 0))
		"setrandomprize":
			_fac_set(pkey, _eval(prize_item))
		"giveprize":
			var prize_val := _fac_get(pkey, 0)
			var prize_name := symbol_name(prize_val)
			if prize_val != 0 and prize_name != "":
				if _add_item(prize_name, 1):
					last_item = prize_name
					_emit_log({"kind": "item", "text": "获得 %s ×1" % _item_display(prize_name), "item": prize_name, "qty": 1})
					_fac_set(pkey, 0)
					set_var("VAR_RESULT", 1)
				else:
					set_var("VAR_RESULT", 0)
			else:
				set_var("VAR_RESULT", 0)
		"getopponentintro":
			runtime_text = "Let's battle!"
		"getopponentname":
			_buffer_string("STR_VAR_1", _opponent_display())
		"generateopponentmons", "swapmons", "rentmons", "generaterentalmons":
			pass
		_:
			return false
	return true


func _hook_tent_extra(kind: String, op: String, c: Array) -> bool:
	var rest := op.substr((kind + "_").length())
	match rest:
		"getopponentintro":
			runtime_text = "Let's battle!"
		_:
			return false
	return true


# ---- 训练家山丘（trainerhill_*） ----

func _hook_trainerhill(op: String, c: Array) -> bool:
	var hstate := _aux_dict("trainer_hill")
	match op:
		"trainerhill_getownerstate":
			var owner_res := 0
			if bool(hstate.get("spoke", false)):
				owner_res += 1
			if bool(hstate.get("received_prize", false)) and bool(hstate.get("checked_final", false)):
				owner_res += 1
			hstate["spoke"] = true
			set_var("VAR_RESULT", owner_res)
		"trainerhill_giveprize":
			if bool(hstate.get("received_prize", false)):
				set_var("VAR_RESULT", 2)
			else:
				var hill_prize := "ITEM_RARE_CANDY"
				if _add_item(hill_prize, 1):
					last_item = hill_prize
					hstate["received_prize"] = true
					_buffer_string("STR_VAR_2", _item_display(hill_prize))
					set_var("VAR_RESULT", 0)
					_emit_log({"kind": "info", "text": "领取训练家山丘奖励"})
				else:
					set_var("VAR_RESULT", 1)
		"trainerhill_finaltime":
			if bool(hstate.get("checked_final", false)):
				set_var("VAR_RESULT", 2)
			else:
				hstate["checked_final"] = true
				set_var("VAR_RESULT", 0)
		"trainerhill_resumetimer":
			pass
		"trainerhill_lost":
			hstate["has_lost"] = true
		"trainerhill_getstatus":
			if bool(hstate.get("has_lost", false)):
				hstate["has_lost"] = false
				set_var("VAR_RESULT", _eval("TRAINER_HILL_PLAYER_STATUS_LOST"))
			else:
				set_var("VAR_RESULT", _eval("TRAINER_HILL_PLAYER_STATUS_NORMAL"))
		"trainerhill_gettime":
			_buffer_string("STR_VAR_1", "00")
			_buffer_string("STR_VAR_2", "00")
			_buffer_string("STR_VAR_3", "00")
		"trainerhill_getusingereader":
			set_var("VAR_RESULT", 0)
		"trainerhill_inchallenge":
			set_var("VAR_RESULT", 1 if bool(hstate.get("in_challenge", false)) else 0)
		"trainerhill_postbattletext":
			runtime_text = "Trainer Hill post-battle message."
		"trainerhill_settrainerflags":
			hstate["trainer_flags"] = true
		"trainerhill_setsaved":
			hstate["saved"] = true
		"trainerhill_clearsaved":
			hstate["saved"] = false
		"trainerhill_getwon":
			set_var("VAR_RESULT", 1 if bool(hstate.get("won", true)) else 0)
		_:
			return false
	return true


# ---- 学徒（apprentice_*） ----

func _apprentice_buff_text(key: String) -> String:
	var astate := _aux_dict("apprentice")
	match key:
		"APPRENTICE_BUFF_SPECIES1", "APPRENTICE_BUFF_SPECIES3":
			return "TREECKO"
		"APPRENTICE_BUFF_SPECIES2":
			return "TORCHIC"
		"APPRENTICE_BUFF_MOVE1":
			return "POUND"
		"APPRENTICE_BUFF_MOVE2":
			return "GROWL"
		"APPRENTICE_BUFF_ITEM":
			return "POTION"
		"APPRENTICE_BUFF_NAME":
			return "APPRENTICE"
		"APPRENTICE_BUFF_LEVEL":
			return "LV 50" if int(astate.get("lvlmode", 1)) == 1 else "OPEN LEVEL"
		"APPRENTICE_BUFF_WIN_SPEECH":
			return "I won! That was a great battle!"
		"APPRENTICE_BUFF_LEAD_MON_SPECIES":
			return "TREECKO"
	return key.replace("APPRENTICE_BUFF_", "").capitalize()


func _apprentice_msg_text(which: String) -> String:
	match which:
		"APPRENTICE_MSG_PLEASE_TEACH":
			return "Please teach me how to battle!"
		"APPRENTICE_MSG_REJECT":
			return "No way! Please teach me anyway!"
		"APPRENTICE_MSG_WHICH_LVL_MODE":
			return "Which level mode should I battle in?"
		"APPRENTICE_MSG_THANKS_LVL_MODE":
			return "Thanks! I'll do my best!"
		"APPRENTICE_MSG_WHICH_MON":
			return "Which Pokémon should I use?"
		"APPRENTICE_MSG_THANKS_MON":
			return "Got it! I'll use that Pokémon."
		"APPRENTICE_MSG_WHICH_MOVE":
			return "Which move should I use?"
		"APPRENTICE_MSG_THANKS_MOVE":
			return "Understood! I'll use that move."
		"APPRENTICE_MSG_WHICH_MON_FIRST":
			return "Which Pokémon should I lead with?"
		"APPRENTICE_MSG_THANKS_MON_FIRST":
			return "Got it! I'll lead with that one."
		"APPRENTICE_MSG_WHAT_HELD_ITEM":
			return "What held item should I use?"
		"APPRENTICE_MSG_THANKS_HELD_ITEM":
			return "Thanks! I'll hold that item."
		"APPRENTICE_MSG_HOLD_NOTHING":
			return "So I should hold nothing?"
		"APPRENTICE_MSG_THANKS_NO_HELD_ITEM":
			return "Okay, I'll hold nothing."
		"APPRENTICE_MSG_ITEM_ALREADY_SUGGESTED":
			return "That item was already suggested for another Pokémon."
		"APPRENTICE_MSG_PICK_WIN_SPEECH":
			return "What should I say when I win?"
		"APPRENTICE_MSG_THANKS_WIN_SPEECH":
			return "Thanks! I'll say that!"
	return "（学徒：%s）" % which


func _hook_apprentice(op: String, c: Array) -> bool:
	var astate := _aux_dict("apprentice")
	match op:
		"apprentice_gavelvlmode":
			set_var("VAR_RESULT", 1 if bool(astate.get("lvlmode_given", false)) else 0)
		"apprentice_setlvlmode":
			astate["lvlmode"] = _value(_arg(c, 1, "0")) + 1
			astate["lvlmode_given"] = true
		"apprentice_getquestion":
			if int(astate.get("questions_answered", 0)) < 3:
				set_var("VAR_RESULT", _eval("APPRENTICE_QUESTION_WHICH_MON"))
			else:
				set_var("VAR_RESULT", _eval("APPRENTICE_QUESTION_WHAT_ITEM"))
		"apprentice_initquestion":
			astate["question"] = _arg(c, 1, "")
			astate["question_active"] = true
		"apprentice_freequestion":
			astate["question_active"] = false
		"apprentice_answeredquestion":
			astate["questions_answered"] = int(astate.get("questions_answered", 0)) + 1
		"apprentice_getnumpartymons":
			set_var("VAR_RESULT", int(astate.get("questions_answered", 0)))
		"apprentice_shufflespecies":
			astate["species_shuffled"] = true
		"apprentice_randomizequestions":
			astate["questions_randomized"] = true
		"apprentice_setgfx":
			astate["gfx_set"] = true
		"apprentice_setleadmon":
			astate["lead_mon"] = _value(_arg(c, 1, "0"))
		"apprentice_setmove":
			astate["selected_move"] = get_var("VAR_0x8005")
		"apprentice_setpartymon":
			astate["party_mon_slot"] = _value(_arg(c, 1, "0"))
		"apprentice_openbag":
			set_var("VAR_RESULT", 0)
		"apprentice_buff":
			var bsv := _norm_strvar(_arg(c, 1))
			var btok := _tok_name(_arg(c, 2))
			_buffer_string(bsv, _apprentice_buff_text(btok))
		"apprentice_msg":
			var which := _tok_name(_arg(c, 2))
			_emit_say_raw(_apprentice_msg_text(which))
		"apprentice_menu":
			var mwhich := _tok_name(_arg(c, 1))
			var labels: Array = []
			match mwhich:
				"APPRENTICE_ASK_YES_NO":
					labels = ["YES", "NO"]
				"APPRENTICE_ASK_WHICH_LEVEL":
					labels = ["LV 50", "OPEN LEVEL"]
				"APPRENTICE_ASK_GIVE":
					labels = ["GIVE", "NO NEED"]
				"APPRENTICE_ASK_2SPECIES":
					labels = [_sv_or("STR_VAR_1", "SPECIES 1"), _sv_or("STR_VAR_2", "SPECIES 2")]
				"APPRENTICE_ASK_3SPECIES":
					labels = [_sv_or("STR_VAR_1", "SPECIES 1"), _sv_or("STR_VAR_2", "SPECIES 2"), _sv_or("STR_VAR_3", "SPECIES 3")]
				"APPRENTICE_ASK_MOVES":
					labels = [_sv_or("STR_VAR_1", "MOVE 1"), _sv_or("STR_VAR_2", "MOVE 2")]
				_:
					set_var("VAR_RESULT", 0)
					return true
			var mopts: Array = []
			for i in labels.size():
				mopts.append({"text": _format_text(str(labels[i])), "value": i})
			_request_input("multichoice", mopts, "VAR_RESULT", mwhich)
		"apprentice_shouldleave", "apprentice_shouldcheckgone":
			set_var("VAR_0x8004", 1)
		"apprentice_shiftsaved", "apprentice_save":
			astate["saved"] = true
		"apprentice_reset":
			aux_state["apprentice"] = {"lvlmode": 1, "lvlmode_given": false, "questions_answered": 0, "lead_mon": 0}
		_:
			return false
	return true


func _sv_or(key: String, fallback: String) -> String:
	var v := str(string_vars.get(key, ""))
	return v if v != "" else fallback


func _exec_compare_branch(is_call: bool, cmp_code: int, c: Array) -> void:
	var args := _positional_args(c)
	var dest := ""
	if args.size() >= 3:
		_do_compare(str(args[0]), str(args[1]))
		dest = str(args[2])
	elif args.size() >= 1:
		# 单参数形式：沿用上一条 compare / checkflag 的比较结果
		dest = str(args[0])
	if dest == "":
		return
	if _cond_holds(cmp_code):
		if is_call:
			_do_call(dest)
		else:
			_goto_label(dest)


func _value_text(tok: String) -> String:
	if _is_var_ref(tok):
		return str(get_var(tok))
	if tok == "":
		return "0"
	if tok.substr(0, 2).to_lower() == "0x" or (tok[0] >= "0" and tok[0] <= "9"):
		return str(_eval(tok))
	return tok


# ---------------------------------------------------------------------------
# 具体动作实现
# ---------------------------------------------------------------------------

func _add_item(key: String, qty: int) -> bool:
	if key == "" or key == "ITEM_NONE" or qty <= 0:
		return false
	if int(bag.get(key, 0)) + qty > MAX_ITEM_COUNT:
		return false
	bag[key] = int(bag.get(key, 0)) + qty
	return true


func _object_key(local_id: String) -> String:
	var lid := local_id.strip_edges()
	if _is_var_ref(lid):
		var v := get_var(lid)
		var by_num := str(v)
		if objects.has(by_num):
			return by_num
		var sym := symbol_name(v)
		if sym != "" and objects.has(sym):
			return sym
		return by_num
	return lid

func _set_object_xy(local_id: String, x: int, y: int) -> void:
	var lid := _object_key(local_id)
	if not objects.has(lid):
		objects[lid] = {"x": x, "y": y, "visible": true, "name": lid}
		objects[lid]["perm_x"] = x
		objects[lid]["perm_y"] = y
	else:
		var obj: Dictionary = objects[lid] as Dictionary
		obj["x"] = x
		obj["y"] = y
		obj["perm_x"] = x
		obj["perm_y"] = y
	if lid == "LOCALID_PLAYER" or lid == "255":
		player_pos = Vector2i(x, y)


func _set_object_visible(op: String, c: Array) -> void:
	match op:
		"showplayer":
			player_visible = true
		"hideplayer":
			player_visible = false
		"addobject", "removeobject", "showobjectat", "hideobjectat":
			var lid := _object_key(_arg(c, 1))
			if not objects.has(lid):
				objects[lid] = {"x": 0, "y": 0, "visible": true, "name": lid}
			var vis_rec: Dictionary = objects[lid] as Dictionary
			vis_rec["visible"] = (op == "addobject" or op == "showobjectat")
			# 原版 RemoveObjectEventByLocalIdAndMap：移除对象时同时置该对象模板的隐藏 flag，
			# 否则离开再进入地图（OnLoad 重建对象）时被移除的 NPC 会重新出现。
			if op == "removeobject":
				var hflag := str(vis_rec.get("flag", "0")).strip_edges()
				if hflag != "" and hflag != "0":
					set_flag(hflag, true)


func _copy_object_xy_to_perm(local_id: String) -> void:
	var lid := _object_key(local_id)
	if lid == "LOCALID_PLAYER" or lid == "255":
		return
	if not objects.has(lid):
		return
	var o: Dictionary = objects[lid] as Dictionary
	o["perm_x"] = int(o.get("x", 0))
	o["perm_y"] = int(o.get("y", 0))


func _facing_from_move(act: String) -> int:
	if act.contains("in_place") or act.begins_with("face"):
		if act.contains("up") or act.contains("north"):
			return DIR_N
		if act.contains("down") or act.contains("south"):
			return DIR_S
		if act.contains("left") or act.contains("west"):
			return DIR_W
		if act.contains("right") or act.contains("east"):
			return DIR_E
	return 0


func _apply_movement(local_id: String, mov_label: String) -> void:
	var lid := _object_key(local_id)
	var steps_list: Array = []
	if custom_movements.has(mov_label):
		steps_list = custom_movements[mov_label] as Array
	else:
		var mrec = (_data["movements"] as Dictionary).get(mov_label)
		if mrec is Dictionary:
			steps_list = (mrec as Dictionary).get("steps", []) as Array
	var is_player := lid == "LOCALID_PLAYER" or lid == "255"
	var ox := 0
	var oy := 0
	if is_player:
		ox = player_pos.x
		oy = player_pos.y
	else:
		if not objects.has(lid):
			objects[lid] = {"x": 0, "y": 0, "visible": true, "name": lid}
		var obj0: Dictionary = objects[lid] as Dictionary
		ox = int(obj0.get("x", 0))
		oy = int(obj0.get("y", 0))
	var obj: Dictionary = {} if is_player else (objects[lid] as Dictionary)
	var walked := 0
	for se in steps_list:
		if not (se is Array):
			continue
		var st := se as Array
		if st.is_empty():
			continue
		var act := str(st[0])
		if act == "set_invisible":
			if not is_player:
				obj["visible"] = false
			continue
		if act == "set_visible":
			if not is_player:
				obj["visible"] = true
			continue
		if act == "face_player" or act == "face_away_player":
			# 原版 MovementAction_FacePlayer_Step0 / FaceAwayPlayer_Step0：
			# GetDirectionToFace(x, y, playerX, playerY) 先比 x 再比 y（旧实现当空操作跳过）
			if not is_player:
				var fpdir := DIR_S
				if ox > player_pos.x:
					fpdir = DIR_W
				elif ox < player_pos.x:
					fpdir = DIR_E
				elif oy > player_pos.y:
					fpdir = DIR_N
				if act == "face_away_player":
					if fpdir == DIR_S:
						fpdir = DIR_N
					elif fpdir == DIR_N:
						fpdir = DIR_S
					elif fpdir == DIR_W:
						fpdir = DIR_E
					else:
						fpdir = DIR_W
				obj["facing"] = fpdir
			continue
		var fdir := _facing_from_move(act)
		if fdir != 0:
			if is_player:
				player_facing = fdir
			else:
				obj["facing"] = fdir
			continue
		if act.contains("in_place") or act.begins_with("face") or act.begins_with("delay") \
				or act.begins_with("lock") or act.begins_with("unlock") or act.begins_with("disable") \
				or act.begins_with("enable") or act.begins_with("set_priority") or act == "step_end":
			continue
		if not (act.begins_with("walk") or act.begins_with("jump") or act.begins_with("slide") or act.begins_with("run")):
			continue
		var dx := 0
		var dy := 0
		if act.contains("northeast"):
			dx = 1; dy = -1
		elif act.contains("northwest"):
			dx = -1; dy = -1
		elif act.contains("southeast"):
			dx = 1; dy = 1
		elif act.contains("southwest"):
			dx = -1; dy = 1
		elif act.contains("_up") or act.ends_with("up"):
			dy = -1
		elif act.contains("_down") or act.ends_with("down"):
			dy = 1
		elif act.contains("_left") or act.ends_with("left"):
			dx = -1
		elif act.contains("_right") or act.ends_with("right"):
			dx = 1
		var mult := 2 if act.contains("jump_2_") else 1
		# NPC 不走进玩家所在格（例如事件屋老人走向楼梯口时玩家已站在该格）
		if not is_player and ox + dx * mult == player_pos.x and oy + dy * mult == player_pos.y:
			continue
		ox += dx * mult
		oy += dy * mult
		walked += 1
	if is_player:
		player_pos = Vector2i(ox, oy)
	else:
		obj["x"] = ox
		obj["y"] = oy
	last_moved_object = lid
	_emit_log({
		"kind": "move", "text": "%s 执行 %s（%d 步）" % [lid, mov_label, steps_list.size()], "target": lid, "movement": mov_label, "steps": steps_list.size(), "moved": walked,
	})

func _trainer_battle(trainer_tok: String, intro_label: String, lose_label: String, event_label: String, resume_after_event: bool = false) -> void:
	var rec := _trainer_record(trainer_tok)
	var display := _trainer_display(trainer_tok)
	battle_requests.append({
		"kind": "trainer", "trainer_id": _trainer_id(trainer_tok), "name": display,
		"class_name": str(rec.get("class_name", "")), "double": bool(rec.get("double_battle", false)),
		"intro": intro_label, "lose": lose_label, "event_script": event_label,
	})
	last_battle_outcome = 1
	set_flag(_trainer_flag_key(trainer_tok), true)
	if intro_label != "":
		_emit_say(intro_label, "trainer")
	var party_desc: Array = []
	var party_species: Array = []
	var members: Array = rec.get("party", []) if rec.get("party", []) is Array else []
	for m in members:
		if m is Dictionary:
			var md := m as Dictionary
			party_desc.append("%s Lv.%d" % [_species_display(str(md.get("species", ""))), int(md.get("level", 0))])
			party_species.append(str(md.get("species", "")))
	var party_text := ", ".join(party_desc)
	if party_text == "":
		party_text = "队伍未知"
	var cls := str(rec.get("class_name", ""))
	if cls == "":
		cls = _trainer_id(trainer_tok).replace("_", " ")
	# 原版 GetTrainerMoneyToGive：胜利奖金入账（护符金币 / 双打 / 职业倍率）
	var prize := 0
	if not rec.is_empty():
		prize = GameSystemsScript.trainer_prize_money(rec, {
			"party": party, "double_battle": bool(rec.get("double_battle", false)),
		})
		money = GameSystemsScript.add_money_capped(money, prize)
		if prize > 0:
			_emit_log({"kind": "money", "text": "训练家奖金 +%d（共 %d）" % [prize, money], "value": prize, "total": money})
	var battle_text := "对战训练家 %s（%s · %s）→ 胜利" % [display, cls, party_text]
	_emit_log({
		"kind": "battle", "text": battle_text, "trainer": trainer_tok, "name": display, "class": cls,
		"party": party_desc, "party_species": party_species, "result": "win", "prize_money": prize,
	})
	if lose_label != "":
		_emit_say(lose_label, "trainer")
	if event_label != "" and _has_script(event_label):
		if resume_after_event:
			# 原版 CONTINUE_SCRIPT：战后先执行训练家回调脚本（如 Lavaridge CheckTrainerScript），
			# 回调 end 后回到 trainerbattle 之后的原脚本继续（PostBattle 对话等）。
			battle_cont_frames.append({"label": current_label, "cmds": current_cmds, "pc": pc})
		_goto_label(event_label)
	elif special_hooks.has("HasPendingTrainerScript") and int((special_hooks["HasPendingTrainerScript"] as Callable).call(self)) != 0 and _has_script("EventScript_TryGetTrainerScript"):
		# 原版战后 gotobeatenscript → EventScript_TryGetTrainerScript：若同时有多名训练家发现玩家，
		# 继续串联下一名训练家的脚本，全部结束后再回到当前脚本的 PostBattle 对话。
		battle_cont_frames.append({"label": current_label, "cmds": current_cmds, "pc": pc})
		_goto_label("EventScript_TryGetTrainerScript")


func _market_items(label: String) -> Array:
	var out: Array = []
	var cmds: Array = []
	if custom_scripts.has(label):
		cmds = custom_scripts[label] as Array
	else:
		var rec = (_data["scripts"] as Dictionary).get(label)
		if rec is Dictionary:
			cmds = (rec as Dictionary).get("cmds", []) as Array
	for c in cmds:
		if c is Array and (c as Array).size() > 1:
			var op := str((c as Array)[0])
			if op in [".2byte", ".short", ".word", "pokemartlistend"]:
				for j in range(1, (c as Array).size()):
					var tok := str((c as Array)[j])
					if tok != "ITEM_NONE" and tok != "0" and not tok.begins_with("."):
						out.append(tok)
	return out


func _call_special(name_raw: String) -> int:
	var result := 0
	var norm := name_raw.strip_edges()
	if norm.begins_with("Special_"):
		norm = norm.substr(8)
	if special_hooks.has(name_raw):
		result = int((special_hooks[name_raw] as Callable).call(self))
	elif special_hooks.has(norm):
		result = int((special_hooks[norm] as Callable).call(self))
	else:
		match norm:
			"HealPlayerParty":
				result = 0
				_emit_log({"kind": "info", "text": "队伍已回复"})
			"CalculatePlayerPartyCount", "GetPlayerPartyCount", "CountPlayerParty":
				result = party.size()
			"GetLeadMonFriendshipScore":
				result = 70 if party.size() > 0 else 0
			"PlayerHasBerries":
				result = 1 if _has_berry() else 0
			"GetPlayerBigGuyGirlString":
				# 原版 field_specials.c: gText_BigGuy "Big guy" / gText_BigGirl "Big girl"
				_buffer_string("STR_VAR_1", "Big guy" if player_gender == "MALE" else "Big girl")
				result = 0
			"GetRivalSonDaughterString":
				# 原版 field_specials.c：男主→对手是女孩(daughter)，女主→对手是男孩(son)
				_buffer_string("STR_VAR_1", "daughter" if player_gender == "MALE" else "son")
				result = 0
			"ShowMapNamePopup":
				result = 0
			"BattleSetup_StartLegendaryBattle", "StartRegiBattle":
				result = 0
				if not wild_battle.is_empty():
					var lsp := str(wild_battle.get("species", "SPECIES_NONE"))
					var llv := int(wild_battle.get("level", 5))
					last_battle_outcome = 1
					battle_requests.append({
						"kind": "wild", "species": lsp, "level": llv,
						"item": str(wild_battle.get("item", "ITEM_NONE")), "method": "legendary",
					})
					_emit_log({"kind": "battle", "wild": true, "text": "野生的 %s（Lv.%d）出现了 → 胜利" % [_species_display(lsp), llv],
						"species": lsp, "level": llv})
			"GetBattleOutcome":
				result = last_battle_outcome if last_battle_outcome != 0 else 1
			"SetSSTidalFlag":
				flags["FLAG_SYS_CRUISE_MODE"] = true
				set_var("VAR_CRUISE_STEP_COUNT", 0)
				result = 0
			"ResetSSTidalFlag":
				flags.erase("FLAG_SYS_CRUISE_MODE")
				set_var("VAR_CRUISE_STEP_COUNT", 0)
				result = 0
			"EnterSafariMode":
				flags["FLAG_SYS_SAFARI_MODE"] = true
				result = 0
			"ExitSafariMode":
				flags.erase("FLAG_SYS_SAFARI_MODE")
				set_var("VAR_SAFARI_ZONE_STATE", 0)
				result = 0
			"CableCarWarp":
				var cc_up := _value("VAR_0x8004") != 0
				var cc_map := "MAP_ROUTE112_CABLE_CAR_STATION" if cc_up else "MAP_MT_CHIMNEY_CABLE_CAR_STATION"
				warp_requests.append({"cmd": "warp", "map": cc_map, "a": "6", "b": "4", "c": "0"})
				_emit_log({"kind": "warp", "map": cc_map, "text": "传送到 %s（6, 4, 0）" % cc_map})
				result = 0
			"CableCar":
				aux_state["cable_car"] = {"active": true, "dir": "up" if _value("VAR_0x8004") != 0 else "down"}
				_emit_log({"kind": "info", "text": "乘坐缆车（%s）" % str((aux_state["cable_car"] as Dictionary)["dir"])})
				result = 0
			"StartWallClock":
				aux_state["wall_clock_open"] = true
				_emit_log({"kind": "clock", "text": "打开挂钟时间设置"})
				result = 0
			"Special_ViewWallClock", "ViewWallClock":
				aux_state["wall_clock_view"] = true
				_emit_log({"kind": "clock", "text": "查看挂钟时间"})
				result = 0
			"SetMysteryEventStatus":
				result = 0
			"GetDaycareState":
				result = int(aux_state.get("daycare_state", 0))
			"ShowPokemonStorageSystemPC", "PlayerPC", "BedroomPC":
				aux_state["pc_open"] = true
				_emit_log({"kind": "info", "text": "打开电脑（宝可梦存储系统）"})
				result = 0
			"DoInGameTradeScene":
				aux_state["trade_scene"] = true
				result = 0
			"Bag_ChooseBerry":
				var chosen_berry := 0
				for bk in bag.keys():
					var bks := str(bk).to_upper()
					if bks.contains("BERRY") and not bks.contains("POKEBLOCK") and int(bag[bk]) > 0:
						chosen_berry = _eval(bks)
						break
				set_var("VAR_ITEM_ID", chosen_berry)
				result = 0
			_:
				result = 0
	special_calls.append({"name": name_raw, "result": result & 0xFFFF, "step": steps})
	if result != 0 or special_hooks.has(name_raw) or special_hooks.has(norm):
		_emit_log({"kind": "special", "text": "%s → %d" % [name_raw, result & 0xFFFF], "name": name_raw, "value": result & 0xFFFF})
	return result & 0xFFFF


# ---------------------------------------------------------------------------
# 调试辅助
# ---------------------------------------------------------------------------

## 最近 n 条指令的字符串形式，用于测试 / 调试面板。
func recent_trace(n: int = 10) -> Array:
	var out: Array = []
	var start: int = max(0, trace.size() - n)
	for i in range(start, trace.size()):
		var t: Dictionary = trace[i] as Dictionary
		var parts: Array = []
		for a in (t.get("args", []) as Array):
			parts.append(str(a))
		out.append("%s:%d %s %s" % [str(t.get("label", "")), int(t.get("pc", 0)) + 1,
			str(t.get("op", "")), ", ".join(parts)])
	return out


func current_instruction() -> String:
	if pc >= 0 and pc < current_cmds.size():
		var c: Array = current_cmds[pc] as Array
		return " ".join(c)
	return ""


func state_summary() -> Dictionary:
	return {
		"status": status, "end_reason": end_reason, "steps": steps, "label": current_label, "vars": vars.duplicate(), "flags": flags.keys(), "bag": bag.duplicate(), "money": money, "coins": coins, "party": party.duplicate(true), "weather": weather, "player": player_pos, "warp_requests": warp_requests.duplicate(true), "tile_changes": tile_changes.size(), "error": error_message,
	}

extends Control

## 原版地图漫游（pokeemerald 1:1 地图运行时）
## - 地图拼接：当前地图 + 所有 connection 邻居按原版 offset 拼成世界，其余区域用 2×2 border 填充
## - 地图切换：跨连接无缝切换（重新锚定坐标系），warp_events 黑幕淡入淡出切换
## - 分层：按 metatile layerType（NORMAL / COVERED / SPLIT）把底层图集写 BG3/BG2（物件之下）、
##         顶层图集写 BG1（物件之上），与 field_camera.c DrawMetatile 完全一致
## - 空气墙：blockdata 碰撞位 + border 不可通行 + elevation 不匹配 + 方向性阻挡 metatile 行为
## - 事件触发：coord_events trigger（变量==值）、bg_events sign（朝向匹配）、obj 对话脚本，接原版 ScriptVM
## - NPC 放置：object_events 原版精灵/朝向/移动类型（LookAround / Wander / Walk / Rotate / FacePairs 等）

signal closed

const ScriptVM = preload("res://scripts/script_vm.gd")
const PokenavUIScript = preload("res://scripts/pokenav_ui.gd")
const ContestUIScript = preload("res://scripts/contest_ui.gd")
const EasyChatUIScript = preload("res://scripts/easy_chat_ui.gd")
const UnionRoomUIScript = preload("res://scripts/union_room_ui.gd")
const GameSystemsScript = preload("res://scripts/game_systems.gd")
const BattleCalcScript = preload("res://scripts/battle_calc.gd")
const SaveBinaryScript = preload("res://scripts/save_binary.gd")

const TILE := 16
const VIEW_W := 240
const VIEW_H := 160
const CAM_X := 112
const CAM_Y := 80
const FRAME_RATE := 60.0
const C_TEXT := Color(0.11, 0.16, 0.32)
const C_WIN_BG := Color(1, 1, 1, 1)

const DIR_S := 1
const DIR_N := 2
const DIR_W := 3
const DIR_E := 4
const DIR_VEC := {1: Vector2i(0, 1), 2: Vector2i(0, -1), 3: Vector2i(-1, 0), 4: Vector2i(1, 0)}

const LAYER_NORMAL := 0
const LAYER_COVERED := 1
const LAYER_SPLIT := 2

const OVERWORLD_ASSET_DIR := "res://assets/gba/overworld/"
const OVERWORLD_DATA_DIR := "res://data/overworld/"
const FONT_TEX_PATH := "res://assets/gba/intro/birch_speech/gba_font.png"
const FONT_WIDTHS_PATH := "res://assets/gba/intro/birch_speech/gba_font_widths.json"
const CHARMAP_PATH := "res://assets/gba/intro/birch_speech/gba_charmap.json"
const BORDER_TEX_PATH := "res://assets/gba/intro/birch_speech/ui_border.png"
const FONT_CELL := 16
const FONT_GLYPH_H := 15
const DLG_RECT := Rect2(0, 112, 240, 48)
const DLG_TEXT_X := 16
const DLG_TEXT_Y := 120
const DLG_LINE_H := 15
# ---- 训练家卡（TRAINER CARD / 玩家信息，原版 src/trainer_card.c）----
const TRAINER_CARD_DIR := "res://assets/gba/overworld/trainer_card/"
const TRAINER_FRONT_DIR := "res://assets/gba/battle/trainers/front/"
const TC_FLIP_Y := 77                  # CARD_FLIP_Y = DISPLAY_HEIGHT / 2 - 3
const TC_FLIP_DOWN_STEP := 7           # Task_AnimateCardFlipDown：每帧 cardTop += 7
const TC_FLIP_UP_STEP := 5             # Task_AnimateCardFlipUp：每帧 cardTop -= 5
const TC_COLON_BLINK := 60             # BlinkTimeColon：>60 帧切换冒号显隐
const TC_C_DARK := Color(98.0 / 255.0, 98.0 / 255.0, 98.0 / 255.0, 1.0)
const TC_C_LIGHT := Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0, 1.0)
const TC_C_RED := Color(230.0 / 255.0, 8.0 / 255.0, 8.0 / 255.0, 1.0)
const TC_C_LIGHT_RED := Color(255.0 / 255.0, 189.0 / 255.0, 115.0 / 255.0, 1.0)
const TC_POKEBLOCK_CODES: Array = [0x55, 0x56, 0x57, 0x58, 0x59]  # {POKEBLOCK} 5 字形连字

# ---- 可配置 ----
var start_map_name: String = "LittlerootTown"
var start_x: int = -1
var start_y: int = -1
var start_dir: int = DIR_S
var player_gender: String = "MALE"
var player_name: String = "BRENDAN"
var change_scene_on_close: bool = true
var return_scene_path: String = "res://scenes/main.tscn"
const BATTLE_SCENE_PATH := "res://scenes/battle.tscn"
var _battle_entered: bool = false
var use_input: bool = true
var run_map_scripts: bool = true
var debug_overlay: bool = false
# 野生精灵模式开关：visible = 明雷（地图上可见，按 A 交互）；hidden = 暗雷（原版：隐藏实体，走遇敌格按概率随机遇敌）
var wild_mode: String = "visible"
var door_animation_enabled: bool = true    # 门开合进场动画开关（测试可关闭以走旧版直接淡出）
# 遇敌修正状态：自行车 / 香水（笛 + 喷雾）/ 首宠（特性 + 携带物）
var player_bike: String = "none"        # "none" / "mach" / "acro"（Mach / Acro Bike：遇敌率 ×80%）
var player_party: Array = []            # 队伍（首宠特性 / 携带 CLEANSE_TAG；与 ScriptVM.party 同步）
var current_weather: String = ""        # 如 "WEATHER_SANDSTORM"（Sand Veil 沙暴时遇敌率 ÷2）

# 玩法状态：冲浪 / 钓鱼 / 跳台 / 强制位移
var surfing: bool = false               # 是否在冲浪（原版 PLAYER_AVATAR_FLAG_SURFING）
var surf_mon: String = ""                # 冲浪坐骑物种（SPECIES_*），空则自动从队伍挑水属性
var fishing_rod: String = "old_rod"      # 当前钓竿："old_rod" / "good_rod" / "super_rod"
var _fishing: Dictionary = {}            # {active,phase,timer,rounds,min_rounds,msg,msg_t,rod,result}
var _fishing_rolls: Array = []           # 测试用固定随机序列
var _jump: Dictionary = {}               # {active,dir,from,to,prog,dur} 2 格跳跃动画
var _forced_dir: int = 0                # MB_WALK_* / MB_SLIDE_* 当前强制方向（0=无）
var _forced_slide: bool = false          # MB_SLIDE_*（冰面滑行，速度更快、禁用动画）

# 碎岩（原版 MovementAction_RockSmashBreak / RockSmashWildEncounter）
var player_has_rock_smash: bool = true   # 是否学会碎岩（演示默认可用；可由 set_has_rock_smash 关闭）
var _rock_smash: Dictionary = {}         # {active, npc_index, tile, phase, timer, result}
var _rock_smash_rolls: Array = []        # 测试用固定随机序列

# 门开合进场动画（原版 field_door.c / Task_AnimateDoor）
var _door_anim: Dictionary = {}          # {active, mode(open/close), tile, style, frame, timer}
var _door_close_on_enter: bool = false   # 落在门格上后需要播放关门动画
var _doors: Dictionary = {}              # doors.json 文档
var _door_by_mt: Dictionary = {}         # metatile(str) -> 门样式名
var _door_tex_cache: Dictionary = {}      # 样式名 -> Texture2D

# ---- 新游戏开场（原版 field_special_scene.c / LittlerootTown 开场脚本）----
# 原版 ExecuteTruckSequence：黑幕 90 帧 → 卡车行驶抖动（箱子跳 + 相机颠簸）150 帧后淡入
# → 继续抖动 300 帧 → 刹车（Task_Truck2/3 相机横移 19 项 × 6 帧）→ 90 帧卸载 → 120 帧后开门（换 ExitLight 图块）。
const TRUCK_BOX_BASE_OFFSETS := {
	"LOCALID_TRUCK_BOX_TOP": Vector2(3, 3),
	"LOCALID_TRUCK_BOX_BOTTOM_L": Vector2(0, -3),
	"LOCALID_TRUCK_BOX_BOTTOM_R": Vector2(-3, 0),
}
const TRUCK_CAM_X_TABLE := [0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 2, 2, 2, 2, 2, -1, -1, -1, 0]
const TRUCK_DOOR_CLOSED := [525, 533, 541]   # InsideOfTruck_DoorClosedFloor_Top/Mid/Bottom
const TRUCK_DOOR_LIGHT := [520, 528, 536]    # InsideOfTruck_ExitLight_Top/Mid/Bottom
# 原版 jump_right（MOVEMENT_ACTION_JUMP_RIGHT / JUMP_TYPE_NORMAL，16 帧 1 格）sJumpY_Normal
const JUMP_HOP_Y := [-2, -4, -6, -8, -9, -10, -10, -10, -9, -8, -6, -5, -3, -2, 0, 0]
const INTRO_CUT_WALK_FRAMES := 16            # 正常速度走 1 格 16 帧（1px/帧）
var _truck_seq: Dictionary = {}              # 卡车坐车动画状态机 {phase,t,...}
var _cam_pan: Vector2 = Vector2.ZERO         # 原版 SetCameraPanning 像素偏移（叠加到相机）
var _truck_box_off: Dictionary = {}          # 卡车箱子 local_id -> 像素偏移（SetObjectEventSpritePos）
var _intro_cut: Dictionary = {}              # 未白镇下车 → 妈妈出门对话 → 一起进屋 过场状态机
var _movein_cut: Dictionary = {}             # 进屋 1F 门口（原版 EnterHouseMovingIn）逐帧过场状态机

# ---- 数据 ----
var _maps_by_id: Dictionary = {}
var _map_cache: Dictionary = {}
var _attrs: Dictionary = {}
var _behaviors: Dictionary = {}       # name -> id
var _beh_rev: Dictionary = {}         # id -> name
var _sprite_index: Dictionary = {}
var _sprite_fallback: String = "OBJ_EVENT_GFX_BOY_1"
var _gfx_ids: Dictionary = {}
var _gfx_rev: Dictionary = {}
var _metatile_labels: Dictionary = {}   # METATILE_* -> 编号（data/metatile_labels.json）
var _tile_overrides: Dictionary = {}    # map_name -> {tile_index: {"mt": int, "coll": int}}
var _tile_applied: int = 0              # 已消费的 _vm.tile_changes 数量
var _tile_gen_seen: int = 0             # 已消费的 VM tile_change_gen（跨 reset 重置游标）
var _obj_state: Dictionary = {}          # 当前地图对象持久覆盖（local_id/编号 -> x/y/perm/facing/movement_type/visible）
var _step_callback: String = ""          # 原版 SetStepCallback 持久步进回调（STEP_CB_*）
var _rot_gen_seen: int = 0               # 旋转地块事件游标所属 VM 代次
var _rot_applied: int = 0                # 已消费的 rotating_events 数量
var _rot_saved: Array = []               # 旋转地块机关保存的物件记录 [{idx, prev}]
var _rot_is_trick: bool = false           # 当前旋转地块机关是否解密小屋版
var _gate_ready: bool = false            # Fortree 旋转门机关是否已初始化
var _gate_orientations: Array = []       # 8 个旋转门朝向（0/1/2/3 = 0/90/180/270）
var _gate_anims: Dictionary = {}         # 门旋转动画 {idx: {from, dir, t}}
var _soot_ice: Dictionary = {}           # 琉璃冰面步进状态机
var _trainer_ret_scripts: int = 0        # 原版 sNoOfPossibleTrainerRetScripts（同时发现玩家的训练家数）
var _pending_chain_scripts: Array = []   # 连续训练家脚本（gotobeatenscript）待执行标签
var _gym_last_switch_tile: Vector2i = Vector2i(-1, -1)
var _tex_cache: Dictionary = {}
var _wild_lookup: Dictionary = {}      # 地图名 -> {map_id, spawns, stats...}
var _wild_tables: Dictionary = {}      # MAP_ID -> 原版遇敌表
var _wild_doc: Dictionary = {}
var _tables: Dictionary = {}
var _tables_loaded: bool = false

# ---- 字体 ----
var _font_tex: Texture2D = null
var _border_tex: Texture2D = null
var _font_widths: Array = []
var _charmap: Dictionary = {}

# ---- 世界 ----
var _cur_name: String = ""
var _cur_data: Dictionary = {}
var _cur_primary: String = ""
var _cur_secondary: String = ""
var _cur_atlas_key: String = ""
var _world_maps: Array = []           # [{name,data,origin,current,tex_b,tex_t,primary,secondary}]
var _neighbors: Dictionary = {}       # dir(int) -> world map entry

# ---- 玩家 ----
var _ptile: Vector2i = Vector2i.ZERO
var _pprog: int = 0
var _pmoving: bool = false
var _pdir: int = DIR_S
var _move_dir: int = DIR_S
var _move_speed: int = 1
var _step_side: int = 0
var _elevation: int = 3
var _held_dir: int = 0
var _running_held: bool = false

# ---- NPC ----
var _npcs: Array = []
var _rng := RandomNumberGenerator.new()
var _wild_entities: Array = []        # 当前地图的可见野生精灵（按原版分布放置）
var _wild_icon_cache: Dictionary = {} # 物种 -> 图标纹理（32×64 两帧 32×32）
var _last_wild_encounter: Dictionary = {}
var _wild_land_ids: Dictionary = {}    # 陆地遇敌格 behavior id 集合（sTileBitAttributes HAS_ENCOUNTERS 且非 SURFABLE）
var _wild_water_ids: Dictionary = {}   # 水面遇敌格 behavior id 集合（HAS_ENCOUNTERS 且 SURFABLE）
var _wild_rates_land: Array = [20, 20, 10, 10, 10, 10, 5, 5, 4, 4, 1, 1]
var _wild_rates_water: Array = [60, 30, 5, 4, 1]
var _wild_immunity_steps: int = 0      # sWildEncounterImmunitySteps（前 4 步免疫）
var _wild_prev_behavior: int = 0       # sPrevMetatileBehavior
var _wild_rng := RandomNumberGenerator.new()
var _wild_rolls: Array = []            # 测试用固定随机序列（为空时用 _wild_rng）
var _mode_toast_text: String = ""
var _mode_toast_t: int = 0
# ---- 存档菜单（F5：Would you like to save the game? YES/NO）----
var _save_menu_active: bool = false
var _save_menu_cursor: int = 0
var _save_result_text: String = ""
var _save_result_frames: int = 0
var _save_target_slot: int = 1
var save_menu_path_override: String = ""   # 测试用：F5 存档菜单写入路径（空=user://saves/save_1.json）
var save_auto_path_override: String = ""   # 测试用：殿堂自动存档写入路径（空=user://saves/save_1.json）
var _encryption_key: int = 0               # 原版 SaveBlock2.encryptionKey（加密字段 XOR 密钥，随地图/战斗轮换）
var save_companion_sav: bool = true          # 存档时同步导出原版 128 KiB .sav 卡带文件（同名 .sav）
var auto_save_on_hof: bool = true          # 真实运行（change_scene_on_close）时通关自动存档
var _species_abilities: Dictionary = {} # SPECIES_* -> [特性名...]
var _species_types: Dictionary = {}     # SPECIES_* -> [属性名...]
var _species_data_loaded: bool = false

# ---- 淡入淡出 / 切换 ----
var _fade_alpha: float = 1.0
var _fade_mode: String = "in"          # in / out / none
var _fade_timer: int = 0
var _pending_warp: Dictionary = {}
var _warp_grace: bool = false
var _warp_count: int = 0
var _auto_step_dir: int = 0

# ---- 训练家卡（TRAINER CARD / 玩家信息界面）----
var _pv_ui = null
var _contest_ui = null
var _echat_ui = null
var _uroom_ui = null
var _tc_open: bool = false
var _tc_on_back: bool = false
var _tc_flip_phase: int = 0            # 0 静止 / 1 下翻压缩(0→77) / 2 中点换面 / 3 上翻展开(77→0)
var _tc_card_top: int = 0
var _tc_colon_timer: int = 0
var _tc_colon_invisible: bool = false
# 玩家档案（Emerald TrainerCard；缺省值可由 set_trainer_card_stats 注入）
var tc_trainer_id: int = 12345
var player_trainer_id: int = 12345   # 完整 32 位原版 playerTrainerId（低 16 位用于卡面 IDNo / 高 16 位用于 OT/闪光判定）
var tc_play_hours: int = 0
var tc_play_minutes: int = 0
var tc_caught_mons: int = 0
var tc_time_override: bool = false    # 测试注入：忽略 _gs.play_time 直接使用 tc_play_*
var tc_caught_override: bool = false  # 测试注入：忽略图鉴 owned 直接使用 tc_caught_mons
var tc_hof_hours: int = 0
var tc_hof_minutes: int = 0
var tc_hof_seconds: int = 0
var tc_link_wins: int = 0
var tc_link_losses: int = 0
var tc_trades: int = 0
var tc_pokeblocks: int = 0
var tc_contests: int = 0
var tc_frontier_bp: int = 0
var tc_all_hoenn: bool = false
var tc_all_paintings: bool = false
var tc_all_symbols: bool = false

# ---- 脚本 / 对话 ----
var _vm: ScriptVM = null
var _vars: Dictionary = {}
var _flags: Dictionary = {}
var _log_cursor: int = 0
var _script_active: bool = false
var _script_label: String = ""
var _script_kind: String = ""
var _script_target: Dictionary = {}
var _dialog_pages: Array = []
var _dialog_page_idx: int = 0
var _dialog_open: bool = false
var _choice_active: bool = false
var _choice_options: Array = []
var _choice_idx: int = 0
var _vm_waiting_choice: bool = false
var _vm_waiting_special: bool = false
# ---- 挂钟设置 / 查看界面（原版 src/wallclock.c）----
var _wall_clock_open: bool = false
var _wall_clock_mode: String = "set"        # set=首次设置(10:00) / view=查看当前时间
var _wall_clock_gender: String = "MALE"
var _wall_clock_confirm: bool = false       # 设置模式下的「Is this the correct time?」YES/NO
var _wall_clock_confirm_idx: int = 0        # 0=YES 1=NO
var _wall_clock_hours: int = 10
var _wall_clock_minutes: int = 0
var _wall_clock_move_dir: int = 0           # 0 none / 1 backward / 2 forward
var _wall_clock_move_speed: int = 0
var _wall_clock_min_angle: int = 0
var _wall_clock_hour_angle: int = 300
var _wall_clock_period: int = 0             # 0=AM 1=PM
var _wall_clock_pm_angle: int = 45         # PM 指示图标角度（原版 SpriteCB_PMIndicator，0..359）
var _wall_clock_am_angle: int = 90         # AM 指示图标角度（原版 SpriteCB_AMIndicator）
var _wall_clock_pending_kind: String = ""   # 等待打开界面的类型（set/view）
var _pending_after_dialog: String = ""
var _trainers_by_id: Dictionary = {}
var _pending_trainer_battle: Dictionary = {}
var _pending_wild_battle_req: Dictionary = {}
var _battle_resume: Dictionary = {}         # 战前脚本断点（DoSpecialTrainerBattle 等），战后继续执行
var _battle_resume_pending: Dictionary = {}
var _champion_savewarp: bool = false         # 冠军存档点（HallOfFame 的 SetChampionSaveWarp）
# 导入 .sav 时保留的对象事件/模板（逐字段字典数组；兼容旧 base64 字符串）
var _sav_object_events = null
var _sav_object_event_templates = null
var _sav_object_map: String = ""
# 导入 .sav 时保留的 SaveBlock1 其余区段（mapView/TV/新闻/邮件/趋势/竞赛/外部事件/谜之果/神秘礼物/RAM 脚本等）与背包槽位
var _sav_sb1_extras: Dictionary = {}
var _sav_bag_snapshot: Dictionary = {}
# 导入 .sav 时保留的特殊扇区 30/31（逐字段字典；重新存档时原样写回伴随 .sav）
var _sav_trainer_hill_challenge = null
var _sav_recorded_battle = null
var _continue_game_warp: bool = true          # specialSaveWarpFlags.continue_game_warp（原版正常存档为 false）
var _continue_warp_map: String = ""           # SaveBlock1.continueGameWarp：读档时使用的地图/坐标（通关 GameClear 写入自家 2F (4,2)）
var _continue_warp_x: int = 0
var _continue_warp_y: int = 0
var _last_heal_location: String = ""          # setrespawn 记录的最后回复点 HEAL_LOCATION_*
var _trainers_defeated_count: int = 0        # 训练家击败计数（本次运行内累计）
# 初始宝可梦选择层（Route101 的 BirchsBag → special ChooseStarter）
var _starter_select_active: bool = false
var _starter_select_idx: int = 0
var _starter_pending_script: String = ""
var _starter_pending_npc: Dictionary = {}
# ---- 绿宝石系统层（PC / 时钟 / 树果 / 孵蛋 / 方块 / 选美 / 闪光 / 交换 / Safari / 渡轮 / 密语 / 存档） ----
var _gs: Dictionary = {}
var _gs_berries: Dictionary = {}
var _gs_pokemon: Dictionary = {}
var _gs_contest: Dictionary = {}
var _gs_moves: Dictionary = {}
var _ecard_cards: Array = []
var starter_choice: int = -1          # 初始宝可梦选择（0=TREECKO,1=TORCHIC,2=MUDKIP；-1=默认 TREECKO）
var _gs_rng := RandomNumberGenerator.new()
var _gs_minute_acc: int = 0
var _layout_variants: Dictionary = {}
var _layout_applied: String = ""
var _gs_safari_battle: bool = false

var _accum: float = 0.0
var _frame_count: int = 0
var _ready_done: bool = false

# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

func _ready() -> void:
    set_process(true)
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    # 从开场介绍/主界面地图页带入的参数（Engine meta）
    if Engine.has_meta("overworld_start_map"):
        var sm := str(Engine.get_meta("overworld_start_map"))
        Engine.set_meta("overworld_start_map", "")
        if sm != "":
            start_map_name = sm
    if Engine.has_meta("overworld_player_name"):
        var pn := str(Engine.get_meta("overworld_player_name"))
        Engine.set_meta("overworld_player_name", "")
        if pn != "":
            player_name = pn
    if Engine.has_meta("overworld_player_gender"):
        var pg := str(Engine.get_meta("overworld_player_gender"))
        Engine.set_meta("overworld_player_gender", "")
        if pg != "":
            player_gender = pg
    if Engine.has_meta("overworld_trainer_id"):
        player_trainer_id = int(Engine.get_meta("overworld_trainer_id"))
        Engine.remove_meta("overworld_trainer_id")
        tc_trainer_id = player_trainer_id & 0xFFFF
    _load_static_data()
    _wild_rng.randomize()
    _load_font()
    _pv_ui = PokenavUIScript.new()
    _pv_ui.setup(self)
    _contest_ui = ContestUIScript.new()
    _contest_ui.setup(self)
    _echat_ui = EasyChatUIScript.new()
    _echat_ui.setup(self)
    _uroom_ui = UnionRoomUIScript.new()
    _uroom_ui.setup(self)
    _vm = ScriptVM.new()
    _vm.player_gender = player_gender
    _vm.sync_rival_name()
    _vm.player_name = player_name
    _vm.player_trainer_id = player_trainer_id
    # 战斗 / 场景切换前保存的剧情变量、标志、背包与金钱（由 _enter_battle 写入）
    if Engine.has_meta("overworld_vars") and Engine.get_meta("overworld_vars") is Dictionary:
        _vars = (Engine.get_meta("overworld_vars") as Dictionary).duplicate(true)
        Engine.remove_meta("overworld_vars")
    if Engine.has_meta("overworld_flags") and Engine.get_meta("overworld_flags") is Dictionary:
        _flags = (Engine.get_meta("overworld_flags") as Dictionary).duplicate(true)
        Engine.remove_meta("overworld_flags")
    if Engine.has_meta("overworld_bag") and Engine.get_meta("overworld_bag") is Dictionary:
        _vm.bag = (Engine.get_meta("overworld_bag") as Dictionary).duplicate(true)
        Engine.remove_meta("overworld_bag")
    if Engine.has_meta("overworld_money"):
        _vm.money = int(Engine.get_meta("overworld_money"))
        Engine.remove_meta("overworld_money")
    _vm.vars = _vars.duplicate(true)
    _vm.flags = _flags.duplicate(true)
    _init_game_systems()
    _bind_gs_hooks()
    # 从战斗返回：恢复队伍 / 位置（战斗结果由 battle.gd 写入 Engine meta）
    var br: Dictionary = {}
    if Engine.has_meta("battle_result"):
        br = Engine.get_meta("battle_result") as Dictionary
        Engine.set_meta("battle_result", {})
    if not br.is_empty():
        if br.has("party") and (br["party"] is Array):
            set_player_party(br["party"] as Array)
            _vm.party = player_party.duplicate(true)
        if br.has("safari_outcome"):
            GameSystemsScript.safari_battle_result(_gs, str(br["safari_outcome"]))
            if br.has("safari_balls_left"):
                (_gs["safari"] as Dictionary)["balls"] = int(br["safari_balls_left"])
        if Engine.has_meta("battle_result_gs"):
            _gs = GameSystemsScript.normalize_state(Engine.get_meta("battle_result_gs"))
            Engine.set_meta("battle_result_gs", {})
            _pdx_bind_gs_maps()
        # 野生 / 定点捕捉成功：队伍满时送入 PC，并登记图鉴（seen + owned）
        if br.has("caught_mon") and br["caught_mon"] is Dictionary:
            var cmon: Dictionary = (br["caught_mon"] as Dictionary).duplicate(true)
            _apply_obtained_mon(cmon, {
                "in_party": bool(br.get("caught_in_party", false)),
                "already_added": bool(br.get("caught_in_party", false)),
                "count_caught": true,
            })
        # e 卡训练家战：统计次数 / 胜场 / 回合（原版在神秘事件屋与访客训练家对战）
        if bool(br.get("ecard", false)):
            _record_ecard_battle(br)
        var rmap := str(br.get("return_map", ""))
        if rmap != "":
            start_map_name = rmap
    # 正常新游戏链路（标题 → Birch 开场 → 主世界）：按原版 NewGameInitData 初始化档案
    if Engine.has_meta("overworld_new_game"):
        var ngv = Engine.get_meta("overworld_new_game")
        Engine.remove_meta("overworld_new_game")
        var ngopts: Dictionary = {}
        if ngv is Dictionary:
            ngopts = (ngv as Dictionary).duplicate(true)
        if not ngopts.has("map"):
            ngopts["map"] = start_map_name if start_map_name != "" else "InsideOfTruck"
        start_map_name = ""
        _ready_done = true
        system_new_game(ngopts)
        return
    # 主菜单 CONTINUE：从存档读取并落到存档地图 / 坐标（标题→主菜单→overworld）
    if Engine.has_meta("overworld_load_save"):
        var lsv = Engine.get_meta("overworld_load_save")
        Engine.remove_meta("overworld_load_save")
        var lslot := 1
        var lpath := ""
        if lsv is Dictionary:
            lslot = int((lsv as Dictionary).get("slot", 1))
            lpath = str((lsv as Dictionary).get("path", ""))
        start_map_name = ""
        _ready_done = true
        system_load_game(lslot, lpath, true)
        return
    if start_map_name != "":
        var ropts := {}
        if not br.is_empty():
            ropts = {"x": int(br.get("return_x", -1)), "y": int(br.get("return_y", -1)), "dir": int(br.get("return_dir", 1))}
            if int(br.get("return_x", -1)) < 0 or int(br.get("return_y", -1)) < 0:
                ropts = {}
        start_map(start_map_name, ropts)
    # 初始战斗（ChooseStarter 后的第一战）结束后继续执行脚本里的传送（前往研究所）
    if Engine.has_meta("overworld_post_battle_warp"):
        var pw = Engine.get_meta("overworld_post_battle_warp")
        Engine.remove_meta("overworld_post_battle_warp")
        if pw is Dictionary and not (pw as Dictionary).is_empty() and _ready_done == false:
            _apply_vm_warp(pw as Dictionary)
    # 脚本中途触发的战斗（e 卡访客的 DoSpecialTrainerBattle 等）：恢复战前 VM 断点并从下一条指令继续
    if Engine.has_meta("overworld_battle_resume"):
        var brr = Engine.get_meta("overworld_battle_resume")
        Engine.remove_meta("overworld_battle_resume")
        if brr is Dictionary and not (brr as Dictionary).is_empty():
            _battle_resume_pending = (brr as Dictionary).duplicate(true)
    if not _battle_resume_pending.is_empty() and _ready_done == false:
        var brp := _battle_resume_pending
        _battle_resume_pending = {}
        _resume_battle_script(brp, br)
    _ready_done = true

func _load_static_data() -> void:
    var idx = _read_json("res://data/maps_index.json")
    for e in idx.get("maps", []):
        if e is Dictionary:
            _maps_by_id[str(e.get("id", ""))] = e
    _attrs = _read_json(OVERWORLD_DATA_DIR + "attributes.json")
    _behaviors = _attrs.get("behaviors", {})
    for k in _behaviors.keys():
        _beh_rev[int(_behaviors[k])] = str(k)
    var sp = _read_json(OVERWORLD_DATA_DIR + "sprites.json")
    _sprite_index = sp.get("sprites", {})
    _sprite_fallback = str(sp.get("fallback", "OBJ_EVENT_GFX_BOY_1"))
    _gfx_ids = _read_json(OVERWORLD_DATA_DIR + "gfx_ids.json")
    for k in _gfx_ids.keys():
        _gfx_rev[int(_gfx_ids[k])] = str(k)
    _metatile_labels = _read_json("res://data/metatile_labels.json")
    _wild_doc = _read_json(OVERWORLD_DATA_DIR + "wild_spawns.json")
    _wild_lookup = _wild_doc.get("maps", {})
    var et: Dictionary = _wild_doc.get("encounter_tiles", {})
    for v in et.get("land", []):
        _wild_land_ids[int(v)] = true
    for v2 in et.get("water", []):
        _wild_water_ids[int(v2)] = true
    var wr: Dictionary = _wild_doc.get("rates", {})
    if wr.has("land_mons"):
        _wild_rates_land = (wr["land_mons"] as Array).duplicate()
    if wr.has("water_mons"):
        _wild_rates_water = (wr["water_mons"] as Array).duplicate()
    var we = _read_json("res://data/wild_encounters.json")
    if we is Dictionary:
        _wild_tables = we.get("maps", {})
    var trdoc = _read_json("res://data/trainers.json")
    if trdoc is Dictionary and trdoc.get("trainers", []) is Array:
        for trec in trdoc.get("trainers", []):
            if trec is Dictionary:
                _trainers_by_id[str((trec as Dictionary).get("id", ""))] = trec
    var lv = _read_json("res://data/layout_variants.json")
    if lv is Dictionary and lv.get("layouts", null) is Dictionary:
        _layout_variants = lv["layouts"] as Dictionary
    _doors = _read_json(OVERWORLD_DATA_DIR + "doors.json")
    _door_by_mt = _doors.get("by_metatile", {})

func _load_font() -> void:
    if ResourceLoader.exists(FONT_TEX_PATH):
        _font_tex = load(FONT_TEX_PATH) as Texture2D
    # 窄体字库（领航员/图鉴等共用）：启动即加载，避免图鉴未打开时 narrow 文本为空
    if _pdx_narrow_tex == null and ResourceLoader.exists(PDX_NARROW_TEX_PATH):
        _pdx_narrow_tex = load(PDX_NARROW_TEX_PATH) as Texture2D
    if _pdx_narrow_widths.is_empty():
        var nw0 = _read_json(PDX_NARROW_WIDTHS_PATH)
        if nw0 is Array:
            _pdx_narrow_widths = nw0
    if ResourceLoader.exists(BORDER_TEX_PATH):
        _border_tex = load(BORDER_TEX_PATH) as Texture2D
    var w = _read_json(FONT_WIDTHS_PATH)
    if w is Array:
        _font_widths = w
    var c = _read_json(CHARMAP_PATH)
    if c is Dictionary:
        _charmap = c

func _read_json(path: String):
    if not FileAccess.file_exists(path):
        return {}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {}
    var txt := f.get_as_text()
    f.close()
    var parsed = JSON.parse_string(txt)
    return parsed if parsed != null else {}

# ---------------------------------------------------------------------------
# 地图加载 / 世界拼接
# ---------------------------------------------------------------------------

func _get_map(map_name: String) -> Dictionary:
    if _map_cache.has(map_name):
        return _map_cache[map_name] as Dictionary
    var entry: Dictionary = _maps_by_id.get("MAP_" + map_name, {})
    if entry.is_empty():
        for id in _maps_by_id.keys():
            if str((_maps_by_id[id] as Dictionary).get("name", "")) == map_name:
                entry = _maps_by_id[id]
                break
    var path := "res://data/" + str(entry.get("file", "maps/" + map_name + ".json"))
    if not FileAccess.file_exists(path):
        path = "res://data/maps/" + map_name + ".json"
    var data = _read_json(path)
    if data is Dictionary and not data.is_empty():
        _map_cache[map_name] = data
        return data
    return {}

func _map_id_to_name(map_id: String) -> String:
    if map_id == "" or map_id == "0" or map_id == "MAP_NONE":
        return ""
    var e: Dictionary = _maps_by_id.get(map_id, {})
    if not e.is_empty():
        return str(e.get("name", ""))
    return map_id.trim_prefix("MAP_")

func _map_name_from_id(map_id: String) -> String:
    return _map_id_to_name(map_id)

func _get_tex(path: String) -> Texture2D:
    if not _tex_cache.has(path):
        _tex_cache[path] = (load(path) as Texture2D) if ResourceLoader.exists(path) else null
    return _tex_cache[path] as Texture2D

func _decorate_map_entry(name: String, data: Dictionary, origin: Vector2i, is_current: bool) -> Dictionary:
    var atlas_key := str(data.get("atlas", ""))
    var tex_b: Texture2D = _get_tex(OVERWORLD_ASSET_DIR + "atlases/" + atlas_key + "_b.png")
    var tex_t: Texture2D = _get_tex(OVERWORLD_ASSET_DIR + "atlases/" + atlas_key + "_t.png")
    return {
        "name": name, "data": data, "origin": origin, "current": is_current,
        "primary": str(data.get("primary", "")), "secondary": str(data.get("secondary", "")),
        "atlas_key": atlas_key, "tex_b": tex_b, "tex_t": tex_t,
        "w": int(data.get("width", 0)), "h": int(data.get("height", 0)),
    }

## 原版 ClearTempFieldEventData：加载/切换地图时清空临时变量 VAR_TEMP_* 与临时旗标 FLAG_TEMP_*
func _clear_temp_event_data() -> void:
    for k in _vars.keys():
        if str(k).begins_with("VAR_TEMP_"):
            _vars.erase(k)
    for k in _flags.keys():
        if str(k).begins_with("FLAG_TEMP_"):
            _flags.erase(k)
    if _vm != null:
        for k in _vm.vars.keys():
            if str(k).begins_with("VAR_TEMP_"):
                _vm.vars.erase(k)
        for k in _vm.flags.keys():
            if str(k).begins_with("FLAG_TEMP_"):
                _vm.flags.erase(k)

## 进入地图时清理机关/覆盖/对象持久状态（原版地图加载重新初始化地图网格与对象模板）
func _reset_gym_map_state(map_name: String) -> void:
    _tile_overrides.erase(map_name)
    _tile_applied = 0
    _obj_state.clear()
    _step_callback = ""
    _soot_ice.clear()
    _gate_ready = false
    _gate_orientations.clear()
    _gate_anims.clear()
    _rot_saved.clear()
    _rot_applied = 0
    _pending_chain_scripts.clear()
    _trainer_ret_scripts = 0
    _gym_last_switch_tile = Vector2i(-1, -1)

func _metatile_id_of(v) -> int:
    if v is int or v is float:
        return int(v)
    var t := str(v).strip_edges()
    if t == "":
        return -1
    if t.is_valid_int():
        return int(t)
    if _metatile_labels.has(t):
        return int(_metatile_labels[t])
    return -1

## 读取当前地图（含已在本次会话内立即生效的覆盖）的 metatile ID
func _gym_tile_id(x: int, y: int) -> int:
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    if x < 0 or y < 0 or x >= w or y >= h:
        return -1
    var idx := y * w + x
    var mts: Array = _cur_data.get("metatiles", []) as Array
    if idx >= mts.size():
        return -1
    return int(mts[idx])

## 道馆机关写 metatile：立即更新覆盖/当前地图数据并同步绘制（同时记录到 VM tile_changes 便于追踪）
func _gym_set_tile(vm, x: int, y: int, label_or_id, impassable: bool) -> bool:
    var mt := _metatile_id_of(label_or_id)
    if mt < 0:
        return false
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    if x < 0 or y < 0 or x >= w or y >= h:
        return false
    if not _tile_overrides.has(_cur_name):
        _tile_overrides[_cur_name] = {}
    var ov: Dictionary = _tile_overrides[_cur_name] as Dictionary
    var idx := y * w + x
    ov[idx] = {"mt": mt, "coll": 1 if impassable else 0}
    var mts: Array = _cur_data.get("metatiles", []) as Array
    var cols: Array = _cur_data.get("collisions", []) as Array
    if idx < mts.size():
        mts[idx] = mt
    if idx < cols.size():
        cols[idx] = 1 if impassable else 0
    if _world_maps.size() > 0:
        (_world_maps[0] as Dictionary)["data"] = _cur_data
    if vm != null:
        vm.tile_changes.append({"x": x, "y": y, "metatile": str(label_or_id), "impassable": impassable})
    queue_redraw()
    return true

func _layout_for_current() -> Dictionary:
    var base: Dictionary = _get_map(_cur_name)
    var def_layout := str(base.get("layout", ""))
    var want := ""
    if _vm != null:
        want = str(_vm.map_layout_index)
    # 始终复制顶层与网格数组，避免道馆机关/临时图块覆盖写回 _map_cache 原始地图数据
    var d: Dictionary = base.duplicate()
    d["metatiles"] = (base.get("metatiles", []) as Array).duplicate()
    d["collisions"] = (base.get("collisions", []) as Array).duplicate()
    d["elevations"] = (base.get("elevations", []) as Array).duplicate()
    if want != "" and want != def_layout:
        var v = _layout_variants.get(want)
        if v is Dictionary:
            var vd: Dictionary = v as Dictionary
            if int(vd.get("width", 0)) == int(base.get("width", 0)) and int(vd.get("height", 0)) == int(base.get("height", 0)):
                d["layout"] = want
                d["metatiles"] = (vd.get("metatiles", []) as Array).duplicate()
                d["collisions"] = (vd.get("collisions", []) as Array).duplicate()
                d["elevations"] = (vd.get("elevations", []) as Array).duplicate()
    var ov = _tile_overrides.get(_cur_name, {})
    if ov is Dictionary and not (ov as Dictionary).is_empty():
        var mts: Array = d.get("metatiles", []) as Array
        var cols: Array = d.get("collisions", []) as Array
        for idx_v in (ov as Dictionary).keys():
            var idx := int(idx_v)
            if idx < 0 or idx >= mts.size():
                continue
            var o: Dictionary = ov[idx] as Dictionary
            mts[idx] = int(o.get("mt", mts[idx]))
            if idx < cols.size():
                cols[idx] = int(o.get("coll", cols[idx]))
        d["metatiles"] = mts
        d["collisions"] = cols
    return d

func _reset_map_layout() -> void:
    _layout_applied = ""
    if _vm != null:
        _vm.map_layout_index = ""
        _vm.aux_state.erase("map_layout")

func _force_refresh_layout() -> void:
    _layout_applied = "__force__"
    _refresh_active_layout()

func _apply_vm_tile_changes() -> bool:
    if _vm == null:
        return false
    if _tile_gen_seen != _vm.tile_change_gen:
        _tile_gen_seen = _vm.tile_change_gen
        _tile_applied = 0
    var changes: Array = _vm.tile_changes
    if _tile_applied > changes.size():
        _tile_applied = 0
    if _tile_applied >= changes.size():
        return false
    if not _tile_overrides.has(_cur_name):
        _tile_overrides[_cur_name] = {}
    var ov: Dictionary = _tile_overrides[_cur_name] as Dictionary
    var w := int(_cur_data.get("width", 0))
    var any := false
    while _tile_applied < changes.size():
        var ch: Dictionary = changes[_tile_applied] as Dictionary
        _tile_applied += 1
        var x := int(ch.get("x", -1))
        var y := int(ch.get("y", -1))
        if x < 0 or y < 0 or x >= w:
            continue
        var idx := y * w + x
        var mname := str(ch.get("metatile", ""))
        var mt := int(_metatile_labels.get(mname, -1))
        if mt < 0 and mname.is_valid_int():
            mt = int(mname)
        if mt < 0:
            continue
        var passable := bool(ch.get("impassable", false))
        ov[idx] = {"mt": mt, "coll": 1 if passable else 0}
        any = true
    if any:
        _cur_data = _layout_for_current()
        if _world_maps.size() > 0:
            (_world_maps[0] as Dictionary)["data"] = _cur_data
        queue_redraw()
    return any

func _tile_set_label(x: int, y: int, label: String, passable: bool = false) -> void:
    if _vm == null:
        return
    _vm.tile_changes.append({"x": x, "y": y, "metatile": label, "impassable": passable})

func _refresh_active_layout() -> void:
    if _vm == null or _cur_name == "":
        return
    var want := str(_vm.map_layout_index)
    if want == _layout_applied:
        return
    _layout_applied = want
    _cur_data = _layout_for_current()
    if _world_maps.size() > 0:
        (_world_maps[0] as Dictionary)["data"] = _cur_data
    queue_redraw()

func _build_world() -> void:
    _world_maps.clear()
    _neighbors.clear()
    _cur_data = _layout_for_current()
    _layout_applied = str(_vm.map_layout_index) if _vm != null else ""
    _cur_primary = str(_cur_data.get("primary", ""))
    _cur_secondary = str(_cur_data.get("secondary", ""))
    _cur_atlas_key = str(_cur_data.get("atlas", ""))
    _world_maps.append(_decorate_map_entry(_cur_name, _cur_data, Vector2i.ZERO, true))
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    for c in _cur_data.get("connections", []):
        if not (c is Dictionary):
            continue
        var dstr := str((c as Dictionary).get("direction", "")).to_lower()
        var dir := 0
        match dstr:
            "up", "north": dir = DIR_N
            "down", "south": dir = DIR_S
            "left", "west": dir = DIR_W
            "right", "east": dir = DIR_E
            _: continue
        var nb_name := _map_id_to_name(str((c as Dictionary).get("map", "")))
        if nb_name == "":
            continue
        var nb_data := _get_map(nb_name)
        if nb_data.is_empty():
            continue
        var nw := int(nb_data.get("width", 0))
        var nh := int(nb_data.get("height", 0))
        var offset := int((c as Dictionary).get("offset", 0))
        var origin := Vector2i.ZERO
        match dir:
            DIR_E: origin = Vector2i(w, offset)
            DIR_W: origin = Vector2i(-nw, offset)
            DIR_S: origin = Vector2i(offset, h)
            DIR_N: origin = Vector2i(offset, -nh)
        var entry := _decorate_map_entry(nb_name, nb_data, origin, false)
        _world_maps.append(entry)
        _neighbors[dir] = entry

## 世界坐标 → 格子信息（当前地图或邻居；都没有则为当前地图 border）
func _cell_at(wx: int, wy: int) -> Dictionary:
    for m in _world_maps:
        var origin: Vector2i = (m as Dictionary)["origin"]
        var lx := wx - origin.x
        var ly := wy - origin.y
        var mw := int((m as Dictionary)["w"])
        var mh := int((m as Dictionary)["h"])
        if lx >= 0 and lx < mw and ly >= 0 and ly < mh:
            var md: Dictionary = (m as Dictionary)["data"]
            var i := ly * mw + lx
            var mt := int((md.get("metatiles", []) as Array)[i])
            var attr := _attr_of(str((m as Dictionary)["primary"]), str((m as Dictionary)["secondary"]), mt)
            return {
                "found": true, "border": false, "map": m, "lx": lx, "ly": ly,
                "mt": mt, "collision": int((md.get("collisions", []) as Array)[i]),
                "elevation": int((md.get("elevations", []) as Array)[i]),
                "behavior": attr[0], "layer": attr[1],
                "wx": wx, "wy": wy,
            }
    # border：按当前地图局部坐标 2×2 循环，metatile 取当前地图 border，属性取主 tileset。
    # 原版 GetBorderBlockAt 的坐标包含 MAP_OFFSET(=7)，((x+1)&1) 落在局部坐标上即 x&1
    # （y 同理）；旧实现多 +1 使 2×2 边界树图块整体错位 1 格，地图四周的树只显示半棵。
    var border: Array = _cur_data.get("border", [])
    var bmt := 0
    if border.size() >= 4:
        var idx := (wx & 1) + ((wy & 1) << 1)
        bmt = int(border[idx])
    var attr_b := _attr_of(_cur_primary, _cur_secondary, bmt)
    return {
        "found": false, "border": true, "map": _world_maps[0] if _world_maps.size() > 0 else {},
        "lx": wx, "ly": wy, "mt": bmt, "collision": 3, "elevation": 0,
        "behavior": attr_b[0], "layer": attr_b[1], "wx": wx, "wy": wy,
    }

func _attr_of(primary: String, secondary: String, mt: int) -> Array:
    var ts: Dictionary = _attrs.get("tilesets", {})
    if mt < 512:
        var p: Dictionary = (ts.get("primary", {}) as Dictionary).get(primary, {})
        var beh: Array = p.get("behavior", [])
        var lay: Array = p.get("layer", [])
        if mt < beh.size():
            return [int(beh[mt]), int(lay[mt])]
    else:
        var sidx := mt - 512
        var s: Dictionary = (ts.get("secondary", {}) as Dictionary).get(secondary, {})
        var beh2: Array = s.get("behavior", [])
        var lay2: Array = s.get("layer", [])
        if sidx >= 0 and sidx < beh2.size():
            return [int(beh2[sidx]), int(lay2[sidx])]
    return [0, 0]

func _beh(name: String) -> int:
    return int(_behaviors.get(name, -1))

func _behavior_name(b: int) -> String:
    return str(_beh_rev.get(b, "MB_%d" % b))

# ---------------------------------------------------------------------------
# 起始 / 地图脚本 / 传送
# ---------------------------------------------------------------------------

func start_map(map_name: String, opts: Dictionary = {}) -> bool:
    var data := _get_map(map_name)
    if data.is_empty():
        return false
    # 原版 DoMapLoadLoop → ResetMirageTowerAndSaveBlockPtrs → MoveSaveBlocks_ResetHeap：
    # 地图加载时生成新 encryptionKey 并重加密（本项目明文在内存，落盘/卡带导出用当前密钥）
    _rotate_encryption_key()
    _cur_name = map_name
    _reset_map_layout()
    _reset_gym_map_state(map_name)
    _truck_seq.clear()
    _cam_pan = Vector2.ZERO
    _truck_box_off.clear()
    _intro_cut.clear()
    _movein_cut.clear()
    _build_world()
    _clear_temp_event_data()
    _rng.seed = int(opts.get("seed", 12345))
    _npcs.clear()
    _script_active = false
    _dialog_open = false
    _choice_active = false
    # 换图/重开时清理挂钟与 special 挂起状态，避免残留界面卡住新地图脚本
    _wall_clock_open = false
    _wall_clock_confirm = false
    _wall_clock_pending_kind = ""
    _vm_waiting_special = false
    if _vm != null:
        _vm.special_wait = ""
    _warp_count = 0
    _fade_mode = "in"
    _fade_alpha = 1.0
    _fade_timer = 0
    if opts.has("x") and opts.has("y"):
        _ptile = Vector2i(int(opts["x"]), int(opts["y"]))
    else:
        _ptile = _find_spawn_tile()
    _pprog = 0
    _pmoving = false
    _pdir = int(opts.get("dir", start_dir))
    # 清理瞬态场地状态（截图/测试切图时避免残留）
    _jump.clear()
    _fishing.clear()
    _rock_smash.clear()
    _door_anim.clear()
    _door_close_on_enter = false
    _forced_dir = 0
    _mode_toast_text = ""
    _mode_toast_t = 0
    var c0 := _cell_at(_ptile.x, _ptile.y)
    _elevation = int(opts.get("elevation", int(c0.get("elevation", 3))))
    _warp_grace = true
    if bool(opts.get("run_scripts", true)) and run_map_scripts:
        _run_map_scripts(map_name, ["MAP_SCRIPT_ON_LOAD", "MAP_SCRIPT_ON_TRANSITION", "MAP_SCRIPT_ON_RESUME"])
        _run_map_script_table(map_name, "MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE")
        _refresh_active_layout()
    _spawn_npcs(true)
    _reset_wild_encounter_state()
    _spawn_wild()
    queue_redraw()
    return true

func _find_spawn_tile() -> Vector2i:
    var w := int(_cur_data.get("width", 1))
    var h := int(_cur_data.get("height", 1))
    var cx := w / 2
    var cy := h / 2
    var warps: Array = _cur_data.get("warp_events", [])
    for radius in range(0, maxi(w, h)):
        for dy in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                if radius > 0 and absi(dx) != radius and absi(dy) != radius:
                    continue
                var x := cx + dx
                var y := cy + dy
                if x < 0 or y < 0 or x >= w or y >= h:
                    continue
                var cell := _cell_at(x, y)
                if int(cell.get("collision", 1)) != 0:
                    continue
                var is_warp := false
                for wp in warps:
                    if int((wp as Dictionary).get("x", -1)) == x and int((wp as Dictionary).get("y", -1)) == y:
                        is_warp = true
                        break
                if is_warp:
                    continue
                var occupied := false
                for oe in _cur_data.get("object_events", []):
                    if int((oe as Dictionary).get("x", -1)) == x and int((oe as Dictionary).get("y", -1)) == y:
                        occupied = true
                        break
                if occupied:
                    continue
                var wild_occupied := false
                for ws in (_wild_lookup.get(_cur_name, {}) as Dictionary).get("spawns", []):
                    if int((ws as Dictionary).get("x", -1)) == x and int((ws as Dictionary).get("y", -1)) == y:
                        wild_occupied = true
                        break
                if wild_occupied:
                    continue
                return Vector2i(x, y)
    return Vector2i(cx, cy)

func _ensure_tables() -> void:
    if _tables_loaded:
        return
    _tables_loaded = true
    var t = _read_json("res://data/scripts/tables.json")
    if t is Dictionary:
        _tables = t.get("tables", {})

func _vm_state_for(map_name: String) -> Dictionary:
    return {
        "map": map_name,
        "vars": _vars.duplicate(true),
        "flags": _flags.duplicate(true),
        "party": player_party.duplicate(true),
        "weather": current_weather,
        "gender": player_gender,
        "player_name": player_name,
        "player_x": _ptile.x,
        "player_y": _ptile.y,
        "player_facing": _pdir,
        "npcs": _npc_state_list(),
        "bag": (_vm.bag.duplicate(true) if _vm != null else {}),
        "money": (int(_vm.money) if _vm != null else 3000),
        "player_trainer_id": player_trainer_id,
        "object_overrides": _obj_state.duplicate(true),
    }

func _npc_state_list() -> Array:
    var out: Array = []
    for npc_v in _npcs:
        var n := npc_v as Dictionary
        out.append({
            "index": int(n.get("index", 0)), "local_id": str(n.get("local_id", "")),
            "x": int(n.get("x", 0)), "y": int(n.get("y", 0)),
            "facing": int(n.get("facing", 1)),
            "movement_type": str(n.get("movement_type", "")),
            "visible": bool(n.get("visible", true)),
        })
    return out

func _sync_vm_state() -> void:
    if _vm == null:
        return
    _apply_vm_tile_changes()
    _vars = _vm.vars.duplicate(true)
    _flags = _vm.flags.duplicate(true)
    player_party = _vm.party.duplicate(true)
    current_weather = str(_vm.weather)
    if _vm.player_pos != Vector2i.ZERO and _vm.player_pos != _ptile:
        _ptile = _vm.player_pos
        # 脚本 applymovement 已同步移动玩家：取消自动步/普通步残留，避免脚本结束后又多走一格
        _pmoving = false
        _pprog = 0
        _auto_step_dir = 0
        _jump.clear()
    if _vm.player_facing != 0:
        _pdir = _vm.player_facing
    if _vm.step_callback != "":
        if _step_callback != _vm.step_callback:
            _step_callback = _vm.step_callback
            _soot_ice.clear()
    _sync_vm_objects_to_npcs()
    _capture_obj_state()
    _apply_vm_rotating_events()

func _sync_vm_objects_to_npcs() -> void:
    if _vm == null or _npcs.is_empty():
        return
    if _vm.current_map != _cur_name:
        return
    _refresh_npc_visibility()
    var objs: Dictionary = _vm.objects
    if objs.is_empty():
        return
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        var keys: Array[String] = [str(int(npc.get("index", 0)) + 1)]
        var lid := str(npc.get("local_id", ""))
        if lid != "":
            keys.push_front(lid)
        for k in keys:
            if objs.has(k) and objs[k] is Dictionary:
                var o := objs[k] as Dictionary
                npc["x"] = int(o.get("x", int(npc.get("x", 0))))
                npc["y"] = int(o.get("y", int(npc.get("y", 0))))
                if o.has("facing"):
                    npc["facing"] = int(o["facing"])
                if o.has("movement_type"):
                    npc["movement_type"] = str(o["movement_type"])
                if not bool(o.get("visible", true)):
                    npc["visible"] = false
                break

func _capture_obj_state() -> void:
    if _vm == null or _vm.current_map != _cur_name:
        return
    for k in _vm.objects.keys():
        var o = _vm.objects[k]
        if not (o is Dictionary):
            continue
        var kk := str(k)
        var rec: Dictionary = {}
        if _obj_state.has(kk) and _obj_state[kk] is Dictionary:
            rec = (_obj_state[kk] as Dictionary).duplicate(true)
        for f in ["x", "y", "perm_x", "perm_y", "facing", "movement_type", "visible"]:
            if (o as Dictionary).has(f):
                rec[f] = (o as Dictionary)[f]
        _obj_state[kk] = rec


func _obj_state_rec(idx: int, local_id: String) -> Dictionary:
    for k in ([str(idx + 1), local_id] if local_id != "" else [str(idx + 1)]):
        if _obj_state.has(k) and _obj_state[k] is Dictionary:
            return _obj_state[k] as Dictionary
    return {}


func _obj_state_put(idx: int, local_id: String, key: String, value) -> void:
    for k in ([str(idx + 1), local_id] if local_id != "" else [str(idx + 1)]):
        if not _obj_state.has(k) or not (_obj_state[k] is Dictionary):
            _obj_state[k] = {}
        (_obj_state[k] as Dictionary)[key] = value


func _npc_by_index(idx: int) -> Dictionary:
    for npc_v in _npcs:
        if int((npc_v as Dictionary).get("index", -1)) == idx:
            return npc_v as Dictionary
    return {}


func _vm_obj_set_pos(idx: int, local_id: String, x: int, y: int) -> void:
    if _vm == null:
        return
    for k in ([str(idx + 1), local_id] if local_id != "" else [str(idx + 1)]):
        if _vm.objects.has(k) and _vm.objects[k] is Dictionary:
            (_vm.objects[k] as Dictionary)["x"] = x
            (_vm.objects[k] as Dictionary)["y"] = y


# ---------------------------------------------------------------------------
# Green/Red 旋转地块机关（MossdeepCity_Gym）事件消费
# ---------------------------------------------------------------------------

func _apply_vm_rotating_events() -> void:
    if _vm == null or _vm.current_map != _cur_name:
        return
    if _rot_gen_seen != _vm.tile_change_gen:
        _rot_gen_seen = _vm.tile_change_gen
        _rot_applied = 0
    var evs = _vm.aux_state.get("rotating_events", [])
    if not (evs is Array):
        return
    if _rot_applied > (evs as Array).size():
        _rot_applied = 0
    while _rot_applied < (evs as Array).size():
        var ev_v = (evs as Array)[_rot_applied]
        _rot_applied += 1
        if not (ev_v is Dictionary):
            continue
        var ev := ev_v as Dictionary
        match str(ev.get("op", "")):
            "init":
                _rot_saved.clear()
                _rot_is_trick = bool(ev.get("trick", false))
            "free":
                _rot_saved.clear()
            "move":
                _rot_puzzle_move_objects(int(ev.get("puzzle", 0)))
            "turn":
                _rot_puzzle_turn_objects()


func _rot_puzzle_move_objects(puzzle: int) -> void:
    if _cur_name != "MossdeepCity_Gym" or _rot_is_trick:
        return
    var objs: Array = _cur_data.get("object_events", []) as Array
    for i in range(objs.size()):
        var oe := objs[i] as Dictionary
        var npc := _npc_by_index(i)
        if npc.is_empty():
            continue
        var x := int(npc.get("x", 0))
        var y := int(npc.get("y", 0))
        var mt := _gym_tile_id(x, y)
        if mt < 592:
            continue
        var rel := mt - 592
        if rel / 8 >= 5 or rel / 8 != puzzle:
            continue
        var ptn := rel % 8
        if ptn >= 4:
            continue
        var dx := 0
        var dy := 0
        match ptn:
            0: dx = 1
            1: dy = 1
            2: dx = -1
            3: dy = -1
        var nx := x + dx
        var ny := y + dy
        var lid := str(npc.get("local_id", oe.get("local_id", "")))
        npc["x"] = nx
        npc["y"] = ny
        _obj_state_put(i, lid, "x", nx)
        _obj_state_put(i, lid, "y", ny)
        _obj_state_put(i, lid, "perm_x", nx)
        _obj_state_put(i, lid, "perm_y", ny)
        _vm_obj_set_pos(i, lid, nx, ny)
        _rot_saved.append({"idx": i, "prev": ptn})
    queue_redraw()


func _rot_puzzle_turn_objects() -> void:
    if _cur_name != "MossdeepCity_Gym" or _rot_is_trick:
        return
    for rec_v in _rot_saved:
        var rec := rec_v as Dictionary
        var i := int(rec.get("idx", -1))
        var prev := int(rec.get("prev", 0))
        var npc := _npc_by_index(i)
        if npc.is_empty():
            continue
        var x := int(npc.get("x", 0))
        var y := int(npc.get("y", 0))
        var mt := _gym_tile_id(x, y)
        if mt < 592:
            continue
        var rel := mt - 592
        if rel / 8 >= 5:
            continue
        var ptn := rel % 8
        if ptn >= 4:
            continue
        var diff := ptn - prev
        var rot := 2 # NONE
        if diff < 0 or diff == 3:
            rot = 1 if diff == -3 else 0
        elif diff > 0 or diff == -3:
            rot = 1
        if rot == 2:
            continue
        var facing := int(npc.get("facing", DIR_S))
        var nf := facing
        if rot == 0: # CCW
            match facing:
                DIR_E: nf = DIR_N
                DIR_S: nf = DIR_E
                DIR_W: nf = DIR_S
                DIR_N: nf = DIR_W
        else: # CW
            match facing:
                DIR_E: nf = DIR_S
                DIR_S: nf = DIR_W
                DIR_W: nf = DIR_N
                DIR_N: nf = DIR_E
        var nmt := _face_movement_type(nf)
        var lid := str(npc.get("local_id", ""))
        npc["facing"] = nf
        npc["movement_type"] = nmt
        _obj_state_put(i, lid, "facing", nf)
        _obj_state_put(i, lid, "movement_type", nmt)
        if _vm != null:
            for k in ([str(i + 1), lid] if lid != "" else [str(i + 1)]):
                if _vm.objects.has(k) and _vm.objects[k] is Dictionary:
                    (_vm.objects[k] as Dictionary)["facing"] = nf
                    (_vm.objects[k] as Dictionary)["movement_type"] = nmt
    queue_redraw()


func _face_movement_type(dir: int) -> String:
    match dir:
        DIR_N: return "MOVEMENT_TYPE_FACE_UP"
        DIR_S: return "MOVEMENT_TYPE_FACE_DOWN"
        DIR_W: return "MOVEMENT_TYPE_FACE_LEFT"
        DIR_E: return "MOVEMENT_TYPE_FACE_RIGHT"
    return "MOVEMENT_TYPE_FACE_DOWN"


# ---------------------------------------------------------------------------
# Fortree 旋转门机关（原版 src/rotating_gate.c）
# ---------------------------------------------------------------------------

const FORTREE_GATES: Array = [
    {"x": 6, "y": 7, "shape": 5, "ori": 1},
    {"x": 9, "y": 15, "shape": 5, "ori": 2},
    {"x": 3, "y": 19, "shape": 5, "ori": 1},
    {"x": 2, "y": 6, "shape": 4, "ori": 1},
    {"x": 9, "y": 12, "shape": 4, "ori": 0},
    {"x": 6, "y": 23, "shape": 4, "ori": 0},
    {"x": 12, "y": 22, "shape": 4, "ori": 0},
    {"x": 6, "y": 3, "shape": 3, "ori": 2},
]

const GATE_ARM_LAYOUT: Array = [
    [1, 0, 1, 0, 0, 0, 0, 0],
    [1, 1, 1, 0, 0, 0, 0, 0],
    [1, 0, 1, 1, 0, 0, 0, 0],
    [1, 1, 1, 1, 0, 0, 0, 0],
    [1, 0, 1, 0, 1, 0, 0, 0],
    [1, 1, 1, 0, 1, 0, 0, 0],
    [1, 0, 1, 1, 1, 0, 0, 0],
    [1, 0, 1, 0, 1, 1, 0, 0],
]

# 原版 GATE_ROT(rotDir, arm, longArm) = (rotDir<<4)|(arm<<1)|longArm
# rotDir: 1=逆时针(ROTATE_ANTICLOCKWISE) 2=顺时针(ROTATE_CLOCKWISE) 255=无
const GATE_ROT_INFO_N: Array = [
    255, 255, 255, 255,
    39, 38, 18, 19,
    255, 255, 255, 255,
    255, 255, 255, 255,
]
const GATE_ROT_INFO_S: Array = [
    255, 255, 255, 255,
    255, 255, 255, 255,
    23, 22, 34, 35,
    255, 255, 255, 255,
]
const GATE_ROT_INFO_W: Array = [
    255, 17, 255, 255,
    255, 16, 255, 255,
    255, 36, 255, 255,
    255, 37, 255, 255,
]
const GATE_ROT_INFO_E: Array = [
    255, 255, 33, 255,
    255, 255, 32, 255,
    255, 255, 20, 255,
    255, 255, 21, 255,
]

const GATE_ARM_POS_CW: Array = [
    Vector2i(0, -1), Vector2i(1, -2), Vector2i(0, 0), Vector2i(1, 0),
    Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(-2, -1),
]
const GATE_ARM_POS_ACW: Array = [
    Vector2i(-1, -1), Vector2i(-1, -2), Vector2i(0, -1), Vector2i(1, -1),
    Vector2i(0, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(-2, 0),
]


func _gate_sync_vars(vm) -> void:
    if vm == null or _gate_orientations.size() < 8:
        return
    for pair in range(4):
        var lo := int(_gate_orientations[pair * 2]) & 0xFF
        var hi := int(_gate_orientations[pair * 2 + 1]) & 0xFF
        vm.set_var("VAR_TEMP_%d" % pair, lo | (hi << 8))
    for pair in range(4):
        _vars["VAR_TEMP_%d" % pair] = int(vm.get_var("VAR_TEMP_%d" % pair))


func _vm_special_rotating_gate_init_puzzle(vm) -> int:
    if _cur_name != "FortreeCity_Gym":
        return 0
    _gate_ready = true
    _gate_orientations.clear()
    for g_v in FORTREE_GATES:
        _gate_orientations.append(int((g_v as Dictionary).get("ori", 0)))
    _gate_anims.clear()
    _gate_sync_vars(vm)
    return 0


func _vm_special_rotating_gate_init_graphics(vm) -> int:
    if _cur_name != "FortreeCity_Gym":
        return 0
    _gate_ready = true
    if _gate_orientations.size() != 8:
        _gate_orientations.clear()
        for g_v in FORTREE_GATES:
            _gate_orientations.append(int((g_v as Dictionary).get("ori", 0)))
    _gate_sync_vars(vm)
    queue_redraw()
    return 0


func _gate_has_arm(gate_idx: int, arm_info: int) -> bool:
    if gate_idx < 0 or gate_idx >= FORTREE_GATES.size() or gate_idx >= _gate_orientations.size():
        return false
    var arm := (arm_info >> 1) & 0x7
    var is_long := arm_info & 1
    var ori := int(_gate_orientations[gate_idx])
    var ao := posmod(arm - ori, 4)
    var shape := int((FORTREE_GATES[gate_idx] as Dictionary).get("shape", 0))
    return int((GATE_ARM_LAYOUT[shape] as Array)[ao * 2 + is_long]) != 0


func _gate_can_rotate(gate_idx: int, rot_dir: int) -> bool:
    if rot_dir != 1 and rot_dir != 2:
        return false
    var arm_pos: Array = GATE_ARM_POS_ACW if rot_dir == 1 else GATE_ARM_POS_CW
    var ori := int(_gate_orientations[gate_idx])
    var g := FORTREE_GATES[gate_idx] as Dictionary
    var gx := int(g.get("x", 0))
    var gy := int(g.get("y", 0))
    var shape := int(g.get("shape", 0))
    var layout: Array = GATE_ARM_LAYOUT[shape] as Array
    for i in range(4):
        for j in range(2):
            if int(layout[2 * i + j]) == 0:
                continue
            var arm_index := 2 * ((ori + i) % 4) + j
            var off: Vector2i = arm_pos[arm_index] as Vector2i
            var cell := _cell_at(gx + off.x, gy + off.y)
            if int(cell.get("collision", 1)) != 0:
                return false
    return true


func _gate_rotate(gate_idx: int, rot_dir: int) -> void:
    var old := int(_gate_orientations[gate_idx])
    # 1=逆时针 orientation-1，2=顺时针 orientation+1
    var cw := rot_dir == 2
    var new_ori := posmod(old + (1 if cw else -1), 4)
    _gate_orientations[gate_idx] = new_ori
    _gate_anims[gate_idx] = {"from": old, "dir": 1 if cw else -1, "t": 0}
    if _vm != null and _cur_name == "FortreeCity_Gym":
        var pair := gate_idx / 2
        var lo := int(_gate_orientations[pair * 2]) & 0xFF
        var hi := int(_gate_orientations[pair * 2 + 1]) & 0xFF
        _vm.set_var("VAR_TEMP_%d" % pair, lo | (hi << 8))
        _vars["VAR_TEMP_%d" % pair] = int(_vm.get_var("VAR_TEMP_%d" % pair))
    queue_redraw()


func _gate_rotation_info(direction: int, cx: int, cy: int) -> int:
    var idx := cy * 4 + cx
    if idx < 0 or idx >= 16:
        return 255
    match direction:
        DIR_N: return int(GATE_ROT_INFO_N[idx])
        DIR_S: return int(GATE_ROT_INFO_S[idx])
        DIR_W: return int(GATE_ROT_INFO_W[idx])
        DIR_E: return int(GATE_ROT_INFO_E[idx])
    return 255


## 原版 CheckForRotatingGatePuzzleCollision：返回 true 表示被门挡住；可旋转时旋转并放行
func _check_rotating_gate_collision(direction: int, dest: Vector2i) -> bool:
    if not _gate_ready or _cur_name != "FortreeCity_Gym" or _gate_orientations.size() != FORTREE_GATES.size():
        return false
    for i in range(FORTREE_GATES.size()):
        var g := FORTREE_GATES[i] as Dictionary
        var gx := int(g.get("x", 0))
        var gy := int(g.get("y", 0))
        if dest.x >= gx - 2 and dest.x <= gx + 1 and dest.y >= gy - 2 and dest.y <= gy + 1:
            var cx := dest.x - gx + 2
            var cy := dest.y - gy + 2
            var info := _gate_rotation_info(direction, cx, cy)
            if info != 255:
                var rot_dir := (info >> 4) & 0xF
                var arm_info := info & 0xF
                if _gate_has_arm(i, arm_info):
                    if _gate_can_rotate(i, rot_dir):
                        _gate_rotate(i, rot_dir)
                        return false
                    return true
    return false


func _check_rotating_gate_collision_static(direction: int, dest: Vector2i) -> bool:
    if not _gate_ready or _cur_name != "FortreeCity_Gym" or _gate_orientations.size() != FORTREE_GATES.size():
        return false
    for i in range(FORTREE_GATES.size()):
        var g := FORTREE_GATES[i] as Dictionary
        var gx := int(g.get("x", 0))
        var gy := int(g.get("y", 0))
        if dest.x >= gx - 2 and dest.x <= gx + 1 and dest.y >= gy - 2 and dest.y <= gy + 1:
            var cx := dest.x - gx + 2
            var cy := dest.y - gy + 2
            var info := _gate_rotation_info(direction, cx, cy)
            if info != 255:
                var rot_dir := (info >> 4) & 0xF
                var arm_info := info & 0xF
                if _gate_has_arm(i, arm_info) and not _gate_can_rotate(i, rot_dir):
                    return true
    return false


# ---------------------------------------------------------------------------
# Mauville / Petalburg / Sootopolis 道馆 special
# ---------------------------------------------------------------------------

const MAUVILLE_SWITCH_COORDS: Array = [Vector2i(0, 15), Vector2i(4, 12), Vector2i(3, 9), Vector2i(8, 9)]

func _ml(name: String) -> int:
    return int(_metatile_labels.get("METATILE_MauvilleGym_" + name, -1))


func _vm_special_mauville_press_switch(vm) -> int:
    var sel := int(vm.get_var("VAR_0x8004"))
    for i in range(MAUVILLE_SWITCH_COORDS.size()):
        var p: Vector2i = MAUVILLE_SWITCH_COORDS[i] as Vector2i
        _gym_set_tile(vm, p.x, p.y, "METATILE_MauvilleGym_PressedSwitch" if i == sel else "METATILE_MauvilleGym_RaisedSwitch", false)
    return 0


func _vm_special_mauville_default_barriers(vm) -> int:
    var gh_on := [_ml("GreenBeamH1_On"), _ml("GreenBeamH2_On"), _ml("GreenBeamH3_On"), _ml("GreenBeamH4_On")]
    var gh_off := [_ml("GreenBeamH1_Off"), _ml("GreenBeamH2_Off"), _ml("GreenBeamH3_Off"), _ml("GreenBeamH4_Off")]
    var rh_on := [_ml("RedBeamH1_On"), _ml("RedBeamH2_On"), _ml("RedBeamH3_On"), _ml("RedBeamH4_On")]
    var rh_off := [_ml("RedBeamH1_Off"), _ml("RedBeamH2_Off"), _ml("RedBeamH3_Off"), _ml("RedBeamH4_Off")]
    var gv1_on := _ml("GreenBeamV1_On")
    var gv2_on := _ml("GreenBeamV2_On")
    var rv1_on := _ml("RedBeamV1_On")
    var rv2_on := _ml("RedBeamV2_On")
    var pb_on := _ml("PoleBottom_On")
    var pb_off := _ml("PoleBottom_Off")
    var pt_on := _ml("PoleTop_On")
    var pt_off := _ml("PoleTop_Off")
    var floor_t := _ml("FloorTile")
    for y in range(5, 17):
        for x in range(0, 9):
            var mt := _gym_tile_id(x, y)
            var handled := true
            if mt == gh_on[0]: _gym_set_tile(vm, x, y, gh_off[0], false)
            elif mt == gh_on[1]: _gym_set_tile(vm, x, y, gh_off[1], false)
            elif mt == gh_on[2]: _gym_set_tile(vm, x, y, gh_off[2], false)
            elif mt == gh_on[3]: _gym_set_tile(vm, x, y, gh_off[3], false)
            elif mt == gh_off[0]: _gym_set_tile(vm, x, y, gh_on[0], false)
            elif mt == gh_off[1]: _gym_set_tile(vm, x, y, gh_on[1], false)
            elif mt == gh_off[2]: _gym_set_tile(vm, x, y, gh_on[2], true)
            elif mt == gh_off[3]: _gym_set_tile(vm, x, y, gh_on[3], true)
            elif mt == rh_on[0]: _gym_set_tile(vm, x, y, rh_off[0], false)
            elif mt == rh_on[1]: _gym_set_tile(vm, x, y, rh_off[1], false)
            elif mt == rh_on[2]: _gym_set_tile(vm, x, y, rh_off[2], false)
            elif mt == rh_on[3]: _gym_set_tile(vm, x, y, rh_off[3], false)
            elif mt == rh_off[0]: _gym_set_tile(vm, x, y, rh_on[0], false)
            elif mt == rh_off[1]: _gym_set_tile(vm, x, y, rh_on[1], false)
            elif mt == rh_off[2]: _gym_set_tile(vm, x, y, rh_on[2], true)
            elif mt == rh_off[3]: _gym_set_tile(vm, x, y, rh_on[3], true)
            elif mt == gv1_on: _gym_set_tile(vm, x, y, pb_on, true)
            elif mt == gv2_on: _gym_set_tile(vm, x, y, floor_t, false)
            elif mt == rv1_on: _gym_set_tile(vm, x, y, pb_off, true)
            elif mt == rv2_on: _gym_set_tile(vm, x, y, floor_t, false)
            elif mt == pb_on: _gym_set_tile(vm, x, y, gv1_on, true)
            elif mt == floor_t:
                if _gym_tile_id(x, y - 1) == gv1_on:
                    _gym_set_tile(vm, x, y, gv2_on, true)
                else:
                    _gym_set_tile(vm, x, y, rv2_on, true)
            elif mt == pb_off: _gym_set_tile(vm, x, y, rv1_on, true)
            elif mt == pt_off: _gym_set_tile(vm, x, y, pt_on, true)
            elif mt == pt_on: _gym_set_tile(vm, x, y, pt_off, false)
            else: handled = false
            if handled:
                pass
    return 0


func _vm_special_mauville_deactivate_puzzle(vm) -> int:
    for p_v in MAUVILLE_SWITCH_COORDS:
        var p: Vector2i = p_v as Vector2i
        _gym_set_tile(vm, p.x, p.y, "METATILE_MauvilleGym_PressedSwitch", false)
    var gh_on := [_ml("GreenBeamH1_On"), _ml("GreenBeamH2_On"), _ml("GreenBeamH3_On"), _ml("GreenBeamH4_On")]
    var gh_off := [_ml("GreenBeamH1_Off"), _ml("GreenBeamH2_Off"), _ml("GreenBeamH3_Off"), _ml("GreenBeamH4_Off")]
    var rh_on := [_ml("RedBeamH1_On"), _ml("RedBeamH2_On"), _ml("RedBeamH3_On"), _ml("RedBeamH4_On")]
    var rh_off := [_ml("RedBeamH1_Off"), _ml("RedBeamH2_Off"), _ml("RedBeamH3_Off"), _ml("RedBeamH4_Off")]
    var gv1_on := _ml("GreenBeamV1_On")
    var gv2_on := _ml("GreenBeamV2_On")
    var rv1_on := _ml("RedBeamV1_On")
    var rv2_on := _ml("RedBeamV2_On")
    var pb_on := _ml("PoleBottom_On")
    var pb_off := _ml("PoleBottom_Off")
    var pt_on := _ml("PoleTop_On")
    var pt_off := _ml("PoleTop_Off")
    var floor_t := _ml("FloorTile")
    for y in range(5, 17):
        for x in range(0, 9):
            var mt := _gym_tile_id(x, y)
            for i in range(4):
                if mt == gh_on[i]:
                    _gym_set_tile(vm, x, y, gh_off[i], false)
                elif mt == rh_on[i]:
                    _gym_set_tile(vm, x, y, rh_off[i], false)
            if mt == gv1_on: _gym_set_tile(vm, x, y, pb_on, true)
            elif mt == rv1_on: _gym_set_tile(vm, x, y, pb_off, true)
            elif mt == gv2_on or mt == rv2_on: _gym_set_tile(vm, x, y, floor_t, false)
            elif mt == pt_on: _gym_set_tile(vm, x, y, pt_off, false)
    return 0


const PETALBURG_DOORS: Dictionary = {
    1: [[1, 104], [7, 104]],
    2: [[1, 78], [7, 78]],
    3: [[1, 91], [7, 91]],
    4: [[7, 39]],
    5: [[1, 52], [7, 52]],
    6: [[1, 65]],
    7: [[7, 13]],
    8: [[1, 26]],
}


func _petalburg_set_door_metatiles(vm, room: int, frame_idx: int) -> void:
    if not PETALBURG_DOORS.has(room):
        return
    var base_mt := _metatile_id_of("METATILE_PetalburgGym_SlidingDoor_Frame%d" % clampi(frame_idx, 0, 4))
    if base_mt < 0:
        return
    for c_v in (PETALBURG_DOORS[room] as Array):
        var cx := int((c_v as Array)[0])
        var cy := int((c_v as Array)[1])
        _gym_set_tile(vm, cx, cy, base_mt, true)
        _gym_set_tile(vm, cx, cy + 1, base_mt + 8, true)


func _vm_special_petalburg_slide_open_doors(vm) -> int:
    var room := int(vm.get_var("VAR_0x8004"))
    _petalburg_set_door_metatiles(vm, room, 4)
    return 0


func _vm_special_petalburg_unlock_room_doors(vm) -> int:
    var room := int(vm.get_var("VAR_0x8004"))
    _petalburg_set_door_metatiles(vm, room, 4)
    return 0


const SOOT_ICE_ROW_VARS: Dictionary = {
    6: "VAR_TEMP_1", 7: "VAR_TEMP_2", 8: "VAR_TEMP_3", 9: "VAR_TEMP_4",
    12: "VAR_TEMP_5", 13: "VAR_TEMP_6", 14: "VAR_TEMP_7",
    17: "VAR_TEMP_8", 18: "VAR_TEMP_9", 19: "VAR_TEMP_A",
}


func _soot_ice_in_region(x: int, y: int) -> bool:
    return x >= 3 and x <= 13 and y >= 6 and y <= 19 and SOOT_ICE_ROW_VARS.has(y)


func _soot_ice_visited(x: int, y: int) -> bool:
    if not _soot_ice_in_region(x, y):
        return false
    var rn := str(SOOT_ICE_ROW_VARS[y])
    return (int(_vars.get(rn, 0)) & (1 << (x - 3))) != 0


func _soot_ice_mark_visited(x: int, y: int) -> void:
    if not _soot_ice_in_region(x, y):
        return
    var rn := str(SOOT_ICE_ROW_VARS[y])
    var nv := (int(_vars.get(rn, 0)) | (1 << (x - 3))) & 0xFFFF
    _vars[rn] = nv
    if _vm != null:
        _vm.vars[rn] = nv


func _vm_special_set_sootopolis_gym_cracked_ice_metatiles(vm) -> int:
    if _cur_name != "SootopolisCity_Gym_1F":
        return 0
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    for y in range(h):
        for x in range(w):
            if _soot_ice_visited(x, y):
                _gym_set_tile(vm, x, y, "METATILE_SootopolisGym_Ice_Cracked", false)
    return 0


func _tick_gate_animations() -> void:
    if _gate_anims.is_empty():
        return
    var done: Array = []
    for k in _gate_anims.keys():
        var a := _gate_anims[k] as Dictionary
        a["t"] = int(a.get("t", 0)) + 1
        if int(a["t"]) >= 8:
            done.append(k)
    for k in done:
        _gate_anims.erase(k)
    queue_redraw()


func _tick_step_callback() -> void:
    if _cur_name == "SootopolisCity_Gym_1F" and _step_callback == "STEP_CB_SOOTOPOLIS_ICE":
        _tick_sootopolis_ice()


func _tick_sootopolis_ice() -> void:
    if _soot_ice.is_empty():
        _soot_ice = {"state": 0, "prev": Vector2i(-999, -999), "delay": 0, "ice": Vector2i.ZERO}
    var st := int(_soot_ice.get("state", 0))
    var prev: Vector2i = _soot_ice.get("prev", Vector2i(-999, -999)) as Vector2i
    match st:
        0:
            _soot_ice["prev"] = _ptile
            _soot_ice["state"] = 1
        1:
            if _ptile == prev:
                return
            _soot_ice["prev"] = _ptile
            var beh := int(_cell_at(_ptile.x, _ptile.y).get("behavior", 0))
            if beh == _beh("MB_THIN_ICE"):
                var cnt := (int(_vars.get("VAR_ICE_STEP_COUNT", 0)) + 1) & 0xFFFF
                _vars["VAR_ICE_STEP_COUNT"] = cnt
                if _vm != null:
                    _vm.vars["VAR_ICE_STEP_COUNT"] = cnt
                _soot_ice["delay"] = 4
                _soot_ice["state"] = 2
                _soot_ice["ice"] = _ptile
            elif beh == _beh("MB_CRACKED_ICE"):
                _vars["VAR_ICE_STEP_COUNT"] = 0
                if _vm != null:
                    _vm.vars["VAR_ICE_STEP_COUNT"] = 0
                _soot_ice["delay"] = 4
                _soot_ice["state"] = 3
                _soot_ice["ice"] = _ptile
        2:
            var d2 := int(_soot_ice.get("delay", 0))
            if d2 > 0:
                _soot_ice["delay"] = d2 - 1
            else:
                var ip: Vector2i = _soot_ice.get("ice", Vector2i.ZERO) as Vector2i
                _gym_set_tile(_vm, ip.x, ip.y, "METATILE_SootopolisGym_Ice_Cracked", false)
                _soot_ice_mark_visited(ip.x, ip.y)
                _soot_ice["state"] = 1
        3:
            var d3 := int(_soot_ice.get("delay", 0))
            if d3 > 0:
                _soot_ice["delay"] = d3 - 1
            else:
                var ip3: Vector2i = _soot_ice.get("ice", Vector2i.ZERO) as Vector2i
                _gym_set_tile(_vm, ip3.x, ip3.y, "METATILE_SootopolisGym_Ice_Broken", false)
                _soot_ice["state"] = 1


func _vm_special_draw_whole_map_view(_vm) -> int:
    queue_redraw()
    return 0


func _vm_special_should_try_get_trainer_script(_vm) -> int:
    if not _pending_chain_scripts.is_empty():
        return 1
    _trainer_ret_scripts = 0
    return 0


func _vm_special_has_pending_trainer_script(_vm) -> int:
    return 1 if not _pending_chain_scripts.is_empty() else 0


func _vm_cmd_gotobeatenscript(vm) -> int:
    if vm == null:
        return 0
    if not _pending_chain_scripts.is_empty():
        var next_script := str(_pending_chain_scripts.pop_front())
        if next_script != "" and vm._has_script(next_script):
            vm._goto_label(next_script)
    return 0


func _vm_special_is_trainer_ready_for_rematch(vm) -> int:
    return 0


func _vm_special_should_try_rematch_battle(vm) -> int:
    return 0


func _script_token_value(tok: String) -> int:
    var t := tok.strip_edges()
    if t == "":
        return 0
    if t.is_valid_int():
        return int(t)
    if t.begins_with("0x") or t.begins_with("0X"):
        return t.hex_to_int()
    if _vm != null:
        return _vm._eval(t) & 0xFFFF
    return 0

func _run_map_script_table(map_name: String, type_name: String) -> void:
    if _vm == null:
        return
    var suffix := ""
    match type_name:
        "MAP_SCRIPT_ON_FRAME_TABLE": suffix = "OnFrame"
        "MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE": suffix = "OnWarp"
        _: return
    _ensure_tables()
    var tab = _tables.get(map_name + "_" + suffix)
    if not (tab is Dictionary):
        return
    for ent in (tab as Dictionary).get("entries", []):
        if not (ent is Array) or (ent as Array).size() < 4:
            continue
        if str(ent[0]) != "map_script_2":
            continue
        var var_name := str(ent[1])
        if var_name == "":
            continue
        var want := _script_token_value(str(ent[2]))
        var cur := int(_vars.get(var_name, 0))
        if cur != want:
            continue
        var label := str(ent[3])
        if label == "" or label == "0" or label == "NULL":
            return
        if type_name == "MAP_SCRIPT_ON_FRAME_TABLE" and not _script_active and not _dialog_open:
            # OnFrame 脚本按完整事件脚本流程运行（可显示对话 / 进入战斗 / 传送）
            if _begin_script(label, "map", {}):
                return
        _vm.start(label, _vm_state_for(map_name))
        _vm.run(4000)
        _sync_vm_state()
        return

func _check_on_frame_scripts() -> void:
    if not run_map_scripts or _vm == null:
        return
    if _script_active or _dialog_open or _fade_mode != "none":
        return
    # 楼梯/门落地后会自动走离入口一格（_auto_step_dir → _start_step）；原版输入处理在玩家
    # 完成这一步之后才 TryRunOnFrameMapScript。若在 _pmoving 中途提前触发 OnFrame，
    # _apply_movement 会把玩家瞬移且残留自动步，导致对话在移动中弹出、人物偏离/跑到电视上。
    if _pmoving or _pprog != 0 or _auto_step_dir != 0:
        return
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return
    _run_map_script_table(_cur_name, "MAP_SCRIPT_ON_FRAME_TABLE")

func _run_map_scripts(map_name: String, types: Array) -> void:
    _ensure_tables()
    var key := map_name + "_MapScripts"
    var tab = _tables.get(key)
    if not (tab is Dictionary):
        return
    # 原版地图加载顺序：OnTransition → InitMap(OnLoad) → OnResume（与表内书写顺序无关）
    var order: Array = ["MAP_SCRIPT_ON_TRANSITION", "MAP_SCRIPT_ON_LOAD", "MAP_SCRIPT_ON_RESUME"]
    for want_type in order:
        if not (str(want_type) in types):
            continue
        for ent in (tab as Dictionary).get("entries", []):
            if not (ent is Array) or (ent as Array).size() < 3:
                continue
            if str(ent[0]) != "map_script":
                continue
            if str(ent[1]) != str(want_type):
                continue
            var label := str(ent[2])
            _vm.start(label, _vm_state_for(map_name))
            _vm.run(3000)
            _sync_vm_state()

func _refresh_npc_visibility() -> void:
    for npc in _npcs:
        var flag := str((npc as Dictionary).get("flag", "0"))
        (npc as Dictionary)["visible"] = flag == "" or flag == "0" or not _flags.has(flag)

# ---------------------------------------------------------------------------
# 玩家移动与碰撞（空气墙）
# ---------------------------------------------------------------------------

func _is_dir_blocked(behavior: int, dir: int, on_current: bool) -> bool:
    # 复刻 event_object_movement.c: IsMetatileDirectionallyImpassable
    # gDirectionBlockedMetatileFuncs[dir-1] 检查目标格；gOppositeDirectionBlockedMetatileFuncs[dir-1] 检查当前格
    var b_imp_e := _beh("MB_IMPASSABLE_EAST")
    var b_imp_w := _beh("MB_IMPASSABLE_WEST")
    var b_imp_n := _beh("MB_IMPASSABLE_NORTH")
    var b_imp_s := _beh("MB_IMPASSABLE_SOUTH")
    var b_ne := _beh("MB_IMPASSABLE_NORTHEAST")
    var b_nw := _beh("MB_IMPASSABLE_NORTHWEST")
    var b_se := _beh("MB_IMPASSABLE_SOUTHEAST")
    var b_sw := _beh("MB_IMPASSABLE_SOUTHWEST")
    var b_sn := _beh("MB_IMPASSABLE_SOUTH_AND_NORTH")
    var b_we := _beh("MB_IMPASSABLE_WEST_AND_EAST")
    var b_door := _beh("MB_SECRET_BASE_BREAKABLE_DOOR")
    var is_east_blocked := behavior == b_imp_e or behavior == b_ne or behavior == b_se or behavior == b_we or behavior == b_door
    var is_west_blocked := behavior == b_imp_w or behavior == b_nw or behavior == b_sw or behavior == b_we or behavior == b_door
    var is_north_blocked := behavior == b_imp_n or behavior == b_ne or behavior == b_nw or behavior == b_sn
    var is_south_blocked := behavior == b_imp_s or behavior == b_se or behavior == b_sw or behavior == b_sn
    if on_current:
        # 离开当前格：gOppositeDirectionBlockedMetatileFuncs = {IsSouthBlocked, IsNorthBlocked, IsWestBlocked, IsEastBlocked}
        match dir:
            DIR_S: return is_south_blocked
            DIR_N: return is_north_blocked
            DIR_W: return is_west_blocked
            DIR_E: return is_east_blocked
    else:
        # 进入目标格：gDirectionBlockedMetatileFuncs = {IsNorthBlocked, IsSouthBlocked, IsEastBlocked, IsWestBlocked}
        match dir:
            DIR_S: return is_north_blocked
            DIR_N: return is_south_blocked
            DIR_W: return is_east_blocked
            DIR_E: return is_west_blocked
    return false

func _elevation_mismatch(elevation: int, cell: Dictionary) -> bool:
    if elevation == 0:
        return false
    var map_elev := int(cell.get("elevation", 0))
    if map_elev == 0 or map_elev == 15:
        return false
    return map_elev != elevation

func _npc_at_tile(tile: Vector2i, exclude: Dictionary = {}) -> Dictionary:
    for npc in _npcs:
        if npc == exclude:
            continue
        if not bool((npc as Dictionary).get("visible", true)):
            continue
        var nt: Vector2i = Vector2i(int((npc as Dictionary)["x"]), int((npc as Dictionary)["y"]))
        if nt == tile:
            return npc
        if bool((npc as Dictionary).get("moving", false)):
            var v: Vector2i = DIR_VEC[int((npc as Dictionary)["move_dir"])]
            var to_tile: Vector2i = nt + v
            if to_tile == tile:
                # 仅当数值上已经进入该格（与 player 位于 moving 时的目标格同理，简化处理）
                pass
    return {}

func _can_walk_from(tile: Vector2i) -> bool:
    var cell := _cell_at(tile.x, tile.y)
    if bool(cell.get("border", false)):
        return true
    return true

func can_move(tile: Vector2i, dir: int, elevation: int, check_npc: bool = true) -> bool:
    if dir < 1 or dir > 4:
        return false
    var target: Vector2i = tile + DIR_VEC[dir]
    var cur_cell := _cell_at(tile.x, tile.y)
    var cell := _cell_at(target.x, target.y)
    if bool(cell.get("border", false)):
        return false
    if int(cell.get("collision", 1)) != 0:
        return false
    if _is_dir_blocked(int(cur_cell.get("behavior", 0)), dir, true):
        return false
    if _is_dir_blocked(int(cell.get("behavior", 0)), dir, false):
        return false
    if _elevation_mismatch(elevation, cell):
        # 冲浪：可越过高度差进入水面 / 上岸（原版 CanStopSurfing 处理 elevation mismatch）
        if not surfing:
            return false
    if check_npc and not _npc_at_tile(target).is_empty():
        return false
    if _cur_name == "FortreeCity_Gym" and _check_rotating_gate_collision(dir, target):
        return false
    return true

func _warp_at_tile(tile: Vector2i, elevation: int) -> Dictionary:
    # 仅当前地图的 warp_events（local 坐标）
    for i in range((_cur_data.get("warp_events", []) as Array).size()):
        var w: Dictionary = (_cur_data["warp_events"] as Array)[i]
        if int(w.get("x", -1)) == tile.x and int(w.get("y", -1)) == tile.y:
            var we := int(w.get("elevation", 0))
            if we == 0 or we == elevation:
                var out := w.duplicate()
                out["index"] = i
                return out
    return {}

func _is_arrow_warp_behavior(b: int, dir: int) -> bool:
    match dir:
        DIR_N: return b == _beh("MB_NORTH_ARROW_WARP") or b == _beh("MB_STAIRS_OUTSIDE_ABANDONED_SHIP")
        DIR_S: return b == _beh("MB_SOUTH_ARROW_WARP") or b == _beh("MB_WATER_SOUTH_ARROW_WARP") or b == _beh("MB_SHOAL_CAVE_ENTRANCE")
        DIR_W: return b == _beh("MB_WEST_ARROW_WARP")
        DIR_E: return b == _beh("MB_EAST_ARROW_WARP")
    return false

func _is_warp_behavior(b: int) -> bool:
    return b == _beh("MB_ANIMATED_DOOR") or b == _beh("MB_NON_ANIMATED_DOOR") or b == _beh("MB_LADDER") \
        or b == _beh("MB_UP_ESCALATOR") or b == _beh("MB_DOWN_ESCALATOR") or b == _beh("MB_WATER_DOOR") \
        or b == _beh("MB_DEEP_SOUTH_WARP") or b == _beh("MB_LAVARIDGE_GYM_B1F_WARP") or b == _beh("MB_LAVARIDGE_GYM_1F_WARP") \
        or b == _beh("MB_AQUA_HIDEOUT_WARP") or b == _beh("MB_MT_PYRE_HOLE") or b == _beh("MB_MOSSDEEP_GYM_WARP")

func _start_step(dir: int) -> void:
    _pmoving = true
    _move_dir = dir
    _pdir = dir
    _pprog = 0
    _step_side = 1 - _step_side

func _try_move(dir: int) -> void:
    if _pmoving or _fade_mode == "out" or _dialog_open or _script_active:
        return
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return
    if dir != _pdir:
        _pdir = dir
    # 箭头 warp：站在箭头格上朝箭头方向按方向键即触发（TryArrowWarp）
    var cur_b := int(_cell_at(_ptile.x, _ptile.y).get("behavior", 0))
    if _is_arrow_warp_behavior(cur_b, dir):
        var aw := _warp_at_tile(_ptile, _elevation)
        if not aw.is_empty():
            _begin_warp(aw)
            return
    # 室内/室外门：朝北撞门触发 TryDoorWarp（原版先开门动画再传送）
    if dir == DIR_N:
        var front_d: Vector2i = _ptile + DIR_VEC[DIR_N]
        var fcell_d := _cell_at(front_d.x, front_d.y)
        if not bool(fcell_d.get("border", false)) and int(fcell_d.get("behavior", 0)) == _beh("MB_ANIMATED_DOOR"):
            var w_d := _warp_at_tile(front_d, _elevation)
            if not w_d.is_empty():
                if door_animation_enabled:
                    _begin_door_enter(front_d, w_d)
                else:
                    _begin_warp(w_d)
                return
    # 跳台翻越：站在 ledge 格（MB_JUMP_x）朝对应方向走出 → 2 格跳跃（原版 PlayerJumpLedge）
    if not surfing and _ledge_jump_dir(cur_b) == dir:
        if _start_ledge_jump(dir):
            return
    if can_move(_ptile, dir, _elevation):
        _start_step(dir)

## 触发 ledge 跳跃：从当前格跨过前方一格，落到 2 格之外（JUMP_DISTANCE_FAR）
func _start_ledge_jump(dir: int) -> bool:
    var dest: Vector2i = _ptile + DIR_VEC[dir] * 2
    var dest_cell := _cell_at(dest.x, dest.y)
    if bool(dest_cell.get("border", false)) or int(dest_cell.get("collision", 1)) != 0:
        return false
    if not _npc_at_tile(dest).is_empty():
        return false
    _jump = {"active": true, "dir": dir, "from": _ptile, "to": dest, "prog": 0, "dur": 16}
    _pmoving = false
    _pdir = dir
    _move_dir = dir
    return true

func _tick_player() -> void:
    # 跳台动画：抛物线位移，dur 帧后落到目标格
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        _jump["prog"] = int(_jump.get("prog", 0)) + 1
        if int(_jump["prog"]) >= int(_jump.get("dur", 16)):
            _ptile = (_jump["to"] as Vector2i)
            _jump.clear()
            _on_land()
        return
    if _pmoving:
        _pprog += _move_speed
        if _pprog >= TILE:
            _ptile += DIR_VEC[_move_dir]
            _pprog = 0
            _pmoving = false
            _on_land()
        return
    if _dialog_open or _script_active or _fade_mode == "out":
        return
    # 强制位移：站立在 MB_WALK_x / MB_SLIDE_x 上自动前进（原版 TryDoMetatileBehaviorForcedMovement）
    var cur_b := int(_cell_at(_ptile.x, _ptile.y).get("behavior", 0))
    var fdir := _forced_move_dir(cur_b)
    if fdir != 0:
        _forced_dir = fdir
        _forced_slide = _is_slide_behavior(cur_b)
        if can_move(_ptile, fdir, _elevation, false):
            _start_step(fdir)
            _pprog += 1
            return
    else:
        _forced_dir = 0
        _forced_slide = false
    # 移动速度：自行车 4/Mach、3/Acro；跑步 2；走路 1
    var spd := 1
    if player_bike == "mach":
        spd = 4
    elif player_bike == "acro":
        spd = 3
    elif _running_held and bool(_cur_data.get("allow_running", true)):
        spd = 2
    _move_speed = spd
    if _held_dir != 0:
        _try_move(_held_dir)
        if _pmoving:
            _pprog += _move_speed

func _on_land() -> void:
    # 1) 跨地图连接：无缝切换到邻居
    if _ptile.x < 0 or _ptile.y < 0 or _ptile.x >= int(_cur_data.get("width", 0)) or _ptile.y >= int(_cur_data.get("height", 0)):
        _check_connection_transition()
    # 2) 更新高度（ObjectEventUpdateElevation）
    var cell := _cell_at(_ptile.x, _ptile.y)
    var cell_elev := int(cell.get("elevation", 3))
    if cell_elev != 15:
        _elevation = cell_elev
    if _warp_grace:
        _warp_grace = false
        _after_land_checks(cell)
        return
    _after_land_checks(cell)

func _after_land_checks(cell: Dictionary) -> void:
    # 3) warp：踩上传送格（箭头 warp 校验方向）
    var beh := int(cell.get("behavior", 0))
    if _is_warp_behavior(beh):
        var w := _warp_at_tile(_ptile, _elevation)
        if not w.is_empty():
            _begin_warp(w)
            return
    # 3.5) 系统层步进（Safari 步数 / 蛋步数 / 培育屋 / 船班）
    _gs_on_player_step()
    # 4) coord event trigger（原版 TryStartStepBasedScript 先于遇敌检查）
    _check_coord_events()
    if _script_active or _dialog_open:
        return
    if use_input and check_trainer_sight():
        return
    # 4.5) 喷雾（VAR_REPEL_STEP_COUNT）：每步 -1，耗尽弹出原版提示并中止本步后续遇敌检查
    if _dec_repel_step():
        return
    # 5) 暗雷模式：原版 CheckStandardWildEncounter（4 步免疫 → 行为变化 60% 放行 → rate×16/2880 → 槽位 → 等级）
    if wild_mode == "hidden":
        _check_standard_wild_encounter(beh)

func _check_connection_transition() -> void:
    for nb in _neighbors.values():
        var origin: Vector2i = (nb as Dictionary)["origin"]
        var lx := _ptile.x - origin.x
        var ly := _ptile.y - origin.y
        if lx >= 0 and lx < int((nb as Dictionary)["w"]) and ly >= 0 and ly < int((nb as Dictionary)["h"]):
            var new_tile := Vector2i(lx, ly)
            var new_name := str((nb as Dictionary)["name"])
            _switch_map(new_name, new_tile)
            return

func _switch_map(map_name: String, tile: Vector2i) -> void:
    _cur_name = map_name
    _reset_map_layout()
    _reset_gym_map_state(map_name)
    _build_world()
    _clear_temp_event_data()
    _npcs.clear()
    _ptile = tile
    _warp_grace = true
    if run_map_scripts:
        _run_map_scripts(map_name, ["MAP_SCRIPT_ON_LOAD", "MAP_SCRIPT_ON_TRANSITION", "MAP_SCRIPT_ON_RESUME"])
        _run_map_script_table(map_name, "MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE")
        _refresh_active_layout()
    _spawn_npcs(true)
    _reset_wild_encounter_state()
    _spawn_wild()

func _check_coord_events() -> void:
    if _script_active or _dialog_open:
        return
    for ce in _cur_data.get("coord_events", []):
        if not (ce is Dictionary):
            continue
        if str((ce as Dictionary).get("type", "")) != "trigger":
            continue
        if int((ce as Dictionary).get("x", -1)) != _ptile.x or int((ce as Dictionary).get("y", -1)) != _ptile.y:
            continue
        var ev_elev := int((ce as Dictionary).get("elevation", 0))
        if ev_elev != 0 and ev_elev != _elevation:
            continue
        var var_name := str((ce as Dictionary).get("var", ""))
        var want := _parse_int_token(str((ce as Dictionary).get("var_value", "0")))
        var cur := int(_vars.get(var_name, 0))
        if cur == want:
            var script := str((ce as Dictionary).get("script", ""))
            if script != "" and script != "0x0":
                _begin_script(script, "trigger", ce)
                return

func _parse_int_token(s: String) -> int:
    s = s.strip_edges()
    if s.is_valid_int():
        return int(s)
    if s.begins_with("0x") or s.begins_with("0X"):
        return s.hex_to_int()
    return 0

# ---------------------------------------------------------------------------
# 传送（warp）
# ---------------------------------------------------------------------------

func _begin_warp(warp_event: Dictionary) -> void:
    if _fade_mode == "out":
        return
    _pending_warp = warp_event.duplicate()
    _fade_mode = "out"
    _fade_timer = 0
    _pmoving = false
    _pprog = 0
    _dialog_open = false
    _script_active = false
    _jump.clear()
    _fishing["active"] = false
    _forced_dir = 0
    _door_anim.clear()
    _door_close_on_enter = false

func _process_warp() -> void:
    # 原版进门：先播开门动画（无黑幕），再淡出切场景；出门落地则先淡入再播关门动画
    if _fade_mode == "door_open":
        _tick_door_anim()
        return
    if _fade_mode == "door_close":
        _tick_door_anim()
        return
    if _fade_mode == "out":
        _fade_timer += 1
        _fade_alpha = clampf(float(_fade_timer) / 12.0, 0.0, 1.0)
        if _fade_timer >= 12:
            _apply_warp()
            _fade_mode = "in"
            _fade_timer = 0
            _fade_alpha = 1.0
    elif _fade_mode == "in":
        _fade_timer += 1
        _fade_alpha = clampf(1.0 - float(_fade_timer) / 12.0, 0.0, 1.0)
        if _fade_timer >= 12:
            if _door_close_on_enter and not _door_anim.is_empty():
                # 落地在门格：淡入完成后播关门动画，再自动步出
                _door_close_on_enter = false
                _door_anim["mode"] = "close"
                _door_anim["phase"] = 2
                _door_anim["timer"] = 0
                _fade_mode = "door_close"
                _fade_alpha = 0.0
            else:
                _finish_fade_in()

func _finish_fade_in() -> void:
    _fade_mode = "none"
    _fade_alpha = 0.0
    if _auto_step_dir != 0:
        var sd := _auto_step_dir
        _auto_step_dir = 0
        if can_move(_ptile, sd, _elevation):
            _start_step(sd)

# ---------------------------------------------------------------------------
# 门开合动画（原版 field_door.c Task_AnimateDoor：4 相位，每相位 4 tick）
# ---------------------------------------------------------------------------

func _door_style_for_tile(tile: Vector2i) -> String:
    var cell := _cell_at(tile.x, tile.y)
    var mt := int(cell.get("mt", 0))
    var style := str(_door_by_mt.get(str(mt), ""))
    var styles: Dictionary = _doors.get("styles", {})
    if style == "" or not styles.has(style):
        # 顶层图块同样可能是门上半部分；用相邻格兜底，最后退回通用门
        var above := _cell_at(tile.x, tile.y - 1)
        var mt2 := int(above.get("mt", 0))
        style = str(_door_by_mt.get(str(mt2), ""))
        if style == "" or not styles.has(style):
            style = "general" if styles.has("general") else ""
    return style

func _door_tex(style: String) -> Texture2D:
    if _door_tex_cache.has(style):
        return _door_tex_cache[style] as Texture2D
    var styles: Dictionary = _doors.get("styles", {})
    var file := str((styles.get(style, {}) as Dictionary).get("file", style + ".png"))
    var tex := _get_tex(OVERWORLD_ASSET_DIR + "doors/" + file)
    _door_tex_cache[style] = tex
    return tex

## 撞动画门：先播 12 tick 开门动画（相位 0→1→2），再进入淡出传送
func _begin_door_enter(front: Vector2i, warp_event: Dictionary) -> void:
    if _fade_mode == "out" or _fade_mode == "door_open" or _fade_mode == "door_close":
        return
    _pending_warp = warp_event.duplicate()
    _door_anim = {
        "active": true, "mode": "open", "tile": front,
        "style": _door_style_for_tile(front), "phase": 0, "timer": 0,
    }
    _fade_mode = "door_open"
    _fade_timer = 0
    _fade_alpha = 0.0
    _pmoving = false
    _pprog = 0
    _dialog_open = false
    _script_active = false
    _jump.clear()
    _fishing["active"] = false
    _forced_dir = 0

func _tick_door_anim() -> void:
    if _door_anim.is_empty():
        _fade_mode = "none"
        return
    _door_anim["timer"] = int(_door_anim.get("timer", 0)) + 1
    var t := int(_door_anim["timer"])
    var mode := str(_door_anim.get("mode", "open"))
    if mode == "open":
        _door_anim["phase"] = clampi(t / 4, 0, 2)
        if t >= 12:
            _door_anim["active"] = false
            _fade_mode = "out"
            _fade_timer = 0
            _fade_alpha = 0.0
    else:
        _door_anim["phase"] = clampi(2 - t / 4, 0, 2)
        if t >= 12:
            _door_anim.clear()
            _finish_fade_in()

## 原版 FieldCB_DefaultWarpExit → SetUpWarpExitTask：根据落地格的 behavior 设置初始朝向与离入口自动步
## （玩家走门/楼梯的 _apply_warp 与脚本 warp 命令的 _apply_vm_warp 共用）。
func _setup_warp_exit_landing() -> void:
    _auto_step_dir = 0
    _door_close_on_enter = false
    var land_beh := int(_cell_at(_ptile.x, _ptile.y).get("behavior", 0))
    if land_beh == _beh("MB_ANIMATED_DOOR") or land_beh == _beh("MB_PETALBURG_GYM_DOOR"):
        # 原版 GetAdjustedInitialDirection：门落地朝南；自动向下走一格并播关门动画
        _pdir = DIR_S
        _auto_step_dir = DIR_S
        # 进门落地后播放关门动画（原版 FieldSetDoorClosed + Task_AnimateDoor 关门）
        if door_animation_enabled:
            _door_close_on_enter = true
            _door_anim = {
                "active": true, "mode": "close", "tile": _ptile,
                "style": _door_style_for_tile(_ptile), "phase": 2, "timer": 0,
            }
    elif land_beh == _beh("MB_NON_ANIMATED_DOOR") or land_beh == _beh("MB_WATER_DOOR") or land_beh == _beh("MB_DEEP_SOUTH_WARP"):
        # 原版 GetAdjustedInitialDirection：楼梯/非动画门落地朝向固定为南，并自动向南走一格离开梯口
        _pdir = DIR_S
        _auto_step_dir = DIR_S


func _apply_warp() -> void:
    var raw_dest := str(_pending_warp.get("dest_map", ""))
    var dest_id := ""
    var dyn_xy := Vector2i(-1, -1)
    if raw_dest == "MAP_DYNAMIC" or raw_dest == "DYNAMIC" or raw_dest == "":
        # 原版动态传送（如开场卡车驶入小镇）：目标来自 setdynamicwarp / 存档
        var dw: Dictionary = {}
        if _vm != null and _vm.aux_state.get("dynamic_warp", null) is Dictionary:
            dw = _vm.aux_state["dynamic_warp"] as Dictionary
        if dw.is_empty() and Engine.has_meta("overworld_dynamic_warp"):
            var ew = Engine.get_meta("overworld_dynamic_warp")
            if ew is Dictionary:
                dw = ew as Dictionary
        if not dw.is_empty():
            dest_id = _map_id_to_name(str(dw.get("map", "")))
            dyn_xy = Vector2i(_warp_int(dw.get("x", -1), -1), _warp_int(dw.get("y", -1), -1))
    else:
        dest_id = _map_id_to_name(raw_dest)
    if dest_id == "":
        _fade_mode = "none"
        _fade_alpha = 0.0
        return
    var dest_data := _get_map(dest_id)
    if dest_data.is_empty():
        _fade_mode = "none"
        _fade_alpha = 0.0
        return
    var widx := _parse_int_token(str(_pending_warp.get("dest_warp_id", "0")))
    _cur_name = dest_id
    _reset_map_layout()
    _reset_gym_map_state(dest_id)
    _build_world()
    _clear_temp_event_data()
    _npcs.clear()
    var warps: Array = dest_data.get("warp_events", [])
    var placed := false
    if dyn_xy.x >= 0 and dyn_xy.y >= 0:
        _ptile = dyn_xy
        placed = true
    if not placed and widx >= 0 and widx < warps.size():
        var dw2: Dictionary = warps[widx]
        _ptile = Vector2i(int(dw2.get("x", 0)), int(dw2.get("y", 0)))
        placed = true
    if not placed:
        _ptile = _find_spawn_tile()
    _elevation = int(_cell_at(_ptile.x, _ptile.y).get("elevation", 3))
    _pprog = 0
    _pmoving = false
    _warp_grace = true
    if dest_id != "InsideOfTruck" and not _truck_seq.is_empty():
        # 离开卡车地图时兜底清理坐车状态（正常流程下卡车动画结束后才会走出卡车）
        _truck_seq.clear()
        _cam_pan = Vector2.ZERO
        _truck_box_off.clear()
    # 原版 FieldCB_DefaultWarpExit → SetUpWarpExitTask：落地在门/楼梯格时按格子 behavior 自动走离入口
    _setup_warp_exit_landing()
    _warp_count += 1
    if run_map_scripts:
        _run_map_scripts(dest_id, ["MAP_SCRIPT_ON_LOAD", "MAP_SCRIPT_ON_TRANSITION", "MAP_SCRIPT_ON_RESUME"])
    _run_map_script_table(dest_id, "MAP_SCRIPT_ON_WARP_INTO_MAP_TABLE")
    _refresh_active_layout()
    _spawn_npcs(true)
    _reset_wild_encounter_state()
    _spawn_wild()

func warp_to(map_name: String, warp_id: int = 0) -> void:
    _pending_warp = {"dest_map": "MAP_" + map_name, "dest_warp_id": str(warp_id)}
    _fade_mode = "out"
    _fade_timer = 0
    _fade_alpha = 0.0

# ---------------------------------------------------------------------------
# NPC（object_events）
# ---------------------------------------------------------------------------

func _spawn_npcs(force_respawn: bool = false) -> void:
    if not force_respawn and _npcs.size() > 0:
        _refresh_npc_visibility()
        return
    _npcs.clear()
    var objs: Array = _cur_data.get("object_events", [])
    for i in objs.size():
        var oe: Dictionary = objs[i]
        var nx := int(oe.get("x", 0))
        var ny := int(oe.get("y", 0))
        if _vm != null and _vm.current_map == _cur_name:
            var lid0 := str(oe.get("local_id", ""))
            var keys0: Array[String] = [str(i + 1)]
            if lid0 != "":
                keys0.push_front(lid0)
            for k0 in keys0:
                if _vm.objects.has(k0) and _vm.objects[k0] is Dictionary:
                    var oo := _vm.objects[k0] as Dictionary
                    if oo.has("perm_x"):
                        nx = int(oo.get("perm_x", nx))
                    if oo.has("perm_y"):
                        ny = int(oo.get("perm_y", ny))
                    break
        var npc := {
            "index": i, "data": oe,
            "x": nx, "y": ny,
            "home": Vector2i(nx, ny),
            "elevation": int(oe.get("elevation", 3)),
            "facing": _initial_facing(str(oe.get("movement_type", ""))),
            "movement_type": str(oe.get("movement_type", "")),
            "range_x": int(oe.get("movement_range_x", 0)),
            "range_y": int(oe.get("movement_range_y", 0)),
            "flag": str(oe.get("flag", "0")),
            "visible": true,
            "gfx": _resolve_gfx(str(oe.get("graphics_id", ""))),
            "script": str(oe.get("script", "")),
            "local_id": str(oe.get("local_id", "")),
            "moving": false, "move_dir": DIR_S, "move_prog": 0,
            "timer": _rng.randi_range(30, 120),
            "walk_dir": _initial_walk_dir(str(oe.get("movement_type", ""))),
            "anim_t": 0,
        }
        if _vm != null and _vm.current_map == _cur_name:
            var lid1 := str(oe.get("local_id", ""))
            if _vm.objects.has(lid1) and _vm.objects[lid1] is Dictionary:
                var oo1 := _vm.objects[lid1] as Dictionary
                if oo1.has("facing"):
                    npc["facing"] = int(oo1["facing"])
                if oo1.has("movement_type"):
                    npc["movement_type"] = str(oo1["movement_type"])
        # 应用跨脚本/跨传持久对象覆盖（OnTransition setobjectxyperm / setobjectmovementtype 等）
        var lid2 := str(oe.get("local_id", ""))
        var keys2: Array[String] = [str(i + 1)]
        if lid2 != "":
            keys2.push_front(lid2)
        for k2 in keys2:
            if _obj_state.has(k2) and _obj_state[k2] is Dictionary:
                var os := _obj_state[k2] as Dictionary
                if os.has("perm_x"):
                    nx = int(os["perm_x"])
                elif os.has("x"):
                    nx = int(os["x"])
                if os.has("perm_y"):
                    ny = int(os["perm_y"])
                elif os.has("y"):
                    ny = int(os["y"])
                npc["x"] = nx
                npc["y"] = ny
                npc["home"] = Vector2i(nx, ny)
                if os.has("facing"):
                    npc["facing"] = int(os["facing"])
                if os.has("movement_type"):
                    npc["movement_type"] = str(os["movement_type"])
                if os.has("visible") and not bool(os["visible"]):
                    npc["visible"] = false
                break
        _npcs.append(npc)
    _refresh_npc_visibility()

func _resolve_gfx(gfx_id: String) -> String:
    if _sprite_index.has(gfx_id):
        return gfx_id
    if gfx_id.begins_with("OBJ_EVENT_GFX_VAR_"):
        var suffix := gfx_id.trim_prefix("OBJ_EVENT_GFX_VAR_")
        var idx := suffix.hex_to_int() if suffix.length() == 1 else int(suffix)
        var v := int(_vars.get("VAR_OBJ_GFX_ID_%d" % idx, 0))
        if _gfx_rev.has(v):
            var cand := "OBJ_EVENT_GFX_" + str(_gfx_rev[v])
            if _sprite_index.has(cand):
                return cand
    if _sprite_index.has(_sprite_fallback):
        return _sprite_fallback
    return "OBJ_EVENT_GFX_BRENDAN_NORMAL"

func _initial_facing(mt: String) -> int:
    if mt.contains("FACE_UP") or mt.contains("_UP_") or mt.ends_with("_UP"):
        return DIR_N
    if mt.contains("FACE_LEFT") or mt.contains("_LEFT_") or mt.ends_with("_LEFT"):
        return DIR_W
    if mt.contains("FACE_RIGHT") or mt.contains("_RIGHT_") or mt.ends_with("_RIGHT"):
        return DIR_E
    if mt.contains("WALK_UP") or mt.contains("WANDER_UP") or mt.contains("WANDER_DOWN"):
        return DIR_N
    if mt.contains("WALK_LEFT") or mt.contains("WANDER_LEFT") or mt.contains("WANDER_RIGHT"):
        return DIR_W
    if mt.contains("WALK_RIGHT"):
        return DIR_E
    if mt.contains("WALK_DOWN"):
        return DIR_S
    return DIR_S

func _initial_walk_dir(mt: String) -> int:
    return _initial_facing(mt)

func _npc_gfx_info(npc: Dictionary) -> Dictionary:
    return _sprite_index.get(str(npc.get("gfx", "")), {})

func _npc_tex(npc: Dictionary) -> Texture2D:
    var gi := _npc_gfx_info(npc)
    if gi.is_empty():
        return null
    return _get_tex(OVERWORLD_ASSET_DIR + str(gi.get("file", "")))

func _npc_active_count() -> int:
    var n := 0
    for npc in _npcs:
        if bool((npc as Dictionary).get("visible", true)):
            n += 1
    return n

func _npc_tick(npc: Dictionary) -> void:
    if not bool(npc.get("visible", true)):
        return
    var mt := str(npc.get("movement_type", ""))
    if mt == "MOVEMENT_TYPE_INVISIBLE":
        npc["visible"] = false
        return
    if bool(npc.get("moving", false)):
        npc["move_prog"] = int(npc["move_prog"]) + 1
        if int(npc["move_prog"]) >= TILE:
            npc["x"] = int(npc["x"]) + DIR_VEC[int(npc["move_dir"])].x
            npc["y"] = int(npc["y"]) + DIR_VEC[int(npc["move_dir"])].y
            npc["move_prog"] = 0
            npc["moving"] = false
        return
    # ---- 静止时的行为 ----
    if mt == "MOVEMENT_TYPE_LOOK_AROUND" or mt.begins_with("MOVEMENT_TYPE_FACE_") and mt.contains("_"):
        if mt == "MOVEMENT_TYPE_FACE_DOWN" or mt == "MOVEMENT_TYPE_FACE_UP" or mt == "MOVEMENT_TYPE_FACE_LEFT" or mt == "MOVEMENT_TYPE_FACE_RIGHT":
            return
        npc["timer"] = int(npc["timer"]) - 1
        if int(npc["timer"]) <= 0:
            npc["timer"] = _rng.randi_range(40, 100)
            npc["facing"] = _pick_facing_from_mt(mt)
        return
    if mt == "MOVEMENT_TYPE_WANDER_AROUND":
        npc["timer"] = int(npc["timer"]) - 1
        if int(npc["timer"]) <= 0:
            npc["timer"] = _rng.randi_range(40, 110)
            var dir := _rng.randi_range(1, 4)
            _npc_try_step(npc, dir)
        return
    if mt == "MOVEMENT_TYPE_WANDER_UP_AND_DOWN" or mt == "MOVEMENT_TYPE_WANDER_DOWN_AND_UP":
        npc["timer"] = int(npc["timer"]) - 1
        if int(npc["timer"]) <= 0:
            npc["timer"] = _rng.randi_range(40, 110)
            _npc_try_step(npc, DIR_N if _rng.randf() < 0.5 else DIR_S)
        return
    if mt == "MOVEMENT_TYPE_WANDER_LEFT_AND_RIGHT" or mt == "MOVEMENT_TYPE_WANDER_RIGHT_AND_LEFT":
        npc["timer"] = int(npc["timer"]) - 1
        if int(npc["timer"]) <= 0:
            npc["timer"] = _rng.randi_range(40, 110)
            _npc_try_step(npc, DIR_W if _rng.randf() < 0.5 else DIR_E)
        return
    if mt.begins_with("MOVEMENT_TYPE_WALK_") and (mt.ends_with("_UP_AND_DOWN") or mt.ends_with("_DOWN_AND_UP") or mt.ends_with("_LEFT_AND_RIGHT") or mt.ends_with("_RIGHT_AND_LEFT")):
        var d := int(npc.get("walk_dir", DIR_S))
        if not _npc_try_step(npc, d):
            var opposite := _opposite_dir(d)
            npc["walk_dir"] = opposite
        return
    if mt == "MOVEMENT_TYPE_ROTATE_CLOCKWISE" or mt == "MOVEMENT_TYPE_ROTATE_COUNTERCLOCKWISE":
        npc["timer"] = int(npc["timer"]) - 1
        if int(npc["timer"]) <= 0:
            npc["timer"] = 30
            npc["facing"] = _rotate_dir(int(npc["facing"]), mt == "MOVEMENT_TYPE_ROTATE_CLOCKWISE")
        return
    if mt == "MOVEMENT_TYPE_COPY_PLAYER" or mt == "MOVEMENT_TYPE_COPY_PLAYER_OPPOSITE":
        npc["facing"] = _pdir if mt == "MOVEMENT_TYPE_COPY_PLAYER" else _opposite_dir(_pdir)
        return
    # WALK_IN_PLACE_* / JOG_IN_PLACE_* / RUN_IN_PLACE_* / others：保持朝向，原地播放行走帧
    if mt.contains("IN_PLACE"):
        npc["anim_t"] = int(npc.get("anim_t", 0)) + 1
        return

func _pick_facing_from_mt(mt: String) -> int:
    if mt == "MOVEMENT_TYPE_LOOK_AROUND":
        return _rng.randi_range(1, 4)
    if mt == "MOVEMENT_TYPE_FACE_DOWN_AND_UP":
        return DIR_S if _rng.randf() < 0.5 else DIR_N
    if mt == "MOVEMENT_TYPE_FACE_LEFT_AND_RIGHT":
        return DIR_W if _rng.randf() < 0.5 else DIR_E
    if mt == "MOVEMENT_TYPE_FACE_UP_AND_LEFT":
        return DIR_N if _rng.randf() < 0.5 else DIR_W
    if mt == "MOVEMENT_TYPE_FACE_UP_AND_RIGHT":
        return DIR_N if _rng.randf() < 0.5 else DIR_E
    if mt == "MOVEMENT_TYPE_FACE_DOWN_AND_LEFT":
        return DIR_S if _rng.randf() < 0.5 else DIR_W
    if mt == "MOVEMENT_TYPE_FACE_DOWN_AND_RIGHT":
        return DIR_S if _rng.randf() < 0.5 else DIR_E
    if mt == "MOVEMENT_TYPE_FACE_UP_LEFT_AND_RIGHT":
        return [DIR_N, DIR_W, DIR_E][_rng.randi_range(0, 2)]
    if mt == "MOVEMENT_TYPE_FACE_DOWN_LEFT_AND_RIGHT":
        return [DIR_S, DIR_W, DIR_E][_rng.randi_range(0, 2)]
    if mt == "MOVEMENT_TYPE_FACE_DOWN_UP_AND_LEFT":
        return [DIR_S, DIR_N, DIR_W][_rng.randi_range(0, 2)]
    if mt == "MOVEMENT_TYPE_FACE_DOWN_UP_AND_RIGHT":
        return [DIR_S, DIR_N, DIR_E][_rng.randi_range(0, 2)]
    return 1

func _opposite_dir(d: int) -> int:
    match d:
        DIR_S: return DIR_N
        DIR_N: return DIR_S
        DIR_W: return DIR_E
        DIR_E: return DIR_W
    return DIR_S

func _rotate_dir(d: int, cw: bool) -> int:
    # 视觉顺序：上→右→下→左 为顺时针
    var order := [DIR_N, DIR_E, DIR_S, DIR_W]
    var i := order.find(d)
    if i < 0:
        i = 0
    return order[(i + (1 if cw else 3)) % 4]

func _npc_try_step(npc: Dictionary, dir: int) -> bool:
    var tile := Vector2i(int(npc["x"]), int(npc["y"]))
    npc["facing"] = dir
    var rx := int(npc.get("range_x", 0))
    var ry := int(npc.get("range_y", 0))
    var home: Vector2i = npc.get("home", tile)
    var target: Vector2i = tile + DIR_VEC[dir]
    if rx > 0 and (target.x < home.x - rx or target.x > home.x + rx):
        return false
    if ry > 0 and (target.y < home.y - ry or target.y > home.y + ry):
        return false
    if rx == 0 and ry == 0:
        return false
    if not _npc_can_move(npc, target, dir):
        return false
    npc["moving"] = true
    npc["move_dir"] = dir
    npc["move_prog"] = 0
    return true

func _npc_can_move(npc: Dictionary, target: Vector2i, dir: int) -> bool:
    if target == _ptile or target == _ptile + (DIR_VEC[_move_dir] if _pmoving else Vector2i.ZERO):
        return false
    if not _npc_at_tile(target, npc).is_empty():
        return false
    var cell := _cell_at(target.x, target.y)
    if bool(cell.get("border", false)) or int(cell.get("collision", 1)) != 0:
        return false
    var cur_cell := _cell_at(int(npc["x"]), int(npc["y"]))
    if _is_dir_blocked(int(cur_cell.get("behavior", 0)), dir, true):
        return false
    if _is_dir_blocked(int(cell.get("behavior", 0)), dir, false):
        return false
    if _elevation_mismatch(int(npc.get("elevation", 3)), cell):
        return false
    return true

# ---------------------------------------------------------------------------
# 野生精灵（按原版 wild_encounters 分布放置）
# ---------------------------------------------------------------------------

func _spawn_wild() -> void:
    _wild_entities.clear()
    var entry: Dictionary = _wild_lookup.get(_cur_name, {})
    if entry.is_empty():
        return
    for s_v in entry.get("spawns", []):
        if not (s_v is Dictionary):
            continue
        var s := s_v as Dictionary
        var sp := str(s.get("species", ""))
        var x := int(s.get("x", 0))
        var y := int(s.get("y", 0))
        _wild_entities.append({
            "index": int(s.get("index", _wild_entities.size())),
            "species": sp, "level": int(s.get("level", 1)),
            "min_level": int(s.get("min_level", 1)), "max_level": int(s.get("max_level", 1)),
            "chance": int(s.get("chance", 0)), "slot": int(s.get("slot", 0)),
            "method": str(s.get("method", "land")), "rod": str(s.get("rod", "")),
            "x": x, "y": y, "elevation": int(s.get("elevation", 3)),
            "visible": wild_mode == "visible",
            "anim_t": (absi(hash(sp + ":" + str(x) + "," + str(y))) % 64) + y * 2,
        })

func _apply_wild_visibility() -> void:
    var vis := wild_mode == "visible"
    for w_v in _wild_entities:
        (w_v as Dictionary)["visible"] = vis

func _reset_wild_encounter_state() -> void:
    _wild_immunity_steps = 0
    _wild_prev_behavior = 0

func _roll(n: int) -> int:
    if n <= 0:
        return 0
    if not _wild_rolls.is_empty():
        return int(_wild_rolls.pop_front()) % n
    return int(_wild_rng.randi() % n)

func _allow_wild_check_on_new_metatile() -> bool:
    # src/wild_encounter.c AllowWildCheckOnNewMetatile：Random() % 100 >= 60 返回 FALSE（60% 放行）
    return _roll(100) < 60

func _ensure_species_data() -> void:
    if _species_data_loaded:
        return
    _species_data_loaded = true
    var p = _read_json("res://data/pokemon.json")
    if p is Dictionary and p.get("species", null) is Dictionary:
        var table: Dictionary = p["species"]
        for k in table.keys():
            var rec = table[k]
            if not (rec is Dictionary):
                continue
            var key := "SPECIES_" + str(k).to_upper()
            var abs_arr: Array = []
            for a in (rec as Dictionary).get("abilities", []):
                abs_arr.append(str(a).to_upper().replace("_", " "))
            _species_abilities[key] = abs_arr
            var types_arr: Array = []
            for t in (rec as Dictionary).get("types", []):
                types_arr.append(str(t).to_upper())
            _species_types[key] = types_arr

func _species_key(s: String) -> String:
    var t := s.strip_edges().to_upper()
    if t.begins_with("SPECIES_"):
        return t
    return "SPECIES_" + t

func _ability_key(raw: String) -> String:
    var s := raw.strip_edges().to_upper()
    if s.begins_with("ABILITY_"):
        s = s.substr(8)
    return s.replace("_", " ")

func _lead_mon() -> Dictionary:
    if player_party.size() > 0 and player_party[0] is Dictionary:
        return player_party[0] as Dictionary
    return {}

func _mon_is_egg(m: Dictionary) -> bool:
    return bool(m.get("egg", false))

func _mon_item(m: Dictionary) -> String:
    var it := str(m.get("item", "")).strip_edges().to_upper()
    if it.begins_with("ITEM_"):
        it = it.substr(5)
    if it == "NONE" or it == "0":
        return ""
    return it

func _mon_ability(m: Dictionary) -> String:
    if m.is_empty() or _mon_is_egg(m):
        return ""
    var raw := str(m.get("ability", ""))
    if raw.strip_edges() != "":
        return _ability_key(raw)
    var sp := str(m.get("species", ""))
    if sp == "":
        return ""
    _ensure_species_data()
    var arr: Array = _species_abilities.get(_species_key(sp), [])
    if arr.size() > 0:
        return str(arr[0])
    return ""

func _is_sandstorm() -> bool:
    var w := str(current_weather).strip_edges().to_upper()
    return w != "" and w.ends_with("SANDSTORM")

func _repel_steps() -> int:
    return int(_vars.get("VAR_REPEL_STEP_COUNT", 0))

func _wild_level_allowed_by_repel(level: int) -> bool:
    # IsWildLevelAllowedByRepel：喷雾生效时，首只存活非蛋宝可梦等级 > 野生等级则不遇敌
    if _repel_steps() <= 0:
        return true
    for p_v in player_party:
        if not (p_v is Dictionary):
            continue
        var m := p_v as Dictionary
        if bool(m.get("egg", false)) or int(m.get("hp", 1)) <= 0:
            continue
        return level >= int(m.get("level", 1))
    return false

func _ability_allows_encounter(level: int) -> bool:
    # IsAbilityAllowingEncounter（Keen Eye / Intimidate）：首宠 >5 级且野生 ≤ 首宠-5 时 50% 跳过
    var lead := _lead_mon()
    if lead.is_empty() or _mon_is_egg(lead):
        return true
    var ab := _mon_ability(lead)
    if ab == "KEEN EYE" or ab == "INTIMIDATE":
        var plv := int(lead.get("level", 1))
        if plv > 5 and level <= plv - 5 and _roll(2) == 0:
            return false
    return true

## 原版 WildEncounterCheck 的遇敌率（rate × 16 经全部修正并封顶 2880）
func _calc_encounter_rate(rate: int) -> int:
    var er := rate * 16
    # 1) 自行车：Mach / Acro Bike × 80%
    if player_bike == "mach" or player_bike == "acro":
        er = er * 80 / 100
    # 2) 香水（笛）：白笛 FLAG_SYS_ENC_UP_ITEM ×1.5，黑笛 FLAG_SYS_ENC_DOWN_ITEM ×0.5
    if _flags.has("FLAG_SYS_ENC_UP_ITEM"):
        er += er / 2
    elif _flags.has("FLAG_SYS_ENC_DOWN_ITEM"):
        er = er / 2
    # 3) 首宠携带 CLEANSE_TAG（洁净之符）× 2 / 3
    var lead := _lead_mon()
    if _mon_item(lead) == "CLEANSE_TAG":
        er = er * 2 / 3
    # 4) 首宠特性
    var ab := _mon_ability(lead)
    if ab == "STENCH":
        er = er / 2
    elif ab == "ILLUMINATE":
        er = er * 2
    elif ab == "WHITE SMOKE":
        er = er / 2
    elif ab == "ARENA TRAP":
        er = er * 2
    elif ab == "SAND VEIL" and _is_sandstorm():
        er = er / 2
    if er > 2880:
        er = 2880
    return er

func get_encounter_rate(rate: int) -> int:
    return _calc_encounter_rate(rate)

func _wild_encounter_check(rate: int) -> bool:
    # WildEncounterCheck：Random() % 2880 < encounterRate（含全部修正）
    return _roll(2880) < _calc_encounter_rate(rate)

func _choose_slot_by_roll(rates: Array, r: int) -> int:
    var acc := 0
    for i in range(rates.size()):
        acc += int(rates[i])
        if r < acc:
            return i
    return maxi(0, rates.size() - 1)

func _choose_wild_mon_index_land() -> int:
    # ChooseWildMonIndex_Land：rand 0–99 按 20/20/10/10/10/10/5/5/4/4/1/1 累计区间选槽
    return _choose_slot_by_roll(_wild_rates_land, _roll(100))

func _choose_wild_mon_index_water_rock() -> int:
    # ChooseWildMonIndex_WaterRock：rand 0–99 按 60/30/5/4/1 累计区间选槽
    return _choose_slot_by_roll(_wild_rates_water, _roll(100))

func _choose_wild_mon_level(min_lv: int, max_lv: int) -> int:
    # ChooseWildMonLevel：min..max 闭区间随机；首宠 Hustle / Vital Spirit / Pressure 时 1/2 取 max
    var mn := mini(min_lv, max_lv)
    var mx := maxi(min_lv, max_lv)
    var r := _roll(mx - mn + 1)
    var lead := _lead_mon()
    if not lead.is_empty() and not _mon_is_egg(lead):
        var ab := _mon_ability(lead)
        if ab == "HUSTLE" or ab == "VITAL SPIRIT" or ab == "PRESSURE":
            if _roll(2) == 0:
                return mx
            if r != 0:
                r -= 1
    return mn + r

func _try_ability_influenced_slot(mons: Array, ability_name: String, want_type: String) -> int:
    # TryGenerateWildMon：Magnet Pull（钢）/ Static（电）首宠 50% 概率强制从对应属性槽位选
    if _mon_ability(_lead_mon()) != ability_name:
        return -1
    if _roll(2) != 0:
        return -1
    _ensure_species_data()
    var valid: Array = []
    for i in range(mons.size()):
        var sp := _species_key(str((mons[i] as Dictionary).get("species", "")))
        var types: Array = _species_types.get(sp, [])
        if want_type in types:
            valid.append(i)
    if valid.is_empty() or valid.size() == mons.size():
        return -1
    return int(valid[_roll(valid.size())])

func _choose_wild_mon_slot(mons: Array, kind: String) -> int:
    if kind == "land":
        var s := _try_ability_influenced_slot(mons, "MAGNET PULL", "STEEL")
        if s >= 0:
            return s
        s = _try_ability_influenced_slot(mons, "STATIC", "ELECTRIC")
        if s >= 0:
            return s
        return _choose_wild_mon_index_land()
    var s2 := _try_ability_influenced_slot(mons, "STATIC", "ELECTRIC")
    if s2 >= 0:
        return s2
    return _choose_wild_mon_index_water_rock()

func _wild_behavior_kind(beh: int) -> String:
    if _wild_water_ids.has(beh):
        return "water"
    if _wild_land_ids.has(beh):
        return "land"
    return ""

## 原版 StandardWildEncounter 的判定部分（不触发对话，返回遭遇信息；空字典 = 未遇敌）
func _standard_wild_encounter(cur_behavior: int, prev_behavior: int) -> Dictionary:
    var kind := _wild_behavior_kind(cur_behavior)
    if kind == "":
        return {}
    var table := get_wild_table()
    var block_v = table.get(kind + "_mons", null)
    if not (block_v is Dictionary):
        return {}
    var block := block_v as Dictionary
    var mons: Array = block.get("mons", [])
    if mons.is_empty():
        return {}
    var rate := int(block.get("rate", 0))
    if prev_behavior != cur_behavior and not _allow_wild_check_on_new_metatile():
        return {}
    if not _wild_encounter_check(rate):
        return {}
    var slot := _choose_wild_mon_slot(mons, kind)
    if slot >= mons.size():
        slot = mons.size() - 1
    var mon: Dictionary = mons[slot] as Dictionary
    var mn := int(mon.get("min_level", 1))
    var mx := int(mon.get("max_level", 1))
    var level := _choose_wild_mon_level(mn, mx)
    # TryGenerateWildMon：WILD_CHECK_REPEL（喷雾等级）→ WILD_CHECK_KEEN_EYE（锐利目光 / 威吓）
    if not _wild_level_allowed_by_repel(level):
        return {}
    if not _ability_allows_encounter(level):
        return {}
    return {
        "index": -1,
        "species": str(mon.get("species", "")),
        "min_level": mn, "max_level": mx,
        "level": level,
        "chance": int(mon.get("chance", 0)),
        "slot": slot, "method": kind, "rod": "",
        "x": _ptile.x, "y": _ptile.y, "elevation": _elevation,
        "visible": false,
    }

## 原版 CheckStandardWildEncounter：前 4 步免疫（累加），之后 StandardWildEncounter，成功后免疫重置
func _check_standard_wild_encounter(cur_behavior: int) -> bool:
    if _script_active or _dialog_open or _fade_mode == "out":
        return false
    if _wild_immunity_steps < 4:
        _wild_immunity_steps += 1
        _wild_prev_behavior = cur_behavior
        return false
    var enc := _standard_wild_encounter(cur_behavior, _wild_prev_behavior)
    _wild_prev_behavior = cur_behavior
    if enc.is_empty():
        return false
    _wild_immunity_steps = 0
    return _begin_wild_encounter(enc)

func set_wild_mode(mode: String) -> bool:
    var m := mode.strip_edges().to_lower()
    if m == "visible" or m == "light" or m == "on" or m == "明雷":
        m = "visible"
    elif m == "hidden" or m == "dark" or m == "off" or m == "暗雷":
        m = "hidden"
    else:
        return false
    if m == wild_mode:
        return true
    wild_mode = m
    _apply_wild_visibility()
    _reset_wild_encounter_state()
    _mode_toast_text = "WILD HIDDEN" if wild_mode == "hidden" else "WILD VISIBLE"
    _mode_toast_t = 90
    queue_redraw()
    return true

func toggle_wild_mode() -> String:
    set_wild_mode("hidden" if wild_mode == "visible" else "visible")
    return wild_mode

func get_wild_mode() -> String:
    return wild_mode

func set_wild_rolls(rolls: Array) -> void:
    _wild_rolls.clear()
    for v in rolls:
        _wild_rolls.append(int(v))

func clear_wild_rolls() -> void:
    _wild_rolls.clear()

func get_wild_immunity_steps() -> int:
    return _wild_immunity_steps

func evaluate_wild_encounter(cur_behavior: int, prev_behavior: int) -> Dictionary:
    return _standard_wild_encounter(cur_behavior, prev_behavior)

func _show_system_message(text: String, kind: String = "system") -> bool:
    if _script_active or _dialog_open:
        return false
    _script_active = true
    _script_label = ""
    _script_kind = kind
    _script_target = {}
    _dialog_pages.clear()
    _append_text_pages(_dialog_pages, text)
    _dialog_page_idx = 0
    _dialog_open = true
    _choice_active = false
    _choice_options.clear()
    _vm_waiting_choice = false
    return true

func _dec_repel_step() -> bool:
    # 原版 UpdateRepelCounter：每步 VAR_REPEL_STEP_COUNT -1，归零时弹出 REPEL 效果消失提示并中止本步
    var steps := _repel_steps()
    if steps <= 0:
        return false
    steps -= 1
    _vars["VAR_REPEL_STEP_COUNT"] = steps
    if steps == 0:
        return _show_system_message("REPEL's effect wore off…", "repel")
    return false

## 自行车：none / mach / acro（Mach、Acro Bike 均使遇敌率 × 80%）
func set_player_bike(mode: String) -> bool:
    var m := mode.strip_edges().to_lower()
    if m == "" or m == "none" or m == "off" or m == "false" or m == "no" or m == "0":
        player_bike = "none"
    elif m == "mach" or m == "mac" or m == "bike" or m == "on" or m == "true" or m == "yes" or m == "1":
        player_bike = "mach"
    elif m == "acro":
        player_bike = "acro"
    else:
        return false
    queue_redraw()
    return true

func get_player_bike() -> String:
    return player_bike

func toggle_bike() -> String:
    if player_bike == "none":
        player_bike = "mach"
        _mode_toast_text = "BIKE ON"
    else:
        player_bike = "none"
        _mode_toast_text = "BIKE OFF"
    _mode_toast_t = 90
    queue_redraw()
    return player_bike

func set_player_party(party: Array) -> void:
    player_party.clear()
    for p_v in party:
        if p_v is Dictionary:
            player_party.append((p_v as Dictionary).duplicate(true))

func get_player_party() -> Array:
    return player_party.duplicate(true)

func set_weather(w: String) -> void:
    current_weather = w.strip_edges().to_upper()

func get_weather() -> String:
    return current_weather

# ---------------------------------------------------------------------------
# 冲浪：面朝 SURFABLE 水面按 A 上浪；在陆地按 A 下浪；水面可用暗雷 water 遇敌
# ---------------------------------------------------------------------------
func _surf_species() -> String:
    if surf_mon != "":
        return surf_mon
    # 自动从队伍挑第一只水属性宝可梦（原版需学会冲浪的宝可梦，此处按属性简化）
    _ensure_species_data()
    for p_v in player_party:
        var p: Dictionary = p_v as Dictionary
        var key := _species_key(str(p.get("species", "")))
        var types: Array = _species_types.get(key, [])
        if types.has("WATER"):
            return key
    return "WAILMER"  # 无队伍时的默认坐骑（183 号道路常见）

func set_surfing(on: bool) -> bool:
    if on == surfing:
        return true
    if on:
        # 上浪：面前必须是可冲浪水面（测试可直接调用强制上浪）
        surfing = true
        _reset_wild_encounter_state()
        _show_toast("SURFING", 90)
    else:
        surfing = false
        _reset_wild_encounter_state()
        _show_toast("STOPPED SURFING", 90)
    queue_redraw()
    return true

func get_surfing() -> bool:
    return surfing

func set_surf_mon(species: String) -> void:
    surf_mon = species.strip_edges().to_upper()

func _show_toast(text: String, frames: int = 90) -> void:
    _mode_toast_text = text
    _mode_toast_t = frames

# ---------------------------------------------------------------------------
# 钓鱼：三档钓竿；对齐 pokeemerald Task_Fishing 状态机与概率参数
# ---------------------------------------------------------------------------
func set_fishing_rod(rod: String) -> bool:
    var r := rod.strip_edges().to_lower()
    if r == "old" or r == "old_rod":
        fishing_rod = "old_rod"
    elif r == "good" or r == "good_rod":
        fishing_rod = "good_rod"
    elif r == "super" or r == "super_rod":
        fishing_rod = "super_rod"
    else:
        return false
    return true

func get_fishing_rod() -> String:
    return fishing_rod

func set_fishing_rolls(rolls: Array) -> void:
    _fishing_rolls.clear()
    for v in rolls:
        _fishing_rolls.append(int(v))

func clear_fishing_rolls() -> void:
    _fishing_rolls.clear()

func _fish_roll(n: int) -> int:
    if _fishing_rolls.is_empty():
        return _roll(n)
    var v := int(_fishing_rolls[0])
    _fishing_rolls.remove_at(0)
    return v % maxi(1, n)

func _fishing_min_rounds() -> int:
    # 原版 minRounds1 + Random()%minRounds2：old=[1,1] good=[2,2] super=[3,3]（近似）
    var lo := 1
    var span := 1
    match fishing_rod:
        "good_rod": lo = 2
        "super_rod": lo = 3
    return lo + _fish_roll(span)

func _fishing_reel_timeout() -> int:
    match fishing_rod:
        "good_rod": return 90
        "super_rod": return 75
    return 100

func _fishing_will_bite() -> bool:
    # 原版 CheckForBite： Illuminate 首宠 → 命中率 85%（Random%100>14）；否则 50%（Random&1）
    var lead := _lead_mon()
    var ab := _mon_ability(lead)
    if ab == "ABILITY_ILLUMINATE":
        return _fish_roll(100) > 14
    return _fish_roll(2) == 1

## 尝试在面向的格子钓鱼；返回是否成功开始（不判定咬钩结果）
func start_fishing() -> bool:
    if _script_active or _dialog_open or _fade_mode == "out" or surfing:
        return false
    var front: Vector2i = _ptile + DIR_VEC[_pdir]
    var cell := _cell_at(front.x, front.y)
    if not _is_fishable(int(cell.get("behavior", 0))):
        return false
    if not _cur_data.has("fishing_mons"):
        var tbl := get_wild_table(_cur_name)
        if tbl.is_empty() or not tbl.has("fishing_mons"):
            return false
    _fishing = {
        "active": true, "rod": fishing_rod, "phase": "cast",
        "timer": 18, "rounds": 0, "min_rounds": _fishing_min_rounds(),
        "msg": "", "msg_t": 0, "result": {},
    }
    _show_toast("CAST!", 40)
    queue_redraw()
    return true

func get_fishing_state() -> Dictionary:
    return _fishing.duplicate(true)

func is_fishing() -> bool:
    return bool(_fishing.get("active", false))

## 玩家在咬钩窗口内按 A 收竿
func reel_in() -> bool:
    if not bool(_fishing.get("active", false)):
        return false
    if str(_fishing.get("phase", "")) != "bite":
        return false
    _resolve_fishing_hook()
    return true

func _resolve_fishing_hook() -> void:
    _fishing["phase"] = "result"
    _fishing["active"] = false
    # 原版 MonOnHook：上钩后从对应竿档的 fishing_mons 选精灵
    var caught := _roll_fishing_mon()
    if caught.is_empty():
        _fishing["msg"] = "It got away…"
        _fishing["result"] = {"ok": false, "text": "It got away…"}
        _show_toast("IT GOT AWAY...", 90)
        return
    _fishing["msg"] = "A POKéMON's on the hook!"
    _fishing["result"] = caught
    # 上钩：直接触发遇敌（同一套 Wild X appeared! 文本 + VM 同步）
    _begin_wild_encounter(caught)

func _roll_fishing_mon() -> Dictionary:
    var tbl := get_wild_table(_cur_name)
    if tbl.is_empty() or not tbl.has("fishing_mons"):
        return {}
    var fm: Dictionary = tbl["fishing_mons"]
    var groups: Dictionary = fm.get("groups", {})
    var key := str(_fishing.get("rod", fishing_rod))
    var mons: Array = groups.get(key, [])
    if mons.is_empty():
        return {}
    var rates: Array = []
    for m_v in mons:
        rates.append(int((m_v as Dictionary).get("chance", 0)))
    var slot := _choose_slot_by_roll(rates, _fish_roll(100))
    if slot < 0 or slot >= mons.size():
        slot = 0
    var mon: Dictionary = mons[slot] as Dictionary
    var mn := int(mon.get("min_level", 1))
    var mx := int(mon.get("max_level", 1))
    return {
        "ok": true, "species": str(mon.get("species", "")),
        "min_level": mn, "max_level": mx,
        "level": _choose_wild_mon_level(mn, mx),
        "chance": int(mon.get("chance", 0)), "slot": slot,
        "method": "fishing", "rod": key,
        "x": _ptile.x, "y": _ptile.y,
    }

func _finish_fishing_after_dialog() -> void:
    _fishing["active"] = false
    _fishing["phase"] = "done"
    queue_redraw()

## 钓鱼状态机推进（每帧由 _tick 驱动）
func _tick_fishing() -> void:
    if not bool(_fishing.get("active", false)):
        return
    var phase := str(_fishing.get("phase", ""))
    var timer := int(_fishing.get("timer", 0)) - 1
    _fishing["timer"] = timer
    if str(_fishing.get("msg", "")) != "":
        _fishing["msg_t"] = int(_fishing.get("msg_t", 0)) + 1
    match phase:
        "cast":
            if timer <= 0:
                _fishing["phase"] = "wait"
                _fishing["rounds"] = 0
        "wait":
            if timer <= 0:
                if int(_fishing.get("rounds", 0)) < int(_fishing.get("min_rounds", 1)):
                    # 原版 moreDotsChance：追加一轮（近似：继续等待）
                    _fishing["rounds"] = int(_fishing.get("rounds", 0)) + 1
                    _fishing["timer"] = 24
                elif _fishing_will_bite():
                    _fishing["phase"] = "bite"
                    _fishing["timer"] = _fishing_reel_timeout()
                    _fishing["msg"] = "Oh! A bite!"
                    _show_toast("OH! A BITE! PRESS A", _fishing_reel_timeout())
                else:
                    _fishing["phase"] = "result"
                    _fishing["active"] = false
                    _fishing["msg"] = "Not even a nibble…"
                    _fishing["result"] = {"ok": false, "text": "Not even a nibble…"}
                    _show_toast("NOT EVEN A NIBBLE...", 100)
        "bite":
            if timer <= 0:
                _fishing["phase"] = "result"
                _fishing["active"] = false
                _fishing["msg"] = "It got away…"
                _fishing["result"] = {"ok": false, "text": "It got away…"}
                _show_toast("IT GOT AWAY...", 90)

## 使用遇敌相关场地道具：WHITE_FLUTE / BLACK_FLUTE（香水利好 / 驱散）、REPEL / SUPER_REPEL / MAX_REPEL（喷雾步数）
func use_encounter_item(item: String) -> bool:
    var it := item.strip_edges().to_upper()
    if it.begins_with("ITEM_"):
        it = it.substr(5)
    match it:
        "WHITE_FLUTE":
            _flags["FLAG_SYS_ENC_UP_ITEM"] = true
            _flags.erase("FLAG_SYS_ENC_DOWN_ITEM")
            return true
        "BLACK_FLUTE":
            _flags["FLAG_SYS_ENC_DOWN_ITEM"] = true
            _flags.erase("FLAG_SYS_ENC_UP_ITEM")
            return true
        "REPEL":
            _vars["VAR_REPEL_STEP_COUNT"] = 100
            return true
        "SUPER_REPEL":
            _vars["VAR_REPEL_STEP_COUNT"] = 200
            return true
        "MAX_REPEL":
            _vars["VAR_REPEL_STEP_COUNT"] = 250
            return true
    return false

# ===========================================================================
# 场地玩法：跳台翻越 / 冲浪 / 钓鱼 / 自行车骑行
# （判定对齐 pokeemerald: field_player_avatar.c / event_object_movement.c /
#   metatile_behavior.c / wild_encounter.c）
# ===========================================================================

# 目标格的 ledge 跳跃方向：GetLedgeJumpDirection(x, y, direction)
# 原版：玩家所在格为 MB_JUMP_x 时，朝 x 方向可跳下（2 格远）
func _ledge_jump_dir(behavior: int) -> int:
    if behavior == _beh("MB_JUMP_SOUTH"):
        return DIR_S
    if behavior == _beh("MB_JUMP_NORTH"):
        return DIR_N
    if behavior == _beh("MB_JUMP_WEST"):
        return DIR_W
    if behavior == _beh("MB_JUMP_EAST"):
        return DIR_E
    return 0

# 强制位移方向：走上 MB_WALK_x / MB_SLIDE_x 时自动前进（冰面为 SLIDE）
func _forced_move_dir(behavior: int) -> int:
    if behavior == _beh("MB_WALK_SOUTH") or behavior == _beh("MB_SLIDE_SOUTH"):
        return DIR_S
    if behavior == _beh("MB_WALK_NORTH") or behavior == _beh("MB_SLIDE_NORTH"):
        return DIR_N
    if behavior == _beh("MB_WALK_WEST") or behavior == _beh("MB_SLIDE_WEST"):
        return DIR_W
    if behavior == _beh("MB_WALK_EAST") or behavior == _beh("MB_SLIDE_EAST"):
        return DIR_E
    return 0

func _is_slide_behavior(behavior: int) -> bool:
    return behavior == _beh("MB_SLIDE_SOUTH") or behavior == _beh("MB_SLIDE_NORTH") \
        or behavior == _beh("MB_SLIDE_WEST") or behavior == _beh("MB_SLIDE_EAST")

# 可冲浪水面：sTileBitAttributes SURFABLE（与 _wild_water_ids 同源）
func _is_surfable(behavior: int) -> bool:
    return _wild_water_ids.has(behavior) or behavior == _beh("MB_WATERFALL") \
        or behavior == _beh("MB_SOOTOPOLIS_DEEP_WATER") or behavior == _beh("MB_NO_SURFACING") \
        or behavior == _beh("MB_EASTWARD_CURRENT") or behavior == _beh("MB_WESTWARD_CURRENT") \
        or behavior == _beh("MB_NORTHWARD_CURRENT") or behavior == _beh("MB_SOUTHWARD_CURRENT")

# 可钓鱼水面：MetatileBehavior_IsSurfableFishableWater
func _is_fishable(behavior: int) -> bool:
    return behavior == _beh("MB_POND_WATER") or behavior == _beh("MB_OCEAN_WATER") \
        or behavior == _beh("MB_INTERIOR_DEEP_WATER") or behavior == _beh("MB_DEEP_WATER") \
        or behavior == _beh("MB_SOOTOPOLIS_DEEP_WATER") \
        or behavior == _beh("MB_EASTWARD_CURRENT") or behavior == _beh("MB_WESTWARD_CURRENT") \
        or behavior == _beh("MB_NORTHWARD_CURRENT") or behavior == _beh("MB_SOUTHWARD_CURRENT")

# 当前玩家形态对应的 gfx id（绘制用）
func _player_gfx_id() -> String:
    var male := player_gender != "FEMALE"
    if _fishing.get("active", false):
        return "OBJ_EVENT_GFX_MAY_FISHING" if not male else "OBJ_EVENT_GFX_BRENDAN_FISHING"
    if surfing:
        return "OBJ_EVENT_GFX_MAY_SURFING" if not male else "OBJ_EVENT_GFX_BRENDAN_SURFING"
    # 跳跃（jump_right / ledge 跳）沿用普通行走贴图：原版 InitJumpRegular 只切换 Go<dir> 行走动画，
    # FIELD_MOVE 贴图是使用密传机/野外技能“取出精灵球”的专用动作，不用于跳跃。
    if player_bike == "mach":
        return "OBJ_EVENT_GFX_MAY_MACH_BIKE" if not male else "OBJ_EVENT_GFX_BRENDAN_MACH_BIKE"
    if player_bike == "acro":
        return "OBJ_EVENT_GFX_MAY_ACRO_BIKE" if not male else "OBJ_EVENT_GFX_BRENDAN_ACRO_BIKE"
    return "OBJ_EVENT_GFX_MAY_NORMAL" if not male else "OBJ_EVENT_GFX_BRENDAN_NORMAL"

func _wild_icon_tex(species: String) -> Texture2D:
    if _wild_icon_cache.has(species):
        return _wild_icon_cache[species] as Texture2D
    var path := OVERWORLD_ASSET_DIR + "pokemon/" + species.to_lower() + ".png"
    var tex: Texture2D = _get_tex(path)
    _wild_icon_cache[species] = tex
    return tex

func _wild_at_tile(tile: Vector2i) -> Dictionary:
    for w_v in _wild_entities:
        var w := w_v as Dictionary
        if not bool(w.get("visible", true)):
            continue
        if int(w.get("x", -1)) == tile.x and int(w.get("y", -1)) == tile.y:
            return w
    return {}

func _begin_wild_encounter(w: Dictionary) -> bool:
    if _script_active or _dialog_open or _fade_mode == "out":
        return false
    _script_active = true
    _script_label = ""
    _script_kind = "wild"
    _script_target = w
    _dialog_pages.clear()
    _append_text_pages(_dialog_pages, "Wild %s appeared!" % str(w.get("species", "")))
    _dialog_page_idx = 0
    _dialog_open = true
    _choice_active = false
    _choice_options.clear()
    _vm_waiting_choice = false
    _last_wild_encounter = {
        "species": str(w.get("species", "")), "level": int(w.get("level", 1)),
        "chance": int(w.get("chance", 0)), "slot": int(w.get("slot", 0)),
        "method": str(w.get("method", "")), "rod": str(w.get("rod", "")),
        "x": int(w.get("x", 0)), "y": int(w.get("y", 0)),
    }
    if _vm != null:
        _vm.wild_battle = {
            "species": "SPECIES_" + str(w.get("species", "")),
            "level": int(w.get("level", 1)), "item": "ITEM_NONE",
        }
    return true

func _draw_wild(w: Dictionary, world_px: Vector2, cam: Vector2) -> void:
    var tex := _wild_icon_tex(str(w.get("species", "")))
    if tex == null:
        return
    var frame := int(int(w.get("anim_t", 0)) / 32) % 2
    # 原版宝可梦 icon 为 32×64 垂直排列两帧 32×32（动画 1 / 动画 2）
    var src := Rect2(0, frame * 32, 32, 32)
    var dst := Rect2((world_px - cam + Vector2(-8, -16)).floor(), Vector2(32, 32))
    draw_texture_rect_region(tex, dst, src)

# ---------------------------------------------------------------------------
# 脚本 / 对话
# ---------------------------------------------------------------------------

func _begin_script(label: String, kind: String, target: Dictionary = {}) -> bool:
    if label == "" or label == "0x0" or label == "NULL":
        return false
    if _script_active or _dialog_open:
        return false
    _script_active = true
    _script_label = label
    _script_kind = kind
    _script_target = target
    _dialog_pages.clear()
    _dialog_page_idx = 0
    _choice_active = false
    _vm_waiting_choice = false
    _vm_waiting_special = false
    _wall_clock_open = false
    _wall_clock_confirm = false
    _wall_clock_pending_kind = ""
    if _vm != null:
        _vm.special_wait = ""
    _pending_trainer_battle = {}
    _pending_wild_battle_req = {}
    if label == "LittlerootTown_EventScript_StepOffTruckMale" or label == "LittlerootTown_EventScript_StepOffTruckFemale":
        # 原版 GoInsideWithMom（下卡车跳跃 → 妈妈出门 → 对话 → 一起进屋）：需要逐帧动画 / 门开合 /
        # 对话等待，脚本 VM 同步执行无法表现，交给逐帧过场状态机（流程与标志位与原版一致）。
        _script_kind = "cutscene"
        _start_intro_cutscene(label.ends_with("Female"))
        return true
    if label == "LittlerootTown_BrendansHouse_1F_EventScript_EnterHouseMovingIn" or label == "LittlerootTown_MaysHouse_1F_EventScript_EnterHouseMovingIn":
        # 进屋后 1F 门口对话（原版 EnterHouseMovingIn）：先 msgbox → 妈妈/玩家转向 → 再 msgbox →
        # 置 INTRO_STATE=4 → 玩家 walk_up 进屋。脚本 VM 同步执行会提前把玩家挪走/朝向错乱，
        # 这里改用逐帧过场状态机保证人物位置、朝向与触发时机与原版一致。
        _script_kind = "cutscene"
        _start_movein_cutscene(label.begins_with("LittlerootTown_MaysHouse_1F"))
        return true
    var st := _vm_state_for(_cur_name)
    var st_vars: Dictionary = st.get("vars", {}) as Dictionary
    st_vars["VAR_FACING"] = _pdir
    if kind == "object":
        st_vars["VAR_LAST_TALKED"] = int(target.get("index", -1)) + 1
    else:
        st_vars["VAR_LAST_TALKED"] = 0
    st["vars"] = st_vars
    _vm.start(label, st)
    _log_cursor = 0
    _run_vm_session()
    return true

func _run_vm_session() -> void:
    _vm.run(4000)
    _sync_vm_state()
    _refresh_npc_visibility()
    _sync_vm_objects_to_npcs()
    var new_pages: Array = []
    var waiting_choice := false
    var logs: Array = _vm.log
    while _log_cursor < logs.size():
        var e: Dictionary = logs[_log_cursor]
        _log_cursor += 1
        var kind := str(e.get("kind", ""))
        if kind == "say":
            _append_text_pages(new_pages, str(e.get("text", "")))
        elif kind == "battle":
            if e.has("trainer"):
                var tid := str(e.get("trainer", ""))
                if _vm != null:
                    tid = _vm._trainer_id(tid)
                _pending_trainer_battle = {
                    "trainer_id": tid, "name": str(e.get("name", "")),
                    "class_name": str(e.get("class", "")), "party": e.get("party", []),
                    "prize_money": int(e.get("prize_money", 0)),
                }
                # 原版训练家战开场：对手队伍全部登记图鉴 seen
                _pdx_ensure_data()
                for sp_v in (e.get("party_species", []) as Array):
                    _pdx_mark_seen_key(str(sp_v))
            elif bool(e.get("wild", false)):
                var wsp := str(e.get("species", ""))
                _pending_wild_battle_req = {
                    "species": wsp, "level": int(e.get("level", 5)),
                    "method": "legendary" if str(e.get("text", "")).contains("出现了") else "static",
                }
                _pdx_mark_seen_key(wsp)
        elif kind == "field_effect":
            _on_vm_field_effect(e)
        elif kind == "berry_tree":
            _on_vm_berry_tree(e)
        elif kind == "step_callback":
            _on_vm_step_callback(str(e.get("callback", "")))
        elif kind == "error":
            new_pages.append(["..."])
    if _vm.status == "waiting_input":
        waiting_choice = true
    if _vm.status == "waiting_special":
        if new_pages.is_empty():
            _dialog_open = false
            _open_wall_clock_pending()
        else:
            _dialog_pages = new_pages
            _dialog_page_idx = 0
            _dialog_open = true
            _vm_waiting_choice = false
            _vm_waiting_special = true
        return
    if new_pages.is_empty():
        if waiting_choice:
            _show_choices_from_vm()
        else:
            _finish_script()
        return
    _dialog_pages = new_pages
    _dialog_page_idx = 0
    _dialog_open = true
    _vm_waiting_choice = waiting_choice
    if waiting_choice:
        _choice_active = true
        _choice_options = _vm.input_options.duplicate(true)
        _choice_idx = 0

func _append_text_pages(out: Array, text: String) -> void:
    var lines := _wrap_text(text, 204)
    if lines.is_empty():
        return
    var i := 0
    while i < lines.size():
        var pg: Array = [lines[i]]
        if i + 1 < lines.size():
            pg.append(lines[i + 1])
        out.append(pg)
        i += 2

func _wrap_text(text: String, max_px: int) -> Array:
    var out: Array = []
    var raw_lines := text.split("\n")
    for rl in raw_lines:
        var s := str(rl).replace("\r", "")
        if s.strip_edges() == "":
            if out.size() > 0:
                out.append("")
            continue
        var cur := ""
        var cur_w := 0
        for ch in s:
            var cw := _char_width(ch)
            if cur_w + cw > max_px and cur != "":
                # 优先在最近空格断开
                var sp := cur.rfind(" ")
                if sp > 0:
                    out.append(cur.substr(0, sp))
                    cur = cur.substr(sp + 1)
                    cur_w = _text_px_width(cur)
                else:
                    out.append(cur)
                    cur = ""
                    cur_w = 0
            cur += ch
            cur_w += cw
        out.append(cur)
    return out

func _show_choices_from_vm() -> void:
    _choice_active = true
    _choice_options = _vm.input_options.duplicate(true)
    _choice_idx = 0
    _dialog_open = true

func _finish_script() -> void:
    var was_wild := _script_kind == "wild"
    _script_active = false
    _dialog_open = false
    _choice_active = false
    _vm_waiting_choice = false
    _vm_waiting_special = false
    _dialog_pages.clear()
    _pending_after_dialog = ""
    # 初始宝可梦选择后的第一战（原版 CB2_StartFirstBattle：野生 ZIGZAGOON Lv.2），战后继续执行脚本 warp
    if _vm != null and str(_vm.aux_state.get("first_battle", "")) != "" and change_scene_on_close and not _battle_entered:
        var fb_sp := str(_vm.aux_state.get("first_battle", ""))
        _vm.aux_state.erase("first_battle")
        if not _vm.warp_requests.is_empty():
            Engine.set_meta("overworld_post_battle_warp", (_vm.warp_requests[_vm.warp_requests.size() - 1] as Dictionary).duplicate(true))
            _vm.warp_requests.clear()
        _pending_wild_battle_req = {"species": fb_sp, "level": 2, "method": "first_battle"}
        _enter_battle("wild")
        return
    # 脚本请求的传送（warp / 小岛 / 缆车 / Safari 入口等）优先执行
    if _vm != null and not _vm.warp_requests.is_empty():
        var wreq: Dictionary = _vm.warp_requests[_vm.warp_requests.size() - 1] as Dictionary
        _vm.warp_requests.clear()
        _apply_vm_warp(wreq)
        return
    # 真实游戏流程：野生遇敌 / 训练家战 / 定点脚本战斗结束后切入战斗场景（测试用 change_scene_on_close=false 门控）
    if change_scene_on_close and not _battle_entered:
        if not _pending_trainer_battle.is_empty():
            _enter_battle("trainer")
        elif was_wild or not _pending_wild_battle_req.is_empty():
            _enter_battle("wild")

func _rotate_encryption_key() -> int:
    _encryption_key = GameSystemsScript.generate_encryption_key()
    return _encryption_key


func _enter_battle(kind: String = "") -> void:
    _battle_entered = true
    # 原版 CB2_InitBattle → MoveSaveBlocks_ResetHeap：战斗初始化轮换加密密钥
    _rotate_encryption_key()
    var enc := _build_battle_encounter(kind)
    if enc.is_empty():
        _battle_entered = false
        return
    Engine.set_meta("battle_encounter", enc)
    Engine.set_meta("overworld_gs", _gs.duplicate(true))
    Engine.set_meta("overworld_vars", _vars.duplicate(true))
    Engine.set_meta("overworld_flags", _flags.duplicate(true))
    Engine.set_meta("overworld_trainer_id", player_trainer_id)
    if _vm != null:
        Engine.set_meta("overworld_bag", _vm.bag.duplicate(true))
        Engine.set_meta("overworld_money", int(_vm.money))
    if not _battle_resume.is_empty():
        Engine.set_meta("overworld_battle_resume", _battle_resume.duplicate(true))
        _battle_resume = {}
    get_tree().change_scene_to_file(BATTLE_SCENE_PATH)

func _build_battle_encounter(kind: String = "") -> Dictionary:
    var enc := {
        "foe_species": "POOCHYENA", "foe_level": 5, "foe_item": "NONE",
        "method": "", "terrain": _terrain_for_encounter(""),
        "weather": _battle_weather_for_encounter(),
        "party": player_party.duplicate(true),
        "return_map": _cur_name,
        "return_x": _ptile.x, "return_y": _ptile.y, "return_dir": _pdir,
        "player_gender": player_gender,
    }
    if kind == "trainer" and not _pending_trainer_battle.is_empty():
        var tid := str(_pending_trainer_battle.get("trainer_id", ""))
        var rec: Dictionary = _trainers_by_id.get(tid, {}) if tid != "" else {}
        if _pending_trainer_battle.has("trainer_record") and (_pending_trainer_battle["trainer_record"] is Dictionary):
            rec = (_pending_trainer_battle["trainer_record"] as Dictionary).duplicate(true)
            enc["trainer_record"] = rec.duplicate(true)
            if bool(rec.get("ecard", false)):
                enc["ecard"] = true
                enc["trainer_name"] = str(rec.get("name", ""))
        var members: Array = rec.get("party", []) if rec.get("party", []) is Array else []
        var first: Dictionary = members[0] if members.size() > 0 and members[0] is Dictionary else {}
        var fsp := str(first.get("species", "")).replace("SPECIES_", "")
        if fsp == "":
            fsp = "POOCHYENA"
        enc["foe_species"] = fsp
        enc["foe_level"] = int(first.get("level", 5))
        enc["foe_item"] = _normalize_enc_item(str(first.get("item", "")))
        enc["trainer_id"] = tid
        enc["method"] = "trainer"
        _pdx_ensure_data()
        for vm_v in members:
            if vm_v is Dictionary:
                _pdx_mark_seen_key(str((vm_v as Dictionary).get("species", "")))
        var dbl := bool(rec.get("double_battle", false)) and members.size() >= 2
        if dbl:
            enc["doubles"] = true
            var ft: Array = []
            for mi in range(mini(2, members.size())):
                var mm: Dictionary = members[mi] as Dictionary
                ft.append({"species": str(mm.get("species", "")).replace("SPECIES_", ""), "level": int(mm.get("level", 5)), "item": _normalize_enc_item(str(mm.get("item", "")))})
            enc["foe_team"] = ft
        _pending_trainer_battle = {}
    else:
        var w: Dictionary = {}
        if not _pending_wild_battle_req.is_empty():
            w = _pending_wild_battle_req.duplicate(true)
            _pending_wild_battle_req = {}
        elif not _last_wild_encounter.is_empty():
            w = _last_wild_encounter.duplicate(true)
        elif _script_target is Dictionary:
            w = _script_target.duplicate(true)
        var species := str(w.get("species", "")).replace("SPECIES_", "")
        if species == "" and _vm != null:
            species = str(_vm.wild_battle.get("species", "")).replace("SPECIES_", "")
        if species == "":
            return {}
        enc["foe_species"] = species
        enc["foe_level"] = int(w.get("level", int(_vm.wild_battle.get("level", 5)) if _vm != null else 5))
        enc["foe_item"] = _normalize_enc_item(str(w.get("item", "NONE")))
        enc["method"] = str(w.get("method", ""))
        enc["terrain"] = _terrain_for_encounter(str(w.get("method", "")))
        _pdx_mark_seen_key(species)
    if bool((_gs.get("safari", {}) as Dictionary).get("active", false)) and (enc["method"] == "wild" or enc["method"] == "" or enc["method"] == "static"):
        enc["safari"] = true
        enc["safari_balls"] = int((_gs["safari"] as Dictionary).get("balls", 0))
    if str(enc.get("method", "")) == "first_battle":
        enc["first_battle"] = true
    return enc

func _normalize_enc_item(raw_item: String) -> String:
    var it := raw_item.strip_edges().to_upper()
    if it == "" or it == "NONE" or it == "ITEM_NONE" or it == "0":
        return "NONE"
    if it.begins_with("ITEM_"):
        it = it.substr(5)
    return it

func _terrain_for_encounter(method: String) -> String:
    # 按原版 BattleSetup_GetEnvironmentId 规则判定 10 种战斗环境
    var cell := _cell_at(_ptile.x, _ptile.y)
    var b := int(cell.get("behavior", 0))
    var bname := _behavior_name(b).to_upper()
    if not bname.begins_with("MB_"):
        bname = "MB_" + bname
    if bname == "MB_TALL_GRASS":
        return "tall_grass"
    if bname.begins_with("MB_LONG_GRASS"):
        return "long_grass"
    if bname == "MB_SAND" or bname == "MB_DEEP_SAND":
        return "sand"
    var meta: Dictionary = _cur_data
    if not meta.has("map_type"):
        meta = _maps_by_id.get("MAP_" + _cur_name, {}) as Dictionary
    var mtype := str(meta.get("map_type", ""))
    var surf_names := [
        "MB_POND_WATER", "MB_INTERIOR_DEEP_WATER", "MB_DEEP_WATER", "MB_WATERFALL",
        "MB_SOOTOPOLIS_DEEP_WATER", "MB_OCEAN_WATER", "MB_SHALLOW_WATER",
        "MB_SEAWEED", "MB_SEAWEED_NO_SURFACING",
    ]
    var surfable := surf_names.has(bname)
    match mtype:
        "MAP_TYPE_TOWN", "MAP_TYPE_CITY", "MAP_TYPE_ROUTE":
            pass
        "MAP_TYPE_UNDERGROUND":
            if bname == "MB_INDOOR_ENCOUNTER":
                return "building"
            if surfable:
                return "pond_water"
            return "cave"
        "MAP_TYPE_INDOOR", "MAP_TYPE_SECRET_BASE":
            return "building"
        "MAP_TYPE_UNDERWATER":
            return "underwater"
        "MAP_TYPE_OCEAN_ROUTE":
            if surfable:
                return "water"
            return "plain"
        _:
            pass
    if bname == "MB_DEEP_WATER" or bname == "MB_OCEAN_WATER":
        return "water"
    if surfable:
        return "pond_water"
    if bname == "MB_MOUNTAIN_TOP":
        return "rock"
    if bname.contains("BRIDGE_OVER"):
        if bname.contains("OCEAN"):
            return "water"
        return "pond_water"
    if _cur_name == "Route113":
        return "sand"
    var w := str(current_weather).strip_edges().to_upper()
    if w.contains("SANDSTORM"):
        return "sand"
    return "plain"

func _battle_weather_for_encounter() -> String:
    # 仅把具有战斗效果的野外天气带入战斗（原版 WEATHER_SUNNY/SHADE/FOG/ASH 只是氛围）
    var w := str(current_weather).strip_edges().to_upper()
    if w == "":
        w = str(_cur_data.get("weather", "")).strip_edges().to_upper()
    if w.contains("RAIN") or w.contains("SANDSTORM") or w.contains("HAIL") or w.contains("SNOW"):
        return w
    return ""

func _dialog_lines() -> Array:
    if _dialog_pages.size() > 0 and _dialog_page_idx >= 0 and _dialog_page_idx < _dialog_pages.size():
        return _dialog_pages[_dialog_page_idx]
    return []

func is_dialog_open() -> bool:
    return _dialog_open

func get_dialog_text() -> String:
    return "\n".join(_dialog_lines())

func get_choice_options() -> Array:
    var out: Array = []
    if not _choice_active:
        return out
    for o in _choice_options:
        out.append(str((o as Dictionary).get("text", "")))
    return out

func advance_dialog() -> void:
    if not _dialog_open:
        return
    if _dialog_page_idx + 1 < _dialog_pages.size():
        _dialog_page_idx += 1
        return
    if _choice_active:
        _confirm_choice()
        return
    if _vm_waiting_choice:
        _choice_active = true
        _choice_idx = 0
        return
    if _vm_waiting_special:
        _dialog_open = false
        _dialog_pages.clear()
        _dialog_page_idx = 0
        _vm_waiting_special = false
        _open_wall_clock_pending()
        return
    if not _intro_cut.is_empty() and str(_intro_cut.get("phase", "")) == "talk":
        # 开场过场的妈妈对话：关闭对话框后继续过场（不结束脚本 / 不触发传送）
        _dialog_open = false
        _dialog_pages.clear()
        _dialog_page_idx = 0
        _intro_cut["phase"] = "after_talk"
        _intro_cut["t"] = 0
        return
    if not _movein_cut.is_empty():
        # 1F 门口进屋对话：关闭当前 msgbox 后按原版脚本继续（转向 / 第二段对话 / 走上前）
        _dialog_open = false
        _dialog_pages.clear()
        _dialog_page_idx = 0
        _advance_movein_dialog()
        return
    _finish_script()

func _confirm_choice() -> void:
    if not _choice_active or _choice_options.is_empty():
        return
    var idx := clampi(_choice_idx, 0, _choice_options.size() - 1)
    var ok := _vm.choose(idx)
    _choice_active = false
    _choice_options = []
    _dialog_open = false
    _dialog_pages.clear()
    _dialog_page_idx = 0
    if not ok:
        _finish_script()
        return
    _run_vm_session()

func move_choice(delta: int) -> void:
    if not _choice_active or _choice_options.is_empty():
        return
    _choice_idx = (_choice_idx + delta + _choice_options.size()) % _choice_options.size()

func choose_option(index: int) -> void:
    if _choice_active:
        _choice_idx = index
        _confirm_choice()

# ---------------------------------------------------------------------------
# 碎岩（原版 fldeff_rocksmash.c / wild_encounter.c RockSmashWildEncounter）
# ---------------------------------------------------------------------------

## 面前格是否有可碎岩石（OBJ_EVENT_GFX_BREAKABLE_ROCK 对象事件）
func _breakable_rock_at(tile: Vector2i) -> Dictionary:
    for npc_v in _npcs:
        var d := npc_v as Dictionary
        if not bool(d.get("visible", true)):
            continue
        if int(d.get("x", -1)) != tile.x or int(d.get("y", -1)) != tile.y:
            continue
        var gfx := str(d.get("gfx", ""))
        var oe_gfx := str((d.get("data", {}) as Dictionary).get("graphics_id", ""))
        if gfx == "OBJ_EVENT_GFX_BREAKABLE_ROCK" or oe_gfx == "OBJ_EVENT_GFX_BREAKABLE_ROCK":
            return d
    return {}

func _rock_roll(n: int) -> int:
    if _rock_smash_rolls.is_empty():
        return _rng.randi_range(0, n - 1)
    var v := int(_rock_smash_rolls[0])
    _rock_smash_rolls.remove_at(0)
    return (v % n) if n > 0 else 0

func set_rock_smash_rolls(rolls: Array) -> void:
    _rock_smash_rolls.clear()
    for v in rolls:
        _rock_smash_rolls.append(int(v))

func clear_rock_smash_rolls() -> void:
    _rock_smash_rolls.clear()

func set_has_rock_smash(on: bool) -> void:
    player_has_rock_smash = on

func get_has_rock_smash() -> bool:
    return player_has_rock_smash

func is_rock_smashing() -> bool:
    return bool(_rock_smash.get("active", false))

func get_rock_smash_state() -> Dictionary:
    return _rock_smash.duplicate(true)

## 使用碎岩：播放 4 帧破碎动画，隐藏岩石（置 flag），再按 rock_smash_mons 表判定遇敌。
func use_rock_smash() -> bool:
    if _script_active or _dialog_open or _fade_mode == "out":
        return false
    if not player_has_rock_smash:
        _show_system_message("ROCK SMASH can't be used here.", "system")
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    var front: Vector2i = _ptile + DIR_VEC[_pdir]
    var rock := _breakable_rock_at(front)
    if rock.is_empty():
        return false
    _rock_smash = {
        "active": true, "npc_index": int(rock.get("index", -1)),
        "tile": front, "phase": 0, "timer": 0, "result": {},
    }
    _pmoving = false
    _pprog = 0
    return true

## 每帧推进碎岩动画（由 _tick 驱动）：4 相位各 8 tick，共 32 tick。
func _tick_rock_smash() -> void:
    if _rock_smash.is_empty() or not bool(_rock_smash.get("active", false)):
        return
    _rock_smash["timer"] = int(_rock_smash.get("timer", 0)) + 1
    var t := int(_rock_smash["timer"])
    _rock_smash["phase"] = clampi(t / 8, 0, 3)
    if t < 32:
        return
    # 动画结束：隐藏岩石对象（写入原版 flag），随后判定遇敌
    var idx := int(_rock_smash.get("npc_index", -1))
    if idx >= 0 and idx < _npcs.size():
        var d := _npcs[idx] as Dictionary
        var flag := str(d.get("flag", "0"))
        if flag != "" and flag != "0":
            _flags[flag] = true
        d["visible"] = false
    var enc := _roll_rock_smash_encounter()
    _rock_smash["result"] = enc
    _rock_smash["active"] = false
    var tile: Vector2i = _rock_smash.get("tile", _ptile)
    if bool(enc.get("ok", false)):
        # 借用野生遇敌对话 → 战斗场景衔接（method=rock_smash）
        var w := {
            "species": str(enc.get("species", "")), "level": int(enc.get("level", 5)),
            "chance": int(enc.get("chance", 0)), "slot": int(enc.get("slot", 0)),
            "method": "rock_smash", "rod": "", "x": tile.x, "y": tile.y,
        }
        _last_wild_encounter = w.duplicate()
        _begin_wild_encounter(w)
    else:
        _show_system_message("Nothing happened.", "system")
    _refresh_npc_visibility()

## 按原版 rock_smash_mons 表判定遇敌：rate×16/2880（ignoreAbility=TRUE 跳过特性），5 槽 [60,30,5,4,1]。
func _roll_rock_smash_encounter() -> Dictionary:
    var tbl := get_wild_table(_cur_name)
    if tbl.is_empty() or not tbl.has("rock_smash_mons"):
        return {"ok": false, "reason": "no_table"}
    var info: Dictionary = tbl["rock_smash_mons"]
    var rate := int(info.get("rate", 0))
    var mons: Array = info.get("mons", [])
    if mons.is_empty():
        return {"ok": false, "reason": "no_mons"}
    # WildEncounterCheck(rate, ignoreAbility=TRUE)：自行车 / 笛 / 洁净符修正，跳过特性修正
    var chance := rate * 16
    if player_bike != "none":
        chance = chance * 80 / 100
    if _flags.has("FLAG_SYS_ENC_UP_ITEM"):
        chance += chance / 2
    elif _flags.has("FLAG_SYS_ENC_DOWN_ITEM"):
        chance = chance / 2
    var lead := _lead_mon()
    if _mon_item(lead) == "CLEANSE_TAG":
        chance = chance * 2 / 3
    if _rock_roll(2880) >= chance:
        return {"ok": false, "reason": "rate", "chance": chance}
    var slot := _choose_slot_by_roll([60, 30, 5, 4, 1], _rock_roll(100))
    slot = clampi(slot, 0, mons.size() - 1)
    var mon: Dictionary = mons[slot]
    var level := _choose_wild_mon_level(int(mon.get("min_level", 5)), int(mon.get("max_level", 5)))
    # 喷雾 / 锐利目光（原版 WILD_CHECK_REPEL | WILD_CHECK_KEEN_EYE）
    if not _wild_level_allowed_by_repel(level):
        return {"ok": false, "reason": "repel"}
    if not _ability_allows_encounter(level):
        return {"ok": false, "reason": "keen_eye"}
    return {
        "ok": true, "species": str(mon.get("species", "")), "level": level,
        "chance": chance, "slot": slot, "method": "rock_smash",
    }

func _npc_trainer_id(script_label: String) -> String:
    if _vm == null or script_label == "":
        return ""
    var cmds: Array = _vm._get_cmds(script_label)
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


func _trainer_id_defeated(tid: String) -> bool:
    if tid == "": return false
    var t := tid.strip_edges()
    var short := t.substr(8) if t.begins_with("TRAINER_") else t
    return _flags.has("TRAINER_FLAG:" + t) or _flags.has("TRAINER_FLAG:TRAINER_" + short) or _flags.has("TRAINER_FLAG:" + short)


func _npc_trainer_sees_player(npc: Dictionary, sight: int, dir: int) -> bool:
    var base := Vector2i(int(npc.get("x", 0)), int(npc.get("y", 0)))
    var vec: Vector2i = DIR_VEC[dir] as Vector2i
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    for step in range(1, sight + 1):
        var tile := base + vec * step
        if tile == _ptile:
            return true
        if tile.x < 0 or tile.y < 0 or tile.x >= w or tile.y >= h:
            return false
        if int(_cell_at(tile.x, tile.y).get("collision", 0)) != 0:
            return false
        for other_v in _npcs:
            var other := other_v as Dictionary
            if other == npc or not bool(other.get("visible", true)):
                continue
            if int(other.get("x", -1)) == tile.x and int(other.get("y", -1)) == tile.y:
                return false
    return false


## 原版 CheckForTrainersWantingBattle：NORMAL 单向视野；BURIED / SEE_ALL_DIRECTIONS 四向视野。
## 埋地训练家在发现玩家后弹出（切换为 FACE_* movementType 并面向玩家），再进入训练家战。
func check_trainer_sight() -> bool:
    if _script_active or _dialog_open or _fade_mode != "none":
        return false
    var matches: Array = []
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if not bool(npc.get("visible", true)):
            continue
        var oe: Dictionary = npc.get("data", {}) as Dictionary
        var ttype := str(oe.get("trainer_type", ""))
        if ttype != "TRAINER_TYPE_NORMAL" and ttype != "TRAINER_TYPE_BURIED" and ttype != "TRAINER_TYPE_SEE_ALL_DIRECTIONS":
            continue
        if bool(npc.get("moving", false)):
            continue
        var script := str(npc.get("script", ""))
        if script == "" or script == "0x0":
            continue
        var tid := _npc_trainer_id(script)
        if tid != "" and _trainer_id_defeated(tid):
            continue
        var sight := _parse_int_token(str(oe.get("trainer_sight_or_berry_tree_id", "0")))
        if sight <= 0:
            continue
        var dirs: Array = []
        if ttype == "TRAINER_TYPE_NORMAL":
            dirs = [int(npc.get("facing", DIR_S))]
        else:
            dirs = [DIR_S, DIR_N, DIR_W, DIR_E]
        var found_dir := 0
        for d in dirs:
            if _npc_trainer_sees_player(npc, sight, int(d)):
                found_dir = int(d)
                break
        if found_dir != 0:
            matches.append({"npc": npc, "script": script, "dir": found_dir, "buried": ttype == "TRAINER_TYPE_BURIED"})
    if matches.is_empty():
        return false
    _trainer_ret_scripts = matches.size()
    _pending_chain_scripts.clear()
    for i in range(1, matches.size()):
        _pending_chain_scripts.append(str((matches[i] as Dictionary).get("script", "")))
    for m_v in matches:
        var m := m_v as Dictionary
        var npc := m["npc"] as Dictionary
        var dir := int(m["dir"])
        if bool(m.get("buried", false)):
            var nmt := _face_movement_type(dir)
            npc["facing"] = dir
            npc["movement_type"] = nmt
            npc["revealed"] = true
            npc["visible"] = true
            var idx := int(npc.get("index", -1))
            var lid := str(npc.get("local_id", ""))
            if idx >= 0:
                _obj_state_put(idx, lid, "facing", dir)
                _obj_state_put(idx, lid, "movement_type", nmt)
                _obj_state_put(idx, lid, "visible", true)
    var m0 := matches[0] as Dictionary
    var npc0 := m0["npc"] as Dictionary
    npc0["facing"] = int(m0["dir"])
    _obj_state_put(int(npc0.get("index", -1)), str(npc0.get("local_id", "")), "facing", int(m0["dir"]))
    _begin_script(str(m0["script"]), "object", npc0)
    return true


## 隐藏道具拾取（bg_events type=hidden_item）：校验朝向 / 高度 / 标志，入包并置位标志。
func _try_pickup_hidden_item(front: Vector2i) -> bool:
    for be in _cur_data.get("bg_events", []):
        if not (be is Dictionary):
            continue
        if int((be as Dictionary).get("x", -1)) != front.x or int((be as Dictionary).get("y", -1)) != front.y:
            continue
        if str((be as Dictionary).get("type", "sign")) != "hidden_item":
            continue
        var ev_elev := int((be as Dictionary).get("elevation", 0))
        if ev_elev != 0 and ev_elev != _elevation:
            continue
        var facing_ok := true
        match str((be as Dictionary).get("player_facing_dir", "BG_EVENT_PLAYER_FACING_ANY")):
            "BG_EVENT_PLAYER_FACING_NORTH": facing_ok = _pdir == DIR_N
            "BG_EVENT_PLAYER_FACING_SOUTH": facing_ok = _pdir == DIR_S
            "BG_EVENT_PLAYER_FACING_EAST": facing_ok = _pdir == DIR_E
            "BG_EVENT_PLAYER_FACING_WEST": facing_ok = _pdir == DIR_W
            _: facing_ok = true
        if not facing_ok:
            continue
        var hflag := str((be as Dictionary).get("flag", ""))
        if hflag != "" and _flags.has(hflag):
            continue
        var hitem := str((be as Dictionary).get("item", ""))
        if hitem == "":
            continue
        if hflag != "":
            _flags[hflag] = true
            if _vm != null:
                _vm.flags[hflag] = true
        if _vm != null:
            _vm._add_item(hitem, 1)
            if _vm.bag.size() > 0 and not _vm.bag.has(hitem):
                _vm.bag[hitem] = 1
            Engine.set_meta("overworld_bag", _vm.bag.duplicate(true))
        var iname := hitem.replace("ITEM_", "").replace("_", " ").capitalize()
        _show_system_message("Found %s!" % iname, "system")
        return true
    return false

func interact() -> bool:
    if _script_active or _dialog_open or _fade_mode == "out":
        return false
    var front: Vector2i = _ptile + DIR_VEC[_pdir]
    # 0) 隐藏道具（原版 GetInteractionScript：背景事件先于水面动作检查——水下海床道具需在冲浪/下潜判定前拾取）
    if _try_pickup_hidden_item(front):
        return true
    var fcell := _cell_at(front.x, front.y)
    var fb := int(fcell.get("behavior", 0))
    # -1) 冲浪：在水面朝陆地按 A 下浪（CanStopSurfing）；在陆地朝水面按 A 上浪
    if surfing:
        if not _is_surfable(fb) and int(fcell.get("collision", 1)) == 0 and not bool(fcell.get("border", false)):
            set_surfing(false)
            return true
        return false
    if _is_surfable(fb) and player_bike == "none":
        set_surfing(true)
        return true
    # 0) 面前的野生精灵（按原版分布放置）
    var wild := _wild_at_tile(front)
    if not wild.is_empty():
        return _begin_wild_encounter(wild)
    # 0.5) 面前的可碎岩石（原版 CheckObjectGraphicsInFrontOfPlayer + Rock Smash）
    var rock := _breakable_rock_at(front)
    if not rock.is_empty():
        return use_rock_smash()
    # 1) 面前的 NPC
    for npc in _npcs:
        if not bool((npc as Dictionary).get("visible", true)):
            continue
        if int((npc as Dictionary)["x"]) == front.x and int((npc as Dictionary)["y"]) == front.y:
            var script := str((npc as Dictionary).get("script", ""))
            if script != "" and script != "0x0" and script != "NULL":
                # 初始宝可梦：第一次打开 Route101 的 Birch 背包时先弹出三选一
                if _needs_starter_select(script):
                    (npc as Dictionary)["facing"] = _opposite_dir(_pdir)
                    _starter_select_active = true
                    _starter_select_idx = 0
                    _starter_pending_script = script
                    _starter_pending_npc = npc as Dictionary
                    queue_redraw()
                    return true
                # NPC 面向玩家
                (npc as Dictionary)["facing"] = _opposite_dir(_pdir)
                _begin_script(script, "object", npc as Dictionary)
                return true
    # 2) 告示牌（bg_events 仅当前地图 local 坐标）
    for be in _cur_data.get("bg_events", []):
        if not (be is Dictionary):
            continue
        if int((be as Dictionary).get("x", -1)) != front.x or int((be as Dictionary).get("y", -1)) != front.y:
            continue
        var ev_elev := int((be as Dictionary).get("elevation", 0))
        if ev_elev != 0 and ev_elev != _elevation:
            continue
        var facing_ok := true
        match str((be as Dictionary).get("player_facing_dir", "BG_EVENT_PLAYER_FACING_ANY")):
            "BG_EVENT_PLAYER_FACING_NORTH": facing_ok = _pdir == DIR_N
            "BG_EVENT_PLAYER_FACING_SOUTH": facing_ok = _pdir == DIR_S
            "BG_EVENT_PLAYER_FACING_EAST": facing_ok = _pdir == DIR_E
            "BG_EVENT_PLAYER_FACING_WEST": facing_ok = _pdir == DIR_W
            _: facing_ok = true
        if not facing_ok:
            continue
        var btype := str((be as Dictionary).get("type", "sign"))
        if btype == "hidden_item":
            var hflag := str((be as Dictionary).get("flag", ""))
            if hflag != "" and _flags.has(hflag):
                continue
            var hitem := str((be as Dictionary).get("item", ""))
            if hitem == "":
                continue
            if hflag != "":
                _flags[hflag] = true
                if _vm != null:
                    _vm.flags[hflag] = true
            if _vm != null:
                _vm._add_item(hitem, 1)
                if _vm.bag.size() > 0 and not _vm.bag.has(hitem):
                    _vm.bag[hitem] = 1
                Engine.set_meta("overworld_bag", _vm.bag.duplicate(true))
            var iname := hitem.replace("ITEM_", "").replace("_", " ").capitalize()
            _show_system_message("Found %s!" % iname, "system")
            return true
        var script2 := str((be as Dictionary).get("script", ""))
        if script2 != "" and script2 != "0x0":
            _begin_script(script2, "sign", be)
            return true
    return false

func run_script(label: String) -> bool:
    return _begin_script(label, "debug", {})

func press_action() -> void:
    if _wall_clock_open:
        _wall_clock_handle_key(KEY_Z)
        return
    if _starter_select_active:
        starter_select_confirm()
        return
    if _dialog_open:
        advance_dialog()
    elif is_fishing() and str(_fishing.get("phase", "")) == "bite":
        reel_in()
    elif not _script_active:
        interact()

# ---------------------------------------------------------------------------
# 固定帧推进
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
    if not _ready_done:
        return
    _accum += delta * FRAME_RATE
    var guard := 0
    while _accum >= 1.0 and guard < 6:
        _accum -= 1.0
        _tick()
        guard += 1
    queue_redraw()

func step_frames(n: int) -> void:
    for _i in range(n):
        _tick()
    queue_redraw()

func _tick() -> void:
    _frame_count += 1
    _tick_play_time()
    _refresh_active_layout()
    _gs_tick_clock()
    if _mode_toast_t > 0:
        _mode_toast_t -= 1
    if _save_menu_active:
        return
    if _save_result_frames > 0:
        _save_result_frames -= 1
        return
    if _wall_clock_open:
        _wall_clock_tick()
        return
    if _starter_select_active:
        return
    if _tc_open:
        _tick_trainer_card()
        return
    if _pdx_open:
        _pdx_tick()
        return
    if _pv_ui != null and _pv_ui.is_open():
        _pv_ui.tick()
        return
    if _contest_ui != null and _contest_ui.is_open():
        _contest_ui.tick()
        return
    if _echat_ui != null and _echat_ui.is_open():
        _echat_ui.tick()
        return
    if _uroom_ui != null and _uroom_ui.is_open():
        _uroom_ui.tick()
        return
    if not _truck_seq.is_empty():
        # 原版 ExecuteTruckSequence：坐车动画播放期间锁定玩家操作
        _tick_truck_sequence()
        return
    if _fade_mode != "none":
        _process_warp()
        _update_input()
        return
    _update_input()
    if _dialog_open:
        return
    if not _intro_cut.is_empty():
        _tick_intro_cutscene()
        return
    if not _movein_cut.is_empty():
        _tick_movein_cutscene()
        return
    if _script_active:
        return
    _check_on_frame_scripts()
    if _script_active or _dialog_open:
        return
    # 碎岩动画期间冻结玩家移动（原版 LockPlayerFieldControls）
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        _tick_rock_smash()
        return
    _tick_player()
    if _fade_mode == "out":
        return
    if not _dialog_open and not _script_active:
        _tick_step_callback()
    _tick_gate_animations()
    _tick_fishing()
    for npc in _npcs:
        _npc_tick(npc as Dictionary)
    for w_v in _wild_entities:
        var w := w_v as Dictionary
        w["anim_t"] = int(w.get("anim_t", 0)) + 1

func _update_input() -> void:
    if not use_input:
        return
    var d := 0
    if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
        d = DIR_N
    elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
        d = DIR_S
    elif Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
        d = DIR_W
    elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
        d = DIR_E
    _held_dir = d
    _running_held = Input.is_key_pressed(KEY_SHIFT)

func _unhandled_input(event: InputEvent) -> void:
    if not use_input:
        return
    if event is InputEventKey:
        var k := event as InputEventKey
        if not k.pressed or k.echo:
            return
        if _save_menu_active:
            match k.keycode:
                KEY_UP, KEY_W:
                    save_menu_move(-1)
                KEY_DOWN, KEY_S:
                    save_menu_move(1)
                KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
                    save_menu_confirm()
                KEY_X, KEY_ESCAPE, KEY_BACKSPACE:
                    save_menu_cancel()
            accept_event()
            return
        if _save_result_frames > 0:
            if k.keycode in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_X, KEY_ESCAPE]:
                _save_result_frames = 0
            accept_event()
            return
        if _wall_clock_open:
            _wall_clock_handle_key(k.keycode)
            accept_event()
            return
        if k.keycode == KEY_F5:
            open_save_menu()
            accept_event()
            return
        if _starter_select_active:
            match k.keycode:
                KEY_UP, KEY_W:
                    starter_select_move(-1)
                    accept_event()
                KEY_DOWN, KEY_S:
                    starter_select_move(1)
                    accept_event()
                KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
                    starter_select_confirm()
                    accept_event()
                KEY_X, KEY_ESCAPE, KEY_BACKSPACE:
                    starter_select_cancel()
                    accept_event()
            return
        if _tc_open:
            # 训练家卡：正面 A 翻面 / B 关闭；背面 B 翻回 / A 关闭（翻面动画期间忽略输入）
            match k.keycode:
                KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
                    trainer_card_action()
                    accept_event()
                KEY_X, KEY_BACKSPACE:
                    trainer_card_cancel()
                    accept_event()
                KEY_T, KEY_ESCAPE:
                    close_trainer_card()
                    accept_event()
            return
        if _pdx_open:
            _pdx_handle_key(k.keycode)
            accept_event()
            return
        if _pv_ui != null and _pv_ui.is_open():
            _pv_ui.handle_key(k.keycode)
            accept_event()
            return
        if _contest_ui != null and _contest_ui.is_open():
            _contest_ui.handle_key(k.keycode)
            accept_event()
            return
        if _echat_ui != null and _echat_ui.is_open():
            _echat_ui.handle_key(k.keycode)
            accept_event()
            return
        if _uroom_ui != null and _uroom_ui.is_open():
            _uroom_ui.handle_key(k.keycode)
            accept_event()
            return
        match k.keycode:
            KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
                press_action()
                accept_event()
            KEY_T:
                _open_trainer_card()
                accept_event()
            KEY_P:
                _open_pokedex()
                accept_event()
            KEY_N:
                _open_pokenav()
                accept_event()
            KEY_K:
                open_contest_ui()
                accept_event()
            KEY_E:
                open_easy_chat()
                accept_event()
            KEY_U:
                open_union_room()
                accept_event()
            KEY_UP:
                if _choice_active:
                    move_choice(-1)
                    accept_event()
            KEY_DOWN:
                if _choice_active:
                    move_choice(1)
                    accept_event()
            KEY_C:
                debug_overlay = not debug_overlay
                accept_event()
            KEY_V:
                toggle_wild_mode()
                accept_event()
            KEY_B:
                toggle_bike()
                accept_event()
            KEY_F:
                if is_fishing():
                    if str(_fishing.get("phase", "")) == "bite":
                        reel_in()
                else:
                    start_fishing()
                accept_event()
            KEY_ESCAPE:
                emit_signal("closed")
                if change_scene_on_close:
                    Engine.set_meta("overworld_return_map", _cur_name)
                    get_tree().change_scene_to_file(return_scene_path)
                accept_event()

# ---------------------------------------------------------------------------
# 原版像素字体 / 边框
# ---------------------------------------------------------------------------

func _char_code(ch: String) -> int:
    if ch.length() == 0:
        return 0
    if _charmap.has(ch):
        return int(_charmap[ch])
    var c := ch.unicode_at(0)
    if c >= 65 and c <= 90:
        return 0xBB + (c - 65)
    if c >= 97 and c <= 122:
        return 0xD5 + (c - 97)
    if c >= 48 and c <= 57:
        return 0xA1 + (c - 48)
    if c == 33:
        return 0xAB
    if c == 63:
        return 0xAC
    if c == 46:
        return 0xAD
    if c == 45:
        return 0xAE
    if c == 39:
        return 0xB4
    return 0

func _char_width(ch: String) -> int:
    if ch == "^" or ch == "|":
        return 0
    var code := _char_code(ch)
    var w := 6
    if code < _font_widths.size():
        w = int(_font_widths[code])
    return maxi(1, w)

func _text_px_width(s: String) -> int:
    var w := 0
    for ch in s:
        w += _char_width(ch)
    return w

func _gba_draw_text(pos: Vector2, text: String, col: Color = C_TEXT) -> void:
    if _font_tex == null:
        return
    var x := pos.x
    for ch in text:
        if ch == "^" or ch == "|":
            continue
        var code := _char_code(ch)
        if code < 0 or code >= 512:
            x += 6
            continue
        var col_idx := code % 16
        var row_idx := code / 16
        var cw := 6
        if code < _font_widths.size():
            cw = int(_font_widths[code])
        cw = clampi(cw, 1, FONT_CELL)
        var src := Rect2(col_idx * FONT_CELL, row_idx * FONT_CELL, cw, FONT_GLYPH_H)
        draw_texture_rect_region(_font_tex, Rect2(x, pos.y, cw, FONT_GLYPH_H), src, col, false)
        x += cw

func _draw_border(rect: Rect2) -> void:
    var tex := _border_tex
    if tex == null:
        draw_rect(rect, C_WIN_BG)
        return
    var r := rect
    if r.size.x < 40.0 or r.size.y < 24.0:
        draw_texture_rect(tex, r, false)
        return
    draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y, 16, 8), Rect2(0, 0, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x + 16, r.position.y, r.size.x - 32, 8), Rect2(16, 0, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 16, r.position.y, 16, 8), Rect2(24, 0, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x, r.end.y - 8, 16, 8), Rect2(0, 16, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x + 16, r.end.y - 8, r.size.x - 32, 8), Rect2(16, 16, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 16, r.end.y - 8, 16, 8), Rect2(24, 16, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y + 8, 8, r.size.y - 16), Rect2(0, 8, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 8, r.position.y + 8, 8, r.size.y - 16), Rect2(32, 8, 8, 8))
    draw_rect(Rect2(r.position.x + 8, r.position.y + 8, r.size.x - 16, r.size.y - 16), C_WIN_BG)

# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _player_ground_pixel() -> Vector2:
    # 脚底（地面）像素坐标：跳跃只算水平位移，不含离地高度。
    # 原版跳跃高度是精灵 y2 偏移，相机聚焦玩家地图坐标，不跟着上下颠。
    var p := Vector2(_ptile) * TILE
    if _pmoving:
        p += Vector2(DIR_VEC[_move_dir]) * _pprog
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        var a := Vector2(_jump["from"]) * TILE
        var b := Vector2(_jump["to"]) * TILE
        var jp := int(_jump.get("prog", 0))
        if str(_jump.get("arc", "")) == "hop":
            # 原版 DoJumpSpriteMovement 先 Step1(+1px) 再置 y2：第 0 帧即已右移 1 像素
            jp += 1
        var t := clampf(float(jp) / float(maxi(1, int(_jump.get("dur", 16)))), 0.0, 1.0)
        p = a.lerp(b, t)
    return p

func _player_pixel() -> Vector2:
    var p := _player_ground_pixel()
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        var t := clampf(float(int(_jump.get("prog", 0))) / float(maxi(1, int(_jump.get("dur", 16)))), 0.0, 1.0)
        if str(_jump.get("arc", "")) == "hop":
            # 原版 jump_right（JUMP_TYPE_NORMAL）：按 sJumpY_Normal 逐帧上抛，16 帧 1 格
            var ji := clampi(int(_jump.get("prog", 0)), 0, JUMP_HOP_Y.size() - 1)
            p += Vector2(0, float(JUMP_HOP_Y[ji]))
        else:
            p -= Vector2(0, sin(t * PI) * 20.0)  # 抛物线弧顶
    return p

func _camera() -> Vector2:
    # 原版镜头聚焦玩家地图坐标（跳跃时只跟随水平位移，不跟随离地高度）
    return (_player_ground_pixel() - Vector2(CAM_X, CAM_Y)).floor() + _cam_pan

func _sprite_frame(gfx_id: String, facing: int, moving: bool, prog: int) -> Dictionary:
    var gi: Dictionary = _sprite_index.get(gfx_id, {})
    var frames := int(gi.get("frames", 1))
    var frame := 0
    var flip := false
    if frames <= 1:
        # 原版 inanimate 图形（sAnimTable_Inanimate，如 OBJ_EVENT_GFX_TRUCK 48×48）只有静止帧：
        # 朝向不改帧、也不做水平镜像（旧实现在 DIR_E 时把卡车镜像成车头朝右，车尾在左）。
        return {"frame": 0, "flip": false, "width": int(gi.get("width", 16)), "height": int(gi.get("height", 32))}
    # 冲浪：帧 0/1=南静止/划水，2/3=北，4/5=西（东向用翻转）
    if gfx_id.ends_with("_SURFING"):
        var base := 0
        match facing:
            DIR_S: base = 0
            DIR_N: base = 2
            DIR_W: base = 4
            _: base = 4
        frame = base + (1 if (moving and (prog / 4) % 2 == 1) else 0)
        if facing == DIR_E:
            flip = true
    # 钓鱼：帧按方向取静止举竿帧（南0/北2/西4/东6），咬钩/收竿用后段
    elif gfx_id.ends_with("_FISHING"):
        var base := 0
        match facing:
            DIR_S: base = 0
            DIR_N: base = 2
            DIR_W: base = 4
            _: base = 6
        frame = base
        if is_fishing() and str(_fishing.get("phase", "")) == "bite":
            frame = base + 1
    # field_move（跳跃）：用帧 0..4 表现动作，随进度推进
    elif gfx_id.ends_with("_FIELD_MOVE"):
        frame = clampi(prog / 4, 0, maxi(0, frames - 1))
    # 自行车 / 常规行走：沿用 9 帧行走布局
    else:
        if moving:
            var seq: Array
            match facing:
                DIR_S: seq = [3, 0, 4, 0]
                DIR_N: seq = [5, 1, 6, 1]
                DIR_W: seq = [7, 2, 8, 2]
                _: seq = [7, 2, 8, 2]
            frame = int(seq[clampi(prog / 4, 0, 3)])
            if facing == DIR_E:
                flip = true
        else:
            match facing:
                DIR_S: frame = 0
                DIR_N: frame = 1
                DIR_W: frame = 2
                DIR_E:
                    frame = 2
                    flip = true
    if frame >= frames:
        frame = frame % frames
    return {"frame": frame, "flip": flip, "width": int(gi.get("width", 16)), "height": int(gi.get("height", 32))}

func _draw_actor(gfx_id: String, world_px: Vector2, cam: Vector2, facing: int, moving: bool, prog: int) -> void:
    var gi: Dictionary = _sprite_index.get(gfx_id, {})
    if gi.is_empty():
        return
    var path := OVERWORLD_ASSET_DIR + str(gi.get("file", ""))
    var tex: Texture2D = _get_tex(path)
    if tex == null:
        return
    var fr := _sprite_frame(gfx_id, facing, moving, prog)
    var fw := int(fr["width"])
    var fh := int(fr["height"])
    var src := Rect2(int(fr["frame"]) * fw, 0, fw, fh)
    var off := Vector2(-(fw - 16) / 2.0, -(fh - 16))
    var dst := Rect2((world_px - cam + off).floor(), Vector2(fw, fh))
    if bool(fr["flip"]):
        # 水平翻转：用负宽区域配合 draw_set_transform 不可行，改为在目标矩形内镜像绘制
        var tex_size := tex.get_size()
        var sx := float(int(fr["frame"]) * fw)
        var pts := PackedVector2Array([
            dst.position + Vector2(fw, 0), dst.position + Vector2(0, 0),
            dst.position + Vector2(0, fh), dst.position + Vector2(fw, fh)])
        var uvs := PackedVector2Array([
            Vector2(sx / tex_size.x, 0), Vector2((sx + fw) / tex_size.x, 0),
            Vector2((sx + fw) / tex_size.x, fh / tex_size.y), Vector2(sx / tex_size.x, fh / tex_size.y)])
        draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs, tex)
    else:
        draw_texture_rect_region(tex, dst, src)

## 绘制玩家：冲浪时在角色下方先画冲浪坐骑（宝可梦图标下半帧）
## 玩家当前用于取动画帧的进度：原版 InitJumpRegular 用 Go<dir> 行走动画（每 pose 8 帧，16 帧跳 1 格 → 迈步→并脚两帧；
## 2 格远跳 32 帧循环 4 个 pose），而不是普通行走的 4 帧/pose，更不是 FIELD_MOVE 取精灵球动画。
func _player_move_prog() -> int:
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return (int(_jump.get("prog", 0)) >> 3) * 4
    return _pprog

## 跳跃中（含 ledge 跳时 `_pmoving=false`）仍按行走动画帧绘制，避免落地前定格为站立帧。
func _player_anim_moving() -> bool:
    return _pmoving or (not _jump.is_empty() and bool(_jump.get("active", false)))

func _draw_player(cam: Vector2) -> void:
    var px := _player_pixel()
    if surfing:
        var mount_tex := _wild_icon_tex(_surf_species())
        if mount_tex != null:
            var frame := int(_frame_count / 32) % 2
            var src := Rect2(0, frame * 32, 32, 32)
            var dst := Rect2((px - cam + Vector2(-8, -6)).floor(), Vector2(32, 32))
            draw_texture_rect_region(mount_tex, dst, src)
    _draw_actor(_player_gfx_id(), px, cam, _pdir, _player_anim_moving(), _player_move_prog())

## 绘制碎岩破碎动画：岩石精灵 4 帧（64×16 横向），按相位绘制覆盖原岩石。
func _draw_rock_break(npc: Dictionary, world_px: Vector2, cam: Vector2) -> bool:
    if _rock_smash.is_empty() or not bool(_rock_smash.get("active", false)):
        return false
    if int(npc.get("index", -1)) != int(_rock_smash.get("npc_index", -1)):
        return false
    var gfx := str(npc.get("gfx", ""))
    if gfx != "OBJ_EVENT_GFX_BREAKABLE_ROCK":
        return false
    var gi: Dictionary = _sprite_index.get(gfx, {})
    var tex := _get_tex(OVERWORLD_ASSET_DIR + str(gi.get("file", "")))
    if tex == null:
        return false
    var phase := clampi(int(_rock_smash.get("phase", 0)), 0, 3)
    var src := Rect2(phase * 16, 0, 16, 16)
    var dst := Rect2((world_px - cam + Vector2(0, -16)).floor(), Vector2(16, 16))
    draw_texture_rect_region(tex, dst, src)
    return true

## 绘制 Fortree 旋转门：图像中心对齐地图坐标 (x,y) 的格子左上角像素，按朝向旋转。
func _draw_rotating_gates(cam: Vector2) -> void:
    if _cur_name != "FortreeCity_Gym" or not _gate_ready or _gate_orientations.size() < FORTREE_GATES.size():
        return
    for i in range(FORTREE_GATES.size()):
        var g := FORTREE_GATES[i] as Dictionary
        var shape := int(g.get("shape", 0))
        var fname := ("l%d" % (shape + 1)) if shape < 4 else ("t%d" % (shape - 3))
        var tex := _get_tex(OVERWORLD_ASSET_DIR + "rotating_gates/" + fname + ".png")
        if tex == null:
            continue
        var angle := float(int(_gate_orientations[i])) * PI * 0.5
        if _gate_anims.has(i):
            var a := _gate_anims[i] as Dictionary
            var t := clampf(float(int(a.get("t", 0)) + 1) / 8.0, 0.0, 1.0)
            angle = (float(int(a.get("from", 0))) + float(int(a.get("dir", 1))) * t) * PI * 0.5
        var center := Vector2(int(g.get("x", 0)) * TILE, int(g.get("y", 0)) * TILE) - cam
        var sz := tex.get_size()
        draw_set_transform(center, angle, Vector2.ONE)
        draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 绘制门开合动画：门占上下两格 metatile，sprite 16×96 纵向 6 帧，
## 相位 0/1/2 分别取 (block0,1)/(block2,3)/(block4,5) 画在 (上门格,下门格)。
func _draw_door_anim(cam: Vector2) -> void:
    if _door_anim.is_empty() or not bool(_door_anim.get("active", false)):
        return
    var style := str(_door_anim.get("style", ""))
    var tex := _door_tex(style)
    if tex == null:
        return
    var tile: Vector2i = _door_anim.get("tile", Vector2i.ZERO)
    var phase := clampi(int(_door_anim.get("phase", 0)), 0, 2)
    var phases: Array = _doors.get("phases", [[0, 1], [2, 3], [4, 5]])
    var pair: Array = phases[phase] if phase < phases.size() else [0, 1]
    var top_block := int(pair[0])
    var bot_block := int(pair[1])
    # 上门格 (y-1)、下门格 (y)，各画对应 16×16 block
    var src_top := Rect2(0, top_block * 16, 16, 16)
    var src_bot := Rect2(0, bot_block * 16, 16, 16)
    var dst_top := Rect2((Vector2(tile.x, tile.y - 1) * TILE - cam).floor(), Vector2(16, 16))
    var dst_bot := Rect2((Vector2(tile.x, tile.y) * TILE - cam).floor(), Vector2(16, 16))
    draw_texture_rect_region(tex, dst_top, src_top)
    draw_texture_rect_region(tex, dst_bot, src_bot)

## 门开合动画会覆盖 BG 门图块（画得比普通精灵晚）；把落在门格范围内的 NPC 重新绘制在门之上
## （原版角色为 OAM 精灵，始终绘制在 BG 之上；避免妈妈走出门时被门板盖住）。
func _draw_npcs_over_door(cam: Vector2) -> void:
    if _door_anim.is_empty():
        return
    var tile: Vector2i = _door_anim.get("tile", Vector2i(-99, -99))
    var door_rect := Rect2(Vector2(tile.x * TILE, (tile.y - 1) * TILE), Vector2(TILE, TILE * 2))
    var list: Array = []
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if not bool(npc.get("visible", true)):
            continue
        if str(npc.get("movement_type", "")) == "MOVEMENT_TYPE_BURIED":
            continue
        var nx := int(npc.get("x", 0))
        var ny := int(npc.get("y", 0))
        var world_p := Vector2(nx * TILE, ny * TILE)
        var prog := 0
        if bool(npc.get("moving", false)):
            prog = int(npc.get("move_prog", 0))
            world_p += Vector2(DIR_VEC[int(npc.get("move_dir", DIR_S))]) * float(prog)
        # 角色帧 16×32，绘制区域为 world_p + (0,-16) 起 16×32；判定范围略放宽
        var actor_rect := Rect2(world_p + Vector2(-8, -24), Vector2(32, 48))
        if not actor_rect.intersects(door_rect):
            continue
        list.append({"npc": npc, "world_px": world_p, "prog": prog, "y": world_p.y})
    list.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
    for it in list:
        var npc2: Dictionary = it["npc"] as Dictionary
        var moving2 := bool(npc2.get("moving", false))
        var in_place2 := str(npc2.get("movement_type", "")).contains("IN_PLACE") and not moving2
        _draw_actor(str(npc2.get("gfx", "")), it["world_px"], cam, int(npc2.get("facing", DIR_S)), moving2 or in_place2, int(it["prog"]) if moving2 else (int(npc2.get("anim_t", 0)) % 16))

func _draw() -> void:
    if _wall_clock_open:
        _draw_wall_clock()
        return
    if _starter_select_active:
        _draw_starter_select()
        return
    if _tc_open:
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _draw_trainer_card()
        return
    if _pdx_open:
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _draw_pokedex()
        return
    if _pv_ui != null and _pv_ui.is_open():
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _pv_ui.draw()
        return
    if _contest_ui != null and _contest_ui.is_open():
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _contest_ui.draw()
        return
    if _echat_ui != null and _echat_ui.is_open():
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _echat_ui.draw()
        return
    if _uroom_ui != null and _uroom_ui.is_open():
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
        _uroom_ui.draw()
        return
    if _cur_data.is_empty():
        return
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
    var cam := _camera()
    # 原版 SetCameraPanning：sHorizontalCameraPan/sVerticalCameraPan 同时作用于
    # BG 滚动寄存器与 gSpriteCoordOffset（两者屏幕位移均为 -pan），因此 BG 与人物精灵
    # 共用同一相机；只有卡车箱子另通过 sprite->x2 = 基准偏移 - pan 额外反向偏移。
    var cam_spr := cam
    var wx0 := int(floor(cam.x / float(TILE))) - 1
    var wy0 := int(floor(cam.y / float(TILE))) - 1
    var wx1 := wx0 + int(VIEW_W / TILE) + 3
    var wy1 := wy0 + int(VIEW_H / TILE) + 3
    var top_draws: Array = []
    var dbg_imps: Array = []
    # ---- 底层：BG3 / BG2（在当前地图任一图层之下）----
    for wy in range(wy0, wy1 + 1):
        for wx in range(wx0, wx1 + 1):
            var cell := _cell_at(wx, wy)
            var m: Dictionary = cell.get("map", {})
            var tex_b: Texture2D = m.get("tex_b")
            var tex_t: Texture2D = m.get("tex_t")
            var mt := int(cell.get("mt", 0))
            var src := Rect2((mt % 16) * 16, (mt / 16) * 16, 16, 16)
            var dst := Rect2(Vector2(wx, wy) * TILE - cam, Vector2(16, 16))
            if tex_b != null:
                draw_texture_rect_region(tex_b, dst, src)
            var layer := int(cell.get("layer", 0))
            if layer == LAYER_COVERED and tex_t != null:
                draw_texture_rect_region(tex_t, dst, src)
            elif layer != LAYER_COVERED:
                top_draws.append([dst, src, tex_t])
            if debug_overlay:
                if bool(cell.get("border", false)) or int(cell.get("collision", 1)) != 0:
                    dbg_imps.append(dst)
                elif _elevation_mismatch(_elevation, cell):
                    dbg_imps.append(dst)
    # ---- 精灵：普通优先级（OAM priority 2）----
    var sprites_low: Array = []
    var sprites_high: Array = []
    # 玩家
    var pl_y := int(_ptile.y * TILE + (DIR_VEC[_move_dir].y * _pprog if _pmoving else 0) + TILE)
    var pl_elev := _elevation
    var pl_prio := 1 if pl_elev in [4, 5, 7, 9, 11, 13, 14] else 2
    var pl_item := {"y": pl_y, "kind": "player", "prio": pl_prio}
    if pl_prio <= 1:
        sprites_high.append(pl_item)
    else:
        sprites_low.append(pl_item)
    # NPC
    for npc in _npcs:
        if not bool((npc as Dictionary).get("visible", true)):
            continue
        if str((npc as Dictionary).get("movement_type", "")) == "MOVEMENT_TYPE_BURIED":
            continue
        var nx := int((npc as Dictionary)["x"])
        var ny := int((npc as Dictionary)["y"])
        var world_p := Vector2(nx * TILE, ny * TILE)
        if not _truck_box_off.is_empty():
            var blid := str((npc as Dictionary).get("local_id", ""))
            if _truck_box_off.has(blid):
                world_p += _truck_box_off[blid] as Vector2
        var prog := 0
        if bool((npc as Dictionary).get("moving", false)):
            prog = int((npc as Dictionary)["move_prog"])
            world_p += Vector2(DIR_VEC[int((npc as Dictionary)["move_dir"])]) * prog
        var ne := int((npc as Dictionary).get("elevation", 3))
        var nprio := 1 if ne in [4, 5, 7, 9, 11, 13, 14] else 2
        var item := {"y": ny * TILE + prog + TILE, "kind": "npc", "npc": npc, "world_px": world_p, "prog": prog, "prio": nprio}
        if nprio <= 1:
            sprites_high.append(item)
        else:
            sprites_low.append(item)
    # 野生精灵（按原版分布放置在草丛 / 水面）
    for w_v in _wild_entities:
        var w := w_v as Dictionary
        if not bool(w.get("visible", true)):
            continue
        var wx := int(w.get("x", 0))
        var wy := int(w.get("y", 0))
        # 野生精灵统一画在顶层图块（草丛 / 草尖）之上，避免被高草顶层完全遮住
        var wprio := 1
        var witem := {"y": wy * TILE + TILE, "kind": "wild", "wild": w, "world_px": Vector2(wx * TILE, wy * TILE), "prio": wprio}
        if wprio <= 1:
            sprites_high.append(witem)
        else:
            sprites_low.append(witem)
    sprites_low.sort_custom(func(a, b): return int(a["y"]) < int(b["y"]))
    for it in sprites_low:
        var kind := str(it["kind"])
        if kind == "player":
            _draw_player(cam_spr)
        elif kind == "wild":
            _draw_wild(it["wild"], it["world_px"], cam_spr)
        else:
            var npc: Dictionary = it["npc"]
            if not _draw_rock_break(npc, it["world_px"], cam_spr):
                var mt := str(npc.get("movement_type", ""))
                var moving := bool(npc.get("moving", false))
                var in_place := mt.contains("IN_PLACE") and not moving
                _draw_actor(str(npc.get("gfx", "")), it["world_px"], cam_spr, int(npc.get("facing", DIR_S)), moving or in_place, int(it["prog"]) if moving else (int(npc.get("anim_t", 0)) % 16))
    # ---- 顶层：BG1（NORMAL / SPLIT 的顶层，覆盖普通精灵）----
    for td in top_draws:
        var tex_t: Texture2D = td[2]
        if tex_t != null:
            draw_texture_rect_region(tex_t, td[0], td[1])
    # ---- 旋转门（FortreeCity_Gym，原版 OAM 精灵 64×64 / 32×32）----
    _draw_rotating_gates(cam)
    # ---- 门开合动画：覆盖门上下两格 metatile（BG 层）----
    _draw_door_anim(cam)
    # 门动画覆盖静态门板后重绘门格上的 NPC 与玩家：原版角色是 OAM 精灵，恒定绘制在 BG 门之上。
    # 若不重绘，妈妈站在门口/走出门时会被门图块盖住，面朝北紧贴门站立时门板也会盖住头顶。
    if not _door_anim.is_empty() and bool(_door_anim.get("active", false)):
        _draw_npcs_over_door(cam)
        _draw_player(cam_spr)
    # ---- 高优先级精灵（elevation 4/5/7/9/11/13/14，如桥上）----
    sprites_high.sort_custom(func(a, b): return int(a["y"]) < int(b["y"]))
    for it in sprites_high:
        var kind := str(it["kind"])
        if kind == "player":
            _draw_player(cam_spr)
        elif kind == "wild":
            _draw_wild(it["wild"], it["world_px"], cam_spr)
        else:
            var npc2: Dictionary = it["npc"]
            if not _draw_rock_break(npc2, it["world_px"], cam_spr):
                # 与普通优先级 / 门重绘一致：高优先级 NPC 的 IN_PLACE 原地动画也按 anim_t 推进
                var npc2_moving := bool(npc2.get("moving", false))
                var npc2_in_place := str(npc2.get("movement_type", "")).contains("IN_PLACE") and not npc2_moving
                _draw_actor(str(npc2.get("gfx", "")), it["world_px"], cam_spr, int(npc2.get("facing", DIR_S)), npc2_moving or npc2_in_place, int(it["prog"]) if npc2_moving else (int(npc2.get("anim_t", 0)) % 16))
    # ---- 调试覆盖：空气墙 / 事件 / 坐标 ----
    if debug_overlay:
        for r in dbg_imps:
            draw_rect(r, Color(1.0, 0.15, 0.15, 0.38))
        for ce in _cur_data.get("coord_events", []):
            var cr := Rect2(Vector2(int(ce.get("x", 0)), int(ce.get("y", 0))) * TILE - cam, Vector2(16, 16))
            draw_rect(cr.grow(-1), Color(1.0, 0.55, 0.1, 0.9), false, 1.0)
        for wp in _cur_data.get("warp_events", []):
            var wr := Rect2(Vector2(int(wp.get("x", 0)), int(wp.get("y", 0))) * TILE - cam, Vector2(16, 16))
            draw_rect(wr.grow(-3), Color(1.0, 0.9, 0.2, 0.95), false, 1.0)
        for be in _cur_data.get("bg_events", []):
            var br := Rect2(Vector2(int(be.get("x", 0)), int(be.get("y", 0))) * TILE - cam + Vector2(5, 5), Vector2(6, 6))
            draw_rect(br, Color(0.8, 0.5, 1.0, 0.95))
        for w_d in _wild_entities:
            var wd: Dictionary = w_d as Dictionary
            if not bool(wd.get("visible", true)):
                continue
            var wr2 := Rect2(Vector2(int(wd.get("x", 0)), int(wd.get("y", 0))) * TILE - cam, Vector2(16, 16))
            draw_rect(wr2, Color(0.1, 0.95, 0.95, 0.95), false, 1.0)
        var flags := ""
        if surfing:
            flags += " SURF"
        if player_bike != "none":
            flags += " BIKE:" + player_bike.substr(0, 1).to_upper()
        if is_fishing():
            flags += " FISH:" + str(_fishing.get("phase", ""))
        if not _jump.is_empty() and bool(_jump.get("active", false)):
            flags += " JUMP"
        var hud := "%s (%d,%d) el%d %s w%d %s%s" % [_cur_name, _ptile.x, _ptile.y, _elevation, _behavior_name(int(_cell_at(_ptile.x, _ptile.y).get("behavior", 0))), _wild_entities.size(), "VIS" if wild_mode == "visible" else "HID", flags]
        draw_rect(Rect2(0, 0, 240, 12), Color(0, 0, 0, 0.55))
        _gba_draw_text(Vector2(2, 0), hud, Color(1, 1, 1, 1))
    # ---- 模式切换提示（明雷 / 暗雷）----
    if _mode_toast_t > 0 and _mode_toast_text != "":
        var tw := _text_px_width(_mode_toast_text) + 8
        var tr := Rect2(int((VIEW_W - tw) / 2), 14, tw, 14)
        draw_rect(tr, Color(0, 0, 0, 0.8))
        draw_rect(tr, Color(1, 1, 1, 0.7), false, 1.0)
        _gba_draw_text(Vector2(tr.position.x + 4, tr.position.y + 1), _mode_toast_text, Color(1, 1, 1, 1))
    # ---- 对话窗口 ----
    if _dialog_open:
        _draw_border(DLG_RECT)
        var lines := _dialog_lines()
        for i in range(lines.size()):
            _gba_draw_text(Vector2(DLG_TEXT_X, DLG_TEXT_Y + i * DLG_LINE_H), str(lines[i]), C_TEXT)
        if not _choice_active:
            var tri_y := 148.0
            if (_frame_count / 16) % 2 == 0:
                draw_colored_polygon(PackedVector2Array([Vector2(222, tri_y), Vector2(230, tri_y), Vector2(226, tri_y + 5)]), Color(0.86, 0.2, 0.2))
    if _choice_active and not _choice_options.is_empty():
        var n := _choice_options.size()
        var bh := 16 + n * 15
        var box := Rect2(152, maxf(8.0, 108.0 - bh), 80, bh)
        _draw_border(box)
        for i in range(n):
            var txt := str((_choice_options[i] as Dictionary).get("text", ""))
            var y := box.position.y + 12 + i * 15
            if i == _choice_idx:
                draw_colored_polygon(PackedVector2Array([Vector2(box.position.x + 13, y + 3), Vector2(box.position.x + 13, y + 11), Vector2(box.position.x + 18, y + 7)]), Color(0.86, 0.2, 0.2))
            _gba_draw_text(Vector2(box.position.x + 21, y), txt, C_TEXT)
    # ---- 存档确认框 / 存档结果提示 ----
    if _save_menu_active:
        var sbox := Rect2(56, 48, 128, 64)
        _draw_border(sbox)
        _gba_draw_text(Vector2(sbox.position.x + 12, sbox.position.y + 10), "Would you like to save", C_TEXT)
        _gba_draw_text(Vector2(sbox.position.x + 12, sbox.position.y + 24), "the game?", C_TEXT)
        var oy := sbox.position.y + 42
        var labels := ["YES", "NO"]
        for i in range(2):
            var ty := oy + i * 15
            if i == _save_menu_cursor:
                draw_colored_polygon(PackedVector2Array([Vector2(sbox.position.x + 34, ty + 3), Vector2(sbox.position.x + 34, ty + 11), Vector2(sbox.position.x + 39, ty + 7)]), Color(0.86, 0.2, 0.2))
            _gba_draw_text(Vector2(sbox.position.x + 44, ty), labels[i], C_TEXT)
    elif _save_result_frames > 0 and _save_result_text != "":
        _draw_border(DLG_RECT)
        _gba_draw_text(Vector2(DLG_TEXT_X, DLG_TEXT_Y + 8), _save_result_text, C_TEXT)
    # ---- 黑幕淡入淡出 ----
    if _fade_alpha > 0.001:
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, _fade_alpha))

# ---------------------------------------------------------------------------
# 训练家卡（TRAINER CARD / 玩家信息界面，原版 src/trainer_card.c）
#   BG2 条纹底 bg(_female).png → BG0 卡面 front/back_<星级>.png（索引 0 透明）
#   → BG3 徽章 badges.png / 金星 star.png / 立绘 brendan|may.png → BG1 文字
#   正面：NAME: / IDNo.（宽 96 居中）/ MONEY ¥（右缘 136）/ POKéDEX（旗标）/ TIME hh:mm（冒号闪烁）
#   背面：{名}'s TRAINER CARD / HALL OF FAME DEBUT / LINK BATTLES / POKéMON TRADES /
#         {POKEBLOCK}S W/FRIENDS / WON CONTESTS W/FRIENDS / BATTLE POINTS WON
# ---------------------------------------------------------------------------

func _open_trainer_card() -> bool:
    if _tc_open or _pdx_open:
        return false
    if _dialog_open or _script_active or _fade_mode == "out":
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return false
    _tc_open = true
    _tc_on_back = false
    _tc_flip_phase = 0
    _tc_card_top = 0
    _tc_colon_timer = 0
    _tc_colon_invisible = false
    _held_dir = 0
    queue_redraw()
    return true

func close_trainer_card() -> bool:
    if not _tc_open:
        return false
    _tc_open = false
    _tc_on_back = false
    _tc_flip_phase = 0
    _tc_card_top = 0
    queue_redraw()
    return true

func is_trainer_card_open() -> bool:
    return _tc_open

## A 键：正面 → 开始翻到背面；背面 → 关闭卡片（原版 STATE_HANDLE_INPUT_FRONT/BACK）
func trainer_card_action() -> bool:
    if not _tc_open or _tc_flip_phase != 0:
        return false
    if _tc_on_back:
        return close_trainer_card()
    _tc_flip_phase = 1
    _tc_card_top = 0
    return true

## B 键：背面 → 开始翻回正面；正面 → 关闭卡片
func trainer_card_cancel() -> bool:
    if not _tc_open or _tc_flip_phase != 0:
        return false
    if _tc_on_back:
        _tc_flip_phase = 1
        _tc_card_top = 0
        return true
    return close_trainer_card()

func _tick_trainer_card() -> void:
    # BlinkTimeColon：每 >60 帧切换一次 TIME 冒号显隐（仅正面绘制时生效）
    _tc_colon_timer += 1
    if _tc_colon_timer > TC_COLON_BLINK:
        _tc_colon_timer = 0
        _tc_colon_invisible = not _tc_colon_invisible
    if _tc_flip_phase == 0:
        return
    if _tc_flip_phase == 1:
        # Task_AnimateCardFlipDown：cardTop += 7 至 CARD_FLIP_Y(77)
        _tc_card_top = mini(_tc_card_top + TC_FLIP_DOWN_STEP, TC_FLIP_Y)
        if _tc_card_top >= TC_FLIP_Y:
            _tc_flip_phase = 2
    elif _tc_flip_phase == 2:
        # Task_SetCardFlipped：翻面中点切换正反与卡面
        _tc_on_back = not _tc_on_back
        _tc_flip_phase = 3
    elif _tc_flip_phase == 3:
        # Task_AnimateCardFlipUp：cardTop -= 5，<=5 直接归零（Task_EndCardFlip）
        _tc_card_top -= TC_FLIP_UP_STEP
        if _tc_card_top <= 5:
            _tc_card_top = 0
            _tc_flip_phase = 0

func _flag_is_set(flag: String) -> bool:
    if bool(_flags.get(flag, false)):
        return true
    if flag.begins_with("FLAG_"):
        var short := flag.substr(5)
        if bool(_flags.get(short, false)):
            return true
        if _vm != null and bool((_vm.flags as Dictionary).get(short, false)):
            return true
    if _vm != null and _vm.has_flag(flag):
        return true
    return false

func _tc_has_pokedex() -> bool:
    return _flag_is_set("FLAG_SYS_POKEDEX_GET")

func _tick_play_time() -> void:
    if _gs.is_empty():
        return
    GameSystemsScript.play_time_tick(_gs, 1)

func _tc_play_hours_value() -> int:
    if tc_time_override:
        return clampi(tc_play_hours, 0, 999)
    return int(GameSystemsScript.play_time_values(_gs)["hours"])

func _tc_play_minutes_value() -> int:
    if tc_time_override:
        return clampi(tc_play_minutes, 0, 59)
    return int(GameSystemsScript.play_time_values(_gs)["minutes"])

## 原版 SetPlayerCardData → GetCaughtMonsCount：全国图鉴开启时取全国 owned，否则丰缘 owned。
func _tc_caught_count_value() -> int:
    if tc_caught_override:
        return clampi(tc_caught_mons, 0, 999)
    _pdx_ensure_data()
    _pdx_seed_party_if_needed()
    var counts := _pdx_counts_pair()
    if _flag_is_set("FLAG_SYS_NATIONAL_DEX"):
        return clampi(int(counts["nat_own"]), 0, 999)
    return clampi(int(counts["hoenn_own"]), 0, 999)

func _tc_has_hof() -> bool:
    return tc_hof_hours > 0 or tc_hof_minutes > 0 or tc_hof_seconds > 0

func _tc_badges_mask() -> int:
    var mask := 0
    for i in range(8):
        if _flag_is_set("FLAG_BADGE%02d_GET" % (i + 1)):
            mask |= (1 << i)
    return mask

## 原版 CountPlayerTrainerStars：殿堂 / 全丰缘图鉴 / 4 项华丽大赛画像 / 全对战开拓区象征
func _tc_stars() -> int:
    var s := 0
    if _tc_has_hof():
        s += 1
    if tc_all_hoenn:
        s += 1
    if tc_all_paintings:
        s += 1
    if tc_all_symbols:
        s += 1
    return clampi(s, 0, 4)

func _player_money() -> int:
    if _vm != null:
        return _vm.money
    return 0

## 背面可见统计行（按原版 PrintAllOnCardBack 的显示条件）：top 0..4 单值行 / top 5 BP 行
func _tc_back_rows() -> Array:
    var rows: Array = []
    if _tc_has_hof():
        rows.append({"top": 0, "label": "HALL OF FAME DEBUT",
            "value": "%d:%02d:%02d" % [clampi(tc_hof_hours, 0, 999), clampi(tc_hof_minutes, 0, 59), clampi(tc_hof_seconds, 0, 59)]})
    if tc_link_wins > 0 or tc_link_losses > 0:
        rows.append({"top": 1, "label": "LINK BATTLES",
            "value": "W:%d  L:%d" % [clampi(tc_link_wins, 0, 9999), clampi(tc_link_losses, 0, 9999)]})
    if tc_trades > 0:
        rows.append({"top": 2, "label": "POKéMON TRADES", "value": str(clampi(tc_trades, 0, 99999))})
    if tc_pokeblocks > 0:
        rows.append({"top": 3, "label": "{POKEBLOCK}S W/FRIENDS", "value": str(clampi(tc_pokeblocks, 0, 99999))})
    if tc_contests > 0:
        rows.append({"top": 4, "label": "WON CONTESTS W/FRIENDS", "value": str(clampi(tc_contests, 0, 99999))})
    if tc_frontier_bp > 0:
        rows.append({"top": 5, "label": "BATTLE POINTS WON", "value": "%dBP" % clampi(tc_frontier_bp, 0, 99999)})
    return rows

func _draw_trainer_card() -> void:
    var female := player_gender == "FEMALE"
    var stars := _tc_stars()
    var bg_tex := _get_tex(TRAINER_CARD_DIR + ("bg_female.png" if female else "bg.png"))
    if bg_tex != null:
        draw_texture(bg_tex, Vector2.ZERO)
    var side_pattern := "back_%d.png" if _tc_on_back else "front_%d.png"
    var side_tex := _get_tex(TRAINER_CARD_DIR + (side_pattern % stars))
    if _tc_flip_phase != 0:
        # 翻面中：BG1/BG3 隐藏，仅 BG0 卡面在 [cardTop, 160-cardTop) 内压缩并压暗
        _draw_tc_card_squashed(side_tex, _tc_card_top)
        return
    if side_tex != null:
        draw_texture(side_tex, Vector2.ZERO)
    if not _tc_on_back:
        # BG3 徽章 / 星 / 立绘仅正面显示：翻到背面时 DrawFlippedCardSide 已整屏清空 BG3（仅重画统计小图标）
        _draw_tc_badges_and_stars(stars)
        var pic_tex := _get_tex(TRAINER_FRONT_DIR + ("may.png" if female else "brendan.png"))
        if pic_tex != null:
            draw_texture(pic_tex, Vector2(153, 40))   # WIN_TRAINER_PIC (19,5)→(152,40) + Hoenn 偏移 (1,0)
        _draw_tc_front_text()
    else:
        _draw_tc_back_text()

func _draw_tc_card_squashed(tex: Texture2D, top: int) -> void:
    if tex == null:
        return
    var band_top := clampi(top, 0, TC_FLIP_Y)
    var band_bottom := VIEW_H - band_top
    var height := band_bottom - band_top
    if height <= 0:
        return
    if band_top <= 0:
        draw_texture(tex, Vector2.ZERO)
    else:
        for y in range(band_top, band_bottom):
            var src_y := int(round(float(y - band_top) * float(VIEW_H - 1) / float(height - 1))) if height > 1 else 0
            src_y = clampi(src_y, 0, VIEW_H - 1)
            draw_texture_rect_region(tex, Rect2(0, y, VIEW_W, 1), Rect2(0, src_y, VIEW_W, 1))
    # UpdateCardFlipRegs：BLDY = (cardTop + 40) / 10（<=4 不压暗），压暗 BG0（混合至黑）
    var blend := int((band_top + 40) / 10)
    if blend <= 4:
        blend = 0
    blend = clampi(blend, 0, 16)
    if blend > 0:
        draw_rect(Rect2(0, band_top, VIEW_W, height), Color(0.0, 0.0, 0.0, float(blend) / 16.0))

func _draw_tc_badges_and_stars(stars: int) -> void:
    var badge_tex := _get_tex(TRAINER_CARD_DIR + "badges.png")
    if badge_tex != null:
        var mask := _tc_badges_mask()
        for i in range(8):
            if mask & (1 << i):
                # DrawStarsAndBadgesOnCard：第 i 枚 2×2 图块 @ 格 (4+3i, 15) → 像素 (32+24i, 120)
                draw_texture_rect_region(badge_tex, Rect2(32 + 24 * i, 120, 16, 16), Rect2(i * 16, 0, 16, 16))
    var star_tex := _get_tex(TRAINER_CARD_DIR + "star.png")
    if star_tex != null and stars > 0:
        # 星：tile 143 @ 格 (15,7) → 像素 (120,56)，每星 1 格
        for s in range(stars):
            draw_texture(star_tex, Vector2(120 + 8 * s, 56))

func _tc_code_width(code: int) -> float:
    var w := 6
    if code >= 0 and code < _font_widths.size():
        w = int(_font_widths[code])
    return float(clampi(w, 1, FONT_CELL))

## 把文本转为字形码序列：{POKEBLOCK} 展开为原版 5 字形连字（0x55..0x59）
func _tc_glyph_runs(text: String) -> Array:
    var out: Array = []
    var i := 0
    var n := text.length()
    while i < n:
        if i + 11 <= n and text.substr(i, 11) == "{POKEBLOCK}":
            for c in TC_POKEBLOCK_CODES:
                out.append(int(c))
            i += 11
        else:
            out.append(_char_code(text.substr(i, 1)))
            i += 1
    return out

func _tc_text_width(text: String) -> float:
    var w := 0.0
    for code_v in _tc_glyph_runs(text):
        w += _tc_code_width(int(code_v))
    return w

func _tc_draw_codes(codes: Array, pos: Vector2, col: Color) -> void:
    if _font_tex == null:
        return
    var x := pos.x
    for code_v in codes:
        var code := int(code_v)
        var cw := _tc_code_width(code)
        if code >= 0 and code < 512:
            var src := Rect2(float(code % 16) * FONT_CELL, float(code / 16) * FONT_CELL, cw, float(FONT_GLYPH_H))
            draw_texture_rect_region(_font_tex, Rect2(x, pos.y, cw, float(FONT_GLYPH_H)), src, col, false)
        x += cw

func _tc_draw_text(pos: Vector2, text: String, fg: Color, sh: Color) -> void:
    if text == "":
        return
    var codes := _tc_glyph_runs(text)
    if sh.a > 0.0:
        _tc_draw_codes(codes, pos + Vector2(1, 1), sh)
    _tc_draw_codes(codes, pos, fg)

func _tc_draw_segments_right(right_x: float, y: float, segs: Array) -> void:
    var total := 0.0
    for s in segs:
        total += _tc_text_width(str(((s as Array)[0])))
    var x := right_x - total
    for s in segs:
        var arr := s as Array
        var t := str(arr[0])
        _tc_draw_text(Vector2(x, y), t, arr[1] as Color, arr[2] as Color)
        x += _tc_text_width(t)

## 正面（PrintAllOnCardFront；WIN_CARD_TEXT 窗偏移 (8,8)，x/y 已换算为屏幕坐标）
func _draw_tc_front_text() -> void:
    # NAME: {名} @ 窗 (16,33) → 屏幕 (24,41)
    _tc_draw_text(Vector2(24, 41), "NAME: " + player_name, TC_C_DARK, TC_C_LIGHT)
    # IDNo.{5 位零填} 在宽 96 内居中后 +120（窗）→ 屏幕 128 + (96-w)/2，y=17
    var id_text := "IDNo.%05d" % clampi(tc_trainer_id, 0, 65535)
    _tc_draw_text(Vector2(128.0 + float(int((96.0 - _tc_text_width(id_text)) / 2.0)), 17.0), id_text, TC_C_DARK, TC_C_LIGHT)
    # MONEY @ (24,65)，值 ¥{金额} 右对齐窗 128 → 屏幕右缘 136
    _tc_draw_text(Vector2(24, 65), "MONEY", TC_C_DARK, TC_C_LIGHT)
    var money_text := "¥%d" % clampi(_player_money(), 0, 999999)
    _tc_draw_text(Vector2(136.0 - _tc_text_width(money_text), 65.0), money_text, TC_C_DARK, TC_C_LIGHT)
    # POKéDEX @ (24,81)（需 FLAG_SYS_POKEDEX_GET），数量 3 位右对齐 136
    if _tc_has_pokedex():
        _tc_draw_text(Vector2(24, 81), "POKéDEX", TC_C_DARK, TC_C_LIGHT)
        var dex_text := str(_tc_caught_count_value())
        _tc_draw_text(Vector2(136.0 - _tc_text_width(dex_text), 81.0), dex_text, TC_C_DARK, TC_C_LIGHT)
    # TIME @ (24,97)：x = 128-(冒号宽+30) 窗 → 屏幕 x0=136-(colonW+30)；小时右对齐 3 位格（x0+18）、
    # 冒号在 x0+18（闪烁）、分钟 2 位前导零在 x0+18+colonW
    _tc_draw_text(Vector2(24, 97), "TIME", TC_C_DARK, TC_C_LIGHT)
    var colon_w := _tc_code_width(0xF0)
    var x0 := 136.0 - (colon_w + 30.0)
    var hours := _tc_play_hours_value()
    var minutes := _tc_play_minutes_value()
    var h_text := str(hours)
    _tc_draw_text(Vector2(x0 + 18.0 - _tc_text_width(h_text), 97.0), h_text, TC_C_DARK, TC_C_LIGHT)
    if not _tc_colon_invisible:
        _tc_draw_text(Vector2(x0 + 18.0, 97.0), ":", TC_C_DARK, TC_C_LIGHT)
    _tc_draw_text(Vector2(x0 + 18.0 + colon_w, 97.0), "%02d" % minutes, TC_C_DARK, TC_C_LIGHT)

## 背面（PrintAllOnCardBack / PrintStatOnBackOfCard：标签 x=24，值右对齐 224，y=top*16+41）
func _draw_tc_back_text() -> void:
    var title := "%s's TRAINER CARD" % player_name
    _tc_draw_text(Vector2(224.0 - _tc_text_width(title), 17.0), title, TC_C_DARK, TC_C_LIGHT)
    for row_v in _tc_back_rows():
        var row := row_v as Dictionary
        var top := int(row.get("top", 0))
        var y := float(top * 16 + 41)
        _tc_draw_text(Vector2(24.0, y), str(row.get("label", "")), TC_C_DARK, TC_C_LIGHT)
        match top:
            1:
                # gText_WinsLosses：W: 深灰 + 胜场红字浅红影 + "  L:" 深灰 + 负场红字浅红影（红字带浅红影）
                _tc_draw_segments_right(224.0, y, [
                    ["W:", TC_C_DARK, TC_C_LIGHT],
                    [str(clampi(tc_link_wins, 0, 9999)), TC_C_RED, TC_C_LIGHT_RED],
                    ["  L:", TC_C_DARK, TC_C_LIGHT],
                    [str(clampi(tc_link_losses, 0, 9999)), TC_C_RED, TC_C_LIGHT_RED],
                ])
            5:
                # gText_NumBP：BP 数值红字浅红影 + "BP" 深灰浅灰影
                _tc_draw_segments_right(224.0, y, [
                    [str(clampi(tc_frontier_bp, 0, 99999)), TC_C_RED, TC_C_LIGHT_RED],
                    ["BP", TC_C_DARK, TC_C_LIGHT],
                ])
            _:
                # 其余统计值（殿堂时间 / 交换数 / 方块的 / 华丽大赛）红字浅红影
                var val := str(row.get("value", ""))
                _tc_draw_text(Vector2(224.0 - _tc_text_width(val), y), val, TC_C_RED, TC_C_LIGHT_RED)

## 注入玩家档案（测试 / 截图 / 调试）；键名为下方短名（也可直接 tc_* 属性名）
func set_trainer_card_stats(d: Dictionary) -> void:
    var map := {
        "trainer_id": "tc_trainer_id", "play_hours": "tc_play_hours", "play_minutes": "tc_play_minutes",
        "caught_mons": "tc_caught_mons", "hof_hours": "tc_hof_hours", "hof_minutes": "tc_hof_minutes",
        "hof_seconds": "tc_hof_seconds", "link_wins": "tc_link_wins", "link_losses": "tc_link_losses",
        "trades": "tc_trades", "pokeblocks": "tc_pokeblocks", "contests": "tc_contests",
        "frontier_bp": "tc_frontier_bp", "all_hoenn": "tc_all_hoenn", "all_paintings": "tc_all_paintings",
        "all_symbols": "tc_all_symbols",
    }
    for key in d.keys():
        var k := str(key)
        var prop := k if k.begins_with("tc_") else str(map.get(k, ""))
        if prop == "":
            continue
        set(prop, d[key])
    if d.has("play_hours") or d.has("play_minutes") or d.has("tc_play_hours") or d.has("tc_play_minutes"):
        tc_time_override = true
    if d.has("caught_mons") or d.has("tc_caught_mons"):
        tc_caught_override = true
    if d.has("time_override"):
        tc_time_override = bool(d["time_override"])
    if d.has("caught_override"):
        tc_caught_override = bool(d["caught_override"])

## 清除注入覆盖，恢复为动态读取 _gs.play_time / 图鉴 owned 计数。
func clear_trainer_card_overrides() -> void:
    tc_time_override = false
    tc_caught_override = false

func get_trainer_card_state() -> Dictionary:
    var female := player_gender == "FEMALE"
    var stars := _tc_stars()
    var side_pattern := "back_%d.png" if _tc_on_back else "front_%d.png"
    return {
        "open": _tc_open, "on_back": _tc_on_back, "flip_phase": _tc_flip_phase,
        "card_top": _tc_card_top, "animating": _tc_flip_phase != 0,
        "stars": stars, "badges": _tc_badges_mask(),
        "gender": player_gender, "name": player_name, "money": _player_money(),
        "has_pokedex": _tc_has_pokedex(), "caught_mons": _tc_caught_count_value(),
        "trainer_id": tc_trainer_id, "trainer_id_full": player_trainer_id, "colon_invisible": _tc_colon_invisible,
        "play_time": "%d:%02d" % [_tc_play_hours_value(), _tc_play_minutes_value()],
        "play_hours": _tc_play_hours_value(), "play_minutes": _tc_play_minutes_value(),
        "play_seconds": int(GameSystemsScript.play_time_values(_gs).get("seconds", 0)),
        "back_rows": _tc_back_rows(),
        "bg_path": TRAINER_CARD_DIR + ("bg_female.png" if female else "bg.png"),
        "card_path": TRAINER_CARD_DIR + (side_pattern % stars),
        "pic_path": TRAINER_FRONT_DIR + ("may.png" if female else "brendan.png"),
    }

# ---------------------------------------------------------------------------
# 图鉴（POKéDEX，原版 src/pokedex.c / pokedex_area_screen.c / pokedex_cry_screen.c）
#   P 键打开；主列表（Hoenn/National、6 种排序、11 行滚动窗、三只精灵、旋转球、
#   滚动条/箭头/开始菜单）→ 信息页（AREA/CRY/SIZE/CANCEL 标签，编号/名称/分类/
#   HT/WT/描述/脚印）→ 区域地图（区域高亮闪烁/特殊区域标记/AREA UNKNOWN）/
#   叫声页（WAV 播放 + 波形 + VU 指针）/ 尺寸剪影页；SELECT(S) 搜索菜单与结果列表。
# ---------------------------------------------------------------------------

const PDX_DIR := "res://assets/gba/overworld/pokedex/"
const PDX_MON_DIR := "res://assets/gba/battle/mons/"
const PDX_TRAINER_DIR := "res://assets/gba/battle/trainers/front/"
const PDX_NARROW_TEX_PATH := "res://assets/gba/battle/menu/font_narrow.png"
const PDX_NARROW_WIDTHS_PATH := "res://assets/gba/battle/menu/font_narrow_widths.json"

const PDX_PAGE_MAIN := 0
const PDX_PAGE_INFO := 1
const PDX_PAGE_SEARCH := 2
const PDX_PAGE_SEARCH_RESULTS := 3
const PDX_PAGE_AREA := 4
const PDX_PAGE_CRY := 5
const PDX_PAGE_SIZE := 6

const PDX_SCREEN_AREA := 0
const PDX_SCREEN_CRY := 1
const PDX_SCREEN_SIZE := 2
const PDX_SCREEN_CANCEL := 3

const PDX_SHADOW := Color(189.0 / 255.0, 189.0 / 255.0, 189.0 / 255.0, 1.0)
const PDX_SHADOW_SEARCH := Color(222.0 / 255.0, 222.0 / 255.0, 222.0 / 255.0, 1.0)
const PDX_BLACK := Color(0.0, 0.0, 0.0, 1.0)

var _pdx_open: bool = false
var _pdx_data_loaded: bool = false
var _pdx_data: Dictionary = {}
var _pdx_species: Dictionary = {}
var _pdx_mon: Dictionary = {}
var _pdx_nat_keys: Array = []
var _pdx_nat_to_key: Dictionary = {}
var _pdx_key_to_nat: Dictionary = {}
var _pdx_seen: Dictionary = {}
var _pdx_owned: Dictionary = {}
var _pdx_seeded: bool = false
var _pdx_mode: int = 0
var _pdx_order: int = 0
var _pdx_selected: int = 0
var _pdx_list: Array = []
var _pdx_count: int = 0
var _pdx_seen_count: int = 0
var _pdx_own_count: int = 0
var _pdx_page: int = PDX_PAGE_MAIN
var _pdx_is_search_results: bool = false
var _pdx_selected_screen: int = PDX_SCREEN_AREA
var _pdx_new_entry: bool = false
var _pdx_menu_open: bool = false
var _pdx_menu_cursor: int = 0
var _pdx_menu_y: int = 0
var _pdx_arrow_phase: int = 0
var _pdx_cursor_phase: int = 0
var _pdx_data2: int = 0
var _pdx_scroll_timer: int = 0
var _pdx_scroll_dir: int = 0
var _pdx_scroll_step: int = 0
var _pdx_scroll_speed: int = 0
var _pdx_scroll_max: int = 0
var _pdx_scroll_inc: int = 0
var _pdx_ball_step: int = 0
var _pdx_ball_rot: int = 64
var _pdx_sprites: Array = []
var _pdx_narrow_tex: Texture2D = null
var _pdx_narrow_widths: Array = []
var _pdx_backup_mode: int = 0
var _pdx_backup_order: int = 0
var _pdx_backup_selected: int = 0
# 区域页
var _pdx_area_glow: Array = []
var _pdx_area_special: Array = []
var _pdx_area_unknown: bool = false
var _pdx_area_showing_markers: bool = false
var _pdx_area_glow_timer: int = 0
var _pdx_area_marker_timer: int = 0
var _pdx_area_flash_counter: int = 1
var _pdx_area_bld_lo: int = 0
var _pdx_area_bld_hi: int = 64
var _pdx_area_num_overworld: int = 0
var _pdx_area_num_special: int = 0
# 叫声页 / 叫声播放
var _pdx_cry_player: AudioStreamPlayer = null
var _pdx_cry_pcm: PackedByteArray = PackedByteArray()
var _pdx_cry_rate: int = 11025
var _pdx_cry_playing: bool = false
var _pdx_cry_pos: float = 0.0
var _pdx_cry_key: String = ""
var _pdx_cry_cache: Dictionary = {}
var _pdx_cry_needle_rot: float = 32.0
var _pdx_cry_needle_target: float = 32.0
# 搜索
var _pdx_search_focus: String = "topbar"
var _pdx_search_topbar: int = 0
var _pdx_search_item: int = 0
var _pdx_search_vals: Dictionary = {"name": 0, "color": 0, "type_l": 0, "type_r": 0, "order": 0, "mode": 0}
var _pdx_search_scroll: Dictionary = {"name": 0, "color": 0, "type_l": 0, "type_r": 0, "order": 0, "mode": 0}
var _pdx_search_edit: int = 0
var _pdx_search_scroll_backup: int = 0
var _pdx_search_phase: String = ""
var _pdx_search_timer: int = 0
var _pdx_search_success: bool = false
var _pdx_search_msg: String = ""

## 图鉴 seen/owned 持久化在 _gs["pokedex"]（随存档 / 战斗场景切换保留）；工作字典与 _gs 共享同一引用。
func _pdx_bind_gs_maps() -> void:
    if _gs.is_empty():
        return
    var pdx_any = _gs.get("pokedex", null)
    if not (pdx_any is Dictionary):
        pdx_any = {"seen": {}, "owned": {}}
        _gs["pokedex"] = pdx_any
    var pdx: Dictionary = pdx_any as Dictionary
    if not (pdx.get("seen", null) is Dictionary):
        pdx["seen"] = {}
    if not (pdx.get("owned", null) is Dictionary):
        pdx["owned"] = {}
    _pdx_seen = pdx["seen"] as Dictionary
    _pdx_owned = pdx["owned"] as Dictionary

func _pdx_refresh_if_open() -> void:
    if _pdx_open:
        _pdx_rebuild_list()
        _pdx_reset_sprites()

func _pdx_mark_seen_key(raw: String) -> bool:
    var k := _pdx_key_norm(raw)
    if k == "":
        return false
    _pdx_ensure_data()
    if not _pdx_species.has(k):
        return false
    var changed := false
    if not bool(_pdx_seen.get(k, false)):
        _pdx_seen[k] = true
        changed = true
    if changed:
        _pdx_refresh_if_open()
    return changed

func _pdx_mark_owned_key(raw: String) -> bool:
    var k := _pdx_key_norm(raw)
    if k == "":
        return false
    _pdx_ensure_data()
    if not _pdx_species.has(k):
        return false
    var changed := false
    if not bool(_pdx_seen.get(k, false)):
        _pdx_seen[k] = true
        changed = true
    if not bool(_pdx_owned.get(k, false)):
        _pdx_owned[k] = true
        changed = true
    if changed:
        _pdx_refresh_if_open()
    return changed

## 对外：登记图鉴 seen（野外/训练家对战目击；原版 SetWildMonSeenFlag / 训练家战开场）。
func system_mark_pokedex_seen(species: String) -> bool:
    return _pdx_mark_seen_key(species)

func system_mark_pokedex_owned(species: String) -> bool:
    return _pdx_mark_owned_key(species)

func _pdx_ensure_data() -> void:
    if _pdx_data_loaded:
        return
    _pdx_data_loaded = true
    var d = _read_json("res://data/pokedex.json")
    if d is Dictionary:
        _pdx_data = d
    var sp = _pdx_data.get("species", {})
    if sp is Dictionary:
        _pdx_species = sp
    var pok = _read_json("res://data/pokemon.json")
    if pok is Dictionary and pok.get("species", null) is Dictionary:
        _pdx_mon = pok["species"]
    var arr: Array = []
    for k in _pdx_species.keys():
        arr.append(str(k))
    arr.sort_custom(func(a, b):
        return int((_pdx_species[a] as Dictionary).get("national_dex", 0)) < int((_pdx_species[b] as Dictionary).get("national_dex", 0)))
    _pdx_nat_keys = arr
    _pdx_nat_to_key = {}
    _pdx_key_to_nat = {}
    for i in range(arr.size()):
        var key := str(arr[i])
        var nat := int((_pdx_species[key] as Dictionary).get("national_dex", i + 1))
        _pdx_nat_to_key[nat] = key
        _pdx_key_to_nat[key] = nat
    if _pdx_narrow_tex == null and ResourceLoader.exists(PDX_NARROW_TEX_PATH):
        _pdx_narrow_tex = load(PDX_NARROW_TEX_PATH) as Texture2D
    if _pdx_narrow_widths.is_empty():
        var nw = _read_json(PDX_NARROW_WIDTHS_PATH)
        if nw is Array:
            _pdx_narrow_widths = nw

func _pdx_national_enabled() -> bool:
    return _flag_is_set("FLAG_SYS_NATIONAL_DEX")

func _pdx_key_norm(raw: String) -> String:
    var s := raw.strip_edges().to_upper()
    if s.begins_with("SPECIES_"):
        s = s.substr(8)
    if s.begins_with("NATIONAL_DEX_"):
        s = s.substr(13)
    return s

func _pdx_is_seen_key(key: String) -> bool:
    return bool(_pdx_seen.get(key, false))

func _pdx_is_owned_key(key: String) -> bool:
    return bool(_pdx_owned.get(key, false))

func _pdx_is_seen_nat(nat: int) -> bool:
    var key := str(_pdx_nat_to_key.get(nat, ""))
    return key != "" and bool(_pdx_seen.get(key, false))

func _pdx_is_owned_nat(nat: int) -> bool:
    var key := str(_pdx_nat_to_key.get(nat, ""))
    return key != "" and bool(_pdx_owned.get(key, false))

func _pdx_hoenn_dex_of_nat(nat: int) -> int:
    var key := str(_pdx_nat_to_key.get(nat, ""))
    if key == "":
        return 0
    return int((_pdx_species[key] as Dictionary).get("hoenn_dex", 0))

func _pdx_national_to_hoenn(nat: int) -> int:
    # 原版 NationalToHoennOrder：不在丰缘图鉴的返回 0
    return _pdx_hoenn_dex_of_nat(nat)

func _pdx_hoenn_to_national(hoenn_no: int) -> int:
    if hoenn_no < 1 or hoenn_no > 202:
        return 0
    var arr = _pdx_data.get("hoenn_order", [])
    if hoenn_no - 1 < (arr as Array).size():
        var key := str(arr[hoenn_no - 1])
        return int(_pdx_key_to_nat.get(key, 0))
    return 0

func _pdx_species_display_name(key: String) -> String:
    var rec = _pdx_mon.get(key, null)
    if rec is Dictionary:
        var nm := str((rec as Dictionary).get("name", ""))
        if nm != "":
            return nm
    return key.replace("_", " ")

func _pdx_seed_party_if_needed() -> void:
    if _pdx_seeded:
        return
    _pdx_seeded = true
    if player_party.is_empty():
        return
    _pdx_ensure_data()
    var changed := false
    for m in player_party:
        if not (m is Dictionary):
            continue
        var key := _pdx_key_norm(str((m as Dictionary).get("species", "")))
        if key != "" and _pdx_species.has(key):
            if not bool(_pdx_seen.get(key, false)) or not bool(_pdx_owned.get(key, false)):
                changed = true
            _pdx_seen[key] = true
            _pdx_owned[key] = true
    if changed:
        _pdx_refresh_if_open()

func _pdx_get_species_rec(nat: int) -> Dictionary:
    var key := str(_pdx_nat_to_key.get(nat, ""))
    if key == "":
        return {}
    return _pdx_species.get(key, {}) as Dictionary

func _pdx_selected_entry() -> Dictionary:
    if _pdx_selected < 0 or _pdx_selected >= _pdx_list.size():
        return {}
    return _pdx_list[_pdx_selected] as Dictionary

func _pdx_selected_key() -> String:
    var e := _pdx_selected_entry()
    if e.is_empty():
        return ""
    var nat := int(e.get("dex_num", 0))
    if nat == 0xFFFF:
        return ""
    return str(_pdx_nat_to_key.get(nat, ""))

func _pdx_rebuild_list() -> void:
    _pdx_ensure_data()
    var data := _pdx_data
    var list: Array = []
    list.resize(386)
    for i in range(386):
        list[i] = {"dex_num": 0xFFFF, "seen": false, "owned": false}
    var mode := _pdx_mode
    if mode == 1 and not _pdx_national_enabled():
        mode = 0
    var is_hoenn := mode == 0
    var dex_count := 202 if is_hoenn else 386
    var count := 0
    var order := _pdx_order
    match order:
        0:
            if is_hoenn:
                for i in range(202):
                    var nat := _pdx_hoenn_to_national(i + 1)
                    var key := str(_pdx_nat_to_key.get(nat, ""))
                    var sn := _pdx_is_seen_key(key)
                    var on := _pdx_is_owned_key(key)
                    list[i] = {"dex_num": nat, "seen": sn, "owned": on}
                    if sn:
                        count = i + 1
            else:
                var r5 := 0
                var r10 := false
                for i in range(386):
                    var nat := i + 1
                    if _pdx_is_seen_nat(nat):
                        r10 = true
                    if r10:
                        var key := str(_pdx_nat_to_key.get(nat, ""))
                        var sn := _pdx_is_seen_key(key)
                        list[r5] = {"dex_num": nat, "seen": sn, "owned": _pdx_is_owned_key(key)}
                        if sn:
                            count = r5 + 1
                        r5 += 1
        1:
            var arr = ((data.get("orders", {}) as Dictionary).get("alphabetical", [])) as Array
            for nat_v in arr:
                var nat := int(nat_v)
                if _pdx_national_to_hoenn(nat) <= dex_count and _pdx_is_seen_nat(nat):
                    list[count] = {"dex_num": nat, "seen": true, "owned": _pdx_is_owned_nat(nat)}
                    count += 1
        2, 3:
            var arr = ((data.get("orders", {}) as Dictionary).get("weight", [])) as Array
            if order == 2:
                for ii in range(arr.size() - 1, -1, -1):
                    var nat := int(arr[ii])
                    if _pdx_national_to_hoenn(nat) <= dex_count and _pdx_is_owned_nat(nat):
                        list[count] = {"dex_num": nat, "seen": true, "owned": true}
                        count += 1
            else:
                for ii in range(arr.size()):
                    var nat := int(arr[ii])
                    if _pdx_national_to_hoenn(nat) <= dex_count and _pdx_is_owned_nat(nat):
                        list[count] = {"dex_num": nat, "seen": true, "owned": true}
                        count += 1
        4, 5:
            var arr = ((data.get("orders", {}) as Dictionary).get("height", [])) as Array
            if order == 4:
                for ii in range(arr.size() - 1, -1, -1):
                    var nat := int(arr[ii])
                    if _pdx_national_to_hoenn(nat) <= dex_count and _pdx_is_owned_nat(nat):
                        list[count] = {"dex_num": nat, "seen": true, "owned": true}
                        count += 1
            else:
                for ii in range(arr.size()):
                    var nat := int(arr[ii])
                    if _pdx_national_to_hoenn(nat) <= dex_count and _pdx_is_owned_nat(nat):
                        list[count] = {"dex_num": nat, "seen": true, "owned": true}
                        count += 1
    for i in range(count, 386):
        list[i] = {"dex_num": 0xFFFF, "seen": false, "owned": false}
    _pdx_list = list
    _pdx_count = count
    # 计数：按当前 dexMode（Hoenn 模式统计丰缘 202，National 模式统计全部 386）
    var h_seen := 0
    var h_own := 0
    for i in range(202):
        var nat := _pdx_hoenn_to_national(i + 1)
        if _pdx_is_seen_nat(nat):
            h_seen += 1
        if _pdx_is_owned_nat(nat):
            h_own += 1
    if is_hoenn:
        _pdx_seen_count = h_seen
        _pdx_own_count = h_own
    else:
        var n_seen := 0
        var n_own := 0
        for i in range(1, 387):
            if _pdx_is_seen_nat(i):
                n_seen += 1
            if _pdx_is_owned_nat(i):
                n_own += 1
        _pdx_seen_count = n_seen
        _pdx_own_count = n_own
    if _pdx_count <= 0:
        _pdx_selected = 0
    elif _pdx_selected >= _pdx_count:
        _pdx_selected = _pdx_count - 1
    if _pdx_selected < 0:
        _pdx_selected = 0

func _pdx_counts_pair() -> Dictionary:
    # 返回 {hoenn_seen, hoenn_own, nat_seen, nat_own}
    var hs := 0
    var ho := 0
    for i in range(202):
        var nat := _pdx_hoenn_to_national(i + 1)
        if _pdx_is_seen_nat(nat):
            hs += 1
        if _pdx_is_owned_nat(nat):
            ho += 1
    var ns := 0
    var no := 0
    for i in range(1, 387):
        if _pdx_is_seen_nat(i):
            ns += 1
        if _pdx_is_owned_nat(i):
            no += 1
    return {"hoenn_seen": hs, "hoenn_own": ho, "nat_seen": ns, "nat_own": no}

func _pdx_reset_sprites() -> void:
    _pdx_scroll_timer = 0
    _pdx_scroll_dir = 0
    _pdx_scroll_step = 0
    _pdx_sprites.clear()
    _pdx_sprites = _pdx_make_sprites(_pdx_selected)

func _pdx_make_sprites(sel: int) -> Array:
    var out: Array = []
    for d in [-1, 0, 1]:
        var idx := sel + int(d)
        if idx < 0 or idx >= _pdx_count:
            continue
        var e: Dictionary = _pdx_list[idx]
        if int(e.get("dex_num", 0xFFFF)) == 0xFFFF:
            continue
        if not bool(e.get("seen", false)):
            continue
        out.append({"idx": idx, "data5": int(d) * 32})
    return out

func _pdx_open_internal(keep_state: bool = false) -> bool:
    if _pdx_open:
        return false
    if _tc_open:
        return false
    if _dialog_open or _script_active or _fade_mode == "out":
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return false
    _pdx_ensure_data()
    _pdx_seed_party_if_needed()
    _pdx_open = true
    _pdx_page = PDX_PAGE_MAIN
    _pdx_is_search_results = false
    _pdx_menu_open = false
    _pdx_menu_cursor = 0
    _pdx_menu_y = 0
    _pdx_selected_screen = PDX_SCREEN_AREA
    if not keep_state:
        _pdx_scroll_speed = 0
    _pdx_rebuild_list()
    _pdx_reset_sprites()
    _held_dir = 0
    queue_redraw()
    return true

## 打开图鉴（与训练家卡/对话/淡出互斥）
func open_pokedex() -> bool:
    return _pdx_open_internal(false)

func _open_pokedex() -> bool:
    return _pdx_open_internal(false)

func close_pokedex() -> bool:
    if not _pdx_open:
        return false
    _pdx_stop_cry()
    _pdx_open = false
    _pdx_menu_open = false
    _pdx_menu_y = 0
    _pdx_scroll_dir = 0
    _pdx_scroll_timer = 0
    queue_redraw()
    return true

func is_pokedex_open() -> bool:
    return _pdx_open

func _pdx_exit_search_to_list(restore: bool = false) -> void:
    _pdx_stop_cry()
    _pdx_is_search_results = false
    _pdx_page = PDX_PAGE_MAIN
    _pdx_search_phase = ""
    _pdx_search_timer = 0
    _pdx_search_msg = ""
    if restore:
        _pdx_mode = _pdx_backup_mode
        _pdx_order = _pdx_backup_order
        _pdx_selected = _pdx_backup_selected
        _pdx_ball_rot = 64
    _pdx_rebuild_list()
    _pdx_reset_sprites()

func _pdx_handle_key(keycode: int) -> void:
    if keycode == KEY_ESCAPE:
        if _pdx_page == PDX_PAGE_SEARCH:
            _pdx_exit_search_to_list(true)
        elif _pdx_page == PDX_PAGE_SEARCH_RESULTS:
            _pdx_exit_search_to_list(true)
        elif _pdx_page == PDX_PAGE_INFO:
            _pdx_exit_info_to_list()
        elif _pdx_page == PDX_PAGE_AREA or _pdx_page == PDX_PAGE_CRY or _pdx_page == PDX_PAGE_SIZE:
            _pdx_back_to_info()
        else:
            close_pokedex()
        return
    match _pdx_page:
        PDX_PAGE_MAIN, PDX_PAGE_SEARCH_RESULTS:
            _pdx_input_list(keycode)
        PDX_PAGE_INFO:
            _pdx_input_info(keycode)
        PDX_PAGE_AREA:
            _pdx_input_area(keycode)
        PDX_PAGE_CRY:
            _pdx_input_cry(keycode)
        PDX_PAGE_SIZE:
            _pdx_input_size(keycode)
        PDX_PAGE_SEARCH:
            _pdx_input_search(keycode)

func _pdx_is_a(k: int) -> bool:
    return k == KEY_Z or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE

func _pdx_is_b(k: int) -> bool:
    return k == KEY_X or k == KEY_BACKSPACE

func _pdx_input_list(k: int) -> void:
    if _pdx_menu_open:
        var max_cursor := 4 if _pdx_page == PDX_PAGE_SEARCH_RESULTS else 3
        var target_y := 96 if _pdx_page == PDX_PAGE_SEARCH_RESULTS else 80
        if _pdx_menu_y < target_y:
            return
        if k == KEY_UP:
            if _pdx_menu_cursor > 0:
                _pdx_menu_cursor -= 1
        elif k == KEY_DOWN:
            if _pdx_menu_cursor < max_cursor:
                _pdx_menu_cursor += 1
        elif _pdx_is_a(k):
            match _pdx_menu_cursor:
                0:
                    _pdx_menu_open = false
                1:
                    _pdx_selected = 0
                    _pdx_ball_rot = 64
                    _pdx_menu_open = false
                    _pdx_reset_sprites()
                2:
                    _pdx_selected = maxi(0, _pdx_count - 1)
                    _pdx_ball_rot = _pdx_count * 16 + 48
                    _pdx_menu_open = false
                    _pdx_reset_sprites()
                3:
                    _pdx_menu_open = false
                    if _pdx_page == PDX_PAGE_MAIN:
                        close_pokedex()
                    else:
                        _pdx_exit_search_to_list(true)
                4:
                    _pdx_menu_open = false
                    close_pokedex()
        elif _pdx_is_b(k) or k == KEY_TAB:
            _pdx_menu_open = false
        return
    if _pdx_scroll_dir != 0:
        return
    if k == KEY_TAB:
        if _pdx_menu_y == 0:
            _pdx_menu_open = true
            _pdx_menu_cursor = 0
        return
    if k == KEY_S:
        _pdx_open_search_menu()
        return
    if _pdx_is_b(k):
        if _pdx_page == PDX_PAGE_SEARCH_RESULTS:
            _pdx_exit_search_to_list(true)
        else:
            close_pokedex()
        return
    if _pdx_is_a(k):
        var e := _pdx_selected_entry()
        if not e.is_empty() and int(e.get("dex_num", 0xFFFF)) != 0xFFFF and bool(e.get("seen", false)):
            _pdx_enter_info()
        return
    if _pdx_count <= 0:
        return
    if k == KEY_UP:
        if _pdx_selected > 0:
            _pdx_start_scroll(1)
    elif k == KEY_DOWN:
        if _pdx_selected < _pdx_count - 1:
            _pdx_start_scroll(2)
    elif k == KEY_LEFT:
        if _pdx_selected > 0:
            var starting := _pdx_selected
            for _i in range(7):
                if _pdx_selected > 0:
                    _pdx_selected -= 1
            _pdx_ball_rot += 16 * (_pdx_selected - starting)
            _pdx_scroll_speed = 0
            _pdx_reset_sprites()
    elif k == KEY_RIGHT:
        if _pdx_selected < _pdx_count - 1:
            var starting := _pdx_selected
            for _i in range(7):
                if _pdx_selected < _pdx_count - 1:
                    _pdx_selected += 1
            _pdx_ball_rot += 16 * (_pdx_selected - starting)
            _pdx_scroll_speed = 0
            _pdx_reset_sprites()

func _pdx_start_scroll(dir: int) -> void:
    var inc_arr := [4, 8, 16, 32, 32]
    var tim_arr := [8, 4, 2, 1, 1]
    var idx := clampi(_pdx_scroll_speed / 4, 0, 4)
    var inc := int(inc_arr[idx])
    var timer := int(tim_arr[idx])
    _pdx_scroll_dir = dir
    _pdx_scroll_inc = inc
    _pdx_scroll_max = timer
    _pdx_scroll_timer = timer
    _pdx_ball_step = int(inc / 2)
    if dir == 1:
        _pdx_selected = maxi(0, _pdx_selected - 1)
        # CreateScrollingPokemonSprite：新出现的上方精灵 data[5] = -64
        var idx_new := _pdx_selected - 1
        if idx_new >= 0 and idx_new < _pdx_count:
            var e: Dictionary = _pdx_list[idx_new]
            if int(e.get("dex_num", 0xFFFF)) != 0xFFFF and bool(e.get("seen", false)):
                _pdx_sprites.append({"idx": idx_new, "data5": -64})
    else:
        _pdx_selected = mini(_pdx_count - 1, _pdx_selected + 1)
        var idx_new := _pdx_selected + 1
        if idx_new >= 0 and idx_new < _pdx_count:
            var e: Dictionary = _pdx_list[idx_new]
            if int(e.get("dex_num", 0xFFFF)) != 0xFFFF and bool(e.get("seen", false)):
                _pdx_sprites.append({"idx": idx_new, "data5": 64})
    if _pdx_scroll_speed < 12:
        _pdx_scroll_speed += 1
    _pdx_update_scroll_step()

func _pdx_update_scroll_step() -> void:
    if _pdx_scroll_dir == 0:
        return
    if _pdx_scroll_timer > 0:
        _pdx_scroll_timer -= 1
    var st := int(16 * (_pdx_scroll_max - _pdx_scroll_timer) / maxi(1, _pdx_scroll_max))
    _pdx_scroll_step = st
    for s_v in _pdx_sprites:
        var s := s_v as Dictionary
        if _pdx_scroll_dir == 1:
            s["data5"] = int(s.get("data5", 0)) + _pdx_scroll_inc
        else:
            s["data5"] = int(s.get("data5", 0)) - _pdx_scroll_inc
    if _pdx_scroll_dir == 1:
        _pdx_ball_rot -= _pdx_ball_step
    else:
        _pdx_ball_rot += _pdx_ball_step
    if _pdx_scroll_timer <= 0:
        # 滚动完成：重建三只精灵，回到静止
        _pdx_scroll_dir = 0
        _pdx_scroll_step = 0
        _pdx_sprites = _pdx_make_sprites(_pdx_selected)

func _pdx_enter_info() -> void:
    _pdx_page = PDX_PAGE_INFO
    _pdx_menu_open = false
    _pdx_menu_y = 0
    _pdx_scroll_dir = 0
    _pdx_scroll_timer = 0
    var key := _pdx_selected_key()
    _pdx_start_cry(key)

func _pdx_exit_info_to_list() -> void:
    _pdx_stop_cry()
    _pdx_page = PDX_PAGE_SEARCH_RESULTS if _pdx_is_search_results else PDX_PAGE_MAIN
    _pdx_reset_sprites()

func _pdx_back_to_info() -> void:
    _pdx_stop_cry()
    _pdx_page = PDX_PAGE_INFO

func _pdx_input_info(k: int) -> void:
    if _pdx_is_b(k):
        _pdx_exit_info_to_list()
        return
    if _pdx_is_a(k):
        match _pdx_selected_screen:
            PDX_SCREEN_AREA:
                _pdx_goto_area()
            PDX_SCREEN_CRY:
                _pdx_goto_cry()
            PDX_SCREEN_SIZE:
                var e := _pdx_selected_entry()
                if not e.is_empty() and bool(e.get("owned", false)):
                    _pdx_goto_size()
            PDX_SCREEN_CANCEL:
                _pdx_exit_info_to_list()
        return
    if k == KEY_LEFT:
        if _pdx_selected_screen > 0:
            _pdx_selected_screen -= 1
    elif k == KEY_RIGHT:
        if _pdx_selected_screen < PDX_SCREEN_CANCEL:
            _pdx_selected_screen += 1
    elif k == KEY_UP:
        if _pdx_selected > 0:
            var p := _pdx_selected
            var found := false
            while p > 0:
                p -= 1
                if bool((_pdx_list[p] as Dictionary).get("seen", false)):
                    _pdx_selected = p
                    found = true
                    break
            if found:
                _pdx_ball_rot -= 16
                _pdx_stop_cry()
                _pdx_start_cry(_pdx_selected_key())
    elif k == KEY_DOWN:
        if _pdx_selected < _pdx_count - 1:
            var p := _pdx_selected
            var found := false
            while p < _pdx_count - 1:
                p += 1
                if bool((_pdx_list[p] as Dictionary).get("seen", false)):
                    _pdx_selected = p
                    found = true
                    break
            if found:
                _pdx_ball_rot += 16
                _pdx_stop_cry()
                _pdx_start_cry(_pdx_selected_key())

func _pdx_input_area(k: int) -> void:
    if _pdx_is_b(k):
        _pdx_back_to_info()
    elif k == KEY_RIGHT:
        _pdx_goto_cry()

func _pdx_input_cry(k: int) -> void:
    if _pdx_is_a(k):
        _pdx_play_cry(_pdx_selected_key())
        return
    if _pdx_is_b(k):
        _pdx_back_to_info()
        return
    if k == KEY_LEFT:
        _pdx_goto_area()
    elif k == KEY_RIGHT:
        var e := _pdx_selected_entry()
        if not e.is_empty() and bool(e.get("owned", false)):
            _pdx_goto_size()

func _pdx_input_size(k: int) -> void:
    if _pdx_is_b(k):
        _pdx_back_to_info()
    elif k == KEY_LEFT:
        _pdx_goto_cry()

# ---- 区域页 ----
func _pdx_goto_area() -> void:
    _pdx_selected_screen = PDX_SCREEN_AREA
    _pdx_page = PDX_PAGE_AREA
    _pdx_init_area(_pdx_selected_key())

func _pdx_init_area(key: String) -> void:
    _pdx_stop_cry()
    var map: Array = []
    map.resize(32 * 20)
    for i in range(32 * 20):
        map[i] = 0
    var ad = (_pdx_data.get("areas", {}) as Dictionary).get(key, null)
    var areas: Array = []
    var specials: Array = []
    if ad is Dictionary:
        var a1 = (ad as Dictionary).get("areas", [])
        if a1 is Array:
            areas = a1
        var a2 = (ad as Dictionary).get("special", [])
        if a2 is Array:
            specials = a2
    _pdx_area_num_overworld = areas.size()
    _pdx_area_num_special = specials.size()
    _pdx_area_unknown = areas.is_empty() and specials.is_empty()
    var layout = _pdx_data.get("region_layout", [])
    for r in range(mini(15, (layout as Array).size())):
        var row = layout[r]
        if not (row is Array):
            continue
        for c in range(mini(28, (row as Array).size())):
            var sec := str(row[c])
            if sec != "MAPSEC_NONE" and areas.has(sec):
                map[(r + 2) * 32 + (c + 1)] = 0xFFFF
    # 边缘 / 角标记（与原版 BuildAreaGlowTilemap 一致）
    for y in range(20):
        for x in range(32):
            var j := y * 32 + x
            if map[j] == 0xFFFF:
                if x != 0 and map[j - 1] != 0xFFFF:
                    map[j - 1] = int(map[j - 1]) | 2     # 左侧邻居的左边缘 = GLOW_EDGE_L
                if x != 31 and map[j + 1] != 0xFFFF:
                    map[j + 1] = int(map[j + 1]) | 1     # 右侧邻居的右边缘 = GLOW_EDGE_R
                if y != 0 and map[j - 32] != 0xFFFF:
                    map[j - 32] = int(map[j - 32]) | 8   # 上方邻居的上边缘 = GLOW_EDGE_T
                if y != 19 and map[j + 32] != 0xFFFF:
                    map[j + 32] = int(map[j + 32]) | 4   # 下方邻居的下边缘 = GLOW_EDGE_B
                if x != 0 and y != 0 and map[j - 33] != 0xFFFF:
                    map[j - 33] = int(map[j - 33]) | 16
                if x != 31 and y != 0 and map[j - 31] != 0xFFFF:
                    map[j - 31] = int(map[j - 31]) | 64
                if x != 0 and y != 19 and map[j + 31] != 0xFFFF:
                    map[j + 31] = int(map[j + 31]) | 32
                if x != 31 and y != 19 and map[j + 33] != 0xFFFF:
                    map[j + 33] = int(map[j + 33]) | 128
    var glow_map = _pdx_data.get("glow_mapping", [])
    for i in range(32 * 20):
        if map[i] == 0xFFFF:
            map[i] = 16   # GLOW_TILE_FULL
        elif int(map[i]) != 0:
            var flags := int(map[i])
            if flags & 2:
                flags &= ~(16 | 32)
            if flags & 1:
                flags &= ~(64 | 128)
            if flags & 8:
                flags &= ~(64 | 16)
            if flags & 4:
                flags &= ~(128 | 32)
            var tid := 0
            if glow_map is Array and flags < (glow_map as Array).size():
                tid = int(glow_map[flags])
            map[i] = tid
    _pdx_area_glow = map
    _pdx_area_special = []
    var secs = _pdx_data.get("region_sections", {})
    if secs is Dictionary:
        for sec_v in specials:
            var sec := str(sec_v)
            var rec = (secs as Dictionary).get(sec, null)
            if rec is Dictionary:
                var sx := int((rec as Dictionary).get("x", 0))
                var sy := int((rec as Dictionary).get("y", 0))
                var sw := int((rec as Dictionary).get("width", 1))
                var sh := int((rec as Dictionary).get("height", 1))
                var cx := 8 * (sx + 1) + 4 + 4 * (sw - 1)
                var cy := 8 * sy + 28 + 4 * (sh - 1)
                _pdx_area_special.append(Vector2(cx, cy))
    _pdx_area_marker_timer = 0
    _pdx_area_glow_timer = 0
    _pdx_area_bld_lo = 0
    _pdx_area_bld_hi = 64
    _pdx_area_flash_counter = 1
    if _pdx_area_num_special > 0 and _pdx_area_num_overworld == 0:
        _pdx_area_showing_markers = true
    else:
        _pdx_area_showing_markers = false

func _pdx_tick_area() -> void:
    if not _pdx_area_showing_markers:
        _pdx_area_glow_timer += 1
        if _pdx_area_glow_timer & 1:
            _pdx_area_bld_lo = (_pdx_area_bld_lo + 4) & 0x7F
        else:
            _pdx_area_bld_hi = (_pdx_area_bld_hi + 4) & 0x7F
        if _pdx_area_glow_timer >= 64:
            _pdx_area_glow_timer = 0
            if _pdx_area_num_special != 0:
                _pdx_area_showing_markers = true
    else:
        _pdx_area_marker_timer += 1
        if _pdx_area_marker_timer > 12:
            _pdx_area_marker_timer = 0
            _pdx_area_flash_counter += 1
            if _pdx_area_flash_counter > 4:
                _pdx_area_flash_counter = 1
                if _pdx_area_num_overworld != 0:
                    _pdx_area_showing_markers = false

# ---- 叫声 ----
func _pdx_ensure_cry_player() -> void:
    if _pdx_cry_player != null:
        return
    _pdx_cry_player = AudioStreamPlayer.new()
    _pdx_cry_player.name = "PokedexCryPlayer"
    add_child(_pdx_cry_player)

func _pdx_cry_file_for_key(key: String) -> String:
    var rec = _pdx_mon.get(key, null)
    if rec is Dictionary:
        var cry = (rec as Dictionary).get("cry", null)
        if cry is Dictionary:
            var f := str((cry as Dictionary).get("file", ""))
            if f != "":
                return f
    return "cries/" + key.to_lower() + ".wav"

func _pdx_load_cry_data(key: String) -> Dictionary:
    if _pdx_cry_cache.has(key):
        return _pdx_cry_cache[key] as Dictionary
    var file := _pdx_cry_file_for_key(key)
    var path := "res://data/" + file
    var out := {"ok": false, "stream": null, "pcm": PackedByteArray(), "rate": 11025}
    if FileAccess.file_exists(path):
        var raw := FileAccess.get_file_as_bytes(path)
        if raw.size() >= 44 and raw.slice(0, 4).get_string_from_ascii() == "RIFF":
            var pos := 12
            var channels := 1
            var sample_rate := 11025
            var bits := 8
            var pcm := PackedByteArray()
            while pos + 8 <= raw.size():
                var cid := raw.slice(pos, pos + 4).get_string_from_ascii()
                var csize := int(raw.decode_u32(pos + 4))
                var cstart := pos + 8
                var cend := mini(cstart + csize, raw.size())
                if cid == "fmt " and csize >= 16:
                    channels = int(raw.decode_u16(cstart + 2))
                    sample_rate = int(raw.decode_u32(cstart + 4))
                    bits = int(raw.decode_u16(cstart + 14))
                elif cid == "data":
                    pcm = raw.slice(cstart, cend)
                pos = cend + (csize & 1)
            if not pcm.is_empty() and bits == 8:
                var signed_pcm := PackedByteArray()
                signed_pcm.resize(pcm.size())
                for i in range(pcm.size()):
                    signed_pcm[i] = (int(pcm[i]) + 128) & 0xFF
                var stream := AudioStreamWAV.new()
                stream.format = AudioStreamWAV.FORMAT_8_BITS
                stream.mix_rate = sample_rate
                stream.stereo = channels == 2
                stream.data = signed_pcm
                stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
                out = {"ok": true, "stream": stream, "pcm": pcm, "rate": sample_rate}
    _pdx_cry_cache[key] = out
    return out

func _pdx_start_cry(key: String) -> void:
    _pdx_stop_cry()
    if key == "" or not _pdx_species.has(key):
        return
    var data := _pdx_load_cry_data(key)
    if not bool(data.get("ok", false)):
        return
    _pdx_ensure_cry_player()
    _pdx_cry_player.stop()
    _pdx_cry_player.stream = data.get("stream") as AudioStreamWAV
    if _pdx_cry_player.stream != null:
        _pdx_cry_player.play()
    _pdx_cry_key = key
    _pdx_cry_pcm = data.get("pcm", PackedByteArray()) as PackedByteArray
    _pdx_cry_rate = int(data.get("rate", 11025))
    _pdx_cry_pos = 0.0
    _pdx_cry_playing = true
    _pdx_cry_needle_rot = 32.0
    _pdx_cry_needle_target = 32.0

func _pdx_play_cry(key: String) -> void:
    _pdx_start_cry(key)

func _pdx_stop_cry() -> void:
    _pdx_cry_playing = false
    if _pdx_cry_player != null:
        _pdx_cry_player.stop()
    _pdx_cry_needle_target = 32.0

func _pdx_cry_peak_near(pos: float) -> int:
    if _pdx_cry_pcm.is_empty():
        return 0
    var center := int(pos)
    var peak := 0
    for i in range(-64, 64, 2):
        var idx := center + i
        if idx >= 0 and idx < _pdx_cry_pcm.size():
            var a := absi(int(_pdx_cry_pcm[idx]) - 128) * 2
            if a > peak:
                peak = a
    return mini(peak, 255)

func _pdx_tick_cry_audio() -> void:
    if _pdx_cry_playing:
        _pdx_cry_pos += float(_pdx_cry_rate) / 60.0
        if _pdx_cry_pcm.is_empty() or int(_pdx_cry_pos) >= _pdx_cry_pcm.size():
            _pdx_cry_playing = false
            if _pdx_cry_player != null:
                _pdx_cry_player.stop()

func _pdx_tick_cry_needle() -> void:
    if _pdx_cry_playing:
        var peak := _pdx_cry_peak_near(_pdx_cry_pos)
        var offset := int(peak * 208 / 256)
        _pdx_cry_needle_target = float(clampi(32 - offset, -32, 32))
    else:
        _pdx_cry_needle_target = 32.0
    var step := 5.0 if _pdx_cry_playing else 2.0
    if _pdx_cry_needle_rot < _pdx_cry_needle_target:
        _pdx_cry_needle_rot = minf(_pdx_cry_needle_rot + step, _pdx_cry_needle_target)
    elif _pdx_cry_needle_rot > _pdx_cry_needle_target:
        _pdx_cry_needle_rot = maxf(_pdx_cry_needle_rot - step, _pdx_cry_needle_target)

func _pdx_goto_cry() -> void:
    _pdx_stop_cry()
    _pdx_selected_screen = PDX_SCREEN_CRY
    _pdx_page = PDX_PAGE_CRY
    _pdx_cry_needle_rot = 32.0
    _pdx_cry_needle_target = 32.0
    _pdx_cry_pos = 0.0

func _pdx_goto_size() -> void:
    _pdx_stop_cry()
    _pdx_selected_screen = PDX_SCREEN_SIZE
    _pdx_page = PDX_PAGE_SIZE

# ---- 搜索 ----
func _pdx_open_search_menu() -> void:
    _pdx_stop_cry()
    if _pdx_page == PDX_PAGE_MAIN:
        _pdx_backup_mode = _pdx_mode
        _pdx_backup_order = _pdx_order
        _pdx_backup_selected = _pdx_selected
    # 原版 Task_LoadSearchMenu：全部参数与滚动位置清零，模式/排序取当前备份
    _pdx_search_vals = {"name": 0, "color": 0, "type_l": 0, "type_r": 0,
        "order": _pdx_backup_order, "mode": _pdx_backup_mode}
    _pdx_search_scroll = {"name": 0, "color": 0, "type_l": 0, "type_r": 0, "order": 0, "mode": 0}
    _pdx_search_edit = 0
    _pdx_search_scroll_backup = 0
    _pdx_search_phase = ""
    _pdx_search_timer = 0
    _pdx_search_success = false
    _pdx_is_search_results = false
    _pdx_page = PDX_PAGE_SEARCH
    _pdx_search_focus = "topbar"
    _pdx_search_topbar = 0
    _pdx_search_item = 0
    _pdx_search_msg = ""
    _pdx_menu_open = false
    _pdx_menu_y = 0

func _pdx_search_rows() -> Array:
    if _pdx_search_topbar == 1:
        if _pdx_national_enabled():
            return [4, 5, 6]
        return [4, 6]
    if _pdx_search_topbar == 2:
        return []
    var rows := [0, 1, 2, 3, 4]
    if _pdx_national_enabled():
        rows.append(5)
    rows.append(6)
    return rows

func _pdx_search_move(item: int, dir: String) -> int:
    # 原版 sSearchMovementMap_*：Left/Right/Up/Down，0xFF 表示不可移动
    var nat := _pdx_national_enabled()
    if _pdx_search_topbar == 1:
        match dir:
            "down":
                if item == 4:
                    return 5 if nat else 6
                if item == 5:
                    return 6
            "up":
                if item == 6:
                    return 5 if nat else 4
                if item == 5:
                    return 4
        return -1
    match dir:
        "up":
            match item:
                1: return 0
                2, 3: return 1
                4: return 2
                5: return 4
                6: return 5 if nat else 4
        "down":
            match item:
                0: return 1
                1: return 2
                2, 3: return 4
                4: return 5 if nat else 6
                5: return 6
        "left":
            if item == 3:
                return 2
        "right":
            if item == 2:
                return 3
    return -1

func _pdx_search_max_opt(item: int) -> int:
    match item:
        0: return 9
        1: return 10
        2, 3: return 17
        4: return 5
        5: return 1
    return 0

func _pdx_search_val_key(item: int) -> String:
    match item:
        0: return "name"
        1: return "color"
        2: return "type_l"
        3: return "type_r"
        4: return "order"
        5: return "mode"
    return ""

func _pdx_search_opt_title(item: int, idx: int) -> String:
    match item:
        0:
            var arr := ["DON'T SPECIFY.", "ABC", "DEF", "GHI", "JKL", "MNO", "PQR", "STU", "VWX", "YZ"]
            return str(arr[clampi(idx, 0, 9)])
        1:
            var arr := ["DON'T SPECIFY.", "RED", "BLUE", "YELLOW", "GREEN", "BLACK", "BROWN", "PURPLE", "GRAY", "WHITE", "PINK"]
            return str(arr[clampi(idx, 0, 10)])
        2, 3:
            var arr := ["NONE", "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK"]
            return str(arr[clampi(idx, 0, 17)])
        4:
            var arr := ["NUMERICAL MODE", "A TO Z MODE", "HEAVIEST MODE", "LIGHTEST MODE", "TALLEST MODE", "SMALLEST MODE"]
            return str(arr[clampi(idx, 0, 5)])
        5:
            var arr := ["HOENN DEX", "NATIONAL DEX"]
            return str(arr[clampi(idx, 0, 1)])
    return ""

func _pdx_search_opt_desc(item: int, idx: int) -> String:
    match item:
        4:
            var arr := [
                "POKéMON are listed according to their\nnumber.",
                "Spotted and owned POKéMON are listed\nalphabetically.",
                "Owned POKéMON are listed from the\nheaviest to the lightest.",
                "Owned POKéMON are listed from the\nlightest to the heaviest.",
                "Owned POKéMON are listed from the\ntallest to the smallest.",
                "Owned POKéMON are listed from the\nsmallest to the tallest.",
            ]
            return str(arr[clampi(idx, 0, 5)])
        5:
            var arr := ["HOENN region's POKéDEX", "National edition POKéDEX"]
            return str(arr[clampi(idx, 0, 1)])
    return ""

func _pdx_search_item_desc(item: int) -> String:
    match item:
        0: return "List by the first letter in the name.\nSpotted POKéMON only."
        1: return "List by body color.\nSpotted POKéMON only."
        2, 3: return "List by type.\nOwned POKéMON only."
        4: return "Select the POKéDEX listing mode."
        5: return "Select the POKéDEX mode."
        6: return "Execute search/switch."
    return ""

func _pdx_search_topbar_desc(tb: int) -> String:
    match tb:
        0: return "Search for POKéMON based on\nselected parameters."
        1: return "Switch POKéDEX listings."
        2: return "Return to the POKéDEX."
    return ""

func _pdx_tick_search() -> void:
    if _pdx_search_phase == "searching":
        _pdx_search_timer -= 1
        if _pdx_search_timer <= 0:
            _pdx_mode = int(_pdx_search_vals.get("mode", 0))
            if not _pdx_national_enabled():
                _pdx_mode = 0
            _pdx_order = clampi(int(_pdx_search_vals.get("order", 0)), 0, 5)
            _pdx_rebuild_list()
            _pdx_apply_search_filters()
            _pdx_selected = 0
            _pdx_search_success = _pdx_count > 0
            _pdx_search_phase = "done" if _pdx_search_success else "fail"
            if _pdx_search_success:
                _pdx_search_msg = "Search completed."
            else:
                _pdx_search_msg = "No matching POKéMON were found."

func _pdx_search_start() -> void:
    _pdx_search_phase = "searching"
    _pdx_search_timer = 24
    _pdx_search_success = false
    _pdx_search_msg = "Searching…\nPlease wait."

func _pdx_input_search(k: int) -> void:
    if _pdx_search_phase == "searching":
        return
    if _pdx_search_phase == "done" or _pdx_search_phase == "fail":
        if _pdx_is_a(k) or _pdx_is_b(k):
            if _pdx_search_phase == "done":
                _pdx_search_phase = ""
                _pdx_search_msg = ""
                _pdx_is_search_results = true
                _pdx_page = PDX_PAGE_SEARCH_RESULTS
                _pdx_selected = 0
                _pdx_ball_rot = 64
                _pdx_menu_open = false
                _pdx_menu_y = 0
                _pdx_reset_sprites()
            else:
                _pdx_search_phase = ""
                _pdx_search_msg = ""
                _pdx_search_focus = "menu"
                _pdx_search_item = 6
        return
    if _pdx_search_focus == "topbar":
        if k == KEY_LEFT:
            if _pdx_search_topbar > 0:
                _pdx_search_topbar -= 1
        elif k == KEY_RIGHT:
            if _pdx_search_topbar < 2:
                _pdx_search_topbar += 1
        elif _pdx_is_a(k):
            if _pdx_search_topbar == 2:
                _pdx_exit_search_to_list(true)
            elif _pdx_search_topbar == 0:
                _pdx_search_focus = "menu"
                _pdx_search_item = 0
                _pdx_search_msg = ""
            else:
                _pdx_search_focus = "menu"
                _pdx_search_item = 4
                _pdx_search_msg = ""
        elif _pdx_is_b(k):
            _pdx_exit_search_to_list(true)
    elif _pdx_search_focus == "menu":
        var dir := ""
        if k == KEY_LEFT:
            dir = "left"
        elif k == KEY_RIGHT:
            dir = "right"
        elif k == KEY_UP:
            dir = "up"
        elif k == KEY_DOWN:
            dir = "down"
        if dir != "":
            var target := _pdx_search_move(_pdx_search_item, dir)
            if target >= 0:
                _pdx_search_item = target
        elif _pdx_is_b(k):
            # 原版 SetDefaultSearchModeAndOrder：模式/排序恢复为进入搜索时的值
            _pdx_search_vals["mode"] = _pdx_backup_mode
            _pdx_search_vals["order"] = _pdx_backup_order
            _pdx_search_focus = "topbar"
            _pdx_search_msg = ""
        elif _pdx_is_a(k):
            if _pdx_search_item == 6:
                if _pdx_search_topbar == 0:
                    _pdx_search_start()
                else:
                    # SHIFT：应用模式/排序并回主列表
                    var new_mode := int(_pdx_search_vals.get("mode", 0))
                    if not _pdx_national_enabled():
                        new_mode = 0
                    _pdx_mode = new_mode
                    _pdx_order = clampi(int(_pdx_search_vals.get("order", 0)), 0, 5)
                    _pdx_selected = 0
                    _pdx_ball_rot = 64
                    _pdx_is_search_results = false
                    _pdx_page = PDX_PAGE_MAIN
                    _pdx_backup_mode = _pdx_mode
                    _pdx_backup_order = _pdx_order
                    _pdx_backup_selected = 0
                    _pdx_search_phase = ""
                    _pdx_search_msg = ""
                    _pdx_rebuild_list()
                    _pdx_reset_sprites()
            else:
                var vk := _pdx_search_val_key(_pdx_search_item)
                _pdx_search_edit = clampi(int(_pdx_search_vals.get(vk, 0)), 0, _pdx_search_max_opt(_pdx_search_item))
                _pdx_search_scroll_backup = int(_pdx_search_scroll.get(vk, 0))
                _pdx_search_focus = "option"
                _pdx_search_msg = ""
    elif _pdx_search_focus == "option":
        var vk := _pdx_search_val_key(_pdx_search_item)
        var max_opt := _pdx_search_max_opt(_pdx_search_item)
        var scr := int(_pdx_search_scroll.get(vk, 0))
        if k == KEY_UP:
            if _pdx_search_edit > 0:
                _pdx_search_edit -= 1
                if _pdx_search_edit < scr:
                    scr = maxi(0, scr - 1)
        elif k == KEY_DOWN:
            if _pdx_search_edit < max_opt:
                _pdx_search_edit += 1
                if _pdx_search_edit - scr > 5 and max_opt > 5 and scr < max_opt - 5:
                    scr += 1
        elif _pdx_is_a(k):
            _pdx_search_vals[vk] = _pdx_search_edit
            _pdx_search_scroll[vk] = scr
            _pdx_search_focus = "menu"
        elif _pdx_is_b(k):
            scr = _pdx_search_scroll_backup
            _pdx_search_focus = "menu"
        _pdx_search_scroll[vk] = scr
    if _pdx_open:
        queue_redraw()

func _pdx_type_id_of(name_raw: String) -> int:
    var nm := name_raw.strip_edges().to_upper()
    if nm.begins_with("TYPE_"):
        nm = nm.substr(5)
    var names := ["NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK"]
    var i := names.find(nm)
    return i

func _pdx_color_id_of(name_raw: String) -> int:
    var nm := name_raw.strip_edges().to_lower()
    var names := ["red", "blue", "yellow", "green", "black", "brown", "purple", "gray", "white", "pink", "grey"]
    var i := names.find(nm)
    if nm == "grey":
        return 7
    return i

func _pdx_apply_search_filters() -> void:
    # 先压缩 seen 项到前部
    var out: Array = []
    for i in range(_pdx_count):
        var e := _pdx_list[i] as Dictionary
        if bool(e.get("seen", false)):
            out.append({"dex_num": int(e.get("dex_num", 0xFFFF)), "seen": true, "owned": bool(e.get("owned", false))})
    _pdx_count = out.size()
    var abc := int(_pdx_search_vals.get("name", 0))
    if abc != 0:
        var ranges := [[0, 0, 0, 0], [0, 3, 0, 3], [3, 3, 3, 3], [6, 3, 6, 3], [9, 3, 9, 3], [12, 3, 12, 3], [15, 3, 15, 3], [18, 3, 18, 3], [21, 3, 21, 3], [24, 2, 24, 2]]
        var rg: Array = ranges[clampi(abc, 1, 9)]
        var filtered: Array = []
        for e_v in out:
            var nat := int((e_v as Dictionary).get("dex_num", 0))
            var key := str(_pdx_nat_to_key.get(nat, ""))
            var nm := _pdx_species_display_name(key)
            if nm == "":
                continue
            var ch := nm.substr(0, 1)
            var cu := ch.to_upper()
            var oc := cu.unicode_at(0)
            var lc := ch.to_lower().unicode_at(0)
            if (oc >= int(rg[0]) + 65 and oc < int(rg[0]) + 65 + int(rg[1])) or (lc >= int(rg[2]) + 97 and lc < int(rg[2]) + 97 + int(rg[3])):
                filtered.append(e_v)
        out = filtered
        _pdx_count = out.size()
    # 身体颜色
    var col_opt := int(_pdx_search_vals.get("color", 0))
    if col_opt != 0:
        var want := col_opt - 1
        var filtered: Array = []
        for e_v in out:
            var nat := int((e_v as Dictionary).get("dex_num", 0))
            var key := str(_pdx_nat_to_key.get(nat, ""))
            var rec = _pdx_mon.get(key, {})
            var color_name := ""
            if rec is Dictionary:
                color_name = str((rec as Dictionary).get("body_color", ""))
            if _pdx_color_id_of(color_name) == want:
                filtered.append(e_v)
        out = filtered
        _pdx_count = out.size()
    # 属性
    var tl_opt := int(_pdx_search_vals.get("type_l", 0))
    var tr_opt := int(_pdx_search_vals.get("type_r", 0))
    var t1 := 255
    var t2 := 255
    if tl_opt != 0:
        t1 = tl_opt - 1
    if tr_opt != 0:
        t2 = tr_opt - 1
    if t1 != 255 or t2 != 255:
        if t1 == 255:
            t1 = t2
            t2 = 255
        var filtered: Array = []
        for e_v in out:
            var e := e_v as Dictionary
            if not bool(e.get("owned", false)):
                continue
            var nat := int(e.get("dex_num", 0))
            var key := str(_pdx_nat_to_key.get(nat, ""))
            var rec = _pdx_mon.get(key, {})
            var t_a := -1
            var t_b := -1
            if rec is Dictionary:
                var types = (rec as Dictionary).get("types", [])
                if types is Array:
                    if (types as Array).size() > 0:
                        t_a = _pdx_type_id_of(str(types[0]))
                    if (types as Array).size() > 1:
                        t_b = _pdx_type_id_of(str(types[1]))
            if t2 == 255:
                if t_a == t1 or t_b == t1:
                    filtered.append(e_v)
            else:
                if (t_a == t1 and t_b == t2) or (t_a == t2 and t_b == t1):
                    filtered.append(e_v)
        out = filtered
        _pdx_count = out.size()
    # 写回 386 槽列表
    var new_list: Array = []
    new_list.resize(386)
    for i in range(386):
        if i < out.size():
            new_list[i] = out[i]
        else:
            new_list[i] = {"dex_num": 0xFFFF, "seen": false, "owned": false}
    _pdx_list = new_list
    if _pdx_count <= 0:
        _pdx_selected = 0
    elif _pdx_selected >= _pdx_count:
        _pdx_selected = _pdx_count - 1

# ---- 对外状态注入 / 查询 ----
func set_pokedex_state(d: Dictionary) -> void:
    _pdx_ensure_data()
    if d.has("seen"):
        _pdx_seen.clear()
        var sv = d["seen"]
        if sv is Array:
            for x in sv:
                var k := _pdx_key_norm(str(x))
                if _pdx_species.has(k):
                    _pdx_seen[k] = true
        elif sv is Dictionary:
            for k_v in (sv as Dictionary).keys():
                if bool((sv as Dictionary)[k_v]):
                    var k := _pdx_key_norm(str(k_v))
                    if _pdx_species.has(k):
                        _pdx_seen[k] = true
        _pdx_seeded = true
    if d.has("owned"):
        _pdx_owned.clear()
        var ov = d["owned"]
        if ov is Array:
            for x in ov:
                var k := _pdx_key_norm(str(x))
                if _pdx_species.has(k):
                    _pdx_owned[k] = true
                    _pdx_seen[k] = true
        elif ov is Dictionary:
            for k_v in (ov as Dictionary).keys():
                if bool((ov as Dictionary)[k_v]):
                    var k := _pdx_key_norm(str(k_v))
                    if _pdx_species.has(k):
                        _pdx_owned[k] = true
                        _pdx_seen[k] = true
        _pdx_seeded = true
    if d.has("national_dex"):
        _flag_set_raw("FLAG_SYS_NATIONAL_DEX", bool(d["national_dex"]))
    if d.has("dex_mode") or d.has("mode"):
        _pdx_mode = int(d.get("dex_mode", d.get("mode", 0)))
    if d.has("order"):
        _pdx_order = clampi(int(d["order"]), 0, 5)
    if d.has("selected"):
        _pdx_selected = maxi(0, int(d["selected"]))
    if d.has("selected_screen"):
        _pdx_selected_screen = clampi(int(d["selected_screen"]), 0, 3)
    if d.has("new_entry"):
        _pdx_new_entry = bool(d["new_entry"])
    if d.has("pokeball_rotation"):
        _pdx_ball_rot = int(d["pokeball_rotation"])
    if d.has("player_name"):
        player_name = str(d["player_name"])
    if d.has("player_gender"):
        player_gender = str(d["player_gender"])
    if d.has("page"):
        var pg := str(d["page"])
        match pg:
            "main", "list": _pdx_page = PDX_PAGE_MAIN
            "info": _pdx_page = PDX_PAGE_INFO
            "area": _pdx_page = PDX_PAGE_AREA
            "cry": _pdx_page = PDX_PAGE_CRY
            "size": _pdx_page = PDX_PAGE_SIZE
            "search": _pdx_page = PDX_PAGE_SEARCH
            "search_results": _pdx_page = PDX_PAGE_SEARCH_RESULTS
            _: _pdx_page = PDX_PAGE_MAIN
    if _pdx_open:
        if _pdx_page == PDX_PAGE_SEARCH_RESULTS:
            _pdx_is_search_results = true
        elif _pdx_page != PDX_PAGE_SEARCH:
            if _pdx_is_search_results and _pdx_page != PDX_PAGE_SEARCH_RESULTS:
                pass
        _pdx_rebuild_list()
        if d.has("selected"):
            # 重建后 selected 以实际 list 为准（若注入 selected 在 list 构建前，则此处再次夹取）
            pass
        # 搜索参数/注入后可强制刷新列表页码
        if _pdx_page == PDX_PAGE_MAIN or _pdx_page == PDX_PAGE_SEARCH_RESULTS:
            if _pdx_is_search_results:
                _pdx_apply_search_filters()
            _pdx_reset_sprites()
            if d.has("selected") and _pdx_count > 0:
                _pdx_selected = clampi(int(d["selected"]), 0, _pdx_count - 1)
                _pdx_reset_sprites()
        if _pdx_page == PDX_PAGE_AREA:
            if d.has("selected") and _pdx_count > 0:
                _pdx_selected = clampi(int(d["selected"]), 0, _pdx_count - 1)
            _pdx_init_area(_pdx_selected_key())
        elif _pdx_page == PDX_PAGE_CRY:
            _pdx_cry_needle_rot = 32.0
            _pdx_cry_needle_target = 32.0
        elif _pdx_page == PDX_PAGE_INFO:
            if d.has("selected") and _pdx_count > 0:
                _pdx_selected = clampi(int(d["selected"]), 0, _pdx_count - 1)
            if d.has("play_cry") and bool(d["play_cry"]):
                _pdx_start_cry(_pdx_selected_key())
    if d.has("search"):
        var sr = d["search"]
        if sr is Dictionary:
            for k in ["name", "color", "type_l", "type_r", "order", "mode"]:
                if (sr as Dictionary).has(k):
                    _pdx_search_vals[k] = int((sr as Dictionary)[k])
    if d.has("search_topbar"):
        _pdx_search_topbar = clampi(int(d["search_topbar"]), 0, 2)
    if d.has("search_item"):
        _pdx_search_item = clampi(int(d["search_item"]), 0, 6)
    if d.has("search_focus"):
        _pdx_search_focus = str(d["search_focus"])
    if d.has("search_edit"):
        _pdx_search_edit = int(d["search_edit"])
    if d.has("search_scroll"):
        var ss = d["search_scroll"]
        if ss is Dictionary:
            for k in ["name", "color", "type_l", "type_r", "order", "mode"]:
                if (ss as Dictionary).has(k):
                    _pdx_search_scroll[k] = int((ss as Dictionary)[k])
    if d.has("search_msg"):
        _pdx_search_msg = str(d["search_msg"])
    if d.has("search_phase"):
        _pdx_search_phase = str(d["search_phase"])
    if d.has("search_timer"):
        _pdx_search_timer = int(d["search_timer"])
    if not _pdx_open and bool(d.get("open", true)):
        _pdx_seeded = true
        _pdx_open_internal(true)
    elif _pdx_open:
        queue_redraw()

func _flag_set_raw(flag: String, value: bool) -> void:
    if value:
        _flags[flag] = true
    else:
        _flags.erase(flag)
    if _vm != null:
        if value:
            _vm.flags[flag] = true
        else:
            _vm.flags.erase(flag)

func get_pokedex_state() -> Dictionary:
    _pdx_ensure_data()
    var counts := _pdx_counts_pair()
    var e := _pdx_selected_entry()
    var entry := {}
    if not e.is_empty():
        entry = {
            "dex_num": int(e.get("dex_num", 0)),
            "seen": bool(e.get("seen", false)),
            "owned": bool(e.get("owned", false)),
            "key": str(_pdx_nat_to_key.get(int(e.get("dex_num", 0)), "")),
        }
    return {
        "open": _pdx_open,
        "page": _pdx_page,
        "dex_mode": _pdx_mode,
        "order": _pdx_order,
        "selected": _pdx_selected,
        "list_count": _pdx_count,
        "entry": entry,
        "seen_count": _pdx_seen_count,
        "own_count": _pdx_own_count,
        "hoenn_seen": int(counts["hoenn_seen"]),
        "hoenn_own": int(counts["hoenn_own"]),
        "national_seen": int(counts["nat_seen"]),
        "national_own": int(counts["nat_own"]),
        "national_enabled": _pdx_national_enabled(),
        "selected_screen": _pdx_selected_screen,
        "menu_open": _pdx_menu_open,
        "menu_y": _pdx_menu_y,
        "menu_cursor": _pdx_menu_cursor,
        "pokeball_rotation": _pdx_ball_rot,
        "scroll_timer": _pdx_scroll_timer,
        "scroll_dir": _pdx_scroll_dir,
        "scroll_speed": _pdx_scroll_speed,
        "is_search_results": _pdx_is_search_results,
        "new_entry": _pdx_new_entry,
        "search_focus": _pdx_search_focus,
        "search_topbar": _pdx_search_topbar,
        "search_item": _pdx_search_item,
        "search_vals": _pdx_search_vals.duplicate(),
        "search_scroll": _pdx_search_scroll.duplicate(),
        "search_edit": _pdx_search_edit,
        "search_phase": _pdx_search_phase,
        "search_timer": _pdx_search_timer,
        "search_success": _pdx_search_success,
        "search_msg": _pdx_search_msg,
        "cry_playing": _pdx_cry_playing,
        "cry_key": _pdx_cry_key,
        "cry_needle": _pdx_cry_needle_rot,
        "area_markers": _pdx_area_showing_markers,
        "area_unknown": _pdx_area_unknown,
        "area_num_glow": _pdx_area_num_overworld,
        "area_num_special": _pdx_area_num_special,
    }

func pokedex_seen_owned(seen_list: Array, owned_list: Array) -> void:
    _pdx_seen.clear()
    _pdx_owned.clear()
    _pdx_ensure_data()
    for x in seen_list:
        var k := _pdx_key_norm(str(x))
        if _pdx_species.has(k):
            _pdx_seen[k] = true
    for x in owned_list:
        var k := _pdx_key_norm(str(x))
        if _pdx_species.has(k):
            _pdx_owned[k] = true
            _pdx_seen[k] = true
    _pdx_seeded = true
    if _pdx_open:
        _pdx_rebuild_list()
        _pdx_reset_sprites()

# ---- 图鉴绘制辅助 ----
func _pdx_bg_file(base: String) -> String:
    if _pdx_is_search_results:
        return PDX_DIR + base + "_search.png"
    if _pdx_national_enabled():
        return PDX_DIR + base + "_national.png"
    return PDX_DIR + base + ".png"

func _pdx_tab_file(base: String) -> String:
    if _pdx_is_search_results:
        return PDX_DIR + base + "_search.png"
    if _pdx_national_enabled():
        return PDX_DIR + base + "_national.png"
    return PDX_DIR + base + ".png"

func _pdx_tex_file(file: String) -> Texture2D:
    return _get_tex(file)

func _pdx_blit(base: String, pos: Vector2) -> void:
    var tex := _pdx_tex_file(base)
    if tex != null:
        draw_texture(tex, pos)

func _pdx_blit_named(base: String, name: String, pos: Vector2) -> void:
    _pdx_blit(base + name, pos)

func _pdx_mon_tex(key: String) -> Texture2D:
    if key == "":
        return null
    return _get_tex(PDX_MON_DIR + key + ".png")

func _pdx_glyph_lines(text: String) -> Array:
    var lines: Array = [[]]
    var cur: Array = lines[0]
    var i := 0
    var n := text.length()
    while i < n:
        var ch := text.substr(i, 1)
        if ch == "\n":
            cur = []
            lines.append(cur)
            i += 1
        elif ch == "{":
            var j := text.find("}", i)
            if j < 0:
                i += 1
                continue
            var tok := text.substr(i + 1, j - i - 1)
            if tok == "POKEBLOCK":
                for c in TC_POKEBLOCK_CODES:
                    cur.append(int(c))
            i = j + 1
        elif ch == "^" or ch == "|":
            i += 1
        else:
            cur.append(_char_code(ch))
            i += 1
    return lines

func _pdx_code_width(code: int, narrow: bool) -> float:
    var arr := _pdx_narrow_widths if narrow else _font_widths
    var w := 6
    if code >= 0 and code < arr.size():
        w = int(arr[code])
    return float(clampi(w, 1, FONT_CELL))

func _pdx_text_width(text: String, narrow: bool = false) -> float:
    var widest := 0.0
    var lines := _pdx_glyph_lines(text)
    for ln in lines:
        var w := 0.0
        for cv in (ln as Array):
            w += _pdx_code_width(int(cv), narrow)
        if w > widest:
            widest = w
    return widest

func _pdx_draw_codes(codes: Array, pos: Vector2, narrow: bool, col: Color) -> void:
    var tex := _pdx_narrow_tex if narrow else _font_tex
    if tex == null:
        return
    var arr := _pdx_narrow_widths if narrow else _font_widths
    var x := pos.x
    for cv in codes:
        var code := int(cv)
        var cw := _pdx_code_width(code, narrow)
        if code >= 0 and code < 512:
            var src := Rect2(float(code % 16) * FONT_CELL, float(code / 16) * FONT_CELL, cw, float(FONT_GLYPH_H))
            draw_texture_rect_region(tex, Rect2(x, pos.y, cw, float(FONT_GLYPH_H)), src, col, false)
        x += cw

func _pdx_draw_text(pos: Vector2, text: String, narrow: bool = false, shadow: Color = PDX_SHADOW, fg: Color = PDX_BLACK) -> void:
    if text == "":
        return
    var lines := _pdx_glyph_lines(text)
    var yoff := 0
    for ln in lines:
        var codes := ln as Array
        if not codes.is_empty():
            if shadow.a > 0.0:
                _pdx_draw_codes(codes, pos + Vector2(1.0, yoff + 1.0), narrow, shadow)
            _pdx_draw_codes(codes, pos + Vector2(0.0, yoff), narrow, fg)
        yoff += 16

func _pdx_draw_text_centered(y: float, text: String, narrow: bool = false, shadow: Color = PDX_SHADOW, center_w: float = 240.0) -> void:
    var w := _pdx_text_width(text, narrow)
    _pdx_draw_text(Vector2(int((center_w - w) / 2.0), y), text, narrow, shadow)

func _pdx_draw_text_right(right_x: float, y: float, text: String, narrow: bool = false, shadow: Color = PDX_SHADOW) -> void:
    var w := _pdx_text_width(text, narrow)
    _pdx_draw_text(Vector2(right_x - w, y), text, narrow, shadow)

func _pdx_sine_idx(idx: int) -> int:
    var i := posmod(idx, 256)
    return int(sin(float(i) * PI / 128.0) * 256.0)

func _pdx_draw_digit(pos: Vector2, digit: int, nat: bool = false) -> void:
    var base := "digit_nat_%d" if nat else "digit_%d"
    _pdx_blit(PDX_DIR + (base % clampi(digit, 0, 9)) + ".png", pos)

func _pdx_draw_three_digits(x0: float, y: float, value: int, nat: bool = false) -> void:
    var v := clampi(value, 0, 999)
    var h := v / 100
    var t := (v % 100) / 10
    var o := v % 10
    if h != 0:
        _pdx_draw_digit(Vector2(x0, y), h, nat)
        _pdx_draw_digit(Vector2(x0 + 8, y), t, nat)
    elif t != 0:
        _pdx_draw_digit(Vector2(x0 + 8, y), t, nat)
    _pdx_draw_digit(Vector2(x0 + 16, y), o, nat)

func _pdx_tick() -> void:
    _pdx_arrow_phase = (_pdx_arrow_phase + 8) & 0xFF
    _pdx_data2 = (_pdx_data2 + 8) & 0xFF
    if _pdx_page == PDX_PAGE_MAIN or _pdx_page == PDX_PAGE_SEARCH_RESULTS:
        _pdx_tick_list()
    elif _pdx_page == PDX_PAGE_INFO:
        _pdx_tick_cry_audio()
    elif _pdx_page == PDX_PAGE_AREA:
        _pdx_tick_area()
    elif _pdx_page == PDX_PAGE_CRY:
        _pdx_tick_cry_audio()
        _pdx_tick_cry_needle()
    elif _pdx_page == PDX_PAGE_SEARCH:
        _pdx_tick_search()

func _pdx_tick_list() -> void:
    var target_y := 96 if _pdx_page == PDX_PAGE_SEARCH_RESULTS else 80
    if _pdx_menu_open:
        if _pdx_menu_y < target_y:
            _pdx_menu_y += 8
        _pdx_cursor_phase = (_pdx_cursor_phase + 8) & 0xFF
    elif _pdx_menu_y > 0:
        _pdx_menu_y = maxi(0, _pdx_menu_y - 8)
    if _pdx_scroll_dir != 0:
        if _pdx_scroll_timer > 0:
            _pdx_update_scroll_step()
        else:
            _pdx_scroll_dir = 0
            _pdx_scroll_step = 0
            _pdx_sprites = _pdx_make_sprites(_pdx_selected)

func _draw_pokedex() -> void:
    match _pdx_page:
        PDX_PAGE_MAIN, PDX_PAGE_SEARCH_RESULTS:
            _draw_pdx_list()
        PDX_PAGE_INFO:
            _draw_pdx_info()
        PDX_PAGE_AREA:
            _draw_pdx_area()
        PDX_PAGE_CRY:
            _draw_pdx_cry()
        PDX_PAGE_SIZE:
            _draw_pdx_size()
        PDX_PAGE_SEARCH:
            _draw_pdx_search()

func _pdx_draw_tex_clipped(tex: Texture2D, dst: Rect2, clip: Rect2) -> void:
    if tex == null or dst.size.x <= 0.0 or dst.size.y <= 0.0:
        return
    var r := dst.intersection(clip)
    if r.size.x <= 0.0 or r.size.y <= 0.0:
        return
    var tw := float(tex.get_width())
    var th := float(tex.get_height())
    var sx := (r.position.x - dst.position.x) / dst.size.x * tw
    var sy := (r.position.y - dst.position.y) / dst.size.y * th
    var sw := r.size.x / dst.size.x * tw
    var sh := r.size.y / dst.size.y * th
    draw_texture_rect_region(tex, r, Rect2(sx, sy, sw, sh))

func _draw_pdx_list() -> void:
    var bg := _pdx_bg_file("bg_list")
    _pdx_blit(bg, Vector2.ZERO)
    # 列表行（11 行滚动窗；滚动时按方向平移）
    var yoff := 0
    if _pdx_scroll_dir == 1:
        yoff = _pdx_scroll_step - 16
    elif _pdx_scroll_dir == 2:
        yoff = 16 - _pdx_scroll_step
    # 原版 BG2VOFS 初始偏移 initialVOffset=8：选中行（k=5）落在 y=72 的白色高亮条内（72..87）
    var base_idx := _pdx_selected - 5
    for k in range(11):
        var idx := base_idx + k
        var y := k * 16 + yoff - 8
        if y <= -16 or y >= 160:
            continue
        if idx < 0 or idx >= _pdx_count:
            continue
        var e: Dictionary = _pdx_list[idx]
        if int(e.get("dex_num", 0xFFFF)) == 0xFFFF:
            continue
        var nat := int(e.get("dex_num", 0))
        var key := str(_pdx_nat_to_key.get(nat, ""))
        var dnum := nat
        if _pdx_mode == 0:
            dnum = _pdx_hoenn_dex_of_nat(nat)
        var num_text := "No.%03d" % clampi(dnum, 0, 999)
        _pdx_draw_text(Vector2(144, y + 1), num_text, true, PDX_SHADOW)
        if bool(e.get("seen", false)):
            if bool(e.get("owned", false)):
                _pdx_blit(PDX_DIR + "caught_ball.png", Vector2(136, y))
            var nm := _pdx_species_display_name(key)
            _pdx_draw_text(Vector2(176, y + 1), nm, true, PDX_SHADOW)
        else:
            _pdx_draw_text(Vector2(176, y + 1), "----------", true, PDX_SHADOW)
    # 三只精灵（含滚动时的额外精灵）：
    # 原版 OAM 仿射矩阵为「逆缩放」，显示缩放 = gSineTable[data5 + 64] / 256
    # （选中居中 1.0，前后邻居 0.707 并在滚动时由 0 放大入场），而非放大邻居；
    # OAM 索引小者在前（上方精灵优先），且 priority=3 被 BG 面板遮挡，只露出白窗 x64..127 / y24..135 区域。
    var mon_clip := Rect2(64.0, 24.0, 64.0, 112.0)
    for si in range(_pdx_sprites.size() - 1, -1, -1):
        var s := _pdx_sprites[si] as Dictionary
        var idx := int(s.get("idx", -1))
        var d5 := int(s.get("data5", 0))
        if d5 <= -64 or d5 >= 64:
            continue
        if idx < 0 or idx >= _pdx_count:
            continue
        var e: Dictionary = _pdx_list[idx]
        if int(e.get("dex_num", 0xFFFF)) == 0xFFFF or not bool(e.get("seen", false)):
            continue
        var key := str(_pdx_nat_to_key.get(int(e.get("dex_num", 0)), ""))
        var tex := _pdx_mon_tex(key)
        if tex == null:
            continue
        var y2 := int(float(_pdx_sine_idx(d5)) * 76.0 / 256.0)
        var scale_y := clampf(float(_pdx_sine_idx(d5 + 64)) / 256.0, 0.0, 1.0)
        var h := 64.0 * scale_y
        if h <= 0.0:
            continue
        var cx := 96.0
        var cy := 80.0 + float(y2)
        _pdx_draw_tex_clipped(tex, Rect2(cx - 32.0, cy - h * 0.5, 64.0, h), mon_clip)
    # 旋转球（两只，轨道偏移 + 旋转）
    var ball_tex := _pdx_tex_file(PDX_DIR + "ball.png")
    if ball_tex != null:
        for d1 in [0, 128]:
            var val := _pdx_ball_rot + int(d1)
            var ang := -float(val) * TAU / 256.0
            var val2 := _pdx_ball_rot + int(d1) + 64
            var rx := int(float(_pdx_sine_idx(val2)) * 40.0 / 256.0)
            var ry := int(float(_pdx_sine_idx(val2 + 64)) * 40.0 / 256.0)
            var center := Vector2(float(rx), 80.0 + float(ry))
            draw_set_transform(center, ang, Vector2.ONE)
            draw_texture(ball_tex, Vector2(-16, -16))
            draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 开始/菜单/选择/搜索按钮
    _pdx_blit(PDX_DIR + "btn_start.png", Vector2(0, 112))
    _pdx_blit(PDX_DIR + "btn_menu.png", Vector2(32, 112))
    _pdx_blit(PDX_DIR + "btn_select.png", Vector2(0, 136))
    _pdx_blit(PDX_DIR + "btn_search.png", Vector2(32, 136))
    # 统计区
    if not _pdx_national_enabled():
        _pdx_blit(PDX_DIR + "label_seen.png", Vector2(0, 24))
        _pdx_blit(PDX_DIR + "label_own.png", Vector2(0, 56))
        _pdx_draw_three_digits(20, 40, _pdx_seen_count, false)
        _pdx_draw_three_digits(20, 72, _pdx_own_count, false)
    else:
        var counts := _pdx_counts_pair()
        _pdx_blit(PDX_DIR + "label_seen.png", Vector2(0, 24))
        _pdx_blit(PDX_DIR + "label_own.png", Vector2(0, 60))
        _pdx_blit(PDX_DIR + "label_hoenn.png", Vector2(1, 37))
        _pdx_blit(PDX_DIR + "label_national.png", Vector2(1, 47))
        _pdx_blit(PDX_DIR + "label_hoenn.png", Vector2(1, 73))
        _pdx_blit(PDX_DIR + "label_national.png", Vector2(1, 83))
        _pdx_draw_three_digits(36, 37, int(counts["hoenn_seen"]), true)
        _pdx_draw_three_digits(36, 47, int(counts["nat_seen"]), true)
        _pdx_draw_three_digits(36, 73, int(counts["hoenn_own"]), true)
        _pdx_draw_three_digits(36, 83, int(counts["nat_own"]), true)
    # 滚动箭头（上下各一枚，正弦浮动）
    var arrow_tex := _pdx_tex_file(PDX_DIR + "arrow.png")
    if arrow_tex != null:
        var hide_arrows := _pdx_menu_open or _pdx_menu_y != 0
        if not hide_arrows:
            var hide_up := _pdx_selected == 0
            var hide_down := _pdx_selected >= _pdx_count - 1
            if not hide_up:
                var y2 := int(float(_pdx_sine_idx(_pdx_arrow_phase - 128)) / 64.0)
                draw_texture(arrow_tex, Vector2(176, 0 + y2))
            if not hide_down:
                var y2d := int(float(_pdx_sine_idx(_pdx_arrow_phase)) / 64.0)
                draw_set_transform(Vector2(184, 156 + y2d), 0.0, Vector2(1, -1))
                draw_texture(arrow_tex, Vector2(-8, -4))
                draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 滚动条
    var sb_tex := _pdx_tex_file(PDX_DIR + "scrollbar.png")
    if sb_tex != null:
        var y2s := 0
        if _pdx_count > 1:
            y2s = int(float(_pdx_selected * 120) / float(_pdx_count - 1))
        draw_texture(sb_tex, Vector2(226, 16 + y2s))
    # 开始菜单面板（BG0VOFS 滑入）
    var target_y := 96 if _pdx_page == PDX_PAGE_SEARCH_RESULTS else 80
    if _pdx_menu_y > 0 or _pdx_menu_open:
        var menu_file := ""
        if _pdx_page == PDX_PAGE_SEARCH_RESULTS:
            menu_file = PDX_DIR + "start_menu_search.png"
        elif _pdx_national_enabled():
            menu_file = PDX_DIR + "start_menu_main_national.png"
        else:
            menu_file = PDX_DIR + "start_menu_main.png"
        var m_tex := _pdx_tex_file(menu_file)
        if m_tex != null:
            draw_texture(m_tex, Vector2(0, 160 - _pdx_menu_y))
        if _pdx_menu_open and _pdx_menu_y == target_y:
            var cur_tex := _pdx_tex_file(PDX_DIR + "cursor.png")
            if cur_tex != null:
                var base_y := 72 if _pdx_page == PDX_PAGE_SEARCH_RESULTS else 88
                var x2c := int(float(_pdx_sine_idx(_pdx_cursor_phase)) / 64.0)
                draw_texture(cur_tex, Vector2(132 + x2c, base_y + _pdx_menu_cursor * 16))

func _draw_pdx_info() -> void:
    _pdx_blit(_pdx_bg_file("bg_info"), Vector2.ZERO)
    # 顶部标签条（AREA / CRY / SIZE / CANCEL，按 selectedScreen 高亮）——新条目页无标签条
    if not _pdx_new_entry:
        _pdx_blit(_pdx_tab_file("tabs_info_%d" % clampi(_pdx_selected_screen, 0, 3)), Vector2.ZERO)
    var e := _pdx_selected_entry()
    if e.is_empty() or int(e.get("dex_num", 0xFFFF)) == 0xFFFF:
        return
    var nat := int(e.get("dex_num", 0))
    var key := str(_pdx_nat_to_key.get(nat, ""))
    var owned := bool(e.get("owned", false))
    var rec := _pdx_get_species_rec(nat)
    if _pdx_new_entry:
        _pdx_draw_text_centered(0, "POKéDEX registration completed.", false, PDX_SHADOW)
    # 编号（3 位前导零；全国图鉴未开启时显示丰缘编号）
    var num_val := nat
    if not _pdx_national_enabled():
        num_val = _pdx_hoenn_dex_of_nat(nat)
    _pdx_draw_text(Vector2(96, 25), "No.%03d" % clampi(num_val, 0, 999), false, PDX_SHADOW)
    # 名称 / 分类
    var nm := _pdx_species_display_name(key) if key != "" else "----------"
    _pdx_draw_text(Vector2(132, 25), nm, false, PDX_SHADOW)
    var category := "????? POKéMON"
    if owned:
        category = str(rec.get("category", "")) + " POKéMON"
    _pdx_draw_text(Vector2(100, 41), category, false, PDX_SHADOW)
    # HT / WT
    _pdx_draw_text(Vector2(96, 57), "HT", false, PDX_SHADOW)
    _pdx_draw_text(Vector2(96, 73), "WT", false, PDX_SHADOW)
    if owned:
        var h_dm := int(rec.get("height_dm", 0))
        var inches := int(h_dm * 10000 / 254)
        if inches % 10 >= 5:
            inches += 10
        var feet := int(inches / 120)
        var inch_rem := int((inches - feet * 120) / 10)
        var h_text := "%d’%02d”" % [feet, inch_rem]
        var hx := 147.0 if feet / 10 == 0 else 141.0
        _pdx_draw_text(Vector2(hx, 57), h_text, false, PDX_SHADOW)
        var w_hg := int(rec.get("weight_hg", 0))
        var lbs := int(w_hg * 100000 / 4536)
        if lbs % 10 >= 5:
            lbs += 10
        var d5 := lbs / 100000
        var d4 := (lbs / 10000) % 10
        var d3 := (lbs / 1000) % 10
        lbs = lbs % 1000
        var tens := lbs / 100
        var frac := (lbs % 100) / 10
        var w_out := ""
        var started := false
        for dg in [d5, d4, d3]:
            if int(dg) == 0 and not started:
                w_out += " "
            else:
                started = true
                w_out += str(int(dg))
        w_out += str(tens) + "." + str(frac) + " lbs."
        _pdx_draw_text(Vector2(129, 73), w_out, false, PDX_SHADOW)
    else:
        _pdx_draw_text(Vector2(129 + 12, 57), "??'??”", false, PDX_SHADOW)
        _pdx_draw_text(Vector2(129, 73), "????.? lbs.", false, PDX_SHADOW)
    # 描述（已拥有显示图鉴描述，居中 y=95）
    if owned:
        var desc := str(rec.get("description", ""))
        if desc != "":
            var wmax := _pdx_text_width(desc, false)
            _pdx_draw_text(Vector2(int((240.0 - wmax) / 2.0), 95), desc, false, PDX_SHADOW)
    # 脚印（16x16 @ (200,64)）
    if key != "":
        var fp := int(rec.get("footprint", -1))
        var fp_tex := _pdx_tex_file(PDX_DIR + "footprints.png")
        if fp >= 0 and fp_tex != null:
            var col := fp % 32
            var row := fp / 32
            draw_texture_rect_region(fp_tex, Rect2(200, 64, 16, 16), Rect2(col * 16, row * 16, 16, 16))
    # 宝可梦 64x64 @ (16,24)
    var mon_tex := _pdx_mon_tex(key)
    if mon_tex != null:
        draw_texture(mon_tex, Vector2(16, 24))

func _draw_pdx_area() -> void:
    _pdx_blit(PDX_DIR + "bg_region.png", Vector2.ZERO)
    _pdx_blit(_pdx_tab_file("tabs_area"), Vector2.ZERO)
    var glow_tex := _pdx_tex_file(PDX_DIR + "area_glow.png")
    if glow_tex != null and not _pdx_area_showing_markers and not _pdx_area_unknown:
        var alpha := 0.0
        if _pdx_area_num_overworld > 0:
            var x := _pdx_sine_idx(_pdx_area_bld_lo) >> 4
            alpha = clampf(float(x) / 16.0, 0.0, 1.0)
        if alpha > 0.01:
            for ty in range(20):
                for tx in range(30):
                    var tid := int(_pdx_area_glow[ty * 32 + tx]) if ty * 32 + tx < _pdx_area_glow.size() else 0
                    if tid <= 0:
                        continue
                    var src := Rect2(float((tid % 4) * 8), float((tid / 4) * 8), 8, 8)
                    draw_texture_rect_region(glow_tex, Rect2(tx * 8, ty * 8, 8, 8), src, Color(1, 1, 1, alpha))
    if _pdx_area_showing_markers and (_pdx_area_flash_counter % 2) == 0:
        var mk := _pdx_tex_file(PDX_DIR + "area_marker.png")
        if mk != null:
            for p_v in _pdx_area_special:
                var p := p_v as Vector2
                draw_texture(mk, p - Vector2(8, 8))
    if _pdx_area_unknown:
        for i in range(3):
            _pdx_blit(PDX_DIR + ("area_unknown_%d.png" % i), Vector2(144 + i * 32, 124))

func _draw_pdx_cry() -> void:
    _pdx_blit(_pdx_bg_file("bg_cry"), Vector2.ZERO)
    _pdx_blit(_pdx_tab_file("tabs_cry"), Vector2.ZERO)
    _pdx_draw_text(Vector2(82, 33), "CRY OF", false, PDX_SHADOW)
    var e := _pdx_selected_entry()
    var key := ""
    if not e.is_empty() and int(e.get("dex_num", 0xFFFF)) != 0xFFFF:
        key = str(_pdx_nat_to_key.get(int(e.get("dex_num", 0)), ""))
    var nm := "-----"
    if key != "":
        nm = _pdx_species_display_name(key)
    _pdx_draw_text(Vector2(82, 49), nm, false, PDX_SHADOW)
    var mon_tex := _pdx_mon_tex(key)
    if mon_tex != null:
        draw_texture(mon_tex, Vector2(16, 24))
    # 波形窗 (0,96)-(240,152)：原版 DrawWaveformSegment 的 1px 列 + 蓝→白渐变
    if _pdx_cry_playing and not _pdx_cry_pcm.is_empty():
        var wave_pal := [
            Color(148.0 / 255.0, 148.0 / 255.0, 1.0),
            Color(156.0 / 255.0, 156.0 / 255.0, 1.0),
            Color(172.0 / 255.0, 172.0 / 255.0, 1.0),
            Color(189.0 / 255.0, 189.0 / 255.0, 1.0),
            Color(205.0 / 255.0, 205.0 / 255.0, 1.0),
            Color(222.0 / 255.0, 222.0 / 255.0, 1.0),
            Color(238.0 / 255.0, 238.0 / 255.0, 1.0),
            Color(1.0, 1.0, 1.0),
        ]
        var band_idx := [15, 14, 13, 12, 11, 10, 9, 8, 8, 9, 10, 11, 12, 13, 14, 15]
        var rate_f := float(_pdx_cry_rate)
        var step := rate_f / 120.0
        var base_y := 28
        var wy := 96.0
        # 基线（未采样区）
        for col in range(240):
            var idx_b := int(_pdx_cry_pos - float(239 - col) * step)
            if idx_b < 0 or idx_b >= _pdx_cry_pcm.size():
                draw_rect(Rect2(col, wy + base_y, 1, 1), wave_pal[0])
        var prev_y := base_y
        var prev_idx := int(_pdx_cry_pos - 240.0 * step)
        if prev_idx >= 0 and prev_idx < _pdx_cry_pcm.size():
            var au := (int(_pdx_cry_pcm[prev_idx]) * 2) & 0xFF
            prev_y = clampi(int((float(au) + 127.0) * 256.0 / 1152.0), 0, 55)
        for col in range(240):
            var idx := int(_pdx_cry_pos - float(239 - col) * step)
            if idx < 0 or idx >= _pdx_cry_pcm.size():
                prev_y = base_y
                continue
            var amp_u8 := (int(_pdx_cry_pcm[idx]) * 2) & 0xFF
            var yv := clampi(int((float(amp_u8) + 127.0) * 256.0 / 1152.0), 0, 55)
            var y0 := mini(prev_y, yv)
            var y1 := maxi(prev_y, yv)
            for yy in range(y0, y1 + 1):
                var ci := (yy / 3 - 1) & 15
                var pidx := int(band_idx[ci]) - 8
                draw_rect(Rect2(col, wy + yy, 1, 1), wave_pal[clampi(pidx, 0, 7)])
            prev_y = yv
    # VU 指针
    var needle_tex := _pdx_tex_file(PDX_DIR + "cry_needle.png")
    if needle_tex != null:
        var rot_u8 := posmod(int(round(_pdx_cry_needle_rot)), 256)
        var ang_idx := (rot_u8 + 0x7F) & 0xFF
        var x2 := int(float(_pdx_sine_idx(ang_idx)) * 24.0 / 256.0)
        var y2 := int(float(_pdx_sine_idx(ang_idx + 64)) * 24.0 / 256.0)
        var center := Vector2(184.0 + float(x2), 80.0 + float(y2))
        # 原版 +rotation 在 GBA 屏幕上为逆时针（32=左上），Godot 需取负
        var ang := -float(rot_u8) * TAU / 256.0
        draw_set_transform(center, ang, Vector2.ONE)
        draw_texture(needle_tex, Vector2(-32, -32))
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_pdx_size() -> void:
    _pdx_blit(_pdx_bg_file("bg_size"), Vector2.ZERO)
    _pdx_blit(_pdx_tab_file("tabs_size"), Vector2.ZERO)
    var e := _pdx_selected_entry()
    if e.is_empty() or int(e.get("dex_num", 0xFFFF)) == 0xFFFF:
        return
    var nat := int(e.get("dex_num", 0))
    var key := str(_pdx_nat_to_key.get(nat, ""))
    var rec := _pdx_get_species_rec(nat)
    _pdx_draw_text_centered(121, "SIZE COMPARED TO " + player_name, false, PDX_SHADOW)
    # 原版体型公式：像素 = 64 * 256 / scale（取整），缩放值越大体型越小
    var female := player_gender == "FEMALE"
    var trainer_tex := _get_tex(PDX_TRAINER_DIR + ("may.png" if female else "brendan.png"))
    var t_raw := maxi(1, int(rec.get("trainer_scale", 256)))
    var t_off := float(int(rec.get("trainer_offset", 0)))
    if trainer_tex != null:
        var w := float(int(64.0 * 256.0 / float(t_raw)))
        draw_texture_rect(trainer_tex, Rect2(152.0 - w * 0.5, 56.0 + t_off - w * 0.5, w, w), false, Color(0, 0, 0, 1))
    var mon_tex := _pdx_mon_tex(key)
    var m_raw := maxi(1, int(rec.get("pokemon_scale", 256)))
    var m_off := float(int(rec.get("pokemon_offset", 0)))
    if mon_tex != null:
        var w2 := float(int(64.0 * 256.0 / float(m_raw)))
        draw_texture_rect(mon_tex, Rect2(88.0 - w2 * 0.5, 56.0 + m_off - w2 * 0.5, w2, w2), false, Color(0, 0, 0, 1))

func _pdx_draw_highlight(rect: Rect2) -> void:
    draw_rect(rect, Color(1.0, 0.95, 0.3, 0.22))
    draw_rect(rect, Color(1.0, 0.85, 0.1, 0.95), false, 1.0)

func _draw_pdx_search() -> void:
    var nat_bg := _pdx_national_enabled()
    var tb := clampi(_pdx_search_topbar, 0, 2)
    var focus_id := 0
    if _pdx_search_focus != "topbar" and tb != 2:
        focus_id = _pdx_search_item + 1
    var bg_name := "search_bg_%s_tb%d_f%d.png" % ["national" if nat_bg else "hoenn", tb, focus_id]
    _pdx_blit(PDX_DIR + bg_name, Vector2.ZERO)
    # 当前参数值（编辑选项时显示临时编辑值）
    var vals := _pdx_search_vals
    var editing := _pdx_search_focus == "option"
    var edit_key := _pdx_search_val_key(_pdx_search_item) if editing else ""
    var getv := func(k: String) -> int:
        if editing and k == edit_key:
            return _pdx_search_edit
        return int(vals.get(k, 0))
    _pdx_draw_text(Vector2(45, 17), _pdx_search_opt_title(0, getv.call("name")), false, PDX_SHADOW_SEARCH)
    _pdx_draw_text(Vector2(45, 33), _pdx_search_opt_title(1, getv.call("color")), false, PDX_SHADOW_SEARCH)
    _pdx_draw_text(Vector2(45, 49), _pdx_search_opt_title(2, getv.call("type_l")), false, PDX_SHADOW_SEARCH)
    _pdx_draw_text(Vector2(93, 49), _pdx_search_opt_title(3, getv.call("type_r")), false, PDX_SHADOW_SEARCH)
    _pdx_draw_text(Vector2(45, 65), _pdx_search_opt_title(4, getv.call("order")), false, PDX_SHADOW_SEARCH)
    if nat_bg:
        _pdx_draw_text(Vector2(45, 81), _pdx_search_opt_title(5, getv.call("mode")), false, PDX_SHADOW_SEARCH)
    # 参数选择浮层（原版 14×14 tile 窗口，右缘超出屏幕 8px）
    if editing:
        _pdx_blit(PDX_DIR + "search_option_bg.png", Vector2(136, 0))
        var item := _pdx_search_item
        var vk := _pdx_search_val_key(item)
        var max_opt := _pdx_search_max_opt(item)
        var sel := clampi(_pdx_search_edit, 0, max_opt)
        var top := clampi(int(_pdx_search_scroll.get(vk, 0)), 0, maxi(0, max_opt - 5))
        for r in range(6):
            var idx := top + r
            if idx > max_opt:
                break
            _pdx_draw_text(Vector2(152, r * 16 + 9), _pdx_search_opt_title(item, idx), false, PDX_SHADOW_SEARCH)
        _pdx_draw_text(Vector2(144, (sel - top) * 16 + 9), "▶", false, PDX_SHADOW_SEARCH)
        if max_opt > 5:
            var arrow_tex := _pdx_tex_file(PDX_DIR + "arrow.png")
            if arrow_tex != null:
                if top > 0:
                    draw_texture(arrow_tex, Vector2(176, 0))
                if top < max_opt - 5:
                    draw_set_transform(Vector2(184, 108), 0.0, Vector2(1, -1))
                    draw_texture(arrow_tex, Vector2(-8, -4))
                    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 底部说明框文本
    var desc := ""
    if _pdx_search_msg != "":
        desc = _pdx_search_msg
    elif _pdx_search_focus == "topbar":
        desc = _pdx_search_topbar_desc(tb)
    elif _pdx_search_focus == "menu":
        desc = _pdx_search_item_desc(_pdx_search_item)
    else:
        var vk2 := _pdx_search_val_key(_pdx_search_item)
        desc = _pdx_search_opt_desc(_pdx_search_item, int(getv.call(vk2)))
    if desc != "":
        _pdx_draw_text(Vector2(8, 121), desc, false, PDX_SHADOW_SEARCH)


# ---------------------------------------------------------------------------
# 查询接口（测试 / 调试）
# ---------------------------------------------------------------------------

func get_current_map_name() -> String:
    return _cur_name

func get_player_tile() -> Vector2i:
    return _ptile

func get_player_facing() -> int:
    return _pdir

func get_player_elevation() -> int:
    return _elevation

func is_moving() -> bool:
    return _pmoving

func is_fading() -> bool:
    return _fade_mode != "none"

func is_script_active() -> bool:
    return _script_active

func get_warp_count() -> int:
    return _warp_count

func get_neighbor_names() -> Dictionary:
    var out := {}
    for d in _neighbors.keys():
        out[int(d)] = str((_neighbors[d] as Dictionary)["name"])
    return out

func get_neighbor_origin(dir: int) -> Vector2i:
    if _neighbors.has(dir):
        return (_neighbors[dir] as Dictionary)["origin"]
    return Vector2i.ZERO

func get_cell_info(x: int, y: int) -> Dictionary:
    var c := _cell_at(x, y)
    return {
        "found": bool(c.get("found", false)), "border": bool(c.get("border", false)),
        "mt": int(c.get("mt", 0)), "collision": int(c.get("collision", 0)),
        "elevation": int(c.get("elevation", 0)), "behavior": int(c.get("behavior", 0)),
        "behavior_name": _behavior_name(int(c.get("behavior", 0))), "layer": int(c.get("layer", 0)),
    }

func set_held_dir(d: int) -> void:
    _held_dir = d

func set_running(b: bool) -> void:
    _running_held = b

func get_active_npcs() -> Array:
    var out: Array = []
    for npc in _npcs:
        if bool((npc as Dictionary).get("visible", true)):
            out.append(npc)
    return out

func get_npc_count() -> int:
    return _npcs.size()

func get_wild_spawns() -> Array:
    return _wild_entities

func get_wild_count() -> int:
    return _wild_entities.size()

func get_wild_stats() -> Dictionary:
    return _wild_doc.get("stats", {}) as Dictionary

func get_wild_encounter() -> Dictionary:
    return _last_wild_encounter.duplicate()

func get_wild_icon_path(species: String) -> String:
    return OVERWORLD_ASSET_DIR + "pokemon/" + species.to_lower() + ".png"

## 原版 wild_encounters 表（land_mons / water_mons / rock_smash_mons / fishing_mons）
func get_wild_table(map_name: String = "") -> Dictionary:
    if _wild_tables.is_empty():
        var we = _read_json("res://data/wild_encounters.json")
        if we is Dictionary:
            _wild_tables = we.get("maps", {})
    var nm := map_name if map_name != "" else _cur_name
    var data := _get_map(nm)
    var mid := str(data.get("id", ""))
    if mid == "":
        mid = "MAP_" + nm.to_upper()
    if _wild_tables.has(mid):
        return _wild_tables[mid] as Dictionary
    return {}

func trigger_wild_encounter(index: int = 0) -> bool:
    if index < 0 or index >= _wild_entities.size():
        return false
    return _begin_wild_encounter(_wild_entities[index] as Dictionary)

func get_flags() -> Dictionary:
    return _flags

func get_vars() -> Dictionary:
    return _vars

func set_flag(flag: String, value: bool = true) -> void:
    if value:
        _flags[flag] = true
        if _vm != null:
            _vm.flags[flag] = true
    else:
        _flags.erase(flag)
        if _vm != null:
            _vm.flags.erase(flag)
    _refresh_npc_visibility()

func set_var(var_name: String, value: int) -> void:
    var v := value & 0xFFFF
    _vars[var_name] = v
    if _vm != null:
        _vm.vars[var_name] = v

## 门开合动画开关（测试可关闭以走旧版直接淡出）
func set_door_animation_enabled(on: bool) -> void:
    door_animation_enabled = on

func get_door_animation_enabled() -> bool:
    return door_animation_enabled

func get_door_anim_state() -> Dictionary:
    return _door_anim.duplicate(true)

func get_door_style_count() -> int:
    return int((_doors.get("styles", {}) as Dictionary).size())

func get_door_style_for_tile(tile: Vector2i) -> String:
    return _door_style_for_tile(tile)

## 场地玩法状态查询（测试 / 调试）
func get_field_state() -> Dictionary:
    return {
        "surfing": surfing,
        "surf_species": _surf_species() if surfing else "",
        "bike": player_bike,
        "fishing": is_fishing(),
        "fishing_phase": str(_fishing.get("phase", "")),
        "fishing_rod": fishing_rod,
        "fishing_result": (_fishing.get("result", {}) as Dictionary).duplicate(true),
        "jumping": not _jump.is_empty() and bool(_jump.get("active", false)),
        "jump": _jump.duplicate(true),
        "forced_dir": _forced_dir,
        "forced_slide": _forced_slide,
        "rock_smashing": is_rock_smashing(),
        "rock_smash": _rock_smash.duplicate(true),
        "has_rock_smash": player_has_rock_smash,
        "door_animating": not _door_anim.is_empty() and bool(_door_anim.get("active", false)),
        "door_anim": _door_anim.duplicate(true),
        "player_gfx": _player_gfx_id(),
    }

## 直接把玩家放到指定格（测试用），会同步高度与清除移动状态
func force_player_tile(tile: Vector2i) -> void:
    _ptile = tile
    _pmoving = false
    _pprog = 0
    _jump.clear()
    var cell := _cell_at(tile.x, tile.y)
    var e := int(cell.get("elevation", 3))
    if e != 15:
        _elevation = e
    queue_redraw()

func get_assets_list() -> Array:
    var out: Array = []
    for key in _attrs.get("atlases", {}).keys():
        out.append(OVERWORLD_ASSET_DIR + "atlases/" + str(key) + "_b.png")
        out.append(OVERWORLD_ASSET_DIR + "atlases/" + str(key) + "_t.png")
    return out


# ---------------------------------------------------------------------------
# 领航员（POKéNAV）
# ---------------------------------------------------------------------------

## 打开领航员（与训练家卡/图鉴/对话/淡出互斥）
func open_pokenav() -> bool:
    if _pv_ui == null:
        return false
    if _pv_ui.is_open():
        return false
    if _tc_open or _pdx_open:
        return false
    if _dialog_open or _script_active or _fade_mode == "out":
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return false
    _held_dir = 0
    var ok: bool = _pv_ui.open()
    queue_redraw()
    return ok

func _open_pokenav() -> bool:
    return open_pokenav()

func close_pokenav() -> bool:
    if _pv_ui == null or not _pv_ui.is_open():
        return false
    _pv_ui.close()
    queue_redraw()
    return true

func is_pokenav_open() -> bool:
    return _pv_ui != null and _pv_ui.is_open()

func set_pokenav_state(d: Dictionary) -> void:
    if _pv_ui == null:
        return
    _pv_ui.set_state(d)
    queue_redraw()

func get_pokenav_state() -> Dictionary:
    if _pv_ui == null:
        return {}
    return _pv_ui.get_state()

func pokenav_handle_key(keycode: int) -> void:
    if _pv_ui != null and _pv_ui.is_open():
        _pv_ui.handle_key(keycode)
        queue_redraw()


# ---------------------------------------------------------------------------
# 美化界面（华丽大赛 / Easy Chat / Union Room）：统一互斥检查与打开/关闭/状态接口
# 按键：K = 华丽大赛、E = Easy Chat、U = Union Room
# ---------------------------------------------------------------------------
func _overlay_ui_available() -> bool:
    if _tc_open or _pdx_open:
        return false
    if _pv_ui != null and _pv_ui.is_open():
        return false
    if _contest_ui != null and _contest_ui.is_open():
        return false
    if _echat_ui != null and _echat_ui.is_open():
        return false
    if _uroom_ui != null and _uroom_ui.is_open():
        return false
    if _dialog_open or _script_active or _fade_mode == "out":
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return false
    return true

func open_contest_ui() -> bool:
    if _contest_ui == null or _contest_ui.is_open():
        return false
    if not _overlay_ui_available():
        return false
    _held_dir = 0
    var ok: bool = _contest_ui.open()
    queue_redraw()
    return ok

func _open_contest_ui() -> bool:
    return open_contest_ui()

func close_contest_ui() -> bool:
    if _contest_ui == null or not _contest_ui.is_open():
        return false
    _contest_ui.close()
    queue_redraw()
    return true

func is_contest_ui_open() -> bool:
    return _contest_ui != null and _contest_ui.is_open()

func set_contest_ui_state(d: Dictionary) -> void:
    if _contest_ui == null:
        return
    _contest_ui.set_state(d)
    queue_redraw()

func get_contest_ui_state() -> Dictionary:
    if _contest_ui == null:
        return {}
    return _contest_ui.get_state()

func contest_ui_handle_key(keycode: int) -> void:
    if _contest_ui != null and _contest_ui.is_open():
        _contest_ui.handle_key(keycode)
        queue_redraw()

func open_easy_chat() -> bool:
    if _echat_ui == null or _echat_ui.is_open():
        return false
    if not _overlay_ui_available():
        return false
    _held_dir = 0
    var ok: bool = _echat_ui.open()
    queue_redraw()
    return ok

func _open_easy_chat() -> bool:
    return open_easy_chat()

func close_easy_chat() -> bool:
    if _echat_ui == null or not _echat_ui.is_open():
        return false
    _echat_ui.close()
    queue_redraw()
    return true

func is_easy_chat_open() -> bool:
    return _echat_ui != null and _echat_ui.is_open()

func set_easy_chat_state(d: Dictionary) -> void:
    if _echat_ui == null:
        return
    _echat_ui.set_state(d)
    queue_redraw()

func get_easy_chat_state() -> Dictionary:
    if _echat_ui == null:
        return {}
    return _echat_ui.get_state()

func easy_chat_handle_key(keycode: int) -> void:
    if _echat_ui != null and _echat_ui.is_open():
        _echat_ui.handle_key(keycode)
        queue_redraw()

func open_union_room() -> bool:
    if _uroom_ui == null or _uroom_ui.is_open():
        return false
    if not _overlay_ui_available():
        return false
    _held_dir = 0
    var ok: bool = _uroom_ui.open()
    queue_redraw()
    return ok

func _open_union_room() -> bool:
    return open_union_room()

func close_union_room() -> bool:
    if _uroom_ui == null or not _uroom_ui.is_open():
        return false
    _uroom_ui.close()
    queue_redraw()
    return true

func is_union_room_open() -> bool:
    return _uroom_ui != null and _uroom_ui.is_open()

func set_union_room_state(d: Dictionary) -> void:
    if _uroom_ui == null:
        return
    _uroom_ui.set_state(d)
    queue_redraw()

func get_union_room_state() -> Dictionary:
    if _uroom_ui == null:
        return {}
    return _uroom_ui.get_state()

func union_room_handle_key(keycode: int) -> void:
    if _uroom_ui != null and _uroom_ui.is_open():
        _uroom_ui.handle_key(keycode)
        queue_redraw()


# ===========================================================================
# 绿宝石系统层接入（PC / 箱子 / 时钟 / 树果 / 孵蛋 / 方块 / 选美 / 闪光 /
# 交换 / 混合存档 / Safari Zone / 船班与小岛 / 密语 / 开拓区 / 帐篷 / 解密小屋 / 存档）
# ===========================================================================

func _init_game_systems() -> void:
    var bd = _read_json("res://data/berries.json")
    if bd is Dictionary and bd.get("berries", null) is Dictionary:
        _gs_berries = bd["berries"]
    var pd = _read_json("res://data/pokemon.json")
    if pd is Dictionary and pd.get("species", null) is Dictionary:
        _gs_pokemon = pd["species"]
    var cd = _read_json("res://data/contest.json")
    if cd is Dictionary and cd.get("moves", null) is Dictionary:
        _gs_contest = cd["moves"]
    var md = _read_json("res://data/moves.json")
    if md is Dictionary and md.get("moves", null) is Dictionary:
        _gs_moves = md["moves"]
    var ed = _read_json("res://data/ecard_trainers.json")
    if ed is Dictionary and ed.get("cards", null) is Array:
        _ecard_cards = ed["cards"]
    _gs_rng.seed = 20241219
    if Engine.has_meta("overworld_gs") and Engine.get_meta("overworld_gs") is Dictionary and not (Engine.get_meta("overworld_gs") as Dictionary).is_empty():
        _gs = GameSystemsScript.normalize_state(Engine.get_meta("overworld_gs"))
    else:
        _gs = GameSystemsScript.default_state()
    _pdx_bind_gs_maps()
    _vm.player_trainer_id = player_trainer_id


func _bind_gs_hooks() -> void:
    if _vm == null:
        return
    _vm.set_special_handler("GetTime", Callable(self, "_vm_special_get_time"))
    _vm.set_command_handler("initclock", Callable(self, "_vm_cmd_initclock"))
    _vm.set_special_handler("GetDaycareState", Callable(self, "_vm_special_daycare_state"))
    _vm.set_special_handler("GetDaycareMonNicknames", Callable(self, "_vm_special_daycare_nicknames"))
    _vm.set_special_handler("ShowDaycareLevelMenu", Callable(self, "_vm_special_daycare_menu"))
    _vm.set_special_handler("GetDaycareCostAndPrepareString", Callable(self, "_vm_special_daycare_cost"))
    _vm.set_special_handler("StoreSelectedPokemonInDaycare", Callable(self, "_vm_special_daycare_store"))
    _vm.set_special_handler("ChooseSendDaycareMon", Callable(self, "_vm_special_daycare_choose"))
    _vm.set_special_handler("GiveEggFromDaycare", Callable(self, "_vm_special_give_egg"))
    _vm.set_special_handler("RejectEggFromDayCare", Callable(self, "_vm_special_reject_egg"))
    _vm.set_special_handler("ObjectEventInteractionGetBerryTreeData", Callable(self, "_vm_special_berry_tree_data"))
    _vm.set_special_handler("ObjectEventInteractionGetBerryName", Callable(self, "_vm_special_berry_name"))
    _vm.set_special_handler("ObjectEventInteractionGetBerryCountString", Callable(self, "_vm_special_berry_count_string"))
    _vm.set_special_handler("ObjectEventInteractionPlantBerryTree", Callable(self, "_vm_special_berry_plant"))
    _vm.set_special_handler("ObjectEventInteractionWaterBerryTree", Callable(self, "_vm_special_berry_water"))
    _vm.set_special_handler("ObjectEventInteractionPickBerryTree", Callable(self, "_vm_special_berry_pick"))
    _vm.set_special_handler("ObjectEventInteractionRemoveBerryTree", Callable(self, "_vm_special_berry_remove"))
    _vm.set_special_handler("ShowPokemonStorageSystemPC", Callable(self, "_vm_special_pc"))
    _vm.set_special_handler("PlayerPC", Callable(self, "_vm_special_pc"))
    _vm.set_special_handler("BedroomPC", Callable(self, "_vm_special_pc"))
    _vm.set_special_handler("EnterSafariMode", Callable(self, "_vm_special_enter_safari"))
    _vm.set_special_handler("ExitSafariMode", Callable(self, "_vm_special_exit_safari"))
    _vm.set_special_handler("SetSSTidalFlag", Callable(self, "_vm_special_set_sstidal"))
    _vm.set_special_handler("ResetSSTidalFlag", Callable(self, "_vm_special_reset_sstidal"))
    _vm.set_special_handler("ScriptMenu_CreateLilycoveSSTidalMultichoice", Callable(self, "_vm_special_ferry_menu"))
    _vm.set_special_handler("GetLilycoveSSTidalSelection", Callable(self, "_vm_special_ferry_selection"))
    _vm.set_special_handler("CableCarWarp", Callable(self, "_vm_special_cablecar_warp"))
    _vm.set_special_handler("CableCar", Callable(self, "_vm_special_cablecar"))
    _vm.set_special_handler("StartWallClock", Callable(self, "_vm_special_start_wall_clock"))
    _vm.set_special_handler("Special_ViewWallClock", Callable(self, "_vm_special_view_wall_clock"))
    _vm.set_special_handler("ViewWallClock", Callable(self, "_vm_special_view_wall_clock"))
    _vm.set_command_handler("setrespawn", Callable(self, "_vm_cmd_setrespawn"))
    _vm.set_special_handler("DoInGameTradeScene", Callable(self, "_vm_special_ingame_trade_scene"))
    _vm.set_special_handler("GetTradeSpecies", Callable(self, "_vm_special_trade_species"))
    _vm.set_special_handler("GetInGameTradeSpeciesInfo", Callable(self, "_vm_special_trade_species_info"))
    _vm.set_special_handler("CreateInGameTradePokemon", Callable(self, "_vm_special_create_trade_mon"))
    _vm.set_special_handler("TryEnterContestMon", Callable(self, "_vm_special_try_enter_contest"))
    _vm.set_special_handler("IsSelectedMonEgg", Callable(self, "_vm_special_selected_egg"))
    _vm.set_special_handler("SetMysteryEventStatus", Callable(self, "_vm_special_mystery_status"))
    _vm.set_special_handler("SaveMuseumContestPainting", Callable(self, "_vm_special_save_painting"))
    _vm.set_special_handler("EnterSecretBase", Callable(self, "_vm_special_enter_secret_base"))
    _vm.set_special_handler("SetPlayerSecretBase", Callable(self, "_vm_special_set_secret_base"))
    _vm.set_special_handler("ClearAndLeaveSecretBase", Callable(self, "_vm_special_leave_secret_base"))
    _vm.set_special_handler("ChooseStarter", Callable(self, "_vm_special_choose_starter"))
    _vm.set_special_handler("ValidateEReaderTrainer", Callable(self, "_vm_special_validate_ereader_trainer"))
    _vm.set_special_handler("BufferEReaderTrainerName", Callable(self, "_vm_special_buffer_ereader_name"))
    _vm.set_special_handler("CopyEReaderTrainerGreeting", Callable(self, "_vm_special_copy_ereader_greeting"))
    _vm.set_special_handler("SetEReaderTrainerGfxId", Callable(self, "_vm_special_ereader_gfx_id"))
    _vm.set_command_handler("frontier_checkvisittrainer", Callable(self, "_vm_cmd_check_visit_trainer"))
    _vm.set_command_handler("trainerhill_getusingereader", Callable(self, "_vm_cmd_trainerhill_using_ereader"))
    _vm.set_special_handler("DoSpecialTrainerBattle", Callable(self, "_vm_special_do_special_trainer_battle"))
    _vm.set_special_handler("ShowFieldMessageStringVar4", Callable(self, "_vm_special_show_field_message"))
    _vm.set_special_handler("SavePlayerParty", Callable(self, "_vm_special_save_player_party"))
    _vm.set_special_handler("LoadPlayerParty", Callable(self, "_vm_special_load_player_party"))
    _vm.set_special_handler("ChooseHalfPartyForBattle", Callable(self, "_vm_special_choose_half_party"))
    _vm.set_special_handler("ReducePlayerPartyToSelectedMons", Callable(self, "_vm_special_reduce_party"))
    # 联机俱乐部（简化：本地模拟第二玩家，成功后由 TryBattleLinkup 记录并进入本地联机对战）
    _vm.set_special_handler("TryBattleLinkup", Callable(self, "_vm_special_try_battle_linkup"))
    _vm.set_special_handler("TryTradeLinkup", Callable(self, "_vm_special_try_trade_linkup"))
    _vm.set_special_handler("HasEnoughMonsForDoubleBattle", Callable(self, "_vm_special_has_two_mons"))
    _vm.set_special_handler("CloseLink", Callable(self, "_vm_special_close_link"))
    _vm.set_special_handler("LoadPlayerBag", Callable(self, "_vm_special_load_player_bag"))
    _vm.set_special_handler("SaveGame", Callable(self, "_vm_special_save_game"))
    # 二周目 / 通关 / 全国图鉴 / 特殊缎带（原版 src/post_battle_event_funcs.c、field_specials.c、contest_util.c）
    _vm.set_special_handler("GameClear", Callable(self, "_vm_special_game_clear"))
    _vm.set_special_handler("SetChampionSaveWarp", Callable(self, "_vm_special_set_champion_savewarp"))
    _vm.set_special_handler("EnableNationalPokedex", Callable(self, "_vm_special_enable_national_dex"))
    _vm.set_special_handler("UpdateTrainerFanClubGameClear", Callable(self, "_vm_special_noop"))
    _vm.set_special_handler("AccessHallOfFamePC", Callable(self, "_vm_special_access_hof_pc"))
    _vm.set_special_handler("LeadMonHasEffortRibbon", Callable(self, "_vm_special_lead_mon_has_effort_ribbon"))
    _vm.set_special_handler("GiveLeadMonEffortRibbon", Callable(self, "_vm_special_give_lead_mon_effort_ribbon"))
    _vm.set_special_handler("AreLeadMonEVsMaxedOut", Callable(self, "_vm_special_lead_mon_evs_maxed"))
    _vm.set_special_handler("Special_AreLeadMonEVsMaxedOut", Callable(self, "_vm_special_lead_mon_evs_maxed"))
    _vm.set_special_handler("GiveMonArtistRibbon", Callable(self, "_vm_special_give_mon_artist_ribbon"))
    # 道馆机关（原版 field_specials.c / field_tasks.c / rotating_gate.c）
    _vm.set_special_handler("MauvilleGymPressSwitch", Callable(self, "_vm_special_mauville_press_switch"))
    _vm.set_special_handler("MauvilleGymSetDefaultBarriers", Callable(self, "_vm_special_mauville_default_barriers"))
    _vm.set_special_handler("MauvilleGymDeactivatePuzzle", Callable(self, "_vm_special_mauville_deactivate_puzzle"))
    _vm.set_special_handler("PetalburgGymSlideOpenRoomDoors", Callable(self, "_vm_special_petalburg_slide_open_doors"))
    _vm.set_special_handler("PetalburgGymUnlockRoomDoors", Callable(self, "_vm_special_petalburg_unlock_room_doors"))
    _vm.set_special_handler("RotatingGate_InitPuzzle", Callable(self, "_vm_special_rotating_gate_init_puzzle"))
    _vm.set_special_handler("RotatingGate_InitPuzzleAndGraphics", Callable(self, "_vm_special_rotating_gate_init_graphics"))
    _vm.set_special_handler("SetSootopolisGymCrackedIceMetatiles", Callable(self, "_vm_special_set_sootopolis_gym_cracked_ice_metatiles"))
    _vm.set_special_handler("DrawWholeMapView", Callable(self, "_vm_special_draw_whole_map_view"))
    _vm.set_special_handler("ShouldTryGetTrainerScript", Callable(self, "_vm_special_should_try_get_trainer_script"))
    _vm.set_special_handler("ShouldTryRematchBattle", Callable(self, "_vm_special_should_try_rematch_battle"))
    _vm.set_special_handler("IsTrainerReadyForRematch", Callable(self, "_vm_special_is_trainer_ready_for_rematch"))
    _vm.set_special_handler("GotBeatenScript", Callable(self, "_vm_cmd_gotobeatenscript"))
    _vm.set_special_handler("HasPendingTrainerScript", Callable(self, "_vm_special_has_pending_trainer_script"))


# ---- 系统状态公开接口 ----

func get_system_state() -> Dictionary:
    return _gs


func set_system_state(state) -> void:
    _gs = GameSystemsScript.normalize_state(state)
    _pdx_bind_gs_maps()
    Engine.set_meta("overworld_gs", _gs.duplicate(true))


func reset_system_state() -> void:
    _gs = GameSystemsScript.default_state()
    _pdx_bind_gs_maps()
    _pdx_seeded = false
    Engine.set_meta("overworld_gs", _gs.duplicate(true))


func _gs_now_minutes() -> int:
    return int(GameSystemsScript.clock_time(_gs).get("total_minutes", 0))


func _sync_party_to_vm() -> void:
    if _vm != null:
        _vm.party = player_party.duplicate(true)


## 获得 / 捕获一只宝可梦后的统一落库：入队（未满 6 只且允许）或送入 PC，登记图鉴 seen+owned，
## 需要时累计 records.caught_total。返回实际入队与否。
func _apply_obtained_mon(mon: Dictionary, opts: Dictionary = {}) -> Dictionary:
    var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
    if not mon.has("ot_id"):
        mon["ot_id"] = player_trainer_id
    GameSystemsScript.ensure_mon_identity(mon, _gs_rng, int(mon.get("ot_id", player_trainer_id)))
    var in_party := bool(opts.get("in_party", false))
    var already := bool(opts.get("already_added", false))
    if in_party and not already:
        if player_party.size() < 6:
            player_party.append(mon.duplicate(true))
            _sync_party_to_vm()
        else:
            in_party = false
            GameSystemsScript.pc_add_mon(_gs, mon.duplicate(true))
    elif not in_party:
        GameSystemsScript.pc_add_mon(_gs, mon.duplicate(true))
    _pdx_ensure_data()
    _pdx_seed_party_if_needed()
    var ck := _pdx_key_norm(sp)
    if _pdx_species.has(ck):
        _pdx_mark_owned_key(ck)
    _pdx_seeded = true
    if bool(opts.get("count_caught", false)):
        var crecs: Dictionary = _gs.get("records", {}) as Dictionary
        crecs["caught_total"] = int(crecs.get("caught_total", 0)) + 1
        _gs["records"] = crecs
    return {"in_party": in_party, "key": ck, "species": sp}


func _default_moves_for_species(sp: String, level: int) -> Array:
    var rec: Dictionary = _gs_pokemon.get(sp, {}) as Dictionary
    var out: Array = []
    var lv := clampi(level, 1, 100)
    var lu = rec.get("level_up", [])
    if lu is Array:
        for e_v in (lu as Array):
            if not (e_v is Dictionary):
                continue
            var e := e_v as Dictionary
            if int(e.get("level", 0)) <= lv:
                var mv := str(e.get("move", "")).to_upper().replace("MOVE_", "")
                if mv != "" and not out.has(mv):
                    out.append(mv)
    if out.size() > 4:
        out = out.slice(out.size() - 4, out.size())
    if out.is_empty():
        out = ["TACKLE"]
    return out


func _species_plain_name(sp: String) -> String:
    if _vm != null:
        var nm := str(_vm.call("_species_display", sp))
        if nm != "":
            return nm
    return sp.replace("_", " ").capitalize()


func _make_simple_mon(sp: String, level: int, opts: Dictionary = {}) -> Dictionary:
    var rec: Dictionary = _gs_pokemon.get(sp, {}) as Dictionary
    var lv := clampi(level, 1, 100)
    var mvs: Array = []
    var mv_any = opts.get("moves", null)
    if mv_any is Array:
        for m in (mv_any as Array):
            mvs.append(str(m).to_upper().replace("MOVE_", ""))
    if mvs.is_empty():
        mvs = _default_moves_for_species(sp, lv)
    var mon := {
        "species": sp, "level": lv,
        "nickname": str(opts.get("nickname", _species_plain_name(sp))),
        "item": str(opts.get("item", "ITEM_NONE")),
        "friendship": int(rec.get("friendship", 70)),
        "ribbons": [], "sheen": 0, "moves": mvs,
        "contest_cool": 0, "contest_beauty": 0, "contest_cute": 0, "contest_smart": 0, "contest_tough": 0,
    }
    if opts.has("evs") and opts["evs"] is Dictionary:
        mon["evs"] = (opts["evs"] as Dictionary).duplicate(true)
    GameSystemsScript.ensure_mon_identity(mon, _gs_rng, player_trainer_id)
    return mon


## 按原版捕捉公式判定并记录一次野外 / 定点捕捉（供流程驱动与测试）。
## opts: ball（默认 POKE_BALL）、status（none/sleep/paralysis/poison/burn/freeze）、hp_percent（1..100）、
##       seed（尝试骰点，缺省用主随机源）、method（来源标注，仅回传）、moves、item、force_guaranteed。
func system_wild_catch(species: String, level: int = 0, opts: Dictionary = {}) -> Dictionary:
    var sp := str(species).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = _gs_pokemon.get(sp, {}) as Dictionary
    if rec.is_empty():
        return {"ok": false, "error": "unknown_species", "species": sp}
    var lv := clampi(int(level) if int(level) > 0 else int(opts.get("level", 5)), 1, 100)
    var ball := str(opts.get("ball", "POKE_BALL")).to_upper().replace("ITEM_", "")
    var target := {
        "species": sp, "level": lv, "status": str(opts.get("status", "none")),
        "hp_percent": float(opts.get("hp_percent", 100.0)), "nature": str(opts.get("nature", "HARDY")),
    }
    _pdx_ensure_data()
    _pdx_mark_seen_key(sp)
    var cap := BattleCalcScript.capture(rec, target, {"ball": ball, "turn": int(opts.get("turn", 1))})
    var caught := bool(cap.get("guaranteed", false))
    if not caught and bool(opts.get("force_guaranteed", false)):
        caught = true
    var roll := 0.0
    if not caught:
        var rng_use: RandomNumberGenerator = _gs_rng
        if opts.has("seed"):
            var r_seed := RandomNumberGenerator.new()
            r_seed.seed = int(opts["seed"])
            rng_use = r_seed
        roll = rng_use.randf() * 100.0
        caught = roll < float(cap.get("catch_percent", 0.0))
    if not caught:
        return {"ok": true, "caught": false, "capture": cap, "roll": roll, "method": str(opts.get("method", "wild")),
            "species": sp, "level": lv}
    var mon := _make_simple_mon(sp, lv, opts)
    var place := _apply_obtained_mon(mon, {"in_party": true, "count_caught": true})
    return {
        "ok": true, "caught": true, "capture": cap, "roll": roll, "mon": mon,
        "in_party": bool(place.get("in_party", false)), "method": str(opts.get("method", "wild")),
        "species": sp, "level": lv,
    }


## 直接获得一只宝可梦（赠送 / 定点 / 化石 / 交换 / 孵蛋 / 活动），落库并登记图鉴。
## opts: in_party（默认 true，队伍满则入 PC）、count_caught（默认 false）、moves、item、nickname、source。
func system_gain_mon(species: String, level: int = 5, opts: Dictionary = {}) -> Dictionary:
    var sp := str(species).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = _gs_pokemon.get(sp, {}) as Dictionary
    if rec.is_empty():
        return {"ok": false, "error": "unknown_species", "species": sp}
    var lv := clampi(int(level), 1, 100)
    var mon := _make_simple_mon(sp, lv, opts)
    var place := _apply_obtained_mon(mon, {
        "in_party": bool(opts.get("in_party", true)),
        "count_caught": bool(opts.get("count_caught", false)),
    })
    return {"ok": true, "mon": mon, "in_party": bool(place.get("in_party", false)),
        "species": sp, "level": lv, "source": str(opts.get("source", ""))}


func _gs_tick_clock() -> void:
    if _gs.is_empty():
        return
    GameSystemsScript.clock_tick(_gs, 1.0 / FRAME_RATE)
    _gs_minute_acc += 1
    if _gs_minute_acc >= int(FRAME_RATE) * 60:
        _gs_minute_acc = 0
        var grown := GameSystemsScript.berry_tick(_gs, 1, _gs_berries, _gs_rng)
        if grown.size() > 0 and _vm != null:
            _refresh_npc_visibility()


func _gs_on_player_step() -> void:
    if _gs.is_empty():
        return
    var recs: Dictionary = _gs["records"] as Dictionary
    recs["steps"] = int(recs.get("steps", 0)) + 1
    # 培育屋生蛋
    var produced := GameSystemsScript.daycare_tick(_gs, 1, _gs_pokemon, _gs_rng)
    if produced:
        _mode_toast_text = "DAY-CARE: An Egg was found!"
        _mode_toast_t = 120
    # 孵蛋步数（火焰之躯 / 熔岩铠甲每步 -2）
    var has_fb := GameSystemsScript.party_has_flame_body(player_party, _gs_pokemon)
    var hatched := GameSystemsScript.egg_step(player_party, _gs_pokemon, has_fb)
    if hatched.size() > 0:
        _sync_party_to_vm()
        var sp := str((player_party[int(hatched[0])] as Dictionary).get("species", ""))
        _mode_toast_text = "Egg hatched into %s!" % sp.capitalize()
        _mode_toast_t = 180
    # Safari Zone 步数
    var saf: Dictionary = _gs["safari"] as Dictionary
    if bool(saf.get("active", false)):
        var sr := GameSystemsScript.safari_step(_gs)
        if bool(sr.get("times_up", false)) or bool(sr.get("out_of_balls", false)):
            GameSystemsScript.safari_exit(_gs)
            if _vm != null:
                _vm.flags.erase("FLAG_SYS_SAFARI_MODE")
            _mode_toast_text = "Safari Zone: time's up!" if bool(sr.get("times_up", false)) else "Safari Zone: out of Safari Balls!"
            _mode_toast_t = 180
    # S.S. Tidal 航行累计（205 步到港）
    var f: Dictionary = _gs["ferry"] as Dictionary
    if bool(f.get("cruise", false)):
        var fr := GameSystemsScript.sstidal_step(_gs, 1)
        if bool(fr.get("arrived", false)):
            var arr := GameSystemsScript.sstidal_arrival(_gs)
            if _vm != null:
                _vm.flags.erase("FLAG_SYS_CRUISE_MODE")
            _apply_vm_warp({"map": "MAP_" + str(arr.get("map", "")), "a": str(arr.get("x", 0)), "b": str(arr.get("y", 0)), "c": "0"})


# ---- 时钟 ----

func system_clock_set(hour: int, minute: int = 0, day: int = 0) -> Dictionary:
    var t := GameSystemsScript.clock_set(_gs, hour, minute, day)
    if _vm != null:
        _vm.clock_hour = int(t.get("hour", 0))
        _vm.clock_minute = int(t.get("minute", 0))
        _vm.clock_second = 0
    return t


func system_clock_time() -> Dictionary:
    return GameSystemsScript.clock_time(_gs)


func system_clock_text() -> String:
    return GameSystemsScript.clock_text(_gs)


func _vm_special_get_time(vm) -> int:
    var t := GameSystemsScript.clock_time(_gs)
    vm.clock_hour = int(t.get("hour", 0))
    vm.clock_minute = int(t.get("minute", 0))
    vm.clock_second = int(float((_gs["clock"] as Dictionary).get("acc", 0.0))) % 60
    return 0


func _vm_cmd_initclock(vm, c: Array) -> void:
    var hr := int(vm._value(str(c[1]) if c.size() > 1 else "0"))
    var mn := int(vm._value(str(c[2]) if c.size() > 2 else "0"))
    GameSystemsScript.clock_set(_gs, hr, mn, int((_gs["clock"] as Dictionary).get("day", 0)))
    vm.clock_hour = posmod(hr, 24)
    vm.clock_minute = posmod(mn, 60)
    vm.clock_second = 0
    vm._emit_log({"kind": "clock", "text": "时钟初始化为 %02d:%02d" % [vm.clock_hour, vm.clock_minute], "hour": vm.clock_hour, "minute": vm.clock_minute})


# ---- PC 电脑 / 箱子 ----

func system_pc_deposit(party_slot: int) -> Dictionary:
    var res := GameSystemsScript.pc_deposit(_gs, player_party, party_slot)
    if bool(res.get("ok", false)):
        _sync_party_to_vm()
    return res


func system_pc_withdraw(box: int, slot: int) -> Dictionary:
    var res := GameSystemsScript.pc_withdraw(_gs, player_party, box, slot)
    if bool(res.get("ok", false)):
        _sync_party_to_vm()
    return res


func system_pc_move(from_box: int, from_slot: int, to_box: int, to_slot: int) -> bool:
    return GameSystemsScript.pc_move(_gs, from_box, from_slot, to_box, to_slot)


func system_pc_release(box: int, slot: int) -> Dictionary:
    return GameSystemsScript.pc_release(_gs, box, slot)


func _vm_special_pc(vm) -> int:
    var boxes := GameSystemsScript.pc_boxes(_gs)
    var count := GameSystemsScript.pc_count(_gs)
    vm.aux_state["pc_open"] = true
    vm._emit_log({"kind": "info", "text": "宝可梦存储系统：%d 个箱子，共 %d 只" % [boxes.size(), count]})
    return 0


# ---- 树果盆栽 ----

func _berry_display_name(key: String) -> String:
    var k := key.to_upper().replace("ITEM_", "").replace("_BERRY", "")
    return k.replace("_", " ")


func _target_npc() -> Dictionary:
    if _script_target is Dictionary and not (_script_target as Dictionary).is_empty():
        return _script_target as Dictionary
    if _vm != null:
        var lt := int(_vm.get_var("VAR_LAST_TALKED"))
        if lt > 0 and lt - 1 < _npcs.size():
            return _npcs[lt - 1] as Dictionary
    return {}


func _npc_berry_site(npc: Dictionary) -> String:
    var d: Dictionary = npc.get("data", {}) as Dictionary
    var raw := str(d.get("trainer_sight_or_berry_tree_id", ""))
    if raw == "" or raw == "0" or raw == "BERRY_TREE_NONE":
        return ""
    return raw


func system_berry_plant(site: String, berry_key: String) -> Dictionary:
    var key := berry_key.to_upper().replace("ITEM_", "")
    var res := GameSystemsScript.berry_plant(_gs, site, key, _gs_now_minutes(), _gs_berries)
    if bool(res.get("ok", false)):
        _on_vm_berry_tree({"tree": site, "berry": key, "stage": 1})
    return res


func system_berry_water(site: String) -> Dictionary:
    return GameSystemsScript.berry_water(_gs, site)


func system_berry_tick(minutes: int) -> Array:
    return GameSystemsScript.berry_tick(_gs, minutes, _gs_berries, _gs_rng)


func system_berry_pick(site: String) -> Dictionary:
    var res := GameSystemsScript.berry_pick(_gs, site, _gs_rng)
    if bool(res.get("ok", false)):
        var item_key := "ITEM_" + str(res.get("berry", ""))
        _vm_add_item(item_key, int(res.get("count", 1)))
        _on_vm_berry_tree({"tree": site, "berry": "", "stage": 0})
    return res


func _vm_add_item(item_key: String, qty: int) -> bool:
    if _vm == null or qty <= 0:
        return false
    var key := item_key.to_upper()
    _vm.bag[key] = int(_vm.bag.get(key, 0)) + qty
    return true


func _vm_take_item(item_key: String, qty: int) -> bool:
    if _vm == null or qty <= 0:
        return false
    var key := item_key.to_upper()
    var cur := int(_vm.bag.get(key, 0))
    if cur < qty:
        return false
    if cur - qty <= 0:
        _vm.bag.erase(key)
    else:
        _vm.bag[key] = cur - qty
    return true


func _on_vm_berry_tree(e: Dictionary) -> void:
    var site := str(e.get("tree", ""))
    var stage := int(e.get("stage", 0))
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if _npc_berry_site(npc) == site:
            npc["berry_stage"] = stage
            npc["berry"] = str(e.get("berry", ""))
            break


func system_berry_plots() -> Dictionary:
    return GameSystemsScript.berry_plots(_gs)


func _vm_special_berry_tree_data(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    var plot := GameSystemsScript.berry_plot_at(_gs, site) if site != "" else {}
    var stage := int(plot.get("stage", 1)) if not plot.is_empty() else 0
    var watered := GameSystemsScript.berry_watered_count(plot) if not plot.is_empty() else 0
    var cnt := int(plot.get("yield", 0)) if stage == 5 else 0
    vm.set_var("VAR_0x8004", stage)
    vm.set_var("VAR_0x8005", watered)
    vm.set_var("VAR_0x8006", cnt)
    if not plot.is_empty():
        vm._buffer_string("STR_VAR_1", _berry_display_name(str(plot.get("berry", ""))))
    return 0


func _vm_special_berry_name(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    var plot := GameSystemsScript.berry_plot_at(_gs, site) if site != "" else {}
    var bkey := str(plot.get("berry", "")) if not plot.is_empty() else ""
    vm._buffer_string("STR_VAR_1", _berry_display_name(bkey))
    return 0


func _vm_special_berry_count_string(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    var plot := GameSystemsScript.berry_plot_at(_gs, site) if site != "" else {}
    var stage := int(plot.get("stage", 0)) if not plot.is_empty() else 0
    var cnt := int(plot.get("yield", 0)) if stage == 5 else 0
    vm.set_var("VAR_0x8006", cnt)
    vm._buffer_string("STR_VAR_1", str(cnt))
    return 0


func _vm_special_berry_plant(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    if site == "":
        return 0
    var raw_item := str(vm.get_var("VAR_ITEM_ID"))
    if raw_item == "" or raw_item == "0":
        raw_item = str(vm.get_var("VAR_0x8004"))
    if raw_item.is_valid_int() and raw_item != "0":
        var sym := str(vm.symbol_name(int(raw_item)))
        if sym != "":
            raw_item = sym
    var bkey := raw_item.to_upper().replace("ITEM_", "")
    if bkey == "0":
        bkey = ""
    if bkey == "" or not _gs_berries.has(bkey):
        # 从背包中找第一颗树果
        for k in (_vm.bag.keys() if _vm != null else []):
            var kk := str(k).to_upper()
            if kk.begins_with("ITEM_") and _gs_berries.has(kk.substr(5)):
                bkey = kk.substr(5)
                raw_item = kk
                break
    if bkey == "":
        return 0
    var res := GameSystemsScript.berry_plant(_gs, site, bkey, _gs_now_minutes(), _gs_berries)
    if bool(res.get("ok", false)):
        _vm_take_item("ITEM_" + bkey, 1)
        vm.set_var("VAR_ITEM_ID", 0)
        _on_vm_berry_tree({"tree": site, "berry": bkey, "stage": 1})
        vm._emit_log({"kind": "berry_tree", "tree": site, "berry": bkey, "stage": 1, "text": "种下 %s" % bkey})
    return 0


func _vm_special_berry_water(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    if site == "":
        return 0
    var res := GameSystemsScript.berry_water(_gs, site)
    if bool(res.get("ok", false)):
        var plot := GameSystemsScript.berry_plot_at(_gs, site)
        _on_vm_berry_tree({"tree": site, "berry": str(plot.get("berry", "")), "stage": int(plot.get("stage", 1))})
    return 1 if bool(res.get("ok", false)) else 0


func _vm_special_berry_pick(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    if site == "":
        vm.set_var("VAR_0x8004", 0)
        return 0
    var res := GameSystemsScript.berry_pick(_gs, site, _gs_rng)
    if bool(res.get("ok", false)):
        var cnt := int(res.get("count", 1))
        _vm_add_item("ITEM_" + str(res.get("berry", "")), cnt)
        vm.set_var("VAR_0x8004", cnt)
        vm._buffer_string("STR_VAR_1", _berry_display_name(str(res.get("berry", ""))))
    else:
        vm.set_var("VAR_0x8004", 0)
    return 0


func _vm_special_berry_remove(vm) -> int:
    var site := _npc_berry_site(_target_npc())
    if site != "":
        GameSystemsScript.berry_plots(_gs).erase(site)
        _on_vm_berry_tree({"tree": site, "berry": "", "stage": 0})
    return 0


# ---- 孵蛋 / 培育屋 ----

func _daycare_slot_from_var() -> int:
    if _vm == null:
        return 0
    return clampi(int(_vm.get_var("VAR_0x8004")), 0, 1)


func _vm_special_daycare_state(vm) -> int:
    var st := GameSystemsScript.daycare_state(_gs)
    vm.aux_state["daycare_state"] = st
    return st


func _vm_special_daycare_nicknames(vm) -> int:
    var d: Dictionary = _gs["daycare"] as Dictionary
    var mons: Array = d.get("mons", []) as Array
    var names := ["", ""]
    for i in range(mini(2, mons.size())):
        var m: Dictionary = mons[i] as Dictionary
        names[i] = str(m.get("nickname", str(m.get("species", "")).capitalize()))
    vm._buffer_string("STR_VAR_1", str(names[0]))
    vm._buffer_string("STR_VAR_2", str(names[1]))
    return 0


func _vm_special_daycare_menu(vm) -> int:
    vm.aux_state["daycare_menu"] = true
    return 0


func _vm_special_daycare_cost(vm) -> int:
    var d: Dictionary = _gs["daycare"] as Dictionary
    var mons: Array = d.get("mons", []) as Array
    var idx := _daycare_slot_from_var()
    var cost := 100
    if idx >= 0 and idx < mons.size():
        var m: Dictionary = mons[idx] as Dictionary
        cost = maxi(100, int(m.get("level", 1)) * 100)
    vm.set_var("VAR_0x8005", cost)
    vm._buffer_string("STR_VAR_1", str(cost))
    return 0


func _vm_special_daycare_store(vm) -> int:
    var slot := clampi(int(vm.get_var("VAR_0x8004")), 0, maxi(0, player_party.size() - 1))
    if slot < 0 or slot >= player_party.size():
        return 0
    # 不能寄存最后一只
    if player_party.size() <= 1:
        return 0
    var mon: Dictionary = player_party[slot] as Dictionary
    if bool(mon.get("egg", false)):
        return 0
    var res := GameSystemsScript.daycare_deposit(_gs, mon)
    if bool(res.get("ok", false)):
        player_party.remove_at(slot)
        _sync_party_to_vm()
        vm._emit_log({"kind": "info", "text": "寄存了 %s" % str(mon.get("species", ""))})
        return 1
    return 0


func _vm_special_daycare_choose(vm) -> int:
    vm.aux_state["daycare_choose"] = true
    return 0


func _vm_special_give_egg(vm) -> int:
    var res := GameSystemsScript.daycare_collect_egg(_gs, _gs_pokemon)
    if not bool(res.get("ok", false)):
        vm._emit_log({"kind": "info", "text": "培育屋还没有蛋"})
        return 0
    var mon: Dictionary = res["mon"] as Dictionary
    if player_party.size() < 6:
        player_party.append(mon)
        _sync_party_to_vm()
        vm._emit_log({"kind": "info", "text": "获得了蛋（%s）" % str(mon.get("species", ""))})
    else:
        var pcres := GameSystemsScript.pc_deposit(_gs, [mon], 0)
        vm._emit_log({"kind": "info", "text": "队伍已满，蛋送入电脑"})
    return 0


func _vm_special_reject_egg(vm) -> int:
    var d: Dictionary = _gs["daycare"] as Dictionary
    d["egg_ready"] = true
    return 0


func system_daycare_deposit(party_slot: int) -> Dictionary:
    if party_slot < 0 or party_slot >= player_party.size() or player_party.size() <= 1:
        return {"ok": false, "error": "slot"}
    var mon: Dictionary = player_party[party_slot] as Dictionary
    var res := GameSystemsScript.daycare_deposit(_gs, mon)
    if bool(res.get("ok", false)):
        player_party.remove_at(party_slot)
        _sync_party_to_vm()
    return res


func system_daycare_withdraw(idx: int = 0) -> Dictionary:
    if player_party.size() >= 6:
        return {"ok": false, "error": "party_full"}
    var res := GameSystemsScript.daycare_withdraw(_gs, idx)
    if bool(res.get("ok", false)):
        if _vm != null:
            var cost := int(res.get("cost", 0))
            if int(_vm.money) < cost:
                # 钱不够：放回并失败
                GameSystemsScript.daycare_deposit(_gs, res["mon"] as Dictionary)
                return {"ok": false, "error": "no_money", "cost": cost}
            _vm.money = int(_vm.money) - cost
        player_party.append((res["mon"] as Dictionary).duplicate(true))
        _sync_party_to_vm()
    return res


func system_daycare_collect_egg() -> Dictionary:
    var res := GameSystemsScript.daycare_collect_egg(_gs, _gs_pokemon)
    if bool(res.get("ok", false)) and player_party.size() < 6:
        player_party.append(res["mon"] as Dictionary)
        _sync_party_to_vm()
    return res


# ---- 方块制作 / 投喂 / 选美 ----

func system_blender(berry_keys: Array, rpm: int = 5000) -> Dictionary:
    return GameSystemsScript.blender_brew(_gs, berry_keys, rpm, _gs_berries, _gs_rng)


func system_feed_pokeblock(party_slot: int, pb_index: int = 0) -> Dictionary:
    if party_slot < 0 or party_slot >= player_party.size():
        return {"ok": false, "error": "party"}
    var pbs: Array = _gs.get("pokeblocks", []) as Array
    if pb_index < 0 or pb_index >= pbs.size():
        return {"ok": false, "error": "pokeblock"}
    var res := GameSystemsScript.pokeblock_feed(player_party[party_slot] as Dictionary, pbs[pb_index] as Dictionary)
    if bool(res.get("ok", false)):
        pbs.remove_at(pb_index)
        _sync_party_to_vm()
    return res


func system_contest(party_slot: int, category: String, rank: int, moves: Array = [], npc_rounds: Array = [], contestants: Array = []) -> Dictionary:
    if party_slot < 0 or party_slot >= player_party.size():
        return {"ok": false, "error": "party"}
    var res := GameSystemsScript.contest_run(_gs, player_party[party_slot] as Dictionary, category, rank, _gs_rng, _gs_contest, moves, npc_rounds, player_gender, contestants)
    if bool(res.get("ok", false)):
        res["slot"] = party_slot
        var lc: Dictionary = _gs.get("last_contest", {}) as Dictionary
        lc["slot"] = party_slot
        _gs["last_contest"] = lc
        _sync_party_to_vm()
    return res


func _vm_special_try_enter_contest(vm) -> int:
    var slot := clampi(int(vm.get_var("VAR_0x8004")), 0, maxi(0, player_party.size() - 1))
    if player_party.is_empty():
        return 0
    var mon: Dictionary = player_party[slot] as Dictionary
    if bool(mon.get("egg", false)):
        return 0
    vm.aux_state["contest_mon"] = slot
    return 1


func _vm_special_selected_egg(vm) -> int:
    var slot := int(vm.get_var("VAR_0x8004"))
    if slot >= 0 and slot < player_party.size():
        return 1 if bool((player_party[slot] as Dictionary).get("egg", false)) else 0
    return 0


func _vm_special_save_painting(vm) -> int:
    var recs: Dictionary = _gs["records"] as Dictionary
    var pt: Dictionary = recs.get("paintings", {}) as Dictionary
    var cat := str(vm.aux_state.get("contest_cat", "cool"))
    pt[cat] = int(pt.get(cat, 0)) + 1
    recs["paintings"] = pt
    return 1


# ---- 闪光 / 交换 / 混合存档 ----

func system_mon_shiny(mon: Dictionary) -> bool:
    return GameSystemsScript.mon_shiny(mon)


func system_ensure_shiny(party_slot: int, force: bool = true) -> bool:
    if party_slot < 0 or party_slot >= player_party.size():
        return false
    var mon: Dictionary = player_party[party_slot] as Dictionary
    GameSystemsScript.ensure_mon_identity(mon, _gs_rng, int(mon.get("ot_id", player_trainer_id)), force)
    _sync_party_to_vm()
    return GameSystemsScript.mon_shiny(mon)


func _ingame_trade_for_species(sp: String) -> int:
    for i in range(GameSystemsScript.INGAME_TRADES.size()):
        var info: Dictionary = GameSystemsScript.INGAME_TRADES[i] as Dictionary
        if str(info.get("requested", "")).to_upper() == sp.to_upper():
            return i
    return -1


func system_trade(party_slot: int, trade_index: int = -1) -> Dictionary:
    if party_slot < 0 or party_slot >= player_party.size():
        return {"ok": false, "error": "slot"}
    var idx := trade_index
    if idx < 0:
        var sp := str((player_party[party_slot] as Dictionary).get("species", "")).to_upper().replace("SPECIES_", "")
        idx = _ingame_trade_for_species(sp)
    if idx < 0:
        return {"ok": false, "error": "no_trade"}
    var res := GameSystemsScript.ingame_trade(_gs, player_party, party_slot, idx)
    if bool(res.get("ok", false)):
        _sync_party_to_vm()
        _vm_add_item("ITEM_" + str((GameSystemsScript.INGAME_TRADES[idx] as Dictionary).get("item", "")), 1)
    return res


func system_link_trade(other_gs: Dictionary, my_slot: int, their_party: Array, their_slot: int) -> Dictionary:
    var res := GameSystemsScript.link_trade(_gs, player_party, my_slot, other_gs, their_party, their_slot, _gs_pokemon)
    if bool(res.get("ok", false)):
        _sync_party_to_vm()
    return res


func system_mix_records(other_gs: Dictionary) -> Dictionary:
    return GameSystemsScript.mix_records(_gs, other_gs, player_name, str(other_gs.get("player_name", "MAY")))


func _vm_special_trade_species(vm) -> int:
    var idx := clampi(int(vm.get_var("VAR_0x8004")), 0, GameSystemsScript.INGAME_TRADES.size() - 1)
    if GameSystemsScript.INGAME_TRADES.is_empty():
        vm.set_var("VAR_RESULT", 0)
        return 0
    var info: Dictionary = GameSystemsScript.INGAME_TRADES[idx] as Dictionary
    vm.set_var("VAR_RESULT", vm._eval("SPECIES_" + str(info.get("requested", ""))))
    return 0


func _vm_special_trade_species_info(vm) -> int:
    var idx := clampi(int(vm.get_var("VAR_0x8004")), 0, GameSystemsScript.INGAME_TRADES.size() - 1)
    if GameSystemsScript.INGAME_TRADES.is_empty():
        return 0
    var info: Dictionary = GameSystemsScript.INGAME_TRADES[idx] as Dictionary
    vm.set_var("VAR_0x8005", vm._eval("SPECIES_" + str(info.get("species", ""))))
    vm._buffer_string("STR_VAR_1", str(info.get("nickname", "")))
    return 0


func _vm_special_create_trade_mon(vm) -> int:
    var idx := clampi(int(vm.get_var("VAR_0x8004")), 0, GameSystemsScript.INGAME_TRADES.size() - 1)
    if GameSystemsScript.INGAME_TRADES.is_empty():
        return 0
    var info: Dictionary = GameSystemsScript.INGAME_TRADES[idx] as Dictionary
    var mon := {
        "species": str(info.get("species", "")), "level": 5, "item": "ITEM_" + str(info.get("item", "")),
        "nickname": str(info.get("nickname", "")), "ot_name": str(info.get("ot_name", "")),
        "ot_id": int(info.get("ot_id", 0)), "personality": int(info.get("personality", 0)), "traded": true,
    }
    vm.aux_state["trade_mon"] = mon
    return 0


func _vm_special_ingame_trade_scene(vm) -> int:
    vm.aux_state["trade_scene"] = true
    vm._emit_log({"kind": "info", "text": "精灵交换"})
    return 0


# ---- Safari Zone ----

func _safari_in_bag() -> bool:
    if _vm == null:
        return false
    return int(_vm.bag.get("ITEM_POKEBLOCK_CASE", 0)) > 0


func system_safari_enter() -> Dictionary:
    var money := int(_vm.money) if _vm != null else 3000
    var chk := GameSystemsScript.safari_can_enter(money, _safari_in_bag(), player_party.size() < 6)
    if not bool(chk.get("ok", false)):
        return chk
    var res := GameSystemsScript.safari_enter(_gs)
    if bool(res.get("ok", false)) and _vm != null:
        _vm.money = maxi(0, int(_vm.money) - 500)
        _vm.flags["FLAG_SYS_SAFARI_MODE"] = true
        _vm.set_var("VAR_SAFARI_ZONE_STATE", 2)
    return res


func system_safari_exit() -> Dictionary:
    var res := GameSystemsScript.safari_exit(_gs)
    if _vm != null:
        _vm.flags.erase("FLAG_SYS_SAFARI_MODE")
        _vm.set_var("VAR_SAFARI_ZONE_STATE", 0)
    return res


func system_safari_step() -> Dictionary:
    return GameSystemsScript.safari_step(_gs)


func system_safari_use_ball() -> bool:
    return GameSystemsScript.safari_use_ball(_gs)


func _vm_special_enter_safari(vm) -> int:
    var res := system_safari_enter()
    return 1 if bool(res.get("ok", false)) else 0


func _vm_special_exit_safari(vm) -> int:
    system_safari_exit()
    return 0


# ---- 船票 / S.S. Tidal / 小岛 / 缆车 ----

func system_ferry_destinations() -> Array:
    if _vm == null:
        return []
    var game_clear := _vm.has_flag("FLAG_SYS_GAME_CLEAR")
    return GameSystemsScript.ferry_destinations(_vm.bag, _vm.flags, game_clear)


func system_sstidal_begin(from_map: String = "SlateportCity_Harbor") -> Dictionary:
    var res := GameSystemsScript.sstidal_begin(_gs, from_map)
    if _vm != null:
        _vm.flags["FLAG_SYS_CRUISE_MODE"] = true
        _vm.set_var("VAR_CRUISE_STEP_COUNT", 0)
    return res


func system_ferry_sail(destination_id: String) -> Dictionary:
    var dests := system_ferry_destinations()
    for d_v in dests:
        var d := d_v as Dictionary
        if str(d.get("id", "")).to_upper() == destination_id.to_upper() or str(d.get("label", "")).to_upper() == destination_id.to_upper():
            _apply_vm_warp({"map": "MAP_" + str(d.get("dest_map", "")), "a": str(d.get("x", 0)), "b": str(d.get("y", 0)), "c": "1"})
            return {"ok": true, "kind": str(d.get("kind", "harbor")), "destination": d}
    return {"ok": false, "error": "unknown_destination"}


func system_mystery_redeem(code: String) -> Dictionary:
    if _vm == null:
        return {"ok": false, "error": "no_vm"}
    var res := GameSystemsScript.mystery_redeem(_gs, code, _vm.bag)
    if bool(res.get("ok", false)):
        var fl := str(res.get("flag", ""))
        if fl != "":
            _vm.flags[fl] = true
    return res


func _vm_special_set_sstidal(vm) -> int:
    vm.flags["FLAG_SYS_CRUISE_MODE"] = true
    vm.set_var("VAR_CRUISE_STEP_COUNT", 0)
    var f: Dictionary = _gs["ferry"] as Dictionary
    f["cruise"] = true
    f["steps"] = 0
    f["destination"] = "LilycoveCity" if str(_cur_name).to_lower().contains("slateport") else "SlateportCity"
    f["state"] = 5 if str(f["destination"]) == "SlateportCity" else 1
    return 0


func _vm_special_reset_sstidal(vm) -> int:
    vm.flags.erase("FLAG_SYS_CRUISE_MODE")
    vm.set_var("VAR_CRUISE_STEP_COUNT", 0)
    var f: Dictionary = _gs["ferry"] as Dictionary
    f["cruise"] = false
    f["steps"] = 0
    f["state"] = 0
    return 0


func _vm_special_ferry_menu(vm) -> int:
    var dests := system_ferry_destinations()
    vm.aux_state["ferry_destinations"] = dests.duplicate(true)
    vm._emit_log({"kind": "info", "text": "渡轮目的地：%d 个" % dests.size()})
    return 0


func _vm_special_ferry_selection(vm) -> int:
    var idx := int(vm.get_var("VAR_RESULT"))
    var dests: Array = vm.aux_state.get("ferry_destinations", []) as Array
    if idx < 0 or idx >= dests.size():
        vm.set_var("VAR_RESULT", 0)
        return 0
    var d: Dictionary = dests[idx] as Dictionary
    vm.aux_state["ferry_selected"] = d
    vm.set_var("VAR_0x8004", idx)
    return 0


func _vm_special_cablecar_warp(vm) -> int:
    var up := int(vm.get_var("VAR_0x8004")) != 0
    var map_id := "MAP_ROUTE112_CABLE_CAR_STATION" if up else "MAP_MT_CHIMNEY_CABLE_CAR_STATION"
    vm.warp_requests.append({"cmd": "warp", "map": map_id, "a": "6", "b": "4", "c": "0"})
    vm._emit_log({"kind": "warp", "map": map_id, "text": "缆车前往 %s（6, 4）" % map_id})
    return 0


func _vm_special_cablecar(vm) -> int:
    vm.aux_state["cable_car"] = {"active": true, "dir": "up" if int(vm.get_var("VAR_0x8004")) != 0 else "down"}
    vm._emit_log({"kind": "info", "text": "乘坐缆车"})
    return 0


func _vm_cmd_setrespawn(vm, c) -> int:
    var heal := str(c[1]) if c.size() > 1 else ""
    _last_heal_location = heal
    vm.aux_state["last_heal_location"] = heal
    vm._emit_log({"kind": "info", "text": "设置最后回复点（setrespawn %s）" % heal})
    return 0


func _vm_special_start_wall_clock(vm) -> int:
    # 原版 CB2_StartWallClock：挂起脚本直到玩家确认时间（返回后脚本继续置 INTRO_STATE=6 等）
    _wall_clock_pending_kind = "set"
    vm.special_wait = "wall_clock"
    vm.aux_state["wall_clock_open"] = true
    vm._emit_log({"kind": "clock", "text": "打开挂钟时间设置（%s）" % GameSystemsScript.clock_text(_gs)})
    return 0


func _vm_special_view_wall_clock(vm) -> int:
    # 原版 CB2_ViewWallClock：显示当前时间，A/B 退出后脚本继续 releaseall/end
    _wall_clock_pending_kind = "view"
    vm.special_wait = "wall_clock"
    vm.aux_state["wall_clock_view"] = true
    vm._emit_log({"kind": "clock", "text": "查看挂钟时间"})
    return 0


# ---------------------------------------------------------------------------
# 挂钟界面（原版 src/wallclock.c：clock_start/clock_view + 指针旋转 + YES/NO 确认）
# ---------------------------------------------------------------------------

# 原版 clock_start/clock_view tilemap 中胶囊窗的透明像素横向范围（x 闭区间），
# 对应 OBJ 优先级 3 的 AM/PM 指示精灵只在窗内可见（BG3 优先级 2 会遮住表盘其他区域）
const WALL_CLOCK_WINDOW_TOP := 105
const WALL_CLOCK_WINDOW_ROWS := [
    [111, 128], [110, 129], [110, 129], [109, 130], [109, 130],
    [109, 130], [109, 130], [110, 129], [110, 129], [111, 128],
]

func _open_wall_clock_pending() -> void:
    var kind := _wall_clock_pending_kind
    if kind == "":
        kind = "set"
    _wall_clock_pending_kind = ""
    _wall_clock_mode = kind
    var v := 0
    if _vm != null:
        v = int(_vm.get_var("VAR_0x8004"))
    _wall_clock_gender = "FEMALE" if v == 1 else "MALE"
    _wall_clock_confirm = false
    _wall_clock_confirm_idx = 0
    _wall_clock_move_dir = 0
    _wall_clock_move_speed = 0
    if kind == "view":
        _wall_clock_refresh_from_rtc()
        # 原版 CB2_ViewWallClock：按当前时段直接放置 AM/PM 指示图标（PM=45/AM=90 或 PM=90/AM=135）
        if _wall_clock_period == 0:
            _wall_clock_pm_angle = 45
            _wall_clock_am_angle = 90
        else:
            _wall_clock_pm_angle = 90
            _wall_clock_am_angle = 135
    else:
        _wall_clock_hours = 10
        _wall_clock_minutes = 0
        _wall_clock_min_angle = 0
        _wall_clock_hour_angle = 300
        _wall_clock_period = 0
        _wall_clock_pm_angle = 45
        _wall_clock_am_angle = 90
    _wall_clock_open = true
    queue_redraw()


# 原版 InitClockWithRtc：按 RTC 刷新时/分/指针角度/时段（查看模式每帧调用）
func _wall_clock_refresh_from_rtc() -> void:
    var t := system_clock_time()
    _wall_clock_hours = int(t.get("hour", 0))
    _wall_clock_minutes = int(t.get("minute", 0))
    _wall_clock_min_angle = _wall_clock_minutes * 6
    _wall_clock_hour_angle = (_wall_clock_hours % 12) * 30 + int(_wall_clock_minutes / 10) * 5
    _wall_clock_period = 0 if _wall_clock_hours < 12 else 1


func _wall_clock_update_period_indicators() -> void:
    # 原版 SpriteCB_PMIndicator / SpriteCB_AMIndicator：时段变化时沿表盘弧线平滑移动
    if _wall_clock_period != 0:
        if _wall_clock_pm_angle >= 60 and _wall_clock_pm_angle < 90:
            _wall_clock_pm_angle += 5
        if _wall_clock_pm_angle < 60:
            _wall_clock_pm_angle += 1
        if _wall_clock_am_angle >= 105 and _wall_clock_am_angle < 135:
            _wall_clock_am_angle += 5
        if _wall_clock_am_angle < 105:
            _wall_clock_am_angle += 1
    else:
        if _wall_clock_pm_angle >= 46 and _wall_clock_pm_angle < 76:
            _wall_clock_pm_angle -= 5
        if _wall_clock_pm_angle > 75:
            _wall_clock_pm_angle -= 1
        if _wall_clock_am_angle >= 91 and _wall_clock_am_angle < 121:
            _wall_clock_am_angle -= 5
        if _wall_clock_am_angle > 120:
            _wall_clock_am_angle -= 1


func _wall_clock_tick() -> void:
    if not _wall_clock_open:
        return
    if _wall_clock_mode == "view":
        # 原版 Task_ViewClock_HandleInput 每帧 InitClockWithRtc（实时显示 RTC 走时）
        _wall_clock_refresh_from_rtc()
        _wall_clock_update_period_indicators()
        queue_redraw()
        return
    if _wall_clock_mode == "set" and not _wall_clock_confirm:
        var dir := 0
        # 原版先判 LEFT 再判 RIGHT，同时按住时 RIGHT 生效
        if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
            dir = 2
        elif Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
            dir = 1
        if _wall_clock_min_angle % 6 != 0:
            _wall_clock_min_angle = _wall_clock_calc_angle(_wall_clock_min_angle, _wall_clock_move_dir, _wall_clock_move_speed)
        else:
            _wall_clock_min_angle = _wall_clock_minutes * 6
            _wall_clock_hour_angle = (_wall_clock_hours % 12) * 30 + int(_wall_clock_minutes / 10) * 5
            if dir != 0:
                _wall_clock_move_dir = dir
                if _wall_clock_move_speed < 255:
                    _wall_clock_move_speed += 1
                _wall_clock_min_angle = _wall_clock_calc_angle(_wall_clock_min_angle, _wall_clock_move_dir, _wall_clock_move_speed)
                _wall_clock_advance(dir)
            else:
                _wall_clock_move_dir = 0
                _wall_clock_move_speed = 0
    # 原版 RunTasks 之后 AnimateSprites：时段变更的同一帧指示图标就按新 tPeriod 移动
    _wall_clock_update_period_indicators()
    queue_redraw()


func _wall_clock_calc_angle(angle: int, direction: int, speed: int) -> int:
    var delta := 1
    if speed > 60:
        delta = 6
    elif speed > 30:
        delta = 3
    elif speed > 10:
        delta = 2
    if direction == 1:
        return posmod(angle - delta, 360)
    if direction == 2:
        return posmod(angle + delta, 360)
    return angle


func _wall_clock_advance(direction: int) -> void:
    if direction == 1:
        if _wall_clock_minutes > 0:
            _wall_clock_minutes -= 1
        else:
            _wall_clock_minutes = 59
            if _wall_clock_hours > 0:
                _wall_clock_hours -= 1
            else:
                _wall_clock_hours = 23
            if _wall_clock_hours == 11:
                _wall_clock_period = 0
            elif _wall_clock_hours == 23:
                _wall_clock_period = 1
    elif direction == 2:
        if _wall_clock_minutes < 59:
            _wall_clock_minutes += 1
        else:
            _wall_clock_minutes = 0
            if _wall_clock_hours < 23:
                _wall_clock_hours += 1
            else:
                _wall_clock_hours = 0
            if _wall_clock_hours == 0:
                _wall_clock_period = 0
            elif _wall_clock_hours == 12:
                _wall_clock_period = 1


func _wall_clock_handle_key(keycode: int) -> void:
    if _wall_clock_mode == "view":
        if keycode in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_X, KEY_BACKSPACE, KEY_ESCAPE]:
            _wall_clock_close()
        return
    if _wall_clock_confirm:
        match keycode:
            KEY_UP, KEY_W:
                _wall_clock_confirm_idx = 0
                queue_redraw()
            KEY_DOWN, KEY_S:
                _wall_clock_confirm_idx = 1
                queue_redraw()
            KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
                _wall_clock_confirm_action()
            KEY_X, KEY_BACKSPACE, KEY_ESCAPE:
                _wall_clock_cancel_action()
    else:
        # 原版 Task_SetClock_HandleInput：JOY_NEW(A) 仅在分针角度为 6° 整数倍（整分钟对齐）时生效
        if keycode in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and _wall_clock_min_angle % 6 == 0:
            _wall_clock_confirm_action()


func _wall_clock_confirm_action() -> void:
    if not _wall_clock_open:
        return
    if _wall_clock_mode == "view":
        _wall_clock_close()
        return
    if not _wall_clock_confirm:
        _wall_clock_confirm = true
        _wall_clock_confirm_idx = 0
        queue_redraw()
        return
    if _wall_clock_confirm_idx == 0:
        var day := 0
        if _gs.get("clock") is Dictionary:
            day = int((_gs["clock"] as Dictionary).get("day", 0))
        system_clock_set(_wall_clock_hours, _wall_clock_minutes, day)
        if _vm != null:
            _vm._emit_log({"kind": "clock", "text": "挂钟时间已确认：%s" % system_clock_text()})
        _wall_clock_close()
    else:
        _wall_clock_confirm = false
        queue_redraw()


func _wall_clock_cancel_action() -> void:
    if not _wall_clock_open:
        return
    if _wall_clock_mode == "view":
        _wall_clock_close()
        return
    if _wall_clock_confirm:
        _wall_clock_confirm = false
        queue_redraw()


func _wall_clock_close() -> void:
    _wall_clock_open = false
    _wall_clock_confirm = false
    _wall_clock_move_dir = 0
    _wall_clock_move_speed = 0
    queue_redraw()
    if _vm != null:
        _vm.special_wait = ""
        if _vm.status == "waiting_special":
            _vm.status = "running"
            _run_vm_session()


func _draw_wall_clock() -> void:
    var is_female := _wall_clock_gender == "FEMALE"
    var base := OVERWORLD_ASSET_DIR + "wallclock/"
    var bg_name := ("clock_view_" if _wall_clock_mode == "view" else "clock_setup_") + ("female" if is_female else "male") + ".png"
    var bg := _get_tex(base + bg_name)
    if bg != null:
        draw_texture(bg, Vector2.ZERO)
    # 原版 AM/PM 指示精灵：均位于表盘中心 (120,80) 半径 30 的圆上；处于 90° 的当前时段落入底部胶囊窗
    var icol := Color(255.0 / 255.0, 197.0 / 255.0, 255.0 / 255.0, 1.0) if is_female else Color(164.0 / 255.0, 180.0 / 255.0, 255.0 / 255.0, 1.0)
    var pm_icon := _get_tex(base + "clock_pm.png")
    var am_icon := _get_tex(base + "clock_am.png")
    var indicators := [[pm_icon, _wall_clock_pm_angle], [am_icon, _wall_clock_am_angle]]
    for ind in indicators:
        _draw_wall_clock_indicator(ind[0] as Texture2D, int(ind[1]), icol)
    # 指针：sClockHandCoords 半径 24 圆轨迹偏移 + 绕指针图中心旋转
    var min_tex := _get_tex(base + "hand_minute.png")
    var hour_tex := _get_tex(base + "hand_hour.png")
    var hands := [[min_tex, _wall_clock_min_angle], [hour_tex, _wall_clock_hour_angle]]
    for h in hands:
        var ang := float(int(h[1])) * PI / 180.0
        var off := Vector2(round(sin(ang) * 24.0), round(-cos(ang) * 24.0))
        draw_set_transform(Vector2(120.0, 80.0) + off, ang, Vector2.ONE)
        var ht: Texture2D = h[0] as Texture2D
        if ht != null:
            draw_texture_rect(ht, Rect2(-32, -32, 64, 64), false)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 原版窗口模板定义的是文字内框，窗口边框绘制在内框外侧 8px（menu.c WindowFunc_DrawStandardFrame）
    var label_text := "CONFIRM" if _wall_clock_mode == "set" else "CANCEL"
    _draw_border(Rect2(184, 120, 64, 32))
    _gba_draw_text(Vector2(192, 129), label_text, C_TEXT)
    if _wall_clock_mode == "set" and _wall_clock_confirm:
        _draw_border(Rect2(16, 128, 208, 32))
        _gba_draw_text(Vector2(24, 137), "Is this the correct time?", C_TEXT)
        _draw_border(Rect2(184, 64, 56, 48))
        var opts := ["YES", "NO"]
        for i in range(2):
            var y := 72 + 1 + i * 16
            if i == _wall_clock_confirm_idx:
                draw_colored_polygon(PackedVector2Array([Vector2(193, y + 3), Vector2(193, y + 11), Vector2(198, y + 7)]), Color(0.86, 0.2, 0.2))
            _gba_draw_text(Vector2(200, y), opts[i], C_TEXT)


# 原版 SpriteCB_PMIndicator/AMIndicator：16×16 精灵以 (120,80) 为圆心半径 30 放置；
# OAM 优先级 3 低于 BG3（优先级 2），因此只在 BG3 透明胶囊窗内可见，逐行裁剪绘制。
func _draw_wall_clock_indicator(tex: Texture2D, angle: int, tint: Color) -> void:
    if tex == null:
        return
    var rad := float(angle) * PI / 180.0
    var left := 120 + int(cos(rad) * 30.0) - 8
    var top := 80 + int(sin(rad) * 30.0) - 8
    for row in range(WALL_CLOCK_WINDOW_ROWS.size()):
        var y := WALL_CLOCK_WINDOW_TOP + row
        if y < top or y >= top + 16:
            continue
        var span: Array = WALL_CLOCK_WINDOW_ROWS[row] as Array
        var x0 := maxi(left, int(span[0]))
        var x1 := mini(left + 16, int(span[1]) + 1)
        if x1 <= x0:
            continue
        draw_texture_rect_region(tex, Rect2(x0, y, x1 - x0, 1), Rect2(x0 - left, y - top, x1 - x0, 1), tint)


func get_wall_clock_state() -> Dictionary:
    return {
        "open": _wall_clock_open, "mode": _wall_clock_mode, "gender": _wall_clock_gender,
        "confirm": _wall_clock_confirm, "confirm_idx": _wall_clock_confirm_idx,
        "hours": _wall_clock_hours, "minutes": _wall_clock_minutes, "period": _wall_clock_period,
        "min_angle": _wall_clock_min_angle, "hour_angle": _wall_clock_hour_angle,
    }


func _apply_vm_warp(wreq: Dictionary) -> void:
    var raw_map := str(wreq.get("map", ""))
    var map_name := _map_id_to_name(raw_map)
    if map_name == "":
        map_name = raw_map.trim_prefix("MAP_")
    var x := _warp_int(wreq.get("a", "0"), -1)
    var y := _warp_int(wreq.get("b", "0"), -1)
    var d := _warp_int(wreq.get("c", "0"), 0)
    var opts := {"run_scripts": true}
    if x >= 0 and y >= 0:
        opts["x"] = x
        opts["y"] = y
    if d >= 1 and d <= 4:
        opts["dir"] = d
    # 原版 ScrCmd_warp → DoWarp：走 FieldCB_DefaultWarpExit，落地在楼梯/门格时同样要面朝南并自动走离入口
    if start_map(map_name, opts):
        _setup_warp_exit_landing()


func _warp_int(v, fallback: int) -> int:
    if v is int or v is float:
        return int(v)
    var t := str(v).strip_edges()
    if t.is_valid_int():
        return int(t)
    return fallback


# ---- 场地效果（砍树 / 推石 / 碎岩 / 秘密之力）与步进回调 ----

func _npc_matches_gfx(npc: Dictionary, gfx_id: String) -> bool:
    if str(npc.get("gfx", "")) == gfx_id or str(npc.get("gfx", "")) == gfx_id.replace("OBJ_EVENT_GFX_", ""):
        return true
    var d: Dictionary = npc.get("data", {}) as Dictionary
    return str(d.get("graphics_id", "")) == gfx_id


func _hide_front_object(tile: Vector2i, gfx_id: String) -> bool:
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if not bool(npc.get("visible", true)):
            continue
        if int(npc.get("x", -1)) != tile.x or int(npc.get("y", -1)) != tile.y:
            continue
        if _npc_matches_gfx(npc, gfx_id):
            npc["visible"] = false
            var fl := str(npc.get("flag", "0"))
            if fl != "" and fl != "0":
                _flags[fl] = true
                if _vm != null:
                    _vm.flags[fl] = true
            return true
    return false


func _push_front_boulder(tile: Vector2i) -> bool:
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if not bool(npc.get("visible", true)):
            continue
        if int(npc.get("x", -1)) != tile.x or int(npc.get("y", -1)) != tile.y:
            continue
        if not _npc_matches_gfx(npc, "OBJ_EVENT_GFX_PUSHABLE_BOULDER"):
            continue
        var target: Vector2i = tile + DIR_VEC[_pdir]
        var cell := _cell_at(target.x, target.y)
        if int(cell.get("collision", 1)) != 0:
            return false
        npc["x"] = target.x
        npc["y"] = target.y
        if _vm != null:
            var keys: Array[String] = [str(int(npc.get("index", 0)) + 1)]
            var lid := str(npc.get("local_id", ""))
            if lid != "":
                keys.push_front(lid)
            for k in keys:
                if _vm.objects.has(k) and _vm.objects[k] is Dictionary:
                    (_vm.objects[k] as Dictionary)["x"] = target.x
                    (_vm.objects[k] as Dictionary)["y"] = target.y
                    break
        return true
    return false


func _on_vm_field_effect(e: Dictionary) -> void:
    var fe := str(e.get("effect", "")).to_upper()
    var front: Vector2i = _ptile + DIR_VEC[_pdir]
    match fe:
        "FLDEFF_USE_CUT_ON_TREE":
            _hide_front_object(front, "OBJ_EVENT_GFX_CUTTABLE_TREE")
        "FLDEFF_USE_ROCK_SMASH":
            _hide_front_object(front, "OBJ_EVENT_GFX_BREAKABLE_ROCK")
        "FLDEFF_USE_STRENGTH":
            _push_front_boulder(front)
        "FLDEFF_USE_SECRET_POWER_CAVE", "FLDEFF_USE_SECRET_POWER_TREE", "FLDEFF_USE_SECRET_POWER_SHRUB":
            var sb: Dictionary = _gs["secret_base"] as Dictionary
            sb["map"] = _cur_name
            sb["id"] = "%s_secret" % _cur_name
        "FLDEFF_PCTURN_ON", "FLDEFF_PCTURN_OFF":
            _vm.aux_state["pc_power"] = fe.ends_with("ON")
        "FLDEFF_DESTROY_DEOXYS_ROCK":
            _hide_front_object(front, "OBJ_EVENT_GFX_DEOXYS_ROCK")
        "FLDEFF_POKECENTER_HEAL":
            if _vm != null:
                for mon in player_party:
                    if mon is Dictionary:
                        (mon as Dictionary)["hp"] = 0
            _sync_party_to_vm()
        _:
            pass


func _on_vm_step_callback(cb: String) -> void:
    if cb == "":
        return
    if _vm != null:
        _vm.aux_state["step_callback"] = cb
    match cb:
        "STEP_CB_FORTREE_BRIDGE":
            pass
        "STEP_CB_PACIFIDLOG_BRIDGE":
            pass
        "STEP_CB_ASH":
            pass
        "STEP_CB_SOOTOPOLIS_ICE":
            pass
        "STEP_CB_CRACKED_FLOOR":
            pass
        "STEP_CB_SECRET_BASE":
            pass
        "STEP_CB_TRUCK":
            # 原版 EndTruckSequence：坐车动画结束后把三个箱子放回静止偏移（无相机 pan）
            if _truck_seq.is_empty() and _cur_name == "InsideOfTruck":
                _truck_boxes_rest()
        _:
            pass


# ---------------------------------------------------------------------------
# 新游戏卡车开场（原版 field_special_scene.c ExecuteTruckSequence / Task_HandleTruckSequence）
# ---------------------------------------------------------------------------

func _truck_camera_bob(t: int) -> int:
    # GetTruckCameraBobbingY：每 120 帧一次 -1 脉冲，其余每 10 帧前 5 帧 +1
    if t % 120 == 0:
        return -1
    if t % 10 <= 4:
        return 1
    return 0

func _truck_box_jump(t: int) -> int:
    # GetTruckBoxYMovement：每 180 帧一次 -1（跳起），其余 0
    if (t + 120) % 180 == 0:
        return -1
    return 0

## 立即写当前地图某格 metatile（保留原碰撞），用于卡车开门图块切换
func _set_local_metatile(x: int, y: int, mt: int) -> void:
    var w := int(_cur_data.get("width", 0))
    var h := int(_cur_data.get("height", 0))
    if x < 0 or y < 0 or x >= w or y >= h:
        return
    var idx := y * w + x
    if not _tile_overrides.has(_cur_name):
        _tile_overrides[_cur_name] = {}
    var ov: Dictionary = _tile_overrides[_cur_name] as Dictionary
    var cols: Array = _cur_data.get("collisions", []) as Array
    var coll := int(cols[idx]) if idx < cols.size() else 0
    ov[idx] = {"mt": mt, "coll": coll}
    var mts: Array = _cur_data.get("metatiles", []) as Array
    if idx < mts.size():
        mts[idx] = mt
    if _world_maps.size() > 0:
        (_world_maps[0] as Dictionary)["data"] = _cur_data
    queue_redraw()

## 卡车门图块：(4,1..3) 行驶中为 DoorClosedFloor，停车后换 ExitLight（原版 Task_HandleTruckSequence 末尾）
func _truck_set_door(light: bool) -> void:
    var mts: Array = TRUCK_DOOR_LIGHT if light else TRUCK_DOOR_CLOSED
    for i in range(3):
        _set_local_metatile(4, i + 1, int(mts[i]))

func _truck_boxes_rest() -> void:
    _truck_box_off = {}
    for k in TRUCK_BOX_BASE_OFFSETS.keys():
        _truck_box_off[str(k)] = TRUCK_BOX_BASE_OFFSETS[k] as Vector2

func _truck_pose_drive(t: int) -> void:
    # Task_Truck1：cameraXpan = 0，cameraYpan 颠簸；箱子按 30/0/0 相位跳动（4/2/4 px）
    var ypan := float(_truck_camera_bob(t + 1))
    _cam_pan = Vector2(0.0, ypan)
    var off := {}
    off["LOCALID_TRUCK_BOX_TOP"] = Vector2(3.0, 3.0 + float(_truck_box_jump(t + 30) * 4))
    off["LOCALID_TRUCK_BOX_BOTTOM_L"] = Vector2(0.0, -3.0 + float(_truck_box_jump(t) * 2))
    off["LOCALID_TRUCK_BOX_BOTTOM_R"] = Vector2(-3.0, 0.0 + float(_truck_box_jump(t) * 4))
    _truck_box_off = off

func _truck_pose_stop(xpan: int, ypan: int, t: int, bob: bool) -> void:
    # Task_Truck2/3：相机横移（-xpan），箱子 x 反向补偿 -xpan；Task_Truck3 停车后无颠簸、不跳动
    _cam_pan = Vector2(float(xpan), float(ypan))
    var j1 := 0.0
    var j2 := 0.0
    var j3 := 0.0
    if bob:
        j1 = float(_truck_box_jump(t + 30) * 4)
        j2 = float(_truck_box_jump(t) * 2)
        j3 = float(_truck_box_jump(t) * 4)
    var off := {}
    off["LOCALID_TRUCK_BOX_TOP"] = Vector2(3.0 - float(xpan), 3.0 + j1)
    off["LOCALID_TRUCK_BOX_BOTTOM_L"] = Vector2(0.0 - float(xpan), -3.0 + j2)
    off["LOCALID_TRUCK_BOX_BOTTOM_R"] = Vector2(-3.0 - float(xpan), 0.0 + j3)
    _truck_box_off = off

func _begin_truck_sequence() -> void:
    _truck_seq = {
        "phase": "black", "t": 0, "fade_t": -1, "fade_done": false,
        "stop_h": 0, "stop_v": 0, "stop_i": 0, "stop_t3": false,
    }
    _fade_mode = "none"
    _fade_alpha = 1.0
    _cam_pan = Vector2.ZERO
    _pmoving = false
    _pprog = 0
    _jump.clear()
    _held_dir = 0
    _truck_set_door(false)
    _truck_boxes_rest()
    queue_redraw()

func get_truck_sequence_state() -> Dictionary:
    if _truck_seq.is_empty():
        return {"active": false}
    return {
        "active": true, "phase": str(_truck_seq.get("phase", "")), "t": int(_truck_seq.get("t", 0)),
        "cam_pan": _cam_pan, "boxes": _truck_box_off.duplicate(),
        "fade_alpha": _fade_alpha,
    }

func _tick_truck_sequence() -> void:
    if _truck_seq.is_empty():
        return
    var ph := str(_truck_seq.get("phase", ""))
    var t := int(_truck_seq.get("t", 0))
    match ph:
        "black":
            # Task_HandleTruckSequence case 0：黑幕等待 90 帧后开始行驶抖动（Task_Truck1）
            if t >= 89:
                _truck_seq["phase"] = "drive"
                _truck_seq["t"] = 0
                _truck_pose_drive(0)
            else:
                _truck_seq["t"] = t + 1
        "drive":
            # Task_Truck1：t=0 起算；t=150 开始淡入；淡入结束且 t>450 后进入刹车（Task_Truck2）
            _truck_pose_drive(t)
            if t == 150 and int(_truck_seq.get("fade_t", -1)) < 0:
                _truck_seq["fade_t"] = 0
            var ft := int(_truck_seq.get("fade_t", -1))
            if ft >= 0 and not bool(_truck_seq.get("fade_done", false)):
                var nt := ft + 1
                _truck_seq["fade_t"] = nt
                _fade_alpha = clampf(1.0 - float(nt) / 24.0, 0.0, 1.0)
                if nt >= 24:
                    _fade_alpha = 0.0
                    _truck_seq["fade_done"] = true
            _truck_seq["t"] = t + 1
            if bool(_truck_seq.get("fade_done", false)) and t > 450:
                _truck_seq["phase"] = "stop"
                _truck_seq["stop_h"] = 0
                _truck_seq["stop_v"] = 0
                _truck_seq["stop_i"] = 0
                _truck_seq["stop_t3"] = false
                _truck_pose_stop(0, 0, 0, false)
        "stop":
            # Task_Truck2 → Task_Truck3：19 项横移表、每 6 帧进一格（车停稳的横向晃动）
            var h := int(_truck_seq.get("stop_h", 0)) + 1
            var v := int(_truck_seq.get("stop_v", 0)) + 1
            if h > 5:
                h = 0
                _truck_seq["stop_i"] = int(_truck_seq.get("stop_i", 0)) + 1
            _truck_seq["stop_h"] = h
            _truck_seq["stop_v"] = v
            var i := int(_truck_seq.get("stop_i", 0))
            if i >= TRUCK_CAM_X_TABLE.size():
                _truck_seq["phase"] = "unload_wait"
                _truck_seq["t"] = 0
                _cam_pan = Vector2.ZERO
                _truck_boxes_rest()
            else:
                var xpan := int(TRUCK_CAM_X_TABLE[i])
                if xpan == 2:
                    _truck_seq["stop_t3"] = true
                if bool(_truck_seq.get("stop_t3", false)):
                    # Task_Truck3：cameraYpan = 0，箱子回到静止 y（只保留 -xpan 偏移）
                    _truck_pose_stop(xpan, 0, v, false)
                else:
                    _truck_pose_stop(xpan, _truck_camera_bob(v), v, true)
        "unload_wait":
            # case 4：等待 90 帧（SE_TRUCK_UNLOAD）
            if t >= 89:
                _truck_seq["phase"] = "door_wait"
                _truck_seq["t"] = 0
            else:
                _truck_seq["t"] = t + 1
        "door_wait":
            # case 5：再等 120 帧 → 开门图块（ExitLight）、播放开门音效、解除锁定
            if t >= 119:
                _truck_set_door(true)
                _truck_seq.clear()
                _cam_pan = Vector2.ZERO
                _truck_boxes_rest()
                _fade_alpha = 0.0
                _fade_mode = "none"
                queue_redraw()
            else:
                _truck_seq["t"] = t + 1


# ---------------------------------------------------------------------------
# 原版未白镇开场过场：LittlerootTown_EventScript_StepOffTruck → GoInsideWithMom
#   delay 15 → 玩家 jump_right（原版 sJumpY_Normal 16 帧）+ 48 帧 → 开门 → addobject 妈妈
#   → 妈妈 walk_down 出门 → 关门 → delay 10 → 妈妈走近并面向玩家 → 对话
#   → 妈妈/玩家同时走向门口 → 开门 → 两人 walk_up 进屋（妈妈隐形）→ 关门 → 切进屋（1F）
# ---------------------------------------------------------------------------

func _find_npc_by_local_id(lid: String) -> Dictionary:
    for npc_v in _npcs:
        var npc := npc_v as Dictionary
        if str(npc.get("local_id", "")) == lid:
            return npc
    return {}

func _start_intro_cutscene(female: bool) -> void:
    var door := Vector2i(14, 8) if female else Vector2i(5, 8)
    var start_tile := Vector2i(12, 10) if female else Vector2i(3, 10)
    var mom := _find_npc_by_local_id("LOCALID_LITTLEROOT_MOM")
    if not mom.is_empty():
        mom["visible"] = false
        mom["x"] = door.x
        mom["y"] = door.y
        mom["home"] = door
        mom["facing"] = DIR_S
        mom["moving"] = false
        mom["move_prog"] = 0
        mom["anim_t"] = 0
    _ptile = start_tile
    # 原版动态传送落点 (3,10)/(12,10) 为普通地面 → GetAdjustedInitialDirection 朝南；
    # 15 帧后 jump_right 才转向东并起跳。
    _pdir = DIR_S
    _move_dir = DIR_S
    _pmoving = false
    _pprog = 0
    _jump.clear()
    _door_anim.clear()
    _held_dir = 0
    _intro_cut = {
        "active": true, "female": female, "phase": "delay15", "t": 0,
        "door": door, "mom": mom,
        "house_map": "LittlerootTown_MaysHouse_1F" if female else "LittlerootTown_BrendansHouse_1F",
        "house_tile": Vector2i(2, 8) if female else Vector2i(8, 8),
        "hide_truck_flag": "FLAG_HIDE_LITTLEROOT_TOWN_MAYS_HOUSE_TRUCK" if female else "FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_TRUCK",
        "start_tile": start_tile,
    }
    queue_redraw()

func get_intro_cutscene_state() -> Dictionary:
    if _intro_cut.is_empty():
        return {"active": false}
    var mom: Dictionary = _intro_cut.get("mom", {}) as Dictionary
    return {
        "active": true, "phase": str(_intro_cut.get("phase", "")), "t": int(_intro_cut.get("t", 0)),
        "female": bool(_intro_cut.get("female", false)),
        "door": _intro_cut.get("door", Vector2i.ZERO),
        "player": _ptile, "player_facing": _pdir, "player_moving": _pmoving, "player_prog": _pprog,
        "jumping": not _jump.is_empty() and bool(_jump.get("active", false)),
        "mom_visible": bool(mom.get("visible", false)) if not mom.is_empty() else false,
        "mom_x": int(mom.get("x", -1)) if not mom.is_empty() else -1,
        "mom_y": int(mom.get("y", -1)) if not mom.is_empty() else -1,
        "mom_facing": int(mom.get("facing", 0)) if not mom.is_empty() else 0,
        "mom_moving": bool(mom.get("moving", false)) if not mom.is_empty() else false,
        "door_anim": _door_anim.duplicate(true),
    }

# ---------------------------------------------------------------------------
# 进屋后 1F 门口过场：原版 LittlerootTown_*House_1F_OnFrame → EnterHouseMovingIn
#   msgbox IsntItNiceInHere（妈妈/玩家均保持初始位置朝向）→ 妈妈 FacePlayer 转向玩家、
#   玩家转向妈妈 → msgbox MoversPokemonGoSetClock → INTRO_STATE=4 → 玩家 walk_up 走进屋 → 妈妈朝上
# ---------------------------------------------------------------------------

func _dir_from_to(fx: int, fy: int, tx: int, ty: int) -> int:
    var dx := tx - fx
    var dy := ty - fy
    if absi(dx) >= absi(dy):
        if dx > 0:
            return DIR_E
        if dx < 0:
            return DIR_W
    else:
        if dy > 0:
            return DIR_S
        if dy < 0:
            return DIR_N
    return DIR_S

func _open_movein_dialog(text_label: String) -> bool:
    var pages: Array = []
    if _vm != null:
        var raw := _vm._raw_text(text_label)
        var text := _vm._format_text(raw)
        _append_text_pages(pages, text)
    if pages.is_empty():
        return false
    _dialog_pages = pages
    _dialog_page_idx = 0
    _dialog_open = true
    _choice_active = false
    _vm_waiting_choice = false
    queue_redraw()
    return true

func _start_movein_cutscene(female: bool) -> void:
    var mom := _find_npc_by_local_id("LOCALID_PLAYERS_HOUSE_1F_MOM")
    var mom_tile := Vector2i(1, 8) if female else Vector2i(9, 8)
    if not mom.is_empty():
        # 原版 1F OnTransition MoveMomToDoor：setobjectxyperm 9,8 / 1,8 + MOVEMENT_TYPE_FACE_UP
        mom["x"] = mom_tile.x
        mom["y"] = mom_tile.y
        mom["home"] = mom_tile
        mom["facing"] = DIR_N
        mom["moving"] = false
        mom["move_prog"] = 0
        mom["visible"] = true
    _movein_cut = {
        "active": true, "female": female, "phase": "dialog1", "t": 0,
        "mom": mom, "mom_tile": mom_tile, "start_tile": _ptile,
    }
    _pmoving = false
    _pprog = 0
    _pdir = DIR_N
    _move_dir = DIR_N
    if not _open_movein_dialog("PlayersHouse_1F_Text_IsntItNiceInHere"):
        _advance_movein_dialog()
    queue_redraw()

func _advance_movein_dialog() -> void:
    if _movein_cut.is_empty():
        return
    var ph := str(_movein_cut.get("phase", ""))
    var mom: Dictionary = _movein_cut.get("mom", {}) as Dictionary
    if ph == "dialog1":
        # msgbox 关闭 → applywaitmovement MOM, Common_Movement_FacePlayer
        # → MomFacePlayerMovingInMale/Female: applywaitmovement PLAYER, WalkInPlaceFasterRight/Left
        if not mom.is_empty():
            mom["facing"] = _dir_from_to(int(mom.get("x", 0)), int(mom.get("y", 0)), _ptile.x, _ptile.y)
            mom["moving"] = false
            mom["move_prog"] = 0
            _pdir = _dir_from_to(_ptile.x, _ptile.y, int(mom.get("x", 0)), int(mom.get("y", 0)))
            _move_dir = _pdir
        _movein_cut["phase"] = "dialog2"
        if not _open_movein_dialog("PlayersHouse_1F_Text_MoversPokemonGoSetClock"):
            _advance_movein_dialog()
    elif ph == "dialog2":
        # closemessage → setvar VAR_LITTLEROOT_INTRO_STATE, 4
        # → applymovement PLAYER, walk_up + MOM, walk_in_place_faster_up → waitmovement 0
        if _vm != null:
            _vm.set_var("VAR_LITTLEROOT_INTRO_STATE", 4)
            _vars = _vm.vars.duplicate(true)
        else:
            _vars["VAR_LITTLEROOT_INTRO_STATE"] = 4
        if not mom.is_empty():
            mom["facing"] = DIR_N
            mom["moving"] = false
            mom["move_prog"] = 0
        _movein_cut["phase"] = "walk"
        _movein_cut["t"] = 0
        _pdir = DIR_N
        _move_dir = DIR_N
        _pmoving = true
        _pprog = 0

func _tick_movein_cutscene() -> void:
    if _movein_cut.is_empty():
        return
    if str(_movein_cut.get("phase", "")) != "walk":
        return
    var t := int(_movein_cut.get("t", 0)) + 1
    _movein_cut["t"] = t
    _pdir = DIR_N
    _move_dir = DIR_N
    if t < INTRO_CUT_WALK_FRAMES:
        _pmoving = true
        _pprog = t
    else:
        # 原版 PlayersHouse_1F_Movement_PlayerWalkIn: walk_up 1 格（(8,8)→(8,7) / (2,8)→(2,7)）
        _ptile += Vector2i(0, -1)
        _pdir = DIR_N
        _pmoving = false
        _pprog = 0
        var mom: Dictionary = _movein_cut.get("mom", {}) as Dictionary
        if not mom.is_empty():
            mom["facing"] = DIR_N
            mom["moving"] = false
            mom["move_prog"] = 0
        _movein_cut.clear()
        _script_active = false
        _script_label = ""
        _dialog_open = false
        _dialog_pages.clear()
        _dialog_page_idx = 0
        queue_redraw()

func get_movein_cutscene_state() -> Dictionary:
    if _movein_cut.is_empty():
        return {"active": false}
    var mom: Dictionary = _movein_cut.get("mom", {}) as Dictionary
    return {
        "active": true, "phase": str(_movein_cut.get("phase", "")), "t": int(_movein_cut.get("t", 0)),
        "female": bool(_movein_cut.get("female", false)),
        "player": _ptile, "player_facing": _pdir, "player_moving": _pmoving, "player_prog": _pprog,
        "mom_visible": bool(mom.get("visible", false)) if not mom.is_empty() else false,
        "mom_x": int(mom.get("x", -1)) if not mom.is_empty() else -1,
        "mom_y": int(mom.get("y", -1)) if not mom.is_empty() else -1,
        "mom_facing": int(mom.get("facing", 0)) if not mom.is_empty() else 0,
        "dialog_open": _dialog_open,
    }

func _cut_door_begin_open(door: Vector2i) -> void:
    _door_anim = {
        "active": true, "mode": "open", "tile": door,
        "style": _door_style_for_tile(door), "phase": 0, "timer": 0,
    }

func _cut_door_begin_close(door: Vector2i) -> void:
    _door_anim = {
        "active": true, "mode": "close", "tile": door,
        "style": _door_style_for_tile(door), "phase": 2, "timer": 0,
    }

## 推进过场门动画：open 完成后保留（保持打开状态绘制），close 完成后清除（露出关闭门板）
func _cut_tick_door() -> bool:
    if _door_anim.is_empty():
        return true
    var t := int(_door_anim.get("timer", 0)) + 1
    _door_anim["timer"] = t
    if str(_door_anim.get("mode", "open")) == "open":
        _door_anim["phase"] = clampi(t / 4, 0, 2)
        return t >= 12
    _door_anim["phase"] = clampi(2 - t / 4, 0, 2)
    if t >= 12:
        _door_anim.clear()
        return true
    return false

func _cut_npc_walk(mom: Dictionary, dir: int, prog: int) -> void:
    mom["facing"] = dir
    mom["move_dir"] = dir
    mom["moving"] = true
    mom["move_prog"] = prog

func _cut_npc_finish_step(mom: Dictionary, dir: int) -> void:
    mom["x"] = int(mom.get("x", 0)) + int(DIR_VEC[dir].x)
    mom["y"] = int(mom.get("y", 0)) + int(DIR_VEC[dir].y)
    mom["moving"] = false
    mom["move_prog"] = 0
    mom["facing"] = dir

func _cut_player_walk(dir: int, prog: int) -> void:
    _pdir = dir
    _move_dir = dir
    _pmoving = true
    _pprog = prog

func _cut_player_finish_step(dir: int) -> void:
    _ptile += DIR_VEC[dir]
    _pmoving = false
    _pprog = 0
    _pdir = dir

func _begin_intro_hop() -> void:
    # 原版 PlayerStepOffTruck: jump_right（JUMP_DISTANCE_NORMAL：右 1 格、16 帧、sJumpY_Normal 弧线）
    _jump = {
        "active": true, "dir": DIR_E, "from": _ptile, "to": _ptile + Vector2i(1, 0),
        "prog": 0, "dur": 16, "arc": "hop",
    }
    _pdir = DIR_E
    _move_dir = DIR_E
    _pmoving = true
    _pprog = 0

func _open_intro_dialog() -> void:
    var pages: Array = []
    if _vm != null:
        var raw := _vm._raw_text("LittlerootTown_Text_OurNewHomeLetsGoInside")
        var text := _vm._format_text(raw)
        _append_text_pages(pages, text)
    if pages.is_empty():
        _intro_cut["phase"] = "after_talk"
        _intro_cut["t"] = 0
        return
    _dialog_pages = pages
    _dialog_page_idx = 0
    _dialog_open = true
    _choice_active = false
    _vm_waiting_choice = false
    _intro_cut["phase"] = "talk"
    _intro_cut["t"] = 0
    queue_redraw()

func _apply_intro_enter_flags() -> void:
    # GoInsideWithMom 末尾 + StepOffTruck：隐藏户外妈妈 / 卡车，进入屋内阶段（INTRO_STATE=3）
    if _vm == null:
        return
    _vm.set_var("VAR_LITTLEROOT_INTRO_STATE", 3)
    _vm.set_flag("FLAG_HIDE_LITTLEROOT_TOWN_MOM_OUTSIDE", true)
    var tf := str(_intro_cut.get("hide_truck_flag", ""))
    if tf != "":
        _vm.set_flag(tf, true)
    _vm.set_flag("FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN", false)
    _vm.set_flag("FLAG_HIDE_MAP_NAME_POPUP", false)
    _flags = _vm.flags.duplicate(true)
    _vars = _vm.vars.duplicate(true)

func _tick_intro_cutscene() -> void:
    if _intro_cut.is_empty():
        return
    var t := int(_intro_cut.get("t", 0))
    var ph := str(_intro_cut.get("phase", ""))
    var door: Vector2i = _intro_cut.get("door", Vector2i.ZERO) as Vector2i
    var mom: Dictionary = _intro_cut.get("mom", {}) as Dictionary
    match ph:
        "delay15":
            # delay 15
            if t >= 14:
                _intro_cut["phase"] = "jump"
                _intro_cut["t"] = 1
                _begin_intro_hop()
            else:
                _intro_cut["t"] = t + 1
        "jump":
            # applywaitmovement PLAYER, PlayerStepOffTruck：jump_right + delay_16 × 3
            if t < 16:
                _jump["prog"] = t
                _pprog = t
                _intro_cut["t"] = t + 1
            elif t == 16:
                _ptile = _jump.get("to", _ptile) as Vector2i
                _jump.clear()
                _pmoving = false
                _pprog = 0
                _pdir = DIR_E
                _intro_cut["t"] = t + 1
            elif t < 17 + 48:
                _intro_cut["t"] = t + 1
            else:
                _cut_door_begin_open(door)
                _intro_cut["phase"] = "open1"
                _intro_cut["t"] = 0
        "open1":
            if _cut_tick_door():
                # opendoor → waitdooranim → addobject LOCALID_LITTLEROOT_MOM
                if not mom.is_empty():
                    mom["visible"] = true
                    mom["x"] = door.x
                    mom["y"] = door.y
                    mom["moving"] = false
                    mom["move_prog"] = 0
                    mom["facing"] = DIR_S
                _intro_cut["phase"] = "mom_exit"
                _intro_cut["t"] = 0
            else:
                _intro_cut["t"] = t + 1
        "mom_exit":
            # MomExitHouse: walk_down 1 格
            if t < INTRO_CUT_WALK_FRAMES:
                if not mom.is_empty():
                    _cut_npc_walk(mom, DIR_S, t + 1)
                _intro_cut["t"] = t + 1
            else:
                if not mom.is_empty():
                    _cut_npc_finish_step(mom, DIR_S)
                _cut_door_begin_close(door)
                _intro_cut["phase"] = "close1"
                _intro_cut["t"] = 0
        "close1":
            if _cut_tick_door():
                _intro_cut["phase"] = "delay10"
                _intro_cut["t"] = 0
            else:
                _intro_cut["t"] = t + 1
        "delay10":
            if t >= 9:
                _intro_cut["phase"] = "mom_approach"
                _intro_cut["t"] = 0
            else:
                _intro_cut["t"] = t + 1
        "mom_approach":
            # MomApproachPlayerAtTruck: walk_down 1 格 + walk_in_place_faster_left
            if t < INTRO_CUT_WALK_FRAMES:
                if not mom.is_empty():
                    _cut_npc_walk(mom, DIR_S, t + 1)
                _intro_cut["t"] = t + 1
            elif t == INTRO_CUT_WALK_FRAMES:
                if not mom.is_empty():
                    _cut_npc_finish_step(mom, DIR_S)
                _intro_cut["t"] = t + 1
            elif t < INTRO_CUT_WALK_FRAMES + 8:
                if not mom.is_empty():
                    mom["facing"] = DIR_W
                _intro_cut["t"] = t + 1
            else:
                if not mom.is_empty():
                    mom["facing"] = DIR_W
                _open_intro_dialog()
        "talk":
            pass
        "after_talk":
            # closemessage → MomApproachDoor & PlayerApproachDoor 同时执行
            # delay_16 + delay_8 → mom walk_up / player walk_right → player walk_in_place_faster_up
            if t < 24:
                _intro_cut["t"] = t + 1
            elif t < 24 + INTRO_CUT_WALK_FRAMES:
                var prog := t - 24 + 1
                if not mom.is_empty():
                    _cut_npc_walk(mom, DIR_N, prog)
                _cut_player_walk(DIR_E, prog)
                _intro_cut["t"] = t + 1
            else:
                if not mom.is_empty():
                    _cut_npc_finish_step(mom, DIR_N)
                _cut_player_finish_step(DIR_E)
                _pdir = DIR_N
                _cut_door_begin_open(door)
                _intro_cut["phase"] = "open2"
                _intro_cut["t"] = 0
        "open2":
            if _cut_tick_door():
                _intro_cut["phase"] = "enter"
                _intro_cut["t"] = 0
            else:
                _intro_cut["t"] = t + 1
        "enter":
            # MomEnterHouse: walk_up + set_invisible；PlayerEnterHouse: walk_up × 2
            if t < INTRO_CUT_WALK_FRAMES:
                if not mom.is_empty():
                    _cut_npc_walk(mom, DIR_N, t + 1)
                _cut_player_walk(DIR_N, t + 1)
                _intro_cut["t"] = t + 1
            elif t < INTRO_CUT_WALK_FRAMES * 2:
                if not mom.is_empty():
                    if bool(mom.get("moving", false)):
                        _cut_npc_finish_step(mom, DIR_N)
                    mom["visible"] = false
                if t == INTRO_CUT_WALK_FRAMES:
                    _cut_player_finish_step(DIR_N)
                _cut_player_walk(DIR_N, t - INTRO_CUT_WALK_FRAMES + 1)
                _intro_cut["t"] = t + 1
            else:
                if not mom.is_empty():
                    mom["visible"] = false
                _cut_player_finish_step(DIR_N)
                _apply_intro_enter_flags()
                _cut_door_begin_close(door)
                _intro_cut["phase"] = "close2"
                _intro_cut["t"] = 0
        "close2":
            if _cut_tick_door():
                # setflag hide truck → warpsilent 1F（8,8 / 2,8）→ waitstate → releaseall → end
                var hm := str(_intro_cut.get("house_map", ""))
                var ht: Vector2i = _intro_cut.get("house_tile", Vector2i.ZERO) as Vector2i
                _intro_cut.clear()
                _jump.clear()
                _pmoving = false
                _pprog = 0
                _door_anim.clear()
                _script_active = false
                _apply_vm_warp({"map": "MAP_" + hm, "a": str(ht.x), "b": str(ht.y), "c": str(DIR_N)})
                return
            else:
                _intro_cut["t"] = t + 1
        _:
            pass


# ---- 秘密基地 / 开拓区 / 帐篷 / 解密小屋 / 存档 ----

func _vm_special_enter_secret_base(vm) -> int:
    var sb: Dictionary = _gs["secret_base"] as Dictionary
    sb["map"] = _cur_name
    vm._emit_log({"kind": "info", "text": "进入秘密基地（%s）" % _cur_name})
    return 0


func _vm_special_set_secret_base(vm) -> int:
    var sb: Dictionary = _gs["secret_base"] as Dictionary
    sb["map"] = _cur_name
    sb["id"] = "%s_%s" % [_cur_name, str(sb.get("id", "base"))]
    sb["owner"] = player_name
    vm._emit_log({"kind": "info", "text": "登记秘密基地 %s" % str(sb["id"])})
    return 0


func _vm_special_leave_secret_base(vm) -> int:
    vm._emit_log({"kind": "info", "text": "离开秘密基地"})
    return 0


func _vm_special_mystery_status(vm) -> int:
    vm.mystery_event_status = int(vm.mystery_event_status)
    return 0


func system_secret_base_set(map_name: String, owner: String = "") -> Dictionary:
    var sb: Dictionary = _gs["secret_base"] as Dictionary
    sb["map"] = map_name
    sb["id"] = "%s_base" % map_name
    sb["owner"] = owner if owner != "" else player_name
    return sb.duplicate(true)


func system_secret_base_add_decoration(name: String) -> bool:
    var sb: Dictionary = _gs["secret_base"] as Dictionary
    var decs: Array = sb.get("decorations", []) as Array
    if decs.has(name):
        return false
    decs.append(name)
    sb["decorations"] = decs
    return true


func system_frontier_record(facility: String, won: bool, level_mode: String = "open") -> Dictionary:
    var res := GameSystemsScript.frontier_record(_gs, facility, won, _gs_rng)
    # 原版 Battle Tower（src/battle_tower.c）：连胜超过 55 场（第 56 连胜）时给队伍宝可梦授予缎带；
    # Lv.50 模式 → WINNING_RIBBON，Open 模式 → VICTORY_RIBBON。
    if won and str(facility).to_lower() == "tower" and int(res.get("streak", 0)) > 55:
        var rkey := "WINNING_RIBBON" if level_mode.to_lower() in ["50", "lv50", "level50", "lvl50"] else "VICTORY_RIBBON"
        var awarded := 0
        for mon_v in player_party:
            if mon_v is Dictionary:
                var mon := mon_v as Dictionary
                if bool(mon.get("egg", false)):
                    continue
                if _mon_add_ribbon(mon, rkey):
                    awarded += 1
        res["ribbon"] = rkey if awarded > 0 else ""
        res["ribbons_awarded"] = awarded
        if awarded > 0:
            _sync_party_to_vm()
            _flag_set_raw("FLAG_SYS_RIBBON_GET", true)
            if _vm != null:
                _vm.flags["FLAG_SYS_RIBBON_GET"] = true
            var recs: Dictionary = _gs.get("records", {}) as Dictionary
            recs["tower_" + rkey.to_lower()] = true
            _gs["records"] = recs
    return res


func system_frontier_add_bp(amount: int) -> int:
    return GameSystemsScript.frontier_add_bp(_gs, amount)


func system_frontier_take_bp(amount: int) -> bool:
    return GameSystemsScript.frontier_take_bp(_gs, amount)


func system_tent_battle(tent: String, opponents: Array) -> Dictionary:
    var moves_doc = _read_json("res://data/moves.json")
    var moves_data: Dictionary = moves_doc.get("moves", {}) if moves_doc is Dictionary else {}
    return GameSystemsScript.tent_battle(_gs, tent, player_party.duplicate(true), opponents, moves_data, _gs_pokemon, _gs_rng)


func system_trick_house_complete(level: int) -> Dictionary:
    return GameSystemsScript.trick_house_complete(_gs, level)


func system_trick_house_claim() -> Dictionary:
    return GameSystemsScript.trick_house_claim_reward(_gs)


func is_save_menu_open() -> bool:
    return _save_menu_active

func get_save_menu_state() -> Dictionary:
    return {
        "open": _save_menu_active, "cursor": _save_menu_cursor,
        "result_text": _save_result_text, "result_frames": _save_result_frames,
        "slot": _save_target_slot,
    }

func _can_open_save_menu() -> bool:
    if not _ready_done or _cur_data.is_empty():
        return false
    if _starter_select_active or _tc_open or _pdx_open:
        return false
    if _pv_ui != null and _pv_ui.is_open():
        return false
    if _dialog_open or _script_active or _choice_active or _fade_mode != "none":
        return false
    if not _rock_smash.is_empty() and bool(_rock_smash.get("active", false)):
        return false
    if not _jump.is_empty() and bool(_jump.get("active", false)):
        return false
    return true

## 打开存档确认框（原版 START 菜单 SAVE → “Would you like to save the game?” YES/NO）。
func open_save_menu() -> bool:
    if _save_menu_active or _save_result_frames > 0:
        return false
    if not _can_open_save_menu():
        return false
    _save_menu_active = true
    _save_menu_cursor = 0
    _held_dir = 0
    _pmoving = false
    queue_redraw()
    return true

func save_menu_move(d: int) -> void:
    if not _save_menu_active:
        return
    _save_menu_cursor = wrapi(_save_menu_cursor + d, 0, 2)
    queue_redraw()

## YES（光标 0）→ system_save_game(slot)；NO → 取消。返回存档结果。
func save_menu_confirm() -> Dictionary:
    if not _save_menu_active:
        return {"ok": false, "error": "not_open"}
    if _save_menu_cursor != 0:
        _save_menu_active = false
        queue_redraw()
        return {"ok": false, "error": "cancelled"}
    var res := system_save_game(_save_target_slot, save_menu_path_override)
    _save_menu_active = false
    if bool(res.get("ok", false)):
        _save_result_text = "%s saved the game." % (player_name if player_name != "" else "BRENDAN")
    else:
        _save_result_text = "Save failed: " + str(res.get("error", "error"))
    _save_result_frames = 120
    queue_redraw()
    return res

func save_menu_cancel() -> bool:
    if not _save_menu_active:
        return false
    _save_menu_active = false
    queue_redraw()
    return true

func system_save_time() -> String:
    return GameSystemsScript.play_time_text(_gs)


func _ensure_encryption_key() -> int:
    if _encryption_key == 0:
        _encryption_key = GameSystemsScript.generate_encryption_key()
    return _encryption_key


## 生成存档负载：顶层保留兼容镜像键，同时按原版分区写入 SaveBlock2 / SaveBlock1 /
## PokemonStorage / HallOfFame（字段语义映射；本项目为 JSON 快照，不是 C 结构体字节镜像）。
func _save_build_payload(slot: int) -> Dictionary:
    var systems_copy: Dictionary = _gs.duplicate(true)
    var pdx: Dictionary = (systems_copy.get("pokedex", {}) as Dictionary)
    var pc: Dictionary = (systems_copy.get("pc", {}) as Dictionary)
    var pt: Dictionary = GameSystemsScript.play_time_values(_gs)
    var pt_raw: Dictionary = (_gs.get("play_time", {}) as Dictionary) if (_gs.get("play_time") is Dictionary) else {}
    var party_copy: Array = player_party.duplicate(true)
    var bag_copy: Dictionary = (_vm.bag.duplicate(true) if _vm != null else {})
    var money_now := int(_vm.money) if _vm != null else 3000
    var coins_now := int(_vm.coins) if _vm != null else 0
    var vars_copy: Dictionary = _vars.duplicate(true)
    var flags_copy: Dictionary = _flags.duplicate(true)
    var boxes_copy: Array = (pc.get("boxes", []) as Array).duplicate(true)
    var sb1_systems: Dictionary = systems_copy.duplicate(true)
    sb1_systems.erase("pokedex")
    sb1_systems.erase("pc")
    var records_copy: Dictionary = (systems_copy.get("records", {}) as Dictionary).duplicate(true)
    var vm_pc_items: Dictionary = (_vm.pc_items.duplicate(true) if _vm != null else {})
    var vm_decorations: Dictionary = (_vm.decorations.duplicate(true) if _vm != null else {})
    # 仅当仍停留在导入该 .sav 时的同一张地图，才沿用原版对象事件/模板 + continue_game_warp=false；
    # 否则（新游戏/换图/无原字节）置 continue_game_warp=true，让真实 ROM 用地图头模板重新生成。
    var has_sav_templates := false
    if _sav_object_event_templates is Array:
        has_sav_templates = (_sav_object_event_templates as Array).size() > 0
    elif _sav_object_event_templates is String:
        has_sav_templates = str(_sav_object_event_templates) != ""
    var keep_sav_objects := has_sav_templates and _cur_name == _sav_object_map
    var special_flags := {
        "continue_game_warp": true if not keep_sav_objects else _continue_game_warp,
        "champion_savewarp": _champion_savewarp,
    }
    var save_block2 := {
        "player_name": player_name,
        "player_gender": player_gender,
        "player_trainer_id": player_trainer_id,
        "play_time": {
            "hours": int(pt.get("hours", 0)), "minutes": int(pt.get("minutes", 0)),
            "seconds": int(pt.get("seconds", 0)), "vblanks": int(pt_raw.get("vblanks", 0)),
            "maxed": bool(pt_raw.get("maxed", false)),
        },
        "pokedex": pdx.duplicate(true),
        "frontier": (systems_copy.get("frontier", {}) as Dictionary).duplicate(true),
        "special_save_warp_flags": special_flags,
        "rng_state": str(_gs_rng.state),
        "encryption_key": _ensure_encryption_key(),
    }
    var save_block1 := {
        "map": _cur_name, "x": _ptile.x, "y": _ptile.y, "dir": _pdir,
        "vars": vars_copy, "flags": flags_copy, "party": party_copy,
        "bag": bag_copy, "money": money_now, "coins": coins_now, "starter_choice": starter_choice,
        "pc_items": vm_pc_items, "decorations": vm_decorations,
        "systems": sb1_systems,
        "continue_game_warp": {
            "map": _continue_warp_map, "x": _continue_warp_x, "y": _continue_warp_y,
        },
        "last_heal_location": _last_heal_location,
    }
    # 导入卡带 .sav 的其余 SaveBlock1 区段原样透传；运行期改过背包时对账槽位，
    # 保留未被触碰空槽的 quantity 残留密文语义（未改动时逐字节原样保留）
    for exk in _sav_sb1_extras.keys():
        var eks := str(exk)
        if eks == "bag_slots":
            var bslots: Dictionary = (_sav_sb1_extras[exk] as Dictionary).duplicate(true)
            if bag_copy != _sav_bag_snapshot:
                bslots = SaveBinaryScript.reconcile_bag_slots(bslots, bag_copy)
            save_block1[eks] = bslots
            continue
        var exv = _sav_sb1_extras[exk]
        if exv is Dictionary or exv is Array:
            exv = exv.duplicate(true)
        save_block1[eks] = exv
    if keep_sav_objects:
        if _sav_object_events is Array:
            save_block1["object_events"] = (_sav_object_events as Array).duplicate(true)
        elif _sav_object_events is Dictionary:
            save_block1["object_events"] = (_sav_object_events as Dictionary).duplicate(true)
        elif _sav_object_events is String and str(_sav_object_events) != "":
            save_block1["object_events"] = _sav_object_events
        if _sav_object_event_templates is Array:
            save_block1["object_event_templates"] = (_sav_object_event_templates as Array).duplicate(true)
        elif _sav_object_event_templates is Dictionary:
            save_block1["object_event_templates"] = (_sav_object_event_templates as Dictionary).duplicate(true)
        elif _sav_object_event_templates is String:
            save_block1["object_event_templates"] = _sav_object_event_templates
    var storage_block := {
        "current_box": int(pc.get("current_box", 0)),
        "boxes": boxes_copy,
    }
    var hof_teams: Array = (_gs.get("hall_of_fame", []) as Array).duplicate(true) if (_gs.get("hall_of_fame") is Array) else []
    var hof_block := {
        "records": records_copy,
        "flag_game_clear": bool(_flags.get("FLAG_SYS_GAME_CLEAR", false)),
    }
    if not hof_teams.is_empty():
        hof_block["teams"] = hof_teams
    var payload := {
        "slot": slot, "player_name": player_name, "player_gender": player_gender,
        "map": _cur_name, "x": _ptile.x, "y": _ptile.y, "dir": _pdir,
        "vars": vars_copy, "flags": flags_copy, "party": party_copy,
        "bag": bag_copy, "money": money_now, "coins": coins_now,
        "player_trainer_id": player_trainer_id,
        "play_time": system_save_time(),
        "starter_choice": starter_choice,
        "systems": systems_copy,
        "SaveBlock2": save_block2,
        "SaveBlock1": save_block1,
        "PokemonStorage": storage_block,
        "HallOfFame": hof_block,
    }
    if _sav_trainer_hill_challenge is Dictionary:
        payload["TrainerHillChallenge"] = (_sav_trainer_hill_challenge as Dictionary).duplicate(true)
    if _sav_recorded_battle is Dictionary:
        payload["RecordedBattle"] = (_sav_recorded_battle as Dictionary).duplicate(true)
    return payload


func system_save_game(slot: int = 1, path: String = "") -> Dictionary:
    var p := path if path != "" else GameSystemsScript.save_path(slot)
    var payload := _save_build_payload(slot)
    var res := GameSystemsScript.write_save(p, payload)
    if bool(res.get("ok", false)):
        Engine.set_meta("overworld_gs", _gs.duplicate(true))
        if save_companion_sav:
            var sav_res := _export_companion_sav(p, int(res.get("counter", 1)))
            res["sav_ok"] = bool(sav_res.get("ok", false))
            res["sav_path"] = str(sav_res.get("path", GameSystemsScript.sav_path_for(p)))
            res["sav_error"] = str(sav_res.get("error", ""))
            if bool(sav_res.get("ok", false)):
                res["sav_bytes"] = int(sav_res.get("bytes", 0))
                res["sav_slot"] = int(sav_res.get("slot", 0))
                res["sav_backup_slot"] = int(sav_res.get("backup_slot", 0))
                res["hof_written"] = bool(sav_res.get("hof_written", false))
    return res


## 存档同步写同名原版卡带 .sav：主槽由刚写入的 JSON 文档生成，counter>1 时旧主档
## （.bak）写入另一物理槽，等价于原版双槽轮转（HandleSavingData）。
func _export_companion_sav(json_path: String, counter: int) -> Dictionary:
    var sav_path := GameSystemsScript.sav_path_for(json_path)
    var rdoc := GameSystemsScript.read_save(json_path)
    if not bool(rdoc.get("ok", false)):
        return {"ok": false, "error": "read_failed", "path": sav_path}
    var doc: Dictionary = rdoc["data"] as Dictionary
    var opts := {"counter": maxi(1, counter)}
    if counter > 1:
        var bak_path := json_path + GameSystemsScript.SAVE_BACKUP_SUFFIX
        if FileAccess.file_exists(bak_path):
            var bdoc := GameSystemsScript.read_save(bak_path)
            if bool(bdoc.get("ok", false)):
                opts["backup"] = bdoc["data"] as Dictionary
    var out := GameSystemsScript.write_sav_file(sav_path, doc, opts)
    out["path"] = sav_path
    return out


## 手动导出卡带 .sav：默认读取当前 slot 的 JSON 存档（可指定 json_path / sav_path）；
## 若存在 .bak 上一份存档则一并写入另一物理槽。
func system_export_sav(slot: int = 1, json_path: String = "", sav_path: String = "", opts: Dictionary = {}) -> Dictionary:
    var jp := json_path if json_path != "" else GameSystemsScript.save_path(slot)
    var rdoc := GameSystemsScript.read_save(jp)
    if not bool(rdoc.get("ok", false)):
        return {"ok": false, "error": str(rdoc.get("error", "not_found")), "path": jp}
    var doc: Dictionary = rdoc["data"] as Dictionary
    var sp := sav_path if sav_path != "" else GameSystemsScript.sav_path_for(jp)
    var eopts: Dictionary = opts.duplicate(true)
    if not eopts.has("counter"):
        eopts["counter"] = maxi(1, int(doc.get("counter", 1)))
    if not eopts.has("backup") and int(eopts.get("counter", 1)) > 1:
        var bak_path := jp + GameSystemsScript.SAVE_BACKUP_SUFFIX
        if FileAccess.file_exists(bak_path):
            var bdoc := GameSystemsScript.read_save(bak_path)
            if bool(bdoc.get("ok", false)):
                eopts["backup"] = bdoc["data"] as Dictionary
    var out := GameSystemsScript.write_sav_file(sp, doc, eopts)
    out["source"] = jp
    out["sav_path"] = sp
    return out


## 从原版卡带 .sav 读取并恢复运行态（enter_map=true 时落到存档地图/坐标）。
## 不覆盖已有 JSON 存档；如需同时落成 JSON 槽位用 system_import_sav。
func system_load_sav(sav_path: String, slot: int = 1, enter_map: bool = true) -> Dictionary:
    var imp := GameSystemsScript.read_sav_file(sav_path)
    if not bool(imp.get("ok", false)):
        return imp
    var data: Dictionary = imp["data"] as Dictionary
    var out := _apply_save_document(data, slot, sav_path, false)
    out["source"] = "gba_sav"
    out["counter"] = int(imp.get("counter", 0))
    out["sav_encryption_key"] = int(imp.get("encryption_key", 0))
    out = _apply_continue_warp_if_needed(out)
    var target_map := str(out.get("map", ""))
    if enter_map and target_map != "":
        var mopts := {"run_scripts": true, "dir": int(out.get("dir", DIR_S))}
        var sx := int(out.get("x", -1))
        var sy := int(out.get("y", -1))
        if sx >= 0 and sy >= 0:
            mopts["x"] = sx
            mopts["y"] = sy
        start_map(target_map, mopts)
    return out


## 把原版卡带 .sav 导入为项目 v2 JSON 存档（默认写入 slot 对应 JSON 路径）。
func system_import_sav(sav_path: String, slot: int = 1, json_path: String = "") -> Dictionary:
    var jp := json_path if json_path != "" else GameSystemsScript.save_path(slot)
    var res := GameSystemsScript.import_sav_to_json(sav_path, jp)
    if bool(res.get("ok", false)) and save_companion_sav:
        var sp := GameSystemsScript.sav_path_for(jp)
        if sp != sav_path:
            # 源 .sav 已经是卡带镜像；复制到伴随路径以便主菜单/列表统一识别
            var bytes := FileAccess.get_file_as_bytes(sav_path)
            var f := FileAccess.open(sp, FileAccess.WRITE)
            if f != null:
                f.store_buffer(bytes)
                f.close()
    return res


## 从存档文档恢复全部运行态（兼容 v1 顶层字段与 v2 分区；v2 分区优先）。
func _apply_save_document(data: Dictionary, slot: int, path: String, from_backup: bool = false) -> Dictionary:
    var sb2: Dictionary = {}
    var sb1: Dictionary = {}
    var pst: Dictionary = {}
    if data.get("SaveBlock2") is Dictionary:
        sb2 = data["SaveBlock2"] as Dictionary
    if data.get("SaveBlock1") is Dictionary:
        sb1 = data["SaveBlock1"] as Dictionary
    if data.get("PokemonStorage") is Dictionary:
        pst = data["PokemonStorage"] as Dictionary
    var raw_systems: Dictionary = (data.get("systems", {}) as Dictionary) if (data.get("systems") is Dictionary) else {}
    var sys_src: Dictionary = raw_systems.duplicate(true)
    if sb1.get("systems") is Dictionary:
        sys_src = (sb1["systems"] as Dictionary).duplicate(true)
        if not sys_src.has("pokedex") and raw_systems.get("pokedex") is Dictionary:
            sys_src["pokedex"] = (raw_systems["pokedex"] as Dictionary).duplicate(true)
        if not sys_src.has("pc") and raw_systems.get("pc") is Dictionary:
            sys_src["pc"] = (raw_systems["pc"] as Dictionary).duplicate(true)
    if sb2.get("pokedex") is Dictionary:
        sys_src["pokedex"] = (sb2["pokedex"] as Dictionary).duplicate(true)
    if sb2.get("frontier") is Dictionary:
        sys_src["frontier"] = (sb2["frontier"] as Dictionary).duplicate(true)
    if not pst.is_empty():
        sys_src["pc"] = {
            "current_box": int(pst.get("current_box", 0)),
            "boxes": ((pst.get("boxes", []) as Array) as Array).duplicate(true),
        }
    _gs = GameSystemsScript.normalize_state(sys_src)
    if data.get("HallOfFame") is Dictionary and (data["HallOfFame"] as Dictionary).get("teams") is Array:
        _gs["hall_of_fame"] = ((data["HallOfFame"] as Dictionary)["teams"] as Array).duplicate(true)
    _pdx_bind_gs_maps()
    _pdx_seeded = false
    if sb2.has("rng_state"):
        var rs := int(str(sb2.get("rng_state", "0")))
        if rs != 0:
            _gs_rng.state = rs
    _encryption_key = int(sb2.get("encryption_key", 0)) & 0xFFFFFFFF
    if sb2.has("player_trainer_id"):
        player_trainer_id = int(sb2.get("player_trainer_id", player_trainer_id))
    elif data.has("player_trainer_id"):
        player_trainer_id = int(data["player_trainer_id"])
    tc_trainer_id = player_trainer_id & 0xFFFF
    tc_time_override = false
    tc_caught_override = false
    player_name = str(sb2.get("player_name", data.get("player_name", player_name)))
    player_gender = str(sb2.get("player_gender", data.get("player_gender", player_gender)))
    if sb1.get("vars") is Dictionary:
        _vars = (sb1["vars"] as Dictionary).duplicate(true)
    elif data.get("vars") is Dictionary:
        _vars = (data["vars"] as Dictionary).duplicate(true)
    if sb1.get("flags") is Dictionary:
        _flags = (sb1["flags"] as Dictionary).duplicate(true)
    elif data.get("flags") is Dictionary:
        _flags = (data["flags"] as Dictionary).duplicate(true)
    var party_src: Array = []
    if sb1.get("party") is Array:
        party_src = (sb1["party"] as Array).duplicate(true)
    elif data.get("party") is Array:
        party_src = (data["party"] as Array).duplicate(true)
    if data.get("party") is Array or sb1.get("party") is Array:
        set_player_party(party_src)
    var bag_src: Dictionary = {}
    if sb1.get("bag") is Dictionary:
        bag_src = sb1["bag"] as Dictionary
    elif data.get("bag") is Dictionary:
        bag_src = data["bag"] as Dictionary
    var money_val := int(sb1.get("money", data.get("money", 3000 if _vm == null else _vm.money)))
    var coins_val := int(sb1.get("coins", data.get("coins", 0 if _vm == null else _vm.coins)))
    if data.get("starter_choice") != null or sb1.get("starter_choice") != null:
        starter_choice = int(sb1.get("starter_choice", data.get("starter_choice", -1)))
    var special: Dictionary = {}
    if sb2.get("special_save_warp_flags") is Dictionary:
        special = sb2["special_save_warp_flags"] as Dictionary
    if special.has("champion_savewarp"):
        _champion_savewarp = bool(special.get("champion_savewarp", false))
    else:
        var recs_for_warp: Dictionary = (_gs.get("records", {}) as Dictionary)
        _champion_savewarp = bool(recs_for_warp.get("champion_savewarp", false))
    _continue_game_warp = bool(special.get("continue_game_warp", true))
    _continue_warp_map = ""
    _continue_warp_x = 0
    _continue_warp_y = 0
    if sb1.get("continue_game_warp") is Dictionary:
        var cw_src := sb1["continue_game_warp"] as Dictionary
        _continue_warp_map = str(cw_src.get("map", ""))
        _continue_warp_x = int(cw_src.get("x", 0))
        _continue_warp_y = int(cw_src.get("y", 0))
    _last_heal_location = str(sb1.get("last_heal_location", ""))
    var oe_val = sb1.get("object_events", data.get("object_events", null))
    if oe_val is Array:
        _sav_object_events = (oe_val as Array).duplicate(true)
    elif oe_val is Dictionary:
        _sav_object_events = (oe_val as Dictionary).duplicate(true)
    elif oe_val is String and str(oe_val) != "":
        _sav_object_events = str(oe_val)
    else:
        _sav_object_events = null
    var oet_val = sb1.get("object_event_templates", data.get("object_event_templates", null))
    if oet_val is Array:
        _sav_object_event_templates = (oet_val as Array).duplicate(true)
    elif oet_val is Dictionary:
        _sav_object_event_templates = (oet_val as Dictionary).duplicate(true)
    elif oet_val is String and str(oet_val) != "":
        _sav_object_event_templates = str(oet_val)
    else:
        _sav_object_event_templates = null
    _sav_object_map = str(sb1.get("map", data.get("map", "")))
    _sav_bag_snapshot = bag_src.duplicate(true)
    _sav_sb1_extras = {}
    for exk2 in [
        "map_view", "berry_blender_records", "unused_9c2", "trainer_rematch_step_counter",
        "trainer_rematches", "padding_a2e", "tv_shows", "poke_news", "outbreak",
        "gabby_and_ty", "easy_chat_profile", "easy_chat_battle_start",
        "easy_chat_battle_won", "easy_chat_battle_lost", "mail",
        "unlocked_trendy_sayings", "padding_2e25", "old_man", "dewford_trends",
        "contest_winners", "external_event_data", "external_event_flags",
        "enigma_berry", "mystery_gift", "unused_3598", "ram_script",
        "record_mixing_gift", "lilycove_lady", "registered_texts", "unused_3d5a",
        "walda_phrase", "bag_slots", "game_stats_all", "trainer_hill_times",
        "trainer_hill", "trainer_name_records", "link_battle_records",
        "gift_ribbons", "roamer", "registered_item", "saved_music", "weather",
        "weather_cycle_stage", "flash_level", "map_layout_id",
    ]:
        if sb1.has(exk2):
            var exv2 = sb1[exk2]
            if exv2 is Dictionary or exv2 is Array:
                exv2 = exv2.duplicate(true)
            _sav_sb1_extras[str(exk2)] = exv2
    var thc_val = data.get("TrainerHillChallenge", null)
    _sav_trainer_hill_challenge = (thc_val as Dictionary).duplicate(true) if thc_val is Dictionary else null
    var rb_val = data.get("RecordedBattle", null)
    _sav_recorded_battle = (rb_val as Dictionary).duplicate(true) if rb_val is Dictionary else null
    if _vm != null:
        _vm.player_name = player_name
        _vm.player_gender = player_gender
        _vm.sync_rival_name()
        _vm.player_trainer_id = player_trainer_id
        _vm.money = money_val
        _vm.coins = coins_val
        _vm.party = player_party.duplicate(true)
        _vm.bag.clear()
        for k in bag_src.keys():
            _vm.bag[str(k)] = int(bag_src[k])
        _vm.vars = _vars.duplicate(true)
        _vm.flags = _flags.duplicate(true)
        _vm.pc_items.clear()
        var pci_src = sb1.get("pc_items", data.get("pc_items", {}))
        if pci_src is Dictionary:
            for pk in (pci_src as Dictionary).keys():
                var pq2 := int((pci_src as Dictionary)[pk])
                if pq2 > 0:
                    _vm.pc_items[str(pk)] = pq2
        _vm.decorations.clear()
        var dec_src2 = sb1.get("decorations", data.get("decorations", {}))
        if dec_src2 is Dictionary:
            for dk2 in (dec_src2 as Dictionary).keys():
                _vm.decorations[str(dk2)] = str((dec_src2 as Dictionary)[dk2])
    Engine.set_meta("overworld_gs", _gs.duplicate(true))
    var target_map := str(sb1.get("map", data.get("map", "")))
    var sx := int(sb1.get("x", data.get("x", -1)))
    var sy := int(sb1.get("y", data.get("y", -1)))
    var sdir := int(sb1.get("dir", data.get("dir", DIR_S)))
    return {"ok": true, "slot": int(data.get("slot", slot)), "map": target_map,
        "systems": true, "counter": int(data.get("counter", 0)), "from_backup": from_backup,
        "x": sx, "y": sy, "dir": sdir, "money": money_val, "coins": coins_val}


## 原版 UseContinueGameWarp：读档时若继续游戏 warp 标志置位，则落到 continueGameWarp 指定的地图/坐标，
## 并清除该标志（GameClear 用它把通关后的 CONTINUE 送回自家 2F (4,2)）。
func _apply_continue_warp_if_needed(out: Dictionary) -> Dictionary:
    if _continue_game_warp and _continue_warp_map != "":
        out["stored_map"] = str(out.get("map", ""))
        out["stored_x"] = int(out.get("x", -1))
        out["stored_y"] = int(out.get("y", -1))
        out["map"] = _continue_warp_map
        out["x"] = _continue_warp_x
        out["y"] = _continue_warp_y
        out["dir"] = DIR_S
        out["continue_warp_applied"] = true
        _continue_game_warp = false
        # 消费后清空 continueGameWarp 坐标，避免存档再读时重复传送到旧继续点
        _continue_warp_map = ""
        _continue_warp_x = 0
        _continue_warp_y = 0
    return out


func system_load_game(slot: int = 1, path: String = "", enter_map: bool = true) -> Dictionary:
    var p := path if path != "" else GameSystemsScript.save_path(slot)
    var r: Dictionary = {}
    if p.to_lower().ends_with(".sav"):
        r = GameSystemsScript.read_sav_file(p)
    else:
        r = GameSystemsScript.read_save(p)
        if not bool(r.get("ok", false)):
            # JSON 主/备均不可用 → 回退同名原版卡带 .sav（仍保留错误信息供汇报）
            var sp := GameSystemsScript.sav_path_for(p)
            if FileAccess.file_exists(sp):
                var sr := GameSystemsScript.read_sav_file(sp)
                if bool(sr.get("ok", false)):
                    sr["fallback_error"] = str(r.get("error", ""))
                    sr["from_sav"] = true
                    r = sr
    if not bool(r.get("ok", false)):
        return r
    var data: Dictionary = r["data"] as Dictionary
    var from_bak := bool(r.get("from_backup", false))
    var out := _apply_save_document(data, slot, p, from_bak)
    if bool(r.get("from_sav", false)):
        out["from_sav"] = true
    if r.has("counter"):
        out["counter"] = int(r.get("counter", 0))
    out = _apply_continue_warp_if_needed(out)
    var target_map := str(out.get("map", ""))
    if enter_map and target_map != "":
        var opts := {"run_scripts": true, "dir": int(out.get("dir", DIR_S))}
        var sx := int(out.get("x", -1))
        var sy := int(out.get("y", -1))
        if sx >= 0 and sy >= 0:
            opts["x"] = sx
            opts["y"] = sy
        start_map(target_map, opts)
    return out


func system_list_saves(dir_path: String = "") -> Array:
    return GameSystemsScript.list_saves(dir_path)


func system_delete_save(slot: int = 1, path: String = "") -> bool:
    var p := path if path != "" else GameSystemsScript.save_path(slot)
    return GameSystemsScript.delete_save(p)


# ---------------------------------------------------------------------------
# 初始宝可梦（Route101 的 Birch 背包 → special ChooseStarter；原版 src/starter_choose.c）
#   原版选完后立刻进入第一战（野生 ZIGZAGOON Lv.2，BATTLE_TYPE_FIRST_BATTLE），战后回到脚本继续并传送回研究所。
#   本项目：选择层（三选一）→ 发放 Lv.5 御三家并写 VAR_STARTER_MON → 脚本对话结束前自动进入第一战 → 战后 warp 回研究所。
# ---------------------------------------------------------------------------

const STARTER_SPECIES: Array[String] = ["TREECKO", "TORCHIC", "MUDKIP"]
const STARTER_TYPE_LABELS: Array[String] = ["GRASS", "FIRE", "WATER"]

func _needs_starter_select(script: String) -> bool:
    if starter_choice >= 0:
        return false
    if bool(_flags.get("FLAG_SYS_POKEMON_GET", false)):
        return false
    return script == "Route101_EventScript_BirchsBag" or script.ends_with("_EventScript_BirchsBag")

func is_starter_select_open() -> bool:
    return _starter_select_active

func starter_select_index() -> int:
    return _starter_select_idx

func starter_select_move(delta: int) -> void:
    if not _starter_select_active:
        return
    _starter_select_idx = posmod(_starter_select_idx + delta, STARTER_SPECIES.size())
    queue_redraw()

func starter_select_set(idx: int) -> void:
    if not _starter_select_active:
        return
    _starter_select_idx = clampi(idx, 0, STARTER_SPECIES.size() - 1)
    queue_redraw()

func starter_select_confirm() -> bool:
    if not _starter_select_active:
        return false
    starter_choice = _starter_select_idx
    _starter_select_active = false
    var lbl := _starter_pending_script
    var npc := _starter_pending_npc
    _starter_pending_script = ""
    _starter_pending_npc = {}
    queue_redraw()
    if lbl != "":
        _begin_script(lbl, "object", npc)
    return true

func starter_select_cancel() -> bool:
    if not _starter_select_active:
        return false
    _starter_select_active = false
    _starter_pending_script = ""
    _starter_pending_npc = {}
    queue_redraw()
    return true

func _draw_starter_select() -> void:
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0.05, 0.09, 0.18, 1.0))
    var box := Rect2(14, 12, 212, 136)
    _draw_border(box)
    _gba_draw_text(Vector2(28, 20), "CHOOSE YOUR FIRST POKeMON!", C_TEXT)
    var cols := [Color(0.18, 0.58, 0.26), Color(0.84, 0.30, 0.16), Color(0.16, 0.44, 0.80)]
    for i in range(STARTER_SPECIES.size()):
        var y := 42 + i * 26
        var sel := i == _starter_select_idx
        if sel:
            draw_rect(Rect2(26, y - 3, 188, 21), Color(0.80, 0.88, 1.0, 1.0))
            _gba_draw_text(Vector2(30, y), ">", C_TEXT)
        draw_rect(Rect2(42, y + 3, 9, 9), cols[i])
        _gba_draw_text(Vector2(58, y), "%s" % str(STARTER_SPECIES[i]), C_TEXT)
        _gba_draw_text(Vector2(132, y), "Lv.5 %s" % str(STARTER_TYPE_LABELS[i]), C_TEXT)
    _gba_draw_text(Vector2(28, 128), "Z: OK     X: BACK", Color(0.34, 0.42, 0.58))

## Route101 的 BirchsBag 脚本触发：写 VAR_STARTER_MON、把 Lv.5 初始宝可梦加入队伍并同步给 VM。
func _vm_special_choose_starter(vm) -> int:
    var idx := starter_choice
    if idx < 0:
        idx = 0
    idx = clampi(idx, 0, STARTER_SPECIES.size() - 1)
    starter_choice = idx
    var sp := str(STARTER_SPECIES[idx])
    vm.set_var("VAR_STARTER_MON", idx)
    _vars["VAR_STARTER_MON"] = idx
    var has_starter := false
    for p_v in player_party:
        if p_v is Dictionary and bool((p_v as Dictionary).get("is_starter", false)):
            has_starter = true
            break
    if not has_starter:
        var mon := {"species": sp, "level": 5, "item": "NONE", "nickname": "", "is_starter": true}
        GameSystemsScript.ensure_mon_identity(mon, _gs_rng, player_trainer_id)
        player_party.append(mon)
        _pdx_ensure_data()
        _pdx_mark_owned_key(sp)
    _sync_party_to_vm()
    vm.aux_state["starter_species"] = sp
    vm.aux_state["starter_given"] = true
    # 原版 CB2_GiveStarter 后立刻进入第一战（野生 ZIGZAGOON Lv.2）；真实场景流程在脚本结束时切入战斗
    vm.aux_state["first_battle"] = "ZIGZAGOON"
    vm._emit_log({"kind": "party", "text": "获得了 %s（Lv.5）" % sp, "species": sp, "level": 5})
    return idx


# ---------------------------------------------------------------------------
# e-Reader 卡片训练家（简化流程：64 张卡数据内置在 data/ecard_trainers.json，不走 eReader 硬件 / 刷卡动画）
#   原版流程：扫描卡片 → 索多岛神秘事件屋（ValidateEReaderTrainer 有效访客）→ 老人对话 → 3 对 3 →
#             地下 B1F 自动触发 DoSpecialTrainerBattle（SPECIAL_BATTLE_EREADER）→ 战后回到 1F。
#   卡片 6 只宝可梦按扫描顺序取 3 只（party_first = 后 3 只，party_second = 前 3 只），等级 = 玩家最高等级。
# ---------------------------------------------------------------------------

const ECARD_MAX_SCAN := 8
const ECARD_EREADER_SPECIAL := 2

func _ecard_scanned_ids() -> Array:
    return ((_gs["ecard"] as Dictionary).get("scanned", []) as Array)

func _ecard_current_card() -> Dictionary:
    return GameSystemsScript.ecard_visiting_card(_gs, _ecard_cards)

func _ecard_battle_level() -> int:
    var lv := 1
    for p_v in player_party:
        if p_v is Dictionary:
            lv = maxi(lv, int((p_v as Dictionary).get("level", 1)))
    return clampi(lv, 1, 100)

func _ecard_battle_party(card: Dictionary, level: int, order: String = "second") -> Array:
    var src: Array = GameSystemsScript.ecard_party(card, level, order)
    var out: Array = []
    for m_v in src:
        if not (m_v is Dictionary):
            continue
        var m := m_v as Dictionary
        var mvs: Array = []
        for mv in (m.get("moves", []) as Array):
            var mid := str(mv).to_upper()
            if mid != "" and mid != "NONE":
                mvs.append(mid)
        out.append({
            "species": str(m.get("species", "")).to_upper(), "level": int(m.get("level", level)),
            "item": str(m.get("item", "NONE")).to_upper(),
            "ivs": {"hp": 31, "attack": 31, "defense": 31, "sp_attack": 31, "sp_defense": 31, "speed": 31},
            "moves": mvs,
        })
    return out

func _ecard_pic_class(cls: String) -> String:
    match cls:
        "POKÉFAN": return "POKEFAN"
        "POKÉMON_BREEDER": return "PKMN_BREEDER"
        "POKÉMON_RANGER": return "PKMN_RANGER"
        "TUBER": return "TUBER_M"
    return cls

func _ecard_trainer_record(card: Dictionary, level: int, order: String = "second") -> Dictionary:
    return {
        "id": "EREADER", "name": str(card.get("trainer_name", "TRAINER")),
        "class": _ecard_pic_class(str(card.get("class", "EXPERT"))),
        "class_name": str(card.get("class_name", "TRAINER")),
        "ecard": true, "card": int(card.get("card", 0)), "card_id": str(card.get("card_id", "")),
        "items": [], "party": _ecard_battle_party(card, level, order),
    }

func _ecard_gfx_for_class(cls: String) -> String:
    var map := {
        "TRIATHLETE": "RUNNING_TRIATHLETE_M", "POKÉMON_BREEDER": "WOMAN_2", "COOLTRAINER": "EXPERT_M",
        "POKÉFAN": "POKEFAN_M", "PSYCHIC": "PSYCHIC_M", "EXPERT": "EXPERT_M", "TUBER": "TUBER_M",
        "POKÉMON_RANGER": "CAMPER", "BLACK_BELT": "BLACK_BELT", "NINJA_BOY": "NINJA_BOY",
        "SCHOOL_KID": "SCHOOL_KID_M", "YOUNGSTER": "YOUNGSTER", "HEX_MANIAC": "HEX_MANIAC",
        "BEAUTY": "BEAUTY", "PARASOL_LADY": "WOMAN_1", "RICH_BOY": "RICH_BOY", "GENTLEMAN": "GENTLEMAN",
        "LADY": "WOMAN_2", "BATTLE_GIRL": "GIRL_1", "DRAGON_TAMER": "MAN_2", "POKÉMANIAC": "MANIAC",
        "LASS": "LASS", "AROMA_LADY": "WOMAN_3", "SAILOR": "SAILOR", "PICNICKER": "PICNICKER",
        "HIKER": "HIKER", "CAMPER": "CAMPER", "GUITARIST": "MAN_4", "BUG_CATCHER": "BUG_CATCHER",
        "COLLECTOR": "MAN_5", "KINDLER": "MAN_1", "RUIN_MANIAC": "HIKER", "BIRD_KEEPER": "MAN_3",
    }
    var g := str(map.get(cls, "EXPERT_M"))
    if not _gfx_ids.has(g):
        g = "EXPERT_M"
    return g

func _ecard_greeting(card: Dictionary) -> String:
    if card.is_empty():
        return "I've been waiting for a tough TRAINER like you.\\pLet's have a battle!"
    var nm := str(card.get("trainer_name", "TRAINER"))
    var cls := str(card.get("class_name", "TRAINER")).to_upper()
    return "I'm %s, the %s.\\pI've been waiting for a TRAINER like you.\\lLet's have a good battle!" % [nm, cls]

func _ecard_farewell(outcome: String) -> String:
    match outcome:
        "win": return "That was a great battle!\\pYou really know how to raise POKeMON.\\lLet's battle again sometime!"
        "lose": return "Too bad...\\pBut it was a good battle.\\lTrain harder and challenge me again!"
        "draw": return "What a battle!\\pNeither of us gave an inch.\\lLet's settle it another time!"
    return "That was a good battle!"

func _ecard_last_outcome_code(outcome: String) -> int:
    match outcome:
        "win": return 1      # B_OUTCOME_WON
        "lose": return 2     # B_OUTCOME_LOST
        "draw": return 3     # B_OUTCOME_DREW
        "run", "abort": return 4  # B_OUTCOME_RAN
        "caught": return 7   # B_OUTCOME_CAUGHT
    return 2

func _record_ecard_battle(br: Dictionary) -> void:
    var ec: Dictionary = _gs["ecard"] as Dictionary
    ec["battles"] = int(ec.get("battles", 0)) + 1
    ec["turns"] = int(ec.get("turns", 0)) + int(br.get("turns", 0))
    if str(br.get("outcome", "")) == "win":
        ec["wins"] = int(ec.get("wins", 0)) + 1
    Engine.set_meta("overworld_gs", _gs.duplicate(true))

func _vm_special_validate_ereader_trainer(vm) -> int:
    # 原版：结果 0(FALSE) = 存在有效访客；1(TRUE) = 无访客 / 校验失败
    return 0 if not _ecard_current_card().is_empty() else 1

func _vm_special_buffer_ereader_name(vm) -> int:
    var c := _ecard_current_card()
    vm._buffer_string("STR_VAR_1", str(c.get("trainer_name", "TRAINER")) if not c.is_empty() else "TRAINER")
    return 0

func _vm_special_copy_ereader_greeting(vm) -> int:
    vm.runtime_text = _ecard_greeting(_ecard_current_card())
    return 0

func _vm_special_ereader_gfx_id(vm) -> int:
    var c := _ecard_current_card()
    var key := "EXPERT_M"
    if not c.is_empty():
        key = _ecard_gfx_for_class(str(c.get("class", "")))
    var gid := int(_gfx_ids.get(key, 0))
    vm.set_var("VAR_OBJ_GFX_ID_0", gid)
    _vars["VAR_OBJ_GFX_ID_0"] = gid
    return 0

func _vm_cmd_check_visit_trainer(vm, c: Array) -> void:
    # frontier_checkvisittrainer：0 = 存在有效访客（会布置老人与地下室入口），1 = 无访客
    var res := 0 if not _ecard_current_card().is_empty() else 1
    vm.set_var("VAR_RESULT", res)
    _vars["VAR_RESULT"] = res

func _vm_cmd_trainerhill_using_ereader(vm, c: Array) -> void:
    # trainerhill_getusingereader：已扫描 e 卡时按 e 卡模式（1），否则与原版一致返回 0
    var res := 1 if not (GameSystemsScript.ecard_scanned_cards(_gs, _ecard_cards) as Array).is_empty() else 0
    vm.set_var("VAR_RESULT", res)
    _vars["VAR_RESULT"] = res

func _vm_special_show_field_message(vm) -> int:
    # ShowFieldMessageStringVar4：把 gStringVar4 作为对话框信息显示（原版等待按键由 waitmessage / waitbuttonpress 完成）
    var txt := str(vm.runtime_text)
    if txt.strip_edges() == "":
        txt = "..."
    vm._emit_say_raw(txt, "dialog")
    return 0

func _vm_special_save_player_party(vm) -> int:
    vm.aux_state["saved_party"] = vm.party.duplicate(true)
    return 0

func _vm_special_load_player_party(vm) -> int:
    var sp = vm.aux_state.get("saved_party", null)
    if sp is Array and not (sp as Array).is_empty():
        vm.party = (sp as Array).duplicate(true)
        player_party = (vm.party as Array).duplicate(true)
    return 0

func _vm_special_choose_half_party(vm) -> int:
    # 3 对 3 选队（简化：取队伍前 3 只）；没有宝可梦时返回 0 表示取消
    if (vm.party as Array).is_empty():
        return 0
    var n := mini(3, (vm.party as Array).size())
    vm.aux_state["half_party"] = (vm.party as Array).slice(0, n).duplicate(true)
    return 1

func _vm_special_reduce_party(vm) -> int:
    var hp = vm.aux_state.get("half_party", null)
    if hp is Array and not (hp as Array).is_empty():
        vm.party = (hp as Array).duplicate(true)
    elif (vm.party as Array).size() > 3:
        vm.party = (vm.party as Array).slice(0, 3)
    player_party = (vm.party as Array).duplicate(true)
    return 0

func _battle_resume_snapshot(vm, kind: String, extra: Dictionary = {}) -> Dictionary:
    var snap: Dictionary = vm.snapshot()
    snap["log"] = []
    snap["trace"] = []
    snap["special_calls"] = []
    snap["stub_calls"] = []
    snap["handled_ops"] = {}
    var out := {"kind": kind, "snapshot": snap, "label": str(vm.current_label)}
    for k in extra.keys():
        out[k] = extra[k]
    return out

## DoSpecialTrainerBattle：SPECIAL_BATTLE_EREADER(2) 时以当前访客卡片组建训练家队伍，
## 暂停 VM 并记录断点，由 _finish_script 切入战斗场景；战后从下一条指令（call_if_eq VAR_RESULT …）继续。
func _vm_special_do_special_trainer_battle(vm) -> int:
    var stype := int(vm.get_var("VAR_0x8004"))
    if stype != ECARD_EREADER_SPECIAL:
        return 0
    var card := _ecard_current_card()
    if card.is_empty():
        return 0
    var lv := _ecard_battle_level()
    var rec := _ecard_trainer_record(card, lv)
    if (rec.get("party", []) as Array).is_empty():
        return 0
    _pending_trainer_battle = {
        "trainer_id": "EREADER", "name": str(card.get("trainer_name", "TRAINER")),
        "class_name": str(card.get("class_name", "")),
        "party": (rec["party"] as Array).duplicate(true), "trainer_record": rec,
    }
    _battle_resume = _battle_resume_snapshot(vm, "ecard", {"card_id": str(card.get("card_id", ""))})
    vm.status = "paused"
    vm.end_reason = "battle"
    vm._emit_log({"kind": "info", "text": "e 卡训练家 %s（%s）发起对战，等级 %d" % [
        str(card.get("trainer_name", "")), str(card.get("class_name", "")), lv]})
    return 0

## 战斗结束回到主世界后恢复战前脚本：写入战斗结果并继续执行后续指令（分支对话 / 传送等）。
func _resume_battle_script(res: Dictionary, br: Dictionary) -> void:
    if _vm == null:
        return
    var snap_v = res.get("snapshot", {})
    if not (snap_v is Dictionary) or (snap_v as Dictionary).is_empty():
        return
    _vm.restore(snap_v as Dictionary)
    _vm.log.clear()
    _vm.trace.clear()
    _vm.special_calls.clear()
    _vm.stub_calls.clear()
    _vm.handled_ops.clear()
    _vm.pending_input = {}
    _vm.input_options = []
    _vm.status = "paused"
    _vm.end_reason = ""
    var oc := str(br.get("outcome", ""))
    var b_out := _ecard_last_outcome_code(oc)
    _vm.vars["VAR_RESULT"] = b_out
    _vm.last_battle_outcome = b_out
    _vars["VAR_RESULT"] = b_out
    _vm.party = player_party.duplicate(true)
    if str(res.get("kind", "")) == "ecard":
        _vm.runtime_text = _ecard_farewell(oc)
    _vars = _vm.vars.duplicate(true)
    _flags = _vm.flags.duplicate(true)
    _script_active = true
    _script_kind = "map"
    _script_label = str(res.get("label", ""))
    _dialog_open = false
    _dialog_page_idx = 0
    _dialog_pages.clear()
    _choice_active = false
    _log_cursor = 0
    _run_vm_session()

func system_ecard_list() -> Array:
    var out: Array = []
    var scanned := _ecard_scanned_ids()
    for c_v in _ecard_cards:
        if c_v is Dictionary:
            out.append(GameSystemsScript.ecard_summary(c_v as Dictionary, scanned))
    return out

func system_ecard_card(ref) -> Dictionary:
    var c := GameSystemsScript.ecard_find(_ecard_cards, ref)
    if c.is_empty():
        return {}
    return GameSystemsScript.ecard_summary(c, _ecard_scanned_ids())

func system_ecard_scan(ref) -> Dictionary:
    var res := GameSystemsScript.ecard_scan(_gs, _ecard_cards, ref)
    if bool(res.get("ok", false)):
        Engine.set_meta("overworld_gs", _gs.duplicate(true))
    return res

func system_ecard_clear() -> void:
    GameSystemsScript.ecard_clear(_gs)
    Engine.set_meta("overworld_gs", _gs.duplicate(true))

func system_ecard_scanned() -> Array:
    var out: Array = []
    var scanned := _ecard_scanned_ids()
    for c_v in GameSystemsScript.ecard_scanned_cards(_gs, _ecard_cards):
        if c_v is Dictionary:
            out.append(GameSystemsScript.ecard_summary(c_v as Dictionary, scanned))
    return out

func system_ecard_visiting() -> Dictionary:
    var c := _ecard_current_card()
    if c.is_empty():
        return {}
    return GameSystemsScript.ecard_summary(c, _ecard_scanned_ids())

## 直接以某张 e 卡发起一场对战（简化流程，可跳过神秘事件屋；不指定 ref 时使用当前访客卡）。
## 测试模式下返回构造好的 encounter；真实流程（change_scene_on_close）则切入战斗场景。
func system_ecard_battle(ref = "", opts: Dictionary = {}) -> Dictionary:
    if ref != null and str(ref) != "":
        var sc := GameSystemsScript.ecard_scan(_gs, _ecard_cards, ref)
        if not bool(sc.get("ok", false)):
            return {"ok": false, "error": "unknown_card"}
        Engine.set_meta("overworld_gs", _gs.duplicate(true))
    var card := _ecard_current_card()
    if card.is_empty():
        return {"ok": false, "error": "no_card"}
    var lv := int(opts.get("level", 0))
    if lv <= 0:
        lv = _ecard_battle_level()
    lv = clampi(lv, 1, 100)
    var order := str(opts.get("order", "second"))
    var rec := _ecard_trainer_record(card, lv, order)
    var res := {
        "ok": true, "card": GameSystemsScript.ecard_summary(card, _ecard_scanned_ids()),
        "card_id": str(card.get("card_id", "")), "trainer_id": "EREADER",
        "trainer_name": str(card.get("trainer_name", "")), "class_name": str(card.get("class_name", "")),
        "level": lv, "order": "first" if order == "first" else "second",
        "party": (rec["party"] as Array).duplicate(true), "trainer_record": rec,
    }
    _pending_trainer_battle = {
        "trainer_id": "EREADER", "name": str(card.get("trainer_name", "TRAINER")),
        "class_name": str(card.get("class_name", "")),
        "party": (rec["party"] as Array).duplicate(true), "trainer_record": rec,
    }
    if change_scene_on_close:
        res["encounter"] = _build_battle_encounter("trainer")
        _battle_resume = {}
        _enter_battle("trainer")
    else:
        res["encounter"] = _build_battle_encounter("trainer")
    return res


# ---------------------------------------------------------------------------
# 联机对战（简化流程：以本地第二位玩家存档/队伍完成一场完整单打或双打对战）
#   胜负写入双方 records.link_wins / link_losses / link_battles，并同步训练家卡背面的 LINK BATTLES W/L。
# ---------------------------------------------------------------------------

var _link_mode: String = "single"

## 本地模拟的第二位玩家：默认存档 + Lv.50 队伍（3 只，可用于单打；双打取前 2 只）
func system_link_default_opponent() -> Dictionary:
    var gs_b := GameSystemsScript.default_state()
    gs_b["player_name"] = "MAY"
    var party: Array = [
        {"species": "SWELLOW", "level": 50, "item": "NONE", "moves": ["AERIAL_ACE", "RETURN", "STEEL_WING", "QUICK_ATTACK"]},
        {"species": "MANECTRIC", "level": 50, "item": "NONE", "moves": ["THUNDERBOLT", "FLAMETHROWER", "QUICK_ATTACK", "BITE"]},
        {"species": "BRELOOM", "level": 50, "item": "NONE", "moves": ["SPORE", "MACH_PUNCH", "LEECH_SEED", "SLUDGE_BOMB"]},
    ]
    return {"gs": gs_b, "party": party}

## 单打 / 双打联机对战（opts.mode = "single" / "double"，opts.seed、opts.max_turns 可选）
func system_link_battle(other_gs: Dictionary, their_party: Array, opts: Dictionary = {}) -> Dictionary:
    var res := GameSystemsScript.link_battle(_gs, player_party, other_gs, their_party, _gs_moves, _gs_pokemon, opts)
    if bool(res.get("ok", false)):
        var w := str(res.get("winner", ""))
        if w == "a":
            tc_link_wins += 1
        elif w == "b":
            tc_link_losses += 1
        Engine.set_meta("overworld_gs", _gs.duplicate(true))
        if _vm != null:
            var who := "你获胜" if w == "a" else ("对手获胜" if w == "b" else "平局")
            _vm._emit_log({"kind": "info", "text": "联机对战（%s）：%s，共 %d 回合" % [
                str(res.get("mode", "single")), who, (res.get("rounds", []) as Array).size()]})
        res["trainer_card"] = {"link_wins": tc_link_wins, "link_losses": tc_link_losses}
    return res

## 与默认对手的联机对战（快速入口）
func system_link_battle_default(opts: Dictionary = {}) -> Dictionary:
    var opp := system_link_default_opponent()
    return system_link_battle(opp["gs"] as Dictionary, opp["party"] as Array, opts)

## 记录一场已完成的对战结果到训练家卡（供外部/测试直接写入）
func system_link_record_result(won: bool, draw: bool = false) -> void:
    if draw:
        return
    if won:
        tc_link_wins += 1
    else:
        tc_link_losses += 1


# ---- 联机俱乐部 special（Cable Club：TryBattleLinkup / TryTradeLinkup / CloseLink 等）----

func _vm_special_try_battle_linkup(vm) -> int:
    # 有线：VAR_0x8004 = USING_SINGLE_BATTLE(1) / USING_DOUBLE_BATTLE(2) / USING_MULTI_BATTLE(5)
    var mode_v := int(vm.get_var("VAR_0x8004"))
    _link_mode = "double" if mode_v == 2 else "single"
    if mode_v == 5:
        # 4 人混战：无本地第三、四名玩家
        return 5  # LINKUP_WRONG_NUM_PLAYERS
    if (player_party as Array).is_empty():
        return 5  # LINKUP_FAILED
    if _link_mode == "double" and (player_party as Array).size() < 2:
        return 5
    vm.aux_state["link_battle_pending"] = {"mode": _link_mode, "seed": 12345}
    vm._emit_log({"kind": "info", "text": "联机对战已建立连接（本地模拟对手，%s）" % _link_mode})
    return 1  # LINKUP_SUCCESS

func _vm_special_try_trade_linkup(vm) -> int:
    # 本地模拟联机交换（原版进入 Trade Center）；返回 LINKUP_SUCCESS
    vm.aux_state["link_trade_pending"] = true
    return 1

func _vm_special_has_two_mons(vm) -> int:
    var usable := 0
    for p_v in (vm.party as Array):
        if p_v is Dictionary and not bool((p_v as Dictionary).get("egg", false)):
            usable += 1
    if usable >= 2:
        return 0  # PLAYER_HAS_TWO_USABLE_MONS
    return 1 if usable == 1 else 2  # PLAYER_HAS_ONE_MON / PLAYER_HAS_ONE_USABLE_MON

func _vm_special_close_link(vm) -> int:
    vm.aux_state["link_battle_pending"] = null
    vm.aux_state.erase("link_battle_pending")
    return 0

func _vm_special_load_player_bag(vm) -> int:
    return 0

func _vm_special_save_game(vm) -> int:
    # 原版 SaveGame：保存进度并返回 TRUE；联机俱乐部 / 事件屋对战前会调用
    var res := system_save_game(1)
    var ok := bool(res.get("ok", false))
    vm._emit_log({"kind": "info", "text": "保存游戏%s" % ("成功" if ok else "失败")})
    return 1 if ok else 0


# ---- 二周目 / 通关 / 全国图鉴 / 特殊缎带 ----

func _mon_add_ribbon(mon: Dictionary, ribbon_key: String) -> bool:
    var ribs = mon.get("ribbons", [])
    var arr: Array = []
    if ribs is Array:
        arr = (ribs as Array).duplicate()
    if arr.has(ribbon_key):
        return false
    arr.append(ribbon_key)
    mon["ribbons"] = arr
    return true


## 原版 GameClear（src/post_battle_event_funcs.c）：回复队伍、置 FLAG_SYS_GAME_CLEAR、给队伍未持有冠军缎带的宝可梦授予 CHAMPION_RIBBON。
func _vm_special_game_clear(vm) -> int:
    for mon_v in player_party:
        if mon_v is Dictionary:
            var mon := mon_v as Dictionary
            mon.erase("hp")
            mon.erase("status")
    vm.party = player_party.duplicate(true)
    var ribbon_got := false
    for mon_v in player_party:
        if not (mon_v is Dictionary):
            continue
        var mon := mon_v as Dictionary
        if bool(mon.get("egg", false)):
            continue
        if str(mon.get("species", "")) == "":
            continue
        if _mon_add_ribbon(mon, "CHAMPION_RIBBON"):
            ribbon_got = true
    _sync_party_to_vm()
    var first_clear := not _flag_is_set("FLAG_SYS_GAME_CLEAR")
    _flag_set_raw("FLAG_SYS_GAME_CLEAR", true)
    if _vm != null:
        _vm.flags["FLAG_SYS_GAME_CLEAR"] = true
    if ribbon_got:
        _flag_set_raw("FLAG_SYS_RIBBON_GET", true)
    if _flags != null:
        _flags["FLAG_SYS_GAME_CLEAR"] = true
    var recs: Dictionary = _gs.get("records", {}) as Dictionary
    recs["game_clear"] = true
    recs["game_clear_count"] = int(recs.get("game_clear_count", 0)) + (1 if first_clear else 0)
    if ribbon_got:
        recs["champion_ribbons"] = int(recs.get("champion_ribbons", 0)) + 1
    _gs["records"] = recs
    # 原版 Task_Hof_InitTeamSaveData：追加当前队伍到殿堂队伍列表（最多 50 队，满则移最旧）
    var hof_teams: Array = (_gs.get("hall_of_fame", []) as Array).duplicate(true) if (_gs.get("hall_of_fame") is Array) else []
    var hof_team: Array = []
    for mon_v in player_party:
        if not (mon_v is Dictionary):
            continue
        var hmon := mon_v as Dictionary
        var hsp := str(hmon.get("species", ""))
        if hsp == "":
            continue
        hof_team.append({
            "tid": int(hmon.get("ot_id", player_trainer_id)),
            "personality": int(hmon.get("personality", 0)),
            "species": hsp, "level": int(hmon.get("level", 1)),
            "nickname": str(hmon.get("nickname", hsp)),
        })
    if not hof_team.is_empty():
        hof_teams.append(hof_team)
        while hof_teams.size() > 50:
            hof_teams.pop_front()
        _gs["hall_of_fame"] = hof_teams
    _vm._emit_log({"kind": "info", "text": "GAME CLEAR：冠军殿堂记录完成（FLAG_SYS_GAME_CLEAR=1%s）" % ("，队伍获得 CHAMPION_RIBBON" if ribbon_got else "")})
    # 原版 GameClear：SetContinueGameWarpStatus + 按性别 SetContinueGameWarpToHealLocation(自家 2F)，
    # 通关后 CONTINUE 直接回到主角家 2F (4,2)，再从 2F 楼梯下楼触发 ReadyReceiveSSTicket 的 Lati 事件。
    _continue_game_warp = true
    _continue_warp_map = "LittlerootTown_BrendansHouse_2F" if player_gender == "MALE" else "LittlerootTown_MaysHouse_2F"
    _continue_warp_x = 4
    _continue_warp_y = 2
    _vm._emit_log({"kind": "info", "text": "继续游戏重生点：%s (4,2)" % _continue_warp_map})
    # 原版 HallOfFame 在展示后保存（TrySavingData(SAVE_HALL_OF_FAME)）；真实运行链路同步写通关存档。
    if change_scene_on_close and auto_save_on_hof:
        var hres := system_save_game(1, save_auto_path_override)
        _vm._emit_log({"kind": "info", "text": "殿堂通关存档%s（counter=%d）" % ["成功" if bool(hres.get("ok", false)) else "失败", int(hres.get("counter", 0))]})
    return 0


func _vm_special_set_champion_savewarp(vm) -> int:
    _champion_savewarp = true
    var recs: Dictionary = _gs.get("records", {}) as Dictionary
    recs["champion_savewarp"] = true
    _gs["records"] = recs
    _vm._emit_log({"kind": "info", "text": "冠军存档点已设置（SetChampionSaveWarp）"})
    return 0


func _vm_special_enable_national_dex(vm) -> int:
    _flag_set_raw("FLAG_SYS_NATIONAL_DEX", true)
    if _vm != null:
        _vm.flags["FLAG_SYS_NATIONAL_DEX"] = true
        _vm.vars["VAR_NATIONAL_DEX"] = 0x302
    _flags["FLAG_SYS_NATIONAL_DEX"] = true
    _vars["VAR_NATIONAL_DEX"] = 0x302
    _pdx_ensure_data()
    _pdx_mode = 1
    _pdx_order = 0
    _vm._emit_log({"kind": "info", "text": "全国图鉴已升级（FLAG_SYS_NATIONAL_DEX=1，VAR_NATIONAL_DEX=0x302）"})
    return 0


func _vm_special_noop(_vm) -> int:
    return 0


func _vm_special_access_hof_pc(vm) -> int:
    vm.aux_state["hall_of_fame_pc"] = true
    vm._emit_log({"kind": "info", "text": "查看冠军殿堂 PC 记录"})
    return 0


func _vm_special_lead_mon_has_effort_ribbon(_vm) -> int:
    var lead := _lead_mon()
    if lead.is_empty():
        return 0
    var ribs = lead.get("ribbons", [])
    return 1 if (ribs is Array and (ribs as Array).has("EFFORT_RIBBON")) else 0


func _vm_special_lead_mon_evs_maxed(_vm) -> int:
    var lead := _lead_mon()
    if lead.is_empty():
        return 0
    var evs_v = lead.get("evs", {})
    var total := 0
    if evs_v is Dictionary:
        for k in (evs_v as Dictionary).keys():
            total += int((evs_v as Dictionary)[k])
    return 1 if total >= 510 else 0


func _vm_special_give_lead_mon_effort_ribbon(_vm) -> int:
    var lead := _lead_mon()
    if lead.is_empty():
        return 0
    if _mon_add_ribbon(lead, "EFFORT_RIBBON"):
        _sync_party_to_vm()
        _flag_set_raw("FLAG_SYS_RIBBON_GET", true)
        if _vm != null:
            _vm.flags["FLAG_SYS_RIBBON_GET"] = true
        var recs: Dictionary = _gs.get("records", {}) as Dictionary
        recs["effort_ribbon"] = true
        _gs["records"] = recs
        _vm._emit_log({"kind": "info", "text": "领头宝可梦获得 EFFORT_RIBBON（努力缎带）"})
    return 0


## 原版 GiveMonArtistRibbon（src/contest_util.c）：Master Rank 夺冠且总分达门槛时授予 ARTIST_RIBBON。
## 原版按原版计分要求 >=800；本作选美为简化计分（单场满分 105），按同比例折算门槛 80。
func _vm_special_give_mon_artist_ribbon(_vm) -> int:
    var lc: Dictionary = _gs.get("last_contest", {}) as Dictionary
    if lc.is_empty():
        return 0
    var slot := int(lc.get("slot", 0))
    if slot < 0 or slot >= player_party.size() or not (player_party[slot] is Dictionary):
        return 0
    var mon := player_party[slot] as Dictionary
    if _mon_add_ribbon(mon, "ARTIST_RIBBON"):
        _sync_party_to_vm()
        var recs: Dictionary = _gs.get("records", {}) as Dictionary
        recs["artist_ribbon"] = true
        _gs["records"] = recs
        return 1
    return 0


# ---------------------------------------------------------------------------
# 新游戏（原版 NewGameInitData + InsideOfTruck 开场：下卡车 → 动态传送至 LittlerootTown）
# ---------------------------------------------------------------------------

## 原版 InitPlayerTrainerId / PlayTimeCounter_Reset：生成完整 32 位训练家 ID 并清零游戏时间。
## opts.trainer_id_low（或 rng_seed）可固定 REG_TM1CNT_L 低位值（测试可复现）；默认取真实时钟。
func _init_new_trainer_identity(opts: Dictionary = {}) -> void:
    var low := -1
    if opts.has("trainer_id_low"):
        low = int(opts["trainer_id_low"]) & 0xFFFF
    elif opts.has("rng_seed"):
        low = int(opts["rng_seed"]) & 0xFFFF
    else:
        # 原版硬件计时器 1 低位（16384 Hz，约 4 秒回绕）的时钟近似
        low = int((Time.get_ticks_usec() * 16384 / 1000000) & 0xFFFF)
    var gen := GameSystemsScript.generate_trainer_id(low)
    player_trainer_id = int(gen["full"])
    tc_trainer_id = int(gen["low"])
    _gs_rng.seed = maxi(1, int(gen["rng_state"]) & 0x7FFFFFFF)
    if _vm != null:
        _vm.player_trainer_id = player_trainer_id

func system_new_game(opts: Dictionary = {}) -> Dictionary:
    if _vm != null:
        _vm.vars.clear()
        _vm.flags.clear()
        _vm.bag.clear()
        _vm.string_vars.clear()
        _vm.runtime_text = ""
        _vm.aux_state.clear()
        _vm.warp_requests.clear()
        _vm.log.clear()
        _vm.money = 3000
    _vars.clear()
    _flags.clear()
    if _vm != null:
        # 原版 NewGameInitData → RunScriptImmediately(EventScript_ResetAllMapFlags)：
        # 初始化 159 个“隐藏”旗标（多位图/小屋入口/二楼的未登场人物物件），否则会出现
        # 站在门口/楼梯上的“另一个自己”等本应隐藏的 NPC。
        var init_flags: Dictionary = ScriptVM.initial_map_flags()
        for fk in init_flags.keys():
            _vm.flags[fk] = true
        _flags = _vm.flags.duplicate(true)
    player_party.clear()
    _gs = GameSystemsScript.default_state()
    _init_new_trainer_identity(opts)
    tc_play_hours = 0
    tc_play_minutes = 0
    tc_caught_mons = 0
    tc_hof_hours = 0
    tc_hof_minutes = 0
    tc_hof_seconds = 0
    tc_link_wins = 0
    tc_link_losses = 0
    tc_trades = 0
    tc_pokeblocks = 0
    tc_contests = 0
    tc_frontier_bp = 0
    tc_all_hoenn = false
    tc_all_paintings = false
    tc_all_symbols = false
    tc_time_override = false
    tc_caught_override = false
    _frame_count = 0
    _pdx_bind_gs_maps()
    _pdx_seeded = false
    _pdx_new_entry = false
    starter_choice = -1
    _pending_trainer_battle = {}
    _pending_wild_battle_req = {}
    _battle_resume = {}
    _battle_resume_pending = {}
    _dialog_open = false
    _script_active = false
    _choice_active = false
    _starter_select_active = false
    _starter_pending_script = ""
    _starter_pending_npc = {}
    _fade_mode = "none"
    _fade_alpha = 0.0
    _movein_cut.clear()
    _champion_savewarp = false
    _sav_object_events = null
    _sav_object_event_templates = null
    _sav_object_map = ""
    _sav_sb1_extras = {}
    _sav_bag_snapshot = {}
    _sav_trainer_hill_challenge = null
    _sav_recorded_battle = null
    _continue_game_warp = true
    _continue_warp_map = ""
    _continue_warp_x = 0
    _continue_warp_y = 0
    _last_heal_location = ""
    _wall_clock_open = false
    _wall_clock_confirm = false
    _wall_clock_pending_kind = ""
    _vm_waiting_special = false
    _encryption_key = 0
    _save_menu_active = false
    _save_menu_cursor = 0
    _save_result_text = ""
    _save_result_frames = 0
    for m in ["overworld_gs", "overworld_vars", "overworld_flags", "overworld_bag", "overworld_money",
            "overworld_trainer_id", "overworld_post_battle_warp", "overworld_battle_resume",
            "battle_result", "battle_result_gs", "overworld_dynamic_warp"]:
        if Engine.has_meta(m):
            Engine.remove_meta(m)
    Engine.set_meta("overworld_gs", _gs.duplicate(true))
    if player_gender == "":
        player_gender = "MALE"
    if player_name == "":
        player_name = "BRENDAN"
    if _vm != null:
        _vm.player_name = player_name
        _vm.player_gender = player_gender
        _vm.sync_rival_name()
        _vm.player_trainer_id = player_trainer_id
        _vm.money = 3000
    _sync_party_to_vm()
    var map_name := str(opts.get("map", "InsideOfTruck"))
    # 原版 ResetInitialPlayerAvatarState：新游戏初始朝向为南（DIR_SOUTH）
    var mo := {"run_scripts": true, "dir": int(opts.get("dir", DIR_S))}
    if opts.has("x") and opts.has("y"):
        mo["x"] = int(opts["x"])
        mo["y"] = int(opts["y"])
    start_map(map_name, mo)
    var truck_played := false
    if map_name == "InsideOfTruck" and bool(opts.get("truck_sequence", true)):
        # 原版 CB2_NewGame：gFieldCallback = ExecuteTruckSequence（黑幕 → 坐车颠簸 → 刹车 → 开门）
        _begin_truck_sequence()
        truck_played = true
    return {"ok": true, "map": map_name, "x": _ptile.x, "y": _ptile.y, "gender": player_gender, "truck_sequence": truck_played}

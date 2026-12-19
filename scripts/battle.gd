extends Control

## 原版宝可梦战斗场景（pokeemerald 第三世代绿宝石规则）
## - 进场转场：斜条纹 / 顺时针擦除 / 网格方块（对应 B_TRANSITION_ANGLED_WIPES / CLOCKWISE_WIPE / GRID_SQUARES）
## - 战斗逻辑复用 BattleCalc / BattleSim / BattleItems / BreedingCalc（伤害、命中、状态、捕获、经验）
## - 流程：transition → intro(Wild X appeared! / Go!) → menu → move/bag/party → execute(逐条日志) → faint/catch/run → result → 返回
## 240×160 视口，_tick() 固定步进驱动动画与状态机。

signal battle_finished(result: Dictionary)

const BattleCalc = preload("res://scripts/battle_calc.gd")
const BattleSim = preload("res://scripts/battle_sim.gd")
const BattleSim2 = preload("res://scripts/battle_sim2.gd")
const BattleItems = preload("res://scripts/battle_items.gd")
const BreedingCalc = preload("res://scripts/breeding_calc.gd")

const VIEW_W := 240
const VIEW_H := 160
const TILE := 16
const FONT_CELL := 16
const FONT_GLYPH_H := 15

const BATTLE_ASSET_DIR := "res://assets/gba/battle/"
const UI_DIR := "res://assets/gba/battle/ui/"
const BG_DIR := "res://assets/gba/battle/bg/"
const FONT_TEX_PATH := "res://assets/gba/intro/birch_speech/gba_font.png"
const FONT_WIDTHS_PATH := "res://assets/gba/intro/birch_speech/gba_font_widths.json"
const CHARMAP_PATH := "res://assets/gba/intro/birch_speech/gba_charmap.json"
const BORDER_TEX_PATH := "res://assets/gba/intro/birch_speech/ui_border.png"
const SMALL_FONT_PATH := UI_DIR + "font_small.png"
const SMALL_WIDTHS_PATH := UI_DIR + "font_small_widths.json"

# 原版站点坐标（sBattlerCoords，精灵中心点）：单打取 0/1；双打 0=我方左 1=敌左 2=我方右 3=敌右
const BATTLER_COORDS_SINGLES := [Vector2(72, 80), Vector2(176, 40), Vector2(48, 40), Vector2(112, 80)]
const BATTLER_COORDS_DOUBLES := [Vector2(32, 80), Vector2(200, 40), Vector2(90, 88), Vector2(152, 32)]
# 原版单打血条框精灵中心 -> 贴图左上角（64×32 / 64×40 OAM 中心偏移 32×16）
const HB_OPP_POS := Vector2(12, 14)       # 敌方圆角血条框 128×32
const HB_PLY_POS := Vector2(126, 56)      # 我方血条框+经验条 128×40
const WEATHER_DIR := "res://assets/gba/battle/weather/"
const TRAINER_DIR := "res://assets/gba/battle/trainers/"
const MENU_DIR := "res://assets/gba/battle/menu/"
const BAG_POCKETS := ["items", "balls", "tmhm", "berries", "key"]
const BAG_POCKET_LABELS := ["ITEMS", "POKé BALLS", "TMs & HMs", "BERRIES", "KEY ITEMS"]
const BERRY_TAG_ANIM_FRAMES := 16         # 原版 DisplayAnotherBerry：每帧滚动 16px，16 帧滚满 256px 高地图
const BERRY_TAG_MAP_H := 256              # 原版 BG 图块地图 32×32 图块 = 256px（纵向循环）
const NARROW_FONT_PATH := MENU_DIR + "font_narrow.png"
const NARROW_WIDTHS_PATH := MENU_DIR + "font_narrow_widths.json"
const SUMMARY_DIR := "res://assets/gba/battle/summary/"
const SUMMARY_BG := ["bg_info.png", "bg_skills.png", "bg_moves.png", "bg_contest.png"]
const SUMMARY_TITLES := ["POKéMON INFO", "POKéMON SKILLS", "BATTLE MOVES", "CONTEST MOVES"]
const SUMMARY_PROMPTS := ["CANCEL", "RIBBONS", "INFO", "INFO"]
const RIBBON_DETAIL_MAX_PER_PAGE := 12
const PARTY_ACTION_SHIFT := "SHIFT"
const PARTY_ACTION_SUMMARY := "SUMMARY"
const PARTY_ACTION_CANCEL := "CANCEL"

const C_TEXT := Color(0.11, 0.16, 0.32)
const C_WHITE := Color(1, 1, 1, 1)
const C_HP_GREEN := Color(0.20, 0.78, 0.28)
const C_HP_YELLOW := Color(0.98, 0.82, 0.15)
const C_HP_RED := Color(0.88, 0.20, 0.16)
const C_EXP_BLUE := Color(0.24, 0.52, 0.92)
# 原版战斗文字配色：消息框 fg/bg/shadow = 白/青绿底/灰紫；窗口菜单 = 深灰/白底/浅灰阴影
const C_MSG_FG := Color(1, 1, 1, 1)
const C_MSG_SHADOW := Color(106.0 / 255.0, 90.0 / 255.0, 115.0 / 255.0)
const C_MENU_FG := Color(74.0 / 255.0, 74.0 / 255.0, 74.0 / 255.0)
const C_MENU_SHADOW := Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0)
const C_HB_FG := Color(0.16, 0.16, 0.16, 1)

# ---- 外部配置（进入战斗前设置）----
var use_input: bool = true
var return_to_overworld: bool = false     # 从野外进入时切回 overworld（测试保持 false）
const OVERWORLD_SCENE_PATH := "res://scenes/overworld.tscn"
var foe_species: String = "POOCHYENA"     # 敌方物种（不含 SPECIES_ 前缀）
var foe_level: int = 3
var foe_item: String = "NONE"
var player_party: Array = []              # [{species, level, item?, ability?, hp?, nature?}]
var terrain: String = "tall_grass"        # tall_grass / long_grass / water / cave / sand / plain / rock / building
var transition_kind: String = ""          # 留空则按种子随机：angled / clockwise / grid
var transition_seed: int = 0
var return_map: String = ""
var return_x: int = -1
var return_y: int = -1
var return_dir: int = 1
var start_ball: String = "POKE_BALL"      # 背包里默认携带的精灵球
# ---- 扩展配置：双打 / 天气 / 训练家立绘 ----
var doubles: bool = false                 # 双打（2v2，使用 BattleSim2）
var foe_team: Array = []                  # 双打敌方队伍（至少 2 只时取前两只）[{species, level}]
var _trainer_rec: Dictionary = {}
var safari_battle: bool = false
var safari_balls: int = 0
var _trainer_party: Array = []            # 原版 trainers.json 解析出的敌方队伍（全部成员）
var _foe_index: int = 0
var trainer_id: String = ""               # 训练家战：data/battle/trainer_pics.json 的训练家 id / 职业名
var trainer_name: String = ""             # 训练家显示名（留空则按 trainer_id 查）
var ecard_battle: bool = false            # e 卡训练家战（神秘事件屋访客 / 直接用卡片发起）
var first_battle: bool = false            # 初始宝可梦后的第一战（BATTLE_TYPE_FIRST_BATTLE：不可逃跑 / 败北不白屏）
var player_trainer_pic: String = "brendan"  # 玩家背面立绘 key（brendan / may）
var battle_weather: String = ""           # 天气：none/sun/rain/sandstorm/hail 或 WEATHER_*

# ---- 数据 ----
var _species: Dictionary = {}
var _moves: Dictionary = {}
var _contest: Dictionary = {}
var _ribbons: Dictionary = {}
var _chart: Dictionary = {}
var _battle_sprites: Dictionary = {}
var _trainer_pics: Dictionary = {}
var _items: Dictionary = {}
var _berries: Dictionary = {}             # data/berries.json（BERRY TAG 树果介绍数据）
var _font_tex: Texture2D = null
var _border_tex: Texture2D = null
var _small_font_tex: Texture2D = null
var _narrow_font_tex: Texture2D = null
var _font_widths: Array = []
var _small_widths: Array = []
var _narrow_widths: Array = []
var _charmap: Dictionary = {}
var _tex_cache: Dictionary = {}

# ---- 战斗状态 ----
var _battle: Dictionary = {}              # BattleSim 战斗状态
var _rng := RandomNumberGenerator.new()
var _phase: String = "transition"         # transition/intro/menu/move_menu/bag_menu/party_menu/party_action/summary/execute/catch/run/faint/result/done
var _frame: int = 0                       # 全局帧
var _phase_t: int = 0                     # 当前阶段帧计数
var _transition_t: int = 0
var _transition_total: int = 72
var _intro_step: int = 0
var _intro_t: int = 0
var _cursor: int = 0                      # 菜单光标
var _move_cursor: int = 0
var _bag_cursor: int = 0
var _bag_pocket: int = 0                  # 当前口袋 0 ITEMS / 1 POKé BALLS / 2 TMs & HMs / 3 BERRIES / 4 KEY ITEMS
var _bag_pocket_cursors: Array = [0, 0, 0, 0, 0]
var _bag_registered_item: String = ""     # 已注册道具 key（原版 SELECT 键注册；无数量列的口袋行末显示 SEL 图标）
var _bag_tag_open: bool = false           # 树果介绍（BERRY TAG）界面
var _bag_tag_key: String = ""             # 当前查看的树果 key
var _bag_tag_anim_dir: int = 0            # 树果切换滚动动画：+1 下一只（BG 上滚）/ -1 上一只（BG 下滚）/ 0 静止
var _bag_tag_anim_t: int = 0              # 动画已进行帧数（每帧 16px，满 16 帧 = 256px 循环回位）
var _bag_tag_anim_from: String = ""       # 切换前的树果 key（动画过渡期间按阈值显示旧数据）
var _party_cursor: int = 0
var _party_action_items: Array = []       # 精灵操作菜单项（原版 SHIFT/SUMMARY/CANCEL 等）
var _party_action_cursor: int = 0
var _summary_slot: int = 0                # 详情界面查看的队伍槽位
var _summary_page: int = 0                # 0=INFO 1=SKILLS 2=BATTLE MOVES 3=CONTEST MOVES
var _summary_move_cursor: int = 0         # 招式页光标
var _summary_ribbon_detail: bool = false  # SKILLS 页按 A 打开的缎带详情
var _summary_ribbon_cursor: int = 0       # 缎带详情选中索引
var _summary_cry_player: AudioStreamPlayer = null
var _summary_cry_streams: Dictionary = {}
var _summary_cry_file: String = ""        # 最近一次播放的叫声文件（如 cries/torchic.wav）
var _summary_cry_species: String = ""
var _summary_cry_play_count: int = 0
var _text_lines: Array = []               # 当前文字框逐页文本
var _text_idx: int = 0
var _log_queue: Array = []                # 待播放的回合日志
var _exec_wait: int = 0
var _display_hp_a: int = -1               # 平滑显示用 HP
var _display_hp_b: int = -1
var _pending_player_move: String = ""
var _result: Dictionary = {}
var _ball_throw_t: int = -1               # 扔球动画帧（>=0 进行中）
var _ball_capture: Dictionary = {}
var _ball_shakes: int = 0
var _bag_items: Array = []                # 可用道具 action 列表
var _party_order: Array = []              # 队伍顺序（换宠用）
var _active_slot: int = 0                 # 当前上场我方槽位（单打=队伍序号；双打=0/1）
var _select_slot: int = 0                 # 双打：当前正在选择指令的我方槽位
var _actions_a: Array = []                # 双打：本回合我方两个槽位的指令
var _target_cursor: int = 0               # 双打：目标选择光标（存活敌方槽位索引）
var _pending_move_key: String = ""        # 双打：待选目标的招式
var _display_hp_d: Dictionary = {}        # 双打：各槽位平滑 HP（a0/a1/b0/b1）
var _intro_lines: Array = []              # 出场文本行（可含训练家战多行）
var _run_ok: bool = false
var _msg_buffer: String = ""              # 单行临时消息（带自动推进）
var _msg_t: int = 0
var _last_damage: int = 0                 # 最近一次伤害（绘制跳字）
var _damage_t: int = 0
var _effectiveness_text: String = ""      # 相性提示
var _effectiveness_t: int = 0
var _catch_ball: String = "POKE_BALL"     # 当前投掷的精灵球（绘制用）
var _finished_emitted: bool = false
var _log_history: Array = []              # 全部日志（测试接口）

# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

func _ready() -> void:
    set_process(true)
    _load_data()
    # 从野外遇敌 meta 读取配置（foe / 队伍 / 返回坐标 / 地形）
    if Engine.has_meta("battle_encounter"):
        var enc: Dictionary = Engine.get_meta("battle_encounter") as Dictionary
        Engine.set_meta("battle_encounter", {})
        if not enc.is_empty():
            foe_species = str(enc.get("foe_species", foe_species))
            foe_level = int(enc.get("foe_level", foe_level))
            foe_item = str(enc.get("foe_item", foe_item))
            terrain = str(enc.get("terrain", terrain))
            if enc.has("doubles"):
                doubles = bool(enc["doubles"])
            if enc.has("foe_team") and (enc["foe_team"] is Array):
                foe_team = (enc["foe_team"] as Array).duplicate(true)
            if enc.has("trainer_id"):
                trainer_id = str(enc["trainer_id"])
            if enc.has("trainer_record") and (enc["trainer_record"] is Dictionary):
                _apply_trainer_record(enc["trainer_record"] as Dictionary)
            if enc.has("trainer_name"):
                trainer_name = str(enc["trainer_name"])
            if bool(enc.get("ecard", false)):
                ecard_battle = true
            if bool(enc.get("first_battle", false)):
                first_battle = true
            if bool(enc.get("safari", false)):
                safari_battle = true
                safari_balls = int(enc.get("safari_balls", 30))
            if enc.has("weather"):
                battle_weather = str(enc["weather"])
            if enc.has("party") and (enc["party"] is Array):
                player_party = (enc["party"] as Array).duplicate(true)
            return_map = str(enc.get("return_map", ""))
            return_x = int(enc.get("return_x", -1))
            return_y = int(enc.get("return_y", -1))
            return_dir = int(enc.get("return_dir", 1))
            if enc.has("player_gender"):
                # 原版 battle_controller_player.c：玩家背面精灵按性别取
                # TRAINER_BACK_PIC_BRENDAN + playerGender（男主布兰登 / 女主小遥）
                player_trainer_pic = "may" if str(enc.get("player_gender", "")).to_upper() == "FEMALE" else "brendan"
            return_to_overworld = true
    _rng.seed = transition_seed if transition_seed != 0 else int(Time.get_ticks_usec())
    _setup_battle()
    _choose_transition()

func _load_data() -> void:
    _species = _read_json("res://data/pokemon.json").get("species", {})
    _moves = _read_json("res://data/moves.json").get("moves", {})
    _contest = _read_json("res://data/contest.json")
    _ribbons = _read_json("res://data/ribbons.json")
    _chart = (_read_json("res://data/type_chart.json").get("chart", {}) as Dictionary)
    _battle_sprites = _read_json("res://data/battle/sprites.json").get("sprites", {})
    _trainer_pics = _read_json("res://data/battle/trainer_pics.json")
    _items = _read_json("res://data/items.json").get("items", {})
    _berries = _read_json("res://data/berries.json")
    if ResourceLoader.exists(FONT_TEX_PATH):
        _font_tex = load(FONT_TEX_PATH) as Texture2D
    if ResourceLoader.exists(BORDER_TEX_PATH):
        _border_tex = load(BORDER_TEX_PATH) as Texture2D
    if ResourceLoader.exists(SMALL_FONT_PATH):
        _small_font_tex = load(SMALL_FONT_PATH) as Texture2D
    if ResourceLoader.exists(NARROW_FONT_PATH):
        _narrow_font_tex = load(NARROW_FONT_PATH) as Texture2D
    if ResourceLoader.exists(FONT_WIDTHS_PATH):
        var f := FileAccess.open(FONT_WIDTHS_PATH, FileAccess.READ)
        if f != null:
            var p = JSON.parse_string(f.get_as_text())
            if p is Array:
                _font_widths = p as Array
            f.close()
    if ResourceLoader.exists(SMALL_WIDTHS_PATH):
        var fs := FileAccess.open(SMALL_WIDTHS_PATH, FileAccess.READ)
        if fs != null:
            var ps = JSON.parse_string(fs.get_as_text())
            if ps is Array:
                _small_widths = ps as Array
            fs.close()
    if ResourceLoader.exists(NARROW_WIDTHS_PATH):
        var fn := FileAccess.open(NARROW_WIDTHS_PATH, FileAccess.READ)
        if fn != null:
            var pn = JSON.parse_string(fn.get_as_text())
            if pn is Array:
                _narrow_widths = pn as Array
            fn.close()
    if ResourceLoader.exists(CHARMAP_PATH):
        var f2 := FileAccess.open(CHARMAP_PATH, FileAccess.READ)
        if f2 != null:
            var p2 = JSON.parse_string(f2.get_as_text())
            if p2 is Dictionary:
                _charmap = p2 as Dictionary
            f2.close()

func _read_json(path: String) -> Dictionary:
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {}
    var txt := f.get_as_text()
    f.close()
    var p = JSON.parse_string(txt)
    return p as Dictionary if p is Dictionary else {}

func _get_tex(path: String) -> Texture2D:
    if _tex_cache.has(path):
        return _tex_cache[path] as Texture2D
    var tex: Texture2D = null
    if ResourceLoader.exists(path):
        tex = load(path) as Texture2D
    _tex_cache[path] = tex
    return tex

func _choose_transition() -> void:
    if transition_kind != "":
        _transition_t = 0
        return
    var opts := ["angled", "clockwise", "grid"]
    transition_kind = opts[_rng.randi_range(0, opts.size() - 1)]

## 天气名归一化：接受 none/sun/rain/sandstorm/hail 或 WEATHER_* 常量名
func _weather_key(raw: String) -> String:
    var s := raw.strip_edges().to_upper()
    if s == "" or s == "NONE" or s == "WEATHER_NONE":
        return "none"
    if s.begins_with("WEATHER_"):
        s = s.substr(8)
    if s in ["SUN", "SUNNY", "SUNNY_DAY", "DROUGHT"]:
        return "sun"
    if s.contains("RAIN"):
        return "rain"
    if s.contains("SANDSTORM"):
        return "sandstorm"
    if s.contains("HAIL") or s.contains("SNOW"):
        return "hail"
    return "none"

func _current_weather_key() -> String:
    return _weather_key(battle_weather if battle_weather != "" else str(_battle.get("weather", "none")))

func _default_bag() -> Dictionary:
    var bag := {"POKE_BALL": 5, "POTION": 3, "SUPER_POTION": 1, "ANTIDOTE": 2, "PARALYZE_HEAL": 1, "AWAKENING": 1, "BURN_HEAL": 1, "ICE_HEAL": 1}
    if start_ball != "" and start_ball != "POKE_BALL":
        bag[start_ball] = int(bag.get(start_ball, 0)) + 5
    # 树果口袋（BERRY TAG 树果介绍演示用）
    for k in ["CHERI_BERRY", "CHESTO_BERRY", "PECHA_BERRY", "RAWST_BERRY", "ASPEAR_BERRY", "LEPPA_BERRY", "ORAN_BERRY", "PERSIM_BERRY", "LUM_BERRY", "SITRUS_BERRY", "RAZZ_BERRY", "LIECHI_BERRY", "LANSAT_BERRY"]:
        bag[k] = 2 if k in ["CHERI_BERRY", "ORAN_BERRY"] else 1
    return bag

func _team_entry(entry: Dictionary, fallback_species: String, fallback_level: int) -> Dictionary:
    var key := str(entry.get("species", fallback_species)).to_upper().replace("SPECIES_", "")
    var out := {
        "rec": _species.get(key, _species.get("TORCHIC", {})),
        "species": key,
        "level": int(entry.get("level", fallback_level)),
        "item": str(entry.get("item", "NONE")),
        "nature": str(entry.get("nature", "HARDY")),
    }
    if entry.has("ability") and str(entry.get("ability", "")) != "":
        out["ability"] = str(entry["ability"])
    if entry.has("hp"):
        out["hp"] = int(entry["hp"])
    if entry.has("ivs") and entry["ivs"] is Dictionary:
        out["ivs"] = (entry["ivs"] as Dictionary).duplicate(true)
    if entry.has("moves") and entry["moves"] is Array:
        out["moves"] = (entry["moves"] as Array).duplicate(true)
    return out

# 由外部直接传入训练家记录（e 卡训练家等）：party 元素已含 species/level/item/ivs/moves
func _apply_trainer_record(rec: Dictionary) -> void:
    _trainer_rec = rec.duplicate(true)
    _trainer_party.clear()
    for m_v in (rec.get("party", []) as Array):
        if not (m_v is Dictionary):
            continue
        var md := m_v as Dictionary
        var mvs: Array = []
        for mv in (md.get("moves", []) as Array):
            var mid := str(mv).to_upper()
            if mid != "" and mid != "NONE":
                mvs.append(mid)
        var ivs_v = md.get("ivs", {})
        var ivs: Dictionary = (ivs_v as Dictionary).duplicate(true) if ivs_v is Dictionary else {}
        if ivs.is_empty():
            var fixed_iv := int(md.get("iv", 255 if bool(rec.get("ecard", false)) else 0)) * 31 / 255
            for k in ["hp", "attack", "defense", "sp_attack", "sp_defense", "speed"]:
                ivs[k] = fixed_iv
        var item_raw := str(md.get("item", "NONE")).strip_edges().to_upper()
        if item_raw.begins_with("ITEM_"):
            item_raw = item_raw.substr(5)
        _trainer_party.append({
            "species": str(md.get("species", "")).to_upper().replace("SPECIES_", ""),
            "level": int(md.get("level", 5)), "item": item_raw if item_raw != "" else "NONE",
            "ivs": ivs, "moves": mvs,
        })

# 读取 data/trainers.json，按 trainer_id 构建原版队伍（iv*31/255 换算、默认招式/自定义招式、携带物）
func _ensure_trainer_loaded() -> void:
    if _trainer_party.size() > 0 or trainer_id.strip_edges() == "":
        return
    var tid := trainer_id.strip_edges()
    if tid.begins_with("TRAINER_"):
        tid = tid.substr(8)
    var doc = _read_json("res://data/trainers.json")
    if not (doc is Dictionary) or not (doc.get("trainers", []) is Array):
        return
    for e in doc.get("trainers", []):
        if not (e is Dictionary):
            continue
        if str((e as Dictionary).get("id", "")).to_upper() != tid.to_upper():
            continue
        _trainer_rec = e as Dictionary
        for m in (e as Dictionary).get("party", []):
            if not (m is Dictionary):
                continue
            var md := m as Dictionary
            var fixed_iv := int(md.get("iv", 0)) * 31 / 255
            var ivs := {}
            for k in BattleCalc.STAT_KEYS:
                ivs[str(k)] = fixed_iv
            var mvs: Array = []
            for mv in md.get("moves", []):
                if mv is Dictionary:
                    var mid := str((mv as Dictionary).get("id", "")).to_upper()
                    if mid != "" and mid != "NONE":
                        mvs.append(mid)
                else:
                    var ms := str(mv).to_upper()
                    if ms != "" and ms != "NONE":
                        mvs.append(ms)
            var item_raw := str(md.get("item", "")).strip_edges().to_upper()
            if item_raw.begins_with("ITEM_"):
                item_raw = item_raw.substr(5)
            if item_raw == "ITEM_NONE":
                item_raw = "NONE"
            _trainer_party.append({
                "species": str(md.get("species", "")).to_upper().replace("SPECIES_", ""),
                "level": int(md.get("level", 5)), "item": item_raw if item_raw != "" else "NONE",
                "ivs": ivs, "moves": mvs,
            })
        return

func get_trainer_party_info() -> Array:
    _ensure_trainer_loaded()
    return _trainer_party.duplicate(true)

## 训练家携带道具列表 → {道具键: 数量}（原版 trainers.json 的 items 字段）
func _trainer_bag_items() -> Dictionary:
    var out := {}
    var items_v = _trainer_rec.get("items", [])
    if not (items_v is Array):
        return out
    for it_v in (items_v as Array):
        var key := str(it_v).strip_edges().to_upper()
        if key.begins_with("ITEM_"):
            key = key.substr(5)
        key = BattleItems.normalize_item(key)
        if key == "NONE":
            continue
        out[key] = int(out.get(key, 0)) + 1
    return out

## 训练家个性化 AI 参数：馆主/四天王/冠军/劲敌更稳健，普通训练家略随机
func _trainer_ai_opts() -> Dictionary:
    var cls := str(_trainer_rec.get("class", "")).to_upper()
    var chaos := 0.14
    var aggr := 1.0
    match cls:
        "LEADER", "ELITE_FOUR", "CHAMPION":
            chaos = 0.03
            aggr = 1.12
        "RIVAL", "COOLTRAINER", "EXPERT", "DRAGON_TAMER", "PSYCHIC":
            chaos = 0.08
            aggr = 1.05
        "YOUNGSTER", "LASS", "BUG_CATCHER", "SCHOOL_KID", "TUBER", "TWIN":
            chaos = 0.2
            aggr = 0.92
        _:
            pass
    return {"smart": true, "chaos": chaos, "aggression": aggr}

## 训练家是否使用恢复药水（原版 AI_TryItem：HP 偏低 / 异常状态时从携带道具中选最优回复）
func _trainer_item_action(slot: int = -1) -> String:
    if _trainer_rec.is_empty():
        return ""
    var b: Dictionary = {}
    if doubles or slot >= 0:
        b = BattleSim2.mon_at(_battle, "b", maxi(0, slot))
    else:
        b = _battle.get("b", {}) as Dictionary
    if b.is_empty() or bool(b.get("fainted", false)):
        return ""
    var stock := BattleSim.bag_stock(_battle, "b")
    if stock.is_empty():
        return ""
    var hp := int(b.get("hp", 0))
    var max_hp := maxi(1, int(b.get("max_hp", 1)))
    var ratio := float(hp) / float(max_hp)
    var status := str(b.get("status", "none"))
    var best_item := ""
    var best_score := 0.0
    for key_v in stock.keys():
        var key := str(key_v)
        if BattleItems.battle_kind(key) != "medicine":
            continue
        var eff: Dictionary = BattleItems.item_effect(key)
        if bool(eff.get("revive", false)):
            continue
        var can_heal := eff.has("heal") and hp < max_hp
        var can_cure := eff.has("status_cure") and status != "none"
        if not can_heal and not can_cure:
            continue
        var heal_amt := 0
        if eff.has("heal"):
            heal_amt = mini(max_hp - hp, BattleItems._heal_value(eff.get("heal"), max_hp))
        # 回复对象：低血(≤55%) 或异常(≤75%) 才使用，避免浪费
        if not (ratio <= 0.55 or (can_cure and ratio <= 0.75)):
            continue
        var score := float(heal_amt) / float(max_hp)
        if can_cure:
            score += 0.25
        if key == "FULL_RESTORE" and ratio <= 0.25:
            score += 0.3
        elif (key == "POTION" or key == "SUPER_POTION") and ratio <= 0.35:
            score += 0.2
        if score > best_score:
            best_score = score
            best_item = key
    if best_item == "":
        return ""
    var cls := str(_trainer_rec.get("class", "")).to_upper()
    var decisive := cls in ["LEADER", "ELITE_FOUR", "CHAMPION", "RIVAL", "COOLTRAINER"]
    if decisive or _rng.randf() < 0.75:
        return BattleSim.item_action(best_item)
    return ""

func _foe_choose_move() -> String:
    if _trainer_rec.is_empty():
        return BattleSim.ai_choose_move(_battle, "b", _rng)
    return BattleSim.ai_choose_move(_battle, "b", _rng, _trainer_ai_opts())

func _active_foe_opts() -> Dictionary:
    _ensure_trainer_loaded()
    if _foe_index >= 0 and _foe_index < _trainer_party.size():
        return (_trainer_party[_foe_index] as Dictionary).duplicate(true)
    return {}

func _send_next_foe() -> bool:
    if _foe_index + 1 >= _trainer_party.size():
        return false
    _foe_index += 1
    var nd: Dictionary = (_trainer_party[_foe_index] as Dictionary).duplicate(true)
    var old: Dictionary = _battle
    var a: Dictionary = old.get("a", {}) as Dictionary
    var a_rec: Dictionary = a.get("rec", {}) as Dictionary
    var atk_opts := {
        "species": str(a.get("species", "TORCHIC")), "level": int(a.get("level", 5)),
        "item": str(a.get("item", "NONE")), "ability": str(a.get("ability", "")),
        "hp": int(a.get("hp", 1)),
    }
    var a_moves: Array = []
    var am = a.get("moves", {})
    if am is Dictionary:
        for mk in (am as Dictionary).keys():
            a_moves.append(str(mk))
    if not a_moves.is_empty():
        atk_opts["moves"] = a_moves
    var b_rec: Dictionary = _species.get(str(nd.get("species", "")), {})
    var opts := {"moves_data": _moves, "chart": _chart}
    var wk := _weather_key(battle_weather)
    if wk != "none":
        opts["weather"] = wk
        opts["weather_turns"] = 5
    var nb: Dictionary = BattleSim.new_battle(a_rec, atk_opts, b_rec, nd, opts)
    if not bool(nb.get("ok", false)):
        return false
    nb["turn"] = int(old.get("turn", 1))
    nb["weather"] = str(old.get("weather", "none"))
    nb["weather_turns"] = int(old.get("weather_turns", 0))
    nb["bags"] = (old.get("bags", {}) as Dictionary).duplicate(true)
    _battle = nb
    foe_species = str(nd.get("species", foe_species))
    foe_level = int(nd.get("level", foe_level))
    foe_item = str(nd.get("item", "NONE"))
    _display_hp_a = int((_battle["a"] as Dictionary).get("hp", 0))
    _display_hp_b = -1
    _bag_items = BattleSim.available_item_actions(_battle, "a")
    _msg_buffer = "%s sent out %s!" % [_trainer_display_name(), str((_battle["b"] as Dictionary).get("name", foe_species))]
    _msg_t = 50
    return true

# 组织 BattleSim 参数并创建战斗（单打 1v1 / 双打 2v2）
func _setup_battle() -> void:
    _ensure_trainer_loaded()
    _foe_index = 0
    var foe_override := _active_foe_opts()
    if not foe_override.is_empty():
        foe_species = str(foe_override.get("species", foe_species))
        foe_level = int(foe_override.get("level", foe_level))
        foe_item = str(foe_override.get("item", "NONE"))
    if doubles:
        _setup_doubles_battle()
        _phase = "transition"
        _phase_t = 0
        _transition_t = 0
        return
    # 敌方
    var foe_key := foe_species.to_upper().replace("SPECIES_", "")
    var foe_rec: Dictionary = _species.get(foe_key, {})
    # 我方首只
    var lead: Dictionary = {}
    if player_party.is_empty():
        lead = {"species": "TORCHIC", "level": maxi(5, foe_level - 1), "item": "NONE"}
    else:
        lead = player_party[0] as Dictionary
    var lead_key := str(lead.get("species", "TORCHIC")).to_upper().replace("SPECIES_", "")
    var lead_rec: Dictionary = _species.get(lead_key, _species.get("TORCHIC", {}))

    var atk_opts := {
        "species": lead_key, "level": int(lead.get("level", 5)),
        "item": str(lead.get("item", "NONE")), "nature": str(lead.get("nature", "HARDY")),
    }
    if lead.has("ability") and str(lead.get("ability", "")) != "":
        atk_opts["ability"] = str(lead["ability"])
    if lead.has("hp"):
        atk_opts["hp"] = int(lead["hp"])
    var def_opts := {"species": foe_key, "level": foe_level, "item": foe_item}
    if not foe_override.is_empty():
        def_opts = foe_override
        def_opts["species"] = foe_key
    var opts := {"moves_data": _moves, "chart": _chart}
    var wk := _weather_key(battle_weather)
    if wk != "none":
        opts["weather"] = wk
        opts["weather_turns"] = 5
    _battle = BattleSim.new_battle(lead_rec, atk_opts, foe_rec, def_opts, opts)
    if not bool(_battle.get("ok", false)):
        # 兜底：用 TORCHIC vs 原物种
        _battle = BattleSim.new_battle(
            _species.get("TORCHIC", {}), {"species": "TORCHIC", "level": 5},
            foe_rec, def_opts, opts)

    # 背包：默认带 5 个精灵球 + 若干治疗道具；训练家带 trainers.json 的 items
    (_battle.get("bags", {}) as Dictionary)["a"] = _default_bag()
    if not _trainer_rec.is_empty():
        (_battle.get("bags", {}) as Dictionary)["b"] = _trainer_bag_items()
    _bag_items = BattleSim.available_item_actions(_battle, "a")
    _party_order = player_party.duplicate(true)
    _active_slot = 0
    _display_hp_a = int((_battle["a"] as Dictionary).get("hp", 0))
    _display_hp_b = int((_battle["b"] as Dictionary).get("hp", 0))

    _phase = "transition"
    _phase_t = 0
    _transition_t = 0

func _setup_doubles_battle() -> void:
    var lead_opts := {"species": "TORCHIC", "level": maxi(5, foe_level - 1), "item": "NONE"}
    if player_party.size() >= 1 and player_party[0] is Dictionary:
        lead_opts = (player_party[0] as Dictionary).duplicate(true)
    var second_opts := {"species": "MUDKIP", "level": maxi(5, foe_level - 1), "item": "NONE"}
    if player_party.size() >= 2 and player_party[1] is Dictionary:
        second_opts = (player_party[1] as Dictionary).duplicate(true)
    var team_a: Array = [
        _team_entry(lead_opts, "TORCHIC", maxi(5, foe_level - 1)),
        _team_entry(second_opts, "MUDKIP", maxi(5, foe_level - 1)),
    ]
    var foe_a: Dictionary = {"species": foe_species, "level": foe_level, "item": foe_item}
    var foe_b: Dictionary = {"species": "WURMPLE", "level": maxi(2, foe_level - 1), "item": "NONE"}
    if _trainer_party.size() >= 2:
        foe_a = (_trainer_party[0] as Dictionary).duplicate(true)
        foe_b = (_trainer_party[1] as Dictionary).duplicate(true)
        foe_species = str(foe_a.get("species", foe_species))
        foe_level = int(foe_a.get("level", foe_level))
        foe_item = str(foe_a.get("item", "NONE"))
    elif foe_team.size() >= 2:
        foe_a = (foe_team[0] as Dictionary).duplicate(true)
        foe_b = (foe_team[1] as Dictionary).duplicate(true)
    elif foe_team.size() == 1 and foe_team[0] is Dictionary:
        foe_b = (foe_team[0] as Dictionary).duplicate(true)
    var team_b: Array = [
        _team_entry(foe_a, foe_species, foe_level),
        _team_entry(foe_b, "WURMPLE", maxi(2, foe_level - 1)),
    ]
    var opts := {"moves_data": _moves, "chart": _chart}
    var wk := _weather_key(battle_weather)
    if wk != "none":
        opts["weather"] = wk
        opts["weather_turns"] = 5
    _battle = BattleSim2.new_battle(team_a, team_b, opts)
    if not bool(_battle.get("ok", false)):
        # 兜底：两只 TORCHIC vs 两只 WURMPLE
        team_a = [
            _team_entry({"species": "TORCHIC", "level": 5}, "TORCHIC", 5),
            _team_entry({"species": "TORCHIC", "level": 5}, "TORCHIC", 5),
        ]
        team_b = [
            _team_entry({"species": "WURMPLE", "level": 2}, "WURMPLE", 2),
            _team_entry({"species": "WURMPLE", "level": 2}, "WURMPLE", 2),
        ]
        _battle = BattleSim2.new_battle(team_a, team_b, opts)
    (_battle.get("bags", {}) as Dictionary)["a"] = _default_bag()
    if not _trainer_rec.is_empty():
        (_battle.get("bags", {}) as Dictionary)["b"] = _trainer_bag_items()
    _bag_items = BattleSim.available_item_actions(_battle, "a")
    if _party_order.is_empty():
        _party_order = [
            {"species": str(lead_opts.get("species", "TORCHIC")), "level": int(lead_opts.get("level", 5))},
            {"species": str(second_opts.get("species", "MUDKIP")), "level": int(second_opts.get("level", 5))},
        ]
    _active_slot = 0
    _select_slot = 0
    _actions_a = [{}, {}]
    _target_cursor = 0
    _display_hp_d = {"a0": -1, "a1": -1, "b0": -1, "b1": -1}
    for s in 2:
        var ma := BattleSim2.mon_at(_battle, "a", s)
        var mb := BattleSim2.mon_at(_battle, "b", s)
        _display_hp_d["a%d" % s] = int(ma.get("hp", 0))
        _display_hp_d["b%d" % s] = int(mb.get("hp", 0))

# ---------------------------------------------------------------------------
# 固定步进
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
    _tick()

func _tick() -> void:
    _frame += 1
    _phase_t += 1
    if _damage_t > 0:
        _damage_t -= 1
    if _effectiveness_t > 0:
        _effectiveness_t -= 1
    match _phase:
        "transition":
            _tick_transition()
        "intro":
            _tick_intro()
        "menu":
            _handle_menu_input()
        "move_menu":
            _handle_move_input()
        "bag_menu":
            _handle_bag_input()
        "party_menu":
            _handle_party_input()
        "party_action":
            _handle_party_action_input()
        "summary":
            _handle_summary_input()
        "target_select":
            _handle_target_input()
        "execute":
            _tick_execute()
        "catch":
            _tick_catch()
        "run":
            _tick_run()
        "result":
            _tick_result()
        _:
            pass
    # HP 条平滑
    if doubles:
        for s in 2:
            for sd in ["a", "b"]:
                var k := "%s%d" % [sd, s]
                var m := BattleSim2.mon_at(_battle, sd, s)
                var cur := int(_display_hp_d.get(k, -1))
                _display_hp_d[k] = _approach_hp(cur, int(m.get("hp", 0)))
    else:
        var a: Dictionary = _battle.get("a", {})
        var b: Dictionary = _battle.get("b", {})
        _display_hp_a = _approach_hp(_display_hp_a, int(a.get("hp", 0)))
        _display_hp_b = _approach_hp(_display_hp_b, int(b.get("hp", 0)))
    queue_redraw()

func _approach_hp(cur: int, target: int) -> int:
    if cur < 0:
        return maxi(0, target)
    if cur == target:
        return target
    var step := maxi(1, int(absf(float(cur - target)) / 6.0))
    if cur < target:
        return mini(target, cur + step)
    return maxi(target, cur - step)

func _tick_transition() -> void:
    _transition_t += 1
    if _transition_t >= _transition_total:
        _enter_intro()

func _trainer_display_name() -> String:
    if trainer_name.strip_edges() != "":
        return trainer_name
    var trs: Dictionary = _trainer_pics.get("trainers", {}) as Dictionary
    if trs.has(trainer_id):
        var e: Dictionary = trs[trainer_id] as Dictionary
        var nm := str(e.get("name", ""))
        if nm != "":
            return nm
    return trainer_id

func _trainer_front_path() -> String:
    var trs: Dictionary = _trainer_pics.get("trainers", {}) as Dictionary
    if trs.has(trainer_id):
        var rel := str((trs[trainer_id] as Dictionary).get("front", ""))
        if rel != "":
            return BATTLE_ASSET_DIR + rel
    # e 卡 / 自定义训练家记录：按职业 class 匹配立绘（trainer_pics.json 的 class 字段）
    var cls_want := str(_trainer_rec.get("class", "")).strip_edges().to_upper()
    if cls_want != "":
        for k2 in trs.keys():
            var e2: Dictionary = trs[k2] as Dictionary
            if str(e2.get("class", "")).to_upper() == cls_want:
                var rel_c := str(e2.get("front", ""))
                if rel_c != "":
                    return BATTLE_ASSET_DIR + rel_c
    var want := trainer_id.strip_edges().to_upper().replace(" ", "_")
    for k in trs.keys():
        var e: Dictionary = trs[k] as Dictionary
        if str(e.get("class", "")) == want or str(e.get("name", "")) == want:
            var rel2 := str(e.get("front", ""))
            if rel2 != "":
                return BATTLE_ASSET_DIR + rel2
    var rel3 := trainer_id.strip_edges().to_lower()
    var p := TRAINER_DIR + "front/" + rel3 + ".png"
    if rel3 != "" and ResourceLoader.exists(p):
        return p
    return ""

func _player_back_path() -> String:
    var backs: Dictionary = _trainer_pics.get("back", {}) as Dictionary
    var key := player_trainer_pic.strip_edges().to_lower()
    if key == "":
        key = "brendan"
    var rel := str(backs.get(key, "trainers/back/" + key + ".png"))
    return BATTLE_ASSET_DIR + rel

func _foe_names_text() -> String:
    if doubles:
        var n0 := str(BattleSim2.mon_at(_battle, "b", 0).get("name", foe_species))
        var n1 := str(BattleSim2.mon_at(_battle, "b", 1).get("name", ""))
        if n1 != "":
            return "%s and %s" % [n0, n1]
        return n0
    return _foe_name()

func _lead_names_text() -> String:
    if doubles:
        var n0 := str(BattleSim2.mon_at(_battle, "a", 0).get("name", "POKéMON"))
        var n1 := str(BattleSim2.mon_at(_battle, "a", 1).get("name", ""))
        if n1 != "":
            return "%s and %s" % [n0, n1]
        return n0
    return _lead_name()

func _enter_intro() -> void:
    _phase = "intro"
    _phase_t = 0
    _intro_step = 0
    _intro_t = 0
    var is_trainer := trainer_id.strip_edges() != ""
    _intro_lines = []
    if is_trainer:
        var tn := _trainer_display_name()
        _intro_lines = [
            "%s wants to battle!" % tn,
            "%s sent out %s!" % [tn, _foe_names_text()],
            "Go! %s!" % _lead_names_text(),
        ]
    elif doubles:
        _intro_lines = [
            "Wild %s appeared!" % _foe_names_text(),
            "Go! %s!" % _lead_names_text(),
        ]
    else:
        _intro_lines = ["Wild %s appeared!" % _foe_name(), "Go! %s!" % _lead_name()]
    _text_lines = [str(_intro_lines[0])]
    _text_idx = 0

func _foe_name() -> String:
    if doubles:
        var b := BattleSim2.mon_at(_battle, "b", 0)
        return str(b.get("name", foe_species))
    var b2: Dictionary = _battle.get("b", {})
    return str(b2.get("name", foe_species))

func _active_player_mon() -> Dictionary:
    if doubles:
        return BattleSim2.mon_at(_battle, "a", _select_slot)
    return _battle.get("a", {}) as Dictionary

func _lead_name() -> String:
    if doubles:
        for sl in [0, 1]:
            var m := BattleSim2.mon_at(_battle, "a", sl)
            if BattleSim2.is_alive(m):
                return str(m.get("name", "POKéMON"))
        var m0 := BattleSim2.mon_at(_battle, "a", 0)
        return str(m0.get("name", "POKéMON"))
    var a: Dictionary = _battle.get("a", {})
    return str(a.get("name", "POKéMON"))

func _prompt_mon_name() -> String:
    if doubles:
        return str(_active_player_mon().get("name", "POKéMON"))
    return _lead_name()

func _tick_intro() -> void:
    _intro_t += 1
    # 原版出场文本按 A 推进；这里也支持自动推进（45 帧），且不吞掉后续的确认键
    var skip := _consume_action()
    if _intro_t > 45 or (_intro_t > 10 and skip):
        _intro_t = 0
        _intro_step += 1
        _text_idx = 0
        if _intro_lines.is_empty():
            # 兼容：外部直接设置或旧逻辑
            if _intro_step == 0:
                _text_lines = ["Wild %s appeared!" % _foe_name()]
            elif _intro_step == 1:
                _text_lines = ["Go! %s!" % _lead_name()]
            elif _intro_step >= 2:
                _enter_menu()
                return
            return
        if _intro_step >= _intro_lines.size():
            if doubles:
                _begin_turn_menu()
            else:
                _enter_menu()
            return
        _text_lines = [str(_intro_lines[_intro_step])]

func _enter_menu() -> void:
    _phase = "menu"
    _phase_t = 0
    _cursor = 0
    _text_lines = []
    _text_idx = 0

func _begin_turn_menu() -> void:
    if doubles:
        _actions_a = [{}, {}]
        var alive := BattleSim2.alive_slots(_battle, "a")
        _select_slot = int(alive[0]) if not alive.is_empty() else 0
    _enter_menu()

# 从输入缓冲取一次“确认”（A）；测试用 press_action 直接置 _action_pending
var _action_pending: bool = false
var _cancel_pending: bool = false
var _nav_pending: int = 0

func _consume_action() -> bool:
    if _action_pending:
        _action_pending = false
        return true
    return false

func _consume_cancel() -> bool:
    if _cancel_pending:
        _cancel_pending = false
        return true
    return false

func _consume_nav() -> int:
    var v := _nav_pending
    _nav_pending = 0
    return v

# ---------------------------------------------------------------------------
# 输入（键盘 / 测试接口共用）
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
    if not use_input:
        return
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_Z, KEY_ENTER, KEY_SPACE:
                _action_pending = true
                accept_event()
            KEY_X, KEY_BACKSPACE:
                _cancel_pending = true
                accept_event()
            KEY_UP, KEY_W:
                _nav_pending = -1
                accept_event()
            KEY_DOWN, KEY_S:
                _nav_pending = 1
                accept_event()
            KEY_LEFT, KEY_A, KEY_L:
                _nav_pending = -2
                accept_event()
            KEY_RIGHT, KEY_D, KEY_R:
                _nav_pending = 2
                accept_event()
            KEY_ESCAPE:
                if not _finished_emitted:
                    _finish_battle({"outcome": "abort"})
                accept_event()

func press_action() -> void:
    _action_pending = true

func press_cancel() -> void:
    _cancel_pending = true

func nav(delta: int) -> void:
    _nav_pending = delta

func step_frames(n: int) -> void:
    for _i in range(n):
        _tick()

# ---------------------------------------------------------------------------
# 测试/调试查询接口
# ---------------------------------------------------------------------------

func get_phase() -> String:
    return _phase

func get_battle_state() -> Dictionary:
    if doubles:
        var a0 := BattleSim2.mon_at(_battle, "a", 0)
        var a1 := BattleSim2.mon_at(_battle, "a", 1)
        var b0 := BattleSim2.mon_at(_battle, "b", 0)
        var b1 := BattleSim2.mon_at(_battle, "b", 1)
        var am := _active_player_mon()
        return {
            "phase": _phase, "turn": int(_battle.get("turn", 0)),
            "doubles": true, "weather": _current_weather_key(),
            "foe_species": str(b0.get("species", "")), "foe_name": str(b0.get("name", "")),
            "foe_level": int(b0.get("level", 0)), "foe_hp": int(b0.get("hp", 0)), "foe_max_hp": int(b0.get("max_hp", 0)),
            "foe2_species": str(b1.get("species", "")), "foe2_hp": int(b1.get("hp", 0)), "foe2_max_hp": int(b1.get("max_hp", 0)),
            "player_species": str(a0.get("species", "")), "player_level": int(a0.get("level", 0)),
            "player_hp": int(a0.get("hp", 0)), "player_max_hp": int(a0.get("max_hp", 0)),
            "player2_species": str(a1.get("species", "")), "player2_hp": int(a1.get("hp", 0)), "player2_max_hp": int(a1.get("max_hp", 0)),
            "player_hps": [int(a0.get("hp", 0)), int(a1.get("hp", 0))],
            "foe_hps": [int(b0.get("hp", 0)), int(b1.get("hp", 0))],
            "select_slot": _select_slot, "target_cursor": _target_cursor,
            "player_moves": (am.get("moves", []) as Array).duplicate(),
            "transition": transition_kind, "cursor": _cursor, "move_cursor": _move_cursor,
            "bag_items": _bag_items.duplicate(), "party_size": _party_order.size(),
            "bag_cursor": _bag_cursor, "bag_pocket": _bag_pocket,
            "bag_pocket_key": str(BAG_POCKETS[clampi(_bag_pocket, 0, 4)]),
            "bag_pocket_label": str(BAG_POCKET_LABELS[clampi(_bag_pocket, 0, 4)]),
            "bag_pocket_items": _bag_pocket_stock(_bag_pocket),
            "bag_tag_open": _bag_tag_open, "bag_tag_key": _bag_tag_key,
            "bag_tag_anim_dir": _bag_tag_anim_dir, "bag_tag_anim_step": _bag_tag_anim_t,
            "bag_tag_anim_from": _bag_tag_anim_from,
            "bag_registered_item": _bag_registered_item,
            "party_cursor": _party_cursor,
            "party_action": _party_action_items.duplicate(), "party_action_cursor": _party_action_cursor,
            "summary_page": _summary_page, "summary_slot": _summary_slot,
            "summary_move_cursor": _summary_move_cursor,
            "summary_ribbon_detail": _summary_ribbon_detail,
            "summary_ribbon_cursor": _summary_ribbon_cursor,
            "summary_cry": _summary_cry_file, "summary_cry_species": _summary_cry_species,
            "summary_cry_playing": _summary_cry_player != null and _summary_cry_player.playing,
            "summary_cry_play_count": _summary_cry_play_count,
            "result": _result.duplicate(true),
        }
    var a: Dictionary = _battle.get("a", {})
    var b: Dictionary = _battle.get("b", {})
    return {
        "phase": _phase, "turn": int(_battle.get("turn", 0)),
        "doubles": false, "weather": _current_weather_key(),
        "foe_species": str(b.get("species", "")), "foe_name": str(b.get("name", "")),
        "foe_level": int(b.get("level", 0)), "foe_hp": int(b.get("hp", 0)), "foe_max_hp": int(b.get("max_hp", 0)),
        "player_species": str(a.get("species", "")), "player_level": int(a.get("level", 0)),
        "player_hp": int(a.get("hp", 0)), "player_max_hp": int(a.get("max_hp", 0)),
        "player_moves": (a.get("moves", []) as Array).duplicate(),
        "transition": transition_kind, "cursor": _cursor, "move_cursor": _move_cursor,
        "bag_items": _bag_items.duplicate(), "party_size": _party_order.size(),
        "bag_cursor": _bag_cursor, "party_cursor": _party_cursor,
        "bag_pocket": _bag_pocket, "bag_pocket_key": str(BAG_POCKETS[clampi(_bag_pocket, 0, 4)]),
        "bag_pocket_label": str(BAG_POCKET_LABELS[clampi(_bag_pocket, 0, 4)]),
        "bag_pocket_items": _bag_pocket_stock(_bag_pocket),
        "bag_tag_open": _bag_tag_open, "bag_tag_key": _bag_tag_key,
        "bag_tag_anim_dir": _bag_tag_anim_dir, "bag_tag_anim_step": _bag_tag_anim_t,
        "bag_tag_anim_from": _bag_tag_anim_from,
        "bag_registered_item": _bag_registered_item,
        "party_action": _party_action_items.duplicate(), "party_action_cursor": _party_action_cursor,
        "summary_page": _summary_page, "summary_slot": _summary_slot,
        "summary_move_cursor": _summary_move_cursor,
        "summary_ribbon_detail": _summary_ribbon_detail,
        "summary_ribbon_cursor": _summary_ribbon_cursor,
        "summary_cry": _summary_cry_file, "summary_cry_species": _summary_cry_species,
        "summary_cry_playing": _summary_cry_player != null and _summary_cry_player.playing,
        "summary_cry_play_count": _summary_cry_play_count,
        "result": _result.duplicate(true),
    }

func get_dialog_text() -> String:
    if _text_idx >= 0 and _text_idx < _text_lines.size():
        return str(_text_lines[_text_idx])
    return _msg_buffer

func get_log_history() -> Array:
    return _log_history.duplicate()

func get_result() -> Dictionary:
    return _result.duplicate(true)

func set_foe(species: String, level: int) -> void:
    foe_species = species
    foe_level = level
    _setup_battle()

func force_phase(phase: String) -> void:
    _phase = phase
    _phase_t = 0

func get_asset_path(species: String, back: bool = false) -> String:
    var key := species.to_upper().replace("SPECIES_", "")
    var e: Dictionary = _battle_sprites.get(key, {})
    var rel := str(e.get("back" if back else "front", ""))
    return BATTLE_ASSET_DIR + rel if rel != "" else ""

# ---------------------------------------------------------------------------
# 菜单 / 招式 / 道具 / 换宠
# ---------------------------------------------------------------------------

func _handle_menu_input() -> void:
    var navv := _consume_nav()
    if navv == -1:
        _cursor = (_cursor + 3) % 4
    elif navv == 1:
        _cursor = (_cursor + 1) % 4
    if not _consume_action():
        return
    match _cursor:
        0: _enter_move_menu()
        1: _enter_bag_menu()
        2: _enter_party_menu()
        3: _try_run()

func _enter_move_menu() -> void:
    var a: Dictionary = _active_player_mon()
    var mv: Array = a.get("moves", []) as Array
    if mv.is_empty():
        return
    _phase = "move_menu"
    _phase_t = 0
    _move_cursor = 0

func _handle_move_input() -> void:
    var a: Dictionary = _active_player_mon()
    var mv: Array = a.get("moves", []) as Array
    if mv.is_empty():
        if doubles:
            _commit_doubles_action({"move": "", "target": -1})
        return
    var navv := _consume_nav()
    if navv == -1 or navv == -2:
        _move_cursor = (_move_cursor + mv.size() - 1) % maxi(1, mv.size())
    elif navv == 1 or navv == 2:
        _move_cursor = (_move_cursor + 1) % maxi(1, mv.size())
    if _consume_cancel():
        _enter_menu()
        return
    if _consume_action():
        var mid := str(mv[clampi(_move_cursor, 0, mv.size() - 1)])
        var pp: Dictionary = a.get("pp", {})
        if int(pp.get(mid, 0)) <= 0:
            _msg_buffer = "There's no PP left for this move!"
            _msg_t = 40
            return
        if doubles:
            var md: Dictionary = _moves.get(mid, {}) as Dictionary
            var field := str(md.get("target", "selected"))
            if field == "selected":
                var foes := BattleSim2.alive_slots(_battle, "b")
                if foes.size() > 1:
                    _pending_move_key = mid
                    _target_cursor = 0
                    _phase = "target_select"
                    _phase_t = 0
                    return
                if foes.size() == 1:
                    _commit_doubles_action({"move": mid, "target": int(foes[0])})
                    return
            _commit_doubles_action({"move": mid, "target": -1})
            return
        _pending_player_move = mid
        _begin_execute()

func _commit_doubles_action(act: Dictionary) -> void:
    if _select_slot < 0 or _select_slot > 1:
        _select_slot = 0
    if _actions_a.size() < 2:
        _actions_a = [{}, {}]
    _actions_a[_select_slot] = act
    # 找下一个尚未选择指令的存活我方槽位
    for sl in [0, 1]:
        if sl == _select_slot:
            continue
        if _actions_a[sl].is_empty() and BattleSim2.is_alive(BattleSim2.mon_at(_battle, "a", sl)):
            _select_slot = sl
            _enter_menu()
            return
    _begin_execute()

func _handle_target_input() -> void:
    var foes := BattleSim2.alive_slots(_battle, "b")
    if foes.is_empty():
        _commit_doubles_action({"move": _pending_move_key, "target": -1})
        return
    var navv := _consume_nav()
    if navv == -1 or navv == -2:
        _target_cursor = (_target_cursor + foes.size() - 1) % foes.size()
    elif navv == 1 or navv == 2:
        _target_cursor = (_target_cursor + 1) % foes.size()
    if _consume_cancel():
        _pending_move_key = ""
        _phase = "move_menu"
        _phase_t = 0
        return
    if _consume_action():
        var idx := clampi(_target_cursor, 0, foes.size() - 1)
        var tgt := int(foes[idx])
        var mk := _pending_move_key
        _pending_move_key = ""
        _commit_doubles_action({"move": mk, "target": tgt})

func _enter_bag_menu() -> void:
    _phase = "bag_menu"
    _phase_t = 0
    _bag_pocket = 0
    _bag_pocket_cursors = [0, 0, 0, 0, 0]
    _bag_cursor = 0
    _bag_tag_open = false
    _bag_tag_key = ""
    _bag_tag_anim_dir = 0
    _bag_tag_anim_t = 0
    _bag_tag_anim_from = ""
    _bag_items = BattleSim.available_item_actions(_battle, "a")

## 当前口袋的库存道具 key 列表（按原版道具 ID 升序，对应 bag 口袋：ITEMS / POKé BALLS / TMs & HMs / BERRIES / KEY ITEMS）
func _bag_pocket_stock(p: int) -> Array[String]:
    var out: Array[String] = []
    var pk := str(BAG_POCKETS[clampi(p, 0, BAG_POCKETS.size() - 1)])
    var stock := BattleSim.bag_stock(_battle, "a")
    for k in stock.keys():
        var key := str(k)
        var rec: Dictionary = _items.get(key, {}) as Dictionary
        if str(rec.get("pocket", "")).to_lower() == pk:
            out.append(key)
    out.sort_custom(func(a, b):
        return int((_items.get(a, {}) as Dictionary).get("id", 0)) < int((_items.get(b, {}) as Dictionary).get("id", 0)))
    return out

## HM 道具判定（原版 ITEM_HM01..ITEM_HM08，行首绘制 hm.png 小图标）
func _bag_is_hm(key: String) -> bool:
    var iid := int((_items.get(key, {}) as Dictionary).get("id", 0))
    return iid >= 339 and iid <= 346

## 背包列表行显示文字：树果/TM 口袋 "No.xx 名称"（原版 gText_NumberItem_TMBerry），
## HM 口袋为行首 HM 图标后的 "1 招式名"（原版 gText_NumberItem_HM：图标 x=8，CLEAR_TO 17 写号，空 5px 写招式名）
func _bag_row_label(key: String) -> String:
    var rec: Dictionary = _items.get(key, {}) as Dictionary
    var nm := str(rec.get("name", key.replace("_", " "))).to_upper()
    var pk := str(rec.get("pocket", "")).to_lower()
    if pk == "berries" or (pk == "" and _bag_pocket == 3):
        var barec: Dictionary = (_berries.get("berries", {}) as Dictionary).get(key, {}) as Dictionary
        var bid := int(barec.get("id", 0))
        if bid <= 0:
            bid = maxi(0, int(rec.get("id", 133)) - 133 + 1)
        return "No.%02d %s" % [bid, nm]
    if pk == "tmhm" or (pk == "" and _bag_pocket == 2):
        var mv := str(rec.get("tm_move", "")).to_upper().replace("_", " ")
        if mv != "":
            var iid := int(rec.get("id", 0))
            if iid >= 339 and iid <= 346:
                return "%d %s" % [iid - 338, mv]
            return "No.%02d %s" % [maxi(1, iid - 288), mv]
    return nm

## 登记“已注册道具”（原版 gSaveBlock1Ptr->registeredItem；传空串清除）
func bag_register(key: String) -> void:
    if key == "" or key.to_upper() == "NONE":
        _bag_registered_item = ""
    else:
        _bag_registered_item = BattleItems.normalize_item(key)

## 树果介绍（BERRY TAG）：按原版 PrintBerrySize 换算 0.1 英寸（20 → 0.8；0 显示 ???）
func _berry_size_text(size_raw: int) -> String:
    if size_raw <= 0:
        return "???"
    var scaled := int(1000 * size_raw / 254)
    if scaled % 10 > 4:
        scaled += 10
    var fraction := int(scaled % 100 / 10)
    var whole := int(scaled / 100)
    return "%d.%d" % [whole, fraction]

func _open_bag_tag(key: String) -> void:
    _bag_tag_open = true
    _bag_tag_key = key
    _bag_tag_anim_dir = 0
    _bag_tag_anim_t = 0
    _bag_tag_anim_from = ""

## 树果切换滚动动画（原版 Task_DisplayAnotherBerry）：返回元素显示状态
## 0=已清空未写入，1=显示旧树果数据，2=显示新树果数据
## 阈值取自原版 DISPLAY_SPEED=16：下键（BG 上滚）按名称→树果→尺寸→硬度→口味→说明依次刷新；
## 上键（BG 下滚）按说明→口味→硬度→尺寸→树果→名称逆序刷新
func _berry_tag_part_mode(kind: String, s: int) -> int:
    if _bag_tag_anim_dir == 0 or _bag_tag_anim_from == "":
        return 2
    var clear_at := 0
    var new_at := 0
    if _bag_tag_anim_dir > 0:
        match kind:
            "name": clear_at = 48; new_at = 64
            "berry": clear_at = 80; new_at = 80
            "size": clear_at = 96; new_at = 112
            "firm": clear_at = 96; new_at = 128
            "flavors": clear_at = 144; new_at = 144
            "desc1": clear_at = 160; new_at = 176
            "desc2": clear_at = 160; new_at = 192
    else:
        match kind:
            "desc2": clear_at = 48; new_at = 64
            "desc1": clear_at = 48; new_at = 80
            "flavors": clear_at = 96; new_at = 96
            "firm": clear_at = 112; new_at = 128
            "size": clear_at = 112; new_at = 144
            "berry": clear_at = 160; new_at = 160
            "name": clear_at = 176; new_at = 192
    if s < clear_at:
        return 1
    if s < new_at:
        return 0
    return 2

## 窗口文字绘制在 BG1 上，随 BG 一起按 256px 高地图循环滚动（与白窗贴图同步）
func _berry_tag_text_y(base_y: float, dy: float) -> float:
    if _bag_tag_anim_dir == 0:
        return base_y
    return fposmod(base_y + dy, float(BERRY_TAG_MAP_H))

## 树果介绍界面内：↑↓ 在同一树果口袋列表内切换（到边界停住，同原版 TryChangeDisplayedBerry），A / B 返回背包。
## 有效切换触发原版 16 帧整屏滚动动画（BG1/BG2 滚动 256px 循环 + 树果/口味环精灵随动 + 文字按阈值逐项刷新），
## 动画期间不响应输入（同原版 Task_DisplayAnotherBerry）
func _handle_bag_tag_input(navv: int) -> void:
    if _bag_tag_anim_dir != 0:
        _action_pending = false
        _cancel_pending = false
        _bag_tag_anim_t += 1
        if _bag_tag_anim_t >= BERRY_TAG_ANIM_FRAMES:
            _bag_tag_anim_dir = 0
            _bag_tag_anim_t = 0
            _bag_tag_anim_from = ""
        return
    var keys := _bag_pocket_stock(3)
    var total := keys.size()
    var moved := 0
    if total > 0:
        var cur_i := clampi(_bag_cursor, 0, total - 1)
        var pos := keys.find(_bag_tag_key)
        if pos >= 0:
            cur_i = pos
        if navv == -1 and cur_i > 0:
            cur_i -= 1
            moved = -1
        elif navv == 1 and cur_i < total - 1:
            cur_i += 1
            moved = 1
        if moved != 0:
            _bag_tag_anim_from = _bag_tag_key
            _bag_tag_anim_dir = moved
            _bag_tag_anim_t = 0
        _bag_cursor = cur_i
        _bag_pocket_cursors[3] = cur_i
        _bag_tag_key = keys[cur_i]
    if moved != 0:
        return
    var a := _consume_action()
    var b := _consume_cancel()
    if a or b:
        _bag_tag_open = false
        _bag_tag_key = ""
        _bag_tag_anim_dir = 0
        _bag_tag_anim_t = 0
        _bag_tag_anim_from = ""

func _use_bag_action(act: String) -> void:
    var item := BattleSim.item_from_action(act)
    if item.to_upper().ends_with("BALL"):
        if doubles:
            _msg_buffer = "You can't catch POKéMON in a double battle!"
            _msg_t = 40
            return
        _enter_menu()
        _begin_catch(item)
        return
    if doubles:
        _commit_doubles_action({"move": act, "target": -1})
        return
    _pending_player_move = act
    _begin_execute()

func _handle_bag_input() -> void:
    var navv := _consume_nav()
    if _bag_tag_open:
        _handle_bag_tag_input(navv)
        return
    # 原版 SwitchBagPocket：←→（或 L/R）在 5 个口袋间循环切换，各口袋独立记忆光标
    if navv == -2 or navv == 2:
        _bag_pocket_cursors[_bag_pocket] = _bag_cursor
        _bag_pocket = (_bag_pocket + (1 if navv == 2 else -1) + BAG_POCKETS.size()) % BAG_POCKETS.size()
        var new_total := _bag_pocket_stock(_bag_pocket).size()
        _bag_cursor = clampi(int(_bag_pocket_cursors[_bag_pocket]), 0, maxi(0, new_total - 1))
        _bag_pocket_cursors[_bag_pocket] = _bag_cursor
        return
    var keys := _bag_pocket_stock(_bag_pocket)
    var total := keys.size()
    if navv == -1:
        _bag_cursor = maxi(0, _bag_cursor - 1)
    elif navv == 1:
        _bag_cursor = mini(maxi(0, total - 1), _bag_cursor + 1)
    _bag_cursor = clampi(_bag_cursor, 0, maxi(0, total - 1))
    _bag_pocket_cursors[_bag_pocket] = _bag_cursor
    if _consume_cancel():
        _enter_menu()
        return
    if _consume_action() and total > 0:
        var key := keys[clampi(_bag_cursor, 0, total - 1)]
        if _bag_pocket == 3:
            _open_bag_tag(key)
            return
        if _bag_pocket == 0 or _bag_pocket == 1:
            var act := BattleSim.item_action(key)
            if act != "":
                _use_bag_action(act)
            return
        _msg_buffer = "That can't be used here!"
        _msg_t = 40

func _enter_party_menu() -> void:
    _phase = "party_menu"
    _phase_t = 0
    _party_cursor = 0
    _party_action_items = []
    _party_action_cursor = 0

func _handle_party_input() -> void:
    var navv := _consume_nav()
    if navv == -1 or navv == -2:
        _party_cursor = maxi(0, _party_cursor - 1)
    elif navv == 1 or navv == 2:
        _party_cursor = mini(_party_order.size() - 1, _party_cursor + 1)
    if _consume_cancel():
        _enter_menu()
        return
    if _consume_action() and _party_order.size() > 0:
        _open_party_action()

## 原版战斗内队伍操作菜单：可换宠时 SHIFT / SUMMARY / CANCEL（sPartyMenuAction_ShiftSummaryCancel），
## 否则 SUMMARY / CANCEL（sPartyMenuAction_SummaryCancel）；双打禁换宠故不提供 SHIFT。
func _open_party_action() -> void:
    if not doubles and _party_order.size() > 1:
        _party_action_items = [PARTY_ACTION_SHIFT, PARTY_ACTION_SUMMARY, PARTY_ACTION_CANCEL]
    else:
        _party_action_items = [PARTY_ACTION_SUMMARY, PARTY_ACTION_CANCEL]
    _party_action_cursor = 0
    _phase = "party_action"
    _phase_t = 0

func _handle_party_action_input() -> void:
    var navv := _consume_nav()
    var n := _party_action_items.size()
    if n > 0:
        if navv == -1 or navv == -2:
            _party_action_cursor = maxi(0, _party_action_cursor - 1)
        elif navv == 1 or navv == 2:
            _party_action_cursor = mini(n - 1, _party_action_cursor + 1)
    if _consume_cancel():
        _party_action_items = []
        _phase = "party_menu"
        return
    if _consume_action() and n > 0:
        var act := str(_party_action_items[clampi(_party_action_cursor, 0, n - 1)])
        match act:
            PARTY_ACTION_SHIFT:
                _party_action_shift()
            PARTY_ACTION_SUMMARY:
                _open_summary()
            _:
                _party_action_items = []
                _phase = "party_menu"

func _party_action_shift() -> void:
    _party_action_items = []
    _phase = "party_menu"
    if doubles:
        _msg_buffer = "You can't switch POKéMON in a double battle!"
        _msg_t = 40
        return
    if _party_cursor == _active_slot:
        _msg_buffer = "That's already out!"
        _msg_t = 40
        return
    if int((_party_slot_info(_party_cursor) as Dictionary).get("hp", 0)) <= 0:
        _msg_buffer = "That POKéMON can't battle!"
        _msg_t = 40
        return
    _do_switch(_party_cursor)
    _pending_player_move = ""
    _begin_execute(true)

func _open_summary() -> void:
    _summary_slot = clampi(_party_cursor, 0, maxi(0, _party_order.size() - 1))
    _summary_page = 0
    _summary_move_cursor = 0
    _summary_ribbon_detail = false
    _summary_ribbon_cursor = 0
    _party_action_items = []
    _phase = "summary"
    _phase_t = 0
    # 原版 SpriteCB_Pokemon：详情精灵出现时播放其叫声（进入详情 / 切换查看对象时）
    _play_summary_cry()

func _set_summary_page(p: int) -> void:
    _summary_page = clampi(p, 0, 3)
    _summary_ribbon_detail = false
    if _summary_page >= 2:
        var n := _summary_moves_of(_summary_slot).size()
        _summary_move_cursor = clampi(_summary_move_cursor, 0, maxi(0, n - 1))

func _exit_summary() -> void:
    _stop_summary_cry()
    _summary_ribbon_detail = false
    _phase = "party_menu"
    _phase_t = 0

func _handle_summary_input() -> void:
    var navv := _consume_nav()
    if _summary_ribbon_detail:
        var ribs: Array = _summary_mon_data(_summary_slot).get("ribbons", []) as Array
        var n := ribs.size()
        if n > 0:
            if navv == -2:
                _summary_ribbon_cursor = (_summary_ribbon_cursor + n - 1) % n
            elif navv == 2:
                _summary_ribbon_cursor = (_summary_ribbon_cursor + 1) % n
            elif navv == -1:
                if n > 6:
                    _summary_ribbon_cursor = (_summary_ribbon_cursor + n - 6) % n
            elif navv == 1:
                if n > 6:
                    _summary_ribbon_cursor = (_summary_ribbon_cursor + 6) % n
            _summary_ribbon_cursor = clampi(_summary_ribbon_cursor, 0, n - 1)
        if _consume_action() or _consume_cancel():
            _summary_ribbon_detail = false
        return
    if navv == -2:
        _set_summary_page((_summary_page + 3) % 4)
    elif navv == 2:
        _set_summary_page((_summary_page + 1) % 4)
    elif navv == -1 or navv == 1:
        if _summary_page >= 2:
            var mv := _summary_moves_of(_summary_slot)
            if not mv.is_empty():
                _summary_move_cursor = clampi(_summary_move_cursor + (1 if navv > 0 else -1), 0, mv.size() - 1)
    if _consume_action():
        if _summary_page == 0:
            _exit_summary()
            return
        if _summary_page == 1:
            _summary_ribbon_detail = true
            _summary_ribbon_cursor = 0
        elif _summary_page >= 2:
            _set_summary_page(0)
    if _consume_cancel():
        _exit_summary()

func _do_swap_active(new_slot: int) -> void:
    var foe_snapshot: Dictionary = (_battle["b"] as Dictionary).duplicate(true)
    var turn := int(_battle.get("turn", 1))
    var weather := str(_battle.get("weather", "none"))
    var weather_turns := int(_battle.get("weather_turns", 0))
    if new_slot < 0 or new_slot >= _party_order.size():
        return
    var nd: Dictionary = _party_order[new_slot] as Dictionary
    var key := str(nd.get("species", "TORCHIC")).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = _species.get(key, _species.get("TORCHIC", {}))
    var opts := {"species": key, "level": int(nd.get("level", 5)), "item": str(nd.get("item", "NONE"))}
    if nd.has("ability") and str(nd.get("ability", "")) != "":
        opts["ability"] = str(nd["ability"])
    if nd.has("hp"):
        opts["hp"] = int(nd["hp"])
    var fresh := BattleSim.new_battle(rec, opts, foe_snapshot,
        {"species": foe_species, "level": foe_level, "item": foe_item},
        {"moves_data": _moves, "chart": _chart})
    _battle = fresh
    _battle["b"] = foe_snapshot
    _battle["turn"] = turn
    _battle["weather"] = weather
    _battle["weather_turns"] = weather_turns
    (_battle["bags"] as Dictionary)["a"] = BattleSim.bag_stock(_battle, "a")
    _bag_items = BattleSim.available_item_actions(_battle, "a")
    _active_slot = new_slot
    _display_hp_a = -1

func _do_switch(new_slot: int) -> void:
    var mon_name := str((_party_order[new_slot] as Dictionary).get("species", "POKéMON"))
    _do_swap_active(new_slot)
    _msg_buffer = "Go! %s!" % mon_name
    _msg_t = 50

func _try_run() -> void:
    # 原版 CanRunFromBattle：训练家战与初始宝可梦后的第一战（BATTLE_TYPE_FIRST_BATTLE）均不可逃跑
    if first_battle or trainer_id.strip_edges() != "" or not foe_team.is_empty():
        _msg_buffer = "No! There's no running from a TRAINER battle!"
        _msg_t = 40
        return
    if doubles:
        if trainer_id.strip_edges() != "" or not foe_team.is_empty():
            _msg_buffer = "No! There's no running from a TRAINER battle!"
            _msg_t = 40
            return
        var spd_a := 0
        for sl in BattleSim2.alive_slots(_battle, "a"):
            spd_a = maxi(spd_a, int(BattleSim.speed_of(BattleSim2.mon_at(_battle, "a", sl))))
        var spd_b := 0
        for sl2 in BattleSim2.alive_slots(_battle, "b"):
            spd_b = maxi(spd_b, int(BattleSim.speed_of(BattleSim2.mon_at(_battle, "b", sl2))))
        var ok2 := false
        if spd_a >= spd_b:
            ok2 = true
        else:
            var roll2 := _rng.randi_range(0, 255)
            ok2 = roll2 < int(256.0 * float(spd_a) / float(maxi(1, spd_b)) * 0.5)
        if ok2:
            _run_ok = true
            _phase = "run"
            _phase_t = 0
            _msg_buffer = "Got away safely!"
            _msg_t = 60
        else:
            _msg_buffer = "Can't escape!"
            _msg_t = 40
            _actions_a = [{}, {}]
            _begin_execute(true)
        return
    var a: Dictionary = _battle.get("a", {})
    var b: Dictionary = _battle.get("b", {})
    var spd_a := BattleSim.speed_of(a)
    var spd_b := BattleSim.speed_of(b)
    var ok := false
    if spd_a >= spd_b:
        ok = true
    else:
        var roll := _rng.randi_range(0, 255)
        ok = roll < int(256.0 * float(spd_a) / float(maxi(1, spd_b)) * 0.5)
    if ok:
        _run_ok = true
        _phase = "run"
        _phase_t = 0
        _msg_buffer = "Got away safely!"
        _msg_t = 60
    else:
        _msg_buffer = "Can't escape!"
        _msg_t = 40
        _pending_player_move = ""
        _begin_execute(true)

# ---------------------------------------------------------------------------
# 回合执行
# ---------------------------------------------------------------------------

func _begin_execute(force_foe_only: bool = false) -> void:
    if doubles:
        _phase = "execute"
        _phase_t = 0
        var acts_a: Array = _actions_a.duplicate(true)
        while acts_a.size() < 2:
            acts_a.append({})
        if force_foe_only:
            acts_a = [{}, {}]
        var acts_b: Array = []
        for s in 2:
            var mb := BattleSim2.mon_at(_battle, "b", s)
            if BattleSim2.is_alive(mb):
                var it_act := _trainer_item_action(s)
                if it_act != "":
                    acts_b.append({"move": it_act, "target": -1})
                else:
                    acts_b.append(BattleSim2.ai_choose_action(_battle, "b", s, _rng))
            else:
                acts_b.append({"move": "", "target": -1})
        var res2 := BattleSim2.simulate_turn(_battle, acts_a, acts_b, _rng)
        var logs2: Array = res2.get("logs", []) as Array
        _log_queue = logs2.duplicate()
        _log_history.append_array(logs2)
        _exec_wait = 0
        _text_lines = []
        _text_idx = 0
        _pending_player_move = ""
        _actions_a = [{}, {}]
        return
    _phase = "execute"
    _phase_t = 0
    var foe_move := _trainer_item_action(-1)
    if foe_move == "":
        foe_move = _foe_choose_move()
    var player_move := _pending_player_move
    if force_foe_only:
        player_move = ""
    var res := BattleSim.simulate_turn(_battle, player_move, foe_move, _rng)
    var logs: Array = res.get("logs", []) as Array
    _log_queue = logs.duplicate()
    _log_history.append_array(logs)
    _exec_wait = 0
    _text_lines = []
    _text_idx = 0
    _pending_player_move = ""
    (_battle["bags"] as Dictionary)["a"] = BattleSim.bag_stock(_battle, "a")

func _tick_execute() -> void:
    if _exec_wait > 0:
        _exec_wait -= 1
        return
    if _log_queue.is_empty():
        if bool(_battle.get("finished", false)):
            _handle_battle_end()
        elif doubles:
            _begin_turn_menu()
        else:
            _enter_menu()
        return
    var line := str(_log_queue.pop_front())
    _msg_buffer = line
    _msg_t = 60
    _exec_wait = 40
    if "damage" in line.to_lower() or "点伤害" in line or "damage" in line:
        _last_damage = _extract_number(line)
        _damage_t = 38
    var low := line.to_lower()
    if "super effective" in low or "效果绝佳" in line:
        _effectiveness_text = "It's super effective!"
        _effectiveness_t = 55
    elif "not very effective" in low or "效果不理想" in line:
        _effectiveness_text = "It's not very effective…"
        _effectiveness_t = 55
    elif "no effect" in low or "没有效果" in line:
        _effectiveness_text = "It had no effect!"
        _effectiveness_t = 55
    _check_faint_during_exec()

func _extract_number(s: String) -> int:
    var digits := ""
    var started := false
    for ch in s:
        if ch >= "0" and ch <= "9":
            digits += ch
            started = true
        elif started:
            break
    return int(digits) if digits != "" else 0

func _check_faint_during_exec() -> void:
    if not _log_queue.is_empty():
        return
    if doubles:
        if BattleSim2.side_wiped(_battle, "b"):
            _log_queue.clear()
            _award_and_finish()
        elif BattleSim2.side_wiped(_battle, "a"):
            _log_queue.clear()
            _handle_player_faint()
        return
    var a: Dictionary = _battle.get("a", {})
    var b: Dictionary = _battle.get("b", {})
    if bool(b.get("fainted", false)) or int(b.get("hp", 0)) <= 0:
        _log_queue.clear()
        if not _trainer_party.is_empty() and _send_next_foe():
            _enter_menu()
            return
        _award_and_finish()
    elif bool(a.get("fainted", false)) or int(a.get("hp", 0)) <= 0:
        _log_queue.clear()
        _handle_player_faint()

func _award_and_finish() -> void:
    if doubles:
        var a0 := BattleSim2.mon_at(_battle, "a", 0)
        var b0 := BattleSim2.mon_at(_battle, "b", 0)
        var gained_total := 0
        for s in 2:
            var fm := BattleSim2.mon_at(_battle, "b", s)
            if fm.is_empty():
                continue
            var gain2 := BattleCalc.exp_gain(fm.get("rec", {}) as Dictionary, int(fm.get("level", 5)), {"participants": 1})
            gained_total += int(gain2.get("gain", 0))
        _result = {
            "outcome": "win", "doubles": true, "foe_species": str(b0.get("species", "")),
            "foe_level": int(b0.get("level", 0)), "exp_gain": gained_total,
            "player_species": str(a0.get("species", "")), "player_level": int(a0.get("level", 0)),
        }
        _text_lines = ["You defeated the opposing team!", "%s gained %d Exp. Points!" % [str(a0.get("name", "POKéMON")), gained_total]]
        _phase = "result"
        _phase_t = 0
        _text_idx = 0
        _msg_buffer = _text_lines[0]
        return
    var b: Dictionary = _battle.get("b", {})
    var a: Dictionary = _battle.get("a", {})
    var foe_rec: Dictionary = b.get("rec", {})
    var gain := BattleCalc.exp_gain(foe_rec, int(b.get("level", 5)), {"participants": 1})
    var gained := int(gain.get("gain", 0))
    _result = {
        "outcome": "win", "foe_species": str(b.get("species", "")),
        "foe_level": int(b.get("level", 0)), "exp_gain": gained,
        "player_species": str(a.get("species", "")), "player_level": int(a.get("level", 0)),
        "trainer_id": trainer_id,
    }
    _text_lines = ["Wild %s fainted!" % _foe_name(), "%s gained %d Exp. Points!" % [_lead_name(), gained]]
    _phase = "result"
    _phase_t = 0
    _text_idx = 0
    _msg_buffer = _text_lines[0]

func _handle_battle_end() -> void:
    var winner := str(_battle.get("winner", ""))
    if winner == "a":
        _award_and_finish()
    elif winner == "b":
        _handle_player_faint()
    elif doubles:
        _begin_turn_menu()
    else:
        _enter_menu()

func _handle_player_faint() -> void:
    if doubles:
        var a0d := BattleSim2.mon_at(_battle, "a", 0)
        var b0d := BattleSim2.mon_at(_battle, "b", 0)
        _result = {"outcome": "lose", "doubles": true, "foe_species": str(b0d.get("species", ""))}
        _text_lines = ["%s fainted!" % str(a0d.get("name", "POKéMON")), "You lost the battle!", "Returned to the last POKéMON Center."]
        _phase = "result"
        _phase_t = 0
        _text_idx = 0
        _msg_buffer = _text_lines[0]
        return
    var a: Dictionary = _battle.get("a", {})
    var next_slot := -1
    for i in range(_active_slot + 1, _party_order.size()):
        var nd: Dictionary = _party_order[i] as Dictionary
        if int(nd.get("hp", 1)) > 0 and not bool(nd.get("fainted", false)):
            next_slot = i
            break
    if next_slot >= 0:
        _msg_buffer = "%s fainted! Go! %s!" % [str(a.get("name", "")), str((_party_order[next_slot] as Dictionary).get("species", ""))]
        _msg_t = 50
        _do_swap_active(next_slot)
        _enter_menu()
    else:
        _result = {"outcome": "lose", "foe_species": str((_battle["b"] as Dictionary).get("species", ""))}
        _text_lines = ["%s fainted!" % str(a.get("name", "")), "You lost the battle!", "Returned to the last POKéMON Center."]
        _phase = "result"
        _phase_t = 0
        _text_idx = 0
        _msg_buffer = _text_lines[0]

# ---------------------------------------------------------------------------
# 捕获 / 逃跑 / 结算
# ---------------------------------------------------------------------------

func _begin_catch(ball: String) -> void:
    var b: Dictionary = _battle.get("b", {})
    var foe_rec: Dictionary = b.get("rec", {})
    if safari_battle:
        if safari_balls <= 0:
            _msg_buffer = "You have no SAFARI BALLS left!"
            _msg_t = 40
            return
        safari_balls -= 1
    _ball_capture = BattleCalc.capture(foe_rec, b, {"ball": ball, "turns": int(_battle.get("turn", 1))})
    _catch_ball = ball
    _ball_throw_t = 0
    _ball_shakes = 0
    _phase = "catch"
    _phase_t = 0
    _msg_buffer = "You threw a %s!" % ball.to_upper().replace("_", " ")
    _msg_t = 40

func _tick_catch() -> void:
    if _ball_throw_t < 0:
        return
    _ball_throw_t += 1
    if _ball_throw_t < 30:
        return
    if _ball_throw_t < 30 + 18 * 4:
        var elapsed := _ball_throw_t - 30
        _ball_shakes = elapsed / 18
        return
    var cap: Dictionary = _ball_capture
    var success := bool(cap.get("guaranteed", false))
    if not success:
        var th := int(cap.get("shake_threshold", 0))
        success = true
        for _i in range(4):
            if _rng.randi_range(0, 65535) >= th:
                success = false
                break
    var b: Dictionary = _battle.get("b", {})
    if success:
        var csp := str(b.get("species", ""))
        var clv := int(b.get("level", 0))
        var caught := {
            "species": csp, "level": clv, "nickname": _foe_name(),
            "item": "ITEM_NONE", "friendship": 70, "ribbons": [], "sheen": 0,
            "moves": (b.get("moves", []) as Array).duplicate(),
        }
        var in_party := false
        if _party_order.size() < 6:
            _party_order.append(caught.duplicate(true))
            in_party = true
        _result = {
            "outcome": "caught", "foe_species": csp, "foe_level": clv,
            "caught_mon": caught, "caught_in_party": in_party,
        }
        _text_lines = ["Click!", "Congratulations! You caught a %s!" % _foe_name()]
    else:
        _result = {"outcome": "catch_failed", "foe_species": str(b.get("species", ""))}
        _text_lines = ["Oh no! The %s broke free!" % _foe_name()]
    _phase = "result"
    _phase_t = 0
    _text_idx = 0
    _msg_buffer = _text_lines[0]

func _tick_result() -> void:
    if _msg_t > 0:
        _msg_t -= 1
    if _phase_t > 90 or (_phase_t > 14 and _consume_action()):
        if _text_idx + 1 < _text_lines.size():
            _text_idx += 1
            _msg_buffer = str(_text_lines[_text_idx])
            _phase_t = 0
        else:
            _finish_battle(_result)

func _tick_run() -> void:
    if _phase_t > 60:
        _finish_battle({"outcome": "run", "run_ok": _run_ok})

func _finish_battle(result: Dictionary) -> void:
    if _finished_emitted:
        return
    _finished_emitted = true
    if doubles:
        for sl in 2:
            if sl < _party_order.size():
                var md := _party_order[sl] as Dictionary
                md["hp"] = int(BattleSim2.mon_at(_battle, "a", sl).get("hp", md.get("hp", 0)))
                md["level"] = int(BattleSim2.mon_at(_battle, "a", sl).get("level", md.get("level", 5)))
                _party_order[sl] = md
    else:
        var a: Dictionary = _battle.get("a", {})
        if _active_slot >= 0 and _active_slot < _party_order.size():
            var pm: Dictionary = (_party_order[_active_slot] as Dictionary).duplicate(true)
            pm["hp"] = int(a.get("hp", 0))
            pm["level"] = int(a.get("level", int(pm.get("level", 5))))
            _party_order[_active_slot] = pm
    result["party"] = _party_order.duplicate(true)
    # 战斗结果元数据（主世界据此写回 VAR_RESULT / e 卡统计 / 续跑脚本）
    var oc_code := 0
    match str(result.get("outcome", "")):
        "win": oc_code = 1
        "lose": oc_code = 2
        "draw": oc_code = 3
        "run": oc_code = 4
        "caught": oc_code = 7
    result["outcome_code"] = oc_code
    result["turns"] = int(_battle.get("turn", 0))
    if trainer_id.strip_edges() != "":
        result["trainer_id"] = trainer_id
    if trainer_name.strip_edges() != "":
        result["trainer_name"] = trainer_name
    if ecard_battle:
        result["ecard"] = true
    if first_battle:
        result["first_battle"] = true
    if safari_battle:
        var oc := str(result.get("outcome", ""))
        result["safari_outcome"] = "caught" if oc == "caught" else ("ran" if oc == "run" else "fled")
        result["safari_balls_left"] = safari_balls
    result["return_map"] = return_map
    result["return_x"] = return_x
    result["return_y"] = return_y
    result["return_dir"] = return_dir
    _result = result
    battle_finished.emit(result)
    Engine.set_meta("battle_result", result)
    if return_to_overworld:
        # 将返回目标写入启动 meta，使 overworld._ready 加载正确地图
        Engine.set_meta("overworld_start_map", return_map)
        # 延迟到帧末切场景，避免在 _tick 中切换
        call_deferred("_do_return")

# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _char_code(ch: String) -> int:
    # 控制字符：CHAR_PP（{PP} 额外符号区连字，glyph 0x100 + 0x06）
    if ch == "\u0006":
        return 0x106
    if _charmap.has(ch):
        return int(_charmap[ch])
    var c := 0
    if ch.length() > 0:
        c = ch.unicode_at(0)
    if c >= 65 and c <= 90:
        return 0xBB + (c - 65)
    if c >= 97 and c <= 122:
        return 0xD5 + (c - 97)
    if c >= 48 and c <= 57:
        return 0xA1 + (c - 48)
    return 0

func _char_width(ch: String) -> int:
    var code := _char_code(ch)
    if code >= 0 and code < _font_widths.size():
        return maxi(1, int(_font_widths[code]))
    return 6

func _draw_text(text: String, pos: Vector2, color: Color = C_TEXT) -> void:
    if _font_tex == null:
        return
    var x := pos.x
    for i in range(text.length()):
        var ch := text.substr(i, 1)
        if ch == "\n":
            x = pos.x
            continue
        var code := _char_code(ch)
        if code < 0 or code >= 512:
            x += 6.0
            continue
        var fw := _char_width(ch)
        var src := Rect2(float(code % 16) * FONT_CELL, float(code / 16) * FONT_CELL, float(fw), FONT_GLYPH_H)
        draw_texture_rect_region(_font_tex, Rect2(x, pos.y, float(fw), FONT_GLYPH_H), src, color)
        x += float(fw)

func _char_width_in(ch: String, widths: Array) -> int:
    var code := _char_code(ch)
    if code >= 0 and code < widths.size():
        return maxi(1, int(widths[code]))
    return 6

func _text_width_in(text: String, widths: Array, spacing: float = 0.0) -> float:
    var w := 0.0
    for i in range(text.length()):
        w += float(_char_width_in(text.substr(i, 1), widths)) + spacing
    return w

## 通用字体绘制：支持指定字体贴图/字宽表、前景色与 1px 阴影
func _draw_text_font(text: String, pos: Vector2, tex: Texture2D, widths: Array, fg: Color, shadow: Color = Color(0, 0, 0, 0), spacing: float = 0.0, glyph_h: float = 0.0) -> void:
    if tex == null:
        return
    var gh := glyph_h if glyph_h > 0.0 else float(FONT_GLYPH_H)
    var n := text.length()
    if shadow.a > 0.0:
        var sx := pos.x + 1.0
        for i in range(n):
            var ch_s := text.substr(i, 1)
            var code_s := _char_code(ch_s)
            if code_s < 0 or code_s >= 512:
                sx += 6.0
                continue
            var fw_s := _char_width_in(ch_s, widths)
            var src_s := Rect2(float(code_s % 16) * FONT_CELL, float(code_s / 16) * FONT_CELL, float(fw_s), gh)
            draw_texture_rect_region(tex, Rect2(sx, pos.y + 1.0, float(fw_s), gh), src_s, shadow)
            sx += float(fw_s) + spacing
    var x := pos.x
    for i in range(n):
        var ch := text.substr(i, 1)
        var code := _char_code(ch)
        if code < 0 or code >= 512:
            x += 6.0
            continue
        var fw := _char_width_in(ch, widths)
        var src := Rect2(float(code % 16) * FONT_CELL, float(code / 16) * FONT_CELL, float(fw), gh)
        draw_texture_rect_region(tex, Rect2(x, pos.y, float(fw), gh), src, fg)
        x += float(fw) + spacing

func _wrap_lines(text: String, max_w: float, widths: Array, spacing: float = 0.0) -> Array:
    var lines: Array = []
    var space_w := float(_char_width_in(" ", widths)) + spacing
    for para in text.split("\n"):
        var cur := ""
        var cur_w := 0.0
        for word in para.split(" "):
            if word == "":
                continue
            var word_w := _text_width_in(word, widths, spacing)
            if word_w > max_w:
                # 超长单词按字符硬断
                if cur != "":
                    lines.append(cur)
                    cur = ""
                    cur_w = 0.0
                var piece := ""
                var piece_w := 0.0
                for ci in range(word.length()):
                    var ch := word.substr(ci, 1)
                    var cw := float(_char_width_in(ch, widths)) + spacing
                    if piece_w + cw > max_w and piece != "":
                        lines.append(piece)
                        piece = ""
                        piece_w = 0.0
                    piece += ch
                    piece_w += cw
                cur = piece
                cur_w = piece_w
            elif cur == "":
                cur = word
                cur_w = word_w
            elif cur_w + space_w + word_w <= max_w:
                cur += " " + word
                cur_w += space_w + word_w
            else:
                lines.append(cur)
                cur = word
                cur_w = word_w
        if cur != "":
            lines.append(cur)
    return lines

func _draw_text_wrapped_font(text: String, pos: Vector2, max_w: float, tex: Texture2D, widths: Array, fg: Color, shadow: Color = Color(0, 0, 0, 0), line_h: float = 16.0, spacing: float = 0.0) -> void:
    var lines := _wrap_lines(text, max_w, widths, spacing)
    var y := pos.y
    for ln in lines:
        _draw_text_font(str(ln), Vector2(pos.x, y), tex, widths, fg, shadow, spacing)
        y += line_h

## 原版窗口边框九宫格（24×24 = 3×3 个 8px 图块：四角固定、四边可拉伸、中心白底）
func _draw_box(rect: Rect2, fill: Color = C_WHITE) -> void:
    var tex := _get_tex(UI_DIR + "window_frame.png")
    if tex == null:
        draw_rect(rect, fill, true)
        if _border_tex != null:
            draw_texture_rect_region(_border_tex, Rect2(rect.position, Vector2(16, 8)), Rect2(0, 0, 16, 8))
            draw_texture_rect_region(_border_tex, Rect2(rect.position + Vector2(rect.size.x - 16, 0), Vector2(16, 8)), Rect2(24, 0, 16, 8))
            draw_texture_rect_region(_border_tex, Rect2(rect.position + Vector2(0, rect.size.y - 8), Vector2(16, 8)), Rect2(0, 16, 16, 8))
            draw_texture_rect_region(_border_tex, Rect2(rect.position + Vector2(rect.size.x - 16, rect.size.y - 8), Vector2(16, 8)), Rect2(24, 16, 16, 8))
        else:
            draw_rect(rect, Color(0.1, 0.2, 0.4), false, 1.0)
        return
    var w := rect.size.x
    var h := rect.size.y
    if w < 16.0 or h < 16.0:
        draw_rect(rect, fill, true)
        return
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(8, 8), Vector2(w - 16, h - 16)), Rect2(8, 8, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(8, 0), Vector2(w - 16, 8)), Rect2(8, 0, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(8, h - 8), Vector2(w - 16, 8)), Rect2(8, 16, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(0, 8), Vector2(8, h - 16)), Rect2(0, 8, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(w - 8, 8), Vector2(8, h - 16)), Rect2(16, 8, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position, Vector2(8, 8)), Rect2(0, 0, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(w - 8, 0), Vector2(8, 8)), Rect2(16, 0, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(0, h - 8), Vector2(8, 8)), Rect2(0, 16, 8, 8))
    draw_texture_rect_region(tex, Rect2(rect.position + Vector2(w - 8, h - 8), Vector2(8, 8)), Rect2(16, 16, 8, 8))

func _draw_tri(x: float, y: float, color: Color, down: bool = false) -> void:
    if down:
        draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + 7.0, y), Vector2(x + 3.5, y + 5.0)]), color)
    else:
        draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + 6.0, y + 3.5), Vector2(x, y + 7.0)]), color)

func _bg_terrain_key() -> String:
    var env := terrain
    if not ["tall_grass", "long_grass", "sand", "water", "pond_water", "rock", "cave", "building", "underwater", "plain"].has(env):
        env = "tall_grass"
    return env

func _draw_bg() -> void:
    var tex := _get_tex(BG_DIR + _bg_terrain_key() + ".png")
    if tex != null:
        draw_texture_rect_region(tex, Rect2(0, 0, VIEW_W, 112), Rect2(0, 0, 240, 112))
        draw_rect(Rect2(0, 112, VIEW_W, VIEW_H - 112), Color(0.02, 0.03, 0.05))
        return
    # 兜底：旧版程序化渐变天空/草地
    var sky_top := Color(0.42, 0.72, 0.94)
    var sky_bot := Color(0.78, 0.92, 0.98)
    for y in range(0, 96):
        var t := float(y) / 96.0
        draw_rect(Rect2(0, y, VIEW_W, 1), sky_top.lerp(sky_bot, t))
    draw_rect(Rect2(0, 78, VIEW_W, 18), Color(0.38, 0.58, 0.42))
    draw_rect(Rect2(0, 96, VIEW_W, 64), Color(0.62, 0.78, 0.50))

func _draw_bg_page(name: String) -> void:
    var tex := _get_tex(UI_DIR + name)
    if tex != null:
        draw_texture_rect_region(tex, Rect2(0, 112, 240, 48), Rect2(0, 0, 240, 48))
    else:
        draw_rect(Rect2(0, 112, VIEW_W, 48), C_WHITE)

## 按原版站位计算精灵贴图左上角：
## 中心 = sBattlerCoords + y_offset（我方背面再 +8 并封顶 104；敌方减去浮空 elevation），64×64 OAM 中心锚点取 -32
func _mon_sprite_pos(species: String, is_player: bool, slot: int = 0, is_doubles: bool = false) -> Vector2:
    var key := species.to_upper().replace("SPECIES_", "")
    var e: Dictionary = _battle_sprites.get(key, {}) as Dictionary
    var coords: Array = BATTLER_COORDS_DOUBLES if is_doubles else BATTLER_COORDS_SINGLES
    var idx := 0
    if is_doubles:
        idx = (0 if is_player else 1) + slot * 2
    else:
        idx = 0 if is_player else 1
    var c: Vector2 = coords[clampi(idx, 0, coords.size() - 1)]
    if is_player:
        var yoff := int(e.get("back_y_offset", 0))
        var cy := int(c.y) + yoff + 8
        cy = mini(cy, VIEW_H - 64 + 8)
        return Vector2(c.x - 32.0, float(cy) - 32.0)
    var fyoff := int(e.get("front_y_offset", 0))
    var elev := int(e.get("elevation", 0))
    var cy2 := int(c.y) + fyoff - elev
    return Vector2(c.x - 32.0, float(cy2) - 32.0)

func _draw_mon_sprite(species: String, pos: Vector2, back: bool, scale: float = 1.0, alpha: float = 1.0) -> void:
    var path := get_asset_path(species, back)
    if path == "":
        return
    var tex := _get_tex(path)
    if tex == null:
        return
    draw_texture_rect_region(tex, Rect2(pos, Vector2(64 * scale, 64 * scale)), Rect2(0, 0, 64, 64), Color(1, 1, 1, alpha))

func _draw_trainer_pics() -> void:
    # 敌方训练家正面 64×64：原版中心 (176,40) -> 左上 (144,8)
    var fp := _trainer_front_path()
    if fp != "":
        var ft := _get_tex(fp)
        if ft != null:
            draw_texture_rect_region(ft, Rect2(144, 8, 64, 64), Rect2(0, 0, 64, 64))
    # 玩家背面 64×64×N 帧（竖直条带）：原版中心 (80,80) -> 左上 (48,48)
    var bp := _player_back_path()
    if bp != "":
        var bt := _get_tex(bp)
        if bt != null:
            var frames := maxi(1, int(bt.get_height() / 64))
            var fr := int(_frame / 12) % frames
            draw_texture_rect_region(bt, Rect2(48, 48, 64, 64), Rect2(0, fr * 64, 64, 64))

func _draw_doubles_healthbox(side: String, slot: int) -> void:
    var mon := BattleSim2.mon_at(_battle, side, slot)
    if mon.is_empty() or not BattleSim2.is_alive(mon):
        return
    var is_player := side == "a"
    # 原版 InitBattlerHealthboxCoords 双打坐标（128×32 贴图中心）
    var center := Vector2(44, 19)
    if is_player:
        center = Vector2(159, 76) if slot == 0 else Vector2(171, 101)
    else:
        center = Vector2(44, 19) if slot == 0 else Vector2(32, 44)
    var pos := center - Vector2(32, 16)
    var hb := _get_tex(UI_DIR + ("healthbox_doubles_player.png" if is_player else "healthbox_doubles_opponent.png"))
    if hb != null:
        draw_texture_rect_region(hb, Rect2(pos, Vector2(128, 32)), Rect2(0, 0, 128, 32))
    else:
        _draw_box(Rect2(pos, Vector2(100, 26)))
    # 名字 / 等级 / HP 条：与单打共用框内偏移（玩家内区 x+12..97、对手 x+4..89）
    var nm := str(mon.get("name", "")).to_upper()
    var lv := int(mon.get("level", 0))
    _draw_text_font(nm, pos + Vector2(14 if is_player else 8, 4), _small_font_tex, _small_widths, C_HB_FG, Color(0, 0, 0, 0), 0.0, 12.0)
    var lv_txt := "Lv%d" % lv
    var lv_x := pos.x + 84.0 - _text_width_in(lv_txt, _small_widths)
    _draw_text_font(lv_txt, Vector2(lv_x, pos.y + 4.0), _small_font_tex, _small_widths, C_HB_FG, Color(0, 0, 0, 0), 0.0, 12.0)
    # HP 条（48px）
    var hp := maxi(0, int(mon.get("hp", 0)))
    var maxh := maxi(1, int(mon.get("max_hp", 1)))
    var k := "%s%d" % [side, slot]
    var raw_disp := int(_display_hp_d.get(k, hp))
    var disp := clampi(raw_disp if raw_disp >= 0 else hp, 0, maxh)
    var hpbar := _get_tex(UI_DIR + "hpbar.png")
    var hp_anim := _get_tex(UI_DIR + "hpbar_anim.png")
    var bar_x := pos.x + 40.0
    var bar_y := pos.y + 16.0
    if hpbar != null:
        draw_texture_rect_region(hpbar, Rect2(pos.x + 24.0, bar_y, 16.0, 6.0), Rect2(8, 1, 16, 6))
        var filled := int(round(clampf(float(disp) / float(maxh), 0.0, 1.0) * 48.0))
        var strip_tex := hpbar
        var strip_off := 24.0
        if filled > 24:
            strip_tex = hpbar
            strip_off = 24.0
        elif filled > 9 and hp_anim != null:
            strip_tex = hp_anim
            strip_off = 0.0
        elif hp_anim != null:
            strip_tex = hp_anim
            strip_off = 72.0
        for i in range(6):
            var seg := clampi(filled - i * 8, 0, 8)
            draw_texture_rect_region(strip_tex, Rect2(bar_x + float(i) * 8.0, bar_y, 8.0, 6.0), Rect2(strip_off + float(seg) * 8.0, 1, 8, 6))
    else:
        var ratio := clampf(float(disp) / float(maxh), 0.0, 1.0)
        draw_rect(Rect2(bar_x, bar_y, 48.0, 6.0), Color(0.2, 0.2, 0.2))
        draw_rect(Rect2(bar_x, bar_y, 48.0 * ratio, 6.0), C_HP_GREEN)

func _draw_weather_fx() -> void:
    var wk := _current_weather_key()
    if wk == "none":
        return
    var t := _frame
    match wk:
        "rain":
            var tex := _get_tex(WEATHER_DIR + "rain.png")
            if tex != null:
                for col in 14:
                    var x := float(col * 18 - 6) + float((col * 5) % 7)
                    for row in 3:
                        var y := fmod(float(row * 52 + col * 23) + float(t) * 3.2, 168.0) - 24.0
                        var fr := (col + int(t / 4)) % 6
                        draw_texture_rect_region(tex, Rect2(x, y, 16, 32), Rect2(0, fr * 32, 16, 32), Color(1, 1, 1, 0.78))
        "sandstorm":
            var tex2 := _get_tex(WEATHER_DIR + "sandstorm.png")
            if tex2 != null:
                for band in 8:
                    var y2 := float(band * 15 - 2)
                    var fr2 := (band + int(t / 4)) % 5
                    var scroll := fmod(float(t) * 2.0 + float(band) * 19.0, 64.0)
                    for k in range(5):
                        draw_texture_rect_region(tex2, Rect2(float(k) * 64.0 - scroll - 32.0, y2, 64, 16), Rect2(0, fr2 * 16, 64, 16), Color(1, 1, 1, 0.55))
        "hail":
            var s0 := _get_tex(WEATHER_DIR + "snow0.png")
            var s1 := _get_tex(WEATHER_DIR + "snow1.png")
            if s0 != null:
                for i in range(48):
                    var sx := fmod(float((i * 53) % 240) + sin(float(t) * 0.08 + float(i)) * 6.0 + 240.0, 240.0)
                    var sy := fmod(float((i * 29) % 144) + float(t) * (1.2 + float(i % 3) * 0.35), 144.0) - 8.0
                    var stex := s0
                    if s1 != null and (i + int(t / 6)) % 3 == 0:
                        stex = s1
                    draw_texture_rect_region(stex, Rect2(sx, sy, 8, 8), Rect2(0, 0, 8, 8), Color(1, 1, 1, 0.8))
        "sun":
            draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(1.0, 0.68, 0.22, 0.10))

func _draw_target_select() -> void:
    var foes := BattleSim2.alive_slots(_battle, "b")
    if foes.is_empty():
        return
    var idx := clampi(_target_cursor, 0, foes.size() - 1)
    var slot := int(foes[idx])
    var mb := BattleSim2.mon_at(_battle, "b", slot)
    var sp := str(mb.get("species", ""))
    var p := _mon_sprite_pos(sp, false, slot, true)
    var cx := p.x + 32.0
    var top := maxf(2.0, p.y + 2.0)
    # 红色倒三角（带白边）
    draw_colored_polygon(PackedVector2Array([Vector2(cx - 8.0, top), Vector2(cx + 8.0, top), Vector2(cx, top + 9.0)]), C_WHITE)
    draw_colored_polygon(PackedVector2Array([Vector2(cx - 5.0, top + 1.5), Vector2(cx + 5.0, top + 1.5), Vector2(cx, top + 7.0)]), Color(0.88, 0.12, 0.10))

func _draw_healthbox(mon: Dictionary, is_player: bool) -> void:
    var pos := HB_PLY_POS if is_player else HB_OPP_POS
    var hb_name := "healthbox_singles_player.png" if is_player else "healthbox_singles_opponent.png"
    var hb := _get_tex(UI_DIR + hb_name)
    if hb != null:
        var hh := 40.0 if is_player else 32.0
        draw_texture_rect_region(hb, Rect2(pos, Vector2(128, hh)), Rect2(0, 0, 128, hh))
    else:
        _draw_box(Rect2(pos, Vector2(106, 46 if is_player else 34)))
        draw_rect(Rect2(pos + Vector2(6, 18), Vector2(94, 7)), Color(0.55, 0.55, 0.55))

    # ---- 名字 / 等级（FONT_SMALL）----
    var nm := str(mon.get("name", "")).to_upper()
    var lv := int(mon.get("level", 0))
    var name_pos := pos + (Vector2(14, 5) if is_player else Vector2(8, 4))
    _draw_text_font(nm, name_pos, _small_font_tex, _small_widths, C_HB_FG, Color(0, 0, 0, 0), 0.0, 13.0)
    var lv_txt := "Lv%d" % lv
    var lv_x := pos.x + 84.0 - _text_width_in(lv_txt, _small_widths)
    _draw_text_font(lv_txt, Vector2(lv_x, name_pos.y), _small_font_tex, _small_widths, C_HB_FG, Color(0, 0, 0, 0), 0.0, 13.0)

    # ---- HP 条：原版 hpbar / hpbar_anim 分段拼接（6 段 × 8px = 48px）----
    var hp := maxi(0, int(mon.get("hp", 0)))
    var maxh := maxi(1, int(mon.get("max_hp", 1)))
    var raw_disp := _display_hp_a if is_player else _display_hp_b
    var disp := clampi(raw_disp if raw_disp >= 0 else hp, 0, maxh)
    var hpbar := _get_tex(UI_DIR + "hpbar.png")
    var hp_anim := _get_tex(UI_DIR + "hpbar_anim.png")
    var bar_x := pos.x + 40.0
    var bar_y := pos.y + 17.0
    if hpbar != null:
        draw_texture_rect_region(hpbar, Rect2(pos.x + 24.0, bar_y, 16.0, 6.0), Rect2(8, 1, 16, 6))
        var filled := int(round(clampf(float(disp) / float(maxh), 0.0, 1.0) * 48.0))
        var strip_tex := hpbar
        var strip_off := 24.0
        if filled > 24:
            strip_tex = hpbar
            strip_off = 24.0
        elif filled > 9 and hp_anim != null:
            strip_tex = hp_anim
            strip_off = 0.0
        elif hp_anim != null:
            strip_tex = hp_anim
            strip_off = 72.0
        for i in range(6):
            var seg := clampi(filled - i * 8, 0, 8)
            draw_texture_rect_region(strip_tex, Rect2(bar_x + float(i) * 8.0, bar_y, 8.0, 6.0), Rect2(strip_off + float(seg) * 8.0, 1, 8, 6))
    else:
        var ratio := clampf(float(disp) / float(maxh), 0.0, 1.0)
        var hc := C_HP_GREEN
        if ratio < 0.2:
            hc = C_HP_RED
        elif ratio < 0.5:
            hc = C_HP_YELLOW
        draw_rect(Rect2(pos.x + 16.0, bar_y, 48.0, 6.0), Color(0.2, 0.2, 0.2))
        draw_rect(Rect2(pos.x + 16.0, bar_y, 48.0 * ratio, 6.0), hc)

    # ---- 我方经验条：expbar 分段拼接（8 段 × 8px = 64px）----
    if is_player:
        var exp_tex := _get_tex(UI_DIR + "expbar.png")
        if exp_tex != null:
            var exp_in := int(mon.get("exp_in_level", 0))
            var exp_total := int(mon.get("exp_total", 0))
            var exp_next := BattleCalc.exp_for_level(str(mon.get("growth_rate", "medium_fast")), mini(100, lv + 1))
            var er := clampf(float(exp_in) / float(maxi(1, exp_next - exp_total)), 0.0, 1.0)
            var efilled := int(round(er * 64.0))
            for i in range(8):
                var eseg := clampi(efilled - i * 8, 0, 8)
                draw_texture_rect_region(exp_tex, Rect2(pos.x + 32.0 + float(i) * 8.0, pos.y + 32.0, 8.0, 6.0), Rect2(float(eseg) * 8.0, 0, 8, 6))
        else:
            var exp_in2 := int(mon.get("exp_in_level", 0))
            var exp_total2 := int(mon.get("exp_total", 0))
            var exp_next2 := BattleCalc.exp_for_level(str(mon.get("growth_rate", "medium_fast")), mini(100, lv + 1))
            var er2 := clampf(float(exp_in2) / float(maxi(1, exp_next2 - exp_total2)), 0.0, 1.0)
            draw_rect(Rect2(pos.x + 20.0, pos.y + 34.0, 64.0, 4.0), Color(0.5, 0.5, 0.5))
            draw_rect(Rect2(pos.x + 20.0, pos.y + 34.0, 64.0 * er2, 4.0), C_EXP_BLUE)

func _draw() -> void:
    if _phase == "bag_menu":
        _draw_bag_screen()
        return
    if _phase == "party_menu":
        _draw_party_screen()
        return
    if _phase == "party_action":
        _draw_party_screen()
        _draw_party_action_menu()
        return
    if _phase == "summary":
        _draw_summary_screen()
        return
    _draw_bg()
    var foe_sp := ""
    var pl_sp := ""
    if doubles:
        foe_sp = str(BattleSim2.mon_at(_battle, "b", 0).get("species", foe_species))
        pl_sp = str(BattleSim2.mon_at(_battle, "a", 0).get("species", ""))
    else:
        var a0: Dictionary = _battle.get("a", {})
        var b0: Dictionary = _battle.get("b", {})
        foe_sp = str(b0.get("species", foe_species))
        pl_sp = str(a0.get("species", ""))
    if _phase == "transition":
        _draw_transition(foe_sp, pl_sp)
        return
    var show_trainers := _phase == "intro" and trainer_id.strip_edges() != "" and _intro_step == 0
    if doubles:
        if show_trainers:
            _draw_trainer_pics()
        else:
            # 敌方前后排（右后、左前）→ 我方前后排
            for s in [1, 0]:
                var mb := BattleSim2.mon_at(_battle, "b", s)
                if BattleSim2.is_alive(mb):
                    var spb := str(mb.get("species", ""))
                    _draw_mon_sprite(spb, _mon_sprite_pos(spb, false, s, true), false)
            for s2 in [0, 1]:
                var ma := BattleSim2.mon_at(_battle, "a", s2)
                if BattleSim2.is_alive(ma):
                    var spa := str(ma.get("species", ""))
                    _draw_mon_sprite(spa, _mon_sprite_pos(spa, true, s2, true), true)
        _draw_weather_fx()
        for s3 in 2:
            _draw_doubles_healthbox("b", s3)
        for s4 in 2:
            _draw_doubles_healthbox("a", s4)
    else:
        var a: Dictionary = _battle.get("a", {})
        var b: Dictionary = _battle.get("b", {})
        var cap_hide_foe := _phase == "catch" and _ball_throw_t >= 22
        if show_trainers:
            _draw_trainer_pics()
        else:
            if not cap_hide_foe:
                _draw_mon_sprite(foe_sp, _mon_sprite_pos(foe_sp, false, 0, false), false)
            if pl_sp != "":
                _draw_mon_sprite(pl_sp, _mon_sprite_pos(pl_sp, true, 0, false), true)
        _draw_weather_fx()
        _draw_healthbox(b, false)
        _draw_healthbox(a, true)

    var msg := _msg_buffer if _msg_buffer != "" else _current_line()
    if _phase == "target_select":
        msg = "Choose a target."
    if _phase == "menu":
        _draw_bg_page("action_bg.png")
        var prompt := "What will %s do?" % _prompt_mon_name()
        _draw_text_wrapped_font(prompt, Vector2(13, 120), 100.0, _font_tex, _font_widths, C_MSG_FG, C_MSG_SHADOW, 16.0)
        _draw_menu()
    elif _phase == "move_menu":
        _draw_bg_page("moves_bg.png")
        _draw_move_menu()
    else:
        _draw_bg_page("textbox_bg.png")
        if msg != "":
            _draw_text_wrapped_font(msg, Vector2(20, 120), 204.0, _font_tex, _font_widths, C_MSG_FG, C_MSG_SHADOW, 16.0)

    if _phase == "execute" or _phase == "intro" or _phase == "result" or _phase == "target_select":
        _draw_tri(215.0, 146.0, C_MSG_SHADOW, true)
        _draw_tri(214.0, 145.0, C_MSG_FG, true)
    if _phase == "target_select":
        _draw_target_select()
    if _damage_t > 0 and _last_damage > 0:
        _draw_text_font(str(_last_damage), Vector2(118, 26), _small_font_tex, _small_widths, Color(0.86, 0.18, 0.14, 1), Color(1, 1, 1, 1), 0.0, 13.0)
    if _effectiveness_t > 0:
        _draw_text_wrapped_font(_effectiveness_text, Vector2(150, 98), 84.0, _small_font_tex, _small_widths, C_MSG_FG, C_MSG_SHADOW, 12.0)
    if _phase == "catch" and _ball_throw_t >= 0:
        _draw_ball_catch()

func _current_line() -> String:
    if _text_idx >= 0 and _text_idx < _text_lines.size():
        return str(_text_lines[_text_idx])
    return ""

func _draw_text_wrapped(text: String, pos: Vector2, max_w: float, color: Color = C_TEXT) -> void:
    var line := ""
    var x := pos.x
    var y := pos.y
    for i in range(text.length()):
        var ch := text.substr(i, 1)
        if ch == "\n" or x + _char_width(ch) > pos.x + max_w:
            _draw_text(line, Vector2(pos.x, y), color)
            line = ""
            y += 16
            x = pos.x
        if ch != "\n":
            line += ch
            x += _char_width(ch) + 1
    if line != "":
        _draw_text(line, Vector2(pos.x, y), color)

func _draw_menu() -> void:
    var labels := ["FIGHT", "BAG", "POKéMON", "RUN"]
    var col_x := [134.0, 186.0]
    var row_y := [120.0, 136.0]
    for i in range(labels.size()):
        var xx: float = col_x[i % 2]
        var yy: float = row_y[i / 2]
        if _cursor == i:
            _draw_tri(xx - 10.0, yy + 4.0, C_MENU_FG)
        _draw_text_font(labels[i], Vector2(xx, yy), _font_tex, _font_widths, C_MENU_FG, C_MENU_SHADOW)

func _draw_move_menu() -> void:
    var a: Dictionary = _active_player_mon()
    var mv: Array = a.get("moves", []) as Array
    var pp: Dictionary = a.get("pp", {}) as Dictionary
    var maxpp: Dictionary = a.get("max_pp", {}) as Dictionary
    # 左侧大窗口：2×2 招式名（原版 FONT_NARROW，小号字体）
    var col_x := [16.0, 88.0]
    var row_y := [121.0, 137.0]
    for i in range(mv.size()):
        var mid := str(mv[i])
        var md: Dictionary = _moves.get(mid, {})
        var xx: float = col_x[i % 2]
        var yy: float = row_y[i / 2]
        if _move_cursor == i:
            _draw_tri(xx - 8.0, yy + 4.0, C_MENU_FG)
        var mname := str(md.get("name", mid)).to_upper()
        while mname.length() > 1 and _text_width_in(mname, _small_widths) > 66.0:
            mname = mname.substr(0, mname.length() - 1)
        _draw_text_font(mname, Vector2(xx, yy), _small_font_tex, _small_widths, C_MENU_FG, C_MENU_SHADOW, 0.0, 13.0)
    # 右侧小窗口：选中招式的 PP 与属性（两行）
    if _move_cursor >= 0 and _move_cursor < mv.size():
        var sel := str(mv[_move_cursor])
        var smd: Dictionary = _moves.get(sel, {})
        var info_x := 172.0
        _draw_text_font("PP %d/%d" % [int(pp.get(sel, 0)), int(maxpp.get(sel, 0))], Vector2(info_x, 122.0), _small_font_tex, _small_widths, C_MENU_FG, C_MENU_SHADOW, 0.0, 13.0)
        var tname := str(smd.get("type", "NORMAL")).to_upper()
        while tname.length() > 1 and _text_width_in(tname, _small_widths) > 58.0:
            tname = tname.substr(0, tname.length() - 1)
        _draw_text_font(tname, Vector2(info_x, 136.0), _small_font_tex, _small_widths, C_MENU_FG, C_MENU_SHADOW, 0.0, 13.0)

## BAG 界面（原版背包整屏：条纹底图 + 口袋页签 + 左侧背包/道具图标 + 右侧列表 + 下方说明框）
func _draw_bag_screen() -> void:
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
    if _bag_tag_open:
        _draw_berry_tag_screen()
        _draw_menu_msg_overlay()
        return
    var bg := _get_tex(MENU_DIR + "bag_bg.png")
    if bg != null:
        draw_texture(bg, Vector2.ZERO)
    # 口袋指示方块：原版 DrawPocketIndicatorSquare —— tile 0x2B 覆盖在当前口袋 (5+p,3) → (40+8p,24)
    var dot_on := _get_tex(MENU_DIR + "pocket_dot_on.png")
    if dot_on != null:
        draw_texture(dot_on, Vector2(40.0 + 8.0 * float(clampi(_bag_pocket, 0, 4)), 24.0))
    # 口袋名页签（原版 WIN_POCKET_NAME (4,1) 8×2：FONT_NORMAL 黑字 + 金色阴影）
    var tab := str(BAG_POCKET_LABELS[clampi(_bag_pocket, 0, 4)])
    var tab_w := _text_width_in(tab, _font_widths)
    _draw_text_font(tab, Vector2(32.0 + (64.0 - tab_w) * 0.5, 9.0), _font_tex, _font_widths,
        Color(0, 0, 0, 1), Color(189.0 / 255.0, 156.0 / 255.0, 90.0 / 255.0), 0.0, 16.0)
    # 口袋切换箭头（原版 sBagScrollArrowsTemplate：左右弯曲红箭头中心 (28,16) / (100,16) → 左上 (20,8) / (92,8)）
    var arrows := _get_tex(MENU_DIR + "bag_arrows.png")
    if arrows != null:
        draw_texture_rect_region(arrows, Rect2(20, 8, 16, 16), Rect2(0, 0, 16, 16))
        draw_texture_rect_region(arrows, Rect2(92, 8, 16, 16), Rect2(0, 16, 16, 16))
    # 左侧背包图案（5 个口袋各自的背包帧 64×320，原点 (36,34)；旧 bag_items 回退）
    # 原版 item_menu.c：女主(saveBlock2.playerGender==FEMALE)改用 bag_female.png 背包精灵（绿色款），
    # 男主用 bag_male.png；背景调色板男女前 32 色相同，仅背包图形不同。
    var bag_female := player_trainer_pic.to_lower() == "may"
    var pocket_key := "bag_pockets_female.png" if bag_female else "bag_pockets.png"
    var pocket_tex := _get_tex(MENU_DIR + pocket_key)
    if pocket_tex == null:
        pocket_tex = _get_tex(MENU_DIR + "bag_pockets.png")
    if pocket_tex != null:
        draw_texture_rect_region(pocket_tex, Rect2(36, 34, 64, 64),
            Rect2(0, float(clampi(_bag_pocket, 0, 4)) * 64.0, 64, 64))
    else:
        var bag_tex := _get_tex(MENU_DIR + ("bag_items_female.png" if bag_female else "bag_items.png"))
        if bag_tex == null:
            bag_tex = _get_tex(MENU_DIR + "bag_items.png")
        if bag_tex != null:
            draw_texture(bag_tex, Vector2(36, 34))
    var keys := _bag_pocket_stock(_bag_pocket)
    var stock := BattleSim.bag_stock(_battle, "a")
    var sel_key := ""
    if not keys.is_empty():
        sel_key = keys[clampi(_bag_cursor, 0, keys.size() - 1)]
        var itex := _get_tex(MENU_DIR + "items/" + sel_key + ".png")
        if itex != null:
            # 原版 AddBagItemIconSprite：32×32 OAM 中心 (24,88) → 左上 (8,72)，24×24 图贴 OAM 左上
            draw_texture_rect(itex, Rect2(8, 72, 24, 24), false)
    # 右侧列表：原版 WIN_ITEM_LIST (112,16) 120×128，最多显示 8 行，行高 15
    var shown := 8
    var total := keys.size()
    var start_i := clampi(_bag_cursor - 3, 0, maxi(0, total - shown))
    if _bag_cursor < start_i:
        start_i = _bag_cursor
    if _bag_cursor >= start_i + shown:
        start_i = _bag_cursor - shown + 1
    var list_fg := Color(0.05, 0.05, 0.05, 1)
    var list_sh := Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0, 1)
    for j in range(shown):
        var idx := start_i + j
        if idx >= total:
            break
        var key := keys[idx]
        var nm := _bag_row_label(key)
        # 原版 ListMenu：首行 y = upText_Y(1) + 16（窗口顶） = 17，行高 15；文字 x=8 → 112+8=120
        var yy := 17.0 + float(j) * 15.0
        if idx == _bag_cursor:
            _draw_tri(112.0, yy + 4.0, Color(0.05, 0.05, 0.05, 1))
        # 原版 BagMenu_ItemPrintCallback：HM 行在窗口内 (8, y-1) 画 16×16 HM 图标 → 屏幕 (120, 16+15j)，
        # 名称经 CLEAR_TO 17 后从窗口 x=25 开始（屏幕 137）
        var row_x := 120.0
        if _bag_pocket == 2 and _bag_is_hm(key):
            var hm_tex := _get_tex(MENU_DIR + "hm.png")
            if hm_tex != null:
                draw_texture(hm_tex, Vector2(120.0, 16.0 + float(j) * 15.0))
            row_x += 17.0
        # 行宽超限时截断，给右侧数量列让位（数量右对齐窗内 x=119 → 231）；
        # 原版 KEY ITEMS 口袋与重要道具（HM01–HM08，importance=1）不显示数量，改显示已注册 SEL 图标
        var show_qty := _bag_pocket != 4 and not (_bag_pocket == 2 and _bag_is_hm(key))
        var label_max := 111.0 - (row_x - 120.0) if not show_qty else (96.0 - (row_x - 120.0))
        while nm.length() > 1 and _text_width_in(nm, _narrow_widths) > label_max:
            nm = nm.substr(0, nm.length() - 1)
        _draw_text_font(nm, Vector2(row_x, yy), _narrow_font_tex, _narrow_widths, list_fg, list_sh, 0.0, 12.0)
        if show_qty:
            var qty := "×%d" % int(stock.get(key, 0))
            var qw := _text_width_in(qty, _narrow_widths)
            _draw_text_font(qty, Vector2(231.0 - qw, yy), _narrow_font_tex, _narrow_widths, list_fg, list_sh, 0.0, 12.0)
        elif _bag_registered_item != "" and _bag_registered_item == key:
            # 原版已注册道具图标 sRegisteredSelect_Gfx：窗口内 (96, y-1) 24×16 → 屏幕 (208, 16+15j)
            var sel_tex := _get_tex(MENU_DIR + "select_button.png")
            if sel_tex != null:
                draw_texture(sel_tex, Vector2(208.0, 16.0 + float(j) * 15.0))
    # 滚动提示（原版 AddScrollIndicatorArrowPairParameterized(UP, 172, 12, 148)：上下弯曲红箭头
    # 中心 (172,12)/(172,148) → 左上 (164,4)/(164,140)，顶到底时对应箭头隐藏）
    if arrows != null and total > shown:
        if start_i > 0:
            draw_texture_rect_region(arrows, Rect2(164, 4, 16, 16), Rect2(0, 32, 16, 16))
        if start_i + shown < total:
            draw_texture_rect_region(arrows, Rect2(164, 140, 16, 16), Rect2(0, 48, 16, 16))
    # 下方说明框（原版 WIN_DESCRIPTION (0,104) 112×48，FONT_NORMAL 黑字浅灰阴影）
    if sel_key != "":
        var rec2: Dictionary = _items.get(sel_key, {}) as Dictionary
        var desc := str(rec2.get("desc_en", ""))
        if desc == "":
            desc = str(rec2.get("desc", ""))
        # 原版 WIN_DESCRIPTION 打印起点 (3,1) → (3,105)
        _draw_text_wrapped_font(desc, Vector2(3, 105), 104.0, _font_tex, _font_widths,
            Color(0.06, 0.06, 0.06, 1), Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0, 1), 14.0)
    _draw_menu_msg_overlay()

## 树果介绍（BERRY TAG，原版 berry_tag_screen.c）：原版标签卡背景 + 64×64 树果大图 + No.xx 名称 /
## SIZE / FIRM 数值 + 5 个口味椭圆环（有该口味才显示）+ 两行原版树果说明；↑↓ 切换同一树果口袋内的树果。
## 切换时复刻原版 Task_DisplayAnotherBerry 的整屏滚动过渡：BG1 窗口层 + BG2 标签卡按 256px 高图块地图
## 每帧上/下滚 16px（16 帧滚满一圈回位），树果与口味环精灵同步移动，文字按原版阈值逐项清空/刷新。
func _draw_berry_tag_screen() -> void:
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
    var bg := _get_tex(MENU_DIR + "berry_tag_bg.png")
    var animating := _bag_tag_anim_dir != 0
    var s := _bag_tag_anim_t * 16
    var dy := 0
    if animating:
        dy = -s if _bag_tag_anim_dir > 0 else s
        # 底层 BG3：原版整屏 tile 0x42 蓝纹背景固定不动（之前误填黑色，滚动时露出大片黑边）
        var floor_tex := _get_tex(MENU_DIR + "berry_tag_floor.png")
        if floor_tex != null:
            draw_texture_rect(floor_tex, Rect2(0, 0, VIEW_W, VIEW_H), true)
        # 上层 BG1 白窗 + BG2 标签卡：240×256 透明滚动地图循环滚动（透明处露出蓝纹底）
        var scroll_tex := _get_tex(MENU_DIR + "berry_tag_scroll.png")
        if scroll_tex != null:
            _draw_berry_tag_bg_scrolled(scroll_tex, -dy)
        elif bg != null:
            draw_texture(bg, Vector2.ZERO)
    elif bg != null:
        draw_texture(bg, Vector2.ZERO)
    var c_title := Color(65.0 / 255.0, 32.0 / 255.0, 0.0, 1.0)
    var c_title_sh := Color(189.0 / 255.0, 131.0 / 255.0, 65.0 / 255.0, 1.0)
    var c_tag := Color(98.0 / 255.0, 98.0 / 255.0, 98.0 / 255.0, 1.0)
    var c_tag_sh := Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0, 1.0)
    var bdict: Dictionary = _berries.get("berries", {}) as Dictionary
    var new_rec: Dictionary = bdict.get(_bag_tag_key, {}) as Dictionary
    var old_rec: Dictionary = bdict.get(_bag_tag_anim_from, {}) as Dictionary
    if new_rec.is_empty() and old_rec.is_empty():
        _draw_berry_tag_title(bg, animating, c_title, c_title_sh)
        return
    # 名称窗 (11,4) 8×2 → (88,32) 64×16：No.xx 名称（原版打印 (0,1) → 88,33）
    var m_name := _berry_tag_part_mode("name", s)
    var name_rec: Dictionary = old_rec if m_name == 1 else new_rec
    if m_name != 0 and not name_rec.is_empty():
        var nm_txt := "No.%02d %s" % [int(name_rec.get("id", 1)), str(name_rec.get("name", ""))]
        _draw_text_font(nm_txt, Vector2(88.0, _berry_tag_text_y(33.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
    # 树果大图 64×64（原版 CreateBerryTagSprite 中心 (56,64) → 左上 (24,32)；OBJ 不随地图循环）
    var m_berry := _berry_tag_part_mode("berry", s)
    if m_berry != 0:
        var bkey := _bag_tag_anim_from if m_berry == 1 else _bag_tag_key
        var btex := _get_tex(MENU_DIR + "berries/" + bkey + ".png")
        if btex != null:
            draw_texture(btex, Vector2(24.0, 32.0 + float(dy)))
    # 尺寸 / 硬度窗 (11,7) 18×4 → (88,56) 144×32：SIZE / 值 y=57，FIRM / 值 y=73（标签 x=88 / 值 x=128）
    var m_size := _berry_tag_part_mode("size", s)
    if m_size != 0:
        var size_rec: Dictionary = old_rec if m_size == 1 else new_rec
        if not size_rec.is_empty():
            _draw_text_font("SIZE /", Vector2(88.0, _berry_tag_text_y(57.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
            _draw_text_font(_berry_size_text(int(size_rec.get("size", 0))), Vector2(128.0, _berry_tag_text_y(57.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
    var m_firm := _berry_tag_part_mode("firm", s)
    if m_firm != 0:
        var firm_rec: Dictionary = old_rec if m_firm == 1 else new_rec
        if not firm_rec.is_empty():
            _draw_text_font("FIRM /", Vector2(88.0, _berry_tag_text_y(73.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
            var firm_txt := str(firm_rec.get("firmness_name", ""))
            if firm_txt == "":
                firm_txt = "???"
            _draw_text_font(firm_txt, Vector2(128.0, _berry_tag_text_y(73.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
    # 口味椭圆环（OBJ 不随地图循环）：SPICY 64 / DRY 104 / SWEET 144 / BITTER 184 / SOUR 224，中心 y=116 → 左上 (x-32,84)
    var ring := _get_tex(MENU_DIR + "flavor_circle.png")
    var m_flavor := _berry_tag_part_mode("flavors", s)
    if ring != null and m_flavor != 0:
        var flavor_rec: Dictionary = old_rec if m_flavor == 1 else new_rec
        if not flavor_rec.is_empty():
            var fl: Dictionary = flavor_rec.get("flavors", {}) as Dictionary
            var fl_names := ["spicy", "dry", "sweet", "bitter", "sour"]
            var fl_x := [64.0, 104.0, 144.0, 184.0, 224.0]
            for i in range(5):
                if bool(fl.get(fl_names[i], false)):
                    draw_texture(ring, Vector2(fl_x[i] - 32.0, 84.0 + float(dy)))
    # 说明窗 (4,14) 25×4 → (32,112) 200×32：两行说明（第 1 行 y=113，第 2 行 y=129，x=32）
    var m_d1 := _berry_tag_part_mode("desc1", s)
    if m_d1 != 0:
        var d1_rec: Dictionary = old_rec if m_d1 == 1 else new_rec
        var line1 := str(d1_rec.get("description1", ""))
        if line1 != "":
            _draw_text_font(line1, Vector2(32.0, _berry_tag_text_y(113.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
    var m_d2 := _berry_tag_part_mode("desc2", s)
    if m_d2 != 0:
        var d2_rec: Dictionary = old_rec if m_d2 == 1 else new_rec
        var line2 := str(d2_rec.get("description2", ""))
        if line2 != "":
            _draw_text_font(line2, Vector2(32.0, _berry_tag_text_y(129.0, dy)), _font_tex, _font_widths, c_tag, c_tag_sh, 0.0, 16.0)
    # 原版 BG0（标题条 + 标题窗）最高优先级、不随 BG1/BG2 与 OBJ 滚动：最后绘制压住滚动内容
    _draw_berry_tag_title(bg, animating, c_title, c_title_sh)

## 树果介绍标题：BG0 标题条（动画时重绘覆盖滚动层）+ 标题窗 (2,0) 8×2 → (16,0) 64×16 的 BERRY TAG
## （深棕字 + 棕黄影；原版打印 (GetStringCenterAlignXOffset(...,0x40), 1) → 像素 y=1）
func _draw_berry_tag_title(bg: Texture2D, animating: bool, c_title: Color, c_sh: Color) -> void:
    if bg != null and animating:
        draw_texture_rect_region(bg, Rect2(0, 0, VIEW_W, 16), Rect2(0, 0, VIEW_W, 16))
    var ttl := "BERRY TAG"
    var tw := _text_width_in(ttl, _font_widths)
    _draw_text_font(ttl, Vector2(16.0 + (64.0 - tw) * 0.5, 1.0), _font_tex, _font_widths, c_title, c_sh, 0.0, 16.0)

## 树果切换动画滚动层（原版 BG1 窗口白底 + BG2 标签卡，240×256 透明图）：按 256px 高图块地图
## 纵向循环滚动。屏幕 y 显示地图行 (y + v) mod 256：下键（下一只）v=+s 内容上移；上键 v=-s 内容下移；
## 透明区域透出下层固定的 BG3 蓝纹底（不再出现黑边）
func _draw_berry_tag_bg_scrolled(tex: Texture2D, v: int) -> void:
    var vh := BERRY_TAG_MAP_H
    var base0 := posmod(-v, vh)
    for base in [base0 - vh, base0]:
        var y0: int = maxi(int(base), 0)
        var y1: int = mini(int(base) + vh, VIEW_H)
        if y1 > y0:
            var src_y: int = y0 - int(base)
            draw_texture_rect_region(tex, Rect2(0, y0, VIEW_W, y1 - y0), Rect2(0, src_y, VIEW_W, y1 - y0))

## POKéMON（队伍）界面（原版 6 槽位：左大框 + 右 5 条 + Cancel 按钮）
func _draw_party_screen() -> void:
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 1))
    var bg := _get_tex(MENU_DIR + "party_bg.png")
    if bg != null:
        draw_texture(bg, Vector2.ZERO)
    var empty_tex := _get_tex(MENU_DIR + "slot_wide_empty.png")
    var ball_tex := _get_tex(MENU_DIR + "pokeball.png")
    for i in range(6):
        var is_main := i == 0
        var box_pos := Vector2(8, 24) if is_main else Vector2(96.0, 8.0 + float(i - 1) * 24.0)
        var n_party := _party_order.size()
        if i >= n_party:
            if not is_main and empty_tex != null:
                draw_texture(empty_tex, box_pos)
            continue
        var info := _party_slot_info(i)
        var hp := int(info.get("hp", 0))
        var max_hp := maxi(1, int(info.get("max_hp", 1)))
        var suffix := ""
        if hp <= 0:
            suffix = "_sel_faint" if i == _party_cursor else "_faint"
        elif i == _party_cursor:
            suffix = "_sel"
        var box_tex := _get_tex(MENU_DIR + ("slot_main" if is_main else "slot_wide") + suffix + ".png")
        if box_tex != null:
            draw_texture(box_tex, box_pos)
        # 精灵球（关闭帧，32×32 OAM 中心；原版 subpriority 8 在图标（4）之下，先画）
        var ball_center := Vector2(16, 34) if is_main else Vector2(102.0, 25.0 + float(i - 1) * 24.0)
        if ball_tex != null:
            draw_texture_rect_region(ball_tex, Rect2(ball_center - Vector2(16, 16), Vector2(32, 32)), Rect2(0, 0, 32, 32))
        # 宝可梦小图标（32×32 首帧）
        var sp_key := str(info.get("species", "")).to_upper().replace("SPECIES_", "")
        var icon := _get_tex(MENU_DIR + "icons/" + sp_key + ".png")
        var icon_center := Vector2(16, 40) if is_main else Vector2(104.0, 18.0 + float(i - 1) * 24.0)
        if icon != null:
            draw_texture_rect_region(icon, Rect2(icon_center - Vector2(16, 16), Vector2(32, 32)), Rect2(0, 0, 32, 32))
        # 文字配色：白字 + 灰阴影（原版 sFontColorTable[0]）
        var fg := Color(1, 1, 1, 1)
        var sh := Color(115.0 / 255.0, 115.0 / 255.0, 115.0 / 255.0, 1)
        var nm := str(info.get("name", "")).to_upper()
        var lv := "Lv%d" % int(info.get("level", 5))
        var name_pos: Vector2
        var lv_pos: Vector2
        var bar_x: float
        var bar_y: float
        if is_main:
            name_pos = Vector2(32, 34)
            lv_pos = Vector2(40, 44)
            bar_x = 32.0
            bar_y = 59.0
        else:
            name_pos = Vector2(118, 10.0 + float(i - 1) * 24.0)
            lv_pos = Vector2(126, 20.0 + float(i - 1) * 24.0)
            bar_x = 184.0
            bar_y = 18.0 + float(i - 1) * 24.0
        _draw_text_font(nm, name_pos, _small_font_tex, _small_widths, fg, sh, 0.0, 12.0)
        _draw_text_font(lv, lv_pos, _small_font_tex, _small_widths, fg, sh, 0.0, 12.0)
        # HP 条（48×3：深 1px + 浅 2px）
        var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
        var fill_w := int(round(ratio * 48.0))
        var c_light := Color(115.0 / 255.0, 255.0 / 255.0, 172.0 / 255.0, 1)
        var c_dark := Color(90.0 / 255.0, 213.0 / 255.0, 131.0 / 255.0, 1)
        if ratio <= 0.5:
            c_light = Color(255.0 / 255.0, 230.0 / 255.0, 57.0 / 255.0, 1)
            c_dark = Color(205.0 / 255.0, 172.0 / 255.0, 8.0 / 255.0, 1)
        if ratio <= 0.2:
            c_light = Color(255.0 / 255.0, 115.0 / 255.0, 49.0 / 255.0, 1)
            c_dark = Color(197.0 / 255.0, 57.0 / 255.0, 0.0, 1)
        if fill_w > 0:
            draw_rect(Rect2(bar_x, bar_y, float(fill_w), 1.0), c_dark)
            draw_rect(Rect2(bar_x, bar_y + 1.0, float(fill_w), 2.0), c_light)
        # HP 数字（hp/max，居中于血条下方）
        var hp_txt := "%d/%d" % [hp, max_hp]
        var hw := _text_width_in(hp_txt, _small_widths)
        _draw_text_font(hp_txt, Vector2(bar_x + (48.0 - hw) * 0.5, bar_y + 2.0), _small_font_tex, _small_widths, fg, sh, 0.0, 12.0)
    # CANCEL 按钮文字（操作菜单弹出时原版被弹窗完全盖住，这里直接不画，避免右缘露出残角）
    if _phase != "party_action":
        var cancel_txt := "CANCEL"
        var cw := _text_width_in(cancel_txt, _small_widths)
        _draw_text_font(cancel_txt, Vector2(188.0 + (48.0 - cw) * 0.5, 139.0), _small_font_tex, _small_widths,
            Color(1, 1, 1, 1), Color(115.0 / 255.0, 115.0 / 255.0, 115.0 / 255.0, 1), 0.0, 12.0)
    _draw_menu_msg_overlay()

## 背包 / 队伍界面上的临时消息弹窗（如不能捕捉、不能换宠）
func _draw_menu_msg_overlay() -> void:
    if _msg_t <= 0 or _msg_buffer == "":
        return
    _draw_bg_page("textbox_bg.png")
    _draw_text_wrapped_font(_msg_buffer, Vector2(20, 120), 204.0, _font_tex, _font_widths, C_MSG_FG, C_MSG_SHADOW, 16.0)

## 队伍槽位显示数据（当前在场槽位取战斗实时数据，其余取队伍条目并补算 HP）
func _party_slot_info(i: int) -> Dictionary:
    var nd: Dictionary = _party_order[i] as Dictionary
    var key := str(nd.get("species", "")).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = _species.get(key, {})
    var lv := int(nd.get("level", 5))
    var nm := str(nd.get("nickname", nd.get("name", rec.get("name", key))))
    if not doubles and i == _active_slot:
        var a: Dictionary = _battle.get("a", {})
        if not a.is_empty():
            return {
                "name": str(a.get("name", nm)), "level": int(a.get("level", lv)),
                "hp": int(a.get("hp", 0)), "max_hp": maxi(1, int(a.get("max_hp", 1))),
                "species": str(a.get("species", key)),
            }
    var has_hp := nd.has("hp")
    var has_max := nd.has("max_hp")
    var max_hp := int(nd.get("max_hp", 0))
    var hp := int(nd.get("hp", 0))
    if not has_hp or not has_max:
        var opts := {
            "species": key, "level": lv, "item": str(nd.get("item", "NONE")),
            "nature": str(nd.get("nature", "HARDY")),
        }
        var made: Dictionary = BattleSim._make_mon("a", rec, opts, _moves)
        if not has_max:
            max_hp = maxi(1, int(made.get("max_hp", 1)))
        if not has_hp:
            hp = max_hp
    return {"name": nm, "level": lv, "hp": hp, "max_hp": maxi(1, max_hp), "species": key}

## ===== 精灵操作菜单 / 精灵详情（SUMMARY）界面 =====

## 原版摘要底色调色板（tiles.png bank 6：1=黑 2=浅灰 3=白 4=灰 5=红 6=淡橙 7=浅青 8=蓝 9=粉 10=棕 11=亮青 12=天蓝 13=淡粉 14=玫红）
const C6_BLACK := Color(0.0, 0.0, 0.0, 1.0)
const C6_LGRAY := Color(213.0 / 255.0, 213.0 / 255.0, 205.0 / 255.0, 1.0)
const C6_WHITE := Color(1.0, 1.0, 1.0, 1.0)
const C6_GRAY := Color(98.0 / 255.0, 98.0 / 255.0, 98.0 / 255.0, 1.0)
const C6_RED := Color(230.0 / 255.0, 8.0 / 255.0, 8.0 / 255.0, 1.0)
const C6_ORANGE := Color(255.0 / 255.0, 189.0 / 255.0, 115.0 / 255.0, 1.0)
const C6_MALE_FG := Color(65.0 / 255.0, 205.0 / 255.0, 255.0 / 255.0, 1.0)
const C6_MALE_SH := Color(0.0, 139.0 / 255.0, 189.0 / 255.0, 1.0)
const C6_FEMALE_FG := Color(255.0 / 255.0, 156.0 / 255.0, 148.0 / 255.0, 1.0)
const C6_FEMALE_SH := Color(189.0 / 255.0, 90.0 / 255.0, 82.0 / 255.0, 1.0)
const C6_OT_FG := Color(139.0 / 255.0, 246.0 / 255.0, 255.0 / 255.0, 1.0)
const C6_OT_SH := Color(24.0 / 255.0, 164.0 / 255.0, 213.0 / 255.0, 1.0)
const C6_OTF_FG := Color(255.0 / 255.0, 189.0 / 255.0, 180.0 / 255.0, 1.0)
const C6_OTF_SH := Color(213.0 / 255.0, 115.0 / 255.0, 106.0 / 255.0, 1.0)
## 招式页 PP 文字调色板（原版 text_pp.pal 载入 bank8 的 1..15；状态 0..3 对应 sTextColors[9..12]）
const C8_PP_COLORS := [
    [Color(213.0 / 255.0, 197.0 / 255.0, 0.0, 1.0), Color(255.0 / 255.0, 246.0 / 255.0, 139.0 / 255.0, 1.0)],
    [Color(1.0, 131.0 / 255.0, 0.0, 1.0), Color(1.0, 238.0 / 255.0, 115.0 / 255.0, 1.0)],
    [Color(230.0 / 255.0, 24.0 / 255.0, 0.0, 1.0), Color(246.0 / 255.0, 222.0 / 255.0, 156.0 / 255.0, 1.0)],
    [Color(74.0 / 255.0, 74.0 / 255.0, 74.0 / 255.0, 1.0), Color(222.0 / 255.0, 222.0 / 255.0, 222.0 / 255.0, 1.0)],
]
## 队伍操作菜单文字配色（原版 sFontColorTable[3] + 文本框调色板 index 2/3）
const C_ACT_FG := Color(96.0 / 255.0, 96.0 / 255.0, 96.0 / 255.0, 1.0)
const C_ACT_SH := Color(208.0 / 255.0, 208.0 / 255.0, 200.0 / 255.0, 1.0)

var _summary_ot_name_cache: String = ""

func _draw_text_right(text: String, right_x: float, y: float, tex: Texture2D, widths: Array, fg: Color, shadow: Color = Color(0, 0, 0, 0), glyph_h: float = 0.0, spacing: float = 0.0) -> void:
    var w := _text_width_in(text, widths, spacing)
    _draw_text_font(text, Vector2(right_x - w, y), tex, widths, fg, shadow, spacing, glyph_h)

func _draw_text_center(text: String, cx: float, y: float, tex: Texture2D, widths: Array, fg: Color, shadow: Color = Color(0, 0, 0, 0), glyph_h: float = 0.0, spacing: float = 0.0) -> void:
    var w := _text_width_in(text, widths, spacing)
    _draw_text_font(text, Vector2(cx - w * 0.5, y), tex, widths, fg, shadow, spacing, glyph_h)

## 原版窗口几何：模板给定的是内容缓冲矩形，标准边框（8px 图块）画在内容区外圈。
## 这里把 8px 边框画到内容区外扩 8px 的矩形上（贴屏边时自然裁掉外圈）。
func _draw_sum_frame(content: Rect2) -> void:
    _draw_box(content.grow(8.0))

## 原版摘要页文本居中：x 为居中区域左端、w 为居中宽度（原版 GetStringCenterAlignXOffset）
func _draw_sum_center(text: String, x: float, w: float, y: float, fg: Color, shadow: Color, tex: Texture2D = null, widths: Array = [], glyph_h: float = 16.0) -> void:
    var t := tex if tex != null else _font_tex
    var ws: Array = widths if not widths.is_empty() else _font_widths
    var tw := _text_width_in(text, ws)
    _draw_text_font(text, Vector2(x + floorf((w - tw) * 0.5), y), t, ws, fg, shadow, 0.0, glyph_h)

## 原版战斗内队伍操作菜单：窗口模板 (2, 19, 19 - n*2, 10, n*2, 14) + DrawStdFrame(0x4F, 13)
## 内容区 (152, (19-n*2)*8) 80×16n 铺原版文本框底色 (248,248,248)，边框外扩 8px 贴屏右下
func _draw_party_action_menu() -> void:
    var n := _party_action_items.size()
    if n <= 0:
        _draw_menu_msg_overlay()
        return
    var content := Rect2(152.0, float((19 - n * 2) * 8), 80.0, float(n * 16.0))
    _draw_sum_frame(content)
    draw_rect(content, Color(248.0 / 255.0, 248.0 / 255.0, 248.0 / 255.0, 1.0))
    for i in range(n):
        var y := content.position.y + float(i) * 16.0 + 1.0
        if i == _party_action_cursor:
            _draw_text_font("▶", Vector2(content.position.x, y), _font_tex, _font_widths, C_ACT_FG, C_ACT_SH, 0.0, 16.0)
        _draw_text_font(str(_party_action_items[i]), Vector2(content.position.x + 8.0, y), _font_tex, _font_widths, C_ACT_FG, C_ACT_SH, 0.0, 16.0)
    _draw_menu_msg_overlay()

## 原版摘要顶部分页圆点（4 个 7×7 圆点，间隔 16px，中心 x=94+16i, y=7；当前页白芯亮边）
func _draw_summary_pagination(page: int) -> void:
    for i in range(4):
        var cx := 94.0 + float(i) * 16.0
        var cy := 7.0
        var active := i == page
        var ring := Color(230.0 / 255.0, 189.0 / 255.0, 255.0 / 255.0, 1.0) if active else Color(148.0 / 255.0, 32.0 / 255.0, 172.0 / 255.0, 1.0)
        var core := Color(1.0, 1.0, 1.0, 1.0) if active else Color(74.0 / 255.0, 65.0 / 255.0, 57.0 / 255.0, 1.0)
        draw_rect(Rect2(cx - 2.0, cy - 2.0, 5.0, 5.0), core)
        draw_rect(Rect2(cx - 1.0, cy - 3.0, 3.0, 1.0), ring)
        draw_rect(Rect2(cx - 1.0, cy + 3.0, 3.0, 1.0), ring)
        draw_rect(Rect2(cx - 3.0, cy - 1.0, 1.0, 3.0), ring)
        draw_rect(Rect2(cx + 3.0, cy - 1.0, 1.0, 3.0), ring)

func _draw_summary_screen() -> void:
    var data := _summary_mon_data(_summary_slot)
    # SKILLS 页按 A 打开的缎带详情（整屏子视图，B/A 返回 SKILLS）
    if _summary_ribbon_detail:
        _draw_summary_ribbon_detail(data)
        return
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(180.0 / 255.0, 180.0 / 255.0, 115.0 / 255.0, 1))
    var page := clampi(_summary_page, 0, 3)
    var bg := _get_tex(SUMMARY_DIR + str(SUMMARY_BG[page]))
    if bg != null:
        draw_texture(bg, Vector2.ZERO)
    _draw_summary_pagination(page)
    # 标题文本窗口 (0,0) 11×2：原版透明文本窗，直接叠在页眉图形上（colorId 1：白字 + 灰影）
    _draw_text_font(str(SUMMARY_TITLES[page]), Vector2(2, 1), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    # 右上提示窗口 (22,0) 8×2：INFO→CANCEL，SKILLS→RIBBONS，两招式页→INFO
    var label := str(SUMMARY_PROMPTS[page])
    var tw := _text_width_in(label, _font_widths)
    var tx := 176.0 + 62.0 - tw
    var ix := maxf(176.0, tx - 16.0)
    var ab := _get_tex(SUMMARY_DIR + "a_button.png")
    if ab != null:
        draw_texture(ab, Vector2(ix, 0))
    _draw_text_font(label, Vector2(tx, 1), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
    _draw_summary_portrait(data)
    match page:
        1:
            _draw_summary_skills(data)
        2:
            _draw_summary_moves(data)
        3:
            _draw_summary_contest(data)
        _:
            _draw_summary_info(data)

## 三页共用左侧肖像：精灵大图（中心 40,64）、图鉴号 / 昵称 / 物种 + Lv + 性别（白字灰影）与收服球
func _draw_summary_portrait(data: Dictionary) -> void:
    if data.is_empty():
        return
    var sp := str(data.get("species", ""))
    var mon_tex := _get_tex(BATTLE_ASSET_DIR + "mons/" + sp + ".png")
    if mon_tex != null:
        draw_texture_rect(mon_tex, Rect2(8, 32, 64, 64), false)
    # 图鉴号窗口 (1,2) 4×2：文字 (0,1) → (8,17)，单色（白字灰影）
    _draw_text_font("No.%03d" % int(data.get("dex", 0)), Vector2(8, 17), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    # 昵称窗口 (1,12) 9×2 → (8,96)，文字 (0,1) → (8,97)
    var name_txt := str(data.get("name", ""))
    var name_tex := _font_tex
    var name_ws: Array = _font_widths
    var name_h := 16.0
    if _text_width_in(name_txt, name_ws) > 72.0:
        name_tex = _small_font_tex
        name_ws = _small_widths
        name_h = 12.0
    while name_txt.length() > 1 and _text_width_in(name_txt, name_ws) > 72.0:
        name_txt = name_txt.substr(0, name_txt.length() - 1)
    _draw_text_font(name_txt, Vector2(8, 97), name_tex, name_ws, C6_WHITE, C6_GRAY, 0.0, name_h)
    # 物种窗口 (1,14) 9×4 → (8,112)："/物种" 在 (0,1)，Lv 在 (24,17)，性别在 (57,17)
    # 原版两招式页 ClearWindowTilemap(PSS_LABEL_WINDOW_PORTRAIT_SPECIES)，该窗口让位给 EFFECT/POWER/ACC 或 APPEAL/JAM 面板
    if _summary_page < 2:
        _draw_text_font("/" + sp, Vector2(8, 113), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
        _draw_text_font("Lv%d" % int(data.get("level", 5)), Vector2(32, 129), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
        var gender := str(data.get("gender", ""))
        if gender == "M":
            _draw_text_font("♂", Vector2(65, 129), _font_tex, _font_widths, C6_MALE_FG, C6_MALE_SH, 0.0, 16.0)
        elif gender == "F":
            _draw_text_font("♀", Vector2(65, 129), _font_tex, _font_widths, C6_FEMALE_FG, C6_FEMALE_SH, 0.0, 16.0)
    # 收服球 16×16，中心 (16,136)；两招式页左下被 EFFECT 面板盖住（原版 OAM 优先级低于 BG1）
    if _summary_page < 2:
        var ball_path := UI_DIR + "balls/" + _ball_asset_key(str(data.get("ball", "POKE_BALL"))) + ".png"
        var btex := _get_tex(ball_path)
        if btex != null:
            draw_texture_rect_region(btex, Rect2(8, 128, 16, 16), Rect2(0, 0, 16, 16))
        else:
            var ball := _get_tex(MENU_DIR + "pokeball.png")
            if ball != null:
                draw_texture_rect_region(ball, Rect2(8, 128, 16, 16), Rect2(0, 0, 16, 16))

func _draw_summary_info(data: Dictionary) -> void:
    if data.is_empty():
        return
    # OT 窗口 (11,4) → (88,32)：OT/ 白字灰影 + 名字（男主人/女主人配色）在 (0,1)
    _draw_text_font("OT/", Vector2(88, 33), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    var ot_x := 88.0 + _text_width_in("OT/", _font_widths)
    var ot_name := str(data.get("ot_name", "BRENDAN"))
    var ot_fg := C6_OT_FG
    var ot_sh := C6_OT_SH
    if int(data.get("ot_gender", 0)) != 0:
        ot_fg = C6_OTF_FG
        ot_sh = C6_OTF_SH
    _draw_text_font(ot_name, Vector2(ot_x, 33), _font_tex, _font_widths, ot_fg, ot_sh, 0.0, 16.0)
    # ID 窗口 (22,4) → (176,32) 宽 56：右对齐 232，白字灰影
    _draw_text_right("IDNo.%05d" % int(data.get("ot_id", 12345)), 232.0, 33.0, _font_tex, _font_widths, C6_WHITE, C6_GRAY, 16.0)
    # TYPE/ 标签窗口 (11,6) → (88,48)，文字 (88,49) 黑字浅灰影；属性图标 32×16 @ (120,48)/(160,48)
    _draw_text_font("TYPE/", Vector2(88, 49), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
    var types: Array = data.get("types", []) as Array
    for i in range(mini(2, types.size())):
        var tkey := str(types[i]).to_upper()
        var ttex := _get_tex(SUMMARY_DIR + "types/" + tkey + ".png")
        if ttex == null:
            ttex = _get_tex(SUMMARY_DIR + "types/MYSTERY.png")
        if ttex != null:
            draw_texture(ttex, Vector2(120.0 + float(i) * 40.0, 48.0))
    # ABILITY 窗口 (11,9) → (88,72)：名称 (88,73) 白字灰影；说明 (88,89) 黑字浅灰影（超宽时降级窄体）
    _draw_text_font(str(data.get("ability", "NONE")), Vector2(88, 73), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    var adesc := str(data.get("ability_desc", "")).replace("\\n", " ").replace("'", "’")
    if adesc != "":
        var adtex := _font_tex
        var adws: Array = _font_widths
        var adgh := 16.0
        if _text_width_in(adesc, adws) > 144.0:
            adtex = _narrow_font_tex
            adws = _narrow_widths
            adgh = 13.0
        _draw_text_font(adesc, Vector2(88, 89), adtex, adws, C6_BLACK, C6_LGRAY, 0.0, adgh)
    # TRAINER MEMO 窗口 (11,14) → (88,112)：首行性格名红字橙影 + " nature," 黑字；次行 met at Lv.X.
    var nat := str(data.get("nature", "HARDY")).to_upper()
    _draw_text_font(nat, Vector2(88, 113), _font_tex, _font_widths, C6_RED, C6_ORANGE, 0.0, 16.0)
    var nx := 88.0 + _text_width_in(nat, _font_widths)
    _draw_text_font(" nature,", Vector2(nx, 113), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
    var lv_txt := "met at Lv."
    _draw_text_font(lv_txt, Vector2(88, 129), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
    var lx := 88.0 + _text_width_in(lv_txt, _font_widths)
    var lstr := str(int(data.get("level", 5)))
    _draw_text_font(lstr, Vector2(lx, 129), _font_tex, _font_widths, C6_RED, C6_ORANGE, 0.0, 16.0)
    lx += _text_width_in(lstr, _font_widths)
    _draw_text_font(".", Vector2(lx, 129), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)

func _draw_summary_skills(data: Dictionary) -> void:
    if data.is_empty():
        return
    # ITEM 窗口 (10,4) → (80,32) 宽 80：居中于 x=86..158；RIBBON 窗口 (20,4) → (160,32)：居中于 x=166..236
    var item_txt := "NONE"
    var item_key := str(data.get("item", "NONE")).to_upper()
    if item_key != "NONE" and item_key != "":
        var it: Dictionary = _items.get(item_key, {}) as Dictionary
        item_txt = str(it.get("name", item_key))
    var item_tex := _font_tex
    var item_ws: Array = _font_widths
    var item_h := 16.0
    if _text_width_in(item_txt, item_ws) > 72.0:
        item_tex = _small_font_tex
        item_ws = _small_widths
        item_h = 12.0
    _draw_sum_center(item_txt, 86.0, 72.0, 33.0, C6_BLACK, C6_LGRAY, item_tex, item_ws, item_h)
    var ribs: Array = data.get("ribbons", []) as Array
    var rib_txt := "NONE"
    if not ribs.is_empty():
        # 原版 PrintRibbonCount：gText_RibbonsVar1 = "RIBBONS: {STR_VAR_1}"，计数 2 位右对齐槽
        rib_txt = "RIBBONS: %2d" % ribs.size()
    _draw_sum_center(rib_txt, 166.0, 70.0, 33.0, C6_BLACK, C6_LGRAY)
    # STATS 标签（原版模板窗口 (10,7)/(22,7)）：左列居中于 x=86..128(y 57/73/89)，右列居中于 x=178..214
    _draw_sum_center("HP", 86.0, 42.0, 57.0, C6_WHITE, C6_GRAY)
    _draw_sum_center("ATTACK", 86.0, 42.0, 73.0, C6_WHITE, C6_GRAY)
    _draw_sum_center("DEFENSE", 86.0, 42.0, 89.0, C6_WHITE, C6_GRAY)
    _draw_sum_center("SP. ATK", 178.0, 36.0, 57.0, C6_WHITE, C6_GRAY)
    _draw_sum_center("SP. DEF", 178.0, 36.0, 73.0, C6_WHITE, C6_GRAY)
    _draw_sum_center("SPEED", 178.0, 36.0, 89.0, C6_WHITE, C6_GRAY)
    # STATS 数值：左列窗口 (16,7) → (128,56)，文字 x=132；HP 行 cur/max 各右对齐 3 格、攻防右对齐 7 格
    var st: Dictionary = data.get("stats", {}) as Dictionary
    var slash_w := _text_width_in("/", _font_widths)
    var hp := int(data.get("hp", 0))
    var max_hp := int(data.get("max_hp", 1))
    _draw_text_right(str(hp), 132.0 + 18.0, 57.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_font("/", Vector2(132.0 + 18.0, 57.0), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
    _draw_text_right(str(max_hp), 132.0 + 18.0 + slash_w + 18.0, 57.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(str(int(st.get("attack", 0))), 132.0 + 42.0, 73.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(str(int(st.get("defense", 0))), 132.0 + 42.0, 89.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    # 右列数值窗口 (27,7) → (216,56)，文字 x=218，3 格右对齐 → 右缘 236
    _draw_text_right(str(int(st.get("sp_attack", 0))), 236.0, 57.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(str(int(st.get("sp_defense", 0))), 236.0, 73.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(str(int(st.get("speed", 0))), 236.0, 89.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    # EXP 标签窗口 (10,14) → (80,112)：标签 (6,1)/(6,17) → (86,113)/(86,129)，白字灰影
    _draw_text_font("EXP. POINTS", Vector2(86, 113), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    _draw_text_font("NEXT LV.", Vector2(86, 129), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    # EXP 数值窗口 (24,14) → (192,112) 宽 48：右对齐 42 + 2 → 右缘 236，黑字浅灰影
    _draw_text_right(str(int(data.get("exp", 0))), 236.0, 113.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(str(int(data.get("exp_next", 0))), 236.0, 129.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    # 底部经验条：8 个 8×8 图块 x=168..232, y=144..152（原版按当前级经验进度点亮 0..64 像素）
    _draw_summary_exp_bar(data)

func _draw_summary_exp_bar(data: Dictionary) -> void:
    var c_frame := Color(115.0 / 255.0, 90.0 / 255.0, 213.0 / 255.0, 1.0)
    var c_white := Color(1.0, 1.0, 1.0, 1.0)
    var c_edge := Color(139.0 / 255.0, 115.0 / 255.0, 172.0 / 255.0, 1.0)
    var c_fill_e := Color(205.0 / 255.0, 222.0 / 255.0, 123.0 / 255.0, 1.0)
    var c_fill_o := Color(172.0 / 255.0, 172.0 / 255.0, 148.0 / 255.0, 1.0)
    var c_empty_e := Color(115.0 / 255.0, 106.0 / 255.0, 98.0 / 255.0, 1.0)
    var c_empty_o := Color(74.0 / 255.0, 65.0 / 255.0, 57.0 / 255.0, 1.0)
    var ticks := 0
    if int(data.get("level", 5)) < 100:
        var span := maxi(1, int(data.get("exp_span", 1)))
        var since := int(data.get("exp_in_level", 0))
        ticks = int(float(since) * 64.0 / float(span))
        if ticks == 0 and since != 0:
            ticks = 1
    var remain := ticks
    for i in range(8):
        var fill := 0
        if remain > 7:
            fill = 8
        else:
            fill = remain % 8
        remain -= 8
        if remain < 0:
            remain = 0
        var tx := 168 + i * 8
        for x in range(8):
            var col := (c_fill_e if x % 2 == 0 else c_fill_o) if x < fill else (c_empty_e if x % 2 == 0 else c_empty_o)
            draw_rect(Rect2(float(tx + x), 146.0, 1.0, 3.0), col)
        draw_rect(Rect2(float(tx), 144.0, 8.0, 1.0), c_frame)
        draw_rect(Rect2(float(tx), 145.0, 8.0, 1.0), c_white)
        draw_rect(Rect2(float(tx), 149.0, 8.0, 1.0), c_white)
        draw_rect(Rect2(float(tx), 150.0, 8.0, 1.0), c_edge)
        draw_rect(Rect2(float(tx), 151.0, 8.0, 1.0), c_frame)

## 原版 GetCurrentPPToMaxPPState：0..3（4=满 PP 正常色，3=过半偏高，1/2=偏低/告急）
func _summary_pp_state(cur: int, mx: int) -> int:
    if mx == cur:
        return 3
    if mx <= 2:
        return 3 if cur > 1 else 2 - cur
    if mx <= 7:
        return 3 if cur > 2 else 2 - cur
    if cur == 0:
        return 2
    if cur <= int(mx / 4.0):
        return 1
    if cur > int(mx / 2.0):
        return 3
    return 0

func _summary_move_type_tex(tkey: String) -> Texture2D:
    var ttex := _get_tex(SUMMARY_DIR + "types/" + tkey + ".png")
    if ttex == null:
        ttex = _get_tex(SUMMARY_DIR + "types/MYSTERY.png")
    return ttex

## 招式选中框：原版 10 个 16×16 精灵（中心 x=89+16i, y=40+光标*16），左端/中段/右端（水平翻转）
func _draw_summary_move_selector(sel: int) -> void:
    var sel_top := 32.0 + float(clampi(sel, 0, 3)) * 16.0
    var sel_l := _get_tex(SUMMARY_DIR + "move_sel_left.png")
    var sel_m := _get_tex(SUMMARY_DIR + "move_sel_mid.png")
    var sel_r := _get_tex(SUMMARY_DIR + "move_sel_right.png")
    if sel_l != null:
        draw_texture(sel_l, Vector2(81.0, sel_top))
    if sel_m != null:
        for k in range(8):
            draw_texture(sel_m, Vector2(97.0 + float(k) * 16.0, sel_top))
    if sel_r != null:
        draw_texture(sel_r, Vector2(225.0, sel_top))

## 战斗招式和华丽大赛招式页共用的 4 行：选中框 + 招式名（白字灰影）+ PP 连字 {PP} 与 cur/max 四档色（右缘 236）
func _draw_summary_move_rows(data: Dictionary) -> void:
    var moves: Array = data.get("moves", []) as Array
    var pp: Dictionary = data.get("pp", {}) as Dictionary
    var max_pp: Dictionary = data.get("max_pp", {}) as Dictionary
    _draw_summary_move_selector(_summary_move_cursor)
    for i in range(4):
        var y := 33.0 + float(i) * 16.0
        var mid := ""
        if i < moves.size():
            mid = str(moves[i]).to_upper()
        if mid == "" or mid == "NONE":
            _draw_text_font("-", Vector2(120.0, y), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
            var ppc0: Array = C8_PP_COLORS[3] as Array
            _draw_sum_center("--", 192.0, 44.0, y, ppc0[0] as Color, ppc0[1] as Color, _font_tex, _font_widths, 16.0)
            continue
        var md2: Dictionary = _moves.get(mid, {}) as Dictionary
        var mname := str(md2.get("name", mid)).to_upper()
        if _text_width_in(mname, _font_widths) > 72.0:
            _draw_text_font(mname, Vector2(120.0, y), _small_font_tex, _small_widths, C6_WHITE, C6_GRAY, 0.0, 12.0)
        else:
            _draw_text_font(mname, Vector2(120.0, y), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
        var cur_pp := int(pp.get(mid, int(md2.get("pp", 0))))
        var mx_pp := int(max_pp.get(mid, maxi(int(md2.get("pp", 0)), cur_pp)))
        var st := _summary_pp_state(cur_pp, mx_pp)
        var ppc: Array = C8_PP_COLORS[clampi(st, 0, 3)] as Array
        var pfg := ppc[0] as Color
        var psh := ppc[1] as Color
        # "{PP}{cur:2格}/{max:2格}"：PP 连字 glyph 0x106 宽 10，数值槽各 2 位×6=12，'/' 6 → 总宽 40，整体右对齐 44（右缘 236）
        var pp_w := _text_width_in("\u0006", _font_widths)
        var sw := _text_width_in("/", _font_widths)
        var total_w := pp_w + 12.0 + sw + 12.0
        var start_x := 236.0 - total_w
        _draw_text_font("\u0006", Vector2(start_x, y), _font_tex, _font_widths, pfg, psh, 0.0, 16.0)
        _draw_text_right(str(cur_pp), start_x + pp_w + 12.0, y, _font_tex, _font_widths, pfg, psh, 16.0)
        _draw_text_font("/", Vector2(start_x + pp_w + 12.0, y), _font_tex, _font_widths, pfg, psh, 0.0, 16.0)
        _draw_text_right(str(mx_pp), 236.0, y, _font_tex, _font_widths, pfg, psh, 16.0)

func _draw_summary_moves(data: Dictionary) -> void:
    if data.is_empty():
        return
    var moves: Array = data.get("moves", []) as Array
    # 招式属性图标 32×16 @ (85, 32+16i)（原版 OAM subpriority 2，位于选中框之下）
    for i in range(4):
        var mid := ""
        if i < moves.size():
            mid = str(moves[i]).to_upper()
        if mid == "" or mid == "NONE":
            continue
        var md: Dictionary = _moves.get(mid, {}) as Dictionary
        var ttex := _summary_move_type_tex(str(md.get("type", "NORMAL")).to_upper())
        if ttex != null:
            draw_texture(ttex, Vector2(85.0, 32.0 + float(i) * 16.0))
    _draw_summary_move_rows(data)
    # EFFECT 框内 POWER / ACCURACY：窗口 (1,15) → (8,120)，标签 (0,1)/(0,17) 白字灰影，数值右对齐 3 格 → 右缘 79
    _draw_text_font("POWER", Vector2(8, 121), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    _draw_text_font("ACCURACY", Vector2(8, 137), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    var sel_mid := ""
    if _summary_move_cursor >= 0 and _summary_move_cursor < moves.size():
        sel_mid = str(moves[_summary_move_cursor]).to_upper()
    if sel_mid == "NONE":
        sel_mid = ""
    var smd: Dictionary = _moves.get(sel_mid, {}) as Dictionary
    var power_txt := "---"
    if not smd.is_empty() and int(smd.get("power", 0)) >= 2:
        power_txt = str(int(smd.get("power", 0)))
    var acc_txt := "---"
    if not smd.is_empty() and int(smd.get("accuracy", 0)) > 0:
        acc_txt = str(int(smd.get("accuracy", 0)))
    _draw_text_right(power_txt, 79.0, 121.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    _draw_text_right(acc_txt, 79.0, 137.0, _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 16.0)
    # DESCRIPTION 窗口 (10,15) → (80,120) 宽 160：文字 (6,1) → (86,121)，黑字浅灰影，预换行 2 行（行距 16）
    if not smd.is_empty():
        var desc := str(smd.get("description", "")).replace("\\n", "\n").replace("'", "’")
        if desc.strip_edges() == "":
            desc = str(smd.get("effect_desc", "")).replace("\\n", "\n")
        var dy := 121.0
        for raw_ln in desc.split("\n"):
            var para := str(raw_ln).strip_edges()
            if para == "":
                continue
            for sub in _wrap_lines(para, 148.0, _font_widths):
                if dy > 137.0:
                    break
                _draw_text_font(str(sub), Vector2(86.0, dy), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
                dy += 16.0

## 华丽大赛招式信息：data/contest.json 中每招的 contestCategory / effect / appeal / jam 心数
func _summary_contest_info(mid: String) -> Dictionary:
    if mid == "" or mid == "NONE":
        return {}
    var moves_info: Dictionary = _contest.get("moves", {}) as Dictionary
    var info: Dictionary = moves_info.get(mid.to_upper(), {}) as Dictionary
    if info.is_empty():
        return {}
    var effects: Dictionary = _contest.get("effects", {}) as Dictionary
    var eff: Dictionary = effects.get(str(int(info.get("effect", -1))), {}) as Dictionary
    return {
        "category": str(info.get("category", "COOL")).to_upper(),
        "appeal": int(info.get("appeal", -1)),
        "jam": int(info.get("jam", -1)),
        "description": str(eff.get("description", "")),
    }

## 华丽大赛招式页（PSS_PAGE_CONTEST_MOVES）：分类图标 + 招式名/PP + APPEAL/JAM 标签 + 16 颗心 + 竞赛效果说明
func _draw_summary_contest(data: Dictionary) -> void:
    if data.is_empty():
        return
    var moves: Array = data.get("moves", []) as Array
    for i in range(4):
        var mid := ""
        if i < moves.size():
            mid = str(moves[i]).to_upper()
        if mid == "" or mid == "NONE":
            continue
        var ci := _summary_contest_info(mid)
        if ci.is_empty():
            continue
        var ctex := _get_tex(SUMMARY_DIR + "contest/" + str(ci.get("category", "COOL")) + ".png")
        if ctex == null:
            ctex = _get_tex(SUMMARY_DIR + "contest/COOL.png")
        if ctex != null:
            draw_texture(ctex, Vector2(85.0, 32.0 + float(i) * 16.0))
    _draw_summary_move_rows(data)
    # 左下 APPEAL / JAM 标签：窗口 (1,15) → (8,120)，文字 (0,1)/(0,17) 白字灰影（同战斗招式页 POWER/ACCURACY 位置）
    _draw_text_font("APPEAL", Vector2(8, 121), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    _draw_text_font("JAM", Vector2(8, 137), _font_tex, _font_widths, C6_WHITE, C6_GRAY, 0.0, 16.0)
    var sel_mid := ""
    if _summary_move_cursor >= 0 and _summary_move_cursor < moves.size():
        sel_mid = str(moves[_summary_move_cursor]).to_upper()
    if sel_mid == "NONE":
        sel_mid = ""
    var ci_sel := _summary_contest_info(sel_mid)
    if ci_sel.is_empty():
        _draw_summary_contest_hearts(-1, -1)
        return
    _draw_summary_contest_hearts(int(ci_sel.get("appeal", -1)), int(ci_sel.get("jam", -1)))
    # DESCRIPTION 窗口 (10,15) → (80,120)：文字 (6,1) → (86,121)，黑字浅灰影，竞赛效果说明 2 行
    var desc := str(ci_sel.get("description", "")).replace("\\n", "\n").replace("'", "’")
    var dy := 121.0
    for raw_ln in desc.split("\n"):
        var para := str(raw_ln).strip_edges()
        if para == "":
            continue
        for sub in _wrap_lines(para, 148.0, _font_widths):
            if dy > 137.0:
                break
            _draw_text_font(str(sub), Vector2(86.0, dy), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
            dy += 16.0

## 原版 DrawContestMoveHearts：APPEAL 窗口 8 颗（4×2，x=48..80,y=120..136）与 JAM 8 颗（y=136..152）
## 心数 = 原版 gContestEffects.appeal /10（0xFF 记为 -1 全空）；空心底图已烘焙，只叠画填充心
func _draw_summary_contest_hearts(appeal: int, jam: int) -> void:
    var hf := _get_tex(SUMMARY_DIR + "heart_appeal_filled.png")
    var hj := _get_tex(SUMMARY_DIR + "heart_jam_filled.png")
    for i in range(8):
        var hx := 48.0 + float(i % 4) * 8.0
        if hf != null and appeal >= 0 and i < appeal:
            draw_texture(hf, Vector2(hx, 120.0 + float(i / 4) * 8.0))
        if hj != null and jam >= 0 and i < jam:
            draw_texture(hj, Vector2(hx, 136.0 + float(i / 4) * 8.0))

## SKILLS 页按 A 打开的缎带详情：6 列 × 2 行 32×32 原版缎带大图标 + 选中缎带名称/原版两行说明
## 背景为 tools/export_battle_summary.py 烘焙的 ribbon_bg.png（深绿织纹底 + 圆角纸卡 + 绿色渐变标题条 + 点阵网格区 + cream 说明框）
func _draw_summary_ribbon_detail(data: Dictionary) -> void:
    var bg := _get_tex(SUMMARY_DIR + "ribbon_bg.png")
    if bg != null:
        draw_texture(bg, Vector2.ZERO)
    else:
        draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(28.0 / 255.0, 88.0 / 255.0, 68.0 / 255.0, 1.0))
        draw_rect(Rect2(8, 8, 224, 144), Color(246.0 / 255.0, 248.0 / 255.0, 236.0 / 255.0, 1.0))
        draw_rect(Rect2(12, 10, 216, 17), Color(76.0 / 255.0, 150.0 / 255.0, 92.0 / 255.0, 1.0))
        draw_rect(Rect2(12, 105, 216, 43), Color(52.0 / 255.0, 100.0 / 255.0, 58.0 / 255.0, 1.0))
        draw_rect(Rect2(14, 107, 212, 39), Color(255.0 / 255.0, 250.0 / 255.0, 222.0 / 255.0, 1.0))
    var c_bar_sh := Color(28.0 / 255.0, 74.0 / 255.0, 44.0 / 255.0, 1.0)
    var c_sel := Color(255.0 / 255.0, 82.0 / 255.0, 49.0 / 255.0, 1.0)
    var c_sel_bg := Color(1.0, 246.0 / 255.0, 196.0 / 255.0, 1.0)
    # 顶部绿色渐变标题条：RIBBONS + 昵称/等级 + B BACK
    _draw_text_font("RIBBONS", Vector2(16, 11), _font_tex, _font_widths, C6_WHITE, c_bar_sh, 0.0, 16.0)
    var hx := 16.0 + _text_width_in("RIBBONS", _font_widths) + 8.0
    var hdr := "%s Lv%d" % [str(data.get("name", "")).to_upper(), int(data.get("level", 5))]
    while hdr.length() > 1 and _text_width_in(hdr, _small_widths) > 182.0 - hx:
        hdr = hdr.substr(0, hdr.length() - 1)
    _draw_text_font(hdr, Vector2(hx, 13), _small_font_tex, _small_widths, C6_WHITE, c_bar_sh, 0.0, 12.0)
    var bb := _get_tex(SUMMARY_DIR + "b_button.png")
    if bb != null:
        draw_texture(bb, Vector2(184, 10))
    _draw_text_font("BACK", Vector2(201, 11), _font_tex, _font_widths, C6_WHITE, c_bar_sh, 0.0, 16.0)
    # 图标网格（每页 12 个，6 列 × 2 行）
    var ribs: Array = data.get("ribbons", []) as Array
    var total := ribs.size()
    if total > 0:
        var cursor := clampi(_summary_ribbon_cursor, 0, total - 1)
        var page_start := (cursor / RIBBON_DETAIL_MAX_PER_PAGE) * RIBBON_DETAIL_MAX_PER_PAGE
        var page_end := mini(total, page_start + RIBBON_DETAIL_MAX_PER_PAGE)
        for slot in range(page_start, page_end):
            var idx := slot - page_start
            var cx := 14.0 + float(idx % 6) * 36.0
            var cy := 31.0 + float(idx / 6) * 34.0
            if slot == cursor:
                # 选中格：浅黄底 + 内侧白高光 + 红橙 2px 框
                draw_rect(Rect2(cx - 2.0, cy - 2.0, 36.0, 36.0), c_sel_bg)
                draw_rect(Rect2(cx - 1.0, cy - 1.0, 34.0, 1.0), Color(1.0, 253.0 / 255.0, 226.0 / 255.0, 1.0))
                draw_rect(Rect2(cx - 2.0, cy - 2.0, 36.0, 2.0), c_sel)
                draw_rect(Rect2(cx - 2.0, cy + 32.0, 36.0, 2.0), c_sel)
                draw_rect(Rect2(cx - 2.0, cy - 2.0, 2.0, 36.0), c_sel)
                draw_rect(Rect2(cx + 32.0, cy - 2.0, 2.0, 36.0), c_sel)
                draw_rect(Rect2(cx - 2.0, cy + 33.0, 36.0, 1.0), Color(196.0 / 255.0, 48.0 / 255.0, 28.0 / 255.0, 1.0))
            var rd: Dictionary = ribs[slot] as Dictionary
            var icon := _get_tex(SUMMARY_DIR + str(rd.get("icon", "")))
            if icon != null:
                draw_texture(icon, Vector2(cx, cy))
        if total > RIBBON_DETAIL_MAX_PER_PAGE:
            var pages := int(ceil(float(total) / float(RIBBON_DETAIL_MAX_PER_PAGE)))
            var cur_page := cursor / RIBBON_DETAIL_MAX_PER_PAGE
            var dots_w := float(pages) * 7.0 - 3.0
            var px0 := 120.0 - dots_w * 0.5
            for pi in range(pages):
                var dx := roundf(px0 + float(pi) * 7.0)
                if pi == cur_page:
                    draw_rect(Rect2(dx - 1.0, 99.0, 6.0, 6.0), Color(112.0 / 255.0, 92.0 / 255.0, 56.0 / 255.0, 1.0))
                    draw_rect(Rect2(dx, 100.0, 4.0, 4.0), c_sel)
                else:
                    draw_rect(Rect2(dx, 100.0, 4.0, 4.0), Color(178.0 / 255.0, 176.0 / 255.0, 150.0 / 255.0, 1.0))
                    draw_rect(Rect2(dx, 100.0, 4.0, 1.0), Color(206.0 / 255.0, 204.0 / 255.0, 178.0 / 255.0, 1.0))
    if total <= 0:
        _draw_sum_center("No ribbons.", 12.0, 216.0, 120.0, C6_BLACK, C6_LGRAY)
        return
    var cur := clampi(_summary_ribbon_cursor, 0, total - 1)
    var rd2: Dictionary = ribs[cur] as Dictionary
    var sicon := _get_tex(SUMMARY_DIR + str(rd2.get("icon", "")))
    if sicon != null:
        draw_texture(sicon, Vector2(16, 109))
    _draw_text_font(str(rd2.get("name", "RIBBON")), Vector2(54, 107), _font_tex, _font_widths, C6_RED, C6_ORANGE, 0.0, 16.0)
    var idx_txt := "%d/%d" % [cur + 1, total]
    _draw_text_right(idx_txt, 224.0, 109.0, _small_font_tex, _small_widths, C6_BLACK, C6_LGRAY, 12.0)
    var dy := 121.0
    var drawn := 0
    for raw_ln in str(rd2.get("desc", "")).split("\n"):
        var para := str(raw_ln).strip_edges()
        if para == "":
            continue
        for sub in _wrap_lines(para, 168.0, _font_widths):
            if drawn >= 2:
                break
            _draw_text_font(str(sub), Vector2(54.0, dy), _font_tex, _font_widths, C6_BLACK, C6_LGRAY, 0.0, 16.0)
            dy += 13.0
            drawn += 1

## 缎带数据：data/ribbons.json 的 32 条原版缎带（order 按原版 ID 0..31）
func _ribbon_defs() -> Dictionary:
    return _ribbons.get("ribbons", {}) as Dictionary

func _normalize_ribbon_key(raw: String) -> String:
    var s := raw.strip_edges().to_upper().replace(" ", "_").replace("-", "_")
    if s == "":
        return ""
    var defs := _ribbon_defs()
    if defs.has(s):
        return s
    if not s.ends_with("_RIBBON"):
        var try1 := s + "_RIBBON"
        if defs.has(try1):
            return try1
    elif defs.has(s + "_NORMAL"):
        return s + "_NORMAL"
    for cat_v in ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]:
        var cat: String = str(cat_v)
        if s == cat:
            var tn: String = cat + "_RIBBON_NORMAL"
            if defs.has(tn):
                return tn
        elif s.begins_with(cat + "_"):
            var rest: String = s.substr(cat.length() + 1)
            if rest.begins_with("RIBBON_"):
                rest = rest.substr(7)
            var tc: String = cat + "_RIBBON_" + rest
            if defs.has(tc):
                return tc
    return ""

## 队伍条目的 ribbons 字段 -> 缎带定义数组（按原版 ID 排序；接受 KEY / 简写 / 数字 ID / 字典开关）
func _summary_ribbons_of(nd: Dictionary) -> Array:
    var defs := _ribbon_defs()
    if defs.is_empty():
        return []
    var order: Array = _ribbons.get("order", []) as Array
    var picked := {}
    var raw = nd.get("ribbons", [])
    if raw is Array:
        for item in (raw as Array):
            var key := ""
            if item is String:
                key = _normalize_ribbon_key(str(item))
            elif item is int or item is float:
                var idx := int(item)
                if idx >= 0 and idx < order.size():
                    key = str(order[idx])
            if key != "":
                picked[key] = true
    elif raw is Dictionary:
        for k in (raw as Dictionary).keys():
            if bool((raw as Dictionary).get(k, false)):
                var kk := _normalize_ribbon_key(str(k))
                if kk != "":
                    picked[kk] = true
    var out: Array = []
    for k0 in order:
        var k := str(k0)
        if picked.has(k) and defs.has(k):
            out.append((defs[k] as Dictionary).duplicate(true))
    for k2 in picked.keys():
        if defs.has(k2) and not order.has(k2):
            out.append((defs[k2] as Dictionary).duplicate(true))
    return out

# ---- 精灵叫声播放（原版摘要界面精灵出现时 PlayMonCry；数据 data/pokemon.json 的 cry.file）----

func _ensure_summary_cry_player() -> void:
    if _summary_cry_player != null:
        return
    _summary_cry_player = AudioStreamPlayer.new()
    _summary_cry_player.name = "SummaryCryPlayer"
    add_child(_summary_cry_player)

func _load_summary_cry_stream(file_name: String) -> AudioStreamWAV:
    if _summary_cry_streams.has(file_name):
        return _summary_cry_streams[file_name] as AudioStreamWAV
    var path := "res://data/" + file_name
    if not FileAccess.file_exists(path):
        return null
    var raw := FileAccess.get_file_as_bytes(path)
    if raw.size() < 44 or raw.slice(0, 4).get_string_from_ascii() != "RIFF":
        return null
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
            break
        pos = cend + (csize & 1)
    if pcm.is_empty() or bits != 8:
        return null
    # WAV 8 位 PCM 为无符号采样，Godot 8 位格式按有符号处理，逐字节翻转符号位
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
    _summary_cry_streams[file_name] = stream
    return stream

func _play_summary_cry() -> bool:
    var d := _summary_mon_data(_summary_slot)
    var key := str(d.get("species", "")).to_upper()
    if key == "":
        return false
    var rec: Dictionary = _species.get(key, {}) as Dictionary
    var cry: Dictionary = rec.get("cry", {}) as Dictionary
    var file := str(cry.get("file", ""))
    if file == "" or not FileAccess.file_exists("res://data/" + file):
        file = "cries/" + key.to_lower() + ".wav"
    if not FileAccess.file_exists("res://data/" + file):
        return false
    var stream := _load_summary_cry_stream(file)
    if stream == null:
        return false
    _ensure_summary_cry_player()
    _summary_cry_player.stop()
    _summary_cry_player.stream = stream
    _summary_cry_player.play()
    _summary_cry_file = file
    _summary_cry_species = key
    _summary_cry_play_count += 1
    return true

func _stop_summary_cry() -> void:
    if _summary_cry_player != null:
        _summary_cry_player.stop()

func _summary_moves_of(slot: int) -> Array:
    var d := _summary_mon_data(slot)
    var mv = d.get("moves", [])
    return (mv as Array).duplicate() if mv is Array else []

## 摘要界面查看的队伍槽位数据（在场槽位取战斗实时数据，其余按队伍条目经 BattleSim._make_mon 补算）
func _summary_mon_data(slot: int) -> Dictionary:
    if slot < 0 or slot >= _party_order.size():
        return {}
    var nd: Dictionary = _party_order[slot] as Dictionary
    var key := str(nd.get("species", "")).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = _species.get(key, _species.get("TREECKO", {})) as Dictionary
    var lv := clampi(int(nd.get("level", 5)), 1, 100)
    var nature := str(nd.get("nature", "HARDY")).to_upper()
    var item := str(nd.get("item", "NONE")).to_upper()
    if item == "":
        item = "NONE"
    var slot_info := _party_slot_info(slot)
    var hp := int(slot_info.get("hp", 0))
    var max_hp := maxi(1, int(slot_info.get("max_hp", 1)))
    var nm := str(slot_info.get("name", rec.get("name", key)))
    var mon: Dictionary = {}
    if not doubles and slot == _active_slot:
        var a: Dictionary = _battle.get("a", {})
        if not a.is_empty():
            mon = a
    if mon.is_empty():
        var opts := {"species": key, "level": lv, "item": item, "nature": nature}
        if nd.has("ability") and str(nd.get("ability", "")) != "":
            opts["ability"] = str(nd["ability"])
        if nd.has("moves") and (nd["moves"] is Array):
            opts["moves"] = nd["moves"]
        if nd.has("ivs") and (nd["ivs"] is Dictionary):
            opts["ivs"] = nd["ivs"]
        if nd.has("evs") and (nd["evs"] is Dictionary):
            opts["evs"] = nd["evs"]
        mon = BattleSim._make_mon("a", rec, opts, _moves)
    var stats: Dictionary = mon.get("stats", {}) as Dictionary
    if stats.is_empty():
        stats = BreedingCalc.calc_stats(rec, lv, nature, BattleCalc.full_ivs(), BattleCalc.zero_evs())
    var moves: Array = []
    var mv_src = mon.get("moves", [])
    if nd.has("moves") and nd["moves"] is Array and not (nd["moves"] as Array).is_empty():
        mv_src = nd["moves"]
    if mv_src is Array:
        for m in (mv_src as Array):
            if moves.size() < 4:
                moves.append(str(m))
    var pp: Dictionary = {}
    var max_pp: Dictionary = {}
    var pp_src: Dictionary = mon.get("pp", {}) as Dictionary
    var mpp_src: Dictionary = mon.get("max_pp", {}) as Dictionary
    for m in moves:
        var mid := str(m).to_upper()
        var md: Dictionary = _moves.get(mid, {}) as Dictionary
        var base_pp := maxi(1, int(md.get("pp", 10)))
        pp[mid] = int(pp_src.get(mid, base_pp))
        max_pp[mid] = int(mpp_src.get(mid, maxi(base_pp, int(pp[mid]))))
    var ability := str(mon.get("ability", "")).to_upper()
    if ability == "" or ability == "NONE":
        var ab_list: Array = rec.get("abilities", []) as Array
        if not ab_list.is_empty():
            ability = str(ab_list[0]).to_upper()
    var ability_desc := ""
    var ab_det: Array = rec.get("ability_details", []) as Array
    for ad in ab_det:
        if ad is Dictionary and str((ad as Dictionary).get("id", "")).to_upper() == ability:
            ability_desc = str((ad as Dictionary).get("description", ""))
            break
    if ability_desc == "" and not ab_det.is_empty() and (ab_det[0] is Dictionary):
        ability_desc = str((ab_det[0] as Dictionary).get("description", ""))
    var types: Array = []
    var tv = rec.get("types", [])
    if tv is Array:
        types = (tv as Array).duplicate()
    var gender := ""
    if nd.has("gender"):
        var gs := str(nd.get("gender", "")).to_upper()
        if gs.begins_with("M"):
            gender = "M"
        elif gs.begins_with("F"):
            gender = "F"
    if gender == "":
        var gd: Dictionary = rec.get("gender", {}) as Dictionary
        if gd.is_empty() or not bool(gd.get("genderless", false)):
            var fp := float(gd.get("female_percent", 50.0)) if not gd.is_empty() else 50.0
            if fp >= 100.0:
                gender = "F"
            elif fp <= 0.0:
                gender = "M"
            elif slot % 2 == 1:
                gender = "F"
            else:
                gender = "M"
    var growth := str(mon.get("growth_rate", rec.get("growth_rate", "medium_fast")))
    var exp_base := BattleCalc.exp_for_level(growth, lv)
    var exp := exp_base + int(mon.get("exp_in_level", 0))
    var exp_next_level := BattleCalc.exp_for_level(growth, mini(100, lv + 1))
    var exp_next := maxi(0, exp_next_level - exp) if lv < 100 else 0
    var exp_span := maxi(1, exp_next_level - exp_base) if lv < 100 else 1
    var ot_name := str(nd.get("ot_name", ""))
    if ot_name == "":
        if Engine.has_meta("player_name"):
            ot_name = str(Engine.get_meta("player_name"))
        if ot_name == "":
            ot_name = "BRENDAN"
    var ot_id := int(nd.get("ot_id", 12345))
    var ribbons := _summary_ribbons_of(nd)
    return {
        "species": key, "name": nm, "level": lv, "hp": hp, "max_hp": max_hp,
        "nature": nature, "ability": ability, "ability_desc": ability_desc,
        "item": item, "types": types, "dex": int(rec.get("national_dex", 0)),
        "stats": stats, "moves": moves, "pp": pp, "max_pp": max_pp,
        "gender": gender, "ball": str(nd.get("ball", "POKE_BALL")),
        "exp": exp, "exp_next": exp_next, "exp_span": exp_span,
        "exp_in_level": int(mon.get("exp_in_level", 0)),
        "ot_name": ot_name, "ot_id": ot_id, "ot_gender": int(nd.get("ot_gender", 0)),
        "ribbons": ribbons, "ribbon_count": ribbons.size(),
    }

func _ball_asset_key(ball: String) -> String:
    var b := ball.to_upper()
    if b.begins_with("GREAT"):
        return "great"
    if b.begins_with("ULTRA"):
        return "ultra"
    if b.begins_with("MASTER"):
        return "master"
    if b.begins_with("SAFARI"):
        return "safari"
    if b.begins_with("DIVE"):
        return "dive"
    if b.begins_with("NET"):
        return "net"
    if b.begins_with("NEST"):
        return "nest"
    if b.begins_with("LUXURY"):
        return "luxury"
    if b.begins_with("PREMIER"):
        return "premier"
    if b.begins_with("REPEAT"):
        return "repeat"
    if b.begins_with("TIMER"):
        return "timer"
    return "poke"

func _draw_ball_catch() -> void:
    var t := _ball_throw_t
    var bx := 178.0
    var by := 40.0
    if t < 22:
        var p := float(t) / 22.0
        bx = lerpf(36.0, 178.0, p)
        by = lerpf(124.0, 40.0, p) - 28.0 * sin(p * PI)
    else:
        by = 40.0 + 6.0 * sin(float(maxi(0, t - 30)) / 3.0)
    var tex := _get_tex(UI_DIR + "balls/" + _ball_asset_key(_catch_ball) + ".png")
    if tex != null:
        var frame := 0
        if t >= 30:
            frame = 1 if (int(t - 30) / 9) % 2 == 0 else 0
        draw_texture_rect_region(tex, Rect2(round(bx - 8.0), round(by - 8.0), 16.0, 16.0), Rect2(0, float(frame) * 16.0, 16, 16))
        return
    draw_circle(Vector2(bx, by), 6, Color(0.88, 0.12, 0.12))
    draw_rect(Rect2(bx - 6, by - 1, 12, 2), Color(0.1, 0.1, 0.1))
    draw_circle(Vector2(bx, by), 2, Color(1, 1, 1))

func _draw_transition(foe_sp: String, pl_sp: String) -> void:
    var p := clampf(float(_transition_t) / float(_transition_total), 0.0, 1.0)
    if transition_kind == "clockwise":
        _transition_clockwise(p)
    elif transition_kind == "grid":
        _transition_grid(p)
    else:
        _transition_angled(p)
    if p > 0.35 and p < 0.85:
        var sp_al := clampf((p - 0.35) * 4.0, 0.0, 1.0)
        _draw_mon_sprite(foe_sp, Vector2(88, 40), false, 1.0, sp_al)

func _transition_angled(p: float) -> void:
    var covered := int(p * VIEW_W * 1.9)
    for i in range(30):
        var bx := VIEW_W - covered + i * 12
        if bx > -60:
            draw_rect(Rect2(bx, -20, 12, VIEW_H + 60), Color(0, 0, 0), true)

func _transition_clockwise(p: float) -> void:
    draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, clampf(1.0 - p, 0.0, 1.0)))
    draw_rect(Rect2(0, 0, int(VIEW_W * p), 10), Color(0, 0, 0))
    draw_rect(Rect2(VIEW_W - 10, 0, 10, int(VIEW_H * p)), Color(0, 0, 0))
    draw_rect(Rect2(0, VIEW_H - 10, int(VIEW_W * (1.0 - p)), 10), Color(0, 0, 0))

func _transition_grid(p: float) -> void:
    var cells := 8 * 6
    var covered := int(p * cells)
    for gy in range(6):
        for gx in range(8):
            if gy * 8 + gx < covered:
                draw_rect(Rect2(gx * 30, gy * 27, 30, 27), Color(0, 0, 0))

func _do_return() -> void:
    get_tree().change_scene_to_file(OVERWORLD_SCENE_PATH)

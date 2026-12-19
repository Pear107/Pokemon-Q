extends Control

## 原版新游戏开场：小田卷博士介绍 + 主角设置（pokeemerald src/main_menu.c 的
## Task_NewGameBirchSpeech_* 全流程，宝可梦绿宝石 美版 BPEE 复刻）。
## 位于标题画面 PRESS START 之后、进入游戏主界面之前。完整流程：
##   黑幕淡入 → 博士站在黄色平台上（莲叶童子）→ 逐句对话：
##     "Hi! Sorry to keep you waiting! Welcome to the world of POKéMON! ..."
##     "This is what we call a POKéMON."（精灵球释放莲叶童子）
##     长篇演讲 "This world is widely inhabited by creatures known as POKéMON..."
##     "And you are?"（平台滑走、博士淡出、主角淡入）
##     "Are you a boy? Or are you a girl?"（BOY/GIRL 性别菜单，切换主角精灵）
##     "All right. What's your name?" → 命名画面（GBA 字母键盘输入）
##     "So it's {PLAYER}?"（YES/NO 确认，NO 返回性别选择）
##     "Ah, okay! You're {PLAYER}..."（平台滑回、博士/莲叶童子回归）
##     "All right, are you ready?..."（主角 affine 缩小 + 下移）
##   → 淡出白 → 进入主界面 main.tscn。
##
## 逻辑分辨率 240×160，窗口 720×480（3× 整数放大，最近邻）。素材由
## tools/export_gba_intro_assets.py 从 pokeemerald graphics/birch_speech 等导出。

signal finished
signal player_configured(gender: int, player_name: String)

const GameSystemsScript = preload("res://scripts/game_systems.gd")

const GBA_WIDTH := 240
const GBA_HEIGHT := 160
const WINDOW_SCALE := 3
const FRAME_RATE := 60.0

const ASSET_DIR := "res://assets/gba/intro/birch_speech/"
const META_PATH := "res://assets/gba/intro/birch_speech/bs_meta.json"
const MAIN_SCENE := "res://scenes/main.tscn"
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"

# 阶段
const ST_MENU := "menu"                # 标题后主菜单：CONTINUE / NEW GAME
const ST_INTRO := "intro"              # 黑幕淡入 + 平台/博士淡入
const ST_WELCOME := "welcome"
const ST_POKEMON := "pokemon"          # 精灵球释放莲叶童子
const ST_MAIN_SPEECH := "main_speech"
const ST_AND_YOU := "and_you"          # 平台滑走 + 主角淡入
const ST_GENDER := "gender"            # BOY/GIRL
const ST_WHATS_NAME := "whats_name"
const ST_NAMING := "naming"            # 命名画面
const ST_SOITS := "so_its"             # YES/NO 确认
const ST_YOURE := "youre"              # 平台滑回 + 博士/莲叶童子回归
const ST_READY := "ready"              # Are you ready + 主角缩小
const ST_FADE_OUT := "fade_out"
const ST_DONE := "done"

const MALE := 0
const FEMALE := 1

# 原版 main_menu.c：主菜单底色随存档主角性别——男 RGB(4,16,31) / 女 RGB(31,3,21)，
# 无存档（存档块清零）默认男。5bit → 8bit 用 (v<<3)|(v>>2)。
const C_MAIN_MENU_BG_MALE := Color8(33, 132, 255)     # RGB(4,16,31)  → (33,132,255)
const C_MAIN_MENU_BG_FEMALE := Color8(255, 24, 173)   # RGB(31,3,21)  → (255,24,173)

# 颜色（GBA 5bit 近似 8bit）
const C_BLACK := Color(0, 0, 0)
const C_WHITE := Color(1, 1, 1)
# 原版对话框是白底深字：字体图集是白字，绘制时调制为深蓝黑色。
const C_TEXT := Color(0.11, 0.16, 0.32)       # 深蓝黑字（白底 message box）
const C_TEXT_SHADOW := Color(0.75, 0.80, 0.90)
const C_WIN_BG := Color(1, 1, 1, 1)            # 原版 message box 白底
const C_WIN_BORDER := Color(0.19, 0.32, 0.80)  # 深蓝外框
const C_CURSOR := Color(0.86, 0.20, 0.20)      # 原版光标是红色手指/三角

# 对话窗口：原版 sNewGameBirchSpeechTextWindows[0]（left=2 top=15 width=27 height=4）。
# 边框向外扩 2 tile，实际框体 = (x-2, y-1) 起、宽 width+3、高 height+2 tile →
# 全宽 240px、贴屏幕底部：Rect2(0, 112, 240, 48)。内部白底 8px 边距。
const DLG_X := 0
const DLG_Y := 112
const DLG_W := 240
const DLG_H := 48
const TEXT_X := 16             # 框内 1 tile 边距
const TEXT_Y := 120            # 上边框 8px 后
const TEXT_CHARS_PER_LINE := 34
const TEXT_LINES := 2
const TEXT_DELAY_FRAMES := 1   # 逐字打印速度（帧/字，贴近原版 GBA）
const PAUSE_FRAMES := 24       # {PAUSE 96} 约 0.4 秒
const PAGE_HOLD_FRAMES := 42   # 页尾停留（自动翻页；按键可立即翻页）
const GBA_LINE_H := 15         # 原版字体行高（字身 15px，紧贴）

# GBA 像素字体（latin_normal.png，16×16 cell，512 glyph）
const FONT_ASSET := "res://assets/gba/intro/birch_speech/gba_font.png"
const FONT_WIDTHS_PATH := "res://assets/gba/intro/birch_speech/gba_font_widths.json"
const CHARMAP_PATH := "res://assets/gba/intro/birch_speech/gba_charmap.json"
const FONT_CELL := 16
const FONT_GLYPH_H := 15       # 原版字形高度 15 行（DecompressGlyph_Normal height=15）

# 平台时序
const WAIT_BIRCH_FRAMES := 216       # 0xD8
const PLATFORM_FADE_DELAY := 20
const PLATFORM_FADE_FAST := 2
const PLATFORM_SLIDE_TARGET := -60
const PLATFORM_SLIDE_STEP := 2
const SPRITE_FADE_DELAY := 10
const SPRITE_FADE_FAST := 2
const PLAYER_SLIDE_STEP := 4
const PLAYER_REVEAL_X := 180
const PLAYER_CENTER_X := 120
const SPRITE_Y := 60
const BIRCH_X := 136
const LOTAD_X := 100
const LOTAD_Y := 75
const SHRINK_FRAMES := 48
const FADE_OUT_FRAMES := 24

# 命名画面（原版 sNamingScreen，pokeemerald src/naming_screen.c）
# 键盘 4 行，每行按原版分组显示（ABC DEF / GHI JKL / MNO PQRS / TUV WXYZ）。
# 原版初始页是大写（pokeemerald MainState_FadeIn: currentPage = KBPAGE_LETTERS_UPPER）。
# 三页循环顺序：大写 → 小写 → 符号（按钮显示"可切换到的下一页"标签）。
const NAME_MAX_LEN := 7
const KB_ROWS := 4
const KB_COLS := 8
const KB_KEYS := [
    ["ABCDEF .", "GHIJKL ,", "MNOPQRS ", "TUVWXYZ "],  # 0 大写（初始，原版 Upper）
    ["abcdef .", "ghijkl ,", "mnopqrs ", "tuvwxyz "],  # 1 小写
    ["01234   ", "56789   ", "!?♂♀/-  ", "…“”‘'   "], # 2 符号
]
# 按钮标签 = 当前页可切换到的下一页（原版当前 Upper 页按钮显示 lower）。
# 原版 page_swap_lower/upper/others.png 三词：lower / upper / others。
const KB_LABELS := ["lower", "upper", "others"]
# 键盘字母「中心 X」（原版真机帧烘焙素材逐像素实测，屏幕坐标）：
# 列0-5 = A/B/C/D/E/F 中心 37.5/49.5/61.5/93.5/105.5/117.5；
# 列6 = 第4组首键（S/Z）中心 129.5；列7 = 行尾标点（.,）中心 161。
# 键盘字母「顶 Y」：行0=79 行1=95 行2=111 行3=127（行距 16）。
const KB_COL_X := [37.5, 49.5, 61.5, 93.5, 105.5, 117.5, 129.5, 161.0]
const KB_BASE_Y := 79.0
const KB_ROW_STEP := 16.0
# 选中框（原版浅粉描边 252,203,216，实测 12×16，中心对准字母中心）。
const KB_CURSOR_W := 12.0
const KB_CURSOR_H := 16.0
# 三个独立按钮（原版 sprite：BACK x204 y116 / OK x204 y140 / page-swap x204 y83）
# 光标 row：0..3=字母行，4=LOWER(翻页)，5=BACK(退格)，6=OK(确认)
const KB_LOWER_ROW := 4
const KB_BACK_ROW := 5
const KB_OK_ROW := 6
const KB_ROW_COUNT := 7

## 测试可将此项设为 false：done 后只进入完成态，不真正切换场景。
var change_scene_on_start: bool = true

## 主菜单（标题 PRESS START 后）：CONTINUE（存在有效存档时）/ NEW GAME。
var _menu_has_save: bool = false
var _menu_cursor: int = 0
var _menu_bg_gender: String = "MALE"   # 主菜单底色取色的性别（男蓝 / 女粉，原版 main_menu.c）
var save_path_override: String = ""   # 测试用：指定检测 / 读取的存档路径

var _stage: String = ST_INTRO
var _frame: int = 0          # 全局帧
var _stage_frame: int = 0    # 阶段内帧
var _frame_accum: float = 0.0
var _scene_switch_scheduled: bool = false

var _textures: Dictionary = {}
var _meta: Dictionary = {}
var _texts: Dictionary = {}

# 淡入淡出
var _fade_alpha: float = 1.0   # 全屏黑/白幕（1=全遮）
var _fade_dir: int = 0         # -1 淡入 / 1 淡出
var _fade_out_white: bool = false
var _palette_fade: float = 0.0 # 全局调色板亮度 0..1（0=黑）

# 平台 / 精灵 alpha（0..1）与位置
var _sky_alpha: float = 0.0
var _platform_alpha: float = 0.0
var _platform_x: int = 0
var _birch_alpha: float = 0.0
var _lotad_alpha: float = 0.0
var _player_alpha: float = 0.0
var _player_x: int = PLAYER_REVEAL_X
var _player_y: int = SPRITE_Y
var _player_scale: float = 1.0
var _shrink_t: int = 0

# 精灵球释放莲叶童子
var _pokeball_active: bool = false
var _pokeball_t: float = 0.0

# 对话逐字打印（原版分页：\p 翻页、\n 换行、\l 上滚一行）
var _dialog_text: String = ""
var _dialog_visible: bool = false
var _pages: Array = []          # 每页 {"lines": [line, ...]}（≤ 2 行）
var _page_index: int = 0
var _page_typed: int = 0        # 当前页已打印字符数（含换行符）
var _page_hold: int = 0         # 页尾自动翻页倒计时
var _typed: int = 0             # 全对话累计打印字符数（测试观测）
var _type_timer: int = 0
var _pause_timer: int = 0

# 主角设置
var _gender: int = MALE
var _player_name: String = ""
var _default_male: Array = []
var _default_female: Array = []
var _gender_cursor: int = 0
var _gender_menu_visible: bool = false

# 命名画面
var _kb_page: int = 0
var _kb_col: int = 0
var _kb_row: int = 0
var _name_chars: Array = []
var _name_input_done: bool = false

# 原版 GBA 像素字体
var _font_tex: Texture2D = null
var _font_widths: Array = []
var _charmap: Dictionary = {}

# YES/NO 菜单
var _yesno_cursor: int = 0
var _yesno_visible: bool = false

# ---------------------------------------------------------------------------
# 生命周期 / 资源
# ---------------------------------------------------------------------------
func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_STOP
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    clip_contents = true
    _apply_gba_display()
    _load_assets()
    _load_meta()
    # 标题 PRESS START 后先进入原版主菜单（CONTINUE / NEW GAME）；直接实例化时默认新游戏开场
    var show_menu := false
    if Engine.has_meta("show_main_menu"):
        show_menu = bool(Engine.get_meta("show_main_menu"))
        Engine.remove_meta("show_main_menu")
    if show_menu:
        _enter_main_menu()
    else:
        _enter_intro()

func set_change_scene_on_start(v: bool) -> void:
    change_scene_on_start = v

func _apply_gba_display() -> void:
    var win := get_window()
    if win == null:
        return
    win.content_scale_size = Vector2i(GBA_WIDTH, GBA_HEIGHT)
    win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
    if DisplayServer.get_name() != "headless":
        win.size = Vector2i(GBA_WIDTH * WINDOW_SCALE, GBA_HEIGHT * WINDOW_SCALE)

func get_gba_size() -> Vector2i:
    return Vector2i(GBA_WIDTH, GBA_HEIGHT)

func get_window_pixel_size() -> Vector2i:
    return Vector2i(GBA_WIDTH * WINDOW_SCALE, GBA_HEIGHT * WINDOW_SCALE)

func _load_tex(file_name: String) -> Texture2D:
    var path := ASSET_DIR + file_name + ".png"
    if ResourceLoader.exists(path):
        return load(path) as Texture2D
    return null

func _load_assets() -> void:
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_pokeball",
              "gba_font", "ui_border", "ns_background", "ns_background_female", "ui_cursor", "ui_ok", "ui_back", "ui_underscore",
              "ns_kb_page0", "ns_kb_page1", "ns_kb_page2",
              "ns_kb_edge0", "ns_kb_edge1", "ns_kb_edge2"]:
        _textures[n] = _load_tex(n)
    _font_tex = _textures.get("gba_font")

func get_asset_paths() -> Array[String]:
    var out: Array[String] = []
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_pokeball",
              "gba_font", "ui_border", "ns_background", "ns_background_female", "ui_cursor", "ui_ok", "ui_back", "ui_underscore",
              "ns_kb_page0", "ns_kb_page1", "ns_kb_page2",
              "ns_kb_edge0", "ns_kb_edge1", "ns_kb_edge2"]:
        out.append(ASSET_DIR + n + ".png")
    out.append(META_PATH)
    out.append(FONT_WIDTHS_PATH)
    out.append(CHARMAP_PATH)
    return out

func assets_loaded_ok() -> bool:
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_pokeball",
              "gba_font", "ui_border", "ns_background"]:
        if _textures.get(n) == null:
            return false
    return _font_widths.size() > 0 and _charmap.size() > 0

func _load_meta() -> void:
    var f := FileAccess.open(META_PATH, FileAccess.READ)
    if f != null:
        var parsed = JSON.parse_string(f.get_as_text())
        f.close()
        if parsed is Dictionary:
            _meta = parsed
            if parsed.has("texts") and parsed["texts"] is Dictionary:
                _texts = parsed["texts"]
            if parsed.has("male_names"):
                _default_male = parsed["male_names"]
            if parsed.has("female_names"):
                _default_female = parsed["female_names"]
    # 字宽表
    var fw := FileAccess.open(FONT_WIDTHS_PATH, FileAccess.READ)
    if fw != null:
        var wp = JSON.parse_string(fw.get_as_text())
        fw.close()
        if wp is Array:
            _font_widths = wp
    # charmap
    var cf := FileAccess.open(CHARMAP_PATH, FileAccess.READ)
    if cf != null:
        var cp = JSON.parse_string(cf.get_as_text())
        cf.close()
        if cp is Dictionary:
            _charmap = cp

func _txt(key: String) -> String:
    return str(_texts.get(key, ""))

# ---------------------------------------------------------------------------
# 主循环
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
    _frame_accum += delta * FRAME_RATE
    var guard := 0
    while _frame_accum >= 1.0 and guard < 8:
        _frame_accum -= 1.0
        guard += 1
        _tick()
    # 开场白/主菜单全部为自定义 _draw 绘制，必须每帧请求重绘（淡入淡出、文字动画、闪烁）。
    queue_redraw()

func step_frames(n: int) -> void:
    for _i in n:
        _tick()
    queue_redraw()

func _tick() -> void:
    _frame += 1
    _stage_frame += 1
    _tick_fade()
    match _stage:
        ST_MENU:
            _tick_main_menu()
        ST_INTRO:
            _tick_intro()
        ST_WELCOME:
            if _advance_typing():
                _pokeball_active = true
                _pokeball_t = 0.0
                _goto(ST_POKEMON, _txt("this_is_pokemon"))
        ST_POKEMON:
            if _pokeball_active:
                _pokeball_t = minf(_pokeball_t + 1.0 / 60.0, 1.0)
            # 精灵球释放完成后，莲叶童子常驻显示在博士身旁（原版 lotad invisible=FALSE）
            if _pokeball_t >= 1.0:
                _lotad_alpha = 1.0
            if _advance_typing():
                _pokeball_active = false
                _lotad_alpha = 1.0
                _goto(ST_MAIN_SPEECH, _txt("main_speech"))
        ST_MAIN_SPEECH:
            if _advance_typing():
                _goto(ST_AND_YOU, _txt("and_you_are"))
        ST_AND_YOU:
            _tick_and_you()
        ST_GENDER:
            _advance_typing()
            _gender_menu_visible = true
        ST_WHATS_NAME:
            if _advance_typing():
                _open_naming_screen()
        ST_NAMING:
            pass  # 交互阶段，由输入驱动
        ST_SOITS:
            _tick_soits()
        ST_YOURE:
            _tick_youre()
        ST_READY:
            _tick_ready()
        ST_FADE_OUT:
            _tick_fade_out()
        ST_DONE:
            pass

func _goto(stage: String, dialogue: String = "") -> void:
    _stage = stage
    _stage_frame = 0
    if dialogue != "":
        _start_dialogue(dialogue)
    else:
        _dialog_visible = false

func _tick_fade() -> void:
    if _fade_dir < 0:
        _fade_alpha = maxf(0.0, _fade_alpha - 1.0 / FADE_OUT_FRAMES)
        if _fade_alpha <= 0.0:
            _fade_dir = 0
    elif _fade_dir > 0:
        _fade_alpha = minf(1.0, _fade_alpha + 1.0 / FADE_OUT_FRAMES)
        if _fade_alpha >= 1.0:
            _fade_dir = 0

# ---- 阶段：主菜单（原版 main_menu.c：CONTINUE / NEW GAME）--------------------
func _has_continue_save() -> bool:
    if save_path_override != "":
        # JSON 主/备 或 同名原版卡带 .sav（或直接指定 .sav）均视为可 CONTINUE
        return GameSystemsScript.has_valid_save(save_path_override)
    return GameSystemsScript.list_saves().size() > 0

func refresh_main_menu_save() -> bool:
    _menu_has_save = _has_continue_save()
    _refresh_main_menu_bg_gender()
    return _menu_has_save


## 读取存档里的主角性别（只关心 FEMALE，其余/失败均按 MALE）。支持 JSON 存档与
## 原版 .sav（含 JSON 不存在但有伴随 .sav 的情况）。
func _read_save_player_gender(path: String) -> String:
    if path == "":
        return ""
    var doc: Dictionary = {}
    if path.to_lower().ends_with(".sav"):
        var sr = GameSystemsScript.read_sav_file(path)
        if bool(sr.get("ok", false)) and sr.get("data") is Dictionary:
            doc = sr["data"] as Dictionary
    else:
        var jr = GameSystemsScript.read_save(path)
        if bool(jr.get("ok", false)) and jr.get("data") is Dictionary:
            doc = jr["data"] as Dictionary
        else:
            var sp: String = GameSystemsScript.sav_path_for(path)
            if FileAccess.file_exists(sp):
                var sr2 = GameSystemsScript.read_sav_file(sp)
                if bool(sr2.get("ok", false)) and sr2.get("data") is Dictionary:
                    doc = sr2["data"] as Dictionary
    if doc.is_empty():
        return ""
    var g = doc.get("player_gender", "")
    if (g == null or str(g) == "") and doc.get("SaveBlock2") is Dictionary:
        g = (doc["SaveBlock2"] as Dictionary).get("player_gender", "")
    var gs := str(g).to_upper()
    if gs == "FEMALE" or gs == "1":
        return "FEMALE"
    return ""


func _continue_save_gender() -> String:
    if not _has_continue_save():
        return ""
    var path := save_path_override
    if path == "":
        var saves: Array = GameSystemsScript.list_saves()
        if saves.is_empty():
            return ""
        path = str((saves[0] as Dictionary).get("path", ""))
        for sv in saves:
            if sv is Dictionary and int((sv as Dictionary).get("slot", 0)) == 1:
                path = str((sv as Dictionary).get("path", ""))
                break
    return _read_save_player_gender(path)


func _refresh_main_menu_bg_gender() -> void:
    _menu_bg_gender = "FEMALE" if _continue_save_gender() == "FEMALE" else "MALE"


## 主菜单底色（原版 main_menu.c sMainMenuBg 性别色：男蓝 / 女粉）。
func get_main_menu_bg_color() -> Color:
    return C_MAIN_MENU_BG_FEMALE if _menu_bg_gender == "FEMALE" else C_MAIN_MENU_BG_MALE


func _enter_main_menu() -> void:
    _stage = ST_MENU
    _stage_frame = 0
    _scene_switch_scheduled = false
    _dialog_visible = false
    _gender_menu_visible = false
    _yesno_visible = false
    _sky_alpha = 0.0
    _platform_alpha = 0.0
    _birch_alpha = 0.0
    _lotad_alpha = 0.0
    _player_alpha = 0.0
    _fade_alpha = 1.0
    _fade_dir = -1
    _palette_fade = 0.0
    _menu_has_save = _has_continue_save()
    _refresh_main_menu_bg_gender()
    _menu_cursor = 0

func main_menu_items() -> Array:
    # 可操作项（测试与光标循环依赖）：无存档仅 NEW GAME，有存档 CONTINUE/NEW GAME。
    # OPTION 作为原版视觉项在绘制时补出，但不参与光标/确认（本项目未实现设置菜单）。
    var out: Array = []
    if _menu_has_save:
        out.append("CONTINUE")
    out.append("NEW GAME")
    return out

func get_main_menu_items() -> Array:
    return main_menu_items()

func get_main_menu_state() -> Dictionary:
    return {
        "stage": _stage, "has_save": _menu_has_save, "cursor": _menu_cursor,
        "items": main_menu_items(), "fade_alpha": _fade_alpha,
        "scene_switch_scheduled": _scene_switch_scheduled,
        "bg_gender": _menu_bg_gender, "bg_color": get_main_menu_bg_color(),
    }

func _tick_main_menu() -> void:
    # 仅等待淡入完成与按键；光标闪烁由绘制时读取帧号
    pass

func move_main_menu(d: int) -> void:
    if _stage != ST_MENU:
        return
    var n := main_menu_items().size()
    if n > 0:
        _menu_cursor = wrapi(_menu_cursor + d, 0, n)

func confirm_main_menu() -> void:
    if _stage != ST_MENU:
        return
    if _fade_alpha > 0.05:
        return
    var items := main_menu_items()
    var sel := str(items[clampi(_menu_cursor, 0, maxi(0, items.size() - 1))])
    if sel == "CONTINUE":
        _continue_game()
    else:
        _menu_cursor = 0
        _enter_intro()

func _continue_game() -> void:
    _stage = "loading"
    _stage_frame = 0
    var meta := {"slot": 1}
    if save_path_override != "":
        meta["path"] = save_path_override
    Engine.set_meta("overworld_load_save", meta)
    if change_scene_on_start:
        _scene_switch_scheduled = true
        get_tree().change_scene_to_file(OVERWORLD_SCENE)
    else:
        _stage = ST_DONE
        _scene_switch_scheduled = true

func _draw_main_menu() -> void:
    # 原版 main_menu.c：纯色底随存档性别（男 RGB(4,16,31) 蓝 / 女 RGB(31,3,21) 粉，
    # 无存档默认男，由 _refresh_main_menu_bg_gender 从存档读取），菜单窗口从
    # tilemapLeft=2/top=1 起（像素 16,8），每项宽 26 tile(208px)、高 2 tile(16px)，
    # 选中项白底、未选中灰底，选中项左侧 ▶ 箭头；无游戏 logo、无底部提示。
    var bg_top := get_main_menu_bg_color()
    draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), bg_top)
    var items := main_menu_items()
    var mx := 16.0
    var my := 8.0
    var mw := 208.0
    var mh := 24.0
    var gap := 4.0
    # 原版无存档时菜单为 NEW GAME / OPTION；有存档为 CONTINUE / NEW GAME / OPTION / MYSTERY GIFT
    var labels_full := ["CONTINUE", "NEW GAME", "OPTION", "MYSTERY GIFT"]
    var shown: Array = []
    for it in items:
        shown.append(str(it))
    shown.append("OPTION")  # 原版视觉项，灰色不可选
    for i in range(shown.size()):
        var label := str(shown[i])
        var yy := my + i * (mh + gap)
        var selected := (i == _menu_cursor and i < items.size())
        # 外框（深蓝灰阴影）+ 内底（选中白、未选中灰）
        draw_rect(Rect2(mx - 2, yy - 2, mw + 4, mh + 4), Color(0.20, 0.20, 0.42, 1.0))
        draw_rect(Rect2(mx - 1, yy - 1, mw + 2, mh + 2), Color(0.55, 0.55, 0.68, 1.0))
        if selected:
            draw_rect(Rect2(mx, yy, mw, mh), Color(1, 1, 1, 1.0))
            _draw_triangle(Vector2(mx + 4, yy + 9), C_CURSOR)
            _gba_draw_text(Vector2(mx + 16, yy + 5), label, C_TEXT)
        else:
            draw_rect(Rect2(mx, yy, mw, mh), Color(0.55, 0.55, 0.55, 1.0))
            _gba_draw_text(Vector2(mx + 16, yy + 5), label, Color(0.18, 0.18, 0.22, 1.0))
    if _fade_alpha > 0.001:
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(0, 0, 0, _fade_alpha))

# ---- 阶段：黑幕淡入 --------------------------------------------------------
func _enter_intro() -> void:
    _stage = ST_INTRO
    _stage_frame = 0
    _fade_alpha = 1.0
    _fade_dir = -1
    _palette_fade = 0.0
    _sky_alpha = 0.0
    _platform_alpha = 0.0
    _platform_x = 0
    _birch_alpha = 0.0
    _lotad_alpha = 0.0
    _player_alpha = 0.0

func _tick_intro() -> void:
    _palette_fade = clampf(float(_stage_frame) / 24.0, 0.0, 1.0)
    _sky_alpha = clampf(float(_stage_frame) / 16.0, 0.0, 1.0)
    var pf := clampf(float(_stage_frame - 24) / float(PLATFORM_FADE_DELAY * 8), 0.0, 1.0)
    _platform_alpha = pf
    _birch_alpha = clampf(float(_stage_frame - 24) / float(SPRITE_FADE_DELAY * 16), 0.0, 1.0)
    # 原版：intro/welcome 阶段只有博士站在平台上，莲叶童子此时 invisible=TRUE，
    # 直到 This is a POKéMON 才由精灵球释放出来。
    _lotad_alpha = 0.0
    if _stage_frame >= WAIT_BIRCH_FRAMES:
        _birch_alpha = 1.0
        _lotad_alpha = 0.0
        _platform_alpha = 1.0
        _sky_alpha = 1.0
        _start_dialogue(_txt("welcome"))
        _stage = ST_WELCOME
        _stage_frame = 0

# ---- 对话逐字打印（原版分页）------------------------------------------------
func _start_dialogue(text: String) -> void:
    _dialog_text = text
    _dialog_visible = true
    _pages = _build_pages(text)
    _page_index = 0
    _page_typed = 0
    _page_hold = 0
    _typed = 0
    _type_timer = 0
    _pause_timer = 0

## 解析原版控制符：\n 换行（同页）、\p 换页清框、\l 换页并保留上一行（上滚）。
func _build_pages(raw: String) -> Array:
    var pages: Array = []
    var cur_lines: Array = []
    var cur := ""
    var i := 0
    var n := raw.length()
    while i < n:
        var ch := raw[i]
        if ch == "\\" and i + 1 < n:
            var nx := raw[i + 1]
            if nx == "n":
                cur_lines.append(cur)
                cur = ""
                i += 2
                continue
            elif nx == "l" or nx == "p":
                if cur != "" or not cur_lines.is_empty():
                    if cur != "" or cur_lines.is_empty():
                        cur_lines.append(cur)
                    pages.append({"lines": cur_lines})
                    if nx == "l" and not cur_lines.is_empty():
                        cur_lines = [cur_lines[cur_lines.size() - 1]]
                    else:
                        cur_lines = []
                cur = ""
                i += 2
                continue
            else:
                # 其它转义（如 \e）忽略
                i += 2
                continue
        if ch == "\n":
            cur_lines.append(cur)
            cur = ""
            i += 1
            continue
        cur += ch
        i += 1
    if cur != "" or not cur_lines.is_empty():
        cur_lines.append(cur)
        pages.append({"lines": cur_lines})
    return pages

func _page_flat(pg: Dictionary) -> String:
    var lines: Array = pg.get("lines", [])
    var out := ""
    for i in range(lines.size()):
        if i > 0:
            out += "\n"
        out += str(lines[i])
    return out

## 推进当前页逐字打印；页尾停留后自动翻页；整段所有页完成才返回 true。
func _advance_typing() -> bool:
    if not _dialog_visible or _pages.is_empty():
        return true
    if _pause_timer > 0:
        _pause_timer -= 1
        return false
    var pg: Dictionary = _pages[_page_index]
    var flat := _page_flat(pg)
    # 页尾等待（原版等待按键；这里保留自动翻页便于纯帧驱动测试）
    if _page_hold > 0:
        _page_hold -= 1
        if _page_hold == 0:
            if _page_index < _pages.size() - 1:
                _next_page()
            return _page_index >= _pages.size() - 1 and _is_page_done()
        return false
    if _page_typed < flat.length():
        _type_timer += 1
        if _type_timer >= TEXT_DELAY_FRAMES:
            _type_timer = 0
            var ch := flat[_page_typed]
            _page_typed += 1
            _typed += 1
            if ch == "\n":
                _pause_timer = 6
        return false
    # 当前页打印完
    if _page_index >= _pages.size() - 1:
        return true
    _page_hold = PAGE_HOLD_FRAMES
    return false

func _is_page_done() -> bool:
    if _pages.is_empty():
        return true
    var flat := _page_flat(_pages[clampi(_page_index, 0, _pages.size() - 1)])
    return _page_typed >= flat.length()

func _next_page() -> void:
    if _page_index < _pages.size() - 1:
        _page_index += 1
        _page_typed = 0
        _type_timer = 0
        _page_hold = 0
        _pause_timer = 0

## 玩家按键/点击推进对话：当前页未打完→立即打完；已打完→翻下一页。
## 返回 true 表示消费了这次输入（处于多页对话中）。
func advance_dialogue_input() -> bool:
    if not _dialog_visible or _pages.is_empty():
        return false
    var flat := _page_flat(_pages[_page_index])
    if _page_typed < flat.length():
        _typed += flat.length() - _page_typed
        _page_typed = flat.length()
        _type_timer = 0
        _pause_timer = 0
        return true
    if _page_index < _pages.size() - 1:
        _next_page()
        return true
    return false

func _text_length() -> int:
    var total := 0
    for pg in _pages:
        total += _page_flat(pg).length()
    return total

# ---- 阶段：And you are → 平台滑走 + 主角淡入 ------------------------------
func _tick_and_you() -> void:
    var done := _advance_typing()
    _platform_alpha = clampf(1.0 - float(_stage_frame) / float(PLATFORM_FADE_FAST * 8), 0.0, 1.0)
    _birch_alpha = _platform_alpha
    _lotad_alpha = _platform_alpha
    if _stage_frame > 24:
        _platform_x = maxi(PLATFORM_SLIDE_TARGET, _platform_x - PLATFORM_SLIDE_STEP)
    if _platform_x <= PLATFORM_SLIDE_TARGET and _platform_alpha <= 0.0:
        _player_alpha = clampf(float(_stage_frame - 48) / float(SPRITE_FADE_FAST * 16), 0.0, 1.0)
        _player_x = PLAYER_REVEAL_X
    if done and _player_alpha >= 1.0 and _platform_x <= PLATFORM_SLIDE_TARGET:
        _gender_cursor = _gender
        _goto(ST_GENDER, _txt("boy_or_girl"))
        _gender_menu_visible = true

# ---- 阶段：性别选择 --------------------------------------------------------
func choose_gender(g: int) -> void:
    if _stage != ST_GENDER:
        return
    _gender = g
    _gender_cursor = g
    _gender_menu_visible = false
    # 原版：选完性别主角保持显示在右侧 x=180（精灵随性别切换），不消失也不移到中心；
    # 中心 x=120 只在 Are you ready 阶段才迁过去。
    _player_alpha = 1.0
    _player_x = PLAYER_REVEAL_X
    _player_y = SPRITE_Y
    _player_scale = 1.0
    _goto(ST_WHATS_NAME, _txt("whats_your_name"))

func _next_gender() -> void:
    _gender_cursor = (_gender_cursor + 1) % 2

# ---- 阶段：命名画面 --------------------------------------------------------
func _open_naming_screen() -> void:
    _stage = ST_NAMING
    _stage_frame = 0
    _dialog_visible = false
    # 原版 NAMING_SCREEN_PLAYER 的 copyExistingString=FALSE：输入框初始为空。
    # 预设名只会在玩家跳过命名时作为默认值使用，绝不直接显示在输入框里。
    _kb_page = 0
    _kb_col = 0
    _kb_row = 0
    _name_chars.clear()
    _name_input_done = false

func _kb_key_at(row: int, col: int) -> String:
    if _kb_page < 0 or _kb_page >= KB_KEYS.size():
        return " "
    if row < 0 or row >= KB_ROWS:
        return " "
    var s: String = KB_KEYS[_kb_page][row]
    if col < 0 or col >= s.length():
        return " "
    return s[col]

func kb_current_char() -> String:
    return _kb_key_at(_kb_row, _kb_col)

func get_kb_page() -> int:
    return _kb_page

func get_kb_keys_page() -> Array:
    return KB_KEYS

func kb_move(dc: int) -> void:
    # 左右移动列，按当前行实际键数循环
    var row: String = KB_KEYS[clampi(_kb_page, 0, KB_KEYS.size() - 1)][_kb_row]
    _kb_col = wrapi(_kb_col + dc, 0, row.length())

func kb_move_row(dr: int) -> void:
    # 上下移动行（0..3 字母行，4=LOWER，5=BACK，6=OK）；切到按钮行时列归零。
    _kb_row = wrapi(_kb_row + dr, 0, KB_ROW_COUNT)
    if _kb_row < KB_ROWS:
        var row: String = KB_KEYS[clampi(_kb_page, 0, KB_KEYS.size() - 1)][_kb_row]
        if _kb_col >= row.length():
            _kb_col = row.length() - 1
    else:
        _kb_col = 0

func _kb_activate_button() -> void:
    # 原版按钮快捷键：LOWER 翻页、BACK 退格、OK 确认
    if _kb_row == KB_LOWER_ROW:
        kb_page_next()
    elif _kb_row == KB_BACK_ROW:
        kb_backspace()
    elif _kb_row == KB_OK_ROW:
        confirm_name()

func kb_page_next() -> void:
    _kb_page = wrapi(_kb_page + 1, 0, KB_KEYS.size())

func kb_type_char() -> void:
    if _name_chars.size() < NAME_MAX_LEN:
        _name_chars.append(kb_current_char())

func kb_backspace() -> void:
    if _name_chars.size() > 0:
        _name_chars.pop_back()

func confirm_name() -> void:
    if _stage != ST_NAMING or _name_chars.size() == 0:
        return
    _player_name = ""
    for c in _name_chars:
        _player_name += c
    _name_input_done = true
    var t := _txt("so_its_player").replace("{PLAYER}", _player_name)
    _goto(ST_SOITS, t)
    _yesno_cursor = 0
    _yesno_visible = false

# ---- 阶段：So it's PLAYER? (YES/NO) ---------------------------------------
func _tick_soits() -> void:
    if _advance_typing():
        _yesno_visible = true

func answer_yesno(yes: bool) -> void:
    if _stage != ST_SOITS or not _yesno_visible:
        return
    _yesno_visible = false
    if yes:
        # 原版 ReshowBirchLotad：确认后主角先淡出，博士/莲叶童子淡入 platforms 滑回。
        _platform_x = PLATFORM_SLIDE_TARGET
        _player_alpha = 0.0
        _birch_alpha = 0.0
        _lotad_alpha = 0.0
        var t := _txt("youre_player").replace("{PLAYER}", _player_name)
        _goto(ST_YOURE, t)
    else:
        _gender_cursor = _gender
        _player_alpha = 1.0
        _player_x = PLAYER_CENTER_X
        _goto(ST_GENDER, _txt("boy_or_girl"))

# ---- 阶段：You're PLAYER（平台滑回 + 博士回归）----------------------------
func _tick_youre() -> void:
    var done := _advance_typing()
    _platform_x = mini(0, _platform_x + PLATFORM_SLIDE_STEP)
    _platform_alpha = clampf(float(_stage_frame) / float(PLATFORM_FADE_FAST * 8), 0.0, 1.0)
    _birch_alpha = _platform_alpha
    _lotad_alpha = _platform_alpha
    if done and _platform_x >= 0:
        _goto(ST_READY, _txt("are_you_ready"))

# ---- 阶段：Are you ready + 主角缩小 ---------------------------------------
func _tick_ready() -> void:
    var done := _advance_typing()
    # 原版 AreYouReady：博士/莲叶童子/平台淡出；主角在中心 x=120 淡入。
    _platform_alpha = clampf(1.0 - float(_stage_frame) / float(PLATFORM_FADE_FAST * 8), 0.0, 1.0)
    _birch_alpha = _platform_alpha
    _lotad_alpha = _platform_alpha
    _player_x = PLAYER_CENTER_X
    _player_alpha = clampf(float(_stage_frame) / float(SPRITE_FADE_FAST * 8), 0.0, 1.0)
    # 文本打印完成且角色淡入后，原版 ShrinkPlayer：
    #   AFFINEANIMCMD_FRAME(-2, -2, 0, 0x30) 每帧缩放 -2/256，共 48 帧；
    #   SpriteCB_MovePlayerDownWhileShrinking 每帧 y += 0.75px。
    if done and _shrink_t == 0 and _player_alpha >= 1.0:
        _shrink_t = 1
    if _shrink_t > 0:
        _shrink_t += 1
        _player_scale = maxf(0.0625, 1.0 - float(_shrink_t) * 2.0 / 256.0)
        _player_y = SPRITE_Y + int(float(_shrink_t) * 0.75)
        if _shrink_t >= SHRINK_FRAMES:
            _enter_fade_out()

func _enter_fade_out() -> void:
    _stage = ST_FADE_OUT
    _stage_frame = 0
    _palette_fade = 0.0
    _fade_out_white = true
    _fade_alpha = 0.0
    _fade_dir = 1

func _tick_fade_out() -> void:
    _fade_dir = 1
    if _fade_alpha >= 1.0:
        _stage = ST_DONE
        _stage_frame = 0
        _scene_switch_scheduled = true
        player_configured.emit(_gender, _player_name)
        finished.emit()
        if change_scene_on_start:
            # 原版链路：CB2_NewGameBirchSpeech 结束后 → CB2_NewGame →
            # NewGameInitData + gFieldCallback=ExecuteTruckSequence，从 InsideOfTruck
            # 货车内部开场（下货 → 动态传送至未白镇 → 触发妈妈/劲敌等开场事件）。
            # 此前错误地直接设 LittlerootTown，绕过了卡车序列与所有开场事件。
            Engine.set_meta("overworld_start_map", "InsideOfTruck")
            Engine.set_meta("overworld_player_name", _player_name if _player_name != "" else ("BRENDAN" if _gender == MALE else "MAY"))
            Engine.set_meta("overworld_player_gender", "MALE" if _gender == MALE else "FEMALE")
            Engine.set_meta("overworld_return_map", "LittlerootTown")
            # 触发原版 NewGameInitData：生成训练家 ID、清零游戏时间 / 图鉴 / 金钱等
            Engine.set_meta("overworld_new_game", {"map": "InsideOfTruck", "run_scripts": true})
            get_tree().change_scene_to_file(OVERWORLD_SCENE)

# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------
func _draw() -> void:
    if _stage == ST_MENU:
        _draw_main_menu()
        return
    draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), C_BLACK)
    var dim := _palette_fade
    _draw_tex("bs_sky", Vector2(0, 0), _sky_alpha * dim)
    _draw_tex("bs_platform", Vector2(_platform_x, 0), _platform_alpha * dim)
    _draw_tex("bs_birch", Vector2(BIRCH_X - 32, SPRITE_Y - 32), _birch_alpha * dim)
    if _pokeball_active and _pokeball_t < 1.0:
        _draw_pokeball()
    elif _lotad_alpha > 0.0:
        _draw_tex("bs_lotad", Vector2(LOTAD_X - 32, LOTAD_Y - 32), _lotad_alpha * dim)
    if _player_alpha > 0.0:
        var pname := "bs_brendan" if _gender_cursor == MALE else "bs_may"
        _draw_player(pname)
    if _dialog_visible:
        _draw_dialogue()
    if _gender_menu_visible:
        _draw_gender_menu()
    if _stage == ST_NAMING:
        _draw_naming_screen()
    if _yesno_visible:
        _draw_yesno()
    if _fade_alpha > 0.001:
        var fc := C_WHITE if _fade_out_white else C_BLACK
        fc.a = _fade_alpha
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), fc)

func _draw_tex(name: String, pos: Vector2, alpha: float) -> void:
    var tex: Texture2D = _textures.get(name)
    if tex == null or alpha <= 0.001:
        return
    var c := Color(1, 1, 1, clampf(alpha, 0.0, 1.0))
    draw_texture_rect(tex, Rect2(pos, tex.get_size()), false, c)

func _draw_player(name: String) -> void:
    var tex: Texture2D = _textures.get(name)
    if tex == null or _player_alpha <= 0.001:
        return
    var sz := tex.get_size() * _player_scale
    # 原版主角仿射精灵以中心 (_player_x, _player_y) 缩放，无额外脚底下移；
    # Are you ready 阶段的下移由 SpriteCB_MovePlayerDownWhileShrinking 每帧 +0.75 完成。
    var pos := Vector2(_player_x - sz.x / 2.0, _player_y - sz.y / 2.0)
    var c := Color(1, 1, 1, clampf(_player_alpha, 0.0, 1.0))
    draw_texture_rect(tex, Rect2(pos, sz), false, c)

func _draw_pokeball() -> void:
    # 原版 CreatePokeballSpriteToReleaseMon(spriteId, ..., 112, 58, 0, 0, 32, ...)：
    # 精灵球 OAM 为 16×16（sBallOamData SPRITE_SIZE(16x16)），从博士手 (112,58) 抛物线
    # 抛到莲叶童子处 (100,75)，旋转后在目标点开合，精灵以 BATTLER_AFFINE_EMERGE 弹出。
    var tex: Texture2D = _textures.get("bs_pokeball")
    var t := clampf(_pokeball_t, 0.0, 1.0)
    var BALL_FROM := Vector2(112.0, 58.0)   # 原版抛出点
    var BALL_TO := Vector2(100.0, 75.0)     # 原版落点（lotad 位置）
    var T_FLIGHT := 0.55
    var T_OPEN := 0.78
    var BALL_SIZE := 16.0                    # 原版精灵球 16×16（此前误用 32）
    if t < T_OPEN and tex != null:
        var px: float
        var py: float
        var ball_scale := 1.0
        var ball_squash := 1.0
        var ball_alpha := 1.0
        if t < T_FLIGHT:
            var ft := t / T_FLIGHT
            px = lerpf(BALL_FROM.x, BALL_TO.x, ft)
            py = lerpf(BALL_FROM.y, BALL_TO.y, ft) - sin(ft * PI) * 22.0
            ball_squash = 0.35 + 0.65 * absf(cos(ft * PI * 3.0))  # GBA 球绕轴旋转压扁
        else:
            var ot := (t - T_FLIGHT) / (T_OPEN - T_FLIGHT)
            px = BALL_TO.x
            py = BALL_TO.y
            ball_scale = 1.0 + ot * 0.5
            ball_alpha = 1.0 if int(ot * 8.0) % 2 == 0 else 0.35
        var bw := BALL_SIZE * ball_scale * ball_squash
        var bh := BALL_SIZE * ball_scale
        draw_texture_rect(tex, Rect2(Vector2(px - bw / 2.0, py - bh / 2.0), Vector2(bw, bh)),
                          false, Color(1, 1, 1, ball_alpha))
    # 莲叶童子：球开启后以缩放弹出（scale 0.3→1.0）
    if t >= T_FLIGHT:
        var et := clampf((t - T_FLIGHT) / (1.0 - T_FLIGHT), 0.0, 1.0)
        var emerge := clampf(et * 1.5, 0.0, 1.0)
        var sc := 0.3 + 0.7 * ease_out_back(emerge)
        var rise := (1.0 - emerge) * 8.0
        var lotex: Texture2D = _textures.get("bs_lotad")
        if lotex != null:
            var lw := 64.0 * sc
            var lh := 64.0 * sc
            var lx := LOTAD_X - lw / 2.0
            var ly := LOTAD_Y - lh / 2.0 - rise
            draw_texture_rect(lotex, Rect2(Vector2(lx, ly), Vector2(lw, lh)), false,
                              Color(1, 1, 1, clampf(emerge * 2.0, 0.0, 1.0)))

func ease_out_back(x: float) -> float:
    var c1 := 1.70158
    var c3 := c1 + 1.0
    return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

# ---- 原版 GBA 像素字体绘制 ------------------------------------------------
## 取单个字符的 GBA code（来自 charmap），未知字符回退空格。
func _char_code(ch: String) -> int:
    if ch.length() == 0:
        return 0
    if _charmap.has(ch):
        return int(_charmap[ch])
    # 常见 ASCII 回退映射
    var c := ch.unicode_at(0)
    if c >= 65 and c <= 90:
        return 0xBB + (c - 65)   # A-Z
    if c >= 97 and c <= 122:
        return 0xD5 + (c - 97)   # a-z
    if c >= 48 and c <= 57:
        return 0xA1 + (c - 48)   # 0-9
    return 0

## 单字符像素宽度（含字距 1px）。特殊标记 ^ | 宽度为 0。
func _char_width(ch: String) -> int:
    if ch == "^" or ch == "|":
        return 0
    var code := _char_code(ch)
    var w := 6
    if code < _font_widths.size():
        w = int(_font_widths[code])
    return maxi(1, w)  # 宽度表已是含字距的 advance width

## 计算字符串像素宽度。
func _text_px_width(s: String) -> int:
    var w := 0
    for ch in s:
        w += _char_width(ch)
    return w

## 用原版字体逐字绘制。字体图集是白字，col 为调制色；白底窗口默认用深色字。
## shadow 非透明时先在 (x+1,y+1) 画一次描边，用于红底反白字增强可读性。
func _gba_draw_text(pos: Vector2, text: String, col: Color = C_TEXT,
                    shadow: Color = Color(0, 0, 0, 0)) -> void:
    if _font_tex == null:
        return
    var x := pos.x
    var y := pos.y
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
        if shadow.a > 0.001:
            draw_texture_rect_region(_font_tex, Rect2(x + 1, y + 1, cw, FONT_GLYPH_H), src, shadow, false)
        draw_texture_rect_region(_font_tex, Rect2(x, y, cw, FONT_GLYPH_H), src, col, false)
        x += cw

## 原版 message_box 边框（ui_border.png 40×24）：
##   [0..16 左角][16..24 顶/底中段][24..40 右角] × [0..8 上][8..16 中][16..24 下]
## 圆角宽 16px，侧边厚 8px，内部白底（与原版 NewGameBirchSpeech_CreateDialogueWindowBorder 一致）。
func _draw_border(rect: Rect2) -> void:
    var tex: Texture2D = _textures.get("ui_border")
    if tex == null:
        draw_rect(rect, C_WIN_BG)
        return
    var r := rect
    if r.size.x < 40.0 or r.size.y < 24.0:
        # 过小的框退化：拉伸整个素材
        draw_texture_rect(tex, r, false)
        return
    # 上边：左角 + 顶边 + 右角
    draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y, 16, 8), Rect2(0, 0, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x + 16, r.position.y, r.size.x - 32, 8), Rect2(16, 0, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 16, r.position.y, 16, 8), Rect2(24, 0, 16, 8))
    # 下边：三个同上翻转的 tile 已预烘焙到素材下排
    draw_texture_rect_region(tex, Rect2(r.position.x, r.end.y - 8, 16, 8), Rect2(0, 16, 16, 8))
    draw_texture_rect_region(tex, Rect2(r.position.x + 16, r.end.y - 8, r.size.x - 32, 8), Rect2(16, 16, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 16, r.end.y - 8, 16, 8), Rect2(24, 16, 16, 8))
    # 左右侧边（8px 厚，纵向拉伸）
    draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y + 8, 8, r.size.y - 16), Rect2(0, 8, 8, 8))
    draw_texture_rect_region(tex, Rect2(r.end.x - 8, r.position.y + 8, 8, r.size.y - 16), Rect2(32, 8, 8, 8))
    # 内部填充（原版 tile9 白底）
    draw_rect(Rect2(r.position.x + 8, r.position.y + 8, r.size.x - 16, r.size.y - 16), C_WIN_BG)

func _draw_triangle(pos: Vector2, col: Color) -> void:
    var pts := PackedVector2Array([pos, pos + Vector2(6, 0), pos + Vector2(3, 5)])
    draw_colored_polygon(pts, col)

func _draw_dialogue() -> void:
    _draw_border(Rect2(DLG_X, DLG_Y, DLG_W, DLG_H))
    if _pages.is_empty():
        return
    var pg: Dictionary = _pages[clampi(_page_index, 0, _pages.size() - 1)]
    var flat := _page_flat(pg)
    var shown := flat.substr(0, mini(_page_typed, flat.length()))
    # 按 \n 分段（每页 ≤ 2 行），超宽行按像素裁切
    var segs := shown.split("\n", true)
    for i in range(mini(segs.size(), TEXT_LINES)):
        var line: String = segs[i]
        while _text_px_width(line) > DLG_W - 32 and line.length() > 0:
            line = line.substr(0, line.length() - 1)
        var ty := TEXT_Y + i * GBA_LINE_H
        _gba_draw_text(Vector2(TEXT_X, ty), line)
    if _page_typed >= flat.length():
        _draw_triangle(Vector2(DLG_X + DLG_W - 14, DLG_Y + DLG_H - 11), C_CURSOR)

func _draw_gender_menu() -> void:
    var labels := ["BOY", "GIRL"]
    var mx := 24
    var my := 40
    # 两行 15px 字形：框高 = 16(上下 8px 边) + 30 = 46 → 取 48
    _draw_border(Rect2(mx, my, 64, 48))
    for i in range(2):
        var ty := my + 10 + i * GBA_LINE_H
        if i == _gender_cursor:
            _gba_draw_text(Vector2(mx + 14, ty), labels[i], C_CURSOR)
            _draw_triangle(Vector2(mx + 4, ty + 3), C_CURSOR)
        else:
            _gba_draw_text(Vector2(mx + 14, ty), labels[i])

func _draw_naming_screen() -> void:
    # 原版命名画面：ns_background.png 直接取自真机空白帧（n205），逐像素精确包含
    #   顶部蓝条 #1073E7 + MOVE/OK/BACK 操作提示、米黄横纹背景、大框（小人 + YOUR NAME?
    #   标题 + 名字输入区的 ▶ 箭头与 7 格下划线长度条）、键盘蓝灰框 #7BAAC6、
    #   右侧三组按钮（棕色 lower + SELECT 提示框 / 黄色 BACK + B BUTTON / 黄色 OK + START）。
    # 这里只重绘动态部分：键盘字母（随页）、选中粉色光标、已输入名字、翻页时的按钮标签。
    # 命名框内的小人头像随性别切换：原版 NamingScreen_CreatePlayerIcon 用
    # GetRivalAvatarGraphicsIdByStateIdAndGender 创建主角南向帧（BOY=布兰登绿发 / GIRL=小遥棕发）。
    # ns_background.png 烘焙的是男孩头像，女孩用 ns_background_female.png（仅头像区逐像素取自
    # 真机选 GIRL 后的命名帧，其余与男孩版完全一致）。
    var bg_key := "ns_background_female" if _gender == FEMALE else "ns_background"
    var bg: Texture2D = _textures.get(bg_key)
    if bg == null:
        bg = _textures.get("ns_background")
    if bg != null:
        draw_texture_rect(bg, Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), false)
    else:
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(0.94, 0.92, 0.80))

    # 名字输入：原版在 ▶ 箭头（x74-82）之后逐字显示，起点 x86，每字 8px。
    # 背景已画好箭头和下划线长度条，这里只填已输入字符（深蓝黑字，原版无阴影）。
    var name_str := ""
    for c in _name_chars:
        name_str += c
    if name_str.length() > 0:
        _gba_draw_text(Vector2(86.0, 52.0), name_str, C_TEXT)

    # 键盘+按钮区：三页素材直接取自原版真机帧（ns_kb_page0/1/2.png，208×76），
    # 覆盖屏幕 x20-228 y76-152。字母、背景色（大写蓝灰/小写棕橙/符号绿）、
    # 按钮标签（lower/others/upper，含 SELECT/B BUTTON/START 提示框）全部 100% 原版像素，
    # 不再用代码重绘（旧方案字体模糊、sz 位置偏、upper/others 与 lower 不像）。
    var kb_page := clampi(_kb_page, 0, 2)
    # 键盘区左侧边框 x17-19：背景 ns_background 取自蓝页空白帧，该处残留蓝色边框。
    # 小写页(棕)/符号页(绿)必须按页覆盖为对应边框色，否则露出蓝边。
    # edge 小图(3x76)逐像素取自原版真机帧 pg*_btn_*.ppm 的 x17-19。
    var kb_edge: Texture2D = _textures.get("ns_kb_edge%d" % kb_page)
    if kb_edge != null:
        draw_texture_rect(kb_edge, Rect2(17, 76, 3, 76), false)
    var kb_tex: Texture2D = _textures.get("ns_kb_page%d" % kb_page)
    if kb_tex != null:
        draw_texture_rect(kb_tex, Rect2(20, 76, 208, 76), false)

    # 动态选中光标：字母行画浅粉框（原版 252,203,216，中心对准字母中心）；
    # 按钮行画浅粉小三角。光标是唯一动态元素，随方向键移动。
    if _kb_row < KB_ROWS:
        var row: String = str(KB_KEYS[kb_page][_kb_row])
        var cc := clampi(_kb_col, 0, row.length() - 1)
        if cc < KB_COL_X.size():
            var cx: float = float(KB_COL_X[cc])
            var cy: float = KB_BASE_Y + _kb_row * KB_ROW_STEP
            _draw_kb_cursor(cx, cy)
    else:
        # 按钮行：LOWER/BACK/OK 三按钮中心 y≈84/116/140，三角在 x186。
        var by := 84.0 + (_kb_row - KB_ROWS) * 28.0
        _draw_triangle(Vector2(186.0, by + 2.0), Color(252.0 / 255.0, 203.0 / 255.0, 216.0 / 255.0, 1.0))

func _draw_kb_cursor(cx: float, top_y: float) -> void:
    # 原版选中字母框：浅粉描边（真机取色 252,203,216），实测 12×16，
    # 顶部 y=字母顶+1（屏幕 y80-95），以字母中心 cx 居中，中间透明露出烘焙字母。
    var pink := Color(252.0 / 255.0, 203.0 / 255.0, 216.0 / 255.0, 1.0)
    var r := Rect2(cx - KB_CURSOR_W / 2.0, top_y + 1.0, KB_CURSOR_W, KB_CURSOR_H)
    draw_rect(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, 1), pink)
    draw_rect(Rect2(r.position.x + 1, r.end.y - 1, r.size.x - 2, 1), pink)
    draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), pink)
    draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), pink)

func _draw_yesno() -> void:
    var mx: float = 144.0
    var my: float = 84.0
    _draw_border(Rect2(mx, my, 68, 48))
    var labels := ["YES", "NO"]
    for i in range(2):
        var ty: float = my + 10 + i * GBA_LINE_H
        var tcol: Color = C_CURSOR if i == _yesno_cursor else C_TEXT
        if i == _yesno_cursor:
            _draw_triangle(Vector2(mx + 5, ty + 3), C_CURSOR)
        _gba_draw_text(Vector2(mx + 15, ty), labels[i], tcol)

# ---------------------------------------------------------------------------
# 输入处理
# ---------------------------------------------------------------------------
func _naming_activate() -> void:
    if _kb_row >= KB_LOWER_ROW:
        _kb_activate_button()
    else:
        kb_type_char()

func _primary_action() -> void:
    if _stage == ST_MENU:
        confirm_main_menu()
        return
    if _stage == ST_NAMING:
        _naming_activate()
    elif _stage == ST_SOITS and _yesno_visible:
        answer_yesno(_yesno_cursor == 0)
    elif _dialog_visible and advance_dialogue_input():
        return

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey:
        var k := event as InputEventKey
        if not k.pressed or k.echo:
            return
        if k.keycode == KEY_ESCAPE:
            get_tree().quit()
            return
        # 对话推进：当前页未打完→立即补完；多页→翻下一页（单页完成后继续走阶段按键）
        if _dialog_visible and _stage != ST_SOITS and _stage != ST_NAMING:
            if k.keycode in [KEY_ENTER, KEY_SPACE, KEY_Z]:
                if advance_dialogue_input():
                    return
        match _stage:
            ST_MENU:
                if k.keycode in [KEY_UP, KEY_W]:
                    move_main_menu(-1)
                elif k.keycode in [KEY_DOWN, KEY_S]:
                    move_main_menu(1)
                elif k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
                    confirm_main_menu()
            ST_GENDER:
                if k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
                    _next_gender()
                elif k.keycode in [KEY_ENTER, KEY_SPACE]:
                    choose_gender(_gender_cursor)
            ST_NAMING:
                match k.keycode:
                    KEY_LEFT:
                        kb_move(-1)
                    KEY_RIGHT:
                        kb_move(1)
                    KEY_UP:
                        kb_move_row(-1)
                    KEY_DOWN:
                        kb_move_row(1)
                    KEY_TAB:
                        kb_page_next()
                    KEY_BACKSPACE:
                        kb_backspace()
                    KEY_ENTER:
                        _naming_activate()
                    KEY_SPACE:
                        kb_type_char()
            ST_SOITS:
                if _yesno_visible:
                    if k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
                        _yesno_cursor = 1 - _yesno_cursor
                    elif k.keycode in [KEY_ENTER, KEY_SPACE]:
                        answer_yesno(_yesno_cursor == 0)

func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mb := event as InputEventMouseButton
        if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
            accept_event()
            _primary_action()

# ---------------------------------------------------------------------------
# 状态查询（测试 / 调试）
# ---------------------------------------------------------------------------
func get_stage() -> String:
    return _stage

func get_frame() -> int:
    return _frame

func get_stage_frame() -> int:
    return _stage_frame

func is_scene_switch_scheduled() -> bool:
    return _scene_switch_scheduled

func get_player_gender() -> int:
    return _gender

func get_player_name() -> String:
    return _player_name

func get_gender_cursor() -> int:
    return _gender_cursor

func is_gender_menu_visible() -> bool:
    return _gender_menu_visible

func get_typed_chars() -> int:
    return _typed

func is_text_done() -> bool:
    return _typed >= _text_length()

func get_text_length() -> int:
    return _text_length()

func get_platform_alpha() -> float:
    return _platform_alpha

func get_platform_x() -> int:
    return _platform_x

func get_player_alpha() -> float:
    return _player_alpha

func get_player_x() -> int:
    return _player_x

func get_page_count() -> int:
    return _pages.size()

func get_page_index() -> int:
    return _page_index

func get_player_scale() -> float:
    return _player_scale

func get_name_chars() -> Array:
    return _name_chars.duplicate()

func is_naming_done() -> bool:
    return _name_input_done

func is_yesno_visible() -> bool:
    return _yesno_visible

func get_main_scene_path() -> String:
    return MAIN_SCENE

func get_overworld_scene_path() -> String:
    return OVERWORLD_SCENE

func get_fade_alpha() -> float:
    return _fade_alpha

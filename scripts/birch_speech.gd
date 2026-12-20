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
# 主菜单画面（原版 main_menu.c InitMainMenu/Task_DisplayMainMenu）：
#   - 背景不是性别色，而是 backdrop = palette 0 颜色 0 = main_menu_bg.pal[0] (139,148,255)；
#     性别色 (RGB(4,16,31) 蓝 / RGB(31,3,21) 粉) 只用于存档信息行文字（BG_PLTT 15 + 1）。
#   - 菜单窗口用默认边框 window/1.png（24×24 九宫格）+ 白底；GI 调色板向白过渡后的
#     亮度由 BLDY=7 压暗（out = c - (c+1)*7/16），选中窗口位于 WIN0 内不受压暗。
#   - 标题文字 sTextColor_Headers：白底索引 0xA（白）+ 字色索引 0xB (12,12,12) + 阴影 0xC (26,26,25)。
#   - 存档信息 sTextColor_MenuInfo：字色索引 0x1（性别蓝/粉）+ 阴影索引 0xC。
const C_MENU_BACKDROP := Color8(140, 148, 255)
const C_MENU_FILL := Color8(255, 255, 255)
const C_MENU_HEAD_FG := Color8(99, 99, 99)        # RGB(12,12,12) → (99,99,99)
const C_MENU_HEAD_SHADOW := Color8(214, 214, 206) # RGB(26,26,25) → (214,214,206)
const MENU_LEFT_TILE := 2
const MENU_WIDTH_TILE := 26
const MENU_BLDY := 7
const MENU_TEXT_PLAYER := "PLAYER"
const MENU_TEXT_TIME := "TIME"
const MENU_TEXT_POKEDEX := "POKéDEX"
const MENU_TEXT_BADGES := "BADGES"

# 颜色（GBA 5bit 近似 8bit）
const C_BLACK := Color(0, 0, 0)
const C_WHITE := Color(1, 1, 1)
# 原版 message_box.pal：索引2=(99,99,99) 主字、索引3=(214,214,206) 阴影、索引4=(231,8,8) 红。
const C_TEXT := Color8(99, 99, 99)
const C_TEXT_SHADOW := Color8(214, 214, 206)
const C_WIN_BG := Color(1, 1, 1, 1)            # 原版 message box 白底（palette 15 索引1）
const C_WIN_BORDER := Color8(0, 255, 156)      # message_box.pal 索引13 薄荷绿
const C_CURSOR := Color8(231, 8, 8)            # message_box.pal 索引4 红（箭头/选中项）
const DLG_ARROW_OFFSETS := [0, 1, 2, 1]        # sDownArrowYCoords
const DLG_ARROW_DELAY := 9                     # 原版 downArrowDelay=8 → 每 9 帧换相位
const DLG_ARROW_Y_OFFSET := 5                  # 16px 条带中箭头起始行
const DLG_ARROW_PATTERN := ["ggggggg", "gRRRRRg", "gRRRRRg", "gRRRRRg", ".gRRRg.", "..gRg..", "...g..."]

# 对话窗口：原版 sNewGameBirchSpeechTextWindows[0]（left=2 top=15 width=27 height=4）。
# 边框向外扩 2 tile，实际框体 = (x-2, y-1) 起、宽 width+3、高 height+2 tile →
# 全宽 240px、贴屏幕底部：Rect2(0, 112, 240, 48)。内部白底 8px 边距。
const DLG_X := 0
const DLG_Y := 112
const DLG_W := 240
const DLG_H := 48
const TEXT_X := 16             # 框内 1 tile 边距
const TEXT_Y := 121            # 窗口 y=120 + 文本 y 偏移 1（原版真机字形顶 y=122）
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
# 精灵球释放莲叶童子（pokeball.c CreatePokeballSpriteToReleaseMon + SpriteCB_PokeballReleaseMon +
# SpriteCB_ReleasedMonFlyOut + AnimateBallOpenParticles + LaunchBallFadeMonTask）：
#   球 (112,58) 静止 32 帧（闭合帧）→ 张开（帧 4 ×5 tick → 帧 8 透明 ×5 tick）；
#   同时开球粒子 16 帧内每帧生成 1 只（8×8，8 方向扩容到半径 48）；BG 调色板向白闪 16 帧、
#   保持后 16 帧恢复；莲叶童子从球位 (112,58) 以缩放 0x28/256→1.0 弹出并沿正弦弧线飞到
#   (100,75)（32 帧，因 x2=y2=-32·sin(πt/128) 先向左上飞再落回）；调色板先全混向
#   gBallOpenFadeColors[POKE]=RGB(31,22,30) 粉白，再随闪光淡出 16 帧恢复原色。
const BALL_X := 112
const BALL_Y := 58
const BALL_DELAY_FRAMES := 32
const BALL_PARTICLE_X := 112
const BALL_PARTICLE_Y := 53          # 调用处 y - 5
const BALL_OPEN_PINK := Color8(255, 181, 247)  # RGB(31,22,30) → (255,181,247)
const BALL_OPEN_ANIM_FRAMES := 10    # sBallAnimSeq1: FRAME(4,5)+FRAME(8,5)
const BALL_FLASH_UP_END := 16        # BG 调色板隔帧更新(deltaY=2)：t=0..16 → y=0..16
const BALL_FLASH_DOWN_START := 24    # 全白保持到 t=23（原版截帧 b90..b93），t=24 起隔帧回落
const BALL_FLASH_END_T := 40         # t=38 起已回 y=0，t>=40 白闪结束
const BALL_PINK_FADE_END := 39       # Task_FadeMon_ToNormal：coeff=clamp(39-t,0,15)，t<=24 全粉，t=25..39 逐帧 -1（实测真机 60fps）
const BALL_EMERGE_FRAMES := 12       # BATTLER_AFFINE_EMERGE: 40→256 step 18 ×12 帧
const BALL_FLYOUT_FRAMES := 32       # sTrigIdx 每帧 +4，128/4=32 帧飞到 (100,75)
const BALL_PARTICLE_COUNT := 16      # PokeBallOpenParticleAnimation 每帧生成 1 个共 16 帧
const BALL_PARTICLE_MAX_AGE := 24    # Step2 可见 age 0..24（半径 0..46）；age 25 半径 48 时销毁不显示
const BALL_RELEASE_END_T := 42       # 最后粒子 t=16 生成、可见到 t=40；t>=42 演出结束
const POKEMON_PAUSE_FRAMES := 96     # 原文 {PAUSE 96}（在"This is what we call a POKéMON."之后）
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
# 原版选中光标（graphics/naming_screen/cursor.png 第 0 帧，16×16，调色板 index1 = (255,8,8) 红）：
# 2px 圆角粗框，墨迹占 x2..13 / y0..15，中段左右两侧断开 2 行（y7-8）。
# 每行是若干 [起, 止) 半开区间。闪烁由 SpriteCB_Cursor 的 sColor(0→16→0) 驱动，
# MultiplyInverted 把红 (255,8,8) 逐级混到纯白 (255,255,255)。
const KB_CURSOR_ROWS := [
    [[4, 12]],
    [[3, 13]],
    [[2, 5], [11, 14]],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [],
    [],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [[2, 4], [12, 14]],
    [[2, 5], [11, 14]],
    [[3, 13]],
    [[4, 12]],
]
# 原版键盘光标是二维的：列 0..列数-1 为字母键，列 == 列数 为「按钮列」（屏幕右侧三按钮）。
# 字母页列数 8，符号页列数 6（sPageColumnCounts）。在按钮列上 row 0..2 = 翻页(LOWER/upper/others) / BACK / OK。
# row → 按钮映射 sKeyRowToButtonRow = {0,1,1,2}；按钮 → row 映射 sButtonRowToKeyRow = {0,0,3}，
# 从 BACK 行离开按钮列时回到进入前保存的行（原版 task->tButtonId）。
const KB_BUTTON_PAGE := 0
const KB_BUTTON_BACK := 1
const KB_BUTTON_OK := 2
const KB_BUTTON_COUNT := 3
const KB_KEY_ROW_TO_BUTTON := [0, 1, 1, 2]
const KB_BUTTON_TO_KEY_ROW := [0, 0, 3]
# 符号页 6 列的字母中心 X（真机素材实测：屏幕 37.5/59.5/81.5/103.5/125.5/148.5）
const KB_COL_X_SYMBOLS := [37.5, 59.5, 81.5, 103.5, 125.5, 148.5]
# 按钮列高亮矩形（屏幕坐标，三按钮 lower / BACK / OK）
const KB_BUTTON_RECTS := [Rect2(188, 77, 32, 14), Rect2(188, 106, 32, 14), Rect2(188, 128, 32, 14)]
# 名字输入区（原版 inputCharBaseXPos=(240-7*8)/2+6=98）：每格 8px，文字顶 y=49。
# 已输入字形用原版 FONT_NORMAL（6×10，墨迹落在 cell 第 3..12 行 → 屏幕 y52..61），
# 双色：主笔画 (99,99,99) + 内置阴影 (214,214,206)，底行 y61 不碰下划线 y62。
# 下划线基线 y=62（6×2：暗 57/灰 115），当前输入格按原版 {2,3,2,1} 下沉。
# ▶ 箭头：原版精灵基准 x=93 + x[]={0,-4,-2,-1} → 墨迹左沿 x=90/86/88/89（真机帧实测）；
# 背景烘焙帧箭头的墨迹左沿在 x=89（对应 -1 相位），所以绘制位移 = 90 + phase - 89。
const NAME_BASE_X := 98.0
const NAME_TEXT_Y := 49.0
const NAME_UNDER_Y := 62.0
const NAME_UNDER_OFFSETS := [2, 3, 2, 1]
const NAME_TEXT_COLOR := Color8(99, 99, 99)
const NAME_TEXT_SHADOW := Color8(214, 214, 206)
const NAME_ARROW_SRC := Rect2(88, 51, 8, 9)   # 背景烘焙帧箭头切片（墨迹左沿在 x=89）
const NAME_ARROW_BAKED_X := 89.0
const NAME_ARROW_BASE_X := 90.0
const NAME_ARROW_PHASE := [0.0, -4.0, -2.0, -1.0]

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
var _pokemon_triggered: bool = false   # 本页文字打印完、{PAUSE 96} 已触发球任务
var _pokemon_pause: int = 0            # {PAUSE 96} 剩余帧（期间不翻页、不显示箭头）
var _pokemon_page_hold: int = 0        # PAUSE 结束后本页等待自动翻页的剩余帧（按键可立即翻页）
var _pokeball_frame: int = -1          # 触发后经过帧（-1=未触发；全局持续递增以驱动落地后待机动画）
var _dlg_arrow_t: int = 0              # 对话页尾箭头显示后经过帧（驱动 8 帧一档的弹跳相位）
var _bg_flash_k: int = 0               # BG 调色板向白混合系数 0..16（BLDY 风格）
var _lotad_release_done: bool = false  # 释放演出结束（由静态莲叶童子接管）
var _lotad_pink_tex: Texture2D = null  # coeff=16 全粉白混合贴图（兼容旧接口）
var _lotad_blend_tex_cache: Dictionary = {}  # coeff 0..16 → 按 GBA BlendPalette(5bit) 预生成的 bs_lotad 混合贴图
var _lotad_blend_bytes: Dictionary = {}      # coeff 0..16 → 混合后 bs_lotad RGBA 字节（待机仿射逐像素采样用）
var _lotad_f1_bytes: PackedByteArray = PackedByteArray()  # bs_lotad_2（anim_front）RGBA 字节
var _lotad_idle_tex_cache: Dictionary = {}   # "f_k_coeff" → 按 GBA 仿射采样预渲染的待机帧贴图
var _lotad_fly_tex_cache: Dictionary = {}    # "t" → 飞行/出场阶段按 GBA 仿射矩阵采样预渲染的贴图
var _flash_tex_cache: Dictionary = {}        # "name_y" → 5bit 向白混合后的 BG 贴图
var _menu_frame_dim_tex: Texture2D = null  # window/1.png 的 BLDY=7 压暗版
var _menu_info_cache: Dictionary = {}
var _crisp_glyph_cache: Dictionary = {}
var _crisp_src_img: Image = null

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
var _kb_col: int = 0          # 0..列数-1 = 字母键；== 列数 = 按钮列
var _kb_row: int = 0          # 字母区 0..3 行；按钮列 0..2（翻页/BACK/OK）
var _kb_saved_row: int = 0    # 进入按钮列前保存的字母行（原版 tButtonId）
var _name_chars: Array = []
var _name_input_done: bool = false
var _und_pos: int = -1        # 下划线拨动动画：上次“当前输入格”
var _und_idx: int = 0
var _und_delay: int = 0
# 原版光标闪烁状态机（SpriteCB_Cursor）：sColor 0→16→0，每 2 帧步进 2
var _kb_cur_key: int = -9999
var _kb_cur_t: int = 0
var _kb_cur_incr: int = 2
var _kb_cur_delay: int = 2
# 原版按钮高亮闪烁状态机（StartButtonFlash / Task_UpdateButtonFlash）：调色板 index14 混白
var _btn_flash_id: int = -1
var _btn_flash_t: int = 0
var _btn_flash_incr: int = 2
var _btn_flash_delay: int = 0
var _btn_flash_delta: int = 0
var _btn_flash_keep: bool = false
var _btn_flash_allow: bool = false
var _kb_btn_px: Dictionary = {}   # 每页每按钮 index14 像素缓存（"页_按钮" → [Vector2i 屏幕坐标]）

# 原版 GBA 像素字体
var _font_tex: Texture2D = null
var _font_widths: Array = []
var _ns_glyph_tex: Dictionary = {}   # 命名区双色字形贴图缓存（char code → ImageTexture）
var _ns_glyph_img: Image = null       # 字体图集像素（懒加载，用于拆出双色掩码）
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
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_lotad_2", "bs_pokeball",
              "bs_ball_particles", "bs_menu_frame",
              "gba_font", "ui_border", "ns_background", "ns_background_female", "ui_cursor", "ui_ok", "ui_back", "ui_underscore",
              "ns_kb_page0", "ns_kb_page1", "ns_kb_page2",
              "ns_kb_edge0", "ns_kb_edge1", "ns_kb_edge2"]:
        _textures[n] = _load_tex(n)
    _font_tex = _textures.get("gba_font")
    _build_menu_frame_dim()
    _build_lotad_pink_tex()

func get_asset_paths() -> Array[String]:
    var out: Array[String] = []
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_lotad_2", "bs_pokeball",
              "bs_ball_particles", "bs_menu_frame",
              "gba_font", "ui_border", "ns_background", "ns_background_female", "ui_cursor", "ui_ok", "ui_back", "ui_underscore",
              "ns_kb_page0", "ns_kb_page1", "ns_kb_page2",
              "ns_kb_edge0", "ns_kb_edge1", "ns_kb_edge2"]:
        out.append(ASSET_DIR + n + ".png")
    out.append(META_PATH)
    out.append(FONT_WIDTHS_PATH)
    out.append(CHARMAP_PATH)
    return out

func assets_loaded_ok() -> bool:
    for n in ["bs_sky", "bs_platform", "bs_birch", "bs_brendan", "bs_may", "bs_lotad", "bs_lotad_2", "bs_pokeball",
              "bs_ball_particles", "bs_menu_frame",
              "gba_font", "ui_border", "ns_background"]:
        if _textures.get(n) == null:
            return false
    return _font_widths.size() > 0 and _charmap.size() > 0

## 原版 BLDY=7 压暗：out = c - (c+1)*7/16（8bit 近似，已与真机帧采样核对）。
func _dim8(v: int) -> int:
    return maxi(0, v - ((v + 1) * MENU_BLDY) / 16)

func _menu_dim_color(c: Color) -> Color:
    return Color8(_dim8(c.r8), _dim8(c.g8), _dim8(c.b8), c.a8)

## 预生成主菜单窗框（window/1.png 24×24）的压暗版贴图，未选中的窗口用它绘制。
func _build_menu_frame_dim() -> void:
    _menu_frame_dim_tex = null
    var tex: Texture2D = _textures.get("bs_menu_frame")
    if tex == null:
        return
    var img := tex.get_image()
    if img == null:
        return
    if img.is_compressed():
        img.decompress()
    img.convert(Image.FORMAT_RGBA8)
    for y in range(img.get_height()):
        for x in range(img.get_width()):
            var c := img.get_pixel(x, y)
            img.set_pixel(x, y, Color8(_dim8(c.r8), _dim8(c.g8), _dim8(c.b8), c.a8))
    _menu_frame_dim_tex = ImageTexture.create_from_image(img)

## 预生成莲叶童子的纯粉白剪影贴图（保留 bs_lotad 的 alpha，颜色全部替换为
## gBallOpenFadeColors[POKE]=(31,22,30) 的 8bit 展开值），用 alpha 叠加模拟 BlendPalette。
## GBA BlendPalette(OBJ, 16, coeff, gBallOpenFadeColors[POKE]):
##   r' = r + ((31 - r) * coeff >> 4)（5bit 整数运算，负数算术右移即 floor），再 5bit→8bit。
func _gba_blend5(c: int, target: int, coeff: int) -> int:
    return clampi(c + int(floor(float((target - c) * coeff) / 16.0)), 0, 31)

func _gba_expand5(q: int) -> int:
    return (q << 3) | (q >> 2)

func _build_lotad_pink_tex() -> void:
    _lotad_pink_tex = null
    _lotad_blend_tex_cache.clear()
    _lotad_blend_bytes.clear()
    _lotad_idle_tex_cache.clear()
    _lotad_fly_tex_cache.clear()
    var tex: Texture2D = _textures.get("bs_lotad")
    if tex == null:
        return
    var img := tex.get_image()
    if img == null:
        return
    if img.is_compressed():
        img.decompress()
    img.convert(Image.FORMAT_RGBA8)
    var w := img.get_width()
    var h := img.get_height()
    var src := img.get_data()
    var target_r := 31   # BALL_OPEN_PINK = RGB(31,22,30)
    var target_g := 22
    var target_b := 30
    for coeff in range(17):
        var out := PackedByteArray()
        out.resize(src.size())
        for i in range(0, src.size(), 4):
            var a := src[i + 3]
            if a == 0:
                continue
            var r5 := clampi(int(float(src[i]) * 31.0 / 255.0 + 0.5), 0, 31)
            var g5 := clampi(int(float(src[i + 1]) * 31.0 / 255.0 + 0.5), 0, 31)
            var b5 := clampi(int(float(src[i + 2]) * 31.0 / 255.0 + 0.5), 0, 31)
            out[i] = _gba_expand5(_gba_blend5(r5, target_r, coeff))
            out[i + 1] = _gba_expand5(_gba_blend5(g5, target_g, coeff))
            out[i + 2] = _gba_expand5(_gba_blend5(b5, target_b, coeff))
            out[i + 3] = a
        var bimg := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)
        var btex := ImageTexture.create_from_image(bimg)
        _lotad_blend_tex_cache[coeff] = btex
        _lotad_blend_bytes[coeff] = out
        if coeff == 16:
            _lotad_pink_tex = btex
    var tex_f1: Texture2D = _textures.get("bs_lotad_2")
    if tex_f1 != null:
        var img_f1 := tex_f1.get_image()
        if img_f1 != null:
            if img_f1.is_compressed():
                img_f1.decompress()
            img_f1.convert(Image.FORMAT_RGBA8)
            _lotad_f1_bytes = img_f1.get_data()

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
    if _pokemon_triggered and _pokeball_frame >= 0:
        _pokeball_frame += 1
    match _stage:
        ST_MENU:
            _tick_main_menu()
        ST_INTRO:
            _tick_intro()
        ST_WELCOME:
            if _advance_typing():
                _pokemon_triggered = false
                _pokemon_pause = 0
                _pokeball_frame = -1
                _lotad_alpha = 0.0
                _goto(ST_POKEMON, _txt("this_is_pokemon"))
        ST_POKEMON:
            _tick_pokemon_stage()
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
            _tick_naming()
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
    _tick_dialogue_arrow()

## 原版 {PAUSE 96} + CreatePokeballSpriteToReleaseMon：
## 本页文字打印完（This is what we call a “POKéMON.”）的同一帧触发球任务，
## 先等 32 帧（球闭合悬在 (112,58)），再开球 + 粒子 + 白闪，莲叶童子以
## BATTLER_AFFINE_EMERGE 弹出并沿弧线飞到 (100,75)；PAUSE 96 结束后才翻到主演讲页。
func _tick_pokemon_stage() -> void:
    if not _pokemon_triggered:
        _lotad_alpha = 0.0
        var done := _advance_typing()
        if done:
            _pokemon_triggered = true
            _pokeball_frame = 0
            _pokemon_pause = POKEMON_PAUSE_FRAMES
            _pokemon_page_hold = 0
            _lotad_release_done = false
        return
    if _pokemon_pause > 0:
        _pokemon_pause -= 1
        if _pokemon_pause == 0:
            # PAUSE 96 结束：本页完成，显示句末弹跳箭头等待按键（自动模式下停留 PAGE_HOLD_FRAMES）。
            _pokemon_page_hold = PAGE_HOLD_FRAMES
    var t := _pokeball_frame - BALL_DELAY_FRAMES
    if t >= 0:
        _lotad_alpha = 1.0
    if _pokemon_pause <= 0 and _pokeball_frame >= 99:
        if _pokemon_page_hold > 0:
            _pokemon_page_hold -= 1
        if _pokemon_page_hold <= 0:
            _finish_pokemon_page()

func _finish_pokemon_page() -> void:
    if _stage != ST_POKEMON:
        return
    _pokemon_page_hold = 0
    _lotad_release_done = true
    _lotad_alpha = 1.0
    _goto(ST_MAIN_SPEECH, _txt("main_speech"))

func _tick_dialogue_arrow() -> void:
    var show := false
    if _dialog_visible and not _pages.is_empty():
        var pg: Dictionary = _pages[clampi(_page_index, 0, _pages.size() - 1)]
        var flat := _page_flat(pg)
        show = _page_typed >= flat.length()
        if _stage == ST_POKEMON and _pokemon_triggered:
            show = _pokemon_pause <= 0 and _pokeball_frame >= 99
    if show:
        _dlg_arrow_t += 1
    else:
        _dlg_arrow_t = 0

## GBA BLDY 风格 5bit 混合：y=0..16 向纯白混合，返回 8bit 展开后的 alpha。
## y=2→(3<<3)|0=24、y=4→57、y=16→255，与真机帧采样逐值一致。
func _gba_white_alpha_from_y(y: int) -> float:
    var v5 := (31 * clampi(y, 0, 16)) / 16
    var c8 := (v5 << 3) | (v5 >> 2)
    return float(c8) / 255.0

## 原版 BlendPalette 白闪（gPaletteFade.blendColor=RGB_WHITE）：逐通道 5bit
## out5 = c5 + ((31 - c5) * y >> 4)，再展开成 8bit。用于 BG 调色板元素（天空/平台/对话框/文字/箭头）。
func _white_blend8(c: Color, y: int) -> Color:
    if y <= 0:
        return c
    var r5 := _gba_blend5(c.r8 >> 3, 31, y)
    var g5 := _gba_blend5(c.g8 >> 3, 31, y)
    var b5 := _gba_blend5(c.b8 >> 3, 31, y)
    return Color8(_gba_expand5(r5), _gba_expand5(g5), _gba_expand5(b5), c.a8)

## 生成/缓存 5bit 向白混合后的 BG 贴图（bs_sky / bs_platform / ui_border 等）。
func _flash_tex(name: String, y: int) -> Texture2D:
    if y <= 0:
        return _textures.get(name)
    var key := "%s_%d" % [name, y]
    if _flash_tex_cache.has(key):
        return _flash_tex_cache[key] as Texture2D
    var tex: Texture2D = _textures.get(name)
    if tex == null:
        return null
    var img := tex.get_image()
    if img == null:
        return tex
    if img.is_compressed():
        img.decompress()
    img.convert(Image.FORMAT_RGBA8)
    var data := img.get_data()
    for i in range(0, data.size(), 4):
        if data[i + 3] == 0:
            continue
        data[i] = _gba_expand5(_gba_blend5(data[i] >> 3, 31, y))
        data[i + 1] = _gba_expand5(_gba_blend5(data[i + 1] >> 3, 31, y))
        data[i + 2] = _gba_expand5(_gba_blend5(data[i + 2] >> 3, 31, y))
    var bimg := Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)
    var btex := ImageTexture.create_from_image(bimg)
    _flash_tex_cache[key] = btex
    return btex

## BeginNormalPaletteFade(selectedPalettes=PALETTES_BG, 0, 0, 16, RGB_WHITE) 的 y 值：
## BG/OBJ 调色板隔帧交替更新（deltaY=2）→ 白闪上升约 16 帧、保持 8 帧、回落 16 帧。
func _release_flash_y(t: int) -> int:
    if t < 0:
        return 0
    if t < BALL_FLASH_UP_END:
        return mini(16, 2 * (t / 2))
    if t < BALL_FLASH_DOWN_START:
        return 16
    var d := (t - BALL_FLASH_DOWN_START) / 2 + 1
    return maxi(0, 16 - 2 * d)

## 白闪强度 0..1（BG 调色板向 RGB_WHITE 混合）。
func _release_flash_alpha(t: int) -> float:
    return _gba_white_alpha_from_y(_release_flash_y(t))

## 莲叶童子调色板混向 gBallOpenFadeColors[POKE] 的比例：开球瞬间全粉白（BlendPalette 16），
## 全白结束后由 Task_FadeMon_ToNormal 每帧 -1 恢复本色（t=23..38 共 16 帧）。
func _release_pink_mix(t: int) -> float:
    if t < 0:
        return 0.0
    return clampf(float(BALL_PINK_FADE_END - t) / 16.0, 0.0, 1.0)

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


## 读取存档文档（JSON 存档或原版 .sav；JSON 主不存在时回落到同名 .sav）。失败返回 {}。
func _read_save_doc(path: String) -> Dictionary:
    if path == "":
        return {}
    if path.to_lower().ends_with(".sav"):
        var sr = GameSystemsScript.read_sav_file(path)
        if bool(sr.get("ok", false)) and sr.get("data") is Dictionary:
            return sr["data"] as Dictionary
        return {}
    var jr = GameSystemsScript.read_save(path)
    if bool(jr.get("ok", false)) and jr.get("data") is Dictionary:
        return jr["data"] as Dictionary
    var sp: String = GameSystemsScript.sav_path_for(path)
    if FileAccess.file_exists(sp):
        var sr2 = GameSystemsScript.read_sav_file(sp)
        if bool(sr2.get("ok", false)) and sr2.get("data") is Dictionary:
            return sr2["data"] as Dictionary
    return {}

## 读取存档里的主角性别（只关心 FEMALE，其余/失败均按 MALE）。
func _read_save_player_gender(path: String) -> String:
    var doc := _read_save_doc(path)
    if doc.is_empty():
        return ""
    var g = doc.get("player_gender", "")
    if (g == null or str(g) == "") and doc.get("SaveBlock2") is Dictionary:
        g = (doc["SaveBlock2"] as Dictionary).get("player_gender", "")
    var gs := str(g).to_upper()
    if gs == "FEMALE" or gs == "1":
        return "FEMALE"
    return ""

func _continue_save_path() -> String:
    var path := save_path_override
    if path != "":
        return path
    var saves: Array = GameSystemsScript.list_saves()
    if saves.is_empty():
        return ""
    for sv in saves:
        if sv is Dictionary and int((sv as Dictionary).get("slot", 0)) == 1:
            return str((sv as Dictionary).get("path", ""))
    return str((saves[0] as Dictionary).get("path", ""))

func _continue_save_gender() -> String:
    if not _has_continue_save():
        return ""
    return _read_save_player_gender(_continue_save_path())

func _refresh_main_menu_bg_gender() -> void:
    _menu_bg_gender = "FEMALE" if _continue_save_gender() == "FEMALE" else "MALE"
    _menu_info_cache = _read_main_menu_save_info()

## 主菜单里的"性别色"（原版 BG_PLTT 15 + 1：男 RGB(4,16,31) 蓝 / 女 RGB(31,3,21) 粉），
## 用于存档信息行文字（PLAYER/TIME/POKéDEX/BADGES 的数值）；无存档默认男。
func get_main_menu_bg_color() -> Color:
    return C_MAIN_MENU_BG_FEMALE if _menu_bg_gender == "FEMALE" else C_MAIN_MENU_BG_MALE

## 主菜单背景（backdrop = main_menu_bg.pal[0] = RGB(139,148,255)，男女相同）。
func get_main_menu_backdrop_color() -> Color:
    return C_MENU_BACKDROP

## 读取主菜单 CONTINUE 窗口里显示的存档摘要（原版 MainMenu_FormatSavegame*）：
##   玩家名 / 游戏时间 H:MM / 图鉴（已开启 FLAG_SYS_POKEDEX_GET 时显示已捕获数）/ 徽章数（0..8）。
func _read_main_menu_save_info() -> Dictionary:
    var info := {"name": "", "hours": 0, "minutes": 0, "dex": -1, "badges": 0}
    if not _has_continue_save():
        return info
    var doc := _read_save_doc(_continue_save_path())
    if doc.is_empty():
        return info
    var sb2: Dictionary = {}
    if doc.get("SaveBlock2") is Dictionary:
        sb2 = doc["SaveBlock2"] as Dictionary
    var nm = doc.get("player_name", "")
    if (nm == null or str(nm) == "") and sb2.has("player_name"):
        nm = sb2.get("player_name", "")
    info["name"] = str(nm)
    var pt = sb2.get("play_time", null)
    if pt is Dictionary:
        info["hours"] = int((pt as Dictionary).get("hours", 0))
        info["minutes"] = int((pt as Dictionary).get("minutes", 0))
    elif doc.get("play_time") is String:
        var parts := str(doc.get("play_time", "0:00")).split(":")
        if parts.size() >= 2:
            info["hours"] = int(parts[0])
            info["minutes"] = int(parts[1])
    var flags: Dictionary = {}
    if doc.get("flags") is Dictionary:
        flags = doc["flags"] as Dictionary
    elif sb2.get("flags") is Dictionary:
        flags = sb2["flags"] as Dictionary
    if bool(flags.get("FLAG_SYS_POKEDEX_GET", false)):
        var owned := 0
        if sb2.get("pokedex") is Dictionary:
            var dex: Dictionary = sb2["pokedex"] as Dictionary
            if dex.get("owned") is Dictionary:
                owned = (dex["owned"] as Dictionary).size()
            elif dex.get("owned") is Array:
                owned = (dex["owned"] as Array).size()
        info["dex"] = owned
    var badges := 0
    for bi in range(1, 9):
        if bool(flags.get("FLAG_BADGE%02d_GET" % bi, false)):
            badges += 1
    info["badges"] = badges
    return info

func get_main_menu_info() -> Dictionary:
    return _menu_info_cache.duplicate(true)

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
        "backdrop_color": C_MENU_BACKDROP, "info": _menu_info_cache.duplicate(true),
    }

func _tick_main_menu() -> void:
    # 仅等待淡入完成与按键；选中高亮由 _draw_main_menu 按 _menu_cursor 直接绘制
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

## 原版主菜单窗口布局（sWindowTemplates_MainMenu，tile 单位）：
##   有存档：CONTINUE(top=1,h=6) / NEW GAME(top=9,h=2) / OPTION(top=13,h=2)
##   无存档：NEW GAME(top=1,h=2) / OPTION(top=5,h=2)
##   tilemapLeft=2（x=16），width=26（208px）；边框 1 tile（8px）画在窗口外侧。
func _menu_windows() -> Array:
    if _menu_has_save:
        return [
            {"label": "CONTINUE", "top": 1, "h": 6, "selectable": true, "item": 0},
            {"label": "NEW GAME", "top": 9, "h": 2, "selectable": true, "item": 1},
            {"label": "OPTION", "top": 13, "h": 2, "selectable": false, "item": -1},
        ]
    return [
        {"label": "NEW GAME", "top": 1, "h": 2, "selectable": true, "item": 0},
        {"label": "OPTION", "top": 5, "h": 2, "selectable": false, "item": -1},
    ]

## 主菜单单窗口绘制：原版窗口内像素缓冲先 PIXEL_FILL(0xA)（白底），再画 8px 窗框
## （window/1.png 九宫格：四角原样、四边 8px 重复平铺），再在窗口内画文字。
## dim=true 用于未选中窗口（BLDY=7 压暗）；选中窗口在 WIN0 内保持原色。
func _draw_menu_window(win: Dictionary, dim: bool) -> void:
    var top: int = int(win.get("top", 1))
    var h: int = int(win.get("h", 2))
    var label := str(win.get("label", ""))
    var ix := MENU_LEFT_TILE * 8                  # 16
    var iy := top * 8                             # 窗口内部顶
    var iw := MENU_WIDTH_TILE * 8                 # 208
    var ih := h * 8
    var ox := ix - 8                              # 外框左上 (8, top*8-8)
    var oy := iy - 8
    # 1) 内部白底（未选中被压暗成灰）
    var fill := C_MENU_FILL
    if dim:
        fill = _menu_dim_color(fill)
    draw_rect(Rect2(ix, iy, iw, ih), fill)
    # 2) 九宫格窗框（24×24 素材的 3×3 个 8×8 切片）
    var ftex: Texture2D = _menu_frame_dim_tex if dim else _textures.get("bs_menu_frame")
    if ftex != null:
        var sx := ox
        while sx < ox + iw + 16:
            var seg := mini(8, ox + iw + 16 - sx)
            var is_left := sx == ox
            var is_right := sx >= ox + iw + 8
            var src_x := 0
            if not is_left and not is_right:
                src_x = 8
            elif is_right:
                src_x = 16
            # 顶边 / 底边
            draw_texture_rect_region(ftex, Rect2(sx, oy, seg, 8), Rect2(src_x, 0, seg, 8))
            draw_texture_rect_region(ftex, Rect2(sx, oy + ih + 8, seg, 8), Rect2(src_x, 16, seg, 8))
            sx += seg
        # 左右边（中间段 8px 平铺）
        var sy := iy
        while sy < iy + ih:
            var seg_h := mini(8, iy + ih - sy)
            draw_texture_rect_region(ftex, Rect2(ox, sy, 8, seg_h), Rect2(0, 8, 8, seg_h))
            draw_texture_rect_region(ftex, Rect2(ox + iw + 8, sy, 8, seg_h), Rect2(16, 8, 8, seg_h))
            sy += seg_h
    # 3) 文字（原版 AddTextPrinterParameterized3 的 x/y 相对窗口左上 (16, top*8)）
    var head_fg := _menu_dim_color(C_MENU_HEAD_FG) if dim else C_MENU_HEAD_FG
    var head_sh := _menu_dim_color(C_MENU_HEAD_SHADOW) if dim else C_MENU_HEAD_SHADOW
    _gba_draw_text_crisp(Vector2(ix, iy + 1), label, head_fg, head_sh)
    if label == "CONTINUE" and _menu_has_save:
        var info := _menu_info_cache
        var info_col := get_main_menu_bg_color()
        if dim:
            info_col = _menu_dim_color(info_col)
        var info_sh := head_sh
        # 第一行 y=17：PLAYER 左对齐；玩家名右对齐到窗口内 x=100；TIME 左对齐 x=0x6C；时间右对齐 x=0xD0
        var pname := str(info.get("name", ""))
        _gba_draw_text_crisp(Vector2(ix, iy + 17), MENU_TEXT_PLAYER, info_col, info_sh)
        _gba_draw_text_crisp(Vector2(ix + 100 - _text_px_width(pname), iy + 17), pname, info_col, info_sh)
        _gba_draw_text_crisp(Vector2(ix + 108, iy + 17), MENU_TEXT_TIME, info_col, info_sh)
        var tstr := "%d:%02d" % [int(info.get("hours", 0)), int(info.get("minutes", 0))]
        _gba_draw_text_crisp(Vector2(ix + 208 - _text_px_width(tstr), iy + 17), tstr, info_col, info_sh)
        # 第二行 y=33：POKéDEX（仅在已获得图鉴时）+ 已捕获数 3 位；BADGES 左对齐 + 徽章数右对齐
        var dex_n := int(info.get("dex", -1))
        if dex_n >= 0:
            _gba_draw_text_crisp(Vector2(ix, iy + 33), MENU_TEXT_POKEDEX, info_col, info_sh)
            var dstr := str(dex_n)
            _gba_draw_text_crisp(Vector2(ix + 100 - _text_px_width(dstr), iy + 33), dstr, info_col, info_sh)
        _gba_draw_text_crisp(Vector2(ix + 108, iy + 33), MENU_TEXT_BADGES, info_col, info_sh)
        var bstr := str(int(info.get("badges", 0)))
        _gba_draw_text_crisp(Vector2(ix + 208 - _text_px_width(bstr), iy + 33), bstr, info_col, info_sh)

func _draw_main_menu() -> void:
    # 原版 main_menu.c InitMainMenu / Task_DisplayMainMenu / DrawMainMenuWindowBorder：
    #   - backdrop 固定 main_menu_bg.pal[0] = RGB(139,148,255)；
    #   - 所有窗口/文字在 BG0 原色绘制后，除 WIN0（选中窗口区域）外整体 BLDY=7 压暗；
    #   - 选中窗口左侧/顶部外沿 1px 仍在 WIN0 之外（WIN_RANGE 从 +1 起）保持压暗。
    draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), C_MENU_BACKDROP)
    var wins := _menu_windows()
    for i in range(wins.size()):
        var win: Dictionary = wins[i]
        var selected := bool(win.get("selectable", false)) and int(win.get("item", -1)) == _menu_cursor
        _draw_menu_window(win, not selected)
    if _fade_alpha > 0.001:
        # 原版 InitMainMenu: BeginNormalPaletteFade(PALETTES_ALL, 0, 16, 0, RGB_WHITEALPHA) → 白幕淡入
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(1, 1, 1, _fade_alpha))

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
    if _stage == ST_POKEMON and _pokemon_triggered:
        if _pokemon_pause > 0:
            return true
        _finish_pokemon_page()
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
    _kb_saved_row = 0
    _name_chars.clear()
    _name_input_done = false
    _und_pos = -1
    _und_idx = 0
    _und_delay = 0
    _kb_cur_key = -9999
    _kb_cur_t = 0
    _kb_cur_incr = 2
    _kb_cur_delay = 2
    _btn_flash_id = -1
    _btn_flash_allow = false
    _btn_flash_t = 0

func _tick_naming() -> void:
    _kb_cursor_tick()
    _kb_button_flash_tick()
    # 原版 SpriteCB_Underscore：当前输入格的下划线每帧 delay+1，>8 换下一相位 {2,3,2,1}；
    # 输入位置变化时立即复位（回到相位 0）。
    var pos := _name_input_pos()
    if pos != _und_pos:
        _und_pos = pos
        _und_idx = 0
        _und_delay = 0
        return
    _und_delay += 1
    if _und_delay > 8:
        _und_idx = (_und_idx + 1) % NAME_UNDER_OFFSETS.size()
        _und_delay = 0

func _name_input_pos() -> int:
    # 原版 GetTextEntryPosition：第一个空槽；满 7 字时返回 maxChars-1
    if _name_chars.size() >= NAME_MAX_LEN:
        return NAME_MAX_LEN - 1
    return _name_chars.size()

func _name_arrow_phase() -> float:
    var idx := int(_stage_frame / 8) % NAME_ARROW_PHASE.size()
    return float(NAME_ARROW_PHASE[idx])

func _name_arrow_x() -> float:
    return NAME_ARROW_BASE_X + _name_arrow_phase()

func _name_arrow_shift() -> float:
    # 应用到背景切片（墨迹左沿 89）上的位移，使最终墨迹左沿 = BASE_X + phase
    return _name_arrow_x() - NAME_ARROW_BAKED_X

func _kb_col_count() -> int:
    return 6 if _kb_page == 2 else KB_COLS

func _kb_on_buttons() -> bool:
    return _kb_col >= _kb_col_count()

func _kb_button_index() -> int:
    return clampi(_kb_row, 0, KB_BUTTON_COUNT - 1) if _kb_on_buttons() else -1

func _kb_col_x(cc: int) -> float:
    if _kb_page == 2:
        if cc >= 0 and cc < KB_COL_X_SYMBOLS.size():
            return float(KB_COL_X_SYMBOLS[cc])
        return float(KB_COL_X[clampi(cc, 0, KB_COL_X.size() - 1)])
    return float(KB_COL_X[clampi(cc, 0, KB_COL_X.size() - 1)])

func _kb_key_at(row: int, col: int) -> String:
    if _kb_page < 0 or _kb_page >= KB_KEYS.size():
        return " "
    if row < 0 or row >= KB_ROWS:
        return " "
    var s: String = KB_KEYS[_kb_page][row]
    if col < 0 or col >= _kb_col_count() or col >= s.length():
        return " "
    return s[col]

func kb_current_char() -> String:
    if _kb_on_buttons():
        return ""
    return _kb_key_at(_kb_row, _kb_col)

func get_kb_page() -> int:
    return _kb_page

func get_kb_cursor_rows() -> Array:
    return KB_CURSOR_ROWS

func get_kb_keys_page() -> Array:
    return KB_KEYS

func get_kb_state() -> Dictionary:
    return {
        "page": _kb_page, "col": _kb_col, "row": _kb_row,
        "col_count": _kb_col_count(), "on_buttons": _kb_on_buttons(),
        "button": _kb_button_index(), "char": kb_current_char(),
        "name_pos": _name_input_pos(), "underscore_idx": _und_idx,
        "underscore_offset": int(NAME_UNDER_OFFSETS[_und_idx]),
        "arrow_dx": _name_arrow_shift(), "arrow_phase": _name_arrow_phase(),
        "arrow_x": _name_arrow_x(),
        "cursor_t": _kb_cur_t, "cursor_color": _kb_cursor_color(),
        "button_flash_t": _btn_flash_t, "button_flash_id": _btn_flash_id,
    }

# 光标闪烁（原版 SpriteCB_Cursor）：位置变化 / 光标隐藏在按钮列时 sColor 归 0（红），
# 之后每 2 帧 +2，0→16 再 16→0 往返；颜色 = (255,8,8) 按 sColor 用 MultiplyInverted 混向纯白。
func _kb_cursor_key() -> int:
    if _kb_on_buttons():
        return -1
    return _kb_row * 16 + _kb_col

func _kb_cursor_color() -> Color:
    var t := clampi(_kb_cur_t, 0, 16)
    var g5: int = 1 + ((30 * t) >> 4)
    var v: int = (g5 << 3) | (g5 >> 2)
    return Color8(255, v, v)

func _kb_cursor_tick() -> void:
    var key := _kb_cursor_key()
    if key != _kb_cur_key:
        _kb_cur_key = key
        _kb_cur_t = 0
        _kb_cur_incr = 2
        _kb_cur_delay = 2
    if key < 0:
        _kb_cur_t = 0
        _kb_cur_incr = 2
        _kb_cur_delay = 2
        return
    _kb_cur_delay -= 1
    if _kb_cur_delay <= 0:
        _kb_cur_t += _kb_cur_incr
        if _kb_cur_t >= 16:
            _kb_cur_t = 16
            _kb_cur_incr = -_kb_cur_incr
        elif _kb_cur_t <= 0:
            _kb_cur_t = 0
            _kb_cur_incr = -_kb_cur_incr
        _kb_cur_delay = 2

# 按钮高亮闪烁（原版 Task_UpdateButtonFlash）：按钮图调色板 index14 = (57,57,57)，
# 进入/切换按钮列按钮时从 tColor=4,+2,delta=4 起步，混向纯白；到 16/delta22 后以 -4 回落，
# 落到 0 再按 keepFlashing 循环。
func _kb_button_flash_color() -> Color:
    var t := clampi(_btn_flash_t, 0, 16)
    var v5: int = 7 + ((24 * t) >> 4)
    var v: int = (v5 << 3) | (v5 >> 2)
    return Color8(v, v, v)

func _kb_button_flash_tick() -> void:
    var want := _kb_button_index()
    if want != _btn_flash_id:
        if want < 0:
            _btn_flash_id = -1
            _btn_flash_allow = false
        else:
            _btn_flash_id = want
            _btn_flash_t = 4
            _btn_flash_incr = 2
            _btn_flash_delay = 0
            _btn_flash_delta = 4
            _btn_flash_keep = true
            _btn_flash_allow = true
    if _btn_flash_id < 0 or not _btn_flash_allow:
        return
    if _btn_flash_delay > 0:
        _btn_flash_delay -= 1
        if _btn_flash_delay > 0:
            return
    _btn_flash_delay = 2
    if _btn_flash_incr >= 0:
        if _btn_flash_t < 14:
            _btn_flash_t += _btn_flash_incr
            _btn_flash_delta += _btn_flash_incr
        else:
            _btn_flash_t = 16
            _btn_flash_delta += 1
    else:
        _btn_flash_t += _btn_flash_incr
        _btn_flash_delta += _btn_flash_incr
    if _btn_flash_t == 16 and _btn_flash_delta == 22:
        _btn_flash_incr = -4
    elif _btn_flash_t == 0:
        _btn_flash_allow = _btn_flash_keep
        _btn_flash_incr = 2
        _btn_flash_delta = 0

func _kb_button_pixels(kb_page: int, button: int) -> Array:
    # 从当页键盘素材的按钮矩形中找出原版 index14 像素（深灰 57）——每个按钮恰 78 px
    # （与 back_button.png / ok_button.png 的 index14 描边数量一致）。
    var key := "%d_%d" % [kb_page, button]
    if _kb_btn_px.has(key):
        return _kb_btn_px[key]
    var res: Array = []
    var r: Rect2 = KB_BUTTON_RECTS[button]
    var path := ProjectSettings.globalize_path("res://assets/gba/intro/birch_speech/ns_kb_page%d.png" % kb_page)
    if FileAccess.file_exists(path):
        var img := Image.load_from_file(path)
        if img != null:
            var ax := int(r.position.x) - 20
            var ay := int(r.position.y) - 76
            for y in range(int(r.size.y)):
                for x in range(int(r.size.x)):
                    var c := img.get_pixel(ax + x, ay + y)
                    if c.r8 == 57 and c.g8 == 57 and c.b8 == 57:
                        res.append(Vector2i(int(r.position.x) + x, int(r.position.y) + y))
    _kb_btn_px[key] = res
    return res

func kb_move(dc: int) -> void:
    # 左右移动列（原版 HandleDpadMovement）：越界时在「字母列 ↔ 按钮列」间环绕；
    # 移到按钮列按当前行映射到对应按钮，离开按钮列时回到之前保存的字母行 / 按映射返回。
    if dc == 0:
        return
    var cc := _kb_col_count()
    var prev_col := _kb_col
    var col := _kb_col + dc
    if col < 0:
        col = cc
    if col > cc:
        col = 0
    var row := _kb_row
    if col == cc and prev_col != cc:
        _kb_saved_row = clampi(row, 0, KB_ROWS - 1)
        row = int(KB_KEY_ROW_TO_BUTTON[clampi(row, 0, KB_ROWS - 1)])
    elif prev_col == cc and col != cc:
        if row == KB_BUTTON_BACK:
            row = _kb_saved_row
        else:
            row = int(KB_BUTTON_TO_KEY_ROW[clampi(row, 0, KB_BUTTON_COUNT - 1)])
    if col == cc:
        row = clampi(row, 0, KB_BUTTON_COUNT - 1)
        if row == KB_BUTTON_PAGE:
            _kb_saved_row = KB_BUTTON_BACK
        elif row == KB_BUTTON_OK:
            _kb_saved_row = KB_BUTTON_OK
    else:
        row = clampi(row, 0, KB_ROWS - 1)
    _kb_col = col
    _kb_row = row

func kb_move_row(dr: int) -> void:
    # 上下移动：字母区 4 行循环；按钮列 3 个按钮循环（原版按钮列 y 环绕）。
    if dr == 0:
        return
    if _kb_on_buttons():
        _kb_row = wrapi(_kb_row + dr, 0, KB_BUTTON_COUNT)
        if _kb_row == KB_BUTTON_PAGE:
            _kb_saved_row = KB_BUTTON_BACK
        elif _kb_row == KB_BUTTON_OK:
            _kb_saved_row = KB_BUTTON_OK
    else:
        _kb_row = wrapi(_kb_row + dr, 0, KB_ROWS)
        if _kb_col >= _kb_col_count():
            _kb_col = _kb_col_count() - 1

func kb_move_to_ok() -> void:
    # 原版 MoveCursorToOKButton（START 键 / 名字写满 7 字自动跳转）
    _kb_col = _kb_col_count()
    _kb_row = KB_BUTTON_OK
    _kb_saved_row = KB_BUTTON_OK

func _kb_activate_button() -> void:
    match _kb_button_index():
        KB_BUTTON_PAGE:
            kb_page_next()
        KB_BUTTON_BACK:
            kb_backspace()
        KB_BUTTON_OK:
            confirm_name()

func kb_page_next() -> void:
    var old_cc := _kb_col_count()
    # 原版 MainState_WaitPageSwap：切页前光标若在按钮列，切页后仍留在按钮列（列号重新对齐新页）；
    # 否则列号超出新页列数时夹到最后一列（如符号页 6 列 → 字母页 8 列不会超，字母页→符号页会夹）。
    var on_last_column := _kb_col >= old_cc
    _kb_page = wrapi(_kb_page + 1, 0, KB_KEYS.size())
    var cc := _kb_col_count()
    if on_last_column:
        _kb_col = cc
        _kb_row = clampi(_kb_row, 0, KB_BUTTON_COUNT - 1)
    else:
        if _kb_col >= cc:
            _kb_col = cc - 1
        _kb_row = clampi(_kb_row, 0, KB_ROWS - 1)
    _und_pos = -1

func kb_type_char() -> void:
    if _name_chars.size() < NAME_MAX_LEN:
        _name_chars.append(kb_current_char())
        if _name_chars.size() >= NAME_MAX_LEN:
            # 写满 7 字后原版自动把光标移到 OK 按钮
            kb_move_to_ok()

func kb_backspace() -> void:
    if _name_chars.size() > 0:
        _name_chars.pop_back()
        _und_pos = -1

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
    var release_on := _stage == ST_POKEMON and _pokemon_triggered
    var rel_t := -9999
    if _pokemon_triggered and _pokeball_frame >= 0:
        rel_t = _pokeball_frame - BALL_DELAY_FRAMES
    var flash_y := _release_flash_y(rel_t) if rel_t > -9000 else 0
    # 白闪只洗 BG 调色板（黑底/天空/平台/对话框/文字/箭头），按原版 BlendPalette 5bit 逐色混合；
    # 博士/莲叶童子/球/粒子为 OBJ 不被洗白（莲叶童子只有自己的粉色混合任务）。
    if flash_y > 0:
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), _white_blend8(C_BLACK, flash_y))
    else:
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), C_BLACK)
    var dim := _palette_fade
    _draw_tex("bs_sky", Vector2(0, 0), _sky_alpha * dim, flash_y)
    _draw_tex("bs_platform", Vector2(_platform_x, 0), _platform_alpha * dim, flash_y)
    _draw_tex("bs_birch", Vector2(BIRCH_X - 32, SPRITE_Y - 32), _birch_alpha * dim)
    if release_on:
        _draw_pokemon_release(rel_t, dim)
    elif _lotad_alpha > 0.0:
        if _pokemon_triggered and rel_t >= BALL_FLYOUT_FRAMES + 2:
            _draw_lotad_idle(rel_t, _lotad_alpha * dim)
        else:
            _draw_tex("bs_lotad", Vector2(LOTAD_X - 32, LOTAD_Y - 32), _lotad_alpha * dim)
    if _player_alpha > 0.0:
        var pname := "bs_brendan" if _gender_cursor == MALE else "bs_may"
        _draw_player(pname)
    if _dialog_visible:
        _draw_dialogue(flash_y)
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

func _draw_tex(name: String, pos: Vector2, alpha: float, flash_y: int = 0) -> void:
    if alpha <= 0.001:
        return
    var tex: Texture2D = _flash_tex(name, flash_y) if flash_y > 0 else _textures.get(name)
    if tex == null:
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

func _gba_sin(angle: int, amp: float) -> float:
    return sin(float(angle) * TAU / 256.0) * amp

func _gba_cos(angle: int, amp: float) -> float:
    return cos(float(angle) * TAU / 256.0) * amp

## 原版 CreatePokeballSpriteToReleaseMon + SpriteCB_PokeballReleaseMon +
## SpriteCB_ReleasedMonFlyOut + PokeBallOpenParticleAnimation：
##   t = _pokeball_frame - BALL_DELAY_FRAMES（t<0 为 32 帧等待期，球闭合悬在 (112,58)）
##   t=1 起（t=0 画面仍为释放前）：球播 sBallAnimSeq1（张开帧 5 帧 + 空白帧 5 帧）、16 个开球粒子逐帧生成、
##           BG 白闪约 40 帧（隔帧 5bit 混合）、莲叶童子粉白剪影以 affine 0.156→1.0（12 帧）
##           弹出并沿 32 帧弧线飞向 (100,75)，全白结束后 16 帧恢复本色。
func _draw_pokemon_release(t: int, dim: float) -> void:
    var ball_tex: Texture2D = _textures.get("bs_pokeball")
    # 实测 60fps 帧对齐：t=0 画面仍是释放前（闭合球、莲叶童子隐藏）；
    # t=1 起球张开、莲叶童子可见并播放 emerge(12 帧)+飞入(trig 每帧 +4)；
    # t=34 落地到 (100,75) 后由待机压扁弹跳接管（k=t-35）。
    # 真机叠放实测：开球粒子盖在莲叶童子与球之上；莲叶童子先画，球次之，粒子最后。
    if t >= BALL_FLYOUT_FRAMES + 2:
        _draw_lotad_idle(t, dim)
    elif t >= 1:
        _draw_released_lotad(t, dim)
    if t <= 5 and ball_tex != null:
        # 球：t<=0 闭合帧；t=1..5 张开帧（tile260 / 素材 y=16..32）；t=6..11 透明空白帧。
        var src_y := 0 if t <= 0 else 16
        draw_texture_rect_region(ball_tex, Rect2(BALL_X - 8, BALL_Y - 8, 16, 16),
                                 Rect2(0, src_y, 16, 16), Color(1, 1, 1, dim))
    if t >= 1:
        _draw_ball_open_particles(t, dim)

func _gba_sine_q8(idx: int) -> int:
    # gSineTable[idx] = Q_8_8(sin(idx*π/128))，原表向零截断（正负半周均同）。
    return int(sin(float(idx) * PI / 128.0) * 256.000001)

func _gba_sin_amp(angle: int, amp: int) -> int:
    # 原版 Sin(angle, amp) = (gSineTable[(u8)angle] * amp) >> 8（算术右移 = floor）。
    return int(floor(float(_gba_sine_q8(angle & 0xFF) * amp) / 256.0))

func _draw_lotad_idle(t: int, alpha: float) -> void:
    # 两帧本体动画 sAnim_Lotad_1：落地后帧0×22（t=34..55）→ 帧1×55（t=56..110）→ 帧0×22（t=111..132）。
    var use_f1 := t >= 57 and t <= 111
    if alpha <= 0.001:
        return
    var col := Color(1, 1, 1, clampf(alpha, 0.0, 1.0))
    # 莲叶童子 OBJ 调色板由 Task_FadeMon_ToNormal 逐帧 -1 恢复：t<=23 全粉，t=24..39 由 16 降到 0。
    var coeff := clampi(BALL_PINK_FADE_END - t, 0, 15)
    # 原版落地后 DoMonFrontSpriteAnimation(ANIM_V_SQUISH_AND_BOUNCE → Anim_VerticalSquishBounce)：
    # 60fps 逐帧实测：t=35 起为 data[2]=k=0..48（data[0]=16）：
    #   矩阵 a(xScale) = 256 - Sin((8k)&0xFF, 32)，d(yScale) = 256 + Sin((8k)&0xFF, 32)；
    #   GBA 仿射精灵以该矩阵直接把屏幕像素映射回纹理（u = floor(a*(X-cx)/256)+32），
    #   因此 a<256 时横向拉伸、d>256 时纵向压扁；
    #   k=17..31 时 data[3] 每帧 +8（最高 120）产生向上弧线；
    #   yScale>256 时 posY=(256-yScale)/8（C 向零截断），y2=-Sin(data[3],10)-posY。
    # t=84（data[2]=49>data[0]*3=48）恢复 256/256、y2=0 并 WaitAnimEnd。
    var k := t - 35
    if k < 0 or k > 48:
        var tex: Texture2D = _textures.get("bs_lotad_2") if use_f1 else _lotad_blend_tex_cache.get(coeff, _lotad_blend_tex_cache.get(0, _textures.get("bs_lotad")))
        if tex != null:
            draw_texture_rect(tex, Rect2(float(LOTAD_X) - 32.0, float(LOTAD_Y) - 32.0, 64.0, 64.0), false, col)
        return
    var idtex := _lotad_idle_tex(use_f1, k, coeff)
    if idtex != null:
        draw_texture(idtex, Vector2(LOTAD_IDLE_RECT.position.x, LOTAD_IDLE_RECT.position.y), col)

const LOTAD_IDLE_RECT := Rect2i(58, 28, 84, 90)

## 按 GBA 仿射精灵硬件采样规则（直接以 OAM 矩阵作屏幕→纹理映射，8.8 定点向零/floor 右移）
## 把落地压扁弹跳帧逐像素预渲染成 84×90 贴图（缓存），避免 Godot 缩放采样与真机错位。
func _lotad_idle_tex(use_f1: bool, k: int, coeff: int) -> Texture2D:
    var key := "%d_%d_%d" % [1 if use_f1 else 0, k, coeff]
    if _lotad_idle_tex_cache.has(key):
        return _lotad_idle_tex_cache[key] as Texture2D
    var src: PackedByteArray = _lotad_f1_bytes if use_f1 else _lotad_blend_bytes.get(coeff, PackedByteArray())
    if src.size() < 64 * 64 * 4:
        return null
    var sin4 := _gba_sin_amp((k * 8) & 0xFF, 32)
    var a := 256 - sin4
    var d := 256 + sin4
    var y_scale := 256 + sin4
    var pos_y := 0
    if y_scale > 256:
        pos_y = int(float(256 - y_scale) / 8.0)
    var data3 := 0
    if k > 16:
        data3 = (mini(k, 31) - 16) * 8
    var y2 := -_gba_sin_amp(data3, 10) - pos_y
    var cx := float(LOTAD_X)
    var cy := float(LOTAD_Y + y2)
    var rx: int = LOTAD_IDLE_RECT.position.x
    var ry: int = LOTAD_IDLE_RECT.position.y
    var rw: int = LOTAD_IDLE_RECT.size.x
    var rh: int = LOTAD_IDLE_RECT.size.y
    var buf := PackedByteArray()
    buf.resize(rw * rh * 4)
    for yy in range(rh):
        var sy := ry + yy
        var v := int(floor(float(d * (float(sy) - cy)) / 256.0)) + 32
        if v < 0 or v >= 64:
            continue
        var row_src := v * 64
        var row_dst := yy * rw
        for xx in range(rw):
            var sx := rx + xx
            var u := int(floor(float(a * (float(sx) - cx)) / 256.0)) + 32
            if u < 0 or u >= 64:
                continue
            var si := (row_src + u) * 4
            var al := src[si + 3]
            if al == 0:
                continue
            var di := (row_dst + xx) * 4
            buf[di] = src[si]
            buf[di + 1] = src[si + 1]
            buf[di + 2] = src[si + 2]
            buf[di + 3] = al
    var img := Image.create_from_data(rw, rh, false, Image.FORMAT_RGBA8, buf)
    var out_tex := ImageTexture.create_from_image(img)
    _lotad_idle_tex_cache[key] = out_tex
    return out_tex

const LOTAD_FLY_RECT := Rect2i(40, 0, 106, 110)

func _draw_released_lotad(t: int, dim: float) -> void:
    if dim <= 0.001:
        return
    var tex := _lotad_fly_tex(t)
    if tex != null:
        draw_texture(tex, Vector2(LOTAD_FLY_RECT.position.x, LOTAD_FLY_RECT.position.y),
                     Color(1, 1, 1, clampf(dim, 0.0, 1.0)))

## t=1..33：莲叶童子以仿射精灵面板（矩阵为屏幕→纹理逆缩放）从球心弹出并飞向 (100,75)。
## 实测逐帧：
##   emerge 12 帧：ma = floor(65536/(40+18*(t-1)))，t>=14 后 256；
##   SpriteCB_ReleasedMonFlyOut：trig=clamp((t-2)*4,0,128)，
##     x = 112 + (100-112)*trig/128、y = 58 + (75-58)*trig/128（C 向零截断）；
##     trig<128 时 x2=y2=-(gSineTable[trig]/8)（向零截断），trig>=128 置 (100,75)、x2=y2=0。
func _lotad_fly_tex(t: int) -> Texture2D:
    var key := str(t)
    if _lotad_fly_tex_cache.has(key):
        return _lotad_fly_tex_cache[key] as Texture2D
    var coeff := clampi(BALL_PINK_FADE_END - t, 0, 15)
    var src: PackedByteArray = _lotad_blend_bytes.get(coeff, PackedByteArray())
    if src.size() < 64 * 64 * 4:
        return null
    var n := t - 1
    var ma := 256
    if n < 13:
        ma = int(65536.0 / float(40 + 18 * n))
    var trig := (t - 2) * 4
    trig = clampi(trig, 0, 128)
    var px := BALL_X
    var py := BALL_Y
    var x2 := 0
    var y2 := 0
    if trig < 128:
        px = BALL_X + int(float((LOTAD_X - BALL_X) * trig) / 128.0)
        py = BALL_Y + int(float((LOTAD_Y - BALL_Y) * trig) / 128.0)
        var sine := -int(float(_gba_sine_q8(trig)) / 8.0)
        x2 = sine
        y2 = sine
    else:
        px = LOTAD_X
        py = LOTAD_Y
    var cx := float(px + x2)
    var cy := float(py + y2)
    var rx: int = LOTAD_FLY_RECT.position.x
    var ry: int = LOTAD_FLY_RECT.position.y
    var rw: int = LOTAD_FLY_RECT.size.x
    var rh: int = LOTAD_FLY_RECT.size.y
    var buf := PackedByteArray()
    buf.resize(rw * rh * 4)
    for yy in range(rh):
        var sy := ry + yy
        var v := int(floor(float(ma * (float(sy) - cy)) / 256.0)) + 32
        if v < 0 or v >= 64:
            continue
        var row_src := v * 64
        var row_dst := yy * rw
        for xx in range(rw):
            var sx := rx + xx
            var u := int(floor(float(ma * (float(sx) - cx)) / 256.0)) + 32
            if u < 0 or u >= 64:
                continue
            var si := (row_src + u) * 4
            var al := src[si + 3]
            if al == 0:
                continue
            var di := (row_dst + xx) * 4
            buf[di] = src[si]
            buf[di + 1] = src[si + 1]
            buf[di + 2] = src[si + 2]
            buf[di + 3] = al
    var img := Image.create_from_data(rw, rh, false, Image.FORMAT_RGBA8, buf)
    var out_tex := ImageTexture.create_from_image(img)
    _lotad_fly_tex_cache[key] = out_tex
    return out_tex

func _draw_ball_open_particles(t: int, dim: float) -> void:
    var tex: Texture2D = _textures.get("bs_ball_particles")
    if tex == null:
        return
    # sAnim_RegularBall: 帧 0,1,2,0(hflip),2,1 每帧切换；16 个粒子自 t=2 起每帧生成 1 个，
    # 位置：x2=Sin(angle,r)、y2=Cos(angle,r)（8.8 定点整数），r 从 0 起每帧 +2 至 46（第 25 帧后销毁）。
    var seq := [0, 1, 2, 0, 2, 1]
    var col := Color(1, 1, 1, clampf(dim, 0.0, 1.0))
    # 原版 BuildOamBuffer→SortSprites：粒子与莲叶童子/球同为 subpriority 0、oam.priority 0，
    # 排序键退化为 OAM Y（top-left，越大越靠前），Y 相同保持原槽位顺序（低索引在前）。
    # 故后→前绘制 = Y 升序、同 Y 时 i 降序（i 小者后画压在上面）。
    var items: Array = []
    for i in range(BALL_PARTICLE_COUNT):
        var age := t - (i + 2)
        if age < 0 or age > BALL_PARTICLE_MAX_AGE:
            continue
        var angle := (i % 8) * 32
        var r := maxi(0, (age - 1) * 2)
        var x2 := _gba_sin_amp(angle, r)
        var y2 := _gba_sin_amp((angle + 64) & 0xFF, r)
        var si := age % 6
        items.append([49 + y2, i, 108 + x2, si])
    items.sort_custom(func(a, b):
        if a[0] != b[0]:
            return a[0] < b[0]
        return a[1] > b[1])
    for it in items:
        var si: int = int(it[3])
        var frame: int = int(seq[si])
        var dst := Rect2(float(it[2]), float(it[0]), 8.0, 8.0)
        var src := Rect2(0, frame * 8, 8, 8)
        if si == 3:
            draw_set_transform(Vector2(dst.position.x + 8.0, dst.position.y), 0.0, Vector2(-1, 1))
            draw_texture_rect_region(tex, Rect2(0, 0, 8, 8), src, col)
            draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        else:
            draw_texture_rect_region(tex, dst, src, col)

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
## 菜单等需要逐像素还原的 2bpp 字体：原版字形像素只有 主笔画(fg)/阴影(shadow)/透明
## 三种（gba_font 图集里 alpha=255 为主笔画、alpha=96 为阴影），按 alpha 阈值还原成
## 两色贴图直接绘制，避免半透明混合出原版不存在的中间色。
func _crisp_glyph_texture(ch: String, fg: Color, shadow: Color) -> Texture2D:
    var code := _char_code(ch)
    if code < 0 or code >= 512:
        return null
    var key := "%d_%d_%d_%d_%d_%d_%d" % [code, fg.r8, fg.g8, fg.b8, shadow.r8, shadow.g8, shadow.b8]
    if _crisp_glyph_cache.has(key):
        return _crisp_glyph_cache[key] as Texture2D
    var out_tex: Texture2D = null
    if _font_tex != null:
        if _crisp_src_img == null:
            _crisp_src_img = _font_tex.get_image()
            if _crisp_src_img != null and _crisp_src_img.is_compressed():
                _crisp_src_img.decompress()
        if _crisp_src_img != null:
            var fw := clampi(_char_width(ch), 1, FONT_CELL)
            var img := Image.create(fw, FONT_GLYPH_H, false, Image.FORMAT_RGBA8)
            img.fill(Color(0, 0, 0, 0))
            var sx := (code % 16) * FONT_CELL
            var sy := (code / 16) * FONT_CELL
            var iw := _crisp_src_img.get_width()
            var ih := _crisp_src_img.get_height()
            for yy in range(FONT_GLYPH_H):
                for xx in range(fw):
                    if sx + xx >= iw or sy + yy >= ih:
                        continue
                    var a := _crisp_src_img.get_pixel(sx + xx, sy + yy).a
                    if a <= 0.05:
                        continue
                    var c: Color = fg if a > 0.6 else shadow
                    img.set_pixel(xx, yy, c)
            out_tex = ImageTexture.create_from_image(img)
    _crisp_glyph_cache[key] = out_tex
    return out_tex

func _gba_draw_text_crisp(pos: Vector2, text: String, fg: Color, shadow: Color) -> void:
    var x := pos.x
    var y := pos.y
    for ch in text:
        if ch == "^" or ch == "|":
            continue
        var code := _char_code(ch)
        if code < 0 or code >= 512:
            x += 6
            continue
        var cw := clampi(_char_width(ch), 1, FONT_CELL)
        var tex := _crisp_glyph_texture(ch, fg, shadow)
        if tex != null:
            draw_texture(tex, Vector2(x, y))
        x += cw

## 原版 FONT_NORMAL 是 2bpp 双色字形（主笔画 + 阴影，无半透明混合）：
## 直接从 gba_font 图集按 alpha 阈值拆成主色/阴影两色不透明贴图绘制，
## 逐像素还原 (99,99,99)/(214,214,206)（主菜单、对话、YES/NO、性别菜单共用）。
func _gba_draw_text(pos: Vector2, text: String, col: Color = C_TEXT,
                    shadow: Color = C_TEXT_SHADOW) -> void:
    _gba_draw_text_crisp(pos, text, col, shadow)

## 命名区专用字形贴图：从 gba_font 图集拆出双色 RGBA。
## 原版 FONT_NORMAL 字形是 2bpp：主笔画色 + 右下阴影色（图集里阴影 alpha=96/255、主笔画 255）。
## 真机命名帧实测：主笔画 (99,99,99)、阴影 (214,214,206)、其余透明露出白底。
func _ns_glyph_texture(ch: String) -> Texture2D:
    var code := _char_code(ch)
    if code < 0 or code >= 512:
        return null
    if _ns_glyph_tex.has(code):
        return _ns_glyph_tex[code]
    var out_tex: Texture2D = null
    if _font_tex != null:
        if _ns_glyph_img == null:
            _ns_glyph_img = _font_tex.get_image()
            if _ns_glyph_img != null and _ns_glyph_img.is_compressed():
                _ns_glyph_img.decompress()
        if _ns_glyph_img != null:
            var fw := clampi(_char_width(ch), 1, FONT_CELL)
            var img := Image.create(fw, FONT_GLYPH_H, false, Image.FORMAT_RGBA8)
            img.fill(Color(0, 0, 0, 0))
            var sx := (code % 16) * FONT_CELL
            var sy := (code / 16) * FONT_CELL
            var iw := _ns_glyph_img.get_width()
            var ih := _ns_glyph_img.get_height()
            for yy in range(FONT_GLYPH_H):
                for xx in range(fw):
                    if sx + xx >= iw or sy + yy >= ih:
                        continue
                    var a := _ns_glyph_img.get_pixel(sx + xx, sy + yy).a
                    if a <= 0.05:
                        continue
                    var c: Color = NAME_TEXT_COLOR if a > 0.6 else NAME_TEXT_SHADOW
                    img.set_pixel(xx, yy, c)
            out_tex = ImageTexture.create_from_image(img)
    _ns_glyph_tex[code] = out_tex
    return out_tex

func _ns_draw_char(pos: Vector2, ch: String) -> void:
    var tex := _ns_glyph_texture(ch)
    if tex == null:
        _gba_draw_text(pos, ch, NAME_TEXT_COLOR)
        return
    draw_texture(tex, pos)

## 原版 message_box 边框（ui_border.png 40×24）：
##   [0..16 左角][16..24 顶/底中段][24..40 右角] × [0..8 上][8..16 中][16..24 下]
## 圆角宽 16px，侧边厚 8px，内部白底（与原版 NewGameBirchSpeech_CreateDialogueWindowBorder 一致）。
func _draw_border(rect: Rect2, flash_y: int = 0) -> void:
    var tex: Texture2D = _flash_tex("ui_border", flash_y) if flash_y > 0 else _textures.get("ui_border")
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

func _draw_dialogue_arrow(pos: Vector2, fg: Color = C_TEXT, cur: Color = C_CURSOR) -> void:
    # 原版 graphics/fonts/down_arrow.png 合成帧：7×7 灰边红芯下指三角，每 9 帧换档按 {0,1,2,1} 上下弹跳（周期 36 帧）。
    for yy in range(DLG_ARROW_PATTERN.size()):
        var row: String = DLG_ARROW_PATTERN[yy]
        var xx := 0
        while xx < row.length():
            var ch := row[xx]
            if ch == ".":
                xx += 1
                continue
            var run := 1
            while xx + run < row.length() and row[xx + run] == ch:
                run += 1
            draw_rect(Rect2(pos.x + xx, pos.y + yy, run, 1), cur if ch == "R" else fg)
            xx += run

func _draw_dialogue(flash_y: int = 0) -> void:
    _draw_border(Rect2(DLG_X, DLG_Y, DLG_W, DLG_H), flash_y)
    var fg := _white_blend8(C_TEXT, flash_y)
    var sh := _white_blend8(C_TEXT_SHADOW, flash_y)
    var cur := _white_blend8(C_CURSOR, flash_y)
    if _pages.is_empty():
        return
    var pg: Dictionary = _pages[clampi(_page_index, 0, _pages.size() - 1)]
    var flat := _page_flat(pg)
    var shown := flat.substr(0, mini(_page_typed, flat.length()))
    # 按 \n 分段（每页 ≤ 2 行），超宽行按像素裁切
    var segs := shown.split("\n", true)
    var nlines := mini(segs.size(), TEXT_LINES)
    for i in range(nlines):
        var line: String = segs[i]
        while _text_px_width(line) > DLG_W - 32 and line.length() > 0:
            line = line.substr(0, line.length() - 1)
        var ty := TEXT_Y + i * GBA_LINE_H
        _gba_draw_text(Vector2(TEXT_X, ty), line, fg, sh)
    var arrow_ok := _page_typed >= flat.length()
    if _stage == ST_POKEMON and _pokemon_triggered:
        arrow_ok = _pokemon_pause <= 0 and _pokeball_frame >= 99
    if arrow_ok and nlines > 0 and _dlg_arrow_t > 0:
        var last_line: String = segs[nlines - 1]
        var idx := int((_dlg_arrow_t - 1) / DLG_ARROW_DELAY) % DLG_ARROW_OFFSETS.size()
        # 实测原版箭头 currentX 比字宽累计多 1px（字形 advance 末尾 1px），红芯落在 x=187..191。
        var ax := float(TEXT_X + _text_px_width(last_line) + 1)
        var ay := float(TEXT_Y + (nlines - 1) * GBA_LINE_H + DLG_ARROW_Y_OFFSET - int(DLG_ARROW_OFFSETS[idx]))
        _draw_dialogue_arrow(Vector2(ax, ay), fg, cur)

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

    # 名字输入区动态元素（原版 inputCharBaseXPos=98，每格 8px，文字顶 y=49）：
    #   1) ▶ 箭头：背景烘焙帧墨迹在 x=89..94；先擦白再按原版相位 {0,-4,-2,-1}（基准墨迹 x=90 → 90/86/88/89）
    #      平移重贴背景切片（每 8 帧换相位），不再是静止箭头。
    #   2) 7 个下划线（6×2 像素，y=62 暗 57 / y=63 灰 115）：全部擦除重画（只擦 y62-65，保留 y67 浅边线），
    #      当前输入格按 {2,3,2,1} 下沉摆动；静态背景把首格烘焙成下沉态，若不重画全部，移动输入位置后
    #      首格会一直停在下沉位。
    #   3) 已输入字符：逐格固定 8px 步进（原版 IsWideLetter 恒 FALSE），用双色原版字形（灰 99 + 浅影 214）
    #      画在 cell y3..12 → 屏幕 y52..61，底行与下划线 y62 之间留 0px 空白但不再深色压住下标。
    if bg != null:
        var arrow_dx := _name_arrow_shift()
        draw_rect(Rect2(84, 50, 13, 11), Color(1, 1, 1))
        draw_texture_rect_region(bg, Rect2(NAME_ARROW_SRC.position.x + arrow_dx, NAME_ARROW_SRC.position.y, NAME_ARROW_SRC.size.x, NAME_ARROW_SRC.size.y), NAME_ARROW_SRC)
    else:
        draw_colored_polygon(PackedVector2Array([Vector2(93, 52), Vector2(93, 60), Vector2(99, 56)]), Color(0.22, 0.22, 0.22, 1))
    draw_rect(Rect2(97, NAME_UNDER_Y, 56, 4), Color(1, 1, 1))
    for i in range(_name_chars.size()):
        if i >= NAME_MAX_LEN:
            break
        _ns_draw_char(Vector2(NAME_BASE_X + i * 8.0, NAME_TEXT_Y), str(_name_chars[i]))
    var cur_pos := _name_input_pos()
    for i in range(NAME_MAX_LEN):
        var ux := NAME_BASE_X + i * 8.0
        var uy := NAME_UNDER_Y
        if i == cur_pos:
            uy += float(NAME_UNDER_OFFSETS[_und_idx])
        draw_rect(Rect2(ux, uy, 6, 1), Color8(57, 57, 57))
        draw_rect(Rect2(ux, uy + 1.0, 6, 1), Color8(115, 115, 115))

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

    # 动态选中光标：字母列画原版 cursor.png 16×16 红框（红 255,8,8 ↔ 白 255,255,255 脉动）；
    # 按钮列不画字母框（原版光标精灵在按钮列隐藏），改为对应按钮调色板 index14 描边闪烁混白。
    if not _kb_on_buttons():
        var cy := KB_BASE_Y + _kb_row * KB_ROW_STEP
        _draw_kb_cursor(_kb_col_x(_kb_col), cy)
    else:
        _draw_kb_button_highlight(_kb_button_index())

func _draw_kb_button_highlight(button: int) -> void:
    # 原版按钮高亮不是贴着粉/黄描边框：Task_UpdateButtonFlash 改的是按钮调色板 index14
    # （深灰 57 描边，每按钮 78 px）→ MultiplyInverted 混白。这里只重着色这些描边像素。
    if button < 0 or button >= KB_BUTTON_RECTS.size():
        return
    if _btn_flash_id != button:
        return
    var col := _kb_button_flash_color()
    var pts := _kb_button_pixels(clampi(_kb_page, 0, 2), button)
    for p in pts:
        draw_rect(Rect2(float(p.x), float(p.y), 1, 1), col)

func _draw_kb_cursor(cx: float, top_y: float) -> void:
    # 原版光标 cursor.png 第 0 帧（16×16 精灵，墨迹 x2..13 / y0..15）：2px 圆角粗框、
    # 中段两侧断开 2 行；中心对准字母中心 (cx, top_y+8.5)。颜色按 SpriteCB_Cursor
    # 的 sColor 在红 (255,8,8) 与白 (255,255,255) 之间脉动，移动后从红色重新开始。
    var col := _kb_cursor_color()
    var ox := roundf(cx) - 8.0
    var oy := roundf(top_y) + 1.0
    for y in range(KB_CURSOR_ROWS.size()):
        var segs: Array = KB_CURSOR_ROWS[y]
        for seg in segs:
            var a: int = int(seg[0])
            var b: int = int(seg[1])
            draw_rect(Rect2(ox + a, oy + y, b - a, 1), col)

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
    if _kb_on_buttons():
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
                    KEY_LEFT, KEY_A:
                        kb_move(-1)
                    KEY_RIGHT, KEY_D:
                        kb_move(1)
                    KEY_UP, KEY_W:
                        kb_move_row(-1)
                    KEY_DOWN, KEY_S:
                        kb_move_row(1)
                    KEY_TAB, KEY_SHIFT:
                        kb_page_next()
                    KEY_BACKSPACE, KEY_X:
                        kb_backspace()
                    KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_SPACE:
                        _naming_activate()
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

func get_pokeball_frame() -> int:
    return _pokeball_frame

func is_pokemon_triggered() -> bool:
    return _pokemon_triggered

func get_pokemon_pause() -> int:
    return _pokemon_pause

func get_lotad_alpha() -> float:
    return _lotad_alpha

func get_ball_release_t() -> int:
    return _pokeball_frame - BALL_DELAY_FRAMES

func get_main_scene_path() -> String:
    return MAIN_SCENE

func get_overworld_scene_path() -> String:
    return OVERWORLD_SCENE

func get_fade_alpha() -> float:
    return _fade_alpha

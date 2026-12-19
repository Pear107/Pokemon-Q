extends Control

## 原版开场前段（pokeemerald src/intro.c，宝可梦绿宝石 美版 BPEE 复刻）：
##   Scene 0 版权画面（黑底版权文字，白幕淡入 → 停留 → 黑幕淡出）
##   Scene 1 完整段（TIMER 0..1026）：
##     - 前段：Game Freak 标志（植物背景；9 个字母逐个弹出回弹、蓝色 G 徽标、
##       字母染蓝再恢复、第 272 帧向外扩散缩小消失）
##     - 后半：大水滴第 76 帧沿叶片滑下、第 251 帧坠落并在水面激起涟漪；
##       第 368/384 帧两枚小水滴下落；第 560 帧起 11 处水面闪光；
##       第 562..903 帧四层 BG 视差向上摇镜（露出天空 / 远山）；第 832 帧
##       沙漠蜻蜓剪影从画面底部飞入，随后藏到前景叶片后变大；第 1008 帧起
##       16 帧白幕淡出，第 1027 帧切换场景（原版进入 Scene 2；本工程进入标题画面）。
## 之后进入现有标题画面 scenes/title.tscn。
## 逻辑分辨率严格 240×160，窗口 720×480（3× 整数放大，最近邻过滤）。

signal finished

const GBA_WIDTH := 240
const GBA_HEIGHT := 160
const WINDOW_SCALE := 3
const FRAME_RATE := 60.0

const TITLE_SCENE := "res://scenes/title.tscn"
const CUTSCENE_SCENE := "res://scenes/rayquaza_cutscene.tscn"
const MUSIC_PATH := "res://assets/audio/title_theme.wav"
const ASSET_DIR := "res://assets/gba/intro/"

const PHASE_COPYRIGHT := 0
const PHASE_LOGO := 1
const PHASE_OUT := 2
const PHASE_SCENE2 := 3
const PHASE_SCENE3 := 4

# Scene 0 时序（对应 SetUpCopyrightScreen：COPYRIGHT_START_FADE = 140）
const COPYRIGHT_FADE_IN_FRAMES := 16
const COPYRIGHT_HOLD_FRAMES := 140
const COPYRIGHT_FADE_OUT_FRAMES := 16
const COPYRIGHT_TOTAL_FRAMES := 156

# Scene 1 时序（src/intro.c TIMER_*）
const SCENE1_FADE_IN_FRAMES := 16
const GF_LOGO_APPEAR_FRAME := 128
const GF_LOGO_LETTERS_COLOR_FRAME := 144
const GF_LOGO_BLEND_OUT_FRAME := 256
const GF_LOGO_DISAPPEAR_FRAME := 272
const GF_LOGO_SHRINK_FRAMES := 48
const LOGO_END_FRAME := 336  # 272 + 48 + 16 等待徽标消失（标志段动画结束，Scene 1 仍在继续）

# Scene 1 后半时序（src/intro.c TIMER_*）
const BIG_DROP_START_FRAME := 76       # TIMER_BIG_DROP_START：大水滴开始沿叶片下滑
const BIG_DROP_FALLS_FRAME := 251      # TIMER_BIG_DROP_FALLS：大水滴从叶尖坠落
const SMALL_DROP_1_FRAME := 368        # TIMER_SMALL_DROP_1：第 1 枚小水滴出现
const SMALL_DROP_2_FRAME := 384        # TIMER_SMALL_DROP_2：第 2 枚小水滴出现
const SPARKLES_FRAME := 560            # TIMER_SPARKLES：开始创建水面闪光
const PAN_START_FRAME := 562           # Task_Scene1_PanUp 首次推进（561 帧切换任务）
const PAN_END_FRAME := 903             # 最后一帧继续滚动（904 帧起停止）
const FLYGON_FRAME := 832              # TIMER_FLYGON_SILHOUETTE_APPEAR
const END_PAN_FRAME := 904             # TIMER_END_PAN_UP
const END_SCENE1_FRAME := 1007         # TIMER_END_SCENE_1：之后开始白幕淡出
const SCENE1_FADE_OUT_FRAME := 1008    # 第 1008 帧触发 BeginNormalPaletteFade → 白
const FADE_OUT_FRAMES := 16            # 白幕淡出 16 帧（1008 → 1024）
const OUT_HOLD_FRAMES := 3             # 全白停留至第 1027 帧（原版 TIMER_START_SCENE_2 = 1026 之后）
const SCENE1_TOTAL_FRAMES := 1027

# 水滴（CreateWaterDrop：c = 0x200 大水滴 / 0x400 小水滴，d = OAM 矩阵号，e = 落水 y 阈值）
const DROP_BIG := [236, -14, 0x200, 1, 0x78, false]
const DROP_SMALL_1 := [48, 0, 0x400, 5, 0x70, true]
const DROP_SMALL_2 := [200, 60, 0x400, 9, 0x80, true]
const DROP_RIPPLE_DELAYS := [8, 16, 24]
const DROP_RIPPLE_SCALE := 1024
# GBA 仿射 OAM 矩阵是“屏幕偏移 → 纹理偏移”的逆变换（PA=512 表示纹理缩小为 1/2，
# 不是放大 2 倍）；_draw_matrix_tex 已按逆矩阵绘制，无需额外绘制缩放。

# 水面闪光（sSparkleCoords；16×16 精灵中心坐标）
const SPARKLE_COORDS := [
	[124, 40], [102, 30], [77, 30], [54, 15], [148, 9], [63, 28],
	[93, 40], [148, 32], [173, 41], [94, 20], [208, 38],
]
const SPARKLE_LIFETIME := 12
const SPARKLE_SPAWN_DELAY := 12
const SPARKLE_MAX_STEPS := 60

# 向上摇镜（BG0/BG1/BG2 每帧减少的 16.16 定点值：0.75 / 0.5 / 0.375 px；BG3 静止在 0）
const PAN_INIT_HI := [40, 24, 80, 0]       # BG0 / BG1 / BG2 / BG3 的 VOFS 初值
const PAN_STEP := [0xC000, 0x8000, 0x6000]

# Scene 2 时序（src/intro.c TIMER_*，沿用全局 gIntroFrameCounter 绝对帧号）
const S2_START_FRAME := 1027
const S2_MANECTRIC_ENTER := 1088
const S2_PLAYER_DRIFT_BACK := 1109
const S2_MANECTRIC_RUN_CIRCULAR := 1168
const S2_PLAYER_MOVE_FORWARD := 1214
const S2_TORCHIC_ENTER := 1224
const S2_FLYGON_ENTER := 1394
const S2_PLAYER_MOVE_BACKWARD := 1398
const S2_PLAYER_HOLD_POSITION := 1576
const S2_PLAYER_EXIT := 1727
const S2_TORCHIC_SPEED_UP := 1735
const S2_TORCHIC_EXIT := 1856
const S2_END_SCENE_2 := 1946
const S2_FADE_OUT_FRAMES := 8
const S2_START_SCENE_3 := 2068
const S2_BG1_SPEED := 0x4000
const S2_BG2_SPEED := 0x400
const S2_BG3_SPEED := 0x10
const S2_TREE_SPRITES := [
	# [animNum, x, xOff]  y=88，subpriority=100+anim
	[0, 16, 0x2000], [0, 80, 0x2000], [0, 144, 0x2000], [0, 208, 0x2000],
	[1, 40, 0x1000], [1, 104, 0x1000], [1, 168, 0x1000], [1, 232, 0x1000],
	[2, 56, 0x800], [2, 120, 0x800], [2, 184, 0x800], [2, 248, 0x800],
]

const S3_RAY_PAL_INDICES := [1, 2, 3, 8, 12, 13, 14]
const S3_POKEBALL_FADE := 28
const S3_START_LEGENDARIES := 43
const S3_NARROW_HEIGHT := 32
const S3_ROCK_DATA := [
	[104, 0, 0x0C0], [142, 3, 0x280], [83, 1, 0x180],
	[155, 0, 0x080], [56, 2, 0x200], [174, 1, 0x100],
]
const S3_BUBBLE_DATA := [
	[66, 64, 1], [96, 96, 8], [128, 64, 1],
	[144, 48, 8], [160, 72, 1], [176, 96, 8],
	[96, 96, 4], [112, 104, 8], [128, 96, 4],
	[88, 32, 4], [104, 24, 8], [120, 32, 4],
]

const NUM_GF_LETTERS := 9
const GF_LETTER_MAX_OFFSET := 72
const GF_LOGO_CENTER_X := 120.0
const GF_LOGO_LETTER_Y := 76.0   # DISPLAY_HEIGHT / 2 - 4
const GF_LOGO_EMBLEM_Y := 74.0   # DISPLAY_HEIGHT / 2 - 6
const GF_LETTER_SIZE := 16.0
const GF_EMBLEM_W := 32.0
const GF_EMBLEM_H := 64.0
const GF_COLOR_CHANGES := 9

# 字母表（sGameFreakLetterData / sGameFreakLetterStartDelays / sGameFreakLettersMoveSpeed）
# 顺序: G A M E F R E A K
const GF_LETTER_FRAME := [0, 1, 2, 3, 4, 5, 3, 1, 6]      # 对应导出条带帧 0..6（G/A/M/E/F/R/K）
const GF_LETTER_X_OFFSET := [-72, -56, -40, -24, 8, 24, 40, 56, 72]
const GF_LETTER_DELAY := [0, 23, 23, 49, 62, 36, 36, 10, 10]
const GF_LETTER_MOVE_SPEED := [256, 192, 128, 64, 0, 64, 128, 192, 256]

# 仿射动画（AFFINEANIMCMD_FRAME 序列：[duration, value]；duration=0 表示绝对值）
const AFFINE_SEQS := {
	"small": [[0, 128]],
	"grow_shrink": [[0, 128], [16, 16], [8, -16]],
	"grow_big": [[0, 256], [48, 8]],
	"grow_medium": [[0, 256], [48, 2]],
}

## 测试可将此项设为 false：淡出完成后只进入完成态，不真正切换场景。
var change_scene_on_start: bool = true

var _phase: int = PHASE_COPYRIGHT
var _phase_frames: int = 0
var _out_elapsed: int = 0
var _frame_accum: float = 0.0
var _anim_time: float = 0.0

var _starting_out: bool = false
var _out_to_title: bool = false
var _scene_switch_scheduled: bool = false

var _tex_copyright: Texture2D = null
var _tex_bg: Texture2D = null
var _tex_letters: Texture2D = null
var _tex_emblem: Texture2D = null
var _letters_base: Image = null
var _letters_work: Image = null
var _letter_slots: PackedInt32Array = PackedInt32Array()
var _palette_text: Array = []
var _palette_stage: int = -1

var _backdrop: ColorRect = null
var _scene_bg: TextureRect = null
var _stage: Control = null
var _copyright_rect: TextureRect = null

# Scene 1 后半素材与状态
var _tex_bg_layers: Array = []
var _tex_drop_refl: Texture2D = null
var _tex_drop_upper: Texture2D = null
var _tex_drop_lower: Texture2D = null
var _tex_drop_ripple: Texture2D = null
var _tex_sparkle: Texture2D = null
var _tex_flygon: Texture2D = null
var _pan_active: bool = false
var _pan_hi: Array = [40, 24, 80]
var _pan_lo: Array = [0, 0, 0]
var _bg_vofs: Array = [40, 24, 80, 0]
var _drops: Array = []
var _sparkles: Array = []
var _sparkle_task: Dictionary = {}
var _flygon: Dictionary = {}
var _sine_table: PackedInt32Array = PackedInt32Array()

# Scene 2（骑行段）素材与状态
var _s2_tex: Dictionary = {}
var _s2_sprites: Array = []
var _s2_bg: Dictionary = {}
var _s2_frame: int = 0
var _s2_bg_frozen: bool = false
var _s2_fade_started: bool = false
var _s2_flygon_timer: int = 0
var _s2_flygon_yoff: int = 0
var _s2_rng: int = 1
var _s2_player: Dictionary = {}
var _s2_bike: Dictionary = {}
var _s2_manectric: Dictionary = {}
var _s2_torchic: Dictionary = {}
var _s2_volbeat: Dictionary = {}
var _s2_flygon2: Dictionary = {}
var _s2_trees: Array = []

var _s3_tex: Dictionary = {}
var _s3_bg_pal: Array = []
var _s3_stage: String = "pokeball"
var _s3_task: String = "spin"
var _s3_frame: int = 0
var _s3_win_pos: int = 0
var _s3_fade: Dictionary = {}
var _s3_pan: Dictionary = {"x": 120, "y": 80, "zoom": 0}
var _s3_pb: Dictionary = {}
var _s3_gr: Dictionary = {}
var _s3_rocks: Array = []
var _s3_ky: Dictionary = {}
var _s3_bubbles: Array = []
var _s3_cl: Dictionary = {}
var _s3_lt: Dictionary = {}
var _s3_bolts: Array = []
var _s3_rq: Dictionary = {}
var _s3_orb: Dictionary = {}
var _s3_wave: Dictionary = {}
var _s3_sky_color: Color = Color8(9, 10, 10)
var _s3_bank5: Array = []
var _out_from_phase: int = PHASE_COPYRIGHT

class Stage extends Control:
	var intro = null

	func _draw() -> void:
		if intro != null:
			intro.call("_draw_stage", self)
var _emblem_rect: TextureRect = null
var _emblem: Dictionary = {}
var _letters: Array = []
var _fade_rect: ColorRect = null
var _fade_color: Color = Color(1, 1, 1)
var _fade_alpha: float = 1.0

var _music_player: AudioStreamPlayer = null
var _music_enabled: bool = true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_apply_gba_display()
	_load_assets()
	_build_nodes()
	_load_music()
	_enter_copyright()
	_update_visuals()

# ---------------------------------------------------------------------------
# 显示设置（GBA 240×160，窗口 3× 整数倍）
# ---------------------------------------------------------------------------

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

# ---------------------------------------------------------------------------
# 素材加载
# ---------------------------------------------------------------------------

func _load_assets() -> void:
	_tex_copyright = _load_tex("copyright_screen.png")
	_tex_bg = _load_tex("scene1_bg.png")
	_tex_letters = _load_tex("gf_letters.png")
	_tex_emblem = _load_tex("gf_emblem.png")
	_tex_bg_layers = [_load_tex("scene1_bg0.png"), _load_tex("scene1_bg1.png"), _load_tex("scene1_bg2.png"), _load_tex("scene1_bg3.png")]
	_tex_drop_refl = _load_tex("drop_reflection.png")
	_tex_drop_upper = _load_tex("drop_upper.png")
	_tex_drop_lower = _load_tex("drop_lower.png")
	_tex_drop_ripple = _load_tex("drop_ripple.png")
	_tex_sparkle = _load_tex("sparkle.png")
	_tex_flygon = _load_tex("flygon_silhouette.png")
	_s2_tex = {
		"trees": _load_tex("s2_trees.png"),
		"trees_alt": _load_tex("s2_trees_alt.png"),
		"grass": _load_tex("s2_grass.png"),
		"brendan": _load_tex("s2_brendan.png"),
		"bicycle": _load_tex("s2_bicycle.png"),
		"flygon": _load_tex("s2_flygon.png"),
		"volbeat": _load_tex("s2_volbeat.png"),
		"torchic": _load_tex("s2_torchic.png"),
		"manectric": _load_tex("s2_manectric.png"),
		"trees_small": _load_tex("s2_trees_small.png"),
	}
	_s3_tex = {
		"pokeball": _load_tex("s3_pokeball.png"),
		"groudon": _load_tex("s3_groudon.png"),
		"groudon_glow": _load_tex("s3_groudon_glow.png"),
		"kyogre": _load_tex("s3_kyogre.png"),
		"kyogre_glow": _load_tex("s3_kyogre_glow.png"),
		"legend_groudon": _load_tex("s3_legend_groudon.png"),
		"legend_kyogre": _load_tex("s3_legend_kyogre.png"),
		"clouds_sun": _load_tex("s3_clouds_sun.png"),
		"clouds_left": _load_tex("s3_clouds_left.png"),
		"clouds_right": _load_tex("s3_clouds_right.png"),
		"rayquaza": _load_tex("s3_rayquaza.png"),
		"ray_mask": _load_tex("s3_ray_mask.png"),
		"ray_sky": _load_tex("s3_ray_sky.png"),
		"ray_i1": _load_tex("s3_ray_i1.png"),
		"ray_i2": _load_tex("s3_ray_i2.png"),
		"ray_i3": _load_tex("s3_ray_i3.png"),
		"ray_i8": _load_tex("s3_ray_i8.png"),
		"ray_i12": _load_tex("s3_ray_i12.png"),
		"ray_i13": _load_tex("s3_ray_i13.png"),
		"ray_i14": _load_tex("s3_ray_i14.png"),
		"rayquaza_clouds": _load_tex("s3_rayquaza_clouds.png"),
		"ray_clouds_mask": _load_tex("s3_ray_clouds_mask.png"),
		"lightning": _load_tex("s3_lightning.png"),
		"bubbles": _load_tex("s3_bubbles.png"),
		"orb": _load_tex("s3_orb.png"),
		"rocks": _load_tex("s3_rocks.png"),
	}
	_load_s3_meta()
	_build_sine_table()
	_load_fade_palette()
	if _tex_letters != null:
		_letters_base = _tex_letters.get_image()
		if _letters_base != null:
			_letters_base.convert(Image.FORMAT_RGBA8)
			_letters_work = _letters_base.duplicate() as Image
			_build_letter_slots()
			# 使用可更新的 ImageTexture，让字母调色板渐变实时生效
			_tex_letters = ImageTexture.create_from_image(_letters_base)

func _load_tex(file_name: String) -> Texture2D:
	var path := ASSET_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _load_fade_palette() -> void:
	_palette_text = []
	var path := ASSET_DIR + "fade_palette.json"
	if not FileAccess.file_exists(path):
		return
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var text_pal = (parsed as Dictionary).get("text", [])
	for c in text_pal:
		if c is Array and (c as Array).size() >= 3:
			_palette_text.append(Color(float(c[0]) / 255.0, float(c[1]) / 255.0, float(c[2]) / 255.0))

func _load_s3_meta() -> void:
	_s3_bg_pal = []
	var path := ASSET_DIR + "s3_meta.json"
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var pal = (parsed as Dictionary).get("bg_pal", [])
	if not (pal is Array):
		return
	for c in pal:
		if c is Array and (c as Array).size() >= 3:
			_s3_bg_pal.append(Color8(int(c[0]), int(c[1]), int(c[2])))
		else:
			_s3_bg_pal.append(Color(0, 0, 0))

func get_asset_paths() -> Array[String]:
	var out: Array[String] = []
	for f in ["copyright_screen.png", "scene1_bg.png", "scene1_bg0.png", "scene1_bg1.png",
			"scene1_bg2.png", "scene1_bg3.png", "gf_letters.png", "gf_emblem.png",
			"drop_reflection.png", "drop_upper.png", "drop_lower.png", "drop_ripple.png",
			"sparkle.png", "flygon_silhouette.png", "fade_palette.json",
			"s2_trees.png", "s2_trees_alt.png", "s2_grass.png", "s2_brendan.png",
			"s2_bicycle.png", "s2_flygon.png", "s2_volbeat.png", "s2_torchic.png",
			"s2_manectric.png", "s2_trees_small.png",
			"s3_pokeball.png", "s3_groudon.png", "s3_groudon_glow.png",
			"s3_kyogre.png", "s3_kyogre_glow.png",
			"s3_legend_groudon.png", "s3_legend_kyogre.png",
			"s3_clouds_sun.png", "s3_clouds_left.png", "s3_clouds_right.png",
			"s3_rayquaza.png", "s3_ray_mask.png", "s3_ray_sky.png",
			"s3_ray_i1.png", "s3_ray_i2.png", "s3_ray_i3.png", "s3_ray_i8.png",
			"s3_ray_i12.png", "s3_ray_i13.png", "s3_ray_i14.png",
			"s3_rayquaza_clouds.png", "s3_ray_clouds_mask.png",
			"s3_lightning.png", "s3_bubbles.png", "s3_orb.png", "s3_rocks.png",
			"s3_meta.json"]:
		out.append(ASSET_DIR + f)
	return out

func assets_loaded_ok() -> bool:
	if _tex_copyright == null or _tex_bg == null or _tex_letters == null or _tex_emblem == null:
		return false
	if _tex_bg_layers.size() != 4 or _tex_drop_refl == null or _tex_drop_upper == null \
			or _tex_drop_lower == null or _tex_drop_ripple == null \
			or _tex_sparkle == null or _tex_flygon == null:
		return false
	if _palette_text.size() < 48:
		return false
	if not (_tex_copyright.get_size() == Vector2(240, 160) \
		and _tex_bg.get_size() == Vector2(240, 160) \
		and _tex_letters.get_size() == Vector2(112, 16) \
		and _tex_emblem.get_size() == Vector2(32, 64)):
		return false
	for i in 4:
		var lt: Texture2D = _tex_bg_layers[i] as Texture2D
		if lt == null or lt.get_size() != Vector2(256, 256):
			return false
	return _tex_drop_refl.get_size() == Vector2(32, 32) \
		and _tex_drop_upper.get_size() == Vector2(32, 32) \
		and _tex_drop_lower.get_size() == Vector2(32, 32) \
		and _tex_drop_ripple.get_size() == Vector2(64, 32) \
		and _tex_sparkle.get_size() == Vector2(80, 16) \
		and _tex_flygon.get_size() == Vector2(64, 32) \
		and _s2_assets_loaded_ok() \
		and _s3_assets_loaded_ok()

func _s3_assets_loaded_ok() -> bool:
	var expect := {
		"pokeball": Vector2(256, 256), "groudon": Vector2(512, 512), "groudon_glow": Vector2(512, 512),
		"kyogre": Vector2(512, 512), "kyogre_glow": Vector2(512, 512),
		"legend_groudon": Vector2(256, 256), "legend_kyogre": Vector2(256, 256),
		"clouds_sun": Vector2(256, 256), "clouds_left": Vector2(512, 256), "clouds_right": Vector2(512, 256),
		"rayquaza": Vector2(256, 256), "ray_mask": Vector2(256, 256), "ray_sky": Vector2(256, 256),
		"ray_i1": Vector2(256, 256), "ray_i2": Vector2(256, 256), "ray_i3": Vector2(256, 256),
		"ray_i8": Vector2(256, 256), "ray_i12": Vector2(256, 256), "ray_i13": Vector2(256, 256),
		"ray_i14": Vector2(256, 256),
		"rayquaza_clouds": Vector2(256, 256), "ray_clouds_mask": Vector2(256, 256),
		"lightning": Vector2(32, 192), "bubbles": Vector2(16, 192), "orb": Vector2(64, 80),
		"rocks": Vector2(32, 192),
	}
	for k in expect.keys():
		var t = _s3_tex.get(k)
		if t == null:
			return false
		if (t as Texture2D).get_size() != expect[k]:
			return false
	return _s3_bg_pal.size() == 256

func _s2_assets_loaded_ok() -> bool:
	var expect := {
		"trees": Vector2(256, 256), "trees_alt": Vector2(256, 256), "grass": Vector2(256, 256),
		"brendan": Vector2(64, 256), "bicycle": Vector2(64, 128), "flygon": Vector2(64, 128),
		"volbeat": Vector2(32, 64), "torchic": Vector2(32, 192), "manectric": Vector2(64, 256),
		"trees_small": Vector2(64, 32),
	}
	for k in expect.keys():
		var t = _s2_tex.get(k)
		if t == null:
			return false
		if (t as Texture2D).get_size() != expect[k]:
			return false
	return true

# 原版颜色：logo.pal 索引 15 / 4 / 10 = 白 / 灰 82 / 灰 180（字母只使用这三档）
func _build_letter_slots() -> void:
	var w := _letters_base.get_width()
	var h := _letters_base.get_height()
	_letter_slots.resize(w * h)
	var c15 := Color8(255, 255, 255)
	var c4 := Color8(82, 82, 82)
	var c10 := Color8(180, 180, 180)
	for y in h:
		for x in w:
			var p := _letters_base.get_pixel(x, y)
			var slot := -1
			if p.a > 0.5:
				if p.r > 0.97 and p.g > 0.97 and p.b > 0.97:
					slot = 0  # 索引 15
				elif absf(p.r - c4.r) < 0.01 and absf(p.g - c4.g) < 0.01:
					slot = 1  # 索引 4
				elif absf(p.r - c10.r) < 0.01 and absf(p.g - c10.g) < 0.01:
					slot = 2  # 索引 10
			_letter_slots[y * w + x] = slot

# ---------------------------------------------------------------------------
# 节点构建
# ---------------------------------------------------------------------------

func _mk_tex_rect(tex: Texture2D, pos: Vector2, sz: Vector2, node_name: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.texture = tex
	tr.position = pos
	tr.size = sz
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return tr

func _build_nodes() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = Color(0, 0, 0, 1)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_scene_bg = _mk_tex_rect(_tex_bg, Vector2.ZERO, Vector2(GBA_WIDTH, GBA_HEIGHT), "Scene1Background")
	_scene_bg.visible = false

	# Scene 1 后半舞台：向上摇镜四层 BG + 水面闪光 + 水滴 + 沙漠蜻蜓剪影（按 GBA 优先级自绘）
	_stage = Stage.new()
	_stage.name = "Scene1Stage"
	(_stage as Stage).intro = self
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stage.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_stage.visible = false
	add_child(_stage)

	_copyright_rect = _mk_tex_rect(_tex_copyright, Vector2.ZERO, Vector2(GBA_WIDTH, GBA_HEIGHT), "CopyrightScreen")
	_copyright_rect.visible = true

	# 蓝色 G 徽标（32×64，中心 (120, 74)），在字母下层
	_emblem_rect = _mk_tex_rect(_tex_emblem,
		Vector2(GF_LOGO_CENTER_X - GF_EMBLEM_W * 0.5, GF_LOGO_EMBLEM_Y - GF_EMBLEM_H * 0.5),
		Vector2(GF_EMBLEM_W, GF_EMBLEM_H), "GameFreakEmblem")
	_emblem_rect.pivot_offset = Vector2(GF_EMBLEM_W * 0.5, GF_EMBLEM_H * 0.5)
	_emblem_rect.visible = false
	_emblem = {
		"node": _emblem_rect,
		"state": 0,
		"anim_seq": [],
		"anim_cmd": 0,
		"anim_left": 0,
		"anim_delta": 0,
		"anim_scale": 256.0,
		"anim_ended": true,
	}

	# "GAME FREAK" 9 个字母精灵（16×16，中心 (120 ± offset, 76)）
	_letters.resize(NUM_GF_LETTERS)
	for i in NUM_GF_LETTERS:
		var at := AtlasTexture.new()
		at.atlas = _tex_letters
		at.region = Rect2(float(GF_LETTER_FRAME[i]) * GF_LETTER_SIZE, 0, GF_LETTER_SIZE, GF_LETTER_SIZE)
		var tr := TextureRect.new()
		tr.name = "GFLetter%d" % i
		tr.texture = at
		tr.size = Vector2(GF_LETTER_SIZE, GF_LETTER_SIZE)
		tr.position = Vector2(
			GF_LOGO_CENTER_X + float(GF_LETTER_X_OFFSET[i]) - GF_LETTER_SIZE * 0.5,
			GF_LOGO_LETTER_Y - GF_LETTER_SIZE * 0.5)
		tr.pivot_offset = Vector2(GF_LETTER_SIZE * 0.5, GF_LETTER_SIZE * 0.5)
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.visible = false
		add_child(tr)
		_letters[i] = {
			"node": tr,
			"index": i,
			"state": 0,
			"timer": int(GF_LETTER_DELAY[i]),
			"color_delay": 0,
			"letter_x": 0,
			"x2": 0,
			"x_off": int(GF_LETTER_X_OFFSET[i]),
			"move_speed": int(GF_LETTER_MOVE_SPEED[i]),
			"anim_seq": [],
			"anim_cmd": 0,
			"anim_left": 0,
			"anim_delta": 0,
			"anim_scale": 128.0,
			"anim_ended": true,
			"destroyed": false,
		}

	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(1, 1, 1, 1)
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)

func _load_music() -> void:
	var stream: AudioStream = null
	if ResourceLoader.exists(MUSIC_PATH):
		stream = load(MUSIC_PATH) as AudioStream
	if stream == null:
		_music_enabled = false
		return
	if stream is AudioStreamWAV:
		var w: AudioStreamWAV = stream.duplicate() as AudioStreamWAV
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * float(w.mix_rate)))
		stream = w
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "IntroMusic"
	_music_player.stream = stream
	_music_player.volume_db = -7.0
	add_child(_music_player)

# ---------------------------------------------------------------------------
# 阶段状态机
# ---------------------------------------------------------------------------

func _enter_copyright() -> void:
	_phase = PHASE_COPYRIGHT
	_phase_frames = 0
	_fade_color = Color(1, 1, 1)
	_fade_alpha = 1.0
	_palette_stage = -1
	_reset_scene1_state()
	if _stage != null:
		_stage.visible = false

func _reset_scene1_state() -> void:
	_pan_active = false
	_pan_hi = [40, 24, 80]
	_pan_lo = [0, 0, 0]
	_bg_vofs = [40, 24, 80, 0]
	_drops = []
	_sparkles = []
	_sparkle_task = {"active": false, "timer": 0, "timer_steps": 0, "delay": 0, "state": 0, "num": 0}
	_flygon = {"alive": false, "state": 0, "x": 120, "y": 160, "x2": 0, "y2": 0, "scale": 128, "rot": 0, "pos": 0, "timer": 0, "visible": false, "priority": 0}

func _enter_logo_phase() -> void:
	_phase = PHASE_LOGO
	_phase_frames = 0
	_fade_color = Color(0, 0, 0)
	_fade_alpha = 1.0
	_palette_stage = -1
	_apply_palette_stage(GF_COLOR_CHANGES)
	if _copyright_rect != null:
		_copyright_rect.visible = false
	if _scene_bg != null:
		_scene_bg.visible = true
	if _stage != null:
		_stage.visible = true
	_reset_scene1_state()
	# Task_Scene1_Load：先创建大水滴（此时中心在画面右上角外侧，等待第 76 帧开始下滑）
	_create_drop(DROP_BIG[0], DROP_BIG[1], DROP_BIG[2], DROP_BIG[3], DROP_BIG[4], bool(DROP_BIG[5]))
	# 重置字母精灵（delay / state / 缩放）
	for i in _letters.size():
		var s: Dictionary = _letters[i] as Dictionary
		s["state"] = 0
		s["timer"] = int(GF_LETTER_DELAY[i])
		s["color_delay"] = 0
		s["letter_x"] = 0
		s["x2"] = 0
		s["destroyed"] = false
		s["anim_scale"] = 128.0
		_set_affine(s, "small")
		var tr: TextureRect = s["node"] as TextureRect
		tr.visible = false
		tr.position.x = GF_LOGO_CENTER_X + float(s["x_off"]) - GF_LETTER_SIZE * 0.5
		tr.scale = Vector2(2.0, 2.0)
	# 徽标：初始不可见但先跑 GrowAndShrink（与 CreateGameFreakLogoSprites 一致）
	_emblem["state"] = 0
	_emblem["anim_scale"] = 256.0
	_set_affine(_emblem, "grow_shrink")
	_emblem_rect.visible = false
	_emblem_rect.scale = Vector2(1.0, 1.0)
	if _music_player != null and _music_enabled and not _music_player.playing:
		_music_player.play()

func _begin_out(out_to_title: bool = false) -> void:
	if _phase == PHASE_OUT:
		return
	_out_from_phase = _phase
	_phase = PHASE_OUT
	_out_to_title = out_to_title
	_out_elapsed = 0
	_starting_out = true
	_fade_color = Color(1, 1, 1)
	_fade_alpha = 0.0
	finished.emit()

func _tick() -> void:
	match _phase:
		PHASE_COPYRIGHT:
			_tick_copyright()
		PHASE_LOGO:
			_tick_logo()
		PHASE_OUT:
			_tick_out()
		PHASE_SCENE2:
			_tick_scene2()
		PHASE_SCENE3:
			_tick_scene3()

func _tick_copyright() -> void:
	if _phase_frames >= COPYRIGHT_TOTAL_FRAMES - 1:
		_enter_logo_phase()
		return
	_phase_frames += 1

func _tick_logo() -> void:
	var f := _phase_frames
	if f >= SCENE1_FADE_OUT_FRAME:
		# TIMER_END_SCENE_1（1007）之后：BeginNormalPaletteFade(0 → 16, RGB_WHITE)
		_begin_out()
		return
	# 字母回调
	for i in _letters.size():
		_tick_letter(_letters[i] as Dictionary, f)
	# 徽标回调
	match int(_emblem["state"]):
		0:
			if f == GF_LOGO_APPEAR_FRAME:
				_emblem_rect.visible = true
				_emblem["state"] = 1
		1:
			if f == GF_LOGO_DISAPPEAR_FRAME:
				_set_affine(_emblem, "grow_medium")
				_emblem["state"] = 2
		2:
			if bool(_emblem["anim_ended"]):
				_emblem["state"] = 3
				_emblem_rect.visible = false
	# 仿射动画推进（回调之后）
	for i in _letters.size():
		var s: Dictionary = _letters[i] as Dictionary
		if not bool(s["destroyed"]):
			_tick_affine(s)
	_tick_affine(_emblem)

	# ---- Scene 1 后半：任务触发（Task_Scene1_WaterDrops / Task_CreateSparkles / PanUp）----
	if f == BIG_DROP_START_FRAME and _drops.size() > 0:
		((_drops[0] as Dictionary)["data"] as Array)[0] = 1  # 大水滴开始沿叶片下滑
	if f == BIG_DROP_FALLS_FRAME and _drops.size() > 0:
		((_drops[0] as Dictionary)["data"] as Array)[0] = 2  # 大水滴从叶尖坠落
	if f == SMALL_DROP_1_FRAME:
		_create_drop(DROP_SMALL_1[0], DROP_SMALL_1[1], DROP_SMALL_1[2], DROP_SMALL_1[3], DROP_SMALL_1[4], bool(DROP_SMALL_1[5]))
	if f == SMALL_DROP_2_FRAME:
		_create_drop(DROP_SMALL_2[0], DROP_SMALL_2[1], DROP_SMALL_2[2], DROP_SMALL_2[3], DROP_SMALL_2[4], bool(DROP_SMALL_2[5]))
	if f == SPARKLES_FRAME:
		_sparkle_task = {"active": true, "timer": 0, "timer_steps": 0, "delay": 0, "state": 0, "num": 0}
	if f == FLYGON_FRAME:
		_create_flygon()
	if f >= PAN_START_FRAME and f <= PAN_END_FRAME:
		_pan_active = true
		_tick_pan()

	# 精灵回调（水滴 / 闪光 / 剪影）
	_tick_drops()
	_tick_sparkles()
	if f >= FLYGON_FRAME:
		_tick_flygon()
	_phase_frames += 1

func _tick_out() -> void:
	_out_elapsed += 1
	if _out_elapsed < FADE_OUT_FRAMES + OUT_HOLD_FRAMES or _scene_switch_scheduled:
		return
	if _out_to_title:
		# 用户跳过 / 最终结束：白幕结束后切换标题场景
		_scene_switch_scheduled = true
		if _music_player != null:
			_music_player.stop()
		if change_scene_on_start:
			get_tree().change_scene_to_file(TITLE_SCENE)
	else:
		# Scene 1 → Scene 2（原版 TIMER_START_SCENE_2 之后）
		_enter_scene2()

func _tick_letter(s: Dictionary, f: int) -> void:
	var st := int(s["state"])
	if st == 0:
		var timer := int(s["timer"])
		if timer > 0:
			s["timer"] = timer - 1
		else:
			var tr: TextureRect = s["node"] as TextureRect
			tr.visible = true
			_set_affine(s, "grow_shrink")
			s["state"] = 1
	elif st == 1:
		if f == GF_LOGO_LETTERS_COLOR_FRAME:
			s["state"] = 2
			s["timer"] = GF_COLOR_CHANGES
			s["color_delay"] = 2
	elif st == 2:
		var cd := int(s["color_delay"])
		if cd == 0:
			s["color_delay"] = 2
			var t2 := int(s["timer"])
			_apply_palette_stage(t2)
			if t2 != 0:
				s["timer"] = t2 - 1
			else:
				s["state"] = 3
		else:
			s["color_delay"] = cd - 1
	elif st == 3:
		var cd3 := int(s["color_delay"])
		if cd3 != 0:
			s["color_delay"] = cd3 - 1
		else:
			s["color_delay"] = 2
			var t3 := int(s["timer"])
			if t3 <= GF_COLOR_CHANGES:
				_apply_palette_stage(t3)
				s["timer"] = t3 + 1
			else:
				s["state"] = 4
	elif st == 4:
		if f == GF_LOGO_DISAPPEAR_FRAME:
			_set_affine(s, "grow_big")
			s["state"] = 5
	elif st == 5:
		# 字母向外扩散并随 GrowBig 缩小
		var lx := float(s["letter_x"]) + float(s["move_speed"])
		s["letter_x"] = lx
		var x2 := (int(lx) & 0xFF00) >> 8
		if int(s["index"]) < 4:
			x2 = -x2
		s["x2"] = x2
		if bool(s["anim_ended"]):
			s["state"] = 6
			s["destroyed"] = true
			var tr6: TextureRect = s["node"] as TextureRect
			tr6.visible = false

# ---------------------------------------------------------------------------
# Scene 2：主角骑行 / 野生宝可梦跟随（src/intro.c Task_Scene2_* + intro_credits_graphics.c）
# ---------------------------------------------------------------------------

func _s2_new(kind: String, x: float, y: float, sub: int) -> Dictionary:
	var sp := {
		"kind": kind, "x": x, "y": y, "x2": 0, "y2": 0,
		"sub": sub, "state": 0, "alive": true, "visible": true,
		"anim": "", "anim_t": 0, "anim_ended": false, "frame": 0,
		"tree_anim": 0, "hflip": false,
	}
	_s2_sprites.append(sp)
	return sp

func _s2_set_anim(sp: Dictionary, anim_name: String) -> void:
	if str(sp.get("anim", "")) == anim_name:
		return
	sp["anim"] = anim_name
	sp["anim_t"] = 0
	sp["anim_ended"] = false

func _s2_tick_anim(sp: Dictionary) -> void:
	if not bool(sp["alive"]):
		return
	var anim := str(sp["anim"])
	var t := int(sp["anim_t"])
	match anim:
		"fast":
			sp["frame"] = [0, 64, 128, 192][(t / 4) % 4]
		"bike":
			sp["frame"] = [0, 32, 64, 96][(t / 8) % 4]
		"volbeat":
			sp["frame"] = [0, 16][(t / 2) % 2]
		"manectric":
			sp["frame"] = [0, 64, 128, 192][(t / 4) % 4]
		"walk":
			sp["frame"] = [0, 16, 32, 16][(t / 5) % 4]
		"run":
			sp["frame"] = [0, 16, 32, 16][(t / 3) % 4]
		"trip":
			if t < 4:
				sp["frame"] = 48
			elif t < 10:
				sp["frame"] = 64
			else:
				sp["frame"] = 80
				sp["anim_ended"] = true
		_:
			pass
	sp["anim_t"] = t + 1

func _s2_rand() -> int:
	_s2_rng = (int(_s2_rng) * 1103515245 + 12345) & 0x7FFFFFFF
	return (int(_s2_rng) >> 16) & 0x7FFF

func _enter_scene2() -> void:
	_phase = PHASE_SCENE2
	_s2_frame = S2_START_FRAME
	_s2_bg_frozen = false
	_s2_fade_started = false
	_s2_flygon_timer = 0
	_s2_flygon_yoff = 0
	_s2_rng = 1
	_out_elapsed = 0
	_out_to_title = false
	# CreateBicycleBgAnimationTask(1, 0x4000, 0x400, 0x10)：BG1/BG2/BG3 的 16.16 位置（高/低位）
	_s2_bg = {"hi": [0, 0, 8], "lo": [0, 0, 0]}
	_s2_sprites = []
	_s2_player = _s2_new("player", 272.0, 100.0, 2)
	_s2_bike = _s2_new("bicycle", 272.0, 108.0, 3)
	_s2_manectric = _s2_new("manectric", 272.0, 128.0, 0)
	_s2_torchic = _s2_new("torchic", 288.0, 110.0, 1)
	_s2_volbeat = _s2_new("volbeat", 272.0, 80.0, 4)
	_s2_flygon2 = _s2_new("flygon", -96.0, 60.0, 5)
	_s2_set_anim(_s2_player, "fast")
	_s2_set_anim(_s2_bike, "bike")
	_s2_set_anim(_s2_manectric, "manectric")
	_s2_set_anim(_s2_torchic, "walk")
	_s2_set_anim(_s2_volbeat, "volbeat")
	_s2_trees = []
	for t_v in S2_TREE_SPRITES:
		var t_arr: Array = t_v as Array
		var tr := _s2_new("tree", float(int(t_arr[1])), 88.0, 100 + int(t_arr[0]))
		tr["tree_anim"] = int(t_arr[0])
		tr["xoff"] = int(t_arr[2])
		tr["xpos"] = 0
		tr["x"] = float(int(t_arr[1]))
		_s2_trees.append(tr)
	if _stage != null:
		_stage.visible = true

func _tick_scene2() -> void:
	var f := _s2_frame
	if f > S2_START_SCENE_3:
		_enter_scene3()
		return
	if f == S2_TORCHIC_EXIT:
		_s2_bg_frozen = true
	if f > S2_END_SCENE_2:
		_s2_fade_started = true
	# Task_Scene2_BikeRide：按 TIMER 切换玩家 / 飞龙状态
	if f == S2_PLAYER_DRIFT_BACK:
		_s2_player["state"] = 1
	if f == S2_PLAYER_MOVE_FORWARD:
		_s2_player["state"] = 0
	if f == S2_FLYGON_ENTER:
		_s2_flygon2["state"] = 1
	if f == S2_PLAYER_MOVE_BACKWARD:
		_s2_player["state"] = 2
	if f == S2_PLAYER_HOLD_POSITION:
		_s2_player["state"] = 3
	if f == S2_PLAYER_EXIT:
		_s2_player["state"] = 4
	# 飞龙上下浮动偏移
	_s2_flygon_yoff = _sin_q((_s2_flygon_timer >> 2) & 0x7F, 48)
	if _s2_flygon_timer < 512:
		_s2_flygon_timer += 1
	# 背景滚动任务（冻结点后停止）
	if not _s2_bg_frozen:
		_s2_tick_bg_scroll()
	# 精灵回调（AnimateSprites 顺序）
	_s2_tick_player(f)
	# 自行车跟随玩家（SpriteCB_Bicycle）
	_s2_bike["x"] = _s2_player["x"]
	_s2_bike["y"] = float(_s2_player["y"]) + 8.0
	_s2_bike["x2"] = _s2_player["x2"]
	_s2_bike["y2"] = _s2_player["y2"]
	_s2_tick_manectric(f)
	_s2_tick_torchic(f)
	_s2_tick_volbeat()
	_s2_tick_flygon2()
	_s2_tick_trees()
	for sp_v in _s2_sprites:
		_s2_tick_anim(sp_v as Dictionary)
	_s2_frame += 1

func _s2_tick_bg_scroll() -> void:
	var speeds := [S2_BG1_SPEED, S2_BG2_SPEED, S2_BG3_SPEED]
	var hi: Array = _s2_bg["hi"]
	var lo: Array = _s2_bg["lo"]
	for i in 3:
		var offset: int = (int(hi[i]) << 16) + (int(lo[i]) & 0xFFFF)
		offset -= (int(speeds[i]) & 0xFFFF) << 4
		hi[i] = int(floor(float(offset) / 65536.0))
		lo[i] = offset & 0xFFFF
	_s2_bg["hi"] = hi
	_s2_bg["lo"] = lo

func _s2_tick_player(f: int) -> void:
	var sp := _s2_player
	var x := float(sp["x"])
	match int(sp["state"]):
		0:
			_s2_set_anim(sp, "fast")
			x -= 1.0
		1:
			_s2_set_anim(sp, "fast")
			if f & 7:
				sp["x"] = x
				return
			x += 1.0
		2:
			if x <= 120.0 or (f & 7):
				x += 1.0
		3:
			pass
		4:
			if x > -32.0:
				x -= 2.0
	sp["x"] = x
	if f & 7:
		return
	if int(sp["y2"]) != 0:
		sp["y2"] = 0
	else:
		var r := _s2_rand() & 3
		if r == 0:
			sp["y2"] = -1
		elif r == 1:
			sp["y2"] = 1
		else:
			sp["y2"] = 0

func _s2_tick_manectric(f: int) -> void:
	var sp := _s2_manectric
	if not bool(sp["alive"]):
		return
	match int(sp["state"]):
		0:
			if f == S2_MANECTRIC_ENTER:
				sp["state"] = 1
		1:
			sp["x"] = float(sp["x"]) - 2.0
			if f != S2_MANECTRIC_RUN_CIRCULAR:
				return
			sp["y"] = float(sp["y"]) - 12.0
			sp["sin_idx"] = 0x80
			sp["cos_idx"] = 0
			sp["state"] = 2
			_s2_manectric_circle(sp)
		2:
			_s2_manectric_circle(sp)

func _s2_manectric_circle(sp: Dictionary) -> void:
	var x := float(sp["x"])
	var x2 := int(sp["x2"])
	if x + float(x2) <= -32.0:
		sp["alive"] = false
		return
	var sin_idx := int(sp.get("sin_idx", 0))
	var cos_idx := int(sp.get("cos_idx", 0))
	if (sin_idx & 0xFF) < 64:
		x2 = _sin_q(sin_idx, 16)
	else:
		if (sin_idx & 0xFF) == 64:
			x -= 48.0
		x2 = _sin_q(sin_idx, 64)
	sin_idx += 1
	sp["y2"] = _cos_q(cos_idx, 12)
	cos_idx += 1
	sp["x"] = x
	sp["x2"] = x2
	sp["sin_idx"] = sin_idx
	sp["cos_idx"] = cos_idx

func _s2_tick_torchic(f: int) -> void:
	var sp := _s2_torchic
	var x := float(sp["x"])
	var mt := int(sp.get("move_timer", 0))
	match int(sp["state"]):
		0:
			if f == S2_TORCHIC_ENTER:
				_s2_set_anim(sp, "run")
				sp["state"] = 1
		1:
			if f == S2_PLAYER_HOLD_POSITION:
				_s2_set_anim(sp, "walk")
				sp["state"] = 2
			else:
				mt += 64
				if mt & 0xFF00:
					x -= 1.0
					mt &= 0xFF
		2:
			if f != S2_TORCHIC_SPEED_UP:
				mt += 32
				if mt & 0xFF00:
					x += 1.0
					mt &= 0xFF
			else:
				_s2_set_anim(sp, "run")
				sp["state"] = 3
				sp["delay"] = 80
		3:
			sp["delay"] = int(sp.get("delay", 0)) - 1
			if int(sp["delay"]) != 0:
				mt += 64
				if mt & 0xFF00:
					x -= 1.0
					mt &= 0xFF
			else:
				_s2_set_anim(sp, "trip")
				sp["state"] = 4
		4:
			if bool(sp["anim_ended"]):
				x += 4.0
			if x > 336.0:
				_s2_set_anim(sp, "run")
				sp["state"] = 5
		5:
			if f >= S2_TORCHIC_EXIT:
				x -= 2.0
	sp["x"] = x
	sp["move_timer"] = mt

func _s2_tick_volbeat() -> void:
	var sp := _s2_volbeat
	if not bool(sp["alive"]):
		return
	sp["cos_idx"] = int(sp.get("cos_idx", 0)) + 4
	var x := float(sp["x"])
	var y := float(sp["y"])
	match int(sp["state"]):
		0:
			sp["delay"] = int(sp.get("delay", 0)) + 1
			if int(sp["delay"]) < 180:
				return
			sp["state"] = 1
			x -= 4.0
			if x == 60.0:
				sp["state"] = 8
				sp["delay"] = 20
				sp["next_state"] = 2
		1:
			x -= 4.0
			if x == 60.0:
				sp["state"] = 8
				sp["delay"] = 20
				sp["next_state"] = 2
		2:
			x += 8.0
			y -= 2.0
			if x == 124.0:
				sp["state"] = 8
				sp["delay"] = 20
				sp["next_state"] = 3
		3:
			y += 4.0
			if y == 80.0:
				sp["state"] = 8
				sp["delay"] = 10
				sp["next_state"] = 4
		4:
			x -= 8.0
			y -= 2.0
			if x == 60.0:
				sp["state"] = 8
				sp["delay"] = 10
				sp["next_state"] = 5
		5:
			x += 60.0
			sp["sin_x"] = 0xC0
			sp["sin_y"] = 0x80
			sp["loops"] = 3
			sp["state"] = 6
			_s2_volbeat_fig8(sp, x)
			x = float(sp["x"])
		6:
			_s2_volbeat_fig8(sp, x)
			x = float(sp["x"])
		7:
			x -= 2.0
			sp["y2"] = _sin_q(int(sp.get("sin_y", 0)), 0x14)
			sp["sin_y"] = (int(sp.get("sin_y", 0)) + 4) & 0xFFFF
			if x < -16.0:
				sp["alive"] = false
		8:
			sp["y2"] = _cos_q(int(sp.get("cos_idx", 0)), 2)
			sp["delay"] = int(sp.get("delay", 0)) - 1
			if int(sp["delay"]) == 0:
				sp["state"] = int(sp.get("next_state", 0))
	sp["x"] = x
	sp["y"] = y

func _s2_volbeat_fig8(sp: Dictionary, cur_x: float) -> void:
	var sin_x := int(sp.get("sin_x", 0))
	var sin_y := int(sp.get("sin_y", 0))
	sp["x2"] = _sin_q(sin_x, 0x3C)
	sp["y2"] = _sin_q(sin_y, 0x14)
	sin_x = (sin_x + 2) & 0xFFFF
	sin_y = (sin_y + 4) & 0xFFFF
	sp["sin_x"] = sin_x
	sp["sin_y"] = sin_y
	if (sin_x & 0xFF) == 64:
		sp["hflip"] = false
		var loops := int(sp.get("loops", 0)) - 1
		sp["loops"] = loops
		if loops == 0:
			sp["x"] = cur_x + float(int(sp["x2"]))
			sp["x2"] = 0
			sp["state"] = 7

func _s2_tick_flygon2() -> void:
	var sp := _s2_flygon2
	var x := float(sp["x"])
	var x2 := int(sp["x2"])
	match int(sp["state"]):
		0:
			pass
		1:
			if float(x2) + x < float(GBA_WIDTH + 64):
				x2 += 8
			else:
				sp["state"] = 2
		2:
			if float(x2) + x > 120.0:
				x2 -= 1
			else:
				sp["state"] = 3
		3:
			if x2 > 0:
				x2 -= 2
	sp["x2"] = x2
	sp["y2"] = _sin_q(int(sp.get("sin_idx", 0)), 8) - _s2_flygon_yoff
	sp["sin_idx"] = (int(sp.get("sin_idx", 0)) + 4) & 0xFFFF

func _s2_tick_trees() -> void:
	for tr_v in _s2_trees:
		var tr: Dictionary = tr_v as Dictionary
		var x := float(tr["x"])
		var xpos := int(tr.get("xpos", 0))
		# SpriteCB_MovingScenery: x = ((x<<16) | xPos) + xOff
		var xf: int = (int(floor(x)) << 16) | xpos
		xf += int(tr["xoff"])
		x = float(int(floor(float(xf) / 65536.0)))
		xpos = xf & 0xFFFF
		if x > 255.0:
			x = -32.0
		tr["x"] = x
		tr["xpos"] = xpos

# ---------------------------------------------------------------------------
# Scene 3：精灵球转场 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座
# （pokeemerald src/intro.c Task_Scene3_* / Task_RayquazaAttack / SpriteCB_*）
# ---------------------------------------------------------------------------

func _s3_pal_color(byte_off: int) -> Color:
	var idx := int(byte_off) / 2
	if idx >= 0 and idx < _s3_bg_pal.size():
		return _s3_bg_pal[idx] as Color
	return Color(0, 0, 0)

func _s3_pal_entry(index: int) -> Color:
	if index >= 0 and index < _s3_bg_pal.size():
		return _s3_bg_pal[index] as Color
	return Color(0, 0, 0)

# 原版 BeginNormalPaletteFade / UpdateNormalPaletteFade 语义：
# - 若当前淡入淡出仍在进行则忽略新的请求；
# - 每帧 UpdatePaletteFade 一次（开始当帧 BeginNormalPaletteFade 内先调用一次，帧末再调用一次）；
# - objPaletteToggle 在 BG / OBJ 两半之间交替，每两次调用 y 才步进 2；
# - delay 只消耗在 toggle==0 的调用上，因此每步实际间隔 delay+2 帧；
# - y 达到 target 后还需 5 次调用把 active 清掉。
func _s3_start_fade(color: Color, start_y: int, target_y: int, delay: int = 0, clip: bool = true, affects_obj: bool = true) -> void:
	if _s3_fade_active():
		return
	_s3_fade = {
		"active": true, "y": start_y, "target": target_y,
		"delay": delay, "delay_c": delay,
		"toggle": false, "finishing": false, "finish_c": 0,
		"color": color, "clip": clip, "obj": affects_obj,
	}
	_s3_fade_update()

func _s3_tick_fade() -> void:
	_s3_fade_update()

func _s3_fade_update() -> void:
	if _s3_fade.is_empty() or not bool(_s3_fade.get("active", false)):
		return
	if bool(_s3_fade.get("finishing", false)):
		var fc := int(_s3_fade.get("finish_c", 0))
		if fc == 4:
			_s3_fade["active"] = false
			_s3_fade["finishing"] = false
			_s3_fade["finish_c"] = 0
		else:
			_s3_fade["finish_c"] = fc + 1
		return
	if not bool(_s3_fade.get("toggle", false)):
		var dc := int(_s3_fade.get("delay_c", 0))
		if dc < int(_s3_fade.get("delay", 0)):
			_s3_fade["delay_c"] = dc + 1
			return
		_s3_fade["delay_c"] = 0
	_s3_fade["toggle"] = not bool(_s3_fade.get("toggle", false))
	if not bool(_s3_fade.get("toggle", false)):
		var y := int(_s3_fade.get("y", 0))
		var tgt := int(_s3_fade.get("target", 0))
		if y == tgt:
			_s3_fade["finishing"] = true
			_s3_fade["finish_c"] = 0
		else:
			if y < tgt:
				y = mini(y + 2, tgt)
			else:
				y = maxi(y - 2, tgt)
			_s3_fade["y"] = y

func _s3_fade_active() -> bool:
	return not _s3_fade.is_empty() and bool(_s3_fade.get("active", false))

# GBA BlendPalette（5bit 精度）的 8bit 近似：unfaded + ((target - unfaded) * coeff) >> 4
func _s3_blend_toward(src: Color, dst: Color, coeff: int) -> Color:
	var r := int(round(src.r * 255.0)) + ((int(round(dst.r * 255.0)) - int(round(src.r * 255.0))) * coeff >> 4)
	var g := int(round(src.g * 255.0)) + ((int(round(dst.g * 255.0)) - int(round(src.g * 255.0))) * coeff >> 4)
	var b := int(round(src.b * 255.0)) + ((int(round(dst.b * 255.0)) - int(round(src.b * 255.0))) * coeff >> 4)
	return Color8(clampi(r, 0, 255), clampi(g, 0, 255), clampi(b, 0, 255))

func _s3_init_wave(horizontal: bool) -> void:
	_s3_wave = {"active": true, "offset": 0, "frames_until": 1, "delay": 1, "horizontal": horizontal}

func _s3_tick_wave() -> void:
	if not bool(_s3_wave.get("active", false)):
		return
	if int(_s3_wave["frames_until"]) != 0:
		_s3_wave["frames_until"] = int(_s3_wave["frames_until"]) - 1
	else:
		_s3_wave["frames_until"] = int(_s3_wave["delay"])
		_s3_wave["offset"] = (int(_s3_wave["offset"]) + 1) % 64

func _s3_wave_offset(y: int) -> int:
	if not bool(_s3_wave.get("active", false)):
		return 0
	var k := int(_s3_wave["offset"]) + y
	var theta := (k * 4) & 0xFF
	return _cdiv(4 * _sine(theta), 256)

func _enter_scene3() -> void:
	_phase = PHASE_SCENE3
	_s3_frame = 1
	_s3_stage = "pokeball"
	_s3_task = "spin"
	_s3_win_pos = 0
	_s3_pan = {"x": 120, "y": 80, "zoom": 0}
	_s3_pb = {"alpha": 0, "zoom_div": 0, "zoom_speed": 0}
	_s3_gr = {}
	_s3_rocks = []
	_s3_ky = {}
	_s3_bubbles = []
	_s3_cl = {}
	_s3_lt = {}
	_s3_bolts = []
	_s3_rq = {}
	_s3_orb = {}
	_s3_wave = {"active": false, "offset": 0, "frames_until": 1, "delay": 1, "horizontal": true}
	_s3_sky_color = Color8(9, 10, 10)
	_s3_bank5 = []
	# Task_Scene3_Load：BeginNormalPaletteFade(PALETTES_ALL, 0, 16, 0, WHITE)
	_s3_start_fade(Color(1, 1, 1), 16, 0, 0, false, true)
	if _stage != null:
		_stage.visible = true
		_stage.queue_redraw()

func _tick_scene3() -> void:
	var g := _s3_frame
	_tick_s3_task(g)
	_s3_tick_sprites()
	_s3_tick_wave()
	_s3_tick_fade()
	_s3_frame += 1

func _tick_s3_task(g: int) -> void:
	match _s3_task:
		"spin":
			_s3_task_spin(g)
		"wait_groudon":
			if g > S3_START_LEGENDARIES:
				_s3_task = "load_groudon"
		"load_groudon":
			if not _s3_fade_active():
				_s3_setup_groudon()
				_s3_task = "init_groudon_bg"
		"init_groudon_bg":
			_s3_init_groudon_bg()
			_s3_task = "narrow_window"
		"narrow_window":
			if _s3_win_pos != S3_NARROW_HEIGHT:
				_s3_win_pos += 4
				_s3_gr["win_pos"] = _s3_win_pos
			else:
				_s3_win_pos = S3_NARROW_HEIGHT
				_s3_gr["win_pos"] = _s3_win_pos
				_s3_task = "end_narrow_window"
		"end_narrow_window":
			_s3_task = "start_groudon"
		"start_groudon":
			_s3_gr["state"] = 0
			_s3_task = "groudon"
			_s3_init_wave(true)
		"groudon":
			_s3_task_groudon()
		"load_kyogre":
			_s3_setup_kyogre()
		"kyogre":
			_s3_task_kyogre()
		"load_clouds1":
			_s3_setup_clouds1()
		"load_clouds2":
			_s3_task = "init_clouds"
		"init_clouds":
			_s3_cl["state"] = 0
			_s3_cl["cloud_pos"] = 16
			_s3_cl["draw_hofs"] = 0
			_s3_task = "clouds"
		"clouds":
			_s3_task_clouds()
		"load_lightning":
			_s3_setup_lightning()
		"lightning":
			_s3_task_lightning()
		"load_rayquaza_attack":
			_s3_setup_rayquaza_attack()
		"rayquaza":
			_s3_task_rayquaza()
		"done":
			pass

func _s3_task_spin(g: int) -> void:
	var pb := _s3_pb
	pb["alpha"] = int(pb["alpha"]) + 0x400
	if int(pb["zoom_div"]) <= 0x6BF:
		pb["zoom_div"] = int(pb["zoom_div"]) + int(pb["zoom_speed"])
		pb["zoom_speed"] = int(pb["zoom_speed"]) + 2
	else:
		_s3_task = "wait_groudon"
	var div := int(pb["zoom_div"])
	var zoom := 0 if div == 0 else int(65536 / div)
	_s3_pan = {"x": 120, "y": 80, "zoom": zoom, "alpha": int(pb["alpha"]) & 0xFFFF}
	if g == S3_POKEBALL_FADE:
		# BeginNormalPaletteFade(PALETTES_ALL, 0, 0, 16, RGB_WHITEALPHA)
		_s3_start_fade(Color(1, 1, 1), 0, 16, 0, false, true)

func _s3_setup_groudon() -> void:
	_s3_rocks = []
	_s3_bubbles = []
	_s3_bolts = []

func _s3_init_groudon_bg() -> void:
	_s3_stage = "groudon"
	_s3_gr = {
		"state": 0, "screen_x": -96, "screen_y": -175, "zoom": 0x100,
		"y_shake": 0, "timer": 0, "delay": 0, "trig_idx": 0, "pal_idx": 0,
		"win_pos": _s3_win_pos, "glow_color": _s3_pal_entry(31),
	}
	_s3_pan = {"x": -96, "y": -175, "zoom": 0x100}
	# BeginNormalPaletteFade(PALETTES_ALL, 0, 16, 0, RGB_WHITEALPHA)
	_s3_start_fade(Color(1, 1, 1), 16, 0, 0, false, true)

func _s3_create_rocks() -> void:
	_s3_rocks = []
	for i in S3_ROCK_DATA.size():
		var rd: Array = S3_ROCK_DATA[i] as Array
		_s3_rocks.append({
			"x": float(int(rd[0])), "y": 160.0, "x2": 0, "y2": 0,
			"state": 0, "speed": 0, "timer": 0, "rock_id": i,
			"rock_anim": int(rd[1]), "rock_speed": int(rd[2]),
		})

func _s3_task_groudon() -> void:
	var gr := _s3_gr
	gr["timer"] = int(gr["timer"]) + 1
	var st := int(gr["state"])
	if st >= 1 and st <= 7 and int(gr["timer"]) % 2 == 0:
		gr["y_shake"] = int(gr["y_shake"]) ^ 3
	_s3_pan = {
		"x": int(gr["screen_x"]),
		"y": int(gr["screen_y"]) + int(gr["y_shake"]),
		"zoom": int(gr["zoom"]),
	}
	match st:
		0:
			var sx := int(gr["screen_x"]) + 16
			gr["screen_x"] = sx
			if sx == 160:
				gr["state"] = 1
				gr["delay"] = 2
				gr["pal_idx"] = 0x1E2
				_s3_create_rocks()
		1:
			var d1 := int(gr["delay"]) - 1
			gr["delay"] = d1
			if d1 == 0:
				gr["delay"] = 2
				var pi1 := int(gr["pal_idx"])
				gr["glow_color"] = _s3_pal_color(pi1)
				pi1 += 2
				gr["pal_idx"] = pi1
				if pi1 == 0x1EC:
					gr["state"] = 2
		2:
			var d2 := int(gr["delay"]) - 1
			gr["delay"] = d2
			if d2 == 0:
				gr["delay"] = 2
				gr["state"] = 3
		3:
			var d3 := int(gr["delay"]) - 1
			gr["delay"] = d3
			if d3 == 0:
				gr["delay"] = 2
				var pi3 := int(gr["pal_idx"])
				gr["glow_color"] = _s3_pal_color(pi3)
				pi3 -= 2
				gr["pal_idx"] = pi3
				if pi3 == 0x1E0:
					gr["delay"] = 8
					gr["state"] = 4
		4:
			var d4 := int(gr["delay"]) - 1
			gr["delay"] = d4
			if d4 == 0:
				gr["screen_x"] = -96
				gr["screen_y"] = 169
				gr["delay"] = 3
				gr["state"] = 5
		5:
			var d5 := int(gr["delay"]) - 1
			gr["delay"] = d5
			if d5 == 0:
				gr["screen_x"] = 80
				gr["screen_y"] = 41
				gr["delay"] = 16
				gr["state"] = 6
		6:
			var d6 := int(gr["delay"]) - 1
			gr["delay"] = d6
			if d6 == 0:
				gr["screen_x"] = 80
				gr["screen_y"] = 40
				gr["state"] = 7
		7:
			var sx7 := int(gr["screen_x"]) + 4
			var sy7 := int(gr["screen_y"]) + 4
			gr["screen_x"] = sx7
			gr["screen_y"] = sy7
			var ti7 := int(gr["trig_idx"]) + 0x666
			gr["trig_idx"] = ti7
			gr["zoom"] = _sin_q((ti7 & 0xFF00) >> 8, 64) + 256
			if sx7 == 120:
				_s3_start_fade(Color(1, 1, 1), 0, 16, 3, true, true)
				gr["zoom"] = 256
				gr["y_shake"] = 0
				gr["state"] = 8
		8:
			if int(gr["zoom"]) != 0:
				gr["zoom"] = int(gr["zoom"]) - 8
			else:
				gr["state"] = 9
		9:
			if not _s3_fade_active():
				_s3_task = "load_kyogre"
				_s3_wave["active"] = false

func _s3_setup_kyogre() -> void:
	_s3_stage = "kyogre"
	_s3_rocks = []
	_s3_bubbles = []
	_s3_ky = {
		"state": 0, "screen_x": 336, "screen_y": 80, "zoom": 256,
		"delay": 16, "trig_idx": 0, "pal_idx": 1,
		"glow_color": _s3_pal_entry(47),
	}
	_s3_pan = {"x": 336, "y": 80, "zoom": 256}
	# BeginNormalPaletteFade(PALETTES_ALL & ~1, 0, 16, 0, WHITE)
	_s3_start_fade(Color(1, 1, 1), 16, 0, 0, true, true)
	_s3_init_wave(false)
	_s3_task = "kyogre"

func _s3_create_bubbles(set_index: int, count: int) -> void:
	# set_index 0 = body (entries 0..5), 1 = fins (entries 6..11)
	for i in count:
		var bi := i if set_index == 0 else i + 6
		var bd: Array = S3_BUBBLE_DATA[bi] as Array
		var entry_delay: int = int(bd[2])
		if set_index == 1 and not _s3_bugfix_bubbles:
			# 非 BUGFIX 版本：鳍气泡误用第一组延迟
			entry_delay = int((S3_BUBBLE_DATA[i] as Array)[2])
		_s3_bubbles.append({
			"x": float(int(bd[0])), "y": float(int(bd[1])),
			"x2": 0, "y2": 0, "base_y": 0, "sin_idx": 0,
			"delay": entry_delay, "state": 0, "alive": true, "visible": false,
			"anim_t": 0, "frame": 0, "anim_ended": false, "anim_started": false,
		})

const _s3_bugfix_bubbles := false

func _s3_task_kyogre() -> void:
	var ky := _s3_ky
	_s3_pan = {"x": int(ky["screen_x"]), "y": int(ky["screen_y"]), "zoom": int(ky["zoom"])}
	var st := int(ky["state"])
	match st:
		0:
			var d0 := int(ky["delay"]) - 1
			ky["delay"] = d0
			if d0 == 0:
				ky["state"] = 1
				_s3_kyogre_state1(ky)
		1:
			_s3_kyogre_state1(ky)
		2:
			var d2 := int(ky["delay"]) - 1
			ky["delay"] = d2
			if d2 == 0:
				ky["screen_x"] = int(ky["screen_x"]) + 256
				ky["screen_y"] = int(ky["screen_y"]) - 258
				ky["delay"] = 8
				ky["state"] = 3
				_s3_create_bubbles(0, 6)
				_s3_create_bubbles(1, 6)
		3:
			var d3 := int(ky["delay"]) - 1
			ky["delay"] = d3
			if d3 == 0:
				ky["screen_x"] = int(ky["screen_x"]) - 256
				ky["screen_y"] = int(ky["screen_y"]) + 258
				ky["delay"] = 8
				ky["state"] = 4
		4:
			var d4 := int(ky["delay"]) - 1
			ky["delay"] = d4
			if d4 == 0:
				ky["screen_y"] = int(ky["screen_y"]) - 252
				ky["delay"] = 8
				ky["state"] = 5
		5:
			var d5 := int(ky["delay"]) - 1
			ky["delay"] = d5
			if d5 == 0:
				ky["screen_y"] = int(ky["screen_y"]) + 252
				if int(ky["pal_idx"]) != 0:
					ky["delay"] = 12
					ky["pal_idx"] = int(ky["pal_idx"]) - 1
					ky["state"] = 2
				else:
					ky["delay"] = 1
					ky["state"] = 6
		6:
			var d6 := int(ky["delay"]) - 1
			ky["delay"] = d6
			if d6 == 0:
				ky["delay"] = 4
				ky["pal_idx"] = 0x1EA
				ky["state"] = 7
		7:
			var d7 := int(ky["delay"]) - 1
			ky["delay"] = d7
			if d7 == 0:
				ky["delay"] = 4
				var pi7 := int(ky["pal_idx"])
				ky["glow_color"] = _s3_pal_color(pi7)
				pi7 -= 2
				ky["pal_idx"] = pi7
				if pi7 == 0x1E0:
					ky["state"] = 8
		8:
			var d8 := int(ky["delay"]) - 1
			ky["delay"] = d8
			if d8 == 0:
				ky["delay"] = 4
				ky["pal_idx"] = 0x1E2
				ky["state"] = 9
		9:
			var d9 := int(ky["delay"]) - 1
			ky["delay"] = d9
			if d9 == 0:
				ky["delay"] = 4
				var pi9 := int(ky["pal_idx"])
				ky["glow_color"] = _s3_pal_color(pi9)
				pi9 += 2
				ky["pal_idx"] = pi9
				if pi9 == 0x1EE:
					ky["delay"] = 16
					ky["state"] = 10
		10:
			var d10 := int(ky["delay"]) - 1
			ky["delay"] = d10
			if d10 == 0:
				ky["trig_idx"] = 0
				ky["state"] = 11
				_s3_create_bubbles(0, 6)
		11:
			var ti11 := int(ky["trig_idx"]) + 4
			ky["trig_idx"] = ti11
			ky["zoom"] = int(ky["zoom"]) - 8
			ky["screen_x"] = _sin_q(ti11, 0x3C) + 88
			if ti11 == 64:
				_s3_start_fade(Color(1, 1, 1), 0, 16, 3, true, true)
				ky["state"] = 12
		12:
			var ti12 := int(ky["trig_idx"]) + 4
			ky["trig_idx"] = ti12
			ky["zoom"] = int(ky["zoom"]) - 8
			ky["screen_x"] = _sin_q(ti12, 0x14) + 128
			if ti12 == 128:
				ky["state"] = 13
		13:
			if not _s3_fade_active():
				_s3_task = "load_clouds1"
				_s3_wave["active"] = false

func _s3_kyogre_state1(ky: Dictionary) -> void:
	var ti := int(ky["trig_idx"]) + 4
	ky["trig_idx"] = ti
	ky["screen_x"] = 344 - _sin_q(ti, 0x100)
	ky["screen_y"] = 84 - _cos_q(ti, 0x40)
	if ti == 64:
		ky["delay"] = 0x19
		ky["pal_idx"] = 1
		ky["state"] = 2
		_s3_create_bubbles(0, 6)

func _s3_setup_clouds1() -> void:
	_s3_stage = "clouds"
	_s3_bubbles = []
	_s3_cl = {"state": 0, "cloud_pos": 16, "draw_hofs": 0}
	_s3_task = "load_clouds2"

func _s3_task_clouds() -> void:
	var cl := _s3_cl
	var cp := int(cl["cloud_pos"])
	cl["draw_hofs"] = (cp >> 8) if cp >= 0 else 0
	match int(cl["state"]):
		0:
			cp -= 1
			if cp == 0:
				_s3_start_fade(Color(1, 1, 1), 16, 0, 0, true, true)
				cp = 80 << 8
				cl["state"] = 1
			cl["cloud_pos"] = cp
		1:
			if cp == (40 << 8):
				_s3_start_fade(Color8(9, 10, 10), 0, 16, 3, true, false)
			if cp != 0:
				cp -= 128
			else:
				if not _s3_fade_active():
					_s3_task = "load_lightning"
			cl["cloud_pos"] = cp

func _s3_setup_lightning() -> void:
	_s3_stage = "lightning"
	_s3_bubbles = []
	_s3_bolts = []
	_s3_lt = {"state": 0, "delay": 1}
	# 云层场景结束时 PALETTES_BG & ~1 已把全部 BG bank 淡到 RGB(9,10,10)，
	# LoadLightning 不重载调色板，bank5（裂空座/天空）初始全部为暗色。
	_s3_bank5 = []
	for i in 16:
		_s3_bank5.append(Color8(9, 10, 10))
	_s3_sky_color = _s3_bank5[13] as Color
	_s3_task = "lightning"

func _s3_task_lightning() -> void:
	var lt := _s3_lt
	match int(lt["state"]):
		0:
			var d0 := int(lt["delay"]) - 1
			lt["delay"] = d0
			if d0 == 0:
				_s3_create_bolt(200.0)
				lt["state"] = 1
				lt["delay"] = 72
		1:
			var d1 := int(lt["delay"]) - 1
			lt["delay"] = d1
			if d1 == 0:
				_s3_create_bolt(40.0)
				lt["state"] = 2
				lt["delay"] = 48
		2:
			var d2 := int(lt["delay"]) - 1
			lt["delay"] = d2
			if d2 == 0:
				_s3_task = "load_rayquaza_attack"

func _s3_create_bolt(px: float) -> void:
	var ys := [48.0, 80.0, 112.0]
	for i in 3:
		_s3_bolts.append({
			"x": px, "y": float(ys[i]), "anim": i, "sub": i,
			"state": 0, "pal_idx": 0, "delay": 0,
			"anim_t": 0, "frame": 0, "anim_ended": false,
			"alive": true, "visible": true, "sky_color": Color8(9, 10, 10),
		})

func _s3_setup_rayquaza_attack() -> void:
	_s3_stage = "rayquaza"
	_s3_bolts = []
	_s3_orb = {}
	_s3_lt = {"state": 0, "delay": 0}
	_s3_rq = {
		"state": 0, "t_timer": 0,
		"data1": 0xA8, "data2": -0x10, "data3": -0x88, "data4": -0x10,
		"data5": 0, "data6": 0,
		"atk": {
			"alive": true, "state": 0, "t": 0, "step": 0, "delay": 0,
			"pal_coeff": 16,
		},
	}
	# BeginNormalPaletteFade(PALETTES_BG & ~(0x21), 0, 16, 0, RGB(9,10,10))
	_s3_start_fade(Color8(9, 10, 10), 16, 0, 0, true, false)
	_s3_task = "rayquaza"

func _s3_task_rayquaza() -> void:
	var rq := _s3_rq
	if int(rq["t_timer"]) % 2 == 0:
		rq["data6"] = int(rq["data6"]) ^ 2
	rq["t_timer"] = int(rq["t_timer"]) + 1
	match int(rq["state"]):
		0:
			if (int(rq["t_timer"]) & 1) != 0:
				rq["data1"] = int(rq["data1"]) - 2
				rq["data2"] = int(rq["data2"]) + 1
				rq["data3"] = int(rq["data3"]) + 2
				rq["data4"] = int(rq["data4"]) + 1
			if int(rq["data1"]) == 0x68:
				rq["state"] = 1
				rq["data5"] = 1
		1:
			rq["state"] = 2
			rq["data5"] = 4
		2:
			rq["data1"] = int(rq["data1"]) + 4
			rq["data2"] = int(rq["data2"]) - 2
			rq["data3"] = int(rq["data3"]) - 4
			rq["data4"] = int(rq["data4"]) - 2
			if not _s3_fade_active():
				rq["data5"] = 0x8C
				rq["state"] = 3
		3:
			var d := int(rq["data5"]) - 1
			rq["data5"] = d
			if d == 0:
				_s3_finish_intro()
	_s3_tick_attack()

func _s3_tick_attack() -> void:
	if _s3_rq.is_empty():
		return
	var a: Dictionary = _s3_rq.get("atk", {}) as Dictionary
	if not bool(a.get("alive", false)):
		return
	a["t"] = int(a["t"]) + 1
	var t := int(a["t"])
	match int(a["state"]):
		0:
			if (t & 1) != 0:
				var st0 := int(a["step"])
				if _s3_bank5.size() >= 16 and st0 < 6:
					_s3_bank5[14] = _s3_pal_color(0x1A2 + st0 * 2)
				a["step"] = st0 + 1
			if int(a["step"]) == 6:
				a["state"] = 1
				a["step"] = 0
				a["delay"] = 10
		1:
			if int(a["delay"]) == 0:
				if (t & 1) != 0:
					var st1 := int(a["step"])
					if _s3_bank5.size() >= 16 and st1 < 6:
						_s3_bank5[8] = _s3_pal_color(0x1A2 + st1 * 2)
					a["step"] = st1 + 1
				if int(a["step"]) == 6:
					a["state"] = 2
					a["step"] = 0
					a["delay"] = 10
			else:
				a["delay"] = int(a["delay"]) - 1
		2:
			if int(a["delay"]) == 0:
				if (t & 1) != 0:
					var st2 := int(a["step"])
					if _s3_bank5.size() >= 16 and st2 < 6:
						_s3_bank5[12] = _s3_pal_color(0x182 + st2 * 2)
					a["step"] = st2 + 1
				if int(a["step"]) == 6:
					_s3_orb = {
						"x": 120.0, "y": 88.0, "alive": true, "visible": false,
						"state": 0, "data1": 0, "data7": 0, "foo": 256,
					}
					a["state"] = 3
					a["delay"] = 16
			else:
				a["delay"] = int(a["delay"]) - 1
		3:
			if (t & 1) != 0:
				var d3 := int(a["delay"]) - 1
				a["delay"] = d3
				if d3 != 0:
					a["pal_coeff"] = d3
					# BlendPalette(BG_PLTT_ID(5), 16, d3, RGB(9,10,10)) 从 unfaded(bg.pal bank5) 重算
					if _s3_bank5.size() >= 16 and _s3_bg_pal.size() >= 256:
						var dark3 := Color8(9, 10, 10)
						var base := 5 * 16
						for i in 16:
							_s3_bank5[i] = _s3_blend_toward(_s3_bg_pal[base + i] as Color, dark3, d3)
						# 固定亮色：470/2=214 -> bank13[6]，432? 原版 428/2=214 与 396/2=198
						var hi := _s3_pal_color(428)
						_s3_bank5[14] = hi
						_s3_bank5[8] = hi
						_s3_bank5[12] = _s3_pal_color(396)
				else:
					a["state"] = 4
					a["delay"] = 53
		4:
			var d4 := int(a["delay"]) - 1
			a["delay"] = d4
			if d4 == 0:
				# BeginNormalPaletteFade(PALETTES_ALL, 0, 0, 16, RGB_WHITE)
				_s3_start_fade(Color(1, 1, 1), 0, 16, 0, false, true)
				a["state"] = 5
		5:
			if not _s3_fade_active():
				a["alive"] = false

func _s3_finish_intro() -> void:
	_s3_task = "done"
	_scene_switch_scheduled = true
	finished.emit()
	if _music_player != null:
		_music_player.stop()
	if change_scene_on_start:
		# 启动动画结束后直接进入标题画面（开始游戏）。
		# 裂空座过场（rayquaza_scene.c）暂时搁置，场景文件保留、不接入链路。
		get_tree().change_scene_to_file(TITLE_SCENE)

func _s3_tick_sprites() -> void:
	if _s3_stage == "groudon" and not _s3_gr.is_empty():
		var gr := _s3_gr
		for r_v in _s3_rocks:
			var r: Dictionary = r_v as Dictionary
			r["timer"] = int(r["timer"]) + 1
			if int(r["timer"]) % 2 == 0:
				r["y2"] = int(r["y2"]) ^ 3
			match int(r["state"]):
				0:
					r["speed"] = int(r["speed"]) + int(r["rock_speed"])
					var sp := int(r["speed"])
					r["y"] = float(int(r["y"]) - ((sp & 0xFF00) >> 8))
					r["speed"] = sp & 0xFF
					if int(gr["state"]) > 7:
						r["state"] = 1
				1:
					var rx := float(r["x"])
					var ry := float(r["y"])
					if rx < 120.0:
						r["x"] = rx - 2.0
					else:
						r["x"] = rx + 2.0
					if ry < 80.0:
						r["y"] = ry - 2.0
					else:
						r["y"] = ry + 2.0
	elif _s3_stage == "kyogre" and not _s3_ky.is_empty():
		var ky_state := int(_s3_ky["state"])
		for b_v in _s3_bubbles:
			var b: Dictionary = b_v as Dictionary
			if not bool(b["alive"]):
				continue
			if bool(b["visible"]) and not bool(b["anim_ended"]):
				var at := int(b["anim_t"])
				var fr := at / 4
				if fr >= 5:
					b["anim_ended"] = true
					b["frame"] = 4
				else:
					b["frame"] = fr
					b["anim_t"] = at + 1
			match int(b["state"]):
				0:
					if int(b["delay"]) == 0:
						b["sin_idx"] = (int(b["sin_idx"]) + 11) & 0xFF
						b["x2"] = _sin_q(int(b["sin_idx"]), 4)
						b["base_y"] = int(b["base_y"]) + 48
						b["y2"] = -(int(b["base_y"]) >> 8)
						if bool(b["anim_ended"]):
							b["alive"] = false
							continue
					else:
						var dl := int(b["delay"]) - 1
						b["delay"] = dl
						if dl == 0:
							b["visible"] = true
							b["anim_started"] = true
							b["anim_t"] = 0
							b["frame"] = 0
							b["anim_ended"] = false
					if ky_state > 11:
						b["state"] = 1
				1:
					var bx := float(b["x"])
					var by := float(b["y"])
					if bx < 120.0:
						b["x"] = bx - 3.0
					else:
						b["x"] = bx + 3.0
					if by < 80.0:
						b["y"] = by - 3.0
					else:
						b["y"] = by + 3.0
					var uy := int(b["y"]) - 20
					if uy < 0 or uy > 140:
						b["alive"] = false
	elif _s3_stage == "lightning" or _s3_stage == "rayquaza":
		for sp_v in _s3_bolts:
			var sp: Dictionary = sp_v as Dictionary
			if not bool(sp["alive"]):
				continue
			if bool(sp["anim_ended"]):
				sp["visible"] = false
			else:
				var at := int(sp["anim_t"])
				if at >= 4:
					sp["anim_ended"] = true
					sp["visible"] = false
				else:
					sp["frame"] = at / 2
					sp["anim_t"] = at + 1
			if int(sp["state"]) == 0:
				sp["pal_idx"] = 0x1C2
				sp["state"] = 1
			if int(sp["state"]) == 1:
				var pi := int(sp["pal_idx"])
				var sc0 := _s3_pal_color(pi)
				_s3_sky_color = sc0
				sp["sky_color"] = sc0
				if _s3_bank5.size() >= 16:
					_s3_bank5[13] = sc0
				pi += 2
				sp["pal_idx"] = pi
				if pi == 0x1CE:
					sp["pal_idx"] = 0x1CC
					sp["delay"] = 4
					sp["state"] = 2
			if int(sp["state"]) == 2:
				var d := int(sp["delay"]) - 1
				sp["delay"] = d
				if d == 0:
					sp["delay"] = 4
					var pi2 := int(sp["pal_idx"])
					var sc2 := _s3_pal_color(pi2)
					_s3_sky_color = sc2
					sp["sky_color"] = sc2
					if _s3_bank5.size() >= 16:
						_s3_bank5[13] = sc2
					pi2 -= 2
					sp["pal_idx"] = pi2
					if pi2 == 0x1C0:
						sp["alive"] = false
	if _s3_stage == "rayquaza" and not _s3_orb.is_empty():
		var orb := _s3_orb
		if bool(orb.get("alive", false)):
			if int(orb["state"]) == 0:
				orb["visible"] = false
				orb["state"] = 1
			if int(orb["state"]) == 1:
				orb["data7"] = int(orb["data7"]) + 1
				if int(orb["data7"]) & 1:
					orb["visible"] = false
				else:
					orb["visible"] = true
					if int(orb["data1"]) < 64:
						orb["data1"] = int(orb["data1"]) + 1
				var s_v := _sine(int(orb["data1"]))
				orb["foo"] = 256 - _cdiv(s_v, 2)

# ---------------------------------------------------------------------------
# Scene 3 绘制
# ---------------------------------------------------------------------------

func _draw_s3_affine(ci: Control, tex: Texture2D, scr: Vector2, zoom8: int, mod: Color = Color(1, 1, 1), wrap_tex: bool = true, angle16: int = 0) -> void:
	if tex == null or zoom8 <= 0:
		return
	var k := 256.0 / float(zoom8)
	var ox := scr.x - 128.0 * k
	var oy := scr.y - 128.0 * k
	var tsz := tex.get_size()
	if not wrap_tex:
		# 256×256 无 WRAP 的 affine BG：仅绘制单张纹理，超出部分为透明（精灵球转场）
		var ang := float(int(angle16) & 0xFFFF) / 65536.0 * TAU
		if ang != 0.0:
			# BgAffineSet 以纹理中心 (128,128) 为旋转中心，围绕屏幕点 scr 旋转并缩放
			ci.draw_set_transform(scr, ang, Vector2(k, k))
			ci.draw_texture_rect(tex, Rect2(-128.0, -128.0, tsz.x, tsz.y), false, mod)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			ci.draw_texture_rect(tex, Rect2(ox, oy, tsz.x * k, tsz.y * k), false, mod)
		return
	var tx0: float = (0.0 - ox) / k
	var tx1: float = (float(GBA_WIDTH) - ox) / k
	var ty0: float = (0.0 - oy) / k
	var ty1: float = (float(GBA_HEIGHT) - oy) / k
	var tw: float = tsz.x
	var th: float = tsz.y
	var rx0: float = floorf(tx0 / tw) * tw
	var ry0: float = floorf(ty0 / th) * th
	var rx1: float = ceilf(tx1 / tw) * tw
	var ry1: float = ceilf(ty1 / th) * th
	ci.draw_set_transform(Vector2(ox, oy), 0.0, Vector2(k, k))
	ci.draw_texture_rect(tex, Rect2(rx0, ry0, rx1 - rx0, ry1 - ry0), true, mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_s3_legend(ci: Control, tex: Texture2D, horizontal: bool) -> void:
	if tex == null:
		return
	if horizontal:
		for y in GBA_HEIGHT:
			var off := _s3_wave_offset(y)
			var h := posmod(off, 256)
			var w1 := mini(GBA_WIDTH, 256 - h)
			if w1 > 0:
				ci.draw_texture_rect_region(tex, Rect2(0, y, w1, 1), Rect2(h, y, w1, 1))
			if w1 < GBA_WIDTH:
				var w2 := GBA_WIDTH - w1
				ci.draw_texture_rect_region(tex, Rect2(w1, y, w2, 1), Rect2(0, y, w2, 1))
	else:
		for y in GBA_HEIGHT:
			var off2 := _s3_wave_offset(y)
			var sy := posmod(y + off2, 256)
			ci.draw_texture_rect_region(tex, Rect2(0, y, GBA_WIDTH, 1), Rect2(0, sy, GBA_WIDTH, 1))

func _draw_s3_wrap_tex(ci: Control, tex: Texture2D, hofs: int, tex_w: int) -> void:
	if tex == null:
		return
	var h := posmod(hofs, tex_w)
	var dx := 0
	while dx < GBA_WIDTH:
		var w := mini(GBA_WIDTH - dx, tex_w - h)
		if w <= 0:
			break
		ci.draw_texture_rect_region(tex, Rect2(dx, 0, w, GBA_HEIGHT), Rect2(h, 0, w, GBA_HEIGHT))
		dx += w
		h = 0

func _draw_s3_bars(ci: Control) -> void:
	var w := _s3_win_pos
	if w > 0:
		ci.draw_rect(Rect2(0, 0, GBA_WIDTH, w), Color(0, 0, 0, 1))
		ci.draw_rect(Rect2(0, GBA_HEIGHT - w, GBA_WIDTH, w), Color(0, 0, 0, 1))

func _draw_s3_overlay(ci: Control, clip_window: bool) -> void:
	if _s3_fade.is_empty():
		return
	var y := int(_s3_fade.get("y", 0))
	if y <= 0:
		return
	var col: Color = _s3_fade.get("color", Color(1, 1, 1)) as Color
	col.a = float(y) / 16.0
	if clip_window:
		var w := _s3_win_pos
		if GBA_HEIGHT - 2 * w > 0:
			ci.draw_rect(Rect2(0, w, GBA_WIDTH, GBA_HEIGHT - 2 * w), col)
	else:
		ci.draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), col)

func _draw_s3_rocks(ci: Control) -> void:
	var tex: Texture2D = _s3_tex.get("rocks") as Texture2D
	if tex == null:
		return
	for r_v in _s3_rocks:
		var r: Dictionary = r_v as Dictionary
		var cx := float(r["x"]) + float(int(r["x2"]))
		var cy := float(r["y"]) + float(int(r["y2"]))
		var fr := int(r["rock_anim"]) * 32
		ci.draw_texture_rect_region(tex, Rect2(cx - 16.0, cy - 16.0, 32, 32), Rect2(0, fr, 32, 32))

func _draw_s3_bubbles(ci: Control) -> void:
	var tex: Texture2D = _s3_tex.get("bubbles") as Texture2D
	if tex == null:
		return
	for b_v in _s3_bubbles:
		var b: Dictionary = b_v as Dictionary
		if not bool(b["alive"]) or not bool(b["visible"]):
			continue
		var cx := float(b["x"]) + float(int(b["x2"]))
		var cy := float(b["y"]) + float(int(b["y2"]))
		var fr := int(b["frame"]) * 32
		ci.draw_texture_rect_region(tex, Rect2(cx - 8.0, cy - 16.0, 16, 32), Rect2(0, fr, 16, 32))

func _draw_s3_bolts(ci: Control) -> void:
	var tex: Texture2D = _s3_tex.get("lightning") as Texture2D
	if tex == null:
		return
	for sp_v in _s3_bolts:
		var sp: Dictionary = sp_v as Dictionary
		if not bool(sp["alive"]) or not bool(sp["visible"]) or bool(sp["anim_ended"]):
			continue
		var fidx := int(sp["anim"]) + int(sp["frame"]) * 3
		var cx := float(sp["x"])
		var cy := float(sp["y"])
		ci.draw_texture_rect_region(tex, Rect2(cx - 16.0, cy - 16.0, 32, 32), Rect2(0, fidx * 32, 32, 32))

func _draw_s3_orb(ci: Control) -> void:
	if _s3_orb.is_empty() or not bool(_s3_orb.get("alive", false)) or not bool(_s3_orb.get("visible", false)):
		return
	var tex: Texture2D = _s3_tex.get("orb") as Texture2D
	if tex == null:
		return
	var sc := float(int(_s3_orb["foo"])) / 256.0
	var half := 32.0 * sc
	ci.draw_texture_rect_region(tex,
		Rect2(120.0 - half, 88.0 - half, 64.0 * sc, 64.0 * sc),
		Rect2(0, 16, 64, 64))

func _draw_s3_clouds(ci: Control) -> void:
	var sun_tex: Texture2D = _s3_tex.get("clouds_sun") as Texture2D
	if sun_tex != null:
		ci.draw_texture_rect(sun_tex, Rect2(0, 0, 256, 256), false)
	var h := int(_s3_cl.get("draw_hofs", 0))
	_draw_s3_wrap_tex(ci, _s3_tex.get("clouds_right") as Texture2D, -h, 512)
	_draw_s3_wrap_tex(ci, _s3_tex.get("clouds_left") as Texture2D, h, 512)

func _draw_s3_ray_layers(ci: Control) -> void:
	var dark := Color8(9, 10, 10)
	# BG2：裂空座 + 天空，按 bank5 动态调色板逐索引上色
	if _s3_bank5.size() >= 16:
		for idx_v in S3_RAY_PAL_INDICES:
			var idx := int(idx_v)
			var mt: Texture2D = _s3_tex.get("ray_i%d" % idx) as Texture2D
			if mt == null:
				continue
			var c: Color = _s3_bank5[idx] as Color
			ci.draw_texture_rect(mt, Rect2(0, 0, 256, 256), false, Color(c.r, c.g, c.b, 1.0))
	# BG0：前景云（优先级高于 BG2，画在裂空座之上）
	var clouds_tex: Texture2D = _s3_tex.get("rayquaza_clouds") as Texture2D
	var cm: Texture2D = _s3_tex.get("ray_clouds_mask") as Texture2D
	if _s3_stage == "lightning":
		# 闪电阶段 BG 调色板仍处于云层淡出后的全暗状态（仅天空索引 13 被闪电改写）
		if cm != null:
			ci.draw_texture_rect(cm, Rect2(0, 0, 256, 256), false, Color(dark.r, dark.g, dark.b, 1.0))
	elif clouds_tex != null:
		ci.draw_texture_rect(clouds_tex, Rect2(0, 0, 256, 256), false)
		# LoadRayquazaAttack: BeginNormalPaletteFade(PALETTES_BG & ~(0x21)) 从 (9,10,10) 淡入
		# 只影响云层（bank4/7），bank5 天空/裂空座不受此次淡入影响
		var cy := 0.0
		if not _s3_fade.is_empty():
			var fc: Color = _s3_fade.get("color", Color(0, 0, 0)) as Color
			if absf(fc.r - dark.r) < 0.02 and absf(fc.g - dark.g) < 0.02 and absf(fc.b - dark.b) < 0.02:
				cy = clampf(float(int(_s3_fade.get("y", 0))) / 16.0, 0.0, 1.0)
		if cy > 0.0 and cm != null:
			ci.draw_texture_rect(cm, Rect2(0, 0, 256, 256), false, Color(dark.r, dark.g, dark.b, cy))

func _draw_scene3(ci: Control) -> void:
	match _s3_stage:
		"pokeball":
			ci.draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(1, 1, 1, 1))
			if not _s3_pan.is_empty():
				_draw_s3_affine(ci, _s3_tex.get("pokeball") as Texture2D,
					Vector2(float(_s3_pan.get("x", 120)), float(_s3_pan.get("y", 80))),
					int(_s3_pan.get("zoom", 0)), Color(1, 1, 1), false,
					int(_s3_pan.get("alpha", 0)))
			_draw_s3_bars(ci)
			_draw_s3_overlay(ci, bool(_s3_fade.get("clip", true)))
		"groudon":
			_draw_s3_legend(ci, _s3_tex.get("legend_groudon") as Texture2D, true)
			var scr_g := Vector2(float(_s3_pan.get("x", 0)), float(_s3_pan.get("y", 0)))
			var zm_g := int(_s3_pan.get("zoom", 0))
			_draw_s3_affine(ci, _s3_tex.get("groudon") as Texture2D, scr_g, zm_g)
			_draw_s3_affine(ci, _s3_tex.get("groudon_glow") as Texture2D, scr_g, zm_g,
				_s3_gr.get("glow_color", Color(1, 1, 1)) as Color)
			_draw_s3_rocks(ci)
			_draw_s3_bars(ci)
			_draw_s3_overlay(ci, bool(_s3_fade.get("clip", true)))
		"kyogre":
			_draw_s3_legend(ci, _s3_tex.get("legend_kyogre") as Texture2D, false)
			var scr_k := Vector2(float(_s3_pan.get("x", 0)), float(_s3_pan.get("y", 0)))
			var zm_k := int(_s3_pan.get("zoom", 0))
			_draw_s3_affine(ci, _s3_tex.get("kyogre") as Texture2D, scr_k, zm_k)
			_draw_s3_affine(ci, _s3_tex.get("kyogre_glow") as Texture2D, scr_k, zm_k,
				_s3_ky.get("glow_color", Color(1, 1, 1)) as Color)
			_draw_s3_bubbles(ci)
			_draw_s3_bars(ci)
			_draw_s3_overlay(ci, bool(_s3_fade.get("clip", true)))
		"clouds":
			_draw_s3_clouds(ci)
			if not _s3_fade.is_empty() and not bool(_s3_fade.get("obj", true)):
				_draw_s3_overlay(ci, true)
			_draw_s3_bars(ci)
			if not _s3_fade.is_empty() and bool(_s3_fade.get("obj", true)):
				_draw_s3_overlay(ci, bool(_s3_fade.get("clip", true)))
		"lightning", "rayquaza":
			_draw_s3_ray_layers(ci)
			if _s3_stage == "lightning":
				_draw_s3_bolts(ci)
			else:
				_draw_s3_orb(ci)
			_draw_s3_bars(ci)
			if not _s3_fade.is_empty() and bool(_s3_fade.get("obj", false)):
				_draw_s3_overlay(ci, bool(_s3_fade.get("clip", false)))

# ---------------------------------------------------------------------------
# Scene 2 绘制
# ---------------------------------------------------------------------------

func _draw_wrap_bg(ci: Control, tex: Texture2D, hofs: int) -> void:
	if tex == null:
		return
	var h := posmod(hofs, 256)
	var w1 := mini(GBA_WIDTH, 256 - h)
	if w1 > 0:
		ci.draw_texture_rect_region(tex, Rect2(0, 0, w1, GBA_HEIGHT), Rect2(h, 0, w1, GBA_HEIGHT))
	if w1 < GBA_WIDTH:
		var w2 := GBA_WIDTH - w1
		ci.draw_texture_rect_region(tex, Rect2(w1, 0, w2, GBA_HEIGHT), Rect2(0, 0, w2, GBA_HEIGHT))

func _draw_scene2(ci: Control) -> void:
	var hi: Array = _s2_bg.get("hi", [0, 0, 8])
	# BG3 远景（天空/山/树线），每 4 帧交换调色板索引 9/10（CycleSceneryPalette(0)）
	var trees_tex: Texture2D = _s2_tex.get("trees_alt" if ((_s2_frame >> 2) & 1) == 0 else "trees") as Texture2D
	_draw_wrap_bg(ci, trees_tex, int(hi[2]))
	# 近景移动树精灵（priority 3）
	for tr_v in _s2_trees:
		_draw_s2_sprite(ci, tr_v as Dictionary)
	# BG1 前景草地
	_draw_wrap_bg(ci, _s2_tex.get("grass") as Texture2D, int(hi[0]))
	# 精灵（priority 1，按 subpriority 从前往后）
	for sp_v in [_s2_manectric, _s2_torchic, _s2_player, _s2_bike, _s2_volbeat, _s2_flygon2]:
		_draw_s2_sprite(ci, sp_v as Dictionary)

func _draw_s2_sprite(ci: Control, sp: Dictionary) -> void:
	if not bool(sp.get("alive", true)) or not bool(sp.get("visible", true)):
		return
	var kind := str(sp.get("kind", ""))
	var cx := float(sp["x"]) + float(int(sp.get("x2", 0)))
	var cy := float(sp["y"]) + float(int(sp.get("y2", 0)))
	match kind:
		"flygon":
			var ft: Texture2D = _s2_tex.get("flygon") as Texture2D
			if ft == null:
				return
			# 左半（x 为左半中心）+ 右半（左半中心 + 64）
			ci.draw_texture_rect_region(ft, Rect2(cx - 32.0, cy - 32.0, 64, 64), Rect2(0, 0, 64, 64))
			ci.draw_texture_rect_region(ft, Rect2(cx + 64.0 - 32.0, cy - 32.0, 64, 64), Rect2(0, 64, 64, 64))
			return
		"tree":
			var tt: Texture2D = _s2_tex.get("trees_small") as Texture2D
			if tt == null:
				return
			var an := int(sp.get("tree_anim", 0))
			if an == 0:
				ci.draw_texture_rect_region(tt, Rect2(cx - 16.0, cy - 16.0, 32, 32), Rect2(0, 0, 32, 32))
			elif an == 1:
				ci.draw_texture_rect_region(tt, Rect2(cx - 8.0, cy - 16.0, 16, 32), Rect2(32, 0, 16, 32))
			else:
				ci.draw_texture_rect_region(tt, Rect2(cx - 8.0, cy - 16.0, 16, 32), Rect2(48, 0, 16, 32))
			return
	var tex: Texture2D = null
	var sz := Vector2(64, 64)
	var src := Rect2()
	var fr := float(int(sp.get("frame", 0)))
	match kind:
		"player":
			tex = _s2_tex.get("brendan") as Texture2D
			sz = Vector2(64, 64)
			src = Rect2(0, fr, 64, 64)
		"bicycle":
			tex = _s2_tex.get("bicycle") as Texture2D
			sz = Vector2(64, 32)
			src = Rect2(0, fr, 64, 32)
		"manectric":
			tex = _s2_tex.get("manectric") as Texture2D
			sz = Vector2(64, 64)
			src = Rect2(0, fr, 64, 64)
		"torchic":
			# 帧值是以 tile 计的起始编号；PNG 宽 32（4 tile/行），像素 y = tile / 4 * 8 = frame * 2
			tex = _s2_tex.get("torchic") as Texture2D
			sz = Vector2(32, 32)
			src = Rect2(0, fr * 2.0, 32, 32)
		"volbeat":
			tex = _s2_tex.get("volbeat") as Texture2D
			sz = Vector2(32, 32)
			src = Rect2(0, fr * 2.0, 32, 32)
	if tex == null:
		return
	ci.draw_texture_rect_region(tex, Rect2(cx - sz.x * 0.5, cy - sz.y * 0.5, sz.x, sz.y), src)

# ---------------------------------------------------------------------------
# 仿射动画（模拟 GBA affine anim：显示缩放 = 256 / anim_scale）
# ---------------------------------------------------------------------------

func _set_affine(s: Dictionary, seq_name: String) -> void:
	var seq: Array = AFFINE_SEQS.get(seq_name, [])
	s["anim_seq"] = seq
	s["anim_cmd"] = 0
	s["anim_left"] = 0
	s["anim_delta"] = 0
	s["anim_ended"] = false
	# 立即应用开头的绝对缩放命令（duration = 0）
	var cmd := 0
	while cmd < seq.size() and int((seq[cmd] as Array)[0]) == 0:
		s["anim_scale"] = float((seq[cmd] as Array)[1])
		cmd += 1
	s["anim_cmd"] = cmd
	if cmd < seq.size():
		s["anim_left"] = int((seq[cmd] as Array)[0])
		s["anim_delta"] = int((seq[cmd] as Array)[1])
	else:
		s["anim_ended"] = true

func _tick_affine(s: Dictionary) -> void:
	if bool(s["anim_ended"]):
		return
	var left := int(s["anim_left"])
	if left > 0:
		s["anim_scale"] = float(s["anim_scale"]) + float(s["anim_delta"])
		left -= 1
		s["anim_left"] = left
		if left == 0:
			var seq: Array = s["anim_seq"] as Array
			var cmd := int(s["anim_cmd"]) + 1
			while cmd < seq.size() and int((seq[cmd] as Array)[0]) == 0:
				s["anim_scale"] = float((seq[cmd] as Array)[1])
				cmd += 1
			s["anim_cmd"] = cmd
			if cmd < seq.size():
				s["anim_left"] = int((seq[cmd] as Array)[0])
				s["anim_delta"] = int((seq[cmd] as Array)[1])
			else:
				s["anim_ended"] = true

func _letter_display_scale(s: Dictionary) -> float:
	var sc := float(s["anim_scale"])
	if sc <= 0.01:
		return 1.0
	return 256.0 / sc

# ---------------------------------------------------------------------------
# 字母调色板变蓝 / 恢复（text.pal 48 色：索引 15 / 4 / 10 三段渐变）
# ---------------------------------------------------------------------------

func _apply_palette_stage(stage: int) -> void:
	var clamped := clampi(stage, 0, GF_COLOR_CHANGES)
	if clamped == _palette_stage:
		return
	_palette_stage = clamped
	if _palette_text.size() < 48 or _letters_base == null:
		return
	var c15: Color = _palette_text[clamped]
	var c4: Color = _palette_text[clamped + 16]
	var c10: Color = _palette_text[clamped + 32]
	var img := _letters_base.duplicate() as Image
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var slot := _letter_slots[y * w + x]
			if slot == 0:
				img.set_pixel(x, y, c15)
			elif slot == 1:
				img.set_pixel(x, y, c4)
			elif slot == 2:
				img.set_pixel(x, y, c10)
	if _tex_letters is ImageTexture:
		(_tex_letters as ImageTexture).update(img)
	else:
		_tex_letters = ImageTexture.create_from_image(img)

func get_palette_stage() -> int:
	return _palette_stage

func get_letter_palette_colors() -> Array:
	var out: Array = []
	for slot in 3:
		var offset := 0
		if slot == 1:
			offset = 16
		elif slot == 2:
			offset = 32
		var idx := clampi(_palette_stage, 0, GF_COLOR_CHANGES) + offset
		if idx < _palette_text.size():
			out.append(_palette_text[idx])
		else:
			out.append(Color.WHITE)
	return out

# ---------------------------------------------------------------------------
# Scene 1 后半：三角表 / 水滴 / 闪光 / 向上摇镜 / 沙漠蜻蜓剪影
# ---------------------------------------------------------------------------

func _build_sine_table() -> void:
	if _sine_table.size() == 256:
		return
	_sine_table.resize(256)
	for i in 256:
		_sine_table[i] = int(round(sin(float(i) * PI / 128.0) * 256.0))

## gSineTable 索引（0..255，Q8.8）
func _sine(idx: int) -> int:
	if _sine_table.size() != 256:
		_build_sine_table()
	return _sine_table[idx & 0xFF]

## pokeemerald Sin(index, amplitude) = (amplitude * gSineTable[index]) >> 8
func _sin_q(idx: int, amplitude: int) -> int:
	return int(floor(float(amplitude * _sine(idx)) / 256.0))

func _cos_q(idx: int, amplitude: int) -> int:
	return _sin_q(idx + 64, amplitude)

## C 语义整数除法（向零截断）
func _cdiv(a: int, b: int) -> int:
	return int(float(a) / float(b))

# ---- 水滴 ----

func _create_drop(x: int, y: int, c: int, d: int, e: int, short: bool) -> void:
	var data := [0, d, c, c, 0, e, c, 0]
	_drops.append({
		"x": x,
		"y": y,
		"x2": 0,
		"y2": 0,
		"data": data,
		"cb": "short" if short else "water",
		"refl": [c + 32, 0, 0, c + 32],
		"upper": [c + 32, 0, 0, c + 32],
		"lower": [c + 32, 0, 0, 2 * (c + 32)],
		"ripples": [],
		"visible": true,
	})
	_drops[_drops.size() - 1]["index"] = _drops.size() - 1

func _tick_drops() -> void:
	for d_v in _drops:
		_tick_drop(d_v as Dictionary)

func _tick_drop(d: Dictionary) -> void:
	var cb := str(d["cb"])
	var data: Array = d["data"] as Array
	match cb:
		"water":
			if int(data[0]) != 0:
				d["cb"] = "slide"
		"slide":
			var x := int(d["x"])
			if x <= 116:
				d["y"] = int(d["y"]) + int(d["y2"])
				d["y2"] = 0
				d["x"] = x + 4
				d["x2"] = -4
				data[4] = 128
				d["cb"] = "reach"
				var sc: int = int(data[6]) + 64
				d["refl"] = [sc, 0, 0, sc]
				d["upper"] = [sc, 0, 0, sc]
				d["lower"] = [sc, 0, 0, sc]
			else:
				var d4 := int(data[4]) & 0xFF
				var sin1 := _sine(d4)
				var sin2 := _sine(d4 + 64)
				data[4] = (int(data[4]) + 2) & 0xFFFF
				d["y2"] = _cdiv(sin1, 32)
				d["x"] = x - 1
				if (x - 1) & 1:
					d["y"] = int(d["y"]) + 1
				var temp := _cdiv(-sin2, 16)
				var sin3 := _sine(temp - 16)
				var sin4 := _sine(temp + 48)
				var d2 := int(data[2])
				var d3 := int(data[3])
				var v1 := _cdiv(sin4 * d2, 256)
				var v2 := _cdiv(-sin3 * d3, 256)
				var v3 := _cdiv(sin3 * d2, 256)
				var v4 := _cdiv(sin4 * d3, 256)
				# OAM 矩阵 [pa, pb, pc, pd]：反射体保持 2×；上下半按 sin/cos 旋转并下拉伸
				d["refl"] = [d2, 0, 0, d3]
				d["upper"] = [v1, v3, v2, v4]
				d["lower"] = [v1, v3, 2 * v2, 2 * v4]
		"reach":
			var sc2: int = int(data[6]) + 64
			d["refl"] = [sc2, 0, 0, sc2]
			d["upper"] = [sc2, 0, 0, sc2]
			d["lower"] = [sc2, 0, 0, sc2]
			if int(data[4]) != 64:
				var nd: int = (int(data[4]) - 8) & 0xFFFF
				data[4] = nd
				var i0 := nd & 0xFF
				d["x2"] = _cdiv(_sine(i0 + 64), 64)
				d["y2"] = _cdiv(_sine(i0), 64)
			else:
				data[4] = 0
				d["cb"] = "dangle"
		"dangle":
			if int(data[0]) != 2:
				var nd2: int = (int(data[4]) + 8) & 0xFFFF
				data[4] = nd2
				var r2 := _cdiv(_sine(nd2 & 0xFF), 16) + 64
				d["x2"] = _cdiv(_sine(r2 + 64), 64)
				d["y2"] = _cdiv(_sine(r2), 64)
			else:
				d["cb"] = "fall"
		"fall", "short":
			if int(d["y"]) < int(data[5]):
				d["y"] = int(d["y"]) + 4
			else:
				data[7] = 1
				d["visible"] = false
				d["x"] = int(d["x"]) + int(d["x2"])
				d["y"] = int(d["y"]) + int(d["y2"])
				d["cb"] = "ripple"
				var ripples: Array = []
				for idx in DROP_RIPPLE_DELAYS.size():
					ripples.append({
						"delay": int(DROP_RIPPLE_DELAYS[idx]),
						"data2": DROP_RIPPLE_SCALE,
						"visible": false,
						"pal": 0,
						"alive": true,
					})
				d["ripples"] = ripples
		"ripple":
			var any_alive := false
			for r_v in d["ripples"] as Array:
				var r: Dictionary = r_v as Dictionary
				if not bool(r["alive"]):
					continue
				if int(r["data2"]) >= 192:
					if int(r["delay"]) > 0:
						r["delay"] = int(r["delay"]) - 1
					else:
						r["visible"] = true
						var d2r := int(int(r["data2"]) * 95 / 100)
						r["data2"] = d2r
						r["pal"] = clampi(int((d2r - 192) / 128) + 9, 9, 15)
					any_alive = true
				else:
					r["alive"] = false
					r["visible"] = false
			if not any_alive:
				d["cb"] = "dead"
		_:
			pass

# ---- 水面闪光（Task_CreateSparkles + SpriteCB_Sparkle）----

func _tick_sparkles() -> void:
	var keep: Array = []
	for s_v in _sparkles:
		var sp: Dictionary = s_v as Dictionary
		sp["age"] = int(sp["age"]) + 1
		if int(sp["age"]) < SPARKLE_LIFETIME:
			keep.append(sp)
	_sparkles = keep
	if not bool(_sparkle_task.get("active", false)):
		return
	var timer := int(_sparkle_task["timer"]) + 1
	_sparkle_task["timer"] = timer
	if timer & 1:
		_sparkle_task["timer_steps"] = int(_sparkle_task["timer_steps"]) + 1
	match int(_sparkle_task["state"]):
		0:
			var num := int(_sparkle_task["num"])
			if num < SPARKLE_COORDS.size():
				var c: Array = SPARKLE_COORDS[num] as Array
				_sparkles.append({
					"x": int(c[0]),
					"y": int(c[1]) + int(_sparkle_task["timer_steps"]),
					"age": 0,
				})
			_sparkle_task["num"] = num + 1
			_sparkle_task["state"] = 1
			_sparkle_task["delay"] = SPARKLE_SPAWN_DELAY
		1:
			var dl := int(_sparkle_task["delay"]) - 1
			_sparkle_task["delay"] = dl
			if dl <= 0:
				_sparkle_task["state"] = 0
		_:
			pass
	if int(_sparkle_task["timer_steps"]) > SPARKLE_MAX_STEPS:
		_sparkle_task["active"] = false

# ---- 沙漠蜻蜓剪影（SpriteCB_FlygonSilhouette）----

func _create_flygon() -> void:
	_flygon = {
		"alive": true, "state": 0, "x": 120, "y": GBA_HEIGHT,
		"x2": 0, "y2": 0, "scale": 128, "rot": 0, "pos": 0,
		"timer": 0, "visible": false, "priority": 0,
	}

func _tick_flygon() -> void:
	if not bool(_flygon.get("alive", false)):
		return
	var timer := int(_flygon["timer"]) + 1
	_flygon["timer"] = timer
	match int(_flygon["state"]):
		0:
			_flygon["visible"] = true
			_flygon["state"] = 1
			_flygon["scale"] = 128
			_flygon["rot"] = 0
			_flygon["pos"] = 0
		1:
			var pos := int(_flygon["pos"])
			_flygon["x2"] = -_sin_q(pos, 140)
			_flygon["y2"] = -_sin_q(pos, 120)
			_flygon["scale"] = int(_flygon["scale"]) + 7
			_flygon["pos"] = pos + 3
			if int(_flygon["x"]) + int(_flygon["x2"]) <= -16:
				_flygon["state"] = 2
				_flygon["x"] = 20
				_flygon["y"] = 40
				_flygon["scale"] = 512
				_flygon["rot"] = 0
				_flygon["pos"] = 16
				_flygon["priority"] = 3  # 藏到前景叶片后（OAM priority 3，只在 BG3 天空之上）
		2:
			var pos2 := int(_flygon["pos"])
			_flygon["x2"] = _sin_q(pos2, 34)
			_flygon["y2"] = -_cos_q(pos2, 60)
			_flygon["scale"] = int(_flygon["scale"]) + 2
			if timer % 5 == 0:
				_flygon["pos"] = pos2 + 1
		_:
			pass

# ---- 向上摇镜（十六位定点偏移，与 C 的 tBg*PosHi/Lo 完全一致）----

func _tick_pan() -> void:
	for k in 3:
		var off: int = (int(_pan_hi[k]) << 16) + (int(_pan_lo[k]) & 0xFFFF) - int(PAN_STEP[k])
		_pan_hi[k] = int(floor(float(off) / 65536.0))
		_pan_lo[k] = off & 0xFFFF
		_bg_vofs[k] = _pan_hi[k]
	_bg_vofs[3] = 0

# ---------------------------------------------------------------------------
# Scene 1 后半：舞台自绘（GBA 优先级：BG3 → 剪影(priority3) → BG2 → BG1 → 闪光 →
#   BG0 → 剪影(priority0) → 滴水；字母 / 徽标节点在舞台之上）
# ---------------------------------------------------------------------------

func _draw_matrix_tex(ci: Control, tex: Texture2D, center: Vector2, m: Array, hw: float, hh: float, alpha: float) -> void:
	if tex == null:
		return
	# m = GBA OAM 仿射矩阵 PA/PB/PC/PD（8.8 定点），把屏幕偏移映射到纹理偏移：
	#   [tx]   [a b] [sx]
	#   [ty] = [c d] [sy]
	# 绘制时需要其逆矩阵（纹理坐标 → 屏幕坐标），纹理以 (center) 为中心。
	var a := float(m[0]) / 256.0
	var b := float(m[1]) / 256.0
	var c := float(m[2]) / 256.0
	var dd := float(m[3]) / 256.0
	var det := a * dd - b * c
	if absf(det) < 1e-6:
		return
	var x_axis := Vector2(dd / det, -c / det)
	var y_axis := Vector2(-b / det, a / det)
	var origin := center - x_axis * hw - y_axis * hh
	ci.draw_set_transform_matrix(Transform2D(x_axis, y_axis, origin))
	ci.draw_texture_rect(tex, Rect2(0, 0, tex.get_width(), tex.get_height()), false, Color(1, 1, 1, alpha))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_bg_layer(ci: Control, idx: int, vofs: int) -> void:
	if idx < 0 or idx >= _tex_bg_layers.size():
		return
	var tex: Texture2D = _tex_bg_layers[idx] as Texture2D
	if tex == null:
		return
	var v := posmod(vofs, 512)
	if v < 256:
		var h_src := mini(GBA_HEIGHT, 256 - v)
		if h_src > 0:
			ci.draw_texture_rect_region(tex, Rect2(0, 0, GBA_WIDTH, h_src), Rect2(0, v, GBA_WIDTH, h_src))
	else:
		var dy := 512 - v
		var h := GBA_HEIGHT - dy
		if h > 0:
			ci.draw_texture_rect_region(tex, Rect2(0, dy, GBA_WIDTH, h), Rect2(0, 0, GBA_WIDTH, h))

func _draw_sparkles(ci: Control) -> void:
	if _tex_sparkle == null:
		return
	for s_v in _sparkles:
		var sp: Dictionary = s_v as Dictionary
		var frame := (int(sp["age"]) / 2) % 5
		ci.draw_texture_rect_region(_tex_sparkle,
			Rect2(float(int(sp["x"]) - 8), float(int(sp["y"]) - 8), 16, 16),
			Rect2(float(frame * 16), 0, 16, 16))

func _draw_drops(ci: Control) -> void:
	for d_v in _drops:
		var d: Dictionary = d_v as Dictionary
		var cx := float(int(d["x"]) + int(d["x2"]))
		var cy := float(int(d["y"]) + int(d["y2"]))
		var cb := str(d["cb"])
		if cb == "ripple" or cb == "dead":
			for r_v in d["ripples"] as Array:
				var r: Dictionary = r_v as Dictionary
				if bool(r["alive"]) and bool(r["visible"]):
					var d2 := float(int(r["data2"]))
					var alpha := clampf((float(int(r["pal"])) - 8.0) / 7.0, 0.0, 1.0)
					_draw_matrix_tex(ci, _tex_drop_ripple, Vector2(cx, cy), [d2, 0.0, 0.0, d2], 32.0, 16.0, alpha)
		else:
			_draw_matrix_tex(ci, _tex_drop_refl, Vector2(cx, cy), d["refl"] as Array, 16.0, 16.0, 1.0)
			_draw_matrix_tex(ci, _tex_drop_upper, Vector2(cx, cy), d["upper"] as Array, 16.0, 16.0, 1.0)
			_draw_matrix_tex(ci, _tex_drop_lower, Vector2(cx, cy), d["lower"] as Array, 16.0, 16.0, 1.0)

func _draw_flygon(ci: Control) -> void:
	if not bool(_flygon.get("alive", false)) or not bool(_flygon.get("visible", false)):
		return
	var cx := float(int(_flygon["x"]) + int(_flygon["x2"]))
	var cy := float(int(_flygon["y"]) + int(_flygon["y2"]))
	var sc := int(_flygon["scale"])
	var rot := int(_flygon["rot"])
	var s_v := _sine(rot)
	var c_v := _sine(rot + 64)
	var a := _arshift8(c_v * sc)
	var b := _arshift8(s_v * sc)
	var c := _arshift8(-s_v * sc)
	var dd := _arshift8(c_v * sc)
	_draw_matrix_tex(ci, _tex_flygon, Vector2(cx, cy), [a, b, c, dd], 32.0, 16.0, 1.0)

func _arshift8(v: int) -> int:
	return int(floor(float(v) / 256.0))

func _draw_stage(ci: Control) -> void:
	if _phase == PHASE_SCENE2:
		_draw_scene2(ci)
		return
	if _phase == PHASE_SCENE3:
		_draw_scene3(ci)
		return
	if _phase == PHASE_OUT and _out_from_phase == PHASE_SCENE3:
		_draw_scene3(ci)
		return
	if _phase == PHASE_OUT and _out_from_phase == PHASE_SCENE2:
		_draw_scene2(ci)
		return
	if _phase != PHASE_LOGO and _phase != PHASE_OUT:
		return
	if _pan_active:
		_draw_bg_layer(ci, 3, int(_bg_vofs[3]))
		if bool(_flygon.get("alive", false)) and int(_flygon.get("priority", 0)) == 3:
			_draw_flygon(ci)
		_draw_bg_layer(ci, 2, int(_bg_vofs[2]))
		_draw_bg_layer(ci, 1, int(_bg_vofs[1]))
		_draw_sparkles(ci)
		_draw_bg_layer(ci, 0, int(_bg_vofs[0]))
	else:
		_draw_sparkles(ci)
	if bool(_flygon.get("alive", false)) and int(_flygon.get("priority", 0)) != 3:
		_draw_flygon(ci)
	_draw_drops(ci)

# ---------------------------------------------------------------------------
# 画面同步
# ---------------------------------------------------------------------------

func _update_visuals() -> void:
	if _phase == PHASE_COPYRIGHT:
		if _copyright_rect != null:
			_copyright_rect.visible = true
		if _scene_bg != null:
			_scene_bg.visible = false
		if _emblem_rect != null:
			_emblem_rect.visible = false
		for s_v in _letters:
			((s_v as Dictionary)["node"] as TextureRect).visible = false
		var f := _phase_frames
		if f < COPYRIGHT_FADE_IN_FRAMES:
			_fade_color = Color(1, 1, 1)
			_fade_alpha = clampf(1.0 - float(f) / float(COPYRIGHT_FADE_IN_FRAMES), 0.0, 1.0)
		elif f < COPYRIGHT_HOLD_FRAMES:
			_fade_color = Color(1, 1, 1)
			_fade_alpha = 0.0
		else:
			_fade_color = Color(0, 0, 0)
			_fade_alpha = clampf(float(f - COPYRIGHT_HOLD_FRAMES) / float(COPYRIGHT_FADE_OUT_FRAMES), 0.0, 1.0)
	elif _phase == PHASE_LOGO:
		if _copyright_rect != null:
			_copyright_rect.visible = false
		if _scene_bg != null:
			_scene_bg.visible = not _pan_active
		if _stage != null:
			_stage.visible = true
			_stage.queue_redraw()
		_fade_color = Color(0, 0, 0)
		_fade_alpha = clampf(1.0 - float(_phase_frames) / float(SCENE1_FADE_IN_FRAMES), 0.0, 1.0)
		# 徽标
		var emb_visible := int(_emblem["state"]) == 1 or int(_emblem["state"]) == 2
		if _emblem_rect != null:
			_emblem_rect.visible = emb_visible
			var es := _letter_display_scale(_emblem)
			_emblem_rect.scale = Vector2(es, es)
		# 字母
		for s_v in _letters:
			var s: Dictionary = s_v as Dictionary
			var tr: TextureRect = s["node"] as TextureRect
			var st := int(s["state"])
			tr.visible = st >= 1 and st <= 5 and not bool(s["destroyed"])
			var ls := _letter_display_scale(s)
			tr.scale = Vector2(ls, ls)
			tr.position.x = GF_LOGO_CENTER_X + float(s["x_off"]) - GF_LETTER_SIZE * 0.5 + float(s["x2"])
	elif _phase == PHASE_OUT:
		_fade_color = Color(1, 1, 1)
		_fade_alpha = clampf(float(_out_elapsed) / float(FADE_OUT_FRAMES), 0.0, 1.0)
		if _stage != null:
			_stage.visible = true
			_stage.queue_redraw()
	elif _phase == PHASE_SCENE2:
		if _copyright_rect != null:
			_copyright_rect.visible = false
		if _emblem_rect != null:
			_emblem_rect.visible = false
		for s_v in _letters:
			((s_v as Dictionary)["node"] as TextureRect).visible = false
		if _scene_bg != null:
			_scene_bg.visible = false
		if _stage != null:
			_stage.visible = true
			_stage.queue_redraw()
		_fade_color = Color(1, 1, 1)
		var n := _s2_frame - S2_START_FRAME
		if n < 16:
			_fade_alpha = clampf(1.0 - float(n) / 16.0, 0.0, 1.0)
		elif _s2_frame <= S2_END_SCENE_2:
			_fade_alpha = 0.0
		elif _s2_frame <= S2_END_SCENE_2 + S2_FADE_OUT_FRAMES:
			_fade_alpha = clampf(float(_s2_frame - S2_END_SCENE_2) / float(S2_FADE_OUT_FRAMES), 0.0, 1.0)
		else:
			_fade_alpha = 1.0
	elif _phase == PHASE_SCENE3:
		if _copyright_rect != null:
			_copyright_rect.visible = false
		if _emblem_rect != null:
			_emblem_rect.visible = false
		for s_v in _letters:
			((s_v as Dictionary)["node"] as TextureRect).visible = false
		if _scene_bg != null:
			_scene_bg.visible = false
		if _stage != null:
			_stage.visible = true
			_stage.queue_redraw()
		_fade_alpha = 0.0
	if _fade_rect != null:
		_fade_rect.color = _fade_color
		_fade_rect.modulate.a = _fade_alpha
		_fade_rect.visible = _fade_alpha > 0.001

func _process(delta: float) -> void:
	_anim_time += delta
	_frame_accum += delta * FRAME_RATE
	var guard := 0
	while _frame_accum >= 1.0 and guard < 8:
		_frame_accum -= 1.0
		guard += 1
		_tick()
	_update_visuals()

## 测试 / 调试：手动推进 n 帧（每帧调用一次状态机，不依赖真实时间）。
func step_frames(n: int) -> void:
	for _i in n:
		_tick()
	_update_visuals()

# ---------------------------------------------------------------------------
# 状态查询（测试 / 调试）
# ---------------------------------------------------------------------------

func get_phase() -> int:
	return _phase

func get_phase_name() -> String:
	match _phase:
		PHASE_COPYRIGHT:
			return "copyright"
		PHASE_LOGO:
			return "logo"
		PHASE_OUT:
			return "out"
		PHASE_SCENE2:
			return "scene2"
		PHASE_SCENE3:
			return "scene3"
	return "unknown"

func get_phase_frames() -> int:
	return _phase_frames

func get_fade_alpha() -> float:
	return _fade_alpha

func get_fade_color() -> Color:
	return _fade_color

func is_copyright_visible() -> bool:
	return _copyright_rect != null and _copyright_rect.visible

func is_scene_bg_visible() -> bool:
	if _scene_bg != null and _scene_bg.visible:
		return true
	return _pan_active and (_phase == PHASE_LOGO or _phase == PHASE_OUT)

func is_emblem_visible() -> bool:
	return _emblem_rect != null and _emblem_rect.visible

func get_visible_letter_indices() -> Array:
	var out: Array = []
	for i in _letters.size():
		var s: Dictionary = _letters[i] as Dictionary
		var tr: TextureRect = s["node"] as TextureRect
		if tr.visible:
			out.append(i)
	return out

func get_letter_state(i: int) -> int:
	if i < 0 or i >= _letters.size():
		return -1
	return int((_letters[i] as Dictionary)["state"])

func get_letter_position(i: int) -> Vector2:
	if i < 0 or i >= _letters.size():
		return Vector2.ZERO
	return ((_letters[i] as Dictionary)["node"] as TextureRect).position

func get_letter_scale(i: int) -> float:
	if i < 0 or i >= _letters.size():
		return 1.0
	return _letter_display_scale(_letters[i] as Dictionary)

func get_emblem_scale() -> float:
	return _letter_display_scale(_emblem)

func has_started_out() -> bool:
	return _starting_out

func is_scene_switch_scheduled() -> bool:
	return _scene_switch_scheduled

func get_title_scene_path() -> String:
	return TITLE_SCENE

func get_next_scene_path() -> String:
	# 启动动画之后进入标题画面（开始游戏）。裂空座过场暂不接入链路。
	return TITLE_SCENE

# ---- Scene 1 后半状态查询（测试 / 调试） ----

func is_pan_active() -> bool:
	return _pan_active

func get_bg_vofs(idx: int) -> int:
	if idx < 0 or idx >= _bg_vofs.size():
		return 0
	return int(_bg_vofs[idx])

func get_drop_count() -> int:
	return _drops.size()

func get_drop_state(i: int) -> String:
	if i < 0 or i >= _drops.size():
		return "none"
	return str((_drops[i] as Dictionary)["cb"])

func get_drop_position(i: int) -> Vector2:
	if i < 0 or i >= _drops.size():
		return Vector2.ZERO
	var d: Dictionary = _drops[i] as Dictionary
	return Vector2(float(int(d["x"]) + int(d["x2"])), float(int(d["y"]) + int(d["y2"])))

func get_drop_scale(i: int) -> float:
	if i < 0 or i >= _drops.size():
		return 1.0
	var d: Dictionary = _drops[i] as Dictionary
	if str(d["cb"]) == "ripple" or str(d["cb"]) == "dead":
		for r_v in d["ripples"] as Array:
			var r: Dictionary = r_v as Dictionary
			if bool(r["visible"]) and bool(r["alive"]):
				return float(int(r["data2"])) / 256.0
		return 0.0
	var m: Array = d["upper"] as Array
	return sqrt(float(int(m[0]) * int(m[0]) + int(m[1]) * int(m[1]))) / 256.0

## 实际渲染到屏幕的视觉缩放：GBA 矩阵为逆变换，显示缩放 = 256 / 矩阵缩放
func get_drop_draw_scale(i: int) -> float:
	var s := get_drop_scale(i)
	return 1.0 / s if s > 0.0001 else 1.0

func get_drop_ripple_visible_count(i: int) -> int:
	if i < 0 or i >= _drops.size():
		return 0
	var n := 0
	for r_v in (_drops[i] as Dictionary)["ripples"] as Array:
		var r: Dictionary = r_v as Dictionary
		if bool(r["alive"]) and bool(r["visible"]):
			n += 1
	return n

func get_drop_ripple_delays(i: int) -> Array:
	var out: Array = []
	if i < 0 or i >= _drops.size():
		return out
	for r_v in (_drops[i] as Dictionary)["ripples"] as Array:
		out.append(int((r_v as Dictionary)["delay"]))
	return out

func get_sparkle_count() -> int:
	return _sparkles.size()

func get_sparkle_positions() -> Array:
	var out: Array = []
	for s_v in _sparkles:
		var sp: Dictionary = s_v as Dictionary
		out.append(Vector2(float(sp["x"]), float(sp["y"])))
	return out

func is_sparkle_task_active() -> bool:
	return bool(_sparkle_task.get("active", false))

func is_flygon_alive() -> bool:
	return bool(_flygon.get("alive", false))

func is_flygon_visible() -> bool:
	return bool(_flygon.get("alive", false)) and bool(_flygon.get("visible", false))

func get_flygon_state() -> int:
	return int(_flygon.get("state", -1))

func get_flygon_position() -> Vector2:
	return Vector2(float(int(_flygon.get("x", 0)) + int(_flygon.get("x2", 0))), float(int(_flygon.get("y", 0)) + int(_flygon.get("y2", 0))))

func get_flygon_scale() -> float:
	return float(int(_flygon.get("scale", 256))) / 256.0

func get_flygon_priority() -> int:
	return int(_flygon.get("priority", 0))

# ---- Scene 2（骑行段）状态查询（测试 / 调试） ----

func get_s2_frame() -> int:
	return _s2_frame

func is_s2_fade_out_started() -> bool:
	return _s2_fade_started

func is_s2_bg_frozen() -> bool:
	return _s2_bg_frozen

func get_s2_bg_hofs(idx: int) -> int:
	if idx < 0 or idx > 2:
		return 0
	return int((_s2_bg.get("hi", [0, 0, 8]) as Array)[idx])

func _s2_sprite_by_name(which: String) -> Dictionary:
	match which:
		"player":
			return _s2_player
		"bicycle":
			return _s2_bike
		"manectric":
			return _s2_manectric
		"torchic":
			return _s2_torchic
		"volbeat":
			return _s2_volbeat
		"flygon":
			return _s2_flygon2
	return {}

func get_s2_sprite_state(which: String) -> int:
	return int(_s2_sprite_by_name(which).get("state", -1))

func get_s2_sprite_pos(which: String) -> Vector2:
	var sp := _s2_sprite_by_name(which)
	if sp.is_empty():
		return Vector2.ZERO
	return Vector2(float(sp["x"]) + float(int(sp["x2"])), float(sp["y"]) + float(int(sp["y2"])))

func get_s2_sprite_base_pos(which: String) -> Vector2:
	var sp := _s2_sprite_by_name(which)
	if sp.is_empty():
		return Vector2.ZERO
	return Vector2(float(sp["x"]), float(sp["y"]))

func get_s2_sprite_anim(which: String) -> String:
	return str(_s2_sprite_by_name(which).get("anim", ""))

func get_s2_sprite_frame(which: String) -> int:
	return int(_s2_sprite_by_name(which).get("frame", 0))

func is_s2_sprite_alive(which: String) -> bool:
	return bool(_s2_sprite_by_name(which).get("alive", false))

func get_s2_tree_count() -> int:
	return _s2_trees.size()

func get_s2_tree_x(i: int) -> float:
	if i < 0 or i >= _s2_trees.size():
		return 0.0
	return float((_s2_trees[i] as Dictionary)["x"])

func get_s2_sprite_count() -> int:
	return _s2_sprites.size()

# ---- Scene 3（精灵球 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座）状态查询 ----

func get_s3_frame() -> int:
	return _s3_frame

func get_s3_stage() -> String:
	return _s3_stage

func get_s3_task() -> String:
	return _s3_task

func get_s3_pan() -> Vector2:
	return Vector2(float(_s3_pan.get("x", 0)), float(_s3_pan.get("y", 0)))

func get_s3_zoom() -> int:
	return int(_s3_pan.get("zoom", 0))

func get_s3_pan_angle() -> int:
	return int(_s3_pan.get("alpha", 0))

func get_s3_win_pos() -> int:
	return _s3_win_pos

func is_s3_fade_active() -> bool:
	return _s3_fade_active()

func get_s3_fade_y() -> int:
	return int(_s3_fade.get("y", 0))

func get_s3_fade_target() -> int:
	return int(_s3_fade.get("target", 0))

func get_s3_fade_color() -> Color:
	return _s3_fade.get("color", Color(0, 0, 0)) as Color

func get_s3_pokeball_alpha() -> int:
	return int(_s3_pb.get("alpha", 0)) & 0xFFFF

func get_s3_pokeball_zoom_div() -> int:
	return int(_s3_pb.get("zoom_div", 0))

func get_s3_groudon_state() -> int:
	return int(_s3_gr.get("state", -1))

func get_s3_groudon_glow() -> Color:
	return _s3_gr.get("glow_color", Color(0, 0, 0)) as Color

func get_s3_groudon_shake() -> int:
	return int(_s3_gr.get("y_shake", 0))

func get_s3_rock_count() -> int:
	return _s3_rocks.size()

func get_s3_rock_pos(i: int) -> Vector2:
	if i < 0 or i >= _s3_rocks.size():
		return Vector2.ZERO
	var r: Dictionary = _s3_rocks[i] as Dictionary
	return Vector2(float(r["x"]) + float(int(r["x2"])), float(r["y"]) + float(int(r["y2"])))

func get_s3_rock_state(i: int) -> int:
	if i < 0 or i >= _s3_rocks.size():
		return -1
	return int((_s3_rocks[i] as Dictionary)["state"])

func get_s3_kyogre_state() -> int:
	return int(_s3_ky.get("state", -1))

func get_s3_kyogre_glow() -> Color:
	return _s3_ky.get("glow_color", Color(0, 0, 0)) as Color

func get_s3_bubble_count() -> int:
	var n := 0
	for b_v in _s3_bubbles:
		if bool((b_v as Dictionary)["alive"]):
			n += 1
	return n

func get_s3_bubble_visible_count() -> int:
	var n := 0
	for b_v in _s3_bubbles:
		var b: Dictionary = b_v as Dictionary
		if bool(b["alive"]) and bool(b["visible"]):
			n += 1
	return n

func get_s3_bubble_positions() -> Array:
	var out: Array = []
	for b_v in _s3_bubbles:
		var b: Dictionary = b_v as Dictionary
		if not bool(b["alive"]):
			continue
		out.append(Vector2(float(b["x"]) + float(int(b["x2"])), float(b["y"]) + float(int(b["y2"]))))
	return out

func get_s3_bubble_delays() -> Array:
	var out: Array = []
	for b_v in _s3_bubbles:
		out.append(int((b_v as Dictionary)["delay"]))
	return out

func get_s3_bolt_alive_count() -> int:
	var n := 0
	for sp_v in _s3_bolts:
		if bool((sp_v as Dictionary)["alive"]):
			n += 1
	return n

func get_s3_bolt_visible_count() -> int:
	var n := 0
	for sp_v in _s3_bolts:
		var sp: Dictionary = sp_v as Dictionary
		if bool(sp["alive"]) and bool(sp["visible"]) and not bool(sp["anim_ended"]):
			n += 1
	return n

func get_s3_bolt_positions() -> Array:
	var out: Array = []
	for sp_v in _s3_bolts:
		var sp: Dictionary = sp_v as Dictionary
		if bool(sp["alive"]):
			out.append(Vector2(float(sp["x"]), float(sp["y"])))
	return out

func get_s3_sky_color() -> Color:
	return _s3_sky_color

func get_s3_bank5(idx: int) -> Color:
	if idx < 0 or idx >= _s3_bank5.size():
		return Color(0, 0, 0)
	return _s3_bank5[idx] as Color

func get_s3_cloud_pos() -> int:
	return int(_s3_cl.get("cloud_pos", 0))

func is_s3_orb_visible() -> bool:
	return not _s3_orb.is_empty() and bool(_s3_orb.get("alive", false)) and bool(_s3_orb.get("visible", false))

func get_s3_orb_scale() -> float:
	return float(int(_s3_orb.get("foo", 256))) / 256.0

func get_s3_orb_pos() -> Vector2:
	return Vector2(float(_s3_orb.get("x", 120.0)), float(_s3_orb.get("y", 88.0)))

func get_s3_attack_state() -> int:
	return int((_s3_rq.get("atk", {}) as Dictionary).get("state", -1))

# ---------------------------------------------------------------------------
# 音乐与交互
# ---------------------------------------------------------------------------

func toggle_music() -> bool:
	_music_enabled = not _music_enabled
	if _music_player != null:
		if _music_enabled:
			_music_player.stream_paused = false
			if not _music_player.playing:
				_music_player.play()
		else:
			_music_player.stream_paused = true
	return _music_enabled

func is_music_enabled() -> bool:
	return _music_enabled

func _primary_action() -> void:
	if _phase == PHASE_OUT:
		return
	_begin_out(true)

# 兼容通用调用：任意输入跳过开场直接进入标题
func skip_intro() -> void:
	_primary_action()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			accept_event()
			_primary_action()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_M:
			toggle_music()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_ESCAPE:
			get_tree().quit()
			return
		_primary_action()
	elif event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			_primary_action()

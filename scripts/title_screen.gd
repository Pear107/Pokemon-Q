extends Control

## 原版 GBA 标题画面（宝可梦绿宝石 美版 BPEE，pokeemerald src/title_screen.c 复刻）：
## 逻辑分辨率严格为 GBA 的 240×160，窗口默认 720×480（3× 整数放大，最近邻过滤）。
## 全部画面素材直接取自 pokeemerald 导出的原版图像（assets/gba/title/）：
##   pokemon_logo.png       Pokémon 标志（BG2 仿射层，256×64）
##   emerald_version.png    EMERALD VERSION 横幅（左右两半 64×32 精灵）
##   press_start.png        PRESS START / ©2005 GAME FREAK 字条（5×32×8 × 2 行）
##   logo_shine.png         标志扫光遮罩（64×64）
##   bg_rayquaza.png        Rayquaza 剪影 / 远景（BG0，256×256）
##   bg_rayquaza_mark.png   剪影标记色遮罩（原版调色板索引 15）
##   bg_clouds.png          云层（BG1，256×256，扫描线波浪滚动）
## 阶段流程与原版一致：
##   淡入 → 标志扫光（256 帧，期间 176 帧双扫光 / 64 帧单扫光）→
##   EMERALD VERSION 横幅下降 + 标志上滑（144 帧）→
##   PRESS START 闪烁（16 帧亮 / 16 帧灭）+ 云层滚动 + 剪影变色。
## 操作：任意键 / 点击 —— 前两阶段跳过，标题阶段淡出并进入主界面；M 音乐；Esc 退出。

signal started

const GBA_WIDTH := 240
const GBA_HEIGHT := 160
const WINDOW_SCALE := 3
const FRAME_RATE := 60.0

const MAIN_SCENE := "res://scenes/main.tscn"
const BIRCH_SCENE := "res://scenes/birch_speech.tscn"
const MUSIC_PATH := "res://assets/audio/title_theme.wav"
const ASSET_DIR := "res://assets/gba/title/"

const PHASE_FADE_IN := 0
const PHASE_LOGO := 1
const PHASE_VERSION := 2
const PHASE_TITLE := 3
const PHASE_OUT := 4

const SHINE_MODE_NONE := 0
const SHINE_MODE_SINGLE_NO_BG := 1
const SHINE_MODE_DOUBLE := 2
const SHINE_MODE_SINGLE := 3

const LOGO_PHASE_FRAMES := 256
const VERSION_PHASE_FRAMES := 144
const FADE_IN_FRAMES := 20
const FADE_OUT_FRAMES := 24
const LOGO_X := 29
const LOGO_Y_START := 32
const LOGO_SHINE_Y := 68
const VERSION_LEFT_X := 98
const VERSION_RIGHT_X := 162
const VERSION_Y_START := 2
const VERSION_Y_GOAL := 66
const PRESS_X := 64
const PRESS_Y := 108
const COPYRIGHT_Y := 148
# 原版精灵坐标为“中心点”（CreateSprite 的 x/y + OAM centerToCornerVec）：
# EMERALD VERSION 两半各 64×32，节点左上角 = 中心 − (32, 16)。
const VERSION_DRAW_OFFSET := Vector2(-32, -16)
# PRESS START / 版权行原版为 5 段 32×8 精灵，按真实 ROM 抓帧对齐导出字条的左上角偏移。
const BANNER_DRAW_OFFSET := Vector2(-24, -4)
const SHINE_SPEED := 4.0
const SHINE_FAST_SPEED := 8.0
const SHINE_EXIT_X := 272.0
const DISPLAY_WIDTH := 240

const LOGO_SHADER_CODE := """shader_type canvas_item;

uniform sampler2D shine_tex : filter_nearest;
uniform float shine_x_a = -1000.0;
uniform float shine_x_b = -1000.0;
uniform float logo_y = 0.0;
uniform float boost = 0.0;

void fragment() {
    vec4 c = texture(TEXTURE, UV);
    if (c.a > 0.01) {
        vec3 rgb = c.rgb + (vec3(1.0) - c.rgb) * boost;
        vec2 local = UV * vec2(256.0, 64.0);
        vec2 sp_a = local - vec2(shine_x_a - 29.0, 68.0 - logo_y);
        if (sp_a.x >= 0.0 && sp_a.x < 64.0 && sp_a.y >= 0.0 && sp_a.y < 64.0) {
            float sa = texture(shine_tex, sp_a / 64.0).a;
            if (sa > 0.01) {
                rgb = mix(rgb, vec3(1.0), clamp(sa * 1.25, 0.0, 1.0) * 0.95);
            }
        }
        vec2 sp_b = local - vec2(shine_x_b - 29.0, 68.0 - logo_y);
        if (sp_b.x >= 0.0 && sp_b.x < 64.0 && sp_b.y >= 0.0 && sp_b.y < 64.0) {
            float sb = texture(shine_tex, sp_b / 64.0).a;
            if (sb > 0.01) {
                rgb = mix(rgb, vec3(1.0), clamp(sb * 1.25, 0.0, 1.0) * 0.95);
            }
        }
        c.rgb = rgb;
    }
    COLOR = c;
}
"""

const CLOUD_SHADER_CODE := """shader_type canvas_item;

// 原版标题画面 BG1（云层）以 BLDCNT=TGT1_BG1|EFFECT_BLEND|TGT2_BG0|TGT2_BD、
// BLDALPHA_BLEND(6, 15) 半透明叠在 BG0（Rayquaza/标记色）或黑色 backdrop 之上：
//   out = (cloud * 6 + bg0 * 15) / 16（整数截断）。
// 扫描线波浪（ScanlineEffect_InitWave(0,160,4,4,0,BG1HOFS)）：
//   dx(y) = trunc(sin(2π * 4 * (y + frame) / 256) * 4)，每帧相位 +1 扫描线。
uniform sampler2D cloud_tex : repeat_enable, filter_nearest;
uniform sampler2D ray_tex : repeat_enable, filter_nearest;
uniform sampler2D ray_mark_tex : repeat_enable, filter_nearest;
uniform vec3 marking_color = vec3(0.0, 0.2903226, 0.3870968);
uniform float scroll_y = 0.0;
uniform float wave_frame = 0.0;

void fragment() {
    vec2 px = floor(UV * vec2(240.0, 160.0));
    // BG0：Rayquaza 远景 + 索引 15 标记色（透明处为黑色 backdrop）
    vec2 bg_uv = (mod(px, 256.0) + 0.5) / 256.0;
    vec4 ray = texture(ray_tex, bg_uv);
    vec4 mark = texture(ray_mark_tex, bg_uv);
    vec3 bg0 = ray.a > 0.5 ? ray.rgb : vec3(0.0);
    if (mark.a > 0.5) {
        bg0 = marking_color;
    }
    // BG1：云层（256×256 回绕）+ BG1HOFS 扫描线波浪 + BG1VOFS 垂直滚动
    float dx = trunc(sin((px.y + wave_frame) * 0.09817477) * 4.0);
    vec2 tuv = vec2(mod(px.x + dx, 256.0), mod(px.y + scroll_y, 256.0));
    vec4 cl = texture(cloud_tex, (tuv + 0.5) / 256.0);
    if (cl.a > 0.5) {
        vec3 mixed = floor((cl.rgb * 6.0 + bg0 * 15.0) / 16.0 * 255.0 + 0.001) / 255.0;
        COLOR = vec4(mixed, 1.0);
    } else {
        COLOR = vec4(bg0, 1.0);
    }
}
"""

## 测试可将此项设为 false：start_game 只进入淡出完成态，不真正切换场景。
var change_scene_on_start: bool = true

var _phase: int = PHASE_FADE_IN
var _phase_frames: int = 0
var _logo_counter: int = LOGO_PHASE_FRAMES
var _version_counter: int = VERSION_PHASE_FRAMES
var _logo_shift: float = float(LOGO_Y_START)
var _version_y: float = float(VERSION_Y_START)
var _version_alpha: float = 0.0
var _blend_idx: int = 64
var _bg_bright: int = 0
var _bg_flash: bool = false
var _shines: Array = []
var _boost: float = 0.75
var _fade_alpha: float = 1.0
var _out_elapsed: int = 0
var _sky_visible: bool = false
var _tbg1_y: int = 0
var _cloud_scroll: int = 0
var _cloud_frame: int = 0
var _marking_color: Color = Color(0.0, 9.0 / 31.0, 12.0 / 31.0)
var _press_timer: int = 0
var _press_visible: bool = true
var _frame_accum: float = 0.0
var _anim_time: float = 0.0

var _music_player: AudioStreamPlayer = null
var _music_enabled: bool = true
var _starting: bool = false
var _started: bool = false
var _scene_switch_scheduled: bool = false

var _tex_logo: Texture2D = null
var _tex_version: Texture2D = null
var _tex_press: Texture2D = null
var _tex_shine: Texture2D = null
var _tex_ray: Texture2D = null
var _tex_ray_mark: Texture2D = null
var _tex_clouds: Texture2D = null

var _bg_rect: ColorRect = null
var _ray_rect: TextureRect = null
var _ray_mark_rect: TextureRect = null
var _cloud_rect: ColorRect = null
var _logo_rect: TextureRect = null
var _version_left: TextureRect = null
var _version_right: TextureRect = null
var _press_rect: TextureRect = null
var _copyright_rect: TextureRect = null
var _fade_rect: ColorRect = null
var _logo_mat: ShaderMaterial = null
var _cloud_mat: ShaderMaterial = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_apply_gba_display()
	_load_textures()
	_build_nodes()
	_load_music()
	_enter_fade_in()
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
# 素材与节点
# ---------------------------------------------------------------------------

func _load_textures() -> void:
	_tex_logo = _load_tex("pokemon_logo.png")
	_tex_version = _load_tex("emerald_version.png")
	_tex_press = _load_tex("press_start.png")
	_tex_shine = _load_tex("logo_shine.png")
	_tex_ray = _load_tex("bg_rayquaza.png")
	_tex_ray_mark = _load_tex("bg_rayquaza_mark.png")
	_tex_clouds = _load_tex("bg_clouds.png")

func _load_tex(file_name: String) -> Texture2D:
	var path := ASSET_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func get_asset_paths() -> Array[String]:
	var out: Array[String] = []
	for f in ["pokemon_logo.png", "emerald_version.png", "press_start.png", "logo_shine.png",
			"bg_rayquaza.png", "bg_rayquaza_mark.png", "bg_clouds.png"]:
		out.append(ASSET_DIR + f)
	return out

func assets_loaded_ok() -> bool:
	if _tex_logo == null or _tex_version == null or _tex_press == null or _tex_shine == null:
		return false
	if _tex_ray == null or _tex_ray_mark == null or _tex_clouds == null:
		return false
	return _tex_logo.get_size() == Vector2(256, 64) and _tex_version.get_size() == Vector2(128, 32) \
		and _tex_press.get_size() == Vector2(160, 24) and _tex_shine.get_size() == Vector2(64, 64) \
		and _tex_ray.get_size() == Vector2(256, 256) and _tex_ray_mark.get_size() == Vector2(256, 256) \
		and _tex_clouds.get_size() == Vector2(256, 256)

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

func _mk_atlas(tex: Texture2D, region: Rect2) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = region
	return at

func _build_nodes() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.name = "Backdrop"
	_bg_rect.color = Color(0, 0, 0, 1)
	_bg_rect.position = Vector2.ZERO
	_bg_rect.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	# BG0：Rayquaza 剪影 / 远景
	_ray_rect = _mk_tex_rect(_tex_ray, Vector2.ZERO, Vector2(256, 256), "BgRayquaza")
	_ray_rect.visible = false
	_ray_mark_rect = _mk_tex_rect(_tex_ray_mark, Vector2.ZERO, Vector2(256, 256), "BgRayquazaMark")
	_ray_mark_rect.visible = false

	# BG1：云层（着色器负责垂直滚动 + 扫描线波浪）
	_cloud_rect = ColorRect.new()
	_cloud_rect.name = "BgClouds"
	_cloud_rect.position = Vector2.ZERO
	_cloud_rect.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_cloud_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cloud_mat = ShaderMaterial.new()
	var cloud_sh := Shader.new()
	cloud_sh.code = CLOUD_SHADER_CODE
	_cloud_mat.shader = cloud_sh
	_cloud_mat.set_shader_parameter("cloud_tex", _tex_clouds)
	_cloud_mat.set_shader_parameter("ray_tex", _tex_ray)
	_cloud_mat.set_shader_parameter("ray_mark_tex", _tex_ray_mark)
	_cloud_mat.set_shader_parameter("marking_color", Vector3(_marking_color.r, _marking_color.g, _marking_color.b))
	_cloud_mat.set_shader_parameter("scroll_y", 0.0)
	_cloud_mat.set_shader_parameter("wave_frame", 0.0)
	_cloud_rect.material = _cloud_mat
	_cloud_rect.visible = false
	add_child(_cloud_rect)

	# BG2：Pokémon 标志（着色器负责扫光与亮度）
	_logo_rect = _mk_tex_rect(_tex_logo, Vector2(LOGO_X, LOGO_Y_START), Vector2(256, 64), "Logo")
	_logo_mat = ShaderMaterial.new()
	var logo_sh := Shader.new()
	logo_sh.code = LOGO_SHADER_CODE
	_logo_mat.shader = logo_sh
	_logo_mat.set_shader_parameter("shine_tex", _tex_shine)
	_logo_mat.set_shader_parameter("shine_x_a", -1000.0)
	_logo_mat.set_shader_parameter("shine_x_b", -1000.0)
	_logo_mat.set_shader_parameter("logo_y", float(LOGO_Y_START))
	_logo_mat.set_shader_parameter("boost", 0.75)
	_logo_rect.material = _logo_mat

	# EMERALD VERSION 横幅（左右各 64×32）
	_version_left = _mk_tex_rect(_mk_atlas(_tex_version, Rect2(0, 0, 64, 32)),
		Vector2(VERSION_LEFT_X, VERSION_Y_START) + VERSION_DRAW_OFFSET, Vector2(64, 32), "VersionLeft")
	_version_right = _mk_tex_rect(_mk_atlas(_tex_version, Rect2(64, 0, 64, 32)),
		Vector2(VERSION_RIGHT_X, VERSION_Y_START) + VERSION_DRAW_OFFSET, Vector2(64, 32), "VersionRight")
	_version_left.visible = false
	_version_right.visible = false

	# PRESS START 与版权字条（原版 5 段 32×8 拼接为 160×8）
	_press_rect = _mk_tex_rect(_mk_atlas(_tex_press, Rect2(0, 0, 160, 8)),
		Vector2(PRESS_X, PRESS_Y) + BANNER_DRAW_OFFSET, Vector2(160, 8), "PressStart")
	_copyright_rect = _mk_tex_rect(_mk_atlas(_tex_press, Rect2(0, 8, 160, 16)),
		Vector2(PRESS_X, COPYRIGHT_Y) + BANNER_DRAW_OFFSET, Vector2(160, 16), "Copyright")
	_press_rect.visible = false
	_copyright_rect.visible = false

	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(1, 1, 1, 1)
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(GBA_WIDTH, GBA_HEIGHT)
	_fade_rect.modulate.a = 1.0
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
	_music_player.name = "TitleMusic"
	_music_player.stream = stream
	_music_player.volume_db = -7.0
	add_child(_music_player)
	if _music_enabled:
		_music_player.play()

# ---------------------------------------------------------------------------
# 阶段状态机（按原版 60fps 逐帧推进）
# ---------------------------------------------------------------------------

func _enter_fade_in() -> void:
	_phase = PHASE_FADE_IN
	_phase_frames = 0
	_fade_alpha = 1.0
	_logo_shift = float(LOGO_Y_START)
	_boost = 0.75
	_sky_visible = false
	_version_alpha = 0.0
	_shines.clear()
	_bg_bright = 0
	_bg_flash = false

func _enter_logo_phase() -> void:
	_phase = PHASE_LOGO
	_phase_frames = 0
	_logo_counter = LOGO_PHASE_FRAMES
	_logo_shift = float(LOGO_Y_START)
	_boost = 0.75
	_bg_bright = 0
	_bg_flash = false
	_sky_visible = false
	_shines.clear()
	_start_shine(SHINE_MODE_SINGLE_NO_BG)

func _tick_logo_phase() -> void:
	if _logo_counter <= 0:
		_enter_version_phase()
		return
	_bg_flash = false
	var frame_num := _logo_counter
	if frame_num == 176:
		_start_shine(SHINE_MODE_DOUBLE)
	elif frame_num == 64:
		_start_shine(SHINE_MODE_SINGLE)
	_update_shines()
	_logo_counter -= 1

func _start_shine(mode: int) -> void:
	if mode == SHINE_MODE_SINGLE_NO_BG:
		_shines.append({"x": 0.0, "speed": SHINE_SPEED, "bg": false, "visible": true})
	elif mode == SHINE_MODE_SINGLE:
		_shines.append({"x": 0.0, "speed": SHINE_SPEED, "bg": true, "visible": true})
	elif mode == SHINE_MODE_DOUBLE:
		# 不可见的常规扫光精灵只负责背景亮度 / 闪绿；另两只双速扫光掠过标志
		_shines.append({"x": 0.0, "speed": SHINE_SPEED, "bg": true, "visible": false})
		_shines.append({"x": 0.0, "speed": SHINE_FAST_SPEED, "bg": false, "visible": true})
		_shines.append({"x": -80.0, "speed": SHINE_FAST_SPEED, "bg": false, "visible": true})

func _update_shines() -> void:
	var alive: Array = []
	for s_v in _shines:
		var s: Dictionary = s_v as Dictionary
		var x: float = float(s["x"])
		if x >= SHINE_EXIT_X:
			if bool(s["bg"]):
				_bg_bright = 0
			continue
		if bool(s["bg"]):
			if x < 120.0:
				_bg_bright = mini(31, _bg_bright + 2)
			else:
				_bg_bright = maxi(0, _bg_bright - 2)
			if x == 132.0 or x == 136.0 or x == 140.0 or x == 144.0:
				_bg_flash = true
		s["x"] = x + float(s["speed"])
		alive.append(s)
	_shines = alive

func _enter_version_phase() -> void:
	_phase = PHASE_VERSION
	_phase_frames = 0
	_version_counter = VERSION_PHASE_FRAMES
	_version_y = float(VERSION_Y_START)
	_version_alpha = 0.0
	_blend_idx = 64
	_logo_shift = float(LOGO_Y_START)
	_boost = 0.0
	_bg_bright = 0
	_bg_flash = false
	_sky_visible = false
	_shines.clear()
	# 清掉扫光遗留背景色
	_bg_bright = 0

func _tick_version_phase() -> void:
	if _version_counter <= 0:
		_enter_title_phase()
		return
	_version_counter -= 1
	if _version_y < float(VERSION_Y_GOAL):
		_version_y += 1.0
	_blend_idx = maxi(0, _blend_idx - 1)
	_version_alpha = clampf(float(31 - _blend_idx) / 16.0, 0.0, 1.0)
	if (_version_counter & 1) == 0 and _logo_shift > 0.0:
		_logo_shift = maxf(0.0, _logo_shift - 1.0)

func _enter_title_phase() -> void:
	_phase = PHASE_TITLE
	_phase_frames = 0
	_logo_shift = 0.0
	_version_y = float(VERSION_Y_GOAL)
	_version_alpha = 1.0
	_boost = 0.0
	_bg_bright = 0
	_bg_flash = false
	_shines.clear()
	_sky_visible = true
	_tbg1_y = 0
	_cloud_scroll = 0
	_cloud_frame = 0
	_press_timer = 0
	_press_visible = true
	_marking_color = marking_color_for(0)

func _tick_title_phase() -> void:
	_phase_frames += 1
	if (_phase_frames & 1) != 0:
		_tbg1_y += 1
		_cloud_scroll = _tbg1_y >> 1
	_cloud_frame = _phase_frames
	if _phase_frames % 4 == 0:
		_marking_color = marking_color_for(_phase_frames)
	_press_timer += 1
	_press_visible = (_press_timer & 16) != 0

func marking_color_for(frame_num: int) -> Color:
	# 原版 UpdateLegendaryMarkingColor：intensity = 0.5*cos(frame*π/128)+0.5
	var intensity := 0.5 * cos(float(frame_num) * PI / 128.0) + 0.5
	intensity = clampf(intensity, 0.0, 1.0)
	var r := 31 - int(floor(intensity * 31.0))
	var g := 31 - int(floor(intensity * 22.0))
	return Color(float(r) / 31.0, float(g) / 31.0, 12.0 / 31.0)

func _tick() -> void:
	match _phase:
		PHASE_FADE_IN:
			_phase_frames += 1
			_fade_alpha = clampf(1.0 - float(_phase_frames) / float(FADE_IN_FRAMES), 0.0, 1.0)
			if _phase_frames >= FADE_IN_FRAMES:
				_enter_logo_phase()
		PHASE_LOGO:
			_tick_logo_phase()
		PHASE_VERSION:
			_tick_version_phase()
		PHASE_TITLE:
			_tick_title_phase()
		PHASE_OUT:
			_out_elapsed += 1
			_fade_alpha = clampf(float(_out_elapsed) / float(FADE_OUT_FRAMES), 0.0, 1.0)
			if _out_elapsed >= FADE_OUT_FRAMES and not _scene_switch_scheduled:
				_scene_switch_scheduled = true
				if _music_player != null:
					_music_player.stop()
				if change_scene_on_start:
					# PRESS START 后进入原版主菜单（CONTINUE / NEW GAME），随后新游戏开场或读取存档。
					Engine.set_meta("show_main_menu", true)
					get_tree().change_scene_to_file(BIRCH_SCENE)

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

func skip_to_phase3() -> void:
	if _starting or _phase >= PHASE_TITLE:
		return
	_shines.clear()
	_bg_bright = 0
	_bg_flash = false
	_enter_title_phase()
	_update_visuals()

# ---------------------------------------------------------------------------
# 画面表现同步
# ---------------------------------------------------------------------------

func _update_visuals() -> void:
	if _bg_rect != null:
		if _phase == PHASE_LOGO:
			if _bg_flash:
				_bg_rect.color = Color(24.0 / 31.0, 1.0, 12.0 / 31.0, 1.0)
			else:
				var g := float(_bg_bright) / 31.0
				_bg_rect.color = Color(g, g, g, 1.0)
		else:
			_bg_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	if _ray_rect != null:
		_ray_rect.visible = _sky_visible
	if _ray_mark_rect != null:
		_ray_mark_rect.visible = _sky_visible
		_ray_mark_rect.modulate = _marking_color
	if _cloud_rect != null:
		_cloud_rect.visible = _sky_visible
		if _cloud_mat != null:
			_cloud_mat.set_shader_parameter("scroll_y", float(_cloud_scroll))
			_cloud_mat.set_shader_parameter("wave_frame", float(_cloud_frame))
			_cloud_mat.set_shader_parameter("marking_color", Vector3(_marking_color.r, _marking_color.g, _marking_color.b))
	if _logo_rect != null:
		_logo_rect.visible = _phase != PHASE_FADE_IN
		_logo_rect.position = Vector2(float(LOGO_X), _logo_shift)
		if _logo_mat != null:
			var sx_a := -1000.0
			var sx_b := -1000.0
			var found := 0
			for s_v in _shines:
				var s: Dictionary = s_v as Dictionary
				if not bool(s["visible"]):
					continue
				var x: float = float(s["x"])
				if x >= SHINE_EXIT_X:
					continue
				if found == 0:
					sx_a = x
				elif found == 1:
					sx_b = x
				found += 1
			_logo_mat.set_shader_parameter("shine_x_a", sx_a)
			_logo_mat.set_shader_parameter("shine_x_b", sx_b)
			_logo_mat.set_shader_parameter("logo_y", _logo_shift)
			_logo_mat.set_shader_parameter("boost", _boost)
	if _version_left != null:
		_version_left.visible = _phase >= PHASE_VERSION and _phase != PHASE_FADE_IN
		_version_left.position = Vector2(float(VERSION_LEFT_X), _version_y) + VERSION_DRAW_OFFSET
		_version_left.modulate = Color(1, 1, 1, _version_alpha)
	if _version_right != null:
		_version_right.visible = _version_left.visible
		_version_right.position = Vector2(float(VERSION_RIGHT_X), _version_y) + VERSION_DRAW_OFFSET
		_version_right.modulate = Color(1, 1, 1, _version_alpha)
	if _press_rect != null:
		_press_rect.visible = _phase >= PHASE_TITLE and _phase != PHASE_FADE_IN and _press_visible
	if _copyright_rect != null:
		_copyright_rect.visible = _phase >= PHASE_TITLE and _phase != PHASE_FADE_IN
	if _fade_rect != null:
		_fade_rect.modulate.a = _fade_alpha
		_fade_rect.visible = _fade_alpha > 0.001

# ---------------------------------------------------------------------------
# 状态查询（测试 / 调试）
# ---------------------------------------------------------------------------

func get_phase() -> int:
	return _phase

func get_phase_name() -> String:
	match _phase:
		PHASE_FADE_IN:
			return "fade_in"
		PHASE_LOGO:
			return "logo"
		PHASE_VERSION:
			return "version"
		PHASE_TITLE:
			return "title"
		PHASE_OUT:
			return "out"
	return "unknown"

func get_press_start_visible() -> bool:
	return _press_visible and _phase >= PHASE_TITLE and _phase != PHASE_FADE_IN

func get_logo_screen_pos() -> Vector2:
	return Vector2(float(LOGO_X), _logo_shift)

func get_version_pos_y() -> float:
	return _version_y

func get_version_alpha() -> float:
	return _version_alpha

func get_cloud_scroll() -> int:
	return _cloud_scroll

func get_marking_color() -> Color:
	return _marking_color

func get_backdrop_color() -> Color:
	return _bg_rect.color if _bg_rect != null else Color.BLACK

func get_visible_shine_positions() -> Array:
	var out: Array = []
	for s_v in _shines:
		var s: Dictionary = s_v as Dictionary
		if bool(s["visible"]) and float(s["x"]) < SHINE_EXIT_X:
			out.append(float(s["x"]))
	return out

func get_shine_y() -> float:
	return float(LOGO_SHINE_Y)

func get_fade_alpha() -> float:
	return _fade_alpha

func has_started() -> bool:
	return _started

func is_starting() -> bool:
	return _starting

func is_sky_visible() -> bool:
	return _sky_visible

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

func get_music_button_text() -> String:
	return "♪ 音乐：开" if _music_enabled else "♪ 音乐：关"

func _primary_action() -> void:
	if _starting:
		return
	if _phase < PHASE_TITLE:
		skip_to_phase3()
	else:
		start_game()

func start_game() -> void:
	if _starting:
		return
	_starting = true
	_started = true
	_phase = PHASE_OUT
	_out_elapsed = 0
	_fade_alpha = 0.0
	started.emit()
	if not change_scene_on_start:
		_fade_alpha = 1.0
		if _music_player != null:
			_music_player.stop()
	_update_visuals()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			accept_event()
			_primary_action()

func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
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

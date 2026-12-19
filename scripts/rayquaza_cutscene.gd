extends Control

## 原版裂空座过场动画（pokeemerald src/rayquaza_scene.c，宝可梦绿宝石 美版 BPEE 复刻）。
## 位于开场 intro.c（Scene 0–3）之后、标题画面之前，共 5 段：
##   Scene 1 RAY_ANIM_DUO_FIGHT   : 固拉多 / 盖欧卡雷雨中对峙（扫描线云层波浪、雨、闪电、末尾摇镜淡出）
##   Scene 2 RAY_ANIM_TAKES_FLIGHT: 裂空座越肩起飞（affine BG 放大飞入 → 上下浮动 → 飞离），烟雾粒子
##   Scene 3 RAY_ANIM_DESCENDS   : 裂空座穿聚光灯降临（光柱逐行揭示 + 精灵加速下降）
##   Scene 4 RAY_ANIM_CHARGES     : 裂空座俯冲蓄力（黄球 / 蓝纹滚动、镜头震动、先后退再俯冲）
##   Scene 5 RAY_ANIM_CHASES_AWAY : 裂空座悬停咆哮，金色光环推开固拉多 / 盖欧卡退场，双神溅水消失
##
## 逻辑分辨率 240×160，窗口 720×480（3× 整数放大，最近邻）。素材由
## tools/export_gba_intro_assets.py 从 pokeemerald graphics/rayquaza_scene/ 导出。

signal finished

const GBA_WIDTH := 240
const GBA_HEIGHT := 160
const WINDOW_SCALE := 3
const FRAME_RATE := 60.0

const ASSET_DIR := "res://assets/gba/intro/"
const TITLE_SCENE := "res://scenes/title.tscn"
const MUSIC_PATH := "res://assets/audio/title_theme.wav"

const STAGE_DUO := "duo"
const STAGE_FLIGHT := "flight"
const STAGE_DESCEND := "descend"
const STAGE_CHARGES := "charges"
const STAGE_CHASES := "chases"
const STAGE_DONE := "done"

const C_BLACK := Color8(0, 0, 0)
const C_WHITE := Color(1, 1, 1)
const C_WHITEALPHA := Color8(31, 31, 31)

# ---- 素材清单（29 张）----
const ASSET_NAMES := [
    "rq1_clouds1", "rq1_clouds2", "rq1_clouds3",
    "rq1_groudon", "rq1_groudon_shoulder", "rq1_groudon_claw",
    "rq1_kyogre", "rq1_kyogre_pectoral_fin", "rq1_kyogre_dorsal_fin",
    "rq2_bg", "rq2_rayquaza", "rq2_smoke",
    "rq3_bg", "rq3_light", "rq3_rayquaza", "rq3_rayquaza_tail",
    "rq4_bg", "rq4_orbs", "rq4_streaks", "rq4_rayquaza",
    "rq5_light", "rq5_bg", "rq5_ring",
    "rq5_groudon", "rq5_groudon_tail", "rq5_kyogre", "rq5_rayquaza",
    "rq5_rayquaza_tail", "rq5_kyogre_splash",
]

var _textures: Dictionary = {}
var _stage: String = STAGE_DUO
var _frame: int = 0          # 全局帧
var _stage_frame: int = 0    # 当前段内帧（对应各 Task 的 tTimer / 状态计时）
var _state: int = 0          # 当前段状态
var _scene_switch_scheduled := false
var change_scene_on_start: bool = true
var _frame_accum: float = 0.0

# 淡入淡出（精确复刻 palette.c）
var _fade: Dictionary = {}
# 闪电 gradual flash：bg 白闪 y（16→0），obj 黑闪 y（16→0）
var _flash_bg: int = 0
var _flash_obj: int = 0
var _flash_bg_dir: int = -2
var _flash_obj_dir: int = -2

# ---- Scene 1 状态 ----
var _duo_rain_x: int = 0
var _duo_rain_y: int = 0
var _duo_cloud: Array = [0, 0, 0, 0, 0, 0]
var _duo_groudon_x: int = 98
var _duo_kyogre_x: int = 126
var _duo_pan: int = 0
var _duo_lightning_kind: int = 0  # 0 none, 1 short, 2 from16, 3 long
var _duo_anim_tick: int = 0

# ---- Scene 2 状态 ----
var _fl_scale: int = 0
var _fl_scale_speed: int = 0
var _fl_y: int = 0
var _fl_y_speed: int = 0
var _fl_y_offset: int = 0
var _fl_y_dir: int = -1
var _fl_smokes: Array = []
var _fl_smoke_created: int = 0

# ---- Scene 3 状态 ----
var _ds_light_line: int = 0
var _ds_light_timer: int = 0
var _ds_ray_x2: int = 0
var _ds_ray_y2: int = 0
var _ds_ray_tick: int = 0
var _ds_x_period: int = 12
var _ds_y_period: int = 8
var _ds_ray_alive: bool = false

# ---- Scene 4 状态 ----
var _ch_orbs_x: int = 0
var _ch_orbs_y: int = 0
var _ch_streak_x: int = 0
var _ch_streak_y: int = 0
var _ch_shake_x: int = 0
var _ch_shake_y: int = 0
var _ch_fly: int = 0
var _ch_fly_dir: int = -1
var _ch_fly_active: bool = false

# ---- Scene 5 状态 ----
var _aw_groudon_x: int = 64
var _aw_groudon_y: int = 120
var _aw_kyogre_x: Array = [160, 192, 224]
var _aw_ray_x: int = 120
var _aw_ray_y: int = -65
var _aw_ray_frame: int = 0     # 裂空座动画帧计数（对应 sTimer）
var _aw_ray_anim: int = 0      # 0 flyingDown 1 arriving 2 floating 3 shouting
var _aw_leaving: bool = false
var _aw_leave_tick: int = 0
var _aw_ring_active: bool = false
var _aw_ring_scale: int = 0
var _aw_ring_count: int = 0
var _aw_ring_timer: int = 0
var _aw_blend_hi: int = 0
var _aw_blend_lo: int = 0
var _aw_blend_hi_dir: int = 1
var _aw_blend_lo_dir: int = 1

# 烟雾坐标（scene2）
const SMOKE_COORDS: Array = [
    [-1, 5], [-3, -4], [5, -3], [-7, 2], [-9, -1],
    [1, -5], [3, 4], [-5, 3], [7, -2], [9, 1],
]


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_STOP
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    clip_contents = true
    _apply_gba_display()
    _load_assets()

func set_change_scene_on_start(v: bool) -> void:
    change_scene_on_start = v

func set_title_scene_path(_p: String) -> void:
    pass

func get_title_scene_path() -> String:
    return TITLE_SCENE

func get_cutscene_scene_path() -> String:
    return "res://scenes/rayquaza_cutscene.tscn"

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
    for n in ASSET_NAMES:
        _textures[n] = _load_tex(n)

func get_asset_paths() -> Array[String]:
    var out: Array[String] = []
    for n in ASSET_NAMES:
        out.append(ASSET_DIR + n + ".png")
    out.append(ASSET_DIR + "rq_meta.json")
    return out

func assets_loaded_ok() -> bool:
    for n in ASSET_NAMES:
        if _textures.get(n) == null:
            return false
    return true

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

func step_frames(n: int) -> void:
    for _i in n:
        _tick()
    queue_redraw()

func _draw() -> void:
    if _stage == STAGE_DUO:
        _draw_duo()
    elif _stage == STAGE_FLIGHT:
        _draw_flight()
    elif _stage == STAGE_DESCEND:
        _draw_descend()
    elif _stage == STAGE_CHARGES:
        _draw_charges()
    elif _stage == STAGE_CHASES:
        _draw_chases()
    _draw_flash_overlay()

func _tick() -> void:
    if _stage == STAGE_DONE:
        return
    _frame += 1
    _fade_update()
    _tick_flash()
    var gate := not _fade_active()
    match _stage:
        STAGE_DUO: _tick_duo(gate)
        STAGE_FLIGHT: _tick_flight(gate)
        STAGE_DESCEND: _tick_descend(gate)
        STAGE_CHARGES: _tick_charges(gate)
        STAGE_CHASES: _tick_chases(gate)
    queue_redraw()

func _next_stage(stage: String) -> void:
    _stage = stage
    _stage_frame = 0
    _state = 0
    _flash_bg = 0
    _flash_obj = 0
    _init_stage()

func _init_stage() -> void:
    match _stage:
        STAGE_FLIGHT: _init_flight()
        STAGE_DESCEND: _init_descend()
        STAGE_CHARGES: _init_charges()
        STAGE_CHASES: _init_chases()
        STAGE_DONE: _finish_cutscene()

func _finish_cutscene() -> void:
    _scene_switch_scheduled = true
    finished.emit()
    if change_scene_on_start:
        get_tree().change_scene_to_file(TITLE_SCENE)

# ---------------------------------------------------------------------------
# 调色板淡入淡出（与 intro_screen.gd 完全一致的 palette.c 语义）
# ---------------------------------------------------------------------------
func _start_fade(color: Color, start_y: int, target_y: int, delay: int = 0) -> void:
    if _fade_active():
        return
    _fade = {
        "active": true, "y": start_y, "target": target_y,
        "delay": delay, "delay_c": delay,
        "toggle": false, "finishing": false, "finish_c": 0, "color": color,
    }
    _fade_update()

func _fade_active() -> bool:
    return not _fade.is_empty() and bool(_fade.get("active", false))

func _fade_update() -> void:
    if _fade.is_empty() or not bool(_fade.get("active", false)):
        return
    if bool(_fade.get("finishing", false)):
        var fc := int(_fade.get("finish_c", 0))
        if fc == 4:
            _fade["active"] = false
            _fade["finishing"] = false
            _fade["finish_c"] = 0
        else:
            _fade["finish_c"] = fc + 1
        return
    if not bool(_fade.get("toggle", false)):
        var dc := int(_fade.get("delay_c", 0))
        if dc < int(_fade.get("delay", 0)):
            _fade["delay_c"] = dc + 1
            return
        _fade["delay_c"] = 0
    _fade["toggle"] = not bool(_fade.get("toggle", false))
    if not bool(_fade.get("toggle", false)):
        var y := int(_fade.get("y", 0))
        var tgt := int(_fade.get("target", 0))
        if y == tgt:
            _fade["finishing"] = true
            _fade["finish_c"] = 0
        else:
            if y < tgt:
                y = mini(y + 2, tgt)
            else:
                y = maxi(y - 2, tgt)
            _fade["y"] = y

func _fade_y() -> int:
    if _fade.is_empty():
        return 0
    return int(_fade.get("y", 0))

func _fade_color() -> Color:
    if _fade.is_empty():
        return C_BLACK
    return _fade.get("color", C_BLACK) as Color

# gradual 闪电闪白：设置初值 16，随后每帧线性衰减
func _flash_start(kind: int) -> void:
    if kind == 1 or kind == 2:
        _flash_bg = 16
        _flash_obj = 16
        _duo_lightning_kind = kind

func _tick_flash() -> void:
    if _flash_bg > 0:
        _flash_bg = maxi(0, _flash_bg - 2)
    if _flash_obj > 0:
        _flash_obj = maxi(0, _flash_obj - 2)

# ---------------------------------------------------------------------------
# 绘制工具
# ---------------------------------------------------------------------------
func _draw_bg(tex: Texture2D, ox: int, oy: int, modulate: Color = Color(1, 1, 1, 1)) -> void:
    if tex == null:
        return
    var sx := -(ox % 256)
    var sy := -(oy % 256)
    for dx in [0, 256]:
        for dy in [0, 256]:
            draw_texture_rect(tex, Rect2(sx + dx, sy + dy, 256, 256), false, modulate)

func _draw_frame(tex: Texture2D, tile: int, fw: int, fh: int, cols: int,
                 x: float, y: float, modulate: Color = Color(1, 1, 1, 1), flip_h: bool = false) -> void:
    if tex == null:
        return
    var rx := float((tile % cols) * 8)
    var ry := float(floori(float(tile) / float(cols)) * 8)
    var src := Rect2(rx, ry, fw, fh)
    var dst := Rect2(x, y, fw, fh)
    if flip_h:
        draw_set_transform(Vector2(x + fw, y), 0.0, Vector2(-1, 1))
        draw_texture_rect_region(tex, Rect2(0, 0, fw, fh), src, modulate)
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    else:
        draw_texture_rect_region(tex, dst, src, modulate)

func _anim_tile(frame: int, frames: Array) -> int:
    # frames: [[tile, duration], ...] 循环
    var total := 0
    for f in frames:
        total += int(f[1])
    if total <= 0:
        return int(frames[0][0])
    var t := frame % total
    for f in frames:
        var d := int(f[1])
        if t < d:
            return int(f[0])
        t -= d
    return int(frames[0][0])

func _draw_flash_overlay() -> void:
    if _flash_bg > 0:
        var a := float(_flash_bg) / 16.0 * 0.85
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(1, 1, 1, a), true)
    # 场景结束黑幕：用 fade 颜色覆盖（0..16）
    var fy := _fade_y()
    if fy > 0:
        var col := _fade_color()
        draw_rect(Rect2(0, 0, GBA_WIDTH, GBA_HEIGHT), Color(col.r, col.g, col.b, float(fy) / 16.0), true)

# ===========================================================================
# Scene 1: DUO_FIGHT（雷雨对峙）
# ===========================================================================
func _init_duo() -> void:
    _duo_rain_x = 0
    _duo_rain_y = 0
    _duo_cloud = [0, 0, 0, 0, 0, 0]
    _duo_groudon_x = 98
    _duo_kyogre_x = 126
    _duo_pan = 0
    _duo_anim_tick = 0
    _start_fade(C_BLACK, 16, 0, 0)

func _tick_duo(gate: bool) -> void:
    _duo_anim_tick += 1
    # 雨：BG2 每帧 x += 0x400, y -= 0x800（16.16 定点，转换为像素）
    _duo_rain_x = (_duo_rain_x + 0x400) & 0xFFFF
    _duo_rain_y = (_duo_rain_y - 0x800) & 0xFFFF
    # 云层扫描线：6 段各自累加
    var incs := [768, 640, 512, 384, 256, 128]
    for i in 6:
        _duo_cloud[i] = (_duo_cloud[i] + incs[i]) & 0xFFFF
    if not gate:
        return
    var f := _stage_frame
    if f == 32 or f == 112:
        _flash_start(1)
    elif f == 216:
        _flash_start(2)
    elif f == 220:
        _flash_start(3)
    if f == 380:
        _state = 1
    if _state == 1:
        _duo_pan += 1
        if _duo_groudon_x > 72:
            pass
        if _duo_pan >= 16 and not _fade_active():
            _start_fade(C_BLACK, 0, 16, 2)
            _state = 2
    if f >= 412 and _state >= 2 and not _fade_active():
        _next_stage(STAGE_FLIGHT)
    _duo_groudon_x = maxi(72, 98 - (_duo_anim_tick / 8))
    _duo_kyogre_x = mini(152, 126 + (_duo_anim_tick / 8))
    _stage_frame += 1

func _draw_duo() -> void:
    _draw_bg(_textures.get("rq1_clouds1") as Texture2D, 0, (_duo_cloud[0] >> 8) % 256)
    _draw_bg(_textures.get("rq1_clouds3") as Texture2D, _duo_rain_x >> 8, _duo_rain_y >> 8)
    _draw_bg(_textures.get("rq1_clouds2") as Texture2D, 0, 0)
    var gtex := _textures.get("rq1_groudon") as Texture2D
    var htile := _anim_tile(_duo_anim_tick / 20, [[0, 1], [64, 1], [128, 1], [64, 1]])
    var btile := _anim_tile(_duo_anim_tick / 20, [[192, 1], [256, 1], [320, 1], [256, 1]])
    _draw_frame(gtex, btile, 64, 64, 8, _duo_groudon_x - 32, 104, _obj_modulate())
    _draw_frame(gtex, htile, 64, 64, 8, _duo_groudon_x, 72, _obj_modulate())
    _draw_frame(_textures.get("rq1_groudon_shoulder") as Texture2D, 0, 32, 32, 4,
                _duo_groudon_x - 13, 101, _obj_modulate())
    _draw_frame(_textures.get("rq1_groudon_claw") as Texture2D, 0, 64, 32, 8,
                _duo_groudon_x + 21, 114, _obj_modulate())
    var ktex := _textures.get("rq1_kyogre") as Texture2D
    # 原版 DuoFight_CreateKyogreSprites 的 32×16 部件网格（相对基准 x,y）
    # anim 0..8 对应 tile 0/8/16/24/32/40/48/56/64
    var parts := [
        [0, 0, 0], [8, 32, 0], [16, 0, 16], [24, 32, 16],
        [32, 0, 32], [40, -32, 32], [48, 32, 32], [56, 0, 32],
    ]
    for p in parts:
        var tile := int(p[0])
        # 身体部件用固定 tile；鳍/肩部件随动画摆动
        if int(p[0]) >= 48:
            tile = int(p[0]) + _anim_tile(_duo_anim_tick / 36, [[0, 1], [16, 1], [32, 1], [16, 1]])
        _draw_frame(ktex, tile, 32, 16, 4,
                    _duo_kyogre_x + int(p[1]), 96 + int(p[2]), _obj_modulate())
    # 胸鳍 + 背鳍
    _draw_frame(_textures.get("rq1_kyogre_pectoral_fin") as Texture2D,
                _anim_tile(_duo_anim_tick / 36, [[0, 1], [2, 1], [4, 1], [2, 1]]),
                16, 8, 6, _duo_kyogre_x + 72, 132, _obj_modulate())
    _draw_frame(_textures.get("rq1_kyogre_dorsal_fin") as Texture2D, 0, 32, 32, 4,
                _duo_kyogre_x + 64, 120, _obj_modulate())

func _obj_modulate() -> Color:
    if _flash_obj > 0:
        var k := 1.0 - float(_flash_obj) / 16.0 * 0.9
        return Color(k, k, k, 1)
    return Color(1, 1, 1, 1)

# ===========================================================================
# Scene 2: TAKES_FLIGHT（裂空座起飞）
# ===========================================================================
func _init_flight() -> void:
    _fl_scale = 0
    _fl_scale_speed = 30
    _fl_y = 0
    _fl_y_speed = 7
    _fl_y_offset = 12
    _fl_y_dir = -1
    _fl_smokes.clear()
    _fl_smoke_created = 0
    _start_fade(C_BLACK, 16, 0, 0)

func _tick_flight(gate: bool) -> void:
    # 烟雾：每 4 帧创建一颗（对应 Task_TakesFlight_CreateSmoke）
    if (_frame & 3) == 0 and _fl_smoke_created < 10:
        var c: Array = SMOKE_COORDS[_fl_smoke_created]
        _fl_smokes.append({"gx": int(c[0]), "gy": int(c[1]), "t": 0, "x2": 0, "y2": 0})
        _fl_smoke_created += 1
    for s in _fl_smokes:
        var d: Dictionary = s as Dictionary
        var t := int(d["t"])
        if t == 0:
            d["x2"] = 0
            d["y2"] = 0
        else:
            var c: Array = SMOKE_COORDS[int(d["gx"])]
            d["x2"] = int(d["x2"]) + int(c[0])
            d["y2"] = int(d["y2"]) + int(c[1])
        d["t"] = (t + 1) & 0xF
    if not gate:
        return
    match _state:
        0:
            if _stage_frame == 8:
                _start_fade(C_BLACK, 16, 0, 0)
                _fl_scale = 0
                _fl_scale_speed = 30
                _fl_y = 0
                _fl_y_speed = 7
                _stage_frame = 0
                _state = 1
        1:
            _fl_scale += _fl_scale_speed
            _fl_y += _fl_y_speed
            if _fl_scale_speed > 3:
                _fl_scale_speed -= 3
            if _fl_y_speed != 0:
                _fl_y_speed -= 1
            if _fl_scale > 255:
                _fl_scale = 256
                _fl_scale_speed = 0
                _fl_y_offset = 12
                _fl_y_dir = -1
                _stage_frame = 0
                _state = 2
        2:
            _stage_frame += 1
            _fl_y_offset += _fl_y_dir
            if _fl_y_offset == 12 or _fl_y_offset == -12:
                _fl_y_dir *= -1
                if _stage_frame > 295:
                    _state = 3
                    _start_fade(C_BLACK, 0, 16, 6)
        3:
            _fl_scale += 16
            if not _fade_active():
                _next_stage(STAGE_DESCEND)
            return
    if _state != 3:
        _stage_frame += 1

func _draw_flight() -> void:
    _draw_bg(_textures.get("rq2_bg") as Texture2D, 0, 0, Color(0.62, 0.62, 0.62, 1))
    # 烟雾
    for s in _fl_smokes:
        var d: Dictionary = s as Dictionary
        var c: Array = SMOKE_COORDS[int(d["gx"])]
        var sx := float(int(c[0]) * 4 + 120 + int(d["x2"]))
        var sy := float(int(c[1]) * 4 + 80 + int(d["y2"]))
        var t := int(d["t"])
        var sc := 0.6 + 1.4 * float(t) / 15.0
        draw_set_transform(Vector2(sx, sy), 0.0, Vector2(sc, sc))
        draw_texture_rect(_textures.get("rq2_smoke") as Texture2D, Rect2(-16, -8, 32, 16), false, Color(1, 1, 1, 0.45))
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 裂空座（affine BG2）：scale 256 = 1:1，围绕 (120, y+32) 缩放
    var sc2 := float(_fl_scale) / 256.0
    var yy := float(_fl_y + 32 + (_fl_y_offset >> 2))
    if _state == 1:
        yy = float(_fl_y + 32)
    elif _state == 3:
        yy = float(_fl_y + 32)
    var tex := _textures.get("rq2_rayquaza") as Texture2D
    if tex != null and sc2 > 0.01:
        draw_set_transform(Vector2(120, yy), 0.0, Vector2(sc2, sc2))
        draw_texture_rect(tex, Rect2(-128, -128, 256, 256), false, Color(1, 1, 1, 1))
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ===========================================================================
# Scene 3: DESCENDS（裂空座穿云降临）
# ===========================================================================
func _init_descend() -> void:
    _ds_light_line = 0
    _ds_light_timer = 0
    _ds_ray_tick = 0
    _ds_ray_x2 = 0
    _ds_ray_y2 = 0
    _ds_x_period = 12
    _ds_y_period = 8
    _ds_ray_alive = false
    _start_fade(C_BLACK, 16, 0, 0)

func _tick_descend(gate: bool) -> void:
    # 光柱揭示：每 vblank 一次，<=39 +4, <=79 +2, else +1，上限 0x1FFF
    if _state >= 2 and _ds_light_line <= 0x1FFF:
        if _ds_light_line <= 39:
            _ds_light_line += 4
        elif _ds_light_line <= 79:
            _ds_light_line += 2
        else:
            _ds_light_line += 1
        _ds_light_timer += 1
    if not gate:
        return
    match _state:
        0:
            if _stage_frame == 8:
                _start_fade(C_BLACK, 16, 0, 0)
                _stage_frame = 0
                _state = 1
        1:
            if _stage_frame == 10:
                _stage_frame = 0
                _state = 2
        2:
            if _stage_frame == 80:
                _stage_frame = 0
                _state = 3
                _ds_ray_alive = true
        3:
            if _ds_ray_alive:
                _ds_ray_tick += 1
                var fr := _ds_ray_tick
                if fr == 0:
                    _ds_x_period = 12
                    _ds_y_period = 8
                elif fr == 256:
                    _ds_x_period = 9
                    _ds_y_period = 7
                elif fr == 268:
                    _ds_x_period = 8
                    _ds_y_period = 6
                elif fr == 280:
                    _ds_x_period = 7
                    _ds_y_period = 5
                elif fr == 292:
                    _ds_x_period = 6
                    _ds_y_period = 4
                elif fr == 304:
                    _ds_x_period = 5
                    _ds_y_period = 3
                elif fr == 320:
                    _ds_x_period = 4
                    _ds_y_period = 2
                if fr % _ds_x_period == 0:
                    _ds_ray_x2 -= 1
                if fr % _ds_y_period == 0:
                    _ds_ray_y2 += 1
            _stage_frame += 1
            if _stage_frame == 368:
                _stage_frame = 0
                _state = 4
                _start_fade(C_BLACK, 0, 16, 0)
        4:
            if not _fade_active():
                _next_stage(STAGE_CHARGES)
            return
    if _state != 4:
        _stage_frame += 1

func _draw_descend() -> void:
    _draw_bg(_textures.get("rq3_bg") as Texture2D, 0, 0)
    # 光柱：绘制 light 层，按 revealedLightLine 逐行揭示（对应 HBlank reveal）
    var ltex := _textures.get("rq3_light") as Texture2D
    if ltex != null:
        var reveal := mini(112, 24 + _ds_light_line)
        if reveal > 24:
            draw_texture_rect_region(ltex, Rect2(0, 24, 240, reveal - 24), Rect2(0, 24, 240, reveal - 24), Color(1, 1, 1, 0.55))
    # 裂空座 + 尾巴（sprites）
    if _ds_ray_alive:
        var rt := _textures.get("rq3_rayquaza") as Texture2D
        var tt := _textures.get("rq3_rayquaza_tail") as Texture2D
        var tile := _anim_tile(_ds_ray_tick / 32, [[0, 1], [64, 1]])
        var tail_tile := _anim_tile(_ds_ray_tick / 32, [[0, 1], [8, 1]])
        _draw_frame(tt, tail_tile, 16, 32, 2, 184 + _ds_ray_x2 - 8, -48 + _ds_ray_y2, _obj_modulate())
        _draw_frame(rt, tile, 64, 64, 8, 160 + _ds_ray_x2 - 32, _ds_ray_y2, _obj_modulate())

# ===========================================================================
# Scene 4: CHARGES（裂空座俯冲蓄力）
# ===========================================================================
func _init_charges() -> void:
    _ch_orbs_x = 0
    _ch_orbs_y = 0
    _ch_streak_x = 0
    _ch_streak_y = 0
    _ch_shake_x = 0
    _ch_shake_y = 0
    _ch_fly = 10
    _ch_fly_dir = -1
    _ch_fly_active = false
    _start_fade(C_BLACK, 16, 0, 0)

func _tick_charges(gate: bool) -> void:
    # 黄球 BG2: x -=0x400, y +=0x800；蓝纹 BG0: x -=0x800, y +=0x800
    _ch_orbs_x = (_ch_orbs_x - 0x400) & 0xFFFF
    _ch_orbs_y = (_ch_orbs_y + 0x800) & 0xFFFF
    _ch_streak_x = (_ch_streak_x - 0x800) & 0xFFFF
    _ch_streak_y = (_ch_streak_y + 0x800) & 0xFFFF
    if _state <= 1 and (_stage_frame & 3) == 0 and not _ch_fly_active:
        _ch_shake_x = (randi() % 8 - 4)
        _ch_shake_y = (randi() % 8 - 4)
    if _ch_fly_active:
        _ch_orbs_x = 0
        _ch_orbs_y = 0
        _ch_fly += _ch_fly_dir
        if _ch_fly == -10:
            _ch_fly_dir *= -1
    if not gate:
        return
    match _state:
        0:
            if _stage_frame == 8:
                _start_fade(C_BLACK, 16, 0, 0)
                _stage_frame = 0
                _state = 1
        1:
            if _stage_frame == 127:
                _stage_frame = 0
                _state = 2
                _ch_fly_active = true
        2:
            if _stage_frame == 12:
                _stage_frame = 0
                _state = 3
                _start_fade(C_BLACK, 0, 16, 0)
        3:
            if not _fade_active():
                _next_stage(STAGE_CHASES)
            return
    _stage_frame += 1

func _draw_charges() -> void:
    _draw_bg(_textures.get("rq4_bg") as Texture2D, 0, 0)
    _draw_bg(_textures.get("rq4_rayquaza") as Texture2D, _ch_shake_x, _ch_shake_y)
    _draw_bg(_textures.get("rq4_streaks") as Texture2D, _ch_streak_x >> 8, _ch_streak_y >> 8)
    _draw_bg(_textures.get("rq4_orbs") as Texture2D, _ch_orbs_x >> 8, _ch_orbs_y >> 8)

# ===========================================================================
# Scene 5: CHASES_AWAY（裂空座驱赶双神退场）
# ===========================================================================
func _init_chases() -> void:
    _aw_groudon_x = 64
    _aw_groudon_y = 120
    _aw_kyogre_x = [160, 192, 224]
    _aw_ray_x = 120
    _aw_ray_y = -65
    _aw_ray_frame = 0
    _aw_ray_anim = 0
    _aw_leaving = false
    _aw_leave_tick = 0
    _aw_ring_active = false
    _aw_ring_scale = 0
    _aw_ring_count = 0
    _aw_ring_timer = 0
    _aw_blend_hi = 0
    _aw_blend_lo = 0
    _aw_blend_hi_dir = 1
    _aw_blend_lo_dir = 1
    _start_fade(C_BLACK, 16, 0, 0)

func _tick_chases(gate: bool) -> void:
    # 光柱 blend alpha 抖动：每 16 帧，hi 在 -3..0、lo 在 0..3 往返
    if (_stage_frame & 0xF) == 0:
        _aw_blend_hi -= _aw_blend_hi_dir
        _aw_blend_lo += _aw_blend_lo_dir
        if _aw_blend_hi == -3 or _aw_blend_hi == 0:
            _aw_blend_hi_dir *= -1
        if _aw_blend_lo == 3 or _aw_blend_lo == 0:
            _aw_blend_lo_dir *= -1
    # 光环任务：两轮缩放
    if _aw_ring_active:
        if _aw_ring_count < 2:
            var spd := 16
            _aw_ring_scale += spd
            _aw_ring_timer += 1
            if _aw_ring_timer % 3 == 0 and spd != 4:
                pass
            if _aw_ring_scale > 255:
                _aw_ring_scale = 0
                _aw_ring_timer = 0
                _aw_ring_count += 1
        else:
            _aw_ring_active = false
    if not gate:
        return
    match _state:
        0:
            if _stage_frame == 8:
                _start_fade(C_BLACK, 16, 0, 0)
                _stage_frame = 0
                _state = 1
        1:
            # 裂空座入场动画：降到画面后咆哮 64 帧
            _aw_ray_frame += 1
            if _aw_ray_frame >= 64 and _aw_ray_anim == 0:
                _aw_ray_anim = 2
                _aw_ray_y = 60
                _stage_frame = 0
            if _aw_ray_anim == 2 and _stage_frame >= 64:
                _aw_leaving = true
                _aw_leave_tick = 0
                _state = 2
                _stage_frame = 0
        2:
            _aw_leave_tick += 1
            if _aw_leave_tick % 144 == 0:
                _flash_start(2)
            # 咆哮光环
            if _aw_leave_tick == 8 and not _aw_ring_active and _aw_ring_count == 0:
                _aw_ring_active = true
            # 双神退场
            if _aw_leaving:
                _aw_groudon_x -= 2
                _aw_groudon_y += 1
                for i in 3:
                    _aw_kyogre_x[i] += 2
            if _stage_frame >= 448:
                _stage_frame = 0
                _state = 3
                _start_fade(C_BLACK, 0, 16, 4)
        3:
            if not _fade_active():
                _next_stage(STAGE_DONE)
            return
    _stage_frame += 1

func _draw_chases() -> void:
    _draw_bg(_textures.get("rq5_light") as Texture2D, 0, 0, Color(1, 1, 1, 0.6))
    _draw_bg(_textures.get("rq5_bg") as Texture2D, 0, 0)
    # 光环（affine BG2）：两轮从大到小
    if _aw_ring_active or _aw_ring_count < 2:
        var rt := _textures.get("rq5_ring") as Texture2D
        if rt != null:
            var sc := float(256 - mini(_aw_ring_scale, 255)) / 256.0
            if sc > 0.01:
                draw_set_transform(Vector2(120, 64), 0.0, Vector2(sc, sc))
                draw_texture_rect(rt, Rect2(-64, -64, 128, 128), false, Color(1, 1, 1, 0.9))
                draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    # 固拉多 + 尾巴
    var gt := _textures.get("rq5_groudon") as Texture2D
    var gframe := _anim_tile(_aw_leave_tick / 48, [[0, 1], [64, 1], [0, 1], [128, 1]]) if _aw_leaving else 0
    _draw_frame(gt, gframe, 64, 64, 8, _aw_groudon_x, _aw_groudon_y, _obj_modulate())
    _draw_frame(_textures.get("rq5_groudon_tail") as Texture2D, 0, 16, 16, 2,
                _aw_groudon_x - 48, _aw_groudon_y + 10, _obj_modulate())
    # 盖欧卡 3 节
    var kt := _textures.get("rq5_kyogre") as Texture2D
    for i in 3:
        _draw_frame(kt, i * 16, 32, 32, 4, _aw_kyogre_x[i], 128, _obj_modulate())
    # 裂空座 + 尾巴
    var rt2 := _textures.get("rq5_rayquaza") as Texture2D
    var rtail := _textures.get("rq5_rayquaza_tail") as Texture2D
    var rframe := _aw_ray_anim * 64
    _draw_frame(rt2, rframe, 64, 64, 8, _aw_ray_x, _aw_ray_y, _obj_modulate())
    _draw_frame(rtail, _aw_ray_anim * 16, 32, 32, 4, _aw_ray_x, _aw_ray_y - 48, _obj_modulate())

# ---------------------------------------------------------------------------
# 测试 / 调试查询接口
# ---------------------------------------------------------------------------
func get_stage() -> String:
    return _stage

func get_frame() -> int:
    return _frame

func get_stage_frame() -> int:
    return _stage_frame

func get_state() -> int:
    return _state

func is_scene_switch_scheduled() -> bool:
    return _scene_switch_scheduled

func get_fade_y() -> int:
    return _fade_y()

func get_fade_color() -> Color:
    return _fade_color()

func is_fade_active() -> bool:
    return _fade_active()

func get_flash_bg() -> int:
    return _flash_bg

func get_flash_obj() -> int:
    return _flash_obj

# Scene 1 查询
func get_duo_rain() -> Vector2:
    return Vector2(_duo_rain_x, _duo_rain_y)

func get_duo_groudon_x() -> int:
    return _duo_groudon_x

func get_duo_kyogre_x() -> int:
    return _duo_kyogre_x

# Scene 2 查询
func get_flight_scale() -> int:
    return _fl_scale

func get_flight_y() -> int:
    return _fl_y

func get_flight_smoke_count() -> int:
    return _fl_smokes.size()

func get_flight_scale_speed() -> int:
    return _fl_scale_speed

# Scene 3 查询
func get_descend_light_line() -> int:
    return _ds_light_line

func get_descend_ray_alive() -> bool:
    return _ds_ray_alive

func get_descend_ray_pos() -> Vector2:
    return Vector2(160 + _ds_ray_x2, _ds_ray_y2)

# Scene 4 查询
func get_charges_orbs() -> Vector2:
    return Vector2(_ch_orbs_x, _ch_orbs_y)

func get_charges_streaks() -> Vector2:
    return Vector2(_ch_streak_x, _ch_streak_y)

func get_charges_fly_active() -> bool:
    return _ch_fly_active

# Scene 5 查询
func get_chases_groudon_pos() -> Vector2:
    return Vector2(_aw_groudon_x, _aw_groudon_y)

func get_chases_kyogre_x(i: int) -> int:
    if i >= 0 and i < _aw_kyogre_x.size():
        return int(_aw_kyogre_x[i])
    return -1

func get_chases_ray_anim() -> int:
    return _aw_ray_anim

func get_chases_ray_frame() -> int:
    return _aw_ray_frame

func get_chases_ring_active() -> bool:
    return _aw_ring_active

func get_chases_ring_count() -> int:
    return _aw_ring_count

func get_chases_leaving() -> bool:
    return _aw_leaving

func _primary_action() -> void:
    _scene_switch_scheduled = true
    finished.emit()
    if change_scene_on_start:
        get_tree().change_scene_to_file(TITLE_SCENE)

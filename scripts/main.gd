extends Control

## 丰缘地图浏览器主控制器：地图浏览（列表 + 画布 + 信息与遭遇/脚本查看/运行面板）、训练家图鉴与宝可梦图鉴。

const ScriptVM = preload("res://scripts/script_vm.gd")
const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleCalc = preload("res://scripts/battle_calc.gd")
const BattleSim = preload("res://scripts/battle_sim.gd")
const BattleSim2 = preload("res://scripts/battle_sim2.gd")
const BattleItems = preload("res://scripts/battle_items.gd")
const GbaUi = preload("res://scripts/gba_ui.gd")

const C_BG := Color("#0b1017")
const C_PANEL := Color("#151c28")
const C_PANEL_ALT := Color("#10161f")
const C_BORDER := Color("#28354a")
const C_TEXT := Color("#e8eef7")
const C_MUTED := Color("#8a9bb3")
const C_DIM := Color("#64758c")
const C_GOLD := Color("#f2c14e")
const C_ACCENT := Color("#4dd7ff")
const C_GREEN := Color("#7fd1a0")

const WEATHER_CN := {
	"WEATHER_NONE": "无",
	"WEATHER_SUNNY": "晴天",
	"WEATHER_RAIN": "下雨",
	"WEATHER_SNOW": "下雪",
	"WEATHER_SANDSTORM": "沙暴",
	"WEATHER_THUNDERSTORM": "雷雨",
	"WEATHER_FOG_HORIZONTAL": "雾",
	"WEATHER_UNDERWATER": "水下",
	"WEATHER_VOLCANIC_ASH": "火山灰",
	"WEATHER_ROUTE119_CYCLE": "道路 119 天气循环",
	"WEATHER_ROUTE123_CYCLE": "道路 123 天气循环",
}
const MAPTYPE_CN := {
	"MAP_TYPE_TOWN": "城镇",
	"MAP_TYPE_CITY": "城市",
	"MAP_TYPE_ROUTE": "道路",
	"MAP_TYPE_INDOOR": "室内",
	"MAP_TYPE_UNDERGROUND": "地下",
	"MAP_TYPE_UNDERWATER": "水下",
	"MAP_TYPE_SECRET_BASE": "秘密基地",
}
const DIR_CN := {"up": "↑ 北", "down": "↓ 南", "left": "← 西", "right": "→ 东"}
const FISH_CN := {"old_rod": "破旧钓竿", "good_rod": "好钓竿", "super_rod": "厉害钓竿"}
const POKE_TYPE_CN := {
	"NORMAL": "一般", "FIGHTING": "格斗", "FLYING": "飞行", "POISON": "毒",
	"GROUND": "地面", "ROCK": "岩石", "BUG": "虫", "GHOST": "幽灵", "STEEL": "钢",
	"???": "???", "FIRE": "火", "WATER": "水", "GRASS": "草", "ELECTRIC": "电",
	"PSYCHIC": "超能力", "ICE": "冰", "DRAGON": "龙", "DARK": "恶",
}
const POKE_TYPE_COLOR := {
	"NORMAL": "#a8a878", "FIGHTING": "#d05050", "FLYING": "#a890f0", "POISON": "#b45ab4",
	"GROUND": "#e0c068", "ROCK": "#b8a038", "BUG": "#a8b820", "GHOST": "#8070b0",
	"STEEL": "#b8b8d0", "???": "#888888", "FIRE": "#f08030", "WATER": "#6890f0",
	"GRASS": "#78c850", "ELECTRIC": "#e8c020", "PSYCHIC": "#f85888", "ICE": "#78c8c8",
	"DRAGON": "#8060e8", "DARK": "#705848",
}
const GROWTH_CN := {
	"medium_fast": "较快", "erratic": "不规律", "fluctuating": "波动",
	"medium_slow": "较慢", "fast": "快", "slow": "慢",
}
const EGG_GROUP_CN := {
	"monster": "怪兽", "water_1": "水中1", "bug": "虫", "flying": "飞行", "field": "陆上",
	"fairy": "妖精", "grass": "植物", "human_like": "人形", "water_3": "水中3",
	"mineral": "矿物", "amorphous": "不定形", "water_2": "水中2", "ditto": "百变怪",
	"dragon": "龙", "no_eggs_discovered": "未发现蛋",
}
const BODY_COLOR_CN := {
	"red": "红", "blue": "蓝", "yellow": "黄", "green": "绿", "black": "黑",
	"brown": "褐", "purple": "紫", "gray": "灰", "white": "白", "pink": "粉",
}
const WILD_METHOD_CN := {
	"land": "草丛", "water": "冲浪", "rock_smash": "碎岩",
	"old_rod": "破旧钓竿", "good_rod": "好钓竿", "super_rod": "厉害钓竿",
}
const DAMAGE_CLASS_CN := {"physical": "物理", "special": "特殊", "status": "变化"}
const MOVE_FLAG_CN := [
	["contact", "接触"], ["protect", "可保护"], ["magic_coat", "吃魔法反射"],
	["snatch", "可被抢夺"], ["mirror_move", "可被模仿"], ["kings_rock", "王者之证"],
]
const FORM_WEATHER_CN := {"none": "无天气", "sun": "晴天", "rain": "雨天", "hail": "冰雹"}

var _maps_index: Array = []
var _atlases: Dictionary = {}
var _wild: Dictionary = {}
var _names: Dictionary = {}
var _trainer_count: int = 0
var _trainer_entries: Array = []
var _trainer_index: Dictionary = {}
var _pokemon_data: Dictionary = {}
var _moves_data: Dictionary = {}
var _type_chart: Dictionary = {}
var _species_entries: Array = []
var _species_index: Dictionary = {}
var _species_keys_by_id: Dictionary = {}
var _manifest: Dictionary = {}

# 事件脚本（按需加载，避免启动时解析大 JSON）
var _tables_data: Dictionary = {}
var _scripts_data: Dictionary = {}
var _movements_data: Dictionary = {}
var _texts_data: Dictionary = {}
var _scripts_loaded: bool = false

var _map_buttons: Array = []
var _selected_btn: Button = null
var _trainer_buttons: Array = []
var _selected_trainer_btn: Button = null
var _selected_trainer: Dictionary = {}
var _view_mode: String = "maps"
var _map_body: HBoxContainer
var _trainer_body: HBoxContainer
var _btn_view_maps: Button
var _btn_view_trainers: Button
var _btn_view_species: Button
var _poke_body: HBoxContainer
var _species_buttons: Array = []
var _selected_species_btn: Button = null
var _species_search: LineEdit
var _species_count_label: Label
var _species_list: VBoxContainer
var _species_detail_title: Label
var _species_info_label: RichTextLabel
var _cry_player: AudioStreamPlayer
var _cry_species: String = ""
var _cry_streams: Dictionary = {}
var _current_species_key: String = ""
var _trainer_search: LineEdit
var _trainer_count_label: Label
var _trainer_list: VBoxContainer
var _trainer_detail_title: Label
var _trainer_info_label: RichTextLabel
var _current_entry: Dictionary = {}
var _current_data: Dictionary = {}
var _atlas_cache: Dictionary = {}
var _map_data_cache: Dictionary = {}

var _canvas: MapCanvas
var _search_box: LineEdit
var _count_label: Label
var _map_list: VBoxContainer
var _info_label: RichTextLabel
var _info_scroll: ScrollContainer
var _script_label: RichTextLabel
var _script_scroll: ScrollContainer
var _run_label: RichTextLabel
var _run_scroll: ScrollContainer
var _run_choices: VBoxContainer
var _run_gba_panel: PanelContainer
var _run_gba_list: Array = []
var _run_gba_index: int = 0
var _run_gba_msg_label: Label
var _run_gba_hex_box: VBoxContainer
var _run_gba_token_box: VBoxContainer
var _run_gba_meta_label: Label
var _run_gba_index_label: Label
var _run_gba_prev_btn: Button
var _run_gba_next_btn: Button
var _run_btn: Button
var _right_title: Label
var _right_hint: Label
var _back_btn: Button
var _right_view: String = "info"
var _last_script_label: String = ""
var _script_runnable: bool = false
var _vm = null
var _run_entry_label: String = ""
var _zoom_label: Label
var _hover_label: Label

# ---- 文本表浏览器 ----
var _btn_view_texts: Button
var _texts_body: HBoxContainer
var _texts_entries: Array = []
var _texts_filtered: Array = []
var _texts_loaded: bool = false
var _texts_query: String = ""
var _texts_search: LineEdit
var _texts_count_label: Label
var _texts_list: ItemList
var _text_detail_title: Label
var _text_info_label: RichTextLabel
var _selected_text_label: String = ""
var _current_text: Dictionary = {}

# ---- 全局搜索 ----
var _global_search: LineEdit
var _global_panel: PanelContainer
var _global_results_label: RichTextLabel
var _global_timer: Timer
var _global_results: Dictionary = {}
var _script_search_index: Array = []
var _text_search_index: Array = []
var _trainer_search_index: Array = []
var _search_index_ready: bool = false

# ---- 培育 / 个体值计算器 ----
var _btn_view_calc: Button
var _calc_body: HBoxContainer
var _calc_species_key: String = ""
var _calc_buttons: Array = []
var _calc_selected_btn: Button = null
var _calc_search: LineEdit
var _calc_count_label: Label
var _calc_list: VBoxContainer
var _calc_title: Label
var _calc_level_spin: SpinBox
var _calc_nature_option: OptionButton
var _calc_base_labels: Dictionary = {}
var _calc_iv_spins: Dictionary = {}
var _calc_ev_spins: Dictionary = {}
var _calc_stat_labels: Dictionary = {}
var _calc_mod_labels: Dictionary = {}
var _calc_ev_total_label: Label
var _calc_stat_total_label: Label
var _calc_nature_desc_label: Label
var _calc_parent_a_option: OptionButton
var _calc_parent_b_option: OptionButton
var _calc_parent_a_nature: OptionButton
var _calc_parent_b_nature: OptionButton
var _calc_parent_a_item: OptionButton
var _calc_parent_b_item: OptionButton
var _calc_diff_check: CheckButton
var _calc_parent_iv_spins: Dictionary = {}
var _calc_breed_info_label: RichTextLabel
var _calc_breed_result_label: RichTextLabel
var _calc_parent_map: Dictionary = {}
var _calc_stats: Dictionary = {}

# ---- 战斗计算器 ----
var _btn_view_battle: Button
var _battle_body: VBoxContainer
var _battle_state: Dictionary = {}
var _battle_atk_species: OptionButton
var _battle_def_species: OptionButton
var _battle_atk_level: SpinBox
var _battle_def_level: SpinBox
var _battle_atk_nature: OptionButton
var _battle_def_nature: OptionButton
var _battle_atk_ability: OptionButton
var _battle_def_ability: OptionButton
var _battle_atk_status: OptionButton
var _battle_def_status: OptionButton
var _battle_atk_hp: SpinBox
var _battle_def_hp: SpinBox
var _battle_atk_item: OptionButton
var _battle_def_item: OptionButton
var _battle_atk_stage_spins: Dictionary = {}
var _battle_def_stage_spins: Dictionary = {}
var _battle_move_search: LineEdit
var _battle_move_option: OptionButton
var _battle_filtered_moves: Array[String] = []
var _battle_move_info: Label
var _battle_weather_option: OptionButton
var _battle_reflect_check: CheckButton
var _battle_light_screen_check: CheckButton
var _battle_doubles_check: CheckButton
var _battle_damage_label: RichTextLabel
var _battle_ball_option: OptionButton
var _battle_turns_spin: SpinBox
var _battle_underwater_check: CheckButton
var _battle_caught_check: CheckButton
var _battle_capture_label: RichTextLabel
var _battle_participants_spin: SpinBox
var _battle_trainer_check: CheckButton
var _battle_lucky_check: CheckButton
var _battle_traded_check: CheckButton
var _battle_exp_label: RichTextLabel
var _battle_damage_result: Dictionary = {}
var _battle_capture_result: Dictionary = {}
var _battle_exp_result: Dictionary = {}

# ---- 道具图鉴（全部 310 项）----
var _btn_view_items: Button
var _items_body: HBoxContainer
var _items_list: ItemList
var _items_search: LineEdit
var _items_cat_filter: OptionButton
var _items_count_label: Label
var _items_detail_title: Label
var _items_detail_label: RichTextLabel
var _items_filter_keys: Array[String] = []
var _items_filter_cat: String = ""
var _items_selected: String = ""

# ---- 对战模拟器 ----
var _btn_view_sim: Button
var _sim_body: VBoxContainer
var _sim_setup: Dictionary = {}
var _sim_state: Dictionary = {}
var _sim_rng: RandomNumberGenerator
var _sim_species_search: Dictionary = {}
var _sim_species_option: Dictionary = {}
var _sim_species_filtered: Dictionary = {}
var _sim_level_spin: Dictionary = {}
var _sim_item_option: Dictionary = {}
var _sim_moves_preview: Dictionary = {}
var _sim_seed_spin: SpinBox
var _sim_my_move_option: OptionButton
var _sim_btn_start: Button
var _sim_btn_turn: Button
var _sim_btn_auto: Button
var _sim_status_label: RichTextLabel
var _sim_log_label: RichTextLabel
var _sim_log_scroll: ScrollContainer
var _sim_log_lines: Array[String] = []

# ---- 2v2 对战模拟器 ----
var _sim2_body: VBoxContainer
var _sim2_setup: Dictionary = {}
var _sim2_state: Dictionary = {}
var _sim2_rng: RandomNumberGenerator
var _sim2_species_search: Dictionary = {}
var _sim2_species_option: Dictionary = {}
var _sim2_species_filtered: Dictionary = {}
var _sim2_level_spin: Dictionary = {}
var _sim2_item_option: Dictionary = {}
var _sim2_moves_preview: Dictionary = {}
var _sim2_seed_spin: SpinBox
var _sim2_move_option: Array[OptionButton] = []
var _sim2_target_option: Array[OptionButton] = []
var _sim2_btn_start: Button
var _sim2_btn_turn: Button
var _sim2_btn_auto: Button
var _sim2_status_label: RichTextLabel
var _sim2_log_label: RichTextLabel
var _sim2_log_scroll: ScrollContainer
var _sim2_log_lines: Array[String] = []

# ---- 调试器 ----
var _debug_bar: VBoxContainer
var _debug_step_btn: Button
var _debug_over_btn: Button
var _debug_continue_btn: Button
var _debug_rewind_btn: Button
var _debug_jump_edit: LineEdit
var _debug_jump_btn: Button
var _bp: Dictionary = {}
var _debug_snapshots: Array = []

var _desktop_layer: Control
var _gba_ui: Control

## 标题画面与主界面统一为 GBA 240×160（720×480 窗口，3× 整数放大）。
## 原桌面控件构建在隐藏的 DesktopLayer 中仅作为数据/逻辑与回归兼容层，实际显示的是 GbaUi。
func _apply_gba_display() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_size = Vector2i(240, 160)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	if DisplayServer.get_name() != "headless":
		win.size = Vector2i(720, 480)

func _ready() -> void:
	_apply_gba_display()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_data()
	theme = _build_theme()
	_build_ui()
	_populate_map_list()
	_select_default()
	_populate_trainer_list()
	_select_default_trainer()
	_populate_species_list()
	_select_default_species()
	_populate_calc_species_list()
	_select_default_calc_species()
	_refresh_battle()
	_ensure_sim_setup()
	_ensure_sim2_setup()
	_build_gba_ui()

func _ensure_cry_player() -> void:
	if _cry_player != null:
		return
	_cry_player = AudioStreamPlayer.new()
	add_child(_cry_player)
	_cry_player.finished.connect(func() -> void:
		_cry_species = ""
		if _species_info_label != null and _current_species_key != "":
			_refresh_species_detail())

# ---------------------------------------------------------------------------
# 数据读取
# ---------------------------------------------------------------------------

func _read_json(path: String) -> Dictionary:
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

func _load_data() -> void:
	_manifest = _read_json("res://data/manifest.json")
	_maps_index = _read_json("res://data/maps_index.json").get("maps", [])
	_atlases = _read_json("res://data/atlases.json")
	_wild = _read_json("res://data/wild_encounters.json")
	_names = _read_json("res://data/names.json")
	var tr_data := _read_json("res://data/trainers.json")
	_trainer_count = int(tr_data.get("count", 0))
	_trainer_entries = tr_data.get("trainers", []) if tr_data.get("trainers") is Array else []
	_trainer_index.clear()
	for e in _trainer_entries:
		if e is Dictionary:
			_trainer_index[str((e as Dictionary).get("id", ""))] = e
	var poke_doc := _read_json("res://data/pokemon.json")
	_pokemon_data = poke_doc.get("species", {}) if poke_doc.get("species") is Dictionary else {}
	var moves_doc := _read_json("res://data/moves.json")
	_moves_data = moves_doc.get("moves", {}) if moves_doc.get("moves") is Dictionary else {}
	_type_chart = _read_json("res://data/type_chart.json")
	_species_entries.clear()
	_species_index.clear()
	_species_keys_by_id.clear()
	if _pokemon_data is Dictionary:
		for key in _pokemon_data.keys():
			var rec := _pokemon_data[key] as Dictionary
			var item := {"key": str(key), "id": int(rec.get("id", 0)), "name": str(rec.get("name", key)), "data": rec}
			_species_entries.append(item)
			_species_index[str(key)] = rec
			_species_keys_by_id[int(rec.get("id", 0))] = str(key)
		_species_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("id", 0)) < int(b.get("id", 0)))
	var tables_doc := _read_json("res://data/scripts/tables.json")
	_tables_data = tables_doc.get("tables", {}) if tables_doc.get("tables") is Dictionary else {}

# ---------------------------------------------------------------------------
# 主题与样式
# ---------------------------------------------------------------------------

func _style(bg: Color, border: Color, radius: int = 8, border_w: int = 1,
		pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

func _build_theme() -> Theme:
	var th := Theme.new()
	var font: Font = null
	if ResourceLoader.exists("res://assets/fonts/NotoSansCJK-Regular.ttc"):
		font = load("res://assets/fonts/NotoSansCJK-Regular.ttc") as Font
	if font == null:
		var ff := FontFile.new()
		var err := ff.load_dynamic_font("res://assets/fonts/NotoSansCJK-Regular.ttc")
		if err == OK:
			font = ff
	if font != null:
		th.default_font = font
	th.default_font_size = 14
	th.set_color("font_color", "Label", C_TEXT)
	th.set_color("font_color", "Button", C_TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", C_GOLD)
	th.set_color("font_hover_pressed_color", "Button", C_GOLD)
	th.set_color("font_disabled_color", "Button", C_DIM)
	th.set_color("font_color", "CheckButton", C_TEXT)
	th.set_color("font_hover_color", "CheckButton", Color.WHITE)
	th.set_color("font_pressed_color", "CheckButton", C_GOLD)
	th.set_color("font_hover_pressed_color", "CheckButton", C_GOLD)
	th.set_font_size("font_size", "Button", 13)
	th.set_font_size("font_size", "CheckButton", 13)
	th.set_font_size("font_size", "LineEdit", 13)
	th.set_stylebox("normal", "Button", _style(Color("#1e2939"), Color("#33435c"), 6, 1, 10, 5))
	th.set_stylebox("hover", "Button", _style(Color("#27364c"), Color("#4a6086"), 6, 1, 10, 5))
	th.set_stylebox("pressed", "Button", _style(Color("#334763"), C_GOLD, 6, 1, 10, 5))
	th.set_stylebox("disabled", "Button", _style(Color("#161d29"), Color("#222d3f"), 6, 1, 10, 5))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("normal", "LineEdit", _style(Color("#0d131c"), Color("#2b3a52"), 6, 1, 10, 6))
	th.set_stylebox("focus", "LineEdit", _style(Color("#0d131c"), C_GOLD, 6, 1, 10, 6))
	th.set_stylebox("read_only", "LineEdit", _style(Color("#0d131c"), Color("#2b3a52"), 6, 1, 10, 6))
	th.set_color("font_color", "LineEdit", C_TEXT)
	th.set_color("font_placeholder_color", "LineEdit", C_DIM)
	th.set_color("caret_color", "LineEdit", C_GOLD)
	return th

func _label(text: String, size: int = 14, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _panel(bg: Color, border: Color, radius: int = 10, pad_h: int = 0, pad_v: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(bg, border, radius, 1, pad_h, pad_v))
	return p

# ---------------------------------------------------------------------------
# 界面构建
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_desktop_layer = Control.new()
	_desktop_layer.name = "DesktopLayer"
	# 旧桌面控件保留（可见性/文本逻辑供回归测试与 GBA 界面复用），但移出 240×160 视口并全透明。
	_desktop_layer.visible = true
	_desktop_layer.modulate = Color(1, 1, 1, 0)
	_desktop_layer.position = Vector2(-4096, -4096)
	_desktop_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desktop_layer.size = Vector2(1280, 800)
	add_child(_desktop_layer)
	var ui_root: Control = _desktop_layer

	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	ui_root.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(_build_topbar())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)
	_map_body = body

	body.add_child(_build_left_panel())
	body.add_child(_build_center_panel())
	body.add_child(_build_right_panel())

	_trainer_body = _build_trainer_body()
	_trainer_body.visible = false
	root.add_child(_trainer_body)

	_poke_body = _build_pokemon_body()
	_poke_body.visible = false
	root.add_child(_poke_body)

	_texts_body = _build_texts_body()
	_texts_body.visible = false
	root.add_child(_texts_body)

	_calc_body = _build_calc_body()
	_calc_body.visible = false
	root.add_child(_calc_body)

	_battle_body = _build_battle_body()
	_battle_body.visible = false
	root.add_child(_battle_body)

	_sim_body = _build_sim_body()
	_sim_body.visible = false
	root.add_child(_sim_body)

	_sim2_body = _build_sim2_body()
	_sim2_body.visible = false
	root.add_child(_sim2_body)

	_items_body = _build_items_body()
	_items_body.visible = false
	root.add_child(_items_body)

	_build_global_panel()

func _build_topbar() -> PanelContainer:
	var p := _panel(C_PANEL, C_BORDER, 10, 16, 8)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	p.add_child(hb)
	hb.add_child(_label("丰缘地图浏览器", 18, C_GOLD))
	var msep := VSeparator.new()
	hb.add_child(msep)
	_btn_view_maps = Button.new()
	_btn_view_maps.text = "地图浏览"
	_btn_view_maps.tooltip_text = "查看地图、事件脚本与野生遭遇"
	_btn_view_maps.focus_mode = Control.FOCUS_NONE
	_btn_view_maps.add_theme_font_size_override("font_size", 12)
	_btn_view_maps.pressed.connect(func() -> void: set_view("maps"))
	hb.add_child(_btn_view_maps)
	_btn_view_trainers = Button.new()
	_btn_view_trainers.text = "训练家图鉴"
	_btn_view_trainers.tooltip_text = "浏览训练家、职业与队伍配置"
	_btn_view_trainers.focus_mode = Control.FOCUS_NONE
	_btn_view_trainers.add_theme_font_size_override("font_size", 12)
	_btn_view_trainers.pressed.connect(func() -> void: set_view("trainers"))
	hb.add_child(_btn_view_trainers)
	_btn_view_species = Button.new()
	_btn_view_species.text = "宝可梦图鉴"
	_btn_view_species.tooltip_text = "浏览宝可梦能力值、属性、进化与招式学习表"
	_btn_view_species.focus_mode = Control.FOCUS_NONE
	_btn_view_species.add_theme_font_size_override("font_size", 12)
	_btn_view_species.pressed.connect(func() -> void: set_view("pokemon"))
	hb.add_child(_btn_view_species)
	_btn_view_texts = Button.new()
	_btn_view_texts.text = "文本表"
	_btn_view_texts.tooltip_text = "浏览 7,955 条文本及其 GBA 字节与字符集明细"
	_btn_view_texts.focus_mode = Control.FOCUS_NONE
	_btn_view_texts.add_theme_font_size_override("font_size", 12)
	_btn_view_texts.pressed.connect(func() -> void: set_view("texts"))
	hb.add_child(_btn_view_texts)
	_btn_view_calc = Button.new()
	_btn_view_calc.text = "培育计算"
	_btn_view_calc.tooltip_text = "个体值 / 努力值 / 性格能力值计算、孵蛋兼容性与 IV 遗传模拟"
	_btn_view_calc.focus_mode = Control.FOCUS_NONE
	_btn_view_calc.add_theme_font_size_override("font_size", 12)
	_btn_view_calc.pressed.connect(func() -> void: set_view("calc"))
	hb.add_child(_btn_view_calc)
	_btn_view_battle = Button.new()
	_btn_view_battle.text = "战斗计算"
	_btn_view_battle.tooltip_text = "第三世代伤害 / 命中 / 捕捉 / 经验计算（对齐 pokeemerald）"
	_btn_view_battle.focus_mode = Control.FOCUS_NONE
	_btn_view_battle.add_theme_font_size_override("font_size", 12)
	_btn_view_battle.pressed.connect(func() -> void: set_view("battle"))
	hb.add_child(_btn_view_battle)
	_btn_view_sim = Button.new()
	_btn_view_sim.text = "对战模拟"
	_btn_view_sim.tooltip_text = "回合制对战模拟：先制 / 速度、命中、暴击、异常状态、天气与经验升级"
	_btn_view_sim.focus_mode = Control.FOCUS_NONE
	_btn_view_sim.add_theme_font_size_override("font_size", 12)
	_btn_view_sim.pressed.connect(func() -> void: set_view("sim"))
	hb.add_child(_btn_view_sim)
	_btn_view_items = Button.new()
	_btn_view_items.text = "道具图鉴"
	_btn_view_items.tooltip_text = "浏览原版全部 310 种道具：分类、价格、说明、携带效果与战斗 / 场地用途"
	_btn_view_items.focus_mode = Control.FOCUS_NONE
	_btn_view_items.add_theme_font_size_override("font_size", 12)
	_btn_view_items.pressed.connect(func() -> void: set_view("items"))
	hb.add_child(_btn_view_items)
	_update_mode_buttons()
	var badge := _label("pokeemerald · BPEE", 11, Color("#9fd4ff"))
	badge.tooltip_text = "数据源 pret/pokeemerald（美版 BPEE 反编译）· Godot 4.3"
	badge.add_theme_stylebox_override("normal", _style(Color("#1d2c40"), Color("#315070"), 6, 1, 8, 3))
	hb.add_child(badge)
	hb.add_child(_build_global_search_edit())
	var n_maps := int(_manifest.get("maps", _maps_index.size()))
	var n_pairs := int((_atlases.get("pairs", {}) as Dictionary).size())
	var n_wild := int(_wild.get("count", 0))
	var n_layouts := int(_manifest.get("layouts", 0))
	var n_scripts := int((_manifest.get("scripts", {}) as Dictionary).get("scripts", 0))
	var stats_lbl := _label("%d 地图 · %d 图块 · %d 训练家 · %d 脚本" % [
		n_maps, n_pairs, _trainer_count, n_scripts], 12, C_MUTED)
	stats_lbl.tooltip_text = "地图 %d 张 / 布局 %d 个 / 图块组合 %d 组 / 野生遭遇表 %d 张 / 训练家 %d 名 / 事件脚本 %d 段\n数据源 pret/pokeemerald · Godot 4.3" % [
		n_maps, n_layouts, n_pairs, n_wild, _trainer_count, n_scripts]
	stats_lbl.clip_text = true
	stats_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(stats_lbl)
	return p

func _build_global_search_edit() -> LineEdit:
	_global_search = LineEdit.new()
	_global_search.placeholder_text = "搜索地图 / 脚本 / 文本…"
	_global_search.tooltip_text = "输入即搜，回车确认；Esc 关闭结果面板"
	_global_search.clear_button_enabled = true
	_global_search.custom_minimum_size = Vector2(172, 26)
	_global_search.add_theme_font_size_override("font_size", 12)
	_global_search.text_changed.connect(_on_global_search_changed)
	_global_search.text_submitted.connect(func(_t: String) -> void: _run_global_search(_global_search.text))
	_global_timer = Timer.new()
	_global_timer.one_shot = true
	_global_timer.wait_time = 0.18
	_global_timer.timeout.connect(func() -> void: _run_global_search(_global_search.text))
	add_child(_global_timer)
	return _global_search

func _build_global_panel() -> void:
	_global_panel = _panel(C_PANEL, C_GOLD, 10, 12, 10)
	_global_panel.anchor_left = 0.5
	_global_panel.anchor_right = 0.5
	_global_panel.anchor_top = 0.0
	_global_panel.anchor_bottom = 0.0
	_global_panel.offset_left = -400
	_global_panel.offset_right = 400
	_global_panel.offset_top = 72
	_global_panel.offset_bottom = 680
	_global_panel.visible = false
	_global_panel.z_index = 20
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_global_panel.add_child(sc)
	_global_results_label = RichTextLabel.new()
	_global_results_label.bbcode_enabled = true
	_global_results_label.fit_content = true
	_global_results_label.scroll_active = false
	_global_results_label.selection_enabled = true
	_global_results_label.meta_clicked.connect(_on_meta_clicked)
	_global_results_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_global_results_label.add_theme_color_override("default_color", C_TEXT)
	_global_results_label.add_theme_font_size_override("normal_font_size", 13)
	_global_results_label.add_theme_font_size_override("bold_font_size", 13)
	sc.add_child(_global_results_label)
	_desktop_layer.add_child(_global_panel)

func _build_gba_ui() -> void:
	if _gba_ui != null:
		return
	_gba_ui = GbaUi.new()
	_gba_ui.name = "GbaUi"
	_gba_ui.set("main", self)
	_gba_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_gba_ui)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _global_panel != null and _global_panel.visible:
		_close_global_panel()
		get_viewport().set_input_as_handled()

func _build_texts_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)

	var lp := _panel(C_PANEL, C_BORDER, 10)
	lp.custom_minimum_size = Vector2(272, 0)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 10)
	lm.add_theme_constant_override("margin_right", 8)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	lp.add_child(lm)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lm.add_child(lvb)
	var head := HBoxContainer.new()
	head.add_child(_label("文本列表", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_texts_count_label = _label("", 11, C_DIM)
	head.add_child(_texts_count_label)
	lvb.add_child(head)
	_texts_search = LineEdit.new()
	_texts_search.placeholder_text = "搜索文本标签 / 内容 / 文件…"
	_texts_search.clear_button_enabled = true
	_texts_search.text_changed.connect(_on_texts_search_changed)
	lvb.add_child(_texts_search)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(sc)
	_texts_list = ItemList.new()
	_texts_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_texts_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texts_list.focus_mode = Control.FOCUS_NONE
	_texts_list.add_theme_font_size_override("font_size", 12)
	_texts_list.add_theme_color_override("font_color", C_TEXT)
	_texts_list.add_theme_color_override("font_selected_color", C_GOLD)
	_texts_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_texts_list.add_theme_stylebox_override("selected", _style(Color("#1e2939"), C_GOLD, 4, 1, 6, 3))
	_texts_list.add_theme_stylebox_override("selected_focus", _style(Color("#1e2939"), C_GOLD, 4, 1, 6, 3))
	_texts_list.item_selected.connect(_on_text_item_selected)
	sc.add_child(_texts_list)
	body.add_child(lp)

	var rp := _panel(C_PANEL, C_BORDER, 10)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 10)
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_theme_constant_override("margin_bottom", 10)
	rp.add_child(rm)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	rm.add_child(rvb)
	var rhead := HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	_text_detail_title = _label("文本详情", 15, C_GOLD)
	rhead.add_child(_text_detail_title)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)
	rhead.add_child(_label("数据源 data/scripts/texts.json · charmap.json", 11, C_DIM))
	rvb.add_child(rhead)
	var dsc := ScrollContainer.new()
	dsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(dsc)
	_text_info_label = RichTextLabel.new()
	_text_info_label.bbcode_enabled = true
	_text_info_label.fit_content = true
	_text_info_label.scroll_active = false
	_text_info_label.selection_enabled = true
	_text_info_label.meta_clicked.connect(_on_meta_clicked)
	_text_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_info_label.add_theme_color_override("default_color", C_TEXT)
	_text_info_label.add_theme_font_size_override("normal_font_size", 13)
	_text_info_label.add_theme_font_size_override("bold_font_size", 13)
	dsc.add_child(_text_info_label)
	body.add_child(rp)
	return body

func _build_left_panel() -> PanelContainer:
	var p := _panel(C_PANEL, C_BORDER, 10)
	p.custom_minimum_size = Vector2(272, 0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	p.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	head.add_child(_label("地图列表", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_count_label = _label("", 11, C_DIM)
	head.add_child(_count_label)
	vb.add_child(head)

	_search_box = LineEdit.new()
	_search_box.placeholder_text = "搜索地图名 / ID / 图块组合…"
	_search_box.clear_button_enabled = true
	_search_box.text_changed.connect(_on_search_changed)
	vb.add_child(_search_box)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	_map_list = VBoxContainer.new()
	_map_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_list.add_theme_constant_override("separation", 2)
	sc.add_child(_map_list)
	return p

func _build_center_panel() -> PanelContainer:
	var p := _panel(C_PANEL_ALT, C_BORDER, 10)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	p.add_child(vb)

	# 工具栏
	var tb_panel := PanelContainer.new()
	tb_panel.add_theme_stylebox_override("panel", _style(Color("#131b27"), Color("#253248"), 0, 1, 10, 6))
	vb.add_child(tb_panel)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 6)
	tb_panel.add_child(tb)

	var b_minus := Button.new()
	b_minus.text = "－"
	b_minus.tooltip_text = "缩小（滚轮向下）"
	b_minus.custom_minimum_size = Vector2(34, 28)
	b_minus.focus_mode = Control.FOCUS_NONE
	b_minus.pressed.connect(func() -> void: _canvas.zoom_at(1.0 / 1.2, _canvas.size * 0.5))
	tb.add_child(b_minus)
	var b_plus := Button.new()
	b_plus.text = "＋"
	b_plus.tooltip_text = "放大（滚轮向上）"
	b_plus.custom_minimum_size = Vector2(34, 28)
	b_plus.focus_mode = Control.FOCUS_NONE
	b_plus.pressed.connect(func() -> void: _canvas.zoom_at(1.2, _canvas.size * 0.5))
	tb.add_child(b_plus)
	var b_fit := Button.new()
	b_fit.text = "适应窗口"
	b_fit.tooltip_text = "重置缩放并居中地图"
	b_fit.focus_mode = Control.FOCUS_NONE
	b_fit.pressed.connect(func() -> void: _canvas.fit_view())
	tb.add_child(b_fit)

	var sep := VSeparator.new()
	sep.custom_minimum_size = Vector2(8, 0)
	tb.add_child(sep)

	var chk_coll := _tool_check("碰撞", false, "显示 / 隐藏碰撞格（红色半透明覆盖）")
	chk_coll.toggled.connect(func(on: bool) -> void:
		_canvas.show_collision = on
		_canvas.queue_redraw())
	tb.add_child(chk_coll)
	var chk_ev := _tool_check("事件", true, "显示 / 隐藏 NPC、传送点、触发器与告示牌标记")
	chk_ev.toggled.connect(func(on: bool) -> void:
		_canvas.show_events = on
		_canvas.queue_redraw())
	tb.add_child(chk_ev)
	var chk_bd := _tool_check("边框", true, "显示 / 隐藏地图外圈边框图块")
	chk_bd.toggled.connect(func(on: bool) -> void:
		_canvas.show_border = on
		_canvas.queue_redraw())
	tb.add_child(chk_bd)
	var chk_grid := _tool_check("网格", false, "显示 / 隐藏 16px 瓦片网格（放大到 50% 以上可见）")
	chk_grid.toggled.connect(func(on: bool) -> void:
		_canvas.show_grid = on
		_canvas.queue_redraw())
	tb.add_child(chk_grid)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(sp)
	_zoom_label = _label("缩放 200%", 12, C_MUTED)
	tb.add_child(_zoom_label)

	# 画布
	_canvas = MapCanvas.new()
	_canvas.name = "MapCanvas"
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.zoom_changed.connect(_on_zoom_changed)
	_canvas.hover_changed.connect(_on_hover_changed)
	_canvas.event_clicked.connect(_on_event_clicked)
	vb.add_child(_canvas)

	# 状态栏
	var st_panel := PanelContainer.new()
	st_panel.add_theme_stylebox_override("panel", _style(Color("#131b27"), Color("#253248"), 0, 1, 10, 5))
	vb.add_child(st_panel)
	var st := HBoxContainer.new()
	st.add_theme_constant_override("separation", 12)
	st_panel.add_child(st)
	_hover_label = _label("将鼠标移到地图上查看格子与元瓦片信息 · 左键拖拽平移 · 滚轮缩放", 12, C_MUTED)
	_hover_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hover_label.clip_text = true
	st.add_child(_hover_label)
	st.add_child(_label("● 物件　◆ 传送　▢ 触发　■ 告示", 11, C_DIM))
	return p

func _tool_check(text: String, pressed: bool, tip: String) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.tooltip_text = tip
	c.button_pressed = pressed
	c.focus_mode = Control.FOCUS_NONE
	return c

func _build_right_panel() -> PanelContainer:
	var p := _panel(C_PANEL, C_BORDER, 10)
	p.custom_minimum_size = Vector2(336, 0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	p.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_right_title = _label("地图详情", 15, C_GOLD)
	head.add_child(_right_title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_run_btn = Button.new()
	_run_btn.text = "▶ 运行"
	_run_btn.tooltip_text = "用内置事件脚本解释器执行当前脚本"
	_run_btn.focus_mode = Control.FOCUS_NONE
	_run_btn.add_theme_font_size_override("font_size", 11)
	_run_btn.custom_minimum_size = Vector2(0, 24)
	_run_btn.visible = false
	_run_btn.pressed.connect(_on_run_pressed)
	head.add_child(_run_btn)
	_back_btn = Button.new()
	_back_btn.text = "← 返回详情"
	_back_btn.focus_mode = Control.FOCUS_NONE
	_back_btn.add_theme_font_size_override("font_size", 11)
	_back_btn.custom_minimum_size = Vector2(0, 24)
	_back_btn.visible = false
	_back_btn.pressed.connect(_on_back_pressed)
	head.add_child(_back_btn)
	_right_hint = _label("事件标记可叠加查看", 11, C_DIM)
	head.add_child(_right_hint)
	vb.add_child(head)
	vb.add_child(_build_debug_bar())

	_info_scroll = ScrollContainer.new()
	_info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_info_scroll)
	_info_label = RichTextLabel.new()
	_info_label.bbcode_enabled = true
	_info_label.fit_content = true
	_info_label.scroll_active = false
	_info_label.selection_enabled = true
	_info_label.meta_clicked.connect(_on_meta_clicked)
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_label.add_theme_color_override("default_color", C_TEXT)
	_info_label.add_theme_font_size_override("normal_font_size", 13)
	_info_label.add_theme_font_size_override("bold_font_size", 13)
	_info_scroll.add_child(_info_label)

	_script_scroll = ScrollContainer.new()
	_script_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_script_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_script_scroll.visible = false
	vb.add_child(_script_scroll)
	_script_label = RichTextLabel.new()
	_script_label.bbcode_enabled = true
	_script_label.fit_content = true
	_script_label.scroll_active = false
	_script_label.selection_enabled = true
	_script_label.meta_clicked.connect(_on_meta_clicked)
	_script_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_script_label.add_theme_color_override("default_color", C_TEXT)
	_script_label.add_theme_font_size_override("normal_font_size", 13)
	_script_label.add_theme_font_size_override("bold_font_size", 13)
	_script_scroll.add_child(_script_label)

	_run_scroll = ScrollContainer.new()
	_run_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_run_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_run_scroll.visible = false
	vb.add_child(_run_scroll)
	var run_vb := VBoxContainer.new()
	run_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	run_vb.add_theme_constant_override("separation", 8)
	_run_scroll.add_child(run_vb)
	_run_label = RichTextLabel.new()
	_run_label.bbcode_enabled = true
	_run_label.fit_content = true
	_run_label.scroll_active = false
	_run_label.selection_enabled = true
	_run_label.meta_clicked.connect(_on_meta_clicked)
	_run_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_label.add_theme_color_override("default_color", C_TEXT)
	_run_label.add_theme_font_size_override("normal_font_size", 13)
	_run_label.add_theme_font_size_override("bold_font_size", 13)
	run_vb.add_child(_run_label)
	_run_choices = VBoxContainer.new()
	_run_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_choices.add_theme_constant_override("separation", 6)
	run_vb.add_child(_run_choices)
	vb.add_child(_build_run_gba_panel())
	return p


func _debug_btn(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.custom_minimum_size = Vector2(0, 24)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _build_debug_bar() -> VBoxContainer:
	_debug_bar = VBoxContainer.new()
	_debug_bar.visible = false
	_debug_bar.add_theme_constant_override("separation", 4)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 4)
	_debug_step_btn = _debug_btn("单步", "执行下一条指令后暂停")
	_debug_step_btn.pressed.connect(_on_debug_step)
	row1.add_child(_debug_step_btn)
	_debug_over_btn = _debug_btn("步过", "单步执行；遇到 call / callstd 时直接跳过整个子脚本")
	_debug_over_btn.pressed.connect(_on_debug_over)
	row1.add_child(_debug_over_btn)
	_debug_continue_btn = _debug_btn("▶ 继续", "从暂停处继续运行，直到结束、等待选择或命中断点")
	_debug_continue_btn.pressed.connect(_on_debug_continue)
	row1.add_child(_debug_continue_btn)
	_debug_rewind_btn = _debug_btn("↶ 回退", "回退到上一次单步 / 继续 / 选择前")
	_debug_rewind_btn.pressed.connect(_on_debug_rewind)
	row1.add_child(_debug_rewind_btn)
	_debug_bar.add_child(row1)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	_debug_jump_edit = LineEdit.new()
	_debug_jump_edit.placeholder_text = "跳转到脚本标签（如 LittlerootTown_EventScript_Twin）…"
	_debug_jump_edit.clear_button_enabled = true
	_debug_jump_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_debug_jump_edit.add_theme_font_size_override("font_size", 11)
	_debug_jump_edit.text_submitted.connect(func(_t: String) -> void: _on_debug_jump())
	row2.add_child(_debug_jump_edit)
	_debug_jump_btn = Button.new()
	_debug_jump_btn.text = "跳转"
	_debug_jump_btn.tooltip_text = "从输入的脚本标签重新开始运行"
	_debug_jump_btn.focus_mode = Control.FOCUS_NONE
	_debug_jump_btn.add_theme_font_size_override("font_size", 11)
	_debug_jump_btn.custom_minimum_size = Vector2(46, 24)
	_debug_jump_btn.pressed.connect(_on_debug_jump)
	row2.add_child(_debug_jump_btn)
	_debug_bar.add_child(row2)
	return _debug_bar

func _build_run_gba_panel() -> PanelContainer:
	var p := _panel(C_PANEL_ALT, C_BORDER, 8, 8, 8)
	_run_gba_panel = p
	p.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	p.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_label("GBA 字节预览", 12, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_run_gba_prev_btn = Button.new()
	_run_gba_prev_btn.text = "◀"
	_run_gba_prev_btn.tooltip_text = "上一条对话"
	_run_gba_prev_btn.focus_mode = Control.FOCUS_NONE
	_run_gba_prev_btn.add_theme_font_size_override("font_size", 10)
	_run_gba_prev_btn.custom_minimum_size = Vector2(26, 22)
	_run_gba_prev_btn.add_theme_stylebox_override("normal", _style(Color("#0f1622"), Color("#2b3a52"), 5, 1, 4, 2))
	_run_gba_prev_btn.add_theme_stylebox_override("hover", _style(Color("#182233"), C_ACCENT, 5, 1, 4, 2))
	_run_gba_prev_btn.pressed.connect(_on_gba_nav.bind(-1))
	head.add_child(_run_gba_prev_btn)
	_run_gba_index_label = _label("0 / 0", 11, C_DIM)
	_run_gba_index_label.custom_minimum_size = Vector2(40, 0)
	_run_gba_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_run_gba_index_label)
	_run_gba_next_btn = Button.new()
	_run_gba_next_btn.text = "▶"
	_run_gba_next_btn.tooltip_text = "下一条对话"
	_run_gba_next_btn.focus_mode = Control.FOCUS_NONE
	_run_gba_next_btn.add_theme_font_size_override("font_size", 10)
	_run_gba_next_btn.custom_minimum_size = Vector2(26, 22)
	_run_gba_next_btn.add_theme_stylebox_override("normal", _style(Color("#0f1622"), Color("#2b3a52"), 5, 1, 4, 2))
	_run_gba_next_btn.add_theme_stylebox_override("hover", _style(Color("#182233"), C_ACCENT, 5, 1, 4, 2))
	_run_gba_next_btn.pressed.connect(_on_gba_nav.bind(1))
	head.add_child(_run_gba_next_btn)
	vb.add_child(head)

	_run_gba_msg_label = _label("", 11, C_TEXT)
	_run_gba_msg_label.clip_text = true
	_run_gba_msg_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_run_gba_msg_label.custom_minimum_size = Vector2(0, 18)
	_run_gba_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_run_gba_msg_label)

	var hex_panel := PanelContainer.new()
	hex_panel.add_theme_stylebox_override("panel", _style(Color("#0b1017"), Color("#1e2a3c"), 6, 6, 5))
	_run_gba_hex_box = VBoxContainer.new()
	_run_gba_hex_box.add_theme_constant_override("separation", 1)
	hex_panel.add_child(_run_gba_hex_box)
	vb.add_child(hex_panel)

	var tok_panel := PanelContainer.new()
	tok_panel.add_theme_stylebox_override("panel", _style(Color("#0b1017"), Color("#1e2a3c"), 6, 6, 5))
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 3)
	tok_panel.add_child(tvb)
	tvb.add_child(_label("字节明细　偏移 / 字节 / 含义", 10, C_DIM))
	var tok_scroll := ScrollContainer.new()
	tok_scroll.custom_minimum_size = Vector2(0, 100)
	tok_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tok_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_child(tok_scroll)
	_run_gba_token_box = VBoxContainer.new()
	_run_gba_token_box.add_theme_constant_override("separation", 1)
	_run_gba_token_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tok_scroll.add_child(_run_gba_token_box)
	vb.add_child(tok_panel)

	_run_gba_meta_label = _label("", 10, C_DIM)
	_run_gba_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_run_gba_meta_label)
	return p

# ---------------------------------------------------------------------------
# 训练家图鉴
# ---------------------------------------------------------------------------

func _build_trainer_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)

	var lp := _panel(C_PANEL, C_BORDER, 10)
	lp.custom_minimum_size = Vector2(272, 0)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 10)
	lm.add_theme_constant_override("margin_right", 8)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	lp.add_child(lm)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lm.add_child(lvb)
	var head := HBoxContainer.new()
	head.add_child(_label("训练家列表", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_trainer_count_label = _label("", 11, C_DIM)
	head.add_child(_trainer_count_label)
	lvb.add_child(head)
	_trainer_search = LineEdit.new()
	_trainer_search.placeholder_text = "搜索训练家名 / 职业 / 宝可梦…"
	_trainer_search.clear_button_enabled = true
	_trainer_search.text_changed.connect(_on_trainer_search_changed)
	lvb.add_child(_trainer_search)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(sc)
	_trainer_list = VBoxContainer.new()
	_trainer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trainer_list.add_theme_constant_override("separation", 2)
	sc.add_child(_trainer_list)
	body.add_child(lp)

	var rp := _panel(C_PANEL, C_BORDER, 10)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 10)
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_theme_constant_override("margin_bottom", 10)
	rp.add_child(rm)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	rm.add_child(rvb)
	var rhead := HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	_trainer_detail_title = _label("训练家详情", 15, C_GOLD)
	rhead.add_child(_trainer_detail_title)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)
	rhead.add_child(_label("数据源 data/trainers.json", 11, C_DIM))
	rvb.add_child(rhead)
	var dsc := ScrollContainer.new()
	dsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(dsc)
	_trainer_info_label = RichTextLabel.new()
	_trainer_info_label.bbcode_enabled = true
	_trainer_info_label.fit_content = true
	_trainer_info_label.scroll_active = false
	_trainer_info_label.selection_enabled = true
	_trainer_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trainer_info_label.add_theme_color_override("default_color", C_TEXT)
	_trainer_info_label.add_theme_font_size_override("normal_font_size", 13)
	_trainer_info_label.add_theme_font_size_override("bold_font_size", 13)
	dsc.add_child(_trainer_info_label)
	body.add_child(rp)
	return body

func _update_mode_buttons() -> void:
	if _btn_view_maps != null:
		_btn_view_maps.add_theme_color_override("font_color", C_GOLD if _view_mode == "maps" else C_TEXT)
	if _btn_view_trainers != null:
		_btn_view_trainers.add_theme_color_override("font_color", C_GOLD if _view_mode == "trainers" else C_TEXT)
	if _btn_view_species != null:
		_btn_view_species.add_theme_color_override("font_color", C_GOLD if _view_mode == "pokemon" else C_TEXT)
	if _btn_view_texts != null:
		_btn_view_texts.add_theme_color_override("font_color", C_GOLD if _view_mode == "texts" else C_TEXT)
	if _btn_view_calc != null:
		_btn_view_calc.add_theme_color_override("font_color", C_GOLD if _view_mode == "calc" else C_TEXT)
	if _btn_view_battle != null:
		_btn_view_battle.add_theme_color_override("font_color", C_GOLD if _view_mode == "battle" else C_TEXT)
	if _btn_view_sim != null:
		_btn_view_sim.add_theme_color_override("font_color", C_GOLD if (_view_mode == "sim" or _view_mode == "sim2") else C_TEXT)
	if _btn_view_items != null:
		_btn_view_items.add_theme_color_override("font_color", C_GOLD if _view_mode == "items" else C_TEXT)

func set_view(mode: String) -> void:
	if mode != "maps" and mode != "trainers" and mode != "pokemon" and mode != "texts" and mode != "calc" and mode != "battle" and mode != "sim" and mode != "sim2" and mode != "items":
		return
	_view_mode = mode
	if mode == "texts":
		_populate_texts_list()
	if mode == "items":
		_populate_items_list()
	if mode == "battle":
		_refresh_battle()
	if mode == "sim":
		if _sim_state.is_empty():
			sim_start_battle()
		else:
			_sim_refresh_ui()
	if mode == "sim2":
		if _sim2_state.is_empty():
			sim2_start_battle()
		else:
			_sim2_refresh_ui()
	if _map_body != null:
		_map_body.visible = mode == "maps"
	if _trainer_body != null:
		_trainer_body.visible = mode == "trainers"
	if _poke_body != null:
		_poke_body.visible = mode == "pokemon"
	if _texts_body != null:
		_texts_body.visible = mode == "texts"
	if _calc_body != null:
		_calc_body.visible = mode == "calc"
	if _battle_body != null:
		_battle_body.visible = mode == "battle"
	if _sim_body != null:
		_sim_body.visible = mode == "sim"
	if _sim2_body != null:
		_sim2_body.visible = mode == "sim2"
	if _items_body != null:
		_items_body.visible = mode == "items"
	_close_global_panel()
	_update_mode_buttons()
	if _gba_ui != null and not bool(_gba_ui.get("_internal_nav")):
		_gba_ui.call("on_set_view", mode)

func _trainer_item_name(item: String) -> String:
	var key := item
	if key.begins_with("ITEM_"):
		key = key.substr(5)
	if key == "" or key == "NONE":
		return ""
	var rec: Dictionary = (_names.get("items", {}) as Dictionary).get(key, {})
	return str(rec.get("name", key.replace("_", " ")))

func _trainer_display_name(entry: Dictionary) -> String:
	var nm := str(entry.get("name", ""))
	if nm != "":
		return nm
	return str(entry.get("id", "?"))

func _populate_trainer_list() -> void:
	for c in _trainer_list.get_children():
		c.queue_free()
	_trainer_buttons.clear()
	for e in _trainer_entries:
		if not (e is Dictionary):
			continue
		var entry := e as Dictionary
		if str(entry.get("id", "")) == "NONE":
			continue
		var b := Button.new()
		var nm := str(entry.get("name", ""))
		var cls := str(entry.get("class_name", entry.get("class", "")))
		b.text = ("%s · %s" % [nm, cls]) if nm != "" else str(entry.get("id", "?"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 27)
		b.add_theme_font_size_override("font_size", 12)
		var party: Array = entry.get("party", [])
		b.tooltip_text = "%s\n%s · %s\n队伍 %d 只" % [
			str(entry.get("id", "")), nm, cls, party.size()]
		b.pressed.connect(_on_trainer_button_pressed.bind(entry))
		_trainer_list.add_child(b)
		var hay_parts: Array[String] = [
			str(entry.get("id", "")), nm, str(entry.get("class", "")), cls]
		for pm in party:
			if pm is Dictionary:
				var pd := pm as Dictionary
				hay_parts.append(str(pd.get("species", "")))
				hay_parts.append(str(pd.get("species_name", "")))
		_trainer_buttons.append({"button": b, "entry": entry, "hay": " ".join(hay_parts).to_lower()})
	_update_trainer_count_label(_trainer_buttons.size())

func _update_trainer_count_label(shown: int) -> void:
	if _trainer_count_label != null:
		_trainer_count_label.text = "显示 %d / %d" % [shown, _trainer_buttons.size()]

func _on_trainer_search_changed(text: String) -> void:
	var q := text.strip_edges().to_lower()
	var shown := 0
	for item in _trainer_buttons:
		var b: Button = item["button"]
		var vis := q == "" or str(item["hay"]).contains(q)
		b.visible = vis
		if vis:
			shown += 1
	if _trainer_list != null and _trainer_list.get_parent() is ScrollContainer:
		(_trainer_list.get_parent() as ScrollContainer).scroll_vertical = 0
	_update_trainer_count_label(shown)

func _on_trainer_button_pressed(entry: Dictionary) -> void:
	select_trainer(entry)

func set_trainer_search_text(text: String) -> void:
	if _trainer_search == null:
		return
	_trainer_search.text = text
	_on_trainer_search_changed(text)

func _select_default_trainer() -> void:
	var target: Dictionary = {}
	if _trainer_index.has("SAWYER_1"):
		target = _trainer_index["SAWYER_1"] as Dictionary
	elif not _trainer_buttons.is_empty():
		target = (_trainer_buttons[0] as Dictionary)["entry"] as Dictionary
	if not target.is_empty():
		select_trainer(target)

func select_trainer_by_id(trainer_id: String) -> bool:
	if not _trainer_index.has(trainer_id):
		return false
	select_trainer(_trainer_index[trainer_id] as Dictionary)
	return true

func select_trainer(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	_selected_trainer = entry
	_update_trainer_detail(entry)
	var target: Button = null
	for item in _trainer_buttons:
		if item["entry"] == entry:
			target = item["button"]
			break
	if _selected_trainer_btn != null:
		_selected_trainer_btn.remove_theme_stylebox_override("normal")
		_selected_trainer_btn.remove_theme_stylebox_override("hover")
		_selected_trainer_btn.remove_theme_color_override("font_color")
		_selected_trainer_btn = target
	if _selected_trainer_btn != null:
		_selected_trainer_btn.add_theme_stylebox_override("normal", _style(Color("#2a3140"), C_GOLD, 6, 1, 8, 4))
		_selected_trainer_btn.add_theme_stylebox_override("hover", _style(Color("#343c4d"), C_GOLD, 6, 1, 8, 4))
		_selected_trainer_btn.add_theme_color_override("font_color", C_GOLD)

func _update_trainer_detail(entry: Dictionary) -> void:
	var lines: Array[String] = []
	var tid := str(entry.get("id", ""))
	var name := str(entry.get("name", ""))
	var cls_id := str(entry.get("class", ""))
	var cls_name := str(entry.get("class_name", cls_id))
	var title := name if name != "" else tid
	lines.append("[font_size=20][color=#f2c14e]%s[/color][/font_size]" % _bb_escape(title))
	lines.append("[color=#7f92aa][font_size=11]%s · %s[/font_size][/color]" % [_bb_escape(tid), _bb_escape(cls_name)])
	lines.append("")

	lines.append("[color=#f2c14e]基本信息[/color]")
	lines.append("训练家名　[color=#ffffff]%s[/color]" % (_bb_escape(name) if name != "" else "（无）"))
	lines.append("职业　[color=#ffffff]%s[/color] [color=#64758c]（%s）[/color]" % [_bb_escape(cls_name), _bb_escape(cls_id)])
	lines.append("编号　[color=#9fb3cc]%s[/color]" % _bb_escape(tid))
	lines.append("对战　[color=#ffffff]%s[/color]" % ("双打（2v2）" if bool(entry.get("double_battle", false)) else "单打"))
	var items: Array = entry.get("items", [])
	var item_parts: Array[String] = []
	for it in items:
		var item_ty := _trainer_item_name(str(it))
		if item_ty != "":
			item_parts.append(_bb_escape(item_ty))
	lines.append("持有道具　%s" % ("、".join(item_parts) if not item_parts.is_empty() else "[color=#64758c]无[/color]"))
	var party: Array = entry.get("party", [])
	lines.append("队伍　[color=#ffffff]%d 只[/color]" % party.size())

	if party.is_empty():
		lines.append("")
		lines.append("[color=#64758c]该训练家没有队伍数据。[/color]")
	else:
		lines.append("")
		lines.append("[color=#f2c14e]队伍配置[/color]")
		for i in party.size():
			if not (party[i] is Dictionary):
				continue
			var pm := party[i] as Dictionary
			var sp_id := str(pm.get("species", ""))
			var sp_name := str(pm.get("species_name", _species_name(sp_id)))
			var lv := int(pm.get("level", 0))
			var sp_label := "[url=species:%s][color=#7fd1a0]%s[/color][/url]" % [_bb_escape(sp_id), _bb_escape(sp_name)] if _species_index.has(sp_id) else _bb_escape(sp_name)
			lines.append("%d. %s　[color=#f2c14e]Lv.%d[/color]" % [i + 1, sp_label, lv])
			var meta: Array[String] = []
			if int(pm.get("iv", 0)) > 0:
				meta.append("IV %d" % int(pm.get("iv", 0)))
			var held := _trainer_item_name(str(pm.get("item", "")))
			if held == "":
				held = str(pm.get("item_name", ""))
			if held != "":
				meta.append("持有 " + _bb_escape(held))
			if not meta.is_empty():
				lines.append("　　[color=#8a9bb3]%s[/color]" % "　".join(meta))
			var moves: Array = pm.get("moves", [])
			var move_parts: Array[String] = []
			for mv in moves:
				if mv is Dictionary:
					var mid := str((mv as Dictionary).get("id", ""))
					var mname := str((mv as Dictionary).get("name", mid))
					if mid != "NONE" and mname != "-" and mname != "":
						move_parts.append(_bb_escape(mname))
			if move_parts.is_empty():
				lines.append("　　[color=#64758c]招式　按等级默认学习[/color]")
			else:
				lines.append("　　[color=#c9d6e6]招式　%s[/color]" % " / ".join(move_parts))
	lines.append("")
	lines.append("[color=#64758c][font_size=11]训练家名、职业与队伍来自 pokeemerald 训练家表；点击上方「地图浏览」返回地图。[/font_size][/color]")
	if _trainer_info_label != null:
		_trainer_info_label.text = "\n".join(lines)
	if _trainer_detail_title != null:
		_trainer_detail_title.text = "训练家详情 · %s" % title

# ---------------------------------------------------------------------------
# 宝可梦图鉴
# ---------------------------------------------------------------------------

func _build_pokemon_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)

	var lp := _panel(C_PANEL, C_BORDER, 10)
	lp.custom_minimum_size = Vector2(272, 0)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 10)
	lm.add_theme_constant_override("margin_right", 8)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	lp.add_child(lm)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lm.add_child(lvb)
	var head := HBoxContainer.new()
	head.add_child(_label("宝可梦列表", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_species_count_label = _label("", 11, C_DIM)
	head.add_child(_species_count_label)
	lvb.add_child(head)
	_species_search = LineEdit.new()
	_species_search.placeholder_text = "搜索名称 / 属性 / 特性…"
	_species_search.clear_button_enabled = true
	_species_search.text_changed.connect(_on_species_search_changed)
	lvb.add_child(_species_search)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(sc)
	_species_list = VBoxContainer.new()
	_species_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_species_list.add_theme_constant_override("separation", 2)
	sc.add_child(_species_list)
	body.add_child(lp)

	var rp := _panel(C_PANEL, C_BORDER, 10)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 10)
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_theme_constant_override("margin_bottom", 10)
	rp.add_child(rm)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	rm.add_child(rvb)
	var rhead := HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	_species_detail_title = _label("宝可梦详情", 15, C_GOLD)
	rhead.add_child(_species_detail_title)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)
	rhead.add_child(_label("数据源 data/pokemon.json · moves.json · type_chart.json", 11, C_DIM))
	rvb.add_child(rhead)
	var dsc := ScrollContainer.new()
	dsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(dsc)
	_species_info_label = RichTextLabel.new()
	_species_info_label.bbcode_enabled = true
	_species_info_label.fit_content = true
	_species_info_label.scroll_active = false
	_species_info_label.selection_enabled = true
	_species_info_label.meta_clicked.connect(_on_meta_clicked)
	_species_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_species_info_label.add_theme_color_override("default_color", C_TEXT)
	_species_info_label.add_theme_font_size_override("normal_font_size", 13)
	_species_info_label.add_theme_font_size_override("bold_font_size", 13)
	dsc.add_child(_species_info_label)
	body.add_child(rp)
	return body

func _fmt_bytes(n: int) -> String:
	if n < 1024:
		return "%d B" % n
	return "%.1f KB" % (float(n) / 1024.0)

func _append_species_forms(lines: Array[String], rec: Dictionary) -> void:
	var forms: Dictionary = rec.get("forms", {}) as Dictionary
	if forms.is_empty():
		return
	var kind := str(forms.get("kind", ""))
	var items: Array = forms.get("items", []) if forms.get("items") is Array else []
	match kind:
		"weather":
			lines.append("[color=#f2c14e]形态差异[/color]　[color=#64758c]随天气改变形态与属性 · %d 形态 · 特性 %s[/color]" % [items.size(), str(forms.get("ability", ""))])
			for it in items:
				if not (it is Dictionary):
					continue
				var fd := it as Dictionary
				var ftypes: Array = fd.get("types", [])
				var ttags: Array[String] = []
				for t in ftypes:
					ttags.append(_type_tag(str(t)))
				lines.append("[color=#e8eef7]%s[/color]　%s　[color=#8a9bb3]%s[/color]" % [
					_bb_escape(str(fd.get("name", fd.get("key", "")))), " ".join(ttags),
					_bb_escape(str(FORM_WEATHER_CN.get(str(fd.get("weather", "")), str(fd.get("weather", "")))))])
		"fixed":
			lines.append("[color=#f2c14e]形态差异[/color]　[color=#64758c]绿宝石固定速度形态（对战种族值取自 sDeoxysBaseStats）[/color]")
			for it in items:
				if not (it is Dictionary):
					continue
				var fd2 := it as Dictionary
				var st: Dictionary = fd2.get("base_stats", {}) as Dictionary
				var ttags2: Array[String] = []
				for t in fd2.get("types", []):
					ttags2.append(_type_tag(str(t)))
				lines.append("[color=#e8eef7]%s[/color]　%s　[color=#64758c]合计 %d[/color]" % [
					_bb_escape(str(fd2.get("name", fd2.get("key", "")))), " ".join(ttags2), int(fd2.get("total", 0))])
				lines.append("[color=#9fb3cc]HP[/color] %d　[color=#9fb3cc]攻击[/color] %d　[color=#9fb3cc]防御[/color] %d　[color=#9fb3cc]特攻[/color] %d　[color=#9fb3cc]特防[/color] %d　[color=#9fb3cc]速度[/color] %d" % [
					int(st.get("hp", 0)), int(st.get("attack", 0)), int(st.get("defense", 0)),
					int(st.get("sp_attack", 0)), int(st.get("sp_defense", 0)), int(st.get("speed", 0))])
		"letters":
			lines.append("[color=#f2c14e]形态差异[/color]　[color=#64758c]%d 形态（字母与符号），由性格值决定[/color]" % int(forms.get("count", items.size())))
			var names: Array[String] = []
			for it in items:
				if it is Dictionary:
					names.append(str((it as Dictionary).get("name", "")))
			lines.append("[color=#c9d6e6]%s[/color]" % _bb_escape(" ".join(names)))
		"spots":
			var spot_count := int(forms.get("spot_count", 0))
			var per_spot := int(forms.get("positions_per_spot", 0))
			var combos := int(pow(float(per_spot), float(spot_count)))
			lines.append("[color=#f2c14e]形态差异[/color]　[color=#64758c]斑点图案由性格值决定[/color]")
			lines.append("%d 个斑点 · 每斑点 %d 位（%d 个位置）· 共 %s 种组合" % [
				spot_count, int(forms.get("bits_per_spot", 0)), per_spot, _fmt_commas(combos)])
		_:
			if not items.is_empty():
				lines.append("[color=#f2c14e]形态差异[/color]　[color=#64758c]%d 形态[/color]" % items.size())
	if not lines.is_empty() and lines[lines.size() - 1] != "":
		lines.append("")

func _fmt_commas(n: int) -> String:
	var s := str(n)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s.substr(i, 1) + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out

func _type_badge(t: String) -> String:
	var col := str(POKE_TYPE_COLOR.get(t, "#8a9bb3"))
	var cn := str(POKE_TYPE_CN.get(t, t))
	return "[color=%s]● %s[/color] [color=#9fb3cc]%s[/color]" % [col, _bb_escape(cn), _bb_escape(t)]

func _type_tag(t: String) -> String:
	var col := str(POKE_TYPE_COLOR.get(t, "#8a9bb3"))
	return "[color=%s]%s[/color]" % [col, _bb_escape(_type_cn(t))]

func _type_cn(t: String) -> String:
	return str(POKE_TYPE_CN.get(t, t))

func _clean_desc(text: String) -> String:
	var s := text.replace("\\p", " ")
	s = s.replace("-\\n", "-")
	s = s.replace("\\n", " ").replace("\\l", "")
	return s.strip_edges()

func _type_effectiveness(atk_type: String, def_type: String) -> float:
	var chart: Dictionary = _type_chart.get("chart", {}) if _type_chart.get("chart") is Dictionary else {}
	var row: Dictionary = chart.get(atk_type, {}) if chart.get(atk_type) is Dictionary else {}
	return float(row.get(def_type, 1.0))

func _type_eff_tags(type_names: Array) -> String:
	if type_names.is_empty():
		return "[color=#64758c]—[/color]"
	var parts: Array[String] = []
	for t in type_names:
		parts.append(_type_tag(str(t)))
	return " ".join(parts)

func _fmt_dex_num(v: float) -> String:
	return "%.1f" % v

func _fmt_pct(v: float) -> String:
	if absf(v - round(v)) < 0.05:
		return str(int(round(v)))
	return "%.1f" % v

func _populate_species_list() -> void:
	for c in _species_list.get_children():
		c.queue_free()
	_species_buttons.clear()
	for item in _species_entries:
		var rec: Dictionary = item["data"]
		var sid := int(item["id"])
		var sname := str(item["name"])
		var b := Button.new()
		b.text = "%03d  %s" % [sid, sname]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 27)
		b.add_theme_font_size_override("font_size", 12)
		var types: Array = rec.get("types", [])
		var type_names: Array[String] = []
		var cn_type_names: Array[String] = []
		for t in types:
			type_names.append(str(t))
			cn_type_names.append(_type_cn(str(t)))
		b.tooltip_text = "%s · %s\n特性：%s" % [
			sname, " / ".join(type_names), " / ".join(rec.get("abilities", []))]
		b.pressed.connect(_on_species_button_pressed.bind(item))
		_species_list.add_child(b)
		var hay := " ".join([
			str(item["key"]), sname, str(sid),
			" ".join(type_names), " ".join(types),
			" ".join(cn_type_names),
			" ".join(rec.get("abilities", [])),
		]).to_lower()
		_species_buttons.append({"button": b, "item": item, "hay": hay})
	_update_species_count_label(_species_buttons.size())

func _update_species_count_label(shown: int) -> void:
	if _species_count_label != null:
		_species_count_label.text = "显示 %d / %d" % [shown, _species_buttons.size()]

func _on_species_search_changed(text: String) -> void:
	var q := text.strip_edges().to_lower()
	var shown := 0
	for entry in _species_buttons:
		var b: Button = entry["button"]
		var vis := q == "" or str(entry["hay"]).contains(q)
		b.visible = vis
		if vis:
			shown += 1
	if _species_list != null and _species_list.get_parent() is ScrollContainer:
		(_species_list.get_parent() as ScrollContainer).scroll_vertical = 0
	_update_species_count_label(shown)

func _on_species_button_pressed(item: Dictionary) -> void:
	select_species(item["data"] as Dictionary)

func set_species_search_text(text: String) -> void:
	if _species_search == null:
		return
	_species_search.text = text
	_on_species_search_changed(text)

func _select_default_species() -> void:
	if _species_index.has("BULBASAUR"):
		select_species(_species_index["BULBASAUR"] as Dictionary)
	elif not _species_entries.is_empty():
		select_species((_species_entries[0] as Dictionary)["data"] as Dictionary)

func select_species_by_id(species_id: String) -> bool:
	var key := species_id
	if not _species_index.has(key):
		return false
	for entry in _species_buttons:
		var item: Dictionary = entry["item"]
		if str(item["key"]) == key:
			select_species(item["data"] as Dictionary)
			return true
	select_species(_species_index[key] as Dictionary)
	return true

func select_species(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	_update_species_detail(rec)
	var target: Button = null
	for entry in _species_buttons:
		var item2: Dictionary = entry["item"]
		if (item2["data"] as Dictionary) == rec:
			target = entry["button"] as Button
			break
	if _selected_species_btn != null:
		_selected_species_btn.remove_theme_stylebox_override("normal")
		_selected_species_btn.remove_theme_stylebox_override("hover")
		_selected_species_btn.remove_theme_color_override("font_color")
		_selected_species_btn = target
	if _selected_species_btn != null:
		_selected_species_btn.add_theme_stylebox_override("normal", _style(Color("#2a3140"), C_GOLD, 6, 1, 8, 4))
		_selected_species_btn.add_theme_stylebox_override("hover", _style(Color("#343c4d"), C_GOLD, 6, 1, 8, 4))
		_selected_species_btn.add_theme_color_override("font_color", C_GOLD)

func _evo_text(evo: Dictionary) -> String:
	var method := str(evo.get("method", ""))
	var param = evo.get("param", 0)
	var item_name := str(evo.get("item_name", ""))
	match method:
		"level":
			return "Lv.%s 进化" % str(param)
		"level_atk_gt_def":
			return "Lv.%s（攻击 > 防御）进化" % str(param)
		"level_atk_eq_def":
			return "Lv.%s（攻击 = 防御）进化" % str(param)
		"level_atk_lt_def":
			return "Lv.%s（攻击 < 防御）进化" % str(param)
		"level_silcoon":
			return "Lv.%s（性格值条件）进化" % str(param)
		"level_cascoon":
			return "Lv.%s（性格值条件）进化" % str(param)
		"level_ninjask":
			return "Lv.%s（特殊条件）进化" % str(param)
		"level_shedinja":
			return "Lv.%s（队伍有空位时）进化" % str(param)
		"item":
			return "使用 %s 进化" % item_name
		"trade":
			return "通信交换进化"
		"trade_item":
			return "携带 %s 通信交换进化" % item_name
		"friendship":
			return "亲密度足够时升级进化"
		"friendship_day":
			return "白天亲密度足够时升级进化"
		"friendship_night":
			return "夜晚亲密度足够时升级进化"
		"beauty":
			return "美丽度 ≥ %s 时升级进化" % str(param)
	return "%s（%s）进化" % [method, str(param)]

func _move_detail_line(mid: String, lv: int = -1) -> String:
	var mv: Dictionary = _moves_data.get(mid, {})
	var mname := str(mv.get("name", mid.replace("_", " ")))
	var mtype := str(mv.get("type", ""))
	var parts := "威力 %d · 命中 %d · PP %d" % [
		int(mv.get("power", 0)), int(mv.get("accuracy", 0)), int(mv.get("pp", 0))]
	if int(mv.get("priority", 0)) != 0:
		parts += " · 优先度 %+d" % int(mv.get("priority", 0))
	var lv_txt := ("[color=#f2c14e]Lv.%-2d[/color]　" % lv) if lv >= 0 else ""
	var line := "%s[color=#e8eef7]%s[/color]　%s　[color=#8a9bb3]%s[/color]" % [
		lv_txt, _bb_escape(mname), _type_tag(mtype), parts]
	var desc := _clean_desc(str(mv.get("description", "")))
	if lv >= 0 and desc != "":
		line += "\n[color=#64758c][font_size=11]　　%s[/font_size][/color]" % _bb_escape(desc)
	if lv >= 0:
		var mech: Array[String] = []
		var dclass := str(mv.get("damage_class", ""))
		if dclass != "":
			mech.append(str(DAMAGE_CLASS_CN.get(dclass, dclass)))
		var tname := str(mv.get("target_name", ""))
		if tname != "":
			mech.append("目标 %s" % tname)
		var chance := int(mv.get("secondary_effect_chance", 0))
		var edesc := str(mv.get("effect_desc", ""))
		if edesc != "":
			if chance > 0:
				mech.append("追加 %d%%：%s" % [chance, edesc])
			else:
				mech.append(edesc)
		var flags: Dictionary = mv.get("flags", {}) as Dictionary
		var fparts: Array[String] = []
		for fdef in MOVE_FLAG_CN:
			var fpair: Array = fdef as Array
			if bool(flags.get(str(fpair[0]), false)):
				fparts.append(str(fpair[1]))
		if not fparts.is_empty():
			mech.append(" / ".join(fparts))
		if not mech.is_empty():
			line += "\n[color=#7f92aa][font_size=11]　　%s[/font_size][/color]" % _bb_escape(" · ".join(mech))
	return line

func _load_cry_stream(file_name: String) -> AudioStreamWAV:
	if _cry_streams.has(file_name):
		return _cry_streams[file_name] as AudioStreamWAV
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
	for i in pcm.size():
		signed_pcm[i] = (int(pcm[i]) + 128) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = sample_rate
	stream.stereo = channels == 2
	stream.data = signed_pcm
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	_cry_streams[file_name] = stream
	return stream

func play_species_cry(species_key: String) -> bool:
	var rec: Dictionary = _species_index.get(species_key, {}) as Dictionary
	if rec.is_empty():
		return false
	var cry: Dictionary = rec.get("cry", {}) as Dictionary
	var file_name := str(cry.get("file", ""))
	if file_name == "":
		return false
	_ensure_cry_player()
	var stream := _load_cry_stream(file_name)
	if stream == null:
		return false
	_cry_player.stop()
	_cry_player.stream = stream
	_cry_player.play()
	_cry_species = species_key
	if _current_species_key != "":
		_refresh_species_detail()
	return true

func stop_species_cry() -> void:
	if _cry_player != null:
		_cry_player.stop()
	_cry_species = ""
	if _current_species_key != "":
		_refresh_species_detail()

func _refresh_species_detail() -> void:
	var rec: Dictionary = _species_index.get(_current_species_key, {}) as Dictionary
	if not rec.is_empty():
		_update_species_detail(rec)

func _update_species_detail(rec: Dictionary) -> void:
	var lines: Array[String] = []
	var sname := str(rec.get("name", "?"))
	var sid := int(rec.get("id", 0))
	_current_species_key = str(_species_keys_by_id.get(sid, ""))
	var dex_no := int(rec.get("national_dex", sid))
	var types: Array = rec.get("types", [])
	lines.append("[font_size=20][color=#f2c14e]%s[/color][/font_size]　[color=#7f92aa]编号 #%03d[/color]" % [_bb_escape(sname), dex_no])
	var badges: Array[String] = []
	for t in types:
		badges.append(_type_badge(str(t)))
	lines.append("　".join(badges))
	lines.append("")

	# 图鉴介绍
	var category := str(rec.get("category", ""))
	var dex_text := _clean_desc(str(rec.get("pokedex_text", "")))
	if category != "" or dex_text != "":
		lines.append("[color=#f2c14e]图鉴介绍[/color]　[color=#64758c]%s · %s m · %s kg[/color]" % [
			_bb_escape(category),
			_fmt_dex_num(float(rec.get("height_dm", 0)) / 10.0),
			_fmt_dex_num(float(rec.get("weight_hg", 0)) / 10.0)])
		if dex_text != "":
			lines.append("[color=#c9d6e6]%s[/color]" % _bb_escape(dex_text))
		lines.append("")

	# 形态差异
	_append_species_forms(lines, rec)

	# 基础能力值
	var stats: Dictionary = rec.get("base_stats", {})
	var stat_defs := [
		["hp", "HP"], ["attack", "攻击"], ["defense", "防御"],
		["sp_attack", "特攻"], ["sp_defense", "特防"], ["speed", "速度"],
	]
	lines.append("[color=#f2c14e]基础能力值[/color]　[color=#64758c]合计 %d[/color]" % int(rec.get("total", 0)))
	for sd in stat_defs:
		var val := int(stats.get(sd[0], 0))
		var n_blocks := int(round(clampf(float(val) / 180.0, 0.0, 1.0) * 18.0))
		var bar := "█".repeat(n_blocks) + "░".repeat(18 - n_blocks)
		var bar_col := "#7fd1a0" if val >= 100 else ("#f2c14e" if val >= 70 else "#9fb3cc")
		lines.append("[color=#9fb3cc]%s[/color]　[color=#ffffff]%3d[/color]　[color=%s]%s[/color]" % [
			str(sd[1]), val, bar_col, bar])
	lines.append("")

	# 概览
	lines.append("[color=#f2c14e]概览[/color]")
	var abilities: Array = rec.get("abilities", [])
	var ability_details: Array = rec.get("ability_details", [])
	if ability_details.is_empty():
		lines.append("特性　[color=#ffffff]%s[/color]" % (_bb_escape("、".join(abilities)) if not abilities.is_empty() else "—"))
	else:
		var ability_lines: Array[String] = []
		for ad in ability_details:
			if not (ad is Dictionary):
				continue
			var add := ad as Dictionary
			var aname := str(add.get("name", add.get("id", "")))
			var adesc := _clean_desc(str(add.get("description", "")))
			if adesc != "":
				ability_lines.append("[color=#ffffff]%s[/color] [color=#8a9bb3]%s[/color]" % [_bb_escape(aname), _bb_escape(adesc)])
			else:
				ability_lines.append("[color=#ffffff]%s[/color]" % _bb_escape(aname))
		lines.append("特性　" + "　/　".join(ability_lines) if not ability_lines.is_empty() else "特性　—")
	var gender: Dictionary = rec.get("gender", {})
	var gender_txt := "—"
	if bool(gender.get("genderless", false)):
		gender_txt = "无性别"
	elif gender.get("female_percent") != null:
		var fp := float(gender.get("female_percent", 50.0))
		if fp <= 0.0:
			gender_txt = "仅雄性"
		elif fp >= 100.0:
			gender_txt = "仅雌性"
		else:
			gender_txt = "♂ %s%% / ♀ %s%%" % [_fmt_pct(100.0 - fp), _fmt_pct(fp)]
	lines.append("性别比例　[color=#ffffff]%s[/color]" % gender_txt)
	lines.append("捕获率　[color=#ffffff]%d[/color]　基础经验　[color=#ffffff]%d[/color]" % [
		int(rec.get("catch_rate", 0)), int(rec.get("exp_yield", 0))])
	var growth := str(rec.get("growth_rate", ""))
	lines.append("成长速度　[color=#ffffff]%s[/color] [color=#64758c]（%s）[/color]" % [
		str(GROWTH_CN.get(growth, growth)), growth])
	var egg_groups: Array = rec.get("egg_groups", [])
	var eg_cn: Array[String] = []
	for g in egg_groups:
		var gs := str(g)
		eg_cn.append(str(EGG_GROUP_CN.get(gs, gs)))
	lines.append("蛋组　[color=#ffffff]%s[/color]" % ("、".join(eg_cn) if not eg_cn.is_empty() else "—"))
	var cycles := int(rec.get("egg_cycles", 0))
	lines.append("孵化周期　[color=#ffffff]%d[/color] [color=#64758c]（约 %d 步）[/color]　亲密度　[color=#ffffff]%d[/color]" % [
		cycles, cycles * 255, int(rec.get("friendship", 0))])
	var body_col := str(rec.get("body_color", ""))
	lines.append("体色　[color=#ffffff]%s[/color]" % str(BODY_COLOR_CN.get(body_col, body_col)))
	var common := str(rec.get("item_common_name", ""))
	var rare := str(rec.get("item_rare_name", ""))
	var item_txt := "无"
	if common != "" and rare != "":
		item_txt = ("%s（常见） / %s（稀有）" % [_bb_escape(common), _bb_escape(rare)]) if common != rare else _bb_escape(common)
	elif common != "":
		item_txt = _bb_escape(common)
	elif rare != "":
		item_txt = _bb_escape(rare) + "（稀有）"
	lines.append("携带道具　[color=#ffffff]%s[/color]" % item_txt)
	var cry: Dictionary = rec.get("cry", {}) as Dictionary
	if not cry.is_empty():
		var cry_file := str(cry.get("file", ""))
		var cry_name := cry_file.get_file()
		var playing := _cry_species == _current_species_key and _cry_player != null and _cry_player.playing
		var cry_link := "[url=stopcry:1][color=#f2c14e]■ 停止叫声[/color][/url]" if playing else "[url=cry:%s][color=#4dd7ff]▶ 播放叫声[/color][/url]" % _bb_escape(_current_species_key)
		lines.append("叫声　%s　[color=#64758c]Cry #%d · data/%s · %s[/color]" % [
			cry_link, int(cry.get("id", 0)), _bb_escape(cry_file), _fmt_bytes(int(cry.get("bytes", 0)))])
	lines.append("")

	# 属性相性
	lines.append("[color=#f2c14e]属性相性[/color]")
	var chart_types: Array = _type_chart.get("types", []) if _type_chart.get("types") is Array else []
	if _type_chart.is_empty() or chart_types.is_empty():
		lines.append("[color=#64758c]未加载属性相性表[/color]")
	else:
		for t in types:
			var atk_t := str(t)
			var super_list: Array = []
			var not_list: Array = []
			var no_list: Array = []
			for d in chart_types:
				var ds := str(d)
				var mult := _type_effectiveness(atk_t, ds)
				if mult >= 2.0:
					super_list.append(ds)
				elif mult > 0.0 and mult < 1.0:
					not_list.append(ds)
				elif mult <= 0.0:
					no_list.append(ds)
			var attack_line := "攻击（%s）　[color=#7fd1a0]2×[/color] %s　[color=#f2b86b]½×[/color] %s" % [
				_type_tag(atk_t), _type_eff_tags(super_list), _type_eff_tags(not_list)]
			if not no_list.is_empty():
				attack_line += "　[color=#ff7b72]0×[/color] %s" % _type_eff_tags(no_list)
			lines.append(attack_line)
		var weak_list: Array = []
		var resist_list: Array = []
		var immune_list: Array = []
		for a in chart_types:
			var atk := str(a)
			var total_mult := 1.0
			for t in types:
				total_mult *= _type_effectiveness(atk, str(t))
			if total_mult >= 2.0:
				weak_list.append(atk)
			elif total_mult > 0.0 and total_mult < 1.0:
				resist_list.append(atk)
			elif total_mult <= 0.0:
				immune_list.append(atk)
		var def_line := "防御　[color=#ff7b72]弱点 2×[/color] %s　[color=#7fd1a0]抵抗 ½×[/color] %s" % [
			_type_eff_tags(weak_list), _type_eff_tags(resist_list)]
		if not immune_list.is_empty():
			def_line += "　[color=#f2c14e]免疫 0×[/color] %s" % _type_eff_tags(immune_list)
		lines.append(def_line)
	lines.append("")

	# 进化
	lines.append("[color=#f2c14e]进化[/color]")
	var evos: Array = rec.get("evolutions", [])
	if evos.is_empty():
		lines.append("[color=#64758c]不会进化。[/color]")
	else:
		for ev in evos:
			if not (ev is Dictionary):
				continue
			var evd := ev as Dictionary
			var target := str(evd.get("target", ""))
			var tname := _species_name(target)
			lines.append("%s → [url=species:%s][color=#7fd1a0]%s[/color][/url]" % [
				_evo_text(evd), _bb_escape(target), _bb_escape(tname)])
	lines.append("")

	# 野生分布
	var locs: Array = rec.get("wild_locations", [])
	lines.append("[color=#f2c14e]野生分布[/color]　[color=#64758c]%d 处[/color]" % locs.size())
	if locs.is_empty():
		lines.append("[color=#64758c]无野生遭遇记录[/color]")
	else:
		var shown_locs := mini(locs.size(), 12)
		for li in shown_locs:
			if not (locs[li] is Dictionary):
				continue
			var loc := locs[li] as Dictionary
			var map_name := str(loc.get("map", ""))
			var method := str(loc.get("method", ""))
			var lv_min := int(loc.get("min_level", 1))
			var lv_max := int(loc.get("max_level", lv_min))
			var lv_txt := "Lv.%d" % lv_min if lv_min == lv_max else "Lv.%d–%d" % [lv_min, lv_max]
			lines.append("[url=map:%s][color=#9fd4ff]%s[/color][/url]　[color=#8a9bb3]%s[/color]　[color=#c9d6e6]%s[/color]　[color=#f2c14e]%d%%[/color]" % [
				_bb_escape(map_name), _bb_escape(map_name),
				_bb_escape(str(WILD_METHOD_CN.get(method, method))), lv_txt, int(loc.get("chance", 0))])
		if locs.size() > shown_locs:
			lines.append("[color=#64758c]…另 %d 处未显示[/color]" % (locs.size() - shown_locs))
	lines.append("")

	# 招式表
	var lv_moves: Array = rec.get("level_up", [])
	lines.append("[color=#f2c14e]升级招式[/color]　[color=#64758c]%d 招[/color]" % lv_moves.size())
	for lm in lv_moves:
		if lm is Dictionary:
			var lmd := lm as Dictionary
			lines.append(_move_detail_line(str(lmd.get("move", "")), int(lmd.get("level", 1))))
	if lv_moves.is_empty():
		lines.append("[color=#64758c]—[/color]")
	lines.append("")

	var tmhm: Array = rec.get("tmhm", [])
	lines.append("[color=#f2c14e]招式学习器 / 秘传机[/color]　[color=#64758c]%d 招[/color]" % tmhm.size())
	if tmhm.is_empty():
		lines.append("[color=#64758c]—[/color]")
	else:
		var tm_names: Array[String] = []
		for mid in tmhm:
			var mv: Dictionary = _moves_data.get(str(mid), {})
			tm_names.append(_bb_escape(str(mv.get("name", str(mid).replace("_", " ")))))
		lines.append("[color=#c9d6e6]%s[/color]" % " · ".join(tm_names))
	lines.append("")

	var egg_moves: Array = rec.get("egg_moves", [])
	lines.append("[color=#f2c14e]蛋招式[/color]　[color=#64758c]%d 招[/color]" % egg_moves.size())
	if egg_moves.is_empty():
		lines.append("[color=#64758c]—[/color]")
	else:
		var egg_names: Array[String] = []
		for mid in egg_moves:
			var mv2: Dictionary = _moves_data.get(str(mid), {})
			egg_names.append(_bb_escape(str(mv2.get("name", str(mid).replace("_", " ")))))
		lines.append("[color=#c9d6e6]%s[/color]" % " · ".join(egg_names))
	lines.append("")
	lines.append("[url=calc:%s][color=#4dd7ff]▸ 在培育计算器中打开（个体值 / 能力值 / 孵蛋模拟）[/color][/url]" % _bb_escape(_current_species_key))
	lines.append("[url=battle:%s][color=#4dd7ff]▸ 在战斗计算器中作为攻方（伤害 / 命中 / 捕捉 / 经验）[/color][/url]" % _bb_escape(_current_species_key))
	lines.append("")
	lines.append("[color=#64758c][font_size=11]图鉴介绍、属性相性、特性说明、形态差异、叫声、野生分布与招式（类别 / 目标 / 追加效果 / 标志）来自 pokeemerald 数据；点击叫声可播放 GBA 原始叫声，点击进化目标可跳转宝可梦，点击分布地图可跳转地图浏览，点击上方视图按钮切换。[/font_size][/color]")

	if _species_info_label != null:
		_species_info_label.text = "\n".join(lines)
	if _species_detail_title != null:
		_species_detail_title.text = "宝可梦详情 · %s" % sname

# ---------------------------------------------------------------------------
# 地图列表
# ---------------------------------------------------------------------------

func _populate_map_list() -> void:
	for c in _map_list.get_children():
		c.queue_free()
	_map_buttons.clear()
	for e in _maps_index:
		if not (e is Dictionary):
			continue
		var entry := e as Dictionary
		var b := Button.new()
		b.text = str(entry.get("name", "?"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 27)
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "%s\n%s · %d×%d\n图块 %s + %s" % [
			str(entry.get("id", "")), str(entry.get("map_type", "")),
			int(entry.get("width", 0)), int(entry.get("height", 0)),
			str(entry.get("primary", "")), str(entry.get("secondary", ""))]
		b.pressed.connect(_on_map_button_pressed.bind(entry))
		_map_list.add_child(b)
		var hay := " ".join([
			str(entry.get("name", "")), str(entry.get("id", "")),
			str(entry.get("atlas", "")), str(entry.get("primary", "")),
			str(entry.get("secondary", "")), str(entry.get("map_type", "")),
			str(entry.get("weather", "")),
		]).to_lower()
		_map_buttons.append({"button": b, "entry": entry, "hay": hay})
	_update_count_label(_map_buttons.size())

func _update_count_label(shown: int) -> void:
	_count_label.text = "显示 %d / %d" % [shown, _map_buttons.size()]

func _on_search_changed(text: String) -> void:
	var q := text.strip_edges().to_lower()
	var shown := 0
	for item in _map_buttons:
		var b: Button = item["button"]
		var vis := q == "" or str(item["hay"]).contains(q)
		b.visible = vis
		if vis:
			shown += 1
	var sc := _map_list.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).scroll_vertical = 0
		call_deferred("_reset_scroll")
	_update_count_label(shown)

func _on_map_button_pressed(entry: Dictionary) -> void:
	select_map(entry)

func _select_default() -> void:
	var target: Dictionary = {}
	for item in _map_buttons:
		var e: Dictionary = item["entry"]
		if str(e.get("name", "")) == "PetalburgCity":
			target = e
			break
	if target.is_empty() and not _map_buttons.is_empty():
		target = (_map_buttons[0] as Dictionary)["entry"] as Dictionary
	if not target.is_empty():
		select_map(target)

func select_map(entry: Dictionary) -> void:
	var path := "res://data/" + str(entry.get("file", ""))
	var data: Dictionary = _map_data_cache.get(path, {})
	if data.is_empty():
		data = _read_json(path)
		if not data.is_empty():
			_map_data_cache[path] = data
	if data.is_empty():
		return
	_current_entry = entry
	_current_data = data
	var atlas_key := str(data.get("atlas", ""))
	var tex: Texture2D = _atlas_texture(atlas_key)
	_canvas.load_map(data, tex)
	_zoom_label.text = "缩放 %d%%" % int(round(_canvas.zoom * 100.0))
	_update_info(entry, data)
	_show_map_info()
	_update_selected_button(entry)
	call_deferred("_ensure_selected_visible")

func select_map_by_name(map_name: String) -> bool:
	for item in _map_buttons:
		var e: Dictionary = item["entry"]
		if str(e.get("name", "")) == map_name or str(e.get("id", "")) == map_name:
			select_map(e)
			return true
	return false

func set_search_text(text: String) -> void:
	_search_box.text = text
	_on_search_changed(text)

func _update_selected_button(entry: Dictionary) -> void:
	var target: Button = null
	for item in _map_buttons:
		if item["entry"] == entry:
			target = item["button"]
			break
	if _selected_btn != null:
		_selected_btn.remove_theme_stylebox_override("normal")
		_selected_btn.remove_theme_stylebox_override("hover")
		_selected_btn.remove_theme_color_override("font_color")
	_selected_btn = target
	if _selected_btn != null:
		var sel_n := _style(Color("#2a3140"), C_GOLD, 6, 1, 8, 4)
		var sel_h := _style(Color("#343c4d"), C_GOLD, 6, 1, 8, 4)
		_selected_btn.add_theme_stylebox_override("normal", sel_n)
		_selected_btn.add_theme_stylebox_override("hover", sel_h)
		_selected_btn.add_theme_color_override("font_color", C_GOLD)

func _ensure_selected_visible() -> void:
	if _selected_btn == null or _map_list == null:
		return
	# 搜索过滤时不自动滚动，避免与过滤后的列表滚动位置冲突
	if _search_box != null and _search_box.text.strip_edges() != "":
		return
	var sc := _map_list.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).ensure_control_visible(_selected_btn)

func _reset_scroll() -> void:
	var sc := _map_list.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).scroll_vertical = 0

func _atlas_texture(key: String) -> Texture2D:
	if _atlas_cache.has(key):
		return _atlas_cache[key] as Texture2D
	var pairs: Dictionary = _atlases.get("pairs", {})
	var meta: Dictionary = pairs.get(key, {})
	var tex: Texture2D = null
	if not meta.is_empty():
		var p := "res://data/" + str(meta.get("image", ""))
		if ResourceLoader.exists(p):
			tex = load(p) as Texture2D
	_atlas_cache[key] = tex
	return tex

func _on_zoom_changed(v: float) -> void:
	if _zoom_label != null:
		_zoom_label.text = "缩放 %d%%" % int(round(v * 100.0))

func _on_hover_changed(text: String) -> void:
	if _hover_label != null:
		_hover_label.text = text if text != "" else "将鼠标移到地图上查看格子与元瓦片信息 · 左键拖拽平移 · 滚轮缩放"

# ---------------------------------------------------------------------------
# 事件脚本查看器
# ---------------------------------------------------------------------------

func _ensure_scripts_loaded() -> void:
	if _scripts_loaded:
		return
	_scripts_loaded = true
	var sd := _read_json("res://data/scripts/scripts.json")
	_scripts_data = sd.get("scripts", {}) if sd.get("scripts") is Dictionary else {}
	var md := _read_json("res://data/scripts/movements.json")
	_movements_data = md.get("movements", {}) if md.get("movements") is Dictionary else {}
	var td := _read_json("res://data/scripts/texts.json")
	_texts_data = td.get("texts", {}) if td.get("texts") is Dictionary else {}

func _get_vm() -> Variant:
	if _vm == null:
		_vm = ScriptVM.new()
	return _vm

func _text_link(label: String) -> String:
	return "[url=text:%s][color=#9fd4ff]%s[/color][/url]" % [label, _bb_escape(label)]

func _bb_escape(s: String) -> String:
	return s.replace("[", "[lb]")

# ---------------------------------------------------------------------------
# 文本表浏览器
# ---------------------------------------------------------------------------

func _ensure_texts_loaded() -> void:
	_ensure_scripts_loaded()
	if _texts_loaded:
		return
	_texts_loaded = true
	_texts_entries.clear()
	for label in _texts_data.keys():
		var rec: Dictionary = _texts_data[label] as Dictionary
		_texts_entries.append({
			"label": str(label),
			"text": str(rec.get("text", "")),
			"file": str(rec.get("file", "")),
			"line": int(rec.get("line", 0)),
			"gba": str(rec.get("gba", "")),
			"braille": bool(rec.get("braille", false)),
		})

func _populate_texts_list() -> void:
	if _texts_loaded:
		return
	_ensure_texts_loaded()
	_refresh_texts_list()
	if not _texts_filtered.is_empty():
		_select_text_index(0)

func _refresh_texts_list() -> void:
	_ensure_texts_loaded()
	_texts_list.clear()
	_texts_filtered.clear()
	var q := _texts_query.strip_edges().to_lower()
	for item in _texts_entries:
		var rec: Dictionary = item as Dictionary
		if q != "":
			var hit := str(rec.get("label", "")).to_lower().contains(q) \
				or str(rec.get("text", "")).to_lower().contains(q) \
				or str(rec.get("file", "")).to_lower().contains(q)
			if not hit:
				continue
		_texts_filtered.append(rec)
		_texts_list.add_item(str(rec.get("label", "")))
	_texts_count_label.text = "显示 %d / %d" % [_texts_filtered.size(), _texts_entries.size()]

func _on_texts_search_changed(text: String) -> void:
	_texts_query = text
	_refresh_texts_list()
	_reselect_text_after_filter()

func set_texts_search_text(text: String) -> void:
	if _texts_search != null:
		_texts_search.set_block_signals(true)
		_texts_search.text = text
		_texts_search.set_block_signals(false)
	_texts_query = text
	_refresh_texts_list()
	_reselect_text_after_filter()

func _reselect_text_after_filter() -> void:
	if _texts_filtered.is_empty():
		_selected_text_label = ""
		_current_text = {}
		if _text_detail_title != null:
			_text_detail_title.text = "文本详情"
		if _text_info_label != null:
			_text_info_label.text = "[color=#8a9bb3]没有匹配「%s」的文本。[/color]" % _bb_escape(_texts_query)
		return
	var idx := 0
	for i in _texts_filtered.size():
		if str((_texts_filtered[i] as Dictionary).get("label", "")) == _selected_text_label:
			idx = i
			break
	_select_text_index(idx)

func _select_text_index(idx: int) -> void:
	if idx < 0 or idx >= _texts_filtered.size():
		return
	if _texts_list != null:
		_texts_list.select(idx)
	var item: Dictionary = _texts_filtered[idx] as Dictionary
	_selected_text_label = str(item.get("label", ""))
	_current_text = item
	_update_text_detail(item)

func _on_text_item_selected(index: int) -> void:
	if index < 0 or index >= _texts_filtered.size():
		return
	var item: Dictionary = _texts_filtered[index] as Dictionary
	_selected_text_label = str(item.get("label", ""))
	_current_text = item
	_update_text_detail(item)

# ---------------------------------------------------------------------------
# 道具图鉴（全部 310 项）
# ---------------------------------------------------------------------------
func _build_items_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)

	var lp := _panel(C_PANEL, C_BORDER, 10)
	lp.custom_minimum_size = Vector2(282, 0)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 10)
	lm.add_theme_constant_override("margin_right", 8)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	lp.add_child(lm)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lm.add_child(lvb)
	var head := HBoxContainer.new()
	head.add_child(_label("道具图鉴", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_items_count_label = _label("", 11, C_DIM)
	head.add_child(_items_count_label)
	lvb.add_child(head)
	_items_search = LineEdit.new()
	_items_search.placeholder_text = "搜索道具名称 / 英文 / 说明…"
	_items_search.clear_button_enabled = true
	_items_search.text_changed.connect(_on_items_search_changed)
	lvb.add_child(_items_search)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	frow.add_child(_label("分类", 11, C_DIM))
	_items_cat_filter = OptionButton.new()
	_items_cat_filter.focus_mode = Control.FOCUS_NONE
	_items_cat_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_cat_filter.add_theme_font_size_override("font_size", 12)
	_items_filter_keys = BattleItems.all_categories()
	_items_cat_filter.add_item("全部分类")
	for ck in _items_filter_keys:
		_items_cat_filter.add_item(BattleItems.category_cn(str(ck)))
	_items_cat_filter.item_selected.connect(_on_items_cat_selected)
	frow.add_child(_items_cat_filter)
	lvb.add_child(frow)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(sc)
	_items_list = ItemList.new()
	_items_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items_list.focus_mode = Control.FOCUS_NONE
	_items_list.add_theme_font_size_override("font_size", 12)
	_items_list.add_theme_color_override("font_color", C_TEXT)
	_items_list.add_theme_color_override("font_selected_color", C_GOLD)
	_items_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_items_list.add_theme_stylebox_override("selected", _style(Color("#1e2939"), C_GOLD, 4, 1, 6, 3))
	_items_list.add_theme_stylebox_override("selected_focus", _style(Color("#1e2939"), C_GOLD, 4, 1, 6, 3))
	_items_list.item_selected.connect(_on_items_list_selected)
	sc.add_child(_items_list)
	body.add_child(lp)

	var rp := _panel(C_PANEL, C_BORDER, 10)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 10)
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_theme_constant_override("margin_bottom", 10)
	rp.add_child(rm)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	rm.add_child(rvb)
	var rhead := HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	_items_detail_title = _label("道具详情", 15, C_GOLD)
	rhead.add_child(_items_detail_title)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)
	rhead.add_child(_label("数据源 data/items.json · pokeemerald 310 项", 11, C_DIM))
	rvb.add_child(rhead)
	var dsc := ScrollContainer.new()
	dsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(dsc)
	_items_detail_label = RichTextLabel.new()
	_items_detail_label.bbcode_enabled = true
	_items_detail_label.fit_content = true
	_items_detail_label.scroll_active = false
	_items_detail_label.selection_enabled = true
	_items_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_detail_label.add_theme_font_size_override("normal_font_size", 13)
	_items_detail_label.add_theme_font_size_override("bold_font_size", 14)
	_items_detail_label.add_theme_color_override("default_color", C_TEXT)
	_items_detail_label.text = "[color=#8a9bb3]请选择左侧道具。[/color]"
	_items_detail_label.meta_clicked.connect(_on_meta_clicked)
	dsc.add_child(_items_detail_label)
	body.add_child(rp)
	return body

func _item_matches_query(key: String, info: Dictionary, q: String) -> bool:
	if q == "":
		return true
	var hay := "%s %s %s %s %s" % [
		str(info.get("cn", "")), str(info.get("name", "")), key,
		str(info.get("desc", "")), str(info.get("desc_en", ""))]
	return hay.to_lower().contains(q)

func _populate_items_list() -> void:
	if _items_list == null:
		return
	_items_list.clear()
	var q := _items_search.text.strip_edges().to_lower() if _items_search != null else ""
	var shown := 0
	var sel_idx := -1
	for key_v in BattleItems.UI_ITEMS:
		var key := str(key_v)
		if _items_filter_cat != "" and BattleItems.item_category(key) != _items_filter_cat:
			continue
		var info: Dictionary = BattleItems.item_info(key)
		if not _item_matches_query(key, info, q):
			continue
		_items_list.add_item("%s · %s" % [str(info.get("cn", key)), key])
		_items_list.set_item_metadata(shown, key)
		if key == _items_selected:
			sel_idx = shown
		shown += 1
	if _items_count_label != null:
		_items_count_label.text = "%d / %d" % [shown, BattleItems.UI_ITEMS.size()]
	if shown == 0:
		_items_detail_title.text = "道具详情"
		_items_detail_label.text = "[color=#8a9bb3]没有匹配的道具。[/color]"
		return
	if sel_idx >= 0:
		_items_list.select(sel_idx)
		_items_list.ensure_current_is_visible()
		_show_item_detail(_items_selected)
	else:
		var first_key := str(_items_list.get_item_metadata(0))
		_items_list.select(0)
		_items_selected = first_key
		_show_item_detail(first_key)

func _on_items_search_changed(_text: String) -> void:
	_populate_items_list()

func _on_items_cat_selected(index: int) -> void:
	if index <= 0 or index > _items_filter_keys.size():
		_items_filter_cat = ""
	else:
		_items_filter_cat = _items_filter_keys[index - 1]
	_populate_items_list()

func _on_items_list_selected(index: int) -> void:
	if index < 0 or index >= _items_list.item_count:
		return
	var key := str(_items_list.get_item_metadata(index))
	_items_selected = key
	_show_item_detail(key)

func select_item_by_key(key_in: String) -> bool:
	var up := key_in.strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	if not BattleItems.has_item_key(up):
		return false
	var key := up
	if _items_search != null and _items_search.text != "":
		_items_search.set_block_signals(true)
		_items_search.text = ""
		_items_search.set_block_signals(false)
	_items_filter_cat = ""
	if _items_cat_filter != null:
		_items_cat_filter.select(0)
	_items_selected = key
	_populate_items_list()
	return _items_selected == key

func _show_item_detail(key: String) -> void:
	if _items_detail_label == null:
		return
	var info: Dictionary = BattleItems.item_info(key)
	var cn := str(info.get("cn", key))
	var en := str(info.get("name", key))
	_items_detail_title.text = "%s（%s）" % [cn, key]
	var lines: Array[String] = []
	lines.append("[font_size=20][color=#f2c14e]%s[/color][/font_size]   [color=#8a9bb3]%s · %s[/color]" % [cn, en, key])
	lines.append("[color=#8a9bb3]编号 #%d · 分类：%s · 口袋：%s · 价格：%d 元[/color]" % [
		int(info.get("id", 0)), BattleItems.item_category_cn(key),
		BattleItems.pocket_cn(BattleItems.pocket_of(key)), BattleItems.item_price(key)])
	lines.append("")
	lines.append("[color=#9fd4ff]说明[/color]")
	lines.append(_bb_escape(str(info.get("desc", "（无说明）"))))
	var desc_en := str(info.get("desc_en", ""))
	if desc_en != "":
		lines.append("[color=#8a9bb3][i]%s[/i][/color]" % _bb_escape(desc_en))
	lines.append("")
	lines.append("[color=#9fd4ff]携带效果[/color]")
	var he := BattleItems.hold_effect(key)
	if he == "" or he == "NONE":
		lines.append("无携带效果")
	else:
		lines.append("%s [color=#8a9bb3]（%s）[/color]" % [_bb_escape(BattleItems.hold_effect_cn(he)), he])
		if BattleItems.is_berry(key):
			lines.append("[color=#8a9bb3]携带树果：满足条件时自动发动并消耗（HP / 异常状态 / 能力激发 / 聚气）[/color]")
	lines.append("")
	lines.append("[color=#9fd4ff]使用方式[/color]")
	lines.append("战斗中使用：%s" % _bb_escape(BattleItems.battle_kind_cn(BattleItems.battle_kind(key))))
	lines.append("场地 / 地图使用：%s" % _bb_escape(BattleItems.field_kind_cn(BattleItems.field_kind(key))))
	var mv_key := BattleItems.tm_move(key)
	if mv_key != "":
		var mv_v = _moves_data.get(mv_key, null)
		var mv_name := mv_key
		var mv_type := ""
		var mv_power := 0
		if mv_v is Dictionary:
			var mv: Dictionary = mv_v as Dictionary
			mv_name = str(mv.get("name", mv_key))
			mv_type = str(mv.get("type", ""))
			mv_power = int(mv.get("power", 0))
		lines.append("教授招式：%s（%s）%s · 威力 %d" % [mv_key, mv_name, mv_type, mv_power])
	var eff := BattleItems.item_effect(key)
	if not eff.is_empty():
		var eff_parts: Array[String] = []
		for ek_v in eff.keys():
			eff_parts.append("%s=%s" % [str(ek_v), str(eff.get(ek_v))])
		lines.append("[color=#8a9bb3]效果数据：%s[/color]" % _bb_escape("，".join(eff_parts)))
	_items_detail_label.text = "\n".join(lines)

func select_text_by_label(label: String) -> bool:
	_ensure_texts_loaded()
	if not _texts_data.has(label):
		return false
	if _texts_query != "":
		if _texts_search != null:
			_texts_search.set_block_signals(true)
			_texts_search.text = ""
			_texts_search.set_block_signals(false)
		_texts_query = ""
		_refresh_texts_list()
	for i in _texts_filtered.size():
		if str((_texts_filtered[i] as Dictionary).get("label", "")) == label:
			_select_text_index(i)
			return true
	return false

func _open_text(label: String) -> void:
	_ensure_texts_loaded()
	if not _texts_data.has(label):
		return
	set_view("texts")
	select_text_by_label(label)

func _text_gba_hex_lines(bytes: PackedByteArray) -> Array[String]:
	var lines: Array[String] = []
	var total := bytes.size()
	var rows := int(ceil(float(total) / 8.0))
	for r in rows:
		var row := "[color=#64758c]%04X[/color]  " % (r * 8)
		for k in 8:
			var idx := r * 8 + k
			if idx < total:
				var bv := int(bytes[idx])
				var col := "#e8eef7"
				if bv == 0xFF:
					col = "#f2c14e"
				elif bv == 0xFC or bv == 0xFD or bv == 0xF9 or bv == 0xFA or bv == 0xFB or bv == 0xFE:
					col = "#4dd7ff"
				row += "[color=%s]%02X[/color]" % [col, bv]
			else:
				row += "  "
			if k < 7:
				row += " "
		lines.append(row)
	return lines

func _text_gba_detail_bb(item: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var gba := str(item.get("gba", ""))
	var bytes := ScriptVM._hex_bytes(gba)
	var total := bytes.size()
	var vm = _get_vm()
	var tokens: Array = vm.tokenize_gba_text(bytes)
	var decoded := ""
	var counts := {"char": 0, "escape": 0, "placeholder": 0, "control": 0, "symbol": 0, "multi": 0, "eos": 0, "unknown": 0}
	for tok in tokens:
		var td: Dictionary = tok as Dictionary
		decoded += str(td.get("text", ""))
		var kind := str(td.get("kind", ""))
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
		else:
			counts["unknown"] = int(counts["unknown"]) + 1
	out.append("[color=#f2c14e]GBA 字节　8 字节/行 · 偏移 / 十六进制[/color]")
	out.append_array(_text_gba_hex_lines(bytes))
	out.append("")
	out.append("[color=#f2c14e]字节明细　偏移 / 字节 / 含义[/color]")
	var shown := mini(tokens.size(), 240)
	for i in shown:
		var td2: Dictionary = tokens[i] as Dictionary
		out.append("[color=#64758c]%04X[/color]  [color=#4dd7ff]%s[/color]  [color=#c9d6e6]%s[/color]" % [
			int(td2.get("offset", 0)), str(td2.get("hex", "")), _bb_escape(_gba_token_desc(td2))])
	if tokens.size() > shown:
		out.append("[color=#64758c]…另 %d 个 token 未列出[/color]" % (tokens.size() - shown))
	var eos := total > 0 and int(bytes[total - 1]) == 0xFF
	var round_ok: bool = vm.encode_gba_text(decoded, true) == bytes
	var parts: Array[String] = []
	for k in ["char", "escape", "placeholder", "control", "symbol", "multi", "eos"]:
		if int(counts[k]) > 0:
			parts.append("%s %d" % [_gba_kind_cn(k), int(counts[k])])
	if int(counts["unknown"]) > 0:
		parts.append("未知 %d" % int(counts["unknown"]))
	out.append("")
	out.append("[color=#8a9bb3]共 %d 字节 · %s · 重编码%s · %d token（%s）[/color]" % [
		total, "含结束符 FF" if eos else "未以 FF 结束", "一致" if round_ok else "不一致",
		tokens.size(), " · ".join(parts)])
	return out

func _gba_kind_cn(kind: String) -> String:
	match kind:
		"char": return "字符"
		"escape": return "转义"
		"placeholder": return "占位符"
		"control": return "控制码"
		"symbol": return "符号"
		"multi": return "多字节"
		"eos": return "结束符"
	return kind

func _update_text_detail(item: Dictionary) -> void:
	if _text_info_label == null:
		return
	if item.is_empty():
		_text_detail_title.text = "文本详情"
		_text_info_label.text = "[color=#8a9bb3]请选择左侧文本。[/color]"
		return
	var label := str(item.get("label", ""))
	var raw := str(item.get("text", ""))
	var file := str(item.get("file", ""))
	var line := int(item.get("line", 0))
	_text_detail_title.text = "文本详情"
	var lines: Array[String] = []
	lines.append("[font_size=18][color=#f2c14e]%s[/color][/font_size]" % _bb_escape(label))
	var meta := "文本 · %s:%d · %d 字符 · GBA %d 字节" % [file, line, raw.length(), int(str(item.get("gba", "")).length() / 2)]
	if bool(item.get("braille", false)):
		meta += " · 盲文"
	lines.append("[color=#7f92aa][font_size=11]%s[/font_size][/color]" % _bb_escape(meta))
	lines.append("")
	lines.append("[color=#f2c14e]原文（源码）[/color]")
	lines.append("[color=#c9d6e6]%s[/color]" % _bb_escape(raw))
	lines.append("")
	lines.append("[color=#f2c14e]预览（解码换行）[/color]")
	lines.append("[color=#e8eef7]%s[/color]" % _display_text(raw))
	lines.append("")
	lines.append_array(_text_gba_detail_bb(item))
	_text_info_label.text = "\n".join(lines)

# ---------------------------------------------------------------------------
# 全局搜索
# ---------------------------------------------------------------------------

func _ensure_search_index() -> void:
	if _search_index_ready:
		return
	_search_index_ready = true
	_ensure_scripts_loaded()
	_script_search_index.clear()
	for label in _scripts_data.keys():
		var rec: Dictionary = _scripts_data[label] as Dictionary
		var parts: Array[String] = [str(label)]
		var cmds: Array = rec.get("cmds", [])
		for c in cmds:
			if c is Array:
				for a in (c as Array):
					parts.append(str(a))
		_script_search_index.append({"label": str(label), "blob": " ".join(parts).to_lower()})
	_text_search_index.clear()
	for label in _texts_data.keys():
		var rec2: Dictionary = _texts_data[label] as Dictionary
		_text_search_index.append({
			"label": str(label),
			"blob": (str(label) + " " + str(rec2.get("text", ""))).to_lower(),
		})
	_trainer_search_index.clear()
	for e in _trainer_entries:
		var tr: Dictionary = e as Dictionary
		var tr_id := str(tr.get("id", ""))
		if tr_id == "NONE":
			continue
		var tparts: Array[String] = [
			tr_id, str(tr.get("name", "")), str(tr.get("class", "")), str(tr.get("class_name", "")),
		]
		var party: Array = tr.get("party", []) if tr.get("party", []) is Array else []
		for mon in party:
			if mon is Dictionary:
				var md2: Dictionary = mon as Dictionary
				tparts.append(str(md2.get("species", "")))
				tparts.append(str(md2.get("species_name", "")))
		_trainer_search_index.append({
			"id": tr_id,
			"name": str(tr.get("name", "")),
			"class_name": str(tr.get("class_name", "")),
			"blob": " ".join(tparts).to_lower(),
		})

func _on_global_search_changed(text: String) -> void:
	if text.strip_edges() == "":
		_global_results = {}
		_close_global_panel()
		return
	if _global_timer != null:
		_global_timer.start()

func set_global_search_text(text: String) -> Dictionary:
	if _global_search != null:
		_global_search.set_block_signals(true)
		_global_search.text = text
		_global_search.set_block_signals(false)
	if _global_timer != null:
		_global_timer.stop()
	return _run_global_search(text)

func _close_global_panel() -> void:
	if _global_panel != null:
		_global_panel.visible = false

func _run_global_search(query: String) -> Dictionary:
	var q := query.strip_edges()
	if q == "":
		_global_results = {}
		_close_global_panel()
		return {}
	var ql := q.to_lower()
	_ensure_search_index()
	var limit := 8
	var res := {
		"maps": [], "trainers": [], "species": [], "scripts": [], "texts": [],
		"totals": {"maps": 0, "trainers": 0, "species": 0, "scripts": 0, "texts": 0},
	}
	var totals: Dictionary = res["totals"]
	for e in _maps_index:
		var ed: Dictionary = e as Dictionary
		var mname := str(ed.get("name", ""))
		var mid := str(ed.get("id", ""))
		if mname.to_lower().contains(ql) or mid.to_lower().contains(ql):
			totals["maps"] = int(totals["maps"]) + 1
			if (res["maps"] as Array).size() < limit:
				(res["maps"] as Array).append({"name": mname, "id": mid, "map_type": str(ed.get("map_type", ""))})
	for e in _trainer_search_index:
		var td2: Dictionary = e as Dictionary
		if str(td2.get("blob", "")).contains(ql):
			totals["trainers"] = int(totals["trainers"]) + 1
			if (res["trainers"] as Array).size() < limit:
				(res["trainers"] as Array).append({
					"id": str(td2.get("id", "")), "name": str(td2.get("name", "")),
					"class_name": str(td2.get("class_name", "")),
				})
	for e in _species_entries:
		var sd: Dictionary = e as Dictionary
		var pname := str(sd.get("name", ""))
		var pkey := str(sd.get("key", ""))
		var dexnum := int(sd.get("id", 0))
		if pname.to_lower().contains(ql) or pkey.to_lower().contains(ql) \
				or ("#%03d" % dexnum).contains(ql) or str(dexnum) == ql:
			totals["species"] = int(totals["species"]) + 1
			if (res["species"] as Array).size() < limit:
				(res["species"] as Array).append({"key": pkey, "name": pname, "id": dexnum})
	for e in _script_search_index:
		if str((e as Dictionary).get("blob", "")).contains(ql):
			totals["scripts"] = int(totals["scripts"]) + 1
			if (res["scripts"] as Array).size() < limit:
				(res["scripts"] as Array).append({"label": str((e as Dictionary).get("label", ""))})
	for e in _text_search_index:
		if str((e as Dictionary).get("blob", "")).contains(ql):
			totals["texts"] = int(totals["texts"]) + 1
			if (res["texts"] as Array).size() < limit:
				(res["texts"] as Array).append({"label": str((e as Dictionary).get("label", ""))})
	_global_results = res
	_render_global_results(q)
	if _global_panel != null:
		_global_panel.visible = true
	return res

func _render_global_results(q: String) -> void:
	var res := _global_results
	if res.is_empty():
		_global_results_label.text = ""
		return
	var totals: Dictionary = res.get("totals", {})
	var total_all := 0
	for k in totals.keys():
		total_all += int(totals[k])
	var lines: Array[String] = []
	lines.append("[font_size=16][color=#f2c14e]搜索结果　%s[/color][/font_size] [color=#7f92aa]· 共 %d 项[/color]" % [_bb_escape(q), total_all])
	if total_all == 0:
		lines.append("")
		lines.append("[color=#8a9bb3]没有匹配的条目，换个关键词试试。[/color]")
		_global_results_label.text = "\n".join(lines)
		return
	# 地图
	lines.append("")
	lines.append("[color=#f2c14e]地图[/color] [color=#7f92aa]%d 项[/color]" % int(totals.get("maps", 0)))
	if (res["maps"] as Array).is_empty():
		lines.append("[color=#64758c]（无匹配）[/color]")
	else:
		for it in res["maps"]:
			var md: Dictionary = it as Dictionary
			var mtype := str(MAPTYPE_CN.get(str(md.get("map_type", "")), str(md.get("map_type", ""))))
			lines.append("  • [url=map:%s][color=#4dd7ff]%s[/color][/url] [color=#8a9bb3]%s · %s[/color]" % [
				str(md.get("name", "")), str(md.get("name", "")), str(md.get("id", "")), mtype])
		if int(totals.get("maps", 0)) > (res["maps"] as Array).size():
			lines.append("  [color=#64758c]…另 %d 项[/color]" % (int(totals.get("maps", 0)) - (res["maps"] as Array).size()))
	# 训练家
	lines.append("")
	lines.append("[color=#f2c14e]训练家[/color] [color=#7f92aa]%d 项[/color]" % int(totals.get("trainers", 0)))
	if (res["trainers"] as Array).is_empty():
		lines.append("[color=#64758c]（无匹配）[/color]")
	else:
		for it in res["trainers"]:
			var td: Dictionary = it as Dictionary
			lines.append("  • [url=trainer:%s][color=#7fd1a0]%s[/color][/url] [color=#8a9bb3]%s · %s[/color]" % [
				str(td.get("id", "")), str(td.get("name", "")), str(td.get("id", "")), str(td.get("class_name", ""))])
		if int(totals.get("trainers", 0)) > (res["trainers"] as Array).size():
			lines.append("  [color=#64758c]…另 %d 项[/color]" % (int(totals.get("trainers", 0)) - (res["trainers"] as Array).size()))
	# 宝可梦
	lines.append("")
	lines.append("[color=#f2c14e]宝可梦[/color] [color=#7f92aa]%d 项[/color]" % int(totals.get("species", 0)))
	if (res["species"] as Array).is_empty():
		lines.append("[color=#64758c]（无匹配）[/color]")
	else:
		for it in res["species"]:
			var sd: Dictionary = it as Dictionary
			lines.append("  • [url=species:%s][color=#9fd4ff]#%03d %s[/color][/url]" % [
				str(sd.get("key", "")), int(sd.get("id", 0)), str(sd.get("name", ""))])
		if int(totals.get("species", 0)) > (res["species"] as Array).size():
			lines.append("  [color=#64758c]…另 %d 项[/color]" % (int(totals.get("species", 0)) - (res["species"] as Array).size()))
	# 脚本
	lines.append("")
	lines.append("[color=#f2c14e]脚本[/color] [color=#7f92aa]%d 项[/color]" % int(totals.get("scripts", 0)))
	if (res["scripts"] as Array).is_empty():
		lines.append("[color=#64758c]（无匹配）[/color]")
	else:
		for it in res["scripts"]:
			var sdl: Dictionary = it as Dictionary
			lines.append("  • [url=script:%s][color=#f2c14e]%s[/color][/url]" % [
				str(sdl.get("label", "")), _bb_escape(str(sdl.get("label", "")))])
		if int(totals.get("scripts", 0)) > (res["scripts"] as Array).size():
			lines.append("  [color=#64758c]…另 %d 项（请在各视图搜索细化）[/color]" % (int(totals.get("scripts", 0)) - (res["scripts"] as Array).size()))
	# 文本
	lines.append("")
	lines.append("[color=#f2c14e]文本[/color] [color=#7f92aa]%d 项[/color]" % int(totals.get("texts", 0)))
	if (res["texts"] as Array).is_empty():
		lines.append("[color=#64758c]（无匹配）[/color]")
	else:
		for it in res["texts"]:
			var txl: Dictionary = it as Dictionary
			lines.append("  • [url=text:%s][color=#9fd4ff]%s[/color][/url]" % [
				str(txl.get("label", "")), _bb_escape(str(txl.get("label", "")))])
		if int(totals.get("texts", 0)) > (res["texts"] as Array).size():
			lines.append("  [color=#64758c]…另 %d 项（请用文本表搜索细化）[/color]" % (int(totals.get("texts", 0)) - (res["texts"] as Array).size()))
	lines.append("")
	lines.append("[color=#64758c]点击结果跳转 · 继续输入可缩小范围 · Esc 关闭[/color]")
	_global_results_label.text = "\n".join(lines)

func _display_text(raw: String) -> String:
	var s := raw.replace("\\p", "\n\n").replace("\\n", "\n").replace("\\l", "")
	if s.ends_with("$"):
		s = s.substr(0, s.length() - 1)
	return _bb_escape(s)

func _label_link(label: String) -> String:
	return "[url=script:%s][color=#f2c14e]%s[/color][/url]" % [label, _bb_escape(label)]

func _format_arg(arg: String) -> String:
	if _scripts_data.has(arg) or _tables_data.has(arg) or _movements_data.has(arg):
		return "[url=script:%s][color=#f2c14e]%s[/color][/url]" % [arg, _bb_escape(arg)]
	if _texts_data.has(arg):
		return _text_link(arg)
	return _bb_escape(arg)

func _is_breakpoint(label: String, pc: int) -> bool:
	return _bp.has("%s:%d" % [label, pc])

func _sync_breakpoints() -> void:
	if _vm == null:
		_vm = ScriptVM.new()
	_vm.breakpoints.clear()
	for k in _bp.keys():
		_vm.breakpoints[str(k)] = true

func toggle_breakpoint(label: String, pc: int) -> bool:
	if label == "" or pc < 0:
		return false
	var key := "%s:%d" % [label, pc]
	var enabled := not _bp.has(key)
	if enabled:
		_bp[key] = true
	else:
		_bp.erase(key)
	_sync_breakpoints()
	if _right_view == "script" and _last_script_label == label and _script_label != null:
		_script_label.text = _build_script_bb(label)
	return enabled

# ---------------------------------------------------------------------------
# 培育 / 个体值计算器
# ---------------------------------------------------------------------------

func _calc_make_spin(minv: int, maxv: int, value: int) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = minv
	sp.max_value = maxv
	sp.step = 1
	sp.rounded = true
	sp.value = value
	sp.custom_minimum_size = Vector2(62, 26)
	sp.select_all_on_focus = true
	sp.add_theme_font_size_override("font_size", 12)
	return sp

func _build_calc_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)

	# ---- 左侧宝可梦列表 ----
	var lp := _panel(C_PANEL, C_BORDER, 10)
	lp.custom_minimum_size = Vector2(250, 0)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 10)
	lm.add_theme_constant_override("margin_right", 8)
	lm.add_theme_constant_override("margin_top", 10)
	lm.add_theme_constant_override("margin_bottom", 10)
	lp.add_child(lm)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lm.add_child(lvb)
	var lhead := HBoxContainer.new()
	lhead.add_child(_label("宝可梦列表", 15, C_GOLD))
	var lsp := Control.new()
	lsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lhead.add_child(lsp)
	_calc_count_label = _label("", 11, C_DIM)
	lhead.add_child(_calc_count_label)
	lvb.add_child(lhead)
	_calc_search = LineEdit.new()
	_calc_search.placeholder_text = "搜索名称 / 编号 / 属性…"
	_calc_search.clear_button_enabled = true
	_calc_search.text_changed.connect(_on_calc_search_changed)
	lvb.add_child(_calc_search)
	var lsc := ScrollContainer.new()
	lsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(lsc)
	_calc_list = VBoxContainer.new()
	_calc_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_calc_list.add_theme_constant_override("separation", 2)
	lsc.add_child(_calc_list)
	body.add_child(lp)

	# ---- 右侧计算与培育 ----
	var rp := _panel(C_PANEL, C_BORDER, 10)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 10)
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_theme_constant_override("margin_bottom", 10)
	rp.add_child(rm)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	rm.add_child(rvb)
	var rhead := HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	_calc_title = _label("培育 / 个体值计算器", 15, C_GOLD)
	rhead.add_child(_calc_title)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(rsp)
	rhead.add_child(_label("第三世代绿宝石规则 · data/pokemon.json", 11, C_DIM))
	rvb.add_child(rhead)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)

	# 能力值计算
	var phead := HBoxContainer.new()
	phead.add_theme_constant_override("separation", 8)
	phead.add_child(_label("能力值计算", 14, C_GOLD))
	phead.add_child(_label("等级", 12, C_MUTED))
	_calc_level_spin = _calc_make_spin(1, 100, 100)
	_calc_level_spin.custom_minimum_size = Vector2(68, 26)
	_calc_level_spin.value_changed.connect(_on_calc_input_changed)
	phead.add_child(_calc_level_spin)
	phead.add_child(_label("性格", 12, C_MUTED))
	_calc_nature_option = OptionButton.new()
	_calc_nature_option.focus_mode = Control.FOCUS_NONE
	_calc_nature_option.add_theme_font_size_override("font_size", 12)
	_calc_nature_option.custom_minimum_size = Vector2(216, 28)
	for n in BreedingCalc.NATURES:
		_calc_nature_option.add_item(BreedingCalc.nature_display(str((n as Dictionary).get("name", ""))))
	_calc_nature_option.select(0)
	_calc_nature_option.item_selected.connect(_on_calc_option_selected)
	phead.add_child(_calc_nature_option)
	var psp := Control.new()
	psp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phead.add_child(psp)
	var all31_btn := Button.new()
	all31_btn.text = "个体全 31"
	all31_btn.focus_mode = Control.FOCUS_NONE
	all31_btn.add_theme_font_size_override("font_size", 11)
	all31_btn.pressed.connect(_on_calc_all_iv.bind(31))
	phead.add_child(all31_btn)
	var ev0_btn := Button.new()
	ev0_btn.text = "努力清零"
	ev0_btn.focus_mode = Control.FOCUS_NONE
	ev0_btn.add_theme_font_size_override("font_size", 11)
	ev0_btn.pressed.connect(_on_calc_all_ev.bind(0))
	phead.add_child(ev0_btn)
	content.add_child(phead)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	for htxt in ["能力", "种族值", "个体值 (0-31)", "努力值 (0-255)", "实数值", "修正"]:
		grid.add_child(_label(htxt, 11, C_DIM))
	_calc_base_labels.clear()
	_calc_iv_spins.clear()
	_calc_ev_spins.clear()
	_calc_stat_labels.clear()
	_calc_mod_labels.clear()
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		grid.add_child(_label(str(BreedingCalc.STAT_CN.get(sk, sk)), 12, C_TEXT))
		var base_lbl := _label("0", 12, C_MUTED)
		base_lbl.custom_minimum_size = Vector2(44, 0)
		_calc_base_labels[sk] = base_lbl
		grid.add_child(base_lbl)
		var iv_spin := _calc_make_spin(0, 31, 31)
		iv_spin.value_changed.connect(_on_calc_input_changed)
		_calc_iv_spins[sk] = iv_spin
		grid.add_child(iv_spin)
		var ev_spin := _calc_make_spin(0, 255, 0)
		ev_spin.value_changed.connect(_on_calc_input_changed)
		_calc_ev_spins[sk] = ev_spin
		grid.add_child(ev_spin)
		var stat_lbl := _label("—", 14, C_GOLD)
		stat_lbl.custom_minimum_size = Vector2(56, 0)
		stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_calc_stat_labels[sk] = stat_lbl
		grid.add_child(stat_lbl)
		var mod_lbl := _label("", 12, C_DIM)
		mod_lbl.custom_minimum_size = Vector2(22, 0)
		_calc_mod_labels[sk] = mod_lbl
		grid.add_child(mod_lbl)
	content.add_child(grid)

	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 14)
	_calc_ev_total_label = _label("努力值合计 0 / 510", 12, C_MUTED)
	sum_row.add_child(_calc_ev_total_label)
	_calc_stat_total_label = _label("六项合计 —", 12, C_MUTED)
	sum_row.add_child(_calc_stat_total_label)
	var ssp := Control.new()
	ssp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_row.add_child(ssp)
	_calc_nature_desc_label = _label("", 12, C_ACCENT)
	sum_row.add_child(_calc_nature_desc_label)
	content.add_child(sum_row)

	var formula := _label("Gen 3 公式：HP = ⌊(2×种族 + 个体 + ⌊努力/4⌋) × 等级 / 100⌋ + 等级 + 10；其余 = (⌊…⌋ + 5) × 性格修正 / 100（向下取整；性格 +10% / -10%）", 11, C_DIM)
	formula.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(formula)

	content.add_child(HSeparator.new())

	# 培育 / 孵蛋
	var bhead := HBoxContainer.new()
	bhead.add_theme_constant_override("separation", 8)
	bhead.add_child(_label("培育 / 孵蛋模拟", 14, C_GOLD))
	var bsp := Control.new()
	bsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhead.add_child(bsp)
	bhead.add_child(_label("兼容性 / 后代物种 / IV 继承 / 不变之石 / 熏香 / 电气球", 11, C_DIM))
	content.add_child(bhead)

	var pg := GridContainer.new()
	pg.columns = 4
	pg.add_theme_constant_override("h_separation", 10)
	pg.add_theme_constant_override("v_separation", 5)
	for htxt2 in ["亲代", "物种", "性格", "携带道具"]:
		pg.add_child(_label(htxt2, 11, C_DIM))
	_calc_parent_a_option = _calc_build_species_option()
	_calc_parent_b_option = _calc_build_species_option()
	_calc_parent_a_nature = _calc_build_nature_option()
	_calc_parent_b_nature = _calc_build_nature_option()
	_calc_parent_a_item = _calc_build_item_option()
	_calc_parent_b_item = _calc_build_item_option()
	pg.add_child(_label("亲代 A", 12, C_GOLD))
	pg.add_child(_calc_parent_a_option)
	pg.add_child(_calc_parent_a_nature)
	pg.add_child(_calc_parent_a_item)
	pg.add_child(_label("亲代 B", 12, C_GOLD))
	pg.add_child(_calc_parent_b_option)
	pg.add_child(_calc_parent_b_nature)
	pg.add_child(_calc_parent_b_item)
	content.add_child(pg)

	_calc_diff_check = CheckButton.new()
	_calc_diff_check.text = "亲代来自不同训练家（同种 70 / 异种 50；同训练家为 50 / 20）"
	_calc_diff_check.tooltip_text = "对应原版训练家 ID 不同的加成：同种 70 / 异种 50；同训练家为同种 50 / 异种 20"
	_calc_diff_check.focus_mode = Control.FOCUS_NONE
	_calc_diff_check.add_theme_font_size_override("font_size", 12)
	_calc_diff_check.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_calc_diff_check.toggled.connect(func(_on: bool) -> void: _refresh_calc())
	content.add_child(_calc_diff_check)

	var ivg := GridContainer.new()
	ivg.columns = 7
	ivg.add_theme_constant_override("h_separation", 8)
	ivg.add_theme_constant_override("v_separation", 5)
	ivg.add_child(_label("亲代个体值", 11, C_DIM))
	for key in BreedingCalc.STAT_KEYS:
		var ik := str(key)
		ivg.add_child(_label(str(BreedingCalc.STAT_CN.get(ik, ik)), 11, C_DIM))
	_calc_parent_iv_spins.clear()
	for which in ["a", "b"]:
		var w := str(which)
		ivg.add_child(_label("亲代 " + w.to_upper(), 12, C_GOLD))
		var spin_map := {}
		for key in BreedingCalc.STAT_KEYS:
			var pk := str(key)
			var pspin := _calc_make_spin(0, 31, 31)
			pspin.custom_minimum_size = Vector2(58, 26)
			pspin.value_changed.connect(_on_calc_input_changed)
			spin_map[pk] = pspin
			ivg.add_child(pspin)
		_calc_parent_iv_spins[w] = spin_map
	content.add_child(ivg)

	var brows := HBoxContainer.new()
	brows.add_theme_constant_override("separation", 8)
	var sim_btn := Button.new()
	sim_btn.text = "模拟孵化 1 枚"
	sim_btn.focus_mode = Control.FOCUS_NONE
	sim_btn.add_theme_font_size_override("font_size", 12)
	sim_btn.pressed.connect(func() -> void: simulate_calc_egg())
	brows.add_child(sim_btn)
	var sim100_btn := Button.new()
	sim100_btn.text = "模拟 100 枚统计"
	sim100_btn.focus_mode = Control.FOCUS_NONE
	sim100_btn.add_theme_font_size_override("font_size", 12)
	sim100_btn.pressed.connect(func() -> void: simulate_calc_eggs(100))
	brows.add_child(sim100_btn)
	brows.add_child(_label("按绿宝石原版 IV 继承（含位置 bug）与 50% 不变之石判定", 11, C_DIM))
	content.add_child(brows)

	_calc_breed_info_label = RichTextLabel.new()
	_calc_breed_info_label.bbcode_enabled = true
	_calc_breed_info_label.fit_content = true
	_calc_breed_info_label.scroll_active = false
	_calc_breed_info_label.selection_enabled = true
	_calc_breed_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_calc_breed_info_label.add_theme_color_override("default_color", C_TEXT)
	_calc_breed_info_label.add_theme_font_size_override("normal_font_size", 12)
	_calc_breed_info_label.add_theme_font_size_override("bold_font_size", 12)
	content.add_child(_calc_breed_info_label)

	_calc_breed_result_label = RichTextLabel.new()
	_calc_breed_result_label.bbcode_enabled = true
	_calc_breed_result_label.fit_content = true
	_calc_breed_result_label.scroll_active = false
	_calc_breed_result_label.selection_enabled = true
	_calc_breed_result_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_calc_breed_result_label.add_theme_color_override("default_color", C_TEXT)
	_calc_breed_result_label.add_theme_font_size_override("normal_font_size", 12)
	_calc_breed_result_label.add_theme_font_size_override("bold_font_size", 12)
	content.add_child(_calc_breed_result_label)

	var cfooter := _label("能力值公式、兼容性评分、蛋物种判定、IV 继承与不变之石 / 熏香 / 电气球效果均对齐 pokeemerald 源码；模拟结果使用随机数生成，仅作参考。", 11, C_DIM)
	cfooter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(cfooter)

	body.add_child(rp)
	return body

func _calc_build_species_option() -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 12)
	ob.custom_minimum_size = Vector2(206, 28)
	ob.clip_text = true
	for item in _species_entries:
		var e: Dictionary = item as Dictionary
		ob.add_item("%03d  %s" % [int(e.get("id", 0)), str(e.get("name", ""))])
	ob.item_selected.connect(_on_calc_option_selected)
	return ob

func _calc_build_nature_option() -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 12)
	ob.custom_minimum_size = Vector2(150, 28)
	ob.clip_text = true
	for n in BreedingCalc.NATURES:
		var nd: Dictionary = n as Dictionary
		ob.add_item("%s %s" % [str(nd.get("cn", "")), str(nd.get("name", ""))])
	ob.item_selected.connect(_on_calc_option_selected)
	return ob

func _calc_build_item_option() -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 12)
	ob.custom_minimum_size = Vector2(196, 28)
	ob.clip_text = true
	for pair in BreedingCalc.PARENT_ITEMS:
		ob.add_item(str((pair as Array)[1]))
	ob.item_selected.connect(_on_calc_option_selected)
	return ob

func _populate_calc_species_list() -> void:
	for c in _calc_list.get_children():
		c.queue_free()
	_calc_buttons.clear()
	for item_v in _species_entries:
		var item: Dictionary = item_v as Dictionary
		var rec: Dictionary = item["data"] as Dictionary
		var sid := int(item.get("id", 0))
		var sname := str(item.get("name", ""))
		var b := Button.new()
		b.text = "%03d  %s" % [sid, sname]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 27)
		b.add_theme_font_size_override("font_size", 12)
		var types: Array = rec.get("types", []) as Array
		var type_names: Array[String] = []
		var cn_names: Array[String] = []
		for t in types:
			type_names.append(str(t))
			cn_names.append(_type_cn(str(t)))
		b.tooltip_text = "%s · %s\n蛋组：%s · %s" % [
			sname, " / ".join(type_names), BreedingCalc.egg_group_text(rec), BreedingCalc.gender_text(rec)]
		b.pressed.connect(_on_calc_species_pressed.bind(item))
		_calc_list.add_child(b)
		var hay := " ".join([
			str(item.get("key", "")), sname, str(sid),
			" ".join(type_names), " ".join(cn_names),
			" ".join(rec.get("abilities", []) as Array),
		]).to_lower()
		_calc_buttons.append({"button": b, "item": item, "hay": hay})
	if _calc_count_label != null:
		_calc_count_label.text = "显示 %d / %d" % [_calc_buttons.size(), _calc_buttons.size()]

func _update_calc_count_label(shown: int) -> void:
	if _calc_count_label != null:
		_calc_count_label.text = "显示 %d / %d" % [shown, _calc_buttons.size()]

func _on_calc_search_changed(text: String) -> void:
	var q := text.strip_edges().to_lower()
	var shown := 0
	for entry in _calc_buttons:
		var b: Button = entry["button"] as Button
		var vis := q == "" or str(entry["hay"]).contains(q)
		b.visible = vis
		if vis:
			shown += 1
	if _calc_list != null and _calc_list.get_parent() is ScrollContainer:
		(_calc_list.get_parent() as ScrollContainer).scroll_vertical = 0
	_update_calc_count_label(shown)

func set_calc_search_text(text: String) -> void:
	if _calc_search == null:
		return
	_calc_search.text = text
	_on_calc_search_changed(text)

func _select_default_calc_species() -> void:
	var default_key := "BULBASAUR" if _species_index.has("BULBASAUR") else ""
	if default_key == "" and not _species_entries.is_empty():
		default_key = str((_species_entries[0] as Dictionary).get("key", ""))
	if default_key != "":
		select_calc_species(default_key)
		var idx := _calc_species_option_index(default_key)
		if idx >= 0:
			_calc_parent_a_option.select(idx)
			_calc_parent_b_option.select(idx)
	_refresh_calc()

func _calc_species_option_index(key: String) -> int:
	for i in _species_entries.size():
		if str((_species_entries[i] as Dictionary).get("key", "")) == key:
			return i
	return -1

func _on_calc_species_pressed(item: Dictionary) -> void:
	select_calc_species(str(item.get("key", "")))

func select_calc_species(key: String) -> bool:
	if _calc_list == null or not _species_index.has(key):
		return false
	_calc_species_key = key
	var target: Button = null
	for entry in _calc_buttons:
		var it: Dictionary = entry["item"] as Dictionary
		if str(it.get("key", "")) == key:
			target = entry["button"] as Button
			break
	if _calc_selected_btn != null:
		_calc_selected_btn.remove_theme_stylebox_override("normal")
		_calc_selected_btn.remove_theme_stylebox_override("hover")
		_calc_selected_btn.remove_theme_color_override("font_color")
	_calc_selected_btn = target
	if _calc_selected_btn != null:
		_calc_selected_btn.add_theme_stylebox_override("normal", _style(Color("#2a3140"), C_GOLD, 6, 1, 8, 4))
	var rec: Dictionary = _species_index[key] as Dictionary
	if _calc_title != null:
		_calc_title.text = "培育计算 · %s #%d" % [str(rec.get("name", key)), int(rec.get("id", 0))]
	if _calc_parent_map.is_empty():
		_calc_parent_map = BreedingCalc.build_parent_map(_species_index)
	# 选中物种时同步为亲代 A 的物种，方便直接查看兼容性与后代
	if _calc_parent_a_option != null:
		var sidx := _calc_species_option_index(key)
		if sidx >= 0:
			_calc_parent_a_option.select(sidx)
	_refresh_calc()
	return true

func _on_calc_input_changed(_value: float) -> void:
	_refresh_calc()

func _on_calc_option_selected(_index: int) -> void:
	_refresh_calc()

func _on_calc_all_iv(value: int) -> void:
	for key in _calc_iv_spins.keys():
		var sp: SpinBox = _calc_iv_spins[key] as SpinBox
		sp.set_block_signals(true)
		sp.value = value
		sp.set_block_signals(false)
	_refresh_calc()

func _on_calc_all_ev(value: int) -> void:
	for key in _calc_ev_spins.keys():
		var sp: SpinBox = _calc_ev_spins[key] as SpinBox
		sp.set_block_signals(true)
		sp.value = value
		sp.set_block_signals(false)
	_refresh_calc()

func _calc_selected_nature() -> String:
	if _calc_nature_option == null or _calc_nature_option.item_count == 0:
		return "HARDY"
	var idx := clampi(_calc_nature_option.selected, 0, BreedingCalc.NATURES.size() - 1)
	return str((BreedingCalc.NATURES[idx] as Dictionary).get("name", "HARDY"))

func _calc_current_ivs() -> Dictionary:
	var out := {}
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		out[sk] = int((_calc_iv_spins[sk] as SpinBox).value)
	return out

func _calc_current_evs() -> Dictionary:
	var out := {}
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		out[sk] = int((_calc_ev_spins[sk] as SpinBox).value)
	return out

func _calc_parent_ivs(which: String) -> Dictionary:
	var out := {}
	var smap: Dictionary = _calc_parent_iv_spins.get(which, {}) as Dictionary
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		if smap.has(sk):
			out[sk] = int((smap[sk] as SpinBox).value)
		else:
			out[sk] = 0
	return out

func _calc_option_species_key(ob: OptionButton) -> String:
	if ob == null:
		return ""
	var idx := ob.selected
	if idx < 0 or idx >= _species_entries.size():
		return ""
	return str((_species_entries[idx] as Dictionary).get("key", ""))

func _calc_option_nature_key(ob: OptionButton) -> String:
	if ob == null or ob.item_count == 0:
		return "HARDY"
	var idx := clampi(ob.selected, 0, BreedingCalc.NATURES.size() - 1)
	return str((BreedingCalc.NATURES[idx] as Dictionary).get("name", "HARDY"))

func _calc_option_item_key(ob: OptionButton) -> String:
	if ob == null or ob.item_count == 0:
		return ""
	var idx := clampi(ob.selected, 0, BreedingCalc.PARENT_ITEMS.size() - 1)
	return str(((BreedingCalc.PARENT_ITEMS[idx] as Array)[0]))

func _refresh_calc() -> void:
	if _calc_title == null or _calc_stat_labels.is_empty():
		return
	var rec: Dictionary = _species_index.get(_calc_species_key, {}) as Dictionary
	if rec.is_empty():
		return
	var lv := int(_calc_level_spin.value) if _calc_level_spin != null else 100
	var nature := _calc_selected_nature()
	var ivs := _calc_current_ivs()
	var evs := _calc_current_evs()
	var bases: Dictionary = rec.get("base_stats", {}) as Dictionary
	for key in BreedingCalc.STAT_KEYS:
		var bk := str(key)
		if _calc_base_labels.has(bk):
			(_calc_base_labels[bk] as Label).text = str(int(bases.get(bk, 0)))
	_calc_stats = BreedingCalc.calc_stats(rec, lv, nature, ivs, evs)
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		(_calc_stat_labels[sk] as Label).text = str(int(_calc_stats.get(sk, 0)))
		var mod_lbl: Label = _calc_mod_labels[sk] as Label
		var mult := BreedingCalc.nature_multiplier(nature, sk)
		if sk == "hp" or mult == 100:
			mod_lbl.text = ""
		elif mult > 100:
			mod_lbl.text = "↑"
			mod_lbl.add_theme_color_override("font_color", C_GREEN)
		else:
			mod_lbl.text = "↓"
			mod_lbl.add_theme_color_override("font_color", Color("#ff7b72"))
	var ev_t := BreedingCalc.ev_total(evs)
	_calc_ev_total_label.text = "努力值合计 %d / 510%s" % [ev_t, "（超出上限）" if ev_t > 510 else ""]
	_calc_ev_total_label.add_theme_color_override("font_color", Color("#ff7b72") if ev_t > 510 else C_MUTED)
	_calc_stat_total_label.text = "六项合计 %d" % int(_calc_stats.get("total", 0))
	_calc_nature_desc_label.text = "%s · %s" % [BreedingCalc.nature_display(nature), BreedingCalc.nature_effect_text(nature)]
	_refresh_calc_breed_info()

func set_calc_inputs(level: int, nature: String, ivs: Dictionary, evs: Dictionary) -> void:
	if _calc_level_spin == null:
		return
	_calc_level_spin.set_block_signals(true)
	_calc_level_spin.value = clampi(level, 1, 100)
	_calc_level_spin.set_block_signals(false)
	var want := nature.to_upper()
	for i in BreedingCalc.NATURES.size():
		if str((BreedingCalc.NATURES[i] as Dictionary).get("name", "")) == want:
			_calc_nature_option.select(i)
			break
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		if _calc_iv_spins.has(sk):
			var sp: SpinBox = _calc_iv_spins[sk] as SpinBox
			sp.set_block_signals(true)
			sp.value = clampi(int(ivs.get(sk, 31)), 0, 31)
			sp.set_block_signals(false)
		if _calc_ev_spins.has(sk):
			var es: SpinBox = _calc_ev_spins[sk] as SpinBox
			es.set_block_signals(true)
			es.value = clampi(int(evs.get(sk, 0)), 0, 255)
			es.set_block_signals(false)
	_refresh_calc()

func get_calc_stats() -> Dictionary:
	return _calc_stats

func set_calc_parents(a_key: String, b_key: String, a_nature: String = "", b_nature: String = "", a_item: String = "", b_item: String = "", different: bool = false) -> bool:
	if _calc_parent_a_option == null:
		return false
	if not _species_index.has(a_key) or not _species_index.has(b_key):
		return false
	var ia := _calc_species_option_index(a_key)
	var ib := _calc_species_option_index(b_key)
	if ia < 0 or ib < 0:
		return false
	_calc_parent_a_option.select(ia)
	_calc_parent_b_option.select(ib)
	_calc_select_nature_option(_calc_parent_a_nature, a_nature)
	_calc_select_nature_option(_calc_parent_b_nature, b_nature)
	_calc_select_item_option(_calc_parent_a_item, a_item)
	_calc_select_item_option(_calc_parent_b_item, b_item)
	if _calc_diff_check != null:
		_calc_diff_check.set_pressed_no_signal(different)
	_refresh_calc()
	return true

func _calc_select_nature_option(ob: OptionButton, nature_name: String) -> void:
	if ob == null:
		return
	var want := nature_name.to_upper()
	for i in BreedingCalc.NATURES.size():
		if str((BreedingCalc.NATURES[i] as Dictionary).get("name", "")) == want:
			ob.select(i)
			return

func _calc_select_item_option(ob: OptionButton, item_key: String) -> void:
	if ob == null:
		return
	for i in BreedingCalc.PARENT_ITEMS.size():
		if str(((BreedingCalc.PARENT_ITEMS[i] as Array)[0])) == item_key:
			ob.select(i)
			return

func set_calc_parent_ivs(a_ivs: Dictionary, b_ivs: Dictionary) -> void:
	for which in ["a", "b"]:
		var w := str(which)
		var src: Dictionary = a_ivs if w == "a" else b_ivs
		var smap: Dictionary = _calc_parent_iv_spins.get(w, {}) as Dictionary
		for key in BreedingCalc.STAT_KEYS:
			var sk := str(key)
			if smap.has(sk):
				var sp: SpinBox = smap[sk] as SpinBox
				sp.set_block_signals(true)
				sp.value = clampi(int(src.get(sk, 31)), 0, 31)
				sp.set_block_signals(false)
	_refresh_calc()

func _refresh_calc_breed_info() -> void:
	if _calc_breed_info_label == null or _calc_parent_a_option == null:
		return
	var a_key := _calc_option_species_key(_calc_parent_a_option)
	var b_key := _calc_option_species_key(_calc_parent_b_option)
	if a_key == "" or b_key == "" or not _species_index.has(a_key) or not _species_index.has(b_key):
		_calc_breed_info_label.text = ""
		return
	var a_rec: Dictionary = _species_index[a_key] as Dictionary
	var b_rec: Dictionary = _species_index[b_key] as Dictionary
	var diff := _calc_diff_check != null and _calc_diff_check.button_pressed
	var a_item := _calc_option_item_key(_calc_parent_a_item)
	var b_item := _calc_option_item_key(_calc_parent_b_item)
	var comp := BreedingCalc.compatibility(a_key, a_rec, b_key, b_rec, diff)
	var lines: Array[String] = []
	lines.append("[color=#9fb3cc]亲代 A[/color] %s #%d · %s · %s · 孵化周期 %d" % [
		_bb_escape(str(a_rec.get("name", a_key))), int(a_rec.get("id", 0)),
		_bb_escape(BreedingCalc.egg_group_text(a_rec)), _bb_escape(BreedingCalc.gender_text(a_rec)), int(a_rec.get("egg_cycles", 0))])
	lines.append("[color=#9fb3cc]亲代 B[/color] %s #%d · %s · %s · 孵化周期 %d" % [
		_bb_escape(str(b_rec.get("name", b_key))), int(b_rec.get("id", 0)),
		_bb_escape(BreedingCalc.egg_group_text(b_rec)), _bb_escape(BreedingCalc.gender_text(b_rec)), int(b_rec.get("egg_cycles", 0))])
	var score := int(comp.get("score", 0))
	var label := str(comp.get("label", ""))
	var msg := str(comp.get("message", ""))
	var col := "#ff7b72"
	if score >= 70:
		col = "#7fd1a0"
	elif score >= 50:
		col = "#e8eef7"
	elif score > 0:
		col = "#f2c14e"
	lines.append("[color=#f2c14e]兼容性[/color] [color=%s]%s（%d）[/color] · %s · %s" % [col, _bb_escape(label), score, _bb_escape(msg), _bb_escape(str(comp.get("reason", "")))])
	if bool(comp.get("compatible", false)):
		if _calc_parent_map.is_empty():
			_calc_parent_map = BreedingCalc.build_parent_map(_species_index)
		var child := BreedingCalc.child_species(a_key, a_rec, b_key, b_rec, a_item, b_item, _species_index, _calc_parent_map)
		var ckey := str(child.get("key", ""))
		var crec: Dictionary = _species_index.get(ckey, {}) as Dictionary
		var alt_txt := ""
		var alts: Array = child.get("alternatives", []) as Array
		if alts.size() > 1:
			var parts: Array[String] = []
			for alt in alts:
				if alt is Array:
					parts.append("%s %d%%" % [_bb_escape(_species_name(str((alt as Array)[0]))), int((alt as Array)[1])])
			alt_txt = "（" + " / ".join(parts) + "）"
		lines.append("[color=#f2c14e]后代物种[/color] [color=#7fd1a0]%s[/color] #%d%s → 以基础形态孵化，孵化等级 5" % [
			_bb_escape(str(crec.get("name", ckey))), int(crec.get("id", 0)), alt_txt])
		var cycles := int(crec.get("egg_cycles", 0))
		var fast_cycles := int(ceil(float(cycles) / 2.0))
		lines.append("[color=#f2c14e]孵化[/color] %d 轮 × 255 步 = %s 步；队伍有熔岩铠甲 / 火焰身躯时每轮减 2（约 %d 轮，%s 步）" % [
			cycles, _fmt_commas(BreedingCalc.egg_steps(crec)), fast_cycles, _fmt_commas(fast_cycles * 255)])
		lines.append("[color=#64758c]不变之石：母方（或百变怪）携带时 50% 遗传其性格；孵蛋随机继承 3 项个体值（每项各 50% 来自亲代）。[/color]")
		for nt in child.get("notes", []):
			lines.append("[color=#9fd4ff]· %s[/color]" % _bb_escape(str(nt)))
	else:
		lines.append("[color=#ff7b72]无法生蛋：%s[/color]" % _bb_escape(str(comp.get("reason", ""))))
	_calc_breed_info_label.text = "\n".join(lines)

func _calc_make_rng(seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	return rng

func _calc_run_egg(seed: int) -> Dictionary:
	var a_key := _calc_option_species_key(_calc_parent_a_option)
	var b_key := _calc_option_species_key(_calc_parent_b_option)
	if a_key == "" or b_key == "" or not _species_index.has(a_key) or not _species_index.has(b_key):
		return {"ok": false, "reason": "请选择亲代物种", "compat": {}}
	if _calc_parent_map.is_empty():
		_calc_parent_map = BreedingCalc.build_parent_map(_species_index)
	var a_rec: Dictionary = _species_index[a_key] as Dictionary
	var b_rec: Dictionary = _species_index[b_key] as Dictionary
	var diff := _calc_diff_check != null and _calc_diff_check.button_pressed
	return BreedingCalc.simulate_egg(
		a_key, a_rec, _calc_option_nature_key(_calc_parent_a_nature), _calc_parent_ivs("a"), _calc_option_item_key(_calc_parent_a_item),
		b_key, b_rec, _calc_option_nature_key(_calc_parent_b_nature), _calc_parent_ivs("b"), _calc_option_item_key(_calc_parent_b_item),
		diff, _species_index, _calc_parent_map, _calc_make_rng(seed))

func simulate_calc_egg(seed: int = -1) -> Dictionary:
	var res := _calc_run_egg(seed)
	_render_calc_egg(res)
	return res

func _render_calc_egg(res: Dictionary) -> void:
	if _calc_breed_result_label == null:
		return
	if not bool(res.get("ok", false)):
		_calc_breed_result_label.text = "[color=#ff7b72]模拟失败：%s[/color]" % _bb_escape(str(res.get("reason", "")))
		return
	var lines: Array[String] = []
	var gtxt := "无性别"
	match str(res.get("gender", "")):
		"male":
			gtxt = "♂ 雄性"
		"female":
			gtxt = "♀ 雌性"
	lines.append("[color=#f2c14e]模拟孵蛋结果[/color]　[color=#7fd1a0]%s[/color] #%d · %s" % [
		_bb_escape(str(res.get("name", ""))), int(res.get("id", 0)), gtxt])
	var nature_note := "随机"
	if bool(res.get("nature_inherited", false)):
		nature_note = "不变之石遗传自亲代 %s（50%% 判定成功）" % ("A" if str(res.get("nature_from", "")) == "a" else "B")
	lines.append("性格　[color=#e8eef7]%s[/color]　[color=#64758c]%s[/color]" % [
		_bb_escape(BreedingCalc.nature_display(str(res.get("nature", "HARDY")))), nature_note])
	lines.append("特性　[color=#e8eef7]%s[/color]" % _bb_escape(str(res.get("ability", ""))))
	var ivs: Dictionary = res.get("ivs", {}) as Dictionary
	var iv_parts: Array[String] = []
	for key in BreedingCalc.STAT_KEYS:
		var sk := str(key)
		var v := int(ivs.get(sk, 0))
		var icol := "#f2c14e" if v == 31 else ("#c9d6e6" if v >= 25 else "#8a9bb3")
		iv_parts.append("[color=#9fb3cc]%s[/color] [color=%s]%d[/color]" % [str(BreedingCalc.STAT_CN.get(sk, sk)), icol, v])
	lines.append("个体值　%s　[color=#64758c]合计 %d / 186[/color]" % ["　".join(iv_parts), int(res.get("iv_total", 0))])
	var st: Dictionary = res.get("stats", {}) as Dictionary
	var st_parts: Array[String] = []
	for key in BreedingCalc.STAT_KEYS:
		var sk2 := str(key)
		st_parts.append("[color=#9fb3cc]%s[/color] %d" % [str(BreedingCalc.STAT_CN.get(sk2, sk2)), int(st.get(sk2, 0))])
	lines.append("Lv5 能力值　%s" % "　".join(st_parts))
	lines.append("孵化　[color=#c9d6e6]%d 轮 × 255 = %s 步[/color]" % [int(res.get("egg_cycles", 0)), _fmt_commas(int(res.get("egg_steps", 0)))])
	for nt in res.get("notes", []):
		lines.append("[color=#9fd4ff]· %s[/color]" % _bb_escape(str(nt)))
	_calc_breed_result_label.text = "\n".join(lines)

func simulate_calc_eggs(count: int = 100, seed: int = -1) -> Dictionary:
	var a_key := _calc_option_species_key(_calc_parent_a_option)
	var b_key := _calc_option_species_key(_calc_parent_b_option)
	var res := {}
	if a_key == "" or b_key == "" or not _species_index.has(a_key) or not _species_index.has(b_key):
		res = {"ok": false, "reason": "请选择亲代物种", "compat": {}}
	else:
		if _calc_parent_map.is_empty():
			_calc_parent_map = BreedingCalc.build_parent_map(_species_index)
		var a_rec: Dictionary = _species_index[a_key] as Dictionary
		var b_rec: Dictionary = _species_index[b_key] as Dictionary
		var diff := _calc_diff_check != null and _calc_diff_check.button_pressed
		res = BreedingCalc.simulate_eggs(
			count,
			a_key, a_rec, _calc_option_nature_key(_calc_parent_a_nature), _calc_parent_ivs("a"), _calc_option_item_key(_calc_parent_a_item),
			b_key, b_rec, _calc_option_nature_key(_calc_parent_b_nature), _calc_parent_ivs("b"), _calc_option_item_key(_calc_parent_b_item),
			diff, _species_index, _calc_parent_map, _calc_make_rng(seed))
	_render_calc_eggs_summary(res)
	return res

func _render_calc_eggs_summary(res: Dictionary) -> void:
	if _calc_breed_result_label == null:
		return
	if not bool(res.get("ok", false)):
		_calc_breed_result_label.text = "[color=#ff7b72]无法生蛋：%s[/color]" % _bb_escape(str(res.get("reason", "")))
		return
	var sp_parts: Array[String] = []
	var counts: Dictionary = res.get("species_counts", {}) as Dictionary
	for k in counts.keys():
		sp_parts.append("%s %d 枚" % [_bb_escape(_species_name(str(k))), int(counts[k])])
	var text := "[color=#f2c14e]模拟 %d 枚统计[/color]　平均个体合计 [color=#e8eef7]%.1f[/color] / 186（单项均 %.1f）· 最高 [color=#e8eef7]%d[/color] · 单项 31 共 %d 次 · 5V（≥5 项 31）[color=#7fd1a0]%d[/color] 枚" % [
		int(res.get("count", 0)), float(res.get("avg_iv_total", 0.0)), float(res.get("avg_iv", 0.0)),
		int(res.get("max_iv_total", 0)), int(res.get("perfect31", 0)), int(res.get("five_v", 0))]
	if not sp_parts.is_empty():
		text += "\n后代　[color=#c9d6e6]%s[/color]" % " / ".join(sp_parts)
	_calc_breed_result_label.text = text

# ---------------------------------------------------------------------------
# 战斗计算器
# ---------------------------------------------------------------------------

func _battle_default_stages() -> Dictionary:
	var out := {}
	for k in BattleCalc.STAGE_KEYS:
		out[str(k)] = 0
	return out

func _ensure_battle_state() -> void:
	if not _battle_state.is_empty():
		return
	var atk_key := "TREECKO" if _species_index.has("TREECKO") else ""
	var def_key := "BULBASAUR" if _species_index.has("BULBASAUR") else ""
	if atk_key == "" and not _species_entries.is_empty():
		atk_key = str((_species_entries[0] as Dictionary).get("key", ""))
	if def_key == "" and not _species_entries.is_empty():
		def_key = str((_species_entries[0] as Dictionary).get("key", ""))
	var move_key := "POUND" if _moves_data.has("POUND") else ""
	if move_key == "":
		for mk in _moves_data.keys():
			if str(mk) != "NONE":
				move_key = str(mk)
				break
	_battle_state = {
		"atk_species": atk_key, "atk_level": 50, "atk_nature": "JOLLY",
		"atk_ability": "OVERGROW", "atk_status": "none", "atk_hp": 100,
		"atk_item": "NONE", "atk_stages": _battle_default_stages(),
		"def_species": def_key, "def_level": 50, "def_nature": "HARDY",
		"def_ability": "OVERGROW", "def_status": "none", "def_hp": 100,
		"def_item": "NONE", "def_stages": _battle_default_stages(),
		"move": move_key, "move_query": "",
		"weather": "none", "reflect": false, "light_screen": false, "doubles": false,
		"ball": "POKE_BALL", "turns": 1, "underwater": false, "caught_before": false,
		"participants": 1, "trainer": false, "lucky_egg": false, "traded": false,
	}

func _battle_make_option(width: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 12)
	ob.custom_minimum_size = Vector2(width, 28)
	ob.clip_text = true
	ob.fit_to_longest_item = false
	return ob

func _battle_make_check(text: String, tip: String, on: bool) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.tooltip_text = tip
	cb.button_pressed = on
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 12)
	cb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return cb

func _battle_species_index(key: String) -> int:
	for i in _species_entries.size():
		if str((_species_entries[i] as Dictionary).get("key", "")) == key:
			return i
	return -1

func _battle_nature_index(nature_name: String) -> int:
	var want := nature_name.to_upper()
	for i in BreedingCalc.NATURES.size():
		if str((BreedingCalc.NATURES[i] as Dictionary).get("name", "")) == want:
			return i
	return 0

func _battle_status_index(status: String) -> int:
	for i in BattleCalc.STATUSES.size():
		if str((BattleCalc.STATUSES[i] as Array)[0]) == status:
			return i
	return 0

func _battle_weather_index(weather: String) -> int:
	for i in BattleCalc.WEATHERS.size():
		if str((BattleCalc.WEATHERS[i] as Array)[0]) == weather:
			return i
	return 0

func _battle_item_index(item_id: String) -> int:
	var want := BattleItems.normalize_item(item_id)
	for i in BattleItems.UI_ITEMS.size():
		if str(BattleItems.UI_ITEMS[i]) == want:
			return i
	return 0

func _battle_ball_index(ball: String) -> int:
	for i in BattleCalc.BALLS.size():
		if str((BattleCalc.BALLS[i] as Array)[0]) == ball:
			return i
	return 0

func _battle_build_side(side: String) -> VBoxContainer:
	var is_atk := side == "attacker"
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	box.add_child(_label("攻方" if is_atk else "守方", 13, C_GOLD))

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	row1.add_child(_label("物种", 11, C_DIM))
	var sp_ob := _battle_make_option(180)
	sp_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item_v in _species_entries:
		var item: Dictionary = item_v as Dictionary
		sp_ob.add_item("%03d  %s" % [int(item.get("id", 0)), str(item.get("name", ""))])
	var sp_key := str(_battle_state.get("atk_species" if is_atk else "def_species", ""))
	sp_ob.select(maxi(_battle_species_index(sp_key), 0))
	row1.add_child(sp_ob)
	row1.add_child(_label("等级", 11, C_DIM))
	var lv_spin := _calc_make_spin(1, 100, int(_battle_state.get("atk_level" if is_atk else "def_level", 50)))
	lv_spin.custom_minimum_size = Vector2(54, 26)
	row1.add_child(lv_spin)
	row1.add_child(_label("性格", 11, C_DIM))
	var nat_ob := _battle_make_option(132)
	for n in BreedingCalc.NATURES:
		var nd: Dictionary = n as Dictionary
		nat_ob.add_item("%s %s" % [str(nd.get("cn", "")), str(nd.get("name", ""))])
	nat_ob.select(_battle_nature_index(str(_battle_state.get("atk_nature" if is_atk else "def_nature", "HARDY"))))
	row1.add_child(nat_ob)
	box.add_child(row1)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	row2.add_child(_label("特性", 11, C_DIM))
	var ab_ob := _battle_make_option(140)
	ab_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(ab_ob)
	row2.add_child(_label("状态", 11, C_DIM))
	var st_ob := _battle_make_option(82)
	for pair in BattleCalc.STATUSES:
		st_ob.add_item(str((pair as Array)[1]))
	st_ob.select(_battle_status_index(str(_battle_state.get("atk_status" if is_atk else "def_status", "none"))))
	row2.add_child(st_ob)
	row2.add_child(_label("HP%", 11, C_DIM))
	var hp_spin := _calc_make_spin(1, 100, int(_battle_state.get("atk_hp" if is_atk else "def_hp", 100)))
	hp_spin.custom_minimum_size = Vector2(54, 26)
	hp_spin.tooltip_text = "当前 HP 百分比（影响大爆炸外的 KO 判定、捕捉与 HP ≤ 1/3 特性）"
	row2.add_child(hp_spin)
	row2.add_child(_label("道具", 11, C_DIM))
	var item_ob := _battle_make_option(150)
	item_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for iid in BattleItems.UI_ITEMS:
		item_ob.add_item(BattleItems.option_text(str(iid)))
	var item_key := str(_battle_state.get("atk_item" if is_atk else "def_item", "NONE"))
	item_ob.select(maxi(_battle_item_index(item_key), 0))
	item_ob.tooltip_text = "携带道具：全部 310 项可选（能力 / 属性增强 / 光粉 / 焦点镜 / 剩饭 / 树果…）"
	row2.add_child(item_ob)
	box.add_child(row2)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 6)
	row3.add_child(_label("能力等级", 11, C_DIM))
	var stage_grid := GridContainer.new()
	stage_grid.columns = 6
	stage_grid.add_theme_constant_override("h_separation", 4)
	stage_grid.add_theme_constant_override("v_separation", 3)
	var stage_spins := {}
	var short_cn := {"attack": "攻", "defense": "防", "sp_attack": "特攻", "sp_defense": "特防", "accuracy": "命中", "evasion": "闪避"}
	var stages_src: Dictionary = _battle_state.get("atk_stages" if is_atk else "def_stages", {}) as Dictionary
	for k in BattleCalc.STAGE_KEYS:
		var sk := str(k)
		stage_grid.add_child(_label(str(short_cn.get(sk, sk)), 10, C_DIM))
		var sp := _calc_make_spin(-6, 6, int(stages_src.get(sk, 0)))
		sp.custom_minimum_size = Vector2(44, 26)
		sp.tooltip_text = "%s能力等级（-6 … +6）" % str(BattleCalc.STAGE_CN.get(sk, sk))
		stage_spins[sk] = sp
		stage_grid.add_child(sp)
	row3.add_child(stage_grid)
	box.add_child(row3)

	if is_atk:
		_battle_atk_species = sp_ob
		_battle_atk_level = lv_spin
		_battle_atk_nature = nat_ob
		_battle_atk_ability = ab_ob
		_battle_atk_status = st_ob
		_battle_atk_hp = hp_spin
		_battle_atk_item = item_ob
		_battle_atk_stage_spins = stage_spins
	else:
		_battle_def_species = sp_ob
		_battle_def_level = lv_spin
		_battle_def_nature = nat_ob
		_battle_def_ability = ab_ob
		_battle_def_status = st_ob
		_battle_def_hp = hp_spin
		_battle_def_item = item_ob
		_battle_def_stage_spins = stage_spins
	_battle_fill_ability(side, sp_key, str(_battle_state.get("atk_ability" if is_atk else "def_ability", "")))
	sp_ob.item_selected.connect(_on_battle_species_selected.bind(side))
	lv_spin.value_changed.connect(_on_battle_side_value_changed.bind(side))
	nat_ob.item_selected.connect(_on_battle_side_option_changed.bind(side))
	ab_ob.item_selected.connect(_on_battle_side_option_changed.bind(side))
	st_ob.item_selected.connect(_on_battle_side_option_changed.bind(side))
	item_ob.item_selected.connect(_on_battle_side_option_changed.bind(side))
	hp_spin.value_changed.connect(_on_battle_side_value_changed.bind(side))
	for key in BattleCalc.STAGE_KEYS:
		var sk2 := str(key)
		(stage_spins[sk2] as SpinBox).value_changed.connect(_on_battle_side_value_changed.bind(side))
	return box

func _battle_fill_ability(side: String, species_key: String, preferred: String) -> void:
	var ob: OptionButton = _battle_atk_ability if side == "attacker" else _battle_def_ability
	if ob == null:
		return
	ob.clear()
	var rec: Dictionary = _species_index.get(species_key, {}) as Dictionary
	var abilities_v = rec.get("abilities", [])
	var abilities: Array = abilities_v as Array if abilities_v is Array else []
	if abilities.is_empty():
		abilities = ["NONE"]
	for a in abilities:
		ob.add_item(str(a))
	var want := preferred.to_upper()
	var idx := 0
	for i in abilities.size():
		if str(abilities[i]).to_upper() == want:
			idx = i
			break
	ob.select(idx)

func _battle_build_body_content() -> VBoxContainer:
	_ensure_battle_state()
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)

	# ---- 伤害计算 ----
	var dh := HBoxContainer.new()
	dh.add_child(_label("伤害 / 命中计算", 14, C_GOLD))
	var dsp := Control.new()
	dsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(dsp)
	dh.add_child(_label("CalculateBaseDamage · Cmd_typecalc", 11, C_DIM))
	content.add_child(dh)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.add_child(_battle_build_side("attacker"))
	var vs := VSeparator.new()
	cols.add_child(vs)
	cols.add_child(_battle_build_side("defender"))
	content.add_child(cols)

	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 6)
	mrow.add_child(_label("招式", 11, C_DIM))
	_battle_move_search = LineEdit.new()
	_battle_move_search.placeholder_text = "搜索招式…"
	_battle_move_search.clear_button_enabled = true
	_battle_move_search.custom_minimum_size = Vector2(112, 28)
	_battle_move_search.add_theme_font_size_override("font_size", 12)
	_battle_move_search.text_changed.connect(_on_battle_move_search_changed)
	mrow.add_child(_battle_move_search)
	_battle_move_option = _battle_make_option(300)
	_battle_move_option.item_selected.connect(_on_battle_move_selected)
	mrow.add_child(_battle_move_option)
	mrow.add_child(_label("%d 招" % maxi(_moves_data.size() - 1, 0), 11, C_DIM))
	content.add_child(mrow)
	_battle_rebuild_move_options(str(_battle_state.get("move", "")))

	_battle_move_info = _label("", 11, C_MUTED)
	_battle_move_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_battle_move_info)
	_battle_update_move_info()

	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 10)
	orow.add_child(_label("天气", 11, C_DIM))
	_battle_weather_option = _battle_make_option(86)
	for pair in BattleCalc.WEATHERS:
		_battle_weather_option.add_item(str((pair as Array)[1]))
	_battle_weather_option.select(_battle_weather_index(str(_battle_state.get("weather", "none"))))
	_battle_weather_option.item_selected.connect(_on_battle_weather_selected)
	orow.add_child(_battle_weather_option)
	_battle_reflect_check = _battle_make_check("反射壁", "守方场上有反射壁：物理伤害减半（暴击无视）", bool(_battle_state.get("reflect", false)))
	_battle_reflect_check.toggled.connect(_on_battle_toggle.bind("reflect"))
	orow.add_child(_battle_reflect_check)
	_battle_light_screen_check = _battle_make_check("光墙", "守方场上有光墙：特殊伤害减半（暴击无视）", bool(_battle_state.get("light_screen", false)))
	_battle_light_screen_check.toggled.connect(_on_battle_toggle.bind("light_screen"))
	orow.add_child(_battle_light_screen_check)
	_battle_doubles_check = _battle_make_check("双打（2v2）", "双打时反射壁 / 光墙减伤为 2/3，攻击双方的招式伤害减半", bool(_battle_state.get("doubles", false)))
	_battle_doubles_check.toggled.connect(_on_battle_toggle.bind("doubles"))
	orow.add_child(_battle_doubles_check)
	content.add_child(orow)

	_battle_damage_label = RichTextLabel.new()
	_battle_damage_label.bbcode_enabled = true
	_battle_damage_label.fit_content = true
	_battle_damage_label.scroll_active = false
	_battle_damage_label.selection_enabled = true
	_battle_damage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_damage_label.add_theme_color_override("default_color", C_TEXT)
	_battle_damage_label.add_theme_font_size_override("normal_font_size", 12)
	_battle_damage_label.add_theme_font_size_override("bold_font_size", 12)
	content.add_child(_battle_damage_label)

	content.add_child(HSeparator.new())

	# ---- 捕捉计算 ----
	var ch := HBoxContainer.new()
	ch.add_child(_label("捕捉计算", 14, C_GOLD))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(csp)
	ch.add_child(_label("Cmd_handleballthrow · 守方物种 / 等级 / HP% / 状态", 11, C_DIM))
	content.add_child(ch)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	crow.add_child(_label("精灵球", 11, C_DIM))
	_battle_ball_option = _battle_make_option(150)
	for pair in BattleCalc.BALLS:
		var bd: Array = pair as Array
		_battle_ball_option.add_item("%s（%s）" % [str(bd[1]), str(bd[2])])
	_battle_ball_option.select(_battle_ball_index(str(_battle_state.get("ball", "POKE_BALL"))))
	_battle_ball_option.item_selected.connect(_on_battle_ball_selected)
	crow.add_child(_battle_ball_option)
	crow.add_child(_label("回合数", 11, C_DIM))
	_battle_turns_spin = _calc_make_spin(1, 100, int(_battle_state.get("turns", 1)))
	_battle_turns_spin.custom_minimum_size = Vector2(54, 26)
	_battle_turns_spin.tooltip_text = "计时球倍率 = min(回合数 + 10, 40) / 10"
	_battle_turns_spin.value_changed.connect(_on_battle_spin_changed.bind("turns"))
	crow.add_child(_battle_turns_spin)
	_battle_underwater_check = _battle_make_check("水下（潜水球）", "在地图类型为水下时潜水球倍率为 3.5", bool(_battle_state.get("underwater", false)))
	_battle_underwater_check.toggled.connect(_on_battle_toggle.bind("underwater"))
	crow.add_child(_battle_underwater_check)
	_battle_caught_check = _battle_make_check("已捕获过（重复球）", "图鉴已登记该物种时重复球倍率为 3.0", bool(_battle_state.get("caught_before", false)))
	_battle_caught_check.toggled.connect(_on_battle_toggle.bind("caught_before"))
	crow.add_child(_battle_caught_check)
	content.add_child(crow)
	_battle_capture_label = RichTextLabel.new()
	_battle_capture_label.bbcode_enabled = true
	_battle_capture_label.fit_content = true
	_battle_capture_label.scroll_active = false
	_battle_capture_label.selection_enabled = true
	_battle_capture_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_capture_label.add_theme_color_override("default_color", C_TEXT)
	_battle_capture_label.add_theme_font_size_override("normal_font_size", 12)
	_battle_capture_label.add_theme_font_size_override("bold_font_size", 12)
	content.add_child(_battle_capture_label)

	content.add_child(HSeparator.new())

	# ---- 经验计算 ----
	var eh := HBoxContainer.new()
	eh.add_child(_label("经验 / 升级计算", 14, C_GOLD))
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eh.add_child(esp)
	eh.add_child(_label("Cmd_getexp · 击败方=守方，获得方=攻方", 11, C_DIM))
	content.add_child(eh)
	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 10)
	erow.add_child(_label("参战数量", 11, C_DIM))
	_battle_participants_spin = _calc_make_spin(1, 6, int(_battle_state.get("participants", 1)))
	_battle_participants_spin.custom_minimum_size = Vector2(54, 26)
	_battle_participants_spin.tooltip_text = "参战宝可梦数量（平分基础经验）"
	_battle_participants_spin.value_changed.connect(_on_battle_spin_changed.bind("participants"))
	erow.add_child(_battle_participants_spin)
	_battle_trainer_check = _battle_make_check("训练家战 ×1.5", "训练家对战中获得的经验 ×1.5", bool(_battle_state.get("trainer", false)))
	_battle_trainer_check.toggled.connect(_on_battle_toggle.bind("trainer"))
	erow.add_child(_battle_trainer_check)
	_battle_lucky_check = _battle_make_check("幸运蛋 ×1.5", "持有幸运蛋的宝可梦获得经验 ×1.5", bool(_battle_state.get("lucky_egg", false)))
	_battle_lucky_check.toggled.connect(_on_battle_toggle.bind("lucky_egg"))
	erow.add_child(_battle_lucky_check)
	_battle_traded_check = _battle_make_check("交换 ×1.5", "交换得到的宝可梦获得经验 ×1.5", bool(_battle_state.get("traded", false)))
	_battle_traded_check.toggled.connect(_on_battle_toggle.bind("traded"))
	erow.add_child(_battle_traded_check)
	content.add_child(erow)
	_battle_exp_label = RichTextLabel.new()
	_battle_exp_label.bbcode_enabled = true
	_battle_exp_label.fit_content = true
	_battle_exp_label.scroll_active = false
	_battle_exp_label.selection_enabled = true
	_battle_exp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_exp_label.add_theme_color_override("default_color", C_TEXT)
	_battle_exp_label.add_theme_font_size_override("normal_font_size", 12)
	_battle_exp_label.add_theme_font_size_override("bold_font_size", 12)
	content.add_child(_battle_exp_label)

	var footer := _label("伤害、属性相性顺序、命中判定、捕捉摇晃与经验曲线均对齐 pokeemerald 源码；已计入携带道具（BattleItems：310 项道具数据库、70 项携带效果 / 属性增强 / 光粉 / 焦点镜等），第三世代徽章不影响对战数值。模拟结果仅作参考。", 11, C_DIM)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(footer)
	return content

func _build_battle_body() -> VBoxContainer:
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel := _panel(C_PANEL, C_BORDER, 10)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)
	var head := HBoxContainer.new()
	head.add_child(_label("战斗计算", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_label("第三世代绿宝石规则 · 能力值按 31 个体 / 0 努力 / 所选性格计算", 11, C_DIM))
	vb.add_child(head)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	sc.add_child(_battle_build_body_content())
	return body

func _battle_mon_dict(side: String, species_key: String) -> Dictionary:
	var is_atk := side == "attacker"
	var prefix := "atk" if is_atk else "def"
	var stages_v = _battle_state.get(prefix + "_stages", {})
	var stages: Dictionary = (stages_v as Dictionary).duplicate() if stages_v is Dictionary else _battle_default_stages()
	return {
		"species": species_key,
		"level": int(_battle_state.get(prefix + "_level", 50)),
		"nature": str(_battle_state.get(prefix + "_nature", "HARDY")),
		"ability": str(_battle_state.get(prefix + "_ability", "")),
		"status": str(_battle_state.get(prefix + "_status", "none")),
		"hp_percent": float(_battle_state.get(prefix + "_hp", 100)),
		"stages": stages,
		"item": str(_battle_state.get(prefix + "_item", "NONE")),
	}

func _refresh_battle() -> void:
	if _battle_body == null or _battle_state.is_empty():
		return
	var atk_key := str(_battle_state.get("atk_species", ""))
	var def_key := str(_battle_state.get("def_species", ""))
	if not _species_index.has(atk_key) or not _species_index.has(def_key):
		return
	var atk_rec: Dictionary = _species_index[atk_key] as Dictionary
	var def_rec: Dictionary = _species_index[def_key] as Dictionary
	var atk_mon := _battle_mon_dict("attacker", atk_key)
	var def_mon := _battle_mon_dict("defender", def_key)
	var move_key := str(_battle_state.get("move", ""))
	var move: Dictionary = _moves_data.get(move_key, {}) as Dictionary
	var dmg_opts := {
		"weather": str(_battle_state.get("weather", "none")),
		"reflect": bool(_battle_state.get("reflect", false)),
		"light_screen": bool(_battle_state.get("light_screen", false)),
		"doubles": bool(_battle_state.get("doubles", false)),
	}
	_battle_damage_result = BattleCalc.calculate_damage(atk_rec, atk_mon, def_rec, def_mon, move, dmg_opts, _type_chart)
	_battle_capture_result = BattleCalc.capture(def_rec, def_mon, {
		"ball": str(_battle_state.get("ball", "POKE_BALL")),
		"turns": int(_battle_state.get("turns", 1)),
		"underwater": bool(_battle_state.get("underwater", false)),
		"caught_before": bool(_battle_state.get("caught_before", false)),
	})
	_battle_exp_result = BattleCalc.exp_summary(def_rec, int(_battle_state.get("def_level", 50)), atk_rec, int(_battle_state.get("atk_level", 50)), {
		"participants": int(_battle_state.get("participants", 1)),
		"trainer": bool(_battle_state.get("trainer", false)),
		"lucky_egg": bool(_battle_state.get("lucky_egg", false)),
		"traded": bool(_battle_state.get("traded", false)),
	})
	_battle_render_damage(_battle_damage_result)
	_battle_render_capture(_battle_capture_result)
	_battle_render_exp(_battle_exp_result)

func _battle_mult_text(m: float) -> String:
	if m <= 0.0:
		return "×0（无效）"
	if absf(m - round(m)) < 0.01:
		return "×%d" % int(round(m))
	return "×%s" % str(m)

func _battle_render_damage(res: Dictionary) -> void:
	if _battle_damage_label == null:
		return
	if not bool(res.get("ok", false)):
		_battle_damage_label.text = "[color=#ff7b72]%s[/color]" % _bb_escape(str(res.get("reason", "无法计算")))
		return
	var atk_key := str(_battle_state.get("atk_species", ""))
	var def_key := str(_battle_state.get("def_species", ""))
	var atk_rec: Dictionary = _species_index.get(atk_key, {}) as Dictionary
	var def_rec: Dictionary = _species_index.get(def_key, {}) as Dictionary
	var mv_key := str(res.get("move_id", ""))
	var mv: Dictionary = _moves_data.get(mv_key, {}) as Dictionary
	var lines: Array[String] = []
	var cls := str(DAMAGE_CLASS_CN.get(str(res.get("damage_class", "")), str(res.get("damage_class", ""))))
	var acc_base := int(mv.get("accuracy", 0))
	lines.append("招式　[color=#e8eef7]%s[/color]　%s · %s · 威力 %s · 命中 %s" % [
		_bb_escape(str(res.get("move_name", mv_key))), _type_tag(str(res.get("type", ""))), cls,
		str(int(res.get("base_power", 0))) if int(res.get("base_power", 0)) > 0 else "—",
		str(acc_base) if acc_base > 0 else "必中"])
	var atk_inf: Dictionary = res.get("attacker", {}) as Dictionary
	var def_inf: Dictionary = res.get("defender", {}) as Dictionary
	var st_a: Dictionary = atk_inf.get("stats", {}) as Dictionary
	var st_d: Dictionary = def_inf.get("stats", {}) as Dictionary
	var atk_item_id := BattleItems.mon_item(atk_inf)
	var def_item_id := BattleItems.mon_item(def_inf)
	var atk_item_txt := "" if atk_item_id == "NONE" else " · 道具 %s" % _bb_escape(BattleItems.item_cn(atk_item_id))
	var def_item_txt := "" if def_item_id == "NONE" else " · 道具 %s" % _bb_escape(BattleItems.item_cn(def_item_id))
	lines.append("攻方　[color=#9fd4ff]%s[/color] Lv%d %s · 特性 %s%s · HP %d/%d · 攻 %d · 防 %d · 特攻 %d · 特防 %d" % [
		_bb_escape(str(atk_rec.get("name", atk_key))), int(_battle_state.get("atk_level", 50)),
		_bb_escape(BreedingCalc.nature_display(str(_battle_state.get("atk_nature", "HARDY")))),
		_bb_escape(str(atk_inf.get("ability", ""))), atk_item_txt, int(atk_inf.get("hp", 0)), int(atk_inf.get("max_hp", 0)),
		int(st_a.get("attack", 0)), int(st_a.get("defense", 0)), int(st_a.get("sp_attack", 0)), int(st_a.get("sp_defense", 0))])
	lines.append("守方　[color=#9fd4ff]%s[/color] Lv%d %s · 特性 %s%s · HP %d/%d · 防 %d · 特防 %d" % [
		_bb_escape(str(def_rec.get("name", def_key))), int(_battle_state.get("def_level", 50)),
		_bb_escape(BreedingCalc.nature_display(str(_battle_state.get("def_nature", "HARDY")))),
		_bb_escape(str(def_inf.get("ability", ""))), def_item_txt, int(def_inf.get("hp", 0)), int(def_inf.get("max_hp", 0)),
		int(st_d.get("defense", 0)), int(st_d.get("sp_defense", 0))])
	var acc_info: Dictionary = res.get("accuracy", {}) as Dictionary
	var acc_txt := ""
	if bool(acc_info.get("always_hit", false)):
		acc_txt = "[color=#7fd1a0]必中[/color]（%s）" % _bb_escape(str(acc_info.get("note", "招式必定命中")))
	else:
		acc_txt = "[color=#f2c14e]%d%%[/color]（招式命中 %d，经命中 / 闪避等级修正）" % [int(acc_info.get("percent", 0)), int(acc_info.get("base", 0))]
		var acc_note := str(acc_info.get("note", ""))
		if acc_note != "":
			acc_txt += "　[color=#8a9bb3]%s[/color]" % _bb_escape(acc_note)
	if not bool(res.get("is_damage_move", false)):
		lines.append("伤害　[color=#8a9bb3]变化招式，不造成直接伤害[/color]")
		lines.append("效果　%s" % _bb_escape(str(mv.get("effect_desc", ""))))
		lines.append("命中　%s" % acc_txt)
		_battle_damage_label.text = "\n".join(lines)
		return
	if bool(res.get("immune", false)):
		lines.append("伤害　[color=#ff7b72]无效[/color]　%s" % _bb_escape(str(res.get("immune_reason", ""))))
		lines.append("命中　%s" % acc_txt)
		_battle_damage_label.text = "\n".join(lines)
		return
	var step_parts: Array[String] = []
	for s_v in res.get("type_steps", []):
		if s_v is Dictionary:
			var sd: Dictionary = s_v as Dictionary
			step_parts.append("%s %s" % [_type_cn(str(sd.get("type", ""))), _battle_mult_text(float(sd.get("multiplier", 1.0)))])
	var stab_val := float(res.get("stab", 1.0))
	var stab_txt := "STAB ×1.5" if stab_val > 1.0 else "STAB 无（非本系）"
	lines.append("构成　%s　属性相性 %s（%s）　随机 85–100%%　暴击 ×2" % [
		stab_txt, _battle_mult_text(float(res.get("effectiveness", 1.0))), " / ".join(step_parts)])
	var normal: Dictionary = res.get("normal", {}) as Dictionary
	lines.append("普通　[color=#f2c14e]%d – %d[/color]（平均 %.1f）　对 HP %d：可击倒 %d/16（%.1f%%）" % [
		int(normal.get("min", 0)), int(normal.get("max", 0)), float(normal.get("avg", 0.0)),
		int(normal.get("defender_hp", 0)), int(normal.get("ko_rolls", 0)), float(normal.get("ko_percent", 0.0))])
	var cinfo: Dictionary = res.get("crit", {}) as Dictionary
	var crit_rolls: Dictionary = res.get("crit_rolls", {}) as Dictionary
	if not bool(crit_rolls.get("possible", false)):
		lines.append("暴击　[color=#8a9bb3]无法暴击[/color]（%s）" % _bb_escape(str(cinfo.get("reason", ""))))
	else:
		lines.append("暴击　[color=#f2c14e]%d – %d[/color]（平均 %.1f）　对 HP %d：可击倒 %d/16（%.1f%%）" % [
			int(crit_rolls.get("min", 0)), int(crit_rolls.get("max", 0)), float(crit_rolls.get("avg", 0.0)),
			int(crit_rolls.get("defender_hp", 0)), int(crit_rolls.get("ko_rolls", 0)), float(crit_rolls.get("ko_percent", 0.0))])
		var denom := int(cinfo.get("denominator", 16))
		var crit_desc := "普通招式" if int(cinfo.get("stage", 0)) == 0 else "易击中要害招式"
		if int(cinfo.get("item_stage", 0)) > 0:
			crit_desc += " + 携带道具"
		lines.append("暴击率　1/%d（%s；暴击无视攻方下降 / 守方上升的能力等级）" % [denom, crit_desc])
	lines.append("命中　%s" % acc_txt)
	var notes: Array = res.get("notes", []) as Array
	if not notes.is_empty():
		var note_parts: Array[String] = []
		for n in notes:
			note_parts.append(_bb_escape(str(n)))
		lines.append("[color=#64758c]备注：%s[/color]" % " · ".join(note_parts))
	_battle_damage_label.text = "\n".join(lines)

func _battle_render_capture(res: Dictionary) -> void:
	if _battle_capture_label == null:
		return
	if not bool(res.get("ok", false)):
		_battle_capture_label.text = "[color=#ff7b72]%s[/color]" % _bb_escape(str(res.get("reason", "无法计算")))
		return
	var def_key := str(_battle_state.get("def_species", ""))
	var def_rec: Dictionary = _species_index.get(def_key, {}) as Dictionary
	var lines: Array[String] = []
	lines.append("目标　[color=#9fd4ff]%s[/color] Lv%d · HP %d/%d（%d%%）· 状态 %s · 捕获率 %d" % [
		_bb_escape(str(def_rec.get("name", def_key))), int(_battle_state.get("def_level", 50)),
		int(res.get("hp", 0)), int(res.get("max_hp", 0)),
		int(round(float(_battle_state.get("def_hp", 100)))), _bb_escape(str(res.get("status_cn", "无"))),
		int(res.get("catch_rate", 0))])
	var ball := str(res.get("ball", "POKE_BALL"))
	var mult := int(res.get("ball_multiplier", 10))
	var mult_txt := "必中" if ball == "MASTER_BALL" else "×%.1f（%d/10）" % [float(mult) / 10.0, mult]
	lines.append("球种　[color=#e8eef7]%s[/color] · 倍率 %s" % [_bb_escape(str(res.get("ball_name", ball))), mult_txt])
	var status := str(res.get("status", "none"))
	if ball != "MASTER_BALL":
		var st_mod := ""
		if status == "sleep" or status == "freeze":
			st_mod = "　状态（%s）×2" % str(res.get("status_cn", ""))
		elif status == "poison" or status == "burn" or status == "paralysis":
			st_mod = "　状态（%s）×1.5" % str(res.get("status_cn", ""))
		lines.append("判定值 a = ⌊%d × %d / 10⌋ × (3×%d − 2×%d) / (3×%d)%s = %d" % [
			int(res.get("catch_rate", 0)), mult, int(res.get("max_hp", 1)), int(res.get("hp", 1)),
			int(res.get("max_hp", 1)), st_mod, int(res.get("odds", 0))])
	if bool(res.get("guaranteed", false)):
		lines.append("结果　[color=#7fd1a0]必定捕获[/color]（%s）" % _bb_escape(str(res.get("note", ""))))
	else:
		lines.append("摇晃阈值 b = %d / 65535 · 单次摇晃成功率 %.2f%%" % [
			int(res.get("shake_threshold", 0)), float(res.get("shake_percent", 0.0))])
		lines.append("结果　捕获概率 [color=#f2c14e]%.2f%%[/color]（连续 4 次摇晃）· %s" % [
			float(res.get("catch_percent", 0.0)), _bb_escape(str(res.get("note", "")))])
	_battle_capture_label.text = "\n".join(lines)

func _battle_render_exp(res: Dictionary) -> void:
	if _battle_exp_label == null:
		return
	if not bool(res.get("ok", false)):
		_battle_exp_label.text = "[color=#ff7b72]无法计算[/color]"
		return
	var atk_key := str(_battle_state.get("atk_species", ""))
	var def_key := str(_battle_state.get("def_species", ""))
	var atk_rec: Dictionary = _species_index.get(atk_key, {}) as Dictionary
	var def_rec: Dictionary = _species_index.get(def_key, {}) as Dictionary
	var gain: Dictionary = res.get("gain", {}) as Dictionary
	var prog: Dictionary = res.get("progress", {}) as Dictionary
	var lines: Array[String] = []
	lines.append("击败　[color=#9fd4ff]%s[/color] Lv%d（基础经验 %d）" % [
		_bb_escape(str(def_rec.get("name", def_key))), int(gain.get("defeated_level", 50)), int(gain.get("base_yield", 0))])
	for s_v in gain.get("steps", []):
		lines.append("[color=#c9d6e6]· %s[/color]" % _bb_escape(str(s_v)))
	var growth_cn := str(res.get("growth_cn", ""))
	if bool(res.get("max_level", false)):
		lines.append("获得　[color=#8a9bb3]获得方已满级（Lv100），不获得经验[/color]")
	else:
		lines.append("获得　[color=#f2c14e]%d[/color] 经验 → %s（%s 成长曲线）" % [
			int(gain.get("gain", 0)), _bb_escape(str(atk_rec.get("name", atk_key))), _bb_escape(growth_cn)])
		var lv_b := int(prog.get("level_before", 1))
		var lv_a := int(prog.get("level_after", 1))
		var exp_a := int(prog.get("exp_after_in_level", 0))
		var next_exp := int(prog.get("next_level_exp", 0))
		if bool(prog.get("cap_reached", false)):
			lines.append("等级　[color=#7fd1a0]Lv100[/color]（累计经验 %s）" % _fmt_commas(int(res.get("level_100_exp", 0))))
		elif lv_a > lv_b:
			lines.append("升级　[color=#7fd1a0]Lv%d → Lv%d[/color]（+%d）　当前 Lv%d %d / %d，距 Lv%d 还需 %d" % [
				lv_b, lv_a, lv_a - lv_b, lv_a, exp_a, next_exp, lv_a + 1, maxi(next_exp - exp_a, 0)])
		else:
			var before_next := BattleCalc.exp_for_level(str(res.get("growth_rate", "medium_fast")), lv_b + 1) - BattleCalc.exp_for_level(str(res.get("growth_rate", "medium_fast")), lv_b)
			var exp_b := int(prog.get("exp_before_in_level", 0))
			lines.append("等级　Lv%d %d / %d → Lv%d %d / %d，距 Lv%d 还需 %d" % [
				lv_b, exp_b, before_next, lv_a, exp_a, next_exp, lv_a + 1, maxi(next_exp - exp_a, 0)])
	lines.append("[color=#64758c]成长曲线　Lv50 = %s · Lv100 = %s[/color]" % [
		_fmt_commas(int(res.get("level_50_exp", 0))), _fmt_commas(int(res.get("level_100_exp", 0)))])
	_battle_exp_label.text = "\n".join(lines)

func _battle_update_move_info() -> void:
	if _battle_move_info == null:
		return
	var key := str(_battle_state.get("move", ""))
	var mv: Dictionary = _moves_data.get(key, {}) as Dictionary
	if mv.is_empty():
		_battle_move_info.text = "未选择招式"
		return
	var acc_v := int(mv.get("accuracy", 0))
	var acc_txt := str(acc_v) if acc_v > 0 else "必中"
	var cls := str(DAMAGE_CLASS_CN.get(str(mv.get("damage_class", "")), str(mv.get("damage_class", ""))))
	var power_v := int(mv.get("power", 0))
	_battle_move_info.text = "%s · %s · %s · 威力 %s · 命中 %s · PP %d · 优先度 %d · 目标：%s · %s" % [
		str(mv.get("name", key)), _type_cn(str(mv.get("type", ""))), cls,
		str(power_v) if power_v > 0 else "—", acc_txt, int(mv.get("pp", 0)), int(mv.get("priority", 0)),
		str(mv.get("target_name", mv.get("target", ""))), str(mv.get("effect_desc", ""))]

func _battle_move_hay(key: String, mv: Dictionary) -> String:
	var parts: Array[String] = [
		key, str(mv.get("name", "")), str(mv.get("type", "")), _type_cn(str(mv.get("type", ""))),
		str(mv.get("damage_class", "")), str(DAMAGE_CLASS_CN.get(str(mv.get("damage_class", "")), "")),
		str(mv.get("effect_desc", "")), str(mv.get("description", "")),
	]
	return " ".join(parts).to_lower()

func _battle_rebuild_move_options(preferred: String = "") -> void:
	if _battle_move_option == null:
		return
	var query := str(_battle_state.get("move_query", "")).strip_edges().to_lower()
	var keys: Array[String] = []
	for k_v in _moves_data.keys():
		var k := str(k_v)
		if k == "NONE":
			continue
		var mv: Dictionary = _moves_data[k] as Dictionary
		if query == "" or _battle_move_hay(k, mv).contains(query):
			keys.append(k)
	keys.sort()
	_battle_filtered_moves = keys
	_battle_move_option.clear()
	for k2 in keys:
		var mv2: Dictionary = _moves_data[k2] as Dictionary
		var power := int(mv2.get("power", 0))
		var p_txt := str(power) if power > 0 else "—"
		var cls := str(DAMAGE_CLASS_CN.get(str(mv2.get("damage_class", "")), str(mv2.get("damage_class", ""))))
		_battle_move_option.add_item("%s · %s · %s · %s" % [
			str(mv2.get("name", k2)), _type_cn(str(mv2.get("type", ""))), cls, p_txt])
	var current := str(_battle_state.get("move", ""))
	var target := ""
	if preferred != "" and keys.has(preferred):
		target = preferred
	elif keys.has(current):
		target = current
	elif not keys.is_empty():
		target = keys[0]
	if target == "":
		_battle_move_option.select(-1)
		return
	_battle_move_option.select(keys.find(target))
	if target != current:
		_battle_state["move"] = target
	_battle_update_move_info()

func _on_battle_move_search_changed(text: String) -> void:
	_battle_state["move_query"] = text
	_battle_rebuild_move_options()
	_battle_update_move_info()
	_refresh_battle()

func _on_battle_move_selected(index: int) -> void:
	if index < 0 or index >= _battle_filtered_moves.size():
		return
	_battle_state["move"] = _battle_filtered_moves[index]
	_battle_update_move_info()
	_refresh_battle()

func set_battle_move_search(text: String) -> void:
	if _battle_move_search == null:
		return
	_battle_move_search.set_block_signals(true)
	_battle_move_search.text = text
	_battle_move_search.set_block_signals(false)
	_on_battle_move_search_changed(text)

func select_battle_move(key: String) -> bool:
	if _battle_move_option == null or key == "NONE" or not _moves_data.has(key):
		return false
	var q := str(_battle_state.get("move_query", "")).strip_edges().to_lower()
	if q != "":
		var mv: Dictionary = _moves_data[key] as Dictionary
		if not _battle_move_hay(key, mv).contains(q):
			if _battle_move_search != null:
				_battle_move_search.set_block_signals(true)
				_battle_move_search.text = ""
				_battle_move_search.set_block_signals(false)
			_battle_state["move_query"] = ""
	_battle_state["move"] = key
	_battle_rebuild_move_options(key)
	_battle_update_move_info()
	_refresh_battle()
	return true

func _on_battle_species_selected(index: int, side: String) -> void:
	if index < 0 or index >= _species_entries.size():
		return
	var key := str((_species_entries[index] as Dictionary).get("key", ""))
	var is_atk := side == "attacker"
	var prev_ab := str(_battle_state.get("atk_ability" if is_atk else "def_ability", ""))
	_battle_state["atk_species" if is_atk else "def_species"] = key
	_battle_fill_ability(side, key, prev_ab)
	_battle_commit_side(side)

func _on_battle_side_value_changed(_value: float, side: String) -> void:
	_battle_commit_side(side)

func _on_battle_side_option_changed(_index: int, side: String) -> void:
	_battle_commit_side(side)

func _battle_commit_side(side: String) -> void:
	var is_atk := side == "attacker"
	var prefix := "atk" if is_atk else "def"
	var sp_ob: OptionButton = _battle_atk_species if is_atk else _battle_def_species
	var lv_spin: SpinBox = _battle_atk_level if is_atk else _battle_def_level
	var nat_ob: OptionButton = _battle_atk_nature if is_atk else _battle_def_nature
	var ab_ob: OptionButton = _battle_atk_ability if is_atk else _battle_def_ability
	var st_ob: OptionButton = _battle_atk_status if is_atk else _battle_def_status
	var hp_spin: SpinBox = _battle_atk_hp if is_atk else _battle_def_hp
	var item_ob: OptionButton = _battle_atk_item if is_atk else _battle_def_item
	var stage_spins: Dictionary = _battle_atk_stage_spins if is_atk else _battle_def_stage_spins
	if sp_ob == null or sp_ob.selected < 0 or sp_ob.selected >= _species_entries.size():
		return
	_battle_state[prefix + "_species"] = str((_species_entries[sp_ob.selected] as Dictionary).get("key", ""))
	_battle_state[prefix + "_level"] = int(lv_spin.value)
	var nat_idx := clampi(nat_ob.selected, 0, BreedingCalc.NATURES.size() - 1)
	_battle_state[prefix + "_nature"] = str((BreedingCalc.NATURES[nat_idx] as Dictionary).get("name", "HARDY"))
	var ab_idx := ab_ob.selected
	_battle_state[prefix + "_ability"] = str(ab_ob.get_item_text(ab_idx)) if ab_idx >= 0 else "NONE"
	var st_idx := clampi(st_ob.selected, 0, BattleCalc.STATUSES.size() - 1)
	_battle_state[prefix + "_status"] = str((BattleCalc.STATUSES[st_idx] as Array)[0])
	_battle_state[prefix + "_hp"] = int(hp_spin.value)
	if item_ob != null and item_ob.selected >= 0 and item_ob.selected < BattleItems.UI_ITEMS.size():
		_battle_state[prefix + "_item"] = str(BattleItems.UI_ITEMS[item_ob.selected])
	var stages := {}
	for k in BattleCalc.STAGE_KEYS:
		var sk := str(k)
		if stage_spins.has(sk):
			stages[sk] = int((stage_spins[sk] as SpinBox).value)
		else:
			stages[sk] = 0
	_battle_state[prefix + "_stages"] = stages
	_refresh_battle()

func _on_battle_weather_selected(index: int) -> void:
	if index < 0 or index >= BattleCalc.WEATHERS.size():
		return
	_battle_state["weather"] = str((BattleCalc.WEATHERS[index] as Array)[0])
	_refresh_battle()

func _on_battle_toggle(on: bool, key: String) -> void:
	_battle_state[key] = on
	_refresh_battle()

func _on_battle_spin_changed(value: float, key: String) -> void:
	_battle_state[key] = int(value)
	_refresh_battle()

func _on_battle_ball_selected(index: int) -> void:
	if index < 0 or index >= BattleCalc.BALLS.size():
		return
	_battle_state["ball"] = str((BattleCalc.BALLS[index] as Array)[0])
	_refresh_battle()

func select_battle_species(side: String, key: String) -> bool:
	if _battle_body == null or not _species_index.has(key):
		return false
	var s := side.to_lower()
	if s == "atk":
		s = "attacker"
	elif s == "def":
		s = "defender"
	if s != "attacker" and s != "defender":
		return false
	var idx := _battle_species_index(key)
	var ob: OptionButton = _battle_atk_species if s == "attacker" else _battle_def_species
	if ob == null or idx < 0:
		return false
	ob.select(idx)
	_on_battle_species_selected(idx, s)
	return true

func _battle_select_option_text(ob: OptionButton, text: String) -> bool:
	if ob == null:
		return false
	for i in ob.item_count:
		if ob.get_item_text(i) == text:
			ob.select(i)
			return true
	return false

func _battle_set_spin(sp: SpinBox, value: int) -> void:
	if sp == null:
		return
	sp.set_block_signals(true)
	sp.value = clampi(value, int(sp.min_value), int(sp.max_value))
	sp.set_block_signals(false)

func _battle_set_check(cb: CheckButton, on: bool) -> void:
	if cb == null:
		return
	cb.set_block_signals(true)
	cb.button_pressed = on
	cb.set_block_signals(false)

func set_battle_levels(atk_level: int, def_level: int) -> void:
	_battle_state["atk_level"] = clampi(atk_level, 1, 100)
	_battle_state["def_level"] = clampi(def_level, 1, 100)
	_battle_set_spin(_battle_atk_level, int(_battle_state["atk_level"]))
	_battle_set_spin(_battle_def_level, int(_battle_state["def_level"]))
	_refresh_battle()

func set_battle_natures(atk_nature: String, def_nature: String) -> bool:
	var ai := _battle_nature_index(atk_nature)
	var di := _battle_nature_index(def_nature)
	if _battle_atk_nature == null or _battle_def_nature == null:
		return false
	_battle_atk_nature.select(ai)
	_battle_def_nature.select(di)
	_battle_state["atk_nature"] = str((BreedingCalc.NATURES[ai] as Dictionary).get("name", "HARDY"))
	_battle_state["def_nature"] = str((BreedingCalc.NATURES[di] as Dictionary).get("name", "HARDY"))
	_refresh_battle()
	return true

func set_battle_abilities(atk_ability: String, def_ability: String) -> bool:
	var a := atk_ability.to_upper()
	var d := def_ability.to_upper()
	if not _battle_has_option_text(_battle_atk_ability, a) or not _battle_has_option_text(_battle_def_ability, d):
		return false
	_battle_select_option_text(_battle_atk_ability, a)
	_battle_select_option_text(_battle_def_ability, d)
	_battle_state["atk_ability"] = a
	_battle_state["def_ability"] = d
	_refresh_battle()
	return true

func _battle_has_option_text(ob: OptionButton, text: String) -> bool:
	if ob == null:
		return false
	for i in ob.item_count:
		if ob.get_item_text(i) == text:
			return true
	return false

func set_battle_statuses(atk_status: String, def_status: String) -> bool:
	var a := BattleCalc.normalize_status(atk_status)
	var d := BattleCalc.normalize_status(def_status)
	if _battle_atk_status == null or _battle_def_status == null:
		return false
	_battle_atk_status.select(_battle_status_index(a))
	_battle_def_status.select(_battle_status_index(d))
	_battle_state["atk_status"] = a
	_battle_state["def_status"] = d
	_refresh_battle()
	return true

func set_battle_items(atk_item: String, def_item: String) -> bool:
	if not BattleItems.is_supported(atk_item) or not BattleItems.is_supported(def_item):
		return false
	var a := BattleItems.normalize_item(atk_item)
	var d := BattleItems.normalize_item(def_item)
	_battle_state["atk_item"] = a
	_battle_state["def_item"] = d
	if _battle_atk_item != null:
		_battle_atk_item.select(_battle_item_index(a))
	if _battle_def_item != null:
		_battle_def_item.select(_battle_item_index(d))
	_refresh_battle()
	return true

func set_battle_hp_percent(atk_pct: int, def_pct: int) -> void:
	_battle_state["atk_hp"] = clampi(atk_pct, 1, 100)
	_battle_state["def_hp"] = clampi(def_pct, 1, 100)
	_battle_set_spin(_battle_atk_hp, int(_battle_state["atk_hp"]))
	_battle_set_spin(_battle_def_hp, int(_battle_state["def_hp"]))
	_refresh_battle()

func set_battle_stages(atk_stages: Dictionary, def_stages: Dictionary) -> void:
	var a: Dictionary = _battle_state.get("atk_stages", _battle_default_stages()) as Dictionary
	var d: Dictionary = _battle_state.get("def_stages", _battle_default_stages()) as Dictionary
	for k in BattleCalc.STAGE_KEYS:
		var sk := str(k)
		if atk_stages.has(sk):
			a[sk] = clampi(int(atk_stages[sk]), -6, 6)
			if _battle_atk_stage_spins.has(sk):
				_battle_set_spin(_battle_atk_stage_spins[sk] as SpinBox, int(a[sk]))
		if def_stages.has(sk):
			d[sk] = clampi(int(def_stages[sk]), -6, 6)
			if _battle_def_stage_spins.has(sk):
				_battle_set_spin(_battle_def_stage_spins[sk] as SpinBox, int(d[sk]))
	_battle_state["atk_stages"] = a
	_battle_state["def_stages"] = d
	_refresh_battle()

func set_battle_options(opts: Dictionary) -> void:
	if opts.has("weather"):
		var w := str(opts["weather"])
		_battle_state["weather"] = w
		if _battle_weather_option != null:
			_battle_weather_option.select(_battle_weather_index(w))
	if opts.has("reflect"):
		_battle_state["reflect"] = bool(opts["reflect"])
		_battle_set_check(_battle_reflect_check, bool(opts["reflect"]))
	if opts.has("light_screen"):
		_battle_state["light_screen"] = bool(opts["light_screen"])
		_battle_set_check(_battle_light_screen_check, bool(opts["light_screen"]))
	if opts.has("doubles"):
		_battle_state["doubles"] = bool(opts["doubles"])
		_battle_set_check(_battle_doubles_check, bool(opts["doubles"]))
	_refresh_battle()

func set_capture_options(opts: Dictionary) -> void:
	if opts.has("ball"):
		var b := str(opts["ball"]).to_upper()
		_battle_state["ball"] = b
		if _battle_ball_option != null:
			_battle_ball_option.select(_battle_ball_index(b))
	if opts.has("turns"):
		_battle_state["turns"] = clampi(int(opts["turns"]), 1, 100)
		_battle_set_spin(_battle_turns_spin, int(_battle_state["turns"]))
	if opts.has("underwater"):
		_battle_state["underwater"] = bool(opts["underwater"])
		_battle_set_check(_battle_underwater_check, bool(opts["underwater"]))
	if opts.has("caught_before"):
		_battle_state["caught_before"] = bool(opts["caught_before"])
		_battle_set_check(_battle_caught_check, bool(opts["caught_before"]))
	_refresh_battle()

func set_exp_options(opts: Dictionary) -> void:
	if opts.has("participants"):
		_battle_state["participants"] = clampi(int(opts["participants"]), 1, 6)
		_battle_set_spin(_battle_participants_spin, int(_battle_state["participants"]))
	if opts.has("trainer"):
		_battle_state["trainer"] = bool(opts["trainer"])
		_battle_set_check(_battle_trainer_check, bool(opts["trainer"]))
	if opts.has("lucky_egg"):
		_battle_state["lucky_egg"] = bool(opts["lucky_egg"])
		_battle_set_check(_battle_lucky_check, bool(opts["lucky_egg"]))
	if opts.has("traded"):
		_battle_state["traded"] = bool(opts["traded"])
		_battle_set_check(_battle_traded_check, bool(opts["traded"]))
	_refresh_battle()

func get_battle_damage_result() -> Dictionary:
	return _battle_damage_result

func get_battle_capture_result() -> Dictionary:
	return _battle_capture_result

func get_battle_exp_result() -> Dictionary:
	return _battle_exp_result

# ---------------------------------------------------------------------------
# 对战模拟器
# ---------------------------------------------------------------------------

func _sim_normalize_side(side: String) -> String:
	var s := side.strip_edges().to_lower()
	if s == "a" or s == "attacker" or s == "atk":
		return "a"
	if s == "b" or s == "defender" or s == "def":
		return "b"
	return ""

func _ensure_sim_setup() -> void:
	if not _sim_setup.is_empty():
		return
	var a_key := "CHARMANDER" if _species_index.has("CHARMANDER") else ""
	var b_key := "BULBASAUR" if _species_index.has("BULBASAUR") else ""
	if a_key == "" and not _species_entries.is_empty():
		a_key = str((_species_entries[0] as Dictionary).get("key", ""))
	if b_key == "" and not _species_entries.is_empty():
		b_key = str((_species_entries[0] as Dictionary).get("key", ""))
	_sim_setup = {
		"species_a": a_key, "species_b": b_key,
		"level_a": 50, "level_b": 50,
		"query_a": "", "query_b": "",
		"moves_a": [], "moves_b": [],
		"item_a": "NONE", "item_b": "NONE",
		"seed": 7,
	}

func _sim_build_side(side: String) -> VBoxContainer:
	var is_a := side == "a"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	var head := HBoxContainer.new()
	head.add_child(_label("我方（出招方）" if is_a else "敌方（AI）", 13, C_GOLD if is_a else C_ACCENT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_label("a" if is_a else "b", 10, C_DIM))
	box.add_child(head)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	row1.add_child(_label("物种", 11, C_DIM))
	var search := LineEdit.new()
	search.placeholder_text = "搜索物种…"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(96, 26)
	search.add_theme_font_size_override("font_size", 11)
	search.text_changed.connect(_sim_on_species_search_changed.bind(side))
	row1.add_child(search)
	_sim_species_search[side] = search
	var ob := _battle_make_option(210)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(_sim_on_species_selected.bind(side))
	row1.add_child(ob)
	_sim_species_option[side] = ob
	box.add_child(row1)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	row2.add_child(_label("等级", 11, C_DIM))
	var lv := _calc_make_spin(1, 100, int(_sim_setup.get("level_" + side, 50)))
	lv.custom_minimum_size = Vector2(58, 26)
	lv.value_changed.connect(_sim_on_level_changed.bind(side))
	row2.add_child(lv)
	_sim_level_spin[side] = lv
	row2.add_child(_label("道具", 11, C_DIM))
	var item_ob := _battle_make_option(150)
	item_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for iid in BattleItems.UI_ITEMS:
		item_ob.add_item(BattleItems.option_text(str(iid)))
	var item_key := str(_sim_setup.get("item_" + side, "NONE"))
	item_ob.select(maxi(_battle_item_index(item_key), 0))
	item_ob.tooltip_text = "携带道具：全部 310 项可选（70 项携带效果：剩饭 / 树果 / 专爱头巾 / 先制之爪 / 白色药草…）"
	item_ob.item_selected.connect(_sim_on_item_selected.bind(side))
	row2.add_child(item_ob)
	_sim_item_option[side] = item_ob
	box.add_child(row2)
	var mv := _label("", 10, C_MUTED)
	mv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.custom_minimum_size = Vector2(340, 0)
	box.add_child(mv)
	_sim_moves_preview[side] = mv
	return box

func _sim_build_left() -> PanelContainer:
	var panel := _panel(C_PANEL_ALT, C_BORDER, 8, 10, 10)
	panel.custom_minimum_size = Vector2(392, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	vb.add_child(_sim_build_side("a"))
	vb.add_child(HSeparator.new())
	vb.add_child(_sim_build_side("b"))
	vb.add_child(HSeparator.new())
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	r1.add_child(_label("随机种子", 11, C_DIM))
	_sim_seed_spin = _calc_make_spin(1, 999999, int(_sim_setup.get("seed", 7)))
	_sim_seed_spin.custom_minimum_size = Vector2(84, 26)
	_sim_seed_spin.tooltip_text = "相同种子下命中 / 暴击 / 随机伤害 / AI 选择可复现"
	r1.add_child(_sim_seed_spin)
	_sim_btn_start = Button.new()
	_sim_btn_start.text = "开始新对战"
	_sim_btn_start.focus_mode = Control.FOCUS_NONE
	_sim_btn_start.add_theme_font_size_override("font_size", 12)
	_sim_btn_start.pressed.connect(_on_sim_start_pressed)
	r1.add_child(_sim_btn_start)
	vb.add_child(r1)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	r2.add_child(_label("我方招式", 11, C_DIM))
	_sim_my_move_option = _battle_make_option(260)
	_sim_my_move_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(_sim_my_move_option)
	vb.add_child(r2)
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 6)
	_sim_btn_turn = Button.new()
	_sim_btn_turn.text = "执行一回合"
	_sim_btn_turn.focus_mode = Control.FOCUS_NONE
	_sim_btn_turn.add_theme_font_size_override("font_size", 12)
	_sim_btn_turn.pressed.connect(_on_sim_turn_pressed)
	r3.add_child(_sim_btn_turn)
	_sim_btn_auto = Button.new()
	_sim_btn_auto.text = "自动打完（上限 60 回合）"
	_sim_btn_auto.focus_mode = Control.FOCUS_NONE
	_sim_btn_auto.add_theme_font_size_override("font_size", 12)
	_sim_btn_auto.pressed.connect(_on_sim_auto_pressed)
	r3.add_child(_sim_btn_auto)
	vb.add_child(r3)
	var hint := _label("默认招式取升级表最后 4 招 · 31 个体 0 努力；出招顺序：先制 → 先制之爪 → 速度（麻痹降为 1/4）→ 同速随机。", 10, C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)
	vb.add_child(HSeparator.new())
	vb.add_child(_label("状态与回合末结算", 12, C_GOLD))
	var rules := _label("灼伤 / 中毒：每回合 1/8 最大 HP；剧毒：1/16 起逐回合递增\n麻痹：25% 无法行动，速度 1/4；睡眠：2–5 回合；冰冻：每回合 20% 解冻\n寄生种子：吸取 1/8 并回复对方；束缚：每回合 1/16；沙暴 / 冰雹：1/16\n反射壁 / 光墙：物理 / 特殊伤害减半，持续 5 回合（暴击无视）\n携带道具：全部 70 项原版携带效果生效（剩饭 / 贝壳之铃 / 专爱头巾 / 力量护腕 / 幸运蛋 / 苹野果 / 43 种树果…）", 10, C_DIM)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules.custom_minimum_size = Vector2(340, 0)
	vb.add_child(rules)
	return panel

func _sim_build_right() -> VBoxContainer:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	var status_panel := _panel(C_PANEL_ALT, C_BORDER, 8, 10, 8)
	_sim_status_label = RichTextLabel.new()
	_sim_status_label.bbcode_enabled = true
	_sim_status_label.fit_content = true
	_sim_status_label.scroll_active = false
	_sim_status_label.selection_enabled = true
	_sim_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim_status_label.add_theme_color_override("default_color", C_TEXT)
	_sim_status_label.add_theme_font_size_override("normal_font_size", 12)
	_sim_status_label.add_theme_font_size_override("bold_font_size", 12)
	status_panel.add_child(_sim_status_label)
	right.add_child(status_panel)
	var log_panel := _panel(C_PANEL_ALT, C_BORDER, 8, 10, 8)
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sim_log_scroll = ScrollContainer.new()
	_sim_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sim_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sim_log_label = RichTextLabel.new()
	_sim_log_label.bbcode_enabled = true
	_sim_log_label.fit_content = true
	_sim_log_label.scroll_active = false
	_sim_log_label.selection_enabled = true
	_sim_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim_log_label.add_theme_color_override("default_color", C_TEXT)
	_sim_log_label.add_theme_font_size_override("normal_font_size", 12)
	_sim_log_label.add_theme_font_size_override("bold_font_size", 12)
	_sim_log_scroll.add_child(_sim_log_label)
	log_panel.add_child(_sim_log_scroll)
	right.add_child(log_panel)
	return right

func _build_sim_body() -> VBoxContainer:
	_ensure_sim_setup()
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel := _panel(C_PANEL, C_BORDER, 10)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(_label("对战模拟", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_label("回合制 1v1 · 调用 BattleCalc 判定 · 保留 PP / 异常状态 / 能力等级 / 天气 / 升级", 11, C_DIM))
	var to2 := Button.new()
	to2.text = "2v2 双打"
	to2.tooltip_text = "切换到 2v2 双打对战模拟（双方各 2 只同时在场）"
	to2.focus_mode = Control.FOCUS_NONE
	to2.add_theme_font_size_override("font_size", 11)
	to2.pressed.connect(func() -> void: set_view("sim2"))
	head.add_child(to2)
	vb.add_child(head)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	cols.add_child(_sim_build_left())
	cols.add_child(_sim_build_right())
	vb.add_child(cols)
	for side in ["a", "b"]:
		_sim_rebuild_species_options(side, str(_sim_setup.get("species_" + side, "")))
		_sim_update_preview(side)
	_sim_refresh_ui()
	return body

func _sim_filter_species(query: String) -> Array[String]:
	var q := query.strip_edges().to_upper()
	var out: Array[String] = []
	for item_v in _species_entries:
		var item: Dictionary = item_v as Dictionary
		var key := str(item.get("key", ""))
		if q == "" or key.contains(q) or str(item.get("name", "")).to_upper().contains(q) or str(int(item.get("id", 0))).contains(q):
			out.append(key)
	if out.is_empty():
		for item_v2 in _species_entries:
			out.append(str((item_v2 as Dictionary).get("key", "")))
	return out

func _sim_rebuild_species_options(side: String, preferred: String) -> void:
	var ob: OptionButton = _sim_species_option.get(side) as OptionButton
	if ob == null:
		return
	var q := str(_sim_setup.get("query_" + side, ""))
	var keys := _sim_filter_species(q)
	_sim_species_filtered[side] = keys
	ob.clear()
	var sel := 0
	for i in keys.size():
		var key := str(keys[i])
		var rec: Dictionary = _species_index.get(key, {}) as Dictionary
		ob.add_item("%03d  %s" % [int(rec.get("id", 0)), key])
		if key == preferred:
			sel = i
	if keys.is_empty():
		ob.add_item("（无匹配物种）")
		ob.select(0)
	else:
		ob.select(sel)

func _sim_selected_species(side: String) -> String:
	var ob: OptionButton = _sim_species_option.get(side) as OptionButton
	if ob == null or ob.selected < 0:
		return str(_sim_setup.get("species_" + side, ""))
	var keys_v = _sim_species_filtered.get(side, [])
	if keys_v is Array and ob.selected < (keys_v as Array).size():
		return str((keys_v as Array)[ob.selected])
	return str(_sim_setup.get("species_" + side, ""))

func _sim_update_preview(side: String) -> void:
	var key := str(_sim_setup.get("species_" + side, ""))
	var rec: Dictionary = _species_index.get(key, {}) as Dictionary
	if rec.is_empty():
		return
	var lv := int(_sim_setup.get("level_" + side, 50))
	var moves: Array[String] = []
	var custom_v = _sim_setup.get("moves_" + side, [])
	if custom_v is Array and not (custom_v as Array).is_empty():
		for m_v in (custom_v as Array):
			moves.append(str(m_v))
	else:
		moves = BattleSim.default_moves(rec, lv, _moves_data)
	var parts: Array[String] = []
	for mk in moves:
		var md: Dictionary = _moves_data.get(mk, {}) as Dictionary
		parts.append("%s（PP %d）" % [str(mk), int(md.get("pp", 0))])
	var lbl: Label = _sim_moves_preview.get(side) as Label
	if lbl != null:
		lbl.text = "招式：" + (" / ".join(parts) if not parts.is_empty() else "无")
		lbl.tooltip_text = "当前等级可学会的最后 4 个招式；可通过 set_sim_moves 自定义"

func _sim_on_species_search_changed(text: String, side: String) -> void:
	if _sim_setup.is_empty():
		return
	_sim_setup["query_" + side] = text
	_sim_rebuild_species_options(side, str(_sim_setup.get("species_" + side, "")))
	var key := _sim_selected_species(side)
	if key != "" and _species_index.has(key):
		_sim_setup["species_" + side] = key
		_sim_update_preview(side)
		_sim_start_battle_internal()

func _sim_on_species_selected(index: int, side: String) -> void:
	var keys_v = _sim_species_filtered.get(side, [])
	if not (keys_v is Array) or index < 0 or index >= (keys_v as Array).size():
		return
	var key := str((keys_v as Array)[index])
	if not _species_index.has(key):
		return
	_sim_setup["species_" + side] = key
	_sim_update_preview(side)
	_sim_start_battle_internal()

func _sim_on_level_changed(value: float, side: String) -> void:
	_sim_setup["level_" + side] = clampi(int(round(value)), 1, 100)
	_sim_update_preview(side)
	_sim_start_battle_internal()

func _sim_on_item_selected(index: int, side: String) -> void:
	if index < 0 or index >= BattleItems.UI_ITEMS.size():
		return
	_sim_setup["item_" + side] = str(BattleItems.UI_ITEMS[index])
	_sim_start_battle_internal()

func _sim_fill_my_moves() -> void:
	if _sim_my_move_option == null:
		return
	var prev_key := _sim_my_selected_move()
	_sim_my_move_option.clear()
	if not bool(_sim_state.get("ok", false)):
		return
	var a: Dictionary = _sim_state.get("a", {}) as Dictionary
	var moves_v = a.get("moves", [])
	if not (moves_v is Array):
		return
	var pp: Dictionary = a.get("pp", {}) as Dictionary
	var sel := 0
	var idx := 0
	for m_v in (moves_v as Array):
		var mk := str(m_v)
		_sim_my_move_option.add_item("%s（PP %d）" % [mk, int(pp.get(mk, 0))])
		if mk == prev_key:
			sel = idx
		idx += 1
	if _sim_my_move_option.item_count > 0:
		_sim_my_move_option.select(clampi(sel, 0, _sim_my_move_option.item_count - 1))

func _sim_my_selected_move() -> String:
	if _sim_my_move_option == null or _sim_my_move_option.selected < 0:
		return ""
	if not bool(_sim_state.get("ok", false)):
		return ""
	var a: Dictionary = _sim_state.get("a", {}) as Dictionary
	var moves_v = a.get("moves", [])
	if not (moves_v is Array):
		return ""
	var idx := _sim_my_move_option.selected
	if idx >= 0 and idx < (moves_v as Array).size():
		return str((moves_v as Array)[idx])
	return ""

func _sim_status_line(side: String, mon: Dictionary, slot_mark: String = "") -> String:
	var hp := int(mon.get("hp", 0))
	var max_hp := maxi(1, int(mon.get("max_hp", 1)))
	var pct := float(hp) / float(max_hp)
	var segments := 10
	var filled := clampi(int(round(pct * float(segments))), 0, segments)
	var bar := "■".repeat(filled) + "□".repeat(segments - filled)
	var color := "#7fd1a0" if pct > 0.5 else ("#f2c14e" if pct > 0.2 else "#ff7b72")
	var line := "[color=#f2c14e]%s[/color] [b]%s[/b] Lv%d　[color=%s]%s[/color] %d/%d　特性 %s　状态 %s" % [
		BattleSim.side_label(side) + slot_mark, str(mon.get("name", "?")), int(mon.get("level", 1)),
		color, bar, hp, max_hp, str(mon.get("ability", "")),
		BattleCalc.status_cn(str(mon.get("status", "none")))]
	var held_id := BattleItems.mon_item(mon)
	if held_id != "NONE":
		line += "　[color=#9fd4ff]道具 %s[/color]" % BattleItems.item_cn(held_id)
	var vol: Dictionary = mon.get("volatile", {}) as Dictionary
	var tags: Array[String] = []
	if int(vol.get("confused", 0)) > 0:
		tags.append("混乱(%d)" % int(vol.get("confused", 0)))
	if bool(vol.get("leech_seed", false)):
		tags.append("寄生种子")
	if int(vol.get("trap_turns", 0)) > 0:
		tags.append("束缚(%d)" % int(vol.get("trap_turns", 0)))
	if bool(vol.get("recharge", false)):
		tags.append("需休息")
	if bool(vol.get("protect", false)):
		tags.append("防御中")
	if not tags.is_empty():
		line += "　[color=#9fd4ff]%s[/color]" % " / ".join(tags)
	var stages: Dictionary = mon.get("stages", {}) as Dictionary
	var st_parts: Array[String] = []
	var short_cn := {"attack": "攻", "defense": "防", "sp_attack": "特攻", "sp_defense": "特防", "speed": "速", "accuracy": "命中", "evasion": "闪避"}
	for k in BattleCalc.STAGE_KEYS:
		var sk := str(k)
		var v := int(stages.get(sk, 0))
		if v != 0:
			st_parts.append("%s%+d" % [str(short_cn.get(sk, sk)), v])
	line += "　能力 %s" % (" ".join(st_parts) if not st_parts.is_empty() else "—")
	if bool(mon.get("fainted", false)):
		line += "　[color=#ff7b72]倒下[/color]"
	return line

func _sim_render_status() -> void:
	if _sim_status_label == null:
		return
	if not bool(_sim_state.get("ok", false)):
		_sim_status_label.text = "[color=#8a9bb3]点击「开始新对战」建立对局。[/color]"
		return
	var a: Dictionary = _sim_state.get("a", {}) as Dictionary
	var b: Dictionary = _sim_state.get("b", {}) as Dictionary
	var lines: Array[String] = []
	lines.append(_sim_status_line("a", a))
	lines.append(_sim_status_line("b", b))
	var info := "第 %d 回合 · 天气 %s" % [int(_sim_state.get("turn", 1)), BattleCalc.weather_cn(str(_sim_state.get("weather", "none")))]
	var wt := int(_sim_state.get("weather_turns", 0))
	if wt > 0:
		info += "（剩余 %d 回合）" % wt
	var scr: Dictionary = _sim_state.get("screens", {}) as Dictionary
	var scr_parts: Array[String] = []
	for s in ["a", "b"]:
		var sd: Dictionary = scr.get(s, {}) as Dictionary
		var r := int(sd.get("reflect", 0))
		var l := int(sd.get("light_screen", 0))
		if r > 0 or l > 0:
			var sp: Array[String] = []
			if r > 0:
				sp.append("反射壁 %d" % r)
			if l > 0:
				sp.append("光墙 %d" % l)
			scr_parts.append("%s %s" % [BattleSim.side_label(s), " / ".join(sp)])
	if not scr_parts.is_empty():
		info += " · " + " · ".join(scr_parts)
	if bool(_sim_state.get("finished", false)):
		var w := str(_sim_state.get("winner", ""))
		var wtxt := "平局" if w == "draw" else ("%s 获胜" % BattleSim.side_label(w))
		info += "　[color=#f2c14e]对战结束：%s[/color]" % wtxt
	lines.append("[color=#8a9bb3]%s[/color]" % info)
	_sim_status_label.text = "\n".join(lines)

func _sim_render_log() -> void:
	if _sim_log_label == null:
		return
	var out: Array[String] = []
	for line in _sim_log_lines:
		var esc := _bb_escape(line)
		if line.begins_with("——") or line.begins_with("=="):
			out.append("[color=#f2c14e]%s[/color]" % esc)
		elif line.begins_with("  "):
			out.append("[color=#b7c6d9]%s[/color]" % esc)
		else:
			out.append(esc)
	_sim_log_label.text = "\n".join(out)
	call_deferred("_sim_scroll_log_bottom")

func _sim_scroll_log_bottom() -> void:
	if _sim_log_scroll == null:
		return
	var bar := _sim_log_scroll.get_v_scroll_bar()
	if bar != null:
		_sim_log_scroll.scroll_vertical = int(bar.max_value)

func _sim_refresh_ui() -> void:
	if _sim_status_label == null:
		return
	_sim_render_status()
	_sim_render_log()
	var has_battle := bool(_sim_state.get("ok", false))
	var finished := bool(_sim_state.get("finished", false))
	var can_act := has_battle and not finished
	if _sim_btn_turn != null:
		_sim_btn_turn.disabled = not can_act
	if _sim_btn_auto != null:
		_sim_btn_auto.disabled = not can_act
	if _sim_my_move_option != null:
		_sim_my_move_option.disabled = not can_act

func _sim_start_battle_internal() -> bool:
	_ensure_sim_setup()
	if _sim_seed_spin != null:
		_sim_setup["seed"] = clampi(int(_sim_seed_spin.value), 1, 999999)
	var a_key := str(_sim_setup.get("species_a", ""))
	var b_key := str(_sim_setup.get("species_b", ""))
	var a_rec: Dictionary = _species_index.get(a_key, {}) as Dictionary
	var b_rec: Dictionary = _species_index.get(b_key, {}) as Dictionary
	if a_rec.is_empty() or b_rec.is_empty():
		_sim_state = {}
		_sim_log_lines = ["无法开始对战：请选择有效物种。"]
		_sim_refresh_ui()
		return false
	var a_opts := {"species": a_key, "level": clampi(int(_sim_setup.get("level_a", 50)), 1, 100), "item": str(_sim_setup.get("item_a", "NONE"))}
	var b_opts := {"species": b_key, "level": clampi(int(_sim_setup.get("level_b", 50)), 1, 100), "item": str(_sim_setup.get("item_b", "NONE"))}
	var a_custom_v = _sim_setup.get("moves_a", [])
	if a_custom_v is Array and not (a_custom_v as Array).is_empty():
		a_opts["moves"] = a_custom_v
	var b_custom_v = _sim_setup.get("moves_b", [])
	if b_custom_v is Array and not (b_custom_v as Array).is_empty():
		b_opts["moves"] = b_custom_v
	var battle := BattleSim.new_battle(a_rec, a_opts, b_rec, b_opts, {"moves_data": _moves_data, "chart": _type_chart})
	if not bool(battle.get("ok", false)):
		_sim_state = {}
		_sim_log_lines = ["无法开始对战：%s" % str(battle.get("reason", "未知原因"))]
		_sim_fill_my_moves()
		_sim_refresh_ui()
		return false
	_sim_state = battle
	var seed_val := int(_sim_setup.get("seed", 7))
	_sim_rng = BattleSim.make_rng(seed_val)
	var a: Dictionary = battle["a"] as Dictionary
	var b: Dictionary = battle["b"] as Dictionary
	_sim_log_lines = ["== 对战开始：我方 %s Lv%d vs 敌方 %s Lv%d（种子 %d） ==" % [
		str(a["name"]), int(a["level"]), str(b["name"]), int(b["level"]), seed_val]]
	_sim_fill_my_moves()
	_sim_refresh_ui()
	return true

func sim_start_battle(seed_value: int = -1) -> bool:
	_ensure_sim_setup()
	if seed_value >= 0:
		_sim_setup["seed"] = clampi(seed_value, 1, 999999)
		if _sim_seed_spin != null:
			_sim_seed_spin.set_block_signals(true)
			_sim_seed_spin.value = float(clampi(seed_value, 1, 999999))
			_sim_seed_spin.set_block_signals(false)
	return _sim_start_battle_internal()

func _on_sim_start_pressed() -> void:
	sim_start_battle()

func _on_sim_turn_pressed() -> void:
	if _sim_state.is_empty():
		if not sim_start_battle():
			return
	var mv := _sim_my_selected_move()
	sim_step(mv, false)

func _on_sim_auto_pressed() -> void:
	if _sim_state.is_empty():
		if not sim_start_battle():
			return
	sim_auto(60)

func sim_set_species(side_in: String, species_key: String) -> bool:
	_ensure_sim_setup()
	var side := _sim_normalize_side(side_in)
	var key := species_key.strip_edges().to_upper()
	if side == "" or not _species_index.has(key):
		return false
	_sim_setup["species_" + side] = key
	_sim_setup["query_" + side] = ""
	var search: LineEdit = _sim_species_search.get(side) as LineEdit
	if search != null:
		search.set_block_signals(true)
		search.text = ""
		search.set_block_signals(false)
	_sim_rebuild_species_options(side, key)
	_sim_update_preview(side)
	return _sim_start_battle_internal()

func sim_set_levels(a_level: int, b_level: int) -> bool:
	_ensure_sim_setup()
	var la := clampi(a_level, 1, 100)
	var lb := clampi(b_level, 1, 100)
	_sim_setup["level_a"] = la
	_sim_setup["level_b"] = lb
	for pair in [["a", la], ["b", lb]]:
		var arr: Array = pair as Array
		var sp: SpinBox = _sim_level_spin.get(str(arr[0])) as SpinBox
		if sp != null:
			sp.set_block_signals(true)
			sp.value = float(int(arr[1]))
			sp.set_block_signals(false)
		_sim_update_preview(str(arr[0]))
	return _sim_start_battle_internal()

func sim_set_moves(a_moves: Array, b_moves: Array) -> bool:
	_ensure_sim_setup()
	var a_norm: Array = []
	for m_v in a_moves:
		var mk := str(m_v).strip_edges().to_upper()
		if mk == "NONE" or not _moves_data.has(mk):
			return false
		if not a_norm.has(mk):
			a_norm.append(mk)
	var b_norm: Array = []
	for m_v2 in b_moves:
		var mk2 := str(m_v2).strip_edges().to_upper()
		if mk2 == "NONE" or not _moves_data.has(mk2):
			return false
		if not b_norm.has(mk2):
			b_norm.append(mk2)
	_sim_setup["moves_a"] = a_norm
	_sim_setup["moves_b"] = b_norm
	_sim_update_preview("a")
	_sim_update_preview("b")
	return _sim_start_battle_internal()

func sim_set_item(side_in: String, item: String) -> bool:
	_ensure_sim_setup()
	var side := _sim_normalize_side(side_in)
	if side == "" or not BattleItems.is_supported(item):
		return false
	var it := BattleItems.normalize_item(item)
	_sim_setup["item_" + side] = it
	var ob: OptionButton = _sim_item_option.get(side) as OptionButton
	if ob != null:
		ob.select(maxi(_battle_item_index(it), 0))
	return _sim_start_battle_internal()

func sim_set_my_move(move_key: String) -> bool:
	var up := move_key.strip_edges().to_upper()
	if _sim_my_move_option == null or not bool(_sim_state.get("ok", false)):
		return false
	var a: Dictionary = _sim_state.get("a", {}) as Dictionary
	var moves_v = a.get("moves", [])
	if not (moves_v is Array):
		return false
	var idx := (moves_v as Array).find(up)
	if idx < 0:
		return false
	_sim_my_move_option.select(idx)
	return true

func sim_step(move_key: String = "", auto_player: bool = false) -> Dictionary:
	if not bool(_sim_state.get("ok", false)):
		if not sim_start_battle():
			return {"ok": false, "logs": [] as Array[String], "turn": 0, "finished": true, "winner": "", "reason": "无法开始对战"}
	if bool(_sim_state.get("finished", false)):
		var done_logs: Array[String] = ["对战已经结束。"]
		return {"ok": false, "logs": done_logs, "turn": int(_sim_state.get("turn", 1)) - 1, "finished": true, "winner": str(_sim_state.get("winner", ""))}
	if _sim_rng == null:
		_sim_rng = BattleSim.make_rng(int(_sim_setup.get("seed", 7)))
	var ma := ""
	if not auto_player and move_key.strip_edges() != "":
		var up := move_key.strip_edges().to_upper()
		var a: Dictionary = _sim_state["a"] as Dictionary
		if not (a["moves"] as Array).has(up):
			var err_logs: Array[String] = []
			return {"ok": false, "logs": err_logs, "turn": int(_sim_state.get("turn", 1)) - 1, "finished": false, "winner": "", "reason": "我方未掌握招式 " + up}
		if int((a["pp"] as Dictionary).get(up, 0)) <= 0:
			var err_logs2: Array[String] = []
			return {"ok": false, "logs": err_logs2, "turn": int(_sim_state.get("turn", 1)) - 1, "finished": false, "winner": "", "reason": "招式 PP 已耗尽"}
		ma = up
	if ma == "":
		ma = BattleSim.ai_choose_move(_sim_state, "a", _sim_rng)
	var mb := BattleSim.ai_choose_move(_sim_state, "b", _sim_rng)
	var res := BattleSim.simulate_turn(_sim_state, ma, mb, _sim_rng)
	if bool(res.get("ok", false)):
		var logs_v = res.get("logs", [])
		if logs_v is Array:
			for l_v in (logs_v as Array):
				_sim_log_lines.append(str(l_v))
		_sim_fill_my_moves()
		_sim_refresh_ui()
	return res

func sim_auto(max_turns: int = 60) -> Dictionary:
	if not bool(_sim_state.get("ok", false)):
		if not sim_start_battle():
			var empty_logs: Array[String] = []
			return {"ok": false, "logs": empty_logs, "turns": 0, "finished": true, "winner": ""}
	if _sim_rng == null:
		_sim_rng = BattleSim.make_rng(int(_sim_setup.get("seed", 7)))
	var limit := clampi(max_turns, 1, 200)
	var all_logs: Array[String] = []
	var turns := 0
	while not bool(_sim_state.get("finished", false)) and turns < limit:
		var ma := BattleSim.ai_choose_move(_sim_state, "a", _sim_rng)
		var mb := BattleSim.ai_choose_move(_sim_state, "b", _sim_rng)
		var res := BattleSim.simulate_turn(_sim_state, ma, mb, _sim_rng)
		if not bool(res.get("ok", false)):
			break
		var logs_v = res.get("logs", [])
		if logs_v is Array:
			for l_v in (logs_v as Array):
				var line := str(l_v)
				all_logs.append(line)
				_sim_log_lines.append(line)
		turns += 1
	if not bool(_sim_state.get("finished", false)):
		_sim_log_lines.append("已达到回合上限（%d 回合），对战尚未结束。" % limit)
	_sim_fill_my_moves()
	_sim_refresh_ui()
	return {"ok": true, "logs": all_logs, "turns": turns, "finished": bool(_sim_state.get("finished", false)), "winner": str(_sim_state.get("winner", ""))}

func get_sim_state() -> Dictionary:
	return _sim_state

func get_sim_log_lines() -> Array[String]:
	return _sim_log_lines.duplicate()

func get_sim_log_text() -> String:
	if _sim_log_label == null:
		return ""
	return _sim_log_label.get_parsed_text()

func get_sim_status_text() -> String:
	if _sim_status_label == null:
		return ""
	return _sim_status_label.get_parsed_text()

# ---------------------------------------------------------------------------
# 2v2 双打对战模拟器
# ---------------------------------------------------------------------------

func _sim2_key(side: String, slot: int) -> String:
	return "%s%d" % [side, slot]

func _ensure_sim2_setup() -> void:
	if not _sim2_setup.is_empty():
		return
	var fallback := ""
	if not _species_entries.is_empty():
		fallback = str((_species_entries[0] as Dictionary).get("key", ""))
	var defaults := {"a0": "CHARMANDER", "a1": "PIKACHU", "b0": "BULBASAUR", "b1": "SQUIRTLE"}
	var setup := {"seed": 7}
	for k in ["a0", "a1", "b0", "b1"]:
		var key := str(defaults.get(k, ""))
		if not _species_index.has(key):
			key = fallback
		setup["species_" + str(k)] = key
		setup["level_" + str(k)] = 50
		setup["query_" + str(k)] = ""
		setup["moves_" + str(k)] = []
		setup["item_" + str(k)] = "NONE"
	_sim2_setup = setup

func _sim2_build_slot_block(side: String, slot: int) -> VBoxContainer:
	var key := _sim2_key(side, slot)
	var mark := "①" if slot == 0 else "②"
	var is_a := side == "a"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var tag := _label(("我方" if is_a else "敌方") + mark, 12, C_GOLD if is_a else C_ACCENT)
	tag.custom_minimum_size = Vector2(40, 0)
	row.add_child(tag)
	var search := LineEdit.new()
	search.placeholder_text = "搜索"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(62, 26)
	search.add_theme_font_size_override("font_size", 11)
	search.text_changed.connect(_sim2_on_species_search_changed.bind(key))
	row.add_child(search)
	_sim2_species_search[key] = search
	var ob := _battle_make_option(170)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(_sim2_on_species_selected.bind(key))
	row.add_child(ob)
	_sim2_species_option[key] = ob
	var lv := _calc_make_spin(1, 100, int(_sim2_setup.get("level_" + key, 50)))
	lv.custom_minimum_size = Vector2(56, 26)
	lv.value_changed.connect(_sim2_on_level_changed.bind(key))
	row.add_child(lv)
	_sim2_level_spin[key] = lv
	box.add_child(row)
	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 5)
	irow.add_child(_label("道具", 10, C_DIM))
	var item_ob := _battle_make_option(150)
	item_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for iid in BattleItems.UI_ITEMS:
		item_ob.add_item(BattleItems.option_text(str(iid)))
	var item_key := str(_sim2_setup.get("item_" + key, "NONE"))
	item_ob.select(maxi(_battle_item_index(item_key), 0))
	item_ob.tooltip_text = "携带道具：全部 310 项可选（70 项携带效果：剩饭 / 树果 / 专爱头巾 / 先制之爪 / 白色药草…）"
	item_ob.item_selected.connect(_sim2_on_item_selected.bind(key))
	irow.add_child(item_ob)
	_sim2_item_option[key] = item_ob
	box.add_child(irow)
	var mv := _label("", 10, C_MUTED)
	mv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.custom_minimum_size = Vector2(360, 0)
	box.add_child(mv)
	_sim2_moves_preview[key] = mv
	return box

func _sim2_build_left() -> PanelContainer:
	var panel := _panel(C_PANEL_ALT, C_BORDER, 8, 4, 10)
	panel.custom_minimum_size = Vector2(404, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	scroll.add_child(vb)
	vb.add_child(_label("我方队伍", 12, C_GOLD))
	vb.add_child(_sim2_build_slot_block("a", 0))
	vb.add_child(_sim2_build_slot_block("a", 1))
	vb.add_child(HSeparator.new())
	vb.add_child(_label("敌方队伍（AI）", 12, C_ACCENT))
	vb.add_child(_sim2_build_slot_block("b", 0))
	vb.add_child(_sim2_build_slot_block("b", 1))
	vb.add_child(HSeparator.new())
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	r1.add_child(_label("随机种子", 11, C_DIM))
	_sim2_seed_spin = _calc_make_spin(1, 999999, int(_sim2_setup.get("seed", 7)))
	_sim2_seed_spin.custom_minimum_size = Vector2(80, 26)
	_sim2_seed_spin.tooltip_text = "相同种子下命中 / 暴击 / 随机伤害 / AI 选择可复现"
	r1.add_child(_sim2_seed_spin)
	_sim2_btn_start = Button.new()
	_sim2_btn_start.text = "开始新对战"
	_sim2_btn_start.focus_mode = Control.FOCUS_NONE
	_sim2_btn_start.add_theme_font_size_override("font_size", 12)
	_sim2_btn_start.pressed.connect(_on_sim2_start_pressed)
	r1.add_child(_sim2_btn_start)
	vb.add_child(r1)
	vb.add_child(_label("我方出招（单体招式按目标列选择敌方 ① / ②）", 11, C_DIM))
	for slot in 2:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 5)
		var mark_lbl := _label("我方" + ("①" if slot == 0 else "②"), 11, C_DIM)
		mark_lbl.custom_minimum_size = Vector2(38, 0)
		r.add_child(mark_lbl)
		var mo := _battle_make_option(170)
		mo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(mo)
		_sim2_move_option.append(mo)
		r.add_child(_label("目标", 11, C_DIM))
		var to := _battle_make_option(82)
		to.add_item("敌方①")
		to.add_item("敌方②")
		to.select(slot)
		r.add_child(to)
		_sim2_target_option.append(to)
		vb.add_child(r)
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 6)
	_sim2_btn_turn = Button.new()
	_sim2_btn_turn.text = "执行一回合"
	_sim2_btn_turn.focus_mode = Control.FOCUS_NONE
	_sim2_btn_turn.add_theme_font_size_override("font_size", 12)
	_sim2_btn_turn.pressed.connect(_on_sim2_turn_pressed)
	r3.add_child(_sim2_btn_turn)
	_sim2_btn_auto = Button.new()
	_sim2_btn_auto.text = "自动打完（上限 60 回合）"
	_sim2_btn_auto.focus_mode = Control.FOCUS_NONE
	_sim2_btn_auto.add_theme_font_size_override("font_size", 12)
	_sim2_btn_auto.pressed.connect(_on_sim2_auto_pressed)
	r3.add_child(_sim2_btn_auto)
	vb.add_child(r3)
	var hint := _label("4 只按先制 → 速度（力量护腕减半、麻痹 1/4）排序行动；范围招式（对手全体 / 全场）逐目标命中并享受双打减半，反射壁 / 光墙减伤 2/3；帮手使同伴下一招 ×1.5，掩护吸引对手单体攻击。", 10, C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(360, 0)
	vb.add_child(hint)
	return panel

func _sim2_build_right() -> VBoxContainer:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	var status_panel := _panel(C_PANEL_ALT, C_BORDER, 8, 10, 8)
	_sim2_status_label = RichTextLabel.new()
	_sim2_status_label.bbcode_enabled = true
	_sim2_status_label.fit_content = true
	_sim2_status_label.scroll_active = false
	_sim2_status_label.selection_enabled = true
	_sim2_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim2_status_label.add_theme_color_override("default_color", C_TEXT)
	_sim2_status_label.add_theme_font_size_override("normal_font_size", 12)
	_sim2_status_label.add_theme_font_size_override("bold_font_size", 12)
	status_panel.add_child(_sim2_status_label)
	right.add_child(status_panel)
	var log_panel := _panel(C_PANEL_ALT, C_BORDER, 8, 10, 8)
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sim2_log_scroll = ScrollContainer.new()
	_sim2_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sim2_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim2_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sim2_log_label = RichTextLabel.new()
	_sim2_log_label.bbcode_enabled = true
	_sim2_log_label.fit_content = true
	_sim2_log_label.scroll_active = false
	_sim2_log_label.selection_enabled = true
	_sim2_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim2_log_label.add_theme_color_override("default_color", C_TEXT)
	_sim2_log_label.add_theme_font_size_override("normal_font_size", 12)
	_sim2_log_label.add_theme_font_size_override("bold_font_size", 12)
	_sim2_log_scroll.add_child(_sim2_log_label)
	log_panel.add_child(_sim2_log_scroll)
	right.add_child(log_panel)
	return right

func _build_sim2_body() -> VBoxContainer:
	_ensure_sim2_setup()
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel := _panel(C_PANEL, C_BORDER, 10)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(_label("对战模拟 · 2v2 双打", 15, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_label("双方各 2 只同时在场 · 指定目标 / 范围招式 / 掩护 / 帮手 · 双打屏障 2/3", 11, C_DIM))
	var back := Button.new()
	back.text = "← 1v1 单打"
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 11)
	back.pressed.connect(func() -> void: set_view("sim"))
	head.add_child(back)
	vb.add_child(head)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	cols.add_child(_sim2_build_left())
	cols.add_child(_sim2_build_right())
	vb.add_child(cols)
	for key in ["a0", "a1", "b0", "b1"]:
		_sim2_rebuild_species_options(key, str(_sim2_setup.get("species_" + key, "")))
		_sim2_update_preview(key)
	_sim2_fill_my_moves()
	_sim2_refresh_ui()
	return body

func _sim2_rebuild_species_options(key: String, preferred: String) -> void:
	var ob: OptionButton = _sim2_species_option.get(key) as OptionButton
	if ob == null:
		return
	var q := str(_sim2_setup.get("query_" + key, ""))
	var keys := _sim_filter_species(q)
	_sim2_species_filtered[key] = keys
	ob.clear()
	var sel := 0
	for i in keys.size():
		var sp_key := str(keys[i])
		var rec: Dictionary = _species_index.get(sp_key, {}) as Dictionary
		ob.add_item("%03d  %s" % [int(rec.get("id", 0)), sp_key])
		if sp_key == preferred:
			sel = i
	if keys.is_empty():
		ob.add_item("（无匹配物种）")
		ob.select(0)
	else:
		ob.select(sel)

func _sim2_selected_species(key: String) -> String:
	var ob: OptionButton = _sim2_species_option.get(key) as OptionButton
	if ob == null or ob.selected < 0:
		return str(_sim2_setup.get("species_" + key, ""))
	var keys_v = _sim2_species_filtered.get(key, [])
	if keys_v is Array and ob.selected < (keys_v as Array).size():
		return str((keys_v as Array)[ob.selected])
	return str(_sim2_setup.get("species_" + key, ""))

func _sim2_update_preview(key: String) -> void:
	var sp_key := str(_sim2_setup.get("species_" + key, ""))
	var rec: Dictionary = _species_index.get(sp_key, {}) as Dictionary
	if rec.is_empty():
		return
	var lv := int(_sim2_setup.get("level_" + key, 50))
	var moves: Array[String] = []
	var custom_v = _sim2_setup.get("moves_" + key, [])
	if custom_v is Array and not (custom_v as Array).is_empty():
		for m_v in (custom_v as Array):
			moves.append(str(m_v))
	else:
		moves = BattleSim.default_moves(rec, lv, _moves_data)
	var parts: Array[String] = []
	for mk in moves:
		var md: Dictionary = _moves_data.get(mk, {}) as Dictionary
		parts.append("%s（PP %d）" % [str(mk), int(md.get("pp", 0))])
	var lbl: Label = _sim2_moves_preview.get(key) as Label
	if lbl != null:
		lbl.text = "招式：" + (" / ".join(parts) if not parts.is_empty() else "无")
		lbl.tooltip_text = "当前等级可学会的最后 4 个招式；可通过 sim2_set_moves 自定义"

func _sim2_on_species_search_changed(text: String, key: String) -> void:
	if _sim2_setup.is_empty():
		return
	_sim2_setup["query_" + key] = text
	_sim2_rebuild_species_options(key, str(_sim2_setup.get("species_" + key, "")))
	var picked := _sim2_selected_species(key)
	if picked != "" and _species_index.has(picked):
		_sim2_setup["species_" + key] = picked
		_sim2_update_preview(key)
		_sim2_start_battle_internal()

func _sim2_on_species_selected(index: int, key: String) -> void:
	var keys_v = _sim2_species_filtered.get(key, [])
	if not (keys_v is Array) or index < 0 or index >= (keys_v as Array).size():
		return
	var sp_key := str((keys_v as Array)[index])
	if not _species_index.has(sp_key):
		return
	_sim2_setup["species_" + key] = sp_key
	_sim2_update_preview(key)
	_sim2_start_battle_internal()

func _sim2_on_level_changed(value: float, key: String) -> void:
	_sim2_setup["level_" + key] = clampi(int(round(value)), 1, 100)
	_sim2_update_preview(key)
	_sim2_start_battle_internal()

func _sim2_on_item_selected(index: int, key: String) -> void:
	if index < 0 or index >= BattleItems.UI_ITEMS.size():
		return
	_sim2_setup["item_" + key] = str(BattleItems.UI_ITEMS[index])
	_sim2_start_battle_internal()

func _sim2_fill_my_moves() -> void:
	if _sim2_move_option.size() != 2:
		return
	for slot in 2:
		var ob: OptionButton = _sim2_move_option[slot]
		if ob == null:
			continue
		var prev := ""
		if bool(_sim2_state.get("ok", false)):
			var mon_prev := BattleSim2.mon_at(_sim2_state, "a", slot)
			var moves_prev_v = mon_prev.get("moves", [])
			if ob.selected >= 0 and moves_prev_v is Array and ob.selected < (moves_prev_v as Array).size():
				prev = str((moves_prev_v as Array)[ob.selected])
		ob.clear()
		if not bool(_sim2_state.get("ok", false)):
			continue
		var mon := BattleSim2.mon_at(_sim2_state, "a", slot)
		var moves_v = mon.get("moves", [])
		if not (moves_v is Array):
			continue
		var pp: Dictionary = mon.get("pp", {}) as Dictionary
		var sel := 0
		var idx := 0
		for m_v in (moves_v as Array):
			var mk := str(m_v)
			ob.add_item("%s（PP %d）" % [mk, int(pp.get(mk, 0))])
			if mk == prev:
				sel = idx
			idx += 1
		if ob.item_count > 0:
			ob.select(clampi(sel, 0, ob.item_count - 1))

func _sim2_selected_move(slot: int) -> String:
	if _sim2_move_option.size() != 2 or slot < 0 or slot > 1:
		return ""
	var ob: OptionButton = _sim2_move_option[slot]
	if ob == null or ob.selected < 0 or not bool(_sim2_state.get("ok", false)):
		return ""
	var mon := BattleSim2.mon_at(_sim2_state, "a", slot)
	var moves_v = mon.get("moves", [])
	if not (moves_v is Array):
		return ""
	var idx := ob.selected
	if idx >= 0 and idx < (moves_v as Array).size():
		return str((moves_v as Array)[idx])
	return ""

func _sim2_selected_target(slot: int) -> int:
	if _sim2_target_option.size() != 2 or slot < 0 or slot > 1:
		return -1
	var to: OptionButton = _sim2_target_option[slot]
	if to == null or to.selected < 0:
		return -1
	return to.selected

func _sim2_render_status() -> void:
	if _sim2_status_label == null:
		return
	if not bool(_sim2_state.get("ok", false)):
		_sim2_status_label.text = "[color=#8a9bb3]点击「开始新对战」建立 2v2 对局。[/color]"
		return
	var lines: Array[String] = []
	for side in ["a", "b"]:
		for slot in 2:
			var mon := BattleSim2.mon_at(_sim2_state, side, slot)
			lines.append(_sim_status_line(side, mon, "①" if slot == 0 else "②"))
	var info := "第 %d 回合 · 天气 %s" % [int(_sim2_state.get("turn", 1)), BattleCalc.weather_cn(str(_sim2_state.get("weather", "none")))]
	var wt := int(_sim2_state.get("weather_turns", 0))
	if wt > 0:
		info += "（剩余 %d 回合）" % wt
	var sides: Dictionary = _sim2_state.get("sides", {}) as Dictionary
	var scr_parts: Array[String] = []
	for s in ["a", "b"]:
		var sd: Dictionary = sides.get(s, {}) as Dictionary
		var sdv: Dictionary = sd.get("screens", {}) as Dictionary
		var r := int(sdv.get("reflect", 0))
		var l := int(sdv.get("light_screen", 0))
		if r > 0 or l > 0:
			var sp: Array[String] = []
			if r > 0:
				sp.append("反射壁 %d" % r)
			if l > 0:
				sp.append("光墙 %d" % l)
			scr_parts.append("%s %s" % [BattleSim.side_label(s), " / ".join(sp)])
	if not scr_parts.is_empty():
		info += " · " + " · ".join(scr_parts)
	if bool(_sim2_state.get("finished", false)):
		var w := str(_sim2_state.get("winner", ""))
		var wtxt := "平局" if w == "draw" else ("%s 获胜" % BattleSim.side_label(w))
		info += "　[color=#f2c14e]对战结束：%s[/color]" % wtxt
	lines.append("[color=#8a9bb3]%s[/color]" % info)
	_sim2_status_label.text = "\n".join(lines)

func _sim2_render_log() -> void:
	if _sim2_log_label == null:
		return
	var out: Array[String] = []
	for line in _sim2_log_lines:
		var esc := _bb_escape(line)
		if line.begins_with("——") or line.begins_with("=="):
			out.append("[color=#f2c14e]%s[/color]" % esc)
		elif line.begins_with("  "):
			out.append("[color=#b7c6d9]%s[/color]" % esc)
		else:
			out.append(esc)
	_sim2_log_label.text = "\n".join(out)
	call_deferred("_sim2_scroll_log_bottom")

func _sim2_scroll_log_bottom() -> void:
	if _sim2_log_scroll == null:
		return
	var bar := _sim2_log_scroll.get_v_scroll_bar()
	if bar != null:
		_sim2_log_scroll.scroll_vertical = int(bar.max_value)

func _sim2_refresh_ui() -> void:
	if _sim2_status_label == null:
		return
	_sim2_render_status()
	_sim2_render_log()
	var has_battle := bool(_sim2_state.get("ok", false))
	var finished := bool(_sim2_state.get("finished", false))
	var can_act := has_battle and not finished
	if _sim2_btn_turn != null:
		_sim2_btn_turn.disabled = not can_act
	if _sim2_btn_auto != null:
		_sim2_btn_auto.disabled = not can_act
	for slot in 2:
		var alive := false
		if can_act:
			alive = BattleSim2.is_alive(BattleSim2.mon_at(_sim2_state, "a", slot))
		if slot < _sim2_move_option.size():
			(_sim2_move_option[slot] as OptionButton).disabled = not (can_act and alive)
		if slot < _sim2_target_option.size():
			(_sim2_target_option[slot] as OptionButton).disabled = not (can_act and alive)

func _sim2_start_battle_internal() -> bool:
	_ensure_sim2_setup()
	if _sim2_seed_spin != null:
		_sim2_setup["seed"] = clampi(int(_sim2_seed_spin.value), 1, 999999)
	var team_a: Array = []
	var team_b: Array = []
	for side in ["a", "b"]:
		for slot in 2:
			var key := _sim2_key(side, slot)
			var sp_key := str(_sim2_setup.get("species_" + key, ""))
			var rec: Dictionary = _species_index.get(sp_key, {}) as Dictionary
			if rec.is_empty():
				_sim2_state = {}
				_sim2_log_lines = ["无法开始对战：请选择有效物种。"]
				_sim2_fill_my_moves()
				_sim2_refresh_ui()
				return false
			var entry := {"rec": rec, "species": sp_key, "level": clampi(int(_sim2_setup.get("level_" + key, 50)), 1, 100), "item": str(_sim2_setup.get("item_" + key, "NONE"))}
			var custom_v = _sim2_setup.get("moves_" + key, [])
			if custom_v is Array and not (custom_v as Array).is_empty():
				entry["moves"] = custom_v
			if side == "a":
				team_a.append(entry)
			else:
				team_b.append(entry)
	var battle := BattleSim2.new_battle(team_a, team_b, {"moves_data": _moves_data, "chart": _type_chart})
	if not bool(battle.get("ok", false)):
		_sim2_state = {}
		_sim2_log_lines = ["无法开始对战：%s" % str(battle.get("reason", "未知原因"))]
		_sim2_fill_my_moves()
		_sim2_refresh_ui()
		return false
	_sim2_state = battle
	var seed_val := int(_sim2_setup.get("seed", 7))
	_sim2_rng = BattleSim.make_rng(seed_val)
	var names := ""
	for side2 in ["a", "b"]:
		var part: Array[String] = []
		for slot2 in 2:
			var m := BattleSim2.mon_at(battle, side2, slot2)
			part.append("%s Lv%d" % [str(m.get("name", "?")), int(m.get("level", 1))])
		names += (" vs " if side2 == "b" else "") + " / ".join(part)
	_sim2_log_lines = ["== 2v2 对战开始：%s（种子 %d） ==" % [names, seed_val]]
	_sim2_fill_my_moves()
	_sim2_refresh_ui()
	return true

func sim2_start_battle(seed_value: int = -1) -> bool:
	_ensure_sim2_setup()
	if seed_value >= 0:
		_sim2_setup["seed"] = clampi(seed_value, 1, 999999)
		if _sim2_seed_spin != null:
			_sim2_seed_spin.set_block_signals(true)
			_sim2_seed_spin.value = float(clampi(seed_value, 1, 999999))
			_sim2_seed_spin.set_block_signals(false)
	return _sim2_start_battle_internal()

func _on_sim2_start_pressed() -> void:
	sim2_start_battle()

func _on_sim2_turn_pressed() -> void:
	if _sim2_state.is_empty():
		if not sim2_start_battle():
			return
	sim2_step([], [], false)

func _on_sim2_auto_pressed() -> void:
	if _sim2_state.is_empty():
		if not sim2_start_battle():
			return
	sim2_auto(60)

func sim2_set_species(side_in: String, slot: int, species_key: String) -> bool:
	_ensure_sim2_setup()
	var side := _sim_normalize_side(side_in)
	var sp_key := species_key.strip_edges().to_upper()
	if side == "" or slot < 0 or slot > 1 or not _species_index.has(sp_key):
		return false
	var key := _sim2_key(side, slot)
	_sim2_setup["species_" + key] = sp_key
	_sim2_setup["query_" + key] = ""
	var search: LineEdit = _sim2_species_search.get(key) as LineEdit
	if search != null:
		search.set_block_signals(true)
		search.text = ""
		search.set_block_signals(false)
	_sim2_rebuild_species_options(key, sp_key)
	_sim2_update_preview(key)
	return _sim2_start_battle_internal()

func sim2_set_levels(a0: int, a1: int, b0: int, b1: int) -> bool:
	_ensure_sim2_setup()
	var vals := {"a0": a0, "a1": a1, "b0": b0, "b1": b1}
	for k in vals:
		var key := str(k)
		var lv := clampi(int(vals[k]), 1, 100)
		_sim2_setup["level_" + key] = lv
		var sp: SpinBox = _sim2_level_spin.get(key) as SpinBox
		if sp != null:
			sp.set_block_signals(true)
			sp.value = float(lv)
			sp.set_block_signals(false)
		_sim2_update_preview(key)
	return _sim2_start_battle_internal()

func sim2_set_moves(side_in: String, slot: int, moves: Array) -> bool:
	_ensure_sim2_setup()
	var side := _sim_normalize_side(side_in)
	if side == "" or slot < 0 or slot > 1:
		return false
	var norm: Array = []
	for m_v in moves:
		var mk := str(m_v).strip_edges().to_upper()
		if mk == "NONE" or not _moves_data.has(mk):
			return false
		if not norm.has(mk):
			norm.append(mk)
	var key := _sim2_key(side, slot)
	_sim2_setup["moves_" + key] = norm
	_sim2_update_preview(key)
	return _sim2_start_battle_internal()

func sim2_set_item(side_in: String, slot: int, item: String) -> bool:
	_ensure_sim2_setup()
	var side := _sim_normalize_side(side_in)
	if side == "" or slot < 0 or slot > 1 or not BattleItems.is_supported(item):
		return false
	var key := _sim2_key(side, slot)
	var it := BattleItems.normalize_item(item)
	_sim2_setup["item_" + key] = it
	var ob: OptionButton = _sim2_item_option.get(key) as OptionButton
	if ob != null:
		ob.select(maxi(_battle_item_index(it), 0))
	return _sim2_start_battle_internal()

func sim2_set_action(slot: int, move_key: String, target_slot: int = -1) -> bool:
	if slot < 0 or slot > 1 or _sim2_move_option.size() != 2:
		return false
	if not bool(_sim2_state.get("ok", false)):
		return false
	var up := move_key.strip_edges().to_upper()
	var mon := BattleSim2.mon_at(_sim2_state, "a", slot)
	var moves_v = mon.get("moves", [])
	if not (moves_v is Array):
		return false
	var idx := (moves_v as Array).find(up)
	if idx < 0:
		return false
	var ob: OptionButton = _sim2_move_option[slot]
	if idx >= ob.item_count:
		return false
	ob.select(idx)
	if target_slot == 0 or target_slot == 1:
		var to: OptionButton = _sim2_target_option[slot]
		if to != null and target_slot < to.item_count:
			to.select(target_slot)
	return true

func sim2_step(actions_a: Array = [], actions_b: Array = [], auto_player: bool = false) -> Dictionary:
	if not bool(_sim2_state.get("ok", false)):
		if not sim2_start_battle():
			var fail_logs: Array[String] = []
			return {"ok": false, "logs": fail_logs, "turn": 0, "finished": true, "winner": "", "reason": "无法开始对战"}
	if bool(_sim2_state.get("finished", false)):
		var done_logs: Array[String] = ["对战已经结束。"]
		return {"ok": false, "logs": done_logs, "turn": int(_sim2_state.get("turn", 1)) - 1, "finished": true, "winner": str(_sim2_state.get("winner", ""))}
	if _sim2_rng == null:
		_sim2_rng = BattleSim.make_rng(int(_sim2_setup.get("seed", 7)))
	var use_a: Array = []
	if not auto_player:
		if actions_a.is_empty() and _sim2_move_option.size() == 2:
			for slot in 2:
				use_a.append({"move": _sim2_selected_move(slot), "target": _sim2_selected_target(slot)})
		else:
			use_a = actions_a.duplicate()
		for slot2 in 2:
			if slot2 >= use_a.size():
				break
			var act := BattleSim2._normalize_action(use_a[slot2])
			var mk := str(act.get("move", ""))
			if mk == "":
				use_a[slot2] = act
				continue
			var mon := BattleSim2.mon_at(_sim2_state, "a", slot2)
			if not BattleSim2.is_alive(mon):
				use_a[slot2] = act
				continue
			var slot_cn := "①" if slot2 == 0 else "②"
			if not (_sim2_state["moves_data"] as Dictionary).has(mk) or not (mon["moves"] as Array).has(mk):
				var err_logs: Array[String] = []
				return {"ok": false, "logs": err_logs, "turn": int(_sim2_state.get("turn", 1)) - 1, "finished": false, "winner": "", "reason": "我方%s未掌握招式 %s" % [slot_cn, mk]}
			if int((mon["pp"] as Dictionary).get(mk, 0)) <= 0:
				var err_logs2: Array[String] = []
				return {"ok": false, "logs": err_logs2, "turn": int(_sim2_state.get("turn", 1)) - 1, "finished": false, "winner": "", "reason": "我方%s的 %s PP 已耗尽" % [slot_cn, mk]}
			use_a[slot2] = act
	var res := BattleSim2.simulate_turn(_sim2_state, use_a, actions_b, _sim2_rng)
	if bool(res.get("ok", false)):
		var logs_v = res.get("logs", [])
		if logs_v is Array:
			for l_v in (logs_v as Array):
				_sim2_log_lines.append(str(l_v))
		_sim2_fill_my_moves()
		_sim2_refresh_ui()
	return res

func sim2_auto(max_turns: int = 60) -> Dictionary:
	if not bool(_sim2_state.get("ok", false)):
		if not sim2_start_battle():
			var empty_logs: Array[String] = []
			return {"ok": false, "logs": empty_logs, "turns": 0, "finished": true, "winner": ""}
	if _sim2_rng == null:
		_sim2_rng = BattleSim.make_rng(int(_sim2_setup.get("seed", 7)))
	var limit := clampi(max_turns, 1, 200)
	var all_logs: Array[String] = []
	var turns := 0
	while not bool(_sim2_state.get("finished", false)) and turns < limit:
		var res := BattleSim2.simulate_turn(_sim2_state, [], [], _sim2_rng)
		if not bool(res.get("ok", false)):
			break
		var logs_v = res.get("logs", [])
		if logs_v is Array:
			for l_v in (logs_v as Array):
				var line := str(l_v)
				all_logs.append(line)
				_sim2_log_lines.append(line)
		turns += 1
	if not bool(_sim2_state.get("finished", false)):
		_sim2_log_lines.append("已达到回合上限（%d 回合），对战尚未结束。" % limit)
	_sim2_fill_my_moves()
	_sim2_refresh_ui()
	return {"ok": true, "logs": all_logs, "turns": turns, "finished": bool(_sim2_state.get("finished", false)), "winner": str(_sim2_state.get("winner", ""))}

func get_sim2_state() -> Dictionary:
	return _sim2_state

func get_sim2_log_lines() -> Array[String]:
	return _sim2_log_lines.duplicate()

func get_sim2_log_text() -> String:
	if _sim2_log_label == null:
		return ""
	return _sim2_log_label.get_parsed_text()

func get_sim2_status_text() -> String:
	if _sim2_status_label == null:
		return ""
	return _sim2_status_label.get_parsed_text()

func _on_meta_clicked(meta: Variant) -> void:
	var s := str(meta)
	if s.begins_with("script:"):
		_close_global_panel()
		_open_script(s.substr(7))
	elif s.begins_with("species:"):
		_close_global_panel()
		set_view("pokemon")
		select_species_by_id(s.substr(8))
	elif s.begins_with("gba:"):
		_select_gba_index(int(s.substr(4)))
	elif s.begins_with("map:"):
		_close_global_panel()
		set_view("maps")
		select_map_by_name(s.substr(4))
	elif s.begins_with("text:"):
		_close_global_panel()
		_open_text(s.substr(5))
	elif s.begins_with("trainer:"):
		_close_global_panel()
		set_view("trainers")
		select_trainer_by_id(s.substr(8))
	elif s.begins_with("calc:"):
		_close_global_panel()
		set_view("calc")
		select_calc_species(s.substr(5))
	elif s.begins_with("battle:"):
		_close_global_panel()
		set_view("battle")
		select_battle_species("attacker", s.substr(7))
	elif s.begins_with("bp:"):
		if _last_script_label != "":
			toggle_breakpoint(_last_script_label, int(s.substr(3)))
	elif s.begins_with("cry:"):
		play_species_cry(s.substr(4))
	elif s.begins_with("stopcry:"):
		stop_species_cry()
	elif s.begins_with("item:"):
		_close_global_panel()
		set_view("items")
		select_item_by_key(s.substr(5))

func _on_event_clicked(kind: String, ev: Dictionary) -> void:
	var sc := str(ev.get("script", ""))
	if sc == "" or sc == "0x0" or sc == "NULL":
		if _hover_label != null:
			_hover_label.text = "该事件没有事件脚本（%s 事件）" % kind
		return
	_open_script(sc)

func _show_map_info() -> void:
	if _right_title == null:
		return
	_right_view = "info"
	_right_title.text = "地图详情"
	_back_btn.visible = false
	_back_btn.text = "← 返回详情"
	_run_btn.visible = false
	_right_hint.visible = true
	if _debug_bar != null:
		_debug_bar.visible = false
	_info_scroll.visible = true
	_script_scroll.visible = false
	_run_scroll.visible = false
	if _run_gba_panel != null:
		_run_gba_panel.visible = false

func _show_script_view() -> void:
	_right_view = "script"
	_right_title.text = "脚本详情"
	_back_btn.visible = true
	_back_btn.text = "← 返回详情"
	_run_btn.visible = _script_runnable
	_run_btn.text = "▶ 运行"
	_right_hint.visible = false
	if _debug_bar != null:
		_debug_bar.visible = false
	_info_scroll.visible = false
	_script_scroll.visible = true
	_run_scroll.visible = false
	_script_scroll.scroll_vertical = 0
	if _run_gba_panel != null:
		_run_gba_panel.visible = false

func _show_run_view() -> void:
	_right_view = "run"
	_right_title.text = "运行脚本"
	_back_btn.visible = true
	_back_btn.text = "← 返回脚本"
	_run_btn.visible = true
	_run_btn.text = "↻ 重跑"
	_right_hint.visible = false
	if _debug_bar != null:
		_debug_bar.visible = true
	_info_scroll.visible = false
	_script_scroll.visible = false
	_run_scroll.visible = true
	if _run_gba_panel != null:
		_run_gba_panel.visible = not _run_gba_list.is_empty()

func _on_back_pressed() -> void:
	if _right_view == "run" and _last_script_label != "":
		_open_script(_last_script_label)
	else:
		_show_map_info()

func _open_script(label: String) -> void:
	_ensure_scripts_loaded()
	_last_script_label = label
	_script_runnable = _scripts_data.has(label)
	_script_label.text = _build_script_bb(label)
	_show_script_view()

func _build_script_bb(label: String) -> String:
	var lines: Array[String] = []
	lines.append("[font_size=18][color=#f2c14e]%s[/color][/font_size]" % _bb_escape(label))
	if _scripts_data.has(label):
		var rec: Dictionary = _scripts_data[label]
		var cmds: Array = rec.get("cmds", [])
		lines.append("[color=#7f92aa][font_size=11]事件脚本 · %s:%d · %s · %d 条指令（点击 ○ / ● 设置断点）[/font_size][/color]" % [
			str(rec.get("file", "")), int(rec.get("line", 0)),
			"全局" if bool(rec.get("global", false)) else "局部", cmds.size()])
		lines.append("")
		lines.append("[color=#f2c14e]指令[/color]")
		var text_refs: Array[String] = []
		for i in cmds.size():
			var c: Array = cmds[i]
			if c.is_empty():
				continue
			var op := str(c[0])
			var args_out: Array[String] = []
			for j in range(1, c.size()):
				var a := str(c[j])
				if _texts_data.has(a) and not text_refs.has(a):
					text_refs.append(a)
				args_out.append(_format_arg(a))
			var op_col := "#f2c14e" if op.begins_with(".") else "#4dd7ff"
			var arg_str := ("　" + ", ".join(args_out)) if not args_out.is_empty() else ""
			var bp_on := _is_breakpoint(label, i)
			var bp_txt := "●" if bp_on else "○"
			var bp_col := "#ff7b72" if bp_on else "#3a4a60"
			lines.append("[url=bp:%d][color=%s]%s[/color][/url] [color=#64758c]%02d[/color]  [color=%s]%s[/color]%s" % [
				i, bp_col, bp_txt, i + 1, op_col, _bb_escape(op), arg_str])
		if not text_refs.is_empty():
			lines.append("")
			lines.append("[color=#f2c14e]引用文本[/color]")
			for t in text_refs:
				lines.append(_text_link(t))
				lines.append("[color=#c9d6e6]%s[/color]" % _display_text(str((_texts_data[t] as Dictionary).get("text", ""))))
				lines.append("")
	elif _movements_data.has(label):
		var mrec: Dictionary = _movements_data[label]
		var steps: Array = mrec.get("steps", [])
		lines.append("[color=#7f92aa][font_size=11]移动脚本 · %s:%d · %d 步[/font_size][/color]" % [
			str(mrec.get("file", "")), int(mrec.get("line", 0)), steps.size()])
		lines.append("")
		lines.append("[color=#f2c14e]动作[/color]")
		for i in steps.size():
			var st: Array = steps[i]
			var parts: Array[String] = []
			for j in range(1, st.size()):
				parts.append(_bb_escape(str(st[j])))
			lines.append("[color=#64758c]%02d[/color]  [color=#7fd1a0]%s[/color]%s" % [
				i + 1, _bb_escape(str(st[0])), ("　" + ", ".join(parts)) if not parts.is_empty() else ""])
	elif _tables_data.has(label):
		var trec: Dictionary = _tables_data[label]
		var entries: Array = trec.get("entries", [])
		var is_ms := str(trec.get("kind", "")) == "map_scripts"
		lines.append("[color=#7f92aa][font_size=11]%s · %s:%d · %d 项[/font_size][/color]" % [
			"地图脚本表" if is_ms else "数据表", str(trec.get("file", "")), int(trec.get("line", 0)), entries.size()])
		lines.append("")
		lines.append("[color=#f2c14e]%s[/color]" % ("脚本表项" if is_ms else "数据项"))
		for i in entries.size():
			var ent: Array = entries[i]
			if ent.is_empty():
				continue
			var op := str(ent[0])
			var parts: Array[String] = []
			for j in range(1, ent.size()):
				parts.append(_format_arg(str(ent[j])))
			var op_col := "#f2c14e" if op.begins_with(".") else "#4dd7ff"
			lines.append("[color=#64758c]%02d[/color]  [color=%s]%s[/color]%s" % [
				i + 1, op_col, _bb_escape(op), ("　" + ", ".join(parts)) if not parts.is_empty() else ""])
	elif _texts_data.has(label):
		var trec2: Dictionary = _texts_data[label]
		lines.append("[color=#7f92aa][font_size=11]文本 · %s:%d[/font_size][/color]" % [
			str(trec2.get("file", "")), int(trec2.get("line", 0))])
		lines.append("")
		lines.append("[color=#e8eef7]%s[/color]" % _display_text(str(trec2.get("text", ""))))
	else:
		lines.append("")
		lines.append("[color=#ff8c66]未找到该标签的脚本数据。[/color]")
	return "\n".join(lines)

# ---------------------------------------------------------------------------
# 脚本解释器运行面板
# ---------------------------------------------------------------------------

func _on_run_pressed() -> void:
	if _last_script_label == "":
		return
	if _right_view == "script" or _right_view == "run":
		_start_run(_last_script_label)

func _start_run(label: String) -> void:
	_ensure_scripts_loaded()
	if _vm == null:
		_vm = ScriptVM.new()
	_sync_breakpoints()
	var map_name := str(_current_data.get("name", ""))
	# rival_name 不传：脚本 VM 按主角性别派生（男 MAY / 女 BRENDAN，原版无独立对手名字段）
	var state := {"map": map_name, "player_name": "BRENDAN"}
	var warps: Array = _current_data.get("warp_events", [])
	if not warps.is_empty() and warps[0] is Dictionary:
		state["player_x"] = int((warps[0] as Dictionary).get("x", 0))
		state["player_y"] = int((warps[0] as Dictionary).get("y", 0))
	_run_entry_label = label
	_run_gba_list.clear()
	_run_gba_index = 0
	_debug_snapshots.clear()
	_vm.start(label, state)
	_debug_snapshots.append(_vm.snapshot())
	_vm.run(20000)
	_show_run_view()
	_render_run()

func _on_choice_pressed(index: int) -> void:
	if _vm == null or _vm.status != "waiting_input":
		return
	_push_debug_snapshot()
	_vm.choose(index)
	_vm.run(20000)
	_render_run()

func _push_debug_snapshot() -> void:
	if _vm == null:
		return
	_debug_snapshots.append(_vm.snapshot())
	if _debug_snapshots.size() > 120:
		_debug_snapshots.pop_front()

func _on_debug_step() -> void:
	if _vm == null or (_vm.status != "paused" and _vm.status != "running"):
		return
	_push_debug_snapshot()
	_vm.step_one()
	_render_run()

func _on_debug_over() -> void:
	if _vm == null or (_vm.status != "paused" and _vm.status != "running"):
		return
	_push_debug_snapshot()
	_vm.step_over()
	_render_run()

func _on_debug_continue() -> void:
	if _vm == null or _vm.status != "paused":
		return
	_push_debug_snapshot()
	_vm.run(20000)
	_render_run()

func _on_debug_rewind() -> void:
	if _vm == null or _debug_snapshots.is_empty():
		return
	var snap: Dictionary = _debug_snapshots.pop_back() as Dictionary
	_vm.restore(snap)
	if _vm.status == "running":
		_vm.status = "paused"
		_vm.end_reason = "rewind"
	_render_run()

func jump_to_label(label: String) -> bool:
	_ensure_scripts_loaded()
	var target := label.strip_edges()
	if target == "" or not _scripts_data.has(target):
		return false
	if _debug_jump_edit != null:
		_debug_jump_edit.text = target
	_start_run(target)
	return true

func _on_debug_jump() -> void:
	if _debug_jump_edit == null:
		return
	var target := _debug_jump_edit.text.strip_edges()
	if target == "":
		return
	if not jump_to_label(target):
		_debug_jump_edit.add_theme_color_override("font_color", Color("#ff7b72"))
		_debug_jump_edit.tooltip_text = "找不到脚本标签：" + target
		return
	_debug_jump_edit.remove_theme_color_override("font_color")

func _cmd_plain(c: Array) -> String:
	var parts: Array[String] = []
	for i in c.size():
		parts.append(str(c[i]))
	return " ".join(parts)

func _render_run() -> void:
	if _vm == null:
		return
	for c in _run_choices.get_children():
		_run_choices.remove_child(c)
		c.queue_free()
	var prev_gba_count := _run_gba_list.size()
	_run_gba_list.clear()
	var gba_cursor := 0
	var lines: Array[String] = []
	lines.append("[font_size=17][color=#f2c14e]%s[/color][/font_size]" % _bb_escape(_run_entry_label))
	match _vm.status:
		"waiting_input":
			lines.append("[color=#4dd7ff]⏸ 等待选择 · 已执行 %d 步[/color]" % _vm.steps)
		"paused":
			lines.append("[color=#ffb86b]⏸ 暂停（%s）· 已执行 %d 步[/color]" % [_end_reason_cn(_vm.end_reason), _vm.steps])
		"finished":
			lines.append("[color=#7fd1a0]■ 运行结束（%s）· 共 %d 步[/color]" % [_end_reason_cn(_vm.end_reason), _vm.steps])
		"error":
			lines.append("[color=#ff7b72]✖ 运行出错（%s）：%s[/color]" % [_vm.end_reason, _bb_escape(_vm.error_message)])
		_:
			lines.append("[color=#8a9bb3]状态：%s · %d 步[/color]" % [_vm.status, _vm.steps])
	if _vm.status == "paused":
		var pos := "位置　%s · 指令 %d · 调用栈 %d" % [_bb_escape(_vm.current_label), _vm.pc + 1, _vm.call_stack.size()]
		if _vm.pc >= 0 and _vm.pc < _vm.current_cmds.size():
			var nxt: Array = _vm.current_cmds[_vm.pc] as Array
			pos += "　下一指令　%s" % _bb_escape(_cmd_plain(nxt))
		lines.append("[color=#9fb3cc][font_size=11]%s[/font_size][/color]" % pos)
	lines.append("")
	for entry in _vm.log:
		var e := entry as Dictionary
		match str(e.get("kind", "")):
			"say":
				lines.append("[color=#7f92aa][font_size=11]%s[/font_size][/color]" % _say_style_cn(str(e.get("style", "dialog"))))
				lines.append("[color=#e8eef7]%s[/color]" % _bb_escape(str(e.get("text", ""))))
				var gba_hex := str(e.get("gba", ""))
				if gba_hex != "":
					_run_gba_list.append({
						"label": str(e.get("label", "")),
						"text": str(e.get("text", "")),
						"gba": gba_hex,
					})
					lines.append("[url=gba:%d][color=#6f87a3][font_size=10]GBA %s[/font_size][/color][/url]" % [gba_cursor, _format_gba_preview(gba_hex)])
					gba_cursor += 1
				lines.append("")
			"choose":
				lines.append("[color=#f2c14e]▸ 选择：%s[/color]" % _bb_escape(str(e.get("text", ""))))
			"item", "party":
				lines.append("[color=#7fd1a0]◆ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"battle":
				lines.append("[color=#ffb86b]⚔ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"warp":
				lines.append("[color=#4dd7ff]➜ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"weather":
				lines.append("[color=#9fd4ff]☁ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"money", "coins":
				lines.append("[color=#f2c14e]● %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"shop":
				lines.append("[color=#c9d6e6]▤ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"move":
				lines.append("[color=#8a9bb3][font_size=11]↳ %s[/font_size][/color]" % _bb_escape(str(e.get("text", ""))))
			"info":
				lines.append("[color=#8a9bb3]· %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"error":
				lines.append("[color=#ff7b72]✖ %s[/color]" % _bb_escape(str(e.get("text", ""))))
			"breakpoint":
				lines.append("[color=#ffb86b]● 命中断点：%s[/color]" % _bb_escape(str(e.get("text", ""))))
			"start":
				pass
	# 状态摘要（变量与标志监视）
	lines.append("")
	lines.append("[color=#f2c14e]状态监视[/color]")
	var tv: Dictionary = _vm.touched_vars
	if tv.is_empty():
		lines.append("[color=#64758c]变量无变化[/color]")
	else:
		var vparts: Array[String] = []
		var vkeys: Array = tv.keys()
		for i in mini(vkeys.size(), 24):
			var k := str(vkeys[i])
			vparts.append("%s = %d" % [k, int(tv[vkeys[i]])])
		if vkeys.size() > 24:
			vparts.append("…另 %d 项" % (vkeys.size() - 24))
		lines.append("[color=#9fb3cc]变量　[/color][color=#e8eef7]%s[/color]" % "　".join(vparts))
	var tf: Dictionary = _vm.touched_flags
	if not tf.is_empty():
		var fparts: Array[String] = []
		var fkeys: Array = tf.keys()
		for i in mini(fkeys.size(), 12):
			var fk := str(fkeys[i])
			fparts.append(("＋" if bool(tf[fkeys[i]]) else "－") + fk)
		if fkeys.size() > 12:
			fparts.append("…另 %d 项" % (fkeys.size() - 12))
		lines.append("[color=#9fb3cc]标志　[/color][color=#c9d6e6]%s[/color]" % "　".join(fparts))
	var bparts: Array[String] = []
	for bk in _vm.bag.keys():
		bparts.append("%s ×%d" % [_vm._item_display(str(bk)), int(_vm.bag[bk])])
	if not bparts.is_empty():
		lines.append("[color=#9fb3cc]背包　[/color][color=#e8eef7]%s[/color]" % "　".join(bparts))
	if _vm.money != 3000:
		lines.append("[color=#9fb3cc]金钱　[/color][color=#e8eef7]$%d[/color]" % _vm.money)
	if not _vm.party.is_empty():
		var pparts: Array[String] = []
		for pm in _vm.party:
			if pm is Dictionary:
				pparts.append("%s Lv.%d" % [str((pm as Dictionary).get("nickname", "?")), int((pm as Dictionary).get("level", 0))])
		lines.append("[color=#9fb3cc]队伍　[/color][color=#e8eef7]%s[/color]" % "　".join(pparts))

	if _vm.status == "waiting_input":
		var opts: Array = _vm.input_options
		lines.append("")
		lines.append("[color=#4dd7ff]请选择：[/color]")
		for i in opts.size():
			var opt := opts[i] as Dictionary
			var b := Button.new()
			b.text = str(opt.get("text", "?"))
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 30)
			b.add_theme_font_size_override("font_size", 13)
			b.pressed.connect(_on_choice_pressed.bind(i))
			_run_choices.add_child(b)
	_run_label.text = "\n".join(lines)
	_update_debug_controls()
	if _run_gba_list.is_empty():
		_run_gba_index = 0
		if _run_gba_panel != null:
			_run_gba_panel.visible = false
	else:
		if prev_gba_count > 0 and _run_gba_list.size() > prev_gba_count:
			_run_gba_index = _run_gba_list.size() - 1
		_run_gba_index = clampi(_run_gba_index, 0, _run_gba_list.size() - 1)
		if _run_gba_panel != null:
			_run_gba_panel.visible = _right_view == "run"
		_refresh_gba_panel()
	if _vm.status == "waiting_input":
		call_deferred("_scroll_run_bottom")
	else:
		_run_scroll.scroll_vertical = 0

func _update_debug_controls() -> void:
	if _debug_bar == null:
		return
	var st := str(_vm.status) if _vm != null else "idle"
	var can_step := st == "paused" or st == "running"
	_debug_step_btn.disabled = not can_step
	_debug_over_btn.disabled = not can_step
	_debug_continue_btn.disabled = st != "paused"
	_debug_rewind_btn.disabled = _debug_snapshots.is_empty()

func _on_gba_nav(delta: int) -> void:
	if _run_gba_list.is_empty():
		return
	_select_gba_index(clampi(_run_gba_index + delta, 0, _run_gba_list.size() - 1))

func _select_gba_index(idx: int) -> void:
	if idx < 0 or idx >= _run_gba_list.size():
		return
	_run_gba_index = idx
	_refresh_gba_panel()

func _refresh_gba_panel() -> void:
	if _run_gba_panel == null or _run_gba_list.is_empty():
		return
	var item := _run_gba_list[_run_gba_index] as Dictionary
	var count := _run_gba_list.size()
	_run_gba_index_label.text = "%d / %d" % [_run_gba_index + 1, count]
	_run_gba_prev_btn.disabled = _run_gba_index <= 0
	_run_gba_next_btn.disabled = _run_gba_index >= count - 1
	_run_gba_msg_label.text = "对话　" + str(item.get("text", "")).replace("\n", " ")
	_run_gba_msg_label.tooltip_text = str(item.get("text", ""))
	var hex_str := str(item.get("gba", ""))
	var bytes := ScriptVM._hex_bytes(hex_str)
	var total := bytes.size()
	for c in _run_gba_hex_box.get_children():
		_run_gba_hex_box.remove_child(c)
		c.queue_free()
	var rows := int(ceil(float(total) / 8.0))
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		var off := _label("%04X" % (r * 8), 11, C_DIM)
		off.custom_minimum_size = Vector2(40, 0)
		row.add_child(off)
		for k in 8:
			var idx := r * 8 + k
			var cell_text := ""
			var cell_color := C_DIM
			if idx < total:
				var bval := int(bytes[idx])
				cell_text = "%02X" % bval
				if bval == 0xFF:
					cell_color = C_GOLD
				elif bval == 0xFC or bval == 0xFD or bval == 0xF9 or bval == 0xFA or bval == 0xFB or bval == 0xFE:
					cell_color = C_ACCENT
				else:
					cell_color = C_TEXT
			var cell := _label(cell_text, 11, cell_color)
			cell.custom_minimum_size = Vector2(23, 0)
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(cell)
		_run_gba_hex_box.add_child(row)

	for c in _run_gba_token_box.get_children():
		_run_gba_token_box.remove_child(c)
		c.queue_free()
	var tokens: Array = []
	if _vm != null:
		tokens = _vm.tokenize_gba_text(bytes)
	var decoded := ""
	for tok in tokens:
		var td := tok as Dictionary
		decoded += str(td.get("text", ""))
		var trow := HBoxContainer.new()
		trow.add_theme_constant_override("separation", 6)
		var o := _label("%04X" % int(td.get("offset", 0)), 10, C_DIM)
		o.custom_minimum_size = Vector2(36, 0)
		trow.add_child(o)
		var h := _label(str(td.get("hex", "")), 10, C_ACCENT)
		h.custom_minimum_size = Vector2(64, 0)
		trow.add_child(h)
		var desc := _gba_token_desc(td)
		var d := _label(desc, 10, C_TEXT)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.clip_text = true
		d.tooltip_text = desc
		trow.add_child(d)
		_run_gba_token_box.add_child(trow)

	_run_gba_hex_box.tooltip_text = "解码：" + decoded
	var eos := total > 0 and int(bytes[total - 1]) == 0xFF
	var round_ok := false
	if _vm != null:
		round_ok = _vm.encode_gba_text(decoded, true) == bytes
	_run_gba_meta_label.text = "共 %d 字节 · %s · 重编码%s" % [
		total,
		"含结束符 FF" if eos else "未以 FF 结束",
		"一致" if round_ok else "不一致",
	]

func _gba_token_desc(td: Dictionary) -> String:
	var kind := str(td.get("kind", ""))
	var t := str(td.get("text", ""))
	match kind:
		"char":
			return "字符 '%s'" % t.replace("'", "’")
		"escape":
			if t == "\\n":
				return "换行 \\n"
			if t == "\\p":
				return "翻页 \\p"
			return "滚动 \\l"
		"placeholder":
			return "占位符 " + t
		"control":
			return "控制码 " + t
		"symbol", "multi":
			return "符号 " + t
		"eos":
			return "结束符 EOS（FF）"
		"unknown":
			return "未知字节 " + t
	return t

func _format_gba_preview(hex: String) -> String:
	var bytes: PackedStringArray = []
	var total := int(hex.length() / 2)
	var shown := mini(total, 8)
	for i in shown:
		bytes.append(hex.substr(i * 2, 2))
	var out := " ".join(bytes)
	if total > shown:
		out += " …"
	return out + "（%d 字节）" % total

func _scroll_run_bottom() -> void:
	if _run_scroll != null:
		_run_scroll.scroll_vertical = int(_run_scroll.get_v_scroll_bar().max_value)

func _end_reason_cn(reason: String) -> String:
	match reason:
		"end": return "END"
		"return": return "RETURN"
		"end_of_script": return "脚本末尾"
		"step_limit": return "步数上限"
		"breakpoint": return "断点"
		"step": return "单步"
		"rewind": return "回退"
	return reason

func _say_style_cn(style: String) -> String:
	match style:
		"sign": return "告示"
		"npc": return "NPC"
		"trainer": return "训练家"
		"yesno": return "询问"
		"auto": return "提示"
		"braille": return "盲文"
		"pokenav": return "领航"
		"dialog": return "对话"
	return style

# ---------------------------------------------------------------------------
# 右侧信息面板
# ---------------------------------------------------------------------------

func _cn_weather(w: String) -> String:
	if WEATHER_CN.has(w):
		return "%s（%s）" % [str(WEATHER_CN[w]), w]
	return w

func _cn_type(t: String) -> String:
	if MAPTYPE_CN.has(t):
		return "%s（%s）" % [str(MAPTYPE_CN[t]), t]
	return t

func _species_name(id: String) -> String:
	var sp: Dictionary = (_names.get("species", {}) as Dictionary).get(id, {})
	return str(sp.get("name", id))

func _update_info(entry: Dictionary, data: Dictionary) -> void:
	var lines: Array[String] = []
	var map_name := str(data.get("name", entry.get("name", "")))
	var map_id := str(data.get("id", entry.get("id", "")))
	var w := int(data.get("width", 0))
	var h := int(data.get("height", 0))
	lines.append("[font_size=20][color=#f2c14e]%s[/color][/font_size]" % map_name)
	lines.append("[color=#7f92aa][font_size=11]%s · %s[/font_size][/color]" % [map_id, str(data.get("layout", ""))])

	# 基本信息
	lines.append("")
	lines.append("[color=#f2c14e]基本信息[/color]")
	lines.append("尺寸　[color=#ffffff]%d × %d[/color]（%d 格）" % [w, h, w * h])
	lines.append("图块　[color=#ffffff]%s + %s[/color]（图集 %s）" % [
		str(data.get("primary", "")), str(data.get("secondary", "")), str(data.get("atlas", ""))])
	lines.append("类型　%s" % _cn_type(str(data.get("map_type", ""))))
	lines.append("天气　%s" % _cn_weather(str(data.get("weather", ""))))
	lines.append("音乐　[color=#9fb3cc]%s[/color]" % str(data.get("music", "")))
	lines.append("区域　[color=#9fb3cc]%s[/color]" % str(data.get("region_map_section", "")))
	var flags: Array[String] = []
	if bool(data.get("allow_running", false)):
		flags.append("可跑步")
	if bool(data.get("allow_cycling", false)):
		flags.append("可骑车")
	if bool(data.get("allow_escaping", false)):
		flags.append("可逃脱")
	if bool(data.get("requires_flash", false)):
		flags.append("需要闪光")
	if bool(data.get("show_map_name", false)):
		flags.append("显示地名")
	if not flags.is_empty():
		lines.append("特性　[color=#9fb3cc]%s[/color]" % " · ".join(flags))

	var obj: Array = data.get("object_events", [])
	var warps: Array = data.get("warp_events", [])
	var coords: Array = data.get("coord_events", [])
	var bgs: Array = data.get("bg_events", [])
	lines.append("")
	lines.append("[color=#f2c14e]地图事件[/color]")
	lines.append("[color=#4dd7ff]●[/color] 物件 %d　[color=#ffd166]◆[/color] 传送 %d　[color=#ff8c33]▢[/color] 触发 %d　[color=#c78cff]■[/color] 告示 %d" % [
		obj.size(), warps.size(), coords.size(), bgs.size()])
	var conns_val = data.get("connections", [])
	var conns: Array = conns_val if conns_val is Array else []
	if not conns.is_empty():
		var parts: Array[String] = []
		for c in conns:
			if c is Dictionary:
				var cc := c as Dictionary
				parts.append("%s %s（偏移 %d）" % [
					str(DIR_CN.get(str(cc.get("direction", "")), str(cc.get("direction", "")))),
					str(cc.get("map", "")), int(cc.get("offset", 0))])
		lines.append("[color=#8a9bb3]连接　[/color]%s" % "；".join(parts))

	# 地图脚本
	lines.append("")
	lines.append("[color=#f2c14e]地图脚本[/color]")
	var ms_label := map_name + "_MapScripts"
	var ms: Dictionary = _tables_data.get(ms_label, {})
	if ms.is_empty():
		lines.append("[color=#64758c]该地图没有地图脚本表。[/color]")
	else:
		lines.append("脚本表　%s" % _label_link(ms_label))
		var ms_entries: Array = ms.get("entries", [])
		var ms_shown := 0
		for me in ms_entries:
			var arr := me as Array
			if arr.size() >= 3 and str(arr[0]) == "map_script":
				lines.append("　[color=#8a9bb3]%s[/color] → %s" % [
					str(arr[1]), _label_link(str(arr[2]))])
				ms_shown += 1
			elif arr.size() >= 4 and str(arr[0]) == "map_script_2":
				ms_shown += 1
		if ms_shown > 0:
			lines.append("[color=#64758c]　共 %d 个脚本钩子（含条件表）[/color]" % ms_shown)
	lines.append("[color=#64758c][font_size=11]点击地图上的物件 / 告示 / 触发标记，或上方脚本标签，可打开事件脚本查看器。[/font_size][/color]")

	# 野生遭遇
	lines.append("")
	lines.append("[color=#f2c14e]野生遭遇[/color]")
	var enc: Dictionary = (_wild.get("maps", {}) as Dictionary).get(map_id, {})
	if enc.is_empty():
		lines.append("[color=#64758c]该地图没有野生宝可梦遭遇数据。[/color]")
	else:
		lines.append(_encounter_bb("land_mons", "草地（走动）", enc.get("land_mons", {})))
		lines.append(_encounter_bb("water_mons", "水面（冲浪）", enc.get("water_mons", {})))
		lines.append(_encounter_bb("rock_smash_mons", "岩石（碎岩）", enc.get("rock_smash_mons", {})))
		var fishing: Dictionary = enc.get("fishing_mons", {})
		if not fishing.is_empty():
			var groups: Dictionary = fishing.get("groups", {})
			for g in ["old_rod", "good_rod", "super_rod"]:
				if groups.has(g):
					var slots: Array = groups[g]
					var total := 0
					for s in slots:
						total += int((s as Dictionary).get("chance", 0))
					lines.append("[color=#7fb2e5]%s[/color]　[color=#64758c]合计 %d%%[/color]" % [str(FISH_CN.get(g, g)), total])
					for s in slots:
						lines.append(_mon_line(s as Dictionary))

	lines.append("")
	lines.append("[color=#64758c][font_size=11]碰撞与事件标记可通过工具栏切换；悬停格子查看元瓦片编号与高度。[/font_size][/color]")
	_info_label.text = "\n".join(lines)

func _encounter_bb(_key: String, title: String, method: Dictionary) -> String:
	if method.is_empty():
		return ""
	var mons: Array = method.get("mons", [])
	if mons.is_empty():
		return ""
	var out: Array[String] = []
	out.append("[color=#7fd1a0]%s[/color]　[color=#64758c]遭遇率 %d%%[/color]" % [title, int(method.get("rate", 0))])
	for m in mons:
		out.append(_mon_line(m as Dictionary))
	return "\n".join(out)

func _mon_line(mon: Dictionary) -> String:
	var sp := str(mon.get("species", ""))
	var lv_min := int(mon.get("min_level", 1))
	var lv_max := int(mon.get("max_level", lv_min))
	var lv_txt := "Lv.%d" % lv_min if lv_min == lv_max else "Lv.%d–%d" % [lv_min, lv_max]
	var disp := _species_name(sp)
	var sp_txt := "[url=species:%s][color=#e8eef7]%-11s[/color][/url]" % [_bb_escape(sp), _bb_escape(disp)] if _species_index.has(sp) else "[color=#e8eef7]%-11s[/color]" % _bb_escape(disp)
	return "　%s [color=#8a9bb3]%s[/color] [color=#f2c14e]%d%%[/color]" % [
		sp_txt, lv_txt, int(mon.get("chance", 0))]

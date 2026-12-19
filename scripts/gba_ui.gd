extends Control

## 主界面 GBA 240×160 前端（原版绿宝石风格）：窗口 / 菜单光标 / 列表翻页 / 详情滚动 / 设置选择器。
## 数据与业务逻辑复用 main.gd（其桌面控件保留在隐藏的 DesktopLayer 中作为兼容层）。

const BattleItems = preload("res://scripts/battle_items.gd")
const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleCalc = preload("res://scripts/battle_calc.gd")
const OVERWORLD_SCENE := "res://scenes/overworld.tscn"

const W := 240
const H := 160
const BAR_H := 15
const BODY_Y := 15
const BODY_H := 121
const FOOT_Y := 136
const FOOT_H := 24
const ROW_H := 15
const LIST_ROWS := 8
const LIST_ROWS_SEARCH := 7

const C_BG := Color("#060e14")
const C_WIN := Color("#0c2028")
const C_WIN_LIGHT := Color("#183844")
const C_BAR := Color("#1a3c4c")
const C_EDGE := Color("#e8f0f0")
const C_EDGE_DIM := Color("#6c94a4")
const C_TEXT := Color("#f8f8f8")
const C_MUTED := Color("#a8c4d0")
const C_GOLD := Color("#f8d030")
const C_SEL_BG := Color("#214c64")
const C_SEL_TEXT := Color("#ffe860")
const C_CURSOR := Color("#f85830")
const C_DIM := Color("#648898")
const C_GREEN := Color("#78d890")
const C_RED := Color("#f86858")

class GbaRow extends Control:
	var label_text: String = ""
	var selected: bool = false
	var is_cursor: bool = true
	var center: bool = false
	var text_color: Color = Color(0, 0, 0, 0)
	var fnt: Font = null
	var font_size: int = 11
	var on_press: Callable = Callable()

	func _ready() -> void:
		if on_press.is_valid():
			mouse_filter = Control.MOUSE_FILTER_STOP
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		else:
			mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _fit(t: String, max_w: float, fs: int) -> String:
		if fnt == null:
			return t
		if fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
			return t
		var out := t
		while out.length() > 1 and fnt.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
			out = out.substr(0, out.length() - 1)
		return out + "…"

	func _draw() -> void:
		if selected:
			draw_rect(Rect2(0, 0, size.x, size.y), Color("#214c64"))
			draw_rect(Rect2(0, 0, 2, size.y), Color("#f8d030"))
		if fnt == null:
			return
		var col := text_color if text_color.a > 0.0 else (Color("#ffe860") if selected else Color("#f8f8f8"))
		var tx := 4.0
		var avail := size.x - 8.0
		if is_cursor:
			if selected:
				draw_string(fnt, Vector2(2, size.y - 3.0), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#f85830"))
			tx = 14.0
			avail = size.x - tx - 3.0
		var t := _fit(label_text, avail, font_size)
		if center:
			var tw := fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(fnt, Vector2((size.x - tw) * 0.5, size.y - 3.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
		else:
			draw_string(fnt, Vector2(tx, size.y - 3.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				if on_press.is_valid():
					on_press.call()
				accept_event()

class GbaArrow extends Control:
	var dir: int = 1
	var on_press: Callable = Callable()
	var hovered: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void:
			hovered = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hovered = false
			queue_redraw())

	func _draw() -> void:
		draw_rect(Rect2(0, 1, size.x, size.y - 2), Color("#183844"))
		draw_rect(Rect2(0, 1, size.x, size.y - 2), Color("#6c94a4"), false, 1.0)
		var col := Color("#ffe860") if hovered else Color("#f8d030")
		var cy := size.y * 0.5
		var pts := PackedVector2Array()
		if dir < 0:
			pts = PackedVector2Array([Vector2(size.x - 4, cy - 4), Vector2(size.x - 4, cy + 4), Vector2(4, cy)])
		else:
			pts = PackedVector2Array([Vector2(4, cy - 4), Vector2(4, cy + 4), Vector2(size.x - 4, cy)])
		draw_colored_polygon(pts, col)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				if on_press.is_valid():
					on_press.call()
				accept_event()

const MENU_ITEMS: Array = [
	{"key": "maps", "label": "地图浏览", "desc": "丰缘 518 张地图：画布 / 事件脚本 / 野生遭遇"},
	{"key": "pokemon", "label": "宝可梦图鉴", "desc": "386 只宝可梦：能力 / 进化 / 招式 / 分布"},
	{"key": "trainers", "label": "训练家图鉴", "desc": "854 名训练家与队伍配置"},
	{"key": "items", "label": "道具图鉴", "desc": "310 种道具：分类 / 携带效果 / 价格"},
	{"key": "texts", "label": "文本表", "desc": "7955 条文本：GBA 字节与控制码"},
	{"key": "calc", "label": "培育计算", "desc": "能力值 / 个体努力 / 孵蛋模拟"},
	{"key": "battle", "label": "战斗计算", "desc": "伤害 / 捕捉 / 经验（对齐 pokeemerald）"},
	{"key": "sim", "label": "1v1 对战模拟", "desc": "回合制单打：状态 / 日志 / 设置"},
	{"key": "sim2", "label": "2v2 对战模拟", "desc": "双打 4 槽位：状态 / 日志 / 设置"},
]

const STAT_NAMES := ["HP", "攻击", "防御", "特攻", "特防", "速度"]

var main: Control
var _internal_nav: bool = false

var _page: String = "menu"
var _sub: String = ""
var _back_page: String = "menu"

var _list_idx: int = 0
var _list_scroll: int = 0
var _list_rows: int = LIST_ROWS
var _query: String = ""
var _filter_cat: String = ""
var _detail_key: String = ""
var _detail_idx: int = 0
var _saved_scroll: int = 0
var _same_page_refresh: bool = false
var _searching: bool = false
var _search_match_label: Label = null

var _texts_cache: Array = []
var _texts_cache_query: String = "@@init@@"
var _texts_loaded_once: bool = false
var _trainer_cache: Array = []
var _trainer_cache_query: String = "@@init@@"

var _calc_page: int = 0
var _calc_sel: int = 0
var _calc_edit_ev: bool = false
var _calc_species: String = ""
var _calc_level: int = 100
var _calc_nature: String = "HARDY"
var _calc_ivs: Dictionary = {}
var _calc_evs: Dictionary = {}

var _battle_sub: int = 0
var _battle_sel: int = 0
var _battle_scroll: int = 0
var _battle_pick_kind: String = ""
var _battle_pick_side: String = ""

var _sim_sub: int = 0
var _sim_sel: int = 0
var _sim_pick_kind: String = ""
var _sim_pick_slot: String = ""
var _sim_seed: int = 7

var _sim2_sub: int = 0
var _sim2_sel: int = 0
var _sim2_scroll: int = 0
var _sim2_pick_kind: String = ""
var _sim2_pick_slot: String = ""
var _sim2_seed: int = 7

var _ui_font: Font
var _root: Control
var _body: Control
var _rows_box: Control
var _text_scroll: ScrollContainer
var _bar_title: Label
var _bar_right: Label
var _foot_label: Label
var _search_edit: LineEdit

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_ui_font = _load_ui_font()
	_root = Control.new()
	_root.name = "GbaRoot"
	_root.size = Vector2(W, H)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_search_edit = LineEdit.new()
	_search_edit.name = "GbaSearch"
	_search_edit.position = Vector2(4, 42)
	_search_edit.size = Vector2(W - 8, 24)
	_search_edit.visible = false
	_search_edit.z_index = 10
	_search_edit.max_length = 32
	_search_edit.clear_button_enabled = false
	_search_edit.add_theme_font_override("font", _ui_font)
	_search_edit.add_theme_font_size_override("font_size", 12)
	_search_edit.add_theme_color_override("font_color", C_TEXT)
	_search_edit.add_theme_color_override("font_placeholder_color", C_DIM)
	_search_edit.add_theme_color_override("caret_color", C_GOLD)
	_search_edit.add_theme_stylebox_override("normal", _search_sb(C_WIN, C_GOLD))
	_search_edit.add_theme_stylebox_override("focus", _search_sb(C_WIN_LIGHT, C_GOLD))
	_search_edit.text_changed.connect(_on_query_changed)
	_search_edit.text_submitted.connect(_on_query_submitted)
	add_child(_search_edit)
	_rebuild()
	# 从原版地图漫游（Esc）返回主界面时，直接停在上次所在的地图页
	if Engine.has_meta("overworld_return_map"):
		var rm := str(Engine.get_meta("overworld_return_map"))
		Engine.set_meta("overworld_return_map", "")
		if rm != "" and main != null and main.has_method("select_map_by_name"):
			main.call("select_map_by_name", rm)
			_page = "maps"
			_back_page = "menu"
			_same_page_refresh = false
			_rebuild()

# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

func _load_ui_font() -> Font:
	if ResourceLoader.exists("res://assets/fonts/NotoSansCJK-Regular.ttc"):
		var f = load("res://assets/fonts/NotoSansCJK-Regular.ttc")
		if f is Font:
			return f as Font
	var fb := ThemeDB.fallback_font
	if fb != null:
		return fb
	return SystemFont.new()

func _sb(bg: Color, border: Color, bw: int = 1, radius: int = 2, pad: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	return sb

func _search_sb(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb

func _mk_label(text: String, size: int, color: Color, pos: Vector2, sz: Vector2, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.clip_text = false
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _ui_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _gba_bb(t: String) -> String:
	var re := RegEx.new()
	re.compile("\\[font_size=(\\d+)\\]")
	var out := ""
	var last := 0
	for m in re.search_all(t):
		out += t.substr(last, m.get_start() - last)
		var sz := int(m.get_string(1))
		var ns := clampi(int(round(float(sz) * 0.78)), 9, 14)
		out += "[font_size=%d]" % ns
		last = m.get_end()
	out += t.substr(last)
	return out

func _line_escape(s: String) -> String:
	return s.replace("[", "[lb]")

func _wrap_bb_escape(s: String) -> String:
	return s.replace("[", "[lb]")

func _species_name_of(key: String) -> String:
	var rec: Dictionary = (main.get("_species_index") as Dictionary).get(key, {}) as Dictionary
	return str(rec.get("name", key))

func _nature_short(nature_name: String) -> String:
	var rec: Dictionary = BreedingCalc.nature_info(nature_name)
	return "%s %s" % [str(rec.get("cn", "")), str(rec.get("name", nature_name))]

func _nature_effect(nature_name: String) -> String:
	return BreedingCalc.nature_effect_text(nature_name)

func _status_label(key: String) -> String:
	for s_v in BattleCalc.STATUSES:
		var sa: Array = s_v as Array
		if str(sa[0]) == key:
			return str(sa[1])
	return key

func _weather_label(key: String) -> String:
	for w_v in BattleCalc.WEATHERS:
		var wa: Array = w_v as Array
		if str(wa[0]) == key:
			return str(wa[1])
	return key

func _item_label(key: String) -> String:
	if key == "" or key == "NONE":
		return "不携带"
	return BattleItems.item_cn(key)

# ---------------------------------------------------------------------------
# 界面框架
# ---------------------------------------------------------------------------

func _clear_ui() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	_body = null
	_rows_box = null
	_text_scroll = null
	_list_rows = LIST_ROWS
	_bar_title = null
	_bar_right = null
	_foot_label = null
	_search_match_label = null
	_search_edit.visible = false

func _frame_nodes(title: String, right: String, hint: String) -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.position = Vector2.ZERO
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	var bar := Panel.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(W, BAR_H)
	var bs := StyleBoxFlat.new()
	bs.bg_color = C_BAR
	bs.border_color = C_EDGE
	bs.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", bs)
	_root.add_child(bar)
	_bar_title = _mk_label(title, 11, C_TEXT, Vector2(5, 0), Vector2(158, BAR_H))
	bar.add_child(_bar_title)
	_bar_right = _mk_label(right, 11, C_GOLD, Vector2(160, 0), Vector2(76, BAR_H), HORIZONTAL_ALIGNMENT_RIGHT)
	bar.add_child(_bar_right)
	_body = Control.new()
	_body.position = Vector2(4, BODY_Y)
	_body.size = Vector2(W - 8, BODY_H)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_body)
	var foot := Panel.new()
	foot.position = Vector2(0, FOOT_Y)
	foot.size = Vector2(W, FOOT_H)
	var fs := StyleBoxFlat.new()
	fs.bg_color = C_WIN
	fs.border_color = C_EDGE
	fs.border_width_top = 1
	foot.add_theme_stylebox_override("panel", fs)
	_root.add_child(foot)
	_foot_label = Label.new()
	_foot_label.text = hint
	_foot_label.position = Vector2(4, 1)
	_foot_label.size = Vector2(W - 8, FOOT_H - 2)
	_foot_label.clip_text = false
	_foot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot_label.add_theme_font_override("font", _ui_font)
	_foot_label.add_theme_font_size_override("font_size", 9)
	_foot_label.add_theme_color_override("font_color", C_MUTED)
	_foot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(_foot_label)

func _begin_search() -> void:
	if not _list_page_active() or _page == "menu":
		return
	_searching = true
	_query = ""
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_rebuild()

func _cancel_search() -> void:
	_searching = false
	_query = ""
	_search_edit.release_focus()
	_rebuild()

func _end_search() -> void:
	_searching = false
	_search_edit.release_focus()
	_list_idx = 0
	_list_scroll = 0
	_rebuild()

func _on_query_changed(text: String) -> void:
	_query = text
	_list_idx = 0
	_list_scroll = 0
	if _searching:
		_update_search_match()
	else:
		_refresh_rows()

func _update_search_match() -> void:
	if _search_match_label == null:
		return
	var n := _current_filtered_items().size()
	_search_match_label.text = "匹配 %d 条    Enter 确认  Esc 取消" % n

func _on_query_submitted(_text: String) -> void:
	if _searching:
		_end_search()
		return
	if _search_edit.has_focus():
		_search_edit.release_focus()
	_list_idx = 0
	_list_scroll = 0
	var items := _current_filtered_items()
	if items.is_empty():
		_rebuild()
		return
	_list_activate(0)

func _build_search_overlay() -> void:
	var panel := Panel.new()
	panel.position = Vector2(0, BODY_Y)
	panel.size = Vector2(W, BODY_H)
	var ps := StyleBoxFlat.new()
	ps.bg_color = C_WIN
	ps.border_color = C_EDGE
	ps.border_width_top = 1
	ps.border_width_bottom = 1
	panel.add_theme_stylebox_override("panel", ps)
	_root.add_child(panel)
	var title := _mk_label("搜索", 11, C_GOLD, Vector2(6, 8), Vector2(120, 18))
	panel.add_child(title)
	var hint := _mk_label("中文 / 英文均可", 9, C_DIM, Vector2(100, 9), Vector2(134, 16), HORIZONTAL_ALIGNMENT_RIGHT)
	panel.add_child(hint)
	_search_edit.position = Vector2(4, 42)
	_search_edit.size = Vector2(W - 8, 24)
	_search_edit.placeholder_text = "输入关键词…"
	_search_edit.set_block_signals(true)
	_search_edit.text = _query
	_search_edit.set_block_signals(false)
	_search_edit.visible = true
	if _foot_label != null:
		_foot_label.text = "输入关键词后 Enter 确认  Esc 取消"
	_search_match_label = _mk_label("", 10, C_MUTED, Vector2(6, 74), Vector2(W - 12, 18))
	panel.add_child(_search_match_label)
	_update_search_match()
	call_deferred("_focus_search_edit")

func _focus_search_edit() -> void:
	if _search_edit != null and _search_edit.visible and _searching:
		_search_edit.grab_focus()
		_search_edit.set_caret_column(_search_edit.text.length())

func _add_search_button() -> void:
	if _searching:
		return
	if _foot_label != null:
		_foot_label.size = Vector2(184, FOOT_H - 2)
	var b := GbaRow.new()
	b.position = Vector2(190, FOOT_Y + 3)
	b.size = Vector2(46, 16)
	b.label_text = "搜索"
	b.center = true
	b.is_cursor = false
	b.text_color = C_GOLD
	b.fnt = _ui_font
	b.font_size = 10
	b.on_press = func() -> void:
		_begin_search()
	_root.add_child(b)

func _refresh_rows() -> void:
	if _rows_box == null:
		return
	_render_rows_for_page()

func _list_row_button(text: String, selected: bool, y: float, width: float = 222.0) -> GbaRow:
	var row := GbaRow.new()
	row.position = Vector2(2, y)
	row.size = Vector2(width, ROW_H)
	row.label_text = text
	row.selected = selected
	row.fnt = _ui_font
	row.font_size = 11
	return row

func _ensure_visible(idx: int, total: int, rows: int) -> void:
	if idx < _list_scroll:
		_list_scroll = idx
	if idx >= _list_scroll + rows:
		_list_scroll = idx - rows + 1
	_list_scroll = clampi(_list_scroll, 0, maxi(total - rows, 0))

func _add_scrollbar(total: int, rows: int, scroll: int) -> void:
	if total <= rows:
		return
	var track_h := float(rows * ROW_H)
	var bar_h := maxf(10.0, track_h * float(rows) / float(total))
	var max_scroll := float(maxi(total - rows, 1))
	var bar_y := (track_h - bar_h) * float(scroll) / max_scroll
	var host: Control = _rows_box if _rows_box != null else _body
	if host == null:
		return
	var track := ColorRect.new()
	track.color = C_WIN_LIGHT
	track.position = Vector2(228, 0)
	track.size = Vector2(2, track_h)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(track)
	var thumb := ColorRect.new()
	thumb.color = C_GOLD
	thumb.position = Vector2(228, bar_y)
	thumb.size = Vector2(2, bar_h)
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(thumb)

func _plain_row(text: String, y: float, color: Color = C_TEXT, size: int = 11) -> GbaRow:
	var row := GbaRow.new()
	row.position = Vector2(4, y)
	row.size = Vector2(W - 16, ROW_H)
	row.label_text = text
	row.selected = false
	row.is_cursor = false
	row.text_color = color
	row.fnt = _ui_font
	row.font_size = size
	_body.add_child(row)
	return row

func _add_arrow_button(text: String, pos: Vector2, cb: Callable) -> GbaArrow:
	var a := GbaArrow.new()
	a.dir = -1 if text == "◀" else 1
	a.position = pos
	a.size = Vector2(14, ROW_H)
	a.on_press = cb
	_body.add_child(a)
	return a

func _adjust_row(text: String, selected: bool, y: float, spin: bool, on_press: Callable, on_dec: Callable = Callable(), on_inc: Callable = Callable()) -> void:
	var w := 192.0 if spin else 222.0
	var row := _list_row_button(text, selected, y, w)
	row.on_press = on_press
	_body.add_child(row)
	if spin:
		_add_arrow_button("◀", Vector2(197, y), on_dec)
		_add_arrow_button("▶", Vector2(213, y), on_inc)

func _text_page(title: String, right: String, bb: String, hint: String) -> void:
	_frame_nodes(title, right, hint)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, 0)
	sc.size = Vector2(W - 8, BODY_H)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_body.add_child(sc)
	_text_scroll = sc
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.selection_enabled = false
	rt.mouse_filter = Control.MOUSE_FILTER_PASS
	rt.add_theme_font_override("normal_font", _ui_font)
	rt.add_theme_font_override("bold_font", _ui_font)
	rt.add_theme_font_size_override("normal_font_size", 11)
	rt.add_theme_font_size_override("bold_font_size", 11)
	rt.add_theme_color_override("default_color", C_TEXT)
	rt.custom_minimum_size = Vector2(W - 16, 0)
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.meta_clicked.connect(_handle_meta)
	rt.text = bb
	sc.add_child(rt)
	if _same_page_refresh:
		sc.scroll_vertical = _saved_scroll
		_same_page_refresh = false

func _scroll_text(delta: int) -> void:
	if _text_scroll == null:
		return
	_text_scroll.scroll_vertical = maxi(int(_text_scroll.scroll_vertical) + delta, 0)

# ---------------------------------------------------------------------------
# 页面重建与列表数据
# ---------------------------------------------------------------------------

func _rebuild() -> void:
	if _root == null:
		return
	if _text_scroll != null:
		_saved_scroll = int(_text_scroll.scroll_vertical)
	_clear_ui()
	_build_page()
	if _searching:
		_build_search_overlay()

func _build_page() -> void:
	match _page:
		"menu":
			_build_menu()
		"maps":
			_build_maps()
		"map_list":
			_build_map_list()
		"map_info":
			_build_map_info()
		"pokemon":
			_build_pokemon_list()
		"pokemon_detail":
			_build_pokemon_detail()
		"trainers":
			_build_trainer_list()
		"trainer_detail":
			_build_trainer_detail()
		"items":
			_build_items_list()
		"item_detail":
			_build_item_detail()
		"texts":
			_build_texts_list()
		"text_detail":
			_build_text_detail()
		"calc_list":
			_build_calc_list()
		"calc":
			_build_calc()
		"battle":
			_build_battle()
		"battle_pick":
			_build_pick_page()
		"sim":
			_build_sim()
		"sim_pick":
			_build_pick_page()
		"sim2":
			_build_sim2()
		"sim2_pick":
			_build_pick_page()
		_:
			_build_menu()

func _current_filtered_items() -> Array:
	match _page:
		"menu":
			var out: Array = []
			for it_v in MENU_ITEMS:
				out.append({"text": str((it_v as Dictionary).get("label", ""))})
			return out
		"map_list":
			return _filtered_maps()
		"pokemon", "calc_list":
			return _filtered_species()
		"trainers":
			return _filtered_trainers()
		"items":
			return _filtered_items()
		"texts":
			return _filtered_texts()
		"battle_pick", "sim_pick", "sim2_pick":
			return _pick_items()
		_:
			return []

func _filtered_maps() -> Array:
	var out: Array = []
	var q := _query.strip_edges().to_lower()
	for e_v in main.get("_maps_index"):
		var e: Dictionary = e_v as Dictionary
		var nm := str(e.get("name", ""))
		var id := str(e.get("id", ""))
		if q != "" and not (nm.to_lower().contains(q) or id.to_lower().contains(q)):
			continue
		out.append({"key": nm, "text": nm})
	return out

func _filtered_species() -> Array:
	var out: Array = []
	var q := _query.strip_edges().to_lower()
	for it_v in main.get("_species_entries"):
		var it: Dictionary = it_v as Dictionary
		var key := str(it.get("key", ""))
		var num := int(it.get("id", 0))
		if q != "" and not (key.to_lower().contains(q) or str(num).contains(q) or ("#%03d" % num).contains(q)):
			continue
		out.append({"key": key, "text": "#%03d %s" % [num, key]})
	return out

func _filtered_trainers() -> Array:
	if _query == _trainer_cache_query:
		return _trainer_cache
	var out: Array = []
	var q := _query.strip_edges().to_lower()
	for e_v in main.get("_trainer_entries"):
		var e: Dictionary = e_v as Dictionary
		var id := str(e.get("id", ""))
		if id == "NONE":
			continue
		var nm := str(e.get("name", ""))
		var cls := str(e.get("class_name", e.get("class", "")))
		if q != "":
			var hay := (id + " " + nm + " " + cls).to_lower()
			var hit := hay.contains(q)
			if not hit:
				for pm_v in e.get("party", []):
					if pm_v is Dictionary:
						var pm := pm_v as Dictionary
						if (str(pm.get("species", "")) + " " + str(pm.get("species_name", ""))).to_lower().contains(q):
							hit = true
							break
			if not hit:
				continue
		out.append({"key": id, "text": ("%s · %s" % [nm, cls]) if nm != "" else id})
	_trainer_cache = out
	_trainer_cache_query = _query
	return out

func _filtered_items() -> Array:
	var out: Array = []
	var q := _query.strip_edges().to_lower()
	for key_v in BattleItems.UI_ITEMS:
		var key := str(key_v)
		if _filter_cat != "" and BattleItems.item_category(key) != _filter_cat:
			continue
		var info: Dictionary = BattleItems.item_info(key)
		if q != "":
			var hay := "%s %s %s %s %s" % [
				str(info.get("cn", "")), str(info.get("name", "")), key,
				str(info.get("desc", "")), str(info.get("desc_en", ""))]
			if not hay.to_lower().contains(q):
				continue
		out.append({"key": key, "text": "%s %s" % [str(info.get("cn", key)), key]})
	return out

func _filtered_texts() -> Array:
	if not _texts_loaded_once:
		_texts_loaded_once = true
		main.call("_ensure_texts_loaded")
		_texts_cache_query = "@@init@@"
	if _query != _texts_cache_query:
		main.call("set_texts_search_text", _query)
		var arr_v = main.get("_texts_filtered")
		_texts_cache = (arr_v as Array).duplicate() if arr_v is Array else []
		_texts_cache_query = _query
	var out: Array = []
	for it_v in _texts_cache:
		var it: Dictionary = it_v as Dictionary
		out.append({"key": str(it.get("label", "")), "text": str(it.get("label", ""))})
	return out

func _all_species_keys() -> Array:
	var keys: Array = []
	for it_v in main.get("_species_entries"):
		keys.append(str((it_v as Dictionary).get("key", "")))
	return keys

func _all_trainer_ids() -> Array:
	var keys: Array = []
	for e_v in main.get("_trainer_entries"):
		var e: Dictionary = e_v as Dictionary
		var id := str(e.get("id", ""))
		if id != "NONE":
			keys.append(id)
	return keys

func _all_item_keys() -> Array:
	var keys: Array = []
	for k_v in BattleItems.UI_ITEMS:
		keys.append(str(k_v))
	return keys

func _item_cycle_keys() -> Array:
	var keys: Array = ["NONE"]
	for k_v in BattleItems.UI_ITEMS:
		keys.append(str(k_v))
	return keys

func _all_move_keys() -> Array:
	var keys: Array = []
	for mk in (main.get("_moves_data") as Dictionary).keys():
		if str(mk) != "NONE":
			keys.append(str(mk))
	return keys

func _cycle_key(keys: Array, cur: String, delta: int) -> String:
	if keys.is_empty():
		return cur
	var i := keys.find(cur)
	if i < 0:
		i = 0
	else:
		i = (i + delta + keys.size()) % keys.size()
	return str(keys[i])

func _render_rows_for_page() -> void:
	if _rows_box == null:
		return
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	var items := _current_filtered_items()
	var total := items.size()
	if total <= 0:
		_list_idx = 0
		_list_scroll = 0
		var empty_lbl := _mk_label("没有匹配的结果", 11, C_DIM, Vector2(8, 4), Vector2(200, 16))
		_rows_box.add_child(empty_lbl)
		if _bar_right != null:
			_bar_right.text = "0/0"
		return
	_list_idx = clampi(_list_idx, 0, total - 1)
	_ensure_visible(_list_idx, total, _list_rows)
	for i in _list_rows:
		var gi := _list_scroll + i
		if gi >= total:
			break
		var it: Dictionary = items[gi] as Dictionary
		var row := _list_row_button(str(it.get("text", "")), gi == _list_idx, float(i * ROW_H))
		row.on_press = func() -> void: _on_row_clicked(gi)
		_rows_box.add_child(row)
	_add_scrollbar(total, _list_rows, _list_scroll)
	if _bar_right != null:
		_bar_right.text = "%d/%d" % [_list_idx + 1, total]

func _setup_list_box(_with_search: bool = false) -> void:
	_rows_box = Control.new()
	_rows_box.position = Vector2(0, 0)
	_rows_box.size = Vector2(W - 8, BODY_H)
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_rows_box)
	_list_rows = LIST_ROWS

func _on_row_clicked(gi: int) -> void:
	_list_idx = gi
	if _search_edit.has_focus():
		_search_edit.release_focus()
	_list_activate(gi)

func _list_activate(gi: int) -> void:
	_same_page_refresh = false
	match _page:
		"menu":
			if gi < 0 or gi >= MENU_ITEMS.size():
				return
			_enter_module(str((MENU_ITEMS[gi] as Dictionary).get("key", "")))
		"map_list":
			var items := _filtered_maps()
			if gi < 0 or gi >= items.size():
				return
			var key := str((items[gi] as Dictionary).get("key", ""))
			main.call("select_map_by_name", key)
			_query = ""
			_list_idx = 0
			_list_scroll = 0
			_page = "maps"
			_back_page = "menu"
			_rebuild()
		"pokemon":
			var sp := _filtered_species()
			if gi < 0 or gi >= sp.size():
				return
			_open_species(str((sp[gi] as Dictionary).get("key", "")), "pokemon", gi)
		"calc_list":
			var sp2 := _filtered_species()
			if gi < 0 or gi >= sp2.size():
				return
			var ck := str((sp2[gi] as Dictionary).get("key", ""))
			if not bool(main.call("select_calc_species", ck)):
				return
			_sync_calc_from_main()
			_calc_page = 0
			_calc_sel = 0
			_sub = ""
			_query = ""
			_page = "calc"
			_back_page = "menu"
			_rebuild()
		"trainers":
			var tr := _filtered_trainers()
			if gi < 0 or gi >= tr.size():
				return
			_open_trainer(str((tr[gi] as Dictionary).get("key", "")), "trainers", gi)
		"items":
			var it := _filtered_items()
			if gi < 0 or gi >= it.size():
				return
			_open_item(str((it[gi] as Dictionary).get("key", "")), "items", gi)
		"texts":
			var tx := _filtered_texts()
			if gi < 0 or gi >= tx.size():
				return
			_open_text(str((tx[gi] as Dictionary).get("key", "")), "texts", gi)
		"battle_pick", "sim_pick", "sim2_pick":
			var opts := _pick_items()
			if gi < 0 or gi >= opts.size():
				return
			_pick_apply(str((opts[gi] as Dictionary).get("key", "")))
		_:
			pass

func _enter_module(key: String) -> void:
	_query = ""
	_filter_cat = ""
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_sub = ""
	match key:
		"maps":
			_page = "maps"
			_back_page = "menu"
		"pokemon":
			_page = "pokemon"
			_back_page = "menu"
		"trainers":
			_page = "trainers"
			_back_page = "menu"
		"items":
			_page = "items"
			_back_page = "menu"
		"texts":
			_page = "texts"
			_back_page = "menu"
		"calc":
			_sync_calc_from_main()
			_page = "calc_list"
			_back_page = "menu"
		"battle":
			_page = "battle"
			_back_page = "menu"
			_battle_sub = 0
			_battle_sel = 0
			_battle_scroll = 0
		"sim":
			_enter_sim()
			return
		"sim2":
			_enter_sim2()
			return
		_:
			return
	_rebuild()

func on_set_view(mode: String) -> void:
	_query = ""
	_same_page_refresh = false
	match mode:
		"maps":
			_page = "maps"
			_back_page = "menu"
		"pokemon":
			_page = "pokemon"
			_back_page = "menu"
			_list_idx = 0
			_list_scroll = 0
		"trainers":
			_page = "trainers"
			_back_page = "menu"
			_list_idx = 0
			_list_scroll = 0
		"items":
			_page = "items"
			_back_page = "menu"
			_list_idx = 0
			_list_scroll = 0
		"texts":
			_page = "texts"
			_back_page = "menu"
			_list_idx = 0
			_list_scroll = 0
		"calc":
			_sync_calc_from_main()
			_page = "calc"
			_back_page = "menu"
			_calc_page = 0
			_calc_sel = 0
			_sub = ""
		"battle":
			_page = "battle"
			_back_page = "menu"
			_battle_sub = 0
			_battle_sel = 0
			_battle_scroll = 0
		"sim":
			_enter_sim()
			return
		"sim2":
			_enter_sim2()
			return
		_:
			return
	_rebuild()

# ---------------------------------------------------------------------------
# 主菜单
# ---------------------------------------------------------------------------

func _build_menu() -> void:
	var idx := clampi(_list_idx, 0, MENU_ITEMS.size() - 1)
	_list_idx = idx
	var desc := str((MENU_ITEMS[idx] as Dictionary).get("desc", ""))
	_frame_nodes("丰缘导航器", "%d/%d" % [idx + 1, MENU_ITEMS.size()], desc)
	_setup_list_box(false)
	_render_rows_for_page()

# ---------------------------------------------------------------------------
# 地图
# ---------------------------------------------------------------------------

func _current_map_index() -> int:
	var maps: Array = main.get("_maps_index")
	var cur: Dictionary = main.get("_current_entry") as Dictionary
	var cname := str(cur.get("name", ""))
	for i in maps.size():
		if str((maps[i] as Dictionary).get("name", "")) == cname:
			return i
	return -1

func _build_maps() -> void:
	var data: Dictionary = main.get("_current_data") as Dictionary
	if data.is_empty():
		main.call("select_map_by_name", "PetalburgCity")
		data = main.get("_current_data") as Dictionary
	var bg0 := ColorRect.new()
	bg0.color = C_BG
	bg0.position = Vector2.ZERO
	bg0.size = Vector2(W, H)
	bg0.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg0)
	var canvas := MapCanvas.new()
	canvas.position = Vector2(0, BAR_H)
	canvas.size = Vector2(W, BODY_H)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(canvas)
	canvas.size = Vector2(W, BODY_H)
	canvas.load_map(data, main.call("_atlas_texture", str(data.get("atlas", ""))))
	canvas.event_clicked.connect(_on_map_event)
	# 顶部标题条
	var bar := Panel.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(W, BAR_H)
	var bs := StyleBoxFlat.new()
	bs.bg_color = C_BAR
	bs.border_color = C_EDGE
	bs.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", bs)
	_root.add_child(bar)
	var idx := _current_map_index()
	var total := (main.get("_maps_index") as Array).size()
	_bar_title = _mk_label(str(data.get("name", "")), 11, C_TEXT, Vector2(5, 0), Vector2(170, BAR_H))
	bar.add_child(_bar_title)
	_bar_right = _mk_label("%d/%d" % [idx + 1, total], 11, C_GOLD, Vector2(176, 0), Vector2(60, BAR_H), HORIZONTAL_ALIGNMENT_RIGHT)
	bar.add_child(_bar_right)
	# 底部提示
	var foot := Panel.new()
	foot.position = Vector2(0, FOOT_Y)
	foot.size = Vector2(W, FOOT_H)
	var fs := StyleBoxFlat.new()
	fs.bg_color = C_WIN
	fs.border_color = C_EDGE
	fs.border_width_top = 1
	foot.add_theme_stylebox_override("panel", fs)
	_root.add_child(foot)
	var hint := "←→ 换图  Enter 列表  Tab 详情  Esc 返回"
	_foot_label = Label.new()
	_foot_label.text = hint
	_foot_label.position = Vector2(4, 1)
	_foot_label.size = Vector2(W - 76, 22)
	_foot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot_label.add_theme_font_override("font", _ui_font)
	_foot_label.add_theme_font_size_override("font_size", 9)
	_foot_label.add_theme_color_override("font_color", C_MUTED)
	_foot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(_foot_label)
	# 原版漫游入口（快捷键 W 或点击）当前选中的地图
	var roam := GbaRow.new()
	roam.position = Vector2(W - 68, FOOT_Y + 3)
	roam.size = Vector2(64, FOOT_H - 6)
	roam.label_text = "W 漫游"
	roam.is_cursor = false
	roam.center = true
	roam.fnt = _ui_font
	roam.font_size = 9
	roam.text_color = C_GOLD
	roam.on_press = func() -> void: _start_overworld()
	_root.add_child(roam)

func _start_overworld() -> void:
	var cur: Dictionary = main.get("_current_entry") as Dictionary
	var nm := str(cur.get("name", ""))
	if nm == "":
		nm = "PetalburgCity"
	# 从主界面进入时使用默认主角；若开场介绍带入过姓名/性别则保留
	var pname := "BRENDAN"
	var pgender := "MALE"
	if Engine.has_meta("overworld_player_name"):
		var pn := str(Engine.get_meta("overworld_player_name"))
		if pn != "":
			pname = pn
	if Engine.has_meta("overworld_player_gender"):
		var pg := str(Engine.get_meta("overworld_player_gender"))
		if pg != "":
			pgender = pg
	Engine.set_meta("overworld_start_map", nm)
	Engine.set_meta("overworld_player_name", pname)
	Engine.set_meta("overworld_player_gender", pgender)
	Engine.set_meta("overworld_return_map", nm)
	get_tree().change_scene_to_file(OVERWORLD_SCENE)

func _select_map_delta(delta: int) -> void:
	var maps: Array = main.get("_maps_index")
	if maps.is_empty():
		return
	var idx := _current_map_index()
	if idx < 0:
		idx = 0
	var ni := (idx + delta + maps.size()) % maps.size()
	var nm := str((maps[ni] as Dictionary).get("name", ""))
	if nm != "":
		main.call("select_map_by_name", nm)
	_same_page_refresh = false
	_rebuild()

func _on_map_event(kind: String, ev: Dictionary) -> void:
	main.call("_on_event_clicked", kind, ev)
	if str(main.get("_right_view")) == "script":
		_page = "map_info"
		_back_page = "maps"
		_same_page_refresh = false
		call_deferred("_rebuild")

func _open_map_info() -> void:
	if str(main.get("_right_view")) != "info" and str(main.get("_right_view")) != "script":
		main.call("_show_map_info")
	_page = "map_info"
	_back_page = "maps"
	_same_page_refresh = false
	_rebuild()

func _build_map_list() -> void:
	_frame_nodes("地图列表", "", "↑↓ 选择  Enter 查看  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_map_info() -> void:
	var rv := str(main.get("_right_view"))
	var title := "地图详情"
	var bb := ""
	var hint := "↑↓ 滚动  点链接跳转  Esc 返回地图"
	if rv == "script":
		title = "脚本详情"
		var sl = main.get("_script_label") as RichTextLabel
		bb = _gba_bb(sl.text) if sl != null else ""
		hint = "↑↓ 滚动  点链接跳转  Esc 返回地图详情"
	elif rv == "run":
		title = "运行脚本"
		var rl = main.get("_run_label") as RichTextLabel
		bb = _gba_bb(rl.text) if rl != null else ""
		hint = "↑↓ 滚动  Esc 返回脚本"
	else:
		var il = main.get("_info_label") as RichTextLabel
		bb = _gba_bb(il.text) if il != null else ""
	_text_page(title, "", bb, hint)

# ---------------------------------------------------------------------------
# 宝可梦图鉴
# ---------------------------------------------------------------------------

func _open_species(key: String, from_page: String, from_idx: int = -1) -> void:
	if not bool(main.call("select_species_by_id", key)):
		return
	_detail_key = key
	_detail_idx = from_idx
	_back_page = from_page if from_page != "" else "pokemon"
	_page = "pokemon_detail"
	_same_page_refresh = false
	_rebuild()

func _build_pokemon_list() -> void:
	_frame_nodes("宝可梦图鉴", "", "↑↓ 选择  Enter 详情  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_pokemon_detail() -> void:
	var rec: Dictionary = (main.get("_species_index") as Dictionary).get(_detail_key, {}) as Dictionary
	var nm := str(rec.get("name", _detail_key))
	var no := int(rec.get("national_dex", rec.get("id", 0)))
	var rt = main.get("_species_info_label") as RichTextLabel
	var bb := _gba_bb(rt.text) if rt != null else ""
	_text_page("宝可梦 #%03d %s" % [no, nm], "", bb, "A 叫声  ←→ 换一只  ↑↓ 滚动  Esc 返回")

func _detail_step(delta: int) -> void:
	if delta == 0:
		return
	match _page:
		"pokemon_detail":
			var keys := _all_species_keys()
			var nk := _cycle_key(keys, _detail_key, delta)
			if nk != _detail_key and bool(main.call("select_species_by_id", nk)):
				_detail_key = nk
				_same_page_refresh = false
				_rebuild()
		"trainer_detail":
			var tkeys := _all_trainer_ids()
			var tk := _cycle_key(tkeys, _detail_key, delta)
			if tk != _detail_key and bool(main.call("select_trainer_by_id", tk)):
				_detail_key = tk
				_same_page_refresh = false
				_rebuild()
		"item_detail":
			var ikeys := _all_item_keys()
			var ik := _cycle_key(ikeys, _detail_key, delta)
			if ik != _detail_key and bool(main.call("select_item_by_key", ik)):
				_detail_key = ik
				_same_page_refresh = false
				_rebuild()
		"text_detail":
			var tlist := _filtered_texts()
			var keys2: Array = []
			for it_v in tlist:
				keys2.append(str((it_v as Dictionary).get("key", "")))
			if keys2.is_empty():
				return
			var lk := _cycle_key(keys2, _detail_key, delta)
			if lk != _detail_key and bool(main.call("select_text_by_label", lk)):
				_detail_key = lk
				_same_page_refresh = false
				_rebuild()
		_:
			pass

# ---------------------------------------------------------------------------
# 训练家图鉴
# ---------------------------------------------------------------------------

func _open_trainer(id: String, from_page: String, from_idx: int = -1) -> void:
	if not bool(main.call("select_trainer_by_id", id)):
		return
	_detail_key = id
	_detail_idx = from_idx
	_back_page = from_page if from_page != "" else "trainers"
	_page = "trainer_detail"
	_same_page_refresh = false
	_rebuild()

func _build_trainer_list() -> void:
	_frame_nodes("训练家图鉴", "", "↑↓ 选择  Enter 详情  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_trainer_detail() -> void:
	var rt = main.get("_trainer_info_label") as RichTextLabel
	var bb := _gba_bb(rt.text) if rt != null else ""
	var title := "训练家详情"
	var tl = main.get("_trainer_detail_title") as Label
	if tl != null:
		title = tl.text.replace("训练家详情 · ", "训练家 · ")
	_text_page(title, "", bb, "点招式/物种链接跳转  ←→ 换一名  ↑↓ 滚动  Esc 返回")

# ---------------------------------------------------------------------------
# 道具图鉴
# ---------------------------------------------------------------------------

func _open_item(key: String, from_page: String, from_idx: int = -1) -> void:
	if not bool(main.call("select_item_by_key", key)):
		return
	_detail_key = key
	_detail_idx = from_idx
	_back_page = from_page if from_page != "" else "items"
	_page = "item_detail"
	_same_page_refresh = false
	_rebuild()

func _item_cat_label() -> String:
	if _filter_cat == "":
		return "全部"
	return BattleItems.category_cn(_filter_cat)

func _build_items_list() -> void:
	_frame_nodes("道具图鉴·%s" % _item_cat_label(), "", "↑↓ 选择  ←→ 分类  Enter 详情  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_item_detail() -> void:
	var rt = main.get("_items_detail_label") as RichTextLabel
	var bb := _gba_bb(rt.text) if rt != null else ""
	_text_page("道具详情", "", bb, "←→ 换一件  ↑↓ 滚动  Esc 返回")

func _item_cat_step(delta: int) -> void:
	var cats: Array = [""]
	for c_v in BattleItems.all_categories():
		cats.append(str(c_v))
	var ni := (cats.find(_filter_cat) + delta + cats.size()) % cats.size()
	_filter_cat = str(cats[ni])
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_rebuild()

# ---------------------------------------------------------------------------
# 文本表
# ---------------------------------------------------------------------------

func _open_text(label: String, from_page: String, from_idx: int = -1) -> void:
	if not bool(main.call("select_text_by_label", label)):
		return
	_detail_key = label
	_detail_idx = from_idx
	_back_page = from_page if from_page != "" else "texts"
	_page = "text_detail"
	_same_page_refresh = false
	_rebuild()

func _build_texts_list() -> void:
	_frame_nodes("文本表", "", "↑↓ 选择  Enter 详情  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_text_detail() -> void:
	var rt = main.get("_text_info_label") as RichTextLabel
	var bb := _gba_bb(rt.text) if rt != null else ""
	_text_page("文本详情", "", bb, "←→ 换一条  ↑↓ 滚动  Esc 返回")

# ---------------------------------------------------------------------------
# 元链接（地图信息 / 详情文本中的可点击链接）
# ---------------------------------------------------------------------------

func _handle_meta(meta: Variant) -> void:
	var s := str(meta)
	var back := _page
	var back_idx := _detail_idx if _page.ends_with("_detail") else -1
	_same_page_refresh = false
	_internal_nav = true
	main.call("_on_meta_clicked", meta)
	_internal_nav = false
	if s.begins_with("species:"):
		var key := s.substr(8)
		_detail_key = key
		_detail_idx = -1
		_back_page = back
		_page = "pokemon_detail"
		_same_page_refresh = false
		_rebuild()
	elif s.begins_with("map:"):
		_page = "maps"
		_back_page = "menu"
		_rebuild()
	elif s.begins_with("script:"):
		_page = "map_info"
		_back_page = "maps"
		_rebuild()
	elif s.begins_with("text:"):
		_detail_key = s.substr(5)
		_detail_idx = -1
		_back_page = back
		_page = "text_detail"
		_rebuild()
	elif s.begins_with("trainer:"):
		_detail_key = s.substr(8)
		_detail_idx = -1
		_back_page = back
		_page = "trainer_detail"
		_rebuild()
	elif s.begins_with("item:"):
		_detail_key = s.substr(5)
		_detail_idx = -1
		_back_page = back
		_page = "item_detail"
		_rebuild()
	elif s.begins_with("calc:"):
		_detail_idx = -1
		_sync_calc_from_main()
		_page = "calc"
		_back_page = back
		_calc_page = 0
		_calc_sel = 0
		_sub = ""
		_rebuild()
	elif s.begins_with("battle:"):
		_page = "battle"
		_back_page = "menu"
		_battle_sub = 0
		_battle_sel = 0
		_battle_scroll = 0
		_rebuild()
	elif s.begins_with("cry:") or s.begins_with("stopcry:"):
		_same_page_refresh = true
		_rebuild()
	else:
		_rebuild()

# ---------------------------------------------------------------------------
# 培育计算
# ---------------------------------------------------------------------------

func _sync_calc_from_main() -> void:
	_calc_species = str(main.get("_calc_species_key"))
	if _calc_species == "":
		var keys := _all_species_keys()
		_calc_species = str(keys[0]) if not keys.is_empty() else ""
	var lv_spin = main.get("_calc_level_spin")
	if lv_spin is SpinBox:
		_calc_level = int((lv_spin as SpinBox).value)
	var nature := str(main.call("_calc_selected_nature"))
	_calc_nature = nature if nature != "" else "HARDY"
	var ivs_v = main.call("_calc_current_ivs")
	_calc_ivs = (ivs_v as Dictionary).duplicate() if ivs_v is Dictionary else {}
	var evs_v = main.call("_calc_current_evs")
	_calc_evs = (evs_v as Dictionary).duplicate() if evs_v is Dictionary else {}
	for k_v in BreedingCalc.STAT_KEYS:
		var k := str(k_v)
		if not _calc_ivs.has(k):
			_calc_ivs[k] = 31
		if not _calc_evs.has(k):
			_calc_evs[k] = 0

func _calc_apply() -> void:
	main.call("set_calc_inputs", _calc_level, _calc_nature, _calc_ivs, _calc_evs)
	_sync_calc_from_main()

func _calc_stats() -> Dictionary:
	var st = main.call("get_calc_stats")
	if st is Dictionary:
		return st as Dictionary
	return {}

func _calc_adjust(idx: int, delta: int) -> void:
	if _calc_page == 0:
		if idx == 0:
			var key := _cycle_key(_all_species_keys(), _calc_species, delta)
			if key != _calc_species and bool(main.call("select_calc_species", key)):
				_sync_calc_from_main()
		elif idx == 1:
			_calc_level = clampi(_calc_level + delta, 1, 100)
			_calc_apply()
		elif idx == 2:
			var nkeys: Array = []
			for n_v in BreedingCalc.NATURES:
				nkeys.append(str((n_v as Dictionary).get("name", "HARDY")))
			_calc_nature = _cycle_key(nkeys, _calc_nature, delta)
			_calc_apply()
	elif _calc_page == 1:
		if idx < 0 or idx >= 6:
			return
		var k := str(BreedingCalc.STAT_KEYS[idx])
		if _calc_edit_ev:
			var cur := int(_calc_evs.get(k, 0))
			var total := BreedingCalc.ev_total(_calc_evs)
			var nv := cur + delta
			if nv < 0:
				nv = 0
			if nv > 252:
				nv = 252
			if delta > 0 and total - cur + nv > 510:
				_calc_apply()
				_same_page_refresh = true
				_rebuild()
				return
			_calc_evs[k] = nv
		else:
			_calc_ivs[k] = clampi(int(_calc_ivs.get(k, 31)) + delta, 0, 31)
		_calc_apply()
	_same_page_refresh = true
	_rebuild()

func _calc_row_tap(idx: int) -> void:
	if _calc_page == 0:
		if idx == 0:
			_query = ""
			var keys := _all_species_keys()
			_list_idx = maxi(keys.find(_calc_species), 0)
			_list_scroll = 0
			_page = "calc_list"
			_back_page = "calc"
			_rebuild()
		elif idx == 1:
			_calc_adjust(1, 1)
		elif idx == 2:
			_calc_adjust(2, 1)
	elif _calc_page == 1:
		_calc_sel = clampi(idx, 0, 5)
		_calc_edit_ev = not _calc_edit_ev
		_same_page_refresh = true
		_rebuild()

func _build_calc_list() -> void:
	_frame_nodes("培育计算·选择宝可梦", "", "↑↓ 选择  Enter 计算  Esc 返回")
	_setup_list_box(false)
	_add_search_button()
	_render_rows_for_page()

func _build_calc() -> void:
	if _calc_page == 0:
		_build_calc_stats()
	elif _calc_page == 1:
		_build_calc_ivs()
	else:
		_build_calc_breed()

func _build_calc_stats() -> void:
	var stats := _calc_stats()
	_calc_sel = clampi(_calc_sel, 0, 2)
	_frame_nodes("培育计算·能力值", "%d/3" % (_calc_sel + 1), "↑↓ 选择  ←→ 调整  Enter 确认  Tab 翻页  Esc 返回")
	var rows: Array = [
		"物种  %s" % _species_name_of(_calc_species),
		"等级  Lv.%d" % _calc_level,
		"性格  %s" % _nature_short(_calc_nature),
	]
	for i in rows.size():
		var idx := i
		_adjust_row(str(rows[i]), _calc_sel == i, float(i * ROW_H), true,
			func() -> void: _calc_row_tap(idx),
			func() -> void: _calc_adjust(idx, -1),
			func() -> void: _calc_adjust(idx, 1))
	var y := 3.0 * ROW_H
	_plain_row("效果  %s" % _nature_effect(_calc_nature), y, C_GOLD, 11)
	y += ROW_H
	for i in 3:
		var lk := str(BreedingCalc.STAT_KEYS[i * 2])
		var rk := str(BreedingCalc.STAT_KEYS[i * 2 + 1])
		var lt := "%s %d%s" % [STAT_NAMES[i * 2], int(stats.get(lk, 0)), _stat_arrow(lk)]
		var rt := "%s %d%s" % [STAT_NAMES[i * 2 + 1], int(stats.get(rk, 0)), _stat_arrow(rk)]
		_plain_row("%s    %s" % [lt, rt], y, C_TEXT, 11)
		y += ROW_H
	var ev_t := BreedingCalc.ev_total(_calc_evs)
	_plain_row("合计 %d  努力 %d/510" % [int(stats.get("total", 0)), ev_t], y, C_MUTED, 11)

func _stat_arrow(stat_key: String) -> String:
	if stat_key == "hp":
		return ""
	var m := BreedingCalc.nature_multiplier(_calc_nature, stat_key)
	if m > 100:
		return "↑"
	if m < 100:
		return "↓"
	return ""

func _build_calc_ivs() -> void:
	_calc_sel = clampi(_calc_sel, 0, 5)
	_frame_nodes("培育计算·个体/努力", "%d/%d" % [_calc_sel + 1, 6], "↑↓ 选择 ←→ 调整 Enter 个体/努力 Tab 翻页")
	for i in 6:
		var k := str(BreedingCalc.STAT_KEYS[i])
		var iv := int(_calc_ivs.get(k, 31))
		var ev := int(_calc_evs.get(k, 0))
		var ivtxt := "[个体 %d]" % iv if not _calc_edit_ev else "个体 %d" % iv
		var evtxt := "[努力 %d]" % ev if _calc_edit_ev else "努力 %d" % ev
		var txt := "%s  %s  %s" % [STAT_NAMES[i], ivtxt, evtxt]
		var idx := i
		_adjust_row(txt, _calc_sel == i, float(i * ROW_H), true,
			func() -> void: _calc_row_tap(idx),
			func() -> void: _calc_adjust(idx, -4 if _calc_edit_ev else -1),
			func() -> void: _calc_adjust(idx, 4 if _calc_edit_ev else 1))
	var ev_total := BreedingCalc.ev_total(_calc_evs)
	_plain_row("努力合计 %d / 510" % ev_total, 6.0 * ROW_H, C_MUTED if ev_total <= 510 else C_RED, 11)
	_plain_row("当前编辑：%s（Enter 切换）" % ("努力值" if _calc_edit_ev else "个体值"), 7.0 * ROW_H, C_GOLD, 10)

func _build_calc_breed() -> void:
	var lbl: RichTextLabel = null
	var title := "培育计算·孵蛋"
	var hint := "A 孵 1 枚  S 孵 100 枚  ↑↓ 滚动  Tab 翻页"
	if _sub == "egg" or _sub == "eggs":
		lbl = main.get("_calc_breed_result_label") as RichTextLabel
		title = "孵蛋结果·1 枚" if _sub == "egg" else "孵蛋结果·100 枚"
		hint = "↑↓ 滚动  Esc 返回孵蛋页  Tab 能力值"
	else:
		lbl = main.get("_calc_breed_info_label") as RichTextLabel
	var bb := _gba_bb(lbl.text) if lbl != null else ""
	_text_page(title, "", bb, hint)

# ---------------------------------------------------------------------------
# 战斗计算
# ---------------------------------------------------------------------------

func _battle_rows() -> Array:
	var st: Dictionary = main.get("_battle_state") as Dictionary
	if st.is_empty():
		main.call("_ensure_battle_state")
		st = main.get("_battle_state") as Dictionary
	if st.is_empty():
		return []
	return [
		{"text": "攻方物种  %s" % str(st.get("atk_species", "")), "kind": "species", "side": "attacker"},
		{"text": "攻方等级  Lv.%d" % int(st.get("atk_level", 50)), "kind": "level", "side": "attacker"},
		{"text": "攻方性格  %s" % _nature_short(str(st.get("atk_nature", "HARDY"))), "kind": "nature", "side": "attacker"},
		{"text": "攻方特性  %s" % str(st.get("atk_ability", "—")), "kind": "ability", "side": "attacker"},
		{"text": "攻方道具  %s" % _item_label(str(st.get("atk_item", "NONE"))), "kind": "item", "side": "attacker"},
		{"text": "攻方状态  %s" % _status_label(str(st.get("atk_status", "none"))), "kind": "status", "side": "attacker"},
		{"text": "守方物种  %s" % str(st.get("def_species", "")), "kind": "species", "side": "defender"},
		{"text": "守方等级  Lv.%d" % int(st.get("def_level", 50)), "kind": "level", "side": "defender"},
		{"text": "守方性格  %s" % _nature_short(str(st.get("def_nature", "HARDY"))), "kind": "nature", "side": "defender"},
		{"text": "守方特性  %s" % str(st.get("def_ability", "—")), "kind": "ability", "side": "defender"},
		{"text": "守方道具  %s" % _item_label(str(st.get("def_item", "NONE"))), "kind": "item", "side": "defender"},
		{"text": "守方状态  %s" % _status_label(str(st.get("def_status", "none"))), "kind": "status", "side": "defender"},
		{"text": "招式      %s" % str(st.get("move", "")), "kind": "move", "side": ""},
		{"text": "天气      %s" % _weather_label(str(st.get("weather", "none"))), "kind": "weather", "side": ""},
	]

const BATTLE_ROW_COUNT := 14

func _build_battle() -> void:
	if _battle_sub == 0:
		_build_battle_settings()
	else:
		var title := "战斗计算·伤害"
		var rt: RichTextLabel = null
		match _battle_sub:
			1:
				title = "战斗计算·伤害"
				rt = main.get("_battle_damage_label") as RichTextLabel
			2:
				title = "战斗计算·捕捉"
				rt = main.get("_battle_capture_label") as RichTextLabel
			_:
				title = "战斗计算·经验"
				rt = main.get("_battle_exp_label") as RichTextLabel
		var bb := _gba_bb(rt.text) if rt != null else ""
		_text_page(title, "%d/3" % _battle_sub, bb, "↑↓ 滚动 Tab 下一结果 Esc 返回")

func _build_battle_settings() -> void:
	_battle_sel = clampi(_battle_sel, 0, BATTLE_ROW_COUNT - 1)
	_ensure_visible(_battle_sel, BATTLE_ROW_COUNT, LIST_ROWS)
	_battle_scroll = _list_scroll
	_frame_nodes("战斗计算·设置", "%d/%d" % [_battle_sel + 1, BATTLE_ROW_COUNT], "↑↓ 选择  ←→ 调整  Enter 选择  Tab 结果  Esc 返回")
	var rows := _battle_rows()
	for i in LIST_ROWS:
		var gi := _battle_scroll + i
		if gi >= rows.size():
			break
		var r: Dictionary = rows[gi] as Dictionary
		var idx := gi
		_adjust_row(str(r.get("text", "")), _battle_sel == gi, float(i * ROW_H), true,
			func() -> void: _battle_row_tap(idx),
			func() -> void: _battle_adjust(idx, -1),
			func() -> void: _battle_adjust(idx, 1))
	_add_scrollbar(rows.size(), LIST_ROWS, _battle_scroll)

func _battle_row_tap(gi: int) -> void:
	_battle_sel = clampi(gi, 0, BATTLE_ROW_COUNT - 1)
	var rows := _battle_rows()
	if _battle_sel >= rows.size():
		return
	var r: Dictionary = rows[_battle_sel] as Dictionary
	if str(r.get("kind", "")) == "level":
		_battle_adjust(_battle_sel, 1)
		return
	_battle_pick_kind = str(r.get("kind", ""))
	_battle_pick_side = str(r.get("side", ""))
	_query = ""
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_page = "battle_pick"
	_rebuild()

func _battle_adjust(gi: int, delta: int) -> void:
	var rows := _battle_rows()
	if gi < 0 or gi >= rows.size():
		return
	var r: Dictionary = rows[gi] as Dictionary
	var kind := str(r.get("kind", ""))
	var side := str(r.get("side", ""))
	var st: Dictionary = main.get("_battle_state") as Dictionary
	if kind == "level":
		var cur := int(st.get("atk_level" if side == "attacker" else "def_level", 50))
		_battle_apply(kind, side, str(clampi(cur + delta, 1, 100)))
	elif kind == "species":
		var cur2 := str(st.get("atk_species" if side == "attacker" else "def_species", ""))
		_battle_apply(kind, side, _cycle_key(_all_species_keys(), cur2, delta))
	elif kind == "nature":
		var nkeys: Array = []
		for n_v in BreedingCalc.NATURES:
			nkeys.append(str((n_v as Dictionary).get("name", "HARDY")))
		var cur3 := str(st.get("atk_nature" if side == "attacker" else "def_nature", "HARDY"))
		_battle_apply(kind, side, _cycle_key(nkeys, cur3, delta))
	elif kind == "ability":
		var sp_key := str(st.get("atk_species" if side == "attacker" else "def_species", ""))
		var rec: Dictionary = (main.get("_species_index") as Dictionary).get(sp_key, {}) as Dictionary
		var ab: Array = []
		for a in rec.get("abilities", []):
			ab.append(str(a))
		if ab.is_empty():
			ab.append("NONE")
		var cur4 := str(st.get("atk_ability" if side == "attacker" else "def_ability", ""))
		_battle_apply(kind, side, _cycle_key(ab, cur4, delta))
	elif kind == "item":
		var cur5 := str(st.get("atk_item" if side == "attacker" else "def_item", "NONE"))
		_battle_apply(kind, side, _cycle_key(_item_cycle_keys(), cur5, delta))
	elif kind == "status":
		var skeys: Array = []
		for s_v in BattleCalc.STATUSES:
			skeys.append(str((s_v as Array)[0]))
		var cur6 := str(st.get("atk_status" if side == "attacker" else "def_status", "none"))
		_battle_apply(kind, side, _cycle_key(skeys, cur6, delta))
	elif kind == "move":
		var cur7 := str(st.get("move", ""))
		_battle_apply(kind, side, _cycle_key(_all_move_keys(), cur7, delta))
	elif kind == "weather":
		var wkeys: Array = []
		for w_v in BattleCalc.WEATHERS:
			wkeys.append(str((w_v as Array)[0]))
		var cur8 := str(st.get("weather", "none"))
		_battle_apply(kind, side, _cycle_key(wkeys, cur8, delta))
	_same_page_refresh = false
	_rebuild()

func _battle_apply(kind: String, side: String, value: String) -> void:
	var st: Dictionary = main.get("_battle_state") as Dictionary
	match kind:
		"species":
			main.call("select_battle_species", side, value)
		"level":
			var lv := clampi(int(value), 1, 100)
			if side == "attacker":
				main.call("set_battle_levels", lv, int(st.get("def_level", 50)))
			else:
				main.call("set_battle_levels", int(st.get("atk_level", 50)), lv)
		"nature":
			if side == "attacker":
				main.call("set_battle_natures", value, str(st.get("def_nature", "HARDY")))
			else:
				main.call("set_battle_natures", str(st.get("atk_nature", "HARDY")), value)
		"ability":
			if side == "attacker":
				main.call("set_battle_abilities", value, str(st.get("def_ability", "")))
			else:
				main.call("set_battle_abilities", str(st.get("atk_ability", "")), value)
		"item":
			if side == "attacker":
				main.call("set_battle_items", value, str(st.get("def_item", "NONE")))
			else:
				main.call("set_battle_items", str(st.get("atk_item", "NONE")), value)
		"status":
			if side == "attacker":
				main.call("set_battle_statuses", value, str(st.get("def_status", "none")))
			else:
				main.call("set_battle_statuses", str(st.get("atk_status", "none")), value)
		"move":
			main.call("select_battle_move", value)
		"weather":
			main.call("set_battle_options", {"weather": value})
		_:
			pass

# ---------------------------------------------------------------------------
# 选择器（战斗 / 模拟器共用）
# ---------------------------------------------------------------------------

func _pick_kind() -> String:
	match _page:
		"battle_pick":
			return _battle_pick_kind
		"sim_pick":
			return _sim_pick_kind
		"sim2_pick":
			return _sim2_pick_kind
		_:
			return ""

func _pick_title(kind: String) -> String:
	match kind:
		"species":
			return "选择宝可梦"
		"move":
			return "选择招式"
		"item":
			return "选择道具"
		"nature":
			return "选择性格"
		"ability":
			return "选择特性"
		"status":
			return "选择状态"
		"weather":
			return "选择天气"
		_:
			return "选择"

func _pick_searchable(kind: String) -> bool:
	return kind == "species" or kind == "move" or kind == "item"

func _pick_items() -> Array:
	var kind := _pick_kind()
	var out: Array = []
	match kind:
		"species":
			for it_v in main.get("_species_entries"):
				var it: Dictionary = it_v as Dictionary
				var key := str(it.get("key", ""))
				out.append({"key": key, "text": "#%03d %s" % [int(it.get("id", 0)), key]})
		"move":
			for mk in _all_move_keys():
				out.append({"key": str(mk), "text": str(mk)})
		"item":
			if _page == "sim_pick" or _page == "sim2_pick":
				out.append({"key": "NONE", "text": "不携带"})
			for key_v in BattleItems.UI_ITEMS:
				var k2 := str(key_v)
				out.append({"key": k2, "text": "%s %s" % [BattleItems.item_cn(k2), k2]})
		"nature":
			for n_v in BreedingCalc.NATURES:
				var nd: Dictionary = n_v as Dictionary
				out.append({"key": str(nd.get("name", "HARDY")), "text": "%s %s" % [str(nd.get("cn", "")), str(nd.get("name", ""))]})
		"status":
			for s_v in BattleCalc.STATUSES:
				var sa: Array = s_v as Array
				out.append({"key": str(sa[0]), "text": str(sa[1])})
		"weather":
			for w_v in BattleCalc.WEATHERS:
				var wa: Array = w_v as Array
				out.append({"key": str(wa[0]), "text": str(wa[1])})
		"ability":
			var st: Dictionary = main.get("_battle_state") as Dictionary
			var sk := "atk_species" if _battle_pick_side == "attacker" else "def_species"
			var rec: Dictionary = (main.get("_species_index") as Dictionary).get(str(st.get(sk, "")), {}) as Dictionary
			var ab_v = rec.get("abilities", [])
			if ab_v is Array:
				for a in (ab_v as Array):
					out.append({"key": str(a), "text": str(a)})
		_:
			pass
	var q := _query.strip_edges().to_lower()
	if q == "":
		return out
	var filtered: Array = []
	for o_v in out:
		var o: Dictionary = o_v as Dictionary
		if (str(o.get("key", "")) + " " + str(o.get("text", ""))).to_lower().contains(q):
			filtered.append(o)
	return filtered

func _pick_apply(key: String) -> void:
	_same_page_refresh = false
	match _page:
		"battle_pick":
			_battle_apply(_battle_pick_kind, _battle_pick_side, key)
			_query = ""
			_page = "battle"
			_battle_sub = 0
		"sim_pick":
			if _sim_pick_kind == "species":
				main.call("sim_set_species", _sim_pick_slot, key)
			elif _sim_pick_kind == "item":
				main.call("sim_set_item", _sim_pick_slot, key)
			_query = ""
			_page = "sim"
			_sim_sub = 2
		"sim2_pick":
			var side := "a" if _sim2_pick_slot.begins_with("a") else "b"
			var slot := 0 if _sim2_pick_slot.ends_with("0") else 1
			if _sim2_pick_kind == "species":
				main.call("sim2_set_species", side, slot, key)
			elif _sim2_pick_kind == "item":
				main.call("sim2_set_item", side, slot, key)
			_query = ""
			_page = "sim2"
			_sim2_sub = 2
			_sim2_sel = clampi(_sim2_sel, 0, 11)
		_:
			pass
	_rebuild()

func _build_pick_page() -> void:
	var kind := _pick_kind()
	var searchable := _pick_searchable(kind)
	var hint := "↑↓ 选择  Enter 确定  Esc 返回"
	_frame_nodes(_pick_title(kind), "", hint)
	_setup_list_box(false)
	if searchable:
		_add_search_button()
	_render_rows_for_page()

# ---------------------------------------------------------------------------
# 1v1 对战模拟
# ---------------------------------------------------------------------------

func _enter_sim() -> void:
	_page = "sim"
	_back_page = "menu"
	_sim_sub = 0
	_sim_sel = 0
	_same_page_refresh = false
	if (main.get("_sim_state") as Dictionary).is_empty():
		main.call("sim_start_battle")
	_rebuild()

func _sim_setup() -> Dictionary:
	var s = main.get("_sim_setup")
	if s is Dictionary:
		return s as Dictionary
	return {}

func _sim_text(page: int) -> void:
	match page:
		0:
			var st = main.get("_sim_status_label") as RichTextLabel
			var bb := _gba_bb(st.text) if st != null else ""
			_text_page("1v1 对战模拟·状态", "状态", bb, "A 下一回合  S 自动  R 重开  Tab 日志/设置")
		1:
			var lines: Array = main.get("_sim_log_lines") as Array
			var txt := ""
			for i in lines.size():
				if i > 0:
					txt += "\n"
				txt += str(lines[i])
			_text_page("1v1 对战模拟·日志", "日志", _line_escape(txt), "↑↓ 滚动  A 下一回合  Tab 设置  Esc 返回")
			call_deferred("_scroll_text_bottom")
		_:
			pass

func _scroll_text_bottom() -> void:
	if _text_scroll != null:
		_text_scroll.scroll_vertical = 100000

func _sim_rows() -> Array:
	var s := _sim_setup()
	return [
		{"text": "我方物种  %s" % str(s.get("species_a", "")), "kind": "species", "slot": "a"},
		{"text": "我方等级  Lv.%d" % int(s.get("level_a", 50)), "kind": "level", "slot": "a"},
		{"text": "我方道具  %s" % _item_label(str(s.get("item_a", "NONE"))), "kind": "item", "slot": "a"},
		{"text": "敌方物种  %s" % str(s.get("species_b", "")), "kind": "species", "slot": "b"},
		{"text": "敌方等级  Lv.%d" % int(s.get("level_b", 50)), "kind": "level", "slot": "b"},
		{"text": "敌方道具  %s" % _item_label(str(s.get("item_b", "NONE"))), "kind": "item", "slot": "b"},
	]

func _build_sim() -> void:
	if _sim_sub == 0:
		_sim_text(0)
	elif _sim_sub == 1:
		_sim_text(1)
	else:
		_build_sim_settings()

func _build_sim_settings() -> void:
	_sim_sel = clampi(_sim_sel, 0, 5)
	_frame_nodes("1v1 设置", "%d/6" % (_sim_sel + 1), "↑↓ 选择 ←→ 调整 Enter 选择 Tab 翻页")
	var rows := _sim_rows()
	for i in rows.size():
		var r: Dictionary = rows[i] as Dictionary
		var idx := i
		_adjust_row(str(r.get("text", "")), _sim_sel == i, float(i * ROW_H), true,
			func() -> void: _sim_row_tap(idx),
			func() -> void: _sim_adjust(idx, -1),
			func() -> void: _sim_adjust(idx, 1))

func _sim_row_tap(gi: int) -> void:
	_sim_sel = clampi(gi, 0, 5)
	var rows := _sim_rows()
	if _sim_sel >= rows.size():
		return
	var r: Dictionary = rows[_sim_sel] as Dictionary
	var kind := str(r.get("kind", ""))
	if kind == "level":
		_sim_adjust(_sim_sel, 1)
		return
	_sim_pick_kind = kind
	_sim_pick_slot = str(r.get("slot", "a"))
	_query = ""
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_page = "sim_pick"
	_rebuild()

func _sim_adjust(gi: int, delta: int) -> void:
	var s := _sim_setup()
	match gi:
		0:
			main.call("sim_set_species", "a", _cycle_key(_all_species_keys(), str(s.get("species_a", "")), delta))
		1:
			main.call("sim_set_levels", clampi(int(s.get("level_a", 50)) + delta, 1, 100), int(s.get("level_b", 50)))
		2:
			main.call("sim_set_item", "a", _cycle_key(_item_cycle_keys(), str(s.get("item_a", "NONE")), delta))
		3:
			main.call("sim_set_species", "b", _cycle_key(_all_species_keys(), str(s.get("species_b", "")), delta))
		4:
			main.call("sim_set_levels", int(s.get("level_a", 50)), clampi(int(s.get("level_b", 50)) + delta, 1, 100))
		5:
			main.call("sim_set_item", "b", _cycle_key(_item_cycle_keys(), str(s.get("item_b", "NONE")), delta))
		_:
			pass
	_same_page_refresh = false
	_rebuild()

# ---------------------------------------------------------------------------
# 2v2 对战模拟
# ---------------------------------------------------------------------------

func _enter_sim2() -> void:
	_page = "sim2"
	_back_page = "menu"
	_sim2_sub = 0
	_sim2_sel = 0
	_sim2_scroll = 0
	_same_page_refresh = false
	if (main.get("_sim2_state") as Dictionary).is_empty():
		main.call("sim2_start_battle")
	_rebuild()

func _sim2_setup() -> Dictionary:
	var s = main.get("_sim2_setup")
	if s is Dictionary:
		return s as Dictionary
	return {}

func _sim2_text(page: int) -> void:
	match page:
		0:
			var st = main.get("_sim2_status_label") as RichTextLabel
			var bb := _gba_bb(st.text) if st != null else ""
			_text_page("2v2 对战模拟·状态", "状态", bb, "A 下一回合  S 自动  R 重开  Tab 日志/设置")
		1:
			var lines: Array = main.get("_sim2_log_lines") as Array
			var txt := ""
			for i in lines.size():
				if i > 0:
					txt += "\n"
				txt += str(lines[i])
			_text_page("2v2 对战模拟·日志", "日志", _line_escape(txt), "↑↓ 滚动  A 下一回合  Tab 设置  Esc 返回")
			call_deferred("_scroll_text_bottom")
		_:
			pass

func _sim2_slots() -> Array:
	return ["a0", "a1", "b0", "b1"]

func _sim2_rows() -> Array:
	var s := _sim2_setup()
	var marks := ["我方①", "我方②", "敌方①", "敌方②"]
	var rows: Array = []
	var slots := _sim2_slots()
	for si in 4:
		var key := str(slots[si])
		var spk := str(s.get("species_" + key, ""))
		var lv := int(s.get("level_" + key, 50))
		var item := str(s.get("item_" + key, "NONE"))
		rows.append({"text": "%s物种  %s" % [marks[si], spk], "kind": "species", "slot": key})
		rows.append({"text": "%s等级  Lv.%d" % [marks[si], lv], "kind": "level", "slot": key})
		rows.append({"text": "%s道具  %s" % [marks[si], _item_label(item)], "kind": "item", "slot": key})
	return rows

func _build_sim2() -> void:
	if _sim2_sub == 0:
		_sim2_text(0)
	elif _sim2_sub == 1:
		_sim2_text(1)
	else:
		_build_sim2_settings()

func _build_sim2_settings() -> void:
	_sim2_sel = clampi(_sim2_sel, 0, 11)
	_ensure_visible(_sim2_sel, 12, LIST_ROWS)
	_sim2_scroll = _list_scroll
	_frame_nodes("2v2 设置", "%d/12" % (_sim2_sel + 1), "↑↓ 选择 ←→ 调整 Enter 选择 Tab 翻页")
	var rows := _sim2_rows()
	for i in LIST_ROWS:
		var gi := _sim2_scroll + i
		if gi >= rows.size():
			break
		var r: Dictionary = rows[gi] as Dictionary
		var idx := gi
		_adjust_row(str(r.get("text", "")), _sim2_sel == gi, float(i * ROW_H), true,
			func() -> void: _sim2_row_tap(idx),
			func() -> void: _sim2_adjust(idx, -1),
			func() -> void: _sim2_adjust(idx, 1))
	_add_scrollbar(rows.size(), LIST_ROWS, _sim2_scroll)

func _sim2_row_tap(gi: int) -> void:
	_sim2_sel = clampi(gi, 0, 11)
	var rows := _sim2_rows()
	if _sim2_sel >= rows.size():
		return
	var r: Dictionary = rows[_sim2_sel] as Dictionary
	var kind := str(r.get("kind", ""))
	if kind == "level":
		_sim2_adjust(_sim2_sel, 1)
		return
	_sim2_pick_kind = kind
	_sim2_pick_slot = str(r.get("slot", "a0"))
	_query = ""
	_list_idx = 0
	_list_scroll = 0
	_same_page_refresh = false
	_page = "sim2_pick"
	_rebuild()

func _sim2_adjust(gi: int, delta: int) -> void:
	var s := _sim2_setup()
	var slots := _sim2_slots()
	var si := int(gi / 3)
	var field := gi % 3
	if si < 0 or si >= 4:
		return
	var key := str(slots[si])
	var side := "a" if key.begins_with("a") else "b"
	var slot := 0 if key.ends_with("0") else 1
	if field == 0:
		main.call("sim2_set_species", side, slot, _cycle_key(_all_species_keys(), str(s.get("species_" + key, "")), delta))
	elif field == 2:
		main.call("sim2_set_item", side, slot, _cycle_key(_item_cycle_keys(), str(s.get("item_" + key, "NONE")), delta))
	else:
		var lvs: Array = []
		for k2_v in slots:
			var k2 := str(k2_v)
			lvs.append(int(s.get("level_" + k2, 50)))
		lvs[si] = clampi(int(lvs[si]) + delta, 1, 100)
		main.call("sim2_set_levels", int(lvs[0]), int(lvs[1]), int(lvs[2]), int(lvs[3]))
	_same_page_refresh = false
	_rebuild()

# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed:
		return
	var is_dir := k.keycode == KEY_UP or k.keycode == KEY_DOWN or k.keycode == KEY_LEFT or k.keycode == KEY_RIGHT or k.keycode == KEY_PAGEUP or k.keycode == KEY_PAGEDOWN
	if k.echo and not is_dir:
		return
	if _searching:
		if k.keycode == KEY_ESCAPE:
			_cancel_search()
			get_viewport().set_input_as_handled()
			return
		return
	var handled := true
	match k.keycode:
		KEY_SLASH:
			_begin_search()
		KEY_UP:
			_on_nav(-1)
		KEY_DOWN:
			_on_nav(1)
		KEY_LEFT:
			_on_left(k.shift_pressed)
		KEY_RIGHT:
			_on_right(k.shift_pressed)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			_on_accept(k.shift_pressed)
		KEY_ESCAPE, KEY_BACKSPACE, KEY_X:
			_on_back()
		KEY_TAB:
			_cycle_sub()
		KEY_PAGEUP:
			_scroll_text(-72)
		KEY_PAGEDOWN:
			_scroll_text(72)
		KEY_S:
			_on_special()
		KEY_R:
			_on_special2()
		KEY_W:
			if _page == "maps":
				_start_overworld()
			else:
				handled = false
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()

func _is_detail_page() -> bool:
	return _page == "pokemon_detail" or _page == "trainer_detail" or _page == "item_detail" or _page == "text_detail" or _page == "map_info"

func _list_page_active() -> bool:
	match _page:
		"menu", "map_list", "pokemon", "trainers", "items", "texts", "calc_list", "battle_pick", "sim_pick", "sim2_pick":
			return true
		_:
			return false

func _on_nav(d: int) -> void:
	if _page == "maps":
		return
	if _page == "map_info":
		_scroll_text(d * 28)
		return
	if _is_detail_page():
		_scroll_text(d * 28)
		return
	if _list_page_active():
		var nitems := _current_filtered_items().size()
		if nitems <= 0:
			return
		_list_idx = clampi(_list_idx + d, 0, nitems - 1)
		_rebuild()
		return
	if _page == "calc":
		if _calc_page == 0:
			_calc_sel = clampi(_calc_sel + d, 0, 2)
			_rebuild()
		elif _calc_page == 1:
			_calc_sel = clampi(_calc_sel + d, 0, 5)
			_rebuild()
		else:
			_scroll_text(d * 28)
		return
	if _page == "battle":
		if _battle_sub == 0:
			_battle_sel = clampi(_battle_sel + d, 0, BATTLE_ROW_COUNT - 1)
			_rebuild()
		else:
			_scroll_text(d * 28)
		return
	if _page == "sim" or _page == "sim2":
		var sub := _sim_sub if _page == "sim" else _sim2_sub
		if sub == 2:
			if _page == "sim":
				_sim_sel = clampi(_sim_sel + d, 0, 5)
			else:
				_sim2_sel = clampi(_sim2_sel + d, 0, 11)
			_rebuild()
		else:
			_scroll_text(d * 28)
		return

func _list_move_page(d: int) -> void:
	var nitems := _current_filtered_items().size()
	if nitems <= 0:
		return
	_list_idx = clampi(_list_idx + d * _list_rows, 0, nitems - 1)
	_rebuild()

func _on_left(shift: bool) -> void:
	if _page == "maps":
		_select_map_delta(-1)
		return
	if _is_detail_page():
		if _page != "map_info":
			_detail_step(-1)
		else:
			_scroll_text(-28)
		return
	if _list_page_active():
		if _page == "items":
			_item_cat_step(-1)
		else:
			_list_move_page(-1)
		return
	if _page == "calc":
		if _calc_page == 0:
			_calc_adjust(_calc_sel, -5 if (shift and _calc_sel == 1) else -1)
		elif _calc_page == 1:
			if _calc_edit_ev:
				_calc_adjust(_calc_sel, -20 if shift else -4)
			else:
				_calc_adjust(_calc_sel, -5 if shift else -1)
		return
	if _page == "battle":
		if _battle_sub == 0:
			_battle_adjust(_battle_sel, -5 if (shift and _battle_sel == 1) else -1)
		else:
			_battle_sub = clampi(_battle_sub - 1, 0, 3)
			_rebuild()
		return
	if _page == "sim":
		if _sim_sub == 2:
			_sim_adjust(_sim_sel, -5 if (shift and (_sim_sel == 1 or _sim_sel == 4)) else -1)
		else:
			_sim_sub = (_sim_sub + 2) % 3
			_rebuild()
		return
	if _page == "sim2":
		if _sim2_sub == 2:
			var f := _sim2_sel % 3
			_sim2_adjust(_sim2_sel, -5 if (shift and f == 1) else -1)
		else:
			_sim2_sub = (_sim2_sub + 2) % 3
			_rebuild()
		return

func _on_right(shift: bool) -> void:
	if _page == "maps":
		_select_map_delta(1)
		return
	if _is_detail_page():
		if _page != "map_info":
			_detail_step(1)
		else:
			_scroll_text(28)
		return
	if _list_page_active():
		if _page == "items":
			_item_cat_step(1)
		else:
			_list_move_page(1)
		return
	if _page == "calc":
		if _calc_page == 0:
			_calc_adjust(_calc_sel, 5 if (shift and _calc_sel == 1) else 1)
		elif _calc_page == 1:
			if _calc_edit_ev:
				_calc_adjust(_calc_sel, 20 if shift else 4)
			else:
				_calc_adjust(_calc_sel, 5 if shift else 1)
		return
	if _page == "battle":
		if _battle_sub == 0:
			_battle_adjust(_battle_sel, 5 if (shift and _battle_sel == 1) else 1)
		else:
			_battle_sub = (_battle_sub + 1) % 4
			_rebuild()
		return
	if _page == "sim":
		if _sim_sub == 2:
			_sim_adjust(_sim_sel, 5 if (shift and (_sim_sel == 1 or _sim_sel == 4)) else 1)
		else:
			_sim_sub = (_sim_sub + 1) % 3
			_rebuild()
		return
	if _page == "sim2":
		if _sim2_sub == 2:
			var f := _sim2_sel % 3
			_sim2_adjust(_sim2_sel, 5 if (shift and f == 1) else 1)
		else:
			_sim2_sub = (_sim2_sub + 1) % 3
			_rebuild()
		return

func _on_accept(shift: bool) -> void:
	if _page == "maps":
		_query = ""
		_list_idx = 0
		_list_scroll = 0
		_page = "map_list"
		_back_page = "maps"
		_rebuild()
		return
	if _list_page_active():
		var items := _current_filtered_items()
		if items.is_empty():
			return
		_list_activate(_list_idx)
		return
	if _page == "pokemon_detail":
		var crying := str(main.get("_cry_species"))
		_same_page_refresh = true
		if crying == _detail_key:
			main.call("stop_species_cry")
		else:
			main.call("play_species_cry", _detail_key)
		_rebuild()
		return
	if _page == "calc":
		if _calc_page == 0:
			_calc_row_tap(_calc_sel)
		elif _calc_page == 1:
			_calc_row_tap(_calc_sel)
		else:
			if _sub == "egg" or _sub == "eggs":
				_sub = ""
			else:
				main.call("simulate_calc_egg", -1)
				_sub = "egg"
			_same_page_refresh = false
			_rebuild()
		return
	if _page == "battle":
		if _battle_sub == 0:
			_battle_row_tap(_battle_sel)
		else:
			_battle_sub = (_battle_sub + 1) % 4
			_same_page_refresh = false
			_rebuild()
		return
	if _page == "sim":
		if _sim_sub == 2:
			_sim_row_tap(_sim_sel)
		elif _sim_sub == 0:
			_sim_advance()
		else:
			_sim_sub = 2
			_rebuild()
		return
	if _page == "sim2":
		if _sim2_sub == 2:
			_sim2_row_tap(_sim2_sel)
		elif _sim2_sub == 0:
			_sim2_advance()
		else:
			_sim2_sub = 2
			_rebuild()
		return

func _sim_advance() -> void:
	var st: Dictionary = main.get("_sim_state") as Dictionary
	if st.is_empty() or bool(st.get("finished", false)):
		main.call("sim_start_battle")
	else:
		main.call("sim_step", "", false)
	_sim_sub = 0
	_same_page_refresh = false
	_rebuild()

func _sim2_advance() -> void:
	var st: Dictionary = main.get("_sim2_state") as Dictionary
	if st.is_empty() or bool(st.get("finished", false)):
		main.call("sim2_start_battle")
	else:
		main.call("sim2_step", [], [], false)
	_sim2_sub = 0
	_same_page_refresh = false
	_rebuild()

func _cycle_sub() -> void:
	if _page == "calc":
		_calc_page = (_calc_page + 1) % 3
		_sub = ""
		_calc_sel = clampi(_calc_sel, 0, 2 if _calc_page == 0 else 5)
		_same_page_refresh = false
		_rebuild()
	elif _page == "battle":
		_battle_sub = (_battle_sub + 1) % 4
		_same_page_refresh = false
		_rebuild()
	elif _page == "sim":
		_sim_sub = (_sim_sub + 1) % 3
		_same_page_refresh = false
		_rebuild()
	elif _page == "sim2":
		_sim2_sub = (_sim2_sub + 1) % 3
		_same_page_refresh = false
		_rebuild()

func _on_special() -> void:
	if _page == "sim":
		_sim_sub = 0
		_same_page_refresh = false
		main.call("sim_auto", 60)
		_rebuild()
	elif _page == "sim2":
		_sim2_sub = 0
		_same_page_refresh = false
		main.call("sim2_auto", 60)
		_rebuild()
	elif _page == "calc" and _calc_page == 2:
		main.call("simulate_calc_eggs", 100)
		_sub = "eggs"
		_same_page_refresh = false
		_rebuild()

func _on_special2() -> void:
	if _page == "sim":
		_sim_seed += 1
		main.call("sim_start_battle", _sim_seed)
		_sim_sub = 0
		_same_page_refresh = false
		_rebuild()
	elif _page == "sim2":
		_sim2_seed += 1
		main.call("sim2_start_battle", _sim2_seed)
		_sim2_sub = 0
		_same_page_refresh = false
		_rebuild()

func _on_back() -> void:
	if _searching:
		_cancel_search()
		return
	_same_page_refresh = false
	match _page:
		"menu":
			return
		"maps":
			_page = "menu"
			_list_idx = 0
			_list_scroll = 0
			_rebuild()
		"map_list":
			_query = ""
			_page = "maps"
			_rebuild()
		"map_info":
			var rv := str(main.get("_right_view"))
			if rv == "run":
				main.call("_on_back_pressed")
				_rebuild()
			elif rv == "script":
				main.call("_show_map_info")
				_rebuild()
			else:
				_page = _back_page
				if _page != "maps":
					_page = "menu"
					_list_idx = 0
					_list_scroll = 0
				_rebuild()
		"pokemon", "trainers", "items", "texts", "calc_list":
			_query = ""
			_page = "menu"
			_list_idx = 0
			_list_scroll = 0
			_rebuild()
		"pokemon_detail", "trainer_detail", "item_detail", "text_detail":
			var bp := _back_page
			_page = bp
			if (bp == "pokemon" or bp == "trainers" or bp == "items" or bp == "texts") and _detail_idx >= 0:
				_list_idx = _detail_idx
			_rebuild()
		"calc":
			if _sub == "egg" or _sub == "eggs":
				_sub = ""
			else:
				_page = "calc_list"
				_query = ""
				_sub = ""
			_rebuild()
		"battle":
			if _battle_sub == 0:
				_page = "menu"
				_list_idx = 0
				_list_scroll = 0
			else:
				_battle_sub = 0
			_rebuild()
		"battle_pick":
			_page = "battle"
			_battle_sub = 0
			_query = ""
			_rebuild()
		"sim":
			if _sim_sub == 2:
				_page = "menu"
				_query = ""
				_list_idx = 0
				_list_scroll = 0
			else:
				_sim_sub = 2
			_rebuild()
		"sim2":
			if _sim2_sub == 2:
				_page = "menu"
				_query = ""
				_list_idx = 0
				_list_scroll = 0
			else:
				_sim2_sub = 2
			_rebuild()
		"sim_pick":
			_page = "sim"
			_sim_sub = 2
			_query = ""
			_rebuild()
		"sim2_pick":
			_page = "sim2"
			_sim2_sub = 2
			_query = ""
			_rebuild()
		_:
			_page = "menu"
			_rebuild()

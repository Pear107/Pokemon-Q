class_name MapCanvas
extends Control

## 地图画布：用导出的元瓦片图集渲染单张地图，支持平移 / 缩放 / 碰撞 / 事件 / 边框 / 网格叠加。

signal hover_changed(text: String)
signal zoom_changed(value: float)
signal event_clicked(kind: String, event: Dictionary)

const CELL := 16.0

var map_data: Dictionary = {}
var atlas_tex: Texture2D = null

var zoom: float = 2.0
var pan: Vector2 = Vector2.ZERO
var show_collision: bool = false
var show_events: bool = true
var show_border: bool = true
var show_grid: bool = false

var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _press_pos: Vector2 = Vector2.ZERO
var _press_moved: bool = false
var _auto_fit: bool = true

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = Control.FOCUS_CLICK
	resized.connect(_on_resized)

func _on_resized() -> void:
	if map_data.is_empty():
		return
	if _auto_fit and size.x > 16.0 and size.y > 16.0:
		fit_view()
	else:
		queue_redraw()

func load_map(data: Dictionary, tex: Texture2D) -> void:
	map_data = data
	atlas_tex = tex
	_auto_fit = true
	if size.x > 16.0 and size.y > 16.0:
		fit_view()
	else:
		queue_redraw()

func fit_view() -> void:
	if map_data.is_empty():
		return
	_auto_fit = true
	if size.x <= 16.0 or size.y <= 16.0:
		queue_redraw()
		return
	var w: float = maxf(1.0, float(map_data.get("width", 1)))
	var h: float = maxf(1.0, float(map_data.get("height", 1)))
	# 预留外圈 2 格边框的显示空间与少量留白
	var sx: float = maxf(1.0, size.x - 16.0) / ((w + 4.0) * CELL)
	var sy: float = maxf(1.0, size.y - 16.0) / ((h + 4.0) * CELL)
	zoom = clampf(minf(sx, sy), 0.35, 6.0)
	pan = Vector2.ZERO
	zoom_changed.emit(zoom)
	queue_redraw()

func reset_view() -> void:
	zoom = clampf(zoom, 0.35, 6.0)
	pan = Vector2.ZERO
	queue_redraw()

func zoom_at(factor: float, anchor_pos: Vector2) -> void:
	if map_data.is_empty():
		return
	var old_zoom := zoom
	var new_zoom := clampf(zoom * factor, 0.35, 8.0)
	if is_equal_approx(old_zoom, new_zoom):
		return
	_auto_fit = false
	var map_px := Vector2(float(map_data.get("width", 1)), float(map_data.get("height", 1))) * CELL
	var origin_old := size * 0.5 - map_px * old_zoom * 0.5 + pan
	var q := anchor_pos - origin_old
	var origin_new := anchor_pos - q * (new_zoom / old_zoom)
	pan = origin_new - (size * 0.5 - map_px * new_zoom * 0.5)
	zoom = new_zoom
	zoom_changed.emit(zoom)
	queue_redraw()

func _origin() -> Vector2:
	if map_data.is_empty():
		return Vector2.ZERO
	var map_px := Vector2(float(map_data.get("width", 1)), float(map_data.get("height", 1))) * CELL * zoom
	return (size - map_px) * 0.5 + pan

func _cell_at(pos: Vector2) -> Vector2i:
	if map_data.is_empty():
		return Vector2i(-1, -1)
	var cells := CELL * zoom
	var rel := (pos - _origin()) / cells
	var x := int(floor(rel.x))
	var y := int(floor(rel.y))
	if x < 0 or y < 0 or x >= int(map_data.get("width", 0)) or y >= int(map_data.get("height", 0)):
		return Vector2i(-1, -1)
	return Vector2i(x, y)

func _gui_input(event: InputEvent) -> void:
	if map_data.is_empty():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(1.15, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(1.0 / 1.15, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
			_drag_last = mb.position
			if mb.pressed:
				grab_focus()
				_press_pos = mb.position
				_press_moved = false
			elif mb.button_index == MOUSE_BUTTON_LEFT and not _press_moved:
				_handle_click(mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			if mm.position.distance_to(_press_pos) > 6.0:
				_press_moved = true
			pan += mm.position - _drag_last
			_drag_last = mm.position
			_auto_fit = false
			queue_redraw()
		_update_hover(mm.position)

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover_changed.emit("")

func _handle_click(pos: Vector2) -> void:
	## 单击（非拖拽）事件标记：按 物件 → 告示 → 触发 的优先级发出信号，供主界面打开对应事件脚本。
	var cell := _cell_at(pos)
	if cell.x < 0:
		return
	for oe in map_data.get("object_events", []):
		if oe is Dictionary and int(oe.get("x", -99)) == cell.x and int(oe.get("y", -99)) == cell.y:
			if str(oe.get("script", "")) not in ["", "0x0", "NULL"]:
				event_clicked.emit("object", oe)
				return
	for be in map_data.get("bg_events", []):
		if be is Dictionary and int(be.get("x", -99)) == cell.x and int(be.get("y", -99)) == cell.y:
			if str(be.get("script", "")) not in ["", "0x0", "NULL"]:
				event_clicked.emit("sign", be)
				return
	for ce in map_data.get("coord_events", []):
		if ce is Dictionary and int(ce.get("x", -99)) == cell.x and int(ce.get("y", -99)) == cell.y:
			if str(ce.get("script", "")) not in ["", "0x0", "NULL"]:
				event_clicked.emit("trigger", ce)
				return

func _update_hover(pos: Vector2) -> void:
	var cell := _cell_at(pos)
	if cell.x < 0:
		hover_changed.emit("")
		return
	var w := int(map_data.get("width", 0))
	var i := cell.y * w + cell.x
	var metas: Array = map_data.get("metatiles", [])
	var colls: Array = map_data.get("collisions", [])
	var elevs: Array = map_data.get("elevations", [])
	var mt := int(metas[i]) if i < metas.size() else 0
	var coll := int(colls[i]) if i < colls.size() else 0
	var elev := int(elevs[i]) if i < elevs.size() else 0
	hover_changed.emit("格子 (%d, %d)　元瓦片 #%d　%s　高度 %d" % [
		cell.x, cell.y, mt, "碰撞（不可通行）" if coll == 1 else "可行走", elev])

func _draw() -> void:
	if map_data.is_empty() or atlas_tex == null:
		return
	var w := int(map_data.get("width", 0))
	var h := int(map_data.get("height", 0))
	if w <= 0 or h <= 0:
		return
	var cells := CELL * zoom
	var origin := _origin()
	var metas: Array = map_data.get("metatiles", [])
	var colls: Array = map_data.get("collisions", [])
	var cols := 16

	var x0 := maxi(0, int(floor((0.0 - origin.x) / cells)))
	var y0 := maxi(0, int(floor((0.0 - origin.y) / cells)))
	var x1 := mini(w, int(ceil((size.x - origin.x) / cells)))
	var y1 := mini(h, int(ceil((size.y - origin.y) / cells)))

	# 地图外圈边框（2 格厚，2x2 循环）
	if show_border:
		var border: Array = map_data.get("border", [])
		if border.size() >= 4:
			for by in range(-2, h + 2):
				for bx in range(-2, w + 2):
					if bx >= 0 and bx < w and by >= 0 and by < h:
						continue
					var bi: int = ((by + 2) % 2) * 2 + ((bx + 2) % 2)
					var bmt := int(border[bi]) & 0x3FF
					var bsx := (bmt % cols) * 16
					var bsy := (bmt / cols) * 16
					draw_texture_rect_region(atlas_tex,
						Rect2(origin + Vector2(bx, by) * cells, Vector2(cells, cells)),
						Rect2(bsx, bsy, 16, 16))

	# 地图主体
	for y in range(y0, y1):
		var row_base := y * w
		for x in range(x0, x1):
			var mt := int(metas[row_base + x])
			var sx := (mt % cols) * 16
			var sy := (mt / cols) * 16
			draw_texture_rect_region(atlas_tex,
				Rect2(origin + Vector2(x, y) * cells, Vector2(cells, cells)),
				Rect2(sx, sy, 16, 16))

	# 碰撞叠加
	if show_collision:
		for y in range(y0, y1):
			var row_base := y * w
			for x in range(x0, x1):
				if int(colls[row_base + x]) == 1:
					draw_rect(Rect2(origin + Vector2(x, y) * cells, Vector2(cells, cells)),
						Color(1.0, 0.28, 0.30, 0.34))

	# 网格
	if show_grid and cells >= 8.0:
		var grid_col := Color(1, 1, 1, 0.08)
		var top := origin.y + y0 * cells
		var bottom := origin.y + y1 * cells
		var left := origin.x + x0 * cells
		var right := origin.x + x1 * cells
		for x in range(x0, x1 + 1):
			draw_line(Vector2(origin.x + x * cells, top), Vector2(origin.x + x * cells, bottom), grid_col, 1.0)
		for y in range(y0, y1 + 1):
			draw_line(Vector2(left, origin.y + y * cells), Vector2(right, origin.y + y * cells), grid_col, 1.0)

	# 事件标记
	if show_events:
		var r := clampf(cells * 0.28, 2.0, 6.0)
		# 传送点：黄色菱形
		for wp in map_data.get("warp_events", []):
			var p := origin + Vector2(float(wp.get("x", 0)) + 0.5, float(wp.get("y", 0)) + 0.5) * cells
			var pts := PackedVector2Array([
				p + Vector2(0, -r * 1.2), p + Vector2(r * 1.0, 0),
				p + Vector2(0, r * 1.2), p + Vector2(-r * 1.0, 0)])
			draw_colored_polygon(pts, Color(1.0, 0.82, 0.35, 0.95))
		# 触发区域：橙色方框
		for ce in map_data.get("coord_events", []):
			var rect := Rect2(origin + Vector2(float(ce.get("x", 0)), float(ce.get("y", 0))) * cells, Vector2(cells, cells)).grow(-1.0)
			draw_rect(rect, Color(1.0, 0.55, 0.20, 0.95), false, maxf(1.5, cells * 0.1))
		# 告示牌 / 背景事件：紫色小方块
		for be in map_data.get("bg_events", []):
			var p := origin + Vector2(float(be.get("x", 0)) + 0.5, float(be.get("y", 0)) + 0.5) * cells
			var hs := maxf(2.0, r * 0.7)
			draw_rect(Rect2(p - Vector2(hs, hs), Vector2(hs, hs) * 2.0), Color(0.78, 0.55, 1.0, 0.95))
		# 物件（NPC）：青色圆点
		for oe in map_data.get("object_events", []):
			var p := origin + Vector2(float(oe.get("x", 0)) + 0.5, float(oe.get("y", 0)) + 0.5) * cells
			draw_circle(p, r * 0.85, Color(0.25, 0.85, 1.0, 0.72))
			draw_arc(p, r * 0.85, 0.0, TAU, 16, Color(0.05, 0.35, 0.5, 0.95), maxf(1.0, r * 0.22))

	# 地图外轮廓
	draw_rect(Rect2(origin, Vector2(w, h) * cells), Color(1, 1, 1, 0.22), false, 1.0)

extends RefCounted
## GBA 240×160 独立界面的公共绘制辅助（华丽大赛 / Easy Chat / Union Room 共用）。
## 通过 setup(ow) 绑定 overworld；所有绘制都在 overworld._draw() 调用栈内进行。

const W := 240
const H := 160

const C_BLACK := Color(0, 0, 0, 1)
const C_WHITE := Color(1, 1, 1, 1)
const C_TXT := Color(0.12, 0.14, 0.22, 1)
const C_SHD := Color(0.66, 0.70, 0.78, 1)
const C_SEL_BG := Color(1.0, 0.96, 0.70, 1)
const C_WIN := Color(0.98, 0.98, 0.94, 1)
const C_WIN_EDGE := Color(0.24, 0.26, 0.34, 1)
const C_BAR := Color(0.12, 0.42, 0.56, 1)
const C_BAR_TXT := Color(1, 1, 1, 1)

var ow = null

func setup(o) -> void:
	ow = o

# ---- 按键判定（与 pokenav_ui 一致：Z/Enter/Space = A，X/Backspace/Esc = B）----
func _is_a(k: int) -> bool:
	return k == KEY_Z or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE

func _is_b(k: int) -> bool:
	return k == KEY_X or k == KEY_BACKSPACE or k == KEY_ESCAPE

func _is_up(k: int) -> bool:
	return k == KEY_UP or k == KEY_W

func _is_down(k: int) -> bool:
	return k == KEY_DOWN or k == KEY_S

func _is_left(k: int) -> bool:
	return k == KEY_LEFT or k == KEY_A

func _is_right(k: int) -> bool:
	return k == KEY_RIGHT or k == KEY_D

# ---- 文本 ----
func _player_name() -> String:
	var pn := ""
	if ow != null:
		pn = str(ow.get("player_name"))
	if pn == "":
		pn = "BRENDAN"
	return pn

func _player_gender() -> String:
	var g := ""
	if ow != null:
		g = str(ow.get("player_gender")).to_upper()
	return "FEMALE" if g == "FEMALE" else "MALE"

func _prep(text: String, vars: Dictionary = {}) -> String:
	var t := str(text)
	t = t.replace("{PLAYER}", _player_name())
	for i in range(1, 4):
		var key := "STR_VAR_%d" % i
		t = t.replace("{%s}" % key, str(vars.get(key, "")))
	t = t.replace("{RIVAL}", "BRENDAN" if _player_gender() == "FEMALE" else "MAY")
	t = t.replace("{PKMN}", "PKMN")
	t = t.replace("{POKEBLOCK}", "POKéBLOCK")
	t = t.replace("{A_BUTTON}", "A")
	t = t.replace("{B_BUTTON}", "B")
	t = t.replace("{START_BUTTON}", "START")
	t = t.replace("{DPAD_UPDOWN}", "")
	t = t.replace("{DPAD_NONE}", "")
	t = t.replace("{DPAD_LEFT_RIGHT}", "")
	t = t.replace("—", "-")
	t = t.replace("…", "...")
	t = t.replace("“", "\"")
	t = t.replace("”", "\"")
	t = t.replace("\\p", "\n")
	t = t.replace("\\l", "\n")
	t = t.replace("\\n", "\n")
	t = t.replace("$", "")
	t = t.replace("♂", "M")
	t = t.replace("♀", "F")
	# 去掉其余 {XXX} 控制符 / {PAUSE n} / {DYNAMIC n} / 占位符
	var out := ""
	var i := 0
	var n := t.length()
	while i < n:
		var ch := t.substr(i, 1)
		if ch == "{":
			var j := t.find("}", i)
			if j > i:
				var tok := t.substr(i + 1, j - i - 1)
				if tok.begins_with("PAUSE") or tok.begins_with("WAIT") or tok.begins_with("DYNAMIC") \
						or tok.begins_with("COLOR") or tok.begins_with("HIGHLIGHT") or tok.begins_with("SHADOW") \
						or tok == "/COLOR" or tok.begins_with("CLEAR") or tok.begins_with("STR_VAR"):
					i = j + 1
					continue
				if tok == "UP_ARROW":
					out += "^"
					i = j + 1
					continue
				if tok == "DOWN_ARROW":
					out += "v"
					i = j + 1
					continue
				if tok == "LEFT_ARROW":
					out += "<"
					i = j + 1
					continue
				if tok == "RIGHT_ARROW":
					out += ">"
					i = j + 1
					continue
		out += ch
		i += 1
	return out

func _tw(text: String, narrow: bool = false) -> float:
	if ow == null:
		return 0.0
	return ow._pdx_text_width(text, narrow)

func _clip(text: String, max_w: float, narrow: bool = false) -> String:
	var t := text
	if _tw(t, narrow) <= max_w:
		return t
	var out := ""
	for ch in t:
		if _tw(out + ch, narrow) > max_w:
			break
		out += ch
	return out

func _wrap(text: String, max_w: float, narrow: bool = false) -> Array:
	var res: Array = []
	var paras := text.split("\n")
	for para_v in paras:
		var para := str(para_v)
		if para == "":
			res.append("")
			continue
		var words := para.split(" ")
		var line := ""
		for w_v in words:
			var w := str(w_v)
			var cand := w if line == "" else line + " " + w
			if _tw(cand, narrow) <= max_w:
				line = cand
			else:
				if line != "":
					res.append(line)
					line = ""
				while _tw(w, narrow) > max_w and w.length() > 1:
					var part := ""
					var idx := 0
					while idx < w.length():
						var ch := w.substr(idx, 1)
						if _tw(part + ch, narrow) > max_w:
							break
						part += ch
						idx += 1
					if part == "":
						break
					res.append(part)
					w = w.substr(part.length())
				line = w
		if line != "":
			res.append(line)
	return res

func _draw_text(pos: Vector2, text: String, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD) -> void:
	if text == "" or ow == null:
		return
	ow._pdx_draw_text(pos, text, narrow, shd, fg)

func _draw_center(y: float, text: String, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD, cx: float = 120.0) -> void:
	if text == "":
		return
	var w := _tw(text, narrow)
	_draw_text(Vector2(round(cx - w / 2.0), y), text, narrow, fg, shd)

func _draw_right(right_x: float, y: float, text: String, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD) -> void:
	var w := _tw(text, narrow)
	_draw_text(Vector2(round(right_x - w), y), text, narrow, fg, shd)

# ---- 面板 / 形状 ----
func _panel(rect: Rect2, fill: Color = C_WIN, edge: Color = C_WIN_EDGE) -> void:
	if ow == null:
		return
	ow.draw_rect(rect, edge)
	if rect.size.x > 2.0 and rect.size.y > 2.0:
		ow.draw_rect(Rect2(rect.position + Vector2(1, 1), rect.size - Vector2(2, 2)), fill)

func _fill(rect: Rect2, col: Color) -> void:
	if ow != null:
		ow.draw_rect(rect, col)

func _tri_right(pos: Vector2, col: Color = C_TXT) -> void:
	if ow == null:
		return
	ow.draw_colored_polygon(PackedVector2Array([pos, pos + Vector2(0, 9), pos + Vector2(6, 4.5)]), col)

func _tri_down(pos: Vector2, col: Color = C_TXT) -> void:
	if ow == null:
		return
	ow.draw_colored_polygon(PackedVector2Array([pos, pos + Vector2(9, 0), pos + Vector2(4.5, 6)]), col)

func _tex(path: String) -> Texture2D:
	if ow == null:
		return null
	return ow._get_tex(path)

func _draw_tex(path: String, pos: Vector2, mod: Color = C_WHITE) -> void:
	var t := _tex(path)
	if t != null:
		ow.draw_texture(t, pos, mod)

func _draw_tex_rect(path: String, dst: Rect2, src: Rect2, mod: Color = C_WHITE) -> void:
	var t := _tex(path)
	if t != null:
		ow.draw_texture_rect_region(t, dst, src, mod)

func _draw_trainer_pic(gender: String, pos: Vector2, size: float = 32.0) -> void:
	var g := str(gender).to_upper()
	var path := "res://assets/gba/battle/trainers/front/may.png" if g == "FEMALE" else "res://assets/gba/battle/trainers/front/brendan.png"
	var t := _tex(path)
	if t != null:
		ow.draw_texture_rect(t, Rect2(pos, Vector2(size, size)), false)

func _draw_mon_icon(species: String, pos: Vector2, size: float = 32.0) -> void:
	var sp := str(species).strip_edges().to_upper().replace("SPECIES_", "")
	var path := "res://assets/gba/battle/menu/icons/%s.png" % sp
	var t := _tex(path)
	if t != null:
		ow.draw_texture_rect_region(t, Rect2(pos, Vector2(size, size)), Rect2(0, 0, 32, 32))

func _gender_badge(pos: Vector2, gender: String) -> void:
	var g := str(gender).to_upper()
	var col := Color(0.18, 0.42, 0.90, 1) if g != "FEMALE" else Color(0.92, 0.36, 0.48, 1)
	var letter := "F" if g == "FEMALE" else "M"
	_fill(Rect2(pos, Vector2(10, 10)), col)
	_draw_text(pos + Vector2(2, -3), letter, true, C_WHITE, Color(0, 0, 0, 0.5))

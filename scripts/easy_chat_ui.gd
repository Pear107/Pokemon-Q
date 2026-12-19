extends "res://scripts/gba_screen.gd"
## EASY CHAT（简单聊天）编辑器：原版 src/easy_chat.c 的 PROFILE / BATTLE START /
## BATTLE WON / BATTLE LOST 四组短语，每组 6 个词槽（PROFILE 用前 4 个），
## 词条从 22 个原版词组（data/easy_chat.json，1815 词）中挑选，结果按 SaveBlock1
## 的 6×u16 词 ID 格式写入 easy_chat_* 字段（与存档二进制导出对齐）。
## 性别：原版 easy_chat.c TryAddInterviewObjectEvents 按主角性别选
## OBJ_EVENT_GFX_RIVAL_BRENDAN_NORMAL（男）/ RIVAL_MAY_NORMAL（女）作为主角形象，
## 这里用对应性别的训练家立绘（brendan / may）并显示名字与性别标记。

const DATA_PATH := "res://data/easy_chat.json"
const EMPTY_WORD := 0xFFFF
const PHRASE_SLOTS := 6
const MODE_KEYS := ["profile", "battle_start", "battle_won", "battle_lost"]
const MODE_TITLES := ["PROFILE", "BATTLE START", "UPON WINNING", "UPON LOSING"]
const MODE_LEN := [4, 6, 6, 6]
const VISIBLE_WORDS := 6

const C_BG := Color(0.11, 0.35, 0.60, 1)
const C_BG2 := Color(0.07, 0.24, 0.44, 1)
const C_SEL_ROW := Color(0.96, 0.88, 0.48, 1)

var opened := false
var d: Dictionary = {}
var groups: Array = []
var word_text: Dictionary = {}
var defaults: Dictionary = {}
var page := "mode"
var mode := 0
var cursor := 0
var slot := 0
var ids: Array = []
var group_cursor := 0
var word_cursor := 0
var word_scroll := 0
var frame := 0


func setup(o) -> void:
	super.setup(o)
	_load_data()


func _load_data() -> void:
	if not d.is_empty():
		return
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	d = parsed as Dictionary
	groups = d.get("groups", []) as Array
	word_text = {}
	for g_v in groups:
		if not (g_v is Dictionary):
			continue
		for w_v in ((g_v as Dictionary).get("words", []) as Array):
			if w_v is Dictionary:
				word_text[int((w_v as Dictionary).get("id", 0))] = str((w_v as Dictionary).get("text", ""))
	var defs = d.get("defaults", {})
	defaults = defs as Dictionary if defs is Dictionary else {}


func open() -> bool:
	if opened:
		return false
	_load_data()
	page = "mode"
	mode = 0
	cursor = 0
	frame = 0
	ids = _effective_phrase(mode)
	opened = true
	return true


func close() -> bool:
	if not opened:
		return false
	opened = false
	return true


func is_open() -> bool:
	return opened


func tick() -> void:
	if opened:
		frame += 1


# ---- 数据 / 存取 ----
func _phrase_len(m: int) -> int:
	return int(MODE_LEN[clampi(m, 0, 3)])


func _sav_key(m: int) -> String:
	return "easy_chat_" + str(MODE_KEYS[clampi(m, 0, 3)])


func _pad(arr: Array, n: int, fill) -> Array:
	var out: Array = []
	for i in range(PHRASE_SLOTS):
		if i < arr.size() and arr[i] != null and int(arr[i]) != 0:
			out.append(int(arr[i]))
		elif i < n:
			out.append(fill)
		else:
			out.append(EMPTY_WORD)
	return out


func _default_ids(m: int) -> Array:
	var raw = defaults.get(str(MODE_KEYS[clampi(m, 0, 3)]), [])
	var arr: Array = raw as Array if raw is Array else []
	return _pad(arr, _phrase_len(m), EMPTY_WORD)


func _extras() -> Dictionary:
	if ow == null:
		return {}
	var ex = ow.get("_sav_sb1_extras")
	if ex is Dictionary:
		return ex as Dictionary
	return {}


func _effective_phrase(m: int) -> Array:
	var ex := _extras()
	var key := _sav_key(m)
	if ex.has(key) and ex[key] is Array:
		var raw := ex[key] as Array
		var out: Array = []
		for i in range(PHRASE_SLOTS):
			if i < raw.size():
				out.append(int(raw[i]) if raw[i] != null else EMPTY_WORD)
			else:
				out.append(EMPTY_WORD)
		for i in range(_phrase_len(m)):
			if int(out[i]) == 0:
				out[i] = EMPTY_WORD
		return out
	return _default_ids(m)


func _store_phrase(m: int, arr: Array) -> void:
	if ow == null:
		return
	var ex := _extras()
	ex[_sav_key(m)] = _pad(arr, _phrase_len(m), EMPTY_WORD)
	ow.set("_sav_sb1_extras", ex)


func get_phrase_ids(m: int) -> Array:
	return _effective_phrase(m)


func set_phrase_ids(m: int, arr: Array) -> void:
	_store_phrase(m, arr)
	if mode == m and page != "mode":
		ids = _effective_phrase(m)


func reset_phrase(m: int) -> void:
	_store_phrase(m, _default_ids(m))
	if mode == m:
		ids = _effective_phrase(m)


func _word_str(id: int) -> String:
	if id == EMPTY_WORD or id == 0:
		return ""
	if word_text.has(id):
		return str(word_text[id])
	return ""


func get_phrase_text(m: int) -> String:
	return compose_ids(_effective_phrase(m), m)


## 把 6×u16 词 ID 数组拼成可显示短语（不读写存档，供 Union Room 聊天复用）。
const PUNCT_WORDS := ["?", "!", "!!", "…", "...", ".", ",", "-", "~"]

func _is_punct_word(w: String) -> bool:
	return PUNCT_WORDS.has(w)

func compose_ids(arr: Array, m: int = 0) -> String:
	var out := ""
	for i in range(mini(_phrase_len(m), arr.size())):
		var w := _word_str(int(arr[i]))
		if w == "":
			continue
		if out == "" or _is_punct_word(w):
			out += w
		else:
			out += " " + w
	return _prep(out)


## 原版 easy_chat.c：男 → RIVAL_BRENDAN_NORMAL，女 → RIVAL_MAY_NORMAL。
func get_avatar_gfx() -> String:
	return "RIVAL_MAY_NORMAL" if _player_gender() == "FEMALE" else "RIVAL_BRENDAN_NORMAL"


func get_avatar_pic() -> String:
	return "may" if _player_gender() == "FEMALE" else "brendan"


# ---- 词组列表 ----
func _group_words(gi: int) -> Array:
	if gi < 0 or gi >= groups.size():
		return []
	var g: Dictionary = groups[gi] as Dictionary
	var out: Array = []
	for w_v in (g.get("words", []) as Array):
		if w_v is Dictionary and bool((w_v as Dictionary).get("enabled", true)):
			out.append(w_v)
	return out


func _group_of_word(id: int) -> int:
	var gid := id >> 9
	for gi in range(groups.size()):
		if int((groups[gi] as Dictionary).get("id", -1)) == gid:
			return gi
	return 0


func _enter_edit(m: int) -> void:
	mode = clampi(m, 0, 3)
	ids = _effective_phrase(mode)
	slot = 0
	page = "edit"


func _enter_words() -> void:
	var cur_id := int(ids[slot]) if slot < ids.size() else EMPTY_WORD
	group_cursor = _group_of_word(cur_id) if cur_id != EMPTY_WORD and cur_id != 0 else 0
	word_cursor = 0
	word_scroll = 0
	var words := _group_words(group_cursor)
	if cur_id != EMPTY_WORD and cur_id != 0:
		for i in range(words.size()):
			if int((words[i] as Dictionary).get("id", 0)) == cur_id:
				word_cursor = i
				break
	if word_cursor >= VISIBLE_WORDS:
		word_scroll = word_cursor - VISIBLE_WORDS + 1
	page = "words"


func _pick_word(w: Dictionary) -> void:
	ids[slot] = int(w.get("id", EMPTY_WORD))
	_store_phrase(mode, ids)
	page = "edit"
	if slot < _phrase_len(mode) - 1 and slot < ids.size() - 1:
		slot += 1


func _change_group(delta: int) -> void:
	if groups.is_empty():
		return
	group_cursor = posmod(group_cursor + delta, groups.size())
	word_cursor = 0
	word_scroll = 0


func handle_key(keycode: int) -> void:
	if not opened:
		return
	match page:
		"mode":
			if _is_up(keycode):
				cursor = posmod(cursor - 1, 4)
			elif _is_down(keycode):
				cursor = posmod(cursor + 1, 4)
			elif _is_a(keycode):
				_enter_edit(cursor)
			elif _is_b(keycode):
				close()
		"edit":
			if _is_up(keycode):
				slot = posmod(slot - 1, _phrase_len(mode))
			elif _is_down(keycode):
				slot = posmod(slot + 1, _phrase_len(mode))
			elif _is_a(keycode):
				_enter_words()
			elif _is_b(keycode):
				page = "mode"
		"words":
			var words := _group_words(group_cursor)
			if _is_left(keycode):
				_change_group(-1)
			elif _is_right(keycode):
				_change_group(1)
			elif _is_up(keycode):
				if not words.is_empty():
					word_cursor = posmod(word_cursor - 1, words.size())
			elif _is_down(keycode):
				if not words.is_empty():
					word_cursor = posmod(word_cursor + 1, words.size())
			elif _is_a(keycode):
				if not words.is_empty() and word_cursor < words.size():
					_pick_word(words[word_cursor] as Dictionary)
			elif _is_b(keycode):
				page = "edit"
			# 保持滚动窗口
			var total := words.size()
			if word_cursor < word_scroll:
				word_scroll = word_cursor
			elif word_cursor >= word_scroll + VISIBLE_WORDS:
				word_scroll = word_cursor - VISIBLE_WORDS + 1
			word_scroll = clampi(word_scroll, 0, maxi(0, total - VISIBLE_WORDS))


func get_state() -> Dictionary:
	var words := _group_words(group_cursor)
	var gname := ""
	if group_cursor >= 0 and group_cursor < groups.size():
		gname = str((groups[group_cursor] as Dictionary).get("name", ""))
	return {
		"open": opened, "page": page, "mode": mode, "cursor": cursor, "slot": slot,
		"ids": ids.duplicate(), "text": get_phrase_text(mode), "mode_phrases": [
			get_phrase_text(0), get_phrase_text(1), get_phrase_text(2), get_phrase_text(3)],
		"group_cursor": group_cursor, "group_name": gname, "group_count": groups.size(),
		"word_cursor": word_cursor, "word_scroll": word_scroll, "word_count": words.size(),
		"avatar_gfx": get_avatar_gfx(), "avatar_pic": get_avatar_pic(),
		"player_gender": _player_gender(), "player_name": _player_name(),
	}


func set_state(st: Dictionary) -> void:
	if st.has("mode"):
		mode = clampi(int(st["mode"]), 0, 3)
	if st.has("page"):
		page = str(st["page"])
	if st.has("cursor"):
		cursor = clampi(int(st["cursor"]), 0, 3)
	if st.has("slot"):
		slot = clampi(int(st["slot"]), 0, _phrase_len(mode) - 1)
	if st.has("group_cursor"):
		group_cursor = clampi(int(st["group_cursor"]), 0, maxi(0, groups.size() - 1))
	ids = _effective_phrase(mode)


# ---- 绘制 ----
func draw() -> void:
	if not opened or ow == null:
		return
	_fill(Rect2(0, 0, W, H), C_BG)
	_fill(Rect2(0, 0, W, 18), C_BG2)
	_draw_text(Vector2(6, 1), "EASY CHAT", false, C_WHITE, Color(0.0, 0.1, 0.2, 1))
	# 右上角：主角名字 + 性别标记（原版按性别选 RIVAL_BRENDAN_NORMAL / RIVAL_MAY_NORMAL）
	var pn := _player_name()
	_draw_right(232, 1, pn, false, C_WHITE, Color(0.0, 0.1, 0.2, 1))
	match page:
		"mode":
			_draw_mode()
		"edit":
			_draw_edit()
		"words":
			_draw_words()
	_fill(Rect2(0, 142, W, 18), C_BG2)
	var hint := "A:EDIT  B:CLOSE"
	if page == "edit":
		hint = "A:CHANGE WORD  B:BACK"
	elif page == "words":
		hint = "A:SET WORD  B:BACK"
	_draw_text(Vector2(4, 143), hint, true, C_WHITE, Color(0.0, 0.1, 0.2, 1))


func _draw_mode() -> void:
	# 右侧人物卡：性别的训练家立绘（brendan / may）
	_panel(Rect2(184, 22, 52, 84))
	_draw_trainer_pic(_player_gender(), Vector2(194, 26), 32.0)
	_gender_badge(Vector2(206, 56), _player_gender())
	_draw_center(78, _clip(_player_name(), 46.0), true, C_TXT, C_SHD, 210)
	var tape := ["PROFILE", "BATTLE START", "BATTLE WON", "BATTLE LOST"]
	for i in range(4):
		var ry := 22.0 + i * 28.0
		var rr := Rect2(4, ry, 176, 26)
		if i == cursor:
			_panel(rr, C_SEL_ROW)
			_tri_right(Vector2(8, ry + 8))
		else:
			_panel(rr)
		var title := str(tape[i])
		var tw := _tw(title, true)
		_draw_text(Vector2(18, ry + 5), title, true, C_TXT, C_SHD)
		var prev := get_phrase_text(i)
		if prev == "":
			prev = "(EMPTY)"
		_draw_text(Vector2(18 + tw + 4, ry + 5), _clip(prev, 154.0 - tw - 4.0, true), true, Color(0.25, 0.3, 0.42, 1), C_SHD)


func _draw_edit() -> void:
	var n := _phrase_len(mode)
	_panel(Rect2(4, 20, 232, 52))
	_draw_text(Vector2(8, 22), "%s (%d WORDS)" % [str(MODE_TITLES[mode]), n], true, Color(0.18, 0.3, 0.5, 1), C_SHD)
	var lines := _wrap(get_phrase_text(mode), 216.0, false)
	var shown := 0
	for ln in lines:
		if shown >= 2:
			break
		_draw_text(Vector2(8, 38 + shown * 14), str(ln), false, C_TXT, C_SHD)
		shown += 1
	# 词槽
	var gap := 2.0
	var slot_w: float = floorf((232.0 - (n - 1) * gap) / float(maxi(1, n)))
	var total_w := n * slot_w + (n - 1) * gap
	var x0: float = roundf((W - total_w) / 2.0)
	for i in range(n):
		var r := Rect2(x0 + i * (slot_w + gap), 80, slot_w, 22)
		if i == slot:
			_panel(r, C_SEL_ROW)
			_draw_text(Vector2(r.position.x + 4, 83), ">", true, C_TXT, C_SHD)
		else:
			_panel(r)
		var w := _word_str(int(ids[i])) if i < ids.size() else ""
		if w == "":
			_draw_text(Vector2(r.position.x + 3, 83), "-", true, Color(0.55, 0.55, 0.6, 1), C_SHD)
		else:
			_draw_text(Vector2(r.position.x + (10 if i == slot else 3), 83), _clip(w, slot_w - (12.0 if i == slot else 6.0), true), true, C_TXT, C_SHD)
	# 提示
	_draw_text(Vector2(8, 110), "CHOOSE A WORD SLOT AND PRESS A.", true, C_WHITE, Color(0, 0.1, 0.2, 1))
	_draw_text(Vector2(8, 127), "WORDS: %d GROUPS / %d WORDS" % [groups.size(), word_text.size()], true, C_WHITE, Color(0, 0.1, 0.2, 1))


func _draw_words() -> void:
	var words := _group_words(group_cursor)
	var gname := ""
	if group_cursor >= 0 and group_cursor < groups.size():
		gname = str((groups[group_cursor] as Dictionary).get("name", ""))
	# 词组标题栏（左右切换）
	_panel(Rect2(4, 18, 232, 18), Color(0.14, 0.42, 0.72, 1))
	_draw_text(Vector2(8, 20), "<", true, C_SEL_ROW, Color(0, 0.1, 0.2, 1))
	_draw_center(20, "%d/%d %s (%d)" % [group_cursor + 1, groups.size(), _clip(gname, 130.0), words.size()], true, C_WHITE, Color(0, 0.1, 0.2, 1))
	_draw_right(232, 20, ">", true, C_SEL_ROW, Color(0, 0.1, 0.2, 1))
	# 词条列表
	_panel(Rect2(4, 38, 232, 103))
	if words.is_empty():
		_draw_center(80, "NO WORDS", true, C_TXT, C_SHD)
		return
	var end_i := mini(words.size(), word_scroll + VISIBLE_WORDS)
	for vi in range(word_scroll, end_i):
		var y := 40.0 + (vi - word_scroll) * 17.0
		var wv: Dictionary = words[vi] as Dictionary
		if vi == word_cursor:
			_fill(Rect2(6, y, 228, 15), C_SEL_ROW)
			_tri_right(Vector2(8, y + 3))
		_draw_text(Vector2(18, y), _clip(str(wv.get("text", "")), 200.0), false, C_TXT, C_SHD)
	if word_scroll > 0:
		_draw_text(Vector2(222, 38), "^", true, Color(0.3, 0.4, 0.6, 1), C_SHD)
	if word_scroll + VISIBLE_WORDS < words.size():
		_draw_text(Vector2(222, 132), "v", true, Color(0.3, 0.4, 0.6, 1), C_SHD)

extends "res://scripts/gba_screen.gd"
## UNION ROOM（联合房间）：原版 src/union_room.c 的本地离线复刻。
## 单机没有无线联机对象，这里用 3 名本地模拟训练家（男女都有）作为同房间玩家，
## 支持 大厅 → 选择对象 → GREETINGS / BATTLE / CHAT / EXIT 交互、查看训练家卡、
## 用 Easy Chat 短语聊天。所有对方台词严格按对方性别的原版文本分支选取：
##   sHiDoSomethingTexts[2(again)][2(gender)]、sText_WaitOrShowCardTexts[gender][4]、
##   sStartActivityTexts[2(again)][2(gender)][3]、sBattleReactionTexts[gender][4]、
##   sChatReactionTexts[gender][4]、sTrainerCardReactionTexts[gender][2]、
##   sIfYouWantToDoSomethingTexts[gender] 等（data/union_room.json，源自 src/data/union_room.h）。
## 性别索引：0 = MALE、1 = FEMALE（原版 GENDER_COUNT 约定）。

const DATA_PATH := "res://data/union_room.json"
const META_PATH := "res://assets/gba/intro/birch_speech/bs_meta.json"
const EASY_CHAT_PATH := "res://data/easy_chat.json"

const PEER_CLASSES_M := ["YOUNGSTER", "BUG CATCHER", "EXPERT", "COOLTRAINER"]
const PEER_CLASSES_F := ["LASS", "BEAUTY", "HEX MANIAC", "COOLTRAINER"]
const ACTION_LABELS := ["GREETINGS", "BATTLE", "CHAT", "EXIT"]

const C_BG := Color(0.10, 0.12, 0.34, 1)
const C_BG2 := Color(0.05, 0.06, 0.20, 1)
const C_PANEL := Color(0.94, 0.96, 1.0, 1)
const C_PANEL_EDGE := Color(0.05, 0.05, 0.16, 1)
const C_SEL_ROW := Color(1.0, 0.88, 0.42, 1)
const C_PLAYER_LINE := Color(0.14, 0.30, 0.78, 1)
const C_PEER_LINE := Color(0.66, 0.16, 0.34, 1)

var opened := false
var d: Dictionary = {}
var arrays: Dictionary = {}
var texts: Dictionary = {}
var meta_male: Array = []
var meta_female: Array = []
var easy_chat_defaults: Dictionary = {}

var page := "lobby"
var cursor := 0
var action_cursor := 0
var peer_idx := 0
var peers: Array = []
var dialog_pages: Array = []
var dialog_i := 0
var dialog_next_page := "peer"
var dialog_return_page := "peer"
var chat_log: Array = []
var frame := 0
var _rng := RandomNumberGenerator.new()
var _data_loaded := false


func setup(o) -> void:
	super.setup(o)
	_load_data()


func _load_data() -> void:
	if not _data_loaded:
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				d = parsed as Dictionary
				var arr = d.get("arrays", {})
				arrays = arr as Dictionary if arr is Dictionary else {}
				var tx = d.get("texts", {})
				texts = tx as Dictionary if tx is Dictionary else {}
		var mf := FileAccess.open(META_PATH, FileAccess.READ)
		if mf != null:
			var mp = JSON.parse_string(mf.get_as_text())
			mf.close()
			if mp is Dictionary:
				var mm = (mp as Dictionary).get("male_names", [])
				var ff = (mp as Dictionary).get("female_names", [])
				meta_male = mm as Array if mm is Array else []
				meta_female = ff as Array if ff is Array else []
		var ef := FileAccess.open(EASY_CHAT_PATH, FileAccess.READ)
		if ef != null:
			var ep = JSON.parse_string(ef.get_as_text())
			ef.close()
			if ep is Dictionary:
				var ed = (ep as Dictionary).get("defaults", {})
				easy_chat_defaults = ed as Dictionary if ed is Dictionary else {}
		_data_loaded = true
	if meta_male.is_empty():
		meta_male = ["TERRY", "JUDE", "REID", "MILTON"]
	if meta_female.is_empty():
		meta_female = ["KIMMY", "SARA", "LUCY", "BELLA"]


func open() -> bool:
	if opened:
		return false
	_load_data()
	_rng.seed = 12345 + _trainer_id()
	peer_idx = 0
	cursor = 0
	action_cursor = 0
	chat_log.clear()
	_build_peers()
	page = "lobby"
	frame = 0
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


# ---- 数据访问 ----
func _trainer_id() -> int:
	if ow != null:
		return int(ow.get("player_trainer_id"))
	return 12345


func _arr(name: String) -> Array:
	var v = arrays.get(name, [])
	return v as Array if v is Array else []


func _tx(key: String, fallback: String = "") -> String:
	var s := str(texts.get(key, ""))
	if s == "":
		return fallback
	return s


func _gidx(gender: String) -> int:
	return 1 if str(gender).to_upper() == "FEMALE" else 0


func _player() -> Dictionary:
	var g := _player_gender()
	return {
		"id": 0, "name": _player_name(), "gender": g, "is_player": true,
		"gfx": "LINK_MAY" if g == "FEMALE" else "LINK_BRENDAN",
		"class": "PKMN TRAINER", "trainer_id": _trainer_id(),
	}


func _stats() -> Dictionary:
	if ow == null:
		return {}
	var gs = ow.get("_gs")
	if not (gs is Dictionary):
		return {}
	var recs = (gs as Dictionary).get("records", {})
	if not (recs is Dictionary):
		return {}
	var r := recs as Dictionary
	if not r.has("union_room") or not (r["union_room"] is Dictionary):
		r["union_room"] = {"greetings": 0, "chats": 0, "battles": 0, "wins": 0, "met": []}
	var ur: Dictionary = r["union_room"] as Dictionary
	for k in ["greetings", "chats", "battles", "wins"]:
		if not ur.has(k):
			ur[k] = 0
	if not ur.has("met") or not (ur["met"] is Array):
		ur["met"] = []
	return ur


func _build_peers() -> void:
	peers.clear()
	var stats := _stats()
	var met: Array = (stats.get("met", []) as Array) if not stats.is_empty() else []
	var pn := _player_name()
	var used := {pn: true}
	var rng := _rng
	# 固定 1 男 1 女 + 1 名随机性别，保证两种性别文本都能遇到
	var defs := [["MALE", 0], ["FEMALE", 1], ["RANDOM", 2]]
	for i in range(defs.size()):
		var g := str(defs[i][0])
		if g == "RANDOM":
			g = "FEMALE" if rng.randi() % 2 == 1 else "MALE"
		var pool: Array = meta_female if g == "FEMALE" else meta_male
		var nm := str(pool[rng.randi() % maxi(1, pool.size())])
		var tries := 0
		while used.has(nm) and tries < 20:
			nm = str(pool[rng.randi() % pool.size()])
			tries += 1
		used[nm] = true
		var classes: Array = PEER_CLASSES_F if g == "FEMALE" else PEER_CLASSES_M
		peers.append({
			"id": i + 1, "name": nm, "gender": g, "is_player": false,
			"gfx": "LINK_MAY" if g == "FEMALE" else "LINK_BRENDAN",
			"class": str(classes[rng.randi() % classes.size()]),
			"trainer_id": (10000 + (rng.randi() % 8999) * 10 + i) & 0xFFFF,
			"level": 12 + int(rng.randi() % 20),
			"met": met.has(nm), "greeted": false,
		})


func _peer() -> Dictionary:
	if peers.is_empty():
		return {}
	return peers[clampi(peer_idx, 0, peers.size() - 1)] as Dictionary


func _fmt(tpl: String, peer: Dictionary = {}) -> String:
	var vars := {"STR_VAR_1": str(peer.get("name", "")), "STR_VAR_2": str(peer.get("name", "")), "STR_VAR_3": str(peer.get("name", ""))}
	return _prep(tpl, vars)


# ---- 按原版性别索引取文本 ----
func _hi_text(peer: Dictionary, again: bool) -> String:
	var a := _arr("sHiDoSomethingTexts")
	var ai := 1 if again else 0
	if ai < a.size() and a[ai] is Array:
		var row: Array = a[ai] as Array
		var gi := _gidx(str(peer.get("gender", "MALE")))
		if gi < row.size():
			return _fmt(str(row[gi]), peer)
	return _fmt("Hiya! Is there something that you wanted to do?", peer)


func _wait_or_show(peer: Dictionary, idx: int) -> String:
	var a := _arr("sText_WaitOrShowCardTexts")
	var gi := _gidx(str(peer.get("gender", "MALE")))
	if gi < a.size() and a[gi] is Array:
		var row: Array = a[gi] as Array
		if idx < row.size() and row[idx] != null:
			return _fmt(str(row[idx]), peer)
	return ""


func _start_activity(peer: Dictionary, again: bool, act: int) -> String:
	var a := _arr("sStartActivityTexts")
	var ai := 1 if again else 0
	var gi := _gidx(str(peer.get("gender", "MALE")))
	if ai < a.size() and a[ai] is Array:
		var row1: Array = a[ai] as Array
		if gi < row1.size() and row1[gi] is Array:
			var row2: Array = row1[gi] as Array
			if act < row2.size():
				return _fmt(str(row2[act]), peer)
	return ""


func _gender_line(arr_name: String, peer: Dictionary, idx: int) -> String:
	var a := _arr(arr_name)
	var gi := _gidx(str(peer.get("gender", "MALE")))
	if gi < a.size() and a[gi] is Array:
		var row: Array = a[gi] as Array
		if idx >= 0 and idx < row.size():
			return _fmt(str(row[idx]), peer)
	return ""


func _exit_line(peer: Dictionary) -> String:
	var a := _arr("sIfYouWantToDoSomethingTexts")
	var gi := _gidx(str(peer.get("gender", "MALE")))
	if gi < a.size():
		return _fmt(str(a[gi]), peer)
	return ""


func peer_greeting(peer: Dictionary, again: bool = false) -> String:
	return _hi_text(peer, again)


func peer_action_line(peer: Dictionary, kind: String, idx: int = 0) -> String:
	match kind:
		"wait_or_show":
			return _wait_or_show(peer, idx)
		"start_activity":
			return _start_activity(peer, false, idx)
		"start_activity_again":
			return _start_activity(peer, true, idx)
		"battle_reaction":
			return _gender_line("sBattleReactionTexts", peer, idx)
		"chat_reaction":
			return _gender_line("sChatReactionTexts", peer, idx)
		"card_reaction":
			return _gender_line("sTrainerCardReactionTexts", peer, idx)
		"exit":
			return _exit_line(peer)
	return ""


func _easy_chat_profile_text() -> String:
	if ow != null:
		var ex = ow.get("_sav_sb1_extras")
		if ex is Dictionary and (ex as Dictionary).has("easy_chat_profile"):
			var raw = (ex as Dictionary)["easy_chat_profile"]
			if raw is Array:
				var ec_script = load("res://scripts/easy_chat_ui.gd")
				if ec_script != null:
					var tmp = ec_script.new()
					tmp.setup(ow)
					return tmp.compose_ids(raw as Array, 0)
	var defs: Array = (easy_chat_defaults.get("profile", []) as Array) if not easy_chat_defaults.is_empty() else []
	if not defs.is_empty():
		var ef := FileAccess.open(EASY_CHAT_PATH, FileAccess.READ)
		if ef != null:
			var parsed = JSON.parse_string(ef.get_as_text())
			ef.close()
			if parsed is Dictionary:
				var wt := {}
				for g_v in ((parsed as Dictionary).get("groups", []) as Array):
					if g_v is Dictionary:
						for w_v in ((g_v as Dictionary).get("words", []) as Array):
							if w_v is Dictionary:
								wt[int((w_v as Dictionary).get("id", 0))] = str((w_v as Dictionary).get("text", ""))
				var parts: Array = []
				for id_v in defs:
					var w := str(wt.get(int(id_v), ""))
					if w != "":
						parts.append(w)
				return _prep(" ".join(parts))
	return "I AM A POKéMON FRIEND."


# ---- 页面切换 ----
func _open_peer(i: int) -> void:
	peer_idx = clampi(i, 0, maxi(0, peers.size() - 1))
	var peer := _peer()
	if peer.is_empty():
		return
	var again := bool(peer.get("met", false))
	peer["intro_again"] = again
	peer["intro_text"] = _hi_text(peer, again)
	peer["met"] = true
	peer["greeted"] = false
	if not again:
		var st := _stats()
		if not st.is_empty():
			var met: Array = st["met"] as Array
			if not met.has(str(peer.get("name", ""))):
				met.append(str(peer.get("name", "")))
	action_cursor = 0
	page = "peer"


func _show_dialog(pages: Array, next_page: String) -> void:
	dialog_pages.clear()
	for p in pages:
		if p is Dictionary and str((p as Dictionary).get("text", "")) != "":
			dialog_pages.append(p)
	dialog_i = 0
	dialog_next_page = next_page
	page = "dialog"
	if dialog_pages.is_empty():
		page = next_page


func _do_action(idx: int) -> void:
	var peer := _peer()
	if peer.is_empty():
		return
	var g := str(peer.get("gender", "MALE"))
	var st := _stats()
	action_cursor = idx
	match idx:
		0:  # GREETINGS：展示训练家卡（原版 sText_WaitOrShowCardTexts[gender][3] + sTrainerCardReactionTexts）
			if not st.is_empty():
				st["greetings"] = int(st.get("greetings", 0)) + 1
			peer["greeted"] = true
			_show_dialog([
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _wait_or_show(peer, 3)},
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _gender_line("sTrainerCardReactionTexts", peer, 0)},
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _gender_line("sTrainerCardReactionTexts", peer, 1)},
			], "card")
		1:  # BATTLE
			var party: Array = []
			if ow != null and ow.has_method("get_player_party"):
				var pv = ow.call("get_player_party")
				if pv is Array:
					party = pv as Array
			if party.is_empty():
				_show_dialog([
					{"speaker": "SYSTEM", "gender": "", "text": _tx("TrainerAppearsBusy", "The TRAINER appears to be busy...")},
				], "peer")
				return
			var best_lv := 1
			for mon_v in party:
				if mon_v is Dictionary:
					best_lv = maxi(best_lv, int((mon_v as Dictionary).get("level", 1)))
			var peer_lv := int(peer.get("level", 15))
			var won := best_lv >= peer_lv or _rng.randi() % 2 == 0
			if not st.is_empty():
				st["battles"] = int(st.get("battles", 0)) + 1
				if won:
					st["wins"] = int(st.get("wins", 0)) + 1
			if ow != null:
				var gs = ow.get("_gs")
				if gs is Dictionary and (gs as Dictionary).get("records") is Dictionary:
					var recs: Dictionary = (gs as Dictionary)["records"] as Dictionary
					recs["link_battles"] = int(recs.get("link_battles", 0)) + 1
					if won:
						recs["link_wins"] = int(recs.get("link_wins", 0)) + 1
					else:
						recs["link_losses"] = int(recs.get("link_losses", 0)) + 1
			var reaction := _gender_line("sBattleReactionTexts", peer, _rng.randi_range(0, 3))
			var result_text := "YOU WON THE BATTLE!" if won else "YOU LOST THE BATTLE..."
			_show_dialog([
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _wait_or_show(peer, 0)},
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _start_activity(peer, true, 0)},
				{"speaker": str(peer.get("name", "")), "gender": g, "text": reaction},
				{"speaker": "RESULT", "gender": "", "text": result_text},
			], "peer")
		2:  # CHAT：进入 Easy Chat 短语聊天
			chat_log.clear()
			var ptext := _easy_chat_profile_text()
			chat_log.append({"speaker": "PLAYER", "name": _player_name(), "gender": _player_gender(), "text": ptext})
			_show_dialog([
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _wait_or_show(peer, 1)},
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _start_activity(peer, true, 1)},
			], "chat")
		3:  # EXIT
			_show_dialog([
				{"speaker": str(peer.get("name", "")), "gender": g, "text": _exit_line(peer)},
			], "lobby")


func _chat_send() -> void:
	var peer := _peer()
	if peer.is_empty():
		return
	var g := str(peer.get("gender", "MALE"))
	chat_log.append({"speaker": "PLAYER", "name": _player_name(), "gender": _player_gender(),
		"text": _easy_chat_profile_text()})
	var a := _arr("sChatReactionTexts")
	var gi := _gidx(g)
	var row: Array = (a[gi] as Array) if (gi < a.size() and a[gi] is Array) else []
	var picks: Array = []
	for i in range(row.size()):
		var s := str(row[i]).strip_edges()
		if s != "":
			picks.append(s)
	var reply := str(picks[_rng.randi() % picks.size()]) if not picks.is_empty() else "..."
	chat_log.append({"speaker": "PEER", "name": str(peer.get("name", "")), "gender": g, "text": reply})
	while chat_log.size() > 6:
		chat_log.pop_front()
	var st := _stats()
	if not st.is_empty():
		st["chats"] = int(st.get("chats", 0)) + 1


func _chat_end() -> void:
	_show_dialog([
		{"speaker": "SYSTEM", "gender": "", "text": _tx("ChatEnded", "The chat was ended.")},
	], "peer")


func handle_key(keycode: int) -> void:
	if not opened:
		return
	match page:
		"lobby":
			if _is_up(keycode):
				cursor = posmod(cursor - 1, maxi(1, peers.size()))
			elif _is_down(keycode):
				cursor = posmod(cursor + 1, maxi(1, peers.size()))
			elif _is_a(keycode):
				if not peers.is_empty():
					_open_peer(cursor)
			elif _is_b(keycode):
				close()
		"peer":
			if _is_up(keycode):
				action_cursor = posmod(action_cursor - 1, 4)
			elif _is_down(keycode):
				action_cursor = posmod(action_cursor + 1, 4)
			elif _is_a(keycode):
				_do_action(action_cursor)
			elif _is_b(keycode):
				page = "lobby"
		"dialog":
			if _is_a(keycode) or _is_b(keycode):
				dialog_i += 1
				if dialog_i >= dialog_pages.size():
					var nxt := dialog_next_page
					page = nxt
					if nxt == "lobby":
						dialog_pages.clear()
		"card":
			if _is_a(keycode) or _is_b(keycode):
				page = "peer"
		"chat":
			if _is_a(keycode):
				_chat_send()
			elif _is_b(keycode):
				_chat_end()


func get_state() -> Dictionary:
	var peer := _peer()
	var cur_dialog: Dictionary = {}
	if page == "dialog" and dialog_i >= 0 and dialog_i < dialog_pages.size():
		cur_dialog = dialog_pages[dialog_i] as Dictionary
	var pl := _player()
	var peer_view: Array = []
	for p_v in peers:
		var p := p_v as Dictionary
		peer_view.append({"name": p.get("name", ""), "gender": p.get("gender", ""), "gfx": p.get("gfx", ""),
			"met": p.get("met", false), "class": p.get("class", ""), "trainer_id": p.get("trainer_id", 0),
			"level": p.get("level", 0)})
	return {
		"open": opened, "page": page, "cursor": cursor, "action_cursor": action_cursor, "peer_idx": peer_idx,
		"player": pl, "player_gfx": pl["gfx"], "player_gender": pl["gender"],
		"peers": peer_view, "peer": peer.duplicate(true) if not peer.is_empty() else {},
		"intro_text": str(peer.get("intro_text", "")) if not peer.is_empty() else "",
		"intro_again": bool(peer.get("intro_again", false)) if not peer.is_empty() else false,
		"dialog": cur_dialog, "dialog_i": dialog_i, "dialog_count": dialog_pages.size(),
		"dialog_next": dialog_next_page, "chat_log": chat_log.duplicate(true),
		"stats": _stats().duplicate(true),
	}


func set_state(st: Dictionary) -> void:
	if st.has("page"):
		page = str(st["page"])
	if st.has("cursor"):
		cursor = clampi(int(st["cursor"]), 0, maxi(0, peers.size() - 1))
	if st.has("action_cursor"):
		action_cursor = clampi(int(st["action_cursor"]), 0, 3)
	if st.has("peer_idx"):
		peer_idx = clampi(int(st["peer_idx"]), 0, maxi(0, peers.size() - 1))
	if st.has("dialog_next"):
		dialog_next_page = str(st["dialog_next"])
	if st.has("dialog_pages") and st["dialog_pages"] is Array:
		dialog_pages = (st["dialog_pages"] as Array).duplicate(true)
		dialog_i = 0


# ---- 绘制 ----
func draw() -> void:
	if not opened or ow == null:
		return
	_fill(Rect2(0, 0, W, H), C_BG)
	_fill(Rect2(0, 0, W, 16), C_BG2)
	_draw_text(Vector2(6, 0), "UNION ROOM", false, C_WHITE, Color(0, 0, 0.1, 1))
	var pl := _player()
	_draw_right(214, 0, _clip(str(pl["name"]), 92.0), true, C_WHITE, Color(0, 0, 0.1, 1))
	_gender_badge(Vector2(220, 2), str(pl["gender"]))
	match page:
		"lobby":
			_draw_lobby()
		"peer":
			_draw_peer()
		"dialog":
			_draw_dialog()
		"card":
			_draw_card()
		"chat":
			_draw_chat()
	var hint := "A:SELECT  B:LEAVE"
	if page == "peer":
		hint = "A:OK  B:BACK"
	elif page == "dialog":
		hint = "A:NEXT"
	elif page == "card":
		hint = "A/B:BACK"
	elif page == "chat":
		hint = "A:SEND PHRASE  B:END CHAT"
	_fill(Rect2(0, 142, W, 18), C_BG2)
	_draw_text(Vector2(4, 143), hint, true, C_WHITE, Color(0, 0, 0.1, 1))


func _draw_lobby() -> void:
	_draw_text(Vector2(6, 18), "PEOPLE IN THE UNION ROOM: %d  (OFFLINE)" % peers.size(), true, C_WHITE, Color(0, 0, 0.15, 1))
	if peers.is_empty():
		_draw_center(80, "NOBODY IS HERE.", true, C_WHITE, Color(0, 0, 0.15, 1))
		return
	for i in range(peers.size()):
		var p: Dictionary = peers[i] as Dictionary
		var ry := 32.0 + i * 35.0
		var rr := Rect2(4, ry, 232, 32)
		if i == cursor:
			_panel(rr, C_SEL_ROW, C_PANEL_EDGE)
			_tri_right(Vector2(8, ry + 12))
		else:
			_panel(rr, C_PANEL, C_PANEL_EDGE)
		_draw_trainer_pic(str(p.get("gender", "")), Vector2(16, ry + 4), 24.0)
		_gender_badge(Vector2(42, ry + 8), str(p.get("gender", "")))
		_draw_text(Vector2(58, ry + 1), _clip(str(p.get("name", "")), 96.0), false, C_TXT, C_SHD)
		_draw_text(Vector2(58, ry + 17), _clip(str(p.get("class", "")), 96.0, true), true, Color(0.25, 0.3, 0.45, 1), C_SHD)
		if bool(p.get("met", false)):
			_draw_text(Vector2(180, ry + 2), "MET", true, Color(0.12, 0.48, 0.24, 1), C_SHD)
		else:
			_draw_text(Vector2(180, ry + 2), "NEW", true, Color(0.75, 0.30, 0.10, 1), C_SHD)
		_draw_right(232, ry + 18, "ID %04d" % (int(p.get("trainer_id", 0)) % 10000), true, Color(0.25, 0.3, 0.45, 1), C_SHD)


func _draw_peer() -> void:
	var peer := _peer()
	if peer.is_empty():
		return
	# 左侧：对方资料卡
	_panel(Rect2(4, 20, 106, 120))
	_draw_trainer_pic(str(peer.get("gender", "")), Vector2(24, 26), 48.0)
	_gender_badge(Vector2(74, 32), str(peer.get("gender", "")))
	_draw_center(74, _clip(str(peer.get("name", "")), 96.0), false, C_TXT, C_SHD, 57)
	_draw_center(90, _clip(str(peer.get("class", "")), 96.0, true), true, Color(0.25, 0.3, 0.45, 1), C_SHD, 57)
	_draw_center(106, "ID %04d" % (int(peer.get("trainer_id", 0)) % 10000), true, Color(0.25, 0.3, 0.45, 1), C_SHD, 57)
	if bool(peer.get("met", false)):
		_draw_center(122, "MET BEFORE" if bool(peer.get("intro_again", false)) else "NICE TO MEET YOU", true, Color(0.7, 0.25, 0.1, 1), C_SHD, 57)
	# 右上：按对方性别选择的问候语
	_panel(Rect2(114, 20, 122, 56))
	var intro := str(peer.get("intro_text", ""))
	var lines := _wrap(intro, 112.0, true)
	var ni := 0
	for ln in lines:
		if ni >= 3:
			break
		_draw_text(Vector2(118, 23 + ni * 16), str(ln), true, C_TXT, C_SHD)
		ni += 1
	# 右下：操作菜单（原版 sInviteToActivityMenuItems：GREETINGS / BATTLE / CHAT / EXIT）
	for i in range(4):
		var ry := 78.0 + i * 16.0
		var rr := Rect2(114, ry, 122, 15)
		if i == action_cursor:
			_panel(rr, C_SEL_ROW)
			_tri_right(Vector2(118, ry + 3))
		else:
			_panel(rr, C_PANEL)
		var label := str(ACTION_LABELS[i])
		if i == 0:
			label = _tx("Greetings", "GREETINGS")
		elif i == 1:
			label = _tx("Battle", "BATTLE")
		elif i == 2:
			label = _tx("Chat2", "CHAT")
		elif i == 3:
			label = _tx("Exit", "EXIT")
		_draw_text(Vector2(126, ry), _clip(label, 104.0), true, C_TXT, C_SHD)


func _draw_dialog() -> void:
	# 对话框：左上说话者头像（按性别选立绘），右侧/下方按页显示台词
	var dp: Dictionary = {}
	if dialog_i >= 0 and dialog_i < dialog_pages.size():
		dp = dialog_pages[dialog_i] as Dictionary
	var sp := str(dp.get("speaker", ""))
	var sg := str(dp.get("gender", ""))
	_panel(Rect2(8, 26, 224, 108))
	if sg != "":
		_draw_trainer_pic(sg, Vector2(16, 32), 40.0)
		_gender_badge(Vector2(44, 62), sg)
		_draw_text(Vector2(64, 34), _clip(sp, 156.0), false, C_TXT, C_SHD)
	else:
		_draw_text(Vector2(16, 34), _clip(sp, 200.0), false, C_TXT, C_SHD)
	var lines := _wrap(str(dp.get("text", "")), 204.0, false)
	var y := 80.0
	if sg == "":
		y = 44.0
	var n := 0
	for ln_v in lines:
		if n >= (3 if sg != "" else 4):
			break
		_draw_text(Vector2(18, y + n * 16.0), str(ln_v), false, C_TXT, C_SHD)
		n += 1
	_draw_right(226, 119, "%d/%d" % [dialog_i + 1, maxi(1, dialog_pages.size())], true, Color(0.3, 0.35, 0.5, 1), C_SHD)


func _draw_card() -> void:
	var peer := _peer()
	if peer.is_empty():
		return
	var pl := _player()
	var g := str(peer.get("gender", ""))
	_panel(Rect2(8, 20, 224, 122), Color(0.12, 0.45, 0.78, 1), C_PANEL_EDGE)
	_draw_center(24, "TRAINER CARD", false, C_WHITE, Color(0, 0.1, 0.25, 1))
	_panel(Rect2(16, 42, 208, 66), C_PANEL, C_PANEL_EDGE)
	_draw_trainer_pic(g, Vector2(22, 48), 48.0)
	_gender_badge(Vector2(64, 52), g)
	_draw_text(Vector2(80, 46), "NAME: %s" % _clip(str(peer.get("name", "")), 120.0), true, C_TXT, C_SHD)
	_draw_text(Vector2(80, 62), "IDNo.%05d" % (int(peer.get("trainer_id", 0)) % 100000), true, C_TXT, C_SHD)
	_draw_text(Vector2(80, 78), _clip(str(peer.get("class", "")), 120.0), true, C_TXT, C_SHD)
	_draw_text(Vector2(80, 94), "GENDER: %s" % ("FEMALE" if g == "FEMALE" else "MALE"), true, C_TXT, C_SHD)
	var line := _wait_or_show(peer, 3)
	var lines := _wrap(line, 200.0, true)
	var n := 0
	for ln in lines:
		if n >= 2:
			break
		_draw_text(Vector2(16, 112 + n * 15), str(ln), true, C_WHITE, Color(0, 0.1, 0.25, 1))
		n += 1


func _draw_chat() -> void:
	var peer := _peer()
	if peer.is_empty():
		return
	var g := str(peer.get("gender", ""))
	# 顶部对方信息
	_panel(Rect2(4, 18, 232, 22), C_PANEL)
	_draw_trainer_pic(g, Vector2(8, 18), 20.0)
	_gender_badge(Vector2(32, 20), g)
	_draw_text(Vector2(46, 21), _clip("%s  (%s)" % [str(peer.get("name", "")), "FEMALE" if g == "FEMALE" else "MALE"], 180.0), true, C_TXT, C_SHD)
	# 聊天记录：从最近的消息向前排，最多占满面板（每行 16px）
	_panel(Rect2(4, 42, 232, 100), Color(0.98, 0.98, 1.0, 1))
	var all_lines: Array = []
	var start_i := maxi(0, chat_log.size() - 4)
	for i in range(start_i, chat_log.size()):
		var msg: Dictionary = chat_log[i] as Dictionary
		var is_player := str(msg.get("speaker", "")) == "PLAYER"
		var col := C_PLAYER_LINE if is_player else C_PEER_LINE
		var who := "%s:" % str(msg.get("name", ""))
		var lines := _wrap("%s %s" % [who, _prep(str(msg.get("text", "")))], 222.0, true)
		for ln in lines:
			all_lines.append({"t": str(ln), "c": col})
	var show_n := mini(all_lines.size(), 5)
	var start_ln := all_lines.size() - show_n
	var y := 46.0
	for li in range(start_ln, all_lines.size()):
		var row: Dictionary = all_lines[li] as Dictionary
		_draw_text(Vector2(8, y), str(row["t"]), true, row["c"] as Color, Color(0.8, 0.82, 0.9, 1))
		y += 16.0

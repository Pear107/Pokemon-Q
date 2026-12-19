extends "res://scripts/gba_screen.gd"
## 华丽大赛（POKéMON CONTEST）交互界面：原版 src/contest.c 的五类（COOL/BEAUTY/CUTE/
## SMART/TOUGH）× 四级（NORMAL/SUPER/HYPER/MASTER）大会流程——
##   选择类别 → 选择等级 → 选择宝可梦（NORMAL 外需该类别前一级缎带）→ 确认出场
##   → 5 回合表演（每回合从招式表选招，按原版规则计 appeal/jam/条件加成）
##   → 4 位参赛者（玩家 + 3 名对手）总分排名 → 结果页（缎带 / 艺术缎带 / 绘画记录）。
## 性别：
##   - 玩家参赛形象按原版 contest.c::CreateContestMonFromParty：男 → LINK_BRENDAN，
##     女 → LINK_MAY（条目里带 player_gender / gfx / 立绘 brendan|may）；
##   - 3 名对手各带性别、训练家类型与性别化名字（男性名表 / 女性名表），
##     立绘也按性别选 brendan|may / 男性·女性训练家类型名。
## 结算复用 GameSystemsScript.contest_run（npc_rounds 由界面预生成后交回，显示=
## 结算），缎带/记录/亲密度/绘画与 last_contest 全部写入存档状态。

const GameSystemsScript = preload("res://scripts/game_systems.gd")
const CONTEST_JSON := "res://data/contest.json"
const NAMES_JSON := "res://data/names.json"
const META_PATH := "res://assets/gba/intro/birch_speech/bs_meta.json"

const CATEGORIES := ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]
const RANKS := ["NORMAL", "SUPER", "HYPER", "MASTER"]
const CAT_DESC := {
	"COOL": "Show off cool moves!",
	"BEAUTY": "Show off beauty moves!",
	"CUTE": "Show off cute moves!",
	"SMART": "Show off smart moves!",
	"TOUGH": "Show off tough moves!",
}
const CAT_COL := {
	"COOL": Color(0.84, 0.24, 0.30, 1),
	"BEAUTY": Color(0.20, 0.60, 0.36, 1),
	"CUTE": Color(0.88, 0.50, 0.64, 1),
	"SMART": Color(0.24, 0.48, 0.80, 1),
	"TOUGH": Color(0.78, 0.56, 0.16, 1),
}
const NPC_CLASSES_M := ["YOUNGSTER", "BUG CATCHER", "EXPERT", "COOLTRAINER"]
const NPC_CLASSES_F := ["LASS", "BEAUTY", "HEX MANIAC", "COOLTRAINER"]

const C_BG := Color(0.08, 0.10, 0.32, 1)
const C_BG2 := Color(0.04, 0.05, 0.18, 1)
const C_PANEL := Color(0.97, 0.97, 0.92, 1)
const C_PANEL_EDGE := Color(0.06, 0.06, 0.20, 1)
const C_SEL := Color(1.0, 0.90, 0.45, 1)
const C_PINK := Color(0.98, 0.42, 0.52, 1)

var opened := false
var moves_data: Dictionary = {}
var categories_json: Array = []
var species_name: Dictionary = {}
var meta_male: Array = []
var meta_female: Array = []
var _data_loaded := false

var page := "category"
var category_idx := 0
var rank_idx := 0
var mon_cursor := 0
var confirm_cursor := 0
var move_cursor := 0
var msg_text := ""
var msg_next := ""
var frame := 0
var _rng := RandomNumberGenerator.new()

var slot := 0
var round_i := 0
var picks: Array = []
var npc_rounds: Array = []
var contestants: Array = []
var scores: Array = [0, 0, 0, 0]
var round_log: Array = []
var last_round: Array = []
var result: Dictionary = {}
var _mon_moves: Array = []


func setup(o) -> void:
	super.setup(o)
	_load_data()


func _load_data() -> void:
	if _data_loaded:
		return
	_data_loaded = true
	var f := FileAccess.open(CONTEST_JSON, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			var mv = (parsed as Dictionary).get("moves", {})
			moves_data = mv as Dictionary if mv is Dictionary else {}
			var cats = (parsed as Dictionary).get("categories", [])
			categories_json = cats as Array if cats is Array else []
	var nf := FileAccess.open(NAMES_JSON, FileAccess.READ)
	if nf != null:
		var np = JSON.parse_string(nf.get_as_text())
		nf.close()
		if np is Dictionary and (np as Dictionary).get("species") is Dictionary:
			for k in ((np as Dictionary)["species"] as Dictionary).keys():
				var rec = ((np as Dictionary)["species"] as Dictionary)[k]
				if rec is Dictionary:
					species_name[str(k)] = str((rec as Dictionary).get("name", k))
	var mf := FileAccess.open(META_PATH, FileAccess.READ)
	if mf != null:
		var mp = JSON.parse_string(mf.get_as_text())
		mf.close()
		if mp is Dictionary:
			var mm = (mp as Dictionary).get("male_names", [])
			var ff = (mp as Dictionary).get("female_names", [])
			meta_male = mm as Array if mm is Array else []
			meta_female = ff as Array if ff is Array else []
	if meta_male.is_empty():
		meta_male = ["TERRY", "JUDE", "REID", "MILTON"]
	if meta_female.is_empty():
		meta_female = ["KIMMY", "SARA", "LUCY", "BELLA"]


func open() -> bool:
	if opened:
		return false
	_load_data()
	page = "category"
	category_idx = 0
	rank_idx = 0
	mon_cursor = 0
	confirm_cursor = 0
	move_cursor = 0
	msg_text = ""
	msg_next = ""
	slot = 0
	round_i = 0
	picks.clear()
	npc_rounds.clear()
	contestants.clear()
	scores = [0, 0, 0, 0]
	round_log.clear()
	last_round.clear()
	result = {}
	_mon_moves.clear()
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


# ---- 数据helpers ----
func _cat() -> String:
	return str(CATEGORIES[clampi(category_idx, 0, 4)])


func _rank() -> String:
	return str(RANKS[clampi(rank_idx, 0, 3)])


func _party() -> Array:
	if ow == null:
		return []
	var pv = ow.call("get_player_party")
	return pv as Array if pv is Array else []


func _mon(i: int) -> Dictionary:
	var party := _party()
	if i < 0 or i >= party.size() or not (party[i] is Dictionary):
		return {}
	return party[i] as Dictionary


func _mon_name(mon: Dictionary) -> String:
	var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
	var nm := str(species_name.get(sp, sp.capitalize() if sp != "" else "POKeMON"))
	var nick := str(mon.get("nickname", ""))
	if nick != "" and nick.to_upper() != sp and nick.to_upper() != nm:
		nm = nick
	return nm.to_upper()


func _ribbon_ok(mon: Dictionary, cat: String, rank: int) -> bool:
	if rank <= 0:
		return true
	var need: String = GameSystemsScript.contest_ribbon_key(cat.to_lower(), rank - 1)
	var ribs = mon.get("ribbons", [])
	if ribs is Array:
		for r in (ribs as Array):
			if str(r).to_upper() == need:
				return true
	return false


func _moves_of(mon: Dictionary) -> Array:
	var out: Array = []
	var src = mon.get("moves", [])
	if src is Array:
		for mv in (src as Array):
			var key := ""
			if mv is Dictionary:
				key = str((mv as Dictionary).get("id", (mv as Dictionary).get("move", "")))
			else:
				key = str(mv)
			key = key.to_upper().replace("MOVE_", "")
			if key == "" or key == "NONE":
				continue
			var md: Dictionary = moves_data.get(key, {}) as Dictionary
			if out.size() < 4:
				out.append({"key": key, "category": str(md.get("category", "COOL")),
					"appeal": int(md.get("appeal", 3)), "jam": int(md.get("jam", 0))})
	if out.is_empty():
		var md2: Dictionary = moves_data.get("TACKLE", {}) as Dictionary
		out.append({"key": "TACKLE", "category": str(md2.get("category", "TOUGH")),
			"appeal": int(md2.get("appeal", 3)), "jam": int(md2.get("jam", 0))})
	return out


func _trainer_id() -> int:
	if ow != null:
		return int(ow.get("player_trainer_id"))
	return 12345


func _build_contestants(mon: Dictionary) -> Array:
	var out: Array = []
	var pg := _player_gender()
	out.append({
		"index": 0, "name": _player_name(), "gender": pg, "is_player": true,
		"gfx": "LINK_MAY" if pg == "FEMALE" else "LINK_BRENDAN",
		"pic": "may" if pg == "FEMALE" else "brendan",
		"class": "PKMN TRAINER", "trainer_id": _trainer_id(),
		"species": str(mon.get("species", "")).to_upper().replace("SPECIES_", ""),
		"species_name": _mon_name(mon),
	})
	var used := {_player_name(): true}
	var pgs := ["MALE", "FEMALE"]
	if _rng.randi() % 2 == 1:
		pgs = ["FEMALE", "MALE"]
	pgs.append("FEMALE" if _rng.randi() % 2 == 0 else "MALE")
	for i in range(3):
		var g := str(pgs[i])
		var pool: Array = meta_female if g == "FEMALE" else meta_male
		var nm := str(pool[_rng.randi() % maxi(1, pool.size())])
		var tries := 0
		while used.has(nm) and tries < 20:
			nm = str(pool[_rng.randi() % pool.size()])
			tries += 1
		used[nm] = true
		var classes: Array = NPC_CLASSES_F if g == "FEMALE" else NPC_CLASSES_M
		out.append({
			"index": i + 1, "name": nm, "gender": g, "is_player": false,
			"gfx": "LINK_MAY" if g == "FEMALE" else "LINK_BRENDAN",
			"pic": "may" if g == "FEMALE" else "brendan",
			"class": str(classes[_rng.randi() % classes.size()]),
			"trainer_id": (20000 + _rng.randi() % 7000) & 0xFFFF,
		})
	return out


func _cond_bonus(mon: Dictionary) -> int:
	return int(int(mon.get("contest_" + _cat().to_lower(), 0)) / 20)


# ---- 流程 ----
func _show_msg(text: String, next_page: String) -> void:
	msg_text = text
	msg_next = next_page
	page = "msg"


func _confirm() -> void:
	if confirm_cursor == 0:
		_start_rounds()
	else:
		page = "mon"


func _start_rounds() -> void:
	var mon := _mon(slot)
	if mon.is_empty():
		page = "mon"
		return
	_mon_moves = _moves_of(mon)
	picks.clear()
	round_log.clear()
	last_round.clear()
	scores = [0, 0, 0, 0]
	round_i = 0
	move_cursor = 0
	_rng.seed = (_trainer_id() * 31 + slot * 97 + rank_idx * 13 + category_idx * 7 + 12345) & 0x7FFFFFFF
	npc_rounds = GameSystemsScript.contest_prepare_npc_rounds(rank_idx, _rng, 3)
	contestants = _build_contestants(mon)
	page = "move"


func _pick_move() -> void:
	if move_cursor < 0 or move_cursor >= _mon_moves.size():
		return
	var mon := _mon(slot)
	var pick := str((_mon_moves[move_cursor] as Dictionary).get("key", "TACKLE"))
	picks.append(pick)
	var raw: Array = npc_rounds[round_i] as Array
	var rs: Array = GameSystemsScript.contest_round_scores(pick, raw, _cond_bonus(mon), _cat(), moves_data)
	for i in range(4):
		scores[i] = int(scores[i]) + int(rs[i])
	round_log.append({"move": pick, "scores": rs.duplicate()})
	last_round = rs.duplicate()
	page = "round_result"


func _advance_round() -> void:
	round_i += 1
	move_cursor = 0
	if round_i >= 5:
		_finish()
	else:
		page = "move"


func _finish() -> void:
	if ow == null:
		return
	result = ow.call("system_contest", slot, _cat().to_lower(), rank_idx, picks, npc_rounds, contestants) as Dictionary
	if result.has("scores") and result["scores"] is Array:
		scores = (result["scores"] as Array).duplicate()
	page = "results"


func handle_key(keycode: int) -> void:
	if not opened:
		return
	match page:
		"category":
			if _is_up(keycode) or _is_left(keycode):
				category_idx = posmod(category_idx - 1, 5)
			elif _is_down(keycode) or _is_right(keycode):
				category_idx = posmod(category_idx + 1, 5)
			elif _is_a(keycode):
				rank_idx = 0
				page = "rank"
			elif _is_b(keycode):
				close()
		"rank":
			if _is_up(keycode) or _is_left(keycode):
				rank_idx = posmod(rank_idx - 1, 4)
			elif _is_down(keycode) or _is_right(keycode):
				rank_idx = posmod(rank_idx + 1, 4)
			elif _is_a(keycode):
				mon_cursor = 0
				page = "mon"
			elif _is_b(keycode):
				page = "category"
		"mon":
			var plen := _party().size()
			if _is_up(keycode):
				if plen > 0:
					mon_cursor = posmod(mon_cursor - 1, plen)
			elif _is_down(keycode):
				if plen > 0:
					mon_cursor = posmod(mon_cursor + 1, plen)
			elif _is_a(keycode):
				if plen == 0:
					_show_msg("You have no POKeMON!", "mon")
				else:
					var mon := _mon(mon_cursor)
					if bool(mon.get("egg", false)):
						_show_msg("An EGG can't enter!", "mon")
					elif not _ribbon_ok(mon, _cat(), rank_idx):
						var prev_key: String = GameSystemsScript.contest_ribbon_key(_cat().to_lower(), rank_idx - 1)
						_show_msg("You need the %s RIBBON to enter!" % prev_key.replace("_RIBBON_", " ").replace("_", " "), "mon")
					else:
						slot = mon_cursor
						confirm_cursor = 0
						page = "confirm"
			elif _is_b(keycode):
				page = "rank"
		"confirm":
			if _is_left(keycode) or _is_right(keycode) or _is_up(keycode) or _is_down(keycode):
				confirm_cursor = 1 - confirm_cursor
			elif _is_a(keycode):
				_confirm()
			elif _is_b(keycode):
				page = "mon"
		"move":
			var n := maxi(1, _mon_moves.size())
			if _is_up(keycode):
				move_cursor = posmod(move_cursor - 1, n)
			elif _is_down(keycode):
				move_cursor = posmod(move_cursor + 1, n)
			elif _is_a(keycode):
				_pick_move()
		"round_result":
			if _is_a(keycode):
				_advance_round()
		"results":
			if _is_a(keycode) or _is_b(keycode):
				close()
		"msg":
			if _is_a(keycode) or _is_b(keycode):
				var nxt := msg_next
				msg_text = ""
				if nxt == "":
					close()
				else:
					page = nxt


# ---- 状态接口（测试 / 调试）----
func get_state() -> Dictionary:
	var mon := _mon(slot)
	var res_view: Dictionary = {}
	if not result.is_empty():
		res_view = {
			"won": bool(result.get("won", false)), "ribbon": str(result.get("ribbon", "")),
			"artist_ribbon": bool(result.get("artist_ribbon", false)),
			"winner_index": int(result.get("winner_index", -1)),
			"scores": (result.get("scores", []) as Array).duplicate(),
			"player_gender": str(result.get("player_gender", "")),
			"trainer_gfx": str(result.get("trainer_gfx", "")),
		}
	return {
		"open": opened, "page": page, "category": _cat(), "category_idx": category_idx,
		"rank": _rank(), "rank_idx": rank_idx, "mon_cursor": mon_cursor, "slot": slot,
		"round": round_i, "round_cursor": move_cursor, "msg": msg_text,
		"moves": _mon_moves.duplicate(true), "picks": picks.duplicate(), "scores": scores.duplicate(),
		"npc_rounds": npc_rounds.duplicate(true), "contestants": contestants.duplicate(true),
		"result": res_view, "last_round": last_round.duplicate(),
		"player_gender": _player_gender(), "player_name": _player_name(),
		"player_gfx": "LINK_MAY" if _player_gender() == "FEMALE" else "LINK_BRENDAN",
		"mon_name": _mon_name(mon) if not mon.is_empty() else "",
		"cond_bonus": _cond_bonus(mon) if not mon.is_empty() else 0,
	}


func set_state(st: Dictionary) -> void:
	if st.has("page"):
		page = str(st["page"])
	if st.has("category_idx"):
		category_idx = clampi(int(st["category_idx"]), 0, 4)
	if st.has("rank_idx"):
		rank_idx = clampi(int(st["rank_idx"]), 0, 3)
	if st.has("mon_cursor"):
		mon_cursor = maxi(0, int(st["mon_cursor"]))
	if st.has("confirm_cursor"):
		confirm_cursor = 1 if int(st["confirm_cursor"]) != 0 else 0


# ---- 绘制 ----
func _header(title: String) -> void:
	_fill(Rect2(0, 0, W, 16), C_BG2)
	_draw_text(Vector2(6, 0), title, false, C_WHITE, Color(0, 0, 0.1, 1))
	_draw_right(234, 0, _clip("%s %s" % [_cat(), _rank()], 100.0), true, C_SEL if page not in ["category", "rank"] else C_WHITE, Color(0, 0, 0.1, 1))


func _footer(text: String) -> void:
	_fill(Rect2(0, 142, W, 18), C_BG2)
	_draw_text(Vector2(4, 143), text, true, C_WHITE, Color(0, 0, 0.1, 1))


func draw() -> void:
	if not opened or ow == null:
		return
	_fill(Rect2(0, 0, W, H), C_BG)
	_header("POKeMON CONTEST")
	match page:
		"category":
			_draw_category()
			_footer("A:OK  B:EXIT")
		"rank":
			_draw_rank()
			_footer("A:OK  B:BACK")
		"mon":
			_draw_mon()
			_footer("A:OK  B:BACK")
		"confirm":
			_draw_confirm()
			_footer("A:OK  B:BACK")
		"move":
			_draw_move()
			_footer("A:USE MOVE  SAME-CAT:+1 APPEAL")
		"round_result":
			_draw_round_result()
			_footer("A:CONTINUE")
		"results":
			_draw_results()
			_footer("A:EXIT")
		"msg":
			_draw_msg()
			_footer("A:OK")


func _draw_category() -> void:
	_panel(Rect2(4, 20, 232, 20), C_PANEL)
	_draw_center(22, "CHOOSE A CONTEST CATEGORY", true, C_TXT, C_SHD)
	for i in range(5):
		var ry := 42.0 + i * 17.0
		var rr := Rect2(18, ry, 204, 16)
		var nm := str(CATEGORIES[i])
		if i == category_idx:
			_panel(rr, C_SEL)
			_tri_right(Vector2(22, ry + 3))
		else:
			_panel(rr)
		_fill(Rect2(34, ry + 2, 8, 11), CAT_COL[nm] as Color)
		_draw_text(Vector2(48, ry), nm, false, C_TXT, C_SHD)
	_draw_center(130, _clip(str(CAT_DESC.get(_cat(), "")), 220.0), true, C_WHITE, Color(0, 0, 0.15, 1))


func _draw_rank() -> void:
	_panel(Rect2(4, 20, 232, 20), C_PANEL)
	_draw_center(22, "%s CONTEST - CHOOSE RANK" % _cat(), true, C_TXT, C_SHD)
	for i in range(4):
		var ry := 44.0 + i * 17.0
		var rr := Rect2(30, ry, 180, 16)
		if i == rank_idx:
			_panel(rr, C_SEL)
			_tri_right(Vector2(34, ry + 3))
		else:
			_panel(rr)
		_draw_text(Vector2(48, ry), str(RANKS[i]), false, C_TXT, C_SHD)
		if i == 0:
			_draw_right(204, ry, "NO RIBBON NEEDED", true, Color(0.3, 0.35, 0.5, 1), C_SHD)
		else:
			_draw_right(204, ry, "NEEDS %s" % GameSystemsScript.contest_ribbon_key(_cat().to_lower(), i - 1), true, Color(0.3, 0.35, 0.5, 1), C_SHD)
	_draw_center(114, "HIGHER RANKS NEED THE PREVIOUS RIBBON.", true, C_WHITE, Color(0, 0, 0.15, 1))
	_draw_center(128, "MASTER RANK WINNERS MAY GET A PAINTING!", true, C_SEL, Color(0, 0, 0.15, 1))


func _draw_mon() -> void:
	_panel(Rect2(4, 18, 232, 18), C_PANEL)
	_draw_center(19, "CHOOSE A POKeMON  (%s %s)" % [_cat(), _rank()], true, C_TXT, C_SHD)
	var party := _party()
	if party.is_empty():
		_draw_center(80, "YOU HAVE NO POKeMON.", true, C_WHITE, Color(0, 0, 0.15, 1))
		return
	var count := mini(party.size(), 6)
	for i in range(count):
		var mon := _mon(i)
		var ry := 40.0 + i * 17.0
		var rr := Rect2(4, ry, 232, 16)
		if i == mon_cursor:
			_panel(rr, C_SEL)
			_tri_right(Vector2(8, ry + 3))
		else:
			_panel(rr)
		_draw_mon_icon(str(mon.get("species", "")), Vector2(18, ry - 1), 16.0)
		_draw_text(Vector2(38, ry), _clip(_mon_name(mon), 84.0), true, C_TXT, C_SHD)
		_draw_text(Vector2(122, ry), "Lv%d" % int(mon.get("level", 1)), true, C_TXT, C_SHD)
		if bool(mon.get("egg", false)):
			_draw_text(Vector2(156, ry), "EGG", true, Color(0.5, 0.4, 0.2, 1), C_SHD)
		else:
			var cond := int(mon.get("contest_" + _cat().to_lower(), 0))
			_draw_text(Vector2(156, ry), "C%03d" % cond, true, C_TXT, C_SHD)
			if _ribbon_ok(mon, _cat(), rank_idx):
				_draw_right(232, ry, "OK", true, Color(0.1, 0.5, 0.2, 1), C_SHD)
			else:
				_draw_right(232, ry, "NEED RIBBON", true, Color(0.7, 0.2, 0.1, 1), C_SHD)


func _draw_confirm() -> void:
	var mon := _mon(slot)
	_panel(Rect2(12, 22, 216, 78), C_PANEL)
	if not mon.is_empty():
		_draw_mon_icon(str(mon.get("species", "")), Vector2(22, 30), 32.0)
		_draw_text(Vector2(62, 30), _clip(_mon_name(mon), 150.0), false, C_TXT, C_SHD)
		_draw_text(Vector2(62, 46), "Lv%d  %s CONTEST" % [int(mon.get("level", 1)), _cat()], true, C_TXT, C_SHD)
		_draw_text(Vector2(62, 62), "RANK: %s" % _rank(), true, C_TXT, C_SHD)
		_draw_text(Vector2(62, 78), "CONDITION BONUS: +%d" % _cond_bonus(mon), true, Color(0.15, 0.35, 0.65, 1), C_SHD)
	_draw_center(108, "ENTER THE CONTEST?", false, C_WHITE, Color(0, 0, 0.15, 1))
	for i in range(2):
		var rr := Rect2(56 + i * 70, 120, 56, 17)
		if i == confirm_cursor:
			_panel(rr, C_SEL)
			_tri_right(Vector2(60 + i * 70, 124))
		else:
			_panel(rr)
		_draw_text(Vector2(74 + i * 70, 120), "YES" if i == 0 else "NO", false, C_TXT, C_SHD)


func _draw_scoreboard(y: float) -> void:
	# 4 位参赛者紧凑总分条（性别标记 + 名字 + 分数）
	for i in range(4):
		var c: Dictionary = contestants[i] as Dictionary if i < contestants.size() else {}
		var x := 4.0 + (i % 2) * 118.0
		var yy := y + int(i / 2) * 16.0
		_gender_badge(Vector2(x, yy + 2), str(c.get("gender", "MALE")))
		_draw_text(Vector2(x + 12, yy), _clip(str(c.get("name", "?")), 66.0, true), true,
			C_PINK if i == 0 else C_TXT, Color(0.82, 0.82, 0.9, 1))
		_draw_right(x + 108, yy, str(int(scores[i]) if i < scores.size() else 0), true,
			C_PINK if i == 0 else C_TXT, Color(0.82, 0.82, 0.9, 1))


func _draw_move() -> void:
	_panel(Rect2(4, 18, 232, 54), C_PANEL)
	_draw_text(Vector2(8, 20), "ROUND %d/5  %s  COND+%d" % [round_i + 1, _cat(), _cond_bonus(_mon(slot))], true, C_TXT, C_SHD)
	_draw_scoreboard(36)
	for i in range(_mon_moves.size()):
		var mv: Dictionary = _mon_moves[i] as Dictionary
		var ry := 74.0 + i * 17.0
		var rr := Rect2(4, ry, 232, 16)
		if i == move_cursor:
			_panel(rr, C_SEL)
			_tri_right(Vector2(8, ry + 3))
		else:
			_panel(rr)
		var cat := str(mv.get("category", "COOL"))
		_fill(Rect2(20, ry + 2, 7, 12), CAT_COL.get(cat, Color(0.5, 0.5, 0.5, 1)) as Color)
		_draw_text(Vector2(32, ry), _clip(str(mv.get("key", "")), 92.0), true, C_TXT, C_SHD)
		_draw_text(Vector2(132, ry), "A%d J%d" % [int(mv.get("appeal", 0)), int(mv.get("jam", 0))], true, C_TXT, C_SHD)
		_draw_right(232, ry, cat, true, Color(0.2, 0.25, 0.45, 1), C_SHD)


func _draw_round_result() -> void:
	_panel(Rect2(4, 18, 232, 124), C_PANEL)
	var pick := str(picks[picks.size() - 1]) if not picks.is_empty() else "?"
	_draw_text(Vector2(10, 22), "ROUND %d/5 RESULT" % (round_i + 1), false, C_TXT, C_SHD)
	_draw_text(Vector2(10, 40), "YOU USED %s!" % _clip(pick, 150.0), true, Color(0.15, 0.35, 0.65, 1), C_SHD)
	var my_score := int(last_round[0]) if last_round.size() > 0 else 0
	_draw_text(Vector2(10, 58), "APPEAL SCORE: +%d" % my_score, false, C_PINK, C_SHD)
	for i in range(4):
		var c: Dictionary = contestants[i] as Dictionary if i < contestants.size() else {}
		var ry := 78.0 + i * 16.0
		_draw_gender_badge_row(Vector2(10, ry), str(c.get("gender", "MALE")), str(c.get("name", "?")), int(last_round[i]) if i < last_round.size() else 0, int(scores[i]) if i < scores.size() else 0, i == 0)


func _draw_gender_badge_row(pos: Vector2, gender: String, name_s: String, round_sc: int, total_sc: int, is_player: bool) -> void:
	_gender_badge(Vector2(pos.x, pos.y + 1), gender)
	var col := C_PINK if is_player else C_TXT
	_draw_text(Vector2(pos.x + 14, pos.y), _clip(name_s, 84.0), true, col, C_SHD)
	_draw_text(Vector2(pos.x + 112, pos.y), "+%d" % round_sc, true, col, C_SHD)
	_draw_right(pos.x + 222, pos.y, "TOTAL %d" % total_sc, true, col, C_SHD)


func _draw_results() -> void:
	_panel(Rect2(4, 16, 232, 126), C_PANEL)
	var winner_i := int(result.get("winner_index", 0))
	var won := bool(result.get("won", false))
	_draw_center(18, "%s CONTEST %s RANK" % [_cat(), _rank()], true, C_TXT, C_SHD)
	# 按总分排行
	var order: Array = [0, 1, 2, 3]
	for i in range(4):
		for j in range(i + 1, 4):
			if int(scores[j]) > int(scores[i]):
				var tmp = order[i]
				order[i] = order[j]
				order[j] = tmp
	for place in range(4):
		var idx := int(order[place])
		var c: Dictionary = contestants[idx] as Dictionary if idx < contestants.size() else {}
		var ry := 34.0 + place * 17.0
		if idx == 0:
			_fill(Rect2(8, ry - 1, 224, 16), Color(1.0, 0.93, 0.72, 1))
		_draw_text(Vector2(12, ry), "#%d" % (place + 1), true, C_TXT, C_SHD)
		_draw_trainer_pic(str(c.get("gender", "MALE")), Vector2(34, ry - 2), 16.0)
		_gender_badge(Vector2(52, ry + 2), str(c.get("gender", "MALE")))
		_draw_text(Vector2(66, ry), _clip(str(c.get("name", "?")), 100.0), true, C_TXT, C_SHD)
		_draw_right(228, ry, str(int(scores[idx])), true, C_TXT, C_SHD)
	var info_y := 104.0
	if won:
		var rib := str(result.get("ribbon", ""))
		_draw_center(info_y, "YOU WON! GOT THE %s!" % rib.replace("_", " "), true, Color(0.75, 0.15, 0.2, 1), C_SHD)
		if bool(result.get("artist_ribbon", false)):
			_draw_center(info_y + 16, "ALSO GOT THE ARTIST RIBBON!", true, Color(0.2, 0.4, 0.7, 1), C_SHD)
		elif rank_idx == 3:
			_draw_center(info_y + 16, "YOUR POKeMON WILL BE PAINTED!", true, Color(0.2, 0.4, 0.7, 1), C_SHD)
	else:
		var wc: Dictionary = contestants[winner_i] as Dictionary if winner_i < contestants.size() else {}
		_draw_center(info_y, "WINNER: %s" % _clip(str(wc.get("name", "?")), 20.0), true, Color(0.75, 0.15, 0.2, 1), C_SHD)
		_draw_center(info_y + 16, "BETTER LUCK NEXT TIME!", true, C_TXT, C_SHD)


func _draw_msg() -> void:
	_panel(Rect2(16, 48, 208, 64), C_PANEL)
	var lines := _wrap(msg_text, 192.0, false)
	var y := 58.0
	var n := 0
	for ln in lines:
		if n >= 3:
			break
		_draw_text(Vector2(24, y + n * 16.0), str(ln), false, C_TXT, C_SHD)
		n += 1

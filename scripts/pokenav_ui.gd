extends RefCounted
## POKéNAV（领航员）界面：主菜单 / 区域地图 / 状态(Condition) / 缎带 / Match Call。
## 素材来自 tools/export_pokenav.py（res://assets/gba/overworld/pokenav/）与 data/pokenav.json。

const DIR := "res://assets/gba/overworld/pokenav/"
const MON_DIR := "res://assets/gba/battle/mons/"
const FRONT_DIR := "res://assets/gba/battle/trainers/front/"
const MC_LIST_BG := Color(246.0 / 255.0, 197.0 / 255.0, 123.0 / 255.0, 1.0)
const DATA_PATH := "res://data/pokenav.json"
const RIBBONS_PATH := "res://data/ribbons.json"
const POKEDEX_PATH := "res://data/pokedex.json"
const NAMES_PATH := "res://data/names.json"

const C_CREAM := Color(255.0 / 255.0, 246.0 / 255.0, 213.0 / 255.0, 1.0)
const C_WIN_EDGE := Color(0.42, 0.42, 0.38, 1.0)
const C_TXT := Color(0.24, 0.24, 0.28, 1.0)
const C_SHD := Color(0.72, 0.75, 0.78, 1.0)
const C_WHITE := Color(1, 1, 1, 1)
const C_DESC := Color(0.03, 0.40, 0.16, 1.0)
const C_DESC_SHD := Color(0.72, 0.86, 0.62, 1.0)
const C_HELP_BG := Color(32.0 / 255.0, 222.0 / 255.0, 148.0 / 255.0, 1.0)
const C_HELP_TOP := Color(106.0 / 255.0, 238.0 / 255.0, 180.0 / 255.0, 1.0)
const C_RED := Color(0.86, 0.16, 0.14, 1.0)
const C_LRED := Color(0.95, 0.55, 0.42, 1.0)
const C_BLUE := Color(0.18, 0.30, 0.85, 1.0)
const C_GRAY := Color(0.38, 0.40, 0.44, 1.0)
const C_LIGHT_GRAY := Color(0.80, 0.82, 0.84, 1.0)

var ow
var opened := false
var d: Dictionary = {}
var ribbons_data: Dictionary = {}
var rib_order: Array = []
var dex_sections: Dictionary = {}
var region_layout: Array = []
var species_names: Dictionary = {}
var trainer_classes: Dictionary = {}

var frame := 0
var page := "menu"
var page_t := 0
# ---- 菜单 ----
var menu_type := 0  # 0 主菜单 / 1 CONDITION / 2 CONDITION 搜索
var menu_cursor := 0
var menu_items: Array = []
var menu_y0 := 42
var menu_dy := 20
var opt_x: Array = []
var opt_tx: Array = []
var opt_anim_t: Array = []
var opt_anim_dur: Array = []
var opt_anim_from: Array = []
var desc_override := ""
var desc_flash := 0
var blue_light_t := 0
# ---- 标题横幅 ----
var hdr_left_key := ""
var hdr_left_sub := ""
var hdr_left_x := -96.0
var hdr_left_tx := -96.0
var hdr_left_y := 0.0
var hdr_left_sub_x := -96.0
var hdr_left_sub_tx := -96.0
var hdr_left_sub_y := 26.0
var hdr_right_key := ""
var hdr_right_x := 0.0
var hdr_right_tx := 0.0
var hdr_right_y := 0.0
var hdr_right_visible := false
var hdr_sub_visible := false
# ---- 区域地图 ----
var map_zoomed := false
var map_cx := 4
var map_cy := 11
var map_px := 36.0
var map_py := 92.0
var map_sx := 0
var map_sy := 0
var map_mov := 0
var map_mdx := 0
var map_mdy := 0
var map_zoom_t := 0.0  # 0 = 全图(1x) / 1 = 放大(2x)
var map_zoom_anim := 0
var map_zoom_from := 0.0
var map_zoom_to := 0.0
var map_sec_id := "MAPSEC_LITTLEROOT_TOWN"
var map_city_tex := ""
var map_city_label_t := 0
var map_fly_anim := 0
# ---- Condition ----
var cond_list: Array = []
var cond_idx := 0
var cond_search_stat := "cool"
var cond_from_results := false
var cond_radar: Array = [0, 0, 0, 0, 0]
var cond_radar_from: Array = [0, 0, 0, 0, 0]
var cond_radar_t := 10
var cond_sprite_x := -100.0
var cond_sprite_target := 38.0
var cond_marks_open := false
var cond_mark_cursor := 0
var cond_ball_t := 0
# ---- 搜索/结果 ----
var cond_results: Array = []
var cond_rank: Array = []
var cond_res_idx := 0
var cond_res_top := 0
# ---- 缎带 ----
var rib_list: Array = []
var rib_idx := 0
var rib_top := 0
var rib_list_sel := 0
var rib_sel := 0
var rib_big_idx := -1
var rib_big_t := 0
var rib_show_big := false
var rib_mon_x := -100.0
var rib_mon_target := 40.0
# ---- Match Call ----
var mc_list: Array = []
var mc_idx := 0
var mc_top := 0
var mc_mode := "list"  # list / options / check / call
var mc_opt := 0
var mc_opt_t := 0
var mc_pic_x := -100.0
var mc_pic_target := 44.0
var mc_call_kind := "dots"
var mc_call_t := 0
var mc_call_lines: Array = []
var mc_call_page := 0
var mc_ball_t := 0

# ---- 注入状态 ----
var _st: Dictionary = {}
var _flags: Dictionary = {}
var _has_flags := false
var _visited: Dictionary = {}
var _party: Array = []
var _party_default_done := false
var _pc: Array = []
var _battles: Dictionary = {}
var _battles_total := 0
var _rematch_ready: Dictionary = {}
var _nearby: Dictionary = {}
var _registered_extra: Array = []
var _map_pos := Vector2i(4, 11)
var _cur_mapsec := "MAPSEC_LITTLEROOT_TOWN"
var _mc_unlocked := true
var _ribbons_unlocked := true
var _player_gender := "MALE"
var _player_name := "BRENDAN"

# ---------------------------------------------------------------------------
# 初始化 / 开关
# ---------------------------------------------------------------------------

func setup(o) -> void:
	ow = o
	d = _read_json(DATA_PATH)
	if not (d is Dictionary):
		d = {}
	ribbons_data = _read_json(RIBBONS_PATH)
	if not (ribbons_data is Dictionary):
		ribbons_data = {}
	rib_order = d.get("ribbon_order", [])
	var pdx = _read_json(POKEDEX_PATH)
	if pdx is Dictionary:
		dex_sections = pdx.get("region_sections", {})
		region_layout = pdx.get("region_layout", [])
	var names = _read_json(NAMES_PATH)
	if names is Dictionary:
		var sp: Dictionary = names.get("species", {})
		for k_v in sp.keys():
			var rec = sp[k_v]
			if rec is Dictionary:
				species_names[str(k_v).to_upper()] = str((rec as Dictionary).get("name", k_v))
		trainer_classes = names.get("trainer_classes", {})

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed != null else {}

func open() -> bool:
	if opened:
		return false
	_sync_player_defaults()
	page = "menu"
	page_t = 0
	menu_type = 0
	menu_cursor = 0
	desc_override = ""
	desc_flash = 0
	opt_x.clear()
	opt_tx.clear()
	opt_anim_t.clear()
	opt_anim_dur.clear()
	opt_anim_from.clear()
	_setup_menu()
	_hdr_hide_left()
	_hdr_hide_right()
	hdr_left_key = "main_menu"
	hdr_left_sub = ""
	_hdr_show_left("main_menu", "", false)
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

func _sync_player_defaults() -> void:
	_player_gender = str(ow.player_gender).to_upper()
	if _player_gender == "":
		_player_gender = "MALE"
	_player_name = str(ow.player_name)
	if _player_name == "":
		_player_name = "BRENDAN"

func _is_a(k: int) -> bool:
	return k == KEY_Z or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE

func _is_b(k: int) -> bool:
	return k == KEY_X or k == KEY_BACKSPACE

# ---------------------------------------------------------------------------
# 文本工具
# ---------------------------------------------------------------------------

func _prep(text: String) -> String:
	var t := text
	t = t.replace("{PLAYER}", _player_name)
	t = t.replace("{KUN}", "")
	t = t.replace("{PKMN}", "PKMN")
	t = t.replace("{POKEBLOCK}", "POKéBLOCK")
	t = t.replace("{RIVAL}", "RIVAL")
	t = t.replace("{STR_VAR_1}", "")
	t = t.replace("{STR_VAR_2}", "")
	t = t.replace("{STR_VAR_3}", "")
	t = t.replace("{PAUSE 4}", "")
	t = t.replace("\\p", "\n")
	t = t.replace("\\l", "\n")
	t = t.replace("$", "")
	t = t.replace("—", "-")
	# 去掉其它 {XXX} 占位/控制符
	var out := ""
	var i := 0
	var n := t.length()
	while i < n:
		var ch := t.substr(i, 1)
		if ch == "{":
			var j := t.find("}", i)
			if j > i and j - i <= 24:
				var tok := t.substr(i + 1, j - i - 1)
				if tok == "A_BUTTON":
					out += "A "
					i = j + 1
					continue
				elif tok == "B_BUTTON":
					out += "B "
					i = j + 1
					continue
				elif tok == "START_BUTTON":
					out += "START"
					i = j + 1
					continue
				elif tok.begins_with("COLOR") or tok.begins_with("HIGHLIGHT") or tok.begins_with("SHADOW"):
					i = j + 1
					continue
				elif tok == "/COLOR":
					i = j + 1
					continue
		out += ch
		i += 1
	return out

func _tw(text: String, narrow: bool = false) -> float:
	return ow._pdx_text_width(text, narrow)

func _clip(text: String, max_w: float, narrow: bool = false) -> String:
	var t := _prep(text)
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
	var paras := _prep(text).split("\n")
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
						part = w.substr(0, 1)
						idx = 1
					res.append(part)
					w = w.substr(idx)
				line = w
		if line != "":
			res.append(line)
	return res

func _draw_text(pos: Vector2, text: String, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD) -> void:
	if text == "":
		return
	ow._pdx_draw_text(pos, _prep(text), narrow, shd, fg)

func _draw_center(y: float, text: String, cx: float, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD) -> void:
	var w := _tw(_prep(text), narrow)
	_draw_text(Vector2(round(cx - w / 2.0), y), text, narrow, fg, shd)

func _draw_lines(x: float, y: float, lines: Array, narrow: bool = false, fg: Color = C_TXT, shd: Color = C_SHD, lh: float = 16.0, max_n: int = 99) -> int:
	var n := 0
	for ln_v in lines:
		if n >= max_n:
			break
		_draw_text(Vector2(x, y + n * lh), str(ln_v), narrow, fg, shd)
		n += 1
	return n

# ---------------------------------------------------------------------------
# 素材快捷方法
# ---------------------------------------------------------------------------

func _tex(name: String) -> Texture2D:
	return ow._get_tex(DIR + name + ".png")

func _blit(name: String, pos: Vector2) -> void:
	var t := _tex(name)
	if t != null:
		ow.draw_texture(t, pos)

func _blit_rect(name: String, pos: Vector2, src: Rect2) -> void:
	var t := _tex(name)
	if t != null:
		ow.draw_texture_rect_region(t, Rect2(pos, src.size), src)

func _mon_tex(species: String) -> Texture2D:
	var sp := _species_key(species)
	if sp == "":
		return null
	return ow._get_tex(MON_DIR + sp + ".png")

func _species_key(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	if s.begins_with("SPECIES_"):
		s = s.substr(8)
	return s

func _species_name(raw: String) -> String:
	var k := _species_key(raw)
	if species_names.has(k):
		return str(species_names[k])
	return k.capitalize()

func _class_name(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	if trainer_classes.has(s):
		var rec = trainer_classes[s]
		if rec is Dictionary:
			return str((rec as Dictionary).get("name", s))
		return str(rec)
	return s.replace("_", " ")

# ---------------------------------------------------------------------------
# 状态注入
# ---------------------------------------------------------------------------

func _norm_mon(m: Dictionary, in_party: bool) -> Dictionary:
	var sp := _species_key(str(m.get("species", "")))
	var nick := str(m.get("nickname", ""))
	if nick == "" or _species_key(nick) == sp:
		nick = _species_name(sp)
	var ribbons: Array = []
	var rv = m.get("ribbons", [])
	if rv is Array:
		for r in rv:
			var rk := str(r).strip_edges().to_upper()
			if rk != "" and not ribbons.has(rk):
				ribbons.append(rk)
	elif rv is Dictionary:
		for k_v in (rv as Dictionary).keys():
			if bool(rv[k_v]):
				var rk := str(k_v).strip_edges().to_upper()
				if not ribbons.has(rk):
					ribbons.append(rk)
	var marks: Array = [0, 0, 0, 0]
	var mv = m.get("markings", [])
	if mv is Array:
		for i in range(mini(4, mv.size())):
			marks[i] = 1 if bool(mv[i]) else 0
	elif mv is Dictionary:
		for i in range(4):
			marks[i] = 1 if bool((mv as Dictionary).get(str(i), (mv as Dictionary).get(i, false))) else 0
	var gender := str(m.get("gender", "")).to_upper()
	if gender == "M":
		gender = "MALE"
	elif gender == "F":
		gender = "FEMALE"
	var rec := {
		"species": sp, "name": nick, "level": int(m.get("level", 1)),
		"gender": gender, "egg": bool(m.get("egg", false)),
		"shiny": bool(m.get("shiny", false)), "in_party": in_party,
		"box": str(m.get("box", "BOX 1")),
		"cool": clampi(int(m.get("cool", 0)), 0, 255),
		"beauty": clampi(int(m.get("beauty", 0)), 0, 255),
		"cute": clampi(int(m.get("cute", 0)), 0, 255),
		"smart": clampi(int(m.get("smart", 0)), 0, 255),
		"tough": clampi(int(m.get("tough", 0)), 0, 255),
		"sheen": clampi(int(m.get("sheen", 0)), 0, 255),
		"markings": marks, "ribbons": ribbons,
	}
	return rec

func _apply_state(dict: Dictionary) -> void:
	_st = dict.duplicate(true)
	_sync_player_defaults()
	if dict.has("flags"):
		_has_flags = true
		_flags = {}
		var fv = dict["flags"]
		if fv is Dictionary:
			for k_v in (fv as Dictionary).keys():
				if bool(fv[k_v]):
					_flags[str(k_v).to_upper()] = true
		elif fv is Array:
			for x in fv:
				_flags[str(x).to_upper()] = true
	if dict.has("visited"):
		_visited = {}
		var vv = dict["visited"]
		if vv is Array:
			for x in vv:
				_visited[str(x).to_upper()] = true
		elif vv is Dictionary:
			for k_v in (vv as Dictionary).keys():
				_visited[str(k_v).to_upper()] = bool(vv[k_v])
	elif dict.has("flags"):
		_visited = {}
		for k_v in _flags.keys():
			var ks := str(k_v)
			if ks.begins_with("FLAG_VISITED_"):
				_visited["MAPSEC_" + ks.substr(13)] = true
	if dict.has("mapsec"):
		_cur_mapsec = str(dict["mapsec"]).to_upper()
	if dict.has("position"):
		var pv = dict["position"]
		if pv is Array and (pv as Array).size() >= 2:
			_map_pos = Vector2i(int(pv[0]), int(pv[1]))
		elif pv is Dictionary:
			_map_pos = Vector2i(int((pv as Dictionary).get("x", 4)), int((pv as Dictionary).get("y", 11)))
		if not dict.has("map_cursor"):
			map_cx = clampi(_map_pos.x, 1, 28)
			map_cy = clampi(_map_pos.y, 2, 16)
	elif dict.has("x") or dict.has("y"):
		_map_pos = Vector2i(int(dict.get("x", _map_pos.x)), int(dict.get("y", _map_pos.y)))
	if dict.has("party"):
		_party = []
		_party_default_done = true
		var pv2 = dict["party"]
		if pv2 is Array:
			for m in pv2:
				if m is Dictionary:
					_party.append(_norm_mon(m, true))
	elif not _party_default_done:
		_party = []
		_party_default_done = true
		if ow != null and ow.player_party is Array:
			for m in ow.player_party:
				if m is Dictionary:
					var nm := _norm_mon(m, true)
					# 若运行时队伍带 contest 字段自动生效，否则给合理默认值
					if not (m as Dictionary).has("cool"):
						nm["cool"] = _default_stat_for(sp_to_idx(nm["species"]), 0)
					_party.append(nm)
	if dict.has("pc"):
		_pc = []
		var cv = dict["pc"]
		if cv is Array:
			for m in cv:
				if m is Dictionary:
					_pc.append(_norm_mon(m, false))
	if dict.has("battles"):
		_battles = {}
		var bv = dict["battles"]
		if bv is Dictionary:
			for k_v in (bv as Dictionary).keys():
				_battles[str(k_v).to_upper()] = int(bv[k_v])
	if dict.has("battles_total"):
		_battles_total = int(dict["battles_total"])
	if dict.has("rematch_ready"):
		_rematch_ready = {}
		var rv = dict["rematch_ready"]
		if rv is Array:
			for x in rv:
				_rematch_ready[str(x).to_upper()] = true
		elif rv is Dictionary:
			for k_v in (rv as Dictionary).keys():
				_rematch_ready[str(k_v).to_upper()] = bool(rv[k_v])
	if dict.has("nearby"):
		_nearby = {}
		var nv = dict["nearby"]
		if nv is Array:
			for x in nv:
				_nearby[str(x).to_upper()] = true
		elif nv is Dictionary:
			for k_v in (nv as Dictionary).keys():
				_nearby[str(k_v).to_upper()] = bool(nv[k_v])
	if dict.has("registered"):
		_registered_extra = []
		var rv2 = dict["registered"]
		if rv2 is Array:
			for x in rv2:
				if x is Dictionary:
					_registered_extra.append((x as Dictionary).duplicate(true))
				else:
					_registered_extra.append({"name": str(x), "desc": "TRAINER"})
	if dict.has("match_call_unlocked"):
		_mc_unlocked = bool(dict["match_call_unlocked"])
	if dict.has("ribbons_unlocked"):
		_ribbons_unlocked = bool(dict["ribbons_unlocked"])
	if dict.has("player_name"):
		_player_name = str(dict["player_name"])
	if dict.has("player_gender"):
		_player_gender = str(dict["player_gender"]).to_upper()
	if dict.has("region_map_zoom"):
		map_zoomed = bool(dict["region_map_zoom"])
	if dict.has("map_cursor"):
		var mc = dict["map_cursor"]
		if mc is Array and (mc as Array).size() >= 2:
			map_cx = clampi(int(mc[0]), 1, 28)
			map_cy = clampi(int(mc[1]), 2, 16)
	if dict.has("map_cursor") or dict.has("position") or dict.has("x") or dict.has("y"):
		if page == "map" and region_layout.size() > 0:
			map_sec_id = _mapsec_at(map_cx, map_cy)

func sp_to_idx(sp: String) -> int:
	var h := 0
	for i in range(sp.length()):
		h = (h * 31 + sp.unicode_at(i)) & 0xFFFF
	return h

func _default_stat_for(seed_v: int, slot: int) -> int:
	return (seed_v * (slot * 2 + 7)) & 0xFF

func get_state() -> Dictionary:
	var res := {
		"open": opened, "page": page, "menu_type": menu_type, "menu_cursor": menu_cursor,
		"map_zoomed": map_zoomed, "map_cx": map_cx, "map_cy": map_cy, "mapsec": map_sec_id,
		"cond_index": cond_idx, "cond_count": cond_list.size(), "cond_search_stat": cond_search_stat,
		"cond_results_count": cond_results.size(), "cond_ranking": cond_rank.duplicate(),
		"ribbon_count": rib_list.size(), "ribbon_index": rib_idx, "ribbon_summary_index": rib_list_sel,
		"ribbon_selected": rib_sel, "ribbon_big_open": rib_show_big,
		"mc_count": mc_list.size(), "mc_index": mc_idx, "mc_mode": mc_mode, "mc_option": mc_opt,
		"mc_current_key": str(_mc_current().get("key", "")),
		"mc_call_kind": mc_call_kind,
	}
	return res

func set_state(dict: Dictionary) -> void:
	_apply_state(dict)
	var has_sel := dict.has("selected")
	var sel := maxi(0, int(dict.get("selected", 0)))
	if has_sel:
		# 先设置选中索引，再进入页面，保证进入 mc_call / rib_summary 等页面时使用正确条目
		match str(dict.get("page", page)):
			"cond", "cond_party":
				cond_idx = sel
			"cond_results":
				cond_res_idx = sel
			"rib_list", "ribbons":
				rib_idx = sel
				rib_list_sel = sel
			"rib_summary":
				rib_idx = sel
				rib_list_sel = sel
			"mc", "match_call", "mc_call", "mc_options", "mc_check":
				mc_idx = sel
	if dict.has("page"):
		_enter_page_from_state(str(dict["page"]))
	if dict.has("menu_cursor"):
		menu_cursor = clampi(int(dict["menu_cursor"]), 0, maxi(0, menu_items.size() - 1))
	if has_sel:
		match page:
			"cond":
				_cond_rebuild_party()
				cond_idx = clampi(sel, 0, maxi(0, cond_list.size() - 1))
				_cond_snap_radar()
			"rib_list":
				rib_idx = clampi(sel, 0, maxi(0, rib_list.size() - 1))
				rib_list_sel = rib_idx
				_rib_list_ensure_top()
			"rib_summary":
				rib_idx = clampi(sel, 0, maxi(0, rib_list.size() - 1))
				rib_list_sel = rib_idx
			"mc", "mc_call", "mc_options", "mc_check":
				mc_idx = clampi(sel, 0, maxi(0, mc_list.size() - 1))
				_mc_ensure_top()
			"cond_results":
				cond_res_idx = clampi(sel, 0, maxi(0, cond_results.size() - 1))
				_cond_res_ensure_top()

func _enter_page_from_state(pg: String) -> void:
	match pg:
		"menu":
			page = "menu"; menu_t1()
		"map":
			_open_map_page()
		"cond", "cond_party":
			_open_cond_party()
		"cond_results":
			_open_cond_results(str(_st.get("cond_search_stat", cond_search_stat)))
		"rib_list", "ribbons":
			_open_rib_list()
		"rib_summary":
			_open_rib_list()
			_open_rib_summary(maxi(0, rib_idx))
			if _st.has("ribbon_selected"):
				rib_sel = clampi(int(_st["ribbon_selected"]), 0, maxi(0, _mon_ribbons(_rib_current()).size() - 1))
				rib_big_idx = rib_sel
				rib_show_big = true
				rib_big_t = 10
		"mc", "match_call":
			_open_mc_page()
		"mc_check":
			_open_mc_page()
			mc_mode = "check"
			mc_pic_x = -68.0
			_mc_start_check()
		"mc_options":
			_open_mc_page()
			_open_mc_options()
		"mc_call":
			_open_mc_page()
			_open_mc_call()

func _tick_anim_arr() -> void:
	for i in range(opt_x.size()):
		if i >= opt_tx.size():
			continue
		var dur := int(opt_anim_t[i])
		var total := int(opt_anim_dur[i])
		if dur > 0:
			opt_anim_t[i] = dur - 1
			var k := float(total - (dur - 1)) / float(maxi(1, total))
			opt_x[i] = lerp(float(opt_anim_from[i]), float(opt_tx[i]), k)
		else:
			opt_x[i] = float(opt_tx[i])

# ---------------------------------------------------------------------------
# 菜单
# ---------------------------------------------------------------------------

func _option_list_for(mt: int) -> Array:
	var res: Array = []
	if mt == 0:
		res.append("hoenn_map")
		res.append("condition")
		if _mc_unlocked:
			res.append("match_call")
		if _ribbons_unlocked:
			res.append("ribbons")
		res.append("switch_off")
	elif mt == 1:
		res = ["party", "search", "cancel"]
	elif mt == 2:
		res = ["cool", "beauty", "cute", "smart", "tough", "cancel"]
	return res

func _menu_geom(mt: int) -> Array:
	if mt == 0:
		return [42, 20]
	elif mt == 1:
		return [56, 20]
	return [40, 16]

func _setup_menu() -> void:
	menu_items = _option_list_for(menu_type)
	var g := _menu_geom(menu_type)
	menu_y0 = int(g[0])
	menu_dy = int(g[1])
	if menu_cursor >= menu_items.size():
		menu_cursor = maxi(0, menu_items.size() - 1)
	while opt_x.size() < menu_items.size():
		opt_x.append(float(_option_entry_x()))
		opt_tx.append(float(_option_entry_x()))
		opt_anim_t.append(0)
		opt_anim_dur.append(1)
		opt_anim_from.append(float(_option_entry_x()))
	opt_x.resize(menu_items.size())
	opt_tx.resize(menu_items.size())
	opt_anim_t.resize(menu_items.size())
	opt_anim_dur.resize(menu_items.size())
	opt_anim_from.resize(menu_items.size())
	for i in range(menu_items.size()):
		_opt_slide(i, _option_entry_x(), _option_cur_x(i), 12)

func _option_entry_x() -> float:
	return 256.0

func _option_cur_x(i: int) -> float:
	return 130.0 if i == menu_cursor else 140.0

func _opt_slide(i: int, from_x: float, to_x: float, dur: int) -> void:
	if i < 0 or i >= opt_tx.size():
		return
	opt_x[i] = from_x
	opt_tx[i] = to_x
	opt_anim_from[i] = from_x
	opt_anim_t[i] = dur
	opt_anim_dur[i] = maxi(1, dur)

func _opt_set_immediate(i: int, x: float) -> void:
	if i < 0 or i >= opt_x.size():
		return
	opt_x[i] = x
	opt_tx[i] = x
	opt_anim_from[i] = x
	opt_anim_t[i] = 0
	opt_anim_dur[i] = 1

func _menu_desc_key() -> String:
	if menu_cursor < 0 or menu_cursor >= menu_items.size():
		return ""
	var k := str(menu_items[menu_cursor])
	if k == "hoenn_map":
		return "MAP"
	if k == "cancel":
		if menu_type == 2:
			return "SEARCH_CANCEL"
		return "CANCEL"
	return k.to_upper()

func _menu_desc_text() -> String:
	if desc_override != "":
		return desc_override
	var key := _menu_desc_key()
	var descs: Dictionary = d.get("descriptions", {})
	return _prep(str(descs.get(key, "")))

func _switch_menu(mt: int, cursor: int = 0) -> void:
	for i in range(opt_x.size()):
		_opt_slide(i, float(opt_x[i]), _option_entry_x(), 8)
	menu_type = mt
	menu_cursor = cursor
	menu_items = _option_list_for(menu_type)
	var g := _menu_geom(menu_type)
	menu_y0 = int(g[0])
	menu_dy = int(g[1])
	opt_x.resize(menu_items.size())
	opt_tx.resize(menu_items.size())
	opt_anim_t.resize(menu_items.size())
	opt_anim_dur.resize(menu_items.size())
	opt_anim_from.resize(menu_items.size())
	for i in range(menu_items.size()):
		opt_x[i] = 256.0
		opt_tx[i] = _option_cur_x(i)
		opt_anim_from[i] = 256.0
		opt_anim_t[i] = 12
		opt_anim_dur[i] = 12
	desc_override = ""
	desc_flash = 0
	if menu_type == 0:
		_hdr_show_left("main_menu", "", false)
		hdr_left_y = 0.0
		hdr_left_sub_y = 26.0
	elif menu_type == 1:
		_hdr_show_left("condition", "", false)
		hdr_left_y = 0.0
		hdr_left_sub_y = 26.0
	else:
		_hdr_show_left("condition", "search", false)
		hdr_left_y = 0.0
		hdr_left_sub_y = 26.0

func menu_t1() -> void:
	page = "menu"
	_setup_menu()

func _input_menu(k: int) -> void:
	if _is_a(k):
		if menu_cursor < 0 or menu_cursor >= menu_items.size():
			return
		var item := str(menu_items[menu_cursor])
		match item:
			"hoenn_map":
				_open_map_page()
			"condition":
				_switch_menu(1)
			"match_call":
				_open_mc_page()
			"ribbons":
				if _ribbon_winners().is_empty():
					desc_override = _prep(str((d.get("descriptions", {}) as Dictionary).get("NO_RIBBON_WINNERS", "There are no RIBBON winners.")))
					desc_flash = 30
				else:
					_open_rib_list()
			"switch_off":
				close()
				ow.queue_redraw()
				return
			"party":
				_open_cond_party()
			"search":
				_switch_menu(2)
			"cool", "beauty", "cute", "smart", "tough":
				_open_cond_results(item)
			"cancel":
				if menu_type == 2:
					_switch_menu(1)
				elif menu_type == 1:
					_switch_menu(0)
		return
	if _is_b(k):
		if menu_type == 2:
			_switch_menu(1)
		elif menu_type == 1:
			_switch_menu(0)
		else:
			close()
		return
	if k == KEY_UP:
		if menu_cursor > 0:
			var old := menu_cursor
			menu_cursor -= 1
			desc_override = ""
			desc_flash = 0
			_opt_slide(old, float(opt_x[old]), _option_cur_x(old), 4)
			_opt_slide(menu_cursor, float(opt_x[menu_cursor]), _option_cur_x(menu_cursor), 4)
	elif k == KEY_DOWN:
		if menu_cursor < menu_items.size() - 1:
			var old := menu_cursor
			menu_cursor += 1
			desc_override = ""
			desc_flash = 0
			_opt_slide(old, float(opt_x[old]), _option_cur_x(old), 4)
			_opt_slide(menu_cursor, float(opt_x[menu_cursor]), _option_cur_x(menu_cursor), 4)

func _draw_dots(purple: bool) -> void:
	var t := _tex("dots_purple" if purple else "dots")
	if t == null:
		return
	var off := -int(fmod(float(frame) * 0.5, 16.0))
	for y in range(0, 160, 8):
		for x in range(off - 16, 240, 16):
			ow.draw_texture(t, Vector2(x, y))

func _draw_menu() -> void:
	_draw_dots(menu_type != 0)
	_blit("menu_frame", Vector2.ZERO)
	# 旋转领航员图标
	var nav := _tex("nav_icon")
	if nav != null:
		var fidx := int(frame / 8) % 8
		ow.draw_texture_rect_region(nav, Rect2(220, 12, 32, 32), Rect2(0, fidx * 32, 32, 32))
	# 蓝灯（MATCH CALL 解锁时闪烁）
	if _mc_unlocked and (frame % 18) < 9:
		_blit("blue_light", Vector2(16, 96))
	# 左侧标题
	_draw_headers()
	# 选项横幅
	for i in range(menu_items.size()):
		var key := str(menu_items[i])
		var tx := _tex("opt_" + key)
		if tx == null:
			continue
		var ox := float(opt_x[i])
		var oy := float(menu_y0 + menu_dy * i)
		if i == menu_cursor:
			var glow := 0.10 + 0.05 * sin(float(frame) * 0.25)
			ow.draw_rect(Rect2(ox, oy, 128, 16), Color(1, 1, 1, glow))
		ow.draw_texture_rect(tx, Rect2(ox, oy, 128, 16), false)
	# 说明窗 (24,136,192,16)
	var dr := Rect2(24, 136, 192, 16)
	ow.draw_rect(dr, C_CREAM)
	ow.draw_rect(dr, C_WIN_EDGE, false, 1.0)
	var desc := _menu_desc_text()
	if desc != "":
		if desc_flash > 0 and (frame % 8) < 4:
			_draw_center(137, desc, 120.0, false, C_RED, C_CREAM)
		else:
			_draw_center(137, desc, 120.0, false, C_DESC, C_DESC_SHD)

# ---------------------------------------------------------------------------
# 标题横幅
# ---------------------------------------------------------------------------

func _hdr_show_left(tex_key: String, sub_key: String, right_side: bool) -> void:
	hdr_left_key = tex_key
	hdr_left_sub = sub_key
	# OAM 主标题 64x32 中心偏移 (-32,-16)：sprite.x 终点 32 → 贴图左上 x=0；sprite.y=16 → y=0
	hdr_left_tx = 0.0
	hdr_left_x = -128.0
	if sub_key != "":
		hdr_sub_visible = true
		# 子标题 32x16 中心偏移 (-16,-8)：sprite.x 终点 16 → x=0；y=48+y2(18)-8 → 58
		hdr_left_sub_tx = 0.0
		hdr_left_sub_x = -128.0
	else:
		hdr_sub_visible = false

func _hdr_hide_left() -> void:
	hdr_left_tx = -128.0
	hdr_left_sub_tx = -128.0
	hdr_sub_visible = false

func _hdr_show_right(tex_key: String) -> void:
	hdr_right_key = tex_key
	hdr_right_visible = true
	# 右侧 sprite.x 终点 160 - 32 → 贴图左上 128
	hdr_right_tx = 128.0
	hdr_right_x = 256.0

func _hdr_hide_right() -> void:
	hdr_right_tx = 256.0
	hdr_right_visible = false

func _tick_headers() -> void:
	hdr_left_x = move_toward(hdr_left_x, hdr_left_tx, 9.0)
	hdr_left_sub_x = move_toward(hdr_left_sub_x, hdr_left_sub_tx, 9.0)
	hdr_right_x = move_toward(hdr_right_x, hdr_right_tx, 8.0)

func _draw_headers() -> void:
	if hdr_left_key != "" and hdr_left_tx > -128.0:
		var t := _tex("lh_" + hdr_left_key)
		if t != null:
			ow.draw_texture(t, Vector2(round(hdr_left_x), hdr_left_y))
	if hdr_sub_visible and hdr_left_sub != "":
		var ts := _tex("lh_" + hdr_left_sub)
		if ts != null:
			ow.draw_texture(ts, Vector2(round(hdr_left_sub_x), hdr_left_sub_y))
	if hdr_right_visible and hdr_right_tx < 256.0 and hdr_right_key != "":
		var tr := _tex("lh_" + hdr_right_key)
		if tr != null:
			ow.draw_texture(tr, Vector2(round(hdr_right_x), hdr_right_y))

# ---------------------------------------------------------------------------
# 帮助栏
# ---------------------------------------------------------------------------

func _help_key() -> String:
	match page:
		"map":
			return "MAP_IN" if map_zoomed else "MAP_OUT"
		"cond":
			if cond_from_results:
				return "COND_MARKINGS" if cond_marks_open else "COND_STATUS"
			if cond_idx >= cond_list.size() - 1 and cond_list.size() > 0:
				return "COND_LIST"
			return "COND_LIST"
		"cond_results":
			return "COND_LIST"
		"rib_list":
			return "RIB_LIST"
		"rib_summary":
			return "RIB_CHECK" if rib_show_big else "RIB_ICONS"
		"mc":
			if mc_mode == "options":
				return "MC_CALL"
			if mc_mode == "check":
				return "MC_CHECK"
			if mc_mode == "call":
				return "MC_CALL"
			return "MC_LIST"
	return ""

func _draw_help_bar() -> void:
	var key := _help_key()
	if key == "":
		return
	var helps: Dictionary = d.get("help", {})
	var txt := _prep(str(helps.get(key, "")))
	if txt == "":
		return
	ow.draw_rect(Rect2(8, 144, 128, 16), C_HELP_BG)
	ow.draw_rect(Rect2(8, 144, 128, 1), C_HELP_TOP)
	_draw_text(Vector2(12, 146), txt, false, C_RED, C_WHITE)

# ---------------------------------------------------------------------------
# 区域地图
# ---------------------------------------------------------------------------

func _open_map_page() -> void:
	page = "map"
	page_t = 0
	map_zoomed = bool(map_zoomed) and false
	map_zoomed = false
	if _st.has("region_map_zoom"):
		map_zoomed = bool(_st["region_map_zoom"])
	map_zoom_t = 1.0 if map_zoomed else 0.0
	map_zoom_anim = 0
	map_mov = 0
	map_px = float(map_cx * 8 + 4)
	map_py = float(map_cy * 8 + 4)
	if map_zoomed:
		map_sx = map_cx * 8 - 0x34
		map_sy = map_cy * 8 - 0x44
	map_sec_id = _mapsec_at(map_cx, map_cy)
	map_city_label_t = 0
	_hdr_hide_left()
	hdr_left_sub = ""
	hdr_sub_visible = false
	_hdr_show_right("map_out")
	hdr_right_y = 0.0

func _mapsec_at(x: int, y: int) -> String:
	var ix := x - 1
	var iy := y - 2
	if iy < 0 or iy >= region_layout.size():
		return "MAPSEC_NONE"
	var row = region_layout[iy]
	if not (row is Array):
		return "MAPSEC_NONE"
	if ix < 0 or ix >= (row as Array).size():
		return "MAPSEC_NONE"
	return str((row as Array)[ix])

func _mapsec_name(id: String) -> String:
	if id == "MAPSEC_NONE" or id == "":
		return "UNKNOWN"
	if dex_sections.has(id):
		return str((dex_sections[id] as Dictionary).get("name", id))
	if id.begins_with("MAPSEC_"):
		return id.substr(7).replace("_", " ")
	return id

func _visited_mapsec(id: String) -> bool:
	if _visited.has(id):
		return true
	if id.begins_with("MAPSEC_") and _visited.has("MAPSEC_" + id.substr(7)):
		return true
	# 没有显式 visited/flags 时默认全部可飞
	if _visited.is_empty() and not _has_flags:
		return true
	return bool(_visited.get(id, false))

func _mapsec_city_maps(id: String) -> Array:
	var cm: Dictionary = d.get("city_maps", {})
	if cm.has(id):
		return cm[id]
	return []

func _mapsec_kind(id: String) -> String:
	if id == "MAPSEC_NONE" or id == "":
		return "NONE"
	if _mapsec_city_maps(id).size() > 0:
		return "CITY_CANFLY" if _visited_mapsec(id) else "CITY_CANTFLY"
	return "ROUTE"

func _map_zoom_range() -> void:
	var lo_x := -0x2c
	var hi_x := 0xac
	var lo_y := -0x34
	var hi_y := 0x3c
	map_sx = clampi(map_sx, lo_x, hi_x)
	map_sy = clampi(map_sy, lo_y, hi_y)

func _map_zoom_in() -> void:
	if map_zoomed:
		return
	map_zoomed = true
	map_sx = map_cx * 8 - 0x34
	map_sy = map_cy * 8 - 0x44
	_map_zoom_range()
	map_zoom_from = 0.0
	map_zoom_to = 1.0
	map_zoom_anim = 16
	map_city_label_t = 0
	hdr_right_key = "map_in"
	map_sec_id = _mapsec_at(map_cx, map_cy)

func _map_zoom_out() -> void:
	if not map_zoomed:
		return
	map_zoomed = false
	map_cx = int((map_sx + 0x2c) / 8) + 1
	map_cy = int((map_sy + 0x34) / 8) + 2
	map_cx = clampi(map_cx, 1, 28)
	map_cy = clampi(map_cy, 2, 16)
	map_px = float(map_cx * 8 + 4)
	map_py = float(map_cy * 8 + 4)
	map_zoom_from = 1.0
	map_zoom_to = 0.0
	map_zoom_anim = 16
	map_sec_id = _mapsec_at(map_cx, map_cy)
	hdr_right_key = "map_out"

func _input_map(k: int) -> void:
	if _is_a(k):
		if map_zoomed:
			_map_zoom_out()
		else:
			_map_zoom_in()
		return
	if _is_b(k):
		if map_zoomed:
			_map_zoom_out()
		else:
			_close_page_to_menu("hoenn_map")
		return
	if map_zoomed:
		if map_mov > 0:
			return
		var dx := 0
		var dy := 0
		if k == KEY_UP:
			dy = -1
		elif k == KEY_DOWN:
			dy = 1
		elif k == KEY_LEFT:
			dx = -1
		elif k == KEY_RIGHT:
			dx = 1
		if dx != 0 or dy != 0:
			var tx := clampi(int((map_sx + 0x2c) / 8) + 1 + dx, 1, 28)
			var ty := clampi(int((map_sy + 0x34) / 8) + 2 + dy, 2, 16)
			map_mov = 8
			map_mdx = tx * 8 - 0x34 - map_sx
			map_mdy = ty * 8 - 0x44 - map_sy
			map_sx += map_mdx
			map_sy += map_mdy
			_map_zoom_range()
			map_cx = tx
			map_cy = ty
			var ns := _mapsec_at(map_cx, map_cy)
			if ns != map_sec_id:
				map_sec_id = ns
				map_city_label_t = 0
	else:
		if map_mov > 0:
			return
		var dx2 := 0
		var dy2 := 0
		if k == KEY_UP:
			dy2 = -1
		elif k == KEY_DOWN:
			dy2 = 1
		elif k == KEY_LEFT:
			dx2 = -1
		elif k == KEY_RIGHT:
			dx2 = 1
		if dx2 != 0 or dy2 != 0:
			map_cx = clampi(map_cx + dx2, 1, 28)
			map_cy = clampi(map_cy + dy2, 2, 16)
			map_mov = 4
			map_mdx = dx2
			map_mdy = dy2
			map_sec_id = _mapsec_at(map_cx, map_cy)
			map_city_label_t = 0

func _tick_map() -> void:
	if map_mov > 0:
		map_mov -= 1
		if map_zoomed:
			# map_sx/map_sy 已经在按下时按步长无缓动调整：为平滑用视觉偏移
			pass
		else:
			map_px += float(map_mdx) * 2.0
			map_py += float(map_mdy) * 2.0
	if map_zoom_anim > 0:
		map_zoom_anim -= 1
		var k := 1.0 - float(map_zoom_anim) / 16.0
		# ease-out quad
		k = 1.0 - (1.0 - k) * (1.0 - k)
		map_zoom_t = lerp(map_zoom_from, map_zoom_to, k)
	map_city_label_t += 1

func _draw_map() -> void:
	var map_tex := _tex("map_full")
	var z := map_zoom_t
	# 地图：全图 1x（240x160）；放大 2x（480x320），滚动由 map_sx/map_sy 决定
	if map_tex != null:
		if z <= 0.01:
			ow.draw_texture(map_tex, Vector2.ZERO)
		elif z >= 0.99:
			ow.draw_texture_rect(map_tex, Rect2(-float(map_sx) * 2.0, -float(map_sy) * 2.0, 480, 320), false)
		else:
			var sc: float = lerpf(1.0, 2.0, z)
			var offx: float = lerpf(0.0, -float(map_sx) * 2.0, z)
			var offy: float = lerpf(0.0, -float(map_sy) * 2.0, z)
			ow.draw_texture_rect(map_tex, Rect2(offx, offy, 240.0 * sc, 160.0 * sc), false)
	# 玩家图标
	var ptex_name := "may_icon" if _player_gender == "FEMALE" else "brendan_icon"
	var ptex := _tex(ptex_name)
	if ptex != null:
		var ppos := Vector2.ZERO
		if map_zoomed:
			# 原版：sprite.x = pos*16 - 0x30, x2 = -2*scroll；OAM 16x16 中心偏移 (-8,-8)
			ppos = Vector2(float(_map_pos.x) * 16.0 - 0x30 - 2.0 * float(map_sx) - 8.0, float(_map_pos.y) * 16.0 - 0x42 - 2.0 * float(map_sy) - 8.0)
		else:
			# 原版：sprite 中心 (pos*8+4, pos*8+4)，OAM 16x16 左上 = 中心 - 8
			ppos = Vector2(float(_map_pos.x) * 8.0 - 4.0, float(_map_pos.y) * 8.0 - 4.0)
		if (frame % 40) < 32 or map_zoomed:
			ow.draw_texture(ptex, ppos)
	if map_zoomed:
		# 信息窗（原版模板 tile (17,4) 12x13 → (136,32,96,104)）
		var win := Rect2(136, 32, 96, 104)
		ow.draw_rect(win, C_CREAM)
		ow.draw_rect(win, C_WIN_EDGE, false, 1.0)
		ow.draw_rect(Rect2(136, 32, 96, 3), Color(1, 1, 1, 0.75))
		var kind := _mapsec_kind(map_sec_id)
		_draw_text(Vector2(140, 38), _clip(_mapsec_name(map_sec_id), 86.0, true), true, C_TXT, C_SHD)
		if kind == "CITY_CANFLY" or kind == "CITY_CANTFLY":
			if kind == "CITY_CANFLY":
				var cms := _mapsec_city_maps(map_sec_id)
				if cms.size() > 0:
					var base_name := str(cms[_map_variant(cms.size())])
					_blit("city_" + base_name, Vector2(144, 48))
				_draw_city_labels()
		elif kind == "ROUTE":
			var names := _mapsec_landmarks(map_sec_id)
			for i in range(mini(4, names.size())):
				_draw_text(Vector2(140, 49 + i * 16), _clip(str(names[i]), 86.0, true), true, C_TXT, C_SHD)
		# 放大光标 32x32 @ (48,64)
		var ctex := _tex("cursor_large")
		if ctex != null:
			# 原版 sprite 中心 (48,64)（CreateSprite(56,72) 再 -8），OAM 32x32 中心 -16 → 左上 (32,48)
			ow.draw_texture_rect_region(ctex, Rect2(32, 48, 32, 32), Rect2(0, 0, 32, 32))
	else:
		# 全图光标 16x16
		var sct := _tex("cursor_small")
		if sct != null:
			var f := int(frame / 8) % 2
			ow.draw_texture_rect_region(sct, Rect2(round(map_px) - 8.0, round(map_py) - 8.0, 16, 16), Rect2(0, f * 16, 16, 16))

func _map_variant(count: int) -> int:
	if count <= 1:
		return 0
	return int((frame / 600) % count)

func _mapsec_landmarks(id: String) -> Array:
	var lm: Dictionary = _st.get("landmarks", {})
	if lm.has(id):
		var a = lm[id]
		if a is Array:
			return a
	return []

func _draw_city_labels() -> void:
	# 城市缩放标签，循环显示于信息窗底部
	var labels := [
		["POKéMON CENTER", Color(0.92, 0.25, 0.25)],
		["POKéMART", Color(0.15, 0.25, 0.90)],
		["POKéMON GYM", Color(0.88, 0.55, 0.18)],
		["BATTLE TENT", Color(0.92, 0.55, 0.15)],
		["POKéMON CONTEST", Color(0.45, 0.65, 0.95)],
	]
	var idx := int(map_city_label_t / 120) % labels.size()
	var txt := str(labels[idx][0])
	var col: Color = labels[idx][1]
	_draw_center(124, txt, 184.0, true, col, Color(0.95, 0.95, 0.95, 1.0))

func _draw_center_scaled(pos: Vector2, text: String, col: Color, max_w: float, sc: float) -> void:
	# 用 ow 字体纹理缩放绘制小字（帮助城市标签）
	var t: Texture2D = ow._font_tex
	if t == null:
		return
	var full := _prep(text)
	var w: float = float(ow._pdx_text_width(full, false)) * sc
	var x := pos.x + maxf(0.0, (max_w - w) / 2.0)
	var codes: Array = ow._pdx_glyph_lines(full)[0]
	for cv in codes:
		var code := int(cv)
		var cw: float = ow._pdx_code_width(code, false)
		if code >= 0 and code < 512:
			var src := Rect2(float(code % 16) * 16.0, float(code / 16) * 16.0, cw, 15.0)
			var dst := Rect2(x, pos.y, cw * sc, 15.0 * sc)
			ow.draw_texture_rect_region(t, Rect2(dst.position + Vector2(1, 1) * sc, dst.size), src, Color(0.4, 0.4, 0.4, 1.0), false)
			ow.draw_texture_rect_region(t, dst, src, col, false)
		x += cw * sc

# ---------------------------------------------------------------------------
# Condition：雷达图 / 队伍与搜索模式
# ---------------------------------------------------------------------------

func _all_mons() -> Array:
	var res: Array = []
	for m in _party:
		if not bool((m as Dictionary).get("egg", false)):
			res.append(m)
	for m in _pc:
		if not bool((m as Dictionary).get("egg", false)):
			res.append(m)
	return res

func _ribbon_winners() -> Array:
	var res: Array = []
	for m in _all_mons():
		if _mon_ribbons(m).size() > 0:
			res.append(m)
	return res

func _mon_ribbons(m: Dictionary) -> Array:
	var res: Array = []
	var rs: Array = m.get("ribbons", [])
	for r in rs:
		var rk := str(r).to_upper()
		if not res.has(rk):
			res.append(rk)
	# 按缎带顺序排序
	var ordered: Array = []
	for k in rib_order:
		if res.has(str(k)):
			ordered.append(str(k))
	for r in res:
		if not ordered.has(r):
			ordered.append(r)
	return ordered

func _ribbon_info(id: String) -> Dictionary:
	var rr: Dictionary = ribbons_data.get("ribbons", {})
	if rr.has(id):
		return rr[id]
	return {"name": id.replace("_", " "), "desc": ""}

func _stat_of(m: Dictionary, key: String) -> int:
	return int(m.get(key, 0))

func _open_cond_party() -> void:
	page = "cond"
	page_t = 0
	cond_from_results = false
	_cond_rebuild_party()
	cond_idx = clampi(cond_idx, 0, maxi(0, cond_list.size() - 1))
	cond_marks_open = false
	cond_sprite_x = -80.0
	cond_sprite_target = 38.0
	_cond_snap_radar()
	_hdr_show_left("condition", "party", false)
	hdr_left_y = 0.0
	hdr_left_sub_y = 26.0
	_hdr_hide_right()

func _cond_rebuild_party() -> void:
	cond_list = []
	for m in _party:
		if not bool((m as Dictionary).get("egg", false)):
			cond_list.append(m)
	# 末尾为 Cancel 项（以空字典占位）
	cond_list.append({"cancel": true})

func _cond_stat_keys() -> Array:
	return ["cool", "beauty", "cute", "smart", "tough"]

func _cond_target_hp() -> Dictionary:
	return {"tough": "HP", "cool": "ATK", "beauty": "SPA", "smart": "SPD", "cute": "SPE"}

func _cond_radar_values(m: Dictionary) -> Array:
	var vals: Array = []
	for k in _cond_stat_keys():
		vals.append(int(m.get(k, 0)))
	return vals

func _cond_snap_radar() -> void:
	if cond_idx >= 0 and cond_idx < cond_list.size() and not bool((cond_list[cond_idx] as Dictionary).get("cancel", false)):
		cond_radar = _cond_radar_values(cond_list[cond_idx])
		cond_radar_from = cond_radar.duplicate()
	else:
		cond_radar = [0, 0, 0, 0, 0]
		cond_radar_from = [0, 0, 0, 0, 0]
	cond_radar_t = 10

func _cond_switch_to(idx: int) -> void:
	if cond_list.is_empty():
		return
	idx = clampi(idx, 0, cond_list.size() - 1)
	if idx == cond_idx:
		return
	var m := cond_list[idx] as Dictionary
	cond_radar_from = cond_radar.duplicate()
	if bool(m.get("cancel", false)):
		cond_radar = [0, 0, 0, 0, 0]
	else:
		cond_radar = _cond_radar_values(m)
	cond_radar_t = 0
	cond_idx = idx
	cond_sprite_x = -80.0
	cond_sprite_target = 38.0

func _cond_current() -> Dictionary:
	if cond_idx >= 0 and cond_idx < cond_list.size():
		return cond_list[cond_idx]
	return {}

func _is_cancel_sel() -> bool:
	var m := _cond_current()
	return bool(m.get("cancel", false))

func _input_cond_graph(k: int) -> void:
	if cond_marks_open:
		if _is_b(k):
			cond_marks_open = false
			return
		if k == KEY_LEFT:
			cond_mark_cursor = (cond_mark_cursor + 3) % 4
		elif k == KEY_RIGHT:
			cond_mark_cursor = (cond_mark_cursor + 1) % 4
		elif _is_a(k):
			var m := _cond_current()
			if not m.is_empty() and not bool(m.get("cancel", false)):
				var marks: Array = m.get("markings", [0, 0, 0, 0])
				if marks.size() >= 4:
					marks[cond_mark_cursor] = 0 if int(marks[cond_mark_cursor]) != 0 else 1
		return
	if _is_b(k):
		if cond_from_results:
			_cond_back_to_results()
		else:
			_close_page_to_menu("condition")
		return
	if _is_a(k):
		if cond_from_results:
			cond_marks_open = true
			cond_mark_cursor = 0
			return
		if _is_cancel_sel():
			_close_page_to_menu("condition")
			return
		return
	if k == KEY_UP:
		if cond_from_results:
			_cond_results_move(-1)
			return
		_cond_switch_to(cond_idx - 1 if cond_idx > 0 else cond_list.size() - 1)
	elif k == KEY_DOWN:
		if cond_from_results:
			_cond_results_move(1)
			return
		_cond_switch_to(cond_idx + 1 if cond_idx < cond_list.size() - 1 else 0)
	elif k == KEY_LEFT and cond_from_results:
		_cond_results_move(-1)
	elif k == KEY_RIGHT and cond_from_results:
		_cond_results_move(1)

func _cond_back_to_results() -> void:
	page = "cond_results"
	cond_marks_open = false
	_hdr_hide_left()
	_hdr_hide_right()

func _open_cond_results(stat_key: String) -> void:
	cond_search_stat = stat_key
	page = "cond_results"
	page_t = 0
	cond_marks_open = false
	cond_from_results = true
	_cond_build_results(stat_key)
	cond_res_idx = 0
	cond_res_top = 0
	cond_idx = 0
	_hdr_show_left("condition", stat_key, false)
	hdr_left_y = 0.0
	hdr_left_sub_y = 26.0
	_hdr_hide_right()

func _cond_build_results(stat_key: String) -> void:
	var all := _all_mons()
	var arr: Array = []
	for m in all:
		arr.append(m)
	arr.sort_custom(func(a, b):
		var av := _stat_of(a, stat_key)
		var bv := _stat_of(b, stat_key)
		if av == bv:
			return false
		return av > bv)
	cond_results = arr
	cond_rank = []
	for i in range(arr.size()):
		var v := _stat_of(arr[i], stat_key)
		if i > 0 and v == _stat_of(arr[i - 1], stat_key):
			cond_rank.append(cond_rank[i - 1])
		else:
			cond_rank.append(i + 1)

func _cond_res_ensure_top() -> void:
	if cond_res_idx < cond_res_top:
		cond_res_top = cond_res_idx
	if cond_res_idx >= cond_res_top + 8:
		cond_res_top = cond_res_idx - 7
	if cond_res_top > maxi(0, cond_results.size() - 8):
		cond_res_top = maxi(0, cond_results.size() - 8)
	if cond_res_top < 0:
		cond_res_top = 0

func _cond_results_move(delta: int) -> void:
	if cond_results.is_empty():
		return
	cond_res_idx = clampi(cond_res_idx + delta, 0, cond_results.size() - 1)
	_cond_res_ensure_top()

func _open_cond_graph_for_result() -> void:
	if cond_results.is_empty():
		return
	cond_from_results = true
	# 搜索结果列表索引 -> 用该 mon 的雷达图
	var m := cond_results[cond_res_idx] as Dictionary
	cond_list = _all_mons()
	cond_list.append({"cancel": true})
	cond_idx = cond_list.find(m)
	if cond_idx < 0:
		cond_idx = 0
	cond_sprite_x = -80.0
	cond_sprite_target = 38.0
	_cond_snap_radar()
	page = "cond"
	page_t = 0
	cond_marks_open = false
	_hdr_hide_left()
	_hdr_hide_right()

func _input_cond_results(k: int) -> void:
	if _is_b(k):
		_switch_menu(2)
		return
	if k == KEY_UP:
		_cond_results_move(-1)
	elif k == KEY_DOWN:
		_cond_results_move(1)
	elif k == KEY_LEFT:
		_cond_results_move(-8)
	elif k == KEY_RIGHT:
		_cond_results_move(8)
	elif _is_a(k):
		_open_cond_graph_for_result()

func _tick_cond() -> void:
	if not cond_from_results:
		cond_sprite_x = move_toward(cond_sprite_x, cond_sprite_target, 8.0)
	else:
		cond_sprite_x = move_toward(cond_sprite_x, cond_sprite_target, 8.0)
	if cond_radar_t < 10:
		cond_radar_t += 1
		if cond_radar_t >= 10:
			cond_radar_t = 10
			cond_radar_from = cond_radar.duplicate()
	cond_ball_t += 1

func _cond_radar_disp() -> Array:
	var out: Array = []
	var k := float(cond_radar_t) / 10.0
	for i in range(5):
		out.append(lerpf(float(cond_radar_from[i]), float(cond_radar[i]), k))
	return out

const RADAR_CENTER := Vector2(155, 91)
const RADAR_R := 35.0

func _radar_axis(i: int) -> Vector2:
	# 0 COOL 上 / 1 BEAUTY 右上 / 2 CUTE 右下 / 3 SMART 左下 / 4 TOUGH 左上
	var ang := -PI / 2.0 + float(i) * (2.0 * PI / 5.0)
	return Vector2(cos(ang), sin(ang))

func _draw_cond_graph() -> void:
	_blit("cond_bg", Vector2.ZERO)
	var m := _cond_current()
	var is_cancel := bool(m.get("cancel", false))
	if not is_cancel and not m.is_empty():
		var mt := _mon_tex(str(m.get("species", "")))
		if mt != null:
			ow.draw_texture(mt, Vector2(round(cond_sprite_x) - 32.0, 72.0))
	# 雷达图多边形
	var vals := _cond_radar_disp()
	var pts := PackedVector2Array()
	var maxv := 1.0
	for i in range(5):
		var p := RADAR_CENTER + _radar_axis(i) * (RADAR_R * clampf(float(vals[i]) / 255.0, 0.08, 1.0))
		pts.append(p)
	if not is_cancel:
		ow.draw_colored_polygon(pts, Color(0.15, 0.62, 0.95, 0.50))
		var outline := pts.duplicate()
		outline.append(pts[0])
		ow.draw_polyline(outline, Color(0.05, 0.32, 0.62, 0.95), 1.5)
	# 窗口：名字/性别窗 (104,8,104,32)
	var nr := Rect2(104, 8, 104, 32)
	ow.draw_rect(nr, C_CREAM)
	ow.draw_rect(nr, C_WIN_EDGE, false, 1.0)
	if cond_from_results:
		# 搜索模式：第一行昵称(+性别/等级)，第二行所在地点
		if not is_cancel and not m.is_empty():
			var nm := _clip(str(m.get("name", "")), 60.0, false)
			_draw_text(Vector2(106, 9), nm, false, C_TXT, C_SHD)
			var g := str(m.get("gender", ""))
			var gs := "♂" if g == "MALE" else ("♀" if g == "FEMALE" else "")
			var gx := 106.0 + 60.0
			if gs != "":
				var gcol := C_RED if g == "MALE" else C_BLUE
				_draw_text(Vector2(gx, 9), gs, false, gcol, C_SHD)
				gx += _tw(gs, false)
			_draw_text(Vector2(gx, 9), "/Lv.%d" % int(m.get("level", 1)), false, C_TXT, C_SHD)
			var loc := "IN PARTY" if bool(m.get("in_party", true)) else str(m.get("box", "BOX 1"))
			_draw_text(Vector2(106, 9 + 16), _clip(loc, 92.0, false), false, C_TXT, C_SHD)
	else:
		if is_cancel:
			_draw_center(13, "CANCEL", 156.0, false, C_TXT, C_SHD)
		elif not m.is_empty():
			var nm2 := _clip(str(m.get("name", "")), 60.0, false)
			_draw_text(Vector2(106, 9), nm2, false, C_TXT, C_SHD)
			var g2 := str(m.get("gender", ""))
			var gs2 := "♂" if g2 == "MALE" else ("♀" if g2 == "FEMALE" else "")
			var gx2 := 106.0 + 60.0
			if gs2 != "":
				var gcol2 := C_RED if g2 == "MALE" else C_BLUE
				_draw_text(Vector2(gx2, 9), gs2, false, gcol2, C_SHD)
				gx2 += _tw(gs2, false)
			_draw_text(Vector2(gx2, 9), "/Lv.%d" % int(m.get("level", 1)), false, C_TXT, C_SHD)
	# 左侧序号窗 (8,48,56,16) - 搜索模式显示 No. 与四位编号
	if cond_from_results:
		ow.draw_rect(Rect2(8, 48, 56, 16), C_CREAM)
		ow.draw_rect(Rect2(8, 48, 56, 16), C_WIN_EDGE, false, 1.0)
		var rank_no := 0
		for i in range(cond_results.size()):
			if cond_results[i] == m:
				rank_no = i + 1
				break
		_draw_text(Vector2(12, 49), "No.", false, C_BLUE, Color(0.72, 0.80, 0.95, 1.0))
		var rs := "%03d" % rank_no
		_draw_text(Vector2(60 - _tw(rs, false), 49), rs, false, C_BLUE, Color(0.72, 0.80, 0.95, 1.0))
	# 队伍模式：右侧精灵球槽 (226, i*20+8)
	if not cond_from_results:
		var ball := _tex("cond_pokeball")
		var empty := _tex("cond_ball_empty")
		for i in range(6):
			var by := i * 20 + 8
			if i < _party.size():
				if ball != null:
					var f := 1 if i == cond_idx else 0
					ow.draw_texture_rect_region(ball, Rect2(226, by, 16, 16), Rect2(0, f * 16, 16, 16))
			else:
				if empty != null:
					ow.draw_texture(empty, Vector2(230, by + 4))
		# Cancel 行 (i=6): 222,128
		var ctex := _tex("cond_cancel")
		if ctex != null:
			var sel_c := cond_idx == cond_list.size() - 1
			if sel_c:
				ow.draw_rect(Rect2(220, 128, 18, 16), Color(1, 1, 1, 0.25))
			ow.draw_texture(ctex, Vector2(222, 128))
		# 标记显示（4 个符号，位于名字窗右下）
		if not is_cancel and not m.is_empty():
			_draw_markings(m, Vector2(104 + 12, 30), 4.0, true, -1)
	# 搜索模式标记菜单 (options.bin @ (0,40) 9x4 -> 72x32)
	if cond_from_results:
		if not m.is_empty() and not is_cancel:
			_draw_markings(m, Vector2(8, 84), 8.0, false, -1)
		if cond_marks_open:
			var mr := Rect2(0, 40, 72, 32)
			ow.draw_rect(mr, Color(1.0, 0.96, 0.80, 1.0))
			ow.draw_rect(mr, C_WIN_EDGE, false, 1.0)
			_draw_markings(m, Vector2(8, 46), 10.0, false, cond_mark_cursor)
			_draw_center(64, "SELECT MARK", 36.0, true, C_TXT, C_SHD)
	# 闪光
	var sp := _tex("cond_sparkle")
	if sp != null and not is_cancel:
		var si := int(frame / 6) % 7
		if (frame % 48) < 18:
			ow.draw_texture_rect_region(sp, Rect2(176, 118, 16, 16), Rect2(0, si * 16, 16, 16))

func _draw_markings(m: Dictionary, origin: Vector2, sz: float, small: bool, cursor: int) -> void:
	var marks: Array = m.get("markings", [0, 0, 0, 0])
	var cols := [Color(0.15, 0.2, 0.55), Color(0.68, 0.15, 0.15), Color(0.15, 0.28, 0.15), Color(0.72, 0.15, 0.55)]
	for i in range(4):
		var c: Color = cols[i]
		var p := origin + Vector2(i * (sz * 1.6), 0)
		var on := int(marks[i]) != 0 if marks.size() > i else false
		var draw_c := c if on else Color(c.r, c.g, c.b, 0.28)
		if cursor == i:
			ow.draw_rect(Rect2(p.x - 2, p.y - 2, sz + 4, sz + 4), Color(1, 0.9, 0.4, 0.9), false, 1.0)
		if i == 0:
			ow.draw_circle(p + Vector2(sz / 2.0, sz / 2.0), sz / 2.0, draw_c)
		elif i == 1:
			var pts := PackedVector2Array([p + Vector2(sz / 2.0, 0), p + Vector2(sz, sz), p + Vector2(0, sz)])
			ow.draw_colored_polygon(pts, draw_c)
		elif i == 2:
			ow.draw_rect(Rect2(p, Vector2(sz, sz)), draw_c)
		else:
			ow.draw_rect(Rect2(p + Vector2(sz * 0.2, sz * 0.2), Vector2(sz * 0.6, sz * 0.6)), draw_c)

# ---------------------------------------------------------------------------
# Condition 搜索结果列表
# ---------------------------------------------------------------------------

func _row_gender_text(m: Dictionary) -> String:
	var g := str(m.get("gender", ""))
	if g == "MALE":
		return "♂"
	if g == "FEMALE":
		return "♀"
	return ""

func _draw_mon_list_rows(rows: Array, top: int, sel: int, x0: float, y0: float, show_value: bool, value_key: String = "cool", narrow: bool = false) -> void:
	for r in range(8):
		var idx := top + r
		if idx < 0 or idx >= rows.size():
			break
		var m := rows[idx] as Dictionary
		var y := y0 + r * 16 + 1
		var nm := _clip(str(m.get("name", "")), 60.0, narrow)
		_draw_text(Vector2(x0 + 8, y), nm, narrow, C_TXT, C_SHD)
		var gx := x0 + 8 + 60
		var gtxt := _row_gender_text(m)
		if gtxt != "":
			var gc := C_RED if str(m.get("gender", "")) == "MALE" else C_BLUE
			_draw_text(Vector2(gx, y), gtxt, narrow, gc, C_SHD)
			gx += _tw(gtxt, narrow)
		_draw_text(Vector2(gx, y), "/Lv.%d" % int(m.get("level", 1)), narrow, C_TXT, C_SHD)

func _draw_list_right_arrow(y: float, x: float = 103.0) -> void:
	var t := _tex("list_arrows")
	if t == null:
		return
	ow.draw_texture_rect_region(t, Rect2(x, y, 8, 8), Rect2(0, 0, 8, 8))
	ow.draw_texture_rect_region(t, Rect2(x, y + 8, 8, 8), Rect2(8, 0, 8, 8))

func _draw_list_arrows(has_up: bool, has_down: bool, cx: float = 168.0) -> void:
	var t := _tex("list_arrows")
	if t == null:
		return
	if has_up:
		ow.draw_texture_rect_region(t, Rect2(cx - 8.0, 4, 16, 8), Rect2(32, 0, 16, 8))
	if has_down:
		ow.draw_texture_rect_region(t, Rect2(cx - 8.0, 132, 16, 8), Rect2(16, 0, 16, 8))

func _draw_cond_results() -> void:
	_blit("search_bg", Vector2.ZERO)
	# 右侧列表窗口（BG2 列表底填色填充透明区）
	ow.draw_rect(Rect2(104, 8, 136, 128), Color8(98, 172, 230))
	_draw_mon_list_rows(cond_results, cond_res_top, cond_res_idx, 104.0, 8.0, false)
	# 选中行左侧箭头
	if cond_res_idx >= 0 and cond_res_idx < cond_results.size():
		_draw_list_right_arrow(8.0 + (cond_res_idx - cond_res_top) * 16.0)
	# 序号窗内容（窗口底色已烘焙于 search_bg）
	_draw_text(Vector2(12, 49), "No.", false, C_TXT, C_SHD)
	if cond_res_idx >= 0 and cond_res_idx < cond_rank.size():
		var rs := "%03d" % int(cond_rank[cond_res_idx])
		_draw_text(Vector2(60 - _tw(rs, false), 49), rs, false, C_TXT, C_SHD)
	_draw_list_arrows(cond_res_top > 0, cond_res_top + 8 < cond_results.size())

func _open_rib_list() -> void:
	rib_list = _ribbon_winners()
	rib_idx = clampi(rib_idx, 0, maxi(0, rib_list.size() - 1))
	rib_top = 0
	page = "rib_list"
	page_t = 0
	_hdr_show_left("ribbons", "", false)
	hdr_left_y = 0.0
	_hdr_hide_right()

func _rib_current() -> Dictionary:
	if rib_idx >= 0 and rib_idx < rib_list.size():
		return rib_list[rib_idx]
	return {}

func _input_rib_list(k: int) -> void:
	if _is_b(k):
		_close_page_to_menu("ribbons")
		return
	if rib_list.is_empty():
		return
	if k == KEY_UP:
		rib_idx = rib_idx - 1 if rib_idx > 0 else rib_list.size() - 1
		_rib_list_ensure_top()
		rib_list_sel = rib_idx
	elif k == KEY_DOWN:
		rib_idx = rib_idx + 1 if rib_idx < rib_list.size() - 1 else 0
		_rib_list_ensure_top()
		rib_list_sel = rib_idx
	elif k == KEY_LEFT:
		rib_idx = maxi(0, rib_idx - 8)
		_rib_list_ensure_top()
		rib_list_sel = rib_idx
	elif k == KEY_RIGHT:
		rib_idx = mini(rib_list.size() - 1, rib_idx + 8)
		_rib_list_ensure_top()
		rib_list_sel = rib_idx
	elif _is_a(k):
		rib_list_sel = rib_idx
		_open_rib_summary(rib_idx)

func _rib_list_ensure_top() -> void:
	if rib_idx < rib_top:
		rib_top = rib_idx
	if rib_idx >= rib_top + 8:
		rib_top = rib_idx - 7
	if rib_top > maxi(0, rib_list.size() - 8):
		rib_top = maxi(0, rib_list.size() - 8)
	if rib_top < 0:
		rib_top = 0

func _open_rib_summary(idx: int) -> void:
	rib_idx = clampi(idx, 0, maxi(0, rib_list.size() - 1))
	page = "rib_summary"
	page_t = 0
	rib_sel = 0
	rib_big_idx = -1
	rib_big_t = 0
	rib_show_big = false
	rib_mon_x = -32.0
	rib_mon_target = 40.0
	_hdr_show_left("ribbons", "", false)
	hdr_left_y = 0.0
	_hdr_hide_right()

func _input_rib_summary(k: int) -> void:
	var m := _rib_current()
	var ribbons := _mon_ribbons(m)
	if rib_show_big:
		if _is_b(k):
			rib_show_big = false
			rib_big_t = 0
			return
		if ribbons.is_empty():
			return
		var cols := 9
		if k == KEY_LEFT:
			if rib_sel % cols > 0:
				rib_sel -= 1
		elif k == KEY_RIGHT:
			if rib_sel % cols < cols - 1 and rib_sel + 1 < ribbons.size():
				rib_sel += 1
		elif k == KEY_UP:
			if rib_sel >= cols:
				rib_sel -= cols
		elif k == KEY_DOWN:
			if rib_sel + cols < ribbons.size():
				rib_sel += cols
		rib_big_idx = rib_sel
		return
	if _is_b(k):
		page = "rib_list"
		page_t = 0
		rib_list_sel = rib_idx
		_rib_list_ensure_top()
		return
	if k == KEY_UP:
		if rib_idx > 0:
			rib_idx -= 1
			rib_list_sel = rib_idx
			rib_mon_x = -32.0
			rib_sel = 0
			rib_big_idx = 0
		return
	if k == KEY_DOWN:
		if rib_idx < rib_list.size() - 1:
			rib_idx += 1
			rib_list_sel = rib_idx
			rib_mon_x = -32.0
			rib_sel = 0
			rib_big_idx = 0
		return
	if _is_a(k):
		if ribbons.size() > 0:
			rib_show_big = true
			rib_big_idx = rib_sel
			rib_big_t = 0
		return

func _rib_tex(name: String, frame_idx: int) -> Texture2D:
	return _tex(name)

func _draw_rib_list() -> void:
	_blit("rib_list_bg", Vector2.ZERO)
	# 右侧列表窗口（BG2 列表底填色填充透明区）
	ow.draw_rect(Rect2(104, 8, 136, 128), Color8(255, 156, 106))
	_draw_rib_rows(rib_list, rib_top, rib_idx, 104.0, 8.0)
	if rib_idx >= 0 and rib_idx < rib_list.size():
		_draw_list_right_arrow(8.0 + (rib_idx - rib_top) * 16.0)
	# 序号窗 (8,48,56,16) 窗口底色已烘焙于 rib_list_bg
	_draw_center(49, "%03d/%03d" % [rib_idx + 1, rib_list.size()], 36.0, false, C_TXT, C_SHD)
	_draw_list_arrows(rib_top > 0, rib_top + 8 < rib_list.size())

func _draw_rib_rows(rows: Array, top: int, sel: int, x0: float, y0: float) -> void:
	for r in range(8):
		var idx := top + r
		if idx < 0 or idx >= rows.size():
			break
		var m := rows[idx] as Dictionary
		var y := y0 + r * 16 + 1
		var nm := _clip(str(m.get("name", "")), 60.0, false)
		_draw_text(Vector2(x0 + 8, y), nm, false, C_TXT, C_SHD)
		var gx := x0 + 8 + 60
		var gtxt := _row_gender_text(m)
		if gtxt != "":
			var gc := C_RED if str(m.get("gender", "")) == "MALE" else C_BLUE
			_draw_text(Vector2(gx, y), gtxt, false, gc, C_SHD)
			gx += _tw(gtxt, false)
		_draw_text(Vector2(gx, y), "/Lv.%d" % int(m.get("level", 1)), false, C_TXT, C_SHD)
		var rcn := _mon_ribbons(m).size()
		var sv := "%02d" % rcn
		var sw := _tw(sv, false)
		_draw_text(Vector2(x0 + 136 - 8 - sw, y), sv, false, C_TXT, C_SHD)

func _draw_rib_summary() -> void:
	_blit("rib_summary_bg", Vector2.ZERO)
	var m := _rib_current()
	if m.is_empty():
		return
	var ribbons := _mon_ribbons(m)
	# 宝可梦立绘
	var mt := _mon_tex(str(m.get("species", "")))
	if mt != null:
		ow.draw_texture(mt, Vector2(round(rib_mon_x) - 32.0, 72.0))
	# 缎带网格：9 列，从 (88,32) 起，间距 16
	for i in range(ribbons.size()):
		var rid := str(ribbons[i])
		var ri := _ribbon_gfx_index(rid)
		if ri < 0:
			continue
		var col := i % 9
		var row := int(i / 9)
		var px := 88 + col * 16
		var py := 32 + row * 16
		var rt := _tex("rib_small")
		if rt != null:
			ow.draw_texture_rect_region(rt, Rect2(px, py, 16, 16), Rect2(ri * 16, 0, 16, 16))
	# 放大缎带图标 32x32（选中态）
	if rib_show_big and rib_big_idx >= 0 and rib_big_idx < ribbons.size():
		var rid2 := str(ribbons[rib_big_idx])
		var ri2 := _ribbon_gfx_index(rid2)
		if ri2 >= 0:
			var bt := _tex("rib_big")
			if bt != null:
				var bc := rib_big_idx % 9
				var br := int(rib_big_idx / 9)
				var bx := 88 + bc * 16 - 8
				var by := 32 + br * 16 - 8
				ow.draw_texture_rect_region(bt, Rect2(bx, by, 32, 32), Rect2(ri2 * 32, 0, 32, 32))
	# 名字窗 (112,8,104x16；模板 tile (14,1)13x2) 昵称 x=112 y=9，性别/等级 x=172 y=9
	var nm := _clip(str(m.get("name", "")), 60.0, false)
	_draw_text(Vector2(112, 9), nm, false, C_TXT, C_SHD)
	var gs := ""
	var gcol := C_TXT
	if str(m.get("gender", "")) == "MALE":
		gs = "♂"
		gcol = C_RED
	elif str(m.get("gender", "")) == "FEMALE":
		gs = "♀"
		gcol = C_BLUE
	var gx := 172.0
	if gs != "":
		_draw_text(Vector2(gx, 9), gs, false, gcol, C_SHD)
		gx += _tw(gs, false)
	_draw_text(Vector2(gx, 9), "/Lv.%d" % int(m.get("level", 1)), false, C_TXT, C_SHD)
	# 序号窗 (7,40,58x16)
	_draw_center(41, "%03d/%03d" % [rib_idx + 1, rib_list.size()], 36.0, false, C_TXT, C_SHD)
	# 缎带名/说明窗 (96,104,128,32)：两行文本 y=105 / 121
	if ribbons.size() > 0 and rib_sel < ribbons.size():
		var info := _ribbon_info(str(ribbons[rib_sel]))
		var desc_raw := _prep(str(info.get("desc", "")))
		var parts := desc_raw.split("\n")
		var l1 := str(parts[0]) if parts.size() > 0 else ""
		var l2 := str(parts[1]) if parts.size() > 1 else ""
		_draw_text(Vector2(96, 105), _clip(l1, 124.0, false), false, C_TXT, C_SHD)
		_draw_text(Vector2(96, 121), _clip(l2, 124.0, false), false, C_TXT, C_SHD)
	else:
		_draw_center(113, "No RIBBONS", 160.0, true, C_TXT, C_SHD)

func _ribbon_gfx_index(rid: String) -> int:
	# rib_small.png / rib_big.png 每帧按 RIBBON_ORDER（32 种缎带 ID）预烘焙调色板，
	# 因此帧索引 = 该缎带 ID 在 ribbon_gfx 数组中的位置，而不是图标图形索引 icon（0..11）
	var gfx: Array = d.get("ribbon_gfx", [])
	for i in range(gfx.size()):
		var g = gfx[i]
		if g is Dictionary and str((g as Dictionary).get("id", "")) == rid:
			return i
	return 0

# ---------------------------------------------------------------------------
# Match Call
# ---------------------------------------------------------------------------

func _mc_flag_enabled(f: String) -> bool:
	var fl := f.strip_edges().to_upper()
	if fl == "" or fl == "0XFFFF" or fl == "0xFFFF".to_upper():
		return true
	if _has_flags:
		return bool(_flags.get(fl, false)) or bool(_flags.get(fl.trim_prefix("FLAG_"), false))
	return true

func _mc_build_list() -> void:
	mc_list = []
	var specials: Array = d.get("match_call", [])
	for sp_v in specials:
		if not (sp_v is Dictionary):
			continue
		var sp := sp_v as Dictionary
		var key := str(sp.get("key", ""))
		var typ := str(sp.get("type", "MC_TYPE_NPC"))
		if typ == "MC_TYPE_RIVAL":
			# 对手按玩家性别二选一：header 的 playerGender 表示出现条件
			var g := str(sp.get("gender", "")).to_upper()
			if g != "" and g != _player_gender:
				continue
		if not _mc_flag_enabled(str(sp.get("flag", ""))):
			continue
		var ent := sp.duplicate(true)
		ent["special"] = true
		ent["kind"] = typ
		ent["check_page"] = bool(sp.get("check", false)) and key not in ["MC_HEADER_MR_STONE", "MC_HEADER_MOM", "MC_HEADER_SCOTT"]
		ent["name"] = _mc_name_of(sp)
		mc_list.append(ent)
	# 额外注册的普通训练家
	for ex_v in _registered_extra:
		if not (ex_v is Dictionary):
			continue
		var ex := ex_v as Dictionary
		var ent2 := {
			"key": "TRAINER_" + str(ex.get("id", ex.get("name", "TRAINER"))).to_upper(),
			"special": false, "kind": "MC_TYPE_TRAINER",
			"name": str(ex.get("name", "TRAINER")),
			"desc": str(ex.get("desc", "TRAINER")),
			"mapsec": str(ex.get("mapsec", "MAPSEC_NONE")),
			"rematch": str(ex.get("rematch", "")),
			"check_page": false,
			"front_pic": str(ex.get("front_pic", "")),
		}
		mc_list.append(ent2)

func _mc_name_of(sp: Dictionary) -> String:
	var typ := str(sp.get("type", ""))
	var nm := str(sp.get("name", ""))
	if typ == "MC_TYPE_WALLY" or nm == "":
		var tn := str(sp.get("trainer_name", ""))
		if tn != "":
			nm = tn
	if typ == "MC_TYPE_RIVAL":
		if nm == "":
			nm = "BRENDAN" if str(sp.get("gender", "")) == "FEMALE" else "MAY"
	return nm.to_upper()

func _mc_desc_of(sp: Dictionary) -> String:
	return str(sp.get("desc", ""))

func _mc_key_for_rematch(ent: Dictionary) -> String:
	var rm := str(ent.get("rematch", "")).to_upper()
	if rm != "":
		return rm
	return str(ent.get("key", "")).to_upper()

func _mc_is_rematch_ready(ent: Dictionary) -> bool:
	var k1 := _mc_key_for_rematch(ent)
	if bool(_rematch_ready.get(k1, false)):
		return true
	var k2 := str(ent.get("key", "")).to_upper()
	return bool(_rematch_ready.get(k2, false))

func _mc_battles_of(ent: Dictionary) -> int:
	var k1 := str(ent.get("key", "")).to_upper()
	if _battles.has(k1):
		return int(_battles[k1])
	var k2 := _mc_key_for_rematch(ent)
	if _battles.has(k2):
		return int(_battles[k2])
	return 0

func _mc_current() -> Dictionary:
	if mc_idx >= 0 and mc_idx < mc_list.size():
		return mc_list[mc_idx]
	return {}

func _open_mc_page() -> void:
	_mc_build_list()
	mc_idx = clampi(mc_idx, 0, maxi(0, mc_list.size() - 1))
	mc_top = 0
	_mc_ensure_top()
	mc_mode = "list"
	mc_opt = 0
	mc_opt_t = 0
	mc_pic_x = -68.0
	mc_pic_target = 12.0
	page = "mc"
	page_t = 0
	_hdr_show_left("match_call", "", false)
	hdr_left_y = 0.0
	_hdr_hide_right()

func _mc_ensure_top() -> void:
	if mc_idx < mc_top:
		mc_top = mc_idx
	if mc_idx >= mc_top + 8:
		mc_top = mc_idx - 7
	if mc_top > maxi(0, mc_list.size() - 8):
		mc_top = maxi(0, mc_list.size() - 8)
	if mc_top < 0:
		mc_top = 0

func _mc_nearby(ent: Dictionary) -> bool:
	var k1 := str(ent.get("key", "")).to_upper()
	if bool(_nearby.get(k1, false)):
		return true
	if bool(_nearby.get(_mc_key_for_rematch(ent), false)):
		return true
	if _nearby.has("ALL") and bool(_nearby["ALL"]):
		return true
	# 若当前所在地点 == 该训练家所在地点，视为在附近
	if str(ent.get("mapsec", "")) == _cur_mapsec and _cur_mapsec != "MAPSEC_NONE" and _st.has("nearby"):
		pass
	return false

func _input_mc(k: int) -> void:
	if mc_mode == "call":
		if _is_b(k):
			mc_mode = "list"
			mc_call_t = 0
			return
		if _is_a(k):
			if mc_call_kind == "dots":
				mc_call_kind = "text"
				mc_call_t = 0
				mc_call_page = 0
				return
			# 翻页/关闭
			var pages := _mc_call_pages()
			if mc_call_page + 1 < pages.size():
				mc_call_page += 1
			else:
				mc_mode = "list"
				mc_call_t = 0
		return
	if mc_mode == "check":
		if _is_b(k):
			mc_mode = "list"
			mc_opt_t = 0
			return
		if k == KEY_UP:
			_mc_check_switch(-1)
		elif k == KEY_DOWN:
			_mc_check_switch(1)
		elif k == KEY_LEFT or k == KEY_RIGHT:
			_mc_check_switch(-1 if k == KEY_LEFT else 1)
		return
	if mc_mode == "options":
		var nopt := _mc_option_count()
		if k == KEY_UP:
			mc_opt = (mc_opt + nopt - 1) % nopt
			mc_opt_t = 0
		elif k == KEY_DOWN:
			mc_opt = (mc_opt + 1) % nopt
			mc_opt_t = 0
		elif _is_b(k):
			mc_mode = "list"
			mc_opt_t = 0
		elif _is_a(k):
			var opt_names := _mc_option_names()
			var pick := str(opt_names[mc_opt]) if mc_opt < opt_names.size() else "CANCEL"
			if pick == "CALL":
				_open_mc_call()
			elif pick == "CHECK":
				mc_mode = "check"
				mc_pic_x = -68.0
				mc_pic_target = 12.0
				_mc_start_check()
			else:
				mc_mode = "list"
				mc_opt_t = 0
		return
	# 列表模式
	if _is_b(k):
		_close_page_to_menu("match_call")
		return
	if mc_list.is_empty():
		return
	if k == KEY_UP:
		mc_idx = mc_idx - 1 if mc_idx > 0 else mc_list.size() - 1
		_mc_ensure_top()
		mc_opt_t = 0
	elif k == KEY_DOWN:
		mc_idx = mc_idx + 1 if mc_idx < mc_list.size() - 1 else 0
		_mc_ensure_top()
		mc_opt_t = 0
	elif k == KEY_LEFT:
		mc_idx = maxi(0, mc_idx - 8)
		_mc_ensure_top()
		mc_opt_t = 0
	elif k == KEY_RIGHT:
		mc_idx = mini(mc_list.size() - 1, mc_idx + 8)
		_mc_ensure_top()
		mc_opt_t = 0
	elif _is_a(k):
		_open_mc_options()

func _mc_option_names() -> Array:
	var ent := _mc_current()
	if bool(ent.get("check_page", false)):
		return ["CALL", "CHECK", "CANCEL"]
	return ["CALL", "CANCEL"]

func _mc_option_count() -> int:
	return _mc_option_names().size()

func _open_mc_options() -> void:
	mc_mode = "options"
	mc_opt = 0
	mc_opt_t = 0
	mc_ball_t = 0

func _mc_call_pages() -> Array:
	return mc_call_lines

func _open_mc_call() -> void:
	mc_mode = "call"
	mc_call_t = 0
	mc_opt_t = 0
	var ent := _mc_current()
	# 附近可再战训练家 → 提示当面交谈
	if _mc_nearby(ent):
		mc_call_kind = "nearby"
		mc_call_lines = ["That TRAINER is close by.\nTalk to the TRAINER in person!"]
		mc_call_page = 0
		return
	mc_call_kind = "dots"
	mc_call_t = 0
	mc_call_page = 0
	var txt := str(ent.get("call_text", ""))
	if txt == "":
		txt = ("%s: Hello, {PLAYER}!\nSee you around!" % str(ent.get("name", "TRAINER")))
	# 原版文本：\p 分页，\n/\l 换行；每页 2 行
	var pages: Array = []
	for raw_pg in txt.split("\\p"):
		var pgt := str(raw_pg).replace("\\l", "\n")
		var pg_lines: Array = []
		for raw_ln in pgt.split("\n"):
			var ln := _prep(str(raw_ln)).strip_edges()
			if ln != "":
				pg_lines.append(ln)
		if pg_lines.is_empty():
			continue
		var i := 0
		while i < pg_lines.size():
			var chunk: Array = []
			for j in range(2):
				if i + j < pg_lines.size():
					chunk.append(pg_lines[i + j])
			pages.append(chunk)
			i += 2
	if pages.is_empty():
		pages.append(["..."])
	mc_call_lines = pages

func _paginate_lines(lines: Array, per_page: int) -> Array:
	var pages: Array = []
	var i := 0
	while i < lines.size():
		var pg: Array = []
		for j in range(per_page):
			if i + j < lines.size():
				pg.append(str(lines[i + j]))
		pages.append(pg)
		i += per_page
	if pages.is_empty():
		pages.append([""])
	return pages

func _mc_start_check() -> void:
	pass

func _mc_check_switch(delta: int) -> void:
	if mc_list.is_empty():
		return
	var n := mc_list.size()
	var i := mc_idx
	for _try in range(n):
		i = (i + delta + n) % n
		if bool((mc_list[i] as Dictionary).get("check_page", false)):
			mc_idx = i
			_mc_ensure_top()
			mc_pic_x = -68.0
			mc_pic_target = 12.0
			return

func _tick_mc() -> void:
	mc_ball_t += 1
	if mc_mode == "call":
		mc_call_t += 1
		if mc_call_kind == "dots" and mc_call_t >= 36:
			mc_call_kind = "text"
			mc_call_t = 0
			mc_call_page = 0
	elif mc_mode == "check":
		mc_pic_x = move_toward(mc_pic_x, mc_pic_target, 8.0)
	else:
		mc_pic_x = move_toward(mc_pic_x, -68.0, 9.0)

func _draw_mc() -> void:
	_blit("mc_ui", Vector2.ZERO)
	_draw_headers()
	if mc_mode == "check":
		_draw_mc_check()
	elif mc_mode == "call":
		# 呼叫/近邻消息只叠加底部消息窗，背景保留列表 + 选项界面（原版呼叫时不再黑屏：FadeToBlackExceptPrimary
		# 仅用于进入 Match Call 时的淡入，进入后 POKENAV_FADE_FROM_BLACK 会把 UI 调色板恢复）
		_draw_mc_list_frame()
		_draw_mc_options()
		_draw_mc_call()
	else:
		_draw_mc_list_frame()
		if mc_mode == "options":
			_draw_mc_options()
		else:
			_draw_mc_info_box()
	_draw_help_bar()

func _draw_mc_list_frame_border() -> void:
	# 列表窗模板 (13,1,16x8) → 内容区 (104,8,128,128)；窗框 tile 铺在四周外扩一圈 (96,0,144,144)
	_draw_border_9slice("mc_window_list", Rect2(96, 0, 144, 144), Rect2(96, 0, 144, 144))

func _draw_mc_list_frame() -> void:
	# 右侧列表窗口边框与行
	# 列表窗内容区 (104,8,128,128) 填 list_window.pal[1] = 246,197,123；右边框列单独铺
	ow.draw_rect(Rect2(104, 8, 128, 128), MC_LIST_BG)
	_draw_mc_list_frame_border()
	if mc_list.is_empty():
		_draw_center(64, "No registered TRAINERS.", 168.0, true, C_TXT, C_SHD)
		return
	for r in range(8):
		var idx := mc_top + r
		if idx < 0 or idx >= mc_list.size():
			break
		var ent := mc_list[idx] as Dictionary
		var y := 8 + r * 16 + 1
		# BufferMatchCallNameAndDesc：职业清到 69px，训练家名清到 51px（左对齐续排）
		var desc := _clip(str(ent.get("desc", "")), 69.0, true)
		_draw_text(Vector2(112, y), desc, true, C_TXT, C_SHD)
		var nm := _clip(str(ent.get("name", "")), 51.0, true)
		_draw_text(Vector2(112 + 69, y), nm, true, C_TXT, C_SHD)
		# 再战精灵球图标：原版 tilemap 偏移 0x1D = 屏幕列 29 → x=232 (窗口右侧外边距)
		if _mc_is_rematch_ready(ent):
			var bt := _tex("mc_pokeball")
			if bt != null:
				var on := (int(mc_ball_t / 4) % 8) < 5
				ow.draw_texture_rect_region(bt, Rect2(232, 8 + r * 16, 8, 16), Rect2(0, 0 if on else 8, 8, 8))
	if mc_idx >= mc_top and mc_idx < mc_top + 8:
		_draw_list_right_arrow(8.0 + (mc_idx - mc_top) * 16.0)
	_draw_list_arrows(mc_top > 0, mc_top + 8 < mc_list.size(), 164.0)

func _draw_mc_loc_window() -> void:
	# 位置窗 sMatchCallLocationWindowTemplate (0,5,11x2) → (0,40,88,16)，底色 list_window.pal[1]
	var ent := _mc_current()
	ow.draw_rect(Rect2(0, 40, 88, 16), MC_LIST_BG)
	var mapsec := str(ent.get("mapsec", "MAPSEC_NONE"))
	var mname := _mapsec_name(mapsec) if mapsec != "" and mapsec != "MAPSEC_NONE" else "UNKNOWN"
	# 原版居中于 88px 宽，y=1 → 41
	_draw_center(41, _clip(mname, 92.0, true), 44.0, true, C_TXT, C_SHD)

func _draw_mc_info_box() -> void:
	_draw_mc_loc_window()
	# 信息窗 (0,9,11x8) → (0,72,88,64)
	ow.draw_rect(Rect2(0, 72, 88, 64), MC_LIST_BG)
	# 原版行 0 与行 2（y = top*16+1）
	_draw_text(Vector2(2, 73), "No. registered", true, C_TXT, C_SHD)
	var reg := str(mc_list.size())
	_draw_text(Vector2(86 - _tw(reg, true), 73), reg, true, C_TXT, C_SHD)
	_draw_text(Vector2(2, 105), "No. of battles", true, C_TXT, C_SHD)
	var nb := str(mini(_battles_total, 99999))
	_draw_text(Vector2(86 - _tw(nb, true), 105), nb, true, C_TXT, C_SHD)

func _draw_mc_options() -> void:
	_draw_mc_loc_window()
	# 选项显示于信息窗 (0,72,88,64) 内：x=16, y=i*16+1
	ow.draw_rect(Rect2(0, 72, 88, 64), MC_LIST_BG)
	var names := _mc_option_names()
	for i in range(names.size()):
		_draw_text(Vector2(16, 73 + i * 16), str(names[i]), true, C_TXT, C_SHD)
	# 游标 sprite：CreateSprite(4, 80)，y2=top*16，OAM 8x16 中心 (-4,-8) → 左上 (0, 72+top*16)
	var bob := absi((mc_opt_t % 8) - 4) / 2
	var ct := _tex("mc_cursor")
	if ct != null:
		ow.draw_texture(ct, Vector2(bob, 72 + mc_opt * 16))
	if mc_opt_t < 1000:
		mc_opt_t += 1

func _draw_mc_check() -> void:
	var ent := _mc_current()
	_draw_mc_loc_window()
	# 左侧训练家立绘：CreateSprite(44,104)，OAM 64x64 中心 (-32,-32) → 左上 (12,72)
	var fp := str(ent.get("front_pic", ""))
	if fp != "":
		var pt: Texture2D = ow._get_tex(FRONT_DIR + fp + ".png") as Texture2D
		if pt != null:
			ow.draw_texture(pt, Vector2(round(mc_pic_x), 72))
	# 右侧沿用列表窗 (13,1,16x8) → 内容区 (104,8,128,128)，底色 list_window.pal[1]
	ow.draw_rect(Rect2(104, 8, 128, 128), MC_LIST_BG)
	_draw_mc_list_frame_border()
	# 第 0 行红底（PIXEL_FILL(4) = 255,74,16）+ 职业/名字（x=8 → 112, y=1 → 9）
	ow.draw_rect(Rect2(104, 8, 128, 16), Color8(255, 74, 16))
	var desc := _clip(str(ent.get("desc", "")), 69.0, true)
	_draw_text(Vector2(112, 9), desc, true, C_WHITE, Color8(65, 8, 8))
	var nm := _clip(str(ent.get("name", "")), 51.0, true)
	_draw_text(Vector2(112 + 69, 9), nm, true, C_WHITE, Color8(65, 8, 8))
	# 字段标签：行 1/3/5 → y = 8 + row*16 + 1；文本行 2/4/6/7
	var shd2 := Color8(255, 74, 16)
	_draw_text(Vector2(106, 25), "STRATEGY", true, C_WHITE, shd2)
	_draw_text(Vector2(106, 41), _clip(str(ent.get("strategy", "")), 120.0, true), true, C_TXT, C_SHD)
	_draw_text(Vector2(106, 57), "TRAINER'S POKéMON", true, C_WHITE, shd2)
	_draw_text(Vector2(106, 73), _clip(str(ent.get("pokemon", "")), 120.0, true), true, C_TXT, C_SHD)
	_draw_text(Vector2(106, 89), "SELF-INTRODUCTION", true, C_WHITE, shd2)
	_draw_text(Vector2(106, 105), _clip(str(ent.get("intro1", "")), 120.0, true), true, C_TXT, C_SHD)
	_draw_text(Vector2(106, 121), _clip(str(ent.get("intro2", "")), 120.0, true), true, C_TXT, C_SHD)

func _draw_mc_call() -> void:
	var ent := _mc_current()
	if mc_call_kind == "nearby":
		# DrawMsgBoxForCloseByMsg：窗 (8,96,224,32)，底色 call_window.pal[1]=(246,255,255)
		ow.draw_rect(Rect2(8, 96, 224, 32), Color8(246, 255, 255))
		_draw_frame9("mc_window_user", Rect2(0, 88, 240, 48))
		# PrintTrainerIsCloseBy：x=0,y=1 FONT_NORMAL → 绝对 (8,97)
		_draw_lines(8, 97, _wrap(str(mc_call_lines[0]), 224.0, false), false, C_TXT, C_SHD, 16.0, 2)
		return
	# 呼叫中/呼叫文本窗 (8,96,224,32)，底色 (246,255,255)
	ow.draw_rect(Rect2(8, 96, 224, 32), Color8(246, 255, 255))
	_draw_border_9slice("mc_window_call", Rect2(0, 88, 240, 48), Rect2(0, 88, 240, 48))
	if mc_call_kind == "dots":
		# PrintCallingDots：x=32,y=1 → (40,97)；旋转 PokéNav 精灵 32x32 @ 中心(24,112) → 左上 (8,96)
		var dots := int(mc_call_t / 8) % 5 + 1
		var sd := ""
		for i in range(dots):
			sd += "·"
		_draw_text(Vector2(40, 97), sd, false, C_TXT, C_SHD)
		var nav := _tex("mc_nav_icon")
		if nav != null:
			var fidx := int(frame / 6) % 8
			ow.draw_texture_rect_region(nav, Rect2(8, 96, 32, 32), Rect2(0, fidx * 32, 32, 32))
	else:
		# PrintMatchCallMessage：x=32,y=1 → 绝对 (40,97)，行高 16
		var pages := _mc_call_pages()
		var pg_idx := clampi(mc_call_page, 0, maxi(0, pages.size() - 1))
		var lines: Array = pages[pg_idx] if pages.size() > 0 else []
		for li in range(mini(2, lines.size())):
			_draw_text(Vector2(40, 97 + li * 16), _clip(str(lines[li]), 192.0, false), false, C_TXT, C_SHD)
		if pages.size() > 1:
			_draw_text(Vector2(226, 112), "▶", false, C_RED, C_SHD)

func _draw_border_9slice(name: String, dst: Rect2, _src_rect: Rect2) -> void:
	# mc_window_*.png 为 64x8 的 8 个 8x8 边框砖块：4 角 + 4 边，中间透明
	var t := _tex(name)
	if t == null:
		return
	var s := 8.0
	var x0 := dst.position.x
	var y0 := dst.position.y
	var w := dst.size.x
	var h := dst.size.y
	var bx := x0 + w - s
	var by := y0 + h - s
	# 四角
	ow.draw_texture_rect_region(t, Rect2(x0, y0, s, s), Rect2(0, 0, s, s))
	ow.draw_texture_rect_region(t, Rect2(bx, y0, s, s), Rect2(s * 2, 0, s, s))
	ow.draw_texture_rect_region(t, Rect2(x0, by, s, s), Rect2(s * 5, 0, s, s))
	ow.draw_texture_rect_region(t, Rect2(bx, by, s, s), Rect2(s * 7, 0, s, s))
	# 边平铺
	var xx := x0 + s
	while xx < bx - 0.5:
		ow.draw_texture_rect_region(t, Rect2(xx, y0, s, s), Rect2(s, 0, s, s))
		ow.draw_texture_rect_region(t, Rect2(xx, by, s, s), Rect2(s * 6, 0, s, s))
		xx += s
	var yy := y0 + s
	while yy < by - 0.5:
		ow.draw_texture_rect_region(t, Rect2(x0, yy, s, s), Rect2(s * 3, 0, s, s))
		ow.draw_texture_rect_region(t, Rect2(bx, yy, s, s), Rect2(s * 4, 0, s, s))
		yy += s

# ---------------------------------------------------------------------------
# 页面切换 / 输入总入口 / tick / draw
# ---------------------------------------------------------------------------

func _draw_frame9(name: String, dst: Rect2) -> void:
	# 3x3 九宫格窗框（mc_window_user.png 24x24：四角 8x8 + 四边平铺 8x8 + 中心白，中心由底色填充）
	var t := _tex(name)
	if t == null:
		return
	var s := 8.0
	var x0 := dst.position.x
	var y0 := dst.position.y
	var bx := x0 + dst.size.x - s
	var by := y0 + dst.size.y - s
	ow.draw_texture_rect_region(t, Rect2(x0, y0, s, s), Rect2(0, 0, s, s))
	ow.draw_texture_rect_region(t, Rect2(bx, y0, s, s), Rect2(16, 0, s, s))
	ow.draw_texture_rect_region(t, Rect2(x0, by, s, s), Rect2(0, 16, s, s))
	ow.draw_texture_rect_region(t, Rect2(bx, by, s, s), Rect2(16, 16, s, s))
	var xx := x0 + s
	while xx < bx - 0.5:
		ow.draw_texture_rect_region(t, Rect2(xx, y0, s, s), Rect2(8, 0, s, s))
		ow.draw_texture_rect_region(t, Rect2(xx, by, s, s), Rect2(8, 16, s, s))
		xx += s
	var yy := y0 + s
	while yy < by - 0.5:
		ow.draw_texture_rect_region(t, Rect2(x0, yy, s, s), Rect2(0, 8, s, s))
		ow.draw_texture_rect_region(t, Rect2(bx, yy, s, s), Rect2(16, 8, s, s))
		yy += s


func _close_page_to_menu(cursor_key: String) -> void:
	page = "menu"
	page_t = 0
	_hdr_hide_right()
	if cursor_key == "match_call":
		menu_type = 0
		menu_items = _option_list_for(0)
		menu_cursor = maxi(0, menu_items.find("match_call"))
		menu_y0 = 42
		menu_dy = 20
	else:
		menu_type = 0
		menu_items = _option_list_for(0)
		menu_cursor = maxi(0, menu_items.find(cursor_key))
		menu_y0 = 42
		menu_dy = 20
	opt_x.clear()
	opt_tx.clear()
	opt_anim_t.clear()
	opt_anim_dur.clear()
	opt_anim_from.clear()
	for i in range(menu_items.size()):
		var ex := _option_cur_x(i)
		opt_x.append(float(ex))
		opt_tx.append(float(ex))
		opt_anim_t.append(0)
		opt_anim_dur.append(1)
		opt_anim_from.append(float(ex))
	desc_override = ""
	desc_flash = 0
	hdr_left_key = "main_menu"
	hdr_left_sub = ""
	hdr_sub_visible = false
	_hdr_show_left("main_menu", "", false)
	hdr_left_y = 0.0

func handle_key(keycode: int) -> void:
	if not opened:
		return
	if keycode == KEY_ESCAPE:
		match page:
			"menu":
				if menu_type == 2:
					_switch_menu(1)
				elif menu_type == 1:
					_switch_menu(0)
				else:
					close()
			"map":
				if map_zoomed:
					_map_zoom_out()
				else:
					_close_page_to_menu("hoenn_map")
			"cond":
				if cond_marks_open:
					cond_marks_open = false
				elif cond_from_results:
					_cond_back_to_results()
				else:
					_close_page_to_menu("condition")
			"cond_results":
				_switch_menu(2)
			"rib_list":
				_close_page_to_menu("ribbons")
			"rib_summary":
				if rib_show_big:
					rib_show_big = false
				else:
					page = "rib_list"
			"mc":
				if mc_mode == "call":
					mc_mode = "list"
				elif mc_mode == "check":
					mc_mode = "list"
				elif mc_mode == "options":
					mc_mode = "list"
				else:
					_close_page_to_menu("match_call")
		return
	match page:
		"menu":
			_input_menu(keycode)
		"map":
			_input_map(keycode)
		"cond":
			_input_cond_graph(keycode)
		"cond_results":
			_input_cond_results(keycode)
		"rib_list":
			_input_rib_list(keycode)
		"rib_summary":
			_input_rib_summary(keycode)
		"mc":
			_input_mc(keycode)

func tick() -> void:
	if not opened:
		return
	frame += 1
	page_t += 1
	_tick_anim_arr()
	_tick_headers()
	if desc_flash > 0:
		desc_flash -= 1
	match page:
		"menu":
			pass
		"map":
			_tick_map()
		"cond":
			_tick_cond()
		"cond_results":
			pass
		"rib_list":
			pass
		"rib_summary":
			rib_mon_x = move_toward(rib_mon_x, rib_mon_target, 8.0)
			if rib_show_big:
				rib_big_t += 1
		"mc":
			_tick_mc()

func draw() -> void:
	if not opened:
		return
	match page:
		"menu":
			_draw_menu()
		"map":
			_draw_map()
			_draw_headers()
			_draw_help_bar()
		"cond":
			_draw_cond_graph()
			_draw_headers()
			_draw_help_bar()
		"cond_results":
			_draw_cond_results()
			_draw_headers()
			_draw_help_bar()
		"rib_list":
			_draw_rib_list()
			_draw_headers()
			_draw_help_bar()
		"rib_summary":
			_draw_rib_summary()
			_draw_headers()
			_draw_help_bar()
		"mc":
			_draw_mc()

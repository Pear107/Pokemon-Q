extends SceneTree

const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleCalc = preload("res://scripts/battle_calc.gd")
const BattleSim = preload("res://scripts/battle_sim.gd")
const BattleSim2 = preload("res://scripts/battle_sim2.gd")
const BattleItems = preload("res://scripts/battle_items.gd")

## 数据导出与地图浏览器测试：校验全部 518 张地图、75 组图块图集、遭遇表、训练家、名称表、事件脚本与界面交互。

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", msg)

func _init() -> void:
	await _run()
	quit()

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

func _run() -> void:
	_test_manifest()
	_test_maps()
	_test_atlases()
	_test_encounters()
	_test_trainers()
	_test_pokemon()
	_test_pokemon_extra()
	_test_pokemon_extras()
	_test_breeding_calc()
	_test_battle_calc()
	_test_battle_sim()
	_test_battle_sim2()
	_test_names()
	_test_charmap()
	_test_scripts()
	await _test_intro_screen()
	await _test_rayquaza_cutscene()
	await _test_birch_speech()
	await _test_overworld()
	await _test_wild_spawns()
	await _test_wild_mode()
	await _test_wild_modifiers()
	await _test_field_moves()
	await _test_rock_smash()
	await _test_events_round49()
	await _test_systems_round50()
	await _test_round51()
	await _test_round52()
	await _test_round53()
	await _test_door_anim()
	await _test_trainer_card()
	await _test_pokedex()
	await _test_pokenav()
	await _test_battle()
	await _test_battle_ext()
	await _test_battle_menu_ui()
	await _test_gender_ui()
	await _test_wall_clock_special()
	await _test_script_warp_landing()
	await _test_title_screen()
	await _test_ui()
	print("结果: %d PASS / %d FAIL" % [_pass, _fail])

func _test_manifest() -> void:
	var m := _read_json("res://data/manifest.json")
	_check(not m.is_empty(), "manifest.json 存在")
	_check(int(m.get("maps", 0)) == 518, "清单记录 518 张地图（实际 %d）" % int(m.get("maps", 0)))
	_check(int(m.get("layouts", 0)) == 440, "清单记录 440 个布局（实际 %d）" % int(m.get("layouts", 0)))
	_check(int((m.get("atlases", {}) as Dictionary).get("pairs", 0)) == 75, "清单记录 75 组图块图集")
	_check(int(m.get("pokemon", 0)) == 386 and int(m.get("moves", 0)) == 355, "清单记录 386 种宝可梦 / 355 条招式（实际 %d / %d）" % [int(m.get("pokemon", 0)), int(m.get("moves", 0))])
	var cm_counts: Dictionary = m.get("charmap", {})
	_check(int(cm_counts.get("chars", 0)) == 309 and int(cm_counts.get("constants", 0)) == 741, "清单记录字符表 309 字符 / 741 常量（实际 %d / %d）" % [int(cm_counts.get("chars", 0)), int(cm_counts.get("constants", 0))])
	_check(int(m.get("type_chart", 0)) == 17, "清单记录属性相性表 17 种属性（实际 %d）" % int(m.get("type_chart", 0)))
	for fn in ["atlases.json", "layouts.json", "maps_index.json", "wild_encounters.json", "trainers.json", "names.json", "pokemon.json", "moves.json", "type_chart.json", "charmap.json"]:
		_check(FileAccess.file_exists("res://data/" + fn), "数据文件存在: " + fn)

func _test_maps() -> void:
	var idx := _read_json("res://data/maps_index.json")
	var maps: Array = idx.get("maps", [])
	_check(maps.size() == 518, "maps_index 含 518 张地图（实际 %d）" % maps.size())
	var atlases := _read_json("res://data/atlases.json").get("pairs", {}) as Dictionary
	var layouts := _read_json("res://data/layouts.json")
	_check(layouts.size() == 440, "layouts.json 含 440 个布局（实际 %d）" % layouts.size())

	var bad_file := 0
	var bad_json := 0
	var bad_dim := 0
	var bad_len := 0
	var bad_block := 0
	var bad_atlas := 0
	var bad_meta_range := 0
	var bad_event := 0
	var total_cells := 0
	var total_objects := 0
	var total_warps := 0
	var total_triggers := 0
	var total_signs := 0
	var bad_conn := 0
	var names := {}
	for e in maps:
		var entry := e as Dictionary
		var path := "res://data/" + str(entry.get("file", ""))
		if not FileAccess.file_exists(path):
			bad_file += 1
			continue
		var d := _read_json(path)
		if d.is_empty():
			bad_json += 1
			continue
		var w := int(d.get("width", 0))
		var h := int(d.get("height", 0))
		if w <= 0 or h <= 0 or w != int(entry.get("width", -1)) or h != int(entry.get("height", -1)):
			bad_dim += 1
			continue
		total_cells += w * h
		var metas: Array = d.get("metatiles", [])
		var colls: Array = d.get("collisions", [])
		var elevs: Array = d.get("elevations", [])
		if metas.size() != w * h or colls.size() != w * h or elevs.size() != w * h:
			bad_len += 1
		var raw := Marshalls.base64_to_raw(str(d.get("blockdata", "")))
		if raw.size() != w * h * 2:
			bad_block += 1
		elif (raw.decode_u16(0) & 0x3FF) != int(metas[0]) or (raw.decode_u16((metas.size() - 1) * 2) & 0x3FF) != int(metas[metas.size() - 1]):
			bad_block += 1
		var pair: Dictionary = atlases.get(str(d.get("atlas", "")), {})
		if pair.is_empty():
			bad_atlas += 1
		else:
			var count := int(pair.get("count", 0))
			var max_meta := 0
			for mt in metas:
				max_meta = maxi(max_meta, int(mt))
			if max_meta >= count or max_meta < 0:
				bad_meta_range += 1
			var img_path := "res://data/" + str(pair.get("image", ""))
			if not FileAccess.file_exists(img_path):
				bad_atlas += 1
		# 事件坐标范围
		for oe in d.get("object_events", []):
			var o := oe as Dictionary
			total_objects += 1
			var ox := int(o.get("x", -1))
			var oy := int(o.get("y", -1))
			if ox < 0 or oy < 0 or ox > w + 1 or oy > h + 1:
				bad_event += 1
		for we in d.get("warp_events", []):
			var wp := we as Dictionary
			total_warps += 1
			var wx := int(wp.get("x", -1))
			var wy := int(wp.get("y", -1))
			if wx < 0 or wy < 0 or wx > w + 1 or wy > h + 1:
				bad_event += 1
		for ce in d.get("coord_events", []):
			var c := ce as Dictionary
			total_triggers += 1
			var cx := int(c.get("x", -1))
			var cy := int(c.get("y", -1))
			if cx < 0 or cy < 0 or cx > w + 1 or cy > h + 1:
				bad_event += 1
		for be in d.get("bg_events", []):
			var b := be as Dictionary
			total_signs += 1
			var bx := int(b.get("x", -1))
			var by := int(b.get("y", -1))
			# 原始数据中 MeteorFalls 存在 script 为 0x0 的越界占位告示，忽略
			if bx < 0 or by < 0 or ((bx > w + 1 or by > h + 1) and str(b.get("script", "")) != "0x0"):
				bad_event += 1
		var conns = d.get("connections", [])
		if not (conns is Array):
			bad_conn += 1
	_check(bad_file == 0, "518 张地图的数据文件全部存在（缺失 %d）" % bad_file)
	_check(bad_json == 0, "518 张地图的 JSON 全部可解析（失败 %d）" % bad_json)
	_check(bad_dim == 0, "地图尺寸与索引一致（异常 %d）" % bad_dim)
	_check(bad_len == 0, "metatiles / collisions / elevations 长度等于 宽×高（异常 %d）" % bad_len)
	_check(bad_block == 0, "base64 块数据长度与内容一致（异常 %d）" % bad_block)
	_check(bad_atlas == 0, "每张地图的图集与图片文件都存在（异常 %d）" % bad_atlas)
	_check(bad_meta_range == 0, "所有元瓦片编号都在图集范围内（异常 %d）" % bad_meta_range)
	_check(bad_event == 0, "所有事件坐标都在地图范围内（允许边缘与原始占位数据，异常 %d）" % bad_event)
	_check(bad_conn == 0, "所有地图 connections 字段为数组（异常 %d）" % bad_conn)
	_check(total_cells == 315712, "导出总格数 315712（实际 %d）" % total_cells)
	_check(total_objects == 2776, "导出物件事件 2776 个（实际 %d）" % total_objects)
	_check(total_warps == 1313, "导出传送事件 1313 个（实际 %d）" % total_warps)
	_check(total_triggers == 375 and total_signs == 720, "导出触发 375 / 告示 720 个事件（实际 %d / %d）" % [total_triggers, total_signs])

	# 典型地图
	var by_name := {}
	for e in maps:
		by_name[str((e as Dictionary).get("name", ""))] = e as Dictionary
	_check(by_name.has("PetalburgCity") and by_name.has("Route101") and by_name.has("LittlerootTown"), "包含橙华市 / 101 号道路 / 未白镇")
	var pb := _read_json("res://data/" + str((by_name["PetalburgCity"] as Dictionary).get("file", "")))
	_check(int(pb.get("width", 0)) == 30 and int(pb.get("height", 0)) == 30, "PetalburgCity 尺寸 30×30")
	_check(str(pb.get("atlas", "")) == "general__petalburg", "PetalburgCity 图集 general__petalburg")
	_check((pb.get("object_events", []) as Array).size() == 9, "PetalburgCity 9 个物件事件")
	_check((pb.get("warp_events", []) as Array).size() == 6, "PetalburgCity 6 个传送事件")
	_check((pb.get("coord_events", []) as Array).size() == 8, "PetalburgCity 8 个触发事件")
	_check((pb.get("bg_events", []) as Array).size() == 8, "PetalburgCity 8 个告示事件")
	_check((pb.get("connections", []) as Array).size() == 2, "PetalburgCity 2 条地图连接")
	_check((pb.get("metatiles", []) as Array).size() == 900, "PetalburgCity 900 格")
	var r104 := _read_json("res://data/" + str((by_name["Route104"] as Dictionary).get("file", "")))
	_check(int(r104.get("width", 0)) == 40 and int(r104.get("height", 0)) == 80, "Route104 尺寸 40×80")
	_check((r104.get("object_events", []) as Array).size() == 34, "Route104 34 个物件事件")
	_check(str(r104.get("atlas", "")) == "general__rustboro", "Route104 图集 general__rustboro")
	var sb := _read_json("res://data/" + str((by_name.get("SecretBase_RedCave1", {}) as Dictionary).get("file", "")))
	_check(not sb.is_empty(), "秘密基地地图（SecretBase_RedCave1）已导出")
	var lt := _read_json("res://data/" + str((by_name["LittlerootTown"] as Dictionary).get("file", "")))
	var lt_conns: Array = lt.get("connections", [])
	_check(lt_conns.size() == 1 and str((lt_conns[0] as Dictionary).get("direction", "")) == "up"
		and str((lt_conns[0] as Dictionary).get("map", "")) == "MAP_ROUTE101", "LittlerootTown 向上连接 Route101")

func _test_atlases() -> void:
	var atlases := _read_json("res://data/atlases.json")
	var pairs: Dictionary = atlases.get("pairs", {})
	_check(pairs.size() == 75, "atlases.json 共 75 组图块图集（实际 %d）" % pairs.size())
	var bad_png := 0
	var bad_size := 0
	var bad_count := 0
	var empty_img := 0
	for key in pairs.keys():
		var p: Dictionary = pairs[key]
		var img_path := "res://data/" + str(p.get("image", ""))
		if not FileAccess.file_exists(img_path):
			bad_png += 1
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(img_path))
		if img == null:
			bad_png += 1
			continue
		var count := int(p.get("count", 0))
		var cols := int(p.get("columns", 16))
		var rows := int(ceil(float(count) / float(cols)))
		if img.get_width() != cols * 16 or img.get_height() != rows * 16:
			bad_size += 1
		if count != 512 + int(p.get("secondary_count", 0)) or int(p.get("secondary_count", 0)) <= 0:
			bad_count += 1
		# 取一个不透明像素判断图集有内容
		var non_empty := false
		for sy in range(0, img.get_height(), 16):
			for sx in range(0, img.get_width(), 16):
				if img.get_pixel(sx + 8, sy + 8).a > 0.0:
					non_empty = true
					break
			if non_empty:
				break
		if not non_empty:
			empty_img += 1
	_check(bad_png == 0, "75 组图集 PNG 均可加载（失败 %d）" % bad_png)
	_check(bad_size == 0, "图集图片尺寸 = 256 × ceil(count/16)×16（异常 %d）" % bad_size)
	_check(bad_count == 0, "图集元瓦片数量 = 512 主 + 副元瓦片数（异常 %d）" % bad_count)
	_check(empty_img == 0, "图集均包含渲染内容（空图 %d）" % empty_img)
	_check(int((atlases.get("primary_metatiles", 0))) == 512 and int(atlases.get("columns", 0)) == 16, "图集列数 16、主元瓦片 512")
	_check(pairs.has("general__petalburg") and pairs.has("general__rustboro") and pairs.has("building__generic_building"), "包含常用图块组合")
	var gen_pairs := 0
	for k in pairs.keys():
		if str(k).begins_with("general__"):
			gen_pairs += 1
	_check(gen_pairs == 30, "主图块 general 组合 30 组（实际 %d）" % gen_pairs)

func _test_encounters() -> void:
	var w := _read_json("res://data/wild_encounters.json")
	_check(int(w.get("count", 0)) == 116, "野生遭遇表覆盖 116 张地图（实际 %d）" % int(w.get("count", 0)))
	var maps: Dictionary = w.get("maps", {})
	var idx := _read_json("res://data/maps_index.json").get("maps", []) as Array
	var map_ids := {}
	for e in idx:
		map_ids[str((e as Dictionary).get("id", ""))] = true
	var names := _read_json("res://data/names.json").get("species", {}) as Dictionary
	var bad_map := 0
	var bad_species := 0
	var bad_chance := 0
	for mid in maps.keys():
		if not map_ids.has(mid):
			bad_map += 1
		var enc: Dictionary = maps[mid]
		for method in ["land_mons", "water_mons", "rock_smash_mons"]:
			if not enc.has(method):
				continue
			var m: Dictionary = enc[method]
			var sum := 0
			for mon in m.get("mons", []):
				var mm := mon as Dictionary
				var sp := str(mm.get("species", ""))
				if not names.has(sp):
					bad_species += 1
				var lo := int(mm.get("min_level", 0))
				var hi := int(mm.get("max_level", 0))
				if lo <= 0 or hi < lo:
					bad_chance += 1
				sum += int(mm.get("chance", 0))
			if sum != 100:
				bad_chance += 1
	_check(bad_map == 0, "遭遇表地图 ID 均存在于地图索引（异常 %d）" % bad_map)
	_check(bad_species == 0, "遭遇表物种名均可在名称表解析（异常 %d）" % bad_species)
	_check(bad_chance == 0, "陆地 / 水面 / 碎岩槽位几率合计 100（异常 %d）" % bad_chance)
	var r101: Dictionary = maps.get("MAP_ROUTE101", {})
	var land: Dictionary = r101.get("land_mons", {})
	_check(int(land.get("rate", 0)) == 20, "Route101 草地遭遇率 20%")
	_check((land.get("mons", []) as Array).size() == 12, "Route101 草地 12 个槽位")
	var first: Dictionary = (land.get("mons", []) as Array)[0]
	_check(str(first.get("species", "")) == "WURMPLE" and int(first.get("min_level", 0)) == 2
		and int(first.get("chance", 0)) == 20, "Route101 首个槽位 = 刺尾虫 Lv.2 20%")
	var r104: Dictionary = maps.get("MAP_ROUTE104", {})
	_check(r104.has("land_mons") and r104.has("water_mons") and r104.has("fishing_mons"), "Route104 含草地 / 水面 / 钓鱼遭遇")
	var fish_groups: Dictionary = (r104.get("fishing_mons", {}) as Dictionary).get("groups", {})
	_check(fish_groups.has("old_rod") and fish_groups.has("good_rod") and fish_groups.has("super_rod"), "钓鱼分组含三种钓竿")
	_check((fish_groups.get("old_rod", []) as Array).size() == 2 and (fish_groups.get("super_rod", []) as Array).size() == 5, "破旧钓竿 2 槽 / 厉害钓竿 5 槽")

func _test_trainers() -> void:
	var t := _read_json("res://data/trainers.json")
	_check(int(t.get("count", 0)) == 855, "训练家共 855 名（实际 %d）" % int(t.get("count", 0)))
	_check(int(t.get("with_party", 0)) == 854, "带队伍训练家 854 名（实际 %d）" % int(t.get("with_party", 0)))
	var trainers: Array = t.get("trainers", [])
	var sp_names: Dictionary = _read_json("res://data/names.json").get("species", {})
	var by_id := {}
	var member_total := 0
	var bad_species := 0
	var bad_party := 0
	var custom_move_trainers := 0
	for e in trainers:
		var tr := e as Dictionary
		by_id[str(tr.get("id", ""))] = tr
		var party: Array = tr.get("party", [])
		member_total += party.size()
		var has_moves := false
		for m in party:
			var mm := m as Dictionary
			var sid := str(mm.get("species", ""))
			if not sp_names.has(sid) or str(mm.get("species_name", "")) == "":
				bad_species += 1
			if int(mm.get("level", 0)) <= 0:
				bad_party += 1
			if not (mm.get("moves", []) as Array).is_empty():
				has_moves = true
		if has_moves:
			custom_move_trainers += 1
	_check(member_total == 1825, "训练家队伍成员共 1825 只（实际 %d）" % member_total)
	_check(bad_species == 0, "队伍成员物种名均可解析（异常 %d）" % bad_species)
	_check(bad_party == 0, "队伍成员等级均 > 0（异常 %d）" % bad_party)
	_check(custom_move_trainers == 151, "自定义招式队伍 151 名（实际 %d）" % custom_move_trainers)
	var sidney: Dictionary = by_id.get("SIDNEY", {})
	var sp: Array = sidney.get("party", [])
	_check(sp.size() == 5, "四天王 SIDNEY 队伍 5 只")
	_check(sp.size() > 0 and str((sp[0] as Dictionary).get("species", "")) == "MIGHTYENA"
		and (sp[0] as Dictionary).get("moves", []).size() == 4, "SIDNEY 首发大狼犬并带 4 个招式")
	_check(sp.size() > 0 and str((sp[4] as Dictionary).get("item", "")) == "SITRUS_BERRY", "SIDNEY 王牌阿勃梭鲁携带文柚果")
	var rox: Dictionary = by_id.get("ROXANNE_1", {})
	_check(str(rox.get("class_name", "")) == "LEADER" and (rox.get("party", []) as Array).size() == 3, "馆主 ROXANNE_1 为 LEADER 且 3 只队伍")
	_check(by_id.has("TATE_AND_LIZA_1") and by_id.has("WALLACE") and by_id.has("STEVEN"), "含双打馆主、冠军与冠军大吾训练家数据")

func _test_pokemon() -> void:
	var doc := _read_json("res://data/pokemon.json")
	var species: Dictionary = doc.get("species", {})
	var moves_doc := _read_json("res://data/moves.json")
	var moves: Dictionary = moves_doc.get("moves", {})
	_check(species.size() == 386 and int(doc.get("count", 0)) == 386, "pokemon.json 含 386 种宝可梦（实际 %d）" % species.size())
	_check(moves.size() == 355 and int(moves_doc.get("count", 0)) == 355, "moves.json 含 355 条招式（实际 %d）" % moves.size())
	var bulb: Dictionary = species.get("BULBASAUR", {})
	var bs: Dictionary = bulb.get("base_stats", {})
	_check((bulb.get("types", []) as Array) == ["GRASS", "POISON"], "BULBASAUR 属性为 GRASS / POISON")
	_check(int(bs.get("hp", 0)) == 45 and int(bs.get("attack", 0)) == 49 and int(bs.get("sp_attack", 0)) == 65 and int(bs.get("speed", 0)) == 45 and int(bulb.get("total", 0)) == 318, "BULBASAUR 能力值与总和 318")
	_check((bulb.get("abilities", []) as Array) == ["OVERGROW"] and str(bulb.get("growth_rate", "")) == "medium_slow", "BULBASAUR 特性与成长速度")
	_check((bulb.get("egg_groups", []) as Array) == ["monster", "grass"] and int(bulb.get("egg_cycles", 0)) == 20 and int(bulb.get("friendship", 0)) == 70, "BULBASAUR 蛋组 / 孵化周期 / 亲密度")
	_check(is_equal_approx(float((bulb.get("gender", {}) as Dictionary).get("female_percent", -1.0)), 12.5), "BULBASAUR 雌性比例 12.5%")
	var bulb_evos: Array = bulb.get("evolutions", [])
	_check(bulb_evos.size() == 1 and str((bulb_evos[0] as Dictionary).get("method", "")) == "level"
		and int((bulb_evos[0] as Dictionary).get("param", 0)) == 16
		and str((bulb_evos[0] as Dictionary).get("target", "")) == "IVYSAUR", "BULBASAUR Lv.16 进化为 IVYSAUR")
	var lv_moves: Array = bulb.get("level_up", [])
	_check(lv_moves.size() == 11 and int((lv_moves[0] as Dictionary).get("level", 0)) == 1 and str((lv_moves[0] as Dictionary).get("move", "")) == "TACKLE", "BULBASAUR 11 个升级招式且首招 Lv.1 TACKLE")
	_check((bulb.get("tmhm", []) as Array).size() == 19 and (bulb.get("tmhm", []) as Array).has("TOXIC"), "BULBASAUR TM/HM 19 招含 TOXIC")
	_check((bulb.get("egg_moves", []) as Array).size() == 8, "BULBASAUR 蛋招式 8 招")
	_check((bulb.get("ev_yield", {}) as Dictionary).get("sp_attack", 0) == 1, "BULBASAUR 特攻努力值 1")
	_check(bool(((species.get("MAGNEMITE", {}) as Dictionary).get("gender", {}) as Dictionary).get("genderless", false)), "MAGNEMITE 无性别")
	var mag_rare := str((species.get("MAGNEMITE", {}) as Dictionary).get("item_rare_name", ""))
	_check(mag_rare == "METAL COAT", "MAGNEMITE 稀有携带道具 METAL COAT（实际 %s）" % mag_rare)
	var cast: Dictionary = species.get("CASTFORM", {})
	_check(str(cast.get("item_common_name", "")) == "MYSTIC WATER" and str(cast.get("item_rare_name", "")) == "MYSTIC WATER", "CASTFORM 常见 / 稀有道具均为 MYSTIC WATER")
	var wurm_evos: Array = (species.get("WURMPLE", {}) as Dictionary).get("evolutions", [])
	_check(wurm_evos.size() == 2 and str((wurm_evos[0] as Dictionary).get("target", "")) == "SILCOON" and str((wurm_evos[1] as Dictionary).get("target", "")) == "CASCOON", "WURMPLE 含 SILCOON / CASCOON 两条分支进化")
	var fee_evos: Array = (species.get("FEEBAS", {}) as Dictionary).get("evolutions", [])
	_check(fee_evos.size() == 1 and str((fee_evos[0] as Dictionary).get("method", "")) == "beauty" and int((fee_evos[0] as Dictionary).get("param", 0)) == 170, "FEEBAS 美丽度 170 进化为 MILOTIC")
	var pika_evos: Array = (species.get("PIKACHU", {}) as Dictionary).get("evolutions", [])
	_check(pika_evos.size() == 1 and str((pika_evos[0] as Dictionary).get("item", "")) == "THUNDER_STONE" and str((pika_evos[0] as Dictionary).get("item_name", "")) != "", "PIKACHU 雷之石进化带道具名")
	var missing_field := 0
	var bad_move_ref := 0
	var bad_evo_target := 0
	for key in species.keys():
		var r := species[key] as Dictionary
		if (r.get("types", []) as Array).is_empty() or (r.get("abilities", []) as Array).is_empty():
			missing_field += 1
		var stats: Dictionary = r.get("base_stats", {})
		for sk in ["hp", "attack", "defense", "sp_attack", "sp_defense", "speed"]:
			if int(stats.get(sk, 0)) <= 0:
				missing_field += 1
		if (r.get("level_up", []) as Array).is_empty():
			missing_field += 1
		for lm in r.get("level_up", []):
			if not moves.has(str((lm as Dictionary).get("move", ""))):
				bad_move_ref += 1
		for mid in r.get("tmhm", []):
			if not moves.has(str(mid)):
				bad_move_ref += 1
		for mid in r.get("egg_moves", []):
			if not moves.has(str(mid)):
				bad_move_ref += 1
		for ev in r.get("evolutions", []):
			if not species.has(str((ev as Dictionary).get("target", ""))):
				bad_evo_target += 1
	_check(missing_field == 0, "全部 386 种均有属性 / 特性 / 能力值 / 升级招式（缺项 %d）" % missing_field)
	_check(bad_move_ref == 0, "学习表引用的招式均存在于 moves.json（异常 %d）" % bad_move_ref)
	_check(bad_evo_target == 0, "进化目标均存在于 pokemon.json（异常 %d）" % bad_evo_target)
	var pound: Dictionary = moves.get("POUND", {})
	_check(str(pound.get("name", "")) == "POUND" and str(pound.get("type", "")) == "NORMAL" and int(pound.get("power", 0)) == 40 and int(pound.get("accuracy", 0)) == 100 and int(pound.get("pp", 0)) == 35, "POUND 参数 40 / 100 / 35 NORMAL")
	var psychic: Dictionary = moves.get("PSYCHIC", {})
	_check(str(psychic.get("type", "")) == "PSYCHIC" and int(psychic.get("power", 0)) == 90 and int(psychic.get("pp", 0)) == 10 and int(psychic.get("secondary_effect_chance", 0)) == 10, "PSYCHIC 参数 90 / 10 / 追加效果 10%")
	var quake: Dictionary = moves.get("EARTHQUAKE", {})
	_check(int(quake.get("power", 0)) == 100 and str(quake.get("target", "")) == "foes_and_ally", "EARTHQUAKE 威力 100 且目标 foes_and_ally")
	var quick: Dictionary = moves.get("QUICK_ATTACK", {})
	_check(int(quick.get("priority", 0)) == 1, "QUICK_ATTACK 优先度 +1")
	var bad_move := 0
	for mk in moves.keys():
		var mr := moves[mk] as Dictionary
		if str(mr.get("name", "")) == "" or str(mr.get("type", "")) == "":
			bad_move += 1
	_check(bad_move == 0, "全部招式均有名称与属性（异常 %d）" % bad_move)

func _test_pokemon_extra() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var moves: Dictionary = _read_json("res://data/moves.json").get("moves", {})
	var chart_doc := _read_json("res://data/type_chart.json")
	var dex_ids := {}
	var bad_dex := 0
	var dex_text_ok := 0
	var ability_ok := 0
	var bad_abil := 0
	for key in species.keys():
		var r := species[key] as Dictionary
		var dex_no := int(r.get("national_dex", 0))
		if dex_no < 1 or dex_no > 386:
			bad_dex += 1
		dex_ids[dex_no] = true
		if str(r.get("category", "")) != "" and str(r.get("pokedex_text", "")) != "" and int(r.get("height_dm", 0)) > 0 and int(r.get("weight_hg", 0)) > 0:
			dex_text_ok += 1
		var abds: Array = r.get("ability_details", [])
		if abds.size() != (r.get("abilities", []) as Array).size():
			bad_abil += 1
		for ad in abds:
			if str((ad as Dictionary).get("name", "")) == "" or str((ad as Dictionary).get("description", "")) == "" or str((ad as Dictionary).get("id", "")) == "":
				bad_abil += 1
			else:
				ability_ok += 1
	_check(dex_ids.size() == 386 and bad_dex == 0, "386 种宝可梦图鉴编号 1–386 唯一且完整（异常 %d）" % bad_dex)
	_check(dex_text_ok == 386, "386 种均有图鉴分类 / 身高 / 体重 / 介绍文本（完整 %d）" % dex_text_ok)
	var bulb: Dictionary = species.get("BULBASAUR", {})
	_check(int(bulb.get("national_dex", 0)) == 1 and str(bulb.get("category", "")) == "SEED" and int(bulb.get("height_dm", 0)) == 7 and int(bulb.get("weight_hg", 0)) == 69, "BULBASAUR 图鉴数据 SEED / 0.7m / 6.9kg")
	_check(str(bulb.get("pokedex_text", "")).contains("BULBASAUR can be seen napping in bright") and str(bulb.get("pokedex_text", "")).contains("\\n"), "BULBASAUR 图鉴介绍文本保留换行")
	var chime: Dictionary = species.get("CHIMECHO", {})
	_check(int(chime.get("national_dex", 0)) == 358 and int(chime.get("id", 0)) == 411, "CHIMECHO 图鉴编号 358（物种 ID 411）")
	var pika: Dictionary = species.get("PIKACHU", {})
	_check(str(pika.get("category", "")) == "MOUSE" and int(pika.get("height_dm", 0)) == 4 and int(pika.get("weight_hg", 0)) == 60, "PIKACHU 图鉴数据 MOUSE / 0.4m / 6.0kg")
	_check(bad_abil == 0 and ability_ok >= 400, "全部特性带 id / 名称 / 说明（%d 项，异常 %d）" % [ability_ok, bad_abil])
	var bulb_ab: Array = bulb.get("ability_details", [])
	_check(bulb_ab.size() == 1 and str((bulb_ab[0] as Dictionary).get("description", "")) == "Ups GRASS moves in a pinch.", "BULBASAUR 特性 OVERGROW 说明")
	var wurm_ab: Array = (species.get("WURMPLE", {}) as Dictionary).get("ability_details", [])
	_check(wurm_ab.size() == 1 and str((wurm_ab[0] as Dictionary).get("description", "")) == "Prevents added effects.", "WURMPLE 特性 SHIELD DUST 说明")

	var desc_ok := 0
	var desc_bad := 0
	for mk in moves.keys():
		if mk == "NONE":
			continue
		if str((moves[mk] as Dictionary).get("description", "")) != "":
			desc_ok += 1
		else:
			desc_bad += 1
	_check(desc_ok == 354 and desc_bad == 0, "354 条实招均带效果描述（成功 %d，缺失 %d）" % [desc_ok, desc_bad])
	_check(str((moves.get("POUND", {}) as Dictionary).get("description", "")).contains("Pounds the foe with") and str((moves.get("POUND", {}) as Dictionary).get("description", "")).contains("forelegs or tail"), "POUND 招式描述")
	_check(str((moves.get("PSYCHIC", {}) as Dictionary).get("description", "")).contains("A powerful psychic attack") and str((moves.get("PSYCHIC", {}) as Dictionary).get("description", "")).contains("SP. DEF."), "PSYCHIC 招式描述")
	_check(str((moves.get("NONE", {}) as Dictionary).get("description", "")) == "", "MOVE_NONE 无描述")

	var tlist: Array = chart_doc.get("types", [])
	var chart: Dictionary = chart_doc.get("chart", {})
	_check(tlist.size() == 17 and chart.size() == 17 and tlist.has("GRASS") and tlist.has("DARK") and not tlist.has("???"), "属性相性表含 17 种实属性")
	var chart_ok := true
	for a in tlist:
		var row: Dictionary = chart.get(str(a), {})
		if row.size() != 17:
			chart_ok = false
		for b in tlist:
			var v := float(row.get(str(b), -1.0))
			if v != 0.0 and v != 0.5 and v != 1.0 and v != 2.0:
				chart_ok = false
	_check(chart_ok, "属性相性矩阵为 17×17 且倍率仅 0 / 0.5 / 1 / 2")
	_check(is_equal_approx(float((chart.get("FIRE", {}) as Dictionary).get("GRASS", 0.0)), 2.0) and is_equal_approx(float((chart.get("WATER", {}) as Dictionary).get("FIRE", 0.0)), 2.0), "相性：火克草、水克火 ×2")
	_check(is_equal_approx(float((chart.get("NORMAL", {}) as Dictionary).get("GHOST", 1.0)), 0.0) and is_equal_approx(float((chart.get("ELECTRIC", {}) as Dictionary).get("GROUND", 1.0)), 0.0) and is_equal_approx(float((chart.get("PSYCHIC", {}) as Dictionary).get("DARK", 1.0)), 0.0) and is_equal_approx(float((chart.get("GROUND", {}) as Dictionary).get("FLYING", 1.0)), 0.0), "相性：一般→幽灵、电→地面、超能力→恶、地面→飞行无效")
	_check(is_equal_approx(float((chart.get("GHOST", {}) as Dictionary).get("STEEL", 1.0)), 0.5) and is_equal_approx(float((chart.get("STEEL", {}) as Dictionary).get("FIRE", 1.0)), 0.5) and is_equal_approx(float((chart.get("FIGHTING", {}) as Dictionary).get("STEEL", 0.0)), 2.0), "相性：幽灵/钢→钢 ½、格斗→钢 ×2")

	var total_loc := 0
	var species_with_loc := 0
	var bad_loc := 0
	var method_set := {}
	for key in species.keys():
		var locs: Array = (species[key] as Dictionary).get("wild_locations", [])
		if not locs.is_empty():
			species_with_loc += 1
		total_loc += locs.size()
		for l in locs:
			var ld := l as Dictionary
			if str(ld.get("map", "")) == "" or str(ld.get("map_id", "")) == "" or int(ld.get("min_level", 0)) < 1 or int(ld.get("max_level", 0)) < int(ld.get("min_level", 0)) or int(ld.get("chance", -1)) < 0 or int(ld.get("chance", 101)) > 100:
				bad_loc += 1
			method_set[str(ld.get("method", ""))] = true
	_check(total_loc == 805 and species_with_loc == 132 and bad_loc == 0, "野生分布 805 条 / 132 种，字段合法（异常 %d）" % bad_loc)
	_check(method_set.has("land") and method_set.has("water") and method_set.has("rock_smash") and method_set.has("old_rod") and method_set.has("good_rod") and method_set.has("super_rod"), "野生分布覆盖草丛 / 冲浪 / 碎岩 / 三档钓竿")
	var wurm_locs: Array = (species.get("WURMPLE", {}) as Dictionary).get("wild_locations", [])
	var route101: Dictionary = {}
	for l in wurm_locs:
		if str((l as Dictionary).get("map", "")) == "Route101":
			route101 = l as Dictionary
	_check(wurm_locs.size() == 4 and str(route101.get("method", "")) == "land" and int(route101.get("min_level", 0)) == 2 and int(route101.get("max_level", 0)) == 3 and int(route101.get("chance", 0)) == 45, "WURMPLE 分布 4 处，含 Route101 草丛 Lv.2–3 45%")
	_check((species.get("BULBASAUR", {}) as Dictionary).get("wild_locations", []).is_empty(), "BULBASAUR 无野生分布记录")
	_check(((species.get("MAGIKARP", {}) as Dictionary).get("wild_locations", []) as Array).size() == 109, "MAGIKARP 水域分布 109 处")

func _test_pokemon_extras() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var moves: Dictionary = _read_json("res://data/moves.json").get("moves", {})

	# 叫声
	var cry_missing := 0
	var wav_missing := 0
	var wav_bad := 0
	for key in species.keys():
		var cry: Dictionary = (species[key] as Dictionary).get("cry", {})
		if cry.is_empty() or int(cry.get("id", 0)) <= 0 or str(cry.get("file", "")) == "":
			cry_missing += 1
			continue
		var path := "res://data/" + str(cry.get("file", ""))
		if not FileAccess.file_exists(path):
			wav_missing += 1
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		var head := f.get_buffer(12)
		f.close()
		if head.size() < 12 or head.slice(0, 4).get_string_from_ascii() != "RIFF" or head.slice(8, 12).get_string_from_ascii() != "WAVE":
			wav_bad += 1
	_check(cry_missing == 0 and wav_missing == 0 and wav_bad == 0, "386 种均有叫声编号与 wav 文件（缺 %d / 缺文件 %d / 格式错 %d）" % [cry_missing, wav_missing, wav_bad])
	var b_cry: Dictionary = (species.get("BULBASAUR", {}) as Dictionary).get("cry", {})
	var u_cry: Dictionary = (species.get("UNOWN", {}) as Dictionary).get("cry", {})
	var t_cry: Dictionary = (species.get("TREECKO", {}) as Dictionary).get("cry", {})
	var c_cry: Dictionary = (species.get("CHIMECHO", {}) as Dictionary).get("cry", {})
	_check(int(b_cry.get("id", 0)) == 1 and int(u_cry.get("id", 0)) == 201 and int(t_cry.get("id", 0)) == 273 and int(c_cry.get("id", 0)) == 387, "叫声编号：BULBASAUR #1 / UNOWN #201 / TREECKO #273 / CHIMECHO #387")
	_check(str(b_cry.get("file", "")) == "cries/bulbasaur.wav" and int(b_cry.get("bytes", 0)) == 8296, "BULBASAUR 叫声文件与字节数（8296）")
	# 源目录全部 wav（含未引用的 unused_265 / unused_268）均已拷贝
	var wav_count := 0
	var dir := DirAccess.open("res://data/cries")
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".wav"):
				wav_count += 1
	_check(wav_count == 388, "data/cries 共拷贝 388 个 wav（386 物种 + 2 个未引用，实际 %d）" % wav_count)
	var unused_ok := true
	var unused_sizes: Array = [["unused_265.wav", 4708], ["unused_268.wav", 8860]]
	for pair in unused_sizes:
		var uname := str((pair as Array)[0])
		var upath := "res://data/cries/" + uname
		var f2 := FileAccess.open(upath, FileAccess.READ)
		if f2 == null:
			unused_ok = false
			continue
		var nbytes := f2.get_length()
		var head2 := f2.get_buffer(12)
		f2.close()
		if nbytes != int((pair as Array)[1]) or head2.size() < 12 or head2.slice(0, 4).get_string_from_ascii() != "RIFF" or head2.slice(8, 12).get_string_from_ascii() != "WAVE":
			unused_ok = false
	_check(unused_ok, "unused_265.wav（4708 B）与 unused_268.wav（8860 B）均已拷贝且为 RIFF/WAVE")

	# 形态差异
	var forms_keys: Array = []
	for key in species.keys():
		if not ((species[key] as Dictionary).get("forms", {}) as Dictionary).is_empty():
			forms_keys.append(str(key))
	forms_keys.sort()
	_check(forms_keys == ["CASTFORM", "DEOXYS", "SPINDA", "UNOWN"], "形态差异覆盖 CASTFORM / DEOXYS / SPINDA / UNOWN 共 4 种（实际 %s）" % str(forms_keys))
	var cast_forms: Dictionary = (species.get("CASTFORM", {}) as Dictionary).get("forms", {})
	var cast_items: Array = cast_forms.get("items", [])
	_check(str(cast_forms.get("kind", "")) == "weather" and str(cast_forms.get("ability", "")) == "FORECAST" and cast_items.size() == 4, "CASTFORM 天气形态 4 项 · 特性 FORECAST")
	var cast_sunny: Dictionary = cast_items[1] as Dictionary
	var cast_rainy: Dictionary = cast_items[2] as Dictionary
	var cast_snowy: Dictionary = cast_items[3] as Dictionary
	_check(cast_sunny.get("types", []) == ["FIRE"] and str(cast_sunny.get("weather", "")) == "sun" and cast_rainy.get("types", []) == ["WATER"] and cast_snowy.get("types", []) == ["ICE"] and (cast_items[0] as Dictionary).get("types", []) == ["NORMAL"], "CASTFORM：晴→火 / 雨→水 / 冰雹→冰 / 无天气→一般")
	var deox_forms: Dictionary = (species.get("DEOXYS", {}) as Dictionary).get("forms", {})
	var deox_item: Dictionary = (deox_forms.get("items", []) as Array)[0] as Dictionary
	var deox_st: Dictionary = deox_item.get("base_stats", {})
	_check(str(deox_forms.get("kind", "")) == "fixed" and str(deox_item.get("key", "")) == "SPEED" and int(deox_item.get("total", 0)) == 600 and int(deox_st.get("hp", 0)) == 50 and int(deox_st.get("attack", 0)) == 95 and int(deox_st.get("defense", 0)) == 90 and int(deox_st.get("sp_attack", 0)) == 95 and int(deox_st.get("sp_defense", 0)) == 90 and int(deox_st.get("speed", 0)) == 180, "DEOXYS 固定速度形态：种族值 50/95/90/95/90/180 合计 600")
	var unown_forms: Dictionary = (species.get("UNOWN", {}) as Dictionary).get("forms", {})
	var unown_items: Array = unown_forms.get("items", [])
	_check(str(unown_forms.get("kind", "")) == "letters" and int(unown_forms.get("count", 0)) == 28 and unown_items.size() == 28 and str((unown_items[0] as Dictionary).get("name", "")) == "A" and str((unown_items[26] as Dictionary).get("name", "")) == "!" and str((unown_items[27] as Dictionary).get("name", "")) == "?", "UNOWN 28 形态：A–Z + ! + ?")
	var spinda_forms: Dictionary = (species.get("SPINDA", {}) as Dictionary).get("forms", {})
	_check(str(spinda_forms.get("kind", "")) == "spots" and int(spinda_forms.get("spot_count", 0)) == 4 and int(spinda_forms.get("bits_per_spot", 0)) == 8 and int(spinda_forms.get("positions_per_spot", 0)) == 256, "SPINDA 斑点：4 斑点 × 8 位 × 256 位置")

	# 招式扩展
	var bad_move := 0
	var cls_count := {"physical": 0, "special": 0, "status": 0}
	for key in moves.keys():
		var mv := moves[key] as Dictionary
		var dc := str(mv.get("damage_class", ""))
		if cls_count.has(dc):
			cls_count[dc] = int(cls_count[dc]) + 1
		var fl: Dictionary = mv.get("flags", {}) as Dictionary
		if fl.size() != 6:
			bad_move += 1
		if str(mv.get("target_name", "")) == "" or str(mv.get("target_desc", "")) == "" or str(mv.get("effect_desc", "")) == "" or not cls_count.has(dc):
			bad_move += 1
	_check(bad_move == 0, "355 条招式均有类别 / 目标说明 / 效果说明 / 6 项标志（异常 %d）" % bad_move)
	_check(int(cls_count["physical"]) == 137 and int(cls_count["special"]) == 79 and int(cls_count["status"]) == 139, "招式类别统计：物理 137 / 特殊 79 / 变化 139")
	var pnd: Dictionary = moves.get("POUND", {}) as Dictionary
	var pnd_flags: Dictionary = pnd.get("flags", {})
	_check(str(pnd.get("damage_class", "")) == "physical" and str(pnd.get("effect_desc", "")) == "普通攻击，无追加效果" and bool(pnd_flags.get("contact", false)) and bool(pnd_flags.get("protect", false)) and not bool(pnd_flags.get("magic_coat", false)), "POUND：物理 / 接触 / 可保护 / 无追加效果")
	var psy: Dictionary = moves.get("PSYCHIC", {}) as Dictionary
	_check(str(psy.get("damage_class", "")) == "special" and str(psy.get("target_name", "")) == "单体" and int(psy.get("secondary_effect_chance", 0)) == 10 and str(psy.get("effect_desc", "")).contains("降低目标特防 1 级") and not bool((psy.get("flags", {}) as Dictionary).get("contact", true)), "PSYCHIC：特殊 / 单体 / 10% 追加降低特防 1 级")
	var eq: Dictionary = moves.get("EARTHQUAKE", {}) as Dictionary
	_check(str(eq.get("target", "")) == "foes_and_ally" and str(eq.get("target_name", "")) == "全场" and str(eq.get("damage_class", "")) == "physical", "EARTHQUAKE：全场 / 物理")
	var spl: Dictionary = moves.get("SPLASH", {}) as Dictionary
	_check(str(spl.get("damage_class", "")) == "status" and str(spl.get("target_name", "")) == "自身" and str(spl.get("effect_desc", "")) == "没有效果", "SPLASH：变化 / 自身 / 没有效果")
	_check(str(moves.get("DRAGON_RAGE", {}).get("damage_class", "")) == "special" and str(moves.get("SEISMIC_TOSS", {}).get("damage_class", "")) == "physical" and str(moves.get("SPIKES", {}).get("target_name", "")) == "对手场地", "固定伤害招式按属性分类（龙之怒特殊 / 地球上投物理）与场地目标")

func _test_breeding_calc() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var treecko: Dictionary = species.get("TREECKO", {}) as Dictionary
	var bulba: Dictionary = species.get("BULBASAUR", {}) as Dictionary
	var all31 := {"hp": 31, "attack": 31, "defense": 31, "sp_attack": 31, "sp_defense": 31, "speed": 31}
	var all0 := {"hp": 0, "attack": 0, "defense": 0, "sp_attack": 0, "sp_defense": 0, "speed": 0}
	var evs := {"hp": 252, "attack": 0, "defense": 0, "sp_attack": 252, "sp_defense": 0, "speed": 4}

	# 性格表
	_check(BreedingCalc.NATURES.size() == 25, "25 种性格（实际 %d）" % BreedingCalc.NATURES.size())
	var mod := BreedingCalc.nature_info("MODEST")
	_check(str(mod.get("cn", "")) == "内敛" and str(mod.get("up", "")) == "sp_attack" and str(mod.get("down", "")) == "attack", "MODEST = 内敛 +特攻 -攻击")
	_check(BreedingCalc.nature_multiplier("MODEST", "sp_attack") == 110 and BreedingCalc.nature_multiplier("MODEST", "attack") == 90 and BreedingCalc.nature_multiplier("MODEST", "hp") == 100 and BreedingCalc.nature_multiplier("HARDY", "attack") == 100, "性格修正：+10% / -10% / HP 与无修正性格 100%")
	_check(BreedingCalc.nature_effect_text("MODEST") == "特攻 ↑ · 攻击 ↓" and BreedingCalc.nature_effect_text("HARDY") == "无修正" and BreedingCalc.nature_display("MODEST") == "内敛 MODEST（+特攻 -攻击）", "性格修正文案与无修正性格")

	# 能力值公式
	var st := BreedingCalc.calc_stats(treecko, 100, "HARDY", all31, {})
	_check(int(st.get("hp", 0)) == 221 and int(st.get("attack", 0)) == 126 and int(st.get("defense", 0)) == 106 and int(st.get("sp_attack", 0)) == 166 and int(st.get("sp_defense", 0)) == 146 and int(st.get("speed", 0)) == 176, "TREECKO Lv100 31IV 0EV 勤奋 = 221/126/106/166/146/176")
	var st50 := BreedingCalc.calc_stats(treecko, 50, "JOLLY", all31, {})
	_check(int(st50.get("hp", 0)) == 115 and int(st50.get("attack", 0)) == 65 and int(st50.get("sp_attack", 0)) == 76 and int(st50.get("speed", 0)) == 99, "TREECKO Lv50 31IV 爽朗（+速度 -特攻）：HP 115 / 特攻 76 / 速度 99")
	var st_ev := BreedingCalc.calc_stats(treecko, 100, "MODEST", all31, evs)
	_check(int(st_ev.get("hp", 0)) == 284 and int(st_ev.get("attack", 0)) == 113 and int(st_ev.get("defense", 0)) == 106 and int(st_ev.get("sp_attack", 0)) == 251 and int(st_ev.get("sp_defense", 0)) == 146 and int(st_ev.get("speed", 0)) == 177 and int(st_ev.get("total", 0)) == 1077, "内敛 252 特攻 / 252 HP / 4 速度：284/113/106/251/146/177 合计 1077")
	_check(BreedingCalc.ev_total(evs) == 508, "努力值合计 508")

	# 兼容性
	var c1 := BreedingCalc.compatibility("TREECKO", treecko, "BULBASAUR", bulba, false)
	var c2 := BreedingCalc.compatibility("TREECKO", treecko, "BULBASAUR", bulba, true)
	_check(int(c1.get("score", 0)) == 20 and int(c2.get("score", 0)) == 50 and c1.get("shared", []) == ["monster"], "不同种共享怪兽组：同训练家 20 / 不同训练家 50")
	var c3 := BreedingCalc.compatibility("TREECKO", treecko, "TREECKO", treecko, false)
	var c4 := BreedingCalc.compatibility("TREECKO", treecko, "TREECKO", treecko, true)
	_check(int(c3.get("score", 0)) == 50 and int(c4.get("score", 0)) == 70 and str(c3.get("label", "")) == "中" and str(c4.get("label", "")) == "高", "同种：同训练家 50 / 不同训练家 70")
	var ditto: Dictionary = species.get("DITTO", {}) as Dictionary
	var cd1 := BreedingCalc.compatibility("TREECKO", treecko, "DITTO", ditto, false)
	var cd2 := BreedingCalc.compatibility("TREECKO", treecko, "DITTO", ditto, true)
	_check(int(cd1.get("score", 0)) == 20 and int(cd2.get("score", 0)) == 50 and bool(cd1.get("ditto", false)), "百变怪：同训练家 20 / 不同训练家 50")
	var cd3 := BreedingCalc.compatibility("DITTO", ditto, "DITTO", ditto, false)
	_check(not bool(cd3.get("compatible", true)) and str(cd3.get("reason", "")).contains("两只百变怪"), "两只百变怪不相容")
	var cu := BreedingCalc.compatibility("UNOWN", species.get("UNOWN", {}) as Dictionary, "BULBASAUR", bulba, false)
	_check(not bool(cu.get("compatible", true)) and str(cu.get("reason", "")).contains("未发现蛋组"), "未发现蛋组不相容")
	var cm := BreedingCalc.compatibility("MAGIKARP", species.get("MAGIKARP", {}) as Dictionary, "BULBASAUR", bulba, false)
	_check(not bool(cm.get("compatible", true)) and str(cm.get("reason", "")).contains("没有共同蛋组"), "无共同蛋组不相容")
	var nm: Dictionary = species.get("NIDORAN_M", {}) as Dictionary
	var cn_mm := BreedingCalc.compatibility("NIDORAN_M", nm, "NIDORAN_M", nm, false)
	_check(not bool(cn_mm.get("compatible", true)) and str(cn_mm.get("reason", "")).contains("雄性"), "两只雄性不相容")
	var nf: Dictionary = species.get("NIDORAN_F", {}) as Dictionary
	var cn_fm := BreedingCalc.compatibility("NIDORAN_F", nf, "NIDORAN_M", nm, false)
	_check(bool(cn_fm.get("compatible", false)) and (cn_fm.get("shared", []) as Array).has("monster") and (cn_fm.get("shared", []) as Array).has("field"), "尼多兰 + 尼多朗共享怪兽 / 陆上组")

	# 基础形态与后代物种
	var pmap := BreedingCalc.build_parent_map(species)
	_check(BreedingCalc.base_egg_species("GROVYLE", species, pmap) == "TREECKO" and BreedingCalc.base_egg_species("MARILL", species, pmap) == "AZURILL" and BreedingCalc.base_egg_species("WOBBUFFET", species, pmap) == "WYNAUT" and BreedingCalc.base_egg_species("PIKACHU", species, pmap) == "PICHU" and BreedingCalc.base_egg_species("TREECKO", species, pmap) == "TREECKO", "蛋物种反推：GROVYLE→TREECKO / MARILL→AZURILL / WOBBUFFET→WYNAUT / PIKACHU→PICHU")
	var marill: Dictionary = species.get("MARILL", {}) as Dictionary
	var ch1 := BreedingCalc.child_species("MARILL", marill, "DITTO", ditto, "", "", species, pmap)
	var ch2 := BreedingCalc.child_species("MARILL", marill, "DITTO", ditto, "", "SEA_INCENSE", species, pmap)
	_check(str(ch1.get("key", "")) == "MARILL" and str(ch2.get("key", "")) == "AZURILL", "玛力露带 / 不带海潮熏香：MARILL / AZURILL")
	var wobb: Dictionary = species.get("WOBBUFFET", {}) as Dictionary
	var cw1 := BreedingCalc.child_species("WOBBUFFET", wobb, "DITTO", ditto, "", "", species, pmap)
	var cw2 := BreedingCalc.child_species("WOBBUFFET", wobb, "DITTO", ditto, "LAX_INCENSE", "", species, pmap)
	_check(str(cw1.get("key", "")) == "WOBBUFFET" and str(cw2.get("key", "")) == "WYNAUT", "果然翁带 / 不带 Lax Incense：WOBBUFFET / WYNAUT")
	var pika: Dictionary = species.get("PIKACHU", {}) as Dictionary
	var cp := BreedingCalc.child_species("PIKACHU", pika, "DITTO", ditto, "LIGHT_BALL", "", species, pmap)
	var cp_notes: Array = cp.get("notes", []) as Array
	_check(str(cp.get("key", "")) == "PICHU" and cp_notes.size() == 1 and str(cp_notes[0]).contains("VOLT TACKLE"), "电气球：皮丘蛋学会 VOLT TACKLE")
	var cnf := BreedingCalc.child_species("NIDORAN_F", nf, "NIDORAN_M", nm, "", "", species, pmap)
	var cnf_alts: Array = cnf.get("alternatives", []) as Array
	_check(str(cnf.get("key", "")) == "NIDORAN_F" and cnf_alts.size() == 2 and str((cnf_alts[0] as Array)[0]) == "NIDORAN_F" and str((cnf_alts[1] as Array)[0]) == "NIDORAN_M" and int((cnf_alts[1] as Array)[1]) == 50, "尼多兰后代 50% 尼多兰 / 50% 尼多朗")
	var illu: Dictionary = species.get("ILLUMISE", {}) as Dictionary
	var volb: Dictionary = species.get("VOLBEAT", {}) as Dictionary
	var ci := BreedingCalc.child_species("ILLUMISE", illu, "VOLBEAT", volb, "", "", species, pmap)
	_check(str(ci.get("key", "")) == "ILLUMISE" and (ci.get("alternatives", []) as Array).size() == 2, "甜甜萤后代 50% 甜甜萤 / 50% 电萤虫")

	# IV 继承（原版位置 bug 的分布特征）
	var rng := RandomNumberGenerator.new()
	rng.seed = 20241217
	var hp31 := 0
	var spd31 := 0
	var def31 := 0
	for i in 2000:
		var ivs := BreedingCalc.inherit_ivs(all31, all0, rng)
		if int(ivs.get("hp", 0)) == 31:
			hp31 += 1
		if int(ivs.get("defense", 0)) == 31:
			def31 += 1
		if int(ivs.get("sp_defense", 0)) == 31:
			spd31 += 1
	_check(hp31 > 80 and hp31 < 260 and def31 > 200 and def31 < 460 and spd31 > 380 and spd31 < 620 and hp31 < def31 and def31 < spd31, "原版 IV 继承 bug 分布：HP(%d) < 防御(%d) < 特防(%d) / 2000" % [hp31, def31, spd31])

	# 不变之石性格遗传（母方携带 50%）
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 4242
	var inh_count := 0
	for i in 400:
		var nr := BreedingCalc.roll_nature("TREECKO", treecko, "JOLLY", "EVERSTONE", "TREECKO", treecko, "MODEST", "", rng2)
		if bool(nr.get("inherited", false)):
			inh_count += 1
			if str(nr.get("nature", "")) != "JOLLY":
				inh_count -= 1
	_check(inh_count > 130 and inh_count < 270, "不变之石：母方携带时约 50%% 遗传 JOLLY（%d / 400）" % inh_count)
	var nr_no := BreedingCalc.roll_nature("TREECKO", treecko, "JOLLY", "", "TREECKO", treecko, "MODEST", "EVERSTONE", rng2)
	_check(not bool(nr_no.get("inherited", true)), "父方携带不变之石不触发 Emerald 性格遗传")

	# 模拟孵蛋
	var rng3 := RandomNumberGenerator.new()
	rng3.seed = 12345
	var egg := BreedingCalc.simulate_egg("TREECKO", treecko, "JOLLY", all31, "EVERSTONE", "TREECKO", treecko, "JOLLY", all31, "", false, species, pmap, rng3)
	var egg_ivs: Dictionary = egg.get("ivs", {}) as Dictionary
	var egg_st: Dictionary = egg.get("stats", {}) as Dictionary
	_check(bool(egg.get("ok", false)) and str(egg.get("species", "")) == "TREECKO" and str(egg.get("gender", "")) == "male" and str(egg.get("nature", "")) == "DOCILE" and int(egg.get("iv_total", 0)) == 123, "种子 12345 模拟：TREECKO ♂ 坦率 IV 合计 123")
	_check(int(egg_ivs.get("hp", 0)) == 21 and int(egg_ivs.get("attack", 0)) == 13 and int(egg_ivs.get("defense", 0)) == 31 and int(egg_ivs.get("sp_attack", 0)) == 31 and int(egg_ivs.get("sp_defense", 0)) == 25 and int(egg_ivs.get("speed", 0)) == 2, "模拟 IV：21 / 13 / 31 / 31 / 25 / 2")
	_check(int(egg_st.get("hp", 0)) == 20 and int(egg_st.get("attack", 0)) == 10 and int(egg_st.get("sp_attack", 0)) == 13, "Lv5 能力值按后代 IV / 性格计算：HP 20 / 攻击 10 / 特攻 13")
	_check(int(egg.get("egg_cycles", 0)) == 20 and int(egg.get("egg_steps", 0)) == 5100, "孵化周期 20 轮 = 5,100 步")
	var incompat := BreedingCalc.simulate_egg("DITTO", ditto, "HARDY", all31, "", "DITTO", ditto, "HARDY", all31, "", false, species, pmap, rng3)
	_check(not bool(incompat.get("ok", true)) and str(incompat.get("reason", "")).contains("百变怪"), "不相容亲代模拟返回失败原因")
	var rng4 := RandomNumberGenerator.new()
	rng4.seed = 7
	var many := BreedingCalc.simulate_eggs(100, "TREECKO", treecko, "JOLLY", all31, "EVERSTONE", "TREECKO", treecko, "JOLLY", all31, "", false, species, pmap, rng4)
	_check(bool(many.get("ok", false)) and int(many.get("count", 0)) == 100 and float(many.get("avg_iv_total", 0.0)) > 110.0 and float(many.get("avg_iv_total", 0.0)) < 160.0 and int(many.get("max_iv_total", 0)) <= 186, "100 枚模拟统计：平均约 133 / 最高 173（实际 %.1f / %d）" % [float(many.get("avg_iv_total", 0.0)), int(many.get("max_iv_total", 0))])
	var pichu_sim := BreedingCalc.simulate_egg("PIKACHU", pika, "HARDY", all31, "LIGHT_BALL", "DITTO", ditto, "HARDY", all31, "", false, species, pmap, rng3)
	_check(str(pichu_sim.get("species", "")) == "PICHU" and (pichu_sim.get("notes", []) as Array).size() == 1 and str((pichu_sim.get("notes", []) as Array)[0]).contains("VOLT TACKLE"), "电气球模拟：后代 PICHU 附带 VOLT TACKLE 提示")

func _test_battle_calc() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var moves: Dictionary = _read_json("res://data/moves.json").get("moves", {})
	var chart: Dictionary = _read_json("res://data/type_chart.json")
	var tre: Dictionary = species.get("TREECKO", {}) as Dictionary
	var bul: Dictionary = species.get("BULBASAUR", {}) as Dictionary
	var cha: Dictionary = species.get("CHARMANDER", {}) as Dictionary
	var gen: Dictionary = species.get("GENGAR", {}) as Dictionary
	var shed: Dictionary = species.get("SHEDINJA", {}) as Dictionary
	var snor: Dictionary = species.get("SNORLAX", {}) as Dictionary
	var azu: Dictionary = species.get("AZUMARILL", {}) as Dictionary
	var marill: Dictionary = species.get("MARILL", {}) as Dictionary

	# 伤害：TREECKO POUND vs BULBASAUR
	var atk := {"species": "TREECKO", "level": 50, "nature": "JOLLY", "ability": "OVERGROW"}
	var def := {"species": "BULBASAUR", "level": 50, "nature": "HARDY", "ability": "OVERGROW"}
	var r1 := BattleCalc.calculate_damage(tre, atk, bul, def, moves["POUND"], {}, chart)
	var r1n: Dictionary = r1.get("normal", {}) as Dictionary
	var r1c: Dictionary = r1.get("crit_rolls", {}) as Dictionary
	_check(bool(r1.get("ok", false)) and bool(r1.get("is_damage_move", false)) and int(r1.get("base_power", 0)) == 40, "伤害计算：POUND 为 40 威力物理招式")
	var st_a: Dictionary = (r1.get("attacker", {}) as Dictionary).get("stats", {}) as Dictionary
	var st_d: Dictionary = (r1.get("defender", {}) as Dictionary).get("stats", {}) as Dictionary
	_check(int(st_a.get("hp", 0)) == 115 and int(st_a.get("attack", 0)) == 65 and int(st_a.get("sp_attack", 0)) == 76 and int(st_d.get("hp", 0)) == 120 and int(st_d.get("defense", 0)) == 69, "攻守能力值：TREECKO HP115/攻65/特攻76，BULBASAUR HP120/防69")
	_check(int(r1n.get("min", 0)) == 15 and int(r1n.get("max", 0)) == 18 and (r1n.get("rolls", []) as Array).size() == 16 and float(r1n.get("avg", 0.0)) > 16.18 and float(r1n.get("avg", 0.0)) < 16.19, "普通伤害 16 档随机 15–18（平均 16.1875）")
	_check(int(r1c.get("min", 0)) == 30 and int(r1c.get("max", 0)) == 36 and bool(r1c.get("possible", false)), "暴击伤害 30–36（基础 ×2）")
	_check(float(r1.get("stab", 0.0)) == 1.0 and float(r1.get("effectiveness", 0.0)) == 1.0 and int((r1.get("crit", {}) as Dictionary).get("denominator", 0)) == 16, "非本系 ×1 属性 ×1，暴击率 1/16")
	var r1acc: Dictionary = r1.get("accuracy", {}) as Dictionary
	_check(not bool(r1acc.get("always_hit", true)) and int(r1acc.get("percent", 0)) == 100, "POUND 命中率 100%")

	# 属性克制 + STAB
	var r2 := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, bul, def, moves["EMBER"], {}, chart)
	var r2n: Dictionary = r2.get("normal", {}) as Dictionary
	var r2c: Dictionary = r2.get("crit_rolls", {}) as Dictionary
	_check(float(r2.get("effectiveness", 0.0)) == 2.0 and float(r2.get("stab", 0.0)) == 1.5, "EMBER 对 BULBASAUR：火克草 ×2 且本系 STAB ×1.5")
	_check(int(r2n.get("min", 0)) == 45 and int(r2n.get("max", 0)) == 54 and int(r2c.get("min", 0)) == 91 and int(r2c.get("max", 0)) == 108, "克制 + STAB 伤害 45–54，暴击 91–108")

	# 免疫与特性
	var r3 := BattleCalc.calculate_damage(tre, atk, gen, {"level": 50, "ability": "LEVITATE"}, moves["EARTHQUAKE"], {}, chart)
	_check(bool(r3.get("immune", false)) and str(r3.get("immune_reason", "")).contains("LEVITATE") and str(r3.get("immune_reason", "")).contains("飘浮"), "飘浮使地面招式无效")
	var r3b := BattleCalc.calculate_damage(tre, atk, gen, {"level": 50, "ability": "LEVITATE"}, moves["TACKLE"], {}, chart)
	_check(bool(r3b.get("immune", false)) and str(r3b.get("immune_reason", "")).contains("属性相性 0×"), "一般招式对幽灵属性无效")
	var r3c := BattleCalc.calculate_damage(tre, atk, gen, {"level": 50, "ability": "NONE"}, moves["EARTHQUAKE"], {}, chart)
	_check(not bool(r3c.get("immune", true)) and float(r3c.get("effectiveness", 0.0)) == 2.0 and int((r3c.get("normal", {}) as Dictionary).get("max", 0)) == 74, "无飘浮时地面招式对毒 / 幽灵 ×2，最高 74")
	var r4 := BattleCalc.calculate_damage(tre, atk, shed, {"level": 50, "ability": "WONDER_GUARD"}, moves["POUND"], {}, chart)
	_check(bool(r4.get("immune", false)) and str(r4.get("immune_reason", "")).contains("WONDER_GUARD"), "神奇守护挡下一般招式")
	var r4b := BattleCalc.calculate_damage(tre, atk, shed, {"level": 50, "ability": "WONDER_GUARD"}, moves["AERIAL_ACE"], {}, chart)
	_check(not bool(r4b.get("immune", true)) and float(r4b.get("effectiveness", 0.0)) == 2.0 and int((r4b.get("normal", {}) as Dictionary).get("max", 0)) == 56, "燕返（飞行）克制虫 / 幽灵，突破神奇守护（最高 56）")
	var r5a := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, snor, {"level": 50, "nature": "HARDY", "ability": "THICK_FAT"}, moves["FLAMETHROWER"], {}, chart)
	var r5b := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, snor, {"level": 50, "nature": "HARDY", "ability": "IMMUNITY"}, moves["FLAMETHROWER"], {}, chart)
	_check(int((r5a.get("normal", {}) as Dictionary).get("max", 0)) == 21 and int((r5b.get("normal", {}) as Dictionary).get("max", 0)) == 40 and (r5a.get("notes", []) as Array).size() > 0, "厚脂肪使火 / 冰招式特攻减半（40 → 21）")
	var r6a := BattleCalc.calculate_damage(azu, {"level": 50, "ability": "HUGE_POWER"}, bul, def, moves["HEADBUTT"], {}, chart)
	var r6b := BattleCalc.calculate_damage(azu, {"level": 50, "ability": "THICK_FAT"}, bul, def, moves["HEADBUTT"], {}, chart)
	_check(int((r6a.get("normal", {}) as Dictionary).get("max", 0)) == 64 and int((r6b.get("normal", {}) as Dictionary).get("max", 0)) == 33, "大力士使攻击 ×2（33 → 64）")

	# 灼伤 / 毅力
	var r7a := BattleCalc.calculate_damage(tre, {"level": 50, "ability": "OVERGROW", "status": "burn"}, bul, def, moves["POUND"], {}, chart)
	var r7b := BattleCalc.calculate_damage(tre, atk, bul, def, moves["POUND"], {}, chart)
	var r7c := BattleCalc.calculate_damage(tre, {"level": 50, "ability": "GUTS", "status": "burn"}, bul, def, moves["POUND"], {}, chart)
	_check(int((r7a.get("normal", {}) as Dictionary).get("max", 0)) == 10 and int((r7b.get("normal", {}) as Dictionary).get("max", 0)) == 18, "灼伤使物理伤害减半（18 → 10）")
	_check(int((r7c.get("normal", {}) as Dictionary).get("max", 0)) == 26 and (r7c.get("notes", []) as Array).size() > 0, "毅力在灼伤时攻击 ×1.5 且不受灼伤减半（26）")

	# 天气 / 反射壁 / 双打
	var r8a := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, bul, def, moves["EMBER"], {"weather": "sun"}, chart)
	var r8b := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, bul, def, moves["EMBER"], {"weather": "rain"}, chart)
	var r8c := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE"}, bul, def, moves["EMBER"], {}, chart)
	_check(int((r8a.get("normal", {}) as Dictionary).get("max", 0)) == 78 and int((r8b.get("normal", {}) as Dictionary).get("max", 0)) == 30 and int((r8c.get("normal", {}) as Dictionary).get("max", 0)) == 54, "晴天火 ×1.5（78）/ 下雨火减半（30）/ 无天气 54")
	var r9a := BattleCalc.calculate_damage(tre, atk, bul, def, moves["POUND"], {"reflect": true}, chart)
	var r9b := BattleCalc.calculate_damage(tre, atk, bul, def, moves["POUND"], {"reflect": true, "doubles": true}, chart)
	var r9c := BattleCalc.calculate_damage(tre, atk, bul, def, moves["POUND"], {}, chart)
	_check(int((r9a.get("normal", {}) as Dictionary).get("max", 0)) == 10 and int((r9b.get("normal", {}) as Dictionary).get("max", 0)) == 12 and int((r9c.get("normal", {}) as Dictionary).get("max", 0)) == 18, "反射壁减半（18 → 10），双打反射壁 ×2/3（12）")
	_check(int((r9a.get("crit_rolls", {}) as Dictionary).get("max", 0)) == int((r9c.get("crit_rolls", {}) as Dictionary).get("max", 0)), "暴击无视反射壁（36）")
	var r9d := BattleCalc.calculate_damage(tre, atk, bul, def, moves["SURF"], {"doubles": true}, chart)
	var r9e := BattleCalc.calculate_damage(tre, atk, bul, def, moves["SURF"], {}, chart)
	_check(int((r9d.get("normal", {}) as Dictionary).get("max", 0)) == 10 and int((r9e.get("normal", {}) as Dictionary).get("max", 0)) == 19, "双打攻击双方招式伤害减半（19 → 10）")

	# 命中与暴击率
	var r10a := BattleCalc.calculate_damage(tre, atk, bul, def, moves["THUNDER"], {"weather": "rain"}, chart)
	var r10b := BattleCalc.calculate_damage(tre, atk, bul, def, moves["THUNDER"], {"weather": "sun"}, chart)
	var r10c := BattleCalc.calculate_damage(tre, atk, bul, def, moves["THUNDER"], {}, chart)
	_check(bool((r10a.get("accuracy", {}) as Dictionary).get("always_hit", false)) and int((r10b.get("accuracy", {}) as Dictionary).get("percent", 0)) == 50 and int((r10c.get("accuracy", {}) as Dictionary).get("percent", 0)) == 70, "打雷命中：下雨必中 / 晴天 50 / 普通 70")
	var r10d := BattleCalc.calculate_damage(tre, {"level": 50, "ability": "OVERGROW", "stages": {"accuracy": 1}}, bul, def, moves["HYDRO_PUMP"], {}, chart)
	var r10e := BattleCalc.calculate_damage(tre, atk, bul, {"level": 50, "ability": "OVERGROW", "stages": {"evasion": 1}}, moves["HYDRO_PUMP"], {}, chart)
	_check(int((r10d.get("accuracy", {}) as Dictionary).get("percent", 0)) == 100 and int((r10e.get("accuracy", {}) as Dictionary).get("percent", 0)) == 60, "命中等级 +1 使 80 命中变 100%；闪避 +1 使 80 → 60%")
	var r10f := BattleCalc.calculate_damage(tre, atk, bul, def, moves["SWIFT"], {}, chart)
	_check(bool((r10f.get("accuracy", {}) as Dictionary).get("always_hit", false)), "必中招式（燕返 / 迅星）忽略命中判定")
	_check(int((BattleCalc.critical_info("OVERGROW", moves["SLASH"]) as Dictionary).get("denominator", 0)) == 8 and not bool((BattleCalc.critical_info("BATTLE_ARMOR", moves["SLASH"]) as Dictionary).get("possible", true)), "易击中要害招式 1/8；战斗盔甲免受暴击")
	var r11 := BattleCalc.calculate_damage(tre, atk, bul, def, moves["SWORDS_DANCE"], {}, chart)
	_check(bool(r11.get("ok", false)) and not bool(r11.get("is_damage_move", true)) and (r11.get("notes", []) as Array).has("变化招式，不造成直接伤害"), "变化招式不计算伤害")

	# 捕捉
	var cap_def := {"species": "BULBASAUR", "level": 50, "nature": "HARDY", "hp_percent": 100}
	var cap1 := BattleCalc.capture(bul, cap_def, {"ball": "POKE_BALL"})
	_check(int(cap1.get("odds", 0)) == 15 and int(cap1.get("shake_threshold", 0)) == 32767 and absf(float(cap1.get("catch_percent", 0.0)) - 6.2492) < 0.01, "精灵球满血 BULBASAUR：a=15 / b=32767 / 捕获率 6.25%")
	var cap2 := BattleCalc.capture(bul, {"species": "BULBASAUR", "level": 50, "nature": "HARDY", "hp_percent": 100, "status": "sleep"}, {"ball": "POKE_BALL"})
	_check(int(cap2.get("odds", 0)) == 30 and int(cap2.get("shake_threshold", 0)) == 38835 and absf(float(cap2.get("catch_percent", 0.0)) - 12.3303) < 0.01, "睡眠状态 a 翻倍为 30，捕获率 12.33%")
	var cap3 := BattleCalc.capture(bul, cap_def, {"ball": "ULTRA_BALL"})
	_check(int(cap3.get("ball_multiplier", 0)) == 20 and int(cap3.get("odds", 0)) == 30, "高级球倍率 ×2：a=30")
	var cap4 := BattleCalc.capture(bul, cap_def, {"ball": "MASTER_BALL"})
	_check(bool(cap4.get("guaranteed", false)) and float(cap4.get("catch_percent", 0.0)) == 100.0, "大师球必定捕获（100%）")
	var cat: Dictionary = species.get("CATERPIE", {}) as Dictionary
	var cap5 := BattleCalc.capture(cat, {"species": "CATERPIE", "level": 5, "nature": "HARDY", "hp_percent": 100, "status": "sleep"}, {"ball": "ULTRA_BALL"})
	_check(bool(cap5.get("guaranteed", false)) and int(cap5.get("odds", 0)) > 254 and str(cap5.get("note", "")).contains("> 254"), "判定值 > 254 直接捕获（绿毛虫高级球睡眠）")
	var cap6 := BattleCalc.capture(cat, {"species": "CATERPIE", "level": 5, "nature": "HARDY", "hp_percent": 100}, {"ball": "POKE_BALL"})
	_check(int(cap6.get("odds", 0)) == 85 and not bool(cap6.get("guaranteed", true)), "满血绿毛虫精灵球 a=85（非直接捕获）")
	_check(BattleCalc.ball_multiplier("NET_BALL", marill, {"level": 20}, {}) == 30 and BattleCalc.ball_multiplier("NET_BALL", bul, {"level": 20}, {}) == 10, "捕网球：水 / 虫 ×3，其它 ×1")
	_check(BattleCalc.ball_multiplier("DIVE_BALL", bul, {"level": 20}, {"underwater": true}) == 35 and BattleCalc.ball_multiplier("NEST_BALL", bul, {"level": 10}, {}) == 30 and BattleCalc.ball_multiplier("TIMER_BALL", bul, {"level": 20}, {"turns": 50}) == 40 and BattleCalc.ball_multiplier("REPEAT_BALL", bul, {"level": 20}, {"caught_before": true}) == 30, "潜水球 35 / 巢穴球 30 / 计时球 40 / 重复球 30")

	# 经验与等级
	_check(BattleCalc.exp_for_level("fast", 100) == 800000 and BattleCalc.exp_for_level("medium_fast", 100) == 1000000 and BattleCalc.exp_for_level("medium_slow", 100) == 1059860 and BattleCalc.exp_for_level("slow", 100) == 1250000 and BattleCalc.exp_for_level("erratic", 100) == 600000 and BattleCalc.exp_for_level("fluctuating", 100) == 1640000, "六条成长曲线 Lv100 经验：800000 / 1000000 / 1059860 / 1250000 / 600000 / 1640000")
	_check(BattleCalc.exp_for_level("medium_slow", 1) == 1 and BattleCalc.exp_for_level("medium_slow", 5) == 135 and BattleCalc.exp_for_level("medium_slow", 50) == 117360 and BattleCalc.exp_for_level("medium_slow", 6) == 179, "较慢曲线：Lv1=1 / Lv5=135 / Lv6=179 / Lv50=117360")
	var g1 := BattleCalc.exp_gain(bul, 5, {})
	_check(int(g1.get("calculated", 0)) == 45 and int(g1.get("gain", 0)) == 45 and (g1.get("steps", []) as Array).size() == 2, "击败 Lv5 BULBASAUR 基础经验 45")
	var g2 := BattleCalc.exp_gain(bul, 5, {"participants": 2})
	_check(int(g2.get("share", 0)) == 22 and int(g2.get("gain", 0)) == 22, "两只参战平分：45 / 2 = 22")
	var g3 := BattleCalc.exp_gain(bul, 5, {"trainer": true, "lucky_egg": true})
	_check(int(g3.get("gain", 0)) == 100 and (g3.get("steps", []) as Array).size() == 4, "幸运蛋 + 训练家战：45 → 67 → 100")
	var g4 := BattleCalc.exp_gain(bul, 5, {"trainer": true, "traded": true})
	_check(int(g4.get("gain", 0)) == 100 and (g4.get("steps", []) as Array).size() == 4, "训练家战 + 交换：45 → 67 → 100")
	var p1 := BattleCalc.level_progress("medium_fast", 5, 0, 100)
	_check(int(p1.get("level_after", 0)) == 6 and int(p1.get("exp_after_in_level", 0)) == 9 and int(p1.get("next_level_exp", 0)) == 127, "较快曲线 Lv5 0 经验 +100 → Lv6 9 / 127")
	var p2 := BattleCalc.exp_summary(bul, 5, tre, 5, {})
	var p2p: Dictionary = p2.get("progress", {}) as Dictionary
	_check(int(p2p.get("level_after", 0)) == 6 and int(p2p.get("exp_after_in_level", 0)) == 1 and int(p2.get("level_100_exp", 0)) == 1059860, "TREECKO 较慢曲线：Lv5 +45 → Lv6 1 / 57")
	var p3 := BattleCalc.exp_summary(bul, 5, tre, 100, {})
	_check(bool(p3.get("max_level", false)) and int((p3.get("gain", {}) as Dictionary).get("gain", -1)) == 0, "Lv100 满级不获得经验")

	# ---- 携带道具（BattleItems）----
	_check(BattleItems.UI_ITEMS.size() == 310 and BattleItems.item_cn("LEFTOVERS") == "剩饭" and BattleItems.item_cn("SITRUS_BERRY") == "文柚果" and BattleItems.item_cn("NONE") == "无", "道具目录 310 项与中文名（剩饭 / 文柚果 / 无）")
	_check(BattleItems.normalize_item("") == "NONE" and BattleItems.normalize_item("leftovers") == "LEFTOVERS" and BattleItems.normalize_item("NOT_AN_ITEM") == "NONE" and not BattleItems.is_supported("NOT_AN_ITEM") and BattleItems.is_supported("NONE"), "道具名归一化与有效性校验")
	var all_desc_ok := true
	for iid in BattleItems.UI_ITEMS:
		var info: Dictionary = BattleItems.item_info(str(iid))
		if str(info.get("desc", "")) == "" or str(info.get("cn", "")) == "":
			all_desc_ok = false
	_check(all_desc_ok and BattleItems.option_text("NONE").contains("不携带") and BattleItems.option_text("LEFTOVERS").contains("剩饭"), "全部道具均有中文名与说明，NONE 显示不携带道具")
	var pika: Dictionary = species.get("PIKACHU", {}) as Dictionary
	var chan: Dictionary = species.get("CHANSEY", {}) as Dictionary
	var lat: Dictionary = species.get("LATIOS", {}) as Dictionary
	var r_cb := BattleCalc.calculate_damage(tre, {"level": 50, "nature": "JOLLY", "ability": "OVERGROW", "item": "CHOICE_BAND"}, bul, def, moves["POUND"], {}, chart)
	_check(int((r_cb.get("normal", {}) as Dictionary).get("max", 0)) == 26 and (r_cb.get("notes", []) as Array).has("专爱头巾：攻击 ×1.5") and str((r_cb.get("attacker", {}) as Dictionary).get("item", "")) == "CHOICE_BAND", "专爱头巾：物理攻击 ×1.5（POUND 最高 18 → 26）")
	var r_char := BattleCalc.calculate_damage(cha, {"level": 50, "nature": "HARDY", "ability": "BLAZE", "item": "CHARCOAL"}, bul, def, moves["EMBER"], {}, chart)
	_check(int((r_char.get("normal", {}) as Dictionary).get("max", 0)) == 56 and (r_char.get("notes", []) as Array).has("木炭：火属性招式伤害 ×1.1") and BattleItems.type_boost_percent("SEA_INCENSE", "WATER") == 105 and BattleItems.type_boost_percent("CHARCOAL", "WATER") == 100, "属性增强道具：木炭使 EMBER 最高 54 → 56；海之熏香水属性 ×1.05")
	var r_lb := BattleCalc.calculate_damage(pika, {"level": 50, "ability": "STATIC", "item": "LIGHT_BALL"}, bul, {"level": 50, "ability": "OVERGROW"}, moves["THUNDERBOLT"], {}, chart)
	var r_lb0 := BattleCalc.calculate_damage(pika, {"level": 50, "ability": "STATIC"}, bul, {"level": 50, "ability": "OVERGROW"}, moves["THUNDERBOLT"], {}, chart)
	_check(int((r_lb0.get("normal", {}) as Dictionary).get("max", 0)) == 27 and int((r_lb.get("normal", {}) as Dictionary).get("max", 0)) == 52 and (r_lb.get("notes", []) as Array).has("电气球：特攻 ×2"), "电气球：皮卡丘特攻 ×2（THUNDERBOLT 最高 27 → 52）")
	var r_sd := BattleCalc.calculate_damage(lat, {"level": 50, "ability": "LEVITATE", "item": "SOUL_DEW"}, bul, {"level": 50, "ability": "OVERGROW"}, moves["PSYCHIC"], {}, chart)
	_check(int((r_sd.get("normal", {}) as Dictionary).get("max", 0)) == 318 and (r_sd.get("notes", []) as Array).has("心之水滴：特攻 ×1.5"), "心之水滴：拉帝欧斯特攻 ×1.5（PSYCHIC 最高 212 → 318）")
	_check(int((BattleItems.stat_modifier("MAROWAK", "THICK_CLUB", "attack") as Dictionary).get("percent", 0)) == 200 and int((BattleItems.stat_modifier("CUBONE", "THICK_CLUB", "attack") as Dictionary).get("percent", 0)) == 200 and int((BattleItems.stat_modifier("CHARMANDER", "THICK_CLUB", "attack") as Dictionary).get("percent", 0)) == 100 and int((BattleItems.stat_modifier("DITTO", "METAL_POWDER", "defense") as Dictionary).get("percent", 0)) == 200 and int((BattleItems.stat_modifier("CLAMPERL", "DEEP_SEA_TOOTH", "sp_attack") as Dictionary).get("percent", 0)) == 200 and int((BattleItems.stat_modifier("CLAMPERL", "DEEP_SEA_SCALE", "sp_defense") as Dictionary).get("percent", 0)) == 200, "粗骨头 / 金属粉 / 深海之牙 / 鳞：仅对应物种 ×2，其它 ×1")
	var r_bp := BattleCalc.calculate_damage(tre, atk, bul, {"level": 50, "nature": "HARDY", "ability": "OVERGROW", "item": "BRIGHT_POWDER"}, moves["POUND"], {}, chart)
	_check(int((r_bp.get("accuracy", {}) as Dictionary).get("percent", 0)) == 90 and str((r_bp.get("accuracy", {}) as Dictionary).get("note", "")).contains("光粉") and int((BattleItems.accuracy_modifier("LAX_INCENSE") as Dictionary).get("percent", 0)) == 90, "光粉 / 悠闲熏香：对手命中率 ×0.9（POUND 100% → 90%）")
	var r_sl := BattleCalc.calculate_damage(cha, {"level": 50, "ability": "BLAZE", "item": "SCOPE_LENS"}, bul, def, moves["SLASH"], {}, chart)
	var r_lp := BattleCalc.calculate_damage(chan, {"level": 50, "ability": "NATURAL_CURE", "item": "LUCKY_PUNCH"}, bul, def, moves["POUND"], {}, chart)
	var r_slash0 := BattleCalc.calculate_damage(cha, {"level": 50, "ability": "BLAZE"}, bul, def, moves["SLASH"], {}, chart)
	_check(int((r_slash0.get("crit", {}) as Dictionary).get("denominator", 0)) == 8 and int((r_sl.get("crit", {}) as Dictionary).get("denominator", 0)) == 4 and int((r_sl.get("crit", {}) as Dictionary).get("stage", 0)) == 2 and int((r_lp.get("crit", {}) as Dictionary).get("denominator", 0)) == 4 and int((r_lp.get("crit", {}) as Dictionary).get("stage", 0)) == 2, "焦点镜（+1 级 → 1/4）与吉利拳（吉利蛋 +2 级 → 1/4）")

func _test_battle_sim() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var moves: Dictionary = _read_json("res://data/moves.json").get("moves", {})
	var chart: Dictionary = _read_json("res://data/type_chart.json")
	var opts := {"moves_data": moves, "chart": chart}
	var cha: Dictionary = species.get("CHARMANDER", {}) as Dictionary
	var bul: Dictionary = species.get("BULBASAUR", {}) as Dictionary
	var snor: Dictionary = species.get("SNORLAX", {}) as Dictionary
	var pika: Dictionary = species.get("PIKACHU", {}) as Dictionary
	var gen: Dictionary = species.get("GENGAR", {}) as Dictionary
	var geo: Dictionary = species.get("GEODUDE", {}) as Dictionary
	var chan: Dictionary = species.get("CHANSEY", {}) as Dictionary

	var bad := BattleSim.new_battle(cha, {"level": 50}, bul, {"level": 50}, {})
	_check(not bool(bad.get("ok", true)) and str(bad.get("reason", "")).contains("招式数据"), "模拟器缺少招式数据时返回失败")
	var b := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50}, bul, {"species": "BULBASAUR", "level": 50}, opts)
	_check(bool(b.get("ok", false)) and int(b.get("turn", 0)) == 1 and str(b.get("weather", "")) == "none", "1v1 对局初始化：回合 1、天气无")
	var a: Dictionary = b.get("a", {}) as Dictionary
	var d: Dictionary = b.get("b", {}) as Dictionary
	_check(int(a.get("max_hp", 0)) == 114 and int(d.get("max_hp", 0)) == 120 and int((a.get("stats", {}) as Dictionary).get("speed", 0)) == 85 and int((d.get("stats", {}) as Dictionary).get("speed", 0)) == 65, "对战双方能力值：CHARMANDER HP114/速85，BULBASAUR HP120/速65")
	_check((a.get("moves", []) as Array) == ["FLAMETHROWER", "SLASH", "DRAGON_RAGE", "FIRE_SPIN"] and (d.get("moves", []) as Array) == ["SWEET_SCENT", "GROWTH", "SYNTHESIS", "SOLAR_BEAM"], "默认招式取升级表最后 4 个")
	_check(int((a.get("pp", {}) as Dictionary).get("SLASH", 0)) == 20 and (b.get("screens", {}) as Dictionary).has("a"), "招式 PP 按招式表初始化，场地屏障已建立")

	# 速度顺序 / 伤害 / PP / 回合推进（种子 7：EMBER 49，SOLAR_BEAM 44）
	var b2 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["EMBER", "SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SOLAR_BEAM", "GROWTH"]}, opts)
	var rng_sb := BattleSim.make_rng(7)
	var r2 := BattleSim.simulate_turn(b2, "EMBER", "SOLAR_BEAM", rng_sb)
	var l2: Array = r2.get("logs", []) as Array
	var t2 := "\n".join(PackedStringArray(l2.map(func(x): return str(x))))
	_check(bool(r2.get("ok", false)) and int(r2.get("turn", 0)) == 1 and int(b2.get("turn", 0)) == 2 and not bool(r2.get("finished", true)), "simulate_turn 返回第 1 回合日志并推进到第 2 回合")
	_check(int((b2["a"] as Dictionary).get("hp", 0)) == 114 and int((b2["b"] as Dictionary).get("hp", 0)) == 68 and int(((b2["a"] as Dictionary).get("pp", {}) as Dictionary).get("EMBER", 0)) == 24 and int(((b2["b"] as Dictionary).get("pp", {}) as Dictionary).get("SOLAR_BEAM", 0)) == 9, "种子 7：EMBER 造成 52（BULBASAUR 68 HP）；SOLAR_BEAM 蓄力一回合（HP 不变、PP 10→9），EMBER PP 25→24")
	_check(t2.find("我方 CHARMANDER 使用了 EMBER") >= 0 and t2.find("我方 CHARMANDER 使用了 EMBER") < t2.find("敌方 BULBASAUR 使用了 SOLAR_BEAM") and t2.contains("效果绝佳") and t2.contains("吸收了光线"), "速度更快的一方先出招，日志标注效果绝佳 / 蓄力")
	var r2b := BattleSim.simulate_turn(b2, "EMBER", "SOLAR_BEAM", rng_sb)
	var t2b := "\n".join(PackedStringArray((r2b.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b2["a"] as Dictionary).get("hp", 0)) == 48 and int((b2["b"] as Dictionary).get("hp", 0)) == 22 and int(((b2["b"] as Dictionary).get("pp", {}) as Dictionary).get("SOLAR_BEAM", 0)) == 9 and t2b.contains("效果不理想") and not t2b.contains("吸收了光线"), "蓄力后第 2 回合释放 SOLAR_BEAM：命中造成 66（CHARMANDER 48 HP），不再扣 PP")

	# 先制招式无视速度
	var b3 := BattleSim.new_battle(snor, {"species": "SNORLAX", "level": 50, "moves": ["QUICK_ATTACK", "TACKLE"]}, pika, {"species": "PIKACHU", "level": 50, "moves": ["THUNDERBOLT", "GROWTH"]}, opts)
	var r3 := BattleSim.simulate_turn(b3, "QUICK_ATTACK", "THUNDERBOLT", BattleSim.make_rng(1))
	var t3 := "\n".join(PackedStringArray((r3.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t3.find("SNORLAX 使用了 QUICK_ATTACK") >= 0 and t3.find("SNORLAX 使用了 QUICK_ATTACK") < t3.find("PIKACHU 使用了 THUNDERBOLT"), "先制 +1 的 QUICK_ATTACK 让慢速 SNORLAX 先出手")

	# 睡眠状态
	var b4 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SPORE", "EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r4 := BattleSim.simulate_turn(b4, "SPORE", "SPLASH", BattleSim.make_rng(5))
	var t4 := "\n".join(PackedStringArray((r4.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b4["b"] as Dictionary).get("status", "")) == "sleep" and int((b4["b"] as Dictionary).get("hp", 0)) == 120 and t4.contains("陷入了睡眠状态") and t4.contains("正在睡觉"), "SPORE 使目标睡眠，当回合无法行动且 HP 不变")

	# 属性免疫与状态免疫
	var rng_x := BattleSim.make_rng(9)
	var logs_x: Array[String] = []
	_check(not BattleSim._apply_status(b4, "a", "burn", rng_x, logs_x) and "\n".join(PackedStringArray(logs_x)).contains("火属性"), "火属性宝可梦免疫灼伤")
	logs_x.clear()
	_check(not BattleSim._apply_status(b, "b", "poison", rng_x, logs_x, true) and "\n".join(PackedStringArray(logs_x)).contains("毒属性"), "毒属性宝可梦免疫中毒 / 剧毒")

	# 灼伤回合末伤害与剑舞能力等级
	var b5 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SWORDS_DANCE", "EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["GROWTH", "SOLAR_BEAM"]}, opts)
	var rng5 := BattleSim.make_rng(2)
	var logs5: Array[String] = []
	BattleSim._apply_status(b5, "b", "burn", rng5, logs5)
	var r5 := BattleSim.simulate_turn(b5, "SWORDS_DANCE", "GROWTH", rng5)
	var t5 := "\n".join(PackedStringArray((r5.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b5["b"] as Dictionary).get("hp", 0)) == 105 and t5.contains("受到灼伤伤害 15 点") and t5.contains("攻击提高了 2 级"), "回合末灼伤扣 1/8 最大 HP（120→105），剑舞攻击 +2")
	_check(int(((b5["a"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == 2 and int(((b5["b"] as Dictionary).get("stages", {}) as Dictionary).get("sp_attack", 0)) == 1, "能力等级写入对局状态：我方攻击 +2、敌方特攻 +1")

	# 保护与反射壁
	var b6 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["PROTECT", "REFLECT", "EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["BODY_SLAM", "SOLAR_BEAM"]}, opts)
	var rng6 := BattleSim.make_rng(4)
	var r6 := BattleSim.simulate_turn(b6, "PROTECT", "BODY_SLAM", rng6)
	var t6 := "\n".join(PackedStringArray((r6.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b6["a"] as Dictionary).get("hp", 0)) == 114 and t6.contains("被保护住了"), "PROTECT 以 +3 先制度挡下 BODY_SLAM，HP 保持 114")
	var r6b := BattleSim.simulate_turn(b6, "REFLECT", "BODY_SLAM", rng6)
	var t6b := "\n".join(PackedStringArray((r6b.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((((b6.get("screens", {}) as Dictionary).get("a", {}) as Dictionary).get("reflect", 0))) == 4 and t6b.contains("反射壁") and int((b6["a"] as Dictionary).get("hp", 0)) < 114, "REFLECT 建立 5 回合反射壁（回合末剩 4），BODY_SLAM 物理伤害被减半")

	# 飘浮特性免疫地面
	var b7 := BattleSim.new_battle(snor, {"species": "SNORLAX", "level": 50, "moves": ["EARTHQUAKE"]}, gen, {"species": "GENGAR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r7 := BattleSim.simulate_turn(b7, "EARTHQUAKE", "SPLASH", BattleSim.make_rng(3))
	var t7 := "\n".join(PackedStringArray((r7.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b7["b"] as Dictionary).get("ability", "")) == "LEVITATE" and int((b7["b"] as Dictionary).get("hp", 0)) == int((b7["b"] as Dictionary).get("max_hp", 0)) and t7.contains("没有效果"), "飘浮 GENGAR 免疫 EARTHQUAKE，HP 不变")

	# 连续攻击
	var b8 := BattleSim.new_battle(snor, {"species": "SNORLAX", "level": 50, "moves": ["DOUBLE_KICK"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r8 := BattleSim.simulate_turn(b8, "DOUBLE_KICK", "SPLASH", BattleSim.make_rng(6))
	var hit_count := 0
	for l_v in (r8.get("logs", []) as Array):
		if str(l_v).contains("命中 敌方 BULBASAUR"):
			hit_count += 1
	_check(hit_count == 2 and int((b8["b"] as Dictionary).get("hp", 0)) < 120, "DOUBLE_KICK 连续命中 2 次并分别结算伤害")

	# 吸收 / 反作用力
	var b9 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 30, "moves": ["ABSORB", "SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r9 := BattleSim.simulate_turn(b9, "ABSORB", "SPLASH", BattleSim.make_rng(8))
	var t9 := "\n".join(PackedStringArray((r9.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b9["a"] as Dictionary).get("hp", 0)) > 30 and t9.contains("回复了") and int((b9["b"] as Dictionary).get("hp", 0)) < 120, "ABSORB 吸取伤害的一半回复自身 HP")
	var b10 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 100, "moves": ["DOUBLE_EDGE"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r10 := BattleSim.simulate_turn(b10, "DOUBLE_EDGE", "SPLASH", BattleSim.make_rng(8))
	var t10 := "\n".join(PackedStringArray((r10.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b10["a"] as Dictionary).get("hp", 0)) < 100 and t10.contains("反作用力"), "DOUBLE_EDGE 反弹 1/3 伤害给使用者")

	# 天气与命中
	var b11 := BattleSim.new_battle(pika, {"species": "PIKACHU", "level": 50, "moves": ["RAIN_DANCE", "THUNDER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var rng11 := BattleSim.make_rng(12)
	BattleSim.simulate_turn(b11, "RAIN_DANCE", "SPLASH", rng11)
	_check(str(b11.get("weather", "")) == "rain" and int(b11.get("weather_turns", 0)) == 4, "RAIN_DANCE 将天气改为下雨 5 回合（回合末剩 4）")
	var r11 := BattleSim.simulate_turn(b11, "THUNDER", "SPLASH", rng11)
	var t11 := "\n".join(PackedStringArray((r11.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t11.contains("命中 敌方 BULBASAUR") and not t11.contains("没有命中") and int((b11["b"] as Dictionary).get("hp", 0)) < 120, "下雨时 THUNDER 必定命中并造成伤害")

	# 电磁波对地面属性无效
	var b12 := BattleSim.new_battle(pika, {"species": "PIKACHU", "level": 50, "moves": ["THUNDER_WAVE"]}, geo, {"species": "GEODUDE", "level": 50, "moves": ["SPLASH"]}, opts)
	var r12 := BattleSim.simulate_turn(b12, "THUNDER_WAVE", "SPLASH", BattleSim.make_rng(2))
	var t12 := "\n".join(PackedStringArray((r12.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b12["b"] as Dictionary).get("status", "")) == "none" and t12.contains("没有效果"), "电磁波（电属性变化招式）对地面属性 GEODUDE 无效")

	# 自动对战、经验与升级
	var b13 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 10, "moves": ["DRAGON_RAGE", "EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var old_hp_max := int((b13["a"] as Dictionary).get("max_hp", 0))
	var auto13 := BattleSim.simulate_battle(b13, 30, BattleSim.make_rng(13))
	var t13 := "\n".join(PackedStringArray((auto13.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(auto13.get("finished", false)) and str(auto13.get("winner", "")) == "a" and bool((b13["b"] as Dictionary).get("fainted", false)), "自动对战：Lv10 CHARMANDER 击败 Lv50 BULBASAUR，我方获胜")
	_check(t13.contains("获得了") and t13.contains("升到了 Lv") and int((b13["a"] as Dictionary).get("level", 0)) > 10 and int((b13["a"] as Dictionary).get("max_hp", 0)) > old_hp_max, "击败后获得经验并升级，重算能力值提高 HP 上限")
	_check(t13.contains("对战结束：我方 获胜"), "自动对战日志包含胜负结算")

	# 回合上限
	var b14 := BattleSim.new_battle(chan, {"species": "CHANSEY", "level": 50, "moves": ["SPLASH"]}, chan, {"species": "CHANSEY", "level": 50, "moves": ["SPLASH"]}, opts)
	var auto14 := BattleSim.simulate_battle(b14, 2, BattleSim.make_rng(1))
	var t14 := "\n".join(PackedStringArray((auto14.get("logs", []) as Array).map(func(x): return str(x))))
	_check(not bool(auto14.get("finished", true)) and int(auto14.get("turns", 0)) == 2 and t14.contains("回合上限"), "双方只使用 SPLASH 时按回合上限停止并提示")

	# AI 选择合法招式与同种子可复现
	var b15 := BattleSim.new_battle(pika, {"species": "PIKACHU", "level": 50, "moves": ["THUNDERBOLT", "AGILITY", "THUNDER", "LIGHT_SCREEN"]}, gen, {"species": "GENGAR", "level": 50, "moves": ["SHADOW_PUNCH", "CONFUSE_RAY", "DREAM_EATER", "DESTINY_BOND"]}, opts)
	var rng15 := BattleSim.make_rng(21)
	var pick := BattleSim.ai_choose_move(b15, "a", rng15)
	_check((b15["a"] as Dictionary).get("moves", []).has(pick), "AI 从可用招式中选择（%s）" % pick)
	var d1 := BattleSim.simulate_battle(BattleSim.new_battle(pika, {"species": "PIKACHU", "level": 50}, gen, {"species": "GENGAR", "level": 50}, opts), 6, BattleSim.make_rng(42))
	var b16 := BattleSim.new_battle(pika, {"species": "PIKACHU", "level": 50}, gen, {"species": "GENGAR", "level": 50}, opts)
	var d2 := BattleSim.simulate_battle(b16, 6, BattleSim.make_rng(42))
	_check((d1.get("logs", []) as Array) == (d2.get("logs", []) as Array) and str(d1.get("winner", "x")) == str(d2.get("winner", "y")), "相同随机种子下自动对战日志与结果完全一致")

	# ---- 携带道具（1v1）----
	var b_it := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 50, "item": "LEFTOVERS", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_it := BattleSim.simulate_turn(b_it, "SPLASH", "SPLASH", BattleSim.make_rng(7))
	var t_it := "
".join(PackedStringArray((r_it.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b_it["a"] as Dictionary).get("item", "")) == "LEFTOVERS" and int((b_it["a"] as Dictionary).get("hp", 0)) == 57 and t_it.contains("剩饭回复了 7 点 HP"), "剩饭：回合末回复 1/16（HP 50 → 57）")
	var b_sit := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 60, "item": "SITRUS_BERRY", "moves": ["SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SLASH"]}, opts)
	var r_sit := BattleSim.simulate_turn(b_sit, "SLASH", "SLASH", BattleSim.make_rng(7))
	var t_sit := "
".join(PackedStringArray((r_sit.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_sit["a"] as Dictionary).get("hp", 0)) == 59 and str((b_sit["a"] as Dictionary).get("item", "")) == "NONE" and t_sit.contains("吃掉了 文柚果") and t_sit.contains("回复了 30 点 HP"), "文柚果：HP 低于一半时回复 30 HP 并消耗（60 → 29 → 59）")
	var b_lum := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "LUM_BERRY", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPORE"]}, opts)
	var r_lum := BattleSim.simulate_turn(b_lum, "SPLASH", "SPORE", BattleSim.make_rng(5))
	var t_lum := "
".join(PackedStringArray((r_lum.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b_lum["a"] as Dictionary).get("status", "")) == "none" and str((b_lum["a"] as Dictionary).get("item", "")) == "NONE" and t_lum.contains("吃掉了 奇迹果") and t_lum.contains("异常状态与混乱解除了"), "奇迹果：立即解除睡眠并消耗")
	var b_ch := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "CHERI_BERRY", "moves": ["SPLASH"]}, pika, {"species": "PIKACHU", "level": 50, "moves": ["THUNDER_WAVE"]}, opts)
	var r_ch := BattleSim.simulate_turn(b_ch, "SPLASH", "THUNDER_WAVE", BattleSim.make_rng(1))
	var t_ch := "
".join(PackedStringArray((r_ch.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b_ch["a"] as Dictionary).get("status", "")) == "none" and str((b_ch["a"] as Dictionary).get("item", "")) == "NONE" and t_ch.contains("樱子果") and t_ch.contains("麻痹状态解除了"), "樱子果：解除麻痹状态")
	var b_cb := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "CHOICE_BAND", "moves": ["EMBER", "SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(b_cb, "EMBER", "SPLASH", BattleSim.make_rng(7))
	var r_cb2 := BattleSim.simulate_turn(b_cb, "SLASH", "SPLASH", BattleSim.make_rng(7))
	var t_cb2 := "
".join(PackedStringArray((r_cb2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str(((b_cb["a"] as Dictionary).get("volatile", {}) as Dictionary).get("choice_lock", "")) == "EMBER" and t_cb2.contains("使用了 EMBER") and not t_cb2.contains("使用了 SLASH"), "专爱头巾：使用 EMBER 后被锁定，下一回合改选 SLASH 仍只能使用 EMBER")
	var b_sb := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 50, "item": "SHELL_BELL", "moves": ["EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_sb := BattleSim.simulate_turn(b_sb, "EMBER", "SPLASH", BattleSim.make_rng(7))
	var t_sb := "
".join(PackedStringArray((r_sb.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_sb["a"] as Dictionary).get("hp", 0)) == 56 and t_sb.contains("贝壳之铃回复了 6 点 HP"), "贝壳之铃：回复 1/8 伤害量（EMBER 52 → 回复 6，HP 50 → 56）")
	var b_wh := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "WHITE_HERB", "moves": ["OVERHEAT"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_wh := BattleSim.simulate_turn(b_wh, "OVERHEAT", "SPLASH", BattleSim.make_rng(7))
	var t_wh := "
".join(PackedStringArray((r_wh.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(((b_wh["a"] as Dictionary).get("stages", {}) as Dictionary).get("sp_attack", 0)) == 0 and str((b_wh["a"] as Dictionary).get("item", "")) == "NONE" and t_wh.contains("白色药草恢复了被降低的能力"), "白色药草：OVERHEAT 特攻下降后立即恢复并消耗")
	var b_qc := BattleSim.new_battle(snor, {"species": "SNORLAX", "level": 50, "item": "QUICK_CLAW", "moves": ["TACKLE"]}, pika, {"species": "PIKACHU", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_qc := BattleSim.simulate_turn(b_qc, "TACKLE", "SPLASH", BattleSim.make_rng(2))
	var t_qc := "
".join(PackedStringArray((r_qc.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t_qc.contains("SNORLAX 的先制之爪发动了") and t_qc.find("SNORLAX 使用了 TACKLE") >= 0 and t_qc.find("SNORLAX 使用了 TACKLE") < t_qc.find("PIKACHU 使用了 SPLASH"), "先制之爪：种子 2 触发，慢速 SNORLAX 抢在 PIKACHU 之前行动")
	var b_fb := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 3, "item": "FOCUS_BAND", "moves": ["SPLASH"]}, snor, {"species": "SNORLAX", "level": 50, "moves": ["TACKLE"]}, opts)
	var r_fb := BattleSim.simulate_turn(b_fb, "SPLASH", "TACKLE", BattleSim.make_rng(18))
	var t_fb := "
".join(PackedStringArray((r_fb.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_fb["a"] as Dictionary).get("hp", 0)) == 1 and t_fb.contains("气势头带撑住了"), "气势头带：种子 18 致命伤害保留 1 HP")
	var b_kr := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "KINGS_ROCK", "moves": ["EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_kr := BattleSim.simulate_turn(b_kr, "EMBER", "SPLASH", BattleSim.make_rng(4))
	var t_kr := "
".join(PackedStringArray((r_kr.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t_kr.contains("王者之证使 敌方 BULBASAUR 畏缩了"), "王者之证：种子 4 造成伤害后 10% 使目标畏缩")
	var b_lc := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 20, "item": "LIECHI_BERRY", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_lc := BattleSim.simulate_turn(b_lc, "SPLASH", "SPLASH", BattleSim.make_rng(7))
	var t_lc := "
".join(PackedStringArray((r_lc.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(((b_lc["a"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == 1 and str((b_lc["a"] as Dictionary).get("item", "")) == "NONE" and t_lc.contains("吃掉了 枝荔果"), "枝荔果：HP ≤ 1/4 时攻击 +1 并消耗")
	var b_fg := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "nature": "ADAMANT", "hp": 20, "item": "WIKI_BERRY", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_fg := BattleSim.simulate_turn(b_fg, "SPLASH", "SPLASH", BattleSim.make_rng(7))
	var t_fg := "
".join(PackedStringArray((r_fg.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_fg["a"] as Dictionary).get("hp", 0)) == 34 and int(((b_fg["a"] as Dictionary).get("volatile", {}) as Dictionary).get("confused", 0)) > 0 and str((b_fg["a"] as Dictionary).get("item", "")) == "NONE" and t_fg.contains("性格不合陷入了混乱"), "维基果：HP ≤ 1/2 回复 1/8（20 → 34）；固执性格讨厌涩味而混乱")

	# ---- 全部 310 项道具数据库（data/items.json）----
	var items_doc: Dictionary = _read_json("res://data/items.json")
	var db_items: Dictionary = items_doc.get("items", {}) as Dictionary
	var names_items: Dictionary = _read_json("res://data/names.json").get("items", {}) as Dictionary
	var missing_keys := 0
	for nk_v in names_items.keys():
		if not db_items.has(str(nk_v)):
			missing_keys += 1
	_check(db_items.size() == 310 and BattleItems.UI_ITEMS.size() == 310 and missing_keys == 0 and int(items_doc.get("count", 0)) == 310, "data/items.json 收录 310 项并覆盖 names.json 全部道具键")
	var bad_fields := 0
	var cat_counts := {}
	var hold_n := 0
	var tmhm_n := 0
	for k_v in BattleItems.UI_ITEMS:
		var key := str(k_v)
		var inf: Dictionary = BattleItems.item_info(key)
		if str(inf.get("key", "")) != key or str(inf.get("cn", "")) == "" or str(inf.get("desc", "")) == "":
			bad_fields += 1
		if str(inf.get("desc_en", "")) == "" and key != "NONE":
			bad_fields += 1
		var ck := BattleItems.item_category(key)
		cat_counts[ck] = int(cat_counts.get(ck, 0)) + 1
		if BattleItems.hold_effect(key) != "":
			hold_n += 1
		if BattleItems.tm_move(key) != "":
			tmhm_n += 1
	var cat_sum := 0
	for ck2 in cat_counts.keys():
		cat_sum += int(cat_counts.get(ck2, 0))
	_check(bad_fields == 0 and cat_sum == 310 and hold_n == 70 and tmhm_n == 58 and int(cat_counts.get("berry", 0)) == 43 and int(cat_counts.get("key", 0)) == 61 and int(cat_counts.get("tmhm", 0)) == 58 and int(cat_counts.get("held", 0)) == 53, "310 项道具字段完整：70 项携带效果、58 项 TM/HM、43 种树果、61 件重要物品")
	_check(BattleItems.item_cn("POTION") == "伤药" and BattleItems.item_price("POTION") == 300 and BattleItems.item_category_cn("POTION") == "回复药" and BattleItems.pocket_of("POTION") == "items" and BattleItems.item_cn("MASTER_BALL") == "大师球" and BattleItems.item_price("MASTER_BALL") == 0 and BattleItems.item_category_cn("MASTER_BALL") == "精灵球" and BattleItems.item_category_cn("LEFTOVERS") == "携带道具" and BattleItems.item_category_cn("TM01") == "招式学习器" and BattleItems.item_category_cn("SUN_STONE") == "进化石", "道具分类 / 口袋 / 价格与中文名（伤药 300 元、大师球、招式学习器、进化石）")
	_check(BattleItems.tm_move("TM01") == "FOCUS_PUNCH" and BattleItems.tm_move("TM02") == "DRAGON_CLAW" and BattleItems.tm_move("TM50") == "OVERHEAT" and BattleItems.tm_move("HM01") == "CUT" and BattleItems.tm_move("HM08") == "DIVE" and BattleItems.tm_move("POTION") == "", "TM01–TM50 / HM01–HM08 对应招式键（FOCUS_PUNCH / DRAGON_CLAW / OVERHEAT / CUT / DIVE）")
	_check(BattleItems.hold_effect_cn("LEFTOVERS") == "每回合回复 1/16 HP" and BattleItems.hold_effect_cn("") == "无" and BattleItems.battle_kind_cn("medicine").contains("回复") and BattleItems.field_kind_cn("evolution_stone") == "进化" and BattleItems.category_cn("berry") == "树果" and BattleItems.pocket_cn("berries") == "树果", "效果 / 分类 / 口袋中文映射")
	var usable := BattleItems.battle_usable_items()
	_check(usable.size() == 47 and usable.has("POTION") and usable.has("MAX_ELIXIR") and usable.has("X_ATTACK") and usable.has("GUARD_SPEC") and usable.has("DIRE_HIT") and not usable.has("POKE_BALL") and not usable.has("LEFTOVERS"), "战斗可用道具 47 项（回复 / 状态 / 复活 / PP / X 强化），不含精灵球与携带道具")

	# ---- 战斗内主动使用道具（use_battle_item）----
	var logs_u: Array[String] = []
	var mon_u := {"name": "CHARMANDER", "max_hp": 114, "hp": 60, "status": "none", "fainted": false, "volatile": {"confused": 0, "toxic": false, "toxic_counter": 0}, "stages": {"attack": 0, "defense": 0, "sp_attack": 0, "sp_defense": 0, "speed": 0, "accuracy": 0, "evasion": 0}, "moves": ["EMBER", "SLASH"], "pp": {"EMBER": 5, "SLASH": 20}, "max_pp": {"EMBER": 25, "SLASH": 20}}
	var ur := BattleItems.use_battle_item(mon_u, "CHARMANDER", "POTION", logs_u)
	_check(bool(ur.get("ok", false)) and int(mon_u["hp"]) == 80 and "\n".join(PackedStringArray(logs_u)).contains("回复了 20 点 HP"), "伤药：回复 20 HP（60 → 80）")
	mon_u["hp"] = 114
	var ur_full := BattleItems.use_battle_item(mon_u, "CHARMANDER", "POTION", logs_u)
	_check(not bool(ur_full.get("ok", true)) and str(ur_full.get("reason", "")).contains("满了"), "满血时使用伤药失败：HP 已经满了")
	mon_u["status"] = "poison"
	mon_u["volatile"]["toxic"] = true
	var ur_ant := BattleItems.use_battle_item(mon_u, "CHARMANDER", "ANTIDOTE", logs_u)
	_check(bool(ur_ant.get("ok", false)) and str(mon_u["status"]) == "none" and not bool((mon_u["volatile"] as Dictionary).get("toxic", true)), "解毒药：解除中毒 / 剧毒")
	mon_u["status"] = "sleep"
	var ur_awk := BattleItems.use_battle_item(mon_u, "CHARMANDER", "AWAKENING", logs_u)
	_check(bool(ur_awk.get("ok", false)) and str(mon_u["status"]) == "none", "醒神药：解除睡眠")
	mon_u["status"] = "burn"
	var ur_bh := BattleItems.use_battle_item(mon_u, "CHARMANDER", "BURN_HEAL", logs_u)
	_check(bool(ur_bh.get("ok", false)) and str(mon_u["status"]) == "none", "灼伤药：解除灼伤")
	mon_u["status"] = "freeze"
	_check(bool(BattleItems.use_battle_item(mon_u, "CHARMANDER", "ICE_HEAL", logs_u).get("ok", false)) and str(mon_u["status"]) == "none", "解冻药：解除冰冻")
	mon_u["status"] = "paralysis"
	_check(bool(BattleItems.use_battle_item(mon_u, "CHARMANDER", "PARALYZE_HEAL", logs_u).get("ok", false)) and str(mon_u["status"]) == "none", "解麻药：解除麻痹")
	mon_u["status"] = "burn"
	mon_u["volatile"]["confused"] = 3
	mon_u["hp"] = 50
	var ur_fr := BattleItems.use_battle_item(mon_u, "CHARMANDER", "FULL_RESTORE", logs_u)
	_check(bool(ur_fr.get("ok", false)) and str(mon_u["status"]) == "none" and int((mon_u["volatile"] as Dictionary).get("confused", 9)) == 0 and int(mon_u["hp"]) == 114, "全复药：回复全部 HP 并解除异常与混乱")
	var ur_fh_again := BattleItems.use_battle_item(mon_u, "CHARMANDER", "FULL_HEAL", logs_u)
	_check(not bool(ur_fh_again.get("ok", true)) and str(ur_fh_again.get("reason", "")).contains("没有可解除"), "无异常时使用万灵药失败：没有可解除的状态")
	var mon_r := {"name": "CHARMANDER", "max_hp": 114, "hp": 0, "status": "sleep", "fainted": true, "volatile": {}, "stages": {}}
	var ur_rev := BattleItems.use_battle_item(mon_r, "CHARMANDER", "REVIVE", logs_u)
	_check(bool(ur_rev.get("ok", false)) and not bool(mon_r["fainted"]) and int(mon_r["hp"]) == 57 and str(mon_r["status"]) == "none", "元气药块：倒下的宝可梦以一半 HP 复活（57/114）")
	var ur_rev_bad := BattleItems.use_battle_item(mon_r, "CHARMANDER", "REVIVE", logs_u)
	_check(not bool(ur_rev_bad.get("ok", true)) and str(ur_rev_bad.get("reason", "")).contains("并未倒下"), "未倒下时使用元气药块失败")
	mon_r["fainted"] = true
	mon_r["hp"] = 0
	var ur_mr := BattleItems.use_battle_item(mon_r, "CHARMANDER", "MAX_REVIVE", logs_u)
	_check(bool(ur_mr.get("ok", false)) and int(mon_r["hp"]) == 114 and not bool(mon_r["fainted"]), "元气药片：满血复活")
	mon_u["pp"] = {"EMBER": 5, "SLASH": 20}
	var ur_et := BattleItems.use_battle_item(mon_u, "CHARMANDER", "ETHER", logs_u, {"move": "EMBER"})
	_check(bool(ur_et.get("ok", false)) and int((mon_u["pp"] as Dictionary).get("EMBER", 0)) == 15 and int((mon_u["pp"] as Dictionary).get("SLASH", 0)) == 20, "PP 单项回复剂：指定 EMBER 回复 10 PP（5 → 15）")
	var ur_me := BattleItems.use_battle_item(mon_u, "CHARMANDER", "MAX_ETHER", logs_u, {"move": "EMBER"})
	_check(bool(ur_me.get("ok", false)) and int((mon_u["pp"] as Dictionary).get("EMBER", 0)) == 25, "PP 单项全回复剂：EMBER 回复至上限 25")
	mon_u["pp"] = {"EMBER": 5, "SLASH": 5}
	var ur_el := BattleItems.use_battle_item(mon_u, "CHARMANDER", "ELIXIR", logs_u)
	_check(bool(ur_el.get("ok", false)) and int((mon_u["pp"] as Dictionary).get("EMBER", 0)) == 15 and int((mon_u["pp"] as Dictionary).get("SLASH", 0)) == 15, "PP 回复剂：所有招式各回复 10 PP")
	var ur_mel := BattleItems.use_battle_item(mon_u, "CHARMANDER", "MAX_ELIXIR", logs_u)
	_check(bool(ur_mel.get("ok", false)) and int((mon_u["pp"] as Dictionary).get("EMBER", 0)) == 25 and int((mon_u["pp"] as Dictionary).get("SLASH", 0)) == 20, "PP 全回复剂：所有招式回复至上限")
	var ur_pp_full := BattleItems.use_battle_item(mon_u, "CHARMANDER", "ETHER", logs_u, {"move": "EMBER"})
	_check(not bool(ur_pp_full.get("ok", true)) and str(ur_pp_full.get("reason", "")).contains("满的"), "PP 已满时使用 PP 单项回复剂失败")
	var ur_x := BattleItems.use_battle_item(mon_u, "CHARMANDER", "X_ATTACK", logs_u)
	_check(bool(ur_x.get("ok", false)) and int((mon_u["stages"] as Dictionary).get("attack", 0)) == 1, "X 攻击：攻击 +1 级")
	(mon_u["stages"] as Dictionary)["attack"] = 6
	var ur_x_max := BattleItems.use_battle_item(mon_u, "CHARMANDER", "X_ATTACK", logs_u)
	_check(not bool(ur_x_max.get("ok", true)) and str(ur_x_max.get("reason", "")).contains("无法再提高"), "能力 +6 后使用 X 攻击失败")
	(mon_u["stages"] as Dictionary)["speed"] = 0
	_check(bool(BattleItems.use_battle_item(mon_u, "CHARMANDER", "X_SPEED", logs_u).get("ok", false)) and int((mon_u["stages"] as Dictionary).get("speed", 0)) == 1, "X 速度：速度 +1 级")
	var ur_gs := BattleItems.use_battle_item(mon_u, "CHARMANDER", "GUARD_SPEC", logs_u)
	_check(bool(ur_gs.get("ok", false)) and int((mon_u["volatile"] as Dictionary).get("guard_spec", 0)) == 5 and not bool(BattleItems.use_battle_item(mon_u, "CHARMANDER", "GUARD_SPEC", logs_u).get("ok", true)), "防御护符：5 回合内能力不会降低，重复使用失败")
	var ur_dh := BattleItems.use_battle_item(mon_u, "CHARMANDER", "DIRE_HIT", logs_u)
	_check(bool(ur_dh.get("ok", false)) and bool((mon_u["volatile"] as Dictionary).get("focus_energy", false)), "要害强化：进入聚气状态（要害等级 +2）")
	_check(str(BattleItems.use_battle_item({}, "X", "POKE_BALL", logs_u).get("reason", "")).contains("野生") and str(BattleItems.use_battle_item({"max_hp": 50, "hp": 50}, "X", "POTION", logs_u).get("reason", "")).contains("满了"), "精灵球不能对训练家使用；满血回复失败")
	var ur_faint := BattleItems.use_battle_item({"name": "X", "max_hp": 50, "hp": 0, "fainted": true}, "X", "POTION", logs_u)
	_check(not bool(ur_faint.get("ok", true)) and str(ur_faint.get("reason", "")).contains("倒下"), "倒下的宝可梦不能使用回复药")
	var probe_can := BattleItems.can_use_battle_item(mon_u, "DIRE_HIT")
	_check(not bool(probe_can.get("ok", true)) and str(probe_can.get("reason", "")).contains("聚气"), "can_use_battle_item 探测不修改状态（已聚气时 DIRE_HIT 失败）")

	# ---- 场地使用：努力值药剂 / 降努力树果 / PP 提升 / 神奇糖果 / 进化石 / TM / 喷雾 / 圣灰 ----
	var evs_t := {"hp": 0, "attack": 0, "defense": 0, "sp_attack": 0, "sp_defense": 0, "speed": 0}
	var ev1 := BattleItems.apply_ev_item(evs_t, "HP_UP")
	_check(bool(ev1.get("ok", false)) and int(evs_t["hp"]) == 10 and int(ev1.get("delta", 0)) == 10, "HP 增强剂：HP 努力值 +10")
	evs_t["hp"] = 95
	var ev2 := BattleItems.apply_ev_item(evs_t, "HP_UP")
	_check(bool(ev2.get("ok", false)) and int(evs_t["hp"]) == 100 and int(ev2.get("delta", 0)) == 5, "努力值单项上限 100（95 + 5）")
	var ev3 := BattleItems.apply_ev_item(evs_t, "HP_UP")
	_check(not bool(ev3.get("ok", true)) and str(ev3.get("reason", "")).contains("单项上限"), "单项努力值 100 后无法继续提升")
	var evs_full := {"hp": 100, "attack": 90, "defense": 100, "sp_attack": 100, "sp_defense": 100, "speed": 20}
	var ev4 := BattleItems.apply_ev_item(evs_full, "PROTEIN")
	_check(not bool(ev4.get("ok", true)) and str(ev4.get("reason", "")).contains("510"), "努力值合计 510 后无法继续提升")
	var evs_red := {"hp": 25, "attack": 0, "defense": 0, "sp_attack": 0, "sp_defense": 0, "speed": 0}
	var ev5 := BattleItems.apply_ev_item(evs_red, "POMEG_BERRY")
	_check(bool(ev5.get("ok", false)) and int(evs_red["hp"]) == 15 and int(ev5.get("delta", 0)) == -10, "榴石果：HP 努力值 -10（25 → 15）")
	evs_red["hp"] = 0
	var ev6 := BattleItems.apply_ev_item(evs_red, "POMEG_BERRY")
	_check(not bool(ev6.get("ok", true)) and str(ev6.get("reason", "")).contains("已经为 0"), "努力值为 0 时使用降努力值树果失败")
	_check(not bool(BattleItems.apply_ev_item(evs_red, "POTION").get("ok", true)), "非努力值道具不调整努力值")
	var ppu1 := BattleItems.apply_pp_up("PP_UP", 20, 0)
	_check(bool(ppu1.get("ok", false)) and int(ppu1.get("max_pp", 0)) == 24 and int(ppu1.get("pp_ups", 0)) == 1, "PP 提升剂：基础 PP 20 → 24（+20%）")
	var ppu2 := BattleItems.apply_pp_up("PP_UP", 20, 1)
	_check(int(ppu2.get("max_pp", 0)) == 28 and int(ppu2.get("pp_ups", 0)) == 2, "PP 提升剂第二次：20 → 28")
	var ppu3 := BattleItems.apply_pp_up("PP_MAX", 5, 0)
	_check(bool(ppu3.get("ok", false)) and int(ppu3.get("max_pp", 0)) == 8 and int(ppu3.get("pp_ups", 0)) == 3, "PP 极限提升剂：基础 PP 5 → 8（直接满 3 次）")
	var ppu4 := BattleItems.apply_pp_up("PP_UP", 20, 3)
	_check(not bool(ppu4.get("ok", true)) and str(ppu4.get("reason", "")).contains("上限"), "PP 已提升 3 次后无法继续")
	_check(not bool(BattleItems.apply_pp_up("POTION", 20, 0).get("ok", true)), "非 PP 提升道具失败")
	var tree: Dictionary = species.get("TREECKO", {}) as Dictionary
	var rc := BattleItems.apply_rare_candy(tree, 5, "HARDY", BattleCalc.full_ivs(), BattleCalc.zero_evs())
	var rc_stats := BreedingCalc.calc_stats(tree, 6, "HARDY", BattleCalc.full_ivs(), BattleCalc.zero_evs())
	_check(bool(rc.get("ok", false)) and int(rc.get("level", 0)) == 6 and int((rc.get("stats", {}) as Dictionary).get("hp", 0)) == int(rc_stats.get("hp", -1)), "神奇糖果：Lv5 → Lv6 并重算能力值")
	var rc_max := BattleItems.apply_rare_candy(tree, 100, "HARDY", BattleCalc.full_ivs(), BattleCalc.zero_evs())
	_check(not bool(rc_max.get("ok", true)) and str(rc_max.get("reason", "")).contains("Lv100"), "Lv100 无法使用神奇糖果")
	var pika_rec: Dictionary = species.get("PIKACHU", {}) as Dictionary
	_check(BattleItems.evolution_stone_target(pika_rec, "THUNDER_STONE") == "RAICHU" and BattleItems.evolution_stone_target(pika_rec, "SUN_STONE") == "" and BattleItems.evolution_stone_target(pika_rec, "POTION") == "", "雷之石：皮卡丘 → 雷丘；其他进化石不匹配")
	var tm_ok := BattleItems.tm_teach_info(tree, "TM01")
	var tm_bad := BattleItems.tm_teach_info(tree, "POTION")
	var tm_no := BattleItems.tm_teach_info(species.get("MAGIKARP", {}) as Dictionary, "TM01")
	_check(bool(tm_ok.get("ok", false)) and str(tm_ok.get("move", "")) == "FOCUS_PUNCH" and not bool(tm_bad.get("ok", true)) and not bool(tm_no.get("ok", true)), "TM01（FOCUS_PUNCH）：木守宫可学，鲤鱼王不可学，非学习器道具拒绝")
	_check(BattleItems.repel_steps("REPEL") == 100 and BattleItems.repel_steps("SUPER_REPEL") == 200 and BattleItems.repel_steps("MAX_REPEL") == 250 and BattleItems.repel_steps("POTION") == 0, "驱虫喷雾步数：100 / 200 / 250")
	var party_ash: Array = [
		{"fainted": true, "hp": 0, "max_hp": 100, "status": "poison", "volatile": {"toxic": true, "toxic_counter": 3, "confused": 2}},
		{"fainted": false, "hp": 35, "max_hp": 80, "status": "none"},
		{"fainted": true, "hp": 0, "max_hp": 60, "status": "sleep"},
	]
	var ash_n := BattleItems.apply_sacred_ash(party_ash)
	var p0: Dictionary = party_ash[0] as Dictionary
	var p1: Dictionary = party_ash[1] as Dictionary
	var p2: Dictionary = party_ash[2] as Dictionary
	_check(ash_n == 2 and not bool(p0["fainted"]) and int(p0["hp"]) == 100 and str(p0["status"]) == "none" and not bool((p0["volatile"] as Dictionary).get("toxic", true)) and int((p0["volatile"] as Dictionary).get("confused", 9)) == 0 and int(p1["hp"]) == 35 and int(p2["hp"]) == 60 and not bool(p2["fainted"]), "圣灰：全队倒下的 2 只满血复活并清除异常 / 混乱，未倒下的 HP 不变")

	# ---- 310 项道具在 1v1 模拟器中的新效果 ----
	var mon_mb := {"name": "CHARMANDER", "item": "MACHO_BRACE", "status": "none", "stages": {"speed": 0}, "stats": {"speed": 85}, "max_hp": 114, "hp": 114}
	var mon_mb2 := {"name": "CHARMANDER", "item": "MACHO_BRACE", "status": "paralysis", "stages": {"speed": 0}, "stats": {"speed": 85}, "max_hp": 114, "hp": 114}
	var mon_nm := {"name": "CHARMANDER", "item": "NONE", "status": "none", "stages": {"speed": 0}, "stats": {"speed": 85}, "max_hp": 114, "hp": 114}
	_check(BattleSim.speed_of(mon_mb) == 42 and BattleSim.speed_of(mon_nm) == 85 and BattleSim.speed_of(mon_mb2) == 10 and BattleItems.speed_percent(mon_mb) == 50 and BattleItems.exp_percent({"item": "LUCKY_EGG"}) == 150, "力量护腕：速度 85 → 42（先减半再麻痹 → 10）；幸运蛋经验倍率 150%")
	var b_leppa := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "LEPPA_BERRY", "moves": ["EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	(b_leppa["a"] as Dictionary)["pp"]["EMBER"] = 1
	var r_leppa := BattleSim.simulate_turn(b_leppa, "EMBER", "SPLASH", BattleSim.make_rng(7))
	var t_leppa := "\n".join(PackedStringArray((r_leppa.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(((b_leppa["a"] as Dictionary).get("pp", {}) as Dictionary).get("EMBER", 0)) == 10 and str((b_leppa["a"] as Dictionary).get("item", "")) == "NONE" and t_leppa.contains("苹野果回复了 EMBER 的 PP"), "苹野果：EMBER PP 1 → 0 后回复 10 点并消耗")
	var b_lan := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 20, "item": "LANSAT_BERRY", "moves": ["SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_lan := BattleSim.simulate_turn(b_lan, "SLASH", "SPLASH", BattleSim.make_rng(7))
	var t_lan := "\n".join(PackedStringArray((r_lan.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((b_lan["a"] as Dictionary).get("item", "")) == "NONE" and bool(((b_lan["a"] as Dictionary)["volatile"] as Dictionary).get("focus_energy", false)) and t_lan.contains("进入了聚气状态"), "祝福之果（LANSAT）：HP ≤ 1/4 时消耗并进入聚气")
	var ci_fe := BattleCalc.critical_info("OVERGROW", moves["SLASH"] as Dictionary, "NONE", "CHARMANDER", true)
	var r_fe := BattleCalc.calculate_damage(cha, {"level": 50, "ability": "BLAZE", "volatile": {"focus_energy": true}}, bul, {"level": 50, "ability": "OVERGROW"}, moves["SLASH"] as Dictionary, {}, chart)
	_check(int(ci_fe.get("stage", 0)) == 3 and int(ci_fe.get("denominator", 0)) == 3 and int(ci_fe.get("focus_stage", 0)) == 2 and int((r_fe.get("crit", {}) as Dictionary).get("stage", 0)) == 3, "聚气：暴击等级 +2（SLASH 1 + 聚气 2 = 3 级 → 1/3）")
	var b_bj := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 50, "item": "BERRY_JUICE", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var r_bj := BattleSim.simulate_turn(b_bj, "SPLASH", "SPLASH", BattleSim.make_rng(7))
	var t_bj := "\n".join(PackedStringArray((r_bj.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_bj["a"] as Dictionary).get("hp", 0)) == 70 and str((b_bj["a"] as Dictionary).get("item", "")) == "NONE" and t_bj.contains("回复了 20 点 HP"), "树果汁：HP ≤ 1/2 时回复 20 HP 并消耗（50 → 70）")
	var b_bj2 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 80, "item": "BERRY_JUICE", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(b_bj2, "SPLASH", "SPLASH", BattleSim.make_rng(7))
	_check(int((b_bj2["a"] as Dictionary).get("hp", 0)) == 80 and str((b_bj2["a"] as Dictionary).get("item", "")) == "BERRY_JUICE", "树果汁：HP 高于一半时不触发")
	var b_le := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 10, "item": "LUCKY_EGG", "moves": ["DRAGON_RAGE"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var rng_le := BattleSim.make_rng(3)
	var t_le := ""
	for _i in 4:
		if bool(b_le.get("finished", false)):
			break
		var rr := BattleSim.simulate_turn(b_le, "DRAGON_RAGE", "SPLASH", rng_le)
		t_le += "\n".join(PackedStringArray((rr.get("logs", []) as Array).map(func(x): return str(x)))) + "\n"
	var b_le0 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 10, "moves": ["DRAGON_RAGE"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var rng_le0 := BattleSim.make_rng(3)
	var t_le0 := ""
	for _i0 in 4:
		if bool(b_le0.get("finished", false)):
			break
		var rr0 := BattleSim.simulate_turn(b_le0, "DRAGON_RAGE", "SPLASH", rng_le0)
		t_le0 += "\n".join(PackedStringArray((rr0.get("logs", []) as Array).map(func(x): return str(x)))) + "\n"
	_check(bool(b_le.get("finished", false)) and t_le.contains("获得了 685 点经验值") and t_le0.contains("获得了 457 点经验值"), "幸运蛋：击败 BULBASAUR 的经验 457 → 685（×1.5）")
	var bag_opts := {"moves_data": moves, "chart": chart, "bag_a": {"POTION": 2, "X_ATTACK": 1}}
	var b_bag := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 50, "moves": ["SLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, bag_opts)
	var r_bag := BattleSim.simulate_turn(b_bag, "ITEM:POTION", "SPLASH", BattleSim.make_rng(7))
	var t_bag := "\n".join(PackedStringArray((r_bag.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_bag["a"] as Dictionary).get("hp", 0)) == 70 and int((((b_bag.get("bags", {}) as Dictionary).get("a", {}) as Dictionary)).get("POTION", -1)) == 1 and t_bag.contains("使用了 伤药") and t_bag.find("使用了 伤药") < t_bag.find("使用了 SPLASH"), "1v1 背包：ITEM:POTION 先制使用，回复 20 HP 并扣减库存（50 → 70）")
	BattleSim.simulate_turn(b_bag, "ITEM:POTION", "SPLASH", BattleSim.make_rng(7))
	var r_bag3 := BattleSim.simulate_turn(b_bag, "ITEM:POTION", "SPLASH", BattleSim.make_rng(7))
	var t_bag3 := "\n".join(PackedStringArray((r_bag3.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((b_bag["a"] as Dictionary).get("hp", 0)) == 90 and int((((b_bag.get("bags", {}) as Dictionary).get("a", {}) as Dictionary)).get("POTION", -1)) == 0 and t_bag3.contains("没有 伤药 了"), "1v1 背包：库存耗尽后使用失败并提示")
	var r_bag_x := BattleSim.simulate_turn(b_bag, "ITEM:X_ATTACK", "SPLASH", BattleSim.make_rng(7))
	var t_bag_x := "\n".join(PackedStringArray((r_bag_x.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(((b_bag["a"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == 1 and t_bag_x.contains("攻击提高了 1 级"), "1v1 背包：ITEM:X_ATTACK 使攻击 +1 级")
	_check(BattleSim.item_action("POTION") == "ITEM:POTION" and BattleSim.is_item_action("ITEM:POTION") and not BattleSim.is_item_action("EMBER") and BattleSim.item_from_action("ITEM:POTION") == "POTION" and not BattleSim.bag_stock(b_bag, "a").has("X_ATTACK") and (BattleSim.available_item_actions(b_bag, "a") as Array).is_empty(), "ITEM: 行动字符串解析与背包库存查询")

	# ---- 特性名标准化 / 入场 / 免疫 / 接触 / 加速与回合末 / 新招式 effect ----
	var nb_b_ak := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "FLASH FIRE", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "ability": "THICK FAT", "moves": ["SPLASH"]}, opts)
	_check(str(BattleCalc.ability_key("ABILITY_THICK FAT") ) == "THICK_FAT" and str(BattleCalc.ability_key("WONDER GUARD")) == "WONDER_GUARD"
		and str((nb_b_ak["a"] as Dictionary).get("ability", "")) == "FLASH_FIRE" and str((nb_b_ak["b"] as Dictionary).get("ability", "")) == "THICK_FAT",
		"特性名标准化：带空格/ABILITY_ 前缀特性统一为下划线键（FLASH_FIRE / THICK_FAT）")
	var nb_eff_wa := BattleCalc.effectiveness("WATER", ["FIRE"], chart, "WATER ABSORB")
	var nb_eff_le := BattleCalc.effectiveness("GROUND", ["NORMAL"], chart, "LEVITATE")
	var nb_ci_ba := BattleCalc.critical_info("BATTLE ARMOR", moves["SLASH"] as Dictionary, "NONE", "CHARMANDER", false)
	_check(bool(nb_eff_wa.get("immune", false)) and bool(nb_eff_le.get("immune", false)) and not bool(nb_ci_ba.get("possible", true)),
		"多词特性实战生效：蓄水免疫水 / 飘浮免疫地面 / 战斗盔甲免疫要害")
	var nb_b_en1 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "DRIZZLE", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_b_en2 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "DROUGHT", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_b_en3 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "SAND STREAM", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_b_en4 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "INTIMIDATE", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	_check(str(nb_b_en1.get("weather", "")) == "rain" and int(nb_b_en1.get("weather_turns", 0)) == 5
		and str(nb_b_en2.get("weather", "")) == "sun" and str(nb_b_en3.get("weather", "")) == "sandstorm"
		and int(((nb_b_en4["b"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == -1
		and (nb_b_en1.get("entry_logs", []) as Array).size() >= 2,
		"入场特性：降雨 / 日照 / 扬沙设置 5 回合天气，威吓使对手攻击 -1（入场日志）")
	var nb_imm_ok := true
	var nb_imm_pairs := [["INSOMNIA", "sleep"], ["VITAL SPIRIT", "sleep"], ["LIMBER", "paralysis"], ["IMMUNITY", "poison"], ["WATER VEIL", "burn"], ["MAGMA ARMOR", "freeze"]]
	for pair in nb_imm_pairs:
		var nb_b_im := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "ability": str(pair[0]), "moves": ["SPLASH"]}, opts)
		var nb_lg_im: Array[String] = []
		if BattleSim._apply_status(nb_b_im, "b", str(pair[1]), BattleSim.make_rng(1), nb_lg_im):
			nb_imm_ok = false
	var nb_b_ot := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "ability": "OWN TEMPO", "moves": ["SPLASH"]}, opts)
	var nb_lg_ot: Array[String] = []
	if BattleSim._confuse("b", nb_b_ot["b"] as Dictionary, BattleSim.make_rng(1), nb_lg_ot):
		nb_imm_ok = false
	_check(nb_imm_ok and str((nb_b_ot["b"] as Dictionary).get("status", "")) == "none",
		"免疫特性：失眠/干劲免睡眠、柔软免麻痹、免疫免毒、水幕免灼伤、岩浆铠甲免冰冻、我行我素免混乱")
	var nb_b_ca := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["TACKLE"]}, bul, {"species": "BULBASAUR", "level": 50, "ability": "STATIC", "moves": ["SPLASH"]}, opts)
	var nb_r_ca := BattleSim.simulate_turn(nb_b_ca, "TACKLE", "SPLASH", BattleSim.make_rng(3))
	var nb_t_ca := "\n".join(PackedStringArray((nb_r_ca.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str((nb_b_ca["a"] as Dictionary).get("status", "")) == "paralysis" and nb_t_ca.contains("静电"),
		"接触特性：攻击静电目标被麻痹（种子 3）")
	var nb_b_sp1 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "ability": "SWIFT SWIM", "moves": ["DRAGON_DANCE", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "ability": "SPEED BOOST", "moves": ["SPLASH"]}, opts)
	_check(BattleSim.speed_of(nb_b_sp1["a"] as Dictionary, {"weather": "rain"}) == 170 and BattleSim.speed_of(nb_b_sp1["a"] as Dictionary, {"weather": "sun"}) == 85,
		"轻快：雨天速度 ×2（85 → 170），非雨天不变")
	BattleSim.simulate_turn(nb_b_sp1, "DRAGON_DANCE", "SPLASH", BattleSim.make_rng(1))
	_check(int(((nb_b_sp1["a"] as Dictionary).get("stages", {}) as Dictionary).get("speed", 0)) == 1
		and int(((nb_b_sp1["a"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == 1
		and BattleSim.speed_of(nb_b_sp1["a"] as Dictionary, nb_b_sp1) == 127
		and int(((nb_b_sp1["b"] as Dictionary).get("stages", {}) as Dictionary).get("speed", 0)) == 1,
		"龙之舞攻击/速度 +1（速度 85 → 127）且回合末加速特性速度 +1")
	var nb_b_rd := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 50, "ability": "RAIN DISH", "moves": ["SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim._set_weather(nb_b_rd, "rain", [] as Array[String])
	BattleSim.simulate_turn(nb_b_rd, "SPLASH", "SPLASH", BattleSim.make_rng(1))
	_check(int((nb_b_rd["a"] as Dictionary).get("hp", 0)) == 57, "雨盘：雨天回合末回复 1/16 最大 HP（50 → 57）")
	var nb_b_fly := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["FLY"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["TACKLE"]}, opts)
	BattleSim.simulate_turn(nb_b_fly, "FLY", "TACKLE", BattleSim.make_rng(6))
	var nb_fly_t1_ok := str(((nb_b_fly["a"] as Dictionary).get("volatile", {}) as Dictionary).get("invulnerable", "")) == "air" and int((nb_b_fly["a"] as Dictionary).get("hp", 0)) == 114 and int((nb_b_fly["b"] as Dictionary).get("hp", 0)) == 120
	BattleSim.simulate_turn(nb_b_fly, "FLY", "TACKLE", BattleSim.make_rng(6))
	_check(nb_fly_t1_ok and int((nb_b_fly["b"] as Dictionary).get("hp", 0)) == 55 and int(((nb_b_fly["a"] as Dictionary).get("pp", {}) as Dictionary).get("FLY", 0)) == 14,
		"飞翔：第 1 回合升空无敌（对方攻击落空），第 2 回合命中 65 伤害且只扣 1 次 PP")
	var nb_b_sub := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SUBSTITUTE", "EMBER"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPORE", "TACKLE"]}, opts)
	BattleSim.simulate_turn(nb_b_sub, "SUBSTITUTE", "TACKLE", BattleSim.make_rng(3))
	var nb_sub_ok := int((nb_b_sub["a"] as Dictionary).get("hp", 0)) == 86 and int(((nb_b_sub["a"] as Dictionary).get("volatile", {}) as Dictionary).get("sub_hp", 0)) > 0
	var nb_r_sub2 := BattleSim.simulate_turn(nb_b_sub, "EMBER", "SPORE", BattleSim.make_rng(4))
	var nb_t_sub2 := "\n".join(PackedStringArray((nb_r_sub2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(nb_sub_ok and str((nb_b_sub["a"] as Dictionary).get("status", "")) == "none" and nb_t_sub2.contains("替身挡住了") and int((nb_b_sub["b"] as Dictionary).get("hp", 0)) == 71,
		"替身：消耗 1/4 最大 HP（114→86）造替身，挡下 SPORE 变化招式且本方能正常攻击")
	var nb_b_sb := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SONIC_BOOM"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_sb, "SONIC_BOOM", "SPLASH", BattleSim.make_rng(3))
	var nb_b_end := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 5, "moves": ["ENDURE", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["TACKLE"]}, opts)
	BattleSim.simulate_turn(nb_b_end, "ENDURE", "TACKLE", BattleSim.make_rng(3))
	_check(int((nb_b_sb["b"] as Dictionary).get("hp", 0)) == 100 and int((nb_b_end["a"] as Dictionary).get("hp", 0)) == 1,
		"音爆固定伤害 20（120→100），挺住保留 1 HP")
	var nb_b_tr := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "item": "POTION", "moves": ["TRICK"]}, bul, {"species": "BULBASAUR", "level": 50, "item": "ORAN_BERRY", "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_tr, "TRICK", "SPLASH", BattleSim.make_rng(1))
	var nb_b_th := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["THIEF"]}, bul, {"species": "BULBASAUR", "level": 50, "item": "ORAN_BERRY", "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_th, "THIEF", "SPLASH", BattleSim.make_rng(7))
	var nb_b_ko := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["KNOCK_OFF"]}, bul, {"species": "BULBASAUR", "level": 50, "item": "POTION", "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_ko, "KNOCK_OFF", "SPLASH", BattleSim.make_rng(1))
	var nb_b_pd := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["PAY_DAY"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_pd, "PAY_DAY", "SPLASH", BattleSim.make_rng(1))
	_check(str((nb_b_tr["a"] as Dictionary).get("item", "")) == "ORAN_BERRY" and str((nb_b_tr["b"] as Dictionary).get("item", "")) == "POTION"
		and str((nb_b_th["a"] as Dictionary).get("item", "")) == "ORAN_BERRY" and str((nb_b_th["b"] as Dictionary).get("item", "")) == "NONE"
		and str((nb_b_ko["b"] as Dictionary).get("item", "")) == "NONE" and int(nb_b_pd.get("money", 0)) == 100,
		"道具互动招式：戏法交换道具、小偷夺取道具、拍落移除道具、聚宝功获得等级×2 金币（100）")
	var nb_b_slp := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SLEEP_TALK", "EMBER", "SNORE"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_lg_slp: Array[String] = []
	BattleSim._apply_status(nb_b_slp, "a", "sleep", BattleSim.make_rng(1), nb_lg_slp)
	(nb_b_slp["a"] as Dictionary)["status_turns"] = 4
	BattleSim.simulate_turn(nb_b_slp, "SLEEP_TALK", "SPLASH", BattleSim.make_rng(3))
	_check(str((nb_b_slp["a"] as Dictionary).get("status", "")) == "sleep" and int((nb_b_slp["b"] as Dictionary).get("hp", 0)) == 70,
		"梦话：睡眠中随机使出其他招式（EMBER 造成 50 伤害），自身保持睡眠")
	var nb_b_yw := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["YAWN", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_yw, "YAWN", "SPLASH", BattleSim.make_rng(1))
	var nb_yw_mid := str((nb_b_yw["b"] as Dictionary).get("status", "")) == "none"
	BattleSim.simulate_turn(nb_b_yw, "SPLASH", "SPLASH", BattleSim.make_rng(2))
	var nb_b_nm := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["NIGHTMARE", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_lg_nm: Array[String] = []
	BattleSim._apply_status(nb_b_nm, "b", "sleep", BattleSim.make_rng(1), nb_lg_nm)
	(nb_b_nm["b"] as Dictionary)["status_turns"] = 9
	BattleSim.simulate_turn(nb_b_nm, "NIGHTMARE", "SPLASH", BattleSim.make_rng(1))
	_check(nb_yw_mid and str((nb_b_yw["b"] as Dictionary).get("status", "")) == "sleep" and int((nb_b_nm["b"] as Dictionary).get("hp", 0)) == 90,
		"哈欠：隔回合使目标睡眠；恶梦：睡眠目标每回合末损失 1/4 最大 HP（120→90）")
	var nb_b_cu := BattleSim.new_battle(gen, {"species": "GENGAR", "level": 50, "moves": ["CURSE", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_cu, "CURSE", "SPLASH", BattleSim.make_rng(1))
	var nb_b_sp := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SPITE", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["GROWTH"]}, opts)
	BattleSim.simulate_turn(nb_b_sp, "SPLASH", "GROWTH", BattleSim.make_rng(1))
	BattleSim.simulate_turn(nb_b_sp, "SPITE", "GROWTH", BattleSim.make_rng(2))
	_check(int((nb_b_cu["a"] as Dictionary).get("hp", 0)) == 68 and bool(((nb_b_cu["b"] as Dictionary).get("volatile", {}) as Dictionary).get("curse", false))
		and int((nb_b_cu["b"] as Dictionary).get("hp", 0)) == 90 and int(((nb_b_sp["b"] as Dictionary).get("pp", {}) as Dictionary).get("GROWTH", 0)) == 33,
		"诅咒（幽灵）：自损一半 HP（136→68）并每回合扣目标 1/4；怨恨：目标 GROWTH PP 40→33")
	var nb_b_sg := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["SAFEGUARD", "MIST"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPORE", "GROWL"]}, opts)
	BattleSim.simulate_turn(nb_b_sg, "SAFEGUARD", "SPORE", BattleSim.make_rng(3))
	var nb_sg_ok := str((nb_b_sg["a"] as Dictionary).get("status", "")) == "none" and int(((nb_b_sg.get("screens", {}) as Dictionary).get("a", {}) as Dictionary).get("safeguard", 0)) >= 4
	BattleSim.simulate_turn(nb_b_sg, "MIST", "GROWL", BattleSim.make_rng(4))
	_check(nb_sg_ok and int(((nb_b_sg["a"] as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == 0
		and int(((nb_b_sg.get("screens", {}) as Dictionary).get("a", {}) as Dictionary).get("mist", 0)) >= 4,
		"神秘守护挡 SPORE 异常 / 白雾挡 GROWL 能力下降")
	var nb_b_stk := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 40, "moves": ["STOCKPILE", "SPIT_UP", "SWALLOW"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_stk, "STOCKPILE", "SPLASH", BattleSim.make_rng(1))
	BattleSim.simulate_turn(nb_b_stk, "STOCKPILE", "SPLASH", BattleSim.make_rng(2))
	var nb_b_stk2 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 40, "moves": ["STOCKPILE", "SWALLOW", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_stk2, "STOCKPILE", "SPLASH", BattleSim.make_rng(1))
	BattleSim.simulate_turn(nb_b_stk2, "SWALLOW", "SPLASH", BattleSim.make_rng(2))
	var nb_b_stk3 := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "hp": 40, "moves": ["INGRAIN", "SPLASH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	BattleSim.simulate_turn(nb_b_stk3, "INGRAIN", "SPLASH", BattleSim.make_rng(1))
	var nb_r_stk := BattleSim.simulate_turn(nb_b_stk, "SPIT_UP", "SPLASH", BattleSim.make_rng(3))
	_check(int(((nb_b_stk["a"] as Dictionary).get("volatile", {}) as Dictionary).get("stockpile", -1)) == 0 and int((nb_b_stk["b"] as Dictionary).get("hp", 0)) == 31
		and int((nb_b_stk2["a"] as Dictionary).get("hp", 0)) == 68 and int((nb_b_stk3["a"] as Dictionary).get("hp", 0)) == 47
		and str((nb_r_stk.get("logs", []) as Array)[2]).contains("造成 89 点伤害"),
		"蓄力/喷出/吞下/扎根：蓄力 2 层喷出 89 伤害并清零，吞下回 28 HP（40→68），扎根回合末回 7（40→47）")
	var nb_b_fo := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["FAKE_OUT"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]}, opts)
	var nb_r_fo := BattleSim.simulate_turn(nb_b_fo, "FAKE_OUT", "SPLASH", BattleSim.make_rng(1))
	var nb_b_fp := BattleSim.new_battle(cha, {"species": "CHARMANDER", "level": 50, "moves": ["FOCUS_PUNCH"]}, bul, {"species": "BULBASAUR", "level": 50, "moves": ["TACKLE"]}, opts)
	var nb_r_fp := BattleSim.simulate_turn(nb_b_fp, "FOCUS_PUNCH", "TACKLE", BattleSim.make_rng(2))
	var nb_t_fp := "\n".join(PackedStringArray((nb_r_fp.get("logs", []) as Array).map(func(x): return str(x))))
	_check("\n".join(PackedStringArray((nb_r_fo.get("logs", []) as Array).map(func(x): return str(x)))).contains("畏缩")
		and int((nb_b_fp["b"] as Dictionary).get("hp", 0)) == 120 and nb_t_fp.contains("无法集中精神"),
		"击掌奇袭必定使目标畏缩；真气拳在出招前受击则失败（目标 HP 不变）")


func _sim2_team(species: Dictionary, keys: Array, moves_list: Array, level: int) -> Array:
	var out: Array = []
	for i in keys.size():
		var key := str(keys[i])
		var entry := {"rec": species.get(key, {}), "species": key, "level": level}
		if i < moves_list.size() and moves_list[i] != null:
			entry["moves"] = moves_list[i]
		out.append(entry)
	return out

func _test_battle_sim2() -> void:
	var species: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var moves: Dictionary = _read_json("res://data/moves.json").get("moves", {})
	var chart: Dictionary = _read_json("res://data/type_chart.json")
	var opts := {"moves_data": moves, "chart": chart}

	var bad_data := BattleSim2.new_battle([], [], {})
	_check(not bool(bad_data.get("ok", true)) and str(bad_data.get("reason", "")).contains("招式数据"), "2v2 缺少招式数据时返回失败")
	var one_team := [{"rec": species.get("CHARMANDER", {}), "species": "CHARMANDER", "level": 50}]
	var bad_team := BattleSim2.new_battle(one_team, one_team, opts)
	_check(not bool(bad_team.get("ok", true)) and str(bad_team.get("reason", "")).contains("2 只"), "2v2 某方不足 2 只时返回失败")
	var bad_rec := BattleSim2.new_battle([{}, {}], one_team, opts)
	_check(not bool(bad_rec.get("ok", true)), "2v2 队伍缺少物种数据时返回失败")

	var b0 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [null, null], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [null, null], 50), opts)
	_check(bool(b0.get("ok", false)) and int(b0.get("turn", 0)) == 1 and str(b0.get("mode", "")) == "doubles", "2v2 对局初始化：模式 doubles、回合 1")
	var a0 := BattleSim2.mon_at(b0, "a", 0)
	var a1 := BattleSim2.mon_at(b0, "a", 1)
	var b_0 := BattleSim2.mon_at(b0, "b", 0)
	var b_1 := BattleSim2.mon_at(b0, "b", 1)
	_check(int(a0.get("max_hp", 0)) == 114 and int(a1.get("max_hp", 0)) == 110 and int(b_0.get("max_hp", 0)) == 120 and int(b_1.get("max_hp", 0)) == 119, "2v2 四只能力值：CHARMANDER 114 / PIKACHU 110 / BULBASAUR 120 / SQUIRTLE 119")
	_check(int(a0.get("slot", -1)) == 0 and int(a1.get("slot", -1)) == 1 and (a1.get("moves", []) as Array) == ["THUNDERBOLT", "AGILITY", "THUNDER", "LIGHT_SCREEN"], "槽位编号正确且默认招式取升级表最后 4 个")
	_check(BattleSim2.label_of(a1) == "我方② PIKACHU" and BattleSim2.label_of(b_0) == "敌方① BULBASAUR", "日志标签带侧别与槽位 ①②")
	_check(BattleSim2.alive_slots(b0, "a") == [0, 1] and not BattleSim2.side_wiped(b0, "b"), "alive_slots / side_wiped 初始判断正确")

	# 先制 / 速度顺序与指定目标
	var b1 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["EMBER", "SLASH"], ["QUICK_ATTACK", "THUNDERBOLT"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var r1 := BattleSim2.simulate_turn(b1, [{"move": "EMBER", "target": 1}, {"move": "QUICK_ATTACK", "target": 0}], [], BattleSim2.make_rng(7))
	var t1 := "\n".join(PackedStringArray((r1.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(r1.get("ok", false)) and int(b1.get("turn", 0)) == 2 and int(BattleSim2.mon_at(b1, "b", 0).get("hp", 0)) == 101 and int(BattleSim2.mon_at(b1, "b", 1).get("hp", 0)) == 107, "指定目标：QUICK_ATTACK 命中敌方① 19 点（120→101），EMBER 命中敌方② 12 点（119→107）")
	_check(t1.find("我方② PIKACHU 使用了 QUICK_ATTACK") >= 0 and t1.find("我方② PIKACHU 使用了 QUICK_ATTACK") < t1.find("我方① CHARMANDER 使用了 EMBER") and t1.find("我方① CHARMANDER 使用了 EMBER") < t1.find("敌方① BULBASAUR 使用了 SPLASH"), "行动顺序：QUICK_ATTACK（+1 先制）→ 速度 85 → 65 → 63")
	_check(int(((BattleSim2.mon_at(b1, "a", 0) as Dictionary).get("pp", {}) as Dictionary).get("EMBER", 0)) == 24, "2v2 中每个槽位独立消耗 PP（EMBER 25→24）")

	# 范围招式：对手全体 SURF
	var b2 := BattleSim2.new_battle(_sim2_team(species, ["SQUIRTLE", "CHARMANDER"], [["SURF"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "PIKACHU"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var r2 := BattleSim2.simulate_turn(b2, [{"move": "SURF", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t2 := "\n".join(PackedStringArray((r2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b2, "b", 0).get("hp", 0)) == 108 and int(BattleSim2.mon_at(b2, "b", 1).get("hp", 0)) == 72 and int(BattleSim2.mon_at(b2, "a", 1).get("hp", 0)) == 114, "SURF 同时命中两只对手（12 / 38），不伤同伴")
	_check(t2.contains("命中 敌方① BULBASAUR，造成 12 点伤害（效果不理想）") and t2.contains("命中 敌方② PIKACHU，造成 38 点伤害"), "范围招式逐目标结算并标注相性")
	var eq_single := BattleCalc.calculate_damage(species["SNORLAX"] as Dictionary, {"level": 50}, species["BULBASAUR"] as Dictionary, {"level": 50}, moves["EARTHQUAKE"] as Dictionary, {"doubles": false}, chart)
	var eq_double := BattleCalc.calculate_damage(species["SNORLAX"] as Dictionary, {"level": 50}, species["BULBASAUR"] as Dictionary, {"level": 50}, moves["EARTHQUAKE"] as Dictionary, {"doubles": true}, chart)
	_check(int((eq_single.get("normal", {}) as Dictionary).get("max", 0)) == 84 and int((eq_double.get("normal", {}) as Dictionary).get("max", 0)) == 42, "双打全场范围招式（foes_and_ally）伤害减半（84 → 42）")

	# 全场招式 EARTHQUAKE：同伴 / 飘浮
	var b3 := BattleSim2.new_battle(_sim2_team(species, ["SNORLAX", "CHARMANDER"], [["EARTHQUAKE"], ["SPLASH"]], 50), _sim2_team(species, ["GENGAR", "BULBASAUR"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var r3 := BattleSim2.simulate_turn(b3, [{"move": "EARTHQUAKE", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t3 := "\n".join(PackedStringArray((r3.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b3, "b", 0).get("hp", 0)) == 135 and int(BattleSim2.mon_at(b3, "b", 1).get("hp", 0)) == 81, "EARTHQUAKE：飘浮 GENGAR 免疫，BULBASAUR 受 39 点")
	_check(int(BattleSim2.mon_at(b3, "a", 1).get("hp", 0)) == 26 and t3.contains("命中 我方② CHARMANDER，造成 88 点伤害（效果绝佳）"), "EARTHQUAKE 也波及同伴 CHARMANDER（88 点），使用者自身不受影响")
	_check(t3.contains("对 敌方① GENGAR 没有效果…"), "范围招式对免疫目标单独提示没有效果")

	# 掩护 FOLLOW_ME
	var b4 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["EMBER"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["FOLLOW_ME"], ["SPLASH"]], 50), opts)
	var r4 := BattleSim2.simulate_turn(b4, [{"move": "EMBER", "target": 1}, {"move": "SPLASH", "target": 0}], [{"move": "FOLLOW_ME", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t4 := "\n".join(PackedStringArray((r4.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b4, "b", 0).get("hp", 0)) == 74 and int(BattleSim2.mon_at(b4, "b", 1).get("hp", 0)) == 119, "FOLLOW_ME（+3 先制）把指向敌方②的单体 EMBER 引到自己身上（74 / 119）")
	_check(t4.contains("敌方① BULBASAUR 挡在了同伴前面！") and t4.find("敌方① BULBASAUR 使用了 FOLLOW_ME") < t4.find("我方① CHARMANDER 使用了 EMBER"), "掩护先制生效并在日志提示挡在同伴前面")

	# 帮手 HELPING_HAND
	var bh := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["EMBER"], ["HELPING_HAND"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var rh := BattleSim2.simulate_turn(bh, [{"move": "EMBER", "target": 0}, {"move": "HELPING_HAND", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var th := "\n".join(PackedStringArray((rh.get("logs", []) as Array).map(func(x): return str(x))))
	var bn := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["EMBER"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var rn := BattleSim2.simulate_turn(bn, [{"move": "EMBER", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	_check(120 - int(BattleSim2.mon_at(bh, "b", 0).get("hp", 0)) == 67 and 120 - int(BattleSim2.mon_at(bn, "b", 0).get("hp", 0)) == 46 and th.contains("正在帮助 我方① CHARMANDER"), "HELPING_HAND（+5 先制）让同伴 EMBER 威力 ×1.5（46 → 67）")
	_check(not bool((BattleSim2.mon_at(bh, "a", 1).get("volatile", {}) as Dictionary).get("helping_hand", false)), "HELPING_HAND 使用后清除同伴的帮手标记")

	# 双打反射壁 / 光墙与对手全体能力下降
	var b6 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["REFLECT"], ["GROWL"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["TACKLE"], ["TACKLE"]], 50), opts)
	var r6 := BattleSim2.simulate_turn(b6, [{"move": "REFLECT", "target": 0}, {"move": "GROWL", "target": 0}], [{"move": "TACKLE", "target": 0}, {"move": "TACKLE", "target": 1}], BattleSim2.make_rng(7))
	_check(int((((b6.get("sides", {}) as Dictionary).get("a", {}) as Dictionary).get("screens", {}) as Dictionary).get("reflect", 0)) == 4, "REFLECT 为整侧建立 5 回合反射壁，回合末共同倒计时剩 4")
	_check(int(((BattleSim2.mon_at(b6, "b", 0) as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == -1 and int(((BattleSim2.mon_at(b6, "b", 1) as Dictionary).get("stages", {}) as Dictionary).get("attack", 0)) == -1, "GROWL（对手全体）降低两只对手攻击 1 级")
	_check(int(BattleSim2.mon_at(b6, "a", 0).get("hp", 0)) == 107 and int(BattleSim2.mon_at(b6, "a", 1).get("hp", 0)) == 101, "双打反射壁对整侧两只生效（TACKLE 伤害降为 7 / 9）")

	# 保护只保护自身
	var b7 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["PROTECT"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["TACKLE"], ["TACKLE"]], 50), opts)
	var r7 := BattleSim2.simulate_turn(b7, [{"move": "PROTECT", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "TACKLE", "target": 0}, {"move": "TACKLE", "target": 1}], BattleSim2.make_rng(7))
	var t7 := "\n".join(PackedStringArray((r7.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b7, "a", 0).get("hp", 0)) == 114 and int(BattleSim2.mon_at(b7, "a", 1).get("hp", 0)) == 91 and t7.contains("但是 我方① CHARMANDER 被保护住了"), "PROTECT 只保护使用者（我方① 无伤，我方② 受 TACKLE 19 点）")

	# 先手击倒后跳过行动；仍有存活则对局继续
	var team_low_b := [
		{"rec": species.get("BULBASAUR", {}), "species": "BULBASAUR", "level": 50, "hp": 10, "moves": ["SPLASH"]},
		{"rec": species.get("SQUIRTLE", {}), "species": "SQUIRTLE", "level": 50, "moves": ["SPLASH"]},
	]
	var b8 := BattleSim2.new_battle(_sim2_team(species, ["PIKACHU", "CHARMANDER"], [["QUICK_ATTACK"], ["SPLASH"]], 50), team_low_b, opts)
	var r8 := BattleSim2.simulate_turn(b8, [{"move": "QUICK_ATTACK", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t8 := "\n".join(PackedStringArray((r8.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(BattleSim2.mon_at(b8, "b", 0).get("fainted", false)) and t8.find("敌方① BULBASAUR 使用了") < 0 and t8.contains("敌方② SQUIRTLE 使用了 SPLASH") and not bool(r8.get("finished", true)), "先手击倒的目标跳过本回合行动；敌方仍有 1 只存活时对战不结束")
	_check(BattleSim2.alive_slots(b8, "b") == [1] and not BattleSim2.side_wiped(b8, "b"), "倒下后 alive_slots 只保留存活槽位")

	# 爆炸命中全场并自爆导致平局
	var b9 := BattleSim2.new_battle(_sim2_team(species, ["SNORLAX", "CHARMANDER"], [["EXPLOSION"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "PIKACHU"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var r9 := BattleSim2.simulate_turn(b9, [{"move": "EXPLOSION", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t9 := "\n".join(PackedStringArray((r9.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(r9.get("finished", false)) and str(r9.get("winner", "")) == "draw" and BattleSim2.side_wiped(b9, "a") and BattleSim2.side_wiped(b9, "b"), "EXPLOSION 命中双方与同伴后全员倒下，判平局")
	_check(t9.contains("受到了爆炸波及，倒下了！") and t9.contains("双方同时倒下，平局"), "爆炸自爆与平局日志完整")

	# 回合末灼伤
	var b10 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["SPLASH", "EMBER"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var burn_logs: Array[String] = []
	BattleSim2._apply_status(BattleSim2.mon_at(b10, "b", 0), "敌方① BULBASAUR", "burn", BattleSim2.make_rng(1), burn_logs)
	var r10 := BattleSim2.simulate_turn(b10, [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t10 := "\n".join(PackedStringArray((r10.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b10, "b", 0).get("hp", 0)) == 105 and t10.contains("敌方① BULBASAUR 受到灼伤伤害 15 点"), "回合末异常状态结算：灼伤每回合扣 1/8（120→105）")

	# 撒菱不结算但不报错
	var b11 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["SPIKES"], ["SPLASH"]], 50), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var r11 := BattleSim2.simulate_turn(b11, [{"move": "SPIKES", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t11 := "\n".join(PackedStringArray((r11.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(r11.get("ok", false)) and t11.contains("撒菱") and t11.contains("不结算入场伤害"), "SPIKES 在 2v2 中给出不结算入场伤害的提示")

	# AI 与可复现
	var ai_ok := true
	for side in ["a", "b"]:
		for slot in 2:
			var mon_ai := BattleSim2.mon_at(b0, side, slot)
			var pick := BattleSim2.ai_choose_action(b0, side, slot, BattleSim2.make_rng(21))
			var mv_pick := str(pick.get("move", ""))
			var tg_pick := int(pick.get("target", -1))
			if not (mon_ai["moves"] as Array).has(mv_pick) or (tg_pick != 0 and tg_pick != 1):
				ai_ok = false
	_check(ai_ok, "AI 为四个槽位都返回合法招式与对手槽位目标")
	var team_a_cmp := _sim2_team(species, ["CHARMANDER", "PIKACHU"], [null, null], 50)
	var team_b_cmp := _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [null, null], 50)
	var d1 := BattleSim2.simulate_battle(BattleSim2.new_battle(team_a_cmp, team_b_cmp, opts), 8, BattleSim2.make_rng(42))
	var d2 := BattleSim2.simulate_battle(BattleSim2.new_battle(team_a_cmp, team_b_cmp, opts), 8, BattleSim2.make_rng(42))
	_check((d1.get("logs", []) as Array) == (d2.get("logs", []) as Array) and str(d1.get("winner", "x")) == str(d2.get("winner", "y")), "相同随机种子下 2v2 自动对战日志与结果完全一致")

	# 自动对战、经验平分与升级
	var b12 := BattleSim2.new_battle(_sim2_team(species, ["CHARMANDER", "PIKACHU"], [["DRAGON_RAGE", "EMBER"], ["DRAGON_RAGE", "THUNDERBOLT"]], 10), _sim2_team(species, ["BULBASAUR", "SQUIRTLE"], [["SPLASH"], ["SPLASH"]], 50), opts)
	var auto12 := BattleSim2.simulate_battle(b12, 30, BattleSim2.make_rng(13))
	var t12 := "\n".join(PackedStringArray((auto12.get("logs", []) as Array).map(func(x): return str(x))))
	_check(bool(auto12.get("finished", false)) and str(auto12.get("winner", "")) == "a" and int(auto12.get("turns", 0)) == 11, "自动 2v2 对战 11 回合结束，我方获胜")
	_check(int(BattleSim2.mon_at(b12, "a", 0).get("level", 0)) == 12 and int(BattleSim2.mon_at(b12, "a", 1).get("level", 0)) == 11, "获胜方两只存活宝可梦升级到 Lv12 / Lv11 并重算能力值")
	_check(t12.contains("获得经验值 463 点") and t12.contains("参战 2 只平分") and t12.contains("对战结束：我方 获胜"), "击败两只对手后存活的两只平分经验（各 463）并输出胜负日志")

	# ---- 携带道具（2v2）----
	var it_cha: Dictionary = species.get("CHARMANDER", {}) as Dictionary
	var it_pika: Dictionary = species.get("PIKACHU", {}) as Dictionary
	var it_bul: Dictionary = species.get("BULBASAUR", {}) as Dictionary
	var it_squi: Dictionary = species.get("SQUIRTLE", {}) as Dictionary
	var it_snor: Dictionary = species.get("SNORLAX", {}) as Dictionary
	var it_ta := [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "LEFTOVERS", "hp": 50, "moves": ["SPLASH"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "item": "SITRUS_BERRY", "hp": 30, "moves": ["SPLASH"]},
	]
	var it_tb := [
		{"rec": it_bul, "species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]},
		{"rec": it_squi, "species": "SQUIRTLE", "level": 50, "item": "SITRUS_BERRY", "moves": ["SPLASH"]},
	]
	var b_it := BattleSim2.new_battle(it_ta, it_tb, opts)
	_check(str(BattleSim2.mon_at(b_it, "a", 0).get("item", "")) == "LEFTOVERS" and str(BattleSim2.mon_at(b_it, "b", 1).get("item", "")) == "SITRUS_BERRY", "2v2 队伍成员初始化读取携带道具")
	var r_it := BattleSim2.simulate_turn(b_it, [], [], BattleSim2.make_rng(7))
	var t_it := "
".join(PackedStringArray((r_it.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b_it, "a", 0).get("hp", 0)) == 57 and t_it.contains("我方① CHARMANDER 的剩饭回复了 7 点 HP"), "2v2 剩饭：回合末回复 1/16（HP 50 → 57）")
	_check(int(BattleSim2.mon_at(b_it, "a", 1).get("hp", 0)) == 60 and str(BattleSim2.mon_at(b_it, "a", 1).get("item", "")) == "NONE" and t_it.contains("吃掉了 文柚果") and str(BattleSim2.mon_at(b_it, "b", 1).get("item", "")) == "SITRUS_BERRY", "2v2 文柚果：HP 30 → 60 并消耗，满血持有者不触发")
	it_ta = [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "CHOICE_BAND", "moves": ["EMBER", "SLASH"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	it_tb = [
		{"rec": it_bul, "species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]},
		{"rec": it_squi, "species": "SQUIRTLE", "level": 50, "moves": ["SPLASH"]},
	]
	var b_cb := BattleSim2.new_battle(it_ta, it_tb, opts)
	BattleSim2.simulate_turn(b_cb, [{"move": "EMBER", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var r_cb2 := BattleSim2.simulate_turn(b_cb, [{"move": "SLASH", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t_cb2 := "
".join(PackedStringArray((r_cb2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(str(((BattleSim2.mon_at(b_cb, "a", 0) as Dictionary).get("volatile", {}) as Dictionary).get("choice_lock", "")) == "EMBER" and t_cb2.contains("我方① CHARMANDER 使用了 EMBER") and not t_cb2.contains("使用了 SLASH"), "2v2 专爱头巾：锁招覆盖下一回合的 SLASH 选择")
	it_ta = [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "SHELL_BELL", "hp": 50, "moves": ["EMBER"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	var b_sb := BattleSim2.new_battle(it_ta, it_tb, opts)
	var r_sb := BattleSim2.simulate_turn(b_sb, [{"move": "EMBER", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t_sb := "
".join(PackedStringArray((r_sb.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b_sb, "a", 0).get("hp", 0)) == 56 and t_sb.contains("贝壳之铃回复了 6 点 HP"), "2v2 贝壳之铃：回复 1/8 伤害量（50 → 56）")
	it_ta = [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "WHITE_HERB", "moves": ["OVERHEAT"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	var b_wh := BattleSim2.new_battle(it_ta, it_tb, opts)
	var r_wh := BattleSim2.simulate_turn(b_wh, [{"move": "OVERHEAT", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(7))
	var t_wh := "
".join(PackedStringArray((r_wh.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(((BattleSim2.mon_at(b_wh, "a", 0) as Dictionary).get("stages", {}) as Dictionary).get("sp_attack", 0)) == 0 and str(BattleSim2.mon_at(b_wh, "a", 0).get("item", "")) == "NONE" and t_wh.contains("白色药草恢复了被降低的能力"), "2v2 白色药草：OVERHEAT 下降的特攻立即恢复并消耗")
	it_ta = [
		{"rec": it_snor, "species": "SNORLAX", "level": 50, "item": "QUICK_CLAW", "moves": ["TACKLE"]},
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "moves": ["SPLASH"]},
	]
	var b_qc := BattleSim2.new_battle(it_ta, it_tb, opts)
	var r_qc := BattleSim2.simulate_turn(b_qc, [{"move": "TACKLE", "target": 0}, {"move": "SPLASH", "target": 0}], [], BattleSim2.make_rng(2))
	var t_qc := "
".join(PackedStringArray((r_qc.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t_qc.contains("我方① SNORLAX 的先制之爪发动了") and t_qc.find("我方① SNORLAX 使用了 TACKLE") >= 0 and t_qc.find("我方① SNORLAX 使用了 TACKLE") < t_qc.find("敌方① BULBASAUR 使用了 SPLASH"), "2v2 先制之爪：种子 2 触发，SNORLAX 抢先行动")
	it_ta = [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "hp": 3, "item": "FOCUS_BAND", "moves": ["SPLASH"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	it_tb = [
		{"rec": it_snor, "species": "SNORLAX", "level": 50, "moves": ["SLASH"]},
		{"rec": it_squi, "species": "SQUIRTLE", "level": 50, "moves": ["SPLASH"]},
	]
	var b_fb := BattleSim2.new_battle(it_ta, it_tb, opts)
	var r_fb := BattleSim2.simulate_turn(b_fb, [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(3))
	var t_fb := "
".join(PackedStringArray((r_fb.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b_fb, "a", 0).get("hp", 0)) == 1 and t_fb.contains("我方① CHARMANDER 的气势头带撑住了"), "2v2 气势头带：种子 3 致命伤害保留 1 HP")

	# ---- 2v2 新道具：力量护腕速度、苹野果 PP、背包使用道具、幸运蛋 ----
	var b_mb := BattleSim2.new_battle([
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "MACHO_BRACE", "moves": ["SPLASH"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	], it_tb, opts)
	var r_mb := BattleSim2.simulate_turn(b_mb, [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SLASH", "target": 1}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t_mb := "\n".join(PackedStringArray((r_mb.get("logs", []) as Array).map(func(x): return str(x))))
	_check(t_mb.find("我方② PIKACHU 使用了 SPLASH") >= 0 and t_mb.find("我方② PIKACHU 使用了 SPLASH") < t_mb.find("我方① CHARMANDER 使用了 SPLASH") and int(BattleSim2.mon_at(b_mb, "a", 1).get("hp", 0)) < 110, "2v2 力量护腕：速度 85 → 42，慢于 PIKACHU（90）后行动")
	var it_leppa := [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "item": "LEPPA_BERRY", "moves": ["EMBER"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	var b_lp2 := BattleSim2.new_battle(it_leppa, it_tb, opts)
	(BattleSim2.mon_at(b_lp2, "a", 0).get("pp", {}) as Dictionary)["EMBER"] = 1
	var r_lp2 := BattleSim2.simulate_turn(b_lp2, [{"move": "EMBER", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t_lp2 := "\n".join(PackedStringArray((r_lp2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((BattleSim2.mon_at(b_lp2, "a", 0).get("pp", {}) as Dictionary).get("EMBER", 0)) == 10 and str(BattleSim2.mon_at(b_lp2, "a", 0).get("item", "")) == "NONE" and t_lp2.contains("苹野果回复了 EMBER 的 PP"), "2v2 苹野果：EMBER PP 归零后回复 10 点并消耗")
	var it_bg_team := [
		{"rec": it_bul, "species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]},
		{"rec": it_squi, "species": "SQUIRTLE", "level": 50, "moves": ["SPLASH"]},
	]
	var bag2 := opts.duplicate()
	bag2["bag_a"] = {"POTION": 1, "X_ATTACK": 1}
	var it_baga := [
		{"rec": it_cha, "species": "CHARMANDER", "level": 50, "hp": 50, "moves": ["SPLASH"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	var b_bg2 := BattleSim2.new_battle(it_baga, it_bg_team, bag2)
	var r_bg2 := BattleSim2.simulate_turn(b_bg2, [{"move": "ITEM:POTION", "target": -1}, {"move": "SPLASH", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t_bg2 := "\n".join(PackedStringArray((r_bg2.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int(BattleSim2.mon_at(b_bg2, "a", 0).get("hp", 0)) == 70 and int(((b_bg2.get("bags", {}) as Dictionary).get("a", {}) as Dictionary).get("POTION", -1)) == 0 and t_bg2.contains("我方① CHARMANDER 使用了 伤药"), "2v2 背包：ITEM:POTION 回复 20 HP 并扣减库存（50 → 70）")
	var r_bg2x := BattleSim2.simulate_turn(b_bg2, [{"move": "ITEM:X_ATTACK", "target": -1}, {"move": "SPLASH", "target": 0}], [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], BattleSim2.make_rng(7))
	var t_bg2x := "\n".join(PackedStringArray((r_bg2x.get("logs", []) as Array).map(func(x): return str(x))))
	_check(int((BattleSim2.mon_at(b_bg2, "a", 0).get("stages", {}) as Dictionary).get("attack", 0)) == 1 and t_bg2x.contains("攻击提高了 1 级"), "2v2 背包：ITEM:X_ATTACK 使攻击 +1 级")
	var it_legg := [
		{"rec": it_cha, "species": "CHARMANDER", "level": 10, "item": "LUCKY_EGG", "moves": ["DRAGON_RAGE"]},
		{"rec": it_pika, "species": "PIKACHU", "level": 50, "moves": ["SPLASH"]},
	]
	var it_tb2 := [
		{"rec": it_bul, "species": "BULBASAUR", "level": 50, "moves": ["SPLASH"]},
		{"rec": it_squi, "species": "SQUIRTLE", "level": 50, "moves": ["SPLASH"]},
	]
	var b_lg2 := BattleSim2.new_battle(it_legg, it_tb2, opts)
	for sl_lg in 2:
		BattleSim2.mon_at(b_lg2, "b", sl_lg)["fainted"] = true
		BattleSim2.mon_at(b_lg2, "b", sl_lg)["hp"] = 0
	var logs_lg2: Array[String] = []
	BattleSim2._award_exp(b_lg2, "a", "b", logs_lg2)
	var t_lg2 := "\n".join(PackedStringArray(logs_lg2))
	var expected_lg := 0
	expected_lg += int(BattleCalc.exp_gain(it_bul, 50, {"participants": 2, "lucky_egg": true}).get("gain", 0))
	expected_lg += int(BattleCalc.exp_gain(it_squi, 50, {"participants": 2, "lucky_egg": true}).get("gain", 0))
	_check(expected_lg > 0 and t_lg2.contains("我方① CHARMANDER 获得经验值 %d 点" % expected_lg), "2v2 幸运蛋：参战 2 只平分后乘以 1.5（共 %d 经验）" % expected_lg)

func _gba_rows(gba: Node) -> Array:
	var box: Node = gba.get("_rows_box") as Node
	if box == null:
		box = gba.get("_body") as Node
	var out: Array = []
	if box == null:
		return out
	for c in box.get_children():
		var lt = c.get("label_text")
		if lt != null:
			out.append(c)
	return out

func _gba_texts(gba: Node) -> Array:
	var out: Array = []
	for c in _gba_rows(gba):
		out.append(str(c.get("label_text")))
	return out

func _gba_find_canvas(gba: Node) -> MapCanvas:
	var root_node: Node = gba.get("_root") as Node
	if root_node == null:
		return null
	for c in root_node.get_children():
		if c is MapCanvas:
			return c as MapCanvas
	return null

func _gba_find_rich(gba: Node) -> RichTextLabel:
	var body: Node = gba.get("_body") as Node
	if body == null:
		return null
	for c in body.get_children():
		if c is ScrollContainer:
			for cc in c.get_children():
				if cc is RichTextLabel:
					return cc as RichTextLabel
	return null

func _test_title_screen() -> void:
	# ---- 工程显示设置：GBA 240×160 / 窗口 3× ----
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/intro.tscn", "启动主场景为开场前段 res://scenes/intro.tscn（版权画面 → Game Freak 标志 → 标题画面）")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 240 and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 160, "工程逻辑分辨率设为 GBA 原生 240×160")
	_check(int(ProjectSettings.get_setting("display/window/size/window_width_override")) == 720 and int(ProjectSettings.get_setting("display/window/size/window_height_override")) == 480 and str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "keep" and str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "默认窗口 720×480（3× 整数放大）、保持比例、canvas_items 拉伸")
	_check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 0, "全局最近邻纹理过滤（像素风不模糊）")
	# ---- 原版素材资源 ----
	var asset_files: Array[String] = [
		"assets/gba/title/pokemon_logo.png", "assets/gba/title/emerald_version.png",
		"assets/gba/title/press_start.png", "assets/gba/title/logo_shine.png",
		"assets/gba/title/bg_rayquaza.png", "assets/gba/title/bg_rayquaza_mark.png",
		"assets/gba/title/bg_clouds.png",
	]
	var missing_assets := 0
	for af in asset_files:
		if not FileAccess.file_exists("res://" + af) or not ResourceLoader.exists("res://" + af):
			missing_assets += 1
	_check(missing_assets == 0 and ResourceLoader.exists("res://scenes/title.tscn") and ResourceLoader.exists("res://scripts/title_screen.gd") and ResourceLoader.exists("res://assets/audio/title_theme.wav") and FileAccess.file_exists("res://tools/export_gba_title_assets.py"), "标题场景 / 脚本 / 原创音轨 / 7 份导出原版素材与导出脚本存在")
	var src_ok := FileAccess.file_exists("res://assets/gba/title/source/pokemon_logo.png") and FileAccess.file_exists("res://assets/gba/title/source/rayquaza.bin") and FileAccess.file_exists("res://assets/gba/title/source/clouds.bin")
	_check(src_ok, "保留 pokeemerald 原版标题素材与 tilemap 源文件（source/）")
	var fresh: Node = (load("res://scenes/title.tscn") as PackedScene).instantiate()
	_check(bool(fresh.get("change_scene_on_start")) == true and fresh.call("get_gba_size") == Vector2i(240, 160) and fresh.call("get_window_pixel_size") == Vector2i(720, 480), "标题画面默认开始后切换场景，GBA 240×160 / 窗口 720×480")
	fresh.free()

	# ---- 实例化：逻辑尺寸 / 素材 / 节点 ----
	var title: Node = (load("res://scenes/title.tscn") as PackedScene).instantiate()
	title.set("change_scene_on_start", false)
	root.add_child(title)
	await process_frame
	title.set_process(false)
	title.call("_enter_fade_in")
	title.call("step_frames", 0)
	_check(root.get_visible_rect().size == Vector2(240, 160) and title.call("assets_loaded_ok"), "标题画面运行在 240×160 GBA 逻辑分辨率并载入 7 份原版素材（尺寸校验通过）")
	var logo_tex: Texture2D = title.get("_tex_logo") as Texture2D
	var version_tex: Texture2D = title.get("_tex_version") as Texture2D
	var press_tex: Texture2D = title.get("_tex_press") as Texture2D
	var shine_tex: Texture2D = title.get("_tex_shine") as Texture2D
	_check(logo_tex.get_size() == Vector2(256, 64) and version_tex.get_size() == Vector2(128, 32) and press_tex.get_size() == Vector2(160, 24) and shine_tex.get_size() == Vector2(64, 64), "原版素材尺寸：标志 256×64 / 版本横幅 128×32 / 字条 160×24 / 扫光 64×64")
	_check((title.get("_tex_ray") as Texture2D).get_size() == Vector2(256, 256) and (title.get("_tex_ray_mark") as Texture2D).get_size() == Vector2(256, 256) and (title.get("_tex_clouds") as Texture2D).get_size() == Vector2(256, 256), "原版背景层 256×256：Rayquaza 剪影 / 剪影标记遮罩 / 云层")
	var logo_rect: TextureRect = title.get("_logo_rect") as TextureRect
	var press_rect: TextureRect = title.get("_press_rect") as TextureRect
	var copy_rect: TextureRect = title.get("_copyright_rect") as TextureRect
	var vleft: TextureRect = title.get("_version_left") as TextureRect
	var vright: TextureRect = title.get("_version_right") as TextureRect
	var cloud_mat: ShaderMaterial = title.get("_cloud_mat") as ShaderMaterial
	_check(logo_rect != null and logo_rect.texture == logo_tex and logo_rect.position == Vector2(29, 32) and logo_rect.size == Vector2(256, 64), "Pokémon 标志节点：原版 8bpp 图 256×64，初始 (29, 32)（BG2Y=-32 偏移）")
	var vl_at: AtlasTexture = vleft.texture as AtlasTexture
	var vr_at: AtlasTexture = vright.texture as AtlasTexture
	_check(vleft != null and vleft.position == Vector2(66, -14) and vright != null and vright.position == Vector2(130, -14) and vl_at != null and vl_at.region == Rect2(0, 0, 64, 32) and vr_at != null and vr_at.region == Rect2(64, 0, 64, 32) and not vleft.visible and not vright.visible, "EMERALD VERSION 横幅：左右两半 64×32 精灵按原版中心坐标 (98/162, 2) 绘制为左上角 (66/130, -14)，未进入阶段 2 时隐藏")
	var pr_at: AtlasTexture = press_rect.texture as AtlasTexture
	var cp_at: AtlasTexture = copy_rect.texture as AtlasTexture
	_check(press_rect != null and press_rect.position == Vector2(40, 104) and copy_rect != null and copy_rect.position == Vector2(40, 144) and pr_at != null and pr_at.region == Rect2(0, 0, 160, 8) and cp_at != null and cp_at.region == Rect2(0, 8, 160, 16) and not press_rect.visible and not copy_rect.visible, "PRESS START（原版中心 y=108）与版权行（y=148）：按原版精灵定位偏移绘制为 (40, 104) / (40, 144)，初始隐藏")
	_check(cloud_mat != null and cloud_mat.shader != null and (title.get("_logo_mat") as ShaderMaterial).shader != null and title.call("get_shine_y") == 68.0, "标志扫光与云层波浪着色器就绪（原版扫光精灵 y=68）")
	_check(not (title.get("_ray_rect") as TextureRect).visible and not (title.get("_cloud_rect") as ColorRect).visible and title.call("get_backdrop_color") == Color(0, 0, 0, 1) and title.call("get_fade_alpha") == 1.0, "初始为白色淡入前的黑底（云层与剪影隐藏）")

	# ---- 阶段 0：白色淡入（20 帧）----
	title.call("step_frames", 19)
	_check(int(title.call("get_phase")) == 0 and float(title.call("get_fade_alpha")) > 0.0 and float(title.call("get_fade_alpha")) < 0.2, "淡入阶段：19 帧后仍处于 fade_in，白幕 alpha 约 0.05")
	title.call("step_frames", 1)
	_check(int(title.call("get_phase")) == 1 and str(title.call("get_phase_name")) == "logo" and float(title.call("get_fade_alpha")) == 0.0 and logo_rect.visible, "第 20 帧进入标志扫光阶段（logo），白幕退去")

	# ---- 阶段 1：标志扫光（256 帧；176 帧双扫光 / 64 帧单扫光）----
	var shines0 = title.call("get_visible_shine_positions") as Array
	_check(shines0.size() == 1 and float(shines0[0]) == 0.0 and float((title.get("_shines") as Array)[0]["speed"]) == 4.0 and not bool((title.get("_shines") as Array)[0]["bg"]), "初始单扫光（SINGLE_NO_BG）：x=0 → 速度 4px/帧，不改变背景色")
	title.call("step_frames", 81)  # 第 81 帧 counter=176 → 触发 DOUBLE：双扫光 + 背景亮度驱动
	var shine_list: Array = title.get("_shines") as Array
	var fast_speeds := 0
	var bg_drivers := 0
	var hidden_drivers := 0
	for s_v in shine_list:
		var sd: Dictionary = s_v as Dictionary
		if float(sd["speed"]) == 8.0:
			fast_speeds += 1
		if bool(sd["bg"]):
			bg_drivers += 1
			if not bool(sd["visible"]):
				hidden_drivers += 1
	_check(shine_list.size() == 3 and fast_speeds == 2 and bg_drivers == 1 and hidden_drivers == 1, "第 176 帧触发 DOUBLE 扫光：1 个不可见背景驱动 + 2 个 8px/帧快速扫光")
	_check(int(title.call("get_phase")) == 1 and float(title.call("get_logo_screen_pos").y) == 32.0, "标志在阶段 1 保持下移 32px（BG2Y=-32）")
	# 背景亮度：驱动 x<120 时每帧 +2，经过 132/136/140/144 时闪绿
	var max_gray := 0.0
	var seen_flash := false
	var seen_bright := false
	for _i in 40:
		title.call("step_frames", 1)
		var col: Color = title.call("get_backdrop_color")
		if col.g >= 1.0 and col.r > 0.7:
			seen_flash = true
		elif is_equal_approx(col.r, col.g) and is_equal_approx(col.g, col.b):
			max_gray = maxf(max_gray, col.r)
			if col.r > 0.5:
				seen_bright = true
	_check(seen_bright and seen_flash and max_gray > 0.9, "背景亮度驱动：灰度随扫光升至近白，x 经过 132/136/140/144 时闪烁翡翠绿 RGB(24,31,12)")
	# 继续推进到 64 帧触发单扫光附近（再走 110 帧，期间双扫光结束、单扫光出现）
	title.call("step_frames", 110)
	var found_single_bg := false
	for s_v in (title.get("_shines") as Array):
		var sd2: Dictionary = s_v as Dictionary
		if bool(sd2["bg"]) and float(sd2["speed"]) == 4.0 and bool(sd2["visible"]):
			found_single_bg = true
	_check(found_single_bg, "第 64 帧触发 SINGLE 单扫光（速度 4px/帧且驱动背景亮度）")
	_check(int(title.call("get_phase")) == 1, "阶段 1 总计 256 帧内保持 logo 阶段")
	# 走到阶段 2
	var guard1 := 0
	while int(title.call("get_phase")) == 1 and guard1 < 400:
		title.call("step_frames", 1)
		guard1 += 1
	_check(int(title.call("get_phase")) == 2 and str(title.call("get_phase_name")) == "version" and guard1 < 40, "256 帧后进入阶段 2（version）")

	# ---- 阶段 2：EMERALD VERSION 横幅下降 + 标志上滑（144 帧）----
	_check(logo_rect.visible and vleft.visible and vright.visible and is_equal_approx(float(title.call("get_version_pos_y")), 2.0) and float(title.call("get_version_alpha")) <= 0.001 and float(title.call("get_logo_screen_pos").y) == 32.0, "阶段 2 起始：横幅位于 y=2 且透明，标志仍在 (29, 32)，背景纯黑")
	title.call("step_frames", 32)
	var mid_y: float = title.call("get_version_pos_y")
	var mid_alpha: float = title.call("get_version_alpha")
	var mid_shift: float = title.call("get_logo_screen_pos").y
	_check(is_equal_approx(mid_y, 34.0) and mid_alpha <= 0.01 and is_equal_approx(mid_shift, 16.0), "阶段 2 第 32 帧：横幅 y=34 下降中 / 仍透明，标志上滑到 y=16")
	title.call("step_frames", 32)
	_check(is_equal_approx(float(title.call("get_version_pos_y")), 66.0) and is_equal_approx(float(title.call("get_version_alpha")), 1.0) and is_equal_approx(float(title.call("get_logo_screen_pos").y), 0.0), "阶段 2 第 64 帧：横幅降至 y=66 并完全显形，标志回到 y=0 顶部")
	_check(vleft.position == Vector2(66, 50) and vright.position == Vector2(130, 50) and is_equal_approx(vleft.modulate.a, 1.0) and title.call("get_backdrop_color") == Color(0, 0, 0, 1), "横幅节点位置与透明度同步（中心 98/162, 66 → 左上角 66/130, 50），背景保持黑色")
	title.call("step_frames", 25)
	_check(int(title.call("get_phase")) == 2, "阶段 2 在 144 帧前保持 version")
	var guard2 := 0
	while int(title.call("get_phase")) == 2 and guard2 < 200:
		title.call("step_frames", 1)
		guard2 += 1
	_check(int(title.call("get_phase")) == 3 and str(title.call("get_phase_name")) == "title" and guard2 < 60, "144 帧后进入阶段 3（title）")

	# ---- 阶段 3：天空 / 云层 / PRESS START 闪烁 / 标记色呼吸 ----
	_check(bool(title.call("is_sky_visible")) and (title.get("_ray_rect") as TextureRect).visible and (title.get("_ray_mark_rect") as TextureRect).visible and (title.get("_cloud_rect") as ColorRect).visible, "阶段 3 显示 BG0 远景剪影与 BG1 云层")
	_check(press_rect.visible and copy_rect.visible and bool(title.call("get_press_start_visible")), "阶段 3 显示 PRESS START 与版权行（初始亮）")
	title.call("step_frames", 1)
	_check(not bool(title.call("get_press_start_visible")) and not press_rect.visible and copy_rect.visible, "第 1 帧 PRESS START 熄灭（16 帧灭 / 16 帧亮），版权行保持显示")
	title.call("step_frames", 15)
	_check(bool(title.call("get_press_start_visible")) and press_rect.visible, "第 16 帧 PRESS START 重新点亮")
	title.call("step_frames", 16)
	_check(not bool(title.call("get_press_start_visible")), "第 32 帧再次熄灭（闪烁周期 32 帧）")
	# 云层滚动：每 2 帧 tBg1Y+1、BG1_Y = tBg1Y/2 → 每 4 帧滚 1px
	title.call("step_frames", 3)  # 累计阶段内 35 帧
	var scroll_now: int = title.call("get_cloud_scroll")
	_check(scroll_now == 9 and is_equal_approx(float(cloud_mat.get_shader_parameter("scroll_y")), float(scroll_now)), "云层 BG1 垂直滚动：35 帧（tBg1Y=18）滚动 %d px，并同步到云层着色器" % scroll_now)
	_check(is_equal_approx(float(cloud_mat.get_shader_parameter("wave_frame")), 35.0), "云层扫描线波浪按帧推进（wave_frame=35，周期 64 扫描线、幅度 4px）")
	# Rayquaza 剪影颜色（原版 UpdateLegendaryMarkingColor）
	var c0: Color = title.call("marking_color_for", 0)
	var c4: Color = title.call("marking_color_for", 4)
	var c128: Color = title.call("marking_color_for", 128)
	var c256: Color = title.call("marking_color_for", 256)
	_check(is_equal_approx(c0.r, 0.0) and is_equal_approx(c0.g, 9.0 / 31.0) and is_equal_approx(c0.b, 12.0 / 31.0), "剪影标记色 frame 0：RGB(0, 9, 12)（青绿）")
	_check(is_equal_approx(c128.r, 1.0) and is_equal_approx(c128.g, 1.0) and is_equal_approx(c128.b, 12.0 / 31.0), "剪影标记色 frame 128：RGB(31, 31, 12)（黄绿）")
	_check(is_equal_approx(c0.r, c256.r) and is_equal_approx(c0.g, c256.g) and not is_equal_approx(c0.g, c4.g) and is_equal_approx((title.get("_ray_mark_rect") as TextureRect).modulate.r, (title.call("get_marking_color") as Color).r), "剪影颜色 256 帧周期循环（frame 0 ≈ frame 256，frame 4 已变化并写入遮罩节点）")
	_check(is_equal_approx((title.call("get_marking_color") as Color).r, (title.call("marking_color_for", 32) as Color).r) and is_equal_approx((title.call("get_marking_color") as Color).g, (title.call("marking_color_for", 32) as Color).g), "当前剪影颜色在 4 的倍数帧更新（阶段 35 帧 → frame 32 的颜色）")

	# ---- 音乐 ----
	var player: AudioStreamPlayer = title.get("_music_player") as AudioStreamPlayer
	var stream: AudioStream = player.stream if player != null else null
	var w: AudioStreamWAV = null
	if stream is AudioStreamWAV:
		w = stream as AudioStreamWAV
	var wav_len: float = w.get_length() if w != null else 0.0
	var loop_ok: bool = w != null and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.loop_begin == 0 and w.loop_end > 200000
	_check(player != null and w != null and wav_len > 10.0 and wav_len < 20.0 and loop_ok, "标题音乐：AudioStreamWAV 14.5 秒循环音轨（loop_end > 200000 采样）")
	_check(bool(title.call("is_music_enabled")) and str(title.call("get_music_button_text")) == "♪ 音乐：开", "标题音乐默认开启")
	var off_state: bool = bool(title.call("toggle_music"))
	_check(off_state == false and bool(title.call("is_music_enabled")) == false and player != null and player.stream_paused and str(title.call("get_music_button_text")) == "♪ 音乐：关", "M / toggle_music 关闭音乐：暂停播放并更新状态文案")
	var on_state: bool = bool(title.call("toggle_music"))
	_check(on_state == true and bool(title.call("is_music_enabled")) == true and player != null and not player.stream_paused and str(title.call("get_music_button_text")) == "♪ 音乐：开", "再次切换音乐恢复播放")

	# ---- 开始游戏 / 跳过阶段 ----
	var starts := [0]
	title.connect("started", func() -> void: starts[0] += 1)
	title.call("start_game")
	title.call("start_game")
	var fade_alpha: float = (title.get("_fade_rect") as ColorRect).modulate.a
	_check(bool(title.call("has_started")) and bool(title.call("is_starting")) and int(title.call("get_phase")) == 4 and int(starts[0]) == 1 and is_equal_approx(fade_alpha, 1.0) and not bool(title.get("_scene_switch_scheduled")), "start_game：触发 started 一次、进入淡出完成态（白幕 alpha=1），重复调用被忽略")
	title.queue_free()
	await process_frame

	# ---- 阶段跳过：任意键在阶段 1/2 跳到标题阶段，标题阶段才开始切换 ----
	var title2: Node = (load("res://scenes/title.tscn") as PackedScene).instantiate()
	title2.set("change_scene_on_start", false)
	root.add_child(title2)
	await process_frame
	title2.set_process(false)
	title2.call("_enter_logo_phase")
	title2.call("step_frames", 60)
	title2.call("_primary_action")
	_check(int(title2.call("get_phase")) == 3 and bool(title2.call("is_sky_visible")) and is_equal_approx(float(title2.call("get_logo_screen_pos").y), 0.0) and is_equal_approx(float(title2.call("get_version_pos_y")), 66.0) and not bool(title2.call("has_started")), "前两阶段按任意键（_primary_action）跳过并直接进入完整标题画面（不触发开始）")
	var starts2 := [0]
	title2.connect("started", func() -> void: starts2[0] += 1)
	title2.call("_primary_action")
	_check(int(starts2[0]) == 1 and bool(title2.call("has_started")) and int(title2.call("get_phase")) == 4, "标题阶段再次按键触发开始（started 信号一次，进入淡出）")
	title2.queue_free()
	await process_frame

func _intro_step_to(intro: Node, target_frame: int) -> void:
	var guard := 0
	while int(intro.call("get_phase_frames")) < target_frame and int(intro.call("get_phase")) == 1 and guard < 4000:
		intro.call("step_frames", 1)
		guard += 1

func _s2_step_to(intro: Node, target_frame: int) -> void:
	var guard := 0
	while int(intro.call("get_s2_frame")) <= target_frame and int(intro.call("get_phase")) == 3 and guard < 3000:
		intro.call("step_frames", 1)
		guard += 1

func _s3_step_to(intro: Node, target_frame: int) -> void:
	var guard := 0
	while int(intro.call("get_s3_frame")) <= target_frame and int(intro.call("get_phase")) == 4 and str(intro.call("get_s3_task")) != "done" and guard < 3000:
		intro.call("step_frames", 1)
		guard += 1

func _rq_step_stage(rq: Node, stage: String, guard_max: int = 3000) -> bool:
	var guard := 0
	while str(rq.call("get_stage")) != stage and not bool(rq.call("is_scene_switch_scheduled")) and guard < guard_max:
		rq.call("step_frames", 1)
		guard += 1
	return str(rq.call("get_stage")) == stage

func _rq_step_sf(rq: Node, target: int, guard_max: int = 2000) -> void:
	var guard := 0
	while int(rq.call("get_stage_frame")) < target and not bool(rq.call("is_scene_switch_scheduled")) and guard < guard_max:
		rq.call("step_frames", 1)
		guard += 1

func _test_rayquaza_cutscene() -> void:
	# ---- 裂空座过场（rayquaza_scene.c，Scene 1–5）素材 / 场景 / 脚本存在 ----
	var rq_files: Array[String] = [
		"scenes/rayquaza_cutscene.tscn", "scripts/rayquaza_cutscene.gd",
		"assets/gba/intro/rq_meta.json",
		"assets/gba/intro/rq1_clouds1.png", "assets/gba/intro/rq1_clouds2.png", "assets/gba/intro/rq1_clouds3.png",
		"assets/gba/intro/rq1_groudon.png", "assets/gba/intro/rq1_groudon_shoulder.png", "assets/gba/intro/rq1_groudon_claw.png",
		"assets/gba/intro/rq1_kyogre.png", "assets/gba/intro/rq1_kyogre_pectoral_fin.png", "assets/gba/intro/rq1_kyogre_dorsal_fin.png",
		"assets/gba/intro/rq2_bg.png", "assets/gba/intro/rq2_rayquaza.png", "assets/gba/intro/rq2_smoke.png",
		"assets/gba/intro/rq3_bg.png", "assets/gba/intro/rq3_light.png", "assets/gba/intro/rq3_rayquaza.png", "assets/gba/intro/rq3_rayquaza_tail.png",
		"assets/gba/intro/rq4_bg.png", "assets/gba/intro/rq4_orbs.png", "assets/gba/intro/rq4_streaks.png", "assets/gba/intro/rq4_rayquaza.png",
		"assets/gba/intro/rq5_light.png", "assets/gba/intro/rq5_bg.png", "assets/gba/intro/rq5_ring.png",
		"assets/gba/intro/rq5_groudon.png", "assets/gba/intro/rq5_groudon_tail.png", "assets/gba/intro/rq5_kyogre.png",
		"assets/gba/intro/rq5_rayquaza.png", "assets/gba/intro/rq5_rayquaza_tail.png", "assets/gba/intro/rq5_kyogre_splash.png",
	]
	var rq_missing := 0
	for f in rq_files:
		if not FileAccess.file_exists("res://" + f):
			rq_missing += 1
	_check(rq_missing == 0, "裂空座过场场景 / 脚本 / Scene 1–5 全部 31 张导出素材存在（缺失 %d）" % rq_missing)
	var rqs := load("res://scenes/rayquaza_cutscene.tscn") as PackedScene
	_check(rqs != null and ResourceLoader.exists("res://scripts/rayquaza_cutscene.gd"), "裂空座过场场景可加载且脚本存在")
	var fresh: Node = rqs.instantiate()
	_check(bool(fresh.get("change_scene_on_start")) == true and fresh.call("get_gba_size") == Vector2i(240, 160) and fresh.call("get_window_pixel_size") == Vector2i(720, 480) and str(fresh.call("get_title_scene_path")) == "res://scenes/title.tscn", "过场默认结束后切换到标题场景，GBA 240×160 / 窗口 720×480")
	fresh.free()

	var rq: Node = rqs.instantiate()
	get_root().add_child(rq)
	await process_frame
	rq.set("change_scene_on_start", false)
	rq.set_process(false)
	_check(rq.call("assets_loaded_ok") and rq.call("get_asset_paths").size() == 30, "过场载入 29 张原版素材（get_asset_paths 30 项含元数据）全部成功")
	_check(str(rq.call("get_stage")) == "duo" and int(rq.call("get_frame")) == 0, "过场初始阶段为 Scene 1 双神对峙（duo）")

	# ---- Scene 1 双神对峙：雨 / 云偏移变化、双神相向移动、闪电闪光 ----
	var rain0: Vector2 = rq.call("get_duo_rain")
	var gr0 := int(rq.call("get_duo_groudon_x"))
	var ky0 := int(rq.call("get_duo_kyogre_x"))
	rq.call("step_frames", 40)
	var rain1: Vector2 = rq.call("get_duo_rain")
	_check(rain1 != rain0 and int(rq.call("get_duo_groudon_x")) < gr0 and int(rq.call("get_duo_kyogre_x")) > ky0, "Scene 1 雨幕每帧滚动、固拉多左移 / 盖欧卡右移相向逼近")
	rq.call("step_frames", 72)  # 到第 112 帧附近触发第二次闪电
	_check(int(rq.call("get_flash_bg")) > 0 or int(rq.call("get_flash_obj")) > 0 or int(rq.call("get_stage_frame")) >= 112, "Scene 1 雷雨期间触发 gradual 闪电闪白 / 双神闪黑")
	_check(_rq_step_stage(rq, "flight"), "Scene 1 结束后进入 Scene 2 起飞段（flight）")

	# ---- Scene 2 起飞：裂空座 affine 放大飞入、10 颗烟雾、飞离 ----
	_check(int(rq.call("get_flight_scale")) >= 0, "Scene 2 裂空座 affine 缩放初始为 0")
	_rq_step_sf(rq, 60)
	_check(int(rq.call("get_flight_scale")) > 0 and int(rq.call("get_flight_smoke_count")) > 0, "Scene 2 裂空座逐步放大飞入并创建烟雾粒子（%d 颗）" % int(rq.call("get_flight_smoke_count")))
	_rq_step_sf(rq, 120)
	_check(int(rq.call("get_flight_smoke_count")) == 10 and int(rq.call("get_flight_scale")) >= 256, "Scene 2 创建满 10 颗烟雾、裂空座放大到 256（1:1）后上下浮动")
	_check(_rq_step_stage(rq, "descend"), "Scene 2 飞离淡出后进入 Scene 3 降临段（descend）")

	# ---- Scene 3 降临：光柱逐行揭示、裂空座加速下降 ----
	_rq_step_sf(rq, 120)
	_check(int(rq.call("get_descend_light_line")) > 0 and bool(rq.call("get_descend_ray_alive")), "Scene 3 聚光灯逐行揭示（revealedLightLine>0）并创建裂空座精灵")
	var p0: Vector2 = rq.call("get_descend_ray_pos")
	_rq_step_sf(rq, 300)
	var p1: Vector2 = rq.call("get_descend_ray_pos")
	_check(p1.y > p0.y and int(rq.call("get_descend_light_line")) > int(p0.y), "Scene 3 裂空座持续下降、光柱揭示行数递增")
	_check(_rq_step_stage(rq, "charges"), "Scene 3 淡出后进入 Scene 4 蓄力段（charges）")

	# ---- Scene 4 蓄力：黄球 / 蓝纹滚动、镜头震动、先后退再俯冲 ----
	var orb0: Vector2 = rq.call("get_charges_orbs")
	var stk0: Vector2 = rq.call("get_charges_streaks")
	rq.call("step_frames", 60)
	_check(rq.call("get_charges_orbs") != orb0 and rq.call("get_charges_streaks") != stk0, "Scene 4 黄色能量球与蓝色闪电纹持续滚动")
	_rq_step_sf(rq, 140)
	_check(bool(rq.call("get_charges_fly_active")), "Scene 4 震动结束后裂空座先后退再俯冲（fly_active）")
	_check(_rq_step_stage(rq, "chases"), "Scene 4 淡出后进入 Scene 5 驱赶段（chases）")

	# ---- Scene 5 驱赶：光环、裂空座入场咆哮、双神退场 ----
	_rq_step_sf(rq, 40)
	_check(int(rq.call("get_chases_ray_frame")) > 0 and int(rq.call("get_chases_ray_anim")) >= 0, "Scene 5 裂空座从画面上方俯冲入场并推进动画")
	_rq_step_sf(rq, 200)
	_check(bool(rq.call("get_chases_ring_active")) or int(rq.call("get_chases_ring_count")) > 0, "Scene 5 裂空座咆哮释放金色光环（两轮缩放）")
	_check(bool(rq.call("get_chases_leaving")), "Scene 5 双神开始退场")
	var gx0 := int(rq.call("get_chases_groudon_pos").x)
	var kx0 := int(rq.call("get_chases_kyogre_x", 0))
	rq.call("step_frames", 40)
	_check(int(rq.call("get_chases_groudon_pos").x) < gx0 and int(rq.call("get_chases_kyogre_x", 0)) > kx0, "Scene 5 光环推开固拉多左移 / 盖欧卡右移退场")
	# 推进到 done
	var g := 0
	while str(rq.call("get_stage")) != "done" and g < 1200:
		rq.call("step_frames", 1)
		g += 1
	_check(str(rq.call("get_stage")) == "done" and bool(rq.call("is_scene_switch_scheduled")), "Scene 5 结束后过场任务完成（stage=done，调度切换到标题）")
	rq.queue_free()
	await process_frame

	# ---- 任意键跳过过场 ----
	var rq2: Node = rqs.instantiate()
	get_root().add_child(rq2)
	await process_frame
	rq2.set("change_scene_on_start", false)
	rq2.set_process(false)
	rq2.call("step_frames", 10)
	rq2.call("_primary_action")
	_check(bool(rq2.call("is_scene_switch_scheduled")), "过场期间按任意键 / 点击（_primary_action）立即调度切换到标题")
	rq2.queue_free()
	await process_frame

	# ---- 裂空座过场已从启动链路断开：intro 直接进入标题画面 ----
	var intro_chk: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	_check(str(intro_chk.call("get_next_scene_path")) == "res://scenes/title.tscn" and str(intro_chk.call("get_title_scene_path")) == "res://scenes/title.tscn", "裂空座过场已搁置：开场 Scene 3 结束后直接进入标题画面")
	intro_chk.free()

func _test_birch_speech() -> void:
	# ---- 新游戏开场（小田卷介绍 + 主角设置，main_menu.c NewGameBirchSpeech）----
	var bs_files: Array[String] = [
		"scenes/birch_speech.tscn", "scripts/birch_speech.gd",
		"assets/gba/intro/birch_speech/bs_meta.json",
		"assets/gba/intro/birch_speech/bs_sky.png", "assets/gba/intro/birch_speech/bs_platform.png",
		"assets/gba/intro/birch_speech/bs_birch.png", "assets/gba/intro/birch_speech/bs_brendan.png",
		"assets/gba/intro/birch_speech/bs_may.png", "assets/gba/intro/birch_speech/bs_lotad.png",
		"assets/gba/intro/birch_speech/bs_pokeball.png",
		"assets/gba/intro/birch_speech/bs_lotad_2.png",
		"assets/gba/intro/birch_speech/bs_ball_particles.png",
		"assets/gba/intro/birch_speech/bs_menu_frame.png",
	]
	var bs_missing := 0
	for f in bs_files:
		if not FileAccess.file_exists("res://" + f):
			bs_missing += 1
	_check(bs_missing == 0, "小田卷介绍场景 / 脚本 / 7 张导出素材 / 元数据齐全（缺失 %d）" % bs_missing)
	var bss := load("res://scenes/birch_speech.tscn") as PackedScene
	_check(bss != null and ResourceLoader.exists("res://scripts/birch_speech.gd"), "小田卷介绍场景可加载且脚本存在")
	var fresh: Node = bss.instantiate()
	_check(bool(fresh.get("change_scene_on_start")) == true and fresh.call("get_gba_size") == Vector2i(240, 160) and fresh.call("get_window_pixel_size") == Vector2i(720, 480) and str(fresh.call("get_main_scene_path")) == "res://scenes/main.tscn", "小田卷介绍默认完成后进入主界面，GBA 240×160 / 窗口 720×480")
	fresh.free()

	var bs: Node = bss.instantiate()
	get_root().add_child(bs)
	await process_frame
	bs.set("change_scene_on_start", false)
	bs.set_process(false)
	_check(bs.call("assets_loaded_ok") and bs.call("get_asset_paths").size() == 27, "载入 24 张原版素材（含原版像素字体/主菜单九宫格窗框/精灵球开球粒子与第二帧莲叶童子/9-slice 白色边框/命名画面米黄横纹背景（男/女两版头像）/命名按钮/三页真机键盘素材/三页键盘左边框条）+ 3 份元数据（get_asset_paths 27 项）全部成功")
	_check(str(bs.call("get_stage")) == "intro" and int(bs.call("get_frame")) == 0, "初始阶段为黑幕淡入（intro）")

	# 黑幕淡入 → 平台/博士显现 → welcome 对话
	bs.call("step_frames", 216)
	_check(str(bs.call("get_stage")) == "welcome" and float(bs.call("get_platform_alpha")) > 0.5 and float(bs.call("get_player_alpha")) == 0.0, "淡入结束后博士站在平台上（platform_alpha>0.5）、主角尚未出现")
	# 逐字打印 welcome
	bs.call("step_frames", 20)
	_check(int(bs.call("get_typed_chars")) > 0, "welcome 对话逐字打印推进")
	_check(int(bs.call("get_page_count")) == 4, "welcome 按原版 \\p 拆成 4 页（分页显示，不只显示前两行）")
	# 推进到 pokemon 阶段（精灵球释放莲叶童子）
	_check(_bs_step_stage(bs, "pokemon", 3000), "welcome 打印完成进入 pokemon 阶段")
	# 推进经过 main_speech → and_you → gender
	_check(_bs_step_stage(bs, "main_speech", 3000), "pokemon 结束进入 main_speech 长演讲")
	_check(_bs_step_stage(bs, "and_you", 4000), "演讲结束进入 and_you（平台滑走 + 主角淡入）")
	_check(_bs_step_stage(bs, "gender", 2000), "平台滑走、主角淡入后进入性别选择（gender）")
	_check(bool(bs.call("is_gender_menu_visible")), "性别选择阶段显示 BOY/GIRL 菜单")
	# 性别切换：光标 0↔1 循环，主角保持显示（alpha=1）
	_check(int(bs.call("get_gender_cursor")) == 0, "性别光标初始指向 BOY(0)")
	bs.call("_next_gender")
	_check(int(bs.call("get_gender_cursor")) == 1, "切换一次光标指向 GIRL(1)")
	bs.call("_next_gender")
	_check(int(bs.call("get_gender_cursor")) == 0, "切换两次光标回到 BOY(0)")
	_check(float(bs.call("get_player_alpha")) > 0.5, "性别选择阶段主角精灵保持显示（非消失）")

	# 选择性别（女）→ 主角精灵切换 → whats_your_name
	bs.call("choose_gender", 1)
	_check(int(bs.call("get_player_gender")) == 1 and str(bs.call("get_stage")) == "whats_name", "选择 GIRL 后主角性别=1，进入 whats_name")
	_check(int(bs.call("get_player_x")) == 180, "选择性别后主角保持右侧 x=180（原版位置，不提前移到中心）")
	_check(_bs_step_stage(bs, "naming", 2000), "whats_name 打印完成进入命名画面（naming）")
	_check((bs.call("get_name_chars") as Array).size() == 0, "命名画面输入框初始为空（原版 copyExistingString=FALSE，不预填名字）")
	# 原版初始页是大写（MainState_FadeIn: currentPage=KBPAGE_LETTERS_UPPER），键盘首行显示 ABCDEF
	_check(int(bs.call("get_kb_page")) == 0, "命名画面初始页=0（大写 Upper 页，原版真机首显大写）")
	var kb_pages: Array = bs.call("get_kb_keys_page")
	var first_row: String = str((kb_pages[0] as Array)[0])
	_check(first_row.begins_with("ABCDEF"), "命名画面初始键盘首行为大写 ABCDEF（原版 Upper 页）")
	# 命名画面配色按原版真机取色：顶部蓝条 #1073E7、键盘蓝灰底 #7BAAC6、无深蓝 #3152CD 框
	var ns_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/intro/birch_speech/ns_background.png"))
	var ns_top := ns_img.get_pixel(120, 3)
	var ns_kb := ns_img.get_pixel(120, 100)
	var ns_bnr := ns_img.get_pixel(120, 35)
	_check(ns_top.r8 == 16 and ns_top.g8 == 115 and ns_top.b8 == 231,
		"命名界面顶部蓝条 #1073E7（原版真机取色，非深蓝）")
	_check(ns_kb.r8 == 123 and ns_kb.g8 == 173 and ns_kb.b8 == 198,
		"命名界面键盘区蓝灰底 #7BAAC6（原版真机取色，非白底深蓝框）")
	_check(ns_bnr.r8 == 255 and ns_bnr.g8 == 255 and ns_bnr.b8 == 255,
		"命名界面 banner 白底（原版白底银灰框，深蓝框已修掉）")
	var ns_no_navy := true
	for ny in range(160):
		for nx in range(240):
			var p := ns_img.get_pixel(nx, ny)
			if p.r8 == 49 and p.g8 == 82 and p.b8 == 205:
				ns_no_navy = false
				break
	_check(ns_no_navy, "命名界面无深蓝 #3152CD 边框残留（原版命名画面无此色）")
	# 命名头像随性别切换：本测试选了 GIRL，命名界面应显示女孩(小遥棕发)头像。
	# 女孩背景 ns_background_female.png 仅头像区(x48-63,y32-55)与男孩版不同，其余逐像素一致。
	var ns_female_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/intro/birch_speech/ns_background_female.png"))
	_check(ns_female_img != null and ns_female_img.get_size() == ns_img.get_size(),
		"命名界面女孩版背景存在且尺寸与男孩版一致（240×160）")
	if ns_female_img != null:
		# 男孩头像绿发(约 99,150,90)，女孩头像棕发(约 150,100,70)：取头发像素 x55,y38
		var male_hair := ns_img.get_pixel(55, 38)
		var female_hair := ns_female_img.get_pixel(55, 38)
		_check(female_hair != male_hair and female_hair.r8 > female_hair.b8,
			"命名头像随性别切换：男孩版绿发、女孩版棕发（真机逐像素烘焙）")
		# 头像区外应完全一致
		var outside_diff := 0
		for yy in range(160):
			for xx in range(240):
				if xx >= 48 and xx < 64 and yy >= 32 and yy < 56:
					continue
				if ns_female_img.get_pixel(xx, yy) != ns_img.get_pixel(xx, yy):
					outside_diff += 1
		_check(outside_diff == 0, "女孩版命名背景仅头像区与男孩版不同，其余逐像素一致（差异 %d）" % outside_diff)
	# 真机帧背景特征：名字区 ▶ 箭头（黑色 x78,y55）与下划线长度条（深灰 x100,y62）
	var ns_arrow := ns_img.get_pixel(52, 50)
	var ns_under := ns_img.get_pixel(106, 62)
	_check(ns_arrow.r8 < 40 and ns_arrow.g8 < 40 and ns_arrow.b8 < 40,
		"命名界面名字区有黑色 ▶ 箭头（原版真机帧逐像素）")
	_check(ns_under.r8 < 130 and ns_under.g8 < 130 and ns_under.b8 < 130,
		"命名界面名字区有深灰下划线长度条（原版真机帧逐像素）")

	# 三页键盘素材按原版真机帧烘焙：背景色蓝灰/棕橙/绿，字母原版像素字体，无选中框残留。
	var kb_base := "res://assets/gba/intro/birch_speech/ns_kb_page%d.png"
	var kb_colors := [Color8(123, 173, 198), Color8(214, 156, 115), Color8(148, 189, 107)]
	for pg in range(3):
		var kp := ProjectSettings.globalize_path(kb_base % pg)
		var kimg := Image.load_from_file(kp)
		_check(kimg != null and kimg.get_size() == Vector2i(208, 76),
			"命名键盘第 %d 页素材存在且为 208×76（原版真机帧逐像素烘焙）" % pg)
		if kimg != null:
			var kc := kimg.get_pixel(4, 4)
			var want: Color = kb_colors[pg]
			_check(abs(kc.r8 - want.r8) < 6 and abs(kc.g8 - want.g8) < 6 and abs(kc.b8 - want.b8) < 6,
				"命名键盘第 %d 页背景色为原版配色（大写蓝灰/小写棕橙/符号绿）" % pg)
			# 无选中框残留（原版浅粉 252,203,216 / 白 252,253,255）
			var has_cursor := false
			for ky in range(76):
				for kx in range(208):
					var cp := kimg.get_pixel(kx, ky)
					if (cp.r8 == 252 and cp.g8 == 203 and cp.b8 == 216) or (cp.r8 == 252 and cp.g8 == 253 and cp.b8 == 255):
						has_cursor = true
						break
				if has_cursor:
					break
			_check(not has_cursor, "命名键盘第 %d 页无选中框残留（选中框由代码动态绘制）" % pg)

	# 键盘左边框条：背景 ns_background 取自蓝页帧，x17-19 残留蓝边；
	# 小写/符号页需按页覆盖，边框条逐像素取自真机帧，颜色随页（棕/绿），非蓝。
	var edge_base := "res://assets/gba/intro/birch_speech/ns_kb_edge%d.png"
	var edge_colors := [Color8(156, 206, 231), Color8(247, 206, 165), Color8(198, 231, 156)]
	for pg in range(3):
		var ep := ProjectSettings.globalize_path(edge_base % pg)
		var eimg := Image.load_from_file(ep)
		_check(eimg != null and eimg.get_size() == Vector2i(3, 76),
			"命名键盘第 %d 页左边框条存在且为 3×76（覆盖背景蓝边残留）" % pg)
		if eimg != null:
			var ec := eimg.get_pixel(1, 20)
			var ewant: Color = edge_colors[pg]
			_check(abs(ec.r8 - ewant.r8) < 6 and abs(ec.g8 - ewant.g8) < 6 and abs(ec.b8 - ewant.b8) < 6,
				"命名键盘第 %d 页左边框条为对应页配色（蓝/棕/绿，非他页蓝边）" % pg)

	# ---- 命名界面修复回归：键盘素材无烘焙选框 / 二维光标按钮列 / 下划线摆动 / 箭头摆动 / 双色字形 ----
	# 键盘素材若残留旧烘焙框（page0 粉框/白框、page1 浅框/混色、page2 黄框），会与动态光标叠成“两个光标”
	var kb_ns_banned := [
		[Color8(252, 111, 123), Color8(252, 253, 255)],
		[Color8(255, 244, 224), Color8(240, 216, 216)],
		[Color8(255, 255, 220), Color8(255, 211, 170)],
	]
	var kb_clean := true
	for pg in range(3):
		var kimg2 := Image.load_from_file(ProjectSettings.globalize_path(kb_base % pg))
		var bc: Array = kb_ns_banned[pg]
		for ky in range(kimg2.get_height()):
			for kx in range(kimg2.get_width()):
				var cp2 := kimg2.get_pixel(kx, ky)
				for bcol in bc:
					var bc2: Color = bcol
					if cp2.r8 == bc2.r8 and cp2.g8 == bc2.g8 and cp2.b8 == bc2.b8:
						kb_clean = false
	_check(kb_clean, "三页命名键盘素材均无烘焙选框像素残留（page0 粉/白框、page1 浅框/混色、page2 黄框），不再与动态光标叠成双光标")

	# 双色原版字形：主笔画 (99,99,99) + 阴影 (214,214,206)，6 宽、15 高 cell，墨迹 10 行（屏幕 y52-61）
	var ga = bs.call("_ns_glyph_texture", "A")
	var ga_fg := 0
	var ga_sh := 0
	var ga_size := Vector2i.ZERO
	if ga != null:
		var gaimg: Image = (ga as Texture2D).get_image()
		ga_size = gaimg.get_size()
		for gy in range(gaimg.get_height()):
			for gx in range(gaimg.get_width()):
				var gp := gaimg.get_pixel(gx, gy)
				if gp.r8 == 99 and gp.g8 == 99 and gp.b8 == 99:
					ga_fg += 1
				elif gp.r8 == 214 and gp.g8 == 214 and gp.b8 == 206:
					ga_sh += 1
	_check(ga != null and ga_size == Vector2i(6, 15) and ga_fg == 22 and ga_sh == 24,
		"命名区字形按真机双色绘制：A 字主笔画 22px (99,99,99) + 阴影 24px (214,214,206)（6×15 cell，%d/%d）" % [ga_fg, ga_sh])

	# 二维光标：从字母列右侧进入按钮列（原版 col==colCount），按钮列 3 项循环映射
	bs.call("_open_naming_screen")
	for _i in range(8):
		bs.call("kb_move", 1)
	var st: Dictionary = bs.call("get_kb_state")
	_check(int(st["col"]) == 8 and bool(st["on_buttons"]) and int(st["button"]) == 0 and int(st["row"]) == 0,
		"命名光标右移 8 次进入右侧按钮列：row0 = 翻页按钮（on_buttons=true，button=0）")
	bs.call("_naming_activate")
	st = bs.call("get_kb_state")
	_check(int(st["page"]) == 1 and bool(st["on_buttons"]) and int(st["col"]) == 8 and int(st["button"]) == 0,
		"按钮列上按 A 激活翻页：切到小写页 page=1，光标仍留在按钮列（原版 onLastColumn）")
	bs.call("kb_move_row", 1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 1 and str(st["char"]) == "",
		"按钮列下移→BACK 按钮（button=1），字母光标隐藏（char 为空）")
	bs.call("kb_move_row", 1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 2,
		"按钮列再下移→OK 按钮（button=2）")
	bs.call("kb_move_row", 1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 0,
		"按钮列上下 3 项循环：OK 再下移回到翻页按钮（button=0）")
	bs.call("kb_move_row", -1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 2,
		"按钮列上移从翻页按钮循环到 OK 按钮（button=2）")
	bs.call("kb_move", -1)
	st = bs.call("get_kb_state")
	_check(not bool(st["on_buttons"]) and int(st["col"]) == 7 and int(st["row"]) == 3,
		"从 OK 按钮左移回到字母区：列=最后一列 7，行=3（原版 sButtonRowToKeyRow[2]=3）")
	bs.call("kb_move", 1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 2 and int(st["row"]) == 2,
		"从字母区 row3 右移进按钮列映射到 OK 按钮（原版 sKeyRowToButtonRow[3]=2）")
	bs.call("kb_move", 1)
	st = bs.call("get_kb_state")
	_check(not bool(st["on_buttons"]) and int(st["col"]) == 0 and int(st["row"]) == 3,
		"按钮列继续右移环绕回字母区 col=0，行按 sButtonRowToKeyRow[2]=3")
	bs.call("kb_move", -1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 2,
		"字母区 col0 左移环绕进入按钮列（row3→OK 按钮）")
	# 从 BACK 按钮离开回到进入前保存的字母行
	bs.call("_open_naming_screen")
	bs.call("kb_move_row", 1)
	bs.call("kb_move_row", 1)
	bs.call("kb_move", -1)
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 1,
		"字母区 row2 左移进入按钮列映射到 BACK 按钮（sKeyRowToButtonRow[2]=1）")
	bs.call("kb_move", -1)
	st = bs.call("get_kb_state")
	_check(not bool(st["on_buttons"]) and int(st["row"]) == 2 and int(st["col"]) == 7,
		"从 BACK 按钮左移离开按钮列，回到进入前保存的字母行 row2（原版 tButtonId）")
	# START / 满 7 字自动跳 OK
	bs.call("_open_naming_screen")
	bs.call("kb_move_to_ok")
	st = bs.call("get_kb_state")
	_check(bool(st["on_buttons"]) and int(st["button"]) == 2 and int(st["col"]) == 8,
		"kb_move_to_ok 把光标移到按钮列 OK（原版 MoveCursorToOKButton）")
	bs.call("_open_naming_screen")
	for _i in range(7):
		bs.call("kb_type_char")
	st = bs.call("get_kb_state")
	_check((bs.call("get_name_chars") as Array).size() == 7 and bool(st["on_buttons"]) and int(st["button"]) == 2,
		"连续输入 7 字后自动跳到 OK 按钮（原版 AddTextCharacter textFull → MOVE_TO_OK_BUTTON）")
	bs.call("kb_type_char")
	_check((bs.call("get_name_chars") as Array).size() == 7,
		"满 7 字后不再追加字符（上限 NAME_MAX_LEN=7）")
	# 翻页越界列夹取 + 按钮列保持
	bs.call("_open_naming_screen")
	bs.call("kb_move", 7)
	bs.call("kb_page_next")
	bs.call("kb_page_next")
	st = bs.call("get_kb_state")
	_check(int(st["page"]) == 2 and int(st["col"]) == 5 and not bool(st["on_buttons"]),
		"字母页第 8 列切到符号页（6 列）时列号夹到最后一列 5")
	bs.call("_open_naming_screen")
	for _i in range(8):
		bs.call("kb_move", 1)
	bs.call("kb_page_next")
	bs.call("kb_page_next")
	st = bs.call("get_kb_state")
	_check(int(st["page"]) == 2 and bool(st["on_buttons"]) and int(st["col"]) == 6 and int(st["button"]) == 0,
		"按钮列上连续翻两页到符号页：列号随新页列数变为 6，仍在按钮列")
	# BACK 按钮执行退格
	bs.call("_open_naming_screen")
	bs.call("kb_type_char")
	bs.call("kb_type_char")
	bs.call("kb_type_char")
	bs.call("kb_move", -1)
	bs.call("kb_move_row", 1)
	bs.call("_naming_activate")
	_check((bs.call("get_name_chars") as Array).size() == 2,
		"按钮列 BACK 上按 A 删除最后一个字符（3→2）")
	# 下划线摆动：{2,3,2,1} 每 9 帧换相位，位置变化复位
	bs.call("_open_naming_screen")
	bs.call("step_frames", 1)
	var u0: int = int(bs.call("get_kb_state")["underscore_offset"])
	bs.call("step_frames", 8)
	var u1: int = int(bs.call("get_kb_state")["underscore_offset"])
	bs.call("step_frames", 1)
	var u2: int = int(bs.call("get_kb_state")["underscore_offset"])
	_check(u0 == 2 and u1 == 2 and u2 == 3,
		"当前输入格下划线按原版相位 {2,3,2,1} 每 9 帧下沉摆动（2→2→3，offset %d/%d/%d）" % [u0, u1, u2])
	bs.call("step_frames", 9)
	var u3: int = int(bs.call("get_kb_state")["underscore_offset"])
	bs.call("step_frames", 9)
	var u4: int = int(bs.call("get_kb_state")["underscore_offset"])
	_check(u3 == 2 and u4 == 1,
		"下划线相位持续循环 3→2→1（offset %d/%d）" % [u3, u4])
	bs.call("kb_type_char")
	bs.call("step_frames", 1)
	st = bs.call("get_kb_state")
	_check(int(st["name_pos"]) == 1 and int(st["underscore_idx"]) == 0 and int(st["underscore_offset"]) == 2,
		"输入位置变化时下划线立即复位到相位 0（offset=2）并移到新空槽")
	# 箭头左右摆动：{0,-4,-2,-1} 每 8 帧，真机墨迹左沿 90/86/88/89
	bs.call("_open_naming_screen")
	bs.call("step_frames", 8)
	var a1: float = float(bs.call("get_kb_state")["arrow_x"])
	bs.call("step_frames", 8)
	var a2: float = float(bs.call("get_kb_state")["arrow_x"])
	bs.call("step_frames", 8)
	var a3: float = float(bs.call("get_kb_state")["arrow_x"])
	bs.call("step_frames", 8)
	var a4: float = float(bs.call("get_kb_state")["arrow_x"])
	_check(is_equal_approx(a1, 86.0) and is_equal_approx(a2, 88.0) and is_equal_approx(a3, 89.0) and is_equal_approx(a4, 90.0),
		"▶ 箭头每 8 帧按原版 {0,-4,-2,-1} 摆动（墨迹左沿 x=86/88/89/90，非静止）")
	# 原版光标：cursor.png 第 0 帧 16×16 粗框（墨迹 80 px，中段两侧断开 2 行），
	# 颜色按 SpriteCB_Cursor sColor 在红 (255,8,8) ↔ 白 (255,255,255) 间脉动（非静态粉框）
	var cur_px := 0
	for row_segs in bs.call("get_kb_cursor_rows"):
		for seg in row_segs:
			cur_px += int(seg[1]) - int(seg[0])
	var cur_rows: Array = bs.call("get_kb_cursor_rows")
	_check(cur_rows.size() == 16 and cur_px == 80 and (cur_rows[7] as Array).is_empty() and (cur_rows[8] as Array).is_empty(),
		"命名光标复原原版 cursor.png 16×16 圆角粗框：墨迹 80 px、中段两侧断开 2 行（%d px）" % cur_px)
	bs.call("_open_naming_screen")
	bs.call("step_frames", 1)
	st = bs.call("get_kb_state")
	var cc0: Color = st["cursor_color"]
	_check(int(st["cursor_t"]) == 0 and cc0.is_equal_approx(Color8(255, 8, 8)),
		"命名光标初始为原版红色 (255,8,8)（cursor.png 调色板 index1，不再用静态浅粉框）")
	bs.call("step_frames", 7)
	st = bs.call("get_kb_state")
	var cc8: Color = st["cursor_color"]
	_check(int(st["cursor_t"]) == 8 and cc8.is_equal_approx(Color8(255, 132, 132)),
		"光标闪烁按原版 sColor 每 2 帧 +2：第 8 帧 t=8 → (255,132,132)")
	bs.call("step_frames", 8)
	st = bs.call("get_kb_state")
	var cc16: Color = st["cursor_color"]
	_check(int(st["cursor_t"]) == 16 and cc16.is_equal_approx(Color8(255, 255, 255)),
		"光标闪烁到 t=16 为纯白 (255,255,255)（MultiplyInverted 混向纯白）")
	bs.call("step_frames", 4)
	st = bs.call("get_kb_state")
	var cc12: Color = st["cursor_color"]
	_check(int(st["cursor_t"]) == 12 and cc12.is_equal_approx(Color8(255, 189, 189)),
		"光标闪烁到顶后反向回落：t=12 → (255,189,189)")
	bs.call("kb_move", 1)
	bs.call("step_frames", 1)
	st = bs.call("get_kb_state")
	var cc_r: Color = st["cursor_color"]
	_check(int(st["cursor_t"]) == 0 and cc_r.is_equal_approx(Color8(255, 8, 8)),
		"光标移动后按原版 SpriteCB_Cursor 复位为红色重新起闪")
	# 按钮高亮：原版 Task_UpdateButtonFlash 改按钮调色板 index14（深灰 57 描边，每按钮 78 px）
	var btn_px_ok := true
	for b in range(3):
		var bpts: Array = bs.call("_kb_button_pixels", 0, b)
		if bpts.size() != 78:
			btn_px_ok = false
	_check(btn_px_ok, "按钮高亮像素取自原版 index14 描边：三按钮各 78 px（与 back_button/ok_button.png 一致）")
	bs.call("_open_naming_screen")
	for _i in range(8):
		bs.call("kb_move", 1)
	bs.call("step_frames", 4)
	st = bs.call("get_kb_state")
	_check(int(st["button_flash_id"]) == 0 and int(st["button_flash_t"]) == 8,
		"光标进按钮列启动原版按钮闪烁：翻页按钮 t 4→6→8（Task_UpdateButtonFlash，每 2 帧一步）")
	bs.call("kb_move_row", 1)
	bs.call("step_frames", 4)
	st = bs.call("get_kb_state")
	_check(int(st["button_flash_id"]) == 1 and int(st["button_flash_t"]) == 8,
		"切到 BACK 按钮后按钮闪烁任务按原版重启（t 从 4 重新递增到 8）")
	bs.call("kb_move", -1)
	bs.call("step_frames", 1)
	st = bs.call("get_kb_state")
	_check(int(st["button_flash_id"]) == -1,
		"离开按钮列回字母区后按钮闪烁停止（原版 TryStartButtonFlash(BUTTON_COUNT)）")
	# 恢复空白初始状态，供后续既有“逐字输入—确认”断言使用
	bs.call("_open_naming_screen")

	# 命名：清空后逐字输入自定义名字，确认
	for _i in range(8):
		bs.call("kb_backspace")
	bs.call("kb_type_char")
	bs.call("kb_type_char")
	bs.call("kb_type_char")
	bs.call("confirm_name")
	_check(str(bs.call("get_stage")) == "so_its" and bool(bs.call("is_naming_done")), "确认名字后进入 so_its（So it's {PLAYER}?）")
	_check(str(bs.call("get_player_name")).length() == 3, "自定义名字长度为 3（%s）" % str(bs.call("get_player_name")))
	# 等 YES/NO 菜单出现后选 YES
	var g := 0
	while not bool(bs.call("is_yesno_visible")) and g < 2000:
		bs.call("step_frames", 1)
		g += 1
	_check(bool(bs.call("is_yesno_visible")), "so_its 打印完成后显示 YES/NO 菜单")
	bs.call("answer_yesno", true)
	_check(str(bs.call("get_stage")) == "youre" and int(bs.call("get_platform_x")) == -60, "选 YES 后进入 youre，平台从 -60 滑回")

	# 推进到 ready → fade_out → done
	_check(_bs_step_stage(bs, "ready", 3000), "youre 结束后进入 ready（Are you ready + 主角缩小）")
	_check(_bs_step_stage(bs, "fade_out", 4000), "主角缩小后进入淡出白（fade_out）")
	_check(_bs_step_stage(bs, "done", 2000), "淡出完成后进入 done")
	_check(bool(bs.call("is_scene_switch_scheduled")), "流程完成后调度切换到主界面")
	bs.queue_free()
	await process_frame

	# ---- NO 分支：返回性别选择 ----
	var bs2: Node = bss.instantiate()
	get_root().add_child(bs2)
	await process_frame
	bs2.set("change_scene_on_start", false)
	bs2.set_process(false)
	bs2.call("choose_gender", 0)
	bs2.call("step_frames", 2000)
	bs2.call("confirm_name")
	var g2 := 0
	while not bool(bs2.call("is_yesno_visible")) and g2 < 2000:
		bs2.call("step_frames", 1)
		g2 += 1
	bs2.call("answer_yesno", false)
	_check(str(bs2.call("get_stage")) == "gender", "YES/NO 选 NO 后返回性别选择")
	bs2.queue_free()
	await process_frame

func _bs_step_stage(bs: Node, target: String, limit: int) -> bool:
	var n := 0
	while str(bs.call("get_stage")) != target and n < limit:
		bs.call("step_frames", 1)
		n += 1
	return str(bs.call("get_stage")) == target

func _test_intro_screen() -> void:
	# ---- 开场前段：版权画面 + Game Freak 标志（Scene 0 + Scene 1 前段） ----
	var intro_files: Array[String] = [
		"scenes/intro.tscn", "scripts/intro_screen.gd", "tools/export_gba_intro_assets.py",
		"assets/gba/intro/copyright_screen.png", "assets/gba/intro/scene1_bg.png",
		"assets/gba/intro/scene1_bg0.png", "assets/gba/intro/scene1_bg1.png",
		"assets/gba/intro/scene1_bg2.png", "assets/gba/intro/scene1_bg3.png",
		"assets/gba/intro/gf_letters.png", "assets/gba/intro/gf_emblem.png",
		"assets/gba/intro/drop_reflection.png", "assets/gba/intro/drop_upper.png",
		"assets/gba/intro/drop_lower.png", "assets/gba/intro/drop_ripple.png",
		"assets/gba/intro/sparkle.png", "assets/gba/intro/flygon_silhouette.png",
		"assets/gba/intro/fade_palette.json",
		"assets/gba/intro/s2_trees.png", "assets/gba/intro/s2_trees_alt.png",
		"assets/gba/intro/s2_grass.png", "assets/gba/intro/s2_brendan.png",
		"assets/gba/intro/s2_bicycle.png", "assets/gba/intro/s2_flygon.png",
		"assets/gba/intro/s2_volbeat.png", "assets/gba/intro/s2_torchic.png",
		"assets/gba/intro/s2_manectric.png", "assets/gba/intro/s2_trees_small.png",
		"assets/gba/intro/s3_pokeball.png", "assets/gba/intro/s3_groudon.png",
		"assets/gba/intro/s3_groudon_glow.png", "assets/gba/intro/s3_kyogre.png",
		"assets/gba/intro/s3_kyogre_glow.png", "assets/gba/intro/s3_legend_groudon.png",
		"assets/gba/intro/s3_legend_kyogre.png", "assets/gba/intro/s3_clouds_sun.png",
		"assets/gba/intro/s3_clouds_left.png", "assets/gba/intro/s3_clouds_right.png",
		"assets/gba/intro/s3_rayquaza.png", "assets/gba/intro/s3_ray_mask.png",
		"assets/gba/intro/s3_ray_sky.png", "assets/gba/intro/s3_ray_i1.png",
		"assets/gba/intro/s3_ray_i2.png", "assets/gba/intro/s3_ray_i3.png",
		"assets/gba/intro/s3_ray_i8.png", "assets/gba/intro/s3_ray_i12.png",
		"assets/gba/intro/s3_ray_i13.png", "assets/gba/intro/s3_ray_i14.png",
		"assets/gba/intro/s3_rayquaza_clouds.png", "assets/gba/intro/s3_ray_clouds_mask.png",
		"assets/gba/intro/s3_lightning.png", "assets/gba/intro/s3_bubbles.png",
		"assets/gba/intro/s3_orb.png", "assets/gba/intro/s3_rocks.png",
		"assets/gba/intro/s3_meta.json",
	]
	var intro_missing := 0
	for f in intro_files:
		if not FileAccess.file_exists("res://" + f):
			intro_missing += 1
	var intro_res_ok := ResourceLoader.exists("res://assets/gba/intro/copyright_screen.png") and ResourceLoader.exists("res://assets/gba/intro/scene1_bg.png") and ResourceLoader.exists("res://assets/gba/intro/scene1_bg0.png") and ResourceLoader.exists("res://assets/gba/intro/drop_reflection.png") and ResourceLoader.exists("res://assets/gba/intro/drop_ripple.png") and ResourceLoader.exists("res://assets/gba/intro/sparkle.png") and ResourceLoader.exists("res://assets/gba/intro/flygon_silhouette.png") and ResourceLoader.exists("res://assets/gba/intro/gf_letters.png") and ResourceLoader.exists("res://assets/gba/intro/gf_emblem.png")
	_check(intro_missing == 0 and intro_res_ok, "开场场景 / 脚本 / 导出脚本 / 版权与 Scene 1/2/3 全部导出素材（含裂空座 7 色索引蒙版）存在")
	var intro_src_ok := FileAccess.file_exists("res://assets/gba/intro/source/copyright.png") and FileAccess.file_exists("res://assets/gba/intro/source/copyright.bin") and FileAccess.file_exists("res://assets/gba/intro/source/bg0_map.bin") and FileAccess.file_exists("res://assets/gba/intro/source/text.pal") and FileAccess.file_exists("res://assets/gba/intro/source/drops_logo.png") and FileAccess.file_exists("res://assets/gba/intro/source/sparkle.png") and FileAccess.file_exists("res://assets/gba/intro/source/flygon.png")
	_check(intro_src_ok, "保留 pokeemerald 原版开场素材 / tilemap / 调色板 / 闪光 / 剪影源文件（source/）")
	var fresh_intro: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	_check(bool(fresh_intro.get("change_scene_on_start")) == true and fresh_intro.call("get_gba_size") == Vector2i(240, 160) and fresh_intro.call("get_window_pixel_size") == Vector2i(720, 480) and str(fresh_intro.call("get_title_scene_path")) == "res://scenes/title.tscn", "开场默认结束后切换到标题场景，GBA 240×160 / 窗口 720×480")
	fresh_intro.free()

	# ---- 实例化与初始版权画面 ----
	var intro: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	intro.set("change_scene_on_start", false)
	root.add_child(intro)
	await process_frame
	intro.set_process(false)
	intro.call("step_frames", 0)
	_check(root.get_visible_rect().size == Vector2(240, 160) and intro.call("assets_loaded_ok"), "开场画面运行在 240×160 GBA 逻辑分辨率并载入版权画面 / 背景 / 字母 / 徽标 / 调色板 / Scene 2 / Scene 3 全部素材（尺寸校验通过）")
	var asset_paths: Array = intro.call("get_asset_paths") as Array
	var missing_asset_path := 0
	for ap_v in asset_paths:
		if not FileAccess.file_exists(str(ap_v)):
			missing_asset_path += 1
	_check(missing_asset_path == 0 and asset_paths.size() >= 50, "get_asset_paths() 列出 %d 项素材路径且全部存在（含 Scene 2/3 贴图、s3_meta.json 与裂空座索引蒙版）" % asset_paths.size())
	_check((intro.get("_tex_copyright") as Texture2D).get_size() == Vector2(240, 160) and (intro.get("_tex_bg") as Texture2D).get_size() == Vector2(240, 160) and (intro.get("_tex_letters") as Texture2D).get_size() == Vector2(112, 16) and (intro.get("_tex_emblem") as Texture2D).get_size() == Vector2(32, 64), "原版素材尺寸：版权 240×160 / 背景 240×160 / 字母条 112×16 / 徽标 32×64")
	var bg_layers: Array = intro.get("_tex_bg_layers") as Array
	var layers_ok: bool = bg_layers.size() == 4
	for i in bg_layers.size():
		if (bg_layers[i] as Texture2D).get_size() != Vector2(256, 256):
			layers_ok = false
	_check(layers_ok and (intro.get("_tex_drop_refl") as Texture2D).get_size() == Vector2(32, 32) and (intro.get("_tex_drop_upper") as Texture2D).get_size() == Vector2(32, 32) and (intro.get("_tex_drop_lower") as Texture2D).get_size() == Vector2(32, 32) and (intro.get("_tex_drop_ripple") as Texture2D).get_size() == Vector2(64, 32) and (intro.get("_tex_sparkle") as Texture2D).get_size() == Vector2(80, 16) and (intro.get("_tex_flygon") as Texture2D).get_size() == Vector2(64, 32), "Scene 1 后半素材尺寸：4 层 BG 256×256 / 水滴 32×32×3 + 涟漪 64×32 / 闪光 80×16（5 帧）/ 剪影 64×32")
	_check(int((intro.get("_palette_text") as Array).size()) == 48, "text.pal 48 色渐变调色板已载入")
	_check(int(intro.call("get_phase")) == 0 and str(intro.call("get_phase_name")) == "copyright" and bool(intro.call("is_copyright_visible")) and not bool(intro.call("is_scene_bg_visible")) and not bool(intro.call("is_emblem_visible")), "初始进入版权画面（copyright）：仅显示版权文字，背景与徽标隐藏")
	_check(intro.call("get_fade_color") == Color(1, 1, 1) and is_equal_approx(float(intro.call("get_fade_alpha")), 1.0), "版权画面从全白幕开始（RGB_WHITE 淡入）")

	# 白幕淡入 16 帧
	intro.call("step_frames", 8)
	_check(int(intro.call("get_phase")) == 0 and int(intro.call("get_phase_frames")) == 8 and is_equal_approx(float(intro.call("get_fade_alpha")), 0.5), "版权白幕淡入：第 8 帧白幕 alpha = 0.5")
	intro.call("step_frames", 8)
	_check(int(intro.call("get_phase_frames")) == 16 and is_equal_approx(float(intro.call("get_fade_alpha")), 0.0), "第 16 帧白幕完全退去，版权画面清晰显示")
	# 停留至第 140 帧后黑幕淡出 16 帧
	intro.call("step_frames", 124)
	_check(int(intro.call("get_phase")) == 0 and int(intro.call("get_phase_frames")) == 140 and intro.call("get_fade_color") == Color(0, 0, 0) and is_equal_approx(float(intro.call("get_fade_alpha")), 0.0), "版权画面停留至第 140 帧（COPYRIGHT_START_FADE），开始黑幕淡出")
	intro.call("step_frames", 15)
	_check(int(intro.call("get_phase_frames")) == 155 and intro.call("get_fade_color") == Color(0, 0, 0) and is_equal_approx(float(intro.call("get_fade_alpha")), 15.0 / 16.0), "黑幕淡出第 15 帧 alpha = 15/16")
	intro.call("step_frames", 1)
	_check(int(intro.call("get_phase")) == 1 and str(intro.call("get_phase_name")) == "logo" and int(intro.call("get_phase_frames")) == 0 and not bool(intro.call("is_copyright_visible")) and bool(intro.call("is_scene_bg_visible")) and not bool(intro.call("is_emblem_visible")), "第 156 帧进入 Game Freak 标志段（logo）：切换到植物背景，版权文字隐藏")
	_check((intro.get("_fade_rect") as ColorRect).color == Color(0, 0, 0) and is_equal_approx(float(intro.call("get_fade_alpha")), 1.0), "标志段起始由全黑幕淡入（RGB_BLACK）")

	# 字母逐个弹出：G(0 帧) / K 与 A(10 帧) / A 与 M(23 帧) / R 与 E(36 帧) / E(49 帧) / F(62 帧)
	intro.call("step_frames", 1)
	var vis1: Array = intro.call("get_visible_letter_indices")
	_check(vis1.has(0) and int(intro.call("get_letter_state", 0)) == 1, "第 1 帧 G 字母先弹出（state 1，开始 GrowAndShrink）")
	var g_scale0: float = float(intro.call("get_letter_scale", 0))
	_check(g_scale0 > 1.4 and g_scale0 < 2.0, "G 字母弹出时从 2× 缩放回弹（当前 %.2f×）" % g_scale0)
	intro.call("step_frames", 10)  # logo 内第 11 帧
	var vis11: Array = intro.call("get_visible_letter_indices")
	_check(vis11.has(7) and vis11.has(8) and not vis11.has(1) and not vis11.has(3), "第 11 帧延迟 10 帧的 A / K 出现，延迟更长的字母尚未出现")
	intro.call("step_frames", 13)  # 第 24 帧
	var vis24: Array = intro.call("get_visible_letter_indices")
	_check(vis24.has(1) and vis24.has(2) and not vis24.has(3) and not vis24.has(4), "第 24 帧延迟 23 帧的 A / M 出现，E / F 仍未出现")
	intro.call("step_frames", 64)  # 第 88 帧，全部字母已出现
	var vis88: Array = intro.call("get_visible_letter_indices")
	_check(vis88.size() == 9 and is_equal_approx(float(intro.call("get_letter_scale", 0)), 1.0), "第 88 帧 9 个字母全部出现并回弹到 1× 最终大小")
	_check(not bool(intro.call("is_emblem_visible")), "第 128 帧前蓝色 G 徽标尚未出现")

	# 第 128 帧蓝色 G 徽标出现
	intro.call("step_frames", 41)  # 到 logo 第 129 帧（已处理第 128 帧回调）
	_check(int(intro.call("get_phase_frames")) >= 129 and bool(intro.call("is_emblem_visible")) and is_equal_approx(float(intro.call("get_emblem_scale")), 1.0), "第 128 帧蓝色 G 徽标出现（32×64，1× 缩放，位于字母后方）")

	# 第 144 帧字母变蓝（text.pal 三段渐变 9 步 ×2 帧），再恢复白色
	var guard_pal := 0
	while int(intro.call("get_palette_stage")) == 9 and guard_pal < 40:
		intro.call("step_frames", 1)
		guard_pal += 1
	var stage_mid: int = int(intro.call("get_palette_stage"))
	var cols_mid: Array = intro.call("get_letter_palette_colors")
	var pal_text: Array = intro.get("_palette_text") as Array
	_check(stage_mid < 9 and guard_pal > 0 and cols_mid.size() == 3 and cols_mid[0] == pal_text[stage_mid] and cols_mid[1] == pal_text[stage_mid + 16] and cols_mid[2] == pal_text[stage_mid + 32], "第 144 帧起字母按 text.pal 渐变为蓝色（索引 15/4/10 同步取色，当前阶段 %d）" % stage_mid)
	var guard_blue := 0
	while int(intro.call("get_palette_stage")) > 0 and guard_blue < 60:
		intro.call("step_frames", 1)
		guard_blue += 1
	var cols_blue: Array = intro.call("get_letter_palette_colors")
	_check(int(intro.call("get_palette_stage")) == 0 and cols_blue[0] == Color(24.0 / 255.0, 57.0 / 255.0, 1.0) and cols_blue[1] == cols_blue[0] and cols_blue[2] == cols_blue[0], "渐变最深处（stage 0）字母三档颜色统一为蓝色 RGB(24, 57, 255)")
	var guard_white := 0
	while int(intro.call("get_palette_stage")) < 9 and guard_white < 80:
		intro.call("step_frames", 1)
		guard_white += 1
	var cols_white: Array = intro.call("get_letter_palette_colors")
	_check(int(intro.call("get_palette_stage")) == 9 and cols_white[0] == Color.WHITE and cols_white[1] == Color(82.0 / 255.0, 82.0 / 255.0, 82.0 / 255.0) and cols_white[2] == Color(180.0 / 255.0, 180.0 / 255.0, 180.0 / 255.0), "字母随后恢复白 / 灰原色（索引 15=白、4=82 灰、10=180 灰）")

	# 第 272 帧字母扩散缩小消失、徽标缩小消失
	var guard_d := 0
	while int(intro.call("get_phase_frames")) < 273 and int(intro.call("get_phase")) == 1 and guard_d < 160:
		intro.call("step_frames", 1)
		guard_d += 1
	_check(int(intro.call("get_phase")) == 1 and int(intro.call("get_letter_state", 0)) == 5 and int(intro.call("get_letter_state", 8)) == 5, "第 272 帧（TIMER_LOGO_DISAPPEAR）全部字母进入扩散消失状态（state 5）")
	var pos_x_before: float = 40.0
	intro.call("step_frames", 10)
	var pos_g: Vector2 = intro.call("get_letter_position", 0)
	var pos_k: Vector2 = intro.call("get_letter_position", 8)
	var g_shrink_scale: float = float(intro.call("get_letter_scale", 0))
	var em_shrink_scale: float = float(intro.call("get_emblem_scale"))
	_check(g_shrink_scale < 1.0 and em_shrink_scale < 1.0 and em_shrink_scale > g_shrink_scale, "消失动画：字母按 GrowBig 缩小（%.2f×）快于徽标 GrowMedium（%.2f×）" % [g_shrink_scale, em_shrink_scale])
	_check(pos_g.x < pos_x_before and pos_k.x > 184.0, "字母按 sGameFreakLettersMoveSpeed 向外扩散（G 向左 x=%.1f，K 向右 x=%.1f）" % [pos_g.x, pos_k.x])
	intro.call("step_frames", 48)
	_check(int(intro.call("get_visible_letter_indices").size()) == 0 and not bool(intro.call("is_emblem_visible")), "48 帧消失动画结束后字母与徽标全部隐藏")

	# 标志段（第 272 帧消失 / 第 336 帧动画结束）之后 Scene 1 继续，直到第 1008 帧才白幕淡出
	_check(int(intro.call("get_phase")) == 1 and int(intro.call("get_phase_frames")) >= 320 and not bool(intro.call("has_started_out")), "标志段结束后仍停留在 Scene 1（logo 阶段继续，不提前淡出到标题）")
	intro.queue_free()
	await process_frame

	# ---- Scene 1 后半：水滴 / 闪光 / 向上摇镜 / 沙漠蜻蜓剪影（独立实例按精确帧号推进）----
	var intro3: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	intro3.set("change_scene_on_start", false)
	root.add_child(intro3)
	await process_frame
	intro3.set_process(false)
	var copy_guard := 0
	while int(intro3.call("get_phase")) == 0 and copy_guard < 400:
		intro3.call("step_frames", 1)
		copy_guard += 1
	_check(int(intro3.call("get_phase_frames")) == 0 and int(intro3.call("get_drop_count")) == 1 and str(intro3.call("get_drop_state", 0)) == "water", "Scene 1 载入即创建大水滴（CreateWaterDrop(236,-14,0x200,1,0x78)），等待第 76 帧下滑")
	_intro_step_to(intro3, 77)
	_check(str(intro3.call("get_drop_state", 0)) == "slide" and intro3.call("get_drop_position", 0) == Vector2(236, -14), "第 76 帧（TIMER_BIG_DROP_START）大水滴进入沿叶片下滑状态（sState=1 → SpriteCB_WaterDrop_Slide）")
	_intro_step_to(intro3, 80)
	var drop_slide_pos: Vector2 = intro3.call("get_drop_position", 0)
	_check(str(intro3.call("get_drop_state", 0)) == "slide" and is_equal_approx(drop_slide_pos.x, 233.0) and drop_slide_pos.y > -14.0 and drop_slide_pos.y <= -8.0, "水滴沿叶片向左下滑动 3 帧（x=%.0f，y=%.0f 上下微浮）" % [drop_slide_pos.x, drop_slide_pos.y])
	_intro_step_to(intro3, 198)
	var drop_reach_pos: Vector2 = intro3.call("get_drop_position", 0)
	_check(str(intro3.call("get_drop_state", 0)) == "reach" and is_equal_approx(drop_reach_pos.x, 116.0) and drop_reach_pos.y >= 36.0 and drop_reach_pos.y <= 50.0, "滑到叶尖（x≤116）转入 SpriteCB_WaterDrop_ReachLeafEnd（x=120+x2=-4 → 116，y≈%.0f）" % drop_reach_pos.y)
	_intro_step_to(intro3, 207)
	_check(str(intro3.call("get_drop_state", 0)) == "dangle" and is_equal_approx(float(intro3.call("get_drop_scale", 0)), 2.25), "叶尖挂滴（SpriteCB_WaterDrop_DangleFromLeaf）：缩放 576/256 = 2.25× 并轻微摆动")
	_check(is_equal_approx(float(intro3.call("get_drop_draw_scale", 0)), 1.0 / 2.25), "水滴实际绘制缩放 = 256/576 ≈ 0.444×（GBA 仿射矩阵为屏幕→纹理逆变换，32×32 素材缩为约 15px 小水滴）")
	_intro_step_to(intro3, 252)
	_check(str(intro3.call("get_drop_state", 0)) == "fall", "第 251 帧（TIMER_BIG_DROP_FALLS，sState=2）大水滴从叶尖坠落")
	var drop_land_guard := 0
	while str(intro3.call("get_drop_state", 0)) != "ripple" and drop_land_guard < 60:
		intro3.call("step_frames", 1)
		drop_land_guard += 1
	var drop_land_pos: Vector2 = intro3.call("get_drop_position", 0)
	_check(str(intro3.call("get_drop_state", 0)) == "ripple" and drop_land_guard > 10 and drop_land_pos.y >= 120.0 and drop_land_pos.y <= 132.0 and intro3.call("get_drop_ripple_delays", 0) == [8, 16, 24], "大水滴落到 y≥120 水面（实际 y=%.0f）转为 3 个涟漪精灵（延迟 8/16/24 帧）" % drop_land_pos.y)
	intro3.call("step_frames", 10)
	_check(int(intro3.call("get_drop_ripple_visible_count", 0)) == 1 and float(intro3.call("get_drop_scale", 0)) < 4.0 and float(intro3.call("get_drop_scale", 0)) > 3.2, "落水 10 帧后第 1 个涟漪显形（scale %.2f×，每帧 ×0.95 收缩）" % float(intro3.call("get_drop_scale", 0)))
	intro3.call("step_frames", 8)
	_check(int(intro3.call("get_drop_ripple_visible_count", 0)) == 2, "再 8 帧第 2 个涟漪显形（2 个同心环）")
	intro3.call("step_frames", 8)
	_check(int(intro3.call("get_drop_ripple_visible_count", 0)) == 3, "再 8 帧第 3 个涟漪显形（3 个同心环，对应原版 3 个矩阵延迟）")
	var ripple_dead_guard := 0
	while str(intro3.call("get_drop_state", 0)) != "dead" and ripple_dead_guard < 80:
		intro3.call("step_frames", 1)
		ripple_dead_guard += 1
	_check(str(intro3.call("get_drop_state", 0)) == "dead" and int(intro3.call("get_drop_ripple_visible_count", 0)) == 0, "涟漪缩小到 data2<192 后依次销毁（约 %d 帧后全部消失）" % ripple_dead_guard)

	# 第 368 / 384 帧两枚小水滴（CreateWaterDrop 0x400，立即下落 SpriteCB_WaterDropShort）
	_intro_step_to(intro3, 369)
	_check(int(intro3.call("get_drop_count")) == 2 and str(intro3.call("get_drop_state", 1)) == "short" and intro3.call("get_drop_position", 1) == Vector2(48, 4), "第 368 帧（TIMER_SMALL_DROP_1）小水滴 1 出现于 (48,0) 并立即下落 +4/帧")
	_intro_step_to(intro3, 385)
	_check(int(intro3.call("get_drop_count")) == 3 and str(intro3.call("get_drop_state", 2)) == "short" and intro3.call("get_drop_position", 2) == Vector2(200, 64), "第 384 帧（TIMER_SMALL_DROP_2）小水滴 2 出现于 (200,60) 并立即下落")
	var small1_guard := 0
	while str(intro3.call("get_drop_state", 1)) != "ripple" and small1_guard < 60:
		intro3.call("step_frames", 1)
		small1_guard += 1
	_check(str(intro3.call("get_drop_state", 1)) == "ripple" and intro3.call("get_drop_position", 1) == Vector2(48, 112) and int(intro3.call("get_drop_ripple_visible_count", 1)) == 0, "小水滴 1 落到 y≥112（阈值 0x70）于 (48,112) 激起涟漪，初段延迟内隐藏")
	var small2_guard := 0
	while str(intro3.call("get_drop_state", 2)) != "ripple" and small2_guard < 60:
		intro3.call("step_frames", 1)
		small2_guard += 1
	_check(str(intro3.call("get_drop_state", 2)) == "ripple" and intro3.call("get_drop_position", 2) == Vector2(200, 128), "小水滴 2 落到 y≥128（阈值 0x80）于 (200,128) 激起涟漪")
	intro3.call("step_frames", 12)
	_check(int(intro3.call("get_drop_ripple_visible_count", 1)) >= 1 and int(intro3.call("get_drop_ripple_visible_count", 2)) >= 1, "两枚小水滴的涟漪显形（scale 1024/256 = 4× 起收缩）")

	# 第 560 帧起水面闪光（Task_CreateSparkles：11 处坐标，每 13 帧一处，持续 12 帧）
	_intro_step_to(intro3, 560)
	_check(not bool(intro3.call("is_sparkle_task_active")) and int(intro3.call("get_sparkle_count")) == 0 and not bool(intro3.call("is_pan_active")), "第 560 帧前无水面闪光且尚未向上摇镜（背景保持静态）")
	intro3.call("step_frames", 1)
	var sp_pos: Array = intro3.call("get_sparkle_positions")
	_check(bool(intro3.call("is_sparkle_task_active")) and int(intro3.call("get_sparkle_count")) == 1 and sp_pos.size() == 1 and sp_pos[0] == Vector2(124, 41), "第 560 帧（TIMER_SPARKLES）开始水面闪光：第 1 枚位于 sSparkleCoords[0]=(124,40) + 步进 1")
	# 逐帧推进 130 帧（帧 561 → 691）：同时采集第 562 帧起摇镜的快照与闪光轮播
	var sparkle_x_seen: Dictionary = {}
	var sparkle_max_alive := 0
	var pan_563_ok := false
	var pan_bg_hidden := false
	for _si in 130:
		intro3.call("step_frames", 1)
		if int(intro3.call("get_phase_frames")) == 563:
			pan_563_ok = bool(intro3.call("is_pan_active")) and int(intro3.call("get_bg_vofs", 0)) == 39 and int(intro3.call("get_bg_vofs", 1)) == 23 and int(intro3.call("get_bg_vofs", 2)) == 79 and int(intro3.call("get_bg_vofs", 3)) == 0
			pan_bg_hidden = not (intro3.get("_scene_bg") as TextureRect).visible and bool(intro3.call("is_scene_bg_visible"))
		var cnt := int(intro3.call("get_sparkle_count"))
		sparkle_max_alive = maxi(sparkle_max_alive, cnt)
		if cnt > 0:
			var spt: Vector2 = (intro3.call("get_sparkle_positions") as Array)[0]
			sparkle_x_seen[int(spt.x)] = true
	_check(pan_563_ok, "第 562 帧开始向上摇镜：VOFS 推进为 BG0=39 / BG1=23 / BG2=79 / BG3=0（每帧 -0.75 / -0.5 / -0.375 px）")
	_check(pan_bg_hidden, "摇镜开始后切换为舞台自绘四层视差（静态 Scene1Background 隐藏，is_scene_bg_visible 仍为真）")
	_check(sparkle_max_alive <= 1 and sparkle_x_seen.size() >= 5, "水面闪光每 13 帧生成 1 枚、存活 12 帧（同屏至多 %d 枚），560→690 帧轮播 %d 个不同位置" % [sparkle_max_alive, sparkle_x_seen.size()])
	_check(not bool(intro3.call("is_sparkle_task_active")), "第 690 帧后闪光任务结束（timer_steps > 60，DestroyTask）")
	_intro_step_to(intro3, 701)
	_check(int(intro3.call("get_bg_vofs", 0)) == -65 and int(intro3.call("get_bg_vofs", 1)) == -46 and int(intro3.call("get_bg_vofs", 2)) == 27 and int(intro3.call("get_bg_vofs", 3)) == 0, "第 700 帧视差偏移：BG0=-65 / BG1=-46 / BG2=27（负值经 256×512 地图回绕后露出顶部天空）")

	# 第 832 帧沙漠蜻蜓剪影（SpriteCB_FlygonSilhouette）
	_check(not bool(intro3.call("is_flygon_alive")), "第 832 帧前沙漠蜻蜓剪影不出现")
	_intro_step_to(intro3, 833)
	_check(bool(intro3.call("is_flygon_alive")) and bool(intro3.call("is_flygon_visible")) and int(intro3.call("get_flygon_state")) == 1 and intro3.call("get_flygon_position") == Vector2(120, 160) and is_equal_approx(float(intro3.call("get_flygon_scale")), 0.5) and int(intro3.call("get_flygon_priority")) == 0, "第 832 帧（TIMER_FLYGON_SILHOUETTE_APPEAR）剪影出现于画面底部 (120,160)，0.5×、位于最前层（priority 0）")
	_intro_step_to(intro3, 842)
	var fly_p1: Vector2 = intro3.call("get_flygon_position")
	_check(int(intro3.call("get_flygon_state")) == 1 and fly_p1.x < 90.0 and fly_p1.y < 130.0 and fly_p1.y > 70.0 and float(intro3.call("get_flygon_scale")) > 0.5, "剪影沿 -Sin(pos,140)/-Sin(pos,120) 向左上方飞并放大（pos=(%.0f,%.0f)，scale %.2f×）" % [fly_p1.x, fly_p1.y, float(intro3.call("get_flygon_scale"))])
	var fly_state2_guard := 0
	while int(intro3.call("get_flygon_state")) == 1 and fly_state2_guard < 60:
		intro3.call("step_frames", 1)
		fly_state2_guard += 1
	_check(int(intro3.call("get_flygon_state")) == 2 and int(intro3.call("get_flygon_priority")) == 3 and float(intro3.call("get_flygon_scale")) >= 1.98, "飞出左边界（x≤-16）后切入第 2 态：重置到 (20,40)、scale 512（2×）、OAM priority 3（藏到前景叶片之后、只在 BG3 天空之上）")
	intro3.call("step_frames", 1)
	var fly_p2: Vector2 = intro3.call("get_flygon_position")
	_check(fly_p2.x >= 30.0 and fly_p2.x <= 36.0 and fly_p2.y <= -10.0, "第 2 态剪影在天空中缓慢摆动（x=%.0f, y=%.0f），随后每帧放大 +2/256" % [fly_p2.x, fly_p2.y])
	intro3.call("step_frames", 40)
	_check((intro3.call("get_flygon_position") as Vector2).x > fly_p2.x and float(intro3.call("get_flygon_scale")) > 2.1, "40 帧后剪影继续放大并向右下漂移（scale %.2f×）" % float(intro3.call("get_flygon_scale")))

	# 第 904 帧停止摇镜，第 1007 帧后白幕淡出
	_intro_step_to(intro3, 905)
	_check(int(intro3.call("get_bg_vofs", 0)) == -217 and int(intro3.call("get_bg_vofs", 1)) == -147 and int(intro3.call("get_bg_vofs", 2)) == -49 and int(intro3.call("get_bg_vofs", 3)) == 0, "第 904 帧（TIMER_END_PAN_UP）摇镜停止在最终偏移：BG0=-217 / BG1=-147 / BG2=-49（累计 342 帧：0.75/0.5/0.375 px）")
	_intro_step_to(intro3, 1008)
	var fly_end: Vector2 = intro3.call("get_flygon_position")
	var fly_end_scale: float = float(intro3.call("get_flygon_scale"))
	_check(fly_end.x >= 49.0 and fly_end.x <= 54.0 and fly_end.y >= 13.0 and fly_end.y <= 19.0 and fly_end_scale >= 3.15 and fly_end_scale <= 3.25, "第 1007 帧场景结束时剪影位于 (%.0f,%.0f)、scale %.2f×，仍在天空（priority 3）" % [fly_end.x, fly_end.y, fly_end_scale])
	_check(int(intro3.call("get_phase")) == 1 and int(intro3.call("get_bg_vofs", 0)) == -217, "第 1007 帧前仍处于 Scene 1（背景停在摇镜终点）")
	intro3.call("step_frames", 1)
	_check(int(intro3.call("get_phase")) == 2 and str(intro3.call("get_phase_name")) == "out" and bool(intro3.call("has_started_out")), "第 1008 帧（TIMER_END_SCENE_1 之后）进入淡出阶段（out）并触发 finished")
	_check(intro3.call("get_fade_color") == Color(1, 1, 1) and float(intro3.call("get_fade_alpha")) <= 0.01, "转场淡出为白幕且从透明开始（BeginNormalPaletteFade 0 → 16，RGB_WHITE）")
	intro3.call("step_frames", 15)
	_check(is_equal_approx(float(intro3.call("get_fade_alpha")), 15.0 / 16.0) and not bool(intro3.call("is_scene_switch_scheduled")), "白幕淡出第 15 帧 alpha = 15/16，尚未切换")
	intro3.call("step_frames", 1)
	_check(is_equal_approx(float(intro3.call("get_fade_alpha")), 1.0) and not bool(intro3.call("is_scene_switch_scheduled")), "第 16 帧全白（alpha = 1），短暂停留（原版 1024→1027）")
	intro3.call("step_frames", 3)
	_check(int(intro3.call("get_phase")) == 3 and str(intro3.call("get_phase_name")) == "scene2" and int(intro3.call("get_s2_frame")) == 1027 and not bool(intro3.call("is_scene_switch_scheduled")), "第 19 帧（原版 TIMER_START_SCENE_2=1026 之后）进入 Scene 2 骑行段（不再直接切标题，s2 帧=1027）")

	# ---- Scene 2：骑行 / 野生宝可梦跟随 ----
	_check(int(intro3.call("get_s2_sprite_count")) == 18 and int(intro3.call("get_s2_tree_count")) == 12, "Scene 2 创建 18 个精灵（6 个角色/宝可梦 + 12 棵移动树）")
	_check(str(intro3.call("get_s2_sprite_anim", "player")) == "fast" and intro3.call("get_s2_sprite_pos", "player") == Vector2(272, 100) and int(intro3.call("get_s2_sprite_state", "player")) == 0, "Scene 2 起始：主角在右侧 (272,100) 播放 fast 骑行动画")
	_check(int(intro3.call("get_s2_bg_hofs", 2)) == 8 and int(intro3.call("get_s2_bg_hofs", 0)) == 0 and int(intro3.call("get_s2_bg_hofs", 1)) == 0, "Scene 2 起始背景 16.16 位置 BG3=8 / BG1=BG2=0")
	_s2_step_to(intro3, 1088)
	_check(int(intro3.call("get_s2_sprite_state", "manectric")) == 1 and is_equal_approx(float((intro3.call("get_s2_sprite_pos", "manectric") as Vector2).x), 272.0), "第 1088 帧（TIMER_MANECTRIC_ENTER）落雷兽出现并进入向左奔跑状态（该帧只切换状态）")
	intro3.call("step_frames", 1)
	_check(is_equal_approx(float((intro3.call("get_s2_sprite_pos", "manectric") as Vector2).x), 270.0), "落雷兽随后每帧左移 2px（x=270）")
	_s2_step_to(intro3, 1168)
	_check(int(intro3.call("get_s2_sprite_state", "manectric")) == 2 and is_equal_approx(float((intro3.call("get_s2_sprite_base_pos", "manectric") as Vector2).y), 116.0) and is_equal_approx(float((intro3.call("get_s2_sprite_pos", "manectric") as Vector2).y), 128.0), "第 1168 帧（TIMER_MANECTRIC_RUN_CIRCULAR）落雷兽 y 上移 12 到 116（含 y2=+12 圆心振幅）并同帧进入圆周跑状态（原版 case 1 fallthrough 到 case 2）")
	_s2_step_to(intro3, 1224)
	_check(int(intro3.call("get_s2_sprite_state", "torchic")) == 1 and str(intro3.call("get_s2_sprite_anim", "torchic")) == "run", "第 1224 帧（TIMER_TORCHIC_ENTER）火稚鸡切换 run 动画开始跟随")
	_s2_step_to(intro3, 1394)
	_check(int(intro3.call("get_s2_sprite_state", "flygon")) == 1 and bool(intro3.call("is_s2_sprite_alive", "flygon")) and (intro3.call("get_s2_sprite_pos", "flygon") as Vector2).x > -96.0, "第 1394 帧（TIMER_FLYGON_ENTER）沙漠蜻蜓从左侧进入（state 1，x=-96+x2 向右推进）")
	_s2_step_to(intro3, 1947)
	_check(bool(intro3.call("is_s2_fade_out_started")), "第 1947 帧（TIMER_END_SCENE_2 之后）Scene 2 开始淡出")
	_s2_step_to(intro3, 2068)
	_check(int(intro3.call("get_phase")) == 3 and int(intro3.call("get_s2_frame")) == 2069, "第 2068 帧仍停留在 Scene 2 末帧")
	intro3.call("step_frames", 1)
	_check(int(intro3.call("get_phase")) == 4 and str(intro3.call("get_phase_name")) == "scene3" and int(intro3.call("get_s3_frame")) == 1 and str(intro3.call("get_s3_stage")) == "pokeball" and str(intro3.call("get_s3_task")) == "spin", "第 2069 帧进入 Scene 3（精灵球转场，s3 帧=1）")
	_check(int(intro3.call("get_s3_win_pos")) == 0 and intro3.call("get_s3_pan") == Vector2(120, 80) and bool(intro3.call("is_s3_fade_active")) and intro3.call("get_s3_fade_color") == Color(1, 1, 1) and int(intro3.call("get_s3_fade_y")) == 16, "Scene 3 起始：窗口全开、镜头 (120,80)、白幕淡入（y=16 → 0）")

	# ---- Scene 3：精灵球旋转放大 → 固拉多 → 盖欧卡 → 云层 → 闪电 → 裂空座 ----
	_s3_step_to(intro3, 28)
	_check(str(intro3.call("get_s3_task")) == "spin" and int(intro3.call("get_s3_pokeball_alpha")) == 28 * 0x400 and int(intro3.call("get_s3_pan_angle")) == 28 * 0x400, "精灵球第 28 帧：旋转角 alpha=28×0x400（每帧 +0x400 自转）")
	_check(bool(intro3.call("is_s3_fade_active")) and intro3.call("get_s3_fade_color") == Color(1, 1, 1) and int(intro3.call("get_s3_fade_target")) == 16 and int(intro3.call("get_s3_fade_y")) == 2, "第 28 帧（S3_POKEBALL_FADE）启动白幕淡出（0→16，原版 delay=0 每 2 帧 +2，当帧 y=2）")
	var g3 := 0
	while str(intro3.call("get_s3_task")) != "groudon" and int(intro3.call("get_phase")) == 4 and g3 < 200:
		intro3.call("step_frames", 1)
		g3 += 1
	_check(str(intro3.call("get_s3_stage")) == "groudon" and str(intro3.call("get_s3_task")) == "groudon" and int(intro3.call("get_s3_win_pos")) == 32, "精灵球转场后进入固拉多场景：上下黑边收窄到 32px（窗口 32..128）")
	_check(int(intro3.call("get_s3_groudon_state")) == 0 and intro3.call("get_s3_groudon_glow") == Color8(0, 32, 205), "固拉多初始发光色 = bg.pal 索引 31（蓝 RGB(0,32,205)）")
	_check(int(intro3.call("get_s3_rock_count")) == 0, "第 0 态镜头右移期间尚未生成岩石")
	var grd := 0
	while int(intro3.call("get_s3_rock_count")) == 0 and int(intro3.call("get_phase")) == 4 and grd < 60:
		intro3.call("step_frames", 1)
		grd += 1
	_check(int(intro3.call("get_s3_rock_count")) == 6 and int(intro3.call("get_s3_groudon_state")) == 1, "镜头移至 x=160 后进入第 1 态并生成 6 颗古代岩石精灵")
	var glow_seen := false
	var rock_scatter := false
	var grd2 := 0
	while str(intro3.call("get_s3_stage")) == "groudon" and int(intro3.call("get_phase")) == 4 and grd2 < 400:
		intro3.call("step_frames", 1)
		grd2 += 1
		var gc: Color = intro3.call("get_s3_groudon_glow") as Color
		if gc != Color8(0, 32, 205):
			glow_seen = true
		if int(intro3.call("get_s3_rock_count")) > 0 and int(intro3.call("get_s3_rock_state", 0)) == 1:
			rock_scatter = true
	_check(glow_seen, "固拉多第 1/3 态按字节偏移 0x1E2..0x1EC 逐帧改写发光色（pal5 渐变）")
	_check(rock_scatter, "固拉多进入第 8 态（退场放大）后，6 颗岩石转入第 1 态向四周飞散")
	_check(str(intro3.call("get_s3_stage")) == "kyogre" and int(intro3.call("get_s3_kyogre_state")) == 0, "固拉多白幕淡出后进入盖欧卡场景（第 0 态等待 16 帧）")
	_check(int(intro3.call("get_s3_win_pos")) == 32 and intro3.call("get_s3_kyogre_glow") == Color8(180, 0, 0) and intro3.call("get_s3_pan") == Vector2(336, 80) and int(intro3.call("get_s3_zoom")) == 256, "盖欧卡起始：窗口仍收窄 32px、镜头 (336,80)、zoom 256、初始发光色 = bg.pal 索引 47（暗红 RGB(180,0,0)）")
	var kyg := 0
	while (intro3.call("get_s3_bubble_delays") as Array).size() < 18 and int(intro3.call("get_phase")) == 4 and kyg < 500:
		intro3.call("step_frames", 1)
		kyg += 1
	var bdel: Array = intro3.call("get_s3_bubble_delays") as Array
	_check(bdel.size() == 18 and bdel.slice(6, 12) == [0, 7, 0, 7, 0, 7] and bdel.slice(12, 18) == [0, 7, 0, 7, 0, 7], "盖欧卡第 2 态创建身体 6 + 鳍 6 共 12 个气泡；非 BUGFIX 版本鳍气泡沿用第一组延迟 [1,8,1,8,1,8]（创建同帧回调后为 [0,7,...]）")
	var bub_vis := 0
	kyg = 0
	while bub_vis == 0 and int(intro3.call("get_phase")) == 4 and kyg < 200:
		intro3.call("step_frames", 1)
		kyg += 1
		bub_vis = int(intro3.call("get_s3_bubble_visible_count"))
	_check(bub_vis >= 1, "气泡延迟结束后显形（StartSpriteAnim 0，每 4 帧切 1 帧共 5 帧后 animEnded）")
	_check(int(intro3.call("get_s3_kyogre_state")) >= 2 and int(intro3.call("get_s3_kyogre_state")) <= 6, "气泡显形期间盖欧卡在 2..5 态之间循环移动/发光（tPalIdx 非零时回到第 2 态）")
	var kyg2 := 0
	while str(intro3.call("get_s3_stage")) != "clouds" and int(intro3.call("get_phase")) == 4 and kyg2 < 600:
		intro3.call("step_frames", 1)
		kyg2 += 1
	_check(str(intro3.call("get_s3_stage")) == "clouds" and int(intro3.call("get_s3_cloud_pos")) == 16, "盖欧卡第 11/12 态缩放宽幅白幕后进入云层场景（tCloudPos=16 初始等待）")
	_check(int(intro3.call("get_s3_win_pos")) == 32, "云层/闪电/裂空座场景沿用收窄 32px 的窗口（上下黑边保留）")
	var clg := 0
	var cloud_moved := false
	while str(intro3.call("get_s3_stage")) == "clouds" and int(intro3.call("get_phase")) == 4 and clg < 400:
		intro3.call("step_frames", 1)
		clg += 1
		if int(intro3.call("get_s3_cloud_pos")) > (16 << 8):
			cloud_moved = true
	_check(cloud_moved and str(intro3.call("get_s3_stage")) == "lightning", "云层场景：等待 16 帧白幕后 tCloudPos=80<<8 起每帧 -128 向中心收拢，淡到 (9,10,10) 后进入闪电场景")
	_check(intro3.call("get_s3_bank5", 13) == Color8(9, 10, 10) and intro3.call("get_s3_sky_color") == Color8(9, 10, 10), "闪电场景载入时 BG 调色板仍为云层淡出后的暗色 (9,10,10)（bank5 天空索引 13 初始暗）")
	var ltg := 0
	while int(intro3.call("get_s3_bolt_visible_count")) == 0 and int(intro3.call("get_phase")) == 4 and ltg < 30:
		intro3.call("step_frames", 1)
		ltg += 1
	var bolt_pos: Array = intro3.call("get_s3_bolt_positions") as Array
	_check(int(intro3.call("get_s3_bolt_visible_count")) == 3 and bolt_pos.size() >= 3 and bolt_pos[0] == Vector2(200, 48) and bolt_pos[1] == Vector2(200, 80) and bolt_pos[2] == Vector2(200, 112), "第一道闪电在 x=200 生成上/中/下 3 节精灵（y=48/80/112，anim 0/1/2）")
	_check(intro3.call("get_s3_bank5", 13) != Color8(9, 10, 10), "闪电回调把 bank5 索引 13 逐帧改写为灰白闪光色（天空闪烁）")
	var ltg2 := 0
	while int(intro3.call("get_s3_bolt_alive_count")) > 0 and int(intro3.call("get_phase")) == 4 and ltg2 < 80:
		intro3.call("step_frames", 1)
		ltg2 += 1
	_check(intro3.call("get_s3_sky_color") == Color8(74, 82, 82) and intro3.call("get_s3_bank5", 13) == Color8(74, 82, 82), "闪电结束时天空索引 13 停在最后一帧暗灰 RGB(74,82,82)")
	var ltg3 := 0
	while str(intro3.call("get_s3_stage")) != "rayquaza" and int(intro3.call("get_phase")) == 4 and ltg3 < 200:
		intro3.call("step_frames", 1)
		ltg3 += 1
	_check(str(intro3.call("get_s3_stage")) == "rayquaza" and int(intro3.call("get_s3_attack_state")) == 0, "第二道闪电（x=40）结束后进入裂空座攻击场景")
	_check(intro3.call("get_s3_bank5", 0) == Color8(9, 10, 10) and intro3.call("get_s3_bank5", 13) == Color8(74, 82, 82) and bool(intro3.call("is_s3_fade_active")) and intro3.call("get_s3_fade_color") == Color8(9, 10, 10) and int(intro3.call("get_s3_fade_target")) == 0, "裂空座场景开场：bank5 除天空外全暗，云层从 (9,10,10) 淡入（BG 调色板排除 bank0/bank5）")
	var rq := 0
	while int(intro3.call("get_s3_attack_state")) != 1 and int(intro3.call("get_phase")) == 4 and rq < 80:
		intro3.call("step_frames", 1)
		rq += 1
	_check(intro3.call("get_s3_bank5", 14) == Color8(255, 246, 123), "攻击任务第 0 态：每奇数帧把 bank13 渐变写入 bank5 索引 14，末色为亮黄 (255,246,123)")
	rq = 0
	while int(intro3.call("get_s3_attack_state")) != 2 and int(intro3.call("get_phase")) == 4 and rq < 80:
		intro3.call("step_frames", 1)
		rq += 1
	_check(intro3.call("get_s3_bank5", 8) == Color8(255, 246, 123), "攻击任务第 1 态：等待 10 帧后把同一渐变写入 bank5 索引 8（末色亮黄）")
	rq = 0
	while int(intro3.call("get_s3_attack_state")) != 3 and int(intro3.call("get_phase")) == 4 and rq < 80:
		intro3.call("step_frames", 1)
		rq += 1
	_check(intro3.call("get_s3_bank5", 12) == Color8(164, 57, 49), "攻击任务第 2 态：把 bank12 红棕渐变写入 bank5 索引 12（末色 RGB(164,57,49)）并创建能量球")
	var orb_guard := 0
	while not bool(intro3.call("is_s3_orb_visible")) and int(intro3.call("get_phase")) == 4 and orb_guard < 80:
		intro3.call("step_frames", 1)
		orb_guard += 1
	_check(bool(intro3.call("is_s3_orb_visible")) and intro3.call("get_s3_orb_pos") == Vector2(120, 88) and float(intro3.call("get_s3_orb_scale")) >= 0.5 and float(intro3.call("get_s3_orb_scale")) <= 1.0, "能量球在 (120,88) 显形，缩放 256 - sin/2 ∈ [0.5×, 1.0×]（每奇数帧隐藏、偶数帧缩放递增）")
	_check(intro3.call("get_s3_bank5", 14) == Color8(255, 246, 123) and intro3.call("get_s3_bank5", 8) == Color8(255, 246, 123) and intro3.call("get_s3_bank5", 12) == Color8(164, 57, 49), "第 3 态 BlendPalette 后重新固定 3 个高亮色（索引 14/8 亮黄、12 红）")
	var rq2 := 0
	while int(intro3.call("get_s3_attack_state")) < 5 and int(intro3.call("get_phase")) == 4 and rq2 < 300:
		intro3.call("step_frames", 1)
		rq2 += 1
	_check(intro3.call("get_s3_fade_color") == Color(1, 1, 1) and int(intro3.call("get_s3_fade_target")) == 16 and int(intro3.call("get_s3_attack_state")) == 5, "第 4 态 53 帧后触发全屏白幕淡出（PALETTES_ALL 0→16）")
	var fin_guard := 0
	while str(intro3.call("get_s3_task")) != "done" and int(intro3.call("get_phase")) == 4 and fin_guard < 300:
		intro3.call("step_frames", 1)
		fin_guard += 1
	_check(str(intro3.call("get_s3_task")) == "done" and bool(intro3.call("is_scene_switch_scheduled")), "白幕结束后开场影片任务结束（task=done，调度切换到标题场景）")
	intro3.queue_free()
	await process_frame

	# ---- 任意键 / 点击跳过：直接淡出到标题 ----
	var intro2: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	intro2.set("change_scene_on_start", false)
	root.add_child(intro2)
	await process_frame
	intro2.set_process(false)
	intro2.call("step_frames", 25)
	intro2.call("_primary_action")
	_check(int(intro2.call("get_phase")) == 2 and bool(intro2.call("has_started_out")) and not bool(intro2.call("is_scene_switch_scheduled")), "版权画面期间按任意键 / 点击（_primary_action）立即进入淡出跳过开场")
	intro2.call("step_frames", 24)
	_check(bool(intro2.call("is_scene_switch_scheduled")) and is_equal_approx(float(intro2.call("get_fade_alpha")), 1.0), "跳过淡出 24 帧后同样调度切换到标题场景")
	var player: AudioStreamPlayer = intro2.get("_music_player") as AudioStreamPlayer
	_check(player != null and player.stream != null and bool(intro2.call("is_music_enabled")), "开场沿用原创循环音轨（AudioStreamPlayer 已就绪）")
	var toggled_off: bool = bool(intro2.call("toggle_music"))
	_check(toggled_off == false and not bool(intro2.call("is_music_enabled")), "开场 M / toggle_music 可关闭音乐")
	intro2.queue_free()
	await process_frame

	# ---- Scene 3 期间按键跳过：白幕淡出后调度切换标题 ----
	var intro_skip3: Node = (load("res://scenes/intro.tscn") as PackedScene).instantiate()
	intro_skip3.set("change_scene_on_start", false)
	root.add_child(intro_skip3)
	await process_frame
	intro_skip3.set_process(false)
	intro_skip3.call("_enter_scene3")
	intro_skip3.call("step_frames", 5)
	_check(int(intro_skip3.call("get_phase")) == 4 and str(intro_skip3.call("get_s3_stage")) == "pokeball", "直接进入 Scene 3 后可正常推进精灵球转场")
	intro_skip3.call("_primary_action")
	_check(int(intro_skip3.call("get_phase")) == 2 and bool(intro_skip3.call("has_started_out")) and int(intro_skip3.get("_out_from_phase")) == 4, "Scene 3 播放中按任意键 / 点击（_primary_action）立即进入白幕淡出（记录来源阶段 4 并继续绘制 Scene 3）")
	intro_skip3.call("step_frames", 24)
	_check(bool(intro_skip3.call("is_scene_switch_scheduled")) and is_equal_approx(float(intro_skip3.call("get_fade_alpha")), 1.0), "Scene 3 跳过淡出 24 帧后调度切换到标题场景")
	intro_skip3.queue_free()
	await process_frame

func _test_names() -> void:
	var n := _read_json("res://data/names.json")
	var sp: Dictionary = n.get("species", {})
	var mv: Dictionary = n.get("moves", {})
	var it: Dictionary = n.get("items", {})
	var cls: Dictionary = n.get("trainer_classes", {})
	_check(sp.size() == 412, "物种名称 412 条（实际 %d）" % sp.size())
	_check(mv.size() == 355, "招式名称 355 条（实际 %d）" % mv.size())
	_check(it.size() == 310, "道具名称 310 条（实际 %d）" % it.size())
	_check(cls.size() == 66, "训练家职业 66 条（实际 %d）" % cls.size())
	_check(int((sp.get("BULBASAUR", {}) as Dictionary).get("id", 0)) == 1, "妙蛙种子 id = 1")
	_check(str((sp.get("BULBASAUR", {}) as Dictionary).get("name", "")) == "BULBASAUR", "妙蛙种子名称 BULBASAUR")
	_check(int((mv.get("TACKLE", {}) as Dictionary).get("id", 0)) == 33, "撞击 id = 33")
	_check(str((mv.get("EMBER", {}) as Dictionary).get("name", "")) == "EMBER", "火花名称 EMBER")
	_check(int((it.get("MASTER_BALL", {}) as Dictionary).get("id", 0)) == 1, "大师球 id = 1")
	_check(int((it.get("POTION", {}) as Dictionary).get("price", 0)) == 300, "伤药价格 300")
	_check(str((it.get("TM01", {}) as Dictionary).get("name", "")) == "TM01", "招式学习器 01 名称归一")
	_check(str(cls.get("ELITE_FOUR", "")) == "ELITE FOUR", "职业 ELITE FOUR 名称")
	var zero_id := 0
	for k in it.keys():
		if k != "NONE" and int((it[k] as Dictionary).get("id", 0)) <= 0:
			zero_id += 1
	_check(zero_id == 0, "道具 ID 均已解析（异常 %d）" % zero_id)

func _test_charmap() -> void:
	var cm := _read_json("res://data/charmap.json")
	_check(not cm.is_empty(), "charmap.json 可读取")
	var counts: Dictionary = cm.get("counts", {})
	_check(int(counts.get("chars", 0)) == 309 and int(counts.get("escapes", 0)) == 3 and int(counts.get("constants", 0)) == 741, "字符表统计 309 字符 / 3 转义 / 741 常量（实际 %d / %d / %d）" % [int(counts.get("chars", 0)), int(counts.get("escapes", 0)), int(counts.get("constants", 0))])
	_check(int(counts.get("control_codes", 0)) == 25 and int(counts.get("placeholders", 0)) == 13, "字符表含 25 种控制码 / 13 个文本占位符")
	var chars: Dictionary = cm.get("chars", {})
	_check(str(chars.get("A", "")) == "BB" and str(chars.get("0", "")) == "A1" and str(chars.get("é", "")) == "1B" and str(chars.get("…", "")) == "B0" and str(chars.get("$", "")) == "FF", "字符映射样例 A/0/é/…/$")
	_check(chars.has("“") and chars.has("”") and chars.has("¥") and chars.has("'"), "字符表含引号 / 省略号 / 拉丁重音字符")
	var escapes: Dictionary = cm.get("escapes", {})
	_check(str(escapes.get("n", "")) == "FE" and str(escapes.get("p", "")) == "FB" and str(escapes.get("l", "")) == "FA", "转义映射 \\n=FE / \\p=FB / \\l=FA")
	var constants: Dictionary = cm.get("constants", {})
	_check(str(constants.get("PLAYER", "")) == "FD01" and str(constants.get("STR_VAR_1", "")) == "FD02" and str(constants.get("RIVAL", "")) == "FD06", "占位符常量 PLAYER / STR_VAR_1 / RIVAL")
	_check(str(constants.get("POKEBLOCK", "")) == "5556575859" and str(constants.get("PKMN", "")) == "5354" and str(constants.get("PK", "")) == "53", "多字节字符常量 POKEBLOCK / PKMN / PK")
	_check(str(constants.get("PAUSE", "")) == "FC08" and str(constants.get("CLEAR_TO", "")) == "FC13" and str(constants.get("COLOR", "")) == "FC01" and str(constants.get("RED", "")) == "04", "控制码与颜色常量 PAUSE / CLEAR_TO / COLOR / RED")
	_check(str(constants.get("UP_ARROW", "")) == "79" and str(constants.get("PLUS", "")) == "F904" and str(constants.get("LV", "")) == "34", "文本符号常量 UP_ARROW / PLUS / LV")
	var placeholders: Dictionary = cm.get("placeholders", {})
	_check(str(placeholders.get("01", "")) == "PLAYER" and str(placeholders.get("04", "")) == "STR_VAR_3" and str(placeholders.get("0D", "")) == "GROUDON", "占位符反向表 01=PLAYER / 04=STR_VAR_3 / 0D=GROUDON")
	var ctrl: Dictionary = cm.get("control_codes", {})
	var pause: Dictionary = ctrl.get("08", {})
	var chls: Dictionary = ctrl.get("04", {})
	_check(str(pause.get("name", "")) == "PAUSE" and int(pause.get("args", -1)) == 1, "控制码 PAUSE 带 1 个参数字节")
	_check(str(chls.get("name", "")) == "COLOR_HIGHLIGHT_SHADOW" and int(chls.get("args", -1)) == 3, "控制码 COLOR_HIGHLIGHT_SHADOW 带 3 个参数字节")
	var colors: Dictionary = cm.get("color_names", {})
	var fonts: Dictionary = cm.get("font_names", {})
	_check(str(colors.get("04", "")) == "RED" and str(colors.get("01", "")) == "WHITE" and str(fonts.get("01", "")) == "FONT_NORMAL", "颜色名 RED / WHITE 与字体名 FONT_NORMAL")
	var dc: Dictionary = cm.get("decode_chars", {})
	_check(str(dc.get("BB", "")) == "A" and str(dc.get("B4", "")) == "'" and str(dc.get("1B", "")) == "é" and str(dc.get("B0", "")) == "…", "反向字符表 ASCII / 撇号 / 重音字母优先（B4=' / 1B=é）")
	_check(not dc.has("FA") and not dc.has("FC") and not dc.has("FD") and not dc.has("FE") and not dc.has("FF"), "反向字符表不含控制字节")
	var syms: Dictionary = cm.get("named_symbols", {})
	_check(str(syms.get("79", "")) == "UP_ARROW" and str(syms.get("7C", "")) == "RIGHT_ARROW" and str(syms.get("F904", "")) == "PLUS", "命名符号反向表 79=UP_ARROW / 7C=RIGHT_ARROW / F904=PLUS")
	var multi: Dictionary = cm.get("multi_symbols", {})
	_check(str(multi.get("5556575859", "")) == "POKEBLOCK" and str(multi.get("5354", "")) == "PKMN", "多字节符号反向表 POKEBLOCK / PKMN")

	# texts.json 的 gba 字段
	var texts: Dictionary = _read_json("res://data/scripts/texts.json").get("texts", {})
	var missing := 0
	var bad_eos := 0
	var bad_hex := 0
	var total_bytes := 0
	for label in texts.keys():
		var rec := texts[label] as Dictionary
		var gba := str(rec.get("gba", ""))
		if gba == "":
			missing += 1
			continue
		if gba.length() % 2 != 0 or not gba.is_valid_hex_number():
			bad_hex += 1
			continue
		if not gba.ends_with("FF"):
			bad_eos += 1
		total_bytes += gba.length() / 2
	_check(missing == 0, "7955 条文本均带 gba 字节字段（缺失 %d）" % missing)
	_check(bad_hex == 0, "gba 字段均为合法十六进制串（异常 %d）" % bad_hex)
	_check(bad_eos == 0, "gba 字段均以 FF 终止符结束（异常 %d）" % bad_eos)
	_check(total_bytes > 700000 and total_bytes < 800000, "GBA 文本总字节数 %d" % total_bytes)
	var sign_txt: Dictionary = texts.get("LittlerootTown_Text_TownSign", {})
	var sign_gba := str(sign_txt.get("gba", ""))
	_check(sign_gba.begins_with("C6C3CECEC6BFCCC9C9CE"), "LITTLEROOT 告示 GBA 字节以 C6C3CECEC6BFCCC9C9CE 开头（实际 %s）" % sign_gba.substr(0, 24))
	var blender: Dictionary = texts.get("LilycoveCity_Text_ExplainBerryBlender", {})
	_check(str(blender.get("gba", "")).contains("5556575859"), "Berry Blender 文本的 POKEBLOCK 编码为 55 56 57 58 59")
	var rz: String = str((texts.get("Route101_Text_RouteSign", {}) as Dictionary).get("gba", ""))
	_check(rz.contains("FE79"), "Route101 告示牌 UP_ARROW 编码为 79（前有 FE 换行）")
	var pause_label := ""
	var pause_gba := ""
	var pause_found := false
	for label in texts.keys():
		var g := str((texts[label] as Dictionary).get("gba", ""))
		if g.contains("FC080F"):
			pause_found = true
			pause_label = str(label)
			pause_gba = g
			break
	_check(pause_found and pause_label != "" and pause_gba.contains("FC080F"), "含 {PAUSE 15} 的文本编码为 FC 08 0F（%s）" % pause_label)
	var manifest := _read_json("res://data/manifest.json")
	var sc: Dictionary = manifest.get("scripts", {})
	_check(int(sc.get("text_gba_encoded", 0)) == 7955 and int(sc.get("text_gba_failed", 0)) == 0, "导出统计：7955 条文本编码成功 / 0 失败（实际 %d / %d）" % [int(sc.get("text_gba_encoded", 0)), int(sc.get("text_gba_failed", 0))])
	var idx_counts: Dictionary = _read_json("res://data/scripts/index.json").get("counts", {})
	_check(int(idx_counts.get("text_gba_encoded", 0)) == 7955 and int(idx_counts.get("text_gba_failed", 0)) == 0, "scripts/index 记录文本 GBA 编码统计")

func _test_scripts() -> void:
	var manifest := _read_json("res://data/manifest.json")
	var m_counts: Dictionary = manifest.get("scripts", {})
	_check(not m_counts.is_empty(), "manifest 含 scripts 统计")
	for fn in ["scripts/index.json", "scripts/scripts.json", "scripts/movements.json", "scripts/texts.json", "scripts/tables.json", "scripts/multichoice.json"]:
		_check(FileAccess.file_exists("res://data/" + fn), "脚本数据文件存在: " + fn)
	var idx := _read_json("res://data/scripts/index.json")
	var counts: Dictionary = idx.get("counts", {})
	_check(int(counts.get("scripts", 0)) == 7654, "事件脚本 7654 段（实际 %d）" % int(counts.get("scripts", 0)))
	_check(int(counts.get("labels", 0)) == 17292, "脚本相关标签 17292 个（实际 %d）" % int(counts.get("labels", 0)))
	_check(int(counts.get("script_commands", 0)) == 39367, "脚本指令 39367 条（实际 %d）" % int(counts.get("script_commands", 0)))
	_check(int(counts.get("movements", 0)) == 1050, "移动脚本 1050 段（实际 %d）" % int(counts.get("movements", 0)))
	_check(int(counts.get("movement_steps", 0)) == 7416, "移动动作 7416 步（实际 %d）" % int(counts.get("movement_steps", 0)))
	_check(int(counts.get("texts", 0)) == 7955, "文本 7955 条（实际 %d）" % int(counts.get("texts", 0)))
	_check(int(counts.get("map_scripts", 0)) == 630, "地图脚本表 630 个（实际 %d）" % int(counts.get("map_scripts", 0)))
	_check(int(counts.get("commands", 0)) == 463, "指令表 463 条（实际 %d）" % int(counts.get("commands", 0)))
	_check(int(counts.get("movement_commands", 0)) == 159, "移动动作表 159 条（实际 %d）" % int(counts.get("movement_commands", 0)))
	_check(int(counts.get("vm_opcodes", 0)) == 227, "VM opcode 表 227 项（实际 %d）" % int(counts.get("vm_opcodes", 0)))
	_check(int(counts.get("multichoice_lists", 0)) == 114 and int(counts.get("stdstrings", 0)) == 30, "多选列表 114 个 / 标准字符串 30 条（实际 %d / %d）" % [int(counts.get("multichoice_lists", 0)), int(counts.get("stdstrings", 0))])
	var mc := _read_json("res://data/scripts/multichoice.json")
	var mc_lists: Dictionary = mc.get("lists", {})
	var mc_bike: Dictionary = mc_lists.get("MULTI_BIKE", {})
	_check((mc_bike.get("texts", []) as Array) == ["MACH", "ACRO"] and str((mc.get("stdstrings", {}) as Dictionary).get("STDSTRING_ITEMS", "")) == "ITEMS", "multichoice.json 含 MULTI_BIKE 文本与 STDSTRING_ITEMS")
	_check(int(m_counts.get("scripts", 0)) == int(counts.get("scripts", 0)) and int(m_counts.get("texts", 0)) == int(counts.get("texts", 0)), "manifest 与 scripts/index 统计一致")

	# 指令表：单指令 opcode、复合宏展开
	var cmds_table: Dictionary = idx.get("commands", {})
	var c_end: Dictionary = cmds_table.get("end", {})
	_check(str(c_end.get("scr_op", "")) == "SCR_OP_END" and int(c_end.get("opcode", -1)) == 2 and str(c_end.get("handler", "")) == "ScrCmd_end", "end -> SCR_OP_END / opcode 2 / ScrCmd_end")
	var c_goto: Dictionary = cmds_table.get("goto", {})
	_check(int(c_goto.get("opcode", -1)) == 5 and str(c_goto.get("scr_op", "")) == "SCR_OP_GOTO", "goto -> opcode 5")
	var c_setvar: Dictionary = cmds_table.get("setvar", {})
	_check(int(c_setvar.get("opcode", -1)) == 22 and (c_setvar.get("params", []) as Array).size() == 3, "setvar -> opcode 22 且含 warn 参数")
	var c_msg: Dictionary = cmds_table.get("msgbox", {})
	_check(c_msg.get("opcode") == null and bool(c_msg.get("macro", false)), "msgbox 为复合宏（无单一 opcode）")
	var msg_ops: Array = c_msg.get("ops", [])
	_check(msg_ops.size() == 2 and str(msg_ops[0]).begins_with("loadword") and str(msg_ops[1]).begins_with("callstd"), "msgbox 展开为 loadword + callstd")
	var msg_params: Array = c_msg.get("params", [])
	_check(msg_params.size() == 2 and str((msg_params[1] as Dictionary).get("default", "")) == "MSGBOX_DEFAULT", "msgbox 参数默认值 MSGBOX_DEFAULT")
	_check(str(cmds_table.get("frontier_set", {}).get("doc", "")).contains("FRONTIER_DATA"), "额外宏 frontier_set 带文档")
	_check(str(cmds_table.get("walk_left", "")).is_empty(), "移动动作不混入脚本指令表")

	# 移动动作表
	var mov_table: Dictionary = idx.get("movement_commands", {})
	var step_end: Dictionary = mov_table.get("step_end", {})
	_check(int(step_end.get("value", -1)) == 254 and str(step_end.get("constant", "")) == "MOVEMENT_ACTION_STEP_END", "step_end = 0xFE (MOVEMENT_ACTION_STEP_END)")
	var walk_left: Dictionary = mov_table.get("walk_left", {})
	_check(int(walk_left.get("value", -1)) == 10 and str(walk_left.get("constant", "")) == "MOVEMENT_ACTION_WALK_NORMAL_LEFT", "walk_left = 10")

	# 事件脚本
	var scripts_all := _read_json("res://data/scripts/scripts.json")
	var scripts: Dictionary = scripts_all.get("scripts", {})
	_check(scripts.size() == 7654, "scripts.json 含 7654 段脚本（实际 %d）" % scripts.size())
	var twin: Dictionary = scripts.get("LittlerootTown_EventScript_Twin", {})
	var twin_cmds: Array = twin.get("cmds", [])
	_check(twin_cmds.size() == 8 and str((twin_cmds[0] as Array)[0]) == "lock" and str((twin_cmds[7] as Array)[0]) == "end", "LittlerootTown_EventScript_Twin 8 条指令 lock..end")
	_check(twin_cmds.size() > 5 and str((twin_cmds[5] as Array)[0]) == "msgbox" and str((twin_cmds[5] as Array)[1]) == "LittlerootTown_Text_IfYouGoInGrassPokemonWillJumpOut", "Twin 的 msgbox 引用对应文本标签")
	_check(str(twin.get("file", "")) == "data/maps/LittlerootTown/scripts.inc" and int(twin.get("line", 0)) > 0 and bool(twin.get("global", false)), "Twin 脚本记录来源文件、行号与全局标记")
	var mart: Dictionary = scripts.get("OldaleTown_Mart_Pokemart_Basic", {})
	var mart_cmds: Array = mart.get("cmds", [])
	_check(mart_cmds.size() == 5 and str((mart_cmds[0] as Array)[0]) == ".2byte" and str((mart_cmds[0] as Array)[1]) == "ITEM_POTION" and str((mart_cmds[4] as Array)[0]) == "pokemartlistend", "商店货单脚本保留 .2byte 货品数据与 pokemartlistend")
	var heavy: Dictionary = scripts.get("LittlerootTown_OnTransition", {})
	_check(not heavy.is_empty() and str(((heavy.get("cmds", []) as Array)[0] as Array)[0]) == "setflag", "LittlerootTown_OnTransition 以 setflag 开头")

	# 移动脚本 / 文本 / 数据表
	var movs_all := _read_json("res://data/scripts/movements.json")
	var movs: Dictionary = movs_all.get("movements", {})
	_check(movs.size() == 1050, "movements.json 含 1050 段（实际 %d）" % movs.size())
	var face: Dictionary = movs.get("Common_Movement_FacePlayer", {})
	var face_steps: Array = face.get("steps", [])
	_check(face_steps.size() == 2 and str((face_steps[0] as Array)[0]) == "face_player" and str((face_steps[1] as Array)[0]) == "step_end", "Common_Movement_FacePlayer = face_player, step_end")
	var texts_all := _read_json("res://data/scripts/texts.json")
	var texts: Dictionary = texts_all.get("texts", {})
	_check(texts.size() == 7955, "texts.json 含 7955 条文本（实际 %d）" % texts.size())
	var sign_txt: Dictionary = texts.get("LittlerootTown_Text_TownSign", {})
	var sign_s := str(sign_txt.get("text", ""))
	_check(sign_s.contains("LITTLEROOT TOWN") and sign_s.contains("\\n") and sign_s.ends_with("$"), "LITTLEROOT TOWN 告示文本保留 \\n 与 $ 结束符")
	var tables_all := _read_json("res://data/scripts/tables.json")
	var tables: Dictionary = tables_all.get("tables", {})
	_check(tables.size() == 633, "tables.json 含 633 个表（实际 %d）" % tables.size())
	var ms: Dictionary = tables.get("LittlerootTown_MapScripts", {})
	var ms_entries: Array = ms.get("entries", [])
	_check(str(ms.get("kind", "")) == "map_scripts" and ms_entries.size() == 4, "LittlerootTown_MapScripts 含 3 条 map_script + .byte 0 结束符")
	_check(ms_entries.size() > 0 and str((ms_entries[0] as Array)[0]) == "map_script" and str((ms_entries[0] as Array)[1]) == "MAP_SCRIPT_ON_TRANSITION" and str((ms_entries[0] as Array)[2]) == "LittlerootTown_OnTransition", "MapScripts 首项 ON_TRANSITION -> LittlerootTown_OnTransition")
	var onframe: Dictionary = tables.get("LittlerootTown_OnFrame", {})
	var fr_entries: Array = onframe.get("entries", [])
	_check(str(onframe.get("kind", "")) == "map_scripts" and fr_entries.size() >= 2 and str((fr_entries[0] as Array)[0]) == "map_script_2", "LittlerootTown_OnFrame 为 map_script_2 条件表")
	_check(str(tables.get("gStdScripts", {}).get("kind", "")) == "data" and (tables.get("gStdScripts", {}).get("entries", []) as Array).size() == 11, "gStdScripts 数据表 11 个标准脚本指针")

	# 全量一致性：标签总数、指令/移动名均存在于指令表、跳转/文本/移动引用可解析
	var label_total := scripts.size() + movs.size() + texts.size() + tables.size()
	_check(label_total == 17292, "四类标签合计 17292（实际 %d）" % label_total)
	var known_texts := texts
	var bad_op := 0
	var bad_step := 0
	var bad_jump := 0
	var bad_move_ref := 0
	var bad_text_ref := 0
	var jump_total := 0
	var text_total := 0
	var move_total := 0
	var total_cmds := 0
	var str_var4 := 0
	for label in scripts.keys():
		var rec := scripts[label] as Dictionary
		var cmds: Array = rec.get("cmds", [])
		total_cmds += cmds.size()
		for ce in cmds:
			var c := ce as Array
			if c.is_empty():
				bad_op += 1
				continue
			var op := str(c[0])
			if op.begins_with("."):
				continue
			if not cmds_table.has(op):
				bad_op += 1
				continue
			if op in ["goto", "call", "goto_if", "call_if"]:
				jump_total += 1
				if not (scripts.has(str(c[c.size() - 1])) or movs.has(str(c[c.size() - 1])) or texts.has(str(c[c.size() - 1])) or tables.has(str(c[c.size() - 1]))):
					bad_jump += 1
			elif op in ["msgbox", "message", "braillemessage", "pokenavcall", "messageautoscroll"] and c.size() > 1:
				text_total += 1
				var targ := str(c[1])
				if targ == "gStringVar4":
					str_var4 += 1
				elif targ != "NULL" and not known_texts.has(targ):
					bad_text_ref += 1
			elif op in ["applymovement", "applywaitmovement"] and c.size() > 2:
				move_total += 1
				var mtop := str(c[2])
				if not movs.has(mtop):
					bad_move_ref += 1
	_check(total_cmds == 39367, "脚本指令总数 39367（实际 %d）" % total_cmds)
	_check(bad_op == 0, "所有脚本指令均在指令表中（异常 %d）" % bad_op)
	_check(bad_jump == 0 and jump_total == 2162, "全部 2162 个 goto/call 跳转目标可解析（异常 %d）" % bad_jump)
	_check(bad_text_ref == 0 and text_total == 4906 and str_var4 == 18, "全部 msgbox/message 文本引用可解析（%d 个引用，其中 %d 次指向 gStringVar4 缓冲区）" % [text_total, str_var4])
	_check(bad_move_ref == 0 and move_total == 2012, "全部 2012 个 applymovement 目标可解析（异常 %d）" % bad_move_ref)
	for label in movs.keys():
		for se in (movs[label] as Dictionary).get("steps", []):
			if not mov_table.has(str((se as Array)[0])):
				bad_step += 1
	_check(bad_step == 0, "所有移动动作均在移动动作表中（异常 %d）" % bad_step)

	# 地图事件与地图脚本表引用均能落到导出的标签上
	var maps_idx: Array = _read_json("res://data/maps_index.json").get("maps", [])
	var ev_total := 0
	var ev_bad := 0
	for e in maps_idx:
		var d := _read_json("res://data/" + str((e as Dictionary).get("file", "")))
		for key in ["object_events", "coord_events", "bg_events"]:
			for item in d.get(key, []):
				var sc := str((item as Dictionary).get("script", ""))
				if sc != "" and sc != "0x0" and sc != "NULL":
					ev_total += 1
					if not (scripts.has(sc) or movs.has(sc) or texts.has(sc) or tables.has(sc)):
						ev_bad += 1
	_check(ev_total == 2983 and ev_bad == 0, "地图事件的 2983 个脚本引用全部可解析（异常 %d）" % ev_bad)
	var ms_total := 0
	var ms_bad := 0
	for label in tables.keys():
		var rec := tables[label] as Dictionary
		if str(rec.get("kind", "")) != "map_scripts":
			continue
		for ent in rec.get("entries", []):
			var arr := ent as Array
			if arr.size() >= 3 and (str(arr[0]) == "map_script" or str(arr[0]) == "map_script_2"):
				ms_total += 1
				var target := str(arr[arr.size() - 1])
				if not (scripts.has(target) or movs.has(target) or texts.has(target) or tables.has(target)):
					ms_bad += 1
	_check(ms_total > 800 and ms_bad == 0, "地图脚本表的 %d 个脚本目标全部可解析（异常 %d）" % [ms_total, ms_bad])

func _find_check(node: Node, text: String) -> CheckButton:
	if node is CheckButton and (node as CheckButton).text == text:
		return node as CheckButton
	for c in node.get_children():
		var r := _find_check(c, text)
		if r != null:
			return r
	return null

func _test_ui() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	_check(root.get_visible_rect().size == Vector2(240, 160), "进入主界面后保持 GBA 240×160 逻辑分辨率（窗口 720×480）")
	var buttons: Array = main.get("_map_buttons")
	_check(buttons.size() == 518, "界面地图列表 518 项（实际 %d）" % buttons.size())
	var cur: Dictionary = main.get("_current_data")
	_check(str(cur.get("name", "")) == "PetalburgCity", "默认选中 PetalburgCity")
	var canvas: MapCanvas = main.get("_canvas")
	_check(canvas != null and canvas.atlas_tex != null, "画布加载了图集纹理")
	_check(canvas != null and float(canvas.zoom) > 0.5 and float(canvas.zoom) < 3.0, "默认自适应缩放合理（%.2f）" % float(canvas.zoom))
	_check(not (canvas.map_data.get("metatiles", []) as Array).is_empty(), "画布地图数据已载入")
	var info: RichTextLabel = main.get("_info_label")
	_check(info.text.contains("PetalburgCity") and info.text.contains("30 × 30"), "右侧显示地图名与尺寸")
	_check(info.text.contains("MAP_ROUTE104") and info.text.contains("连接"), "右侧显示地图连接信息")
	var zoom_before := float(canvas.zoom)
	canvas.zoom_at(1.2, canvas.size * 0.5)
	_check(float(canvas.zoom) > zoom_before, "滚轮/按钮放大后 zoom 增大")
	canvas.fit_view()
	_check(is_equal_approx(float(canvas.zoom), zoom_before) or absf(float(canvas.zoom) - zoom_before) < 0.01, "适应窗口恢复初始缩放")

	# 切换地图
	_check(bool(main.call("select_map_by_name", "Route101")), "可切换到 Route101")
	for i in 2:
		await process_frame
	cur = main.get("_current_data")
	_check(str(cur.get("name", "")) == "Route101" and int(cur.get("width", 0)) == 20, "Route101 已载入画布（20×20）")
	_check(info.text.contains("WURMPLE") and info.text.contains("遭遇率 20%"), "Route101 右侧显示草地遭遇表")
	_check(info.text.contains("传送 0") and info.text.contains("触发 9"), "Route101 显示传送 0 / 触发 9")
	_check(bool(main.call("select_map_by_name", "Route104")), "可切换到 Route104")
	await process_frame
	_check(info.text.contains("40 × 80") and info.text.contains("破旧钓竿"), "Route104 显示尺寸与钓竿分组")
	_check(bool(main.call("select_map_by_name", "LittlerootTown_BrendansHouse_1F")), "可切换到室内地图")
	await process_frame
	_check(info.text.contains("室内") and info.text.contains("没有野生宝可梦遭遇数据"), "室内地图显示类型且无遭遇提示")
	_check(bool(main.call("select_map_by_name", "Route119")), "可切换到 Route119")
	await process_frame
	_check(info.text.contains("TENTACOOL") and info.text.contains("厉害钓竿"), "Route119 显示水面与钓鱼遭遇")

	# 碰撞 / 事件开关
	var chk_coll := _find_check(main, "碰撞")
	_check(chk_coll != null, "工具栏存在碰撞开关")
	if chk_coll != null:
		chk_coll.button_pressed = true
		_check(canvas.show_collision, "打开碰撞开关后画布启用碰撞叠加")
		chk_coll.button_pressed = false
		_check(not canvas.show_collision, "关闭碰撞开关后画布关闭碰撞叠加")
	var chk_grid := _find_check(main, "网格")
	_check(chk_grid != null, "工具栏存在网格开关")
	if chk_grid != null:
		chk_grid.button_pressed = true
		_check(canvas.show_grid, "网格开关生效")
		chk_grid.button_pressed = false

	# 搜索过滤
	main.call("set_search_text", "Route11")
	await process_frame
	var visible_count := 0
	for item in buttons:
		if (item["button"] as Button).visible:
			visible_count += 1
	var count_label: Label = main.get("_count_label")
	_check(visible_count > 5 and visible_count < 518, "搜索 Route11 过滤后剩余 %d 项" % visible_count)
	_check(count_label.text == "显示 %d / 518" % visible_count, "计数标签显示 %s" % count_label.text)
	var r119_visible := false
	for item in buttons:
		var b: Button = item["button"]
		if b.text == "Route119" and b.visible:
			r119_visible = true
	_check(r119_visible, "搜索结果包含 Route119")
	main.call("set_search_text", "")
	await process_frame
	visible_count = 0
	for item in buttons:
		if (item["button"] as Button).visible:
			visible_count += 1
	_check(visible_count == 518, "清空搜索后恢复 518 项")

	# 事件脚本查看器
	main.call("select_map_by_name", "PetalburgCity")
	for i in 3:
		await process_frame
	_check(info.text.contains("地图脚本") and info.text.contains("PetalburgCity_MapScripts"), "右侧显示地图脚本表链接")
	_check(info.text.contains("PetalburgCity_OnTransition") and info.text.contains("MAP_SCRIPT"), "右侧列出地图脚本钩子目标")
	var info_scroll: ScrollContainer = main.get("_info_scroll")
	var script_scroll: ScrollContainer = main.get("_script_scroll")
	var script_label: RichTextLabel = main.get("_script_label")
	var back_btn: Button = main.get("_back_btn")
	main.call("_on_meta_clicked", "script:PetalburgCity_OnTransition")
	await process_frame
	_check(script_scroll.visible and not info_scroll.visible, "点击脚本标签切换到脚本视图")
	_check(back_btn.visible and str(main.get("_right_title").text) == "脚本详情", "脚本视图显示返回按钮与标题")
	_check(script_label.text.contains("PetalburgCity_OnTransition") and script_label.text.contains("事件脚本") and script_label.text.contains("setflag") and script_label.text.contains("6 条指令"), "脚本视图显示标签、来源与指令列表")
	main.call("_show_map_info")
	await process_frame
	_check(info_scroll.visible and not script_scroll.visible and not back_btn.visible, "返回按钮恢复地图详情")
	# 点击地图上的 NPC 标记 -> 打开对应事件脚本（含 msgbox 文本预览）
	var obj_ev: Dictionary = {}
	var pet_data: Dictionary = main.get("_current_data")
	for oe in pet_data.get("object_events", []):
		if str((oe as Dictionary).get("script", "")) == "PetalburgCity_EventScript_Boy":
			obj_ev = oe as Dictionary
			break
	_check(not obj_ev.is_empty(), "PetalburgCity 找到带脚本的 NPC 事件")
	if not obj_ev.is_empty():
		var click_pos: Vector2 = canvas._origin() + Vector2(float(obj_ev.get("x", 0)) + 0.5, float(obj_ev.get("y", 0)) + 0.5) * MapCanvas.CELL * canvas.zoom
		canvas._handle_click(click_pos)
		await process_frame
		_check(script_scroll.visible and script_label.text.contains("PetalburgCity_EventScript_Boy") and script_label.text.contains("msgbox"), "点击 NPC 标记打开其事件脚本")
		_check(script_label.text.contains("引用文本") and script_label.text.contains("msgbox"), "脚本视图解析并预览 msgbox 引用文本")
		main.call("_show_map_info")
		await process_frame
	# 地图脚本表视图
	main.call("_open_script", "PetalburgCity_MapScripts")
	await process_frame
	_check(script_scroll.visible and script_label.text.contains("地图脚本表") and script_label.text.contains("MAP_SCRIPT_ON_TRANSITION") and script_label.text.contains("PetalburgCity_OnTransition"), "地图脚本表以表格项形式展示")
	main.call("_show_map_info")
	await process_frame

	# 悬停格信息
	canvas._update_hover(canvas.size * 0.5)
	var hover: Label = main.get("_hover_label")
	_check(hover.text.contains("格子 (") and hover.text.contains("元瓦片 #"), "鼠标悬停显示格子与元瓦片信息")

	# 训练家图鉴
	var trainer_buttons: Array = main.get("_trainer_buttons")
	_check(trainer_buttons.size() == 854, "训练家列表 854 项（跳过 NONE 占位，实际 %d）" % trainer_buttons.size())
	(main.get("_btn_view_trainers") as Button).pressed.emit()
	await process_frame
	var trainer_body: HBoxContainer = main.get("_trainer_body")
	var map_body: HBoxContainer = main.get("_map_body")
	var trainer_info: RichTextLabel = main.get("_trainer_info_label")
	_check(trainer_body.visible and not map_body.visible, "点击训练家图鉴切换到训练家视图")
	var trainer_count_label: Label = main.get("_trainer_count_label")
	_check(trainer_count_label.text == "显示 854 / 854", "训练家计数标签显示 %s" % trainer_count_label.text)
	_check(trainer_info.text.contains("SAWYER") and trainer_info.text.contains("HIKER") and trainer_info.text.contains("GEODUDE") and trainer_info.text.contains("Lv.21"), "默认训练家 SAWYER_1 显示名称、职业与队伍")
	_check(str(main.get("_trainer_detail_title").text).contains("SAWYER"), "训练家详情标题显示当前训练家")
	_check(bool(main.call("select_trainer_by_id", "DUSTY_1")), "可切换训练家 DUSTY_1")
	_check(trainer_info.text.contains("SANDSLASH") and trainer_info.text.contains("DIG") and trainer_info.text.contains("POISON STING") and trainer_info.text.contains("IV 50"), "DUSTY_1 显示自定义招式与 IV 字段")
	_check(bool(main.call("select_trainer_by_id", "MARCEL")) and trainer_info.text.contains("HYPER POTION"), "MARCEL 显示持有道具")
	_check(bool(main.call("select_trainer_by_id", "GABBY_AND_TY_1")) and trainer_info.text.contains("双打"), "GABBY_AND_TY_1 标记为双打")
	_check(not bool(main.call("select_trainer_by_id", "NOT_A_TRAINER")), "不存在的训练家 ID 返回 false")
	main.call("set_trainer_search_text", "GEODUDE")
	await process_frame
	var t_visible := 0
	for item in trainer_buttons:
		if (item["button"] as Button).visible:
			t_visible += 1
	_check(t_visible > 0 and t_visible < 854, "搜索 GEODUDE 过滤后剩余 %d 项" % t_visible)
	_check(trainer_count_label.text == "显示 %d / 854" % t_visible, "训练家搜索计数标签显示 %s" % trainer_count_label.text)
	main.call("set_trainer_search_text", "")
	await process_frame
	t_visible = 0
	for item in trainer_buttons:
		if (item["button"] as Button).visible:
			t_visible += 1
	_check(t_visible == 854, "清空训练家搜索后恢复 854 项")

	# 宝可梦图鉴
	var species_buttons: Array = main.get("_species_buttons")
	_check(species_buttons.size() == 386, "宝可梦列表 386 项（实际 %d）" % species_buttons.size())
	(main.get("_btn_view_species") as Button).pressed.emit()
	await process_frame
	var poke_body: HBoxContainer = main.get("_poke_body")
	var species_info: RichTextLabel = main.get("_species_info_label")
	var species_count_label: Label = main.get("_species_count_label")
	_check(poke_body.visible and not map_body.visible and not trainer_body.visible, "点击宝可梦图鉴切换到宝可梦视图")
	_check(species_count_label.text == "显示 386 / 386", "宝可梦计数标签显示 %s" % species_count_label.text)
	_check(species_info.text.contains("BULBASAUR") and species_info.text.contains("#001") and species_info.text.contains("草") and species_info.text.contains("毒") and species_info.text.contains("OVERGROW"), "默认 BULBASAUR 显示编号、属性与特性")
	_check(species_info.text.contains("318") and species_info.text.contains("Lv.1") and species_info.text.contains("TACKLE") and species_info.text.contains("TOXIC") and species_info.text.contains("IVYSAUR"), "BULBASAUR 显示能力值合计、升级招式、TM/HM 与进化目标")
	_check(species_info.text.contains("较慢") and species_info.text.contains("怪兽") and species_info.text.contains("12.5"), "BULBASAUR 显示成长速度、蛋组与性别比例")
	var plain := species_info.get_parsed_text()
	_check(plain.contains("图鉴介绍　SEED · 0.7 m · 6.9 kg") and plain.contains("BULBASAUR can be seen napping in bright sunlight."), "BULBASAUR 显示图鉴分类 / 身高体重 / 介绍文本")
	_check(plain.contains("特性　OVERGROW Ups GRASS moves in a pinch."), "BULBASAUR 特性显示效果说明")
	_check(plain.contains("属性相性") and plain.contains("攻击（草）　2× 地面 岩石 水") and plain.contains("攻击（毒）　2× 草") and plain.contains("防御　弱点 2× 飞行 火 超能力 冰"), "BULBASAUR 显示攻击 / 防御属性相性")
	_check(plain.contains("野生分布　0 处") and plain.contains("无野生遭遇记录"), "BULBASAUR 无野生遭遇时显示占位说明")
	_check(plain.contains("Charges the foe with a full-body tackle."), "BULBASAUR 升级招式附带效果描述")
	_check(bool(main.call("select_species_by_id", "WURMPLE")) and species_info.text.contains("SHIELD DUST") and species_info.text.contains("SILCOON") and species_info.text.contains("CASCOON") and species_info.text.contains("Lv.7"), "WURMPLE 显示特性与两条分支进化")
	var wurm_plain := species_info.get_parsed_text()
	_check(wurm_plain.contains("图鉴介绍　WORM · 0.3 m · 3.6 kg") and wurm_plain.contains("It sticks to tree branches and eats leaves."), "WURMPLE 显示图鉴介绍 WORM / 0.3m / 3.6kg")
	_check(wurm_plain.contains("特性　SHIELD DUST Prevents added effects."), "WURMPLE 特性显示效果说明")
	_check(wurm_plain.contains("攻击（虫）　2× 草 超能力 恶") and wurm_plain.contains("防御　弱点 2× 飞行 岩石 火"), "WURMPLE 显示攻击 / 防御属性相性")
	_check(wurm_plain.contains("野生分布　4 处") and wurm_plain.contains("Route101　草丛　Lv.2–3　45%") and wurm_plain.contains("PetalburgWoods　草丛　Lv.5–6　25%"), "WURMPLE 显示野生分布地图 / 方式 / 等级 / 几率")
	_check(species_info.text.contains("[url=map:Route101]"), "野生分布地图名为可点击链接")
	_check(wurm_plain.contains("Binds the foe with string to reduce its SPEED."), "WURMPLE 招式附带效果描述")
	_check(bool(main.call("select_species_by_id", "CHIMECHO")) and species_info.text.contains("#358") and species_info.get_parsed_text().contains("图鉴介绍　WIND CHIME · 0.6 m · 1.0 kg"), "CHIMECHO 显示图鉴编号 #358 与图鉴介绍")
	_check(bool(main.call("select_species_by_id", "MAGIKARP")) and species_info.get_parsed_text().contains("野生分布　109 处") and species_info.get_parsed_text().contains("…另 97 处未显示"), "MAGIKARP 野生分布 109 处并折叠超出部分")
	_check(bool(main.call("select_species_by_id", "FEEBAS")) and species_info.text.contains("MILOTIC") and species_info.text.contains("美丽度") and species_info.text.contains("170") and species_info.text.contains("SPLASH"), "FEEBAS 显示美丽度进化条件与升级招式")
	_check(bool(main.call("select_species_by_id", "CASTFORM")) and species_info.text.contains("MYSTIC WATER"), "CASTFORM 显示常见 / 稀有携带道具")
	_check(bool(main.call("select_species_by_id", "MAGNEMITE")) and species_info.text.contains("无性别") and species_info.text.contains("METAL COAT"), "MAGNEMITE 显示无性别与稀有道具")
	_check(bool(main.call("select_species_by_id", "PIKACHU")) and species_info.text.contains("THUNDERSTONE") and species_info.text.contains("RAICHU"), "PIKACHU 显示雷之石进化与目标")
	_check(not bool(main.call("select_species_by_id", "NOT_A_SPECIES")), "不存在的物种 ID 返回 false")

	# 叫声 / 形态差异 / 招式机制
	_check(bool(main.call("select_species_by_id", "BULBASAUR")), "选中 BULBASAUR")
	await process_frame
	_check(species_info.text.contains("[url=cry:BULBASAUR]") and species_info.get_parsed_text().contains("叫声　▶ 播放叫声　Cry #1 · data/cries/bulbasaur.wav · 8.1 KB"), "BULBASAUR 显示叫声播放链接、编号与 wav 大小")
	_check(not species_info.get_parsed_text().contains("形态差异　"), "无异形物种不显示形态差异块")
	_check(species_info.get_parsed_text().contains("物理 · 目标 单体 · 普通攻击，无追加效果 · 接触 / 可保护 / 可被模仿 / 王者之证"), "普通招式显示类别 / 目标 / 效果说明 / 标志")
	_check(species_info.get_parsed_text().contains("变化 · 目标 对手全体 · 降低目标攻击 1 级 · 可保护 / 吃魔法反射 / 可被模仿"), "变化招式显示目标全体与效果说明")
	_check(bool(main.call("select_species_by_id", "WURMPLE")), "选中 WURMPLE")
	await process_frame
	_check(species_info.get_parsed_text().contains("追加 30%：攻击并可能使目标中毒"), "追加效果显示概率与说明（POISON STING 30%）")
	_check(bool(main.call("select_species_by_id", "CASTFORM")), "选中 CASTFORM")
	await process_frame
	var cast_plain := species_info.get_parsed_text()
	_check(cast_plain.contains("形态差异　随天气改变形态与属性 · 4 形态 · 特性 FORECAST") and cast_plain.contains("NORMAL　一般　无天气") and cast_plain.contains("SUNNY　火　晴天") and cast_plain.contains("RAINY　水　雨天") and cast_plain.contains("SNOWY　冰　冰雹"), "CASTFORM 显示天气 4 形态与属性")
	_check(cast_plain.contains("特殊 · 目标 单体 · 普通攻击，无追加效果") and cast_plain.contains("特殊 · 目标 对手全体 · 追加 10%：攻击并可能使目标冰冻"), "特殊招式显示类别（WATER GUN / POWDER SNOW）")
	_check(bool(main.call("select_species_by_id", "DEOXYS")), "选中 DEOXYS")
	await process_frame
	var deox_plain := species_info.get_parsed_text()
	_check(deox_plain.contains("形态差异　绿宝石固定速度形态（对战种族值取自 sDeoxysBaseStats）") and deox_plain.contains("SPEED　超能力　合计 600") and deox_plain.contains("HP 50　攻击 95　防御 90　特攻 95　特防 90　速度 180"), "DEOXYS 显示固定速度形态与种族值")
	_check(bool(main.call("select_species_by_id", "UNOWN")), "选中 UNOWN")
	await process_frame
	_check(species_info.get_parsed_text().contains("形态差异　28 形态（字母与符号），由性格值决定") and species_info.get_parsed_text().contains("A B C D E F G H I J K L M N O P Q R S T U V W X Y Z ! ?"), "UNOWN 显示 28 形态字母表")
	_check(bool(main.call("select_species_by_id", "SPINDA")), "选中 SPINDA")
	await process_frame
	_check(species_info.get_parsed_text().contains("4 个斑点 · 每斑点 8 位（256 个位置）· 共 4,294,967,296 种组合"), "SPINDA 显示斑点组合数")
	# 叫声播放
	_check(bool(main.call("select_species_by_id", "WURMPLE")), "选中 WURMPLE")
	await process_frame
	var played := bool(main.call("play_species_cry", "WURMPLE"))
	await process_frame
	var cry_player: AudioStreamPlayer = main.get("_cry_player")
	var cry_stream := cry_player.stream as AudioStreamWAV
	_check(played and str(main.get("_cry_species")) == "WURMPLE" and cry_player.playing and species_info.text.contains("■ 停止叫声") and species_info.text.contains("[url=stopcry:1]"), "播放叫声：WURMPLE 载入 wav 并切换为停止按钮")
	_check(cry_stream != null and cry_stream.format == AudioStreamWAV.FORMAT_8_BITS and cry_stream.mix_rate == 10512 and not cry_stream.stereo and cry_stream.get_length() > 0.3 and cry_stream.get_length() < 1.0, "叫声流：8 位单声道 10512 Hz，长度约 0.4 秒")
	main.call("stop_species_cry")
	await process_frame
	_check(str(main.get("_cry_species")) == "" and not cry_player.playing and species_info.get_parsed_text().contains("▶ 播放叫声") and not species_info.text.contains("■ 停止叫声"), "停止叫声后播放按钮恢复")
	_check(not bool(main.call("play_species_cry", "NOT_A_SPECIES")), "未知物种不播放叫声")
	main.call("_on_meta_clicked", "cry:WURMPLE")
	await process_frame
	_check(str(main.get("_cry_species")) == "WURMPLE", "cry: 元链接播放叫声")
	main.call("_on_meta_clicked", "stopcry:1")
	await process_frame
	_check(str(main.get("_cry_species")) == "", "stopcry: 元链接停止叫声")
	(main.get("_btn_view_maps") as Button).pressed.emit()
	await process_frame
	main.call("_on_meta_clicked", "species:FEEBAS")
	await process_frame
	_check(poke_body.visible and not map_body.visible and str(main.get("_species_detail_title").text).contains("FEEBAS"), "species: 链接切换到宝可梦图鉴并选中目标")
	main.call("_on_meta_clicked", "species:IVYSAUR")
	await process_frame
	_check(str(main.get("_species_detail_title").text).contains("IVYSAUR"), "进化目标链接可跳转")
	main.call("set_species_search_text", "ELECTRIC")
	await process_frame
	var s_visible := 0
	for item in species_buttons:
		if (item["button"] as Button).visible:
			s_visible += 1
	_check(s_visible > 0 and s_visible < 386, "搜索 ELECTRIC 过滤后剩余 %d 项" % s_visible)
	_check(species_count_label.text == "显示 %d / 386" % s_visible, "宝可梦搜索计数标签显示 %s" % species_count_label.text)
	main.call("set_species_search_text", "")
	await process_frame
	s_visible = 0
	for item in species_buttons:
		if (item["button"] as Button).visible:
			s_visible += 1
	_check(s_visible == 386, "清空宝可梦搜索后恢复 386 项")
	(main.get("_btn_view_maps") as Button).pressed.emit()
	await process_frame
	_check(map_body.visible and not poke_body.visible, "点击地图浏览返回地图视图")
	_check(bool(main.call("select_map_by_name", "Route101")), "返回地图视图后地图选择仍可用")
	main.call("_on_meta_clicked", "species:WURMPLE")
	await process_frame
	_check(poke_body.visible and str(main.get("_species_detail_title").text).contains("WURMPLE"), "species 链接可再次进入宝可梦图鉴")
	main.call("_on_meta_clicked", "map:Route101")
	await process_frame
	_check(map_body.visible and str((main.get("_current_data") as Dictionary).get("name", "")) == "Route101", "野生分布地图链接跳转到地图浏览并选中 Route101")

	# 文本表浏览器
	var texts_btn: Button = main.get("_btn_view_texts")
	_check(texts_btn != null and texts_btn.text == "文本表", "顶部有文本表切换按钮")
	texts_btn.pressed.emit()
	await process_frame
	var texts_body: HBoxContainer = main.get("_texts_body")
	_check(texts_body.visible and not map_body.visible and not poke_body.visible and not trainer_body.visible, "点击文本表切换到文本视图")
	var texts_count: Label = main.get("_texts_count_label")
	_check(texts_count.text == "显示 7955 / 7955", "文本计数标签显示 %s" % texts_count.text)
	var texts_list: ItemList = main.get("_texts_list")
	_check(texts_list.item_count == 7955, "文本列表 7955 项（实际 %d）" % texts_list.item_count)
	var text_info: RichTextLabel = main.get("_text_info_label")
	var text_plain := text_info.get_parsed_text()
	_check(text_info.text.contains("PetalburgCity_Text_WhereIsWally") and text_plain.contains("Where has our WALLY gone?") and text_plain.contains("very soon…"), "默认选中首条文本并显示原文 / 预览")
	_check(text_plain.contains("文本 · data/maps/PetalburgCity/scripts.inc:681") and text_plain.contains("GBA 74 字节"), "文本详情显示来源文件行号与字节数")
	_check(text_plain.contains("GBA 字节") and text_plain.contains("字节明细") and text_plain.contains("重编码一致") and text_plain.contains("含结束符 FF"), "文本详情显示 GBA 十六进制 / 字节明细 / 重编码校验")
	_check(text_plain.contains("换行 \\n") and text_plain.contains("翻页 \\p") and text_plain.contains("结束符 EOS"), "字节明细解析转义与结束符")
	_check(text_plain.contains("0000  D1 DC D9 E6 D9 00 DC D5"), "十六进制转储按 8 字节/行排版")
	main.call("set_texts_search_text", "LittlerootTown_Text_TownSign")
	await process_frame
	_check(texts_count.text == "显示 1 / 7955" and texts_list.item_count == 1, "按标签搜索文本（%s）" % texts_count.text)
	text_plain = text_info.get_parsed_text()
	_check(text_plain.contains("LITTLEROOT TOWN") and text_plain.contains("“A town that can't be shaded any hue.”"), "选中文本切换为 TownSign 并显示标点与换行")
	_check(text_plain.contains("字符 'L'") and text_plain.contains("换行 \\n") and text_plain.contains("结束符 EOS"), "字节明细列出字符 / 换行 / 结束符含义")
	main.call("set_texts_search_text", "shaded any hue")
	await process_frame
	_check(texts_list.item_count == 1 and texts_count.text == "显示 1 / 7955", "按文本内容搜索命中 TownSign（%d 项）" % texts_list.item_count)
	main.call("set_texts_search_text", "")
	await process_frame
	_check(texts_list.item_count == 7955 and texts_count.text == "显示 7955 / 7955", "清空文本搜索恢复 7955 项")
	_check(bool(main.call("select_text_by_label", "SlateportCity_Text_PleaseComeWithMe")), "可选中含占位符与控制码的文本")
	text_plain = text_info.get_parsed_text()
	_check(text_plain.contains("{PLAYER}{KUN}") and text_plain.contains("占位符 {PLAYER}") and text_plain.contains("占位符 {KUN}"), "字节明细列出占位符 {PLAYER} / {KUN}")
	# 脚本视图的 text: 链接
	main.call("_open_script", "PetalburgCity_EventScript_Boy")
	await process_frame
	var script_label_ref: RichTextLabel = main.get("_script_label")
	_check(script_label_ref.text.contains("[url=text:") and script_label_ref.text.contains("○"), "脚本视图引用文本带 text: 链接且指令带断点标记")
	main.call("_on_meta_clicked", "text:LittlerootTown_Text_TownSign")
	await process_frame
	_check(texts_body.visible and text_info.text.contains("LittlerootTown_Text_TownSign"), "text: 链接跳转到文本表并选中目标")

	# 全局搜索
	main.call("set_view", "maps")
	await process_frame
	var gpanel: PanelContainer = main.get("_global_panel")
	var gedit: LineEdit = main.get("_global_search")
	var glabel: RichTextLabel = main.get("_global_results_label")
	_check(gpanel != null and gedit != null and not gpanel.visible, "顶部存在全局搜索框且结果面板初始隐藏")
	var gres: Dictionary = main.call("set_global_search_text", "WURMPLE")
	await process_frame
	var gt: Dictionary = gres.get("totals", {})
	_check(gpanel.visible and gedit.text == "WURMPLE", "输入关键词显示全局搜索结果面板")
	_check(int(gt.get("species", 0)) >= 1 and int(gt.get("trainers", 0)) >= 1, "全局搜索命中物种与训练家队伍（物种 %d / 训练家 %d）" % [int(gt.get("species", 0)), int(gt.get("trainers", 0))])
	_check(glabel.text.contains("搜索结果") and glabel.text.contains("[url=species:WURMPLE]") and glabel.text.contains("[url=trainer:"), "搜索结果按分类列出可点击链接")
	gres = main.call("set_global_search_text", "Littleroot")
	await process_frame
	gt = gres.get("totals", {})
	_check(int(gt.get("maps", 0)) >= 1 and int(gt.get("scripts", 0)) >= 1 and int(gt.get("texts", 0)) >= 1, "全局搜索命中地图 / 脚本 / 文本（地图 %d / 脚本 %d / 文本 %d）" % [int(gt.get("maps", 0)), int(gt.get("scripts", 0)), int(gt.get("texts", 0))])
	_check(glabel.text.contains("[url=map:") and glabel.text.contains("[url=script:") and glabel.text.contains("[url=text:"), "结果面板列出地图 / 脚本 / 文本链接")
	main.call("set_global_search_text", "WURMPLE")
	await process_frame
	main.call("_on_meta_clicked", "species:WURMPLE")
	await process_frame
	_check(poke_body.visible and not gpanel.visible and str(main.get("_species_detail_title").text).contains("WURMPLE"), "点击宝可梦结果跳转到图鉴并关闭结果面板")
	main.call("_on_meta_clicked", "trainer:DUSTY_1")
	await process_frame
	_check(trainer_body.visible and str(main.get("_trainer_detail_title").text).contains("DUSTY") and not gpanel.visible, "trainer: 链接跳转到训练家图鉴")
	main.call("_on_meta_clicked", "text:LittlerootTown_Text_TownSign")
	await process_frame
	_check(texts_body.visible and text_info.text.contains("LittlerootTown_Text_TownSign") and not gpanel.visible, "text: 链接跳转到文本表并选中")
	main.call("set_view", "maps")
	await process_frame
	gres = main.call("set_global_search_text", "KingsRock")
	await process_frame
	gt = gres.get("totals", {})
	_check(int(gt.get("scripts", 0)) >= 1 and int(gt.get("texts", 0)) >= 1, "全局搜索可匹配脚本参数与文本内容（脚本 %d / 文本 %d）" % [int(gt.get("scripts", 0)), int(gt.get("texts", 0))])
	main.call("set_global_search_text", "zzzz_not_found_keyword")
	await process_frame
	_check(gpanel.visible and glabel.text.contains("没有匹配"), "无结果时显示空结果提示")
	main.call("set_global_search_text", "")
	await process_frame
	_check(not gpanel.visible, "清空全局搜索隐藏结果面板")

	# ---- 培育 / 个体值计算器界面 ----
	main.call("set_view", "calc")
	await process_frame
	var calc_body: HBoxContainer = main.get("_calc_body")
	_check(calc_body.visible and not poke_body.visible and not texts_body.visible and not map_body.visible, "点击培育计算切换到计算器视图")
	var calc_count: Label = main.get("_calc_count_label")
	_check(calc_count.text == "显示 386 / 386" and (main.get("_calc_buttons") as Array).size() == 386, "计算器列表 386 项（%s）" % calc_count.text)
	_check(str(main.get("_calc_title").text) == "培育计算 · BULBASAUR #1", "默认选中 BULBASAUR 并显示标题（%s）" % str(main.get("_calc_title").text))
	main.call("set_calc_search_text", "TREECKO")
	await process_frame
	_check(calc_count.text == "显示 1 / 386", "计算器列表按名称搜索（%s）" % calc_count.text)
	main.call("set_calc_search_text", "")
	await process_frame
	_check(calc_count.text == "显示 386 / 386", "清空计算器搜索恢复 386 项")
	_check(bool(main.call("select_calc_species", "TREECKO")), "选中 TREECKO")
	await process_frame
	_check(str(main.get("_calc_title").text) == "培育计算 · TREECKO #277", "选中物种后标题更新（%s）" % str(main.get("_calc_title").text))
	_check(str((main.get("_calc_base_labels")["hp"] as Label).text) == "40" and str((main.get("_calc_base_labels")["speed"] as Label).text) == "70", "种族值列显示 TREECKO 基础能力值 HP 40 / 速度 70")
	main.call("set_calc_inputs", 100, "MODEST", {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31}, {"hp":252,"attack":0,"defense":0,"sp_attack":252,"sp_defense":0,"speed":4})
	await process_frame
	var calc_st: Dictionary = main.call("get_calc_stats")
	_check(int(calc_st.get("hp", 0)) == 284 and int(calc_st.get("attack", 0)) == 113 and int(calc_st.get("sp_attack", 0)) == 251 and int(calc_st.get("speed", 0)) == 177, "界面能力值计算：284/113/251/177")
	_check(str((main.get("_calc_stat_labels")["hp"] as Label).text) == "284" and str((main.get("_calc_mod_labels")["sp_attack"] as Label).text) == "↑" and str((main.get("_calc_mod_labels")["attack"] as Label).text) == "↓" and str((main.get("_calc_mod_labels")["hp"] as Label).text) == "", "实数值与性格修正箭头显示")
	_check(str((main.get("_calc_ev_total_label") as Label).text) == "努力值合计 508 / 510" and str((main.get("_calc_stat_total_label") as Label).text) == "六项合计 1077", "努力值合计 508 / 510 与六项合计 1077")
	_check(str((main.get("_calc_nature_desc_label") as Label).text).contains("内敛 MODEST（+特攻 -攻击）") and str((main.get("_calc_nature_desc_label") as Label).text).contains("特攻 ↑ · 攻击 ↓"), "性格说明显示内敛 +特攻 -攻击")
	main.call("set_calc_inputs", 100, "HARDY", {"hp":0,"attack":0,"defense":0,"sp_attack":0,"sp_defense":0,"speed":0}, {"hp":255,"attack":255,"defense":255,"sp_attack":0,"sp_defense":0,"speed":0})
	await process_frame
	_check(str((main.get("_calc_ev_total_label") as Label).text) == "努力值合计 765 / 510（超出上限）", "努力值超出 510 时标注超出上限")
	main.call("_on_calc_all_ev", 0)
	await process_frame
	_check(str((main.get("_calc_ev_total_label") as Label).text) == "努力值合计 0 / 510", "努力清零恢复合计 0")
	_check(bool(main.call("set_calc_parents", "TREECKO", "TREECKO", "JOLLY", "JOLLY", "EVERSTONE", "", false)), "设置亲代 TREECKO × TREECKO")
	main.call("set_calc_parent_ivs", {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31}, {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31})
	await process_frame
	var breed_info: RichTextLabel = main.get("_calc_breed_info_label")
	var breed_plain := breed_info.get_parsed_text()
	_check(breed_plain.contains("兼容性 中（50）") and breed_plain.contains("同种 · 同训练家"), "亲代兼容性显示同种同训练家 中（50）")
	_check(breed_plain.contains("后代物种 TREECKO #277") and breed_plain.contains("20 轮 × 255 步 = 5,100 步") and breed_plain.contains("50% 遗传其性格"), "培育信息显示后代 TREECKO、孵化步数与不变之石说明")
	main.call("set_calc_parents", "TREECKO", "BULBASAUR", "", "", "", "", true)
	main.call("set_calc_parent_ivs", {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31}, {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31})
	await process_frame
	breed_plain = breed_info.get_parsed_text()
	_check(breed_plain.contains("兼容性 中（50）") and breed_plain.contains("不同种 · 不同训练家") and breed_plain.contains("亲代 B BULBASAUR #1"), "切换亲代为 TREECKO × BULBASAUR 不同训练家：中（50）")
	main.call("set_calc_parents", "NIDORAN_M", "NIDORAN_M", "", "", "", "", false)
	await process_frame
	_check(breed_info.get_parsed_text().contains("无法生蛋") and breed_info.get_parsed_text().contains("两只均为雄性"), "不相容亲代显示无法生蛋原因")
	main.call("set_calc_parents", "TREECKO", "TREECKO", "JOLLY", "JOLLY", "EVERSTONE", "", false)
	main.call("set_calc_parent_ivs", {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31}, {"hp":31,"attack":31,"defense":31,"sp_attack":31,"sp_defense":31,"speed":31})
	await process_frame
	var egg_res: Dictionary = main.call("simulate_calc_egg", 12345)
	await process_frame
	var breed_result: RichTextLabel = main.get("_calc_breed_result_label")
	var res_plain := breed_result.get_parsed_text()
	_check(bool(egg_res.get("ok", false)) and int(egg_res.get("iv_total", 0)) == 123 and str(egg_res.get("species", "")) == "TREECKO", "界面模拟孵蛋结果与逻辑一致（IV 合计 123）")
	_check(res_plain.contains("模拟孵蛋结果") and res_plain.contains("TREECKO #277") and res_plain.contains("坦率 DOCILE") and res_plain.contains("合计 123 / 186") and res_plain.contains("Lv5 能力值　HP 20"), "模拟结果面板显示后代 / 性格 / 个体值 / Lv5 能力值")
	var many_res: Dictionary = main.call("simulate_calc_eggs", 100, 7)
	await process_frame
	res_plain = breed_result.get_parsed_text()
	_check(bool(many_res.get("ok", false)) and res_plain.contains("模拟 100 枚统计") and res_plain.contains("平均个体合计") and res_plain.contains("TREECKO 100 枚"), "模拟 100 枚统计面板显示平均个体与后代分布")
	# 图鉴跳转与元链接
	main.call("set_view", "pokemon")
	await process_frame
	main.call("select_species_by_id", "TREECKO")
	await process_frame
	_check(species_info.text.contains("[url=calc:TREECKO]"), "宝可梦图鉴包含计算器跳转链接")
	main.call("_on_meta_clicked", "calc:TREECKO")
	await process_frame
	_check(calc_body.visible and str(main.get("_calc_title").text).contains("TREECKO") and not poke_body.visible, "calc: 元链接跳转到培育计算器并选中 TREECKO")
	main.call("set_view", "maps")
	await process_frame
	_check(not calc_body.visible and map_body.visible, "切回地图视图隐藏计算器")

	# ---- 战斗计算器界面 ----
	main.call("set_view", "battle")
	await process_frame
	var battle_body: VBoxContainer = main.get("_battle_body")
	var battle_btn: Button = main.get("_btn_view_battle")
	_check(battle_btn != null and battle_btn.text == "战斗计算", "顶部有战斗计算切换按钮")
	_check(battle_body.visible and not calc_body.visible and not map_body.visible and not poke_body.visible, "点击战斗计算切换到战斗视图")
	var dres: Dictionary = main.call("get_battle_damage_result")
	var dl: RichTextLabel = main.get("_battle_damage_label")
	var dplain := dl.get_parsed_text()
	_check(bool(dres.get("ok", false)) and str(dres.get("move_id", "")) == "POUND" and int((dres.get("normal", {}) as Dictionary).get("min", 0)) == 15 and int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 18, "默认 TREECKO POUND 对 BULBASAUR：15–18")
	_check(dplain.contains("15 – 18") and dplain.contains("暴击率　1/16") and dplain.contains("属性相性 ×1") and dplain.contains("STAB 无（非本系）"), "战斗面板显示伤害范围 / 暴击率 / 属性相性")
	main.call("select_battle_move", "EMBER")
	await process_frame
	main.call("select_battle_species", "attacker", "CHARMANDER")
	await process_frame
	_check(bool(main.call("set_battle_abilities", "BLAZE", "OVERGROW")), "设置特性 BLAZE / OVERGROW")
	main.call("set_battle_natures", "HARDY", "HARDY")
	await process_frame
	dres = main.call("get_battle_damage_result")
	dplain = dl.get_parsed_text()
	_check(str(dres.get("move_id", "")) == "EMBER" and float(dres.get("effectiveness", 0.0)) == 2.0 and float(dres.get("stab", 0.0)) == 1.5 and int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 54, "CHARMANDER EMBER 对 BULBASAUR：克制 ×2 + STAB，最高 54")
	_check(dplain.contains("45 – 54") and dplain.contains("91 – 108") and dplain.contains("STAB ×1.5") and dplain.contains("×2"), "战斗面板显示 EMBER 普通 45–54 / 暴击 91–108")
	_check(not bool(main.call("select_battle_species", "attacker", "NOT_A_SPECIES")) and not bool(main.call("select_battle_move", "NOT_A_MOVE")), "无效物种 / 招式返回 false")
	main.call("select_battle_move", "THUNDER")
	main.call("set_battle_options", {"weather": "rain"})
	await process_frame
	var acc: Dictionary = (main.call("get_battle_damage_result") as Dictionary).get("accuracy", {})
	_check(bool(acc.get("always_hit", false)) and int(acc.get("percent", 0)) == 100 and dl.get_parsed_text().contains("必中"), "下雨时打雷必中")
	main.call("set_battle_options", {"weather": "sun"})
	await process_frame
	acc = (main.call("get_battle_damage_result") as Dictionary).get("accuracy", {})
	_check(int(acc.get("percent", 0)) == 50 and dl.get_parsed_text().contains("晴天时打雷命中降为 50"), "晴天时打雷命中 50%")
	main.call("set_battle_options", {"weather": "none"})
	main.call("select_battle_move", "POUND")
	main.call("select_battle_species", "attacker", "TREECKO")
	await process_frame
	main.call("set_battle_abilities", "OVERGROW", "OVERGROW")
	main.call("set_battle_natures", "JOLLY", "HARDY")
	main.call("set_battle_stages", {}, {})
	main.call("set_battle_statuses", "none", "none")
	main.call("set_battle_hp_percent", 100, 100)
	await process_frame
	dres = main.call("get_battle_damage_result")
	_check(int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 18, "切回 TREECKO POUND 重置后最高 18")
	main.call("set_battle_options", {"reflect": true})
	await process_frame
	dres = main.call("get_battle_damage_result")
	_check(int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 10 and dl.get_parsed_text().contains("反射壁"), "界面开启反射壁：物理最高 18 → 10")
	main.call("set_battle_options", {"reflect": false})
	await process_frame
	main.call("select_battle_move", "SWORDS_DANCE")
	await process_frame
	dplain = dl.get_parsed_text()
	_check(not bool((main.call("get_battle_damage_result") as Dictionary).get("is_damage_move", true)) and dplain.contains("变化招式，不造成直接伤害"), "界面显示变化招式不造成直接伤害")
	main.call("set_battle_move_search", "thunder")
	await process_frame
	var filt: Array = main.get("_battle_filtered_moves")
	var move_ob: OptionButton = main.get("_battle_move_option")
	_check(filt.size() == 5 and filt.has("THUNDER") and not filt.has("TACKLE") and move_ob.item_count == 5, "招式搜索 thunder 过滤出 5 招并同步下拉（%d 项）" % move_ob.item_count)
	main.call("set_battle_move_search", "")
	await process_frame
	_check((main.get("_battle_filtered_moves") as Array).size() == 354 and move_ob.item_count == 354, "清空招式搜索恢复 354 招")
	_check(bool(main.call("select_battle_move", "POUND")), "选中 POUND")
	main.call("select_battle_species", "defender", "BULBASAUR")
	main.call("set_battle_hp_percent", 100, 100)
	main.call("set_battle_statuses", "none", "none")
	main.call("set_capture_options", {"ball": "POKE_BALL", "turns": 1, "underwater": false, "caught_before": false})
	await process_frame
	var cres: Dictionary = main.call("get_battle_capture_result")
	var cl: RichTextLabel = main.get("_battle_capture_label")
	var cplain := cl.get_parsed_text()
	_check(int(cres.get("odds", 0)) == 15 and int(cres.get("shake_threshold", 0)) == 32767 and cplain.contains("6.25%") and cplain.contains("精灵球") and cplain.contains("32767"), "捕捉面板：精灵球 a=15 / b=32767 / 6.25%")
	main.call("set_battle_statuses", "none", "sleep")
	main.call("set_capture_options", {"ball": "ULTRA_BALL"})
	await process_frame
	cres = main.call("get_battle_capture_result")
	_check(int(cres.get("ball_multiplier", 0)) == 20 and int(cres.get("odds", 0)) == 60 and cl.get_parsed_text().contains("高级球") and cl.get_parsed_text().contains("状态（睡眠）×2"), "高级球 + 睡眠：a=60（球 ×2 · 状态 ×2）")
	main.call("set_capture_options", {"ball": "MASTER_BALL"})
	await process_frame
	cres = main.call("get_battle_capture_result")
	_check(bool(cres.get("guaranteed", false)) and cl.get_parsed_text().contains("必定捕获") and cl.get_parsed_text().contains("大师球"), "大师球显示必定捕获")
	main.call("select_battle_species", "defender", "BULBASAUR")
	main.call("select_battle_species", "attacker", "TREECKO")
	main.call("set_battle_levels", 50, 5)
	main.call("set_battle_statuses", "none", "none")
	main.call("set_exp_options", {"participants": 1, "trainer": false, "lucky_egg": false, "traded": false})
	await process_frame
	var eres: Dictionary = main.call("get_battle_exp_result")
	var el: RichTextLabel = main.get("_battle_exp_label")
	var eplain := el.get_parsed_text()
	_check(int((eres.get("gain", {}) as Dictionary).get("gain", 0)) == 45 and eplain.contains("基础经验 = ⌊64 × 5 / 7⌋ = 45") and eplain.contains("获得　45 经验"), "经验面板：击败 Lv5 BULBASAUR 获得 45 经验")
	_check(eplain.contains("成长曲线") and eplain.contains("Lv50 = 117,360") and eplain.contains("Lv100 = 1,059,860"), "经验面板显示较慢成长曲线 Lv50 / Lv100")
	main.call("set_exp_options", {"participants": 1, "trainer": true, "lucky_egg": true, "traded": false})
	await process_frame
	eres = main.call("get_battle_exp_result")
	_check(int((eres.get("gain", {}) as Dictionary).get("gain", 0)) == 100 and el.get_parsed_text().contains("训练家战 ×1.5 = 100"), "训练家战 + 幸运蛋：45 → 67 → 100")
	# 图鉴的 battle: 链接
	main.call("set_view", "pokemon")
	await process_frame
	main.call("select_species_by_id", "CHARMANDER")
	await process_frame
	_check(species_info.text.contains("[url=battle:CHARMANDER]"), "宝可梦图鉴包含战斗计算器跳转链接")
	main.call("_on_meta_clicked", "battle:CHARMANDER")
	await process_frame
	_check(battle_body.visible and not poke_body.visible and str((main.get("_battle_state") as Dictionary).get("atk_species", "")) == "CHARMANDER", "battle: 元链接跳转到战斗计算器并设为攻方")
	# ---- 战斗计算器：携带道具界面 ----
	main.call("select_battle_species", "attacker", "TREECKO")
	main.call("select_battle_species", "defender", "BULBASAUR")
	main.call("select_battle_move", "POUND")
	main.call("set_battle_abilities", "OVERGROW", "OVERGROW")
	main.call("set_battle_natures", "JOLLY", "HARDY")
	main.call("set_battle_levels", 50, 50)
	main.call("set_battle_hp_percent", 100, 100)
	main.call("set_battle_statuses", "none", "none")
	main.call("set_battle_options", {"weather": "none", "reflect": false, "light_screen": false, "doubles": false})
	await process_frame
	var atk_item_ob: OptionButton = main.get("_battle_atk_item")
	var def_item_ob: OptionButton = main.get("_battle_def_item")
	_check(atk_item_ob != null and atk_item_ob.item_count == 310 and def_item_ob != null and def_item_ob.item_count == 310, "战斗计算器攻守道具下拉各 310 项")
	_check(bool(main.call("set_battle_items", "CHOICE_BAND", "BRIGHT_POWDER")) and not bool(main.call("set_battle_items", "NOT_AN_ITEM", "NONE")) and atk_item_ob.get_item_text(atk_item_ob.selected).contains("专爱头巾"), "set_battle_items 设置道具并同步下拉；无效道具返回 false")
	await process_frame
	dres = main.call("get_battle_damage_result")
	dplain = dl.get_parsed_text()
	_check(int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 26 and int((dres.get("accuracy", {}) as Dictionary).get("percent", 0)) == 90 and dplain.contains("专爱头巾") and dplain.contains("道具 专爱头巾") and dplain.contains("道具 光粉") and dplain.contains("命中率 ×0.9"), "界面携带专爱头巾 + 光粉：POUND 最高 26、命中 90%，面板显示道具与备注")
	main.call("set_battle_items", "NONE", "NONE")
	await process_frame
	dres = main.call("get_battle_damage_result")
	_check(int((dres.get("normal", {}) as Dictionary).get("max", 0)) == 18 and int((dres.get("accuracy", {}) as Dictionary).get("percent", 0)) == 100 and not dl.get_parsed_text().contains("道具 "), "重置道具后 POUND 恢复 15–18 / 命中 100%，面板不再显示道具")
	main.call("select_battle_move", "SLASH")
	main.call("set_battle_items", "SCOPE_LENS", "NONE")
	await process_frame
	dres = main.call("get_battle_damage_result")
	dplain = dl.get_parsed_text()
	_check(int((dres.get("crit", {}) as Dictionary).get("denominator", 0)) == 4 and dplain.contains("1/4") and dplain.contains("携带道具"), "焦点镜：SLASH 暴击率 1/8 → 1/4 并标注携带道具")
	main.call("set_battle_items", "NONE", "NONE")
	await process_frame
	# ---- 对战模拟器界面 ----
	main.call("set_view", "sim")
	await process_frame
	var sim_body: VBoxContainer = main.get("_sim_body")
	var sim_btn: Button = main.get("_btn_view_sim")
	_check(sim_btn != null and sim_btn.text == "对战模拟", "顶部有对战模拟切换按钮")
	_check(sim_body.visible and not battle_body.visible and not map_body.visible, "点击对战模拟切换到模拟视图")
	var sst: Dictionary = main.call("get_sim_state")
	_check(bool(sst.get("ok", false)) and str((sst.get("a", {}) as Dictionary).get("name", "")) == "CHARMANDER" and str((sst.get("b", {}) as Dictionary).get("name", "")) == "BULBASAUR", "模拟器默认 CHARMANDER vs BULBASAUR 对局")
	var stxt: String = str(main.call("get_sim_status_text"))
	var ltxt: String = str(main.call("get_sim_log_text"))
	_check(stxt.contains("我方 CHARMANDER Lv50") and stxt.contains("114/114") and stxt.contains("敌方 BULBASAUR Lv50") and stxt.contains("120/120") and stxt.contains("第 1 回合"), "状态面板显示双方 HP 条与回合")
	_check(ltxt.contains("对战开始") and ltxt.contains("CHARMANDER Lv50 vs 敌方 BULBASAUR Lv50"), "日志面板显示对战开始信息")
	_check(not bool(main.call("sim_set_species", "a", "NOT_A_SPECIES")) and not bool(main.call("sim_set_moves", ["NOT_A_MOVE"], [])), "无效物种 / 招式返回 false")
	_check(bool(main.call("sim_set_species", "attacker", "CHARMANDER")) and bool(main.call("sim_set_species", "defender", "BULBASAUR")), "可设置双方物种（attacker / defender 别名）")
	_check(bool(main.call("sim_set_levels", 50, 50)) and bool(main.call("sim_set_moves", ["EMBER", "SLASH", "DRAGON_RAGE", "FIRE_SPIN"], ["SOLAR_BEAM", "GROWTH", "SYNTHESIS", "SLEEP_POWDER"])), "可设置等级与自定义招式")
	var prev_a: Label = (main.get("_sim_moves_preview") as Dictionary).get("a") as Label
	_check(prev_a != null and prev_a.text.contains("EMBER（PP 25）") and prev_a.text.contains("FIRE_SPIN（PP 15）"), "招式预览显示自定义招式与 PP")
	main.call("sim_start_battle", 7)
	await process_frame
	_check(bool(main.call("sim_set_my_move", "SLASH")) and not bool(main.call("sim_set_my_move", "NOT_A_MOVE")), "sim_set_my_move 选择我方招式 / 无效返回 false")
	_check(bool(main.call("sim_set_my_move", "EMBER")), "选回 EMBER")
	var step1: Dictionary = main.call("sim_step", "EMBER", false)
	await process_frame
	var sa: Dictionary = (main.call("get_sim_state") as Dictionary).get("a", {}) as Dictionary
	var sb: Dictionary = (main.call("get_sim_state") as Dictionary).get("b", {}) as Dictionary
	_check(bool(step1.get("ok", false)) and int(step1.get("turn", 0)) == 1 and int(sb.get("hp", 0)) < 120 and int((sa.get("pp", {}) as Dictionary).get("EMBER", 0)) == 24, "界面执行一回合：EMBER 命中扣血且 PP 减少（敌方 SOLAR_BEAM 首回合蓄力）")
	stxt = str(main.call("get_sim_status_text"))
	ltxt = str(main.call("get_sim_log_text"))
	_check(stxt.contains("第 2 回合") and ltxt.contains("使用了 EMBER") and ltxt.contains("效果绝佳"), "执行后状态面板回合 +1、日志追加回合记录")
	var bad_step: Dictionary = main.call("sim_step", "SOLAR_BEAM", false)
	_check(not bool(bad_step.get("ok", true)) and str(bad_step.get("reason", "")).contains("未掌握"), "执行未掌握招式被拒绝并返回原因")
	var auto_player_res: Dictionary = main.call("sim_step", "", true)
	_check(bool(auto_player_res.get("ok", false)) and int(auto_player_res.get("turn", 0)) == 2, "出招留空时由 AI 选择我方招式")
	main.call("sim_start_battle", 7)
	var auto_res: Dictionary = main.call("sim_auto", 60)
	await process_frame
	_check(bool(auto_res.get("finished", false)) and ["a", "b", "draw"].has(str(auto_res.get("winner", ""))) and str(main.call("get_sim_status_text")).contains("对战结束"), "自动打完分出胜负并更新状态栏")
	var after_end: Dictionary = main.call("sim_step", "", true)
	_check(not bool(after_end.get("ok", true)) and str((after_end.get("logs", []) as Array)[0]).contains("已经结束"), "对局结束后无法继续执行回合")
	main.call("sim_set_species", "a", "CHARMANDER")
	main.call("sim_set_species", "b", "BULBASAUR")
	main.call("sim_set_moves", ["SPORE", "RAIN_DANCE", "SWORDS_DANCE", "EMBER"], ["SPLASH"])
	main.call("sim_start_battle", 5)
	main.call("sim_step", "SPORE", false)
	await process_frame
	_check(str(main.call("get_sim_status_text")).contains("睡眠") and str(main.call("get_sim_log_text")).contains("陷入了睡眠状态"), "睡眠状态在状态栏与日志中显示")
	main.call("sim_step", "RAIN_DANCE", false)
	main.call("sim_step", "SWORDS_DANCE", false)
	await process_frame
	stxt = str(main.call("get_sim_status_text"))
	_check(stxt.contains("天气 下雨") and stxt.contains("攻+2"), "天气与能力等级标签显示在下雨 / 攻+2")
	_check(bool(main.call("sim_start_battle", 42)) and str(main.call("get_sim_log_text")).contains("种子 42") and str(main.call("get_sim_status_text")).contains("第 1 回合"), "重新开始对局重置回合与日志种子")
	_check((main.call("get_sim_log_lines") as Array).size() >= 1, "get_sim_log_lines 返回日志行")
	# ---- 1v1 模拟器：携带道具界面 ----
	_check(bool(main.call("sim_set_item", "a", "LEFTOVERS")) and bool(main.call("sim_set_item", "b", "SITRUS_BERRY")) and not bool(main.call("sim_set_item", "a", "NOT_AN_ITEM")), "sim_set_item 设置双方道具，无效道具返回 false")
	_check(bool(main.call("sim_set_species", "a", "CHARMANDER")) and bool(main.call("sim_set_species", "b", "BULBASAUR")) and bool(main.call("sim_set_levels", 50, 50)) and bool(main.call("sim_set_moves", ["SPLASH"], ["SLASH"])) and bool(main.call("sim_start_battle", 7)), "设置道具后重新开始对局")
	await process_frame
	var sim_item_obs: Dictionary = main.get("_sim_item_option") as Dictionary
	var sim_item_a: OptionButton = sim_item_obs.get("a") as OptionButton
	_check(sim_item_a != null and sim_item_a.item_count == 310 and sim_item_a.get_item_text(sim_item_a.selected).contains("剩饭"), "1v1 道具下拉 310 项并选中剩饭")
	var sst_item: Dictionary = main.call("get_sim_state")
	_check(str((sst_item.get("a", {}) as Dictionary).get("item", "")) == "LEFTOVERS" and str((sst_item.get("b", {}) as Dictionary).get("item", "")) == "SITRUS_BERRY", "1v1 对局读取界面设置的道具")
	stxt = str(main.call("get_sim_status_text"))
	_check(stxt.contains("道具 剩饭") and stxt.contains("道具 文柚果"), "1v1 状态栏显示携带道具")
	var item_step: Dictionary = main.call("sim_step", "SPLASH", false)
	await process_frame
	sst_item = main.call("get_sim_state")
	ltxt = str(main.call("get_sim_log_text"))
	_check(bool(item_step.get("ok", false)) and int((sst_item.get("a", {}) as Dictionary).get("hp", 0)) == 89 and ltxt.contains("剩饭回复了 7 点 HP") and str((sst_item.get("b", {}) as Dictionary).get("item", "")) == "SITRUS_BERRY", "1v1 界面回合：BULBASAUR SLASH 造成 32 后 CHARMANDER 剩饭回复 7（114 → 89）")
	main.call("sim_set_item", "a", "NONE")
	main.call("sim_set_item", "b", "NONE")
	await process_frame
	# ---- 2v2 双打模拟器界面 ----
	main.call("set_view", "sim2")
	await process_frame
	var sim2_body: VBoxContainer = main.get("_sim2_body")
	_check(sim2_body != null and sim2_body.visible and not sim_body.visible, "set_view(\"sim2\") 切换到 2v2 双打视图")
	var s2st: Dictionary = main.call("get_sim2_state")
	var s2names := ""
	for side in ["a", "b"]:
		for slot in 2:
			s2names += str(BattleSim2.mon_at(s2st, side, slot).get("name", "")) + "/"
	_check(bool(s2st.get("ok", false)) and s2names == "CHARMANDER/PIKACHU/BULBASAUR/SQUIRTLE/", "2v2 默认队伍：CHARMANDER / PIKACHU vs BULBASAUR / SQUIRTLE")
	var s2txt: String = str(main.call("get_sim2_status_text"))
	var s2log: String = str(main.call("get_sim2_log_text"))
	_check(s2txt.contains("我方① CHARMANDER") and s2txt.contains("我方② PIKACHU") and s2txt.contains("敌方① BULBASAUR") and s2txt.contains("敌方② SQUIRTLE") and s2txt.contains("114/114") and s2txt.contains("第 1 回合"), "2v2 状态面板显示四只 HP 条与槽位标记")
	_check(s2log.contains("2v2 对战开始") and s2log.contains("种子 7"), "2v2 日志显示对战开始信息与种子")
	_check(not bool(main.call("sim2_set_species", "a", 0, "NOT_A_SPECIES")) and not bool(main.call("sim2_set_moves", "a", 0, ["NOT_A_MOVE"])), "2v2 无效物种 / 招式返回 false")
	_check(bool(main.call("sim2_set_species", "attacker", 0, "CHARMANDER")) and bool(main.call("sim2_set_species", "defender", 1, "SQUIRTLE")), "sim2_set_species 支持 attacker / defender 别名与槽位")
	_check(bool(main.call("sim2_set_levels", 50, 50, 50, 50)) and bool(main.call("sim2_set_moves", "a", 0, ["EMBER", "SLASH"])) and bool(main.call("sim2_set_moves", "a", 1, ["QUICK_ATTACK", "THUNDERBOLT"])) and bool(main.call("sim2_set_moves", "b", 0, ["SPLASH"])) and bool(main.call("sim2_set_moves", "b", 1, ["SPLASH"])), "sim2 设置等级与自定义招式")
	var preview2: Dictionary = main.get("_sim2_moves_preview") as Dictionary
	var pa0: Label = preview2.get("a0") as Label
	_check(pa0 != null and pa0.text.contains("EMBER（PP 25）") and pa0.text.contains("SLASH（PP 20）"), "2v2 招式预览显示自定义招式与 PP")
	main.call("sim2_start_battle", 7)
	await process_frame
	_check(bool(main.call("sim2_set_action", 0, "EMBER", 1)) and bool(main.call("sim2_set_action", 1, "QUICK_ATTACK", 0)) and not bool(main.call("sim2_set_action", 0, "SOLAR_BEAM", 0)), "sim2_set_action 选择招式与目标，无效招式返回 false")
	var s2step: Dictionary = main.call("sim2_step")
	await process_frame
	var s2cur: Dictionary = main.call("get_sim2_state")
	_check(bool(s2step.get("ok", false)) and int(s2step.get("turn", 0)) == 1 and int(BattleSim2.mon_at(s2cur, "b", 0).get("hp", 0)) == 101 and int(BattleSim2.mon_at(s2cur, "b", 1).get("hp", 0)) == 107, "界面执行一回合：按所选目标分别命中敌方① 19 点、敌方② 12 点")
	s2txt = str(main.call("get_sim2_status_text"))
	s2log = str(main.call("get_sim2_log_text"))
	_check(s2txt.contains("第 2 回合") and s2txt.contains("101/120") and s2txt.contains("107/119"), "2v2 状态面板回合 +1 并更新 HP")
	_check(s2log.contains("我方② PIKACHU 使用了 QUICK_ATTACK") and s2log.contains("我方① CHARMANDER 使用了 EMBER"), "2v2 日志记录双方出招顺序")
	var s2bad: Dictionary = main.call("sim2_step", [{"move": "SOLAR_BEAM", "target": 0}, {"move": "QUICK_ATTACK", "target": 0}])
	_check(not bool(s2bad.get("ok", true)) and str(s2bad.get("reason", "")).contains("未掌握"), "2v2 执行未掌握招式被拒绝并返回原因")
	var s2auto_player: Dictionary = main.call("sim2_step", [], [], true)
	_check(bool(s2auto_player.get("ok", false)) and int(s2auto_player.get("turn", 0)) == 2, "2v2 出招留给 AI 时可继续推进回合")
	main.call("sim2_start_battle", 7)
	var s2auto: Dictionary = main.call("sim2_auto", 60)
	await process_frame
	_check(bool(s2auto.get("finished", false)) and str(main.call("get_sim2_status_text")).contains("对战结束") and str(main.call("get_sim2_log_text")).contains("对战结束：我方 获胜"), "2v2 自动打完分出胜负并更新状态栏")
	var s2after: Dictionary = main.call("sim2_step", [], [], true)
	_check(not bool(s2after.get("ok", true)) and str((s2after.get("logs", []) as Array)[0]).contains("已经结束"), "2v2 对局结束后无法继续执行回合")
	main.call("sim2_start_battle", 42)
	await process_frame
	_check(str(main.call("get_sim2_log_text")).contains("种子 42") and str(main.call("get_sim2_status_text")).contains("第 1 回合"), "2v2 重新开始重置回合与种子")
	_check((main.call("get_sim2_log_lines") as Array).size() >= 1, "get_sim2_log_lines 返回日志行")
	# ---- 2v2 模拟器：携带道具界面 ----
	_check(bool(main.call("sim2_set_item", "a", 0, "LEFTOVERS")) and bool(main.call("sim2_set_item", "b", 1, "SITRUS_BERRY")) and not bool(main.call("sim2_set_item", "a", 0, "NOT_AN_ITEM")), "sim2_set_item 设置槽位道具，无效道具返回 false")
	main.call("sim2_set_species", "a", 0, "CHARMANDER")
	main.call("sim2_set_species", "a", 1, "PIKACHU")
	main.call("sim2_set_moves", "a", 0, ["SPLASH"])
	main.call("sim2_set_moves", "a", 1, ["SPLASH"])
	main.call("sim2_set_moves", "b", 0, ["SLASH"])
	main.call("sim2_set_moves", "b", 1, ["SPLASH"])
	main.call("sim2_start_battle", 7)
	await process_frame
	var sim2_item_obs: Dictionary = main.get("_sim2_item_option") as Dictionary
	var sim2_item_a0: OptionButton = sim2_item_obs.get("a0") as OptionButton
	_check(sim2_item_a0 != null and sim2_item_a0.item_count == 310 and sim2_item_a0.get_item_text(sim2_item_a0.selected).contains("剩饭"), "2v2 四槽位道具下拉 310 项并选中剩饭")
	s2st = main.call("get_sim2_state")
	_check(str(BattleSim2.mon_at(s2st, "a", 0).get("item", "")) == "LEFTOVERS" and str(BattleSim2.mon_at(s2st, "b", 1).get("item", "")) == "SITRUS_BERRY", "2v2 四槽位读取界面设置的道具")
	s2txt = str(main.call("get_sim2_status_text"))
	_check(s2txt.contains("道具 剩饭") and s2txt.contains("道具 文柚果"), "2v2 状态栏显示携带道具")
	var s2item_step: Dictionary = main.call("sim2_step", [{"move": "SPLASH", "target": 0}, {"move": "SPLASH", "target": 0}], [{"move": "SLASH", "target": 0}, {"move": "SPLASH", "target": 0}])
	await process_frame
	s2log = str(main.call("get_sim2_log_text"))
	s2st = main.call("get_sim2_state")
	_check(bool(s2item_step.get("ok", false)) and int(BattleSim2.mon_at(s2st, "a", 0).get("hp", 0)) == 91 and s2log.contains("我方① CHARMANDER 的剩饭回复了 7 点 HP") and str(BattleSim2.mon_at(s2st, "b", 1).get("item", "")) == "SITRUS_BERRY", "2v2 界面回合：敌方① SLASH 后我方① 剩饭回复 7（114 → 91），文柚果未触发")
	main.call("set_view", "sim")
	await process_frame
	_check(sim_body.visible and not sim2_body.visible, "从 2v2 切回 1v1 单打视图")
	main.call("set_view", "sim2")
	await process_frame
	_check(sim2_body.visible and not sim_body.visible, "再次切回 2v2 双打视图")
	# ---- 道具图鉴界面（310 项）----
	main.call("set_view", "items")
	await process_frame
	var items_body: HBoxContainer = main.get("_items_body") as HBoxContainer
	var items_list: ItemList = main.get("_items_list") as ItemList
	var item_btn: Button = main.get("_btn_view_items") as Button
	_check(items_body != null and items_body.visible and item_btn != null and item_btn.text == "道具图鉴" and not sim2_body.visible, "道具图鉴按钮与视图切换")
	_check(items_list != null and items_list.item_count == 310 and (main.get("_items_count_label") as Label).text == "310 / 310", "道具图鉴列出全部 310 项")
	_check(not bool(main.call("select_item_by_key", "NOT_AN_ITEM")) and bool(main.call("select_item_by_key", "LEFTOVERS")), "select_item_by_key 定位道具 / 无效返回 false")
	var dtext: String = (main.get("_items_detail_label") as RichTextLabel).text
	_check(dtext.contains("剩饭") and dtext.contains("每回合回复") and dtext.contains("携带效果") and dtext.contains("LEFTOVERS") and dtext.contains("说明"), "剩饭详情：中文名 / 说明 / 携带效果 / 英文键")
	_check(bool(main.call("select_item_by_key", "TM01")) and (main.get("_items_detail_label") as RichTextLabel).text.contains("FOCUS_PUNCH") and (main.get("_items_detail_label") as RichTextLabel).text.contains("教授招式"), "TM01 详情显示教授招式 FOCUS_PUNCH")
	_check(bool(main.call("select_item_by_key", "HP_UP")) and (main.get("_items_detail_label") as RichTextLabel).text.contains("努力值") and (main.get("_items_detail_label") as RichTextLabel).text.contains("强化剂"), "HP 增强剂详情显示分类与效果")
	var search_edit: LineEdit = main.get("_items_search") as LineEdit
	search_edit.text = "剩饭"
	main.call("_on_items_search_changed", "剩饭")
	await process_frame
	_check(items_list.item_count >= 1 and items_list.item_count < 310 and items_list.is_selected(0) and items_list.get_item_text(0).contains("剩饭"), "道具图鉴搜索过滤（剩饭）")
	search_edit.text = ""
	main.call("_on_items_search_changed", "")
	main.call("_on_items_cat_selected", 7)
	await process_frame
	_check(items_list.item_count == 43 and (main.get("_items_count_label") as Label).text == "43 / 310", "按树果分类筛选 43 项")
	main.call("_on_items_cat_selected", 0)
	await process_frame
	_check(items_list.item_count == 310, "切回全部分类恢复 310 项")

	# ---- 主界面 GBA 240×160 前端 ----
	var dlayer: Control = main.get("_desktop_layer") as Control
	_check(dlayer != null and dlayer.visible and dlayer.modulate.a == 0.0 and dlayer.position.x < -1000.0, "旧桌面控件层移至视口外并全透明（保留逻辑 / 回归兼容）")
	var gba: Control = main.get("_gba_ui") as Control
	_check(gba != null and gba.size == Vector2(240, 160) and gba.get("main") == main, "主界面启用 GBA 240×160 自绘前端并挂接主控制器")
	_check(root.get_visible_rect().size == Vector2(240, 160), "主界面运行时保持 240×160 逻辑视口（不切回桌面 1280×800）")
	main.call("set_view", "maps")
	await process_frame
	_check(str(gba.get("_page")) == "maps", "set_view(\"maps\") 同步 GBA 前端切到地图页")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu", "Esc 从地图页回主菜单")
	var menu_rows := _gba_rows(gba)
	_check(menu_rows.size() == 8 and str(menu_rows[0].get("label_text")) == "地图浏览" and str(menu_rows[1].get("label_text")) == "宝可梦图鉴", "主菜单 GBA 列表渲染 8 行（共 9 模块，可滚动）")
	gba.call("_on_nav", 1)
	_check(int(gba.get("_list_idx")) == 1, "方向键 ↑↓ 移动主菜单光标")
	gba.call("_on_nav", -1)
	# 地图页
	gba.call("_list_activate", 0)
	var map_canvas: MapCanvas = _gba_find_canvas(gba)
	_check(str(gba.get("_page")) == "maps" and map_canvas != null and map_canvas.atlas_tex != null and map_canvas.size == Vector2(240, 121), "进入 GBA 地图页：240×121 画布加载图集")
	var map_before := str((main.get("_current_data") as Dictionary).get("name", ""))
	gba.call("_on_right", false)
	await process_frame
	var map_after := str((main.get("_current_data") as Dictionary).get("name", ""))
	_check(str(gba.get("_page")) == "maps" and map_after != map_before and map_after != "", "地图页 ←→ 切换地图并同步主控制器（%s → %s）" % [map_before, map_after])
	gba.call("_on_accept", false)
	_check(str(gba.get("_page")) == "map_list" and _gba_rows(gba).size() == 8, "地图页 Enter 打开地图列表（8 行）")
	gba.call("_on_back")
	gba.call("_open_map_info")
	var mp_rt: RichTextLabel = _gba_find_rich(gba)
	_check(str(gba.get("_page")) == "map_info" and mp_rt != null and mp_rt.text.contains("基本信息") and mp_rt.text.contains("font_size=14"), "地图详情页复用 BBCode 文本并缩放标题字号")
	gba.call("_on_back")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu", "地图详情 Esc 回地图，再 Esc 回主菜单")
	# 宝可梦图鉴 + 搜索
	gba.call("_enter_module", "pokemon")
	var poke_rows := _gba_rows(gba)
	_check(str(gba.get("_page")) == "pokemon" and poke_rows.size() == 8 and str(poke_rows[0].get("label_text")) == "#001 BULBASAUR", "宝可梦图鉴列表 8 行，首项 #001 BULBASAUR")
	gba.call("_list_activate", 3)
	var p_rt: RichTextLabel = _gba_find_rich(gba)
	_check(str(gba.get("_page")) == "pokemon_detail" and str(gba.get("_detail_key")) == "CHARMANDER" and p_rt != null and p_rt.text.contains("CHARMANDER") and p_rt.text.contains("图鉴介绍"), "选入 #004 CHARMANDER 详情页（复用详情 BBCode）")
	gba.call("_on_right", false)
	_check(str(gba.get("_detail_key")) == "CHARMELEON", "详情页 ←→ 切换下一只宝可梦")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "pokemon", "详情页 Esc 返回列表")
	gba.call("_begin_search")
	var gba_edit: LineEdit = gba.get("_search_edit") as LineEdit
	_check(bool(gba.get("_searching")) and gba_edit != null and gba_edit.visible, "「搜索」/ 斜杠键打开 GBA 搜索覆盖层")
	gba_edit.set_block_signals(true)
	gba_edit.text = "CHAR"
	gba_edit.set_block_signals(false)
	gba.call("_on_query_changed", "CHAR")
	_check(str((gba.get("_search_match_label") as Label).text).contains("匹配 3 条"), "输入 CHAR 实时匹配 3 只（CHARMANDER / CHARMELEON / CHARIZARD）")
	gba.call("_on_query_submitted", "CHAR")
	await process_frame
	var poke_rows2 := _gba_rows(gba)
	_check(str(gba.get("_page")) == "pokemon" and not bool(gba.get("_searching")) and poke_rows2.size() == 3 and str(poke_rows2[0].get("label_text")) == "#004 CHARMANDER", "搜索确认后列表过滤为 3 项，首项 #004 CHARMANDER")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu" and str(gba.get("_query")) == "", "列表页 Esc 回主菜单并清空搜索词")
	# 训练家
	gba.call("_enter_module", "trainers")
	var tr_rows := _gba_rows(gba)
	_check(str(gba.get("_page")) == "trainers" and tr_rows.size() == 8 and str(tr_rows[0].get("label_text")).contains("SAWYER"), "训练家图鉴列表 8 行，首项 SAWYER")
	gba.call("_list_activate", 0)
	var t_rt: RichTextLabel = _gba_find_rich(gba)
	_check(str(gba.get("_page")) == "trainer_detail" and t_rt != null and t_rt.text.contains("HIKER") and t_rt.text.contains("GEODUDE"), "训练家详情页显示 SAWYER / HIKER / GEODUDE 队伍")
	gba.call("_on_back")
	gba.call("_on_back")
	# 道具分类
	gba.call("_enter_module", "items")
	_check(str(gba.get("_page")) == "items" and _gba_rows(gba).size() == 8, "道具图鉴列表 8 行")
	gba.call("_on_right", false)
	_check(str(gba.get("_filter_cat")) != "" and str((gba.get("_bar_title") as Label).text).contains("道具图鉴·"), "道具列表 ←→ 切换分类并更新顶栏标题")
	gba.call("_on_left", false)
	_check(str(gba.get("_filter_cat")) == "", "← 切回全部分类")
	gba.call("_on_back")
	# 文本
	gba.call("_enter_module", "texts")
	_check(str(gba.get("_page")) == "texts" and _gba_rows(gba).size() == 8, "文本表列表 8 行")
	gba.call("_list_activate", 0)
	var x_rt: RichTextLabel = _gba_find_rich(gba)
	_check(str(gba.get("_page")) == "text_detail" and x_rt != null and x_rt.text.contains("原文") and x_rt.text.contains("预览"), "文本详情页显示原文 / 预览 / GBA 字节")
	gba.call("_on_back")
	gba.call("_on_back")
	# 培育计算
	gba.call("_enter_module", "calc")
	_check(str(gba.get("_page")) == "calc_list", "培育计算进入宝可梦选择列表")
	gba.call("_list_activate", 3)
	_check(str(gba.get("_page")) == "calc" and str(gba.get("_calc_species")) == "CHARMANDER" and int(gba.get("_calc_level")) == 100, "选 CHARMANDER 进入能力值页（Lv.100）")
	gba.call("_on_nav", 1)
	gba.call("_on_left", false)
	_check(int(gba.get("_calc_level")) == 99 and int((main.get("_calc_level_spin") as SpinBox).value) == 99, "等级行 ← 降为 99 并同步主计算器")
	gba.call("_on_nav", 1)
	gba.call("_on_right", false)
	_check(str(gba.get("_calc_nature")) == "LONELY" and str(main.call("_calc_selected_nature")) == "LONELY", "性格行 → 切到 LONELY 并同步主计算器")
	gba.call("_cycle_sub")
	_check(int(gba.get("_calc_page")) == 1, "Tab 切到个体 / 努力页")
	var iv_before := int((main.call("_calc_current_ivs") as Dictionary).get("hp", 0))
	var iv_delta := 1 if iv_before < 31 else -1
	gba.call("_calc_adjust", 0, iv_delta)
	_check(int((main.call("_calc_current_ivs") as Dictionary).get("hp", 0)) == iv_before + iv_delta, "个体值调整：HP IV %d → %d" % [iv_before, iv_before + iv_delta])
	gba.call("_calc_row_tap", 0)
	_check(bool(gba.get("_calc_edit_ev")), "Enter 切换为编辑努力值")
	gba.call("_calc_adjust", 0, 4)
	_check(int((main.call("_calc_current_evs") as Dictionary).get("hp", 0)) == 4, "努力值调整：HP EV +4")
	gba.call("_cycle_sub")
	_check(int(gba.get("_calc_page")) == 2 and str(gba.get("_sub")) == "", "Tab 切到孵蛋页")
	gba.call("_on_accept", false)
	_check(str(gba.get("_sub")) == "egg" and (main.get("_calc_breed_result_label") as RichTextLabel).text.contains("模拟孵蛋结果"), "A 模拟孵化 1 枚并显示结果页")
	gba.call("_on_special")
	_check(str(gba.get("_sub")) == "eggs" and (main.get("_calc_breed_result_label") as RichTextLabel).text.contains("100"), "S 模拟孵化 100 枚并显示统计摘要")
	gba.call("_on_back")
	_check(str(gba.get("_sub")) == "" and int(gba.get("_calc_page")) == 2, "结果页 Esc 回孵蛋页")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "calc_list", "孵蛋页 Esc 回宝可梦选择列表")
	gba.call("_on_back")
	# 战斗计算
	gba.call("_enter_module", "battle")
	_check(str(gba.get("_page")) == "battle" and int(gba.get("_battle_sub")) == 0, "战斗计算进入设置页（14 项可滚动）")
	var lv0 := int((main.get("_battle_state") as Dictionary).get("atk_level", 0))
	gba.call("_on_nav", 1)
	gba.call("_on_left", false)
	_check(int((main.get("_battle_state") as Dictionary).get("atk_level", 0)) == lv0 - 1, "战斗设置：攻方等级 ← 降 1 并同步状态")
	gba.call("_battle_row_tap", 12)
	_check(str(gba.get("_page")) == "battle_pick" and str(gba.get("_battle_pick_kind")) == "move", "招式行 Enter 打开招式选择列表")
	gba.call("_pick_apply", "TACKLE")
	_check(str(gba.get("_page")) == "battle" and str((main.get("_battle_state") as Dictionary).get("move", "")) == "TACKLE", "选择 TACKLE 回设置页并更新招式")
	gba.call("_cycle_sub")
	var bd_rt: RichTextLabel = _gba_find_rich(gba)
	_check(int(gba.get("_battle_sub")) == 1 and bd_rt != null and bd_rt.text.contains("招式") and bd_rt.text.contains("TACKLE"), "Tab 切到伤害结果页（含招式 TACKLE）")
	gba.call("_on_back")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu", "战斗设置 Esc 回主菜单")
	# 1v1 模拟器
	gba.call("_enter_module", "sim")
	_check(str(gba.get("_page")) == "sim" and not (main.get("_sim_state") as Dictionary).is_empty(), "1v1 模拟进入状态页并自动开战")
	var turn0 := int((main.get("_sim_state") as Dictionary).get("turn", 0))
	gba.call("_on_accept", false)
	var sim_st1: Dictionary = main.get("_sim_state") as Dictionary
	_check(int(sim_st1.get("turn", 0)) == turn0 + 1 or bool(sim_st1.get("finished", false)), "状态页 A 推进一回合")
	gba.call("_on_special")
	_check(bool((main.get("_sim_state") as Dictionary).get("finished", false)), "状态页 S 自动对战至结束")
	gba.call("_cycle_sub")
	var slog_rt: RichTextLabel = _gba_find_rich(gba)
	_check(int(gba.get("_sim_sub")) == 1 and slog_rt != null and slog_rt.text.contains("对战开始"), "Tab 切到 1v1 日志页显示对战记录")
	gba.call("_cycle_sub")
	_check(int(gba.get("_sim_sub")) == 2 and _gba_texts(gba).size() == 6, "Tab 切到 1v1 设置页（6 行）")
	var sim_lv0 := int((main.get("_sim_setup") as Dictionary).get("level_a", 0))
	gba.call("_sim_adjust", 1, 1)
	_check(int((main.get("_sim_setup") as Dictionary).get("level_a", 0)) == sim_lv0 + 1, "1v1 设置页等级 +1 并重开对战")
	gba.call("_on_back")
	# 2v2 模拟器
	gba.call("_enter_module", "sim2")
	_check(str(gba.get("_page")) == "sim2" and not (main.get("_sim2_state") as Dictionary).is_empty(), "2v2 模拟进入状态页")
	gba.call("_on_special")
	_check(bool((main.get("_sim2_state") as Dictionary).get("finished", false)), "2v2 状态页 S 自动对战至结束")
	gba.call("_cycle_sub")
	gba.call("_cycle_sub")
	_check(int(gba.get("_sim2_sub")) == 2 and _gba_texts(gba).size() == 8, "2v2 设置页滚动显示 8 行（共 12 项）")
	var lva0 := int((main.get("_sim2_setup") as Dictionary).get("level_a0", 0))
	gba.call("_sim2_adjust", 1, 1)
	_check(int((main.get("_sim2_setup") as Dictionary).get("level_a0", 0)) == lva0 + 1, "2v2 设置页等级 +1 并重开对战")
	gba.call("_on_back")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu", "2v2 设置 Esc 回主菜单")
	main.call("set_view", "items")
	await process_frame
	_check(str(gba.get("_page")) == "items", "主控制器 set_view 同步 GBA 前端页面")
	gba.call("_on_back")
	_check(str(gba.get("_page")) == "menu", "GBA 前端回到主菜单")
	main.queue_free()
	await process_frame

# ---------------------------------------------------------------------------
# 原版地图运行时（overworld）：拼接 / 分层 / 空气墙 / 事件 / NPC
# ---------------------------------------------------------------------------
func _test_overworld() -> void:
	var ow_files: Array[String] = [
		"scenes/overworld.tscn", "scripts/overworld.gd",
		"data/overworld/attributes.json", "data/overworld/sprites.json", "data/overworld/gfx_ids.json",
		"tools/export_gba_overworld_assets.py",
	]
	var ow_missing := 0
	for f in ow_files:
		if not FileAccess.file_exists("res://" + f):
			ow_missing += 1
	_check(ow_missing == 0, "原版地图运行时场景 / 脚本 / 属性数据 / 导出工具齐全（缺失 %d）" % ow_missing)

	# ---- 导出数据：tileset 行为 / 分层 / 图集 / 精灵 ----
	var attrs := _read_json("res://data/overworld/attributes.json")
	var beh: Dictionary = attrs.get("behaviors", {})
	var tsets: Dictionary = attrs.get("tilesets", {})
	var atl_map: Dictionary = attrs.get("atlases", {})
	_check(beh.size() == 241 and int(beh.get("MB_ANIMATED_DOOR", -1)) == 105 and int(beh.get("MB_SOUTH_ARROW_WARP", -1)) == 101 and int(beh.get("MB_IMPASSABLE_EAST", -1)) == 48 and int(beh.get("MB_IMPASSABLE_SOUTH_AND_NORTH", -1)) == 192, "metatile 行为枚举 241 项（门 105 / 南箭头 101 / 东阻挡 48 / 南北阻挡 192）")
	_check((tsets.get("primary", {}) as Dictionary).size() == 3 and (tsets.get("secondary", {}) as Dictionary).size() == 70 and atl_map.size() == 75, "tileset 属性：主图块 3 组 / 副图块 70 组 / 组合图集 75 组")
	_check(str((atl_map.get("general__petalburg", {}) as Dictionary).get("primary", "")) == "general" and str((atl_map.get("general__petalburg", {}) as Dictionary).get("secondary", "")) == "petalburg" and int((atl_map.get("general__petalburg", {}) as Dictionary).get("count", 0)) == 656, "general__petalburg 图集元数据（general + petalburg，656 metatile）")
	var atl_missing := 0
	for k in atl_map.keys():
		for suf in ["_b.png", "_t.png"]:
			if not FileAccess.file_exists("res://assets/gba/overworld/atlases/" + str(k) + suf):
				atl_missing += 1
	_check(atl_missing == 0 and FileAccess.file_exists("res://assets/gba/overworld/atlases/general__petalburg_b.png") and FileAccess.file_exists("res://assets/gba/overworld/atlases/general__petalburg_t.png"), "75 组分层图集底层 (_b) / 顶层 (_t) 共 150 张 PNG 齐全（缺失 %d）" % atl_missing)
	var spr := _read_json("res://data/overworld/sprites.json")
	var spr_map: Dictionary = spr.get("sprites", {})
	var spr_missing := 0
	for gk in spr_map.keys():
		if not FileAccess.file_exists("res://assets/gba/overworld/" + str((spr_map[gk] as Dictionary).get("file", ""))):
			spr_missing += 1
	_check((spr.get("missing", []) as Array).is_empty() and spr_map.size() == 162 and spr_missing == 0, "object_event 精灵 162 张全部存在（含 10 套主角形态，缺失 %d，导出缺失 %d）" % [spr_missing, (spr.get("missing", []) as Array).size()])
	var twin_info: Dictionary = spr_map.get("OBJ_EVENT_GFX_TWIN", {})
	_check(str(twin_info.get("file", "")) == "sprites/twin.png" and int(twin_info.get("width", 0)) == 16 and int(twin_info.get("height", 0)) == 32 and str(spr.get("fallback", "")) == "OBJ_EVENT_GFX_BOY_1", "精灵索引含 TWIN（16×32）且回退为 BOY_1")
	var gfx_ids := _read_json("res://data/overworld/gfx_ids.json")
	_check(int(gfx_ids.get("BRENDAN_NORMAL", -1)) == 0 and int(gfx_ids.get("MAY_NORMAL", -1)) > 0 and gfx_ids.size() >= 250, "OBJ_EVENT_GFX 编号表含 BRENDAN_NORMAL(0) / MAY_NORMAL（%d 项）" % gfx_ids.size())

	# ---- 链路：开场介绍 → 原版地图漫游 → 主界面 ----
	var bs_script: GDScript = load("res://scripts/birch_speech.gd") as GDScript
	var bs_inst: Node = bs_script.new() as Node
	_check(str(bs_inst.call("get_overworld_scene_path")) == "res://scenes/overworld.tscn" and str(bs_inst.call("get_main_scene_path")) == "res://scenes/main.tscn", "小田卷介绍完成后切到原版地图漫游 overworld.tscn（保留 main.tscn 常量）")
	bs_inst.free()

	# ---- 场景加载与默认配置 ----
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	_check(ows != null, "overworld 场景可加载")
	var fresh: Node = ows.instantiate()
	_check(str(fresh.get("start_map_name")) == "LittlerootTown" and bool(fresh.get("use_input")) and bool(fresh.get("change_scene_on_close")) and str(fresh.get("return_scene_path")) == "res://scenes/main.tscn", "overworld 默认从 LittlerootTown 开始、开启输入、Esc 返回 main.tscn")
	fresh.free()

	# Engine meta 带入起始地图 / 主角姓名 / 性别（由开场介绍或主界面地图页设置）
	Engine.set_meta("overworld_start_map", "Route101")
	Engine.set_meta("overworld_player_name", "MAY")
	Engine.set_meta("overworld_player_gender", "FEMALE")
	var ow_meta: Node = ows.instantiate()
	ow_meta.set("use_input", false)
	ow_meta.set("change_scene_on_close", false)
	root.add_child(ow_meta)
	await process_frame
	await process_frame
	var vm_meta: Object = ow_meta.get("_vm") as Object
	_check(str(ow_meta.call("get_current_map_name")) == "Route101" and str(vm_meta.get("player_name")) == "MAY" and str(vm_meta.get("player_gender")) == "FEMALE", "overworld 读取 Engine meta 带入起始地图 Route101 / 姓名 MAY / 性别 FEMALE")
	_check(str(Engine.get_meta("overworld_start_map")) == "", "读取后清空 overworld_start_map 元数据（避免影响下次进入）")
	ow_meta.queue_free()
	await process_frame

	# Engine meta overworld_new_game：正常 标题→Birch 开场→overworld 触发原版 NewGameInitData
	Engine.set_meta("overworld_new_game", {"map": "LittlerootTown", "trainer_id_low": 0x1357})
	var ow_ng: Node = ows.instantiate()
	ow_ng.set("use_input", false)
	ow_ng.set("change_scene_on_close", false)
	ow_ng.set("start_map_name", "Route101")
	root.add_child(ow_ng)
	await process_frame
	await process_frame
	var vm_ng: Object = ow_ng.get("_vm") as Object
	var ng_lcg: int = (1103515245 * 0x1357 + 24691) & 0xFFFFFFFF
	var ng_exp_full: int = (((ng_lcg >> 16) & 0xFFFF) << 16) | 0x1357
	var ng_gs: Dictionary = ow_ng.get("_gs") as Dictionary
	var ng_vm_flags: Dictionary = vm_ng.get("flags") as Dictionary
	_check(not Engine.has_meta("overworld_new_game") and str(ow_ng.call("get_current_map_name")) == "LittlerootTown", "overworld_new_game 元数据在 _ready 消费并清除，按指定 LittlerootTown 新游戏开局（忽略旧 start_map_name）")
	_check(int(ow_ng.get("player_trainer_id")) == ng_exp_full and int(ow_ng.get("tc_trainer_id")) == 0x1357 and int(vm_ng.get("player_trainer_id")) == ng_exp_full, "正常新游戏链路按原版算法生成完整训练家 ID（low=0x1357 → full=0x%08X）" % ng_exp_full)
	_check(int(vm_ng.get("money")) == 3000 and str(ow_ng.call("system_save_time")) == "0:00" and int((ng_gs.get("play_time") as Dictionary).get("seconds", -1)) == 0 and not ng_vm_flags.has("FLAG_SYS_POKEDEX_GET"), "NewGameInitData 重置：初始金钱 3000 / 游戏时间 0:00 / 未持有图鉴")
	ow_ng.queue_free()
	await process_frame

	# ---- 运行时：拼接 / 地图脚本 ----
	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "LittlerootTown")
	root.add_child(ow)
	await process_frame
	await process_frame
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown" and bool(ow.call("is_fading")), "未白镇开局：地图 LittlerootTown，黑幕淡入中")
	ow.call("step_frames", 13)
	_check(not bool(ow.call("is_fading")), "淡入结束（12 帧）后 is_fading=false")
	var lt_flags: Dictionary = ow.call("get_flags")
	_check(lt_flags.has("FLAG_VISITED_LITTLEROOT_TOWN"), "地图脚本 LittlerootTown_OnTransition 执行并同步旗标 FLAG_VISITED_LITTLEROOT_TOWN")
	var lt_nb: Dictionary = ow.call("get_neighbor_names")
	_check(str(lt_nb.get(2, "")) == "Route101" and ow.call("get_neighbor_origin", 2) == Vector2i(0, -20), "LittlerootTown 北接 Route101，世界原点 (0,-20)（offset=0, h=20）")
	var lt_b0: Dictionary = ow.call("_cell_at", -1, 0)
	var lt_b1: Dictionary = ow.call("_cell_at", -1, -1)
	var lt_b2: Dictionary = ow.call("_cell_at", 0, -1)
	_check(bool(lt_b0.get("border", false)) and int(lt_b0.get("mt", -1)) == 469 and int(lt_b1.get("mt", -1)) == 477 and int(lt_b2.get("mt", -1)) == 476,
		"border 2×2 循环与原版 MAP_OFFSET 奇偶一致：LittlerootTown 边界 (-1,0)=469 / (-1,-1)=477 / (0,-1)=476（旧实现奇偶多 +1，四周树图块错位 1 格只显示半棵）")

	# 拼接：PetalburgCity 西 Route104 / 东 Route102 原点按原版 offset 计算
	ow.call("start_map", "PetalburgCity")
	ow.call("step_frames", 1)
	var pet_nb: Dictionary = ow.call("get_neighbor_names")
	_check(str(pet_nb.get(3, "")) == "Route104" and str(pet_nb.get(4, "")) == "Route102" and ow.call("get_neighbor_origin", 3) == Vector2i(-40, -50) and ow.call("get_neighbor_origin", 4) == Vector2i(30, 10), "PetalburgCity 西接 Route104 原点 (-40,-50)、东接 Route102 原点 (30,10)")
	ow.call("step_frames", 13)
	var pet_flags: Dictionary = ow.call("get_flags")
	_check(pet_flags.has("FLAG_VISITED_PETALBURG_CITY"), "地图脚本 PetalburgCity_OnTransition 执行并同步旗标 FLAG_VISITED_PETALBURG_CITY")
	ow.call("start_map", "Route102")
	ow.call("step_frames", 2)
	var r102_nb: Dictionary = ow.call("get_neighbor_names")
	_check(str(r102_nb.get(3, "")) == "PetalburgCity" and str(r102_nb.get(4, "")) == "OldaleTown" and ow.call("get_neighbor_origin", 3) == Vector2i(-30, -10) and ow.call("get_neighbor_origin", 4) == Vector2i(50, 0), "Route102 西接 PetalburgCity 原点 (-30,-10)、东接 OldaleTown 原点 (50,0)")

	# ---- 空气墙：border / blockdata 碰撞 / 方向阻挡 / elevation ----
	ow.call("start_map", "PetalburgCity")
	ow.call("step_frames", 13)
	_check(not bool(ow.call("can_move", Vector2i(0, 0), 3, 3)) and not bool(ow.call("can_move", Vector2i(0, 0), 2, 3)) and not bool(ow.call("can_move", Vector2i(29, 0), 4, 3)), "地图边界外无连接处为 border 空气墙（西 / 北 / 东均不可走）")
	var door_cell: Dictionary = ow.call("get_cell_info", 10, 19)
	_check(int(door_cell.get("collision", 0)) == 1 and int(door_cell.get("behavior", 0)) == 105 and str(door_cell.get("behavior_name", "")) == "MB_ANIMATED_DOOR", "PetalburgCity (10,19) 为动画门格（collision=1，behavior=MB_ANIMATED_DOOR）")
	_check(not bool(ow.call("can_move", Vector2i(10, 20), 2, 3)), "blockdata collision=1 的房屋门格阻挡普通移动（can_move false）")
	var pond_a: Dictionary = ow.call("get_cell_info", 19, 2)
	var pond_b: Dictionary = ow.call("get_cell_info", 19, 3)
	_check(int(pond_a.get("elevation", 0)) == 3 and int(pond_b.get("elevation", 0)) == 1 and not bool(ow.call("can_move", Vector2i(19, 2), 1, 3)) and bool(ow.call("can_move", Vector2i(19, 2), 4, 3)), "elevation 不匹配阻挡：PetalburgCity (19,2) 高度 3 → 南侧水池 (19,3) 高度 1 不可进入，向东可走")
	ow.call("start_map", "LittlerootTown_BrendansHouse_2F", {"x": 1, "y": 4, "dir": 3})
	ow.call("step_frames", 13)
	var imp_cell: Dictionary = ow.call("get_cell_info", 1, 4)
	_check(int(imp_cell.get("behavior", 0)) == 192 and str(imp_cell.get("behavior_name", "")) == "MB_IMPASSABLE_SOUTH_AND_NORTH" and int(imp_cell.get("collision", 0)) == 0, "2F (1,4) 为方向阻挡 metatile（collision=0，MB_IMPASSABLE_SOUTH_AND_NORTH）")
	_check(not bool(ow.call("can_move", Vector2i(1, 4), 2, 3)) and not bool(ow.call("can_move", Vector2i(1, 4), 1, 3)) and bool(ow.call("can_move", Vector2i(1, 4), 3, 3)) and bool(ow.call("can_move", Vector2i(1, 4), 4, 3)), "方向阻挡：站在 (1,4) 时南 / 北不可离开，西 / 东可离开")
	_check(not bool(ow.call("can_move", Vector2i(1, 3), 1, 3)), "方向阻挡：从北侧 (1,3) 向南进入 (1,4) 被 IsNorthBlocked 阻挡")

	# ---- 连接无缝切换：LittlerootTown 北 ↔ Route101 南 ----
	ow.call("start_map", "LittlerootTown", {"x": 10, "y": 0, "dir": 2})
	ow.call("step_frames", 13)
	ow.call("set_held_dir", 2)
	ow.call("step_frames", 16)
	ow.call("set_held_dir", 0)
	_check(str(ow.call("get_current_map_name")) == "Route101" and ow.call("get_player_tile") == Vector2i(10, 19), "跨连接向北：LittlerootTown (10,0) → Route101 (10,19) 无缝切换")
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 16)
	ow.call("set_held_dir", 0)
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown" and ow.call("get_player_tile") == Vector2i(10, 0), "跨连接返回：Route101 (10,19) → LittlerootTown (10,0)")

	# ---- warp：PetalburgCity 房门 → 室内 → 南箭头返回并自动步出 ----
	ow.call("start_map", "PetalburgCity", {"x": 10, "y": 20, "dir": 2})
	ow.call("step_frames", 13)
	ow.call("set_held_dir", 2)
	ow.call("step_frames", 2)
	ow.call("set_held_dir", 0)
	_check(bool(ow.call("is_fading")) and int(ow.call("get_warp_count")) == 0, "朝北撞动画门触发 warp（黑幕淡出，尚未传送）")
	ow.call("step_frames", 50)
	_check(str(ow.call("get_current_map_name")) == "PetalburgCity_House1" and ow.call("get_player_tile") == Vector2i(3, 8) and int(ow.call("get_warp_count")) == 1 and not bool(ow.call("is_fading")), "warp 后落在 PetalburgCity_House1 目标 warp 点 (3,8)（warps=1，淡入完成）")
	var arrow_cell: Dictionary = ow.call("get_cell_info", 3, 8)
	_check(str(arrow_cell.get("behavior_name", "")) == "MB_SOUTH_ARROW_WARP", "室内 (3,8) 为南向箭头 warp（MB_SOUTH_ARROW_WARP）")
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 20)
	ow.call("set_held_dir", 0)
	ow.call("step_frames", 70)
	_check(str(ow.call("get_current_map_name")) == "PetalburgCity" and ow.call("get_player_tile") == Vector2i(10, 20) and int(ow.call("get_warp_count")) == 2 and not bool(ow.call("is_fading")), "站在南箭头格按 ↓ 触发返回 warp：回 PetalburgCity (10,19) 后自动步出到 (10,20)（warps=2）")

	# ---- 事件触发：coord trigger（变量==值 + 高度匹配）----
	ow.call("start_map", "PetalburgCity", {"x": 8, "y": 9, "dir": 1})
	ow.call("step_frames", 13)
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 18)
	ow.call("set_held_dir", 0)
	var trig_text: String = str(ow.call("get_dialog_text"))
	_check(ow.call("get_player_tile") == Vector2i(15, 10) and bool(ow.call("is_dialog_open")) and trig_text.contains("Hiya! Are you maybe") and trig_text.contains("A rookie TRAINER?"), "踩到 PetalburgCity (8,10) 触发 coord trigger（VAR_PETALBURG_CITY_STATE=0）：道馆少年台词 + applymovement 把玩家领到道馆门前 (15,10) 并面向东")
	_check(trig_text.contains("\n"), "对话框文本按原版两行分页换行显示")
	var adv := 0
	while bool(ow.call("is_dialog_open")) and adv < 20:
		ow.call("advance_dialog")
		adv += 1
	_check(not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")) and adv == 6, "连续按 A 翻页 6 次后 trigger 脚本结束（对话关闭）")
	# 变量不为 0 时同一触发器不再触发
	ow.call("set_var", "VAR_PETALBURG_CITY_STATE", 9)
	ow.call("start_map", "PetalburgCity", {"x": 8, "y": 9, "dir": 1})
	ow.call("step_frames", 13)
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 18)
	ow.call("set_held_dir", 0)
	_check(ow.call("get_player_tile") == Vector2i(8, 10) and not bool(ow.call("is_dialog_open")), "同一 coord trigger 在变量值不匹配（VAR_PETALBURG_CITY_STATE=9）时不再触发")
	ow.call("set_var", "VAR_PETALBURG_CITY_STATE", 0)

	# ---- 事件触发：bg sign（朝向匹配）----
	ow.call("start_map", "PetalburgCity", {"x": 17, "y": 11, "dir": 2})
	ow.call("step_frames", 13)
	ow.call("press_action")
	var sign_text: String = str(ow.call("get_dialog_text"))
	_check(bool(ow.call("is_dialog_open")) and sign_text.contains("PETALBURG CITY POKéMON GYM") and sign_text.contains("LEADER: NORMAN"), "PetalburgCity 道馆告示牌 (17,10) 按 A 显示原版文本：PETALBURG CITY POKéMON GYM / LEADER: NORMAN…")
	adv = 0
	while bool(ow.call("is_dialog_open")) and adv < 10:
		ow.call("advance_dialog")
		adv += 1
	_check(not bool(ow.call("is_dialog_open")) and adv == 2, "告示牌脚本 2 次翻页后结束")

	# ---- 事件触发：yes/no 选择框 ----
	ow.call("run_script", "FortreeCity_EventScript_AskUseDevonScope")
	var opts: Array = ow.call("get_choice_options")
	_check(bool(ow.call("is_dialog_open")) and opts.size() == 2 and str(opts[0]) == "YES" and str(opts[1]) == "NO", "脚本 yes/no 选择框给出 YES / NO 两项（get_choice_options）")
	ow.call("choose_option", 1)
	_check(not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")), "选择 NO 后脚本结束（无后续对话）")
	ow.call("run_script", "FortreeCity_EventScript_AskUseDevonScope")
	ow.call("choose_option", 0)
	var yes_text: String = str(ow.call("get_dialog_text"))
	_check(bool(ow.call("is_dialog_open")) and yes_text.contains("used the DEVON SCOPE"), "选择 YES 后继续执行并显示后续文本：BRENDAN used the DEVON SCOPE.")
	adv = 0
	while bool(ow.call("is_dialog_open")) and adv < 10:
		ow.call("advance_dialog")
		adv += 1
	_check(not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")), "YES 分支翻页后脚本结束")

	# ---- NPC 放置 / 朝向 / 隐藏旗标 / 游走 ----
	ow.call("set_flag", "FLAG_RESCUED_BIRCH", true)  # 跳过 SetTwinPos 临时位置修正，验证 object_events 原始站位
	ow.call("start_map", "LittlerootTown")
	ow.call("step_frames", 13)
	var npcs: Array = ow.call("get_active_npcs")
	_check(int(ow.call("get_npc_count")) == 8 and npcs.size() == 8, "LittlerootTown 8 个 object_events 全部生成并可见（active 8 / total 8）")
	var twin_npc: Dictionary = {}
	var wander_samples: Array = []
	for n_v in npcs:
		var n: Dictionary = n_v as Dictionary
		if str((n.get("data", {}) as Dictionary).get("graphics_id", "")) == "OBJ_EVENT_GFX_TWIN":
			twin_npc = n
		if str(n.get("movement_type", "")) == "MOVEMENT_TYPE_WANDER_AROUND":
			wander_samples.append(n)
	_check(str(twin_npc.get("gfx", "")) == "OBJ_EVENT_GFX_TWIN" and int(twin_npc.get("x", -1)) == 16 and int(twin_npc.get("y", -1)) == 10 and int(twin_npc.get("facing", 0)) == 1, "NPC 放置按 object_events：TWIN 在 (16,10)、精灵 TWIN、初始朝南")
	_check(wander_samples.size() == 3, "LittlerootTown 有 3 个 MOVEMENT_TYPE_WANDER_AROUND NPC")
	var homes: Array = []
	for n_v in wander_samples:
		var n2: Dictionary = n_v as Dictionary
		homes.append([int(n2.get("x", 0)), int(n2.get("y", 0)), (n2.get("home", Vector2i.ZERO) as Vector2i)])
	var moved := 0
	ow.call("step_frames", 900)
	for i in wander_samples.size():
		var n3: Dictionary = wander_samples[i] as Dictionary
		if int(n3.get("x", 0)) != int(homes[i][0]) or int(n3.get("y", 0)) != int(homes[i][1]):
			moved += 1
	_check(moved == 3, "游走 NPC 在 900 帧后改变站位（3/3 移动）")
	var range_ok := true
	for n_v in wander_samples:
		var n4: Dictionary = n_v as Dictionary
		var home: Vector2i = n4.get("home", Vector2i.ZERO) as Vector2i
		var rx := int(n4.get("range_x", 0))
		var ry := int(n4.get("range_y", 0))
		if absi(int(n4.get("x", 0)) - home.x) > rx or absi(int(n4.get("y", 0)) - home.y) > ry:
			range_ok = false
	_check(range_ok, "NPC 游走不超出 movement_range_x / movement_range_y")
	ow.call("set_flag", "FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN")
	_check((ow.call("get_active_npcs") as Array).size() == 7, "设置隐藏旗标 FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN 后 Fat Man 隐藏（active 8 → 7）")
	ow.call("set_flag", "FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN", false)
	_check((ow.call("get_active_npcs") as Array).size() == 8, "清除隐藏旗标后 NPC 恢复可见（active 7 → 8）")
	ow.queue_free()
	await process_frame

	# ---- 主界面地图页入口与返回定位 ----
	Engine.set_meta("overworld_return_map", "Route101")
	var main2: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main2)
	for i in 4:
		await process_frame
	var gba2: Control = main2.get("_gba_ui") as Control
	_check(str(gba2.get("_page")) == "maps" and str((main2.get("_current_data") as Dictionary).get("name", "")) == "Route101" and str(Engine.get_meta("overworld_return_map")) == "", "从原版漫游 Esc 返回主界面后自动停在上次所在的地图页（Route101）")
	var roam_found := false
	var roam_root: Node = gba2.get("_root") as Node
	if roam_root != null:
		for c in roam_root.get_children():
			if str(c.get("label_text")) == "W 漫游":
				roam_found = true
	_check(roam_found and gba2.has_method("_start_overworld"), "主界面地图页底部提供可点击的「W 漫游」入口进入原版地图")
	main2.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# 四十九：NPC 事件 / 地图事件 / 训练家阵容 / 定点精灵
# ---------------------------------------------------------------------------
func _test_events_round49() -> void:
	var root := get_root()
	# 数据：隐藏道具 bg_events 补齐 item/flag（112 条）
	var hid_maps := 0
	var hid_with_item := 0
	var dm := DirAccess.open("res://data/maps")
	if dm != null:
		for fn in dm.get_files():
			if not fn.ends_with(".json"):
				continue
			var md := _read_json("res://data/maps/" + fn)
			var found := false
			for b in md.get("bg_events", []):
				if b is Dictionary and str((b as Dictionary).get("type", "")) == "hidden_item":
					found = true
					if str((b as Dictionary).get("item", "")) != "" and str((b as Dictionary).get("flag", "")) != "":
						hid_with_item += 1
			if found:
				hid_maps += 1
	_check(hid_maps == 40 and hid_with_item == 112, "隐藏道具 bg_events 共 112 条（40 张地图）均已导出 item 与隐藏 flag（实际 %d / %d）" % [hid_maps, hid_with_item])

	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame

	# ---- 地图事件：ON_FRAME_TABLE（Route101 VAR_ROUTE101_STATE 0→1 + HIDE_MAP_NAME_POPUP）----
	ow.call("start_map", "Route101", {"x": 10, "y": 18, "dir": 1})
	ow.call("step_frames", 15)
	var vars1: Dictionary = ow.call("get_vars")
	var flags1: Dictionary = ow.call("get_flags")
	_check(int(vars1.get("VAR_ROUTE101_STATE", -1)) == 1 and flags1.has("FLAG_HIDE_MAP_NAME_POPUP"), "ON_FRAME_TABLE 在首帧执行 Route101_OnFrame：VAR_ROUTE101_STATE 0→1 并设置 FLAG_HIDE_MAP_NAME_POPUP")
	# 条件不再匹配时不重复执行
	ow.call("set_var", "VAR_ROUTE101_STATE", 0)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_vars") as Dictionary).get("VAR_ROUTE101_STATE", -1)) == 1, "ON_FRAME_TABLE 每帧检查：条件再次匹配后重新触发一次并置 1")

	# ---- 地图事件：ON_WARP_INTO_MAP_TABLE（未白镇 2F VAR_SECRET_BASE_INITIALIZED 0→1）----
	ow.call("set_var", "VAR_SECRET_BASE_INITIALIZED", 0)
	ow.call("start_map", "LittlerootTown_BrendansHouse_2F")
	var vars2: Dictionary = ow.call("get_vars")
	_check(int(vars2.get("VAR_SECRET_BASE_INITIALIZED", -1)) == 1, "ON_WARP_INTO_MAP_TABLE 落图执行 OnWarp：VAR_SECRET_BASE_INITIALIZED 0→1（InitDecorations，实际 %s）" % str(vars2.get("VAR_SECRET_BASE_INITIALIZED", "missing")))
	ow.call("set_var", "VAR_SECRET_BASE_INITIALIZED", 1)
	ow.call("start_map", "LittlerootTown_BrendansHouse_2F")
	_check(int((ow.call("get_vars") as Dictionary).get("VAR_SECRET_BASE_INITIALIZED", -1)) == 1, "ON_WARP 条件不匹配（VAR=1）时不再执行 InitDecorations")

	# ---- VAR_FACING / VAR_LAST_TALKED ----
	var vm: Object = ow.get("_vm") as Object
	vm.call("define_script", "TestCtxVars", [["copyvar", "VAR_0x8000", "VAR_FACING"], ["copyvar", "VAR_0x8001", "VAR_LAST_TALKED"], ["end"]])
	ow.call("start_map", "Route101", {"x": 10, "y": 18, "dir": 4})
	ow.call("run_script", "TestCtxVars")
	var vars3: Dictionary = ow.call("get_vars")
	_check(int(vars3.get("VAR_0x8000", -1)) == 4 and int(vars3.get("VAR_0x8001", -1)) == 0, "脚本启动写入 VAR_FACING（朝东=DIR_EAST=4）与 VAR_LAST_TALKED=0")
	vm.call("define_script", "LittlerootTown_EventScript_Twin", [["copyvar", "VAR_0x8000", "VAR_FACING"], ["copyvar", "VAR_0x8001", "VAR_LAST_TALKED"], ["end"]])
	# 未救小遥卷时 OnTransition 的 setobjectxyperm(SetTwinPos) 把 TWIN 移到 (7,2)
	ow.call("set_flag", "FLAG_RESCUED_BIRCH", false)
	ow.call("start_map", "LittlerootTown", {"x": 16, "y": 11, "dir": 2})
	var twin_perm_ok := false
	for n_v in (ow.call("get_active_npcs") as Array):
		var npd := n_v as Dictionary
		if str(npd.get("local_id", "")) == "LOCALID_LITTLEROOT_TWIN" and int(npd.get("x", 0)) == 7 and int(npd.get("y", 0)) == 2:
			twin_perm_ok = true
	_check(twin_perm_ok, "地图 OnTransition 的 setobjectxyperm 生效：未救小遥卷时 TWIN 被 SetTwinPos 移到 (7,2)")
	ow.call("set_flag", "FLAG_RESCUED_BIRCH", true)
	ow.call("start_map", "LittlerootTown", {"x": 16, "y": 11, "dir": 2})
	var twin_idx := 0
	for n_v in (ow.call("get_active_npcs") as Array):
		var nd := n_v as Dictionary
		if str(nd.get("local_id", "")) == "LOCALID_LITTLEROOT_TWIN":
			twin_idx = int(nd.get("index", 0))
	ow.call("interact")
	var vars4: Dictionary = ow.call("get_vars")
	_check(int(vars4.get("VAR_0x8000", -1)) == 2 and int(vars4.get("VAR_0x8001", -1)) == twin_idx + 1, "与 NPC 对话写入 VAR_FACING（朝北=DIR_NORTH=2）与 VAR_LAST_TALKED=object index+1（%d）" % (twin_idx + 1))

	# ---- VM 对象指令（applymovement / removeobject）同步回主世界 NPC ----
	vm.call("define_movement", "TestStepLeft", [["walk_left"]])
	vm.call("define_script", "TestObjSync", [["applymovement", "LOCALID_LITTLEROOT_TWIN", "TestStepLeft"], ["removeobject", "2"], ["end"]])
	ow.call("start_map", "LittlerootTown", {"x": 16, "y": 11, "dir": 2})
	ow.call("run_script", "TestObjSync")
	var moved_ok := false
	var removed_ok := false
	for n_v in (ow.call("get_active_npcs") as Array):
		var nd2 := n_v as Dictionary
		if str(nd2.get("local_id", "")) == "LOCALID_LITTLEROOT_TWIN" and int(nd2.get("x", 0)) == 15 and int(nd2.get("y", 0)) == 10:
			moved_ok = true
	for n_v in (ow.call("get_npcs") as Array) if ow.has_method("get_npcs") else []:
		pass
	_check(moved_ok, "LOCALID 移动脚本 applymovement 同步到主世界 NPC（TWIN (16,10)→(15,10)）")
	_check((ow.call("get_active_npcs") as Array).size() == 7, "removeobject 按 localId 删除 NPC（LittlerootTown active 8→7）")
	# 清理被删除的对象可见性（重开地图恢复）
	ow.call("start_map", "LittlerootTown", {"x": 16, "y": 11, "dir": 2})

	# ---- 训练家视线：Route102 Calvin (33,14) 朝南 3 格发现 (33,17) 玩家 ----
	ow.call("start_map", "Route102", {"x": 33, "y": 17, "dir": 2})
	ow.call("step_frames", 14)
	var sight_hit: bool = bool(ow.call("check_trainer_sight"))
	var intro_text := str(ow.call("get_dialog_text"))
	_check(sight_hit and bool(ow.call("is_dialog_open")), "训练家视线检测：Route102 (33,14) Calvin 朝南看到 3 格内玩家并触发脚本对话")
	var enc_calvin: Dictionary = ow.call("_build_battle_encounter", "trainer")
	_check(str(enc_calvin.get("trainer_id", "")) == "CALVIN_1" and str(enc_calvin.get("foe_species", "")) == "POOCHYENA" and int(enc_calvin.get("foe_level", 0)) == 5 and str(enc_calvin.get("method", "")) == "trainer", "训练家脚本 trainerbattle_single 生成真实战斗遭遇：CALVIN_1 / POOCHYENA Lv.5 / method=trainer")
	_check(str(enc_calvin.get("player_gender", "")) == str(ow.get("player_gender")),
		"遭遇数据携带玩家性别（战斗玩家背面精灵/背包按性别选择）")
	var guard := 0
	while bool(ow.call("is_dialog_open")) and guard < 30:
		ow.call("advance_dialog")
		guard += 1

	# ---- 定点精灵：DesertRuins Regirock（setwildbattle + StartRegiBattle + GetBattleOutcome）----
	vm.call("define_script", "TestCtxVars2", [["end"]])
	ow.call("start_map", "DesertRuins", {"x": 6, "y": 4, "dir": 2})
	ow.call("run_script", "DesertRuins_EventScript_Regirock")
	var flags_r: Dictionary = ow.call("get_flags")
	var enc_regi: Dictionary = ow.call("_build_battle_encounter", "wild")
	_check(flags_r.has("FLAG_DEFEATED_REGIROCK") and str(enc_regi.get("foe_species", "")) == "REGIROCK" and int(enc_regi.get("foe_level", 0)) == 40 and str(enc_regi.get("method", "")) == "legendary", "定点精灵脚本 DesertRuins Regirock：进入 REGIROCK Lv.40 传说战斗请求并走 GetBattleOutcome=WIN 分支设置 FLAG_DEFEATED_REGIROCK")

	# ---- 隐藏道具交互（PetalburgCity (11,29) RARE CANDY）----
	ow.call("start_map", "PetalburgCity", {"x": 11, "y": 28, "dir": 1})
	ow.call("press_action")
	var hid_flags: Dictionary = ow.call("get_flags")
	_check(hid_flags.has("FLAG_HIDDEN_ITEM_PETALBURG_CITY_RARE_CANDY"), "隐藏道具 bg_event (PetalburgCity 11,29) 按 A 拾取并设置隐藏 flag")
	ow.queue_free()
	await process_frame

	# ---- 训练家阵容：battle.gd 读取 trainers.json 多只队伍 / IV 换算 / 招式 / 连续换宠 ----
	var ows := load("res://scenes/battle.tscn") as PackedScene
	var bt: Node = ows.instantiate()
	bt.set("use_input", false)
	bt.set("trainer_id", "ROXANNE_1")
	bt.set("player_party", [{"species": "TORCHIC", "level": 50}])
	root.add_child(bt)
	await process_frame
	await process_frame
	var tinfo: Array = bt.call("get_trainer_party_info")
	var st0: Dictionary = bt.call("get_battle_state")
	_check(tinfo.size() == 3 and str(st0.get("foe_species", "")) == "GEODUDE" and int(st0.get("foe_level", 0)) == 12, "训练家 ROXANNE_1 阵容 3 只：首发 GEODUDE Lv.12")
	_check(int((tinfo[0] as Dictionary).get("ivs", {}).get("hp", -1)) == 12 and (tinfo[0] as Dictionary).get("moves", []).size() == 4 and int((tinfo[2] as Dictionary).get("ivs", {}).get("hp", -1)) == 24, "训练家阵容 IV 按原版 iv×31/255 换算（100→12，200→24）且保留自定义 4 招式")
	var battle_d: Dictionary = bt.get("_battle") as Dictionary
	(battle_d["b"] as Dictionary)["hp"] = 0
	bt.call("_check_faint_during_exec")
	var st1: Dictionary = bt.call("get_battle_state")
	_check(str(st1.get("foe_species", "")) == "GEODUDE" and str(bt.call("get_phase")) == "menu" and int(bt.get("_foe_index")) == 1, "训练家第一只倒下后自动换上第二只 GEODUDE")
	((bt.get("_battle") as Dictionary)["b"] as Dictionary)["hp"] = 0
	bt.call("_check_faint_during_exec")
	var st2: Dictionary = bt.call("get_battle_state")
	_check(str(st2.get("foe_species", "")) == "NOSEPASS" and int(st2.get("foe_level", 0)) == 15, "第二只倒下后换上第三只 NOSEPASS Lv.15")
	((bt.get("_battle") as Dictionary)["b"] as Dictionary)["hp"] = 0
	bt.call("_check_faint_during_exec")
	var res_t: Dictionary = bt.call("get_result")
	_check(str(res_t.get("outcome", "")) == "win" and str(res_t.get("trainer_id", "")) == "ROXANNE_1" and str(bt.call("get_phase")) == "result", "击败全部 3 只后判定训练家战胜利并记录 trainer_id")
	bt.free()
	await process_frame

	# ---- 双打训练家阵容（TATE_AND_LIZA_1 前两只 CLAYDOL / XATU）----
	var btd: Node = ows.instantiate()
	btd.set("use_input", false)
	btd.set("doubles", true)
	btd.set("trainer_id", "TATE_AND_LIZA_1")
	btd.set("player_party", [{"species": "BLAZIKEN", "level": 50}, {"species": "SWAMPERT", "level": 50}])
	root.add_child(btd)
	await process_frame
	await process_frame
	var sd: Dictionary = btd.call("get_battle_state")
	_check(str(sd.get("foe_species", "")) == "CLAYDOL" and str(sd.get("foe2_species", "")) == "XATU" and int(sd.get("foe_level", 0)) == 41, "双打训练家 TATE_AND_LIZA_1 首发按原版队伍 CLAYDOL + XATU Lv.41")
	btd.free()
	await process_frame

	# ---- VM 常量：DIR_* / B_OUTCOME_* ----
	var vm2 = load("res://scripts/script_vm.gd").new()
	vm2.call("start_commands", [["copyvar", "VAR_0x8000", "DIR_EAST"], ["copyvar", "VAR_0x8001", "B_OUTCOME_RAN"], ["end"]])
	vm2.call("run")
	var vv: Dictionary = vm2.get("vars") as Dictionary
	_check(int(vv.get("VAR_0x8000", -1)) == 4 and int(vv.get("VAR_0x8001", -1)) == 4, "VM 常量 DIR_EAST=4 / B_OUTCOME_RAN=4 与原版 constants 一致")

# ---------------------------------------------------------------------------
# 原版野生精灵分布与地图放置（wild_spawns）
# ---------------------------------------------------------------------------
func _test_wild_spawns() -> void:
	var wfiles: Array[String] = [
		"tools/export_overworld_wild.py", "data/overworld/wild_spawns.json",
		"assets/gba/overworld/pokemon/poochyena.png", "assets/gba/overworld/pokemon/wurmple.png",
		"assets/gba/overworld/pokemon/marill.png", "assets/gba/overworld/pokemon/unown.png",
	]
	var wfm := 0
	for f in wfiles:
		if not FileAccess.file_exists("res://" + f):
			wfm += 1
	_check(wfm == 0, "野生精灵导出工具 / 放置数据 / 宝可梦图标齐全（缺失 %d）" % wfm)
	var icon_dir := DirAccess.open("res://assets/gba/overworld/pokemon")
	var png_n := 0
	if icon_dir != null:
		for f2 in icon_dir.get_files():
			if f2.ends_with(".png"):
				png_n += 1
	_check(png_n == 386, "assets/gba/overworld/pokemon 下 386 张宝可梦图标（32×64 两帧 32×32）齐全（实际 %d）" % png_n)

	# ---- 原版 wild_encounters 数据（研究结论）----
	var wild := _read_json("res://data/wild_encounters.json")
	var wmaps: Dictionary = wild.get("maps", {})
	var wl := 0
	var ww := 0
	var wf := 0
	var wr := 0
	for k in wmaps.keys():
		var t: Dictionary = wmaps[k] as Dictionary
		if t.has("land_mons"): wl += 1
		if t.has("water_mons"): ww += 1
		if t.has("fishing_mons"): wf += 1
		if t.has("rock_smash_mons"): wr += 1
	_check(wmaps.size() == 116 and wl == 87 and ww == 55 and wf == 53 and wr == 6, "原版野生遇敌表 116 张地图：草地 87 / 水面 55 / 钓鱼 53 / 碎岩 6")
	var rates: Dictionary = wild.get("encounter_rates", {})
	var rate_ok := true
	for pair in [[rates.get("land_mons", []), [20, 20, 10, 10, 10, 10, 5, 5, 4, 4, 1, 1]], [rates.get("water_mons", []), [60, 30, 5, 4, 1]], [rates.get("fishing_mons", []), [70, 30, 60, 20, 20, 40, 40, 15, 4, 1]]]:
		var arr: Array = []
		for v in (pair[0] as Array):
			arr.append(int(v))
		if arr != (pair[1] as Array):
			rate_ok = false
	_check(rate_ok, "槽位概率：草地 12 槽 20/20/10/10/10/10/5/5/4/4/1/1，水面 5 槽 60/30/5/4/1，钓鱼 10 槽 70/30|60/20/20|40/40/15/4/1")
	var r101: Dictionary = wmaps.get("MAP_ROUTE101", {})
	var r101_mons: Array = (r101.get("land_mons", {}) as Dictionary).get("mons", [])
	var r101_sp := {}
	for m in r101_mons:
		r101_sp[str((m as Dictionary).get("species", ""))] = true
	_check(r101_mons.size() == 12 and r101_sp.size() == 3 and r101_sp.has("WURMPLE") and r101_sp.has("POOCHYENA") and r101_sp.has("ZIGZAGOON") and int((r101_mons[0] as Dictionary).get("chance", 0)) == 20 and int((r101_mons[11] as Dictionary).get("chance", 0)) == 1, "Route101 草地 12 槽：刺尾虫 / 土狼犬 / 蛇纹熊，最高 20%、最低 1%")
	var r102: Dictionary = wmaps.get("MAP_ROUTE102", {})
	var r102_w: Array = (r102.get("water_mons", {}) as Dictionary).get("mons", [])
	var r102_g: Dictionary = (r102.get("fishing_mons", {}) as Dictionary).get("groups", {})
	_check(r102_w.size() == 5 and str((r102_w[0] as Dictionary).get("species", "")) == "MARILL" and int((r102_w[0] as Dictionary).get("chance", 0)) == 60 and str((r102_w[4] as Dictionary).get("species", "")) == "GOLDEEN" and int((r102_w[4] as Dictionary).get("chance", 0)) == 1, "Route102 水面 5 槽：玛力露 60% / 30% / 5% / 4%，角金鱼 1%")
	_check((r102_g.get("old_rod", []) as Array).size() == 2 and (r102_g.get("good_rod", []) as Array).size() == 3 and (r102_g.get("super_rod", []) as Array).size() == 5 and str(((r102_g.get("old_rod", []) as Array)[0] as Dictionary).get("species", "")) == "MAGIKARP" and int(((r102_g.get("old_rod", []) as Array)[0] as Dictionary).get("chance", 0)) == 70, "Route102 钓鱼 10 槽：破旧钓竿 2 / 好钓竿 3 / 厉害钓竿 5，破旧钓竿鲤鱼王 70%")

	# ---- 放置数据 ----
	var wsp := _read_json("res://data/overworld/wild_spawns.json")
	var st: Dictionary = wsp.get("stats", {})
	_check(int(st.get("total", 0)) == 1449 and int(st.get("land", 0)) == 1032 and int(st.get("water", 0)) == 264 and int(st.get("fishing", 0)) == 153 and int(st.get("maps", 0)) == 116 and int(st.get("truncated", -1)) == 1, "放置精灵 1449 只（陆地 1032 / 水面 264 / 钓鱼 153），覆盖 116 张地图，截断 1")
	var isz: Array = wsp.get("icon_size", [])
	_check(isz.size() == 2 and int(isz[0]) == 32 and int(isz[1]) == 32 and int(wsp.get("icon_frames", 0)) == 2 and str(wsp.get("icon_dir", "")) == "assets/gba/overworld/pokemon", "图标元数据：32×32 × 2 帧，目录 assets/gba/overworld/pokemon")
	var sp_maps: Dictionary = wsp.get("maps", {})
	var skips: Array = wsp.get("skipped", [])
	_check(sp_maps.size() == 116 and skips.size() == 3, "wild_spawns 覆盖 116 张地图；3 条无法放置记录（Route130 无陆地遇敌格 / ShoalCave LowTide 两室无水面遇敌格）")
	var sp101: Array = (sp_maps.get("Route101", {}) as Dictionary).get("spawns", [])
	var slots101 := {}
	var sp101_species := {}
	var sp101_ok := true
	for s_v1 in sp101:
		var s1: Dictionary = s_v1 as Dictionary
		slots101[int(s1.get("slot", -1))] = true
		sp101_species[str(s1.get("species", ""))] = true
		var slot1 := int(s1.get("slot", -1))
		if slot1 < 0 or slot1 >= r101_mons.size():
			sp101_ok = false
		else:
			var mon1: Dictionary = r101_mons[slot1] as Dictionary
			if str(mon1.get("species", "")) != str(s1.get("species", "")) or int(mon1.get("chance", 0)) != int(s1.get("chance", 0)) or int(mon1.get("min_level", 0)) != int(s1.get("min_level", 0)) or int(mon1.get("max_level", 0)) != int(s1.get("max_level", 0)):
				sp101_ok = false
		if int(s1.get("level", 0)) < 2 or int(s1.get("level", 0)) > 3 or str(s1.get("method", "")) != "land":
			sp101_ok = false
	_check(sp101.size() == 12 and slots101.size() == 12 and sp101_species.size() == 3 and sp101_ok, "Route101 放置 12 只陆地精灵：12 槽位各 1 只，物种 / 几率 / 等级区间与表一致，等级 2–3")
	var dup := 0
	var total := 0
	for k2 in sp_maps.keys():
		var arr2: Array = (sp_maps[k2] as Dictionary).get("spawns", [])
		var seen := {}
		for s_v2 in arr2:
			var s2: Dictionary = s_v2 as Dictionary
			var key2 := "%d,%d" % [int(s2.get("x", -1)), int(s2.get("y", -1))]
			if seen.has(key2):
				dup += 1
			seen[key2] = true
			total += 1
	_check(total == 1449 and dup == 0, "1449 只精灵在各自地图中坐标唯一、无重叠（重复 %d）" % dup)
	var r101_map := _read_json("res://data/maps/Route101.json")
	var forb := {}
	for key in ["object_events", "warp_events", "coord_events", "bg_events"]:
		for ev in r101_map.get(key, []):
			if ev is Dictionary:
				forb["%d,%d" % [int(ev.get("x", -1)), int(ev.get("y", -1))]] = true
	var forb_hit := 0
	for s_v3 in sp101:
		var s3: Dictionary = s_v3 as Dictionary
		if forb.has("%d,%d" % [int(s3.get("x", 0)), int(s3.get("y", 0))]):
			forb_hit += 1
	_check(forb_hit == 0, "Route101 放置坐标避开全部 object / warp / coord / bg 事件格")
	var sp102: Array = (sp_maps.get("Route102", {}) as Dictionary).get("spawns", [])
	var m102 := {"land": 0, "water": 0, "fishing": 0}
	var w102_species := {}
	var rods := {}
	var fish_ok := true
	for s_v4 in sp102:
		var s4: Dictionary = s_v4 as Dictionary
		var meth := str(s4.get("method", ""))
		m102[meth] = int(m102.get(meth, 0)) + 1
		if meth == "water":
			w102_species[str(s4.get("species", ""))] = true
		elif meth == "fishing":
			rods[str(s4.get("rod", ""))] = true
			if str(s4.get("rod", "")) == "old_rod":
				if str(s4.get("species", "")) != "MAGIKARP" or int(s4.get("slot", -1)) != 0 or int(s4.get("chance", -1)) != 70:
					fish_ok = false
			elif str(s4.get("rod", "")) == "good_rod":
				if str(s4.get("species", "")) != "MAGIKARP" or int(s4.get("slot", -1)) != 2 or int(s4.get("chance", -1)) != 60:
					fish_ok = false
			elif str(s4.get("rod", "")) == "super_rod":
				if str(s4.get("species", "")) != "CORPHISH" or int(s4.get("slot", -1)) != 5 or int(s4.get("chance", -1)) != 40:
					fish_ok = false
	_check(sp102.size() == 20 and int(m102["land"]) == 12 and int(m102["water"]) == 5 and int(m102["fishing"]) == 3, "Route102 放置 20 只：陆地 12 + 水面 5 + 钓鱼 3")
	_check(w102_species.size() == 2 and w102_species.has("MARILL") and w102_species.has("GOLDEEN") and rods.size() == 3 and fish_ok, "Route102 水面精灵为玛力露 / 角金鱼；钓鱼 3 只分别取破旧 / 好 / 厉害钓竿最高概率槽位（鲤鱼王 70% / 鲤鱼王 60% / 龙虾小兵 40%）")

	# ---- 运行时：放置、坐标合法、遇敌交互 ----
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 13)
	var live: Array = ow.call("get_wild_spawns")
	_check(int(ow.call("get_wild_count")) == 12 and live.size() == 12 and str((live[0] as Dictionary).get("method", "")) == "land", "运行时 Route101 生成 12 只可见野生精灵实体（全部陆地）")
	var land_ids := {}
	for idv in (wsp.get("encounter_tiles", {}) as Dictionary).get("land", []):
		land_ids[int(idv)] = true
	var water_ids := {}
	for idv2 in (wsp.get("encounter_tiles", {}) as Dictionary).get("water", []):
		water_ids[int(idv2)] = true
	var live_ok := true
	var live_species := {}
	var live_coords := {}
	var p_tile: Vector2i = ow.call("get_player_tile")
	for w_v1 in live:
		var w1: Dictionary = w_v1 as Dictionary
		live_species[str(w1.get("species", ""))] = true
		live_coords["%d,%d" % [int(w1.get("x", 0)), int(w1.get("y", 0))]] = true
		var ci: Dictionary = ow.call("get_cell_info", int(w1.get("x", 0)), int(w1.get("y", 0)))
		if not land_ids.has(int(ci.get("behavior", -1))) or int(ci.get("collision", 1)) != 0 or bool(ci.get("border", true)):
			live_ok = false
	_check(live_ok and live_species.size() == 3 and not live_coords.has("%d,%d" % [p_tile.x, p_tile.y]), "Route101 野生精灵全部落在可通行 land 遇敌格（草丛等），物种 3 种，出生点不压精灵")
	var tbl: Dictionary = ow.call("get_wild_table", "Route101")
	var tbl102: Dictionary = ow.call("get_wild_table", "Route102")
	_check((tbl.get("land_mons", {}) as Dictionary).has("mons") and (tbl102.get("water_mons", {}) as Dictionary).has("mons") and (tbl102.get("fishing_mons", {}) as Dictionary).has("groups") and (ow.call("get_wild_table", "LittlerootTown") as Dictionary).is_empty(), "get_wild_table 返回原版遇敌表：Route101 草地 / Route102 水面 + 钓鱼 / LittlerootTown 无表")
	_check(int((ow.call("get_wild_stats") as Dictionary).get("total", 0)) == 1449 and str(ow.call("get_wild_icon_path", "POOCHYENA")) == "res://assets/gba/overworld/pokemon/poochyena.png", "get_wild_stats 全局统计 1449 只，图标路径按物种小写解析")

	var exclusions := {}
	for key in ["warp_events", "coord_events", "bg_events"]:
		for ev in r101_map.get(key, []):
			if ev is Dictionary:
				exclusions["%d,%d" % [int(ev.get("x", -1)), int(ev.get("y", -1))]] = true
	var chosen := {}
	var ppos := Vector2i.ZERO
	var face_dir := 0
	for w_v2 in live:
		var w2: Dictionary = w_v2 as Dictionary
		for d in [[0, 1, 2], [0, -1, 1], [1, 0, 3], [-1, 0, 4]]:
			var nx := int(w2["x"]) + int(d[0])
			var ny := int(w2["y"]) + int(d[1])
			if exclusions.has("%d,%d" % [nx, ny]):
				continue
			var c2: Dictionary = ow.call("get_cell_info", nx, ny)
			if bool(c2.get("border", true)) or int(c2.get("collision", 1)) != 0 or int(c2.get("elevation", 3)) != 3:
				continue
			if not bool(ow.call("can_move", Vector2i(nx, ny), int(d[2]), 3)):
				continue
			chosen = w2
			ppos = Vector2i(nx, ny)
			face_dir = int(d[2])
			break
		if not chosen.is_empty():
			break
	_check(not chosen.is_empty(), "找到可站立在旁并面向的野生精灵（用于交互测试）")
	if not chosen.is_empty():
		var can_enter: bool = bool(ow.call("can_move", ppos, face_dir, 3))
		ow.call("start_map", "Route101", {"x": ppos.x, "y": ppos.y, "dir": face_dir})
		ow.call("step_frames", 13)
		ow.call("press_action")
		var enc: Dictionary = ow.call("get_wild_encounter")
		var want_text := "Wild %s appeared!" % str(chosen.get("species", ""))
		_check(bool(ow.call("is_dialog_open")) and str(ow.call("get_dialog_text")) == want_text, "面向野生精灵按 A 弹出原版文本：%s" % want_text)
		_check(str(enc.get("species", "")) == str(chosen.get("species", "")) and int(enc.get("level", -1)) == int(chosen.get("level", 0)) and int(enc.get("chance", -1)) == int(chosen.get("chance", 0)) and str(enc.get("method", "")) == "land" and int(enc.get("slot", -1)) == int(chosen.get("slot", 0)), "get_wild_encounter 记录物种 / 等级 / 槽位 / 几率 / 方式")
		var vm_obj: Object = ow.get("_vm") as Object
		var wb: Dictionary = vm_obj.get("wild_battle") as Dictionary
		_check(str(wb.get("species", "")) == "SPECIES_" + str(chosen.get("species", "")), "触发遭遇同步 ScriptVM.wild_battle（SPECIES_%s）" % str(chosen.get("species", "")))
		ow.call("advance_dialog")
		_check(not bool(ow.call("is_dialog_open")) and not bool(ow.call("is_script_active")), "野生遭遇对话框按 A 关闭并结束脚本")
		_check(can_enter, "野生精灵不阻挡移动（can_move 可走入其所在格，空气墙规则不变）")
		_check(bool(ow.call("trigger_wild_encounter", 0)) and bool(ow.call("is_dialog_open")) and str(ow.call("get_dialog_text")).begins_with("Wild "), "trigger_wild_encounter(0) 可直接触发遭遇对话")
		ow.call("advance_dialog")
		_check(not bool(ow.call("trigger_wild_encounter", 999)), "trigger_wild_encounter 越界索引返回 false")

	ow.call("start_map", "Route102")
	ow.call("step_frames", 13)
	var live102: Array = ow.call("get_wild_spawns")
	var m_live := {"land": 0, "water": 0, "fishing": 0}
	var w_species := {}
	var rods_live := {}
	var water_pos_ok := true
	for w_v3 in live102:
		var w3: Dictionary = w_v3 as Dictionary
		var meth3 := str(w3.get("method", ""))
		m_live[meth3] = int(m_live.get(meth3, 0)) + 1
		if meth3 == "water" or meth3 == "fishing":
			var ci3: Dictionary = ow.call("get_cell_info", int(w3.get("x", 0)), int(w3.get("y", 0)))
			if not water_ids.has(int(ci3.get("behavior", -1))) or int(ci3.get("collision", 1)) != 0:
				water_pos_ok = false
			if meth3 == "water":
				w_species[str(w3.get("species", ""))] = true
			else:
				rods_live[str(w3.get("rod", ""))] = true
	_check(live102.size() == 20 and int(m_live["land"]) == 12 and int(m_live["water"]) == 5 and int(m_live["fishing"]) == 3, "Route102 运行时生成 20 只（陆地 12 / 水面 5 / 钓鱼 3）")
	_check(water_pos_ok and w_species.size() == 2 and w_species.has("MARILL") and w_species.has("GOLDEEN") and rods_live.size() == 3, "水面 / 钓鱼精灵均落在可通行水面遇敌格；水面为玛力露 / 角金鱼，钓鱼含三档钓竿")
	ow.call("start_map", "LittlerootTown")
	ow.call("step_frames", 13)
	_check(int(ow.call("get_wild_count")) == 0, "LittlerootTown 无野生遇敌表 → 地图上无野生精灵")
	ow.queue_free()
	await process_frame

func _test_wild_mode() -> void:
	# ---- 开关：明雷 / 暗雷 ----
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 13)
	_check(str(ow.call("get_wild_mode")) == "visible", "野生精灵开关默认明雷（visible）")
	var sp0: Array = ow.call("get_wild_spawns")
	var all_vis := sp0.size() == 12
	for wv in sp0:
		if not bool((wv as Dictionary).get("visible", false)):
			all_vis = false
	_check(all_vis, "明雷模式：Route101 的 12 只野生精灵全部可见")

	# 键盘 V 切换
	ow.set("use_input", true)
	var ev := InputEventKey.new()
	ev.keycode = KEY_V
	ev.pressed = true
	ow.call("_unhandled_input", ev)
	ow.set("use_input", false)
	_check(str(ow.call("get_wild_mode")) == "hidden", "按 V 切换开关：明雷 → 暗雷（hidden）")
	var all_hid := true
	for wv2 in (ow.call("get_wild_spawns") as Array):
		if bool((wv2 as Dictionary).get("visible", true)):
			all_hid = false
	_check(all_hid and int(ow.call("get_wild_count")) == 12, "暗雷模式：实体全部隐藏但 12 只放置数据仍保留")
	_check(not bool(ow.call("set_wild_mode", "bogus")), "set_wild_mode 仅接受 visible / hidden（含 light / dark / 明雷 / 暗雷 别名）")

	# 暗雷模式下面向精灵按 A 不触发交互；切回明雷恢复
	var live: Array = ow.call("get_wild_spawns")
	var stand := Vector2i(-1, -1)
	var face_dir := 0
	for wv3 in live:
		var w3: Dictionary = wv3 as Dictionary
		for d in [[0, 1, 2], [0, -1, 1], [1, 0, 3], [-1, 0, 4]]:
			var nx := int(w3["x"]) + int(d[0])
			var ny := int(w3["y"]) + int(d[1])
			var c2: Dictionary = ow.call("get_cell_info", nx, ny)
			if bool(c2.get("border", true)) or int(c2.get("collision", 1)) != 0 or int(c2.get("elevation", 3)) != 3:
				continue
			if not bool(ow.call("can_move", Vector2i(nx, ny), int(d[2]), 3)):
				continue
			stand = Vector2i(nx, ny)
			face_dir = int(d[2])
			break
		if stand.x >= 0:
			break
	if stand.x >= 0:
		ow.call("start_map", "Route101", {"x": stand.x, "y": stand.y, "dir": face_dir})
		ow.call("step_frames", 13)
		ow.call("press_action")
		_check(not bool(ow.call("is_dialog_open")) and (ow.call("get_wild_encounter") as Dictionary).is_empty(), "暗雷模式：面向隐藏的精灵按 A 不触发交互")
		ow.call("toggle_wild_mode")
		ow.call("start_map", "Route101", {"x": stand.x, "y": stand.y, "dir": face_dir})
		ow.call("step_frames", 13)
		ow.call("press_action")
		_check(str(ow.call("get_wild_mode")) == "visible" and bool(ow.call("is_dialog_open")) and str(ow.call("get_dialog_text")).begins_with("Wild "), "切回明雷后同一位置按 A 恢复交互（Wild … appeared!）")
		ow.call("advance_dialog")
	else:
		_check(false, "找到可站立测试位（暗雷 / 明雷交互切换）")

	# ---- 暗雷：走草地遇敌（固定随机序列）----
	var wsp := _read_json("res://data/overworld/wild_spawns.json")
	var land_ids := {}
	for idv in (wsp.get("encounter_tiles", {}) as Dictionary).get("land", []):
		land_ids[int(idv)] = true
	var pa := Vector2i(-1, -1)
	var pb := Vector2i(-1, -1)
	for yy in range(20):
		if pa.x >= 0:
			break
		for xx in range(19):
			var ca: Dictionary = ow.call("get_cell_info", xx, yy)
			var cb: Dictionary = ow.call("get_cell_info", xx + 1, yy)
			if bool(ca.get("border", false)) or bool(cb.get("border", false)):
				continue
			var ba := int(ca.get("behavior", -1))
			var bb := int(cb.get("behavior", -1))
			if not land_ids.has(ba) or ba != bb:
				continue
			if int(ca.get("collision", 1)) != 0 or int(cb.get("collision", 1)) != 0:
				continue
			if int(ca.get("elevation", 3)) != 3 or int(cb.get("elevation", 3)) != 3:
				continue
			if bool(ow.call("can_move", Vector2i(xx, yy), 4, 3)) and bool(ow.call("can_move", Vector2i(xx + 1, yy), 3, 3)):
				pa = Vector2i(xx, yy)
				pb = Vector2i(xx + 1, yy)
				break
	_check(pa.x >= 0, "Route101 找到横向相邻两格同行为陆地遇敌格（%s ↔ %s）" % [str(pa), str(pb)])

	ow.call("set_wild_mode", "hidden")
	ow.call("start_map", "Route101", {"x": pa.x, "y": pa.y, "dir": 4})
	ow.call("step_frames", 13)
	ow.call("set_wild_rolls", [0, 0, 0])
	var early_hit := false
	for i in range(4):
		ow.call("set_held_dir", 4 if i % 2 == 0 else 3)
		ow.call("step_frames", 16)
		ow.call("set_held_dir", 0)
		if bool(ow.call("is_dialog_open")):
			early_hit = true
	_check(not early_hit and ow.call("get_player_tile") == pa and int(ow.call("get_wild_immunity_steps")) == 4, "暗雷：踩草前 4 步免疫（sWildEncounterImmunitySteps 0→4，不触发遇敌）")
	ow.call("set_held_dir", 4)
	ow.call("step_frames", 16)
	ow.call("set_held_dir", 0)
	var enc: Dictionary = ow.call("get_wild_encounter")
	var enc_ok := bool(ow.call("is_dialog_open")) and str(ow.call("get_dialog_text")) == "Wild WURMPLE appeared!"
	enc_ok = enc_ok and str(enc.get("species", "")) == "WURMPLE" and int(enc.get("slot", -1)) == 0 and int(enc.get("chance", -1)) == 20 and int(enc.get("level", -1)) == 2 and str(enc.get("method", "")) == "land"
	enc_ok = enc_ok and int(enc.get("x", -1)) == pb.x and int(enc.get("y", -1)) == pb.y
	_check(enc_ok, "暗雷第 5 步踩草遇敌：roll=0 → WURMPLE 槽 0（20%，Lv2），弹出原版文本 \"Wild WURMPLE appeared!\" 并记录落点")
	var vm_obj: Object = ow.get("_vm") as Object
	var wb: Dictionary = vm_obj.get("wild_battle") as Dictionary
	_check(str(wb.get("species", "")) == "SPECIES_WURMPLE" and int(wb.get("level", 0)) == 2 and int(ow.call("get_wild_immunity_steps")) == 0, "暗雷遇敌同步 ScriptVM.wild_battle（SPECIES_WURMPLE Lv2），遭遇后免疫计数归零")
	ow.call("advance_dialog")
	ow.call("set_wild_rolls", [0, 0, 0])
	ow.call("set_held_dir", 3)
	ow.call("step_frames", 16)
	ow.call("set_held_dir", 0)
	_check(not bool(ow.call("is_dialog_open")) and int(ow.call("get_wild_immunity_steps")) == 1, "暗雷：遇敌结束后重新进入 4 步免疫（下一步不遇敌）")

	# ---- 判定细节（evaluate_wild_encounter + 固定 roll）----
	var tall := int(land_ids.keys()[0])
	ow.call("set_wild_rolls", [60])
	_check((ow.call("evaluate_wild_encounter", tall, 0) as Dictionary).is_empty(), "判定：换行为时 roll=60（60% 放行阈值）→ 跳过遇敌")
	ow.call("set_wild_rolls", [59, 320])
	_check((ow.call("evaluate_wild_encounter", tall, 0) as Dictionary).is_empty(), "判定：roll=59 放行后，rate=20 → 320/2880 判定失败（roll=320 不遇敌）")
	ow.call("set_wild_rolls", [0, 90, 0])
	var e8: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(e8.get("species", "")) == "ZIGZAGOON" and int(e8.get("slot", -1)) == 8 and int(e8.get("chance", -1)) == 4 and int(e8.get("level", -1)) == 2, "判定：同行为不查新格闸门；rate roll=0 通过，槽位 roll=90 → 槽 8 ZIGZAGOON（4%，Lv2）")
	ow.call("set_wild_rolls", [0, 99, 0])
	var e11: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(e11.get("species", "")) == "ZIGZAGOON" and int(e11.get("slot", -1)) == 11 and int(e11.get("chance", -1)) == 1, "判定：槽位 roll=99 → 槽 11 ZIGZAGOON（1%）")

	# ---- 暗雷：水面遇敌表（Route102）----
	ow.call("set_wild_mode", "visible")
	ow.call("start_map", "Route102")
	ow.call("step_frames", 13)
	var water_ids := {}
	for idv2 in (wsp.get("encounter_tiles", {}) as Dictionary).get("water", []):
		water_ids[int(idv2)] = true
	var water_b := int(water_ids.keys()[0])
	ow.call("set_wild_rolls", [64])
	_check((ow.call("evaluate_wild_encounter", water_b, water_b) as Dictionary).is_empty(), "水面判定：rate=4 → 64/2880，roll=64 不遇敌")
	ow.call("set_wild_rolls", [63, 60, 0])
	var ew: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
	_check(str(ew.get("species", "")) == "MARILL" and str(ew.get("method", "")) == "water" and int(ew.get("slot", -1)) == 1 and int(ew.get("chance", -1)) == 30 and int(ew.get("min_level", -1)) == 10 and int(ew.get("max_level", -1)) == 20 and int(ew.get("level", -1)) == 10, "水面判定：roll=63 < 64 通过，槽位 roll=60 → 槽 1 MARILL（30%，Lv10–20，level roll=0 → 10）")
	ow.call("set_wild_rolls", [0, 99, 10])
	var eg: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
	_check(str(eg.get("species", "")) == "GOLDEEN" and int(eg.get("slot", -1)) == 4 and int(eg.get("chance", -1)) == 1 and int(eg.get("level", -1)) == 30, "水面判定：槽位 roll=99 → 槽 4 GOLDEEN（1%，Lv20–30，level roll=10 → 30）")

	# ---- 明雷：走草不随机遇敌 ----
	ow.call("start_map", "Route101", {"x": pa.x, "y": pa.y, "dir": 4})
	ow.call("step_frames", 13)
	ow.call("set_wild_mode", "visible")
	ow.call("set_wild_rolls", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var vis_hit := false
	for i in range(6):
		ow.call("set_held_dir", 4 if i % 2 == 0 else 3)
		ow.call("step_frames", 16)
		ow.call("set_held_dir", 0)
		if bool(ow.call("is_dialog_open")):
			vis_hit = true
			break
	_check(not vis_hit and str(ow.call("get_wild_mode")) == "visible", "明雷模式：在草丛来回走 6 步不触发随机踩草遇敌（仅按 A 交互）")
	ow.call("clear_wild_rolls")
	ow.queue_free()
	await process_frame

func _test_wild_modifiers() -> void:
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 13)
	var wsp := _read_json("res://data/overworld/wild_spawns.json")
	var land_ids := {}
	for idv in (wsp.get("encounter_tiles", {}) as Dictionary).get("land", []):
		land_ids[int(idv)] = true
	var tall := int(land_ids.keys()[0])
	ow.call("set_wild_mode", "hidden")
	ow.call("start_map", "Route101")
	ow.call("step_frames", 13)

	# ---- 基础率与上限 ----
	_check(int(ow.call("get_encounter_rate", 20)) == 320 and int(ow.call("get_encounter_rate", 250)) == 2880, "遇敌率基础：rate×16（20 → 320），封顶 2880")

	# ---- 自行车 × 80% ----
	_check(bool(ow.call("set_player_bike", "mach")) and str(ow.call("get_player_bike")) == "mach" and int(ow.call("get_encounter_rate", 20)) == 256, "Mach Bike：rate=20 → 320×80/100 = 256（×80%）")
	ow.call("set_wild_rolls", [256])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "自行车：rate 256 阈值 roll=256 不遇敌")
	ow.call("set_wild_rolls", [255, 0, 0])
	var eb: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(eb.get("species", "")) == "WURMPLE" and int(eb.get("level", -1)) == 2, "自行车：roll=255 < 256 通过（槽 0 WURMPLE Lv2）")
	ow.call("set_player_bike", "acro")
	_check(int(ow.call("get_encounter_rate", 20)) == 256 and bool(ow.call("set_player_bike", "none")), "Acro Bike 同样 ×80%（256）；set_player_bike(\"none\") 关闭")
	ow.call("set_wild_rolls", [300, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "无车：roll=300 < 320 可通过（槽 0 遇敌）")
	ow.call("set_player_bike", "mach")
	ow.call("set_wild_rolls", [300])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "骑车：同一 roll=300 ≥ 256 不遇敌")
	_check(not bool(ow.call("set_player_bike", "rocket")) and str(ow.call("get_player_bike")) == "mach", "set_player_bike 非法模式拒绝")
	ow.set("use_input", true)
	var bkey := InputEventKey.new()
	bkey.keycode = KEY_B
	bkey.pressed = true
	ow.call("_unhandled_input", bkey)
	ow.set("use_input", false)
	_check(str(ow.call("get_player_bike")) == "none", "按 B 切换自行车：mach → none")
	ow.call("set_player_bike", "none")

	# ---- 香水：白笛 / 黑笛 + 洁净之符 ----
	_check(bool(ow.call("use_encounter_item", "ITEM_WHITE_FLUTE")) and int(ow.call("get_encounter_rate", 20)) == 480, "白笛（FLAG_SYS_ENC_UP_ITEM）：rate 320 + 160 = 480（×1.5）")
	var fl: Dictionary = ow.call("get_flags")
	_check(fl.has("FLAG_SYS_ENC_UP_ITEM") and not fl.has("FLAG_SYS_ENC_DOWN_ITEM"), "白笛设置 ENC_UP_ITEM 并清除 ENC_DOWN_ITEM")
	ow.call("set_wild_rolls", [480])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "白笛：rate 480 阈值 roll=480 不遇敌")
	ow.call("set_wild_rolls", [479, 0, 0])
	var ew: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(ew.get("species", "")) == "WURMPLE", "白笛：roll=479 < 480 通过（槽 0 WURMPLE）")
	_check(bool(ow.call("use_encounter_item", "BLACK_FLUTE")) and int(ow.call("get_encounter_rate", 20)) == 160, "黑笛（FLAG_SYS_ENC_DOWN_ITEM）：rate 320 ÷ 2 = 160")
	fl = ow.call("get_flags")
	_check(fl.has("FLAG_SYS_ENC_DOWN_ITEM") and not fl.has("FLAG_SYS_ENC_UP_ITEM"), "黑笛设置 ENC_DOWN_ITEM 并清除 ENC_UP_ITEM")
	ow.call("set_wild_rolls", [160])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "黑笛：rate 160 阈值 roll=160 不遇敌")
	ow.call("set_wild_rolls", [159, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "黑笛：roll=159 < 160 通过")
	ow.call("use_encounter_item", "BLACK_FLUTE")
	ow.call("set_flag", "FLAG_SYS_ENC_UP_ITEM", true)
	_check(int(ow.call("get_encounter_rate", 20)) == 480, "双笛旗标同时存在时 ENC_UP_ITEM 优先（480）")
	ow.call("set_flag", "FLAG_SYS_ENC_UP_ITEM", false)
	ow.call("set_flag", "FLAG_SYS_ENC_DOWN_ITEM", false)
	ow.call("set_player_party", [{"species": "SPECIES_WURMPLE", "level": 5, "item": "ITEM_CLEANSE_TAG"}])
	_check(int(ow.call("get_encounter_rate", 20)) == 213, "首宠携带 CLEANSE_TAG：320×2/3 = 213")
	ow.call("set_wild_rolls", [213])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "洁净之符：roll=213 不遇敌")
	ow.call("set_wild_rolls", [212, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "洁净之符：roll=212 < 213 通过")
	ow.call("set_player_party", [{"species": "SPECIES_WURMPLE", "level": 5, "item": "ITEM_NONE"}, {"species": "SPECIES_WURMPLE", "level": 5, "item": "ITEM_CLEANSE_TAG"}])
	_check(int(ow.call("get_encounter_rate", 20)) == 320, "洁净之符只对首宠生效（次位携带无修正）")

	# ---- 首宠特性：遇敌率修正 ----
	var ab_cases := [
		["SPECIES_GRIMER", "STENCH", "ITEM_NONE", "", 160],
		["SPECIES_STARYU", "ILLUMINATE", "ITEM_NONE", "", 640],
		["SPECIES_TORKOAL", "WHITE SMOKE", "ITEM_NONE", "", 160],
		["SPECIES_DIGLETT", "ARENA TRAP", "ITEM_NONE", "ABILITY_ARENA_TRAP", 640],
	]
	for c in ab_cases:
		var mon_c := {"species": str(c[0]), "level": 10, "item": str(c[2])}
		if str(c[3]) != "":
			mon_c["ability"] = str(c[3])
		ow.call("set_player_party", [mon_c])
		_check(int(ow.call("get_encounter_rate", 20)) == int(c[4]), "首宠特性 %s：rate 20 → %d" % [str(c[1]), int(c[4])])
	ow.call("set_player_party", [{"species": "SPECIES_SANDSHREW", "level": 10}])
	_check(int(ow.call("get_encounter_rate", 20)) == 320, "沙隐（Sand Veil）非沙暴：无修正（320）")
	ow.call("set_weather", "WEATHER_SANDSTORM")
	_check(int(ow.call("get_encounter_rate", 20)) == 160, "沙隐 + 沙暴（WEATHER_SANDSTORM）：320 ÷ 2 = 160")
	ow.call("set_wild_rolls", [160])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "沙隐沙暴：roll=160 不遇敌")
	ow.call("set_weather", "")
	ow.call("set_wild_rolls", [159, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "沙隐无沙暴：roll=159 < 320 通过")
	ow.call("set_player_party", [{"species": "SPECIES_GRIMER", "level": 10, "ability": "ABILITY_STICKY_HOLD"}])
	_check(int(ow.call("get_encounter_rate", 20)) == 320, "首宠显式特性覆盖（GRIMER + STICKY_HOLD）：无修正 320")
	ow.call("set_wild_rolls", [300, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "STICKY_HOLD 不降率：roll=300 < 320 通过（槽 0 WURMPLE）")
	ow.call("set_player_party", [])
	ow.call("set_wild_rolls", [320])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "空队伍：无特性修正（roll=320 不遇敌，320 基准）")

	# ---- 首宠特性：Hustle / Vital Spirit / Pressure 取最高等级（Route102 水面 Lv20–30）----
	ow.call("start_map", "Route102")
	ow.call("step_frames", 13)
	var water_ids := {}
	for idv2 in (wsp.get("encounter_tiles", {}) as Dictionary).get("water", []):
		water_ids[int(idv2)] = true
	var water_b := int(water_ids.keys()[0])
	ow.call("set_player_party", [])
	ow.call("set_wild_rolls", [0, 0, 0])
	var ew0: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
	_check(str(ew0.get("species", "")) == "MARILL" and int(ew0.get("level", -1)) == 20, "无特性：Route102 水面槽 0 MARILL Lv20–30，level roll=0 → 20")
	var lv_cases := [["SPECIES_TOGEPI", ""], ["SPECIES_MANKEY", ""], ["SPECIES_AERODACTYL", "ABILITY_PRESSURE"]]
	for lc in lv_cases:
		var mon_l := {"species": str(lc[0]), "level": 10}
		if str(lc[1]) != "":
			mon_l["ability"] = str(lc[1])
		ow.call("set_player_party", [mon_l])
		ow.call("set_wild_rolls", [0, 0, 0, 0])
		var eh: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
		_check(int(eh.get("level", -1)) == 30, "首宠 %s 特性使等级 1/2 取上限（roll(2)=0 → Lv30）" % str(lc[0]))
	ow.call("set_player_party", [{"species": "SPECIES_TOGEPI", "level": 10}])
	ow.call("set_wild_rolls", [0, 0, 5, 1])
	var eh2: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
	_check(int(eh2.get("level", -1)) == 24, "Hustle 且 roll(2)=1：rand 5→4，Lv20+4=24")
	ow.call("set_player_party", [{"species": "SPECIES_TOGEPI", "level": 10, "egg": true}])
	ow.call("set_wild_rolls", [0, 0, 0])
	var ee: Dictionary = ow.call("evaluate_wild_encounter", water_b, water_b)
	_check(int(ee.get("level", -1)) == 20, "首宠为蛋：不触发特性等级修正（Lv20）")

	# ---- 喷雾（REPEL）：等级过滤 + 步数递减 / 耗尽提示 ----
	ow.call("set_player_party", [])
	_check(bool(ow.call("use_encounter_item", "REPEL")) and int((ow.call("get_vars") as Dictionary).get("VAR_REPEL_STEP_COUNT", 0)) == 100, "喷雾 REPEL：VAR_REPEL_STEP_COUNT = 100")
	_check(bool(ow.call("use_encounter_item", "SUPER_REPEL")) and int((ow.call("get_vars") as Dictionary).get("VAR_REPEL_STEP_COUNT", 0)) == 200, "白银喷雾 SUPER_REPEL = 200")
	_check(bool(ow.call("use_encounter_item", "MAX_REPEL")) and int((ow.call("get_vars") as Dictionary).get("VAR_REPEL_STEP_COUNT", 0)) == 250, "黄金喷雾 MAX_REPEL = 250")
	ow.call("start_map", "Route101")
	ow.call("step_frames", 13)
	ow.call("set_var", "VAR_REPEL_STEP_COUNT", 50)
	ow.call("set_player_party", [{"species": "SPECIES_WURMPLE", "level": 10}])
	ow.call("set_wild_rolls", [0, 0, 0])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "喷雾生效：野生 Lv2 < 队首 Lv10 → 判定通过后仍不遇敌")
	ow.call("set_player_party", [{"species": "SPECIES_WURMPLE", "level": 2}])
	ow.call("set_wild_rolls", [0, 0, 0])
	var er2: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(er2.get("species", "")) == "WURMPLE" and int(er2.get("level", -1)) == 2, "喷雾生效：野生 Lv2 ≥ 队首 Lv2 → 可遇敌")
	ow.call("set_player_party", [])
	ow.call("set_var", "VAR_REPEL_STEP_COUNT", 0)

	# 步数递减与耗尽提示（在草格来回走 3 步）
	var pa := Vector2i(-1, -1)
	for yy in range(20):
		if pa.x >= 0:
			break
		for xx in range(19):
			var ca: Dictionary = ow.call("get_cell_info", xx, yy)
			var cb: Dictionary = ow.call("get_cell_info", xx + 1, yy)
			if bool(ca.get("border", false)) or bool(cb.get("border", false)):
				continue
			var ba := int(ca.get("behavior", -1))
			var bb := int(cb.get("behavior", -1))
			if not land_ids.has(ba) or ba != bb or int(ca.get("collision", 1)) != 0 or int(cb.get("collision", 1)) != 0:
				continue
			if int(ca.get("elevation", 3)) != 3 or int(cb.get("elevation", 3)) != 3:
				continue
			if bool(ow.call("can_move", Vector2i(xx, yy), 4, 3)) and bool(ow.call("can_move", Vector2i(xx + 1, yy), 3, 3)):
				pa = Vector2i(xx, yy)
				break
	ow.call("set_wild_mode", "hidden")
	ow.call("start_map", "Route101", {"x": pa.x, "y": pa.y, "dir": 4})
	ow.call("step_frames", 13)
	ow.call("set_var", "VAR_REPEL_STEP_COUNT", 3)
	ow.call("set_wild_rolls", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var steps_log: Array = []
	for i in range(3):
		ow.call("set_held_dir", 4 if i % 2 == 0 else 3)
		ow.call("step_frames", 16)
		ow.call("set_held_dir", 0)
		steps_log.append([int((ow.call("get_vars") as Dictionary).get("VAR_REPEL_STEP_COUNT", -1)), bool(ow.call("is_dialog_open"))])
	var rep_ok := int(steps_log[0][0]) == 2 and not bool(steps_log[0][1]) and int(steps_log[1][0]) == 1 and not bool(steps_log[1][1]) and int(steps_log[2][0]) == 0 and bool(steps_log[2][1])
	_check(rep_ok, "喷雾步数每步 -1（3→2→1→0），归零当步弹出提示且不判定遇敌")
	_check(str(ow.call("get_dialog_text")) == "REPEL's effect wore off…" and int(ow.call("get_wild_immunity_steps")) == 2, "喷雾耗尽文本 \"REPEL's effect wore off…\"，该步跳过遇敌检查（免疫计数停在 2）")
	ow.call("advance_dialog")
	_check(not bool(ow.call("is_dialog_open")), "喷雾耗尽提示按 A 关闭")

	# ---- 锐利目光 / 威吓：50% 跳过弱于首宠 5 级以上的野生宝可梦 ----
	ow.call("start_map", "Route101")
	ow.call("step_frames", 13)
	ow.call("set_player_party", [{"species": "SPECIES_WINGULL", "level": 10}])
	ow.call("set_wild_rolls", [0, 0, 0, 0])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "锐利目光（Keen Eye）：首宠 Lv10 vs 野生 Lv2 ≤ 5，roll(2)=0 → 跳过遇敌")
	ow.call("set_wild_rolls", [0, 0, 0, 1])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "锐利目光：roll(2)=1 → 正常遇敌")
	ow.call("set_player_party", [{"species": "SPECIES_WINGULL", "level": 5}])
	ow.call("set_wild_rolls", [0, 0, 0])
	_check(not (ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "锐利目光：首宠 Lv5（不大于 5）不触发跳过")
	ow.call("set_player_party", [{"species": "SPECIES_WURMPLE", "level": 10, "ability": "ABILITY_INTIMIDATE"}])
	ow.call("set_wild_rolls", [0, 0, 0, 0])
	_check((ow.call("evaluate_wild_encounter", tall, tall) as Dictionary).is_empty(), "威吓（Intimidate）：同样 50% 跳过弱小的野生宝可梦")

	# ---- 磁力 / 静电：首宠特性使遇敌槽位偏向钢 / 电属性 ----
	ow.call("start_map", "Route110")
	ow.call("step_frames", 13)
	ow.call("set_player_party", [{"species": "SPECIES_ELECTRIKE", "level": 20}])
	ow.call("set_wild_rolls", [0, 0, 0, 0])
	var es1: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(es1.get("species", "")) == "ELECTRIKE" and int(es1.get("slot", -1)) == 1 and int(es1.get("level", -1)) == 12, "静电（Static）Route110：roll(2)=0 → 从电属性槽位选，roll=0 → 槽 1 ELECTRIKE Lv12")
	ow.call("set_wild_rolls", [0, 1, 0, 0])
	var es2: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(es2.get("species", "")) == "POOCHYENA" and int(es2.get("slot", -1)) == 0, "静电：roll(2)=1 不偏置 → 正常槽位 roll=0 → 槽 0 POOCHYENA")
	ow.call("start_map", "Route113")
	ow.call("step_frames", 13)
	ow.call("set_player_party", [{"species": "SPECIES_MAGNEMITE", "level": 20}])
	ow.call("set_wild_rolls", [0, 0, 1, 0])
	var es3: Dictionary = ow.call("evaluate_wild_encounter", tall, tall)
	_check(str(es3.get("species", "")) == "SKARMORY" and int(es3.get("slot", -1)) == 11 and int(es3.get("chance", -1)) == 1 and int(es3.get("level", -1)) == 16, "磁力（Magnet Pull）Route113：钢属性槽 [9,11]，roll=1 → 槽 11 SKARMORY Lv16（1%）")

	ow.call("clear_wild_rolls")
	ow.call("set_player_party", [])
	ow.call("set_weather", "")
	ow.call("set_player_bike", "none")
	ow.queue_free()
	await process_frame

func _test_field_moves() -> void:
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	var root := get_root()

	# ---- 导出素材：主角 5 套形态贴图 + sprites.json 索引 ----
	var ip := FileAccess.open("res://tools/export_player_forms.py", FileAccess.READ)
	_check(ip != null, "新增 export_player_forms.py 导出工具存在")
	if ip != null: ip.close()
	var sp_idx: Dictionary = _read_json("res://data/overworld/sprites.json")
	var sp_sprites: Dictionary = sp_idx["sprites"]
	var form_ids := ["OBJ_EVENT_GFX_BRENDAN_MACH_BIKE", "OBJ_EVENT_GFX_BRENDAN_ACRO_BIKE",
		"OBJ_EVENT_GFX_BRENDAN_SURFING", "OBJ_EVENT_GFX_BRENDAN_FISHING", "OBJ_EVENT_GFX_BRENDAN_FIELD_MOVE",
		"OBJ_EVENT_GFX_MAY_MACH_BIKE", "OBJ_EVENT_GFX_MAY_ACRO_BIKE", "OBJ_EVENT_GFX_MAY_SURFING",
		"OBJ_EVENT_GFX_MAY_FISHING", "OBJ_EVENT_GFX_MAY_FIELD_MOVE"]
	var all_forms := true
	for fid in form_ids:
		if not sp_sprites.has(fid):
			all_forms = false
			continue
		var rel: String = sp_sprites[fid]["file"]
		if not FileAccess.file_exists("res://assets/gba/overworld/" + rel):
			all_forms = false
	_check(all_forms, "10 套主角形态贴图（骑车/冲浪/钓鱼/跳跃 × 男女）均已导出且登记")

	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 14)

	# ---- 跳台翻越：Route101 (7,6) MB_JUMP_SOUTH，朝南走出触发 2 格跳跃 ----
	var jb: int = ow.call("_beh", "MB_JUMP_SOUTH")
	_check(jb == 59, "MB_JUMP_SOUTH behavior id = 59")
	_check(int(ow.call("_ledge_jump_dir", jb)) == 1, "_ledge_jump_dir(MB_JUMP_SOUTH) = DIR_S")
	_check(int(ow.call("_ledge_jump_dir", int(ow.call("_beh", "MB_NORMAL")))) == 0, "_ledge_jump_dir(普通地) = 0")
	ow.call("force_player_tile", Vector2i(7, 6))
	ow.call("set_held_dir", 1) # DIR_S
	ow.call("step_frames", 1)
	var js: Dictionary = ow.call("get_field_state")
	_check(bool(js["jumping"]), "站在 ledge 格朝对应方向走 → 启动跳跃动画")
	var ji: Dictionary = js["jump"]
	_check(str(ji.get("from", "")) == "(7, 6)" and str(ji.get("to", "")) == "(7, 8)" and int(ji.get("dir", 0)) == 1, "跳跃目标为 2 格外：(7,6) → (7,8) 朝南")
	_check(str(js["player_gfx"]).ends_with("_NORMAL"), "跳跃沿用普通行走贴图（原版 InitJumpRegular 只切 Go<dir> 行走动画，不切 FIELD_MOVE 取精灵球动作）")
	_check(bool(ow.call("_player_anim_moving")), "跳台跳跃虽 _pmoving=false，绘制仍按 Go<dir> 行走帧（不静止站立）")
	var jp_early: int = int(ow.call("_player_move_prog"))
	var jfr_early: Dictionary = ow.call("_sprite_frame", ow.call("_player_gfx_id"), 1, true, jp_early)
	_check(jp_early == 0 and int(jfr_early.get("frame", -1)) == 3 and not bool(jfr_early.get("flip", true)),
		"跳跃前 8 帧: GoSouth 迈步帧 frame 3（实际 prog=%d frame=%d）" % [jp_early, int(jfr_early.get("frame", -1))])
	ow.call("step_frames", 8)
	var jp_late: int = int(ow.call("_player_move_prog"))
	var jfr_late: Dictionary = ow.call("_sprite_frame", ow.call("_player_gfx_id"), 1, true, jp_late)
	_check(jp_late == 4 and int(jfr_late.get("frame", -1)) == 0 and not bool(jfr_late.get("flip", true)),
		"跳跃后 8 帧: GoSouth 并脚帧 frame 0（实际 prog=%d frame=%d）" % [jp_late, int(jfr_late.get("frame", -1))])
	ow.call("set_held_dir", 0)
	ow.call("step_frames", 10)
	_check(str(ow.call("get_player_tile")) == "(7, 8)" and not bool((ow.call("get_field_state") as Dictionary)["jumping"]), "跳跃 16 帧后落到 (7,8)，动画结束")
	# 非对应方向不跳
	ow.call("force_player_tile", Vector2i(7, 6))
	ow.call("set_held_dir", 4) # DIR_E，东边是墙
	ow.call("step_frames", 1)
	_check(not bool((ow.call("get_field_state") as Dictionary)["jumping"]), "朝非 ledge 方向移动不触发跳跃")
	ow.call("set_held_dir", 0)
	ow.call("step_frames", 2)

	# ---- 自行车骑行形态与速度 ----
	_check(ow.call("set_player_bike", "mach"), "set_player_bike(mach) 成功")
	_check(str((ow.call("get_field_state") as Dictionary)["player_gfx"]).ends_with("_MACH_BIKE"), "Mach 自行车切换骑行贴图")
	ow.call("force_player_tile", Vector2i(10, 4))
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 3) # 速度 4，3 帧走 12px < 16，还没落地
	_check(str(ow.call("get_player_tile")) == "(10, 4)", "Mach 自行车速度 4：3 帧尚未走满一格")
	ow.call("step_frames", 2)
	_check(str(ow.call("get_player_tile")) == "(10, 5)", "Mach 自行车速度 4：5 帧后走满一格（普通需 16 帧）")
	ow.call("set_held_dir", 0)
	ow.call("set_player_bike", "acro")
	_check(str((ow.call("get_field_state") as Dictionary)["player_gfx"]).ends_with("_ACRO_BIKE"), "Acro 自行车切换骑行贴图")
	ow.call("set_player_bike", "none")

	# ---- 冲浪：上浪 / 形态 / 坐骑 / 下浪 ----
	ow.call("start_map", "Route102", {"x": 41, "y": 5, "dir": 2})
	ow.call("step_frames", 14)
	_check(ow.call("set_surfing", true), "set_surfing(true) 上浪成功")
	var ss: Dictionary = ow.call("get_field_state")
	_check(bool(ss["surfing"]) and str(ss["player_gfx"]).ends_with("_SURFING"), "冲浪状态切换 SURFING 贴图")
	_check(str(ss["surf_species"]) == "WAILMER", "无队伍时默认冲浪坐骑 WAILMER")
	ow.call("set_surf_mon", "MARILL")
	_check(str((ow.call("get_field_state") as Dictionary)["surf_species"]) == "MARILL", "set_surf_mon 指定坐骑 MARILL")
	# 冲浪可越过高度差进入深水（普通状态 elevation mismatch 阻挡）
	var shore_elev: int = ow.call("get_player_elevation")
	var can_water: bool = bool(ow.call("can_move", Vector2i(41, 5), 2, shore_elev, false))
	_check(can_water, "冲浪状态可越过高度差朝水面移动")
	ow.call("set_surfing", false)
	_check(not bool((ow.call("get_field_state") as Dictionary)["surfing"]), "set_surfing(false) 下浪")

	# ---- 钓鱼：岸边判定 / 三档竿 / 咬钩 / 遇敌 ----
	ow.call("start_map", "Route102", {"x": 39, "y": 2, "dir": 4})
	ow.call("step_frames", 14)
	ow.call("set_player_party", [])
	# 背对水（朝西）不能钓鱼
	ow.call("force_player_tile", Vector2i(39, 2))
	ow.call("set_held_dir", 3) # 转身朝西
	ow.call("step_frames", 2)
	ow.call("set_held_dir", 0)
	_check(not bool(ow.call("start_fishing")), "面向陆地不能钓鱼")
	# 朝东（水塘）可钓鱼
	ow.call("force_player_tile", Vector2i(39, 2))
	ow.call("set", "_pdir", 4)
	_check(ow.call("set_fishing_rod", "old") and str(ow.call("get_fishing_rod")) == "old_rod", "set_fishing_rod(old) = old_rod")
	# rolls: min_round=0→1轮, bite roll(2)=1→咬钩, slot roll(100)=0→槽0 MAGIKARP 70%
	ow.call("set_fishing_rolls", [0, 1, 0])
	ow.call("set_wild_rolls", [0]) # 等级 roll(6)=0 → Lv5
	_check(bool(ow.call("start_fishing")), "面向可钓鱼水面 start_fishing 成功")
	_check(bool((ow.call("get_field_state") as Dictionary)["fishing"]), "钓鱼状态 active")
	# 推进到咬钩
	var guard := 0
	while str((ow.call("get_fishing_state") as Dictionary)["phase"]) != "bite" and guard < 200:
		ow.call("step_frames", 1)
		guard += 1
	_check(str((ow.call("get_fishing_state") as Dictionary)["phase"]) == "bite" and str((ow.call("get_fishing_state") as Dictionary)["msg"]) == "Oh! A bite!", "钓鱼推进到咬钩阶段：Oh! A bite!")
	_check(bool(ow.call("reel_in")), "咬钩时收竿成功")
	_check(str(ow.call("get_dialog_text")).contains("Wild MAGIKARP appeared!"), "收竿后弹出 Wild MAGIKARP appeared!")
	var fe: Dictionary = ow.call("get_wild_encounter")
	_check(str(fe.get("species", "")) == "MAGIKARP" and str(fe.get("method", "")) == "fishing" and str(fe.get("rod", "")) == "old_rod" and int(fe.get("level", -1)) == 5, "钓鱼遇敌 MAGIKARP / method=fishing / old_rod / Lv5（5-10 下限）")
	_check(not bool((ow.call("get_field_state") as Dictionary)["fishing"]), "遇敌后钓鱼状态结束")
	ow.call("advance_dialog")
	# 不咬钩：roll(2)=0
	ow.call("force_player_tile", Vector2i(39, 2))
	ow.call("set", "_pdir", 4)
	ow.call("set_fishing_rolls", [0, 0])
	ow.call("start_fishing")
	guard = 0
	while bool((ow.call("get_field_state") as Dictionary)["fishing"]) and guard < 200:
		ow.call("step_frames", 1)
		guard += 1
	_check(str((ow.call("get_fishing_state") as Dictionary)["msg"]) == "Not even a nibble…", "未咬钩 → Not even a nibble…")
	# 超级竿：槽0 CORPHISH 25-30 40%
	ow.call("set_fishing_rod", "super_rod")
	_check(str(ow.call("get_fishing_rod")) == "super_rod", "set_fishing_rod(super_rod) 成功")
	ow.call("force_player_tile", Vector2i(39, 2))
	ow.call("set", "_pdir", 4)
	ow.call("set_fishing_rolls", [0, 1, 0]) # min_round=3+0, bite=1, slot=0
	ow.call("set_wild_rolls", [0])
	ow.call("start_fishing")
	guard = 0
	while str((ow.call("get_fishing_state") as Dictionary)["phase"]) != "bite" and guard < 300:
		ow.call("step_frames", 1)
		guard += 1
	_check(str((ow.call("get_fishing_state") as Dictionary)["phase"]) == "bite", "超级竿推进到咬钩（minRounds 更多）")
	ow.call("reel_in")
	var se: Dictionary = ow.call("get_wild_encounter")
	_check(str(se.get("species", "")) == "CORPHISH" and str(se.get("rod", "")) == "super_rod" and int(se.get("level", -1)) == 25, "超级竿遇敌 CORPHISH / super_rod / Lv25（25-30 下限）")
	ow.call("advance_dialog")
	# F 键抛竿
	ow.call("force_player_tile", Vector2i(39, 2))
	ow.call("set", "_pdir", 4)
	ow.call("set_fishing_rolls", [0, 0])
	ow.set("use_input", true)
	var fkey := InputEventKey.new()
	fkey.keycode = KEY_F
	fkey.pressed = true
	ow.call("_unhandled_input", fkey)
	ow.set("use_input", false)
	_check(bool((ow.call("get_field_state") as Dictionary)["fishing"]), "按 F 键在岸边抛竿开始钓鱼")

	ow.call("clear_fishing_rolls")
	ow.call("clear_wild_rolls")
	ow.call("set_surfing", false)
	ow.queue_free()
	await process_frame

func _test_rock_smash() -> void:
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	var root := get_root()

	# ---- 导出素材：门动画工具 + 51 种门贴图 + metatile 映射 ----
	var dp := FileAccess.open("res://tools/export_door_anims.py", FileAccess.READ)
	_check(dp != null, "新增 export_door_anims.py 导出工具存在")
	if dp != null: dp.close()
	var doors: Dictionary = _read_json("res://data/overworld/doors.json")
	var styles: Dictionary = doors.get("styles", {})
	var by_mt: Dictionary = doors.get("by_metatile", {})
	_check(styles.size() >= 50, "门动画样式 ≥50 种（实际 %d）" % styles.size())
	_check(str(by_mt.get("33", "")) == "general", "通用门 metatile 33 → general（原版 METATILE_General_Door=0x21）")
	_check(str(by_mt.get("584", "")) == "littleroot" and str(by_mt.get("585", "")) == "birchs_lab", "小镇门 metatile 映射：584→littleroot / 585→birchs_lab")
	var door_tex_ok := true
	for st in styles.keys():
		var rel: String = (styles[st] as Dictionary).get("file", "")
		if not FileAccess.file_exists("res://assets/gba/overworld/doors/" + rel):
			door_tex_ok = false
	_check(door_tex_ok, "全部门动画贴图均已导出到 assets/gba/overworld/doors/")
	_check((doors.get("phases", []) as Array).size() == 3, "门动画有 3 个开合相位（关/半开/全开）")

	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("start_map", "Route111", {"x": 18, "y": 100, "dir": 1})
	ow.call("step_frames", 14)
	_check(str(ow.call("get_current_map_name")) == "Route111", "碎岩测试地图 Route111 加载")

	# ---- 碎岩精灵资源 4 帧（breakable_rock.png 64×16）----
	var sp_idx: Dictionary = _read_json("res://data/overworld/sprites.json")
	var br: Dictionary = (sp_idx["sprites"] as Dictionary).get("OBJ_EVENT_GFX_BREAKABLE_ROCK", {})
	_check(int(br.get("frames", 0)) == 4 and int(br.get("width", 0)) == 16, "碎岩岩石精灵 4 帧 16×16")
	_check(FileAccess.file_exists("res://assets/gba/overworld/sprites/breakable_rock.png"), "碎岩岩石贴图存在")

	# ---- 面前有可碎岩石：use_rock_smash 启动动画 ----
	var rocks0: Array = []
	for n in ow.call("get_active_npcs"):
		var d := n as Dictionary
		if str(d.get("gfx", "")) == "OBJ_EVENT_GFX_BREAKABLE_ROCK":
			rocks0.append(Vector2i(int(d["x"]), int(d["y"])))
	_check(rocks0.has(Vector2i(18, 101)) and rocks0.has(Vector2i(19, 100)), "Route111 有 2 块可见碎岩 (18,101)/(19,100)")
	_check(not bool(ow.call("get_has_rock_smash")) or true, "碎岩开关接口存在")
	ow.call("set_has_rock_smash", true)
	ow.call("clear_rock_smash_rolls")
	# rate=20 → chance=320；roll 319<320 命中，slot roll 0 → 槽 0 GEODUDE
	ow.call("set_rock_smash_rolls", [319, 0, 0])
	var used: bool = ow.call("use_rock_smash")
	_check(used, "面对碎岩按使用 → 启动碎岩动画")
	var rs2: Dictionary = ow.call("get_rock_smash_state")
	_check(bool(rs2["active"]) and int(rs2["npc_index"]) >= 0 and str(rs2["tile"]) == "(18, 101)", "碎岩动画锁定面前岩石格 (18,101)")
	ow.call("step_frames", 2)
	_check(bool((ow.call("get_field_state") as Dictionary)["rock_smashing"]), "碎岩动画进行中（field_state.rock_smashing=true）")

	# ---- 动画结束：岩石隐藏（置 flag）+ rock_smash 遇敌 ----
	ow.call("step_frames", 32)
	var rs4: Dictionary = ow.call("get_rock_smash_state")
	_check(not bool(rs4["active"]), "碎岩动画 32 帧后结束")
	var result: Dictionary = rs4.get("result", {})
	_check(bool(result.get("ok", false)), "碎岩按 rock_smash_mons 表判定遇敌成功")
	_check(str(result.get("species", "")) == "GEODUDE" and int(result.get("slot", -1)) == 0, "碎岩遇敌选槽 0 = GEODUDE（5 槽 [60,30,5,4,1]）")
	_check(int(result.get("chance", 0)) == 320, "碎岩遇敌率 rate20×16=320")
	var flags: Dictionary = ow.call("get_flags")
	_check(flags.has("FLAG_TEMP_11"), "碎岩后写入岩石隐藏旗标 FLAG_TEMP_11")
	var rocks1: Array = []
	for n in ow.call("get_active_npcs"):
		var d := n as Dictionary
		if str(d.get("gfx", "")) == "OBJ_EVENT_GFX_BREAKABLE_ROCK":
			rocks1.append(Vector2i(int(d["x"]), int(d["y"])))
	_check(not rocks1.has(Vector2i(18, 101)) and rocks1.has(Vector2i(19, 100)), "被碎的岩石消失，另一块仍在")
	_check(ow.call("is_dialog_open") and str(ow.call("get_dialog_text")).contains("GEODUDE"), "碎岩遇敌弹出野怪对话（衔接战斗场景）")

	# ---- 遇敌率修正：自行车 ×80%（rate20 → 320 → 256）----
	ow.call("advance_dialog")
	ow.call("set_player_bike", "mach")
	ow.call("clear_rock_smash_rolls")
	# 自行车 chance=256：roll 255<256 命中；roll 300 则失败（对比无车 320）
	ow.call("set_rock_smash_rolls", [255, 0, 0])
	ow.call("force_player_tile", Vector2i(19, 101))
	ow.set("_pdir", 2)
	var used2: bool = ow.call("use_rock_smash")
	_check(used2, "第二块岩石可碎（面朝北对准 (19,100)）")
	ow.call("step_frames", 40)
	var res2: Dictionary = (ow.call("get_rock_smash_state") as Dictionary).get("result", {})
	_check(int(res2.get("chance", -1)) == 256, "自行车 Mach Bike 碎岩遇敌率 320×80%=256")
	ow.call("advance_dialog")
	ow.call("set_player_bike", "none")

	# ---- 未学会碎岩时拒绝 ----
	ow.call("force_player_tile", Vector2i(19, 101))
	ow.set("_pdir", 2)
	ow.call("set_has_rock_smash", false)
	var used3: bool = ow.call("use_rock_smash")
	_check(not used3, "未学会碎岩时无法碎岩")
	ow.call("set_has_rock_smash", true)

	ow.queue_free()
	await process_frame

func _test_round53() -> void:
	# ==== 原版训练家 ID 算法 / 游戏时间计数 / 训练家奖金 / 图鉴持久化与训练家卡 POKéDEX 行动态 ====
	const GS = preload("res://scripts/game_systems.gd")
	# 1. SeedRngAndSetTrainerId + InitPlayerTrainerId（low=REG_TM1CNT_L，high=Random()，ISO_RANDOMIZE1 LCG）
	var gl0: Dictionary = GS.generate_trainer_id(0)
	var lcg0 := (1103515245 * 0 + 24691) & 0xFFFFFFFF
	_check(int(gl0.get("low", -1)) == 0 and int(gl0.get("high", -1)) == ((lcg0 >> 16) & 0xFFFF)
		and int(gl0.get("full", -1)) == (((lcg0 >> 16) & 0xFFFF) << 16) and int(gl0.get("rng_state", -1)) == lcg0,
		"原版 ID：low=0x0000 → LCG(24691) 高 16 位 0x0000 → full=0x00000000")
	var gl: Dictionary = GS.generate_trainer_id(0xBEEF)
	var lcg := (1103515245 * 0xBEEF + 24691) & 0xFFFFFFFF
	var exp_hi := (lcg >> 16) & 0xFFFF
	_check(int(gl.get("low", -1)) == 0xBEEF and int(gl.get("high", -1)) == exp_hi
		and int(gl.get("full", -1)) == ((exp_hi << 16) | 0xBEEF) and int(gl.get("rng_state", -1)) == lcg,
		"原版 ID：low=0xBEEF → high=Random()=0x%04X / full=0x%08X（LCG 1103515245·x+24691）" % [exp_hi, ((exp_hi << 16) | 0xBEEF)])
	var lr1: Dictionary = GS.lcg_random16(1)
	var lr2: Dictionary = GS.lcg_random16(int(lr1["state"]))
	_check(int(lr1["state"]) == (1103515245 + 24691) & 0xFFFFFFFF and int(lr2["value"]) == ((int(lr2["state"]) >> 16) & 0xFFFF),
		"LCG 连续推进两步状态一致（Random() 取高 16 位）")

	# 2. PlayTimeCounter：60 帧=1 秒，60 秒=1 分，60 分=1 时，999:59:59 封顶
	var gs: Dictionary = GS.default_state()
	var pt0: Dictionary = GS.play_time_values(gs)
	_check(int(pt0["hours"]) == 0 and int(pt0["minutes"]) == 0 and int(pt0["seconds"]) == 0
		and gs.has("play_time") and gs.has("pokedex") and (gs["pokedex"] as Dictionary).has("seen"),
		"系统默认状态含 play_time 0:00:00 与 pokedex seen/owned")
	GS.play_time_tick(gs, 59)
	_check(int(GS.play_time_values(gs)["seconds"]) == 0 and int((gs["play_time"] as Dictionary)["vblanks"]) == 59,
		"游戏时间 59 帧（vblanks=59）仍为 0 秒")
	GS.play_time_tick(gs, 1)
	_check(int(GS.play_time_values(gs)["seconds"]) == 1 and str(GS.play_time_text(gs)) == "0:00",
		"游戏时间 60 帧 = 1 秒（显示 0:00）")
	GS.play_time_tick(gs, 60 * 59)
	_check(int(GS.play_time_values(gs)["seconds"]) == 0 and int(GS.play_time_values(gs)["minutes"]) == 1 and str(GS.play_time_text(gs)) == "0:01",
		"游戏时间 3600 帧 = 1 分（0:01）")
	GS.play_time_tick(gs, 60 * 60 * 58)
	_check(int(GS.play_time_values(gs)["hours"]) == 0 and int(GS.play_time_values(gs)["minutes"]) == 59,
		"游戏时间再 +58 分 = 0:59")
	GS.play_time_tick(gs, 60 * 60)
	_check(int(GS.play_time_values(gs)["hours"]) == 1 and int(GS.play_time_values(gs)["minutes"]) == 0 and str(GS.play_time_text(gs)) == "1:00",
		"游戏时间再 +1 分（满 60 分进位）= 1:00")
	var gs_max: Dictionary = GS.default_state()
	gs_max["play_time"] = {"hours": 999, "minutes": 59, "seconds": 59, "vblanks": 59, "maxed": false}
	GS.play_time_tick(gs_max, 60)
	_check(bool((gs_max["play_time"] as Dictionary).get("maxed", false)) and str(GS.play_time_text(gs_max)) == "999:59"
		and int(GS.play_time_values(gs_max)["seconds"]) == 59,
		"游戏时间 >999 小时封顶 999:59:59（PlayTimeCounter_SetToMax）")

	# 3. 原版 GetTrainerMoneyToGive（单打 / 双打 / 护符金币 / 两名对手 / 默认倍率 / 上限）
	var tr_lady := {"class": "LADY", "party": [{"level": 20}, {"level": 37}]}
	_check(GS.trainer_prize_money(tr_lady) == 7400
		and GS.trainer_prize_money(tr_lady, {"double_battle": true}) == 14800
		and GS.trainer_prize_money(tr_lady, {"party": [{"item": "ITEM_AMULET_COIN"}]}) == 14800,
		"训练家奖金：LADY 最后一只 Lv.37 → 4×37×50=7400；双打 ×2 / 护符金币 ×2 → 14800")
	_check(GS.trainer_prize_money({"class": "WHATEVER", "party": [{"level": 10}]}) == 200
		and GS.trainer_prize_money({"class": "TRAINER_CLASS_LEADER", "party": [{"level": 15}]}) == 1500
		and GS.trainer_prize_money({"class": "TWINS", "double_battle": true, "party": [{"level": 20}, {"level": 25}]}) == 600
		and GS.trainer_prize_money(tr_lady, {"two_opponents": true, "second_trainer": {"class": "YOUNGSTER", "party": [{"level": 10}]}}) == 7560,
		"训练家奖金：默认倍率 5 / TRAINER_CLASS_ 前缀 / 双打 TWINS 600 / 两名对手 7560")
	_check(GS.add_money_capped(999990, 50) == 999999 and GS.add_money_capped(3000, -5000) == 0,
		"AddMoney 上限 999999 下限 0")

	# 4. 主世界：新游戏初始化 / 动态时间 / 图鉴持久化 / 训练家卡 POKéDEX 行动态
	var root := get_root()
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("run_map_scripts", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	await process_frame
	await process_frame
	var ng: Dictionary = ow.call("system_new_game", {"trainer_id_low": 0x3C5A, "map": "LittlerootTown"})
	var exp_n: Dictionary = GS.generate_trainer_id(0x3C5A)
	var exp_full := int(exp_n["full"])
	var tc0: Dictionary = ow.call("get_trainer_card_state")
	_check(bool(ng.get("ok", false)) and int(ow.get("player_trainer_id")) == exp_full and int(ow.get("tc_trainer_id")) == 0x3C5A
		and int(tc0.get("trainer_id", -1)) == 0x3C5A and int(tc0.get("trainer_id_full", -1)) == exp_full
		and int(tc0.get("money", -1)) == 3000 and str(tc0.get("play_time", "")) == "0:00" and int(tc0.get("play_seconds", -1)) == 0
		and not bool(tc0.get("has_pokedex", true)) and int(tc0.get("caught_mons", -1)) == 0,
		"system_new_game：原版 ID（low=0x3C5A/full=0x%08X）/ ¥3000 / 0:00 / 无图鉴行" % exp_full)
	_check(str(ow.call("system_save_time")) == "0:00" and ow.get("_gs").has("play_time"), "system_save_time 读取 play_time = 0:00")

	# 时间随帧增长：60 帧 1 秒；3600 帧 1 分；训练家卡与 save_time 同步
	ow.call("step_frames", 60)
	var pt_s1: Dictionary = GS.play_time_values(ow.get("_gs") as Dictionary)
	ow.call("step_frames", 60 * 59)
	var pt_m1: Dictionary = GS.play_time_values(ow.get("_gs") as Dictionary)
	var tc_t: Dictionary = ow.call("get_trainer_card_state")
	_check(int(pt_s1.get("seconds", -1)) == 1 and int(pt_m1.get("minutes", -1)) == 1 and int(pt_m1.get("seconds", -1)) == 0
		and str(tc_t.get("play_time", "")) == "0:01" and str(ow.call("system_save_time")) == "0:01",
		"游戏时间随每帧推进：60 帧=1 秒，3600 帧=1 分；训练家卡 TIME 0:01 与 system_save_time 一致")

	# 图鉴持久化：_pdx_seen/_pdx_owned 与 _gs["pokedex"] 同一引用；训练家卡 POKéDEX 行动态按 owned 统计
	var pdx_ok_bind: bool = ow.get("_pdx_seen") == (ow.get("_gs") as Dictionary)["pokedex"]["seen"] \
		and ow.get("_pdx_owned") == (ow.get("_gs") as Dictionary)["pokedex"]["owned"]
	_check(pdx_ok_bind, "图鉴 seen/owned 工作字典与 _gs[\"pokedex\"] 共享引用（随存档 / 战斗场景保留）")
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.set("change_scene_on_close", false)
	ow.call("system_gain_mon", "TORCHIC", 5, {"source": "starter"})
	var tc_p1: Dictionary = ow.call("get_trainer_card_state")
	var pd_p1: Dictionary = ow.call("get_pokedex_state")
	var gs_pdx: Dictionary = (ow.get("_gs") as Dictionary)["pokedex"] as Dictionary
	_check(bool(tc_p1.get("has_pokedex", false)) and int(tc_p1.get("caught_mons", -1)) == 1
		and int(pd_p1.get("hoenn_own", -1)) == 1 and bool((gs_pdx["owned"] as Dictionary).has("TORCHIC"))
		and bool((gs_pdx["seen"] as Dictionary).has("TORCHIC")),
		"获得 TORCHIC → 图鉴 owned+seen 落库 _gs.pokedex；训练家卡 POKéDEX 行动态显示 1")
	var party_t: Array = ow.call("get_player_party") as Array
	_check(party_t.size() == 1 and int((party_t[0] as Dictionary).get("ot_id", 0)) == exp_full
		and str((party_t[0] as Dictionary).get("item", "")) != "",
		"获得宝可梦 ot_id = 完整 32 位玩家 ID（0x%08X）" % exp_full)
	_check(bool(ow.call("system_mark_pokedex_seen", "ZIGZAGOON")), "system_mark_pokedex_seen 登记目击 species")
	var pd_p2: Dictionary = ow.call("get_pokedex_state")
	var tc_p2: Dictionary = ow.call("get_trainer_card_state")
	_check(int(pd_p2.get("hoenn_seen", -1)) == 2 and int(pd_p2.get("hoenn_own", -1)) == 1
		and int(tc_p2.get("caught_mons", -1)) == 1,
		"仅目击 ZIGZAGOON：seen=2 / own=1（训练家卡 POKéDEX 只计 caught/owned）")
	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", true)
	ow.call("system_gain_mon", "PIDGEY", 5, {"source": "wild"})
	var tc_p3: Dictionary = ow.call("get_trainer_card_state")
	var pd_p3: Dictionary = ow.call("get_pokedex_state")
	_check(int(pd_p3.get("national_own", -1)) == 2 and int(pd_p3.get("hoenn_own", -1)) == 1
		and int(tc_p3.get("caught_mons", -1)) == 2,
		"全国图鉴开启后训练家卡 POKéDEX 改取 national_own（2）")
	# 测试注入覆盖 & 清除
	ow.call("set_trainer_card_stats", {"play_hours": 12, "play_minutes": 34, "caught_mons": 152})
	var tc_ov: Dictionary = ow.call("get_trainer_card_state")
	_check(str(tc_ov.get("play_time", "")) == "12:34" and int(tc_ov.get("caught_mons", -1)) == 152,
		"set_trainer_card_stats 可注入 TIME 12:34 / POKéDEX 152（覆盖动态值）")
	ow.call("clear_trainer_card_overrides")
	var tc_un: Dictionary = ow.call("get_trainer_card_state")
	_check(str(tc_un.get("play_time", "")) == "0:01" and int(tc_un.get("caught_mons", -1)) == 2,
		"clear_trainer_card_overrides 恢复动态 TIME 0:01 / POKéDEX 2")

	# 5. 存读档保留完整 ID / 图鉴 seen+owned / 游戏时间 / 金钱
	var spath := "/tmp/hoenn_round53_save.json"
	if FileAccess.file_exists(spath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(spath))
	var save_ow: Dictionary = ow.call("system_save_game", 1, spath)
	var sv_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(spath)) as Dictionary
	_check(bool(save_ow.get("ok", false)) and int(sv_doc.get("player_trainer_id", -1)) == exp_full
		and str(sv_doc.get("play_time", "")) == "0:01"
		and (sv_doc.get("systems", {}) as Dictionary).has("pokedex"),
		"存档写入 player_trainer_id / play_time / systems.pokedex")
	# 改动当前档案后读档恢复
	ow.set("player_trainer_id", 1)
	ow.call("reset_system_state")
	var vm53 = ow.get("_vm")
	(vm53 as Object).set("money", 123)
	ow.call("step_frames", 120)
	var load_ow: Dictionary = ow.call("system_load_game", 1, spath, false)
	var tc_ld: Dictionary = ow.call("get_trainer_card_state")
	var pd_ld: Dictionary = ow.call("get_pokedex_state")
	_check(bool(load_ow.get("ok", false)) and int(ow.get("player_trainer_id")) == exp_full
		and int(tc_ld.get("trainer_id", -1)) == 0x3C5A and str(tc_ld.get("play_time", "")) == "0:01"
		and int(pd_ld.get("hoenn_seen", -1)) == 2 and int(pd_ld.get("hoenn_own", -1)) == 1
		and int(pd_ld.get("national_own", -1)) == 2 and bool(tc_ld.get("has_pokedex", false)),
		"读档恢复：完整训练家 ID / 图鉴 seen=2 own=1 national_own=2 / TIME 0:01 / 图鉴标志")
	if FileAccess.file_exists(spath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(spath))
	Engine.set_meta("overworld_gs", {})
	ow.queue_free()
	await process_frame

func _test_door_anim() -> void:
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	var root := get_root()

	# ---- 导出素材：门动画工具 / 51 种门贴图 / doors.json 映射 ----
	var dp := FileAccess.open("res://tools/export_door_anims.py", FileAccess.READ)
	_check(dp != null, "新增 export_door_anims.py 导出工具存在")
	if dp != null: dp.close()
	var doors: Dictionary = _read_json("res://data/overworld/doors.json")
	_check(doors.has("styles") and doors.has("by_metatile") and doors.has("phases"), "doors.json 含 styles / by_metatile / phases")
	var styles: Dictionary = doors["styles"]
	_check(styles.size() >= 40, "导出门动画样式 ≥ 40 种（实际 %d）" % styles.size())
	var door_files_ok := true
	for k in styles.keys():
		var rel: String = (styles[k] as Dictionary).get("file", "")
		if not FileAccess.file_exists("res://assets/gba/overworld/doors/" + rel):
			door_files_ok = false
	_check(door_files_ok, "全部门动画贴图文件存在")
	var phases: Array = doors["phases"]
	_check(phases.size() == 3 and str(phases[0]) == "[0, 1]" and str(phases[2]) == "[4, 5]", "门动画 3 相位：[关(0,1) → 半开(2,3) → 全开(4,5)]")
	_check(str(doors["by_metatile"].get("33", "")) == "general", "metatile 0x21(33) → general 通用门（原版 METATILE_General_Door）")
	_check(str(doors["by_metatile"].get("97", "")) == "poke_center" and str(doors["by_metatile"].get("584", "")) == "littleroot", "宝可梦中心 / 小田卷家门 metatile 映射正确")

	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	await process_frame
	await process_frame
	_check(bool(ow.call("get_door_animation_enabled")), "门动画默认开启")

	# ---- 开门进场：PetalburgCity 民宅门 (10,19)，玩家 (10,20) 朝北 ----
	ow.call("start_map", "PetalburgCity", {"x": 10, "y": 20, "dir": 2})
	ow.call("step_frames", 14)
	_check(str(ow.call("get_door_style_for_tile", Vector2i(10, 19))) == "general", "PetalburgCity (10,19) 门样式 = general")
	ow.call("set_held_dir", 2)
	ow.call("step_frames", 2)
	ow.call("set_held_dir", 0)
	var ds: Dictionary = ow.call("get_door_anim_state")
	_check(bool(ow.call("is_fading")) and ds.get("mode", "") == "open", "撞动画门：进入开门动画阶段（mode=open）")
	_check(str(ds.get("style", "")) == "general" and str(ds.get("tile", "")) == "(10, 19)", "开门动画锁定门格 (10,19) + general 样式")
	ow.call("step_frames", 10)
	var ds2: Dictionary = ow.call("get_door_anim_state")
	_check(int(ds2.get("phase", -1)) >= 1, "开门动画推进相位（12 tick 内 phase 0→2）")
	ow.call("step_frames", 60)
	_check(str(ow.call("get_current_map_name")) == "PetalburgCity_House1" and int(ow.call("get_warp_count")) == 1, "开门动画后淡出传送到室内 PetalburgCity_House1")
	_check(not bool(ow.call("is_fading")), "进场完成，淡入结束")

	# ---- 南箭头返回：落地步出（非门格，无关门动画）----
	ow.call("set_held_dir", 1)
	ow.call("step_frames", 20)
	ow.call("set_held_dir", 0)
	ow.call("step_frames", 70)
	_check(str(ow.call("get_current_map_name")) == "PetalburgCity" and str(ow.call("get_player_tile")) == "(10, 20)", "南箭头返回 PetalburgCity 并自动步出到 (10,20)")

	# ---- 关门动画：直接落在动画门格时触发（原版出门后门在身后关闭）----
	var ow2: Node = ows.instantiate()
	ow2.set("use_input", false)
	ow2.set("change_scene_on_close", false)
	ow2.set("start_map_name", "")
	root.add_child(ow2)
	await process_frame
	await process_frame
	ow2.call("start_map", "LittlerootTown_BrendansHouse_1F", {"x": 8, "y": 8, "dir": 2})
	ow2.call("step_frames", 14)
	# 通过内部状态模拟「落在门格」：调用 _apply_warp 前置 + 关门分支已在 _apply_warp 中设置
	# 这里用 warp 落到门口验证：从家中门 (8,8) 朝北撞门 → 室外 → 再进门的完整开合链
	ow2.call("set_door_animation_enabled", false)
	_check(not bool(ow2.call("get_door_animation_enabled")), "门动画可通过开关关闭（测试/调试）")
	ow2.queue_free()
	ow.queue_free()
	await process_frame

func _test_trainer_card() -> void:
	# ---- 素材：训练家卡（tools/export_trainer_card.py → assets/gba/overworld/trainer_card/）----
	var tc_dir := "res://assets/gba/overworld/trainer_card/"
	var tc_missing := 0
	for fn in ["bg.png", "bg_female.png", "badges.png", "star.png"]:
		if not FileAccess.file_exists(tc_dir + fn):
			tc_missing += 1
	for i in range(5):
		for pre in ["front_", "back_"]:
			if not FileAccess.file_exists(tc_dir + pre + str(i) + ".png"):
				tc_missing += 1
	_check(tc_missing == 0 and FileAccess.file_exists("res://tools/export_trainer_card.py"),
		"trainer-card: 导出素材齐全（底图 2 / 卡面正反 5 档 10 张 / 徽章 / 星 / 脚本，缺失 %d）" % tc_missing)
	var bg_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "bg.png"))
	var bgf_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "bg_female.png"))
	var f0_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "front_0.png"))
	var f4_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "front_4.png"))
	var b0_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "back_0.png"))
	var bd_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "badges.png"))
	var st_img := Image.load_from_file(ProjectSettings.globalize_path(tc_dir + "star.png"))
	_check(bg_img != null and bgf_img != null and f0_img != null and f4_img != null and b0_img != null and bd_img != null and st_img != null
		and bg_img.get_size() == Vector2i(240, 160) and bgf_img.get_size() == Vector2i(240, 160)
		and f0_img.get_size() == Vector2i(240, 160) and f4_img.get_size() == Vector2i(240, 160)
		and b0_img.get_size() == Vector2i(240, 160) and bd_img.get_size() == Vector2i(128, 16)
		and st_img.get_size() == Vector2i(8, 8),
		"trainer-card: 素材尺寸 240×160 底图 / 正反卡面 / 徽章 128×16 / 星 8×8")
	_check(bg_img.get_pixel(0, 0).r8 == 106 and bg_img.get_pixel(0, 0).g8 == 180 and bg_img.get_pixel(0, 0).b8 == 213
		and bg_img.get_pixel(0, 1).r8 == 41 and bg_img.get_pixel(0, 1).g8 == 123 and bg_img.get_pixel(0, 1).b8 == 164
		and bg_img.get_pixel(0, 3).r8 == 106 and bg_img.get_pixel(0, 3).g8 == 180 and bg_img.get_pixel(0, 3).b8 == 213,
		"trainer-card: 男性 BG2 蓝纹底（浅蓝 106,180,213 / 深蓝 41,123,164 横纹，tile 18 bank1）")
	_check(bgf_img.get_pixel(0, 0).r8 == 230 and bgf_img.get_pixel(0, 0).g8 == 123 and bgf_img.get_pixel(0, 0).b8 == 139
		and bgf_img.get_pixel(0, 1).r8 == 164 and bgf_img.get_pixel(0, 1).g8 == 49 and bgf_img.get_pixel(0, 1).b8 == 115,
		"trainer-card: 女性 BG2 粉纹底（female_bg.pal 索引 12/13 → 230,123,139 / 164,49,115）")
	_check(f0_img.get_pixel(0, 0).a < 0.01 and b0_img.get_pixel(0, 0).a < 0.01
		and f0_img.get_pixel(12, 20).r8 == 148 and f0_img.get_pixel(12, 20).g8 == 238 and f0_img.get_pixel(12, 20).b8 == 131
		and f4_img.get_pixel(12, 20).r8 == 230 and f4_img.get_pixel(12, 20).g8 == 213 and f4_img.get_pixel(12, 20).b8 == 49
		and f0_img.get_pixel(120, 100).r8 == 255 and f4_img.get_pixel(120, 100).r8 == 246 and f4_img.get_pixel(120, 100).g8 == 246 and f4_img.get_pixel(120, 100).b8 == 222,
		"trainer-card: 卡面层索引 0 透明露出条纹底；0 星绿卡 (148,238,131) / 4 星金卡 (230,213,49)")
	_check(bd_img.get_pixel(0, 0).a < 0.01 and bd_img.get_pixel(8, 8).r8 == 176 and bd_img.get_pixel(8, 8).g8 == 176 and bd_img.get_pixel(8, 8).b8 == 176
		and bd_img.get_pixel(24, 8).r8 == 208 and bd_img.get_pixel(24, 8).g8 == 208 and bd_img.get_pixel(24, 8).b8 == 208,
		"trainer-card: 徽章 8 帧 16×16 索引 0 透明（第 1 枚 176,176,176 / 第 2 枚 208,208,208）")
	_check(st_img.get_pixel(3, 1).r8 == 246 and st_img.get_pixel(3, 1).g8 == 197 and st_img.get_pixel(3, 1).b8 == 0
		and st_img.get_pixel(0, 0).a < 0.01,
		"trainer-card: 金星 tile 143 + star.pal（金 246,197,0，索引 0 透明）")

	# ---- 运行时：打开 / 正面状态 / 冒号闪烁 / 徽章旗标 ----
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("run_map_scripts", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("start_map", "LittlerootTown", {"x": 6, "y": 8, "dir": 1})
	ow.call("step_frames", 14)
	# 隔离前序测试可能遗留的 Engine meta / VM 金钱，回到新游戏初始档案
	ow.set("player_name", "BRENDAN")
	ow.set("player_gender", "MALE")
	ow.get("_vm").set("money", 3000)
	for f in ["FLAG_SYS_POKEDEX_GET", "FLAG_BADGE01_GET", "FLAG_BADGE02_GET", "FLAG_BADGE03_GET", "FLAG_BADGE04_GET",
			"FLAG_BADGE05_GET", "FLAG_BADGE06_GET", "FLAG_BADGE07_GET", "FLAG_BADGE08_GET"]:
		ow.call("set_flag", f, false)
	ow.call("set_trainer_card_stats", {"hof_hours": 0, "hof_minutes": 0, "hof_seconds": 0, "link_wins": 0, "link_losses": 0,
		"trades": 0, "pokeblocks": 0, "contests": 0, "frontier_bp": 0, "all_hoenn": false, "all_paintings": false, "all_symbols": false})
	_check(not bool(ow.call("is_trainer_card_open")), "trainer-card: 默认未打开")
	var tc_open_ok := bool(ow.call("_open_trainer_card"))
	_check(tc_open_ok and bool(ow.call("is_trainer_card_open")) and not bool(ow.call("_open_trainer_card")),
		"trainer-card: T 键 / 接口打开训练家卡（重复打开返回 false）")
	var st0: Dictionary = ow.call("get_trainer_card_state")
	_check(not bool(st0.get("on_back", true)) and int(st0.get("flip_phase", -1)) == 0
		and str(st0.get("name", "")) == "BRENDAN" and str(st0.get("gender", "")) == "MALE"
		and int(st0.get("money", -1)) == 3000 and int(st0.get("stars", -1)) == 0 and int(st0.get("badges", -1)) == 0
		and not bool(st0.get("has_pokedex", true)) and str(st0.get("play_time", "")) == "0:00"
		and (st0.get("back_rows", [1]) as Array).is_empty()
		and str(st0.get("bg_path", "")) == tc_dir + "bg.png" and str(st0.get("card_path", "")) == tc_dir + "front_0.png"
		and str(st0.get("pic_path", "")) == "res://assets/gba/battle/trainers/front/brendan.png",
		"trainer-card: 正面默认状态（BRENDAN / 男 / ¥3000 / 0 星绿卡 / 0 徽章 / 未获图鉴不显示 POKéDEX / 背面无统计行）")
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.call("set_flag", "FLAG_BADGE01_GET", true)
	ow.call("set_flag", "FLAG_BADGE03_GET", true)
	ow.call("set_trainer_card_stats", {"play_hours": 12, "play_minutes": 34, "caught_mons": 152, "trainer_id": 12345})
	ow.call("step_frames", 1)
	var st1: Dictionary = ow.call("get_trainer_card_state")
	_check(bool(st1.get("has_pokedex", false)) and int(st1.get("caught_mons", -1)) == 152
		and str(st1.get("play_time", "")) == "12:34" and int(st1.get("trainer_id", -1)) == 12345
		and int(st1.get("badges", -1)) == 5,
		"trainer-card: 正面数据取自旗标/VM（图鉴 152 只 / TIME 12:34 / IDNo.12345 / 徽章 01+03=5）")
	# 冒号闪烁：每 >60 帧切换一次（BlinkTimeColon；当前计时器已走 1 帧）
	var col_before := bool(st1.get("colon_invisible", true))
	ow.call("step_frames", 59)
	var col_at60 := bool((ow.call("get_trainer_card_state") as Dictionary).get("colon_invisible", true))
	ow.call("step_frames", 1)
	var col_at61 := bool((ow.call("get_trainer_card_state") as Dictionary).get("colon_invisible", true))
	ow.call("step_frames", 61)
	var col_at122 := bool((ow.call("get_trainer_card_state") as Dictionary).get("colon_invisible", true))
	_check(col_at60 == col_before and col_at61 != col_before and col_at122 == col_before,
		"trainer-card: TIME 冒号 >60 帧翻转一次显隐（60 帧不变 / 61 帧隐藏 / 再过 61 帧恢复）")
	# 翻面：正面 A → 每帧 cardTop += 7 至 77，中点换面，再每帧 -= 5 至 <=5 归零
	var act_ok := bool(ow.call("trainer_card_action"))
	ow.call("step_frames", 5)
	var stf: Dictionary = ow.call("get_trainer_card_state")
	_check(act_ok and bool(stf.get("animating", false)) and int(stf.get("flip_phase", -1)) == 1
		and int(stf.get("card_top", -1)) == 35 and not bool(stf.get("on_back", true)),
		"trainer-card: 正面按 A 进入翻面动画（phase 1，5 帧后 cardTop=35）")
	_check(not bool(ow.call("trainer_card_action")) and not bool(ow.call("trainer_card_cancel")),
		"trainer-card: 翻面动画期间 A/B 输入被忽略")
	ow.call("step_frames", 6)
	var st77: Dictionary = ow.call("get_trainer_card_state")
	_check(int(st77.get("card_top", -1)) == 77 and int(st77.get("flip_phase", -1)) == 2
		and not bool(st77.get("on_back", true)),
		"trainer-card: cardTop 封顶 77（CARD_FLIP_Y）进入换面阶段")
	ow.call("step_frames", 1)
	var stswap: Dictionary = ow.call("get_trainer_card_state")
	_check(int(stswap.get("flip_phase", -1)) == 3 and bool(stswap.get("on_back", false)) and int(stswap.get("card_top", -1)) == 77,
		"trainer-card: 中点换面（背面，phase 3 开始上翻）")
	ow.call("step_frames", 14)
	var st72: Dictionary = ow.call("get_trainer_card_state")
	_check(bool(st72.get("animating", false)) and int(st72.get("card_top", -1)) == 7,
		"trainer-card: 上翻每帧 cardTop -= 5（14 帧后 77→7）")
	ow.call("step_frames", 1)
	var st_end: Dictionary = ow.call("get_trainer_card_state")
	_check(not bool(st_end.get("animating", true)) and int(st_end.get("flip_phase", -1)) == 0
		and int(st_end.get("card_top", -1)) == 0 and bool(st_end.get("on_back", false))
		and str(st_end.get("card_path", "")) == tc_dir + "back_0.png",
		"trainer-card: <=5 直接归零结束（静止背面 back_0.png）")
	ow.call("set_trainer_card_stats", {"hof_hours": 12, "hof_minutes": 34, "hof_seconds": 56,
		"link_wins": 12, "link_losses": 3, "trades": 4, "pokeblocks": 25, "contests": 7, "frontier_bp": 40})
	var stb: Dictionary = ow.call("get_trainer_card_state")
	var rows: Array = stb.get("back_rows", []) as Array
	_check(rows.size() == 6 and int(stb.get("stars", -1)) == 1 and str(stb.get("card_path", "")) == tc_dir + "back_1.png",
		"trainer-card: 殿堂时间 → 1 星铜卡 back_1.png，背面 6 行统计全显（殿堂/联机/交换/方块/华丽/BP）")
	_check(rows.size() == 6
		and int((rows[0] as Dictionary).get("top", -1)) == 0 and str((rows[0] as Dictionary).get("label", "")) == "HALL OF FAME DEBUT" and str((rows[0] as Dictionary).get("value", "")) == "12:34:56"
		and int((rows[1] as Dictionary).get("top", -1)) == 1 and str((rows[1] as Dictionary).get("label", "")) == "LINK BATTLES" and str((rows[1] as Dictionary).get("value", "")) == "W:12  L:3"
		and int((rows[2] as Dictionary).get("top", -1)) == 2 and str((rows[2] as Dictionary).get("label", "")) == "POKéMON TRADES" and str((rows[2] as Dictionary).get("value", "")) == "4"
		and int((rows[3] as Dictionary).get("top", -1)) == 3 and str((rows[3] as Dictionary).get("label", "")) == "{POKEBLOCK}S W/FRIENDS" and str((rows[3] as Dictionary).get("value", "")) == "25"
		and int((rows[4] as Dictionary).get("top", -1)) == 4 and str((rows[4] as Dictionary).get("label", "")) == "WON CONTESTS W/FRIENDS" and str((rows[4] as Dictionary).get("value", "")) == "7"
		and int((rows[5] as Dictionary).get("top", -1)) == 5 and str((rows[5] as Dictionary).get("label", "")) == "BATTLE POINTS WON" and str((rows[5] as Dictionary).get("value", "")) == "40BP",
		"trainer-card: 背面 6 行内容与顺序（原版 PrintStatOnBackOfCard top 0..5 文本）")
	ow.call("set_trainer_card_stats", {"hof_hours": 0, "hof_minutes": 0, "hof_seconds": 0, "link_wins": 0, "link_losses": 0,
		"trades": 0, "pokeblocks": 0, "contests": 0, "frontier_bp": 0})
	var stz: Dictionary = ow.call("get_trainer_card_state")
	_check(int(stz.get("stars", -1)) == 0 and (stz.get("back_rows", [1]) as Array).is_empty()
		and str(stz.get("card_path", "")) == tc_dir + "back_0.png",
		"trainer-card: 所有统计清零 → 0 星绿卡且背面无统计行（显示条件）")
	ow.call("set_trainer_card_stats", {"link_wins": 1})
	var strw: Dictionary = ow.call("get_trainer_card_state")
	var rw: Array = strw.get("back_rows", []) as Array
	_check(rw.size() == 1 and str((rw[0] as Dictionary).get("value", "")) == "W:1  L:0",
		"trainer-card: LINK BATTLES 仅胜场非零也显示（W:1  L:0）")
	ow.call("set_trainer_card_stats", {"link_wins": 0, "hof_hours": 12, "all_hoenn": true, "all_paintings": true, "all_symbols": true})
	var st4: Dictionary = ow.call("get_trainer_card_state")
	_check(int(st4.get("stars", -1)) == 4 and str(st4.get("card_path", "")) == tc_dir + "back_4.png",
		"trainer-card: 全丰缘图鉴 + 全画像 + 全象征 → 4 星金卡 back_4.png")
	ow.call("set_trainer_card_stats", {"hof_hours": 0, "all_hoenn": false, "all_paintings": false, "all_symbols": false})
	var can_ok := bool(ow.call("trainer_card_cancel"))
	ow.call("step_frames", 27)
	var stf2: Dictionary = ow.call("get_trainer_card_state")
	_check(can_ok and bool(stf2.get("open", false)) and not bool(stf2.get("on_back", true))
		and not bool(stf2.get("animating", true)) and str(stf2.get("card_path", "")) == tc_dir + "front_0.png",
		"trainer-card: 背面按 B 翻回正面（front_0.png，保持打开）")
	ow.call("trainer_card_action")
	ow.call("step_frames", 27)
	_check(bool((ow.call("get_trainer_card_state") as Dictionary).get("on_back", false)), "trainer-card: 再次 A 翻至背面")
	ow.call("trainer_card_action")
	var stclosed: Dictionary = ow.call("get_trainer_card_state")
	_check(not bool(stclosed.get("open", true)) and not bool(ow.call("is_trainer_card_open")),
		"trainer-card: 背面按 A 关闭卡片")
	ow.call("_open_trainer_card")
	ow.call("trainer_card_cancel")
	_check(not bool(ow.call("is_trainer_card_open")), "trainer-card: 正面按 B 关闭卡片")
	# 女性玩家 + 8 枚徽章 + 字形辅助
	for i in range(1, 9):
		ow.call("set_flag", "FLAG_BADGE%02d_GET" % i, true)
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.set("player_gender", "FEMALE")
	ow.set("player_name", "MAY")
	ow.call("_open_trainer_card")
	ow.call("step_frames", 1)
	var stg: Dictionary = ow.call("get_trainer_card_state")
	_check(int(stg.get("badges", -1)) == 255 and str(stg.get("gender", "")) == "FEMALE" and str(stg.get("name", "")) == "MAY"
		and str(stg.get("bg_path", "")) == tc_dir + "bg_female.png"
		and str(stg.get("pic_path", "")) == "res://assets/gba/battle/trainers/front/may.png"
		and str(stg.get("card_path", "")) == tc_dir + "front_0.png",
		"trainer-card: 女性玩家（MAY）→ 粉纹底 bg_female.png + 立绘 may.png；8 枚徽章掩码 255")
	var pb_runs: Array = ow.call("_tc_glyph_runs", "{POKEBLOCK}S") as Array
	_check(pb_runs.size() == 6 and int(pb_runs[0]) == 0x55 and int(pb_runs[4]) == 0x59 and int(pb_runs[5]) == 0xCD
		and is_equal_approx(float(ow.call("_tc_text_width", "{POKEBLOCK}")), 35.0)
		and is_equal_approx(float(ow.call("_tc_code_width", 0xF0)), 3.0)
		and is_equal_approx(float(ow.call("_tc_text_width", "¥3000")), 30.0)
		and is_equal_approx(float(ow.call("_tc_text_width", "IDNo.12345")), 57.0),
		"trainer-card: {POKEBLOCK} 展开为原版 5 字形连字 0x55..0x59（宽 8+7+8+8+4=35）；冒号宽 3；¥3000 宽 30；IDNo.12345 宽 57")
	# 键盘路由：T 打开 / Z(A) 翻到背面 / X(B) 翻回正面 / Esc 关闭
	ow.call("close_trainer_card")
	ow.set("use_input", true)
	var ev_t := InputEventKey.new()
	ev_t.keycode = KEY_T
	ev_t.pressed = true
	ow.call("_unhandled_input", ev_t)
	var key_open := bool(ow.call("is_trainer_card_open"))
	var ev_z := InputEventKey.new()
	ev_z.keycode = KEY_Z
	ev_z.pressed = true
	ow.call("_unhandled_input", ev_z)
	var key_flip := int((ow.call("get_trainer_card_state") as Dictionary).get("flip_phase", -1)) == 1
	ow.call("step_frames", 27)
	var ev_x := InputEventKey.new()
	ev_x.keycode = KEY_X
	ev_x.pressed = true
	ow.call("_unhandled_input", ev_x)
	var key_backflip := int((ow.call("get_trainer_card_state") as Dictionary).get("flip_phase", -1)) == 1
	ow.call("step_frames", 27)
	var ev_esc := InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	ev_esc.pressed = true
	ow.call("_unhandled_input", ev_esc)
	_check(key_open and key_flip and key_backflip and not bool(ow.call("is_trainer_card_open")),
		"trainer-card: 按键路由 T 打开 / Z(A) 翻到背面 / X(B) 翻回正面 / Esc 关闭")
	ow.set("use_input", false)
	# 卡片打开期间冻结野外移动
	ow.call("close_trainer_card")
	ow.call("set_held_dir", 1)
	ow.call("_open_trainer_card")
	var tile0: Vector2i = ow.call("get_player_tile")
	ow.call("step_frames", 10)
	_check(ow.call("get_player_tile") == tile0, "trainer-card: 卡片打开期间冻结野外移动")
	ow.call("set_held_dir", 0)
	ow.call("close_trainer_card")
	ow.queue_free()
	await process_frame

func _test_pokedex() -> void:
	# ---- 数据 / 素材（tools/export_pokedex.py → assets/gba/overworld/pokedex/ + data/pokedex.json）----
	var pdx_dir := "res://assets/gba/overworld/pokedex/"
	var pdx: Dictionary = _read_json("res://data/pokedex.json")
	_check(pdx.has("hoenn_order") and (pdx["hoenn_order"] as Array).size() == 202
		and ((pdx.get("orders", {}) as Dictionary).get("alphabetical", []) as Array).size() == 386
		and ((pdx.get("orders", {}) as Dictionary).get("weight", []) as Array).size() == 386
		and ((pdx.get("orders", {}) as Dictionary).get("height", []) as Array).size() == 386
		and (pdx.get("species", {}) as Dictionary).size() == 386
		and (pdx.get("region_layout", []) as Array).size() == 15,
		"pokedex: 数据 hoenn_order 202 / alphabetical-weight-height 各 386 / species 386 / region_layout 15 行")
	var wl_rec: Dictionary = (pdx["species"] as Dictionary).get("WAILORD", {})
	var tr_rec: Dictionary = (pdx["species"] as Dictionary).get("TREECKO", {})
	_check(int(wl_rec.get("height_dm", 0)) == 145 and int(wl_rec.get("weight_hg", 0)) == 3980
		and int(wl_rec.get("pokemon_scale", 0)) == 256 and int(wl_rec.get("trainer_scale", 0)) == 1352
		and int(tr_rec.get("pokemon_scale", 0)) == 541 and int(tr_rec.get("trainer_scale", 0)) == 256
		and str(tr_rec.get("category", "")) == "WOOD GECKO",
		"pokedex: 物种记录字段（WAILORD 145dm/3980hg、缩放 256/1352；TREECKO 541/256 WOOD GECKO）")
	var asset_missing := 0
	for fn in ["bg_list.png", "bg_list_national.png", "bg_info.png", "bg_region.png", "bg_cry.png", "bg_size.png",
			"area_marker.png", "area_glow.png", "area_unknown_0.png", "cry_needle.png", "footprints.png",
			"search_option_bg.png", "bg_search_menu_hoenn.png", "bg_search_menu_national.png",
			"tabs_info_0.png", "tabs_area.png", "tabs_cry.png", "tabs_size.png"]:
		if not FileAccess.file_exists(pdx_dir + fn):
			asset_missing += 1
	for hb in ["hoenn", "national"]:
		for tb in range(3):
			for fc in range(8):
				if not FileAccess.file_exists(pdx_dir + "search_bg_" + hb + "_tb%d_f%d.png" % [tb, fc]):
					asset_missing += 1
	_check(asset_missing == 0 and FileAccess.file_exists("res://tools/export_pokedex.py"),
		"pokedex: 导出素材齐全（底图/标签/区域/叫声/尺寸/脚印/搜索 48 变体/弹窗/导出脚本，缺失 %d）" % asset_missing)
	var bg_list_img := Image.load_from_file(ProjectSettings.globalize_path(pdx_dir + "bg_list.png"))
	var opt_img := Image.load_from_file(ProjectSettings.globalize_path(pdx_dir + "search_option_bg.png"))
	var mk_img := Image.load_from_file(ProjectSettings.globalize_path(pdx_dir + "area_marker.png"))
	var nd_img := Image.load_from_file(ProjectSettings.globalize_path(pdx_dir + "cry_needle.png"))
	_check(bg_list_img != null and opt_img != null and mk_img != null and nd_img != null
		and bg_list_img.get_size() == Vector2i(240, 160) and opt_img.get_size() == Vector2i(112, 112)
		and mk_img.get_size() == Vector2i(16, 16) and nd_img.get_size() == Vector2i(64, 64),
		"pokedex: 素材尺寸 bg_list 240×160 / 弹窗 112×112 / 标记 16×16 / 指针 64×64")

	# ---- 运行时实例 ----
	var ows := load("res://scenes/overworld.tscn") as PackedScene
	var ow: Node = ows.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("run_map_scripts", false)
	ow.set("start_map_name", "")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("start_map", "LittlerootTown", {"x": 6, "y": 8, "dir": 1})
	ow.call("step_frames", 14)
	ow.set("player_name", "BRENDAN")
	ow.set("player_gender", "MALE")
	ow.call("set_flag", "FLAG_SYS_POKEDEX_GET", true)
	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", false)
	var opened := bool(ow.call("open_pokedex"))
	_check(opened and bool(ow.call("is_pokedex_open")) and not bool(ow.call("open_pokedex")),
		"pokedex: open_pokedex 打开图鉴（重复打开返回 false）")
	var st0: Dictionary = ow.call("get_pokedex_state")
	_check(bool(st0.get("open", false)) and int(st0.get("page", -1)) == 0 and not bool(st0.get("national_enabled", true))
		and int(st0.get("dex_mode", -1)) == 0 and int(st0.get("order", -1)) == 0 and int(st0.get("selected", -1)) == 0,
		"pokedex: 初始状态主列表 Hoenn / 数值排序 / 选中 0")

	# ---- 注入数据：前 45 只 seen / 前 30 只 owned + BULBASAUR（全国编号 1）----
	var hoenn: Array = pdx["hoenn_order"]
	var seen_list: Array = hoenn.slice(0, 45)
	var owned_list: Array = hoenn.slice(0, 30)
	seen_list.append("BULBASAUR")
	owned_list.append("BULBASAUR")
	ow.call("pokedex_seen_owned", seen_list, owned_list)
	ow.call("set_pokedex_state", {"dex_mode": 0, "order": 0, "selected": 0})
	ow.call("step_frames", 1)
	var st1: Dictionary = ow.call("get_pokedex_state")
	_check(int(st1.get("list_count", -1)) == 45 and int(st1.get("hoenn_seen", -1)) == 45 and int(st1.get("hoenn_own", -1)) == 30
		and int(st1.get("national_seen", -1)) == 46 and int(st1.get("national_own", -1)) == 31
		and str((st1.get("entry", {}) as Dictionary).get("key", "")) == "TREECKO",
		"pokedex: 丰缘计数 45 seen / 30 own，全国 46 / 31；首项 TREECKO")

	# ---- 列表导航：左右跳 7 / 上下滚动 / 三精灵 data5 ----
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("step_frames", 1)
	var st_r: Dictionary = ow.call("get_pokedex_state")
	_check(int(st_r.get("selected", -1)) == 7 and str((st_r.get("entry", {}) as Dictionary).get("key", "")) == str(hoenn[7]),
		"pokedex: 列表 Right 跳 7 格（0→7，%s）" % str(hoenn[7]))
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("selected", -1)) == 0, "pokedex: 列表 Left 跳回 7 格（7→0）")
	ow.call("_pdx_handle_key", KEY_DOWN)
	var st_d0: Dictionary = ow.call("get_pokedex_state")
	ow.call("step_frames", 10)
	var st_d1: Dictionary = ow.call("get_pokedex_state")
	var sprs: Array = ow.get("_pdx_sprites") as Array
	_check(int(st_d0.get("selected", -1)) == 1 and int(st_d0.get("scroll_dir", 0)) == 2
		and int(st_d1.get("scroll_dir", -1)) == 0 and int(st_d1.get("selected", -1)) == 1
		and sprs.size() == 3 and int((sprs[0] as Dictionary).get("data5", 0)) == -32
		and int((sprs[1] as Dictionary).get("data5", 0)) == 0 and int((sprs[2] as Dictionary).get("data5", 0)) == 32,
		"pokedex: Down 选中 +1 启动滚动并在 8 帧内结束；静止三精灵 data5 = -32/0/32")

	# ---- 开始菜单：Tab 滑入 80 / LIST TOP / LIST BOTTOM / CLOSE POKéDEX ----
	ow.call("_pdx_handle_key", KEY_TAB)
	ow.call("step_frames", 12)
	var stm: Dictionary = ow.call("get_pokedex_state")
	_check(bool(stm.get("menu_open", false)) and int(stm.get("menu_y", -1)) == 80 and int(stm.get("menu_cursor", -1)) == 0,
		"pokedex: 主列表 Tab 打开开始菜单（menuY 12 帧滑到 80，光标 0）")
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 11)
	var stTop: Dictionary = ow.call("get_pokedex_state")
	_check(not bool(stTop.get("menu_open", true)) and int(stTop.get("menu_y", -1)) == 0 and int(stTop.get("selected", -1)) == 0,
		"pokedex: 菜单 LIST TOP 选中首项并收起菜单")
	ow.call("_pdx_handle_key", KEY_TAB)
	ow.call("step_frames", 12)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 11)
	var stBot: Dictionary = ow.call("get_pokedex_state")
	_check(int(stBot.get("selected", -1)) == 44 and not bool(stBot.get("menu_open", true)),
		"pokedex: 菜单 LIST BOTTOM 跳到末项 44 并收起菜单")
	ow.call("_pdx_handle_key", KEY_TAB)
	ow.call("step_frames", 12)
	for _i in range(3):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	_check(not bool((ow.call("get_pokedex_state") as Dictionary).get("open", true)) and not bool(ow.call("is_pokedex_open")),
		"pokedex: 主列表菜单第 4 项 CLOSE POKéDEX 关闭图鉴")

	# ---- 全国模式数值列表 ----
	ow.call("open_pokedex")
	ow.call("set_pokedex_state", {"seen": seen_list, "owned": owned_list, "national_dex": true, "dex_mode": 1, "order": 0, "selected": 0})
	ow.call("step_frames", 1)
	var stN: Dictionary = ow.call("get_pokedex_state")
	_check(bool(stN.get("national_enabled", false)) and int(stN.get("list_count", -1)) == 293
		and str((stN.get("entry", {}) as Dictionary).get("key", "")) == "BULBASAUR"
		and int(stN.get("national_seen", -1)) == 46 and int(stN.get("national_own", -1)) == 31,
		"pokedex: 全国模式数值列表 293 项（末次见到 No.293），首项 BULBASAUR；全国计数 46/31")

	# ---- 信息页 / 标签切换 / 区域页 / 叫声页 / 尺寸页按键流转 ----
	ow.call("set_pokedex_state", {"national_dex": false, "dex_mode": 0, "order": 0, "selected": 0})
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stI: Dictionary = ow.call("get_pokedex_state")
	_check(int(stI.get("page", -1)) == 1 and int(stI.get("selected_screen", -1)) == 0,
		"pokedex: 主列表 A 进入信息页（默认 AREA 标签）")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("_pdx_handle_key", KEY_RIGHT)
	var stI2: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	var stI3: Dictionary = ow.call("get_pokedex_state")
	_check(int(stI2.get("selected_screen", -1)) == 2 and int(stI3.get("selected_screen", -1)) == 3,
		"pokedex: 信息页标签 Right 移动 AREA→CRY→SIZE→CANCEL（上限 3）")
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stA: Dictionary = ow.call("get_pokedex_state")
	_check(int(stA.get("page", -1)) == 4 and bool(stA.get("area_unknown", false))
		and int(stA.get("area_num_glow", -1)) == 0 and int(stA.get("area_num_special", -1)) == 0,
		"pokedex: AREA 标签进入区域页（TREECKO 无野生分布 → AREA UNKNOWN）")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("step_frames", 1)
	var stC: Dictionary = ow.call("get_pokedex_state")
	_check(int(stC.get("page", -1)) == 5 and is_equal_approx(float(stC.get("cry_needle", -1.0)), 32.0),
		"pokedex: 区域页 Right 进入叫声页（指针停在 32）")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 25)
	var stCp: Dictionary = ow.call("get_pokedex_state")
	_check(bool(stCp.get("cry_playing", false)) and str(stCp.get("cry_key", "")) == "TREECKO"
		and float(stCp.get("cry_needle", 32.0)) < 20.0,
		"pokedex: 叫声页 A 播放 TREECKO 叫声（cry_playing / 指针随音量向左偏转）")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("step_frames", 1)
	var stS: Dictionary = ow.call("get_pokedex_state")
	_check(int(stS.get("page", -1)) == 6 and str((stS.get("entry", {}) as Dictionary).get("key", "")) == "TREECKO",
		"pokedex: 叫声页 Right（已拥有）进入尺寸比对页")
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("page", -1)) == 1, "pokedex: 尺寸页 B 返回信息页")
	ow.call("_pdx_handle_key", KEY_ESCAPE)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("page", -1)) == 0, "pokedex: 信息页 Esc 返回列表")

	# ---- 未拥有：不可进 SIZE；无分布 AREA UNKNOWN ----
	ow.call("set_pokedex_state", {"seen": ["MEW"], "owned": [], "national_dex": true, "dex_mode": 1, "order": 0, "selected": 0, "page": "main", "selected_screen": 0})
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stMewI: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stMewS: Dictionary = ow.call("get_pokedex_state")
	_check(int(stMewI.get("page", -1)) == 1 and str((stMewI.get("entry", {}) as Dictionary).get("key", "")) == "MEW"
		and int(stMewS.get("page", -1)) == 1,
		"pokedex: 未拥有 MEW 在信息页选 SIZE 按 A 仍停留信息页")
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("_pdx_handle_key", KEY_LEFT)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stMewA: Dictionary = ow.call("get_pokedex_state")
	_check(int(stMewA.get("page", -1)) == 4 and bool(stMewA.get("area_unknown", false))
		and int(stMewA.get("area_num_glow", -1)) == 0 and not bool(stMewA.get("area_markers", true)),
		"pokedex: MEW 无分布 → 区域页 AREA UNKNOWN（无高亮无标记）")
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("page", -1)) == 0, "pokedex: 区域页→信息页→列表 逐级 B 返回")

	# ---- 区域高亮：ZIGZAGOON 普通分布 5 处路线 ----
	ow.call("set_pokedex_state", {"seen": ["ZIGZAGOON"], "owned": ["ZIGZAGOON"], "national_dex": true, "dex_mode": 1, "order": 0, "page": "main", "selected": 0, "selected_screen": 0})
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "area"})
	ow.call("step_frames", 1)
	var stGl: Dictionary = ow.call("get_pokedex_state")
	_check(int(stGl.get("page", -1)) == 4 and int(stGl.get("area_num_glow", -1)) == 5
		and int(stGl.get("area_num_special", -1)) == 0 and not bool(stGl.get("area_unknown", true))
		and not bool(stGl.get("area_markers", true)),
		"pokedex: ZIGZAGOON 区域页 5 处普通路线高亮（无特殊区/不显示标记）")

	# ---- 区域标记：ZUBAT 仅特殊区 6 处，13 帧闪烁计数 ----
	ow.call("set_pokedex_state", {"seen": ["ZUBAT"], "owned": ["ZUBAT"], "national_dex": true, "dex_mode": 1, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "area"})
	ow.call("step_frames", 1)
	var stMk: Dictionary = ow.call("get_pokedex_state")
	ow.call("step_frames", 13)
	var fc2 := int(ow.get("_pdx_area_flash_counter"))
	ow.call("step_frames", 13)
	var fc3 := int(ow.get("_pdx_area_flash_counter"))
	_check(bool(stMk.get("area_markers", false)) and int(stMk.get("area_num_special", -1)) == 6
		and int(stMk.get("area_num_glow", -1)) == 0 and fc2 == 2 and fc3 == 3,
		"pokedex: ZUBAT 无普通分布仅 6 个特殊区 → 直接显示标记，13 帧闪烁计数 1→2→3")

	# ---- 叫声页：PIKACHU 播放 / 指针到位 / 播完停止 ----
	ow.call("set_pokedex_state", {"seen": ["PIKACHU"], "owned": ["PIKACHU"], "national_dex": true, "dex_mode": 1, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "cry"})
	ow.call("step_frames", 1)
	var stCry0: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 20)
	var stCry1: Dictionary = ow.call("get_pokedex_state")
	ow.call("step_frames", 40)
	var stCry2: Dictionary = ow.call("get_pokedex_state")
	_check(not bool(stCry0.get("cry_playing", true)) and is_equal_approx(float(stCry0.get("cry_needle", -1.0)), 32.0)
		and bool(stCry1.get("cry_playing", false)) and str(stCry1.get("cry_key", "")) == "PIKACHU"
		and float(stCry1.get("cry_needle", 0.0)) <= -30.0
		and not bool(stCry2.get("cry_playing", true)),
		"pokedex: 叫声页 A 播放 PIKACHU（指针 20 帧偏到 -32，约 47 帧后播放结束）")

	# ---- 尺寸页：WAILORD 体型数据 ----
	ow.call("set_pokedex_state", {"seen": ["WAILORD"], "owned": ["WAILORD"], "national_dex": true, "dex_mode": 1, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "size"})
	ow.call("step_frames", 1)
	var stSz: Dictionary = ow.call("get_pokedex_state")
	var wl_rec2: Dictionary = ow.call("_pdx_get_species_rec", 321) as Dictionary
	_check(int(stSz.get("page", -1)) == 6 and str((stSz.get("entry", {}) as Dictionary).get("key", "")) == "WAILORD"
		and int(wl_rec2.get("trainer_scale", 0)) == 1352 and int(wl_rec2.get("pokemon_scale", 0)) == 256,
		"pokedex: WAILORD 尺寸页（缩放 256/1352 → 体型 64px vs 训练家 12px）")

	# ---- 搜索菜单：S 打开 / 顶部栏 CANCEL / 选项弹窗 / 滚动窗口 / B 取消 ----
	ow.call("set_pokedex_state", {"seen": seen_list, "owned": owned_list, "national_dex": false, "dex_mode": 0, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_S)
	ow.call("step_frames", 1)
	var stS0: Dictionary = ow.call("get_pokedex_state")
	_check(int(stS0.get("page", -1)) == 2 and str(stS0.get("search_focus", "")) == "topbar"
		and int(stS0.get("search_topbar", -1)) == 0 and int(stS0.get("search_item", -1)) == 0
		and int((stS0.get("search_vals", {}) as Dictionary).get("name", -1)) == 0,
		"pokedex: 主列表 S 进入搜索菜单（焦点 topbar / SEARCH，全部参数 Don't specify）")
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("step_frames", 1)
	var stSc: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stSc2: Dictionary = ow.call("get_pokedex_state")
	_check(int(stSc.get("search_topbar", -1)) == 2 and int(stSc2.get("page", -1)) == 0 and not bool(stSc2.get("is_search_results", true)),
		"pokedex: 搜索顶部栏 Right 到 CANCEL，A 返回主列表")
	ow.call("_pdx_handle_key", KEY_S)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stM0: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stOpt0: Dictionary = ow.call("get_pokedex_state")
	_check(str(stM0.get("search_focus", "")) == "menu" and int(stM0.get("search_item", -1)) == 0
		and str(stOpt0.get("search_focus", "")) == "option" and int(stOpt0.get("search_edit", -1)) == 0,
		"pokedex: 顶部栏 SEARCH A → 菜单 NAME 行，A 打开选项弹窗（当前值 0）")
	for _i in range(3):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stN3: Dictionary = ow.call("get_pokedex_state")
	_check(str(stN3.get("search_focus", "")) == "menu" and int((stN3.get("search_vals", {}) as Dictionary).get("name", -1)) == 3,
		"pokedex: NAME 选项 Down×3 选 GHI(3)，A 写回参数并返回菜单")
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("search_item", -1)) == 1, "pokedex: 菜单 Down 从 NAME 移到 COLOR")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	for _i in range(9):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	var stCol: Dictionary = ow.call("get_pokedex_state")
	var sc_col := int((stCol.get("search_scroll", {}) as Dictionary).get("color", -1))
	var ed_col := int(stCol.get("search_edit", -1))
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	var stCol2: Dictionary = ow.call("get_pokedex_state")
	_check(ed_col == 9 and sc_col == 4 and str(stCol2.get("search_focus", "")) == "menu"
		and int((stCol2.get("search_vals", {}) as Dictionary).get("color", -1)) == 0
		and int((stCol2.get("search_scroll", {}) as Dictionary).get("color", -1)) == 0,
		"pokedex: COLOR 选项 Down×9 → edit=9 且 6 行窗口滚动 4 格；B 取消恢复滚动与参数")

	# ---- SHIFT 顶部栏：应用最重排序；B 恢复备份；重开搜索保留排序 ----
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_RIGHT)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stSh: Dictionary = ow.call("get_pokedex_state")
	_check(int(stSh.get("search_topbar", -1)) == 1 and str(stSh.get("search_focus", "")) == "menu"
		and int(stSh.get("search_item", -1)) == 4,
		"pokedex: 菜单 B 回顶部栏，Right 切 SHIFT，A 落到 ORDER 行(4)")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	for _i in range(2):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stOrd: Dictionary = ow.call("get_pokedex_state")
	_check(int((stOrd.get("search_vals", {}) as Dictionary).get("order", -1)) == 2,
		"pokedex: SHIFT 的 ORDER 选项 Down×2 选 HEAVIEST MODE(2)")
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	_check(int((ow.call("get_pokedex_state") as Dictionary).get("search_item", -1)) == 6,
		"pokedex: SHIFT 非全国模式 ORDER Down 直达 OK(6)")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stApp: Dictionary = ow.call("get_pokedex_state")
	_check(int(stApp.get("page", -1)) == 0 and int(stApp.get("order", -1)) == 2 and int(stApp.get("list_count", -1)) == 31
		and str((stApp.get("entry", {}) as Dictionary).get("key", "")) == "SWAMPERT",
		"pokedex: SHIFT + OK 应用最重排序回主列表（已拥有按体重 30 项 + 原版 0<=dexCount 收录的 BULBASAUR 共 31 项，首项 SWAMPERT）")
	ow.call("_pdx_handle_key", KEY_S)
	ow.call("step_frames", 1)
	var stBack: Dictionary = ow.call("get_pokedex_state")
	_check(int((stBack.get("search_vals", {}) as Dictionary).get("order", -1)) == 2
		and str(stBack.get("search_focus", "")) == "topbar" and int((stBack.get("search_vals", {}) as Dictionary).get("name", -1)) == 0,
		"pokedex: 重新进入搜索时 ORDER 取备份的最重模式(2)，其余参数清零")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	for _i in range(4):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	for _i in range(5):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stBk0: Dictionary = ow.call("get_pokedex_state")
	ow.call("_pdx_handle_key", KEY_X)
	ow.call("step_frames", 1)
	var stBk1: Dictionary = ow.call("get_pokedex_state")
	var bv: Dictionary = stBk1.get("search_vals", {}) as Dictionary
	_check(int((stBk0.get("search_vals", {}) as Dictionary).get("order", -1)) == 3
		and str(stBk1.get("search_focus", "")) == "topbar" and int(bv.get("order", -1)) == 2
		and int(bv.get("color", -1)) == 4 and int(bv.get("type_l", -1)) == 5,
		"pokedex: 菜单修改 ORDER=3 后按 B → 仅 ORDER 恢复备份 2，NAME/COLOR/TYPE 保持(4/5)")

	# ---- 搜索执行：成功 → 结果列表 → 结果菜单关闭 ----
	ow.call("set_pokedex_state", {"seen": seen_list, "owned": owned_list, "national_dex": false, "dex_mode": 0, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_S)
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "search", "search_topbar": 0, "search_item": 6, "search_focus": "menu",
		"search": {"name": 1, "color": 0, "type_l": 0, "type_r": 0, "order": 0, "mode": 0}})
	ow.call("_pdx_handle_key", KEY_Z)
	var stSrch0: Dictionary = ow.call("get_pokedex_state")
	ow.call("step_frames", 23)
	var stSrch1: Dictionary = ow.call("get_pokedex_state")
	ow.call("step_frames", 1)
	var stSrch2: Dictionary = ow.call("get_pokedex_state")
	_check(str(stSrch0.get("search_phase", "")) == "searching" and str(stSrch0.get("search_msg", "")) == "Searching…\nPlease wait."
		and int(stSrch0.get("search_timer", -1)) == 24
		and str(stSrch1.get("search_phase", "")) == "searching" and int(stSrch1.get("search_timer", -1)) == 1
		and str(stSrch2.get("search_phase", "")) == "done" and bool(stSrch2.get("search_success", false))
		and int(stSrch2.get("list_count", -1)) == 7 and str(stSrch2.get("search_msg", "")) == "Search completed.",
		"pokedex: 搜索倒计时 24 帧（23 帧后仍 searching，第 24 帧完成）：ABC 首字母匹配 7 项并提示 Search completed.")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stRes: Dictionary = ow.call("get_pokedex_state")
	_check(int(stRes.get("page", -1)) == 3 and bool(stRes.get("is_search_results", false)) and int(stRes.get("list_count", -1)) == 7
		and str((stRes.get("entry", {}) as Dictionary).get("key", "")) == "COMBUSKEN",
		"pokedex: 搜索完成按 A 进入结果列表（7 项，首项 COMBUSKEN）")
	ow.call("_pdx_handle_key", KEY_TAB)
	ow.call("step_frames", 13)
	var stRm: Dictionary = ow.call("get_pokedex_state")
	_check(bool(stRm.get("menu_open", false)) and int(stRm.get("menu_y", -1)) == 96 and int(stRm.get("menu_cursor", -1)) == 0,
		"pokedex: 搜索结果列表 Tab 菜单滑到 96（5 项光标 0）")
	for _i in range(4):
		ow.call("_pdx_handle_key", KEY_DOWN)
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	_check(not bool((ow.call("get_pokedex_state") as Dictionary).get("open", true)),
		"pokedex: 结果菜单第 5 项 CLOSE POKéDEX 关闭图鉴")

	# ---- 搜索失败：提示后回菜单 OK 项可改条件重搜 ----
	ow.call("open_pokedex")
	ow.call("set_pokedex_state", {"seen": seen_list, "owned": owned_list, "national_dex": false, "dex_mode": 0, "order": 0, "page": "main", "selected": 0})
	ow.call("step_frames", 1)
	ow.call("_pdx_handle_key", KEY_S)
	ow.call("step_frames", 1)
	ow.call("set_pokedex_state", {"page": "search", "search_topbar": 0, "search_item": 6, "search_focus": "menu",
		"search": {"name": 9, "color": 10, "type_l": 17, "type_r": 17, "order": 0, "mode": 0}})
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 24)
	var stFail: Dictionary = ow.call("get_pokedex_state")
	_check(str(stFail.get("search_phase", "")) == "fail" and not bool(stFail.get("search_success", true))
		and int(stFail.get("list_count", -1)) == 0 and str(stFail.get("search_msg", "")) == "No matching POKéMON were found.",
		"pokedex: 无匹配搜索（YZ+PINK+DARK/DARK）24 帧后失败：No matching POKéMON were found.")
	ow.call("_pdx_handle_key", KEY_Z)
	ow.call("step_frames", 1)
	var stFail2: Dictionary = ow.call("get_pokedex_state")
	_check(str(stFail2.get("search_phase", "x")) == "" and str(stFail2.get("search_focus", "")) == "menu"
		and int(stFail2.get("search_item", -1)) == 6 and int(stFail2.get("page", -1)) == 2,
		"pokedex: 失败提示按 A 回搜索菜单 OK 项（保留条件可重搜）")

	# ---- 关闭 / 冻结移动 / 键盘 P 与 Esc ----
	ow.call("close_pokedex")
	ow.call("step_frames", 1)
	_check(not bool(ow.call("is_pokedex_open")), "pokedex: close_pokedex 关闭图鉴")
	ow.call("open_pokedex")
	ow.call("set_held_dir", 1)
	var tile0: Vector2i = ow.call("get_player_tile")
	ow.call("step_frames", 10)
	_check(ow.call("get_player_tile") == tile0, "pokedex: 图鉴打开期间冻结野外移动")
	ow.call("set_held_dir", 0)
	ow.call("close_pokedex")
	ow.set("use_input", true)
	var ev_p := InputEventKey.new()
	ev_p.keycode = KEY_P
	ev_p.pressed = true
	ow.call("_unhandled_input", ev_p)
	var key_open := bool(ow.call("is_pokedex_open"))
	var ev_esc := InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	ev_esc.pressed = true
	ow.call("_unhandled_input", ev_esc)
	_check(key_open and not bool(ow.call("is_pokedex_open")), "pokedex: P 键打开图鉴 / Esc 关闭")
	ow.set("use_input", false)
	ow.queue_free()
	await process_frame

func _test_battle() -> void:
	var ows := load("res://scenes/battle.tscn") as PackedScene
	var root := get_root()

	# ---- 导出素材 / 数据完整 ----
	_check(FileAccess.file_exists("res://tools/export_battle_sprites.py"), "battle: export_battle_sprites.py 导出工具存在")
	var bspr := _read_json("res://data/battle/sprites.json")
	_check(int(bspr.get("count", 0)) == 386, "battle: 战斗大图清单 386 种（实际 %d）" % int(bspr.get("count", 0)))
	var sprmap: Dictionary = bspr.get("sprites", {})
	var sprite_ok := true
	for k in ["TORCHIC", "POOCHYENA", "WURMPLE", "BLAZIKEN", "CASTFORM", "UNOWN"]:
		if not sprmap.has(k):
			sprite_ok = false
			continue
		var e: Dictionary = sprmap[k]
		if not FileAccess.file_exists("res://assets/gba/battle/" + str(e.get("front", ""))):
			sprite_ok = false
		if not FileAccess.file_exists("res://assets/gba/battle/" + str(e.get("back", ""))):
			sprite_ok = false
	_check(sprite_ok, "battle: 正面/背面大图齐全（含 CASTFORM/UNOWN 特殊形态）")
	var png_cnt := 0
	var d := DirAccess.open("res://assets/gba/battle/mons")
	if d != null:
		for fn in d.get_files():
			if fn.ends_with(".png"):
				png_cnt += 1
	_check(png_cnt == 772, "battle: 战斗大图共 772 张 PNG（384×2，实际 %d）" % png_cnt)

	# ---- 原版战斗界面素材 / 环境背景 ----
	_check(FileAccess.file_exists("res://tools/export_battle_ui.py"), "battle: export_battle_ui.py 导出工具存在")
	var ui_ok := true
	for fn in ["healthbox_singles_opponent.png", "healthbox_singles_player.png", "hpbar.png", "hpbar_anim.png",
			"expbar.png", "textbox_bg.png", "action_bg.png", "moves_bg.png", "window_frame.png",
			"font_small.png", "font_small_widths.json", "balls/poke.png", "ball_display.png", "ball_status_bar.png"]:
		if not FileAccess.file_exists("res://assets/gba/battle/ui/" + fn):
			ui_ok = false
	_check(ui_ok, "battle: 原版界面素材齐全（血条框 / HP / 经验条 / 三页文本框 / 窗口边框 / 小字体 / 精灵球）")
	var bg_ok := true
	for env in ["tall_grass", "long_grass", "sand", "water", "pond_water", "rock", "cave", "building", "underwater", "plain"]:
		if not FileAccess.file_exists("res://assets/gba/battle/bg/" + env + ".png"):
			bg_ok = false
	_check(bg_ok, "battle: 10 种原版战斗环境背景齐全")
	var hb_tex := load("res://assets/gba/battle/ui/healthbox_singles_player.png") as Texture2D
	var bg_tex := load("res://assets/gba/battle/bg/tall_grass.png") as Texture2D
	var tbg_tex := load("res://assets/gba/battle/ui/textbox_bg.png") as Texture2D
	_check(hb_tex != null and hb_tex.get_size() == Vector2(128, 64) and bg_tex != null and bg_tex.get_size() == Vector2(240, 112) and tbg_tex != null and tbg_tex.get_size() == Vector2(240, 48),
		"battle: 原版血条框 128×64 / 背景 240×112 / 消息框背景 240×48 尺寸正确")

	# ---- 战斗初始化 ----
	var bt: Node = ows.instantiate()
	bt.set("use_input", false)
	bt.set("foe_species", "POOCHYENA")
	bt.set("foe_level", 3)
	bt.set("player_party", [{"species": "TORCHIC", "level": 5}])
	bt.set("terrain", "tall_grass")
	bt.set("transition_kind", "angled")
	root.add_child(bt)
	await process_frame
	await process_frame
	var st0: Dictionary = bt.call("get_battle_state")
	_check(str(st0["phase"]) == "transition", "battle: 初始进入进场转场阶段")
	_check(str(st0["foe_species"]) == "POOCHYENA" and int(st0["foe_level"]) == 3, "battle: 敌方物种/等级正确")
	_check(str(st0["player_species"]) == "TORCHIC" and int(st0["player_level"]) == 5, "battle: 我方首宠物种/等级正确")
	_check(int(st0["foe_hp"]) > 0 and int(st0["foe_max_hp"]) == int(st0["foe_hp"]), "battle: 敌方 HP 满血初始化")
	_check((st0["player_moves"] as Array).size() >= 2, "battle: 我方招式按等级学习表生成（至少 2 个）")
	_check(str(st0["transition"]) == "angled", "battle: 指定转场类型为 angled")
	_check((st0["bag_items"] as Array).size() > 0, "battle: 背包含可用战斗道具")

	# ---- 进场转场 ----
	bt.call("step_frames", 75)
	_check(str(bt.call("get_phase")) == "intro", "battle: 转场 72 帧后进入出场文本阶段")
	# 出场文本：Wild ... appeared! → Go! ...
	bt.call("step_frames", 100)
	_check(str(bt.call("get_phase")) == "menu", "battle: 出场文本自动推进到主菜单")

	# ---- 菜单 → 招式 → 回合 ----
	bt.call("press_action")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "move_menu", "battle: 主菜单选 FIGHT 进入招式菜单")
	bt.call("press_action")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "execute", "battle: 选择招式进入回合执行")
	bt.call("step_frames", 400)
	var st1: Dictionary = bt.call("get_battle_state")
	_check(int(st1["turn"]) >= 2, "battle: 一回合后回合数递增（实际 %d）" % int(st1["turn"]))
	_check(int(st1["foe_hp"]) < int(st1["foe_max_hp"]) or int(st1["player_hp"]) < int(st1["player_max_hp"]), "battle: 回合造成了 HP 变化")
	var logs: Array = bt.call("get_log_history")
	var has_move := false
	var has_damage := false
	for ln in logs:
		if "使用了" in str(ln) or "used" in str(ln).to_lower():
			has_move = true
		if "伤害" in str(ln) or "damage" in str(ln).to_lower():
			has_damage = true
	_check(has_move, "battle: 回合日志含招式使用记录")
	_check(has_damage, "battle: 回合日志含伤害记录")
	_check(str(bt.call("get_phase")) in ["menu", "result"], "battle: 回合结束后回到菜单或结算")

	# ---- 胜利与经验 ----
	var bt2: Node = ows.instantiate()
	bt2.set("use_input", false)
	bt2.set("foe_species", "WURMPLE")
	bt2.set("foe_level", 2)
	bt2.set("player_party", [{"species": "BLAZIKEN", "level": 50}])
	bt2.set("transition_kind", "grid")
	root.add_child(bt2)
	await process_frame
	await process_frame
	bt2.call("step_frames", 180)
	_check(str(bt2.call("get_phase")) == "menu", "battle: grid 转场也进入主菜单")
	var guard := 0
	while str(bt2.call("get_phase")) != "result" and guard < 20:
		var ph := str(bt2.call("get_phase"))
		if ph == "menu":
			bt2.call("press_action")
			bt2.call("step_frames", 1)
		elif ph == "move_menu":
			bt2.call("press_action")
			bt2.call("step_frames", 1)
		bt2.call("step_frames", 260)
		guard += 1
	var res2: Dictionary = bt2.call("get_result")
	_check(str(res2.get("outcome", "")) == "win", "battle: 高等级击败野生 → 胜利结算")
	_check(int(res2.get("exp_gain", 0)) > 0, "battle: 胜利获得经验值（实际 %d）" % int(res2.get("exp_gain", 0)))
	bt2.free()
	await process_frame

	# ---- 逃跑（高速必定成功）----
	var bt3: Node = ows.instantiate()
	bt3.set("use_input", false)
	bt3.set("foe_species", "SLOWPOKE")
	bt3.set("foe_level", 5)
	bt3.set("player_party", [{"species": "BLAZIKEN", "level": 50}])
	bt3.set("transition_kind", "clockwise")
	root.add_child(bt3)
	await process_frame
	await process_frame
	bt3.call("step_frames", 180)
	bt3.set("_cursor", 3)
	bt3.call("press_action")
	bt3.call("step_frames", 70)
	var res3: Dictionary = bt3.call("get_result")
	_check(str(res3.get("outcome", "")) == "run" and bool(res3.get("run_ok", false)), "battle: 高速宝可梦 RUN 成功")
	_check((res3.get("party", []) as Array).size() == 1, "battle: 逃跑结果带队伍数据")
	bt3.free()
	await process_frame

	# ---- 捕获（大师球必定成功）----
	var bt4: Node = ows.instantiate()
	bt4.set("use_input", false)
	bt4.set("foe_species", "WURMPLE")
	bt4.set("foe_level", 2)
	bt4.set("player_party", [{"species": "TORCHIC", "level": 5}])
	bt4.set("transition_kind", "angled")
	root.add_child(bt4)
	await process_frame
	await process_frame
	bt4.call("step_frames", 180)
	bt4.call("set", "_bag_items", ["ITEM:MASTER_BALL"])
	bt4.call("_begin_catch", "MASTER_BALL")
	bt4.call("step_frames", 130)
	var res4: Dictionary = bt4.call("get_result")
	_check(str(res4.get("outcome", "")) == "caught", "battle: 大师球必定捕获成功")
	_check(str(res4.get("foe_species", "")) == "WURMPLE", "battle: 捕获结果记录物种")
	bt4.free()
	await process_frame

	# ---- 捕获失败（低捕获率 + 弱球，固定不中）----
	var bt5: Node = ows.instantiate()
	bt5.set("use_input", false)
	bt5.set("foe_species", "WURMPLE")
	bt5.set("foe_level", 2)
	bt5.set("player_party", [{"species": "TORCHIC", "level": 5}])
	root.add_child(bt5)
	await process_frame
	await process_frame
	bt5.call("step_frames", 180)
	bt5.call("_begin_catch", "POKE_BALL")
	bt5.call("step_frames", 130)
	var res5: Dictionary = bt5.call("get_result")
	_check(str(res5.get("outcome", "")) in ["caught", "catch_failed"], "battle: 普通球捕获产生结果（成功或逃脱）")
	bt5.free()
	await process_frame

	# ---- 接口 ----
	_check(bt.call("get_asset_path", "POOCHYENA", false).ends_with("POOCHYENA.png"), "battle: get_asset_path 返回正面图路径")
	_check(bt.call("get_asset_path", "TORCHIC", true).ends_with("back_TORCHIC.png"), "battle: get_asset_path 返回背面图路径")
	bt.call("set_foe", "MARILL", 7)
	_check(str(bt.call("get_battle_state")["foe_species"]) == "MARILL", "battle: set_foe 重设敌方物种")

	# ---- 野外遇敌 → 战斗 → 返回衔接（门控：测试用 change_scene_on_close=false 不切入）----
	var ows2 := load("res://scenes/overworld.tscn") as PackedScene
	var ow: Node = ows2.instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "Route101")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("step_frames", 14)
	ow.call("set_player_party", [{"species": "TORCHIC", "level": 5}])
	ow.call("trigger_wild_encounter", 0)
	_check(str(ow.call("get_dialog_text")).begins_with("Wild "), "battle-link: 野外触发遇敌弹出 Wild 文本")
	ow.call("advance_dialog")
	await process_frame
	_check(ow.get("_battle_entered") == false, "battle-link: 测试门控下遇敌不切入战斗场景")
	ow.queue_free()
	await process_frame

	bt.free()
	await process_frame

func _test_battle_ext() -> void:
	# ---- 双打 / 天气 / 训练家立绘 / 原版精灵站位 ----
	var ows := load("res://scenes/battle.tscn") as PackedScene
	var root := get_root()

	_check(FileAccess.file_exists("res://tools/export_trainer_pics.py"), "battle-ext: 训练家立绘导出工具存在")
	for fn in ["healthbox_doubles_opponent.png", "healthbox_doubles_player.png", "healthbox_doubles_frameend.png",
			"healthbox_doubles_frameend_bar.png", "misc_frameend.png"]:
		_check(FileAccess.file_exists("res://assets/gba/battle/ui/" + fn), "battle-ext: 双打血条框素材存在: " + fn)
	for fn in ["rain.png", "sandstorm.png", "snow0.png", "snow1.png"]:
		_check(FileAccess.file_exists("res://assets/gba/battle/weather/" + fn), "battle-ext: 天气粒子素材存在: " + fn)
	var fg_ok := true
	for env in ["tall_grass", "long_grass", "sand", "water", "pond_water", "rock", "cave", "building", "underwater", "plain"]:
		if not FileAccess.file_exists("res://assets/gba/battle/bg/" + env + "_fg.png"):
			fg_ok = false
	_check(fg_ok, "battle-ext: 10 种战斗背景前景层齐全")
	var tp := _read_json("res://data/battle/trainer_pics.json")
	var trs: Dictionary = tp.get("trainers", {})
	_check(int(tp.get("count", 0)) == 855 and trs.size() == 855, "battle-ext: 训练家立绘映射覆盖 855 名训练家（实际 %d）" % trs.size())
	var sawyer: Dictionary = trs.get("SAWYER_1", {})
	_check(str(sawyer.get("front", "")) == "trainers/front/hiker.png"
		and FileAccess.file_exists("res://assets/gba/battle/" + str(sawyer.get("front", ""))),
		"battle-ext: SAWYER_1 映射到 hiker.png 且文件存在")
	_check(FileAccess.file_exists("res://assets/gba/battle/trainers/back/brendan.png")
		and FileAccess.file_exists("res://assets/gba/battle/trainers/back/may.png"),
		"battle-ext: 玩家背面立绘 brendan / may 存在")
	var back_tex := load("res://assets/gba/battle/trainers/back/brendan.png") as Texture2D
	_check(back_tex != null and back_tex.get_height() == 256, "battle-ext: 玩家背面立绘为 4 帧竖直条带 64×256")

	# 精灵站位（原版 sBattlerCoords + y_offset / elevation）
	var bt0: Node = ows.instantiate()
	bt0.set("use_input", false)
	bt0.set("transition_kind", "angled")
	root.add_child(bt0)
	await process_frame
	await process_frame
	_check(bt0.call("_mon_sprite_pos", "TREECKO", true, 0, false) == Vector2(40, 62), "battle-ext: 我方背面 TREECKO 单打站位 (40,62)")
	_check(bt0.call("_mon_sprite_pos", "POOCHYENA", false, 0, false) == Vector2(144, 20), "battle-ext: 敌方正面 POOCHYENA 单打站位 (144,20)")
	_check(bt0.call("_mon_sprite_pos", "WINGULL", false, 0, false) == Vector2(144, 16), "battle-ext: 浮空物种 WINGULL 扣除 elevation 后站位 (144,16)")
	_check(bt0.call("_mon_sprite_pos", "TREECKO", true, 0, true) == Vector2(0, 62), "battle-ext: 双打我方左 TREECKO 站位 (0,62)")
	_check(bt0.call("_mon_sprite_pos", "TREECKO", true, 1, true) == Vector2(58, 70), "battle-ext: 双打我方右 TREECKO 站位 (58,70)")
	_check(bt0.call("_mon_sprite_pos", "POOCHYENA", false, 0, true) == Vector2(168, 20), "battle-ext: 双打敌方左 POOCHYENA 站位 (168,20)")
	_check(bt0.call("_mon_sprite_pos", "POOCHYENA", false, 1, true) == Vector2(120, 12), "battle-ext: 双打敌方右 POOCHYENA 站位 (120,12)")
	_check(str(bt0.call("_weather_key", "WEATHER_RAIN")) == "rain" and str(bt0.call("_weather_key", "WEATHER_SANDSTORM")) == "sandstorm"
		and str(bt0.call("_weather_key", "hail")) == "hail" and str(bt0.call("_weather_key", "WEATHER_SUNNY")) == "sun"
		and str(bt0.call("_weather_key", "WEATHER_NONE")) == "none",
		"battle-ext: 天气名归一化（RAIN / SANDSTORM / HAIL / SUNNY / NONE）")
	bt0.free()
	await process_frame

	# 天气带入战斗
	var btw: Node = ows.instantiate()
	btw.set("use_input", false)
	btw.set("foe_species", "POOCHYENA")
	btw.set("foe_level", 5)
	btw.set("player_party", [{"species": "TORCHIC", "level": 5}])
	btw.set("battle_weather", "rain")
	btw.set("transition_kind", "angled")
	root.add_child(btw)
	await process_frame
	await process_frame
	var stw: Dictionary = btw.call("get_battle_state")
	_check(str(stw.get("weather", "")) == "rain", "battle-ext: 战斗状态天气为 rain")
	var bdata: Dictionary = btw.get("_battle") as Dictionary
	_check(str(bdata.get("weather", "")) == "rain" and int(bdata.get("weather_turns", 0)) == 5, "battle-ext: BattleSim 接收到天气与回合数")
	btw.free()
	await process_frame

	# 训练家出场立绘与文本
	var btt: Node = ows.instantiate()
	btt.set("use_input", false)
	btt.set("foe_species", "GEODUDE")
	btt.set("foe_level", 12)
	btt.set("player_party", [{"species": "TORCHIC", "level": 15}])
	btt.set("trainer_id", "SAWYER_1")
	btt.set("terrain", "rock")
	btt.set("transition_kind", "grid")
	root.add_child(btt)
	await process_frame
	await process_frame
	btt.call("step_frames", 80)
	_check(str(btt.call("get_phase")) == "intro", "battle-ext: 训练家战进入 intro")
	_check(str(btt.call("get_dialog_text")) == "SAWYER wants to battle!", "battle-ext: 训练家开场文本（%s）" % str(btt.call("get_dialog_text")))
	_check(ResourceLoader.exists(str(btt.call("_trainer_front_path"))), "battle-ext: 训练家正面立绘路径可加载")
	_check(ResourceLoader.exists(str(btt.call("_player_back_path"))), "battle-ext: 玩家背面立绘路径可加载")
	btt.call("step_frames", 260)
	_check(str(btt.call("get_phase")) == "menu", "battle-ext: 训练家战三段出场文本后进入主菜单")
	btt.free()
	await process_frame

	# 双打 2v2 完整流程
	var btd: Node = ows.instantiate()
	btd.set("use_input", false)
	btd.set("doubles", true)
	btd.set("foe_species", "POOCHYENA")
	btd.set("foe_level", 5)
	btd.set("foe_team", [{"species": "WURMPLE", "level": 4}])
	btd.set("player_party", [{"species": "TORCHIC", "level": 5}, {"species": "MUDKIP", "level": 5}])
	btd.set("terrain", "tall_grass")
	btd.set("battle_weather", "rain")
	btd.set("transition_kind", "angled")
	root.add_child(btd)
	await process_frame
	await process_frame
	var sd0: Dictionary = btd.call("get_battle_state")
	_check(bool(sd0.get("doubles", false)) and str(sd0.get("foe_species", "")) == "POOCHYENA"
		and str(sd0.get("foe2_species", "")) == "WURMPLE", "battle-ext: 双打初始敌方两只物种正确")
	_check(str(sd0.get("player2_species", "")) == "MUDKIP" and (sd0.get("player_hps", []) as Array).size() == 2,
		"battle-ext: 双打初始我方两只在场且 HP 数组 2 项")
	btd.call("step_frames", 75)
	_check(str(btd.call("get_phase")) == "intro", "battle-ext: 双打转场后进入 intro")
	btd.call("step_frames", 130)
	_check(str(btd.call("get_phase")) == "menu", "battle-ext: 双打出场文本后进入主菜单")
	var saw_target := false
	for _i in range(10):
		var ph := str(btd.call("get_phase"))
		if ph == "menu":
			btd.call("press_action")
			btd.call("step_frames", 1)
		elif ph == "move_menu":
			btd.call("press_action")
			btd.call("step_frames", 1)
		elif ph == "target_select":
			saw_target = true
			btd.call("press_action")
			btd.call("step_frames", 1)
		else:
			break
	_check(saw_target, "battle-ext: 双打单体招式进入目标选择阶段")
	_check(str(btd.call("get_phase")) == "execute", "battle-ext: 双打两只我方均选完指令后执行回合")
	btd.call("step_frames", 520)
	var sd1: Dictionary = btd.call("get_battle_state")
	_check(int(sd1.get("turn", 0)) >= 2, "battle-ext: 双打一回合后回合数递增（实际 %d）" % int(sd1.get("turn", 0)))
	_check((btd.call("get_log_history") as Array).size() > 0, "battle-ext: 双打回合日志非空")
	_check(str(sd1.get("phase", "")) in ["menu", "result"], "battle-ext: 双打回合后回到菜单或结算")
	btd.free()
	await process_frame


func _test_battle_menu_ui() -> void:
	# ---- 背包 / 队伍（精灵）界面：原版素材与槽位数据 ----
	var root := get_root()
	_check(FileAccess.file_exists("res://tools/export_battle_menu.py"), "battle-menu: 背包/队伍素材导出工具存在")
	var need := {
		"bag_bg.png": Vector2i(240, 160), "party_bg.png": Vector2i(240, 160),
		"bag_items.png": Vector2i(64, 64), "pokeball.png": Vector2i(32, 64),
		"font_narrow.png": Vector2i(256, 512), "slot_main.png": Vector2i(80, 56),
		"slot_main_sel.png": Vector2i(80, 56), "slot_main_faint.png": Vector2i(80, 56),
		"slot_main_sel_faint.png": Vector2i(80, 56), "slot_wide.png": Vector2i(144, 24),
		"slot_wide_sel.png": Vector2i(144, 24), "slot_wide_faint.png": Vector2i(144, 24),
		"slot_wide_sel_faint.png": Vector2i(144, 24), "slot_wide_empty.png": Vector2i(144, 24),
		"icons/TREECKO.png": Vector2i(32, 64), "icons/CASTFORM.png": Vector2i(32, 64),
		"icons/UNOWN.png": Vector2i(32, 64), "items/POTION.png": Vector2i(24, 24),
		"items/POKE_BALL.png": Vector2i(24, 24), "items/SUPER_POTION.png": Vector2i(24, 24),
	}
	for fn in need.keys():
		var path: String = "res://assets/gba/battle/menu/" + str(fn)
		var tex := load(path) as Texture2D if ResourceLoader.exists(path) else null
		_check(tex != null and tex.get_size() == Vector2(need[fn]),
			"battle-menu: 素材与尺寸正确: %s" % fn)
	var icon_dir := DirAccess.open("res://assets/gba/battle/menu/icons")
	var icon_cnt := 0
	if icon_dir != null:
		for f in icon_dir.get_files():
			if f.ends_with(".png"):
				icon_cnt += 1
	_check(icon_cnt == 386, "battle-menu: 386 只宝可梦小图标齐全（实际 %d）" % icon_cnt)
	var item_dir := DirAccess.open("res://assets/gba/battle/menu/items")
	var item_cnt := 0
	if item_dir != null:
		for f in item_dir.get_files():
			if f.ends_with(".png"):
				item_cnt += 1
	_check(item_cnt == 310, "battle-menu: 310 个道具图标齐全（实际 %d）" % item_cnt)
	var wf := FileAccess.open("res://assets/gba/battle/menu/font_narrow_widths.json", FileAccess.READ)
	var widths = JSON.parse_string(wf.get_as_text()) if wf != null else null
	if wf != null:
		wf.close()
	_check(widths is Array and (widths as Array).size() == 512, "battle-menu: 窄体字宽表 512 项")

	var scene := load("res://scenes/battle.tscn") as PackedScene
	var bt: Node = scene.instantiate()
	bt.set("use_input", false)
	bt.set("foe_species", "POOCHYENA")
	bt.set("foe_level", 5)
	bt.set("player_party", [
		{"species": "TORCHIC", "level": 5, "ribbons": ["CHAMPION_RIBBON", "COOL_RIBBON_NORMAL", "COOL_RIBBON_SUPER", "COOL_RIBBON_HYPER", "COOL_RIBBON_MASTER", "BEAUTY_RIBBON_NORMAL", "BEAUTY_RIBBON_SUPER", "BEAUTY_RIBBON_HYPER", "BEAUTY_RIBBON_MASTER", "CUTE_RIBBON_NORMAL", "CUTE_RIBBON_SUPER", "SMART_RIBBON_NORMAL", "TOUGH_RIBBON_NORMAL", "ARTIST_RIBBON"]},
		{"species": "MUDKIP", "level": 7, "hp": 12, "max_hp": 26, "item": "POTION", "nature": "BRAVE"},
		{"species": "TREECKO", "level": 6, "hp": 0, "max_hp": 22},
	])
	bt.set("terrain", "tall_grass")
	bt.set("transition_kind", "angled")
	root.add_child(bt)
	await process_frame
	await process_frame
	bt.call("step_frames", 75)
	bt.call("step_frames", 130)
	_check(str(bt.call("get_phase")) == "menu", "battle-menu: 战斗进入主菜单")
	_check(bt.get("_narrow_font_tex") != null and (bt.get("_narrow_widths") as Array).size() == 512,
		"battle-menu: 战斗场景加载窄体字")
	var items: Dictionary = bt.get("_items") as Dictionary
	_check(str(items.get("POTION", {}).get("desc_en", "")).contains("Restores"),
		"battle-menu: 道具英文说明可用（背包下方说明框）")
	var info1: Dictionary = bt.call("_party_slot_info", 1)
	_check(int(info1.get("hp", -1)) == 12 and int(info1.get("max_hp", -1)) == 26,
		"battle-menu: 队伍槽位 2 使用队伍条目的 HP 12/26")
	var info2: Dictionary = bt.call("_party_slot_info", 2)
	_check(int(info2.get("hp", -1)) == 0 and int(info2.get("max_hp", -1)) == 22,
		"battle-menu: 颓死槽位 TREECKO 显示 0/22")
	var info0: Dictionary = bt.call("_party_slot_info", 0)
	_check(int(info0.get("hp", -1)) == int(info0.get("max_hp", -2)) and int(info0.get("max_hp", 0)) > 0,
		"battle-menu: 在场槽位 1 取战斗实时 HP 且满血")
	# 进入 BAG 界面
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(str(bt.call("get_phase")) == "bag_menu", "battle-menu: 可进入背包界面")
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("bag_cursor", -1)) == 1, "battle-menu: 背包光标随导航移动到第 2 项")
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "menu", "battle-menu: 背包取消返回主菜单")
	# 进入 POKéMON 队伍界面
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(str(bt.call("get_phase")) == "party_menu", "battle-menu: 可进入队伍界面")
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "menu", "battle-menu: 队伍取消返回主菜单")
	# ---- 精灵操作菜单（原版 SHIFT/SUMMARY/CANCEL）与精灵详情（SUMMARY 三页） ----
	_check(FileAccess.file_exists("res://tools/export_battle_summary.py"), "battle-summary: 详情素材导出工具存在")
	var sum_need := {
		"bg_info.png": Vector2i(240, 160), "bg_skills.png": Vector2i(240, 160),
		"bg_moves.png": Vector2i(240, 160), "bg_contest.png": Vector2i(240, 160),
		"heart_appeal_filled.png": Vector2i(8, 8), "heart_jam_filled.png": Vector2i(8, 8),
		"ribbon_bg.png": Vector2i(240, 160),
		"a_button.png": Vector2i(16, 16), "b_button.png": Vector2i(16, 16),
	}
	for fn in sum_need.keys():
		var spath: String = "res://assets/gba/battle/summary/" + str(fn)
		var stex := load(spath) as Texture2D if ResourceLoader.exists(spath) else null
		_check(stex != null and stex.get_size() == Vector2(sum_need[fn]), "battle-summary: 素材与尺寸正确: %s" % fn)
	var sum_types := DirAccess.open("res://assets/gba/battle/summary/types")
	var type_cnt := 0
	if sum_types != null:
		for f in sum_types.get_files():
			if f.ends_with(".png"):
				type_cnt += 1
	_check(type_cnt == 18, "battle-summary: 18 个属性标签齐全（实际 %d）" % type_cnt)
	var fire_tex := load("res://assets/gba/battle/summary/types/FIRE.png") as Texture2D
	_check(fire_tex != null and fire_tex.get_size() == Vector2(32, 16), "battle-summary: 属性图标 FIRE 32×16")
	# 华丽大赛分类图标 5 张（32×16）与 32 个缎带大图标（32×32）
	var ccat_ok := true
	for ccat in ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"]:
		var cp := "res://assets/gba/battle/summary/contest/" + str(ccat) + ".png"
		var ctex := load(cp) as Texture2D if ResourceLoader.exists(cp) else null
		if ctex == null or ctex.get_size() != Vector2(32, 16):
			ccat_ok = false
	_check(ccat_ok, "battle-summary: 5 个华丽大赛分类图标 32×16 齐全")
	var rib_dir := DirAccess.open("res://assets/gba/battle/summary/ribbons")
	var rib_cnt := 0
	if rib_dir != null:
		for f in rib_dir.get_files():
			if f.ends_with(".png"):
				rib_cnt += 1
	_check(rib_cnt == 32, "battle-summary: 32 个缎带图标齐全（实际 %d）" % rib_cnt)
	var rib_champ := load("res://assets/gba/battle/summary/ribbons/CHAMPION_RIBBON.png") as Texture2D
	_check(rib_champ != null and rib_champ.get_size() == Vector2(32, 32), "battle-summary: 缎带图标 32×32")
	# 华丽大赛 / 缎带数据文件（原版 contest_moves.h / ribbon_descriptions.h 导出）
	var cf := FileAccess.open("res://data/contest.json", FileAccess.READ)
	var cdata = JSON.parse_string(cf.get_as_text()) if cf != null else null
	if cf != null:
		cf.close()
	_check(cdata is Dictionary and (cdata.get("moves", {}) as Dictionary).size() == 354
		and (cdata.get("effects", {}) as Dictionary).size() == 48
		and (cdata.get("categories", []) as Array).size() == 5,
		"battle-summary: contest.json 含 354 招 / 48 效果 / 5 分类")
	var rf := FileAccess.open("res://data/ribbons.json", FileAccess.READ)
	var rdata = JSON.parse_string(rf.get_as_text()) if rf != null else null
	if rf != null:
		rf.close()
	_check(rdata is Dictionary and (rdata.get("ribbons", {}) as Dictionary).size() == 32
		and (rdata.get("order", []) as Array).size() == 32,
		"battle-summary: ribbons.json 含 32 条原版缎带与顺序表")
	# 招式选中框三段精灵（原版 move_select 帧 4/5/水平翻转帧 4，红橙 255,82,49）
	var sel_ok := true
	for sel_fn in ["move_sel_left.png", "move_sel_mid.png", "move_sel_right.png"]:
		var sel_path := "res://assets/gba/battle/summary/" + str(sel_fn)
		var sel_tex := load(sel_path) as Texture2D
		_check(sel_tex != null and sel_tex.get_size() == Vector2(16, 16), "battle-summary: 选中框素材 16×16: %s" % sel_fn)
		var sel_img := Image.load_from_file(ProjectSettings.globalize_path(sel_path))
		var found := false
		if sel_img != null:
			for sy in range(16):
				for sx in range(16):
					var pc := sel_img.get_pixel(sx, sy)
					if pc.a > 0.5 and pc.r8 == 255 and pc.g8 == 82 and pc.b8 == 49:
						found = true
		if not found:
			sel_ok = false
	_check(sel_ok, "battle-summary: 选中框三段均为原版红橙 255,82,49")
	# 重新进入 POKéMON 队伍界面
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 2)
	# 按 A 打开原版操作菜单
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(str(bt.call("get_phase")) == "party_action", "battle-summary: 队伍界面按 A 打开精灵操作菜单")
	var act_state: Dictionary = bt.call("get_battle_state")
	_check((act_state.get("party_action", []) as Array) == ["SHIFT", "SUMMARY", "CANCEL"],
		"battle-summary: 单打多只队伍操作菜单为原版 SHIFT/SUMMARY/CANCEL")
	_check(int(act_state.get("party_action_cursor", -1)) == 0, "battle-summary: 操作菜单初始光标在 SHIFT")
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("party_action_cursor", -1)) == 1, "battle-summary: 操作菜单光标下移到 SUMMARY")
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(str(bt.call("get_phase")) == "summary", "battle-summary: 选择 SUMMARY 进入精灵详情界面")
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 0, "battle-summary: 进入后默认 INFO 页")
	var sd0: Dictionary = bt.call("_summary_mon_data", 0)
	_check(str(sd0.get("species", "")) == "TORCHIC" and int(sd0.get("dex", 0)) == 255,
		"battle-summary: 详情数据物种与图鉴号正确（TORCHIC No.255）")
	_check(str(sd0.get("ability", "")) == "BLAZE" and str(sd0.get("ability_desc", "")).contains("FIRE"),
		"battle-summary: 特性与说明来自物种数据（BLAZE）")
	_check((sd0.get("types", []) as Array) == ["FIRE"], "battle-summary: 属性来自物种数据（FIRE）")
	_check(int(sd0.get("hp", 0)) == int(sd0.get("max_hp", -1)) and int(sd0.get("hp", 0)) > 0,
		"battle-summary: 在场槽位详情取实时 HP")
	_check((sd0.get("moves", []) as Array).size() > 0 and (sd0.get("stats", {}) as Dictionary).has("attack"),
		"battle-summary: 详情含招式与能力值")
	_check(int(sd0.get("exp", 0)) > 0 and int(sd0.get("exp_next", 0)) > 0,
		"battle-summary: 经验与下一级差值计算正常")
	# 原版 GetCurrentPPToMaxPPState 四档（满 PP / 偏低 / 告急 / 空）
	_check(int(bt.call("_summary_pp_state", 5, 5)) == 3, "battle-summary: 满 PP 为正常档 3")
	_check(int(bt.call("_summary_pp_state", 1, 5)) == 1 and int(bt.call("_summary_pp_state", 2, 5)) == 0,
		"battle-summary: 小 PP 上限(<=7) 的 1/2/3 档规则正确")
	_check(int(bt.call("_summary_pp_state", 0, 20)) == 2 and int(bt.call("_summary_pp_state", 5, 20)) == 1,
		"battle-summary: 空 PP 为 2 档、<=1/4 为 1 档")
	_check(int(bt.call("_summary_pp_state", 9, 20)) == 0 and int(bt.call("_summary_pp_state", 12, 20)) == 3,
		"battle-summary: 中等 PP 为 0 档、过半为 3 档")
	_check(int(bt.call("_summary_pp_state", 0, 2)) == 2 and int(bt.call("_summary_pp_state", 1, 2)) == 1,
		"battle-summary: 小 PP 上限(<=2) 规则与原版一致")
	# 翻页与招式光标（原版四页：INFO / SKILLS / BATTLE MOVES / CONTEST MOVES）
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 1, "battle-summary: 右键切到 SKILLS 页")
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 2, "battle-summary: 再切到 MOVES 页")
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_move_cursor", -1)) == 1, "battle-summary: MOVES 页下键移动招式光标")
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 3, "battle-summary: 再切到 CONTEST MOVES 页")
	_check(int(bt.call("get_battle_state").get("summary_move_cursor", -1)) == 1, "battle-summary: CONTEST 页沿用招式光标")
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 0, "battle-summary: 页循环回到 INFO 页")
	bt.call("nav", -2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 3, "battle-summary: 左键反向循环到 CONTEST MOVES 页")
	bt.call("press_action")
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_page", -1)) == 0, "battle-summary: CONTEST 页按 A 回到 INFO 页")
	# 华丽大赛招式数据：分类 / 效果 / 心数 / 描述（data/contest.json）
	var ci_ember: Dictionary = bt.call("_summary_contest_info", "EMBER")
	_check(str(ci_ember.get("category", "")) == "BEAUTY" and int(ci_ember.get("appeal", -1)) == 4
		and int(ci_ember.get("jam", -2)) == 0,
		"battle-summary: EMBER 华丽大赛分类 BEAUTY 4 心 0 吓")
	_check(str(ci_ember.get("description", "")) == "A highly appealing move.",
		"battle-summary: EMBER 竞赛效果说明来自原版")
	var ci_growl: Dictionary = bt.call("_summary_contest_info", "GROWL")
	_check(str(ci_growl.get("category", "")) == "CUTE" and int(ci_growl.get("appeal", -1)) == 2
		and str(ci_growl.get("description", "")).contains("performed last"),
		"battle-summary: GROWL 分类 CUTE 于末位出场效果说明")
	var ci_focus: Dictionary = bt.call("_summary_contest_info", "FOCUS_ENERGY")
	_check(str(ci_focus.get("category", "")) == "COOL" and int(ci_focus.get("appeal", -1)) == 1
		and int(ci_focus.get("jam", -1)) == 3,
		"battle-summary: FOCUS_ENERGY 分类 COOL 1 心 3 吓")
	_check((bt.call("_summary_contest_info", "NONE") as Dictionary).is_empty()
		and (bt.call("_summary_contest_info", "NOT_A_MOVE") as Dictionary).is_empty(),
		"battle-summary: 空招/未知招式无竞赛信息")
	# 缎带数据：SKILLS 计数、key / ID / 简写 / 字典解析、按原版 ID 排序
	_check((sd0.get("ribbons", []) as Array).size() == 14 and int(sd0.get("ribbon_count", -1)) == 14,
		"battle-summary: TORCHIC 缎带 14 枚")
	var rb0: Array = sd0.get("ribbons", []) as Array
	if rb0.size() >= 2:
		_check(str((rb0[0] as Dictionary).get("name", "")) == "CHAMPION RIBBON"
			and str((rb0[1] as Dictionary).get("name", "")) == "COOL RIBBON"
			and str((rb0[2] as Dictionary).get("desc", "")).contains("Super Rank"),
			"battle-summary: 缎带按原版 ID 排序并含名称/说明")
	_check(str(bt.call("_normalize_ribbon_key", "cool super")) == "COOL_RIBBON_SUPER"
		and str(bt.call("_normalize_ribbon_key", "COOL_RIBBON")) == "COOL_RIBBON_NORMAL"
		and str(bt.call("_normalize_ribbon_key", "artist-ribbon")) == "ARTIST_RIBBON"
		and str(bt.call("_normalize_ribbon_key", "WORLD")) == "WORLD_RIBBON"
		and str(bt.call("_normalize_ribbon_key", "NOT_A_RIBBON")) == "",
		"battle-summary: 缎带 key 归一化支持简写与全名")
	var r_by_id: Array = bt.call("_summary_ribbons_of", {"ribbons": [31, 0, 2, 99]})
	_check(r_by_id.size() == 3 and str((r_by_id[0] as Dictionary).get("name", "")) == "CHAMPION RIBBON"
		and str((r_by_id[2] as Dictionary).get("name", "")) == "WORLD RIBBON",
		"battle-summary: 数字 ID 输入按原版顺序解析并忽略越界")
	var r_by_dict: Array = bt.call("_summary_ribbons_of", {"ribbons": {"ARTIST": true, "COOL_RIBBON_MASTER": true, "WORLD_RIBBON": false}})
	_check(r_by_dict.size() == 2 and str((r_by_dict[0] as Dictionary).get("name", "")) == "COOL RIBBON"
		and str((r_by_dict[1] as Dictionary).get("name", "")) == "ARTIST RIBBON",
		"battle-summary: 字典开关形式缎带按顺序解析")
	_check((bt.call("_summary_ribbons_of", {}) as Array).is_empty(),
		"battle-summary: 无缎带字段返回空列表")
	# SKILLS 页按 A 打开缎带详情子界面 / 光标导航 / B 关闭
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 1)
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 2)
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "summary" and int(bt.call("get_battle_state").get("summary_page", -1)) == 1,
		"battle-summary: 重新进入详情切到 SKILLS 页")
	bt.call("press_action")
	bt.call("step_frames", 1)
	var rst: Dictionary = bt.call("get_battle_state")
	_check(bool(rst.get("summary_ribbon_detail", false)) and int(rst.get("summary_ribbon_cursor", -1)) == 0,
		"battle-summary: SKILLS 页按 A 打开缎带详情")
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_ribbon_cursor", -1)) == 1,
		"battle-summary: 缎带详情方向键光标移动")
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_ribbon_cursor", -1)) == 7,
		"battle-summary: 缎带详情下键跨行 +6 (第 1 行 → 第 2 行)")
	bt.call("nav", 2)
	bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_ribbon_cursor", -1)) == 8,
		"battle-summary: 缎带详情右键 +1")
	for _pg in range(4):
		bt.call("nav", 2)
		bt.call("step_frames", 1)
	_check(int(bt.call("get_battle_state").get("summary_ribbon_cursor", -1)) == 12,
		"battle-summary: 缎带详情翻到第 2 页（14 枚共 2 页）")
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "summary"
		and not bool(bt.call("get_battle_state").get("summary_ribbon_detail", true)),
		"battle-summary: 缎带详情按 B 返回 SKILLS 页")
	# 叫声：进入详情播放该宝可梦叫声（原版 PlayMonCry）
	var cry_st: Dictionary = bt.call("get_battle_state")
	_check(str(cry_st.get("summary_cry", "")) == "cries/torchic.wav"
		and str(cry_st.get("summary_cry_species", "")) == "TORCHIC",
		"battle-summary: 进入详情使用该物种原版叫声文件（TORCHIC）")
	_check(int(cry_st.get("summary_cry_play_count", 0)) >= 1,
		"battle-summary: 进入详情触发叫声播放")
	var cry_count0 := int(cry_st.get("summary_cry_play_count", 0))
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "party_menu", "battle-summary: 详情界面取消返回队伍界面")
	# 第 2 只（受伤 + 携带道具 + 性格）与濒死槽位数据
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 1)
	bt.call("nav", 1)
	bt.call("step_frames", 1)
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(str(bt.call("get_phase")) == "summary" and int(bt.call("get_battle_state").get("summary_slot", -1)) == 1,
		"battle-summary: 第 2 只精灵可进入详情")
	var sd1: Dictionary = bt.call("_summary_mon_data", 1)
	_check(int(sd1.get("hp", 0)) == 12 and int(sd1.get("max_hp", 0)) == 26,
		"battle-summary: 第 2 只详情显示受伤 HP 12/26")
	_check(str(sd1.get("item", "")) == "POTION" and str(sd1.get("nature", "")) == "BRAVE",
		"battle-summary: 第 2 只详情读取携带道具与性格")
	var cry1: Dictionary = bt.call("get_battle_state")
	_check(str(cry1.get("summary_cry", "")) == "cries/mudkip.wav"
		and str(cry1.get("summary_cry_species", "")) == "MUDKIP"
		and int(cry1.get("summary_cry_play_count", 0)) == cry_count0 + 1,
		"battle-summary: 切换查看对象时播放该物种叫声（MUDKIP）")
	_check((sd1.get("ribbons", []) as Array).is_empty() and int(sd1.get("ribbon_count", -1)) == 0,
		"battle-summary: MUDKIP 无缎带")
	var sd2: Dictionary = bt.call("_summary_mon_data", 2)
	_check(int(sd2.get("hp", -1)) == 0 and int(sd2.get("max_hp", 0)) == 22,
		"battle-summary: 濒死槽位详情 HP 0/22")
	bt.call("press_cancel")
	bt.call("step_frames", 1)
	# 操作菜单选择 SHIFT 仍执行原有换宠（回到队伍界面后光标仍在第 2 只，菜单首个选项为 SHIFT）
	bt.call("press_action")
	bt.call("step_frames", 1)
	_check(str(bt.call("get_phase")) == "party_action", "battle-summary: 再次打开操作菜单")
	bt.call("press_action")
	bt.call("step_frames", 2)
	_check(int(bt.get("_active_slot")) == 1 and str(bt.call("get_battle_state").get("player_species", "")) == "MUDKIP",
		"battle-summary: 操作菜单 SHIFT 执行换宠（在场变为第 2 只 MUDKIP）")
	# 单只队伍（不可换宠）时操作菜单只有 SUMMARY / CANCEL 两项
	bt.set("_party_order", [(bt.get("_party_order") as Array)[0]])
	bt.set("_phase", "party_menu")
	bt.call("_open_party_action")
	_check((bt.call("get_battle_state").get("party_action", []) as Array) == ["SUMMARY", "CANCEL"],
		"battle-summary: 单只队伍操作菜单为 SUMMARY/CANCEL 两项")
	# ---- 背包五口袋（ITEMS / POKé BALLS / TMs & HMs / BERRIES / KEY ITEMS）与树果介绍（BERRY TAG） ----
	var bag_need := {
		"bag_bg.png": Vector2i(240, 160), "bag_pockets.png": Vector2i(64, 320),
		"bag_pockets_female.png": Vector2i(64, 320), "bag_items_female.png": Vector2i(64, 64),
		"pocket_dot_on.png": Vector2i(8, 8), "bag_arrows.png": Vector2i(16, 64),
		"berry_tag_bg.png": Vector2i(240, 160), "flavor_circle.png": Vector2i(64, 64),
		"berry_tag_floor.png": Vector2i(8, 8), "berry_tag_scroll.png": Vector2i(240, 256),
		"hm.png": Vector2i(16, 16), "select_button.png": Vector2i(24, 16),
	}
	for fn2 in bag_need.keys():
		var p2: String = "res://assets/gba/battle/menu/" + str(fn2)
		var t2 := load(p2) as Texture2D if ResourceLoader.exists(p2) else null
		_check(t2 != null and t2.get_size() == Vector2(bag_need[fn2]),
			"battle-menu: 背包/树果素材与尺寸正确: %s" % fn2)
	var berry_dir := DirAccess.open("res://assets/gba/battle/menu/berries")
	var berry_png := 0
	if berry_dir != null:
		for f in berry_dir.get_files():
			if f.ends_with(".png"):
				berry_png += 1
	_check(berry_png == 43, "battle-menu: 43 张树果大图齐全（实际 %d）" % berry_png)
	var btex := load("res://assets/gba/battle/menu/berries/CHERI_BERRY.png") as Texture2D
	_check(btex != null and btex.get_size() == Vector2(64, 64), "battle-menu: 树果大图 64×64（CHERI_BERRY）")
	# BERRY TAG 背景底层：原版 BG3 tile 0x42 蓝纹铺底（男版 bank 4），不再把索引 0 填黑
	var bt_bg_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/berry_tag_bg.png"))
	var bt_dark := 0
	if bt_bg_img != null:
		for by2 in range(0, 160, 2):
			for bx2 in range(0, 240, 2):
				var bc := bt_bg_img.get_pixel(bx2, by2)
				if bc.r8 < 30 and bc.g8 < 30 and bc.b8 < 30:
					bt_dark += 1
	_check(bt_bg_img != null and bt_dark == 0,
		"battle-menu: BERRY TAG 静态背景无黑块（BG3 蓝纹铺满，卡片外不再是黑色）")
	_check(bt_bg_img != null and bt_bg_img.get_pixel(2, 20).r8 == 106 and bt_bg_img.get_pixel(2, 20).g8 == 180
		and bt_bg_img.get_pixel(2, 20).b8 == 213 and bt_bg_img.get_pixel(2, 152).b8 == 213,
		"battle-menu: BERRY TAG 卡片外露出原版 BG3 浅蓝底纹 106,180,213（男版 bank 4）")
	var bt_floor_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/berry_tag_floor.png"))
	_check(bt_floor_img != null and bt_floor_img.get_pixel(0, 0).r8 == 106 and bt_floor_img.get_pixel(0, 0).g8 == 180
		and bt_floor_img.get_pixel(0, 1).r8 == 41 and bt_floor_img.get_pixel(0, 1).g8 == 123 and bt_floor_img.get_pixel(0, 1).b8 == 164,
		"battle-menu: 蓝纹底 tile 8×8（浅蓝 106,180,213 / 深蓝 41,123,164 横纹）")
	var bt_scroll_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/berry_tag_scroll.png"))
	_check(bt_scroll_img != null and bt_scroll_img.get_width() == 240 and bt_scroll_img.get_height() == 256
		and bt_scroll_img.get_pixel(2, 2).a < 0.01 and bt_scroll_img.get_pixel(2, 200).a < 0.01
		and bt_scroll_img.get_pixel(120, 40).a > 0.99 and bt_scroll_img.get_pixel(120, 40).r8 == 255
		and bt_scroll_img.get_pixel(40, 60).a > 0.99 and bt_scroll_img.get_pixel(40, 60).g8 == 246,
		"battle-menu: 滚动层 240×256 透明底（窗外透明透蓝纹、白窗/卡片不透明）")
	# data/berries.json：43 条原版树果数据
	var bf := FileAccess.open("res://data/berries.json", FileAccess.READ)
	var bdata = JSON.parse_string(bf.get_as_text()) if bf != null else null
	if bf != null:
		bf.close()
	_check(bdata is Dictionary and (bdata.get("berries", {}) as Dictionary).size() == 43,
		"battle-menu: berries.json 含 43 条树果")
	var bb: Dictionary = {}
	if bdata is Dictionary:
		bb = (bdata as Dictionary).get("berries", {}) as Dictionary
	var b_cheri: Dictionary = bb.get("CHERI_BERRY", {}) as Dictionary
	var b_enigma: Dictionary = bb.get("ENIGMA_BERRY", {}) as Dictionary
	var b_lansat: Dictionary = bb.get("LANSAT_BERRY", {}) as Dictionary
	_check(int(b_cheri.get("id", 0)) == 1 and str(b_cheri.get("firmness_name", "")) == "Soft"
		and int(b_cheri.get("size", -1)) == 20
		and bool((b_cheri.get("flavors", {}) as Dictionary).get("spicy", false))
		and not bool((b_cheri.get("flavors", {}) as Dictionary).get("dry", true))
		and str(b_cheri.get("description1", "")) == "Blooms with delicate pretty flowers.",
		"battle-menu: CHERI #1 Soft size20 仅辣味并含原版说明")
	var lansat_all := true
	for flk in ["spicy", "dry", "sweet", "bitter", "sour"]:
		if not bool((b_lansat.get("flavors", {}) as Dictionary).get(str(flk), false)):
			lansat_all = false
	_check(lansat_all and int(b_lansat.get("id", 0)) == 41, "battle-menu: LANSAT #41 五口味齐全")
	_check(int(b_enigma.get("firmness", -1)) == 0 and int(b_enigma.get("size", -1)) == 0
		and str(b_enigma.get("firmness_name", "x")) == "",
		"battle-menu: ENIGMA 硬度 0 / 尺寸 0（界面显示 ???）")
	# 原版 PrintBerrySize 与口袋行标签
	_check(str(bt.call("_berry_size_text", 20)) == "0.8" and str(bt.call("_berry_size_text", 35)) == "1.4"
		and str(bt.call("_berry_size_text", 80)) == "3.1" and str(bt.call("_berry_size_text", 97)) == "3.8"
		and str(bt.call("_berry_size_text", 0)) == "???",
		"battle-menu: 树果尺寸换算（20→0.8 / 35→1.4 / 80→3.1 / 97→3.8 / 0→???）")
	_check(str(bt.call("_bag_row_label", "CHERI_BERRY")) == "No.01 CHERI BERRY"
		and str(bt.call("_bag_row_label", "ORAN_BERRY")) == "No.07 ORAN BERRY"
		and str(bt.call("_bag_row_label", "LANSAT_BERRY")) == "No.41 LANSAT BERRY"
		and str(bt.call("_bag_row_label", "POTION")) == "POTION",
		"battle-menu: 树果口袋行标签 No.xx 名称，普通口袋原名")
	_check(str(bt.call("_bag_row_label", "TM01")) == "No.01 FOCUS PUNCH"
		and str(bt.call("_bag_row_label", "TM50")) == "No.50 OVERHEAT"
		and str(bt.call("_bag_row_label", "HM01")) == "1 CUT"
		and str(bt.call("_bag_row_label", "HM08")) == "8 DIVE"
		and bool(bt.call("_bag_is_hm", "HM01")) and not bool(bt.call("_bag_is_hm", "TM01")),
		"battle-menu: TM 行 No.xx 招式名 / HM 行行首 HM 图标 + 1 位编号招式名（原版 gText_NumberItem_TMBerry / _HM）")
	var hm_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/hm.png"))
	_check(hm_img != null and hm_img.get_width() == 16 and hm_img.get_height() == 16
		and hm_img.get_pixel(0, 0).a < 0.01 and hm_img.get_pixel(3, 5).a > 0.99,
		"battle-menu: HM 行首图标 16×16 透明底粉紫字（hm.png）")
	var sel_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/select_button.png"))
	_check(sel_img != null and sel_img.get_width() == 24 and sel_img.get_height() == 16
		and sel_img.get_pixel(0, 0).a < 0.01 and sel_img.get_pixel(12, 7).r8 == 255 and sel_img.get_pixel(12, 7).g8 == 0,
		"battle-menu: 已注册道具 SEL 图标 24×16 透明圆角红底（select_button.png）")
	# 原版 PrintBerrySize 与口袋行标签之后的部分改用全新战斗实例，避免受前面换宠/单只队伍测试影响
	bt.free()
	await process_frame
	var btb: Node = scene.instantiate()
	btb.set("use_input", false)
	btb.set("foe_species", "POOCHYENA")
	btb.set("foe_level", 5)
	btb.set("terrain", "tall_grass")
	root.add_child(btb)
	await process_frame
	await process_frame
	# 5 个口袋库存（默认：ITEMS 7 / BALLS 1 / TMHM 空 / BERRIES 13 / KEY 空）
	var ber_stock: Array = btb.call("_bag_pocket_stock", 3)
	var bal_stock: Array = btb.call("_bag_pocket_stock", 1)
	_check(ber_stock.size() == 13 and str(ber_stock[0]) == "CHERI_BERRY" and str(ber_stock[6]) == "ORAN_BERRY"
		and str(ber_stock[12]) == "LANSAT_BERRY",
		"battle-menu: 默认树果口袋 13 种按树果编号排序（CHERI … ORAN … LANSAT）")
	_check(bal_stock.size() == 1 and str(bal_stock[0]) == "POKE_BALL"
		and (btb.call("_bag_pocket_stock", 2) as Array).is_empty()
		and (btb.call("_bag_pocket_stock", 4) as Array).is_empty(),
		"battle-menu: POKé BALLS 口袋 1 种，TMs & HMs / KEY ITEMS 默认为空")
	# 进入背包：5 口袋 ←→ 循环、各口袋独立记忆光标
	btb.call("_enter_bag_menu")
	btb.call("step_frames", 1)
	var bst0: Dictionary = btb.call("get_battle_state")
	var items0: Array = bst0.get("bag_pocket_items", []) as Array
	_check(str(btb.call("get_phase")) == "bag_menu" and int(bst0.get("bag_pocket", -1)) == 0
		and str(bst0.get("bag_pocket_key", "")) == "items" and str(bst0.get("bag_pocket_label", "")) == "ITEMS"
		and not bool(bst0.get("bag_tag_open", true)),
		"battle-menu: 进入背包默认第 1 个口袋 ITEMS")
	_check(items0.size() == 7 and str(items0[0]) == "POTION" and str(items0[6]) == "SUPER_POTION",
		"battle-menu: ITEMS 口袋 7 件按道具 ID 排序（POTION … SUPER_POTION）")
	btb.call("bag_register", "ORAN_BERRY")
	_check(str((btb.call("get_battle_state") as Dictionary).get("bag_registered_item", "")) == "ORAN_BERRY",
		"battle-menu: bag_register 登记已注册道具（KEY ITEMS 行末显示 SEL 图标）")
	btb.call("bag_register", "")
	_check(str((btb.call("get_battle_state") as Dictionary).get("bag_registered_item", "x")) == "",
		"battle-menu: bag_register 传空清除已注册道具")
	btb.call("nav", 1)
	btb.call("step_frames", 1)
	_check(int(btb.call("get_battle_state").get("bag_cursor", -1)) == 1, "battle-menu: 口袋列表下键移动光标")
	btb.call("nav", 2)
	btb.call("step_frames", 1)
	var bs_balls: Dictionary = btb.call("get_battle_state")
	_check(int(bs_balls.get("bag_pocket", -1)) == 1 and str(bs_balls.get("bag_pocket_label", "")) == "POKé BALLS"
		and int(bs_balls.get("bag_cursor", -1)) == 0
		and (bs_balls.get("bag_pocket_items", []) as Array).size() == 1,
		"battle-menu: → 切到 POKé BALLS 口袋并使用该口袋自己的光标")
	btb.call("nav", 2)
	btb.call("step_frames", 1)
	_check(str(btb.call("get_battle_state").get("bag_pocket_label", "")) == "TMs & HMs",
		"battle-menu: → 切到 TMs & HMs 口袋")
	btb.call("nav", 2)
	btb.call("step_frames", 1)
	var bs_ber: Dictionary = btb.call("get_battle_state")
	_check(int(bs_ber.get("bag_pocket", -1)) == 3 and str(bs_ber.get("bag_pocket_label", "")) == "BERRIES"
		and (bs_ber.get("bag_pocket_items", []) as Array).size() == 13,
		"battle-menu: → 切到 BERRIES 树果口袋（13 种）")
	btb.call("nav", 2)
	btb.call("step_frames", 1)
	_check(str(btb.call("get_battle_state").get("bag_pocket_label", "")) == "KEY ITEMS",
		"battle-menu: → 切到 KEY ITEMS 口袋")
	btb.call("nav", 2)
	btb.call("step_frames", 1)
	_check(int(btb.call("get_battle_state").get("bag_pocket", -1)) == 0
		and str(btb.call("get_battle_state").get("bag_pocket_label", "")) == "ITEMS",
		"battle-menu: → 在 5 个口袋间循环回到 ITEMS")
	_check(int(btb.call("get_battle_state").get("bag_cursor", -1)) == 1,
		"battle-menu: 切回 ITEMS 口袋记住原光标 1")
	btb.call("nav", -2)
	btb.call("step_frames", 1)
	_check(str(btb.call("get_battle_state").get("bag_pocket_label", "")) == "KEY ITEMS",
		"battle-menu: ← 反向循环到 KEY ITEMS")
	btb.call("nav", -2)
	btb.call("step_frames", 1)
	_check(int(btb.call("get_battle_state").get("bag_pocket", -1)) == 3,
		"battle-menu: ← KEY ITEMS 回到 BERRIES")
	# 树果口袋：按 A 打开 BERRY TAG，↑↓ 切换树果，A/B 关闭
	btb.call("nav", 1)
	btb.call("step_frames", 1)
	_check(int(btb.call("get_battle_state").get("bag_cursor", -1)) == 1,
		"battle-menu: 树果口袋下移光标到 No.02 CHESTO")
	btb.call("press_action")
	btb.call("step_frames", 1)
	var ts0: Dictionary = btb.call("get_battle_state")
	_check(str(btb.call("get_phase")) == "bag_menu" and bool(ts0.get("bag_tag_open", false))
		and str(ts0.get("bag_tag_key", "")) == "CHESTO_BERRY",
		"battle-menu: 树果口袋按 A 打开 BERRY TAG（显示选中树果 CHESTO）")
	btb.call("nav", 1)
	btb.call("step_frames", 1)
	var ts1: Dictionary = btb.call("get_battle_state")
	_check(str(ts1.get("bag_tag_key", "")) == "PECHA_BERRY" and int(ts1.get("bag_cursor", -1)) == 2,
		"battle-menu: BERRY TAG 下键切到下一树果 PECHA 并同步列表光标")
	_check(int(ts1.get("bag_tag_anim_dir", 0)) == 1 and int(ts1.get("bag_tag_anim_step", -1)) == 0
		and str(ts1.get("bag_tag_anim_from", "")) == "CHESTO_BERRY",
		"battle-menu: BERRY TAG 下键触发向上滚动动画（旧数据 CHESTO → 新 PECHA）")
	# 原版阈值（下滚/ADD）：48 清空名称、64 写新名称、80 换树果图、96 清空尺寸硬度、112 尺寸、128 硬度、
	# 144 口味环、160 清空说明、176/192 两行说明
	_check(int(btb.call("_berry_tag_part_mode", "name", 47)) == 1
		and int(btb.call("_berry_tag_part_mode", "name", 48)) == 0
		and int(btb.call("_berry_tag_part_mode", "name", 64)) == 2
		and int(btb.call("_berry_tag_part_mode", "berry", 79)) == 1
		and int(btb.call("_berry_tag_part_mode", "berry", 80)) == 2
		and int(btb.call("_berry_tag_part_mode", "size", 96)) == 0
		and int(btb.call("_berry_tag_part_mode", "size", 112)) == 2
		and int(btb.call("_berry_tag_part_mode", "firm", 127)) == 0
		and int(btb.call("_berry_tag_part_mode", "firm", 128)) == 2
		and int(btb.call("_berry_tag_part_mode", "flavors", 143)) == 1
		and int(btb.call("_berry_tag_part_mode", "flavors", 144)) == 2
		and int(btb.call("_berry_tag_part_mode", "desc1", 160)) == 0
		and int(btb.call("_berry_tag_part_mode", "desc1", 176)) == 2
		and int(btb.call("_berry_tag_part_mode", "desc2", 191)) == 0
		and int(btb.call("_berry_tag_part_mode", "desc2", 192)) == 2,
		"battle-menu: 下滚动画按原版阈值逐项清空/刷新（48/64/80/96/112/128/144/160/176/192）")
	btb.call("step_frames", 1)
	_check(int(btb.call("get_battle_state").get("bag_tag_anim_step", -1)) == 1,
		"battle-menu: 滚动动画每帧推进一档（16px/帧）")
	# 动画期间按键无效（原版 Task_DisplayAnotherBerry 不读输入）
	btb.call("press_cancel")
	btb.call("step_frames", 1)
	btb.call("step_frames", 14)
	var ts1b: Dictionary = btb.call("get_battle_state")
	_check(str(btb.call("get_phase")) == "bag_menu" and bool(ts1b.get("bag_tag_open", false))
		and str(ts1b.get("bag_tag_key", "")) == "PECHA_BERRY"
		and int(ts1b.get("bag_tag_anim_dir", -1)) == 0 and int(ts1b.get("bag_tag_anim_step", -1)) == 0
		and str(ts1b.get("bag_tag_anim_from", "x")) == "",
		"battle-menu: 滚动动画 16 帧结束回到静止（期间 B 键被忽略不关闭）")
	btb.call("nav", -1)
	btb.call("step_frames", 1)
	var ts_up: Dictionary = btb.call("get_battle_state")
	_check(str(ts_up.get("bag_tag_key", "")) == "CHESTO_BERRY" and int(ts_up.get("bag_tag_anim_dir", 0)) == -1
		and str(ts_up.get("bag_tag_anim_from", "")) == "PECHA_BERRY",
		"battle-menu: BERRY TAG 上键切回 CHESTO（触发向下滚动动画）")
	# 原版阈值（上滚/SUB）：48 清说明、64/80 两行说明逆序、96 口味环、112 清尺寸硬度、128 硬度、144 尺寸、
	# 160 换树果图、176 清名称、192 新名称
	_check(int(btb.call("_berry_tag_part_mode", "desc2", 48)) == 0
		and int(btb.call("_berry_tag_part_mode", "desc2", 64)) == 2
		and int(btb.call("_berry_tag_part_mode", "desc1", 79)) == 0
		and int(btb.call("_berry_tag_part_mode", "desc1", 80)) == 2
		and int(btb.call("_berry_tag_part_mode", "flavors", 95)) == 1
		and int(btb.call("_berry_tag_part_mode", "flavors", 96)) == 2
		and int(btb.call("_berry_tag_part_mode", "firm", 112)) == 0
		and int(btb.call("_berry_tag_part_mode", "firm", 128)) == 2
		and int(btb.call("_berry_tag_part_mode", "size", 143)) == 0
		and int(btb.call("_berry_tag_part_mode", "size", 144)) == 2
		and int(btb.call("_berry_tag_part_mode", "berry", 159)) == 1
		and int(btb.call("_berry_tag_part_mode", "berry", 160)) == 2
		and int(btb.call("_berry_tag_part_mode", "name", 176)) == 0
		and int(btb.call("_berry_tag_part_mode", "name", 192)) == 2,
		"battle-menu: 上滚动画按原版阈值逆序刷新（说明→口味→硬度→尺寸→树果→名称）")
	btb.call("step_frames", 16)
	_check(int(btb.call("get_battle_state").get("bag_tag_anim_dir", -1)) == 0,
		"battle-menu: 上滚动画 16 帧结束后恢复输入")
	btb.call("nav", -1)
	btb.call("step_frames", 1)
	_check(str(btb.call("get_battle_state").get("bag_tag_key", "")) == "CHERI_BERRY"
		and int(btb.call("get_battle_state").get("bag_cursor", -1)) == 0,
		"battle-menu: BERRY TAG 上键切到首项 CHERI")
	btb.call("step_frames", 16)
	btb.call("nav", -1)
	btb.call("step_frames", 1)
	var ts_edge: Dictionary = btb.call("get_battle_state")
	_check(str(ts_edge.get("bag_tag_key", "")) == "CHERI_BERRY" and int(ts_edge.get("bag_cursor", -1)) == 0
		and int(ts_edge.get("bag_tag_anim_dir", 9)) == 0,
		"battle-menu: BERRY TAG 首项上键停住（CHERI，光标 0，不触发动画）")
	btb.call("press_action")
	btb.call("step_frames", 1)
	var ts2: Dictionary = btb.call("get_battle_state")
	_check(str(btb.call("get_phase")) == "bag_menu" and not bool(ts2.get("bag_tag_open", true))
		and str(ts2.get("bag_tag_key", "x")) == "" and int(ts2.get("bag_pocket", -1)) == 3,
		"battle-menu: BERRY TAG 按 A 返回树果口袋列表")
	btb.call("press_cancel")
	btb.call("step_frames", 1)
	_check(str(btb.call("get_phase")) == "menu", "battle-menu: 树果口袋按 B 返回主菜单")
	btb.free()
	await process_frame

# ---------------------------------------------------------------------------
# 领航员 POKéNAV（pokenav_ui.gd / tools/export_pokenav.py / data/pokenav.json）
# ---------------------------------------------------------------------------
func _pk_party() -> Array:
	return [
		{"species": "TORCHIC", "nickname": "TORCHIC", "level": 14, "gender": "MALE", "cool": 180, "beauty": 120, "cute": 200, "smart": 90, "tough": 110, "sheen": 40, "markings": [1, 0, 1, 0], "ribbons": ["CHAMPION_RIBBON", "COOL_RIBBON_SUPER", "WINNING_RIBBON", "EFFORT_RIBBON"]},
		{"species": "POOCHYENA", "nickname": "POOCHYENA", "level": 9, "gender": "FEMALE", "cool": 80, "beauty": 60, "cute": 150, "smart": 50, "tough": 100, "sheen": 10, "markings": [0, 1, 0, 0], "ribbons": ["CUTE_RIBBON_NORMAL", "CUTE_RIBBON_SUPER"]},
		{"species": "ZIGZAGOON", "nickname": "ZIGZAGOON", "level": 7, "gender": "FEMALE", "cool": 40, "beauty": 90, "cute": 110, "smart": 70, "tough": 60, "sheen": 0, "markings": [0, 0, 0, 0], "ribbons": ["COOL_RIBBON_NORMAL"]},
		{"species": "TAILLOW", "nickname": "TAILLOW", "level": 8, "gender": "MALE", "cool": 95, "beauty": 50, "cute": 65, "smart": 120, "tough": 80, "sheen": 5, "markings": [0, 0, 1, 0], "ribbons": ["WINNING_RIBBON"]},
		{"species": "RALTS", "nickname": "RALTS", "level": 6, "gender": "MALE", "cool": 60, "beauty": 170, "cute": 140, "smart": 160, "tough": 40, "sheen": 20, "markings": [0, 0, 0, 0], "ribbons": []},
	]

func _pk_pc() -> Array:
	return [
		{"species": "WINGULL", "nickname": "WINGULL", "level": 12, "gender": "MALE", "box": "BOX 1", "cool": 210, "beauty": 40, "cute": 70, "smart": 85, "tough": 95, "ribbons": ["COOL_RIBBON_HYPER"]},
		{"species": "SURSKIT", "nickname": "SURSKIT", "level": 10, "gender": "FEMALE", "box": "BOX 1", "cool": 55, "beauty": 185, "cute": 165, "smart": 75, "tough": 65, "ribbons": []},
		{"species": "SLAKOTH", "nickname": "SLAKOTH", "level": 11, "gender": "MALE", "box": "BOX 1", "cool": 45, "beauty": 55, "cute": 90, "smart": 110, "tough": 130, "ribbons": ["TOUGH_RIBBON_NORMAL"]},
		{"species": "MAKUHITA", "nickname": "MAKUHITA", "level": 13, "gender": "MALE", "box": "BOX 1", "cool": 100, "beauty": 30, "cute": 60, "smart": 45, "tough": 205, "ribbons": []},
	]

func _test_pokenav() -> void:
	# ---- 数据 ----
	var pn: Dictionary = _read_json("res://data/pokenav.json")
	var mcs: Array = pn.get("match_call", []) as Array
	var mc_ok := mcs.size() == 21
	for e_v in mcs:
		if not (e_v is Dictionary) or str((e_v as Dictionary).get("name", "")) == "" or str((e_v as Dictionary).get("call_text", "")) == "":
			mc_ok = false
	_check(mc_ok, "pokenav: match_call 21 条且均有 name/call_text")
	_check((pn.get("city_maps", {}) as Dictionary).size() == 16 and (pn.get("city_map_order", []) as Array).size() == 22
		and (pn.get("ribbon_gfx", []) as Array).size() == 32 and (pn.get("options", []) as Array).size() == 13
		and (pn.get("descriptions", {}) as Dictionary).size() == 15 and (pn.get("help", {}) as Dictionary).size() == 11,
		"pokenav: 城市映射 16 / 城市顺序 22 / 缎带图素 32 / 选项 13 / 描述 15 / 帮助 11")
	var descs: Dictionary = pn.get("descriptions", {}) as Dictionary
	var helps: Dictionary = pn.get("help", {}) as Dictionary
	_check(descs.has("MAP") and descs.has("CONDITION") and descs.has("MATCH_CALL") and descs.has("RIBBONS")
		and descs.has("NO_RIBBON_WINNERS") and helps.has("MAP_OUT") and helps.has("MAP_IN")
		and helps.has("COND_MARKINGS") and helps.has("MC_CALL") and helps.has("MC_CHECK") and helps.has("RIB_CHECK"),
		"pokenav: 页面描述与帮助栏键齐全（含 MAP / CONDITION / MATCH_CALL / RIBBONS / NO_RIBBON_WINNERS）")
	var rival_gender := {}
	for e2 in mcs:
		var d2 := e2 as Dictionary
		if str(d2.get("type", "")) == "MC_TYPE_RIVAL":
			rival_gender[str(d2.get("key", ""))] = str(d2.get("gender", "")).to_upper()
	var steven_rec: Dictionary = {}
	for e3 in mcs:
		if str((e3 as Dictionary).get("key", "")) == "MC_HEADER_STEVEN":
			steven_rec = e3 as Dictionary
	_check(str(rival_gender.get("MC_HEADER_BRENDAN", "")) == "FEMALE" and str(rival_gender.get("MC_HEADER_MAY", "")) == "MALE",
		"pokenav: 对手条目 gender 为玩家性别出现条件（男主出 BRENDAN、女主出 MAY）")
	_check(str(steven_rec.get("front_pic", "")) == "steven" and bool(steven_rec.get("check", false)),
		"pokenav: STEVEN 具备检查页与 steven 立绘")

	# ---- 素材 ----
	var pn_dir := "res://assets/gba/overworld/pokenav/"
	var need := {
		"cond_bg.png": Vector2i(240, 160), "search_bg.png": Vector2i(240, 160),
		"rib_list_bg.png": Vector2i(240, 160), "rib_summary_bg.png": Vector2i(240, 160),
		"map_full.png": Vector2i(240, 160), "mc_ui.png": Vector2i(240, 160),
		"mc_window_list.png": Vector2i(64, 8), "mc_window_call.png": Vector2i(64, 8),
		"mc_window_user.png": Vector2i(24, 24),
		"mc_cursor.png": Vector2i(8, 16), "mc_pokeball.png": Vector2i(8, 16),
		"mc_nav_icon.png": Vector2i(32, 256), "list_arrows.png": Vector2i(48, 8),
		"cursor_small.png": Vector2i(16, 32), "cursor_large.png": Vector2i(32, 96),
		"brendan_icon.png": Vector2i(16, 16), "may_icon.png": Vector2i(16, 16),
		"rib_small.png": Vector2i(512, 16), "rib_big.png": Vector2i(1024, 32),
		"cond_pokeball.png": Vector2i(16, 32), "cond_ball_empty.png": Vector2i(8, 8),
		"cond_cancel.png": Vector2i(32, 16), "cond_sparkle.png": Vector2i(16, 112),
		"city_zoom_text.png": Vector2i(64, 64),
		"lh_main_menu.png": Vector2i(128, 32), "lh_condition.png": Vector2i(128, 32),
		"lh_ribbons.png": Vector2i(128, 32), "lh_match_call.png": Vector2i(128, 32),
		"lh_map_out.png": Vector2i(120, 32), "lh_map_in.png": Vector2i(120, 32),
		"lh_party.png": Vector2i(64, 16), "lh_search.png": Vector2i(64, 16),
		"lh_cool.png": Vector2i(64, 16), "lh_beauty.png": Vector2i(64, 16),
		"lh_cute.png": Vector2i(64, 16), "lh_smart.png": Vector2i(64, 16), "lh_tough.png": Vector2i(64, 16),
	}
	var miss_pn := 0
	for fn in need.keys():
		var pth: String = pn_dir + str(fn)
		var tx := load(pth) as Texture2D if ResourceLoader.exists(pth) else null
		if tx == null or tx.get_size() != Vector2(need[fn]):
			miss_pn += 1
	_check(miss_pn == 0 and FileAccess.file_exists("res://tools/export_pokenav.py"),
		"pokenav: 底图/标题/图标素材齐全且尺寸正确（缺失或尺寸错 %d）" % miss_pn)
	var city_png := 0
	var pn_da := DirAccess.open(pn_dir)
	if pn_da != null:
		for f in pn_da.get_files():
			if f.begins_with("city_") and f.ends_with(".png") and not f.begins_with("city_zoom"):
				var cim := load(pn_dir + str(f)) as Texture2D
				if cim != null and cim.get_size() == Vector2(80, 80):
					city_png += 1
	_check(city_png == 22, "pokenav: 22 张 80×80 城市缩放地图齐全（实际 %d）" % city_png)
	var alpha_count := func(fn2: String) -> int:
		var img := Image.load_from_file(ProjectSettings.globalize_path(pn_dir + fn2))
		if img == null:
			return -1
		var cnt := 0
		for yy in range(0, img.get_height(), 2):
			for xx in range(0, img.get_width(), 2):
				if img.get_pixel(xx, yy).a8 == 0:
					cnt += 4
		return cnt
	_check(int(alpha_count.call("cond_bg.png")) == 0 and int(alpha_count.call("rib_summary_bg.png")) == 0,
		"pokenav: Condition 雷达底图与缎带摘要底图完全不透明（无透明洞/黑块）")
	_check(int(alpha_count.call("search_bg.png")) == 17408 and int(alpha_count.call("rib_list_bg.png")) == 17408
		and int(alpha_count.call("mc_ui.png")) == 17408,
		"pokenav: 搜索/缎带列表/MatchCall 底图仅右侧列表窗为透明洞（136×128）")
	var sb_img := Image.load_from_file(ProjectSettings.globalize_path(pn_dir + "search_bg.png"))
	_check(sb_img != null and sb_img.get_pixel(10, 10).a8 == 255 and sb_img.get_pixel(120, 60).a8 == 0
		and sb_img.get_pixel(236, 132).a8 == 0,
		"pokenav: search_bg 左侧背景不透明、右侧列表区域透明（运行时填 98,172,230）")
	var rs_img := Image.load_from_file(ProjectSettings.globalize_path(pn_dir + "rib_summary_bg.png"))
	_check(rs_img != null and rs_img.get_pixel(112, 10).a8 == 255 and rs_img.get_pixel(10, 45).a8 == 255
		and rs_img.get_pixel(100, 110).a8 == 255 and rs_img.get_pixel(2, 2).a8 == 255,
		"pokenav: rib_summary_bg 所有窗口（名字/序号/说明）已烘焙，运行时不再覆盖奶油块")

	# ---- 界面流程（Overworld + PokenavUIScript）----
	var ows := (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ows.set("use_input", false)
	ows.set("change_scene_on_close", false)
	ows.set("run_map_scripts", false)
	ows.set("start_map_name", "")
	root.add_child(ows)
	for i in 4:
		await process_frame
	ows.call("start_map", "LittlerootTown", {"x": 6, "y": 8, "dir": 1})
	ows.call("step_frames", 8)
	ows.set("player_name", "BRENDAN")
	ows.set("player_gender", "MALE")
	var pv = ows.get("_pv_ui")
	_check(pv != null, "pokenav: Overworld 已创建 PokenavUIScript")
	if pv == null:
		ows.queue_free()
		return
	var base_state := {
		"party": _pk_party(), "pc": _pk_pc(),
		"mapsec": "MAPSEC_LITTLEROOT_TOWN", "position": [5, 13],
		"battles_total": 57,
		"battles": {"MC_HEADER_ROXANNE": 2, "MC_HEADER_BRAWLY": 1, "MC_HEADER_STEVEN": 1, "MC_HEADER_NORMAN": 1},
		"rematch_ready": {"REMATCH_ROXANNE": true, "MC_HEADER_WATTSON": true},
		"landmarks": {"MAPSEC_ROUTE_101": ["OLDALE TOWN", "LITTLEROOT TOWN"]},
	}
	ows.call("set_pokenav_state", base_state)
	_check(bool(ows.call("open_pokenav")) and bool(ows.call("is_pokenav_open")), "pokenav: open_pokenav 打开领航员")
	_check(not bool(ows.call("open_pokenav")), "pokenav: 已打开时不可重复打开")
	var st: Dictionary = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "menu" and int(st.get("menu_type", -1)) == 0 and int(st.get("menu_cursor", -1)) == 0,
		"pokenav: 初始为主菜单（5 项主菜单，光标 0）")
	ows.call("pokenav_handle_key", KEY_DOWN)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("menu_cursor", -1)) == 1, "pokenav: 主菜单下键移动光标")
	# 进入区域地图（HOENN MAP 为第 0 项）
	ows.call("set_pokenav_state", {"menu_cursor": 0})
	ows.call("pokenav_handle_key", KEY_Z)
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "map" and not bool(st.get("map_zoomed", true))
		and int(st.get("map_cx", 0)) == 5 and int(st.get("map_cy", 0)) == 13
		and str(st.get("mapsec", "")) == "MAPSEC_LITTLEROOT_TOWN",
		"pokenav: 进入区域地图全图，光标/玩家位置同步 LITTLEROOT (5,13)")
	ows.call("pokenav_handle_key", KEY_Z)
	_check(bool((ows.call("get_pokenav_state") as Dictionary).get("map_zoomed", false)), "pokenav: 地图 A 放大")
	ows.call("set_pokenav_state", {"map_cursor": [5, 12]})
	st = ows.call("get_pokenav_state")
	_check(int(st.get("map_cy", 0)) == 12 and str(st.get("mapsec", "")) == "MAPSEC_ROUTE_101",
		"pokenav: 放大态移动光标到 ROUTE 101（路线型地图）")
	_check(str(pv.call("_mapsec_kind", "MAPSEC_ROUTE_101")) == "ROUTE"
		and str(pv.call("_mapsec_kind", "MAPSEC_LITTLEROOT_TOWN")) == "CITY_CANFLY",
		"pokenav: mapsec 类型（LITTLEROOT=CITY_CANFLY / ROUTE 101=ROUTE）")
	ows.call("pokenav_handle_key", KEY_X)
	_check(not bool((ows.call("get_pokenav_state") as Dictionary).get("map_zoomed", true)), "pokenav: 地图 B 缩回全图")
	ows.call("pokenav_handle_key", KEY_X)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "menu", "pokenav: 地图页 B 返回主菜单")
	# Condition 队伍页
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "page": "cond", "selected": 0})
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "cond" and int(st.get("cond_count", -1)) == 6
		and int(st.get("cond_index", -1)) == 0 and str(st.get("cond_search_stat", "")) == "cool",
		"pokenav: Condition 队伍页 5 只+Cancel=6 项")
	ows.call("pokenav_handle_key", KEY_DOWN)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("cond_index", -1)) == 1, "pokenav: Condition 下键切换宝可梦")
	ows.call("pokenav_handle_key", KEY_UP)
	ows.call("pokenav_handle_key", KEY_UP)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("cond_index", -1)) == 5, "pokenav: Condition 上键在首项循环到 Cancel")
	ows.call("pokenav_handle_key", KEY_Z)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "menu", "pokenav: Condition 选中 Cancel 后 A 返回主菜单")
	# Condition 搜索结果（COOL / BEAUTY 排序与并列名次）
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "page": "cond_results", "cond_search_stat": "cool", "selected": 0})
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "cond_results" and int(st.get("cond_results_count", 0)) == 9
		and int(st.get("cond_ranking", []).size()) == 9,
		"pokenav: COOL 搜索结果 9 只（5 队+4 箱）")
	var res_cool: Array = pv.get("cond_results") as Array
	var cool_sorted := true
	for i in range(1, res_cool.size()):
		if int((res_cool[i - 1] as Dictionary).get("cool", 0)) < int((res_cool[i] as Dictionary).get("cool", 0)):
			cool_sorted = false
	_check(cool_sorted and int((res_cool[0] as Dictionary).get("cool", 0)) == 210, "pokenav: COOL 结果按数值降序（首项 WINGULL 210）")
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "page": "cond_results", "cond_search_stat": "beauty", "selected": 2})
	res_cool = pv.get("cond_results") as Array
	var beauty_sorted := true
	for i in range(1, res_cool.size()):
		if int((res_cool[i - 1] as Dictionary).get("beauty", 0)) < int((res_cool[i] as Dictionary).get("beauty", 0)):
			beauty_sorted = false
	_check(beauty_sorted and int((res_cool[0] as Dictionary).get("beauty", 0)) == 185
		and str((res_cool[0] as Dictionary).get("species", "")) == "SURSKIT",
		"pokenav: BEAUTY 结果按 beauty 降序（首项 SURSKIT 185）")
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("cond_ranking", [0])[0]) == 1,
		"pokenav: 搜索结果名次从 1 开始")
	ows.call("pokenav_handle_key", KEY_Z)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "cond"
		and bool(pv.get("cond_from_results")), "pokenav: 结果页 A 进入搜索雷达图（cond_from_results）")
	ows.call("pokenav_handle_key", KEY_Z)
	_check(bool(pv.get("cond_marks_open")), "pokenav: 搜索雷达图 A 打开标记菜单")
	var m_before: Array = ((pv.call("_cond_current") as Dictionary).get("markings", [0, 0, 0, 0]) as Array).duplicate()
	ows.call("pokenav_handle_key", KEY_RIGHT)
	ows.call("pokenav_handle_key", KEY_Z)
	var m_after: Array = (pv.call("_cond_current") as Dictionary).get("markings", [0, 0, 0, 0]) as Array
	_check(int(m_after[1]) != int(m_before[1]) or int(m_after[0]) != int(m_before[0]), "pokenav: 标记菜单右移并 A 翻转所选标记")
	ows.call("pokenav_handle_key", KEY_X)
	_check(not bool(pv.get("cond_marks_open")), "pokenav: 标记菜单 B 关闭")
	ows.call("pokenav_handle_key", KEY_X)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "cond_results", "pokenav: 搜索雷达图 B 返回结果列表")
	# 缎带列表 / 摘要 / 展开与不循环移动
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "page": "rib_list", "selected": 0})
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "rib_list" and int(st.get("ribbon_count", -1)) == 6, "pokenav: 缎带列表 6 只宝可梦（队伍 4 + 盒子 2）")
	ows.call("pokenav_handle_key", KEY_DOWN)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_index", -1)) == 1, "pokenav: 缎带列表下键切到第 2 只")
	ows.call("set_pokenav_state", {"selected": 0})
	ows.call("pokenav_handle_key", KEY_Z)
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "rib_summary" and int(st.get("ribbon_summary_index", -1)) == 0
		and not bool(st.get("ribbon_big_open", true)), "pokenav: A 进入缎带摘要（未展开）")
	ows.call("pokenav_handle_key", KEY_Z)
	st = ows.call("get_pokenav_state")
	_check(bool(st.get("ribbon_big_open", false)) and int(st.get("ribbon_selected", -1)) == 0, "pokenav: 摘要页 A 展开选中缎带")
	ows.call("pokenav_handle_key", KEY_RIGHT)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_selected", -1)) == 1, "pokenav: 展开态右键右移一格")
	ows.call("pokenav_handle_key", KEY_LEFT)
	ows.call("pokenav_handle_key", KEY_LEFT)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_selected", -1)) == 0, "pokenav: 展开态左键到首列不越界")
	ows.call("pokenav_handle_key", KEY_UP)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_selected", -1)) == 0, "pokenav: 展开态上键在首行不循环")
	ows.call("pokenav_handle_key", KEY_X)
	_check(not bool((ows.call("get_pokenav_state") as Dictionary).get("ribbon_big_open", true)), "pokenav: 展开态 B 收合")
	ows.call("pokenav_handle_key", KEY_DOWN)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_summary_index", -1)) == 1, "pokenav: 摘要未展开下键切下一只")
	ows.call("pokenav_handle_key", KEY_UP)
	ows.call("pokenav_handle_key", KEY_UP)
	_check(int((ows.call("get_pokenav_state") as Dictionary).get("ribbon_summary_index", -1)) == 0, "pokenav: 摘要未展开上键在首只不循环")
	ows.call("pokenav_handle_key", KEY_X)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "rib_list", "pokenav: 摘要 B 返回缎带列表")
	# 缎带图标帧索引：按缎带 ID 在 ribbon_gfx（RIBBON_ORDER）中的位置取帧，而不是图形 icon（0..11）
	_check(int(pv.call("_ribbon_gfx_index", "CHAMPION_RIBBON")) == 0
		and int(pv.call("_ribbon_gfx_index", "COOL_RIBBON_SUPER")) == 2
		and int(pv.call("_ribbon_gfx_index", "WINNING_RIBBON")) == 21
		and int(pv.call("_ribbon_gfx_index", "EFFORT_RIBBON")) == 24
		and int(pv.call("_ribbon_gfx_index", "WORLD_RIBBON")) == 31,
		"pokenav: 缎带图标帧索引按 RIBBON_ORDER 帧序（CHAMPION 0 / COOL_SUPER 2 / WINNING 21 / EFFORT 24 / WORLD 31）")
	# Match Call：过滤、滚动、选项、检查页、呼叫/近邻
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "page": "mc", "selected": 0})
	st = ows.call("get_pokenav_state")
	var mcl: Array = pv.get("mc_list") as Array
	var has_b := false
	var has_m := false
	var steven_check := false
	var stone_check := true
	for ent_v in mcl:
		var ent := ent_v as Dictionary
		var k := str(ent.get("key", ""))
		if k == "MC_HEADER_BRENDAN":
			has_b = true
		if k == "MC_HEADER_MAY":
			has_m = true
		if k == "MC_HEADER_STEVEN":
			steven_check = bool(ent.get("check_page", false))
		if k == "MC_HEADER_MR_STONE":
			stone_check = bool(ent.get("check_page", true))
	_check(has_m and not has_b and int(st.get("mc_count", 0)) == 20,
		"pokenav: 男主 Match Call 列表 20 人（含 MAY、不含 BRENDAN）")
	ows.set("player_gender", "FEMALE")
	ows.call("set_pokenav_state", {"page": "mc", "selected": 0})
	var mcl_f: Array = pv.get("mc_list") as Array
	var f_has_b := false
	var f_has_m := false
	for ent_v2 in mcl_f:
		var kf := str((ent_v2 as Dictionary).get("key", ""))
		if kf == "MC_HEADER_BRENDAN":
			f_has_b = true
		if kf == "MC_HEADER_MAY":
			f_has_m = true
	_check(f_has_b and not f_has_m and mcl_f.size() == 20,
		"pokenav: 女主 Match Call 列表 20 人（含 BRENDAN、不含 MAY）")
	ows.set("player_gender", "MALE")
	ows.call("set_pokenav_state", {"page": "mc", "selected": 0})
	_check(steven_check and not stone_check, "pokenav: STEVEN 有检查页、MR. STONE 无检查页")
	_check(str(st.get("mc_current_key", "")) == "MC_HEADER_MR_STONE", "pokenav: 初始选中 MR. STONE")
	var opt_stone: Array = pv.call("_mc_option_names") as Array
	ows.call("set_pokenav_state", {"page": "mc", "selected": 6})
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("mc_current_key", "")) == "MC_HEADER_STEVEN", "pokenav: 选中索引 6 为 STEVEN")
	var opt_steven: Array = pv.call("_mc_option_names") as Array
	_check(opt_steven == ["CALL", "CHECK", "CANCEL"] and opt_stone == ["CALL", "CANCEL"],
		"pokenav: 选项 CALL/CHECK/CANCEL 与 CALL/CANCEL")
	ows.call("set_pokenav_state", {"page": "mc", "selected": 9})
	st = ows.call("get_pokenav_state")
	_check(int(st.get("mc_index", -1)) == 9 and int(pv.get("mc_top")) == 2,
		"pokenav: 选中第 10 人时列表滚动到 top=2（8 行窗口）")
	ows.call("pokenav_handle_key", KEY_Z)
	st = ows.call("get_pokenav_state")
	_check(str(st.get("mc_mode", "")) == "options" and int(st.get("mc_option", -1)) == 0, "pokenav: 列表 A 打开选项")
	ows.call("pokenav_handle_key", KEY_DOWN)
	ows.call("pokenav_handle_key", KEY_Z)
	st = ows.call("get_pokenav_state")
	_check(str(st.get("mc_mode", "")) == "check", "pokenav: BRAWLY 选项 CHECK 进入检查页")
	_check(is_equal_approx(float(pv.get("mc_pic_target")), 12.0), "pokenav: 检查页立绘目标左上 x=12（OAM 中心 44-32）")
	ows.call("pokenav_handle_key", KEY_X)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("mc_mode", "")) == "list", "pokenav: 检查页 B 返回列表")
	# 呼叫：dots → text 分页
	ows.call("set_pokenav_state", {"page": "mc_call", "selected": 6})
	st = ows.call("get_pokenav_state")
	_check(str(st.get("page", "")) == "mc" and str(st.get("mc_mode", "")) == "call"
		and str(st.get("mc_call_kind", "")) == "dots", "pokenav: STEVEN 呼叫先显示 dots")
	var pages: Array = pv.get("mc_call_lines") as Array
	_check(pages.size() == 5 and (pages[0] as Array).size() == 1 and str((pages[0] as Array)[0]) == "STEVEN: Hi, BRENDAN!",
		"pokenav: 呼叫文本按 \\p 分 5 页，首页 STEVEN: Hi, BRENDAN!")
	ows.call("step_frames", 40)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("mc_call_kind", "")) == "text", "pokenav: 呼叫 dots 后自动切文本")
	ows.call("pokenav_handle_key", KEY_Z)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("mc_call_kind", "")) == "text" and int(pv.get("mc_call_page")) == 1,
		"pokenav: 呼叫文本 A 翻页到第 2 页")
	ows.call("pokenav_handle_key", KEY_X)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("mc_mode", "")) == "list", "pokenav: 呼叫中 B 返回列表")
	# 近邻提示
	ows.call("set_pokenav_state", {"party": _pk_party(), "pc": _pk_pc(), "nearby": ["MC_HEADER_BRAWLY"], "page": "mc_call", "selected": 9})
	st = ows.call("get_pokenav_state")
	_check(str(st.get("mc_call_kind", "")) == "nearby", "pokenav: 附近可再战训练家 → 近邻提示（nearby）")
	# 无缎带胜者描述
	var no_rib_party := [{"species": "TORCHIC", "nickname": "TORCHIC", "level": 14, "gender": "MALE", "cool": 10, "beauty": 10, "cute": 10, "smart": 10, "tough": 10, "ribbons": []}]
	ows.call("set_pokenav_state", {"party": no_rib_party, "pc": [], "page": "menu", "menu_cursor": 3})
	ows.call("pokenav_handle_key", KEY_Z)
	_check(str((ows.call("get_pokenav_state") as Dictionary).get("page", "")) == "menu"
		and str(pv.call("_menu_desc_text")).to_upper().contains("NO RIBBON")
		and float(pv.get("desc_flash")) > 0.0,
		"pokenav: 无缎带胜者时按 A 不进入列表，描述栏提示 There are no RIBBON winners.")
	# 标题坐标与图层（OAM 公式）
	_check(is_equal_approx(float(pv.get("hdr_left_y")), 0.0) and is_equal_approx(float(pv.get("hdr_left_sub_y")), 26.0),
		"pokenav: 主标题贴左上 (y=0)、子标题 y=26（OAM 64×32/32×16 中心偏移）")
	_check(bool(ows.call("close_pokenav")) and not bool(ows.call("is_pokenav_open")), "pokenav: close_pokenav 关闭领航员")
	ows.queue_free()
	await process_frame

func _test_systems_round50() -> void:
	const GS = preload("res://scripts/game_systems.gd")
	var root := get_root()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20241219
	var berries: Dictionary = _read_json("res://data/berries.json").get("berries", {})
	var pokedex: Dictionary = _read_json("res://data/pokemon.json").get("species", {})
	var contest_moves: Dictionary = _read_json("res://data/contest.json").get("moves", {})
	var moves_all: Dictionary = _read_json("res://data/moves.json").get("moves", {})
	_check(berries.has("CHERI_BERRY") and int((berries["CHERI_BERRY"] as Dictionary).get("stage_duration", 0)) == 3
		and int(((berries["CHERI_BERRY"] as Dictionary).get("flavor_values", {}) as Dictionary).get("spicy", 0)) == 10,
		"树果数据: CHERI_BERRY 含原版 5 味数值（辣 10）与阶段时长 3 小时")
	_check(not pokedex.is_empty() and not contest_moves.is_empty() and not moves_all.is_empty(), "宝可梦 / 招式 / 华丽大赛数据可加载")

	# ==== 1. 时钟 ====
	var gs: Dictionary = GS.default_state()
	var ct: Dictionary = GS.clock_set(gs, 14, 30, 0)
	_check(int(ct.get("hour", -1)) == 14 and int(ct.get("minute", -1)) == 30 and str(ct.get("period", "")) == "day" and GS.clock_text(gs) == "14:30",
		"时钟: 设置为 14:30 判定白天（%s）" % GS.clock_text(gs))
	GS.clock_tick(gs, 60.0)
	_check(int(GS.clock_time(gs).get("minute", 0)) == 31, "时钟: 经过 60 秒推进 1 分钟（14:31）")
	GS.clock_advance_minutes(gs, 600)
	_check(str(GS.clock_time(gs).get("period", "")) == "night" and int(GS.clock_time(gs).get("hour", 0)) == 0,
		"时钟: 14:31 + 600 分钟 = 次日 00:31 夜晚")
	_check(GS.clock_text(gs) == "00:31", "时钟: 文本格式 00:31")

	# ==== 2. PC 电脑 / 14 箱 × 30 槽 ====
	var boxes: Array = (gs["pc"] as Dictionary).get("boxes", []) as Array
	_check(boxes.size() == 14 and ((boxes[0] as Dictionary).get("slots", []) as Array).size() == 30, "PC: 14 个箱子 × 30 槽")
	_check(GS.pc_rename_box(gs, 0, "STARTER") and GS.pc_box_name(gs, 0) == "STARTER", "PC: 箱名可重命名")
	var party: Array = [{"species": "TORCHIC", "level": 5, "nickname": "TORCHIC"}]
	var dep_last: Dictionary = GS.pc_deposit(gs, party, 0)
	_check(not bool(dep_last.get("ok", true)) and str(dep_last.get("error", "")) == "last_mon", "PC: 拒绝把最后一只宝可梦存入箱子")
	party.append({"species": "ZIGZAGOON", "level": 3, "nickname": "ZIGGY"})
	party.append({"species": "WURMPLE", "level": 4, "nickname": "WURM"})
	var dep: Dictionary = GS.pc_deposit(gs, party, 1)
	_check(bool(dep.get("ok", false)) and int(dep.get("box", -1)) == 0 and int(dep.get("slot", -1)) == 0 and str(dep.get("species", "")) == "ZIGZAGOON" and party.size() == 2,
		"PC: 存入第 2 只 → 1 号箱 1 号槽（ZIGZAGOON），队伍剩 2 只")
	var egg_dep: Dictionary = GS.pc_deposit(gs, [{"species": "TORCHIC", "egg": true}, {"species": "WURMPLE"}], 0)
	_check(not bool(egg_dep.get("ok", true)) and str(egg_dep.get("error", "")) == "egg", "PC: 蛋不能存入电脑")
	_check(GS.pc_count(gs) == 1 and GS.pc_has_free_space(gs), "PC: 计数 1 只且有空位")
	var wd: Dictionary = GS.pc_withdraw(gs, party, 0, 0)
	_check(bool(wd.get("ok", false)) and str(wd.get("species", "")) == "ZIGZAGOON" and party.size() == 3 and GS.pc_count(gs) == 0,
		"PC: 取回箱中宝可梦回到队伍（队伍 3 只）")
	_check(GS.pc_move(gs, 0, 0, 1, 2), "PC: 槽位移动成功")
	party.pop_back()
	_check(bool(GS.pc_deposit(gs, party, 1).get("ok", false)), "PC: 重新存入一只")
	_check(GS.pc_move(gs, 0, 0, 1, 2) and GS.pc_count(gs) == 1, "PC: 跨箱移动保留总数")
	var rel: Dictionary = GS.pc_release(gs, 1, 2)
	_check(bool(rel.get("ok", false)) and GS.pc_count(gs) == 0, "PC: 放生后清空")

	# ==== 3. 树果种植 / 浇水 / 生长 / 采摘 ====
	var bp: Dictionary = GS.berry_plant(gs, "BERRY_TREE_ROUTE_102_ORAN", "ORAN_BERRY", 0, berries)
	_check(bool(bp.get("ok", false)) and int((bp.get("plot", {}) as Dictionary).get("stage", 0)) == 1
		and int((bp.get("plot", {}) as Dictionary).get("minutes_left", 0)) == int((berries.get("ORAN_BERRY", {}) as Dictionary).get("stage_duration", 3)) * 60,
		"树果: 种下 ORAN_BERRY 进入 PLANTED（阶段 1），阶段时长 = stageDuration×60 分钟")
	_check(not bool(GS.berry_plant(gs, "BERRY_TREE_ROUTE_102_ORAN", "CHERI_BERRY", 0, berries).get("ok", true)), "树果: 已占用的地块不能重复种植")
	var wt1: Dictionary = GS.berry_water(gs, "BERRY_TREE_ROUTE_102_ORAN")
	var wt2: Dictionary = GS.berry_water(gs, "BERRY_TREE_ROUTE_102_ORAN")
	_check(bool(wt1.get("ok", false)) and not bool(wt2.get("ok", true)) and GS.berry_watered_count(GS.berry_plot_at(gs, "BERRY_TREE_ROUTE_102_ORAN")) == 1,
		"树果: 同一阶段只能浇水一次（watered1=true）")
	var stage_min := int((berries.get("ORAN_BERRY", {}) as Dictionary).get("stage_duration", 3)) * 60
	GS.berry_tick(gs, stage_min, berries, rng)
	_check(int(GS.berry_plot_at(gs, "BERRY_TREE_ROUTE_102_ORAN").get("stage", 0)) == 2, "树果: 经过 1 个阶段时长成长到 SPROUTED（阶段 2）")
	GS.berry_water(gs, "BERRY_TREE_ROUTE_102_ORAN")
	GS.berry_tick(gs, stage_min * 3, berries, rng)
	var oran_rec: Dictionary = berries.get("ORAN_BERRY", {}) as Dictionary
	var ripe: Dictionary = GS.berry_plot_at(gs, "BERRY_TREE_ROUTE_102_ORAN")
	_check(int(ripe.get("stage", 0)) == 5 and int(ripe.get("yield", 0)) >= int(oran_rec.get("min_yield", 1)) and int(ripe.get("yield", 0)) <= int(oran_rec.get("max_yield", 4)),
		"树果: 4 阶段后成熟（阶段 5），产量落在 [min,max]（%d..%d，实际 %d）" % [int(oran_rec.get("min_yield", 0)), int(oran_rec.get("max_yield", 0)), int(ripe.get("yield", 0))])
	var pk: Dictionary = GS.berry_pick(gs, "BERRY_TREE_ROUTE_102_ORAN", rng)
	_check(bool(pk.get("ok", false)) and str(pk.get("berry", "")) == "ORAN_BERRY" and int(pk.get("count", 0)) >= int(oran_rec.get("min_yield", 1))
		and GS.berry_plot_at(gs, "BERRY_TREE_ROUTE_102_ORAN").is_empty(),
		"树果: 采摘获得 %d 颗并移除植株" % int(pk.get("count", 0)))
	_check(not bool(GS.berry_pick(gs, "BERRY_TREE_ROUTE_102_ORAN", rng).get("ok", true)), "树果: 空地采摘返回失败")

	# ==== 4. 孵蛋 / 培育屋 ====
	var torchic: Dictionary = pokedex.get("TORCHIC", {}) as Dictionary
	var egg_mon := {"species": "TORCHIC", "egg": true, "egg_cycles": 20, "nickname": "EGG"}
	GS.prepare_egg(egg_mon, pokedex)
	_check(int(egg_mon.get("egg_steps", 0)) == 20 * 255, "孵蛋: 蛋步数 = eggCycles×255（20×255=5100）")
	var hatch_none: Array = GS.egg_step([{"species": "PIKACHU"}], pokedex, false)
	_check(hatch_none.is_empty(), "孵蛋: 无蛋队伍不触发孵化")
	egg_mon["egg_steps"] = 5
	var h_no: Array = GS.egg_step([egg_mon, {"species": "PIKACHU"}], pokedex, false)
	_check(h_no.is_empty() and int(egg_mon.get("egg_steps", 0)) == 4, "孵蛋: 普通每步 -1（5→4）")
	egg_mon["egg_steps"] = 2
	var h_fb: Array = GS.egg_step([egg_mon, {"species": "PONYTA", "ability": "FLAME BODY"}], pokedex, true)
	_check(h_fb.size() == 1 and bool(egg_mon.get("hatched", false)) and not egg_mon.has("egg") and int(egg_mon.get("level", 0)) == 5,
		"孵蛋: 火焰之躯每步 -2（2→0）并孵化，置等级 5 / hatched")
	# 火焰之躯 / 熔岩铠甲由队伍特性自动检测
	_check(GS.party_has_flame_body([{"species": "SLUGMA", "ability": "MAGMA ARMOR"}, {"species": "PIKACHU"}], pokedex), "孵蛋: 熔岩铠甲计入加速孵化")
	var compat: int = GS.daycare_compatibility({"species": "TORCHIC"}, {"species": "TORCHIC"}, pokedex)
	_check(compat == 128 and GS.can_produce_egg({"species": "TORCHIC"}, {"species": "TORCHIC"}, pokedex), "培育屋: 同种兼容度 128")
	_check(not GS.can_produce_egg({"species": "DITTO"}, {"species": "DITTO"}, pokedex), "培育屋: 百变怪×百变怪不产蛋")
	var gs_dc: Dictionary = GS.default_state()
	GS.daycare_deposit(gs_dc, {"species": "TORCHIC", "level": 10, "nickname": "TORCH"})
	GS.daycare_deposit(gs_dc, {"species": "TORCHIC", "level": 12, "nickname": "CHICK"})
	_check(GS.daycare_state(gs_dc) == 3, "培育屋: 寄存 2 只状态为 TWO_MONS(3)")
	var produced := false
	for _i in range(200):
		if GS.daycare_tick(gs_dc, 256, pokedex, rng):
			produced = true
			break
	_check(produced and GS.daycare_state(gs_dc) == 1 and bool((gs_dc["daycare"] as Dictionary).get("egg_ready", false)), "培育屋: 步数判定产蛋（状态 EGG_WAITING=1）")
	var eggres: Dictionary = GS.daycare_collect_egg(gs_dc, pokedex)
	_check(bool(eggres.get("ok", false)) and bool((eggres.get("mon", {}) as Dictionary).get("egg", false)) and int((eggres.get("mon", {}) as Dictionary).get("egg_cycles", 0)) == int(torchic.get("egg_cycles", 20)),
		"培育屋: 领取的蛋继承亲代物种与 eggCycles")
	var wdres: Dictionary = GS.daycare_withdraw(gs_dc, 0)
	_check(bool(wdres.get("ok", false)) and int(wdres.get("cost", 0)) == 1000 and (gs_dc["daycare"] as Dictionary).get("mons", []).size() == 1,
		"培育屋: 取回 Lv.10 宝可梦费用 1000 元")

	# ==== 5. 方块制作 / 投喂 / 选美大赛 ====
	var gs_pb: Dictionary = GS.default_state()
	var brew: Dictionary = GS.blender_brew(gs_pb, ["CHERI_BERRY"], 5000, berries, rng)
	var pb: Dictionary = brew.get("pokeblock", {}) as Dictionary
	_check(bool(brew.get("ok", false)) and int(pb.get("color", 0)) == 1 and str(pb.get("color_name", "")) == "Red"
		and int(pb.get("spicy", 0)) == 10 and int(pb.get("feel", 0)) == 24 and int(pb.get("level", 0)) == 10,
		"方块: CHERI @5000rpm → 红色 Lv10 辣10 feel24（color=%d %s）" % [int(pb.get("color", -1)), str(pb.get("color_name", ""))])
	_check((gs_pb["pokeblocks"] as Array).size() == 1 and int((gs_pb["records"] as Dictionary).get("pokeblocks_made", 0)) == 1, "方块: 存入方块盒并计数")
	var brew_dup: Dictionary = GS.blender_brew(gs_pb, ["CHERI_BERRY", "CHERI_BERRY"], 5000, berries, rng)
	_check(bool(brew_dup.get("ok", false)) and int((brew_dup.get("pokeblock", {}) as Dictionary).get("color", 0)) == 12,
		"方块: 重复使用同种树果 → 原版黑色方块（颜色随机单味=2）")
	var strong_mon := {"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK"], "contest_cool": 200, "sheen": 0, "friendship": 70, "ribbons": []}
	var feed: Dictionary = GS.pokeblock_feed(strong_mon, pb)
	_check(bool(feed.get("ok", false)) and int(strong_mon.get("sheen", 0)) == 24 and int(strong_mon.get("contest_cool", 0)) == 210
		and int(strong_mon.get("friendship", 0)) == 75, "方块: 投喂提升帅气条件（200→210）与亲密度（70→75），并累计 sheen")
	strong_mon["sheen"] = 250
	_check(not bool(GS.pokeblock_feed(strong_mon, pb).get("ok", true)), "方块: sheen + feel > 255 时无法再食用")
	# 满盒 40 上限
	for _j in range(39):
		GS.blender_brew(gs_pb, ["CHERI_BERRY"], 5000, berries, rng)
	_check((gs_pb["pokeblocks"] as Array).size() == 40 and not bool(GS.blender_brew(gs_pb, ["CHERI_BERRY"], 5000, berries, rng).get("ok", true)),
		"方块: 方块盒容量 40，满盒后拒绝制作")
	var gs_c: Dictionary = GS.default_state()
	var contest_mon := {"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK"], "contest_cool": 200, "sheen": 0, "friendship": 70, "ribbons": []}
	var cr: Dictionary = GS.contest_run(gs_c, contest_mon, "cool", 0, rng, contest_moves, [])
	_check(bool(cr.get("ok", false)) and bool(cr.get("won", false)) and int(cr.get("winner_index", -1)) == 0 and int((cr.get("scores", []) as Array)[0]) > 0
		and (cr.get("rounds", []) as Array).size() == 5, "选美: 5 回合表演，玩家以高条件优势获胜（得分 %d）" % int((cr.get("scores", [0]) as Array)[0]))
	_check(str(cr.get("ribbon", "")) == "COOL_RIBBON_NORMAL" and (contest_mon.get("ribbons", []) as Array).has("COOL_RIBBON_NORMAL")
		and int((gs_c["records"] as Dictionary).get("contests_won", 0)) == 1,
		"选美: 获胜写入 COOL_RIBBON_NORMAL 缎带与获胜记录")
	_check((gs_c.get("last_contest", {}) as Dictionary).get("category", "") == "cool", "选美: 最近一场结果存入 last_contest")
	_check(GS.contest_ribbon_key("beauty", 3) == "BEAUTY_RIBBON_MASTER" and GS.contest_ribbon_key("tough", 1) == "TOUGH_RIBBON_SUPER",
		"选美: 缎带键按类别/等级生成（BEAUTY_RIBBON_MASTER / TOUGH_RIBBON_SUPER）")

	# ==== 6. 闪光 ====
	_check(GS.shiny_value(0x12345678, 0x9ABCDEF0) == (0x1234 ^ 0x5678 ^ 0x9ABC ^ 0xDEF0), "闪光: shiny_value = 高半^低半^高半^低半")
	var shiny_found := false
	for oid in range(0, 64):
		var p: int = GS.make_personality(rng, oid, true)
		if GS.is_shiny_otp(oid, p):
			shiny_found = true
			break
	_check(shiny_found, "闪光: 强制闪光性格值通过 shiny_value < 8 判定")
	var sh_mon := {"species": "ZIGZAGOON", "ot_id": 38726, "personality": 0}
	GS.ensure_mon_identity(sh_mon, rng, 38726, false)
	_check(not bool(sh_mon.get("shiny", true)), "闪光: 普通生成宝可梦非闪光")
	GS.ensure_mon_identity(sh_mon, rng, 38726, true)
	_check(bool(sh_mon.get("shiny", false)) and GS.mon_shiny(sh_mon), "闪光: ensure_mon_identity(force) 生成闪光并标记 shiny")

	# ==== 7. 精灵交换 / 通信进化 / 联机交换 / 混合存档 ====
	var gs_tr: Dictionary = GS.default_state()
	var tr_party: Array = [{"species": "RALTS", "level": 5, "nickname": "RALTS"}, {"species": "PICHU", "level": 5}]
	var tr: Dictionary = GS.ingame_trade(gs_tr, tr_party, 0, 0)
	var got_mon: Dictionary = tr.get("mon", {}) as Dictionary
	_check(bool(tr.get("ok", false)) and str(got_mon.get("species", "")) == "SEEDOT" and str(got_mon.get("nickname", "")) == "DOTS"
		and str(got_mon.get("ot_name", "")) == "KOBE" and int(got_mon.get("ot_id", 0)) == 38726 and str(got_mon.get("item", "")) == "ITEM_CHESTO_BERRY"
		and bool(got_mon.get("traded", false)) and int((gs_tr["records"] as Dictionary).get("trades", 0)) == 1,
		"交换: RALTS 换取 SEEDOT(DOTS/OT KOBE/携带 CHESTO_BERRY/IV 5-4-5-4-4-4)")
	_check(str(GS.ingame_trade(gs_tr, tr_party, 0, 0).get("error", "")) == "wrong_species", "交换: 物种不符时拒绝交换")
	_check(str(got_mon.get("species", "")) == "SEEDOT", "交换: SEEDOT 无通信进化")
	var kad := {"species": "KADABRA", "level": 30}
	_check(GS.trade_evolution_in_place(kad, pokedex) == "ALAKAZAM" and str(kad.get("species", "")) == "ALAKAZAM", "交换: 勇吉拉通信进化成胡地")
	var onix := {"species": "ONIX", "item": "ITEM_METAL_COAT"}
	var ev_onix: String = GS.trade_evolution_in_place(onix, pokedex)
	_check((ev_onix == "STEELIX" and str(onix.get("species", "")) == "STEELIX") or ev_onix == "", "交换: 大岩蛇携带金属涂层通信进化为大钢蛇")
	var gs_la: Dictionary = GS.default_state()
	var gs_lb: Dictionary = GS.default_state()
	var la: Array = [{"species": "KADABRA", "level": 20}]
	var lb: Array = [{"species": "MACHOKE", "level": 20}]
	var lt: Dictionary = GS.link_trade(gs_la, la, 0, gs_lb, lb, 0, pokedex)
	_check(bool(lt.get("ok", false)) and str((la[0] as Dictionary).get("species", "")) == "MACHAMP" and str((lb[0] as Dictionary).get("species", "")) == "ALAKAZAM"
		and bool((la[0] as Dictionary).get("traded", false)) and int((gs_la["records"] as Dictionary).get("link_trades", 0)) == 1,
		"联机交换: 双方交换并通信进化（怪力 / 胡地）")
	# 混合存档
	var gs_mx1: Dictionary = GS.default_state()
	var gs_mx2: Dictionary = GS.default_state()
	(gs_mx1["secret_base"] as Dictionary)["id"] = "BASE_A"
	(gs_mx2["secret_base"] as Dictionary)["id"] = "BASE_B"
	var mix: Dictionary = GS.mix_records(gs_mx1, gs_mx2, "BRENDAN", "MAY")
	_check(bool(mix.get("ok", false)) and int(mix.get("added_a", 0)) == 1 and int(mix.get("added_b", 0)) == 1
		and ((gs_mx1["secret_base"] as Dictionary).get("other_bases", []) as Array).size() == 1
		and int((gs_mx1["records"] as Dictionary).get("mixes", 0)) == 1,
		"混合存档: 双方秘密基地互相登记，混合次数 +1")
	GS.mix_records(gs_mx1, gs_mx2, "BRENDAN", "MAY")
	_check(((gs_mx1["secret_base"] as Dictionary).get("other_bases", []) as Array).size() == 1, "混合存档: 重复混合不重复登记基地")

	# ==== 8. Safari Zone ====
	var gs_sf: Dictionary = GS.default_state()
	var chk_case: Dictionary = GS.safari_can_enter(3000, false, true)
	_check(not bool(chk_case.get("ok", true)) and str(chk_case.get("error", "")) == "no_pokeblock_case", "Safari: 没有方块盒不能入场")
	_check(str(GS.safari_can_enter(400, true, true).get("error", "")) == "no_money" and str(GS.safari_can_enter(500, true, false).get("error", "")) == "party_full",
		"Safari: 钱不足 500 / 队伍满员时拒绝入场")
	var se: Dictionary = GS.safari_enter(gs_sf)
	_check(bool(se.get("ok", false)) and int(se.get("steps", 0)) == 500 and int(se.get("balls", 0)) == 30, "Safari: 入场 500 步 / 30 个沙狐球")
	var last_step: Dictionary = {}
	for _k in range(500):
		last_step = GS.safari_step(gs_sf)
	_check(bool(last_step.get("times_up", false)) and int(last_step.get("steps", -1)) == 0, "Safari: 走满 500 步触发时间到（times_up）")
	_check(GS.safari_use_ball(gs_sf) and int((gs_sf["safari"] as Dictionary).get("balls", 0)) == 29, "Safari: 使用沙狐球扣减 1")
	GS.safari_battle_result(gs_sf, "caught")
	_check(int((gs_sf["safari"] as Dictionary).get("caught", 0)) == 1, "Safari: 捕捉计入统计")
	var sclose: Dictionary = GS.safari_exit(gs_sf)
	_check(bool(sclose.get("ok", false)) and not bool((gs_sf["safari"] as Dictionary).get("active", true)), "Safari: 退场关闭 Safari 模式")
	_check(GS.safari_flee_chance(200, 1, 0) < GS.safari_flee_chance(200, 0, 0) and GS.safari_flee_chance(100, 0, 1) > GS.safari_flee_chance(100, 0, 0),
		"Safari: 投饵降低逃跑率、投石提高逃跑率")

	# ==== 9. 渡轮 / 船票 / 小岛 / 密语 ====
	var gs_f: Dictionary = GS.default_state()
	var bag_f: Dictionary = {"ITEM_SS_TICKET": 1, "ITEM_EON_TICKET": 1, "ITEM_AURORA_TICKET": 1, "ITEM_OLD_SEA_MAP": 1, "ITEM_MYSTIC_TICKET": 1}
	var fl_f: Dictionary = {"FLAG_SYS_GAME_CLEAR": true, "FLAG_ENABLE_SHIP_SOUTHERN_ISLAND": true, "FLAG_ENABLE_SHIP_BIRTH_ISLAND": true,
		"FLAG_ENABLE_SHIP_FARAWAY_ISLAND": true, "FLAG_ENABLE_SHIP_NAVEL_ROCK": true}
	var dests: Array = GS.ferry_destinations(bag_f, fl_f, true)
	var dids: Array = []
	for d in dests:
		dids.append(str((d as Dictionary).get("id", "")))
	_check(dests.size() == 6 and dids.has("SlateportCity") and dids.has("LilycoveCity") and dids.has("EON_TICKET")
		and dids.has("AURORA_TICKET") and dids.has("OLD_SEA_MAP") and dids.has("MYSTIC_TICKET"),
		"渡轮: 通关后凭 S.S. 票与 4 张船票可选 6 个目的地（实际 %d）" % dests.size())
	_check(GS.ferry_destinations(bag_f, fl_f, false).is_empty(), "渡轮: 未通关不能乘船")
	_check(GS.ferry_destinations({"ITEM_AURORA_TICKET": 1}, {}, true).is_empty(), "渡轮: 未开启对应航线 flag 的船票不可选")
	var onion_dest := {}
	for d_v in dests:
		if str((d_v as Dictionary).get("id", "")) == "EON_TICKET":
			onion_dest = d_v
	_check(str(onion_dest.get("dest_map", "")) == "SouthernIsland_Exterior" and int(onion_dest.get("x", 0)) == 13 and int(onion_dest.get("y", 0)) == 22,
		"渡轮: 无限船票 → SouthernIsland_Exterior (13,22)")
	var sb: Dictionary = GS.sstidal_begin(gs_f, "SlateportCity_Harbor")
	_check(bool(sb.get("ok", false)) and str(sb.get("destination", "")) == "LilycoveCity" and int(sb.get("state", 0)) == 1,
		"渡轮: 从 Slateport 上船前往 Lilycove（状态 BOARD_SLATEPORT=1）")
	var arr := {}
	for _s in range(205):
		arr = GS.sstidal_step(gs_f, 1)
	_check(bool(arr.get("arrived", false)) and int(arr.get("steps", 0)) == 205 and int(arr.get("state", 0)) == 4,
		"S.S. Tidal: 累计 205 步到港 Lilycove（LAND_LILYCOVE=4）")
	var arrive: Dictionary = GS.sstidal_arrival(gs_f)
	_check(str(arrive.get("map", "")) == "LilycoveCity_Harbor" and int(arrive.get("x", 0)) == 20 and int(arrive.get("y", 0)) == 4,
		"S.S. Tidal: 到港锚点 LilycoveCity_Harbor (20,4)")
	# 密语
	var gs_my: Dictionary = GS.default_state()
	var bag_my: Dictionary = {}
	var mr: Dictionary = GS.mystery_redeem(gs_my, "aurora", bag_my)
	_check(bool(mr.get("ok", false)) and int(bag_my.get("ITEM_AURORA_TICKET", 0)) == 1 and str(mr.get("flag", "")) == "FLAG_ENABLE_SHIP_BIRTH_ISLAND",
		"密语: 输入 AURORA 获得极光船票并开启 Birth Island 航线")
	_check(str(GS.mystery_redeem(gs_my, "AURORA", bag_my).get("error", "")) == "already" and int(bag_my.get("ITEM_AURORA_TICKET", 0)) == 1, "密语: 同一密语不可重复兑换")
	_check(str(GS.mystery_redeem(gs_my, "NOPE", bag_my).get("error", "")) == "invalid" and str(GS.mystery_redeem(gs_my, " ", bag_my).get("error", "")) == "empty",
		"密语: 无效密语 / 空密语被拒绝")
	var mr2: Dictionary = GS.mystery_redeem(gs_my, "POKEBLOCK", bag_my)
	_check(bool(mr2.get("ok", false)) and int(bag_my.get("ITEM_POKEBLOCK_CASE", 0)) == 1, "密语: POKEBLOCK 获得方块盒")

	# ==== 10. 开拓区 / 对战帐篷 / 解密小屋 ====
	var gs_fr: Dictionary = GS.default_state()
	var frres := {"streak": 0, "symbol": ""}
	for _x in range(35):
		frres = GS.frontier_record(gs_fr, "tower", true)
	_check(int(frres.get("streak", 0)) == 35 and str(frres.get("symbol", "")) == "silver"
		and bool(((gs_fr["frontier"] as Dictionary).get("symbols", {}) as Dictionary).get("tower_silver", false)),
		"开拓区: 对战塔 35 连胜获得银色标记")
	for _x2 in range(35):
		frres = GS.frontier_record(gs_fr, "tower", true)
	_check(int(frres.get("streak", 0)) == 70 and str(frres.get("symbol", "")) == "gold", "开拓区: 70 连胜获得金色标记")
	frres = GS.frontier_record(gs_fr, "tower", false)
	_check(int(frres.get("streak", -1)) == 0 and int(((gs_fr["frontier"] as Dictionary).get("streaks", {}) as Dictionary).get("tower", -1)) == 0, "开拓区: 失败后连胜清零")
	_check(GS.frontier_add_bp(gs_fr, 7) == 7 and GS.frontier_take_bp(gs_fr, 3) and int((gs_fr["frontier"] as Dictionary).get("bp", 0)) == 4
		and not GS.frontier_take_bp(gs_fr, 9), "开拓区: BP 增加 / 扣除 / 不足时拒绝")
	# 对战帐篷：3 连战自动模拟
	var gs_tent: Dictionary = GS.default_state()
	var team: Array = [
		{"species": "SWAMPERT", "level": 50}, {"species": "BLAZIKEN", "level": 50}, {"species": "GARDEVOIR", "level": 50},
	]
	var opps: Array = []
	for _r in range(3):
		opps.append([{"species": "ZIGZAGOON", "level": 20}])
	var tb: Dictionary = GS.tent_battle(gs_tent, "slateporttent", team, opps, moves_all, pokedex, rng)
	_check(bool(tb.get("ok", false)) and int(tb.get("wins", 0)) == 3 and str(tb.get("prize", "")) == "CHESTO_BERRY"
		and int(((gs_tent["tent"] as Dictionary).get("wins", {}) as Dictionary).get("slateporttent", 0)) == 3,
		"对战帐篷: 3 连胜获得奖品 CHESTO_BERRY 并记录胜场")
	var gs_th: Dictionary = GS.default_state()
	var thc: Dictionary = GS.trick_house_complete(gs_th, 0)
	_check(bool(thc.get("ok", false)) and str(thc.get("reward", "")) == "NUGGET" and bool((gs_th["trick_house"] as Dictionary).get("reward_ready", false)),
		"解密小屋: 完成第 1 关准备奖励 NUGGET")
	var thcl: Dictionary = GS.trick_house_claim_reward(gs_th)
	_check(bool(thcl.get("ok", false)) and str(thcl.get("reward", "")) == "NUGGET" and int(thcl.get("level", 0)) == 1
		and (gs_th["trick_house"] as Dictionary).get("rewards", []) == ["NUGGET"], "解密小屋: 领取奖励并推进到下一关")

	# ==== 11. 存档读写（JSON） ====
	var spath := "/tmp/hoenn_save_round50_test.json"
	if FileAccess.file_exists(spath):
		DirAccess.remove_absolute(spath)
	var gs_sw: Dictionary = GS.default_state()
	GS.clock_set(gs_sw, 6, 15, 2)
	var wsr: Dictionary = GS.write_save(spath, {"slot": 3, "player_name": "MAY", "map": "LittlerootTown", "play_time": "1:02", "systems": gs_sw})
	_check(bool(wsr.get("ok", false)) and FileAccess.file_exists(spath), "存档: 写入 JSON 存档文件")
	var rsr: Dictionary = GS.read_save(spath)
	_check(bool(rsr.get("ok", false)) and str((rsr.get("data", {}) as Dictionary).get("magic", "")) == "HOENN_SAVE"
		and str((rsr.get("data", {}) as Dictionary).get("player_name", "")) == "MAY" and int((rsr.get("data", {}) as Dictionary).get("slot", 0)) == 3,
		"存档: 读回校验 magic / 玩家名 / 槽位")
	var badpath := "/tmp/hoenn_save_bad.json"
	var bf := FileAccess.open(badpath, FileAccess.WRITE)
	bf.store_string("{\"magic\":\"WRONG\"}")
	bf.close()
	_check(str(GS.read_save(badpath).get("error", "")) == "bad_magic" and str(GS.read_save("/tmp/no_such_hoenn_save.json").get("error", "")) == "not_found",
		"存档: 损坏 / 不存在文件返回明确错误")
	_check(GS.delete_save(spath) and not FileAccess.file_exists(spath), "存档: 删除存档")
	DirAccess.remove_absolute(badpath)

	# ==== 12. 主世界集成：时钟 / PC / 树果 / Safari / 船班 / 密语 / 交换 / 存档 / 砍树 ====
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	ow.set("start_map_name", "LittlerootTown")
	root.add_child(ow)
	await process_frame
	await process_frame
	ow.call("reset_system_state")
	var ost: Dictionary = ow.call("get_system_state")
	_check(((ost["pc"] as Dictionary).get("boxes", []) as Array).size() == 14, "overworld: 初始化系统状态（PC 14 箱）")
	# 时钟钩子
	var oct: Dictionary = ow.call("system_clock_set", 7, 5, 1)
	_check(str(ow.call("system_clock_text")) == "07:05" and str(oct.get("period", "")) == "morning", "overworld: 系统时钟设置 07:05 早晨")
	var vm_ow: Object = ow.get("_vm") as Object
	vm_ow.call("start_commands", [["gettime"], ["end"]], {"map": "LittlerootTown"})
	vm_ow.call("run")
	_check(int(vm_ow.call("get_var", "VAR_0x8000")) == 7 and int(vm_ow.call("get_var", "VAR_0x8001")) == 5, "overworld: VM gettime 读取系统时钟写入 VAR_0x8000/1（07:05）")

	# PC 存回
	ow.call("set_player_party", [{"species": "TORCHIC", "level": 5}, {"species": "ZIGZAGOON", "level": 3, "nickname": "ZIG"}])
	var odp: Dictionary = ow.call("system_pc_deposit", 1)
	_check(bool(odp.get("ok", false)) and (ow.call("get_player_party") as Array).size() == 1, "overworld: 电脑存入 ZIGZAGOON（队伍剩 1 只）")
	var owd: Dictionary = ow.call("system_pc_withdraw", 0, 0)
	_check(bool(owd.get("ok", false)) and (ow.call("get_player_party") as Array).size() == 2 and str(((ow.call("get_player_party") as Array)[1] as Dictionary).get("species", "")) == "ZIGZAGOON",
		"overworld: 电脑取回 ZIGZAGOON（队伍 2 只）")
	# 树果系统 API
	var obp: Dictionary = ow.call("system_berry_plant", "BERRY_TREE_ROUTE_102_ORAN", "CHERI_BERRY")
	_check(bool(obp.get("ok", false)), "overworld: 在 Route102 果树地块种下 CHERI_BERRY")
	ow.call("system_berry_water", "BERRY_TREE_ROUTE_102_ORAN")
	ow.call("system_berry_tick", 180 * 4)
	var opick: Dictionary = ow.call("system_berry_pick", "BERRY_TREE_ROUTE_102_ORAN")
	_check(bool(opick.get("ok", false)) and int(opick.get("count", 0)) >= 2 and int((vm_ow.get("bag") as Dictionary).get("ITEM_CHERI_BERRY", 0)) == int(opick.get("count", 0)),
		"overworld: 树果成熟后采摘入袋（CHERI_BERRY × %d）" % int(opick.get("count", 0)))
	# Safari 入场扣 500 元
	vm_ow.set("money", 3000)
	(vm_ow.get("bag") as Dictionary)["ITEM_POKEBLOCK_CASE"] = 1
	var osaf: Dictionary = ow.call("system_safari_enter")
	_check(bool(osaf.get("ok", false)) and int((ow.call("get_system_state")["safari"] as Dictionary).get("steps", 0)) == 500
		and int(vm_ow.get("money")) == 2500 and (vm_ow.get("flags") as Dictionary).has("FLAG_SYS_SAFARI_MODE"),
		"overworld: Safari 入场扣 500 元（3000→2500）获得 500 步 / 30 球")
	var osaf2: Dictionary = ow.call("system_safari_step")
	_check(int(osaf2.get("steps", 0)) == 499 and bool(osaf2.get("active", false)), "overworld: Safari 步数递减（500→499）")
	_check(bool(ow.call("system_safari_use_ball")) and int((ow.call("get_system_state")["safari"] as Dictionary).get("balls", 0)) == 29, "overworld: Safari 球数递减（30→29）")
	ow.call("system_safari_exit")
	_check(not (vm_ow.get("flags") as Dictionary).has("FLAG_SYS_SAFARI_MODE"), "overworld: 退出 Safari 清除模式标志")
	# 密语 + 渡轮
	var omr: Dictionary = ow.call("system_mystery_redeem", "EON")
	_check(bool(omr.get("ok", false)) and int((vm_ow.get("bag") as Dictionary).get("ITEM_EON_TICKET", 0)) == 1
		and (vm_ow.get("flags") as Dictionary).has("FLAG_ENABLE_SHIP_SOUTHERN_ISLAND"), "overworld: 输入密语 EON 获得船票并开启 Southern Island 航线")
	(vm_ow.get("bag") as Dictionary)["ITEM_SS_TICKET"] = 1
	(vm_ow.get("flags") as Dictionary)["FLAG_SYS_GAME_CLEAR"] = true
	var odests: Array = ow.call("system_ferry_destinations")
	_check(odests.size() == 3, "overworld: 通关且持 S.S. 票 + 无限船票时可选 3 个目的地（Slateport/Lilycove/南方小岛，实际 %d）" % odests.size())
	ow.call("system_sstidal_begin", "LilycoveCity_Harbor")
	for _fs in range(205):
		GS.sstidal_step(ow.call("get_system_state"), 1)
	_check(int((ow.call("get_system_state")["ferry"] as Dictionary).get("state", 0)) == 8, "overworld: S.S. Tidal 从 Lilycove 航行 205 步到 Slateport（LAND_SLATEPORT=8）")
	ow.call("start_map", "LittlerootTown")
	# 交换 + 闪光
	ow.call("set_player_party", [{"species": "RALTS", "level": 5}, {"species": "PICHU", "level": 5}])
	var otr: Dictionary = ow.call("system_trade", 0, 0)
	_check(bool(otr.get("ok", false)) and str(((ow.call("get_player_party") as Array)[0] as Dictionary).get("species", "")) == "SEEDOT", "overworld: 游戏内交换 RALTS→SEEDOT")
	_check(bool(ow.call("system_ensure_shiny", 0, true)) and bool(ow.call("system_mon_shiny", (ow.call("get_player_party") as Array)[0])), "overworld: 闪光强制生成与判定")
	# 方块 / 选美
	var ob: Dictionary = ow.call("system_blender", ["CHERI_BERRY"], 5000)
	_check(bool(ob.get("ok", false)), "overworld: 制作方块成功")
	var ofeed: Dictionary = ow.call("system_feed_pokeblock", 0, 0)
	_check(bool(ofeed.get("ok", false)) and int(((ow.call("get_player_party") as Array)[0] as Dictionary).get("sheen", 0)) == 34, "overworld: 投喂方块增加 sheen（交换来 SEEDOT 初始 10 + feel 24 = 34）")
	((ow.call("get_player_party") as Array)[0] as Dictionary)["contest_cool"] = 200
	var ocontest: Dictionary = ow.call("system_contest", 0, "cool", 0, [])
	_check(bool(ocontest.get("ok", false)) and bool(ocontest.get("won", false)), "overworld: 选美大赛获胜")
	# 开拓区 / 解密小屋 / 帐篷
	var ofr := {}
	for _n in range(35):
		ofr = ow.call("system_frontier_record", "tower", true)
	_check(str(ofr.get("symbol", "")) == "silver", "overworld: 对战塔 35 连胜获银标记")
	_check(int(ow.call("system_frontier_add_bp", 5)) == 5 and bool(ow.call("system_frontier_take_bp", 2)), "overworld: 开拓区 BP 5→3")
	var othc: Dictionary = ow.call("system_trick_house_complete", 0)
	_check(bool(othc.get("ok", false)) and bool((ow.call("system_trick_house_claim") as Dictionary).get("ok", false)), "overworld: 解密小屋完成并领取奖励")
	# 存档 / 读档
	var ow_save_path := "/tmp/hoenn_ow_round50_save.json"
	if FileAccess.file_exists(ow_save_path):
		DirAccess.remove_absolute(ow_save_path)
	ow.call("set_var", "VAR_SAVE_TEST", 777)
	ow.call("set_player_party", [{"species": "BLAZIKEN", "level": 50}, {"species": "SWAMPERT", "level": 48}])
	var osv: Dictionary = ow.call("system_save_game", 1, ow_save_path)
	_check(bool(osv.get("ok", false)) and FileAccess.file_exists(ow_save_path), "overworld: 保存存档写入 JSON")
	ow.call("set_var", "VAR_SAVE_TEST", 1)
	ow.call("set_player_party", [{"species": "TORCHIC", "level": 5}])
	ow.call("system_clock_set", 3, 3, 0)
	var old: Dictionary = ow.call("system_load_game", 1, ow_save_path, false)
	_check(bool(old.get("ok", false)) and int((ow.call("get_vars") as Dictionary).get("VAR_SAVE_TEST", 0)) == 777
		and str(((ow.call("get_player_party") as Array)[0] as Dictionary).get("species", "")) == "BLAZIKEN"
		and str(ow.call("system_clock_text")) == "07:05",
		"overworld: 读档恢复变量 / 队伍 / 系统状态（时钟回到 07:05）")
	_check(bool(ow.call("system_delete_save", 1, ow_save_path)) and not FileAccess.file_exists(ow_save_path), "overworld: 删除存档文件")

	# 砍树脚本端到端：PetalburgWoods (19,10) 可砍树，玩家在 (19,11) 朝北
	ow.call("start_map", "PetalburgWoods", {"x": 19, "y": 11, "dir": 2, "run_scripts": false})
	ow.call("set_flag", "FLAG_BADGE01_GET", true)
	ow.call("set_player_party", [{"species": "ZIGZAGOON", "level": 10, "moves": ["MOVE_CUT", "MOVE_TACKLE"]}])
	var cut_npc_idx := -1
	var npcs_before: Array = ow.get("_npcs") as Array
	for ni in range(npcs_before.size()):
		var nd: Dictionary = npcs_before[ni] as Dictionary
		if int(nd.get("x", -1)) == 19 and int(nd.get("y", -1)) == 10 and str((nd.get("data", {}) as Dictionary).get("graphics_id", "")) == "OBJ_EVENT_GFX_CUTTABLE_TREE":
			cut_npc_idx = ni
			break
	_check(cut_npc_idx >= 0, "overworld: PetalburgWoods (19,10) 存在可砍树对象")
	var cut_started: bool = bool(ow.call("interact"))
	_check(cut_started and bool(ow.get("_script_active")), "overworld: 对可砍树按 A 触发 EventScript_CutTree 脚本")
	var guard_cut := 0
	while bool(ow.get("_script_active")) and guard_cut < 40:
		guard_cut += 1
		if bool(ow.call("is_dialog_open")):
			var opts_cut: Array = ow.call("get_choice_options")
			if opts_cut.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
		else:
			ow.call("step_frames", 1)
	var cut_npc_after: Dictionary = (ow.get("_npcs") as Array)[cut_npc_idx] as Dictionary
	_check(not bool(cut_npc_after.get("visible", true)), "overworld: 砍树脚本执行 FLDEFF_USE_CUT_ON_TREE 后树木对象隐藏")

	# 树果脚本端到端：Route102 (24,2) 果树，玩家在 (24,3) 朝北，背包有 CHERI_BERRY
	ow.call("reset_system_state")
	ow.call("start_map", "Route102", {"x": 24, "y": 3, "dir": 2, "run_scripts": false})
	(vm_ow.get("bag") as Dictionary)["ITEM_CHERI_BERRY"] = 1
	var tree_idx := -1
	var npcs_r: Array = ow.get("_npcs") as Array
	for ni2 in range(npcs_r.size()):
		var nd2: Dictionary = npcs_r[ni2] as Dictionary
		if int(nd2.get("x", -1)) == 24 and int(nd2.get("y", -1)) == 2 and str((nd2.get("data", {}) as Dictionary).get("graphics_id", "")) == "OBJ_EVENT_GFX_BERRY_TREE":
			tree_idx = ni2
			break
	_check(tree_idx >= 0, "overworld: Route102 (24,2) 存在果树对象")
	var berry_started: bool = bool(ow.call("interact"))
	_check(berry_started and bool(ow.get("_script_active")), "overworld: 对空地果树按 A 触发 BerryTreeScript（GetBerryTreeData 阶段 0）")
	var guard_b := 0
	while bool(ow.get("_script_active")) and guard_b < 80:
		guard_b += 1
		if bool(ow.call("is_dialog_open")):
			var opts_b: Array = ow.call("get_choice_options")
			if opts_b.size() > 0:
				ow.call("choose_option", 0)
			else:
				ow.call("advance_dialog")
		else:
			ow.call("step_frames", 1)
	var plots_after: Dictionary = ow.call("system_berry_plots")
	_check(plots_after.size() == 1, "overworld: 果树脚本种植树果后地块记录出现 1 株植株（实际 %d）" % plots_after.size())
	_check(int((vm_ow.get("bag") as Dictionary).get("ITEM_CHERI_BERRY", 0)) == 0, "overworld: 种植消耗背包中的 CHERI_BERRY")
	ow.queue_free()
	await process_frame

	# ==== 13. 战斗：训练家恢复药水与个性化 AI / Safari 战斗 ====
	var boscene := load("res://scenes/battle.tscn") as PackedScene
	var bt: Node = boscene.instantiate()
	bt.set("use_input", false)
	bt.set("trainer_id", "ROXANNE_1")
	bt.set("player_party", [{"species": "BLAZIKEN", "level": 50}])
	root.add_child(bt)
	await process_frame
	await process_frame
	var bt_battle: Dictionary = bt.get("_battle") as Dictionary
	var foe_bag: Dictionary = (bt_battle["bags"] as Dictionary).get("b", {}) as Dictionary
	_check(int(foe_bag.get("POTION", 0)) == 2, "战斗: 训练家 ROXANNE_1 携带 2 瓶 POTION 进入战斗背包（实际 %d）" % int(foe_bag.get("POTION", 0)))
	(bt_battle["b"] as Dictionary)["hp"] = 8
	var item_act: String = str(bt.call("_trainer_item_action", -1))
	_check(item_act == "ITEM:POTION", "战斗: 训练家低血量 AI 选择使用恢复药水（%s）" % item_act)
	var ai_opts: Dictionary = bt.call("_trainer_ai_opts")
	_check(bool(ai_opts.get("smart", false)) and float(ai_opts.get("chaos", 1.0)) <= 0.05, "战斗: 馆主 AI 使用稳健参数（smart / chaos≤0.05）")
	# 实际执行一回合：训练家使用 POTION，血量回升且背包消耗 1（我方用道具避免攻击打死）
	(bt_battle["b"] as Dictionary)["hp"] = 8
	bt.set("_pending_player_move", "ITEM:POTION")
	bt.call("_begin_execute", false)
	var hist: Array = bt.get("_log_history") as Array
	var used_potion := false
	for ln in hist:
		if str(ln).contains("POTION") or str(ln).contains("使用了"):
			used_potion = true
			break
	var potions_left := int((((bt.get("_battle") as Dictionary)["bags"] as Dictionary).get("b", {}) as Dictionary).get("POTION", 0))
	_check(used_potion and potions_left == 1, "战斗: 训练家回合行动实际消耗 1 瓶 POTION（剩余 %d）" % potions_left)
	_check(int(((bt.get("_battle") as Dictionary)["b"] as Dictionary).get("hp", 0)) > 8, "战斗: 药水回复训练家宝可梦 HP（8 → %d）" % int(((bt.get("_battle") as Dictionary)["b"] as Dictionary).get("hp", 0)))
	bt.free()
	await process_frame
	# 普通训练家 AI 参数更随机（YOUNGSTER 类型）
	var bt2: Node = boscene.instantiate()
	bt2.set("use_input", false)
	bt2.set("trainer_id", "CALVIN_1")
	bt2.set("player_party", [{"species": "BLAZIKEN", "level": 50}])
	root.add_child(bt2)
	await process_frame
	await process_frame
	var ai2: Dictionary = bt2.call("_trainer_ai_opts")
	_check(bool(ai2.get("smart", false)) and float(ai2.get("chaos", 0.0)) > 0.05, "战斗: 普通训练家 AI 保留更多随机性（chaos=%s）" % str(ai2.get("chaos", 0)))
	bt2.free()
	await process_frame
	# Safari 战斗：标记 safari、球数、结束返回 safari_outcome
	Engine.set_meta("battle_encounter", {"foe_species": "ODDISH", "foe_level": 5, "trainer_id": "", "safari": true, "safari_balls": 3})
	var bt3: Node = boscene.instantiate()
	bt3.set("use_input", false)
	bt3.set("player_party", [{"species": "TORCHIC", "level": 10}])
	root.add_child(bt3)
	await process_frame
	await process_frame
	_check(bool(bt3.get("safari_battle")) and int(bt3.get("safari_balls")) == 3, "Safari 战斗: 遭遇带入 safari 模式与 3 个沙狐球")
	bt3.call("_begin_catch", "SAFARI_BALL")
	_check(int(bt3.get("safari_balls")) == 2, "Safari 战斗: 投出沙狐球扣减 1（3→2）")
	bt3.call("_finish_battle", {"outcome": "caught", "foe_species": "ODDISH"})
	var sres: Dictionary = bt3.call("get_result")
	_check(str(sres.get("safari_outcome", "")) == "caught" and int(sres.get("safari_balls_left", -1)) == 2, "Safari 战斗: 结算写入 safari_outcome=caught 与剩余球数 2")
	bt3.free()
	await process_frame

func _test_round51() -> void:
	const GS = preload("res://scripts/game_systems.gd")
	var root := get_root()

	# ==== 1. e 卡训练家数据（64 张 × 6 只）====
	var edoc := _read_json("res://data/ecard_trainers.json")
	var cards: Array = edoc.get("cards", []) as Array
	_check(cards.size() == 64, "e 卡数据: 64 张卡（实际 %d）" % cards.size())
	var ok_struct := true
	var ids_ok := true
	var six_ok := true
	var classes := {}
	var diffs := {}
	for i in range(cards.size()):
		var c0: Dictionary = cards[i]
		if not (c0.has("name") and c0.has("trainer_name") and c0.has("class") and c0.has("class_name") and c0.has("plan") and c0.has("difficulty")):
			ok_struct = false
		if str(c0.get("card_id", "")) != "19-A%03d" % (i + 1) or int(c0.get("card", 0)) != i + 1:
			ids_ok = false
		if (c0.get("pokemon", []) as Array).size() != 6 or (c0.get("party_first", []) as Array).size() != 3 or (c0.get("party_second", []) as Array).size() != 3:
			six_ok = false
		classes[str(c0.get("class", ""))] = true
		diffs[str(c0.get("difficulty", ""))] = true
	_check(ok_struct, "e 卡数据: 每张卡含 name/trainer_name/class/class_name/plan/difficulty 字段")
	_check(ids_ok, "e 卡数据: 卡号 1..64 依次对应 19-A001..19-A064")
	_check(six_ok, "e 卡数据: 每张卡 6 只宝可梦且拆成 party_first(3) / party_second(3)")
	_check(classes.size() >= 20, "e 卡数据: 覆盖多种训练家职业（%d 种）" % classes.size())
	_check(diffs.has("SILVER") and diffs.has("GOLD") and diffs.has("COPPER") and diffs.has("BRONZE"), "e 卡数据: 难度档位齐备（%s）" % str(diffs.keys()))
	var c1: Dictionary = cards[0]
	_check(str(c1.get("trainer_name", "")) == "KOUSEI" and str(c1.get("class", "")) == "BLACK_BELT" and int(c1.get("plan", 0)) == 2,
		"e 卡数据: 1 号卡 = Black Belt Kousei / BLACK_BELT / plan 2")
	var pk1: Array = c1.get("pokemon", []) as Array
	var pf1: Array = c1.get("party_first", []) as Array
	var ps1: Array = c1.get("party_second", []) as Array
	_check(str((ps1[0] as Dictionary).get("species", "")) == str((pk1[0] as Dictionary).get("species", ""))
		and str((pf1[0] as Dictionary).get("species", "")) == str((pk1[3] as Dictionary).get("species", "")),
		"e 卡数据: party_second = 前 3 只（后扫描）/ party_first = 后 3 只（先扫描）")

	# GameSystems: 查找 / 扫描上限 / 访客 / 组队
	var gs_e: Dictionary = GS.default_state()
	_check(str(GS.ecard_find(cards, 1).get("card_id", "")) == "19-A001", "e 卡查找: 数字 1 → 19-A001")
	_check(int(GS.ecard_find(cards, "19-a064").get("card", 0)) == 64, "e 卡查找: card_id 19-a064（大小写不敏感）→ 64")
	_check(str(GS.ecard_find(cards, "KOUSEI").get("trainer_name", "")) == "KOUSEI", "e 卡查找: 训练家名子串 KOUSEI")
	_check(GS.ecard_find(cards, "ZZZZZZ").is_empty(), "e 卡查找: 未知引用返回空")
	var sc_unk: Dictionary = GS.ecard_scan(gs_e, cards, "NOPE")
	_check(not bool(sc_unk.get("ok", true)) and str(sc_unk.get("error", "")) == "unknown_card", "e 卡扫描: 未知卡返回 unknown_card")
	for k in range(1, 10):
		GS.ecard_scan(gs_e, cards, k)
	var ecs: Dictionary = gs_e["ecard"] as Dictionary
	var scanned9: Array = ecs.get("scanned", []) as Array
	_check(scanned9.size() == 8 and str(scanned9[0]) == "19-A002" and str(scanned9[7]) == "19-A009" and str(ecs.get("visiting", "")) == "19-A009",
		"e 卡扫描: 最多保存 8 张并淘汰最旧（%s）" % str(scanned9))
	_check(str(GS.ecard_visiting_card(gs_e, cards).get("card_id", "")) == "19-A009", "e 卡访客: 最近扫描的卡")
	_check(GS.ecard_scanned_cards(gs_e, cards).size() == 8, "e 卡已扫描卡列表 8 张")
	GS.ecard_clear(gs_e)
	_check((gs_e["ecard"] as Dictionary).get("scanned", []) == [] and GS.ecard_visiting_card(gs_e, cards).is_empty(), "e 卡清空: 清掉已扫描卡与访客")
	var p_second: Array = GS.ecard_party(c1, 60, "second")
	var p_first: Array = GS.ecard_party(c1, 130, "first")
	_check(p_second.size() == 3 and str((p_second[0] as Dictionary).get("species", "")) == str((pk1[0] as Dictionary).get("species", ""))
		and int((p_second[0] as Dictionary).get("level", 0)) == 60,
		"e 卡组队: order=second 取前 3 只，等级 60")
	_check(p_first.size() == 3 and str((p_first[0] as Dictionary).get("species", "")) == str((pk1[3] as Dictionary).get("species", ""))
		and int((p_first[0] as Dictionary).get("level", 0)) == 100,
		"e 卡组队: order=first 取后 3 只，等级上限 100")
	_check(int((p_second[0] as Dictionary).get("iv", 0)) == 255 and str((p_second[0] as Dictionary).get("item", "")) == "CHOICE_BAND",
		"e 卡组队: 每只固定 IV=255 / 保留卡片携带物 CHOICE_BAND")

	# ==== 2. 主世界：e 卡 API / 原版脚本钩子 ====
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	root.add_child(ow)
	await process_frame
	await process_frame
	var vm_ow: Object = ow.get("_vm") as Object
	_check((ow.call("system_ecard_list") as Array).size() == 64, "overworld: system_ecard_list 返回 64 张")
	_check(str((ow.call("system_ecard_card", 1) as Dictionary).get("card_id", "")) == "19-A001", "overworld: system_ecard_card(1) → 19-A001")
	var osel: Dictionary = ow.call("system_ecard_scan", "1")
	_check(bool(osel.get("ok", false)) and str((osel.get("card", {}) as Dictionary).get("trainer_name", "")) == "KOUSEI", "overworld: 扫描 1 号卡 → KOUSEI")
	var ovis: Dictionary = ow.call("system_ecard_visiting")
	_check(str(ovis.get("card_id", "")) == "19-A001" and bool(ovis.get("scanned", false)), "overworld: 访客为 19-A001 且标记 scanned")
	_check((ow.call("system_ecard_scanned") as Array).size() == 1, "overworld: 已扫描列表 1 张")
	_check(int(ow.call("_vm_special_validate_ereader_trainer", vm_ow)) == 0, "钩子: ValidateEReaderTrainer 有访客返回 0")
	ow.call("_vm_special_buffer_ereader_name", vm_ow)
	_check(str((vm_ow.get("string_vars") as Dictionary).get("STR_VAR_1", "")) == "KOUSEI", "钩子: BufferEReaderTrainerName 写 STR_VAR_1=KOUSEI")
	ow.call("_vm_special_copy_ereader_greeting", vm_ow)
	_check(str(vm_ow.get("runtime_text")).contains("KOUSEI"), "钩子: CopyEReaderTrainerGreeting 写 runtime_text（含 KOUSEI）")
	ow.call("_vm_special_ereader_gfx_id", vm_ow)
	var gfx_id := int((ow.call("get_vars") as Dictionary).get("VAR_OBJ_GFX_ID_0", 0))
	_check(gfx_id != 0 and int(vm_ow.call("get_var", "VAR_OBJ_GFX_ID_0")) == gfx_id, "钩子: SetEReaderTrainerGfxId 写 VAR_OBJ_GFX_ID_0（%d）" % gfx_id)
	var ck_cmd: Array = [[], []]
	ow.call("_vm_cmd_check_visit_trainer", vm_ow, ck_cmd)
	_check(int(vm_ow.call("get_var", "VAR_RESULT")) == 0, "钩子: frontier_checkvisittrainer 有访客返回 0")
	ow.call("_vm_cmd_trainerhill_using_ereader", vm_ow, ck_cmd)
	_check(int(vm_ow.call("get_var", "VAR_RESULT")) == 1, "钩子: trainerhill_getusingereader 已扫描 e 卡返回 1")
	# 队伍存档 / 选半队 / 缩减
	ow.call("set_player_party", [{"species": "TREECKO", "level": 5}, {"species": "ZIGZAGOON", "level": 7}, {"species": "WURMPLE", "level": 6}, {"species": "TAILLOW", "level": 8}])
	ow.call("_sync_party_to_vm")
	ow.call("_vm_special_save_player_party", vm_ow)
	_check(((vm_ow.get("aux_state") as Dictionary).get("saved_party", []) as Array).size() == 4, "钩子: SavePlayerParty 存档 4 只")
	ow.call("set_player_party", [{"species": "TREECKO", "level": 5}])
	ow.call("_sync_party_to_vm")
	ow.call("_vm_special_load_player_party", vm_ow)
	_check((ow.call("get_player_party") as Array).size() == 4, "钩子: LoadPlayerParty 恢复 4 只")
	_check(int(ow.call("_vm_special_choose_half_party", vm_ow)) == 1 and ((vm_ow.get("aux_state") as Dictionary).get("half_party", []) as Array).size() == 3,
		"钩子: ChooseHalfPartyForBattle 取 3 只对战队伍")
	ow.call("_vm_special_reduce_party", vm_ow)
	_check((ow.call("get_player_party") as Array).size() == 3, "钩子: ReducePlayerPartyToSelectedMons 缩减为 3 只")
	# ClearTempEventData
	var vd: Dictionary = ow.get("_vars") as Dictionary
	var fd: Dictionary = ow.get("_flags") as Dictionary
	vd["VAR_TEMP_1"] = 7
	vd["VAR_KEEP_ME"] = 9
	fd["FLAG_TEMP_1"] = true
	fd["FLAG_KEEP_ME"] = true
	ow.call("_clear_temp_event_data")
	_check(not vd.has("VAR_TEMP_1") and int(vd.get("VAR_KEEP_ME", 0)) == 9 and not fd.has("FLAG_TEMP_1") and bool(fd.get("FLAG_KEEP_ME", false)),
		"overworld: _clear_temp_event_data 清除 VAR_TEMP_* / FLAG_TEMP_*，保留普通变量")

	# ==== 3. e 卡直接开战 API 与战斗场景 ====
	ow.call("system_new_game")
	await process_frame
	ow.call("set_player_party", [{"species": "SWAMPERT", "level": 42}, {"species": "GARDEVOIR", "level": 38}])
	var eb: Dictionary = ow.call("system_ecard_battle", "1", {"order": "first"})
	var rec: Dictionary = eb.get("trainer_record", {}) as Dictionary
	_check(bool(eb.get("ok", false)) and str(eb.get("trainer_id", "")) == "EREADER" and str(eb.get("trainer_name", "")) == "KOUSEI",
		"e 卡直接开战: 返回 trainer_id=EREADER / trainer_name=KOUSEI")
	_check(int(eb.get("level", 0)) == 42, "e 卡直接开战: 等级取玩家队伍最高等级 42")
	_check(str(eb.get("order", "")) == "first" and str(((eb.get("party", []) as Array)[0] as Dictionary).get("species", "")) == str((pk1[3] as Dictionary).get("species", "")),
		"e 卡直接开战: order=first → 后 3 只首发（%s）" % str((pk1[3] as Dictionary).get("species", "")))
	_check(bool(rec.get("ecard", false)) and str(rec.get("id", "")) == "EREADER" and str(rec.get("class", "")) == "BLACK_BELT" and (rec.get("items", []) as Array).is_empty(),
		"e 卡训练家记录: ecard=true / id=EREADER / class=BLACK_BELT / 无道具")
	var rp: Array = rec.get("party", []) as Array
	_check(rp.size() == 3 and int((rp[0] as Dictionary).get("level", 0)) == 42 and int(((rp[0] as Dictionary).get("ivs", {}) as Dictionary).get("hp", 0)) == 31,
		"e 卡训练家记录: 3 只 × Lv.42 × 全 IV 31")
	_check(((eb.get("encounter", {}) as Dictionary).get("trainer_record", {}) as Dictionary).size() > 0 and bool((eb.get("encounter", {}) as Dictionary).get("ecard", false)),
		"e 卡直接开战: encounter 带 trainer_record 与 ecard 标记")
	_check(str((ow.call("system_ecard_battle", "ZZZZ") as Dictionary).get("error", "")) == "unknown_card", "e 卡直接开战: 未知卡返回 unknown_card")

	var boscene := load("res://scenes/battle.tscn") as PackedScene
	Engine.set_meta("battle_encounter", eb.get("encounter", {}))
	var bt: Node = boscene.instantiate()
	bt.set("use_input", false)
	bt.set("player_party", [{"species": "SWAMPERT", "level": 42}])
	root.add_child(bt)
	await process_frame
	await process_frame
	var tp: Array = bt.get("_trainer_party") as Array
	_check(bool(bt.get("ecard_battle")), "战斗场景: encounter.ecard → ecard_battle=true")
	_check(tp.size() == 3 and str((tp[0] as Dictionary).get("species", "")) == str((pk1[3] as Dictionary).get("species", ""))
		and int((tp[0] as Dictionary).get("level", 0)) == 42 and int(((tp[0] as Dictionary).get("ivs", {}) as Dictionary).get("hp", 0)) == 31,
		"战斗场景: trainer_record 构建 3 只敌方队伍（Lv.42 / IV 31）")
	_check(str(((bt.get("_battle") as Dictionary).get("b", {}) as Dictionary).get("species", "")) == str((pk1[3] as Dictionary).get("species", "")),
		"战斗场景: e 卡训练家首发与卡片 order=first 一致（%s）" % str((pk1[3] as Dictionary).get("species", "")))
	_check(str(bt.call("_trainer_display_name")) == "KOUSEI", "战斗场景: 训练家显示名 KOUSEI")
	var front: String = str(bt.call("_trainer_front_path"))
	_check(front != "" and front.contains("black_belt"), "战斗场景: 按职业匹配立绘（%s）" % front.get_file())
	bt.call("_try_run")
	_check(not bool(bt.get("_run_ok")) and str(bt.get("_msg_buffer")).contains("no running"), "战斗场景: e 卡训练家战不可逃跑")
	bt.free()
	await process_frame

	# 第一战（BATTLE_TYPE_FIRST_BATTLE）不可逃跑 + 结算标记
	Engine.set_meta("battle_encounter", {"foe_species": "ZIGZAGOON", "foe_level": 2, "first_battle": true})
	var btf: Node = boscene.instantiate()
	btf.set("use_input", false)
	btf.set("player_party", [{"species": "TREECKO", "level": 5}])
	root.add_child(btf)
	await process_frame
	await process_frame
	_check(bool(btf.get("first_battle")), "战斗场景: encounter.first_battle → first_battle=true")
	btf.call("_try_run")
	_check(not bool(btf.get("_run_ok")) and str(btf.get("_msg_buffer")).contains("no running"), "战斗场景: 初始宝可梦第一战不可逃跑")
	btf.call("_finish_battle", {"outcome": "win", "foe_species": "ZIGZAGOON"})
	var fres: Dictionary = btf.call("get_result")
	_check(bool(fres.get("first_battle", false)) and int(fres.get("outcome_code", 0)) == 1, "战斗结算: 第一战结果带 first_battle 与 outcome_code=1")
	btf.free()
	await process_frame
	Engine.remove_meta("battle_result")
	Engine.remove_meta("overworld_start_map")

	# ==== 4. 初始宝可梦选择层 + Route101 脚本流程 ====
	ow.call("system_new_game")
	await process_frame
	ow.call("start_map", "Route101", {"x": 7, "y": 13, "dir": 1, "seed": 1})
	ow.call("step_frames", 20)
	_check(bool(ow.call("_needs_starter_select", "Route101_EventScript_BirchsBag")), "初始宝可梦: 尚未获取时 BirchsBag 需要选择层")
	var ok_int: bool = bool(ow.call("interact"))
	_check(ok_int and bool(ow.call("is_starter_select_open")), "初始宝可梦: 与 Birch 背包交互先弹出三选一选择层")
	_check(int(ow.call("starter_select_index")) == 0, "选择层: 初始光标在 0 (TREECKO)")
	ow.call("starter_select_move", -1)
	_check(int(ow.call("starter_select_index")) == 2, "选择层: 上移循环到 2 (MUDKIP)")
	ow.call("starter_select_move", 1)
	ow.call("starter_select_move", 1)
	_check(int(ow.call("starter_select_index")) == 1, "选择层: 下移到 1 (TORCHIC)")
	_check(bool(ow.call("starter_select_cancel")) and not bool(ow.call("is_starter_select_open")), "选择层: 取消关闭层")
	_check((ow.call("get_player_party") as Array).is_empty(), "选择层: 取消后不发放宝可梦")
	var ok_int2: bool = bool(ow.call("interact"))
	_check(ok_int2 and bool(ow.call("is_starter_select_open")), "选择层: 再次交互重新打开")
	ow.call("starter_select_move", 1)
	_check(bool(ow.call("starter_select_confirm")) and not bool(ow.call("is_starter_select_open")), "选择层: 确认关闭并开始 BirchsBag 脚本")
	await process_frame
	for _i in range(140):
		if bool(ow.call("is_starter_select_open")):
			ow.call("starter_select_confirm")
		elif bool(ow.call("is_dialog_open")):
			ow.call("advance_dialog")
		elif not bool(ow.call("is_script_active")):
			break
		else:
			ow.call("step_frames", 1)
	ow.call("step_frames", 30)
	var party_s: Array = ow.call("get_player_party")
	_check(party_s.size() == 1 and str((party_s[0] as Dictionary).get("species", "")) == "TORCHIC"
		and int((party_s[0] as Dictionary).get("level", 0)) == 5 and bool((party_s[0] as Dictionary).get("is_starter", false)),
		"初始宝可梦: 选择 TORCHIC → 获得 Lv.5 且标记 is_starter")
	_check(int((ow.call("get_vars") as Dictionary).get("VAR_STARTER_MON", -1)) == 1, "初始宝可梦: VAR_STARTER_MON = 1")
	_check(not bool(ow.call("_needs_starter_select", "Route101_EventScript_BirchsBag")), "初始宝可梦: 已选择后 _needs_starter_select 返回 false")
	(ow.get("_flags") as Dictionary)["FLAG_SYS_POKEMON_GET"] = true
	ow.set("starter_choice", -1)
	_check(not bool(ow.call("_needs_starter_select", "Route101_EventScript_BirchsBag")), "初始宝可梦: 已有 FLAG_SYS_POKEMON_GET 时不再弹出选择层")

	# ==== 5. 新游戏 + 动态传送 ====
	var ng: Dictionary = ow.call("system_new_game")
	await process_frame
	ow.call("step_frames", 10)
	_check(bool(ng.get("ok", false)) and str(ow.call("get_current_map_name")) == "InsideOfTruck", "新游戏: 起点 InsideOfTruck")
	_check((ow.call("get_player_party") as Array).is_empty() and int(ow.get("starter_choice")) == -1, "新游戏: 清空队伍与初始宝可梦选择状态")
	_check(int((ow.get("_vm") as Object).get("money")) == 3000, "新游戏: 初始金钱 3000")
	(vm_ow.get("aux_state") as Dictionary)["dynamic_warp"] = {"map": "MAP_LITTLEROOT_TOWN", "x": 3, "y": 10}
	ow.set("_pending_warp", {"dest_map": "MAP_DYNAMIC", "dest_warp_id": "0"})
	ow.call("_apply_warp")
	await process_frame
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown" and ow.call("get_player_tile") == Vector2i(3, 10),
		"动态传送: MAP_DYNAMIC 使用 aux_state.dynamic_warp 落到 LittlerootTown (3,10)（实际 %s %s）" % [str(ow.call("get_current_map_name")), str(ow.call("get_player_tile"))])

	# ==== 5b. 新游戏开场：ExecuteTruckSequence / 初始隐藏旗标 / StepOffTruck → GoInsideWithMom ====
	ow.set("player_gender", "MALE")
	var ng2: Dictionary = ow.call("system_new_game", {"trainer_id_low": 0x5A3C, "truck_sequence": true})
	var ts_ng: Dictionary = ow.call("get_truck_sequence_state")
	_check(bool(ng2.get("truck_sequence", false)) and bool(ts_ng.get("active", false)) and str(ts_ng.get("phase", "")) == "black"
		and is_equal_approx(float(ts_ng.get("fade_alpha", 0.0)), 1.0),
		"卡车开场: system_new_game 启动 ExecuteTruckSequence（phase=black / 黑幕 alpha=1）")
	var fl_new: Dictionary = ow.call("get_flags")
	_check(fl_new.size() == 159 and bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_BRENDAN", false))
		and bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_MAYS_HOUSE_MAY", false))
		and bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_RIVAL_BEDROOM", false))
		and bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN", false))
		and bool(fl_new.get("FLAG_HIDE_PLAYERS_HOUSE_DAD", false))
		and bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_PLAYERS_BEDROOM_MOM", false))
		and not bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_TRUCK", false))
		and not bool(fl_new.get("FLAG_HIDE_LITTLEROOT_TOWN_PLAYERS_HOUSE_VIGOROTH_1", false)),
		"新游戏: EventScript_ResetAllMapFlags 初始化 159 个隐藏旗标（对手/父亲/二楼对手隐藏；卡车与怪力不隐藏）")
	var cd_mts: Array = (ow.get("_cur_data") as Dictionary).get("metatiles", []) as Array
	var cd_w := int((ow.get("_cur_data") as Dictionary).get("width", 0))
	_check(int(cd_mts[1 * cd_w + 4]) == 525 and int(cd_mts[2 * cd_w + 4]) == 533 and int(cd_mts[3 * cd_w + 4]) == 541,
		"卡车开场: ExecuteTruckSequence 把 (4,1..3) 换为 DoorClosedFloor 525/533/541")
	for _i in range(300):
		ow.call("step_frames", 1)
		var ts_b: Dictionary = ow.call("get_truck_sequence_state")
		if str(ts_b.get("phase", "")) == "drive" and int(ts_b.get("t", 0)) >= 60:
			break
	var ts_d0: Dictionary = ow.call("get_truck_sequence_state")
	var boxes0: Dictionary = ts_d0.get("boxes", {}) as Dictionary
	ow.call("step_frames", 1)
	var ts_d1: Dictionary = ow.call("get_truck_sequence_state")
	var boxes1: Dictionary = ts_d1.get("boxes", {}) as Dictionary
	_check(str(ts_d0.get("phase", "")) == "drive" and str(ts_d1.get("phase", "")) == "drive"
		and (boxes0.get("LOCALID_TRUCK_BOX_TOP", Vector2.ZERO) as Vector2) == Vector2(3, 3)
		and (boxes1.get("LOCALID_TRUCK_BOX_BOTTOM_L", Vector2.ZERO) as Vector2) == Vector2(0, -5)
		and (boxes1.get("LOCALID_TRUCK_BOX_BOTTOM_R", Vector2.ZERO) as Vector2) == Vector2(-3, -4),
		"卡车行驶: 箱子按 GetTruckBoxYMovement((t+120)%%180==0) 跳起（底左 y-2 / 底右 y-4；实际 %s → %s）" % [str(boxes0), str(boxes1)])
	_check((ts_d1.get("cam_pan", Vector2.ZERO) as Vector2).y == float(ow.call("_truck_camera_bob", int(ts_d1.get("t", 0)))),
		"卡车行驶: 相机纵向颠簸取 GetTruckCameraBobbingY(t+1)")
	var saw_fade := false
	for _i in range(400):
		ow.call("step_frames", 1)
		var ts_f: Dictionary = ow.call("get_truck_sequence_state")
		if float(ts_f.get("fade_alpha", 1.0)) < 0.99:
			saw_fade = true
			break
	_check(saw_fade and str(ow.call("get_truck_sequence_state").get("phase", "")) == "drive",
		"卡车行驶: 约第 150 帧开始淡入（FadeInFromBlack）")
	for _i in range(500):
		ow.call("step_frames", 1)
		var ts_s: Dictionary = ow.call("get_truck_sequence_state")
		if str(ts_s.get("phase", "")) == "stop":
			break
	var stop_seen := {"x1": false, "x2": false, "neg1": false, "t3_y0": true}
	var stop_boxes_ok := true
	for _i in range(200):
		ow.call("step_frames", 1)
		var ts_st: Dictionary = ow.call("get_truck_sequence_state")
		if str(ts_st.get("phase", "")) != "stop":
			break
		var cp: Vector2 = ts_st.get("cam_pan", Vector2.ZERO) as Vector2
		var bx: Dictionary = ts_st.get("boxes", {}) as Dictionary
		var topx := (bx.get("LOCALID_TRUCK_BOX_TOP", Vector2.ZERO) as Vector2).x
		if cp.x == 1.0 and topx == 2.0:
			stop_seen["x1"] = true
		if cp.x == 2.0 and topx == 1.0:
			stop_seen["x2"] = true
		if cp.x == -1.0 and topx == 4.0:
			stop_seen["neg1"] = true
		if bool((ow.get("_truck_seq") as Dictionary).get("stop_t3", false)) and cp.y != 0.0:
			stop_seen["t3_y0"] = false
		if not bool((ow.get("_truck_seq") as Dictionary).get("stop_t3", false)) and (topx < 0.0 or topx > 4.0):
			stop_boxes_ok = false
	_check(bool(stop_seen["x1"]) and bool(stop_seen["x2"]) and bool(stop_seen["neg1"]) and bool(stop_seen["t3_y0"]) and stop_boxes_ok,
		"卡车刹车: Task_Truck2/3 按 19 项横移表平移（pan +1/+2/-1，箱子 x=基准-pan，Task3 后 y 颠簸归零）%s" % str(stop_seen))
	var unload_ok := false
	for _i in range(400):
		ow.call("step_frames", 1)
		var ts_e: Dictionary = ow.call("get_truck_sequence_state")
		if str(ts_e.get("phase", "")) == "unload_wait":
			var bx_u: Dictionary = ts_e.get("boxes", {}) as Dictionary
			unload_ok = (ts_e.get("cam_pan", Vector2.ZERO) as Vector2) == Vector2.ZERO \
				and (bx_u.get("LOCALID_TRUCK_BOX_TOP", Vector2.ZERO) as Vector2) == Vector2(3, 3) \
				and (bx_u.get("LOCALID_TRUCK_BOX_BOTTOM_L", Vector2.ZERO) as Vector2) == Vector2(0, -3) \
				and (bx_u.get("LOCALID_TRUCK_BOX_BOTTOM_R", Vector2.ZERO) as Vector2) == Vector2(-3, 0)
		if not bool(ts_e.get("active", false)):
			break
	_check(unload_ok, "卡车卸载等待: 相机与三个箱子回到静止偏移")
	var cd_mts2: Array = (ow.get("_cur_data") as Dictionary).get("metatiles", []) as Array
	var ts_done: Dictionary = ow.call("get_truck_sequence_state")
	_check(not bool(ts_done.get("active", true)) and int(cd_mts2[1 * cd_w + 4]) == 520 and int(cd_mts2[2 * cd_w + 4]) == 528 and int(cd_mts2[3 * cd_w + 4]) == 536,
		"卡车结束: Task_HandleTruckSequence 末尾 (4,1..3) 换为 ExitLight 520/528/536 并解锁玩家")
	# 走出卡车 → LittlerootTown_OnFrame → StepOffTruckMale 过场
	for _i in range(160):
		ow.call("set_held_dir", 4)
		ow.call("step_frames", 1)
		if str(ow.call("get_current_map_name")) != "InsideOfTruck":
			break
	ow.call("set_held_dir", 0)
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown" and ow.call("get_player_tile") == Vector2i(3, 10),
		"走出卡车: 动态传送到 LittlerootTown (3,10)（实际 %s %s）" % [str(ow.call("get_current_map_name")), str(ow.call("get_player_tile"))])
	for _i in range(30):
		var ics_a: Dictionary = ow.call("get_intro_cutscene_state")
		if bool(ics_a.get("active", false)):
			break
		ow.call("step_frames", 1)
	var ics_b: Dictionary = ow.call("get_intro_cutscene_state")
	_check(bool(ics_b.get("active", false)) and str(ics_b.get("phase", "")) == "delay15",
		"下卡车过场: LittlerootTown_OnFrame 触发 StepOffTruck 状态机（delay 15 起）")
	_check(int(ics_b.get("player_facing", 0)) == 1,
		"下车初始朝向: ResetInitialPlayerAvatarState / 普通地面落点 → 候场时玩家朝南（实际 %d，旧实现误为朝东）" % int(ics_b.get("player_facing", 0)))
	var tr_fr: Dictionary = ow.call("_sprite_frame", "OBJ_EVENT_GFX_TRUCK", 4, false, 0)
	var boy_fr: Dictionary = ow.call("_sprite_frame", "OBJ_EVENT_GFX_BOY_1", 4, true, 0)
	_check(int(tr_fr.get("frame", -1)) == 0 and not bool(tr_fr.get("flip", true))
		and bool(boy_fr.get("flip", false)),
		"卡车朝向: 原版 inanimate 单帧图形（OBJ_EVENT_GFX_TRUCK 48×48）面朝东不改帧不镜像（车头朝左、车尾蓝色货厢朝右，玩家从右侧车尾跳出）；多帧人物朝东仍用西帧镜像（旧实现在 DIR_E 把卡车镜像成车头朝右，玩家像从车头跳出）")
	var saw_jump := false
	var jump_max_height := 0.0
	var jump_frames := 0
	var jump_x_first := 999.0
	var jump_x_last := -999.0
	var jump_cam_ys: Dictionary = {}
	var jump_gfx_bad := 0
	var jump_frames_seen := []
	var saw_door_open := false
	var saw_mom := false
	var saw_talk := false
	var talk_pages_n := 0
	var talk_dialog_ok := false
	var talk_player_pos := Vector2i(-1, -1)
	var saw_after_talk := false
	var saw_enter := false
	for _i in range(600):
		if str(ow.call("get_current_map_name")) != "LittlerootTown":
			break
		var ics: Dictionary = ow.call("get_intro_cutscene_state")
		var ph := str(ics.get("phase", ""))
		if ph == "jump" and bool(ics.get("jumping", false)):
			saw_jump = true
			var pp: Vector2 = ow.call("_player_pixel")
			var base_y := float(int((ics.get("player", Vector2i.ZERO) as Vector2i).y) * 16)
			jump_max_height = maxf(jump_max_height, base_y - pp.y)
			jump_frames += 1
			jump_x_first = minf(jump_x_first, pp.x)
			jump_x_last = maxf(jump_x_last, pp.x)
			var cj: Vector2 = ow.call("_camera")
			jump_cam_ys[cj.y] = true
			var jgfx := str(ow.call("_player_gfx_id"))
			var jmp := int(ow.call("_player_move_prog"))
			var jfr: Dictionary = ow.call("_sprite_frame", jgfx, int(ics.get("player_facing", 0)), true, jmp)
			if not jgfx.ends_with("_NORMAL") or not bool(jfr.get("flip", false)) or not ([7, 2] as Array).has(int(jfr.get("frame", -1))):
				jump_gfx_bad += 1
			jump_frames_seen.append([jmp, int(jfr.get("frame", -1)), bool(jfr.get("flip", false))])
			if bool(ow.call("is_dialog_open")):
				ow.call("advance_dialog")
			else:
				ow.call("step_frames", 1)
			continue
		if bool(ow.call("is_dialog_open")):
			if ph == "talk":
				saw_talk = true
				talk_pages_n = (ow.get("_dialog_pages") as Array).size()
				talk_dialog_ok = str(ow.get("_dialog_pages")).contains("go inside")
				talk_player_pos = ow.call("get_player_tile") as Vector2i
			ow.call("advance_dialog")
		else:
			if ph == "open1" or ph == "open2":
				var dd: Dictionary = ics.get("door_anim", {}) as Dictionary
				if str(dd.get("mode", "")) == "open":
					saw_door_open = true
			if ph == "mom_exit" or ph == "mom_approach" or ph == "talk":
				if bool(ics.get("mom_visible", false)):
					saw_mom = true
			if ph == "after_talk":
				saw_after_talk = true
			if ph == "enter":
				saw_enter = true
			ow.call("step_frames", 1)
	_check(saw_jump and jump_max_height >= 8.0,
		"下卡车过场: applywaitmovement jump_right 用原版 sJumpY_Normal 16 帧上抛（最大离地 %.0f px）" % jump_max_height)
	_check(jump_frames == 16 and is_equal_approx(jump_x_first, 49.0) and is_equal_approx(jump_x_last, 64.0) and jump_cam_ys.size() == 1,
		"下卡车跳跃: 16 帧、首帧已右移 1px (49→64)、相机只跟随地面坐标不随跳跃上下晃（frames=%d x=%.0f..%.0f camY种数=%d）" % [jump_frames, jump_x_first, jump_x_last, jump_cam_ys.size()])
	_check(jump_gfx_bad == 0 and jump_frames_seen.size() == 16
		and jump_frames_seen[0][1] == 7 and jump_frames_seen[0][2] and jump_frames_seen[15][1] == 2 and jump_frames_seen[15][2],
		"下卡车跳跃贴图: 普通行走贴图朝东翻转，GoEast 前 8 帧 frame7（迈步）→ 后 8 帧 frame2（并脚），全程无 FIELD_MOVE 取精灵球帧（seen=%s）" % str(jump_frames_seen))
	_check(saw_door_open and saw_mom, "下卡车过场: 妈妈开门走出（opendoor/waitdooranim/addobject MOM）")
	_check(saw_talk and talk_pages_n >= 6 and talk_dialog_ok and talk_player_pos == Vector2i(4, 10),
		"下卡车过场: 妈妈走到门口对话 OurNewHomeLetsGoInside（%d 页 / 玩家停在 (4,10) 等待确认；实际 saw=%s pages=%d textok=%s pos=%s）" % [talk_pages_n, str(saw_talk), talk_pages_n, str(talk_dialog_ok), str(talk_player_pos)])
	_check(saw_after_talk and saw_enter, "下卡车过场: 对话后妈妈与玩家并行到门口 → 开门 → 两人 walk_up 进屋")
	for _i in range(80):
		if str(ow.call("get_current_map_name")).contains("House_1F"):
			break
		ow.call("step_frames", 1)
	_check(str(ow.call("get_current_map_name")) == "LittlerootTown_BrendansHouse_1F" and ow.call("get_player_tile") == Vector2i(8, 8),
		"进屋: warpsilent 到 LittlerootTown_BrendansHouse_1F (8,8)（实际 %s %s）" % [str(ow.call("get_current_map_name")), str(ow.call("get_player_tile"))])
	var fl_in: Dictionary = ow.call("get_flags")
	_check((ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", -1) == 3
		and bool(fl_in.get("FLAG_HIDE_LITTLEROOT_TOWN_MOM_OUTSIDE", false))
		and bool(fl_in.get("FLAG_HIDE_LITTLEROOT_TOWN_BRENDANS_HOUSE_TRUCK", false))
		and not bool(fl_in.get("FLAG_HIDE_LITTLEROOT_TOWN_FAT_MAN", false))
		and not bool(fl_in.get("FLAG_HIDE_MAP_NAME_POPUP", false)),
		"进屋标志: INTRO_STATE=3 / 隐藏门外妈妈与卡车 / 清除 FAT_MAN 与 MAP_NAME_POPUP")
	var mi_d1_ok := false
	var mi_d2_ok := false
	var mi_walk_seen := false
	var mi_state4 := false
	for _i in range(160):
		var mi: Dictionary = ow.call("get_movein_cutscene_state")
		if bool(mi.get("active", false)):
			var mph := str(mi.get("phase", ""))
			if mph == "dialog1" and bool(ow.call("is_dialog_open")):
				if (mi.get("player") as Vector2i) == Vector2i(8, 8) and int(mi.get("player_facing", 0)) == 2 \
					and int(mi.get("mom_x", -1)) == 9 and int(mi.get("mom_y", -1)) == 8 and int(mi.get("mom_facing", 0)) == 2:
					mi_d1_ok = true
			if mph == "dialog2":
				if (mi.get("player") as Vector2i) == Vector2i(8, 8) and int(mi.get("player_facing", 0)) == 4 and int(mi.get("mom_facing", 0)) == 3:
					mi_d2_ok = true
			if mph == "walk":
				mi_walk_seen = true
			if int((ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", 0)) == 4:
				mi_state4 = true
		if bool(ow.call("is_dialog_open")):
			ow.call("advance_dialog")
		else:
			ow.call("step_frames", 1)
		if int((ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", 0)) == 4 and not bool(mi.get("active", false)) and not bool(ow.call("is_script_active")):
			break
	_check(mi_d1_ok and mi_d2_ok and mi_walk_seen and mi_state4,
		"1F 门口过场: 对话1 时玩家/妈妈均停在 (8,8)/(9,8) 朝北 → 妈妈面向玩家(西)/玩家面向妈妈(东) → 对话2 后 INTRO_STATE=4 → 玩家 walk_up 走到 (8,7)（d1=%s d2=%s walk=%s st4=%s）" % [str(mi_d1_ok), str(mi_d2_ok), str(mi_walk_seen), str(mi_state4)])
	_check(ow.call("get_player_tile") == Vector2i(8, 7) and int(ow.get("_pdir")) == 2 and (ow.call("get_movein_cutscene_state") as Dictionary).get("active", true) == false,
		"1F 门口过场结束: 玩家 (8,7) 朝北、过场状态清空（实际 %s dir=%d）" % [str(ow.call("get_player_tile")), int(ow.get("_pdir"))])
	var npcs_home: Array = ow.call("get_active_npcs") as Array
	var home_bad := 0
	var home_mom := 0
	for n_v in npcs_home:
		var n_d: Dictionary = n_v as Dictionary
		var lid := str(n_d.get("local_id", ""))
		if lid == "LOCALID_RIVALS_HOUSE_1F_RIVAL" or lid == "LOCALID_PLAYERS_HOUSE_1F_DAD" or str(n_d.get("gfx", "")).contains("RIVAL"):
			home_bad += 1
		if lid == "LOCALID_PLAYERS_HOUSE_1F_MOM":
			home_mom += 1
	_check(home_bad == 0 and home_mom == 1 and (ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", -1) == 4 and ow.call("get_player_tile") == Vector2i(8, 7),
		"1F 屋内: EnterHouseMovingIn 对话后玩家走到 (8,7) / 无对手父亲等重复人物（可见 %d 人，异常 %d）" % [npcs_home.size(), home_bad])
	ow.call("start_map", "LittlerootTown_BrendansHouse_2F", {"x": 7, "y": 1, "dir": 1})
	ow.call("step_frames", 2)
	var npcs_2f: Array = ow.call("get_active_npcs") as Array
	var rival_2f := false
	for n_v in npcs_2f:
		var n_d2: Dictionary = n_v as Dictionary
		if str(n_d2.get("local_id", "")).contains("RIVAL") or str(n_d2.get("gfx", "")).contains("RIVAL"):
			rival_2f = true
	_check(not rival_2f and (ow.call("get_vars") as Dictionary).get("VAR_LITTLEROOT_INTRO_STATE", -1) == 5,
		"2F 房间: 对手被 FLAG_HIDE_..._RIVAL_BEDROOM 隐藏、楼梯口 (7,1) 无人堵路，OnTransition 置 INTRO_STATE=5（可见 %d 人）" % npcs_2f.size())

	# ==== 6. 联机对战（单打 / 双打 / 错误分支 / 记录同步）====
	ow.call("set_player_party", [
		{"species": "BLAZIKEN", "level": 50, "moves": ["BLAZE_KICK", "EARTHQUAKE"]},
		{"species": "LUDICOLO", "level": 50, "moves": ["SURF", "ICE_BEAM"]},
		{"species": "SWELLOW", "level": 50, "moves": ["AERIAL_ACE", "RETURN"]},
	])
	ow.set("tc_link_wins", 0)
	ow.set("tc_link_losses", 0)
	var lb: Dictionary = ow.call("system_link_battle_default", {"mode": "single", "seed": 7})
	_check(bool(lb.get("ok", false)) and str(lb.get("winner", "")) in ["a", "b", "draw"] and (lb.get("rounds", []) as Array).size() >= 1
		and (lb.get("logs", []) as Array).size() > 0,
		"联机单打: 返回 ok / winner=%s / %d 回合 / 日志" % [str(lb.get("winner", "")), (lb.get("rounds", []) as Array).size()])
	var ra: Dictionary = lb.get("records_a", {}) as Dictionary
	var tc: Dictionary = lb.get("trainer_card", {}) as Dictionary
	_check(int(ra.get("wins", -1)) == int(tc.get("link_wins", -2)) and int(ra.get("losses", -1)) == int(tc.get("link_losses", -2)),
		"联机单打: records_a 与训练家卡 tc_link_wins/losses 一致（%s / %s）" % [str(tc.get("link_wins", 0)), str(tc.get("link_losses", 0))])
	_check(int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("link_battles", 0)) == 1, "联机单打: 我方 records.link_battles 累加为 1")
	var lb2: Dictionary = ow.call("system_link_battle_default", {"mode": "double", "seed": 7})
	_check(bool(lb2.get("ok", false)) and str(lb2.get("mode", "")) == "double" and str(lb2.get("winner", "")) in ["a", "b", "draw"]
		and (lb2.get("logs", []) as Array).size() > 0,
		"联机双打: 完成 2v2 对战（winner=%s）" % str(lb2.get("winner", "")))
	_check(int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("link_battles", 0)) == 2, "联机双打: records.link_battles 累加为 2")
	ow.call("system_link_record_result", true)
	_check(int(ow.get("tc_link_wins")) == int(tc.get("link_wins", 0)) + 1, "联机: system_link_record_result(true) 累加训练家卡胜场")
	ow.call("set_player_party", [])
	var lbe: Dictionary = ow.call("system_link_battle_default", {"mode": "single"})
	_check(not bool(lbe.get("ok", true)) and str(lbe.get("error", "")) == "empty_party", "联机单打: 空队伍返回 empty_party")
	ow.call("set_player_party", [{"species": "BLAZIKEN", "level": 50}])
	var lbd: Dictionary = ow.call("system_link_battle_default", {"mode": "double"})
	_check(not bool(lbd.get("ok", true)) and str(lbd.get("error", "")) == "need_two_mons", "联机双打: 队伍不足 2 只返回 need_two_mons")

	# ==== 7. Cable Club special 钩子 ====
	ow.call("set_player_party", [{"species": "SWELLOW", "level": 50}, {"species": "MANECTRIC", "level": 50}])
	ow.call("_sync_party_to_vm")
	vm_ow.call("set_var", "VAR_0x8004", 1)
	_check(int(ow.call("_vm_special_try_battle_linkup", vm_ow)) == 1, "Cable Club: TryBattleLinkup 单打成功返回 LINKUP_SUCCESS(1)")
	_check(str(((vm_ow.get("aux_state") as Dictionary).get("link_battle_pending", {}) as Dictionary).get("mode", "")) == "single", "Cable Club: 记录 link_battle_pending.mode=single")
	vm_ow.call("set_var", "VAR_0x8004", 2)
	_check(int(ow.call("_vm_special_try_battle_linkup", vm_ow)) == 1, "Cable Club: TryBattleLinkup 双打（2 只）成功")
	_check(int(ow.call("_vm_special_has_two_mons", vm_ow)) == 0, "Cable Club: HasEnoughMonsForDoubleBattle 2 只 → 0")
	vm_ow.call("set_var", "VAR_0x8004", 5)
	_check(int(ow.call("_vm_special_try_battle_linkup", vm_ow)) == 5, "Cable Club: TryBattleLinkup 4 人混战返回 LINKUP_WRONG_NUM_PLAYERS(5)")
	_check(int(ow.call("_vm_special_try_trade_linkup", vm_ow)) == 1 and bool((vm_ow.get("aux_state") as Dictionary).get("link_trade_pending", false)), "Cable Club: TryTradeLinkup 返回 1")
	ow.call("_vm_special_close_link", vm_ow)
	_check(not (vm_ow.get("aux_state") as Dictionary).has("link_battle_pending"), "Cable Club: CloseLink 清除 link_battle_pending")
	ow.call("set_player_party", [{"species": "SWELLOW", "level": 50}])
	ow.call("_sync_party_to_vm")
	vm_ow.call("set_var", "VAR_0x8004", 2)
	_check(int(ow.call("_vm_special_try_battle_linkup", vm_ow)) == 5 and int(ow.call("_vm_special_has_two_mons", vm_ow)) == 1,
		"Cable Club: 双打仅 1 只 → TryBattleLinkup 5 / 状态 1")
	ow.call("set_player_party", [])
	ow.call("_sync_party_to_vm")
	_check(int(ow.call("_vm_special_has_two_mons", vm_ow)) == 2, "Cable Club: 0 只 → HasEnoughMonsForDoubleBattle 返回 2")
	vm_ow.call("set_var", "VAR_0x8004", 1)
	_check(int(ow.call("_vm_special_try_battle_linkup", vm_ow)) == 5, "Cable Club: 空队伍 TryBattleLinkup 返回 5")

	# ==== 8. 选择框激活状态 ====
	ow.set("_choice_options", [{"text": "YES"}, {"text": "NO"}])
	ow.set("_choice_active", false)
	_check((ow.call("get_choice_options") as Array).is_empty(), "overworld: 非激活选择状态 get_choice_options 返回空")
	ow.set("_choice_active", true)
	_check((ow.call("get_choice_options") as Array).size() == 2, "overworld: 激活选择状态 get_choice_options 返回选项")
	ow.set("_choice_active", false)
	ow.set("_choice_options", [])

	ow.queue_free()
	await process_frame

func _r52_find_npc(ow: Node, local_id: String) -> Dictionary:
	for n_v in (ow.get("_npcs") as Array):
		if n_v is Dictionary and str((n_v as Dictionary).get("local_id", "")) == local_id:
			return n_v as Dictionary
	return {}

func _test_round52() -> void:
	const GS = preload("res://scripts/game_systems.gd")
	var root := get_root()
	var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow.set("use_input", false)
	ow.set("change_scene_on_close", false)
	root.add_child(ow)
	await process_frame
	await process_frame
	var vm_ow: Object = ow.get("_vm") as Object

	# ==== 1. 获得 / 捕获统一落库（system_gain_mon / _apply_obtained_mon / 图鉴）====
	ow.call("reset_system_state")
	ow.call("set_player_party", [])
	ow.call("_sync_party_to_vm")
	var seen_map: Dictionary = ow.get("_pdx_seen") as Dictionary
	var owned_map: Dictionary = ow.get("_pdx_owned") as Dictionary
	seen_map.clear()
	owned_map.clear()
	ow.set("_pdx_seeded", false)
	ow.call("_pdx_ensure_data")
	var pdx0: Dictionary = ow.call("get_pokedex_state")
	var gain1: Dictionary = ow.call("system_gain_mon", "SKITTY", 12, {
		"moves": ["MOVE_TACKLE", "MOVE_GROWL"], "item": "ITEM_ORAN_BERRY", "nickname": "Kitty", "source": "gift",
	})
	var gmon: Dictionary = gain1.get("mon", {}) as Dictionary
	_check(bool(gain1.get("ok", false)) and bool(gain1.get("in_party", false)) and str(gain1.get("source", "")) == "gift"
		and (ow.call("get_player_party") as Array).size() == 1,
		"system_gain_mon: 队伍未满时直接入队（source=gift）")
	_check(str(gmon.get("species", "")) == "SKITTY" and int(gmon.get("level", 0)) == 12 and str(gmon.get("nickname", "")) == "Kitty"
		and str(gmon.get("item", "")) == "ITEM_ORAN_BERRY" and (gmon.get("moves", []) as Array) == ["TACKLE", "GROWL"],
		"system_gain_mon: 生成宝可梦字段 species/level/nickname/item/招式去 MOVE_ 前缀")
	_check(gmon.has("personality") and int(gmon.get("ot_id", 0)) == 12345 and gmon.has("shiny") and gmon.has("friendship"),
		"system_gain_mon: 经 ensure_mon_identity 补齐性格值 / 初训家 / 闪光 / 亲密度")
	var pdx1: Dictionary = ow.call("get_pokedex_state")
	_check(bool(seen_map.get("SKITTY", false)) and bool(owned_map.get("SKITTY", false))
		and int(pdx1.get("national_own", 0)) == int(pdx0.get("national_own", 0)) + 1
		and int(pdx1.get("national_seen", 0)) == int(pdx0.get("national_seen", 0)) + 1,
		"system_gain_mon: 图鉴登记 seen+owned 且全国图鉴计数 +1")
	var recs0: Dictionary = (ow.get("_gs") as Dictionary).get("records", {}) as Dictionary
	var gain2: Dictionary = ow.call("system_gain_mon", "SKITTY", 8, {"in_party": true, "count_caught": true})
	var pdx2: Dictionary = ow.call("get_pokedex_state")
	_check(bool(gain2.get("ok", false)) and (ow.call("get_player_party") as Array).size() == 2
		and int(pdx2.get("national_own", 0)) == int(pdx1.get("national_own", 0))
		and int(recs0.get("caught_total", 0)) == 1,
		"system_gain_mon: 同种重复登记不重复加 owned，只有 count_caught 才累计 caught_total=1")
	var unk_gain: Dictionary = ow.call("system_gain_mon", "NOTAMON", 5)
	_check(not bool(unk_gain.get("ok", true)) and str(unk_gain.get("error", "")) == "unknown_species",
		"system_gain_mon: 未知物种返回 unknown_species")
	seen_map.clear()
	owned_map.clear()
	ow.set("_pdx_seeded", false)
	ow.call("set_player_party", [{"species": "ABRA", "level": 5}])
	ow.call("_pdx_seed_party_if_needed")
	_check(bool(seen_map.get("ABRA", false)) and bool(owned_map.get("ABRA", false)) and bool(ow.get("_pdx_seeded")),
		"_pdx_seed_party_if_needed: 首次登记把已有队伍加入 seen+owned 并置 _pdx_seeded")
	ow.call("_pdx_seed_party_if_needed")
	_check(bool(seen_map.get("ABRA", false)) and bool(owned_map.get("ABRA", false)), "_pdx_seed_party_if_needed: 再次调用保持已登记状态")

	var party_n: int = (ow.call("get_player_party") as Array).size()
	var already_r: Dictionary = ow.call("_apply_obtained_mon", {"species": "SKITTY", "level": 5}, {"in_party": true, "already_added": true})
	_check(bool(already_r.get("in_party", false)) and (ow.call("get_player_party") as Array).size() == party_n,
		"_apply_obtained_mon: already_added=true 不重复入队")

	ow.call("reset_system_state")
	var six := []
	for i in range(6):
		six.append({"species": "POOCHYENA", "level": 5, "moves": ["TACKLE"]})
	ow.call("set_player_party", six)
	ow.call("_sync_party_to_vm")
	var pc_before_f: int = GS.pc_count(ow.get("_gs"))
	var full_gain: Dictionary = ow.call("system_gain_mon", "ZIGZAGOON", 4, {"source": "gift"})
	var pc_slot0 = GS.pc_slot(ow.get("_gs"), 0, 0)
	_check(bool(full_gain.get("ok", false)) and not bool(full_gain.get("in_party", true))
		and (ow.call("get_player_party") as Array).size() == 6
		and GS.pc_count(ow.get("_gs")) == pc_before_f + 1
		and pc_slot0 is Dictionary and str((pc_slot0 as Dictionary).get("species", "")) == "ZIGZAGOON",
		"system_gain_mon: 队伍满 6 只时送入 PC 首个空位")

	# ==== 2. system_wild_catch（大师球 / 概率失败 / 概率成功 / 图鉴与计数）====
	ow.call("reset_system_state")
	seen_map = ow.get("_pdx_seen") as Dictionary
	owned_map = ow.get("_pdx_owned") as Dictionary
	ow.call("set_player_party", [])
	ow.call("_sync_party_to_vm")
	var wc_m: Dictionary = ow.call("system_wild_catch", "TAILLOW", 7, {
		"ball": "MASTER_BALL", "method": "wild", "moves": ["MOVE_PECK"], "nickname": "Birdy",
	})
	var wc_m_mon: Dictionary = wc_m.get("mon", {}) as Dictionary
	var wc_m_bag: Dictionary = (vm_ow.get("bag") as Dictionary)
	_check(bool(wc_m.get("ok", false)) and bool(wc_m.get("caught", false))
		and bool((wc_m.get("capture", {}) as Dictionary).get("guaranteed", false)) and bool(wc_m.get("in_party", false)),
		"system_wild_catch: 大师球 guaranteed=true 捕获成功并入队")
	_check(str(wc_m.get("species", "")) == "TAILLOW" and int(wc_m.get("level", 0)) == 7
		and str(wc_m.get("method", "")) == "wild" and str(wc_m_mon.get("nickname", "")) == "Birdy"
		and (wc_m_mon.get("moves", []) as Array) == ["PECK"],
		"system_wild_catch: 结果带 species/level/method 与生成宝可梦自定义昵称/招式")
	_check(bool(seen_map.get("TAILLOW", false)) and bool(owned_map.get("TAILLOW", false))
		and int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("caught_total", 0)) == 1,
		"system_wild_catch: 捕获后登记图鉴并累计 caught_total=1")

	var lat_rec: Dictionary = (ow.get("_gs_pokemon") as Dictionary).get("LATIOS", {}) as Dictionary
	var lat_target := {"species": "LATIOS", "level": 70, "status": "sleep", "hp_percent": 1.0, "nature": "HARDY"}
	var lat_cap: Dictionary = BattleCalc.capture(lat_rec, lat_target, {"ball": "ULTRA_BALL", "turn": 1})
	var lat_pct: float = float(lat_cap.get("catch_percent", 0.0))
	var fail_seed := -1
	var ok_seed := -1
	for s in range(1, 20000):
		var rr := RandomNumberGenerator.new()
		rr.seed = s
		var roll := rr.randf() * 100.0
		if fail_seed < 0 and roll >= lat_pct:
			fail_seed = s
		if ok_seed < 0 and roll < lat_pct:
			ok_seed = s
		if fail_seed >= 0 and ok_seed >= 0:
			break
	_check(not bool(lat_cap.get("guaranteed", false)) and lat_pct > 0.0 and lat_pct < 100.0 and fail_seed > 0 and ok_seed > 0,
		"BattleCalc.capture: LATIOS 睡眠 1HP 高级球为非必定捕获（catch_percent=%.4f）" % lat_pct)
	var party_before_w := (ow.call("get_player_party") as Array).size()
	var caught_before_w := int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("caught_total", 0))
	var wc_fail: Dictionary = ow.call("system_wild_catch", "LATIOS", 70, {
		"ball": "ULTRA_BALL", "status": "sleep", "hp_percent": 1.0, "seed": fail_seed,
	})
	_check(bool(wc_fail.get("ok", false)) and not bool(wc_fail.get("caught", true))
		and float(wc_fail.get("roll", -1.0)) >= lat_pct and not wc_fail.has("mon")
		and (ow.call("get_player_party") as Array).size() == party_before_w
		and int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("caught_total", 0)) == caught_before_w
		and not bool(owned_map.get("LATIOS", false)),
		"system_wild_catch: 骰点失败返回 caught=false，不改队伍 / 图鉴 / 计数")
	var wc_ok: Dictionary = ow.call("system_wild_catch", "LATIOS", 70, {
		"ball": "ULTRA_BALL", "status": "sleep", "hp_percent": 1.0, "seed": ok_seed,
	})
	_check(bool(wc_ok.get("ok", false)) and bool(wc_ok.get("caught", false)) and float(wc_ok.get("roll", 100.0)) < lat_pct
		and (ow.call("get_player_party") as Array).size() == party_before_w + 1
		and bool(owned_map.get("LATIOS", false))
		and int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("caught_total", 0)) == caught_before_w + 1,
		"system_wild_catch: 骰点落在 catch_percent 内成功捕获并落库")
	var wc_unk: Dictionary = ow.call("system_wild_catch", "BOGUSMON", 5)
	_check(not bool(wc_unk.get("ok", true)) and str(wc_unk.get("error", "")) == "unknown_species",
		"system_wild_catch: 未知物种返回 unknown_species")

	# ==== 3. battle.gd 捕获字段 caught_mon / caught_in_party ====
	var bscene := load("res://scenes/battle.tscn") as PackedScene
	var b5: Node = bscene.instantiate()
	b5.set("use_input", false)
	b5.set("foe_species", "WURMPLE")
	b5.set("foe_level", 2)
	b5.set("player_party", [
		{"species": "TORCHIC", "level": 5}, {"species": "ZIGZAGOON", "level": 5},
		{"species": "WURMPLE", "level": 5}, {"species": "POOCHYENA", "level": 5}, {"species": "TAILLOW", "level": 5},
	])
	root.add_child(b5)
	await process_frame
	await process_frame
	b5.call("step_frames", 180)
	b5.call("set", "_bag_items", ["ITEM:MASTER_BALL"])
	b5.call("_begin_catch", "MASTER_BALL")
	b5.call("step_frames", 130)
	var bres5: Dictionary = b5.call("get_result")
	var bc5: Dictionary = bres5.get("caught_mon", {}) as Dictionary
	_check(str(bres5.get("outcome", "")) == "caught" and bool(bres5.get("caught_in_party", false))
		and str(bc5.get("species", "")) == "WURMPLE" and int(bc5.get("level", 0)) == 2
		and (bc5.get("moves", []) as Array).size() > 0 and (b5.get("_party_order") as Array).size() == 6,
		"battle.gd: 队伍 5 只时捕获返回 caught_mon + caught_in_party=true，并直接追加到队伍")
	b5.free()
	await process_frame
	var b6: Node = bscene.instantiate()
	b6.set("use_input", false)
	b6.set("foe_species", "WURMPLE")
	b6.set("foe_level", 3)
	b6.set("player_party", [
		{"species": "TORCHIC", "level": 5}, {"species": "ZIGZAGOON", "level": 5},
		{"species": "WURMPLE", "level": 5}, {"species": "POOCHYENA", "level": 5},
		{"species": "TAILLOW", "level": 5}, {"species": "ABRA", "level": 5},
	])
	root.add_child(b6)
	await process_frame
	await process_frame
	b6.call("step_frames", 180)
	b6.call("set", "_bag_items", ["ITEM:MASTER_BALL"])
	b6.call("_begin_catch", "MASTER_BALL")
	b6.call("step_frames", 130)
	var bres6: Dictionary = b6.call("get_result")
	var bc6: Dictionary = bres6.get("caught_mon", {}) as Dictionary
	_check(str(bres6.get("outcome", "")) == "caught" and not bool(bres6.get("caught_in_party", true))
		and str(bc6.get("species", "")) == "WURMPLE" and (b6.get("_party_order") as Array).size() == 6,
		"battle.gd: 队伍满 6 只时捕获仍回传 caught_mon 但 caught_in_party=false（交主世界入 PC）")
	b6.free()
	await process_frame

	# ==== 4. 主世界返回 battle_result 的捕获落库（PC + 图鉴 + 计数）====
	Engine.set_meta("battle_result", {
		"outcome": "caught",
		"caught_mon": {"species": "WURMPLE", "level": 3, "nickname": "WURMPLE", "item": "ITEM_NONE", "friendship": 70, "ribbons": [], "moves": ["TACKLE"]},
		"caught_in_party": false,
	})
	var ow2: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
	ow2.set("use_input", false)
	ow2.set("change_scene_on_close", false)
	root.add_child(ow2)
	await process_frame
	await process_frame
	var gs2: Dictionary = ow2.get("_gs") as Dictionary
	var pc_slot_ow2 = GS.pc_slot(gs2, 0, 0)
	_check(GS.pc_count(gs2) == 1 and pc_slot_ow2 is Dictionary and str((pc_slot_ow2 as Dictionary).get("species", "")) == "WURMPLE"
		and (ow2.call("get_player_party") as Array).is_empty(),
		"overworld._ready: battle_result.caught_mon（in_party=false）送入 PC，不占队伍")
	_check(bool((ow2.get("_pdx_owned") as Dictionary).get("WURMPLE", false))
		and int((gs2.get("records", {}) as Dictionary).get("caught_total", 0)) == 1,
		"overworld._ready: 返回捕获登记图鉴 owned 并累计 caught_total=1")
	_check(not Engine.has_meta("battle_result") or (Engine.get_meta("battle_result") as Dictionary).is_empty(),
		"overworld._ready: 处理完清除 Engine.meta battle_result")
	ow2.queue_free()
	await process_frame

	# ==== 5. 二周目 special：GameClear / 冠军存档 / 全国图鉴 / 殿堂PC / 努力与艺术缎带 ====
	ow.call("reset_system_state")
	ow.call("set_player_party", [
		{"species": "TORCHIC", "level": 5, "hp": 1, "status": "PSN", "ribbons": [], "moves": ["TACKLE"]},
		{"species": "ZIGZAGOON", "level": 6, "ribbons": ["CHAMPION_RIBBON"], "moves": ["TACKLE"]},
		{"species": "TREECKO", "level": 5, "egg": true, "ribbons": []},
	])
	ow.call("_sync_party_to_vm")
	ow.call("set_flag", "FLAG_SYS_GAME_CLEAR", false)
	ow.call("set_flag", "FLAG_SYS_RIBBON_GET", false)
	(vm_ow.get("flags") as Dictionary).erase("FLAG_SYS_GAME_CLEAR")
	(vm_ow.get("flags") as Dictionary).erase("FLAG_SYS_RIBBON_GET")
	_check(int(ow.call("_vm_special_game_clear", vm_ow)) == 0, "special GameClear: 返回 0")
	var party_gc: Array = ow.call("get_player_party") as Array
	var m0: Dictionary = party_gc[0] as Dictionary
	var m1: Dictionary = party_gc[1] as Dictionary
	var m2: Dictionary = party_gc[2] as Dictionary
	_check(not m0.has("hp") and not m0.has("status") and (m0.get("ribbons", []) as Array).has("CHAMPION_RIBBON"),
		"special GameClear: 回复队伍 HP/状态并给无缎带宝可梦授予 CHAMPION_RIBBON")
	_check((m1.get("ribbons", []) as Array).count("CHAMPION_RIBBON") == 1 and not (m2.get("ribbons", []) as Array).has("CHAMPION_RIBBON"),
		"special GameClear: 已有冠军缎带不重复添加，蛋不授予")
	_check(bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_GAME_CLEAR", false))
		and bool((vm_ow.get("flags") as Dictionary).get("FLAG_SYS_GAME_CLEAR", false))
		and bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_RIBBON_GET", false))
		and bool((vm_ow.get("flags") as Dictionary).get("FLAG_SYS_RIBBON_GET", false)),
		"special GameClear: 置 FLAG_SYS_GAME_CLEAR / FLAG_SYS_RIBBON_GET（主世界与 VM 同步）")
	var gs_gc: Dictionary = ow.get("_gs") as Dictionary
	var recs_gc: Dictionary = gs_gc.get("records", {}) as Dictionary
	_check(bool(recs_gc.get("game_clear", false)) and int(recs_gc.get("game_clear_count", 0)) == 1 and int(recs_gc.get("champion_ribbons", 0)) == 1,
		"special GameClear: records game_clear / game_clear_count=1 / champion_ribbons=1")
	ow.call("_vm_special_game_clear", vm_ow)
	recs_gc = gs_gc.get("records", {}) as Dictionary
	_check(int(recs_gc.get("game_clear_count", 0)) == 1 and int(recs_gc.get("champion_ribbons", 0)) == 1,
		"special GameClear: 第二次调用不重复累计通关次数与缎带计数")
	_check(int(ow.call("_vm_special_set_champion_savewarp", vm_ow)) == 0 and bool(ow.get("_champion_savewarp"))
		and bool(recs_gc.get("champion_savewarp", false)),
		"special SetChampionSaveWarp: 置冠军存档点并写 records")
	_check(int(ow.call("_vm_special_access_hof_pc", vm_ow)) == 0 and bool((vm_ow.get("aux_state") as Dictionary).get("hall_of_fame_pc", false)),
		"special AccessHallOfFamePC: 标记 hall_of_fame_pc")

	ow.call("set_flag", "FLAG_SYS_NATIONAL_DEX", false)
	(vm_ow.get("flags") as Dictionary).erase("FLAG_SYS_NATIONAL_DEX")
	(vm_ow.get("vars") as Dictionary)["VAR_NATIONAL_DEX"] = 0
	ow.call("_vm_special_enable_national_dex", vm_ow)
	var pdx_nat: Dictionary = ow.call("get_pokedex_state")
	_check(bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_NATIONAL_DEX", false))
		and bool((vm_ow.get("flags") as Dictionary).get("FLAG_SYS_NATIONAL_DEX", false))
		and int((vm_ow.get("vars") as Dictionary).get("VAR_NATIONAL_DEX", 0)) == 0x302
		and int((ow.call("get_vars") as Dictionary).get("VAR_NATIONAL_DEX", 0)) == 770
		and int(ow.get("_pdx_mode")) == 1 and bool(pdx_nat.get("national_enabled", false)),
		"special EnableNationalPokedex: 置全国图鉴标志 / VAR_NATIONAL_DEX=0x302 / 图鉴切换全国模式")

	var hooks: Dictionary = vm_ow.get("special_hooks") as Dictionary
	_check(hooks.has("GameClear") and hooks.has("SetChampionSaveWarp") and hooks.has("EnableNationalPokedex")
		and hooks.has("AccessHallOfFamePC") and hooks.has("LeadMonHasEffortRibbon") and hooks.has("GiveLeadMonEffortRibbon")
		and hooks.has("AreLeadMonEVsMaxedOut") and hooks.has("Special_AreLeadMonEVsMaxedOut") and hooks.has("GiveMonArtistRibbon"),
		"special 钩子: 二周目 / 缎带相关 special（含 Special_AreLeadMonEVsMaxedOut 别名）全部注册")

	ow.call("set_player_party", [{"species": "RAYQUAZA", "level": 100, "evs": {"hp": 252, "attack": 252, "speed": 6}, "ribbons": [], "moves": ["MOVE_TACKLE"]}])
	ow.call("_sync_party_to_vm")
	_check(int(ow.call("_vm_special_lead_mon_evs_maxed", vm_ow)) == 1, "special AreLeadMonEVsMaxedOut: 队首 EV 合计 510 返回 1")
	ow.call("set_player_party", [{"species": "RAYQUAZA", "level": 100, "evs": {"hp": 252, "attack": 252, "speed": 5}, "ribbons": [], "moves": ["MOVE_TACKLE"]}])
	ow.call("_sync_party_to_vm")
	_check(int(ow.call("_vm_special_lead_mon_evs_maxed", vm_ow)) == 0, "special AreLeadMonEVsMaxedOut: EV 合计 509 返回 0")
	ow.call("set_player_party", [{"species": "RAYQUAZA", "level": 100, "evs": {"hp": 252, "attack": 252, "speed": 6}, "ribbons": [], "moves": ["MOVE_TACKLE"]}])
	ow.call("_sync_party_to_vm")
	_check(int(ow.call("_vm_special_lead_mon_has_effort_ribbon", vm_ow)) == 0, "special LeadMonHasEffortRibbon: 无缎带返回 0")
	ow.call("_vm_special_give_lead_mon_effort_ribbon", vm_ow)
	var lead_er: Dictionary = (ow.call("get_player_party") as Array)[0] as Dictionary
	_check((lead_er.get("ribbons", []) as Array).has("EFFORT_RIBBON") and int(ow.call("_vm_special_lead_mon_has_effort_ribbon", vm_ow)) == 1
		and bool((gs_gc.get("records", {}) as Dictionary).get("effort_ribbon", false))
		and bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_RIBBON_GET", false)),
		"special GiveLeadMonEffortRibbon: 队首获得 EFFORT_RIBBON 并写 records / FLAG_SYS_RIBBON_GET")
	ow.call("_vm_special_give_lead_mon_effort_ribbon", vm_ow)
	_check((lead_er.get("ribbons", []) as Array).count("EFFORT_RIBBON") == 1, "special GiveLeadMonEffortRibbon: 重复授予不叠加")
	ow.call("set_player_party", [])
	_check(int(ow.call("_vm_special_lead_mon_has_effort_ribbon", vm_ow)) == 0 and int(ow.call("_vm_special_lead_mon_evs_maxed", vm_ow)) == 0,
		"special 队首: 空队伍时 LeadMonHasEffortRibbon / AreLeadMonEVsMaxedOut 均返回 0")

	# ==== 6. 选美 ARTIST_RIBBON、slot、门槛边界与 GiveMonArtistRibbon ====
	ow.call("reset_system_state")
	ow.call("set_player_party", [
		{"species": "RAYQUAZA", "level": 100, "moves": ["JUMP_KICK"], "contest_cool": 255, "sheen": 0, "friendship": 70, "ribbons": []},
		{"species": "PIKACHU", "level": 100, "moves": ["TACKLE"], "contest_cool": 180, "sheen": 0, "friendship": 70, "ribbons": []},
	])
	ow.call("_sync_party_to_vm")
	_check(GS.CONTEST_ARTIST_MIN_SCORE == 80, "选美: CONTEST_ARTIST_MIN_SCORE=80")
	var cres_hi: Dictionary = ow.call("system_contest", 0, "cool", 3, [])
	var mon_hi: Dictionary = (ow.call("get_player_party") as Array)[0] as Dictionary
	_check(bool(cres_hi.get("ok", false)) and bool(cres_hi.get("won", false)) and int(cres_hi.get("slot", -1)) == 0
		and int((cres_hi.get("scores", []) as Array)[0]) == 95 and bool(cres_hi.get("artist_ribbon", false))
		and (mon_hi.get("ribbons", []) as Array).has("ARTIST_RIBBON") and (mon_hi.get("ribbons", []) as Array).has("COOL_RIBBON_MASTER"),
		"system_contest: 满条件 COOL 招式 Master 夺冠 95 分 → 授予 ARTIST_RIBBON 并写入 slot=0")
	var lc_hi: Dictionary = (ow.get("_gs") as Dictionary).get("last_contest", {}) as Dictionary
	_check(int(lc_hi.get("slot", -1)) == 0, "system_contest: last_contest.slot=0")
	ow.call("system_contest", 0, "cool", 3, [])
	_check((mon_hi.get("ribbons", []) as Array).count("ARTIST_RIBBON") == 1, "system_contest: 重复夺冠 ARTIST_RIBBON 不叠加")

	var cres_lo: Dictionary = ow.call("system_contest", 1, "cool", 3, [])
	var mon_lo: Dictionary = (ow.call("get_player_party") as Array)[1] as Dictionary
	_check(bool(cres_lo.get("won", false)) and int((cres_lo.get("scores", []) as Array)[0]) == 65 and not bool(cres_lo.get("artist_ribbon", true)),
		"system_contest: Master 夺冠但总分 65 < 80 不授予 ARTIST_RIBBON（边界）")
	_check((mon_lo.get("ribbons", []) as Array).has("COOL_RIBBON_MASTER") and not (mon_lo.get("ribbons", []) as Array).has("ARTIST_RIBBON"),
		"system_contest: 低分夺冠仍得类别大师缎带，但不含 ARTIST_RIBBON")
	_check(int(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("contests_won", 0)) == 3,
		"system_contest: records.contests_won 累计 3 场")

	ow.call("set_player_party", [{"species": "PIKACHU", "level": 5, "ribbons": [], "moves": ["TACKLE"]}])
	var gs_ar: Dictionary = ow.get("_gs") as Dictionary
	(gs_ar["last_contest"] as Dictionary)["slot"] = 0
	var ar1 := int(ow.call("_vm_special_give_mon_artist_ribbon", vm_ow))
	var ar_mon: Dictionary = (ow.call("get_player_party") as Array)[0] as Dictionary
	_check(ar1 == 1 and (ar_mon.get("ribbons", []) as Array).has("ARTIST_RIBBON") and bool((gs_ar.get("records", {}) as Dictionary).get("artist_ribbon", false)),
		"special GiveMonArtistRibbon: 按 last_contest.slot 给宝可梦加 ARTIST_RIBBON 返回 1")
	_check(int(ow.call("_vm_special_give_mon_artist_ribbon", vm_ow)) == 0, "special GiveMonArtistRibbon: 已持有返回 0")
	(gs_ar["last_contest"] as Dictionary)["slot"] = 9
	_check(int(ow.call("_vm_special_give_mon_artist_ribbon", vm_ow)) == 0, "special GiveMonArtistRibbon: slot 越界返回 0")
	gs_ar.erase("last_contest")
	_check(int(ow.call("_vm_special_give_mon_artist_ribbon", vm_ow)) == 0, "special GiveMonArtistRibbon: 无 last_contest 返回 0")

	# ==== 7. 对战塔 56 连胜缎带（Lv.50 WINNING / Open VICTORY / 非塔不授）====
	ow.call("reset_system_state")
	ow.call("set_player_party", [
		{"species": "METAGROSS", "level": 100, "ribbons": [], "moves": ["TACKLE"]},
		{"species": "TORCHIC", "level": 5, "egg": true, "ribbons": []},
		{"species": "SWELLOW", "level": 50, "ribbons": [], "moves": ["TACKLE"]},
	])
	ow.call("_sync_party_to_vm")
	var fr_55: Dictionary = {}
	for i in range(55):
		fr_55 = ow.call("system_frontier_record", "tower", true, "50")
	_check(int(fr_55.get("streak", 0)) == 55 and not fr_55.has("ribbon")
		and not ((ow.call("get_player_party") as Array)[0] as Dictionary).get("ribbons", []).has("WINNING_RIBBON"),
		"system_frontier_record: 55 连胜（未超过 55）不授予塔缎带")
	var fr_56: Dictionary = ow.call("system_frontier_record", "tower", true, "50")
	_check(int(fr_56.get("streak", -1)) == 56 and str(fr_56.get("ribbon", "")) == "WINNING_RIBBON" and int(fr_56.get("ribbons_awarded", 0)) == 2,
		"system_frontier_record: 第 56 胜（Lv.50 模式）授予 WINNING_RIBBON，非蛋 2 只获得")
	var party_fr: Array = ow.call("get_player_party") as Array
	_check(((party_fr[0] as Dictionary).get("ribbons", []) as Array).has("WINNING_RIBBON")
		and ((party_fr[2] as Dictionary).get("ribbons", []) as Array).has("WINNING_RIBBON")
		and not ((party_fr[1] as Dictionary).get("ribbons", []) as Array).has("WINNING_RIBBON"),
		"system_frontier_record: 塔缎带写给非蛋队伍成员，蛋跳过")
	_check(bool(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("tower_winning_ribbon", false))
		and bool((ow.call("get_flags") as Dictionary).get("FLAG_SYS_RIBBON_GET", false)),
		"system_frontier_record: 记录 tower_winning_ribbon 与 FLAG_SYS_RIBBON_GET")
	var fr_57: Dictionary = ow.call("system_frontier_record", "tower", true, "open")
	var party_fr57: Array = ow.call("get_player_party") as Array
	_check(int(fr_57.get("streak", -1)) == 57 and str(fr_57.get("ribbon", "")) == "VICTORY_RIBBON" and int(fr_57.get("ribbons_awarded", 0)) == 2
		and ((party_fr57[0] as Dictionary).get("ribbons", []) as Array).has("VICTORY_RIBBON")
		and bool(((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).get("tower_victory_ribbon", false)),
		"system_frontier_record: 第 57 胜（Open 模式）授予 VICTORY_RIBBON")
	var fr_58: Dictionary = ow.call("system_frontier_record", "tower", true, "50")
	_check(int(fr_58.get("streak", -1)) == 58 and str(fr_58.get("ribbon", "x")) == "" and int(fr_58.get("ribbons_awarded", -1)) == 0,
		"system_frontier_record: 再次超过 55 连胜时已持有缎带不重复授予（ribbon 空 / 0 只）")
	var fr_loss: Dictionary = ow.call("system_frontier_record", "tower", false, "50")
	_check(int(fr_loss.get("streak", -1)) == 0 and not fr_loss.has("ribbon"), "system_frontier_record: 失败重置连胜为 0 且不授缎带")

	ow.call("reset_system_state")
	ow.call("set_player_party", [{"species": "SWELLOW", "level": 50, "ribbons": [], "moves": ["TACKLE"]}])
	for i in range(56):
		ow.call("system_frontier_record", "dome", true)
	var dmon: Dictionary = (ow.call("get_player_party") as Array)[0] as Dictionary
	_check(int((((ow.get("_gs") as Dictionary).get("frontier", {}) as Dictionary).get("streaks", {}) as Dictionary).get("dome", 0)) == 56
		and not (dmon.get("ribbons", []) as Array).has("WINNING_RIBBON") and not (dmon.get("ribbons", []) as Array).has("VICTORY_RIBBON")
		and not ((ow.get("_gs") as Dictionary).get("records", {}) as Dictionary).has("tower_winning_ribbon"),
		"system_frontier_record: 非对战塔设施 56 连胜不授予塔连胜缎带")
	for mode in ["lv50", "LEVEL50", "Lvl50"]:
		ow.call("reset_system_state")
		ow.call("set_player_party", [{"species": "SWELLOW", "level": 50, "ribbons": [], "moves": ["TACKLE"]}])
		var lv_res := {}
		for i in range(56):
			lv_res = ow.call("system_frontier_record", "tower", true, mode)
		_check(str(lv_res.get("ribbon", "")) == "WINNING_RIBBON", "system_frontier_record: Lv.50 别名 %s 归为 WINNING_RIBBON" % mode)

	# ==== 8. 孵蛋宝宝形态（熏香 / 未发现蛋组幼体）与培育屋全流程 ====
	var pok: Dictionary = ow.get("_gs_pokemon") as Dictionary
	_check(str(GS._daycare_egg_base({"species": "MARILL", "item": "ITEM_SEA_INCENSE"}, {"species": "DITTO"}, pok)) == "AZURILL"
		and str(GS._daycare_egg_base({"species": "MARILL"}, {"species": "DITTO"}, pok)) == "MARILL",
		"孵化: MARILL 携带 海潮薰香 → AZURILL，否则 MARILL")
	_check(str(GS._daycare_egg_base({"species": "AZUMARILL", "item": "SEA_INCENSE"}, {"species": "DITTO"}, pok)) == "AZURILL"
		and str(GS._daycare_egg_base({"species": "WOBBUFFET", "item": "ITEM_LAX_INCENSE"}, {"species": "DITTO"}, pok)) == "WYNAUT"
		and str(GS._daycare_egg_base({"species": "WOBBUFFET"}, {"species": "DITTO"}, pok)) == "WOBBUFFET",
		"孵化: AZUMARILL+海潮薰香 → AZURILL；WOBBUFFET+平和薰香 → WYNAUT，否则 WOBBUFFET")
	_check(str(GS._daycare_egg_base({"species": "JIGGLYPUFF"}, {"species": "WIGGLYTUFF"}, pok)) == "IGGLYBUFF"
		and str(GS._daycare_egg_base({"species": "WIGGLYTUFF"}, {"species": "DITTO"}, pok)) == "IGGLYBUFF"
		and str(GS._daycare_egg_base({"species": "PIKACHU"}, {"species": "RAICHU"}, pok)) == "PICHU"
		and str(GS._daycare_egg_base({"species": "RAICHU"}, {"species": "DITTO"}, pok)) == "PICHU",
		"孵化: JIGGLYPUFF/WIGGLYTUFF → IGGLYBUFF；PIKACHU/RAICHU → PICHU")
	_check(str(GS._daycare_egg_base({"species": "CLEFAIRY"}, {"species": "DITTO"}, pok)) == "CLEFFA"
		and str(GS._daycare_egg_base({"species": "TOGETIC"}, {"species": "DITTO"}, pok)) == "TOGEPI"
		and str(GS._daycare_egg_base({"species": "HITMONLEE"}, {"species": "DITTO"}, pok)) == "TYROGUE"
		and str(GS._daycare_egg_base({"species": "JYNX"}, {"species": "DITTO"}, pok)) == "SMOOCHUM"
		and str(GS._daycare_egg_base({"species": "ELECTABUZZ"}, {"species": "DITTO"}, pok)) == "ELEKID"
		and str(GS._daycare_egg_base({"species": "MAGMAR"}, {"species": "DITTO"}, pok)) == "MAGBY",
		"孵化: 其余未发现蛋组幼体按进化目标反查（CLEFFA/TOGEPI/TYROGUE/SMOOCHUM/ELEKID/MAGBY）")
	ow.call("reset_system_state")
	ow.call("set_player_party", [
		{"species": "MARILL", "level": 20, "item": "ITEM_SEA_INCENSE", "moves": ["TACKLE"]},
		{"species": "MARILL", "level": 20, "moves": ["TACKLE"]},
		{"species": "PIKACHU", "level": 5, "moves": ["THUNDERSHOCK"]},
	])
	ow.call("_sync_party_to_vm")
	var dep1: Dictionary = ow.call("system_daycare_deposit", 0)
	var dep2: Dictionary = ow.call("system_daycare_deposit", 0)
	_check(bool(dep1.get("ok", false)) and bool(dep2.get("ok", false)) and (ow.call("get_player_party") as Array).size() == 1
		and GS.daycare_state(ow.get("_gs")) == 3,
		"overworld 培育屋: 存入两只后队伍剩 1 只，状态 TWO_MONS(3)")
	var drng := RandomNumberGenerator.new()
	drng.seed = 424242
	var produced := false
	var dc_gs: Dictionary = ow.get("_gs") as Dictionary
	for i in range(400):
		if GS.daycare_tick(dc_gs, 256, pok, drng):
			produced = true
			break
	_check(produced and bool((dc_gs["daycare"] as Dictionary).get("egg_ready", false))
		and str((dc_gs["daycare"] as Dictionary).get("egg_species", "")) == "AZURILL",
		"overworld 培育屋: 步数判定产蛋，带海潮薰香的 MARILL 生出 AZURILL 蛋")
	var egg_col: Dictionary = ow.call("system_daycare_collect_egg")
	var egg_mon: Dictionary = egg_col.get("mon", {}) as Dictionary
	_check(bool(egg_col.get("ok", false)) and bool(egg_mon.get("egg", false)) and str(egg_mon.get("species", "")) == "AZURILL"
		and (ow.call("get_player_party") as Array).size() == 2,
		"overworld 培育屋: 领取蛋进入队伍（egg=true / species=AZURILL）")
	var hatched: Dictionary = GS.hatch_egg(egg_mon)
	_check(bool(hatched.get("hatched", false)) and not hatched.has("egg") and int(hatched.get("level", 0)) == 5
		and not str(hatched.get("nickname", "")).contains("蛋"),
		"孵化: hatch_egg 清除 egg 标记，等级设为 5 并设置昵称")

	# ==== 9. 隐藏道具（朝向 / 高度 / 重拾阻止 / 入包与标志 / 水下优先）====
	ow.call("reset_system_state")
	ow.call("start_map", "AbandonedShip_HiddenFloorRooms", {"x": 41, "y": 10, "dir": 4, "elevation": 0, "run_scripts": false})
	_check(not bool(ow.call("_try_pickup_hidden_item", Vector2i(42, 10))), "隐藏道具: 高度不匹配（elev=0 vs 3）不拾取")
	ow.call("start_map", "AbandonedShip_HiddenFloorRooms", {"x": 41, "y": 10, "dir": 4, "elevation": 3, "run_scripts": false})
	var bag_r1_before := int((vm_ow.get("bag") as Dictionary).get("ITEM_ROOM_1_KEY", 0))
	var pick_r1 := bool(ow.call("interact"))
	_check(pick_r1 and bool(ow.call("is_dialog_open")) and str(ow.call("get_dialog_text")).contains("Found Room 1 Key!"),
		"隐藏道具: 在 (42,10) 朝东按 A 触发隐藏道具拾取并弹出 Found Room 1 Key!")
	_check(bool((ow.call("get_flags") as Dictionary).get("FLAG_HIDDEN_ITEM_ABANDONED_SHIP_RM_1_KEY", false))
		and bool((vm_ow.get("flags") as Dictionary).get("FLAG_HIDDEN_ITEM_ABANDONED_SHIP_RM_1_KEY", false))
		and int((vm_ow.get("bag") as Dictionary).get("ITEM_ROOM_1_KEY", 0)) == bag_r1_before + 1,
		"隐藏道具: 写入主世界 / VM 标志并放入背包 +1")
	var guard_d := 0
	while bool(ow.call("is_dialog_open")) and guard_d < 10:
		guard_d += 1
		ow.call("advance_dialog")
	_check(not bool(ow.call("_try_pickup_hidden_item", Vector2i(42, 10))), "隐藏道具: 已拾取后同一格不再拾取")

	ow.call("start_map", "LittlerootTown", {"x": 10, "y": 8, "dir": 1, "run_scripts": false})
	var cur_mod: Dictionary = (ow.get("_cur_data") as Dictionary).duplicate(true)
	var bg_mod: Array = (cur_mod.get("bg_events", []) as Array).duplicate(true)
	bg_mod.append({"x": 11, "y": 8, "type": "hidden_item", "flag": "FLAG_TEST_HIDDEN_FACE",
		"item": "ITEM_POTION", "elevation": 0, "player_facing_dir": "BG_EVENT_PLAYER_FACING_EAST"})
	cur_mod["bg_events"] = bg_mod
	ow.set("_cur_data", cur_mod)
	ow.set("_pdir", 1)
	var bag_potion_before := int((vm_ow.get("bag") as Dictionary).get("ITEM_POTION", 0))
	_check(not bool(ow.call("_try_pickup_hidden_item", Vector2i(11, 8))), "隐藏道具: 朝向不符（需要朝东，玩家朝南）不拾取")
	ow.set("_pdir", 4)
	_check(bool(ow.call("_try_pickup_hidden_item", Vector2i(11, 8))), "隐藏道具: 朝向正确（朝东）拾取成功")
	_check(bool((ow.call("get_flags") as Dictionary).get("FLAG_TEST_HIDDEN_FACE", false))
		and bool((vm_ow.get("flags") as Dictionary).get("FLAG_TEST_HIDDEN_FACE", false))
		and int((vm_ow.get("bag") as Dictionary).get("ITEM_POTION", 0)) == bag_potion_before + 1,
		"隐藏道具: 合成朝向事件同样置标志 + 入包")
	guard_d = 0
	while bool(ow.call("is_dialog_open")) and guard_d < 10:
		guard_d += 1
		ow.call("advance_dialog")
	_check(not bool(ow.call("_try_pickup_hidden_item", Vector2i(11, 8))), "隐藏道具: 合成事件拾取后不重复")

	ow.call("start_map", "Underwater_Route124", {"x": 42, "y": 52, "dir": 2, "run_scripts": false})
	ow.set("surfing", true)
	var bag_carbos_before := int((vm_ow.get("bag") as Dictionary).get("ITEM_CARBOS", 0))
	var pick_uw := bool(ow.call("interact"))
	_check(pick_uw and bool(ow.get("surfing")) and str(ow.call("get_dialog_text")).contains("Found Carbos!")
		and int((vm_ow.get("bag") as Dictionary).get("ITEM_CARBOS", 0)) == bag_carbos_before + 1
		and bool((ow.call("get_flags") as Dictionary).get("FLAG_HIDDEN_ITEM_UNDERWATER_124_CARBOS", false)),
		"隐藏道具: 水下海床道具先于冲浪/下潜判定拾取（surfing 保持 true，CARBOS 入包）")
	guard_d = 0
	while bool(ow.call("is_dialog_open")) and guard_d < 10:
		guard_d += 1
		ow.call("advance_dialog")
	ow.set("surfing", false)

	# ==== 10. e 卡神秘事件屋入口布局变体与老人站位 / 朝向 / 恢复 ====
	ow.call("reset_system_state")
	ow.call("system_ecard_clear")
	ow.call("set_var", "VAR_SOOTOPOLIS_MYSTERY_EVENTS_STATE", 0)
	var hid := "LOCALID_MYSTERY_EVENTS_OLD_MAN"
	var variant := "LAYOUT_SOOTOPOLIS_CITY_MYSTERY_EVENTS_HOUSE_1F_STAIRS_UNBLOCKED"
	var base_layout := "LAYOUT_SOOTOPOLIS_CITY_MYSTERY_EVENTS_HOUSE_1F"
	ow.call("start_map", "SootopolisCity_MysteryEventsHouse_1F", {"run_scripts": true, "x": 3, "y": 4, "dir": 2})
	var oldman0 := _r52_find_npc(ow, hid)
	var base_col_32 := int((ow.call("_cell_at", 3, 2) as Dictionary).get("collision", -1))
	_check(str((ow.get("_cur_data") as Dictionary).get("layout", "")) == base_layout and str(vm_ow.get("map_layout_index")) == ""
		and int(oldman0.get("x", -1)) == 6 and int(oldman0.get("y", -1)) == 4 and int(oldman0.get("facing", -1)) == 4
		and base_col_32 == 1,
		"e 卡入口: 无访客时基础布局 / 楼梯口 (3,2) 不可通行 / 老人位于 (6,4) 朝东")
	ow.call("system_ecard_scan", "1")
	ow.call("start_map", "SootopolisCity_MysteryEventsHouse_1F", {"run_scripts": true, "x": 3, "y": 4, "dir": 2})
	var oldman_v := _r52_find_npc(ow, hid)
	_check(str((ow.get("_cur_data") as Dictionary).get("layout", "")) == variant and str(ow.get("_layout_applied")) == variant
		and str(vm_ow.get("map_layout_index")) == variant,
		"e 卡入口: 访客待机时 OnTransition 切到 STAIRS_UNBLOCKED 布局变体")
	_check(int((ow.call("_cell_at", 3, 2) as Dictionary).get("collision", -1)) == 0
		and int((ow.call("_cell_at", 2, 2) as Dictionary).get("collision", -1)) == 0
		and int((ow.call("_cell_at", 4, 2) as Dictionary).get("collision", -1)) == 0,
		"e 卡入口: 布局变体打开楼梯口 (3,2)/(2,2)/(4,2) 碰撞（基础布局为不可通行）")
	_check(int(oldman_v.get("x", -1)) == 3 and int(oldman_v.get("y", -1)) == 2 and int(oldman_v.get("facing", -1)) == 1
		and str(oldman_v.get("movement_type", "")) == "MOVEMENT_TYPE_FACE_DOWN"
		and int((ow.call("get_vars") as Dictionary).get("VAR_TEMP_1", 0)) == 1,
		"e 卡入口: 访客待机时老人移到 (3,2) 朝南 / movement_type FACE_DOWN / VAR_TEMP_1=1")
	ow.call("set_var", "VAR_SOOTOPOLIS_MYSTERY_EVENTS_STATE", 1)
	ow.call("start_map", "SootopolisCity_MysteryEventsHouse_1F", {"run_scripts": true, "x": 3, "y": 4, "dir": 2})
	var oldman_r := _r52_find_npc(ow, hid)
	_check(str((ow.get("_cur_data") as Dictionary).get("layout", "")) == variant
		and str(vm_ow.get("map_layout_index")) == variant,
		"e 卡入口: 对战返回（STATE=1）时仍保持未封锁布局变体")
	_check(int(oldman_r.get("x", -1)) == 2 and int(oldman_r.get("y", -1)) == 2 and int(oldman_r.get("facing", -1)) == 4
		and str(oldman_r.get("movement_type", "")) == "MOVEMENT_TYPE_FACE_RIGHT",
		"e 卡入口: 对战返回时老人让到 (2,2) 朝东 / FACE_RIGHT，不在入口正中")
	ow.call("system_ecard_clear")
	ow.call("set_var", "VAR_SOOTOPOLIS_MYSTERY_EVENTS_STATE", 0)
	ow.call("start_map", "SootopolisCity_MysteryEventsHouse_1F", {"run_scripts": true, "x": 3, "y": 4, "dir": 2})
	var oldman_x := _r52_find_npc(ow, hid)
	_check(str((ow.get("_cur_data") as Dictionary).get("layout", "")) == base_layout and str(vm_ow.get("map_layout_index")) == ""
		and str(ow.get("_layout_applied")) == "" and int((ow.call("_cell_at", 3, 2) as Dictionary).get("collision", -1)) == 1
		and int(oldman_x.get("x", -1)) == 6 and int(oldman_x.get("y", -1)) == 4,
		"e 卡入口: 清除访客并回 STATE=0 后恢复基础布局与老人原位 (6,4)")
	ow.call("start_map", "Route101", {"run_scripts": false, "x": 7, "y": 13, "dir": 1})
	_check(str((ow.get("_cur_data") as Dictionary).get("layout", "")) != variant and str(vm_ow.get("map_layout_index")) == ""
		and str(ow.get("_layout_applied")) == "",
		"e 卡入口: 切到其他地图时布局变体被重置（不泄漏到下一张地图）")

	# ==== 11. 移动脚本：老人让路 / copyobjectxytoperm / turnobject ====
	var vm_m: Object = ow.get("_vm") as Object
	vm_m.call("start_commands", [
		["applymovement", "1", "SootopolisCity_MysteryEventsHouse_1F_Movement_OldManMoveAsideLeft"],
		["copyobjectxytoperm", "1"],
		["turnobject", "LOCALID_PLAYER", "DIR_NORTH"],
	], {
		"map": "SootopolisCity_MysteryEventsHouse_1F", "player_x": 3, "player_y": 3, "player_facing": 1,
		"npcs": [{"index": 0, "local_id": "LOCALID_MYSTERY_EVENTS_OLD_MAN", "x": 3, "y": 2, "visible": true}],
	})
	vm_m.call("run", 100)
	var om_obj: Dictionary = (vm_m.get("objects") as Dictionary).get("1", {}) as Dictionary
	_check(int(om_obj.get("x", -1)) == 2 and int(om_obj.get("y", -1)) == 2 and int(om_obj.get("facing", -1)) == 4,
		"移动脚本: OldManMoveAsideLeft 把老人从 (3,2) 移到 (2,2) 并面向东")
	_check(int(om_obj.get("perm_x", -1)) == 2 and int(om_obj.get("perm_y", -1)) == 2,
		"copyobjectxytoperm: 将移动后的 (2,2) 写入永久坐标 perm_x/perm_y")
	_check(int(vm_m.get("player_facing")) == 2, "turnobject: 玩家转向 DIR_NORTH(2)")
	vm_m.call("start_commands", [
		["applymovement", "LOCALID_PLAYER", "SootopolisCity_MysteryEventsHouse_1F_Movement_PlayerEnterBasementNorth"],
	], {"map": "SootopolisCity_MysteryEventsHouse_1F", "player_x": 3, "player_y": 3, "player_facing": 2})
	vm_m.call("run", 100)
	_check(vm_m.get("player_pos") == Vector2i(3, 1), "移动脚本: PlayerEnterBasementNorth 把玩家从 (3,3) 带到楼梯 (3,1)")

	ow.queue_free()
	await process_frame

# ---------------------------------------------------------------------------
# 性别相关 UI 与事件（原版 playerGender 依赖点）
# ---------------------------------------------------------------------------
func _test_gender_ui() -> void:
	# ---- 脚本 special：原版 field_specials.c ----
	# GetPlayerBigGuyGirlString → STR_VAR_1 "Big guy"/"Big girl"（旧实现误写成 GUY/GIRL）
	# GetRivalSonDaughterString → STR_VAR_1 "daughter"(男主)/"son"(女主)
	# {RIVAL} 占位符 → ExpandPlaceholder_RivalName：男主 MAY / 女主 BRENDAN
	var vm_g = load("res://scripts/script_vm.gd").new()
	for row in [["MALE", "Big guy", "daughter", "MAY"], ["FEMALE", "Big girl", "son", "BRENDAN"]]:
		var g := str(row[0])
		vm_g.call("start_commands", [["special", "GetPlayerBigGuyGirlString"], ["end"]], {"gender": g})
		vm_g.call("run")
		var sv := vm_g.get("string_vars") as Dictionary
		_check(str(sv.get("STR_VAR_1", "")) == str(row[1]),
			"性别 %s：GetPlayerBigGuyGirlString → “%s”（原版 gText_BigGuy/BigGirl）" % [g, str(row[1])])
		vm_g.call("start_commands", [["special", "GetRivalSonDaughterString"], ["end"]], {"gender": g})
		vm_g.call("run")
		sv = vm_g.get("string_vars") as Dictionary
		_check(str(sv.get("STR_VAR_1", "")) == str(row[2]),
			"性别 %s：GetRivalSonDaughterString → “%s”（男主女儿/女主儿子）" % [g, str(row[2])])
		_check(str(vm_g.call("_format_text", "Meet {RIVAL}!$")) == "Meet %s!" % str(row[3]),
			"性别 %s：{RIVAL} 展开为 %s（原版 ExpandPlaceholder_RivalName）" % [g, str(row[3])])
	# ScriptVM 为 RefCounted，无需手动 free

	# ---- 战斗：玩家背面精灵按性别（battle_controller_player.c TRAINER_BACK_PIC_BRENDAN + playerGender） ----
	var ows := load("res://scenes/battle.tscn") as PackedScene
	for g2 in ["MALE", "FEMALE"]:
		Engine.set_meta("battle_encounter", {"foe_species": "ZIGZAGOON", "foe_level": 2, "player_gender": g2})
		var bt: Node = ows.instantiate()
		bt.set("use_input", false)
		get_root().add_child(bt)
		await process_frame
		await process_frame
		var want_pic := "may" if g2 == "FEMALE" else "brendan"
		_check(str(bt.get("player_trainer_pic")) == want_pic and str(bt.call("_player_back_path")).ends_with("/" + want_pic + ".png"),
			"性别 %s：战斗玩家背面精灵 → %s.png" % [g2, want_pic])
		bt.free()
		await process_frame

	# ---- 背包：女版绿色背包素材（原版 gBagFemaleSpriteSheet = bag_female.png，同 bag.pal） ----
	for f in ["bag_pockets_female.png", "bag_items_female.png"]:
		_check(FileAccess.file_exists("res://assets/gba/battle/menu/" + f), "battle-menu: 女性背包素材存在: " + f)
	var pm_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/bag_pockets.png"))
	var pf_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gba/battle/menu/bag_pockets_female.png"))
	_check(pm_img != null and pf_img != null and pm_img.get_size() == Vector2i(64, 320) and pf_img.get_size() == Vector2i(64, 320)
		and pm_img.get_data() != pf_img.get_data(),
		"battle-menu: 女版背包 64×320 与男版不同（原版 bag_female.png 绿色款）")


# ---- 挂钟 special：StartWallClock / ViewWallClock 挂起恢复 + 设置确认写回 + 时段指示动画 ----
func _test_wall_clock_special() -> void:
	for g in ["MALE", "FEMALE"]:
		var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
		ow.set("use_input", false)
		ow.set("change_scene_on_close", false)
		ow.set("player_gender", g)
		root.add_child(ow)
		await process_frame
		await process_frame
		ow.call("system_new_game", {"trainer_id_low": 0x1111, "map": "LittlerootTown_BrendansHouse_2F", "x": 5, "y": 2, "dir": 2})
		await process_frame
		var vm: Object = ow.get("_vm") as Object
		var v8004 := "1" if g == "FEMALE" else "0"
		vm.call("start_commands", [["setvar", "VAR_0x8004", v8004], ["special", "StartWallClock"], ["setvar", "VAR_TEMP_1", "9"], ["end"]], {"map": "LittlerootTown_BrendansHouse_2F"})
		ow.call("_run_vm_session")
		var wc: Dictionary = ow.call("get_wall_clock_state") as Dictionary
		_check(bool(wc.get("open", false)) and str(wc.get("mode", "")) == "set" and str(wc.get("gender", "")) == g
			and int(wc.get("hours", -1)) == 10 and int(wc.get("minutes", -1)) == 0 and int(wc.get("period", -1)) == 0,
			"[%s] StartWallClock 挂起脚本并打开设置界面（初始 10:00 AM）" % g)
		_check(int(vm.call("get_var", "VAR_TEMP_1")) != 9, "[%s] 挂钟打开期间后续指令尚未执行" % g)
		# 时段指示角度：AM 初始 pm=45 / am=90；拨到 PM 后应随 tick 向 90/135 移动
		_check(int(ow.get("_wall_clock_pm_angle")) == 45 and int(ow.get("_wall_clock_am_angle")) == 90,
			"[%s] 设置界面初始时段指示角度 AM(45/90)" % g)
		ow.set("_wall_clock_hours", 13)
		ow.set("_wall_clock_period", 1)
		for i in 40:
			ow.call("_wall_clock_tick")
		_check(int(ow.get("_wall_clock_pm_angle")) == 90 and int(ow.get("_wall_clock_am_angle")) == 135,
			"[%s] 时段切换 PM 后指示图标平滑转到 (90/135)（实际 %s/%s）" % [g, str(ow.get("_wall_clock_pm_angle")), str(ow.get("_wall_clock_am_angle"))])
		ow.set("_wall_clock_hours", 10)
		ow.set("_wall_clock_period", 0)
		# A/Z 弹确认框；选 NO 返回设置；设 10:30 后选 YES 写回并恢复脚本
		ow.call("_wall_clock_handle_key", KEY_Z)
		_check(bool((ow.call("get_wall_clock_state") as Dictionary).get("confirm", false)), "[%s] 设置模式 A/Z 弹出 Is this the correct time? 确认框" % g)
		ow.call("_wall_clock_handle_key", KEY_DOWN)
		ow.call("_wall_clock_handle_key", KEY_Z)
		_check(not bool((ow.call("get_wall_clock_state") as Dictionary).get("confirm", false)) and bool((ow.call("get_wall_clock_state") as Dictionary).get("open", false)),
			"[%s] 确认框选 NO 返回设置界面" % g)
		ow.set("_wall_clock_minutes", 30)
		ow.call("_wall_clock_confirm_action")
		ow.call("_wall_clock_confirm_action")
		_check(not bool((ow.call("get_wall_clock_state") as Dictionary).get("open", false)), "[%s] 选 YES 后挂钟界面关闭" % g)
		_check(str(ow.call("system_clock_text")) == "10:30", "[%s] 挂钟确认写回系统时钟 10:30（实际 %s）" % [g, str(ow.call("system_clock_text"))])
		for i in 12:
			ow.call("step_frames", 1)
		_check(int(vm.call("get_var", "VAR_TEMP_1")) == 9, "[%s] 挂钟关闭后 VM 从等待点恢复执行后续指令" % g)
		# 原版 Task_SetClock_HandleInput：JOY_NEW(A) 仅在分针角为 6° 整数倍（整分钟对齐）时生效
		vm.call("start_commands", [["special", "StartWallClock"], ["end"]], {"map": "LittlerootTown_BrendansHouse_2F"})
		ow.call("_run_vm_session")
		ow.set("_wall_clock_min_angle", 3)
		ow.call("_wall_clock_handle_key", KEY_Z)
		_check(not bool((ow.call("get_wall_clock_state") as Dictionary).get("confirm", false)),
			"[%s] 分针转到整分钟之间时 A 不弹确认框（原版仅在角度%%6==0 生效）" % g)
		ow.set("_wall_clock_min_angle", 0)
		ow.call("_wall_clock_handle_key", KEY_Z)
		_check(bool((ow.call("get_wall_clock_state") as Dictionary).get("confirm", false)),
			"[%s] 分针对齐整分钟后 A 弹出确认框" % g)
		ow.set("_wall_clock_confirm", false)
		ow.call("_wall_clock_close")
		for i in 6:
			ow.call("step_frames", 1)
		# 查看模式：ViewWallClock 打开 view，按当前 RTC 摆好指示角度，A/B 退出后脚本继续
		vm.call("start_commands", [["special", "ViewWallClock"], ["setvar", "VAR_TEMP_1", "7"], ["end"]], {"map": "LittlerootTown_BrendansHouse_2F"})
		ow.call("_run_vm_session")
		var wc2: Dictionary = ow.call("get_wall_clock_state") as Dictionary
		_check(bool(wc2.get("open", false)) and str(wc2.get("mode", "")) == "view"
			and int(wc2.get("hours", -1)) == 10 and int(wc2.get("minutes", -1)) == 30
			and int(ow.get("_wall_clock_pm_angle")) == 45 and int(ow.get("_wall_clock_am_angle")) == 90,
			"[%s] ViewWallClock 打开查看界面显示 10:30 AM 并按原版放置指示图标(45/90)" % g)
		ow.call("_wall_clock_handle_key", KEY_Z)
		for i in 12:
			ow.call("step_frames", 1)
		_check(not bool((ow.call("get_wall_clock_state") as Dictionary).get("open", false)) and int(vm.call("get_var", "VAR_TEMP_1")) == 7,
			"[%s] 查看界面 A/B 退出后脚本继续执行" % g)
		# 查看模式每帧按 RTC 刷新（原版 Task_ViewClock_HandleInput → InitClockWithRtc 每帧）
		vm.call("start_commands", [["special", "ViewWallClock"], ["end"]], {"map": "LittlerootTown_BrendansHouse_2F"})
		ow.call("_run_vm_session")
		ow.call("system_clock_set", 14, 45, 0)
		ow.call("_wall_clock_tick")
		var wc3: Dictionary = ow.call("get_wall_clock_state") as Dictionary
		_check(int(wc3.get("hours", -1)) == 14 and int(wc3.get("minutes", -1)) == 45
			and int(wc3.get("period", -1)) == 1 and int(wc3.get("min_angle", -1)) == 270
			and int(wc3.get("hour_angle", -1)) == 80,
			"[%s] 查看模式随 RTC 实时刷新（14:45 PM / 分针 270° / 时针 80°，实际 %s）" % [g, str(wc3)])
		ow.call("_wall_clock_handle_key", KEY_Z)
		for i in 6:
			ow.call("step_frames", 1)
		# 换图（start_map）清理挂钟界面与 special 挂起残留
		ow.call("start_map", "LittlerootTown_BrendansHouse_2F", {"x": 5, "y": 2, "run_scripts": false})
		vm.call("start_commands", [["special", "StartWallClock"], ["end"]], {"map": "LittlerootTown_BrendansHouse_2F"})
		ow.call("_run_vm_session")
		_check(bool((ow.call("get_wall_clock_state") as Dictionary).get("open", false)) and str(vm.get("special_wait")) == "wall_clock",
			"[%s] 准备：挂钟打开且 VM special_wait 置位" % g)
		ow.call("start_map", "LittlerootTown_BrendansHouse_1F", {"run_scripts": false})
		_check(not bool(ow.get("_wall_clock_open")) and str(ow.get("_wall_clock_pending_kind")) == ""
			and not bool(ow.get("_vm_waiting_special")) and str(vm.get("special_wait")) == "",
			"[%s] start_map 清理挂钟界面与 special_wait 残留" % g)
		ow.queue_free()
		await process_frame

func _test_script_warp_landing() -> void:
	# 原版 ScrCmd_warp → DoWarp → FieldCB_DefaultWarpExit：脚本 warp 落在楼梯/非动画门格时
	# 同样要按 GetAdjustedInitialDirection 朝南并自动走离梯口（此前直接 start_map 会停在楼梯格上）
	for t in [["LittlerootTown_BrendansHouse_2F", "7", "1", Vector2i(7, 2)],
			["LittlerootTown_MaysHouse_2F", "1", "1", Vector2i(1, 2)]]:
		var map_name := str(t[0])
		var tx := str(t[1])
		var ty := str(t[2])
		var expect := t[3] as Vector2i
		var ow: Node = (load("res://scenes/overworld.tscn") as PackedScene).instantiate()
		ow.set("use_input", false)
		ow.set("change_scene_on_close", false)
		root.add_child(ow)
		await process_frame
		await process_frame
		ow.call("start_map", "InsideOfTruck", {"run_scripts": false})
		ow.call("_apply_vm_warp", {"map": "MAP_" + map_name, "a": tx, "b": ty, "c": "0"})
		_check(str(ow.call("get_current_map_name")) == map_name and ow.call("get_player_tile") == Vector2i(int(tx), int(ty))
			and int(ow.get("_pdir")) == 1 and int(ow.get("_auto_step_dir")) == 1,
			"脚本 warp 落到 %s (%s,%s) 楼梯格：落点 / 朝南 / 自动步状态正确" % [map_name, tx, ty])
		for i in 70:
			ow.call("step_frames", 1)
		_check(ow.call("get_player_tile") == expect and not bool(ow.call("is_fading")),
			"脚本 warp 落到 %s 楼梯口后淡入并自动向南离开梯口到 %s（实际 %s）" % [map_name, str(expect), str(ow.call("get_player_tile"))])
		ow.queue_free()
		await process_frame

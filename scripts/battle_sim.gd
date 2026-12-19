extends RefCounted

## 回合制对战模拟（第三世代绿宝石规则简化版）：基于 BattleCalc 的单次判定，
## 按回合推进先制 / 速度顺序、命中、暴击、伤害、追加效果、异常状态、能力等级、
## 天气、反射壁 / 光墙、寄生种子 / 束缚与经验升级。

const BattleCalc = preload("res://scripts/battle_calc.gd")
const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleItems = preload("res://scripts/battle_items.gd")

const SIDE_CN := {"a": "我方", "b": "敌方"}
const ALL_STATS: Array[String] = ["attack", "defense", "sp_attack", "sp_defense", "speed"]
const STAT_CN := {
	"attack": "攻击", "defense": "防御", "sp_attack": "特攻", "sp_defense": "特防",
	"speed": "速度", "accuracy": "命中", "evasion": "闪避",
}
const WEATHER_MOVES := {
	"sunny_day": "sun", "rain_dance": "rain", "sandstorm": "sandstorm", "hail": "hail",
}
const WEATHER_MOVE_CN := {
	"sunny_day": "晴天", "rain_dance": "下雨", "sandstorm": "沙暴", "hail": "冰雹",
}
const HEAL_WEATHER_RATIO := {
	"synthesis": true, "morning_sun": true, "moonlight": true,
}
const MULTI_HIT_WEIGHTS := [
	[2, 35], [3, 35], [4, 15], [5, 15],
]

static func make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if seed_value == 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	return rng

static func other_side(side: String) -> String:
	return "b" if side == "a" else "a"

static func side_label(side: String) -> String:
	return str(SIDE_CN.get(side, side))

static func move_name(moves_data: Dictionary, move_key: String) -> String:
	var mv: Dictionary = moves_data.get(move_key, {}) as Dictionary
	return str(mv.get("name", move_key))

static func move_from(battle: Dictionary, move_key: String) -> Dictionary:
	var moves_data: Dictionary = battle.get("moves_data", {}) as Dictionary
	return moves_data.get(move_key, {}) as Dictionary

## 默认招式：按升级表取当前等级已学会的最后 4 个不同招式
static func default_moves(rec: Dictionary, level: int, moves_data: Dictionary) -> Array[String]:
	var seq: Array[String] = []
	var lv := clampi(level, 1, 100)
	var learn_v = rec.get("level_up", [])
	if learn_v is Array:
		for e_v in (learn_v as Array):
			if not (e_v is Dictionary):
				continue
			var entry: Dictionary = e_v as Dictionary
			if int(entry.get("level", 0)) > lv:
				continue
			var mid := str(entry.get("move", "")).to_upper()
			if mid == "" or mid == "NONE" or not moves_data.has(mid):
				continue
			var idx := seq.find(mid)
			if idx >= 0:
				seq.remove_at(idx)
			seq.append(mid)
	var out: Array[String] = []
	if seq.size() > 4:
		for i in range(seq.size() - 4, seq.size()):
			out.append(seq[i])
	else:
		out.assign(seq)
	if out.is_empty() and moves_data.has("TACKLE"):
		out.append("TACKLE")
	return out

static func _make_mon(side: String, rec: Dictionary, mon_opts: Dictionary, moves_data: Dictionary, hp_override: int = -1) -> Dictionary:
	var level := clampi(int(mon_opts.get("level", 50)), 1, 100)
	var nature := str(mon_opts.get("nature", "HARDY")).to_upper()
	var ivs_v = mon_opts.get("ivs", {})
	var ivs: Dictionary = (ivs_v as Dictionary) if ivs_v is Dictionary else {}
	if ivs.is_empty():
		ivs = BattleCalc.full_ivs()
	var evs_v = mon_opts.get("evs", {})
	var evs: Dictionary = (evs_v as Dictionary) if evs_v is Dictionary else {}
	if evs.is_empty():
		evs = BattleCalc.zero_evs()
	var stats := BreedingCalc.calc_stats(rec, level, nature, ivs, evs)
	var max_hp := maxi(1, int(stats.get("hp", 1)))
	var types_v = rec.get("types", [])
	var types: Array = types_v as Array if types_v is Array else []
	var abilities_v = rec.get("abilities", [])
	var abilities: Array = abilities_v as Array if abilities_v is Array else []
	var ability := str(mon_opts.get("ability", ""))
	if ability == "" and not abilities.is_empty():
		ability = str(abilities[0])
	if ability == "":
		ability = "NONE"
	ability = BattleCalc.ability_key(ability)
	var moves: Array[String] = []
	var custom_v = mon_opts.get("moves", null)
	if custom_v is Array and not (custom_v as Array).is_empty():
		for m_v in (custom_v as Array):
			var mid := str(m_v).to_upper()
			if mid == "NONE" or not moves_data.has(mid):
				continue
			if not moves.has(mid):
				moves.append(mid)
	if moves.is_empty():
		moves = default_moves(rec, level, moves_data)
	var pp := {}
	var max_pp := {}
	for mid in moves:
		var md: Dictionary = moves_data.get(mid, {}) as Dictionary
		var base_pp := maxi(1, int(md.get("pp", 10)))
		pp[mid] = base_pp
		max_pp[mid] = base_pp
	var stages := {}
	for k in BattleCalc.STAGE_KEYS:
		stages[str(k)] = 0
	var growth := str(rec.get("growth_rate", "medium_fast"))
	var hp := max_hp
	if hp_override >= 0:
		hp = clampi(hp_override, 1, max_hp)
	if mon_opts.has("hp"):
		hp = clampi(int(mon_opts.get("hp", max_hp)), 1, max_hp)
	return {
		"side": side, "species": str(mon_opts.get("species", rec.get("name", ""))),
		"name": str(rec.get("name", "?")), "level": level, "nature": nature,
		"item": BattleItems.mon_item(mon_opts),
		"gender": str(mon_opts.get("gender", "")).strip_edges().to_upper(),
		"ivs": ivs.duplicate(), "evs": evs.duplicate(), "ability": ability,
		"types": types.duplicate(), "stats": stats, "max_hp": max_hp, "hp": hp,
		"status": "none", "status_turns": 0, "stages": stages,
		"moves": moves, "pp": pp, "max_pp": max_pp, "growth_rate": growth,
		"exp_total": BattleCalc.exp_for_level(growth, level), "exp_in_level": 0,
		"volatile": {
			"confused": 0, "flinch": false, "protect": false, "leech_seed": false,
			"toxic": false, "toxic_counter": 0, "recharge": false, "trap_turns": 0,
			"choice_lock": "", "focus_energy": false, "guard_spec": 0,
			"sub_hp": 0, "disabled": "", "disabled_turns": 0,
			"encore_move": "", "encore_turns": 0, "attract": false,
			"taunt_turns": 0, "torment": false, "yawn_turns": 0, "nightmare": false,
			"curse": false, "ingrain": false, "lock_on": false, "foresight": false,
			"endure": false, "charging": "", "invulnerable": "", "hit_this_turn": false,
			"last_move_used": "", "stockpile": 0, "wish_turns": 0, "truant": false,
			"charge": false, "trapped": false, "destiny_bond": false, "perish": 0,
		},
		"fainted": false, "rec": rec,
	}

static func new_battle(atk_rec: Dictionary, atk_opts: Dictionary, def_rec: Dictionary, def_opts: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var moves_data_v = opts.get("moves_data", null)
	if not (moves_data_v is Dictionary):
		return {"ok": false, "reason": "缺少招式数据"}
	var moves_data: Dictionary = moves_data_v as Dictionary
	if moves_data.is_empty():
		return {"ok": false, "reason": "缺少招式数据"}
	if atk_rec.is_empty() or def_rec.is_empty():
		return {"ok": false, "reason": "请选择有效物种"}
	var chart_v = opts.get("chart", {})
	var chart: Dictionary = chart_v as Dictionary if chart_v is Dictionary else {}
	var a := _make_mon("a", atk_rec, atk_opts, moves_data)
	var b := _make_mon("b", def_rec, def_opts, moves_data)
	if (a["moves"] as Array).is_empty():
		return {"ok": false, "reason": "%s 在当前等级没有可用招式" % str(a["name"])}
	if (b["moves"] as Array).is_empty():
		return {"ok": false, "reason": "%s 在当前等级没有可用招式" % str(b["name"])}
	var weather := str(opts.get("weather", "none"))
	if weather != "none" and weather != "sun" and weather != "rain" and weather != "hail" and weather != "sandstorm":
		weather = "none"
	var wt := 0
	if weather != "none":
		wt = maxi(1, int(opts.get("weather_turns", 5)))
	var bag_a_v = opts.get("bag_a", {})
	var bag_b_v = opts.get("bag_b", {})
	var bag_a: Dictionary = (bag_a_v as Dictionary).duplicate() if bag_a_v is Dictionary else {}
	var bag_b: Dictionary = (bag_b_v as Dictionary).duplicate() if bag_b_v is Dictionary else {}
	var battle := {
		"ok": true, "turn": 1, "weather": weather, "weather_turns": wt,
		"a": a, "b": b, "finished": false, "winner": "", "reason": "",
		"bags": {"a": bag_a, "b": bag_b},
		"screens": {
			"a": {"reflect": 0, "light_screen": 0, "safeguard": 0, "mist": 0},
			"b": {"reflect": 0, "light_screen": 0, "safeguard": 0, "mist": 0},
		},
		"chart": chart, "moves_data": moves_data,
		"money": 0, "entry_logs": [] as Array[String],
	}
	var entry_logs: Array[String] = battle["entry_logs"] as Array[String]
	_apply_entry_ability(battle, "a", entry_logs)
	_apply_entry_ability(battle, "b", entry_logs)
	return battle

## 入场特性（原版送出的宝可梦特性）：降雨 DRIZZLE / 日照 DROUGHT / 扬沙 SAND_STREAM / 威吓 INTIMIDATE
static func _apply_entry_ability(battle: Dictionary, side: String, logs: Array[String]) -> void:
	var mon: Dictionary = battle.get(side, {}) as Dictionary
	if mon.is_empty() or bool(mon.get("fainted", false)):
		return
	var ab := BattleCalc.ability_key(str(mon.get("ability", "")))
	match ab:
		"DRIZZLE":
			logs.append("  %s 的降雨特性引发了降雨！" % _who(side, mon))
			_set_weather(battle, "rain", logs)
		"DROUGHT":
			logs.append("  %s 的日照特性使阳光变强了！" % _who(side, mon))
			_set_weather(battle, "sun", logs)
		"SAND_STREAM":
			logs.append("  %s 的扬沙特性卷起了沙暴！" % _who(side, mon))
			_set_weather(battle, "sandstorm", logs)
		"INTIMIDATE":
			var foe_side := other_side(side)
			var foe: Dictionary = battle.get(foe_side, {}) as Dictionary
			if foe.is_empty() or bool(foe.get("fainted", false)):
				return
			logs.append("  %s 的威吓特性发动了！" % _who(side, mon))
			_change_stage(foe, "attack", -1, logs, _who(foe_side, foe))

static func available_moves(mon: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var moves_v = mon.get("moves", [])
	if moves_v is Array:
		for m_v in (moves_v as Array):
			var mid := str(m_v)
			if int((mon["pp"] as Dictionary).get(mid, 0)) > 0:
				out.append(mid)
	return out

static func mon_summary(mon: Dictionary) -> String:
	var s := "%s Lv%d  HP %d/%d" % [str(mon["name"]), int(mon["level"]), int(mon["hp"]), int(mon["max_hp"])]
	var st := str(mon["status"])
	if st != "none":
		s += "  [%s]" % BattleCalc.status_cn(st)
	var vol: Dictionary = mon["volatile"] as Dictionary
	if int(vol.get("confused", 0)) > 0:
		s += "  [混乱]"
	if bool(vol.get("leech_seed", false)):
		s += "  [寄生]"
	if int(vol.get("trap_turns", 0)) > 0:
		s += "  [束缚]"
	var item := BattleItems.mon_item(mon)
	if item != "NONE":
		s += "  [道具 %s]" % BattleItems.item_cn(item)
	if bool(mon.get("fainted", false)):
		s += "  [倒下]"
	return s

static func speed_of(mon: Dictionary, battle: Dictionary = {}) -> int:
	var stats: Dictionary = mon["stats"] as Dictionary
	var stages: Dictionary = mon["stages"] as Dictionary
	var v := BattleCalc.apply_stage(int(stats.get("speed", 0)), int(stages.get("speed", 0)))
	var pct := BattleItems.speed_percent(mon)
	if pct != 100:
		v = int(v / 2) if pct == 50 else int(v * pct / 100)
	if str(mon["status"]) == "paralysis":
		v = int(v / 4)
	var ab := BattleCalc.ability_key(str(mon.get("ability", "")))
	var weather := str(battle.get("weather", "none")) if not battle.is_empty() else "none"
	if weather == "rain" and ab == "SWIFT_SWIM":
		v *= 2
	elif weather == "sun" and ab == "CHLOROPHYLL":
		v *= 2
	return maxi(1, v)

static func _who(side: String, mon: Dictionary) -> String:
	return "%s %s" % [side_label(side), str(mon["name"])]

## 道具行动前缀：行动字符串以 "ITEM:" 开头表示本回合使用背包道具
const ITEM_ACTION_PREFIX := "ITEM:"

static func item_action(item: String) -> String:
	var key := BattleItems.normalize_item(item)
	if key == "NONE":
		return ""
	return ITEM_ACTION_PREFIX + key

static func is_item_action(action: String) -> bool:
	return action.to_upper().begins_with(ITEM_ACTION_PREFIX)

static func item_from_action(action: String) -> String:
	if not is_item_action(action):
		return ""
	return BattleItems.normalize_item(action.substr(ITEM_ACTION_PREFIX.length()))

## 返回背包中库存 > 0 的道具（字典 键→数量）
static func bag_stock(battle: Dictionary, side: String) -> Dictionary:
	var out := {}
	var bags_v = battle.get("bags", null)
	if not (bags_v is Dictionary):
		return out
	var bag_v = (bags_v as Dictionary).get(side, null)
	if not (bag_v is Dictionary):
		return out
	var bag: Dictionary = bag_v as Dictionary
	for k_v in bag.keys():
		var key := BattleItems.normalize_item(str(k_v))
		if key == "NONE":
			continue
		var n := int(bag.get(k_v, 0))
		if n > 0:
			out[key] = n
	return out

## 某一方本回合可选的战斗道具行动列表（含剩余数量）
static func available_item_actions(battle: Dictionary, side: String) -> Array[String]:
	var out: Array[String] = []
	var stock := bag_stock(battle, side)
	var mon_v = battle.get(side, null)
	for key in stock.keys():
		var action := item_action(str(key))
		if action == "":
			continue
		if mon_v is Dictionary and bool((mon_v as Dictionary).get("fainted", false)):
			var eff := BattleItems.item_effect(str(key))
			if not bool(eff.get("revive", false)):
				continue
		out.append(action)
	return out

static func _use_item_action(battle: Dictionary, side: String, item_in: String, logs: Array[String]) -> bool:
	var key := BattleItems.normalize_item(item_in)
	var mon: Dictionary = battle.get(side, {}) as Dictionary
	if bool(mon.get("fainted", false)) and not bool(BattleItems.item_effect(key).get("revive", false)):
		logs.append("%s 已经倒下，无法使用道具！" % _who(side, mon))
		return false
	var bags_v = battle.get("bags", null)
	if not (bags_v is Dictionary):
		logs.append("%s 没有可用道具！" % _who(side, mon))
		return false
	var bags: Dictionary = bags_v as Dictionary
	var bag_v = bags.get(side, null)
	if not (bag_v is Dictionary):
		logs.append("%s 没有可用道具！" % _who(side, mon))
		return false
	var bag: Dictionary = bag_v as Dictionary
	if int(bag.get(key, 0)) <= 0:
		logs.append("%s 的背包里没有 %s 了！" % [_who(side, mon), BattleItems.item_cn(key)])
		return false
	var res := BattleItems.use_battle_item(mon, _who(side, mon), key, logs)
	if not bool(res.get("ok", false)):
		logs.append("  使用 %s 失败：%s" % [BattleItems.item_cn(key), str(res.get("reason", "无法使用"))])
		return false
	bag[key] = int(bag.get(key, 0)) - 1
	return true

static func _battle_opts(battle: Dictionary, def_side: String) -> Dictionary:
	var weather := str(battle.get("weather", "none"))
	if int(battle.get("weather_turns", 0)) <= 0:
		weather = "none"
	var scr: Dictionary = (battle["screens"] as Dictionary).get(def_side, {}) as Dictionary
	return {
		"weather": weather,
		"reflect": int(scr.get("reflect", 0)) > 0,
		"light_screen": int(scr.get("light_screen", 0)) > 0,
		"doubles": false,
	}

static func _change_stage(mon: Dictionary, stat: String, delta: int, logs: Array[String], label: String) -> int:
	if delta == 0 or not (mon["stages"] as Dictionary).has(stat):
		return 0
	var stages: Dictionary = mon["stages"] as Dictionary
	var cur := int(stages.get(stat, 0))
	var nxt := clampi(cur + delta, -6, 6)
	var applied := nxt - cur
	if applied == 0:
		logs.append("  %s 的%s已经无法再%s了！" % [label, str(STAT_CN.get(stat, stat)), "提高" if delta > 0 else "降低"])
		return 0
	stages[stat] = nxt
	logs.append("  %s 的%s%s了 %d 级！" % [label, str(STAT_CN.get(stat, stat)), "提高" if applied > 0 else "降低", absi(applied)])
	if applied < 0:
		BattleItems.try_white_herb(mon, label, logs)
	return applied

static func _apply_status(battle: Dictionary, target_side: String, status: String, rng: RandomNumberGenerator, logs: Array[String], toxic: bool = false) -> bool:
	var tgt: Dictionary = battle[target_side] as Dictionary
	if bool(tgt.get("fainted", false)):
		return false
	var tlabel := _who(target_side, tgt)
	var cur := str(tgt["status"])
	if cur != "none":
		if cur == status:
			logs.append("  但是 %s 已经处于%s状态了！" % [tlabel, BattleCalc.status_cn(cur)])
		else:
			logs.append("  但是 %s 已经处于%s状态，无法再陷入%s！" % [tlabel, BattleCalc.status_cn(cur), BattleCalc.status_cn(status)])
		return false
	var types: Array = tgt["types"] as Array
	if status == "burn" and types.has("FIRE"):
		logs.append("  但是 %s 是火属性，不会灼伤！" % tlabel)
		return false
	if status == "poison" and (types.has("POISON") or types.has("STEEL")):
		logs.append("  但是 %s 是%s属性，不会中毒！" % [tlabel, "毒" if types.has("POISON") else "钢"])
		return false
	if status == "freeze" and types.has("ICE"):
		logs.append("  但是 %s 是冰属性，不会冰冻！" % tlabel)
		return false
	var ab := BattleCalc.ability_key(str(tgt.get("ability", "")))
	if status == "sleep" and (ab == "INSOMNIA" or ab == "VITAL_SPIRIT"):
		logs.append("  但是 %s 的%s特性使其不会睡眠！" % [tlabel, "不眠" if ab == "INSOMNIA" else "干劲"])
		return false
	if status == "freeze" and ab == "MAGMA_ARMOR":
		logs.append("  但是 %s 的熔岩铠甲特性使其不会冰冻！" % tlabel)
		return false
	if status == "burn" and ab == "WATER_VEIL":
		logs.append("  但是 %s 的水幕特性使其不会灼伤！" % tlabel)
		return false
	if status == "poison" and ab == "IMMUNITY":
		logs.append("  但是 %s 的免疫特性使其不会中毒！" % tlabel)
		return false
	if status == "paralysis" and ab == "LIMBER":
		logs.append("  但是 %s 的柔软特性使其不会麻痹！" % tlabel)
		return false
	var scr_v = (battle.get("screens", {}) as Dictionary).get(target_side, {})
	if scr_v is Dictionary and int((scr_v as Dictionary).get("safeguard", 0)) > 0:
		logs.append("  但是 %s 受到神秘守护的保护！" % tlabel)
		return false
	tgt["status"] = status
	if status == "sleep":
		tgt["status_turns"] = rng.randi_range(2, 5)
	if status == "poison" and toxic:
		(tgt["volatile"] as Dictionary)["toxic"] = true
		(tgt["volatile"] as Dictionary)["toxic_counter"] = 1
		logs.append("  %s 陷入了剧毒状态！" % tlabel)
	else:
		logs.append("  %s 陷入了%s状态！" % [tlabel, BattleCalc.status_cn(status)])
	BattleItems.try_cure_berry(tgt, tlabel, logs)
	return true

static func _confuse(target_side: String, tgt: Dictionary, rng: RandomNumberGenerator, logs: Array[String]) -> bool:
	var tlabel_c := _who(target_side, tgt)
	if BattleCalc.ability_key(str(tgt.get("ability", ""))) == "OWN_TEMPO":
		logs.append("  但是 %s 的自我意识特性使其不会混乱！" % tlabel_c)
		return false
	var vol: Dictionary = tgt["volatile"] as Dictionary
	if int(vol.get("confused", 0)) > 0:
		logs.append("  但是 %s 已经混乱了！" % tlabel_c)
		return false
	vol["confused"] = rng.randi_range(2, 5)
	logs.append("  %s 陷入了混乱！" % tlabel_c)
	BattleItems.try_cure_berry(tgt, tlabel_c, logs)
	return true

static func _heal(mon: Dictionary, amount: int, logs: Array[String], label: String) -> int:
	var max_hp := int(mon["max_hp"])
	var before := int(mon["hp"])
	var nxt := mini(max_hp, before + maxi(0, amount))
	mon["hp"] = nxt
	if nxt > before:
		logs.append("  %s 回复了 %d 点 HP！" % [label, nxt - before])
	return nxt - before

static func _set_weather(battle: Dictionary, weather: String, logs: Array[String]) -> void:
	battle["weather"] = weather
	battle["weather_turns"] = 5
	logs.append("  场上的天气变成了%s（5 回合）！" % BattleCalc.weather_cn(weather))

static func _stat_effect_parts(effect: String) -> Dictionary:
	var core := effect
	if core.ends_with("_hit"):
		core = core.substr(0, core.length() - 4)
	if core == "all_stats_up":
		return {"ok": true, "stat": "", "dir": 1, "amount": 1, "all": true, "self": true}
	var amount := 1
	if core.ends_with("_2"):
		amount = 2
		core = core.substr(0, core.length() - 2)
	var dir := 0
	if core.ends_with("_up"):
		dir = 1
		core = core.substr(0, core.length() - 3)
	elif core.ends_with("_down"):
		dir = -1
		core = core.substr(0, core.length() - 5)
	if dir == 0:
		return {"ok": false}
	var stat := ""
	match core:
		"attack":
			stat = "attack"
		"defense":
			stat = "defense"
		"special_attack":
			stat = "sp_attack"
		"special_defense":
			stat = "sp_defense"
		"speed":
			stat = "speed"
		"accuracy":
			stat = "accuracy"
		"evasion":
			stat = "evasion"
	if stat == "":
		return {"ok": false}
	return {"ok": true, "stat": stat, "dir": dir, "amount": amount, "all": false, "self": effect.ends_with("_up_hit") or effect.ends_with("_up")}

static func _apply_stat_effect(mon: Dictionary, side: String, parsed: Dictionary, logs: Array[String]) -> void:
	if bool(parsed.get("all", false)):
		for st in ALL_STATS:
			_change_stage(mon, st, 1, logs, _who(side, mon))
	else:
		_change_stage(mon, str(parsed.get("stat", "")), int(parsed.get("dir", 0)) * int(parsed.get("amount", 1)), logs, _who(side, mon))

## 替身是否挡下针对该宝可梦的变化招式
static func _sub_blocks(tgt: Dictionary, label: String, logs: Array[String]) -> bool:
	if int((tgt["volatile"] as Dictionary).get("sub_hp", 0)) > 0:
		logs.append("  但是被 %s 的替身挡住了！" % label)
		return true
	return false

## 伤害先由替身承受（原版第三世代：打破替身的溢出伤害不传递到本体）
static func _absorb_by_substitute(tgt: Dictionary, label: String, dmg: int, logs: Array[String]) -> int:
	var vol: Dictionary = tgt["volatile"] as Dictionary
	var sub := int(vol.get("sub_hp", 0))
	if sub <= 0:
		return dmg
	if dmg >= sub:
		vol["sub_hp"] = 0
		logs.append("  %s 的替身被打破了！" % label)
	else:
		vol["sub_hp"] = sub - dmg
		logs.append("  替身代替 %s 承受了 %d 点伤害！" % [label, dmg])
	return 0

## 濒死保护：忍耐 ENDURE（本回合） / 气势头带 FOCUS_BAND（10%）
static func _try_survive_ko(tgt: Dictionary, label: String, dmg: int, rng: RandomNumberGenerator, logs: Array[String]) -> int:
	if dmg < int(tgt["hp"]):
		return dmg
	if bool((tgt["volatile"] as Dictionary).get("endure", false)):
		logs.append("  %s 忍住了，保留了 1 点 HP！" % label)
		return maxi(0, int(tgt["hp"]) - 1)
	if BattleItems.mon_item(tgt) == "FOCUS_BAND" and rng.randi_range(1, 10) == 1:
		logs.append("  %s 的气势头带撑住了！" % label)
		return maxi(0, int(tgt["hp"]) - 1)
	return dmg

## 能力下降防护：白雾 MIST / 恒净之躯 CLEAR_BODY / 白色烟雾 WHITE_SMOKE / 怪力钳 HYPER_CUTTER
static func _stat_drop_blocked(battle: Dictionary, target_side: String, tgt: Dictionary, stat: String, logs: Array[String]) -> bool:
	var scr_v = (battle.get("screens", {}) as Dictionary).get(target_side, {})
	if scr_v is Dictionary and int((scr_v as Dictionary).get("mist", 0)) > 0:
		logs.append("  白雾防止了 %s 的能力下降！" % _who(target_side, tgt))
		return true
	var ab := BattleCalc.ability_key(str(tgt.get("ability", "")))
	if ab == "CLEAR_BODY" or ab == "WHITE_SMOKE":
		logs.append("  %s 的%s特性防止了能力下降！" % [_who(target_side, tgt), "恒净之躯" if ab == "CLEAR_BODY" else "白色烟雾"])
		return true
	if ab == "HYPER_CUTTER" and stat == "attack":
		logs.append("  %s 的怪力钳特性防止了攻击下降！" % _who(target_side, tgt))
		return true
	return false

static func _status_move(battle: Dictionary, side: String, target_side: String, move: Dictionary, effect: String, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var user: Dictionary = battle[side] as Dictionary
	var tgt: Dictionary = battle[target_side] as Dictionary
	var ulabel := _who(side, user)
	var tlabel := _who(target_side, tgt)
	var target_self := target_side == side
	var mtype := str(move.get("type", "NORMAL"))
	var sub_blocked := ["sleep", "confuse", "paralyze", "toxic", "poison", "will_o_wisp", "leech_seed", "flatter", "swagger", "tickle"]
	if not target_self and sub_blocked.has(effect) and _sub_blocks(tgt, tlabel, logs):
		return
	match effect:
		"sleep":
			_apply_status(battle, target_side, "sleep", rng, logs)
		"confuse":
			_confuse(target_side, tgt, rng, logs)
		"paralyze":
			if mtype == "ELECTRIC":
				var eff := BattleCalc.effectiveness(mtype, tgt["types"] as Array, battle.get("chart", {}) as Dictionary, str(tgt.get("ability", "")))
				if bool(eff.get("immune", false)):
					logs.append("  对 %s 没有效果…" % tlabel)
					return
			_apply_status(battle, target_side, "paralysis", rng, logs)
		"toxic":
			_apply_status(battle, target_side, "poison", rng, logs, true)
		"poison":
			_apply_status(battle, target_side, "poison", rng, logs)
		"will_o_wisp":
			_apply_status(battle, target_side, "burn", rng, logs)
		"leech_seed":
			var vol_t: Dictionary = tgt["volatile"] as Dictionary
			if (tgt["types"] as Array).has("GRASS"):
				logs.append("  但是 %s 是草属性，种子无法寄生！" % tlabel)
			elif bool(vol_t.get("leech_seed", false)):
				logs.append("  但是 %s 已经被寄生种子寄生了！" % tlabel)
			else:
				vol_t["leech_seed"] = true
				logs.append("  %s 被种下了寄生种子！" % tlabel)
		"restore_hp", "softboiled":
			if int(user["hp"]) >= int(user["max_hp"]):
				logs.append("  但是 HP 已经满了，招式失败了！")
			else:
				_heal(user, int(int(user["max_hp"]) / 2), logs, ulabel)
		"synthesis", "morning_sun", "moonlight":
			if int(user["hp"]) >= int(user["max_hp"]):
				logs.append("  但是 HP 已经满了，招式失败了！")
			else:
				var weather := str(battle.get("weather", "none"))
				var ratio := 2
				if weather == "sun":
					ratio = 3
				elif weather == "rain" or weather == "hail" or weather == "sandstorm":
					ratio = 1
				var amt := int(int(user["max_hp"]) * ratio / 2)
				_heal(user, maxi(1, amt), logs, ulabel)
		"rest":
			if int(user["hp"]) >= int(user["max_hp"]):
				logs.append("  但是 HP 已经满了，招式失败了！")
			else:
				user["status"] = "sleep"
				user["status_turns"] = 2
				(user["volatile"] as Dictionary)["toxic"] = false
				(user["volatile"] as Dictionary)["toxic_counter"] = 0
				user["hp"] = int(user["max_hp"])
				logs.append("  %s 睡着了，并回复了全部 HP！" % ulabel)
		"protect":
			(user["volatile"] as Dictionary)["protect"] = true
			logs.append("  %s 摆出了防御姿态！" % ulabel)
		"reflect":
			battle["screens"][side]["reflect"] = 5
			logs.append("  %s的场上出现了反射壁（5 回合）！" % side_label(side))
		"light_screen":
			battle["screens"][side]["light_screen"] = 5
			logs.append("  %s的场上出现了光墙（5 回合）！" % side_label(side))
		"sunny_day", "rain_dance", "sandstorm", "hail":
			_set_weather(battle, str(WEATHER_MOVES.get(effect, "none")), logs)
		"heal_bell", "refresh":
			var had := str(user["status"])
			user["status"] = "none"
			user["status_turns"] = 0
			(user["volatile"] as Dictionary)["toxic"] = false
			if had != "none":
				logs.append("  %s 的异常状态解除了！" % ulabel)
			else:
				logs.append("  但是没有需要解除的状态。")
		"pain_split":
			var avg := int((int(user["hp"]) + int(tgt["hp"])) / 2)
			user["hp"] = clampi(avg, 1, int(user["max_hp"]))
			tgt["hp"] = clampi(avg, 1, int(tgt["max_hp"]))
			logs.append("  双方 HP 被平均为 %d！" % avg)
		"belly_drum":
			if int(user["hp"]) <= int(int(user["max_hp"]) / 2):
				logs.append("  但是 HP 不足一半，招式失败了！")
			else:
				user["hp"] = int(user["hp"]) - int(int(user["max_hp"]) / 2)
				(user["stages"] as Dictionary)["attack"] = 6
				logs.append("  %s 削减一半 HP，攻击提升到了最大！" % ulabel)
		"haze":
			for s in ["a", "b"]:
				var mon_s: Dictionary = battle[s] as Dictionary
				for st in BattleCalc.STAGE_KEYS:
					(mon_s["stages"] as Dictionary)[str(st)] = 0
			logs.append("  场上所有能力等级被重置了！")
		"psych_up":
			for st in BattleCalc.STAGE_KEYS:
				(user["stages"] as Dictionary)[str(st)] = int((tgt["stages"] as Dictionary).get(str(st), 0))
			logs.append("  %s 复制了对手的能力等级！" % ulabel)
		"flatter":
			_change_stage(tgt, "sp_attack", 1, logs, tlabel)
			_confuse(target_side, tgt, rng, logs)
		"swagger":
			_change_stage(tgt, "attack", 2, logs, tlabel)
			_confuse(target_side, tgt, rng, logs)
		"dragon_dance":
			_change_stage(user, "attack", 1, logs, ulabel)
			_change_stage(user, "speed", 1, logs, ulabel)
		"calm_mind":
			_change_stage(user, "sp_attack", 1, logs, ulabel)
			_change_stage(user, "sp_defense", 1, logs, ulabel)
		"bulk_up":
			_change_stage(user, "attack", 1, logs, ulabel)
			_change_stage(user, "defense", 1, logs, ulabel)
		"cosmic_power":
			_change_stage(user, "defense", 1, logs, ulabel)
			_change_stage(user, "sp_defense", 1, logs, ulabel)
		"tickle":
			_change_stage(tgt, "attack", -1, logs, tlabel)
			_change_stage(tgt, "defense", -1, logs, tlabel)
		"minimize":
			_change_stage(user, "evasion", 1, logs, ulabel)
		"defense_curl":
			_change_stage(user, "defense", 1, logs, ulabel)
		"substitute":
			var vol_u: Dictionary = user["volatile"] as Dictionary
			if int(vol_u.get("sub_hp", 0)) > 0:
				logs.append("  但是 %s 已经有替身了！" % ulabel)
			elif int(user["hp"]) <= int(int(user["max_hp"]) / 4):
				logs.append("  但是 %s 的 HP 不足，无法制造替身！" % ulabel)
			else:
				var cost := maxi(1, int(int(user["max_hp"]) / 4))
				user["hp"] = int(user["hp"]) - cost
				vol_u["sub_hp"] = cost
				logs.append("  %s 削减了 1/4 HP，制造出了替身！" % ulabel)
		"disable":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				var last_mv := str((tgt["volatile"] as Dictionary).get("last_move_used", ""))
				if last_mv == "":
					logs.append("  但是 %s 还没有使用过招式！" % tlabel)
				elif str((tgt["volatile"] as Dictionary).get("disabled", "")) != "":
					logs.append("  但是 %s 的招式已经被封印了！" % tlabel)
				else:
					(tgt["volatile"] as Dictionary)["disabled"] = last_mv
					(tgt["volatile"] as Dictionary)["disabled_turns"] = rng.randi_range(2, 5)
					logs.append("  %s 的 %s 被封印了！" % [tlabel, last_mv])
		"encore":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				var last_mv2 := str((tgt["volatile"] as Dictionary).get("last_move_used", ""))
				if last_mv2 == "":
					logs.append("  但是 %s 还没有使用过招式！" % tlabel)
				elif (tgt["moves"] as Array).has(last_mv2) and int((tgt["pp"] as Dictionary).get(last_mv2, 0)) > 0:
					(tgt["volatile"] as Dictionary)["encore_move"] = last_mv2
					(tgt["volatile"] as Dictionary)["encore_turns"] = rng.randi_range(2, 6)
					logs.append("  %s 被要求重复使用 %s！" % [tlabel, last_mv2])
				else:
					logs.append("  但是 %s 无法重复那个招式！" % tlabel)
		"attract":
			if BattleCalc.ability_key(str(tgt.get("ability", ""))) == "OBLIVIOUS":
				logs.append("  但是 %s 的迟钝特性使其不会着迷！" % tlabel)
			elif _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				var gu := str(user.get("gender", ""))
				var gt := str(tgt.get("gender", ""))
				if gu == "" or gt == "" or gu == gt:
					logs.append("  但是 %s 没有对 %s 着迷！" % [tlabel, ulabel])
				elif bool((tgt["volatile"] as Dictionary).get("attract", false)):
					logs.append("  但是 %s 已经着迷了！" % tlabel)
				else:
					(tgt["volatile"] as Dictionary)["attract"] = true
					logs.append("  %s 对 %s 着迷了！" % [tlabel, ulabel])
		"taunt":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				(tgt["volatile"] as Dictionary)["taunt_turns"] = 3
				logs.append("  %s 受到了挑衅，无法使用变化招式！" % tlabel)
		"torment":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				(tgt["volatile"] as Dictionary)["torment"] = true
				logs.append("  %s 被无理取闹，无法连续使用同一招式！" % tlabel)
		"yawn":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			elif str(tgt["status"]) != "none" or int((tgt["volatile"] as Dictionary).get("yawn_turns", 0)) > 0:
				logs.append("  但是 %s 不会被睡意影响！" % tlabel)
			else:
				(tgt["volatile"] as Dictionary)["yawn_turns"] = 2
				logs.append("  %s 打了个大哈欠！" % tlabel)
		"nightmare":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			elif str(tgt["status"]) != "sleep":
				logs.append("  但是 %s 没有睡着！" % tlabel)
			elif bool((tgt["volatile"] as Dictionary).get("nightmare", false)):
				logs.append("  但是 %s 已经陷入噩梦了！" % tlabel)
			else:
				(tgt["volatile"] as Dictionary)["nightmare"] = true
				logs.append("  %s 陷入了噩梦！" % tlabel)
		"curse":
			if (user["types"] as Array).has("GHOST"):
				if _sub_blocks(tgt, tlabel, logs):
					pass
				else:
					user["hp"] = maxi(0, int(user["hp"]) - maxi(1, int(int(user["max_hp"]) / 2)))
					logs.append("  %s 削减了一半 HP，诅咒了 %s！" % [ulabel, tlabel])
					if int(user["hp"]) <= 0:
						user["hp"] = 0
						user["fainted"] = true
						logs.append("  %s 倒下了！" % ulabel)
					else:
						(tgt["volatile"] as Dictionary)["curse"] = true
			else:
				_change_stage(user, "attack", 1, logs, ulabel)
				_change_stage(user, "defense", 1, logs, ulabel)
				_change_stage(user, "speed", -1, logs, ulabel)
		"spite":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				var last_mv3 := str((tgt["volatile"] as Dictionary).get("last_move_used", ""))
				if last_mv3 == "" or int((tgt["pp"] as Dictionary).get(last_mv3, 0)) <= 0:
					logs.append("  但是 %s 的招式 PP 没有减少！" % tlabel)
				else:
					var cut := mini(int((tgt["pp"] as Dictionary).get(last_mv3, 0)), rng.randi_range(2, 5))
					(tgt["pp"] as Dictionary)[last_mv3] = int((tgt["pp"] as Dictionary).get(last_mv3, 0)) - cut
					logs.append("  %s 的 %s PP 减少了 %d 点！" % [tlabel, last_mv3, cut])
		"mean_look":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			elif bool((tgt["volatile"] as Dictionary).get("trapped", false)):
				logs.append("  但是 %s 已经被盯住了！" % tlabel)
			else:
				(tgt["volatile"] as Dictionary)["trapped"] = true
				logs.append("  %s 无法从战斗中逃走了！" % tlabel)
		"lock_on":
			(user["volatile"] as Dictionary)["lock_on"] = true
			logs.append("  %s 锁定了 %s！" % [ulabel, tlabel])
		"foresight":
			(user["volatile"] as Dictionary)["foresight"] = true
			logs.append("  %s 看穿了 %s 的虚实！" % [ulabel, tlabel])
		"safeguard":
			((battle["screens"] as Dictionary)[side] as Dictionary)["safeguard"] = 5
			logs.append("  %s的场上被神秘守护保护起来了（5 回合）！" % side_label(side))
		"mist":
			((battle["screens"] as Dictionary)[side] as Dictionary)["mist"] = 5
			logs.append("  %s的脚下升起了白雾（5 回合）！" % side_label(side))
		"ingrain":
			(user["volatile"] as Dictionary)["ingrain"] = true
			logs.append("  %s 把根扎进了地面，每回合回复 HP！" % ulabel)
		"endure":
			(user["volatile"] as Dictionary)["endure"] = true
			logs.append("  %s 摆出了忍耐的姿态！" % ulabel)
		"trick":
			if _sub_blocks(tgt, tlabel, logs):
				pass
			else:
				var tmp_item := str(user.get("item", "NONE"))
				user["item"] = str(tgt.get("item", "NONE"))
				tgt["item"] = tmp_item
				logs.append("  %s 与 %s 交换了携带道具！" % [ulabel, tlabel])
		"stockpile":
			var sc := mini(3, int((user["volatile"] as Dictionary).get("stockpile", 0)) + 1)
			(user["volatile"] as Dictionary)["stockpile"] = sc
			_change_stage(user, "defense", 1, logs, ulabel)
			_change_stage(user, "sp_defense", 1, logs, ulabel)
			logs.append("  %s 积蓄了能量（%d/3）！" % [ulabel, sc])
		"swallow":
			var sc2 := int((user["volatile"] as Dictionary).get("stockpile", 0))
			if sc2 <= 0:
				logs.append("  但是没有积蓄能量！")
			else:
				var sw_div := 4 if sc2 == 1 else (2 if sc2 == 2 else 1)
				_heal(user, maxi(1, int(int(user["max_hp"]) / sw_div)), logs, ulabel)
				(user["volatile"] as Dictionary)["stockpile"] = 0
				logs.append("  %s 吞下了积蓄的能量！" % ulabel)
		"wish":
			(user["volatile"] as Dictionary)["wish_turns"] = 2
			logs.append("  %s 许下了愿望！" % ulabel)
		"charge":
			(user["volatile"] as Dictionary)["charge"] = true
			logs.append("  %s 开始充电，下一发电属性招式威力提升！" % ulabel)
		"sleep_talk":
			if str(user["status"]) != "sleep":
				logs.append("  但是 %s 没有睡着，招式失败了！" % ulabel)
			else:
				var pool: Array[String] = []
				for mv_k_v in (user["moves"] as Array):
					var mv_k := str(mv_k_v)
					if mv_k != "SLEEP_TALK" and int((user["pp"] as Dictionary).get(mv_k, 0)) > 0:
						pool.append(mv_k)
				if pool.is_empty():
					logs.append("  但是没有可以使用的招式！")
				else:
					var pick := pool[rng.randi_range(0, pool.size() - 1)]
					logs.append("  %s 在睡梦中使出了 %s！" % [ulabel, pick])
					_execute_move(battle, side, pick, rng, logs, true)
		"spikes":
			logs.append("  对手的场地上布下了撒菱…（1v1 不结算入场伤害）")
		"roar":
			logs.append("  但是对手无法被赶走…（模拟器无替换）")
		"teeter_dance":
			if not target_self and not bool(tgt.get("fainted", false)):
				if not _sub_blocks(tgt, tlabel, logs):
					_confuse(target_side, tgt, rng, logs)
		"memento":
			_change_stage(tgt, "attack", -2, logs, tlabel)
			_change_stage(tgt, "sp_attack", -2, logs, tlabel)
			user["hp"] = 0
			user["fainted"] = true
			logs.append("  %s 倒下了，但削弱了 %s！" % [ulabel, tlabel])
		"skill_swap":
			var uab := str(user.get("ability", "NONE"))
			user["ability"] = str(tgt.get("ability", "NONE"))
			tgt["ability"] = uab
			logs.append("  %s 与 %s 交换了特性！" % [ulabel, tlabel])
		"role_play":
			user["ability"] = str(tgt.get("ability", "NONE"))
			logs.append("  %s 复制了 %s 的特性！" % [ulabel, tlabel])
		"mud_sport":
			logs.append("  场上被泥巴覆盖，电属性招式威力减半（模拟器仅记录）！")
		"water_sport":
			logs.append("  场上被水浸湿，火属性招式威力减半（模拟器仅记录）！")
		"helping_hand":
			logs.append("  1v1 中没有可以支援的同伴。")
		"splash", "teleport":
			logs.append("  但是什么也没有发生！")
		_:
			var parsed := _stat_effect_parts(effect)
			if bool(parsed.get("ok", false)):
				var which_side := side if target_self or bool(parsed.get("self", false)) else target_side
				var mon: Dictionary = battle[which_side] as Dictionary
				if int(parsed.get("dir", 0)) < 0 and which_side != side and not bool(parsed.get("self", false)):
					if _stat_drop_blocked(battle, which_side, mon, str(parsed.get("stat", "")), logs):
						return
				_apply_stat_effect(mon, which_side, parsed, logs)
			else:
				logs.append("  但是招式效果没有发生…")

static func _multi_hit_count(rng: RandomNumberGenerator) -> int:
	var roll := rng.randi_range(1, 100)
	var acc := 0
	for pair in MULTI_HIT_WEIGHTS:
		acc += int((pair as Array)[1])
		if roll <= acc:
			return int((pair as Array)[0])
	return 2

static func _flail_power(mon: Dictionary) -> int:
	var p := float(mon["hp"]) * 48.0 / float(maxi(1, int(mon["max_hp"])))
	if p < 2.0:
		return 200
	if p < 5.0:
		return 150
	if p < 10.0:
		return 100
	if p < 17.0:
		return 80
	if p < 33.0:
		return 40
	return 20

static func _prepare_attack_move(battle: Dictionary, side: String, target_side: String, move: Dictionary, effect: String, rng: RandomNumberGenerator) -> Dictionary:
	var use_move: Dictionary = move.duplicate()
	var user: Dictionary = battle[side] as Dictionary
	var tgt: Dictionary = battle[target_side] as Dictionary
	match effect:
		"eruption":
			use_move["power"] = maxi(1, int(150 * int(user["hp"]) / maxi(1, int(user["max_hp"]))))
		"flail":
			use_move["power"] = _flail_power(user)
		"facade":
			if str(user["status"]) != "none":
				use_move["power"] = int(move.get("power", 70)) * 2
		"hidden_power":
			use_move["power"] = 60
		"return":
			use_move["power"] = 102
		"frustration":
			use_move["power"] = 60
		"low_kick":
			use_move["power"] = 60
		"magnitude":
			var options := [10, 30, 50, 70, 90, 110, 150]
			use_move["power"] = int(options[rng.randi_range(0, options.size() - 1)])
		"fury_cutter":
			use_move["power"] = 10
		"present":
			use_move["power"] = 40
		"weather_ball":
			use_move["power"] = 100 if str(battle.get("weather", "none")) != "none" else 50
		"smellingsalt":
			if str(tgt["status"]) == "paralysis":
				use_move["power"] = int(move.get("power", 60)) * 2
		"revenge":
			use_move["power"] = int(move.get("power", 60)) * 2
		"gust", "twister":
			if (tgt["types"] as Array).has("FLYING"):
				use_move["power"] = int(move.get("power", 40)) * 2
		"spit_up":
			use_move["power"] = 100 * maxi(1, int((user["volatile"] as Dictionary).get("stockpile", 0)))
		"rage":
			use_move["power"] = int(move.get("power", 20))
		"beat_up":
			use_move["power"] = int(move.get("power", 10))
		"secret_power":
			use_move["power"] = int(move.get("power", 70))
	if bool((user["volatile"] as Dictionary).get("charge", false)) and str(use_move.get("type", "")) == "ELECTRIC":
		use_move["power"] = int(use_move.get("power", 0)) * 2
		(user["volatile"] as Dictionary)["charge"] = false
	return use_move

static func _secondary_effect(battle: Dictionary, side: String, target_side: String, move: Dictionary, effect: String, damage: int, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var user: Dictionary = battle[side] as Dictionary
	var tgt: Dictionary = battle[target_side] as Dictionary
	var ulabel := _who(side, user)
	var tlabel := _who(target_side, tgt)
	var chance := int(move.get("secondary_effect_chance", 0))
	if chance <= 0 and effect.ends_with("_hit"):
		chance = 100
	var user_ab := BattleCalc.ability_key(str(user.get("ability", "")))
	if user_ab == "SERENE_GRACE" and chance > 0 and chance < 100:
		chance = mini(100, chance * 2)
	# 主效果（必定或独立判定）
	match effect:
		"absorb", "dream_eater":
			if BattleCalc.ability_key(str(tgt.get("ability", ""))) == "LIQUID_OOZE":
				var lo := maxi(1, int(damage / 2))
				user["hp"] = maxi(0, int(user["hp"]) - lo)
				logs.append("  %s 的污泥浆使 %s 受到了 %d 点伤害！" % [tlabel, ulabel, lo])
			else:
				_heal(user, maxi(1, int(damage / 2)), logs, ulabel)
		"recoil":
			if user_ab != "ROCK_HEAD":
				var rc := maxi(1, int(damage / 4))
				user["hp"] = maxi(0, int(user["hp"]) - rc)
				logs.append("  %s 受到了 %d 点反作用力伤害！" % [ulabel, rc])
		"double_edge":
			if user_ab != "ROCK_HEAD":
				var rc2 := maxi(1, int(damage / 3))
				user["hp"] = maxi(0, int(user["hp"]) - rc2)
				logs.append("  %s 受到了 %d 点反作用力伤害！" % [ulabel, rc2])
		"thief", "covet":
			if str(user.get("item", "NONE")) == "NONE" and str(tgt.get("item", "NONE")) != "NONE":
				user["item"] = str(tgt.get("item", "NONE"))
				tgt["item"] = "NONE"
				logs.append("  %s 偷走了 %s 的 %s！" % [ulabel, tlabel, BattleItems.item_cn(str(user["item"]))])
		"knock_off":
			if str(tgt.get("item", "NONE")) != "NONE":
				logs.append("  %s 打落了 %s 的 %s！" % [ulabel, tlabel, BattleItems.item_cn(str(tgt.get("item", "NONE")))])
				tgt["item"] = "NONE"
		"pay_day":
			var coins := maxi(2, int(user["level"]) * 2)
			battle["money"] = int(battle.get("money", 0)) + coins
			logs.append("  %s 捡到了 %d 枚金币！" % [ulabel, coins])
		"spit_up":
			(user["volatile"] as Dictionary)["stockpile"] = 0
		"overheat":
			_change_stage(user, "sp_attack", -2, logs, ulabel)
		"superpower":
			_change_stage(user, "attack", -1, logs, ulabel)
			_change_stage(user, "defense", -1, logs, ulabel)
		"brick_break":
			var scr: Dictionary = (battle["screens"] as Dictionary)[target_side] as Dictionary
			if int(scr.get("reflect", 0)) > 0 or int(scr.get("light_screen", 0)) > 0:
				scr["reflect"] = 0
				scr["light_screen"] = 0
				logs.append("  反射壁 / 光墙被破坏了！")
		"rapid_spin":
			var vol_u: Dictionary = user["volatile"] as Dictionary
			if bool(vol_u.get("leech_seed", false)) or int(vol_u.get("trap_turns", 0)) > 0:
				vol_u["leech_seed"] = false
				vol_u["trap_turns"] = 0
				logs.append("  摆脱了寄生种子与束缚！")
		"thaw_hit":
			if str(user["status"]) == "freeze":
				user["status"] = "none"
				logs.append("  %s 解冻了！" % ulabel)
		"smellingsalt":
			if str(tgt["status"]) == "paralysis":
				tgt["status"] = "none"
				logs.append("  %s 的麻痹状态被解除了！" % tlabel)
		"recharge":
			(user["volatile"] as Dictionary)["recharge"] = true
			logs.append("  %s 需要休息一回合，下一回合无法行动！" % ulabel)
		"explosion":
			user["hp"] = 0
			user["fainted"] = true
			logs.append("  %s 受到了爆炸波及，倒下了！" % ulabel)
		"trap":
			var vol_t: Dictionary = tgt["volatile"] as Dictionary
			if int(vol_t.get("trap_turns", 0)) <= 0:
				vol_t["trap_turns"] = rng.randi_range(2, 5)
				logs.append("  %s 被束缚住了！" % tlabel)
		"rage":
			_change_stage(user, "attack", 1, logs, ulabel)
	# 追加效果（_hit / 特殊）
	var add_status := ""
	var add_confuse := false
	var add_flinch := false
	var add_stat_self := false
	var parsed := _stat_effect_parts(effect)
	if effect == "all_stats_up_hit":
		parsed = _stat_effect_parts("all_stats_up")
	elif effect == "tri_attack":
		chance = int(move.get("secondary_effect_chance", 20))
	elif effect == "poison_fang":
		add_status = "poison"
	elif effect == "blaze_kick":
		add_status = "burn"
	elif effect == "thaw_hit":
		add_status = "burn"
		chance = int(move.get("secondary_effect_chance", 10))
	elif effect == "twister" or effect == "flinch_minimize_hit":
		add_flinch = true
	elif effect == "fake_out":
		add_flinch = true
		chance = 100
	elif effect == "snore":
		add_flinch = true
	elif effect == "thunder":
		add_status = "paralysis"
	elif effect == "poison_tail":
		add_status = "poison"
	elif effect == "burn_hit":
		add_status = "burn"
	elif effect == "paralyze_hit":
		add_status = "paralysis"
	elif effect == "poison_hit":
		add_status = "poison"
	elif effect == "freeze_hit":
		add_status = "freeze"
	elif effect == "confuse_hit":
		add_confuse = true
	elif effect == "flinch_hit":
		add_flinch = true
	elif bool(parsed.get("ok", false)) and (effect.ends_with("_hit") or effect == "all_stats_up_hit"):
		add_stat_self = bool(parsed.get("self", false))
	var has_add := add_status != "" or add_confuse or add_flinch or effect == "tri_attack" or (bool(parsed.get("ok", false)) and effect.ends_with("_hit"))
	var trigger := false
	if has_add:
		trigger = rng.randi_range(1, 100) <= chance
		if effect == "tri_attack" and trigger:
			var pick := rng.randi_range(0, 2)
			add_status = ["burn", "paralysis", "freeze"][pick]
	if trigger:
		var tgt_sub := int((tgt["volatile"] as Dictionary).get("sub_hp", 0)) > 0
		if tgt_sub and (add_status != "" or add_confuse or add_flinch or (bool(parsed.get("ok", false)) and not add_stat_self)):
			logs.append("  但是被 %s 的替身挡住了！" % tlabel)
		elif add_status != "":
			_apply_status(battle, target_side, add_status, rng, logs)
		elif add_confuse:
			if not bool(tgt.get("fainted", false)):
				_confuse(target_side, tgt, rng, logs)
		elif add_flinch:
			if not bool(tgt.get("fainted", false)):
				(tgt["volatile"] as Dictionary)["flinch"] = true
				logs.append("  %s 畏缩了！" % tlabel)
		elif bool(parsed.get("ok", false)):
			var which_side := side if add_stat_self else target_side
			var mon: Dictionary = battle[which_side] as Dictionary
			if not bool(mon.get("fainted", false)):
				if int(parsed.get("dir", 0)) < 0 and not add_stat_self:
					if _stat_drop_blocked(battle, which_side, mon, str(parsed.get("stat", "")), logs):
						return
				_apply_stat_effect(mon, which_side, parsed, logs)

static func _confusion_self_hit(battle: Dictionary, side: String, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var mon: Dictionary = battle[side] as Dictionary
	var stats: Dictionary = mon["stats"] as Dictionary
	var stages: Dictionary = mon["stages"] as Dictionary
	var atk_stat := BattleCalc.apply_stage(int(stats.get("attack", 1)), int(stages.get("attack", 0)))
	var def_stat := maxi(1, BattleCalc.apply_stage(int(stats.get("defense", 1)), int(stages.get("defense", 0))))
	var lv := int(mon["level"])
	var base := int(int(int(2 * lv / 5) + 2) * 40 * atk_stat / def_stat / 50) + 2
	var dmg := maxi(1, int(base * rng.randi_range(85, 100) / 100))
	dmg = mini(dmg, int(mon["hp"]))
	mon["hp"] = int(mon["hp"]) - dmg
	logs.append("  %s 在混乱中攻击了自己，受到 %d 点伤害！" % [_who(side, mon), dmg])
	if int(mon["hp"]) <= 0:
		mon["hp"] = 0
		mon["fainted"] = true
		logs.append("  %s 倒下了！" % _who(side, mon))

static func _execute_move(battle: Dictionary, side: String, move_key_in: String, rng: RandomNumberGenerator, logs: Array[String], bypass_sleep: bool = false) -> void:
	var mon: Dictionary = battle[side] as Dictionary
	if bool(mon.get("fainted", false)):
		return
	var foe_side := other_side(side)
	var foe: Dictionary = battle[foe_side] as Dictionary
	if bool(foe.get("fainted", false)):
		return
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var vol: Dictionary = mon["volatile"] as Dictionary
	var item := BattleItems.mon_item(mon)
	var locked := str(vol.get("choice_lock", ""))
	var mk := move_key_in.to_upper()
	var known: bool = (mon["moves"] as Array).has(mk)
	var charge_pending := str(vol.get("charging", ""))
	var enc_move := str(vol.get("encore_move", ""))
	if charge_pending != "" and moves_data.has(charge_pending):
		mk = charge_pending
		known = (mon["moves"] as Array).has(mk)
	elif item == "CHOICE_BAND" and locked != "":
		mk = locked
		known = (mon["moves"] as Array).has(mk)
		if known and int((mon["pp"] as Dictionary).get(mk, 0)) <= 0:
			mk = "STRUGGLE" if moves_data.has("STRUGGLE") else ""
			known = false
	elif enc_move != "" and (mon["moves"] as Array).has(enc_move) and int((mon["pp"] as Dictionary).get(enc_move, 0)) > 0:
		mk = enc_move
		known = true
	elif mk == "" or (not known and mk != "STRUGGLE") or (known and int((mon["pp"] as Dictionary).get(mk, 0)) <= 0):
		var avail := available_moves(mon)
		if avail.is_empty():
			mk = "STRUGGLE" if moves_data.has("STRUGGLE") else ""
			known = false
		else:
			mk = avail[0]
			known = true
	if mk == "" or not moves_data.has(mk):
		logs.append("%s 没有可用招式！" % _who(side, mon))
		return
	var move: Dictionary = moves_data.get(mk, {}) as Dictionary
	var effect := str(move.get("effect", "hit"))
	var unleashing := str(vol.get("charging", "")) == mk and (mon["moves"] as Array).has(mk)
	if str(vol.get("disabled", "")) == mk and not unleashing:
		logs.append("%s 的 %s 被封印了，无法使用！" % [_who(side, mon), mk])
		return
	if bool(vol.get("torment", false)) and str(vol.get("last_move_used", "")) == mk:
		logs.append("%s 因为无理取闹，无法连续使用 %s！" % [_who(side, mon), mk])
		return
	if int(vol.get("taunt_turns", 0)) > 0 and str(move.get("damage_class", "")) == "status":
		logs.append("%s 受到挑衅，无法使用变化招式！" % _who(side, mon))
		return
	if mk != "STRUGGLE" and known and not unleashing:
		var pp_now := maxi(0, int((mon["pp"] as Dictionary).get(mk, 0)) - 1)
		(mon["pp"] as Dictionary)[mk] = pp_now
		if item == "CHOICE_BAND" and str(vol.get("choice_lock", "")) == "":
			vol["choice_lock"] = mk
		if pp_now == 0 and BattleItems.mon_item(mon) == "LEPPA_BERRY":
			BattleItems.on_pp_depleted(mon, _who(side, mon), mk, logs)
	if bool(vol.get("recharge", false)):
		vol["recharge"] = false
		logs.append("%s 需要休息，无法行动！" % _who(side, mon))
		return
	var status := str(mon["status"])
	if status == "sleep" and not bypass_sleep:
		var early_bird := BattleCalc.ability_key(str(mon.get("ability", ""))) == "EARLY_BIRD"
		var st := int(mon["status_turns"]) - (2 if early_bird else 1)
		mon["status_turns"] = st
		if st <= 0:
			mon["status"] = "none"
			logs.append("%s 醒过来了！" % _who(side, mon))
		elif effect != "sleep_talk" and effect != "snore":
			logs.append("%s 正在睡觉，无法行动！" % _who(side, mon))
			return
	if status == "freeze":
		if rng.randi_range(1, 100) <= 20:
			mon["status"] = "none"
			logs.append("%s 解冻了！" % _who(side, mon))
		else:
			logs.append("%s 被冻住了，无法行动！" % _who(side, mon))
			return
	if status == "paralysis" and rng.randi_range(1, 100) <= 25:
		logs.append("%s 因麻痹而无法行动！" % _who(side, mon))
		return
	if bool(vol.get("flinch", false)):
		vol["flinch"] = false
		logs.append("%s 畏缩了，无法行动！" % _who(side, mon))
		return
	vol["flinch"] = false
	if BattleCalc.ability_key(str(mon.get("ability", ""))) == "TRUANT":
		vol["truant"] = not bool(vol.get("truant", false))
		if bool(vol["truant"]):
			logs.append("%s 正在偷懒，无法行动！" % _who(side, mon))
			return
	if bool(vol.get("attract", false)):
		var g1 := str(mon.get("gender", ""))
		var g2 := str(foe.get("gender", ""))
		if g1 != "" and g2 != "" and g1 != g2 and rng.randi_range(1, 100) <= 50:
			logs.append("%s 因为着迷而无法行动！" % _who(side, mon))
			return
	if int(vol.get("confused", 0)) > 0:
		var ct := int(vol["confused"]) - 1
		vol["confused"] = ct
		if ct <= 0:
			logs.append("%s 的混乱解除了！" % _who(side, mon))
		else:
			if rng.randi_range(1, 100) <= 50:
				_confusion_self_hit(battle, side, rng, logs)
				return
			logs.append("%s 正在混乱中…" % _who(side, mon))
	logs.append("%s 使用了 %s！" % [_who(side, mon), mk])
	vol["last_move_used"] = mk
	if effect == "focus_punch" and bool(vol.get("hit_this_turn", false)):
		logs.append("  但是 %s 因受到攻击而无法集中精神，招式失败了！" % _who(side, mon))
		return
	if effect == "snore" and str(mon["status"]) != "sleep":
		logs.append("  但是 %s 没有睡着，招式失败了！" % _who(side, mon))
		return
	var charge_effects := ["solar_beam", "semi_invulnerable", "razor_wind", "sky_attack", "skull_bash"]
	if charge_effects.has(effect):
		var no_charge := effect == "solar_beam" and str(battle.get("weather", "none")) == "sun" and int(battle.get("weather_turns", 1)) > 0
		if not no_charge and str(vol.get("charging", "")) != mk:
			vol["charging"] = mk
			if effect == "semi_invulnerable":
				vol["invulnerable"] = "dig" if mk == "DIG" else ("dive" if mk == "DIVE" else "air")
				logs.append("  %s %s！" % [_who(side, mon), "钻入了地下" if mk == "DIG" else ("潜入了水中" if mk == "DIVE" else "飞向了高空")])
			elif effect == "skull_bash":
				logs.append("  %s 把头缩了起来！" % _who(side, mon))
				_change_stage(mon, "defense", 1, logs, _who(side, mon))
			elif effect == "solar_beam":
				logs.append("  %s 吸收了光线！" % _who(side, mon))
			elif effect == "sky_attack":
				logs.append("  %s 飞向了高空！" % _who(side, mon))
			else:
				logs.append("  %s 卷起了风！" % _who(side, mon))
			return
		if str(vol.get("charging", "")) == mk:
			vol["charging"] = ""
			vol["invulnerable"] = ""
	var target_field := str(move.get("target", "selected"))
	var target_side := side
	if target_field != "user":
		target_side = foe_side
	var tgt: Dictionary = battle[target_side] as Dictionary
	var self_target := target_side == side
	if not self_target and bool((tgt["volatile"] as Dictionary).get("protect", false)):
		logs.append("  但是 %s 被保护住了，没有受到影响！" % _who(target_side, tgt))
		return
	if not self_target and str((tgt["volatile"] as Dictionary).get("invulnerable", "")) != "":
		var inv := str((tgt["volatile"] as Dictionary).get("invulnerable", ""))
		if not (inv == "dig" and (effect == "earthquake" or effect == "magnitude")):
			logs.append("  但是没有命中！")
			return
	var opts := _battle_opts(battle, target_side)
	var acc := BattleCalc.accuracy_check(mon["rec"] as Dictionary, mon, tgt["rec"] as Dictionary, tgt, move, opts)
	var hit_ok := true
	if bool(vol.get("lock_on", false)):
		vol["lock_on"] = false
		logs.append("  因为锁定，招式必定命中！")
	elif not bool(acc.get("always_hit", false)):
		hit_ok = rng.randi_range(1, 100) <= int(acc.get("percent", 100))
	if not hit_ok:
		logs.append("  但是没有命中！")
		if effect == "recoil_if_miss":
			var crash := maxi(1, int(int(mon["max_hp"]) / 2))
			mon["hp"] = maxi(0, int(mon["hp"]) - crash)
			logs.append("  %s 摔倒了，受到 %d 点伤害！" % [_who(side, mon), crash])
			if int(mon["hp"]) <= 0:
				mon["hp"] = 0
				mon["fainted"] = true
				logs.append("  %s 倒下了！" % _who(side, mon))
		return
	var pclass := str(move.get("damage_class", "physical"))
	var is_damage := pclass == "physical" or pclass == "special"
	if not is_damage:
		_status_move(battle, side, target_side, move, effect, rng, logs)
		return
	if effect == "dream_eater" and str(tgt["status"]) != "sleep":
		logs.append("  但是 %s 没有睡着，招式失败了！" % _who(target_side, tgt))
		return
	# 特殊固定伤害 / 一击必杀
	if effect == "ohko":
		if int(tgt["level"]) > int(mon["level"]):
			logs.append("  但是 %s 的等级太高，招式失败了！" % _who(target_side, tgt))
			return
		if BattleCalc.ability_key(str(tgt.get("ability", ""))) == "STURDY":
			logs.append("  但是 %s 的结实特性使一击必杀无效！" % _who(target_side, tgt))
			return
		var eff_ohko := BattleCalc.effectiveness(str(move.get("type", "NORMAL")), tgt["types"] as Array, battle.get("chart", {}) as Dictionary, str(tgt.get("ability", "")))
		if bool(eff_ohko.get("immune", false)) or float(eff_ohko.get("multiplier", 1.0)) <= 0.0:
			logs.append("  但是对 %s 没有效果…" % _who(target_side, tgt))
			return
		tgt["hp"] = 0
		tgt["fainted"] = true
		logs.append("  一击必杀！%s 倒下了！" % _who(target_side, tgt))
		return
	var fixed_dmg := -1
	match effect:
		"dragon_rage":
			fixed_dmg = 40
		"sonicboom":
			fixed_dmg = 20
		"level_damage":
			fixed_dmg = int(mon["level"])
		"psywave":
			fixed_dmg = maxi(1, int(int(mon["level"]) * rng.randi_range(50, 150) / 100))
		"super_fang":
			fixed_dmg = maxi(1, int(int(tgt["hp"]) / 2))
		"endeavor":
			if int(tgt["hp"]) <= int(mon["hp"]):
				logs.append("  但是招式失败了！")
				return
			fixed_dmg = int(tgt["hp"]) - int(mon["hp"])
	if fixed_dmg >= 0:
		if not self_target and int((tgt["volatile"] as Dictionary).get("sub_hp", 0)) > 0:
			_absorb_by_substitute(tgt, _who(target_side, tgt), fixed_dmg, logs)
			return
		fixed_dmg = _try_survive_ko(tgt, _who(target_side, tgt), fixed_dmg, rng, logs)
		var dmg_fixed := mini(fixed_dmg, int(tgt["hp"]))
		tgt["hp"] = int(tgt["hp"]) - dmg_fixed
		if not self_target:
			(tgt["volatile"] as Dictionary)["hit_this_turn"] = true
		logs.append("  对 %s 造成了 %d 点固定伤害！" % [_who(target_side, tgt), dmg_fixed])
		if int(tgt["hp"]) <= 0:
			tgt["hp"] = 0
			tgt["fainted"] = true
			logs.append("  %s 倒下了！" % _who(target_side, tgt))
		else:
			_secondary_effect(battle, side, target_side, move, effect, dmg_fixed, rng, logs)
			BattleItems.try_berry(tgt, _who(target_side, tgt), rng, logs)
			_check_recoil_self(battle, side, logs)
		BattleItems.shell_bell_heal(mon, _who(side, mon), dmg_fixed, logs)
		return
	# 攻击次数
	var hits := 1
	match effect:
		"double_hit", "twineedle":
			hits = 2
		"triple_kick":
			hits = 3
		"multi_hit":
			hits = _multi_hit_count(rng)
		"beat_up":
			hits = 2
	var total := 0
	var any_hit := false
	for i in hits:
		if bool(tgt.get("fainted", false)) or bool(mon.get("fainted", false)):
			break
		var use_move := _prepare_attack_move(battle, side, target_side, move, effect, rng)
		if effect == "triple_kick":
			use_move["power"] = 10 * (i + 1)
		var res := BattleCalc.calculate_damage(mon["rec"] as Dictionary, mon, tgt["rec"] as Dictionary, tgt, use_move, _battle_opts(battle, target_side), battle.get("chart", {}) as Dictionary)
		if not bool(res.get("ok", false)):
			break
		if bool(res.get("immune", false)):
			if i == 0:
				logs.append("  对 %s 没有效果…" % _who(target_side, tgt))
			break
		if not bool(res.get("is_damage_move", false)):
			break
		var crit_rolls_v = res.get("crit_rolls", {})
		var crit_rolls: Dictionary = crit_rolls_v as Dictionary if crit_rolls_v is Dictionary else {}
		var crit_info: Dictionary = res.get("crit", {}) as Dictionary
		var is_crit := false
		if bool(crit_info.get("possible", false)) and bool(crit_rolls.get("possible", false)):
			is_crit = rng.randi_range(1, maxi(1, int(crit_info.get("denominator", 16)))) == 1
		var roll_stats: Dictionary = (crit_rolls if is_crit else (res["normal"] as Dictionary)) as Dictionary
		var rolls: Array = roll_stats.get("rolls", []) as Array
		if rolls.is_empty():
			break
		var dmg := int(rolls[rng.randi_range(0, rolls.size() - 1)])
		if effect == "false_swipe" and dmg >= int(tgt["hp"]):
			dmg = maxi(0, int(tgt["hp"]) - 1)
			logs.append("  为目标保留了 1 点 HP！")
		elif not self_target and int((tgt["volatile"] as Dictionary).get("sub_hp", 0)) > 0:
			_absorb_by_substitute(tgt, _who(target_side, tgt), dmg, logs)
			any_hit = true
			continue
		else:
			dmg = _try_survive_ko(tgt, _who(target_side, tgt), dmg, rng, logs)
		dmg = mini(dmg, int(tgt["hp"]))
		tgt["hp"] = int(tgt["hp"]) - dmg
		if not self_target:
			(tgt["volatile"] as Dictionary)["hit_this_turn"] = true
		total += dmg
		any_hit = true
		var tags := ""
		if is_crit:
			tags += "，会心一击"
		var eff_v := float(res.get("effectiveness", 1.0))
		if eff_v > 1.0:
			tags += "，效果绝佳"
		elif eff_v < 1.0:
			tags += "，效果不理想"
		logs.append("  命中 %s，造成 %d 点伤害%s" % [_who(target_side, tgt), dmg, ("（%s）" % tags.substr(1)) if tags != "" else ""])
		# 接触类状态：火属性招式命中可解冻目标，雷击？略
		if int(tgt["hp"]) <= 0:
			tgt["hp"] = 0
			tgt["fainted"] = true
			logs.append("  %s 倒下了！" % _who(target_side, tgt))
			break
	if not any_hit:
		return
	_secondary_effect(battle, side, target_side, move, effect, total, rng, logs)
	_contact_ability(battle, side, target_side, move, rng, logs)
	if not bool(tgt.get("fainted", false)):
		if BattleItems.mon_item(mon) == "KINGS_ROCK" and effect != "flinch_hit" and effect != "twister" and effect != "flinch_minimize_hit":
			if rng.randi_range(1, 10) == 1:
				(tgt["volatile"] as Dictionary)["flinch"] = true
				logs.append("  %s 的王者之证使 %s 畏缩了！" % [_who(side, mon), _who(target_side, tgt)])
		BattleItems.try_berry(tgt, _who(target_side, tgt), rng, logs)
	BattleItems.shell_bell_heal(mon, _who(side, mon), total, logs)
	if effect == "explosion":
		pass
	elif mk == "STRUGGLE":
		var rc_s := maxi(1, int(total / 4))
		mon["hp"] = maxi(0, int(mon["hp"]) - rc_s)
		logs.append("  %s 受到了反作用力伤害 %d 点！" % [_who(side, mon), rc_s])
		if int(mon["hp"]) <= 0:
			mon["hp"] = 0
			mon["fainted"] = true
			logs.append("  %s 倒下了！" % _who(side, mon))
	_check_recoil_self(battle, side, logs)

static func _check_recoil_self(battle: Dictionary, side: String, logs: Array[String]) -> void:
	var mon: Dictionary = battle[side] as Dictionary
	if not bool(mon.get("fainted", false)) and int(mon["hp"]) <= 0:
		mon["hp"] = 0
		mon["fainted"] = true
		logs.append("  %s 倒下了！" % _who(side, mon))

## 接触类特性（被接触招式命中时触发）：静电 / 毒刺 / 火焰之躯 / 孢子 / 迷人之躯 / 粗糙皮肤
static func _contact_ability(battle: Dictionary, side: String, target_side: String, move: Dictionary, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var flags_v = move.get("flags", {})
	if not (flags_v is Dictionary) or not bool((flags_v as Dictionary).get("contact", false)):
		return
	var atk: Dictionary = battle[side] as Dictionary
	var dfn: Dictionary = battle[target_side] as Dictionary
	if bool(atk.get("fainted", false)) or bool(dfn.get("fainted", false)):
		return
	var ab := BattleCalc.ability_key(str(dfn.get("ability", "")))
	if ab == "" or ab == "NONE":
		return
	var ulabel := _who(side, atk)
	var tlabel := _who(target_side, dfn)
	match ab:
		"STATIC":
			if rng.randi_range(1, 100) <= 30:
				logs.append("  %s 的静电特性发动了！" % tlabel)
				_apply_status(battle, side, "paralysis", rng, logs)
		"POISON_POINT":
			if rng.randi_range(1, 100) <= 30:
				logs.append("  %s 的毒刺特性发动了！" % tlabel)
				_apply_status(battle, side, "poison", rng, logs)
		"FLAME_BODY":
			if rng.randi_range(1, 100) <= 30:
				logs.append("  %s 的火焰之躯特性发动了！" % tlabel)
				_apply_status(battle, side, "burn", rng, logs)
		"EFFECT_SPORE":
			if rng.randi_range(1, 100) <= 30:
				logs.append("  %s 的孢子特性发动了！" % tlabel)
				var pick: String = ["sleep", "paralysis", "poison"][rng.randi_range(0, 2)]
				_apply_status(battle, side, pick, rng, logs)
		"CUTE_CHARM":
			if rng.randi_range(1, 100) <= 30:
				var g1 := str(atk.get("gender", ""))
				var g2 := str(dfn.get("gender", ""))
				if g1 != "" and g2 != "" and g1 != g2 and not bool((atk["volatile"] as Dictionary).get("attract", false)):
					logs.append("  %s 的迷人之躯特性发动了！" % tlabel)
					(atk["volatile"] as Dictionary)["attract"] = true
					logs.append("  %s 对 %s 着迷了！" % [tlabel, ulabel])
		"ROUGH_SKIN":
			var rs := mini(maxi(1, int(int(atk["max_hp"]) / 16)), int(atk["hp"]))
			atk["hp"] = int(atk["hp"]) - rs
			logs.append("  %s 的粗糙皮肤使 %s 受到了 %d 点伤害！" % [tlabel, ulabel, rs])
			_check_recoil_self(battle, side, logs)

static func _end_of_turn(battle: Dictionary, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	for s_v in ["a", "b"]:
		var s := str(s_v)
		var mon: Dictionary = battle[s] as Dictionary
		if bool(mon.get("fainted", false)):
			continue
		var max_hp := int(mon["max_hp"])
		var label := _who(s, mon)
		var status := str(mon["status"])
		if status == "burn" or status == "poison":
			var dmg := 1
			var text := BattleCalc.status_cn(status)
			if status == "poison" and bool((mon["volatile"] as Dictionary).get("toxic", false)):
				var vol: Dictionary = mon["volatile"] as Dictionary
				var cnt := maxi(1, int(vol.get("toxic_counter", 1)))
				dmg = maxi(1, int(max_hp * cnt / 16))
				vol["toxic_counter"] = cnt + 1
				text = "剧毒"
			else:
				dmg = maxi(1, int(max_hp / 8))
			dmg = mini(dmg, int(mon["hp"]))
			mon["hp"] = int(mon["hp"]) - dmg
			logs.append("%s 受到%s伤害 %d 点！" % [label, text, dmg])
			if int(mon["hp"]) <= 0:
				mon["hp"] = 0
				mon["fainted"] = true
				logs.append("%s 倒下了！" % label)
				continue
		var vol2: Dictionary = mon["volatile"] as Dictionary
		if int(vol2.get("trap_turns", 0)) > 0:
			var td := mini(maxi(1, int(max_hp / 16)), int(mon["hp"]))
			mon["hp"] = int(mon["hp"]) - td
			vol2["trap_turns"] = int(vol2["trap_turns"]) - 1
			logs.append("%s 受到束缚伤害 %d 点！" % [label, td])
			if int(vol2["trap_turns"]) <= 0:
				logs.append("%s 的束缚解除了！" % label)
			if int(mon["hp"]) <= 0:
				mon["hp"] = 0
				mon["fainted"] = true
				logs.append("%s 倒下了！" % label)
				continue
		if bool(vol2.get("leech_seed", false)):
			var other_s := other_side(s)
			var other: Dictionary = battle[other_s] as Dictionary
			if not bool(other.get("fainted", false)):
				var ld := mini(maxi(1, int(max_hp / 8)), int(mon["hp"]))
				mon["hp"] = int(mon["hp"]) - ld
				logs.append("寄生种子吸取了 %s %d 点 HP！" % [label, ld])
				if BattleCalc.ability_key(str(mon.get("ability", ""))) == "LIQUID_OOZE":
					other["hp"] = maxi(0, int(other["hp"]) - ld)
					logs.append("  %s 的污泥浆使 %s 受到了 %d 点伤害！" % [label, _who(other_s, other), ld])
					if int(other["hp"]) <= 0:
						other["hp"] = 0
						other["fainted"] = true
						logs.append("  %s 倒下了！" % _who(other_s, other))
				else:
					other["hp"] = mini(int(other["max_hp"]), int(other["hp"]) + ld)
				if int(mon["hp"]) <= 0:
					mon["hp"] = 0
					mon["fainted"] = true
					logs.append("%s 倒下了！" % label)
					continue
		if bool(vol2.get("curse", false)):
			var cd := mini(maxi(1, int(max_hp / 4)), int(mon["hp"]))
			mon["hp"] = int(mon["hp"]) - cd
			logs.append("%s 受到诅咒伤害 %d 点！" % [label, cd])
			if int(mon["hp"]) <= 0:
				mon["hp"] = 0
				mon["fainted"] = true
				logs.append("%s 倒下了！" % label)
				continue
		if bool(vol2.get("nightmare", false)) and str(mon["status"]) == "sleep":
			var nd := mini(maxi(1, int(max_hp / 4)), int(mon["hp"]))
			mon["hp"] = int(mon["hp"]) - nd
			logs.append("%s 受到噩梦伤害 %d 点！" % [label, nd])
			if int(mon["hp"]) <= 0:
				mon["hp"] = 0
				mon["fainted"] = true
				logs.append("%s 倒下了！" % label)
				continue
		if int(vol2.get("yawn_turns", 0)) > 0:
			vol2["yawn_turns"] = int(vol2["yawn_turns"]) - 1
			if int(vol2["yawn_turns"]) <= 0:
				_apply_status(battle, s, "sleep", rng, logs)
		if bool(vol2.get("ingrain", false)):
			_heal(mon, maxi(1, int(max_hp / 16)), logs, label)
		if int(vol2.get("wish_turns", 0)) > 0:
			vol2["wish_turns"] = int(vol2["wish_turns"]) - 1
			if int(vol2["wish_turns"]) <= 0:
				if _heal(mon, maxi(1, int(max_hp / 2)), logs, label) > 0:
					logs.append("  %s 的愿望实现了！" % label)
		# 回合末特性：雨盘 RAIN_DISH / 加速 SPEED_BOOST / 蜕皮 SHED_SKIN
		var ab_e := BattleCalc.ability_key(str(mon.get("ability", "")))
		if ab_e == "RAIN_DISH" and str(battle.get("weather", "none")) == "rain" and int(battle.get("weather_turns", 0)) > 0:
			_heal(mon, maxi(1, int(max_hp / 16)), logs, label)
		elif ab_e == "SPEED_BOOST":
			_change_stage(mon, "speed", 1, logs, label)
		elif ab_e == "SHED_SKIN" and str(mon["status"]) != "none":
			if rng.randi_range(1, 100) <= 33:
				mon["status"] = "none"
				mon["status_turns"] = 0
				(mon["volatile"] as Dictionary)["toxic"] = false
				logs.append("%s 的蜕皮特性治愈了异常状态！" % label)
		# 持续回合计数：挑衅 / 再来一次 / 封印
		if int(vol2.get("taunt_turns", 0)) > 0:
			vol2["taunt_turns"] = int(vol2["taunt_turns"]) - 1
			if int(vol2["taunt_turns"]) <= 0:
				logs.append("%s 的挑衅解除了！" % label)
		if int(vol2.get("encore_turns", 0)) > 0:
			vol2["encore_turns"] = int(vol2["encore_turns"]) - 1
			if int(vol2["encore_turns"]) <= 0:
				vol2["encore_move"] = ""
				logs.append("%s 的再来一次解除了！" % label)
		if int(vol2.get("disabled_turns", 0)) > 0:
			vol2["disabled_turns"] = int(vol2["disabled_turns"]) - 1
			if int(vol2["disabled_turns"]) <= 0:
				logs.append("%s 的 %s 不再被封印了！" % [label, str(vol2.get("disabled", ""))])
				vol2["disabled"] = ""
		BattleItems.leftovers_heal(mon, label, logs)
		BattleItems.try_berry(mon, label, rng, logs)
	# 天气持续伤害
	var weather := str(battle.get("weather", "none"))
	if weather == "sandstorm" or weather == "hail":
		logs.append("场上刮起了%s！" % ("沙暴" if weather == "sandstorm" else "冰雹"))
		for s_v2 in ["a", "b"]:
			var s2 := str(s_v2)
			var mon2: Dictionary = battle[s2] as Dictionary
			if bool(mon2.get("fainted", false)):
				continue
			var types: Array = mon2["types"] as Array
			var immune := false
			if weather == "sandstorm":
				immune = types.has("ROCK") or types.has("GROUND") or types.has("STEEL")
			else:
				immune = types.has("ICE")
			if not immune:
				var wd := mini(maxi(1, int(int(mon2["max_hp"]) / 16)), int(mon2["hp"]))
				mon2["hp"] = int(mon2["hp"]) - wd
				logs.append("%s 受到%s伤害 %d 点！" % [_who(s2, mon2), "沙暴" if weather == "sandstorm" else "冰雹", wd])
				if int(mon2["hp"]) <= 0:
					mon2["hp"] = 0
					mon2["fainted"] = true
					logs.append("%s 倒下了！" % _who(s2, mon2))
	# 天气计时
	if weather != "none":
		var wt := int(battle.get("weather_turns", 0)) - 1
		battle["weather_turns"] = maxi(0, wt)
		if wt <= 0:
			battle["weather"] = "none"
			logs.append("天气恢复了正常。")
	# 场地计时与回合末清理
	for s_v3 in ["a", "b"]:
		var s3 := str(s_v3)
		var mon3: Dictionary = battle[s3] as Dictionary
		var vol3: Dictionary = mon3["volatile"] as Dictionary
		vol3["protect"] = false
		vol3["flinch"] = false
		vol3["endure"] = false
		vol3["hit_this_turn"] = false
		var scr: Dictionary = (battle["screens"] as Dictionary)[s3] as Dictionary
		if int(scr.get("reflect", 0)) > 0:
			scr["reflect"] = int(scr["reflect"]) - 1
			if int(scr["reflect"]) <= 0:
				logs.append("%s的反射壁消失了！" % side_label(s3))
		if int(scr.get("light_screen", 0)) > 0:
			scr["light_screen"] = int(scr["light_screen"]) - 1
			if int(scr["light_screen"]) <= 0:
				logs.append("%s的光墙消失了！" % side_label(s3))
		if int(scr.get("safeguard", 0)) > 0:
			scr["safeguard"] = int(scr["safeguard"]) - 1
			if int(scr["safeguard"]) <= 0:
				logs.append("%s的神秘守护解除了！" % side_label(s3))
		if int(scr.get("mist", 0)) > 0:
			scr["mist"] = int(scr["mist"]) - 1
			if int(scr["mist"]) <= 0:
				logs.append("%s的白雾散去了！" % side_label(s3))

static func _award_exp(battle: Dictionary, winner_side: String, loser_side: String, logs: Array[String]) -> void:
	var winner: Dictionary = battle[winner_side] as Dictionary
	var loser: Dictionary = battle[loser_side] as Dictionary
	if bool(winner.get("fainted", false)) or int(winner["level"]) >= 100:
		return
	var gain_res := BattleCalc.exp_gain(loser["rec"] as Dictionary, int(loser["level"]), {"participants": 1, "lucky_egg": BattleItems.mon_item(winner) == "LUCKY_EGG"})
	var gain := int(gain_res.get("gain", 0))
	if gain <= 0:
		return
	logs.append("%s 击败了 %s，获得了 %d 点经验值！" % [_who(winner_side, winner), str(loser["name"]), gain])
	var prog := BattleCalc.level_progress(str(winner["growth_rate"]), int(winner["level"]), int(winner["exp_in_level"]), gain)
	var old_lv := int(winner["level"])
	winner["exp_in_level"] = int(prog.get("exp_after_in_level", 0))
	winner["exp_total"] = int(prog.get("total_exp_after", 0))
	if int(prog.get("levels_gained", 0)) > 0:
		var old_max := int(winner["max_hp"])
		var new_lv := int(prog.get("level_after", old_lv))
		winner["level"] = new_lv
		var new_stats := BreedingCalc.calc_stats(winner["rec"] as Dictionary, new_lv, str(winner["nature"]), winner["ivs"] as Dictionary, winner["evs"] as Dictionary)
		winner["stats"] = new_stats
		var new_max := maxi(1, int(new_stats.get("hp", old_max)))
		winner["max_hp"] = new_max
		winner["hp"] = clampi(int(winner["hp"]) + maxi(0, new_max - old_max), 1, new_max)
		logs.append("  %s 升到了 Lv%d！（HP 上限 %d → %d）" % [_who(winner_side, winner), new_lv, old_max, new_max])

static func simulate_turn(battle: Dictionary, move_a: String, move_b: String, rng: RandomNumberGenerator) -> Dictionary:
	var logs: Array[String] = []
	if not bool(battle.get("ok", false)):
		logs.append("对战尚未初始化。")
		return {"ok": false, "logs": logs, "turn": 0, "finished": true, "winner": ""}
	if bool(battle.get("finished", false)):
		logs.append("对战已经结束。")
		return {"ok": false, "logs": logs, "turn": int(battle.get("turn", 1)) - 1, "finished": true, "winner": str(battle.get("winner", ""))}
	var a: Dictionary = battle["a"] as Dictionary
	var b: Dictionary = battle["b"] as Dictionary
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var entry_v = battle.get("entry_logs", null)
	if entry_v is Array and not (entry_v as Array).is_empty():
		for line_v in (entry_v as Array):
			logs.append(str(line_v))
		(entry_v as Array).clear()
	var turn_no := int(battle.get("turn", 1))
	logs.append("—— 第 %d 回合 ——" % turn_no)
	var ma_raw := move_a.strip_edges().to_upper()
	var mb_raw := move_b.strip_edges().to_upper()
	var ma := ma_raw
	var mb := mb_raw
	if not is_item_action(ma) and (ma == "" or not moves_data.has(ma)):
		ma = ai_choose_move(battle, "a", rng)
	if not is_item_action(mb) and (mb == "" or not moves_data.has(mb)):
		mb = ai_choose_move(battle, "b", rng)
	var pa := 6 if is_item_action(ma) else int((moves_data.get(ma, {}) as Dictionary).get("priority", 0))
	var pb := 6 if is_item_action(mb) else int((moves_data.get(mb, {}) as Dictionary).get("priority", 0))
	var qc_a := false
	var qc_b := false
	if pa == pb:
		if not is_item_action(ma) and BattleItems.mon_item(a) == "QUICK_CLAW" and not bool(a.get("fainted", false)) and rng.randi_range(1, 5) == 1:
			qc_a = true
		if not is_item_action(mb) and BattleItems.mon_item(b) == "QUICK_CLAW" and not bool(b.get("fainted", false)) and rng.randi_range(1, 5) == 1:
			qc_b = true
	var first := "a"
	var second := "b"
	if pa < pb:
		first = "b"
		second = "a"
	elif pa == pb:
		if qc_a and not qc_b:
			first = "a"
			second = "b"
		elif qc_b and not qc_a:
			first = "b"
			second = "a"
		else:
			var sa := speed_of(a, battle)
			var sb := speed_of(b, battle)
			if sb > sa:
				first = "b"
				second = "a"
			elif sb == sa and rng.randi_range(0, 1) == 1:
				first = "b"
				second = "a"
	if qc_a:
		logs.append("%s 的先制之爪发动了！" % _who("a", a))
	if qc_b:
		logs.append("%s 的先制之爪发动了！" % _who("b", b))
	var moves_by_side := {"a": ma, "b": mb}
	for s_v in [first, second]:
		var s := str(s_v)
		var actor: Dictionary = battle[s] as Dictionary
		var opp_side := other_side(s)
		var opp: Dictionary = battle[opp_side] as Dictionary
		if bool(actor.get("fainted", false)) or bool(opp.get("fainted", false)):
			continue
		var act_str := str(moves_by_side.get(s, ""))
		if is_item_action(act_str):
			_use_item_action(battle, s, item_from_action(act_str), logs)
		else:
			_execute_move(battle, s, act_str, rng, logs)
	if not bool(a.get("fainted", false)) and not bool(b.get("fainted", false)):
		_end_of_turn(battle, rng, logs)
	var finished := false
	var winner := ""
	if bool(a.get("fainted", false)) or bool(b.get("fainted", false)):
		finished = true
		if bool(a.get("fainted", false)) and bool(b.get("fainted", false)):
			winner = "draw"
			logs.append("== 双方同时倒下，平局！ ==")
		elif bool(b.get("fainted", false)):
			winner = "a"
			_award_exp(battle, "a", "b", logs)
			logs.append("== 对战结束：%s 获胜！ ==" % side_label("a"))
		else:
			winner = "b"
			_award_exp(battle, "b", "a", logs)
			logs.append("== 对战结束：%s 获胜！ ==" % side_label("b"))
		battle["finished"] = true
		battle["winner"] = winner
	battle["turn"] = turn_no + 1
	return {
		"ok": true, "logs": logs, "turn": turn_no, "finished": finished,
		"winner": winner, "a_hp": int(a["hp"]), "b_hp": int(b["hp"]),
		"a_max_hp": int(a["max_hp"]), "b_max_hp": int(b["max_hp"]),
	}

static func ai_choose_move(battle: Dictionary, side: String, rng: RandomNumberGenerator, opts: Dictionary = {}) -> String:
	var mon: Dictionary = battle[side] as Dictionary
	var foe: Dictionary = battle[other_side(side)] as Dictionary
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var smart := bool(opts.get("smart", false))
	var aggression := clampf(float(opts.get("aggression", 1.0)), 0.5, 2.0)
	var chaos := clampf(float(opts.get("chaos", 0.2 if not smart else 0.06)), 0.0, 1.0)
	var foe_pressure := float(foe.get("hp", 1)) / float(maxi(1, int(foe.get("max_hp", 1))))
	var avail := available_moves(mon)
	var lock := str((mon.get("volatile", {}) as Dictionary).get("choice_lock", ""))
	if BattleItems.mon_item(mon) == "CHOICE_BAND" and lock != "":
		if (mon["moves"] as Array).has(lock) and int((mon["pp"] as Dictionary).get(lock, 0)) > 0:
			var only: Array[String] = [lock]
			avail = only
		else:
			avail = [] as Array[String]
	if avail.is_empty():
		return "STRUGGLE" if moves_data.has("STRUGGLE") else ""
	var best := avail[0]
	var best_score := -1.0
	for mk in avail:
		var mv: Dictionary = moves_data.get(mk, {}) as Dictionary
		var score := 0.0
		var pclass := str(mv.get("damage_class", "physical"))
		var power := int(mv.get("power", 0))
		if (pclass == "physical" or pclass == "special") and (power > 0 or str(mv.get("effect", "")) in ["dragon_rage", "sonicboom", "level_damage", "psywave", "super_fang", "endeavor", "ohko", "flail", "eruption", "low_kick", "magnitude", "hidden_power", "return", "frustration", "present", "weather_ball"]):
			var mtype := str(mv.get("type", "NORMAL"))
			var eff := BattleCalc.effectiveness(mtype, foe["types"] as Array, battle.get("chart", {}) as Dictionary, str(foe.get("ability", "")))
			if bool(eff.get("immune", false)):
				score = 0.0
			else:
				var stab := 1.5 if (mon["types"] as Array).has(mtype) else 1.0
				var acc := int(mv.get("accuracy", 100))
				var acc_f := 1.0 if acc <= 0 else clampf(float(acc) / 100.0, 0.1, 1.0)
				var p := power if power > 0 else 50
				score = float(p) * float(eff.get("multiplier", 1.0)) * stab * acc_f
				if str(mon["status"]) == "burn" and pclass == "physical" and str(mon["ability"]) != "GUTS":
					score *= 0.5
				if str(mv.get("effect", "")) == "dream_eater" and str(foe["status"]) != "sleep":
					score = 0.0
		elif str(mv.get("effect", "")) in ["sleep", "confuse", "paralyze", "toxic", "will_o_wisp", "leech_seed", "reflect", "light_screen", "restore_hp", "softboiled", "synthesis", "recover", "attack_up_2", "swords_dance", "calm_mind", "dragon_dance", "bulk_up", "agility", "speed_up_2"]:
			score = 8.0
			if smart:
				var eff_name := str(mv.get("effect", ""))
				var foe_status := str(foe.get("status", "none"))
				if eff_name in ["sleep", "confuse", "paralyze", "toxic", "will_o_wisp"]:
					if foe_status != "none" or int((foe.get("volatile", {}) as Dictionary).get("confused", 0)) > 0:
						score = 0.5
				elif eff_name == "leech_seed":
					if bool((foe.get("volatile", {}) as Dictionary).get("leech_seed", false)):
						score = 0.5
				elif eff_name in ["restore_hp", "softboiled", "synthesis", "recover"]:
					var m_hp := float(mon.get("hp", 0)) / float(maxi(1, int(mon.get("max_hp", 1))))
					if m_hp > 0.75:
						score = 0.5
					elif m_hp < 0.45:
						score = 12.0
				else:
					var stages: Dictionary = mon.get("stages", {}) as Dictionary
					var maxed := true
					for st_k in ["attack", "defense", "special_attack", "special_defense", "speed"]:
						if int(stages.get(st_k, 0)) < 2:
							maxed = false
							break
					if maxed:
						score = 0.5
				# 属性/速度强化：对手血量偏高时更有价值
				if score >= 8.0 and foe_pressure < 0.4:
					score *= 0.7
		else:
			score = 3.0
		if smart:
			# 进攻倾向：对方血量低时提高伤害招权重；己方残血时略保守
			var is_damage := str(mv.get("damage_class", "physical")) in ["physical", "special"] and int(mv.get("power", 0)) > 0
			if is_damage:
				score *= aggression if foe_pressure > 0.5 else aggression * 1.1
		if score > best_score:
			best_score = score
			best = mk
	if rng.randf() < chaos and not avail.is_empty():
		return avail[rng.randi_range(0, avail.size() - 1)]
	return best

static func simulate_battle(battle: Dictionary, max_turns: int, rng: RandomNumberGenerator) -> Dictionary:
	var all_logs: Array[String] = []
	var turns_run := 0
	var limit := maxi(1, max_turns)
	while not bool(battle.get("finished", false)) and turns_run < limit:
		var res := simulate_turn(battle, "", "", rng)
		if not bool(res.get("ok", false)):
			break
		for line_v in (res.get("logs", []) as Array):
			all_logs.append(str(line_v))
		turns_run += 1
	var done := bool(battle.get("finished", false))
	if not done:
		all_logs.append("已达到回合上限（%d 回合），对战尚未结束。" % limit)
	return {
		"ok": true, "logs": all_logs, "turns": turns_run,
		"finished": done, "winner": str(battle.get("winner", "")),
	}

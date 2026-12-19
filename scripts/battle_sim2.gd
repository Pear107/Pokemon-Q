extends RefCounted

## 回合制 2v2（双打）对战模拟：双方各 2 只同时在场，4 只按先制 / 速度排序行动。
## 单体招式可指定敌方 ① ②；范围招式（对手全体 / 全场）逐目标命中与结算并享受双打减伤；
## 反射壁 / 光墙在双打下减伤 2/3；支持帮手（支援同伴下一招 ×1.5）与掩护（吸引对方单体攻击）。
## 其余命中、暴击、属性相性、异常状态、能力等级、天气与经验升级沿用 BattleSim / BattleCalc。

const BattleCalc = preload("res://scripts/battle_calc.gd")
const BattleSim = preload("res://scripts/battle_sim.gd")
const BattleItems = preload("res://scripts/battle_items.gd")
const BreedingCalc = preload("res://scripts/breeding_calc.gd")

const SIDE_CN := {"a": "我方", "b": "敌方"}
const SLOT_MARK: Array[String] = ["①", "②"]
const ALL_STATS: Array[String] = ["attack", "defense", "sp_attack", "sp_defense", "speed"]
const STAT_CN := {
	"attack": "攻击", "defense": "防御", "sp_attack": "特攻", "sp_defense": "特防",
	"speed": "速度", "accuracy": "命中", "evasion": "闪避",
}
const WEATHER_MOVES := {
	"sunny_day": "sun", "rain_dance": "rain", "sandstorm": "sandstorm", "hail": "hail",
}

static func make_rng(seed_value: int) -> RandomNumberGenerator:
	return BattleSim.make_rng(seed_value)

static func other_side(side: String) -> String:
	return "b" if side == "a" else "a"

static func side_label(side: String) -> String:
	return str(SIDE_CN.get(side, side))

static func label_of(mon: Dictionary) -> String:
	if mon.is_empty():
		return "？"
	var side := str(mon.get("side", "a"))
	var slot := clampi(int(mon.get("slot", 0)), 0, 1)
	return "%s%s %s" % [side_label(side), SLOT_MARK[slot], str(mon.get("name", "?"))]

static func mon_at(battle: Dictionary, side: String, slot: int) -> Dictionary:
	var sides: Dictionary = battle.get("sides", {}) as Dictionary
	var sd: Dictionary = sides.get(side, {}) as Dictionary
	var mons_v = sd.get("mons", [])
	if not (mons_v is Array):
		return {}
	var arr: Array = mons_v as Array
	if arr.is_empty():
		return {}
	return arr[clampi(slot, 0, arr.size() - 1)] as Dictionary

static func is_alive(mon: Dictionary) -> bool:
	return not mon.is_empty() and not bool(mon.get("fainted", false)) and int(mon.get("hp", 0)) > 0

static func alive_slots(battle: Dictionary, side: String) -> Array[int]:
	var out: Array[int] = []
	for i in 2:
		var m := mon_at(battle, side, i)
		if is_alive(m):
			out.append(i)
	return out

static func alive_mons(battle: Dictionary, side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in alive_slots(battle, side):
		out.append(mon_at(battle, side, i))
	return out

static func side_wiped(battle: Dictionary, side: String) -> bool:
	return alive_slots(battle, side).is_empty()

static func _prep_volatile(mon: Dictionary) -> void:
	var vol: Dictionary = mon["volatile"] as Dictionary
	vol["helping_hand"] = false
	vol["follow_me"] = false

static func _build_team(side: String, team_v: Array, moves_data: Dictionary, side_cn: String) -> Dictionary:
	if team_v.size() != 2:
		return {"ok": false, "reason": "%s需要 2 只宝可梦" % side_cn}
	var mons: Array = []
	for i in team_v.size():
		var entry_v = team_v[i]
		if not (entry_v is Dictionary):
			return {"ok": false, "reason": "%s队伍配置无效" % side_cn}
		var entry: Dictionary = entry_v as Dictionary
		var rec_v = entry.get("rec", null)
		if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
			return {"ok": false, "reason": "%s队伍缺少物种数据" % side_cn}
		var mon_opts: Dictionary = entry.duplicate()
		mon_opts.erase("rec")
		var mon := BattleSim._make_mon(side, rec_v as Dictionary, mon_opts, moves_data)
		if (mon["moves"] as Array).is_empty():
			return {"ok": false, "reason": "%s 在当前等级没有可用招式" % str(mon["name"])}
		mon["slot"] = i
		_prep_volatile(mon)
		mons.append(mon)
	return {"ok": true, "mons": mons}

## team_a / team_b：各 2 个字典 {"rec": 物种记录, "species": 键, "level": 等级, "moves": [...] ...}
static func new_battle(team_a: Array, team_b: Array, opts: Dictionary = {}) -> Dictionary:
	var moves_data_v = opts.get("moves_data", null)
	if not (moves_data_v is Dictionary):
		return {"ok": false, "reason": "缺少招式数据"}
	var moves_data: Dictionary = moves_data_v as Dictionary
	if moves_data.is_empty():
		return {"ok": false, "reason": "缺少招式数据"}
	if team_a.size() != 2 or team_b.size() != 2:
		return {"ok": false, "reason": "2v2 需要双方各 2 只宝可梦"}
	var chart_v = opts.get("chart", {})
	var chart: Dictionary = chart_v as Dictionary if chart_v is Dictionary else {}
	var built_a := _build_team("a", team_a, moves_data, "我方")
	if not bool(built_a.get("ok", false)):
		return built_a
	var built_b := _build_team("b", team_b, moves_data, "敌方")
	if not bool(built_b.get("ok", false)):
		return built_b
	var mons_a: Array = built_a["mons"] as Array
	var mons_b: Array = built_b["mons"] as Array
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
	return {
		"ok": true, "mode": "doubles", "turn": 1,
		"weather": weather, "weather_turns": wt,
		"finished": false, "winner": "", "reason": "",
		"bags": {"a": bag_a, "b": bag_b},
		"sides": {
			"a": {"mons": mons_a, "screens": {"reflect": 0, "light_screen": 0}},
			"b": {"mons": mons_b, "screens": {"reflect": 0, "light_screen": 0}},
		},
		"chart": chart, "moves_data": moves_data,
	}

static func _battle_opts(battle: Dictionary, def_side: String) -> Dictionary:
	var weather := str(battle.get("weather", "none"))
	if int(battle.get("weather_turns", 0)) <= 0:
		weather = "none"
	var sides: Dictionary = battle["sides"] as Dictionary
	var sd: Dictionary = sides.get(def_side, {}) as Dictionary
	var scr: Dictionary = sd.get("screens", {}) as Dictionary
	return {
		"weather": weather,
		"reflect": int(scr.get("reflect", 0)) > 0,
		"light_screen": int(scr.get("light_screen", 0)) > 0,
		"doubles": true,
	}

static func _change_stage(mon: Dictionary, stat: String, delta: int, logs: Array[String], label: String) -> int:
	if mon.is_empty() or delta == 0 or not (mon["stages"] as Dictionary).has(stat):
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

static func _apply_status(mon: Dictionary, label: String, status: String, rng: RandomNumberGenerator, logs: Array[String], toxic: bool = false) -> bool:
	if not is_alive(mon):
		return false
	var cur := str(mon["status"])
	if cur != "none":
		if cur == status:
			logs.append("  但是 %s 已经处于%s状态了！" % [label, BattleCalc.status_cn(cur)])
		else:
			logs.append("  但是 %s 已经处于%s状态，无法再陷入%s！" % [label, BattleCalc.status_cn(cur), BattleCalc.status_cn(status)])
		return false
	var types: Array = mon["types"] as Array
	if status == "burn" and types.has("FIRE"):
		logs.append("  但是 %s 是火属性，不会灼伤！" % label)
		return false
	if status == "poison" and (types.has("POISON") or types.has("STEEL")):
		logs.append("  但是 %s 是%s属性，不会中毒！" % [label, "毒" if types.has("POISON") else "钢"])
		return false
	if status == "freeze" and types.has("ICE"):
		logs.append("  但是 %s 是冰属性，不会冰冻！" % label)
		return false
	var ab := BattleCalc.ability_key(str(mon.get("ability", "")))
	if status == "sleep" and (ab == "INSOMNIA" or ab == "VITAL_SPIRIT"):
		logs.append("  但是 %s 的%s特性使其不会睡眠！" % [label, "不眠" if ab == "INSOMNIA" else "干劲"])
		return false
	if status == "freeze" and ab == "MAGMA_ARMOR":
		logs.append("  但是 %s 的熔岩铠甲特性使其不会冰冻！" % label)
		return false
	if status == "burn" and ab == "WATER_VEIL":
		logs.append("  但是 %s 的水幕特性使其不会灼伤！" % label)
		return false
	if status == "poison" and ab == "IMMUNITY":
		logs.append("  但是 %s 的免疫特性使其不会中毒！" % label)
		return false
	if status == "paralysis" and ab == "LIMBER":
		logs.append("  但是 %s 的柔软特性使其不会麻痹！" % label)
		return false
	mon["status"] = status
	if status == "sleep":
		mon["status_turns"] = rng.randi_range(2, 5)
	if status == "poison" and toxic:
		(mon["volatile"] as Dictionary)["toxic"] = true
		(mon["volatile"] as Dictionary)["toxic_counter"] = 1
		logs.append("  %s 陷入了剧毒状态！" % label)
	else:
		logs.append("  %s 陷入了%s状态！" % [label, BattleCalc.status_cn(status)])
	BattleItems.try_cure_berry(mon, label, logs)
	return true

static func _confuse(mon: Dictionary, label: String, rng: RandomNumberGenerator, logs: Array[String]) -> bool:
	if not is_alive(mon):
		return false
	if BattleCalc.ability_key(str(mon.get("ability", ""))) == "OWN_TEMPO":
		logs.append("  但是 %s 的自我意识特性使其不会混乱！" % label)
		return false
	var vol: Dictionary = mon["volatile"] as Dictionary
	if int(vol.get("confused", 0)) > 0:
		logs.append("  但是 %s 已经混乱了！" % label)
		return false
	vol["confused"] = rng.randi_range(2, 5)
	logs.append("  %s 陷入了混乱！" % label)
	BattleItems.try_cure_berry(mon, label, logs)
	return true

static func _apply_stat_effect(mon: Dictionary, label: String, parsed: Dictionary, logs: Array[String]) -> void:
	if bool(parsed.get("all", false)):
		for st in ALL_STATS:
			_change_stage(mon, st, 1, logs, label)
	else:
		_change_stage(mon, str(parsed.get("stat", "")), int(parsed.get("dir", 0)) * int(parsed.get("amount", 1)), logs, label)

static func _accuracy_hit(battle: Dictionary, actor: Dictionary, tgt: Dictionary, move: Dictionary, rng: RandomNumberGenerator) -> bool:
	var opts := _battle_opts(battle, str(tgt.get("side", "a")))
	var acc := BattleCalc.accuracy_check(actor["rec"] as Dictionary, actor, tgt["rec"] as Dictionary, tgt, move, opts)
	if bool(acc.get("always_hit", false)):
		return true
	return rng.randi_range(1, 100) <= int(acc.get("percent", 100))

static func _miss_log(logs: Array[String], tgt: Dictionary, multi: bool) -> void:
	if multi:
		logs.append("  对 %s 没有命中！" % label_of(tgt))
	else:
		logs.append("  但是没有命中！")

## 解析目标：user / both（对手全体）/ foes_and_ally（全场除自身）/ random / selected
static func _resolve_targets(battle: Dictionary, side: String, slot: int, move: Dictionary, target_slot_in: int, rng: RandomNumberGenerator, logs: Array[String]) -> Array[Dictionary]:
	var user := mon_at(battle, side, slot)
	var foe_side := other_side(side)
	var field := str(move.get("target", "selected"))
	var out: Array[Dictionary] = []
	if field == "user":
		out.append(user)
		return out
	if field == "opponents_field":
		return out
	if field == "both":
		for s in alive_slots(battle, foe_side):
			out.append(mon_at(battle, foe_side, s))
		return out
	if field == "foes_and_ally":
		for s in alive_slots(battle, foe_side):
			out.append(mon_at(battle, foe_side, s))
		for s2 in alive_slots(battle, side):
			if s2 != slot:
				out.append(mon_at(battle, side, s2))
		return out
	if field == "random":
		var rnd_slots := alive_slots(battle, foe_side)
		if not rnd_slots.is_empty():
			out.append(mon_at(battle, foe_side, int(rnd_slots[rng.randi_range(0, rnd_slots.size() - 1)])))
		return out
	var avail := alive_slots(battle, foe_side)
	if avail.is_empty():
		return out
	var ts := target_slot_in
	if ts < 0 or ts > 1 or not avail.has(ts):
		ts = slot if avail.has(slot) else int(avail[0])
	for s3 in alive_slots(battle, foe_side):
		var fm := mon_at(battle, foe_side, s3)
		if bool((fm.get("volatile", {}) as Dictionary).get("follow_me", false)) and s3 != ts:
			ts = s3
			logs.append("  %s 挡在了同伴前面！" % label_of(fm))
			break
	out.append(mon_at(battle, foe_side, ts))
	return out

static func _status_move(battle: Dictionary, side: String, slot: int, move: Dictionary, effect: String, targets: Array[Dictionary], rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var user := mon_at(battle, side, slot)
	var ulabel := label_of(user)
	var mtype := str(move.get("type", "NORMAL"))
	var multi := targets.size() > 1
	match effect:
		"sleep", "confuse", "toxic", "poison", "will_o_wisp":
			for tgt in targets:
				if not is_alive(tgt):
					continue
				if not _accuracy_hit(battle, user, tgt, move, rng):
					_miss_log(logs, tgt, multi)
					continue
				var tlabel := label_of(tgt)
				if effect == "sleep":
					_apply_status(tgt, tlabel, "sleep", rng, logs)
				elif effect == "confuse":
					_confuse(tgt, tlabel, rng, logs)
				elif effect == "toxic":
					_apply_status(tgt, tlabel, "poison", rng, logs, true)
				elif effect == "poison":
					_apply_status(tgt, tlabel, "poison", rng, logs)
				else:
					_apply_status(tgt, tlabel, "burn", rng, logs)
		"paralyze":
			for tgt in targets:
				if not is_alive(tgt):
					continue
				if not _accuracy_hit(battle, user, tgt, move, rng):
					_miss_log(logs, tgt, multi)
					continue
				if mtype == "ELECTRIC":
					var eff := BattleCalc.effectiveness(mtype, tgt["types"] as Array, battle.get("chart", {}) as Dictionary, str(tgt.get("ability", "")))
					if bool(eff.get("immune", false)):
						logs.append("  对 %s 没有效果…" % label_of(tgt))
						continue
				_apply_status(tgt, label_of(tgt), "paralysis", rng, logs)
		"leech_seed":
			for tgt in targets:
				if not is_alive(tgt):
					continue
				if not _accuracy_hit(battle, user, tgt, move, rng):
					_miss_log(logs, tgt, multi)
					continue
				var vol_t: Dictionary = tgt["volatile"] as Dictionary
				if (tgt["types"] as Array).has("GRASS"):
					logs.append("  但是 %s 是草属性，种子无法寄生！" % label_of(tgt))
				elif bool(vol_t.get("leech_seed", false)):
					logs.append("  但是 %s 已经被寄生种子寄生了！" % label_of(tgt))
				else:
					vol_t["leech_seed"] = true
					logs.append("  %s 被种下了寄生种子！" % label_of(tgt))
		"flatter", "swagger", "tickle":
			for tgt in targets:
				if not is_alive(tgt):
					continue
				if not _accuracy_hit(battle, user, tgt, move, rng):
					_miss_log(logs, tgt, multi)
					continue
				var tlabel2 := label_of(tgt)
				if effect == "flatter":
					_change_stage(tgt, "sp_attack", 1, logs, tlabel2)
					_confuse(tgt, tlabel2, rng, logs)
				elif effect == "swagger":
					_change_stage(tgt, "attack", 2, logs, tlabel2)
					_confuse(tgt, tlabel2, rng, logs)
				else:
					_change_stage(tgt, "attack", -1, logs, tlabel2)
					_change_stage(tgt, "defense", -1, logs, tlabel2)
		"teeter_dance":
			for s4 in ["a", "b"]:
				for s5 in alive_slots(battle, s4):
					var other := mon_at(battle, s4, s5)
					if other == user:
						continue
					if not _accuracy_hit(battle, user, other, move, rng):
						_miss_log(logs, other, true)
						continue
					_confuse(other, label_of(other), rng, logs)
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
			((battle["sides"] as Dictionary)[side] as Dictionary)["screens"]["reflect"] = 5
			logs.append("  %s的场上出现了反射壁（5 回合）！" % side_label(side))
		"light_screen":
			((battle["sides"] as Dictionary)[side] as Dictionary)["screens"]["light_screen"] = 5
			logs.append("  %s的场上出现了光墙（5 回合）！" % side_label(side))
		"sunny_day", "rain_dance", "sandstorm", "hail":
			_set_weather(battle, str(WEATHER_MOVES.get(effect, "none")), logs)
		"heal_bell", "refresh":
			var cured := false
			for s6 in alive_slots(battle, side):
				var ally := mon_at(battle, side, s6)
				if str(ally["status"]) != "none":
					ally["status"] = "none"
					ally["status_turns"] = 0
					(ally["volatile"] as Dictionary)["toxic"] = false
					(ally["volatile"] as Dictionary)["toxic_counter"] = 0
					logs.append("  %s 的异常状态解除了！" % label_of(ally))
					cured = true
			if not cured:
				logs.append("  但是没有需要解除的状态。")
		"pain_split":
			var ptgt: Dictionary = {}
			for t3 in targets:
				if is_alive(t3):
					ptgt = t3
					break
			if ptgt.is_empty():
				logs.append("  但是没有目标…")
			else:
				var avg := int((int(user["hp"]) + int(ptgt["hp"])) / 2)
				user["hp"] = clampi(avg, 1, int(user["max_hp"]))
				ptgt["hp"] = clampi(avg, 1, int(ptgt["max_hp"]))
				logs.append("  双方 HP 被平均为 %d！" % avg)
		"belly_drum":
			if int(user["hp"]) <= int(int(user["max_hp"]) / 2):
				logs.append("  但是 HP 不足一半，招式失败了！")
			else:
				user["hp"] = int(user["hp"]) - int(int(user["max_hp"]) / 2)
				(user["stages"] as Dictionary)["attack"] = 6
				logs.append("  %s 削减一半 HP，攻击提升到了最大！" % ulabel)
		"haze":
			for s7 in ["a", "b"]:
				for s8 in 2:
					var m4 := mon_at(battle, s7, s8)
					if m4.is_empty():
						continue
					for st in BattleCalc.STAGE_KEYS:
						(m4["stages"] as Dictionary)[str(st)] = 0
			logs.append("  场上所有能力等级被重置了！")
		"psych_up":
			var ptgt2: Dictionary = {}
			for t4 in targets:
				if is_alive(t4):
					ptgt2 = t4
					break
			if not ptgt2.is_empty():
				for st2 in BattleCalc.STAGE_KEYS:
					(user["stages"] as Dictionary)[str(st2)] = int((ptgt2["stages"] as Dictionary).get(str(st2), 0))
				logs.append("  %s 复制了对手的能力等级！" % ulabel)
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
		"minimize":
			_change_stage(user, "evasion", 1, logs, ulabel)
		"defense_curl":
			_change_stage(user, "defense", 1, logs, ulabel)
		"helping_hand":
			var ally_mon: Dictionary = {}
			for s9 in alive_slots(battle, side):
				if s9 != slot:
					ally_mon = mon_at(battle, side, s9)
					break
			if ally_mon.is_empty():
				logs.append("  但是没有可以支援的同伴！")
			else:
				(ally_mon["volatile"] as Dictionary)["helping_hand"] = true
				logs.append("  %s 正在帮助 %s！" % [ulabel, label_of(ally_mon)])
		"follow_me":
			(user["volatile"] as Dictionary)["follow_me"] = true
			logs.append("  %s 吸引了对手的注意！" % ulabel)
		"spikes":
			logs.append("  对手的场地上布下了撒菱…（2v2 无替换上场，不结算入场伤害）")
		"splash", "teleport":
			logs.append("  但是什么也没有发生！")
		_:
			var parsed := BattleSim._stat_effect_parts(effect)
			if bool(parsed.get("ok", false)):
				if bool(parsed.get("self", false)):
					_apply_stat_effect(user, ulabel, parsed, logs)
				else:
					for tgt2 in targets:
						if not is_alive(tgt2):
							continue
						if not _accuracy_hit(battle, user, tgt2, move, rng):
							_miss_log(logs, tgt2, multi)
							continue
						_apply_stat_effect(tgt2, label_of(tgt2), parsed, logs)
			else:
				logs.append("  但是招式效果没有发生…")

static func _multi_hit_count(rng: RandomNumberGenerator) -> int:
	var roll := rng.randi_range(1, 100)
	var acc := 0
	for pair in [[2, 35], [3, 35], [4, 15], [5, 15]]:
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

static func _prepare_attack_move(battle: Dictionary, user: Dictionary, tgt: Dictionary, move: Dictionary, effect: String, rng: RandomNumberGenerator) -> Dictionary:
	var use_move: Dictionary = move.duplicate()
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
			use_move["power"] = 100
		"rage":
			use_move["power"] = int(move.get("power", 20))
		"beat_up":
			use_move["power"] = int(move.get("power", 10))
		"secret_power":
			use_move["power"] = int(move.get("power", 70))
		"triple_kick":
			use_move["power"] = 10
	return use_move

static func _check_recoil_self(mon: Dictionary, logs: Array[String]) -> void:
	if not bool(mon.get("fainted", false)) and int(mon["hp"]) <= 0:
		mon["hp"] = 0
		mon["fainted"] = true
		logs.append("  %s 倒下了！" % label_of(mon))

## 对单个命中目标的追加效果：异常 / 混乱 / 畏缩 / 能力变化 / 束缚 / 破墙 / 清除麻痹
static func _secondary_target(battle: Dictionary, side: String, slot: int, tgt: Dictionary, move: Dictionary, effect: String, damage: int, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	if not is_alive(tgt):
		return
	var user := mon_at(battle, side, slot)
	var ulabel := label_of(user)
	var tlabel := label_of(tgt)
	match effect:
		"brick_break":
			var scr: Dictionary = ((battle["sides"] as Dictionary)[str(tgt["side"])] as Dictionary)["screens"] as Dictionary
			if int(scr.get("reflect", 0)) > 0 or int(scr.get("light_screen", 0)) > 0:
				scr["reflect"] = 0
				scr["light_screen"] = 0
				logs.append("  %s 一侧的反射壁 / 光墙被破坏了！" % side_label(str(tgt["side"])))
		"smellingsalt":
			if str(tgt["status"]) == "paralysis":
				tgt["status"] = "none"
				logs.append("  %s 的麻痹状态被解除了！" % tlabel)
		"trap":
			var vol_t: Dictionary = tgt["volatile"] as Dictionary
			if int(vol_t.get("trap_turns", 0)) <= 0:
				vol_t["trap_turns"] = rng.randi_range(2, 5)
				logs.append("  %s 被束缚住了！" % tlabel)
	# 追加效果（_hit / 特殊）
	var chance := int(move.get("secondary_effect_chance", 0))
	if chance <= 0 and effect.ends_with("_hit"):
		chance = 100
	if BattleCalc.ability_key(str(user.get("ability", ""))) == "SERENE_GRACE" and chance > 0 and chance < 100:
		chance = mini(100, chance * 2)
	var add_status := ""
	var add_confuse := false
	var add_flinch := false
	var parsed := BattleSim._stat_effect_parts(effect)
	var stat_self := false
	if effect == "all_stats_up_hit":
		parsed = BattleSim._stat_effect_parts("all_stats_up")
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
		stat_self = bool(parsed.get("self", false)) and not effect.ends_with("_down_hit")
	var has_add := add_status != "" or add_confuse or add_flinch or effect == "tri_attack" or (bool(parsed.get("ok", false)) and stat_self)
	if not has_add:
		return
	if rng.randi_range(1, 100) > chance:
		return
	if effect == "tri_attack":
		add_status = ["burn", "paralysis", "freeze"][rng.randi_range(0, 2)]
	if add_status != "":
		_apply_status(tgt, tlabel, add_status, rng, logs)
	elif add_confuse:
		_confuse(tgt, tlabel, rng, logs)
	elif add_flinch:
		(tgt["volatile"] as Dictionary)["flinch"] = true
		logs.append("  %s 畏缩了！" % tlabel)
	elif bool(parsed.get("ok", false)):
		if stat_self:
			if is_alive(user):
				_apply_stat_effect(user, ulabel, parsed, logs)
		else:
			_apply_stat_effect(tgt, tlabel, parsed, logs)

## 自身效果与反作用力：整次招式结算一次
static func _secondary_self(battle: Dictionary, side: String, slot: int, move: Dictionary, effect: String, damage: int, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var user := mon_at(battle, side, slot)
	if not is_alive(user):
		return
	var ulabel := label_of(user)
	var user_ab := BattleCalc.ability_key(str(user.get("ability", "")))
	match effect:
		"absorb", "dream_eater":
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
		"overheat":
			_change_stage(user, "sp_attack", -2, logs, ulabel)
		"superpower":
			_change_stage(user, "attack", -1, logs, ulabel)
			_change_stage(user, "defense", -1, logs, ulabel)
		"rapid_spin":
			var vol_u: Dictionary = user["volatile"] as Dictionary
			if bool(vol_u.get("leech_seed", false)) or int(vol_u.get("trap_turns", 0)) > 0:
				vol_u["leech_seed"] = false
				vol_u["trap_turns"] = 0
				logs.append("  %s 摆脱了寄生种子与束缚！" % ulabel)
		"thaw_hit":
			if str(user["status"]) == "freeze":
				user["status"] = "none"
				logs.append("  %s 解冻了！" % ulabel)
		"recharge":
			(user["volatile"] as Dictionary)["recharge"] = true
			logs.append("  %s 需要休息一回合，下一回合无法行动！" % ulabel)
		"explosion":
			user["hp"] = 0
			user["fainted"] = true
			logs.append("  %s 受到了爆炸波及，倒下了！" % ulabel)
		"rage":
			_change_stage(user, "attack", 1, logs, ulabel)

static func _confusion_self_hit(mon: Dictionary, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var stats: Dictionary = mon["stats"] as Dictionary
	var stages: Dictionary = mon["stages"] as Dictionary
	var atk_stat := BattleCalc.apply_stage(int(stats.get("attack", 1)), int(stages.get("attack", 0)))
	var def_stat := maxi(1, BattleCalc.apply_stage(int(stats.get("defense", 1)), int(stages.get("defense", 0))))
	var lv := int(mon["level"])
	var base := int(int(int(2 * lv / 5) + 2) * 40 * atk_stat / def_stat / 50) + 2
	var dmg := maxi(1, int(base * rng.randi_range(85, 100) / 100))
	dmg = mini(dmg, int(mon["hp"]))
	mon["hp"] = int(mon["hp"]) - dmg
	logs.append("  %s 在混乱中攻击了自己，受到 %d 点伤害！" % [label_of(mon), dmg])
	if int(mon["hp"]) <= 0:
		mon["hp"] = 0
		mon["fainted"] = true
		logs.append("  %s 倒下了！" % label_of(mon))

static func _execute_move(battle: Dictionary, side: String, slot: int, move_key_in: String, target_slot_in: int, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	var mon := mon_at(battle, side, slot)
	if not is_alive(mon):
		return
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var vol: Dictionary = mon["volatile"] as Dictionary
	var item := BattleItems.mon_item(mon)
	var locked := str(vol.get("choice_lock", ""))
	var mk := move_key_in.to_upper()
	var known: bool = (mon["moves"] as Array).has(mk)
	if item == "CHOICE_BAND" and locked != "":
		mk = locked
		known = (mon["moves"] as Array).has(mk)
		if known and int((mon["pp"] as Dictionary).get(mk, 0)) <= 0:
			mk = "STRUGGLE" if moves_data.has("STRUGGLE") else ""
			known = false
	elif mk == "" or (not known and mk != "STRUGGLE") or (known and int((mon["pp"] as Dictionary).get(mk, 0)) <= 0):
		var avail := BattleSim.available_moves(mon)
		if avail.is_empty():
			mk = "STRUGGLE" if moves_data.has("STRUGGLE") else ""
			known = false
		else:
			mk = avail[0]
			known = true
	if mk == "" or not moves_data.has(mk):
		logs.append("%s 没有可用招式！" % label_of(mon))
		return
	var move: Dictionary = moves_data.get(mk, {}) as Dictionary
	var effect := str(move.get("effect", "hit"))
	if mk != "STRUGGLE" and known:
		var pp_now := maxi(0, int((mon["pp"] as Dictionary).get(mk, 0)) - 1)
		(mon["pp"] as Dictionary)[mk] = pp_now
		if item == "CHOICE_BAND" and str(vol.get("choice_lock", "")) == "":
			vol["choice_lock"] = mk
		if pp_now == 0 and BattleItems.mon_item(mon) == "LEPPA_BERRY":
			BattleItems.on_pp_depleted(mon, label_of(mon), mk, logs)
	if bool(vol.get("recharge", false)):
		vol["recharge"] = false
		logs.append("%s 需要休息，无法行动！" % label_of(mon))
		return
	var status := str(mon["status"])
	if status == "sleep":
		var st := int(mon["status_turns"]) - 1
		mon["status_turns"] = st
		if st <= 0:
			mon["status"] = "none"
			logs.append("%s 醒过来了！" % label_of(mon))
		else:
			logs.append("%s 正在睡觉，无法行动！" % label_of(mon))
			return
	elif status == "freeze":
		if rng.randi_range(1, 100) <= 20:
			mon["status"] = "none"
			logs.append("%s 解冻了！" % label_of(mon))
		else:
			logs.append("%s 被冻住了，无法行动！" % label_of(mon))
			return
	if status == "paralysis" and rng.randi_range(1, 100) <= 25:
		logs.append("%s 因麻痹而无法行动！" % label_of(mon))
		return
	if bool(vol.get("flinch", false)):
		vol["flinch"] = false
		logs.append("%s 畏缩了，无法行动！" % label_of(mon))
		return
	vol["flinch"] = false
	if int(vol.get("confused", 0)) > 0:
		var ct := int(vol["confused"]) - 1
		vol["confused"] = ct
		if ct <= 0:
			logs.append("%s 的混乱解除了！" % label_of(mon))
		else:
			if rng.randi_range(1, 100) <= 50:
				_confusion_self_hit(mon, rng, logs)
				return
			logs.append("%s 正在混乱中…" % label_of(mon))
	logs.append("%s 使用了 %s！" % [label_of(mon), mk])
	var targets := _resolve_targets(battle, side, slot, move, target_slot_in, rng, logs)
	if targets.is_empty():
		if effect == "spikes":
			_status_move(battle, side, slot, move, effect, targets, rng, logs)
		else:
			logs.append("  但是没有目标…")
		return
	var pclass := str(move.get("damage_class", "physical"))
	var is_damage := pclass == "physical" or pclass == "special"
	if not is_damage:
		_status_move(battle, side, slot, move, effect, targets, rng, logs)
		return
	if effect == "dream_eater":
		var filtered: Array[Dictionary] = []
		for t_f in targets:
			if str(t_f.get("status", "none")) == "sleep":
				filtered.append(t_f)
			else:
				logs.append("  但是 %s 没有睡着，招式失败了！" % label_of(t_f))
		targets = filtered
		if targets.is_empty():
			return
	if effect == "ohko":
		var tgt0: Dictionary = targets[0]
		if int(tgt0["level"]) > int(mon["level"]):
			logs.append("  但是 %s 的等级太高，招式失败了！" % label_of(tgt0))
			return
		if BattleCalc.ability_key(str(tgt0.get("ability", ""))) == "STURDY":
			logs.append("  但是 %s 的结实特性使一击必杀无效！" % label_of(tgt0))
			return
		var eff_ohko := BattleCalc.effectiveness(str(move.get("type", "NORMAL")), tgt0["types"] as Array, battle.get("chart", {}) as Dictionary, str(tgt0.get("ability", "")))
		if bool(eff_ohko.get("immune", false)) or float(eff_ohko.get("multiplier", 1.0)) <= 0.0:
			logs.append("  但是对 %s 没有效果…" % label_of(tgt0))
			return
		tgt0["hp"] = 0
		tgt0["fainted"] = true
		logs.append("  一击必杀！%s 倒下了！" % label_of(tgt0))
		return
	var fixed_dmg := -1
	var first_tgt: Dictionary = targets[0]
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
			fixed_dmg = maxi(1, int(int(first_tgt["hp"]) / 2))
		"endeavor":
			if int(first_tgt["hp"]) <= int(mon["hp"]):
				logs.append("  但是招式失败了！")
				return
			fixed_dmg = int(first_tgt["hp"]) - int(mon["hp"])
	if fixed_dmg >= 0:
		var total_fixed := 0
		for tgt_f in targets:
			if not is_alive(tgt_f):
				continue
			var fd := fixed_dmg
			if fd >= int(tgt_f["hp"]) and BattleItems.mon_item(tgt_f) == "FOCUS_BAND" and rng.randi_range(1, 10) == 1:
				fd = maxi(0, int(tgt_f["hp"]) - 1)
				logs.append("  %s 的气势头带撑住了！" % label_of(tgt_f))
			var dmg_fixed := mini(fd, int(tgt_f["hp"]))
			tgt_f["hp"] = int(tgt_f["hp"]) - dmg_fixed
			total_fixed += dmg_fixed
			logs.append("  对 %s 造成了 %d 点固定伤害！" % [label_of(tgt_f), dmg_fixed])
			if int(tgt_f["hp"]) <= 0:
				tgt_f["hp"] = 0
				tgt_f["fainted"] = true
				logs.append("  %s 倒下了！" % label_of(tgt_f))
			else:
				_secondary_target(battle, side, slot, tgt_f, move, effect, fixed_dmg, rng, logs)
				BattleItems.try_berry(tgt_f, label_of(tgt_f), rng, logs)
		_secondary_self(battle, side, slot, move, effect, total_fixed, rng, logs)
		BattleItems.shell_bell_heal(mon, label_of(mon), total_fixed, logs)
		_check_recoil_self(mon, logs)
		return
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
	var multi_target := targets.size() > 1
	var total_all := 0
	var any_hit := false
	var helped := bool(vol.get("helping_hand", false))
	for tgt in targets:
		if not is_alive(tgt) or not is_alive(mon):
			continue
		var tside := str(tgt.get("side", other_side(side)))
		var tlabel := label_of(tgt)
		if bool((tgt["volatile"] as Dictionary).get("protect", false)):
			logs.append("  但是 %s 被保护住了，没有受到影响！" % tlabel)
			continue
		var dmg_this := 0
		var hit_target := false
		for i in hits:
			if not is_alive(tgt) or not is_alive(mon):
				break
			if i == 0:
				if not _accuracy_hit(battle, mon, tgt, move, rng):
					_miss_log(logs, tgt, multi_target)
					break
			var use_move := _prepare_attack_move(battle, mon, tgt, move, effect, rng)
			if effect == "triple_kick":
				use_move["power"] = 10 * (i + 1)
			if helped and i == 0:
				use_move["power"] = maxi(1, int(round(float(int(use_move.get("power", 0))) * 1.5)))
			var res := BattleCalc.calculate_damage(mon["rec"] as Dictionary, mon, tgt["rec"] as Dictionary, tgt, use_move, _battle_opts(battle, tside), battle.get("chart", {}) as Dictionary)
			if not bool(res.get("ok", false)):
				break
			if bool(res.get("immune", false)):
				if i == 0:
					logs.append("  对 %s 没有效果…" % tlabel)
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
			elif dmg >= int(tgt["hp"]) and BattleItems.mon_item(tgt) == "FOCUS_BAND" and rng.randi_range(1, 10) == 1:
				dmg = maxi(0, int(tgt["hp"]) - 1)
				logs.append("  %s 的气势头带撑住了！" % tlabel)
			dmg = mini(dmg, int(tgt["hp"]))
			tgt["hp"] = int(tgt["hp"]) - dmg
			dmg_this += dmg
			total_all += dmg
			hit_target = true
			any_hit = true
			var tags := ""
			if is_crit:
				tags += "，会心一击"
			var eff_v := float(res.get("effectiveness", 1.0))
			if eff_v > 1.0:
				tags += "，效果绝佳"
			elif eff_v < 1.0:
				tags += "，效果不理想"
			logs.append("  命中 %s，造成 %d 点伤害%s" % [tlabel, dmg, ("（%s）" % tags.substr(1)) if tags != "" else ""])
			if int(tgt["hp"]) <= 0:
				tgt["hp"] = 0
				tgt["fainted"] = true
				logs.append("  %s 倒下了！" % tlabel)
				break
		if hit_target:
			_secondary_target(battle, side, slot, tgt, move, effect, dmg_this, rng, logs)
			if is_alive(tgt):
				if BattleItems.mon_item(mon) == "KINGS_ROCK" and effect != "flinch_hit" and effect != "twister" and effect != "flinch_minimize_hit":
					if rng.randi_range(1, 10) == 1:
						(tgt["volatile"] as Dictionary)["flinch"] = true
						logs.append("  %s 的王者之证使 %s 畏缩了！" % [label_of(mon), tlabel])
				BattleItems.try_berry(tgt, tlabel, rng, logs)
	if any_hit:
		if helped:
			vol["helping_hand"] = false
		_secondary_self(battle, side, slot, move, effect, total_all, rng, logs)
		if mk == "STRUGGLE":
			var rc_s := maxi(1, int(total_all / 4))
			mon["hp"] = maxi(0, int(mon["hp"]) - rc_s)
			logs.append("  %s 受到了反作用力伤害 %d 点！" % [label_of(mon), rc_s])
	elif effect == "explosion":
		vol["helping_hand"] = false
		_secondary_self(battle, side, slot, move, effect, 0, rng, logs)
	BattleItems.shell_bell_heal(mon, label_of(mon), total_all, logs)
	_check_recoil_self(mon, logs)

static func _end_of_turn(battle: Dictionary, rng: RandomNumberGenerator, logs: Array[String]) -> void:
	for side in ["a", "b"]:
		var foe_side := other_side(side)
		for slot in 2:
			var mon := mon_at(battle, side, slot)
			if not is_alive(mon):
				continue
			var max_hp := int(mon["max_hp"])
			var label := label_of(mon)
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
				var drainers := alive_mons(battle, foe_side)
				if not drainers.is_empty():
					var other: Dictionary = drainers[0]
					var ld := mini(maxi(1, int(max_hp / 8)), int(mon["hp"]))
					mon["hp"] = int(mon["hp"]) - ld
					other["hp"] = mini(int(other["max_hp"]), int(other["hp"]) + ld)
					logs.append("寄生种子吸取了 %s %d 点 HP！" % [label, ld])
					if int(mon["hp"]) <= 0:
						mon["hp"] = 0
						mon["fainted"] = true
						logs.append("%s 倒下了！" % label)
						continue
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
			BattleItems.leftovers_heal(mon, label, logs)
			BattleItems.try_berry(mon, label, rng, logs)
	var weather := str(battle.get("weather", "none"))
	if weather == "sandstorm" or weather == "hail":
		logs.append("场上刮起了%s！" % ("沙暴" if weather == "sandstorm" else "冰雹"))
		for side2 in ["a", "b"]:
			for slot2 in 2:
				var mon2 := mon_at(battle, side2, slot2)
				if not is_alive(mon2):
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
					logs.append("%s 受到%s伤害 %d 点！" % [label_of(mon2), "沙暴" if weather == "sandstorm" else "冰雹", wd])
					if int(mon2["hp"]) <= 0:
						mon2["hp"] = 0
						mon2["fainted"] = true
						logs.append("%s 倒下了！" % label_of(mon2))
	if weather != "none":
		var wt := int(battle.get("weather_turns", 0)) - 1
		battle["weather_turns"] = maxi(0, wt)
		if wt <= 0:
			battle["weather"] = "none"
			logs.append("天气恢复了正常。")
	for side3 in ["a", "b"]:
		for slot3 in 2:
			var mon3 := mon_at(battle, side3, slot3)
			if mon3.is_empty():
				continue
			var vol3: Dictionary = mon3["volatile"] as Dictionary
			vol3["protect"] = false
			vol3["flinch"] = false
			vol3["follow_me"] = false
			vol3["helping_hand"] = false
		var scr: Dictionary = ((battle["sides"] as Dictionary)[side3] as Dictionary)["screens"] as Dictionary
		if int(scr.get("reflect", 0)) > 0:
			scr["reflect"] = int(scr["reflect"]) - 1
			if int(scr["reflect"]) <= 0:
				logs.append("%s的反射壁消失了！" % side_label(side3))
		if int(scr.get("light_screen", 0)) > 0:
			scr["light_screen"] = int(scr["light_screen"]) - 1
			if int(scr["light_screen"]) <= 0:
				logs.append("%s的光墙消失了！" % side_label(side3))

static func _award_exp(battle: Dictionary, winner_side: String, loser_side: String, logs: Array[String]) -> void:
	var winners := alive_mons(battle, winner_side)
	var losers: Array[Dictionary] = []
	for slot in 2:
		var m := mon_at(battle, loser_side, slot)
		if bool(m.get("fainted", false)):
			losers.append(m)
	if winners.is_empty() or losers.is_empty():
		return
	var participants := maxi(1, winners.size())
	for w in winners:
		if int(w["level"]) >= 100:
			continue
		var total_gain := 0
		var detail: Array[String] = []
		for l in losers:
			var gain_res := BattleCalc.exp_gain(l["rec"] as Dictionary, int(l["level"]), {"participants": participants, "lucky_egg": BattleItems.mon_item(w) == "LUCKY_EGG"})
			var g := int(gain_res.get("gain", 0))
			if g > 0:
				total_gain += g
				detail.append("%s +%d" % [str(l["name"]), g])
		if total_gain <= 0:
			continue
		logs.append("%s 获得经验值 %d 点（%s，参战 %d 只平分）！" % [label_of(w), total_gain, "、".join(detail), participants])
		var prog := BattleCalc.level_progress(str(w["growth_rate"]), int(w["level"]), int(w["exp_in_level"]), total_gain)
		var old_lv := int(w["level"])
		w["exp_in_level"] = int(prog.get("exp_after_in_level", 0))
		w["exp_total"] = int(prog.get("total_exp_after", 0))
		if int(prog.get("levels_gained", 0)) > 0:
			var old_max := int(w["max_hp"])
			var new_lv := int(prog.get("level_after", old_lv))
			w["level"] = new_lv
			var new_stats := BreedingCalc.calc_stats(w["rec"] as Dictionary, new_lv, str(w["nature"]), w["ivs"] as Dictionary, w["evs"] as Dictionary)
			w["stats"] = new_stats
			var new_max := maxi(1, int(new_stats.get("hp", old_max)))
			w["max_hp"] = new_max
			w["hp"] = clampi(int(w["hp"]) + maxi(0, new_max - old_max), 1, new_max)
			logs.append("  %s 升到了 Lv%d！（HP 上限 %d → %d）" % [label_of(w), new_lv, old_max, new_max])

static func _normalize_action(raw) -> Dictionary:
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		return {"move": str(d.get("move", "")).strip_edges().to_upper(), "target": int(d.get("target", -1))}
	if raw is String:
		return {"move": (raw as String).strip_edges().to_upper(), "target": -1}
	return {"move": "", "target": -1}

static func _use_item_action2(battle: Dictionary, side: String, slot: int, item_in: String, logs: Array[String]) -> bool:
	var mon := mon_at(battle, side, slot)
	var key := BattleItems.normalize_item(item_in)
	if key == "NONE":
		logs.append("%s 没有选择道具！" % label_of(mon))
		return false
	if not is_alive(mon) and not bool(BattleItems.item_effect(key).get("revive", false)):
		logs.append("%s 已经倒下，无法使用道具！" % label_of(mon))
		return false
	var bags_v = battle.get("bags", null)
	if not (bags_v is Dictionary):
		logs.append("%s 没有可用道具！" % label_of(mon))
		return false
	var bags: Dictionary = bags_v as Dictionary
	var bag_v = bags.get(side, null)
	if not (bag_v is Dictionary):
		logs.append("%s 没有可用道具！" % label_of(mon))
		return false
	var bag: Dictionary = bag_v as Dictionary
	if int(bag.get(key, 0)) <= 0:
		logs.append("%s 的背包里没有 %s 了！" % [label_of(mon), BattleItems.item_cn(key)])
		return false
	var res := BattleItems.use_battle_item(mon, label_of(mon), key, logs)
	if not bool(res.get("ok", false)):
		logs.append("  使用 %s 失败：%s" % [BattleItems.item_cn(key), str(res.get("reason", "无法使用"))])
		return false
	bag[key] = int(bag.get(key, 0)) - 1
	return true

static func simulate_turn(battle: Dictionary, actions_a: Array, actions_b: Array, rng: RandomNumberGenerator) -> Dictionary:
	var logs: Array[String] = []
	if not bool(battle.get("ok", false)):
		logs.append("对战尚未初始化。")
		return {"ok": false, "logs": logs, "turn": 0, "finished": true, "winner": ""}
	if bool(battle.get("finished", false)):
		logs.append("对战已经结束。")
		return {"ok": false, "logs": logs, "turn": int(battle.get("turn", 1)) - 1, "finished": true, "winner": str(battle.get("winner", ""))}
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var turn_no := int(battle.get("turn", 1))
	logs.append("—— 第 %d 回合 ——" % turn_no)
	var actions := {}
	for side in ["a", "b"]:
		var arr: Array = actions_a if side == "a" else actions_b
		for slot in 2:
			var mon := mon_at(battle, side, slot)
			if not is_alive(mon):
				continue
			var raw = null
			if arr.size() > slot:
				raw = arr[slot]
			var act := _normalize_action(raw)
			var mk := str(act.get("move", ""))
			if not BattleSim.is_item_action(mk) and (mk == "" or not moves_data.has(mk)):
				act = ai_choose_action(battle, side, slot, rng)
			actions["%s%d" % [side, slot]] = act
	var order: Array = []
	for side2 in ["a", "b"]:
		for slot2 in 2:
			var key := "%s%d" % [side2, slot2]
			if not actions.has(key):
				continue
			var mon2 := mon_at(battle, side2, slot2)
			var mk2 := str((actions[key] as Dictionary).get("move", ""))
			var is_item2 := BattleSim.is_item_action(mk2)
			var mv2: Dictionary = moves_data.get(mk2, {}) as Dictionary
			var qc := false
			if not is_item2 and BattleItems.mon_item(mon2) == "QUICK_CLAW" and is_alive(mon2) and rng.randi_range(1, 5) == 1:
				qc = true
			order.append({
				"key": key, "side": side2, "slot": slot2,
				"priority": 6 if is_item2 else int(mv2.get("priority", 0)),
				"qc": qc,
				"speed": BattleSim.speed_of(mon2, battle),
				"tie": rng.randi_range(0, 1000000),
			})
			if qc:
				logs.append("%s 的先制之爪发动了！" % label_of(mon2))
	order.sort_custom(func(x, y) -> bool:
		var dx: Dictionary = x as Dictionary
		var dy: Dictionary = y as Dictionary
		if int(dx["priority"]) != int(dy["priority"]):
			return int(dx["priority"]) > int(dy["priority"])
		if bool(dx["qc"]) != bool(dy["qc"]):
			return bool(dx["qc"])
		if int(dx["speed"]) != int(dy["speed"]):
			return int(dx["speed"]) > int(dy["speed"])
		return int(dx["tie"]) < int(dy["tie"])
	)
	for entry_v in order:
		if side_wiped(battle, "a") or side_wiped(battle, "b"):
			break
		var entry: Dictionary = entry_v as Dictionary
		var s := str(entry["side"])
		var sl := int(entry["slot"])
		var actor := mon_at(battle, s, sl)
		if not is_alive(actor):
			continue
		var act2: Dictionary = actions[str(entry["key"])] as Dictionary
		var act2_move := str(act2.get("move", ""))
		if BattleSim.is_item_action(act2_move):
			_use_item_action2(battle, s, sl, BattleSim.item_from_action(act2_move), logs)
		else:
			_execute_move(battle, s, sl, act2_move, int(act2.get("target", -1)), rng, logs)
	if not side_wiped(battle, "a") and not side_wiped(battle, "b"):
		_end_of_turn(battle, rng, logs)
	var finished := false
	var winner := ""
	if side_wiped(battle, "a") or side_wiped(battle, "b"):
		finished = true
		if side_wiped(battle, "a") and side_wiped(battle, "b"):
			winner = "draw"
			logs.append("== 双方同时倒下，平局！ ==")
		elif side_wiped(battle, "b"):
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
		"ok": true, "logs": logs, "turn": turn_no, "finished": finished, "winner": winner,
	}

static func ai_choose_action(battle: Dictionary, side: String, slot: int, rng: RandomNumberGenerator) -> Dictionary:
	var mon := mon_at(battle, side, slot)
	var moves_data: Dictionary = battle["moves_data"] as Dictionary
	var foe_side := other_side(side)
	var foe_slots := alive_slots(battle, foe_side)
	var avail := BattleSim.available_moves(mon)
	var lock := str((mon.get("volatile", {}) as Dictionary).get("choice_lock", ""))
	if BattleItems.mon_item(mon) == "CHOICE_BAND" and lock != "":
		if (mon["moves"] as Array).has(lock) and int((mon["pp"] as Dictionary).get(lock, 0)) > 0:
			var only: Array[String] = [lock]
			avail = only
		else:
			avail = [] as Array[String]
	if avail.is_empty():
		if moves_data.has("STRUGGLE"):
			return {"move": "STRUGGLE", "target": int(foe_slots[0]) if not foe_slots.is_empty() else -1}
		return {"move": "", "target": -1}
	if foe_slots.is_empty():
		return {"move": avail[0], "target": -1}
	var best_move: String = avail[0]
	var best_target := int(foe_slots[0])
	var best_score := -1.0
	for mk in avail:
		var mv: Dictionary = moves_data.get(mk, {}) as Dictionary
		var field := str(mv.get("target", "selected"))
		var pclass := str(mv.get("damage_class", "physical"))
		var power := int(mv.get("power", 0))
		var effect := str(mv.get("effect", ""))
		var special_effects := ["dragon_rage", "sonicboom", "level_damage", "psywave", "super_fang", "endeavor", "ohko", "flail", "eruption", "low_kick", "magnitude", "hidden_power", "return", "frustration", "present", "weather_ball"]
		var is_dmg := (pclass == "physical" or pclass == "special") and (power > 0 or special_effects.has(effect))
		if is_dmg:
			var mtype := str(mv.get("type", "NORMAL"))
			var acc_i := int(mv.get("accuracy", 100))
			var acc_f := 1.0 if acc_i <= 0 else clampf(float(acc_i) / 100.0, 0.1, 1.0)
			var stab := 1.5 if (mon["types"] as Array).has(mtype) else 1.0
			var spread := field == "both" or field == "foes_and_ally"
			var sum_score := 0.0
			var best_foe_score := -1.0
			var best_foe_slot := int(foe_slots[0])
			for fs in foe_slots:
				var foe := mon_at(battle, foe_side, fs)
				var eff := BattleCalc.effectiveness(mtype, foe["types"] as Array, battle.get("chart", {}) as Dictionary, str(foe.get("ability", "")))
				var one := 0.0
				if not bool(eff.get("immune", false)):
					var p := power if power > 0 else 50
					one = float(p) * float(eff.get("multiplier", 1.0)) * stab * acc_f
					if str(mon["status"]) == "burn" and pclass == "physical" and str(mon["ability"]) != "GUTS":
						one *= 0.5
				if effect == "dream_eater" and str(foe["status"]) != "sleep":
					one = 0.0
				sum_score += one
				if one > best_foe_score:
					best_foe_score = one
					best_foe_slot = fs
			var score := (sum_score * 0.75) if spread else best_foe_score
			var tgt_pick := best_foe_slot
			if score > best_score:
				best_score = score
				best_move = mk
				best_target = tgt_pick
		else:
			var score_s := 8.0 if ["sleep", "confuse", "paralyze", "toxic", "will_o_wisp", "leech_seed", "reflect", "light_screen", "restore_hp", "softboiled", "synthesis", "recover", "attack_up_2", "swords_dance", "calm_mind", "dragon_dance", "bulk_up", "agility", "speed_up_2", "helping_hand", "follow_me"].has(effect) else 3.0
			if score_s > best_score:
				best_score = score_s
				best_move = mk
				best_target = int(foe_slots[0])
	if rng.randf() < 0.2 and not avail.is_empty():
		best_move = avail[rng.randi_range(0, avail.size() - 1)]
		best_target = int(foe_slots[rng.randi_range(0, foe_slots.size() - 1)])
	return {"move": best_move, "target": best_target}

static func simulate_battle(battle: Dictionary, max_turns: int, rng: RandomNumberGenerator) -> Dictionary:
	var all_logs: Array[String] = []
	var turns_run := 0
	var limit := maxi(1, max_turns)
	while not bool(battle.get("finished", false)) and turns_run < limit:
		var res := simulate_turn(battle, [], [], rng)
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

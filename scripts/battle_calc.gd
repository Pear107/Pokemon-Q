extends RefCounted

## 战斗计算（第三世代绿宝石规则）：伤害 / 命中 / 暴击、捕捉、经验。
## 公式对齐 pokeemerald：CalculateBaseDamage / Cmd_critcalc / Cmd_typecalc /
## ApplyRandomDmgMultiplier / Cmd_accuracycheck / Cmd_handleballthrow / Cmd_getexp /
## gExperienceTables；已计入携带道具（BattleItems：能力 / 属性增强 / 光粉 / 焦点镜等），
## 未计入徽章（第三世代徽章不影响对战）与训练家 AI。

const BreedingCalc = preload("res://scripts/breeding_calc.gd")
const BattleItems = preload("res://scripts/battle_items.gd")

const STAT_KEYS: Array[String] = ["hp", "attack", "defense", "sp_attack", "sp_defense", "speed"]
const STAGE_KEYS: Array[String] = ["attack", "defense", "sp_attack", "sp_defense", "speed", "accuracy", "evasion"]
const STAGE_CN := {
	"attack": "攻击", "defense": "防御", "sp_attack": "特攻",
	"sp_defense": "特防", "accuracy": "命中", "evasion": "闪避",
}
## gStatStageRatios：-6 … +6 的 分子 / 分母
const STAGE_RATIOS: Array = [
	[10, 40], [10, 35], [10, 30], [10, 25], [10, 20], [10, 15],
	[10, 10],
	[15, 10], [20, 10], [25, 10], [30, 10], [35, 10], [40, 10],
]
## sAccuracyStageRatios：-6 … +6 的 分子 / 分母
const ACC_STAGE_RATIOS: Array = [
	[33, 100], [36, 100], [43, 100], [50, 100], [60, 100], [75, 100],
	[1, 1],
	[133, 100], [166, 100], [2, 1], [233, 100], [133, 50], [3, 1],
]
## sCriticalHitChance：暴击等级 0..4 对应 1/N
const CRIT_CHANCES: Array[int] = [16, 8, 4, 3, 2]

const STATUSES: Array = [
	["none", "无"], ["burn", "灼伤"], ["paralysis", "麻痹"],
	["poison", "中毒"], ["sleep", "睡眠"], ["freeze", "冰冻"],
]
const WEATHERS: Array = [
	["none", "无"], ["sun", "晴天"], ["rain", "下雨"], ["hail", "冰雹"], ["sandstorm", "沙暴"],
]
const BALLS: Array = [
	["POKE_BALL", "精灵球", "10"], ["GREAT_BALL", "超级球", "15"], ["ULTRA_BALL", "高级球", "20"],
	["MASTER_BALL", "大师球", "必中"], ["SAFARI_BALL", "沙狐球", "15"],
	["NET_BALL", "捕网球", "10 / 30"], ["DIVE_BALL", "潜水球", "10 / 35"],
	["NEST_BALL", "巢穴球", "10 · 等级<40"], ["REPEAT_BALL", "重复球", "10 / 30"],
	["TIMER_BALL", "计时球", "10–40"], ["LUXURY_BALL", "豪华球", "10"],
	["PREMIER_BALL", "纪念球", "10"],
]
const BALL_CN := {
	"POKE_BALL": "精灵球", "GREAT_BALL": "超级球", "ULTRA_BALL": "高级球",
	"MASTER_BALL": "大师球", "SAFARI_BALL": "沙狐球", "NET_BALL": "捕网球",
	"DIVE_BALL": "潜水球", "NEST_BALL": "巢穴球", "REPEAT_BALL": "重复球",
	"TIMER_BALL": "计时球", "LUXURY_BALL": "豪华球", "PREMIER_BALL": "纪念球",
}
const GROWTH_CN := {
	"medium_fast": "较快", "erratic": "不规律", "fluctuating": "波动",
	"medium_slow": "较慢", "fast": "快", "slow": "慢",
}
const GROWTH_ORDER: Array[String] = ["fast", "medium_fast", "medium_slow", "slow", "erratic", "fluctuating"]

static func full_ivs() -> Dictionary:
	var out := {}
	for k in STAT_KEYS:
		out[k] = 31
	return out

static func zero_evs() -> Dictionary:
	var out := {}
	for k in STAT_KEYS:
		out[k] = 0
	return out

static func status_cn(status: String) -> String:
	for pair in STATUSES:
		if str((pair as Array)[0]) == status:
			return str((pair as Array)[1])
	return "无"

static func weather_cn(weather: String) -> String:
	for pair in WEATHERS:
		if str((pair as Array)[0]) == weather:
			return str((pair as Array)[1])
	return weather

static func ball_cn(ball: String) -> String:
	return str(BALL_CN.get(ball, ball))

static func normalize_status(status: String) -> String:
	var s := status.strip_edges().to_lower()
	for pair in STATUSES:
		if str((pair as Array)[0]) == s:
			return s
	return "none"

## 特性名标准化：species 数据的特性名带空格（"WONDER GUARD" / "THICK FAT"），
## 战斗判定统一使用下划线键（"WONDER_GUARD" / "THICK_FAT"）；"ABILITY_XXX" 前缀一并去除。
static func ability_key(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	if s.begins_with("ABILITY_"):
		s = s.substr(8)
	return s.replace("-", "_").replace(" ", "_")

static func _chart_map(chart: Dictionary) -> Dictionary:
	var inner = chart.get("chart", null)
	if inner is Dictionary:
		return inner as Dictionary
	return chart

static func type_multiplier(move_type: String, def_type: String, chart: Dictionary) -> float:
	var cmap := _chart_map(chart)
	var row = cmap.get(move_type, null)
	if row is Dictionary:
		var v = (row as Dictionary).get(def_type, 1.0)
		if v != null:
			return float(v)
	return 1.0

static func apply_stage(stat: int, stage: int) -> int:
	var idx := clampi(stage, -6, 6) + 6
	var ratio: Array = STAGE_RATIOS[idx] as Array
	return int(stat * int(ratio[0]) / int(ratio[1]))

## 属性相性：属性表 + 免疫特性（飘浮 / 蓄水 / 蓄电 / 引火）
static func effectiveness(move_type: String, defender_types: Array, chart: Dictionary, defender_ability: String = "") -> Dictionary:
	var steps: Array = []
	var product := 1.0
	var immune := false
	var reason := ""
	var ab := ability_key(defender_ability)
	if ab == "LEVITATE" and move_type == "GROUND":
		immune = true
		reason = "飘浮（LEVITATE）：地面招式无效"
	elif ab == "WATER_ABSORB" and move_type == "WATER":
		immune = true
		reason = "蓄水（WATER_ABSORB）：水属性招式无效"
	elif ab == "VOLT_ABSORB" and move_type == "ELECTRIC":
		immune = true
		reason = "蓄电（VOLT_ABSORB）：电属性招式无效"
	elif ab == "FLASH_FIRE" and move_type == "FIRE":
		immune = true
		reason = "引火（FLASH_FIRE）：火属性招式无效"
	var seen := {}
	for t_v in defender_types:
		var t := str(t_v)
		if seen.has(t):
			continue
		seen[t] = true
		var m := type_multiplier(move_type, t, chart)
		steps.append({"type": t, "multiplier": m})
		product *= m
		if m <= 0.0:
			immune = true
			if reason == "":
				reason = "属性相性 0×（%s 对 %s 无效）" % [move_type, t]
	if immune:
		product = 0.0
	return {"multiplier": product, "steps": steps, "immune": immune, "reason": reason}

static func _prepare_mon(rec: Dictionary, mon: Dictionary) -> Dictionary:
	var level := clampi(int(mon.get("level", 50)), 1, 100)
	var nature := str(mon.get("nature", "HARDY")).to_upper()
	var ivs_any = mon.get("ivs", {})
	var ivs: Dictionary = ivs_any as Dictionary if ivs_any is Dictionary else {}
	if ivs.is_empty():
		ivs = full_ivs()
	var evs_any = mon.get("evs", {})
	var evs: Dictionary = evs_any as Dictionary if evs_any is Dictionary else {}
	if evs.is_empty():
		evs = zero_evs()
	var stats := BreedingCalc.calc_stats(rec, level, nature, ivs, evs)
	var max_hp := maxi(1, int(stats.get("hp", 1)))
	var hp_pct := clampf(float(mon.get("hp_percent", 100.0)), 1.0, 100.0)
	var hp := maxi(1, int(round(float(max_hp) * hp_pct / 100.0)))
	if mon.has("hp"):
		hp = clampi(int(mon.get("hp", max_hp)), 1, max_hp)
	var types_any = rec.get("types", [])
	var types: Array = types_any as Array if types_any is Array else []
	var abilities_any = rec.get("abilities", [])
	var abilities: Array = abilities_any as Array if abilities_any is Array else []
	var ability := str(mon.get("ability", ""))
	if ability == "" and not abilities.is_empty():
		ability = str(abilities[0])
	if ability == "":
		ability = "NONE"
	var stages_in_v = mon.get("stages", {})
	var stages_in: Dictionary = stages_in_v as Dictionary if stages_in_v is Dictionary else {}
	var stages := {}
	for k in STAGE_KEYS:
		stages[k] = clampi(int(stages_in.get(k, 0)), -6, 6)
	return {
		"species": str(mon.get("species", rec.get("name", ""))),
		"level": level, "nature": nature, "stats": stats,
		"max_hp": max_hp, "hp": hp, "hp_percent": hp_pct,
		"types": types, "ability": ability_key(ability),
		"status": normalize_status(str(mon.get("status", "none"))),
		"stages": stages,
		"item": BattleItems.mon_item(mon),
	}

static func _weather_active(atk: Dictionary, def: Dictionary) -> bool:
	var aa := ability_key(str(atk.get("ability", "")))
	var da := ability_key(str(def.get("ability", "")))
	return aa != "CLOUD_NINE" and aa != "AIR_LOCK" and da != "CLOUD_NINE" and da != "AIR_LOCK"

static func critical_info(defender_ability: String, move: Dictionary, attacker_item: String = "NONE", attacker_species: String = "", focus_energy: bool = false) -> Dictionary:
	var ab := ability_key(defender_ability)
	if ab == "BATTLE_ARMOR" or ab == "SHELL_ARMOR":
		return {"possible": false, "denominator": 0, "stage": 0, "reason": "%s：不会被击中要害" % ab, "item_stage": 0, "focus_stage": 0}
	var stage := 0
	if str(move.get("effect", "")) == "high_critical":
		stage = 1
	var item_stage := BattleItems.crit_stage_bonus(attacker_species, attacker_item)
	stage += item_stage
	var focus_stage := 2 if focus_energy else 0
	stage += focus_stage
	if stage > 4:
		stage = 4
	return {"possible": true, "denominator": int(CRIT_CHANCES[stage]), "stage": stage, "reason": "", "item_stage": item_stage, "focus_stage": focus_stage}

## 命中率：Cmd_accuracycheck（不含光粉等携带道具）
static func accuracy_check(atk_rec: Dictionary, atk: Dictionary, def_rec: Dictionary, def: Dictionary, move: Dictionary, opts: Dictionary) -> Dictionary:
	var effect := str(move.get("effect", ""))
	var base_acc := int(move.get("accuracy", 0))
	if effect == "always_hit" or effect == "vital_throw":
		return {"always_hit": true, "base": base_acc, "percent": 100, "note": "招式必定命中"}
	var weather := str(opts.get("weather", "none"))
	var w_active := _weather_active(atk, def)
	if w_active and weather == "rain" and effect == "thunder":
		return {"always_hit": true, "base": base_acc, "percent": 100, "note": "下雨时打雷必定命中"}
	if base_acc <= 0:
		return {"always_hit": true, "base": base_acc, "percent": 100, "note": "自身 / 必中招式"}
	var acc_stage := int((atk["stages"] as Dictionary).get("accuracy", 0))
	var eva_stage := int((def["stages"] as Dictionary).get("evasion", 0))
	var buff := clampi(acc_stage - eva_stage, -6, 6)
	var ratio: Array = ACC_STAGE_RATIOS[buff + 6] as Array
	var move_acc := base_acc
	var note := ""
	if w_active and weather == "sun" and effect == "thunder":
		move_acc = 50
		note = "晴天时打雷命中降为 50"
	var calc := int(int(ratio[0]) * move_acc / int(ratio[1]))
	var atk_ab := ability_key(str(atk.get("ability", "")))
	var def_ab := ability_key(str(def.get("ability", "")))
	if atk_ab == "COMPOUND_EYES":
		calc = int(calc * 130 / 100)
		note = _append_note(note, "复眼：命中 ×1.3")
	if w_active and weather == "sandstorm" and def_ab == "SAND_VEIL":
		calc = int(calc * 80 / 100)
		note = _append_note(note, "沙隐：沙暴中命中 ×0.8")
	if atk_ab == "HUSTLE" and str(move.get("damage_class", "")) == "physical":
		calc = int(calc * 80 / 100)
		note = _append_note(note, "活力：物理招式命中 ×0.8")
	var item_mod := BattleItems.accuracy_modifier(str(def.get("item", "NONE")))
	if int(item_mod.get("percent", 100)) != 100:
		calc = int(calc * int(item_mod["percent"]) / 100)
		note = _append_note(note, str(item_mod.get("note", "")))
	calc = clampi(calc, 0, 100)
	return {"always_hit": false, "base": base_acc, "percent": calc, "note": note}

static func _append_note(existing: String, extra: String) -> String:
	if existing == "":
		return extra
	return existing + "；" + extra

static func _base_damage(atk_rec: Dictionary, atk: Dictionary, def_rec: Dictionary, def: Dictionary, move: Dictionary, mtype: String, pclass: String, crit: bool, opts: Dictionary, notes: Array[String]) -> Dictionary:
	var power := int(move.get("power", 0))
	var base_power := power
	var stats_a: Dictionary = atk["stats"] as Dictionary
	var stats_d: Dictionary = def["stats"] as Dictionary
	var attack := int(stats_a.get("attack", 0))
	var defense := int(stats_d.get("defense", 0))
	var sp_attack := int(stats_a.get("sp_attack", 0))
	var sp_defense := int(stats_d.get("sp_defense", 0))
	var atk_ab := ability_key(str(atk.get("ability", "")))
	var def_ab := ability_key(str(def.get("ability", "")))
	var atk_status := str(atk.get("status", "none"))
	var def_status := str(def.get("status", "none"))
	var level := int(atk.get("level", 50))

	if atk_ab == "HUGE_POWER" or atk_ab == "PURE_POWER":
		attack *= 2
		notes.append("%s：攻击 ×2" % atk_ab)
	if def_ab == "THICK_FAT" and (mtype == "FIRE" or mtype == "ICE"):
		sp_attack = int(sp_attack / 2)
		notes.append("厚脂肪（THICK_FAT）：火 / 冰招式特攻减半")
	if atk_ab == "HUSTLE":
		attack = int(150 * attack / 100)
		notes.append("活力（HUSTLE）：攻击 ×1.5")
	if atk_ab == "GUTS" and atk_status != "none":
		attack = int(150 * attack / 100)
		notes.append("毅力（GUTS）：异常状态时攻击 ×1.5")
	if def_ab == "MARVEL_SCALE" and def_status != "none":
		defense = int(150 * defense / 100)
		notes.append("神奇鳞片（MARVEL_SCALE）：异常状态时防御 ×1.5")
	var atk_species := str(atk.get("species", ""))
	var def_species := str(def.get("species", ""))
	var atk_item := str(atk.get("item", "NONE"))
	var def_item := str(def.get("item", "NONE"))
	if pclass == "physical":
		var am := BattleItems.stat_modifier(atk_species, atk_item, "attack")
		if int(am.get("percent", 100)) != 100:
			attack = int(attack * int(am["percent"]) / 100)
			notes.append(str(am.get("note", "")))
		var dm := BattleItems.stat_modifier(def_species, def_item, "defense")
		if int(dm.get("percent", 100)) != 100:
			defense = int(defense * int(dm["percent"]) / 100)
			notes.append(str(dm.get("note", "")))
	elif pclass == "special":
		var sam := BattleItems.stat_modifier(atk_species, atk_item, "sp_attack")
		if int(sam.get("percent", 100)) != 100:
			sp_attack = int(sp_attack * int(sam["percent"]) / 100)
			notes.append(str(sam.get("note", "")))
		var sdm := BattleItems.stat_modifier(def_species, def_item, "sp_defense")
		if int(sdm.get("percent", 100)) != 100:
			sp_defense = int(sp_defense * int(sdm["percent"]) / 100)
			notes.append(str(sdm.get("note", "")))
	var pinch_type := ""
	match atk_ab:
		"OVERGROW":
			pinch_type = "GRASS"
		"BLAZE":
			pinch_type = "FIRE"
		"TORRENT":
			pinch_type = "WATER"
		"SWARM":
			pinch_type = "BUG"
	if pinch_type != "" and mtype == pinch_type and int(atk["hp"]) <= int(int(atk["max_hp"]) / 3):
		power = int(150 * power / 100)
		notes.append("%s：HP ≤ 1/3 时本系招式威力 ×1.5" % atk_ab)
	if str(move.get("effect", "")) == "explosion":
		defense = int(defense / 2)
		notes.append("大爆炸 / 自爆：守方防御减半")

	var atk_stages: Dictionary = atk["stages"] as Dictionary
	var def_stages: Dictionary = def["stages"] as Dictionary
	var damage := 0
	if pclass == "physical":
		var atk_stage := int(atk_stages.get("attack", 0))
		var def_stage := int(def_stages.get("defense", 0))
		var atk_stat := attack
		if not crit or atk_stage > 0:
			atk_stat = apply_stage(attack, atk_stage)
		else:
			notes.append("击中要害：无视攻方攻击下降等级")
		var def_stat := defense
		if not crit or def_stage < 0:
			def_stat = apply_stage(defense, def_stage)
		else:
			notes.append("击中要害：无视守方防御上升等级")
		damage = atk_stat * power * (int(2 * level / 5) + 2)
		damage = int(damage / maxi(def_stat, 1))
		damage = int(damage / 50)
		if atk_status == "burn" and atk_ab != "GUTS":
			damage = int(damage / 2)
			notes.append("灼伤：物理伤害减半")
		if bool(opts.get("reflect", false)) and not crit:
			if bool(opts.get("doubles", false)):
				damage = 2 * int(damage / 3)
				notes.append("双打反射壁：伤害 ×2/3")
			else:
				damage = int(damage / 2)
				notes.append("反射壁：伤害减半")
		if bool(opts.get("doubles", false)) and str(move.get("target", "")) in ["both", "foes_and_ally"]:
			damage = int(damage / 2)
			notes.append("双打范围招式：伤害减半")
		if damage == 0:
			damage = 1
	if pclass == "special":
		var atk_stage2 := int(atk_stages.get("sp_attack", 0))
		var def_stage2 := int(def_stages.get("sp_defense", 0))
		var atk_stat2 := sp_attack
		if not crit or atk_stage2 > 0:
			atk_stat2 = apply_stage(sp_attack, atk_stage2)
		else:
			notes.append("击中要害：无视攻方特攻下降等级")
		var def_stat2 := sp_defense
		if not crit or def_stage2 < 0:
			def_stat2 = apply_stage(sp_defense, def_stage2)
		else:
			notes.append("击中要害：无视守方特防上升等级")
		damage = atk_stat2 * power * (int(2 * level / 5) + 2)
		damage = int(damage / maxi(def_stat2, 1))
		damage = int(damage / 50)
		if bool(opts.get("light_screen", false)) and not crit:
			if bool(opts.get("doubles", false)):
				damage = 2 * int(damage / 3)
				notes.append("双打光墙：伤害 ×2/3")
			else:
				damage = int(damage / 2)
				notes.append("光墙：伤害减半")
		if bool(opts.get("doubles", false)) and str(move.get("target", "")) in ["both", "foes_and_ally"]:
			damage = int(damage / 2)
			notes.append("双打范围招式：伤害减半")
		var weather := str(opts.get("weather", "none"))
		if _weather_active(atk, def):
			if weather == "rain":
				if mtype == "FIRE":
					damage = int(damage / 2)
					notes.append("下雨：火属性伤害减半")
				elif mtype == "WATER":
					damage = int(15 * damage / 10)
					notes.append("下雨：水属性伤害 ×1.5")
			if (weather == "rain" or weather == "sandstorm" or weather == "hail") and str(move.get("effect", "")) == "solar_beam":
				damage = int(damage / 2)
				notes.append("非晴天：日光束伤害减半")
			if weather == "sun":
				if mtype == "FIRE":
					damage = int(15 * damage / 10)
					notes.append("晴天：火属性伤害 ×1.5")
				elif mtype == "WATER":
					damage = int(damage / 2)
					notes.append("晴天：水属性伤害减半")
	var type_pct := BattleItems.type_boost_percent(atk_item, mtype)
	if type_pct > 100 and damage > 0:
		damage = int(damage * type_pct / 100)
		notes.append(BattleItems.type_boost_note(atk_item, mtype))
	if str(mtype) == "???":
		damage = 0
	var base := damage + 2
	if crit:
		base *= 2
	return {"damage": base, "power": power, "base_power": base_power}

static func _rolls(final_damage: int) -> Array[int]:
	var rolls: Array[int] = []
	for pct in range(85, 101):
		var v := final_damage
		if v != 0:
			v = int(v * pct / 100)
			if v == 0:
				v = 1
		rolls.append(v)
	return rolls

static func _roll_stats(rolls: Array[int], defender_hp: int) -> Dictionary:
	var mn := 0
	var mx := 0
	var sum := 0
	var ko := 0
	var first := true
	for r in rolls:
		if first:
			mn = r
			mx = r
			first = false
		else:
			mn = mini(mn, r)
			mx = maxi(mx, r)
		sum += r
		if r >= defender_hp:
			ko += 1
	return {
		"rolls": rolls, "min": mn, "max": mx,
		"avg": float(sum) / float(maxi(rolls.size(), 1)),
		"ko_rolls": ko, "ko_percent": float(ko) * 100.0 / float(maxi(rolls.size(), 1)),
		"defender_hp": defender_hp,
	}

## 完整伤害/命中计算
static func calculate_damage(attacker_rec: Dictionary, attacker: Dictionary, defender_rec: Dictionary, defender: Dictionary, move: Dictionary, opts: Dictionary, chart: Dictionary) -> Dictionary:
	var move_id := str(move.get("id", ""))
	if move_id == "" or move_id == "NONE":
		return {"ok": false, "reason": "请选择有效招式"}
	var atk := _prepare_mon(attacker_rec, attacker)
	var def := _prepare_mon(defender_rec, defender)
	var mtype := str(move.get("type", "NORMAL"))
	var pclass := str(move.get("damage_class", "physical"))
	var base_power := int(move.get("power", 0))
	var acc := accuracy_check(attacker_rec, atk, defender_rec, def, move, opts)
	var atk_vol_v = attacker.get("volatile", null)
	var atk_focus := false
	if atk_vol_v is Dictionary:
		atk_focus = bool((atk_vol_v as Dictionary).get("focus_energy", false))
	var crit_info := critical_info(str(def.get("ability", "")), move, str(atk.get("item", "NONE")), str(atk.get("species", "")), atk_focus)
	var eff := effectiveness(mtype, def["types"] as Array, chart, str(def.get("ability", "")))
	var result := {
		"ok": true,
		"move_id": move_id,
		"move_name": str(move.get("name", move_id)),
		"type": mtype,
		"damage_class": pclass,
		"base_power": base_power,
		"is_damage_move": base_power > 0 and (pclass == "physical" or pclass == "special"),
		"accuracy": acc,
		"crit": crit_info,
		"stab": 1.5 if (atk["types"] as Array).has(mtype) else 1.0,
		"effectiveness": float(eff.get("multiplier", 1.0)),
		"type_steps": eff.get("steps", []),
		"immune": bool(eff.get("immune", false)),
		"immune_reason": str(eff.get("reason", "")),
		"notes": [] as Array[String],
		"attacker": {"max_hp": int(atk["max_hp"]), "hp": int(atk["hp"]), "stats": atk["stats"], "ability": str(atk["ability"]), "status": str(atk["status"]), "item": str(atk["item"])},
		"defender": {"max_hp": int(def["max_hp"]), "hp": int(def["hp"]), "stats": def["stats"], "ability": str(def["ability"]), "status": str(def["status"]), "item": str(def["item"])},
		"normal": _empty_rolls(int(def["hp"])),
		"crit_rolls": {"possible": false},
	}
	if not bool(result["is_damage_move"]):
		result["notes"] = ["变化招式，不造成直接伤害"]
		return result
	var notes: Array[String] = []
	var base_normal := _base_damage(attacker_rec, atk, defender_rec, def, move, mtype, pclass, false, opts, notes)
	var final_damage := _apply_type_and_ability(base_normal["damage"], mtype, atk, def, move, chart, false, notes)
	var wg := _wonder_guard_reason(eff, def, base_power, mtype, atk)
	if bool(eff.get("immune", false)) or float(eff.get("multiplier", 1.0)) <= 0.0 or wg != "":
		result["immune"] = true
		if wg != "":
			result["immune_reason"] = wg
		else:
			result["immune_reason"] = str(eff.get("reason", "属性相性 0×"))
		result["effectiveness"] = 0.0
		result["notes"] = notes
		result["normal"] = _empty_rolls(int(def["hp"]))
		result["crit_rolls"] = {"possible": false}
		return result
	var rolls := _rolls(final_damage)
	result["normal"] = _roll_stats(rolls, int(def["hp"]))
	if bool(crit_info.get("possible", false)):
		var crit_notes: Array[String] = []
		var base_crit := _base_damage(attacker_rec, atk, defender_rec, def, move, mtype, pclass, true, opts, crit_notes)
		var final_crit := _apply_type_and_ability(base_crit["damage"], mtype, atk, def, move, chart, true, crit_notes)
		var crit_rolls_arr := _rolls(final_crit)
		var cs := _roll_stats(crit_rolls_arr, int(def["hp"]))
		cs["possible"] = true
		result["crit_rolls"] = cs
		result["crit_notes"] = crit_notes
	result["notes"] = notes
	return result

static func _empty_rolls(defender_hp: int) -> Dictionary:
	var empty: Array[int] = []
	return {"rolls": empty, "min": 0, "max": 0, "avg": 0.0, "ko_rolls": 0, "ko_percent": 0.0, "defender_hp": defender_hp}

static func _wonder_guard_reason(eff: Dictionary, def: Dictionary, base_power: int, mtype: String, atk: Dictionary) -> String:
	if ability_key(str(def.get("ability", ""))) != "WONDER_GUARD" or base_power <= 0:
		return ""
	var mult := float(eff.get("multiplier", 1.0))
	var steps: Array = eff.get("steps", []) as Array
	var super_flag := false
	var notvery_flag := false
	for s_v in steps:
		if not (s_v is Dictionary):
			continue
		var m := float((s_v as Dictionary).get("multiplier", 1.0))
		if m >= 2.0:
			super_flag = true
		elif m > 0.0 and m < 1.0:
			notvery_flag = true
	if mult >= 2.0 and not notvery_flag:
		return ""
	return "神奇守护（WONDER_GUARD）：只有效果绝佳的招式才能造成伤害"

static func _apply_type_and_ability(damage_in: int, mtype: String, atk: Dictionary, def: Dictionary, move: Dictionary, chart: Dictionary, crit: bool, notes: Array[String]) -> int:
	var damage := damage_in
	if (atk["types"] as Array).has(mtype):
		damage = int(damage * 15 / 10)
	var def_types: Array = def["types"] as Array
	var seen := {}
	var zero_flag := false
	for t_v in def_types:
		var t := str(t_v)
		if seen.has(t):
			continue
		seen[t] = true
		var m := type_multiplier(mtype, t, chart)
		var m10 := int(round(m * 10.0))
		if m10 == 0:
			zero_flag = true
			damage = 0
			continue
		damage = int(damage * m10 / 10)
		if damage == 0 and m10 != 0 and damage_in != 0 and not zero_flag:
			damage = 1
	if zero_flag:
		return 0
	var eff := effectiveness(mtype, def_types, chart, str(def.get("ability", "")))
	if bool(eff.get("immune", false)):
		return 0
	return damage

## 便捷接口：同时返回伤害、命中、暴击概率
static func damage_summary(attacker_rec: Dictionary, attacker: Dictionary, defender_rec: Dictionary, defender: Dictionary, move: Dictionary, opts: Dictionary, chart: Dictionary) -> Dictionary:
	return calculate_damage(attacker_rec, attacker, defender_rec, defender, move, opts, chart)

# ---------------------------------------------------------------------------
# 捕捉
# ---------------------------------------------------------------------------

static func ball_multiplier(ball: String, target_rec: Dictionary, target: Dictionary, opts: Dictionary) -> int:
	var b := ball.to_upper()
	if b == "MASTER_BALL":
		return 255
	if b == "POKE_BALL" or b == "LUXURY_BALL" or b == "PREMIER_BALL":
		return 10
	if b == "GREAT_BALL":
		return 15
	if b == "ULTRA_BALL" or b == "SAFARI_BALL":
		return 20 if b == "ULTRA_BALL" else 15
	var types: Array = target_rec.get("types", []) as Array
	var level := int(target.get("level", 50))
	var turns := maxi(1, int(opts.get("turns", 1)))
	if b == "NET_BALL":
		return 30 if (types.has("WATER") or types.has("BUG")) else 10
	if b == "DIVE_BALL":
		return 35 if bool(opts.get("underwater", false)) else 10
	if b == "NEST_BALL":
		if level < 40:
			return maxi(40 - level, 10)
		return 10
	if b == "REPEAT_BALL":
		return 30 if bool(opts.get("caught_before", false)) else 10
	if b == "TIMER_BALL":
		return mini(turns + 10, 40)
	return 10

static func _isqrt(n: int) -> int:
	if n <= 0:
		return 0
	return int(floor(sqrt(float(n))))

## 捕捉判定：Cmd_handleballthrow（第三世代）
static func capture(target_rec: Dictionary, target: Dictionary, opts: Dictionary) -> Dictionary:
	var mon := _prepare_mon(target_rec, target)
	var ball := str(opts.get("ball", "POKE_BALL")).to_upper()
	var catch_rate := int(target_rec.get("catch_rate", 0))
	var max_hp := int(mon["max_hp"])
	var hp := int(mon["hp"])
	var status := str(mon["status"])
	var mult := ball_multiplier(ball, target_rec, target, opts)
	var guaranteed := false
	var odds := 0
	var shake_threshold := 0
	var shake_pct := 0.0
	var catch_pct := 0.0
	var note := ""
	if ball == "MASTER_BALL":
		guaranteed = true
		odds = 255
		shake_threshold = 65535
		shake_pct = 100.0
		catch_pct = 100.0
		note = "大师球：必定捕获"
	else:
		odds = int(int(catch_rate * mult / 10) * (max_hp * 3 - hp * 2) / (3 * max_hp))
		if status == "sleep" or status == "freeze":
			odds *= 2
		elif status == "poison" or status == "burn" or status == "paralysis":
			odds = int(odds * 15 / 10)
		if odds > 254:
			guaranteed = true
			shake_threshold = 65535
			shake_pct = 100.0
			catch_pct = 100.0
			note = "判定值 %d > 254：直接捕获" % odds
		elif odds <= 0:
			odds = 0
			shake_threshold = 0
			shake_pct = 0.0
			catch_pct = 0.0
			note = "判定值为 0：无法捕获"
		else:
			var inner := int(16711680 / odds)
			var s1 := _isqrt(inner)
			var s2 := _isqrt(s1)
			shake_threshold = int(1048560 / maxi(s2, 1))
			shake_pct = float(shake_threshold) / 65536.0 * 100.0
			var p := float(shake_threshold) / 65536.0
			catch_pct = p * p * p * p * 100.0
			note = "需连续通过 4 次摇晃判定（Random() < %d）" % shake_threshold
	return {
		"ok": true,
		"ball": ball,
		"ball_name": ball_cn(ball),
		"ball_multiplier": mult,
		"catch_rate": catch_rate,
		"hp": hp,
		"max_hp": max_hp,
		"status": status,
		"status_cn": status_cn(status),
		"odds": odds,
		"shake_threshold": shake_threshold,
		"shake_percent": shake_pct,
		"catch_percent": catch_pct,
		"guaranteed": guaranteed,
		"note": note,
	}

# ---------------------------------------------------------------------------
# 经验 / 等级
# ---------------------------------------------------------------------------

static func exp_for_level(growth_rate: String, level: int) -> int:
	var n := clampi(level, 0, 100)
	if n <= 0:
		return 0
	if n == 1:
		return 1
	var cube := n * n * n
	match growth_rate:
		"fast":
			return int(4 * cube / 5)
		"slow":
			return int(5 * cube / 4)
		"medium_slow":
			return int(6 * cube / 5) - 15 * n * n + 100 * n - 140
		"erratic":
			if n <= 50:
				return int((100 - n) * cube / 50)
			if n <= 68:
				return int((150 - n) * cube / 100)
			if n <= 98:
				return int(int((1911 - 10 * n) / 3) * cube / 500)
			return int((160 - n) * cube / 100)
		"fluctuating":
			if n <= 15:
				return int((int((n + 1) / 3) + 24) * cube / 50)
			if n <= 36:
				return int((n + 14) * cube / 50)
			return int((int(n / 2) + 32) * cube / 50)
		_:
			return cube

## 击败获得的经验：Cmd_getexp（参战平分、幸运蛋、训练家战、交换加成）
static func exp_gain(defeated_rec: Dictionary, defeated_level: int, opts: Dictionary) -> Dictionary:
	var level := clampi(defeated_level, 1, 100)
	var base_yield := int(defeated_rec.get("exp_yield", 0))
	var calculated := int(base_yield * level / 7)
	var participants := maxi(1, int(opts.get("participants", 1)))
	var share := int(calculated / participants)
	if share <= 0:
		share = 1
	var gain := share
	var steps: Array[String] = []
	steps.append("基础经验 = ⌊%d × %d / 7⌋ = %d" % [base_yield, level, calculated])
	steps.append("参战 %d 只平分 = %d" % [participants, share])
	if bool(opts.get("lucky_egg", false)):
		gain = int(gain * 150 / 100)
		steps.append("幸运蛋 ×1.5 = %d" % gain)
	if bool(opts.get("trainer", false)):
		gain = int(gain * 150 / 100)
		steps.append("训练家战 ×1.5 = %d" % gain)
	if bool(opts.get("traded", false)):
		gain = int(gain * 150 / 100)
		steps.append("交换宝可梦 ×1.5 = %d" % gain)
	return {
		"ok": true,
		"base_yield": base_yield,
		"defeated_level": level,
		"calculated": calculated,
		"participants": participants,
		"share": share,
		"gain": gain,
		"steps": steps,
	}

## 等级进度：给定成长曲线、当前等级、当前等级内经验与获得经验
static func level_progress(growth_rate: String, level: int, current_exp_in_level: int, gained: int, opts: Dictionary = {}) -> Dictionary:
	var gr := growth_rate if GROWTH_CN.has(growth_rate) else "medium_fast"
	var lv := clampi(level, 1, 100)
	var cap_exp := exp_for_level(gr, 100)
	var total_before := exp_for_level(gr, lv) + maxi(0, current_exp_in_level)
	if total_before > cap_exp:
		total_before = cap_exp
	var gained_use := maxi(0, gained)
	if lv >= 100:
		gained_use = 0
	var total_after := mini(total_before + gained_use, cap_exp)
	var new_lv := lv
	while new_lv < 100 and total_after >= exp_for_level(gr, new_lv + 1):
		new_lv += 1
	var level_base_after := exp_for_level(gr, new_lv)
	var within_before := total_before - exp_for_level(gr, lv)
	var within_after := total_after - level_base_after
	var next_needed := 0
	if new_lv < 100:
		next_needed = exp_for_level(gr, new_lv + 1) - level_base_after
	return {
		"ok": true,
		"growth_rate": gr,
		"growth_cn": str(GROWTH_CN.get(gr, gr)),
		"level_before": lv,
		"level_after": new_lv,
		"levels_gained": new_lv - lv,
		"exp_before_in_level": within_before,
		"exp_after_in_level": within_after,
		"next_level_exp": next_needed,
		"total_exp_before": total_before,
		"total_exp_after": total_after,
		"level_base_exp": level_base_after,
		"cap_reached": new_lv >= 100,
	}

## 汇总经验界面：击败方（def_rec/def_level）与获得方（recipient）
static func exp_summary(defeated_rec: Dictionary, defeated_level: int, recipient_rec: Dictionary, recipient_level: int, opts: Dictionary = {}) -> Dictionary:
	var gain_res := exp_gain(defeated_rec, defeated_level, opts)
	var growth := str(recipient_rec.get("growth_rate", "medium_fast"))
	var current_exp := int(opts.get("current_exp_in_level", 0))
	var progress := level_progress(growth, recipient_level, current_exp, int(gain_res["gain"]))
	if recipient_level >= 100:
		gain_res["gain"] = 0
		progress = level_progress(growth, 100, 0, 0)
	return {
		"ok": true,
		"gain": gain_res,
		"progress": progress,
		"growth_rate": growth,
		"growth_cn": str(GROWTH_CN.get(growth, growth)),
		"recipient_level": clampi(recipient_level, 1, 100),
		"level_100_exp": exp_for_level(growth, 100),
		"level_50_exp": exp_for_level(growth, 50),
		"max_level": recipient_level >= 100,
	}

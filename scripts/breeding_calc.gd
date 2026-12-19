extends RefCounted

## 宝可梦个体值 / 能力值 / 培育计算（第三世代绿宝石规则）。
## 公式与判定对齐 pokeemerald：CalculateMonStats / ModifyStatByNature / GetDaycareCompatibilityScore /
## DetermineEggSpeciesAndParentSlots / InheritIVs / GetParentToInheritNature。

const STAT_KEYS: Array[String] = ["hp", "attack", "defense", "sp_attack", "sp_defense", "speed"]
## 第三世代内存顺序（HP / ATK / DEF / SPEED / SPATK / SPDEF），IV 继承按下标处理
const IV_KEYS: Array[String] = ["hp", "attack", "defense", "speed", "sp_attack", "sp_defense"]
const STAT_CN := {
	"hp": "HP", "attack": "攻击", "defense": "防御",
	"sp_attack": "特攻", "sp_defense": "特防", "speed": "速度",
}

## gNatureStatTable：up / down 为能力键，空串表示无修正
const NATURES: Array = [
	{"name": "HARDY", "cn": "勤奋", "up": "", "down": ""},
	{"name": "LONELY", "cn": "怕寂寞", "up": "attack", "down": "defense"},
	{"name": "BRAVE", "cn": "勇敢", "up": "attack", "down": "speed"},
	{"name": "ADAMANT", "cn": "固执", "up": "attack", "down": "sp_attack"},
	{"name": "NAUGHTY", "cn": "顽皮", "up": "attack", "down": "sp_defense"},
	{"name": "BOLD", "cn": "大胆", "up": "defense", "down": "attack"},
	{"name": "DOCILE", "cn": "坦率", "up": "", "down": ""},
	{"name": "RELAXED", "cn": "悠闲", "up": "defense", "down": "speed"},
	{"name": "IMPISH", "cn": "淘气", "up": "defense", "down": "sp_attack"},
	{"name": "LAX", "cn": "乐天", "up": "defense", "down": "sp_defense"},
	{"name": "TIMID", "cn": "胆小", "up": "speed", "down": "attack"},
	{"name": "HASTY", "cn": "急躁", "up": "speed", "down": "defense"},
	{"name": "SERIOUS", "cn": "认真", "up": "", "down": ""},
	{"name": "JOLLY", "cn": "爽朗", "up": "speed", "down": "sp_attack"},
	{"name": "NAIVE", "cn": "天真", "up": "speed", "down": "sp_defense"},
	{"name": "MODEST", "cn": "内敛", "up": "sp_attack", "down": "attack"},
	{"name": "MILD", "cn": "慢吞吞", "up": "sp_attack", "down": "defense"},
	{"name": "QUIET", "cn": "冷静", "up": "sp_attack", "down": "speed"},
	{"name": "BASHFUL", "cn": "害羞", "up": "", "down": ""},
	{"name": "RASH", "cn": "马虎", "up": "sp_attack", "down": "sp_defense"},
	{"name": "CALM", "cn": "温和", "up": "sp_defense", "down": "attack"},
	{"name": "GENTLE", "cn": "温顺", "up": "sp_defense", "down": "defense"},
	{"name": "SASSY", "cn": "自大", "up": "sp_defense", "down": "speed"},
	{"name": "CAREFUL", "cn": "慎重", "up": "sp_defense", "down": "sp_attack"},
	{"name": "QUIRKY", "cn": "浮躁", "up": "", "down": ""},
]

const ITEM_NONE := ""
const ITEM_EVERSTONE := "EVERSTONE"
const ITEM_LAX_INCENSE := "LAX_INCENSE"
const ITEM_SEA_INCENSE := "SEA_INCENSE"
const ITEM_LIGHT_BALL := "LIGHT_BALL"
const PARENT_ITEMS: Array = [
	[ITEM_NONE, "无"],
	[ITEM_EVERSTONE, "不变之石"],
	[ITEM_LAX_INCENSE, "Lax Incense（爽快熏香）"],
	[ITEM_SEA_INCENSE, "Sea Incense（海潮熏香）"],
	[ITEM_LIGHT_BALL, "Light Ball（电气球）"],
]
const PARENT_ITEM_CN := {
	"EVERSTONE": "不变之石", "LAX_INCENSE": "Lax Incense", "SEA_INCENSE": "Sea Incense",
	"LIGHT_BALL": "Light Ball",
}

const COMPAT_MESSAGES := {
	0: "两只更愿意和其他宝可梦玩",
	20: "两只似乎不太喜欢对方",
	50: "两只似乎相处得不错",
	70: "两只似乎相处得非常好",
}
const COMPAT_LABELS := {0: "不相容", 20: "低", 50: "中", 70: "高"}

const EGG_GROUP_CN := {
	"monster": "怪兽", "water_1": "水中1", "bug": "虫", "flying": "飞行", "field": "陆上",
	"fairy": "妖精", "grass": "植物", "human_like": "人形", "water_3": "水中3",
	"mineral": "矿物", "amorphous": "不定形", "water_2": "水中2", "ditto": "百变怪",
	"dragon": "龙", "no_eggs_discovered": "未发现蛋",
}

static func nature_info(nature_name: String) -> Dictionary:
	var key := nature_name.to_upper()
	for n in NATURES:
		var rec: Dictionary = n as Dictionary
		if str(rec.get("name", "")) == key:
			return rec
	return NATURES[0] as Dictionary

static func nature_cn(nature_name: String) -> String:
	return str(nature_info(nature_name).get("cn", nature_name))

static func nature_display(nature_name: String) -> String:
	var rec := nature_info(nature_name)
	var up := str(rec.get("up", ""))
	var down := str(rec.get("down", ""))
	if up == "" and down == "":
		return "%s %s（无修正）" % [str(rec.get("cn", "")), str(rec.get("name", ""))]
	return "%s %s（+%s -%s）" % [
		str(rec.get("cn", "")), str(rec.get("name", "")),
		str(STAT_CN.get(up, up)), str(STAT_CN.get(down, down))]

## 返回性格修正百分比：110 / 100 / 90
static func nature_multiplier(nature_name: String, stat_key: String) -> int:
	if stat_key == "hp":
		return 100
	var rec := nature_info(nature_name)
	if str(rec.get("up", "")) == stat_key:
		return 110
	if str(rec.get("down", "")) == stat_key:
		return 90
	return 100

static func nature_effect_text(nature_name: String) -> String:
	var rec := nature_info(nature_name)
	var up := str(rec.get("up", ""))
	var down := str(rec.get("down", ""))
	if up == "" and down == "":
		return "无修正"
	var out: Array[String] = []
	if up != "":
		out.append("%s ↑" % str(STAT_CN.get(up, up)))
	if down != "":
		out.append("%s ↓" % str(STAT_CN.get(down, down)))
	return " · ".join(out)

static func stat_floor(base: int, iv: int, ev: int, level: int, is_hp: bool) -> int:
	var ev4 := int(ev / 4)
	var raw := int(((base * 2 + iv + ev4) * level) / 100)
	if is_hp:
		return raw + level + 10
	return raw + 5

## 计算六项实数值（第三世代公式）
static func calc_stats(rec: Dictionary, level: int, nature_name: String, ivs: Dictionary, evs: Dictionary) -> Dictionary:
	var lv := clampi(level, 1, 100)
	var bases: Dictionary = rec.get("base_stats", {}) as Dictionary
	var out := {}
	var total := 0
	for key in STAT_KEYS:
		var base := int(bases.get(key, 0))
		var iv := clampi(int(ivs.get(key, 0)), 0, 31)
		var ev := clampi(int(evs.get(key, 0)), 0, 255)
		var value := stat_floor(base, iv, ev, lv, key == "hp")
		if key != "hp":
			value = int(value * nature_multiplier(nature_name, key) / 100)
		out[key] = value
		total += value
	out["total"] = total
	return out

static func ev_total(evs: Dictionary) -> int:
	var total := 0
	for key in STAT_KEYS:
		total += int(evs.get(key, 0))
	return total

static func gender_fixed(rec: Dictionary) -> String:
	# "male" / "female" / "genderless" / ""（可两性）
	var g: Dictionary = rec.get("gender", {}) as Dictionary
	if bool(g.get("genderless", false)):
		return "genderless"
	var raw = g.get("female_percent", 50.0)
	var fp := 50.0 if raw == null else float(raw)
	if fp <= 0.0:
		return "male"
	if fp >= 100.0:
		return "female"
	return ""

static func gender_text(rec: Dictionary) -> String:
	var g: Dictionary = rec.get("gender", {}) as Dictionary
	if bool(g.get("genderless", false)):
		return "无性别"
	var raw = g.get("female_percent", 50.0)
	var fp := 50.0 if raw == null else float(raw)
	if fp <= 0.0:
		return "仅 ♂"
	if fp >= 100.0:
		return "仅 ♀"
	return "♂ %s%% / ♀ %s%%" % [_fmt_num(100.0 - fp), _fmt_num(fp)]

static func _fmt_num(v: float) -> String:
	if absf(v - round(v)) < 0.05:
		return str(int(round(v)))
	return "%.1f" % v

static func egg_group_cn(key: String) -> String:
	return str(EGG_GROUP_CN.get(key, key))

static func egg_group_text(rec: Dictionary) -> String:
	var groups: Array = rec.get("egg_groups", []) as Array
	var names: Array[String] = []
	for g in groups:
		names.append(egg_group_cn(str(g)))
	return " / ".join(names)

static func egg_steps(rec: Dictionary) -> int:
	return int(rec.get("egg_cycles", 0)) * 255

## 构建 进化目标 -> 基础形态 的反查表（多个亲代时按物种编号取最小，对应 GetEggSpecies 循环顺序）
static func build_parent_map(species_index: Dictionary) -> Dictionary:
	var best := {}
	for key in species_index.keys():
		var rec: Dictionary = species_index[key] as Dictionary
		var evos: Array = rec.get("evolutions", []) as Array
		var pid := int(rec.get("id", 0))
		for e in evos:
			if not (e is Dictionary):
				continue
			var target := str((e as Dictionary).get("target", ""))
			if target == "" or not species_index.has(target):
				continue
			if not best.has(target) or pid < int((species_index[best[target]] as Dictionary).get("id", 0)):
				best[target] = str(key)
	return best

## 沿进化链反推蛋物种（最多 5 层，对应 EVOS_PER_MON）
static func base_egg_species(key: String, species_index: Dictionary, parent_map: Dictionary) -> String:
	var cur := key
	for i in 5:
		if not parent_map.has(cur):
			break
		var nxt := str(parent_map[cur])
		if nxt == cur:
			break
		cur = nxt
	return cur

static func _make_compat(score: int, reason: String, shared: Array = [], ditto: bool = false) -> Dictionary:
	return {
		"score": score,
		"compatible": score > 0,
		"label": str(COMPAT_LABELS.get(score, "不相容")),
		"message": str(COMPAT_MESSAGES.get(score, "")),
		"reason": reason,
		"shared": shared,
		"ditto": ditto,
	}

## 亲代兼容性（GetDaycareCompatibilityScore）
static func compatibility(a_key: String, a_rec: Dictionary, b_key: String, b_rec: Dictionary, different_trainers: bool) -> Dictionary:
	var ga: Array = a_rec.get("egg_groups", []) as Array
	var gb: Array = b_rec.get("egg_groups", []) as Array
	if ga.has("no_eggs_discovered") or gb.has("no_eggs_discovered"):
		return _make_compat(0, "包含未发现蛋组（神兽或幼体），无法生蛋")
	var a_ditto := ga.has("ditto") or a_key == "DITTO"
	var b_ditto := gb.has("ditto") or b_key == "DITTO"
	if a_ditto and b_ditto:
		return _make_compat(0, "两只百变怪不能生蛋")
	if a_ditto or b_ditto:
		var dscore := 50 if different_trainers else 20
		return _make_compat(dscore, "百变怪可与任意非未发现蛋组的宝可梦生蛋", ["ditto"], true)
	var fa := gender_fixed(a_rec)
	var fb := gender_fixed(b_rec)
	if fa == "genderless" or fb == "genderless":
		return _make_compat(0, "无性别宝可梦无法配对")
	if fa != "" and fb != "" and fa == fb:
		return _make_compat(0, "两只均为%s性，无法配对" % ("雄" if fa == "male" else "雌"))
	var shared: Array = []
	for g in ga:
		if gb.has(g) and not shared.has(g):
			shared.append(str(g))
	if shared.is_empty():
		return _make_compat(0, "没有共同蛋组")
	if a_key == b_key:
		if different_trainers:
			return _make_compat(70, "同种 · 不同训练家", shared)
		return _make_compat(50, "同种 · 同训练家", shared)
	if different_trainers:
		return _make_compat(50, "不同种 · 不同训练家", shared)
	return _make_compat(20, "不同种 · 同训练家", shared)

static func mother_key(a_key: String, a_rec: Dictionary, b_key: String, b_rec: Dictionary) -> String:
	if a_key == "DITTO":
		return b_key
	if b_key == "DITTO":
		return a_key
	var fa := gender_fixed(a_rec)
	var fb := gender_fixed(b_rec)
	if fa == "female" and fb != "female":
		return a_key
	if fb == "female" and fa != "female":
		return b_key
	if fa == "male" and fb != "male":
		return b_key
	if fb == "male" and fa != "male":
		return a_key
	return a_key

## 后代物种（DetermineEggSpeciesAndParentSlots + AlterEggSpeciesWithIncenseItem）
static func child_species(a_key: String, a_rec: Dictionary, b_key: String, b_rec: Dictionary, item_a: String, item_b: String, species_index: Dictionary, parent_map: Dictionary) -> Dictionary:
	var mother := mother_key(a_key, a_rec, b_key, b_rec)
	var base := base_egg_species(mother, species_index, parent_map)
	var notes: Array[String] = []
	var key := base
	var has_lax := item_a == ITEM_LAX_INCENSE or item_b == ITEM_LAX_INCENSE
	var has_sea := item_a == ITEM_SEA_INCENSE or item_b == ITEM_SEA_INCENSE
	if base == "WYNAUT":
		if has_lax:
			notes.append("亲代携带 Lax Incense → 孵出 WYNAUT")
		else:
			key = "WOBBUFFET"
			notes.append("未携带 Lax Incense → 孵出 WOBBUFFET（携带则孵出 WYNAUT）")
	elif base == "AZURILL":
		if has_sea:
			notes.append("亲代携带 Sea Incense → 孵出 AZURILL")
		else:
			key = "MARILL"
			notes.append("未携带 Sea Incense → 孵出 MARILL（携带则孵出 AZURILL）")
	var alternatives: Array = [[key, 100]]
	if key == "NIDORAN_F":
		alternatives = [["NIDORAN_F", 50], ["NIDORAN_M", 50]]
		notes.append("雌性后代为 NIDORAN F，雄性后代为 NIDORAN M（各 50%）")
	elif key == "ILLUMISE":
		alternatives = [["ILLUMISE", 50], ["VOLBEAT", 50]]
		notes.append("雌性后代为 ILLUMISE，雄性后代为 VOLBEAT（各 50%）")
	if key == "PICHU" and (item_a == ITEM_LIGHT_BALL or item_b == ITEM_LIGHT_BALL):
		notes.append("亲代携带 Light Ball → 后代 PICHU 额外学会 VOLT TACKLE")
	return {"key": key, "mother": mother, "alternatives": alternatives, "notes": notes}

static func _nature_from_name(nature_name: String) -> String:
	return str(nature_info(nature_name).get("name", "HARDY"))

## 性格遗传：母方（或百变怪）携带不变之石时 50% 遗传该方性格（Emerald GetParentToInheritNature）
static func roll_nature(a_key: String, a_rec: Dictionary, a_nature: String, a_item: String, b_key: String, b_rec: Dictionary, b_nature: String, b_item: String, rng: RandomNumberGenerator) -> Dictionary:
	var holder := ""
	var holder_nature := ""
	if a_key == "DITTO":
		holder = "a"
		holder_nature = a_nature
	elif b_key == "DITTO":
		holder = "b"
		holder_nature = b_nature
	else:
		var mother := mother_key(a_key, a_rec, b_key, b_rec)
		if mother == a_key:
			holder = "a"
			holder_nature = a_nature
		else:
			holder = "b"
			holder_nature = b_nature
	var holder_item := a_item if holder == "a" else b_item
	if holder_item == ITEM_EVERSTONE and rng.randf() < 0.5:
		return {"nature": _nature_from_name(holder_nature), "inherited": true, "from": holder}
	var pick: Dictionary = NATURES[rng.randi_range(0, NATURES.size() - 1)] as Dictionary
	return {"nature": str(pick.get("name", "HARDY")), "inherited": false, "from": ""}

## 第三世代原版 IV 继承（含 RemoveIVIndexFromList 删除下标 i 的 bug：HP 仅第 1 次可被选中，防御不参与第 3 次）
static func inherit_ivs(a_ivs: Dictionary, b_ivs: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for key in STAT_KEYS:
		out[key] = rng.randi_range(0, 31)
	var available: Array = [0, 1, 2, 3, 4, 5]
	var selected: Array = []
	for i in 3:
		var pick_pos := rng.randi_range(0, (6 - i) - 1)
		var stat_index := int(available[pick_pos])
		selected.append(stat_index)
		available[i] = -1
		var temp: Array = available.duplicate()
		var j := 0
		for k in 6:
			if int(temp[k]) != -1:
				available[j] = int(temp[k])
				j += 1
	for stat_index in selected:
		var key := IV_KEYS[int(stat_index)]
		if rng.randi_range(0, 1) == 0:
			out[key] = int(a_ivs.get(key, 0))
		else:
			out[key] = int(b_ivs.get(key, 0))
	return out

static func roll_gender(rec: Dictionary, rng: RandomNumberGenerator) -> String:
	var fixed := gender_fixed(rec)
	if fixed != "":
		return fixed
	var g: Dictionary = rec.get("gender", {}) as Dictionary
	var raw = g.get("female_percent", 50.0)
	var fp := 50.0 if raw == null else float(raw)
	return "female" if rng.randf() * 100.0 < fp else "male"

static func roll_ability(rec: Dictionary, rng: RandomNumberGenerator) -> String:
	var abilities: Array = rec.get("abilities", []) as Array
	if abilities.is_empty():
		return ""
	if abilities.size() == 1:
		return str(abilities[0])
	return str(abilities[rng.randi_range(0, abilities.size() - 1)])

## 模拟一枚蛋（rng 由调用方提供，便于测试固定种子）
static func simulate_egg(a_key: String, a_rec: Dictionary, a_nature: String, a_ivs: Dictionary, a_item: String, b_key: String, b_rec: Dictionary, b_nature: String, b_ivs: Dictionary, b_item: String, different_trainers: bool, species_index: Dictionary, parent_map: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var comp := compatibility(a_key, a_rec, b_key, b_rec, different_trainers)
	if not bool(comp.get("compatible", false)):
		return {"ok": false, "compat": comp, "reason": str(comp.get("reason", "亲代不相容"))}
	var child := child_species(a_key, a_rec, b_key, b_rec, a_item, b_item, species_index, parent_map)
	var base_key := str(child.get("key", ""))
	var mother := str(child.get("mother", a_key))
	var child_key := base_key
	var base_rec: Dictionary = (species_index.get(base_key, {}) as Dictionary)
	var gender := ""
	# 尼多兰 / 甜甜萤 的性别由蛋的性格值 EGG_GENDER_MALE 位决定后代物种（50%）
	if base_key == "NIDORAN_F":
		if rng.randi_range(0, 1) == 1:
			child_key = "NIDORAN_M"
			gender = "male"
			base_rec = species_index.get(child_key, {}) as Dictionary
		else:
			gender = "female"
	elif base_key == "ILLUMISE":
		if rng.randi_range(0, 1) == 1:
			child_key = "VOLBEAT"
			gender = "male"
			base_rec = species_index.get(child_key, {}) as Dictionary
		else:
			gender = "female"
	else:
		gender = roll_gender(base_rec, rng)
	var nature_res := roll_nature(a_key, a_rec, a_nature, a_item, b_key, b_rec, b_nature, b_item, rng)
	var ivs := inherit_ivs(a_ivs, b_ivs, rng)
	var nature_name := str(nature_res.get("nature", "HARDY"))
	var ability := roll_ability(base_rec, rng)
	var empty_evs := {}
	var stats := calc_stats(base_rec, 5, nature_name, ivs, empty_evs)
	var iv_total := 0
	for key in STAT_KEYS:
		iv_total += int(ivs.get(key, 0))
	var notes: Array = (child.get("notes", []) as Array).duplicate()
	return {
		"ok": true,
		"species": child_key,
		"name": str(base_rec.get("name", child_key)),
		"id": int(base_rec.get("id", 0)),
		"gender": gender,
		"nature": nature_name,
		"nature_cn": nature_cn(nature_name),
		"nature_inherited": bool(nature_res.get("inherited", false)),
		"nature_from": str(nature_res.get("from", "")),
		"ability": ability,
		"ivs": ivs,
		"iv_total": iv_total,
		"stats": stats,
		"compat": comp,
		"mother": mother,
		"egg_cycles": int(base_rec.get("egg_cycles", 0)),
		"egg_steps": egg_steps(base_rec),
		"notes": notes,
	}

## 批量模拟统计
static func simulate_eggs(count: int, a_key: String, a_rec: Dictionary, a_nature: String, a_ivs: Dictionary, a_item: String, b_key: String, b_rec: Dictionary, b_nature: String, b_ivs: Dictionary, b_item: String, different_trainers: bool, species_index: Dictionary, parent_map: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var n := maxi(count, 1)
	var ok_count := 0
	var iv_sum_total := 0
	var max_iv_total := 0
	var five_v := 0
	var perfect31 := 0
	var species_counts := {}
	var sample: Dictionary = {}
	for i in n:
		var res := simulate_egg(a_key, a_rec, a_nature, a_ivs, a_item, b_key, b_rec, b_nature, b_ivs, b_item, different_trainers, species_index, parent_map, rng)
		if not bool(res.get("ok", false)):
			return {"ok": false, "count": n, "compat": res.get("compat", {}), "reason": str(res.get("reason", ""))}
		if sample.is_empty():
			sample = res
		ok_count += 1
		var ivs: Dictionary = res.get("ivs", {}) as Dictionary
		var t := 0
		var c31 := 0
		for key in STAT_KEYS:
			var v := int(ivs.get(key, 0))
			t += v
			if v == 31:
				c31 += 1
		iv_sum_total += t
		max_iv_total = maxi(max_iv_total, t)
		perfect31 += c31
		if c31 >= 5:
			five_v += 1
		var skey := str(res.get("species", ""))
		species_counts[skey] = int(species_counts.get(skey, 0)) + 1
	return {
		"ok": true,
		"count": ok_count,
		"avg_iv_total": float(iv_sum_total) / float(ok_count),
		"avg_iv": float(iv_sum_total) / float(ok_count) / 6.0,
		"max_iv_total": max_iv_total,
		"perfect31": perfect31,
		"five_v": five_v,
		"species_counts": species_counts,
		"sample": sample,
		"compat": sample.get("compat", {}),
	}

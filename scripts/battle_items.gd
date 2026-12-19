extends RefCounted

## 第三世代（绿宝石）道具数据库与效果：对齐 pokeemerald 的 gItems[] / gItemEffectTable[] /
## CalculateBaseDamage / Cmd_accuracycheck / Cmd_critcalc / ItemBattleEffects / Cmd_getexp。
## 数据覆盖全部 310 项道具（data/items.json）；其中 70 项携带效果生效：剩饭、贝壳之铃、专爱头巾（含锁招）、
## 心之水滴、电气球、粗骨头、深海之牙 / 鳞、金属粉、17 种属性增强道具 + 海之熏香、光粉 / 悠闲熏香、
## 焦点镜 / 大葱 / 吉利拳、先制之爪、王者之证、气势头带、白色药草、力量护腕（速度减半）、幸运蛋（经验 ×1.5）、
## 苹野果（PP 归零回复 10）、树果汁与全部树果（异常治愈 / HP 回复 / 性格口味 / 能力激发 / 聚气）。
## 另提供战斗内主动使用（回复 / 状态 / 复活 / PP / X 强化 / 防御护符 / 要害强化）与场地使用接口
## （努力值药剂 / 降努力树果 / PP 提升剂 / 神奇糖果 / 进化石 / TM·HM / 驱虫喷雾 / 圣灰）。

const BreedingCalc = preload("res://scripts/breeding_calc.gd")

const ALL_STATS: Array[String] = ["attack", "defense", "sp_attack", "sp_defense", "speed"]
const STAT_CN := {
	"attack": "攻击", "defense": "防御", "sp_attack": "特攻", "sp_defense": "特防", "speed": "速度",
}
const TYPE_CN := {
	"NORMAL": "一般", "FIGHTING": "格斗", "FLYING": "飞行", "POISON": "毒", "GROUND": "地面",
	"ROCK": "岩石", "BUG": "虫", "GHOST": "幽灵", "STEEL": "钢", "FIRE": "火", "WATER": "水",
	"GRASS": "草", "ELECTRIC": "电", "PSYCHIC": "超能力", "ICE": "冰", "DRAGON": "龙", "DARK": "恶",
}

## 界面可选道具：全部 310 项（NONE + 70 项携带效果道具 + 其余战斗消耗道具 + 其余按原版 ID 排序）
const UI_ITEMS: Array[String] = [
	"NONE", "BERRY_JUICE", "CHERI_BERRY", "CHESTO_BERRY", "PECHA_BERRY", "RAWST_BERRY", "ASPEAR_BERRY", "LEPPA_BERRY",
	"ORAN_BERRY", "PERSIM_BERRY", "LUM_BERRY", "SITRUS_BERRY", "FIGY_BERRY", "WIKI_BERRY", "MAGO_BERRY", "AGUAV_BERRY",
	"IAPAPA_BERRY", "LIECHI_BERRY", "GANLON_BERRY", "SALAC_BERRY", "PETAYA_BERRY", "APICOT_BERRY", "LANSAT_BERRY", "STARF_BERRY",
	"BRIGHT_POWDER", "WHITE_HERB", "MACHO_BRACE", "EXP_SHARE", "QUICK_CLAW", "SOOTHE_BELL", "MENTAL_HERB", "CHOICE_BAND",
	"KINGS_ROCK", "SILVER_POWDER", "AMULET_COIN", "CLEANSE_TAG", "SOUL_DEW", "DEEP_SEA_TOOTH", "DEEP_SEA_SCALE", "SMOKE_BALL",
	"EVERSTONE", "FOCUS_BAND", "LUCKY_EGG", "SCOPE_LENS", "METAL_COAT", "LEFTOVERS", "DRAGON_SCALE", "LIGHT_BALL",
	"SOFT_SAND", "HARD_STONE", "MIRACLE_SEED", "BLACK_GLASSES", "BLACK_BELT", "MAGNET", "MYSTIC_WATER", "SHARP_BEAK",
	"POISON_BARB", "NEVER_MELT_ICE", "SPELL_TAG", "TWISTED_SPOON", "CHARCOAL", "DRAGON_FANG", "SILK_SCARF", "UP_GRADE",
	"SHELL_BELL", "SEA_INCENSE", "LAX_INCENSE", "LUCKY_PUNCH", "METAL_POWDER", "THICK_CLUB", "STICK", "POTION",
	"ANTIDOTE", "BURN_HEAL", "ICE_HEAL", "AWAKENING", "PARALYZE_HEAL", "FULL_RESTORE", "MAX_POTION", "HYPER_POTION",
	"SUPER_POTION", "FULL_HEAL", "REVIVE", "MAX_REVIVE", "FRESH_WATER", "SODA_POP", "LEMONADE", "MOOMOO_MILK",
	"ENERGY_POWDER", "ENERGY_ROOT", "HEAL_POWDER", "REVIVAL_HERB", "ETHER", "MAX_ETHER", "ELIXIR", "MAX_ELIXIR",
	"LAVA_COOKIE", "BLUE_FLUTE", "YELLOW_FLUTE", "RED_FLUTE", "GUARD_SPEC", "DIRE_HIT", "X_ATTACK", "X_DEFEND",
	"X_SPEED", "X_ACCURACY", "X_SPECIAL", "MASTER_BALL", "ULTRA_BALL", "GREAT_BALL", "POKE_BALL", "SAFARI_BALL",
	"NET_BALL", "DIVE_BALL", "NEST_BALL", "REPEAT_BALL", "TIMER_BALL", "LUXURY_BALL", "PREMIER_BALL", "BLACK_FLUTE",
	"WHITE_FLUTE", "SACRED_ASH", "SHOAL_SALT", "SHOAL_SHELL", "RED_SHARD", "BLUE_SHARD", "YELLOW_SHARD", "GREEN_SHARD",
	"HP_UP", "PROTEIN", "IRON", "CARBOS", "CALCIUM", "RARE_CANDY", "PP_UP", "ZINC",
	"PP_MAX", "POKE_DOLL", "FLUFFY_TAIL", "SUPER_REPEL", "MAX_REPEL", "ESCAPE_ROPE", "REPEL", "SUN_STONE",
	"MOON_STONE", "FIRE_STONE", "THUNDER_STONE", "WATER_STONE", "LEAF_STONE", "TINY_MUSHROOM", "BIG_MUSHROOM", "PEARL",
	"BIG_PEARL", "STARDUST", "STAR_PIECE", "NUGGET", "HEART_SCALE", "ORANGE_MAIL", "HARBOR_MAIL", "GLITTER_MAIL",
	"MECH_MAIL", "WOOD_MAIL", "WAVE_MAIL", "BEAD_MAIL", "SHADOW_MAIL", "TROPIC_MAIL", "DREAM_MAIL", "FAB_MAIL",
	"RETRO_MAIL", "RAZZ_BERRY", "BLUK_BERRY", "NANAB_BERRY", "WEPEAR_BERRY", "PINAP_BERRY", "POMEG_BERRY", "KELPSY_BERRY",
	"QUALOT_BERRY", "HONDEW_BERRY", "GREPA_BERRY", "TAMATO_BERRY", "CORNN_BERRY", "MAGOST_BERRY", "RABUTA_BERRY", "NOMEL_BERRY",
	"SPELON_BERRY", "PAMTRE_BERRY", "WATMEL_BERRY", "DURIN_BERRY", "BELUE_BERRY", "ENIGMA_BERRY", "RED_SCARF", "BLUE_SCARF",
	"PINK_SCARF", "GREEN_SCARF", "YELLOW_SCARF", "MACH_BIKE", "COIN_CASE", "ITEMFINDER", "OLD_ROD", "GOOD_ROD",
	"SUPER_ROD", "SS_TICKET", "CONTEST_PASS", "WAILMER_PAIL", "DEVON_GOODS", "SOOT_SACK", "BASEMENT_KEY", "ACRO_BIKE",
	"POKEBLOCK_CASE", "LETTER", "EON_TICKET", "RED_ORB", "BLUE_ORB", "SCANNER", "GO_GOGGLES", "METEORITE",
	"ROOM_1_KEY", "ROOM_2_KEY", "ROOM_4_KEY", "ROOM_6_KEY", "STORAGE_KEY", "ROOT_FOSSIL", "CLAW_FOSSIL", "DEVON_SCOPE",
	"TM01", "TM02", "TM03", "TM04", "TM05", "TM06", "TM07", "TM08",
	"TM09", "TM10", "TM11", "TM12", "TM13", "TM14", "TM15", "TM16",
	"TM17", "TM18", "TM19", "TM20", "TM21", "TM22", "TM23", "TM24",
	"TM25", "TM26", "TM27", "TM28", "TM29", "TM30", "TM31", "TM32",
	"TM33", "TM34", "TM35", "TM36", "TM37", "TM38", "TM39", "TM40",
	"TM41", "TM42", "TM43", "TM44", "TM45", "TM46", "TM47", "TM48",
	"TM49", "TM50", "HM01", "HM02", "HM03", "HM04", "HM05", "HM06",
	"HM07", "HM08", "OAKS_PARCEL", "POKE_FLUTE", "SECRET_KEY", "BIKE_VOUCHER", "GOLD_TEETH", "OLD_AMBER",
	"CARD_KEY", "LIFT_KEY", "HELIX_FOSSIL", "DOME_FOSSIL", "SILPH_SCOPE", "BICYCLE", "TOWN_MAP", "VS_SEEKER",
	"FAME_CHECKER", "TM_CASE", "BERRY_POUCH", "TEACHY_TV", "TRI_PASS", "RAINBOW_PASS", "TEA", "MYSTIC_TICKET",
	"AURORA_TICKET", "POWDER_JAR", "RUBY", "SAPPHIRE", "MAGMA_EMBLEM", "OLD_SEA_MAP",
]

## 属性增强道具 → 属性
const TYPE_ITEMS := {
	"SILK_SCARF": "NORMAL", "BLACK_BELT": "FIGHTING", "SHARP_BEAK": "FLYING", "POISON_BARB": "POISON",
	"SOFT_SAND": "GROUND", "HARD_STONE": "ROCK", "SILVER_POWDER": "BUG", "SPELL_TAG": "GHOST",
	"METAL_COAT": "STEEL", "CHARCOAL": "FIRE", "MYSTIC_WATER": "WATER", "MIRACLE_SEED": "GRASS",
	"MAGNET": "ELECTRIC", "TWISTED_SPOON": "PSYCHIC", "NEVER_MELT_ICE": "ICE", "DRAGON_FANG": "DRAGON",
	"BLACK_GLASSES": "DARK",
}

const CURE_BERRIES := {
	"CHERI_BERRY": "paralysis", "CHESTO_BERRY": "sleep", "PECHA_BERRY": "poison",
	"RAWST_BERRY": "burn", "ASPEAR_BERRY": "freeze",
}
const HP_HALF_BERRIES: Array[String] = [
	"ORAN_BERRY", "SITRUS_BERRY", "FIGY_BERRY", "WIKI_BERRY", "MAGO_BERRY", "AGUAV_BERRY", "IAPAPA_BERRY",
]
## 口味树果 → 讨厌该口味（性格下降项）的能力键
const FLAVOR_BERRIES := {
	"FIGY_BERRY": "attack", "WIKI_BERRY": "sp_attack", "MAGO_BERRY": "speed",
	"AGUAV_BERRY": "sp_defense", "IAPAPA_BERRY": "defense",
}
const PINCH_BERRIES := {
	"LIECHI_BERRY": "attack", "GANLON_BERRY": "defense", "SALAC_BERRY": "speed",
	"PETAYA_BERRY": "sp_attack", "APICOT_BERRY": "sp_defense", "STARF_BERRY": "random",
}

## 完整道具数据库（data/items.json，由 pokeemerald 道具表导出：310 项）
static var _db_cache: Dictionary = {}

static func _db() -> Dictionary:
	if _db_cache.is_empty():
		if FileAccess.file_exists("res://data/items.json"):
			var f := FileAccess.open("res://data/items.json", FileAccess.READ)
			if f != null:
				var parsed = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary:
					var items_v = (parsed as Dictionary).get("items", {})
					if items_v is Dictionary:
						_db_cache = items_v as Dictionary
	return _db_cache

static func all_items() -> Array[String]:
	return UI_ITEMS

## 分类键（与 data/items.json 的 categories 一致，按图鉴展示顺序）
static func all_categories() -> Array[String]:
	return ["medicine", "status", "revive", "pp", "battle", "vitamin", "berry", "held", "ball", "tmhm", "mail", "evolution", "material", "valuable", "key", "other"]

const CATEGORY_CN := {
	"medicine": "回复药", "status": "状态药", "revive": "复活药", "pp": "PP 回复",
	"battle": "战斗道具", "vitamin": "强化剂", "berry": "树果", "held": "携带道具",
	"ball": "精灵球", "tmhm": "招式学习器", "mail": "邮件", "evolution": "进化石",
	"material": "素材", "valuable": "贵重品", "key": "重要物品", "other": "其他",
}

static func category_cn(category: String) -> String:
	return str(CATEGORY_CN.get(category, category))

static func all_pockets() -> Dictionary:
	return {"items": "道具", "balls": "精灵球", "tmhm": "招式学习器", "berries": "树果", "key": "重要物品"}

static func pocket_cn(pocket: String) -> String:
	return str(all_pockets().get(pocket, pocket))

static func pocket_of(id: String) -> String:
	return str(item_info(id).get("pocket", "items"))

## 携带效果中文名
const HOLD_EFFECT_CN := {
	"RESTORE_HP": "HP 不足时回复", "RESTORE_PP": "招式 PP 耗尽时回复 10",
	"EVASION_UP": "提升闪避", "WATER_POWER": "增强水属性招式",
	"CURE_PAR": "治愈麻痹", "CURE_SLP": "治愈睡眠", "CURE_PSN": "治愈中毒",
	"CURE_BRN": "治愈灼伤", "CURE_FRZ": "治愈冰冻", "CURE_CONFUSION": "治愈混乱",
	"CURE_STATUS": "治愈任意异常状态", "CURE_ATTRACT": "解除着迷",
	"CONFUSE_SPICY": "降低特攻并混乱", "CONFUSE_DRY": "降低防御并混乱",
	"CONFUSE_SWEET": "降低速度并混乱", "CONFUSE_BITTER": "降低特防并混乱",
	"CONFUSE_SOUR": "降低攻击并混乱",
	"ATTACK_UP": "HP 不足时提升攻击", "DEFENSE_UP": "HP 不足时提升防御",
	"SPEED_UP": "HP 不足时提升速度", "SP_ATTACK_UP": "HP 不足时提升特攻",
	"SP_DEFENSE_UP": "HP 不足时提升特防",
	"CRITICAL_UP": "HP 不足时进入聚气", "RANDOM_STAT_UP": "HP 不足时随机提升一项能力",
	"RESTORE_STATS": "恢复被降低的能力",
	"MACHO_BRACE": "速度减半、努力值翻倍", "EXP_SHARE": "未参战宝可梦获得一半经验",
	"QUICK_CLAW": "20% 几率抢先行动", "FRIENDSHIP_UP": "提升亲密度",
	"CHOICE_BAND": "攻击 ×1.5 但只能使用同一招式", "FLINCH": "攻击时 10% 几率使目标畏缩",
	"BUG_POWER": "增强虫属性招式", "DOUBLE_PRIZE": "战斗后金币翻倍",
	"REPEL": "降低野生宝可梦出现率", "SOUL_DEW": "增强拉帝亚斯 / 拉帝欧斯特攻",
	"DEEP_SEA_TOOTH": "增强珍珠贝特攻", "DEEP_SEA_SCALE": "增强珍珠贝特防",
	"CAN_ALWAYS_RUN": "必定能逃走", "PREVENT_EVOLVE": "阻止进化",
	"FOCUS_BAND": "10% 几率以 1 HP 撑住", "LUCKY_EGG": "获得经验 ×1.5",
	"SCOPE_LENS": "击中要害率提升", "STEEL_POWER": "增强钢属性招式",
	"LEFTOVERS": "每回合回复 1/16 HP", "DRAGON_SCALE": "增强龙属性招式",
	"LIGHT_BALL": "皮卡丘双攻翻倍", "GROUND_POWER": "增强地面属性招式",
	"ROCK_POWER": "增强岩石属性招式", "GRASS_POWER": "增强草属性招式",
	"DARK_POWER": "增强恶属性招式", "FIGHTING_POWER": "增强格斗属性招式",
	"ELECTRIC_POWER": "增强电属性招式", "FLYING_POWER": "增强飞行属性招式",
	"POISON_POWER": "增强毒属性招式", "ICE_POWER": "增强冰属性招式",
	"GHOST_POWER": "增强幽灵属性招式", "PSYCHIC_POWER": "增强超能力属性招式",
	"FIRE_POWER": "增强火属性招式", "DRAGON_POWER": "增强龙属性招式",
	"NORMAL_POWER": "增强一般属性招式", "UP_GRADE": "增强多边兽特攻",
	"SHELL_BELL": "造成伤害后回复 1/8", "LUCKY_PUNCH": "吉利蛋击中要害率 +2",
	"METAL_POWDER": "百变怪防御 ×1.5", "THICK_CLUB": "嘎啦嘎啦攻击翻倍",
	"STICK": "大葱鸭击中要害率 +2",
}

static func hold_effect_cn(effect: String) -> String:
	var e := effect.to_upper()
	if e == "" or e == "NONE":
		return "无"
	return str(HOLD_EFFECT_CN.get(e, e))

const BATTLE_KIND_CN := {
	"ball": "精灵球（仅野生对战）", "medicine": "回复 / 状态 / 复活",
	"stat": "能力强化 / 防御护符 / 要害强化", "pp": "PP 回复",
	"escape": "逃走 / 脱战", "enigma": "e-Reader 谜之果（默认无效果）",
	"none": "不可在战斗中使用",
}

static func battle_kind_cn(kind: String) -> String:
	return str(BATTLE_KIND_CN.get(kind, kind))

const FIELD_KIND_CN := {
	"medicine": "回复 / 解除状态", "pp_recovery": "回复 PP", "pp_up": "提升 PP 上限",
	"rare_candy": "提升 1 级", "evolution_stone": "进化", "reduce_ev": "降低努力值",
	"tmhm": "教授招式", "mail": "携带邮件", "repel": "驱虫喷雾", "escape_rope": "脱出",
	"sacred_ash": "复活全队", "bike": "自行车", "rod": "钓竿", "enigma": "谜之果",
	"flute": "吹奏笛子", "key": "重要物品", "none": "无场地效果",
}

static func field_kind_cn(kind: String) -> String:
	return str(FIELD_KIND_CN.get(kind, kind))

static func item_info(id: String) -> Dictionary:
	var norm := normalize_item(id)
	return (_db().get(norm, {}) as Dictionary)

static func item_category(id: String) -> String:
	return str(item_info(id).get("category", "other"))

static func item_category_cn(id: String) -> String:
	return str(item_info(id).get("category_cn", "其他"))

static func item_price(id: String) -> int:
	return int(item_info(id).get("price", 0))

static func item_effect(id: String) -> Dictionary:
	var eff = item_info(id).get("effect", {})
	return eff as Dictionary if eff is Dictionary else {}

static func battle_kind(id: String) -> String:
	return str(item_info(id).get("battle_kind", "none"))

static func field_kind(id: String) -> String:
	return str(item_info(id).get("field_kind", "none"))

static func hold_effect(id: String) -> String:
	return str(item_info(id).get("hold_effect", ""))

static func tm_move(id: String) -> String:
	return str(item_info(id).get("tm_move", ""))

static func normalize_item(raw: String) -> String:
	var up := raw.strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	if up == "":
		return "NONE"
	if (_db().has(up) or up == "NONE"):
		return up
	return "NONE"

static func is_supported(raw: String) -> bool:
	var up := raw.strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	return up == "" or up == "NONE" or _db().has(up)

## 严格检查是否存在该道具键（不回落 NONE）
static func has_item_key(raw: String) -> bool:
	var up := raw.strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	return up == "NONE" or _db().has(up)

## 读取宝可梦字典中的道具（未知 / 空 → NONE）
static func mon_item(mon: Dictionary) -> String:
	var raw := str(mon.get("item", "NONE")).strip_edges().to_upper().replace(" ", "_").replace("-", "_")
	if raw == "" or raw == "NONE":
		return "NONE"
	if _db().has(raw) or raw == "NONE":
		return raw
	return "NONE"

static func item_cn(id: String) -> String:
	var norm := normalize_item(id)
	if norm == "NONE":
		return "无"
	var info: Dictionary = _db().get(norm, {}) as Dictionary
	return str(info.get("cn", norm))

static func item_desc(id: String) -> String:
	var norm := normalize_item(id)
	if norm == "NONE":
		return "不携带道具"
	return str(item_info(norm).get("desc", ""))

static func option_text(id: String) -> String:
	var norm := normalize_item(id)
	if norm == "NONE":
		return "无（不携带道具）"
	return "%s（%s）" % [item_cn(norm), norm]

static func _pct_text(pct: int) -> String:
	if pct % 100 == 0:
		return str(pct / 100)
	var whole := pct / 100
	var frac := pct % 100
	if frac % 10 == 0:
		return "%d.%d" % [whole, frac / 10]
	return "%d.%02d" % [whole, frac]

## 能力值道具倍率：返回 {"percent": 100..200, "note": "..."}（100 = 不修正）
static func stat_modifier(species: String, item: String, stat: String) -> Dictionary:
	var sp := species.to_upper()
	var it := normalize_item(item)
	var pct := 100
	match it:
		"CHOICE_BAND":
			if stat == "attack":
				pct = 150
		"THICK_CLUB":
			if stat == "attack" and (sp == "CUBONE" or sp == "MAROWAK"):
				pct = 200
		"METAL_POWDER":
			if stat == "defense" and sp == "DITTO":
				pct = 200
		"LIGHT_BALL":
			if stat == "sp_attack" and sp == "PIKACHU":
				pct = 200
		"DEEP_SEA_TOOTH":
			if stat == "sp_attack" and sp == "CLAMPERL":
				pct = 200
		"DEEP_SEA_SCALE":
			if stat == "sp_defense" and sp == "CLAMPERL":
				pct = 200
		"SOUL_DEW":
			if (stat == "sp_attack" or stat == "sp_defense") and (sp == "LATIOS" or sp == "LATIAS"):
				pct = 150
	if pct == 100:
		return {"percent": 100, "note": ""}
	return {
		"percent": pct,
		"note": "%s：%s ×%s" % [item_cn(it), str(STAT_CN.get(stat, stat)), _pct_text(pct)],
	}

## 属性增强道具倍率（110 = ×1.1；海之熏香 105 = ×1.05）
static func type_boost_percent(item: String, move_type: String) -> int:
	var it := normalize_item(item)
	var mt := move_type.to_upper()
	if it == "SEA_INCENSE":
		return 105 if mt == "WATER" else 100
	if TYPE_ITEMS.has(it) and str(TYPE_ITEMS[it]) == mt:
		return 110
	return 100

static func type_boost_note(item: String, move_type: String) -> String:
	var it := normalize_item(item)
	var pct := type_boost_percent(it, move_type)
	if pct <= 100:
		return ""
	var mt := move_type.to_upper()
	return "%s：%s属性招式伤害 ×%s" % [item_cn(it), str(TYPE_CN.get(mt, mt)), _pct_text(pct)]

## 守方被命中修正（光粉 / 悠闲熏香 → 90）
static func accuracy_modifier(defender_item: String) -> Dictionary:
	var it := normalize_item(defender_item)
	if it == "BRIGHT_POWDER" or it == "LAX_INCENSE":
		return {"percent": 90, "note": "%s：对手命中率 ×0.9" % item_cn(it)}
	return {"percent": 100, "note": ""}

## 击中要害等级加成（焦点镜 +1；大葱 / 吉利拳对应物种 +2）
static func crit_stage_bonus(species: String, item: String) -> int:
	var sp := species.to_upper()
	var it := normalize_item(item)
	if it == "SCOPE_LENS":
		return 1
	if it == "STICK" and sp == "FARFETCHD":
		return 2
	if it == "LUCKY_PUNCH" and sp == "CHANSEY":
		return 2
	return 0

static func is_berry(item: String) -> bool:
	return CURE_BERRIES.has(item) or item == "LUM_BERRY" or item == "PERSIM_BERRY" or HP_HALF_BERRIES.has(item) or PINCH_BERRIES.has(item) or item == "LANSAT_BERRY"

static func _nature_down(nature_name: String) -> String:
	var info: Dictionary = BreedingCalc.nature_info(nature_name.to_upper())
	return str(info.get("down", ""))

static func _consume(mon: Dictionary, label: String, item: String, logs: Array[String]) -> void:
	mon["item"] = "NONE"
	logs.append("  %s 吃掉了 %s！" % [label, item_cn(item)])

## 异常 / 混乱治愈树果：状态施加或混乱后立即触发（不需随机数）
static func try_cure_berry(mon: Dictionary, label: String, logs: Array[String]) -> bool:
	if bool(mon.get("fainted", false)):
		return false
	var item := mon_item(mon)
	if item == "NONE" or (not CURE_BERRIES.has(item) and item != "LUM_BERRY" and item != "PERSIM_BERRY"):
		return false
	var status := str(mon.get("status", "none"))
	var vol: Dictionary = mon.get("volatile", {}) as Dictionary
	var confused := int(vol.get("confused", 0)) > 0
	if item == "LUM_BERRY":
		if status == "none" and not confused:
			return false
		_consume(mon, label, item, logs)
		if status != "none":
			mon["status"] = "none"
			mon["status_turns"] = 0
			vol["toxic"] = false
			vol["toxic_counter"] = 0
		vol["confused"] = 0
		logs.append("  %s 的异常状态与混乱解除了！" % label)
		return true
	if item == "PERSIM_BERRY":
		if not confused:
			return false
		_consume(mon, label, item, logs)
		vol["confused"] = 0
		logs.append("  %s 的混乱解除了！" % label)
		return true
	var want := str(CURE_BERRIES[item])
	if status != want:
		return false
	_consume(mon, label, item, logs)
	mon["status"] = "none"
	mon["status_turns"] = 0
	if want == "poison":
		vol["toxic"] = false
		vol["toxic_counter"] = 0
	logs.append("  %s 的%s状态解除了！" % [label, status_cn_short(want)])
	return true

static func status_cn_short(status: String) -> String:
	match status:
		"burn":
			return "灼伤"
		"paralysis":
			return "麻痹"
		"poison":
			return "中毒"
		"sleep":
			return "睡眠"
		"freeze":
			return "冰冻"
	return status

## 通用树果判定（HP 回复 / 性格口味 / 能力激发）：在受伤后与回合末调用
static func try_berry(mon: Dictionary, label: String, rng: RandomNumberGenerator, logs: Array[String]) -> bool:
	if bool(mon.get("fainted", false)):
		return false
	var item := mon_item(mon)
	if item == "NONE":
		return false
	var hp := int(mon.get("hp", 0))
	var max_hp := maxi(1, int(mon.get("max_hp", 1)))
	if item == "BERRY_JUICE":
		if hp >= max_hp or hp > max_hp / 2:
			return false
		_consume(mon, label, item, logs)
		var before_bj := hp
		mon["hp"] = mini(max_hp, hp + 20)
		logs.append("  %s 回复了 %d 点 HP！" % [label, int(mon["hp"]) - before_bj])
		return true
	if not is_berry(item):
		return false
	if try_cure_berry(mon, label, logs):
		return true
	if hp >= max_hp:
		return false
	var vol: Dictionary = mon.get("volatile", {}) as Dictionary
	if HP_HALF_BERRIES.has(item):
		if hp > max_hp / 2:
			return false
		_consume(mon, label, item, logs)
		var amt := 10
		if item == "SITRUS_BERRY":
			amt = 30
		elif FLAVOR_BERRIES.has(item):
			amt = maxi(1, int(max_hp / 8))
		var before := hp
		mon["hp"] = mini(max_hp, hp + amt)
		logs.append("  %s 回复了 %d 点 HP！" % [label, int(mon["hp"]) - before])
		if FLAVOR_BERRIES.has(item) and not bool(mon.get("fainted", false)):
			var down := _nature_down(str(mon.get("nature", "HARDY")))
			if down == str(FLAVOR_BERRIES[item]):
				vol["confused"] = rng.randi_range(2, 5)
				logs.append("  %s 因为性格不合陷入了混乱！" % label)
		return true
	if item == "LANSAT_BERRY":
		if hp > max_hp / 4:
			return false
		_consume(mon, label, item, logs)
		vol["focus_energy"] = true
		logs.append("  %s 进入了聚气状态！" % label)
		return true
	if PINCH_BERRIES.has(item):
		if hp > max_hp / 4:
			return false
		_consume(mon, label, item, logs)
		var stat := str(PINCH_BERRIES[item])
		var amount := 1
		if stat == "random":
			stat = str(ALL_STATS[rng.randi_range(0, ALL_STATS.size() - 1)])
			amount = 2
		_boost_stage(mon, stat, amount, label, logs)
		return true
	return false

static func _boost_stage(mon: Dictionary, stat: String, delta: int, label: String, logs: Array[String]) -> void:
	var stages_v = mon.get("stages", null)
	if not (stages_v is Dictionary):
		return
	var stages: Dictionary = stages_v as Dictionary
	if not stages.has(stat):
		return
	var cur := int(stages.get(stat, 0))
	var nxt := clampi(cur + delta, -6, 6)
	stages[stat] = nxt
	logs.append("  %s 的%s提高了 %d 级！" % [label, str(STAT_CN.get(stat, stat)), nxt - cur])

## 白色药草：任意一项能力被降低后恢复全部负等级并消耗
static func try_white_herb(mon: Dictionary, label: String, logs: Array[String]) -> bool:
	if bool(mon.get("fainted", false)) or mon_item(mon) != "WHITE_HERB":
		return false
	var stages_v = mon.get("stages", null)
	if not (stages_v is Dictionary):
		return false
	var stages: Dictionary = stages_v as Dictionary
	var restored := false
	for k_v in stages.keys():
		var k := str(k_v)
		if int(stages.get(k, 0)) < 0:
			stages[k] = 0
			restored = true
	if not restored:
		return false
	mon["item"] = "NONE"
	logs.append("  %s 的白色药草恢复了被降低的能力！" % label)
	return true

## 剩饭：回合末回复 1/16 最大 HP
static func leftovers_heal(mon: Dictionary, label: String, logs: Array[String]) -> int:
	if bool(mon.get("fainted", false)) or mon_item(mon) != "LEFTOVERS":
		return 0
	var max_hp := int(mon.get("max_hp", 1))
	var before := int(mon.get("hp", 0))
	if before >= max_hp:
		return 0
	var amount := maxi(1, int(max_hp / 16))
	mon["hp"] = mini(max_hp, before + amount)
	var healed := int(mon["hp"]) - before
	if healed > 0:
		logs.append("%s 的剩饭回复了 %d 点 HP！" % [label, healed])
	return healed

## 贝壳之铃：造成伤害后回复 1/8 伤害量（至少 1）
static func shell_bell_heal(mon: Dictionary, label: String, damage: int, logs: Array[String]) -> int:
	if damage <= 0 or bool(mon.get("fainted", false)) or mon_item(mon) != "SHELL_BELL":
		return 0
	var max_hp := int(mon.get("max_hp", 1))
	var before := int(mon.get("hp", 0))
	if before >= max_hp:
		return 0
	var amount := maxi(1, int(damage / 8))
	mon["hp"] = mini(max_hp, before + amount)
	var healed := int(mon["hp"]) - before
	if healed > 0:
		logs.append("  %s 的贝壳之铃回复了 %d 点 HP！" % [label, healed])
	return healed

## 速度修正：力量护腕携带者速度减半（pokeemerald GetBattlerSpeed 顺序：能力等级 → 力量护腕 → 麻痹）
static func speed_percent(mon: Dictionary) -> int:
	if mon_item(mon) == "MACHO_BRACE":
		return 50
	return 100

## 经验倍率：幸运蛋 ×1.5（150 = ×1.5）
static func exp_percent(mon: Dictionary) -> int:
	if mon_item(mon) == "LUCKY_EGG":
		return 150
	return 100

## 苹野果：携带者招式 PP 归零时回复 10 点并消耗
static func on_pp_depleted(mon: Dictionary, label: String, move_key: String, logs: Array[String]) -> int:
	if bool(mon.get("fainted", false)) or mon_item(mon) != "LEPPA_BERRY":
		return 0
	var pp_v = mon.get("pp", null)
	if not (pp_v is Dictionary):
		return 0
	var pp: Dictionary = pp_v as Dictionary
	if str(move_key) == "" or int(pp.get(move_key, -1)) != 0:
		return 0
	_consume(mon, label, "LEPPA_BERRY", logs)
	var max_pp_v = mon.get("max_pp", null)
	var max_pp := 0
	if max_pp_v is Dictionary:
		max_pp = int((max_pp_v as Dictionary).get(move_key, 0))
	var restored := 10
	if max_pp > 0:
		restored = mini(10, max_pp)
	pp[move_key] = restored
	logs.append("  %s 的苹野果回复了 %s 的 PP！" % [label, move_key])
	return restored

## 战斗可用道具目录（回复 / 状态 / 复活 / PP / X 强化 / 防御护符 / 要害强化）
static func battle_usable_items() -> Array[String]:
	var out: Array[String] = []
	for iid in UI_ITEMS:
		var k := battle_kind(str(iid))
		if k == "medicine" or k == "stat" or k == "pp":
			out.append(str(iid))
	return out

static func _item_fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "used": false}

static func _heal_value(spec, max_hp: int) -> int:
	if spec is String:
		if spec == "full":
			return max_hp
		if spec == "half":
			return maxi(1, int(max_hp / 2))
		return 0
	if spec is int or spec is float:
		return maxi(0, int(spec))
	return 0

static func _cure_matches(mon: Dictionary, spec, apply: bool) -> int:
	var status := str(mon.get("status", "none"))
	var vol_v = mon.get("volatile", null)
	var vol: Dictionary = vol_v as Dictionary if vol_v is Dictionary else {}
	var confused := int(vol.get("confused", 0)) > 0
	var cured := 0
	var clear_status := false
	var clear_confusion := false
	if spec is String and str(spec) == "all":
		if status != "none":
			cured += 1
			clear_status = true
		if confused:
			cured += 1
			clear_confusion = true
	elif spec is Array:
		for s_v in (spec as Array):
			var st := str(s_v).to_lower()
			if st == "confusion":
				if confused:
					cured += 1
					clear_confusion = true
			elif st == "poison":
				if status == "poison":
					cured += 1
					clear_status = true
			elif status == st:
				cured += 1
				clear_status = true
	if apply:
		if clear_status:
			mon["status"] = "none"
			mon["status_turns"] = 0
			vol["toxic"] = false
			vol["toxic_counter"] = 0
		if clear_confusion:
			vol["confused"] = 0
	return cured

## 在宝可梦状态字典上使用战斗道具（回复药 / 状态药 / 复活 / PP 回复 / X 强化 / 防御护符 / 要害强化）
static func use_battle_item(mon: Dictionary, label: String, item: String, logs: Array[String], opts: Dictionary = {}) -> Dictionary:
	var norm := normalize_item(item)
	if norm == "NONE":
		return _item_fail("未选择道具")
	var kind := battle_kind(norm)
	if kind != "medicine" and kind != "stat" and kind != "pp":
		if kind == "ball":
			return _item_fail("精灵球只能用于野生宝可梦")
		if kind == "escape":
			return _item_fail("训练家对战中无法使用")
		return _item_fail("该道具不能在对战中使用")
	var eff := item_effect(norm)
	var fainted := bool(mon.get("fainted", false))
	var is_revive := bool(eff.get("revive", false))
	if fainted and not is_revive:
		return _item_fail("目标已经倒下")
	if not fainted and is_revive and kind == "medicine":
		return _item_fail("目标并未倒下")
	var vol_v = mon.get("volatile", null)
	var vol: Dictionary = vol_v as Dictionary if vol_v is Dictionary else {}
	if kind == "medicine":
		var max_hp := maxi(1, int(mon.get("max_hp", 1)))
		var status_spec = eff.get("status_cure", null)
		var cure_n := 0
		if status_spec != null:
			cure_n = _cure_matches(mon, status_spec, false)
		if is_revive:
			logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
			var hp_new := clampi(_heal_value(eff.get("heal", "half"), max_hp), 1, max_hp)
			mon["hp"] = hp_new
			mon["fainted"] = false
			mon["status"] = "none"
			mon["status_turns"] = 0
			vol["toxic"] = false
			vol["toxic_counter"] = 0
			vol["confused"] = 0
			logs.append("  %s 恢复了精神，回复了 %d 点 HP！" % [label, hp_new])
			return {"ok": true, "reason": "", "used": true}
		var has_heal := eff.has("heal")
		var hp_now := int(mon.get("hp", 0))
		var heal_amt := 0
		if has_heal and hp_now < max_hp:
			heal_amt = mini(max_hp - hp_now, _heal_value(eff.get("heal", 0), max_hp))
		if heal_amt <= 0 and cure_n <= 0:
			if has_heal and hp_now >= max_hp:
				return _item_fail("HP 已经满了")
			return _item_fail("没有可解除的状态" if status_spec != null else "没有回复对象")
		logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
		if cure_n > 0 and status_spec != null:
			_cure_matches(mon, status_spec, true)
			logs.append("  %s 的状态恢复了！" % label)
		if heal_amt > 0:
			mon["hp"] = hp_now + heal_amt
			logs.append("  %s 回复了 %d 点 HP！" % [label, heal_amt])
		return {"ok": true, "reason": "", "used": true}
	if kind == "stat":
		var x_stat := str(eff.get("x_stat", ""))
		if x_stat != "":
			var stages_v = mon.get("stages", null)
			if not (stages_v is Dictionary):
				return _item_fail("无法提高能力")
			if int((stages_v as Dictionary).get(x_stat, 0)) >= 6:
				return _item_fail("能力已经无法再提高")
			logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
			_boost_stage(mon, x_stat, 1, label, logs)
			return {"ok": true, "reason": "", "used": true}
		if bool(eff.get("guard_spec", false)):
			if int(vol.get("guard_spec", 0)) > 0:
				return _item_fail("防御护符已经生效")
			logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
			vol["guard_spec"] = 5
			logs.append("  %s 的能力在 5 回合内不会降低！" % label)
			return {"ok": true, "reason": "", "used": true}
		if bool(eff.get("dire_hit", false)):
			if bool(vol.get("focus_energy", false)):
				return _item_fail("已经处于聚气状态")
			logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
			vol["focus_energy"] = true
			logs.append("  %s 进入了聚气状态！" % label)
			return {"ok": true, "reason": "", "used": true}
		return _item_fail("该道具没有可用效果")
	if kind == "pp":
		var pp_eff: Dictionary = eff.get("pp", {}) as Dictionary
		if pp_eff.is_empty():
			return _item_fail("该道具没有 PP 回复效果")
		var pp_v2 = mon.get("pp", null)
		if not (pp_v2 is Dictionary):
			return _item_fail("没有可回复的招式")
		var pp: Dictionary = pp_v2 as Dictionary
		var moves_v = mon.get("moves", [])
		if not (moves_v is Array) or (moves_v as Array).is_empty():
			return _item_fail("没有可回复的招式")
		var max_pp_v = mon.get("max_pp", null)
		var max_pp_map: Dictionary = max_pp_v as Dictionary if max_pp_v is Dictionary else {}
		var one := bool(pp_eff.get("one", false))
		var amount = pp_eff.get("amount", 10)
		var targets: Array[String] = []
		if one:
			var want := str(opts.get("move", "")).strip_edges().to_upper()
			if want != "":
				if not (moves_v as Array).has(want) or not pp.has(want):
					return _item_fail("没有掌握该招式")
				var cur_w := int(pp.get(want, 0))
				var mx_w := int(max_pp_map.get(want, cur_w))
				if cur_w >= mx_w:
					return _item_fail("该招式的 PP 已经是满的")
				targets.append(want)
			else:
				for m_v in (moves_v as Array):
					var mk := str(m_v)
					var cur_m := int(pp.get(mk, 0))
					var mx_m := int(max_pp_map.get(mk, cur_m))
					if cur_m < mx_m:
						targets.append(mk)
						break
				if targets.is_empty():
					return _item_fail("招式的 PP 已经是满的")
		else:
			for m_v2 in (moves_v as Array):
				var mk2 := str(m_v2)
				var cur_m2 := int(pp.get(mk2, 0))
				var mx_m2 := int(max_pp_map.get(mk2, cur_m2))
				if cur_m2 < mx_m2:
					targets.append(mk2)
			if targets.is_empty():
				return _item_fail("招式的 PP 已经是满的")
		logs.append("%s 使用了 %s！" % [label, item_cn(norm)])
		for mk3 in targets:
			var cur3 := int(pp.get(mk3, 0))
			var mx3 := int(max_pp_map.get(mk3, cur3))
			var add3 := mx3 - cur3
			if not (amount is String):
				add3 = mini(add3, maxi(1, int(amount)))
			pp[mk3] = cur3 + add3
			logs.append("  %s 的 %s 回复了 %d 点 PP！" % [label, mk3, add3])
		return {"ok": true, "reason": "", "used": true}
	return _item_fail("该道具不能在对战中使用")

## 只检查能否使用（不改动状态）
static func can_use_battle_item(mon: Dictionary, item: String, opts: Dictionary = {}) -> Dictionary:
	var probe: Dictionary = mon.duplicate(true)
	var test_logs: Array[String] = []
	var r := use_battle_item(probe, str(mon.get("name", "?")), item, test_logs, opts)
	return {"ok": bool(r.get("ok", false)), "reason": str(r.get("reason", ""))}

## 场地使用：努力值药剂（+10 单项上限 100 / 合计 510）与降努力值树果（-10）
const EV_STAT_CN := {
	"hp": "HP", "attack": "攻击", "defense": "防御", "sp_attack": "特攻", "sp_defense": "特防", "speed": "速度",
}

static func apply_ev_item(evs: Dictionary, item: String) -> Dictionary:
	var norm := normalize_item(item)
	var eff := item_effect(norm)
	var ev_v = eff.get("ev", null)
	if not (ev_v is Dictionary) or (ev_v as Dictionary).is_empty():
		return {"ok": false, "reason": "该道具不调整努力值"}
	var ev_d: Dictionary = ev_v as Dictionary
	var stat := str(ev_d.get("stat", ""))
	var delta := int(ev_d.get("delta", 0))
	if stat == "" or not EV_STAT_CN.has(stat):
		return {"ok": false, "reason": "该道具不调整努力值"}
	var cur := int(evs.get(stat, 0))
	var total := 0
	for k_v in evs.keys():
		total += int(evs.get(k_v, 0))
	if delta > 0:
		if cur >= 100:
			return {"ok": false, "reason": "%s努力值已达到单项上限 100" % str(EV_STAT_CN.get(stat, stat))}
		if total >= 510:
			return {"ok": false, "reason": "努力值合计已达到上限 510"}
		var add := mini(delta, 100 - cur)
		add = mini(add, 510 - total)
		evs[stat] = cur + add
		return {"ok": true, "reason": "", "stat": stat, "delta": add, "value": cur + add, "total": total + add}
	if cur <= 0:
		return {"ok": false, "reason": "%s努力值已经为 0" % str(EV_STAT_CN.get(stat, stat))}
	var sub := maxi(1, -delta)
	var nxt := maxi(0, cur - sub)
	evs[stat] = nxt
	return {"ok": true, "reason": "", "stat": stat, "delta": nxt - cur, "value": nxt, "total": total + (nxt - cur)}

## 场地使用：PP 提升剂 / PP 极限提升剂。返回新的上限 PP 与提升次数（0–3）
static func apply_pp_up(item: String, base_pp: int, pp_ups: int) -> Dictionary:
	var norm := normalize_item(item)
	if norm != "PP_UP" and norm != "PP_MAX":
		return {"ok": false, "reason": "该道具不提升 PP 上限"}
	var cur := clampi(pp_ups, 0, 3)
	if cur >= 3:
		return {"ok": false, "reason": "该招式的 PP 已达到上限"}
	var nxt := 3 if norm == "PP_MAX" else cur + 1
	var new_max := base_pp + int(base_pp * 20 * nxt / 100)
	return {"ok": true, "reason": "", "pp_ups": nxt, "max_pp": new_max, "base_pp": base_pp}

## 场地使用：神奇糖果（等级 +1 并重算能力值）
static func apply_rare_candy(rec: Dictionary, level: int, nature: String, ivs: Dictionary, evs: Dictionary) -> Dictionary:
	var lv := clampi(level, 1, 100)
	if lv >= 100:
		return {"ok": false, "reason": "已经是 Lv100，无法再提升"}
	var nxt := lv + 1
	var stats := BreedingCalc.calc_stats(rec, nxt, nature, ivs, evs)
	return {"ok": true, "reason": "", "level": nxt, "stats": stats}

## 进化石：返回可进化的目标物种键（无则空串）
static func evolution_stone_target(rec: Dictionary, item: String) -> String:
	var norm := normalize_item(item)
	if field_kind(norm) != "evolution_stone":
		return ""
	var evs_v = rec.get("evolutions", [])
	if not (evs_v is Array):
		return ""
	for ev_v in (evs_v as Array):
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		if str(ev.get("method", "")) == "item" and str(ev.get("item", "")).to_upper() == norm:
			return str(ev.get("target", ""))
	return ""

## TM / HM：返回招式键与能否学习（读取物种的 tmhm 表）
static func tm_teach_info(rec: Dictionary, item: String) -> Dictionary:
	var norm := normalize_item(item)
	var mv := tm_move(norm)
	if mv == "":
		return {"ok": false, "reason": "该道具不是招式学习器 / 秘传学习器", "move": ""}
	var tmhm_v = rec.get("tmhm", [])
	var known := false
	if tmhm_v is Array:
		known = (tmhm_v as Array).has(mv)
	if not known:
		return {"ok": false, "reason": "该宝可梦无法学习 %s" % mv, "move": mv}
	return {"ok": true, "reason": "", "move": mv}

static func repel_steps(item: String) -> int:
	match normalize_item(item):
		"REPEL":
			return 100
		"SUPER_REPEL":
			return 200
		"MAX_REPEL":
			return 250
	return 0

## 圣灰：让队伍字典数组中所有倒下的宝可梦满血复活，返回复活数量
static func apply_sacred_ash(party: Array) -> int:
	var cnt := 0
	for mon_v in party:
		if not (mon_v is Dictionary):
			continue
		var mon: Dictionary = mon_v as Dictionary
		if not bool(mon.get("fainted", false)):
			continue
		mon["fainted"] = false
		mon["hp"] = maxi(1, int(mon.get("max_hp", 1)))
		mon["status"] = "none"
		mon["status_turns"] = 0
		var vol_v = mon.get("volatile", null)
		if vol_v is Dictionary:
			var_vol_mut(vol_v as Dictionary)
		cnt += 1
	return cnt

static func var_vol_mut(vol: Dictionary) -> void:
	vol["toxic"] = false
	vol["toxic_counter"] = 0
	vol["confused"] = 0

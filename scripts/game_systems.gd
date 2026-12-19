extends RefCounted

const BattleSimScript = preload("res://scripts/battle_sim.gd")
const BattleSim2Script = preload("res://scripts/battle_sim2.gd")
const SaveBinaryScript = preload("res://scripts/save_binary.gd")

## 绿宝石系统层（GameSystems）：与场景无关的纯逻辑状态与规则
## 覆盖：PC 电脑 / 14 箱存储、时钟、树果种植生长、孵蛋与培育屋、方块制作与喂养、
##       选美大赛、闪光判定、NPC 交换 / 联机交换、存档混合、野生特区(Safari Zone)、
##       S.S. Tidal 航线与小岛船票、密语(神秘礼物码)、开拓区 BP / 对战帐篷 / 解密小屋状态、
##       存档读写辅助。主世界与脚本解释器共用同一份 state 字典（可 JSON 序列化）。

const TOTAL_BOXES := 14
const BOX_SIZE := 30
const PARTY_MAX := 6
const POKEBLOCK_CAP := 40
const SAFARI_STEPS := 500
const SAFARI_BALLS := 30
const SHINY_ODDS := 8
const SS_TIDAL_MAX_STEPS := 205
const FLAVOR_KEYS: Array = ["spicy", "dry", "sweet", "bitter", "sour"]
const CONTEST_CATS: Array = ["cool", "beauty", "cute", "smart", "tough"]
const FLAVOR_TO_CAT: Dictionary = {
    "spicy": "cool", "dry": "beauty", "sweet": "cute", "bitter": "smart", "sour": "tough",
}
const CONTEST_RANK_NAMES: Array = ["NORMAL", "SUPER", "HYPER", "MASTER"]
const CONTEST_ARTIST_MIN_SCORE := 80  # 原版 GiveMonArtistRibbon: Master 夺冠且总分 >= 800（原版计分），本作简化计分折算为 80
const POKEBLOCK_COLORS: Array = [
    "NONE", "RED", "BLUE", "PINK", "GREEN", "YELLOW", "PURPLE", "INDIGO", "BROWN",
    "LIGHT_BLUE", "OLIVE", "GRAY", "BLACK", "WHITE", "GOLD",
]
const POKEBLOCK_COLOR_NAMES: Array = [
    "NONE", "Red", "Blue", "Pink", "Green", "Yellow", "Purple", "Indigo", "Brown",
    "Light Blue", "Olive", "Gray", "Black", "White", "Gold",
]

# 原版 sIngameTrades[]（src/data/trade.h）
const INGAME_TRADES: Array = [
    {
        "index": 0, "id": "SEEDOT", "requested": "RALTS", "species": "SEEDOT", "nickname": "DOTS",
        "ivs": [5, 4, 5, 4, 4, 4], "ot_id": 38726, "personality": 0x84, "item": "CHESTO_BERRY",
        "ot_name": "KOBE", "ot_gender": "MALE", "conditions": [30, 5, 5, 5, 5], "sheen": 10,
    },
    {
        "index": 1, "id": "PLUSLE", "requested": "VOLBEAT", "species": "PLUSLE", "nickname": "PLUSES",
        "ivs": [4, 4, 4, 5, 5, 4], "ot_id": 73996, "personality": 0x6F, "item": "WOOD_MAIL",
        "ot_name": "ROMAN", "ot_gender": "MALE", "conditions": [5, 5, 30, 5, 5], "sheen": 10,
    },
    {
        "index": 2, "id": "HORSEA", "requested": "BAGON", "species": "HORSEA", "nickname": "SEASOR",
        "ivs": [5, 4, 4, 4, 5, 4], "ot_id": 46285, "personality": 0x7F, "item": "WAVE_MAIL",
        "ot_name": "SKYLAR", "ot_gender": "MALE", "conditions": [5, 5, 5, 5, 30], "sheen": 10,
    },
    {
        "index": 3, "id": "MEOWTH", "requested": "SKITTY", "species": "MEOWTH", "nickname": "MEOWOW",
        "ivs": [4, 5, 4, 5, 4, 4], "ot_id": 91481, "personality": 0x8B, "item": "RETRO_MAIL",
        "ot_name": "ISIS", "ot_gender": "FEMALE", "conditions": [5, 5, 5, 30, 5], "sheen": 10,
    },
]

# 小岛船票（FLAG_ENABLE_SHIP_* 与到达地图/港口锚点，对应 LilycoveCity_Harbor 脚本）
const ISLAND_TICKETS: Dictionary = {
    "EON_TICKET": {
        "name": "EON TICKET", "dest_map": "SouthernIsland_Exterior", "x": 13, "y": 22,
        "enable_flag": "FLAG_ENABLE_SHIP_SOUTHERN_ISLAND", "shown_flag": "FLAG_SHOWN_EON_TICKET",
        "label": "SOUTHERN ISLAND",
    },
    "AURORA_TICKET": {
        "name": "AURORA TICKET", "dest_map": "BirthIsland_Harbor", "x": 8, "y": 4,
        "enable_flag": "FLAG_ENABLE_SHIP_BIRTH_ISLAND", "shown_flag": "FLAG_SHOWN_AURORA_TICKET",
        "label": "BIRTH ISLAND",
    },
    "OLD_SEA_MAP": {
        "name": "OLD SEA MAP", "dest_map": "FarawayIsland_Entrance", "x": 13, "y": 38,
        "enable_flag": "FLAG_ENABLE_SHIP_FARAWAY_ISLAND", "shown_flag": "FLAG_SHOWN_OLD_SEA_MAP",
        "label": "FARAWAY ISLAND",
    },
    "MYSTIC_TICKET": {
        "name": "MYSTIC TICKET", "dest_map": "NavelRock_Harbor", "x": 8, "y": 4,
        "enable_flag": "FLAG_ENABLE_SHIP_NAVEL_ROCK", "shown_flag": "FLAG_SHOWN_MYSTIC_TICKET",
        "label": "NAVEL ROCK",
    },
}

# 密语码 -> 神秘礼物（神秘礼物/活动船票；输入后给道具 + 开启对应航线）
const MYSTERY_CODES: Dictionary = {
    "AURORA": {"item": "AURORA_TICKET", "flag": "FLAG_ENABLE_SHIP_BIRTH_ISLAND", "text": "AURORA TICKET"},
    "MYSTIC": {"item": "MYSTIC_TICKET", "flag": "FLAG_ENABLE_SHIP_NAVEL_ROCK", "text": "MYSTIC TICKET"},
    "OLDSEA": {"item": "OLD_SEA_MAP", "flag": "FLAG_ENABLE_SHIP_FARAWAY_ISLAND", "text": "OLD SEA MAP"},
    "EON": {"item": "EON_TICKET", "flag": "FLAG_ENABLE_SHIP_SOUTHERN_ISLAND", "text": "EON TICKET"},
    "POKEBLOCK": {"item": "POKEBLOCK_CASE", "flag": "", "text": "POKéBLOCK CASE"},
    "WONDER": {"item": "ENIGMA_BERRY", "flag": "", "text": "ENIGMA BERRY"},
}

const FRONTIER_SYMBOLS: Dictionary = {
    "tower": {"silver": 35, "gold": 70, "silver_flag": "FLAG_SYS_TOWER_SILVER", "gold_flag": "FLAG_SYS_TOWER_GOLD"},
    "dome": {"silver": 5, "gold": 10, "silver_flag": "FLAG_SYS_DOME_SILVER", "gold_flag": "FLAG_SYS_DOME_GOLD"},
    "palace": {"silver": 21, "gold": 42, "silver_flag": "FLAG_SYS_PALACE_SILVER", "gold_flag": "FLAG_SYS_PALACE_GOLD"},
    "arena": {"silver": 28, "gold": 56, "silver_flag": "FLAG_SYS_ARENA_SILVER", "gold_flag": "FLAG_SYS_ARENA_GOLD"},
    "factory": {"silver": 21, "gold": 42, "silver_flag": "FLAG_SYS_FACTORY_SILVER", "gold_flag": "FLAG_SYS_FACTORY_GOLD"},
    "pike": {"silver": 28, "gold": 140, "silver_flag": "FLAG_SYS_PIKE_SILVER", "gold_flag": "FLAG_SYS_PIKE_GOLD"},
    "pyramid": {"silver": 21, "gold": 42, "silver_flag": "FLAG_SYS_PYRAMID_SILVER", "gold_flag": "FLAG_SYS_PYRAMID_GOLD"},
}


# ---------------------------------------------------------------------------
# 状态初始化 / 规范化
# ---------------------------------------------------------------------------

static func default_state() -> Dictionary:
    var boxes: Array = []
    for i in range(TOTAL_BOXES):
        var slots: Array = []
        for _j in range(BOX_SIZE):
            slots.append(null)
        boxes.append({"name": "BOX %d" % (i + 1), "slots": slots})
    return {
        "version": 1,
        "clock": {"hour": 10, "minute": 0, "day": 0, "acc": 0.0, "set": false},
        "play_time": {"hours": 0, "minutes": 0, "seconds": 0, "vblanks": 0, "maxed": false},
        "pokedex": {"seen": {}, "owned": {}},
        "pc": {"boxes": boxes, "current_box": 0},
        "safari": {"active": false, "steps": 0, "balls": 0, "caught": 0, "pokeblock_uses": 0, "slot": ""},
        "daycare": {"mons": [], "steps": 0, "egg_ready": false, "egg_species": ""},
        "berries": {"plots": {}},
        "pokeblocks": [],
        "secret_base": {"id": "", "map": "", "owner": "", "decorations": [], "other_bases": [], "registry": []},
        "frontier": {"bp": 0, "symbols": {}, "streaks": {}},
        "tent": {"wins": {}, "prizes": []},
        "records": {
            "contests_won": 0, "contest_by_cat": {"cool": 0, "beauty": 0, "cute": 0, "smart": 0, "tough": 0},
            "paintings": {}, "trades": 0, "link_trades": 0, "mixes": 0,
            "link_wins": 0, "link_losses": 0, "link_battles": 0, "berries_picked": 0, "pokeblocks_made": 0, "steps": 0,
        },
        "mystery": {"redeemed": [], "events": []},
        "trick_house": {"level": 0, "completed": 0, "reward_ready": false, "rewards": []},
        "ferry": {"cruise": false, "state": 0, "steps": 0, "destination": ""},
        "last_contest": {},
        "trade_log": [],
        "shiny_rolls": [],
        "ecard": {"scanned": [], "visiting": "", "battles": 0, "wins": 0, "turns": 0},
        "hall_of_fame": [],
    }


## 把（可能来自 JSON 的）状态与默认值合并，保证所有键存在。
static func normalize_state(raw) -> Dictionary:
    var base := default_state()
    if not (raw is Dictionary):
        return base
    var src := raw as Dictionary
    for k in base.keys():
        if not src.has(k):
            continue
        var dv = base[k]
        var sv = src[k]
        if dv is Dictionary and sv is Dictionary:
            for k2 in (dv as Dictionary).keys():
                if not (sv as Dictionary).has(k2):
                    (sv as Dictionary)[k2] = (dv as Dictionary)[k2]
            base[k] = sv
        else:
            base[k] = sv
    var pc: Dictionary = base["pc"] as Dictionary
    var boxes = pc.get("boxes", [])
    if not (boxes is Array) or (boxes as Array).size() != TOTAL_BOXES:
        boxes = (base["pc"] as Dictionary).get("boxes", [])
        pc["boxes"] = boxes
    for b in (boxes as Array):
        if not (b is Dictionary):
            continue
        var slots = (b as Dictionary).get("slots", [])
        while slots is Array and (slots as Array).size() < BOX_SIZE:
            (slots as Array).append(null)
    return base


static func _copy(d: Dictionary) -> Dictionary:
    return d.duplicate(true)


static func _bool_flag(flags: Dictionary, key: String) -> bool:
    return flags.has(key) and bool(flags[key])


# ---------------------------------------------------------------------------
# 时钟 / 时间（原版 RTC：1 现实秒 = 1 游戏秒，1 现实分钟 = 1 游戏分钟）
# ---------------------------------------------------------------------------

static func clock_set(gs: Dictionary, hour: int, minute: int = 0, day: int = 0) -> Dictionary:
    var c: Dictionary = gs["clock"] as Dictionary
    c["hour"] = posmod(hour, 24)
    c["minute"] = posmod(minute, 60)
    c["day"] = maxi(0, day)
    c["acc"] = 0.0
    c["set"] = true
    return clock_time(gs)


static func clock_advance_minutes(gs: Dictionary, minutes: int) -> Dictionary:
    var c: Dictionary = gs["clock"] as Dictionary
    var total := int(c.get("day", 0)) * 1440 + int(c.get("hour", 0)) * 60 + int(c.get("minute", 0)) + minutes
    if total < 0:
        total = 0
    c["day"] = int(total / 1440)
    total = total % 1440
    c["hour"] = int(total / 60)
    c["minute"] = total % 60
    return clock_time(gs)


static func clock_tick(gs: Dictionary, real_seconds: float) -> Dictionary:
    var c: Dictionary = gs["clock"] as Dictionary
    var acc := float(c.get("acc", 0.0)) + real_seconds
    var advanced := int(acc / 60.0)
    c["acc"] = acc - float(advanced) * 60.0
    if advanced > 0:
        clock_advance_minutes(gs, advanced)
    return clock_time(gs)


static func clock_time(gs: Dictionary) -> Dictionary:
    var c: Dictionary = gs["clock"] as Dictionary
    var hour := int(c.get("hour", 0))
    var minute := int(c.get("minute", 0))
    var period := "night"
    if hour >= 6 and hour < 12:
        period = "morning"
    elif hour >= 12 and hour < 18:
        period = "day"
    return {
        "hour": hour, "minute": minute, "day": int(c.get("day", 0)),
        "period": period, "is_night": period == "night", "set": bool(c.get("set", false)),
        "total_minutes": int(c.get("day", 0)) * 1440 + hour * 60 + minute,
    }


static func clock_text(gs: Dictionary) -> String:
    var t := clock_time(gs)
    return "%02d:%02d" % [int(t["hour"]), int(t["minute"])]

# ---------------------------------------------------------------------------
# 玩家训练家 ID / 游戏时间 / 训练家奖金（pokeemerald src/new_game.c / main.c / random.c /
#   src/play_time.c / src/battle_script_commands.c::GetTrainerMoneyToGive）
# ---------------------------------------------------------------------------

## 原版 ISO_RANDOMIZE1：32 位无符号 LCG，Random() 每次推进一次并返回高 16 位。
static func lcg_random16(state: int) -> Dictionary:
    var next_state := (1103515245 * state + 24691) & 0xFFFFFFFF
    return {"state": next_state, "value": (next_state >> 16) & 0xFFFF}


## 原版 SeedRngAndSetTrainerId + InitPlayerTrainerId：
##   低 16 位 = REG_TM1CNT_L（计时器低位值，由调用方给出）
##   SeedRng(low) → Random()（LCG 推进一步取高 16 位）作为高 16 位
##   playerTrainerId = (high << 16) | low（小端 4 字节存盘；训练家卡只显示低 16 位）
static func generate_trainer_id(low_seed: int) -> Dictionary:
    var low := low_seed & 0xFFFF
    var r := lcg_random16(low)
    var high := int(r["value"]) & 0xFFFF
    var full := ((high << 16) | low) & 0xFFFFFFFF
    return {
        "low": low, "high": high, "full": full,
        "rng_state": int(r["state"]), "rng_next": int(r["state"]) & 0xFFFFFFFF,
    }


## 原版 PlayTimeCounter_Update：每 60 帧（1 秒）递增，60 秒→分，60 分→时；>999 时封顶 999:59:59。
static func play_time_tick(gs: Dictionary, frames: int = 1) -> Dictionary:
    if gs.is_empty():
        return {"hours": 0, "minutes": 0, "seconds": 0, "vblanks": 0, "maxed": false}
    var pt = gs.get("play_time", null)
    if not (pt is Dictionary):
        pt = {"hours": 0, "minutes": 0, "seconds": 0, "vblanks": 0, "maxed": false}
        gs["play_time"] = pt
    var p: Dictionary = pt as Dictionary
    if bool(p.get("maxed", false)):
        return p
    var vb := int(p.get("vblanks", 0)) + frames
    while vb >= 60:
        vb -= 60
        var sec := int(p.get("seconds", 0)) + 1
        if sec >= 60:
            sec = 0
            var mn := int(p.get("minutes", 0)) + 1
            if mn >= 60:
                mn = 0
                var hr := int(p.get("hours", 0)) + 1
                if hr > 999:
                    p["hours"] = 999
                    p["minutes"] = 59
                    p["seconds"] = 59
                    p["vblanks"] = 59
                    p["maxed"] = true
                    gs["play_time"] = p
                    return p
                p["hours"] = hr
            p["minutes"] = mn
        p["seconds"] = sec
    p["vblanks"] = vb
    gs["play_time"] = p
    return p


static func play_time_values(gs: Dictionary) -> Dictionary:
    var p: Dictionary = {}
    if gs.has("play_time") and gs["play_time"] is Dictionary:
        p = gs["play_time"] as Dictionary
    return {
        "hours": clampi(int(p.get("hours", 0)), 0, 999),
        "minutes": clampi(int(p.get("minutes", 0)), 0, 59),
        "seconds": clampi(int(p.get("seconds", 0)), 0, 59),
    }


static func play_time_text(gs: Dictionary) -> String:
    var v := play_time_values(gs)
    return "%d:%02d" % [int(v["hours"]), int(v["minutes"])]


## 原版 gTrainerMoneyTable（src/battle_main.c）：未列出的职业使用末尾默认倍率 5。
const TRAINER_CLASS_MONEY: Dictionary = {
    "TEAM_AQUA": 5, "AQUA_ADMIN": 10, "AQUA_LEADER": 20, "AROMA_LADY": 10, "RUIN_MANIAC": 15,
    "INTERVIEWER": 12, "TUBER_F": 1, "TUBER_M": 1, "SIS_AND_BRO": 3, "COOLTRAINER": 12,
    "HEX_MANIAC": 6, "LADY": 50, "BEAUTY": 20, "RICH_BOY": 50, "POKEMANIAC": 15,
    "SWIMMER_M": 2, "BLACK_BELT": 8, "GUITARIST": 8, "KINDLER": 8, "CAMPER": 4,
    "OLD_COUPLE": 10, "BUG_MANIAC": 15, "PSYCHIC": 6, "GENTLEMAN": 20, "ELITE_FOUR": 25,
    "LEADER": 25, "SCHOOL_KID": 5, "SR_AND_JR": 4, "POKEFAN": 20, "EXPERT": 10,
    "YOUNGSTER": 4, "CHAMPION": 50, "FISHERMAN": 10, "TRIATHLETE": 10, "DRAGON_TAMER": 12,
    "BIRD_KEEPER": 8, "NINJA_BOY": 3, "BATTLE_GIRL": 6, "PARASOL_LADY": 10, "SWIMMER_F": 2,
    "PICNICKER": 4, "TWINS": 3, "SAILOR": 8, "COLLECTOR": 15, "RIVAL": 15,
    "PKMN_BREEDER": 10, "PKMN_RANGER": 12, "TEAM_MAGMA": 5, "MAGMA_ADMIN": 10, "MAGMA_LEADER": 20,
    "LASS": 4, "BUG_CATCHER": 4, "HIKER": 10, "YOUNG_COUPLE": 8, "WINSTRATE": 10,
}

static func trainer_class_money_multiplier(cls_raw: String) -> int:
    var cls := cls_raw.strip_edges().to_upper()
    if cls.begins_with("TRAINER_CLASS_"):
        cls = cls.substr(14)
    return int(TRAINER_CLASS_MONEY.get(cls, 5))


static func party_has_amulet_coin(party: Array) -> bool:
    for m_v in party:
        if not (m_v is Dictionary):
            continue
        var it := str((m_v as Dictionary).get("item", "")).strip_edges().to_upper()
        it = it.replace("ITEM_", "")
        if it == "AMULET_COIN":
            return true
    return false


## 原版 GetTrainerMoneyToGive + Cmd_getmoneyreward：
##   two_opponents：两名训练家分别计算后相加（每名 4*lastMonLevel*multiplier*classValue）
##   double_battle：4*lastMonLevel*multiplier*2*classValue
##   单打：4*lastMonLevel*multiplier*classValue
##   multiplier 默认 1；我方参战宝可梦持有护符金币（HOLD_EFFECT_DOUBLE_PRIZE）时 ×2。
static func trainer_prize_money(trainer_rec: Dictionary, opts: Dictionary = {}) -> int:
    if trainer_rec.is_empty():
        return 0
    var mult := 1
    if opts.has("money_multiplier"):
        mult = maxi(1, int(opts["money_multiplier"]))
    else:
        var party_opt = opts.get("party", [])
        if bool(opts.get("amulet_coin", false)) or (party_opt is Array and party_has_amulet_coin(party_opt as Array)):
            mult = 2
    var is_double := bool(opts.get("double_battle", trainer_rec.get("double_battle", false)))
    var is_two := bool(opts.get("two_opponents", false))
    var recs: Array = []
    if is_two and opts.get("second_trainer") is Dictionary:
        recs.append(trainer_rec)
        recs.append(opts["second_trainer"] as Dictionary)
    else:
        recs.append(trainer_rec)
    var total := 0
    for r_v in recs:
        if not (r_v is Dictionary):
            continue
        var rec := r_v as Dictionary
        var party_any = rec.get("party", [])
        var party: Array = party_any as Array if party_any is Array else []
        if party.is_empty():
            continue
        var last: Dictionary = party[party.size() - 1] as Dictionary
        var last_lv := maxi(1, int(last.get("level", 1)))
        var cls_mult := trainer_class_money_multiplier(str(rec.get("class", "")))
        var reward := 4 * last_lv * mult * cls_mult
        if is_double and not is_two:
            reward *= 2
        total += reward
    return total


static func add_money_capped(current: int, delta: int) -> int:
    return clampi(current + delta, 0, 999999)



# ---------------------------------------------------------------------------
# PC 电脑 / 箱子（14 × 30）
# ---------------------------------------------------------------------------

static func pc_boxes(gs: Dictionary) -> Array:
    return (gs["pc"] as Dictionary).get("boxes", []) as Array


static func pc_box_name(gs: Dictionary, box: int) -> String:
    var boxes := pc_boxes(gs)
    if box < 0 or box >= boxes.size():
        return ""
    return str((boxes[box] as Dictionary).get("name", "BOX %d" % (box + 1)))


static func pc_rename_box(gs: Dictionary, box: int, new_name: String) -> bool:
    var boxes := pc_boxes(gs)
    if box < 0 or box >= boxes.size() or new_name.strip_edges() == "":
        return false
    (boxes[box] as Dictionary)["name"] = new_name.strip_edges().substr(0, 12)
    return true


static func pc_slot(gs: Dictionary, box: int, slot: int):
    var boxes := pc_boxes(gs)
    if box < 0 or box >= boxes.size():
        return null
    var slots: Array = (boxes[box] as Dictionary).get("slots", []) as Array
    if slot < 0 or slot >= slots.size():
        return null
    return slots[slot]


static func pc_count(gs: Dictionary) -> int:
    var n := 0
    for b in pc_boxes(gs):
        for s in ((b as Dictionary).get("slots", []) as Array):
            if s != null:
                n += 1
    return n


static func pc_free_slots(gs: Dictionary) -> int:
    var n := 0
    for b in pc_boxes(gs):
        for s in ((b as Dictionary).get("slots", []) as Array):
            if s == null:
                n += 1
    return n


static func pc_has_free_space(gs: Dictionary) -> bool:
    return pc_free_slots(gs) > 0


## 直接向空箱位放入一只宝可梦（捕捉时队伍已满 / 测试补录）。
static func pc_add_mon(gs: Dictionary, mon: Dictionary) -> Dictionary:
    for bi in range(pc_boxes(gs).size()):
        var slots: Array = (pc_boxes(gs)[bi] as Dictionary)["slots"]
        for si in range(slots.size()):
            if slots[si] == null:
                slots[si] = mon.duplicate(true)
                return {"ok": true, "box": bi, "slot": si, "species": str(mon.get("species", ""))}
    return {"ok": false, "error": "box_full"}


static func pc_deposit(gs: Dictionary, party: Array, party_slot: int) -> Dictionary:
    if party_slot < 0 or party_slot >= party.size():
        return {"ok": false, "error": "party_slot"}
    var mon = party[party_slot]
    if not (mon is Dictionary):
        return {"ok": false, "error": "bad_mon"}
    if party.size() <= 1:
        return {"ok": false, "error": "last_mon"}
    if bool((mon as Dictionary).get("egg", false)):
        return {"ok": false, "error": "egg"}
    for bi in range(pc_boxes(gs).size()):
        var slots: Array = (pc_boxes(gs)[bi] as Dictionary)["slots"]
        for si in range(slots.size()):
            if slots[si] == null:
                slots[si] = (mon as Dictionary).duplicate(true)
                party.remove_at(party_slot)
                return {"ok": true, "box": bi, "slot": si, "species": str((slots[si] as Dictionary).get("species", ""))}
    return {"ok": false, "error": "box_full"}


static func pc_withdraw(gs: Dictionary, party: Array, box: int, slot: int) -> Dictionary:
    if party.size() >= PARTY_MAX:
        return {"ok": false, "error": "party_full"}
    var boxes := pc_boxes(gs)
    if box < 0 or box >= boxes.size():
        return {"ok": false, "error": "box"}
    var slots: Array = (boxes[box] as Dictionary)["slots"]
    if slot < 0 or slot >= slots.size() or slots[slot] == null:
        return {"ok": false, "error": "empty"}
    var mon: Dictionary = (slots[slot] as Dictionary).duplicate(true)
    slots[slot] = null
    party.append(mon)
    return {"ok": true, "mon": mon, "species": str(mon.get("species", ""))}


static func pc_move(gs: Dictionary, from_box: int, from_slot: int, to_box: int, to_slot: int) -> bool:
    var boxes := pc_boxes(gs)
    if from_box < 0 or from_box >= boxes.size() or to_box < 0 or to_box >= boxes.size():
        return false
    var a: Array = (boxes[from_box] as Dictionary)["slots"]
    var b: Array = (boxes[to_box] as Dictionary)["slots"]
    if from_slot < 0 or from_slot >= a.size() or to_slot < 0 or to_slot >= b.size():
        return false
    if from_box == to_box and from_slot == to_slot:
        return true
    var tmp = b[to_slot]
    b[to_slot] = a[from_slot]
    a[from_slot] = tmp
    return true


static func pc_release(gs: Dictionary, box: int, slot: int) -> Dictionary:
    var boxes := pc_boxes(gs)
    if box < 0 or box >= boxes.size():
        return {"ok": false}
    var slots: Array = (boxes[box] as Dictionary)["slots"]
    if slot < 0 or slot >= slots.size() or slots[slot] == null:
        return {"ok": false}
    var mon: Dictionary = slots[slot] as Dictionary
    slots[slot] = null
    return {"ok": true, "species": str(mon.get("species", "")), "nickname": str(mon.get("nickname", ""))}


# ---------------------------------------------------------------------------
# 树果种植 / 生长 / 采摘（原版 src/berry.c）
# ---------------------------------------------------------------------------

static func berry_stage_name(stage: int) -> String:
    match stage:
        0: return "no_berry"
        1: return "planted"
        2: return "sprouted"
        3: return "taller"
        4: return "flowering"
        5: return "berries"
    return "unknown"


static func berry_plots(gs: Dictionary) -> Dictionary:
    return (gs["berries"] as Dictionary).get("plots", {}) as Dictionary


static func berry_plot_at(gs: Dictionary, site: String) -> Dictionary:
    var plots := berry_plots(gs)
    if plots.has(site) and plots[site] is Dictionary:
        return plots[site] as Dictionary
    return {}


## 每阶段持续分钟（原版 stageDuration 小时 × 60）
static func berry_stage_minutes(berry_key: String, berries_data: Dictionary) -> int:
    var rec: Dictionary = berries_data.get(berry_key, {}) as Dictionary
    var hrs := int(rec.get("stage_duration", 3))
    return maxi(1, hrs) * 60


static func berry_plant(gs: Dictionary, site: String, berry_key: String, now_minutes: int, berries_data: Dictionary) -> Dictionary:
    if site == "" or berry_key == "":
        return {"ok": false, "error": "args"}
    if not berries_data.has(berry_key):
        return {"ok": false, "error": "unknown_berry"}
    var plots := berry_plots(gs)
    if plots.has(site):
        return {"ok": false, "error": "occupied"}
    var plot := {
        "berry": berry_key, "stage": 1, "minutes_left": berry_stage_minutes(berry_key, berries_data),
        "watered": [false, false, false, false], "yield": 0, "planted_at": now_minutes,
    }
    plots[site] = plot
    return {"ok": true, "plot": plot}


static func berry_water(gs: Dictionary, site: String) -> Dictionary:
    var plot := berry_plot_at(gs, site)
    if plot.is_empty():
        return {"ok": false, "error": "empty"}
    var stage := int(plot.get("stage", 0))
    if stage < 1 or stage > 4:
        return {"ok": false, "error": "not_waterable"}
    var w: Array = plot.get("watered", []) as Array
    var idx := stage - 1
    if idx < 0 or idx >= w.size():
        return {"ok": false}
    if bool(w[idx]):
        return {"ok": false, "error": "already_watered"}
    w[idx] = true
    return {"ok": true, "stage": stage}


static func berry_watered_count(plot: Dictionary) -> int:
    var n := 0
    for v in (plot.get("watered", []) as Array):
        if bool(v):
            n += 1
    return n


## 原版 CalcBerryYieldInternal：按浇水阶段数(0..4)在 [min,max] 区间取产量
static func berry_calc_yield(max_y: int, min_y: int, water: int, rng: RandomNumberGenerator) -> int:
    if water <= 0:
        return min_y
    var span := maxi(0, max_y - min_y)
    if span <= 0:
        return min_y
    var rand_min := span * (water - 1)
    var rand_max := span * water
    var r := rng.randi_range(rand_min, rand_max)
    var extra := int(r / 4)
    if (r % 4) >= 2:
        extra += 1
    return extra + min_y


static func berry_tick(gs: Dictionary, minutes: int, berries_data: Dictionary, rng: RandomNumberGenerator = null) -> Array:
    var grown: Array = []
    if minutes <= 0:
        return grown
    var rr := rng
    if rr == null:
        rr = RandomNumberGenerator.new()
        rr.seed = 1
    var plots := berry_plots(gs)
    for site in plots.keys():
        if not (plots[site] is Dictionary):
            continue
        var plot: Dictionary = plots[site] as Dictionary
        var stage := int(plot.get("stage", 0))
        if stage <= 0 or stage >= 5:
            continue
        var left := int(plot.get("minutes_left", 0)) - minutes
        var guard := 0
        while left <= 0 and stage < 5 and guard < 16:
            guard += 1
            stage += 1
            if stage >= 5:
                var rec: Dictionary = berries_data.get(str(plot.get("berry", "")), {}) as Dictionary
                plot["yield"] = berry_calc_yield(int(rec.get("max_yield", 2)), int(rec.get("min_yield", 1)), berry_watered_count(plot), rr)
                left = 0
                break
            left += berry_stage_minutes(str(plot.get("berry", "")), berries_data)
        plot["stage"] = stage
        plot["minutes_left"] = maxi(0, left)
        if stage >= 5:
            grown.append(site)
    return grown


static func berry_pick(gs: Dictionary, site: String, rng: RandomNumberGenerator) -> Dictionary:
    var plots := berry_plots(gs)
    var plot := berry_plot_at(gs, site)
    if plot.is_empty():
        return {"ok": false, "error": "empty"}
    if int(plot.get("stage", 0)) != 5:
        return {"ok": false, "error": "not_ripe", "stage": int(plot.get("stage", 0))}
    var berry_key := str(plot.get("berry", ""))
    var cnt := int(plot.get("yield", 0))
    if cnt <= 0:
        cnt = 1
    plots.erase(site)
    var recs: Dictionary = gs["records"] as Dictionary
    recs["berries_picked"] = int(recs.get("berries_picked", 0)) + cnt
    return {"ok": true, "berry": berry_key, "count": cnt}


# ---------------------------------------------------------------------------
# 孵蛋 / 培育屋
# ---------------------------------------------------------------------------

static func egg_steps_total(mon: Dictionary, pokemon: Dictionary) -> int:
    var cycles := int(mon.get("egg_cycles", 0))
    if cycles <= 0:
        var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
        var rec: Dictionary = pokemon.get(sp, {}) as Dictionary
        cycles = int(rec.get("egg_cycles", 20))
    return maxi(1, cycles) * 255


static func prepare_egg(mon: Dictionary, pokemon: Dictionary) -> Dictionary:
    if not bool(mon.get("egg", false)):
        return mon
    if not mon.has("egg_steps"):
        mon["egg_steps"] = egg_steps_total(mon, pokemon)
    return mon


## 每走 1 步调用：蛋步数 -1（火焰之躯/熔岩铠甲 -2）。返回本步孵化的槽位数组。
static func egg_step(party: Array, pokemon: Dictionary, has_flame_body: bool = false) -> Array:
    var hatched: Array = []
    var dec := 2 if has_flame_body else 1
    for i in range(party.size()):
        var mon = party[i]
        if not (mon is Dictionary):
            continue
        var md := mon as Dictionary
        if not bool(md.get("egg", false)):
            continue
        prepare_egg(md, pokemon)
        var left := int(md.get("egg_steps", 1)) - dec
        md["egg_steps"] = maxi(0, left)
        if left <= 0:
            hatch_egg(md)
            hatched.append(i)
    return hatched


static func hatch_egg(mon: Dictionary) -> Dictionary:
    mon.erase("egg")
    mon.erase("egg_steps")
    mon.erase("egg_cycles")
    mon["level"] = 5
    mon["hatched"] = true
    if str(mon.get("nickname", "")) == "" or str(mon.get("nickname", "")).contains("蛋") or str(mon.get("nickname", "")) == "EGG":
        mon["nickname"] = str(mon.get("species", "")).capitalize()
    return mon


static func party_has_flame_body(party: Array, pokemon: Dictionary) -> bool:
    for m in party:
        if not (m is Dictionary) or bool((m as Dictionary).get("egg", false)):
            continue
        var ab := str((m as Dictionary).get("ability", "")).to_upper()
        if ab == "":
            var sp := str((m as Dictionary).get("species", "")).to_upper().replace("SPECIES_", "")
            var abs: Array = ((pokemon.get(sp, {}) as Dictionary).get("abilities", []) as Array) if pokemon.get(sp, {}) is Dictionary else []
            if abs.size() > 0:
                ab = str(abs[0]).to_upper()
        if ab == "MAGMA ARMOR" or ab == "FLAME BODY":
            return true
    return false


static func daycare_state(gs: Dictionary) -> int:
    var d: Dictionary = gs["daycare"] as Dictionary
    var mons: Array = d.get("mons", []) as Array
    if bool(d.get("egg_ready", false)):
        return 1  # DAYCARE_EGG_WAITING
    if mons.size() >= 2:
        return 3  # DAYCARE_TWO_MONS
    if mons.size() == 1:
        return 2  # DAYCARE_ONE_MON
    return 0


static func daycare_deposit(gs: Dictionary, mon: Dictionary) -> Dictionary:
    var d: Dictionary = gs["daycare"] as Dictionary
    var mons: Array = d["mons"] as Array
    if mons.size() >= 2:
        return {"ok": false, "error": "full"}
    if bool(mon.get("egg", false)):
        return {"ok": false, "error": "egg"}
    mons.append(mon.duplicate(true))
    return {"ok": true, "count": mons.size()}


static func daycare_withdraw(gs: Dictionary, idx: int) -> Dictionary:
    var d: Dictionary = gs["daycare"] as Dictionary
    var mons: Array = d["mons"] as Array
    if idx < 0 or idx >= mons.size():
        return {"ok": false}
    var mon: Dictionary = (mons[idx] as Dictionary).duplicate(true)
    mons.remove_at(idx)
    if mons.size() < 2:
        d["egg_ready"] = false
    var cost := maxi(100, int(mon.get("level", 1)) * 100)
    return {"ok": true, "mon": mon, "cost": cost}


## 估算两只培育宝可梦的兼容性（0..255，与原版“蛋出现”判定概率近似）
static func daycare_compatibility(a: Dictionary, b: Dictionary, pokemon: Dictionary) -> int:
    var sa := str(a.get("species", "")).to_upper().replace("SPECIES_", "")
    var sb := str(b.get("species", "")).to_upper().replace("SPECIES_", "")
    if sa == "" or sb == "":
        return 0
    var ra: Dictionary = pokemon.get(sa, {}) as Dictionary
    var rb: Dictionary = pokemon.get(sb, {}) as Dictionary
    var ga: Array = ra.get("egg_groups", []) as Array
    var gb: Array = rb.get("egg_groups", []) as Array
    if ga.has("UNDISCOVERED") or gb.has("UNDISCOVERED"):
        return 0
    if sa == sb:
        return 128
    var shares := false
    for g in ga:
        if gb.has(g):
            shares = true
            break
    if not shares:
        return 0
    return 64


static func can_produce_egg(a: Dictionary, b: Dictionary, pokemon: Dictionary) -> bool:
    var sa := str(a.get("species", "")).to_upper().replace("SPECIES_", "")
    var sb := str(b.get("species", "")).to_upper().replace("SPECIES_", "")
    if sa == "DITTO" and sb == "DITTO":
        return false
    return daycare_compatibility(a, b, pokemon) > 0


## 每走 1 步调用；每 256 步做一次“是否生蛋”判定。返回 true 表示新蛋待取。
static func daycare_tick(gs: Dictionary, steps: int, pokemon: Dictionary, rng: RandomNumberGenerator) -> bool:
    var d: Dictionary = gs["daycare"] as Dictionary
    var mons: Array = d.get("mons", []) as Array
    if mons.size() < 2 or bool(d.get("egg_ready", false)):
        return false
    d["steps"] = int(d.get("steps", 0)) + steps
    var produced := false
    while int(d.get("steps", 0)) >= 256 and not bool(d.get("egg_ready", false)):
        d["steps"] = int(d.get("steps", 0)) - 256
        var a: Dictionary = mons[0] as Dictionary
        var b: Dictionary = mons[1] as Dictionary
        if not can_produce_egg(a, b, pokemon):
            continue
        var compat := daycare_compatibility(a, b, pokemon)
        if rng.randi_range(0, 255) < compat:
            d["egg_ready"] = true
            d["egg_species"] = _daycare_egg_base(a, b, pokemon)
            produced = true
    return produced


static func _daycare_egg_base(a: Dictionary, b: Dictionary, pokemon: Dictionary = {}) -> String:
    var sa := str(a.get("species", "")).to_upper().replace("SPECIES_", "")
    var sb := str(b.get("species", "")).to_upper().replace("SPECIES_", "")
    var mother := sa
    if sa == "DITTO":
        mother = sb
    elif sb == "DITTO":
        mother = sa
    var item_a := str(a.get("item", "")).to_upper().replace("ITEM_", "")
    var item_b := str(b.get("item", "")).to_upper().replace("ITEM_", "")
    # 第三世代宝宝形态：AZURILL 需 SEA_INCENSE、WYNAUT 需 LAX_INCENSE；IGGLYBUFF / PICHU 等直接由成体孵出
    if mother == "MARILL" or mother == "AZUMARILL":
        return "AZURILL" if (item_a == "SEA_INCENSE" or item_b == "SEA_INCENSE") else "MARILL"
    if mother == "JIGGLYPUFF" or mother == "WIGGLYTUFF":
        return "IGGLYBUFF"
    if mother == "PIKACHU" or mother == "RAICHU":
        return "PICHU"
    if mother == "WOBBUFFET":
        return "WYNAUT" if (item_a == "LAX_INCENSE" or item_b == "LAX_INCENSE") else "WOBBUFFET"
    # 其余宝宝（CLEFFA / TOGEPI / TYROGUE / SMOOCHUM / ELEKID / MAGBY）：未发现蛋组且有进化的幼体反查
    if not pokemon.is_empty():
        for k in pokemon.keys():
            var rec = pokemon[k]
            if not (rec is Dictionary):
                continue
            var eg: Array = (rec as Dictionary).get("egg_groups", []) as Array
            if not eg.has("no_eggs_discovered"):
                continue
            for ev in ((rec as Dictionary).get("evolutions", []) as Array):
                if ev is Dictionary and str((ev as Dictionary).get("target", "")).to_upper().replace("SPECIES_", "") == mother:
                    return str(k)
    return mother


static func daycare_collect_egg(gs: Dictionary, pokemon: Dictionary) -> Dictionary:
    var d: Dictionary = gs["daycare"] as Dictionary
    if not bool(d.get("egg_ready", false)):
        return {"ok": false}
    var sp := str(d.get("egg_species", "PICHU"))
    d["egg_ready"] = false
    d["steps"] = 0
    var mon := {
        "species": sp, "level": 5, "item": "ITEM_NONE", "nickname": "EGG", "egg": true,
        "egg_cycles": int((pokemon.get(sp, {}) as Dictionary).get("egg_cycles", 20)),
    }
    prepare_egg(mon, pokemon)
    return {"ok": true, "mon": mon}


# ---------------------------------------------------------------------------
# 方块制作（Berry Blender）与投喂（原版 src/berry_blender.c / pokeblock.c）
# ---------------------------------------------------------------------------

static func _berry_flavor_val(rec: Dictionary, key: String) -> int:
    var fv = rec.get("flavor_values", null)
    if fv is Dictionary:
        return int((fv as Dictionary).get(key, 0))
    var fl = rec.get("flavors", {})
    if fl is Dictionary and bool((fl as Dictionary).get(key, false)):
        return 10
    return 0


static func _pokeblock_color(flavors: Array, berries_used: Array, neg_count: int) -> int:
    # 原版 CalculatePokeblockColor：返回 POKEBLOCK_COLORS 索引
    var nonzero := 0
    for i in range(5):
        if int(flavors[i]) > 0:
            nonzero += 1
    if nonzero == 0 or neg_count > 3:
        return 12  # BLACK
    # 同种树果重复 → BLACK
    for i in range(berries_used.size()):
        for j in range(berries_used.size()):
            if i != j and str(berries_used[i]) == str(berries_used[j]):
                return 12
    if nonzero > 3:
        return 13  # WHITE
    if nonzero == 3:
        return 11  # GRAY
    for i in range(5):
        if int(flavors[i]) > 50:
            return 14  # GOLD
    if nonzero == 1:
        for i in range(5):
            if int(flavors[i]) > 0:
                # SPICY→RED(1), DRY→BLUE(2), SWEET→PINK(3), BITTER→GREEN(4), SOUR→YELLOW(5)
                return [1, 2, 3, 4, 5][i]
    if nonzero == 2:
        var idx: Array = []
        for i in range(5):
            if int(flavors[i]) > 0:
                idx.append(i)
        var strong := int(idx[0]) if int(flavors[int(idx[0])]) >= int(flavors[int(idx[1])]) else int(idx[1])
        # 双味组合：主味 SPICY→PURPLE(6), DRY→INDIGO(7), SWEET→BROWN(8), BITTER→LIGHT_BLUE(9), SOUR→OLIVE(10)
        return [6, 7, 8, 9, 10][strong]
    return 0


## 树果搅拌：berry_keys 为 1..4 个树果 key；rpm 为搅拌最大转速（0..20000）。
static func blender_brew(gs: Dictionary, berry_keys: Array, rpm: int, berries_data: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
    if berry_keys.is_empty() or berry_keys.size() > 4:
        return {"ok": false, "error": "count"}
    if gs.get("pokeblocks", []).size() >= POKEBLOCK_CAP:
        return {"ok": false, "error": "case_full"}
    var sums := [0, 0, 0, 0, 0, 0]
    var used: Array = []
    for bk_v in berry_keys:
        var bk := str(bk_v)
        var rec: Dictionary = berries_data.get(bk, {}) as Dictionary
        if rec.is_empty():
            return {"ok": false, "error": "unknown_berry"}
        used.append(bk)
        for i in range(5):
            sums[i] = int(sums[i]) + _berry_flavor_val(rec, str(FLAVOR_KEYS[i]))
        sums[5] = int(sums[5]) + int(rec.get("smoothness", 25))
    # 原版差值链
    var f := [int(sums[0]), int(sums[1]), int(sums[2]), int(sums[3]), int(sums[4])]
    var first: int = int(f[0])
    f[0] = int(f[0]) - int(f[1])
    f[1] = int(f[1]) - int(f[2])
    f[2] = int(f[2]) - int(f[3])
    f[3] = int(f[3]) - int(f[4])
    f[4] = int(f[4]) - first
    var neg := 0
    for i in range(5):
        if int(f[i]) < 0:
            f[i] = 0
            neg += 1
    for i in range(5):
        if int(f[i]) > 0:
            f[i] = maxi(0, int(f[i]) - neg)
    # 转速修正：factor = rpm / 333 + 100（百分数），结果四舍五入
    var factor := int(maxi(0, rpm) / 333) + 100
    for i in range(5):
        var v := int(f[i]) * factor
        var tens := int(v / 10) % 10
        v = int(v / 100)
        if tens > 4:
            v += 1
        f[i] = v
    var color := _pokeblock_color(f, used, neg)
    var feel := int(int(sums[5]) / berry_keys.size()) - berry_keys.size()
    if feel < 0:
        feel = 0
    if color == 12:
        var pick := rng.randi_range(0, 4)
        for i in range(5):
            f[i] = 2 if i == pick else 0
    var level := 0
    for i in range(5):
        f[i] = clampi(int(f[i]), 0, 255)
        level = maxi(level, int(f[i]))
    var pb := {
        "color": color, "color_key": str(POKEBLOCK_COLORS[color]),
        "color_name": str(POKEBLOCK_COLOR_NAMES[color]),
        "spicy": int(f[0]), "dry": int(f[1]), "sweet": int(f[2]), "bitter": int(f[3]), "sour": int(f[4]),
        "feel": clampi(feel, 0, 255), "level": level, "berries": used.duplicate(),
    }
    (gs["pokeblocks"] as Array).append(pb)
    var recs: Dictionary = gs["records"] as Dictionary
    recs["pokeblocks_made"] = int(recs.get("pokeblocks_made", 0)) + 1
    return {"ok": true, "pokeblock": pb}


## 投喂方块：增加对应口味（CONTEST 条件）与亲密度，受 sheen + feel ≤ 255 限制。
static func pokeblock_feed(mon: Dictionary, pb: Dictionary) -> Dictionary:
    var sheen := int(mon.get("sheen", 0))
    var feel := int(pb.get("feel", 0))
    if sheen + feel > 255:
        return {"ok": false, "error": "no_appetite", "sheen": sheen}
    mon["sheen"] = sheen + feel
    var gains := {}
    for i in range(5):
        var fk := str(FLAVOR_KEYS[i])
        var v := int(pb.get(fk, 0))
        if v <= 0:
            continue
        var stat_key := "contest_" + str(FLAVOR_TO_CAT[fk])
        var before := int(mon.get(stat_key, 0))
        var after := mini(255, before + v)
        mon[stat_key] = after
        gains[stat_key] = after - before
    mon["friendship"] = mini(255, int(mon.get("friendship", 70)) + 5)
    return {"ok": true, "gains": gains, "sheen": int(mon["sheen"])}


# ---------------------------------------------------------------------------
# 选美大赛（5 回合，5 位选手；appearance / appeal / jam 由 contest.json 驱动）
# ---------------------------------------------------------------------------

static func contest_ribbon_key(category: String, rank: int) -> String:
    var cat := category.to_upper()
    if not CONTEST_CATS.has(category.to_lower()):
        cat = "COOL"
    return "%s_RIBBON_%s" % [cat, CONTEST_RANK_NAMES[clampi(rank, 0, 3)]]


## 运行一场华丽大赛。mon 为参赛宝可梦（就地写入缎带/记录）。
## contest_moves: data/contest.json 的 moves 字典；player_moves: 5 回合玩家所选招式 key（可空=自动最优）。
## 预生成 5 回合 × npc_count 名对手的原始表演分（与 contest_run 内部公式一致），
## 供华丽大赛交互界面逐回合显示，再把同一份数据交回 contest_run 结算，保证显示=结算。
static func contest_prepare_npc_rounds(rank: int, rng: RandomNumberGenerator, npc_count: int = 3) -> Array:
    rank = clampi(rank, 0, 3)
    var base := 1 + rank * 3
    var out: Array = []
    for _round_i in range(5):
        var row: Array = []
        for i in range(npc_count):
            var sc_i := rng.randi_range(1, base + 2)
            if (i + 1) <= rank + 1:
                sc_i += 1
            row.append(sc_i)
        out.append(row)
    return out


## 单回合计分：玩家招式 appeal（同类别 +1）+ 条件加成；jam 降低当前最高分对手。
static func contest_round_scores(move_key: String, npc_scores: Array, condition_bonus: int, cat_upper: String, contest_moves: Dictionary) -> Array:
    var pm: Dictionary = contest_moves.get(str(move_key), {}) as Dictionary
    var appeal := int(pm.get("appeal", 3))
    if str(pm.get("category", "")) == cat_upper:
        appeal += 1
    var round_scores: Array = [maxi(0, appeal) + condition_bonus]
    for v in npc_scores:
        round_scores.append(int(v))
    var jam_v := int(pm.get("jam", 0))
    if jam_v > 0 and round_scores.size() > 1:
        var hi := 1
        for i in range(2, round_scores.size()):
            if int(round_scores[i]) > int(round_scores[hi]):
                hi = i
        round_scores[hi] = maxi(0, int(round_scores[hi]) - mini(jam_v, 3))
    return round_scores


## 华丽大赛结算（原版 contest.c：玩家 + 3 名对手共 4 位参赛者，5 回合表演）。
## 新增可选参数：npc_rounds（contest_prepare_npc_rounds 的结果）、player_gender、
## contestants（参赛者列表，0 号为玩家，记录性别/形象）。结果按原版
## CreateContestMonFromParty：playerGender == MALE → LINK_BRENDAN，否则 LINK_MAY。
static func contest_run(gs: Dictionary, mon: Dictionary, category: String, rank: int, rng: RandomNumberGenerator, contest_moves: Dictionary, player_moves: Array = [], npc_rounds: Array = [], player_gender: String = "", contestants: Array = []) -> Dictionary:
    var cat := category.to_lower()
    if not CONTEST_CATS.has(cat):
        cat = "cool"
    rank = clampi(rank, 0, 3)
    var cat_upper := cat.to_upper()
    var pg := "FEMALE" if str(player_gender).to_upper() == "FEMALE" else "MALE"
    var trainer_gfx := "LINK_MAY" if pg == "FEMALE" else "LINK_BRENDAN"
    var mon_moves: Array = []
    if mon.get("moves", []) is Array:
        for mv in (mon.get("moves", []) as Array):
            var mk := ""
            if mv is Dictionary:
                mk = str((mv as Dictionary).get("id", (mv as Dictionary).get("move", "")))
            else:
                mk = str(mv)
            mk = mk.to_upper().replace("MOVE_", "")
            if mk != "" and mk != "NONE":
                mon_moves.append(mk)
    if mon_moves.is_empty():
        mon_moves = ["TACKLE"]
    # 每回合玩家招式
    var picks: Array = []
    for round_i in range(5):
        var mk2 := ""
        if round_i < player_moves.size() and str(player_moves[round_i]) != "":
            mk2 = str(player_moves[round_i]).to_upper().replace("MOVE_", "")
        if mk2 == "":
            # 自动：从可用招式中挑 appeal 最高（同类别优先）
            var best := str(mon_moves[round_i % mon_moves.size()])
            var best_score := -1.0
            for cand in mon_moves:
                var cm: Dictionary = contest_moves.get(str(cand), {}) as Dictionary
                var sc := float(int(cm.get("appeal", 1))) + (2.0 if str(cm.get("category", "")) == cat_upper else 0.0)
                if sc > best_score:
                    best_score = sc
                    best = str(cand)
            mk2 = best
        picks.append(mk2)
    var condition_bonus := int(int(mon.get("contest_" + cat, 0)) / 20)
    # 4 位参赛者：0 = 玩家，1..3 = 对手（原版 CONTESTANT_COUNT = 4）
    var use_prepared := npc_rounds is Array and (npc_rounds as Array).size() >= 5
    var generated := [] if use_prepared else contest_prepare_npc_rounds(rank, rng, 3)
    var scores: Array = [0, 0, 0, 0]
    var rounds: Array = []
    for round_i in range(5):
        var npc_raw: Array = []
        if use_prepared and (npc_rounds[round_i] as Array).size() >= 3:
            npc_raw = npc_rounds[round_i] as Array
        else:
            npc_raw = generated[round_i] as Array
        var round_scores := contest_round_scores(str(picks[round_i]), npc_raw, condition_bonus, cat_upper, contest_moves)
        for i in range(4):
            scores[i] = int(scores[i]) + int(round_scores[i])
        rounds.append({"move": str(picks[round_i]), "scores": round_scores.duplicate()})
    var best_i := 0
    for i in range(1, 4):
        if int(scores[i]) > int(scores[best_i]):
            best_i = i
    var won := best_i == 0
    var ribbon := ""
    var artist_ribbon := false
    if won:
        ribbon = contest_ribbon_key(cat, rank)
        var ribs = mon.get("ribbons", [])
        if not (ribs is Array):
            ribs = []
        var rarr := ribs as Array
        if not rarr.has(ribbon):
            rarr.append(ribbon)
        mon["ribbons"] = rarr
        var recs: Dictionary = gs["records"] as Dictionary
        recs["contests_won"] = int(recs.get("contests_won", 0)) + 1
        var bycat: Dictionary = recs.get("contest_by_cat", {}) as Dictionary
        bycat[cat] = int(bycat.get(cat, 0)) + 1
        recs["contest_by_cat"] = bycat
        if rank == 3:
            var paintings: Dictionary = recs.get("paintings", {}) as Dictionary
            if not bool(paintings.get(cat, false)):
                paintings[cat] = true
            recs["paintings"] = paintings
            # 原版 GiveMonArtistRibbon：Master Rank 夺冠且总分 >= 800（原版计分）授予 ARTIST_RIBBON；
            # 本作简化计分单场满分 105，折算门槛 CONTEST_ARTIST_MIN_SCORE=80。
            if int(scores[0]) >= CONTEST_ARTIST_MIN_SCORE:
                if not rarr.has("ARTIST_RIBBON"):
                    rarr.append("ARTIST_RIBBON")
                artist_ribbon = true
        mon["friendship"] = mini(255, int(mon.get("friendship", 70)) + 5)
    var result := {
        "ok": true, "category": cat, "rank": rank, "won": won, "winner_index": best_i,
        "scores": scores.duplicate(), "rounds": rounds, "ribbon": ribbon,
        "ribbon_key": ribbon if ribbon != "" else contest_ribbon_key(cat, rank),
        "condition_bonus": condition_bonus, "artist_ribbon": artist_ribbon,
        "player_gender": pg, "trainer_gfx": trainer_gfx,
    }
    if contestants is Array and not (contestants as Array).is_empty():
        result["contestants"] = (contestants as Array).duplicate(true)
    gs["last_contest"] = result.duplicate(true)
    return result


# ---------------------------------------------------------------------------
# 闪光（原版 GET_SHINY_VALUE < SHINY_ODDS(8)）
# ---------------------------------------------------------------------------

static func shiny_value(ot_id: int, personality: int) -> int:
    var t := (ot_id ^ (ot_id >> 16)) & 0xFFFF
    var p := (personality ^ (personality >> 16)) & 0xFFFF
    return (t ^ p) & 0xFFFF


static func is_shiny_otp(ot_id: int, personality: int) -> bool:
    return shiny_value(ot_id, personality) < SHINY_ODDS


static func mon_shiny(mon: Dictionary) -> bool:
    if mon.has("shiny"):
        return bool(mon["shiny"])
    if mon.has("personality") and mon.has("ot_id"):
        return is_shiny_otp(int(mon["ot_id"]), int(mon["personality"]))
    return false


## 生成性格值；force_shiny=true 时生成必然闪光的性格值。
static func make_personality(rng: RandomNumberGenerator, ot_id: int, force_shiny: bool = false) -> int:
    for _i in range(65536):
        var p := rng.randi() & 0xFFFFFFFF
        if not force_shiny:
            return p
        if is_shiny_otp(ot_id, p):
            return p
    return 0


static func ensure_mon_identity(mon: Dictionary, rng: RandomNumberGenerator, ot_id: int = 12345, force_shiny: bool = false) -> Dictionary:
    if not mon.has("ot_id"):
        mon["ot_id"] = ot_id
    var oid := int(mon["ot_id"])
    if force_shiny:
        mon["personality"] = make_personality(rng, oid, true)
        mon["shiny"] = true
    elif not mon.has("personality"):
        var p := make_personality(rng, oid, false)
        mon["personality"] = p
        mon["shiny"] = is_shiny_otp(oid, int(p))
    elif not mon.has("shiny"):
        mon["shiny"] = is_shiny_otp(oid, int(mon["personality"]))
    return mon


# ---------------------------------------------------------------------------
# 精灵交换（NPC 游戏内交换 + 本地联机交换 / 通信进化）
# ---------------------------------------------------------------------------

static func ingame_trade_info(index: int) -> Dictionary:
    if index < 0 or index >= INGAME_TRADES.size():
        return {}
    return (INGAME_TRADES[index] as Dictionary).duplicate(true)


static func ingame_trade(gs: Dictionary, party: Array, give_slot: int, trade_index: int) -> Dictionary:
    var info := ingame_trade_info(trade_index)
    if info.is_empty():
        return {"ok": false, "error": "index"}
    if give_slot < 0 or give_slot >= party.size() or not (party[give_slot] is Dictionary):
        return {"ok": false, "error": "slot"}
    var give: Dictionary = party[give_slot] as Dictionary
    if bool(give.get("egg", false)):
        return {"ok": false, "error": "egg"}
    if party.size() <= 1:
        return {"ok": false, "error": "last_mon"}
    var give_sp := str(give.get("species", "")).to_upper().replace("SPECIES_", "")
    if give_sp != str(info.get("requested", "")):
        return {"ok": false, "error": "wrong_species", "want": str(info.get("requested", ""))}
    var got := {
        "species": str(info.get("species", "")), "level": 5, "item": "ITEM_" + str(info.get("item", "")),
        "nickname": str(info.get("nickname", "")), "ot_name": str(info.get("ot_name", "")),
        "ot_id": int(info.get("ot_id", 0)), "ot_gender": 1 if str(info.get("ot_gender", "MALE")) == "MALE" else 0,
        "personality": int(info.get("personality", 0)), "traded": true,
        "ivs": {"hp": int(info["ivs"][0]), "attack": int(info["ivs"][1]), "defense": int(info["ivs"][2]), "speed": int(info["ivs"][3]), "sp_attack": int(info["ivs"][4]), "sp_defense": int(info["ivs"][5])},
        "sheen": int(info.get("sheen", 0)),
        "contest_cool": int(info["conditions"][0]), "contest_beauty": int(info["conditions"][1]),
        "contest_cute": int(info["conditions"][2]), "contest_smart": int(info["conditions"][3]),
        "contest_tough": int(info["conditions"][4]),
    }
    var cond_order := ["cool", "beauty", "cute", "smart", "tough"]
    for ci in range(5):
        got["contest_" + str(cond_order[ci])] = int(info["conditions"][ci])
    var evolved := trade_evolution_in_place(got)
    party[give_slot] = got
    var recs: Dictionary = gs["records"] as Dictionary
    recs["trades"] = int(recs.get("trades", 0)) + 1
    var log_arr: Array = gs.get("trade_log", []) as Array
    log_arr.append({"kind": "ingame", "gave": give_sp, "got": str(info.get("species", "")), "evolved": evolved})
    gs["trade_log"] = log_arr
    return {"ok": true, "mon": got, "gave": give_sp, "got": str(info.get("species", "")), "evolved": evolved}


## 通信进化：trade / trade_item（携带对应道具）。
static func trade_evolution_in_place(mon: Dictionary, pokemon: Dictionary = {}) -> String:
    var sp := str(mon.get("species", "")).to_upper().replace("SPECIES_", "")
    if pokemon.is_empty() or not pokemon.has(sp):
        # 常见通信进化表（pokemon.json 缺失时兜底）
        match sp:
            "KADABRA": mon["species"] = "ALAKAZAM"; return "ALAKAZAM"
            "MACHOKE": mon["species"] = "MACHAMP"; return "MACHAMP"
            "GRAVELER": mon["species"] = "GOLEM"; return "GOLEM"
            "HAUNTER": mon["species"] = "GENGAR"; return "GENGAR"
        return ""
    var rec: Dictionary = pokemon.get(sp, {}) as Dictionary
    var item := str(mon.get("item", "ITEM_NONE")).to_upper().replace("ITEM_", "")
    for ev in (rec.get("evolutions", []) as Array):
        if not (ev is Dictionary):
            continue
        var ed := ev as Dictionary
        var method := str(ed.get("method", ""))
        var target := str(ed.get("target", "")).to_upper().replace("SPECIES_", "")
        if target == "":
            continue
        if method == "trade":
            mon["species"] = target
            return target
        if method == "trade_item":
            var need := str(ed.get("item", ed.get("param", ""))).to_upper().replace("ITEM_", "")
            if need != "" and item == need:
                mon["species"] = target
                return target
    return ""


static func link_trade(gs_a: Dictionary, party_a: Array, slot_a: int, gs_b: Dictionary, party_b: Array, slot_b: int, pokemon: Dictionary = {}) -> Dictionary:
    if slot_a < 0 or slot_a >= party_a.size() or slot_b < 0 or slot_b >= party_b.size():
        return {"ok": false, "error": "slot"}
    if not (party_a[slot_a] is Dictionary) or not (party_b[slot_b] is Dictionary):
        return {"ok": false, "error": "mon"}
    var a: Dictionary = (party_a[slot_a] as Dictionary).duplicate(true)
    var b: Dictionary = (party_b[slot_b] as Dictionary).duplicate(true)
    if bool(a.get("egg", false)) or bool(b.get("egg", false)):
        return {"ok": false, "error": "egg"}
    a["traded"] = true
    b["traded"] = true
    a["ot_name"] = "FRIEND"
    b["ot_name"] = "FRIEND"
    var ev_a := trade_evolution_in_place(a, pokemon)
    var ev_b := trade_evolution_in_place(b, pokemon)
    party_b[slot_b] = a
    party_a[slot_a] = b
    for gs in [gs_a, gs_b]:
        var recs: Dictionary = (gs as Dictionary)["records"] as Dictionary
        recs["link_trades"] = int(recs.get("link_trades", 0)) + 1
        recs["trades"] = int(recs.get("trades", 0)) + 1
    return {"ok": true, "a_received": str(a.get("species", "")), "b_received": str(b.get("species", "")), "evolved_a": ev_a, "evolved_b": ev_b}


# ---------------------------------------------------------------------------
# 存档混合（Record Mixing：秘密基地 / 流行语 / 树果粉等）
# ---------------------------------------------------------------------------

static func mix_records(gs_a: Dictionary, gs_b: Dictionary, name_a: String = "BRENDAN", name_b: String = "MAY") -> Dictionary:
    var sa: Dictionary = gs_a["secret_base"] as Dictionary
    var sb: Dictionary = gs_b["secret_base"] as Dictionary
    var added_a := 0
    var added_b := 0
    var other_a: Array = sa.get("other_bases", []) as Array
    var other_b: Array = sb.get("other_bases", []) as Array
    if str(sb.get("id", "")) != "":
        var exists := false
        for ob in other_a:
            if ob is Dictionary and str((ob as Dictionary).get("id", "")) == str(sb.get("id", "")):
                exists = true
                break
        if not exists:
            var copy_b := sb.duplicate(true)
            copy_b["owner"] = name_b
            other_a.append(copy_b)
            added_a += 1
    if str(sa.get("id", "")) != "":
        var exists2 := false
        for ob in other_b:
            if ob is Dictionary and str((ob as Dictionary).get("id", "")) == str(sa.get("id", "")):
                exists2 = true
                break
        if not exists2:
            var copy_a := sa.duplicate(true)
            copy_a["owner"] = name_a
            other_b.append(copy_a)
            added_b += 1
    sa["other_bases"] = other_a
    sb["other_bases"] = other_b
    for gs in [gs_a, gs_b]:
        var recs: Dictionary = (gs as Dictionary)["records"] as Dictionary
        recs["mixes"] = int(recs.get("mixes", 0)) + 1
    return {"ok": true, "added_a": added_a, "added_b": added_b, "other_bases_a": other_a.size(), "other_bases_b": other_b.size()}


# ---------------------------------------------------------------------------
# 野生特区（Safari Zone）
# ---------------------------------------------------------------------------

static func safari_can_enter(money: int, has_pokeblock_case: bool, party_has_room: bool) -> Dictionary:
    if not has_pokeblock_case:
        return {"ok": false, "error": "no_pokeblock_case"}
    if not party_has_room:
        return {"ok": false, "error": "party_full"}
    if money < 500:
        return {"ok": false, "error": "no_money"}
    return {"ok": true, "fee": 500, "steps": SAFARI_STEPS, "balls": SAFARI_BALLS}


static func safari_enter(gs: Dictionary) -> Dictionary:
    var s: Dictionary = gs["safari"] as Dictionary
    if bool(s.get("active", false)):
        return {"ok": false, "error": "already"}
    s["active"] = true
    s["steps"] = SAFARI_STEPS
    s["balls"] = SAFARI_BALLS
    s["caught"] = 0
    s["pokeblock_uses"] = 0
    return {"ok": true, "steps": SAFARI_STEPS, "balls": SAFARI_BALLS}


static func safari_exit(gs: Dictionary) -> Dictionary:
    var s: Dictionary = gs["safari"] as Dictionary
    var was := bool(s.get("active", false))
    s["active"] = false
    return {"ok": was, "caught": int(s.get("caught", 0)), "steps": int(s.get("steps", 0))}


## 走一步：返回 times_up / out_of_balls。
static func safari_step(gs: Dictionary) -> Dictionary:
    var s: Dictionary = gs["safari"] as Dictionary
    if not bool(s.get("active", false)):
        return {"active": false, "times_up": false, "out_of_balls": false, "steps": 0, "balls": 0}
    var steps := int(s.get("steps", 0))
    if steps > 0:
        steps -= 1
    s["steps"] = steps
    var balls := int(s.get("balls", 0))
    return {"active": true, "times_up": steps <= 0, "out_of_balls": balls <= 0, "steps": steps, "balls": balls}


static func safari_use_ball(gs: Dictionary) -> bool:
    var s: Dictionary = gs["safari"] as Dictionary
    var balls := int(s.get("balls", 0))
    if balls <= 0:
        return false
    s["balls"] = balls - 1
    return true


## Safari 战斗结束统计：outcome = "caught"/"ran"/"fled"/"out_of_balls"
static func safari_battle_result(gs: Dictionary, outcome: String) -> Dictionary:
    var s: Dictionary = gs["safari"] as Dictionary
    if outcome == "caught":
        s["caught"] = int(s.get("caught", 0)) + 1
    return {"caught": int(s.get("caught", 0)), "balls": int(s.get("balls", 0))}


## 原版 Safari 精灵逃跑概率（safari_zone_flee_rate 0..255，受投饵/投石影响）
static func safari_flee_chance(base_rate: int, bait_count: int, rock_count: int) -> float:
    var rate := base_rate
    if rate <= 0:
        return 0.0
    # 原版：投饵让逃跑率减半（且捕获率减半），投石让逃跑率×2（捕获率×2）
    var r := float(rate)
    if bait_count > 0:
        r *= pow(0.5, bait_count)
    if rock_count > 0:
        r *= pow(2.0, rock_count)
    return clampf(r / 255.0, 0.0, 1.0)


# ---------------------------------------------------------------------------
# S.S. Tidal 航线 / 小岛船票
# ---------------------------------------------------------------------------

static func ferry_destinations(bag: Dictionary, flags: Dictionary, game_clear: bool) -> Array:
    var out: Array = []
    if not game_clear:
        return out
    if _has_bag_item(bag, "SS_TICKET") or _has_bag_item(bag, "S_S_TICKET") or _has_bag_item(bag, "SSTICKET"):
        out.append({"id": "SlateportCity", "label": "SLATEPORT", "dest_map": "SlateportCity_Harbor", "x": 19, "y": 4, "kind": "harbor"})
        out.append({"id": "LilycoveCity", "label": "LILYCOVE", "dest_map": "LilycoveCity_Harbor", "x": 20, "y": 4, "kind": "harbor"})
    for ticket_key in ISLAND_TICKETS.keys():
        var info: Dictionary = ISLAND_TICKETS[ticket_key] as Dictionary
        var tf := str(info.get("enable_flag", ""))
        if _has_bag_item(bag, str(ticket_key)) and (tf == "" or _bool_flag(flags, tf)):
            out.append({
                "id": str(ticket_key), "label": str(info.get("label", "")),
                "dest_map": str(info.get("dest_map", "")), "x": int(info.get("x", 0)), "y": int(info.get("y", 0)),
                "kind": "island",
            })
    return out


static func _has_bag_item(bag: Dictionary, key: String) -> bool:
    for k in bag.keys():
        var kk := str(k).to_upper().replace("ITEM_", "")
        if kk == key.to_upper() and int(bag[k]) > 0:
            return true
    return false


static func sstidal_begin(gs: Dictionary, from_map: String) -> Dictionary:
    var f: Dictionary = gs["ferry"] as Dictionary
    var sstidal_state: Dictionary = gs.get("_vars", {})
    f["cruise"] = true
    f["steps"] = 0
    f["destination"] = "LilycoveCity" if from_map.to_lower().contains("slateport") else "SlateportCity"
    # SS_TIDAL_BOARD_LILYCOVE=5 / SS_TIDAL_BOARD_SLATEPORT=1（上船时的默认待离港状态）
    var st := 5 if str(f["destination"]) == "SlateportCity" else 1
    f["state"] = st
    return {"ok": true, "destination": str(f["destination"]), "state": st}


## 原版 CountSSTidalStep：航行步数累计至 205 触发到港。
static func sstidal_step(gs: Dictionary, delta: int = 1) -> Dictionary:
    var f: Dictionary = gs["ferry"] as Dictionary
    if not bool(f.get("cruise", false)):
        return {"cruise": false, "arrived": false, "steps": int(f.get("steps", 0))}
    f["steps"] = int(f.get("steps", 0)) + delta
    var arrived := int(f["steps"]) >= SS_TIDAL_MAX_STEPS
    if arrived:
        if str(f.get("destination", "")) == "LilycoveCity":
            f["state"] = 4  # SS_TIDAL_LAND_LILYCOVE
        else:
            f["state"] = 8  # SS_TIDAL_LAND_SLATEPORT
    return {"cruise": true, "arrived": arrived, "steps": int(f["steps"]), "state": int(f.get("state", 0)), "destination": str(f.get("destination", ""))}


static func sstidal_arrival(gs: Dictionary) -> Dictionary:
    var f: Dictionary = gs["ferry"] as Dictionary
    f["cruise"] = false
    if str(f.get("destination", "")) == "LilycoveCity":
        return {"map": "LilycoveCity_Harbor", "x": 20, "y": 4, "label": "LILYCOVE"}
    return {"map": "SlateportCity_Harbor", "x": 19, "y": 4, "label": "SLATEPORT"}


# ---------------------------------------------------------------------------
# 密语（神秘礼物码）
# ---------------------------------------------------------------------------

static func mystery_redeem(gs: Dictionary, code_in: String, bag: Dictionary) -> Dictionary:
    var code := code_in.strip_edges().to_upper()
    if code == "":
        return {"ok": false, "error": "empty"}
    var redeemed: Array = (gs["mystery"] as Dictionary).get("redeemed", []) as Array
    if redeemed.has(code):
        return {"ok": false, "error": "already", "code": code}
    var gift: Dictionary = MYSTERY_CODES.get(code, {}) as Dictionary
    if gift.is_empty():
        return {"ok": false, "error": "invalid", "code": code}
    var item_key := "ITEM_" + str(gift.get("item", ""))
    bag[item_key] = int(bag.get(item_key, 0)) + 1
    redeemed.append(code)
    (gs["mystery"] as Dictionary)["redeemed"] = redeemed
    return {"ok": true, "code": code, "item": item_key, "flag": str(gift.get("flag", "")), "text": str(gift.get("text", ""))}


# ---------------------------------------------------------------------------
# 对战开拓区 / 对战帐篷 / 解密小屋 状态
# ---------------------------------------------------------------------------

static func frontier_record(gs: Dictionary, facility: String, won: bool, rng: RandomNumberGenerator = null) -> Dictionary:
    var fr: Dictionary = gs["frontier"] as Dictionary
    var streaks: Dictionary = fr.get("streaks", {}) as Dictionary
    var cur := int(streaks.get(facility, 0))
    var gained_symbol := ""
    if won:
        cur += 1
        streaks[facility] = cur
        if FRONTIER_SYMBOLS.has(facility):
            var rule: Dictionary = FRONTIER_SYMBOLS[facility] as Dictionary
            var syms: Dictionary = fr.get("symbols", {}) as Dictionary
            if cur >= int(rule.get("silver", 9999)) and not bool(syms.get(facility + "_silver", false)):
                syms[facility + "_silver"] = true
                gained_symbol = "silver"
            if cur >= int(rule.get("gold", 9999)) and not bool(syms.get(facility + "_gold", false)):
                syms[facility + "_gold"] = true
                gained_symbol = "gold"
            fr["symbols"] = syms
    else:
        cur = 0
        streaks[facility] = 0
    fr["streaks"] = streaks
    return {"streak": cur, "symbol": gained_symbol}


static func frontier_add_bp(gs: Dictionary, amount: int) -> int:
    var fr: Dictionary = gs["frontier"] as Dictionary
    fr["bp"] = clampi(int(fr.get("bp", 0)) + amount, 0, 9999)
    return int(fr["bp"])


static func frontier_take_bp(gs: Dictionary, amount: int) -> bool:
    var fr: Dictionary = gs["frontier"] as Dictionary
    var bp := int(fr.get("bp", 0))
    if bp < amount:
        return false
    fr["bp"] = bp - amount
    return true


## 对战帐篷：3 连战租借挑战（使用 BattleSim 自动模拟；team 为租借的三只）。
static func tent_battle(gs: Dictionary, tent: String, team: Array, opponents: Array, moves_data: Dictionary, species_data: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
    var wins := 0
    var logs: Array = []
    for r in range(mini(3, opponents.size())):
        var opp: Array = (opponents[r] as Array) if opponents[r] is Array else []
        if team.is_empty() or opp.is_empty():
            break
        var rec_a: Dictionary = species_data.get(str((team[0] as Dictionary).get("species", "")), {}) as Dictionary
        var rec_b: Dictionary = species_data.get(str((opp[0] as Dictionary).get("species", "")), {}) as Dictionary
        var battle: Dictionary = BattleSimScript.new_battle(rec_a, (team[0] as Dictionary).duplicate(true), rec_b, (opp[0] as Dictionary).duplicate(true), {"moves_data": moves_data})
        if not bool(battle.get("ok", false)):
            break
        var res: Dictionary = BattleSimScript.simulate_battle(battle, 60, rng)
        var won := str(res.get("winner", "")) == "a"
        if won:
            wins += 1
        logs.append({"round": r + 1, "won": won, "turns": int(res.get("turns", 0)), "logs": res.get("logs", [])})
    var tent_state: Dictionary = gs["tent"] as Dictionary
    var wmap: Dictionary = tent_state.get("wins", {}) as Dictionary
    wmap[tent] = int(wmap.get(tent, 0)) + wins
    tent_state["wins"] = wmap
    var prize := ""
    if wins >= 3:
        prize = ["CHESTO_BERRY", "LUM_BERRY", "SITRUS_BERRY"][0]
        (tent_state["prizes"] as Array).append(prize)
    return {"ok": true, "wins": wins, "rounds": logs, "prize": prize, "tent": tent}


static func trick_house_complete(gs: Dictionary, level: int) -> Dictionary:
    var th: Dictionary = gs["trick_house"] as Dictionary
    var cur := int(th.get("level", 0))
    if level != cur:
        return {"ok": false, "error": "level", "current": cur}
    if bool(th.get("reward_ready", false)):
        return {"ok": false, "error": "already"}
    th["reward_ready"] = true
    th["completed"] = int(th.get("completed", 0)) + 1
    var rewards := ["NUGGET", "TM01", "TM02", "TM03", "TM04", "TM05", "TM06", "TM07", "TM08"]
    var reward := str(rewards[clampi(level, 0, rewards.size() - 1)])
    return {"ok": true, "reward": reward, "completed": int(th["completed"])}


static func trick_house_claim_reward(gs: Dictionary) -> Dictionary:
    var th: Dictionary = gs["trick_house"] as Dictionary
    if not bool(th.get("reward_ready", false)):
        return {"ok": false}
    var level := int(th.get("level", 0))
    th["reward_ready"] = false
    th["level"] = level + 1
    var rewards := ["NUGGET", "TM01", "TM02", "TM03", "TM04", "TM05", "TM06", "TM07", "TM08"]
    var reward := str(rewards[clampi(level, 0, rewards.size() - 1)])
    (th["rewards"] as Array).append(reward)
    return {"ok": true, "reward": reward, "level": int(th["level"])}


# ---------------------------------------------------------------------------
# e-Reader 卡片训练家（简化流程：卡片数据直接读取，不走 eReader 硬件 / 刷卡动画）
# ---------------------------------------------------------------------------

static func ecard_find(cards: Array, ref) -> Dictionary:
    var s := str(ref).strip_edges().to_upper()
    if s == "":
        return {}
    for c_v in cards:
        if not (c_v is Dictionary):
            continue
        var c := c_v as Dictionary
        var num := int(c.get("card", 0))
        var cid := str(c.get("card_id", "")).to_upper()
        if s == cid or s == str(num) or s == "%02d" % num or s == "CARD_%02d" % num or s == "%02d/64" % num:
            return c
        if s.length() >= 3 and str(c.get("name", "")).to_upper().contains(s):
            return c
    return {}


static func ecard_summary(c: Dictionary, scanned: Array = []) -> Dictionary:
    var cid := str(c.get("card_id", ""))
    return {
        "card": int(c.get("card", 0)), "card_no": str(c.get("card_no", "")), "card_id": cid,
        "name": str(c.get("name", "")), "trainer_name": str(c.get("trainer_name", "")),
        "class": str(c.get("class", "")), "class_name": str(c.get("class_name", "")),
        "difficulty": str(c.get("difficulty", "")), "plan": int(c.get("plan", 0)),
        "pokemon": (c.get("pokemon", []) as Array).duplicate(true),
        "scanned": scanned.has(cid),
    }


static func ecard_scan(gs: Dictionary, cards: Array, ref) -> Dictionary:
    var c := ecard_find(cards, ref)
    if c.is_empty():
        return {"ok": false, "error": "unknown_card"}
    var ec: Dictionary = gs["ecard"] as Dictionary
    var cid := str(c.get("card_id", ""))
    var scanned: Array = ec.get("scanned", []) as Array
    if not scanned.has(cid):
        scanned.append(cid)
        # 原版最多同时保存 8 张，超出后最旧的被替换
        while scanned.size() > 8:
            scanned.pop_front()
    ec["scanned"] = scanned
    ec["visiting"] = cid
    return {"ok": true, "card": ecard_summary(c, scanned), "scanned": scanned.duplicate(), "visiting": cid}


static func ecard_clear(gs: Dictionary) -> void:
    var ec: Dictionary = gs["ecard"] as Dictionary
    ec["scanned"] = []
    ec["visiting"] = ""


static func ecard_visiting_card(gs: Dictionary, cards: Array) -> Dictionary:
    var ec: Dictionary = gs["ecard"] as Dictionary
    var vid := str(ec.get("visiting", ""))
    if vid == "":
        return {}
    var c := ecard_find(cards, vid)
    if c.is_empty():
        ec["visiting"] = ""
    return c


static func ecard_scanned_cards(gs: Dictionary, cards: Array) -> Array:
    var ec: Dictionary = gs["ecard"] as Dictionary
    var out: Array = []
    for id_v in (ec.get("scanned", []) as Array):
        var c := ecard_find(cards, str(id_v))
        if not c.is_empty():
            out.append(c)
    return out


## 卡片 6 只宝可梦中按扫描顺序取 3 只：先扫描 -> 后 3 只（party_first），后扫描 -> 前 3 只（party_second）。
static func ecard_party(card: Dictionary, level: int, order: String = "second") -> Array:
    var key := "party_first" if order == "first" else "party_second"
    var src_v = card.get(key, null)
    var src: Array = (src_v as Array) if src_v is Array else (card.get("pokemon", []) as Array)
    var lv := clampi(level, 1, 100)
    var out: Array = []
    for p_v in src:
        if not (p_v is Dictionary):
            continue
        var p := p_v as Dictionary
        out.append({
            "species": str(p.get("species", "")), "level": lv, "iv": 255,
            "item": str(p.get("item", "NONE")), "moves": (p.get("moves", []) as Array).duplicate(),
        })
    return out


# ---------------------------------------------------------------------------
# 联机对战（简化流程：双方队伍在本地完成一场完整对战并记录胜负）
# ---------------------------------------------------------------------------

static func _link_battle_entry(mon_v, species_data: Dictionary) -> Dictionary:
    if not (mon_v is Dictionary):
        return {}
    var m := mon_v as Dictionary
    var sp := str(m.get("species", "")).to_upper().replace("SPECIES_", "")
    var rec: Dictionary = species_data.get(sp, {}) as Dictionary
    if rec.is_empty():
        return {}
    var entry := {
        "rec": rec, "species": sp, "level": clampi(int(m.get("level", 50)), 1, 100),
        "item": str(m.get("item", "NONE")), "nature": str(m.get("nature", "HARDY")),
    }
    if m.has("ability") and str(m.get("ability", "")) != "":
        entry["ability"] = str(m["ability"])
    if m.has("ivs") and m["ivs"] is Dictionary:
        entry["ivs"] = (m["ivs"] as Dictionary).duplicate(true)
    if m.has("moves") and m["moves"] is Array:
        var mv: Array = []
        for x in (m["moves"] as Array):
            var id := str(x.get("id", "") if x is Dictionary else x).to_upper()
            if id != "" and id != "NONE":
                mv.append(id)
        if not mv.is_empty():
            entry["moves"] = mv
    return entry


static func _link_read_chart() -> Dictionary:
    if not FileAccess.file_exists("res://data/type_chart.json"):
        return {}
    var f := FileAccess.open("res://data/type_chart.json", FileAccess.READ)
    if f == null:
        return {}
    var parsed = JSON.parse_string(f.get_as_text())
    f.close()
    if parsed is Dictionary and (parsed as Dictionary).get("chart", null) is Dictionary:
        return (parsed as Dictionary)["chart"]
    return {}


static func link_battle(gs_a: Dictionary, party_a: Array, gs_b: Dictionary, party_b: Array, moves_data: Dictionary, species_data: Dictionary, opts: Dictionary = {}) -> Dictionary:
    if party_a.is_empty() or party_b.is_empty():
        return {"ok": false, "error": "empty_party"}
    if moves_data.is_empty():
        return {"ok": false, "error": "no_moves"}
    var mode := str(opts.get("mode", "single")).to_lower()
    var max_turns := int(opts.get("max_turns", 120))
    var rng := RandomNumberGenerator.new()
    rng.seed = int(opts.get("seed", 12345))
    var chart_v = opts.get("chart", null)
    var chart: Dictionary = (chart_v as Dictionary) if chart_v is Dictionary else _link_read_chart()
    var rounds: Array = []
    var logs: Array = []
    var winner := ""
    if mode == "double" or mode == "doubles":
        var ta: Array = []
        var tb: Array = []
        for i in range(mini(2, party_a.size())):
            var ea := _link_battle_entry(party_a[i], species_data)
            if not ea.is_empty():
                ta.append(ea)
        for i in range(mini(2, party_b.size())):
            var eb := _link_battle_entry(party_b[i], species_data)
            if not eb.is_empty():
                tb.append(eb)
        if ta.size() != 2 or tb.size() != 2:
            return {"ok": false, "error": "need_two_mons"}
        var dbt: Dictionary = BattleSim2Script.new_battle(ta, tb, {"moves_data": moves_data, "chart": chart})
        if not bool(dbt.get("ok", false)):
            return {"ok": false, "error": str(dbt.get("reason", "battle"))}
        var dres: Dictionary = BattleSim2Script.simulate_battle(dbt, max_turns, rng)
        winner = str(dres.get("winner", ""))
        var dw := "draw" if winner == "" else winner
        rounds.append({"round": 1, "winner": dw, "turns": int(dres.get("turns", 0)), "finished": bool(dres.get("finished", false))})
        for ln in (dres.get("logs", []) as Array):
            logs.append(str(ln))
    else:
        var ia := 0
        var ib := 0
        var round_no := 0
        while ia < party_a.size() and ib < party_b.size() and round_no < 12:
            round_no += 1
            var ea2 := _link_battle_entry(party_a[ia], species_data)
            var eb2 := _link_battle_entry(party_b[ib], species_data)
            if ea2.is_empty():
                ia += 1
                continue
            if eb2.is_empty():
                ib += 1
                continue
            var bto: Dictionary = BattleSimScript.new_battle(ea2["rec"], ea2, eb2["rec"], eb2, {"moves_data": moves_data, "chart": chart})
            if not bool(bto.get("ok", false)):
                return {"ok": false, "error": str(bto.get("reason", "battle"))}
            var res: Dictionary = BattleSimScript.simulate_battle(bto, max_turns, rng)
            var w := str(res.get("winner", ""))
            if not bool(res.get("finished", false)):
                w = ""
            rounds.append({
                "round": round_no, "winner": w if w != "" else "draw", "turns": int(res.get("turns", 0)),
                "a_species": str(ea2.get("species", "")), "b_species": str(eb2.get("species", "")),
                "finished": bool(res.get("finished", false)),
            })
            logs.append("--- Round %d: %s vs %s ---" % [round_no, str(ea2.get("species", "")), str(eb2.get("species", ""))])
            for ln in (res.get("logs", []) as Array):
                logs.append(str(ln))
            if w == "a":
                ib += 1
            elif w == "b":
                ia += 1
            else:
                ia += 1
                ib += 1
        if ia >= party_a.size() and ib >= party_b.size():
            winner = "draw"
        elif ia >= party_a.size():
            winner = "b"
        elif ib >= party_b.size():
            winner = "a"
        else:
            winner = "draw"
    var ra: Dictionary = gs_a["records"] as Dictionary
    var rb: Dictionary = gs_b["records"] as Dictionary
    ra["link_battles"] = int(ra.get("link_battles", 0)) + 1
    rb["link_battles"] = int(rb.get("link_battles", 0)) + 1
    if winner == "a":
        ra["link_wins"] = int(ra.get("link_wins", 0)) + 1
        rb["link_losses"] = int(rb.get("link_losses", 0)) + 1
    elif winner == "b":
        rb["link_wins"] = int(rb.get("link_wins", 0)) + 1
        ra["link_losses"] = int(ra.get("link_losses", 0)) + 1
    return {
        "ok": true, "mode": "double" if mode.begins_with("double") else "single",
        "winner": winner, "rounds": rounds, "logs": logs,
        "records_a": {"wins": int(ra.get("link_wins", 0)), "losses": int(ra.get("link_losses", 0))},
        "records_b": {"wins": int(rb.get("link_wins", 0)), "losses": int(rb.get("link_losses", 0))},
    }


# ---------------------------------------------------------------------------
# 存档读写辅助（JSON 文件，user:// 或绝对路径）
#   - v2：顶层分区按原版 SaveBlock2 / SaveBlock1 / PokemonStorage / HallOfFame 组织
#     （overworld.system_save_game 生成），并保留顶层兼容镜像键。
#   - 校验：按原版 save.c::CalculateChecksum 口径（4 字节小端 u32 累加 + 高 16 位回卷）
#     计算 canonical JSON 的 u16 校验和，读档校验失败回退 .bak。
#   - 写入：先写 .tmp 再原子替换；覆盖前把上一份有效主存档复制为 .bak（原版双槽思想的简化）。
#   - 注意：仍为 JSON 语义快照，不是 GBA 128KiB 二进制 .sav 的 C 结构体逐字节镜像。
# ---------------------------------------------------------------------------

const SAVE_MAGIC := "HOENN_SAVE"
const SAVE_VERSION := 2
const SAVE_BACKUP_SUFFIX := ".bak"


static func save_dir() -> String:
    return "user://saves"


static func save_path(slot: int) -> String:
    return "%s/save_%d.json" % [save_dir(), slot]


static func _sort_json_value(v):
    if v is Dictionary:
        var d := v as Dictionary
        var keys: Array = d.keys()
        keys.sort()
        var out := {}
        for k in keys:
            out[str(k)] = _sort_json_value(d[k])
        return out
    if v is Array:
        var arr: Array = []
        for e in (v as Array):
            arr.append(_sort_json_value(e))
        return arr
    return v


## 按原版 src/save.c::CalculateChecksum 的 u16 校验口径计算文档校验和（末尾不足 4 字节补 0）。
static func save_checksum(doc: Dictionary) -> int:
    var body := doc.duplicate(true)
    body.erase("checksum")
    var bytes := JSON.stringify(_sort_json_value(body)).to_utf8_buffer()
    var total: int = 0
    var i := 0
    var n := bytes.size()
    while i < n:
        var b0 := int(bytes[i])
        var b1 := int(bytes[i + 1]) if i + 1 < n else 0
        var b2 := int(bytes[i + 2]) if i + 2 < n else 0
        var b3 := int(bytes[i + 3]) if i + 3 < n else 0
        var w := (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) & 0xFFFFFFFF
        total = (total + w) & 0xFFFFFFFF
        i += 4
    total = ((total >> 16) + total) & 0xFFFF
    return total


static func _read_save_file(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {"ok": false, "error": "not_found"}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {"ok": false, "error": "open_failed"}
    var txt := f.get_as_text()
    f.close()
    var parsed = JSON.parse_string(txt)
    if not (parsed is Dictionary):
        return {"ok": false, "error": "corrupt"}
    var doc := parsed as Dictionary
    if str(doc.get("magic", "")) != SAVE_MAGIC:
        return {"ok": false, "error": "bad_magic"}
    var ver := int(doc.get("version", 0))
    if ver > SAVE_VERSION:
        return {"ok": false, "error": "bad_version"}
    if ver >= 2:
        if not doc.has("checksum"):
            return {"ok": false, "error": "bad_checksum"}
        if int(doc.get("checksum", -1)) != save_checksum(doc):
            return {"ok": false, "error": "bad_checksum"}
    return {"ok": true, "data": doc, "bytes": txt.to_utf8_buffer().size()}


static func write_save(path: String, payload: Dictionary) -> Dictionary:
    var dir_path := path.get_base_dir()
    if dir_path != "":
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
    var bak := path + SAVE_BACKUP_SUFFIX
    var tmp := path + ".tmp"
    var prev_counter := 0
    var main_valid := false
    for pth in [path, bak]:
        var rp := _read_save_file(str(pth))
        if bool(rp.get("ok", false)):
            prev_counter = maxi(prev_counter, int((rp["data"] as Dictionary).get("counter", 0)))
            if str(pth) == path:
                main_valid = true
    var doc := payload.duplicate(true)
    doc["magic"] = SAVE_MAGIC
    doc["version"] = SAVE_VERSION
    doc["saved_at"] = Time.get_datetime_string_from_system()
    doc["counter"] = prev_counter + 1
    doc.erase("checksum")
    doc["checksum"] = save_checksum(doc)
    var txt := JSON.stringify(doc)
    var tf := FileAccess.open(tmp, FileAccess.WRITE)
    if tf == null:
        return {"ok": false, "error": "open_failed"}
    tf.store_string(txt)
    tf.close()
    # 覆盖前保留上一份有效主存档（若主存档损坏则不覆盖旧 .bak）
    if main_valid:
        var raw := FileAccess.get_file_as_string(path)
        var bf := FileAccess.open(bak, FileAccess.WRITE)
        if bf != null:
            bf.store_string(raw)
            bf.close()
    var gp := ProjectSettings.globalize_path(path)
    var gtmp := ProjectSettings.globalize_path(tmp)
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(gp)
    var err := DirAccess.rename_absolute(gtmp, gp)
    if err != OK:
        return {"ok": false, "error": "rename_failed"}
    return {"ok": true, "path": path, "bytes": txt.to_utf8_buffer().size(),
        "counter": int(doc["counter"]), "checksum": int(doc["checksum"])}


static func read_save(path: String) -> Dictionary:
    var r := _read_save_file(path)
    if bool(r.get("ok", false)):
        return r
    var bak := path + SAVE_BACKUP_SUFFIX
    if FileAccess.file_exists(bak):
        var b := _read_save_file(bak)
        if bool(b.get("ok", false)):
            b["from_backup"] = true
            b["fallback_error"] = str(r.get("error", ""))
            b["path"] = bak
            return b
    return r


static func delete_save(path: String) -> bool:
    var removed := false
    for pth in [path, path + SAVE_BACKUP_SUFFIX, path + ".tmp"]:
        if FileAccess.file_exists(str(pth)):
            if DirAccess.remove_absolute(ProjectSettings.globalize_path(str(pth))) == OK:
                removed = true
    return removed


static func list_saves(dir_path: String = "") -> Array:
    var d := dir_path if dir_path != "" else save_dir()
    var out: Array = []
    var seen_slots := {}
    var da := DirAccess.open(d)
    if da == null:
        return out
    for fn in da.get_files():
        if not fn.begins_with("save_") or not fn.ends_with(".json"):
            continue
        var fp := d.path_join(fn)
        var r := _read_save_file(fp)
        if bool(r.get("ok", false)):
            var data: Dictionary = r["data"] as Dictionary
            var slot_n := int(str(fn).replace("save_", "").replace(".json", ""))
            seen_slots[slot_n] = true
            out.append({
                "file": fn, "path": fp, "slot": slot_n,
                "saved_at": str(data.get("saved_at", "")), "player_name": str(data.get("player_name", "")),
                "map": str(data.get("map", "")), "play_time": str(data.get("play_time", "")),
                "counter": int(data.get("counter", 0)), "version": int(data.get("version", 1)),
                "has_backup": FileAccess.file_exists(fp + SAVE_BACKUP_SUFFIX),
                "has_sav": FileAccess.file_exists(sav_path_for(fp)),
                "sav_path": sav_path_for(fp), "from_sav": false,
            })
    # 仅存在原版卡带 .sav（没有对应 JSON）的槽也纳入列表（CONTINUE 可直接读取）
    for fn2 in da.get_files():
        if not fn2.begins_with("save_") or not fn2.ends_with(".sav"):
            continue
        var slot2 := int(str(fn2).replace("save_", "").replace(".sav", ""))
        if slot2 <= 0 or seen_slots.has(slot2):
            continue
        var sp := d.path_join(fn2)
        var sr := read_sav_file(sp)
        if not bool(sr.get("ok", false)):
            continue
        var jp := sav_path_for(sp).replace(".sav", ".json")
        var lim: Dictionary = (sr.get("data", {}) as Dictionary)
        var lpt: Dictionary = ((lim.get("SaveBlock2", {}) as Dictionary).get("play_time", {}) as Dictionary) \
            if ((lim.get("SaveBlock2", {}) as Dictionary).get("play_time") is Dictionary) else {}
        out.append({
            "file": jp.get_file(), "path": jp, "slot": slot2,
            "saved_at": "", "player_name": str(sr.get("player_name", "")),
            "map": str(sr.get("map", "")),
            "play_time": "%d:%02d" % [int(lpt.get("hours", 0)), int(lpt.get("minutes", 0))],
            "counter": int(sr.get("counter", 0)), "version": 2,
            "has_backup": false, "has_sav": true, "sav_path": sp, "from_sav": true,
        })
    out.sort_custom(func(a, b): return int(a["slot"]) < int(b["slot"]))
    return out


# ---------------------------------------------------------------------------
# 原版 GBA 卡带存档（128 KiB .sav）辅助与加密密钥
# ---------------------------------------------------------------------------
## 生成原版口径的 32 位非零 encryptionKey（src/load_save.c: (Random() << 16) + Random()）。
static func generate_encryption_key() -> int:
    var k := 0
    while k == 0:
        k = (((randi() & 0xFFFF) << 16) | (randi() & 0xFFFF)) & 0xFFFFFFFF
    return k


## JSON 存档对应的卡带 .sav 伴随路径（save_1.json → save_1.sav）。
static func sav_path_for(json_path: String) -> String:
    if json_path.to_lower().ends_with(".sav"):
        return json_path
    if json_path.to_lower().ends_with(".json"):
        return json_path.substr(0, json_path.length() - 5) + ".sav"
    return json_path + ".sav"


## 把 JSON 存档文档导出为原版 128 KiB .sav（原子写入：.tmp → 目标）。
static func write_sav_file(path: String, doc: Dictionary, opts: Dictionary = {}) -> Dictionary:
    var ex := SaveBinaryScript.export_sav(doc, opts)
    if not bool(ex.get("ok", false)):
        return ex
    var dir_path := path.get_base_dir()
    if dir_path != "":
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
    var tmp := path + ".tmp"
    var f := FileAccess.open(tmp, FileAccess.WRITE)
    if f == null:
        return {"ok": false, "error": "open_failed", "path": path}
    f.store_buffer(ex["bytes"] as PackedByteArray)
    f.close()
    var gp := ProjectSettings.globalize_path(path)
    var gtmp := ProjectSettings.globalize_path(tmp)
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(gp)
    if DirAccess.rename_absolute(gtmp, gp) != OK:
        return {"ok": false, "error": "rename_failed", "path": path}
    return {
        "ok": true, "path": path, "bytes": int(ex.get("size", 0)),
        "counter": int(ex.get("counter", 1)), "slot": int(ex.get("slot", 1)),
        "backup_slot": int(ex.get("backup_slot", 0)),
        "encryption_key": int(ex.get("encryption_key", 0)),
        "hof_written": bool(ex.get("hof_written", false)),
    }


## 读取原版 128 KiB .sav 并解码为 JSON 存档文档（含双槽校验 / 回退）。
static func read_sav_file(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {"ok": false, "error": "not_found", "path": path}
    var bytes := FileAccess.get_file_as_bytes(path)
    var imp := SaveBinaryScript.import_sav(bytes)
    imp["path"] = path
    imp["bytes"] = bytes.size()
    return imp


## 判断某路径是否存在可继续的有效存档（JSON 主/备 或 原版 .sav / 伴随 .sav）。
static func has_valid_save(path: String) -> bool:
    if path == "":
        return list_saves().size() > 0
    if path.to_lower().ends_with(".sav"):
        return bool(read_sav_file(path).get("ok", false))
    if bool(read_save(path).get("ok", false)):
        return true
    var sp := sav_path_for(path)
    if FileAccess.file_exists(sp):
        return bool(read_sav_file(sp).get("ok", false))
    return false


## 把原版 .sav 导入并落成项目 v2 JSON 存档文件（保持当前 slot 文件命名）。
static func import_sav_to_json(sav_path: String, json_path: String) -> Dictionary:
    var imp := read_sav_file(sav_path)
    if not bool(imp.get("ok", false)):
        return imp
    var doc: Dictionary = (imp["data"] as Dictionary).duplicate(true)
    doc["source"] = "gba_sav"
    var w := write_save(json_path, doc)
    w["import"] = {
        "counter": int(imp.get("counter", 0)), "sav_slot": int(imp.get("slot", 1)),
        "encryption_key": int(imp.get("encryption_key", 0)),
    }
    w["player_name"] = str(imp.get("player_name", ""))
    return w

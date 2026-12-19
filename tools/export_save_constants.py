#!/usr/bin/env python3
"""导出原版存档二进制互通所需常量：旗标 / 变量 / 游戏统计 / 地图组号。

用法：
  python3 tools/export_save_constants.py --src /tmp/pokeemerald --out data
输出 data/save_constants.json：
  flags:  FLAG_* -> 存档位编号（flags[] 位图下标，0..FLAGS_COUNT-1）
  vars:   VAR_*  -> 绝对编号（0x4000..0x40FF，存盘下标 = id - VARS_START）
  game_stats: GAME_STAT_* -> 下标
  trainers:  TRAINER_* -> 编号（战胜旗标位 = 0x500 + 编号）
  maps:   地图名（如 LittlerootTown） -> {"group": g, "num": n}
"""
import argparse
import json
import os
import re


def strip_comments(s):
    s = re.sub(r"/\*.*?\*/", "", s)
    s = re.sub(r"//.*", "", s)
    return s.strip()


def parse_defines(path, include_dir, defs, seen):
    rp = os.path.realpath(path)
    if rp in seen or not os.path.exists(path):
        return
    seen.add(rp)
    text = strip_comments(open(path, encoding="utf-8", errors="replace").read())
    for line in text.splitlines():
        m = re.match(r'\s*#\s*include\s+"([^"]+)"', line)
        if m:
            inc = os.path.join(include_dir, m.group(1))
            if not os.path.exists(inc):
                inc = os.path.join(include_dir, "pokeemerald", m.group(1))
            parse_defines(inc, include_dir, defs, seen)
            continue
        m = re.match(r"\s*#\s*define\s+([A-Za-z_]\w*)\s+(.+)$", line)
        if not m:
            continue
        name, expr = m.group(1), m.group(2).strip()
        if not expr:
            continue
        # 去除整型后缀（如 0x1u / 3UL）
        expr_norm = re.sub(r"\b(0x[0-9A-Fa-f]+|\d+)[uUlL]+\b", r"\1", expr)
        try:
            val = eval(expr_norm, {"__builtins__": {}}, dict(defs))
        except Exception:
            continue
        if isinstance(val, bool):
            val = int(val)
        if isinstance(val, int):
            defs[name] = val


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default="data")
    args = ap.parse_args()
    src = args.src
    inc = os.path.join(src, "include")
    defs = {}
    for hdr in ("constants/flags.h", "constants/vars.h", "constants/game_stat.h", "constants/opponents.h"):
        parse_defines(os.path.join(inc, hdr), inc, defs, set())
    flags = {}
    for k, v in defs.items():
        if k.startswith("FLAG_") and isinstance(v, int) and 0 <= v < 0x10000:
            flags[k] = v
    flags_count = defs.get("FLAGS_COUNT", 0)
    flags = {k: v for k, v in flags.items() if v < flags_count}
    vars_map = {}
    for k, v in defs.items():
        if k.startswith("VAR_") and isinstance(v, int) and 0x4000 <= v <= 0x40FF:
            vars_map[k] = v
    stats = {k: v for k, v in defs.items()
             if k.startswith("GAME_STAT_") and isinstance(v, int) and 0 <= v < 64}
    trainers = {k: v for k, v in defs.items()
                if k.startswith("TRAINER_") and not k.startswith("TRAINER_FLAG")
                and isinstance(v, int) and 0 <= v < defs.get("MAX_TRAINERS_COUNT", 864)}
    groups_path = os.path.join(src, "data/maps/map_groups.json")
    groups = json.load(open(groups_path, encoding="utf-8"))
    maps = {}
    for gi, gname in enumerate(groups["group_order"]):
        for mi, mname in enumerate(groups.get(gname, [])):
            if isinstance(mname, str):
                maps[mname] = {"group": gi, "num": mi}
    out = {
        "source": "pokeemerald include/constants/{flags,vars,game_stat}.h + data/maps/map_groups.json",
        "flags_count": flags_count,
        "flags": dict(sorted(flags.items())),
        "vars": dict(sorted(vars_map.items())),
        "game_stats": dict(sorted(stats.items())),
        "trainers": dict(sorted(trainers.items())),
        "maps": dict(sorted(maps.items())),
    }
    os.makedirs(args.out, exist_ok=True)
    p = os.path.join(args.out, "save_constants.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("save_constants:", len(flags), "flags /", len(vars_map), "vars /", len(stats), "stats /",
          len(trainers), "trainers /", len(maps), "maps ->", p)


if __name__ == "__main__":
    main()

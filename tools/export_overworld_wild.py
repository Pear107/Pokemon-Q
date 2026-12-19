#!/usr/bin/env python3
"""导出原版野生精灵分布与「可见精灵」放置数据。

原版 pokeemerald 的野生遇敌由 `src/data/wild_encounters.json` 定义（每张地图
land / water / rock_smash / fishing 四类槽位，槽位带等级区间与遭遇概率）。
本工具把分布变成地图上可看见的精灵实体：

1. `assets/gba/overworld/pokemon/<物种小写>.png`
   386 种宝可梦的菜单图标（32×64 两帧 32×32，索引色转 RGBA，索引 0 透明）。
   UNOWN 使用 `graphics/pokemon/unown/a/icon.png`（A 形态）。
2. `data/overworld/wild_spawns.json`
   对 116 张有遇敌表的地图，按原版槽位概率在该地图的遇敌格（草丛 / 沙地 /
   洞窟 / 灰烬草等陆地格，或可冲浪且可遇敌的水面格）上放置可见精灵：
   - land：12 个槽位各放 1 只（同地图不足时优先高概率槽位）；
   - water：5 个槽位各放 1 只，放在水面遇敌格；
   - fishing：old_rod / good_rod / super_rod 各取概率最高的 1 个槽位（共 3 只），
     优先放在与可行走陆地相邻的「岸边钓点」水格；完整 10 槽仍在原版表里；
   - rock_smash 只保留在表中，不放实体（碎岩是交互行为）。
   选位优先与已放置精灵保持切比雪夫距离 ≥ 3（32×32 图标不重叠），
   不足时放宽到 ≥ 2，最后才允许相邻，且同格不重复、避开事件与物件。
   放置使用按地图名固定的随机种子，坐标 / 等级可复现。

用法：python3 tools/export_overworld_wild.py --src /tmp/pokeemerald
"""
import argparse
import json
import random
import zlib
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

# 与 pokeemerald src/metatile_behavior.c 的 sTileBitAttributes 一致
LAND_ENCOUNTER_NAMES = [
    "MB_TALL_GRASS", "MB_LONG_GRASS", "MB_UNUSED_05", "MB_DEEP_SAND",
    "MB_CAVE", "MB_INDOOR_ENCOUNTER", "MB_ASHGRASS", "MB_FOOTPRINTS",
]
WATER_ENCOUNTER_NAMES = [
    "MB_POND_WATER", "MB_INTERIOR_DEEP_WATER", "MB_DEEP_WATER",
    "MB_OCEAN_WATER", "MB_SEAWEED", "MB_SEAWEED_NO_SURFACING",
]
SURFABLE_NAMES = [
    "MB_POND_WATER", "MB_INTERIOR_DEEP_WATER", "MB_DEEP_WATER", "MB_WATERFALL",
    "MB_SOOTOPOLIS_DEEP_WATER", "MB_OCEAN_WATER", "MB_NO_SURFACING",
    "MB_SEAWEED", "MB_SEAWEED_NO_SURFACING", "MB_EASTWARD_CURRENT",
    "MB_WESTWARD_CURRENT", "MB_NORTHWARD_CURRENT", "MB_SOUTHWARD_CURRENT",
    "MB_WATER_DOOR", "MB_WATER_SOUTH_ARROW_WARP", "MB_UNUSED_6F",
]

ROD_GROUPS = [("old_rod", 0, 2), ("good_rod", 2, 5), ("super_rod", 5, 10)]
SPARSE_DISTANCES = (3, 2, 0)  # 切比雪夫距离阈值：优先稀疏，逐步放宽


def parse_png_rgba(path: Path) -> Image.Image:
    """pokeemerald 索引色 PNG 转 RGBA（索引 0 透明，颜色取内嵌调色板）。"""
    im = Image.open(path).convert("P")
    pal = im.getpalette() or []
    rgba = Image.new("RGBA", im.size, (0, 0, 0, 0))
    src = im.load()
    dst = rgba.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            idx = src[x, y]
            if idx == 0:
                continue
            r = pal[idx * 3] if idx * 3 < len(pal) else 0
            g = pal[idx * 3 + 1] if idx * 3 + 1 < len(pal) else 0
            b = pal[idx * 3 + 2] if idx * 3 + 2 < len(pal) else 0
            dst[x, y] = (r, g, b, 255)
    return rgba


def export_icons(src: Path, out_dir: Path, species_keys):
    out_dir.mkdir(parents=True, exist_ok=True)
    missing = []
    for species in species_keys:
        name = species.lower()
        p = src / "graphics/pokemon" / name / "icon.png"
        if not p.exists() and name == "unown":
            p = src / "graphics/pokemon/unown/a/icon.png"
        if not p.exists():
            missing.append(species)
            continue
        rgba = parse_png_rgba(p)
        rgba.save(out_dir / f"{name}.png")
    return missing


def rng_for(*parts):
    return random.Random(zlib.crc32("|".join(str(p) for p in parts).encode("utf-8")))


def level_for(rng, mon):
    mn, mx = int(mon.get("min_level", 1)), int(mon.get("max_level", 1))
    if mx < mn:
        mn, mx = mx, mn
    return rng.randint(mn, mx) if mx > mn else mn


def expand_method(entries, method: str):
    """原版槽位表：每个槽位放 1 只（高概率槽位优先，小地图格子不足时先保留常见物种）。"""
    reqs = []
    for slot, mon in enumerate(entries or []):
        reqs.append({
            "species": str(mon["species"]),
            "slot": slot,
            "chance": int(mon.get("chance", 0)),
            "min_level": int(mon.get("min_level", 1)),
            "max_level": int(mon.get("max_level", 1)),
            "method": method,
            "rod": "",
        })
    reqs.sort(key=lambda r: (-r["chance"], r["slot"]))
    return reqs


def expand_fishing(fishing):
    """钓鱼：三档竿各取概率最高的一个槽位（完整 10 槽保留在原版表）。"""
    reqs = []
    groups = fishing.get("groups", {}) if isinstance(fishing, dict) else {}
    for rod, lo, hi in ROD_GROUPS:
        mons = list(enumerate(groups.get(rod, [])))
        if not mons:
            continue
        rel, mon = max(mons, key=lambda p: (int(p[1].get("chance", 0)), -p[0]))
        reqs.append({
            "species": str(mon["species"]),
            "slot": lo + rel,
            "chance": int(mon.get("chance", 0)),
            "min_level": int(mon.get("min_level", 1)),
            "max_level": int(mon.get("max_level", 1)),
            "method": "fishing",
            "rod": rod,
        })
    return reqs


def pick_sparse(cands, used, placed, preferred=None, rng=None):
    """从候选格中挑一个：优先离已有精灵远（32×32 图标不重叠），再放宽距离。

    每个距离阈值内取「最近距离最大」的格子（max-min 贪心），避免后面的精灵
    被挤在角落与已有精灵相邻。"""
    if rng is not None:
        rng.shuffle(cands)
    for min_d in SPARSE_DISTANCES:
        best = None
        best_score = -1
        for c in cands:
            if c in used:
                continue
            if preferred is not None and c not in preferred:
                continue
            if not placed:
                score = 999
            else:
                score = min(max(abs(c[0] - p[0]), abs(c[1] - p[1])) for p in placed)
            if min_d > 0 and score < min_d:
                continue
            if score > best_score:
                best_score = score
                best = c
        if best is not None:
            return best
    # 兜底：优先池里没有可用时，放宽到所有候选
    for c in cands:
        if c not in used:
            return c
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/overworld/pokemon"))
    ap.add_argument("--data", default=str(ROOT / "data/overworld/wild_spawns.json"))
    args = ap.parse_args()
    src = Path(args.src)
    out_dir = Path(args.out)

    data_dir = ROOT / "data"
    pokemon = json.loads((data_dir / "pokemon.json").read_text(encoding="utf-8"))
    species_keys = list(pokemon["species"].keys())
    missing_gfx = export_icons(src, out_dir, species_keys)
    print(f"[icons] 导出 {len(species_keys) - len(missing_gfx)} 张宝可梦图标，缺失 {len(missing_gfx)}：{missing_gfx[:8]}")

    wild_doc = json.loads((data_dir / "wild_encounters.json").read_text(encoding="utf-8"))
    wild = wild_doc["maps"]
    maps_by_id = {m["id"]: m for m in json.loads((data_dir / "maps_index.json").read_text(encoding="utf-8"))["maps"]}
    attrs = json.loads((data_dir / "overworld/attributes.json").read_text(encoding="utf-8"))
    beh = attrs["behaviors"]
    ts = attrs["tilesets"]
    land_ids = {beh[n] for n in LAND_ENCOUNTER_NAMES if n in beh}
    water_ids = {beh[n] for n in WATER_ENCOUNTER_NAMES if n in beh}
    surf_ids = {beh[n] for n in SURFABLE_NAMES if n in beh}

    def behavior_at(data, x, y):
        w = int(data["width"])
        mt = int(data["metatiles"][y * w + x])
        if mt < 512:
            t = ts["primary"].get(data.get("primary"))
            idx = mt
        else:
            t = ts["secondary"].get(data.get("secondary"))
            idx = mt - 512
        if t and idx < len(t["behavior"]):
            return int(t["behavior"][idx])
        return -1

    out_maps = {}
    stats = {"land": 0, "water": 0, "fishing": 0, "total": 0, "maps": 0, "truncated": 0}
    skipped = []
    for map_id in sorted(wild.keys()):
        table = wild[map_id]
        mi = maps_by_id.get(map_id)
        if mi is None:
            skipped.append({"map_id": map_id, "reason": "no map file"})
            continue
        data = json.loads((data_dir / "maps" / f"{mi['name']}.json").read_text(encoding="utf-8"))
        w, h = int(data["width"]), int(data["height"])
        cells = data["metatiles"]
        cols = data["collisions"]
        elevs = data["elevations"]
        excluded = set()
        for key, ptkey in [("object_events", ""), ("warp_events", ""), ("coord_events", ""), ("bg_events", "")]:
            for ev in data.get(key, []) or []:
                try:
                    excluded.add((int(ev.get("x", -1)), int(ev.get("y", -1))))
                except Exception:
                    pass
        land_cells = []
        water_cells = []
        for y in range(h):
            for x in range(w):
                i = y * w + x
                if int(cols[i]) != 0 or (x, y) in excluded:
                    continue
                b = behavior_at(data, x, y)
                if b in land_ids:
                    land_cells.append((x, y))
                elif b in water_ids and b in surf_ids:
                    water_cells.append((x, y))

        spawns = []
        used = set()

        placed_coords = []

        # ---- 陆地 ----
        land_reqs = expand_method((table.get("land_mons") or {}).get("mons"), "land")
        rng = rng_for(map_id, "land")
        cand = list(land_cells)
        if land_reqs and cand:
            for req in land_reqs:
                spot = pick_sparse(list(cand), used, placed_coords, None, rng)
                if spot is None:
                    stats["truncated"] += 1
                    continue
                x, y = spot
                used.add((x, y))
                placed_coords.append((x, y))
                level = level_for(rng_for(map_id, "land_lv", req["slot"], x, y), req)
                spawns.append({
                    "species": req["species"], "method": "land", "slot": req["slot"],
                    "chance": req["chance"], "rod": "", "level": level,
                    "min_level": req["min_level"], "max_level": req["max_level"],
                    "x": x, "y": y, "elevation": int(elevs[y * w + x]),
                })
        elif land_reqs and not cand:
            skipped.append({"map_id": map_id, "name": mi["name"], "method": "land", "reason": f"no land encounter cells ({len(land_reqs)} slots pending)"})

        # ---- 水面 / 钓鱼（共用水面格）----
        water_mons = table.get("water_mons")
        water_reqs = expand_method((water_mons or {}).get("mons"), "water") if water_mons else []
        fish_reqs = expand_fishing(table.get("fishing_mons") or {}) if table.get("fishing_mons") else []
        rng_w = rng_for(map_id, "water")
        water_avail = list(water_cells)
        rng_w.shuffle(water_avail)
        if water_reqs or fish_reqs:
            if not water_avail:
                skipped.append({"map_id": map_id, "name": mi["name"], "method": "water", "reason": f"no water encounter cells ({len(water_reqs)} water + {len(fish_reqs)} fishing pending)"})
            else:
                # 岸边钓点：四邻有可行走陆地格的水格
                def is_land_walk(nx, ny):
                    if nx < 0 or ny < 0 or nx >= w or ny >= h:
                        return False
                    i2 = ny * w + nx
                    if int(cols[i2]) != 0:
                        return False
                    b2 = behavior_at(data, nx, ny)
                    return b2 not in surf_ids
                shore_set = {c for c in water_avail if any(is_land_walk(*n) for n in ((c[0] + 1, c[1]), (c[0] - 1, c[1]), (c[0], c[1] + 1), (c[0], c[1] - 1)))}
                non_shore = [c for c in water_avail if c not in shore_set]

                def place_water(req):
                    pref = None
                    pool_src = list(water_avail)
                    if req["method"] == "fishing" and shore_set:
                        pref = shore_set
                    elif req["method"] == "water" and non_shore:
                        pool_src = list(non_shore)
                    spot = pick_sparse(pool_src, used, placed_coords, pref, rng_w)
                    if spot is None:
                        return False
                    x, y = spot
                    used.add(spot)
                    placed_coords.append(spot)
                    level = level_for(rng_for(map_id, req["method"] + "_lv", req["slot"], x, y), req)
                    spawns.append({
                        "species": req["species"], "method": req["method"], "slot": req["slot"],
                        "chance": req["chance"], "rod": req["rod"], "level": level,
                        "min_level": req["min_level"], "max_level": req["max_level"],
                        "x": x, "y": y, "elevation": int(elevs[y * w + x]),
                    })
                    return True

                # 水面遇敌优先（常见度优先），之后钓鱼
                for req in water_reqs + fish_reqs:
                    if not place_water(req):
                        stats["truncated"] += 1

        # 排序：方法（land → water → fishing），再按 y,x
        order = {"land": 0, "water": 1, "fishing": 2}
        spawns.sort(key=lambda s: (order.get(s["method"], 9), s["y"], s["x"]))
        for i, s in enumerate(spawns):
            s["index"] = i
        c_land = sum(1 for s in spawns if s["method"] == "land")
        c_water = sum(1 for s in spawns if s["method"] == "water")
        c_fish = sum(1 for s in spawns if s["method"] == "fishing")
        stats["land"] += c_land
        stats["water"] += c_water
        stats["fishing"] += c_fish
        stats["total"] += len(spawns)
        stats["maps"] += 1
        out_maps[mi["name"]] = {
            "map_id": map_id,
            "land_cells": len(land_cells),
            "water_cells": len(water_cells),
            "stats": {"land": c_land, "water": c_water, "fishing": c_fish, "total": len(spawns)},
            "spawns": spawns,
        }

    doc = {
        "version": 1,
        "source": "pokeemerald src/data/wild_encounters.json + map metatiles",
        "icon_dir": "assets/gba/overworld/pokemon",
        "icon_size": [32, 32],
        "icon_frames": 2,
        "encounter_tiles": {
            "land": sorted(land_ids),
            "water": sorted(water_ids),
            "surfable": sorted(surf_ids),
            "land_names": LAND_ENCOUNTER_NAMES,
            "water_names": WATER_ENCOUNTER_NAMES,
        },
        "rates": wild_doc.get("encounter_rates", {}),
        "stats": stats,
        "skipped": skipped,
        "maps": out_maps,
    }
    Path(args.data).write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[spawns] 地图 {stats['maps']} 张，放置 {stats['total']} 只（陆地 {stats['land']} / 水面 {stats['water']} / 钓鱼 {stats['fishing']}），截断 {stats['truncated']}")
    for sk in skipped:
        print("  [skip]", sk)


if __name__ == "__main__":
    main()

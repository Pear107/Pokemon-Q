#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""将 pokeemerald（宝可梦绿宝石 美版 BPEE 反编译工程）的地图与数据导出为 Godot 工程可直接读取的格式。

用法:
    python3 tools/export_pokeemerald.py --src /path/to/pokeemerald --out data

导出内容:
    data/atlases/<tileset>.png       每个 tileset 的 16x16 元瓦片图集（16 列）
    data/atlases.json                图集元数据（列数、元瓦片数量、主/副 tileset 表）
    data/layouts.json                地图布局（尺寸、tileset、边框、碰撞块数据位置）
    data/maps_index.json             地图索引（列表用）
    data/maps/<MAP_NAME>.json        单张地图完整数据（块数据 base64 + 事件 + 连接）
    data/wild_encounters.json        野生宝可梦遭遇表
    data/trainers.json               训练家与队伍
    data/names.json                  物种 / 招式 / 道具 / 训练家职业名称表
    data/scripts/index.json          事件脚本元信息：指令表（宏签名 / opcode / 展开）、移动动作表、文件索引
    data/scripts/scripts.json        事件脚本：标签 -> 指令列表（宏调用的源码级表示）
    data/scripts/movements.json      移动脚本：标签 -> 动作列表
    data/scripts/texts.json          文本：标签 -> 字符串（保留 \n \p \l 与 {PLAYER} 等控制码）
    data/scripts/tables.json         地图脚本表（map_script / map_script_2）与数据表标签

用法补充:
    python3 tools/export_pokeemerald.py --src /path/to/pokeemerald --out data --only scripts
    仅重新导出事件脚本（约 1–2 秒，不重渲染图集）。
"""

import argparse
import base64
import json
import os
import re
import shutil
import struct
import sys
from pathlib import Path

from PIL import Image

NUM_METATILES_PRIMARY = 512
ATLAS_COLS = 16
METATILE_SIZE = 16

# ---------------------------------------------------------------------------
# 基础工具
# ---------------------------------------------------------------------------


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def strip_comment(line: str) -> str:
    return re.sub(r"//.*$", "", line)


def parse_jasc_pal(path: Path):
    """解析 JASC-PAL 调色板文本，返回 [(r,g,b), ...] 16 色。"""
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    colors = []
    for line in lines[3:]:
        parts = line.strip().split()
        if len(parts) == 3 and all(p.isdigit() for p in parts):
            colors.append((int(parts[0]), int(parts[1]), int(parts[2])))
    if len(colors) < 16:
        colors += [(0, 0, 0)] * (16 - len(colors))
    return colors[:16]


def parse_maps_metatile_dirs(src: Path):
    """从 src/data/tilesets/metatiles.h 解析 gMetatiles_X -> 相对目录。"""
    text = read_text(src / "src/data/tilesets/metatiles.h")
    mapping = {}
    pattern = re.compile(
        r"gMetatiles_(\w+)\[\]\s*=\s*INCBIN_U16\(\"data/tilesets/(primary|secondary)/([^/]+)/metatiles\.bin\"\)"
    )
    for m in pattern.finditer(text):
        mapping[m.group(1)] = (m.group(2), m.group(3))
    return mapping


# ---------------------------------------------------------------------------
# Tileset 渲染：tiles.png(4bpp 索引) + palettes/*.pal + metatiles.bin -> 图集
# ---------------------------------------------------------------------------
#
# GBA 图块规则：
#   * 瓦片编号 0-511 来自主 tileset，512-1023 来自副 tileset（取 tid - 512）。
#   * 调色板 0-5 来自主 tileset，6-12 来自副 tileset（同一份图集里合并）。
#   * 每个元瓦片 16 字节 = 8 个 u16：前 4 个为底层、后 4 个为顶层，
#     每层 2x2 个 8x8 瓦片；u16 内：bit0-9 瓦片号、bit10/11 翻转、bit12-15 调色板。
#   * 元瓦片 0-511 来自主 tileset，512+ 来自副 tileset，因此需要按
#     (主 tileset, 副 tileset) 组合渲染图集。


class TilesetRes:
    """单个 primary / secondary tileset 的图形资源（瓦片索引、调色板、元瓦片数据）。"""

    def __init__(self, directory: Path, name: str = "", meta_path: Path = None):
        self.dir = directory
        self.name = name if name else directory.name
        meta_path = meta_path if meta_path is not None else directory / "metatiles.bin"
        if not meta_path.exists():
            raise FileNotFoundError(f"缺少 metatiles.bin: {meta_path}")
        self.metas = meta_path.read_bytes()
        self.meta_count = len(self.metas) // 16
        img = Image.open(directory / "tiles.png").convert("P")
        self.tiles_idx = list(img.getdata())
        self.tiles_w = img.width
        self.tiles_h = img.height
        self.tile_count = (self.tiles_w // 8) * (self.tiles_h // 8)
        self.palettes = []
        pal_dir = directory / "palettes"
        for i in range(16):
            fp = pal_dir / f"{i:02d}.pal"
            if fp.exists():
                self.palettes.append(parse_jasc_pal(fp))
            else:
                self.palettes.append([(0, 0, 0)] * 16)


_tile_cache = {}
_meta_cache = {}


def _tile_rgba(primary: TilesetRes, secondary: TilesetRes, tile_id: int, pal_idx: int) -> Image.Image:
    # 瓦片图来自主/副 tileset（按 tile_id 是否 >=512），调色板 0-5 取主、6+ 取副
    ts_key = primary.name if tile_id < 512 else secondary.name
    pal_key = primary.name if pal_idx < 6 else secondary.name
    cache_key = (ts_key, pal_key, tile_id, pal_idx)
    return _tile_rgba_cached(cache_key, primary, secondary, tile_id, pal_idx)


def _tile_rgba_cached(key, primary, secondary, tile_id, pal_idx):
    cached = _tile_cache.get(key)
    if cached is not None:
        return cached
    ts = primary if tile_id < 512 else secondary
    local_id = tile_id if tile_id < 512 else tile_id - 512
    pal_source = primary if pal_idx < 6 else secondary
    pal = pal_source.palettes[pal_idx & 0xF]
    img = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
    if 0 <= local_id < ts.tile_count:
        px = img.load()
        tx = (local_id % 16) * 8
        ty = (local_id // 16) * 8
        for y in range(8):
            row = (ty + y) * ts.tiles_w
            for x in range(8):
                ci = ts.tiles_idx[row + tx + x] & 0xF
                if ci == 0:
                    continue
                r, g, b = pal[ci]
                px[x, y] = (r, g, b, 255)
    _tile_cache[key] = img
    return img


def render_metatile(primary: TilesetRes, secondary: TilesetRes, meta_id: int) -> Image.Image:
    """渲染组合图集里的第 meta_id 个元瓦片（<512 主，>=512 副）。"""
    key = (primary.name, secondary.name, meta_id)
    cached = _meta_cache.get(key)
    if cached is not None:
        return cached
    src = primary if meta_id < 512 else secondary
    idx = meta_id if meta_id < 512 else meta_id - 512
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    if 0 <= idx < src.meta_count:
        base = idx * 16
        for layer in range(2):
            for i, (dx, dy) in enumerate(((0, 0), (8, 0), (0, 8), (8, 8))):
                off = base + (layer * 4 + i) * 2
                entry = src.metas[off] | (src.metas[off + 1] << 8)
                tile_id = entry & 0x3FF
                hflip = bool(entry & 0x400)
                vflip = bool(entry & 0x800)
                pal = (entry >> 12) & 0xF
                tile = _tile_rgba(primary, secondary, tile_id, pal)
                if hflip:
                    tile = tile.transpose(Image.FLIP_LEFT_RIGHT)
                if vflip:
                    tile = tile.transpose(Image.FLIP_TOP_BOTTOM)
                img.alpha_composite(tile, (dx, dy))
    _meta_cache[key] = img
    return img


def render_pair_atlas(primary: TilesetRes, secondary: TilesetRes) -> Image.Image:
    """渲染 (主, 副) 组合图集：0-511 主元瓦片，512+ 副元瓦片。"""
    total = NUM_METATILES_PRIMARY + secondary.meta_count
    cols = ATLAS_COLS
    rows = (total + cols - 1) // cols
    atlas = Image.new("RGBA", (cols * METATILE_SIZE, rows * METATILE_SIZE), (0, 0, 0, 0))
    for i in range(total):
        atlas.paste(render_metatile(primary, secondary, i),
                    ((i % cols) * METATILE_SIZE, (i // cols) * METATILE_SIZE))
    return atlas


def find_ts_key(ts_names, kind, name):
    if name in ts_names:
        return name
    norm = name.replace("_", "").lower()
    for k in ts_names:
        if k.replace("_", "").lower() == norm:
            return k
    return None


def load_tilesets(src: Path):
    res = {"primary": {}, "secondary": {}}
    for kind in ("primary", "secondary"):
        root = src / "data/tilesets" / kind
        if not root.exists():
            continue
        for d in sorted(os.listdir(root)):
            full = root / d
            if not full.is_dir():
                continue
            meta = full / "metatiles.bin"
            if not meta.exists():
                continue
            if (full / "tiles.png").exists():
                res[kind][d] = TilesetRes(full, d, meta)
            # 同一 tileset 下的变体目录（如 secret_base/<variant>：共享父级 metatiles.bin，
            # 只有自己的 tiles.png 与 palettes）
            for sub in sorted(os.listdir(full)):
                sub_dir = full / sub
                if sub_dir.is_dir() and (sub_dir / "tiles.png").exists() and not (sub_dir / "metatiles.bin").exists():
                    res[kind][f"{d}_{sub}"] = TilesetRes(sub_dir, f"{d}_{sub}", meta)
    return res


def render_tilesets(src: Path, out_dir: Path, layouts_raw, ts_res):
    """按布局用到的 (主, 副) 组合渲染图集，返回 atlases.json 结构与 pair 映射。"""
    atlas_dir = out_dir / "atlases"
    atlas_dir.mkdir(parents=True, exist_ok=True)
    p_names = list(ts_res["primary"].keys())
    s_names = list(ts_res["secondary"].keys())

    pairs = []
    seen = set()
    for l in layouts_raw:
        p_name = str(l.get("primary_tileset", "")).replace("gTileset_", "")
        s_name = str(l.get("secondary_tileset", "")).replace("gTileset_", "")
        pk = find_ts_key(p_names, "primary", p_name)
        sk = find_ts_key(s_names, "secondary", s_name)
        if pk is None or sk is None:
            continue
        key = f"{pk}__{sk}"
        if key in seen:
            continue
        seen.add(key)
        pairs.append((key, pk, sk))

    out = {
        "columns": ATLAS_COLS,
        "metatile_size": METATILE_SIZE,
        "primary_metatiles": NUM_METATILES_PRIMARY,
        "pairs": {},
    }
    for key, pk, sk in pairs:
        p_res = ts_res["primary"][pk]
        s_res = ts_res["secondary"][sk]
        atlas = render_pair_atlas(p_res, s_res)
        atlas.save(atlas_dir / f"{key}.png")
        out["pairs"][key] = {
            "image": f"atlases/{key}.png",
            "columns": ATLAS_COLS,
            "primary": pk,
            "secondary": sk,
            "primary_count": p_res.meta_count,
            "secondary_count": s_res.meta_count,
            "count": NUM_METATILES_PRIMARY + s_res.meta_count,
        }
    print(f"  [pairs] 渲染组合图集 {len(out['pairs'])} 个")
    return out


# ---------------------------------------------------------------------------
# 地图数据导出
# ---------------------------------------------------------------------------


def decode_blocks(raw: bytes, width: int, height: int):
    """解析 layout 的 map.bin，返回 (块列表, 碰撞列表, 高度列表, 元瓦片列表)。"""
    need = width * height
    vals = struct.unpack("<%dH" % (len(raw) // 2), raw[: (len(raw) // 2) * 2])
    vals = list(vals[:need])
    while len(vals) < need:
        vals.append(0)
    blocks = []
    collisions = []
    elevations = []
    metatiles = []
    for v in vals:
        blocks.append(v)
        metatiles.append(v & 0x3FF)
        collisions.append(1 if (v & 0x400) else 0)
        elevations.append((v >> 12) & 0xF)
    return blocks, metatiles, collisions, elevations


def export_maps(src: Path, out_dir: Path, atlases):
    layouts_raw = json.loads(read_text(src / "data/layouts/layouts.json"))["layouts"]
    layouts = {l["id"]: l for l in layouts_raw}

    maps_dir = out_dir / "maps"
    maps_dir.mkdir(parents=True, exist_ok=True)

    maps_index = []
    layouts_out = {}
    skipped = []
    used_pairs = set()

    for l in layouts_raw:
        p_name = str(l.get("primary_tileset", "")).replace("gTileset_", "")
        s_name = str(l.get("secondary_tileset", "")).replace("gTileset_", "")
        # 名称（CamelCase）-> 目录（下划线小写）：忽略下划线与大小写比较
        def find_key(kind, name):
            table = atlases["pairs"]
            candidates = {}
            for k, v in table.items():
                candidates[v[kind]] = v[kind]
            if name in candidates:
                return name
            norm = name.replace("_", "").lower()
            for k in candidates:
                if k.replace("_", "").lower() == norm:
                    return k
            return None

        p_key = find_key("primary", p_name)
        s_key = find_key("secondary", s_name)
        if p_key is None or s_key is None:
            skipped.append((l["id"], p_name, s_name))
            continue
        pair_key = f"{p_key}__{s_key}"
        if pair_key not in atlases["pairs"]:
            skipped.append((l["id"], pair_key, "no atlas"))
            continue
        used_pairs.add(pair_key)

        block_path = src / l["blockdata_filepath"]
        raw = block_path.read_bytes()
        width, height = int(l["width"]), int(l["height"])
        border_path = src / l.get("border_filepath", "")
        border = []
        if border_path.exists():
            br = border_path.read_bytes()
            border = list(struct.unpack("<%dH" % (len(br) // 2), br))

        layouts_out[l["id"]] = {
            "id": l["id"],
            "name": l.get("name", l["id"]),
            "width": width,
            "height": height,
            "primary": p_key,
            "secondary": s_key,
            "atlas": pair_key,
            "border": border,
            "cells": width * height,
        }

    # 逐张地图导出
    map_files = sorted((src / "data/maps").glob("*/map.json"))
    for mf in map_files:
        try:
            m = json.loads(read_text(mf))
        except Exception as e:  # noqa: BLE001
            skipped.append((mf.parent.name, "json", str(e)))
            continue
        lid = m.get("layout", "")
        if lid not in layouts_out:
            skipped.append((m.get("id", mf.parent.name), lid, "missing layout/tileset"))
            continue
        lay = layouts_out[lid]
        width, height = lay["width"], lay["height"]
        raw = (src / layouts_raw[[x["id"] for x in layouts_raw].index(lid)]["blockdata_filepath"]).read_bytes()
        blocks, metatiles, collisions, elevations = decode_blocks(raw, width, height)
        # 块数据以 base64(u16 LE) 存储；同时提供可读的 metatile / collision 列表便于测试与调试
        block_u16 = struct.pack("<%dH" % len(blocks), *blocks)

        obj_events = []
        for o in (m.get("object_events") or []):
            obj_events.append({
                "graphics_id": o.get("graphics_id", ""),
                "x": int(o.get("x", 0)),
                "y": int(o.get("y", 0)),
                "elevation": int(o.get("elevation", 3)),
                "movement_type": o.get("movement_type", ""),
                "movement_range_x": int(o.get("movement_range_x", 0)),
                "movement_range_y": int(o.get("movement_range_y", 0)),
                "trainer_type": o.get("trainer_type", ""),
                "trainer_sight_or_berry_tree_id": str(o.get("trainer_sight_or_berry_tree_id", "0")),
                "script": o.get("script", "0x0"),
                "flag": o.get("flag", "0"),
                "local_id": o.get("local_id", ""),
            })
        warps = []
        for w in (m.get("warp_events") or []):
            warps.append({
                "x": int(w.get("x", 0)),
                "y": int(w.get("y", 0)),
                "elevation": int(w.get("elevation", 0)),
                "dest_map": w.get("dest_map", ""),
                "dest_warp_id": str(w.get("dest_warp_id", "0")),
            })
        triggers = []
        for c in (m.get("coord_events") or []):
            triggers.append({
                "type": c.get("type", "trigger"),
                "x": int(c.get("x", 0)),
                "y": int(c.get("y", 0)),
                "elevation": int(c.get("elevation", 0)),
                "var": c.get("var", ""),
                "var_value": str(c.get("var_value", "0")),
                "script": c.get("script", ""),
            })
        bg_events = []
        for b in (m.get("bg_events") or []):
            bg_events.append({
                "type": b.get("type", "sign"),
                "x": int(b.get("x", 0)),
                "y": int(b.get("y", 0)),
                "elevation": int(b.get("elevation", 0)),
                "player_facing_dir": b.get("player_facing_dir", ""),
                "script": b.get("script", ""),
                "item": b.get("item", ""),
                "flag": b.get("flag", ""),
            })

        payload = {
            "id": m.get("id", mf.parent.name),
            "name": m.get("name", mf.parent.name),
            "layout": lid,
            "width": width,
            "height": height,
            "primary": lay["primary"],
            "secondary": lay["secondary"],
            "atlas": lay["atlas"],
            "music": m.get("music", ""),
            "region_map_section": m.get("region_map_section", ""),
            "weather": m.get("weather", ""),
            "map_type": m.get("map_type", ""),
            "requires_flash": bool(m.get("requires_flash", False)),
            "allow_cycling": bool(m.get("allow_cycling", False)),
            "allow_escaping": bool(m.get("allow_escaping", False)),
            "allow_running": bool(m.get("allow_running", False)),
            "show_map_name": bool(m.get("show_map_name", False)),
            "battle_scene": m.get("battle_scene", ""),
            "connections": m.get("connections") or [],
            "border": lay["border"],
            "blockdata": base64.b64encode(block_u16).decode("ascii"),
            "metatiles": metatiles,
            "collisions": collisions,
            "elevations": elevations,
            "object_events": obj_events,
            "warp_events": warps,
            "coord_events": triggers,
            "bg_events": bg_events,
        }
        fname = re.sub(r"[^A-Za-z0-9_\-]", "_", payload["name"])
        payload["file"] = f"maps/{fname}.json"
        (maps_dir / f"{fname}.json").write_text(
            json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8"
        )
        maps_index.append({
            "id": payload["id"],
            "name": payload["name"],
            "layout": lid,
            "width": width,
            "height": height,
            "primary": lay["primary"],
            "secondary": lay["secondary"],
            "atlas": lay["atlas"],
            "file": payload["file"],
            "map_type": payload["map_type"],
            "weather": payload["weather"],
            "music": payload["music"],
            "region_map_section": payload["region_map_section"],
            "objects": len(obj_events),
            "warps": len(warps),
            "triggers": len(triggers),
            "signs": len(bg_events),
            "collisions": sum(collisions),
        })

    maps_index.sort(key=lambda x: x["name"])
    (out_dir / "maps_index.json").write_text(
        json.dumps({"count": len(maps_index), "maps": maps_index}, ensure_ascii=False, indent=1),
        encoding="utf-8",
    )
    (out_dir / "layouts.json").write_text(
        json.dumps(layouts_out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出地图 {len(maps_index)} 张，布局 {len(layouts_out)} 个，跳过 {len(skipped)} 个")
    for s in skipped[:8]:
        print("    跳过:", s)
    return maps_index, layouts_out, used_pairs


# ---------------------------------------------------------------------------
# 野生遭遇表
# ---------------------------------------------------------------------------


def export_wild_encounters(src: Path, out_dir: Path, species_names):
    raw = json.loads(read_text(src / "src/data/wild_encounters.json"))
    group = raw["wild_encounter_groups"][0]
    fields = {f["type"]: f for f in group.get("fields", [])}
    rates = {k: v.get("encounter_rates", []) for k, v in fields.items()}

    def sp_info(const_name):
        sid = str(const_name).replace("SPECIES_", "")
        return {"species": sid, "name": species_names.get(sid, sid)}

    maps_out = {}
    for enc in group.get("encounters", []):
        mid = enc.get("map", "")
        if not mid:
            continue
        entry = {"map": mid, "base_label": enc.get("base_label", "")}
        for ftype in ("land_mons", "water_mons", "rock_smash_mons"):
            data = enc.get(ftype)
            if not data:
                continue
            mon_list = data.get("mons", [])
            slots = []
            rate_table = rates.get(ftype, [])
            for i, mon in enumerate(mon_list):
                info = sp_info(mon.get("species", ""))
                info["min_level"] = int(mon.get("min_level", 1))
                info["max_level"] = int(mon.get("max_level", 1))
                info["chance"] = rate_table[i] if i < len(rate_table) else 0
                slots.append(info)
            entry[ftype] = {"rate": int(data.get("encounter_rate", 0)), "mons": slots}
        fishing = enc.get("fishing_mons")
        if fishing:
            f_rate = rates.get("fishing_mons", [])
            mon_list = fishing.get("mons", [])
            groups = fields.get("fishing_mons", {}).get("groups", {})
            f_out = {"rate": int(fishing.get("encounter_rate", 0)), "groups": {}}
            for gname, indexes in groups.items():
                slots = []
                for idx in indexes:
                    if idx < len(mon_list):
                        mon = mon_list[idx]
                        info = sp_info(mon.get("species", ""))
                        info["min_level"] = int(mon.get("min_level", 1))
                        info["max_level"] = int(mon.get("max_level", 1))
                        info["chance"] = f_rate[idx] if idx < len(f_rate) else 0
                        slots.append(info)
                f_out["groups"][gname] = slots
            entry["fishing_mons"] = f_out
        maps_out[mid] = entry

    out = {
        "encounter_rates": rates,
        "count": len(maps_out),
        "maps": maps_out,
    }
    (out_dir / "wild_encounters.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出野生遭遇表：{len(maps_out)} 张地图")
    return out


# ---------------------------------------------------------------------------
# 名称表（物种 / 招式 / 道具 / 训练家职业）
# ---------------------------------------------------------------------------


def parse_constant_defines(path: Path, prefix: str):
    """解析 #define PREFIX_X N 或 enum { PREFIX_X, ... } 形式的常量，返回 {去掉前缀的 id: 数值}。"""
    out = {}
    if not path.exists():
        return out
    text = read_text(path)
    for line in text.splitlines():
        m = re.match(r"^\s*#define\s+(" + re.escape(prefix) + r"[A-Z0-9_]+)\s+(0x[0-9A-Fa-f]+|\d+)\b", line)
        if m:
            out[m.group(1)[len(prefix):]] = int(m.group(2), 0)
    # enum 形式：按出现顺序编号（道具等常量使用 enum，并可能另有 #define X 0xFFFF 之类的哨兵）
    enum_out = {}
    idx = 0
    in_enum = False
    for raw_line in text.splitlines():
        line = strip_comment(raw_line).strip()
        if not in_enum and line.startswith("enum") and "{" in line:
            in_enum = True
            line = line.split("{", 1)[1]
        if not in_enum:
            continue
        has_end = "}" in line
        if has_end:
            line = line.split("}", 1)[0]
        for token in line.split(","):
            token = token.strip()
            if not token:
                continue
            m = re.match(r"^" + re.escape(prefix) + r"([A-Z0-9_]+)$", token)
            if m:
                enum_out[m.group(1)] = idx
                idx += 1
        if has_end:
            in_enum = False
    merged = dict(enum_out)
    for k, v in out.items():
        if k in merged or k == "LIST_END":
            continue
        merged[k] = v
    # 别名：#define ITEM_TM_FOCUS_PUNCH ITEM_TM01 这类映射（反复解析直到稳定）
    aliases = {}
    for line in text.splitlines():
        m = re.match(r"^\s*#define\s+(" + re.escape(prefix) + r"[A-Z0-9_]+)\s+(" + re.escape(prefix) + r"[A-Z0-9_]+)\s*$", line)
        if m:
            a, b = m.group(1)[len(prefix):], m.group(2)[len(prefix):]
            if a != b:
                aliases[a] = b
    for _ in range(3):
        changed = False
        for a, b in aliases.items():
            if a not in merged and b in merged:
                merged[a] = merged[b]
                changed = True
        if not changed:
            break
    return merged


def parse_name_table(path: Path, prefix: str):
    """解析 [PREFIX_X] = _("NAME") 形式的名称表，返回 {去掉前缀的 id: 名称}。"""
    out = {}
    if not path.exists():
        return out
    pattern = re.compile(r"\[" + re.escape(prefix) + r"([A-Z0-9_]+)\]\s*=\s*_\(\"([^\"]*)\"\)")
    for m in pattern.finditer(read_text(path)):
        out[m.group(1)] = m.group(2)
    return out


def export_names(src: Path, out_dir: Path):
    species_ids = parse_constant_defines(src / "include/constants/species.h", "SPECIES_")
    species_names = parse_name_table(src / "src/data/text/species_names.h", "SPECIES_")
    move_ids = parse_constant_defines(src / "include/constants/moves.h", "MOVE_")
    move_names = parse_name_table(src / "src/data/text/move_names.h", "MOVE_")
    class_names = parse_name_table(src / "src/data/text/trainer_class_names.h", "TRAINER_CLASS_")
    item_ids = parse_constant_defines(src / "include/constants/items.h", "ITEM_")

    # 道具名称与价格来自 src/data/items.h 的 [ITEM_X] = { ... } 条目
    items_text = read_text(src / "src/data/items.h")
    item_names = {}
    item_prices = {}
    for m in re.finditer(r"\[ITEM_([A-Z0-9_]+)\]\s*=\s*\{(.*?)\n    \}", items_text, re.S):
        key, body = m.group(1), m.group(2)
        # 以 .itemId 为准（如 [ITEM_TM_FOCUS_PUNCH] 的 itemId 为 ITEM_TM01）
        idm = re.search(r"\.itemId\s*=\s*ITEM_([A-Z0-9_]+)", body)
        if idm:
            key = idm.group(1)
        nm = re.search(r"\.name\s*=\s*_\(\"([^\"]*)\"\)", body)
        if nm:
            item_names[key] = nm.group(1)
        pm = re.search(r"\.price\s*=\s*(\d+)", body)
        if pm:
            item_prices[key] = int(pm.group(1))

    out = {
        "species": {k: {"id": species_ids.get(k, 0), "name": species_names.get(k, k)} for k in species_names},
        "species_ids": species_ids,
        "moves": {k: {"id": move_ids.get(k, 0), "name": move_names.get(k, k)} for k in move_names},
        "items": {
            k: {"id": item_ids.get(k, 0), "name": item_names.get(k, k), "price": item_prices.get(k, 0)}
            for k in item_names
        },
        "trainer_classes": class_names,
    }
    (out_dir / "names.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(
        f"  名称表：物种 {len(out['species'])} / 招式 {len(out['moves'])} / 道具 {len(out['items'])} / 职业 {len(class_names)}"
    )
    return out


# ---------------------------------------------------------------------------
# GBA 字符集映射（charmap.txt）
# ---------------------------------------------------------------------------

# string_util.c 中 sTextControlCodeLengths（参数个数，不含 FC 与码字节）
CTRL_ARGS = {
    "NAME_END": 0, "COLOR": 1, "HIGHLIGHT": 1, "SHADOW": 1,
    "COLOR_HIGHLIGHT_SHADOW": 3, "PALETTE": 1, "FONT": 1, "RESET_FONT": 0,
    "PAUSE": 1, "PAUSE_UNTIL_PRESS": 0, "WAIT_SE": 0, "PLAY_BGM": 2,
    "ESCAPE": 1, "SHIFT_RIGHT": 1, "SHIFT_DOWN": 1, "FILL_WINDOW": 0,
    "PLAY_SE": 2, "CLEAR": 1, "SKIP_TO": 1, "CLEAR_TO": 1,
    "MIN_LETTER_SPACING": 1, "JPN": 0, "ENG": 0,
    "PAUSE_MUSIC": 0, "RESUME_MUSIC": 0,
}

# 游戏文本中使用的 F0/FD 占位符（不取 B_* 战斗占位符，避免与 FD 01-0D 冲突）
PLACEHOLDER_NAMES = [
    "PLAYER", "STR_VAR_1", "STR_VAR_2", "STR_VAR_3", "KUN", "RIVAL",
    "VERSION", "AQUA", "MAGMA", "ARCHIE", "MAXIE", "KYOGRE", "GROUDON",
]

COLOR_CONST_NAMES = [
    "TRANSPARENT", "WHITE", "DARK_GRAY", "LIGHT_GRAY", "RED", "LIGHT_RED",
    "GREEN", "LIGHT_GREEN", "BLUE", "LIGHT_BLUE",
    "DYNAMIC_COLOR1", "DYNAMIC_COLOR2", "DYNAMIC_COLOR3",
    "DYNAMIC_COLOR4", "DYNAMIC_COLOR5", "DYNAMIC_COLOR6",
]

FONT_CONST_NAMES = ["FONT_SMALL", "FONT_NORMAL", "FONT_SHORT", "FONT_NARROW", "FONT_SMALL_NARROW"]

# 单字节（或无字符映射的）命名文本符号，用于解码时还原为 {NAME}
NAMED_SINGLE_SYMBOLS = ["UP_ARROW", "DOWN_ARROW", "LEFT_ARROW", "RIGHT_ARROW"]

# 多字节命名文本符号（按最长匹配解码）
NAMED_MULTI_SYMBOLS = ["PKMN", "POKEBLOCK"]

# 同一字节对应多个字符时，按此优先级选择解码字符
_SPECIAL_LATIN = "…“”‘’–—·¥×"


def _strip_charmap_comment(raw: str) -> str:
    in_quote = False
    i = 0
    while i < len(raw):
        c = raw[i]
        if c == "'":
            if in_quote and i > 0 and raw[i - 1] == "\\":
                pass
            else:
                in_quote = not in_quote
        elif c == "@" and not in_quote:
            return raw[:i]
        i += 1
    return raw


def _char_rank(ch: str) -> int:
    o = ord(ch)
    if o < 128:
        return 0
    if o <= 0xFF or ch in _SPECIAL_LATIN:
        return 1
    return 2


def load_charmap(src: Path) -> dict:
    """解析 pokeemerald/charmap.txt 并生成可编解码的字符映射表。"""
    chars: dict = {}
    escapes: dict = {}
    constants: dict = {}
    for raw in read_text(src / "charmap.txt").splitlines():
        line = _strip_charmap_comment(raw).strip()
        if not line:
            continue
        if line.startswith("'"):
            if line.startswith("'\\"):
                key = line[2]
                rest = line[3:]
                target = escapes if key in ("n", "p", "l") else chars
            else:
                key = line[1]
                rest = line[2:]
                target = chars
            eq = rest.find("=")
            if eq < 0:
                continue
            target[key] = rest[eq + 1:].strip().replace(" ", "").upper()
        else:
            m = re.match(r"^([A-Za-z0-9_]+)\s*=\s*(.+)$", line)
            if m:
                constants[m.group(1)] = m.group(2).strip().replace(" ", "").upper()

    # 反向字符表：过滤控制字节，按优先级消解同字节多字符冲突
    decode_chars: dict = {}
    decode_rank: dict = {}
    skip_bytes = {"FA", "FB", "FC", "FD", "FE", "FF", "F9", "F7", "F8"}
    for ch, hx in chars.items():
        if len(hx) != 2 or hx in skip_bytes:
            continue
        rank = _char_rank(ch)
        if hx not in decode_chars or rank < decode_rank[hx]:
            decode_chars[hx] = ch
            decode_rank[hx] = rank

    placeholders = {}
    for nm in PLACEHOLDER_NAMES:
        v = constants.get(nm, "")
        if len(v) == 4 and v.startswith("FD"):
            placeholders[v[2:]] = nm

    named_symbols = {}
    for nm, v in constants.items():
        if len(v) == 4 and v.startswith("F9"):
            named_symbols.setdefault(v, nm)
    for nm in NAMED_SINGLE_SYMBOLS:
        v = constants.get(nm, "")
        if len(v) == 2:
            named_symbols[v] = nm
    multi_symbols = {}
    for nm in NAMED_MULTI_SYMBOLS:
        v = constants.get(nm, "")
        if len(v) > 2:
            multi_symbols[v] = nm

    color_names = {}
    for nm in COLOR_CONST_NAMES:
        v = constants.get(nm, "")
        if len(v) == 2:
            color_names[v] = nm

    font_names = {}
    for nm in FONT_CONST_NAMES:
        v = constants.get(nm, "")
        if len(v) == 6 and v.startswith("FC06"):
            font_names[v[4:]] = nm

    control_codes = {}
    for nm, nargs in CTRL_ARGS.items():
        v = constants.get(nm, "")
        if len(v) == 4 and v.startswith("FC"):
            control_codes[v[2:]] = {"name": nm, "args": nargs}

    return {
        "source": "pokeemerald charmap.txt",
        "counts": {
            "chars": len(chars), "escapes": len(escapes),
            "constants": len(constants), "control_codes": len(control_codes),
            "placeholders": len(placeholders),
        },
        "chars": chars,
        "escapes": escapes,
        "constants": constants,
        "decode_chars": decode_chars,
        "placeholders": placeholders,
        "named_symbols": named_symbols,
        "multi_symbols": multi_symbols,
        "control_codes": control_codes,
        "color_names": color_names,
        "font_names": font_names,
        "terminator": "FF",
    }


def encode_gba_text(text: str, cmap: dict) -> bytes:
    """把源码文本编码为 GBA 字符字节（保留 $ 终止符映射为 FF）。"""
    out = bytearray()
    chars = cmap["chars"]
    escapes = cmap["escapes"]
    constants = cmap["constants"]
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "\\":
            if i + 1 >= n:
                raise ValueError("dangling backslash")
            nxt = text[i + 1]
            hx = escapes.get(nxt)
            if hx is None and nxt in ('"', "\\"):
                hx = chars.get(nxt)
            if hx is None:
                raise ValueError(f"unknown escape \\{nxt}")
            out += bytes.fromhex(hx)
            i += 2
            continue
        if ch == "{":
            j = text.find("}", i)
            if j < 0:
                raise ValueError("unclosed brace")
            inner = text[i + 1:j].strip()
            if not inner:
                raise ValueError("empty brace")
            for tok in inner.split():
                hx = constants.get(tok)
                if hx is not None:
                    out += bytes.fromhex(hx)
                    continue
                if tok[:2] in ("0x", "0X"):
                    digits = tok[2:]
                    size = {2: 1, 4: 2, 8: 4}.get(len(digits))
                    if size is None:
                        raise ValueError(f"bad hex literal {tok}")
                    val = int(digits, 16)
                elif tok.isdigit():
                    val = int(tok, 10)
                    size = 4 if val >= 0x10000 else (2 if val >= 0x100 else 1)
                else:
                    raise ValueError(f"unknown constant {tok}")
                out += val.to_bytes(size, "little")
            i = j + 1
            continue
        hx = chars.get(ch)
        if hx is None:
            raise ValueError(f"unknown char U+{ord(ch):04X} {ch!r}")
        out += bytes.fromhex(hx)
        i += 1
    return bytes(out)


def _format_gba_ctrl(name: str, args: list, cmap: dict) -> str:
    if not args:
        return "{" + name + "}"
    if name in ("COLOR", "HIGHLIGHT", "SHADOW"):
        val = cmap["color_names"].get(f"{args[0]:02X}")
        return "{" + name + " " + (val if val else str(args[0])) + "}"
    if name == "COLOR_HIGHLIGHT_SHADOW":
        parts = [cmap["color_names"].get(f"{a:02X}", str(a)) for a in args]
        return "{" + name + " " + " ".join(parts) + "}"
    if name == "FONT":
        val = cmap["font_names"].get(f"{args[0]:02X}")
        return "{" + (val if val else "FONT " + str(args[0])) + "}"
    if name in ("PLAY_BGM", "PLAY_SE") and len(args) == 2:
        return "{" + name + " " + str(args[0] | (args[1] << 8)) + "}"
    return "{" + name + " " + " ".join(str(a) for a in args) + "}"


def decode_gba_text(data: bytes, cmap: dict) -> str:
    """把 GBA 字符字节解码为源码文本形式（不追加结尾 $，遇 FF 停止）。"""
    out: list = []
    i = 0
    n = len(data)
    decode_chars = cmap["decode_chars"]
    syms = cmap["named_symbols"]
    placeholders = cmap["placeholders"]
    control_codes = cmap["control_codes"]
    multi = sorted(
        ((bytes.fromhex(hx), nm) for hx, nm in cmap.get("multi_symbols", {}).items()),
        key=lambda kv: len(kv[0]),
        reverse=True,
    )
    while i < n:
        b = data[i]
        if b == 0xFF:
            break
        if b == 0xFE:
            out.append("\\n")
            i += 1
            continue
        if b == 0xFB:
            out.append("\\p")
            i += 1
            continue
        if b == 0xFA:
            out.append("\\l")
            i += 1
            continue
        if b == 0xFD and i + 1 < n:
            key = f"{data[i + 1]:02X}"
            out.append("{" + placeholders.get(key, "CTRL_" + key) + "}")
            i += 2
            continue
        if b == 0xFC and i + 1 < n:
            code = f"{data[i + 1]:02X}"
            info = control_codes.get(code)
            if info is not None:
                nargs = info["args"]
                args = list(data[i + 2:i + 2 + nargs])
                i += 2 + nargs
                out.append(_format_gba_ctrl(info["name"], args, cmap))
            else:
                out.append("{CTRL_" + code + "}")
                i += 2
            continue
        if b == 0xF9 and i + 1 < n:
            nm = syms.get(f"F9{data[i + 1]:02X}")
            if nm:
                out.append("{" + nm + "}")
                i += 2
                continue
        hx = f"{b:02X}"
        nm = syms.get(hx)
        if nm:
            out.append("{" + nm + "}")
            i += 1
            continue
        matched = None
        for raw, name in multi:
            if data[i:i + len(raw)] == raw:
                matched = (name, len(raw))
                break
        if matched is not None:
            out.append("{" + matched[0] + "}")
            i += matched[1]
            continue
        ch = decode_chars.get(hx)
        if ch is not None:
            out.append(ch)
            i += 1
            continue
        out.append("\\x%02X" % b)
        i += 1
    return "".join(out)


def export_charmap(src: Path, out_dir: Path) -> dict:
    cmap = load_charmap(src)
    (out_dir / "charmap.json").write_text(
        json.dumps(cmap, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print(
        f"  字符表：字符 {cmap['counts']['chars']} / 转义 {len(cmap['escapes'])} / 常量 {cmap['counts']['constants']}"
        f" / 控制码 {len(cmap['control_codes'])} / 解码字符 {len(cmap['decode_chars'])}"
    )
    return cmap


# ---------------------------------------------------------------------------
# 宝可梦详细数据与招式参数
# ---------------------------------------------------------------------------

TYPE_DISPLAY = {
    "NORMAL": "NORMAL", "FIGHTING": "FIGHTING", "FLYING": "FLYING", "POISON": "POISON",
    "GROUND": "GROUND", "ROCK": "ROCK", "BUG": "BUG", "GHOST": "GHOST", "STEEL": "STEEL",
    "MYSTERY": "???", "FIRE": "FIRE", "WATER": "WATER", "GRASS": "GRASS",
    "ELECTRIC": "ELECTRIC", "PSYCHIC": "PSYCHIC", "ICE": "ICE", "DRAGON": "DRAGON",
    "DARK": "DARK",
}


def _type_display(token: str) -> str:
    key = token.strip()
    if key.startswith("TYPE_"):
        key = key[5:]
    return TYPE_DISPLAY.get(key, key)


# 第 3 世代按属性划分物理 / 特殊（变化招式由威力 0 判定）
PHYSICAL_TYPES = {
    "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
}
SPECIAL_TYPES = {
    "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK",
}

MOVE_FLAG_FIELDS = {
    "FLAG_MAKES_CONTACT": "contact",
    "FLAG_PROTECT_AFFECTED": "protect",
    "FLAG_MAGIC_COAT_AFFECTED": "magic_coat",
    "FLAG_SNATCH_AFFECTED": "snatch",
    "FLAG_MIRROR_MOVE_AFFECTED": "mirror_move",
    "FLAG_KINGS_ROCK_AFFECTED": "kings_rock",
}

# include/battle.h MOVE_TARGET_* → (短名, 中文说明)
MOVE_TARGET_CN = {
    "selected": ("单体", "选择对方一只宝可梦"),
    "depends": ("视招式", "目标由具体招式决定"),
    "user_or_selected": ("自身或单体", "可选择自身或对方一只宝可梦"),
    "random": ("随机", "随机选择一个目标"),
    "both": ("对手全体", "对方场上所有宝可梦"),
    "user": ("自身", "作用于使用者自身"),
    "foes_and_ally": ("全场", "场上所有宝可梦（含同伴）"),
    "opponents_field": ("对手场地", "作用于对方场地"),
}

# include/constants/battle_move_effects.h EFFECT_* → 中文机制说明（198 种实招效果）
MOVE_EFFECT_CN = {
    "absorb": "回复造成伤害的 50% HP",
    "accuracy_down": "降低目标命中 1 级",
    "accuracy_down_hit": "攻击并降低目标命中 1 级",
    "accuracy_up": "提升自身命中 1 级",
    "accuracy_up_2": "大幅提升自身命中 2 级",
    "all_stats_up_hit": "攻击并提升自身全部能力 1 级",
    "always_hit": "必定命中",
    "assist": "随机使用队友的招式",
    "attack_down": "降低目标攻击 1 级",
    "attack_down_2": "大幅降低目标攻击 2 级",
    "attack_down_hit": "攻击并降低目标攻击 1 级",
    "attack_up": "提升自身攻击 1 级",
    "attack_up_2": "大幅提升自身攻击 2 级",
    "attack_up_hit": "攻击并提升自身攻击 1 级",
    "attract": "使异性目标着迷",
    "baton_pass": "替换出场并传递能力变化",
    "beat_up": "队伍成员依次攻击",
    "belly_drum": "消耗 HP 将攻击提升至最大",
    "bide": "蓄力 2 回合后返还期间受到的伤害",
    "blaze_kick": "高会心一击率，可能使目标灼伤",
    "brick_break": "攻击并破坏反射壁 / 光墙",
    "bulk_up": "提升自身攻击与防御 1 级",
    "burn_hit": "攻击并可能使目标灼伤",
    "calm_mind": "提升自身特攻与特防 1 级",
    "camouflage": "变为当前地形对应的属性",
    "charge": "蓄力一回合提升特攻",
    "confuse": "使目标混乱",
    "confuse_hit": "攻击并使目标混乱",
    "conversion": "变为自身已会招式的属性",
    "conversion_2": "变为上次受击招式的属性",
    "cosmic_power": "提升自身防御与特防 1 级",
    "counter": "双倍返还本回合受到的物理伤害",
    "curse": "幽灵：消耗 HP 施加诅咒；其他：攻击防御 +1、速度 -1",
    "defense_curl": "提升自身防御 1 级，强化滚动",
    "defense_down": "降低目标防御 1 级",
    "defense_down_2": "大幅降低目标防御 2 级",
    "defense_down_hit": "攻击并降低目标防御 1 级",
    "defense_up": "提升自身防御 1 级",
    "defense_up_2": "大幅提升自身防御 2 级",
    "defense_up_hit": "攻击并提升自身防御 1 级",
    "destiny_bond": "被击倒时令攻击者同归于尽",
    "disable": "暂时封住目标最近使用的招式",
    "double_edge": "高威力，反弹 1/3 造成的伤害",
    "double_hit": "连续攻击 2 次",
    "dragon_dance": "提升自身攻击与速度 1 级",
    "dragon_rage": "固定造成 40 点伤害",
    "dream_eater": "只能对睡眠目标使用，回复一半伤害",
    "earthquake": "攻击场上所有宝可梦",
    "encore": "迫使目标重复最近使用的招式",
    "endeavor": "将目标 HP 削减至与自身相同",
    "endure": "本回合至少保留 1 HP",
    "eruption": "剩余 HP 越多威力越大",
    "evasion_down": "降低目标闪避 1 级",
    "evasion_up": "提升自身闪避 1 级",
    "explosion": "攻击全场后自身倒下",
    "facade": "自身中毒 / 麻痹 / 灼伤时威力翻倍",
    "fake_out": "先制攻击并使目标畏缩（仅首回合有效）",
    "false_swipe": "至少为目标保留 1 HP",
    "flail": "剩余 HP 越少威力越大",
    "flatter": "提升目标特攻 1 级并使其混乱",
    "flinch_hit": "攻击并可能使目标畏缩",
    "flinch_minimize_hit": "攻击并可能使目标畏缩；目标变小后威力翻倍",
    "focus_energy": "提高会心一击率",
    "focus_punch": "先蓄力一回合再攻击",
    "follow_me": "吸引对手本回合攻击自己",
    "foresight": "使幽灵属性可被一般 / 格斗命中",
    "freeze_hit": "攻击并可能使目标冰冻",
    "frustration": "亲密度越低威力越大",
    "fury_cutter": "连续命中时威力递增",
    "future_sight": "两回合后造成伤害",
    "grudge": "被击倒时消耗攻击者招式的全部 PP",
    "gust": "对飞行 / 浮空目标威力翻倍",
    "hail": "降下冰雹 5 回合",
    "haze": "清除双方能力变化",
    "heal_bell": "治愈全队异常状态",
    "helping_hand": "提升同伴本回合造成的伤害",
    "hidden_power": "威力与属性随个体值变化",
    "high_critical": "高会心一击率",
    "hit": "普通攻击，无追加效果",
    "imprison": "封住目标与自身都会的招式",
    "ingrain": "扎根每回合回复 HP，无法替换出场",
    "knock_off": "攻击并打落目标道具",
    "leech_seed": "寄生目标，每回合吸取 HP",
    "level_damage": "造成等同于自身等级的伤害",
    "light_screen": "5 回合内减半受到的特殊伤害",
    "lock_on": "下一招必定命中",
    "low_kick": "目标越重威力越大",
    "magic_coat": "反弹本回合受到的变化招式",
    "magnitude": "随机威力攻击全场",
    "mean_look": "使目标无法逃跑或替换",
    "memento": "自身倒下并大幅降低目标攻防",
    "metronome": "随机使出任意招式",
    "mimic": "复制目标最近使用的招式",
    "minimize": "大幅提升自身闪避 2 级",
    "mirror_coat": "双倍返还本回合受到的特殊伤害",
    "mirror_move": "使用目标最近使用的招式",
    "mist": "5 回合内防止能力被降低",
    "moonlight": "回复 HP，效果随天气变化",
    "morning_sun": "回复 HP，效果随天气变化",
    "mud_sport": "5 回合内降低电属性威力",
    "multi_hit": "连续攻击 2–5 次",
    "nature_power": "根据地形变为对应招式",
    "nightmare": "睡眠目标每回合损失 1/4 HP",
    "ohko": "一击必杀",
    "overheat": "强力攻击后降低自身特攻 2 级",
    "pain_split": "平分双方当前 HP",
    "paralyze": "使目标麻痹",
    "paralyze_hit": "攻击并可能使目标麻痹",
    "pay_day": "攻击并拾取金币",
    "perish_song": "3 回合后场上宝可梦倒下",
    "poison": "使目标中毒",
    "poison_fang": "攻击并可能使目标中毒或剧毒",
    "poison_hit": "攻击并可能使目标中毒",
    "poison_tail": "高会心一击率，可能使目标中毒",
    "present": "随机造成伤害或回复目标 HP",
    "protect": "本回合免受攻击",
    "psych_up": "复制目标的能力变化",
    "psywave": "随机造成自身等级 0.5–1.5 倍的伤害",
    "pursuit": "追击替换出场的宝可梦时威力翻倍",
    "quick_attack": "必定先制攻击",
    "rage": "受到攻击后提升攻击",
    "rain_dance": "降下大雨 5 回合",
    "rampage": "连续攻击 2–3 回合后陷入混乱",
    "rapid_spin": "攻击并解除寄生种子 / 束缚",
    "razor_wind": "蓄力一回合后攻击全场",
    "recharge": "攻击后下一回合无法行动",
    "recoil": "反弹 1/4 造成的伤害",
    "recoil_if_miss": "未命中时反弹 HP",
    "recycle": "回收已使用的道具",
    "reflect": "5 回合内减半受到的物理伤害",
    "refresh": "治愈自身中毒 / 麻痹 / 灼伤",
    "rest": "睡眠 2 回合并回满 HP",
    "restore_hp": "回复自身 50% HP",
    "return": "亲密度越高威力越大",
    "revenge": "本回合受到攻击后威力翻倍",
    "roar": "结束野生战斗或迫使目标替换出场",
    "role_play": "复制目标特性",
    "rollout": "连续 5 回合攻击，威力递增",
    "safeguard": "5 回合内免疫异常状态",
    "sandstorm": "扬起沙暴 5 回合",
    "secret_power": "追加效果随地形变化",
    "semi_invulnerable": "蓄力一回合后攻击，蓄力时无法被命中",
    "sketch": "永久复制目标招式",
    "skill_swap": "交换双方特性",
    "skull_bash": "蓄力提升防御后攻击",
    "sky_attack": "蓄力一回合后攻击，命中时可能使目标畏缩",
    "sky_uppercut": "可命中飞行 / 浮空目标",
    "sleep": "使目标睡眠",
    "sleep_talk": "睡眠中随机使用自身招式",
    "smellingsalt": "攻击麻痹目标威力翻倍并治愈其麻痹",
    "snatch": "夺取目标本回合的变化招式",
    "snore": "睡眠中使用，造成伤害并可能使目标畏缩",
    "softboiled": "回复自身 50% HP（可在场外使用）",
    "solar_beam": "蓄力一回合后攻击，晴天无需蓄力",
    "sonicboom": "固定造成 20 点伤害",
    "special_attack_down_hit": "攻击并降低目标特攻 1 级",
    "special_attack_up": "提升自身特攻 1 级",
    "special_attack_up_2": "大幅提升自身特攻 2 级",
    "special_defense_down_2": "大幅降低目标特防 2 级",
    "special_defense_down_hit": "攻击并降低目标特防 1 级",
    "special_defense_up_2": "提升自身特防 2 级",
    "speed_down": "降低目标速度 1 级",
    "speed_down_2": "大幅降低目标速度 2 级",
    "speed_down_hit": "攻击并降低目标速度 1 级",
    "speed_up_2": "提升自身速度 2 级",
    "spikes": "在对方场地撒下尖刺",
    "spit_up": "吐出吞下的能量，层数越多威力越大",
    "spite": "减少目标最近使用招式的 PP",
    "splash": "没有效果",
    "stockpile": "吞下能量强化吐吐 / 吞咽（最多 3 层）",
    "substitute": "消耗 1/4 HP 制造替身",
    "sunny_day": "放晴 5 回合",
    "super_fang": "削减目标一半当前 HP",
    "superpower": "强力攻击后降低自身攻击与防御 1 级",
    "swagger": "提升目标攻击 2 级并使其混乱",
    "swallow": "吞下能量回复 HP，层数越多回复越多",
    "synthesis": "回复 HP，晴天效果更强",
    "taunt": "3 回合内禁止目标使用变化招式",
    "teeter_dance": "使场上所有宝可梦混乱",
    "teleport": "从战斗中逃走",
    "thaw_hit": "攻击并解冻自身，可能使目标灼伤",
    "thief": "攻击并偷取目标道具",
    "thunder": "可能使目标麻痹，雨天必定命中",
    "tickle": "降低目标攻击与防御 1 级",
    "torment": "禁止目标连续使用同一招式",
    "toxic": "使目标变为剧毒状态",
    "transform": "变身为目标的样子",
    "trap": "束缚目标数回合",
    "tri_attack": "随机附加灼伤 / 麻痹 / 冰冻",
    "trick": "交换双方道具",
    "triple_kick": "连续踢击 2–3 次，威力递增",
    "twineedle": "连续攻击 2 次，可能使目标中毒",
    "twister": "攻击并可能使目标畏缩；击落浮空目标时威力翻倍",
    "uproar": "连续攻击 2–3 回合，期间全场无法入睡",
    "vital_throw": "必定命中",
    "water_sport": "5 回合内降低火属性威力",
    "weather_ball": "属性与威力随天气变化",
    "will_o_wisp": "使目标灼伤",
    "wish": "下回合回复 HP",
    "yawn": "下一回合使目标睡眠",
}


def _move_damage_class(power: int, mtype: str) -> str:
    if power == 0:
        return "status"
    if mtype in PHYSICAL_TYPES:
        return "physical"
    return "special"


def _parse_cries(src: Path, out_dir: Path, species_ids: dict):
    """解析叫声表（sound/cry_tables.inc + src/data/pokemon/cry_ids.h），拷贝 wav 到 data/cries/。"""
    cry_dir = src / "sound/direct_sound_samples/cries"
    cry_map = {}
    cry_ids_path = src / "src/data/pokemon/cry_ids.h"
    if cry_ids_path.exists():
        for m in re.finditer(r"\[SPECIES_([A-Z0-9_]+)\s*-\s*277\]\s*=\s*(\d+)", read_text(cry_ids_path)):
            cry_map[m.group(1)] = int(m.group(2))

    out_cry_dir = out_dir / "cries"
    out_cry_dir.mkdir(parents=True, exist_ok=True)
    copied = 0
    cries = {}
    for key, sid in species_ids.items():
        if key.startswith("OLD_UNOWN"):
            continue
        wav_name = key.lower() + ".wav"
        wav_src = cry_dir / wav_name
        if not wav_src.exists():
            continue
        dst = out_cry_dir / wav_name
        if not dst.exists() or dst.stat().st_size != wav_src.stat().st_size:
            shutil.copy2(wav_src, dst)
            copied += 1
        # SpeciesToCryId 语义：1..251 直接用物种编号；252..276（旧版未知图腾）用 201；
        # 277 起（丰缘新增）查 gSpeciesIdToCryId 表（1 基编号）
        if sid <= 251:
            cid = sid
        elif sid <= 276:
            cid = 201
        else:
            cid = cry_map.get(key, 0)
        cries[key] = {
            "id": cid,
            "file": "cries/" + wav_name,
            "bytes": wav_src.stat().st_size,
        }
    # 源目录中未被任何物种引用的 wav（unused_265.wav / unused_268.wav）也一并拷贝
    extra = 0
    total_wav = 0
    if cry_dir.exists():
        for wav_src in sorted(cry_dir.glob("*.wav")):
            total_wav += 1
            dst = out_cry_dir / wav_src.name
            if not dst.exists() or dst.stat().st_size != wav_src.stat().st_size:
                shutil.copy2(wav_src, dst)
                extra += 1
    print(f"  导出叫声 {len(cries)} 条，拷贝 {copied + extra} 个 wav 到 data/cries/（目录共 {total_wav} 个 wav，含未引用 {total_wav - len(cries)} 个）")
    return cries


def _parse_forms(src: Path):
    """整理游戏内的形态差异：飘浮泡泡（天气 4 形态）、代欧奇希斯（绿宝石固定速度形态）、
    未知图腾（28 字母）、晃晃斑（斑点由性格值决定）。"""
    forms = {}
    types_map = {"NORMAL": "NORMAL", "SUNNY": "FIRE", "RAINY": "WATER", "SNOWY": "ICE"}
    weather_trigger = {"NORMAL": "none", "SUNNY": "sun", "RAINY": "rain", "SNOWY": "hail"}
    cast_items = []
    for label in ("NORMAL", "SUNNY", "RAINY", "SNOWY"):
        cast_items.append({
            "key": label,
            "name": label,
            "types": [types_map[label]],
            "weather": weather_trigger[label],
            "sprite": "graphics/pokemon/castform/" + label.lower(),
        })
    forms["CASTFORM"] = {
        "kind": "weather",
        "ability": "FORECAST",
        "items": cast_items,
    }

    # 代欧奇希斯：绿宝石固定为速度形态，种族值来自 src/pokemon.c sDeoxysBaseStats
    deoxys_stats = {}
    ptext = read_text(src / "src/pokemon.c")
    dm = re.search(r"sDeoxysBaseStats\[\]\s*=\s*\{(.*?)\};", ptext, re.S)
    if dm:
        for sm in re.finditer(r"\[(STAT_[A-Z]+)\]\s*=\s*(\d+)", dm.group(1)):
            deoxys_stats[sm.group(1)] = int(sm.group(2))
    stat_key = {
        "STAT_HP": "hp", "STAT_ATK": "attack", "STAT_DEF": "defense",
        "STAT_SPEED": "speed", "STAT_SPATK": "sp_attack", "STAT_SPDEF": "sp_defense",
    }
    if deoxys_stats:
        dstats = {stat_key[k]: v for k, v in deoxys_stats.items() if k in stat_key}
        forms["DEOXYS"] = {
            "kind": "fixed",
            "items": [{
                "key": "SPEED",
                "name": "SPEED",
                "types": ["PSYCHIC"],
                "base_stats": dstats,
                "total": sum(dstats.values()),
                "sprite": "graphics/pokemon/deoxys/icon_speed.png",
            }],
        }

    # 未知图腾：SPECIES_UNOWN_B .. SPECIES_UNOWN_QMARK 对应 B..Z + ! + ?
    unown_letters = ["A"] + list("BCDEFGHIJKLMNOPQRSTUVWXYZ") + ["!", "?"]
    forms["UNOWN"] = {
        "kind": "letters",
        "selector": "personality",
        "count": len(unown_letters),
        "items": [
            {
                "key": ("EXCLAMATION_MARK" if ch == "!" else ("QUESTION_MARK" if ch == "?" else ch)),
                "name": ch,
                "types": ["PSYCHIC"],
                "sprite": "graphics/pokemon/unown/" + ("exclamation_mark" if ch == "!" else ("question_mark" if ch == "?" else ch.lower())),
            }
            for ch in unown_letters
        ],
    }

    # 晃晃斑：4 个斑点各由性格值 8 位决定（每个坐标 4 位）
    forms["SPINDA"] = {
        "kind": "spots",
        "spot_count": 4,
        "bits_per_spot": 8,
        "positions_per_spot": 256,
        "sprite": "graphics/pokemon/spinda/front.png",
    }
    return forms


def _parse_ability_names(src: Path):
    text = read_text(src / "src/data/text/abilities.h")
    return {
        m.group(1): m.group(2)
        for m in re.finditer(r"\[ABILITY_([A-Z0-9_]+)\]\s*=\s*_\(\"([^\"]*)\"\)", text)
    }


def _parse_gender_ratio(raw: str):
    s = raw.strip()
    m = re.match(r"PERCENT_FEMALE\(\s*([0-9.]+)\s*\)", s)
    if m:
        return {"genderless": False, "female_percent": float(m.group(1))}
    if "MON_GENDERLESS" in s:
        return {"genderless": True, "female_percent": None}
    if "MON_FEMALE" in s:
        return {"genderless": False, "female_percent": 100.0}
    if "MON_MALE" in s:
        return {"genderless": False, "female_percent": 0.0}
    return {"genderless": False, "female_percent": None}


def _parse_evolutions(src: Path, item_names):
    text = read_text(src / "src/data/pokemon/evolution.h")
    out = {}
    for key, body in _extract_entries(text, "SPECIES_"):
        evos = []
        for em in re.finditer(
            r"\{\s*(EVO_[A-Z0-9_]+)\s*,\s*([^,}]+?)\s*,\s*SPECIES_([A-Z0-9_]+)\s*\}",
            body,
        ):
            method = em.group(1)[4:].lower()
            raw_param = em.group(2).strip()
            target = em.group(3)
            item_id = ""
            item_name = ""
            param = raw_param
            if raw_param.startswith("ITEM_"):
                item_id = raw_param[5:]
                item_name = item_names.get(item_id, item_id.replace("_", " "))
                param = item_id
            elif re.fullmatch(r"-?\d+", raw_param):
                param = int(raw_param, 0)
            evos.append({
                "method": method,
                "param": param,
                "item": item_id,
                "item_name": item_name,
                "target": target,
            })
        if evos:
            out[key] = evos
    return out


def _parse_learnsets(src: Path):
    level_sets = {}
    for m in re.finditer(
        r"static const u16 (s[A-Za-z0-9_]+)\[\]\s*=\s*\{(.*?)\};",
        read_text(src / "src/data/pokemon/level_up_learnsets.h"),
        re.S,
    ):
        name, body = m.group(1), m.group(2)
        moves = []
        for mm in re.finditer(r"LEVEL_UP_MOVE\(\s*(\d+)\s*,\s*MOVE_([A-Z0-9_]+)\s*\)", body):
            moves.append({"level": int(mm.group(1)), "move": mm.group(2)})
        level_sets[name] = moves
    species_level = {}
    ptr_text = read_text(src / "src/data/pokemon/level_up_learnset_pointers.h")
    for m in re.finditer(r"\[SPECIES_([A-Z0-9_]+)\]\s*=\s*(s[A-Za-z0-9_]+)\s*,", ptr_text):
        species_level[m.group(1)] = level_sets.get(m.group(2), [])

    tmhm_sets = {}
    for key, body in _extract_entries(read_text(src / "src/data/pokemon/tmhm_learnsets.h"), "SPECIES_"):
        tmhm_sets[key] = re.findall(r"\.([A-Z0-9_]+)\s*=\s*TRUE", body)

    egg_sets = {}
    egg_text = read_text(src / "src/data/pokemon/egg_moves.h")
    for m in re.finditer(r"egg_moves\(\s*([A-Z0-9_]+)\s*,([^)]*)\)", egg_text):
        egg_sets[m.group(1)] = re.findall(r"MOVE_([A-Z0-9_]+)", m.group(2))
    return species_level, tmhm_sets, egg_sets


def _decode_c_text(expr: str) -> str:
    """拼接 C 字符串字面量并保留 \\n / \\p / \\l 等源码转义（与 texts.json 一致）。"""
    parts = []
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', expr, re.S):
        raw = m.group(1)
        out = []
        i = 0
        while i < len(raw):
            ch = raw[i]
            if ch == "\\" and i + 1 < len(raw):
                nxt = raw[i + 1]
                if nxt in ("n", "p", "l"):
                    out.append("\\" + nxt)
                elif nxt in ('"', "'", "\\"):
                    out.append(nxt)
                else:
                    out.append("\\" + nxt)
                i += 2
                continue
            out.append(ch)
            i += 1
        parts.append("".join(out))
    return "".join(parts)


def _parse_text_defs(path: Path) -> dict:
    """解析 const u8 sName[] = _("..."); 文本定义，返回 {变量名: 文本}。"""
    out = {}
    if not path.exists():
        return out
    for m in re.finditer(r"const\s+u8\s+(\w+)\[\]\s*=\s*_\((.*?)\);", read_text(path), re.S):
        out[m.group(1)] = _decode_c_text(m.group(2))
    return out


def _parse_national_dex_ids(src: Path) -> dict:
    text = read_text(src / "include/constants/pokedex.h")
    m = re.search(r"enum\s*\{(.*?)\};", text, re.S)
    out = {}
    if not m:
        return out
    idx = 0
    for raw in m.group(1).splitlines():
        line = strip_comment(raw).strip().rstrip(",")
        if not line:
            continue
        if line.startswith("NATIONAL_DEX_"):
            out[line[len("NATIONAL_DEX_"):]] = idx
            idx += 1
    return out


def _parse_pokedex(src: Path):
    ids = _parse_national_dex_ids(src)
    defs = _parse_text_defs(src / "src/data/pokemon/pokedex_text.h")
    out = {}
    text = read_text(src / "src/data/pokemon/pokedex_entries.h")
    for key, body in _extract_entries(text, "NATIONAL_DEX_"):
        cat_m = re.search(r"\.categoryName\s*=\s*_\(\s*\"([^\"]*)\"\s*\)", body)
        h_m = re.search(r"\.height\s*=\s*(\d+)", body)
        w_m = re.search(r"\.weight\s*=\s*(\d+)", body)
        d_m = re.search(r"\.description\s*=\s*(\w+)", body)
        out[key] = {
            "national_dex": int(ids.get(key, 0)),
            "category": cat_m.group(1) if cat_m else "",
            "height_dm": int(h_m.group(1)) if h_m else 0,
            "weight_hg": int(w_m.group(1)) if w_m else 0,
            "pokedex_text": defs.get(d_m.group(1), "") if d_m else "",
        }
    return out


def _parse_ability_info(src: Path):
    text = read_text(src / "src/data/text/abilities.h")
    names = _parse_ability_names(src)
    defs = _parse_text_defs(src / "src/data/text/abilities.h")
    m = re.search(r"gAbilityDescriptionPointers\s*\[[^\]]*\]\s*=\s*\{(.*?)\};", text, re.S)
    out = {}
    if not m:
        return out
    for am in re.finditer(r"\[ABILITY_([A-Z0-9_]+)\]\s*=\s*(\w+)", m.group(1)):
        key = am.group(1)
        out[key] = {
            "id": key,
            "name": names.get(key, key.replace("_", " ")),
            "description": defs.get(am.group(2), ""),
        }
    return out


def _parse_move_descriptions(src: Path) -> dict:
    defs = _parse_text_defs(src / "src/data/text/move_descriptions.h")
    text = read_text(src / "src/data/text/move_descriptions.h")
    out = {}
    for m in re.finditer(r"\[MOVE_([A-Z0-9_]+)\s*-\s*1\]\s*=\s*(\w+)", text):
        out[m.group(1)] = defs.get(m.group(2), "")
    return out


def _parse_type_chart(src: Path):
    consts = read_text(src / "include/constants/pokemon.h")
    type_list = []
    for m in re.finditer(r"#define\s+TYPE_([A-Z0-9_]+)\s+(\d+)\b", consts):
        name = m.group(1)
        if name in ("NONE", "ENDTABLE", "FORESIGHT"):
            continue
        disp = _type_display("TYPE_" + name)
        if disp == "???":
            continue
        type_list.append((int(m.group(2)), disp))
    type_list.sort()
    types = [disp for _, disp in type_list]
    chart = {a: {b: 1.0 for b in types} for a in types}
    battle = read_text(src / "src/battle_main.c")
    tm = re.search(r"gTypeEffectiveness\s*\[\s*\d*\s*\]\s*=\s*\{(.*?)\};", battle, re.S)
    if tm:
        toks = re.findall(r"TYPE_[A-Z0-9_]+", tm.group(1))
        mult_map = {
            "TYPE_MUL_NO_EFFECT": 0.0,
            "TYPE_MUL_NOT_EFFECTIVE": 0.5,
            "TYPE_MUL_NORMAL": 1.0,
            "TYPE_MUL_SUPER_EFFECTIVE": 2.0,
        }
        for i in range(0, len(toks) - 2, 3):
            atk, dfn, mul = toks[i], toks[i + 1], toks[i + 2]
            if atk in ("TYPE_ENDTABLE", "TYPE_FORESIGHT"):
                continue
            a = _type_display(atk)
            d = _type_display(dfn)
            if a in chart and d in chart and mul in mult_map:
                chart[a][d] = mult_map[mul]
    return {
        "source": "pokeemerald src/battle_main.c gTypeEffectiveness",
        "types": types,
        "chart": chart,
    }


def _build_wild_locations(wild_doc, maps_index):
    map_names = {}
    for m in maps_index or []:
        if isinstance(m, dict):
            map_names[str(m.get("id", ""))] = str(m.get("name", ""))
    tmp = {}

    def add(species: str, map_id: str, method: str, min_lv: int, max_lv: int, chance: int):
        if not species:
            return
        by_map = tmp.setdefault(species, {})
        key = (map_id, method)
        rec = by_map.get(key)
        if rec is None:
            by_map[key] = {
                "map": map_names.get(map_id, map_id.replace("MAP_", "")),
                "map_id": map_id,
                "method": method,
                "min_level": min_lv,
                "max_level": max_lv,
                "chance": chance,
            }
        else:
            rec["min_level"] = min(rec["min_level"], min_lv)
            rec["max_level"] = max(rec["max_level"], max_lv)
            rec["chance"] = min(100, rec["chance"] + chance)

    method_order = {"land": 0, "water": 1, "rock_smash": 2, "old_rod": 3, "good_rod": 4, "super_rod": 5}
    maps = (wild_doc or {}).get("maps", {}) if isinstance(wild_doc, dict) else {}
    for map_id, rec in maps.items():
        if not isinstance(rec, dict):
            continue
        for ftype, method in (("land_mons", "land"), ("water_mons", "water"), ("rock_smash_mons", "rock_smash")):
            block = rec.get(ftype) or {}
            for mon in block.get("mons", []):
                add(str(mon.get("species", "")), map_id, method,
                    int(mon.get("min_level", 1)), int(mon.get("max_level", 1)), int(mon.get("chance", 0)))
        fishing = rec.get("fishing_mons") or {}
        for gname, slots in (fishing.get("groups") or {}).items():
            for mon in slots:
                add(str(mon.get("species", "")), map_id, str(gname),
                    int(mon.get("min_level", 1)), int(mon.get("max_level", 1)), int(mon.get("chance", 0)))
    out = {}
    for sp, by_map in tmp.items():
        arr = list(by_map.values())
        arr.sort(key=lambda e: (e["map"].lower(), method_order.get(e["method"], 9)))
        out[sp] = arr
    return out


def export_pokemon(src: Path, out_dir: Path, names, wild_doc=None, maps_index=None):
    species_ids = names["species_ids"]
    species_names = {k: v["name"] for k, v in names["species"].items()}
    item_names = {k: v["name"] for k, v in names["items"].items()}
    ability_names = _parse_ability_names(src)
    ability_info = _parse_ability_info(src)
    pokedex_info = _parse_pokedex(src)
    wild_locations = _build_wild_locations(wild_doc, maps_index)
    evolutions = _parse_evolutions(src, item_names)
    level_sets, tmhm_sets, egg_sets = _parse_learnsets(src)
    cries = _parse_cries(src, out_dir, species_ids)
    forms = _parse_forms(src)

    species_text = read_text(src / "src/data/pokemon/species_info.h")
    friendship_const = 70
    fdef = re.search(r"#define\s+STANDARD_FRIENDSHIP\s+(\d+)", read_text(src / "include/constants/pokemon.h"))
    if fdef:
        friendship_const = int(fdef.group(1))

    pokemon = {}
    for key, body in _extract_entries(species_text, "SPECIES_"):
        if key == "NONE" or key.startswith("OLD_UNOWN"):
            continue
        name = species_names.get(key, key)
        if not name or name == "?":
            continue

        def int_field(field: str, default: int = 0) -> int:
            m = re.search(r"\." + re.escape(field) + r"\s*=\s*(\d+)", body)
            return int(m.group(1)) if m else default

        def sym_field(field: str, default: str = "") -> str:
            m = re.search(r"\." + re.escape(field) + r"\s*=\s*([A-Za-z0-9_]+)", body)
            return m.group(1) if m else default

        types_raw = re.search(r"\.types\s*=\s*\{([^}]*)\}", body)
        types = []
        if types_raw:
            for tok in types_raw.group(1).split(","):
                disp = _type_display(tok)
                if disp and disp not in types:
                    types.append(disp)

        abilities = []
        ability_details = []
        ab_m = re.search(r"\.abilities\s*=\s*\{([^}]*)\}", body)
        if ab_m:
            for tok in re.findall(r"ABILITY_([A-Z0-9_]+)", ab_m.group(1)):
                if tok == "NONE":
                    continue
                abl = ability_names.get(tok, tok.replace("_", " "))
                if abl and abl not in abilities:
                    abilities.append(abl)
                    info = ability_info.get(tok, {})
                    ability_details.append(info if info else {"id": tok, "name": abl, "description": ""})

        egg_groups = []
        eg_m = re.search(r"\.eggGroups\s*=\s*\{([^}]*)\}", body)
        if eg_m:
            for tok in re.findall(r"EGG_GROUP_([A-Z0-9_]+)", eg_m.group(1)):
                low = tok.lower()
                if low != "none" and low not in egg_groups:
                    egg_groups.append(low)

        growth_m = re.search(r"\.growthRate\s*=\s*GROWTH_([A-Z0-9_]+)", body)
        body_color_m = re.search(r"\.bodyColor\s*=\s*BODY_COLOR_([A-Z0-9_]+)", body)
        gender_m = re.search(r"\.genderRatio\s*=\s*([^,\n]+)", body)
        item_common_m = re.search(r"\.itemCommon\s*=\s*ITEM_([A-Z0-9_]+)", body)
        item_rare_m = re.search(r"\.itemRare\s*=\s*ITEM_([A-Z0-9_]+)", body)
        friendship_m = re.search(r"\.friendship\s*=\s*([A-Za-z0-9_]+)", body)

        common = item_common_m.group(1) if item_common_m else "NONE"
        rare = item_rare_m.group(1) if item_rare_m else "NONE"
        if common == "NONE":
            common = ""
        if rare == "NONE":
            rare = ""
        friendship_val = friendship_const
        if friendship_m:
            fv = friendship_m.group(1)
            if re.fullmatch(r"\d+", fv):
                friendship_val = int(fv)

        base_stats = {
            "hp": int_field("baseHP"),
            "attack": int_field("baseAttack"),
            "defense": int_field("baseDefense"),
            "sp_attack": int_field("baseSpAttack"),
            "sp_defense": int_field("baseSpDefense"),
            "speed": int_field("baseSpeed"),
        }

        dex_rec = pokedex_info.get(key, {})
        pokemon[key] = {
            "id": species_ids.get(key, 0),
            "name": name,
            "national_dex": int(dex_rec.get("national_dex", species_ids.get(key, 0))),
            "category": str(dex_rec.get("category", "")),
            "height_dm": int(dex_rec.get("height_dm", 0)),
            "weight_hg": int(dex_rec.get("weight_hg", 0)),
            "pokedex_text": str(dex_rec.get("pokedex_text", "")),
            "types": types,
            "base_stats": base_stats,
            "total": sum(base_stats.values()),
            "catch_rate": int_field("catchRate"),
            "exp_yield": int_field("expYield"),
            "ev_yield": {
                "hp": int_field("evYield_HP"),
                "attack": int_field("evYield_Attack"),
                "defense": int_field("evYield_Defense"),
                "sp_attack": int_field("evYield_SpAttack"),
                "sp_defense": int_field("evYield_SpDefense"),
                "speed": int_field("evYield_Speed"),
            },
            "abilities": abilities,
            "ability_details": ability_details,
            "gender": _parse_gender_ratio(gender_m.group(1)) if gender_m else {"genderless": False, "female_percent": None},
            "egg_cycles": int_field("eggCycles"),
            "friendship": friendship_val,
            "growth_rate": growth_m.group(1).lower() if growth_m else "",
            "egg_groups": egg_groups,
            "body_color": body_color_m.group(1).lower() if body_color_m else "",
            "safari_zone_flee_rate": int_field("safariZoneFleeRate"),
            "item_common": common,
            "item_common_name": item_names.get(common, "") if common else "",
            "item_rare": rare,
            "item_rare_name": item_names.get(rare, "") if rare else "",
            "evolutions": evolutions.get(key, []),
            "level_up": level_sets.get(key, []),
            "tmhm": tmhm_sets.get(key, []),
            "egg_moves": egg_sets.get(key, []),
            "wild_locations": wild_locations.get(key, []),
            "cry": cries.get(key, {}),
            "forms": forms.get(key, {}),
        }

    out = {"count": len(pokemon), "species": pokemon}
    (out_dir / "pokemon.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出宝可梦详细数据 {len(pokemon)} 种")
    return out


def export_moves(src: Path, out_dir: Path, names):
    text = read_text(src / "src/data/battle_moves.h")
    move_names = {k: v["name"] for k, v in names["moves"].items()}
    descriptions = _parse_move_descriptions(src)
    moves = {}
    for key, body in _extract_entries(text, "MOVE_"):
        def field(f: str) -> str:
            m = re.search(r"\." + re.escape(f) + r"\s*=\s*([^,\n]+)", body)
            return m.group(1).strip() if m else ""

        def as_int(raw: str, default: int = 0) -> int:
            try:
                return int(raw)
            except Exception:
                return default

        type_raw = field("type")
        mtype = _type_display(type_raw) if type_raw else ""
        power = as_int(field("power"))
        effect_key = field("effect").replace("EFFECT_", "").lower()
        target_key = field("target").replace("MOVE_TARGET_", "").lower()
        target_name, target_desc = MOVE_TARGET_CN.get(target_key, (target_key, ""))
        flags_raw = field("flags")
        flags = {v: (k in flags_raw) for k, v in MOVE_FLAG_FIELDS.items()}
        moves[key] = {
            "id": key,
            "name": move_names.get(key, key.replace("_", " ")),
            "type": mtype,
            "power": power,
            "accuracy": as_int(field("accuracy")),
            "pp": as_int(field("pp")),
            "effect": effect_key,
            "effect_desc": MOVE_EFFECT_CN.get(effect_key, ""),
            "secondary_effect_chance": as_int(field("secondaryEffectChance")),
            "target": target_key,
            "target_name": target_name,
            "target_desc": target_desc,
            "damage_class": _move_damage_class(power, mtype),
            "flags": flags,
            "priority": as_int(field("priority")),
            "description": descriptions.get(key, ""),
        }
    out = {"count": len(moves), "moves": moves}
    (out_dir / "moves.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出招式参数 {len(moves)} 条")
    return out


def export_type_chart(src: Path, out_dir: Path):
    doc = _parse_type_chart(src)
    (out_dir / "type_chart.json").write_text(
        json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出属性相性表：{len(doc['types'])} 种属性 × {len(doc['types'])}")
    return doc


# ---------------------------------------------------------------------------
# 训练家与队伍
# ---------------------------------------------------------------------------


def _extract_entries(text: str, head: str):
    """提取形如 [KEY] = { ... }, 的条目，返回 [(key, body)]，支持大括号嵌套。"""
    entries = []
    for m in re.finditer(r"\[" + head + r"([A-Z0-9_]+)\]\s*=\s*\{", text):
        start = m.end() - 1
        depth = 0
        i = start
        while i < len(text):
            c = text[i]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        entries.append((m.group(1), text[start + 1:i]))
    return entries


def _parse_party_arrays(text: str):
    """解析 trainer_parties.h 中全部 sParty_X 阵容数组，返回 {name: [成员字典]}。"""
    parties = {}
    pattern = re.compile(
        r"static const struct \w+ (sParty_[A-Za-z0-9_]+)\[\]\s*=\s*\{(.*?)\n\};", re.S
    )
    for m in pattern.finditer(text):
        name = m.group(1)
        body = m.group(2)
        members = []
        for bm in re.finditer(r"\{\s*\.iv\s*=(.*?)\n\s*\}", body, re.S):
            b = ".iv =" + bm.group(1)
            species = re.search(r"\.species\s*=\s*SPECIES_([A-Z0-9_]+)", b)
            if not species:
                continue
            lvl = re.search(r"\.lvl\s*=\s*(\d+)", b)
            iv = re.search(r"\.iv\s*=\s*(\d+)", b)
            item = re.search(r"\.heldItem\s*=\s*ITEM_([A-Z0-9_]+)", b)
            moves_m = re.search(r"\.moves\s*=\s*\{([^}]*)\}", b)
            moves = []
            if moves_m:
                moves = re.findall(r"MOVE_([A-Z0-9_]+)", moves_m.group(1))
            held = item.group(1) if item else ""
            if held == "NONE":
                held = ""
            members.append({
                "species": species.group(1),
                "level": int(lvl.group(1)) if lvl else 1,
                "iv": int(iv.group(1)) if iv else 0,
                "item": held,
                "moves": moves,
            })
        parties[name] = members
    return parties


def export_trainers(src: Path, out_dir: Path, names):
    trainers_text = read_text(src / "src/data/trainers.h")
    parties = _parse_party_arrays(read_text(src / "src/data/trainer_parties.h"))
    species_names = {k: v["name"] for k, v in names["species"].items()}
    item_names = {k: v["name"] for k, v in names["items"].items()}
    move_names = {k: v["name"] for k, v in names["moves"].items()}
    class_names = names["trainer_classes"]

    trainers = []
    missing_party = 0
    for tid, body in _extract_entries(trainers_text, "TRAINER_"):
        tname_m = re.search(r"\.trainerName\s*=\s*_\(\"([^\"]*)\"\)", body)
        cls_m = re.search(r"\.trainerClass\s*=\s*TRAINER_CLASS_([A-Z0-9_]+)", body)
        dbl_m = re.search(r"\.doubleBattle\s*=\s*(TRUE|FALSE)", body)
        items_m = re.search(r"\.items\s*=\s*\{([^}]*)\}", body)
        items = []
        if items_m:
            for it in re.findall(r"ITEM_([A-Z0-9_]+)", items_m.group(1)):
                if it != "NONE":
                    items.append(it)
        party_m = re.search(
            r"(NO_ITEM_DEFAULT_MOVES|NO_ITEM_CUSTOM_MOVES|ITEM_DEFAULT_MOVES|ITEM_CUSTOM_MOVES)\(\s*(sParty_[A-Za-z0-9_]+)\s*\)",
            body,
        )
        party = []
        if party_m:
            party = parties.get(party_m.group(2), [])
        elif tid != "NONE":
            missing_party += 1
        out_party = []
        for mon in party:
            sp = mon["species"]
            it = mon["item"]
            out_party.append({
                "species": sp,
                "species_name": species_names.get(sp, sp),
                "level": mon["level"],
                "iv": mon["iv"],
                "item": it,
                "item_name": item_names.get(it, it) if it else "",
                "moves": [
                    {"id": mv, "name": move_names.get(mv, mv)} for mv in mon["moves"]
                ],
            })
        cls_id = cls_m.group(1) if cls_m else ""
        trainers.append({
            "id": tid,
            "name": tname_m.group(1) if tname_m else "",
            "class": cls_id,
            "class_name": class_names.get(cls_id, cls_id),
            "double_battle": bool(dbl_m and dbl_m.group(1) == "TRUE"),
            "items": items,
            "party": out_party,
        })

    out = {
        "count": len(trainers),
        "with_party": sum(1 for t in trainers if t["party"]),
        "trainers": trainers,
    }
    (out_dir / "trainers.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(f"  导出训练家 {len(trainers)} 名（带队伍 {out['with_party']}，缺队伍 {missing_party}）")
    return out


# ---------------------------------------------------------------------------
# 事件脚本（脚本 VM 字节码的源码级表示）
# ---------------------------------------------------------------------------
#
# pokeemerald 的事件脚本以 `.inc` 源码形式存放在 data/event_scripts.s 的 include 树中：
#   * data/maps/<Map>/scripts.inc   地图脚本（地图脚本表、NPC / 告示 / 触发脚本、移动脚本、文本）
#   * data/scripts/*.inc            通用脚本
#   * data/text/*.inc               文本
# 每条指令是 asm/macros/*.inc 中定义的一个宏（macro），最终由宏展开为 SCR_OP_* 字节码。
# 这里不做汇编级宏展开，而是导出与源码一一对应的结构化数据：
#   scripts.json    事件脚本：标签 -> 指令列表 [指令名, 参数...]
#   movements.json  移动脚本：标签 -> 动作列表 [动作名, 参数...]
#   texts.json      文本：标签 -> 拼接后的字符串（保留 \n \p \l、{PLAYER} 等控制码）
#   tables.json     数据表：地图脚本表（map_script / map_script_2）与纯数据标签
#   index.json      元信息：指令表（宏签名 / 文档 / 对应 VM opcode）、移动动作表、文件索引

SKIP_SCRIPT_INCLUDES = {
    "data/script_cmd_table.inc",
    "data/specials.inc",
}
MAP_SCRIPT_OPS = {"map_script", "map_script_2"}


def _script_strip_comment(line: str) -> str:
    """去掉 @ 行注释、// 行注释与行内 /* */ 块注释（不破坏字符串字面量）。"""
    out = []
    inq = False
    i = 0
    n = len(line)
    while i < n:
        if not inq and line.startswith("/*", i):
            end = line.find("*/", i + 2)
            if end == -1:
                break
            i = end + 2
            continue
        c = line[i]
        if c == '"':
            inq = not inq
            out.append(c)
        elif not inq and (c == "@" or line.startswith("//", i)):
            break
        else:
            out.append(c)
        i += 1
    return "".join(out)


def _split_asm_args(text: str):
    """按逗号切分宏参数，忽略括号内与字符串内的逗号。"""
    args = []
    cur = []
    depth = 0
    inq = False
    for c in text:
        if c == '"':
            inq = not inq
            cur.append(c)
        elif not inq and c == "(":
            depth += 1
            cur.append(c)
        elif not inq and c == ")":
            depth -= 1
            cur.append(c)
        elif not inq and depth == 0 and c == ",":
            args.append("".join(cur).strip())
            cur = []
        else:
            cur.append(c)
    tail = "".join(cur).strip()
    if tail or args:
        args.append(tail)
    return args


def _parse_macro_defs(path: Path, rel: str):
    """解析汇编文件中的 .macro 定义，返回 {name: {params, doc, body, file}}。"""
    out = {}
    docs = []
    cur = None
    for raw in read_text(path).splitlines():
        s = raw.strip()
        if cur is None:
            if s.startswith("@"):
                docs.append(s[1:].strip())
                continue
            if s.startswith(".macro"):
                rest = s[len(".macro"):].strip()
                m = re.match(r"(\w+)\s*(.*)", rest)
                if not m:
                    docs = []
                    continue
                params = []
                for tok in _split_asm_args(m.group(2).strip()):
                    if not tok:
                        continue
                    head = tok.split("=", 1)[0].strip()
                    default = tok.split("=", 1)[1].strip() if "=" in tok else None
                    required = head.endswith(":req")
                    pname = head.split(":", 1)[0].strip()
                    params.append({"name": pname, "required": required, "default": default})
                cur = {
                    "name": m.group(1),
                    "params": params,
                    "doc": " ".join(docs),
                    "body": [],
                    "depth": 0,
                    "file": rel,
                }
                docs = []
                continue
            if s:
                docs = []
        else:
            if s.startswith(".endm"):
                if cur["depth"] == 0:
                    out[cur["name"]] = cur
                    cur = None
                else:
                    cur["depth"] -= 1
                    cur["body"].append(raw)
            elif s.startswith(".macro"):
                cur["depth"] += 1
                cur["body"].append(raw)
            else:
                cur["body"].append(raw)
    return out


def _load_all_macro_defs(src: Path):
    """读取 asm/macros 下全部宏定义（event.inc 优先覆盖）。"""
    defs = {}
    files = sorted((src / "asm/macros").rglob("*.inc"))
    # 先读其他宏文件，最后读 event.inc，保证 event.inc 中的同名宏（如 nop）优先
    ordered = [f for f in files if f.name != "event.inc"]
    ev = src / "asm/macros/event.inc"
    if ev.exists():
        ordered.append(ev)
    for f in ordered:
        rel = str(f.relative_to(src)).replace("\\", "/")
        for name, d in _parse_macro_defs(f, rel).items():
            defs[name] = d
    return defs


def _parse_script_opcodes(src: Path):
    """解析 data/script_cmd_table.inc，返回 ({SCR_OP_X: opcode}, {SCR_OP_X: handler})。"""
    text = read_text(src / "data/script_cmd_table.inc")
    entries = re.findall(r"script_cmd_table_entry\s+(SCR_OP_\w+)\s+(\w+)", text)
    opcodes = {}
    handlers = {}
    for idx, (const, handler) in enumerate(entries):
        opcodes[const] = idx
        handlers[const] = handler
    return opcodes, handlers


def _parse_movement_actions(src: Path):
    """解析移动动作宏与 MOVEMENT_ACTION_* 常量值。"""
    actions = {}
    text = read_text(src / "asm/macros/movement.inc")
    for m in re.finditer(r"create_movement_action\s+(\w+)\s*,\s*(\w+)", text):
        actions[m.group(1)] = m.group(2)
    values = {}
    const_text = read_text(src / "include/constants/event_object_movement.h")
    for m in re.finditer(
        r"^\s*#define\s+(MOVEMENT_ACTION_[A-Z0-9_]+)\s+(0x[0-9A-Fa-f]+|\d+)", const_text, re.M
    ):
        values[m.group(1)] = int(m.group(2), 0)
    return actions, values


def _build_command_table(defs, opcodes, handlers, used_names):
    """把宏定义整理成指令表：参数签名、文档、展开指令、单指令 opcode。"""
    table = {}
    for name, d in defs.items():
        if name == "create_movement_action":
            continue
        if d["file"] == "asm/macros/event.inc" or name in used_names:
            body = d["body"]
            instr_lines = []
            op_const = None
            scr_op_count = 0
            directive_ok = True
            for raw in body:
                s = _script_strip_comment(raw).strip()
                if not s or s.startswith("@"):
                    continue
                if s.startswith("."):
                    if re.match(r"\.(if|elseif|else|endif|ifb|ifnb|set|warning|error)\b", s):
                        continue
                    if re.match(r"\.(byte|2byte|4byte)\b", s):
                        mm = re.match(r"\.byte\s+(SCR_OP_\w+)\b", s)
                        if mm:
                            scr_op_count += 1
                            op_const = mm.group(1)
                        continue
                    directive_ok = False
                    continue
                instr_lines.append(s)
            entry = {
                "params": d["params"],
                "doc": d["doc"],
            }
            if not instr_lines and directive_ok and scr_op_count == 1 and op_const in opcodes:
                entry["opcode"] = opcodes[op_const]
                entry["scr_op"] = op_const
                entry["handler"] = handlers.get(op_const, "")
                entry["macro"] = False
            else:
                entry["opcode"] = None
                entry["macro"] = True
                entry["ops"] = instr_lines
            table[name] = entry
    return table


def export_scripts(src: Path, out_dir: Path, charmap: dict = None):
    """导出 data/event_scripts.s 整棵 include 树中的事件脚本、移动脚本、文本与数据表。"""
    out = out_dir / "scripts"
    out.mkdir(parents=True, exist_ok=True)
    if charmap is None:
        charmap = load_charmap(src)
    encode_failures = []

    opcodes, handlers = _parse_script_opcodes(src)
    movement_actions, movement_values = _parse_movement_actions(src)
    all_defs = _load_all_macro_defs(src)
    used_cmds = set()

    blocks = {}
    order = []
    files = {}
    cur = None
    parse_stats = {"skipped_directives": 0, "unknown_ops": [], "duplicates": []}
    counts_by_kind = {"script": 0, "text": 0, "movement": 0, "map_scripts": 0, "data": 0}

    def ensure_block(label, rel, line, is_global):
        rec = {
            "label": label,
            "file": rel,
            "line": line,
            "global": is_global,
            "items": [],
        }
        blocks[label] = rec
        order.append(label)
        files[rel]["labels"] += 1
        return rec

    def parse_file(rel: str):
        nonlocal cur
        path = src / rel
        if not path.exists():
            parse_stats["unknown_ops"].append(("missing_include", rel, 0, rel))
            return
        if rel not in files:
            files[rel] = {"source": rel, "key": _file_key(rel), "labels": 0}
        cur = None
        for ln_no, raw in enumerate(read_text(path).splitlines(), 1):
            s = _script_strip_comment(raw).strip()
            if not s or s.startswith("#"):
                continue
            lm = re.match(r"^([A-Za-z_][A-Za-z0-9_]*):{1,2}\s*(.*)$", s)
            if lm and not s.startswith("."):
                label = lm.group(1)
                is_global = s.startswith(label + "::")
                if label in blocks:
                    parse_stats["duplicates"].append((label, rel, ln_no))
                cur = ensure_block(label, rel, ln_no, is_global)
                s = lm.group(2).strip()
                if not s:
                    continue
            if s.startswith(".include"):
                im = re.search(r'"([^"]+)"', s)
                if not im:
                    continue
                inc = im.group(1)
                if inc in SKIP_SCRIPT_INCLUDES or inc.startswith(("asm/", "constants/")):
                    continue
                saved_cur = cur
                parse_file(inc)
                cur = saved_cur
                continue
            if cur is None:
                # 标签之外的顶层指令（.section/.set/.purgem/.align/.include constants 等）忽略
                if s.startswith("."):
                    parse_stats["skipped_directives"] += 1
                else:
                    parse_stats["unknown_ops"].append(("no_label", rel, ln_no, s[:80]))
                continue
            if s.startswith(".string") or s.startswith(".braille"):
                kind = "text" if s.startswith(".string") else "braille"
                rest = s[len(".string" if kind == "text" else ".braille"):].strip()
                sm = re.match(r'"((?:[^"\\]|\\.)*)"', rest)
                content = sm.group(1).replace('\\"', '"') if sm else rest
                cur["items"].append((kind, content))
                continue
            dm = re.match(r"^\.(byte|2byte|4byte|short|word|align|balign|space|fill)\b(.*)$", s)
            if dm:
                args = _split_asm_args(dm.group(2).strip())
                cur["items"].append(("dir", "." + dm.group(1), args))
                continue
            if s.startswith(".set"):
                args = _split_asm_args(s[4:].strip())
                cur["items"].append(("dir", ".set", args))
                continue
            if s.startswith("."):
                parse_stats["skipped_directives"] += 1
                continue
            parts = s.split(None, 1)
            op = parts[0]
            rest = parts[1].strip() if len(parts) > 1 else ""
            args = _split_asm_args(rest) if rest else []
            if op in movement_actions:
                cur["items"].append(("move", op, args))
            elif op in all_defs:
                used_cmds.add(op)
                cur["items"].append(("cmd", op, args))
            else:
                parse_stats["unknown_ops"].append(("unknown_op", rel, ln_no, s[:100]))

    parse_file("data/event_scripts.s")

    # 分类
    scripts = {}
    movements = {}
    texts = {}
    tables = {}
    total_cmds = 0
    total_steps = 0
    total_chars = 0
    total_gba_encoded = 0
    for label in order:
        rec = blocks[label]
        items = rec["items"]
        has_text = any(k in ("text", "braille") for k, *_ in items)
        has_move = any(k == "move" for k, *_ in items)
        has_cmd = any(k == "cmd" for k, *_ in items)
        cmd_ops = [it[1] for it in items if it[0] == "cmd"]
        if has_text:
            parts = [it[1] for it in items if it[0] in ("text", "braille")]
            txt = "".join(parts)
            entries = {
                "file": rec["file"],
                "line": rec["line"],
                "text": txt,
            }
            try:
                entries["gba"] = encode_gba_text(txt, charmap).hex().upper()
                total_gba_encoded += 1
            except ValueError as exc:
                encode_failures.append((label, str(exc)))
            if any(it[0] == "braille" for it in items):
                entries["braille"] = True
            texts[label] = entries
            total_chars += len(txt)
            counts_by_kind["text"] += 1
        elif has_move and not has_cmd:
            steps = []
            for it in items:
                if it[0] == "move":
                    steps.append([it[1]] + it[2])
            movements[label] = {
                "file": rec["file"],
                "line": rec["line"],
                "global": rec["global"],
                "steps": steps,
            }
            total_steps += len(steps)
            counts_by_kind["movement"] += 1
        elif has_cmd and not all(op in MAP_SCRIPT_OPS for op in cmd_ops):
            cmds = []
            for it in items:
                if it[0] == "cmd":
                    cmds.append([it[1]] + it[2])
                elif it[0] == "dir":
                    cmds.append([it[1]] + it[2])
            scripts[label] = {
                "file": rec["file"],
                "line": rec["line"],
                "global": rec["global"],
                "cmds": cmds,
            }
            total_cmds += len(cmds)
            counts_by_kind["script"] += 1
        else:
            entries = []
            for it in items:
                if it[0] in ("cmd", "move"):
                    entries.append([it[1]] + it[2])
                elif it[0] == "dir":
                    entries.append([it[1]] + it[2])
            is_map_scripts = (
                any(op in MAP_SCRIPT_OPS for op in cmd_ops)
                or label.endswith("_MapScripts")
            )
            tables[label] = {
                "file": rec["file"],
                "line": rec["line"],
                "global": rec["global"],
                "kind": "map_scripts" if is_map_scripts else "data",
                "entries": entries,
            }
            counts_by_kind["map_scripts" if is_map_scripts else "data"] += 1

    # 指令表：event.inc 全部宏 + 脚本中实际用到的其他宏（对战设施 / 培育屋等）
    cmds_table = _build_command_table(all_defs, opcodes, handlers, used_cmds)
    mov_table = {}
    for name, const in movement_actions.items():
        mov_table[name] = {"constant": const, "value": movement_values.get(const)}

    multichoice_counts = export_multichoice(src, out)

    files_list = {}
    for rel, info in files.items():
        files_list[info["key"]] = {
            "source": rel,
            "labels": info["labels"],
        }

    counts = {
        "files": len(files),
        "labels": len(blocks),
        "scripts": len(scripts),
        "script_commands": total_cmds,
        "movements": len(movements),
        "movement_steps": total_steps,
        "texts": len(texts),
        "text_chars": total_chars,
        "text_gba_encoded": total_gba_encoded,
        "text_gba_failed": len(encode_failures),
        "map_scripts": counts_by_kind["map_scripts"],
        "map_script_entries": sum(len(t["entries"]) for t in tables.values() if t["kind"] == "map_scripts"),
        "data_tables": counts_by_kind["data"],
        "commands": len(cmds_table),
        "single_opcode_commands": sum(1 for c in cmds_table.values() if c.get("opcode") is not None),
        "movement_commands": len(mov_table),
        "vm_opcodes": len(opcodes),
        "multichoice_lists": multichoice_counts["lists"],
        "stdstrings": multichoice_counts["stdstrings"],
    }
    index = {
        "source": "pokeemerald data/event_scripts.s (BPEE)",
        "note": "事件脚本为宏调用级别的源码表示（未展开为字节码），复合宏的展开见 commands[*].ops",
        "counts": counts,
        "files": files_list,
        "commands": cmds_table,
        "movement_commands": mov_table,
    }
    (out / "scripts.json").write_text(
        json.dumps({"count": len(scripts), "scripts": scripts}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    (out / "movements.json").write_text(
        json.dumps({"count": len(movements), "movements": movements}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    (out / "texts.json").write_text(
        json.dumps({"count": len(texts), "texts": texts}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    (out / "tables.json").write_text(
        json.dumps({"count": len(tables), "tables": tables}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    (out / "index.json").write_text(
        json.dumps(index, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print(
        f"  事件脚本：{counts['scripts']} 段（{total_cmds} 条指令） / 移动脚本 {counts['movements']} 段（{total_steps} 步）"
        f" / 文本 {counts['texts']} 条（GBA 编码成功 {total_gba_encoded}） / 地图脚本表 {counts['map_scripts']} 个 / 指令表 {counts['commands']} 条"
    )
    if encode_failures:
        print(f"  警告：GBA 文本编码失败 {len(encode_failures)} 条，示例：{encode_failures[:5]}")
    if parse_stats["unknown_ops"]:
        print(f"  警告：未识别条目 {len(parse_stats['unknown_ops'])} 个，示例：{parse_stats['unknown_ops'][:5]}")
    if parse_stats["duplicates"]:
        print(f"  警告：重复标签 {len(parse_stats['duplicates'])} 个，示例：{parse_stats['duplicates'][:5]}")
    return counts


def export_multichoice(src: Path, out_dir: Path):
    """导出多选菜单（sMultichoiceLists）与标准字符串表（gStdStrings）供脚本解释器使用。

    数据来源：src/data/script_menu.h（列表定义与 MULTI_* ID）、include/constants/script_menu.h（ID 常量）、
    src/strings.c（gText_* 字符串）。输出 data/scripts/multichoice.json。
    """
    const_text = read_text(src / "include/constants/script_menu.h")
    ids = {}
    for m in re.finditer(r"^\s*#define\s+(MULTI_\w+)\s+(\d+)", const_text, re.M):
        ids[m.group(1)] = int(m.group(2))

    strings = {}
    strings_c = src / "src/strings.c"
    if strings_c.exists():
        sc_text = read_text(strings_c)
        for m in re.finditer(
            r'const\s+u8\s+(g\w+)\[\]\s*=\s*_\("((?:[^"\\]|\\.)*)"\);', sc_text, re.S
        ):
            strings[m.group(1)] = m.group(2)

    menu_text = read_text(src / "src/data/script_menu.h")
    # 列表内容：static const struct MenuAction MultichoiceList_X[] = { {gText_A}, ... };
    list_members = {}
    for m in re.finditer(
        r"struct\s+MenuAction\s+(MultichoiceList_\w+)\[\]\s*=\s*\{(.*?)\};",
        menu_text,
        re.S,
    ):
        members = re.findall(r"\{\s*(g\w+)\s*(?:,[^}]*)?\}", m.group(2))
        list_members[m.group(1)] = members

    lists = {}
    for m in re.finditer(
        r"\[\s*(MULTI_\w+)\s*\]\s*=\s*MULTICHOICE\(\s*(\w+)\s*\)", menu_text
    ):
        name, member = m.group(1), m.group(2)
        labels = list_members.get(member, [])
        lists[name] = {
            "id": ids.get(name),
            "list": member,
            "items": labels,
            "texts": [strings.get(lbl, lbl) for lbl in labels],
        }

    stdstrings = {}
    sm = re.search(r"gStdStrings\[\]\s*=\s*\{(.*?)\};", menu_text, re.S)
    if sm:
        for m in re.finditer(
            r"\[\s*(STDSTRING_\w+)\s*\]\s*=\s*(g\w+)", sm.group(1)
        ):
            stdstrings[m.group(1)] = strings.get(m.group(2), m.group(2))

    doc = {
        "source": "pokeemerald src/data/script_menu.h + src/strings.c",
        "count": len(lists),
        "lists": lists,
        "stdstrings": stdstrings,
    }
    (out_dir / "multichoice.json").write_text(
        json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    return {"lists": len(lists), "stdstrings": len(stdstrings)}


def _file_key(rel: str) -> str:
    base = rel
    if base.startswith("data/"):
        base = base[len("data/"):]
    for ext in (".inc", ".s"):
        if base.endswith(ext):
            base = base[:-len(ext)]
    return re.sub(r"[^A-Za-z0-9_]+", "__", base).strip("_")


# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------


def main():
    ap = argparse.ArgumentParser(description="导出 pokeemerald 地图与数据为 Godot 可读格式")
    ap.add_argument("--src", default="/tmp/pokeemerald", help="pokeemerald 仓库路径")
    ap.add_argument("--out", default="data", help="导出输出目录（默认 data）")
    ap.add_argument("--only", choices=["all", "scripts"], default="all",
                    help="all=全部导出；scripts=仅重新导出事件脚本（不重渲染图集）")
    args = ap.parse_args()

    src = Path(args.src).resolve()
    out_dir = Path(args.out).resolve()
    if not (src / "data/maps").is_dir():
        print(f"错误：{src} 不是 pokeemerald 工程目录", file=sys.stderr)
        sys.exit(1)
    out_dir.mkdir(parents=True, exist_ok=True)

    if args.only == "scripts":
        print("[scripts] 导出字符表与事件脚本 ...")
        export_charmap(src, out_dir)
        script_counts = export_scripts(src, out_dir)
        manifest_path = out_dir / "manifest.json"
        manifest = {}
        if manifest_path.exists():
            try:
                manifest = json.loads(read_text(manifest_path))
            except Exception:
                manifest = {}
        manifest["scripts"] = script_counts
        files_list = manifest.get("files", [])
        for f in ["charmap.json", "scripts/index.json", "scripts/scripts.json", "scripts/movements.json",
                  "scripts/texts.json", "scripts/tables.json", "scripts/multichoice.json"]:
            if f not in files_list:
                files_list.append(f)
        manifest["files"] = files_list
        manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
        print("完成（仅脚本）：", script_counts)
        return

    layouts_raw = json.loads(read_text(src / "data/layouts/layouts.json"))["layouts"]

    print("[1/8] 渲染 tileset 图集 ...")
    ts_res = load_tilesets(src)
    atlases = render_tilesets(src, out_dir, layouts_raw, ts_res)
    (out_dir / "atlases.json").write_text(
        json.dumps(atlases, ensure_ascii=False, indent=1), encoding="utf-8"
    )

    print("[2/8] 导出地图与布局 ...")
    maps_index, layouts, used_pairs = export_maps(src, out_dir, atlases)

    print("[3/8] 导出名称表与字符表 ...")
    names = export_names(src, out_dir)
    species_names = {k: v["name"] for k, v in names["species"].items()}
    charmap = export_charmap(src, out_dir)

    print("[4/8] 导出野生遭遇表 ...")
    wild_doc = export_wild_encounters(src, out_dir, species_names)

    print("[5/8] 导出训练家 ...")
    export_trainers(src, out_dir, names)

    print("[6/8] 导出宝可梦与招式数据 ...")
    pokemon_doc = export_pokemon(src, out_dir, names, wild_doc, maps_index)
    moves_doc = export_moves(src, out_dir, names)
    chart_doc = export_type_chart(src, out_dir)

    print("[7/8] 导出事件脚本 ...")
    script_counts = export_scripts(src, out_dir, charmap)

    print("[8/8] 写入清单 ...")
    manifest = {
        "source": "pokeemerald (pret/pokeemerald, Pokémon Emerald BPEE)",
        "maps": maps_index.__len__(),
        "layouts": len(layouts),
        "atlases": {"pairs": len(atlases["pairs"])},
        "atlases_used": len(used_pairs),
        "pokemon": pokemon_doc["count"],
        "moves": moves_doc["count"],
        "type_chart": len(chart_doc["types"]),
        "charmap": charmap["counts"],
        "scripts": script_counts,
        "files": [
            "atlases.json", "layouts.json", "maps_index.json",
            "wild_encounters.json", "trainers.json", "names.json",
            "pokemon.json", "moves.json", "type_chart.json", "charmap.json",
            "scripts/index.json", "scripts/scripts.json", "scripts/movements.json",
            "scripts/texts.json", "scripts/tables.json", "scripts/multichoice.json",
        ],
    }
    (out_dir / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8"
    )
    print("完成：", manifest)


if __name__ == "__main__":
    main()

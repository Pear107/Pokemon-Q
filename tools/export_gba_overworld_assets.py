#!/usr/bin/env python3
"""导出 pokeemerald 原版地图漫游所需素材：

1. 每个 (主 tileset, 副 tileset) 组合的 **分层图集**：
   - `<key>_b.png` 底层（metatile layer 0）
   - `<key>_t.png` 顶层（metatile layer 1）
   原版 GBA 按 layerType 把底层/顶层分到 BG3/BG2/BG1：NORMAL=底层在物件下、顶层在物件上；
   COVERED=整块在物件下；SPLIT=底层在物件下、顶层在物件上。
2. `data/overworld/attributes.json`：每个 tileset 的 512 个 metatile 属性
   （behavior 低 8 位、layerType 高 4 位）+ metatile 行为名→值表。
3. `assets/gba/overworld/sprites/`：全地图 object_events 用到的 NPC / 玩家精灵表（RGBA），
   以及 `data/overworld/sprites.json` 索引（frame 尺寸、帧数、来源）。

用法：python3 tools/export_gba_overworld_assets.py --src /tmp/pokeemerald
"""
import argparse
import json
import os
import re
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
NUM_METATILES_PRIMARY = 512
ATLAS_COLS = 16
METATILE_SIZE = 16


# ---------------------------------------------------------------------------
# tileset 读取（与 export_pokeemerald.py 同规则）
# ---------------------------------------------------------------------------

def parse_jasc_pal(path: Path):
    lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
    cols = []
    for line in lines[3:]:
        parts = line.split()
        if len(parts) >= 3:
            cols.append((int(parts[0]), int(parts[1]), int(parts[2])))
    while len(cols) < 16:
        cols.append((0, 0, 0))
    return cols[:16]


class TilesetRes:
    def __init__(self, directory: Path, name: str, meta_path: Path = None, attr_path: Path = None):
        self.dir = directory
        self.name = name
        meta_path = meta_path or (directory / "metatiles.bin")
        self.metas = meta_path.read_bytes()
        self.meta_count = len(self.metas) // 16
        img = Image.open(directory / "tiles.png").convert("P")
        self.tiles_idx = list(img.getdata())
        self.tiles_w = img.width
        self.tiles_h = img.height
        self.tile_count = (self.tiles_w // 8) * (self.tiles_h // 8)
        self.palettes = []
        for i in range(16):
            fp = directory / "palettes" / f"{i:02d}.pal"
            self.palettes.append(parse_jasc_pal(fp) if fp.exists() else [(0, 0, 0)] * 16)
        self.attributes = []
        ap = attr_path or (directory / "metatile_attributes.bin")
        if ap.exists():
            raw = ap.read_bytes()
            self.attributes = list(struct.unpack("<%dH" % (len(raw) // 2), raw[: (len(raw) // 2) * 2]))


_tile_cache = {}


def _tile_rgba(primary, secondary, tile_id, pal_idx):
    key = (primary.name, secondary.name, tile_id, pal_idx)
    if key in _tile_cache:
        return _tile_cache[key]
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


def render_metatile_layer(primary, secondary, meta_id, layer):
    src = primary if meta_id < 512 else secondary
    idx = meta_id if meta_id < 512 else meta_id - 512
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    if 0 <= idx < src.meta_count:
        base = idx * 16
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
    return img


def render_pair_layer_atlas(primary, secondary, layer):
    total = NUM_METATILES_PRIMARY + secondary.meta_count
    cols = ATLAS_COLS
    rows = (total + cols - 1) // cols
    atlas = Image.new("RGBA", (cols * METATILE_SIZE, rows * METATILE_SIZE), (0, 0, 0, 0))
    for i in range(total):
        atlas.paste(render_metatile_layer(primary, secondary, i, layer),
                    ((i % cols) * METATILE_SIZE, (i // cols) * METATILE_SIZE))
    return atlas


# ---------------------------------------------------------------------------
# 源数据解析：行为枚举 / 物件精灵
# ---------------------------------------------------------------------------

def parse_behaviors(src: Path):
    text = (src / "include/constants/metatile_behaviors.h").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"enum\s*\{(.*?)\};", text, re.S)
    names = {}
    val = 0
    if m:
        for line in m.group(1).splitlines():
            line = re.sub(r"//.*", "", line).strip().rstrip(",")
            if not line or line.startswith("#"):
                continue
            if "=" in line:
                k, v = line.split("=", 1)
                k = k.strip()
                try:
                    val = int(v.strip(), 0)
                except ValueError:
                    continue
                names[k] = val
            else:
                names[line] = val
            val += 1
    return names


def parse_object_graphics(src: Path):
    info_txt = (src / "src/data/object_events/object_event_graphics_info.h").read_text(encoding="utf-8", errors="ignore")
    info = {}
    for m in re.finditer(r"const struct ObjectEventGraphicsInfo gObjectEventGraphicsInfo_(\w+) = \{(.*?)\n\};", info_txt, re.S):
        body = m.group(2)
        w = re.search(r"\.width = (\d+)", body)
        h = re.search(r"\.height = (\d+)", body)
        im = re.search(r"\.images = (\w+)", body)
        pal = re.search(r"\.paletteTag = (\w+)", body)
        info[m.group(1)] = {
            "width": int(w.group(1)) if w else 16,
            "height": int(h.group(1)) if h else 32,
            "images": im.group(1) if im else "",
            "palette_tag": pal.group(1) if pal else "",
        }

    pic_txt = (src / "src/data/object_events/object_event_pic_tables.h").read_text(encoding="utf-8", errors="ignore")
    berry_txt = (src / "src/data/object_events/berry_tree_graphics_tables.h").read_text(encoding="utf-8", errors="ignore")
    pic_txt += "\n" + berry_txt
    tables = {}
    for m in re.finditer(r"(?:static const struct SpriteFrameImage|const struct SpriteFrameImage \*const) (sPicTable_\w+)\[\] = \{(.*?)\n\};", pic_txt, re.S):
        body = m.group(2)
        frames = re.findall(r"overworld_frame\((\w+),\s*(\d+),\s*(\d+),\s*(\d+)\)", body)
        if not frames:
            frames = [(s, "1", "1", "0") for s in re.findall(r"obj_frame_tiles\((\w+)\)", body)]
        if frames:
            # 出现次数最多的素材符号作为主图集（莓果树等动态表取首个/主精灵）
            counts = {}
            for fr in frames:
                counts[fr[0]] = counts.get(fr[0], 0) + 1
            primary = max(counts.items(), key=lambda kv: (kv[1], -frames.index(next(f for f in frames if f[0] == kv[0]))))[0]
            tables[m.group(1)] = {"frames": frames, "symbol": primary}

    gfx_txt = (src / "src/data/object_events/object_event_graphics.h").read_text(encoding="utf-8", errors="ignore")
    pics = {}
    for m in re.finditer(r'gObjectEventPic_(\w+)\[\] = INCGFX_U32\("([^"]+\.png)"', gfx_txt):
        pics["gObjectEventPic_" + m.group(1)] = m.group(2)

    ptr_txt = (src / "src/data/object_events/object_event_graphics_info_pointers.h").read_text(encoding="utf-8", errors="ignore")
    ptrs = {}
    for m in re.finditer(r"\[(OBJ_EVENT_GFX_\w+)\]\s*=\s*&gObjectEventGraphicsInfo_(\w+)", ptr_txt):
        ptrs[m.group(1)] = m.group(2)
    return info, tables, pics, ptrs


def parse_png_rgba(path: Path) -> Image.Image:
    """pokeemerald 4bpp PNG 为索引色，其内嵌调色板即对应 .pal（索引 0 透明）。"""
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


def export_sprites(src: Path, out_assets: Path, out_data: Path, used_gfx, fallback_gfx: str = "OBJ_EVENT_GFX_BOY_1"):
    info, tables, pics, ptrs = parse_object_graphics(src)
    sprite_dir = out_assets / "sprites"
    sprite_dir.mkdir(parents=True, exist_ok=True)
    index = {}
    missing = []
    for gfx in sorted(used_gfx):
        if gfx.startswith("OBJ_EVENT_GFX_VAR_"):
            continue
        ginfo_name = ptrs.get(gfx)
        if not ginfo_name or ginfo_name not in info:
            missing.append(gfx)
            continue
        ginfo = info[ginfo_name]
        table = tables.get(ginfo["images"])
        if not table:
            missing.append(gfx)
            continue
        png_rel = pics.get(table["symbol"])
        if not png_rel:
            missing.append(gfx)
            continue
        png_path = src / png_rel
        if not png_path.exists():
            missing.append(gfx)
            continue
        rgba = parse_png_rgba(png_path)
        fw, fh = ginfo["width"], ginfo["height"]
        frames = max(1, rgba.width // fw)
        short = gfx.replace("OBJ_EVENT_GFX_", "").lower()
        out_png = sprite_dir / f"{short}.png"
        rgba.save(out_png)
        index[gfx] = {
            "file": f"sprites/{short}.png",
            "width": fw,
            "height": fh,
            "frames": frames,
            "source": png_rel,
            "info": ginfo_name,
        }
    # 补充：默认对象 / 玩家
    for extra in ("OBJ_EVENT_GFX_BRENDAN_NORMAL", "OBJ_EVENT_GFX_MAY_NORMAL", fallback_gfx):
        if extra in index:
            continue
        ginfo_name = ptrs.get(extra)
        ginfo = info.get(ginfo_name or "", None)
        table = tables.get((ginfo or {}).get("images", ""))
        png_rel = pics.get((table or {}).get("symbol", ""))
        if not ginfo or not table or not png_rel or not (src / png_rel).exists():
            continue
        rgba = parse_png_rgba(src / png_rel)
        fw, fh = ginfo["width"], ginfo["height"]
        short = extra.replace("OBJ_EVENT_GFX_", "").lower()
        rgba.save(sprite_dir / f"{short}.png")
        index[extra] = {"file": f"sprites/{short}.png", "width": fw, "height": fh,
                        "frames": max(1, rgba.width // fw), "source": png_rel, "info": ginfo_name}
    out_data.mkdir(parents=True, exist_ok=True)
    doc = {"fallback": fallback_gfx, "sprites": index, "missing": missing}
    (out_data / "sprites.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"  [sprites] 导出 {len(index)} 套，缺失 {len(missing)}：{missing[:8]}")


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/overworld"))
    ap.add_argument("--data", default=str(ROOT / "data/overworld"))
    args = ap.parse_args()
    src = Path(args.src)
    out_assets = Path(args.out)
    out_data = Path(args.data)
    out_assets.mkdir(parents=True, exist_ok=True)
    out_data.mkdir(parents=True, exist_ok=True)

    # ---- 读取项目布局与图集元数据 ----
    layouts = json.loads((ROOT / "data/layouts.json").read_text(encoding="utf-8"))
    atlases = json.loads((ROOT / "data/atlases.json").read_text(encoding="utf-8"))
    pairs = atlases["pairs"]
    pnames = sorted({p["primary"] for p in pairs.values()})
    snames = sorted({p["secondary"] for p in pairs.values()})
    print(f"[overworld] 布局 {len(layouts)}，图集组合 {len(pairs)}，主 tileset {len(pnames)}，副 {len(snames)}")

    # ---- 解析 tileset ----
    def resolve_dir(kind, name):
        root = src / "data/tilesets" / kind
        base = root / name
        if (base / "metatiles.bin").exists() and (base / "tiles.png").exists():
            return base, name, None, None
        # 兼容下划线变体：secret_base_blue_cave -> secret_base/blue_cave（共享父级 bin）
        if root.exists():
            for d in sorted(os.listdir(root), key=len, reverse=True):
                full = root / d
                if not full.is_dir():
                    continue
                if d.replace("_", "").lower() == name.replace("_", "").lower() and (full / "tiles.png").exists():
                    return full, d, full / "metatiles.bin", full / "metatile_attributes.bin"
                if name.startswith(d + "_"):
                    sub = full / name[len(d) + 1:]
                    if (sub / "tiles.png").exists():
                        return sub, name, full / "metatiles.bin", full / "metatile_attributes.bin"
        raise FileNotFoundError(f"找不到 tileset {kind}/{name}")

    ts_cache = {}
    attrs_out = {"primary": {}, "secondary": {}, "meta": {"count": NUM_METATILES_PRIMARY}}
    for kind, names in (("primary", pnames), ("secondary", snames)):
        for name in names:
            d, real, meta_p, attr_p = resolve_dir(kind, name)
            ts = TilesetRes(d, name, meta_p, attr_p)
            ts_cache[(kind, name)] = ts
            behavior = []
            layer = []
            for i in range(512):
                raw = ts.attributes[i] if i < len(ts.attributes) else 0
                behavior.append(raw & 0xFF)
                layer.append((raw >> 12) & 0xF)
            attrs_out[kind][name] = {
                "behavior": behavior,
                "layer": layer,
                "attribute_count": len(ts.attributes),
                "meta_count": ts.meta_count,
            }

    # ---- 分层图集 ----
    atlas_dir = out_assets / "atlases"
    atlas_dir.mkdir(parents=True, exist_ok=True)
    layer_meta = {}
    for key, meta in pairs.items():
        p = ts_cache.get(("primary", meta["primary"]))
        s = ts_cache.get(("secondary", meta["secondary"]))
        if p is None or s is None:
            continue
        b = render_pair_layer_atlas(p, s, 0)
        t = render_pair_layer_atlas(p, s, 1)
        b.save(atlas_dir / f"{key}_b.png")
        t.save(atlas_dir / f"{key}_t.png")
        layer_meta[key] = {
            "primary": meta["primary"], "secondary": meta["secondary"],
            "columns": ATLAS_COLS, "size": b.size,
            "count": NUM_METATILES_PRIMARY + s.meta_count,
        }
        print(f"  [atlas] {key}: {b.size[0]}x{b.size[1]} ({layer_meta[key]['count']} metatiles)")

    behaviors = parse_behaviors(src)
    (out_data / "attributes.json").write_text(
        json.dumps({"behaviors": behaviors, "tilesets": attrs_out, "atlases": layer_meta}, ensure_ascii=False),
        encoding="utf-8",
    )
    print(f"  [attributes] behavior {len(behaviors)} 项")

    # ---- NPC 精灵 ----
    used_gfx = {"OBJ_EVENT_GFX_BRENDAN_NORMAL", "OBJ_EVENT_GFX_MAY_NORMAL"}
    for f in (ROOT / "data/maps").glob("*.json"):
        try:
            m = json.loads(f.read_text(encoding="utf-8"))
        except Exception:
            continue
        for o in m.get("object_events", []):
            used_gfx.add(str(o.get("graphics_id", "")))
    export_sprites(src, out_assets, out_data, used_gfx)

    # ---- graphics id 数值表（解析 OBJ_EVENT_GFX_VAR_n 动态精灵用）----
    eo_txt = (src / "include/constants/event_objects.h").read_text(encoding="utf-8", errors="ignore")
    gfx_ids = {}
    for m in re.finditer(r"#define OBJ_EVENT_GFX_(\w+)\s+(\d+)", eo_txt):
        gfx_ids[m.group(1)] = int(m.group(2))
    for i in range(13):
        gfx_ids["VAR_%X" % i] = 240 + i
    (out_data / "gfx_ids.json").write_text(json.dumps(gfx_ids, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"  [gfx_ids] {len(gfx_ids)} 项")

    print("完成：", out_assets, out_data)


if __name__ == "__main__":
    main()

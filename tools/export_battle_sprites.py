#!/usr/bin/env python3
"""导出宝可梦战斗大图（front / back）供战斗场景使用。

从 pokeemerald 的 graphics/pokemon/<species>/{front,back}.png 读取索引色 PNG
（索引 0 透明），取首帧 64×64 转成 RGBA，输出：
  assets/gba/battle/mons/<species>.png       正面（敌方）
  assets/gba/battle/mons/back_<species>.png  背面（我方）
多帧 front（64×256，如 POOCHYENA）取顶部首帧。
CASTFORM 用 normal/ 形态，UNOWN 用 a/ 形态。
同时写出 data/battle/sprites.json 清单（物种键 -> 正面/背面相对路径）。
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def parse_pic_coords(path, table_name):
    """解析 gMonFrontPicCoords / gMonBackPicCoords 的 y_offset（64×64 帧内图像底部留白）。"""
    if not Path(path).exists():
        return {}
    txt = Path(path).read_text(encoding="utf-8", errors="ignore")
    m = re.search(table_name + r"\[\]\s*=\s*\{(.*?)\};", txt, re.S)
    if not m:
        return {}
    out = {}
    for mm in re.finditer(r"\[SPECIES_([A-Z0-9_]+)\]\s*=\s*\{[^}]*?\.y_offset\s*=\s*(-?\d+)", m.group(1)):
        out[mm.group(1)] = int(mm.group(2))
    return out


def parse_elevation(path):
    """解析 gEnemyMonElevation（飞行/飘浮宝可梦在敌方站位上的抬高像素）。"""
    if not Path(path).exists():
        return {}
    txt = Path(path).read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"gEnemyMonElevation\[[^\]]*\]\s*=\s*\{(.*?)\};", txt, re.S)
    if not m:
        return {}
    out = {}
    for mm in re.finditer(r"\[SPECIES_([A-Z0-9_]+)\]\s*=\s*(\d+)", m.group(1)):
        out[mm.group(1)] = int(mm.group(2))
    return out


def parse_png_rgba_first_frame(path, frame_h=64):
    """索引色 PNG -> RGBA，只取首帧（顶部 frame_h 像素），索引 0 透明。"""
    from PIL import Image
    im = Image.open(path).convert("P")
    pal = im.getpalette() or []
    # 只裁首帧
    im = im.crop((0, 0, min(64, im.width), min(frame_h, im.height)))
    rgba = Image.new("RGBA", im.size, (0, 0, 0, 0))
    src = im.load()
    dst = rgba.load()
    for y in range(im.height):
        for x in range(im.width):
            idx = src[x, y]
            if idx == 0:
                continue
            r = pal[idx * 3] if idx * 3 < len(pal) else 0
            g = pal[idx * 3 + 1] if idx * 3 + 1 < len(pal) else 0
            b = pal[idx * 3 + 2] if idx * 3 + 2 < len(pal) else 0
            dst[x, y] = (r, g, b, 255)
    return rgba


def resolve_dir(src, species):
    """返回该物种在 graphics/pokemon 下的目录相对路径。"""
    low = species.lower()
    base = src / "graphics" / "pokemon" / low
    if species == "CASTFORM":
        base = src / "graphics" / "pokemon" / "castform" / "normal"
    elif species.startswith("UNOWN"):
        base = src / "graphics" / "pokemon" / "unown" / "a"
    return base


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/battle"))
    ap.add_argument("--data", default=str(ROOT / "data/battle"))
    args = ap.parse_args()
    src = Path(args.src)
    out_assets = Path(args.out)
    out_data = Path(args.data)
    mon_dir = out_assets / "mons"
    mon_dir.mkdir(parents=True, exist_ok=True)
    out_data.mkdir(parents=True, exist_ok=True)

    species = list(json.loads((ROOT / "data/pokemon.json").read_text(encoding="utf-8"))["species"].keys())
    # 原版每物种的 64×64 帧内底部留白与敌方抬高（站立 / 飞行站位）
    front_y = parse_pic_coords(
        src / "src/data/pokemon_graphics/front_pic_coordinates.h", "gMonFrontPicCoords")
    back_y = parse_pic_coords(
        src / "src/data/pokemon_graphics/back_pic_coordinates.h", "gMonBackPicCoords")
    elev = parse_elevation(
        src / "src/data/pokemon_graphics/enemy_mon_elevation.h")
    index = {}
    missing = []
    front_cnt = back_cnt = 0
    for sp in species:
        base = resolve_dir(src, sp)
        fp = base / "front.png"
        bp = base / "back.png"
        entry = {
            "front": f"mons/{sp}.png", "back": f"mons/back_{sp}.png",
            "front_y_offset": int(front_y.get(sp, 0)),
            "back_y_offset": int(back_y.get(sp, 0)),
            "elevation": int(elev.get(sp, 0)),
        }
        ok = True
        if fp.exists():
            try:
                parse_png_rgba_first_frame(fp).save(mon_dir / f"{sp}.png")
                front_cnt += 1
            except Exception as e:
                missing.append(f"{sp}:front:{e}")
                ok = False
        else:
            missing.append(f"{sp}:front:no file")
            ok = False
        if bp.exists():
            try:
                parse_png_rgba_first_frame(bp).save(mon_dir / f"back_{sp}.png")
                back_cnt += 1
            except Exception as e:
                missing.append(f"{sp}:back:{e}")
                ok = False
        else:
            missing.append(f"{sp}:back:no file")
            ok = False
        if ok:
            index[sp] = entry

    doc = {
        "version": 1,
        "source": "pokeemerald graphics/pokemon/<species>/{front,back}.png",
        "frame_size": [64, 64],
        "count": len(index),
        "sprites": index,
    }
    (out_data / "sprites.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[battle-sprites] front {front_cnt} / back {back_cnt} / species {len(index)}/{len(species)}")
    if missing:
        print("[battle-sprites] missing:", missing[:20])
        sys.exit(2)


if __name__ == "__main__":
    main()

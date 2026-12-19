#!/usr/bin/env python3
"""导出 pokeemerald 训练家立绘（战斗出场人物）素材与映射表。

来源：
  graphics/trainers/front_pics/*.png   敌方训练家正面 64×64
  graphics/trainers/back_pics/*.png    玩家背面 64×64×N 帧（brendan/may 等 64×256）
  src/data/graphics/trainers.h         立绘常量 -> 文件名
  src/data/trainer_graphics/front_pic_tables.h  TRAINER_PIC_* -> 立绘常量
  src/data/trainers.h                  训练家 -> trainerPic（按训练家 id）
输出：
  assets/gba/battle/trainers/front/<name>.png
  assets/gba/battle/trainers/back/<name>.png
  data/battle/trainer_pics.json
"""
import argparse
import json
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def indexed_to_rgba(path):
    im = Image.open(path)
    if im.mode == "RGBA":
        return im
    pal = im.getpalette() or []
    src = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            idx = src[x, y]
            if idx == 0:
                continue
            o = idx * 3
            if o + 2 >= len(pal):
                continue
            dst[x, y] = (pal[o], pal[o + 1], pal[o + 2], 255)
    return out


def parse_pic_files(src):
    """gTrainerFrontPic_X -> front_pics/<file>.png"""
    txt = (src / "src/data/graphics/trainers.h").read_text(encoding="utf-8", errors="ignore")
    out = {}
    for m in re.finditer(r'gTrainerFrontPic_([A-Za-z0-9_]+)\[\]\s*=\s*INCGFX_U32\("graphics/trainers/front_pics/([^"]+)"', txt):
        out[m.group(1)] = m.group(2)
    return out


def parse_pic_enum_order(src):
    """按 gTrainerFrontPicTable 顺序得到 TRAINER_PIC_<NAME> -> gTrainerFrontPic_X"""
    consts_txt = (src / "include/constants/trainers.h").read_text(encoding="utf-8", errors="ignore")
    enum = {}
    for m in re.finditer(r"#define\s+TRAINER_PIC_([A-Za-z0-9_]+)\s+(\d+)", consts_txt):
        enum[int(m.group(2))] = m.group(1)
    tab_txt = (src / "src/data/trainer_graphics/front_pic_tables.h").read_text(encoding="utf-8", errors="ignore")
    ordered = re.findall(r"TRAINER_SPRITE\(([A-Za-z0-9_]+),\s*gTrainerFrontPic_([A-Za-z0-9_]+),", tab_txt)
    out = {}
    for i, (name, sym) in enumerate(ordered):
        key = enum.get(i, name)
        out[key] = sym
    return out


def parse_trainers(src):
    """TRAINER_X -> 立绘常量 key / 名称 / 双打标记"""
    txt = (src / "src/data/trainers.h").read_text(encoding="utf-8", errors="ignore")
    out = {}
    blocks = re.split(r"\n\s*\[TRAINER_([A-Za-z0-9_]+)\]\s*=\s*\{", txt)
    for i in range(1, len(blocks), 2):
        tid = blocks[i]
        body = blocks[i + 1]
        pm = re.search(r"\.trainerPic\s*=\s*TRAINER_PIC_([A-Za-z0-9_]+)", body)
        if not pm:
            continue
        nm = re.search(r'\.trainerName\s*=\s*_\("([^"]*)"\)', body)
        cl = re.search(r"\.trainerClass\s*=\s*TRAINER_CLASS_([A-Za-z0-9_]+)", body)
        db = re.search(r"\.doubleBattle\s*=\s*(TRUE|FALSE)", body)
        out[tid] = {
            "pic": pm.group(1),
            "name": nm.group(1) if nm else "",
            "class": cl.group(1) if cl else "",
            "double_battle": bool(db and db.group(1) == "TRUE"),
        }
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/battle/trainers"))
    args = ap.parse_args()
    src = Path(args.src)
    out_dir = Path(args.out)
    front_src_dir = src / "graphics/trainers/front_pics"
    back_src_dir = src / "graphics/trainers/back_pics"
    out_front = out_dir / "front"
    out_back = out_dir / "back"
    out_front.mkdir(parents=True, exist_ok=True)
    out_back.mkdir(parents=True, exist_ok=True)

    pic_files = parse_pic_files(src)  # X -> filename
    enum_to_sym = parse_pic_enum_order(src)  # TRAINER_PIC_<NAME> -> gTrainerFrontPic_X

    # 导出全部正面立绘（统一转 RGBA）
    front_count = 0
    exported = {}
    for p in sorted(front_src_dir.glob("*.png")):
        indexed_to_rgba(p).save(out_front / p.name)
        exported[p.name] = "trainers/front/" + p.name
        front_count += 1

    # 导出背面立绘（多帧竖直条带，保持原尺寸）
    back_count = 0
    back_map = {}
    for p in sorted(back_src_dir.glob("*.png")):
        im = Image.open(p)
        if im.mode != "RGBA":
            im = indexed_to_rgba(p)
        im.save(out_back / p.name)
        back_map[p.stem] = "trainers/back/" + p.name
        back_count += 1

    # 训练家 id -> 正面立绘
    trainer_blocks = parse_trainers(src)
    trainers = {}
    for tid, info in trainer_blocks.items():
        sym = enum_to_sym.get(info["pic"], info["pic"])
        fname = pic_files.get(sym)
        rel = exported.get(fname, "")
        if rel == "":
            continue
        trainers[tid] = {
            "name": info["name"],
            "class": info["class"],
            "front": rel,
            "double_battle": info["double_battle"],
        }

    data = {
        "count": len(trainers),
        "front_count": front_count,
        "back_count": back_count,
        "trainers": trainers,
        "back": back_map,
    }
    out_json = ROOT / "data/battle/trainer_pics.json"
    out_json.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[trainer-pics] front {front_count} / back {back_count} / trainers {len(trainers)}")
    sample = ["SAWYER_1", "GRUNT_AQUA_HIDEOUT_1", "TATE_AND_LIZA_1"]
    for k in sample:
        print(" ", k, trainers.get(k))


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001
        print(f"[trainer-pics] error: {exc}")
        sys.exit(1)

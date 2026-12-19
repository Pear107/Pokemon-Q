#!/usr/bin/env python3
"""导出原版宝可梦绿宝石的门开合动画资源。

原版 `src/field_door.c` 中每种门样式是一张 16×96 的 4bpp 索引色 PNG，
纵向排列 6 个 16×16 的 tile 帧（开门/关门时通过复制不同 offset 的 tile
到 VRAM 实现门板滑动）。本工具：

1. `assets/gba/overworld/doors/<style>.png`
   把内嵌调色板转为 RGBA（索引 0 透明），仍为 16×96 的 6 帧纵向帧表。
2. `data/overworld/doors.json`
   - `styles`: 样式名 -> {file, sound, size, palette:[8 个调色板号]}
   - `by_metatile`: 门底格 metatile 编号(str) -> 样式名
   - `pal_frames`: 每帧由哪两个 tile 块组成（开门序列），来自
     `sDoorOpenAnimFrames` = {-1(关), 0, 0x100, 0x200} 的 tile 偏移语义。
     由于 Godot 端按 16×16 metatile 绘制，我们用纵向 6 帧的「上下半门」
     组合：block0/1 = 关闭门顶/底，block2/3 = 开门中，block4/5 = 全开。

用法：python3 tools/export_door_anims.py --src /tmp/pokeemerald
"""
import argparse
import json
import re
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

# 门动画帧：原版 sDoorOpenAnimFrames 的 4 个阶段（tile 偏移 -1,0,0x100,0x200）
# 在 Godot 里用 6 块纵向帧拼成上下两格 metatile 的 4 个动画阶段：
#   phase0(关)=block0,block1 ; phase1=block2,block3 ; phase2(开)=block4,block5
# 再回到全开保持稳定。size2（对战塔多走廊门）用双倍宽度，本复刻统一按 size1 处理。
DOOR_PHASES = [
    [0, 1],   # 关闭 / 起始
    [2, 3],   # 半开
    [4, 5],   # 全开
]


def parse_png_rgba(path: Path) -> Image.Image:
    im = Image.open(path).convert("P")
    pal = im.getpalette() or []
    rgba = Image.new("RGBA", im.size, (0, 0, 0, 0))
    src = im.load()
    dst = rgba.load()
    for y in range(im.height):
        for x in range(im.width):
            i = src[x, y]
            if i == 0:
                continue
            r = pal[i * 3] if i * 3 < len(pal) else 255
            g = pal[i * 3 + 1] if i * 3 + 1 < len(pal) else 255
            b = pal[i * 3 + 2] if i * 3 + 2 < len(pal) else 255
            dst[x, y] = (r, g, b, 255)
    return rgba


def parse_metatile_labels(src: Path) -> dict:
    labels = {}
    p = src / "include/constants/metatile_labels.h"
    if not p.exists():
        return labels
    for line in p.read_text(encoding="utf-8", errors="ignore").splitlines():
        m = re.match(r"\s*#define\s+(METATILE_\w+)\s+(0x[0-9A-Fa-f]+|\d+)", line)
        if not m:
            continue
        try:
            val = int(m.group(2), 0)
        except ValueError:
            continue
        labels[m.group(1)] = val
    return labels


def parse_door_table(src: Path) -> list:
    """解析 sDoorAnimGraphicsTable 的每一行 -> (metatile_expr, style, sound, size, palette_name)。"""
    p = src / "src/field_door.c"
    text = p.read_text(encoding="utf-8", errors="ignore") if p.exists() else ""
    # 先收集 INCGFX 里 style 名 -> png 文件；调色板数组名 -> [8 个数字]
    gfx_map = {}
    for m in re.finditer(r'INCGFX_U8\("graphics/door_anims/(\w+)\.png"', text):
        # 变量名为 sDoorAnimTiles_<Style>
        pos = m.start()
        var = re.findall(r"sDoorAnimTiles_(\w+)\s*\[\]\s*=\s*INCGFX_U8", text[max(0, pos - 80):pos + 40])
        if var:
            gfx_map[var[-1]] = m.group(1)
    pal_map = {}
    for m in re.finditer(r"static const u8 (sDoorAnimPalettes_\w+)\[\]\s*=\s*\{([^}]*)\}", text):
        nums = [int(x) for x in re.findall(r"\d+", m.group(2))]
        pal_map[m.group(1)] = nums
    sound_map = {"DOOR_SOUND_NORMAL": "normal", "DOOR_SOUND_SLIDING": "sliding", "DOOR_SOUND_ARENA": "arena"}
    rows = []
    for m in re.finditer(
        r"\{\s*(\w+|0x[0-9A-Fa-f]+)\s*,\s*(DOOR_SOUND_\w+)\s*,\s*(\d+)\s*,\s*(sDoorAnimTiles_\w+)\s*,\s*(sDoorAnimPalettes_\w+)\s*\}",
        text,
    ):
        metatile_expr, sound, size, tiles_var, pal_var = m.groups()
        style = gfx_map.get(tiles_var.replace("sDoorAnimTiles_", ""), None)
        if style is None:
            continue
        rows.append({
            "metatile_expr": metatile_expr,
            "style": style,
            "sound": sound_map.get(sound, "normal"),
            "size": int(size),
            "palette": pal_map.get(pal_var, []),
        })
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    args = ap.parse_args()
    src = Path(args.src)

    labels = parse_metatile_labels(src)
    rows = parse_door_table(src)
    out_dir = ROOT / "assets/gba/overworld/doors"
    out_dir.mkdir(parents=True, exist_ok=True)

    styles = {}
    by_metatile = {}
    seen = set()
    for row in rows:
        style = row["style"]
        png = src / "graphics/door_anims" / (style + ".png")
        if not png.exists():
            continue
        if style not in seen:
            seen.add(style)
            rgba = parse_png_rgba(png)
            rgba.save(out_dir / (style + ".png"))
            styles[style] = {
                "file": style + ".png",
                "sound": row["sound"],
                "size": row["size"],
                "palette": row["palette"],
                "frames": rgba.height // 16,
            }
        expr = row["metatile_expr"]
        mt = labels.get(expr)
        if mt is None and expr.lower().startswith("0x"):
            try:
                mt = int(expr, 0)
            except ValueError:
                mt = None
        if mt is not None:
            by_metatile[str(mt)] = style

    doc = {
        "source": "pokeemerald src/field_door.c + graphics/door_anims",
        "frame_w": 16,
        "frame_h": 16,
        "phases": DOOR_PHASES,
        "styles": styles,
        "by_metatile": by_metatile,
    }
    data_path = ROOT / "data/overworld/doors.json"
    data_path.write_text(json.dumps(doc, ensure_ascii=False, indent=2), encoding="utf-8")
    print("导出门样式 %d 种，metatile 映射 %d 条" % (len(styles), len(by_metatile)))
    print("样式:", ", ".join(sorted(styles))[:400])


if __name__ == "__main__":
    main()

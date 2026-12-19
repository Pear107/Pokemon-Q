#!/usr/bin/env python3
"""导出主角各形态贴图（Mach/Acro 自行车、冲浪、钓鱼、field_move 跳跃）。

从 pokeemerald 的 graphics/object_events/pics/people/{brendan,may}/ 读取
索引色 PNG（索引 0 透明），转成 RGBA，并追加到 data/overworld/sprites.json。
帧宽高沿用 OBJ_EVENT_GFX_* 的 ginfo（通常 16×32）。
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def parse_png_rgba(path):
    from PIL import Image
    im = Image.open(path).convert("P")
    pal = im.getpalette() or []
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


# gfx_id -> (目录, 文件名)
FORMS = {
    "OBJ_EVENT_GFX_BRENDAN_MACH_BIKE": ("brendan", "mach_bike"),
    "OBJ_EVENT_GFX_BRENDAN_ACRO_BIKE": ("brendan", "acro_bike"),
    "OBJ_EVENT_GFX_BRENDAN_SURFING": ("brendan", "surfing"),
    "OBJ_EVENT_GFX_BRENDAN_FISHING": ("brendan", "fishing"),
    "OBJ_EVENT_GFX_BRENDAN_FIELD_MOVE": ("brendan", "field_move"),
    "OBJ_EVENT_GFX_MAY_MACH_BIKE": ("may", "mach_bike"),
    "OBJ_EVENT_GFX_MAY_ACRO_BIKE": ("may", "acro_bike"),
    "OBJ_EVENT_GFX_MAY_SURFING": ("may", "surfing"),
    "OBJ_EVENT_GFX_MAY_FISHING": ("may", "fishing"),
    "OBJ_EVENT_GFX_MAY_FIELD_MOVE": ("may", "field_move"),
}


def parse_ginfo(src):
    info_txt = (src / "src/data/object_events/object_event_graphics_info.h").read_text(encoding="utf-8", errors="ignore")
    ptr_txt = (src / "src/data/object_events/object_event_graphics_info_pointers.h").read_text(encoding="utf-8", errors="ignore")
    info = {}
    for m in re.finditer(r"const struct ObjectEventGraphicsInfo gObjectEventGraphicsInfo_(\w+) = \{(.*?)\n\};", info_txt, re.S):
        body = m.group(2)
        w = re.search(r"\.width = (\d+)", body)
        h = re.search(r"\.height = (\d+)", body)
        info[m.group(1)] = (int(w.group(1)) if w else 16, int(h.group(1)) if h else 32)
    ptrs = {}
    for m in re.finditer(r"\[(OBJ_EVENT_GFX_\w+)\]\s*=\s*&gObjectEventGraphicsInfo_(\w+)", ptr_txt):
        ptrs[m.group(1)] = m.group(2)
    return info, ptrs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/overworld"))
    ap.add_argument("--data", default=str(ROOT / "data/overworld"))
    args = ap.parse_args()
    src = Path(args.src)
    out_assets = Path(args.out)
    out_data = Path(args.data)
    sprite_dir = out_assets / "sprites"
    sprite_dir.mkdir(parents=True, exist_ok=True)

    info, ptrs = parse_ginfo(src)
    doc = json.loads((out_data / "sprites.json").read_text(encoding="utf-8"))
    index = doc["sprites"]
    exported = 0
    missing = []
    for gfx, (subdir, fname) in FORMS.items():
        png_rel = f"graphics/object_events/pics/people/{subdir}/{fname}.png"
        png_path = src / png_rel
        if not png_path.exists():
            missing.append(gfx)
            continue
        rgba = parse_png_rgba(png_path)
        ginfo_name = ptrs.get(gfx, "")
        fw, fh = info.get(ginfo_name, (16, 32))
        # 冲浪等贴图帧宽可能是 16，height 32；个别 ginfo 用 32 宽，需按图片实际帧宽校验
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
        exported += 1
        print(f"  {short}: {rgba.size} {fw}x{fh} frames={frames}")
    doc["missing"] = sorted(set(doc.get("missing", [])) - set(FORMS))
    (out_data / "sprites.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[player-forms] 导出 {exported}/{len(FORMS)} 套形态贴图，缺失 {missing}")
    if missing:
        sys.exit(2)


if __name__ == "__main__":
    main()

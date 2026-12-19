#!/usr/bin/env python3
"""导出 pokeemerald 原版宝可梦详情（SUMMARY）界面素材，供战斗场景的 SUMMARY 界面使用。

来源与输出（assets/gba/battle/summary/）：
  graphics/summary_screen/tiles.png + page_{info,skills,battle_moves,contest_moves}.bin
      -> bg_info.png / bg_skills.png / bg_moves.png / bg_contest.png 240×160（按 32×32 tilemap 渲染并裁到屏幕）
  graphics/types/*.png -> types/<TYPE>.png 32×16 属性 / 招式属性标签
  graphics/types/contest_{cool,beauty,cute,smart,tough}.png -> contest/<CATEGORY>.png 32×16
  graphics/summary_screen/a_button.png / b_button.png -> a_button.png / b_button.png 16×16 按键图标
  graphics/summary_screen/tiles.png (tile 0x3A / 0x3C, palette bank 1) -> heart_appeal_filled.png / heart_jam_filled.png 8×8
  graphics/pokenav/ribbons/icons_big.png + icons1..5.pal -> ribbons/<RIBBON_KEY>.png 32×32（32 种缎带）

说明：
  - tiles.png 自带 128 色（8 个 16 色 bank）调色板；tilemap 条目的 bits 12-15 选 bank。
  - 索引 0 在 GBA BG 上显示 backdrop 色（tiles 调色板 bank0 的第 0 色，米绿 180,180,115）。
  - page_* 是 32×32（宽 32 tile）的屏幕 tilemap，裁出左上 240×160。
"""
import argparse
import json
import re
import struct
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

SUMMARY_PAGES = {
    "info": "page_info.bin",
    "skills": "page_skills.bin",
    "moves": "page_battle_moves.bin",
    "contest": "page_contest_moves.bin",
}

CONTEST_CATEGORY_FILES = {
    "COOL": "contest_cool",
    "BEAUTY": "contest_beauty",
    "CUTE": "contest_cute",
    "SMART": "contest_smart",
    "TOUGH": "contest_tough",
}

# 原版 pokenav_ribbons_summary.c sRibbonGfxData：ribbon key -> (icons_big 帧 0..11, 调色板 1..5)
RIBBON_GFX = {
    "CHAMPION_RIBBON": (0, 1),
    "COOL_RIBBON_NORMAL": (1, 1), "COOL_RIBBON_SUPER": (2, 1), "COOL_RIBBON_HYPER": (3, 1), "COOL_RIBBON_MASTER": (4, 1),
    "BEAUTY_RIBBON_NORMAL": (1, 2), "BEAUTY_RIBBON_SUPER": (2, 2), "BEAUTY_RIBBON_HYPER": (3, 2), "BEAUTY_RIBBON_MASTER": (4, 2),
    "CUTE_RIBBON_NORMAL": (1, 3), "CUTE_RIBBON_SUPER": (2, 3), "CUTE_RIBBON_HYPER": (3, 3), "CUTE_RIBBON_MASTER": (4, 3),
    "SMART_RIBBON_NORMAL": (1, 4), "SMART_RIBBON_SUPER": (2, 4), "SMART_RIBBON_HYPER": (3, 4), "SMART_RIBBON_MASTER": (4, 4),
    "TOUGH_RIBBON_NORMAL": (1, 5), "TOUGH_RIBBON_SUPER": (2, 5), "TOUGH_RIBBON_HYPER": (3, 5), "TOUGH_RIBBON_MASTER": (4, 5),
    "WINNING_RIBBON": (5, 1), "VICTORY_RIBBON": (6, 1), "ARTIST_RIBBON": (7, 2), "EFFORT_RIBBON": (8, 3),
    "MARINE_RIBBON": (9, 2), "LAND_RIBBON": (9, 4), "SKY_RIBBON": (9, 5),
    "COUNTRY_RIBBON": (10, 4), "NATIONAL_RIBBON": (10, 5),
    "EARTH_RIBBON": (11, 1), "WORLD_RIBBON": (11, 2),
}

TYPE_ICON_FILES = {
    "NORMAL": "normal",
    "FIGHTING": "fight",
    "FLYING": "flying",
    "POISON": "poison",
    "GROUND": "ground",
    "ROCK": "rock",
    "BUG": "bug",
    "GHOST": "ghost",
    "STEEL": "steel",
    "MYSTERY": "mystery",
    "FIRE": "fire",
    "WATER": "water",
    "GRASS": "grass",
    "ELECTRIC": "electric",
    "PSYCHIC": "psychic",
    "ICE": "ice",
    "DRAGON": "dragon",
    "DARK": "dark",
}


def render_page(src: Path, bin_name: str) -> Image.Image:
    """渲染原版 summary 页 tilemap（32×32 tiles，裁 240×160）为带透明层的 RGBA。

    GBA 4bpp 图块像素 = PNG 像素值低 4 位（gbagfx ConvertBitDepth 取 mod 16），
    调色板 bank 由 tilemap 条目 bit12-15 指定，所以最终颜色索引 = bank*16 + (c & 15)；
    低 4 位为 0 的像素透明（GBA BG 色 0 透明，显示下层/backdrop）。
    """
    gfx = Image.open(src / "graphics/summary_screen/tiles.png").convert("P")
    pal = gfx.getpalette()
    gpx = gfx.load()
    gw, gh = gfx.size
    raw = (src / "graphics/summary_screen" / bin_name).read_bytes()
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    W, H = 32, 32
    out = Image.new("RGBA", (W * 8, H * 8), (0, 0, 0, 0))
    dst = out.load()
    for idx in range(min(W * H, len(entries))):
        e = entries[idx]
        tid = e & 0x3FF
        hf = (e >> 10) & 1
        vf = (e >> 11) & 1
        pb = (e >> 12) & 0xF
        tx = idx % W
        ty = idx // W
        bx = (tid % (gw // 8)) * 8
        by = (tid // (gw // 8)) * 8
        if by + 8 > gh:
            continue
        for y in range(8):
            for x in range(8):
                sx = bx + (7 - x if hf else x)
                sy = by + (7 - y if vf else y)
                ci = gpx[sx, sy] & 0xF
                if ci == 0:
                    continue
                pi = pb * 16 + ci
                if pi * 3 + 2 < len(pal):
                    dst[tx * 8 + x, ty * 8 + y] = (pal[pi * 3], pal[pi * 3 + 1], pal[pi * 3 + 2], 255)
    return out.crop((0, 0, 240, 160))


def export_backgrounds(src: Path, out_dir: Path) -> int:
    """按原版 BG 叠加顺序合成三页底图：BG3 info ← BG2 skills ← BG1 moves，最底为 backdrop。"""
    gfx = Image.open(src / "graphics/summary_screen/tiles.png").convert("P")
    pal = gfx.getpalette()
    backdrop = (pal[0], pal[1], pal[2], 255)
    pages = {k: render_page(src, b) for k, b in SUMMARY_PAGES.items()}
    bg_outputs = {
        "info": ["info"],
        "skills": ["info", "skills"],
        "moves": ["info", "skills", "moves"],
        "contest": ["info", "skills", "contest"],
    }
    for key, layers in bg_outputs.items():
        composite = Image.new("RGBA", (240, 160), backdrop)
        for layer_key in layers:
            composite.alpha_composite(pages[layer_key])
        composite.convert("RGB").save(out_dir / ("bg_%s.png" % key))
    return len(bg_outputs)


def export_type_icons(src: Path, out_dir: Path) -> int:
    tdir = out_dir / "types"
    tdir.mkdir(parents=True, exist_ok=True)
    done = 0
    for key, fn in TYPE_ICON_FILES.items():
        fp = src / "graphics/types" / (fn + ".png")
        if not fp.exists():
            print("[battle-summary] missing type icon", fp)
            continue
        im = Image.open(fp).convert("P")
        pal = im.getpalette() or []
        px = im.load()
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        dst = out.load()
        for y in range(im.height):
            for x in range(im.width):
                i = px[x, y]
                if i == 0:
                    continue
                if i * 3 + 2 < len(pal):
                    dst[x, y] = (pal[i * 3], pal[i * 3 + 1], pal[i * 3 + 2], 255)
        out.save(tdir / (key + ".png"))
        done += 1
    return done


def export_contest_categories(src: Path, out_dir: Path) -> int:
    tdir = out_dir / "contest"
    tdir.mkdir(parents=True, exist_ok=True)
    done = 0
    for key, fn in CONTEST_CATEGORY_FILES.items():
        fp = src / "graphics/types" / (fn + ".png")
        if not fp.exists():
            print("[battle-summary] missing contest category icon", fp)
            continue
        im = Image.open(fp).convert("P")
        pal = im.getpalette() or []
        px = im.load()
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        dst = out.load()
        for y in range(im.height):
            for x in range(im.width):
                i = px[x, y]
                if i == 0:
                    continue
                if i * 3 + 2 < len(pal):
                    dst[x, y] = (pal[i * 3], pal[i * 3 + 1], pal[i * 3 + 2], 255)
        out.save(tdir / (key + ".png"))
        done += 1
    return done


def export_heart_tiles(src: Path, out_dir: Path) -> int:
    """原版竞赛页爱心填充图块（tiles.png tile 0x3A appeal / 0x3C jam，窗口调色板 bank 1）。"""
    gfx = Image.open(src / "graphics/summary_screen/tiles.png").convert("P")
    pal = gfx.getpalette() or []
    px = gfx.load()
    done = 0
    for name, entry in (("heart_appeal_filled", 0x103A), ("heart_jam_filled", 0x103C)):
        tid = entry & 0x3FF
        bank = (entry >> 12) & 0xF
        bx = (tid % 16) * 8
        by = (tid // 16) * 8
        out = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
        dst = out.load()
        for y in range(8):
            for x in range(8):
                ci = px[bx + x, by + y] & 0xF
                pi = bank * 16 + ci
                if pi * 3 + 2 < len(pal):
                    if ci == 0:
                        # 心形图块自带不透明橄榄底色（原版直接整块写入 tilemap）
                        pi = bank * 16 + 0xE
                    dst[x, y] = (pal[pi * 3], pal[pi * 3 + 1], pal[pi * 3 + 2], 255)
        out.save(out_dir / (name + ".png"))
        done += 1
    return done


def _read_jasc_pal(path: Path):
    lines = [ln.strip() for ln in path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    out = []
    for ln in lines[3:]:
        parts = ln.split()
        if len(parts) >= 3:
            out.append((int(parts[0]), int(parts[1]), int(parts[2])))
    return out


def export_ribbon_icons(src: Path, out_dir: Path) -> int:
    fp = src / "graphics/pokenav/ribbons/icons_big.png"
    if not fp.exists():
        return 0
    im = Image.open(fp).convert("P")
    px = im.load()
    pdir = src / "graphics/pokenav/ribbons"
    palettes = {}
    for i in range(1, 6):
        pf = pdir / ("icons%d.pal" % i)
        if pf.exists():
            palettes[i] = _read_jasc_pal(pf)
    rdir = out_dir / "ribbons"
    rdir.mkdir(parents=True, exist_ok=True)
    done = 0
    for key, (frame, pal_idx) in RIBBON_GFX.items():
        pal = palettes.get(pal_idx)
        if pal is None:
            continue
        out = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        dst = out.load()
        for y in range(32):
            for x in range(32):
                idx = px[x, frame * 32 + y] & 0xF
                if idx == 0 or idx >= len(pal):
                    continue
                r, g, b = pal[idx]
                dst[x, y] = (r, g, b, 255)
        out.save(rdir / (key + ".png"))
        done += 1
    return done



def export_ribbon_bg(out_dir: Path) -> int:
    """缎带详情子界面背景 240×160（程序化像素风，非原版图块）：深绿织纹底 + 圆角纸卡 + 绿色渐变标题条 + 点阵网格区 + 底部 cream 说明框。"""
    W, H = 240, 160
    img = Image.new("RGB", (W, H), (26, 82, 64))
    px = img.load()
    # 深绿 2×2 斜纹编织底
    for y in range(H):
        for x in range(W):
            if ((x >> 1) + (y >> 1)) & 1:
                px[x, y] = (28, 88, 68)
            else:
                px[x, y] = (24, 78, 60)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W - 1, H - 1], outline=(12, 42, 34))
    # 四角小菱形饰点
    for cx, cy in ((4, 4), (235, 4), (4, 155), (235, 155)):
        d.point((cx, cy), fill=(120, 186, 134))
    # 卡片投影 + 圆角卡片（深绿 2px 外框 / 中绿 / 米白高光 / 纸底）
    d.rounded_rectangle([10, 10, 233, 153], radius=4, fill=(10, 34, 26))
    d.rounded_rectangle([8, 8, 231, 151], radius=4, fill=(26, 64, 44))
    d.rounded_rectangle([9, 9, 230, 150], radius=3, fill=(56, 110, 76))
    d.rounded_rectangle([10, 10, 229, 149], radius=3, fill=(255, 255, 244))
    d.rounded_rectangle([11, 11, 228, 148], radius=2, fill=(246, 248, 236))
    # 网格区淡点阵纸纹（每 8px 一点）
    for gy in range(30, 103, 8):
        for gx in range(15, 226, 8):
            if gx < 227 and gy < 104:
                px[gx, gy] = (226, 232, 212)
                if gx + 1 < 227:
                    px[gx + 1, gy] = (236, 241, 226)
    # 标题条：深绿描边 + 纵向渐变（上亮下暗）+ 顶部高光
    d.rounded_rectangle([12, 10, 227, 26], radius=3, fill=(24, 66, 40))
    grad = Image.new("RGB", (214, 15), (78, 154, 94))
    gp = grad.load()
    stops = {0: (176, 228, 152), 1: (126, 198, 124), 2: (110, 184, 114), 3: (92, 168, 102)}
    for yy in range(15):
        if yy in stops:
            c = stops[yy]
        elif yy in (11, 12, 13):
            c = (58, 124, 76)
        elif yy == 14:
            c = (34, 84, 50)
        else:
            c = (76, 150, 92)
        for xx in range(214):
            gp[xx, yy] = c
    mask = Image.new("L", (214, 15), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 213, 14], radius=2, fill=255)
    img.paste(grad, (13, 11), mask)
    # 标题条下沿金色细线（缎带金饰感）
    d.line([(14, 27), (225, 27)], fill=(226, 188, 92))
    d.line([(14, 28), (225, 28)], fill=(246, 248, 236))
    # 底部说明面板：2px 绿框 + cream 底（细横纹）
    d.rounded_rectangle([12, 105, 227, 147], radius=3, fill=(52, 100, 58))
    d.rounded_rectangle([14, 107, 225, 145], radius=2, fill=(255, 250, 222))
    for yy in range(108, 145, 3):
        d.line([(15, yy), (224, yy)], fill=(252, 245, 212))
    # 面板左上 1px 高光、右下 1px 暗边
    d.line([(15, 107), (224, 107)], fill=(255, 255, 246))
    d.line([(15, 146), (225, 146)], fill=(224, 206, 160))
    img.save(out_dir / "ribbon_bg.png")
    return 1

def export_buttons(src: Path, out_dir: Path) -> int:
    """A/B 按键图标：原版把位图索引直接 blit 进窗口缓冲，按 summary 调色板 bank 7 取色。"""
    cnt = 0
    tiles = Image.open(src / "graphics/summary_screen/tiles.png").convert("P")
    tpal = tiles.getpalette() or []
    for name in ("a_button", "b_button"):
        fp = src / "graphics/summary_screen" / (name + ".png")
        if not fp.exists():
            continue
        im = Image.open(fp).convert("P")
        px = im.load()
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        dst = out.load()
        for y in range(im.height):
            for x in range(im.width):
                i = px[x, y] & 0xF
                if i == 0:
                    continue
                pi = 7 * 16 + i
                if pi * 3 + 2 < len(tpal):
                    dst[x, y] = (tpal[pi * 3], tpal[pi * 3 + 1], tpal[pi * 3 + 2], 255)
        out.save(out_dir / (name + ".png"))
        cnt += 1
    return cnt


def export_move_selector(src: Path, out_dir: Path) -> int:
    """导出原版招式选中框 16×16 三段（左端 / 中段 / 右端翻转），红橙色 255,82,49。"""
    fp = src / "graphics/summary_screen/move_select.png"
    if not fp.exists():
        return 0
    im = Image.open(fp).convert("P")
    pal = im.getpalette() or []
    px = im.load()
    frames = {"left": 4, "mid": 5, "right": 4}
    for name, fi in frames.items():
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        dst = out.load()
        for y in range(16):
            for x in range(16):
                sx = 15 - x if name == "right" else x
                i = px[sx, fi * 16 + y]
                c = (pal[i * 3], pal[i * 3 + 1], pal[i * 3 + 2]) if i * 3 + 2 < len(pal) else (0, 0, 0)
                if c != (0, 0, 0):
                    dst[x, y] = (c[0], c[1], c[2], 255)
        out.save(out_dir / ("move_sel_%s.png" % name))
    return len(frames)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/battle/summary"))
    args = ap.parse_args()
    src = Path(args.src)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    bg = export_backgrounds(src, out_dir)
    types = export_type_icons(src, out_dir)
    buttons = export_buttons(src, out_dir)
    sels = export_move_selector(src, out_dir)
    cats = export_contest_categories(src, out_dir)
    hearts = export_heart_tiles(src, out_dir)
    ribbons = export_ribbon_icons(src, out_dir)
    ribbon_bg = export_ribbon_bg(out_dir)
    print(f"[battle-summary] bg {bg} / type icons {types}/{len(TYPE_ICON_FILES)} / buttons {buttons} / selector {sels}"
          f" / contest categories {cats} / hearts {hearts} / ribbons {ribbons} / ribbon bg {ribbon_bg}")


if __name__ == "__main__":
    main()

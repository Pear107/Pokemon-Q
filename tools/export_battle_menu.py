#!/usr/bin/env python3
"""导出 pokeemerald 原版背包 / 队伍（精灵）界面素材，供战斗场景的 BAG / POKéMON 菜单使用。

来源与输出（assets/gba/battle/menu/）：
  graphics/bag/menu.png + menu.bin + menu_male.pal   -> bag_bg.png 240×160（背包整屏背景）
  graphics/bag/bag_male.png（第 2 帧 ITEMS）          -> bag_items.png 64×64
  graphics/bag/bag_female.png（帧 1..5 / 第 2 帧）    -> bag_pockets_female.png 64×320 / bag_items_female.png 64×64（女主背包，同 bag.pal）
  graphics/items/icons/* + item_icon_table.h + *.pal  -> items/<KEY>.png 24×24（按 items.json 键名）
  graphics/party_menu/bg.png + bg.bin                 -> party_bg.png 240×160（条纹底图）
  graphics/party_menu/slot_{main,wide,wide_empty}.bin -> slot_main.png / slot_wide.png / *_sel.png / *_faint.png / slot_wide_empty.png
  graphics/party_menu/pokeball.png                    -> pokeball.png 32×64（两帧 32×32）
  graphics/pokemon/<species>/icon.png + icon_palette_* -> icons/<SPECIES>.png 32×64（上下两帧）
  graphics/fonts/latin_narrow.png + fonts.c           -> font_narrow.png + font_narrow_widths.json
"""
import argparse
import json
import re
import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def ascii_pal(path):
    """读取 JASC-PAL（RGB 三元组列表）。"""
    lines = Path(path).read_text(encoding="ascii", errors="ignore").splitlines()
    n = int(lines[2].strip())
    cols = []
    for ln in lines[3:3 + n]:
        parts = ln.split()
        if len(parts) >= 3:
            cols.append((int(parts[0]), int(parts[1]), int(parts[2])))
    return cols


def to_rgba_indexed(im, pal, transparent_zero=True, size=None):
    """索引色图（P 模式）按指定 16 色表转 RGBA。"""
    if size is not None:
        im = im.crop((0, 0, size[0], size[1]))
    src = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            idx = src[x, y]
            if transparent_zero and idx == 0:
                continue
            if idx < 0 or idx >= len(pal):
                continue
            dst[x, y] = (pal[idx][0], pal[idx][1], pal[idx][2], 255)
    return out


def render_tilemap_banks(gfx_path, map_bin, banks, w_tiles, h_tiles, transparent_zero=True):
    """渲染 tilemap：每图块 8×8，4bpp 像素值 & 0xF，调色板 bank 取条目 bits 12-15。

    banks: 长度 16 的列表，每项为 16 色（或 None 表示全透明）。
    """
    gfx = Image.open(gfx_path).convert("P")
    src = gfx.load()
    gw = gfx.width
    raw = Path(map_bin).read_bytes()
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    out = Image.new("RGBA", (w_tiles * 8, h_tiles * 8), (0, 0, 0, 0))
    dst = out.load()
    for idx in range(min(w_tiles * h_tiles, len(entries))):
        e = entries[idx]
        tid = e & 0x3FF
        hf = (e >> 10) & 1
        vf = (e >> 11) & 1
        pb = (e >> 12) & 0xF
        bank = banks[pb] if pb < len(banks) else None
        if bank is None:
            continue
        tx = idx % w_tiles
        ty = idx // w_tiles
        bx = (tid % (gw // 8)) * 8
        by = (tid // (gw // 8)) * 8
        if by >= gfx.height:
            continue
        for py in range(8):
            for px in range(8):
                sx = px if not hf else 7 - px
                sy = py if not vf else 7 - py
                ci = src[bx + sx, by + sy] & 0xF
                if ci == 0 and transparent_zero:
                    continue
                c = bank[ci]
                dst[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    return out


def render_slot(tiles_img, slot_bin, w, h, pal):
    """渲染队伍槽位框（图块取自 bg.png，颜色用传入的 16 色槽位调色板）。"""
    src = tiles_img.load()
    raw = Path(slot_bin).read_bytes()
    out = Image.new("RGBA", (w * 8, h * 8), (0, 0, 0, 0))
    dst = out.load()
    for ty in range(h):
        for tx in range(w):
            tid = raw[tx + ty * w]
            bx = (tid % 8) * 8
            by = (tid // 8) * 8
            for py in range(8):
                for px in range(8):
                    ci = src[bx + px, by + py] & 0xF
                    if ci == 0:
                        continue
                    c = pal[ci]
                    dst[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    return out


def export_bag(src, out_dir):
    bag = src / "graphics/bag"
    pal = ascii_pal(bag / "menu_male.pal")  # 32 色 = 2 个 16 色 bank
    banks = []
    for i in range(16):
        if i < len(pal) // 16:
            banks.append(pal[i * 16:(i + 1) * 16])
        else:
            banks.append(None)
    bg = render_tilemap_banks(bag / "menu.png", bag / "menu.bin", banks, 32, 32)
    bg.crop((0, 0, 240, 160)).save(out_dir / "bag_bg.png")

    # 背包本体（6 帧 64×64 竖直排列；ITEMS 口袋是第 2 帧）
    bag_img = Image.open(bag / "bag_male.png").convert("P")
    bag_pal = ascii_pal(bag / "bag.pal") if (bag / "bag.pal").exists() else None
    if bag_pal is None:
        p = bag_img.getpalette() or []
        bag_pal = [(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]) for i in range(min(16, len(p) // 3))]
    to_rgba_indexed(bag_img.crop((0, 64, 64, 128)), bag_pal).save(out_dir / "bag_items.png")

    # 5 个口袋的背包本体图（bag_male.png 帧 1..5 → bag_pockets.png 64×320，帧 i 对应口袋 i）
    pockets = Image.new("RGBA", (64, 320), (0, 0, 0, 0))
    for i in range(5):
        fr = to_rgba_indexed(bag_img.crop((0, (i + 1) * 64, 64, (i + 2) * 64)), bag_pal)
        pockets.paste(fr, (0, i * 64))
    pockets.save(out_dir / "bag_pockets.png")

    # 女性主角背包（原版 item_menu.c：gBagFemaleSpriteSheet = bag_female.png，同 bag.pal 调色板；
    # 绿色款）→ bag_pockets_female.png 64×320 + bag_items_female.png 64×64
    bag_female_img = Image.open(bag / "bag_female.png").convert("P")
    to_rgba_indexed(bag_female_img.crop((0, 64, 64, 128)), bag_pal).save(out_dir / "bag_items_female.png")
    pockets_f = Image.new("RGBA", (64, 320), (0, 0, 0, 0))
    for i in range(5):
        fr = to_rgba_indexed(bag_female_img.crop((0, (i + 1) * 64, 64, (i + 2) * 64)), bag_pal)
        pockets_f.paste(fr, (0, i * 64))
    pockets_f.save(out_dir / "bag_pockets_female.png")

    # 口袋指示方块：原版 menu.png tile 0x2B（当前口袋，红色方块）带 bank1 调色板 → 8×8 覆盖图块
    menu_atlas = Image.open(bag / "menu.png").convert("P")
    mpx = menu_atlas.load()
    bank1 = pal[16:32]
    dot = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
    dp = dot.load()
    tid = 0x2B
    bx = (tid % 16) * 8
    by = (tid // 16) * 8
    for yy in range(8):
        for xx in range(8):
            ci = mpx[bx + xx, by + yy] & 0xF
            c = bank1[ci] if ci < len(bank1) else (0, 0, 0)
            dp[xx, yy] = (c[0], c[1], c[2], 255)
    dot.save(out_dir / "pocket_dot_on.png")

    # 滚动/切换箭头：原版 graphics/interface/scroll_indicator.png（16×32 两帧：右箭头 / 下箭头）+ red.pal
    # 按 sSpriteAnimTable_ScrollArrowIndicator 的翻转组合烘焙成 16×64 四帧：0=LEFT 1=RIGHT 2=UP 3=DOWN
    si = Image.open(src / "graphics/interface/scroll_indicator.png").convert("P")
    spx = si.load()
    red = ascii_pal(src / "graphics/interface/red.pal")

    def arrow_frame(src_fy, flip_x=False, flip_y=False):
        fr = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        fp = fr.load()
        for yy in range(16):
            for xx in range(16):
                ci = spx[xx, src_fy + yy] & 0xF
                if ci == 0 or ci >= len(red):
                    continue
                c = red[ci]
                tx = 15 - xx if flip_x else xx
                ty = 15 - yy if flip_y else yy
                fp[tx, ty] = (c[0], c[1], c[2], 255)
        return fr

    arrows = Image.new("RGBA", (16, 64), (0, 0, 0, 0))
    # 枚举 SCROLL_ARROW_LEFT/RIGHT/UP/DOWN = 0..3：anim0=FRAME(0) → LEFT；anim1=FRAME(0,hFlip) → RIGHT
    # anim2=FRAME(4) → UP；anim3=FRAME(4,vFlip) → DOWN
    arrows.paste(arrow_frame(0, False, False), (0, 0))
    arrows.paste(arrow_frame(0, True, False), (0, 16))
    arrows.paste(arrow_frame(16, False, False), (0, 32))
    arrows.paste(arrow_frame(16, False, True), (0, 48))
    arrows.save(out_dir / "bag_arrows.png")

    # HM 行首小图标（16×16 “HM” 粉紫字）与已注册道具图标（24×16 红底黑字圆角 “SEL”）
    # 对应 graphics/bag/hm.png、graphics/bag/select_button.png（INCGFX 4bpp，PNG 自带 16 色调色板）
    for fn in ("hm.png", "select_button.png"):
        im = Image.open(bag / fn).convert("P")
        p_raw = im.getpalette() or []
        ip = [(p_raw[i * 3], p_raw[i * 3 + 1], p_raw[i * 3 + 2]) for i in range(min(16, len(p_raw) // 3))]
        out_im = Image.new("RGBA", im.size, (0, 0, 0, 0))
        sp = im.load()
        dp = out_im.load()
        for yy in range(im.height):
            for xx in range(im.width):
                ci = sp[xx, yy]
                # 索引 0 为 GBA 透明色；索引 10 是该图用的窗口底色 cream (255,255,205) 边框/圆角底
                if ci == 0 or ci == 10 or ci >= len(ip):
                    continue
                c = ip[ci]
                dp[xx, yy] = (c[0], c[1], c[2], 255)
        out_im.save(out_dir / fn)


def parse_item_icons(src, items_keys):
    """解析 item_icon_table.h + graphics/items.h，返回 KEY -> (gfx_png, pal_pal)。"""
    gfx_txt = (src / "src/data/graphics/items.h").read_text(encoding="utf-8", errors="ignore")
    icons = {}
    for m in re.finditer(
            r'const u32 gItemIcon_([A-Za-z0-9_]+)\[\]\s*=\s*INCGFX_U32\("([^"]+\.png)"', gfx_txt):
        icons[m.group(1)] = m.group(2)
    pals = {}
    for m in re.finditer(
            r'const u32 gItemIconPalette_([A-Za-z0-9_]+)\[\]\s*=\s*INCGFX_U32\("([^"]+\.pal)"', gfx_txt):
        pals[m.group(1)] = m.group(2)
    table = (src / "src/data/item_icon_table.h").read_text(encoding="utf-8", errors="ignore")
    mapping = {}
    for m in re.finditer(
            r"\[ITEM_([A-Z0-9_]+)\]\s*=\s*\{\s*gItemIcon_([A-Za-z0-9_]+)\s*,\s*gItemIconPalette_([A-Za-z0-9_]+)\s*\}",
            table):
        key = m.group(1)
        mapping[key] = (icons.get(m.group(2)), pals.get(m.group(3)))
    return mapping, mapping


def export_item_icons(src, out_dir, items_keys):
    out_items = out_dir / "items"
    out_items.mkdir(parents=True, exist_ok=True)
    mapping, _ = parse_item_icons(src, items_keys)
    done = 0
    missing = []
    for key in items_keys:
        entry = mapping.get(key)
        if not entry or not entry[0] or not entry[1]:
            missing.append(key)
            continue
        png_path = src / entry[0]
        pal_path = src / entry[1]
        if not png_path.exists() or not pal_path.exists():
            missing.append(key)
            continue
        pal = ascii_pal(pal_path)
        im = Image.open(png_path).convert("P")
        to_rgba_indexed(im, pal).save(out_items / (key + ".png"))
        done += 1
    if missing:
        print(f"[battle-menu] item icons missing {len(missing)}: {missing[:8]}")
    return done


def export_party(src, out_dir):
    pm = src / "graphics/party_menu"
    bg = Image.open(pm / "bg.png").convert("P")
    raw_pal = bg.getpalette() or []
    cols = [(raw_pal[i * 3], raw_pal[i * 3 + 1], raw_pal[i * 3 + 2])
            for i in range(min(176, len(raw_pal) // 3))]
    if len(cols) < 176:
        cols = (cols + [(0, 0, 0)] * 176)[:176]
    p16 = [cols[i * 16:(i + 1) * 16] for i in range(11)]
    banks = [p16[0], p16[1], p16[2]] + [None] * 13
    bg_img = render_tilemap_banks(pm / "bg.png", pm / "bg.bin", banks, 32, 32)
    bg_img.crop((0, 0, 240, 160)).save(out_dir / "party_bg.png")

    base = list(p16[3])

    def pal_normal():
        p = list(base)
        p[1] = (74, 74, 98)
        p[4], p[5], p[6] = (131, 197, 222), (57, 148, 222), (41, 123, 180)
        p[7], p[8] = (131, 197, 222), (41, 123, 180)
        return p

    def pal_selected():
        p = list(base)
        p[1] = (255, 115, 49)
        p[4], p[5], p[6] = (172, 238, 255), (123, 213, 238), (74, 172, 205)
        p[7], p[8] = (255, 115, 49), (255, 115, 49)
        return p

    def pal_fainted():
        p = list(base)
        p[1] = (74, 74, 98)
        p[4], p[5], p[6] = (213, 164, 32), (197, 106, 16), (164, 74, 0)
        p[7], p[8] = (213, 164, 32), (164, 74, 0)
        return p

    def pal_sel_faint():
        p = list(base)
        p[1] = (255, 115, 49)
        p[4], p[5], p[6] = (255, 213, 222), (255, 189, 148), (238, 164, 131)
        p[7], p[8] = (255, 115, 49), (255, 115, 49)
        return p

    def pal_empty():
        p = list(base)
        p[1] = (74, 74, 98)
        p[11] = (230, 238, 139)
        p[12] = (98, 90, 0)
        return p

    tiles = bg
    for state, pal in [("", pal_normal()), ("_sel", pal_selected()), ("_faint", pal_fainted()), ("_sel_faint", pal_sel_faint())]:
        render_slot(tiles, pm / "slot_main.bin", 10, 7, pal).save(out_dir / f"slot_main{state}.png")
        render_slot(tiles, pm / "slot_wide.bin", 18, 3, pal).save(out_dir / f"slot_wide{state}.png")
    render_slot(tiles, pm / "slot_wide_empty.bin", 18, 3, pal_empty()).save(out_dir / "slot_wide_empty.png")

    # 精灵球（32×64，两帧 32×32：关闭 / 开启）
    pb = Image.open(pm / "pokeball.png").convert("P")
    rp = pb.getpalette() or []
    pb_pal = [(rp[i * 3], rp[i * 3 + 1], rp[i * 3 + 2]) for i in range(min(16, len(rp) // 3))]
    to_rgba_indexed(pb, pb_pal).save(out_dir / "pokeball.png")


def export_icons(src, out_dir, species_keys):
    out_icons = out_dir / "icons"
    out_icons.mkdir(parents=True, exist_ok=True)
    icon_pals = [ascii_pal(src / f"graphics/pokemon/icon_palettes/icon_palette_{i}.pal") for i in range(3)]
    txt = (src / "src/pokemon_icon.c").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"gMonIconPaletteIndices\[\]\s*=\s*\{(.*?)\};", txt, re.S)
    pal_idx = {}
    if m:
        for mm in re.finditer(r"\[SPECIES_([A-Z0-9_]+)\]\s*=\s*(\d+)", m.group(1)):
            pal_idx[mm.group(1)] = int(mm.group(2))
    done = 0
    missing = []
    for sp in species_keys:
        base = src / "graphics/pokemon" / sp.lower()
        fp = base / "icon.png"
        if not fp.exists() and sp.startswith("UNOWN"):
            fp = base / "a" / "icon.png"
        if not fp.exists():
            missing.append(sp)
            continue
        pal = icon_pals[pal_idx.get(sp, 0)]
        im = Image.open(fp).convert("P")
        to_rgba_indexed(im, pal).save(out_icons / (sp + ".png"))
        done += 1
    if missing:
        print(f"[battle-menu] icons missing {len(missing)}: {missing[:8]}")
    return done


def export_narrow_font(src, out_dir):
    im = Image.open(src / "graphics/fonts/latin_narrow.png").convert("P")
    src_px = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            v = src_px[x, y]
            if v == 1:
                dst[x, y] = (255, 255, 255, 255)
            elif v == 2:
                dst[x, y] = (255, 255, 255, 96)
    out.save(out_dir / "font_narrow.png")
    fonts_c = (src / "src/fonts.c").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"gFontNarrowLatinGlyphWidths\[\]\s*=\s*\{(.*?)\};", fonts_c, re.S)
    widths = [int(v) for v in re.findall(r"\d+", m.group(1))] if m else []
    (out_dir / "font_narrow_widths.json").write_text(json.dumps(widths), encoding="utf-8")
    return len(widths)



def export_berry_tag(src: Path, out_dir: Path) -> int:
    """树果介绍（BERRY TAG）界面素材：背景 240×160 + 43 个 64×64 树果大图 + 口味圆环 64×64。"""
    bag = src / "graphics/bag"
    berries_dir = out_dir / "berries"
    berries_dir.mkdir(parents=True, exist_ok=True)

    # 1) 背景：BG2 标签卡片（berry_tag.bin 图块地图 + check_berry.png 图块集 + 6 组 16 色）
    atlas = Image.open(bag / "check_berry.png")
    apx = atlas.load()
    cpal = ascii_pal(bag / "check_berry.pal")
    cpals = [cpal[i * 16:(i + 1) * 16] for i in range(6)]
    atlas_w = atlas.width // 8
    atlas_h = atlas.height // 8
    atlas_n = atlas_w * atlas_h

    def draw_tilemap(dst, binf: Path, transparent_zero: bool):
        raw = binf.read_bytes()
        entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
        dp = dst.load()
        for idx in range(min(1024, len(entries))):
            e = entries[idx]
            tid = e & 0x3FF
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            bank = (e >> 12) & 0xF
            if tid >= atlas_n:
                continue
            bx0 = (tid % atlas_w) * 8
            by0 = (tid // atlas_w) * 8
            pal = cpals[bank] if bank < len(cpals) else cpals[0]
            tx, ty = idx % 32, idx // 32
            for py in range(8):
                for px in range(8):
                    sx = bx0 + (7 - px if hf else px)
                    sy = by0 + (7 - py if vf else py)
                    ci = apx[sx, sy] & 0xF
                    if ci == 0 and transparent_zero:
                        continue
                    c = pal[ci] if ci < len(pal) else (0, 0, 0)
                    X, Y = tx * 8 + px, ty * 8 + py
                    if 0 <= X < dst.width and 0 <= Y < dst.height:
                        dp[X, Y] = (c[0], c[1], c[2], 255)

    # 窗口底色：标题窗 (2,0) 8×2 米黄；名称 (11,4) 8×2 / 尺寸 (11,7) 18×4 / 说明 (4,14) 25×4 白
    tpal = ascii_pal(bag / "berry_tag_screen.pal")
    title_bg = tpal[15] if len(tpal) > 15 else (238, 222, 172)
    win_bg = tpal[0] if tpal else (255, 255, 255)

    # BG3 背景底层：原版 LoadBerryTagGfx case 3 把 BG3 图块地图整屏填满 (bank << 12) | 0x42
    # （男性 bank 4 / 女性 bank 5），tile 0x42 是横向 1px 浅 + 2px 深条纹（check_berry.png 索引 12/13）。
    # 之前导出把 BG2 索引 0 误填成调色板黑色，导致卡片外大片黑底；原版索引 0 透明，应露出这层蓝纹。
    floor_pal = cpals[4] if len(cpals) > 4 else cpals[0]
    fx0 = (0x42 % atlas_w) * 8
    fy0 = (0x42 // atlas_w) * 8
    floor = Image.new("RGB", (8, 8))
    fpx = floor.load()
    for py in range(8):
        for px2 in range(8):
            ci = apx[fx0 + px2, fy0 + py] & 0xF
            c = floor_pal[ci] if ci < len(floor_pal) else (0, 0, 0)
            fpx[px2, py] = c
    floor.save(out_dir / "berry_tag_floor.png")

    # 静态背景 240×160：BG3 蓝纹铺满 → BG2 标签卡（索引 0 透明，露蓝底）→ BG0 标题条（索引 0 透明）
    # → BG1 窗口底色（米黄标题窗 + 三个白窗）
    canvas = Image.new("RGB", (240, 160), (0, 0, 0))
    for ty in range(0, 160, 8):
        for tx in range(0, 240, 8):
            canvas.paste(floor, (tx, ty))
    draw_tilemap(canvas, bag / "berry_tag.bin", True)
    draw_tilemap(canvas, bag / "berry_tag_title.bin", True)
    canvas.paste(title_bg, (16, 0, 80, 16))
    canvas.paste(win_bg, (88, 32, 152, 48))
    canvas.paste(win_bg, (88, 56, 232, 88))
    canvas.paste(win_bg, (32, 112, 232, 144))
    canvas.save(out_dir / "berry_tag_bg.png")

    # 滚动层 240×256（BG1 窗口白底 + BG2 标签卡，RGBA 透明处透出 BG3 固定蓝纹）：
    # 原版切换树果时 BG1/BG2 以 256px 高图块地图循环滚动；BG0 标题条固定不动
    scroll = Image.new("RGBA", (240, 256), (0, 0, 0, 0))
    draw_tilemap(scroll, bag / "berry_tag.bin", True)
    win_rgba = (win_bg[0], win_bg[1], win_bg[2], 255)
    scroll.paste(win_rgba, (88, 32, 152, 48))
    scroll.paste(win_rgba, (88, 56, 232, 88))
    scroll.paste(win_rgba, (32, 112, 232, 144))
    scroll.save(out_dir / "berry_tag_scroll.png")

    # 2) 43 个树果 64×64 大图（48×48 原图 + 原版 ArrangeBerryGfx 8px 透明边距）
    items = json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]
    berry_keys = [k for k, v in items.items() if v.get("pocket") == "berries"]
    cnt = 0
    for key in berry_keys:
        fp = src / "graphics/berries" / (key.replace("_BERRY", "").lower() + ".png")
        if not fp.exists():
            continue
        im = Image.open(fp)
        pal = im.getpalette() or []
        px = im.load()
        out = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        dst = out.load()
        for y in range(min(48, im.height)):
            for x in range(min(48, im.width)):
                i = px[x, y] & 0xF
                if i == 0 or i * 3 + 2 >= len(pal):
                    continue
                dst[x + 8, y + 8] = (pal[i * 3], pal[i * 3 + 1], pal[i * 3 + 2], 255)
        out.save(berries_dir / (key + ".png"))
        cnt += 1

    # 3) 口味椭圆环 64×64（check_berry_circle.png，索引 0 透明）
    circle = Image.open(bag / "check_berry_circle.png")
    cpx = circle.load()
    cpal16 = cpal[:16]
    out = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    dst = out.load()
    for y in range(64):
        for x in range(64):
            i = cpx[x, y] & 0xF
            if i == 0 or i >= len(cpal16):
                continue
            c = cpal16[i]
            dst[x, y] = (c[0], c[1], c[2], 255)
    out.save(out_dir / "flavor_circle.png")
    return cnt

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/battle/menu"))
    args = ap.parse_args()
    src = Path(args.src)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    items = json.loads((ROOT / "data/items.json").read_text(encoding="utf-8"))["items"]
    species = list(json.loads((ROOT / "data/pokemon.json").read_text(encoding="utf-8"))["species"].keys())

    export_bag(src, out_dir)
    item_cnt = export_item_icons(src, out_dir, list(items.keys()))
    export_party(src, out_dir)
    icon_cnt = export_icons(src, out_dir, species)
    width_cnt = export_narrow_font(src, out_dir)
    berry_cnt = export_berry_tag(src, out_dir)
    print(f"[battle-menu] bag/party bg 2 / item icons {item_cnt}/{len(items)} / icons {icon_cnt}/{len(species)} / narrow widths {width_cnt} / berry tag bg 1 + berries {berry_cnt}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""导出 pokeemerald 领航员（POKéNAV / pokenav*.c）界面素材与数据。

输出到 assets/gba/overworld/pokenav/（素材）与 data/pokenav.json（数据）：
  - 主菜单：dots.png / dots_purple.png（16×8 滚动点阵）、menu_frame.png（设备轮廓+消息窗+顶部横幅合成）、
    nav_icon.png（32×256，8 帧旋转图标）、blue_light.png（重赛蓝灯）、list_arrows.png（列表箭头）、
    opt_*.png（13 个 128×16 选项横幅，已按 options.pal 5 bank 上色）、lh_*.png（左侧/右侧标题横幅）
  - 区域地图：map_full.png（240×160 丰缘地图）、map_window.png（96×104 信息窗边框）、
    city_<name>.png（22 张 80×80 城市地图）、city_zoom_tiles.png / city_zoom_text.png、
    cursor_small.png / cursor_large.png / brendan_icon.png / may_icon.png / fly_target_icons.png
  - 状态页：cond_bg.png（240×160 雷达图底）、cond_pokeball.png、cond_ball_empty.png、cond_cancel.png、
    cond_sparkle.png、search_bg.png（240×160 搜索结果底图）
  - 缎带页：rib_list_bg.png、rib_summary_bg.png（240×160）、rib_small.png（32 帧 16×16）、
    rib_big.png（32 帧 32×32）
  - Match Call：mc_ui.png、mc_window_call.png / mc_window_list.png / mc_window_user.png、mc_cursor.png、
    mc_pokeball.png / mc_pokeball_lit.png、mc_nav_icon.png
  - data/pokenav.json：菜单文案/帮助栏、选项与配色映射、缎带图标映射、21 位特殊训练家
    Match Call 数据（名字/描述/位置/呼叫与检查页文本）、城市地图映射、mapsec 类型
"""
import argparse
import json
import re
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = Path("/tmp/pokeemerald")
GFX = SRC / "graphics/pokenav"


def jasc_pal(path):
    lines = [ln.strip() for ln in Path(path).read_text(errors="ignore").splitlines() if ln.strip()]
    n = int(lines[2])
    out = []
    for ln in lines[3:3 + n]:
        p = ln.split()
        out.append((int(p[0]), int(p[1]), int(p[2])))
    return out


def png_pal(im):
    p = im.getpalette() or []
    return [(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]) for i in range(len(p) // 3)]


def load_p(path):
    im = Image.open(path)
    if im.mode != "P":
        im = im.convert("P")
    return im


def render_indexed(im, pal, transparent_zero=True):
    """按索引把 P 模式图像着色为 RGBA（pal 为 16 色列表）。"""
    px = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            ci = px[x, y] & 0xF
            if ci == 0 and transparent_zero:
                continue
            c = pal[ci] if ci < len(pal) else (255, 0, 255)
            dst[x, y] = (c[0], c[1], c[2], 255)
    return out


def render_tilemap(tiles, raw, banks, w=30, h=20, cols=32, tile_base=0, transparent_zero=True):
    """渲染 16 位 GBA 图块地图；banks 为 16 个 bank（每个 16 色）或 None。"""
    src = tiles.load()
    tw = tiles.width // 8
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    out = Image.new("RGBA", (w * 8, h * 8), (0, 0, 0, 0))
    dst = out.load()
    for ty in range(h):
        for tx in range(w):
            idx = ty * cols + tx
            if idx >= len(entries):
                continue
            e = entries[idx]
            tid = (e & 0x3FF) - tile_base
            if tid < 0:
                continue
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            bank_id = (e >> 12) & 0xF
            bank = banks[bank_id] if bank_id < len(banks) else None
            if bank is None:
                continue
            bx0 = (tid % tw) * 8
            by0 = (tid // tw) * 8
            if by0 + 8 > tiles.height:
                continue
            for py in range(8):
                sy = by0 + (7 - py if vf else py)
                for px in range(8):
                    sx = bx0 + (7 - px if hf else px)
                    ci = src[sx, sy] & 0xF
                    if ci == 0 and transparent_zero:
                        continue
                    c = bank[ci] if ci < len(bank) else (0, 0, 0)
                    X, Y = tx * 8 + px, ty * 8 + py
                    dst[X, Y] = (c[0], c[1], c[2], 255)
    return out


def banks_of(*pals):
    b = [None] * 16
    for pos, p in pals:
        b[pos] = p
    return b


def replace_color(im, old, new, tol=6):
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            p = px[x, y]
            if p[3] > 0 and abs(p[0] - old[0]) <= tol and abs(p[1] - old[1]) <= tol and abs(p[2] - old[2]) <= tol:
                px[x, y] = (new[0], new[1], new[2], p[3])
    return im


def save(im, out_dir, name):
    im.save(out_dir / name)


# ---------------------------------------------------------------------------
# 主菜单 / 通用
# ---------------------------------------------------------------------------

OPTIONS = [
    # (name, bank)
    ("hoenn_map", 0), ("condition", 1), ("match_call", 4), ("ribbons", 2), ("switch_off", 3),
    ("party", 1), ("search", 1), ("cool", 4), ("beauty", 1), ("cute", 2), ("smart", 0),
    ("tough", 0), ("cancel", 3),
]

LEFT_HEADERS = [
    # (name, palette bank)
    ("main_menu", 3), ("condition", 1), ("ribbons", 2), ("match_call", 4),
]
SUBMENU_HEADERS = [
    ("party", 1), ("search", 1), ("cool", 4), ("beauty", 1), ("cute", 2), ("smart", 0), ("tough", 0),
]


def export_menu(out):
    dots = load_p(GFX / "bg_dots.png")
    dpal = png_pal(dots)
    save(render_indexed(dots, dpal, True), out, "dots.png")
    ppal = list(dpal)
    if len(dpal) > 8:
        ppal[1] = dpal[7]
        ppal[2] = dpal[8]
    save(render_indexed(dots, ppal, True), out, "dots_purple.png")

    # menu_frame = device outline + message window + header bar
    dev = load_p(GFX / "device_outline.png")
    dev_pal = png_pal(dev)
    frame = render_tilemap(dev, (GFX / "device_outline_map.bin").read_bytes(),
                           banks_of((2, dev_pal)), 30, 20, 32, transparent_zero=True)
    msg = load_p(GFX / "message.png")
    msg_pal = png_pal(msg)
    frame.alpha_composite(render_tilemap(msg, (GFX / "message.bin").read_bytes(),
                                         banks_of((1, msg_pal)), 30, 20, 32, transparent_zero=True))
    hdr = load_p(GFX / "header.png")
    hdr_pal = png_pal(hdr)
    # header.png 424×8 = 53 图块一行；图块号直接按 53 列取
    frame.alpha_composite(render_tilemap(hdr, (GFX / "header.bin").read_bytes(),
                                         banks_of((0, hdr_pal)), 30, 20, 32, transparent_zero=True))
    save(frame, out, "menu_frame.png")

    for name in ["nav_icon", "blue_light", "list_arrows"]:
        im = load_p(GFX / (name + ".png"))
        save(render_indexed(im, png_pal(im), True), out, name + ".png")

    # 选项横幅（32×64 的 4 个 32×16 块横向拼接为 128×16）
    optpal = jasc_pal(GFX / "options/options.pal")
    obanks = [optpal[i * 16:(i + 1) * 16] for i in range(5)]
    for name, bank in OPTIONS:
        im = load_p(GFX / "options" / (name + ".png"))
        px = im.load()
        banner = Image.new("RGBA", (128, 16), (0, 0, 0, 0))
        dst = banner.load()
        for j in range(4):
            for y in range(16):
                for x in range(32):
                    ci = px[x, j * 16 + y] & 0xF
                    c = obanks[bank][ci] if ci < 16 else (0, 0, 0)
                    if ci == 0:
                        continue
                    dst[j * 32 + x, y] = (c[0], c[1], c[2], 255)
        save(banner, out, "opt_" + name + ".png")

    # 左侧标题
    lhpal = jasc_pal(GFX / "left_headers/palette.pal")
    lbanks = [lhpal[i * 16:(i + 1) * 16] for i in range(5)]

    def crop_banner(im, pal, pw, blocks, xoff=0, yoff=0):
        px = im.load()
        bw = pw
        bh = 32
        banner = Image.new("RGBA", (xoff + 64 * len(blocks), bh), (0, 0, 0, 0))
        dst = banner.load()
        for i, by in enumerate(blocks):
            for y in range(bh):
                for x in range(bw):
                    if by * 32 + y >= im.height:
                        continue
                    ci = px[x, by * 32 + y] & 0xF
                    if ci == 0:
                        continue
                    c = pal[ci] if ci < len(pal) else (0, 0, 0)
                    X = xoff + i * 64 + x
                    if X < banner.width:
                        dst[X, y] = (c[0], c[1], c[2], 255)
        return banner

    for name, bank in LEFT_HEADERS:
        im = load_p(GFX / "left_headers" / (name + ".png"))
        banner = crop_banner(im, lbanks[bank], 64, (0, 1), 0)
        save(banner, out, "lh_" + name + ".png")
    hm = load_p(GFX / "left_headers/hoenn_map.png")
    # 缩小：块 0 + 块 1；放大：块 0 + 块 2（第二块 x+56）
    for tag, blocks in [("out", (0, 1)), ("in", (0, 2))]:
        banner = crop_banner(hm, lbanks[0], 64, (0,), 0)
        b = crop_banner(hm, lbanks[0], 64, blocks, 0)
        banner = Image.new("RGBA", (56 + 64, 32), (0, 0, 0, 0))
        if tag == "out":
            tmp = crop_banner(hm, lbanks[0], 64, (0,), 0)
            banner.alpha_composite(tmp, (0, 0))
            tmp2 = crop_banner(hm, lbanks[0], 64, (1,), 0)
            banner.alpha_composite(tmp2, (56, 0))
        else:
            tmp = crop_banner(hm, lbanks[0], 64, (0,), 0)
            banner.alpha_composite(tmp, (0, 0))
            tmp2 = crop_banner(hm, lbanks[0], 64, (2,), 0)
            banner.alpha_composite(tmp2, (56, 0))
        save(banner, out, "lh_map_" + tag + ".png")

    for name, bank in SUBMENU_HEADERS:
        im = load_p(GFX / "left_headers" / (name + ".png"))
        px = im.load()
        banner = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
        dst = banner.load()
        for j in range(2):
            for y in range(16):
                for x in range(32):
                    ci = px[x, j * 16 + y] & 0xF
                    if ci == 0:
                        continue
                    c = lbanks[bank][ci]
                    dst[j * 32 + x, y] = (c[0], c[1], c[2], 255)
        save(banner, out, "lh_" + name + ".png")


# ---------------------------------------------------------------------------
# 区域地图
# ---------------------------------------------------------------------------

def export_region_map(out):
    base = GFX / "region_map"
    # 丰缘地图：map.bin 每行 32 字节（步长 64 字节），30×20，字节=图块号（map.png 16 列）
    mappng = Image.open(base / "map.png").convert("RGB")
    raw = (base / "map.bin").read_bytes()
    full = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
    for r in range(20):
        for c in range(30):
            t = raw[r * 64 + c]
            tx = (t % 16) * 8
            ty = (t // 16) * 8
            full.paste(mappng.crop((tx, ty, tx + 8, ty + 8)), (c * 8, r * 8))
    save(full, out, "map_full.png")

    # 信息窗边框（frame.bin 左上角 12×13 窗口）
    fr = load_p(base / "frame.png")
    fr_pal = jasc_pal(base / "info_window.pal")
    fwin = render_tilemap(fr, (base / "frame.bin").read_bytes(), banks_of((1, fr_pal)), 30, 20, 32, transparent_zero=True)
    save(fwin.crop((0, 0, 96, 104)), out, "map_window.png")

    zt = load_p(base / "zoom_tiles.png")
    zpal = png_pal(zt)
    save(render_indexed(zt, zpal, True), out, "city_zoom_tiles.png")
    czt = load_p(base / "city_zoom_text.png")
    save(render_indexed(czt, zpal, True), out, "city_zoom_text.png")

    cpal = jasc_pal(base / "cursor.pal")
    for name in ["cursor_small", "cursor_large"]:
        im = load_p(base / (name + ".png"))
        save(render_indexed(im, cpal, True), out, name + ".png")
    for name in ["brendan_icon", "may_icon", "fly_target_icons"]:
        im = load_p(base / (name + ".png"))
        save(render_indexed(im, png_pal(im), True), out, name + ".png")

    # 城市地图（10×10，bank 3 → zoom_tiles 调色板）
    cm_dir = base / "city_maps"
    cm_tiles = zt
    src = cm_tiles.load()
    tw = cm_tiles.width // 8
    for f in sorted(cm_dir.glob("*.bin")):
        raw = f.read_bytes()
        e = struct.unpack("<%dH" % (len(raw) // 2), raw)
        im = Image.new("RGBA", (80, 80), (0, 0, 0, 255))
        dst = im.load()
        for r in range(10):
            for c in range(10):
                v = e[r * 10 + c]
                tid = v & 0x3FF
                hf = (v >> 10) & 1
                vf = (v >> 11) & 1
                bx = (tid % tw) * 8
                by = (tid // tw) * 8
                if by + 8 > cm_tiles.height:
                    continue
                for py in range(8):
                    sy = by + (7 - py if vf else py)
                    for px in range(8):
                        sx = bx + (7 - px if hf else px)
                        ci = src[sx, sy] & 0xF
                        col = zpal[ci]
                        dst[c * 8 + px, r * 8 + py] = (col[0], col[1], col[2], 255)
        save(im, out, "city_" + f.stem + ".png")


# ---------------------------------------------------------------------------
# 状态（Condition）
# ---------------------------------------------------------------------------

def export_condition(out):
    base = GFX / "condition"
    gp = load_p(base / "graph.png")
    gpal = png_pal(gp)
    bg = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
    bg.alpha_composite(render_tilemap(gp, (base / "graph.bin").read_bytes(), banks_of((1, gpal)), 30, 20, 32, transparent_zero=True))
    save(bg, out, "cond_bg.png")

    pb = load_p(base / "pokeball.png")
    save(render_indexed(pb, png_pal(pb), True), out, "cond_pokeball.png")

    ph = Image.open(base / "pokeball_placeholder.png").convert("L")
    ph_out = Image.new("RGBA", ph.size, (0, 0, 0, 0))
    px = ph.load()
    dst = ph_out.load()
    for y in range(ph.height):
        for x in range(ph.width):
            v = px[x, y]
            if v > 0:
                dst[x, y] = (255, 255, 255, min(255, v if v <= 255 else 255))
    save(ph_out, out, "cond_ball_empty.png")

    cc = load_p(base / "cancel.png")
    cpal = jasc_pal(base / "cancel.pal")
    save(render_indexed(cc, cpal[:16], True), out, "cond_cancel.png")

    sp = load_p(base / "sparkle.png")
    save(render_indexed(sp, png_pal(sp), True), out, "cond_sparkle.png")

    # 搜索结果底图：search_results.bin（bank1 边框 / bank2 列表底），列表填充色替换
    sr = load_p(base / "search_results.png")
    srpal = png_pal(sr)
    lpal = jasc_pal(base / "search_results_list.pal")
    im = render_tilemap(sr, (base / "search_results.bin").read_bytes(),
                        banks_of((1, srpal), (2, lpal)), 30, 20, 32, transparent_zero=True)
    im = replace_color(im, (0, 197, 0), lpal[1])
    save(im, out, "search_bg.png")


# ---------------------------------------------------------------------------
# 缎带
# ---------------------------------------------------------------------------

RIBBON_ORDER = [
    "CHAMPION_RIBBON",
    "COOL_RIBBON_NORMAL", "COOL_RIBBON_SUPER", "COOL_RIBBON_HYPER", "COOL_RIBBON_MASTER",
    "BEAUTY_RIBBON_NORMAL", "BEAUTY_RIBBON_SUPER", "BEAUTY_RIBBON_HYPER", "BEAUTY_RIBBON_MASTER",
    "CUTE_RIBBON_NORMAL", "CUTE_RIBBON_SUPER", "CUTE_RIBBON_HYPER", "CUTE_RIBBON_MASTER",
    "SMART_RIBBON_NORMAL", "SMART_RIBBON_SUPER", "SMART_RIBBON_HYPER", "SMART_RIBBON_MASTER",
    "TOUGH_RIBBON_NORMAL", "TOUGH_RIBBON_SUPER", "TOUGH_RIBBON_HYPER", "TOUGH_RIBBON_MASTER",
    "WINNING_RIBBON", "VICTORY_RIBBON", "ARTIST_RIBBON", "EFFORT_RIBBON",
    "MARINE_RIBBON", "LAND_RIBBON", "SKY_RIBBON", "COUNTRY_RIBBON", "NATIONAL_RIBBON",
    "EARTH_RIBBON", "WORLD_RIBBON",
]

# sRibbonGfxData：ribbonId -> (iconIndex 0..11, palIndex 1..5)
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


def export_ribbons(out):
    base = GFX / "ribbons"
    lb = load_p(base / "list_bg.png")
    lbpal = png_pal(lb)
    lp = jasc_pal(base / "list_ui.pal")
    im = render_tilemap(lb, (base / "list_bg.bin").read_bytes(),
                        banks_of((1, lbpal), (2, lp)), 30, 20, 32, transparent_zero=True)
    im = replace_color(im, (0, 197, 0), lp[1])
    save(im, out, "rib_list_bg.png")

    sb = load_p(base / "summary_bg.png")
    sbpal = png_pal(sb)
    mp = jasc_pal(base / "mon_info.pal")
    im = render_tilemap(sb, (base / "summary_bg.bin").read_bytes(),
                        banks_of((1, sbpal), (10, mp)), 30, 20, 32, transparent_zero=True)
    im = replace_color(im, (0, 197, 0), mp[1])
    save(im, out, "rib_summary_bg.png")

    # 小图标：icons.png（24 个 8×8 帧）；图标 k 在 VRAM 占 tile 2k+1 / 2k+2（数据加载到 tile 1 起），
    # 即源数据帧 2k（上 8×8）与 2k+1（下 8×8），各自水平镜像成 16 宽
    icons = load_p(base / "icons.png")
    ipx = icons.load()
    big = load_p(base / "icons_big.png")
    bpx = big.load()
    ipals = [jasc_pal(base / ("icons%d.pal" % i)) for i in range(1, 6)]
    small_strip = Image.new("RGBA", (32 * 16, 16), (0, 0, 0, 0))
    big_strip = Image.new("RGBA", (32 * 32, 32), (0, 0, 0, 0))
    sdata = []
    for rid, name in enumerate(RIBBON_ORDER):
        icon, paln = RIBBON_GFX[name]
        pal = ipals[paln - 1]
        sdata.append({"id": name, "icon": icon, "pal": paln})
        # small
        for half in range(2):
            fr = icon * 2 + half
            if fr >= 24:
                fr = 0
            for y in range(8):
                for dx in range(16):
                    sx = dx if dx < 8 else 15 - dx
                    ci = ipx[sx, fr * 8 + y] & 0xF
                    if ci == 0:
                        continue
                    c = pal[ci]
                    small_strip.putpixel((rid * 16 + dx, half * 8 + y), (c[0], c[1], c[2], 255))
        # big
        for y in range(32):
            for x in range(32):
                ci = bpx[x, icon * 32 + y] & 0xF
                if ci == 0:
                    continue
                c = pal[ci]
                big_strip.putpixel((rid * 32 + x, y), (c[0], c[1], c[2], 255))
    save(small_strip, out, "rib_small.png")
    save(big_strip, out, "rib_big.png")
    return sdata


# ---------------------------------------------------------------------------
# Match Call
# ---------------------------------------------------------------------------

def export_match_call(out):
    base = GFX / "match_call"
    ui = load_p(base / "ui.png")
    uipal = png_pal(ui)
    im = render_tilemap(ui, (base / "ui.bin").read_bytes(),
                        banks_of((0, uipal), (2, uipal)), 30, 20, 32, tile_base=128, transparent_zero=True)
    save(im, out, "mc_ui.png")
    # 通用用户窗口边框（DrawMsgBoxForCloseByMsg 的 LoadUserWindowBorderGfx + DrawTextBorderOuter，
    # 3×3 24×24 九宫格；index 0 为绿色透明）
    tw = load_p(SRC / "graphics/text_window/1.png")
    save(render_indexed(tw, png_pal(tw), True), out, "mc_window_user.png")
    win = load_p(base / "window.png")
    cwp = jasc_pal(base / "call_window.pal")
    lwp = jasc_pal(base / "list_window.pal")
    save(render_indexed(win, cwp, True), out, "mc_window_call.png")
    save(render_indexed(win, lwp, True), out, "mc_window_list.png")
    cur = load_p(base / "options_cursor.png")
    save(render_indexed(cur, png_pal(cur), True), out, "mc_cursor.png")
    pk = load_p(base / "pokeball.png")
    pkp = jasc_pal(base / "pokeball.pal")
    save(render_indexed(pk, pkp[:16], True), out, "mc_pokeball.png")
    save(render_indexed(pk, pkp[16:32], True), out, "mc_pokeball_lit.png")
    ni = load_p(base / "nav_icon.png")
    save(render_indexed(ni, png_pal(ni), True), out, "mc_nav_icon.png")


# ---------------------------------------------------------------------------
# 数据
# ---------------------------------------------------------------------------

def parse_c_strings(paths):
    """解析 `const u8 sym[] = _("...");` 形式文本（支持多行拼接）。"""
    out = {}
    for p in paths:
        if not p.exists():
            continue
        txt = p.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(r'"([^"]*)"', txt):
            pass
        # 逐个声明匹配
        for m in re.finditer(r'const\s+u8\s+(\w+)\[\]\s*=\s*_\(((?:\s*"[^"]*"\s*)+)\);', txt):
            sym = m.group(1)
            parts = re.findall(r'"([^"]*)"', m.group(2))
            out[sym] = "".join(parts)
    return out


def parse_inc_texts(path):
    """解析 data/text/match_call.inc 中 MatchCall_Text_*:: 块。"""
    if not path.exists():
        return {}
    txt = path.read_text(encoding="utf-8", errors="ignore")
    out = {}
    for m in re.finditer(r'^(\w+)::?\s*\n((?:\s*\.string\s+"[^"]*"\s*\n)+)', txt, re.M):
        sym = m.group(1)
        parts = re.findall(r'\.string\s+"([^"]*)"', m.group(2))
        out[sym] = "".join(parts)
    return out


def build_match_call_data():
    texts = parse_c_strings([SRC / "src/strings.c", SRC / "src/data/text/match_call_messages.h"])
    inc = parse_inc_texts(SRC / "data/text/match_call.inc")
    src = (SRC / "src/pokenav_match_call_data.c").read_text(errors="ignore")

    # 特殊头：key -> 结构体名
    headers = [
        ("MR_STONE", "sMrStoneMatchCallHeader", "MrStone"),
        ("PROF_BIRCH", "sProfBirchMatchCallHeader", None),
        ("BRENDAN", "sBrendanMatchCallHeader", "Brendan"),
        ("MAY", "sMayMatchCallHeader", "May"),
        ("WALLY", "sWallyMatchCallHeader", "Wally"),
        ("NORMAN", "sNormanMatchCallHeader", "Norman"),
        ("MOM", "sMomMatchCallHeader", "Mom"),
        ("STEVEN", "sStevenMatchCallHeader", "Steven"),
        ("SCOTT", "sScottMatchCallHeader", "Scott"),
        ("ROXANNE", "sRoxanneMatchCallHeader", "Roxanne"),
        ("BRAWLY", "sBrawlyMatchCallHeader", "Brawly"),
        ("WATTSON", "sWattsonMatchCallHeader", "Wattson"),
        ("FLANNERY", "sFlanneryMatchCallHeader", "Flannery"),
        ("WINONA", "sWinonaMatchCallHeader", "Winona"),
        ("TATE_LIZA", "sTateLizaMatchCallHeader", "TateLiza"),
        ("JUAN", "sJuanMatchCallHeader", "Juan"),
        ("SIDNEY", "sSidneyMatchCallHeader", "Sidney"),
        ("PHOEBE", "sPhoebeMatchCallHeader", "Phoebe"),
        ("GLACIA", "sGlaciaMatchCallHeader", "Glacia"),
        ("DRAKE", "sDrakeMatchCallHeader", "Drake"),
        ("WALLACE", "sWallaceMatchCallHeader", "Wallace"),
    ]
    # 检查页文案前缀（strings.c / match_call_messages.h）
    check_prefix = {
        "STEVEN": "gText_MatchCallSteven",
        "BRENDAN": "gText_MatchCallBrendan",
        "MAY": "gText_MatchCallMay",
        "WALLY": "gText_MatchCallPkmnTrainer_Wally",
        "NORMAN": "gText_MatchCallReliableOne_Dad",
        "ROXANNE": "gText_MatchCallRockinWhiz_Roxanne",
        "BRAWLY": "gText_MatchCallTheBigHit_Brawly",
        "WATTSON": "gText_MatchCallSwellShock_Wattson",
        "FLANNERY": "gText_MatchCallPassionBurn_Flannery",
        "WINONA": "gText_MatchCallSkyTamer_Winona",
        "TATE_LIZA": "gText_MatchCallMysticDuo_TateAndLiza",
        "JUAN": "gText_MatchCallDandyCharm_Juan",
        "SIDNEY": "gText_MatchCallEliteFour_Sidney",
        "PHOEBE": "gText_MatchCallEliteFour_Phoebe",
        "GLACIA": "gText_MatchCallEliteFour_Glacia",
        "DRAKE": "gText_MatchCallEliteFour_Drake",
        "WALLACE": "gText_MatchCallChampion_Wallace",
    }
    # front pic 资源名（battle/trainers/front/<name>.png）
    front_pic = {
        "BRENDAN": "brendan", "MAY": "may", "WALLY": "wally", "NORMAN": "leader_norman",
        "STEVEN": "steven", "ROXANNE": "leader_roxanne", "BRAWLY": "leader_brawly",
        "WATTSON": "leader_wattson", "FLANNERY": "leader_flannery", "WINONA": "leader_winona",
        "TATE_LIZA": "leader_tate_and_liza", "JUAN": "leader_juan",
        "SIDNEY": "elite_four_sidney", "PHOEBE": "elite_four_phoebe",
        "GLACIA": "elite_four_glacia", "DRAKE": "elite_four_drake", "WALLACE": "champion_wallace",
    }
    # gRematchTable：rematchIdx -> trainerIds[0] -> trainers.json 名字
    rematch_trainer = {}
    try:
        bs = (SRC / "src/battle_setup.c").read_text(errors="ignore")
        block = bs[bs.index("gRematchTable[REMATCH_TABLE_ENTRIES] ="):]
        for mm in re.finditer(r'\[(REMATCH_\w+)\]\s*=\s*REMATCH\((\w+)', block):
            rematch_trainer[mm.group(1)] = mm.group(2).replace("TRAINER_", "")
        tjson = json.loads((ROOT / "data/trainers.json").read_text())
        tnames = {t["id"]: t.get("name", "") for t in tjson["trainers"]}
    except Exception:
        tnames = {}
    special = []
    for key, struct, inc_pref in headers:
        m = re.search(r'static const struct \w+ %s\s*=\s*\{(.*?)\n\};' % struct, src, re.S)
        if not m:
            continue
        body = m.group(1)
        f_type = re.search(r'\.type\s*=\s*(\w+)', body)
        f_map = re.search(r'\.mapSec\s*=\s*(\w+)', body)
        f_flag = re.search(r'\.flag\s*=\s*(\w+)', body)
        f_desc = re.search(r'\.desc\s*=\s*(\w+)', body)
        f_name = re.search(r'\.name\s*=\s*(\w+)', body)
        f_rm = re.search(r'\.rematchTableIdx\s*=\s*(\w+)', body)
        f_gender = re.search(r'\.playerGender\s*=\s*(\w+)', body)
        name = None
        if f_name and f_name.group(1) != "NULL":
            name = texts.get(f_name.group(1), f_name.group(1))
        else:
            # 道馆馆主/四天王无 name，使用职业名（列表由运行时拼接）
            name = ""
        typ = f_type.group(1) if f_type else "MC_TYPE_NPC"
        if typ == "0":
            typ = "MC_TYPE_NPC"
        ent = {
            "key": "MC_HEADER_" + key,
            "name": name,
            "desc": texts.get(f_desc.group(1), "") if f_desc else "",
            "mapsec": f_map.group(1) if f_map else "MAPSEC_NONE",
            "flag": f_flag.group(1) if f_flag else "",
            "type": typ,
            "rematch": f_rm.group(1) if f_rm else "",
            "gender": f_gender.group(1) if f_gender else "",
            "trainer_name": tnames.get(rematch_trainer.get(f_rm.group(1), "") if f_rm else "", ""),
            "rematch_trainer": rematch_trainer.get(f_rm.group(1), "") if f_rm else "",
            "check": key in check_prefix,
            "front_pic": front_pic.get(key, ""),
        }
        cp = check_prefix.get(key)
        if cp:
            ent["strategy"] = texts.get(cp + "_Strategy", "")
            ent["pokemon"] = texts.get(cp + "_Pokemon", "")
            # intro 命名不一致：优先 AfterMeteorFallsBattle / 普通 Intro1
            for cand in (cp + "_Intro1", cp + "_Intro1_AfterMeteorFallsBattle", cp + "_Intro1_BeforeMeteorFallsBattle"):
                if cand in texts:
                    ent["intro1"] = texts[cand]
                    break
            for cand in (cp + "_Intro2", cp + "_Intro2_AfterMeteorFallsBattle", cp + "_Intro2_BeforeMeteorFallsBattle"):
                if cand in texts:
                    ent["intro2"] = texts[cand]
                    break
        if key in ("WALLY",):
            tn = ent.get("trainer_name") or "WALLY"
            ent["name"] = tn
        if key == "PROF_BIRCH":
            call = inc.get("MatchCall_Text_BirchRegisterCall") or inc.get("MatchCall_Text_UnusedProfBirch")
            if call:
                ent["call_text"] = call
        if inc_pref:
            call = None
            if key == "MR_STONE":
                call = inc.get("MatchCall_Text_MrStone1")
            else:
                for sym in ["MatchCall_Text_" + inc_pref + "1", "MatchCall_Text_" + inc_pref + "_Preparing", "MatchCall_Text_" + inc_pref]:
                    if sym in inc:
                        call = inc[sym]
                        break
            if call:
                ent["call_text"] = call
        if not ent["name"] and ent.get("trainer_name"):
            ent["name"] = ent["trainer_name"]
        special.append(ent)
    return special


def mapsec_city_map_mapping():
    """解析 city_map_entries.h：mapsec -> [png 名称...]。"""
    p = SRC / "src/data/region_map/city_map_entries.h"
    if not p.exists():
        return {}
    txt = p.read_text(errors="ignore")
    out = {}
    for m in re.finditer(r'\.mapSecId\s*=\s*(\w+)\s*,\s*\n\s*\.index\s*=\s*(\d+)\s*,\s*\n\s*\.tilemap\s*=\s*(\w+)', txt):
        sec, idx, sym = m.group(1), int(m.group(2)), m.group(3)
        # 符号 gPokenavCityMap_Littleroot_0 -> 文件名 littleroot_0
        fn = re.sub(r'^gPokenavCityMap_', '', sym)
        fn = re.sub(r'([a-z])([A-Z])', r'\1_\2', fn).lower()
        out.setdefault(sec, []).append(fn)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=str(SRC))
    args = ap.parse_args()
    src_path = Path(args.src)
    gfx_path = src_path / "graphics/pokenav"
    globals()["SRC"] = src_path
    globals()["GFX"] = gfx_path
    out = ROOT / "assets/gba/overworld/pokenav"
    out.mkdir(parents=True, exist_ok=True)

    export_menu(out)
    export_region_map(out)
    export_condition(out)
    ribbon_gfx = export_ribbons(out)
    export_match_call(out)
    special = build_match_call_data()

    data = {
        "source": "pokeemerald src/pokenav*.c src/region_map.c graphics/pokenav",
        "options": [o[0] for o in OPTIONS],
        "option_banks": {o[0]: o[1] for o in OPTIONS},
        "descriptions": {
            "MAP": "Check the map of the HOENN region.",
            "CONDITION": "Check POKéMON in detail.",
            "MATCH_CALL": "Call a registered TRAINER.",
            "RIBBONS": "Check obtained RIBBONS.",
            "SWITCH_OFF": "Put away the POKéNAV.",
            "PARTY": "Check party POKéMON in detail.",
            "SEARCH": "Check all POKéMON in detail.",
            "CANCEL": "Return to the POKéNAV menu.",
            "COOL": "Find cool POKéMON.",
            "BEAUTY": "Find beautiful POKéMON.",
            "CUTE": "Find cute POKéMON.",
            "SMART": "Find smart POKéMON.",
            "TOUGH": "Find tough POKéMON.",
            "SEARCH_CANCEL": "Return to the CONDITION menu.",
            "NO_RIBBON_WINNERS": "There are no RIBBON winners.",
        },
        "help": {
            "MAP_OUT": "{A_BUTTON}ZOOM {B_BUTTON}CANCEL",
            "MAP_IN": "{A_BUTTON}FULL {B_BUTTON}CANCEL",
            "COND_LIST": "{A_BUTTON}CONDITION {B_BUTTON}CANCEL",
            "COND_STATUS": "{A_BUTTON}MARKINGS {B_BUTTON}CANCEL",
            "COND_MARKINGS": "{A_BUTTON}SELECT MARK {B_BUTTON}CANCEL",
            "MC_LIST": "{A_BUTTON}MENU {B_BUTTON}CANCEL",
            "MC_CALL": "{A_BUTTON}OK {B_BUTTON}CANCEL",
            "MC_CHECK": "{B_BUTTON}CANCEL",
            "RIB_LIST": "{A_BUTTON}RIBBONS {B_BUTTON}CANCEL",
            "RIB_ICONS": "{A_BUTTON}CHECK {B_BUTTON}CANCEL",
            "RIB_CHECK": "{B_BUTTON}CANCEL",
        },
        "ribbon_order": RIBBON_ORDER,
        "ribbon_gfx": ribbon_gfx,
        "match_call": special,
        "city_maps": mapsec_city_map_mapping(),
        "city_map_order": ["littleroot_0", "oldale_0", "dewford_0", "lavaridge_0", "fallarbor_0", "verdanturf_0",
                           "pacifidlog_0", "petalburg_0", "slateport_0", "slateport_1", "mauville_0", "mauville_1",
                           "rustboro_0", "rustboro_1", "fortree_0", "lilycove_0", "lilycove_1", "mossdeep_0",
                           "mossdeep_1", "sootopolis_0", "ever_grande_0", "ever_grande_1"],
    }
    (ROOT / "data/pokenav.json").write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    print("exported pokenav assets to", out)
    print("options", len(OPTIONS), "ribbon_gfx", len(ribbon_gfx), "mc_special", len(special), "city_maps", len(data["city_maps"]))


if __name__ == "__main__":
    main()

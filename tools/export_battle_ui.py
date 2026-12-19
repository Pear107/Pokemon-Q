#!/usr/bin/env python3
"""导出 pokeemerald 原版战斗界面素材与战斗背景，供 scenes/battle 使用。

来源：
  graphics/battle_interface/*.png   （4bpp 索引色，索引 0 透明）
  graphics/battle_interface/textbox.png + textbox_map.bin + textbox_0/1.pal
  graphics/battle_environment/<env>/{tiles.png,map.bin,palette.pal}
  graphics/balls/*.png

输出：
  assets/gba/battle/ui/*.png          界面精灵（RGBA）
  assets/gba/battle/ui/textbox_bg.png 消息框背景 240×48（BG0 第 0 页）
  assets/gba/battle/ui/action_bg.png  行动菜单背景 240×48（BG0 第 1 页：提示框+菜单窗）
  assets/gba/battle/ui/moves_bg.png   招式菜单背景 240×48（BG0 第 2 页：招式窗+信息窗）
  assets/gba/battle/ui/window_frame.png 24×24 窗口边框九宫格（3×3 个 8px 图块）
  assets/gba/battle/ui/balls/*.png    精灵球投掷/开启帧
  assets/gba/battle/bg/<env>.png      战斗背景 240×112（环境层，含两个 32×32 screenblock）
"""
import argparse
import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

UI_SPRITES = [
    "healthbox_singles_opponent",
    "healthbox_singles_player",
    "healthbox_doubles_opponent",
    "healthbox_doubles_player",
    "healthbox_doubles_frameend",
    "healthbox_doubles_frameend_bar",
    "misc_frameend",
    "hpbar",
    "hpbar_anim",
    "expbar",
    "ball_display",
    "ball_status_bar",
    "enemy_mon_shadow",
    "level_up_banner",
    "misc",
    "ball_caught_indicator",
    "status",
    "status2",
    "status3",
    "status4",
]

ENVIRONMENTS = [
    "tall_grass", "long_grass", "sand", "water", "pond_water",
    "rock", "cave", "building", "underwater", "plain",
]

WEATHER_SPRITES = ["rain", "sandstorm", "snow0", "snow1"]


def read_jasc_pal(path):
    lines = Path(path).read_text(encoding="ascii", errors="ignore").splitlines()
    n = int(lines[2].strip())
    cols = []
    for line in lines[3:3 + n]:
        parts = line.split()
        if len(parts) < 3:
            continue
        cols.append(tuple(int(v) for v in parts[:3]))
    return cols


def indexed_to_rgba(path, transparent_zero=True):
    im = Image.open(path)
    pal = im.getpalette() or []
    src = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            idx = src[x, y]
            if transparent_zero and idx == 0:
                continue
            o = idx * 3
            if o + 2 >= len(pal):
                continue
            dst[x, y] = (pal[o], pal[o + 1], pal[o + 2], 255)
    return out


def render_tilemap(gfx_path, map_bin, palettes, width_tiles, height_tiles, tflip_margin=0):
    """按 GBA 图块地图渲染索引色 BG（每图块 8×8，4bpp，palette bits 12-15）。"""
    gfx = Image.open(gfx_path)
    src = gfx.load()
    gw = gfx.width
    ent_count = width_tiles * height_tiles
    raw = Path(map_bin).read_bytes()
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    out = Image.new("RGBA", (width_tiles * 8, height_tiles * 8), (0, 0, 0, 0))
    dst = out.load()
    for idx in range(min(ent_count, len(entries))):
        e = entries[idx]
        tid = e & 0x3FF
        hf = (e >> 10) & 1
        vf = (e >> 11) & 1
        pb = (e >> 12) & 0xF
        tx = idx % width_tiles
        ty = idx // width_tiles
        bx = (tid % (gw // 8)) * 8
        by = (tid // (gw // 8)) * 8
        if by >= gfx.height:
            continue
        for py in range(8):
            for px in range(8):
                sx = px if not hf else 7 - px
                sy = py if not vf else 7 - py
                ci = src[bx + sx, by + sy]
                if ci == 0:
                    continue
                pal_idx = pb * 16 + ci
                if pal_idx >= len(palettes):
                    pal_idx = ci
                c = palettes[pal_idx]
                dst[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    return out


def render_textbox_bg_textures(src_dir):
    """渲染 textbox BG0 的 3 页（每页 240×48，屏幕底部 y=112..160）。"""
    palette = (read_jasc_pal(src_dir / "textbox_0.pal")
               + read_jasc_pal(src_dir / "textbox_1.pal"))
    full = render_tilemap(src_dir / "textbox.png", src_dir / "textbox_map.bin",
                          palette, 32, 64)
    pages = []
    for p in range(3):
        page = full.crop((0, p * 160 + 112, 240, p * 160 + 160))
        pages.append(page)
    return pages


def export_small_font(src_dir, out_dir):
    """导出原版 FONT_SMALL 字体图集（latin_small.png）用于血条框/队伍列表等小号文字。

    原版 4bpp 字体 PNG 的像素索引语义：1=前景笔画，2=阴影，0/3=透明/背景。
    输出白色字 + 半透明阴影（与 gba_font.png 相同约定，绘制时 modulate 染色）。
    """
    import json
    import re
    im = Image.open(src_dir / "graphics/fonts/latin_small.png")
    src = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            v = src[x, y]
            if v == 1:
                dst[x, y] = (255, 255, 255, 255)
            elif v == 2:
                dst[x, y] = (255, 255, 255, 96)
    out.save(out_dir / "font_small.png")
    fonts_c = (src_dir / "src/fonts.c").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"gFontSmallLatinGlyphWidths\[\]\s*=\s*\{(.*?)\};", fonts_c, re.S)
    widths = [int(v) for v in re.findall(r"\d+", m.group(1))] if m else []
    (out_dir / "font_small_widths.json").write_text(json.dumps(widths), encoding="utf-8")
    return len(widths)


def render_environment(env_dir):
    """渲染 240×112 的战斗环境背景（tiles + map.bin + palette.pal 三个 16 色 bank）。"""
    banks = read_jasc_pal(env_dir / "palette.pal")
    # BG_PLTT_ID(2) 起连续装载 3 个 16 色 bank（槽位 2/3/4），图块 palette 位通常为 2/3/4
    palette = []
    for pb in range(16):
        if 2 <= pb <= 4:
            bank = banks[(pb - 2) * 16:(pb - 1) * 16]
            if len(bank) < 16:
                bank = (banks[:16] + [(0, 0, 0)] * 16)[:16]
            palette.extend(bank)
        else:
            palette.extend([(0, 0, 0)] * 16)
    full = render_tilemap(env_dir / "tiles.png", env_dir / "map.bin",
                          palette, 32, 32)
    return full.crop((0, 0, 240, 112))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/battle"))
    args = ap.parse_args()
    src = Path(args.src)
    ui_src = src / "graphics/battle_interface"
    out_ui = Path(args.out) / "ui"
    out_bg = Path(args.out) / "bg"
    out_ui.mkdir(parents=True, exist_ok=True)
    out_bg.mkdir(parents=True, exist_ok=True)

    count = 0
    for name in UI_SPRITES:
        p = ui_src / (name + ".png")
        if not p.exists():
            print(f"[battle-ui] missing {p}")
            sys.exit(2)
        indexed_to_rgba(p).save(out_ui / (name + ".png"))
        count += 1

    # 三页背景（消息框 / 行动菜单 / 招式菜单）
    pages = render_textbox_bg_textures(ui_src)
    pages[0].save(out_ui / "textbox_bg.png")
    pages[1].save(out_ui / "action_bg.png")
    pages[2].save(out_ui / "moves_bg.png")
    # 招式菜单第 2 页左上角窗口的 24×24 九宫格边框（3×3 图块）
    pages[2].crop((1, 1, 25, 25)).save(out_ui / "window_frame.png")
    count += 4
    export_small_font(src, out_ui)
    count += 2

    # 精灵球素材
    balls_src = src / "graphics/balls"
    balls_out = out_ui / "balls"
    balls_out.mkdir(parents=True, exist_ok=True)
    ball_count = 0
    if balls_src.exists():
        for p in sorted(balls_src.glob("*.png")):
            if p.stem == "icon_palettes":
                continue
            try:
                indexed_to_rgba(p).save(balls_out / p.name)
                ball_count += 1
            except Exception as exc:  # noqa: BLE001
                print(f"[battle-ui] skip ball {p.name}: {exc}")

    # 战斗背景（BG2 主背景 + BG1 入场前景层）
    bg_count = 0
    for env in ENVIRONMENTS:
        env_dir = src / "graphics/battle_environment" / env
        plain_env = env == "plain"
        if plain_env:
            # plain 只有调色板，复用 building 的 tiles/map 与前景层
            base = src / "graphics/battle_environment/building"
            tiles_src = base / "tiles.png"
            map_src = base / "map.bin"
            anim_tiles_src = base / "anim_tiles.png"
            anim_map_src = base / "anim_map.bin"
        else:
            tiles_src = env_dir / "tiles.png"
            map_src = env_dir / "map.bin"
            anim_tiles_src = env_dir / "anim_tiles.png"
            anim_map_src = env_dir / "anim_map.bin"
        banks = read_jasc_pal(env_dir / "palette.pal")
        palette = []
        for pb in range(16):
            if 2 <= pb <= 4:
                bank = banks[(pb - 2) * 16:(pb - 1) * 16]
                if len(bank) < 16:
                    bank = (banks[:16] + [(0, 0, 0)] * 16)[:16]
                palette.extend(bank)
            else:
                palette.extend([(0, 0, 0)] * 16)
        full = render_tilemap(tiles_src, map_src, palette, 32, 32)
        full.crop((0, 0, 240, 112)).save(out_bg / (env + ".png"))
        # 入场前景层（BG1，优先级 0，叠在主背景之上、精灵之下：高草 / 水面波纹等）
        fg = render_tilemap(anim_tiles_src, anim_map_src, palette, 32, 32)
        fg.crop((0, 0, 240, 112)).save(out_bg / (env + "_fg.png"))
        bg_count += 1

    # 天气素材（原版 field_weather 精灵帧）
    weather_src = src / "graphics/weather"
    weather_out = Path(args.out) / "weather"
    weather_out.mkdir(parents=True, exist_ok=True)
    weather_count = 0
    for name in WEATHER_SPRITES:
        p = weather_src / (name + ".png")
        if not p.exists():
            print(f"[battle-ui] missing {p}")
            sys.exit(2)
        indexed_to_rgba(p).save(weather_out / (name + ".png"))
        weather_count += 1

    print(f"[battle-ui] ui sprites {count} / balls {ball_count} / backgrounds {bg_count} / weather {weather_count}")


if __name__ == "__main__":
    main()

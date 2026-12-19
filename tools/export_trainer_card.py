#!/usr/bin/env python3
"""导出 pokeemerald 训练家卡（TRAINER CARD / 玩家信息）界面素材。

来源 graphics/trainer_card/（Emerald：sHoennTrainerCard*）与对应输出（assets/gba/overworld/trainer_card/）：
  bg.bin + tiles.png + green.pal(bank1)                -> bg.png / bg_female.png 240×160 条纹底（BG2；女性换 female_bg.pal 索引 12/13 粉纹）
  front.bin + tiles.png + {green,bronze,copper,silver,gold}.pal(bank0)
                                                       -> front_0.png .. front_4.png 240×160 卡正面（BG0，0/1/2/3/4 星）
  back.bin  + 同上                                     -> back_0.png .. back_4.png 240×160 卡背面（BG0）
  badges.png（8 帧 16×16 徽章）                        -> badges.png 128×16 徽章贴图（BG3 调色板 3）
  tiles.png tile 143 + star.pal                        -> star.png 8×8 金星（BG3，x=15 格 y=7 格起每星 1 格）
立绘复用 assets/gba/battle/trainers/front/{brendan,may}.png（64×64，Hoenn 偏移 (1,0) → 屏幕 (153,40)）。

原版图块地图索引 0 透明（露出底层条纹），tiles.png 的调色板索引取低 4 位（& 0xF，如 tile 18 的 28/29 → 12/13）。
背景为 30×20 图块（240×160），条目使用 palette bank 1；卡面图块使用 palette bank 0（三星档 48 色 = 3 bank）。
"""
import argparse
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

STAR_TILE = 143
BADGE_FRAMES = 8
BADGE_SIZE = 16
STAR_PAL_INDEX = 0


def ascii_pal(path):
    """读取 JASC-PAL（RGB 三元组列表）。"""
    lines = [ln.strip() for ln in Path(path).read_text(encoding="ascii", errors="ignore").splitlines() if ln.strip()]
    n = int(lines[2])
    cols = []
    for ln in lines[3:3 + n]:
        parts = ln.split()
        if len(parts) >= 3:
            cols.append((int(parts[0]), int(parts[1]), int(parts[2])))
    return cols


def render_tilemap(tiles: Image.Image, raw: bytes, palettes):
    """按原版图块地图渲染 30×20 图块（240×160）RGBA 层。

    tiles: 8×8 图块集（P 模式，像素索引 & 0xF）；palettes: 调色板 bank 列表（None=该 bank 全透明）；
    每个条目：bits0-9 图块号，bit10 hflip，bit11 vflip，bits12-15 palette bank。
    """
    w_tiles, h_tiles = 30, 20
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    src = tiles.load()
    tw = tiles.width // 8
    th = tiles.height // 8
    out = Image.new("RGBA", (w_tiles * 8, h_tiles * 8), (0, 0, 0, 0))
    dst = out.load()
    for idx in range(min(w_tiles * h_tiles, len(entries))):
        e = entries[idx]
        tid = e & 0x3FF
        hf = (e >> 10) & 1
        vf = (e >> 11) & 1
        bank_id = (e >> 12) & 0xF
        if tid >= tw * th or bank_id >= len(palettes):
            continue
        bank = palettes[bank_id]
        if bank is None:
            continue
        bx0 = (tid % tw) * 8
        by0 = (tid // tw) * 8
        tx, ty = idx % w_tiles, idx // w_tiles
        for py in range(8):
            sy = by0 + (7 - py if vf else py)
            for px in range(8):
                sx = bx0 + (7 - px if hf else px)
                ci = src[sx, sy] & 0xF
                if ci == 0:
                    continue
                c = bank[ci] if ci < len(bank) else (0, 0, 0)
                dst[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    return out


def export_trainer_card(src: Path, out_dir: Path) -> dict:
    tc = src / "graphics/trainer_card"
    out_dir.mkdir(parents=True, exist_ok=True)
    tiles = Image.open(tc / "tiles.png")

    green = ascii_pal(tc / "green.pal")
    banks_green = [green[i * 16:(i + 1) * 16] for i in range(3)]
    tiers = [
        ("green", banks_green[0]),
        ("bronze", ascii_pal(tc / "bronze.pal")[:16]),
        ("copper", ascii_pal(tc / "copper.pal")[:16]),
        ("silver", ascii_pal(tc / "silver.pal")[:16]),
        ("gold", ascii_pal(tc / "gold.pal")[:16]),
    ]

    # 1) BG2 条纹底：bg.bin 全部为 tile 18 + palette bank 1（索引 12/13 = 浅/深蓝）
    bg_bank_male = banks_green[1]
    female_pal = ascii_pal(tc / "female_bg.pal")
    bg_bank_female = list(bg_bank_male)
    bg_bank_female[12] = female_pal[12]
    bg_bank_female[13] = female_pal[13]
    bg_raw = (tc / "bg.bin").read_bytes()
    banks_male = [None] * 16
    banks_male[1] = bg_bank_male
    banks_female = [None] * 16
    banks_female[1] = bg_bank_female
    render_tilemap(tiles, bg_raw, banks_male).save(out_dir / "bg.png")
    render_tilemap(tiles, bg_raw, banks_female).save(out_dir / "bg_female.png")

    # 2) BG0 卡面（front/back，5 档星级调色板：0 绿 / 1 铜 / 2 铜金 / 3 银 / 4 金）
    front_raw = (tc / "front.bin").read_bytes()
    back_raw = (tc / "back.bin").read_bytes()
    for i, (_name, pal0) in enumerate(tiers):
        render_tilemap(tiles, front_raw, [pal0]).save(out_dir / ("front_%d.png" % i))
        render_tilemap(tiles, back_raw, [pal0]).save(out_dir / ("back_%d.png" % i))

    # 3) BG3 徽章：badges.png 8 帧 16×16（调色板 3），索引 0 透明
    bimg = Image.open(tc / "badges.png")
    raw_pal = bimg.getpalette() or []
    bpal = [(raw_pal[i * 3], raw_pal[i * 3 + 1], raw_pal[i * 3 + 2]) for i in range(min(16, len(raw_pal) // 3))]
    bpx = bimg.load()
    out = Image.new("RGBA", (BADGE_FRAMES * BADGE_SIZE, BADGE_SIZE), (0, 0, 0, 0))
    dst = out.load()
    for y in range(BADGE_SIZE):
        for x in range(out.width):
            ci = bpx[x, y] & 0xF
            if ci == 0 or ci >= len(bpal):
                continue
            c = bpal[ci]
            dst[x, y] = (c[0], c[1], c[2], 255)
    out.save(out_dir / "badges.png")

    # 4) BG3 金星：tiles.png tile 143（索引 0 透明）+ star.pal（调色板 4）
    spal = ascii_pal(tc / "star.pal")
    star = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
    sst = star.load()
    tpx = tiles.load()
    sx0 = (STAR_TILE % (tiles.width // 8)) * 8
    sy0 = (STAR_TILE // (tiles.width // 8)) * 8
    for y in range(8):
        for x in range(8):
            ci = tpx[sx0 + x, sy0 + y] & 0xF
            if ci == 0 or ci >= len(spal):
                continue
            c = spal[ci]
            sst[x, y] = (c[0], c[1], c[2], 255)
    star.save(out_dir / "star.png")

    return {"bg": 2, "front": len(tiers), "back": len(tiers), "badges": BADGE_FRAMES, "star": 1}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/overworld/trainer_card"))
    args = ap.parse_args()
    res = export_trainer_card(Path(args.src), Path(args.out))
    print("[trainer-card] bg {bg} / front {front} / back {back} / badges {badges} / star {star}".format(**res))


if __name__ == "__main__":
    main()

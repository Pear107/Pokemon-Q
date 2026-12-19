#!/usr/bin/env python3
"""从 pokeemerald 导出原版 GBA 标题画面素材（240×160 / 60fps 规格）。

用法:
    python3 tools/export_gba_title_assets.py --src /path/to/pokeemerald --out assets/gba/title

素材来源（pokeemerald 反编译工程，宝可梦绿宝石 美版 BPEE）：
    graphics/title_screen/pokemon_logo.png     Pokémon 标志（8bpp，256×64，BG2 仿射层）
    graphics/title_screen/emerald_version.png  EMERALD VERSION 横幅（左右两半各 64×32 精灵）
    graphics/title_screen/press_start.png      PRESS START / ©2005 GAME FREAK 字条（5×32×8 × 2 行）
    graphics/title_screen/logo_shine.png       标志扫光遮罩（64×64 精灵窗口）
    graphics/title_screen/rayquaza.png         Rayquaza 剪影 / 远景（4bpp 图块集）
    graphics/title_screen/rayquaza.bin         该层 32×32 瓦片地图（BG0）
    graphics/title_screen/clouds.png           云层图块集（4bpp）
    graphics/title_screen/clouds.bin           云层 32×32 瓦片地图（BG1）
导出:
    pokemon_logo.png / emerald_version.png / press_start.png / logo_shine.png（RGBA）
    bg_rayquaza.png + bg_rayquaza_mark.png（调色板索引 15 的剪影标记色单独成遮罩）
    bg_clouds.png（256×256 拼合后的云层）
"""
import argparse
import os
import shutil
import struct

import numpy as np
from PIL import Image


def palette_rgb(im, count=16):
    pal = im.getpalette()
    if pal is None:
        return None
    rgb = np.array(pal[: count * 3], dtype=np.uint8).reshape(count, 3)
    return rgb


def indexed_rgba(path, transparent_index=0):
    im = Image.open(path)
    if im.mode != "P":
        return im.convert("RGBA")
    idx = np.array(im)
    pal = im.getpalette()
    if pal is None:
        return im.convert("RGBA")
    ncol = max(1, len(pal) // 3)
    rgb = np.array(pal[: ncol * 3], dtype=np.uint8).reshape(ncol, 3)
    idx = np.clip(idx, 0, ncol - 1)
    out = np.zeros((idx.shape[0], idx.shape[1], 4), dtype=np.uint8)
    out[..., :3] = rgb[idx]
    out[..., 3] = 255
    if transparent_index is not None:
        out[idx == transparent_index, 3] = 0
    return Image.fromarray(out, "RGBA")


def compose_tilemap(src_dir, png_name, bin_name):
    """把 4bpp 图块集 PNG + 32×32 tilemap bin 拼成 256×256 背景（返回索引矩阵与 16 色调色板）。"""
    tiles = Image.open(os.path.join(src_dir, png_name))
    tp = np.array(tiles)
    th, tw = tp.shape[0] // 8, tp.shape[1] // 8
    raw = open(os.path.join(src_dir, bin_name), "rb").read()
    entries = struct.unpack("<%dH" % (32 * 32), raw[: 32 * 32 * 2])
    canvas = np.zeros((256, 256), dtype=np.uint8)
    for my in range(32):
        for mx in range(32):
            e = entries[my * 32 + mx]
            tile = e & 0x3FF
            if tile >= th * tw:
                continue
            hflip = (e >> 10) & 1
            vflip = (e >> 11) & 1
            tx = (tile % tw) * 8
            ty = (tile // tw) * 8
            t = tp[ty : ty + 8, tx : tx + 8].copy()
            if hflip:
                t = t[:, ::-1]
            if vflip:
                t = t[::-1, :]
            canvas[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8] = t
    pal16 = palette_rgb(tiles, 16)
    return canvas, pal16


def layer_rgba(idx, pal16, transparent=(), only=None):
    h, w = idx.shape
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = pal16[np.clip(idx, 0, 15)]
    out[..., 3] = 255
    for t in transparent:
        out[idx == t, 3] = 0
    if only is not None:
        out[~np.isin(idx, list(only)), 3] = 0
    return Image.fromarray(out, "RGBA")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="pokeemerald root")
    ap.add_argument("--out", required=True, help="output directory")
    args = ap.parse_args()
    src_dir = os.path.join(args.src, "graphics", "title_screen")
    out = args.out
    os.makedirs(out, exist_ok=True)
    os.makedirs(os.path.join(out, "source"), exist_ok=True)

    # 精灵 / 背景层原始 PNG 一并保留（溯源用）
    for f in [
        "pokemon_logo.png", "emerald_version.png", "press_start.png",
        "logo_shine.png", "rayquaza.png", "rayquaza.bin", "clouds.png", "clouds.bin",
    ]:
        shutil.copyfile(os.path.join(src_dir, f), os.path.join(out, "source", f))

    indexed_rgba(os.path.join(src_dir, "pokemon_logo.png")).save(os.path.join(out, "pokemon_logo.png"))
    indexed_rgba(os.path.join(src_dir, "emerald_version.png")).save(os.path.join(out, "emerald_version.png"))
    indexed_rgba(os.path.join(src_dir, "press_start.png")).save(os.path.join(out, "press_start.png"))

    # logo_shine 在原版中作为 OBJ 窗口遮罩：所有非透明像素都等效为白色亮部
    shine = indexed_rgba(os.path.join(src_dir, "logo_shine.png"), transparent_index=0)
    sa = np.array(shine)
    nz = sa[..., 3] > 0
    sa[nz, :3] = 255
    sa[nz, 3] = 255
    Image.fromarray(sa, "RGBA").save(os.path.join(out, "logo_shine.png"))

    # BG0: Rayquaza / 远景（索引 15 为动态标记色，单独导出成遮罩）
    ray_idx, ray_pal = compose_tilemap(src_dir, "rayquaza.png", "rayquaza.bin")
    layer_rgba(ray_idx, ray_pal, transparent=(0, 15)).save(os.path.join(out, "bg_rayquaza.png"))
    mark = np.zeros((256, 256, 4), dtype=np.uint8)
    mark[ray_idx == 15] = (255, 255, 255, 255)
    Image.fromarray(mark, "RGBA").save(os.path.join(out, "bg_rayquaza_mark.png"))

    # BG1: 云层
    cl_idx, cl_pal = compose_tilemap(src_dir, "clouds.png", "clouds.bin")
    layer_rgba(cl_idx, cl_pal, transparent=(0,)).save(os.path.join(out, "bg_clouds.png"))

    print("exported to", out)
    for f in sorted(os.listdir(out)):
        if f.endswith(".png"):
            im = Image.open(os.path.join(out, f))
            print(" ", f, im.size, im.mode)


if __name__ == "__main__":
    main()

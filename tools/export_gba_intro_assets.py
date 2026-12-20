#!/usr/bin/env python3
"""从 pokeemerald 导出原版开场素材（Scene 0 版权画面 + 完整 Scene 1）。

用法:
    python3 tools/export_gba_intro_assets.py --src /path/to/pokeemerald --out assets/gba/intro

素材来源（pokeemerald 反编译工程，宝可梦绿宝石 美版 BPEE）：
    graphics/intro/copyright.png + copyright.bin   Scene 0 版权画面（4bpp 图块 + 32×32 tilemap）
    graphics/intro/scene_1/bg.png + bg0..3_map.bin Scene 1 植物 / 天空背景（4 层 BG，各 32×32 tilemap）
    graphics/intro/scene_1/drops_logo.png         水滴 / GAME FREAK 字母 / 蓝色 G 徽标图块表
    graphics/intro/scene_1/sparkle.png            水面闪光 8 帧（16×16，取前 5 帧）
    graphics/intro/scene_1/flygon.png             沙漠蜻蜓剪影（64×32）
    graphics/intro/scene_1/{drops,logo,text}.pal  调色板（JASC-PAL 文本格式）

导出:
    copyright_screen.png  240×160 版权画面（透明底 + 白色文字，叠黑底显示）
    scene1_bg.png         240×160 Scene 1 初始画面（BG0..3 按 GBA VOFS 40/24/80/0 叠合）
    scene1_bg0..3.png     4 层 BG 原始 256×256 图像（向上摇镜时按各层 VOFS 逐帧重排）
    gf_letters.png        7 帧 GAME FREAK 字母（16×16 × 7，横向排列，透明索引 0）
    gf_emblem.png         32×64 蓝色 G 徽标
    drop_reflection.png   32×32 水滴倒影（DROP_ANIM_REFLECTION，tile 0）
    drop_upper.png        32×32 水滴上半（DROP_ANIM_UPPER_HALF，tile 16）
    drop_lower.png        32×32 水滴下半（DROP_ANIM_LOWER_HALF，tile 24）
    drop_ripple.png       64×32 落水涟漪（DROP_ANIM_RIPPLE，tile 48）
    sparkle.png           水面闪光 5 帧（16×16 × 5，横向排列）
    flygon_silhouette.png 64×32 沙漠蜻蜓剪影（单色 + 透明）
    fade_palette.json     logo / drops / text 调色板（供字母变蓝淡入淡出逐帧取色）
    source/               原始 PNG / bin / pal 保留溯源
"""
import argparse
import json
import os
import shutil
import struct

import numpy as np
from PIL import Image


def parse_jasc_pal(path):
    lines = open(path, encoding="ascii", errors="ignore").read().strip().splitlines()
    n = int(lines[2].strip())
    cols = []
    for line in lines[3 : 3 + n]:
        parts = line.split()
        if len(parts) >= 3:
            cols.append([int(parts[0]), int(parts[1]), int(parts[2])])
    return cols


def compose_tilemap(tiles_idx, pal_rgb, map_path, transparent_index=0):
    """4bpp 图块集（单色板 16 色）+ 32×32 tilemap -> 256×256 RGBA。"""
    th, tw = tiles_idx.shape[0] // 8, tiles_idx.shape[1] // 8
    raw = open(map_path, "rb").read()
    entries = struct.unpack("<%dH" % (32 * 32), raw[: 32 * 32 * 2])
    canvas = np.zeros((256, 256), dtype=np.uint8)
    for my in range(32):
        for mx in range(32):
            e = entries[my * 32 + mx]
            tile = e & 0x3FF
            if tile >= th * tw:
                continue
            tx, ty = (tile % tw) * 8, (tile // tw) * 8
            t = tiles_idx[ty : ty + 8, tx : tx + 8].copy()
            if (e >> 10) & 1:
                t = t[:, ::-1]
            if (e >> 11) & 1:
                t = t[::-1, :]
            canvas[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8] = t
    out = np.zeros((256, 256, 4), dtype=np.uint8)
    out[..., :3] = pal_rgb[np.clip(canvas, 0, len(pal_rgb) - 1)]
    out[..., 3] = 255
    out[canvas == transparent_index, 3] = 0
    return Image.fromarray(out, "RGBA")


def extract_sprite_tiles(sheet_idx, tile_index, w, h, palette, tile_columns):
    """按 GBA OBJ 1D mapping 从 4 列 tile 图块表重排成 w×h 精灵帧。"""
    arr = np.zeros((h, w), dtype=np.uint8)
    ntw = w // 8
    for i in range(h // 8):
        for j in range(ntw):
            tt = tile_index + i * ntw + j
            tx = (tt % tile_columns) * 8
            ty = (tt // tile_columns) * 8
            arr[i * 8 : i * 8 + 8, j * 8 : j * 8 + 8] = sheet_idx[ty : ty + 8, tx : tx + 8]
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = palette[np.clip(arr, 0, len(palette) - 1)]
    out[..., 3] = 255
    out[arr == 0, 3] = 0
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="pokeemerald root")
    ap.add_argument("--out", required=True, help="output directory")
    args = ap.parse_args()
    root = args.src
    intro_dir = os.path.join(root, "graphics", "intro")
    scene1 = os.path.join(intro_dir, "scene_1")
    out = args.out
    os.makedirs(out, exist_ok=True)
    src_out = os.path.join(out, "source")
    os.makedirs(src_out, exist_ok=True)

    # 保留溯源文件
    for fn in ["copyright.png", "copyright.bin"]:
        shutil.copyfile(os.path.join(intro_dir, fn), os.path.join(src_out, fn))
    for fn in ["bg.png", "bg0_map.bin", "bg1_map.bin", "bg2_map.bin", "bg3_map.bin",
               "drops_logo.png", "drops.pal", "logo.pal", "text.pal",
               "sparkle.png", "flygon.png"]:
        shutil.copyfile(os.path.join(scene1, fn), os.path.join(src_out, fn))

    # ---- Scene 0 版权画面 ----
    copy_im = Image.open(os.path.join(intro_dir, "copyright.png"))
    copy_idx = np.array(copy_im)
    cp_pal_raw = copy_im.getpalette()
    cp_pal = np.array(cp_pal_raw[: 16 * 3], dtype=np.uint8).reshape(16, 3)
    copyright_img = compose_tilemap(copy_idx, cp_pal, os.path.join(intro_dir, "copyright.bin"), 0)
    copyright_img.crop((0, 0, 240, 160)).save(os.path.join(out, "copyright_screen.png"))

    # ---- Scene 1 背景：4 层 BG（256×256，透明索引 0）----
    # GBA 文本 BG 尺寸 256×512（32×64 tile）：前 32 行来自各层 tilemap，后 32 行清零；
    # 屏幕第 y 行显示图层第 (y + VOFS) mod 512 行，落在 [256,512) 的部分为空白。
    bg_im = Image.open(os.path.join(scene1, "bg.png"))
    bg_idx = np.array(bg_im)
    bg_pal = np.array(bg_im.getpalette()[: 256 * 3], dtype=np.uint8).reshape(256, 3)
    th, tw = bg_idx.shape[0] // 8, bg_idx.shape[1] // 8  # 16 × 64 tiles

    def build_bg_layer(map_file):
        entries = struct.unpack("<1024H", open(os.path.join(scene1, map_file), "rb").read())
        rgba = np.zeros((256, 256, 4), dtype=np.uint8)
        for my in range(32):
            for mx in range(32):
                e = entries[my * 32 + mx]
                tile = e & 0x3FF
                bank = (e >> 12) & 0xF
                if tile >= th * tw:
                    continue
                ty, tx = (tile // tw) * 8, (tile % tw) * 8
                t = bg_idx[ty : ty + 8, tx : tx + 8] & 0x0F
                if (e >> 10) & 1:
                    t = t[:, ::-1]
                if (e >> 11) & 1:
                    t = t[::-1, :]
                rgb = bg_pal[np.clip(bank * 16 + t, 0, 255)]
                rgba[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = rgb
                rgba[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(t != 0, 255, 0)
        return rgba

    bg_files = ["bg0_map.bin", "bg1_map.bin", "bg2_map.bin", "bg3_map.bin"]
    bg_layers = [build_bg_layer(fn) for fn in bg_files]
    for i, lay in enumerate(bg_layers):
        Image.fromarray(lay, "RGBA").save(os.path.join(out, "scene1_bg%d.png" % i))

    def render_screen(vofs_list):
        screen = np.zeros((160, 240, 4), dtype=np.uint8)
        # 从后到前：BG3 → BG2 → BG1 → BG0
        for idx in [3, 2, 1, 0]:
            lay = bg_layers[idx]
            v = vofs_list[idx]
            for y in range(160):
                r = (y + v) % 512
                if r < 256:
                    row = lay[r, :240]
                    m = row[:, 3] > 0
                    screen[y, m] = row[m]
        return Image.fromarray(screen, "RGBA")

    render_screen([40, 24, 80, 0]).save(os.path.join(out, "scene1_bg.png"))

    # ---- Game Freak 字母与蓝色 G 徽标 ----
    sheet_im = Image.open(os.path.join(scene1, "drops_logo.png"))
    sheet_idx = np.array(sheet_im)
    logo_pal = parse_jasc_pal(os.path.join(scene1, "logo.pal"))
    logo_pal_np = np.array(logo_pal, dtype=np.uint8)
    palette_used = np.array(sheet_im.getpalette()[: 16 * 3], dtype=np.uint8).reshape(16, 3)
    # PNG 自带调色板与 logo.pal 一致；若不一致以 PNG 实际色彩为准
    pal_for_sheet = palette_used
    # 字母帧：sAnim_GameFreakLetter G/A/M/E/F/R/K -> ANIMCMD_FRAME 80/84/88/92/96/100/104
    letter_frames = [80, 84, 88, 92, 96, 100, 104]
    strip = np.zeros((16, 16 * len(letter_frames), 4), dtype=np.uint8)
    for i, t in enumerate(letter_frames):
        fr = extract_sprite_tiles(sheet_idx, t, 16, 16, pal_for_sheet, 4)
        strip[:, i * 16 : (i + 1) * 16] = fr
    Image.fromarray(strip, "RGBA").save(os.path.join(out, "gf_letters.png"))
    emblem = extract_sprite_tiles(sheet_idx, 128, 32, 64, pal_for_sheet, 4)
    Image.fromarray(emblem, "RGBA").save(os.path.join(out, "gf_emblem.png"))

    # ---- 水滴帧（运行时使用 drops.pal 上色：绿白高光）----
    drops_pal = np.array(parse_jasc_pal(os.path.join(scene1, "drops.pal")), dtype=np.uint8)
    for fn, tile, w, h in [
        ("drop_reflection.png", 0, 32, 32),
        ("drop_upper.png", 16, 32, 32),
        ("drop_lower.png", 24, 32, 32),
        ("drop_ripple.png", 48, 64, 32),
    ]:
        fr = extract_sprite_tiles(sheet_idx, tile, w, h, drops_pal, 4)
        Image.fromarray(fr, "RGBA").save(os.path.join(out, fn))

    # ---- 水面闪光 5 帧（sparkle.png 为 16×16 × 8 竖向排列，取前 5 帧横向重排）----
    sp_im = Image.open(os.path.join(scene1, "sparkle.png"))
    sp_idx = np.array(sp_im)
    sp_pal = np.array(sp_im.getpalette()[: 16 * 3], dtype=np.uint8).reshape(16, 3)
    strip_sp = np.zeros((16, 16 * 5, 4), dtype=np.uint8)
    for i in range(5):
        fr = sp_idx[i * 16 : (i + 1) * 16, :16]
        strip_sp[:, i * 16 : (i + 1) * 16, :3] = sp_pal[np.clip(fr, 0, 15)]
        strip_sp[:, i * 16 : (i + 1) * 16, 3] = np.where(fr != 0, 255, 0)
    Image.fromarray(strip_sp, "RGBA").save(os.path.join(out, "sparkle.png"))

    # ---- 沙漠蜻蜓剪影（flygon.png 64×32 单色 + 透明）----
    fl_im = Image.open(os.path.join(scene1, "flygon.png"))
    fl_idx = np.array(fl_im)
    fl_pal = np.array(fl_im.getpalette()[: 16 * 3], dtype=np.uint8).reshape(16, 3)
    fly_out = np.zeros((32, 64, 4), dtype=np.uint8)
    fly_out[..., :3] = fl_pal[np.clip(fl_idx, 0, 15)]
    fly_out[..., 3] = np.where(fl_idx != 0, 255, 0)
    Image.fromarray(fly_out, "RGBA").save(os.path.join(out, "flygon_silhouette.png"))

    # ---- 调色板数据（字母变蓝淡入淡出） ----
    fade_data = {
        "logo": logo_pal,
        "drops": parse_jasc_pal(os.path.join(scene1, "drops.pal")),
        "text": parse_jasc_pal(os.path.join(scene1, "text.pal")),
        "fade_indices": [15, 4, 10],
        "fade_offsets": [0, 16, 32],
        "color_count": 9,
    }
    with open(os.path.join(out, "fade_palette.json"), "w", encoding="utf-8") as f:
        json.dump(fade_data, f, ensure_ascii=False, indent=1)

    export_scene2(root, out, src_out)
    export_scene3(root, out, src_out)
    export_rayquaza_scene(root, out, src_out)
    export_birch_speech(root, out, src_out)
    export_birch_ui(root, out, src_out)

    print("exported to", out)
    for fn in ["copyright_screen.png", "scene1_bg.png", "scene1_bg0.png", "scene1_bg1.png",
               "scene1_bg2.png", "scene1_bg3.png", "gf_letters.png", "gf_emblem.png",
               "drop_reflection.png", "drop_upper.png", "drop_lower.png", "drop_ripple.png",
               "sparkle.png", "flygon_silhouette.png"]:
        im = Image.open(os.path.join(out, fn))
        print(" ", fn, im.size, im.mode)


def _full_palette(im):
    pal = im.getpalette()
    n = len(pal) // 3
    return np.array(pal[: n * 3], dtype=np.uint8).reshape(n, 3)


def _affine8_compose(im, map_path, wt, ht, nbytes=4096, pal_override=None):
    """8bpp 图块（128×128 = 16×16 tiles）+ affine 1 字节/项 tilemap -> 512×512/256×256 RGBA。"""
    idx = np.array(im)
    pal = np.array(pal_override, dtype=np.uint8) if pal_override is not None else _full_palette(im)
    th, tw = idx.shape[0] // 8, idx.shape[1] // 8
    raw = open(map_path, "rb").read()[: wt * ht]
    out = np.zeros((ht * 8, wt * 8, 4), dtype=np.uint8)
    for my in range(ht):
        for mx in range(wt):
            t = raw[my * wt + mx]
            if t >= th * tw:
                continue
            ty, tx = (t // tw) * 8, (t % tw) * 8
            p = idx[ty : ty + 8, tx : tx + 8]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = pal[np.clip(p, 0, len(pal) - 1)]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p != 0, 255, 0)
    return out


def _affine8_mask(im, map_path, wt, ht, target_index):
    """提取 affine 8bpp 图中某个颜色索引的蒙版（白/透明），用于运行时动态发光色。"""
    idx = np.array(im)
    th, tw = idx.shape[0] // 8, idx.shape[1] // 8
    raw = open(map_path, "rb").read()[: wt * ht]
    out = np.zeros((ht * 8, wt * 8, 4), dtype=np.uint8)
    for my in range(ht):
        for mx in range(wt):
            t = raw[my * wt + mx]
            if t >= th * tw:
                continue
            ty, tx = (t // tw) * 8, (t % tw) * 8
            p = idx[ty : ty + 8, tx : tx + 8]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = 255
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p == target_index, 255, 0)
    return out


def _text16_index_map(gfx_idx, gfx_tw, map_path, wt, ht):
    """4bpp 图块 + 16 位/项 text tilemap -> 256×256 调色板索引图（含 H/V 翻转，0 为透明）。"""
    raw = open(map_path, "rb").read()
    u16 = np.frombuffer(raw[: wt * ht * 2], dtype="<u2")
    th = gfx_idx.shape[0] // 8
    out = np.zeros((ht * 8, wt * 8), dtype=np.uint8)
    for my in range(ht):
        for mx in range(wt):
            e = int(u16[my * wt + mx])
            t = e & 0x3FF
            if t >= th * gfx_tw:
                continue
            ty, tx = (t // gfx_tw) * 8, (t % gfx_tw) * 8
            p = gfx_idx[ty : ty + 8, tx : tx + 8].copy()
            if (e >> 10) & 1:
                p = p[:, ::-1]
            if (e >> 11) & 1:
                p = p[::-1, :]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8] = p
    return out


def _text16_compose(gfx_idx, gfx_tw, map_path, wt, ht, pal_banks):
    """4bpp 图块（16 色，按 entry 的 palette bank 上色）+ 16 位/项 text tilemap。"""
    raw = open(map_path, "rb").read()
    u16 = np.frombuffer(raw[: wt * ht * 2], dtype="<u2")
    th = gfx_idx.shape[0] // 8
    out = np.zeros((ht * 8, wt * 8, 4), dtype=np.uint8)
    for my in range(ht):
        for mx in range(wt):
            e = int(u16[my * wt + mx])
            t = e & 0x3FF
            if t >= th * gfx_tw:
                continue
            bank = (e >> 12) & 0xF
            ty, tx = (t // gfx_tw) * 8, (t % gfx_tw) * 8
            p = gfx_idx[ty : ty + 8, tx : tx + 8].copy()
            if (e >> 10) & 1:
                p = p[:, ::-1]
            if (e >> 11) & 1:
                p = p[::-1, :]
            pal = pal_banks[bank * 16 : (bank + 1) * 16]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = pal[np.clip(p, 0, 15)]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p != 0, 255, 0)
    return out


def export_scene3(root, out, src_out):
    """Scene 3（精灵球转场 / 固拉多 / 盖欧卡 / 云层 / 闪电 / 裂空座）素材。"""
    s3 = os.path.join(root, "graphics", "intro", "scene_3")
    for fn in ["pokeball.png", "pokeball_map.bin", "groudon.png", "groudon.bin",
               "kyogre.png", "kyogre.bin", "legend_bg.png", "groudon_bg.bin", "kyogre_bg.bin",
               "clouds.png", "clouds_sun.bin", "clouds_left.bin", "clouds_right.bin",
               "rayquaza.png", "rayquaza.bin", "rayquaza_clouds.png", "rayquaza_clouds.bin",
               "lightning.png", "bubbles.png", "misc.png", "rayquaza_orb.pal", "bg.pal"]:
        shutil.copyfile(os.path.join(s3, fn), os.path.join(src_out, fn))
    rocks_src = os.path.join(root, "graphics", "battle_anims", "sprites", "rocks.png")
    if os.path.exists(rocks_src):
        shutil.copyfile(rocks_src, os.path.join(src_out, "rocks.png"))

    bg_pal = np.array(parse_jasc_pal(os.path.join(s3, "bg.pal")), dtype=np.uint8)
    bg_pal_full = bg_pal.reshape(-1, 3)

    # 精灵球转场（256×256 affine，8bpp）
    pb_im = Image.open(os.path.join(s3, "pokeball.png"))
    Image.fromarray(_affine8_compose(pb_im, os.path.join(s3, "pokeball_map.bin"), 32, 32), "RGBA").save(
        os.path.join(out, "s3_pokeball.png"))
    # 固拉多 / 盖欧卡 512×512 8bpp affine 底图（前 4096 字节为 64×64 tilemap）
    # 运行时 8bpp 配色使用 gIntro3Bg_Pal（bg.pal 256 色），而非 PNG 自带调色板：
    # 固拉多索引 31 / 盖欧卡索引 47 为动态发光色，单独导出蒙版供逐帧改色。
    gr_im = Image.open(os.path.join(s3, "groudon.png"))
    Image.fromarray(_affine8_compose(gr_im, os.path.join(s3, "groudon.bin"), 64, 64, pal_override=bg_pal_full), "RGBA").save(
        os.path.join(out, "s3_groudon.png"))
    Image.fromarray(_affine8_mask(gr_im, os.path.join(s3, "groudon.bin"), 64, 64, 31), "RGBA").save(
        os.path.join(out, "s3_groudon_glow.png"))
    ky_im = Image.open(os.path.join(s3, "kyogre.png"))
    Image.fromarray(_affine8_compose(ky_im, os.path.join(s3, "kyogre.bin"), 64, 64, pal_override=bg_pal_full), "RGBA").save(
        os.path.join(out, "s3_kyogre.png"))
    Image.fromarray(_affine8_mask(ky_im, os.path.join(s3, "kyogre.bin"), 64, 64, 47), "RGBA").save(
        os.path.join(out, "s3_kyogre_glow.png"))

    # legend_bg：4bpp 索引图（灰度 PNG 无调色板，gbagfx 会做 15-pixel 反色），text map + bg.pal bank
    def legend_map(map_file, bank):
        lidx = (15 - (np.array(Image.open(os.path.join(s3, "legend_bg.png"))) >> 4)).astype(np.uint8)
        # 伪造 16 色索引数组后走 text16 流程会重复取 bank；此处直接按固定 bank 渲染
        raw = open(os.path.join(s3, map_file), "rb").read()
        u16 = np.frombuffer(raw[:2048], dtype="<u2")
        th, tw = lidx.shape[0] // 8, lidx.shape[1] // 8
        pal = bg_pal_full[bank * 16 : (bank + 1) * 16]
        res = np.zeros((256, 256, 4), dtype=np.uint8)
        for my in range(32):
            for mx in range(32):
                t = int(u16[my * 32 + mx]) & 0x3FF
                if t >= th * tw:
                    continue
                ty, tx = (t // tw) * 8, (t % tw) * 8
                p = lidx[ty : ty + 8, tx : tx + 8]
                res[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = pal[np.clip(p, 0, 15)]
                res[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p != 0, 255, 0)
        return res

    Image.fromarray(legend_map("groudon_bg.bin", 3), "RGBA").save(os.path.join(out, "s3_legend_groudon.png"))
    Image.fromarray(legend_map("kyogre_bg.bin", 4), "RGBA").save(os.path.join(out, "s3_legend_kyogre.png"))

    # 云 / 太阳 / 裂空座（4bpp 图块 + 16 位 text map，bg.pal 按 entry bank 上色）
    def load_4bpp(name):
        im = Image.open(os.path.join(s3, name))
        idx = np.array(im)
        return idx, idx.shape[1] // 8

    cl_idx, cl_tw = load_4bpp("clouds.png")
    Image.fromarray(_text16_compose(cl_idx, cl_tw, os.path.join(s3, "clouds_sun.bin"), 32, 32, bg_pal_full), "RGBA").save(
        os.path.join(out, "s3_clouds_sun.png"))
    Image.fromarray(_text16_compose(cl_idx, cl_tw, os.path.join(s3, "clouds_left.bin"), 64, 32, bg_pal_full), "RGBA").save(
        os.path.join(out, "s3_clouds_left.png"))
    Image.fromarray(_text16_compose(cl_idx, cl_tw, os.path.join(s3, "clouds_right.bin"), 64, 32, bg_pal_full), "RGBA").save(
        os.path.join(out, "s3_clouds_right.png"))

    def alpha_mask(rgba):
        m = np.zeros_like(rgba)
        m[..., :3] = 255
        m[..., 3] = np.where(rgba[..., 3] > 0, 255, 0)
        return m

    rq_idx, rq_tw = load_4bpp("rayquaza.png")
    rq_rgba = _text16_compose(rq_idx, rq_tw, os.path.join(s3, "rayquaza.bin"), 32, 32, bg_pal_full)
    Image.fromarray(rq_rgba, "RGBA").save(os.path.join(out, "s3_rayquaza.png"))
    Image.fromarray(alpha_mask(rq_rgba), "RGBA").save(os.path.join(out, "s3_ray_mask.png"))
    # 裂空座 BG2 按 bank5 索引拆分蒙版，运行时用动态 bank5 调色板上色（闪电/蓄力阶段逐色变化）
    rq_imap = _text16_index_map(rq_idx, rq_tw, os.path.join(s3, "rayquaza.bin"), 32, 32)
    for idx in sorted(int(v) for v in np.unique(rq_imap) if v != 0):
        m = np.zeros((256, 256, 4), dtype=np.uint8)
        m[..., :3] = 255
        m[..., 3] = np.where(rq_imap == idx, 255, 0)
        Image.fromarray(m, "RGBA").save(os.path.join(out, "s3_ray_i%d.png" % idx))
    # 裂空座 BG2 的天空块：palette 5 颜色 13（闪电阶段被逐帧改写为灰→白闪光色）
    sky_col = bg_pal_full[5 * 16 + 13]
    sky_m = np.zeros_like(rq_rgba)
    hit = (rq_rgba[..., 3] > 0) & np.all(rq_rgba[..., :3] == sky_col, axis=-1)
    sky_m[..., :3] = 255
    sky_m[..., 3] = np.where(hit, 255, 0)
    Image.fromarray(sky_m, "RGBA").save(os.path.join(out, "s3_ray_sky.png"))
    rqc_idx, rqc_tw = load_4bpp("rayquaza_clouds.png")
    rqc_rgba = _text16_compose(rqc_idx, rqc_tw, os.path.join(s3, "rayquaza_clouds.bin"), 32, 32, bg_pal_full)
    Image.fromarray(rqc_rgba, "RGBA").save(os.path.join(out, "s3_rayquaza_clouds.png"))
    Image.fromarray(alpha_mask(rqc_rgba), "RGBA").save(os.path.join(out, "s3_ray_clouds_mask.png"))

    # 精灵 sheet（保持原图竖排布局，RGBA）
    for src_name, dst_name, pal in [
        ("lightning.png", "s3_lightning.png", None),
        ("bubbles.png", "s3_bubbles.png", None),
        ("misc.png", "s3_orb.png", None),
    ]:
        im = Image.open(os.path.join(s3, src_name))
        p = _png_palette(im)
        Image.fromarray(_sprite_sheet_rgba(im, p), "RGBA").save(os.path.join(out, dst_name))
    if os.path.exists(rocks_src):
        im = Image.open(rocks_src)
        Image.fromarray(_sprite_sheet_rgba(im, _png_palette(im)), "RGBA").save(os.path.join(out, "s3_rocks.png"))

    meta = {"bg_pal": bg_pal.tolist()}
    with open(os.path.join(out, "s3_meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)


def _png_palette(img):
    pal = img.getpalette()[: 16 * 3]
    return np.array(pal, dtype=np.uint8).reshape(16, 3)


def _tilemap_area_256(im, map_path, pal, transparent_index=0):
    """32×32 tilemap + 4bpp 图块集 -> 256×256 RGBA（tile 内按 8×8，含 H/V flip）。"""
    idx = np.array(im)
    th, tw = idx.shape[0] // 8, idx.shape[1] // 8
    raw = open(map_path, "rb").read()
    entries = struct.unpack("<1024H", raw[: 2048])
    out = np.zeros((256, 256, 4), dtype=np.uint8)
    for my in range(32):
        for mx in range(32):
            e = entries[my * 32 + mx]
            tile = e & 0x3FF
            if tile >= th * tw:
                continue
            ty, tx = (tile // tw) * 8, (tile % tw) * 8
            t = idx[ty : ty + 8, tx : tx + 8].copy()
            if (e >> 10) & 1:
                t = t[:, ::-1]
            if (e >> 11) & 1:
                t = t[::-1, :]
            rgb = pal[np.clip(t, 0, len(pal) - 1)]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = rgb
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(t != transparent_index, 255, 0)
    # 若 tile 使用 16 色调色板 bank，则由调用方传入对应 bank 的 pal
    return out


def _sprite_sheet_rgba(im, pal):
    idx = np.array(im)
    out = np.zeros((idx.shape[0], idx.shape[1], 4), dtype=np.uint8)
    out[..., :3] = pal[np.clip(idx, 0, len(pal) - 1)]
    out[..., 3] = np.where(idx != 0, 255, 0)
    return out


def export_scene2(root, out, src_out):
    """Scene 2（骑行 / 野生宝可梦跟随）素材：
    - s2_trees.png / s2_trees_alt.png   BG3 远景（天空/山/树线），alt 为 9/10 号色交换帧
    - s2_grass.png                      BG1 前景草地
    - s2_*.png                          精灵 sheet（保持原版竖排帧布局，RGBA）
    """
    scene2 = os.path.join(root, "graphics", "intro", "scene_2")
    for fn in ["grass.png", "grass_map.bin", "trees.png", "trees_map.bin",
               "trees_small.png", "brendan.png", "bicycle.png", "flygon.png",
               "volbeat.png", "torchic.png", "manectric.png", "player.pal"]:
        shutil.copyfile(os.path.join(scene2, fn), os.path.join(src_out, fn))

    trees_im = Image.open(os.path.join(scene2, "trees.png"))
    trees_pal = _png_palette(trees_im)
    trees = _tilemap_area_256(trees_im, os.path.join(scene2, "trees_map.bin"), trees_pal)
    Image.fromarray(trees, "RGBA").save(os.path.join(out, "s2_trees.png"))
    # CycleSceneryPalette(0)：每 4 帧交换 BG 调色板 bank0 的索引 9 / 10 两色
    alt = trees.copy()
    c9 = trees_pal[9].copy()
    c10 = trees_pal[10].copy()
    is9 = np.all(trees[..., :3] == c9, axis=-1)
    is10 = np.all(trees[..., :3] == c10, axis=-1)
    alt[is9, :3] = c10
    alt[is10, :3] = c9
    Image.fromarray(alt, "RGBA").save(os.path.join(out, "s2_trees_alt.png"))

    grass_im = Image.open(os.path.join(scene2, "grass.png"))
    grass_pal = _png_palette(grass_im)
    grass = _tilemap_area_256(grass_im, os.path.join(scene2, "grass_map.bin"), grass_pal)
    Image.fromarray(grass, "RGBA").save(os.path.join(out, "s2_grass.png"))

    player_pal = np.array(parse_jasc_pal(os.path.join(scene2, "player.pal")), dtype=np.uint8)

    def save_sheet(src_name, dst_name, pal):
        im = Image.open(os.path.join(scene2, src_name))
        Image.fromarray(_sprite_sheet_rgba(im, pal), "RGBA").save(os.path.join(out, dst_name))

    save_sheet("brendan.png", "s2_brendan.png", player_pal)
    save_sheet("bicycle.png", "s2_bicycle.png", player_pal)
    for src_name, dst_name in [("flygon.png", "s2_flygon.png"), ("volbeat.png", "s2_volbeat.png"),
                               ("torchic.png", "s2_torchic.png"), ("manectric.png", "s2_manectric.png")]:
        im = Image.open(os.path.join(scene2, src_name))
        save_sheet(src_name, dst_name, _png_palette(im))

    # trees_small.png：宽 64（每行 8 个 8×8 tile），而 32×32 精灵按 OAM 1D 4 tile/行排列，
    # 需按 tile 编号重排为 32×32 + 16×32 + 16×32 三帧横条。
    ts_im = Image.open(os.path.join(scene2, "trees_small.png"))
    ts_idx = np.array(ts_im)
    ts_pal = _png_palette(ts_im)
    ts_strip = np.zeros((32, 64, 4), dtype=np.uint8)
    tx = 0
    for tile_i, fw in [(0, 32), (16, 16), (24, 16)]:
        fr = extract_sprite_tiles(ts_idx, tile_i, fw, 32, ts_pal, ts_idx.shape[1] // 8)
        ts_strip[:, tx : tx + fw] = fr
        tx += fw
    Image.fromarray(ts_strip, "RGBA").save(os.path.join(out, "s2_trees_small.png"))

    # 供运行时风吹换色使用
    meta = {
        "trees_pal": trees_pal.tolist(),
        "grass_pal": grass_pal.tolist(),
        "cycle_indices": [9, 10],
    }
    with open(os.path.join(out, "s2_meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)


# ===========================================================================
# 裂空座过场动画（rayquaza_scene.c，标题画面前 5 段）：DUO_FIGHT / TAKES_FLIGHT
# / DESCENDS / CHARGES / CHASES_AWAY。
# 导出为 Godot 可直接 draw_texture_rect 的 RGBA PNG：
#   4bpp text16 tilemap -> 按 tile 的 palette bank 上色合成 256×256
#   8bpp affine tilemap -> 单字节 tile + 自带调色板合成
#   sprite sheet        -> 保留原版竖排帧布局（运行时按 tile index 取帧）
# ===========================================================================
RQ_DIRS = ["scene_1", "scene_2", "scene_3", "scene_4", "scene_5"]


def _load_pal_banks(path_or_img, ncolors):
    """返回 (ncolors,3) 调色板；path_or_img 可为 JASC-PAL 路径或带调色板的 PIL 图。"""
    if isinstance(path_or_img, str):
        pal = np.array(parse_jasc_pal(path_or_img), dtype=np.uint8)
    else:
        p = path_or_img.getpalette()[: ncolors * 3]
        pal = np.array(p, dtype=np.uint8).reshape(-1, 3)
    if pal.shape[0] < ncolors:
        pal = np.vstack([pal, np.zeros((ncolors - pal.shape[0], 3), dtype=np.uint8)])
    return pal[:ncolors]


def _rq_text_map(gfx_path, map_path, pal_banks, wt=32, ht=32):
    """4bpp 图块（PNG palette=首 bank）+ text16 map + 多 bank 调色板 -> RGBA。"""
    im = Image.open(gfx_path)
    idx = np.array(im) & 0x0F
    tw = idx.shape[1] // 8
    bank = np.array(pal_banks, dtype=np.uint8).reshape(-1, 3)
    rgba = np.zeros((ht * 8, wt * 8, 4), dtype=np.uint8)
    raw = open(map_path, "rb").read()
    u16 = np.frombuffer(raw, dtype="<u2", count=wt * ht)
    th = idx.shape[0] // 8
    for my in range(ht):
        for mx in range(wt):
            e = int(u16[my * wt + mx])
            t = e & 0x3FF
            if t >= th * tw:
                continue
            pbank = (e >> 12) & 0xF
            ty, tx = (t // tw) * 8, (t % tw) * 8
            p = idx[ty : ty + 8, tx : tx + 8].copy()
            if (e >> 10) & 1:
                p = p[:, ::-1]
            if (e >> 11) & 1:
                p = p[::-1, :]
            rgb = bank[np.clip(pbank * 16 + p, 0, len(bank) - 1)]
            rgba[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = rgb
            rgba[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p != 0, 255, 0)
    return rgba


def _rq_affine_map(gfx_path, map_path, pal, wt=32, ht=32):
    """8bpp 图块 + 单字节 affine tilemap -> RGBA（透明索引 0）。"""
    im = Image.open(gfx_path)
    idx = np.array(im)
    pal = np.array(pal, dtype=np.uint8).reshape(-1, 3)
    tw, th = idx.shape[1] // 8, idx.shape[0] // 8
    raw = open(map_path, "rb").read()
    tiles = np.frombuffer(raw, dtype=np.uint8, count=wt * ht)
    out = np.zeros((ht * 8, wt * 8, 4), dtype=np.uint8)
    for my in range(ht):
        for mx in range(wt):
            t = int(tiles[my * wt + mx])
            if t >= th * tw:
                continue
            ty, tx = (t // tw) * 8, (t % tw) * 8
            p = idx[ty : ty + 8, tx : tx + 8]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, :3] = pal[np.clip(p, 0, len(pal) - 1)]
            out[my * 8 : my * 8 + 8, mx * 8 : mx * 8 + 8, 3] = np.where(p != 0, 255, 0)
    return out


def _rq_sheet(gfx_path, pal=None):
    """sprite sheet -> RGBA（保留帧布局，透明索引 0）。"""
    im = Image.open(gfx_path)
    idx = np.array(im)
    if pal is None:
        pal = _load_pal_banks(im, 16)
    pal = np.array(pal, dtype=np.uint8).reshape(-1, 3)
    out = np.zeros((idx.shape[0], idx.shape[1], 4), dtype=np.uint8)
    out[..., :3] = pal[np.clip(idx, 0, len(pal) - 1)]
    out[..., 3] = np.where(idx != 0, 255, 0)
    return out


def export_rayquaza_scene(root, out, src_out):
    rs = os.path.join(root, "graphics", "rayquaza_scene")

    # 保留溯源文件
    for d in RQ_DIRS:
        for fn in os.listdir(os.path.join(rs, d)):
            shutil.copyfile(os.path.join(rs, d, fn), os.path.join(src_out, "rq_%s_%s" % (d, fn)))

    def save(rgba, name):
        Image.fromarray(rgba.astype(np.uint8), "RGBA").save(os.path.join(out, name))

    # ---- Scene 1: 双神雷雨对峙 ----
    s1 = os.path.join(rs, "scene_1")
    clouds_pal = _load_pal_banks(Image.open(os.path.join(s1, "clouds.png")), 32)
    for i in (1, 2, 3):
        save(_rq_text_map(os.path.join(s1, "clouds.png"), os.path.join(s1, "clouds%d.bin" % i), clouds_pal),
             "rq1_clouds%d.png" % i)
    for name in ["groudon", "groudon_shoulder", "groudon_claw", "kyogre",
                 "kyogre_pectoral_fin", "kyogre_dorsal_fin"]:
        save(_rq_sheet(os.path.join(s1, name + ".png")), "rq1_%s.png" % name)

    # ---- Scene 2: 裂空座起飞 ----
    s2 = os.path.join(rs, "scene_2")
    rq_pal = _load_pal_banks(Image.open(os.path.join(s2, "rayquaza.png")), 32)
    save(_rq_text_map(os.path.join(s2, "bg.png"), os.path.join(s2, "bg.bin"), rq_pal), "rq2_bg.png")
    save(_rq_affine_map(os.path.join(s2, "rayquaza.png"), os.path.join(s2, "rayquaza.bin"), rq_pal, 32, 32),
         "rq2_rayquaza.png")
    save(_rq_sheet(os.path.join(s2, "smoke.png")), "rq2_smoke.png")

    # ---- Scene 3: 裂空座穿云降临 ----
    s3 = os.path.join(rs, "scene_3")
    d3_pal = _load_pal_banks(os.path.join(s3, "bg.pal"), 32)
    save(_rq_text_map(os.path.join(s3, "bg.png"), os.path.join(s3, "bg.bin"), d3_pal), "rq3_bg.png")
    save(_rq_text_map(os.path.join(s3, "light.png"), os.path.join(s3, "light.bin"), d3_pal), "rq3_light.png")
    save(_rq_sheet(os.path.join(s3, "rayquaza.png")), "rq3_rayquaza.png")
    save(_rq_sheet(os.path.join(s3, "rayquaza_tail.png")), "rq3_rayquaza_tail.png")

    # ---- Scene 4: 裂空座俯冲蓄力 ----
    s4 = os.path.join(rs, "scene_4")
    d4_pal = _load_pal_banks(os.path.join(s4, "bg.pal"), 64)
    # BG0 orbs 与 BG2 streaks 共用 charBase 2 的 streaks.png 图块；
    # BG1 rayquaza 用 rayquaza.png（charBase 1）；BG3 bg 用 bg.png（charBase 3）。
    for tile_name, gfx_name in [("bg", "bg"), ("orbs", "streaks"),
                                ("streaks", "streaks"), ("rayquaza", "rayquaza")]:
        save(_rq_text_map(os.path.join(s4, gfx_name + ".png"), os.path.join(s4, tile_name + ".bin"), d4_pal),
             "rq4_%s.png" % tile_name)

    # ---- Scene 5: 裂空座驱赶双神退场 ----
    s5 = os.path.join(rs, "scene_5")
    d5_pal = _load_pal_banks(os.path.join(s5, "bg.pal"), 48)
    save(_rq_text_map(os.path.join(s5, "light.png"), os.path.join(s5, "light.bin"), d5_pal), "rq5_light.png")
    # bg.bin 使用 light.png 的图块 + bg.pal（bg.png 缺失，图块共用 light.png）
    save(_rq_text_map(os.path.join(s5, "light.png"), os.path.join(s5, "bg.bin"), d5_pal), "rq5_bg.png")
    ring_pal = _load_pal_banks(Image.open(os.path.join(s5, "ring.png")), 48)
    save(_rq_affine_map(os.path.join(s5, "ring.png"), os.path.join(s5, "ring.bin"), ring_pal, 16, 16),
         "rq5_ring.png")
    for name in ["groudon", "groudon_tail", "kyogre", "rayquaza", "rayquaza_tail", "kyogre_splash"]:
        save(_rq_sheet(os.path.join(s5, name + ".png")), "rq5_%s.png" % name)

    # 调色板元数据（闪电闪白 / 双神闪黑 / 光柱用）
    meta = {
        "clouds_pal": clouds_pal.tolist(),
        "rq_pal": rq_pal.tolist(),
        "d3_pal": d3_pal.tolist(),
        "d4_pal": d4_pal.tolist(),
        "d5_pal": d5_pal.tolist(),
    }
    with open(os.path.join(out, "rq_meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
def export_birch_speech(root, out, src_out):
    """导出新游戏小田卷介绍 + 主角设置（pokeemerald src/main_menu.c 的
    NewGameBirchSpeech 全流程）所需素材。输出目录 assets/gba/birch_speech/。

    原版画面构成：
      BG1 = birch_speech/map.bin（32×20 tilemap）+ shadow.png（16×3 图块）
            顶部 y0..23 绿色渐变天空条（pal 9..14），中央 y73..103 黄色椭圆平台（pal 1..8）。
            平台随 FadePlatform 改 bank1 调色板明暗、随 BG1HOFS 水平滑动 0→-60。
      OBJ = birch.png（博士）、brendan.png / may.png（主角）、lotad/front.png（莲叶童子）、
            battle_transitions/pokeball.png（精灵球）。
    Godot 分层导出：bs_sky.png（顶部渐变条）、bs_platform.png（平台，可平移+调暗），
    各精灵转 RGBA（索引 0 透明），bs_meta.json 存文本/预设名/时序/调色板。
    """
    bs = os.path.join(root, "graphics", "birch_speech")
    tr = os.path.join(root, "graphics", "trainers")
    bd = os.path.join(out, "birch_speech")
    os.makedirs(bd, exist_ok=True)
    bs_src = os.path.join(src_out, "birch_speech")
    os.makedirs(bs_src, exist_ok=True)

    # 保留溯源文件
    for fn in ["birch.png", "shadow.png", "map.bin", "bg0.pal", "bg1.pal", "bg2.pal"]:
        shutil.copyfile(os.path.join(bs, fn), os.path.join(bs_src, fn))
    for src, name in [
        (os.path.join(tr, "front_pics", "brendan.png"), "brendan.png"),
        (os.path.join(tr, "front_pics", "may.png"), "may.png"),
        (os.path.join(tr, "palettes", "brendan.pal"), "brendan.pal"),
        (os.path.join(tr, "palettes", "may.pal"), "may.pal"),
        (os.path.join(root, "graphics", "pokemon", "lotad", "front.png"), "lotad_front.png"),
        (os.path.join(root, "graphics", "pokemon", "lotad", "anim_front.png"), "lotad_anim_front.png"),
        (os.path.join(root, "graphics", "pokemon", "lotad", "normal.pal"), "lotad_normal.pal"),
        (os.path.join(root, "graphics", "balls", "poke.png"), "ball_poke.png"),
        (os.path.join(root, "graphics", "battle_anims", "sprites", "particles.png"), "particles.png"),
        (os.path.join(root, "graphics", "battle_anims", "sprites", "circle_impact.png"), "circle_impact.png"),
        (os.path.join(root, "graphics", "text_window", "1.png"), "window_frame1.png"),
    ]:
        shutil.copyfile(src, os.path.join(bs_src, "bs_" + name))

    def save(rgba, name):
        Image.fromarray(rgba.astype(np.uint8), "RGBA").save(os.path.join(bd, name))

    def pal(p):
        return parse_jasc_pal(p)

    def sprite_rgba(path, pal_rgb=None, gba_quant=False, crop_box=None):
        im = Image.open(path)
        if crop_box is not None:
            im = im.crop(crop_box)
        idx = np.array(im)
        if pal_rgb is None:
            p = im.getpalette()
            pal_rgb = np.array(p[:16 * 3], dtype=np.uint8).reshape(16, 3)
        if gba_quant:
            # GBA 调色板为 5bit/通道：PNG 里的 8bit 值先量化到 5bit 再按硬件方式展开，
            # 与真机/mGBA 输出逐通道一致（例：98→99、106→107、213→214）。
            q5 = (pal_rgb.astype(np.int32) * 31 + 127) // 255
            pal_rgb = ((q5 * 255 + 15) // 31).astype(np.uint8)
        out = np.zeros((idx.shape[0], idx.shape[1], 4), dtype=np.uint8)
        out[..., :3] = pal_rgb[np.clip(idx, 0, len(pal_rgb) - 1)]
        out[..., 3] = np.where(idx != 0, 255, 0)
        return out

    # ---- BG1 tilemap → canvas(pal 索引) ----
    shadow = np.array(Image.open(os.path.join(bs, "shadow.png")))
    b0 = np.array(pal(os.path.join(bs, "bg0.pal")), dtype=np.uint8)
    b1 = np.array(pal(os.path.join(bs, "bg1.pal")), dtype=np.uint8)
    b2 = np.array(pal(os.path.join(bs, "bg2.pal")), dtype=np.uint8)
    raw = open(os.path.join(bs, "map.bin"), "rb").read()
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    th, tw = shadow.shape[0] // 8, shadow.shape[1] // 8
    W, H = 256, 160
    canvas = np.zeros((H, W), dtype=np.uint8)
    for i, ent in enumerate(entries):
        tile = ent & 0x3FF
        mx, my = i % 32, i // 32
        if tile >= th * tw:
            continue
        tx, ty = (tile % tw) * 8, (tile // tw) * 8
        t = shadow[ty:ty + 8, tx:tx + 8].copy()
        if (ent >> 10) & 1:
            t = t[:, ::-1]
        if (ent >> 11) & 1:
            t = t[::-1, :]
        canvas[my * 8:my * 8 + 8, mx * 8:mx * 8 + 8] = t

    # 天空条（pal 9..14，y0..23）与平台（pal 1..8）分层；pal 15=黑背景透明
    sky_idx = np.where((canvas >= 9) & (canvas <= 14), canvas, 0)
    plat_idx = np.where((canvas >= 1) & (canvas <= 8), canvas, 0)
    sky_rgba = np.zeros((H, W, 4), dtype=np.uint8)
    sky_rgba[..., :3] = b0[np.clip(sky_idx, 0, len(b0) - 1)]
    sky_rgba[..., 3] = np.where(sky_idx != 0, 255, 0)
    plat_rgba = np.zeros((H, W, 4), dtype=np.uint8)
    plat_rgba[..., :3] = b0[np.clip(plat_idx, 0, len(b0) - 1)]
    plat_rgba[..., 3] = np.where(plat_idx != 0, 255, 0)
    # 裁到 240 宽（GBA 显示宽度）
    save(sky_rgba[:, :240], "bs_sky.png")
    save(plat_rgba[:, :240], "bs_platform.png")

    # ---- OBJ 精灵 ----
    save(sprite_rgba(os.path.join(bs, "birch.png")), "bs_birch.png")
    save(sprite_rgba(os.path.join(tr, "front_pics", "brendan.png")), "bs_brendan.png")
    save(sprite_rgba(os.path.join(tr, "front_pics", "may.png")), "bs_may.png")
    # 莲叶童子是两帧动画物种（HasTwoFramesAnimation）：第 0 帧 = lotad/front.png，
    # 第 1 帧 = lotad/anim_front.png 的下半 64×64（落地后 StartSpriteAnim(1) 播
    # sAnim_Lotad_1：帧0×22 → 帧1×55 → 帧0×22，原版 b124..b137 即帧1姿态）。
    save(sprite_rgba(os.path.join(root, "graphics", "pokemon", "lotad", "front.png"), gba_quant=True), "bs_lotad.png")
    save(sprite_rgba(os.path.join(root, "graphics", "pokemon", "lotad", "anim_front.png"),
                     gba_quant=True, crop_box=(0, 64, 64, 128)), "bs_lotad_2.png")
    # 精灵球：开场用 gBallSpriteSheets[BALL_POKE]（graphics/balls/poke.png，16×48 三帧：
    # 闭合 / 张开 / 透明），不是战斗转场用的 battle_transitions/pokeball.png（32×32）。
    save(sprite_rgba(os.path.join(root, "graphics", "balls", "poke.png"), gba_quant=True), "bs_pokeball.png")
    # 开球粒子：gBattleAnimSpriteGfx_Particles（particles.png 8×64，8 帧 8×8）+ CircleImpact 调色板。
    imp_im = Image.open(os.path.join(root, "graphics", "battle_anims", "sprites", "circle_impact.png"))
    imp_pal = np.array(imp_im.getpalette()[:16 * 3], dtype=np.uint8).reshape(16, 3)
    save(sprite_rgba(os.path.join(root, "graphics", "battle_anims", "sprites", "particles.png"), imp_pal, gba_quant=True),
         "bs_ball_particles.png")
    # 主菜单窗口边框：LoadMainMenuWindowFrameTiles(0, ...) 取默认 optionsWindowFrameType=0
    # 的 graphics/text_window/1.png（24×24 九宫格图块 + 自带调色板）。
    save(sprite_rgba(os.path.join(root, "graphics", "text_window", "1.png"), gba_quant=True), "bs_menu_frame.png")

    # ---- 元数据（文本 / 预设名 / 时序 / 调色板）----
    meta = {
        "pal_bg0": b0.tolist(), "pal_bg1": b1.tolist(), "pal_gradient": b2.tolist(),
        "platform_pal_indices": [1, 2, 3, 4, 5, 6, 7, 8],
        # 时序（帧，60fps）
        "wait_birch_frames": 0xD0,          # Task_WaitToShowBirch 初值 0xD8=216，含淡入并行
        "fade_sprite_delay": 10,
        "welcome_hold_frames": 80,
        "platform_fade_delay_1": 20,
        "platform_fade_delay_2": 2,
        "platform_slide_step": 2,
        "platform_slide_target": -60,
        "player_fade_delay": 2,
        "player_slide_step": 4,
        "player_reveal_x": 180,
        "player_reveal_y": 60,
        "player_ready_x": 120,
        "shrink_delay": 64,
        "shrink_frames": 48,                 # AFFINEANIMCMD_FRAME 0x30=48
        "shrink_step": -2,                   # scale -2/128 每帧
        "male_names": ["STU", "MILTON", "TOM", "KENNY", "REID", "JUDE", "JAXSON", "EASTON",
                       "WALKER", "TERU", "JOHNNY", "BRETT", "SETH", "TERRY", "CASEY", "DARREN",
                       "LANDON", "COLLIN", "STANLEY", "QUINCY"],
        "female_names": ["KIMMY", "TIARA", "BELLA", "JAYLA", "ALLIE", "LIANNA", "SARA", "MONICA",
                         "CAMILA", "AUBREE", "RUTHIE", "HAZEL", "NADINE", "TANJA", "YASMIN",
                         "NICOLA", "LILLIE", "TERRA", "LUCY", "HALIE"],
        "texts": {
            "welcome": "Hi! Sorry to keep you waiting!\\pWelcome to the world of POKéMON!\\pMy name is BIRCH.\\pBut everyone calls me the POKéMON\\nPROFESSOR.\\p",
            "this_is_pokemon": "This is what we call a “POKéMON.”\\p",
            "main_speech": "This world is widely inhabited by\\ncreatures known as POKéMON.\\pWe humans live alongside POKéMON,\\nat times as friendly playmates, and\\lat times as cooperative workmates.\\pAnd sometimes, we band together\\nand battle others like us.\\pBut despite our closeness, we don't\\nknow everything about POKéMON.\\pIn fact, there are many, many\\nsecrets surrounding POKéMON.\\pTo unravel POKéMON mysteries,\\nI've been undertaking research.\\lThat's what I do.\\p",
            "and_you_are": "And you are?",
            "boy_or_girl": "Are you a boy?\\nOr are you a girl?",
            "whats_your_name": "All right.\\nWhat's your name?",
            "so_its_player": "So it's {PLAYER}?",
            "youre_player": "Ah, okay!\\pYou're {PLAYER} who's moving to my\\nhometown of LITTLEROOT.\\lI get it now!\\p",
            "are_you_ready": "All right, are you ready?\\pYour very own adventure is about\\nto unfold.\\pTake courage, and leap into the\\nworld of POKéMON where dreams,\\ladventure, and friendships await!\\pWell, I'll be expecting you later.\\nCome see me in my POKéMON LAB.\\p",
        },
    }
    with open(os.path.join(bd, "bs_meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)

    print("  birch_speech:", ", ".join(sorted(fn for fn in os.listdir(bd) if fn.endswith(".png"))))


def export_birch_ui(root, out, src_out):
    """导出小田卷介绍 / 命名画面使用的原版 UI 素材：
      - gba_font.png    : latin_normal 字体图集转 RGBA（16×16 cell，512 glyph，白字透明底）
      - gba_font_widths.json : 512 项字宽表（gFontNormalLatinGlyphWidths）
      - gba_charmap.json     : ASCII/常用字符 → GBA char code 映射
      - ui_border.png   : text_window/1.png 的 9-slice 边框（24×24→3×3，白字透明底）
      - ui_cursor.png / ui_ok.png / ui_back.png / ui_underscore.png : 命名画面光标/按钮
    全部输出到 assets/gba/birch_speech/。
    """
    gfx = os.path.join(root, "graphics")
    bd = os.path.join(out, "birch_speech")
    os.makedirs(bd, exist_ok=True)
    ui_src = os.path.join(src_out, "birch_speech_ui")
    os.makedirs(ui_src, exist_ok=True)

    # ---------- 1. 原版字体 ----------
    font_path = os.path.join(gfx, "fonts", "latin_normal.png")
    fim = Image.open(font_path)
    fidx = np.array(fim)  # (512, 256), 4bpp 索引 0..3
    # 原版 FONT_NORMAL 查找表（text.c sFontInfos）：fgColor=2, bgColor=1, shadowColor=3。
    # 经 sFontHalfRowOffsets 归类：像素 0/3 = 背景(bg)，1 = 前景笔画(fg)，2 = 阴影(shadow)。
    # 之前把 3 当白色字主体是反的——3 是背景，导致整格实心块。这里按原版语义导出：
    #   1 → 白色不透明（主字，绘制时用 modulate 染成深色）
    #   2 → 白色半透明（阴影，在白底上调制后呈浅灰）
    #   0/3 → 透明
    fa = np.zeros((fidx.shape[0], fidx.shape[1], 4), dtype=np.uint8)
    fa[fidx == 1] = (255, 255, 255, 255)
    fa[fidx == 2] = (255, 255, 255, 96)
    Image.fromarray(fa, "RGBA").save(os.path.join(bd, "gba_font.png"))

    # 字宽表（512 项）
    fonts_c = open(os.path.join(root, "src", "fonts.c"), encoding="utf-8").read()
    import re as _re
    m = _re.search(r"gFontNormalLatinGlyphWidths\[\]\s*=\s*\{(.*?)\};", fonts_c, _re.S)
    widths = [int(x) for x in _re.findall(r"\d+", m.group(1))]
    with open(os.path.join(bd, "gba_font_widths.json"), "w") as f:
        json.dump(widths, f)

    # charmap（ASCII 可打印 + 常用 → GBA code）
    charmap_path = os.path.join(root, "charmap.txt")
    cm = {}
    for line in open(charmap_path, encoding="utf-8"):
        line = line.strip()
        mm = _re.match(r"^'(.)'\s*=\s*([0-9A-Fa-f]{2})", line)
        if mm:
            ch, code = mm.group(1), int(mm.group(2), 16)
            cm[ch] = code
    # 补齐 ASCII 字母数字（charmap.txt 用单引号，已覆盖）
    with open(os.path.join(bd, "gba_charmap.json"), "w", encoding="utf-8") as f:
        json.dump(cm, f, ensure_ascii=False)

    # 保存字体源
    shutil.copyfile(font_path, os.path.join(ui_src, "latin_normal.png"))

    # ---------- 2. 对话框边框（原版 message_box.png 真实拼装）----------
    # 原版对话框由 graphics/text_window/message_box.png（7×2 tiles）裁出 9 个 tile 拼成：
    #   tile1+3 = 左上角(16×8)  tile4 = 顶边  tile5+6 = 右上角
    #   tile7 = 左边  tile9 = 白底填充  tile10 = 右边
    #   底部行 = 顶部角/边 tile 垂直翻转（BG_TILE_V_FLIP）
    # 配色取自 message_box.png 内嵌调色板：薄荷绿(0,248,152)/青绿(0,200,184) 圆角边，
    # 内部 (248,248,248) 白。拼成 40×24 的 9-slice 素材：
    #   [16 左角][8 中段][16 右角] × [8 上][8 中][8 下]
    mb_im = Image.open(os.path.join(gfx, "text_window", "message_box.png"))
    mb = np.array(mb_im)
    mb_pal_raw = mb_im.getpalette()[:48]
    # JASC 调色板为 8bit 近似值（如 (248,248,248)/(0,248,152)），GBA 硬件按 5bit 加载：
    #   q = v >> 3，显示值 = (q << 3) | (q >> 2)（白→255，薄荷绿→(0,255,156)，高光→(231,239,231)）。
    mb_pal = []
    for i in range(16):
        raw = mb_pal_raw[i * 3:i * 3 + 3]
        exp = []
        for v in raw:
            q = v >> 3
            exp.append((q << 3) | (q >> 2))
        mb_pal.append(tuple(exp))
    mb_tiles = [mb[(i // 7) * 8:(i // 7) * 8 + 8, (i % 7) * 8:(i % 7) * 8 + 8]
                for i in range(14)]

    def _tile_rgba(t, flip_v=False):
        if flip_v:
            t = t[::-1]
        o = np.zeros((8, 8, 4), dtype=np.uint8)
        for yy in range(8):
            for xx in range(8):
                v = int(t[yy, xx])
                if v == 0:
                    continue
                o[yy, xx, 0:3] = mb_pal[v]
                o[yy, xx, 3] = 255
        return o

    ba = np.zeros((24, 40, 4), dtype=np.uint8)

    def _put_tile(ti, cx, cy, flip_v=False):
        ba[cy * 8:(cy + 1) * 8, cx * 8:(cx + 1) * 8] = _tile_rgba(mb_tiles[ti], flip_v)

    # 素材布局（40×24）：
    #   x: 0..16 左角 | 16..24 中段 | 24..40 右角
    #   y: 0..8 顶边 | 8..16 中段 | 16..24 底边
    _put_tile(1, 0, 0)       # TL 外角
    _put_tile(3, 1, 0)       # TL 内角
    _put_tile(4, 2, 0)       # 顶边
    _put_tile(5, 3, 0)       # TR 内角
    _put_tile(6, 4, 0)       # TR 外角
    _put_tile(7, 0, 1)       # 左边
    _put_tile(9, 1, 1)       # 白底填充
    _put_tile(9, 2, 1)       # 白底填充（中段拉伸格）
    _put_tile(9, 3, 1)
    _put_tile(10, 4, 1)      # 右边
    _put_tile(1, 0, 2, True)  # BL 外角(翻转)
    _put_tile(3, 1, 2, True)
    _put_tile(4, 2, 2, True)
    _put_tile(5, 3, 2, True)
    _put_tile(6, 4, 2, True)
    Image.fromarray(ba, "RGBA").save(os.path.join(bd, "ui_border.png"))
    shutil.copyfile(os.path.join(gfx, "text_window", "message_box.png"),
                    os.path.join(ui_src, "text_window_message_box.png"))

    # ---------- 3. 命名画面光标/按钮 ----------
    def named_rgba(src_name, out_name, use_pal=None):
        p = os.path.join(gfx, "naming_screen", src_name)
        im = Image.open(p)
        idx = np.array(im)
        pal_rgb = np.array((use_pal or im.getpalette())[:48], dtype=np.uint8).reshape(16, 3)
        o = np.zeros((idx.shape[0], idx.shape[1], 4), dtype=np.uint8)
        o[..., :3] = pal_rgb[np.clip(idx, 0, 15)]
        o[..., 3] = np.where(idx != 0, 255, 0)
        Image.fromarray(o, "RGBA").save(os.path.join(bd, out_name))
        shutil.copyfile(p, os.path.join(ui_src, src_name))

    named_rgba("cursor_filled.png", "ui_cursor.png")
    named_rgba("ok_button.png", "ui_ok.png")
    named_rgba("back_button.png", "ui_back.png")
    named_rgba("underscore.png", "ui_underscore.png")

    # ---------- 4. 命名画面静态背景 ----------
    # 原版 DoNamingScreen 是独立场景（CB2），背景是「米黄横条纹纸 + 顶部蓝条 + 银灰框窗口」，
    # 而不是半透明黑幕叠加在博士场景上。按原版 tilemap 布局合成一张 240×160 背景：
    #   - 全屏米黄横条纹（menu.pal 的浅黄/米色）+ 顶部亮蓝条 MOVE/OK/BACK
    #   - WIN_BANNER 标题栏、WIN_TEXT_ENTRY 输入框：白底 + 银灰框（真机取色，非深蓝）
    #   - WIN_KB_PAGE 键盘框：蓝灰底 #7BAAC6 + 浅蓝框
    #   - 右侧 LOWER/BACK/OK 三按钮（由 GDScript 绘制文字，这里画按钮底板）
    #   注意：原版命名画面没有深蓝 #3152CD 窗口框（那是早前错误近似，已修掉）。
    from PIL import ImageDraw
    NB_W, NB_H = 240, 160
    nb = Image.new("RGBA", (NB_W, NB_H), (0, 0, 0, 0))
    nd = ImageDraw.Draw(nb)
    # 米黄横条纹背景（绿宝石 naming screen 标志性的淡黄色横线纸）
    stripe_a = (240, 236, 205, 255)
    stripe_b = (232, 228, 191, 255)
    line_c = (205, 198, 155, 255)
    for y in range(NB_H):
        base = stripe_a if (y // 6) % 2 == 0 else stripe_b
        nd.line([(0, y), (NB_W, y)], fill=base)
    for y in range(0, NB_H, 6):
        nd.line([(0, y), (NB_W, y)], fill=line_c)

    # 原版真机取色（pokeemerald BPEE 命名画面，mgba 抓帧 n210）：
    #   顶部蓝条 #1073E7=(16,115,231)；banner/输入框白底 + 银灰框 (140,140,132)/(198,189,181)；
    #   键盘区蓝灰底 #7BAAC6=(123,173,198) + 浅蓝框 (156,206,231)/(181,222,247)。
    #   注意：原版命名画面没有深蓝 #3152CD 窗口框（那是早前的错误近似）。
    # 顶部 MOVE/OK/BACK 蓝条（真机 y0-8 亮蓝 #1073E7）
    nd.rectangle([0, 0, NB_W - 1, 7], fill=(16, 115, 231, 255))

    def _win_frame(x, y, w, h, fill=(255, 255, 255, 255),
                   edge=(198, 189, 181, 255), edge2=(140, 140, 132, 255)):
        # 原版窗口：外银灰 1px + 内浅灰白 1px + 纯色填充（无深蓝）。
        nd.rectangle([x, y, x + w - 1, y + h - 1], fill=fill, outline=edge, width=1)
        nd.rectangle([x + 1, y + 1, x + w - 2, y + h - 2], outline=edge2, width=1)
        nd.rectangle([x + 3, y + 3, x + w - 4, y + h - 4], fill=fill)

    # WIN_BANNER 顶部标题栏（tilemapLeft=0 top=0 width=30 height=2 → x0 y0 w240 h16）
    # 真机 banner 顶约 y25，避开顶部蓝条。
    _win_frame(6, 4, 228, 22)
    # WIN_TEXT_ENTRY_BOX 输入框（x=56 y=32 w=128 h=26）
    _win_frame(56, 32, 128, 26)
    # WIN_KB_PAGE 键盘框（原版 tilemapLeft=3 top=10 width=19 height=8 → x24 y80 w152 h64）
    # 键盘区蓝灰底 + 浅蓝框（真机取色）；右缘 180 与右侧按钮（186 起）不重叠。
    _win_frame(20, 70, 160, 78, fill=(123, 173, 198, 255),
               edge=(181, 222, 247, 255), edge2=(156, 206, 231, 255))
    # 右侧三按钮底板：LOWER(翻页) / BACK / OK（原版 sprite x=204 y=83/116/140 居中）
    def _btn(x, y, w, h):
        nd.rectangle([x, y, x + w - 1, y + h - 1], fill=(222, 218, 200, 255),
                     outline=(60, 60, 60, 255), width=1)
        nd.line([(x + 2, y + 2), (x + w - 3, y + 2)], fill=(255, 255, 255, 255))
    _btn(184, 76, 46, 20)   # LOWER（页面切换）
    _btn(184, 110, 46, 20)  # BACK
    _btn(184, 136, 46, 20)  # OK
    nb.save(os.path.join(bd, "ns_background.png"))

    # ns_kb_page0/1/2.png（三页键盘+按钮，208×76）不从本脚本生成：
    # 它们由 mGBA 真机抓帧烘焙（tools/mgba_harness，ROM pokeemerald_modern.gba），
    # 逐像素取自原版命名界面的大写/小写/符号三页。合成方式：
    #   - 键盘区 (20,76)-(180,152) 取「光标在按钮行」的纯净帧（字母无选中框）
    #   - 按钮区 (180,76)-(228,152) 取「光标在字母区」的纯净帧（按钮无高亮）
    # 拼成 208×76。已随项目提交，不需要重跑本脚本生成。
    #
    # ns_kb_edge0/1/2.png（三页键盘左边框条，3×76）同样由 mGBA 真机帧烘焙：
    #   - 逐像素取自 pg*_btn_*.ppm 的 (17,76)-(20,152)，即键盘区左侧 x17-19 三层边框。
    #   - ns_background.png 取自蓝页空白帧，x17-19 残留蓝框；小写(棕)/符号(绿)页
    #     若只画 ns_kb_page(从 x20 起) 会露出蓝边。绘制时先画 edge 小图覆盖 x17-19，
    #     再画 ns_kb_page 覆盖 x20-228，边框色即随页正确（蓝/棕/绿）。

    print("  birch_ui: gba_font.png, gba_font_widths.json, gba_charmap.json, ui_border.png, ns_background.png, ns_kb_page0/1/2.png, ns_kb_edge0/1/2.png, ui_cursor/ok/back/underscore.png")


if __name__ == "__main__":
    main()

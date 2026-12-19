#!/usr/bin/env python3
"""导出 pokeemerald 图鉴（POKéDEX / 原版 src/pokedex.c 等）界面素材与数据。

输出到 assets/gba/overworld/pokedex/（素材）与 data/pokedex.json（图鉴数据）：
  - 静态整屏底图 240×160：列表（丰缘/全国/搜索结果）、信息页（3 预置，顶部标签条另出）、
    区域地图、叫声页（3）、尺寸比对页（3）；开始菜单面板 240×96
  - interface.png 各 OAM 帧（按原版调色板 bg_hoenn bank0 还原，索引 0 透明）
  - 区域页 area_glow/area_marker/area_unknown、叫声页 cry_meter/cry_needle
  - 386 个宝可梦脚印图集 footprints.png（32 列，16×16）+ data/pokedex.json 索引
  - data/pokedex.json：图鉴条目（category/height/weight/description/缩放偏移）、
    丰缘→全国顺序、6 种排序表、区域地图分区与布局、各物种分布地图 section
"""
import argparse
import json
import re
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def ascii_pal(path):
    lines = [ln.strip() for ln in Path(path).read_text(encoding="ascii", errors="ignore").splitlines() if ln.strip()]
    n = int(lines[2])
    out = []
    for ln in lines[3:3 + n]:
        p = ln.split()
        if len(p) >= 3:
            out.append((int(p[0]), int(p[1]), int(p[2])))
    return out


def pal_banks(pal, count=None):
    cnt = len(pal) // 16 if count is None else count
    return [pal[i * 16:(i + 1) * 16] for i in range(cnt)]


def render_layer(tiles: Image.Image, raw: bytes, palettes, w_tiles=30, h_tiles=20, transparent_zero=False):
    """渲染 BG 图块地图（u16：bits0-9 tile, bit10 hflip, bit11 vflip, bits12-15 palette bank）。"""
    entries = struct.unpack("<%dH" % (len(raw) // 2), raw)
    src = tiles.load()
    tw = tiles.width // 8
    out = Image.new("RGBA", (w_tiles * 8, h_tiles * 8), (0, 0, 0, 0))
    dst = out.load()
    for ty in range(h_tiles):
        for tx in range(w_tiles):
            idx = ty * 32 + tx  # GBA 32 列图块地图步长
            if idx >= len(entries):
                continue
            e = entries[idx]
            tid = e & 0x3FF
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            bank_id = (e >> 12) & 0xF
            if bank_id >= len(palettes) or palettes[bank_id] is None:
                continue
            bank = palettes[bank_id]
            bx0 = (tid % tw) * 8
            by0 = (tid // tw) * 8
            if by0 + 8 > tiles.height:
                continue
            for py in range(8):
                sy = by0 + (7 - py if vf else py)
                for px in range(8):
                    sx = bx0 + (7 - px if hf else px)
                    ci = src[sx, sy] & 0xF
                    if transparent_zero and ci == 0:
                        continue
                    c = bank[ci] if ci < len(bank) else (0, 0, 0)
                    X, Y = tx * 8 + px, ty * 8 + py
                    dst[X, Y] = (c[0], c[1], c[2], 255)
    return out


def full_bg(pdx: Path, bin_name: str, atlas: Image.Image, palettes, sub=None):
    out = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
    if sub:
        for raw, p in sub:
            lay = render_layer(atlas, raw, palettes)
            out.alpha_composite(lay)
    else:
        raw = (pdx / bin_name).read_bytes()
        out.alpha_composite(render_layer(atlas, raw, palettes))
    return out


def render_tabs(bar_bin: Path, atlas: Image.Image, palettes, selected: int, submenu=False):
    """原版 HighlightScreenSelectBarItem / HighlightSubmenuScreenSelectBarItem：3 行 32 列，4 项各 7 列。"""
    import array
    raw = bytearray(bar_bin.read_bytes())
    entries = list(struct.unpack("<%dH" % (len(raw) // 2), raw))
    for i in range(4):
        row = i * 7 + 1
        new_pal = 0x2000 if ((i == selected) if submenu else (i == selected)) else 0x4000
        for j in range(7):
            for off in (row + j, row + j + 0x20):
                if off < len(entries):
                    entries[off] = (entries[off] % 0x1000) | new_pal
    raw2 = struct.pack("<%dH" % len(entries), *entries)
    return render_layer(atlas, raw2, palettes, 30, 3, transparent_zero=True)


def convert_indices(im: Image.Image, pal, transparent_zero=True):
    px = im.load()
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(im.height):
        for x in range(im.width):
            ci = px[x, y] & 0xF
            if ci == 0 and transparent_zero:
                continue
            if ci < len(pal):
                c = pal[ci]
                dst[x, y] = (c[0], c[1], c[2], 255)
    return out


def crop_tiles_linear(atlas: Image.Image, tile_start: int, tw: int, th: int, pal, transparent_zero=True):
    """按 GBA 连续 tile 序号重组 OAM 帧（每行 tw 个 8×8 tile）。"""
    apx = atlas.load()
    src_cols = atlas.width // 8
    out = Image.new("RGBA", (tw * 8, th * 8), (0, 0, 0, 0))
    dst = out.load()
    for ty in range(th):
        for tx in range(tw):
            t = tile_start + ty * tw + tx
            sx0 = (t % src_cols) * 8
            sy0 = (t // src_cols) * 8
            for py in range(8):
                for px in range(8):
                    ci = apx[sx0 + px, sy0 + py] & 0xF
                    if ci == 0 and transparent_zero:
                        continue
                    if ci < len(pal):
                        c = pal[ci]
                        dst[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    return out


def export_ui(pdx: Path, out: Path, hoenn_banks):
    iface = Image.open(pdx / "interface.png").convert("P")
    pal0 = hoenn_banks[0]
    # OAM 帧：32×16 按钮 / 32×32 球 / 64×32 SEEN·OWN / 32×16 HOENN·NATIONAL / 8×16 数字·光标 / 16×8 箭头 / 8×8 条
    for name, tile, w, h in [
        ("btn_start", 48, 4, 2), ("btn_search", 40, 4, 2),
        ("btn_select", 32, 4, 2), ("btn_menu", 56, 4, 2),
        ("label_seen", 64, 8, 4), ("label_own", 96, 8, 4),
        ("label_hoenn", 160, 4, 2), ("label_national", 168, 4, 2),
        ("ball", 16, 4, 4), ("arrow", 1, 2, 1), ("scrollbar", 3, 1, 1), ("cursor", 4, 1, 2),
    ]:
        crop_tiles_linear(iface, tile, w, h, pal0).save(out / (name + ".png"))
    for d in range(10):
        crop_tiles_linear(iface, 128 + d * 2, 1, 2, pal0).save(out / ("digit_%d.png" % d))
        crop_tiles_linear(iface, 176 + d * 2, 1, 2, pal0).save(out / ("digit_nat_%d.png" % d))
    # 捕获球（window 调色板 0）
    cb = Image.open(pdx / "caught_ball.png").convert("P")
    convert_indices(cb, pal0, True).save(out / "caught_ball.png")


def export_misc(pdx: Path, out: Path):
    # 脚印/标记/未知区域/音量表等自带调色板
    for src_name, out_name, frames, fw, fh in [
        ("area_marker.png", "area_marker.png", 1, 16, 16),
        ("area_unknown.png", "area_unknown_%d.png", 3, 32, 32),
        ("cry_meter.png", "cry_meter.png", 1, 80, 64),
        ("cry_meter_needle.png", "cry_needle.png", 1, 64, 64),
    ]:
        im = Image.open(pdx / src_name)
        if im.mode != "P":
            im = im.convert("P")
        emb = im.getpalette() or []
        epal = [(emb[i * 3], emb[i * 3 + 1], emb[i * 3 + 2], 255) for i in range(min(16, len(emb) // 3))]
        # area_glow / area_marker / unknown 的索引 0 为透明
        for fi in range(frames):
            if frames == 1:
                sub = im
            else:
                sub = im.crop((0, fi * fh, fw, (fi + 1) * fh))
            rgba = Image.new("RGBA", sub.size)
            sp = sub.load()
            dp = rgba.load()
            for y in range(sub.height):
                for x in range(sub.width):
                    ci = sp[x, y]
                    if ci == 0:
                        dp[x, y] = (0, 0, 0, 0)
                    else:
                        c = epal[ci] if ci < len(epal) else (0, 0, 0, 255)
                        dp[x, y] = c
            nm = (out_name % fi) if "%d" in out_name else out_name
            rgba.save(out / nm)
    # area_glow：16 色，48 个 8×8 图块；保留完整图集 + 索引透明
    glow = Image.open(pdx / "area_glow.png")
    if glow.mode != "P":
        glow = glow.convert("P")
    emb = glow.getpalette() or []
    epal = [(emb[i * 3], emb[i * 3 + 1], emb[i * 3 + 2], 255) for i in range(min(16, len(emb) // 3))]
    rgba = Image.new("RGBA", glow.size)
    gp, dp = glow.load(), rgba.load()
    for y in range(glow.height):
        for x in range(glow.width):
            ci = gp[x, y]
            dp[x, y] = (0, 0, 0, 0) if ci == 0 else (epal[ci] if ci < len(epal) else (0, 0, 0, 255))
    rgba.save(out / "area_glow.png")


def parse_pokedex_data(src: Path, out_json: Path):
    # 1) 全国号常量
    dex_h = (src / "include/constants/pokedex.h").read_text(encoding="utf-8", errors="ignore")
    block = re.search(r"enum\s*\{(.*?)\};", dex_h, re.S).group(1)
    names = re.findall(r"\b(NATIONAL_DEX_[A-Z0-9_]+)\b", block)
    nat_by_const = {}
    idx = 0
    for nm in names:
        if nm == "NATIONAL_DEX_NONE":
            nat_by_const[nm] = 0
        else:
            idx += 1
            nat_by_const[nm] = idx
    # 2) 丰缘顺序
    pc = (src / "src/pokemon.c").read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"sHoennToNationalOrder\[NUM_SPECIES - 1\]\s*=\s*\{(.*?)\};", pc, re.S)
    hoenn_order = []
    for sp in re.findall(r"HOENN_TO_NATIONAL\((\w+)\)", m.group(1)):
        hoenn_order.append(sp)
    hoenn_order = hoenn_order[:202]  # HOENN_DEX_COUNT = HOENN_DEX_DEOXYS
    # 3) 排序表（NATIONAL_DEX_*）
    orders_h = (src / "src/data/pokemon/pokedex_orders.h").read_text(encoding="utf-8", errors="ignore")
    def parse_order(name):
        mm = re.search(name + r"\[\]\s*=\s*\{(.*?)\};", orders_h, re.S)
        vals = []
        for c in re.findall(r"NATIONAL_DEX_[A-Z0-9_]+", mm.group(1)):
            if c == "NATIONAL_DEX_NONE":
                continue
            if c in nat_by_const and nat_by_const[c] <= 386:
                vals.append(nat_by_const[c])
        return vals
    orders = {
        "alphabetical": parse_order("gPokedexOrder_Alphabetical"),
        "weight": parse_order("gPokedexOrder_Weight"),
        "height": parse_order("gPokedexOrder_Height"),
    }
    # 4) 条目：category / height / weight / description / scale / offset
    ent_h = (src / "src/data/pokemon/pokedex_entries.h").read_text(encoding="utf-8", errors="ignore")
    desc_h = (src / "src/data/pokemon/pokedex_text.h").read_text(encoding="utf-8", errors="ignore")
    desc_map = {}
    for dm in re.finditer(r"const u8 (\w+PokedexText)\[\]\s*=\s*_\((.*?)\);", desc_h, re.S):
        s = "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', dm.group(2)))
        s = s.replace("\\n", "\n").replace("\\'", "'").replace('\\"', '"')
        desc_map[dm.group(1)] = s
    pokemon = json.loads((ROOT / "data/pokemon.json").read_text())["species"]
    # species names in project are uppercase keys
    by_nat = {}
    for name, info in pokemon.items():
        by_nat[int(info["national_dex"])] = name
    species_out = {}
    entries_re = re.compile(r"\[NATIONAL_DEX_([A-Z0-9_]+)\]\s*=\s*\{(.*?)\n\s*\},", re.S)
    for em in entries_re.finditer(ent_h):
        cn = "NATIONAL_DEX_" + em.group(1)
        if cn not in nat_by_const:
            continue
        nat = nat_by_const[cn]
        body = em.group(2)
        cat = re.search(r'\.categoryName\s*=\s*_\("([^"]*)"\)', body)
        h = re.search(r"\.height\s*=\s*(\d+)", body)
        w = re.search(r"\.weight\s*=\s*(\d+)", body)
        d = re.search(r"\.description\s*=\s*(\w+)", body)
        ps = re.search(r"\.pokemonScale\s*=\s*(\d+)", body)
        po = re.search(r"\.pokemonOffset\s*=\s*(\d+)", body)
        ts = re.search(r"\.trainerScale\s*=\s*(\d+)", body)
        to = re.search(r"\.trainerOffset\s*=\s*(\d+)", body)
        name = by_nat.get(nat)
        if not name:
            continue
        species_out[name] = {
            "national_dex": nat,
            "hoenn_dex": hoenn_order.index(name) + 1 if name in hoenn_order else 0,
            "category": cat.group(1) if cat else pokemon[name]["category"],
            "height_dm": int(h.group(1)) if h else pokemon[name]["height_dm"],
            "weight_hg": int(w.group(1)) if w else pokemon[name]["weight_hg"],
            "description": desc_map.get(d.group(1), pokemon[name].get("pokedex_text", "")) if d else pokemon[name].get("pokedex_text", ""),
            "pokemon_scale": int(ps.group(1)) if ps else 256,
            "pokemon_offset": int(po.group(1)) if po else 0,
            "trainer_scale": int(ts.group(1)) if ts else 256,
            "trainer_offset": int(to.group(1)) if to else 0,
        }
    # 5) 区域地图分区
    secs = json.loads((src / "src/data/region_map/region_map_sections.json").read_text())
    sections = {}
    for s in secs["map_sections"]:
        sections[s["id"]] = {"x": s.get("x", 0), "y": s.get("y", 0), "width": s.get("width", 1), "height": s.get("height", 1), "name": s.get("name", s["id"])}
    # 6) 区域布局 15×28
    lay_h = (src / "src/data/region_map/region_map_layout.h").read_text(encoding="utf-8", errors="ignore")
    lay_body = re.search(r"sRegionMap_MapSectionLayout\[MAP_HEIGHT\]\[MAP_WIDTH\]\s*=\s*\{(.*?)\};", lay_h, re.S).group(1)
    layout = []
    for row in re.findall(r"\{([^{}]*)\}", lay_body):
        ids = re.findall(r"MAPSEC_[A-Z0-9_]+", row)
        if len(ids) >= 28:
            layout.append(ids[:28])
    # 7) 分布：用工程现有遇敌表 + 地图 region_map_section
    wild = json.loads((ROOT / "data/wild_encounters.json").read_text())
    maps_dir = ROOT / "data/maps"
    map_sec = {}
    map_type = {}
    for mf in maps_dir.glob("*.json"):
        try:
            md = json.loads(mf.read_text())
        except Exception:
            continue
        mid = md.get("id", "")
        if mid:
            map_sec[mid] = md.get("region_map_section", "")
            map_type[mid] = md.get("map_type", "")
    areas = {}
    glow_types = {"MAP_TYPE_ROUTE", "MAP_TYPE_OCEAN_ROUTE", "MAP_TYPE_TOWN", "MAP_TYPE_CITY"}
    for mid, wd in wild.get("maps", {}).items():
        sec = map_sec.get(mid, "")
        if not sec or sec == "MAPSEC_NONE":
            continue
        sp_set = set()
        for key in ("land_mons", "water_mons", "fishing_mons", "rock_smash_mons"):
            info = wd.get(key) or {}
            for mon in info.get("mons", []):
                sp_set.add(mon.get("species") or mon.get("name"))
        is_glow = map_type.get(mid, "") in glow_types
        for sp in sp_set:
            if not sp:
                continue
            ent = areas.setdefault(sp, {"areas": [], "special": []})
            key = "areas" if is_glow else "special"
            if sec not in ent[key]:
                ent[key].append(sec)
    # 7.5) 区域高亮图块映射：sAreaGlowTilemapMapping[flags] -> GLOW_TILE_*
    glow_h = (src / "src/data/pokedex_area_glow.h").read_text(encoding="utf-8", errors="ignore")
    enum_body = re.search(r"enum\s*\{(.*?)\};", glow_h, re.S).group(1)
    glow_ids = {}
    gid = 0
    for tok in re.findall(r"\b(GLOW_TILE_[A-Z0-9_]+)\b", enum_body):
        if tok not in glow_ids:
            glow_ids[tok] = gid
            gid += 1
    map_body = re.search(r"sAreaGlowTilemapMapping\[\]\s*=\s*\{(.*?)\};", glow_h, re.S).group(1)
    flags = {"GLOW_EDGE_R": 1, "GLOW_EDGE_L": 2, "GLOW_EDGE_B": 4, "GLOW_EDGE_T": 8,
             "GLOW_CORNER_TL": 16, "GLOW_CORNER_BL": 32, "GLOW_CORNER_TR": 64, "GLOW_CORNER_BR": 128}
    glow_map = [0] * 256
    for em2 in re.finditer(r"\[([^\]]+)\]\s*=\s*(GLOW_TILE_[A-Z0-9_]+)", map_body):
        expr, tile = em2.group(1), em2.group(2)
        fv = 0
        for part in expr.split("|"):
            part = part.strip()
            if part in flags:
                fv |= flags[part]
        if tile in glow_ids:
            glow_map[fv] = glow_ids[tile]
    # 8) 脚印图集（32 列）
    sp_names = sorted(species_out, key=lambda n: species_out[n]["national_dex"])
    atlas = Image.new("RGBA", (32 * 16, 16 * ((len(sp_names) + 31) // 32)), (0, 0, 0, 0))
    for i, name in enumerate(sp_names):
        lower = name.lower()
        fp = src / "graphics/pokemon" / lower / "footprint.png"
        if not fp.exists():
            continue
        fim = Image.open(fp).convert("1")
        pix = fim.load()
        ox, oy = (i % 32) * 16, (i // 32) * 16
        for y in range(16):
            for x in range(16):
                if pix[x, y]:
                    atlas.putpixel((ox + x, oy + y), (98, 98, 98, 255))
        species_out[name]["footprint"] = i
    atlas.save(ROOT / "assets/gba/overworld/pokedex/footprints.png")
    out_json.write_text(json.dumps({
        "hoenn_order": hoenn_order,
        "orders": orders,
        "species": species_out,
        "region_sections": sections,
        "region_layout": layout,
        "areas": areas,
        "footprint_cols": 32,
        "glow_mapping": glow_map,
    }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    return len(species_out), len(layout), len(areas)


def export_pokedex(src: Path, out: Path, data_out: Path):
    pdx = src / "graphics/pokedex"
    out.mkdir(parents=True, exist_ok=True)
    hoenn = ascii_pal(pdx / "bg_hoenn.pal")
    national = ascii_pal(pdx / "bg_national.pal")
    search_bg = ascii_pal(pdx / "search_results_bg.pal")
    banks = {
        "hoenn": pal_banks(hoenn, 6),
        "national": pal_banks(national, 6),
        "search": pal_banks(search_bg, 6),
    }
    menu = Image.open(pdx / "menu.png").convert("P")
    underlay = (pdx / "list_underlay.bin").read_bytes()
    list_raw = (pdx / "list.bin").read_bytes()

    def render_list(pal):
        # GBA 调色板索引 0 透明：underlay(BG3) 在下，list(BG1) 透明处露出 underlay 条纹
        out = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
        out.alpha_composite(render_layer(menu, underlay, pal, transparent_zero=True))
        out.alpha_composite(render_layer(menu, list_raw, pal, transparent_zero=True))
        return out

    render_list(banks["hoenn"]).save(out / "bg_list.png")
    render_list(banks["national"]).save(out / "bg_list_national.png")
    render_list(banks["search"]).save(out / "bg_list_search.png")

    # 开始菜单面板（BG0 32×12，copied at y=160；滑入 0→80）
    sm_main = render_layer(menu, (pdx / "start_menu_main.bin").read_bytes(), banks["hoenn"], 30, 12, transparent_zero=True)
    sm_main.save(out / "start_menu_main.png")
    sm_search = render_layer(menu, (pdx / "start_menu_search_results.bin").read_bytes(), banks["search"], 30, 12, transparent_zero=True)
    sm_search.save(out / "start_menu_search.png")
    render_layer(menu, (pdx / "start_menu_main.bin").read_bytes(), banks["national"], 30, 12, transparent_zero=True).save(out / "start_menu_main_national.png")
    render_layer(menu, (pdx / "start_menu_main.bin").read_bytes(), banks["search"], 30, 12, transparent_zero=True).save(out / "start_menu_main_search.png")

    # 信息页：info_screen.bin 底图 + 主标签条（AREA/CRY/SIZE/CANCEL，4 种选中）
    info_raw = (pdx / "info_screen.bin").read_bytes()
    for key, pd in [("", pdx / "screen_select_bar_main.bin")]:
        base = {
            "hoenn": render_layer(menu, info_raw, banks["hoenn"]),
            "national": render_layer(menu, info_raw, banks["national"]),
            "search": render_layer(menu, info_raw, banks["search"]),
        }
        for k, img in base.items():
            suffix = "" if k == "hoenn" else ("_" + k)
            img.save(out / ("bg_info" + suffix + ".png"))
        for sel in range(4):
            for k in ("hoenn", "national", "search"):
                tabs = render_tabs(pdx / "screen_select_bar_main.bin", menu, banks[k], sel, False)
                suffix = "" if k == "hoenn" else ("_" + k)
                tabs.save(out / ("tabs_info_%d%s.png" % (sel, suffix)))
    # 叫声页 / 尺寸页：cry_screen.bin / size_screen.bin + 子菜单条选中 1 / 2
    cry_meter_img = Image.open(pdx / "cry_meter.png")
    if cry_meter_img.mode != "P":
        cry_meter_img = cry_meter_img.convert("P")
    cm_pal = cry_meter_img.getpalette() or []
    cm_rgba = Image.new("RGBA", cry_meter_img.size, (0, 0, 0, 0))
    for yy in range(cry_meter_img.height):
        for xx in range(cry_meter_img.width):
            ci = cry_meter_img.getpixel((xx, yy))
            if ci == 0:
                continue
            cm_rgba.putpixel((xx, yy), (cm_pal[ci * 3], cm_pal[ci * 3 + 1], cm_pal[ci * 3 + 2], 255))
    cry_strip = Image.open(pdx / "cry_screen_bg.png")
    if cry_strip.mode != "P":
        cry_strip = cry_strip.convert("P")
    cs_pal = cry_strip.getpalette() or []
    cs_rgba = Image.new("RGBA", (8, 8), (0, 0, 0, 255))
    for yy in range(8):
        for xx in range(8):
            ci = cry_strip.getpixel((xx, yy))
            cs_rgba.putpixel((xx, yy), (cs_pal[ci * 3], cs_pal[ci * 3 + 1], cs_pal[ci * 3 + 2], 255))
    cry_wave_bg = Image.new("RGBA", (240, 56), (0, 0, 0, 255))
    for ty in range(7):
        for tx in range(30):
            cry_wave_bg.paste(cs_rgba, (tx * 8, ty * 8))
    for name, binf, sel in [("cry", "cry_screen.bin", 1), ("size", "size_screen.bin", 2)]:
        raw = (pdx / binf).read_bytes()
        for k in ("hoenn", "national", "search"):
            suffix = "" if k == "hoenn" else ("_" + k)
            base = render_layer(menu, raw, banks[k], transparent_zero=True)
            canvas = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
            canvas.alpha_composite(base)
            if name == "cry":
                # WIN_CRY_WAVE (0,12,32×7) 条纹底 + WIN_VU_METER (18,3) cry_meter 80×64
                canvas.paste(cry_wave_bg, (0, 96))
                canvas.alpha_composite(cm_rgba, (144, 24))
            canvas.save(out / ("bg_%s%s.png" % (name, suffix)))
            tabs = render_tabs(pdx / "screen_select_bar_submenu.bin", menu, banks[k], sel, True)
            tabs.save(out / ("tabs_%s%s.png" % (name, suffix)))

    # 区域页：子菜单标签条选中 AREA(0)
    for k in ("hoenn", "national", "search"):
        suffix = "" if k == "hoenn" else ("_" + k)
        render_tabs(pdx / "screen_select_bar_submenu.bin", menu, banks[k], 0, True).save(out / ("tabs_area%s.png" % suffix))

    # 区域地图：region_map.png（8bpp，索引 0 透明，调色板 0x70.. 起 48 色）作为 8×8 图块集
    # + region_map.bin（32×32 图块地图）。原版 BG3 纵偏移 -8px（内容下移 8px），可见源 y=8..168。
    rm_rgba = Image.open(pdx / "region_map.png").convert("RGBA")
    rb = (pdx / "region_map.bin").read_bytes()
    rents = struct.unpack("<%dH" % (len(rb) // 2), rb)
    rw, rh = rm_rgba.size
    rpx = rm_rgba.load()
    rmap_screen = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
    rsp = rmap_screen.load()
    for ty in range(20):
        for tx in range(30):
            idx = ((ty - 1) % 32) * 32 + tx  # VOFS=-8：画面下移 8px，顶部采样上一行（空白水域）
            if idx >= len(rents):
                continue
            e = rents[idx]
            tid = e & 0x3FF
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            sx0 = (tid % (rw // 8)) * 8
            sy0 = (tid // (rw // 8)) * 8
            if sy0 + 8 > rh:
                continue
            for py in range(8):
                for px in range(8):
                    c = rpx[sx0 + (7 - px if hf else px), sy0 + (7 - py if vf else py)]
                    if c[3] == 0:
                        continue
                    rsp[tx * 8 + px, ty * 8 + py] = (c[0], c[1], c[2], 255)
    rmap_screen.save(out / "bg_region.png")

    # 搜索菜单底图：按原版 SetInitialSearchMenuBgHighlights / HighlightSelectedSearchMenuItem
    # 的调色板 bank 语义，预渲染 3 个顶部按钮 × 8 个焦点状态（0=焦点在顶部栏，1..7=NAME..OK）
    sm_im = Image.open(pdx / "search_menu.png").convert("P")
    sm_pal_raw = ascii_pal(pdx / "search_menu.pal")
    sm_pal = pal_banks(sm_pal_raw, 4)
    sm_raw_all = {}
    for k, bn in [("hoenn", "search_menu_hoenn.bin"), ("national", "search_menu_national.bin")]:
        sm_raw_all[k] = (pdx / bn).read_bytes()
    sm_is_nat = {"hoenn": False, "national": True}

    def sm_render(raw: bytes, topbar: int, focus: int):
        entries = list(struct.unpack("<%dH" % (len(raw) // 2), raw))

        def set_rect(x, y, w, flags):
            for yy in (y, y + 1):
                for xx in range(x, x + w):
                    idx = yy * 32 + xx
                    if 0 <= idx < len(entries):
                        entries[idx] = (entries[idx] & 0x0FFF) | ((flags & 3) << 12)

        for i, (tx, ty) in enumerate([(0, 0), (6, 0), (12, 0)]):
            set_rect(tx, ty, 5, 0 if i == topbar else 1)
        # 初始菜单项状态
        init_flag = 1 if topbar == 0 else (3 if topbar == 2 else 0)
        for mi in range(7):
            if topbar == 1 and mi in (4, 5, 6):
                flag = 1
            elif topbar == 1:
                flag = 3
            elif topbar == 2:
                flag = 3
            else:
                flag = 1
            if mi == 0:
                set_rect(0, 2, 5, flag); set_rect(5, 2, 12, flag)
            elif mi == 1:
                set_rect(0, 4, 5, flag); set_rect(5, 4, 12, flag)
            elif mi == 2:
                set_rect(0, 6, 5, flag); set_rect(5, 6, 6, flag)
            elif mi == 3:
                set_rect(0, 6, 5, flag); set_rect(11, 6, 6, flag)
            elif mi == 4:
                set_rect(0, 8, 5, flag); set_rect(5, 8, 12, flag)
            elif mi == 5:
                set_rect(0, 10, 5, flag); set_rect(5, 10, 12, flag)
            elif mi == 6:
                set_rect(0, 12 if sm_is_nat[k] else 10, 5, flag)
        # 当前焦点菜单项（选中 = bank0）
        if focus > 0:
            sel = focus - 1
            if sel == 0:
                set_rect(0, 2, 5, 0); set_rect(5, 2, 12, 0)
            elif sel == 1:
                set_rect(0, 4, 5, 0); set_rect(5, 4, 12, 0)
            elif sel == 2:
                set_rect(0, 6, 5, 0); set_rect(5, 6, 6, 0)
            elif sel == 3:
                set_rect(0, 6, 5, 0); set_rect(11, 6, 6, 0)
            elif sel == 4:
                set_rect(0, 8, 5, 0); set_rect(5, 8, 12, 0)
            elif sel == 5:
                set_rect(0, 10, 5, 0); set_rect(5, 10, 12, 0)
            elif sel == 6:
                set_rect(0, 12 if sm_is_nat[k] else 10, 5, 0)
        raw2 = struct.pack("<%dH" % len(entries), *entries)
        layer = render_layer(sm_im, raw2, sm_pal)
        bg = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
        bg.alpha_composite(layer)
        return bg

    for k in ("hoenn", "national"):
        raw = sm_raw_all[k]
        for tb in range(3):
            for fc in range(8):
                sm_render(raw, tb, fc).save(out / ("search_bg_%s_tb%d_f%d.png" % (k, tb, fc)))
        sm_render(raw, 0, 0).save(out / ("bg_search_menu_%s.png" % k))

    # 搜索参数选项弹窗（原版 DrawOrEraseSearchParameterBox 的 menu.png tile 映射：14×14 tile）
    def sm_tile(tid, hf, vf):
        im = Image.new("RGBA", (8, 8), (0, 0, 0, 255))
        tcols = sm_im.width // 8
        x0 = (tid % tcols) * 8
        y0 = (tid // tcols) * 8
        px = sm_im.load()
        for yy in range(8):
            for xx in range(8):
                ci = px[x0 + (7 - xx if hf else xx), y0 + (7 - yy if vf else yy)] & 0xF
                c = sm_pal[0][ci] if ci < len(sm_pal[0]) else (0, 0, 0)
                im.putpixel((xx, yy), (c[0], c[1], c[2], 255))
        return im

    opt_bg = Image.new("RGBA", (112, 112), (0, 0, 0, 255))
    for ty in range(14):
        for tx in range(14):
            if ty == 0:
                t = sm_tile(0x0B, True, True) if tx == 0 else sm_tile(0x0D, False, True)
            elif ty == 13:
                t = sm_tile(0x0B, True, False) if tx == 0 else sm_tile(0x0D, False, False)
            elif tx == 0:
                t = sm_tile(0x0A, True, False)
            else:
                t = sm_tile(0x02, False, False)
            opt_bg.paste(t, (tx * 8, ty * 8))
    opt_bg.save(out / "search_option_bg.png")
    export_ui(pdx, out, banks["hoenn"])
    export_misc(pdx, out)
    nsp, nlay, narea = parse_pokedex_data(src, data_out)
    return {"species": nsp, "layout_rows": nlay, "area_species": narea}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "assets/gba/overworld/pokedex"))
    ap.add_argument("--data-out", default=str(ROOT / "data/pokedex.json"))
    args = ap.parse_args()
    res = export_pokedex(Path(args.src), Path(args.out), Path(args.data_out))
    print("[pokedex] species {species} / layout rows {layout_rows} / area species {area_species}".format(**res))


if __name__ == "__main__":
    main()

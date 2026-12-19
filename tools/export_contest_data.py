#!/usr/bin/env python3
"""从 pokeemerald 源码导出华丽大赛招式与缎带详情数据。

输出：
  data/contest.json
      - categories: 5 种华丽大赛分类（COOL/BEAUTY/CUTE/SMART/TOUGH）
      - effects: effect id -> {description}（原版 data/text/contest_strings.inc 的两行描述）
      - moves: 招式 key（同 moves.json）-> {category, effect, appeal, jam}
        appeal/jam 为原版 gContestEffects 数值 /10 后的心形个数（0xFF 表示不显示，记为 -1）
  data/ribbons.json
      - order: 原版缎带 ID 0..31 顺序
      - ribbons: key -> {id, name, desc, icon}
        desc 为原版 data/text/ribbon_descriptions.h 两行说明；gift 缎带（25..31）原版
        为活动配信位，无固定说明，这里给出通用纪念缎带说明。

用法：python3 tools/export_contest_data.py --src /tmp/pokeemerald
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

CATEGORY_MAP = {
    "CONTEST_CATEGORY_COOL": "COOL",
    "CONTEST_CATEGORY_BEAUTY": "BEAUTY",
    "CONTEST_CATEGORY_CUTE": "CUTE",
    "CONTEST_CATEGORY_SMART": "SMART",
    "CONTEST_CATEGORY_TOUGH": "TOUGH",
}

RIBBON_KEYS = [
    "CHAMPION_RIBBON",
    "COOL_RIBBON_NORMAL", "COOL_RIBBON_SUPER", "COOL_RIBBON_HYPER", "COOL_RIBBON_MASTER",
    "BEAUTY_RIBBON_NORMAL", "BEAUTY_RIBBON_SUPER", "BEAUTY_RIBBON_HYPER", "BEAUTY_RIBBON_MASTER",
    "CUTE_RIBBON_NORMAL", "CUTE_RIBBON_SUPER", "CUTE_RIBBON_HYPER", "CUTE_RIBBON_MASTER",
    "SMART_RIBBON_NORMAL", "SMART_RIBBON_SUPER", "SMART_RIBBON_HYPER", "SMART_RIBBON_MASTER",
    "TOUGH_RIBBON_NORMAL", "TOUGH_RIBBON_SUPER", "TOUGH_RIBBON_HYPER", "TOUGH_RIBBON_MASTER",
    "WINNING_RIBBON", "VICTORY_RIBBON", "ARTIST_RIBBON", "EFFORT_RIBBON",
    "MARINE_RIBBON", "LAND_RIBBON", "SKY_RIBBON", "COUNTRY_RIBBON",
    "NATIONAL_RIBBON", "EARTH_RIBBON", "WORLD_RIBBON",
]

RIBBON_NAMES = {
    "CHAMPION_RIBBON": "CHAMPION RIBBON",
    "COOL_RIBBON_NORMAL": "COOL RIBBON", "COOL_RIBBON_SUPER": "COOL RIBBON",
    "COOL_RIBBON_HYPER": "COOL RIBBON", "COOL_RIBBON_MASTER": "COOL RIBBON",
    "BEAUTY_RIBBON_NORMAL": "BEAUTY RIBBON", "BEAUTY_RIBBON_SUPER": "BEAUTY RIBBON",
    "BEAUTY_RIBBON_HYPER": "BEAUTY RIBBON", "BEAUTY_RIBBON_MASTER": "BEAUTY RIBBON",
    "CUTE_RIBBON_NORMAL": "CUTE RIBBON", "CUTE_RIBBON_SUPER": "CUTE RIBBON",
    "CUTE_RIBBON_HYPER": "CUTE RIBBON", "CUTE_RIBBON_MASTER": "CUTE RIBBON",
    "SMART_RIBBON_NORMAL": "SMART RIBBON", "SMART_RIBBON_SUPER": "SMART RIBBON",
    "SMART_RIBBON_HYPER": "SMART RIBBON", "SMART_RIBBON_MASTER": "SMART RIBBON",
    "TOUGH_RIBBON_NORMAL": "TOUGH RIBBON", "TOUGH_RIBBON_SUPER": "TOUGH RIBBON",
    "TOUGH_RIBBON_HYPER": "TOUGH RIBBON", "TOUGH_RIBBON_MASTER": "TOUGH RIBBON",
    "WINNING_RIBBON": "WINNING RIBBON", "VICTORY_RIBBON": "VICTORY RIBBON",
    "ARTIST_RIBBON": "ARTIST RIBBON", "EFFORT_RIBBON": "EFFORT RIBBON",
    "MARINE_RIBBON": "MARINE RIBBON", "LAND_RIBBON": "LAND RIBBON",
    "SKY_RIBBON": "SKY RIBBON", "COUNTRY_RIBBON": "COUNTRY RIBBON",
    "NATIONAL_RIBBON": "NATIONAL RIBBON", "EARTH_RIBBON": "EARTH RIBBON",
    "WORLD_RIBBON": "WORLD RIBBON",
}

GIFT_RIBBON_DESC = "A commemorative RIBBON\nfor a loved POKéMON."


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def strip_comments(text: str) -> str:
    return re.sub(r"/\*.*?\*/", "", text, flags=re.S)


def parse_string(label: str, body: str) -> str:
    parts = re.findall(r'"((?:[^"\\]|\\.)*)"', body)
    s = "".join(parts)
    s = s.replace("\\n", "\n").replace("\\p", "\n").replace("$", "")
    s = re.sub(r"\{[^}]*\}", "", s)
    return s.strip("\n")


def parse_defines(path: Path) -> dict:
    out = {}
    for m in re.finditer(r"^#define\s+(\w+)\s+(\d+)\s*$", read(path), re.M):
        out[m.group(1)] = int(m.group(2))
    return out


def parse_effects(src: Path) -> dict:
    header = strip_comments(read(src / "src/data/contest_moves.h"))
    idx = header.find("const struct ContestEffect gContestEffects[]")
    block = header[idx:]
    body = block[block.find("{") + 1: block.find("};")]
    effects = {}
    for m in re.finditer(r"\[(CONTEST_EFFECT_\w+)\]\s*=\s*\n\s*\{(.*?)\n    \},", body, re.S):
        name = m.group(1)
        fields = dict(re.findall(r"\.(\w+)\s*=\s*([^,\n}]+)", m.group(2)))
        effects[name] = {
            "appeal": int(fields.get("appeal", "0"), 0),
            "jam": int(fields.get("jam", "0"), 0),
        }
    return effects


def parse_effect_descriptions(src: Path) -> dict:
    tables = strip_comments(read(src / "src/data/contest_text_tables.h"))
    mapping = {}
    for m in re.finditer(r"\[(CONTEST_EFFECT_\w+)\]\s*=\s*(gText_\w+)", tables):
        mapping[m.group(1)] = m.group(2)
    inc = read(src / "data/text/contest_strings.inc")
    texts = {}
    for m in re.finditer(r"(gText_\w+)::\n((?:\t\.string .*\n)+)", inc):
        texts[m.group(1)] = parse_string(m.group(1), m.group(2))
    out = {}
    for eff, label in mapping.items():
        out[eff] = texts.get(label, "")
    return out


def build_contest(src: Path, moves_keys: set) -> dict:
    constants = parse_defines(src / "include/constants/contest.h")
    effects_raw = parse_effects(src)
    descs = parse_effect_descriptions(src)
    # effect name -> numeric id（优先取 include 常量，缺失则按出现顺序）
    eff_ids = {}
    for i, name in enumerate(effects_raw):
        eff_ids[name] = constants.get(name, i)
    effects = {}
    for name, info in effects_raw.items():
        eid = eff_ids[name]
        effects[str(eid)] = {"name": name, "description": descs.get(name, "")}

    moves_text = strip_comments(read(src / "src/data/contest_moves.h"))
    idx = moves_text.find("const struct ContestMove gContestMoves")
    block = moves_text[idx:]
    body = block[block.find("{") + 1: block.find("};")]
    moves = {}
    for m in re.finditer(r"\[(MOVE_\w+)\]\s*=\s*\n\s*\{(.*?)\n    \},", body, re.S):
        move_const = m.group(1)
        key = move_const[len("MOVE_"):]
        if key == "NONE" or key not in moves_keys:
            continue
        fields = dict(re.findall(r"\.(\w+)\s*=\s*([^,\n}]+)", m.group(2)))
        eff_name = fields.get("effect", "").strip()
        cat_name = fields.get("contestCategory", "").strip()
        if eff_name not in effects_raw or cat_name not in CATEGORY_MAP:
            continue
        eff = effects_raw[eff_name]
        appeal_raw, jam_raw = eff["appeal"], eff["jam"]
        moves[key] = {
            "category": CATEGORY_MAP[cat_name],
            "effect": eff_ids[eff_name],
            "appeal": -1 if appeal_raw == 0xFF else appeal_raw // 10,
            "jam": -1 if jam_raw == 0xFF else jam_raw // 10,
        }
    return {
        "source": "pret/pokeemerald src/data/contest_moves.h + data/text/contest_strings.inc",
        "categories": ["COOL", "BEAUTY", "CUTE", "SMART", "TOUGH"],
        "effects": effects,
        "moves": moves,
    }


def build_ribbons(src: Path) -> dict:
    desc_src = read(src / "src/data/text/ribbon_descriptions.h")
    parts = {}
    for m in re.finditer(r"const u8\s+(gRibbonDescriptionPart\d_\w+)\[\]\s*=\s*_\(\"((?:[^\"\\]|\\.)*)\"\);", desc_src):
        parts[m.group(1)] = m.group(2).replace("\\n", "\n")
    ptr_block = desc_src[desc_src.find("gRibbonDescriptionPointers"):]
    descs = {}
    for m in re.finditer(r"\[(\w+)\]\s*=\s*\{(gRibbonDescriptionPart1_\w+),\s*(gRibbonDescriptionPart2_\w+)\}", ptr_block):
        cname = m.group(1)
        descs[cname] = parts.get(m.group(2), "") + "\n" + parts.get(m.group(3), "")
    # 缎带常量名与 gRibbonDescriptionPointers 中使用的名字一致（contest 等相同）
    ribbons = {}
    for i, key in enumerate(RIBBON_KEYS):
        desc = descs.get(key)
        if desc is None:
            desc = GIFT_RIBBON_DESC
        ribbons[key] = {
            "id": i,
            "name": RIBBON_NAMES[key],
            "desc": desc.strip(),
            "icon": "ribbons/%s.png" % key,
        }
    return {
        "source": "pret/pokeemerald include/constants/pokemon.h + data/text/ribbon_descriptions.h",
        "order": RIBBON_KEYS,
        "ribbons": ribbons,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out-dir", default=str(ROOT / "data"))
    args = ap.parse_args()
    src = Path(args.src)
    out_dir = Path(args.out_dir)
    moves_json = json.loads(read(ROOT / "data/moves.json"))
    moves_keys = set(moves_json.get("moves", {}).keys())
    contest = build_contest(src, moves_keys)
    ribbons = build_ribbons(src)
    (out_dir / "contest.json").write_text(json.dumps(contest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (out_dir / "ribbons.json").write_text(json.dumps(ribbons, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("[contest-data] moves %d / effects %d / ribbons %d" % (len(contest["moves"]), len(contest["effects"]), len(ribbons["ribbons"])))


if __name__ == "__main__":
    main()

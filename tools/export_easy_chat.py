#!/usr/bin/env python3
"""从 pokeemerald 导出 Easy Chat 词表与默认短语，供 Easy Chat 界面使用。

输出：data/easy_chat.json
  - groups: 22 个词组的显示顺序（原版 EC_GROUP_* 编号 0..21），每组含
      symbol / name / words [{id, index, text, enabled}]
    * 普通组文字取自 src/data/easy_chat/easy_chat_group_*.h 的
      gEasyChatWord_* 与 EasyChatWordInfo 表（含 .enabled）；
    * 宝可梦 / 招式组（valueList）文字取自项目 data/names.json，ID 仍按原版
      位布局 (group << 9) | species_or_move_id。
  - defaults: profile / battle_start / battle_won / battle_lost 四条默认短语
    （src/easy_chat.c 的 sDefault*Words）。

用法：python3 tools/export_easy_chat.py --src /tmp/pokeemerald
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(p: Path) -> str:
    return p.read_text(encoding="utf-8", errors="replace")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    args = ap.parse_args()
    src = Path(args.src)

    ec_h = read(src / "include/constants/easy_chat.h")
    mask_bits = int(re.search(r"#define EC_MASK_BITS (\d+)", ec_h).group(1))
    group_ids = {m.group(1): int(m.group(2))
                 for m in re.finditer(r"#define EC_GROUP_(\w+)\s+(\d+)", ec_h)}
    word_ids = {}
    for m in re.finditer(r"#define EC_WORD_(\w+)\s+\(\(EC_GROUP_(\w+) << EC_MASK_BITS\) \| (\d+)\)", ec_h):
        word_ids[m.group(1)] = (group_ids[m.group(2)] << mask_bits) | int(m.group(3))

    strings = read(src / "src/strings.c")
    group_names = {m.group(1): m.group(2) for m in re.finditer(
        r'gEasyChatGroupName_(\w+)\[\] = _\("([^"]*)"\);', strings)}

    groups_h = read(src / "src/data/easy_chat/easy_chat_groups.h")
    group_defs = re.findall(
        r"\[EC_GROUP_(\w+)\]\s*=\s*\{\s*\.wordData\s*=\s*\{\.(valueList|words)\s*=\s*(\w+)\s*\}", groups_h)

    # valueList 组（宝可梦 / 招式）名表来自项目 data/names.json
    names = json.loads((ROOT / "data/names.json").read_text(encoding="utf-8"))
    species_ids = names["species_ids"]
    species_name = {k: v["name"] for k, v in names["species"].items()}
    moves_obj = names["moves"]
    move_ids = {k: int(v["id"]) for k, v in moves_obj.items()}
    move_name = {k: str(v["name"]) for k, v in moves_obj.items()}

    groups = []
    for sym, kind, arr in group_defs:
        gid = group_ids[sym]
        words = []
        if kind == "words":
            # 同一文件里同时有所有组；找该数组定义
            files = list((src / "src/data/easy_chat").glob("*.h"))
            body = None
            for f in files:
                t = read(f)
                mm = re.search(r"const struct EasyChatWordInfo " + re.escape(arr) + r"\[\]\s*=\s*\{", t)
                if mm:
                    # 括号匹配取数组体
                    i = mm.end() - 1
                    depth = 0
                    for j in range(i, len(t)):
                        if t[j] == "{":
                            depth += 1
                        elif t[j] == "}":
                            depth -= 1
                            if depth == 0:
                                body = t[i:j + 1]
                                break
                    texts = {m.group(1): m.group(2) for m in re.finditer(
                        r'(gEasyChatWord_\w+)\[\] = _\("((?:[^"\\]|\\.)*)"\);', t)}
                    entries = re.findall(
                        r"\[EC_INDEX\(EC_WORD_(\w+)\)\]\s*=\s*\{\s*\.text\s*=\s*(\w+),\s*\.alphabeticalOrder\s*=\s*[^,]+,\s*\.enabled\s*=\s*(TRUE|FALSE),?\s*\}",
                        body or "")
                    for wsym, tsym, en in entries:
                        wid = word_ids.get(wsym)
                        if wid is None:
                            raise SystemExit(f"unknown EC_WORD_{wsym}")
                        words.append({
                            "id": wid, "index": wid & ((1 << mask_bits) - 1),
                            "text": texts[tsym].replace("\\n", "\n"),
                            "enabled": en == "TRUE",
                        })
                    break
            if body is None:
                raise SystemExit(f"word info table not found: {arr}")
        else:
            files = list((src / "src/data/easy_chat").glob("*.h"))
            vals = None
            for f in files:
                t = read(f)
                mm = re.search(r"const u16 " + re.escape(arr) + r"\[\]\s*=\s*\{(.*?)\};", t, re.S)
                if mm:
                    vals = re.findall(r"(SPECIES_\w+|MOVE_\w+)", mm.group(1))
                    break
            if vals is None:
                raise SystemExit(f"value list not found: {arr}")
            for v in vals:
                if v.startswith("SPECIES_"):
                    key = v[len("SPECIES_"):]
                    wid = (gid << mask_bits) | int(species_ids[key])
                    text = species_name[key]
                else:
                    key = v[len("MOVE_"):]
                    wid = (gid << mask_bits) | int(move_ids[key])
                    text = move_name[key]
                words.append({
                    "id": wid, "index": wid & ((1 << mask_bits) - 1),
                    "text": text, "enabled": True,
                })
        groups.append({"id": gid, "symbol": sym, "name": group_names.get(sym, sym), "words": words})

    groups.sort(key=lambda g: g["id"])

    ec_c = read(src / "src/easy_chat.c")

    def parse_defaults(name: str) -> list:
        m = re.search(r"static const u16 " + name + r"\[[^\]]*\]\s*=\s*\{(.*?)\};", ec_c, re.S)
        if not m:
            raise SystemExit(f"defaults not found: {name}")
        out = []
        for w in re.findall(r"EC_WORD_(\w+)", m.group(1)):
            out.append(word_ids[w])
        return out

    defaults = {
        "profile": parse_defaults("sDefaultProfileWords"),
        "battle_start": parse_defaults("sDefaultBattleStartWords"),
        "battle_won": parse_defaults("sDefaultBattleWonWords"),
        "battle_lost": parse_defaults("sDefaultBattleLostWords"),
    }

    doc = {
        "source": "pret/pokeemerald src/data/easy_chat/*.h + src/easy_chat.c + src/strings.c",
        "mask_bits": mask_bits,
        "phrase_length": 6,
        "profile_length": 4,
        "groups": groups,
        "defaults": defaults,
    }
    out = ROOT / "data/easy_chat.json"
    out.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    total = sum(len(g["words"]) for g in groups)
    print(f"easy_chat.json: {len(groups)} groups, {total} words, defaults={defaults}")


if __name__ == "__main__":
    main()

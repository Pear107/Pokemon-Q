#!/usr/bin/env python3
"""导出 pokeemerald 原版树果数据 -> data/berries.json（BERRY TAG 树果介绍界面用）。

来源：
  src/berry.c  const struct Berry gBerries[]（name / firmness 1..5 / size / maxYield /
              minYield / description1 / description2 / flavors spicy,dry,sweet,bitter,sour /
              smoothness / stageDuration）
  data/items.json（树果口袋 43 项的 KEY 与道具 id；树果编号 = id - 133 + 1）
输出：
  data/berries.json: {"count": 43, "order": [KEY...],
    "berries": {KEY: {id, key, name, firmness, size, flavors{spicy,dry,sweet,bitter,sour},
                      description1, description2, smoothness, max_yield, min_yield}}}
说明：
  - name 为原版树果短名（CHERI / CHESTO / ...，BERRY TAG 显示 "No.01 CHERI"）。
  - size 为原版 .size 原始值（单位 0.1 cm 级），界面按 PrintBerrySize 的
    inches = 1000 * size / 254 四舍五入到 0.1 英寸显示（20 → 0.8）。
  - firmness 1..5 对应 Very soft / Soft / Hard / Very hard / Super hard。
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FIRMNESS_NAMES = ["", "Very soft", "Soft", "Hard", "Very hard", "Super hard"]
FIRMNESS_CONST = {
    "BERRY_FIRMNESS_VERY_SOFT": 1,
    "BERRY_FIRMNESS_SOFT": 2,
    "BERRY_FIRMNESS_HARD": 3,
    "BERRY_FIRMNESS_VERY_HARD": 4,
    "BERRY_FIRMNESS_SUPER_HARD": 5,
}


def unescape_c_string(s: str) -> str:
    s = s.replace("\\n", "\n").replace("\\p", "\v")
    s = s.replace("\\'", "'").replace('\\"', '"').replace("\\\\", "\\")
    return s


def build_berries(src: Path, root: Path) -> dict:
    berry_c = (src / "src/berry.c").read_text(encoding="utf-8", errors="ignore")
    items_blob = json.loads((root / "data/items.json").read_text(encoding="utf-8"))
    items = items_blob["items"]
    berry_items = sorted(
        [(int(v["id"]), k) for k, v in items.items() if v.get("pocket") == "berries"]
    )
    if len(berry_items) != 43:
        raise SystemExit(f"[berries] items.json 树果数异常: {len(berry_items)}")

    descs = {}
    for m in re.finditer(r'static const u8 sBerryDescriptionPart([12])_(\w+)\[\] = _\("(.*?)"\);', berry_c):
        descs[(m.group(1), m.group(2))] = unescape_c_string(m.group(3))

    m = re.search(r"const struct Berry gBerries\[\] =\s*\{(.*?)\n\};", berry_c, re.S)
    if not m:
        raise SystemExit("[berries] 未找到 gBerries[]")
    block = m.group(1)
    entries = {}
    for em in re.finditer(
        r"\[ITEM_(\w+) - FIRST_BERRY_INDEX\] =\s*\n\s*\{(.*?)\n    \},", block, re.S
    ):
        key = em.group(1)
        body = em.group(2)
        rec = {"key": key}

        def field(name):
            fm = re.search(r"\.%s\s*=\s*([^,]+)," % name, body)
            return fm.group(1).strip() if fm else ""

        rec["name"] = re.search(r'\.name\s*=\s*_\("(.*?)"\)', body).group(1)
        rec["firmness"] = FIRMNESS_CONST.get(field("firmness"), 0)
        rec["size"] = int(field("size") or 0)
        rec["max_yield"] = int(field("maxYield") or 0)
        rec["min_yield"] = int(field("minYield") or 0)
        d1 = field("description1")
        d2 = field("description2")
        rec["description1"] = descs.get(("1", d1.replace("sBerryDescriptionPart1_", "")), "")
        rec["description2"] = descs.get(("2", d2.replace("sBerryDescriptionPart2_", "")), "")
        rec["flavors"] = {
            "spicy": int(field("spicy") or 0) > 0,
            "dry": int(field("dry") or 0) > 0,
            "sweet": int(field("sweet") or 0) > 0,
            "bitter": int(field("bitter") or 0) > 0,
            "sour": int(field("sour") or 0) > 0,
        }
        rec["flavor_values"] = {
            "spicy": int(field("spicy") or 0),
            "dry": int(field("dry") or 0),
            "sweet": int(field("sweet") or 0),
            "bitter": int(field("bitter") or 0),
            "sour": int(field("sour") or 0),
        }
        rec["smoothness"] = int(field("smoothness") or 0)
        rec["stage_duration"] = int(field("stageDuration") or 0)
        entries[key] = rec

    order = []
    out = {}
    for item_id, key in berry_items:
        rec = entries.get(key)
        if rec is None:
            raise SystemExit(f"[berries] 缺少树果条目: {key}")
        rec["id"] = item_id - 133 + 1
        rec["item_id"] = item_id
        rec["firmness_name"] = FIRMNESS_NAMES[rec["firmness"]]
        out[key] = rec
        order.append(key)
    return {"source": "pokeemerald src/berry.c gBerries[] + data/items.json", "count": len(order), "order": order, "berries": out}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    ap.add_argument("--out", default=str(ROOT / "data/berries.json"))
    args = ap.parse_args()
    data = build_berries(Path(args.src), ROOT)
    out = Path(args.out)
    out.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    sample = data["berries"]["CHERI_BERRY"]
    print(
        f"[berries] {data['count']} 条 -> {out.name}；样例 CHERI #{sample['id']} "
        f"firm={sample['firmness_name']} size={sample['size']} flavors={sample['flavors']} "
        f"desc1={sample['description1']!r}"
    )


if __name__ == "__main__":
    main()

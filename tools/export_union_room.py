#!/usr/bin/env python3
"""从 pokeemerald 导出 UNION ROOM 交互文本（含性别分支），供本地 Union Room 界面使用。

原版 src/data/union_room.h 里大量文本按对话对象性别索引：
  sHiDoSomethingTexts[2(again)][2(gender)]、sStartActivityTexts[2(again)][2(gender)][3(activity)]、
  sBattleReactionTexts[2(gender)][4]、sChatReactionTexts[2(gender)][4] 等。
本脚本解析该头文件的字符串与指针数组，输出 data/union_room.json，键保持原数组语义，
性别索引顺序与原版 GENDER_COUNT 一致：0 = MALE、1 = FEMALE。

用法：python3 tools/export_union_room.py --src /tmp/pokeemerald
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

ARRAYS = [
    "sHiDoSomethingTexts",
    "sDoSomethingTexts",
    "sText_WaitOrShowCardTexts",
    "sStartActivityTexts",
    "sBattleDeclinedTexts",
    "sShowTrainerCardDeclinedTexts",
    "sIfYouWantToDoSomethingTexts",
    "sDeclineChatTexts",
    "sChatDeclinedTexts",
    "sBattleReactionTexts",
    "sChatReactionTexts",
    "sTrainerCardReactionTexts",
    "sJoinChatTexts",
]

EXTRA_TEXTS = [
    "sText_TrainerAppearsBusy", "sText_ShowTrainerCard", "sText_BattleChallenge",
    "sText_ChatInvitation", "sText_OfferToTradeMon", "sText_OfferToTradeEgg",
    "sText_ChatDropped", "sText_ChatEnded", "sText_Greetings", "sText_Battle",
    "sText_Chat2", "sText_Exit", "sText_Trade", "sText_ChooseJoinCancel",
    "sText_ChooseTrainer", "sText_BButtonCancel", "sText_PlayerRepliedNo",
    "sText_OtherTrainerUnavailableNow", "sText_TradeWillBeStarted",
    "sText_PlayerContactedYouShareX", "sText_PlayerContactedYouForXAccept",
]


def strip_comments(text: str) -> str:
    out = []
    for line in text.split("\n"):
        in_str = False
        esc = False
        cut = len(line)
        i = 0
        while i < len(line):
            ch = line[i]
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "/" and i + 1 < len(line) and line[i + 1] == "/":
                    cut = i
                    break
            i += 1
        out.append(line[:cut])
    return "\n".join(out)


def gba_text(raw: str) -> str:
    s = raw.replace('\\"', '"').replace("\\\\", "\\")
    s = s.replace("\\n", "\n").replace("\\p", "\n").replace("\\l", "\n")
    return s


def parse_array(body: str):
    """解析 C 初始化器为嵌套 list；标量保留为符号名。"""
    tokens = re.findall(r"\{|\}|[A-Za-z_]\w*|NULL", body)
    pos = 0

    def parse_level():
        nonlocal pos
        items = []
        while pos < len(tokens):
            tk = tokens[pos]
            if tk == "}":
                pos += 1
                return items
            if tk == "{":
                pos += 1
                items.append(parse_level())
            else:
                items.append(tk)
                pos += 1
        return items

    if not tokens:
        return []
    if tokens[0] == "{":
        pos = 1
        return parse_level()
    return tokens


def resolve(node, texts):
    if isinstance(node, list):
        return [resolve(x, texts) for x in node]
    s = str(node)
    if s == "NULL":
        return None
    return texts.get(s, s)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="/tmp/pokeemerald")
    args = ap.parse_args()
    src = Path(args.src)
    raw = (src / "src/data/union_room.h").read_text(encoding="utf-8", errors="replace")
    text = strip_comments(raw)

    texts = {}
    for m in re.finditer(r'static const u8 (\w+)\[\] = _\("((?:[^"\\]|\\.)*)"\);', text):
        texts[m.group(1)] = gba_text(m.group(2))

    out_arrays = {}
    for name in ARRAYS:
        m = re.search(r"const u8 \*const " + re.escape(name) + r"(?:\[[^\]]*\])*\s*=\s*\{", text)
        if not m:
            raise SystemExit(f"array not found: {name}")
        i = m.end() - 1
        depth = 0
        body = None
        for j in range(i, len(text)):
            if text[j] == "{":
                depth += 1
            elif text[j] == "}":
                depth -= 1
                if depth == 0:
                    body = text[i:j + 1]
                    break
        out_arrays[name] = resolve(parse_array(body), texts)

    extra = {}
    for name in EXTRA_TEXTS:
        if name in texts:
            extra[name] = texts[name]
        else:
            extra[name] = ""
    # 以短键名输出（去掉 sText_ 前缀），便于 GDScript 读取
    doc = {
        "source": "pret/pokeemerald src/data/union_room.h",
        "gender_order": ["MALE", "FEMALE"],
        "arrays": {k: out_arrays[k] for k in out_arrays},
        "texts": {k.replace("sText_", ""): v for k, v in extra.items()},
    }
    dst = ROOT / "data/union_room.json"
    dst.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print("union_room.json written:", ", ".join(f"{k}={len(v)}" for k, v in out_arrays.items()))
    print("texts:", ", ".join(k for k, v in extra.items() if v == "") or "(all found)")


if __name__ == "__main__":
    main()

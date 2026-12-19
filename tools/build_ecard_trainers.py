#!/usr/bin/env python3
"""将抓取到的 Pokémon Battle e Emerald 卡片数据（JSON）整理为游戏用 data/ecard_trainers.json。

用法: python3 tools/build_ecard_trainers.py --raw /tmp/ecards_raw.json --out data/ecard_trainers.json
"""
import argparse, json, re

def norm(s):
    return re.sub(r'[^a-z0-9]', '', str(s or '').lower())

def build(raw_path, out_path):
    base = 'data'
    pk = json.load(open(f'{base}/pokemon.json', encoding='utf-8'))['species']
    mv = json.load(open(f'{base}/moves.json', encoding='utf-8'))['moves']
    items = json.load(open(f'{base}/items.json', encoding='utf-8'))['items']
    sp_map = {norm(k): k for k in pk}
    mv_map = {norm(k): k for k in mv}
    it_map = {norm(v.get('name', '')): k for k, v in items.items()}
    it_map[''] = 'NONE'
    it_map['none'] = 'NONE'
    raw = json.load(open(raw_path, encoding='utf-8'))['cards']
    cards = []
    for c in raw:
        card_raw = str(c.get('card', '')).replace('/64', '')
        cid_raw = str(c.get('card_id', ''))
        m = re.search(r'A(\d+)', cid_raw)
        if m:
            num = int(m.group(1))
        else:
            digits = re.sub(r'[^0-9]', '', card_raw)
            num = int(digits) if digits else 0
        mons = []
        for p in c.get('pokemon', []):
            sp = sp_map.get(norm(p.get('species', '')))
            item = it_map.get(norm(p.get('item', '')), 'NONE') if p.get('item') else 'NONE'
            moves = [mv_map.get(norm(m)) for m in p.get('moves', [])]
            moves = [m for m in moves if m]
            mons.append({'species': sp, 'item': item, 'moves': moves, 'gender': str(p.get('gender', 'none'))})
        # 原版：每张卡 6 只，先扫描用后 3 只，后扫描用前 3 只
        first = mons[3:6] if len(mons) >= 6 else mons
        second = mons[0:3] if len(mons) >= 6 else mons
        full_name = str(c.get('name', '')).strip()
        cls = str(c.get('class', '')).strip()
        trainer_name = full_name
        if cls and full_name.lower().startswith(cls.lower()):
            trainer_name = full_name[len(cls):].strip()
        cards.append({
            'card': num,
            'card_no': f'{num:02d}/64',
            'card_id': str(c.get('card_id', f'19-A{num:03d}')),
            'name': full_name,
            'trainer_name': trainer_name.upper(),
            'class': cls.upper().replace(' ', '_').replace('-', '_').replace('.', ''),
            'class_name': cls,
            'difficulty': str(c.get('difficulty', '')).upper(),
            'plan': int(c.get('plan', 0) or 0),
            'pokemon': mons,
            'party_first': first,
            'party_second': second,
        })
    cards.sort(key=lambda x: x['card'])
    doc = {
        'source': 'Pokemon Battle e Emerald (e-Reader cards 01-64), normalized from Bulbapedia card pages',
        'count': len(cards),
        'cards': cards,
    }
    json.dump(doc, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('cards', len(cards), 'first', len(cards[0]['party_first']), 'moves', cards[0]['pokemon'][0])

if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--raw', default='/tmp/ecards_raw.json')
    ap.add_argument('--out', default='data/ecard_trainers.json')
    a = ap.parse_args()
    build(a.raw, a.out)

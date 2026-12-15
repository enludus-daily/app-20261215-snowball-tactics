import json, statistics, random
from solve import *
load = lambda k: json.load(open(f'cand_{k}.json'))
used = set()
def take(pool, n, cond, key=lambda r: r['three_actions']):
    out = []
    for r in sorted(pool, key=key):
        t = tuple(r['rows'])
        if t in used or not cond(r): continue
        used.add(t); out.append(r)
        if len(out) == n: break
    assert len(out) == n, (n, len(out))
    return out
e2, e3, e3n, e3f2 = load('e2'), load('e3'), load('e3n'), load('e3f2')
try: e4f = load('e4f')
except Exception: e4f = []
ff = e3 + e3f2
s1 = take(e2, 1, lambda r: r['passive_win'] and r['look1'] == 0 and r['three_actions'] >= 5)
s2 = take(e2, 4, lambda r: 0.1 <= r['look1'] <= 0.3 and 0.5 <= r['naive'] <= 0.8)
s6 = take(e3n, 5, lambda r: 0.2 <= r['look1'] <= 0.4 and 0.6 <= r['naive'] <= 0.9)
s11 = take(ff + e4f, 12, lambda r: 0.2 <= r['look1'] <= 0.35 and 0.6 <= r['naive'] <= 0.9)
s23 = take(e4f + ff, 8, lambda r: 0.25 <= r['look1'] <= 0.4 and 0.6 <= r['naive'] <= 0.95, key=lambda r: (-r['enemies'], r['three_actions']))
battles = s1 + s2 + s6 + s11 + s23
daily = take(e3n + ff + e2 + e4f, 60, lambda r: 0.1 <= r['look1'] <= 0.6 and 0.5 <= r['naive'] <= 0.95, key=lambda r: r['seed'])
print('battles', len(battles), 'naive', statistics.mean(r['naive'] for r in battles), 'look1', statistics.mean(r['look1'] for r in battles))
print('daily naive', statistics.mean(r['naive'] for r in daily), 'look1', statistics.mean(r['look1'] for r in daily))
json.dump(dict(battles=battles, daily=daily), open('selected.json', 'w'))

def enc(plan):
    return '/'.join(','.join('TPB'[k] + kind[0] + 'URDL'[d] for k, kind, d in seq) for seq in plan)

def swift(r, i):
    rows = ', '.join(f'"{x}"' for x in r['rows'])
    return f'        S([{rows}], "{enc(r["three"])}"),'
lines = ['// scripts/sim/select.py が作る。手で書き換えない。', '// 各戦：盤の 6 行（. 雪 / # 雪の壁 / F 旗 / T 投げる子 / P 押す子 / B 作る子 / E 相手）と、解き手が見つけた星 3 の勝ち筋（手番ごとに / で区切る）。', '',
         'extension Catalog {', '    static let battleData: [(rows: [String], solution: String)] = [']
lines += [swift(r, i) for i, r in enumerate(battles)]
lines += ['    ]', '', '    static let dailyData: [(rows: [String], solution: String)] = [']
lines += [swift(r, i) for i, r in enumerate(daily)]
lines += ['    ]', '}', '', 'private func S(_ rows: [String], _ solution: String) -> (rows: [String], solution: String) { (rows, solution) }', '']
open('StageData.swift', 'w').write('\n'.join(lines))
# Swift のテストで突き合わせる数字（勝ち筋を流したときの星・倒した数）
check = []
for r in battles + daily:
    s = play(Stage(r['rows']).initial(), r['three'])
    check.append(dict(stars=s.stars(), alive=s.alive, ff=s.ff))
print('all three stars', all(c['stars'] == 3 for c in check), 'ff in 11+', all(c['ff'] > 0 for c in check[10:30]))

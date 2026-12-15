"""うれしい・怖いの数字：予告を無視する人・1 手番だけ読む人の負ける割合（30 戦）"""
import json, random, statistics
from solve import *
sel = json.load(open('selected.json'))
for name, group in [('battles', sel['battles']), ('free 1-10', sel['battles'][:10]), ('daily', sel['daily'])]:
    nl = []; ll = []
    for r in group:
        st = Stage(r['rows']); s0 = st.initial()
        nl += [bot_naive(s0, random.Random(1000 + i)).lost for i in range(40)]
        ll += [bot_look1(s0, random.Random(2000 + i)).lost for i in range(40)]
    print(name, 'naive', round(statistics.mean(nl), 3), 'look1', round(statistics.mean(ll), 3))
r = sel['battles'][0]; s = Stage(r['rows']).initial()
for _ in range(TURNS): s, _ = s.end_turn()
print('battle 1 passive', 'win' if s.won else 'lost', 'stars', s.stars())

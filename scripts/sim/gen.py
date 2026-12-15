import random, sys, json, time
from multiprocessing import Pool
from solve import *


def make(rng, enemies, walls):
    g = [['.'] * N for _ in range(N)]
    fx, fy = rng.randint(1, 4), rng.randint(2, 4)
    g[fy][fx] = 'F'
    cells = [(x, y) for y in range(N) for x in range(N)]
    near = [c for c in cells if 1 <= abs(c[0] - fx) + abs(c[1] - fy) <= 2]
    far = [c for c in cells if abs(c[0] - fx) + abs(c[1] - fy) >= 3]
    for ch in 'TPB':
        c = rng.choice([c for c in near if g[c[1]][c[0]] == '.'])
        g[c[1]][c[0]] = ch
    for _ in range(enemies):
        free = [c for c in far if g[c[1]][c[0]] == '.']
        c = rng.choice(free)
        g[c[1]][c[0]] = 'E'
    for _ in range(walls):
        free = [c for c in cells if g[c[1]][c[0]] == '.']
        c = rng.choice(free)
        g[c[1]][c[0]] = '#'
    return [''.join(r) for r in g]


def evaluate(args):
    seed, enemies, walls, need_ff = args
    rng = random.Random(seed)
    rows = make(rng, enemies, walls)
    st = Stage(rows)
    s = st.initial()
    # 最初から旗が狙われすぎる形・何もしなくても勝てる形を外す
    passive = s
    for _ in range(TURNS):
        passive, _ = passive.end_turn()
        if passive.lost: break
    win = solve(s, 'win', 20000)
    if not win or win == 'timeout': return None
    three = solve(s, 'three', 60000)
    if not three or three == 'timeout': return None
    noff = None
    if need_ff:
        noff = solve(s, 'three_noff', 60000)
        if noff is not None: return None  # 当て合いなしで 3 つ星が取れる / 確かめきれない
    nl, ll = rates(st, 20)
    return dict(seed=seed, rows=rows, enemies=enemies, passive_win=passive.won, naive=nl, look1=ll,
                win=win, three=three, three_actions=sum(map(len, three)))


if __name__ == '__main__':
    kind = sys.argv[1]; count = int(sys.argv[2]); base = int(sys.argv[3])
    enemies = int(sys.argv[4]); walls = int(sys.argv[5]); need_ff = sys.argv[6] == '1'
    out = []
    t = time.time()
    with Pool(4) as p:
        for r in p.imap_unordered(evaluate, [(base + i, enemies, walls, need_ff) for i in range(count)], chunksize=4):
            if r: out.append(r)
    json.dump(out, open(f'cand_{kind}.json', 'w'))
    print(kind, len(out), 'of', count, round(time.time() - t, 1), 's')
    import statistics
    if out:
        print('naive', statistics.mean(r['naive'] for r in out), 'look1', statistics.mean(r['look1'] for r in out),
              'passive', sum(r['passive_win'] for r in out))

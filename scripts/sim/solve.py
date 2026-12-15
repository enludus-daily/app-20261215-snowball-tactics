import random, time
from rules import *


def h(n):
    # 並べる順：倒した数が多い・壁が多い
    return (n.alive, -len(n.walls))


def solve(s, goal='win', budget=200000):
    """goal: win / nohit / three / three_noff。手の並び（手番ごとの手のタプル）を返す。見つからなければ None"""
    failed = set()
    nodes = [0]

    def ok(n):
        if n.lost: return False
        if goal != 'win' and n.hit: return False
        if goal == 'three_noff' and n.ff: return False
        return True

    def rec(cur):
        if cur.turn > TURNS:
            if goal in ('three', 'three_noff') and cur.alive: return None
            return []
        nodes[0] += 1
        if nodes[0] > budget: raise TimeoutError
        k = cur.key()
        if k in failed: return None
        outs = [v for v in turn_outcomes(cur).values() if ok(v[0])]
        if goal in ('three', 'three_noff'):
            # 残りの手番で倒しきれない形を切る（1 手番に倒せるのは多くても相手の数）
            pass
        outs.sort(key=lambda v: (h(v[0]), len(v[1])))
        for n, seq in outs:
            r = rec(n)
            if r is not None: return [seq] + r
        failed.add(k)
        return None

    try:
        return rec(s)
    except TimeoutError:
        return 'timeout'


def play(s, plan):
    for seq in plan:
        for a in seq:
            s = s.apply(a)
            assert s is not None
        s, _ = s.end_turn()
    return s


def bot_naive(s, rng):
    """予告を見ずに、近い相手に投げるだけ。ほかの子は気ままに動く"""
    while s.turn <= TURNS and not s.lost:
        for k in rng.sample(range(3), 3):
            if not s.can_act(k): continue
            acts = [a for a in s.actions() if a[0] == k]
            if not acts: continue
            if k == 0:
                throws = [a for a in acts if a[1] == 'skill']
                if throws:
                    s = s.apply(rng.choice(throws)); continue
            if rng.random() < 0.3: continue
            s = s.apply(rng.choice(acts))
        s, _ = s.end_turn()
    return s


def bot_look1(s, rng):
    """この手番に旗へ当たらない手だけを選ぶ（先は読まない）"""
    while s.turn <= TURNS and not s.lost:
        outs = list(turn_outcomes(s).values())
        safe = [v for v in outs if not v[0].lost]
        pick = rng.choice(safe if safe else outs)
        s = pick[0]
    return s


def rates(st, seeds=20):
    s0 = st.initial()
    nl = sum(bot_naive(s0, random.Random(i)).lost for i in range(seeds)) / seeds
    ll = sum(bot_look1(s0, random.Random(i)).lost for i in range(seeds)) / seeds
    return nl, ll

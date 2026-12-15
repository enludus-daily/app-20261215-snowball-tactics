"""ゆきがっせん作戦の決まり（Swift の Rules.swift と同じ式。テストで突き合わせる）"""
N = 6
TURNS = 5
DIRS = [(0, -1), (1, 0), (0, 1), (-1, 0)]  # 0 上 1 右 2 下 3 左
KIDS = 3  # 0 投げる子 1 押す子 2 作る子


def inb(x, y):
    return 0 <= x < N and 0 <= y < N


def sign(v):
    return (v > 0) - (v < 0)


class Stage:
    def __init__(self, rows):
        self.rows = rows
        self.walls = set()
        self.kids = [None] * 3
        self.enemies = []
        self.flag = None
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                if ch == '#': self.walls.add((x, y))
                elif ch == 'F': self.flag = (x, y)
                elif ch in 'TPB': self.kids['TPB'.index(ch)] = (x, y)
                elif ch == 'E': self.enemies.append((x, y))

    def initial(self):
        s = State(self, 1, tuple(self.kids), 0, 0, tuple((x, y, 0) for x, y in self.enemies),
                  frozenset(self.walls), False, 0, False)
        return s.enemy_plan(first=True)


class State:
    __slots__ = ('st', 'turn', 'kids', 'rest', 'acted', 'enemies', 'walls', 'hit', 'ff', 'lost')

    def __init__(self, st, turn, kids, rest, acted, enemies, walls, hit, ff, lost):
        self.st = st; self.turn = turn; self.kids = kids; self.rest = rest; self.acted = acted
        self.enemies = enemies; self.walls = walls; self.hit = hit; self.ff = ff; self.lost = lost

    def key(self):
        return (self.turn, self.kids, self.rest, self.acted, self.enemies, self.walls, self.hit, self.ff, self.lost)

    def copy(self, **kw):
        d = {k: getattr(self, k) for k in State.__slots__}
        d.update(kw)
        return State(**d)

    @property
    def won(self):
        return not self.lost and self.turn > TURNS

    @property
    def alive(self):
        return sum(1 for e in self.enemies if e is not None)

    def stars(self):
        if not self.won: return 0
        return 1 + (0 if self.hit else 1) + (1 if self.alive == 0 else 0)

    # --- 何があるか
    def what(self, x, y, enemies=None, walls=None, kids=None):
        enemies = self.enemies if enemies is None else enemies
        walls = self.walls if walls is None else walls
        kids = self.kids if kids is None else kids
        if (x, y) in walls: return ('wall', None)
        if (x, y) == self.st.flag: return ('flag', None)
        for i, k in enumerate(kids):
            if k == (x, y): return ('kid', i)
        for i, e in enumerate(enemies):
            if e is not None and e[0] == x and e[1] == y: return ('enemy', i)
        return None

    # --- 相手の段取り（手番の始め）：旗と同じ列・行に回りこみ、旗へ向く
    def enemy_plan(self, first=False):
        fx, fy = self.st.flag
        es = list(self.enemies)
        for i, e in enumerate(es):
            if e is None: continue
            x, y, _ = e
            dx, dy = fx - x, fy - y
            if dx != 0 and dy != 0 and not first:
                steps = [(sign(dx), 0), (0, sign(dy))] if abs(dx) <= abs(dy) else [(0, sign(dy)), (sign(dx), 0)]
                for sx, sy in steps:
                    nx, ny = x + sx, y + sy
                    if inb(nx, ny) and self.what(nx, ny, enemies=es) is None:
                        x, y = nx, ny
                        break
                dx, dy = fx - x, fy - y
            if dx == 0:
                face = 2 if dy > 0 else 0
            elif dy == 0:
                face = 1 if dx > 0 else 3
            elif abs(dx) >= abs(dy):
                face = 1 if dx > 0 else 3
            else:
                face = 2 if dy > 0 else 0
            es[i] = (x, y, face)
        return self.copy(enemies=tuple(es))

    # --- 予告：相手 i の雪玉がどこに当たるか（(x,y,何) か、外へ抜けるなら (x,y,None)）
    def throw_target(self, i):
        e = self.enemies[i]
        x, y, f = e
        dx, dy = DIRS[f]
        while True:
            x += dx; y += dy
            if not inb(x, y): return (x - dx, y - dy, None)
            w = self.what(x, y)
            if w is not None: return (x, y, w)

    # --- 自分の手
    def can_act(self, k):
        return not (self.rest >> k) & 1 and not (self.acted >> k) & 1 and not self.lost and self.turn <= TURNS

    def actions(self):
        out = []
        for k in range(KIDS):
            if not self.can_act(k): continue
            for d in range(4):
                for kind in ('move', 'skill'):
                    a = (k, kind, d)
                    if self.apply(a) is not None: out.append(a)
        return out

    def apply(self, a):
        """手を打った後の状態。打てない手なら None"""
        k, kind, d = a
        if not self.can_act(k): return None
        kx, ky = self.kids[k]
        dx, dy = DIRS[d]
        kids = list(self.kids); es = list(self.enemies); walls = set(self.walls)
        acted = self.acted | (1 << k)
        if kind == 'move':
            nx, ny = kx + dx, ky + dy
            if not inb(nx, ny) or self.what(nx, ny) is not None: return None
            kids[k] = (nx, ny)
            return self.copy(kids=tuple(kids), acted=acted)
        if k == 0:  # 投げる：はじめに当たった相手を 1 マス押し出す（外なら退場）
            x, y = kx, ky
            while True:
                x += dx; y += dy
                if not inb(x, y): return None
                w = self.what(x, y)
                if w is None: continue
                if w[0] != 'enemy': return None
                i = w[1]
                nx, ny = x + dx, y + dy
                if not inb(nx, ny):
                    es[i] = None
                elif self.what(nx, ny) is None:
                    es[i] = (nx, ny, es[i][2])
                else:
                    return None
                return self.copy(enemies=tuple(es), acted=acted)
        if k == 1:  # 押す：となりの相手を 1 マス、壁なら転がす
            cx, cy = kx + dx, ky + dy
            if not inb(cx, cy): return None
            w = self.what(cx, cy)
            if w is None or w[0] in ('flag', 'kid'): return None
            if w[0] == 'enemy':
                i = w[1]
                nx, ny = cx + dx, cy + dy
                if not inb(nx, ny):
                    es[i] = None
                elif self.what(nx, ny) is None:
                    es[i] = (nx, ny, es[i][2])
                else:
                    return None
                return self.copy(enemies=tuple(es), acted=acted)
            # 壁を転がす：相手を倒しながら進み、壁・旗・子の手前で止まる。外へ出たら消える
            walls.discard((cx, cy))
            x, y = cx, cy
            moved = False
            while True:
                nx, ny = x + dx, y + dy
                if not inb(nx, ny):
                    x, y = None, None
                    moved = True
                    break
                w2 = self.what(nx, ny, enemies=es, walls=walls)
                if w2 is None:
                    x, y = nx, ny; moved = True; continue
                if w2[0] == 'enemy':
                    es[w2[1]] = None
                    x, y = nx, ny; moved = True; continue
                break
            if not moved: return None
            if x is not None: walls.add((x, y))
            return self.copy(enemies=tuple(es), walls=frozenset(walls), acted=acted)
        # 作る：となりの空きに雪の壁
        cx, cy = kx + dx, ky + dy
        if not inb(cx, cy) or self.what(cx, cy) is not None: return None
        walls.add((cx, cy))
        return self.copy(walls=frozenset(walls), acted=acted)

    def end_turn(self):
        """相手が予告どおりに投げ、次の手番へ。(次の状態, できごとの一覧)"""
        s = self
        events = []
        rest = 0
        hit = self.hit
        ff = self.ff
        lost = False
        es = list(self.enemies); walls = set(self.walls)
        for i in range(len(es)):
            if es[i] is None: continue
            tmp = self.copy(enemies=tuple(es), walls=frozenset(walls))
            x, y, w = tmp.throw_target(i)
            if w is None:
                events.append(('miss', i, x, y)); continue
            if w[0] == 'wall':
                walls.discard((x, y)); events.append(('wall', i, x, y))
            elif w[0] == 'kid':
                rest |= 1 << w[1]; hit = True; events.append(('kid', i, x, y, w[1]))
            elif w[0] == 'enemy':
                es[w[1]] = None; ff += 1; events.append(('enemy', i, x, y, w[1]))
            elif w[0] == 'flag':
                lost = True; events.append(('flag', i, x, y))
        n = self.copy(turn=self.turn + 1, rest=rest, acted=0, enemies=tuple(es), walls=frozenset(walls),
                      hit=hit, ff=ff, lost=lost)
        if not lost and n.turn <= TURNS:
            n = n.enemy_plan()
        return n, events


def turn_outcomes(s):
    """1 手番の打ち方をすべて試し、手番の終わりの状態（重なりを除く）→ その手の並び"""
    seen = {}
    stack = [(s, ())]
    visited = set()
    while stack:
        cur, seq = stack.pop()
        kk = cur.key()
        if kk in visited: continue
        visited.add(kk)
        n, _ = cur.end_turn()
        nk = n.key()
        if nk not in seen or len(seq) < len(seen[nk][1]):
            seen[nk] = (n, seq)
        for a in cur.actions():
            stack.append((cur.apply(a), seq + (a,)))
    return seen

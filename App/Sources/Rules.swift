import Foundation

// ゆきがっせん作戦の決まり。scripts/sim/rules.py と同じ式（テストで、Python の解き手が見つけた勝ち筋を流して突き合わせる）。
// 盤は 6×6。こちらの 3 人（投げる子・押す子・作る子）は 1 手番に 1 回ずつ動くか技を使う。
// 「手番を終える」と、相手が予告どおり（向いている方へまっすぐ）投げる。5 手番、旗に当たらなければ勝ち。

struct Cell: Hashable, Codable, Sendable {
    var x: Int
    var y: Int

    func moved(_ d: Dir, by n: Int = 1) -> Cell { Cell(x: x + d.dx * n, y: y + d.dy * n) }
    var inBounds: Bool { x >= 0 && x < Rules.size && y >= 0 && y < Rules.size }
}

enum Dir: Int, CaseIterable, Codable, Sendable {
    case up = 0, right, down, left

    var dx: Int { [0, 1, 0, -1][rawValue] }
    var dy: Int { [-1, 0, 1, 0][rawValue] }
}

enum Kid: Int, CaseIterable, Codable, Sendable {
    /// 投げる子：まっすぐ投げて、はじめに当たった相手を 1 マス押し出す
    case thrower = 0
    /// 押す子：となりの相手を 1 マス押す。雪の壁を押すと雪玉になって転がり、通り道の相手を全部倒す
    case pusher
    /// 作る子：となりの空きに雪の壁を作る
    case builder
}

enum ActionKind: Int, Codable, Sendable {
    case move = 0, skill
}

struct Action: Hashable, Codable, Sendable {
    let kid: Kid
    let kind: ActionKind
    let dir: Dir
}

struct Enemy: Hashable, Codable, Sendable {
    var cell: Cell
    var face: Dir
}

enum Rules {
    static let size = 6
    static let turns = 5
}

/// 盤のマスに何があるか
enum Occupant: Equatable, Sendable {
    case wall, flag
    case kid(Kid)
    case enemy(Int)
}

/// 相手が投げたときのできごと
enum ThrowResult: Equatable, Sendable {
    /// 何にも当たらず外へ（最後のマス）
    case miss
    case wall
    case kid(Kid)
    case enemy(Int)
    case flag
}

struct ThrowEvent: Equatable, Sendable {
    let enemy: Int
    let from: Cell
    let to: Cell
    let result: ThrowResult
}

struct Stage: Sendable, Identifiable {
    let id: Int
    let rows: [String]
    let walls: Set<Cell>
    let kids: [Cell]
    let enemies: [Cell]
    let flag: Cell
    /// 解き手が見つけた勝ち筋（手番ごとの手）。星 3 の手本
    let solution: [[Action]]
    var isDaily = false

    init(id: Int, rows: [String], solution: [[Action]] = [], isDaily: Bool = false) {
        self.id = id
        self.rows = rows
        self.solution = solution
        self.isDaily = isDaily
        var walls = Set<Cell>()
        var kids = [Cell](repeating: Cell(x: 0, y: 0), count: 3)
        var enemies: [Cell] = []
        var flag = Cell(x: 0, y: 0)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() {
                let c = Cell(x: x, y: y)
                switch ch {
                case "#": walls.insert(c)
                case "F": flag = c
                case "T": kids[0] = c
                case "P": kids[1] = c
                case "B": kids[2] = c
                case "E": enemies.append(c)
                default: break
                }
            }
        }
        self.walls = walls
        self.kids = kids
        self.enemies = enemies
        self.flag = flag
    }

    func initial() -> BattleState {
        let s = BattleState(flag: flag, turn: 1, kids: kids, rest: [], acted: [],
                            enemies: enemies.map { Enemy(cell: $0, face: .up) }, walls: walls,
                            kidHit: false, friendlyFire: 0, lost: false)
        return s.planned(first: true)
    }
}

struct BattleState: Hashable, Sendable {
    let flag: Cell
    var turn: Int
    var kids: [Cell]
    /// 当たって、この手番は休む子
    var rest: Set<Kid>
    /// この手番にもう動いた子
    var acted: Set<Kid>
    /// 倒れた相手は nil（順番の番号を保つ）
    var enemies: [Enemy?]
    var walls: Set<Cell>
    var kidHit: Bool
    var friendlyFire: Int
    var lost: Bool

    var won: Bool { !lost && turn > Rules.turns }
    var finished: Bool { lost || turn > Rules.turns }
    var aliveCount: Int { enemies.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }

    /// 星：旗が無傷（勝ち）・だれも当たらない・相手を全員倒す
    var stars: Int {
        guard won else { return 0 }
        return 1 + (kidHit ? 0 : 1) + (aliveCount == 0 ? 1 : 0)
    }

    func occupant(_ c: Cell) -> Occupant? {
        if walls.contains(c) { return .wall }
        if c == flag { return .flag }
        for (i, k) in kids.enumerated() where k == c { return .kid(Kid(rawValue: i)!) }
        for (i, e) in enemies.enumerated() where e?.cell == c { return .enemy(i) }
        return nil
    }

    // MARK: 相手の段取り（手番の始め）：旗と同じ列・行に回りこみ、旗の方を向く

    func planned(first: Bool = false) -> BattleState {
        var s = self
        for i in s.enemies.indices {
            guard var e = s.enemies[i] else { continue }
            var dx = flag.x - e.cell.x, dy = flag.y - e.cell.y
            if dx != 0 && dy != 0 && !first {
                let sx = Cell(x: e.cell.x + dx.signum(), y: e.cell.y)
                let sy = Cell(x: e.cell.x, y: e.cell.y + dy.signum())
                let steps = abs(dx) <= abs(dy) ? [sx, sy] : [sy, sx]
                for n in steps where n.inBounds && s.occupant(n) == nil {
                    e.cell = n
                    break
                }
                dx = flag.x - e.cell.x
                dy = flag.y - e.cell.y
            }
            if dx == 0 {
                e.face = dy > 0 ? .down : .up
            } else if dy == 0 {
                e.face = dx > 0 ? .right : .left
            } else if abs(dx) >= abs(dy) {
                e.face = dx > 0 ? .right : .left
            } else {
                e.face = dy > 0 ? .down : .up
            }
            s.enemies[i] = e
        }
        return s
    }

    /// 予告：相手 i の雪玉が届くマスと、当たる物
    func throwTarget(_ i: Int) -> (Cell, ThrowResult)? {
        guard let e = enemies[i] else { return nil }
        var c = e.cell
        while true {
            let n = c.moved(e.face)
            if !n.inBounds { return (c, .miss) }
            c = n
            if let o = occupant(c) {
                switch o {
                case .wall: return (c, .wall)
                case .flag: return (c, .flag)
                case .kid(let k): return (c, .kid(k))
                case .enemy(let j): return (c, .enemy(j))
                }
            }
        }
    }

    // MARK: こちらの手

    func canAct(_ k: Kid) -> Bool {
        !rest.contains(k) && !acted.contains(k) && !finished
    }

    func actions() -> [Action] {
        var out: [Action] = []
        for k in Kid.allCases where canAct(k) {
            for d in Dir.allCases {
                for kind in [ActionKind.move, .skill] {
                    let a = Action(kid: k, kind: kind, dir: d)
                    if applying(a) != nil { out.append(a) }
                }
            }
        }
        return out
    }

    /// 手を打ったあとの状態。打てない手なら nil
    func applying(_ a: Action) -> BattleState? {
        guard canAct(a.kid) else { return nil }
        var s = self
        s.acted.insert(a.kid)
        let k = kids[a.kid.rawValue]
        let d = a.dir
        if a.kind == .move {
            let n = k.moved(d)
            guard n.inBounds, occupant(n) == nil else { return nil }
            s.kids[a.kid.rawValue] = n
            return s
        }
        switch a.kid {
        case .thrower:
            var c = k
            while true {
                c = c.moved(d)
                guard c.inBounds else { return nil }
                guard let o = occupant(c) else { continue }
                guard case .enemy(let i) = o else { return nil }
                return s.knocked(i, from: c, dir: d)
            }
        case .pusher:
            let c = k.moved(d)
            guard c.inBounds, let o = occupant(c) else { return nil }
            switch o {
            case .flag, .kid: return nil
            case .enemy(let i): return s.knocked(i, from: c, dir: d)
            case .wall:
                // 壁を転がす：相手を倒しながら進み、壁・旗・子の手前で止まる。外へ出たら消える
                s.walls.remove(c)
                var at: Cell? = c
                var moved = false
                while let cur = at {
                    let n = cur.moved(d)
                    if !n.inBounds { at = nil; moved = true; break }
                    if let o2 = s.occupant(n) {
                        if case .enemy(let j) = o2 {
                            s.enemies[j] = nil
                            at = n; moved = true; continue
                        }
                        break
                    }
                    at = n; moved = true
                }
                guard moved else { return nil }
                if let at { s.walls.insert(at) }
                return s
            }
        case .builder:
            let c = k.moved(d)
            guard c.inBounds, occupant(c) == nil else { return nil }
            s.walls.insert(c)
            return s
        }
    }

    /// 相手 i を 1 マス押し出す（外なら退場、ふさがっていれば打てない）
    private func knocked(_ i: Int, from c: Cell, dir d: Dir) -> BattleState? {
        var s = self
        let n = c.moved(d)
        if !n.inBounds {
            s.enemies[i] = nil
        } else if occupant(n) == nil {
            s.enemies[i]?.cell = n
        } else {
            return nil
        }
        return s
    }

    /// 相手が順に予告どおり投げて、次の手番へ
    func endingTurn() -> (BattleState, [ThrowEvent]) {
        var s = self
        var events: [ThrowEvent] = []
        var rest = Set<Kid>()
        for i in s.enemies.indices {
            guard let e = s.enemies[i], let target = s.throwTarget(i) else { continue }
            let (to, result) = target
            events.append(ThrowEvent(enemy: i, from: e.cell, to: to, result: result))
            switch result {
            case .miss: break
            case .wall: s.walls.remove(to)
            case .kid(let k): rest.insert(k); s.kidHit = true
            case .enemy(let j): s.enemies[j] = nil; s.friendlyFire += 1
            case .flag: s.lost = true
            }
        }
        s.turn += 1
        s.rest = rest
        s.acted = []
        if !s.lost && s.turn <= Rules.turns {
            s = s.planned()
        }
        return (s, events)
    }

    /// 1 手番の打ち方をすべて試し、手番の終わりの状態（重なりを除く）を返す。解き手・テストの読み手が使う
    func turnOutcomes() -> [BattleState: [Action]] {
        var seen: [BattleState: [Action]] = [:]
        var visited = Set<BattleState>()
        var stack: [(BattleState, [Action])] = [(self, [])]
        while let item = stack.popLast() {
            let (cur, seq) = item
            guard visited.insert(cur).inserted else { continue }
            let next = cur.endingTurn().0
            if let old = seen[next], old.count <= seq.count {} else { seen[next] = seq }
            for a in cur.actions() {
                if let n = cur.applying(a) { stack.append((n, seq + [a])) }
            }
        }
        return seen
    }
}

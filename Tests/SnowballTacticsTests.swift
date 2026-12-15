import Foundation
import Testing
@testable import SnowballTactics

private func stage(_ rows: [String]) -> Stage { Stage(id: 99, rows: rows) }

struct RulesTests {
    @Test func enemiesAimAtTheFlagWhenInLine() {
        let s = stage(["E.....", "......", "F.....", "......", "TPB...", "......"]).initial()
        #expect(s.enemies[0]?.face == .down)
        #expect(s.throwTarget(0)?.1 == .flag)
    }

    @Test func aWallStopsTheThrowAndCrumbles() {
        var s = stage(["E.....", "#.....", "F.....", "......", "TPB...", "......"]).initial()
        #expect(s.throwTarget(0)?.1 == .wall)
        s = s.endingTurn().0
        #expect(!s.lost)
        #expect(!s.walls.contains(Cell(x: 0, y: 1)))
    }

    @Test func hittingTheFlagLoses() {
        let s = stage(["E.....", "......", "F.....", "......", "TPB...", "......"]).initial().endingTurn().0
        #expect(s.lost)
        #expect(s.finished)
    }

    @Test func aHitKidRestsForOneTurn() {
        // 相手は旗の列にいて、間に投げる子が立っている
        var s = stage(["E.....", "T.....", "F.....", "......", ".PB...", "......"]).initial()
        s = s.endingTurn().0
        #expect(s.kidHit)
        #expect(s.rest.contains(.thrower))
        #expect(!s.canAct(.thrower))
        #expect(s.canAct(.pusher))
    }

    @Test func throwerKnocksTheFirstEnemyBackOneCell() {
        let s = stage(["......", "..T.E.", "......", "F.....", ".PB...", "......"]).initial()
        let n = s.applying(Action(kid: .thrower, kind: .skill, dir: .right))
        #expect(n?.enemies[0]?.cell == Cell(x: 5, y: 1))
        // もう一度押すと外へ出て退場
        var m = n!
        m.acted = []
        #expect(m.applying(Action(kid: .thrower, kind: .skill, dir: .right))?.enemies[0] == nil)
    }

    @Test func throwingAtNothingIsNotAllowed() {
        let s = stage(["......", "..T...", "......", "F.....", ".PB...", "E....."]).initial()
        #expect(s.applying(Action(kid: .thrower, kind: .skill, dir: .up)) == nil)
    }

    @Test func pushingAWallRollsItAndKnocksDownTheWholeLine() {
        let s = stage(["......", "P#.E.E", "......", "F.....", "..TB..", "......"]).initial()
        let n = s.applying(Action(kid: .pusher, kind: .skill, dir: .right))!
        #expect(n.aliveCount == 0)
        // 盤の外へ転がり出て消える
        #expect(!n.walls.contains(Cell(x: 1, y: 1)))
        #expect(n.walls.isEmpty)
    }

    @Test func aRollingWallStopsBeforeAKid() {
        let s = stage(["......", "P#.E.T", "......", "F.....", "...B..", "......"]).initial()
        let n = s.applying(Action(kid: .pusher, kind: .skill, dir: .right))!
        #expect(n.aliveCount == 0)
        #expect(n.walls == [Cell(x: 4, y: 1)])
    }

    @Test func builderMakesAWallNextToThem() {
        let s = stage(["E.....", "......", "F.....", ".B....", ".PT...", "......"]).initial()
        let n = s.applying(Action(kid: .builder, kind: .skill, dir: .up))!
        #expect(n.walls.contains(Cell(x: 1, y: 2)))
        #expect(n.applying(Action(kid: .builder, kind: .skill, dir: .left)) == nil) // 1 手番に 1 回
    }

    @Test func pushedEnemiesHitEachOther() {
        // 相手 2 人。上の相手を押して、下の相手の雪玉の通り道に入れる
        let s = stage(["......", "....E.", "......", "F....P", "...BTE", "......"]).initial()
        #expect(s.enemies.count == 2)
        let ends = s.turnOutcomes()
        #expect(ends.keys.contains { $0.friendlyFire > 0 } || ends.keys.contains { $0.aliveCount < 2 })
    }

    @Test func enemiesStepToLineUpWithTheFlag() {
        var s = stage(["......", "......", "......", "F....E", "......", "TPB..."]).initial()
        // 旗と同じ行：動かずに左を向く
        #expect(s.enemies[0]?.face == .left)
        s = stage([".....E", "......", "......", "......", "F.....", "TPB..."]).initial()
        s = s.endingTurn().0
        // 手番が変わると、旗にそろう向きへ 1 歩
        #expect(s.enemies[0]?.cell != Cell(x: 5, y: 0))
    }

    @Test func starsCountTheThreeGoals() {
        var s = stage(["......", "......", "F.....", "......", "TPB...", "......"]).initial()
        for _ in 0..<Rules.turns { s = s.endingTurn().0 }
        #expect(s.won)
        #expect(s.stars == 3) // 相手 0 人・だれも当たらない
    }
}

struct CatalogTests {
    @Test func thereAreThirtyBattlesAndSixtyDailies() {
        #expect(Catalog.battles.count == 30)
        #expect(Catalog.dailies.count == 60)
        #expect(Set(Catalog.battles.map(\.rows)).count == 30)
    }

    @Test func everyBattleHasThreeKidsAFlagAndEnemies() {
        for s in Catalog.battles + Catalog.dailies {
            #expect(s.rows.count == 6 && s.rows.allSatisfy { $0.count == 6 })
            #expect(Set(s.kids).count == 3)
            #expect(s.enemies.count >= 2)
        }
    }

    /// Python の解き手が見つけた星 3 の勝ち筋を、Swift の決まりで流しても星 3 になる（2 つの決まりが同じ式）
    @Test func everySolutionWinsWithThreeStars() {
        for s in Catalog.battles + Catalog.dailies {
            var st = s.initial()
            #expect(s.solution.count == Rules.turns, "戦 \(s.id)")
            for turn in s.solution {
                for a in turn {
                    guard let n = st.applying(a) else {
                        Issue.record("戦 \(s.id) の手 \(a) が打てない")
                        return
                    }
                    st = n
                }
                st = st.endingTurn().0
            }
            #expect(st.won, "戦 \(s.id)")
            #expect(st.stars == 3, "戦 \(s.id)")
        }
    }

    /// 11 戦目から：星 3 の勝ち筋に、相手どうしの当て合いが入る（当て合いなしの星 3 は解き手で無いと確かめた）
    @Test func proBattlesNeedFriendlyFireForThreeStars() {
        for s in Catalog.battles where s.id > Catalog.freeCount {
            var st = s.initial()
            for turn in s.solution {
                for a in turn { st = st.applying(a)! }
                st = st.endingTurn().0
            }
            #expect(st.friendlyFire >= 1, "戦 \(s.id)")
        }
    }

    /// 最初の 1 戦は、何も触らずに手番を終えるだけでも負けない（はじめてが減点で終わらない）
    @Test func firstBattleIsWonEvenWithoutMoving() {
        var s = Catalog.stage(1).initial()
        for _ in 0..<Rules.turns { s = s.endingTurn().0 }
        #expect(s.won)
        #expect(s.stars >= 1)
    }

    @Test func parsesSolutions() {
        let p = Catalog.parse("TsR,PmU/BsL//")
        #expect(p.count == 4)
        #expect(p[0] == [Action(kid: .thrower, kind: .skill, dir: .right), Action(kid: .pusher, kind: .move, dir: .up)])
        #expect(p[2].isEmpty)
    }

    @Test func dailyChangesEveryDayAndRepeats() {
        #expect(Catalog.daily(day: 3).id != Catalog.daily(day: 4).id)
        #expect(Catalog.daily(day: 3).id == Catalog.daily(day: 63).id)
        #expect(Catalog.daily(day: -1).isDaily)
    }
}

/// 同じ種なら同じ並び（テストを毎回同じにする）
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// うれしい・怖いの数字（scripts/sim/tension.py と同じ人の型）
enum Bots {
    static func key(_ s: BattleState) -> String {
        let kids = s.kids.map { "\($0.x)\($0.y)" }.joined()
        let es = s.enemies.map { $0.map { "\($0.cell.x)\($0.cell.y)\($0.face.rawValue)" } ?? "-" }.joined(separator: ",")
        let walls = s.walls.map { "\($0.x)\($0.y)" }.sorted().joined()
        let rest = s.rest.map { "\($0.rawValue)" }.sorted().joined()
        return "\(s.lost)|\(kids)|\(es)|\(walls)|\(rest)|\(s.kidHit)|\(s.friendlyFire)"
    }

    /// 予告を見ずに、近い相手に投げるだけ。ほかの子は気ままに動く（3 割は動かない）
    static func naive(_ start: BattleState, rng: inout SplitMix) -> BattleState {
        var s = start
        while !s.finished {
            for k in Kid.allCases.shuffled(using: &rng) where s.canAct(k) {
                let acts = s.actions().filter { $0.kid == k }
                guard !acts.isEmpty else { continue }
                if k == .thrower {
                    let shots = acts.filter { $0.kind == .skill }
                    if let t = shots.randomElement(using: &rng) { s = s.applying(t)!; continue }
                }
                if Double.random(in: 0..<1, using: &rng) < 0.3 { continue }
                s = s.applying(acts.randomElement(using: &rng)!)!
            }
            s = s.endingTurn().0
        }
        return s
    }

    /// この手番に旗へ当たらない打ち方だけを選ぶ（先は読まない）
    static func lookOne(_ start: BattleState, rng: inout SplitMix) -> BattleState {
        var s = start
        while !s.finished {
            // 並びを毎回同じにする（hashValue は起動ごとに変わるので使わない）
            let ends = Array(s.turnOutcomes().keys).sorted { key($0) < key($1) }
            let safe = ends.filter { !$0.lost }
            s = (safe.isEmpty ? ends : safe).randomElement(using: &rng)!
        }
        return s
    }
}

struct TensionTests {
    @Test func ignoringTheForecastLosesSixToEightInTen() {
        var lost = 0, n = 0
        for st in Catalog.battles {
            for seed in 0..<20 {
                var rng = SplitMix(state: UInt64(st.id * 1_000 + seed))
                lost += Bots.naive(st.initial(), rng: &rng).lost ? 1 : 0
                n += 1
            }
        }
        let rate = Double(lost) / Double(n)
        #expect((0.6...0.8).contains(rate), "予告を無視する人の負ける割合 \(rate)")
    }

    @Test func readingOnlyOneTurnAheadLosesTwoToFourInTen() {
        var lost = 0, n = 0
        for st in Catalog.battles {
            for seed in 0..<12 {
                var rng = SplitMix(state: UInt64(st.id * 7_919 + seed))
                lost += Bots.lookOne(st.initial(), rng: &rng).lost ? 1 : 0
                n += 1
            }
        }
        let rate = Double(lost) / Double(n)
        #expect((0.2...0.4).contains(rate), "1 手番だけ読む人の負ける割合 \(rate)")
    }
}

struct ProgressTests {
    @Test func nextBattleOpensAfterAWin() {
        var p = Progress()
        #expect(p.isUnlocked(1))
        #expect(!p.isUnlocked(2))
        var s = Catalog.stage(1).initial()
        for turn in Catalog.stage(1).solution {
            for a in turn { s = s.applying(a)! }
            s = s.endingTurn().0
        }
        let first = p.record(stageID: 1, isDaily: false, result: s, downedNow: 2, day: 10)
        #expect(first)
        #expect(p.isUnlocked(2))
        #expect(p.best[1] == 3)
        #expect(p.nextBattle(count: 30) == 2)
        let again = p.record(stageID: 1, isDaily: false, result: s, downedNow: 0, day: 10)
        #expect(!again)
    }

    @Test func streakCountsConsecutiveDailyWins() {
        var p = Progress()
        p.dailyBest = [10: 2, 9: 1, 8: 3, 6: 1]
        #expect(p.streak(today: 10) == 3)
        #expect(p.streak(today: 11) == 3) // 今日まだでも、昨日まで続いていれば数える
        #expect(p.streak(today: 12) == 0)
    }

    @Test func aLossIsNotRecordedAsStars() {
        var p = Progress()
        var s = Stage(id: 1, rows: ["E.....", "......", "F.....", "......", "TPB...", "......"]).initial()
        s = s.endingTurn().0
        let improved = p.record(stageID: 1, isDaily: false, result: s, downedNow: 0, day: 1)
        #expect(!improved)
        #expect(p.best[1] == nil)
    }
}

@MainActor
struct BattleModelTests {
    @Test func undoReturnsTheLastActionWithinATurn() {
        let m = BattleModel(stage: Catalog.stage(1))
        m.calm = true
        let before = m.state
        let a = m.state.actions().first!
        #expect(m.act(a))
        #expect(m.canUndo)
        m.undo()
        #expect(m.state == before)
    }

    @Test func endingATurnClearsUndoAndAdvances() {
        let m = BattleModel(stage: Catalog.stage(1))
        m.calm = true
        m.act(m.state.actions().first!)
        m.endTurn()
        #expect(m.turn == 2)
        #expect(!m.canUndo)
        #expect(m.canRewind)
    }

    @Test func rewindGoesBackOneTurnOncePerBattle() {
        let m = BattleModel(stage: Catalog.stage(1))
        m.calm = true
        let start = m.state
        m.endTurn()
        m.rewind()
        #expect(m.state == start)
        m.endTurn()
        #expect(!m.canRewind)
    }

    @Test func afterAFlagHitYouCanRetryTheLastTurn() {
        let m = BattleModel(stage: Catalog.stage(21))
        m.calm = true
        while !m.state.finished { m.endTurn() }
        #expect(m.state.lost)
        m.undoLastTurn()
        #expect(!m.state.lost)
        #expect(!m.finished)
    }

    @Test func replayingTheSolutionFinishesTheBattle() {
        let st = Catalog.stage(21)
        let m = BattleModel(stage: st)
        m.replay(st.solution)
        #expect(m.finished)
        #expect(m.state.stars == 3)
        #expect(m.downed == st.enemies.count)
    }
}

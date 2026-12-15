import Foundation

enum HatColor: String, CaseIterable, Codable, Sendable {
    case red, green, orange, purple
    /// 赤は無料。ほかは Pro
    var isPro: Bool { self != .red }
}

/// 記録（端末の中だけ。UserDefaults に JSON で保存する。1 戦ごとに保存し、毎秒は保存しない）
struct Progress: Codable, Equatable, Sendable {
    var onboarded = false
    /// 戦の番号 → いちばん多い星
    var best: [Int: Int] = [:]
    /// 日の番号 → 今日の一戦の星
    var dailyBest: [Int: Int] = [:]
    /// 倒した相手の数（ずっと）
    var downed = 0
    /// 相手どうしの当て合いの数（ずっと）
    var friendlyFire = 0
    /// 勝った戦の数
    var wins = 0
    var hat: HatColor = .red
    /// 「1 手番まきもどす」のお試し（Pro でない人に 1 回）
    var rewindTrialUsed = false
    /// 課金の画面を自動で出した日（同じ日に 2 度は出さない）
    var paywallShownDay: Int?

    var totalStars: Int { best.values.reduce(0, +) }

    func isUnlocked(_ id: Int) -> Bool { id <= 1 || (best[id - 1] ?? 0) >= 1 }

    /// 次に遊ぶ戦（まだ勝っていない最初の戦）
    func nextBattle(count: Int) -> Int {
        for id in 1...count where (best[id] ?? 0) == 0 { return id }
        return count
    }

    /// 今日の一戦を続けて勝った日数（今日か昨日まで続いていれば数える）
    func streak(today: Int) -> Int {
        var day = (dailyBest[today] ?? 0) > 0 ? today : today - 1
        var n = 0
        while (dailyBest[day] ?? 0) > 0 {
            n += 1
            day -= 1
        }
        return n
    }

    /// 1 戦を終えた。いちばん良い星なら true
    @discardableResult
    mutating func record(stageID: Int, isDaily: Bool, result: BattleState, downedNow: Int, day: Int) -> Bool {
        downed += downedNow
        friendlyFire += result.friendlyFire
        guard result.won else { return false }
        wins += 1
        let stars = result.stars
        if isDaily {
            let old = dailyBest[day] ?? 0
            dailyBest[day] = max(old, stars)
            return stars > old
        }
        let old = best[stageID] ?? 0
        best[stageID] = max(old, stars)
        return stars > old
    }
}

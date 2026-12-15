import Foundation

/// 30 戦（1〜10 は無料）と、毎日かわる今日の一戦（60 戦をくり返す）
enum Catalog {
    static let freeCount = 10

    static let battles: [Stage] = battleData.enumerated().map { i, d in
        Stage(id: i + 1, rows: d.rows, solution: parse(d.solution))
    }

    static let dailies: [Stage] = dailyData.enumerated().map { i, d in
        Stage(id: 1_000 + i, rows: d.rows, solution: parse(d.solution), isDaily: true)
    }

    static func stage(_ id: Int) -> Stage {
        battles[max(0, min(battles.count - 1, id - 1))]
    }

    static func isPro(_ stage: Stage) -> Bool { !stage.isDaily && stage.id > freeCount }

    /// 2026-01-01 からの日数（端末の暦）
    static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        let origin = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? Date(timeIntervalSince1970: 0)
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: origin), to: calendar.startOfDay(for: date)).day ?? 0
    }

    static func daily(day: Int) -> Stage {
        let n = dailies.count
        return dailies[((day % n) + n) % n]
    }

    /// "TsR,PmU/BsL" → 手番ごとの手
    static func parse(_ s: String) -> [[Action]] {
        guard !s.isEmpty else { return [] }
        return s.split(separator: "/", omittingEmptySubsequences: false).map { turn in
            turn.split(separator: ",").compactMap { tok -> Action? in
                let ch = Array(tok)
                guard ch.count == 3,
                      let k = "TPB".firstIndex(of: ch[0]).map({ "TPB".distance(from: "TPB".startIndex, to: $0) }),
                      let d = "URDL".firstIndex(of: ch[2]).map({ "URDL".distance(from: "URDL".startIndex, to: $0) })
                else { return nil }
                return Action(kid: Kid(rawValue: k)!, kind: ch[1] == "m" ? .move : .skill, dir: Dir(rawValue: d)!)
            }
        }
    }
}

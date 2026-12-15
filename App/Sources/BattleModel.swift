import Foundation
import Observation
import SwiftUI

/// 相手が投げている間の動き（投げる前の盤と、できごとの並び）
struct Flight: Equatable {
    let before: BattleState
    let events: [ThrowEvent]
    let start: Date
    static let perThrow: Double = 0.42
    static let lead: Double = 0.15
    var duration: Double { Self.lead + Double(events.count) * Self.perThrow + 0.25 }
}

/// 1 戦の進み（画面から切り離してテストできる形）
@MainActor
@Observable
final class BattleModel {
    let stage: Stage
    private(set) var state: BattleState
    /// この手番の中の手（もどす用）
    private(set) var history: [BattleState] = []
    /// 手番の始めの状態（まきもどす用）
    private(set) var turnStarts: [BattleState] = []
    var selected: Kid? = .builder
    var mode: ActionKind = .skill
    private(set) var flight: Flight?
    /// 直前の手番のできごと（札に出す）
    private(set) var lastEvents: [ThrowEvent] = []
    private(set) var rewindsUsed = 0
    /// 動きを止める（撮影・UI テスト・動きを減らす設定）
    var calm = false
    /// 手番ごとのお知らせ（「当て合い！」など）
    private(set) var toast: Toast?

    enum Toast: Equatable {
        case friendlyFire(Int)
        case kidHit
        case allDown
        case flagHit
    }

    init(stage: Stage) {
        self.stage = stage
        self.state = stage.initial()
        selected = firstReady(from: .builder)
    }

    var turn: Int { min(state.turn, Rules.turns) }
    var finished: Bool { state.finished && flight == nil }
    var downed: Int { stage.enemies.count - state.aliveCount }
    var canUndo: Bool { !history.isEmpty && flight == nil }
    var canRewind: Bool { !turnStarts.isEmpty && history.isEmpty && flight == nil && rewindsUsed == 0 }
    /// 見せる盤（投げている間は投げる前の盤）
    var shown: BattleState { flight?.before ?? state }

    /// 旗をねらっている相手の数（いまの盤で）
    var flagThreats: Int {
        state.enemies.indices.filter { state.throwTarget($0)?.1 == .flag }.count
    }

    func legal(_ dir: Dir) -> Bool {
        guard let k = selected, flight == nil else { return false }
        return state.applying(Action(kid: k, kind: mode, dir: dir)) != nil
    }

    func select(_ k: Kid) {
        guard flight == nil else { return }
        selected = k
        Feel.shared.select()
        Feel.shared.play(.crunch, volume: 0.35)
    }

    /// 選んでいる子・手の種類で、その向きに打つ
    @discardableResult
    func act(_ dir: Dir) -> Bool {
        guard let k = selected else { return false }
        return act(Action(kid: k, kind: mode, dir: dir))
    }

    @discardableResult
    func act(_ a: Action) -> Bool {
        guard flight == nil, let n = state.applying(a) else {
            Feel.shared.impact(.rigid, intensity: 0.5)
            return false
        }
        let before = state
        history.append(state)
        state = n
        toast = nil
        feel(a, before: before, after: n)
        if !state.canAct(a.kid) { selected = firstReady(from: a.kid) }
        return true
    }

    func undo() {
        guard canUndo, let prev = history.popLast() else { return }
        state = prev
        Feel.shared.play(.crunch, volume: 0.35)
        Feel.shared.select()
        if let k = selected, !state.canAct(k) { selected = firstReady(from: k) }
        if selected == nil { selected = firstReady(from: .thrower) }
    }

    func endTurn() {
        guard flight == nil, !state.finished else { return }
        turnStarts.append(history.first ?? state)
        let before = state
        let (next, events) = state.endingTurn()
        history = []
        lastEvents = events
        state = next
        toast = Self.toast(for: events, after: next)
        if calm || events.isEmpty {
            finishFlight()
        } else {
            flight = Flight(before: before, events: events, start: Date())
            playFlightFeel(events)
            Task { [weak self] in
                guard let self, let f = self.flight else { return }
                try? await Task.sleep(for: .seconds(f.duration))
                self.finishFlight()
            }
        }
    }

    /// 手番の始めの盤へ 1 手番もどる（1 戦に 1 回。Pro）
    func rewind() {
        guard canRewind, let start = turnStarts.popLast() else { return }
        state = start
        history = []
        lastEvents = []
        toast = nil
        rewindsUsed += 1
        selected = firstReady(from: .thrower)
        Feel.shared.play(.roll, volume: 0.4)
        Feel.shared.impact(.soft, intensity: 0.6)
    }

    /// 旗に当たったとき：最後の手番の始めへもどる（無料・何度でも）
    func undoLastTurn() {
        guard state.lost, flight == nil, let start = turnStarts.popLast() else { return }
        state = start
        history = []
        lastEvents = []
        toast = nil
        selected = firstReady(from: .thrower)
        Feel.shared.play(.crunch, volume: 0.4)
    }

    func restart() {
        state = stage.initial()
        history = []
        turnStarts = []
        lastEvents = []
        toast = nil
        flight = nil
        rewindsUsed = 0
        selected = firstReady(from: .builder)
        Feel.shared.play(.pat, volume: 0.4)
    }

    /// 撮影・デモ用：手番ごとの手を続けて打つ（動きなし）
    func replay(_ turns: [[Action]], finishLastTurn: Bool = true) {
        let saved = calm
        calm = true
        for (i, seq) in turns.enumerated() {
            for a in seq { act(a) }
            if finishLastTurn || i < turns.count - 1 { endTurn() }
        }
        calm = saved
    }

    private func finishFlight() {
        flight = nil
        if let k = selected, state.canAct(k) { return }
        selected = firstReady(from: .thrower)
        if state.won { Feel.shared.play(.fanfare, volume: 0.8); Feel.shared.notify(.success) }
    }

    private func firstReady(from k: Kid) -> Kid? {
        for i in 0..<3 {
            let c = Kid(rawValue: (k.rawValue + i) % 3)!
            if state.canAct(c) { return c }
        }
        return nil
    }

    static func toast(for events: [ThrowEvent], after s: BattleState) -> Toast? {
        if events.contains(where: { $0.result == .flag }) { return .flagHit }
        let ff = events.filter { if case .enemy = $0.result { true } else { false } }.count
        if s.aliveCount == 0 && !events.isEmpty { return .allDown }
        if ff > 0 { return .friendlyFire(ff) }
        if events.contains(where: { if case .kid = $0.result { true } else { false } }) { return .kidHit }
        return nil
    }

    // MARK: 手応え（README の手応えの表）

    private func feel(_ a: Action, before: BattleState, after: BattleState) {
        let f = Feel.shared
        if a.kind == .move {
            f.play(.crunch, volume: 0.45)
            f.impact(.soft, intensity: 0.45)
            return
        }
        switch a.kid {
        case .thrower:
            f.play(.whoosh, volume: 0.6)
            if after.aliveCount < before.aliveCount { f.impact(.heavy, intensity: 0.8) } else { f.impact(.medium, intensity: 0.6) }
        case .pusher:
            if after.aliveCount + 1 < before.aliveCount {
                // 雪玉が列ごと倒した（連続）
                f.play(.roll, volume: 0.7)
                f.notify(.success)
            } else if after.walls != before.walls {
                f.play(.roll, volume: 0.6)
                f.impact(.heavy, intensity: 0.7)
            } else {
                f.play(.shove, volume: 0.6)
                f.impact(.medium, intensity: 0.7)
            }
        case .builder:
            f.play(.pat, volume: 0.6)
            f.impact(.light, intensity: 0.8)
        }
    }

    private func playFlightFeel(_ events: [ThrowEvent]) {
        let f = Feel.shared
        for (i, e) in events.enumerated() {
            let t0 = Flight.lead + Double(i) * Flight.perThrow
            Task {
                try? await Task.sleep(for: .seconds(t0))
                f.play(.whoosh, volume: 0.45)
                try? await Task.sleep(for: .seconds(Flight.perThrow * 0.8))
                switch e.result {
                case .flag:
                    f.play(.whistle, volume: 0.85)
                    f.notify(.error)
                case .kid:
                    f.play(.splat, volume: 0.7)
                    f.impact(.heavy, intensity: 0.9)
                case .enemy:
                    f.play(.splat, volume: 0.7)
                    f.notify(.success)
                case .wall:
                    f.play(.splat, volume: 0.55)
                    f.impact(.rigid, intensity: 0.5)
                case .miss:
                    f.play(.crunch, volume: 0.35)
                }
            }
        }
    }
}

import Foundation
import Observation
import SwiftUI

/// 起動引数（UI テスト・撮影・デモ）
struct LaunchOptions: Sendable {
    let uiTestFresh: Bool
    let screenshotScene: String?
    let demo: Bool

    static var current: LaunchOptions {
        let args = ProcessInfo.processInfo.arguments
        let scene = UserDefaults.standard.string(forKey: "screenshotScene")
        return LaunchOptions(uiTestFresh: args.contains("-uiTestFresh"),
                             screenshotScene: (scene?.isEmpty ?? true) ? nil : scene,
                             demo: args.contains("-demo"))
    }

    /// 保存されたデータを読まず・書かない
    var isEphemeral: Bool { uiTestFresh || screenshotScene != nil || demo }
    /// 動きと音を止める
    var calm: Bool { uiTestFresh || screenshotScene != nil }
    /// 撮影の名前の _ja：日本語で開く（印の無い名前はシミュレータの言語＝英語で撮られる）
    var japaneseScene: Bool { screenshotScene?.hasSuffix("_ja") ?? false }
    var sceneName: String? {
        guard let s = screenshotScene else { return nil }
        return s.hasSuffix("_ja") ? String(s.dropLast(3)) : s
    }
}

enum Route: Hashable {
    case battle(Int)
    case daily
}

@MainActor
@Observable
final class AppModel {
    static let progressKey = "snowballtactics.progress.v1"
    static let settingsKey = "snowballtactics.settings.v1"

    struct Settings: Codable, Equatable {
        var sound = true
        var haptics = true
        /// 相手の予告の弧を見せる（慣れた人は消して遊べる）
        var showArcs = true
    }

    let options: LaunchOptions
    var progress: Progress
    var settings: Settings { didSet { applySettings(); saveSettings() } }
    var path: [Route] = []
    var showOnboarding: Bool
    var showPaywall = false
    var showSettings = false
    let store: PurchaseStore
    /// 撮影で Pro の見た目を見せるときだけ true
    var previewPro = false

    var isPro: Bool { previewPro || store.entitlements.isPro }
    var hat: HatColor { (progress.hat.isPro && !isPro) ? .red : progress.hat }

    static var bundleID: String { Bundle.main.bundleIdentifier ?? "com.enludus.daily.037" }
    static var proID: String { ProductID.pro(bundleID: bundleID) }

    init(options: LaunchOptions = .current) {
        self.options = options
        var loaded = Progress()
        var loadedSettings = Settings()
        if !options.isEphemeral {
            let defaults = UserDefaults.standard
            if let data = defaults.data(forKey: Self.progressKey), let p = try? JSONDecoder().decode(Progress.self, from: data) {
                loaded = p
            }
            if let data = defaults.data(forKey: Self.settingsKey), let s = try? JSONDecoder().decode(Settings.self, from: data) {
                loadedSettings = s
            }
        }
        progress = loaded
        settings = loadedSettings
        showOnboarding = !loaded.onboarded && !options.isEphemeral
        store = PurchaseStore(productIDs: [Self.proID], proProductIDs: [Self.proID])
        applySettings()
    }

    var today: Int { Catalog.dayNumber(for: Date()) }
    var dailyStage: Stage { Catalog.daily(day: today) }
    var nextBattle: Stage { Catalog.stage(progress.nextBattle(count: Catalog.battles.count)) }

    func canPlay(_ stage: Stage) -> Bool {
        if stage.isDaily { return true }
        return progress.isUnlocked(stage.id) && (!Catalog.isPro(stage) || isPro)
    }

    func open(_ stage: Stage) {
        if stage.isDaily {
            path.append(.daily)
            return
        }
        if Catalog.isPro(stage) && !isPro {
            showPaywall = true
            return
        }
        guard canPlay(stage) else { return }
        path.append(.battle(stage.id))
    }

    func finishOnboarding() {
        progress.onboarded = true
        showOnboarding = false
        save()
    }

    /// 「1 手番まきもどす」を使えるか：Pro か、お試しの 1 回が残っている
    var canRewind: Bool { isPro || !progress.rewindTrialUsed }

    func useRewindTrial() {
        guard !isPro else { return }
        progress.rewindTrialUsed = true
        save()
    }

    /// 1 戦を終えた（1 戦ごとに保存）。いちばん良い結果なら true
    @discardableResult
    func finish(_ model: BattleModel) -> Bool {
        let best = progress.record(stageID: model.stage.id, isDaily: model.stage.isDaily, result: model.state,
                                   downedNow: model.downed, day: today)
        save()
        return best
    }

    /// 無料の最後の 10 戦目に勝った日・今日の一戦で星 3 の日に、1 度だけ Pro を見せる
    func offerProIfEarned(_ model: BattleModel) {
        guard !isPro, progress.paywallShownDay != today, !options.isEphemeral else { return }
        let earned = (model.stage.id == Catalog.freeCount && !model.stage.isDaily && model.state.won)
            || (model.stage.isDaily && model.state.stars == 3)
        guard earned else { return }
        progress.paywallShownDay = today
        save()
        showPaywall = true
    }

    func nextStage(after stage: Stage) -> Stage? {
        guard !stage.isDaily, stage.id < Catalog.battles.count else { return nil }
        return Catalog.stage(stage.id + 1)
    }

    func setHat(_ h: HatColor) {
        if h.isPro && !isPro {
            showPaywall = true
            return
        }
        progress.hat = h
        save()
    }

    func save() {
        guard !options.isEphemeral, let data = try? JSONEncoder().encode(progress) else { return }
        UserDefaults.standard.set(data, forKey: Self.progressKey)
    }

    private func saveSettings() {
        guard !options.isEphemeral, let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.settingsKey)
    }

    private func applySettings() {
        let feel = Feel.shared
        feel.allowed = !options.calm
        feel.soundOn = settings.sound
        feel.hapticsOn = settings.haptics
    }
}

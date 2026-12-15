import SwiftUI

@main
struct SnowballTacticsApp: App {
    @State private var app = AppModel()

    init() {
        // UI テスト（-uiTestFresh）では画面の切り替えの動きを止める（遅いシミュレータで「押せない」と誤って落ちないように）
        if ProcessInfo.processInfo.arguments.contains("-uiTestFresh") {
            UIView.setAnimationsEnabled(false)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.locale, app.options.japaneseScene ? Locale(identifier: "ja_JP") : Locale.current)
                .preferredColorScheme(.light)
                .tint(Theme.red)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        Group {
            if app.options.demo {
                DemoPlayer()
            } else if let scene = app.options.sceneName {
                ScreenshotScene(name: scene)
            } else {
                NavigationStack(path: $app.path) {
                    HomeView()
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Route.self) { route in
                            switch route {
                            case .battle(let id): BattleScreen(stage: Catalog.stage(id)).id(id)
                            case .daily: BattleScreen(stage: app.dailyStage)
                            }
                        }
                }
                .fullScreenCover(isPresented: $app.showOnboarding) {
                    OnboardingView()
                }
            }
        }
        .transaction { t in
            if app.options.calm { t.disablesAnimations = true }
        }
        .sheet(isPresented: $app.showPaywall) { PaywallView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .task { await app.store.load() }
    }
}

/// 撮影とデモで使う戦
enum ShotStage {
    /// 相手が 4 人で、当て合いが要る戦
    static let play = 21
    /// デモ（無料の戦）
    static let demo = 8
}

/// -demo：無料の戦を人の操作なしで遊ぶ（YouTube の録画用。保存はしない）
struct DemoPlayer: View {
    @State private var model = BattleModel(stage: Catalog.stage(ShotStage.demo))

    var body: some View {
        NavigationStack { BattleView(model: model).toolbar(.hidden, for: .navigationBar) }
            .task {
                try? await Task.sleep(for: .seconds(1.6))
                for turn in model.stage.solution {
                    for a in turn {
                        model.selected = a.kid
                        model.mode = a.kind
                        try? await Task.sleep(for: .milliseconds(420))
                        model.act(a)
                        try? await Task.sleep(for: .milliseconds(380))
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                    model.endTurn()
                    try? await Task.sleep(for: .seconds((model.flight?.duration ?? 0) + 0.5))
                }
            }
    }
}

/// -screenshotScene <名前> で開く画面（CI の撮影）。名前の後ろの _ja は日本語で開く
struct ScreenshotScene: View {
    @Environment(AppModel.self) private var app
    let name: String
    @State private var model: BattleModel?
    @State private var ready = false

    var body: some View {
        Group {
            if ready { content } else { Theme.background().ignoresSafeArea() }
        }
        .task { prepare() }
    }

    @ViewBuilder
    private var content: some View {
        switch name {
        case "onboarding": OnboardingView(startPage: 0)
        case "onboarding2": OnboardingView(startPage: 1)
        case "onboarding3": OnboardingView(startPage: 2)
        case "paywall": PaywallView()
        case "settings": SettingsView()
        case "demo": DemoPlayer()
        case "play", "result", "lost", "first", "threat":
            if let model { NavigationStack { BattleView(model: model).toolbar(.hidden, for: .navigationBar) } }
        case "wide":
            if let model { WideFrame { NavigationStack { BattleView(model: model).toolbar(.hidden, for: .navigationBar) } } }
        case "widehome":
            WideFrame { NavigationStack { HomeView().toolbar(.hidden, for: .navigationBar) } }
        default:
            NavigationStack { HomeView().toolbar(.hidden, for: .navigationBar) }
        }
    }

    private func prepare() {
        app.progress = name == "empty" || name == "first" ? Progress(onboarded: true) : SampleProgress.make(today: app.today)
        let stage = Catalog.stage(ShotStage.play)
        let sol = stage.solution
        switch name {
        case "first":
            model = calm(BattleModel(stage: Catalog.stage(1)))
        case "play", "wide":
            let m = calm(BattleModel(stage: stage))
            m.replay(Array(sol.prefix(2)))
            m.selected = .thrower
            m.mode = .skill
            model = m
        case "threat":
            model = calm(BattleModel(stage: stage))
        case "result":
            let m = calm(BattleModel(stage: stage))
            m.replay(sol)
            model = m
        case "lost":
            let m = calm(BattleModel(stage: stage))
            while !m.state.finished { m.endTurn() }
            model = m
        default:
            break
        }
        ready = true
    }

    private func calm(_ m: BattleModel) -> BattleModel {
        m.calm = true
        return m
    }
}

/// 撮影用の見本の記録
enum SampleProgress {
    static func make(today: Int) -> Progress {
        var p = Progress(onboarded: true)
        let stars = [3, 3, 2, 3, 3, 2, 3, 1, 3, 2, 3, 2, 3, 2]
        for (i, s) in stars.enumerated() { p.best[i + 1] = s }
        for back in [0, 1, 2, 4, 5] { p.dailyBest[today - back] = back == 0 ? 3 : 2 }
        p.downed = 58
        p.friendlyFire = 17
        p.wins = 19
        return p
    }
}

/// 広い画面（iPhone Duo の内側）の並びを、普通の画面に縮めて撮る
struct WideFrame<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: 900, height: 640)
            let scale = proxy.size.width / size.width
            content()
                .environment(\.horizontalSizeClass, .regular)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: size.height * scale, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .center)
        }
        .background(Theme.background().ignoresSafeArea())
    }
}

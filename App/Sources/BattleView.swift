import SwiftUI

extension Kid {
    var name: LocalizedStringKey {
        switch self {
        case .thrower: "投げる子"
        case .pusher: "押す子"
        case .builder: "作る子"
        }
    }
    var skill: LocalizedStringKey {
        switch self {
        case .thrower: "投げる"
        case .pusher: "押す"
        case .builder: "作る"
        }
    }
    var skillHint: LocalizedStringKey {
        switch self {
        case .thrower: "まっすぐ投げて、はじめの相手を 1 マス押し出す"
        case .pusher: "となりの相手を 1 マス押す。壁を押すと転がって列ごと倒す"
        case .builder: "となりに雪の壁を作る。壁は雪玉を 1 回止める"
        }
    }
    var id: String { ["thrower", "pusher", "builder"][rawValue] }
}

/// 1 戦の画面を開く（ナビゲーションから）
struct BattleScreen: View {
    @Environment(AppModel.self) private var app
    let stage: Stage
    @State private var model: BattleModel?

    var body: some View {
        Group {
            if let model { BattleView(model: model) } else { Theme.background().ignoresSafeArea() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil {
                let m = BattleModel(stage: stage)
                m.calm = app.options.calm
                model = m
            }
        }
    }
}

struct BattleView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: BattleModel
    @State private var recorded = false
    @State private var newBest = false
    /// 縦に余裕がある画面（普通の iPhone）だけ、技の説明を盤の下に出す（Duo の外側は低いので出さない）
    @State private var tall = false

    var body: some View {
        ZStack {
            Theme.background().ignoresSafeArea()
            if hSize == .regular {
                HStack(alignment: .top, spacing: Theme.gapXL) {
                    VStack(spacing: Theme.gapM) {
                        header
                        board
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: Theme.gapM) {
                        status
                        legend
                        Spacer(minLength: 0)
                        controls
                        bottomBar
                    }
                    .frame(width: 330)
                }
                .padding(Theme.gapL)
            } else {
                VStack(spacing: Theme.gapS) {
                    header
                    board
                        .padding(.horizontal, 10)
                    status
                        .padding(.horizontal, Theme.gapM)
                    if tall {
                        skillHint
                            .padding(.horizontal, Theme.gapM)
                    }
                    Spacer(minLength: 0)
                    controls
                        .padding(.horizontal, Theme.gapM)
                }
                .safeAreaInset(edge: .bottom) {
                    bottomBar
                        .padding(.horizontal, Theme.gapM)
                        .padding(.bottom, 4)
                }
            }
            GeometryReader { proxy in
                Color.clear
                    .onAppear { tall = proxy.size.height > 760 }
                    .onChange(of: proxy.size.height) { _, h in tall = h > 760 }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            if model.finished {
                ResultOverlay(model: model, newBest: newBest)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .onAppear { model.calm = model.calm || reduceMotion || app.options.calm }
        .onChange(of: model.finished) { _, done in
            if !done { recorded = false; newBest = false; return }
            guard !recorded, !app.options.isEphemeral else { return }
            recorded = true
            newBest = app.finish(model)
            app.offerProIfEarned(model)
        }
    }

    // MARK: 見出し

    private var header: some View {
        HStack(spacing: Theme.gapM) {
            Button {
                if !app.options.isEphemeral, !app.path.isEmpty { app.path.removeLast() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 40, height: 40)
                    .snowSlab(radius: 20)
            }
            .foregroundStyle(Theme.ink)
            .accessibilityLabel(Text("もどる"))
            VStack(alignment: .leading, spacing: 0) {
                Text(model.stage.isDaily ? "今日の一戦" : "第 \(model.stage.id) 戦")
                    .font(Theme.banner(24))
                    .foregroundStyle(Theme.ink)
                Text("相手 \(model.state.aliveCount) 人")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            TurnPips(turn: model.turn, finished: model.state.finished)
        }
        .padding(.horizontal, Theme.gapM)
        .padding(.top, 4)
    }

    private var board: some View {
        BoardView(model: model, hat: app.hat, showArcs: app.settings.showArcs)
    }

    // MARK: 状況の一文

    private var status: some View {
        let threats = model.flagThreats
        return HStack(spacing: Theme.gapS) {
            if let toast = model.toast, model.flight == nil {
                toastView(toast)
            } else if model.flight != nil {
                Label("相手が投げている…", systemImage: "wind.snow")
                    .foregroundStyle(Theme.blueDeep)
            } else if threats > 0 {
                Label("旗をねらう相手 \(threats) 人", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.danger)
            } else {
                Label("旗は守れている。手番を終えても大丈夫", systemImage: "checkmark.shield.fill")
                    .foregroundStyle(Theme.skyDeep)
            }
            Spacer(minLength: 0)
        }
        .font(Theme.label(14, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 24)
        .animation(.easeOut(duration: 0.2), value: threats)
    }

    @ViewBuilder
    private func toastView(_ t: BattleModel.Toast) -> some View {
        switch t {
        case .friendlyFire(let n):
            Label("当て合い！ 相手どうしで \(n) 人", systemImage: "sparkles").foregroundStyle(Theme.blueDeep)
        case .kidHit:
            Label("当たった子は 1 手番お休み", systemImage: "snowflake").foregroundStyle(Theme.redDeep)
        case .allDown:
            Label("相手を全員倒した！", systemImage: "star.fill").foregroundStyle(Theme.flagDeep)
        case .flagHit:
            Label("旗に当たった… もどしてやり直そう", systemImage: "flag.slash.fill").foregroundStyle(Theme.danger)
        }
    }

    /// 選んでいる子の技の説明（盤と操作の間。何をすればよいかの一文）
    private var skillHint: some View {
        HStack(alignment: .top, spacing: Theme.gapS) {
            if let k = model.selected {
                Text(k.name).font(Theme.banner(16)).foregroundStyle(Theme.hat(app.hat).main)
                Text(model.mode == .move ? "歩く：となりの空いたマスへ 1 マス" : k.skillHint)
                    .font(Theme.label(13, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("3 人とも動いた。弧を見て、手番を終えよう")
                    .font(Theme.label(13, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.gapM)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
        .snowSlab(Theme.snow)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: Theme.gapS) {
            Text("見方").font(Theme.banner(18)).foregroundStyle(Theme.ink)
            legendRow(Theme.danger, "旗に当たる弧")
            legendRow(Theme.red, "味方に当たる弧（1 手番休み）")
            legendRow(Theme.blueDeep, "相手どうしに当たる弧")
            legendRow(Theme.skyDeep, "雪の壁で止まる弧（壁はくずれる）")
        }
        .padding(Theme.gapM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snowSlab()
    }

    private func legendRow(_ c: Color, _ s: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(c).frame(width: 22, height: 5)
            Text(s).font(Theme.label(13)).foregroundStyle(Theme.ink)
        }
    }

    // MARK: 操作

    private var controls: some View {
        VStack(spacing: Theme.gapS) {
            HStack(spacing: Theme.gapS) {
                ForEach(Kid.allCases, id: \.self) { k in kidChip(k) }
            }
            HStack(spacing: Theme.gapS) {
                modeButton(.move)
                modeButton(.skill)
            }
            HStack(spacing: Theme.gapS) {
                arrow(.left, "arrow.left")
                arrow(.up, "arrow.up")
                arrow(.down, "arrow.down")
                arrow(.right, "arrow.right")
            }
        }
    }

    private func kidChip(_ k: Kid) -> some View {
        let s = model.state
        let isSel = model.selected == k
        let resting = s.rest.contains(k)
        let done = s.acted.contains(k)
        let hat = Theme.hat(app.hat)
        return Button { model.select(k) } label: {
            VStack(spacing: 1) {
                Text(k.name).font(Theme.label(14, weight: .heavy))
                Text(resting ? "休み" : done ? "済み" : "まだ")
                    .font(Theme.label(11, weight: .semibold))
                    .opacity(0.85)
            }
            .foregroundStyle(isSel ? Color.white : (resting || done ? Theme.inkSoft : Theme.ink))
            .frame(maxWidth: .infinity, minHeight: 52)
            .snowSlab(isSel ? hat.main : (resting || done ? Theme.snowShade : Theme.snowLit))
            .scaleEffect(isSel ? 1.03 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSel)
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier("main.kid.\(k.id)")
    }

    private func modeButton(_ m: ActionKind) -> some View {
        let on = model.mode == m
        let label: LocalizedStringKey = m == .move ? "歩く" : (model.selected?.skill ?? "技")
        let icon = m == .move ? "figure.walk" : skillIcon
        return Button {
            model.mode = m
            Feel.shared.select()
        } label: {
            Label(label, systemImage: icon)
                .font(Theme.label(15, weight: .bold))
                .foregroundStyle(on ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .snowSlab(on ? Theme.skyDeep : Theme.snowLit)
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier(m == .move ? "main.mode.move" : "main.mode.skill")
    }

    private var skillIcon: String {
        switch model.selected {
        case .thrower: "circle.fill"
        case .pusher: "hand.raised.fill"
        case .builder, nil: "square.stack.3d.up.fill"
        }
    }

    private func arrow(_ d: Dir, _ icon: String) -> some View {
        let ok = model.legal(d)
        return Button { model.act(d) } label: {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(ok ? Theme.ink : Theme.snowDeep)
                .frame(maxWidth: .infinity, minHeight: 54)
                .snowSlab(ok ? Theme.snowLit : Theme.snowShade)
        }
        .buttonStyle(PressStyle())
        .disabled(!ok)
        .accessibilityIdentifier("main.\(["up", "right", "down", "left"][d.rawValue])")
        .accessibilityLabel(Text(dirName(d)))
    }

    private func dirName(_ d: Dir) -> LocalizedStringKey {
        switch d {
        case .up: "上へ"
        case .right: "右へ"
        case .down: "下へ"
        case .left: "左へ"
        }
    }

    private var bottomBar: some View {
        HStack(spacing: Theme.gapS) {
            Button { model.undo() } label: {
                Label("もどす", systemImage: "arrow.uturn.backward")
                    .font(Theme.label(15, weight: .bold))
                    .foregroundStyle(model.canUndo ? Theme.ink : Theme.snowDeep)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .snowSlab()
            }
            .buttonStyle(PressStyle())
            .disabled(!model.canUndo)
            .accessibilityIdentifier("main.undo")

            if model.canRewind {
                Button {
                    if app.canRewind {
                        app.useRewindTrial()
                        model.rewind()
                    } else {
                        app.showPaywall = true
                    }
                } label: {
                    Image(systemName: "backward.end.alt.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.blueDeep)
                        .frame(width: 50, height: 50)
                        .snowSlab(Theme.bluePaper)
                        .overlay(alignment: .topTrailing) {
                            if !app.isPro {
                                Text("PRO").font(.system(size: 8, weight: .black)).foregroundStyle(.white)
                                    .padding(.horizontal, 3).background(Capsule().fill(Theme.blueDeep)).offset(x: 4, y: -4)
                            }
                        }
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("main.rewind")
                .accessibilityLabel(Text("1 手番まきもどす"))
            }

            Button { model.endTurn() } label: {
                Text(model.turn == Rules.turns ? "最後の手番を終える" : "手番を終える")
                    .font(Theme.banner(19))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .snowSlab(model.flagThreats > 0 ? Theme.redDeep : Theme.red)
            }
            .buttonStyle(PressStyle())
            .disabled(model.flight != nil || model.state.finished)
            .accessibilityIdentifier("main.end")
        }
    }
}

/// 手番の印（5 つの雪の結晶。済んだ手番は塗る）
struct TurnPips: View {
    let turn: Int
    let finished: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 4) {
                ForEach(1...Rules.turns, id: \.self) { t in
                    let past = t < turn || finished
                    let now = t == turn && !finished
                    Image(systemName: past ? "snowflake" : "circle")
                        .font(.system(size: now ? 15 : 12, weight: .heavy))
                        .foregroundStyle(past ? Theme.skyDeep : now ? Theme.red : Theme.snowDeep)
                        .frame(width: 18, height: 18)
                }
            }
            Text("手番 \(min(turn, Rules.turns))/\(Rules.turns)")
                .font(Theme.number(12))
                .foregroundStyle(Theme.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 押すと 0.94 倍に縮み、離すと弾む
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: configuration.isPressed ? 0.9 : 0.55), value: configuration.isPressed)
    }
}

/// 結果：星 3 つの札と、次の一歩
struct ResultOverlay: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let model: BattleModel
    let newBest: Bool
    @State private var shown = false

    var body: some View {
        let s = model.state
        ZStack {
            Theme.ink.opacity(0.35).ignoresSafeArea()
            VStack(spacing: Theme.gapM) {
                Text(s.won ? "もちこたえた！" : "旗に当たった")
                    .font(Theme.banner(34))
                    .foregroundStyle(s.won ? Theme.red : Theme.danger)
                HStack(spacing: Theme.gapM) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < s.stars ? "star.fill" : "star")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(i < s.stars ? Theme.flag : Theme.snowDeep)
                            .scaleEffect(shown || model.calm ? 1 : 0.4)
                            .animation(.spring(response: 0.45, dampingFraction: 0.55).delay(Double(i) * 0.12), value: shown)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    goal(s.won, "旗が無傷")
                    goal(s.won && !s.kidHit, "味方が一度も当たらない")
                    goal(s.won && s.aliveCount == 0, "相手を全員倒す")
                }
                HStack(spacing: Theme.gapL) {
                    stat("\(model.downed)", "倒した")
                    stat("\(s.friendlyFire)", "当て合い")
                }
                if newBest && s.won {
                    Text("自己ベスト！").font(Theme.label(13, weight: .heavy)).foregroundStyle(Theme.flagDeep)
                }
                VStack(spacing: Theme.gapS) {
                    if s.won, let next = app.nextStage(after: model.stage) {
                        Button {
                            if app.options.isEphemeral { return }
                            app.path.removeLast()
                            app.open(next)
                        } label: {
                            Text(Catalog.isPro(next) && !app.isPro ? "第 \(next.id) 戦へ（Pro）" : "第 \(next.id) 戦へ")
                                .font(Theme.banner(20)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .snowSlab(Theme.red)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityIdentifier("main.next")
                    }
                    HStack(spacing: Theme.gapS) {
                        Button { model.restart() } label: {
                            Label("もう一度", systemImage: "arrow.counterclockwise")
                                .font(Theme.label(15, weight: .bold)).foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 46).snowSlab()
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityIdentifier("main.again")
                        if !s.won {
                            Button { model.undoLastTurn() } label: {
                                Label("最後の手番へ", systemImage: "arrow.uturn.backward")
                                    .font(Theme.label(15, weight: .bold)).foregroundStyle(Theme.ink)
                                    .frame(maxWidth: .infinity, minHeight: 46).snowSlab()
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityIdentifier("main.retryTurn")
                        } else {
                            Button {
                                if !app.options.isEphemeral, !app.path.isEmpty { app.path.removeLast() } else { dismiss() }
                            } label: {
                                Label("校庭へ", systemImage: "house.fill")
                                    .font(Theme.label(15, weight: .bold)).foregroundStyle(Theme.ink)
                                    .frame(maxWidth: .infinity, minHeight: 46).snowSlab()
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityIdentifier("main.home")
                        }
                    }
                }
            }
            .padding(Theme.gapXL)
            .frame(maxWidth: 380)
            .snowSlab(Theme.snow, radius: Theme.radiusL)
            .padding(Theme.gapL)
        }
        .onAppear { shown = true }
    }

    private func goal(_ ok: Bool, _ s: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? Theme.skyDeep : Theme.snowDeep)
            Text(s).font(Theme.label(15, weight: ok ? .bold : .regular)).foregroundStyle(ok ? Theme.ink : Theme.inkSoft)
        }
    }

    private func stat(_ v: String, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            Text(v).font(Theme.number(26)).foregroundStyle(Theme.ink)
            Text(label).font(Theme.label(12)).foregroundStyle(Theme.inkSoft)
        }
    }
}

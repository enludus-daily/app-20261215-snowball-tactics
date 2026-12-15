import SwiftUI

/// はじめの案内（3 ページ）。盤の見本つき。最後のページで不安を消す一文
struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var page: Int

    init(startPage: Int = 0) {
        _page = State(initialValue: startPage)
    }

    var body: some View {
        ZStack {
            Theme.background().ignoresSafeArea()
            VStack(spacing: Theme.gapL) {
                HStack {
                    Text("\(page + 1) / 3").font(Theme.number(14)).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    if page < 2 {
                        Button("とばす") { finish() }
                            .font(Theme.label(15, weight: .semibold))
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(.horizontal, 20)
                illustration
                    .frame(maxWidth: 360)
                    .padding(.horizontal, 24)
                VStack(alignment: .leading, spacing: 10) {
                    Text(title).font(Theme.banner(30)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(Theme.label(16, weight: .regular)).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            .id(page)
            .transition(.opacity.combined(with: .offset(x: 24)))
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                if page < 2 {
                    withAnimation(.easeOut(duration: 0.25)) { page += 1 }
                    Feel.shared.select()
                } else {
                    finish()
                }
            } label: {
                Text(page < 2 ? "次へ" : "第 1 戦へ")
                    .font(Theme.banner(21)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .snowSlab(Theme.red)
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .accessibilityIdentifier(page < 2 ? "main.onboarding.next" : "main.onboarding.start")
        }
    }

    private var title: LocalizedStringKey {
        switch page {
        case 0: "相手は、投げる先を先に見せる"
        case 1: "3 人で、旗を守る"
        default: "相手どうしに当てさせろ"
        }
    }

    private var detail: LocalizedStringKey {
        switch page {
        case 0: "青い帽子の子から伸びる弧が、次に投げる先。オレンジの弧は旗に当たる。こちらが動いてから、相手が予告どおりに投げる。5 手番もちこたえれば勝ち。"
        case 1: "投げる子は当てた相手を 1 マス押し出す。押す子は相手を押し、雪の壁を押すと転がって列ごと倒す。作る子は雪の壁を作る。1 手番に 1 人 1 回ずつ。"
        default: "相手を押して向きをずらせば、雪玉は相手に当たる。当たった味方は 1 手番休むだけ。旗に当たっても、最後の手番からやり直せる。記録はこの iPhone の中だけ。"
        }
    }

    @ViewBuilder
    private var illustration: some View {
        let stage = Catalog.stage(page == 0 ? 1 : ShotStage.play)
        let state: BattleState = {
            var s = stage.initial()
            if page >= 1 {
                for turn in stage.solution.prefix(page == 1 ? 1 : 2) {
                    for a in turn { s = s.applying(a) ?? s }
                    s = s.endingTurn().0
                }
            }
            return s
        }()
        BoardLayer(state: state, flag: stage.flag, hat: app.hat, selected: page == 1 ? .pusher : nil,
                   mode: .skill, showArcs: true)
            .aspectRatio(1, contentMode: .fit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func finish() {
        if app.options.isEphemeral { return }
        let first = app.progress.onboarded == false
        app.finishOnboarding()
        dismiss()
        if first, app.path.isEmpty { app.open(Catalog.stage(1)) }
    }
}

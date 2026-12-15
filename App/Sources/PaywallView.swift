import StoreKit
import SwiftUI

/// Pro（買い切り）。価値を感じた直後（無料の 10 戦目に勝った日・今日の一戦で星 3 の日）と、
/// PRO の陣地・まきもどす（お試し 1 回のあと）・鍵の帽子・設定から開く
struct PaywallView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var message: LocalizedStringKey?

    var body: some View {
        ZStack {
            Theme.background().ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gapL) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                                .frame(width: 38, height: 38).snowSlab(radius: 19)
                        }
                        .accessibilityLabel(Text("閉じる"))
                        .accessibilityIdentifier("paywall.close")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("冬休みを、もっと長く").font(Theme.banner(32)).foregroundStyle(Theme.ink)
                        Text("ゆきがっせん作戦 Pro").font(Theme.label(15, weight: .heavy)).foregroundStyle(Theme.red)
                    }
                    feature("flag.2.crossed.fill", "あと 20 の陣地（11〜30 戦）", "相手どうしの当て合いを読まないと星 3 が取れない戦（4 人の相手も）。どの戦も、解き手で星 3 が取れると確かめてある。")
                    feature("backward.end.alt.fill", "1 手番まきもどす", "相手が投げたあとでも、手番の始めにもどせる（1 戦に 1 回）。")
                    feature("paintpalette.fill", "帽子の色 4 つ", "赤のほかに、もみの緑・みかん色・ぶどう色。")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("今日の一戦と 1〜10 戦は、ずっと無料。").font(Theme.label(14, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("買い切り。月ごとの支払いはありません。家族で共有できます。")
                            .font(Theme.label(13, weight: .regular)).foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let message {
                        Text(message).font(Theme.label(14, weight: .bold)).foregroundStyle(Theme.redDeep)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button { app.isPro ? dismiss() : buy() } label: {
                        Label(app.isPro ? "Pro を使っています" : buyTitle, systemImage: app.isPro ? "checkmark" : "snowflake")
                            .font(Theme.banner(20)).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .snowSlab(Theme.red)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(busy)
                    .accessibilityIdentifier("main.buy")
                    Button("購入を復元") { restore() }
                        .font(Theme.label(14, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityIdentifier("paywall.restore")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .task { if app.store.loadState == .idle { await app.store.load() } }
    }

    private var product: Product? { app.store.products.first }

    private var buyTitle: LocalizedStringKey {
        if let product { return "\(product.displayPrice) で買う（1 回だけ）" }
        return "¥480 で買う（1 回だけ）"
    }

    private func feature(_ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).fill(Theme.blue))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.banner(18)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.label(14, weight: .regular)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snowSlab()
    }

    private func buy() {
        guard let product else {
            message = "いまは App Store につながりません。少しあとでもう一度。"
            return
        }
        busy = true
        Task {
            let outcome = await app.store.purchase(product)
            busy = false
            switch outcome {
            case .purchased:
                Feel.shared.play(.fanfare, volume: 0.8)
                Feel.shared.notify(.success)
                dismiss()
            case .pending: message = "承認を待っています。"
            case .cancelled: break
            case .failed: message = "買えませんでした。もう一度お試しください。"
            }
        }
    }

    private func restore() {
        Task {
            await app.store.restore()
            message = app.isPro ? "Pro をもどしました。" : "もどせる購入は見つかりませんでした。"
        }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            ZStack {
                Theme.background().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.gapL) {
                        section("音と振動") {
                            Toggle("効果音", isOn: $app.settings.sound)
                            Toggle("振動", isOn: $app.settings.haptics)
                        }
                        section("見え方") {
                            Toggle("相手の予告の弧を見せる", isOn: $app.settings.showArcs)
                            Text("消すと、相手の向きだけを読んで遊べます（上級者向け）。")
                                .font(Theme.label(12, weight: .regular)).foregroundStyle(Theme.inkSoft)
                        }
                        section("帽子の色") {
                            HStack(spacing: Theme.gapM) {
                                ForEach(HatColor.allCases, id: \.self) { h in
                                    Button { app.setHat(h) } label: {
                                        Circle().fill(Theme.hat(h).main)
                                            .frame(width: 40, height: 40)
                                            .overlay(Circle().stroke(Theme.ink, lineWidth: app.hat == h ? 3 : 0))
                                            .overlay {
                                                if h.isPro && !app.isPro {
                                                    Image(systemName: "lock.fill").font(.system(size: 13)).foregroundStyle(.white)
                                                }
                                            }
                                    }
                                    .accessibilityLabel(Text(hatName(h)))
                                }
                            }
                        }
                        section("Pro") {
                            Button(app.isPro ? "Pro を使っています" : "Pro について") { app.showSettings = false; app.showPaywall = true }
                            Button("購入を復元") { Task { await app.store.restore() } }
                        }
                        section("ほか") {
                            Button("はじめの案内をもう一度") {
                                app.showSettings = false
                                app.showOnboarding = true
                            }
                            Text("記録は、この iPhone の中だけに保存します。外へ送りません。")
                                .font(Theme.label(12, weight: .regular)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(Text("設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .tint(Theme.red)
    }

    private func hatName(_ h: HatColor) -> LocalizedStringKey {
        switch h {
        case .red: "赤"
        case .green: "もみの緑"
        case .orange: "みかん色"
        case .purple: "ぶどう色"
        }
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.gapM) {
            Text(title).font(Theme.banner(18)).foregroundStyle(Theme.ink)
            content()
                .font(Theme.label(15, weight: .medium))
                .foregroundStyle(Theme.ink)
        }
        .padding(Theme.gapM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .snowSlab()
    }
}

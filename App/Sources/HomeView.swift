import SwiftUI

/// 校庭（ホーム）：今日の一戦・積み上がる雪だるま・30 戦の陣地
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ZStack {
            Theme.background().ignoresSafeArea()
            if hSize == .regular {
                HStack(alignment: .top, spacing: Theme.gapXL) {
                    VStack(spacing: Theme.gapL) {
                        title
                        dailyCard
                        snowmen
                        Spacer(minLength: 0)
                        bottomButtons
                    }
                    .frame(width: 360)
                    ScrollView { fortMap.padding(.vertical, 4) }
                        .scrollIndicators(.hidden)
                }
                .padding(Theme.gapL)
            } else {
                ScrollView {
                    VStack(spacing: Theme.gapL) {
                        title
                        dailyCard
                        snowmen
                        fortMap
                    }
                    .padding(.horizontal, Theme.gapL)
                    .padding(.bottom, Theme.gapL)
                }
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .bottom) {
                    bottomButtons
                        .padding(.horizontal, Theme.gapL)
                        .padding(.top, Theme.gapS)
                        .padding(.bottom, 4)
                        .background(Theme.snowShade.opacity(0.92).ignoresSafeArea())
                }
            }
        }
    }

    private var title: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text("ゆきがっせん作戦")
                    .font(Theme.banner(32))
                    .foregroundStyle(Theme.ink)
                Text("予告を読んで、旗を守りぬけ")
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Button { app.showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .snowSlab(radius: 22)
            }
            .accessibilityLabel(Text("設定"))
            .accessibilityIdentifier("home.settings")
        }
        .padding(.top, Theme.gapS)
    }

    // MARK: 今日の一戦

    private var dailyCard: some View {
        let stage = app.dailyStage
        let today = app.progress.dailyBest[app.today] ?? 0
        let streak = app.progress.streak(today: app.today)
        return HStack(spacing: Theme.gapM) {
            BoardLayer(state: stage.initial(), flag: stage.flag, hat: app.hat, selected: nil, mode: .move, showArcs: true)
                .frame(width: 118, height: 118)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 6) {
                Text("今日の一戦")
                    .font(Theme.banner(22))
                    .foregroundStyle(Theme.red)
                Text("毎日かわる校庭。相手 \(stage.enemies.count) 人")
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.inkSoft)
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < today ? "star.fill" : "star")
                            .foregroundStyle(i < today ? Theme.flag : Theme.snowDeep)
                    }
                }
                .font(.system(size: 15, weight: .bold))
                Label(streak > 0 ? "続けて \(streak) 日" : "今日から続けよう", systemImage: "flame.fill")
                    .font(Theme.label(13, weight: .bold))
                    .foregroundStyle(streak > 0 ? Theme.danger : Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.gapM)
        .snowSlab(radius: Theme.radiusL)
        .contentShape(Rectangle())
        .onTapGesture { app.open(stage) }
    }

    // MARK: 積み上げ：星の数だけ雪だるま

    private var snowmen: some View {
        let stars = app.progress.totalStars
        return VStack(alignment: .leading, spacing: Theme.gapS) {
            HStack {
                Text("校庭の雪だるま")
                    .font(Theme.banner(18))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(stars) / 90")
                    .font(Theme.number(16))
                    .foregroundStyle(Theme.inkSoft)
            }
            SnowmanRow(count: stars, hat: Theme.hat(app.hat).main)
                .frame(height: 46)
            if stars == 0 {
                Text("星を 1 つ取るたびに、雪だるまが 1 体ふえます。")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.inkSoft)
            }
            HStack(spacing: Theme.gapL) {
                stat("\(app.progress.wins)", "勝った")
                stat("\(app.progress.downed)", "倒した")
                stat("\(app.progress.friendlyFire)", "当て合い")
            }
        }
        .padding(Theme.gapM)
        .snowSlab(radius: Theme.radiusL)
    }

    private func stat(_ v: String, _ l: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(Theme.number(22)).foregroundStyle(Theme.ink).contentTransition(.numericText())
            Text(l).font(Theme.label(11)).foregroundStyle(Theme.inkSoft)
        }
    }

    // MARK: 30 戦の陣地

    private var fortMap: some View {
        VStack(alignment: .leading, spacing: Theme.gapS) {
            HStack {
                Text("30 の陣地")
                    .font(Theme.banner(18))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if !app.isPro {
                    Button { app.showPaywall = true } label: {
                        Text("11〜30 は Pro")
                            .font(Theme.label(12, weight: .bold))
                            .foregroundStyle(Theme.blueDeep)
                    }
                }
            }
            if app.progress.best.isEmpty {
                Text("第 1 戦から。勝つと次の陣地が開きます。")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.inkSoft)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gapS), count: 5), spacing: Theme.gapS) {
                ForEach(Catalog.battles) { stage in fort(stage) }
            }
        }
    }

    private func fort(_ stage: Stage) -> some View {
        let stars = app.progress.best[stage.id] ?? 0
        let unlocked = app.progress.isUnlocked(stage.id)
        let pro = Catalog.isPro(stage) && !app.isPro
        let isNext = stage.id == app.progress.nextBattle(count: Catalog.battles.count)
        return Button { app.open(stage) } label: {
            VStack(spacing: 2) {
                Text("\(stage.id)")
                    .font(Theme.number(20))
                    .foregroundStyle(unlocked && !pro ? Theme.ink : Theme.snowDeep)
                if pro {
                    Text("PRO").font(.system(size: 9, weight: .black)).foregroundStyle(Theme.blueDeep)
                } else if !unlocked {
                    Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Theme.snowDeep)
                } else {
                    HStack(spacing: 1) {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: i < stars ? "star.fill" : "star")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(i < stars ? Theme.flag : Theme.snowDeep)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(FortShape().fill(isNext ? Theme.redPaper : (stars > 0 ? Theme.snowLit : Theme.snowShade)))
            .overlay(FortShape().stroke(isNext ? Theme.red : Theme.snowShadow, lineWidth: isNext ? 2 : 1.2))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text("第 \(stage.id) 戦、星 \(stars)"))
    }

    // MARK: 下の主なボタン

    private var bottomButtons: some View {
        HStack(spacing: Theme.gapS) {
            Button { app.open(app.dailyStage) } label: {
                Label("今日の一戦", systemImage: "sun.max.fill")
                    .font(Theme.label(15, weight: .bold))
                    .foregroundStyle(Theme.red)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .snowSlab()
            }
            .buttonStyle(PressStyle())
            .accessibilityIdentifier("main.daily")
            Button { app.open(app.nextBattle) } label: {
                Text("第 \(app.nextBattle.id) 戦へ")
                    .font(Theme.banner(21))
                    .foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .snowSlab(Theme.red)
            }
            .buttonStyle(PressStyle())
            .accessibilityIdentifier("main.play")
        }
    }
}

/// 雪の陣地の形（上が雪の壁のでこぼこ）
struct FortShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let bump = r.height * 0.14
        p.move(to: CGPoint(x: r.minX, y: r.maxY - 8))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + bump))
        let n = 4
        let w = r.width / CGFloat(n)
        for i in 0..<n {
            let x0 = r.minX + CGFloat(i) * w
            p.addQuadCurve(to: CGPoint(x: x0 + w, y: r.minY + bump), control: CGPoint(x: x0 + w / 2, y: r.minY - bump * 0.6))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 8))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 8, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 8, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - 8), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// 星の数だけ並ぶ雪だるま（多いときは小さく詰める。最大 45 体を描き、残りは数で）
struct SnowmanRow: View {
    let count: Int
    let hat: Color

    var body: some View {
        Canvas { ctx, size in
            let shown = min(count, 45)
            guard shown > 0 else {
                // 空：雪の山だけ
                ctx.fill(Path(ellipseIn: CGRect(x: 0, y: size.height - 12, width: size.width * 0.5, height: 12)), with: .color(Theme.snowShadow.opacity(0.6)))
                return
            }
            let w = min(size.height * 0.62, size.width / CGFloat(min(shown, 15)))
            let rows = Int(ceil(Double(shown) / 15))
            for i in 0..<shown {
                let row = i / 15, col = i % 15
                let s = w * (rows > 1 ? 0.8 : 1)
                let x = CGFloat(col) * w + CGFloat(row) * w * 0.4
                let y = size.height - s * 1.1 - CGFloat(row) * s * 0.35
                let body = CGRect(x: x + s * 0.1, y: y + s * 0.42, width: s * 0.8, height: s * 0.68)
                let head = CGRect(x: x + s * 0.24, y: y + s * 0.04, width: s * 0.52, height: s * 0.48)
                ctx.fill(Path(ellipseIn: body), with: .color(Theme.snowLit))
                ctx.stroke(Path(ellipseIn: body), with: .color(Theme.snowDeep), lineWidth: 1)
                ctx.fill(Path(ellipseIn: head), with: .color(Theme.snowLit))
                ctx.stroke(Path(ellipseIn: head), with: .color(Theme.snowDeep), lineWidth: 1)
                ctx.fill(Path(roundedRect: CGRect(x: head.minX + s * 0.04, y: head.minY - s * 0.06, width: head.width - s * 0.08, height: s * 0.16), cornerRadius: 2),
                         with: .color(i % 3 == 0 ? hat : (i % 3 == 1 ? Theme.blue : Theme.flag)))
                ctx.fill(Path(ellipseIn: CGRect(x: head.midX + s * 0.02, y: head.midY, width: s * 0.12, height: s * 0.06)), with: .color(Theme.danger))
            }
        }
        .accessibilityLabel(Text("雪だるま \(count) 体"))
    }
}

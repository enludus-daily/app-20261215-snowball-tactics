import SwiftUI

/// 雪の校庭の盤（斜め上から）。部品はすべて Canvas の自作。
/// 止まっている間は描き直さない。投げている間だけ TimelineView で雪玉を飛ばす。
struct BoardView: View {
    let model: BattleModel
    var hat: HatColor = .red
    var showArcs = true
    var interactive = true

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                BoardLayer(state: model.shown, flag: model.stage.flag, hat: hat,
                           selected: model.flight == nil ? model.selected : nil,
                           mode: model.mode, showArcs: showArcs && model.flight == nil)
                    .equatable()
                if let flight = model.flight {
                    TimelineView(.animation(paused: false)) { ctx in
                        FlightLayer(flight: flight, now: ctx.date)
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { v in
                guard interactive else { return }
                tap(at: v.location, side: side)
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilitySummary))
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private var accessibilitySummary: String {
        let s = model.state
        let threats = model.flagThreats
        return String(localized: "雪の校庭。手番 \(model.turn)/\(Rules.turns)。相手 \(s.aliveCount) 人。旗をねらう相手 \(threats) 人。")
    }

    private func tap(at p: CGPoint, side: CGFloat) {
        let cs = side / CGFloat(Rules.size)
        let c = Cell(x: Int(p.x / cs), y: Int(p.y / cs))
        guard c.inBounds else { return }
        let s = model.state
        if case .kid(let k) = s.occupant(c) {
            model.select(k)
            return
        }
        guard let k = model.selected else { return }
        let from = s.kids[k.rawValue]
        let dx = c.x - from.x, dy = c.y - from.y
        guard (dx == 0) != (dy == 0) else { return }
        let dir: Dir = dx > 0 ? .right : dx < 0 ? .left : dy > 0 ? .down : .up
        let dist = abs(dx) + abs(dy)
        if dist == 1 || (k == .thrower && model.mode == .skill) {
            model.act(dir)
        }
    }
}

/// 盤の絵（状態が同じなら描き直さない）
struct BoardLayer: View, Equatable {
    let state: BattleState
    let flag: Cell
    let hat: HatColor
    let selected: Kid?
    let mode: ActionKind
    let showArcs: Bool

    var body: some View {
        Canvas { ctx, size in
            let cs = size.width / CGFloat(Rules.size)
            Painter.field(&ctx, size: size, cs: cs)
            // 選んだ子の打てる所
            if let k = selected, state.canAct(k) {
                Painter.reach(&ctx, state: state, kid: k, mode: mode, cs: cs)
            }
            // 影 → 物（上の行から順に重ねる）
            for y in 0..<Rules.size {
                for x in 0..<Rules.size {
                    let c = Cell(x: x, y: y)
                    let r = Painter.rect(c, cs: cs)
                    guard let o = state.occupant(c) else { continue }
                    switch o {
                    case .wall: Painter.wall(&ctx, r)
                    case .flag: Painter.flag(&ctx, r, threatened: showArcs && threatened)
                    case .kid(let k):
                        Painter.kid(&ctx, r, kid: k, hat: Theme.hat(hat), resting: state.rest.contains(k),
                                    done: state.acted.contains(k), selected: selected == k)
                    case .enemy(let i):
                        if let e = state.enemies[i] {
                            Painter.enemy(&ctx, r, face: e.face, order: order(of: i))
                        }
                    }
                }
            }
            if showArcs {
                for i in state.enemies.indices {
                    guard let e = state.enemies[i], let target = state.throwTarget(i) else { continue }
                    Painter.arc(&ctx, from: e.cell, to: target.0, result: target.1, cs: cs)
                }
            }
        }
    }

    private var threatened: Bool {
        state.enemies.indices.contains { state.throwTarget($0)?.1 == .flag }
    }

    /// 生きている相手の中での投げる順（1 から）
    private func order(of i: Int) -> Int {
        state.enemies.prefix(i).filter { $0 != nil }.count + 1
    }
}

/// 投げている雪玉
struct FlightLayer: View {
    let flight: Flight
    let now: Date

    var body: some View {
        Canvas { ctx, size in
            let cs = size.width / CGFloat(Rules.size)
            let t = now.timeIntervalSince(flight.start) - Flight.lead
            for (i, e) in flight.events.enumerated() {
                let local = (t - Double(i) * Flight.perThrow) / (Flight.perThrow * 0.85)
                let a = Painter.center(e.from, cs: cs), b = Painter.center(e.to, cs: cs)
                if local >= 0 && local <= 1 {
                    let p = Painter.arcPoint(a, b, lift: Painter.lift(a, b, cs: cs), t: local)
                    let r = cs * 0.13
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.9, y: Painter.lerp(a.y, b.y, local) + cs * 0.2 - r * 0.35, width: r * 1.8, height: r * 0.7)),
                             with: .color(Theme.snowDeep.opacity(0.35)))
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Theme.snowLit))
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Theme.snowDeep), lineWidth: 1.2)
                } else if local > 1 && local < 2.2 {
                    // 当たって砕けた雪の粒（固定の向き）
                    let k = (local - 1) / 1.2
                    let color: Color = e.result == .flag ? Theme.danger : Theme.snowLit
                    for j in 0..<8 {
                        let ang = Double(j) / 8 * 2 * .pi + 0.3
                        let d = cs * (0.12 + 0.32 * k)
                        let pr = cs * 0.06 * (1 - k)
                        let px = b.x + cos(ang) * d, py = b.y + sin(ang) * d * 0.7 - cs * 0.1
                        ctx.fill(Path(ellipseIn: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)), with: .color(color.opacity(1 - k)))
                        ctx.stroke(Path(ellipseIn: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)), with: .color(Theme.snowDeep.opacity(0.6 * (1 - k))), lineWidth: 0.8)
                    }
                }
            }
        }
    }
}

/// 盤の部品の描き方
enum Painter {
    static func rect(_ c: Cell, cs: CGFloat) -> CGRect {
        CGRect(x: CGFloat(c.x) * cs, y: CGFloat(c.y) * cs, width: cs, height: cs)
    }
    static func center(_ c: Cell, cs: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(c.x) + 0.5) * cs, y: (CGFloat(c.y) + 0.5) * cs)
    }
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
    static func lift(_ a: CGPoint, _ b: CGPoint, cs: CGFloat) -> CGFloat {
        let d = hypot(b.x - a.x, b.y - a.y)
        return min(cs * 1.4, cs * 0.35 + d * 0.28)
    }
    /// 弧の上の点（画面の上にふくらむ放物線）
    static func arcPoint(_ a: CGPoint, _ b: CGPoint, lift: CGFloat, t: Double) -> CGPoint {
        let bump = CGFloat(4 * t * (1 - t))
        // 縦に投げるときは、横にもふくらませて弧に見せる（斜め上からの視点）
        let side = abs(b.x - a.x) < 1 ? lift * 0.45 * bump : 0
        let x = lerp(a.x, b.x, t) + side
        let y = lerp(a.y, b.y, t) - (abs(b.x - a.x) < 1 ? lift * 0.15 : lift) * bump
        return CGPoint(x: x, y: y)
    }

    // MARK: 地

    static func field(_ ctx: inout GraphicsContext, size: CGSize, cs: CGFloat) {
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(roundedRect: full, cornerRadius: cs * 0.28), with: .linearGradient(
            Gradient(colors: [Theme.snowLit, Theme.snow, Theme.snowShade]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        // 校庭のライン（うすい青の線で、マスの区切りを踏み固めた雪の溝のように）
        var grid = Path()
        for i in 1..<Rules.size {
            let p = CGFloat(i) * cs
            grid.move(to: CGPoint(x: p, y: cs * 0.12)); grid.addLine(to: CGPoint(x: p, y: size.height - cs * 0.12))
            grid.move(to: CGPoint(x: cs * 0.12, y: p)); grid.addLine(to: CGPoint(x: size.width - cs * 0.12, y: p))
        }
        ctx.stroke(grid, with: .color(Theme.snowShadow.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [cs * 0.08, cs * 0.06]))
        // 雪のでこぼこ（固定の位置）
        var seed: UInt32 = 7_919
        for _ in 0..<46 {
            seed = seed &* 1_103_515_245 &+ 12_345
            let x = CGFloat(seed % 10_000) / 10_000 * size.width
            seed = seed &* 1_103_515_245 &+ 12_345
            let y = CGFloat(seed % 10_000) / 10_000 * size.height
            seed = seed &* 1_103_515_245 &+ 12_345
            let w = cs * (0.12 + CGFloat(seed % 100) / 100 * 0.22)
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: w * 0.32)), with: .color(Theme.snowShadow.opacity(0.32)))
        }
        ctx.stroke(Path(roundedRect: full.insetBy(dx: 1, dy: 1), cornerRadius: cs * 0.28), with: .color(Theme.snowShadow), lineWidth: 2)
    }

    static func groundShadow(_ ctx: inout GraphicsContext, _ r: CGRect, width: CGFloat = 0.74) {
        let w = r.width * width
        ctx.fill(Path(ellipseIn: CGRect(x: r.midX - w / 2 + r.width * 0.05, y: r.maxY - r.height * 0.24, width: w, height: r.height * 0.2)),
                 with: .color(Theme.snowDeep.opacity(0.38)))
    }

    /// 打てる所：移動は足あと、技は手の種類の印
    static func reach(_ ctx: inout GraphicsContext, state: BattleState, kid: Kid, mode: ActionKind, cs: CGFloat) {
        let from = state.kids[kid.rawValue]
        for d in Dir.allCases {
            guard let after = state.applying(Action(kid: kid, kind: mode, dir: d)) else { continue }
            var target = from.moved(d)
            if kid == .thrower && mode == .skill {
                // はじめに当たる相手のマス
                var c = from
                while true {
                    c = c.moved(d)
                    if state.occupant(c) != nil || !c.inBounds { break }
                }
                target = c
            }
            let r = rect(target, cs: cs).insetBy(dx: cs * 0.06, dy: cs * 0.06)
            if mode == .move {
                ctx.fill(Path(roundedRect: r, cornerRadius: cs * 0.18), with: .color(Theme.sky.opacity(0.35)))
                // 足あと 2 つ
                let c = center(target, cs: cs)
                for (ox, oy) in [(-0.1, 0.06), (0.1, -0.06)] {
                    let fr = CGRect(x: c.x + cs * ox - cs * 0.05, y: c.y + cs * oy - cs * 0.08, width: cs * 0.1, height: cs * 0.16)
                    ctx.fill(Path(ellipseIn: fr), with: .color(Theme.skyDeep.opacity(0.55)))
                }
            } else {
                ctx.stroke(Path(roundedRect: r, cornerRadius: cs * 0.18), with: .color(Theme.red.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 2.5, dash: [cs * 0.1, cs * 0.06]))
                if kid == .builder {
                    // 作る所に、うすい壁の影
                    ctx.fill(Path(roundedRect: r.insetBy(dx: cs * 0.1, dy: cs * 0.1), cornerRadius: cs * 0.14), with: .color(Theme.snowShadow.opacity(0.5)))
                }
                _ = after
            }
        }
    }

    // MARK: 物

    /// 雪の壁：丸みのある雪のブロック（上の面が明るく、手前の面に影とれんがの目）
    static func wall(_ ctx: inout GraphicsContext, _ r: CGRect) {
        groundShadow(&ctx, r, width: 0.92)
        let body = CGRect(x: r.minX + r.width * 0.07, y: r.minY + r.height * 0.18, width: r.width * 0.86, height: r.height * 0.72)
        ctx.fill(Path(roundedRect: body, cornerRadius: r.width * 0.16), with: .color(Theme.snowShadow))
        let top = CGRect(x: body.minX, y: body.minY, width: body.width, height: body.height * 0.62)
        ctx.fill(Path(roundedRect: top, cornerRadius: r.width * 0.16), with: .linearGradient(
            Gradient(colors: [Theme.snowLit, Theme.snowShade]), startPoint: CGPoint(x: top.minX, y: top.minY), endPoint: CGPoint(x: top.maxX, y: top.maxY)))
        var seams = Path()
        let y1 = body.minY + body.height * 0.62
        seams.move(to: CGPoint(x: body.minX + 3, y: y1)); seams.addLine(to: CGPoint(x: body.maxX - 3, y: y1))
        seams.move(to: CGPoint(x: body.midX, y: y1)); seams.addLine(to: CGPoint(x: body.midX, y: body.maxY - 2))
        seams.move(to: CGPoint(x: body.minX + body.width * 0.3, y: body.minY + body.height * 0.3))
        seams.addLine(to: CGPoint(x: body.minX + body.width * 0.3, y: y1))
        seams.move(to: CGPoint(x: body.minX + body.width * 0.72, y: body.minY + body.height * 0.3))
        seams.addLine(to: CGPoint(x: body.minX + body.width * 0.72, y: y1))
        seams.move(to: CGPoint(x: body.minX + 3, y: body.minY + body.height * 0.3))
        seams.addLine(to: CGPoint(x: body.maxX - 3, y: body.minY + body.height * 0.3))
        ctx.stroke(seams, with: .color(Theme.snowDeep.opacity(0.55)), lineWidth: 1.2)
        ctx.stroke(Path(roundedRect: body, cornerRadius: r.width * 0.16), with: .color(Theme.snowDeep), lineWidth: 1.4)
    }

    /// 旗：木の棒に黄色の布、根元に雪の山
    static func flag(_ ctx: inout GraphicsContext, _ r: CGRect, threatened: Bool) {
        if threatened {
            let ring = r.insetBy(dx: r.width * 0.02, dy: r.height * 0.02)
            ctx.fill(Path(ellipseIn: ring), with: .color(Theme.danger.opacity(0.16)))
            ctx.stroke(Path(ellipseIn: ring), with: .color(Theme.danger), style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))
        }
        groundShadow(&ctx, r, width: 0.62)
        let mound = CGRect(x: r.minX + r.width * 0.2, y: r.minY + r.height * 0.7, width: r.width * 0.6, height: r.height * 0.2)
        ctx.fill(Path(ellipseIn: mound), with: .color(Theme.snowLit))
        ctx.stroke(Path(ellipseIn: mound), with: .color(Theme.snowDeep), lineWidth: 1.2)
        let pole = CGRect(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.08, width: r.width * 0.07, height: r.height * 0.7)
        ctx.fill(Path(roundedRect: pole, cornerRadius: 2), with: .color(Theme.wood))
        ctx.stroke(Path(roundedRect: pole, cornerRadius: 2), with: .color(Theme.woodDeep), lineWidth: 1)
        var cloth = Path()
        let x0 = pole.maxX, y0 = r.minY + r.height * 0.1
        cloth.move(to: CGPoint(x: x0, y: y0))
        cloth.addQuadCurve(to: CGPoint(x: x0 + r.width * 0.42, y: y0 + r.height * 0.05), control: CGPoint(x: x0 + r.width * 0.2, y: y0 - r.height * 0.06))
        cloth.addLine(to: CGPoint(x: x0 + r.width * 0.4, y: y0 + r.height * 0.36))
        cloth.addQuadCurve(to: CGPoint(x: x0, y: y0 + r.height * 0.34), control: CGPoint(x: x0 + r.width * 0.2, y: y0 + r.height * 0.26))
        cloth.closeSubpath()
        ctx.fill(cloth, with: .color(Theme.flag))
        ctx.stroke(cloth, with: .color(Theme.flagDeep), lineWidth: 1.4)
        // 布の星
        let sc = CGPoint(x: x0 + r.width * 0.2, y: y0 + r.height * 0.16)
        ctx.fill(star(center: sc, r: r.width * 0.07), with: .color(Theme.snowLit))
        if threatened {
            let b = CGRect(x: r.maxX - r.width * 0.3, y: r.minY + r.height * 0.52, width: r.width * 0.28, height: r.width * 0.28)
            ctx.fill(Path(ellipseIn: b), with: .color(Theme.danger))
            ctx.draw(Text("!").font(.system(size: r.width * 0.2, weight: .black)).foregroundStyle(Color.white), at: CGPoint(x: b.midX, y: b.midY))
        }
    }

    static func star(center c: CGPoint, r: CGFloat) -> Path {
        var p = Path()
        for i in 0..<10 {
            let ang = Double(i) / 10 * 2 * .pi - .pi / 2
            let rr = i % 2 == 0 ? r : r * 0.45
            let pt = CGPoint(x: c.x + cos(ang) * rr, y: c.y + sin(ang) * rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    /// 子ども（こちら）：コート・顔・ニット帽とぼんぼり・マフラー。役ごとの持ち物
    static func kid(_ ctx: inout GraphicsContext, _ r: CGRect, kid: Kid, hat: (main: Color, deep: Color),
                    resting: Bool, done: Bool, selected: Bool) {
        if selected {
            let ring = CGRect(x: r.minX + r.width * 0.08, y: r.maxY - r.height * 0.3, width: r.width * 0.84, height: r.height * 0.26)
            ctx.fill(Path(ellipseIn: ring), with: .color(hat.main.opacity(0.22)))
            ctx.stroke(Path(ellipseIn: ring), with: .color(hat.main), lineWidth: 2.5)
        }
        groundShadow(&ctx, r)
        var g = ctx
        if resting || done { g.opacity = resting ? 0.55 : 0.8 }
        person(&g, r, coat: hat.main, coatDeep: hat.deep, hat: hat.main, hatDeep: hat.deep, scarf: Theme.flag)
        let hand = CGPoint(x: r.minX + r.width * 0.8, y: r.minY + r.height * 0.6)
        switch kid {
        case .thrower:
            // 手に雪玉
            let b = CGRect(x: hand.x - r.width * 0.09, y: hand.y - r.width * 0.12, width: r.width * 0.18, height: r.width * 0.18)
            g.fill(Path(ellipseIn: b), with: .color(Theme.snowLit))
            g.stroke(Path(ellipseIn: b), with: .color(Theme.snowDeep), lineWidth: 1.2)
        case .pusher:
            // 前に出した大きな手袋 2 つ
            for oy in [-0.06, 0.06] {
                let m = CGRect(x: hand.x - r.width * 0.06, y: hand.y + r.height * oy - r.width * 0.07, width: r.width * 0.15, height: r.width * 0.13)
                g.fill(Path(roundedRect: m, cornerRadius: r.width * 0.05), with: .color(Theme.flag))
                g.stroke(Path(roundedRect: m, cornerRadius: r.width * 0.05), with: .color(Theme.woodDeep), lineWidth: 1)
            }
        case .builder:
            // 雪を固めるバケツ
            var bucket = Path()
            bucket.move(to: CGPoint(x: hand.x - r.width * 0.1, y: hand.y - r.height * 0.06))
            bucket.addLine(to: CGPoint(x: hand.x + r.width * 0.1, y: hand.y - r.height * 0.06))
            bucket.addLine(to: CGPoint(x: hand.x + r.width * 0.07, y: hand.y + r.height * 0.12))
            bucket.addLine(to: CGPoint(x: hand.x - r.width * 0.07, y: hand.y + r.height * 0.12))
            bucket.closeSubpath()
            g.fill(bucket, with: .color(Theme.flag))
            g.stroke(bucket, with: .color(Theme.flagDeep), lineWidth: 1.2)
        }
        if resting {
            // 頭に雪がのって休み
            let splat = CGRect(x: r.minX + r.width * 0.3, y: r.minY + r.height * 0.02, width: r.width * 0.4, height: r.height * 0.16)
            ctx.fill(Path(ellipseIn: splat), with: .color(Theme.snowLit))
            ctx.stroke(Path(ellipseIn: splat), with: .color(Theme.snowDeep), lineWidth: 1)
            ctx.draw(Text("zz").font(.system(size: r.width * 0.16, weight: .heavy).italic()).foregroundStyle(Theme.skyDeep),
                     at: CGPoint(x: r.maxX - r.width * 0.14, y: r.minY + r.height * 0.14))
        }
    }

    /// 相手：青のニット帽。向いている方に雪玉をかまえる。投げる順の番号
    static func enemy(_ ctx: inout GraphicsContext, _ r: CGRect, face: Dir, order: Int) {
        groundShadow(&ctx, r)
        person(&ctx, r, coat: Theme.blue, coatDeep: Theme.blueDeep, hat: Theme.blue, hatDeep: Theme.blueDeep, scarf: Theme.snowLit)
        // かまえた雪玉（向いている方の端）
        let c = CGPoint(x: r.midX + CGFloat(face.dx) * r.width * 0.34, y: r.minY + r.height * 0.55 + CGFloat(face.dy) * r.height * 0.28)
        let b = CGRect(x: c.x - r.width * 0.1, y: c.y - r.width * 0.1, width: r.width * 0.2, height: r.width * 0.2)
        ctx.fill(Path(ellipseIn: b), with: .color(Theme.snowLit))
        ctx.stroke(Path(ellipseIn: b), with: .color(Theme.blueDeep), lineWidth: 1.4)
        // 番号の札
        let tag = CGRect(x: r.minX + r.width * 0.02, y: r.minY + r.height * 0.02, width: r.width * 0.3, height: r.width * 0.3)
        ctx.fill(Path(ellipseIn: tag), with: .color(Theme.blueDeep))
        ctx.stroke(Path(ellipseIn: tag), with: .color(Theme.snowLit), lineWidth: 1.5)
        ctx.draw(Text("\(order)").font(.system(size: r.width * 0.19, weight: .black).monospacedDigit()).foregroundStyle(Color.white),
                 at: CGPoint(x: tag.midX, y: tag.midY))
    }

    /// 人の形（斜め上から：丸い体・顔・帽子とぼんぼり・マフラー）
    static func person(_ ctx: inout GraphicsContext, _ r: CGRect, coat: Color, coatDeep: Color, hat: Color, hatDeep: Color, scarf: Color) {
        let body = CGRect(x: r.minX + r.width * 0.22, y: r.minY + r.height * 0.42, width: r.width * 0.56, height: r.height * 0.44)
        ctx.fill(Path(roundedRect: body, cornerRadius: r.width * 0.22), with: .color(coat))
        ctx.stroke(Path(roundedRect: body, cornerRadius: r.width * 0.22), with: .color(coatDeep), lineWidth: 1.4)
        // 長ぐつ
        for ox in [0.3, 0.52] {
            let boot = CGRect(x: r.minX + r.width * ox, y: body.maxY - r.height * 0.05, width: r.width * 0.18, height: r.height * 0.1)
            ctx.fill(Path(roundedRect: boot, cornerRadius: 3), with: .color(Theme.ink))
        }
        let face = CGRect(x: r.minX + r.width * 0.27, y: r.minY + r.height * 0.16, width: r.width * 0.46, height: r.width * 0.42)
        ctx.fill(Path(ellipseIn: face), with: .color(Theme.skin))
        ctx.stroke(Path(ellipseIn: face), with: .color(Theme.woodDeep.opacity(0.5)), lineWidth: 1)
        // ほお・目
        for ox in [0.36, 0.58] {
            ctx.fill(Path(ellipseIn: CGRect(x: r.minX + r.width * ox, y: face.minY + face.height * 0.48, width: r.width * 0.05, height: r.width * 0.06)),
                     with: .color(Theme.ink))
            ctx.fill(Path(ellipseIn: CGRect(x: r.minX + r.width * (ox - 0.04), y: face.minY + face.height * 0.66, width: r.width * 0.1, height: r.width * 0.05)),
                     with: .color(Theme.red.opacity(0.35)))
        }
        // ニット帽（半円）＋ふち＋ぼんぼり
        var cap = Path()
        cap.addArc(center: CGPoint(x: face.midX, y: face.minY + face.height * 0.42), radius: face.width * 0.54,
                   startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        cap.closeSubpath()
        ctx.fill(cap, with: .color(hat))
        ctx.stroke(cap, with: .color(hatDeep), lineWidth: 1.4)
        let brim = CGRect(x: face.minX - face.width * 0.06, y: face.minY + face.height * 0.32, width: face.width * 1.12, height: face.height * 0.2)
        ctx.fill(Path(roundedRect: brim, cornerRadius: brim.height / 2), with: .color(hatDeep))
        // うね（縦の線）
        var ribs = Path()
        for i in 1..<5 {
            let x = brim.minX + brim.width * CGFloat(i) / 5
            ribs.move(to: CGPoint(x: x, y: brim.minY + 2)); ribs.addLine(to: CGPoint(x: x, y: brim.maxY - 2))
        }
        ctx.stroke(ribs, with: .color(hat.opacity(0.9)), lineWidth: 1)
        let pom = CGRect(x: face.midX - r.width * 0.08, y: face.minY - face.height * 0.28, width: r.width * 0.16, height: r.width * 0.16)
        ctx.fill(Path(ellipseIn: pom), with: .color(Theme.snowLit))
        ctx.stroke(Path(ellipseIn: pom), with: .color(hatDeep), lineWidth: 1.2)
        // マフラー
        let sc = CGRect(x: body.minX + r.width * 0.02, y: body.minY - r.height * 0.02, width: body.width - r.width * 0.04, height: r.height * 0.09)
        ctx.fill(Path(roundedRect: sc, cornerRadius: sc.height / 2), with: .color(scarf))
        ctx.stroke(Path(roundedRect: sc, cornerRadius: sc.height / 2), with: .color(coatDeep.opacity(0.6)), lineWidth: 1)
        let tail = CGRect(x: body.minX + body.width * 0.62, y: sc.maxY - 2, width: r.width * 0.1, height: r.height * 0.14)
        ctx.fill(Path(roundedRect: tail, cornerRadius: 3), with: .color(scarf))
    }

    /// 予告の弧の矢印。投げ先のマスには小さな的の印だけ（マスを塗らない）
    static func arc(_ ctx: inout GraphicsContext, from: Cell, to: Cell, result: ThrowResult, cs: CGFloat) {
        let a0 = center(from, cs: cs)
        var b = center(to, cs: cs)
        if result == .miss {
            // 外へ抜ける：盤の端まで
            let dx = to.x - from.x, dy = to.y - from.y
            b.x += CGFloat(dx.signum()) * cs * 0.45
            b.y += CGFloat(dy.signum()) * cs * 0.45
        }
        let a = CGPoint(x: a0.x, y: a0.y - cs * 0.05)
        let lf = Painter.lift(a, b, cs: cs)
        let color: Color
        let width: CGFloat
        switch result {
        case .flag: color = Theme.danger; width = 3.4
        case .kid: color = Theme.red; width = 2.6
        case .enemy: color = Theme.blueDeep; width = 2.6
        case .wall: color = Theme.skyDeep; width = 2.2
        case .miss: color = Theme.snowDeep; width = 1.8
        }
        var path = Path()
        path.move(to: a)
        let steps = 18
        for i in 1...steps {
            path.addLine(to: arcPoint(a, b, lift: lf, t: Double(i) / Double(steps) * 0.92))
        }
        // 白いふちで、雪の上でも読める
        ctx.stroke(path, with: .color(Color.white.opacity(0.9)), style: StrokeStyle(lineWidth: width + 3, lineCap: .round))
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: result == .miss ? [4, 5] : [cs * 0.12, cs * 0.06]))
        // 矢じり
        let p1 = arcPoint(a, b, lift: lf, t: 0.86), p2 = arcPoint(a, b, lift: lf, t: 0.94)
        let ang = atan2(p2.y - p1.y, p2.x - p1.x)
        let L = cs * 0.16
        var head = Path()
        head.move(to: p2)
        head.addLine(to: CGPoint(x: p2.x - cos(ang - 0.5) * L, y: p2.y - sin(ang - 0.5) * L))
        head.addLine(to: CGPoint(x: p2.x - cos(ang + 0.5) * L, y: p2.y - sin(ang + 0.5) * L))
        head.closeSubpath()
        ctx.fill(head, with: .color(color))
        guard result != .miss else { return }
        // 的の印（投げ先のマスの下の方に小さく）
        let tc = CGPoint(x: b.x, y: b.y + cs * 0.3)
        for (k, rr) in [0.17, 0.1, 0.035].enumerated() {
            let e = CGRect(x: tc.x - cs * rr, y: tc.y - cs * rr * 0.55, width: cs * rr * 2, height: cs * rr * 1.1)
            if k == 2 { ctx.fill(Path(ellipseIn: e), with: .color(color)) } else {
                ctx.stroke(Path(ellipseIn: e), with: .color(color), lineWidth: 2)
            }
        }
    }
}

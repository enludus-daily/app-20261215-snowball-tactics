import AVFoundation
import UIKit

/// 手応えの音（その場で作る短い音。外の音源は使わない）と振動。
/// 音量の段階：選ぶ 0.35・歩く 0.45・技 0.6・当たる 0.7・旗 0.85・勝つ 0.8
@MainActor
final class Feel {
    static let shared = Feel()

    enum Sound: CaseIterable {
        /// 子を選ぶ・雪を踏む（さく）
        case crunch
        /// 雪玉を投げる（ひゅっ）
        case whoosh
        /// 雪玉が当たって砕ける（ぼすっ）
        case splat
        /// 壁を作る（ぽんぽん）
        case pat
        /// 押す（ぐっ）
        case shove
        /// 雪玉が転がる（ごろごろ）
        case roll
        /// 旗に当たった（笛）
        case whistle
        /// 5 手番もちこたえた（4 音）
        case fanfare
    }

    var soundOn = true
    var hapticsOn = true
    /// 撮影・UI テストでは鳴らさない
    var allowed = true

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private var next = 0
    private var started = false
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)

    private init() {}

    private func start() {
        guard !started, let format else { return }
        started = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<5 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        for s in Sound.allCases { buffers[s] = Self.make(s, format: format) }
        try? engine.start()
    }

    func play(_ sound: Sound, volume: Float = 0.6) {
        guard allowed, soundOn else { return }
        start()
        guard engine.isRunning, let buffer = buffers[sound], !players.isEmpty else { return }
        let p = players[next % players.count]
        next += 1
        p.volume = volume
        p.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !p.isPlaying { p.play() }
    }

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat = 1) {
        guard allowed, hapticsOn else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: max(0.2, min(1, intensity)))
    }

    func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard allowed, hapticsOn else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    func select() {
        guard allowed, hapticsOn else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private static func make(_ s: Sound, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let length: Double = switch s {
        case .crunch: 0.08
        case .whoosh: 0.22
        case .splat: 0.2
        case .pat: 0.26
        case .shove: 0.16
        case .roll: 0.6
        case .whistle: 0.55
        case .fanfare: 1.0
        }
        let frames = AVAudioFrameCount(rate * length)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = frames
        var seed: UInt32 = 31_415
        func noise() -> Float {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed >> 8) / Float(1 << 24) * 2 - 1
        }
        var low: Float = 0
        var band: Float = 0
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            let u = t / length
            var v: Float = 0
            switch s {
            case .crunch:
                // 雪を踏む：高めのざらつき
                band += (noise() - band) * 0.55
                v = band * Float(exp(-t * 45)) * 0.7
            case .whoosh:
                // 空気を切る：うすい雑音が山なりに
                low += (noise() - low) * Float(0.08 + 0.25 * u)
                v = low * Float(sin(u * .pi)) * 1.4
            case .splat:
                // 雪が砕ける：低い雑音のはじけ
                low += (noise() - low) * 0.22
                v = low * Float(exp(-t * 22)) * 1.5 + Float(sin(2 * .pi * 110 * t) * exp(-t * 35)) * 0.3
            case .pat:
                // 手で 2 回たたいて固める
                let local = t < 0.12 ? t : t - 0.13
                low += (noise() - low) * 0.3
                v = local >= 0 ? low * Float(exp(-local * 60)) * 1.3 : 0
            case .shove:
                v = Float(sin(2 * .pi * (150 - 60 * u) * t)) * Float(exp(-t * 18)) * 0.6
            case .roll:
                // 転がる：低いうなりが細かくゆれる
                low += (noise() - low) * 0.05
                v = low * Float(2.2 + 0.8 * sin(2 * .pi * 18 * t)) * Float(sin(u * .pi))
            case .whistle:
                // 審判の笛（トリル）
                let f = 2_300 + 120 * sin(2 * .pi * 28 * t)
                v = Float(sin(2 * .pi * f * t)) * Float(min(1, u * 12) * (1 - u)) * 0.22
            case .fanfare:
                // ド・ミ・ソ・ド（鈴のような明るい 4 音）
                let notes: [Double] = [523.25, 659.25, 783.99, 1_046.5]
                let idx = min(3, Int(t / 0.16))
                let lt = t - Double(idx) * 0.16
                let f = notes[idx]
                let env = exp(-lt * (idx == 3 ? 3.5 : 9))
                v = Float((sin(2 * .pi * f * lt) + 0.3 * sin(2 * .pi * f * 2 * lt)) * env) * 0.32
            }
            data[i] = max(-1, min(1, v))
        }
        return buf
    }
}

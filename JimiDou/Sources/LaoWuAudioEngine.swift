import AVFoundation
import Foundation

/// Hybrid iOS Audio Engine:
/// - Plays bundled .m4a/.wav voice clips if present, with procedural cat-meow/hiss synthesis fallback
/// - Pre-synthesizes fighting SFX (hit, slam, parry, dash, truck horn, retreat) into AVAudioPCMBuffer
/// - Looping procedural battle BGM
final class LaoWuAudioEngine {
    private let sampleRate: Double = 22050
    private let engine = AVAudioEngine()
    private let sfxPlayer = AVAudioPlayerNode()
    private let bgmPlayer = AVAudioPlayerNode()
    private var voicePlayers: [AVAudioPlayer] = []
    private let format: AVAudioFormat

    private(set) var isMuted: Bool = false
    private var inBattle: Bool = false

    private var bufHitLight: AVAudioPCMBuffer?
    private var bufHitHeavy: AVAudioPCMBuffer?
    private var bufSlam: AVAudioPCMBuffer?
    private var bufDash: AVAudioPCMBuffer?
    private var bufParry: AVAudioPCMBuffer?
    private var bufHorn: AVAudioPCMBuffer?
    private var bufRetreat: AVAudioPCMBuffer?
    private var bufBgm: AVAudioPCMBuffer?
    private var bufVoiceFallback: AVAudioPCMBuffer?

    init() {
        format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!
        setupAudioSession()
        engine.attach(sfxPlayer)
        engine.attach(bgmPlayer)
        engine.connect(sfxPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(bgmPlayer, to: engine.mainMixerNode, format: format)
        try? engine.start()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.buildBuffers()
        }
    }

    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func buildBuffers() {
        bufHitLight = makeBuffer(synthHitLight())
        bufHitHeavy = makeBuffer(synthHitHeavy())
        bufSlam = makeBuffer(synthGroundSlam())
        bufDash = makeBuffer(synthDash())
        bufParry = makeBuffer(synthParry())
        bufHorn = makeBuffer(synthTruckHorn())
        bufRetreat = makeBuffer(synthRetreat())
        bufVoiceFallback = makeBuffer(synthMeow())
        bufBgm = makeBuffer(synthBgm())
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.inBattle && !self.isMuted else { return }
            self.startBgmLoop()
        }
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buf.frameLength = AVAudioFrameCount(samples.count)
        if let ch = buf.floatChannelData?[0] {
            for i in 0..<samples.count { ch[i] = samples[i] }
        }
        return buf
    }

    private func playBuf(_ buf: AVAudioPCMBuffer?) {
        guard !isMuted, let buf = buf else { return }
        if !engine.isRunning { try? engine.start() }
        if !sfxPlayer.isPlaying { sfxPlayer.play() }
        sfxPlayer.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
    }

    private func playBundledVoice(_ name: String, rate: Float) {
        guard !isMuted else { return }
        let exts = ["m4a", "wav", "mp3", "caf"]
        for ext in exts {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let p = try? AVAudioPlayer(contentsOf: url) {
                p.enableRate = true
                p.rate = max(0.65, min(1.45, rate))
                p.prepareToPlay()
                p.play()
                voicePlayers.removeAll { !$0.isPlaying }
                voicePlayers.append(p)
                return
            }
        }
        playBuf(bufVoiceFallback)
    }

    func setBattleBgmActive(_ active: Bool) {
        inBattle = active
        if active && !isMuted { startBgmLoop() }
        else { bgmPlayer.stop() }
    }

    func toggleMute() {
        isMuted.toggle()
        if isMuted {
            bgmPlayer.stop()
            sfxPlayer.stop()
            voicePlayers.forEach { $0.stop() }
        } else if inBattle {
            startBgmLoop()
        }
    }

    func onPause() { bgmPlayer.pause() }
    func onResume() { if inBattle && !isMuted { startBgmLoop() } }

    private func startBgmLoop() {
        guard let buf = bufBgm, !isMuted else { return }
        if !engine.isRunning { try? engine.start() }
        if !bgmPlayer.isPlaying {
            bgmPlayer.scheduleBuffer(buf, at: nil, options: .loops, completionHandler: nil)
            bgmPlayer.play()
        }
    }

    func playLaoWu(pitchMult: Float, power: Float) {
        playBundledVoice(power >= 0.52 ? "vo_laowu_long" : "vo_laowu_short", rate: pitchMult)
    }
    func playSlamVoice(pitchMult: Float) { playBundledVoice("vo_slam", rate: pitchMult) }
    func playHissVoice(pitchMult: Float) { playBundledVoice("vo_hiss", rate: pitchMult) }
    func playUltimateVoice(pitchMult: Float) { playBundledVoice("vo_ult", rate: pitchMult) }
    func playChewVoice(pitchMult: Float) { playBundledVoice("vo_chew", rate: pitchMult) }

    func playHitLight() { playBuf(bufHitLight) }
    func playHitHeavy() { playBuf(bufHitHeavy) }
    func playGroundSlamImpact(power: Float) { playBuf(bufSlam) }
    func playDash() { playBuf(bufDash) }
    func playParry() { playBuf(bufParry) }
    func playTruckHorn() { playBuf(bufHorn) }
    func playRetreat() { playBuf(bufRetreat) }

    private func synthHitLight() -> [Float] {
        let n = Int(sampleRate * 0.11)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            let freq = 320.0 * exp(-Double(t) * 10.0) + 90.0
            phase += 2.0 * .pi * freq / sampleRate
            let sig = sin(phase) * Double(exp(-t * 14)) * 0.75 + Double.random(in: -1...1) * Double(exp(-t * 36)) * 0.85
            out[i] = Float(tanh(sig * 1.5)) * 0.8
        }
        return out
    }

    private func synthHitHeavy() -> [Float] {
        let n = Int(sampleRate * 0.24)
        var out = [Float](repeating: 0, count: n)
        var p1 = 0.0, p2 = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            p1 += 2.0 * .pi * (190.0 * exp(-Double(t) * 7.5) + 46.0) / sampleRate
            p2 += 2.0 * .pi * 520.0 / sampleRate
            let sig = sin(p1) * Double(exp(-t * 7.5)) * 1.15 + sin(p2) * Double(exp(-t * 26)) * 0.35 + Double.random(in: -1...1) * Double(exp(-t * 26)) * 0.9
            out[i] = Float(tanh(sig * 1.65)) * 0.9
        }
        return out
    }

    private func synthGroundSlam() -> [Float] {
        let n = Int(sampleRate * 0.38)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            phase += 2.0 * .pi * (155.0 * exp(-Double(t) * 5.0) + 34.0) / sampleRate
            let sig = sin(phase) * Double(exp(-t * 6.5)) * 1.25 + Double.random(in: -1...1) * Double(exp(-t * 18)) * 0.85
            out[i] = Float(tanh(sig * 1.75)) * 0.9
        }
        return out
    }

    private func synthDash() -> [Float] {
        let n = Int(sampleRate * 0.14)
        var out = [Float](repeating: 0, count: n)
        var prev: Float = 0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            let filt = Float.random(in: -1...1) * 0.35 + prev * 0.65
            prev = filt
            out[i] = filt * sin(t * .pi) * 0.55
        }
        return out
    }

    private func synthParry() -> [Float] {
        let n = Int(sampleRate * 0.35)
        var out = [Float](repeating: 0, count: n)
        var p1 = 0.0, p2 = 0.0, p3 = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            p1 += 2.0 * .pi * 1046.5 / sampleRate
            p2 += 2.0 * .pi * 1568.0 / sampleRate
            p3 += 2.0 * .pi * 2093.0 / sampleRate
            let sig = (0.55 * sin(p1) + 0.35 * sin(p2) + 0.25 * sin(p3)) * Double(exp(-t * 7.0))
            out[i] = Float(tanh(sig * 1.4)) * 0.85
        }
        return out
    }

    private func synthTruckHorn() -> [Float] {
        let n = Int(sampleRate * 0.72)
        var out = [Float](repeating: 0, count: n)
        var p1 = 0.0, p2 = 0.0, p3 = 0.0, sub = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            let env: Float = t < 0.04 ? t / 0.04 : (t < 0.30 ? 1 : (t < 0.35 ? 0.15 : (t < 0.40 ? (t - 0.35) / 0.05 : (t < 0.85 ? 1 : (1 - t) / 0.15))))
            p1 += 2.0 * .pi * 311.13 / sampleRate
            p2 += 2.0 * .pi * 392.00 / sampleRate
            p3 += 2.0 * .pi * 622.25 / sampleRate
            sub += 2.0 * .pi * 78.0 / sampleRate
            let horn = sin(p1) + 0.55 * sin(p1 * 2) + 0.3 * sin(p1 * 3) + sin(p2) + 0.5 * sin(p2 * 2) + 0.25 * sin(p3) + 0.45 * sin(sub)
            out[i] = Float(tanh(horn * 0.65)) * env * 0.88
        }
        return out
    }

    private func synthRetreat() -> [Float] {
        let n = Int(sampleRate * 0.50)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            phase += 2.0 * .pi * Double(740 - 520 * t) / sampleRate
            let env = t < 0.05 ? t / 0.05 : (1 - t)
            out[i] = Float(sin(phase)) * env * 0.6
        }
        return out
    }

    private func synthMeow() -> [Float] {
        let n = Int(sampleRate * 0.22)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Float(i) / Float(n)
            let freq = 420.0 + 260.0 * sin(Double(t) * .pi)
            phase += 2.0 * .pi * freq / sampleRate
            out[i] = Float((sin(phase) + 0.35 * sin(phase * 2)) * Double(sin(t * .pi)) * 0.45)
        }
        return out
    }

    private func synthBgm() -> [Float] {
        let n = Int(sampleRate * 3.75)
        var out = [Float](repeating: 0, count: n)
        var bassPhase = 0.0, leadPhase = 0.0
        let bassNotes = [110.0, 110.0, 130.0, 146.0, 110.0, 110.0, 164.0, 146.0]
        let leadNotes = [440.0, 0, 523.0, 587.0, 659.0, 0, 587.0, 523.0, 440.0, 0, 392.0, 440.0, 523.0, 587.0, 523.0, 392.0]
        let beatLen = Float(n) / 8.0
        let stepLen = Float(n) / 16.0
        for i in 0..<n {
            let beatPos = fmodf(Float(i), beatLen) / beatLen
            let beatIdx = min(7, Int(Float(i) / beatLen))
            let stepIdx = min(15, Int(Float(i) / stepLen))
            let stepPos = fmodf(Float(i), stepLen) / stepLen

            let kickFreq = 135.0 * exp(-Double(beatPos) * 9.0) + 42.0
            let kick = sin(2.0 * .pi * kickFreq * Double(beatPos * (beatLen / Float(sampleRate)))) * exp(-Double(beatPos) * 7.5) * 0.42
            let hat = Double.random(in: -1...1) * exp(-Double(stepPos) * 18.0) * (stepIdx % 2 == 1 ? 0.14 : 0.05)

            bassPhase += 2.0 * .pi * bassNotes[beatIdx] / sampleRate
            let bass = tanh(sin(bassPhase) * 2.0) * exp(-Double(stepPos) * 2.5) * 0.22

            var lead = 0.0
            if leadNotes[stepIdx] > 0 {
                leadPhase += 2.0 * .pi * leadNotes[stepIdx] / sampleRate
                lead = (sin(leadPhase) + 0.3 * sin(leadPhase * 2)) * exp(-Double(stepPos) * 4.5) * 0.12
            }
            out[i] = Float(tanh(kick + hat + bass + lead)) * 0.28
        }
        return out
    }
}

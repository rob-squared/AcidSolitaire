import AVFoundation

enum SoundEffect: String, CaseIterable {
    // Matched against a recording of the original app. A card move is three tones: the high tick when you
    // touch it, the low plink as it lifts, then an echoing plink as it lands (the brighter one on a foundation).
    // Dealing from the stock is the low plink alone; a new deal is the start riff alone.
    case tick = "tapPlinkTrimmed"
    case hint = "reverseTapPlinkEcho"
    case draw = "tapPlinkLow"
    case land = "tapPlinkEchoAttenuated"
    case foundation = "homePlinkEcho16bit44khzTrimmed"
    case recycle = "tapReverseEchoRecycle_tuned"
    case newGame = "startriff_tuned"
    case win = "winSong2_tuned"
    case lose = "loseSongQuickTweaked_tuned"
    case firework = "fireworksExplosion"
}

/// Plays the original app's sound effects at the global volume from Settings.
///
/// One audio engine with a small pool of voices: every sound is decoded into memory once, and playing one
/// just hands that buffer to the next free voice. All audio work runs on a private queue, so the main
/// thread never waits on it (the old one-AVAudioPlayer-per-sound approach did, and made moves feel sluggish).
final class SoundManager {
    static let shared = SoundManager()

    /// 0...1. Zero mutes everything.
    var volume: Float = 0.8

    private let queue = DispatchQueue(label: "AcidSolitaire.sound", qos: .userInteractive)
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private var voices: [AVAudioPlayerNode] = []       // short effects take turns on these
    private let musicVoice = AVAudioPlayerNode()         // the deal riff and win/lose songs, never cut off by a tap
    private var nextVoice = 0
    private var buffers: [SoundEffect: AVAudioPCMBuffer] = [:]
    private var ready = false
    /// Set when the audio hardware changed under us (sleep/wake, a new output device, an interruption):
    /// the player connections are rebuilt before the next sound.
    private var needsRebuild = false

    private init() {
        queue.async { self.setUp() }
        // A phone call, Siri, a headphone/route change, or a Mac going to sleep stops the engine and can
        // invalidate its connections. Rebuild them before the next sound (playing on a stale graph throws an
        // Objective-C exception, which crashed the Mac app after sleep/wake; see SafeAudio.m).
        let nc = NotificationCenter.default
        nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.queue.async { self?.needsRebuild = true }
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            if type == .ended { self?.queue.async { self?.needsRebuild = true } }
        }
        nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.needsRebuild = true }
        }
    }

    private func setUp() {
        // Ambient: respects the ring/silent switch and mixes with the user's music.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)

        for effect in SoundEffect.allCases {
            if let b = Self.load(effect.rawValue, as: format) { buffers[effect] = b }
        }
        for _ in 0..<12 {
            let v = AVAudioPlayerNode()
            engine.attach(v)
            engine.connect(v, to: engine.mainMixerNode, format: format)
            voices.append(v)
        }
        engine.attach(musicVoice)
        engine.connect(musicVoice, to: engine.mainMixerNode, format: format)
        engine.prepare()
        startEngine()
        ready = true
    }

    private func startEngine() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        _ = ACSStartEngine(engine)
    }

    /// Stops the engine, reconnects every voice, and starts it again.
    private func rebuild() {
        needsRebuild = false
        ACSStopEngine(engine)
        if !ACSReconnect(engine, voices + [musicVoice], format) { needsRebuild = true; return }
        startEngine()
    }

    /// Reads a .caf into memory, converting it to the engine's format if it isn't already.
    private static func load(_ name: String, as target: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf"),
              let file = try? AVAudioFile(forReading: url),
              let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: src)) != nil else { return nil }
        if src.format == target { return src }
        guard let conv = AVAudioConverter(from: src.format, to: target) else { return nil }
        let capacity = AVAudioFrameCount(Double(src.frameLength) * target.sampleRate / src.format.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        conv.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return src
        }
        return error == nil ? out : nil
    }

    func play(_ effect: SoundEffect, volumeScale: Float = 1, after delay: TimeInterval) {
        let v = volume * volumeScale
        queue.asyncAfter(deadline: .now() + delay) { self.start(effect, volume: v) }
    }

    func play(_ effect: SoundEffect, volumeScale: Float = 1) {
        let v = volume * volumeScale
        queue.async { self.start(effect, volume: v) }
    }

    private func start(_ effect: SoundEffect, volume v: Float) {
        guard ready, v > 0.001, let buffer = buffers[effect] else { return }
        if needsRebuild { rebuild() } else if !engine.isRunning { startEngine() }
        guard engine.isRunning else { return }
        let voice: AVAudioPlayerNode
        switch effect {
        case .newGame, .win, .lose:
            voice = musicVoice
        default:
            voice = voices[nextVoice]
            nextVoice = (nextVoice + 1) % voices.count
        }
        // If AVFoundation refuses anyway, skip this sound and rebuild before the next one.
        if !ACSPlayBuffer(voice, buffer, v) { needsRebuild = true }
    }
}

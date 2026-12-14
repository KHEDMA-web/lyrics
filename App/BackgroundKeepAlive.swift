import AVFoundation

/// Garde l'app éveillée en arrière-plan en jouant du silence, mixé avec Apple Music
/// (sans jamais l'interrompre). Sans ça, iOS met l'app en pause et les paroles s'arrêtent.
///
/// Astuce réservée à un usage perso : l'App Store la refuserait.
final class BackgroundKeepAlive {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?
    private var observers: [NSObjectProtocol] = []
    private(set) var isRunning = false

    func start() throws {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)

        if buffer == nil {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
                  let silent = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)
            else { throw NSError(domain: "Paroles", code: 1) }
            silent.frameLength = silent.frameCapacity
            if let channel = silent.floatChannelData?[0] {
                channel.update(repeating: 0, count: Int(silent.frameLength))
            }
            buffer = silent
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }

        try startEngine()
        isRunning = true
        observe()
    }

    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        node.stop()
        engine.stop()
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startEngine() throws {
        guard let buffer else { return }
        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
        if !node.isPlaying {
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            node.play()
        }
    }

    private func restart() {
        guard isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        node.stop()
        try? startEngine()
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        // Après un appel ou une alerte Siri, on relance le silence.
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.restart()
        })
        // Branchement / débranchement de CarPlay ou d'un casque.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            self?.restart()
        })
    }

    /// Vrai si le son sort actuellement par CarPlay.
    static var isCarPlayRoute: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .carAudio }
    }
}

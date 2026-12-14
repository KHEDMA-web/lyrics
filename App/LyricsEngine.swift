import Foundation
import SwiftUI

/// Le cerveau de l'app : suit Apple Music, charge les paroles, calcule la ligne en cours
/// 10 fois par seconde et pousse chaque changement de ligne vers la Live Activity (CarPlay).
@MainActor
final class LyricsEngine: ObservableObject {
    enum LyricsStatus: Equatable {
        case idle            // rien ne joue
        case searching       // recherche des paroles
        case synced          // paroles synchronisées trouvées
        case unsynced        // paroles trouvées mais sans minutage
        case instrumental    // morceau instrumental
        case notFound        // aucune parole
    }

    // MARK: État publié (lu par l'interface)

    @Published private(set) var track: Track?
    @Published private(set) var lines: [LyricLine] = []
    /// Index de la ligne chantée en ce moment (nil avant la première ligne).
    @Published private(set) var currentIndex: Int?
    @Published private(set) var lyricsStatus: LyricsStatus = .idle
    @Published private(set) var isRunning = false
    @Published private(set) var isPlaying = false
    /// Position dans le morceau, en secondes (mise à jour 10 fois par seconde).
    @Published private(set) var position: TimeInterval = 0
    /// Vrai si le son sort par CarPlay : le réglage de décalage utilisé est alors celui de la voiture.
    @Published private(set) var isCarRoute = false
    /// Message d'erreur ou d'info à afficher (nil si tout va bien).
    @Published private(set) var message: String?

    /// Décalage des paroles en secondes. Positif = les paroles arrivent plus tard.
    @Published var phoneOffset: Double { didSet { UserDefaults.standard.set(phoneOffset, forKey: "phoneOffset") } }
    @Published var carOffset: Double { didSet { UserDefaults.standard.set(carOffset, forKey: "carOffset") } }

    /// Décalage actif (téléphone ou voiture selon la sortie audio). Lisible et modifiable.
    var activeOffset: Double {
        get { isCarRoute ? carOffset : phoneOffset }
        set { if isCarRoute { carOffset = newValue } else { phoneOffset = newValue } }
    }

    // MARK: Interne

    private let monitor = NowPlayingMonitor()
    private let lyricsService = LyricsService()
    private let keepAlive = BackgroundKeepAlive()
    private let live = LiveActivityManager()
    private var tickTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var lastResync = Date.distantPast
    private var lastPushKey = ""
    /// Mode démo (captures d'écran) : position simulée, pas d'Apple Music.
    private var demoStart: Date?

    init() {
        phoneOffset = UserDefaults.standard.double(forKey: "phoneOffset")
        carOffset = UserDefaults.standard.double(forKey: "carOffset")
        monitor.onChange = { [weak self] in
            Task { @MainActor in self?.resync() }
        }
    }

    // MARK: Commandes

    func start() async {
        guard !isRunning else { return }
        message = nil
        guard await NowPlayingMonitor.requestAuthorization() else {
            message = "Autorise l'accès à Apple Music : Réglages > Paroles > Médias et Apple Music."
            return
        }
        do { try keepAlive.start() } catch {
            message = "Impossible de rester actif en arrière-plan : \(error.localizedDescription)"
        }
        monitor.start()
        resync()
        isRunning = true
        do {
            try await live.start(with: makeState())
        } catch {
            message = error.localizedDescription
        }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    func stop() async {
        tickTask?.cancel()
        tickTask = nil
        lyricsTask?.cancel()
        monitor.stop()
        keepAlive.stop()
        await live.stop()
        isRunning = false
        lastPushKey = ""
    }

    func toggle() async {
        if isRunning { await stop() } else { await start() }
    }

    /// Force une nouvelle recherche des paroles du morceau en cours.
    func reloadLyrics() async {
        guard let track else { return }
        await lyricsService.clearCache(for: track)
        loadLyrics(for: track)
    }

    /// À appeler quand l'app revient au premier plan : relance la Live Activity si iOS l'a fermée.
    func appBecameActive() async {
        guard isRunning else { return }
        resync()
        if !live.isActive {
            try? await live.start(with: makeState())
            lastPushKey = ""
        }
    }

    /// Mode démo, lancé avec l'argument `-demo` : paroles inventées, aucune connexion à Apple Music.
    func startDemo() async {
        guard !isRunning else { return }
        track = Track(title: "Lumières de la corniche", artist: "Artiste démo", album: "Démo", duration: 214, storeID: "demo")
        let demo: [(TimeInterval, String)] = [
            (2.0, "La ville s'allume au bord de l'eau"),
            (6.0, "Les phares dessinent des lignes d'or"),
            (10.0, "On roule sans savoir où l'on va"),
            (14.0, "Le vent de la mer entre par la vitre"),
            (18.0, "Et la radio chante plus fort que nous"),
            (22.0, ""),
            (25.0, "Lumières de la corniche"),
            (29.0, "Restez allumées jusqu'au matin"),
            (33.0, "Lumières de la corniche"),
            (37.0, "Guidez-nous sur le chemin"),
            (41.0, "Encore un virage, encore une chanson"),
            (45.0, "La nuit est longue et c'est tant mieux"),
        ]
        lines = demo.enumerated().map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
        lyricsStatus = .synced
        isPlaying = true
        isRunning = true
        demoStart = Date().addingTimeInterval(-17.0)
        tick()
        try? await live.start(with: makeState())
        lastPushKey = ""
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    // MARK: Boucle

    private func tick() {
        if let demoStart {
            position = Date().timeIntervalSince(demoStart)
        } else {
            if Date().timeIntervalSince(lastResync) >= 1 { resync() }
            position = monitor.position
        }
        let index = lineIndex(at: position - activeOffset)
        if index != currentIndex { currentIndex = index }
        pushIfNeeded()
    }

    private func resync() {
        guard demoStart == nil else { return }
        monitor.refresh()
        lastResync = Date()
        isPlaying = monitor.isPlaying
        isCarRoute = BackgroundKeepAlive.isCarPlayRoute
        position = monitor.position

        let newTrack = monitor.track
        if newTrack?.key != track?.key {
            track = newTrack
            trackChanged()
        }
        if monitor.didJump { lastPushKey = "" }
    }

    private func trackChanged() {
        lines = []
        currentIndex = nil
        lyricsTask?.cancel()
        guard let track else {
            lyricsStatus = .idle
            return
        }
        loadLyrics(for: track)
    }

    private func loadLyrics(for original: Track) {
        lyricsTask?.cancel()
        lyricsStatus = .searching
        lines = []
        currentIndex = nil
        lastPushKey = ""
        lyricsTask = Task { [weak self] in
            guard let self else { return }
            let resolved = await self.lyricsService.resolve(original)
            if Task.isCancelled || self.track?.key != original.key { return }
            if resolved != original { self.track = resolved }

            let result = await self.lyricsService.lyrics(for: resolved)
            if Task.isCancelled || self.track?.key != original.key { return }
            switch result {
            case .synced(let found):
                self.lines = found
                self.lyricsStatus = .synced
            case .unsynced: self.lyricsStatus = .unsynced
            case .instrumental: self.lyricsStatus = .instrumental
            case .notFound: self.lyricsStatus = .notFound
            }
            self.lastPushKey = ""
            self.tick()
        }
    }

    /// Dernière ligne dont le début est passé (recherche dichotomique).
    private func lineIndex(at time: TimeInterval) -> Int? {
        guard let first = lines.first, time >= first.time else { return nil }
        var low = 0
        var high = lines.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lines[mid].time <= time { low = mid } else { high = mid - 1 }
        }
        return low
    }

    // MARK: Live Activity

    private func pushIfNeeded() {
        guard isRunning else { return }
        let key = "\(track?.key ?? "-")|\(currentIndex ?? -1)|\(isPlaying)|\(lyricsStatus)|\(track?.title ?? "")"
        guard key != lastPushKey else { return }
        lastPushKey = key
        live.update(makeState())
    }

    /// Texte de la ligne en cours et de la suivante, tel qu'affiché sur CarPlay.
    var currentLineText: String { makeState().currentLine }
    var nextLineText: String { makeState().nextLine }

    private func makeState() -> LyricsActivityAttributes.ContentState {
        let current: String
        let next: String
        if lines.isEmpty {
            current = track?.title.isEmpty == false ? track!.title : "En attente de musique"
            switch lyricsStatus {
            case .idle: next = "Lance un morceau dans Apple Music"
            case .searching: next = "Recherche des paroles…"
            case .synced: next = ""
            case .unsynced: next = "Paroles non synchronisées"
            case .instrumental: next = "Instrumental"
            case .notFound: next = "Paroles introuvables"
            }
        } else if let i = currentIndex {
            current = lines[i].display
            next = i + 1 < lines.count ? lines[i + 1].display : ""
        } else {
            current = "♪"
            next = lines.first?.display ?? ""
        }
        return LyricsActivityAttributes.ContentState(
            currentLine: current,
            nextLine: next,
            title: track?.title ?? "",
            artist: track?.artist ?? "",
            isPlaying: isPlaying,
            position: position,
            duration: track?.duration ?? 0,
            updatedAt: Date()
        )
    }
}

import Foundation
import SwiftUI
import UIKit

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

    /// Pochette du morceau en cours (grande image pour l'app).
    @Published private(set) var artwork: UIImage?
    /// Couleurs tirées de la pochette.
    @Published private(set) var palette: ArtworkPalette = .default

    /// Fond choisi (pochette, noir, blanc), utilisé dans l'app et sur CarPlay.
    @Published var theme: LyricsTheme { didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme"); lastPushKey = "" } }
    /// Style de la pochette (image, vinyle, aucune).
    @Published var coverStyle: CoverStyle { didSet { UserDefaults.standard.set(coverStyle.rawValue, forKey: "coverStyle"); lastPushKey = "" } }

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
    private var artworkTask: Task<Void, Never>?
    /// Miniature JPEG envoyée à la Live Activity.
    private var thumbnail: Data?
    /// Mode démo (captures d'écran) : position simulée, pas d'Apple Music.
    private var demoStart: Date?

    init() {
        phoneOffset = UserDefaults.standard.double(forKey: "phoneOffset")
        carOffset = UserDefaults.standard.double(forKey: "carOffset")
        theme = LyricsTheme(rawValue: UserDefaults.standard.integer(forKey: "theme")) ?? .pochette
        coverStyle = CoverStyle(rawValue: UserDefaults.standard.integer(forKey: "coverStyle")) ?? .pochette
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
        apply(ArtworkService.process(ArtworkService.demoCover()))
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
        artworkTask?.cancel()
        guard let track else {
            lyricsStatus = .idle
            artwork = nil
            thumbnail = nil
            palette = .default
            return
        }
        loadLyrics(for: track)
        loadArtwork(for: track)
    }

    private func loadArtwork(for track: Track) {
        let fromAppleMusic = monitor.artwork
        artworkTask = Task { [weak self] in
            var image = fromAppleMusic
            if image == nil { image = await ArtworkService.download(for: track) }
            guard let self, !Task.isCancelled, self.track?.key == track.key else { return }
            if let image {
                self.apply(ArtworkService.process(image))
            } else {
                self.artwork = nil
                self.thumbnail = nil
                self.palette = .default
            }
            self.lastPushKey = ""
        }
    }

    private func apply(_ processed: ProcessedArtwork) {
        artwork = processed.image
        thumbnail = processed.thumbnail
        palette = processed.palette
        lastPushKey = ""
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
        let key = "\(track?.key ?? "-")|\(currentIndex ?? -1)|\(isPlaying)|\(lyricsStatus)|\(track?.title ?? "")|\(thumbnail?.count ?? 0)|\(palette.top)|\(theme)|\(coverStyle)"
        guard key != lastPushKey else { return }
        lastPushKey = key
        live.update(makeState())
    }

    /// Texte de la ligne en cours et de la suivante, tel qu'affiché sur CarPlay.
    var currentLineText: String { makeState().currentLine }
    var nextLineText: String { makeState().nextLine }

    private func makeState() -> LyricsActivityAttributes.ContentState {
        var previous = ""
        let current: String
        var next = ""
        var next2 = ""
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
            previous = i > 0 ? lines[i - 1].display : ""
            current = lines[i].display
            next = i + 1 < lines.count ? lines[i + 1].display : ""
            next2 = i + 2 < lines.count ? lines[i + 2].display : ""
        } else {
            current = "♪"
            next = lines.first?.display ?? ""
            next2 = lines.count > 1 ? lines[1].display : ""
        }
        var state = LyricsActivityAttributes.ContentState(
            previousLine: previous,
            currentLine: current,
            nextLine: next,
            nextLine2: next2,
            title: track?.title ?? "",
            artist: track?.artist ?? "",
            isPlaying: isPlaying,
            position: position,
            duration: track?.duration ?? 0,
            updatedAt: Date(),
            artwork: coverStyle == .aucune ? nil : thumbnail,
            palette: palette,
            theme: theme,
            coverStyle: coverStyle
        )
        // Sécurité : iOS refuse une mise à jour de plus de 4 Ko.
        if let size = try? JSONEncoder().encode(state).count, size > 3_800 {
            state.artwork = nil
        }
        return state
    }
}

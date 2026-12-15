import Foundation
import MediaPlayer
import UIKit

/// Le morceau en cours dans l'app Musique (Apple Music).
struct Track: Equatable, Hashable {
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var storeID: String

    /// Identifiant stable : l'ID Apple Music s'il existe, sinon artiste + titre.
    var key: String { storeID.isEmpty ? "\(artist)|\(title)" : storeID }
    var hasMetadata: Bool { !title.isEmpty && !artist.isEmpty && duration > 0 }
}

/// Lit ce que joue Apple Music et suit la position du morceau au dixième de seconde.
///
/// Interroger le lecteur système passe par un appel inter-processus : on ne le fait
/// qu'une fois par seconde, et entre deux mesures on extrapole avec l'horloge du téléphone.
final class NowPlayingMonitor {
    private let player = MPMusicPlayerController.systemMusicPlayer
    private var observers: [NSObjectProtocol] = []

    private(set) var track: Track?
    private(set) var isPlaying = false
    /// Pochette fournie par Apple Music (souvent absente pour les morceaux en streaming).
    private(set) var artwork: UIImage?
    /// Vrai si la dernière mesure a révélé un saut (avance rapide, retour en arrière).
    private(set) var didJump = false

    private var anchorPosition: TimeInterval = 0
    private var anchorDate = Date()
    private var lastMeasured: TimeInterval = 0
    private var lastMeasureDate = Date.distantPast

    /// Appelé quand Apple Music signale un changement de morceau ou de lecture.
    var onChange: (() -> Void)?

    static func requestAuthorization() async -> Bool {
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                MPMediaLibrary.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        default:
            return false
        }
    }

    func start() {
        guard observers.isEmpty else { return }
        player.beginGeneratingPlaybackNotifications()
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .MPMusicPlayerControllerNowPlayingItemDidChange,
            .MPMusicPlayerControllerPlaybackStateDidChange,
        ]
        for name in names {
            let token = center.addObserver(forName: name, object: player, queue: .main) { [weak self] _ in
                self?.onChange?()
            }
            observers.append(token)
        }
    }

    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        player.endGeneratingPlaybackNotifications()
    }

    /// Position actuelle, extrapolée entre deux mesures.
    var position: TimeInterval {
        guard isPlaying else { return anchorPosition }
        return anchorPosition + Date().timeIntervalSince(anchorDate)
    }

    /// Mesure la vraie position et le vrai morceau auprès d'Apple Music.
    func refresh() {
        let now = Date()
        let item = player.nowPlayingItem
        let rawPosition = player.currentPlaybackTime
        let measured = rawPosition.isFinite && rawPosition >= 0 ? rawPosition : 0
        let reportedPlaying = player.playbackState == .playing

        // L'état « lecture » du lecteur système n'est pas toujours fiable :
        // on vérifie aussi que la position avance vraiment.
        var playing = reportedPlaying
        let elapsed = now.timeIntervalSince(lastMeasureDate)
        if elapsed > 0.4 && elapsed < 5 {
            let advanced = measured - lastMeasured
            if advanced > elapsed * 0.6 && advanced < elapsed * 1.4 {
                playing = true
            } else if abs(advanced) < 0.02 {
                playing = false
            }
        }
        lastMeasured = measured
        lastMeasureDate = now

        // Lissage : un écart minuscule vient du bruit de mesure, on garde l'horloge locale.
        let predicted = position
        let drift = measured - predicted
        didJump = abs(drift) > 1.5
        if playing != isPlaying || abs(drift) > 0.12 {
            anchorPosition = measured
            anchorDate = now
        } else if !playing {
            anchorPosition = measured
            anchorDate = now
        }
        isPlaying = playing

        if let item {
            if item.playbackStoreID != track?.storeID || (item.title ?? "") != track?.title {
                artwork = item.artwork?.image(at: CGSize(width: 600, height: 600))
            }
            track = Track(
                title: item.title ?? "",
                artist: item.artist ?? "",
                album: item.albumTitle ?? "",
                duration: item.playbackDuration,
                storeID: item.playbackStoreID
            )
        } else {
            track = nil
            artwork = nil
        }
    }
}

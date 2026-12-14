import ActivityKit
import Foundation

/// Données partagées entre l'app et la Live Activity (écran verrouillé, Dynamic Island, CarPlay).
struct LyricsActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// Ligne chantée en ce moment.
        var currentLine: String
        /// Ligne suivante (affichée plus petit).
        var nextLine: String
        var title: String
        var artist: String
        var isPlaying: Bool
        /// Position dans le morceau au moment de `updatedAt` (en secondes).
        var position: Double
        /// Durée du morceau (en secondes).
        var duration: Double
        var updatedAt: Date

        /// Début théorique du morceau, pour que la barre de progression avance toute seule.
        var songStart: Date { updatedAt.addingTimeInterval(-position) }
        var songEnd: Date { songStart.addingTimeInterval(max(duration, position + 1)) }
        var progress: Double { duration > 0 ? min(max(position / duration, 0), 1) : 0 }
    }

    var appName: String = "Paroles"
}

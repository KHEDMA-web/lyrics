import ActivityKit
import Foundation

/// Données partagées entre l'app et la Live Activity (écran verrouillé, Dynamic Island, CarPlay).
/// iOS limite ces données à 4 Ko par mise à jour : la pochette y est une toute petite image JPEG.
struct LyricsActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// Ligne précédente (estompée au-dessus).
        var previousLine: String
        /// Ligne chantée en ce moment.
        var currentLine: String
        /// Ligne suivante.
        var nextLine: String
        /// Ligne d'après (encore plus estompée).
        var nextLine2: String
        var title: String
        var artist: String
        var isPlaying: Bool
        /// Position dans le morceau au moment de `updatedAt` (en secondes).
        var position: Double
        /// Durée du morceau (en secondes).
        var duration: Double
        var updatedAt: Date

        /// Pochette miniature (JPEG d'environ 80 × 80 px), nil si indisponible.
        var artwork: Data?
        var palette: ArtworkPalette
        var theme: LyricsTheme
        var coverStyle: CoverStyle

        /// Début théorique du morceau, pour que la barre de progression avance toute seule.
        var songStart: Date { updatedAt.addingTimeInterval(-position) }
        var songEnd: Date { songStart.addingTimeInterval(max(duration, position + 1)) }
        var progress: Double { duration > 0 ? min(max(position / duration, 0), 1) : 0 }
    }

    var appName: String = "Paroles"
}

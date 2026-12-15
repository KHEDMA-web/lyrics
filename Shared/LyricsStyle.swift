import SwiftUI

/// Fond du lecteur de paroles (comme Dynamic Lyrics : dégradé de la pochette, noir ou blanc).
enum LyricsTheme: Int, Codable, CaseIterable, Identifiable, Hashable {
    case pochette, noir, blanc
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .pochette: return "Couleurs de la pochette"
        case .noir: return "Noir"
        case .blanc: return "Blanc"
        }
    }
}

/// Façon d'afficher la pochette : image, disque vinyle qui tourne, ou rien.
enum CoverStyle: Int, Codable, CaseIterable, Identifiable, Hashable {
    case pochette, vinyle, aucune
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .pochette: return "Pochette"
        case .vinyle: return "Vinyle"
        case .aucune: return "Aucune"
        }
    }
}

/// Couleurs tirées de la pochette (en hexadécimal, ex. "1E2A4F").
struct ArtworkPalette: Codable, Hashable {
    /// Haut du dégradé (déjà assombri pour que le texte blanc reste lisible).
    var top: String
    /// Bas du dégradé.
    var bottom: String
    /// Couleur vive de la pochette (barre de progression, petits détails).
    var accent: String

    static let `default` = ArtworkPalette(top: "2B1B4D", bottom: "0E0B1A", accent: "FF6B8B")

    var topColor: Color { Color(hex: top) }
    var bottomColor: Color { Color(hex: bottom) }
    var accentColor: Color { Color(hex: accent) }
}

extension Color {
    /// Couleur depuis "RRGGBB" (avec ou sans #).
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        let value = UInt64(cleaned, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

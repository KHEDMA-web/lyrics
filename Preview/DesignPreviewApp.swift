import SwiftUI
import UIKit
import WidgetKit

/// Petite app qui affiche les vues de la Live Activity (CarPlay, écran verrouillé, Dynamic Island)
/// pour pouvoir les prendre en capture sur le simulateur. Elle n'est pas installée sur l'iPhone.
@main
struct DesignPreviewApp: App {
    var body: some Scene {
        WindowGroup {
            PreviewBoard()
        }
    }
}

struct PreviewBoard: View {
    /// Fausse pochette dessinée en code (aucune vraie pochette).
    private let cover: Data? = PreviewBoard.makeCover()
    /// Couleurs assorties à la fausse pochette.
    private let palette = ArtworkPalette(top: "8A2F5E", bottom: "121440", accent: "FFB65C")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                caption("CarPlay · couleurs de la pochette")
                carTile(theme: .pochette, coverStyle: .pochette)

                caption("CarPlay · noir")
                carTile(theme: .noir, coverStyle: .pochette)

                caption("CarPlay · blanc")
                carTile(theme: .blanc, coverStyle: .pochette)

                caption("CarPlay · vinyle")
                carTile(theme: .pochette, coverStyle: .vinyle)

                caption("Écran verrouillé")
                lockScreen

                caption("Dynamic Island ouverte")
                island
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(red: 0.16, green: 0.17, blue: 0.2).ignoresSafeArea())
    }

    // MARK: Données d'exemple

    private func makeState(theme: LyricsTheme, coverStyle: CoverStyle) -> LyricsActivityAttributes.ContentState {
        LyricsActivityAttributes.ContentState(
            previousLine: "Le vent de la mer entre par la vitre",
            currentLine: "Et la radio chante plus fort que nous",
            nextLine: "Lumières de la corniche",
            nextLine2: "Restez allumées jusqu'au matin",
            title: "Lumières de la corniche",
            artist: "Artiste démo",
            isPlaying: true,
            position: 74,
            duration: 214,
            updatedAt: Date(),
            artwork: cover,
            palette: palette,
            theme: theme,
            coverStyle: coverStyle
        )
    }

    private static func makeCover() -> Data? {
        let side: CGFloat = 80
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [
                UIColor(red: 0.98, green: 0.47, blue: 0.33, alpha: 1).cgColor,
                UIColor(red: 0.56, green: 0.17, blue: 0.50, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.10, blue: 0.30, alpha: 1).cgColor,
            ] as CFArray
            let stops: [CGFloat] = [0, 0.55, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops) {
                cg.drawLinearGradient(gradient, start: CGPoint.zero, end: CGPoint(x: 0, y: side), options: [])
            }
            // Le soleil.
            UIColor(red: 1.0, green: 0.85, blue: 0.55, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 26, y: 20, width: 28, height: 28))
            // L'horizon et la mer.
            UIColor(red: 0.05, green: 0.06, blue: 0.18, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 50, width: side, height: side - 50))
            // Reflets sur l'eau.
            UIColor(white: 1, alpha: 0.28).setFill()
            cg.fill(CGRect(x: 30, y: 56, width: 20, height: 1.5))
            cg.fill(CGRect(x: 24, y: 62, width: 32, height: 1.5))
            cg.fill(CGRect(x: 34, y: 68, width: 12, height: 1.5))
        }
        return image.jpegData(compressionQuality: 0.5)
    }

    // MARK: Vignettes

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.6))
            .padding(.top, 6)
    }

    private func carTile(theme: LyricsTheme, coverStyle: CoverStyle) -> some View {
        SmallLyricsView(state: makeState(theme: theme, coverStyle: coverStyle))
            .frame(width: 330, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var lockScreen: some View {
        LockScreenLyricsView(state: makeState(theme: .pochette, coverStyle: .pochette))
            .frame(width: 360)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var island: some View {
        let state = makeState(theme: .pochette, coverStyle: .vinyle)
        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                IslandLeadingView(state: state)
                Spacer()
                IslandCenterView(state: state)
                Spacer()
                IslandTrailingView(state: state)
            }
            IslandBottomView(state: state)
        }
        .padding(18)
        .frame(width: 360)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

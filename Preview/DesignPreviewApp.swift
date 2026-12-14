import SwiftUI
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
    private let state = LyricsActivityAttributes.ContentState(
        currentLine: "Et la radio chante plus fort que nous",
        nextLine: "Lumières de la corniche",
        title: "Lumières de la corniche",
        artist: "Artiste démo",
        isPlaying: true,
        position: 74,
        duration: 214,
        updatedAt: Date()
    )

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                caption("CarPlay · mode sombre")
                carTile.environment(\.colorScheme, .dark)

                caption("CarPlay · mode clair")
                carTile.environment(\.colorScheme, .light)

                caption("Écran verrouillé")
                LockScreenLyricsView(state: state)
                    .padding(16)
                    .frame(width: 360)
                    .background(ParolesPalette.lockBackground.opacity(0.82))
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                caption("Dynamic Island ouverte")
                island
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(red: 0.16, green: 0.17, blue: 0.2).ignoresSafeArea())
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.6))
            .padding(.top, 6)
    }

    private var carTile: some View {
        SmallLyricsView(state: state)
            .padding(14)
            .frame(width: 330, height: 150)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var island: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                IslandLeadingView()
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

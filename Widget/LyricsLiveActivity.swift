import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

#if !DESIGN_PREVIEW
@main
struct ParolesWidgetBundle: WidgetBundle {
    var body: some Widget {
        LyricsLiveActivity()
    }
}
#endif

// MARK: - Live Activity

/// Paroles en direct : écran verrouillé, Dynamic Island et tableau de bord CarPlay (famille `.small`).
struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivityAttributes.self) { context in
            LyricsActivityView(state: context.state)
                .activityBackgroundTint(LyricsLook(state: context.state).backgroundTint)
                .activitySystemActionForegroundColor(LyricsLook(state: context.state).text)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeadingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandTrailingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    IslandCenterView(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottomView(state: context.state)
                }
            } compactLeading: {
                IslandGlyphView(state: context.state, size: 22)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 84)
                    .contentTransition(.opacity)
            } minimal: {
                IslandGlyphView(state: context.state, size: 20)
            }
            .keylineTint(LyricsLook(state: context.state).islandAccent)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

// MARK: - Couleurs selon le thème

/// Couleurs d'une Live Activity selon le fond choisi (pochette, noir, blanc).
struct LyricsLook {
    let theme: LyricsTheme
    let palette: ArtworkPalette

    init(state: LyricsActivityAttributes.ContentState) {
        theme = state.theme
        palette = state.palette
    }

    var isLight: Bool { theme == .blanc }
    /// Couleur du texte.
    var text: Color { isLight ? Color.black : Color.white }
    /// Couleur vive : celle de la pochette, ou le texte sur fond uni.
    var accent: Color { theme == .pochette ? palette.accentColor : text }
    /// La Dynamic Island est toujours noire : jamais d'accent sombre.
    var islandAccent: Color { theme == .pochette ? palette.accentColor : Color.white }
    /// Teinte de fond donnée au système (le dégradé est dessiné par-dessus).
    var backgroundTint: Color {
        switch theme {
        case .pochette: return palette.bottomColor
        case .noir: return Color.black
        case .blanc: return Color.white
        }
    }
}

/// Décode la pochette miniature (JPEG d'environ 80 px) envoyée par l'app.
func decodeCover(_ state: LyricsActivityAttributes.ContentState) -> UIImage? {
    guard let data = state.artwork else { return nil }
    return UIImage(data: data)
}

func trackSummary(_ state: LyricsActivityAttributes.ContentState) -> String {
    if state.title.isEmpty && state.artist.isEmpty { return "Paroles" }
    if state.artist.isEmpty { return state.title }
    if state.title.isEmpty { return state.artist }
    return state.title + " · " + state.artist
}

// MARK: - Aiguillage selon la famille

/// Choisit la mise en page : `.small` pour CarPlay (et l'Apple Watch), sinon l'écran verrouillé.
struct LyricsActivityView: View {
    let state: LyricsActivityAttributes.ContentState
    @Environment(\.activityFamily) private var activityFamily

    var body: some View {
        if activityFamily == .small {
            SmallLyricsView(state: state)
        } else {
            LockScreenLyricsView(state: state)
        }
    }
}

// MARK: - Fond

/// Fond de la tuile : dégradé de la pochette (avec l'image floutée), noir, ou blanc.
struct ActivityBackgroundView: View {
    let look: LyricsLook
    let image: UIImage?

    var body: some View {
        if look.theme == .pochette {
            ZStack {
                LinearGradient(
                    colors: [look.palette.topColor, look.palette.bottomColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                blurredCover
                LinearGradient(
                    colors: [Color.black.opacity(0.1), Color.black.opacity(0.38)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        } else if look.theme == .noir {
            Color.black
        } else {
            Color.white
        }
    }

    @ViewBuilder
    private var blurredCover: some View {
        if let image {
            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(1.4)
                    .blur(radius: 28)
                    .opacity(0.5)
                    .clipped()
            }
        }
    }
}

// MARK: - Pochette

/// La pochette dans le style choisi. Ne dessine rien pour le style « aucune ».
struct ActivityCoverView: View {
    let image: UIImage?
    let style: CoverStyle
    let size: CGFloat

    var body: some View {
        if style == .vinyle {
            VinylRecordView(image: image, size: size)
        } else if style == .pochette {
            coverContent
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
                )
        }
    }

    @ViewBuilder
    private var coverContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            CoverPlaceholderView(size: size)
        }
    }
}

struct CoverPlaceholderView: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(white: 0.42), Color(white: 0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "music.note")
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.75))
        }
    }
}

/// Disque vinyle fixe (un widget ne peut pas tourner) : sillons concentriques, pochette en étiquette.
struct VinylRecordView: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.17), Color(white: 0.04)],
                        center: .center,
                        startRadius: 0,
                        endRadius: size / 2
                    )
                )
            grooves
            sheen
            labelContent
                .frame(width: size * 0.44, height: size * 0.44)
                .clipShape(Circle())
            Circle()
                .fill(Color(white: 0.05))
                .frame(width: size * 0.06, height: size * 0.06)
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 0.5)
        }
        .frame(width: size, height: size)
    }

    private var grooves: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
                    .frame(
                        width: size * (0.54 + 0.09 * CGFloat(index)),
                        height: size * (0.54 + 0.09 * CGFloat(index))
                    )
            }
        }
    }

    private var sheen: some View {
        Circle()
            .fill(
                AngularGradient(
                    gradient: Gradient(colors: [
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.18),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.13),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.0),
                    ]),
                    center: .center
                )
            )
    }

    @ViewBuilder
    private var labelContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            CoverPlaceholderView(size: size * 0.44)
        }
    }
}

// MARK: - Progression

/// Barre de progression qui avance toute seule pendant la lecture (sans mise à jour de l'app).
struct SongProgressView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        if state.isPlaying && state.songStart <= state.songEnd {
            ProgressView(
                timerInterval: state.songStart...state.songEnd,
                countsDown: false,
                label: { EmptyView() },
                currentValueLabel: { EmptyView() }
            )
            .progressViewStyle(.linear)
        } else {
            ProgressView(value: state.progress)
                .progressViewStyle(.linear)
        }
    }
}

// MARK: - Lignes de paroles partagées

/// Une ligne voisine (précédente ou suivante), estompée.
struct DimLyricLine: View {
    let line: String
    let color: Color
    let opacity: Double

    var body: some View {
        Text(line)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color.opacity(opacity))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
    }
}

/// Titre et artiste en petit, avec le picto lecture / pause.
struct TrackCaptionView: View {
    let state: LyricsActivityAttributes.ContentState
    let color: Color
    let accent: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(accent)
            Text(trackSummary(state))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color.opacity(0.68))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - CarPlay (famille .small)

/// La tuile CarPlay : pochette à gauche, puis ligne précédente, ligne en cours en grand, ligne suivante.
/// Si la tuile est trop basse, les lignes voisines disparaissent d'abord (la ligne en cours reste).
struct SmallLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    private var look: LyricsLook { LyricsLook(state: state) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if state.coverStyle != .aucune {
                ActivityCoverView(image: decodeCover(state), style: state.coverStyle, size: 54)
            }
            ViewThatFits(in: .vertical) {
                textColumn(showPrevious: true, showNext: true)
                textColumn(showPrevious: false, showNext: true)
                textColumn(showPrevious: false, showNext: false)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(ActivityBackgroundView(look: look, image: decodeCover(state)))
    }

    private func textColumn(showPrevious: Bool, showNext: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TrackCaptionView(state: state, color: look.text, accent: look.accent)
            if showPrevious && !state.previousLine.isEmpty {
                DimLyricLine(line: state.previousLine, color: look.text, opacity: 0.4)
            }
            currentLine
            if showNext && !state.nextLine.isEmpty {
                DimLyricLine(line: state.nextLine, color: look.text, opacity: 0.55)
            }
            SongProgressView(state: state)
                .tint(look.accent)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var currentLine: some View {
        Text(state.currentLine)
            .font(.title2.weight(.bold))
            .foregroundStyle(look.text)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
    }
}

// MARK: - Écran verrouillé (famille .medium)

struct LockScreenLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    private var look: LyricsLook { LyricsLook(state: state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                if state.coverStyle != .aucune {
                    ActivityCoverView(image: decodeCover(state), style: state.coverStyle, size: 64)
                }
                lyricsColumn
            }
            SongProgressView(state: state)
                .tint(look.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ActivityBackgroundView(look: look, image: decodeCover(state)))
    }

    private var lyricsColumn: some View {
        VStack(alignment: .leading, spacing: 3) {
            TrackCaptionView(state: state, color: look.text, accent: look.accent)
            if !state.previousLine.isEmpty {
                DimLyricLine(line: state.previousLine, color: look.text, opacity: 0.4)
            }
            Text(state.currentLine)
                .font(.title3.weight(.bold))
                .foregroundStyle(look.text)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
            if !state.nextLine.isEmpty {
                DimLyricLine(line: state.nextLine, color: look.text, opacity: 0.55)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Dynamic Island

/// Pochette miniature (ou vinyle) pour l'île ; un micro si la pochette est masquée ou absente.
struct IslandGlyphView: View {
    let state: LyricsActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if state.coverStyle != .aucune && state.artwork != nil {
            ActivityCoverView(image: decodeCover(state), style: state.coverStyle, size: size)
        } else {
            Image(systemName: "music.mic")
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(LyricsLook(state: state).islandAccent)
        }
    }
}

struct IslandLeadingView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        IslandGlyphView(state: state, size: 40)
            .padding(.leading, 4)
    }
}

struct IslandTrailingView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
            .font(.title3.weight(.semibold))
            .foregroundStyle(LyricsLook(state: state).islandAccent)
            .padding(.trailing, 4)
    }
}

struct IslandCenterView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        Text(trackSummary(state))
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.68))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

struct IslandBottomView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !state.previousLine.isEmpty {
                DimLyricLine(line: state.previousLine, color: Color.white, opacity: 0.4)
            }
            Text(state.currentLine)
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
            if !state.nextLine.isEmpty {
                DimLyricLine(line: state.nextLine, color: Color.white, opacity: 0.55)
            }
            SongProgressView(state: state)
                .tint(LyricsLook(state: state).islandAccent)
                .padding(.top, 3)
        }
        .padding(.horizontal, 4)
    }
}

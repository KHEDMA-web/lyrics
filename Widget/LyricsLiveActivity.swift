import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

// Design « Plein cadre » : la pochette floutée en fond, la ligne en cours en très grand et
// très gras, calée à gauche. Tout est fixe (un widget ne peut pas s'animer en continu).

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
                .activitySystemActionForegroundColor(Color.white)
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
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 84)
                    .contentTransition(.opacity)
            } minimal: {
                IslandGlyphView(state: context.state, size: 20)
            }
            .keylineTint(context.state.palette.accentColor)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

// MARK: - Fond selon le réglage

/// Fond de la Live Activity : noir si l'utilisateur l'a choisi, sinon la pochette floutée
/// (l'ancien réglage « blanc » est traité comme « pochette »).
struct LyricsLook {
    let isBlack: Bool
    let palette: ArtworkPalette

    init(state: LyricsActivityAttributes.ContentState) {
        isBlack = state.theme == .noir
        palette = state.palette
    }

    /// Teinte de fond donnée au système (le fond est dessiné par-dessus).
    var backgroundTint: Color {
        isBlack ? Color.black : palette.bottomColor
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

/// Fond plein cadre : dégradé des couleurs de la pochette, pochette floutée, voile sombre.
struct ActivityBackgroundView: View {
    let look: LyricsLook
    let image: UIImage?

    var body: some View {
        if look.isBlack {
            Color.black
        } else {
            ZStack {
                LinearGradient(
                    colors: [look.palette.topColor, look.palette.bottomColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
                blurredCover
                LinearGradient(
                    colors: [Color.black.opacity(0.18), Color.black.opacity(0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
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
                    .scaleEffect(1.5)
                    .saturation(1.25)
                    .blur(radius: 30)
                    .opacity(0.9)
                    .clipped()
            }
        }
    }
}

// MARK: - Petite pochette

/// Petite pochette aux coins arrondis (ligne de titre, Dynamic Island).
struct ActivityCoverView: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        coverContent
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }

    @ViewBuilder
    private var coverContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color.white.opacity(0.18)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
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
            .tint(Color.white)
        } else {
            ProgressView(value: state.progress)
                .progressViewStyle(.linear)
                .tint(Color.white)
        }
    }
}

// MARK: - Textes partagés

/// La ligne chantée : très grasse, serrée, sur deux lignes au plus.
struct CurrentLyricLine: View {
    let line: String
    let size: CGFloat

    var body: some View {
        Text(line)
            .font(.system(size: size, weight: .heavy))
            .tracking(-size * 0.025)
            .foregroundStyle(Color.white)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
    }
}

/// La ligne suivante, estompée.
struct NextLyricLine: View {
    let line: String
    let size: CGFloat

    var body: some View {
        Text(line)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.55))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
    }
}

/// « Titre · Artiste » en petit.
struct TrackCaptionText: View {
    let state: LyricsActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        Text(trackSummary(state))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.74))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

// MARK: - CarPlay (famille .small)

/// La tuile CarPlay : pas de pochette, toute la place va à la ligne en cours.
/// Si la tuile est trop basse, la ligne suivante disparaît d'abord, puis le titre.
struct SmallLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        ViewThatFits(in: .vertical) {
            column(showCaption: true, showNext: true)
            column(showCaption: true, showNext: false)
            column(showCaption: false, showNext: false)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(ActivityBackgroundView(look: LyricsLook(state: state), image: decodeCover(state)))
    }

    private func column(showCaption: Bool, showNext: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if showCaption {
                TrackCaptionText(state: state, size: 11.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 6)
            CurrentLyricLine(line: state.currentLine, size: 28)
            if showNext && !state.nextLine.isEmpty {
                NextLyricLine(line: state.nextLine, size: 15)
                    .padding(.top, 5)
            }
            Spacer(minLength: 8)
            SongProgressView(state: state)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Écran verrouillé (famille .medium)

struct LockScreenLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ActivityCoverView(image: decodeCover(state), size: 26)
                TrackCaptionText(state: state, size: 12)
                Spacer(minLength: 0)
                if !state.isPlaying {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
            CurrentLyricLine(line: state.currentLine, size: 25)
                .padding(.top, 12)
            if !state.nextLine.isEmpty {
                NextLyricLine(line: state.nextLine, size: 15)
                    .padding(.top, 6)
            }
            SongProgressView(state: state)
                .padding(.top, 14)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ActivityBackgroundView(look: LyricsLook(state: state), image: decodeCover(state)))
    }
}

// MARK: - Dynamic Island

/// Petite pochette pour l'île ; un micro si la pochette n'est pas disponible.
struct IslandGlyphView: View {
    let state: LyricsActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if state.artwork != nil {
            ActivityCoverView(image: decodeCover(state), size: size)
        } else {
            Image(systemName: "music.mic")
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(Color.white)
        }
    }
}

struct IslandLeadingView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        IslandGlyphView(state: state, size: 36)
            .padding(.leading, 4)
    }
}

struct IslandTrailingView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(.trailing, 4)
    }
}

struct IslandCenterView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        TrackCaptionText(state: state, size: 12)
    }
}

struct IslandBottomView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CurrentLyricLine(line: state.currentLine, size: 23)
            if !state.nextLine.isEmpty {
                NextLyricLine(line: state.nextLine, size: 14)
                    .padding(.top, 5)
            }
            SongProgressView(state: state)
                .padding(.top, 10)
        }
        .padding(.horizontal, 4)
    }
}

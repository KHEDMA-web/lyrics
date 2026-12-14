import ActivityKit
import SwiftUI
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
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeadingView()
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
                Image(systemName: "music.mic")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ParolesPalette.accent)
            } compactTrailing: {
                Text(context.state.currentLine)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 84)
                    .contentTransition(.opacity)
            } minimal: {
                Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ParolesPalette.accent)
            }
            .keylineTint(ParolesPalette.accent)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

// MARK: - Couleurs

enum ParolesPalette {
    /// Rose corail, l'accent de l'app.
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.58)
    /// Fond de l'écran verrouillé : violet nuit presque noir.
    static let lockBackground = Color(red: 0.07, green: 0.05, blue: 0.13)
}

// MARK: - Aiguillage selon la famille

/// Choisit la mise en page : `.small` pour CarPlay (et l'Apple Watch), sinon l'écran verrouillé.
struct LyricsActivityView: View {
    let state: LyricsActivityAttributes.ContentState
    @Environment(\.activityFamily) private var activityFamily

    var body: some View {
        if activityFamily == .small {
            // CarPlay : couleurs système, pour rester lisible en mode clair comme en mode sombre.
            SmallLyricsView(state: state)
                .activityBackgroundTint(nil)
                .activitySystemActionForegroundColor(Color.primary)
        } else {
            LockScreenLyricsView(state: state)
                .activityBackgroundTint(ParolesPalette.lockBackground.opacity(0.82))
                .activitySystemActionForegroundColor(Color.white)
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

// MARK: - Texte partagé

private func trackSummary(_ state: LyricsActivityAttributes.ContentState) -> String {
    if state.title.isEmpty && state.artist.isEmpty { return "Paroles" }
    if state.artist.isEmpty { return state.title }
    if state.title.isEmpty { return state.artist }
    return state.title + " · " + state.artist
}

// MARK: - CarPlay (famille .small)

/// Lisible d'un coup d'œil au volant : la ligne en cours en grand, la suivante en retrait.
struct SmallLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            titleRow
            Spacer(minLength: 0)
            Text(state.currentLine)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
            nextLine
            Spacer(minLength: 0)
            SongProgressView(state: state)
                .tint(Color.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var titleRow: some View {
        HStack(spacing: 4) {
            Image(systemName: state.isPlaying ? "music.note" : "pause.fill")
                .font(.caption2.weight(.semibold))
            Text(trackSummary(state))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.secondary)
    }

    @ViewBuilder
    private var nextLine: some View {
        if !state.nextLine.isEmpty {
            Text(state.nextLine)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
        }
    }
}

// MARK: - Écran verrouillé (famille .medium)

struct LockScreenLyricsView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            lyrics
            SongProgressView(state: state)
                .tint(ParolesPalette.accent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(ParolesPalette.accent)
            Text(trackSummary(state))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
            Spacer(minLength: 6)
            Image(systemName: "music.mic")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.45))
        }
    }

    private var lyrics: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.currentLine)
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
            }
        }
    }
}

// MARK: - Dynamic Island (vue étendue)

struct IslandLeadingView: View {
    var body: some View {
        Image(systemName: "music.mic")
            .font(.title3.weight(.semibold))
            .foregroundStyle(ParolesPalette.accent)
            .padding(.leading, 4)
    }
}

struct IslandTrailingView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.8))
            .padding(.trailing, 4)
    }
}

struct IslandCenterView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        Text(trackSummary(state))
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.65))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

struct IslandBottomView: View {
    let state: LyricsActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.currentLine)
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
            }
            SongProgressView(state: state)
                .tint(ParolesPalette.accent)
                .padding(.top, 2)
        }
        .padding(.horizontal, 4)
    }
}

import ActivityKit
import Foundation

/// Démarre, met à jour et arrête la Live Activity qui s'affiche sur CarPlay.
@MainActor
final class LiveActivityManager {
    enum LiveError: LocalizedError {
        case disabled
        var errorDescription: String? {
            "Les Activités en direct sont désactivées pour Paroles (Réglages > Paroles)."
        }
    }

    private var activity: Activity<LyricsActivityAttributes>?
    private var lastState: LyricsActivityAttributes.ContentState?
    private var pending: Task<Void, Never>?

    var isActive: Bool {
        guard let activity else { return false }
        return activity.activityState == .active
    }

    /// À appeler quand l'app est au premier plan (exigence d'iOS).
    func start(with state: LyricsActivityAttributes.ContentState) async throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw LiveError.disabled }
        // On ferme les anciennes activités restées ouvertes.
        for old in Activity<LyricsActivityAttributes>.activities {
            await old.end(nil, dismissalPolicy: .immediate)
        }
        activity = try Activity.request(
            attributes: LyricsActivityAttributes(),
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        )
        lastState = state
    }

    /// Met à jour l'affichage. Les mises à jour sont envoyées dans l'ordre, sans doublon.
    func update(_ state: LyricsActivityAttributes.ContentState) {
        guard let activity, state != lastState else { return }
        lastState = state
        let previous = pending
        pending = Task {
            await previous?.value
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func stop() async {
        pending?.cancel()
        pending = nil
        if let activity {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
        lastState = nil
    }
}

import SwiftUI

// MARK: - Écran principal

/// L'écran karaoké : en-tête du morceau, paroles défilantes, progression et réglages.
struct ContentView: View {
    @EnvironmentObject var engine: LyricsEngine
    @Environment(\.scenePhase) private var scenePhase
    @State private var showCalibration = false

    var body: some View {
        ZStack {
            AuroraBackground(hue: trackHue)
            mainColumn
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await engine.appBecameActive() }
            }
        }
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            header
            lyricsArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.35), value: engine.lyricsStatus)
            messageBanner
            TrackProgressBar(position: engine.position, duration: engine.track?.duration ?? 0)
                .padding(.horizontal, 24)
                .padding(.top, 10)
            calibrationSlot
            bottomBar
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            playIndicator
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(headerSubtitle)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            routeBadge
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .animation(.easeInOut(duration: 0.3), value: engine.track)
    }

    private var playIndicator: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.12))
            playIndicatorSymbol
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel(Text(engine.isPlaying ? "Lecture en cours" : "En pause"))
    }

    @ViewBuilder
    private var playIndicatorSymbol: some View {
        if engine.isPlaying {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: engine.isPlaying)
        } else if engine.track != nil {
            Image(systemName: "pause.fill")
        } else {
            Image(systemName: "music.note")
        }
    }

    private var routeBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: engine.isCarRoute ? "car.fill" : "iphone")
                .font(.system(size: 11, weight: .semibold))
            Text(engine.isCarRoute ? "CarPlay" : "iPhone")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Color.white.opacity(engine.isCarRoute ? 1.0 : 0.75))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(Color.white.opacity(engine.isCarRoute ? 0.24 : 0.1))
        )
        .overlay(
            Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.5)
        )
        .animation(.easeInOut(duration: 0.3), value: engine.isCarRoute)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(engine.isCarRoute ? "Sortie audio : CarPlay" : "Sortie audio : iPhone"))
    }

    private var headerTitle: String {
        guard let track = engine.track else { return "Paroles" }
        return track.title.isEmpty ? "Morceau en cours" : track.title
    }

    private var headerSubtitle: String {
        guard let track = engine.track else {
            return engine.isRunning ? "Rien en lecture" : "Karaoké pour Apple Music"
        }
        if track.artist.isEmpty {
            return engine.isPlaying ? "En lecture" : "En pause"
        }
        return track.artist
    }

    /// Teinte du fond, dérivée du morceau : chaque titre a sa propre ambiance.
    private var trackHue: Double {
        guard let key = engine.track?.key, !key.isEmpty else { return 0.72 }
        var total: UInt32 = 7
        for scalar in key.unicodeScalars {
            total = total &* 31 &+ scalar.value
        }
        return Double(total % 360) / 360.0
    }

    // MARK: Paroles et états vides

    @ViewBuilder
    private var lyricsArea: some View {
        if !engine.lines.isEmpty {
            LyricsListView(
                lines: engine.lines,
                currentIndex: engine.currentIndex,
                isPlaying: engine.isPlaying
            )
            .transition(.opacity)
        } else if !engine.isRunning {
            EmptyStateView(
                symbol: "music.mic",
                title: "Prêt à chanter ?",
                subtitle: "Appuie sur Démarrer, puis lance un morceau dans Apple Music."
            )
            .transition(.opacity)
        } else {
            runningEmptyState
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var runningEmptyState: some View {
        if engine.lyricsStatus == .idle {
            EmptyStateView(
                symbol: "music.note",
                title: "En attente de musique",
                subtitle: "Lance un morceau dans Apple Music."
            )
        } else if engine.lyricsStatus == .unsynced {
            EmptyStateView(
                symbol: "text.alignleft",
                title: "Paroles non synchronisées",
                subtitle: "Ce morceau a des paroles, mais sans minutage."
            )
        } else if engine.lyricsStatus == .instrumental {
            EmptyStateView(
                symbol: "pianokeys",
                title: "Instrumental",
                subtitle: "Rien à chanter ici, profite de la musique."
            )
        } else if engine.lyricsStatus == .notFound {
            VStack(spacing: 18) {
                EmptyStateView(
                    symbol: "magnifyingglass",
                    title: "Paroles introuvables",
                    subtitle: "Aucune parole synchronisée pour ce morceau."
                )
                .fixedSize(horizontal: false, vertical: true)
                reloadButton
            }
        } else {
            SearchingStateView()
        }
    }

    private var reloadButton: some View {
        Button {
            Task { await engine.reloadLyrics() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                Text("Recharger les paroles")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(0.14)))
            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(engine.track == nil)
        .opacity(engine.track == nil ? 0.45 : 1.0)
    }

    // MARK: Message

    @ViewBuilder
    private var messageBanner: some View {
        if let message = engine.message {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.78, blue: 0.35))
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.6, blue: 0.2).opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 1.0, green: 0.7, blue: 0.3).opacity(0.3), lineWidth: 0.5)
            )
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    // MARK: Réglage de la synchronisation

    @ViewBuilder
    private var calibrationSlot: some View {
        if showCalibration {
            calibrationPanel
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var calibrationPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            calibrationHeader
            calibrationControls
            calibrationHelp
            calibrationActions
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .sensoryFeedback(.selection, trigger: engine.activeOffset)
    }

    private var calibrationHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Synchronisation")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                HStack(spacing: 5) {
                    Image(systemName: engine.isCarRoute ? "car.fill" : "iphone")
                        .font(.system(size: 11, weight: .semibold))
                    Text(engine.isCarRoute ? "Profil voiture" : "Profil téléphone")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.white.opacity(0.6))
            }
            Spacer(minLength: 8)
            Text(offsetText(engine.activeOffset))
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.white)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: engine.activeOffset)
                .accessibilityLabel(Text("Décalage \(offsetText(engine.activeOffset))"))
        }
    }

    private var calibrationControls: some View {
        HStack(spacing: 12) {
            stepButton(symbol: "minus", delta: -0.1, label: "Avancer les paroles de 0,1 seconde")
            Slider(value: $engine.activeOffset, in: -3...3, step: 0.05)
                .tint(Color.white)
                .accessibilityLabel(Text("Décalage des paroles"))
            stepButton(symbol: "plus", delta: 0.1, label: "Retarder les paroles de 0,1 seconde")
        }
    }

    private func stepButton(symbol: String, delta: Double, label: String) -> some View {
        Button {
            nudgeOffset(by: delta)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(label))
    }

    private var calibrationHelp: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Si les paroles arrivent trop tôt, augmente. Trop tard, diminue.")
            Text(engine.isCarRoute
                 ? "Ce réglage est gardé pour la voiture (CarPlay)."
                 : "Ce réglage est gardé pour le téléphone.")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.55))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var calibrationActions: some View {
        HStack(spacing: 10) {
            reloadButton
            Spacer(minLength: 0)
            Button {
                engine.activeOffset = 0
            } label: {
                Text("Remettre à zéro")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .buttonStyle(PressableButtonStyle())
        }
    }

    private func nudgeOffset(by delta: Double) {
        let raw = engine.activeOffset + delta
        let rounded = (raw * 100).rounded() / 100
        engine.activeOffset = min(max(rounded, -3), 3)
    }

    /// Affiche le décalage à la française : « +0,30 s ».
    private func offsetText(_ value: Double) -> String {
        if abs(value) < 0.005 { return "0,00 s" }
        let raw = String(format: "%+.2f", value)
        return raw.replacingOccurrences(of: ".", with: ",") + " s"
    }

    // MARK: Barre du bas

    private var bottomBar: some View {
        HStack(spacing: 12) {
            calibrationToggle
            startStopButton
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .sensoryFeedback(.impact, trigger: engine.isRunning)
    }

    private var calibrationToggle: some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
                showCalibration.toggle()
            }
        } label: {
            Image(systemName: showCalibration ? "chevron.down" : "slider.horizontal.3")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Color.white.opacity(showCalibration ? 0.26 : 0.14)))
                .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(showCalibration ? "Fermer le réglage de synchronisation" : "Régler la synchronisation"))
    }

    private var startStopButton: some View {
        Button {
            Task { await engine.toggle() }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: engine.isRunning ? "stop.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                Text(engine.isRunning ? "Arrêter" : "Démarrer")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
            }
            .foregroundStyle(engine.isRunning ? Color.white : Color.black)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                Capsule().fill(engine.isRunning ? Color.white.opacity(0.16) : Color.white)
            )
            .overlay(
                Capsule().stroke(Color.white.opacity(engine.isRunning ? 0.16 : 0.0), lineWidth: 0.5)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .animation(.easeInOut(duration: 0.25), value: engine.isRunning)
    }
}

// MARK: - Liste des paroles

/// Paroles défilantes : la ligne en cours est nette et centrée, les autres s'effacent.
private struct LyricsListView: View {
    let lines: [LyricLine]
    let currentIndex: Int?
    let isPlaying: Bool

    /// Identifiant de la ligne d'introduction (avant la première parole).
    private static let introID: Int = -1

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    lyricsStack
                        .padding(.horizontal, 24)
                        .padding(.vertical, geo.size.height * 0.42)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    scroll(proxy, to: currentIndex, animated: false)
                }
                .onChange(of: currentIndex) { _, newValue in
                    scroll(proxy, to: newValue, animated: true)
                }
                .onChange(of: lines) { _, _ in
                    scroll(proxy, to: currentIndex, animated: false)
                }
            }
        }
        .mask(edgeFade)
    }

    private var lyricsStack: some View {
        VStack(alignment: .leading, spacing: 22) {
            introRow
                .id(LyricsListView.introID)
            ForEach(lines) { line in
                LyricRow(text: line.display, distance: distance(of: line.id))
                    .id(line.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: currentIndex)
    }

    private var introRow: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 34, weight: .heavy))
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: currentIndex == nil && isPlaying)
            .foregroundStyle(Color.white)
            .opacity(currentIndex == nil ? 1.0 : 0.18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
    }

    private var edgeFade: some View {
        LinearGradient(
            stops: [
                Gradient.Stop(color: Color.clear, location: 0.0),
                Gradient.Stop(color: Color.black, location: 0.16),
                Gradient.Stop(color: Color.black, location: 0.8),
                Gradient.Stop(color: Color.clear, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Écart avec la ligne en cours (négatif = déjà chantée). Avant la première ligne, tout est à venir.
    private func distance(of index: Int) -> Int {
        guard let current = currentIndex else { return index + 1 }
        return index - current
    }

    private func scroll(_ proxy: ScrollViewProxy, to index: Int?, animated: Bool) {
        let target: Int = index ?? LyricsListView.introID
        if animated {
            withAnimation(.easeInOut(duration: 0.55)) {
                proxy.scrollTo(target, anchor: .center)
            }
        } else {
            proxy.scrollTo(target, anchor: .center)
        }
    }
}

/// Une ligne de paroles, plus ou moins mise en avant selon sa distance à la ligne en cours.
private struct LyricRow: View {
    let text: String
    let distance: Int

    private var isCurrent: Bool { distance == 0 }

    private var rowOpacity: Double {
        if isCurrent { return 1.0 }
        if distance < 0 { return 0.26 }
        if distance == 1 { return 0.5 }
        return 0.32
    }

    private var rowBlur: CGFloat {
        let gap = abs(distance)
        if gap < 2 { return 0 }
        return min(CGFloat(gap - 1) * 0.6, 1.8)
    }

    var body: some View {
        Text(text)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(isCurrent ? 1.0 : 0.9, anchor: .leading)
            .opacity(rowOpacity)
            .blur(radius: rowBlur)
            .shadow(color: Color.white.opacity(isCurrent ? 0.3 : 0.0), radius: 14, x: 0, y: 0)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

// MARK: - États vides

private struct EmptyStateView: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.1))
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
                Image(systemName: symbol)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .frame(width: 92, height: 92)
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SearchingStateView: View {
    var body: some View {
        VStack(spacing: 18) {
            ProgressView()
                .controlSize(.large)
                .tint(Color.white)
            Text("Recherche des paroles…")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Progression

private struct TrackProgressBar: View {
    let position: Double
    let duration: Double

    private var fraction: Double {
        guard duration > 0, position.isFinite else { return 0 }
        return min(max(position / duration, 0), 1)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                    Capsule()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: max(4, geo.size.width * CGFloat(fraction)))
                        .animation(.linear(duration: 0.1), value: fraction)
                }
            }
            .frame(height: 4)
            HStack {
                Text(Self.clock(position))
                Spacer()
                Text(duration > 0 ? "-" + Self.clock(duration - position) : "--:--")
            }
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.5))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Progression du morceau"))
        .accessibilityValue(Text("\(Int(fraction * 100)) %"))
    }

    private static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Fond animé

/// Fond sombre et vivant : trois halos colorés qui dérivent lentement, teintés selon le morceau.
private struct AuroraBackground: View {
    let hue: Double
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Color(red: 0.03, green: 0.03, blue: 0.06)
                halo(shift: 0.0, saturation: 0.75, brightness: 0.75, size: w * 1.25)
                    .offset(x: drift ? -w * 0.32 : w * 0.12, y: drift ? -h * 0.3 : -h * 0.16)
                halo(shift: 0.1, saturation: 0.7, brightness: 0.6, size: w * 1.1)
                    .offset(x: drift ? w * 0.36 : -w * 0.1, y: drift ? h * 0.08 : h * 0.26)
                halo(shift: 0.86, saturation: 0.8, brightness: 0.5, size: w * 1.0)
                    .offset(x: drift ? -w * 0.18 : w * 0.3, y: drift ? h * 0.4 : h * 0.34)
                LinearGradient(
                    colors: [Color.black.opacity(0.2), Color.black.opacity(0.62)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: w, height: h)
            .clipped()
            .animation(.easeInOut(duration: 1.6), value: hue)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
        .accessibilityHidden(true)
    }

    private func halo(shift: Double, saturation: Double, brightness: Double, size: CGFloat) -> some View {
        let shifted = (hue + shift).truncatingRemainder(dividingBy: 1.0)
        return Circle()
            .fill(Color(hue: shifted, saturation: saturation, brightness: brightness))
            .frame(width: size, height: size)
            .blur(radius: 90)
            .opacity(0.6)
    }
}

// MARK: - Style de bouton

/// Léger enfoncement au toucher, comme les boutons d'Apple Music.
private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

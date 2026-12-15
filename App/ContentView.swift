import SwiftUI
import UIKit

// Design « Plein cadre » : la pochette floutée remplit l'écran, les paroles en très grand,
// calées à gauche, presque aucune interface.

private enum PlayerPanel {
    case sync
    case style
}

/// Police des paroles et des grands titres : SF Pro très grasse.
private func heavyFont(_ size: CGFloat) -> Font {
    Font.system(size: size, weight: .heavy)
}

// MARK: - Écran principal

struct ContentView: View {
    @EnvironmentObject var engine: LyricsEngine
    @Environment(\.scenePhase) private var scenePhase
    @State private var panel: PlayerPanel? = nil

    /// Fond noir choisi ; sinon (pochette, ou ancien réglage « blanc ») la pochette floutée.
    private var isBlackTheme: Bool { engine.theme == .noir }

    var body: some View {
        ZStack {
            PlayerBackground(isBlack: isBlackTheme, palette: engine.palette, artwork: engine.artwork)
            mainColumn
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // L'ancien réglage « pochette : aucune » empêchait l'envoi de la miniature à CarPlay.
            // Ce design a toujours besoin de la pochette (pour le fond flouté).
            if engine.coverStyle != .pochette {
                engine.coverStyle = .pochette
            }
        }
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
                .padding(.horizontal, 26)
                .padding(.top, 10)
            panelSlot
            bottomBar
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            SmallCover(image: engine.artwork, size: 46)
                .scaleEffect(engine.isPlaying || engine.track == nil ? 1.0 : 0.88)
                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: engine.isPlaying)
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                headerSubtitleRow
            }
            Spacer(minLength: 8)
            routeBadge
        }
        .padding(.leading, 26)
        .padding(.trailing, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .animation(.easeInOut(duration: 0.3), value: engine.track)
    }

    private var headerSubtitleRow: some View {
        HStack(spacing: 5) {
            if engine.track != nil && !engine.isPlaying {
                Image(systemName: "pause.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.65))
                    .accessibilityLabel(Text("En pause"))
            }
            Text(headerSubtitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.65))
                .lineLimit(1)
        }
    }

    private var routeBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: engine.isCarRoute ? "car.fill" : "iphone")
                .font(.system(size: 11, weight: .semibold))
            Text(engine.isCarRoute ? "CarPlay" : "iPhone")
                .font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.16)))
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
            emptyState(
                symbol: "music.mic",
                title: "Prêt à chanter ?",
                subtitle: "Appuie sur le bouton lecture, puis lance un morceau dans Apple Music."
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
            emptyState(
                symbol: "music.note",
                title: "En attente de musique",
                subtitle: "Lance un morceau dans Apple Music."
            )
        } else if engine.lyricsStatus == .unsynced {
            emptyState(
                symbol: "text.alignleft",
                title: "Paroles non synchronisées",
                subtitle: "Ce morceau a des paroles, mais sans minutage."
            )
        } else if engine.lyricsStatus == .instrumental {
            emptyState(
                symbol: "pianokeys",
                title: "Instrumental",
                subtitle: "Rien à chanter ici, profite de la musique."
            )
        } else if engine.lyricsStatus == .notFound {
            emptyState(
                symbol: "magnifyingglass",
                title: "Paroles introuvables",
                subtitle: "Aucune parole synchronisée pour ce morceau.",
                showsReload: true
            )
        } else {
            searchingState
        }
    }

    /// État vide dans le même langage que les paroles : grand titre gras, calé à gauche.
    private func emptyState(symbol: String, title: String, subtitle: String, showsReload: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.55))
            Text(title)
                .font(heavyFont(38))
                .tracking(-1)
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.system(size: 20, weight: .bold))
                .tracking(-0.3)
                .foregroundStyle(Color.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            if showsReload {
                reloadButton
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var searchingState: some View {
        VStack(alignment: .leading, spacing: 16) {
            ProgressView()
                .controlSize(.large)
                .tint(Color.white)
            Text("Recherche des paroles…")
                .font(heavyFont(34))
                .tracking(-0.9)
                .foregroundStyle(Color.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var reloadButton: some View {
        Button {
            Task { await engine.reloadLyrics() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                Text("Recharger les paroles")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(0.16)))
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
                    .foregroundStyle(Color.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.35))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 1.0, green: 0.7, blue: 0.3).opacity(0.4), lineWidth: 0.5)
            )
            .padding(.horizontal, 22)
            .padding(.top, 8)
        }
    }

    // MARK: Panneaux (synchronisation, fond)

    @ViewBuilder
    private var panelSlot: some View {
        if panel == .sync {
            panelCard(calibrationContent)
                .sensoryFeedback(.selection, trigger: engine.activeOffset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if panel == .style {
            panelCard(styleContent)
                .sensoryFeedback(.selection, trigger: engine.theme)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func panelCard<Content: View>(_ content: Content) -> some View {
        content
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white.opacity(0.13), lineWidth: 0.5)
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)
    }

    // MARK: Réglage de la synchronisation

    private var calibrationContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            calibrationHeader
            calibrationControls
            calibrationHelp
            calibrationActions
        }
    }

    private var calibrationHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Synchronisation")
                    .font(.system(size: 17, weight: .bold))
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
                .font(heavyFont(26).monospacedDigit())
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
                    .font(.system(size: 14, weight: .semibold))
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

    // MARK: Choix du fond

    private var styleContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fond")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.white)
            HStack(spacing: 10) {
                backgroundChipButton(black: false)
                backgroundChipButton(black: true)
            }
            Text("Le fond choisi s'applique aussi sur CarPlay et l'écran verrouillé.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func backgroundChipButton(black: Bool) -> some View {
        let isSelected = isBlackTheme == black
        return Button {
            withAnimation(.easeInOut(duration: 0.45)) {
                engine.theme = black ? .noir : .pochette
            }
        } label: {
            BackgroundChip(
                isBlack: black,
                palette: engine.palette,
                artwork: engine.artwork,
                isSelected: isSelected
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(black ? "Fond noir" : "Fond pochette floutée"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Barre du bas

    private var bottomBar: some View {
        HStack(spacing: 0) {
            ghostButton(.style, symbol: "circle.lefthalf.filled", label: "Choisir le fond")
            Spacer(minLength: 0)
            startStopButton
            Spacer(minLength: 0)
            ghostButton(.sync, symbol: "slider.horizontal.3", label: "Régler la synchronisation")
        }
        .padding(.horizontal, 60)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .sensoryFeedback(.impact, trigger: engine.isRunning)
    }

    private func ghostButton(_ kind: PlayerPanel, symbol: String, label: String) -> some View {
        let isOpen = panel == kind
        return Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
                panel = isOpen ? nil : kind
            }
        } label: {
            Image(systemName: isOpen ? "chevron.down" : symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(isOpen ? 0.18 : 0.0)))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(isOpen ? "Fermer le panneau" : label))
    }

    private var startStopButton: some View {
        Button {
            Task { await engine.toggle() }
        } label: {
            Image(systemName: engine.isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color(white: 0.07))
                .frame(width: 68, height: 68)
                .background(Circle().fill(Color.white))
                .shadow(color: Color.black.opacity(0.25), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(engine.isRunning ? "Arrêter" : "Démarrer"))
    }
}

// MARK: - Fond

/// Fond plein cadre : la pochette floutée par-dessus le dégradé de ses couleurs, ou du noir.
private struct PlayerBackground: View {
    let isBlack: Bool
    let palette: ArtworkPalette
    let artwork: UIImage?

    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if !isBlack {
                    LinearGradient(
                        colors: [palette.topColor, palette.bottomColor],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    artLayer(in: geo.size)
                    LinearGradient(
                        colors: [Color.black.opacity(0.18), Color.black.opacity(0.5)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.9), value: palette)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 20).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
        .accessibilityHidden(true)
    }

    /// La pochette, floutée en petit puis agrandie : de grandes plages de couleur qui bougent très lentement.
    @ViewBuilder
    private func artLayer(in size: CGSize) -> some View {
        if let artwork {
            let side: CGFloat = 72
            let fill = max(size.width, size.height) / side * 1.35
            Image(uiImage: artwork)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipped()
                .saturation(1.25)
                .blur(radius: 8)
                .scaleEffect(fill * (breathe ? 1.12 : 1.0))
                .rotationEffect(.degrees(breathe ? 6 : -6))
                .opacity(0.92)
        }
    }
}

// MARK: - Pochette

private struct SmallCover: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        coverContent
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .shadow(color: Color.black.opacity(0.35), radius: 9, x: 0, y: 6)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var coverContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color.white.opacity(0.16)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
        }
    }
}

// MARK: - Pastille de fond

/// Aperçu miniature d'un fond : trois « lignes de paroles » sur le fond en question.
private struct BackgroundChip: View {
    let isBlack: Bool
    let palette: ArtworkPalette
    let artwork: UIImage?
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 7) {
            ZStack(alignment: .leading) {
                chipBackground
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(Color.white.opacity(0.35)).frame(width: 34, height: 4)
                    Capsule().fill(Color.white).frame(width: 58, height: 7)
                    Capsule().fill(Color.white.opacity(0.35)).frame(width: 28, height: 4)
                }
                .padding(.leading, 14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(isSelected ? 1.0 : 0.2), lineWidth: isSelected ? 2.5 : 0.5)
            )
            Text(isBlack ? "Noir" : "Pochette floutée")
                .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                .foregroundStyle(Color.white.opacity(isSelected ? 1.0 : 0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private var chipBackground: some View {
        if isBlack {
            Color.black
        } else {
            ZStack {
                LinearGradient(
                    colors: [palette.topColor, palette.bottomColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
                chipArtwork
                Color.black.opacity(0.25)
            }
        }
    }

    @ViewBuilder
    private var chipArtwork: some View {
        if let artwork {
            GeometryReader { geo in
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(1.5)
                    .blur(radius: 14)
                    .clipped()
            }
        }
    }
}

// MARK: - Liste des paroles

/// Paroles défilantes en très grand : la ligne en cours est blanche et nette, les autres s'effacent.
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
                        .padding(.horizontal, 26)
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
        VStack(alignment: .leading, spacing: 20) {
            introRow
                .id(LyricsListView.introID)
            ForEach(lines) { line in
                LyricRow(line: line.display, distance: distance(of: line.id))
                    .id(line.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: currentIndex)
    }

    private var introRow: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 38, weight: .heavy))
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: currentIndex == nil && isPlaying)
            .foregroundStyle(Color.white)
            .opacity(currentIndex == nil ? 1.0 : 0.2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
    }

    private var edgeFade: some View {
        LinearGradient(
            stops: [
                Gradient.Stop(color: Color.clear, location: 0.0),
                Gradient.Stop(color: Color.black, location: 0.14),
                Gradient.Stop(color: Color.black, location: 0.84),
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

/// Une ligne de paroles. Toutes sont composées à la même taille ; les lignes voisines sont
/// réduites, estompées et légèrement floutées, pour que la mise en page ne saute pas.
private struct LyricRow: View {
    let line: String
    let distance: Int

    private var isCurrent: Bool { distance == 0 }

    private var rowOpacity: Double {
        if isCurrent { return 1.0 }
        if distance == 1 { return 0.5 }
        return 0.3
    }

    private var rowBlur: CGFloat {
        abs(distance) > 1 ? 1.2 : 0
    }

    var body: some View {
        Text(line)
            .font(heavyFont(38))
            .tracking(-1)
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(isCurrent ? 1.0 : 0.82, anchor: .leading)
            .opacity(rowOpacity)
            .blur(radius: rowBlur)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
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
        VStack(spacing: 7) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(4, geo.size.width * CGFloat(fraction)))
                        .animation(.linear(duration: 0.1), value: fraction)
                }
            }
            .frame(height: 4)
            HStack {
                Text(TrackProgressBar.clock(position))
                Spacer()
                Text(duration > 0 ? "-" + TrackProgressBar.clock(duration - position) : "--:--")
            }
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.55))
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

// MARK: - Style de bouton

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

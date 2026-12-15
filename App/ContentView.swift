import SwiftUI
import UIKit

// MARK: - Couleurs du lecteur

/// Couleurs de l'interface selon le fond choisi (pochette, noir, blanc).
private struct PlayerLook {
    let theme: LyricsTheme
    let palette: ArtworkPalette

    var isLight: Bool { theme == .blanc }
    /// Couleur du texte et des pictos.
    var text: Color { isLight ? Color.black : Color.white }
    /// Couleur opposée (texte posé sur un bouton plein).
    var inverse: Color { isLight ? Color.white : Color.black }
    /// Couleur vive : celle de la pochette, ou le texte sur fond uni.
    var accent: Color { theme == .pochette ? palette.accentColor : text }
}

private enum PlayerPanel {
    case sync
    case style
}

// MARK: - Écran principal

/// Le lecteur de paroles : pochette, paroles défilantes, progression et réglages.
struct ContentView: View {
    @EnvironmentObject var engine: LyricsEngine
    @Environment(\.scenePhase) private var scenePhase
    @State private var panel: PlayerPanel? = nil

    private var look: PlayerLook {
        PlayerLook(theme: engine.theme, palette: engine.palette)
    }

    var body: some View {
        ZStack {
            PlayerBackground(theme: engine.theme, palette: engine.palette, artwork: engine.artwork)
            mainColumn
        }
        .preferredColorScheme(look.isLight ? .light : .dark)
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
            TrackProgressBar(
                position: engine.position,
                duration: engine.track?.duration ?? 0,
                text: look.text,
                fill: look.accent
            )
            .padding(.horizontal, 24)
            .padding(.top, 10)
            panelSlot
            bottomBar
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            headerCover
            VStack(alignment: .leading, spacing: 3) {
                Text(headerTitle)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(look.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                headerSubtitleRow
            }
            Spacer(minLength: 8)
            routeBadge
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: engine.coverStyle)
        .animation(.easeInOut(duration: 0.3), value: engine.track)
    }

    @ViewBuilder
    private var headerCover: some View {
        if engine.coverStyle != .aucune {
            CoverArtView(
                image: engine.artwork,
                style: engine.coverStyle,
                isPlaying: engine.isPlaying,
                size: 62
            )
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
    }

    private var headerSubtitleRow: some View {
        HStack(spacing: 6) {
            playIndicatorSymbol
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(look.accent)
                .accessibilityLabel(Text(engine.isPlaying ? "Lecture en cours" : "En pause"))
            Text(headerSubtitle)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(look.text.opacity(0.62))
                .lineLimit(1)
        }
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
        .foregroundStyle(look.text.opacity(engine.isCarRoute ? 1.0 : 0.75))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(look.text.opacity(engine.isCarRoute ? 0.2 : 0.09))
        )
        .overlay(
            Capsule().stroke(look.text.opacity(0.14), lineWidth: 0.5)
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

    // MARK: Paroles et états vides

    @ViewBuilder
    private var lyricsArea: some View {
        if !engine.lines.isEmpty {
            LyricsListView(
                lines: engine.lines,
                currentIndex: engine.currentIndex,
                isPlaying: engine.isPlaying,
                text: look.text,
                glows: !look.isLight
            )
            .transition(.opacity)
        } else if !engine.isRunning {
            emptyState(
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
            VStack(spacing: 20) {
                emptyState(
                    symbol: "magnifyingglass",
                    title: "Paroles introuvables",
                    subtitle: "Aucune parole synchronisée pour ce morceau."
                )
                .fixedSize(horizontal: false, vertical: true)
                reloadButton
            }
        } else {
            SearchingStateView(text: look.text)
        }
    }

    /// État vide : la pochette en grand quand un morceau joue, sinon un picto.
    private func emptyState(symbol: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 22) {
            emptyStateHero(symbol: symbol)
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(look.text)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(look.text.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func emptyStateHero(symbol: String) -> some View {
        if engine.track != nil && engine.coverStyle != .aucune {
            CoverArtView(
                image: engine.artwork,
                style: engine.coverStyle,
                isPlaying: engine.isPlaying,
                size: 190
            )
        } else {
            ZStack {
                Circle()
                    .fill(look.text.opacity(0.09))
                Circle()
                    .stroke(look.text.opacity(0.14), lineWidth: 0.5)
                Image(systemName: symbol)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(look.text.opacity(0.9))
            }
            .frame(width: 92, height: 92)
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
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(look.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(look.text.opacity(0.12)))
            .overlay(Capsule().stroke(look.text.opacity(0.14), lineWidth: 0.5))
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
                    .foregroundStyle(Color(red: 0.95, green: 0.6, blue: 0.1))
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(look.text.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.6, blue: 0.2).opacity(0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 1.0, green: 0.65, blue: 0.25).opacity(0.35), lineWidth: 0.5)
            )
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    // MARK: Panneaux (synchronisation, style)

    @ViewBuilder
    private var panelSlot: some View {
        if panel == .sync {
            panelCard(calibrationContent)
                .sensoryFeedback(.selection, trigger: engine.activeOffset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if panel == .style {
            panelCard(styleContent)
                .sensoryFeedback(.selection, trigger: engine.theme)
                .sensoryFeedback(.selection, trigger: engine.coverStyle)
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
                    .stroke(look.text.opacity(0.13), lineWidth: 0.5)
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
                    .foregroundStyle(look.text)
                HStack(spacing: 5) {
                    Image(systemName: engine.isCarRoute ? "car.fill" : "iphone")
                        .font(.system(size: 11, weight: .semibold))
                    Text(engine.isCarRoute ? "Profil voiture" : "Profil téléphone")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(look.text.opacity(0.6))
            }
            Spacer(minLength: 8)
            Text(offsetText(engine.activeOffset))
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(look.text)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: engine.activeOffset)
                .accessibilityLabel(Text("Décalage \(offsetText(engine.activeOffset))"))
        }
    }

    private var calibrationControls: some View {
        HStack(spacing: 12) {
            stepButton(symbol: "minus", delta: -0.1, label: "Avancer les paroles de 0,1 seconde")
            Slider(value: $engine.activeOffset, in: -3...3, step: 0.05)
                .tint(look.text)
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
                .foregroundStyle(look.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(look.text.opacity(0.12)))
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
        .foregroundStyle(look.text.opacity(0.55))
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
                    .foregroundStyle(look.text.opacity(0.8))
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

    // MARK: Choix du style

    private var styleContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            styleSectionTitle("Fond")
            HStack(spacing: 10) {
                ForEach(LyricsTheme.allCases) { theme in
                    themeChipButton(theme)
                }
            }
            styleSectionTitle("Pochette")
                .padding(.top, 4)
            HStack(spacing: 10) {
                ForEach(CoverStyle.allCases) { style in
                    coverChipButton(style)
                }
            }
            Text("Le style choisi s'applique aussi sur CarPlay et l'écran verrouillé.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(look.text.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func styleSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(look.text)
    }

    private func themeChipButton(_ theme: LyricsTheme) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.45)) {
                engine.theme = theme
            }
        } label: {
            ThemeChip(
                theme: theme,
                palette: engine.palette,
                isSelected: engine.theme == theme,
                text: look.text
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text("Fond : \(theme.label)"))
        .accessibilityAddTraits(engine.theme == theme ? .isSelected : [])
    }

    private func coverChipButton(_ style: CoverStyle) -> some View {
        Button {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                engine.coverStyle = style
            }
        } label: {
            CoverChip(
                style: style,
                image: engine.artwork,
                isSelected: engine.coverStyle == style,
                text: look.text
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text("Pochette : \(style.label)"))
        .accessibilityAddTraits(engine.coverStyle == style ? .isSelected : [])
    }

    // MARK: Barre du bas

    private var bottomBar: some View {
        HStack(spacing: 12) {
            panelToggle(.style, symbol: "paintpalette.fill", label: "Choisir le style")
            startStopButton
            panelToggle(.sync, symbol: "slider.horizontal.3", label: "Régler la synchronisation")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .sensoryFeedback(.impact, trigger: engine.isRunning)
    }

    private func panelToggle(_ kind: PlayerPanel, symbol: String, label: String) -> some View {
        let isOpen = panel == kind
        return Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
                panel = isOpen ? nil : kind
            }
        } label: {
            Image(systemName: isOpen ? "chevron.down" : symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(look.text)
                .frame(width: 56, height: 56)
                .background(Circle().fill(look.text.opacity(isOpen ? 0.24 : 0.12)))
                .overlay(Circle().stroke(look.text.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(isOpen ? "Fermer le panneau" : label))
    }

    private var startStopButton: some View {
        Button {
            Task { await engine.toggle() }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: engine.isRunning ? "stop.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                Text(engine.isRunning ? "Arrêter" : "Démarrer")
                    .font(.system(size: 18, weight: .bold))
            }
            .foregroundStyle(engine.isRunning ? look.text : look.inverse)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                Capsule().fill(engine.isRunning ? look.text.opacity(0.14) : look.text)
            )
            .overlay(
                Capsule().stroke(look.text.opacity(engine.isRunning ? 0.14 : 0.0), lineWidth: 0.5)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .animation(.easeInOut(duration: 0.25), value: engine.isRunning)
    }
}

// MARK: - Fond

/// Fond du lecteur : dégradé de la pochette avec l'image floutée, noir, ou blanc.
private struct PlayerBackground: View {
    let theme: LyricsTheme
    let palette: ArtworkPalette
    let artwork: UIImage?

    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack {
                baseLayer
                if theme == .pochette {
                    artLayer(in: geo.size)
                    LinearGradient(
                        colors: [Color.black.opacity(0.12), Color.black.opacity(0.5)],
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
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var baseLayer: some View {
        if theme == .pochette {
            LinearGradient(
                colors: [palette.topColor, palette.bottomColor],
                startPoint: .top,
                endPoint: .bottom
            )
        } else if theme == .noir {
            Color.black
        } else {
            Color.white
        }
    }

    /// La pochette, floutée en petit puis agrandie : de grandes taches de couleur qui bougent doucement.
    @ViewBuilder
    private func artLayer(in size: CGSize) -> some View {
        if let artwork {
            let side: CGFloat = 72
            let fill = max(size.width, size.height) / side * 1.5
            Image(uiImage: artwork)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipped()
                .blur(radius: 9)
                .scaleEffect(fill * (breathe ? 1.15 : 1.0))
                .rotationEffect(.degrees(breathe ? 10 : -10))
                .opacity(0.6)
        }
    }
}

// MARK: - Pochette

/// La pochette dans le style choisi : image carrée ou disque vinyle qui tourne.
private struct CoverArtView: View {
    let image: UIImage?
    let style: CoverStyle
    let isPlaying: Bool
    let size: CGFloat

    var body: some View {
        if style == .vinyle {
            SpinningVinyl(image: image, isPlaying: isPlaying, size: size)
        } else if style == .pochette {
            SquareCover(image: image, size: size)
                .scaleEffect(isPlaying ? 1.0 : 0.9)
                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isPlaying)
        }
    }
}

private struct SquareCover: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        coverContent
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.3), radius: size * 0.12, x: 0, y: size * 0.06)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var coverContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            CoverPlaceholder(size: size)
        }
    }
}

private struct CoverPlaceholder: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(white: 0.42), Color(white: 0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "music.note")
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
        }
    }
}

/// Disque vinyle : sillons, reflet, et la pochette en guise d'étiquette.
private struct VinylDisc: View {
    let image: UIImage?
    let size: CGFloat
    /// Rotation de l'étiquette (le reflet, lui, reste fixe).
    let angle: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.16), Color(white: 0.04)],
                        center: .center,
                        startRadius: 0,
                        endRadius: size / 2
                    )
                )
            grooves
            sheen
            label
            Circle()
                .fill(Color(white: 0.05))
                .frame(width: size * 0.055, height: size * 0.055)
            Circle()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.5)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.35), radius: size * 0.1, x: 0, y: size * 0.05)
        .accessibilityHidden(true)
    }

    private var grooves: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                    .frame(
                        width: size * (0.5 + 0.08 * CGFloat(index)),
                        height: size * (0.5 + 0.08 * CGFloat(index))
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
                        Color.white.opacity(0.16),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.12),
                        Color.white.opacity(0.0),
                        Color.white.opacity(0.0),
                    ]),
                    center: .center
                )
            )
    }

    private var label: some View {
        labelContent
            .frame(width: size * 0.42, height: size * 0.42)
            .clipShape(Circle())
            .rotationEffect(.degrees(angle))
    }

    @ViewBuilder
    private var labelContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            CoverPlaceholder(size: size * 0.42)
        }
    }
}

/// Le vinyle tourne doucement pendant la lecture et s'arrête sur place en pause.
private struct SpinningVinyl: View {
    let image: UIImage?
    let isPlaying: Bool
    let size: CGFloat

    /// Degrés par seconde (un tour en 15 s).
    private static let speed: Double = 24

    @State private var restAngle: Double = 0
    @State private var spinStart: Date? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: spinStart == nil)) { context in
            VinylDisc(image: image, size: size, angle: angle(at: context.date))
        }
        .onAppear {
            updateSpin(isPlaying)
        }
        .onChange(of: isPlaying) { _, newValue in
            updateSpin(newValue)
        }
    }

    private func angle(at date: Date) -> Double {
        guard let start = spinStart else { return restAngle }
        return restAngle + date.timeIntervalSince(start) * SpinningVinyl.speed
    }

    private func updateSpin(_ playing: Bool) {
        let shouldSpin = playing && !reduceMotion
        if shouldSpin {
            if spinStart == nil { spinStart = Date() }
        } else if let start = spinStart {
            let turned = restAngle + Date().timeIntervalSince(start) * SpinningVinyl.speed
            restAngle = turned.truncatingRemainder(dividingBy: 360)
            spinStart = nil
        }
    }
}

// MARK: - Pastilles de style

/// Aperçu miniature d'un fond : trois « lignes de paroles » sur le fond en question.
private struct ThemeChip: View {
    let theme: LyricsTheme
    let palette: ArtworkPalette
    let isSelected: Bool
    let text: Color

    private var shortName: String {
        if theme == .pochette { return "Couleurs" }
        return theme.label
    }

    private var lineColor: Color {
        theme == .blanc ? Color.black : Color.white
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                chipBackground
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(lineColor.opacity(0.35)).frame(width: 30, height: 4)
                    Capsule().fill(lineColor).frame(width: 46, height: 6)
                    Capsule().fill(lineColor.opacity(0.35)).frame(width: 24, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(text.opacity(isSelected ? 1.0 : 0.2), lineWidth: isSelected ? 2.5 : 0.5)
            )
            ChipCaption(name: shortName, isSelected: isSelected, text: text)
        }
    }

    @ViewBuilder
    private var chipBackground: some View {
        if theme == .pochette {
            LinearGradient(
                colors: [palette.topColor, palette.bottomColor],
                startPoint: .top,
                endPoint: .bottom
            )
        } else if theme == .noir {
            Color.black
        } else {
            Color.white
        }
    }
}

/// Aperçu miniature d'un style de pochette.
private struct CoverChip: View {
    let style: CoverStyle
    let image: UIImage?
    let isSelected: Bool
    let text: Color

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(text.opacity(0.08))
                chipPreview
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(text.opacity(isSelected ? 1.0 : 0.2), lineWidth: isSelected ? 2.5 : 0.5)
            )
            ChipCaption(name: style.label, isSelected: isSelected, text: text)
        }
    }

    @ViewBuilder
    private var chipPreview: some View {
        if style == .pochette {
            SquareCover(image: image, size: 42)
        } else if style == .vinyle {
            VinylDisc(image: image, size: 46, angle: 0)
        } else {
            Image(systemName: "nosign")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(text.opacity(0.5))
        }
    }
}

private struct ChipCaption: View {
    let name: String
    let isSelected: Bool
    let text: Color

    var body: some View {
        Text(name)
            .font(.system(size: 12, weight: isSelected ? .bold : .medium))
            .foregroundStyle(text.opacity(isSelected ? 1.0 : 0.6))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

// MARK: - Liste des paroles

/// Paroles défilantes : la ligne en cours est nette et centrée, les autres s'effacent.
private struct LyricsListView: View {
    let lines: [LyricLine]
    let currentIndex: Int?
    let isPlaying: Bool
    let text: Color
    let glows: Bool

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
                LyricRow(
                    line: line.display,
                    distance: distance(of: line.id),
                    text: text,
                    glows: glows
                )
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
            .foregroundStyle(text)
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
    let line: String
    let distance: Int
    let text: Color
    let glows: Bool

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
        Text(line)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(text)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(isCurrent ? 1.0 : 0.9, anchor: .leading)
            .opacity(rowOpacity)
            .blur(radius: rowBlur)
            .shadow(color: Color.white.opacity(isCurrent && glows ? 0.28 : 0.0), radius: 14, x: 0, y: 0)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

// MARK: - Recherche en cours

private struct SearchingStateView: View {
    let text: Color

    var body: some View {
        VStack(spacing: 18) {
            ProgressView()
                .controlSize(.large)
                .tint(text)
            Text("Recherche des paroles…")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(text.opacity(0.75))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Progression

private struct TrackProgressBar: View {
    let position: Double
    let duration: Double
    let text: Color
    let fill: Color

    private var fraction: Double {
        guard duration > 0, position.isFinite else { return 0 }
        return min(max(position / duration, 0), 1)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(text.opacity(0.18))
                    Capsule()
                        .fill(fill)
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
            .foregroundStyle(text.opacity(0.5))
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

/// Léger enfoncement au toucher, comme les boutons d'Apple Music.
private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

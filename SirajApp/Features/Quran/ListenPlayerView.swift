import AVKit
import SwiftUI
import SirajCore

struct SirajAirPlayButton: UIViewRepresentable {
    let tintColor: UIColor
    let activeTintColor: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = false
        picker.tintColor = tintColor
        picker.activeTintColor = activeTintColor
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
        uiView.activeTintColor = activeTintColor
    }
}

private struct AppleMediaScrubber: View {
    @Environment(\.sirajTheme) private var theme
    let progress: Double
    let isInteractive: Bool
    var isHapticEnabled: Bool = true
    var onDragChange: ((Double?) -> Void)? = nil
    var onSeek: ((Double) -> Void)? = nil

    @State private var dragFraction: Double?
    @State private var isDragging = false

    var body: some View {
        let shown = min(1.0, max(0.0, dragFraction ?? progress))
        let trackHeight: CGFloat = isDragging ? 11 : 6

        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let fillW = max(trackHeight, w * CGFloat(shown))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(theme.onSurface.opacity(theme.isDark ? 0.16 : 0.12))
                    .frame(height: trackHeight)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                theme.primary.opacity(isDragging ? 1.0 : 0.88),
                                theme.primary
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: shown > 0.001 ? min(w, fillW) : 0, height: trackHeight)
                    .shadow(color: isDragging ? theme.primary.opacity(0.42) : .clear, radius: 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .animation(theme.motionEnabled ? .spring(response: 0.24, dampingFraction: 0.80) : nil, value: isDragging)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        guard isInteractive, onSeek != nil else { return }
                        if !isDragging {
                            isDragging = true
                            if isHapticEnabled {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }
                        let frac = min(1.0, max(0.0, Double(val.location.x / w)))
                        dragFraction = frac
                        onDragChange?(frac)
                    }
                    .onEnded { val in
                        guard isInteractive, let onSeek else { return }
                        let frac = min(1.0, max(0.0, Double(val.location.x / w)))
                        isDragging = false
                        dragFraction = nil
                        onDragChange?(nil)
                        if isHapticEnabled {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        onSeek(frac)
                    }
            )
        }
        .frame(height: 28)
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct ListenPlayerView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let appState: AppState
    let audioStore: QuranAudioStore

    @State private var dragFraction: Double?
    @State private var dismissDragY: CGFloat = 0
    @State private var showAmbientSheet = false
    @State private var showSleepSheet = false
    @State private var showQueueSheet = false

    private let speeds: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]

    var body: some View {
        let track = audioStore.currentListeningTrack
        let duration = audioStore.listeningDurationSec
        let position = dragFraction.map { $0 * duration } ?? audioStore.listeningPositionSec
        let dragScale = 1.0 - min(0.04, max(0, dismissDragY) / 2600.0)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let artSize = min(max(176, w - 60), min(334, h * 0.40))

            ZStack {
                playerBackdrop(artworkAsset: track?.artworkAsset, width: w, height: h)

                if let track {
                    VStack(spacing: 0) {
                        // Top grabber + navigation header + artwork share interactive drag-to-dismiss
                        VStack(spacing: 0) {
                            Capsule()
                                .fill(theme.onSurface.opacity(0.24))
                                .frame(width: 36, height: 5)
                                .padding(.top, 8)
                                .padding(.bottom, 8)

                            topBar(artist: track.artist)

                            Spacer(minLength: 12)

                            heroArtwork(track: track, artSize: artSize)

                            Spacer(minLength: 14)
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 14)
                                .onChanged { val in
                                    if val.translation.height > 0 {
                                        dismissDragY = val.translation.height
                                    }
                                }
                                .onEnded { val in
                                    if val.translation.height > 92 || val.predictedEndTranslation.height > 210 {
                                        dismiss()
                                    } else {
                                        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                                            dismissDragY = 0
                                        }
                                    }
                                }
                        )

                        // Title, reciter & live circular offline download button
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(theme.scaledFont(size: 22, weight: .bold))
                                    .foregroundStyle(theme.onSurface)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(theme.scaledFont(size: 15.5, weight: .medium))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            .id(track.id)
                            .transition(.opacity)
                            .animation(theme.motionEnabled ? .easeInOut(duration: 0.22) : nil, value: track.id)

                            Spacer(minLength: 8)

                            currentTrackDownloadButton(track)
                        }

                        if audioStore.listeningHasError {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(theme.error)
                                Text(theme.t("listen_error"))
                                    .font(theme.scaledFont(size: 12))
                                    .foregroundStyle(theme.onSurface)
                                    .lineLimit(2)
                                Spacer()
                                Button(theme.t("setup_retry")) {
                                    audioStore.toggleListeningPlayPause()
                                }
                                .font(theme.scaledFont(size: 12.5, weight: .bold))
                                .foregroundStyle(theme.primary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(theme.error.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .padding(.top, 10)
                        }

                        // Apple Music expanding capsule scrubber + centered source badge
                        VStack(spacing: 5) {
                            AppleMediaScrubber(
                                progress: duration > 0 ? (dragFraction ?? (position / duration)) : 0,
                                isInteractive: duration > 0,
                                isHapticEnabled: appState.settings.isHapticEnabled,
                                onDragChange: { dragFraction = $0 },
                                onSeek: duration > 0 ? { frac in audioStore.seekListening(toSeconds: frac * duration) } : nil
                            )

                            ZStack {
                                HStack {
                                    Text(formatClock(position))
                                        .contentTransition(.numericText())
                                    Spacer()
                                    Text(duration > 0 ? "-\(formatClock(max(0, duration - position)))" : "--:--")
                                        .contentTransition(.numericText())
                                }
                                .font(theme.scaledFont(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(theme.onSurfaceVariant)

                                sourceBadgePill
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, 14)

                        // Primary Apple transport cluster
                        HStack {
                            Button {
                                hapticSelect()
                                audioStore.seekListening(deltaSeconds: -10)
                            } label: {
                                Image(systemName: "gobackward.10")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.88))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.previousListeningTrack()
                            } label: {
                                Image(systemName: theme.isRTL ? "forward.fill" : "backward.fill")
                                    .font(.system(size: 27))
                                    .foregroundStyle(theme.onSurface)
                                    .frame(width: 50, height: 50)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.86))

                            Spacer()

                            Button {
                                hapticTap()
                                audioStore.toggleListeningPlayPause()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(theme.primary)
                                        .frame(width: 74, height: 74)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(
                                                    LinearGradient(
                                                        colors: [Color.white.opacity(0.32), .clear],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    ),
                                                    lineWidth: 1
                                                )
                                        )
                                        .shadow(color: theme.primary.opacity(0.36), radius: 18, y: 8)
                                    if audioStore.listeningIsBuffering {
                                        ProgressView()
                                            .tint(theme.onPrimary)
                                    } else {
                                        Image(systemName: audioStore.listeningIsPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 28, weight: .bold))
                                            .foregroundStyle(theme.onPrimary)
                                            .offset(x: audioStore.listeningIsPlaying ? 0 : 2)
                                            .contentTransition(.symbolEffect(.replace))
                                    }
                                }
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.90))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.nextListeningTrack()
                            } label: {
                                Image(systemName: theme.isRTL ? "backward.fill" : "forward.fill")
                                    .font(.system(size: 27))
                                    .foregroundStyle(theme.onSurface)
                                    .frame(width: 50, height: 50)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.86))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.seekListening(deltaSeconds: 10)
                            } label: {
                                Image(systemName: "goforward.10")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.88))
                        }
                        .padding(.top, 16)

                        // Bottom Apple utility dock
                        HStack(spacing: 0) {
                            Menu {
                                ForEach(speeds, id: \.self) { sp in
                                    Button {
                                        audioStore.setListeningSpeed(sp)
                                    } label: {
                                        HStack {
                                            Text(speedString(sp))
                                            if abs(audioStore.listeningSpeed - sp) < 0.01 {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                let customSpeed = abs(audioStore.listeningSpeed - 1.0) > 0.01
                                Text(speedString(audioStore.listeningSpeed))
                                    .font(theme.scaledFont(size: 13, weight: .bold).monospacedDigit())
                                    .foregroundStyle(customSpeed ? theme.primary : theme.onSurfaceVariant)
                                    .frame(minWidth: 42, minHeight: 40)
                                    .background(customSpeed ? theme.primary.opacity(0.15) : Color.clear, in: Capsule())
                            }

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: "shuffle",
                                active: audioStore.listeningShuffle
                            ) {
                                hapticSelect()
                                audioStore.toggleListeningShuffle()
                            }

                            Spacer(minLength: 4)

                            SirajAirPlayButton(
                                tintColor: UIColor(theme.onSurfaceVariant),
                                activeTintColor: UIColor(theme.primary)
                            )
                            .frame(width: 40, height: 40)

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: audioStore.listeningRepeat == .one ? "repeat.1" : "repeat",
                                active: audioStore.listeningRepeat != .off
                            ) {
                                hapticSelect()
                                audioStore.cycleListeningRepeat()
                            }

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: audioStore.hasSleepTimer ? "moon.zzz.fill" : "moon.zzz",
                                active: audioStore.hasSleepTimer
                            ) {
                                showSleepSheet = true
                            }

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: "list.bullet",
                                active: showQueueSheet
                            ) {
                                showQueueSheet = true
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 18)

                        // Frosted Up Next bar
                        if let next = audioStore.upcomingListeningTrack {
                            Button {
                                showQueueSheet = true
                            } label: {
                                HStack(spacing: 10) {
                                    Text(theme.t("player_up_next_label"))
                                        .font(theme.scaledFont(size: 10.5, weight: .black))
                                        .foregroundStyle(theme.primary)
                                        .textCase(.uppercase)
                                    Text(next.title)
                                        .font(theme.scaledFont(size: 13.5, weight: .semibold))
                                        .foregroundStyle(theme.onSurface)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(theme.onSurfaceVariant)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(theme.onSurface.opacity(theme.isDark ? 0.12 : 0.08), lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                            .padding(.top, 12)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .frame(width: w, height: h)
                    .scaleEffect(dragScale)
                    .offset(y: max(0, dismissDragY * 0.45))
                    .onChange(of: track.id) { _, _ in
                        dragFraction = nil
                    }
                } else {
                    VStack {
                        Button(theme.t("close")) { dismiss() }
                            .font(theme.scaledFont(size: 16, weight: .bold))
                            .foregroundStyle(theme.primary)
                    }
                }
            }
        }
        .sheet(isPresented: $showAmbientSheet) {
            AmbientSoundSheet(audioStore: audioStore)
        }
        .sheet(isPresented: $showSleepSheet) {
            sleepTimerSheet
        }
        .sheet(isPresented: $showQueueSheet) {
            queueSheet
        }
    }

    @ViewBuilder
    private func playerBackdrop(artworkAsset: String?, width w: CGFloat, height h: CGFloat) -> some View {
        ZStack {
            theme.background.ignoresSafeArea()

            if !theme.isBlack, let asset = artworkAsset {
                Image(asset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: w, height: h)
                    .scaleEffect(1.22)
                    .clipped()
                    .saturation(theme.isDark ? 1.55 : 1.35)
                    .blur(radius: 72)
                    .opacity(theme.isDark ? 0.44 : 0.24)
                    .ignoresSafeArea()
                    .animation(theme.motionEnabled ? .easeInOut(duration: 0.45) : nil, value: artworkAsset)
            }

            if !theme.isBlack {
                RadialGradient(
                    colors: [theme.primary.opacity(theme.isDark ? 0.24 : 0.14), .clear],
                    center: UnitPoint(x: 0.15, y: 0.12),
                    startRadius: 10,
                    endRadius: max(w, h) * 0.65
                )
                .ignoresSafeArea()

                RadialGradient(
                    colors: [theme.gold.opacity(theme.isDark ? 0.14 : 0.10), .clear],
                    center: UnitPoint(x: 0.88, y: 0.72),
                    startRadius: 10,
                    endRadius: max(w, h) * 0.55
                )
                .ignoresSafeArea()
            }

            LinearGradient(
                stops: [
                    .init(color: theme.background.opacity(theme.isDark ? 0.28 : 0.36), location: 0.0),
                    .init(color: theme.background.opacity(theme.isDark ? 0.68 : 0.76), location: 0.54),
                    .init(color: theme.background.opacity(theme.isDark ? 0.94 : 0.96), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private func heroArtwork(track: ListeningTrack, artSize: CGFloat) -> some View {
        let corner: CGFloat = 24
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack {
            if let asset = track.artworkAsset {
                Image(asset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: artSize, height: artSize)
                    .clipShape(shape)
            } else {
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [theme.primaryContainer, theme.surfaceContainerHigh],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    ReciterAvatarView(
                        reciterId: track.sourceId,
                        name: track.artist,
                        size: artSize * 0.56,
                        isSelected: true,
                        isPlaying: audioStore.listeningIsPlaying
                    )
                }
                .frame(width: artSize, height: artSize)
            }
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(theme.isDark ? 0.24 : 0.62),
                        Color.white.opacity(theme.isDark ? 0.06 : 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        )
        .shadow(
            color: Color.black.opacity(theme.isDark ? 0.54 : 0.24),
            radius: audioStore.listeningIsPlaying ? 32 : 16,
            y: audioStore.listeningIsPlaying ? 18 : 8
        )
        .scaleEffect(audioStore.listeningIsPlaying ? 1.0 : 0.85)
        .id(track.id)
        .animation(theme.motionEnabled ? .spring(response: 0.48, dampingFraction: 0.75) : nil, value: audioStore.listeningIsPlaying)
    }

    @ViewBuilder
    private var sourceBadgePill: some View {
        if let amb = audioStore.activeAmbient {
            Button { showAmbientSheet = true } label: {
                HStack(spacing: 4) {
                    Image(amb.iconAssetName)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 11, height: 11)
                    Text(theme.t(amb.labelKey))
                        .font(theme.scaledFont(size: 10.5, weight: .bold))
                }
                .foregroundStyle(theme.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(theme.primary.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        } else if audioStore.hasSleepTimer {
            Button { showSleepSheet = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 10))
                    Text(sleepLabel)
                        .font(theme.scaledFont(size: 10.5, weight: .bold))
                }
                .foregroundStyle(theme.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(theme.primary.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 4) {
                Image(systemName: audioStore.listeningIsLocal ? "checkmark.icloud.fill" : "waveform")
                    .font(.system(size: 10, weight: .semibold))
                Text(theme.t(audioStore.listeningIsLocal ? "listen_state_offline" : "listen_streaming"))
                    .font(theme.scaledFont(size: 10.5, weight: .bold))
            }
            .foregroundStyle(audioStore.listeningIsLocal ? theme.primary : theme.onSurfaceVariant)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                (audioStore.listeningIsLocal ? theme.primary.opacity(0.14) : theme.onSurface.opacity(theme.isDark ? 0.10 : 0.07)),
                in: Capsule()
            )
        }
    }

    private func topBar(artist: String) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.onSurface)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(theme.onSurface.opacity(0.10), lineWidth: 0.75))
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.92))
            .accessibilityLabel(theme.t("player_minimise"))

            Spacer()

            VStack(spacing: 1) {
                Text(theme.t("listen_playing_from"))
                    .font(theme.scaledFont(size: 10, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(theme.onSurfaceVariant)
                Text(artist)
                    .font(theme.scaledFont(size: 13, weight: .semibold))
                    .foregroundStyle(theme.onSurface)
                    .lineLimit(1)
            }

            Spacer()

            Button { showAmbientSheet = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(audioStore.activeAmbient?.iconAssetName ?? "ic_ambient_off")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .foregroundStyle(audioStore.activeAmbient != nil ? theme.primary : theme.onSurface)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(theme.onSurface.opacity(0.10), lineWidth: 0.75))
                    if audioStore.activeAmbient != nil {
                        Circle()
                            .fill(theme.primary)
                            .frame(width: 8, height: 8)
                            .offset(x: 1, y: -1)
                    }
                }
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.92))
        }
    }

    private func utilityIconButton(icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? theme.primary : theme.onSurfaceVariant)
                .frame(width: 40, height: 40)
                .background(active ? theme.primary.opacity(0.15) : Color.clear, in: Circle())
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.88))
    }

    private var queueSheet: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(audioStore.listeningQueue.enumerated()), id: \.element.id) { idx, item in
                        let isCurrent = idx == audioStore.listeningIndex
                        Button {
                            audioStore.playListeningTrack(at: idx)
                            showQueueSheet = false
                        } label: {
                            HStack(spacing: 12) {
                                Text(theme.digits(String(idx + 1)))
                                    .font(theme.scaledFont(size: 12.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(isCurrent ? theme.primary : theme.onSurfaceVariant)
                                    .frame(width: 28, alignment: .trailing)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(theme.scaledFont(size: 15, weight: isCurrent ? .bold : .semibold))
                                        .foregroundStyle(isCurrent ? theme.primary : theme.onSurface)
                                        .lineLimit(1)
                                    Text(item.artist)
                                        .font(theme.scaledFont(size: 12))
                                        .foregroundStyle(theme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if isCurrent {
                                    SirajEqualizerBars(isPlaying: audioStore.listeningIsPlaying)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                        .id(idx)
                    }
                }
                .onAppear {
                    if audioStore.listeningIndex >= 0 {
                        proxy.scrollTo(audioStore.listeningIndex, anchor: .center)
                    }
                }
            }
            .navigationTitle(theme.t("player_up_next_label"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(theme.t("close")) { showQueueSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func hapticTap() {
        if appState.settings.isHapticEnabled {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    private func hapticSelect() {
        if appState.settings.isHapticEnabled {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    @ViewBuilder
    private func currentTrackDownloadButton(_ track: ListeningTrack) -> some View {
        let isDownloaded: Bool = {
            switch track.kind {
            case .surah: return audioStore.isSurahDownloaded(reciterId: track.sourceId, surah: track.surahNumber)
            case .rare: return audioStore.isRareDownloaded(collectionId: track.sourceId, fileName: track.fileName ?? "")
            }
        }()
        let dlKey = track.kind == .surah
            ? audioStore.downloadKey(reciterId: track.sourceId, surah: track.surahNumber)
            : track.id
        let dlProgress = audioStore.activeDownloads[dlKey]

        Button {
            hapticSelect()
            if dlProgress != nil {
                audioStore.stopDownload(key: dlKey)
            } else if !isDownloaded {
                if track.kind == .surah {
                    audioStore.downloadSurah(reciterId: track.sourceId, surah: track.surahNumber)
                } else if let col = ListeningCatalog.rare(id: track.sourceId),
                          let rare = col.tracks.first(where: { $0.id == track.id }) {
                    audioStore.downloadRareTrack(rare)
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .overlay(Circle().strokeBorder(theme.onSurface.opacity(0.09), lineWidth: 0.75))

                if let prog = dlProgress {
                    Circle()
                        .stroke(theme.primary.opacity(0.22), lineWidth: 2.5)
                        .padding(5)
                    Circle()
                        .trim(from: 0, to: max(0.06, prog))
                        .stroke(theme.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(5)
                        .animation(.linear(duration: 0.2), value: prog)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(theme.primary)
                        .frame(width: 8, height: 8)
                } else {
                    Image(systemName: isDownloaded ? "checkmark.circle.fill" : "arrow.down")
                        .font(.system(size: isDownloaded ? 19 : 15, weight: .bold))
                        .foregroundStyle(isDownloaded ? theme.primary : theme.onSurface)
                }
            }
            .frame(width: 36, height: 36)
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.90))
    }

    private var sleepLabel: String {
        if audioStore.sleepAtEndOfTrack {
            return theme.t("player_sleep_at_end")
        }
        if let end = audioStore.sleepEndDate {
            let mins = max(1, Int(ceil(end.timeIntervalSinceNow / 60)))
            return theme.t("player_sleep_remaining", theme.t("listen_duration_m", theme.digits(String(mins))))
        }
        return ""
    }

    private var sleepTimerSheet: some View {
        NavigationStack {
            List {
                ForEach([10, 15, 30, 45, 60], id: \.self) { mins in
                    Button {
                        audioStore.setSleepTimer(minutes: mins)
                        showSleepSheet = false
                    } label: {
                        Text(theme.t("player_sleep_minutes", theme.digits(String(mins))))
                            .foregroundStyle(theme.onSurface)
                    }
                }
                Button {
                    audioStore.setSleepAtEndOfTrack()
                    showSleepSheet = false
                } label: {
                    HStack {
                        Text(theme.t("player_sleep_end_of_track"))
                            .foregroundStyle(theme.onSurface)
                        Spacer()
                        if audioStore.sleepAtEndOfTrack {
                            Image(systemName: "checkmark").foregroundStyle(theme.primary)
                        }
                    }
                }
                if audioStore.hasSleepTimer {
                    Button(theme.t("player_sleep_off"), role: .destructive) {
                        audioStore.cancelSleepTimer()
                        showSleepSheet = false
                    }
                }
            }
            .navigationTitle(theme.t("player_sleep_timer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(theme.t("close")) { showSleepSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func speedString(_ sp: Float) -> String {
        let raw = sp == Float(Int(sp)) ? "\(Int(sp))" : String(format: "%g", sp)
        return "\(theme.digits(raw))×"
    }

    private func formatClock(_ sec: Double) -> String {
        let total = max(0, Int(sec.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return theme.digits(String(format: "%d:%02d:%02d", h, m, s))
        }
        return theme.digits(String(format: "%d:%02d", m, s))
    }
}

struct AmbientSoundSheet: View {
    @Environment(\.sirajTheme) private var theme
    let audioStore: QuranAudioStore

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(theme.t("ambient_title"))
                            .font(theme.scaledFont(size: 20, weight: .black))
                            .foregroundStyle(theme.onSurface)
                        Text(theme.t("ambient_subtitle"))
                            .font(theme.scaledFont(size: 12.5))
                            .foregroundStyle(theme.onSurfaceVariant)
                    }
                    Spacer()
                    if audioStore.activeAmbient != nil {
                        Button(theme.t("ambient_off")) {
                            audioStore.chooseAmbient(nil)
                        }
                        .font(theme.scaledFont(size: 13.5, weight: .bold))
                        .foregroundStyle(theme.primary)
                    }
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AmbientSound.allCases) { sound in
                        let selected = audioStore.activeAmbient == sound
                        let state = audioStore.ambientStates[sound] ?? .absent
                        Button {
                            if state == .failed {
                                audioStore.downloadAmbient(sound)
                                audioStore.chooseAmbient(sound)
                            } else {
                                audioStore.chooseAmbient(sound)
                            }
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                VStack(spacing: 8) {
                                    ZStack {
                                        if state == .downloading {
                                            ProgressView()
                                                .tint(theme.primary)
                                        } else {
                                            Image(sound.iconAssetName)
                                                .renderingMode(.template)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 26, height: 26)
                                                .foregroundStyle(selected ? theme.onPrimary : theme.primary)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .background(selected ? theme.primary : theme.primary.opacity(0.11), in: Circle())

                                    Text(theme.t(sound.labelKey))
                                        .font(theme.scaledFont(size: 12.5, weight: selected ? .bold : .semibold))
                                        .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                        .lineLimit(1)

                                    Group {
                                        if state == .absent {
                                            let mb = String(format: "%.1f", Double(sound.bytes) / 1_000_000.0)
                                            Text(theme.t("ambient_download_size", theme.digits(mb)))
                                                .foregroundStyle(theme.onSurfaceVariant)
                                        } else if state == .downloading {
                                            Text(theme.t("ambient_downloading"))
                                                .foregroundStyle(theme.onSurfaceVariant)
                                        } else if state == .failed {
                                            Text(theme.t("ambient_failed"))
                                                .foregroundStyle(theme.error)
                                        } else {
                                            Text(" ")
                                        }
                                    }
                                    .font(theme.scaledFont(size: 10.5))
                                    .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 6)

                                cornerStatusIcon(state: state, selected: selected)
                                    .padding(8)
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(selected ? theme.primary.opacity(0.12) : theme.surfaceVariant.opacity(0.45))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(selected ? theme.primary : theme.outlineVariant.opacity(0.3), lineWidth: selected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(theme.t("ambient_volume"))
                        .font(theme.scaledFont(size: 13, weight: .bold))
                        .foregroundStyle(audioStore.activeAmbient != nil ? theme.onSurface : theme.onSurfaceVariant)
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.wave.1.fill")
                            .foregroundStyle(theme.onSurfaceVariant)
                        Slider(
                            value: Binding(
                                get: { Double(audioStore.ambientVolume) },
                                set: { audioStore.setAmbientVolume(Float($0)) }
                            ),
                            in: 0.05...1.0
                        )
                        .tint(theme.primary)
                        .disabled(audioStore.activeAmbient == nil)
                        Image(systemName: "speaker.wave.3.fill")
                            .foregroundStyle(audioStore.activeAmbient != nil ? theme.primary : theme.onSurfaceVariant)
                    }
                    .opacity(audioStore.activeAmbient != nil ? 1.0 : 0.48)
                }

                Text(theme.t("ambient_credit"))
                    .font(theme.scaledFont(size: 11))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(22)
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func cornerStatusIcon(state: AmbientFetchState, selected: Bool) -> some View {
        switch state {
        case .failed:
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(theme.error)
        case .ready where selected:
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(theme.primary)
        case .absent:
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(theme.onSurfaceVariant)
        default:
            EmptyView()
        }
    }
}

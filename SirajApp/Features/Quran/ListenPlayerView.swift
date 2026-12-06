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

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let artSize = min(max(164, w - 68), min(312, h * 0.37))

            ZStack {
                theme.background.ignoresSafeArea()

                if let asset = track?.artworkAsset {
                    Image(asset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .clipped()
                        .blur(radius: 64)
                        .opacity(theme.isDark ? 0.32 : 0.18)
                        .ignoresSafeArea()
                }

                LinearGradient(
                    colors: [
                        theme.background.opacity(theme.isDark ? 0.35 : 0.45),
                        theme.background.opacity(theme.isDark ? 0.84 : 0.88),
                        theme.background.opacity(0.96)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                if let track {
                    VStack(spacing: 0) {
                        // Grabber pill + top bar
                        VStack(spacing: 8) {
                            Capsule()
                                .fill(theme.onSurface.opacity(0.24))
                                .frame(width: 38, height: 5)
                                .padding(.top, 8)
                            topBar(artist: track.artist)
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 12)
                                .onChanged { val in
                                    if val.translation.height > 0 {
                                        dismissDragY = val.translation.height
                                    }
                                }
                                .onEnded { val in
                                    if val.translation.height > 90 || val.predictedEndTranslation.height > 200 {
                                        dismiss()
                                    } else {
                                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                            dismissDragY = 0
                                        }
                                    }
                                }
                        )

                        Spacer(minLength: 10)

                        // Artwork card with Apple Music elevation & subtle playing scale
                        ZStack {
                            if let asset = track.artworkAsset {
                                Image(asset)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: artSize, height: artSize)
                                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                                            .strokeBorder(Color.white.opacity(theme.isDark ? 0.14 : 0.45), lineWidth: 0.75)
                                    )
                            } else {
                                ReciterAvatarView(
                                    reciterId: track.sourceId,
                                    name: track.artist,
                                    size: artSize * 0.86,
                                    isSelected: true,
                                    isPlaying: audioStore.listeningIsPlaying
                                )
                            }
                        }
                        .shadow(color: Color.black.opacity(theme.isDark ? 0.48 : 0.22), radius: audioStore.listeningIsPlaying ? 28 : 16, y: audioStore.listeningIsPlaying ? 16 : 8)
                        .scaleEffect(audioStore.listeningIsPlaying ? 1.0 : 0.90)
                        .animation(theme.motionEnabled ? .spring(response: 0.46, dampingFraction: 0.76) : nil, value: audioStore.listeningIsPlaying)

                        Spacer(minLength: 14)

                        // Title, artist & download action
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(theme.scaledFont(size: 21, weight: .bold))
                                    .foregroundStyle(theme.onSurface)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(theme.scaledFont(size: 15, weight: .medium))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            currentTrackDownloadButton(track)
                        }

                        // Compact status chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                statusPill(
                                    icon: audioStore.listeningIsLocal ? "checkmark.icloud.fill" : "waveform",
                                    label: theme.t(audioStore.listeningIsLocal ? "listen_state_offline" : "listen_streaming")
                                )
                                if audioStore.hasSleepTimer {
                                    Button { showSleepSheet = true } label: {
                                        statusPill(icon: "moon.zzz.fill", label: sleepLabel, tinted: true)
                                    }
                                    .buttonStyle(.plain)
                                }
                                if let amb = audioStore.activeAmbient {
                                    Button { showAmbientSheet = true } label: {
                                        HStack(spacing: 5) {
                                            Image(amb.iconAssetName)
                                                .renderingMode(.template)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 13, height: 13)
                                            Text(theme.t(amb.labelKey))
                                                .font(theme.scaledFont(size: 11.5, weight: .semibold))
                                        }
                                        .foregroundStyle(theme.primary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(theme.primary.opacity(0.14), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.top, 10)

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
                            .padding(.top, 8)
                        }

                        // Scrubber (no parent ScrollView so drag never conflicts)
                        VStack(spacing: 4) {
                            WavyProgressBar(
                                progress: duration > 0 ? (dragFraction ?? (position / duration)) : 0,
                                isPlaying: audioStore.listeningIsPlaying,
                                onSeek: duration > 0 ? { frac in audioStore.seekListening(toSeconds: frac * duration) } : nil,
                                onDragChange: { dragFraction = $0 },
                                height: 28
                            )
                            HStack {
                                Text(formatClock(position))
                                Spacer()
                                Text(duration > 0 ? "-\(formatClock(max(0, duration - position)))" : "--:--")
                            }
                            .font(theme.scaledFont(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(theme.onSurfaceVariant)
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, 14)

                        // Primary transport
                        HStack {
                            Button {
                                hapticSelect()
                                audioStore.toggleListeningShuffle()
                            } label: {
                                Image(systemName: "shuffle")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(audioStore.listeningShuffle ? theme.primary : theme.onSurfaceVariant)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.90))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.previousListeningTrack()
                            } label: {
                                Image(systemName: theme.isRTL ? "forward.end.fill" : "backward.end.fill")
                                    .font(.system(size: 25))
                                    .foregroundStyle(theme.onSurface)
                                    .frame(width: 48, height: 48)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.88))

                            Spacer()

                            Button {
                                hapticTap()
                                audioStore.toggleListeningPlayPause()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(theme.primary)
                                        .frame(width: 68, height: 68)
                                        .shadow(color: theme.primary.opacity(0.32), radius: 14, y: 6)
                                    if audioStore.listeningIsBuffering {
                                        ProgressView()
                                            .tint(theme.onPrimary)
                                    } else {
                                        Image(systemName: audioStore.listeningIsPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 26, weight: .bold))
                                            .foregroundStyle(theme.onPrimary)
                                            .contentTransition(.symbolEffect(.replace))
                                    }
                                }
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.92))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.nextListeningTrack()
                            } label: {
                                Image(systemName: theme.isRTL ? "backward.end.fill" : "forward.end.fill")
                                    .font(.system(size: 25))
                                    .foregroundStyle(theme.onSurface)
                                    .frame(width: 48, height: 48)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.88))

                            Spacer()

                            Button {
                                hapticSelect()
                                audioStore.cycleListeningRepeat()
                            } label: {
                                Image(systemName: audioStore.listeningRepeat == .one ? "repeat.1" : "repeat")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(audioStore.listeningRepeat == .off ? theme.onSurfaceVariant : theme.primary)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(ScalePressButtonStyle(scale: 0.90))
                        }
                        .padding(.top, 10)

                        // Utility bar: -10s, Speed, Sleep, AirPlay, Queue, +10s
                        HStack(spacing: 0) {
                            utilityIconButton(icon: "gobackward.10") {
                                hapticSelect()
                                audioStore.seekListening(deltaSeconds: -10)
                            }

                            Spacer(minLength: 4)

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
                                Text(speedString(audioStore.listeningSpeed))
                                    .font(theme.scaledFont(size: 13.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(abs(audioStore.listeningSpeed - 1.0) > 0.01 ? theme.primary : theme.onSurfaceVariant)
                                    .frame(minWidth: 42, minHeight: 40)
                                    .background(
                                        abs(audioStore.listeningSpeed - 1.0) > 0.01 ? theme.primary.opacity(0.14) : Color.clear,
                                        in: Capsule()
                                    )
                            }

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: audioStore.hasSleepTimer ? "moon.zzz.fill" : "moon.zzz",
                                active: audioStore.hasSleepTimer
                            ) {
                                showSleepSheet = true
                            }

                            Spacer(minLength: 4)

                            SirajAirPlayButton(
                                tintColor: UIColor(theme.onSurfaceVariant),
                                activeTintColor: UIColor(theme.primary)
                            )
                            .frame(width: 40, height: 40)

                            Spacer(minLength: 4)

                            utilityIconButton(
                                icon: "list.bullet",
                                active: showQueueSheet
                            ) {
                                showQueueSheet = true
                            }

                            Spacer(minLength: 4)

                            utilityIconButton(icon: "goforward.10") {
                                hapticSelect()
                                audioStore.seekListening(deltaSeconds: 10)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.top, 14)

                        // Up Next bar (opens Queue sheet)
                        if let next = audioStore.upcomingListeningTrack {
                            Button {
                                showQueueSheet = true
                            } label: {
                                HStack(spacing: 10) {
                                    Text(theme.t("player_up_next_label"))
                                        .font(theme.scaledFont(size: 11, weight: .black))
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
                                .background {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(.ultraThinMaterial)
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(theme.onSurface.opacity(0.08), lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 12)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .frame(width: w, height: h)
                    .offset(y: max(0, dismissDragY * 0.45))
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

    private func topBar(artist: String) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.onSurface)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(theme.onSurface.opacity(0.08), lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(theme.t("player_minimise"))

            Spacer()

            VStack(spacing: 1) {
                Text(theme.t("listen_playing_from"))
                    .font(theme.scaledFont(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.onSurfaceVariant)
                Text(artist)
                    .font(theme.scaledFont(size: 13, weight: .bold))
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
                        .frame(width: 19, height: 19)
                        .foregroundStyle(audioStore.activeAmbient != nil ? theme.primary : theme.onSurface)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(theme.onSurface.opacity(0.08), lineWidth: 0.75))
                    if audioStore.activeAmbient != nil {
                        Circle()
                            .fill(theme.primary)
                            .frame(width: 8, height: 8)
                            .offset(x: 1, y: -1)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func utilityIconButton(icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? theme.primary : theme.onSurfaceVariant)
                .frame(width: 40, height: 40)
                .background(active ? theme.primary.opacity(0.14) : Color.clear, in: Circle())
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.90))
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
        let isDownloading = audioStore.activeDownloads[dlKey] != nil

        Button {
            if isDownloading {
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
            if isDownloading {
                ProgressView()
                    .tint(theme.primary)
                    .frame(width: 38, height: 38)
            } else {
                Image(systemName: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isDownloaded ? theme.primary : theme.onSurfaceVariant)
                    .frame(width: 38, height: 38)
            }
        }
        .buttonStyle(.plain)
    }

    private func statusPill(icon: String, label: String, tinted: Bool = false) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11.5))
            Text(label)
                .font(theme.scaledFont(size: 11.5, weight: .semibold))
        }
        .foregroundStyle(tinted ? theme.primary : theme.onSurfaceVariant)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background((tinted ? theme.primary.opacity(0.14) : theme.surfaceVariant.opacity(0.55)), in: Capsule())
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

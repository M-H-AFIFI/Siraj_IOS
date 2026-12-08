import AVFoundation
import Foundation
import MediaPlayer
import Observation
import SirajCore
import UIKit

enum PlaybackScope: String, CaseIterable, Identifiable {
    case singleAyah
    case page
    case surah
    case continuous

    var id: String { rawValue }
}

enum ListeningRepeat: String, CaseIterable {
    case off
    case all
    case one
}

enum AmbientFetchState: Equatable {
    case absent
    case downloading
    case ready
    case failed
}

@MainActor
@Observable
final class QuranAudioStore {
    let audioRoot: URL
    private let surahsDir: URL
    private let rareDir: URL
    private let ambientDir: URL
    private let userStore: UserDataStore
    private let localizer: SirajLocalizer
    var notificationLanguage: String = "en"
    private var audioNoticeTotal: Int = 0
    private var audioNoticeDone: Int = 0
    private var audioNoticeFailed: Int = 0
    private var audioNoticeLabel: String = ""

    // MARK: - Reader Ayah/Surah Playback
    var readerActive = false
    var readerIsPlaying = false
    var readerIsBuffering = false
    var readerHasError = false
    var readerReciterId = Reciter.defaultReciter.id
    var readerSurah = 1
    var readerAyah = 1
    var readerSurahName = ""
    var readerSurahAyahCount = 7
    var readerPageLastAyah: Int?
    var readerPositionSec: Double = 0
    var readerDurationSec: Double = 0
    var readerScope: PlaybackScope = .continuous
    var readerSpeed: Float = 1.0
    var readerRepeatTarget: Int = 1 // 0 = infinite
    var readerRepeatDone: Int = 0
    var readerIsOfflineSource = false
    var onReaderAyahChanged: ((Int, Int) -> Void)?
    var onWillStartPlaying: (() -> Void)?
    var remotePlayFallback: (() -> Void)?
    var remotePauseFallback: (() -> Void)?
    var remoteToggleFallback: (() -> Void)?
    var remoteNextFallback: (() -> Void)?
    var remotePrevFallback: (() -> Void)?
    var remoteYieldedToOtherPlayer = false

    // MARK: - Listening Library Playback
    var listeningQueue: [ListeningTrack] = []
    var listeningIndex: Int = -1
    var listeningIsPlaying = false
    var listeningIsBuffering = false
    var listeningPositionSec: Double = 0
    var listeningDurationSec: Double = 0
    var listeningIsLocal = false
    var listeningHasError = false
    var listeningRepeat: ListeningRepeat = .off
    var listeningShuffle = false
    var listeningSpeed: Float = 1.0
    var sleepEndDate: Date?
    var sleepAtEndOfTrack = false
    var lastSession: ListeningSession?

    // MARK: - Downloads
    var downloadedSurahs: [String: Set<Int>] = [:]
    var downloadedRare: [String: Set<String>] = [:]
    var activeDownloads: [String: Double] = [:]
    var failedDownloads: Set<String> = []
    var batchDownloadingSourceId: String?

    // MARK: - Ambient Mixer
    var activeAmbient: AmbientSound?
    var ambientVolume: Float = 0.35
    var ambientStates: [AmbientSound: AmbientFetchState] = [:]

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var pendingInitialSeekSec: Double = 0
    private var desiredPlaybackRate: Float = 1.0
    private var triedReaderFallback = false
    private var wasPlayingListeningBeforeInterruption = false
    private var wasPlayingReaderBeforeInterruption = false
    private var sleepTask: Task<Void, Never>?
    private var ambientPlayer: AVAudioPlayer?
    private var downloadObserverToken: UUID?
    private var triedFallbackForTrackId: Set<String> = []
    private var activeModeIsListening = false
    private var bundledTimingsCache: [String: [Int: [AyahAudioTiming]]] = [:]
    private var activeSurahTimings: [AyahAudioTiming] = []
    private var activeReaderAyahURL: URL?
    private var pendingRepeatPitch: Float?
    private var isPlayingPitchRepeat = false
    private var pitchEngine: AVAudioEngine?
    private var pitchPlayerNode: AVAudioPlayerNode?
    private var pitchTimeUnit: AVAudioUnitTimePitch?
    private var pitchTask: Task<Void, Never>?
    private let teacherCacheDir: URL

    init(userStore: UserDataStore, localizer: SirajLocalizer = SirajLocalizer(bundle: .main, subdirectory: "Data")) {
        self.userStore = userStore
        self.localizer = localizer
        self.notificationLanguage = userStore.loadSettings().language
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let root = appSupport.appendingPathComponent("SirajAudio", isDirectory: true)
        self.audioRoot = root
        self.surahsDir = root.appendingPathComponent("surahs", isDirectory: true)
        self.rareDir = root.appendingPathComponent("rare", isDirectory: true)
        self.ambientDir = root.appendingPathComponent("ambient", isDirectory: true)
        self.teacherCacheDir = fm.temporaryDirectory.appendingPathComponent("siraj-teacher", isDirectory: true)
        try? fm.createDirectory(at: surahsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: rareDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: ambientDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: teacherCacheDir, withIntermediateDirectories: true)

        self.lastSession = userStore.loadListeningSession()
        scanOfflineFiles()
        scanAmbientFiles()
        attachBackgroundDownloadObserver()
        reconcileBackgroundDownloads()
        configureRemoteCommands()
        configureSessionObservers()
    }

    var currentListeningTrack: ListeningTrack? {
        guard listeningIndex >= 0 && listeningIndex < listeningQueue.count else { return nil }
        return listeningQueue[listeningIndex]
    }

    var hasActiveListening: Bool {
        currentListeningTrack != nil
    }

    var hasAnyMiniPlayer: Bool {
        readerActive || hasActiveListening
    }

    var hasSleepTimer: Bool {
        sleepEndDate != nil || sleepAtEndOfTrack
    }

    var isAnyPlaying: Bool {
        readerIsPlaying || listeningIsPlaying
    }

    var readerProgress: Double {
        guard readerDurationSec > 0 else { return 0 }
        return min(1, max(0, readerPositionSec / readerDurationSec))
    }

    var listeningProgress: Double {
        guard listeningDurationSec > 0 else { return 0 }
        return min(1, max(0, listeningPositionSec / listeningDurationSec))
    }

    var upcomingListeningTrack: ListeningTrack? {
        guard !listeningQueue.isEmpty, listeningIndex >= 0 else { return nil }
        if listeningIndex + 1 < listeningQueue.count {
            return listeningQueue[listeningIndex + 1]
        }
        if listeningRepeat == .all {
            return listeningQueue.first
        }
        return nil
    }

    // MARK: - Reader Playback

    func playReaderAyah(
        surah: Int,
        ayah: Int,
        reciterId: String,
        surahName: String,
        surahAyahCount: Int,
        pageLastAyah: Int? = nil
    ) {
        stopListeningInternal(clearQueue: false)
        teardownPitchRepeat()
        activeModeIsListening = false
        readerActive = true
        readerReciterId = reciterId
        readerSurah = surah
        readerAyah = max(1, min(surahAyahCount, ayah))
        readerSurahName = surahName
        readerSurahAyahCount = max(1, surahAyahCount)
        readerPageLastAyah = pageLastAyah
        readerRepeatDone = 0
        readerHasError = false
        readerIsBuffering = true
        triedReaderFallback = false

        let reciter = Reciter.byId(reciterId)
        let hasAyahFiles = ReciterAudioURLs.hasReaderAyahAudio(reciterId)
        let localSurah = localSurahURL(reciterId: reciterId, surah: surah)
        let url: URL?
        var initialSeekSec: Double = 0

        if FileManager.default.fileExists(atPath: localSurah.path) && !hasAyahFiles {
            url = localSurah
            readerIsOfflineSource = true
        } else if hasAyahFiles {
            url = URL(string: ReciterAudioURLs.ayahAudioURL(reciterId: reciterId, surah: surah, ayah: readerAyah))
            readerIsOfflineSource = false
        } else if FileManager.default.fileExists(atPath: localSurah.path) {
            url = localSurah
            readerIsOfflineSource = true
        } else {
            url = URL(string: ReciterAudioURLs.surahAudioURL(reciterId: reciterId, surah: surah))
            readerIsOfflineSource = false
        }

        if hasAyahFiles {
            activeSurahTimings = []
            activeReaderAyahURL = url
            pendingRepeatPitch = reciter.repeatPitch
            if reciter.repeatPitch != nil, let url {
                prefetchTeacherAyah(url: url)
            }
        } else {
            activeReaderAyahURL = nil
            pendingRepeatPitch = nil
            let timings = bundledSegments(reciterId: reciterId, surah: surah)
            activeSurahTimings = timings
            if let seg = timings.first(where: { $0.ayahNumber == readerAyah }), seg.startMs > 0 {
                initialSeekSec = Double(seg.startMs) / 1000.0
            }
        }

        guard let url else { return }
        startAVPlayer(url: url, rate: readerSpeed, initialSeekSec: initialSeekSec)
        readerIsPlaying = true
        onReaderAyahChanged?(readerSurah, readerAyah)
        updateNowPlaying()
        syncAmbientPlayback()
    }

    func toggleReaderPlayPause() {
        guard readerActive else { return }
        if isPlayingPitchRepeat {
            if readerIsPlaying {
                pitchPlayerNode?.pause()
                readerIsPlaying = false
            } else {
                onWillStartPlaying?()
                configureAudioSession()
                try? pitchEngine?.start()
                pitchPlayerNode?.play()
                readerIsPlaying = true
            }
            updateNowPlaying()
            syncAmbientPlayback()
            return
        }
        if readerIsPlaying {
            player?.pause()
            readerIsPlaying = false
            readerIsBuffering = false
        } else {
            if readerHasError {
                playReaderAyah(
                    surah: readerSurah,
                    ayah: readerAyah,
                    reciterId: readerReciterId,
                    surahName: readerSurahName,
                    surahAyahCount: readerSurahAyahCount,
                    pageLastAyah: readerPageLastAyah
                )
                return
            }
            onWillStartPlaying?()
            configureAudioSession()
            desiredPlaybackRate = readerSpeed
            player?.defaultRate = readerSpeed
            player?.play()
            readerIsPlaying = true
        }
        updateNowPlaying()
        syncAmbientPlayback()
    }

    func nextReaderAyah() {
        guard readerActive else { return }
        if readerAyah < readerSurahAyahCount {
            playReaderAyah(
                surah: readerSurah,
                ayah: readerAyah + 1,
                reciterId: readerReciterId,
                surahName: readerSurahName,
                surahAyahCount: readerSurahAyahCount,
                pageLastAyah: readerPageLastAyah
            )
        } else if readerSurah < 114 {
            let nextS = readerSurah + 1
            let nextCount = Surah.ayahCount(for: nextS)
            playReaderAyah(
                surah: nextS,
                ayah: 1,
                reciterId: readerReciterId,
                surahName: "",
                surahAyahCount: nextCount,
                pageLastAyah: nil
            )
        }
    }

    func previousReaderAyah() {
        guard readerActive else { return }
        if readerPositionSec > 3.5 {
            seekReader(toSeconds: 0)
            return
        }
        if readerAyah > 1 {
            playReaderAyah(
                surah: readerSurah,
                ayah: readerAyah - 1,
                reciterId: readerReciterId,
                surahName: readerSurahName,
                surahAyahCount: readerSurahAyahCount,
                pageLastAyah: readerPageLastAyah
            )
        } else if readerSurah > 1 {
            let prevS = readerSurah - 1
            let prevCount = Surah.ayahCount(for: prevS)
            playReaderAyah(
                surah: prevS,
                ayah: prevCount,
                reciterId: readerReciterId,
                surahName: "",
                surahAyahCount: prevCount,
                pageLastAyah: nil
            )
        }
    }

    func seekReader(toSeconds seconds: Double) {
        let target = max(0, min(readerDurationSec > 0 ? readerDurationSec : seconds, seconds))
        player?.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        readerPositionSec = target
        updateNowPlaying()
    }

    func seekReader(deltaSeconds: Double) {
        seekReader(toSeconds: readerPositionSec + deltaSeconds)
    }

    func setReaderSpeed(_ speed: Float) {
        readerSpeed = speed
        desiredPlaybackRate = speed
        pitchTimeUnit?.rate = speed
        player?.defaultRate = speed
        if readerIsPlaying && !isPlayingPitchRepeat {
            player?.rate = speed
        }
        updateNowPlaying()
    }

    func stopReader() {
        teardownPitchRepeat()
        activeSurahTimings = []
        activeReaderAyahURL = nil
        pendingRepeatPitch = nil
        if !activeModeIsListening {
            teardownAVPlayer()
        }
        readerActive = false
        readerIsPlaying = false
        readerIsBuffering = false
        readerHasError = false
        readerPositionSec = 0
        readerDurationSec = 0
        syncAmbientPlayback()
        updateNowPlaying()
    }

    // MARK: - Listening Library Playback

    func playReciter(
        _ reciterId: String,
        surahNumber: Int = 1,
        shuffle: Bool = false,
        surahs: [Surah],
        language: String
    ) {
        let queue = ListenTitles.reciterQueue(reciterId: reciterId, surahs: surahs, language: language)
        guard !queue.isEmpty else { return }
        let idx: Int
        if shuffle {
            idx = Int.random(in: 0..<queue.count)
        } else {
            idx = queue.firstIndex(where: { $0.surahNumber == surahNumber }) ?? 0
        }
        listeningShuffle = shuffle
        startListeningQueue(queue, startIndex: idx, seekMs: 0)
    }

    func playRare(
        _ collectionId: String,
        trackIndex: Int = 0,
        shuffle: Bool = false,
        surahs: [Surah],
        language: String
    ) {
        guard let col = ListeningCatalog.rare(id: collectionId) else { return }
        let queue = ListenTitles.rareQueue(collection: col, surahs: surahs, language: language)
        guard !queue.isEmpty else { return }
        let idx = shuffle ? Int.random(in: 0..<queue.count) : max(0, min(queue.count - 1, trackIndex))
        listeningShuffle = shuffle
        startListeningQueue(queue, startIndex: idx, seekMs: 0)
    }

    func resumeLastSession(surahs: [Surah], language: String) {
        guard let session = lastSession else { return }
        let queue: [ListeningTrack]
        switch session.kind {
        case .surah:
            queue = ListenTitles.reciterQueue(reciterId: session.sourceId, surahs: surahs, language: language)
        case .rare:
            guard let col = ListeningCatalog.rare(id: session.sourceId) else { return }
            queue = ListenTitles.rareQueue(collection: col, surahs: surahs, language: language)
        }
        let idx = queue.firstIndex(where: { $0.id == session.trackId }) ?? 0
        startListeningQueue(queue, startIndex: idx, seekMs: session.positionMs)
    }

    private func startListeningQueue(_ queue: [ListeningTrack], startIndex: Int, seekMs: Int64) {
        stopReader()
        activeModeIsListening = true
        listeningQueue = queue
        listeningIndex = max(0, min(queue.count - 1, startIndex))
        triedFallbackForTrackId.removeAll()
        loadCurrentListeningTrack(seekMs: seekMs)
    }

    private func loadCurrentListeningTrack(seekMs: Int64 = 0) {
        guard let track = currentListeningTrack else { return }
        listeningHasError = false
        listeningIsBuffering = true
        listeningPositionSec = Double(seekMs) / 1000.0
        listeningDurationSec = 0

        let localURL = localFileURL(for: track)
        let targetURL: URL?
        if let localURL, FileManager.default.fileExists(atPath: localURL.path) {
            targetURL = localURL
            listeningIsLocal = true
        } else {
            targetURL = URL(string: track.streamUrl)
            listeningIsLocal = false
        }

        guard let targetURL else {
            listeningHasError = true
            listeningIsBuffering = false
            return
        }

        startAVPlayer(url: targetURL, rate: listeningSpeed, initialSeekSec: seekMs > 0 ? Double(seekMs) / 1000.0 : 0)
        listeningIsPlaying = true
        persistListeningSession()
        updateNowPlaying()
        syncAmbientPlayback()
    }

    func toggleListeningPlayPause() {
        guard currentListeningTrack != nil else { return }
        if listeningHasError {
            triedFallbackForTrackId.removeAll()
            loadCurrentListeningTrack(seekMs: Int64(listeningPositionSec * 1000))
            return
        }
        if listeningIsPlaying {
            player?.pause()
            listeningIsPlaying = false
            listeningIsBuffering = false
            persistListeningSession()
        } else {
            onWillStartPlaying?()
            configureAudioSession()
            desiredPlaybackRate = listeningSpeed
            player?.defaultRate = listeningSpeed
            player?.play()
            listeningIsPlaying = true
        }
        updateNowPlaying()
        syncAmbientPlayback()
    }

    func playListeningTrack(at index: Int) {
        guard index >= 0 && index < listeningQueue.count else { return }
        listeningIndex = index
        triedFallbackForTrackId.removeAll()
        loadCurrentListeningTrack()
    }

    func nextListeningTrack() {
        guard !listeningQueue.isEmpty else { return }
        if listeningShuffle && listeningQueue.count > 1 {
            var next = listeningIndex
            while next == listeningIndex {
                next = Int.random(in: 0..<listeningQueue.count)
            }
            listeningIndex = next
            loadCurrentListeningTrack()
        } else if listeningIndex + 1 < listeningQueue.count {
            listeningIndex += 1
            loadCurrentListeningTrack()
        } else if listeningRepeat == .all {
            listeningIndex = 0
            loadCurrentListeningTrack()
        }
    }

    func previousListeningTrack() {
        guard !listeningQueue.isEmpty else { return }
        if listeningPositionSec > 4.0 || listeningIndex <= 0 {
            seekListening(toSeconds: 0)
        } else {
            listeningIndex -= 1
            loadCurrentListeningTrack()
        }
    }

    func seekListening(toSeconds seconds: Double) {
        let clamped = max(0, min(listeningDurationSec > 0 ? listeningDurationSec : seconds, seconds))
        player?.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        listeningPositionSec = clamped
        persistListeningSession()
        updateNowPlaying()
    }

    func seekListening(deltaSeconds: Double) {
        seekListening(toSeconds: listeningPositionSec + deltaSeconds)
    }

    func setListeningSpeed(_ speed: Float) {
        listeningSpeed = speed
        desiredPlaybackRate = speed
        player?.defaultRate = speed
        if listeningIsPlaying {
            player?.rate = speed
        }
        updateNowPlaying()
    }

    func cycleListeningRepeat() {
        switch listeningRepeat {
        case .off: listeningRepeat = .all
        case .all: listeningRepeat = .one
        case .one: listeningRepeat = .off
        }
    }

    func toggleListeningShuffle() {
        listeningShuffle.toggle()
    }

    func setSleepTimer(minutes: Int) {
        sleepAtEndOfTrack = false
        let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepEndDate = end
        sleepTask?.cancel()
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard let self, !Task.isCancelled else { return }
            self.pauseForSleepTimer()
        }
    }

    func setSleepAtEndOfTrack() {
        sleepTask?.cancel()
        sleepEndDate = nil
        sleepAtEndOfTrack = true
    }

    func cancelSleepTimer() {
        sleepTask?.cancel()
        sleepEndDate = nil
        sleepAtEndOfTrack = false
    }

    func stopListening() {
        stopListeningInternal(clearQueue: true)
    }

    private func stopListeningInternal(clearQueue: Bool) {
        cancelSleepTimer()
        if activeModeIsListening {
            persistListeningSession()
            teardownAVPlayer()
        }
        listeningIsPlaying = false
        listeningIsBuffering = false
        if clearQueue {
            listeningQueue = []
            listeningIndex = -1
            listeningPositionSec = 0
            listeningDurationSec = 0
        }
        syncAmbientPlayback()
        updateNowPlaying()
    }

    func pauseForAdhan() {
        pauseActivePlayers()
        updateNowPlaying()
    }

    func pauseForOtherAudio() {
        // Leave Now Playing metadata untouched so the incoming radio stream owns Lock Screen controls.
        pauseActivePlayers()
    }

    private func pauseActivePlayers() {
        if readerIsPlaying || readerIsBuffering {
            if isPlayingPitchRepeat {
                pitchPlayerNode?.pause()
            } else {
                player?.pause()
            }
            readerIsPlaying = false
            readerIsBuffering = false
        }
        if listeningIsPlaying || listeningIsBuffering {
            player?.pause()
            listeningIsPlaying = false
            listeningIsBuffering = false
        }
        syncAmbientPlayback()
    }

    private func pauseForSleepTimer() {
        sleepEndDate = nil
        sleepAtEndOfTrack = false
        if listeningIsPlaying {
            player?.pause()
            listeningIsPlaying = false
            persistListeningSession()
        }
        if readerIsPlaying {
            player?.pause()
            readerIsPlaying = false
        }
        syncAmbientPlayback()
        updateNowPlaying()
    }

    // MARK: - AVPlayer Plumbing

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func configureSessionObservers() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                guard let self, let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                switch type {
                case .began:
                    self.wasPlayingListeningBeforeInterruption = self.listeningIsPlaying
                    self.wasPlayingReaderBeforeInterruption = self.readerIsPlaying
                    self.pauseForAdhan()
                case .ended:
                    let opts = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    if opts.contains(.shouldResume) {
                        if self.wasPlayingListeningBeforeInterruption && self.hasActiveListening && !self.listeningIsPlaying {
                            self.toggleListeningPlayPause()
                        } else if self.wasPlayingReaderBeforeInterruption && self.readerActive && !self.readerIsPlaying {
                            self.toggleReaderPlayPause()
                        }
                    }
                    self.wasPlayingListeningBeforeInterruption = false
                    self.wasPlayingReaderBeforeInterruption = false
                @unknown default:
                    break
                }
            }
        }

        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let reasonRaw,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw),
                      reason == .oldDeviceUnavailable else { return }
                self.pauseForAdhan()
            }
        }
    }

    private func teardownAVPlayer() {
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
        if let obs = timeObserver {
            player?.removeTimeObserver(obs)
            timeObserver = nil
        }
        if let endObs = endObserver {
            NotificationCenter.default.removeObserver(endObs)
            endObserver = nil
        }
        if let failObs = failObserver {
            NotificationCenter.default.removeObserver(failObs)
            failObserver = nil
        }
        pendingInitialSeekSec = 0
        player?.pause()
        player = nil
    }

    private func startAVPlayer(url: URL, rate: Float, initialSeekSec: Double = 0) {
        onWillStartPlaying?()
        teardownAVPlayer()
        configureAudioSession()

        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 12
        let av = AVPlayer(playerItem: item)
        av.automaticallyWaitsToMinimizeStalling = true
        av.defaultRate = rate
        self.player = av
        self.pendingInitialSeekSec = max(0, initialSeekSec)
        self.desiredPlaybackRate = rate

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            let status = observed.status
            let durRaw = observed.duration.seconds
            Task { @MainActor [weak self] in
                guard let self, self.player?.currentItem === observed else { return }
                switch status {
                case .readyToPlay:
                    let dur = (durRaw.isFinite && durRaw > 0) ? durRaw : 0
                    if dur > 0 {
                        if self.activeModeIsListening {
                            self.listeningDurationSec = dur
                        } else {
                            self.readerDurationSec = dur
                        }
                    }
                    if self.pendingInitialSeekSec > 0 {
                        let target = self.pendingInitialSeekSec
                        self.pendingInitialSeekSec = 0
                        self.player?.seek(
                            to: CMTime(seconds: target, preferredTimescale: 600),
                            toleranceBefore: .zero,
                            toleranceAfter: .zero
                        )
                    }
                    self.updateNowPlaying()
                case .failed:
                    self.handleItemFailed()
                default:
                    break
                }
            }
        }

        timeControlObservation = av.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
            let status = observed.timeControlStatus
            Task { @MainActor [weak self] in
                guard let self, self.player === observed else { return }
                switch status {
                case .playing:
                    if self.activeModeIsListening {
                        self.listeningIsBuffering = false
                        self.listeningHasError = false
                        self.listeningIsPlaying = true
                    } else {
                        self.readerIsBuffering = false
                        self.readerHasError = false
                        self.readerIsPlaying = true
                    }
                    self.syncAmbientPlayback()
                    self.updateNowPlaying()
                case .waitingToPlayAtSpecifiedRate:
                    if self.activeModeIsListening {
                        if !self.listeningHasError { self.listeningIsBuffering = true }
                    } else {
                        if !self.readerHasError { self.readerIsBuffering = true }
                    }
                case .paused:
                    if self.activeModeIsListening {
                        self.listeningIsBuffering = false
                        if observed.rate == 0 { self.listeningIsPlaying = false }
                    } else {
                        self.readerIsBuffering = false
                        if observed.rate == 0 && !self.isPlayingPitchRepeat { self.readerIsPlaying = false }
                    }
                    self.syncAmbientPlayback()
                    self.updateNowPlaying()
                @unknown default:
                    break
                }
            }
        }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = av.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let sec = time.seconds.isFinite ? max(0, time.seconds) : 0
            Task { @MainActor [weak self] in
                guard let self, let activePlayer = self.player else { return }
                let durRaw = activePlayer.currentItem?.duration.seconds ?? 0
                let dur = (durRaw.isFinite && durRaw > 0) ? durRaw : 0
                if self.activeModeIsListening {
                    self.listeningPositionSec = sec
                    let durationJustLoaded = self.listeningDurationSec <= 0 && dur > 0
                    if dur > 0 { self.listeningDurationSec = dur }
                    if activePlayer.timeControlStatus == .playing {
                        self.listeningIsBuffering = false
                    }
                    if durationJustLoaded { self.updateNowPlaying() }
                } else {
                    self.readerPositionSec = sec
                    let durationJustLoaded = self.readerDurationSec <= 0 && dur > 0
                    if dur > 0 { self.readerDurationSec = dur }
                    if durationJustLoaded { self.updateNowPlaying() }
                    if !self.activeSurahTimings.isEmpty && self.readerIsPlaying {
                        let posMs = Int64(sec * 1000)
                        if let seg = BundledReciterTimings.ayah(atMs: posMs, in: self.activeSurahTimings),
                           seg.ayahNumber != self.readerAyah {
                            let crossedPage = self.readerScope == .page && self.readerPageLastAyah.map { seg.ayahNumber > $0 } == true
                            if self.readerScope == .singleAyah || crossedPage {
                                activePlayer.pause()
                                self.readerIsPlaying = false
                                self.syncAmbientPlayback()
                                self.updateNowPlaying()
                            } else {
                                self.readerAyah = seg.ayahNumber
                                self.onReaderAyahChanged?(self.readerSurah, seg.ayahNumber)
                            }
                        }
                    }
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleItemEnded()
            }
        }

        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleItemFailed()
            }
        }

        av.play()
    }

    private func handleItemEnded() {
        if activeModeIsListening {
            if sleepAtEndOfTrack {
                pauseForSleepTimer()
                return
            }
            if listeningRepeat == .one {
                seekListening(toSeconds: 0)
                player?.defaultRate = listeningSpeed
                player?.play()
                listeningIsPlaying = true
                return
            }
            if listeningShuffle || listeningIndex + 1 < listeningQueue.count || listeningRepeat == .all {
                nextListeningTrack()
            } else {
                listeningIsPlaying = false
                listeningPositionSec = 0
                syncAmbientPlayback()
                updateNowPlaying()
            }
        } else {
            // Reader Ayah-by-Ayah scope, teacher pitch-repeat, & repeat handling
            if !ReciterAudioURLs.hasReaderAyahAudio(readerReciterId) {
                if readerScope == .continuous && readerSurah < 114 {
                    let nextS = readerSurah + 1
                    playReaderAyah(
                        surah: nextS,
                        ayah: 1,
                        reciterId: readerReciterId,
                        surahName: "",
                        surahAyahCount: Surah.ayahCount(for: nextS),
                        pageLastAyah: nil
                    )
                    return
                }
                readerIsPlaying = false
                syncAmbientPlayback()
                return
            }
            if let pitch = pendingRepeatPitch, let sourceURL = activeReaderAyahURL {
                pendingRepeatPitch = nil
                startPitchRepeat(from: sourceURL, pitch: pitch)
                return
            }
            advanceAfterReaderAyahCompleted()
        }
    }

    private func advanceAfterReaderAyahCompleted() {
        readerRepeatDone += 1
        if readerRepeatTarget == 0 || readerRepeatDone < readerRepeatTarget {
            pendingRepeatPitch = Reciter.byId(readerReciterId).repeatPitch
            seekReader(toSeconds: 0)
            player?.defaultRate = readerSpeed
            player?.play()
            readerIsPlaying = true
            return
        }
        readerRepeatDone = 0
        switch readerScope {
        case .singleAyah:
            readerIsPlaying = false
            syncAmbientPlayback()
        case .page:
            if let lastOnPage = readerPageLastAyah, readerAyah >= lastOnPage {
                readerIsPlaying = false
                syncAmbientPlayback()
            } else if readerAyah < readerSurahAyahCount {
                nextReaderAyah()
            } else {
                readerIsPlaying = false
                syncAmbientPlayback()
            }
        case .surah:
            if readerAyah < readerSurahAyahCount {
                nextReaderAyah()
            } else {
                readerIsPlaying = false
                syncAmbientPlayback()
            }
        case .continuous:
            if readerAyah < readerSurahAyahCount || readerSurah < 114 {
                nextReaderAyah()
            } else {
                readerIsPlaying = false
                syncAmbientPlayback()
            }
        }
    }

    private func bundledSegments(reciterId: String, surah: Int) -> [AyahAudioTiming] {
        guard BundledReciterTimings.bundledReciterIds.contains(reciterId) else { return [] }
        if let cached = bundledTimingsCache[reciterId] {
            return cached[surah] ?? []
        }
        guard let url = Bundle.main.url(forResource: reciterId, withExtension: "tsv", subdirectory: "Data")
            ?? Bundle.main.url(forResource: reciterId, withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            bundledTimingsCache[reciterId] = [:]
            return []
        }
        let parsed = BundledReciterTimings.parseTSV(text)
        bundledTimingsCache[reciterId] = parsed
        return parsed[surah] ?? []
    }

    private func teacherCacheURL(for remoteURL: URL) -> URL {
        let safe = remoteURL.lastPathComponent.isEmpty ? "ayah.mp3" : remoteURL.lastPathComponent
        return teacherCacheDir.appendingPathComponent(safe)
    }

    private func prefetchTeacherAyah(url: URL) {
        let local = teacherCacheURL(for: url)
        guard !FileManager.default.fileExists(atPath: local.path) else { return }
        Task.detached(priority: .utility) {
            if let (data, resp) = try? await URLSession.shared.data(from: url),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               data.count > 512 {
                try? data.write(to: local, options: .atomic)
            }
        }
    }

    private func startPitchRepeat(from sourceURL: URL, pitch: Float) {
        teardownPitchRepeat()
        isPlayingPitchRepeat = true
        let local = sourceURL.isFileURL ? sourceURL : teacherCacheURL(for: sourceURL)
        pitchTask = Task { [weak self] in
            guard let self else { return }
            if !FileManager.default.fileExists(atPath: local.path) {
                if let (data, resp) = try? await URLSession.shared.data(from: sourceURL),
                   let http = resp as? HTTPURLResponse,
                   (200...299).contains(http.statusCode),
                   data.count > 512 {
                    try? data.write(to: local, options: .atomic)
                }
            }
            guard !Task.isCancelled else { return }
            guard FileManager.default.fileExists(atPath: local.path) else {
                self.isPlayingPitchRepeat = false
                self.advanceAfterReaderAyahCompleted()
                return
            }
            do {
                let file = try AVAudioFile(forReading: local)
                let engine = AVAudioEngine()
                let node = AVAudioPlayerNode()
                let unit = AVAudioUnitTimePitch()
                unit.pitch = Float(1200.0 * log2(Double(max(0.5, min(2.0, pitch)))))
                unit.rate = self.readerSpeed
                engine.attach(node)
                engine.attach(unit)
                engine.connect(node, to: unit, format: file.processingFormat)
                engine.connect(unit, to: engine.mainMixerNode, format: file.processingFormat)
                try engine.start()

                self.pitchEngine = engine
                self.pitchPlayerNode = node
                self.pitchTimeUnit = unit
                self.configureAudioSession()

                node.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.isPlayingPitchRepeat else { return }
                        self.teardownPitchRepeat()
                        self.advanceAfterReaderAyahCompleted()
                    }
                }
                node.play()
                self.readerIsPlaying = true
                self.syncAmbientPlayback()
                self.updateNowPlaying()
            } catch {
                self.teardownPitchRepeat()
                self.advanceAfterReaderAyahCompleted()
            }
        }
    }

    private func teardownPitchRepeat() {
        pitchTask?.cancel()
        pitchTask = nil
        pitchPlayerNode?.stop()
        pitchEngine?.stop()
        pitchPlayerNode = nil
        pitchTimeUnit = nil
        pitchEngine = nil
        isPlayingPitchRepeat = false
    }

    private func handleItemFailed() {
        if activeModeIsListening, let track = currentListeningTrack {
            if let mirror = track.fallbackUrl,
               mirror != track.streamUrl,
               !triedFallbackForTrackId.contains(track.id),
               let mirrorURL = URL(string: mirror) {
                triedFallbackForTrackId.insert(track.id)
                listeningIsBuffering = true
                startAVPlayer(url: mirrorURL, rate: listeningSpeed, initialSeekSec: listeningPositionSec)
                return
            }
            listeningHasError = true
            listeningIsPlaying = false
            listeningIsBuffering = false
        } else {
            if !ReciterAudioURLs.hasReaderAyahAudio(readerReciterId) && !triedReaderFallback {
                let urls = ReciterAudioURLs.listeningSurahURLs(reciterId: readerReciterId, surah: readerSurah)
                if urls.count > 1, let mirrorURL = URL(string: urls[1]) {
                    triedReaderFallback = true
                    readerIsBuffering = true
                    startAVPlayer(url: mirrorURL, rate: readerSpeed, initialSeekSec: readerPositionSec)
                    return
                }
            }
            readerIsPlaying = false
            readerIsBuffering = false
            readerHasError = true
        }
        syncAmbientPlayback()
        updateNowPlaying()
    }

    private func persistListeningSession() {
        guard let track = currentListeningTrack else { return }
        let session = ListeningSession(
            kind: track.kind,
            sourceId: track.sourceId,
            trackId: track.id,
            title: track.title,
            artist: track.artist,
            positionMs: Int64(max(0, listeningPositionSec) * 1000),
            durationMs: Int64(max(0, listeningDurationSec) * 1000)
        )
        lastSession = session
        userStore.saveListeningSession(session)
    }

    // MARK: - Lock Screen / Control Center

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.remoteYieldedToOtherPlayer, let fallback = self.remotePlayFallback {
                    fallback()
                } else if self.activeModeIsListening && self.hasActiveListening {
                    if !self.listeningIsPlaying { self.toggleListeningPlayPause() }
                } else if self.readerActive {
                    if !self.readerIsPlaying { self.toggleReaderPlayPause() }
                } else {
                    self.remotePlayFallback?()
                }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.remoteYieldedToOtherPlayer, let fallback = self.remotePauseFallback {
                    fallback()
                } else if self.activeModeIsListening && self.hasActiveListening {
                    if self.listeningIsPlaying { self.toggleListeningPlayPause() }
                } else if self.readerActive {
                    if self.readerIsPlaying { self.toggleReaderPlayPause() }
                } else {
                    self.remotePauseFallback?()
                }
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.remoteYieldedToOtherPlayer, let fallback = self.remoteToggleFallback {
                    fallback()
                } else if self.activeModeIsListening && self.hasActiveListening {
                    self.toggleListeningPlayPause()
                } else if self.readerActive {
                    self.toggleReaderPlayPause()
                } else {
                    self.remoteToggleFallback?()
                }
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.remoteYieldedToOtherPlayer, let fallback = self.remoteNextFallback {
                    fallback()
                } else if self.activeModeIsListening && self.hasActiveListening {
                    self.nextListeningTrack()
                } else if self.readerActive {
                    self.nextReaderAyah()
                } else {
                    self.remoteNextFallback?()
                }
            }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.remoteYieldedToOtherPlayer, let fallback = self.remotePrevFallback {
                    fallback()
                } else if self.activeModeIsListening && self.hasActiveListening {
                    self.previousListeningTrack()
                } else if self.readerActive {
                    self.previousReaderAyah()
                } else {
                    self.remotePrevFallback?()
                }
            }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor [weak self] in
                guard let self, !self.remoteYieldedToOtherPlayer else { return }
                if self.activeModeIsListening {
                    self.seekListening(toSeconds: posEvent.positionTime)
                } else if self.readerActive {
                    self.seekReader(toSeconds: posEvent.positionTime)
                }
            }
            return .success
        }
    }

    private func updateNowPlaying() {
        var info: [String: Any] = [:]
        if activeModeIsListening, let track = currentListeningTrack {
            info[MPMediaItemPropertyTitle] = track.title
            info[MPMediaItemPropertyArtist] = track.artist
            info[MPMediaItemPropertyPlaybackDuration] = listeningDurationSec
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = listeningPositionSec
            info[MPNowPlayingInfoPropertyPlaybackRate] = listeningIsPlaying ? Double(listeningSpeed) : 0.0
            if let asset = track.artworkAsset, let img = UIImage(named: asset) {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        } else if readerActive {
            let reciter = Reciter.byId(readerReciterId)
            info[MPMediaItemPropertyTitle] = readerSurahName.isEmpty ? "Surah \(readerSurah)" : readerSurahName
            info[MPMediaItemPropertyArtist] = reciter.englishName
            info[MPMediaItemPropertyPlaybackDuration] = readerDurationSec
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = readerPositionSec
            info[MPNowPlayingInfoPropertyPlaybackRate] = readerIsPlaying ? Double(readerSpeed) : 0.0
            if let asset = reciter.photoAssetName, let img = UIImage(named: asset) {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        } else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
    }

    // MARK: - Ambient Sound Mixer

    func chooseAmbient(_ sound: AmbientSound?) {
        if activeAmbient == sound {
            activeAmbient = nil
            ambientPlayer?.stop()
            ambientPlayer = nil
            return
        }
        activeAmbient = sound
        guard let sound else {
            ambientPlayer?.stop()
            ambientPlayer = nil
            return
        }
        let fileURL = ambientDir.appendingPathComponent(sound.fileName)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            ambientStates[sound] = .ready
            prepareAndSyncAmbient(sound: sound, url: fileURL)
        } else {
            downloadAmbient(sound)
        }
    }

    func downloadAmbient(_ sound: AmbientSound) {
        let key = "ambient/\(sound.rawValue)"
        SirajBackgroundDownloader.shared.cancel(id: key)
        ambientStates[sound] = .downloading
        let dest = ambientDir.appendingPathComponent(sound.fileName)
        SirajBackgroundDownloader.shared.enqueue(
            id: key,
            groupId: "ambient",
            urls: [sound.cdnURL, sound.rawURL],
            destination: dest,
            minBytes: 50_000
        )
    }

    func setAmbientVolume(_ value: Float) {
        ambientVolume = min(1, max(0, value))
        ambientPlayer?.volume = ambientVolume * 0.45
    }

    private func prepareAndSyncAmbient(sound: AmbientSound, url: URL) {
        do {
            let ap = try AVAudioPlayer(contentsOf: url)
            ap.numberOfLoops = -1
            ap.volume = ambientVolume * 0.45
            ap.prepareToPlay()
            ambientPlayer = ap
            syncAmbientPlayback()
        } catch {
            ambientStates[sound] = .failed
        }
    }

    private func syncAmbientPlayback() {
        guard let ap = ambientPlayer else { return }
        if activeAmbient != nil && isAnyPlaying {
            if !ap.isPlaying { ap.play() }
        } else {
            if ap.isPlaying { ap.pause() }
        }
    }

    private func scanAmbientFiles() {
        let fm = FileManager.default
        for s in AmbientSound.allCases {
            let path = ambientDir.appendingPathComponent(s.fileName).path
            ambientStates[s] = fm.fileExists(atPath: path) ? .ready : .absent
        }
    }

    // MARK: - Offline Downloads

    func localSurahURL(reciterId: String, surah: Int) -> URL {
        let dir = surahsDir.appendingPathComponent(reciterId, isDirectory: true)
        return dir.appendingPathComponent(String(format: "%03d.mp3", surah))
    }

    func localRareURL(fileName: String) -> URL {
        rareDir.appendingPathComponent(fileName)
    }

    func localFileURL(for track: ListeningTrack) -> URL? {
        switch track.kind {
        case .surah:
            return localSurahURL(reciterId: track.sourceId, surah: track.surahNumber)
        case .rare:
            guard let fn = track.fileName else { return nil }
            return localRareURL(fileName: fn)
        }
    }

    func isSurahDownloaded(reciterId: String, surah: Int) -> Bool {
        downloadedSurahs[reciterId]?.contains(surah) ?? false
    }

    func isRareDownloaded(collectionId: String, fileName: String) -> Bool {
        downloadedRare[collectionId]?.contains(fileName) ?? false
    }

    func downloadKey(reciterId: String, surah: Int) -> String {
        "surah/\(reciterId)/\(surah)"
    }

    func downloadKey(rare: RareTrack) -> String {
        rare.id
    }

    private func loc(_ key: String) -> String {
        localizer.string(key, lang: notificationLanguage)
    }

    private func loc(_ key: String, _ args: Any...) -> String {
        localizer.formatArray(key, lang: notificationLanguage, args: args)
    }

    private func beginAudioDownloadNotification(addedCount: Int, title: String) {
        guard addedCount > 0 else { return }
        SirajBackgroundWorkNotifier.shared.ensurePermissionIfNeeded()
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: "quran_audio") { [weak self] in
            self?.stopDownloads()
        }
        if audioNoticeTotal == 0 {
            audioNoticeDone = 0
            audioNoticeFailed = 0
            audioNoticeLabel = title
        }
        audioNoticeTotal += addedCount
        let body = audioNoticeTotal > 1
            ? loc("listen_downloading_progress", String(audioNoticeDone), String(audioNoticeTotal))
            : loc("media_downloading_percent", "0%")
        SirajBackgroundWorkNotifier.shared.postProgress(
            workId: "quran_audio",
            title: audioNoticeLabel.isEmpty ? loc("nav_quran") : audioNoticeLabel,
            body: body,
            percent: 0,
            stageKey: "audio_start_\(audioNoticeTotal)",
            route: "listen",
            force: true
        )
    }

    func downloadSurah(reciterId: String, surah: Int) {
        let key = downloadKey(reciterId: reciterId, surah: surah)
        guard activeDownloads[key] == nil, !isSurahDownloaded(reciterId: reciterId, surah: surah) else { return }
        failedDownloads.remove(key)
        activeDownloads[key] = 0.02
        let urls = ReciterAudioURLs.listeningSurahURLs(reciterId: reciterId, surah: surah)
        let dest = localSurahURL(reciterId: reciterId, surah: surah)
        let reciterName = Reciter.byId(reciterId).shortDisplayName(language: notificationLanguage)
        beginAudioDownloadNotification(addedCount: 1, title: reciterName)
        SirajBackgroundDownloader.shared.enqueue(
            id: key,
            groupId: "audio/single",
            urls: urls,
            destination: dest,
            minBytes: 4096
        )
    }

    func downloadAllSurahs(reciterId: String) {
        stopDownloads()
        let groupId = "audio/batch/\(reciterId)"
        var queuedCount = 0
        for s in 1...114 {
            if isSurahDownloaded(reciterId: reciterId, surah: s) { continue }
            let key = downloadKey(reciterId: reciterId, surah: s)
            failedDownloads.remove(key)
            activeDownloads[key] = 0.01
            let urls = ReciterAudioURLs.listeningSurahURLs(reciterId: reciterId, surah: s)
            let dest = localSurahURL(reciterId: reciterId, surah: s)
            SirajBackgroundDownloader.shared.enqueue(
                id: key,
                groupId: groupId,
                urls: urls,
                destination: dest,
                minBytes: 4096
            )
            queuedCount += 1
        }
        batchDownloadingSourceId = queuedCount > 0 ? reciterId : nil
        if queuedCount > 0 {
            let reciterName = Reciter.byId(reciterId).shortDisplayName(language: notificationLanguage)
            beginAudioDownloadNotification(addedCount: queuedCount, title: reciterName)
        }
    }

    func downloadRareTrack(_ track: RareTrack) {
        let key = downloadKey(rare: track)
        guard activeDownloads[key] == nil, !isRareDownloaded(collectionId: track.collectionId, fileName: track.fileName) else { return }
        failedDownloads.remove(key)
        activeDownloads[key] = 0.02
        let dest = localRareURL(fileName: track.fileName)
        let title = ListeningCatalog.rare(id: track.collectionId)?.localizedName(language: notificationLanguage) ?? loc("nav_quran")
        beginAudioDownloadNotification(addedCount: 1, title: title)
        SirajBackgroundDownloader.shared.enqueue(
            id: key,
            groupId: "audio/single",
            urls: [track.url, track.fallbackUrl],
            destination: dest,
            minBytes: 4096
        )
    }

    func downloadAllRare(_ collection: RareCollection) {
        stopDownloads()
        let groupId = "audio/batch/\(collection.id)"
        var queuedCount = 0
        for track in collection.tracks {
            if isRareDownloaded(collectionId: collection.id, fileName: track.fileName) { continue }
            let key = downloadKey(rare: track)
            failedDownloads.remove(key)
            activeDownloads[key] = 0.01
            let dest = localRareURL(fileName: track.fileName)
            SirajBackgroundDownloader.shared.enqueue(
                id: key,
                groupId: groupId,
                urls: [track.url, track.fallbackUrl],
                destination: dest,
                minBytes: 4096
            )
            queuedCount += 1
        }
        batchDownloadingSourceId = queuedCount > 0 ? collection.id : nil
        if queuedCount > 0 {
            beginAudioDownloadNotification(addedCount: queuedCount, title: collection.localizedName(language: notificationLanguage))
        }
    }

    func stopDownload(key: String) {
        SirajBackgroundDownloader.shared.cancel(id: key)
        activeDownloads.removeValue(forKey: key)
        refreshBatchDownloadSource()
        if activeDownloads.isEmpty {
            resetAudioDownloadNotice()
        }
    }

    func stopDownloads() {
        let keysToCancel = Array(activeDownloads.keys)
        if let batchId = batchDownloadingSourceId {
            SirajBackgroundDownloader.shared.cancelGroup("audio/batch/\(batchId)")
        }
        for key in keysToCancel {
            SirajBackgroundDownloader.shared.cancel(id: key)
        }
        batchDownloadingSourceId = nil
        activeDownloads.removeAll()
        resetAudioDownloadNotice()
    }

    private func resetAudioDownloadNotice() {
        audioNoticeTotal = 0
        audioNoticeDone = 0
        audioNoticeFailed = 0
        audioNoticeLabel = ""
        SirajBackgroundWorkNotifier.shared.clear(workId: "quran_audio")
    }

    func reconcileBackgroundDownloads() {
        scanOfflineFiles()
        scanAmbientFiles()
        let live = SirajBackgroundDownloader.shared.activeRecordsSnapshot()
        var restored: [String: Double] = [:]
        var activeBatchSource: String?
        for rec in live {
            if rec.id.hasPrefix("ambient/") {
                let raw = String(rec.id.dropFirst("ambient/".count))
                if let sound = AmbientSound(rawValue: raw) {
                    ambientStates[sound] = .downloading
                }
            } else if rec.id.hasPrefix("surah/") || rec.groupId?.hasPrefix("audio/") == true {
                restored[rec.id] = activeDownloads[rec.id] ?? 0.02
                if let gid = rec.groupId, gid.hasPrefix("audio/batch/") {
                    activeBatchSource = String(gid.dropFirst("audio/batch/".count))
                }
            }
        }
        activeDownloads = restored
        batchDownloadingSourceId = activeBatchSource
    }

    private func attachBackgroundDownloadObserver() {
        downloadObserverToken = SirajBackgroundDownloader.shared.addObserver { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleBackgroundEvent(event)
            }
        }
    }

    private func handleBackgroundEvent(_ event: BackgroundDownloadEvent) {
        switch event {
        case .progress(let id, let groupId, let received, let expected):
            if id.hasPrefix("ambient/") { return }
            guard id.hasPrefix("surah/") || groupId?.hasPrefix("audio/") == true || activeDownloads[id] != nil else { return }
            let frac: Double
            if expected > 0 {
                frac = min(0.99, max(0.02, Double(received) / Double(expected)))
            } else {
                frac = min(0.95, max(0.05, activeDownloads[id] ?? 0.05))
            }
            if let prev = activeDownloads[id], abs(frac - prev) < 0.015, frac < 0.99 {
                return
            }
            activeDownloads[id] = frac
            if audioNoticeTotal == 1 {
                let pct = Int((frac * 100).rounded())
                SirajBackgroundWorkNotifier.shared.postProgress(
                    workId: "quran_audio",
                    title: audioNoticeLabel.isEmpty ? loc("nav_quran") : audioNoticeLabel,
                    body: loc("media_downloading_percent", "\(pct)%"),
                    percent: pct,
                    stageKey: "audio_single",
                    route: "listen"
                )
            }

        case .completed(let id, _, let destination):
            if id.hasPrefix("ambient/") {
                let raw = String(id.dropFirst("ambient/".count))
                if let sound = AmbientSound(rawValue: raw) {
                    ambientStates[sound] = .ready
                    if activeAmbient == sound {
                        prepareAndSyncAmbient(sound: sound, url: destination)
                    }
                }
                return
            }
            activeDownloads.removeValue(forKey: id)
            failedDownloads.remove(id)
            if id.hasPrefix("surah/") {
                let parts = id.split(separator: "/")
                if parts.count == 3, let surahNum = Int(parts[2]) {
                    let reciterId = String(parts[1])
                    var set = downloadedSurahs[reciterId] ?? []
                    set.insert(surahNum)
                    downloadedSurahs[reciterId] = set
                }
            } else {
                for col in ListeningCatalog.rareCollections {
                    if let track = col.tracks.first(where: { $0.id == id }) {
                        var set = downloadedRare[col.id] ?? []
                        set.insert(track.fileName)
                        downloadedRare[col.id] = set
                        break
                    }
                }
            }
            refreshBatchDownloadSource()
            audioNoticeDone += 1
            updateAudioNoticeAfterFileEnded(wasCancelled: false)

        case .failed(let id, let groupId, _, let wasCancelled):
            if id.hasPrefix("ambient/") {
                let raw = String(id.dropFirst("ambient/".count))
                if let sound = AmbientSound(rawValue: raw) {
                    ambientStates[sound] = wasCancelled ? .absent : .failed
                }
                return
            }
            guard id.hasPrefix("surah/") || groupId?.hasPrefix("audio/") == true || activeDownloads[id] != nil else { return }
            activeDownloads.removeValue(forKey: id)
            if !wasCancelled {
                failedDownloads.insert(id)
                audioNoticeFailed += 1
            }
            refreshBatchDownloadSource()
            updateAudioNoticeAfterFileEnded(wasCancelled: wasCancelled)
        }
    }

    private func updateAudioNoticeAfterFileEnded(wasCancelled: Bool) {
        guard audioNoticeTotal > 0 else { return }
        let title = audioNoticeLabel.isEmpty ? loc("nav_quran") : audioNoticeLabel
        if activeDownloads.isEmpty {
            let done = audioNoticeDone
            let failed = audioNoticeFailed
            audioNoticeTotal = 0
            audioNoticeDone = 0
            audioNoticeFailed = 0
            audioNoticeLabel = ""
            if wasCancelled && done == 0 {
                SirajBackgroundWorkNotifier.shared.clear(workId: "quran_audio")
            } else if done > 0 {
                SirajBackgroundWorkNotifier.shared.postCompleted(
                    workId: "quran_audio",
                    title: title,
                    body: loc("ply_downloaded_sub"),
                    route: "listen"
                )
            } else if failed > 0 {
                SirajBackgroundWorkNotifier.shared.postFailed(
                    workId: "quran_audio",
                    title: title,
                    body: loc("setup_failed_body"),
                    route: "listen"
                )
            } else {
                SirajBackgroundWorkNotifier.shared.clear(workId: "quran_audio")
            }
        } else if audioNoticeTotal > 1 {
            let completedOrFailed = audioNoticeDone + audioNoticeFailed
            let pct = Int((min(1.0, Double(completedOrFailed) / Double(max(1, audioNoticeTotal))) * 100).rounded())
            SirajBackgroundWorkNotifier.shared.postProgress(
                workId: "quran_audio",
                title: title,
                body: loc("listen_downloading_progress", String(audioNoticeDone), String(audioNoticeTotal)),
                percent: pct,
                stageKey: "audio_batch",
                route: "listen"
            )
        }
    }

    private func refreshBatchDownloadSource() {
        let live = SirajBackgroundDownloader.shared.activeRecordsSnapshot()
        if let batchRec = live.first(where: { $0.groupId?.hasPrefix("audio/batch/") == true }),
           let gid = batchRec.groupId {
            batchDownloadingSourceId = String(gid.dropFirst("audio/batch/".count))
        } else {
            batchDownloadingSourceId = nil
        }
    }

    func removeDownloads(forReciter reciterId: String) {
        let dir = surahsDir.appendingPathComponent(reciterId, isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        downloadedSurahs.removeValue(forKey: reciterId)
    }

    func removeDownloads(forCollection collection: RareCollection) {
        for track in collection.tracks {
            try? FileManager.default.removeItem(at: localRareURL(fileName: track.fileName))
        }
        downloadedRare.removeValue(forKey: collection.id)
    }

    var offlineSurahCounts: [String: Int] {
        downloadedSurahs.mapValues(\.count)
    }

    var offlineRareCounts: [String: Int] {
        downloadedRare.mapValues(\.count)
    }

    private func scanOfflineFiles() {
        let fm = FileManager.default
        var surahMap: [String: Set<Int>] = [:]
        if let reciterDirs = try? fm.contentsOfDirectory(at: surahsDir, includingPropertiesForKeys: nil) {
            for dir in reciterDirs {
                let recId = dir.lastPathComponent
                if let files = try? fm.contentsOfDirectory(atPath: dir.path) {
                    var nums: Set<Int> = []
                    for f in files where f.hasSuffix(".mp3") {
                        if let n = Int(f.dropLast(4)) { nums.insert(n) }
                    }
                    if !nums.isEmpty { surahMap[recId] = nums }
                }
            }
        }
        downloadedSurahs = surahMap

        var rareMap: [String: Set<String>] = [:]
        if let files = try? fm.contentsOfDirectory(atPath: rareDir.path) {
            let fileSet = Set(files)
            for col in ListeningCatalog.rareCollections {
                let present = Set(col.tracks.map(\.fileName).filter { fileSet.contains($0) })
                if !present.isEmpty { rareMap[col.id] = present }
            }
        }
        downloadedRare = rareMap
    }
}

private extension Surah {
    static let ayahCounts: [Int] = [
        0,
        7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135,
        112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85,
        54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
        14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42,
        29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11,
        11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6
    ]

    static func ayahCount(for surah: Int) -> Int {
        guard surah >= 1 && surah < ayahCounts.count else { return 7 }
        return ayahCounts[surah]
    }
}

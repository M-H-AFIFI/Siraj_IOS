import CoreGraphics
import CoreText
import Foundation
import Observation
import SirajCore
import UIKit

enum QuranAssetStage: Equatable {
    case database
    case fonts
}

enum TajweedFontsState: Equatable {
    case idle
    case downloading(progress: Double)
    case installing
    case ready
    case failed

    var isWorking: Bool {
        switch self {
        case .downloading, .installing, .ready: return true
        default: return false
        }
    }
}

struct PageFontAyahWord {
    let face: QcfFaceMetrics
    let glyphs: String
    let emWidth: CGFloat
}

struct PageFontAyahModel {
    let words: [PageFontAyahWord]
    let spokenText: String
    let ascentEm: CGFloat
    let descentEm: CGFloat

    init(words: [PageFontAyahWord], spokenText: String) {
        self.words = words
        self.spokenText = spokenText
        self.ascentEm = words.map(\.face.ascentEm).max() ?? 0.9
        self.descentEm = words.map(\.face.descentEm).max() ?? 0.3
    }
}

enum QuranAssetState: Equatable {
    case checking
    case needsDownload
    case downloading(stage: QuranAssetStage, progress: Double, receivedBytes: Int64, totalBytes: Int64)
    case unpacking(stage: QuranAssetStage, progress: Double)
    case ready
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    var isBusy: Bool {
        switch self {
        case .downloading, .unpacking: return true
        default: return false
        }
    }
}

final class QcfFaceMetrics: @unchecked Sendable {
    let ctFont: CTFont
    let cgFont: CGFont
    let ascentEm: CGFloat
    let descentEm: CGFloat
    let isColorFont: Bool

    private let rawColorFontData: Data?
    private let inColour: Bool
    private let refSize: CGFloat = 512.0
    private let refFont: CTFont
    private let lock = NSLock()
    private var charAdvances: [UInt16: CGFloat] = [:]
    private var runAdvances: [String: CGFloat] = [:]
    private var inkBoxes: [String: (height: CGFloat, centre: CGFloat)] = [:]
    private var patchedFonts: [(ink: UInt32, isDark: Bool, cgFont: CGFont)] = []

    init(cgFont: CGFont, rawColorFontData: Data? = nil, inColour: Bool = true) {
        self.cgFont = cgFont
        self.rawColorFontData = rawColorFontData
        self.inColour = inColour
        self.isColorFont = rawColorFontData != nil
        let rf = CTFontCreateWithGraphicsFont(cgFont, 512.0, nil, nil)
        self.refFont = rf
        self.ctFont = rf
        self.ascentEm = CTFontGetAscent(rf) / 512.0
        self.descentEm = CTFontGetDescent(rf) / 512.0
    }

    func font(size: CGFloat) -> CTFont {
        CTFontCreateWithGraphicsFont(cgFont, size, nil, nil)
    }

    func font(size: CGFloat, inkArgb: UInt32, isDark: Bool) -> CTFont {
        guard let rawData = rawColorFontData else {
            return CTFontCreateWithGraphicsFont(cgFont, size, nil, nil)
        }
        lock.lock()
        if let hit = patchedFonts.first(where: { $0.ink == inkArgb && $0.isDark == isDark }) {
            lock.unlock()
            return CTFontCreateWithGraphicsFont(hit.cgFont, size, nil, nil)
        }
        lock.unlock()

        let palette = TajweedColours.palette(isDark: isDark, inkArgb: inkArgb, inColour: inColour)
        let resolvedCG: CGFont
        if let patched = TajweedFontPatch.patch(fontData: rawData, colours: palette),
           let provider = CGDataProvider(data: patched as CFData),
           let made = CGFont(provider) {
            resolvedCG = made
        } else {
            resolvedCG = cgFont
        }

        lock.lock()
        patchedFonts.insert((ink: inkArgb, isDark: isDark, cgFont: resolvedCG), at: 0)
        if patchedFonts.count > 2 {
            patchedFonts.removeLast()
        }
        lock.unlock()
        return CTFontCreateWithGraphicsFont(resolvedCG, size, nil, nil)
    }

    func advance(codeUnit: UInt16) -> CGFloat {
        lock.lock()
        if let cached = charAdvances[codeUnit] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        var cu = codeUnit
        var glyph: CGGlyph = 0
        CTFontGetGlyphsForCharacters(refFont, &cu, &glyph, 1)
        var adv = CGSize.zero
        CTFontGetAdvancesForGlyphs(refFont, .horizontal, &glyph, &adv, 1)
        let em = adv.width / refSize

        lock.lock()
        charAdvances[codeUnit] = em
        lock.unlock()
        return em
    }

    func advance(glyphs: String) -> CGFloat {
        var total: CGFloat = 0
        for cu in glyphs.utf16 {
            total += advance(codeUnit: cu)
        }
        return total
    }

    func runAdvance(_ text: String, rtl: Bool = true) -> CGFloat {
        let key = (rtl ? "R:" : "L:") + text
        lock.lock()
        if let cached = runAdvances[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): refFont
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) / refSize

        lock.lock()
        runAdvances[key] = width
        lock.unlock()
        return width
    }

    func inkBox(_ text: String) -> (height: CGFloat, centre: CGFloat) {
        lock.lock()
        if let cached = inkBoxes[text] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): refFont
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
        // CoreText y points up from baseline; flip sign so centre is negative above baseline (y-down UIKit coords).
        let height = bounds.height / refSize
        let topDown = -bounds.maxY / refSize
        let bottomDown = -bounds.minY / refSize
        let result = (height: height, centre: (topDown + bottomDown) / 2.0)

        lock.lock()
        inkBoxes[text] = result
        lock.unlock()
        return result
    }
}

final class QcfFontCache: @unchecked Sendable {
    private let fontsDir: URL
    private let tajweedFontsDir: URL
    private let lock = NSLock()
    private var pageOrder: [Int] = []
    private var pageCache: [Int: QcfFaceMetrics] = [:]
    private var v4Order: [Int] = []
    private var v4Cache: [Int: QcfFaceMetrics] = [:]
    private var openingV4Cache: [Int: QcfFaceMetrics] = [:]
    private var basmalahFace: QcfFaceMetrics?
    private var bannerFace: QcfFaceMetrics?
    private var indopakFace: QcfFaceMetrics?
    private var shamarlyFace: QcfFaceMetrics?
    private var madinahFallbackFace: QcfFaceMetrics?

    init(fontsDir: URL, tajweedFontsDir: URL) {
        self.fontsDir = fontsDir
        self.tajweedFontsDir = tajweedFontsDir
    }

    var hasPageFontsInstalled: Bool {
        FileManager.default.fileExists(atPath: fontsDir.appendingPathComponent("QCF_P001.ttf").path)
    }

    var hasTajweedFontsInstalled: Bool {
        FileManager.default.fileExists(atPath: tajweedFontsDir.appendingPathComponent("QCF4_P001.ttf").path)
    }

    func pageFace(for pageNumber: Int) -> QcfFaceMetrics? {
        guard pageNumber >= 1 && pageNumber <= QcfGlyphTable.pageCount else { return nil }
        lock.lock()
        if let hit = pageCache[pageNumber] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let url = fontsDir.appendingPathComponent(String(format: "QCF_P%03d.ttf", pageNumber))
        guard let loaded = loadFontFile(url) else { return nil }

        lock.lock()
        pageCache[pageNumber] = loaded
        pageOrder.removeAll { $0 == pageNumber }
        pageOrder.append(pageNumber)
        while pageOrder.count > 16 {
            let evicted = pageOrder.removeFirst()
            pageCache.removeValue(forKey: evicted)
        }
        lock.unlock()
        return loaded
    }

    func v4PageFace(for pageNumber: Int, inColour: Bool) -> QcfFaceMetrics? {
        guard pageNumber >= 1 && pageNumber <= QcfGlyphTable.pageCount else { return nil }
        let cacheKey = pageNumber + (inColour ? 0 : 1000)
        lock.lock()
        if let hit = v4Cache[cacheKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let url = tajweedFontsDir.appendingPathComponent(String(format: "QCF4_P%03d.ttf", pageNumber))
        guard let loaded = loadColorFontFile(url, inColour: inColour) else { return nil }

        lock.lock()
        v4Cache[cacheKey] = loaded
        v4Order.removeAll { $0 == cacheKey }
        v4Order.append(cacheKey)
        while v4Order.count > 12 {
            let evicted = v4Order.removeFirst()
            v4Cache.removeValue(forKey: evicted)
        }
        lock.unlock()
        return loaded
    }

    func bundledOpeningV4Face(page: Int, inColour: Bool) -> QcfFaceMetrics? {
        guard page == 1 || page == 2 else { return nil }
        let key = page * 10 + (inColour ? 1 : 0)
        lock.lock()
        if let hit = openingV4Cache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let name = String(format: "QCF4_P%03d", page)
        guard let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf"),
              let loaded = loadColorFontFile(url, inColour: inColour) else { return nil }

        lock.lock()
        openingV4Cache[key] = loaded
        lock.unlock()
        return loaded
    }

    func basmalah() -> QcfFaceMetrics? {
        lock.lock()
        if let f = basmalahFace { lock.unlock(); return f }
        lock.unlock()
        let url = fontsDir.appendingPathComponent("QCF_BSML.ttf")
        guard let loaded = loadFontFile(url) else { return nil }
        lock.lock()
        basmalahFace = loaded
        lock.unlock()
        return loaded
    }

    func surahBanner() -> QcfFaceMetrics? {
        cachedBundled(slot: \.bannerFace, postScript: "QCF_SurahHeader_COLOR", resource: "quran_surah_header", ext: "ttf")
    }

    func indopak() -> QcfFaceMetrics? {
        cachedBundled(slot: \.indopakFace, postScript: "AlQuranIndoPakbyQuranWBW", resource: "indopak", ext: "ttf")
    }

    func shamarly() -> QcfFaceMetrics? {
        cachedBundled(slot: \.shamarlyFace, postScript: "AmiriQuran-Regular", resource: "quran_amiri_quran", ext: "ttf")
    }

    func madinahFallback() -> QcfFaceMetrics? {
        cachedBundled(slot: \.madinahFallbackFace, postScript: "DigitalKhattOldMadinaRegular", resource: "quran_digitalkhatt_v1", ext: "otf")
    }

    private func cachedBundled(
        slot: ReferenceWritableKeyPath<QcfFontCache, QcfFaceMetrics?>,
        postScript: String,
        resource: String,
        ext: String
    ) -> QcfFaceMetrics? {
        lock.lock()
        if let existing = self[keyPath: slot] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let loaded: QcfFaceMetrics?
        if let url = Bundle.main.url(forResource: resource, withExtension: ext, subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: resource, withExtension: ext) {
            loaded = loadFontFile(url)
        } else if let uiFont = UIFont(name: postScript, size: 24) {
            let cg = CTFontCopyGraphicsFont(uiFont as CTFont, nil)
            loaded = QcfFaceMetrics(cgFont: cg)
        } else {
            loaded = nil
        }

        if let loaded {
            lock.lock()
            self[keyPath: slot] = loaded
            lock.unlock()
        }
        return loaded
    }

    private func loadFontFile(_ url: URL) -> QcfFaceMetrics? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let provider = CGDataProvider(data: data as CFData),
              let cgFont = CGFont(provider) else { return nil }
        return QcfFaceMetrics(cgFont: cgFont)
    }

    private func loadColorFontFile(_ url: URL, inColour: Bool) -> QcfFaceMetrics? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let provider = CGDataProvider(data: data as CFData),
              let cgFont = CGFont(provider) else { return nil }
        return QcfFaceMetrics(cgFont: cgFont, rawColorFontData: data, inColour: inColour)
    }
}

@MainActor
@Observable
final class QuranStore {
    let assetsRoot: URL
    let databaseURL: URL
    let fontsDir: URL
    let tajweedFontsDir: URL
    let versionFileURL: URL
    let fontCache: QcfFontCache

    var assetState: QuranAssetState = .checking
    var tajweedFontsState: TajweedFontsState = .idle
    var v1FontsGeneration: Int = 0
    var tajweedFontsGeneration: Int = 0
    var surahs: [Surah] = []
    var readingPosition: ReadingPosition?
    var bookmarks: [QuranBookmark] = []
    var notes: [QuranNote] = []
    var downloadedTafsirs: Set<String> = [TafsirBook.builtInId]
    var activeTafsirDownloads: [String: Double] = [:]
    var failedTafsirDownloads: Set<String> = []

    let qcfTable: QcfGlyphTable?
    let qcfV4Table: QcfGlyphTable?
    let shamarlyBreaks: MushafLineBreaksTable

    private var database: QuranDatabase?
    private var pageCache: [String: MushafPage] = [:]
    private var pageCacheOrder: [String] = []
    private var juzSummariesCache: [MushafEdition: [JuzSummary]] = [:]
    private var bookmarkedPagesCache: [MushafEdition: Set<Int>] = [:]
    private var openingSampleCache: [Bool: PageFontAyahModel] = [:]
    private var ayahQuoteCache: [String: PageFontAyahModel] = [:]
    private var installTask: Task<Void, Never>?
    private var v1BackgroundTask: Task<Void, Never>?
    private var tajweedInstallTask: Task<Void, Never>?
    private var tafsirTasks: [String: Task<Void, Never>] = [:]
    private let userStore: UserDataStore
    private let localizer: SirajLocalizer
    var notificationLanguage: String = "en"

    init(userStore: UserDataStore, localizer: SirajLocalizer = SirajLocalizer(bundle: .main, subdirectory: "Data")) {
        self.userStore = userStore
        self.localizer = localizer
        self.notificationLanguage = userStore.loadSettings().language
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let root = appSupport.appendingPathComponent("SirajAssets", isDirectory: true)
        self.assetsRoot = root
        self.databaseURL = root.appendingPathComponent("quran_data.db")
        self.fontsDir = root.appendingPathComponent("fonts", isDirectory: true)
        self.tajweedFontsDir = root.appendingPathComponent("fonts_v4", isDirectory: true)
        self.versionFileURL = root.appendingPathComponent("asset_version.txt")
        self.fontCache = QcfFontCache(fontsDir: fontsDir, tajweedFontsDir: tajweedFontsDir)
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)

        self.readingPosition = userStore.loadReadingPosition()
        self.bookmarks = userStore.loadBookmarks()
        self.notes = userStore.loadNotes()
        self.surahs = Self.loadBundledSurahs()
        self.qcfTable = Self.loadBundledQcfTable(resource: "qcf_v1_glyphs")
        self.qcfV4Table = Self.loadBundledQcfTable(resource: "qcf_v4_glyphs")
        self.shamarlyBreaks = Self.loadBundledShamarlyBreaks()

        checkExistingAssets()
        reconcileBackgroundDownloads()
    }

    func reconcileBackgroundDownloads() {
        let fm = FileManager.default
        let staging = SirajBackgroundDownloader.shared.stagingDirectory

        if !fontCache.hasTajweedFontsInstalled && !tajweedFontsState.isWorking {
            let v4Staged = staging.appendingPathComponent("quran-page-fonts-v4.zip")
            if fm.fileExists(atPath: v4Staged.path) || SirajBackgroundDownloader.shared.hasActiveTask(id: "quran-pack/quran-page-fonts-v4.zip") {
                installTajweedFonts()
            }
        }

        if assetState == .needsDownload && !assetState.isBusy {
            let dbStaged = staging.appendingPathComponent("quran_data.db.gz")
            if fm.fileExists(atPath: dbStaged.path) || SirajBackgroundDownloader.shared.hasActiveTask(id: "quran-pack/quran_data.db.gz") {
                startInstall(includePageFonts: true)
            }
        } else if assetState.isReady && !fontCache.hasPageFontsInstalled {
            let v1Staged = staging.appendingPathComponent("quran-page-fonts.zip")
            if fm.fileExists(atPath: v1Staged.path) || SirajBackgroundDownloader.shared.hasActiveTask(id: "quran-pack/quran-page-fonts.zip") {
                ensureV1FontsInBackground()
            }
        }
    }

    var hasPageFonts: Bool {
        _ = v1FontsGeneration
        return fontCache.hasPageFontsInstalled
    }

    var hasTajweedFonts: Bool {
        _ = tajweedFontsGeneration
        return fontCache.hasTajweedFontsInstalled
    }

    func checkExistingAssets() {
        let fm = FileManager.default
        let version = (try? String(contentsOf: versionFileURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if fm.fileExists(atPath: databaseURL.path),
           version == SirajAssetURLs.assetVersion,
           let db = try? QuranDatabase(path: databaseURL.path),
           db.isValidDatabase() {
            self.database = db
            let dbSurahs = db.getAllSurahs()
            if dbSurahs.count == 114 { self.surahs = dbSurahs }
            self.downloadedTafsirs = db.getDownloadedTafsirEditions()
            self.assetState = .ready
            if !fontCache.hasPageFontsInstalled {
                ensureV1FontsInBackground()
            }
        } else {
            self.database = nil
            self.assetState = .needsDownload
        }
    }

    private func loc(_ key: String) -> String {
        localizer.string(key, lang: notificationLanguage)
    }

    private func loc(_ key: String, _ args: Any...) -> String {
        localizer.formatArray(key, lang: notificationLanguage, args: args)
    }

    func ensureV1FontsInBackground() {
        guard !fontCache.hasPageFontsInstalled, v1BackgroundTask == nil else { return }
        let workId = "quran_v1_fonts"
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: workId) { [weak self] in
            self?.cancelV1FontsInstall()
        }
        v1BackgroundTask = Task { [weak self] in
            guard let self else { return }
            defer { self.v1BackgroundTask = nil }
            let fm = FileManager.default
            let title = self.loc("mushaf_name_madinah_v1")
            do {
                let stagedZip = SirajBackgroundDownloader.shared.stagingDirectory.appendingPathComponent("quran-page-fonts.zip")
                let downloadedZip: URL
                let existingSize = (try? fm.attributesOfItem(atPath: stagedZip.path)[.size] as? NSNumber)?.int64Value ?? 0
                if existingSize > 1_000_000 && !SirajBackgroundDownloader.shared.hasActiveTask(id: "quran-pack/quran-page-fonts.zip") {
                    downloadedZip = stagedZip
                } else {
                    let url = SirajAssetURLs.release("quran-page-fonts.zip").absoluteString
                    downloadedZip = try await SirajBackgroundDownloader.shared.download(
                        id: "quran-pack/quran-page-fonts.zip",
                        groupId: "quran-pack",
                        urls: [url],
                        destination: stagedZip,
                        minBytes: 1_000_000
                    ) { [weak self] received, expected in
                        let total = expected > 0 ? expected : Int64(57_100_000)
                        let pct = Int((min(1.0, Double(received) / Double(total)) * 100).rounded())
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            SirajBackgroundWorkNotifier.shared.postProgress(
                                workId: workId,
                                title: title,
                                body: self.loc("media_downloading_percent", "\(pct)%"),
                                percent: pct,
                                stageKey: "dl_v1",
                                route: "quran"
                            )
                        }
                    }
                }
                defer { try? fm.removeItem(at: downloadedZip) }
                try Task.checkCancellation()
                SirajBackgroundWorkNotifier.shared.postProgress(
                    workId: workId,
                    title: title,
                    body: self.loc("mushaf_fonts_installing"),
                    percent: nil,
                    stageKey: "unpack_v1",
                    route: "quran",
                    force: true
                )
                let staged = self.assetsRoot.appendingPathComponent("fonts.bg.staged", isDirectory: true)
                try? fm.removeItem(at: staged)
                try await SirajBackgroundTask.run(name: "UnpackV1Fonts") {
                    try await Task.detached(priority: .utility) {
                        try QuranArchiveUnpacker.unzipDirectory(source: downloadedZip, destination: staged, flattenBasename: true)
                    }.value
                }
                try Task.checkCancellation()
                guard fm.fileExists(atPath: staged.appendingPathComponent("QCF_P001.ttf").path) else {
                    try? fm.removeItem(at: staged)
                    SirajBackgroundWorkNotifier.shared.clear(workId: workId)
                    return
                }
                if fm.fileExists(atPath: self.fontsDir.path) {
                    try fm.removeItem(at: self.fontsDir)
                }
                try fm.moveItem(at: staged, to: self.fontsDir)
                self.ayahQuoteCache.removeAll()
                MushafLayoutCache.shared.clear()
                self.v1FontsGeneration += 1
                SirajBackgroundWorkNotifier.shared.postCompleted(
                    workId: workId,
                    title: title,
                    body: self.loc("ply_downloaded_sub"),
                    route: "quran"
                )
            } catch {
                SirajBackgroundWorkNotifier.shared.clear(workId: workId)
            }
        }
    }

    func cancelV1FontsInstall() {
        v1BackgroundTask?.cancel()
        v1BackgroundTask = nil
        SirajBackgroundDownloader.shared.cancel(id: "quran-pack/quran-page-fonts.zip")
        SirajBackgroundWorkNotifier.shared.clear(workId: "quran_v1_fonts")
    }

    func startInstall(includePageFonts: Bool = true) {
        guard !assetState.isBusy else { return }
        SirajBackgroundWorkNotifier.shared.ensurePermissionIfNeeded()
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: "quran_pack") { [weak self] in
            self?.cancelInstall()
        }
        installTask?.cancel()
        installTask = Task { [weak self] in
            guard let self else { return }
            await self.runInstallPipeline(includePageFonts: includePageFonts)
        }
    }

    func cancelInstall() {
        installTask?.cancel()
        installTask = nil
        SirajBackgroundDownloader.shared.cancelGroup("quran-pack")
        SirajBackgroundWorkNotifier.shared.clear(workId: "quran_pack")
        checkExistingAssets()
    }

    func installTajweedFonts() {
        guard !tajweedFontsState.isWorking else { return }
        if fontCache.hasTajweedFontsInstalled {
            tajweedFontsState = .ready
            tajweedFontsGeneration += 1
            return
        }
        SirajBackgroundWorkNotifier.shared.ensurePermissionIfNeeded()
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: "tajweed_fonts") { [weak self] in
            self?.cancelTajweedInstall()
        }
        tajweedInstallTask?.cancel()
        tajweedInstallTask = Task { [weak self] in
            guard let self else { return }
            await self.runTajweedInstallPipeline()
        }
    }

    func cancelTajweedInstall() {
        tajweedInstallTask?.cancel()
        tajweedInstallTask = nil
        SirajBackgroundDownloader.shared.cancel(id: "quran-pack/quran-page-fonts-v4.zip")
        SirajBackgroundWorkNotifier.shared.clear(workId: "tajweed_fonts")
        tajweedFontsState = fontCache.hasTajweedFontsInstalled ? .ready : .idle
    }

    private func runTajweedInstallPipeline() async {
        let fm = FileManager.default
        let approxBytes: Int64 = 68_640_000
        let workId = "tajweed_fonts"
        let title = loc("mushaf_fonts_title")
        tajweedFontsState = .downloading(progress: 0)
        SirajBackgroundWorkNotifier.shared.postProgress(
            workId: workId,
            title: title,
            body: loc("mushaf_fonts_downloading", "0%"),
            percent: 0,
            stageKey: "dl_v4",
            route: "quran",
            force: true
        )

        do {
            try? fm.createDirectory(at: assetsRoot, withIntermediateDirectories: true)
            let stagedZip = SirajBackgroundDownloader.shared.stagingDirectory.appendingPathComponent("quran-page-fonts-v4.zip")
            let existingSize = (try? fm.attributesOfItem(atPath: stagedZip.path)[.size] as? NSNumber)?.int64Value ?? 0
            let downloadedZip: URL
            if existingSize > 1_000_000 && !SirajBackgroundDownloader.shared.hasActiveTask(id: "quran-pack/quran-page-fonts-v4.zip") {
                downloadedZip = stagedZip
            } else {
                let url = SirajAssetURLs.release("quran-page-fonts-v4.zip").absoluteString
                downloadedZip = try await SirajBackgroundDownloader.shared.download(
                    id: "quran-pack/quran-page-fonts-v4.zip",
                    groupId: "quran-pack",
                    urls: [url],
                    destination: stagedZip,
                    minBytes: 1_000_000
                ) { [weak self] received, expected in
                    let total = expected > 0 ? expected : approxBytes
                    let frac = total > 0 ? min(1.0, Double(received) / Double(total)) : 0
                    Task { @MainActor in
                        guard let self else { return }
                        let pct = Int((frac * 100).rounded())
                        SirajBackgroundWorkNotifier.shared.postProgress(
                            workId: workId,
                            title: title,
                            body: self.loc("mushaf_fonts_downloading", "\(pct)%"),
                            percent: pct,
                            stageKey: "dl_v4",
                            route: "quran"
                        )
                        if case .downloading(let prev) = self.tajweedFontsState, abs(frac - prev) < 0.01, frac < 0.99 {
                            return
                        }
                        self.tajweedFontsState = .downloading(progress: frac)
                    }
                }
            }
            defer { try? fm.removeItem(at: downloadedZip) }

            try Task.checkCancellation()
            tajweedFontsState = .installing
            SirajBackgroundWorkNotifier.shared.postProgress(
                workId: workId,
                title: title,
                body: loc("mushaf_fonts_installing"),
                percent: nil,
                stageKey: "unpack_v4",
                route: "quran",
                force: true
            )
            let staged = assetsRoot.appendingPathComponent("fonts_v4.staged", isDirectory: true)
            try? fm.removeItem(at: staged)
            try await SirajBackgroundTask.run(name: "UnpackTajweedFonts") {
                try await Task.detached(priority: .userInitiated) {
                    try QuranArchiveUnpacker.unzipDirectory(source: downloadedZip, destination: staged, flattenBasename: true)
                }.value
            }

            try Task.checkCancellation()
            guard fm.fileExists(atPath: staged.appendingPathComponent("QCF4_P001.ttf").path) else {
                try? fm.removeItem(at: staged)
                throw QuranArchiveError.invalidZipFormat
            }
            if fm.fileExists(atPath: tajweedFontsDir.path) {
                try fm.removeItem(at: tajweedFontsDir)
            }
            try fm.moveItem(at: staged, to: tajweedFontsDir)
            ayahQuoteCache.removeAll()
            pageCache.removeAll()
            pageCacheOrder.removeAll()
            MushafLayoutCache.shared.clear()
            tajweedFontsState = .ready
            tajweedFontsGeneration += 1
            SirajBackgroundWorkNotifier.shared.postCompleted(
                workId: workId,
                title: title,
                body: loc("ply_downloaded_sub"),
                route: "quran"
            )
        } catch is CancellationError {
            SirajBackgroundWorkNotifier.shared.clear(workId: workId)
            tajweedFontsState = fontCache.hasTajweedFontsInstalled ? .ready : .idle
        } catch {
            SirajBackgroundWorkNotifier.shared.postFailed(
                workId: workId,
                title: title,
                body: loc("mushaf_fonts_failed"),
                route: "quran"
            )
            tajweedFontsState = .failed
        }
    }

    func opening1441Sample(inColour: Bool) -> PageFontAyahModel? {
        if let cached = openingSampleCache[inColour] { return cached }
        guard let table = qcfV4Table,
              let entry = table.entry(forPage: 1),
              let face = fontCache.bundledOpeningV4Face(page: 1, inColour: inColour),
              let firstAyahSlots = QcfGlyphTable.openingV4AyahSlots.first?.first,
              entry.slotCounts.count >= firstAyahSlots else { return nil }

        var glyphIdx = 0
        var words: [PageFontAyahWord] = []
        words.reserveCapacity(firstAyahSlots)
        for i in 0..<firstAyahSlots {
            let count = Int(entry.slotCounts[i])
            var glyphs = ""
            for s in 0..<count {
                glyphs += QcfGlyphTable.v4Glyph(slot: glyphIdx + s)
            }
            glyphIdx += count
            words.append(PageFontAyahWord(face: face, glyphs: glyphs, emWidth: face.advance(glyphs: glyphs)))
        }
        let sample = PageFontAyahModel(words: words, spokenText: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
        openingSampleCache[inColour] = sample
        return sample
    }

    func pageFontAyah(surah: Int, ayah: Int, edition: MushafEdition) async -> PageFontAyahModel? {
        guard edition.usesPageFonts, surah > 0, ayah > 0 else { return nil }
        let isV4 = edition.usesTajweedFonts
        if isV4 && !hasTajweedFonts { return nil }
        if !isV4 && !hasPageFonts { return nil }

        let key = "\(edition.rawValue):\(surah):\(ayah)"
        if let cached = ayahQuoteCache[key] { return cached }

        let table = isV4 ? qcfV4Table : qcfTable
        guard let table else { return nil }
        let firstPage = pageForAyah(surah: surah, ayah: ayah, edition: edition)
        var words: [PageFontAyahWord] = []
        var spoken: [String] = []

        for pageNum in firstPage...min(firstPage + 2, QcfGlyphTable.pageCount) {
            guard let page = await loadMushafPageAsync(pageNumber: pageNum, edition: edition),
                  let entry = table.entry(forPage: pageNum) else { return nil }
            let face: QcfFaceMetrics? = isV4
                ? fontCache.v4PageFace(for: pageNum, inColour: edition.isTajweed)
                : fontCache.pageFace(for: pageNum)
            guard let face else { return nil }

            let sortedLines = page.lines.filter { $0.lineType != .empty }.sorted { $0.lineNumber < $1.lineNumber }
            let allWords = sortedLines.flatMap(\.words)
            guard allWords.count == entry.slotCounts.count,
                  QcfGlyphTable.verifyFingerprint(words: allWords, expected: entry.fingerprint) else {
                return nil
            }

            var wordIndex = 0
            var slot = 0
            var lastIsThisAyah = false
            var lastIsEnd = false
            var runningSurah = QuranTables.surahForPage(pageNum, edition: edition)

            for line in sortedLines {
                if let ls = line.surahNumber {
                    runningSurah = ls
                }
                for w in line.words {
                    let count = Int(entry.slotCounts[wordIndex])
                    wordIndex += 1
                    var glyphs = ""
                    for s in 0..<count {
                        glyphs += isV4 ? QcfGlyphTable.v4Glyph(slot: slot + s) : QcfGlyphTable.v1Glyph(slot: slot + s)
                    }
                    slot += count

                    if let ws = w.surahNumber {
                        runningSurah = ws
                    }
                    let wordSurah = w.surahNumber ?? line.surahNumber ?? runningSurah
                    let inAyah = w.ayahNumber == ayah && wordSurah == surah
                    if inAyah {
                        words.append(PageFontAyahWord(face: face, glyphs: glyphs, emWidth: face.advance(glyphs: glyphs)))
                        if !w.isMarker { spoken.append(w.text) }
                    }
                    lastIsThisAyah = inAyah
                    lastIsEnd = w.isMarker
                }
            }
            if !lastIsThisAyah || lastIsEnd { break }
        }

        guard !words.isEmpty else { return nil }
        let model = PageFontAyahModel(words: words, spokenText: spoken.joined(separator: " "))
        if ayahQuoteCache.count >= 48 { ayahQuoteCache.removeAll() }
        ayahQuoteCache[key] = model
        return model
    }

    private func runInstallPipeline(includePageFonts: Bool) async {
        let fm = FileManager.default
        let workId = "quran_pack"
        let title = loc("setup_title")
        try? fm.createDirectory(at: assetsRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: fontsDir, withIntermediateDirectories: true)

        SirajBackgroundWorkNotifier.shared.postProgress(
            workId: workId,
            title: title,
            body: loc("setup_background_progress", "0%"),
            percent: 0,
            stageKey: "init",
            route: "quran",
            force: true
        )

        do {
            // 1. Download & unpack quran_data.db.gz if missing or outdated
            let needsDB: Bool = {
                guard fm.fileExists(atPath: databaseURL.path),
                      let ver = try? String(contentsOf: versionFileURL, encoding: .utf8),
                      ver.trimmingCharacters(in: .whitespacesAndNewlines) == SirajAssetURLs.assetVersion,
                      let db = try? QuranDatabase(path: databaseURL.path) else { return true }
                return !db.isValidDatabase()
            }()

            if needsDB {
                assetState = .downloading(stage: .database, progress: 0, receivedBytes: 0, totalBytes: 42_200_000)
                let downloadedGz = try await downloadReleaseFile("quran_data.db.gz", stage: .database, fallbackBytes: 42_200_000)
                defer { try? fm.removeItem(at: downloadedGz) }

                try Task.checkCancellation()
                assetState = .unpacking(stage: .database, progress: 0)
                SirajBackgroundWorkNotifier.shared.postProgress(
                    workId: workId,
                    title: title,
                    body: loc("mushaf_fonts_installing"),
                    percent: 0,
                    stageKey: "unpack_db",
                    route: "quran",
                    force: true
                )
                let stagedDB = assetsRoot.appendingPathComponent("quran_data.db.staged")
                try await SirajBackgroundTask.run(name: "UnpackQuranDatabase") {
                    try await Task.detached(priority: .userInitiated) {
                        try QuranArchiveUnpacker.gunzipFile(source: downloadedGz, destination: stagedDB) { fraction in
                            let pct = Int((min(1.0, max(0, fraction)) * 100).rounded())
                            Task { @MainActor in
                                self.assetState = .unpacking(stage: .database, progress: fraction)
                                SirajBackgroundWorkNotifier.shared.postProgress(
                                    workId: workId,
                                    title: title,
                                    body: "\(self.loc("mushaf_fonts_installing")) \(pct)%",
                                    percent: pct,
                                    stageKey: "unpack_db",
                                    route: "quran"
                                )
                            }
                        }
                    }.value
                }

                try Task.checkCancellation()
                let probe = try QuranDatabase(path: stagedDB.path)
                guard probe.isValidDatabase() else {
                    try? fm.removeItem(at: stagedDB)
                    throw QuranArchiveError.invalidZipFormat
                }
                if fm.fileExists(atPath: databaseURL.path) {
                    try fm.removeItem(at: databaseURL)
                }
                try fm.moveItem(at: stagedDB, to: databaseURL)
            }

            // 2. Download & unpack 604 QCF Madinah page fonts if requested and missing
            if includePageFonts && !fontCache.hasPageFontsInstalled {
                assetState = .downloading(stage: .fonts, progress: 0, receivedBytes: 0, totalBytes: 57_100_000)
                let downloadedZip = try await downloadReleaseFile("quran-page-fonts.zip", stage: .fonts, fallbackBytes: 57_100_000)
                defer { try? fm.removeItem(at: downloadedZip) }

                try Task.checkCancellation()
                assetState = .unpacking(stage: .fonts, progress: 0)
                SirajBackgroundWorkNotifier.shared.postProgress(
                    workId: workId,
                    title: loc("mushaf_name_madinah_v1"),
                    body: loc("mushaf_fonts_installing"),
                    percent: 0,
                    stageKey: "unpack_fonts",
                    route: "quran",
                    force: true
                )
                let stagedFonts = assetsRoot.appendingPathComponent("fonts.staged", isDirectory: true)
                try? fm.removeItem(at: stagedFonts)
                try await SirajBackgroundTask.run(name: "UnpackQuranFonts") {
                    try await Task.detached(priority: .userInitiated) {
                        try QuranArchiveUnpacker.unzipDirectory(source: downloadedZip, destination: stagedFonts, flattenBasename: true) { fraction in
                            let pct = Int((min(1.0, max(0, fraction)) * 100).rounded())
                            Task { @MainActor in
                                self.assetState = .unpacking(stage: .fonts, progress: fraction)
                                SirajBackgroundWorkNotifier.shared.postProgress(
                                    workId: workId,
                                    title: self.loc("mushaf_name_madinah_v1"),
                                    body: "\(self.loc("mushaf_fonts_installing")) \(pct)%",
                                    percent: pct,
                                    stageKey: "unpack_fonts",
                                    route: "quran"
                                )
                            }
                        }
                    }.value
                }

                try Task.checkCancellation()
                if fm.fileExists(atPath: fontsDir.path) {
                    try fm.removeItem(at: fontsDir)
                }
                try fm.moveItem(at: stagedFonts, to: fontsDir)
                self.v1FontsGeneration += 1
            }

            try SirajAssetURLs.assetVersion.write(to: versionFileURL, atomically: true, encoding: .utf8)

            let db = try QuranDatabase(path: databaseURL.path)
            self.database = db
            let dbSurahs = db.getAllSurahs()
            if dbSurahs.count == 114 { self.surahs = dbSurahs }
            self.downloadedTafsirs = db.getDownloadedTafsirEditions()
            self.pageCache.removeAll()
            self.pageCacheOrder.removeAll()
            self.juzSummariesCache.removeAll()
            self.bookmarkedPagesCache.removeAll()
            MushafLayoutCache.shared.clear()
            self.assetState = .ready
            SirajBackgroundWorkNotifier.shared.postCompleted(
                workId: workId,
                title: loc("nav_quran"),
                body: loc("ply_downloaded_sub"),
                route: "quran"
            )
        } catch is CancellationError {
            SirajBackgroundWorkNotifier.shared.clear(workId: workId)
            checkExistingAssets()
        } catch {
            SirajBackgroundWorkNotifier.shared.postFailed(
                workId: workId,
                title: title,
                body: loc("setup_background_failed"),
                route: "quran"
            )
            self.assetState = .failed(error.localizedDescription)
        }
    }

    private func downloadReleaseFile(_ name: String, stage: QuranAssetStage, fallbackBytes: Int64) async throws -> URL {
        let fm = FileManager.default
        let downloadId = "quran-pack/\(name)"
        let staged = SirajBackgroundDownloader.shared.stagingDirectory.appendingPathComponent(name)
        let existingSize = (try? fm.attributesOfItem(atPath: staged.path)[.size] as? NSNumber)?.int64Value ?? 0
        if existingSize > 1_000_000 && !SirajBackgroundDownloader.shared.hasActiveTask(id: downloadId) {
            return staged
        }
        let url = SirajAssetURLs.release(name).absoluteString
        let stageTitle = stage == .database ? loc("setup_title") : loc("mushaf_name_madinah_v1")
        let stageKey = stage == .database ? "dl_db" : "dl_fonts"
        return try await SirajBackgroundDownloader.shared.download(
            id: downloadId,
            groupId: "quran-pack",
            urls: [url],
            destination: staged,
            minBytes: 1_000_000
        ) { [weak self] received, expected in
            let total = expected > 0 ? expected : fallbackBytes
            let frac = total > 0 ? min(1.0, Double(received) / Double(total)) : 0
            Task { @MainActor in
                guard let self else { return }
                let pct = Int((frac * 100).rounded())
                SirajBackgroundWorkNotifier.shared.postProgress(
                    workId: "quran_pack",
                    title: stageTitle,
                    body: self.loc("setup_background_progress", "\(pct)%"),
                    percent: pct,
                    stageKey: stageKey,
                    route: "quran"
                )
                if case .downloading(let prevStage, let prevFrac, _, _) = self.assetState,
                   prevStage == stage, abs(frac - prevFrac) < 0.01, frac < 0.99 {
                    return
                }
                self.assetState = .downloading(stage: stage, progress: frac, receivedBytes: received, totalBytes: total)
            }
        }
    }

    // MARK: - Queries

    func cachedMushafPage(pageNumber: Int, edition: MushafEdition) -> MushafPage? {
        pageCache["\(edition.scriptType)-\(pageNumber)"]
    }

    func mushafPage(pageNumber: Int, edition: MushafEdition) -> MushafPage? {
        let key = "\(edition.scriptType)-\(pageNumber)"
        if let cached = pageCache[key] { return cached }
        guard let database else { return nil }
        let loaded = database.getMushafPage(pageNumber: pageNumber, edition: edition, shamarlyBreaks: shamarlyBreaks)
        pageCache[key] = loaded
        pageCacheOrder.removeAll { $0 == key }
        pageCacheOrder.append(key)
        while pageCacheOrder.count > 24 {
            let evicted = pageCacheOrder.removeFirst()
            pageCache.removeValue(forKey: evicted)
        }
        return loaded
    }

    func loadMushafPageAsync(pageNumber: Int, edition: MushafEdition) async -> MushafPage? {
        let key = "\(edition.scriptType)-\(pageNumber)"
        if let cached = pageCache[key] { return cached }
        guard let db = database else { return nil }
        let breaks = shamarlyBreaks
        let loaded = await Task.detached(priority: .userInitiated) {
            db.getMushafPage(pageNumber: pageNumber, edition: edition, shamarlyBreaks: breaks)
        }.value
        pageCache[key] = loaded
        pageCacheOrder.removeAll { $0 == key }
        pageCacheOrder.append(key)
        while pageCacheOrder.count > 24 {
            let evicted = pageCacheOrder.removeFirst()
            pageCache.removeValue(forKey: evicted)
        }
        return loaded
    }

    func ayahsForSurah(_ surahNumber: Int, edition: MushafEdition, translationEdition: String? = nil) async -> [Ayah] {
        guard let db = database else { return [] }
        return await Task.detached(priority: .userInitiated) {
            db.getAyahsForSurah(surahNumber, edition: edition, translationEdition: translationEdition)
        }.value
    }

    func ayah(surah: Int, ayah: Int, edition: MushafEdition) async -> Ayah? {
        guard let db = database else { return nil }
        return await Task.detached(priority: .userInitiated) {
            db.getAyah(surah: surah, ayah: ayah, edition: edition)
        }.value
    }

    func ayahByGlobalNumber(_ globalNumber: Int, edition: MushafEdition) async -> Ayah? {
        guard let db = database else { return nil }
        return await Task.detached(priority: .userInitiated) {
            db.getAyahByGlobalNumber(globalNumber, edition: edition)
        }.value
    }

    func pageForAyah(surah: Int, ayah: Int, edition: MushafEdition) -> Int {
        database?.getPageForAyah(surah: surah, ayah: ayah, edition: edition) ?? QuranTables.pageForSurah(surah, edition: edition)
    }

    func cachedJuzSummaries(for edition: MushafEdition) -> [JuzSummary] {
        juzSummariesCache[edition] ?? []
    }

    func loadJuzSummariesAsync(for edition: MushafEdition) async -> [JuzSummary] {
        if let cached = juzSummariesCache[edition] { return cached }
        guard let db = database else { return [] }
        let built = await Task.detached(priority: .userInitiated) {
            db.getJuzSummaries(edition: edition)
        }.value
        if !built.isEmpty { juzSummariesCache[edition] = built }
        return built
    }

    func juzSummaries(for edition: MushafEdition) -> [JuzSummary] {
        if let cached = juzSummariesCache[edition] { return cached }
        guard let database else { return [] }
        let built = database.getJuzSummaries(edition: edition)
        if !built.isEmpty { juzSummariesCache[edition] = built }
        return built
    }

    func searchAyahs(_ query: String, limit: Int = 50) async -> [Ayah] {
        guard let db = database else { return [] }
        return await Task.detached(priority: .userInitiated) {
            db.searchAyahsNormalized(rawQuery: query, limit: limit)
        }.value
    }

    func ayahStartPages(for edition: MushafEdition) async -> [Int: Int] {
        guard let db = database, edition.hasOwnPagination else { return [:] }
        return await Task.detached(priority: .utility) {
            db.getAyahStartPages(edition: edition)
        }.value
    }

    // MARK: - Tafsir & Translations

    func tafsirText(globalAyah: Int, edition: String) async -> String? {
        guard let db = database else { return nil }
        return await Task.detached(priority: .userInitiated) {
            db.getTafsir(globalAyahNumber: globalAyah, edition: edition)
        }.value
    }

    func startTafsirDownload(book: TafsirBook, onFinished: (@MainActor () -> Void)? = nil) {
        let edition = book.id
        guard activeTafsirDownloads[edition] == nil else { return }
        let workId = "tafsir.\(edition)"
        SirajBackgroundWorkNotifier.shared.ensurePermissionIfNeeded()
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: workId) { [weak self] in
            self?.cancelTafsirDownload(edition: edition)
        }
        failedTafsirDownloads.remove(edition)
        activeTafsirDownloads[edition] = 0.02
        SirajBackgroundWorkNotifier.shared.postProgress(
            workId: workId,
            title: book.title,
            body: loc("tfs_state_downloading"),
            percent: 2,
            stageKey: "dl_tafsir",
            route: "quran_settings",
            force: true
        )
        tafsirTasks[edition]?.cancel()
        tafsirTasks[edition] = Task { [weak self] in
            guard let self else { return }
            defer { self.tafsirTasks.removeValue(forKey: edition) }
            do {
                try await self.downloadTafsir(edition: edition) { p in
                    self.activeTafsirDownloads[edition] = p
                    let pct = Int((min(1.0, max(0, p)) * 100).rounded())
                    SirajBackgroundWorkNotifier.shared.postProgress(
                        workId: workId,
                        title: book.title,
                        body: self.loc("media_downloading_percent", "\(pct)%"),
                        percent: pct,
                        stageKey: "dl_tafsir",
                        route: "quran_settings"
                    )
                }
                self.activeTafsirDownloads.removeValue(forKey: edition)
                SirajBackgroundWorkNotifier.shared.postCompleted(
                    workId: workId,
                    title: book.title,
                    body: self.loc("ply_downloaded_sub"),
                    route: "quran_settings"
                )
                onFinished?()
            } catch is CancellationError {
                self.activeTafsirDownloads.removeValue(forKey: edition)
                SirajBackgroundWorkNotifier.shared.clear(workId: workId)
            } catch {
                self.activeTafsirDownloads.removeValue(forKey: edition)
                self.failedTafsirDownloads.insert(edition)
                SirajBackgroundWorkNotifier.shared.postFailed(
                    workId: workId,
                    title: book.title,
                    body: self.loc("setup_failed_body"),
                    route: "quran_settings"
                )
            }
        }
    }

    func cancelTafsirDownload(edition: String) {
        tafsirTasks[edition]?.cancel()
        tafsirTasks.removeValue(forKey: edition)
        activeTafsirDownloads.removeValue(forKey: edition)
        SirajBackgroundDownloader.shared.cancel(id: "tafsir/\(edition)")
        SirajBackgroundWorkNotifier.shared.clear(workId: "tafsir.\(edition)")
    }

    func downloadTafsir(edition: String, onProgress: @escaping @MainActor (Double) -> Void) async throws {
        if edition == TafsirBook.builtInId {
            onProgress(1.0)
            return
        }
        guard let db = database else {
            throw QuranDatabaseError.openFailed("Quran database not installed")
        }
        onProgress(0.05)
        let urls = TafsirBook.mirrorURLs(for: edition).map(\.absoluteString)
        let staged = SirajBackgroundDownloader.shared.stagingDirectory.appendingPathComponent("tafsir_\(edition).dat")
        let downloadedFile = try await SirajBackgroundDownloader.shared.download(
            id: "tafsir/\(edition)",
            groupId: "tafsir",
            urls: urls,
            destination: staged,
            minBytes: 500
        ) { received, expected in
            let frac = expected > 0 ? min(0.55, 0.05 + Double(received) / Double(expected) * 0.50) : 0.25
            Task { @MainActor in
                onProgress(frac)
            }
        }
        defer { try? FileManager.default.removeItem(at: downloadedFile) }

        let data = try Data(contentsOf: downloadedFile)
        let payload: Data
        if data.count >= 2 && data[0] == 0x1F && data[1] == 0x8B {
            payload = try QuranArchiveUnpacker.gunzipData(data)
        } else {
            payload = data
        }
        onProgress(0.62)
        let entries = try await SirajBackgroundTask.run(name: "InstallTafsir") {
            let parsed = await Task.detached(priority: .userInitiated) {
                TafsirPayloadParser.parse(data: payload)
            }.value
            guard !parsed.isEmpty else {
                throw NSError(domain: "SirajTafsir", code: -2, userInfo: [NSLocalizedDescriptionKey: "Tafsir file was empty"])
            }
            await MainActor.run { onProgress(0.85) }
            try await Task.detached(priority: .userInitiated) {
                try db.replaceEdition(edition: edition, entries: parsed)
            }.value
            return parsed
        }
        if !entries.isEmpty {
            downloadedTafsirs.insert(edition)
        }
        onProgress(1.0)
    }

    func deleteTafsir(edition: String) async {
        guard edition != TafsirBook.builtInId, let db = database else { return }
        try? await Task.detached(priority: .userInitiated) {
            try db.deleteTafsirEdition(edition)
        }.value
        downloadedTafsirs.remove(edition)
    }

    // MARK: - Reading Position, Bookmarks, Notes

    func saveReadingPosition(surah: Int, ayah: Int, page: Int, edition: MushafEdition) {
        let pos = ReadingPosition(
            surahNumber: surah,
            ayahNumber: ayah,
            page: page,
            juz: QuranTables.juzForPage(page, edition: edition),
            pageCount: edition.totalPages,
            edition: edition.rawValue
        )
        readingPosition = pos
        userStore.saveReadingPosition(pos)
    }

    func isBookmarked(surah: Int, ayah: Int) -> Bool {
        bookmarks.contains { $0.surahNumber == surah && $0.ayahNumber == ayah }
    }

    func isPageBookmarked(_ pageNumber: Int, edition: MushafEdition) -> Bool {
        if let cached = bookmarkedPagesCache[edition] {
            return cached.contains(pageNumber)
        }
        var pages = Set<Int>()
        for bm in bookmarks {
            if let explicit = bm.pageNumber, !edition.hasOwnPagination {
                pages.insert(explicit)
            } else {
                pages.insert(pageForAyah(surah: bm.surahNumber, ayah: bm.ayahNumber, edition: edition))
            }
        }
        bookmarkedPagesCache[edition] = pages
        return pages.contains(pageNumber)
    }

    @discardableResult
    func toggleBookmark(surah: Int, ayah: Int, surahName: String, pageNumber: Int? = nil, name: String? = nil) -> Bool {
        bookmarkedPagesCache.removeAll()
        if let idx = bookmarks.firstIndex(where: { $0.surahNumber == surah && $0.ayahNumber == ayah }) {
            bookmarks.remove(at: idx)
            userStore.saveBookmarks(bookmarks)
            return false
        }
        let item = QuranBookmark(
            surahNumber: surah,
            ayahNumber: ayah,
            surahName: surahName,
            pageNumber: pageNumber,
            name: name
        )
        bookmarks.insert(item, at: 0)
        userStore.saveBookmarks(bookmarks)
        return true
    }

    func removeBookmark(_ bookmark: QuranBookmark) {
        bookmarkedPagesCache.removeAll()
        bookmarks.removeAll { $0.id == bookmark.id }
        userStore.saveBookmarks(bookmarks)
    }

    func notesForAyah(surah: Int, ayah: Int) -> [QuranNote] {
        notes.filter { $0.surahNumber == surah && $0.ayahNumber == ayah }
    }

    func addNote(surah: Int, ayah: Int, content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let note = QuranNote(surahNumber: surah, ayahNumber: ayah, content: trimmed)
        notes.insert(note, at: 0)
        userStore.saveNotes(notes)
    }

    func updateNote(_ note: QuranNote, content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[idx].content = trimmed
        notes[idx].timestamp = Date().timeIntervalSince1970
        userStore.saveNotes(notes)
    }

    func deleteNote(_ note: QuranNote) {
        notes.removeAll { $0.id == note.id }
        userStore.saveNotes(notes)
    }

    // MARK: - Bundled Data Loaders

    private static func loadBundledSurahs() -> [Surah] {
        guard let url = Bundle.main.url(forResource: "surahs", withExtension: "json", subdirectory: "Data")
            ?? Bundle.main.url(forResource: "surahs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Surah].self, from: data) else { return [] }
        return decoded
    }

    private static func loadBundledQcfTable(resource: String) -> QcfGlyphTable? {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "txt", subdirectory: "Data")
            ?? Bundle.main.url(forResource: resource, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return QcfGlyphTable.parse(text)
    }

    private static func loadBundledShamarlyBreaks() -> MushafLineBreaksTable {
        guard let url = Bundle.main.url(forResource: "shamarly_line_breaks", withExtension: "txt", subdirectory: "Data")
            ?? Bundle.main.url(forResource: "shamarly_line_breaks", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return .empty }
        return MushafLineBreaksTable.parse(text)
    }
}

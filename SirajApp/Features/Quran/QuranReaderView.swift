import SwiftUI
import SirajCore

struct QuranReaderView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let appState: AppState
    let quranStore: QuranStore
    let initialDestination: ReaderDestination

    @State private var currentPage: Int
    @State private var currentSurahNumber: Int
    @State private var selectedAyahNumber: Int?
    @State private var isImmersive = false
    @State private var activeNavigatorTab: QuranNavigatorTab?
    @State private var jumpToken = UUID()
    @State private var showSettingsSheet = false
    @State private var showAudioOptions = false
    @State private var showReciterPicker = false
    @State private var showTajweedKey = false
    @State private var ayahForActions: Ayah?
    @State private var ayahForTafsir: Ayah?
    @State private var ayahForNote: Ayah?
    @State private var noteDraft = ""
    @State private var surahAyahs: [Ayah] = []
    @State private var bookmarkBounce: CGFloat = 1.0
    @State private var toastMessage: String?
    @State private var turnController = MushafTurnController()
    @State private var autoScroll = PageAutoScrollController()
    @State private var isLandscapeDoubleActive = false

    init(appState: AppState, quranStore: QuranStore, initialDestination: ReaderDestination) {
        self.appState = appState
        self.quranStore = quranStore
        self.initialDestination = initialDestination
        let ed = MushafEdition.resolve(appState.settings.mushafEdition)
        let clampedPage = min(ed.totalPages, max(1, initialDestination.page))
        _currentPage = State(initialValue: clampedPage)
        _currentSurahNumber = State(initialValue: initialDestination.surahNumber ?? QuranTables.surahForPage(clampedPage, edition: ed))
        _selectedAyahNumber = State(initialValue: initialDestination.ayahNumber)
    }

    private var edition: MushafEdition {
        MushafEdition.resolve(appState.settings.mushafEdition)
    }

    private var isPageView: Bool {
        appState.settings.isQuranPageView
    }

    private var isReaderDark: Bool {
        switch appState.settings.quranTheme {
        case "Light": return false
        case "Dark": return true
        default: return theme.isDark
        }
    }

    private var isMushafBlack: Bool {
        isReaderDark && (appState.settings.quranDarkStyle.lowercased() == "black" || appState.settings.isAmoled)
    }

    private var resolvedPaper: (paper: Color, ink: Color) {
        let pair = MushafColors.resolvePrinted(
            isDark: isReaderDark,
            isBlackMode: isMushafBlack,
            paperColor: appState.settings.quranPaperColor,
            darkStyle: appState.settings.quranDarkStyle
        )
        return (pair.paper.color, pair.ink.color)
    }

    private var accentColor: Color {
        theme.primary
    }

    private var currentSurah: Surah? {
        let sNum = isPageView ? QuranTables.surahForPage(currentPage, edition: edition) : currentSurahNumber
        return quranStore.surahs.first { $0.number == sNum }
    }

    private var pageOpeningAyah: (surah: Int, ayah: Int)? {
        if let p = quranStore.cachedMushafPage(pageNumber: currentPage, edition: edition),
           let open = p.openingAyah {
            return open
        }
        if let a = surahAyahs.first(where: { ($0.scriptPage ?? $0.page) == currentPage }) {
            return (a.surahNumber, a.numberInSurah)
        }
        return (QuranTables.surahForPage(currentPage, edition: edition), 1)
    }

    private var isCurrentPageBookmarked: Bool {
        if quranStore.isPageBookmarked(currentPage, edition: edition) {
            return true
        }
        guard let open = pageOpeningAyah else { return false }
        return quranStore.isBookmarked(surah: open.surah, ayah: open.ayah)
    }

    private var autoScrollHeld: Bool {
        scenePhase != .active
            || activeNavigatorTab != nil
            || showSettingsSheet
            || showAudioOptions
            || showReciterPicker
            || showTajweedKey
            || ayahForActions != nil
            || ayahForTafsir != nil
            || ayahForNote != nil
    }

    var body: some View {
        let colors = resolvedPaper
        let isArabicTitle = SurahNames.isArabicScript(theme.language)
        let surahTitle = currentSurah.map { SurahNames.forLanguage($0, language: theme.language) }
            ?? theme.t("quran_surah_label", theme.digits(String(currentSurahNumber)))

        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let isLandscapeDouble = isLandscape
                && geo.size.width >= 680
                && appState.settings.quranLandscapeLayout == "Double"
            let tajweedFontsOpen = isPageView && edition.usesTajweedFonts
            let needsTajweedFonts = tajweedFontsOpen && !quranStore.hasTajweedFonts
            let tajweedOpen = tajweedFontsOpen && edition.isTajweed && quranStore.hasTajweedFonts
            let barsVisible = !isImmersive || needsTajweedFonts
            let autoScrollEligible = isPageView
                && !needsTajweedFonts
                && appState.settings.isPageAutoScrollEnabled
                && appState.settings.quranScrollDirection != "Vertical"
            let dockBg: Color = isMushafBlack
                ? Color(hex: 0xFF141418).opacity(0.88)
                : (isReaderDark ? colors.paper.opacity(0.76) : Color.white.opacity(0.72))
            let dockBorder = colors.ink.opacity(isReaderDark ? 0.14 : 0.11)

            ZStack {
                colors.paper.ignoresSafeArea()

                if isPageView {
                    if needsTajweedFonts {
                        MushafFontsDownloadView(
                            state: quranStore.tajweedFontsState,
                            inColour: edition.isTajweed,
                            sample: quranStore.opening1441Sample(inColour: edition.isTajweed),
                            inkColor: colors.ink,
                            onDownload: { quranStore.installTajweedFonts() },
                            onCancel: { quranStore.cancelTajweedInstall() },
                            onChooseAnother: { showSettingsSheet = true }
                        )
                        .padding(.top, 64)
                        .padding(.bottom, 76)
                    } else {
                        pageReaderContent(
                            colors: colors,
                            isLandscape: isLandscape,
                            isLandscapeDouble: isLandscapeDouble,
                            viewportSize: geo.size
                        )
                    }
                } else {
                    ayahByAyahContent(colors: colors)
                }

                if barsVisible {
                    VStack(spacing: 0) {
                        readerTopBar(
                            surahTitle: surahTitle,
                            surahNumber: currentSurah?.number ?? currentSurahNumber,
                            isArabicTitle: isArabicTitle,
                            colors: colors
                        )
                        Spacer()
                        if tajweedOpen {
                            TajweedKeyDock(
                                isDarkPage: isReaderDark,
                                barBackground: dockBg,
                                borderColor: dockBorder,
                                inkColor: colors.ink,
                                isPillBar: appState.settings.navBarStyle == .compact,
                                onOpenKey: { showTajweedKey = true }
                            )
                            .padding(.horizontal, 12)
                            .padding(.bottom, 6)
                        }
                        if autoScrollEligible {
                            AutoScrollDock(
                                controller: autoScroll,
                                barBackground: dockBg,
                                borderColor: dockBorder,
                                inkColor: colors.ink,
                                isDarkPage: isReaderDark,
                                isPillBar: appState.settings.navBarStyle == .compact,
                                onToggle: {
                                    if theme.settings.isHapticEnabled {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    }
                                    autoScroll.toggle()
                                },
                                onPaceChange: { nextSeconds in
                                    autoScroll.setPace(nextSeconds)
                                    appState.updateSettings { $0.autoScrollSeconds = nextSeconds }
                                }
                            )
                            .padding(.horizontal, 12)
                            .padding(.bottom, 6)
                        }
                        readerBottomBar(surahTitle: surahTitle, colors: colors)
                    }
                    .transition(.opacity)
                } else if autoScrollEligible && autoScroll.running {
                    VStack {
                        Spacer()
                        AutoScrollLine(
                            progress: autoScroll.progress,
                            isVisible: true,
                            color: accentColor
                        )
                        .padding(.horizontal, 20)
                        .padding(.bottom, 6)
                    }
                    .allowsHitTesting(false)
                }

                if let toastMessage {
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(accentColor)
                            Text(toastMessage)
                                .font(theme.scaledFont(size: 13.5, weight: .semibold))
                                .foregroundStyle(colors.ink)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .sirajFloatingGlass(in: Capsule(), interactive: false, alwaysGlass: true, fallbackFill: dockBg, fallbackBorder: dockBorder)
                        .padding(.top, barsVisible ? 64 : 18)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .preferredColorScheme(isReaderDark ? .dark : .light)
            .onChange(of: isLandscapeDouble, initial: true) { _, doubleMode in
                isLandscapeDoubleActive = doubleMode
                autoScroll.pagesPerTurn = doubleMode ? 2 : 1
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            autoScroll.stop()
            autoScroll.onAdvancePage = nil
            appState.audioStore.onReaderAyahChanged = nil
        }
        .onChange(of: scenePhase) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = (phase == .active)
            syncAutoScrollHold()
        }
        .onChange(of: autoScrollHeld) { _, _ in
            syncAutoScrollHold()
        }
        .onChange(of: appState.settings.autoScrollSeconds, initial: true) { _, sec in
            autoScroll.setPace(sec)
        }
        .onChange(of: appState.settings.isPageAutoScrollEnabled) { _, enabled in
            if !enabled { autoScroll.stop() }
        }
        .onChange(of: appState.settings.isQuranPageView) { _, pageMode in
            if !pageMode { autoScroll.stop() }
        }
        .onChange(of: appState.settings.quranScrollDirection) { _, dir in
            if dir == "Vertical" { autoScroll.stop() }
        }
        .onChange(of: currentPage) { _, newPage in
            let clamped = min(edition.totalPages, max(1, newPage))
            let sNum = QuranTables.surahForPage(clamped, edition: edition)
            currentSurahNumber = sNum
            autoScroll.resetPageProgress()
            if let openAyah = quranStore.cachedMushafPage(pageNumber: clamped, edition: edition)?.openingAyah {
                quranStore.saveReadingPosition(
                    surah: openAyah.surah,
                    ayah: openAyah.ayah,
                    page: clamped,
                    edition: edition
                )
            } else {
                let ed = edition
                quranStore.saveReadingPosition(surah: sNum, ayah: 1, page: clamped, edition: ed)
                Task {
                    if let loaded = await quranStore.loadMushafPageAsync(pageNumber: clamped, edition: ed),
                       let open = loaded.openingAyah,
                       currentPage == clamped {
                        quranStore.saveReadingPosition(surah: open.surah, ayah: open.ayah, page: clamped, edition: ed)
                    }
                }
            }
            prefetchNeighbors(around: clamped)
        }
        .onChange(of: appState.settings.mushafEdition) { _, _ in
            let target = quranStore.pageForAyah(surah: currentSurahNumber, ayah: selectedAyahNumber ?? 1, edition: edition)
            currentPage = min(edition.totalPages, max(1, target))
            prefetchNeighbors(around: currentPage)
            Task { await reloadSurahAyahs() }
        }
        .task {
            autoScroll.onAdvancePage = {
                let total = edition.totalPages
                if isLandscapeDoubleActive {
                    let spreadCount = (total + 1) / 2
                    let currentSpread = max(1, (currentPage + 1) / 2)
                    guard currentSpread < spreadCount else { return false }
                    turnController.step(delta: 1)
                    return true
                }
                guard currentPage < total else { return false }
                turnController.step(delta: 1)
                return true
            }
            prefetchNeighbors(around: currentPage)
            await reloadSurahAyahs()
            let sNum = currentSurah?.number ?? currentSurahNumber
            quranStore.saveReadingPosition(
                surah: sNum,
                ayah: selectedAyahNumber ?? 1,
                page: currentPage,
                edition: edition
            )
            appState.audioStore.onReaderAyahChanged = { surah, ayah in
                currentSurahNumber = surah
                selectedAyahNumber = ayah
                if autoScroll.running { return }
                let targetP = min(edition.totalPages, max(1, quranStore.pageForAyah(surah: surah, ayah: ayah, edition: edition)))
                if targetP != currentPage {
                    if isPageView && appState.settings.quranScrollDirection != "Vertical" && !isLandscapeDoubleActive && abs(targetP - currentPage) == 1 {
                        turnController.step(delta: targetP - currentPage)
                    } else {
                        currentPage = targetP
                    }
                }
            }
        }
        .sheet(item: $activeNavigatorTab) { tab in
            QuranNavigatorSheet(
                appState: appState,
                quranStore: quranStore,
                currentPage: currentPage,
                edition: edition,
                initialTab: tab,
                onSelectPage: { page in
                    currentPage = min(edition.totalPages, max(1, page))
                    currentSurahNumber = QuranTables.surahForPage(currentPage, edition: edition)
                    selectedAyahNumber = nil
                    jumpToken = UUID()
                    activeNavigatorTab = nil
                    Task { await reloadSurahAyahs() }
                },
                onSelectAyah: { surah, ayah, page in
                    currentSurahNumber = surah
                    selectedAyahNumber = ayah
                    currentPage = min(edition.totalPages, max(1, page))
                    jumpToken = UUID()
                    activeNavigatorTab = nil
                    Task { await reloadSurahAyahs() }
                }
            )
        }
        .sheet(item: $ayahForActions) { ayah in
            let sName = quranStore.surahs.first(where: { $0.number == ayah.surahNumber })
                .map { SurahNames.forLanguage($0, language: theme.language) } ?? surahTitle
            AyahActionsSheet(
                quranStore: quranStore,
                ayah: ayah,
                surahName: sName,
                pageNumber: ayah.scriptPage ?? quranStore.pageForAyah(surah: ayah.surahNumber, ayah: ayah.numberInSurah, edition: edition),
                edition: edition,
                isBookmarked: quranStore.isBookmarked(surah: ayah.surahNumber, ayah: ayah.numberInSurah),
                onToggleBookmark: { customName in
                    let added = quranStore.toggleBookmark(
                        surah: ayah.surahNumber,
                        ayah: ayah.numberInSurah,
                        surahName: sName,
                        name: customName
                    )
                    showToast(added ? theme.t("quran_polish_action_bookmarked") : theme.t("quran_action_remove_bookmark"))
                },
                onOpenTafsir: {
                    ayahForActions = nil
                    Task {
                        try? await Task.sleep(for: .milliseconds(220))
                        ayahForTafsir = ayah
                    }
                },
                onOpenNote: {
                    ayahForActions = nil
                    noteDraft = ""
                    Task {
                        try? await Task.sleep(for: .milliseconds(220))
                        ayahForNote = ayah
                    }
                },
                onCopy: {
                    UIPasteboard.general.string = "\(ayah.textUthmani)\n(\(sName): \(ayah.numberInSurah))"
                }
            )
        }
        .sheet(item: $ayahForTafsir) { ayah in
            TafsirSheet(
                appState: appState,
                quranStore: quranStore,
                initialAyah: ayah,
                edition: edition
            )
        }
        .sheet(item: $ayahForNote) { ayah in
            noteEditorSheet(for: ayah)
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                QuranSettingsView(appState: appState, quranStore: quranStore)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(theme.t("close")) {
                                showSettingsSheet = false
                            }
                        }
                    }
            }
            .sirajSheetSurface()
        }
        .sheet(isPresented: $showAudioOptions) {
            let activeSurah = appState.audioStore.readerActive ? appState.audioStore.readerSurah : (pageOpeningAyah?.surah ?? currentSurahNumber)
            let activeAyah = appState.audioStore.readerActive ? appState.audioStore.readerAyah : (selectedAyahNumber ?? pageOpeningAyah?.ayah ?? 1)
            AudioOptionsSheet(
                appState: appState,
                audioStore: appState.audioStore,
                surahNumber: activeSurah,
                surahName: surahTitle,
                ayahNumber: activeAyah,
                onOpenReciterPicker: {
                    Task {
                        try? await Task.sleep(for: .milliseconds(220))
                        showReciterPicker = true
                    }
                }
            )
        }
        .sheet(isPresented: $showReciterPicker) {
            ReciterPickerSheet(
                reciters: Reciter.readerReciters,
                selectedId: appState.settings.selectedReciterId
            ) { picked in
                appState.updateSettings { $0.selectedReciterId = picked.id }
                if appState.audioStore.readerIsPlaying {
                    startOrToggleAudio(surahTitle: surahTitle, forceRestart: true)
                }
            }
        }
        .sheet(isPresented: $showTajweedKey) {
            TajweedKeySheet(
                paperColor: colors.paper,
                onPaperColor: colors.ink,
                isDarkPage: isReaderDark
            )
        }
    }

    @ViewBuilder
    private func pageReaderContent(
        colors: (paper: Color, ink: Color),
        isLandscape: Bool,
        isLandscapeDouble: Bool,
        viewportSize: CGSize
    ) -> some View {
        let total = edition.totalPages
        if isLandscapeDouble {
            let spreadCount = (total + 1) / 2
            let spreadBinding = Binding<Int>(
                get: { max(1, (currentPage + 1) / 2) },
                set: { newSpread in currentPage = min(total, max(1, newSpread * 2 - 1)) }
            )
            MushafCurlPager(
                currentIndex: spreadBinding,
                totalCount: spreadCount,
                isSpread: true,
                curlEnabled: appState.settings.isPageTurnEnabled,
                motionEnabled: theme.motionEnabled,
                paperColor: colors.paper,
                controller: turnController,
                onDragChanged: { dragging in
                    autoScroll.userDragging = dragging
                    autoScroll.syncRunningState()
                }
            ) { spread in
                let rightPage = spread * 2 - 1
                let leftPage = spread * 2
                HStack(spacing: 0) {
                    if leftPage <= total {
                        mushafPageItem(pageNumber: leftPage, colors: colors)
                    } else {
                        colors.paper
                    }
                    LinearGradient(
                        colors: [
                            colors.ink.opacity(isReaderDark ? 0.16 : 0.10),
                            colors.ink.opacity(0.02),
                            colors.ink.opacity(isReaderDark ? 0.16 : 0.10)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 8)
                    mushafPageItem(pageNumber: rightPage, colors: colors)
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, 4)
            }
        } else if appState.settings.quranScrollDirection == "Vertical" {
            let pageH = isLandscape
                ? max(viewportSize.height * 1.48, viewportSize.width * 1.24)
                : max(580, viewportSize.height - 20)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(1...total, id: \.self) { pageNum in
                            mushafPageItem(pageNumber: pageNum, colors: colors)
                                .frame(height: pageH)
                                .id(pageNum)
                                .onAppear {
                                    currentPage = pageNum
                                }
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 92)
                }
                .onAppear {
                    proxy.scrollTo(currentPage, anchor: .top)
                }
                .onChange(of: jumpToken) { _, _ in
                    proxy.scrollTo(currentPage, anchor: .top)
                }
            }
        } else {
            MushafCurlPager(
                currentIndex: $currentPage,
                totalCount: total,
                isSpread: false,
                curlEnabled: appState.settings.isPageTurnEnabled,
                motionEnabled: theme.motionEnabled,
                paperColor: colors.paper,
                controller: turnController,
                onDragChanged: { dragging in
                    autoScroll.userDragging = dragging
                    autoScroll.syncRunningState()
                }
            ) { pageNum in
                if isLandscape {
                    let tallHeight = max(viewportSize.height * 1.55, viewportSize.width * 1.32)
                    ScrollView(.vertical, showsIndicators: false) {
                        mushafPageItem(pageNumber: pageNum, colors: colors)
                            .frame(width: viewportSize.width, height: tallHeight)
                            .padding(.top, 56)
                            .padding(.bottom, 84)
                    }
                } else {
                    mushafPageItem(pageNumber: pageNum, colors: colors)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                }
            }
        }
    }

    private func mushafPageItem(pageNumber: Int, colors: (paper: Color, ink: Color)) -> some View {
        let isBm = quranStore.isPageBookmarked(pageNumber, edition: edition)

        return MushafPageView(
            pageNumber: pageNumber,
            edition: edition,
            quranStore: quranStore,
            paperColor: colors.paper,
            inkColor: colors.ink,
            accentColor: accentColor,
            isDarkPage: isReaderDark,
            pageBorder: MushafPageBorder.fromId(appState.settings.quranPageBorder),
            isBookmarked: isBm,
            highlightSurah: selectedAyahNumber != nil ? currentSurahNumber : nil,
            highlightAyah: appState.settings.quranHighlightMode == "none" ? nil : selectedAyahNumber,
            onTapPage: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    isImmersive.toggle()
                }
            },
            onAyahLongPress: { surah, ayah in
                Task {
                    let full = await quranStore.ayah(surah: surah, ayah: ayah, edition: edition)
                        ?? Ayah(number: 0, surahNumber: surah, numberInSurah: ayah, textUthmani: "", page: pageNumber, scriptPage: pageNumber)
                    selectedAyahNumber = ayah
                    currentSurahNumber = surah
                    ayahForActions = full
                }
            },
            onTapSurah: {
                activeNavigatorTab = .surahs
            },
            onTapJuz: {
                activeNavigatorTab = .juz
            }
        )
    }

    private func ayahByAyahContent(colors: (paper: Color, ink: Color)) -> some View {
        let surahTitle = currentSurah.map { SurahNames.forLanguage($0, language: theme.language) }
            ?? theme.t("quran_surah_label", theme.digits(String(currentSurahNumber)))

        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    OrnamentalSurahBanner(
                        name: surahTitle,
                        accentColor: accentColor,
                        textColor: colors.ink
                    )
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)

                    ForEach(surahAyahs) { ayah in
                        ayahListRow(ayah: ayah, surahName: surahTitle, colors: colors)
                            .id(ayah.numberInSurah)
                    }

                    surahNavigationFooter
                }
                .padding(.top, isImmersive ? 16 : 74)
                .padding(.bottom, 110)
            }
            .onAppear {
                if let target = selectedAyahNumber {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
            .onChange(of: jumpToken) { _, _ in
                proxy.scrollTo(selectedAyahNumber ?? 1, anchor: .top)
            }
            .onChange(of: surahAyahs.first?.id) { _, _ in
                if let target = selectedAyahNumber {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
        }
    }

    private func ayahListRow(ayah: Ayah, surahName: String, colors: (paper: Color, ink: Color)) -> some View {
        let isBookmarked = quranStore.isBookmarked(surah: ayah.surahNumber, ayah: ayah.numberInSurah)
        let isHighlighted = selectedAyahNumber == ayah.numberInSurah && appState.settings.quranHighlightMode != "none"
        let scale = CGFloat(appState.settings.quranFontSizeMultiplier)
        let baseSize: CGFloat = edition == .indopak ? 20 : 21

        return VStack(alignment: .trailing, spacing: 12) {
            HStack {
                HStack(spacing: 4) {
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(accentColor)
                    }
                    Text("\(theme.digits(String(ayah.surahNumber))):\(theme.digits(String(ayah.numberInSurah)))")
                        .font(theme.scaledFont(size: 12, weight: .bold))
                        .foregroundStyle(accentColor)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accentColor.opacity(0.11), in: Capsule())

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        _ = quranStore.toggleBookmark(surah: ayah.surahNumber, ayah: ayah.numberInSurah, surahName: surahName)
                    } label: {
                        Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 16))
                            .foregroundStyle(isBookmarked ? accentColor : accentColor.opacity(0.65))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)

                    Button {
                        ayahForTafsir = ayah
                    } label: {
                        Image(systemName: "book.pages")
                            .font(.system(size: 16))
                            .foregroundStyle(accentColor.opacity(0.75))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)

                    Button {
                        selectedAyahNumber = ayah.numberInSurah
                        ayahForActions = ayah
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 16))
                            .foregroundStyle(accentColor.opacity(0.75))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(alignment: .bottom, spacing: 6) {
                AyahQuoteView(
                    ayah: ayah,
                    edition: edition,
                    quranStore: quranStore,
                    fontSize: baseSize * scale,
                    color: colors.ink,
                    alignment: .trailing
                )
            }

            if appState.settings.isShowTranslation, let translation = ayah.translation, !translation.isEmpty {
                Text(translation)
                    .font(theme.scaledFont(size: 15 * scale, weight: .medium))
                    .foregroundStyle(colors.ink.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: theme.isRTL ? .trailing : .leading)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isHighlighted ? accentColor.opacity(isReaderDark ? 0.16 : 0.08) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(isHighlighted ? accentColor.opacity(0.26) : Color.clear, lineWidth: 1)
                )
        )
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.25)) {
                isImmersive.toggle()
            }
        }
        .onLongPressGesture {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            selectedAyahNumber = ayah.numberInSurah
            ayahForActions = ayah
        }
        .overlay(alignment: .bottom) {
            Divider()
                .background(colors.ink.opacity(0.10))
                .padding(.horizontal, 36)
        }
    }

    private var surahNavigationFooter: some View {
        HStack {
            if currentSurahNumber > 1 {
                Button {
                    currentSurahNumber -= 1
                    selectedAyahNumber = 1
                    currentPage = QuranTables.pageForSurah(currentSurahNumber, edition: edition)
                    Task { await reloadSurahAyahs() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: theme.isRTL ? "arrow.right" : "arrow.left")
                        Text(theme.t("back"))
                            .font(theme.scaledFont(size: 14, weight: .bold))
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(accentColor.opacity(0.35), lineWidth: 1.2))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            if currentSurahNumber < 114 {
                Button {
                    currentSurahNumber += 1
                    selectedAyahNumber = 1
                    currentPage = QuranTables.pageForSurah(currentSurahNumber, edition: edition)
                    Task { await reloadSurahAyahs() }
                } label: {
                    HStack(spacing: 6) {
                        Text(theme.t("next"))
                            .font(theme.scaledFont(size: 14, weight: .black))
                        Image(systemName: theme.isRTL ? "arrow.left" : "arrow.right")
                    }
                    .foregroundStyle(theme.onPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }

    private func readerTopBar(
        surahTitle: String,
        surahNumber: Int,
        isArabicTitle: Bool,
        colors: (paper: Color, ink: Color)
    ) -> some View {
        let islandBg: Color = {
            if isMushafBlack { return Color(hex: 0xFF141418).opacity(0.84) }
            if isReaderDark { return colors.paper.opacity(0.48) }
            return colors.paper.opacity(0.42)
        }()
        let isPill = appState.settings.navBarStyle == .compact
        let corner: CGFloat = isPill ? 23 : 16
        let islandShape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let juzNum = QuranTables.juzForPage(currentPage, edition: edition)

        return SirajGlassContainer(spacing: 8, alwaysActive: true) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: theme.isRTL ? "chevron.right" : "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.ink)
                        .frame(width: 46, height: 46)
                        .sirajFloatingGlass(in: islandShape, tint: islandBg, interactive: true, alwaysGlass: true)
                }
                .buttonStyle(ScalePressButtonStyle(scale: 0.92))

                Button {
                    activeNavigatorTab = .surahs
                } label: {
                    HStack(spacing: 8) {
                        Text(theme.digits(String(surahNumber)))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(accentColor)
                            .frame(width: 30, height: 30)
                            .background(accentColor.opacity(isReaderDark ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: isPill ? 15 : 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(surahTitle)
                                .font(isArabicTitle ? theme.amiriFont(size: isPageView ? 20 : 18, weight: .bold) : theme.scaledFont(size: 15, weight: .bold))
                                .foregroundStyle(colors.ink)
                                .lineLimit(1)
                            if !isPageView {
                                Text("\(theme.t("quran_juz_label", theme.digits(String(juzNum)))) • \(theme.t("quran_page_label", theme.digits(String(currentPage))))")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(colors.ink.opacity(0.65))
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(colors.ink.opacity(0.55))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 46)
                    .sirajFloatingGlass(in: islandShape, tint: islandBg, interactive: true, alwaysGlass: true)
                }
                .buttonStyle(ScalePressButtonStyle(scale: 0.97))

                HStack(spacing: 0) {
                    Button {
                        togglePageBookmark(surahTitle: surahTitle)
                    } label: {
                        Image(systemName: isCurrentPageBookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 16.5, weight: .semibold))
                            .foregroundStyle(isCurrentPageBookmarked ? accentColor : colors.ink)
                            .scaleEffect(bookmarkBounce)
                            .frame(width: 38, height: 46)
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.90))

                    Button {
                        appState.updateSettings { $0.isQuranPageView.toggle() }
                        Task { await reloadSurahAyahs() }
                    } label: {
                        Image(systemName: isPageView ? "list.bullet" : "book.pages")
                            .font(.system(size: 16.5, weight: .semibold))
                            .foregroundStyle(colors.ink)
                            .frame(width: 38, height: 46)
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.90))

                    Button {
                        showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16.5, weight: .semibold))
                            .foregroundStyle(colors.ink)
                            .frame(width: 38, height: 46)
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.90))
                }
                .padding(.horizontal, 4)
                .sirajFloatingGlass(in: islandShape, tint: islandBg, interactive: true, alwaysGlass: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private func readerBottomBar(surahTitle: String, colors: (paper: Color, ink: Color)) -> some View {
        let barBg: Color = isMushafBlack
            ? Color(hex: 0xFF141418).opacity(0.72)
            : (isReaderDark ? colors.paper.opacity(0.50) : colors.paper.opacity(0.44))
        let barShape = RoundedRectangle(
            cornerRadius: appState.settings.navBarStyle == .compact ? 28 : 22,
            style: .continuous
        )
        let reciter = Reciter.byId(appState.settings.selectedReciterId)
        let audio = appState.audioStore
        let activeAyah = audio.readerActive ? audio.readerAyah : (selectedAyahNumber ?? pageOpeningAyah?.ayah ?? 1)
        let isPlaying = audio.readerIsPlaying
        let isDownloaded = audio.isSurahDownloaded(reciterId: reciter.id, surah: currentSurahNumber)

        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    showAudioOptions = true
                } label: {
                    HStack(spacing: 10) {
                        ReciterAvatarView(
                            reciterId: reciter.id,
                            name: reciter.shortDisplayName(language: theme.language),
                            size: 40,
                            isSelected: isPlaying,
                            isPlaying: isPlaying
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(surahTitle)
                                    .font(theme.scaledFont(size: 13.5, weight: .bold))
                                    .foregroundStyle(colors.ink)
                                    .lineLimit(1)
                                Text(theme.t("quran_ayah_label", theme.digits(String(activeAyah))))
                                    .font(theme.scaledFont(size: 10.5, weight: .bold))
                                    .foregroundStyle(accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(accentColor.opacity(0.13), in: Capsule())
                                    .lineLimit(1)
                            }
                            HStack(spacing: 4) {
                                Text(reciter.shortDisplayName(language: theme.language))
                                    .font(theme.scaledFont(size: 11.5, weight: .semibold))
                                    .foregroundStyle(accentColor)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(accentColor.opacity(0.75))
                                if abs(audio.readerSpeed - 1.0) > 0.01 {
                                    let sp = audio.readerSpeed == Float(Int(audio.readerSpeed))
                                        ? "\(Int(audio.readerSpeed))"
                                        : String(format: "%g", audio.readerSpeed)
                                    Text("\(theme.digits(sp))×")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(accentColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(accentColor.opacity(0.12), in: Capsule())
                                }
                                if isDownloaded {
                                    Image(systemName: "checkmark.icloud.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(accentColor)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 2) {
                    Button {
                        activeNavigatorTab = .bookmarks
                    } label: {
                        Image(systemName: "bookmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(colors.ink.opacity(0.75))
                            .frame(width: 34, height: 38)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 2) {
                        Button {
                            audio.previousReaderAyah()
                        } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(colors.ink.opacity(0.8))
                                .frame(width: 30, height: 38)
                        }
                        .buttonStyle(.plain)

                        Button {
                            startOrToggleAudio(surahTitle: surahTitle, forceRestart: false)
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(accentColor.opacity(0.20), lineWidth: 2.5)
                                if audio.readerDurationSec > 0 && !appState.settings.isPlayerProgressBarEnabled {
                                    Circle()
                                        .trim(from: 0, to: audio.readerProgress)
                                        .stroke(accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                }
                                Circle()
                                    .fill(accentColor)
                                    .padding(3)
                                if audio.readerIsBuffering {
                                    ProgressView()
                                        .scaleEffect(0.72)
                                        .tint(theme.onPrimary)
                                } else {
                                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(theme.onPrimary)
                                }
                            }
                            .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)

                        Button {
                            audio.nextReaderAyah()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(colors.ink.opacity(0.8))
                                .frame(width: 30, height: 38)
                        }
                        .buttonStyle(.plain)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }

            if appState.settings.isPlayerProgressBarEnabled && audio.readerDurationSec > 0 {
                WavyProgressBar(
                    progress: audio.readerProgress,
                    isPlaying: isPlaying,
                    onSeek: { frac in audio.seekReader(toSeconds: frac * audio.readerDurationSec) },
                    strokeWidth: 2.8,
                    amplitude: 2.4,
                    wavelength: 22,
                    height: 18
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .sirajFloatingGlass(in: barShape, tint: barBg, interactive: true, alwaysGlass: true)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func syncAutoScrollHold() {
        autoScroll.held = autoScrollHeld
        autoScroll.syncRunningState()
    }

    private func startOrToggleAudio(surahTitle: String, forceRestart: Bool) {
        let audio = appState.audioStore
        if audio.readerActive && !forceRestart {
            audio.toggleReaderPlayPause()
            return
        }
        let open = pageOpeningAyah ?? (currentSurahNumber, 1)
        let targetSurah = selectedAyahNumber != nil ? currentSurahNumber : open.surah
        let targetAyah = selectedAyahNumber ?? open.ayah
        let surahObj = quranStore.surahs.first { $0.number == targetSurah }
        let lastOnPage = quranStore.cachedMushafPage(pageNumber: currentPage, edition: edition)?.ayahs
            .filter { $0.surahNumber == targetSurah }
            .map(\.numberInSurah).max()
        audio.playReaderAyah(
            surah: targetSurah,
            ayah: targetAyah,
            reciterId: appState.settings.selectedReciterId,
            surahName: surahTitle,
            surahAyahCount: surahObj?.numberOfAyahs ?? 7,
            pageLastAyah: lastOnPage
        )
    }

    private var editionTitle: String {
        switch edition {
        case .madinah: return theme.t("mushaf_name_madinah_v1")
        case .madinah1441: return theme.t("mushaf_name_madinah_1441")
        case .tajweed: return theme.t("mushaf_name_tajweed")
        case .indopak: return theme.t("mushaf_name_indopak")
        case .shamarly: return theme.t("mushaf_name_shamarly")
        }
    }

    private func togglePageBookmark(surahTitle: String) {
        guard let open = pageOpeningAyah else { return }
        let label = theme.t("reader_page_bookmark_name", theme.digits(String(currentPage)))
        let added = quranStore.toggleBookmark(
            surah: open.surah,
            ayah: open.ayah,
            surahName: surahTitle,
            pageNumber: currentPage,
            name: label
        )
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showToast(added ? theme.t("reader_page_bookmarked", theme.digits(String(currentPage))) : theme.t("reader_page_bookmark_removed"))
        if added && !appState.settings.isReduceMotionEnabled {
            bookmarkBounce = 0.65
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) {
                bookmarkBounce = 1.0
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = text
        }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if toastMessage == text {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }

    private func prefetchNeighbors(around page: Int) {
        let total = edition.totalPages
        let ed = edition
        Task {
            for offset in [0, 1, -1, 2, -2] {
                let p = page + offset
                if p >= 1 && p <= total {
                    if let loaded = await quranStore.loadMushafPageAsync(pageNumber: p, edition: ed),
                       MushafLayoutCache.shared.get(pageNumber: p, edition: ed) == nil {
                        _ = MushafLayoutBuilder.prepare(page: loaded, edition: ed, store: quranStore)
                    }
                }
            }
        }
    }

    private func reloadSurahAyahs() async {
        let sNum = currentSurahNumber
        let ed = edition
        let transEd = appState.settings.isShowTranslation ? appState.settings.selectedTafsirEdition : nil
        surahAyahs = await quranStore.ayahsForSurah(sNum, edition: ed, translationEdition: transEd)
    }

    private func noteEditorSheet(for ayah: Ayah) -> some View {
        let existing = quranStore.notesForAyah(surah: ayah.surahNumber, ayah: ayah.numberInSurah)
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if !existing.isEmpty {
                    Text(theme.t("quran_existing_notes"))
                        .font(theme.scaledFont(size: 13, weight: .bold))
                        .foregroundStyle(theme.primary)
                    ForEach(existing) { note in
                        Text(note.content)
                            .font(theme.scaledFont(size: 14))
                            .foregroundStyle(theme.onSurface)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .sirajCardSurface(cornerRadius: 14)
                    }
                }
                TextEditor(text: $noteDraft)
                    .font(theme.scaledFont(size: 15))
                    .frame(minHeight: 140)
                    .padding(10)
                    .background(theme.surfaceVariant.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
                Spacer()
            }
            .padding(18)
            .navigationTitle(theme.t("quran_add_note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(theme.t("settings_cancel")) { ayahForNote = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(theme.t("settings_save")) {
                        quranStore.addNote(surah: ayah.surahNumber, ayah: ayah.numberInSurah, content: noteDraft)
                        ayahForNote = nil
                    }
                    .disabled(noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sirajSheetSurface()
    }
}

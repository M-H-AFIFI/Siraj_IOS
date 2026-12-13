import SwiftUI
import SirajCore

enum PrayerRoute: Hashable {
    case detail
    case location
    case calculation
    case calendar
}

struct PrayerDashboardView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.sirajTabActive) private var isTabActive
    let appState: AppState
    let locationService: LocationService
    let onOpenQuran: () -> Void
    let onOpenReader: (ReaderDestination) -> Void
    let onOpenTasbih: () -> Void
    let onOpenListen: () -> Void
    let onOpenDuas: () -> Void
    let onOpenHadith: (String) -> Void

    @State private var path = NavigationPath()
    @State private var showHijriSheet = false

    var body: some View {
        let todayCivil = appState.activePlace.today(at: appState.currentTime)
        let dayIndex = todayCivil.dayNumber
        let verse = DailyQuotesCatalog.verseForDayIndex(dayIndex)
        let hadith = DailyQuotesCatalog.hadithForDayIndex(dayIndex)

        NavigationStack(path: $path) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("prayer_top")
                        MihrabLocationHeader(place: appState.activePlace) {
                        path.append(PrayerRoute.location)
                    }

                    Spacer().frame(height: 24)

                    AnimatedSkyCard(
                        appState: appState,
                        onTapHijri: { showHijriSheet = true },
                        onTapCard: { path.append(PrayerRoute.detail) }
                    )

                    Spacer().frame(height: 24)

                    MihrabQuickActions(
                        onOpenQuran: onOpenQuran,
                        onOpenTasbih: onOpenTasbih,
                        onOpenListen: onOpenListen,
                        onOpenDuas: onOpenDuas
                    )

                    Spacer().frame(height: 24)

                    MihrabPrayerTable(
                        day: appState.prayerDay,
                        settings: appState.settings,
                        now: appState.currentTime
                    ) {
                        path.append(PrayerRoute.detail)
                    }

                    if appState.settings.isLastBookmarkOnDashboard {
                        let edition = MushafEdition.resolve(appState.settings.mushafEdition)
                        ContinueReadingCard(
                            position: appState.quranStore.readingPosition,
                            bookmark: appState.quranStore.bookmarks.first,
                            surahs: appState.quranStore.surahs,
                            onContinue: {
                                if let pos = appState.quranStore.readingPosition {
                                    let page = appState.quranStore.pageForAyah(
                                        surah: pos.surahNumber,
                                        ayah: pos.ayahNumber,
                                        edition: edition
                                    )
                                    onOpenReader(ReaderDestination(page: page, surahNumber: pos.surahNumber, ayahNumber: pos.ayahNumber))
                                } else {
                                    onOpenQuran()
                                }
                            },
                            onOpenBookmark: { bm in
                                let page = appState.quranStore.pageForAyah(
                                    surah: bm.surahNumber,
                                    ayah: bm.ayahNumber,
                                    edition: edition
                                )
                                onOpenReader(ReaderDestination(page: page, surahNumber: bm.surahNumber, ayahNumber: bm.ayahNumber))
                            }
                        )
                        .padding(.top, 20)
                    }

                    if let todayOccasion = TodayIslamicOccasion.forHijri(
                        month: appState.hijriDate.month,
                        day: appState.hijriDate.day,
                        language: theme.language,
                        digits: { theme.digits($0) }
                    ) {
                        IslamicEventsBanner(occasion: todayOccasion) {
                            path.append(PrayerRoute.calendar)
                        }
                        .padding(.top, 20)
                    }

                    DailyAyahCard(verse: verse, quranStore: appState.quranStore) {
                        if appState.quranStore.assetState.isReady {
                            let ed = MushafEdition.resolve(appState.settings.mushafEdition)
                            let page = appState.quranStore.pageForAyah(
                                surah: verse.surahNumber,
                                ayah: verse.ayahNumber,
                                edition: ed
                            )
                            onOpenReader(ReaderDestination(page: page, surahNumber: verse.surahNumber, ayahNumber: verse.ayahNumber))
                        } else {
                            onOpenQuran()
                        }
                    }
                    .padding(.top, 20)

                    DailyInspirationCard(hadith: hadith, onOpenCollection: { onOpenHadith(hadith.id) })
                        .padding(.top, 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 118)
                }
                .scrollIndicators(.hidden)
                .sirajScrollEdgeEffects()
                .scrollCollapseTracker(
                    enabled: appState.settings.isNavShrinkEnabled && !appState.settings.isNavAlwaysCompact
                ) { collapsed in
                    if appState.isTabBarCollapsed != collapsed {
                        appState.isTabBarCollapsed = collapsed
                    }
                }
                .onChange(of: appState.tabReselectTokens[.prayer] ?? 0) { _, _ in
                    if theme.motionEnabled {
                        withAnimation(.easeOut(duration: 0.28)) {
                            scrollProxy.scrollTo("prayer_top", anchor: .top)
                        }
                    } else {
                        scrollProxy.scrollTo("prayer_top", anchor: .top)
                    }
                }
            }
            .sirajScreenBackdrop(activePrayer: appState.prayerDay.next?.type)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PrayerRoute.self) { route in
                switch route {
                case .detail:
                    PrayerTimesDetailView(appState: appState, onTapLocation: {
                        path.append(PrayerRoute.location)
                    })
                case .location:
                    LocationSettingsView(appState: appState, locationService: locationService)
                case .calculation:
                    PrayerCalculationSettingsView(appState: appState)
                case .calendar:
                    IslamicCalendarView(appState: appState)
                }
            }
            .sheet(isPresented: $showHijriSheet) {
                HijriDateSheetView(appState: appState)
            }
        }
        .onAppear {
            appState.setDetailDepth(path.count, for: .prayer)
        }
        .onChange(of: isTabActive) { _, active in
            if active {
                appState.setDetailDepth(path.count, for: .prayer)
            }
        }
        .onChange(of: path.count) { _, count in
            appState.setDetailDepth(count, for: .prayer)
        }
    }
}

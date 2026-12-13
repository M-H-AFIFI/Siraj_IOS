import SwiftUI
import SirajCore

struct RootView: View {
    @Environment(\.sirajTheme) private var theme
    @Bindable var appState: AppState
    let locationService: LocationService
    let audioEngine: AdhanAudioEngine
    let scheduler: AdhanNotificationScheduler

    @State private var mountedTabs: Set<SirajTab> = [.prayer]
    @Namespace private var dockGlassNamespace

    var body: some View {
        let backdropCovered = appState.activeReader != nil
            || appState.activeAdhanAlert != nil
            || appState.showListenPlayer
            || appState.showRadioPlayer
        let showTabBar = !appState.isShowingDetailScreen
        let dockCollapsed = showTabBar && (
            theme.settings.isNavAlwaysCompact
                || (theme.settings.isNavShrinkEnabled && appState.isTabBarCollapsed)
        )

        ZStack(alignment: .bottom) {
            SirajRootBackdrop(
                activePrayer: appState.prayerDay.next?.type,
                isPaused: appState.onboardingComplete || backdropCovered
            )

            if !appState.onboardingComplete {
                OnboardingView(
                    appState: appState,
                    locationService: locationService,
                    audioEngine: audioEngine,
                    scheduler: scheduler,
                    onOpenWidgets: {
                        appState.selectedTab = .settings
                        appState.requestedRoute = "widgets"
                    }
                )
                .environment(\.sirajBackdropPaused, backdropCovered)
            } else {
                // Keep visited and pre-warmed tabs mounted so switching tabs is an instant GPU crossfade with zero rebuild stall.
                ZStack {
                    ForEach(SirajTab.allCases) { tab in
                        let isSelected = appState.selectedTab == tab
                        if mountedTabs.contains(tab) || isSelected {
                            tabRootView(for: tab)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .opacity(isSelected ? 1 : 0)
                                .zIndex(isSelected ? 1 : 0)
                                .allowsHitTesting(isSelected)
                                .accessibilityHidden(!isSelected)
                                .environment(\.sirajTabActive, isSelected)
                                .environment(\.sirajBackdropPaused, !isSelected || backdropCovered)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(theme.motionEnabled ? .easeOut(duration: 0.16) : nil, value: appState.selectedTab)
                .onChange(of: appState.selectedTab) { _, tab in
                    mountedTabs.insert(tab)
                    if appState.isTabBarCollapsed {
                        appState.isTabBarCollapsed = false
                    }
                }
                .task(id: appState.onboardingComplete) {
                    mountedTabs.insert(appState.selectedTab)
                    guard !appState.isUITesting else { return }
                    // Stagger remaining tab mounts after launch so even the first visit to any tab has zero construction lag.
                    for tab in [SirajTab.quran, .azkar, .settings, .qibla] {
                        try? await Task.sleep(for: .milliseconds(140))
                        guard !Task.isCancelled else { return }
                        if !mountedTabs.contains(tab) {
                            mountedTabs.insert(tab)
                        }
                    }
                }

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    SirajGlassContainer(spacing: 12) {
                        VStack(spacing: 8) {
                            if appState.radioStore.hasMiniPlayer && (appState.radioStore.isPlaying || appState.radioStore.isBuffering || !appState.audioStore.hasAnyMiniPlayer) {
                                QuranRadioMiniPlayer(
                                    radioStore: appState.radioStore,
                                    dockNamespace: dockGlassNamespace,
                                    onOpenPlayer: { appState.showRadioPlayer = true }
                                )
                                .padding(.horizontal, dockCollapsed ? 24 : 0)
                                .padding(.bottom, showTabBar ? 0 : 8)
                                .animation(theme.motionEnabled ? .spring(response: 0.32, dampingFraction: 0.84) : nil, value: dockCollapsed)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            } else if appState.audioStore.hasAnyMiniPlayer {
                                QuranMiniPlayer(
                                    appState: appState,
                                    audioStore: appState.audioStore,
                                    dockNamespace: dockGlassNamespace,
                                    onOpenReader: { dest in
                                        if appState.quranStore.assetState.isReady {
                                            appState.activeReader = dest
                                        } else {
                                            appState.selectedTab = .quran
                                        }
                                    },
                                    onOpenListenPlayer: {
                                        appState.showListenPlayer = true
                                    }
                                )
                                .padding(.horizontal, dockCollapsed ? 24 : 0)
                                .padding(.bottom, showTabBar ? 0 : 8)
                                .animation(theme.motionEnabled ? .spring(response: 0.32, dampingFraction: 0.84) : nil, value: dockCollapsed)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }

                            if showTabBar {
                                FloatingTabBar(
                                    selectedTab: $appState.selectedTab,
                                    isCollapsed: appState.isTabBarCollapsed,
                                    dockNamespace: dockGlassNamespace,
                                    onReselectTab: { tab in
                                        appState.reselectTab(tab)
                                    }
                                )
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    .animation(theme.motionEnabled ? .spring(response: 0.28, dampingFraction: 0.86) : nil, value: showTabBar)
                }
                .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
        .onChange(of: appState.activeAdhanAlert) { _, alert in
            if alert != nil {
                appState.audioStore.pauseForAdhan()
                appState.radioStore.pauseForOtherAudio()
            }
        }
        .fullScreenCover(item: $appState.activeAdhanAlert) { prayer in
            AdhanAlertView(
                prayer: prayer,
                appState: appState,
                audioEngine: audioEngine,
                onDismiss: {
                    appState.activeAdhanAlert = nil
                }
            )
        }
        .fullScreenCover(item: $appState.activeReader) { destination in
            QuranReaderView(
                appState: appState,
                quranStore: appState.quranStore,
                initialDestination: destination
            )
        }
        .fullScreenCover(isPresented: $appState.showListenPlayer) {
            ListenPlayerView(
                appState: appState,
                audioStore: appState.audioStore
            )
        }
        .fullScreenCover(isPresented: $appState.showRadioPlayer) {
            QuranRadioPlayerView(
                appState: appState,
                radioStore: appState.radioStore
            )
        }
        .sheet(isPresented: $appState.showWhatsNew) {
            WhatsNewSheetView(
                onAction: { appState.handleWhatsNewAction($0) },
                onDismissComplete: { appState.markWhatsNewSeen() }
            )
        }
        .task {
            if appState.onboardingComplete
                && !appState.isUITesting
                && appState.settings.lastSeenWhatsNewVersion > 0
                && appState.settings.lastSeenWhatsNewVersion < WhatsNewSheetView.currentReleaseVersionCode {
                appState.showWhatsNew = true
            }
        }
    }

    @ViewBuilder
    private func tabRootView(for tab: SirajTab) -> some View {
        switch tab {
        case .prayer:
            PrayerDashboardView(
                appState: appState,
                locationService: locationService,
                onOpenQuran: { appState.selectedTab = .quran },
                onOpenReader: { dest in
                    if appState.quranStore.assetState.isReady {
                        appState.activeReader = dest
                    } else {
                        appState.selectedTab = .quran
                    }
                },
                onOpenTasbih: {
                    appState.selectedTab = .azkar
                    appState.requestedWorshipRoute = .tasbih
                },
                onOpenListen: {
                    appState.selectedTab = .quran
                    appState.requestedQuranRoute = "listen"
                },
                onOpenDuas: { appState.selectedTab = .azkar },
                onOpenHadith: { hadithId in
                    appState.selectedTab = .azkar
                    appState.requestedWorshipRoute = .hadith(hadithId)
                }
            )
        case .quran:
            SurahListView(
                appState: appState,
                quranStore: appState.quranStore,
                onOpenReader: { appState.activeReader = $0 }
            )
        case .qibla:
            QiblaCompassView(
                appState: appState,
                locationService: locationService
            )
        case .azkar:
            WorshipHubView(
                appState: appState,
                worshipStore: appState.worshipStore,
                onOpenListenPlayer: {
                    appState.showListenPlayer = true
                },
                onOpenRadioPlayer: {
                    appState.showRadioPlayer = true
                }
            )
        case .settings:
            SettingsHubView(
                appState: appState,
                locationService: locationService,
                audioEngine: audioEngine,
                scheduler: scheduler,
                onOpenReader: { dest in
                    if appState.quranStore.assetState.isReady {
                        appState.activeReader = dest
                    } else {
                        appState.selectedTab = .quran
                    }
                }
            )
        }
    }
}

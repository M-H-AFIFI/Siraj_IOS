import SwiftUI
import UIKit
import SirajCore

// Register BGTaskScheduler handlers and notification delegate before didFinishLaunchingWithOptions returns.
final class SirajAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        MainActor.assumeIsolated {
            AdhanNotificationScheduler.shared.registerAtLaunch()
        }
        SirajBackgroundDownloader.shared.activateAtLaunch()
        return true
    }

    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        SirajBackgroundDownloader.shared.handleBackgroundEvents(
            identifier: identifier,
            completionHandler: completionHandler
        )
    }
}

@main
struct SirajApp: App {
    @UIApplicationDelegateAdaptor(SirajAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState = AppState()
    @State private var locationService = LocationService()
    @State private var audioEngine = AdhanAudioEngine()
    @State private var liveActivity = LiveActivityCoordinator()
    @State private var hasWiredServices = false

    private var scheduler: AdhanNotificationScheduler { .shared }

    var body: some Scene {
        WindowGroup {
            SirajThemeProvider(settings: appState.settings, localizer: appState.localizer) {
                RootView(
                    appState: appState,
                    locationService: locationService,
                    audioEngine: audioEngine,
                    scheduler: scheduler
                )
            }
            .task {
                guard !hasWiredServices else { return }
                hasWiredServices = true
                wireServices()
                guard !appState.isUITesting else { return }
                if appState.onboardingComplete {
                    _ = await scheduler.requestAuthorizationIfNeeded()
                    scheduler.scheduleReschedule(
                        settings: appState.settings,
                        place: appState.activePlace,
                        localizer: appState.localizer,
                        audioEngine: audioEngine
                    )
                } else {
                    await scheduler.refreshStatus()
                }
            }
            .task(id: foregroundWatcherKey) {
                guard scenePhase == .active, appState.onboardingComplete, !appState.isUITesting else { return }
                await runForegroundPrayerWatcher()
            }
            .onChange(of: appState.onboardingComplete) { _, complete in
                guard complete, !appState.isUITesting else { return }
                Task {
                    _ = await scheduler.requestAuthorizationIfNeeded()
                    scheduler.scheduleReschedule(
                        settings: appState.settings,
                        place: appState.activePlace,
                        localizer: appState.localizer,
                        audioEngine: audioEngine
                    )
                }
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                guard newPhase == .active, oldPhase != .active, hasWiredServices, !appState.isUITesting else { return }
                appState.refreshPrayers()
                appState.audioStore.reconcileBackgroundDownloads()
                appState.quranStore.reconcileBackgroundDownloads()
                liveActivity.sync(appState: appState)
                scheduler.scheduleReschedule(
                    settings: appState.settings,
                    place: appState.activePlace,
                    localizer: appState.localizer,
                    audioEngine: audioEngine
                )
            }
        }
    }

    private var foregroundWatcherKey: String {
        let nextTime = Int64(appState.prayerDay.next?.time.timeIntervalSince1970 ?? 0)
        return "\(scenePhase == .active)-\(appState.onboardingComplete)-\(nextTime)-\(appState.settings.azanReminderType)"
    }

    private func runForegroundPrayerWatcher() async {
        while !Task.isCancelled && scenePhase == .active {
            appState.refreshPrayers()
            guard let next = appState.prayerDay.next else {
                try? await Task.sleep(for: .seconds(60))
                continue
            }
            let waitSec = next.time.timeIntervalSinceNow
            if waitSec > 0.5 {
                let capped = min(waitSec, 3600)
                try? await Task.sleep(for: .seconds(capped))
                if Task.isCancelled || scenePhase != .active { break }
                if next.time.timeIntervalSinceNow > 0.5 {
                    continue
                }
            }

            let arrivedPrayer = next.type
            let arrivedTime = next.time
            appState.refreshPrayers()
            liveActivity.sync(appState: appState)

            if arrivedPrayer != .sunrise,
               appState.settings.alertScheduleConfig.isAlertEnabled(for: arrivedPrayer),
               scheduler.claimDelivery(for: arrivedPrayer, referenceDate: arrivedTime) {
                let isFullAzan = appState.settings.azanReminderType.lowercased() == "azan"
                let bilalApplies = FajrWakeUp.questionsFor(
                    prayer: arrivedPrayer,
                    wakeUpOn: appState.settings.fajrWakeUpEnabled && isFullAzan,
                    questionCount: appState.settings.fajrWakeQuestions,
                    awakeForMillis: appState.settings.fajrAwakeForMillis,
                    nowMillis: Int64(arrivedTime.timeIntervalSince1970 * 1000)
                ) > 0

                if isFullAzan && (appState.settings.isAdhanScreenEnabled || bilalApplies) {
                    appState.isAdhanAlertTest = false
                    appState.isBilalPreview = false
                    appState.activeAdhanAlert = arrivedPrayer
                } else if isFullAzan {
                    appState.audioStore.pauseForAdhan()
                    appState.radioStore.pauseForOtherAudio()
                    audioEngine.playFullAdhan(for: arrivedPrayer, settings: appState.settings)
                }
            }

            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func wireServices() {
        audioEngine.ensureBundledNotificationSoundsInstalled()
        scheduler.onOpenPrayerAlert = { prayer in
            appState.isAdhanAlertTest = false
            appState.isBilalPreview = false
            appState.activeAdhanAlert = prayer
        }
        scheduler.onDismissAlert = {
            audioEngine.stop()
            appState.activeAdhanAlert = nil
        }
        scheduler.onMarkFajrAwake = { fajrMs in
            appState.updateSettings { $0.fajrAwakeForMillis = fajrMs }
        }
        scheduler.onOpenBackgroundWorkRoute = { route in
            switch route {
            case "quran":
                appState.selectedTab = .quran
            case "quran_video":
                appState.selectedTab = .quran
                appState.requestedQuranRoute = "video"
            case "listen":
                appState.selectedTab = .quran
                appState.requestedQuranRoute = "listen"
            case "quran_settings":
                appState.selectedTab = .settings
                appState.requestedRoute = "quran_settings"
            case "reminders":
                appState.selectedTab = .settings
                appState.requestedRoute = "reminders"
            default:
                appState.selectedTab = .quran
            }
        }
        scheduler.shouldOpenAdhanScreen = { prayer in
            let isAzan = appState.settings.azanReminderType.lowercased() == "azan"
            if prayer == .fajr && appState.settings.fajrWakeUpEnabled && isAzan {
                return true
            }
            return appState.settings.isAdhanScreenEnabled && isAzan
        }
        scheduler.backgroundRefreshHandler = {
            appState.refreshPrayers()
            scheduler.scheduleReschedule(
                settings: appState.settings,
                place: appState.activePlace,
                localizer: appState.localizer,
                audioEngine: audioEngine
            )
        }
        appState.onSettingsChangedForAlerts = { settings, place in
            guard !appState.isUITesting else { return }
            liveActivity.sync(appState: appState)
            scheduler.scheduleReschedule(
                settings: settings,
                place: place,
                localizer: appState.localizer,
                audioEngine: audioEngine
            )
        }

        guard !appState.isUITesting else { return }

        liveActivity.sync(appState: appState)
        scheduler.scheduleReschedule(
            settings: appState.settings,
            place: appState.activePlace,
            localizer: appState.localizer,
            audioEngine: audioEngine
        )
    }
}

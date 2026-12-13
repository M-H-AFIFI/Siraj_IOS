import BackgroundTasks
import Foundation
import Observation
import UserNotifications
import SirajCore

@MainActor
@Observable
final class AdhanNotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AdhanNotificationScheduler()

    nonisolated static let categoryId = "SIRAJ_ADHAN"
    nonisolated static let preFajrCategoryId = "SIRAJ_PRE_FAJR_WAKE"
    nonisolated static let backgroundWorkCategoryId = "SIRAJ_BG_WORK"
    nonisolated static let openActionId = "SIRAJ_OPEN_ADHAN"
    nonisolated static let dismissActionId = "SIRAJ_DISMISS_ADHAN"
    nonisolated static let markAwakeActionId = "SIRAJ_MARK_FAJR_AWAKE"
    nonisolated static let cancelWorkActionId = "SIRAJ_CANCEL_BG_WORK"

    // Read the compiled Info.plist identifier first so sideload bundle-ID rewriting stays in sync.
    static var refreshTaskIdentifier: String {
        if let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
           let first = ids.first, !first.isEmpty {
            return first
        }
        let bundleId = Bundle.main.bundleIdentifier ?? "com.siiraj.app"
        return "\(bundleId).refresh-prayers"
    }

    var authStatus: UNAuthorizationStatus = .notDetermined
    var scheduledPrayerCount: Int = 0
    var nextScheduledPrayerDate: Date?

    @ObservationIgnored
    var onOpenPrayerAlert: ((PrayerType) -> Void)? {
        didSet {
            if let pending = pendingOpenedPrayer, let handler = onOpenPrayerAlert {
                pendingOpenedPrayer = nil
                handler(pending)
            }
        }
    }
    @ObservationIgnored var onDismissAlert: (() -> Void)?
    @ObservationIgnored var onMarkFajrAwake: ((Int64) -> Void)?
    @ObservationIgnored var shouldOpenAdhanScreen: ((PrayerType) -> Bool)?
    @ObservationIgnored var backgroundRefreshHandler: (@MainActor () async -> Void)?
    @ObservationIgnored
    var onOpenBackgroundWorkRoute: ((String) -> Void)? {
        didSet {
            if let pending = pendingWorkRoute, let handler = onOpenBackgroundWorkRoute {
                pendingWorkRoute = nil
                handler(pending)
            }
        }
    }

    @ObservationIgnored private var hasRegisteredBGTask = false
    @ObservationIgnored private var pendingOpenedPrayer: PrayerType?
    @ObservationIgnored private var pendingWorkRoute: String?
    @ObservationIgnored private var isRescheduling = false
    @ObservationIgnored private var pendingRescheduleArgs: (SettingsSnapshot, Place, Date, SirajLocalizer, AdhanAudioEngine)?
    @ObservationIgnored private var lastDeliveredPrayer: PrayerType?
    @ObservationIgnored private var lastDeliveredDate: Date?

    func registerAtLaunch() {
        UNUserNotificationCenter.current().delegate = self
        let appGroup = Bundle.main.object(forInfoDictionaryKey: "SirajAppGroupID") as? String
        let lang = UserDataStore(appGroupId: appGroup).loadSettings().language
        let localizer = SirajLocalizer(bundle: .main, subdirectory: "Data")
        configure(localizer: localizer, language: lang)
        guard !hasRegisteredBGTask else { return }
        hasRegisteredBGTask = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let work = Task { @MainActor in
                if let handler = AdhanNotificationScheduler.shared.backgroundRefreshHandler {
                    await handler()
                } else {
                    await AdhanNotificationScheduler.shared.rescheduleFromStore()
                }
                if !Task.isCancelled {
                    refreshTask.setTaskCompleted(success: true)
                }
            }
            refreshTask.expirationHandler = {
                work.cancel()
                refreshTask.setTaskCompleted(success: false)
            }
        }
    }

    func configure(localizer: SirajLocalizer, language: String) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let openAction = UNNotificationAction(
            identifier: Self.openActionId,
            title: localizer.string("ios_open_adhan", lang: language),
            options: [.foreground]
        )
        let dismissAction = UNNotificationAction(
            identifier: Self.dismissActionId,
            title: localizer.string("ios_dismiss_adhan", lang: language),
            options: [.destructive]
        )
        let adhanCategory = UNNotificationCategory(
            identifier: Self.categoryId,
            actions: [openAction, dismissAction],
            intentIdentifiers: [],
            options: []
        )

        let awakeAction = UNNotificationAction(
            identifier: Self.markAwakeActionId,
            title: localizer.string("fajr_wake_awake_action", lang: language),
            options: []
        )
        let preFajrCategory = UNNotificationCategory(
            identifier: Self.preFajrCategoryId,
            actions: [awakeAction],
            intentIdentifiers: [],
            options: []
        )

        let cancelWorkAction = UNNotificationAction(
            identifier: Self.cancelWorkActionId,
            title: localizer.string("settings_cancel", lang: language),
            options: [.destructive]
        )
        let bgWorkCategory = UNNotificationCategory(
            identifier: Self.backgroundWorkCategoryId,
            actions: [cancelWorkAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([adhanCategory, preFajrCategory, bgWorkCategory])
    }

    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshStatus()
            return granted
        } catch {
            await refreshStatus()
            return false
        }
    }

    @discardableResult
    func requestAuthorizationIfNeeded() async -> Bool {
        let status = await authorizationStatus()
        if status == .notDetermined {
            return await requestAuthorization()
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authStatus = settings.authorizationStatus
        return settings.authorizationStatus
    }

    func refreshStatus() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authStatus = settings.authorizationStatus
        let pending = await center.pendingNotificationRequests()
        let prayerRequests = pending.filter { $0.identifier.hasPrefix("siraj.") && $0.identifier.contains("|prayer|") }
        scheduledPrayerCount = prayerRequests.count
        nextScheduledPrayerDate = prayerRequests
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
            .min()
    }

    func hasClaimedDelivery(for prayer: PrayerType, referenceDate: Date = Date()) -> Bool {
        guard lastDeliveredPrayer == prayer, let lastDate = lastDeliveredDate else { return false }
        return abs(referenceDate.timeIntervalSince(lastDate)) < 90
    }

    func claimDelivery(for prayer: PrayerType, referenceDate: Date = Date()) -> Bool {
        if hasClaimedDelivery(for: prayer, referenceDate: referenceDate) {
            return false
        }
        lastDeliveredPrayer = prayer
        lastDeliveredDate = referenceDate
        return true
    }

    func scheduleReschedule(
        settings: SettingsSnapshot,
        place: Place,
        now: Date = Date(),
        localizer: SirajLocalizer,
        audioEngine: AdhanAudioEngine
    ) {
        // Serialize reschedules instead of cancelling mid-loop so pending alerts are never wiped without replacement.
        pendingRescheduleArgs = (settings, place, now, localizer, audioEngine)
        guard !isRescheduling else { return }
        isRescheduling = true
        Task { @MainActor in
            while let args = self.pendingRescheduleArgs {
                self.pendingRescheduleArgs = nil
                await self.performReschedule(
                    settings: args.0,
                    place: args.1,
                    now: args.2,
                    localizer: args.3,
                    audioEngine: args.4
                )
            }
            self.isRescheduling = false
        }
    }

    func rescheduleFromStore() async {
        let appGroup = Bundle.main.object(forInfoDictionaryKey: "SirajAppGroupID") as? String
        let store = UserDataStore(appGroupId: appGroup)
        let settings = store.loadSettings()
        let place = settings.cachedLocation ?? .cairoDefault
        let localizer = SirajLocalizer(bundle: .main, subdirectory: "Data")
        let audio = AdhanAudioEngine()
        await performReschedule(settings: settings, place: place, now: Date(), localizer: localizer, audioEngine: audio)
    }

    func scheduleTestPrayerNotification(
        prayer: PrayerType,
        delaySeconds: TimeInterval = 5,
        settings: SettingsSnapshot,
        localizer: SirajLocalizer,
        audioEngine: AdhanAudioEngine
    ) async -> Bool {
        let granted = await requestAuthorizationIfNeeded()
        guard granted else { return false }

        audioEngine.ensureBundledNotificationSoundsInstalled()
        configure(localizer: localizer, language: settings.language)

        let center = UNUserNotificationCenter.current()
        let notifSettings = await center.notificationSettings()
        let allowTimeSensitive = notifSettings.timeSensitiveSetting == .enabled
        let lang = settings.language
        let content = UNMutableNotificationContent()
        if allowTimeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        content.title = localizer.string(prayer.stringKey, lang: lang)
        content.body = localizer.string("azan_time_now", lang: lang)
        content.categoryIdentifier = Self.categoryId
        content.userInfo = ["prayer": prayer.rawValue, "isTest": true]

        if settings.azanReminderType.lowercased() == "silent" {
            content.sound = nil
        } else if settings.azanReminderType.lowercased() == "azan" {
            let soundFile = audioEngine.resolvedNotificationSound(for: prayer, settings: settings)
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundFile))
        } else {
            content.sound = .default
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delaySeconds), repeats: false)
        let request = UNNotificationRequest(identifier: "siraj.test.\(UUID().uuidString)", content: content, trigger: trigger)
        return await addNotificationSafely(request, to: center)
    }

    private func performReschedule(
        settings: SettingsSnapshot,
        place: Place,
        now: Date,
        localizer: SirajLocalizer,
        audioEngine: AdhanAudioEngine
    ) async {
        audioEngine.ensureBundledNotificationSoundsInstalled()
        configure(localizer: localizer, language: settings.language)

        let center = UNUserNotificationCenter.current()
        let notifSettings = await center.notificationSettings()
        authStatus = notifSettings.authorizationStatus

        let existing = await center.pendingNotificationRequests()
        let existingSirajIds = Set(existing.map(\.identifier).filter { $0.hasPrefix("siraj.") && !$0.hasPrefix("siraj.test.") })

        guard notifSettings.authorizationStatus == .authorized
                || notifSettings.authorizationStatus == .provisional
                || notifSettings.authorizationStatus == .ephemeral else {
            scheduledPrayerCount = 0
            nextScheduledPrayerDate = nil
            return
        }

        // Only attach .timeSensitive when iOS reports the entitlement/setting is enabled;
        // sideloaded builds without the entitlement reject .timeSensitive requests outright.
        let allowTimeSensitive = notifSettings.timeSensitiveSetting == .enabled

        let alerts = AlertPlanner.plan(settings: settings, place: place, now: now) { prayer in
            audioEngine.resolvedNotificationSound(for: prayer, settings: settings)
        }

        let lang = settings.language
        let sep = localizer.isRTL(lang) ? "، " : " · "
        let isSilent = settings.azanReminderType.lowercased() == "silent"
        let isFullAzan = settings.azanReminderType.lowercased() == "azan"
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = place.timeZone

        var scheduledIds = Set<String>()
        var prayerDates: [Date] = []

        for alert in alerts {
            guard alert.fireDate > now else { continue }
            let reqId = "siraj.\(alert.id)"
            let content = UNMutableNotificationContent()

            switch alert.kind {
            case .prayer:
                if allowTimeSensitive {
                    content.interruptionLevel = .timeSensitive
                }
                let prayer = alert.prayer ?? .fajr
                let prayerName = localizer.string(prayer.stringKey, lang: lang)
                let clock = TimeFormatter.formatTime(
                    alert.fireDate,
                    timeZone: place.timeZone,
                    hourFormat: settings.hourFormat,
                    numeralSystem: settings.numeralSystem,
                    lang: lang
                )
                content.title = prayerName
                content.body = "\(localizer.string("azan_time_now", lang: lang))\(sep)\(clock)"
                content.categoryIdentifier = Self.categoryId
                content.userInfo = [
                    "kind": "prayer",
                    "prayer": prayer.rawValue,
                    "prayerTimeMs": Int64(alert.fireDate.timeIntervalSince1970 * 1000)
                ]
                if isSilent {
                    content.sound = nil
                } else if let soundFile = alert.soundFileName {
                    content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundFile))
                } else {
                    content.sound = .default
                }

            case .prePrayer:
                let prayer = alert.prayer ?? .fajr
                let prayerName = localizer.string(prayer.stringKey, lang: lang)
                let leadMins = FajrWakeUp.noticeMinutes(
                    prayer: prayer,
                    reminderMinutes: settings.prePrayerReminderMinutes,
                    wakeUpOn: settings.fajrWakeUpEnabled && isFullAzan
                )
                let mins = DigitFormatter.localizeDigits(
                    String(max(1, leadMins)),
                    numeralSystem: settings.numeralSystem,
                    lang: lang
                )
                let clock = TimeFormatter.formatTime(
                    alert.prayerTime ?? alert.fireDate,
                    timeZone: place.timeZone,
                    hourFormat: settings.hourFormat,
                    numeralSystem: settings.numeralSystem,
                    lang: lang
                )
                content.title = localizer.plural("pre_prayer_notification_title", count: max(1, leadMins), lang: lang, prayerName, mins)
                content.body = localizer.format("pre_prayer_notification_body", lang: lang, clock)
                let isFajrBilalNotice = prayer == .fajr && settings.fajrWakeUpEnabled && isFullAzan
                if isFajrBilalNotice {
                    content.categoryIdentifier = Self.preFajrCategoryId
                    let fajrMs = Int64((alert.prayerTime ?? alert.fireDate).timeIntervalSince1970 * 1000)
                    content.userInfo = ["kind": "pre_prayer", "prayer": prayer.rawValue, "prayerTimeMs": fajrMs]
                    content.sound = settings.prePrayerReminderMinutes == 0 ? nil : (isSilent ? nil : .default)
                } else {
                    content.userInfo = ["kind": "pre_prayer", "prayer": prayer.rawValue]
                    content.sound = isSilent ? nil : .default
                }

            case .suggested(let remId):
                content.title = localizer.string(Self.suggestedTitleKey(for: remId), lang: lang)
                content.body = localizer.string(Self.suggestedDescKey(for: remId), lang: lang)
                content.sound = .default

            case .custom:
                content.title = alert.titleKey.isEmpty ? localizer.string("settings_reminders", lang: lang) : alert.titleKey
                content.body = localizer.string("app_name", lang: lang)
                content.sound = .default
            }

            // Include .calendar and .timeZone so iOS fires at the exact instant even if place.timeZone != device timeZone.
            let comps = cal.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: alert.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
            if await addNotificationSafely(request, to: center) {
                scheduledIds.insert(reqId)
                if alert.kind == .prayer {
                    prayerDates.append(alert.fireDate)
                }
            }
        }

        // Remove only stale IDs AFTER new requests are registered so pending alerts are never lost on interruption.
        let toRemove = Array(existingSirajIds.subtracting(scheduledIds))
        if !toRemove.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: toRemove)
        }

        scheduledPrayerCount = prayerDates.count
        nextScheduledPrayerDate = prayerDates.min()
        scheduleBackgroundRefresh()
    }

    private func addNotificationSafely(_ request: UNNotificationRequest, to center: UNUserNotificationCenter) async -> Bool {
        do {
            try await center.add(request)
            return true
        } catch {
            guard let copy = request.content.mutableCopy() as? UNMutableNotificationContent else {
                return false
            }
            if copy.interruptionLevel == .timeSensitive {
                copy.interruptionLevel = .active
                let activeReq = UNNotificationRequest(identifier: request.identifier, content: copy, trigger: request.trigger)
                if (try? await center.add(activeReq)) != nil {
                    return true
                }
            }
            if copy.sound != nil && copy.sound != .default {
                copy.sound = .default
                let defaultSoundReq = UNNotificationRequest(identifier: request.identifier, content: copy, trigger: request.trigger)
                if (try? await center.add(defaultSoundReq)) != nil {
                    return true
                }
            }
            return false
        }
    }

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 12 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func deliverOpen(_ prayer: PrayerType) {
        if let handler = onOpenPrayerAlert {
            handler(prayer)
        } else {
            pendingOpenedPrayer = prayer
        }
    }

    private func resolvedShouldOpen(for prayer: PrayerType, isTest: Bool, explicitOpenAction: Bool) -> Bool {
        if explicitOpenAction || isTest { return true }
        if let handler = shouldOpenAdhanScreen {
            return handler(prayer)
        }
        // Cold launch before wireServices() runs: read persisted settings directly instead of dropping the alert.
        let appGroup = Bundle.main.object(forInfoDictionaryKey: "SirajAppGroupID") as? String
        let saved = UserDataStore(appGroupId: appGroup).loadSettings()
        let isAzan = saved.azanReminderType.lowercased() == "azan"
        if prayer == .fajr && saved.fajrWakeUpEnabled && isAzan { return true }
        return saved.isAdhanScreenEnabled && isAzan
    }

    private func persistFajrAwake(_ millis: Int64) {
        if let handler = onMarkFajrAwake {
            handler(millis)
        } else {
            let appGroup = Bundle.main.object(forInfoDictionaryKey: "SirajAppGroupID") as? String
            let store = UserDataStore(appGroupId: appGroup)
            var saved = store.loadSettings()
            saved.fajrAwakeForMillis = millis
            store.saveSettings(saved)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let info = notification.request.content.userInfo
        if (info["kind"] as? String) == "background_work" {
            let state = info["state"] as? String ?? ""
            if state == "progress" {
                // Keep progress silently updated in Notification Center without dropping banners while active in the app.
                return [.list]
            }
            return [.banner, .sound, .list]
        }
        let isPrePrayer = (info["kind"] as? String) == "pre_prayer"
        let rawPrayer = info["prayer"] as? String
        let isTest = info["isTest"] as? Bool ?? false
        if !isPrePrayer, let rawPrayer, let prayer = PrayerType(rawValue: rawPrayer), prayer != .sunrise {
            let refDate: Date = {
                if let ms = (info["prayerTimeMs"] as? Int64) ?? (info["prayerTimeMs"] as? NSNumber)?.int64Value {
                    return Date(timeIntervalSince1970: Double(ms) / 1000.0)
                }
                return Date()
            }()
            let openScreen = await MainActor.run {
                self.resolvedShouldOpen(for: prayer, isTest: isTest, explicitOpenAction: false)
            }
            if openScreen {
                let claimed = await MainActor.run {
                    isTest || self.claimDelivery(for: prayer, referenceDate: refDate)
                }
                if claimed {
                    await MainActor.run { self.deliverOpen(prayer) }
                }
                return [.banner, .list]
            }
            // Foreground prayer watcher may already be playing full adhan without opening the full-screen alert.
            let alreadyHandledInForeground = await MainActor.run {
                !isTest && self.hasClaimedDelivery(for: prayer, referenceDate: refDate)
            }
            if alreadyHandledInForeground {
                return [.banner, .list]
            }
        }
        return [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == Self.dismissActionId {
            await MainActor.run { self.onDismissAlert?() }
            return
        }
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == Self.cancelWorkActionId {
            if let workId = info["workId"] as? String, !workId.isEmpty {
                await MainActor.run {
                    SirajBackgroundWorkNotifier.shared.handleCancelAction(workId: workId)
                }
            }
            return
        }
        if (info["kind"] as? String) == "background_work" {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
               let route = info["route"] as? String, !route.isEmpty {
                await MainActor.run {
                    if let handler = self.onOpenBackgroundWorkRoute {
                        handler(route)
                    } else {
                        self.pendingWorkRoute = route
                    }
                }
            }
            return
        }
        if response.actionIdentifier == Self.markAwakeActionId {
            let fajrMs = (info["prayerTimeMs"] as? Int64)
                ?? (info["prayerTimeMs"] as? NSNumber)?.int64Value
                ?? Int64(Date().timeIntervalSince1970 * 1000)
            await MainActor.run { self.persistFajrAwake(fajrMs) }
            return
        }
        let isPrePrayer = (info["kind"] as? String) == "pre_prayer"
        if !isPrePrayer, let rawPrayer = info["prayer"] as? String,
           let prayer = PrayerType(rawValue: rawPrayer), prayer != .sunrise {
            let isTest = info["isTest"] as? Bool ?? false
            let explicitOpen = response.actionIdentifier == Self.openActionId || response.actionIdentifier == UNNotificationDefaultActionIdentifier
            let openScreen = await MainActor.run {
                self.resolvedShouldOpen(for: prayer, isTest: isTest, explicitOpenAction: explicitOpen)
            }
            if openScreen {
                await MainActor.run { self.deliverOpen(prayer) }
            }
        }
    }

    static func suggestedTitleKey(for id: String) -> String {
        switch id {
        case "duha": return "reminders_duha_title"
        case "qiyam": return "reminders_qiyam_title"
        case "surat_kahf": return "reminders_kahf_title"
        case "morning_azkar": return "reminders_morning_azkar_title"
        case "evening_azkar": return "reminders_evening_azkar_title"
        case "fasting_days": return "reminders_fasting_days_title"
        case "daily_reading": return "reminders_daily_reading_title"
        case "verse_day": return "reminders_verse_day_title"
        default: return "settings_reminders"
        }
    }

    static func suggestedDescKey(for id: String) -> String {
        switch id {
        case "duha": return "reminders_duha_desc"
        case "qiyam": return "reminders_qiyam_desc"
        case "surat_kahf": return "reminders_kahf_desc"
        case "morning_azkar": return "reminders_morning_azkar_desc"
        case "evening_azkar": return "reminders_evening_azkar_desc"
        case "fasting_days": return "reminders_fasting_days_desc"
        case "daily_reading": return "reminders_daily_reading_desc"
        case "verse_day": return "reminders_verse_day_desc"
        default: return "app_name"
        }
    }
}

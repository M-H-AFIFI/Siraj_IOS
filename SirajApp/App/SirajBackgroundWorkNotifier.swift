import Foundation
import UserNotifications

@MainActor
final class SirajBackgroundWorkNotifier {
    static let shared = SirajBackgroundWorkNotifier()

    private struct ThrottleState {
        var lastDate: Date
        var lastPercent: Int
        var lastStage: String
    }

    private var cancelHandlers: [String: @MainActor () -> Void] = [:]
    private var throttleStates: [String: ThrottleState] = [:]

    private init() {}

    func ensurePermissionIfNeeded() {
        Task { @MainActor in
            _ = await AdhanNotificationScheduler.shared.requestAuthorizationIfNeeded()
        }
    }

    func registerCancel(workId: String, handler: @escaping @MainActor () -> Void) {
        cancelHandlers[workId] = handler
    }

    func postProgress(
        workId: String,
        title: String,
        body: String,
        percent: Int?,
        stageKey: String = "",
        route: String = "quran",
        force: Bool = false
    ) {
        let now = Date()
        let pct = percent ?? -1
        if !force, let prev = throttleStates[workId] {
            let stageChanged = prev.lastStage != stageKey
            let pctJumped = pct >= 0 && (prev.lastPercent < 0 || abs(pct - prev.lastPercent) >= 8)
            let timeElapsed = now.timeIntervalSince(prev.lastDate) >= 3.0
            if !stageChanged && !pctJumped && !timeElapsed {
                return
            }
        }
        throttleStates[workId] = ThrottleState(lastDate: now, lastPercent: pct, lastStage: stageKey)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil
        content.interruptionLevel = .passive
        content.relevanceScore = 0.8
        content.threadIdentifier = "siraj.work"
        content.categoryIdentifier = AdhanNotificationScheduler.backgroundWorkCategoryId
        content.userInfo = [
            "kind": "background_work",
            "state": "progress",
            "workId": workId,
            "route": route
        ]

        let req = UNNotificationRequest(identifier: notificationId(for: workId), content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    func postCompleted(workId: String, title: String, body: String, route: String = "quran") {
        cancelHandlers.removeValue(forKey: workId)
        throttleStates.removeValue(forKey: workId)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .active
        content.threadIdentifier = "siraj.work"
        content.userInfo = [
            "kind": "background_work",
            "state": "done",
            "workId": workId,
            "route": route
        ]

        let req = UNNotificationRequest(identifier: notificationId(for: workId), content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    func postFailed(workId: String, title: String, body: String, route: String = "quran") {
        cancelHandlers.removeValue(forKey: workId)
        throttleStates.removeValue(forKey: workId)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .active
        content.threadIdentifier = "siraj.work"
        content.userInfo = [
            "kind": "background_work",
            "state": "failed",
            "workId": workId,
            "route": route
        ]

        let req = UNNotificationRequest(identifier: notificationId(for: workId), content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    func clear(workId: String) {
        cancelHandlers.removeValue(forKey: workId)
        throttleStates.removeValue(forKey: workId)
        let id = notificationId(for: workId)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    func handleCancelAction(workId: String) {
        if let handler = cancelHandlers.removeValue(forKey: workId) {
            handler()
        } else {
            cancelFallbackDownloader(workId: workId)
        }
        clear(workId: workId)
    }

    private func cancelFallbackDownloader(workId: String) {
        switch workId {
        case "quran_pack":
            SirajBackgroundDownloader.shared.cancelGroup("quran-pack")
        case "tajweed_fonts":
            SirajBackgroundDownloader.shared.cancel(id: "quran-pack/quran-page-fonts-v4.zip")
        case "quran_v1_fonts":
            SirajBackgroundDownloader.shared.cancel(id: "quran-pack/quran-page-fonts.zip")
        case "quran_video":
            SirajBackgroundDownloader.shared.cancelGroup("video-ayah")
        case "quran_audio":
            let records = SirajBackgroundDownloader.shared.activeRecordsSnapshot()
            for rec in records where rec.id.hasPrefix("surah/") || rec.groupId?.hasPrefix("audio/") == true {
                SirajBackgroundDownloader.shared.cancel(id: rec.id)
            }
        default:
            if workId.hasPrefix("tafsir.") {
                let edition = String(workId.dropFirst("tafsir.".count))
                SirajBackgroundDownloader.shared.cancel(id: "tafsir/\(edition)")
            } else if workId.hasPrefix("adhan.") {
                let voiceId = String(workId.dropFirst("adhan.".count))
                SirajBackgroundDownloader.shared.cancel(id: "adhan/\(voiceId)")
            }
        }
    }

    private func notificationId(for workId: String) -> String {
        "siraj.work.\(workId)"
    }
}

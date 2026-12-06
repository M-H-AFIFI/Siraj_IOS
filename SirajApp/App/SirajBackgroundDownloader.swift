import Foundation
import UIKit

struct BackgroundDownloadRecord: Codable, Sendable {
    let id: String
    let groupId: String?
    let urls: [String]
    var attemptIndex: Int
    let destinationPath: String
    let minBytes: Int64
}

enum BackgroundDownloadEvent: Sendable {
    case progress(id: String, groupId: String?, received: Int64, expected: Int64)
    case completed(id: String, groupId: String?, destination: URL)
    case failed(id: String, groupId: String?, message: String, wasCancelled: Bool)
}

@MainActor
private final class BackgroundTaskToken {
    private var id: UIBackgroundTaskIdentifier = .invalid

    func begin(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            Task { @MainActor in
                self?.end()
            }
        }
    }

    func end() {
        guard id != .invalid else { return }
        let current = id
        id = .invalid
        UIApplication.shared.endBackgroundTask(current)
    }
}

enum SirajBackgroundTask {
    static func run<T>(name: String, _ work: () async throws -> T) async rethrows -> T {
        let token = await MainActor.run {
            let t = BackgroundTaskToken()
            t.begin(name: name)
            return t
        }
        defer {
            Task { @MainActor in
                token.end()
            }
        }
        return try await work()
    }
}

/// Shared background URLSession downloader so Quran packs, fonts, tafsir, audio, and adhan files
/// continue downloading cleanly when the user leaves Siraj or locks the screen.
final class SirajBackgroundDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = SirajBackgroundDownloader()

    let sessionIdentifier: String
    let stagingDirectory: URL

    private let manifestURL: URL
    private let lock = NSLock()
    private let delegateQueue: OperationQueue
    private var records: [String: BackgroundDownloadRecord] = [:]
    private var continuations: [String: [CheckedContinuation<URL, Error>]] = [:]
    private var progressHandlers: [String: [@Sendable (Int64, Int64) -> Void]] = [:]
    private var observers: [UUID: @Sendable (BackgroundDownloadEvent) -> Void] = [:]
    private var systemCompletionHandlers: [String: () -> Void] = [:]
    private var validationErrors: [Int: Error] = [:]
    private var _session: URLSession?

    private override init() {
        let bundleId = Bundle.main.bundleIdentifier ?? "com.siiraj.app"
        self.sessionIdentifier = "\(bundleId).background-downloads"

        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = appSupport.appendingPathComponent("SirajDownloads", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.stagingDirectory = dir
        self.manifestURL = dir.appendingPathComponent("manifest.json")

        let q = OperationQueue()
        q.name = "com.siiraj.background-downloads.delegate"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .utility
        self.delegateQueue = q

        super.init()

        self.records = Self.loadManifest(from: manifestURL)
    }

    private var session: URLSession {
        lock.lock()
        if let existing = _session {
            lock.unlock()
            return existing
        }
        let config = URLSessionConfiguration.background(withIdentifier: sessionIdentifier)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.allowsCellularAccess = true
        config.waitsForConnectivity = true
        config.shouldUseExtendedBackgroundIdleMode = true
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60 * 60 * 6
        config.httpMaximumConnectionsPerHost = 4
        let created = URLSession(configuration: config, delegate: self, delegateQueue: delegateQueue)
        _session = created
        lock.unlock()
        return created
    }

    func activateAtLaunch() {
        let sess = session
        sess.getAllTasks { [weak self] tasks in
            guard let self else { return }
            let liveIds = Set(tasks.compactMap(\.taskDescription))
            self.lock.lock()
            let staleIds = self.records.keys.filter { !liveIds.contains($0) }
            for id in staleIds {
                self.records.removeValue(forKey: id)
            }
            if !staleIds.isEmpty {
                self.saveManifestLocked()
            }
            self.lock.unlock()
        }
    }

    func handleBackgroundEvents(identifier: String, completionHandler: @escaping () -> Void) {
        lock.lock()
        systemCompletionHandlers[identifier] = completionHandler
        lock.unlock()
        _ = session
    }

    @discardableResult
    func addObserver(_ handler: @escaping @Sendable (BackgroundDownloadEvent) -> Void) -> UUID {
        let token = UUID()
        lock.lock()
        observers[token] = handler
        lock.unlock()
        return token
    }

    func removeObserver(_ token: UUID) {
        lock.lock()
        observers.removeValue(forKey: token)
        lock.unlock()
    }

    func activeRecordsSnapshot() -> [BackgroundDownloadRecord] {
        lock.lock()
        let copy = Array(records.values)
        lock.unlock()
        return copy
    }

    func hasActiveTask(id: String) -> Bool {
        lock.lock()
        let exists = records[id] != nil
        lock.unlock()
        return exists
    }

    func enqueue(
        id: String,
        groupId: String? = nil,
        urls: [String],
        destination: URL,
        minBytes: Int64 = 1
    ) {
        let validURLs = urls.filter { URL(string: $0) != nil }
        guard !validURLs.isEmpty else { return }

        lock.lock()
        if records[id] != nil {
            lock.unlock()
            return
        }
        let rec = BackgroundDownloadRecord(
            id: id,
            groupId: groupId,
            urls: validURLs,
            attemptIndex: 0,
            destinationPath: destination.path,
            minBytes: minBytes
        )
        records[id] = rec
        saveManifestLocked()
        lock.unlock()

        startTask(for: rec)
    }

    func download(
        id: String,
        groupId: String? = nil,
        urls: [String],
        destination: URL,
        minBytes: Int64 = 1,
        onProgress: (@Sendable (Int64, Int64) -> Void)? = nil
    ) async throws -> URL {
        let validURLs = urls.filter { URL(string: $0) != nil }
        guard !validURLs.isEmpty else {
            throw NSError(domain: "SirajDownload", code: -10, userInfo: [NSLocalizedDescriptionKey: "No valid download URL"])
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                if Task.isCancelled {
                    cont.resume(throwing: CancellationError())
                    return
                }
                var recordToStart: BackgroundDownloadRecord?
                lock.lock()
                continuations[id, default: []].append(cont)
                if let onProgress {
                    progressHandlers[id, default: []].append(onProgress)
                }
                if records[id] == nil {
                    let rec = BackgroundDownloadRecord(
                        id: id,
                        groupId: groupId,
                        urls: validURLs,
                        attemptIndex: 0,
                        destinationPath: destination.path,
                        minBytes: minBytes
                    )
                    records[id] = rec
                    saveManifestLocked()
                    recordToStart = rec
                }
                lock.unlock()

                if let recordToStart {
                    startTask(for: recordToStart)
                }
            }
        } onCancel: {
            self.cancel(id: id)
        }
    }

    func cancel(id: String) {
        lock.lock()
        let removed = records.removeValue(forKey: id)
        let waiters = continuations.removeValue(forKey: id) ?? []
        progressHandlers.removeValue(forKey: id)
        let obs = Array(observers.values)
        if removed != nil {
            saveManifestLocked()
        }
        lock.unlock()

        session.getAllTasks { tasks in
            for t in tasks where t.taskDescription == id {
                t.cancel()
            }
        }

        for w in waiters {
            w.resume(throwing: CancellationError())
        }
        if let removed {
            for o in obs {
                o(.failed(id: id, groupId: removed.groupId, message: "Cancelled", wasCancelled: true))
            }
        }
    }

    func cancelGroup(_ groupId: String) {
        lock.lock()
        let matchingIds = records.values.filter { $0.groupId == groupId }.map(\.id)
        var allWaiters: [CheckedContinuation<URL, Error>] = []
        for id in matchingIds {
            records.removeValue(forKey: id)
            allWaiters.append(contentsOf: continuations.removeValue(forKey: id) ?? [])
            progressHandlers.removeValue(forKey: id)
        }
        let obs = Array(observers.values)
        if !matchingIds.isEmpty {
            saveManifestLocked()
        }
        lock.unlock()

        let idSet = Set(matchingIds)
        if !idSet.isEmpty {
            session.getAllTasks { tasks in
                for t in tasks where t.taskDescription.map({ idSet.contains($0) }) == true {
                    t.cancel()
                }
            }
        }

        for w in allWaiters {
            w.resume(throwing: CancellationError())
        }
        for id in matchingIds {
            for o in obs {
                o(.failed(id: id, groupId: groupId, message: "Cancelled", wasCancelled: true))
            }
        }
    }

    private func startTask(for record: BackgroundDownloadRecord) {
        guard record.attemptIndex >= 0,
              record.attemptIndex < record.urls.count,
              let url = URL(string: record.urls[record.attemptIndex]) else {
            finishFailure(id: record.id, error: NSError(domain: "SirajDownload", code: -11, userInfo: [NSLocalizedDescriptionKey: "Invalid mirror URL"]), wasCancelled: false)
            return
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let task = session.downloadTask(with: request)
        task.taskDescription = record.id
        task.resume()
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let id = downloadTask.taskDescription else { return }
        lock.lock()
        let groupId = records[id]?.groupId
        let handlers = progressHandlers[id] ?? []
        let obs = Array(observers.values)
        lock.unlock()

        for h in handlers {
            h(totalBytesWritten, totalBytesExpectedToWrite)
        }
        for o in obs {
            o(.progress(id: id, groupId: groupId, received: totalBytesWritten, expected: totalBytesExpectedToWrite))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }

        lock.lock()
        let record = records[id]
        lock.unlock()
        guard let record else { return }

        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let err = NSError(domain: "SirajDownload", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            lock.lock()
            validationErrors[downloadTask.taskIdentifier] = err
            lock.unlock()
            return
        }

        let fm = FileManager.default
        let size = (try? fm.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value ?? 0
        if size < record.minBytes {
            let err = NSError(domain: "SirajDownload", code: -12, userInfo: [NSLocalizedDescriptionKey: "Downloaded file incomplete"])
            lock.lock()
            validationErrors[downloadTask.taskIdentifier] = err
            lock.unlock()
            return
        }

        let destination = URL(fileURLWithPath: record.destinationPath)
        do {
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            // Move synchronously before returning because iOS deletes `location` immediately after this callback.
            try fm.moveItem(at: location, to: destination)
            finishSuccess(id: id, destination: destination)
        } catch {
            lock.lock()
            validationErrors[downloadTask.taskIdentifier] = error
            lock.unlock()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }

        lock.lock()
        let validationErr = validationErrors.removeValue(forKey: task.taskIdentifier)
        let currentRecord = records[id]
        lock.unlock()

        let effectiveError = error ?? validationErr
        guard let effectiveError else {
            // If didFinishDownloadingTo already succeeded, currentRecord is already cleared.
            return
        }

        let nsErr = effectiveError as NSError
        let wasCancelled = nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled
        if wasCancelled {
            finishFailure(id: id, error: CancellationError(), wasCancelled: true)
            return
        }

        if var rec = currentRecord, rec.attemptIndex + 1 < rec.urls.count {
            rec.attemptIndex += 1
            lock.lock()
            records[id] = rec
            saveManifestLocked()
            lock.unlock()
            startTask(for: rec)
            return
        }

        finishFailure(id: id, error: effectiveError, wasCancelled: false)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let id = session.configuration.identifier ?? sessionIdentifier
        lock.lock()
        let handler = systemCompletionHandlers.removeValue(forKey: id)
        lock.unlock()
        if let handler {
            DispatchQueue.main.async {
                handler()
            }
        }
    }

    private func finishSuccess(id: String, destination: URL) {
        lock.lock()
        let removed = records.removeValue(forKey: id)
        let waiters = continuations.removeValue(forKey: id) ?? []
        progressHandlers.removeValue(forKey: id)
        let obs = Array(observers.values)
        if removed != nil {
            saveManifestLocked()
        }
        lock.unlock()

        for w in waiters {
            w.resume(returning: destination)
        }
        for o in obs {
            o(.completed(id: id, groupId: removed?.groupId, destination: destination))
        }
    }

    private func finishFailure(id: String, error: Error, wasCancelled: Bool) {
        lock.lock()
        let removed = records.removeValue(forKey: id)
        let waiters = continuations.removeValue(forKey: id) ?? []
        progressHandlers.removeValue(forKey: id)
        let obs = Array(observers.values)
        if removed != nil {
            saveManifestLocked()
        }
        lock.unlock()

        for w in waiters {
            w.resume(throwing: error)
        }
        if removed != nil || !waiters.isEmpty {
            for o in obs {
                o(.failed(id: id, groupId: removed?.groupId, message: error.localizedDescription, wasCancelled: wasCancelled))
            }
        }
    }

    private func saveManifestLocked() {
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: manifestURL, options: .atomic)
        }
    }

    private static func loadManifest(from url: URL) -> [String: BackgroundDownloadRecord] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: BackgroundDownloadRecord].self, from: data) else {
            return [:]
        }
        return decoded
    }
}

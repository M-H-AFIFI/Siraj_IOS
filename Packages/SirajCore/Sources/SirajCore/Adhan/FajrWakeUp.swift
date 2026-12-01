import Foundation

public enum FajrWakeUp {
    public static let questionOptions: [Int] = [3, 5, 7]
    public static let defaultQuestions = 3
    public static let maxRingingMs: Int64 = 30 * 60_000
    public static let repeatGapMs: Int64 = 3_000
    public static let awakeNoticeMinutes = 30
    public static let awakeWindowMs: Int64 = 2 * 60 * 60_000

    public static func normalizeQuestions(_ count: Int) -> Int {
        questionOptions.contains(count) ? count : defaultQuestions
    }

    public static func noticeMinutes(prayer: PrayerType, reminderMinutes: Int, wakeUpOn: Bool) -> Int {
        let chosen = PrePrayerReminder.normalize(reminderMinutes)
        if chosen != PrePrayerReminder.off {
            return chosen
        }
        if prayer == .fajr && wakeUpOn {
            return awakeNoticeMinutes
        }
        return PrePrayerReminder.off
    }

    public static func isAwake(awakeForMillis: Int64, nowMillis: Int64) -> Bool {
        awakeForMillis > 0 && abs(nowMillis - awakeForMillis) <= awakeWindowMs
    }

    public static func questionsFor(
        prayer: PrayerType,
        wakeUpOn: Bool,
        questionCount: Int,
        awakeForMillis: Int64,
        nowMillis: Int64
    ) -> Int {
        guard wakeUpOn, prayer == .fajr, !isAwake(awakeForMillis: awakeForMillis, nowMillis: nowMillis) else {
            return 0
        }
        return normalizeQuestions(questionCount)
    }
}

public struct WakeQuestion: Sendable, Equatable, Identifiable {
    public let id: String
    public let question: String
    public let answers: [String]
    public let correct: Int

    public init(id: String, question: String, answers: [String], correct: Int) {
        self.id = id
        self.question = question
        self.answers = answers
        self.correct = correct
    }
}

public enum WakeQuestions {
    private struct RawQuestion: Decodable {
        let id: String
        let prompt: String
        let answer: String
        let wrong: [String]
    }

    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        init(seed: UInt64) {
            self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    public static func parseJSON(
        _ data: Data,
        language: String,
        seed: UInt64,
        localize: (String) -> String = { $0 }
    ) -> [WakeQuestion] {
        guard let map = try? JSONDecoder().decode([String: [RawQuestion]].self, from: data) else {
            return []
        }
        let base = SirajLocalizer.baseLanguage(language)
        let rawList = map[base] ?? map["en"] ?? []
        var rng = SeededGenerator(seed: seed)
        let shuffledEntries = rawList.filter { !$0.wrong.isEmpty }.shuffled(using: &rng)
        return shuffledEntries.compactMap { item in
            let right = localize(item.answer)
            let choices = ([item.answer] + item.wrong).map(localize).shuffled(using: &rng)
            guard let correctIdx = choices.firstIndex(of: right) else { return nil }
            return WakeQuestion(
                id: item.id,
                question: localize(item.prompt),
                answers: choices,
                correct: correctIdx
            )
        }
    }

    public static func at(_ deck: [WakeQuestion], index: Int) -> WakeQuestion? {
        guard !deck.isEmpty else { return nil }
        let mod = ((index % deck.count) + deck.count) % deck.count
        return deck[mod]
    }
}

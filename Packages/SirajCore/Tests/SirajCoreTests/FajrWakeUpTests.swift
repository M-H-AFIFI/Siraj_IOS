import Foundation
import XCTest
@testable import SirajCore

final class FajrWakeUpTests: XCTestCase {
    func testNormalizeAndQuestionsFor() {
        XCTAssertEqual(FajrWakeUp.normalizeQuestions(3), 3)
        XCTAssertEqual(FajrWakeUp.normalizeQuestions(5), 5)
        XCTAssertEqual(FajrWakeUp.normalizeQuestions(7), 7)
        XCTAssertEqual(FajrWakeUp.normalizeQuestions(99), 3)

        let fajrMs: Int64 = 1_750_000_000_000
        XCTAssertEqual(FajrWakeUp.questionsFor(prayer: .fajr, wakeUpOn: true, questionCount: 5, awakeForMillis: 0, nowMillis: fajrMs), 5)
        XCTAssertEqual(FajrWakeUp.questionsFor(prayer: .dhuhr, wakeUpOn: true, questionCount: 5, awakeForMillis: 0, nowMillis: fajrMs), 0)
        XCTAssertEqual(FajrWakeUp.questionsFor(prayer: .fajr, wakeUpOn: false, questionCount: 5, awakeForMillis: 0, nowMillis: fajrMs), 0)
        XCTAssertEqual(FajrWakeUp.questionsFor(prayer: .fajr, wakeUpOn: true, questionCount: 5, awakeForMillis: fajrMs, nowMillis: fajrMs + 60_000), 0)
        XCTAssertEqual(FajrWakeUp.questionsFor(prayer: .fajr, wakeUpOn: true, questionCount: 5, awakeForMillis: fajrMs, nowMillis: fajrMs + 24 * 3600 * 1000), 5)
    }

    func testNoticeMinutesFallsBackTo30MinForFajrBilal() {
        XCTAssertEqual(FajrWakeUp.noticeMinutes(prayer: .fajr, reminderMinutes: 0, wakeUpOn: true), 30)
        XCTAssertEqual(FajrWakeUp.noticeMinutes(prayer: .fajr, reminderMinutes: 15, wakeUpOn: true), 15)
        XCTAssertEqual(FajrWakeUp.noticeMinutes(prayer: .dhuhr, reminderMinutes: 0, wakeUpOn: true), 0)
        XCTAssertEqual(FajrWakeUp.noticeMinutes(prayer: .fajr, reminderMinutes: 0, wakeUpOn: false), 0)
    }

    func testWakeQuestionsParseAndWrap() {
        let json = """
        {
          "en": [
            {"id": "q1", "prompt": "How many prayers?", "answer": "Five", "wrong": ["Three", "Seven"]},
            {"id": "q2", "prompt": "Before sunrise?", "answer": "Fajr", "wrong": ["Isha", "Asr"]}
          ]
        }
        """.data(using: .utf8)!
        let deck = WakeQuestions.parseJSON(json, language: "en", seed: 42)
        XCTAssertEqual(deck.count, 2)
        for q in deck {
            XCTAssertEqual(q.answers.count, 3)
            XCTAssertTrue(q.correct >= 0 && q.correct < q.answers.count)
        }
        XCTAssertEqual(WakeQuestions.at(deck, index: 0), WakeQuestions.at(deck, index: 2))
    }
}

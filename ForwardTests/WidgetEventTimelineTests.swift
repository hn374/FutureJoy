import Foundation
import XCTest
@testable import Forward

final class WidgetEventTimelineTests: XCTestCase {
    func testTodayAndFourthEventRollOverAtMidnightAcrossSpringDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 23)))
        let dates = try (0...3).map { offset in
            try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)))
        }
        let events = dates.enumerated().map { index, date in
            WidgetEvent(id: UUID(), title: "Event \(index + 1)", emoji: "🎉", date: date)
        }
        let timeline = WidgetEventTimeline.make(snapshot: WidgetEventSnapshot(events: Array(events.reversed())),
                                                now: now, calendar: calendar)
        XCTAssertEqual(timeline.entries.first?.events?.map(\.days), [0, 1, 2])
        XCTAssertEqual(timeline.entries[1].date, dates[1])
        XCTAssertEqual(timeline.entries[1].events?.map(\.event.title), ["Event 2", "Event 3", "Event 4"])
        XCTAssertEqual(timeline.entries[2].date.timeIntervalSince(timeline.entries[1].date), 23 * 3_600)
        XCTAssertEqual(timeline.entries[4].events, [])
        XCTAssertEqual(timeline.entries.count, 8)
        let lastDate = timeline.entries[7].date
        let expires = try XCTUnwrap(calendar.dateInterval(of: .day, for: lastDate)).end
        XCTAssertGreaterThan(timeline.refreshAfter, lastDate)
        XCTAssertLessThan(timeline.refreshAfter, expires)
    }

    func testNextDayWhenDSTSkipsLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 9, day: 5, hour: 12)))
        let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 9, day: 6)))
        let event = WidgetEvent(id: UUID(), title: "Concert", emoji: "🎸", date: midnight)
        let timeline = WidgetEventTimeline.make(
            snapshot: WidgetEventSnapshot(events: [event]), now: now, calendar: calendar
        )
        XCTAssertEqual(timeline.entries.first?.events?.first?.days, 1)
        XCTAssertEqual(timeline.entries[1].date, midnight)
        XCTAssertEqual(timeline.entries[1].events?.first?.days, 0)
        XCTAssertEqual(calendar.component(.hour, from: timeline.refreshAfter), 12)
    }

    func testYearRolloverAndRetryOfUnavailableSnapshot() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 22)))
        let newYear = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let snapshot = WidgetEventSnapshot(events: [WidgetEvent(id: UUID(), title: "New Year", emoji: "🎆", date: newYear)])
        let unavailable = WidgetEventTimeline.make(snapshot: nil, now: now, calendar: calendar)
        XCTAssertEqual(unavailable.entries.count, 1)
        XCTAssertNil(unavailable.entries[0].events)
        XCTAssertEqual(unavailable.refreshAfter, now.addingTimeInterval(900))
        let available = WidgetEventTimeline.make(snapshot: snapshot, now: unavailable.refreshAfter, calendar: calendar)
        XCTAssertEqual(available.entries.first?.events?.first?.days, 1)
        XCTAssertEqual(available.entries[1].date, newYear)
        XCTAssertEqual(available.entries[1].events?.first?.days, 0)
    }
}

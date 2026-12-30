import Foundation

nonisolated struct WidgetEventCountdown: Equatable, Sendable {
    let event: WidgetEvent
    let days: Int
}

nonisolated struct WidgetEventTimeline: Sendable {
    struct Entry: Sendable {
        let date: Date
        let events: [WidgetEventCountdown]?
    }

    let entries: [Entry]
    let refreshAfter: Date

    static func make(snapshot: WidgetEventSnapshot?, now: Date, calendar: Calendar) -> Self {
        guard let snapshot else {
            return Self(entries: [Entry(date: now, events: nil)], refreshAfter: now.addingTimeInterval(15 * 60))
        }
        let events = snapshot.events.sorted(by: WidgetEvent.orderedBefore)
        var entries = [entry(at: now, from: events, calendar: calendar)]
        var lastDate = now
        for _ in 0..<7 {
            guard let nextDay = calendar.dateInterval(of: .day, for: lastDate)?.end,
                  nextDay > lastDate else { break }
            entries.append(entry(at: nextDay, from: events, calendar: calendar))
            lastDate = nextDay
        }
        // Request the next timeline while the final day's entry is still current.
        let finalDay = calendar.dateInterval(of: .day, for: lastDate)
        let refreshAfter = lastDate.addingTimeInterval(finalDay.map { $0.duration / 2 } ?? 60 * 60)
        return Self(entries: entries, refreshAfter: refreshAfter)
    }

    private static func entry(at date: Date, from events: [WidgetEvent], calendar: Calendar) -> Entry {
        let start = calendar.startOfDay(for: date)
        let upcoming = events.lazy.drop { $0.date < start }.prefix(3)
        // Some time zones skip midnight. Use local noon to count calendar days
        // even when consecutive dates start at different wall-clock hours.
        let noon = localNoon(on: start, calendar: calendar)
        let countdowns = upcoming.map { event in
            let eventNoon = localNoon(on: event.date, calendar: calendar)
            let days = calendar.dateComponents([.day], from: noon, to: eventNoon).day ?? 0
            return WidgetEventCountdown(event: event, days: days)
        }
        return Entry(date: date, events: Array(countdowns))
    }

    private static func localNoon(on date: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? calendar.startOfDay(for: date)
    }
}

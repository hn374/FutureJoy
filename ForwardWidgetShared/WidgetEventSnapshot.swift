import Foundation

nonisolated struct WidgetEvent: Codable, Equatable, Sendable {
    let id: UUID
    let title: String
    let emoji: String
    let date: Date

    static func orderedBefore(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.date != rhs.date { return lhs.date < rhs.date }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

nonisolated struct WidgetEventSnapshot: Codable, Equatable, Sendable {
    let version: Int
    let events: [WidgetEvent]

    init(events: [WidgetEvent]) {
        version = 1
        self.events = events
    }
}

nonisolated struct WidgetSnapshotStore: Sendable {
    static let groupID = "group.Hoang.Forward.widgets"
    static let nextEventKind = "ForwardNextEvent"
    static let upcomingListKind = "ForwardUpcomingList"

    let url: URL

    static var appGroup: Self? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
            .map { Self(url: $0.appending(path: "UpcomingEvents.json")) }
    }

    func read() -> WidgetEventSnapshot? {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetEventSnapshot.self, from: data),
              snapshot.version == 1 else { return nil }
        return snapshot
    }

    func write(_ snapshot: WidgetEventSnapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    func invalidate() -> Bool {
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }
}

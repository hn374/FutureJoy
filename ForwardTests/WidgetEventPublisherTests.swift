#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftData
import XCTest
@testable import Forward

@MainActor
final class WidgetEventPublisherTests: EventListTestCase {
    func testSuccessfulEventChangesPublishOnlyWidgetFields() async throws {
        let container = try store(count: 0)
        container.mainContext.autosaveEnabled = false
        let url = try makeStoreConfiguration().url.deletingLastPathComponent().appending(path: "Widget.json")
        let snapshot = WidgetSnapshotStore(url: url)
        var reloads = 0
        let publisher = WidgetEventPublisher(container: container, store: snapshot) { reloads += 1 }
        publisher.publish()
        XCTAssertEqual(snapshot.read()?.events, [])
        let model = EventListViewModel(modelContext: container.mainContext)
        let date = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 2, to: .now))
        let concert = try model.addEvent(title: "Concert night", emoji: "🎸", date: date,
                                         location: "Private venue", category: "Private category", notes: "Private notes")
        try await waitForTitles(["Concert night"], in: snapshot)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let records = try XCTUnwrap(raw["events"] as? [[String: Any]])
        XCTAssertEqual(Set(records[0].keys), ["id", "title", "emoji", "date"])
        XCTAssertEqual(snapshot.read()?.events.first?.id, concert.id)

        let originalReloads = reloads
        concert.title = "Unsaved draft"
        publisher.publish()
        XCTAssertEqual(snapshot.read()?.events.first?.title, "Concert night")
        XCTAssertEqual(reloads, originalReloads)
        concert.title = "Concert night"

        try model.saveEdit(EventEdit(title: "Matinee", emoji: "🎭", date: date, location: nil, notes: nil),
                           for: concert)
        try await waitForTitles(["Matinee"], in: snapshot)
        XCTAssertEqual(snapshot.read()?.events.first?.emoji, "🎭")

        let picnic = try model.addEvent(title: "Picnic", emoji: "🧺", date: date.addingTimeInterval(60))
        try await waitForTitles(["Matinee", "Picnic"], in: snapshot)
        model.confirmDelete(concert)
        model.deleteConfirmedEvent(try XCTUnwrap(model.pendingDeletion))
        try await waitForTitles(["Picnic"], in: snapshot)

        model.enterSelectionMode()
        model.toggleSelection(for: picnic)
        model.confirmDeleteSelected()
        model.deleteConfirmedEvent(try XCTUnwrap(model.pendingDeletion))
        try await waitForTitles([], in: snapshot)
        XCTAssertGreaterThan(reloads, originalReloads)
        withExtendedLifetime(publisher) {}
    }

    func testArchivedEventsStayOutAndCorruptSnapshotIsUnavailable() throws {
        let container = try store(count: 0)
        let event = Event(title: "Older event", emoji: "🎉", date: .now)
        event.isArchived = true
        container.mainContext.insert(event)
        try container.mainContext.save()
        let url = try makeStoreConfiguration().url.deletingLastPathComponent().appending(path: "Widget.json")
        let snapshot = WidgetSnapshotStore(url: url)
        let publisher = WidgetEventPublisher(container: container, store: snapshot) {}
        XCTAssertNil(snapshot.read())
        try Data("invalid".utf8).write(to: url)
        XCTAssertNil(snapshot.read())
        publisher.publish()
        XCTAssertEqual(snapshot.read()?.events, [])
    }

    func testWriteFailureAfterDeletionInvalidatesPreviousSnapshot() async throws {
        let container = try store(count: 0)
        let snapshot = WidgetSnapshotStore(
            url: try makeStoreConfiguration().url.deletingLastPathComponent().appending(path: "Widget.json")
        )
        var failWrite = false
        var reloads = 0
        let publisher = WidgetEventPublisher(container: container, store: snapshot, writeSnapshot: { value in
            if failWrite { throw CocoaError(.fileWriteOutOfSpace) }
            try snapshot.write(value)
        }, reload: { reloads += 1 })
        let model = EventListViewModel(modelContext: container.mainContext)
        let event = try model.addEvent(title: "Private event", emoji: "🎉", date: .now)
        try await waitForTitles(["Private event"], in: snapshot)
        let reloadsBeforeDelete = reloads

        failWrite = true
        model.confirmDelete(event)
        model.deleteConfirmedEvent(try XCTUnwrap(model.pendingDeletion))
        for _ in 0..<100 where snapshot.read() != nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(snapshot.read())
        XCTAssertGreaterThan(reloads, reloadsBeforeDelete)
        XCTAssertTrue(try ModelContext(container).fetch(FetchDescriptor<Event>()).isEmpty)

        failWrite = false
        publisher.publish()
        XCTAssertEqual(snapshot.read()?.events, [])
    }

    private func waitForTitles(_ titles: [String], in store: WidgetSnapshotStore) async throws {
        for _ in 0..<100 {
            if store.read()?.events.map(\.title) == titles { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(store.read()?.events.map(\.title), titles)
    }
}
#endif

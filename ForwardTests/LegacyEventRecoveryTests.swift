#if DEBUG && targetEnvironment(simulator)
import SwiftData
import XCTest
@testable import Forward

@MainActor
final class LegacyEventRecoveryTests: EventListTestCase {
    func testMissingLegacyFileIsNotCreated() async throws {
        let url = try makeStoreConfiguration().url
        let reader = LegacyEventRecovery(sourceURL: url)
        XCTAssertFalse(try reader.isPresent())
        XCTAssertThrowsError(try reader.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testEmptyStoreIsDistinctFromReadFailure() async throws {
        let config = try makeStoreConfiguration()
        _ = try ModelContainer(for: Event.self, configurations: config)
        XCTAssertEqual(try LegacyEventRecovery(sourceURL: config.url).load().count, 0)

        let invalid = try makeStoreConfiguration().url
        let data = Data("Unreadable fixture".utf8)
        try data.write(to: invalid)
        XCTAssertThrowsError(try LegacyEventRecovery(sourceURL: invalid).load())
        XCTAssertEqual(try Data(contentsOf: invalid), data)
        XCTAssertThrowsError(try LegacyEventRecovery(sourceURL: invalid.deletingLastPathComponent()).load())
    }

    func testMissingAfterDiscoveryAllowsRetryWhenFileReturns() async throws {
        let config = try makeStoreConfiguration()
        let reader = LegacyEventRecovery(sourceURL: config.url)
        try autoreleasepool {
            let source = try ModelContainer(for: Event.self, configurations: config)
            source.mainContext.insert(Event(title: "On device", emoji: "🍎", date: .now))
            try source.mainContext.save()
        }
        XCTAssertTrue(try reader.isPresent())
        let directory = config.url.deletingLastPathComponent()
        let moved = directory.appendingPathExtension("unavailable")
        try FileManager.default.moveItem(at: directory, to: moved)
        XCTAssertThrowsError(try reader.load())
        try FileManager.default.moveItem(at: moved, to: directory)
        XCTAssertEqual(try reader.load().map(\.title), ["On device"])
    }

    func testDifferentSchemaRemainsReadableByOriginalOwner() async throws {
        let directory = try makeStoreConfiguration().url.deletingLastPathComponent()
        let url = directory.appending(path: SampleDataProfile.typical.storeFilename)
        func sampleIDs() throws -> [UUID] {
            let sample = try SimulatorSampleStore.open(
                directory: directory, reset: false, referenceDate: .now, calendar: .current
            )
            return try sample.mainContext.fetch(FetchDescriptor<Event>()).map(\.id)
        }
        let original = try autoreleasepool { try sampleIDs() }
        XCTAssertThrowsError(try LegacyEventRecovery(sourceURL: url).load())
        XCTAssertEqual(try Set(sampleIDs()), Set(original))
    }

    func testRepeatedReadsPreserveEveryVersion() async throws {
        let config = try makeStoreConfiguration()
        let reader = LegacyEventRecovery(sourceURL: config.url)
        let date = Date(timeIntervalSinceReferenceDate: 10_000)
        let eventIDs = try autoreleasepool {
            let source = try ModelContainer(for: Event.self, configurations: config)
            let first = Event(title: "Picnic", emoji: "🌿", date: date, location: "Park", category: "Food", notes: "Tea")
            let second = Event(title: "Other version", emoji: "🥐", date: date)
            second.id = first.id
            second.isArchived = true
            let third = Event(title: first.title, emoji: "🍏", date: date)
            let rows = [first, second, third]
            for (index, row) in rows.enumerated() {
                row.createdAt = date.addingTimeInterval(Double(index))
                source.mainContext.insert(row)
            }
            try source.mainContext.save()
            let eventIDs = rows.map(\.id)
            let wal = URL(fileURLWithPath: config.url.path + "-wal")
            XCTAssertGreaterThan(try Data(contentsOf: wal).count, 32)
            let snapshots = try reader.load()
            XCTAssertEqual(Set(snapshots.map(\.id)).count, rows.count)
            assertRows(snapshots, eventIDs: eventIDs, date: date)
            return eventIDs
        }
        assertRows(try reader.load(), eventIDs: eventIDs, date: date)
        let reopened = try ModelContainer(for: Event.self, configurations: config)
        let after = try ModelContext(reopened).fetch(FetchDescriptor<Event>())
        assertRows(after.map { LegacyEventSnapshot($0) }, eventIDs: eventIDs, date: date)
    }

    private func assertRows(
        _ rows: [LegacyEventSnapshot], eventIDs: [UUID], date: Date,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let ordered = rows.sorted { $0.createdAt < $1.createdAt }
        XCTAssertEqual(ordered.map(\.eventID), eventIDs, file: file, line: line)
        XCTAssertEqual(ordered.map(\.title), ["Picnic", "Other version", "Picnic"], file: file, line: line)
        XCTAssertEqual(ordered.map(\.emoji), ["🌿", "🥐", "🍏"], file: file, line: line)
        XCTAssertEqual(ordered.map(\.date), [date, date, date], file: file, line: line)
        XCTAssertEqual(ordered.map(\.location), ["Park", nil, nil], file: file, line: line)
        XCTAssertEqual(ordered.map(\.category), ["Food", nil, nil], file: file, line: line)
        XCTAssertEqual(ordered.map(\.notes), ["Tea", nil, nil], file: file, line: line)
        XCTAssertEqual(ordered.map(\.isArchived), [false, true, false], file: file, line: line)
        XCTAssertEqual(ordered.map(\.createdAt), [date, date + 1, date + 2], file: file, line: line)
    }

    func testPrimaryEditsAndDeletionsSurviveLegacyReview() async throws {
        let primary = try makeStoreConfiguration()
        let legacy = try makeStoreConfiguration()
        let reader = LegacyEventRecovery(sourceURL: legacy.url)
        let ids = [UUID(), UUID()]
        for config in [primary, legacy] {
            let container = try ModelContainer(for: Event.self, configurations: config)
            for (index, id) in ids.enumerated() {
                let event = Event(title: "Original \(index)", emoji: "🍏", date: .now)
                event.id = id
                container.mainContext.insert(event)
            }
            try container.mainContext.save()
        }
        try autoreleasepool {
            let container = try ModelContainer(for: Event.self, configurations: primary)
            let model = EventListViewModel(modelContext: container.mainContext)
            let first = try XCTUnwrap(model.events.first { $0.id == ids[0] })
            try model.saveEdit(EventEdit(title: "Edited", emoji: "🍐", date: .now, location: nil, notes: nil), for: first)
            model.confirmDelete(try XCTUnwrap(model.events.first { $0.id == ids[1] }))
            model.deleteConfirmedEvent(try XCTUnwrap(model.pendingDeletion))
        }
        let interrupted = LegacyEventRecovery(sourceURL: legacy.url, beforePublish: {
            throw CancellationError()
        })
        XCTAssertThrowsError(try interrupted.load())
        for _ in 0..<2 {
            let snapshots = try reader.load()
            XCTAssertEqual(snapshots.map(\.title).sorted(), ["Original 0", "Original 1"])
        }
        let reopened = try ModelContainer(for: Event.self, configurations: primary)
        let saved = try ModelContext(reopened).fetch(FetchDescriptor<Event>())
        XCTAssertEqual(saved.map(\.id), [ids[0]])
        XCTAssertEqual(saved.map(\.title), ["Edited"])
    }
}
#endif

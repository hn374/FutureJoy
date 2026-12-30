#if DEBUG && targetEnvironment(simulator)
import SwiftData
import XCTest
@testable import Forward

@MainActor
final class NormalEventStorageTests: EventListTestCase {
    func testNormalConfigurationAndTestIsolation() async throws {
        let historicalURL = URL.applicationSupportDirectory.appending(path: "default.store")
        let primary = NormalEventStorage.primaryConfiguration
        XCTAssertEqual(primary.url, historicalURL)
        XCTAssertNil(primary.groupAppContainerIdentifier)
        XCTAssertEqual(primary.cloudKitContainerIdentifier, "iCloud.Hoang.Forward")
        XCTAssertNil(try StorageTestLaunchMode.resolve(arguments: [], environment: [:]))

        let id = UUID().uuidString
        for args in [
            ["--storage-test-run"], ["--storage-test-run", "../escape"], ["--fail-primary-open"], ["--fail-past-list-read"],
            ["--storage-test-run=\(id)"], ["--storage-test-run \(id)"], ["--fail-primary-open=true"],
            ["--storage-test-run", id, "--sample-data"], ["--storage-test-run", id, "--storage-test-run", id]
        ] {
            XCTAssertThrowsError(try StorageTestLaunchMode.resolve(arguments: args, environment: [:]))
        }
        let host = try XCTUnwrap(StorageTestLaunchMode.resolve(
            arguments: ProcessInfo.processInfo.arguments, environment: ProcessInfo.processInfo.environment
        ))
        host.start()
        guard case .ready(let container) = host.state else { return XCTFail("Expected isolated host") }
        let config = try XCTUnwrap(container.configurations.first)
        XCTAssertNotEqual(config.url, historicalURL)
        XCTAssertNil(config.cloudKitContainerIdentifier)
        XCTAssertFalse(try host.legacy.isPresent())
    }

    func testPrimaryFailureThenRecoveryRetainsPrimaryEvents() async throws {
        let configuration = try makeStoreConfiguration()
        let legacy = try makeStoreConfiguration()
        let primaryID = try seed("Cloud concert", in: configuration)
        let legacyID = try seed("Fallback picnic", in: legacy)
        var failing = true
        var opens = 0
        let reader = LegacyEventRecovery(sourceURL: legacy.url)
        let storage = NormalEventStorage(configuration: configuration, legacy: reader, open: { config in
            opens += 1
            if failing { throw CocoaError(.fileReadUnknown) }
            return try ModelContainer(for: Event.self, configurations: config)
        })
        storage.start()
        storage.start()
        guard case .unavailable(.open) = storage.state else { return XCTFail("Expected open error") }
        XCTAssertEqual(try storage.legacy.load().map(\.eventID), [legacyID])
        XCTAssertEqual(opens, 1)
        failing = false
        storage.retry()
        storage.retry()
        guard case .ready(let primary) = storage.state else { return XCTFail("Expected primary") }
        XCTAssertEqual(opens, 2)
        XCTAssertEqual(try ids(primary), [primaryID])
        XCTAssertEqual(try storage.legacy.load().map(\.eventID), [legacyID])
        XCTAssertEqual(try ids(ModelContainer(for: Event.self, configurations: legacy)), [legacyID])
    }

    func testPrimarySuccessThenFailureNeverOpensWritableFallback() async throws {
        let config = try makeStoreConfiguration()
        let id = try autoreleasepool {
            let storage = NormalEventStorage(configuration: config)
            storage.start()
            guard case .ready(let primary) = storage.state else { throw CocoaError(.fileReadUnknown) }
            let model = EventListViewModel(modelContext: primary.mainContext)
            return try model.addEvent(title: "Cloud concert", emoji: "🎵", date: .now).id
        }
        let failed = NormalEventStorage(configuration: config, open: { _ in throw CocoaError(.fileReadUnknown) })
        failed.start()
        guard case .unavailable(.open) = failed.state else { return XCTFail("Unexpected writer") }
        let reopened = NormalEventStorage(configuration: config)
        reopened.start()
        guard case .ready(let primary) = reopened.state else { return XCTFail("Expected primary") }
        XCTAssertEqual(try ids(primary), [id])
    }

    func testInitialReadErrorRetriesSameContainer() async throws {
        let config = try makeStoreConfiguration()
        let id = try seed("Cloud concert", in: config)
        var opens = 0
        var reads = 0
        let storage = NormalEventStorage(configuration: config, open: { config in
            opens += 1
            return try ModelContainer(for: Event.self, configurations: config)
        }, initialRead: { context in
            reads += 1
            if reads == 1 { throw CocoaError(.fileReadUnknown) }
            _ = try context.fetch(FetchDescriptor<Event>())
        })
        storage.start()
        guard case .unavailable(.read) = storage.state else { return XCTFail("Expected read error") }
        storage.retry()
        guard case .ready(let primary) = storage.state else { return XCTFail("Expected primary") }
        XCTAssertEqual(try ids(primary), [id])
        XCTAssertEqual(opens, 1)
        XCTAssertEqual(reads, 2)
    }

    func testListReadFailureAfterFilterChangeCanRetry() async throws {
        let container = try store(count: 1)
        var fail = false
        let model = EventListViewModel(modelContext: container.mainContext, fetchList: { context, descriptor in
            if fail { throw CocoaError(.fileReadUnknown) }
            return try context.fetch(descriptor)
        })
        XCTAssertEqual(model.events.count, 1)
        fail = true
        model.setFilter(.past)
        XCTAssertTrue(model.listReadFailed)
        fail = false
        model.fetchEvents()
        XCTAssertFalse(model.listReadFailed)
        XCTAssertTrue(model.events.isEmpty)
        model.setFilter(.future)
        XCTAssertEqual(model.events.count, 1)
    }

    private func seed(_ title: String, in config: ModelConfiguration) throws -> UUID {
        let container = try ModelContainer(for: Event.self, configurations: config)
        let event = Event(title: title, emoji: "🎵", date: .now)
        container.mainContext.insert(event)
        try container.mainContext.save()
        return event.id
    }

    private func ids(_ container: ModelContainer) throws -> [UUID] {
        try ModelContext(container).fetch(FetchDescriptor<Event>()).map(\.id)
    }
}
#endif

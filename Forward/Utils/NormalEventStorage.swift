import Foundation
import Observation
import SwiftData

@MainActor @Observable
final class NormalEventStorage {
    enum StorageFailure { case open, read }
    enum State {
        case loading
        case ready(ModelContainer)
        case unavailable(StorageFailure)
    }

    private(set) var state: State = .loading
    private let configuration: ModelConfiguration
    private let open: (ModelConfiguration) throws -> ModelContainer
    private let initialRead: @MainActor (ModelContext) throws -> Void
    private var container: ModelContainer?
    let legacy: LegacyEventRecovery

    static var primaryConfiguration: ModelConfiguration {
        ModelConfiguration(schema: Schema([Event.self]), cloudKitDatabase: .private("iCloud.Hoang.Forward"))
    }

    init(
        configuration: ModelConfiguration,
        legacy: LegacyEventRecovery = LegacyEventRecovery(sourceURL: URL.documentsDirectory.appending(path: "FutureJoy.store")),
        open: @escaping (ModelConfiguration) throws -> ModelContainer = { config in
            try ModelContainer(for: Event.self, configurations: config)
        },
        initialRead: @escaping @MainActor (ModelContext) throws -> Void = checkRead
    ) {
        self.configuration = configuration
        self.legacy = legacy
        self.open = open
        self.initialRead = initialRead
    }

    static func checkRead(_ context: ModelContext) throws {
        var query = FetchDescriptor<Event>()
        query.fetchLimit = 1
        _ = try context.fetch(query)
    }

    func start() {
        guard case .loading = state else { return }
        do {
            let primary = try container ?? open(configuration)
            // Keep the original writer mounted when only the read needs retrying.
            container = primary
            try initialRead(ModelContext(primary))
            state = .ready(primary)
        } catch {
            state = .unavailable(container == nil ? .open : .read)
        }
    }

    func retry() {
        guard case .unavailable = state else { return }
        state = .loading
        start()
    }
}

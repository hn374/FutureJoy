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
    private let widgetStore: WidgetSnapshotStore?
    private var widgetPublisher: WidgetEventPublisher?
    let legacy: LegacyEventRecovery
    let fetchList: (ModelContext, FetchDescriptor<Event>) throws -> [Event]

    static var primaryConfiguration: ModelConfiguration {
        ModelConfiguration(
            schema: Schema([Event.self]), groupContainer: .none, cloudKitDatabase: .private("iCloud.Hoang.Forward")
        )
    }

    init(
        configuration: ModelConfiguration,
        widgetStore: WidgetSnapshotStore? = nil,
        legacy: LegacyEventRecovery = LegacyEventRecovery(sourceURL: URL.documentsDirectory.appending(path: "FutureJoy.store")),
        open: @escaping (ModelConfiguration) throws -> ModelContainer = { config in
            try ModelContainer(for: Event.self, configurations: config)
        },
        initialRead: @escaping @MainActor (ModelContext) throws -> Void = checkRead,
        fetchList: @escaping (ModelContext, FetchDescriptor<Event>) throws -> [Event] = { try $0.fetch($1) }
    ) {
        self.configuration = configuration
        self.widgetStore = widgetStore
        self.legacy = legacy
        self.open = open
        self.initialRead = initialRead
        self.fetchList = fetchList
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
            container = primary
            try initialRead(ModelContext(primary))
            if let widgetStore {
                widgetPublisher = WidgetEventPublisher(container: primary, store: widgetStore)
                widgetPublisher?.publish()
            }
            state = .ready(primary)
        } catch {
            if widgetStore?.invalidate() == true { WidgetEventPublisher.reloadWidgets() }
            state = .unavailable(container == nil ? .open : .read)
        }
    }

    func refreshWidget() {
        widgetPublisher?.publish()
    }

    func retry() {
        guard case .unavailable = state else { return }
        state = .loading
        start()
    }
}

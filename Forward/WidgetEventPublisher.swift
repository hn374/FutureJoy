import Combine
import CoreData
import SwiftData
import UIKit
import WidgetKit

@MainActor
final class WidgetEventPublisher {
    private let container: ModelContainer
    private let store: WidgetSnapshotStore
    private let writeSnapshot: (WidgetEventSnapshot) throws -> Void
    private let reload: @MainActor () -> Void
    private var observations: Set<AnyCancellable> = []
    private var pendingRefresh: Task<Void, Never>?

    init(
        container: ModelContainer,
        store: WidgetSnapshotStore,
        writeSnapshot: ((WidgetEventSnapshot) throws -> Void)? = nil,
        reload: @escaping @MainActor () -> Void = { WidgetEventPublisher.reloadWidgets() }
    ) {
        self.container = container
        self.store = store
        self.writeSnapshot = writeSnapshot ?? store.write
        self.reload = reload

        let center = NotificationCenter.default
        center.publisher(for: ModelContext.didSave, object: container.mainContext)
            .merge(with: center.publisher(for: .NSPersistentStoreRemoteChange))
            .sink { [weak self] _ in
                Task { @MainActor in self?.schedulePublish() }
            }
            .store(in: &observations)
        center.publisher(for: UIApplication.significantTimeChangeNotification)
            .merge(with: center.publisher(for: .NSSystemTimeZoneDidChange))
            .sink { [weak self] _ in
                Task { @MainActor in self?.publish(forceReload: true) }
            }
            .store(in: &observations)
    }

    // Avoid the isolated teardown crash on iOS 26.1 (swiftlang/swift#88036).
    deinit {}

    func publish(forceReload: Bool = false) {
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Event>(predicate: #Predicate { !$0.isArchived })
        let events: [WidgetEvent]
        do {
            events = try context.fetch(descriptor).map {
                WidgetEvent(id: $0.id, title: $0.title, emoji: $0.emoji, date: $0.date)
            }
        } catch {
            if store.invalidate() || forceReload { reload() }
            return
        }

        let snapshot = WidgetEventSnapshot(events: events.sorted(by: WidgetEvent.orderedBefore))
        if snapshot == store.read() {
            if forceReload { reload() }
            return
        }
        // Forward's save has already succeeded. Widget I/O must not change that result.
        do {
            try writeSnapshot(snapshot)
            reload()
        } catch {
            if store.invalidate() || forceReload { reload() }
        }
    }

    private func schedulePublish() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            await Task.yield()
            guard !Task.isCancelled else { return }
            self?.publish()
        }
    }

    static func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.nextEventKind)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.upcomingListKind)
    }
}

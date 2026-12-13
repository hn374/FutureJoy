import Foundation
import SwiftData

struct LegacyEventSnapshot: Identifiable {
    // A historical UUID can occur on several rows.
    let id: PersistentIdentifier
    let eventID: UUID
    let title: String
    let emoji: String
    let date: Date
    let location: String?
    let category: String?
    let notes: String?
    let isArchived: Bool
    let createdAt: Date

    init(_ event: Event) {
        id = event.persistentModelID
        eventID = event.id
        title = event.title
        emoji = event.emoji
        date = event.date
        location = event.location
        category = event.category
        notes = event.notes
        isArchived = event.isArchived
        createdAt = event.createdAt
    }
}

struct LegacyEventRecovery {
    let sourceURL: URL
    var beforePublish: () throws -> Void = {}

    func isPresent() throws -> Bool {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return true
        } catch CocoaError.fileReadNoSuchFile {
            return false
        }
    }

    func load() throws -> [LegacyEventSnapshot] {
        guard try isPresent() else { throw CocoaError(.fileReadNoSuchFile) }
        let config = ModelConfiguration(
            schema: Schema([Event.self]), url: sourceURL, allowsSave: false, cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: Event.self, configurations: config)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let query = FetchDescriptor<Event>(sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)])
        let snapshots = try context.fetch(query).map { LegacyEventSnapshot($0) }
        try beforePublish()
        return snapshots
    }
}

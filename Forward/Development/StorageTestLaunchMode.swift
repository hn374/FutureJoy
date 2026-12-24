#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftData

enum StorageTestLaunchMode {
    static func resolve(
        arguments: [String], environment: [String: String]
    ) throws -> NormalEventStorage? {
        let runFlag = "--storage-test-run"
        let flags: Set<String> = [
            "--fail-primary-open", "--fail-primary-read", "--fail-legacy-read", "--fail-past-list-read",
            "--fail-once", "--seed-legacy", "--empty-legacy"
        ]
        let reserved = flags.union([runFlag])
        for argument in arguments where !reserved.contains(argument) {
            guard !reserved.contains(where: { argument.hasPrefix($0) }) else {
                throw CocoaError(.fileReadInvalidFileName)
            }
        }
        let options = flags.intersection(arguments)
        let indices = arguments.indices.filter { arguments[$0] == runFlag }
        var run = environment["FORWARD_STORAGE_TEST_RUN"]
        if let index = indices.first {
            guard indices.count == 1, arguments.indices.contains(index + 1), run == nil else {
                throw CocoaError(.fileReadInvalidFileName)
            }
            run = arguments[index + 1]
        }
        if run == nil && options.isEmpty {
            guard !arguments.contains("--sample-data"), environment["XCTestConfigurationFilePath"] != nil else { return nil }
            run = UUID().uuidString
        }
        guard let run, let id = UUID(uuidString: run), !arguments.contains("--sample-data"),
              !options.isSuperset(of: ["--seed-legacy", "--empty-legacy"]) else {
            throw CocoaError(.fileReadInvalidFileName)
        }

        let root = URL.applicationSupportDirectory.appending(path: "StorageTests").appending(path: id.uuidString)
        let primary = ModelConfiguration(schema: Schema([Event.self]), url: root.appending(path: "Primary.store"),
                                         cloudKitDatabase: .none)
        let source = root.appending(path: "FutureJoy.store")
        let firstLaunch = !FileManager.default.fileExists(atPath: root.path)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if firstLaunch && (options.contains("--seed-legacy") || options.contains("--empty-legacy")) {
            let config = ModelConfiguration(schema: Schema([Event.self]), url: source, cloudKitDatabase: .none)
            let container = try ModelContainer(for: Event.self, configurations: config)
            if options.contains("--seed-legacy") {
                let event = Event(title: "Fallback picnic", emoji: "🧺", date: .now,
                                  location: "Maple Park", category: "Outdoors", notes: "Bring a blanket")
                container.mainContext.insert(event)
                try container.mainContext.save()
            }
        }

        var failures = options
        let archivedEvent = Event(title: "Archived test event", emoji: "📅", date: .distantPast)
        archivedEvent.isArchived = true
        func check(_ flag: String) throws {
            guard failures.contains(flag) else { return }
            if options.contains("--fail-once") { failures.remove(flag) }
            throw CocoaError(.fileReadUnknown)
        }
        return NormalEventStorage(
            configuration: primary,
            legacy: LegacyEventRecovery(sourceURL: source, beforePublish: { try check("--fail-legacy-read") }),
            open: { config in
                try check("--fail-primary-open")
                return try ModelContainer(for: Event.self, configurations: config)
            },
            initialRead: { context in
                try check("--fail-primary-read")
                try NormalEventStorage.checkRead(context)
            },
            fetchList: { context, descriptor in
                if failures.contains("--fail-past-list-read"),
                   try descriptor.predicate?.evaluate(archivedEvent) == true {
                    try check("--fail-past-list-read")
                }
                return try context.fetch(descriptor)
            }
        )
    }
}
#endif

//
//  ForwardApp.swift
//  Forward
//
//  Created by Hoang Nguyen on 12/5/25.
//

import SwiftUI
import SwiftData

@main
struct ForwardApp: App {
    var body: some Scene {
        WindowGroup {
            ForwardRootView()
                .preferredColorScheme(.light)
        }
    }
}

private struct ForwardRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingWidgetRoute: WidgetRoute?
    private static let normalStorage = NormalEventStorage(
        configuration: NormalEventStorage.primaryConfiguration,
        widgetStore: .appGroup
    )

    #if DEBUG && targetEnvironment(simulator)
    private static let testStorage = Result {
        try StorageTestLaunchMode.resolve(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }
    #endif

    var body: some View {
        content.onOpenURL { url in
            if let route = WidgetRoute(url: url) {
                pendingWidgetRoute = route
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG && targetEnvironment(simulator)
        switch Self.testStorage {
        case .failure:
            ContentUnavailableView("Invalid storage test setup", systemImage: "exclamationmark.triangle")
        case .success(let storage?):
            normalContent(storage)
        case .success(nil):
            switch SampleDataLaunchMode.resolve(arguments: ProcessInfo.processInfo.arguments) {
            case let .enabled(reset, profile):
                SimulatorSampleRootView(profile: profile, reset: reset)
            case let .invalid(message):
                ContentUnavailableView("Invalid testing profile", systemImage: "exclamationmark.triangle", description: Text(message))
            case .disabled:
                normalContent(Self.normalStorage)
            }
        }
        #else
        normalContent(Self.normalStorage)
        #endif
    }

    @ViewBuilder
    private func normalContent(_ storage: NormalEventStorage) -> some View {
        switch storage.state {
        case .loading:
            ProgressView().task { storage.start() }
        case .ready(let primary):
            HomeView(
                modelContext: primary.mainContext,
                legacy: storage.legacy,
                pendingWidgetRoute: $pendingWidgetRoute,
                fetchList: storage.fetchList
            )
            .modelContainer(primary)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { storage.refreshWidget() }
            }
        case .unavailable(let failure):
            ContentUnavailableView {
                Label("Events temporarily unavailable", systemImage: "externaldrive.badge.exclamationmark")
            } description: {
                Text(failure == .open
                     ? "Forward couldn’t open your event store. Try again to resume editing."
                     : "Forward couldn’t read your events. Try again to resume editing.")
            } actions: {
                VStack(spacing: 12) {
                    Button("Retry") { storage.retry() }
                        .buttonStyle(.borderedProminent)
                    EventStorageRecoveryView(reader: storage.legacy)
                }
            }
            .tint(.indigo)
        }
    }
}

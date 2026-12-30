import SwiftUI

struct EventStorageRecoveryView: View {
    let reader: LegacyEventRecovery
    var onPresentationChanged: (Bool) -> Void = { _ in }
    @State private var availability: Result<Bool, Error>?
    @State private var showingBrowser = false

    var body: some View {
        switch availability {
        case .none:
            ProgressView().task { discover() }
        case .failure:
            VStack {
                Text("Couldn’t check for older events on this device.")
                Button("Retry reading older events", action: discover)
            }
        case .success(true):
            Button {
                showingBrowser = true
                onPresentationChanged(true)
            } label: {
                Label("View older on-device events", systemImage: "archivebox")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .sheet(isPresented: $showingBrowser, onDismiss: {
                discover()
                onPresentationChanged(false)
            }) {
                LegacyEventBrowser(reader: reader)
            }
        case .success(false):
            EmptyView()
        }
    }

    private func discover() {
        availability = Result { try reader.isPresent() }
    }
}

private struct LegacyEventBrowser: View {
    let reader: LegacyEventRecovery
    @Environment(\.dismiss) private var dismiss
    @State private var result: Result<[LegacyEventSnapshot], Error>?

    var body: some View {
        NavigationStack {
            Group {
                switch result {
                case .none:
                    ProgressView().task { load() }
                case .failure:
                    ContentUnavailableView {
                        Label("Couldn’t read older events", systemImage: "archivebox")
                    } description: {
                        Text("Try again to view events saved on this device.")
                    } actions: {
                        Button("Retry reading older events", action: load)
                    }
                case .success(let events):
                    if !events.isEmpty {
                        List {
                            Section {
                                ForEach(events) { event in
                                    NavigationLink {
                                        details(event)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Text(event.emoji).font(.title)
                                            VStack(alignment: .leading) {
                                                Text(event.title).font(.headline)
                                                Text(event.date, style: .date).foregroundStyle(.secondary)
                                                if event.isArchived { Text("Archived").font(.caption) }
                                            }
                                        }
                                    }
                                }
                            } header: {
                                Text("On this device · Read-only")
                            }
                        }
                    } else {
                        ContentUnavailableView("No older events", systemImage: "archivebox")
                    }
                }
            }
            .navigationTitle("Older events")
            .toolbar { doneButton }
        }
    }

    private func load() {
        result = Result { try reader.load() }
    }

    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }

    private func details(_ event: LegacyEventSnapshot) -> some View {
        List {
            Section("On this device · Read-only") {
                Text("\(event.emoji) \(event.title)").font(.title2.bold())
                LabeledContent("Date", value: event.date.formatted(date: .long, time: .omitted))
                if event.isArchived { Text("Archived") }
                if let location = event.location { LabeledContent("Location", value: location) }
                if let category = event.category { LabeledContent("Category", value: category) }
            }
            if let notes = event.notes {
                Section("Notes") { Text(notes) }
            }
        }
        .navigationTitle("Older event")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { doneButton }
    }
}

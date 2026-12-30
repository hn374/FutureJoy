import SwiftUI
import WidgetKit

@main
struct ForwardWidgets: WidgetBundle {
    var body: some Widget {
        NextEventWidget()
        UpcomingListWidget()
    }
}

private struct NextEventWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshotStore.nextEventKind, provider: ForwardWidgetProvider()) { entry in
            WidgetContent(entry: entry, isSmall: true)
        }
        .configurationDisplayName("Next Event")
        .description("Count down to your next event.")
        .supportedFamilies([.systemSmall])
    }
}

private struct UpcomingListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshotStore.upcomingListKind, provider: ForwardWidgetProvider()) { entry in
            WidgetContent(entry: entry, isSmall: false)
        }
        .configurationDisplayName("Upcoming List")
        .description("See up to three upcoming events.")
        .supportedFamilies([.systemMedium])
    }
}

private struct ForwardWidgetEntry: TimelineEntry {
    let date: Date
    let events: [WidgetEventCountdown]?

    init(_ entry: WidgetEventTimeline.Entry) {
        date = entry.date
        events = entry.events
    }
}

private struct ForwardWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ForwardWidgetEntry {
        let now = Date()
        let calendar = Calendar.current
        let examples = [("Concert night", "🎸", 7), ("Maya’s birthday", "🎂", 11), ("Weekend in Portland", "✈️", 23)]
        let events = examples.compactMap { title, emoji, days in
            calendar.date(byAdding: .day, value: days, to: now).map {
                WidgetEvent(id: UUID(), title: title, emoji: emoji, date: $0)
            }
        }
        return makeTimeline(snapshot: WidgetEventSnapshot(events: events), now: now).entries[0]
    }

    func getSnapshot(in context: Context, completion: @escaping (ForwardWidgetEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            completion(liveTimeline().entries[0])
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ForwardWidgetEntry>) -> Void) {
        completion(liveTimeline())
    }

    private func liveTimeline() -> Timeline<ForwardWidgetEntry> {
        makeTimeline(snapshot: WidgetSnapshotStore.appGroup?.read(), now: .now)
    }

    private func makeTimeline(snapshot: WidgetEventSnapshot?, now: Date) -> Timeline<ForwardWidgetEntry> {
        let timeline = WidgetEventTimeline.make(snapshot: snapshot, now: now, calendar: .current)
        return Timeline(entries: timeline.entries.map(ForwardWidgetEntry.init), policy: .after(timeline.refreshAfter))
    }
}

private struct WidgetContent: View {
    let entry: ForwardWidgetEntry
    let isSmall: Bool
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var usesPurpleBackground: Bool { isSmall && renderingMode == .fullColor }
    private var foreground: Color { usesPurpleBackground ? .white : .primary }
    private var secondaryForeground: Color { usesPurpleBackground ? .white.opacity(0.9) : .secondary }
    private var countdownForeground: Color {
        guard renderingMode == .fullColor else { return .primary }
        return colorScheme == .dark
            ? Color(red: 0.78, green: 0.72, blue: 1)
            : Color(red: 0.31, green: 0.25, blue: 0.70)
    }

    var body: some View {
        Group {
            if let events = entry.events {
                if let first = events.first {
                    if isSmall {
                        nextEvent(first)
                            .widgetURL(WidgetRoute.event(first.event.id).url)
                    } else {
                        upcomingList(events)
                            .widgetURL(WidgetRoute.home.url)
                    }
                } else {
                    emptyState(isUnavailable: false)
                        .widgetURL(WidgetRoute.add.url)
                }
            } else {
                emptyState(isUnavailable: true)
                    .widgetURL(WidgetRoute.home.url)
            }
        }
        .foregroundStyle(foreground)
        .containerBackground(for: .widget) {
            if isSmall {
                LinearGradient(
                    colors: [Color(red: 0.31, green: 0.25, blue: 0.70), Color(red: 0.46, green: 0.27, blue: 0.79)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                Color(uiColor: .secondarySystemBackground)
            }
        }
    }

    private func nextEvent(_ item: WidgetEventCountdown) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Up next")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(secondaryForeground)
                Spacer()
                Text(item.event.emoji)
                    .font(.title2)
                    .lineLimit(1)
                    .padding(3)
                    .background(foreground.opacity(0.12), in: .rect(cornerRadius: 8))
            }
            Spacer(minLength: 0)
            if item.days == 0 {
                Text("Today")
                    .font(.system(size: 31, weight: .bold))
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.days, format: .number)
                        .font(.system(size: 39, weight: .bold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.45)
                        .widgetAccentable()
                    (item.days == 1 ? Text("day") : Text("days"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(secondaryForeground)
                }
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.event.title)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(item.event.date, format: dateStyle(for: item.event.date))
                    .font(.caption)
                    .foregroundStyle(secondaryForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: item))
        .accessibilityHint("Opens event in Forward")
        .privacySensitive()
    }

    private func upcomingList(_ events: [WidgetEventCountdown]) -> some View {
        ViewThatFits(in: .vertical) {
            upcomingRows(events)
            upcomingRows(Array(events.prefix(2)))
            upcomingRows(Array(events.prefix(1)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func upcomingRows(_ events: [WidgetEventCountdown]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Upcoming")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(events.enumerated()), id: \.offset) { index, item in
                if index > 0 { Divider() }
                Link(destination: WidgetRoute.event(item.event.id).url) {
                    HStack(spacing: 8) {
                        Text(item.event.emoji)
                            .font(.body)
                            .lineLimit(1)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.event.title)
                                .font(.subheadline.weight(.semibold))
                            Text(item.event.date, format: dateStyle(for: item.event.date))
                                .font(.caption2)
                                .foregroundStyle(secondaryForeground)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1)
                        countdownLabel(item.days)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(countdownForeground)
                            .widgetAccentable()
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel(for: item))
                .privacySensitive()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func emptyState(isUnavailable: Bool) -> some View {
        VStack(alignment: isSmall ? .leading : .center, spacing: 7) {
            if !isSmall || !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: isUnavailable ? "arrow.up.right.app" : "plus.circle.fill")
                    .font(.title2)
                    .widgetAccentable()
                    .accessibilityHidden(true)
            }
            Text(isUnavailable ? "Open Forward" : "No upcoming events")
                .font(.subheadline.weight(.bold))
                .lineLimit(isSmall ? 3 : 2)
                .minimumScaleFactor(0.65)
            Text(isUnavailable ? "Load your events" : "Add an event")
                .font(.caption)
                .foregroundStyle(secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .multilineTextAlignment(isSmall ? .leading : .center)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isSmall ? .leading : .center)
        .accessibilityElement(children: .combine)
    }

    private func countdownLabel(_ days: Int) -> Text {
        switch days {
        case 0: Text("Today")
        case 1: Text("1 day")
        default: Text("\(days) days")
        }
    }

    private func dateStyle(for event: Date) -> Date.FormatStyle {
        let style = Date.FormatStyle().weekday(.abbreviated).month(.abbreviated).day()
        return Calendar.current.isDate(event, equalTo: entry.date, toGranularity: .year) ? style : style.year()
    }

    private func accessibilityLabel(for item: WidgetEventCountdown) -> Text {
        let date = item.event.date.formatted(dateStyle(for: item.event.date))
        let countdown = countdownLabel(item.days)
        return Text("\(item.event.title), \(date), \(countdown)")
    }
}

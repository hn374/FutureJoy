import Foundation
import XCTest
@testable import Forward

final class WidgetRouteTests: XCTestCase {
    func testSupportedRoutesRoundTripAndMalformedURLsAreRejected() throws {
        for route in [WidgetRoute.home, .add, .event(UUID())] {
            XCTAssertEqual(WidgetRoute(url: route.url), route)
        }
        let id = UUID().uuidString
        for input in [
            "https://forward-widget/event/\(id)", "forward-widget://unknown", "forward-widget://event/nope",
            "forward-widget://event/\(id)/extra", "forward-widget://add/", "forward-widget://add?x=1",
            "forward-widget://add#fragment", "forward-widget://someone@add", "forward-widget://add:42",
            "forward-widget://event%2F\(id)", "forward-widget://event/%2F\(id)",
            "forward-widget://add:", "forward-widget://event:/\(id)"
        ] {
            XCTAssertNil(WidgetRoute(url: try XCTUnwrap(URL(string: input))), input)
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
import SwiftData

@MainActor
final class WidgetEventLookupTests: EventListTestCase {
    func testLookupOpensOnlyOnePersistedMatch() throws {
        let container = try store(count: 0)
        let context = container.mainContext
        let concert = Event(title: "Concert", emoji: "🎸", date: .now)
        context.insert(concert)
        try context.save()
        XCTAssertEqual(HomeView.widgetEvent(id: concert.id, in: context)?.title, "Concert")
        XCTAssertNil(HomeView.widgetEvent(id: UUID(), in: context))

        let duplicate = Event(title: "Other concert", emoji: "🎤", date: .now)
        duplicate.id = concert.id
        context.insert(duplicate)
        try context.save()
        XCTAssertNil(HomeView.widgetEvent(id: concert.id, in: context))
    }
}
#endif

import Foundation

nonisolated enum WidgetRoute: Equatable, Sendable {
    case home
    case add
    case event(UUID)

    private static let scheme = "forward-widget"

    init?(url: URL) {
        let value = url.absoluteString
        let prefix = "\(Self.scheme)://"
        switch value {
        case prefix + "home":
            self = .home
        case prefix + "add":
            self = .add
        default:
            let eventPrefix = prefix + "event/"
            guard value.hasPrefix(eventPrefix),
                  let id = UUID(uuidString: String(value.dropFirst(eventPrefix.count))) else { return nil }
            self = .event(id)
        }
    }

    var url: URL {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        switch self {
        case .home: parts.host = "home"
        case .add: parts.host = "add"
        case .event(let id):
            parts.host = "event"
            parts.path = "/\(id.uuidString)"
        }
        // All components are fixed strings or a UUID.
        return parts.url!
    }
}

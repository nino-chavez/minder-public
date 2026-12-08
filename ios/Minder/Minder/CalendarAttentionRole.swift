import Foundation

enum CalendarAttentionRole: String, CaseIterable, Codable, Hashable, Identifiable {
    case myDay
    case reference

    var id: Self { self }

    var title: String {
        switch self {
        case .myDay:
            "Shapes my day"
        case .reference:
            "Show for reference"
        }
    }

    var explanation: String {
        switch self {
        case .myDay:
            "Can lead Right Now and Up Next."
        case .reference:
            "Stays visible without taking over your day."
        }
    }

    var systemImage: String {
        switch self {
        case .myDay:
            "clock.fill"
        case .reference:
            "eye.fill"
        }
    }
}

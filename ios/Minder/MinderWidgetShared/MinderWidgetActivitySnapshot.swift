import Foundation

struct MinderWidgetActivitySnapshot: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let source: MinderWidgetActivitySource
    let title: String
    let emoji: String
    let start: Date
    let end: Date
    let isAllDay: Bool
}

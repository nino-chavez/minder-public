import Foundation

struct MinderWidgetSnapshot: Codable, Equatable, Sendable {
    let generatedAt: Date
    let validUntil: Date
    let activities: [MinderWidgetActivitySnapshot]
}

import SwiftUI

enum MinderWidgetStatusTone {
    case violet
    case rose
    case gold

    var color: Color {
        switch self {
        case .violet: MinderWidgetPalette.violet
        case .rose: MinderWidgetPalette.rose
        case .gold: MinderWidgetPalette.gold
        }
    }
}

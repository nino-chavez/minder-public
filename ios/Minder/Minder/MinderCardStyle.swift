import SwiftUI

struct MinderCardStyle: ViewModifier {
    let emphasis: MinderCardEmphasis

    func body(content: Content) -> some View {
        content
            .padding(MinderLayout.standardSpacing)
            .background(background, in: .rect(cornerRadius: MinderLayout.cardCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: MinderLayout.cardCornerRadius)
                    .stroke(borderColor, lineWidth: 1)
            }
            .shadow(
                color: .black.opacity(emphasis == .raised ? 0.09 : 0),
                radius: emphasis == .raised ? 12 : 0,
                y: emphasis == .raised ? 5 : 0
            )
    }

    private var background: Color {
        emphasis == .raised ? .minderRaisedSurface : .minderSurface
    }

    private var borderColor: Color {
        switch emphasis {
        case .quiet, .raised:
            .minderDivider
        case .gold:
            .minderGold.opacity(0.48)
        case .rose:
            .minderRose.opacity(0.48)
        }
    }
}

enum MinderCardEmphasis {
    case quiet
    case raised
    case gold
    case rose
}

extension View {
    func minderCard(_ emphasis: MinderCardEmphasis = .quiet) -> some View {
        modifier(MinderCardStyle(emphasis: emphasis))
    }
}

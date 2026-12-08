import SwiftUI

struct MinderStatusBadge: View {
    let title: String
    let systemImage: String
    let tone: MinderStatusBadgeTone

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.bold())
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, MinderLayout.standardSpacing)
            .padding(.vertical, MinderLayout.compactSpacing)
            .background(backgroundColor, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(foregroundColor.opacity(0.35), lineWidth: 1)
            }
            .accessibilityElement(children: .combine)
    }

    private var foregroundColor: Color {
        switch tone {
        case .violet: .minderViolet
        case .rose: .minderRose
        case .gold: .minderGold
        case .neutral: .minderSecondaryInk
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .violet: .minderVioletSoft
        case .rose: .minderRose.opacity(0.12)
        case .gold: .minderGold.opacity(0.13)
        case .neutral: .minderCanvas
        }
    }
}

enum MinderStatusBadgeTone {
    case violet
    case rose
    case gold
    case neutral
}

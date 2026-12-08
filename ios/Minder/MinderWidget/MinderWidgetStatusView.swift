import SwiftUI

struct MinderWidgetStatusView: View {
    let title: String
    let detail: String
    let systemImage: String
    let tone: MinderWidgetStatusTone
    let refreshedAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(tone.color)

            Text(detail)
                .font(.callout)
                .lineLimit(3)
                .foregroundStyle(MinderWidgetPalette.ink)

            Spacer(minLength: 0)

            if let refreshedAt {
                Label {
                    HStack(spacing: 3) {
                        Text("Updated")
                        Text(refreshedAt, style: .relative)
                    }
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(.caption)
                .foregroundStyle(MinderWidgetPalette.secondaryInk)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

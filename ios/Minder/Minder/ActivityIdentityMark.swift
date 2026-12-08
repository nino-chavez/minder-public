import SwiftUI

/// The calendar emoji paints a page dated July 17, which reads as the event's
/// date. The default imported mark uses the event's own month and day instead.
struct ActivityIdentityMark: View {
    var emoji: String
    var date: Date
    var compact: Bool = false

    static let calendarGlyph = "📅"

    static func showsEventDate(for emoji: String) -> Bool {
        emoji == calendarGlyph
    }

    var body: some View {
        Group {
            if Self.showsEventDate(for: emoji) {
                VStack(spacing: 0) {
                    Text(date.formatted(.dateTime.month(.abbreviated)).localizedUppercase)
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(date.formatted(.dateTime.day()))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(Color.minderInk)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(date.formatted(.dateTime.month(.wide).day()))
            } else {
                Text(emoji)
                    .font(compact ? .title3 : .title2)
            }
        }
        .frame(width: compact ? 38 : 48, height: compact ? 38 : 48)
    }
}

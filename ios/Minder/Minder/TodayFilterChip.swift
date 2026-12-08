import SwiftUI

struct TodayFilterChip: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage)
            Text(title)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .accessibilityHidden(true)
            }
        }
            .font(.subheadline.bold())
            .foregroundStyle(isSelected ? Color.minderCanvas : .minderInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                isSelected ? Color.minderViolet : Color.minderSurface,
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .stroke(isSelected ? Color.minderViolet : Color.minderDivider, lineWidth: isSelected ? 2 : 1)
            }
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}

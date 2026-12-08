import SwiftUI

struct CalendarAttentionRoleControl: View {
    let calendarID: String
    let role: CalendarAttentionRole
    let onSelect: (CalendarAttentionRole) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How this calendar appears")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.minderSecondaryInk)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    roleButtons
                }

                VStack(spacing: 8) {
                    roleButtons
                }
            }

            Text(role.explanation)
                .font(.footnote)
                .foregroundStyle(.minderSecondaryInk)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var roleButtons: some View {
        ForEach(CalendarAttentionRole.allCases) { candidate in
            Button {
                onSelect(candidate)
            } label: {
                Label(
                    candidate.title,
                    systemImage: candidate == role ? "checkmark.circle.fill" : candidate.systemImage
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(candidate == role ? .minderViolet : .minderSecondaryInk)
            .accessibilityValue(candidate == role ? "Selected" : "Not selected")
            .accessibilityIdentifier("calendar-role-\(calendarID)-\(candidate.rawValue)")
        }
    }
}

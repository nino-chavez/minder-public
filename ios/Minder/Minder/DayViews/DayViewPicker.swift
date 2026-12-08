import SwiftUI

struct DayViewPicker: View {
    let views: [DayViewSelectionPresentation]
    let onSelect: (DayViewID) -> Void
    var onManage: (() -> Void)?

    var body: some View {
        Menu {
            ForEach(views) { view in
                Button(view.name, systemImage: view.isSelected ? "checkmark" : "rectangle.stack") {
                    onSelect(view.id)
                }
                .accessibilityIdentifier("trusted-day-view-\(view.id.rawValue.uuidString)")
            }
            if let onManage {
                Divider()
                Button("Manage Day views", action: onManage)
                    .accessibilityIdentifier("trusted-day-manage-views")
            }
        } label: {
            Label(selectedName, systemImage: "rectangle.3.group")
                .font(.headline)
                .frame(minHeight: MinderLayout.minimumControlHeight)
        }
        .accessibilityLabel("Day view: \(selectedName)")
        .accessibilityValue("Selected")
        .accessibilityHint("Changes which configured sources Today shows")
        .accessibilityIdentifier("trusted-day-view-picker")
    }

    private var selectedName: String {
        views.first(where: \.isSelected)?.name ?? "All sources"
    }
}

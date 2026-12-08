import SwiftUI

struct RoutineApplyReviewView: View {
    @Environment(\.dismiss) private var dismiss
    let routine: PreparationRoutine
    let target: TodayCardItem
    let overlays: [MinderOverlay]
    let onConfirm: () -> Void

    private var title: String { target.title }
    private var additions: (packing: [String], note: String?) {
        switch target {
        case .calendar(let activity):
            let overlay = overlays.first { $0.occurrenceKey == activity.id.occurrenceKey }
            let existingItems = activity.packingItems + (overlay?.localPackingItems ?? [])
            return RoutineApplicationStore.additions(
                from: routine,
                existingItems: existingItems,
                existingNotes: overlay?.localNotes ?? []
            )
        case .minder(let activity):
            return RoutineApplicationStore.additions(from: routine, existingItems: activity.packingItems, existingNotes: activity.notes)
        case .trip:
            return ([], nil)
        case .importedTask:
            return ([], nil)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                    VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                        MinderStatusBadge(title: "One exact destination", systemImage: "calendar", tone: .violet)
                        MinderSectionHeader("Apply to")
                    LabeledContent("Activity", value: title)
                    LabeledContent("When", value: target.sortDate.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    }
                    .minderCard(.raised)
                    VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                        MinderSectionHeader("Minder will add")
                    if additions.packing.isEmpty && additions.note == nil { Text("This routine adds nothing new.") }
                    ForEach(additions.packing, id: \.self) { Text($0) }
                    if let note = additions.note { LabeledContent("Handoff note", value: note) }
                    }
                    .minderCard()
                    Text("This changes only Minder packing and notes for this named dated activity. Calendar facts never change. You can undo after applying.")
                        .font(.subheadline).foregroundStyle(.minderSecondaryInk)
                        .minderCard(.gold)
                }
                .padding(MinderLayout.contentInset)
            }
            .background(Color.minderCanvas)
            .safeAreaInset(edge: .bottom) {
                Button("Apply routine") {
                    onConfirm()
                    dismiss()
                }
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .padding(.horizontal)
                    .padding(.vertical, MinderLayout.compactSpacing)
                    .background(Color.minderCanvas)
                    .accessibilityIdentifier("confirm-routine-apply")
            }
            .navigationTitle("Review routine")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: dismiss.callAsFunction) } }
        }
    }
}

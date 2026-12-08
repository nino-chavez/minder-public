import SwiftUI

struct UnmatchedDetailReviewView: View {
    let candidate: OverlayReviewCandidate
    let isAttaching: Bool
    let onAttach: ((ActivityOccurrence) -> Void)?
    let onKeepAsNote: () -> Void
    let onRemove: () -> Void

    init(
        candidate: OverlayReviewCandidate,
        isAttaching: Bool = false,
        onAttach: ((ActivityOccurrence) -> Void)? = nil,
        onKeepAsNote: @escaping () -> Void,
        onRemove: @escaping () -> Void
    ) {
        self.candidate = candidate
        self.isAttaching = isAttaching
        self.onAttach = onAttach
        self.onKeepAsNote = onKeepAsNote
        self.onRemove = onRemove
    }

    @Environment(\.dismiss) private var dismiss
    @State private var showsRemoveConfirmation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    reasonPanel
                    previousSourcePanel
                    if let possibleMatch = candidate.possibleMatch, let onAttach {
                        possibleMatchPanel(possibleMatch, onAttach: onAttach)
                    }
                    localDetailPanel

                    Text("Your family calendar stays unchanged.")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Button {
                        onKeepAsNote()
                    } label: {
                        Label("Keep as note", systemImage: "note.text.badge.plus")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.minderViolet)
                    .accessibilityLabel(keepAccessibilityLabel)
                    .accessibilityIdentifier("keep-unmatched-\(candidate.accessibilityKey)")

                    Button(role: .destructive) {
                        showsRemoveConfirmation = true
                    } label: {
                        Label("Remove all Minder data", systemImage: "trash")
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(removeAccessibilityLabel)
                    .accessibilityIdentifier("remove-unmatched-\(candidate.accessibilityKey)")
                }
            .padding(MinderLayout.contentInset)
            }
            .background(Color.minderCanvas)
            .navigationTitle("Review saved detail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Remove all Minder data?", isPresented: $showsRemoveConfirmation) {
                Button("Remove all Minder data", role: .destructive) { onRemove() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(removeConfirmationMessage)
                    .accessibilityIdentifier("remove-unmatched-confirmation-message")
            }
        }
        .accessibilityIdentifier("stale-detail-review")
    }

    private var reasonPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Saved details need review", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
            Text(reasonDescription)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.gold)
    }

    private func possibleMatchPanel(
        _ possibleMatch: ActivityOccurrence,
        onAttach: @escaping (ActivityOccurrence) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Possible calendar match")
            .font(.subheadline.bold())
                .foregroundStyle(.minderSecondaryInk)
            Text(possibleMatch.title)
                .font(.title3.bold())
            if let calendarLabel = calendarLabel(for: possibleMatch) {
                Text(calendarLabel)
                    .foregroundStyle(.secondary)
            }
            Text(possibleMatch.start.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(.secondary)

            Text("Review every saved Minder value below before attaching. Minder moves only that local state; Calendar stays unchanged. A current local attention setting is preserved when the saved item has no attention override.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button {
                onAttach(possibleMatch)
            } label: {
                if isAttaching {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Checking Calendar…")
                    }
                } else {
                    Label("Attach saved details", systemImage: "arrow.trianglehead.merge")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.minderViolet)
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(isAttaching)
            .accessibilityLabel(isAttaching ? "Checking Calendar before attaching saved details" : "Attach saved details")
            .accessibilityIdentifier("attach-unmatched-\(candidate.accessibilityKey)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.raised)
    }

    private var previousSourcePanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Previously linked activity")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Text(candidate.snapshot.sourceTitle ?? "Previously linked activity")
                .font(.title3.bold())
            if let calendar = candidate.snapshot.sourceCalendarTitle {
                Text(calendar)
                    .foregroundStyle(.secondary)
            }
            if let date = candidate.snapshot.occurrenceStart {
                Text(date.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard()
    }

    private var localDetailPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved in Minder")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            ForEach(localFacts) { fact in
                LabeledContent(fact.label) {
                    Text(fact.value)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
                .accessibilityIdentifier("unmatched-detail-\(fact.id)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.raised)
    }

    private var reasonDescription: String {
        switch candidate.reason {
        case .missingOccurrence:
            "Minder still has these details. The matching calendar item may have changed. Review before attaching."
        case .unavailableCalendar:
            "Minder still has these details, but that calendar is unavailable."
        case .canceledOccurrence:
            "Minder still has these details, but the calendar item was canceled."
        }
    }

    private func calendarLabel(for occurrence: ActivityOccurrence) -> String? {
        occurrence.sourceCalendarTitle.flatMap(nonEmpty)
            ?? candidate.snapshot.sourceCalendarTitle.flatMap(nonEmpty)
    }

    private var occurrenceDescription: String {
        candidate.snapshot.occurrenceStart?.formatted(date: .abbreviated, time: .shortened)
            ?? "its previous date"
    }

    private var activityDescription: String {
        candidate.snapshot.sourceTitle ?? "the previously linked activity"
    }

    private var keepAccessibilityLabel: String {
        "Keep Minder detail as a note for \(activityDescription) on \(occurrenceDescription)"
    }

    private var removeAccessibilityLabel: String {
        "Remove all Minder data for \(activityDescription) on \(occurrenceDescription)"
    }

    private var removeConfirmationMessage: String {
        "This removes all data saved in Minder for \(activityDescription) on \(occurrenceDescription), the exact prior activity/date, including written details, packing, completion, and attention. Your family calendar stays unchanged."
    }

    private var localFacts: [LocalFact] {
        let snapshot = candidate.snapshot
        var facts = [LocalFact]()
        if let value = nonEmpty(snapshot.detailText) {
            facts.append(.init(id: "arrival-instructions", label: "Arrival instructions", value: value))
        }
        appendList(&facts, id: "people", label: "People", values: snapshot.localPeople)
        appendList(&facts, id: "notes", label: "Notes", values: snapshot.localNotes)
        appendList(&facts, id: "reminders", label: "Reminders", values: snapshot.localReminders)
        appendList(&facts, id: "related-tasks", label: "Related tasks", values: snapshot.localTasks)
        appendList(&facts, id: "packing-items", label: "Things to bring", values: snapshot.localPackingItems)
        appendList(&facts, id: "packed-items", label: "Already packed", values: snapshot.packedItems)
        if facts.isEmpty {
            facts.append(.init(id: "no-written-details", label: "Written details", value: "No written details saved"))
        }
        facts.append(.init(
            id: "completion",
            label: "Completion",
            value: snapshot.isComplete ? "Complete in Minder" : "Not complete"
        ))
        facts.append(.init(
            id: "attention",
            label: "Attention",
            value: snapshot.attentionOverride?.title ?? "No saved override"
        ))
        return facts
    }

    private func appendList(_ facts: inout [LocalFact], id: String, label: String, values: [String]) {
        let values = values.compactMap(nonEmpty)
        guard !values.isEmpty else { return }
        facts.append(.init(id: id, label: label, value: values.joined(separator: "\n")))
    }

    private func nonEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private struct LocalFact: Identifiable {
        let id: String
        let label: String
        let value: String
    }
}

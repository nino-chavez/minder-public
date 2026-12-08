import SwiftUI

struct ReviewSweepView: View {
    let candidates: [ReviewSweepCandidate]
    let onApply: ([ActivityContextChange]) -> Void
    let onCancel: () -> Void
    let embedsInNavigation: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selections: [String: Set<ActivityContext>]
    @State private var showsDiscardConfirmation = false

    init(
        candidates: [ReviewSweepCandidate],
        embedsInNavigation: Bool = true,
        onApply: @escaping ([ActivityContextChange]) -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.candidates = candidates
        self.embedsInNavigation = embedsInNavigation
        self.onApply = onApply
        self.onCancel = onCancel
        _selections = State(initialValue: Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0.contexts) }))
    }

    var body: some View {
        Group {
            if embedsInNavigation {
                NavigationStack { reviewContent }
            } else {
                reviewContent
            }
        }
    }

    private var reviewContent: some View {
        Group {
            if candidates.isEmpty {
                ContentUnavailableView(
                    "Nothing to review",
                    systemImage: "checkmark.circle",
                    description: Text("Current activities already have a local context, and Minder has no Travel suggestion to review.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        Text("Choose every category that fits. Leave an activity unchanged if none do. Calendar stays unchanged.")
                            .foregroundStyle(.secondary)
                        ForEach(candidates) { candidate in
                            candidateCard(candidate)
                        }
                    }
                    .padding()
                }
                .background(Color.minderCanvas)
            }
        }
        .navigationTitle("Review categories")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    requestCancel()
                }
                .keyboardShortcut(.escape, modifiers: [])
                .confirmationDialog(
                    "Discard category changes?",
                    isPresented: $showsDiscardConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Discard changes", role: .destructive, action: closeReview)
                    Button("Continue reviewing", role: .cancel) {}
                } message: {
                    Text("Your unsaved category choices will be discarded. Calendar is unchanged.")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                if !pendingChanges.isEmpty {
                    Button(applyButtonTitle) { onApply(pendingChanges) }
                        .keyboardShortcut("s", modifiers: .command)
                        .accessibilityHint("Saves only these local Minder categories; Calendar stays unchanged")
                        .accessibilityIdentifier("review-sweep-apply")
                }
            }
        }
    }

    @ViewBuilder
    private func candidateCard(_ candidate: ReviewSweepCandidate) -> some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: MinderLayout.compactSpacing) {
                Text(candidate.title)
                    .font(.headline)
                Spacer(minLength: MinderLayout.compactSpacing)
                Text(candidate.item.provenanceLabel)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            if let reason = candidate.suggestionReason {
                Label(reason, systemImage: "lightbulb")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("review-sweep-reason-\(candidate.id)")
            }

            contextButtons(for: candidate)
        }
        .padding(MinderLayout.standardSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review-sweep-candidate-\(candidate.id)")
    }

    @ViewBuilder
    private func contextButtons(for candidate: ReviewSweepCandidate) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: MinderLayout.compactSpacing),
                count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
            ),
            spacing: MinderLayout.compactSpacing
        ) {
            ForEach(ActivityContext.allCases) { context in
                let isSelected = selections[candidate.id, default: []].contains(context)
                Button {
                    toggle(context, for: candidate)
                } label: {
                    Label(context.title, systemImage: isSelected ? "checkmark.circle.fill" : context.systemImage)
                        .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
                }
                .buttonStyle(.bordered)
                .tint(isSelected ? .minderViolet : .minderSecondaryInk)
                .accessibilityValue(isSelected ? "Selected" : "Not selected")
                .accessibilityHint(accessibilityHint(for: context, candidate: candidate, isSelected: isSelected))
                .accessibilityIdentifier("review-sweep-\(context.rawValue)-\(candidate.id)")
            }
        }
    }

    private var pendingChanges: [ActivityContextChange] {
        candidates.compactMap { candidate in
            let contexts = selections[candidate.id, default: []]
            guard contexts != candidate.contexts else { return nil }
            return .init(activityKey: candidate.id, title: candidate.title, contexts: contexts)
        }
    }

    private var applyButtonTitle: String {
        pendingChanges.count == 1 ? "Apply 1 change" : "Apply \(pendingChanges.count) changes"
    }

    private func toggle(_ context: ActivityContext, for candidate: ReviewSweepCandidate) {
        var values = selections[candidate.id, default: []]
        if values.contains(context) {
            values.remove(context)
        } else {
            values.insert(context)
        }
        selections[candidate.id] = values
    }

    private func requestCancel() {
        if pendingChanges.isEmpty {
            closeReview()
        } else {
            showsDiscardConfirmation = true
        }
    }

    private func closeReview() {
        onCancel()
        if embedsInNavigation {
            dismiss()
        }
    }

    private func accessibilityHint(
        for context: ActivityContext,
        candidate: ReviewSweepCandidate,
        isSelected: Bool
    ) -> String {
        if isSelected {
            return "Double tap to remove this category from the pending change."
        }
        if candidate.suggestedContexts.contains(context) {
            return "Suggested by Minder. Double tap to add it to the pending change."
        }
        return "Double tap to add it to the pending change."
    }
}

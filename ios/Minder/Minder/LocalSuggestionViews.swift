import SwiftUI

struct LocalSuggestionCard: View {
    let presentation: LocalSuggestionTodayPresentation
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Suggestion for \(presentation.targetTitle)", systemImage: "lightbulb")
                .font(.headline)
            Text(presentation.reasonText)
                .font(.subheadline)
            Text(presentation.effectText)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(presentation.expiryText)
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button("Review") { onOpen() }
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .frame(minHeight: 44)
                    .accessibilityLabel("Review suggestion for \(presentation.targetTitle)")
                    .accessibilityHint("Opens the exact reviewed Trip segment")
                    .accessibilityIdentifier("local-suggestion-review-\(presentation.id)")

                Button("Hide suggestion", action: onDismiss)
                    .buttonStyle(MinderSecondaryButtonStyle())
                    .frame(minHeight: 44)
                    .accessibilityLabel("Hide suggestion for \(presentation.targetTitle)")
                    .accessibilityHint("Hides this unchanged suggestion. You can restore it from Hidden suggestions.")
                    .accessibilityIdentifier("local-suggestion-dismiss-\(presentation.id)")
            }
        }
        .padding(MinderLayout.standardSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.gold)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("local-suggestion-card-\(presentation.id)")
    }
}

struct LocalSuggestionHistoryView: View {
    @State private var currentRecords: [LocalSuggestionDismissedPresentation]
    let isKindEnabled: (LocalSuggestionKind) -> Bool
    let onRestore: (LocalSuggestionDismissal) -> Bool

    init(
        records: [LocalSuggestionDismissedPresentation],
        isKindEnabled: @escaping (LocalSuggestionKind) -> Bool = { _ in true },
        onRestore: @escaping (LocalSuggestionDismissal) -> Bool
    ) {
        _currentRecords = State(initialValue: records)
        self.isKindEnabled = isKindEnabled
        self.onRestore = onRestore
    }

    var body: some View {
        List {
            if currentRecords.isEmpty {
                ContentUnavailableView(
                    "No hidden notices",
                    systemImage: "lightbulb.slash",
                    description: Text("Notices you hide appear here. Restore one to show it again. They never contain raw intake text.")
                )
            } else {
                Section("Hidden notices") {
                    ForEach(currentRecords) { record in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.title)
                                    .font(.headline)
                                Text(record.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Button(restoreLabel(for: record)) {
                                guard onRestore(record.dismissal) else { return }
                                currentRecords.removeAll { $0.dismissal == record.dismissal }
                            }
                                .buttonStyle(.bordered)
                                .frame(minHeight: 44)
                                .accessibilityLabel(restoreAccessibilityLabel(for: record))
                                .accessibilityIdentifier("local-suggestion-restore-\(record.id)")
                        }
                        .accessibilityElement(children: .contain)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .navigationTitle("Hidden notices")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("local-suggestion-history")
    }

    private func restoreLabel(for record: LocalSuggestionDismissedPresentation) -> String {
        isKindEnabled(record.dismissal.kind) ? "Restore" : "Turn on & restore"
    }

    private func restoreAccessibilityLabel(for record: LocalSuggestionDismissedPresentation) -> String {
        isKindEnabled(record.dismissal.kind)
            ? "Restore \(record.detail.lowercased())"
            : "Turn on and restore \(record.detail.lowercased())"
    }
}

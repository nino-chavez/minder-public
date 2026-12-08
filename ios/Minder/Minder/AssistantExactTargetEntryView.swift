import SwiftUI

/// Explicit, local-only entry and review for one already-selected record.
/// This screen never looks up a title or launches an analysis when it appears.
struct AssistantExactTargetEntryView: View {
    private enum Phase {
        case preflight
        case review(AssistantExactTargetEntryReview)
        case unavailable(AssistantExactTargetUnavailableReason)
    }

    let presentation: AssistantExactTargetEntryPresentation
    let resolveCurrentRecord: () -> AssistantExactTargetRecord?
    let onReturnToSelectedItem: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var includedFields: [AssistantProposalFieldName]
    @State private var phase: Phase = .preflight

    init(
        record: AssistantExactTargetRecord,
        resolveCurrentRecord: @escaping () -> AssistantExactTargetRecord?,
        onReturnToSelectedItem: @escaping () -> Void
    ) {
        let presentation = AssistantExactTargetEntryPresentation(record: record)
        self.presentation = presentation
        self.resolveCurrentRecord = resolveCurrentRecord
        self.onReturnToSelectedItem = onReturnToSelectedItem
        _includedFields = State(initialValue: presentation.initialIncludedFields)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .preflight:
                    preflight
                case let .review(review):
                    reviewBody(review)
                case let .unavailable(reason):
                    unavailable(reason)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: returnToSelectedItem)
                        .accessibilityIdentifier("assistant-exact-target-cancel")
                }
            }
        }
        .interactiveDismissDisabled()
    }

    private var preflight: some View {
        Form {
            Section("Exact selected record") {
                Text(presentation.targetDescription)
                    .textSelection(.enabled)
                    .accessibilityLabel("Exact target: \(presentation.targetDescription)")
                    .accessibilityHint("This request applies only to this selected record. Minder will not search by title or scan Calendar.")
                    .accessibilityIdentifier("assistant-exact-target-description")
            }
            Section("Local preflight") {
                LabeledContent("Task", value: presentation.task.label)
                LabeledContent("Mode", value: "Local deterministic fixture")
                LabeledContent("Sent", value: "Nothing")
                LabeledContent("Calendar", value: "Unchanged")
            }
            Section("Included fields") {
                ForEach(includedFields, id: \.self) { field in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(field.label)
                        Button("Remove \(field.label)", role: .destructive) {
                            remove(field)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("assistant-exact-target-remove-\(field.rawValue)")
                    }
                }
            }
            Section("Excluded fields") {
                let excluded = excludedFields
                if excluded.isEmpty {
                    Text("No supported fields are excluded.")
                        .foregroundStyle(.secondary)
                } else {
                    Text(excluded.map(\.label).joined(separator: ", "))
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Label("This is a local fixture. No provider, model, network, or Calendar change is used. Reviewing it does not save a change.", systemImage: "lock")
                    .font(.subheadline)
            }
            Section {
                Button("Review local fixture proposal", action: beginReview)
                    .buttonStyle(.borderedProminent)
                    .tint(.minderViolet)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityHint("Checks the exact selected record, then opens a local fixture proposal. Nothing is sent.")
                    .accessibilityIdentifier("assistant-exact-target-review")
                Button("Decline local proposal", role: .destructive, action: returnToSelectedItem)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-exact-target-decline")
            }
        }
    }

    private func reviewBody(_ review: AssistantExactTargetEntryReview) -> some View {
        Form {
            Section("Exact selected record") {
                Text(review.exactPreview.targetName)
                Text(review.exactPreview.target.assistantReviewDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Exact target: \(review.exactPreview.targetName). \(review.exactPreview.target.assistantReviewDescription)")
                    .accessibilityHint("Only this record is in the local review boundary.")
                    .accessibilityIdentifier("assistant-exact-target-review-description")
            }
            Section("Local fixture proposal") {
                if review.reviewPresentation.initialFields.isEmpty {
                    Text("No editable fixture value is available.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(review.reviewPresentation.initialFields) { field in
                        LabeledContent(field.name.label, value: field.value)
                    }
                }
            }
            if !review.reviewPresentation.unresolvedFields.isEmpty {
                Section("Needs your input") {
                    ForEach(review.reviewPresentation.unresolvedFields) { field in
                        AssistantProposalUnresolvedFieldView(field: field)
                    }
                }
            }
            Section("Limits") {
                Label("Saving changes is unavailable for this \(presentation.targetKindDescription.lowercased()) in this slice. This proposal cannot alter the selected record or Calendar.", systemImage: "exclamationmark.shield")
                    .accessibilityIdentifier("assistant-exact-target-proposal-only")
                Label("Nothing was sent. This local fixture did not contact a provider, network, or model.", systemImage: "lock")
            }
            Section {
                Button("Check exact record again", action: { validate(review) })
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityHint("Confirms that the same selected record has not moved, changed, or disappeared.")
                    .accessibilityIdentifier("assistant-exact-target-validate")
                Button("Start a new local review", action: resetForNewPreflight)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityHint("Returns to the local preflight. Any changed field boundary requires a new consent decision.")
                    .accessibilityIdentifier("assistant-exact-target-new-review")
                Button("Return to selected item", action: returnToSelectedItem)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-exact-target-return")
            }
        }
    }

    private func unavailable(_ reason: AssistantExactTargetUnavailableReason) -> some View {
        ContentUnavailableView {
            Label("Local proposal unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text(unavailableMessage(for: reason))
        } actions: {
            Button("Review current item", action: resetForNewPreflight)
                .buttonStyle(.borderedProminent)
                .tint(.minderViolet)
                .frame(minHeight: 44)
                .accessibilityIdentifier("assistant-exact-target-retry")
            Button("Return to selected item", action: returnToSelectedItem)
                .frame(minHeight: 44)
                .accessibilityIdentifier("assistant-exact-target-unavailable-return")
        }
    }

    private var excludedFields: [AssistantProposalFieldName] {
        AssistantProposalFieldName.allCases.filter { !includedFields.contains($0) }
    }

    private var navigationTitle: String {
        switch phase {
        case .preflight: "Ask Minder"
        case .review: "Review local proposal"
        case .unavailable: "Ask Minder"
        }
    }

    private func remove(_ field: AssistantProposalFieldName) {
        includedFields.removeAll { $0 == field }
    }

    private func beginReview() {
        switch AssistantExactTargetReviewOrchestrator.makeReview(
            for: presentation.record,
            task: presentation.task,
            includedFields: includedFields,
            resolveCurrentRecord: resolveCurrentRecord
        ) {
        case let .review(review):
            phase = .review(review)
        case let .unavailable(reason):
            phase = .unavailable(reason)
        }
    }

    private func validate(_ review: AssistantExactTargetEntryReview) {
        switch AssistantExactTargetAdapter.validate(review.exactPreview, against: resolveCurrentRecord()) {
        case .ready:
            break
        case let .unavailable(reason):
            phase = .unavailable(reason)
        }
    }

    private func resetForNewPreflight() {
        phase = .preflight
    }

    private func returnToSelectedItem() {
        onReturnToSelectedItem()
        dismiss()
    }

    private func unavailableMessage(for reason: AssistantExactTargetUnavailableReason) -> String {
        switch reason {
        case .deleted:
            "The exact selected record is no longer available. Minder did not substitute a same-title item."
        case .moved:
            "The selected Calendar occurrence moved. Review the updated occurrence as a new local request."
        case .changed:
            "The selected record changed after this local preflight. Return to preflight and consent to the updated boundary before reviewing again."
        case .unresolved:
            "Minder cannot confirm this exact record safely, so it did not make a proposal."
        case .targetMismatch:
            "The current record is not the exact item you selected. Minder did not make a proposal."
        case .unreviewedSchedule:
            "This trip segment does not have a reviewed schedule, so Minder did not make a proposal."
        case let .unsupportedFields(fields):
            "This record cannot include \(fields.map(\.label).joined(separator: ", ")) in this local request. Remove those fields and review again."
        case let .selectedContentTooLong(limit):
            "The local selection is larger than the \(limit)-character safety limit. Minder did not make a proposal."
        }
    }
}

import SwiftUI
import SwiftData

/// Fixture-only review UI. It creates a Minder-owned local activity only after an explicit save.
struct AssistantProposalReviewFlow: View {
    private enum Phase { case preflight, review, audit }

    let fixture: AssistantProposalReviewFixture
    let targetDescription: String
    let isOnDeviceProposal: Bool
    let recordsDecisionOnExit: Bool
    let revalidate: () -> String?
    let onDecline: () -> Void
    let onCancel: () -> Void
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var phase: Phase = .preflight
    @State private var includedFieldNames: [AssistantProposalFieldName]
    @State private var reviewPresentation: AssistantProposalReviewPresentation?
    @State private var fields: [AssistantProposalReviewPresentation.EditableField] = []
    @State private var operationError: String?
    @State private var auditOutcome: AssistantReviewAuditEncoding?
    @State private var savedProposalID: UUID?
    @FocusState private var focusedField: AssistantProposalFieldName?

    init(
        fixture: AssistantProposalReviewFixture,
        isOnDeviceProposal: Bool = false,
        recordsDecisionOnExit: Bool = true,
        revalidate: @escaping () -> String? = { nil },
        onDecline: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {},
        onSave: @escaping () -> Void = {}
    ) {
        self.fixture = fixture
        self.isOnDeviceProposal = isOnDeviceProposal
        self.recordsDecisionOnExit = recordsDecisionOnExit
        self.revalidate = revalidate
        targetDescription = fixture.initialPreview.target.assistantReviewDescription
        self.onDecline = onDecline
        self.onCancel = onCancel
        self.onSave = onSave
        _includedFieldNames = State(initialValue: fixture.initialPreview.includedFieldNames)
    }

    var body: some View {
        NavigationStack {
            Group {
                if phase == .preflight {
                    preflight
                } else if let reviewPresentation {
                    switch reviewPresentation.availability {
                    case .ready: review
                    case let .unavailable(message): unavailable(message)
                    }
                } else if let auditOutcome {
                    audit(auditOutcome)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .alert("Minder couldn’t save this local suggestion", isPresented: Binding(
                get: { operationError != nil },
                set: { if !$0 { operationError = nil } }
            )) {
                Button("Done", role: .cancel) { operationError = nil }
            } message: {
                Text(operationError ?? "")
            }
        }
    }

    private var preflight: some View {
        Form {
            Section {
                Label("Review the suggested values before saving anything.", systemImage: "square.and.pencil")
                    .font(.subheadline)
            }
            Section {
                Button("Review suggestion", action: continueToReview)
                    .buttonStyle(.borderedProminent)
                    .tint(.minderViolet)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-proposal-continue")
                Label("Creates a Minder-only draft. Calendar will not change.", systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Decline suggestion", role: .destructive, action: decline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-proposal-decline")
            }
            Section {
                DisclosureGroup("Details") {
                    LabeledContent("Decision") {
                        Text(isOnDeviceProposal ? "On-device selected-item boundary" : "Fixture consent boundary")
                            .accessibilityIdentifier("assistant-proposal-decision")
                    }
                    LabeledContent("Task", value: fixture.initialPreview.task.label)
                    LabeledContent("Selected text limit", value: "\(fixture.initialPreview.includedContentLength) characters")
                    Text(targetDescription)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("assistant-proposal-target")
                    ForEach(includedFieldNames, id: \.self) { fieldName in
                        Button("Remove \(fieldName.label)", role: .destructive) { remove(fieldName) }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .accessibilityIdentifier("assistant-proposal-remove-\(fieldName.rawValue)")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
    }

    private var review: some View {
        Form {
            Section("Suggested values") {
                ForEach($fields) { $field in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(field.name.label, text: $field.value, axis: .vertical)
                            .lineLimit(1...5)
                            .focused($focusedField, equals: field.name)
                            .accessibilityIdentifier("assistant-proposal-field-\(field.name.rawValue)")
                        Text(field.evidenceSummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let title = fields.first(where: { $0.name == .title }),
               title.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section {
                    Text("A title is required before Minder can save this activity.")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("assistant-proposal-title-required")
                }
            }
            let unresolvedFields = unresolvedFields
            if !unresolvedFields.isEmpty {
                Section("Needs your input") {
                    ForEach(unresolvedFields) { field in
                        AssistantProposalUnresolvedFieldView(field: field)
                    }
                }
            }
            Section {
                Label(isOnDeviceProposal ? "Generated on this device. Saving creates a Minder-only draft; Calendar will not change." : "Creates a Minder-only draft. Calendar will not change.", systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if saveIsAvailable {
                Section {
                    Button("Save to Minder", action: save)
                        .buttonStyle(.borderedProminent)
                        .tint(.minderViolet)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(!titleIsValid)
                        .accessibilityIdentifier("assistant-proposal-save")
                }
            }
            Section {
                DisclosureGroup("Details") {
                    Text(targetDescription)
                        .textSelection(.enabled)
                    LabeledContent("Task", value: fixture.initialPreview.task.label)
                    LabeledContent("Selected text limit", value: "\(fixture.initialPreview.includedContentLength) characters")
                    Text("Evidence is shown with each suggested value. Values you have not resolved remain outside the saved activity.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
    }

    private func unavailable(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Suggestion unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Close", action: cancel)
                .buttonStyle(.borderedProminent)
                .tint(.minderViolet)
                .frame(minHeight: 44)
                .accessibilityIdentifier("assistant-proposal-unavailable-close")
        }
    }

    private func audit(_ outcome: AssistantReviewAuditEncoding) -> some View {
        Form {
            Section("Saved in Minder") {
                Label("One local activity was created from your reviewed text.", systemImage: "checkmark.circle")
                    .accessibilityIdentifier("assistant-proposal-audit-outcome")
                Text("The selected Calendar, task, or Trip source was not changed. This draft exists only in Minder.")
                    .foregroundStyle(.secondary)
            }
            Section("Local audit") {
                LabeledContent("Target", value: outcome.targetKind)
                LabeledContent("Task", value: outcome.task ?? "Not retained")
                LabeledContent("Reviewed fields", value: outcome.appliedFieldNames.map(fieldLabel).joined(separator: ", "))
                LabeledContent("Outcome", value: "Reviewed and saved locally")
            }
            Section {
                Button("Undo local Minder draft", action: undoSavedDraft)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-proposal-undo")
                Button("Return to Today", action: closeSavedAudit)
                    .buttonStyle(.borderedProminent)
                    .tint(.minderViolet)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("assistant-proposal-audit-close")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel)
                .accessibilityIdentifier("assistant-proposal-cancel")
        }
        if phase == .review {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back to preflight", action: returnToPreflight)
            }
        }
    }

    private func remove(_ fieldName: AssistantProposalFieldName) {
        includedFieldNames.removeAll { $0 == fieldName }
    }

    private func continueToReview() {
        let preview = fixture.makePreview(includedFieldNames: includedFieldNames)
        let receipt = fixture.makeConsentedReceipt(for: preview)
        let presentation = AssistantProposalReviewPresentation(preview: preview, receipt: receipt, proposal: fixture.proposal)
        reviewPresentation = presentation
        fields = presentation.initialFields.filter(isTextOrStringsField)
        focusedField = fields.first?.name
        phase = .review
    }

    private func returnToPreflight() {
        reviewPresentation = nil
        phase = .preflight
    }

    private func decline() {
        recordMinimalDecision(.declined, then: onDecline)
    }

    private func cancel() {
        recordMinimalDecision(.cancelled, then: onCancel)
    }

    private var unresolvedFields: [AssistantProposalReviewPresentation.UnresolvedField] {
        let proposalUnresolved = reviewPresentation?.unresolvedFields ?? []
        let nonEditableValues = fixture.proposal.fields.compactMap { field -> AssistantProposalReviewPresentation.UnresolvedField? in
            guard field.uncertainty == .known, let candidate = field.candidateValue else { return nil }
            switch candidate {
            case .text, .strings:
                return Optional<AssistantProposalReviewPresentation.UnresolvedField>.none
            case .date, .boolean:
                return AssistantProposalReviewPresentation.UnresolvedField(
                    name: field.name,
                    uncertainty: .unsupported,
                    reason: "This typed value remains unresolved. Minder does not parse a displayed date or yes/no value into a save command.",
                    evidenceSummary: "Local review keeps this value separate from the saved activity."
                )
            }
        }
        return proposalUnresolved + nonEditableValues
    }

    /// `.ready` only means the proposal validated and has at least one
    /// editable field — it says nothing about whether every field actually
    /// resolved. A genuinely `.ambiguous` or `.missing` field (this view's
    /// `unresolvedFields`, rendered just above this button, via
    /// `reviewPresentation.unresolvedFields`) must block Save entirely: the
    /// person hasn't chosen a value yet, and there is nothing to save for
    /// it. `unresolvedFields` also carries a second, unrelated case this
    /// check must NOT block on — a `.known`, fully-resolved date/boolean
    /// value that simply isn't a plain-text-editable field type
    /// (`nonEditableValues` below, tagged `.unsupported`); that value is
    /// real, just excluded from the save command, which is expected and
    /// already true of the "resolved" fixture's own `start` field.
    private var saveIsAvailable: Bool {
        reviewPresentation?.availability == .ready && (reviewPresentation?.unresolvedFields.isEmpty ?? false)
    }

    private var titleIsValid: Bool {
        fields.first(where: { $0.name == .title })?
            .value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty == false
    }

    private func isTextOrStringsField(_ field: AssistantProposalReviewPresentation.EditableField) -> Bool {
        guard let proposalField = fixture.proposal.fields.first(where: { $0.name == field.name }),
              let candidate = proposalField.candidateValue else { return false }
        switch candidate {
        case .text, .strings: return true
        case .date, .boolean: return false
        }
    }

    private func save() {
        do {
            try AssistantProposalReviewMutationGate.perform(revalidate: revalidate) {
                let preview = fixture.makePreview(includedFieldNames: includedFieldNames)
                let receipt = fixture.makeConsentedReceipt(for: preview)
                let command = try AssistantReviewedCommand(
                    preview: preview,
                    receipt: receipt,
                    proposal: fixture.proposal,
                    editedFields: fields
                )
                let saved = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: modelContext)
                savedProposalID = command.proposalID
                auditOutcome = saved.audit.privacySafeEncoding
                reviewPresentation = nil
                phase = .audit
            }
        } catch AssistantReviewedCommandError.missingTitle {
            operationError = "Add a title before saving this local activity."
        } catch let AssistantProposalReviewFlowError.stale(reason) {
            operationError = reason
        } catch {
            operationError = "Minder kept this suggestion unchanged because it could not confirm a safe local save."
        }
    }

    private func undoSavedDraft() {
        guard let savedProposalID else { return }
        do {
            try AssistantProposalReviewMutationGate.perform(revalidate: revalidate) {
                try AssistantReviewedCommandApplicationStore.undo(requestID: fixture.initialPreview.requestID, proposalID: savedProposalID, in: modelContext)
                self.savedProposalID = nil
                auditOutcome = nil
                phase = .review
            }
        } catch {
            operationError = "Minder could not undo that local draft. The selected source was not changed."
        }
    }

    private func recordMinimalDecision(_ decision: AssistantConsentDecision, then action: () -> Void) {
        guard recordsDecisionOnExit else {
            action()
            dismiss()
            return
        }
        do {
            try AssistantReviewAuditStore.recordMinimalDecision(
                decision,
                preview: fixture.initialPreview,
                in: modelContext
            )
            action()
            dismiss()
        } catch {
            operationError = "Minder could not record this local decision, so it left the review open."
        }
    }

    private var navigationTitle: String {
        switch phase {
        case .preflight: "Review suggestion"
        case .review: "Review suggestion"
        case .audit: "Local save record"
        }
    }

    private func closeSavedAudit() {
        onSave()
        dismiss()
    }

    private func fieldLabel(_ rawValue: String) -> String {
        AssistantProposalFieldName(rawValue: rawValue)?.label ?? rawValue
    }
}

@MainActor
enum AssistantProposalReviewMutationGate {
    /// One shared action boundary for reviewed Save and Undo. A stale Day or
    /// selected record must prevent the store call altogether, not merely
    /// replace a successful result after it has mutated local state.
    static func perform(
        revalidate: () -> String?,
        mutation: () throws -> Void
    ) throws {
        if let reason = revalidate() { throw AssistantProposalReviewFlowError.stale(reason) }
        try mutation()
    }
}

private enum AssistantProposalReviewFlowError: Error { case stale(String) }

extension AssistantBoundedTask {
    var label: String {
        switch self {
        case .analyzeSelectedItem: "Analyze selected item"
        case .extractTimeAndLocation: "Extract time and location"
        case .organizeNotes: "Organize notes"
        }
    }
}

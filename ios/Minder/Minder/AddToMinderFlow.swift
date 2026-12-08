import SwiftData
import SwiftUI

/// A review-before-save editor for local details attached to one exact imported occurrence.
/// It never edits Calendar data and only hands a normalized, reviewed draft to the overlay store.
struct AddToMinderFlow: View {
    private enum Field: Hashable { case arrivalInstructions, people, notes, reminders, relatedTasks }

    let activity: ActivityOccurrence
    private let isEditingExistingDetails: Bool
    private let onSavedDraft: (_ receipt: MinderOverlayMutationReceipt, _ saved: ImportedMinderDetailsDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var arrivalInstructions: String
    @State private var peopleText: String
    @State private var notesText: String
    @State private var remindersText: String
    @State private var relatedTasksText: String
    @State private var reviewedDraft: ImportedMinderDetailsDraft?
    @State private var isReviewing = false
    @State private var errorMessage: String?
    @State private var showsMoreDetails = false
    @State private var showsAbsentOptionalDetails = false
    @FocusState private var focusedField: Field?
    @AccessibilityFocusState private var errorIsFocused: Bool

    /// The primary initializer accepts every local field already attached to this exact occurrence.
    init(
        activity: ActivityOccurrence,
        existing: ImportedMinderDetailsDraft = .init(),
        onSaved: @escaping (_ receipt: MinderOverlayMutationReceipt, _ saved: ImportedMinderDetailsDraft) -> Void
    ) {
        self.activity = activity
        self.onSavedDraft = onSaved
        let normalized = existing.normalized
        self.isEditingExistingDetails = !normalized.isEmpty
        _arrivalInstructions = State(initialValue: normalized.arrivalInstructions)
        _peopleText = State(initialValue: normalized.people.joined(separator: ", "))
        _notesText = State(initialValue: normalized.localNotes.joined(separator: "\n"))
        _remindersText = State(initialValue: normalized.reminders.joined(separator: "\n"))
        _relatedTasksText = State(initialValue: normalized.tasks.joined(separator: "\n"))
        _showsMoreDetails = State(initialValue: !normalized.people.isEmpty || !normalized.localNotes.isEmpty || !normalized.reminders.isEmpty || !normalized.tasks.isEmpty)
    }

    /// Compatibility initializer until the Today integration passes structured local fields.
    init(
        activity: ActivityOccurrence,
        existingText: String = "",
        onSaved: @escaping (_ receipt: MinderOverlayMutationReceipt, _ savedText: String) -> Void
    ) {
        self.init(activity: activity, existing: .init(arrivalInstructions: existingText)) { receipt, draft in
            onSaved(receipt, draft.arrivalInstructions)
        }
    }

    var body: some View {
        NavigationStack {
            editor
                .navigationDestination(isPresented: $isReviewing) { review }
        }
    }

    private var editor: some View {
        Form {
            Section { activityContext }
            Section("Editable in Minder") {
                Text("The title, time, and location stay linked to Calendar. Minder saves only the details you review.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("minder-details-error")
                        .accessibilityFocused($errorIsFocused)
                }
            }
            textSection("Arrival instructions", prompt: "Add the entrance, pickup spot, or handoff note", text: $arrivalInstructions, field: .arrivalInstructions, identifier: "minder-detail-field")
            Section {
                DisclosureGroup("Add more details", isExpanded: $showsMoreDetails) {
                    Text("People, notes, reminders, and related tasks stay in Minder.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    textField("People", prompt: "Add names, separated by commas", text: $peopleText, field: .people, identifier: "minder-people-field")
                    textField("Notes", prompt: "Add one note per line", text: $notesText, field: .notes, identifier: "minder-notes-field")
                    textField("Reminders", prompt: "Add one reminder per line", text: $remindersText, field: .reminders, identifier: "minder-reminders-field")
                    textField("Related tasks", prompt: "Add one related task per line", text: $relatedTasksText, field: .relatedTasks, identifier: "minder-related-tasks-field")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            Button("Review details") { reviewDraft() }
                .buttonStyle(MinderPrimaryButtonStyle())
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.minderCanvas)
                .accessibilityIdentifier("review-minder-detail")
        }
        .navigationTitle(isEditingExistingDetails ? "Edit Minder details" : "Add Minder details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
    }

    private func textSection(_ title: String, prompt: String, text: Binding<String>, field: Field, identifier: String) -> some View {
        Section(title) {
            textField(title, prompt: prompt, text: text, field: field, identifier: identifier)
            Text("Type, paste, or use the dictation key on your iPhone keyboard. Minder saves reviewed text, not audio.")
                .font(.footnote)
                .foregroundStyle(.minderSecondaryInk)
        }
    }

    private func textField(_ title: String, prompt: String, text: Binding<String>, field: Field, identifier: String) -> some View {
        TextField(prompt, text: text, axis: .vertical)
            .lineLimit(3...10)
            .focused($focusedField, equals: field)
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
            .onChange(of: text.wrappedValue) { _, _ in errorMessage = nil }
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                    MinderStatusBadge(title: "Calendar · read-only", systemImage: "calendar", tone: .neutral)
                    activityContext
                }
                .minderCard()
                VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                    MinderSectionHeader("Details to save", detail: "This exact draft is the only content Minder will save.")
                    ForEach(reviewFactPartition.presentFacts) { fact in
                        LabeledContent(fact.label) {
                            Text(fact.value)
                                .multilineTextAlignment(.trailing)
                                .textSelection(.enabled)
                                .accessibilityIdentifier(fact.id == "arrival-instructions" ? "reviewed-minder-detail" : "reviewed-minder-\(fact.id)")
                        }
                    }
                    if reviewFactPartition.hasAbsentOptionalFacts {
                        DisclosureGroup(reviewFactPartition.absentSummaryTitle, isExpanded: $showsAbsentOptionalDetails) {
                            ForEach(reviewFactPartition.absentOptionalLabels, id: \.self) { label in
                                Text("\(label) not added")
                            }
                        }
                        .accessibilityHint("Shows optional Minder details that are not included in this reviewed draft.")
                        .accessibilityValue(showsAbsentOptionalDetails ? "Expanded" : "Collapsed")
                        .accessibilityIdentifier("minder-review-absent-optional-details")
                    }
                }
                .minderCard(.raised)
                Label("Your family calendar stays unchanged.", systemImage: "calendar.badge.checkmark")
                    .font(.subheadline)
                    .minderCard(.gold)
            }
        }
        .padding(MinderLayout.contentInset)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Text("Save only the reviewed local details above. Calendar stays read-only.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Save details", action: saveReviewedDraft)
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .padding(.horizontal)
                    .padding(.vertical, MinderLayout.compactSpacing)
                    .background(Color.minderCanvas)
                    .accessibilityIdentifier("save-to-minder")
            }
        }
        .navigationTitle("Review details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back to edit") { isReviewing = false } } }
    }

    private var reviewFactPartition: ReviewFactPartition {
        guard let draft = reviewedDraft else {
            return ReviewFactPartition(
                presentFacts: [],
                optionalLabels: ["Arrival instructions", "People", "Notes", "Reminders", "Related tasks"]
            )
        }
        var facts = [ReviewPresentationFact]()
        if !draft.arrivalInstructions.isEmpty { facts.append(.init(id: "arrival-instructions", label: "Arrival instructions", value: draft.arrivalInstructions)) }
        appendList(&facts, label: "People", values: draft.people, id: "people")
        appendList(&facts, label: "Notes", values: draft.localNotes, id: "notes")
        appendList(&facts, label: "Reminders", values: draft.reminders, id: "reminders")
        appendList(&facts, label: "Related tasks", values: draft.tasks, id: "related-tasks")
        return ReviewFactPartition(
            presentFacts: facts,
            optionalLabels: ["Arrival instructions", "People", "Notes", "Reminders", "Related tasks"]
        )
    }

    private func appendList(_ facts: inout [ReviewPresentationFact], label: String, values: [String], id: String) {
        guard !values.isEmpty else { return }
        facts.append(.init(id: id, label: label, value: values.joined(separator: "\n")))
    }

    private var activityContext: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(activity.emoji) \(activity.childName) — \(activity.title)").font(.headline)
            Text(activity.start.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.minderSecondaryInk)
            if let locationName = activity.locationName { Label(locationName, systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(.minderSecondaryInk) }
        }
        .accessibilityElement(children: .combine)
    }

    private func reviewDraft() {
        // This is the one normalization boundary. The review and save use the same value.
        let normalized = ImportedMinderDetailsDraft(arrivalInstructions: arrivalInstructions, people: commaSeparated(peopleText), localNotes: lineSeparated(notesText), reminders: lineSeparated(remindersText), tasks: lineSeparated(relatedTasksText)).normalized
        guard !normalized.isEmpty else {
            errorMessage = "Add at least one Minder detail before reviewing."
            errorIsFocused = true
            focusedField = .arrivalInstructions
            return
        }
        reviewedDraft = normalized
        isReviewing = true
    }

    private func saveReviewedDraft() {
        guard let reviewedDraft else { return }
        do {
            let receipt = try MinderOverlayStore.saveLocalDetailsWithReceipt(
                reviewedDraft,
                for: activity,
                in: modelContext
            )
            onSavedDraft(receipt, reviewedDraft)
            dismiss()
        } catch {
            errorMessage = "Minder could not save these details. Try again."
            isReviewing = false
            errorIsFocused = true
        }
    }

    private func commaSeparated(_ value: String) -> [String] { value.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    private func lineSeparated(_ value: String) -> [String] { value.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) }
}

import SwiftUI
import SwiftData

struct ReviewPresentationFact: Identifiable, Equatable {
    let id: String
    let label: String
    let value: String
}

/// Keeps the review's actual draft content first while making intentionally unadded
/// optional details explicit on demand. The summary names fields only; it never
/// suggests that a source was checked, changed, or unavailable.
struct ReviewFactPartition: Equatable {
    let presentFacts: [ReviewPresentationFact]
    let absentOptionalLabels: [String]

    init(presentFacts: [ReviewPresentationFact], optionalLabels: [String]) {
        self.presentFacts = presentFacts
        let presentLabels = Set(presentFacts.map(\.label))
        absentOptionalLabels = optionalLabels.filter { !presentLabels.contains($0) }
    }

    var hasAbsentOptionalFacts: Bool { !absentOptionalLabels.isEmpty }

    var absentSummaryTitle: String {
        "Optional details not added (\(absentOptionalLabels.count))"
    }

}

enum ReviewSaveEffect {
    static func message(scheduleKind: MinderActivityScheduleKind, isEditingExistingActivity: Bool) -> String {
        if isEditingExistingActivity {
            return scheduleKind == .task
                ? "Choosing Save changes will update this task in Minder. Calendar stays unchanged."
                : "Choosing Save changes will update this activity in Minder. Calendar stays unchanged."
        }
        return scheduleKind == .task
            ? "Choosing Save task will save this task in Minder. Calendar stays unchanged."
            : "Choosing Save activity will save this activity in Minder. Calendar stays unchanged."
    }
}

struct MinderActivityEditor: View {
    let activity: MinderActivity?
    let selectedDay: Date
    let incomingContext: SharedActivityIncomingContext?
    let onCancel: () -> Void
    let onKeepIncoming: () -> Void
    let onDiscardIncoming: () -> Bool
    let onStartManualTravel: () -> Void
    let onSaved: (MinderActivity, UUID?) -> Void
    private let allowsManualTravelIntake: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var draft: MinderActivityDraft
    @State private var peopleText: String
    @State private var notesText: String
    @State private var packingText: String
    @State private var remindersText: String
    @State private var tasksText: String
    @State private var isReviewing = false
    @State private var showsDiscardConfirmation = false
    @State private var showsCancelConfirmation = false
    @State private var hasUnsavedChanges = false
    @State private var errorMessage: String?
    @State private var isColorInputValid = true
    @State private var showsOptionalDetails = false
    @State private var showsAbsentOptionalDetails = false
    @FocusState private var titleFocused: Bool
    @AccessibilityFocusState private var errorFocused: Bool

    @MainActor init(
        activity: MinderActivity?,
        selectedDay: Date,
        initialDraft: MinderActivityDraft? = nil,
        incomingContext: SharedActivityIncomingContext? = nil,
        onCancel: @escaping () -> Void,
        onKeepIncoming: @escaping () -> Void = {},
        onDiscardIncoming: @escaping () -> Bool = { false },
        onStartManualTravel: @escaping () -> Void = {},
        onSaved: @escaping (MinderActivity, UUID?) -> Void
    ) {
        self.activity = activity
        self.selectedDay = selectedDay
        self.incomingContext = incomingContext
        self.onCancel = onCancel
        self.onKeepIncoming = onKeepIncoming
        self.onDiscardIncoming = onDiscardIncoming
        self.onStartManualTravel = onStartManualTravel
        self.onSaved = onSaved
        allowsManualTravelIntake = activity == nil && initialDraft == nil && incomingContext == nil
        let initial = activity.map(MinderActivityDraft.init(activity:)) ?? initialDraft ?? .new(on: selectedDay)
        _draft = State(initialValue: initial)
        _peopleText = State(initialValue: initial.people.joined(separator: ", "))
        _notesText = State(initialValue: initial.notes.joined(separator: "\n"))
        _packingText = State(initialValue: initial.packingItems.joined(separator: "\n"))
        _remindersText = State(initialValue: initial.reminders.joined(separator: "\n"))
        _tasksText = State(initialValue: initial.tasks.joined(separator: "\n"))
        _showsOptionalDetails = State(initialValue: Self.hasOptionalDetails(initial))
    }

    var body: some View {
        NavigationStack {
            if isReviewing {
                review
            } else {
                editor
            }
        }
        .interactiveDismissDisabled(incomingContext == nil && hasUnsavedChanges)
        .onChange(of: draft) { _, _ in hasUnsavedChanges = true }
        .onChange(of: draft.scheduleKind) { _, scheduleKind in
            supplyScheduleDefaultsIfNeeded(for: scheduleKind)
        }
        .onChange(of: peopleText) { _, _ in hasUnsavedChanges = true }
        .onChange(of: notesText) { _, _ in hasUnsavedChanges = true }
        .onChange(of: packingText) { _, _ in hasUnsavedChanges = true }
        .onChange(of: remindersText) { _, _ in hasUnsavedChanges = true }
        .onChange(of: tasksText) { _, _ in hasUnsavedChanges = true }
    }

    private var editor: some View {
        Form {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .accessibilityFocused($errorFocused)
                        .accessibilityIdentifier("activity-editor-error")
                }
            }

            if let incomingContext {
                SharedActivityIncomingSummary(context: incomingContext)
            }

            if allowsManualTravelIntake {
                Section {
                    Button("Paste a travel confirmation", action: onStartManualTravel)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("start-manual-travel")
                } header: {
                    Text("Travel")
                } footer: {
                    Text("Use this when your travel app does not offer a useful Share action. You will review every field before saving.")
                }
            }

            Section(draft.scheduleKind == .task ? "Task" : "Activity") {
                TextField("Title", text: $draft.title)
                    .focused($titleFocused)
                    .accessibilityIdentifier("activity-title")

                Picker("When", selection: $draft.scheduleKind) {
                    Text("Date and time").tag(MinderActivityScheduleKind.timed)
                    Text("All day").tag(MinderActivityScheduleKind.allDay)
                    Text("Unscheduled").tag(MinderActivityScheduleKind.unscheduled)
                    Text("Task (no time)").tag(MinderActivityScheduleKind.task)
                }
                .accessibilityIdentifier("activity-schedule-kind")

                if draft.scheduleKind.requiresSchedule {
                    DatePicker(
                        "Starts",
                        selection: requiredStart,
                        displayedComponents: draft.scheduleKind == .allDay ? .date : [.date, .hourAndMinute]
                    )
                    DatePicker(
                        incomingContext?.usesDefaultEndTime == true ? "Ends (needs review)" : "Ends",
                        selection: requiredEnd,
                        displayedComponents: draft.scheduleKind == .allDay ? .date : [.date, .hourAndMinute]
                    )
                }
            }

            Section("Where") {
                TextField("Location", text: $draft.locationName)
            }

            Section {
                DisclosureGroup("Add optional details", isExpanded: $showsOptionalDetails) {
                    Text("People, notes, packing, reminders, and tasks stay in Minder.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextField("People, separated by commas", text: $peopleText)
                    TextField("Notes, one per line", text: $notesText, axis: .vertical).lineLimit(2...6)
                    TextField("Things to bring, one per line", text: $packingText, axis: .vertical).lineLimit(2...6)
                    TextField("Reminders, one per line", text: $remindersText, axis: .vertical).lineLimit(2...6)
                    TextField("Related tasks, one per line", text: $tasksText, axis: .vertical).lineLimit(2...6)
                    Divider()
                    Text("Appearance")
                        .font(.subheadline.weight(.semibold))
                    TextField("Emoji", text: $draft.emoji)
                    ActivityColorSelection(
                        selection: $draft.color,
                        isHexValid: $isColorInputValid,
                        identifierPrefix: "minder-activity"
                    )
                }
                .accessibilityHint("Shows optional Minder-only details")
            }

            Section {
                Text("Minder saves only the details you review. It does not change Calendar.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if incomingContext != nil {
                Section {
                    Button("Discard shared draft", role: .destructive) {
                        showsDiscardConfirmation = true
                    }
                    .accessibilityIdentifier("discard-shared-draft")
                } footer: {
                    Text("Discard removes this shared draft without creating an activity. Your source app stays unchanged.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            primaryActionButton(draft.scheduleKind == .task ? "Review task" : "Review activity", identifier: "review-activity", action: prepareReview)
        }
        .navigationTitle(incomingContext == nil ? editorTitle : "Review shared selection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if incomingContext == nil {
                    Button("Cancel") {
                        if hasUnsavedChanges {
                            showsCancelConfirmation = true
                        } else {
                            onCancel()
                        }
                    }
                } else {
                    Button("Keep for later") {
                        onKeepIncoming()
                    }
                    .accessibilityIdentifier("keep-shared-draft")
                }
            }
        }
        .confirmationDialog(
            "Discard this shared draft?",
            isPresented: $showsDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("Discard shared draft", role: .destructive) {
                if !onDiscardIncoming() {
                    errorMessage = "Minder could not discard this shared draft. It is still available for later."
                    errorFocused = true
                }
            }
            Button("Keep for later", role: .cancel) {}
        } message: {
            Text("No activity will be created. This removes only this pending shared draft.")
        }
        .confirmationDialog(
            "Discard your changes?",
            isPresented: $showsCancelConfirmation,
            titleVisibility: .visible
        ) {
            Button("Discard changes", role: .destructive) { onCancel() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Your changes have not been saved.")
        }
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                    MinderStatusBadge(
                        title: draft.scheduleKind == .task ? "Task draft" : "Activity draft",
                        systemImage: "doc.text",
                        tone: .violet
                    )
                Text("\(draft.emoji) \(draft.title)").font(.headline)
                Text(scheduleSummary)
                    .accessibilityIdentifier("activity-review-schedule")
                if !draft.locationName.isEmpty {
                    Label(draft.locationName, systemImage: "mappin.and.ellipse")
                }
                if incomingContext?.usesDefaultEndTime == true {
                    Text("End time needs review. This one-hour end was not extracted from the shared selection.")
                        .font(.subheadline)
                        .accessibilityIdentifier("shared-review-end-needs-review")
                }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .minderCard(.raised)

                VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                    MinderSectionHeader(
                        "Details to save",
                        detail: "Minder saves the reviewed details shown here."
                    )
                    ForEach(reviewDetailPartition.presentFacts) { fact in
                        reviewFact(fact)
                    }
                    if reviewDetailPartition.hasAbsentOptionalFacts {
                        DisclosureGroup(reviewDetailPartition.absentSummaryTitle, isExpanded: $showsAbsentOptionalDetails) {
                            ForEach(reviewDetailPartition.absentOptionalLabels, id: \.self) { label in
                                Text("\(label) not added")
                            }
                        }
                        .accessibilityHint("Shows optional Minder details that are not included in this reviewed draft.")
                        .accessibilityValue(showsAbsentOptionalDetails ? "Expanded" : "Collapsed")
                        .accessibilityIdentifier("activity-review-absent-optional-details")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .minderCard()

            }
        }
        .padding(MinderLayout.contentInset)
        .background(Color.minderCanvas)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Text(
                    ReviewSaveEffect.message(
                        scheduleKind: draft.scheduleKind,
                        isEditingExistingActivity: activity != nil
                    )
                )
                    .accessibilityIdentifier("activity-review-save-effect")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                primaryActionButton(
                    activity == nil ? (draft.scheduleKind == .task ? "Save task" : "Save activity") : "Save changes",
                    identifier: "save-activity",
                    action: save
                )
            }
        }
        .navigationTitle("Review before saving")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Back to edit") { isReviewing = false }
            }
        }
    }

    private func primaryActionButton(
        _ title: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(title, action: action)
            .buttonStyle(MinderPrimaryButtonStyle())
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color.minderCanvas)
            .accessibilityIdentifier(identifier)
    }

    private static func hasOptionalDetails(_ draft: MinderActivityDraft) -> Bool {
        !draft.people.isEmpty ||
            !draft.notes.isEmpty ||
            !draft.packingItems.isEmpty ||
            !draft.reminders.isEmpty ||
            !draft.tasks.isEmpty ||
            draft.emoji != MinderActivity.defaultEmoji ||
            draft.color != MinderActivity.defaultColor
    }

    private var requiredStart: Binding<Date> {
        Binding(
            get: { draft.start ?? selectedDay },
            set: { draft.start = $0 }
        )
    }

    private var requiredEnd: Binding<Date> {
        Binding(
            get: { draft.end ?? (draft.start ?? selectedDay).addingTimeInterval(3_600) },
            set: { draft.end = $0 }
        )
    }

    private var scheduleSummary: String {
        if draft.scheduleKind == .task { return "No date or time" }
        guard draft.scheduleKind.requiresSchedule, let start = draft.start else { return "Unscheduled" }
        if draft.scheduleKind == .allDay {
            return "All day · \(start.formatted(date: .abbreviated, time: .omitted))"
        }
        let startText = start.formatted(date: .abbreviated, time: .shortened)
        guard let end = draft.end else { return "Starts \(startText)" }
        if Calendar.current.isDate(start, inSameDayAs: end) {
            let date = start.formatted(date: .abbreviated, time: .omitted)
            let startTime = start.formatted(date: .omitted, time: .shortened)
            let endTime = end.formatted(date: .omitted, time: .shortened)
            return "\(date) · \(startTime)–\(endTime)"
        }
        return "\(startText) – \(end.formatted(date: .abbreviated, time: .shortened))"
    }

    private var reviewDetailPartition: ReviewFactPartition {
        let facts = [
            reviewFact("People", values: draft.people, id: "people"),
            reviewFact("Notes", values: draft.notes, id: "notes"),
            reviewFact("Things to bring", values: draft.packingItems, id: "packing-items"),
            reviewFact("Reminders", values: draft.reminders, id: "reminders"),
            reviewFact("Tasks", values: draft.tasks, id: "tasks")
        ].compactMap { $0 }
        return ReviewFactPartition(
            presentFacts: facts,
            optionalLabels: ["People", "Notes", "Things to bring", "Reminders", "Tasks"]
        )
    }

    private func reviewFact(_ title: String, values: [String], id: String) -> ReviewPresentationFact? {
        guard !values.isEmpty else { return nil }
        return .init(id: id, label: title, value: values.joined(separator: "\n"))
    }

    private func reviewFact(_ fact: ReviewPresentationFact) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(fact.label).font(.subheadline.weight(.semibold))
            Text(fact.value)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private func prepareReview() {
        normalizeDraft()
        guard isColorInputValid else {
            errorMessage = "Enter a color as #RRGGBB before reviewing."
            errorFocused = true
            return
        }
        do {
            try MinderActivityStore.validate(draft)
            errorMessage = nil
            isReviewing = true
        } catch MinderActivityValidationError.missingTitle {
            errorMessage = "Add a title before reviewing."
            titleFocused = true
            errorFocused = true
        } catch {
            errorMessage = "The end must be after the start."
            errorFocused = true
        }
    }

    private func normalizeDraft() {
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.locationName = draft.locationName.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.people = commaList(peopleText)
        draft.notes = lineList(notesText)
        draft.packingItems = lineList(packingText)
        draft.reminders = lineList(remindersText)
        draft.tasks = lineList(tasksText)
        let emoji = draft.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.emoji = emoji.isEmpty ? "✨" : emoji
    }

    private func supplyScheduleDefaultsIfNeeded(for scheduleKind: MinderActivityScheduleKind) {
        guard scheduleKind.requiresSchedule, draft.start == nil || draft.end == nil else { return }
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: selectedDay)
        switch scheduleKind {
        case .timed:
            let scheduledDraft = MinderActivityDraft.new(on: selectedDay, calendar: calendar)
            draft.start = scheduledDraft.start
            draft.end = scheduledDraft.end
        case .allDay:
            draft.start = startOfDay
            draft.end = calendar.date(byAdding: .day, value: 1, to: startOfDay)
        case .unscheduled:
            break
        case .task:
            break
        }
    }

    private var editorTitle: String {
        if activity == nil {
            return draft.scheduleKind == .task ? "Add task" : "Add activity"
        }
        return draft.scheduleKind == .task ? "Edit task" : "Edit activity"
    }

    private func save() {
        do {
            let saved = try MinderActivityStore.apply(
                draft,
                to: activity,
                in: modelContext,
                newActivityID: incomingContext?.id
            )
            onSaved(saved, incomingContext?.id)
        } catch {
            errorMessage = "Minder could not save this activity. Try again."
            isReviewing = false
            errorFocused = true
        }
    }

    private func commaList(_ value: String) -> [String] {
        value.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func lineList(_ value: String) -> [String] {
        value.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

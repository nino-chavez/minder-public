import SwiftUI

/// A display-only description of one Today activity. The caller supplies the
/// exact imported occurrence or Minder UUID; this type never derives identity
/// from a title or any other displayed text.
struct ActivityDetailPresentation: Equatable, Identifiable {
    enum ItemKind: Equatable {
        case activity
        case task
    }

    enum Identity: Equatable, Hashable {
        case imported(ActivityIdentity)
        case minder(UUID)

        var id: String {
            switch self {
            case .imported(let identity): "imported:\(identity.occurrenceKey)"
            case .minder(let id): "minder:\(id.uuidString)"
            }
        }
    }

    enum SourceAuthority: String, Equatable {
        case calendarReadOnly
        case minderEditable

        var sourceLabel: String {
            switch self {
            case .calendarReadOnly: "Imported calendar · read-only"
            case .minderEditable: "In Minder · editable"
            }
        }
    }

    struct Fact: Equatable, Identifiable {
        let label: String
        let value: String
        var handoff: CalendarLocationHandoff? = nil

        var id: String { "\(label):\(value)" }
    }

    struct PackingRow: Equatable, Identifiable {
        let name: String
        let isPacked: Bool

        var id: String { name }
    }

    let identity: Identity
    let itemKind: ItemKind
    let authority: SourceAuthority
    let title: String
    let emoji: String
    let color: ActivityColor
    let scheduleText: String
    let statusText: String
    let isComplete: Bool
    let calendarFacts: [Fact]
    let minderFacts: [Fact]
    let packingRows: [PackingRow]
    let appearanceText: String?
    let canEditMinderDetails: Bool
    let canRemoveMinderDetails: Bool
    let canEditAppearance: Bool
    let canUseMinderDefaults: Bool
    /// A local Minder-surface treatment. Imported Calendar facts stay read-only.
    let attention: ActivityAttention?

    var id: String { identity.id }

    var navigationTitle: String { itemKind == .task ? "Task details" : "Activity details" }
    var minderSectionTitle: String {
        if authority == .calendarReadOnly { return "Editable in Minder" }
        return itemKind == .task ? "Minder task" : "Minder activity"
    }
    var completionActionTitle: String {
        switch (itemKind, isComplete) {
        case (.task, false): "Mark task complete"
        case (.task, true): "Mark task not complete"
        case (.activity, false): "Mark activity complete"
        case (.activity, true): "Mark activity not complete"
        }
    }
    var editActionTitle: String {
        guard authority == .minderEditable else {
            return canRemoveMinderDetails ? "Edit Minder details" : "Add Minder details"
        }
        return itemKind == .task ? "Edit task" : "Edit activity"
    }

    init(
        imported activity: ActivityOccurrence,
        overlay: MinderOverlaySnapshot? = nil,
        appearance: ActivityAppearanceSnapshot? = nil,
        attention: ActivityAttention? = nil,
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: Date = .now
    ) {
        identity = .imported(activity.id)
        itemKind = .activity
        authority = .calendarReadOnly
        title = activity.title
        emoji = appearance?.emoji ?? activity.emoji
        color = appearance?.color ?? activity.color
        scheduleText = Self.scheduleText(
            start: activity.start,
            end: activity.end,
            isAllDay: activity.isAllDay,
            calendar: calendar,
            locale: locale
        )
        // Imported Calendar events carry no completion state (ADR-0016).
        isComplete = false
        statusText = activity.sourceStatus == .active ? "Scheduled" : "Canceled in Calendar"
        calendarFacts = Self.importedCalendarFacts(activity, now: now)
        minderFacts = Self.importedMinderFacts(overlay)
        let packingItems = activity.packingItems + (overlay?.localPackingItems ?? []).filter {
            !activity.packingItems.contains($0)
        }
        packingRows = packingItems.map {
            PackingRow(name: $0, isPacked: overlay?.packedItems.contains($0) == true)
        }
        appearanceText = appearance.map { "\($0.emoji) \($0.color.label)" }
        canEditMinderDetails = true
        canRemoveMinderDetails = Self.hasWrittenMinderDetails(overlay)
        canEditAppearance = true
        canUseMinderDefaults = appearance != nil
        self.attention = attention
    }

    init(
        minder activity: MinderActivity,
        attention: ActivityAttention? = nil,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) {
        identity = .minder(activity.id)
        itemKind = activity.scheduleKind == .task ? .task : .activity
        authority = .minderEditable
        title = activity.title
        emoji = activity.emoji
        color = activity.color
        scheduleText = activity.scheduleKind == .task
            ? "No date or time"
            : Self.scheduleText(
                start: activity.start,
                end: activity.end,
                isAllDay: activity.scheduleKind == .allDay,
                calendar: calendar,
                locale: locale
            )
        isComplete = activity.isComplete
        if activity.scheduleKind == .task {
            statusText = isComplete ? "Completed task" : "Task"
        } else {
            statusText = isComplete ? "Complete" : (activity.scheduleKind.requiresSchedule ? "Scheduled" : "Unscheduled")
        }
        calendarFacts = []
        minderFacts = Self.minderFacts(activity)
        packingRows = activity.packingItems.map {
            PackingRow(name: $0, isPacked: activity.packedItemNames.contains($0))
        }
        appearanceText = "\(activity.emoji) \(activity.color.label)"
        canEditMinderDetails = true
        canRemoveMinderDetails = false
        canEditAppearance = true
        canUseMinderDefaults = activity.emoji != MinderActivity.defaultEmoji
            || activity.color != MinderActivity.defaultColor
        self.attention = attention
    }

    private static func importedCalendarFacts(_ activity: ActivityOccurrence, now: Date) -> [Fact] {
        var facts = [Fact(label: "Title", value: activity.title)]
        if let location = nonEmpty(activity.locationName) {
            facts.append(Fact(
                label: "Location",
                value: location,
                handoff: CalendarLocationHandoffResolver.locationHandoff(
                    locationName: location,
                    exactDestination: activity.exactDestination
                )
            ))
        } else if let destination = activity.exactDestination {
            facts.append(Fact(
                label: "Location",
                value: destination.name,
                handoff: CalendarLocationHandoffResolver.locationHandoff(
                    locationName: destination.displayAddress ?? destination.name,
                    exactDestination: destination
                )
            ))
        }
        // Join only until this occurrence ends (Nino, 2026-09-22). After that, a
        // recurring meeting's link opens the next occurrence, which reads as the
        // wrong day.
        if activity.end > now, let join = CalendarLocationHandoffResolver.joinHandoff(
            sourceURL: activity.sourceURL,
            locationName: activity.locationName,
            conferenceURL: activity.conferenceURL
        ) {
            facts.append(Fact(
                label: "Join",
                value: CalendarLocationHandoffResolver.displayName(for: join.url),
                handoff: join
            ))
        }
        if let calendar = nonEmpty(activity.sourceCalendarTitle) {
            facts.append(Fact(label: "Calendar", value: calendar))
        }
        return facts
    }

    private static func importedMinderFacts(_ overlay: MinderOverlaySnapshot?) -> [Fact] {
        [
            Fact(label: "Arrival instructions", value: nonEmpty(overlay?.detailText) ?? "No arrival instructions added"),
            Fact(label: "People", value: listValue(overlay?.localPeople ?? [], empty: "No people added")),
            Fact(label: "Notes", value: listValue(overlay?.localNotes ?? [], empty: "No notes added")),
            Fact(label: "Reminders", value: listValue(overlay?.localReminders ?? [], empty: "No reminders added")),
            Fact(label: "Related tasks", value: listValue(overlay?.localTasks ?? [], empty: "No related tasks added"))
        ]
    }

    private static func minderFacts(_ activity: MinderActivity) -> [Fact] {
        var facts = [Fact]()
        facts.append(Fact(label: "People", value: listValue(activity.people, empty: "No people added")))
        facts.append(Fact(label: "Notes", value: listValue(activity.notes, empty: "No notes added")))
        facts.append(Fact(label: "Reminders", value: listValue(activity.reminders, empty: "No reminders added")))
        facts.append(Fact(label: "Related tasks", value: listValue(activity.tasks, empty: "No related tasks added")))
        if let location = nonEmpty(activity.locationName) {
            facts.append(Fact(
                label: "Location",
                value: location,
                handoff: CalendarLocationHandoffResolver.locationHandoff(
                    locationName: location,
                    exactDestination: nil
                )
            ))
        } else {
            facts.append(Fact(label: "Location", value: "No location added"))
        }
        return facts
    }

    private nonisolated static func listValue(_ values: [String], empty: String) -> String {
        let nonEmptyValues = values.compactMap(nonEmpty)
        return nonEmptyValues.isEmpty ? empty : nonEmptyValues.joined(separator: "\n")
    }

    private static func hasWrittenMinderDetails(_ overlay: MinderOverlaySnapshot?) -> Bool {
        guard let overlay else { return false }
        return nonEmpty(overlay.detailText) != nil
            || !overlay.localPeople.compactMap(nonEmpty).isEmpty
            || !overlay.localNotes.compactMap(nonEmpty).isEmpty
            || !overlay.localReminders.compactMap(nonEmpty).isEmpty
            || !overlay.localTasks.compactMap(nonEmpty).isEmpty
            || !overlay.localPackingItems.compactMap(nonEmpty).isEmpty
    }

    private nonisolated static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func scheduleText(
        start: Date?,
        end: Date?,
        isAllDay: Bool,
        calendar: Calendar,
        locale: Locale
    ) -> String {
        guard let start else { return "Unscheduled" }
        let formatter = DateIntervalFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = isAllDay ? .none : .short
        return formatter.string(from: start, to: end ?? start)
    }
}

struct ActivityDetailActions {
    var editMinderDetails: (() -> Void)?
    var removeMinderDetails: (() -> Void)?
    var toggleCompletion: (() -> Bool)?
    var togglePacking: ((ActivityDetailPresentation.PackingRow) -> Void)?
    var editAppearance: (() -> Void)?
    var useMinderDefaults: (() -> Void)?
    var applyRoutine: (() -> Void)?
    var changeAttention: ((ActivityAttention) -> Void)?
    var askMinder: (() -> Void)?
    var undoAssistantLocalDraft: (() -> Void)?
    var reviewCalendarLocation: (() -> Void)?

    init(
        editMinderDetails: (() -> Void)? = nil,
        removeMinderDetails: (() -> Void)? = nil,
        toggleCompletion: (() -> Bool)? = nil,
        togglePacking: ((ActivityDetailPresentation.PackingRow) -> Void)? = nil,
        editAppearance: (() -> Void)? = nil,
        useMinderDefaults: (() -> Void)? = nil,
        applyRoutine: (() -> Void)? = nil,
        changeAttention: ((ActivityAttention) -> Void)? = nil,
        askMinder: (() -> Void)? = nil,
        undoAssistantLocalDraft: (() -> Void)? = nil,
        reviewCalendarLocation: (() -> Void)? = nil
    ) {
        self.editMinderDetails = editMinderDetails
        self.removeMinderDetails = removeMinderDetails
        self.toggleCompletion = toggleCompletion
        self.togglePacking = togglePacking
        self.editAppearance = editAppearance
        self.useMinderDefaults = useMinderDefaults
        self.applyRoutine = applyRoutine
        self.changeAttention = changeAttention
        self.askMinder = askMinder
        self.undoAssistantLocalDraft = undoAssistantLocalDraft
        self.reviewCalendarLocation = reviewCalendarLocation
    }
}

/// Shared Today-detail screen. It renders supplied values and forwards intent to
/// its caller; persistence, alerts, sheets, and Undo remain outside this view.
struct ActivityDetailView: View {
    let presentation: ActivityDetailPresentation
    let actions: ActivityDetailActions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @AppStorage(CalendarHandoffTarget.userDefaultsKey) private var calendarHandoffTargetRawValue = CalendarHandoffTarget.appleCalendar.rawValue
    @State private var confirmsDefaultAppearance = false

    var body: some View {
        List {
            header
            if presentation.authority == .calendarReadOnly {
                Section("Calendar · read-only") {
                    ForEach(presentation.calendarFacts) { fact in
                        factRow(fact)
                    }
                    Text("Title, time, and location come from Calendar. In Minder, you can add arrival instructions, people, notes, reminders, and tasks.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if case .imported(let identity) = presentation.identity {
                        Button("Open in Calendar", systemImage: "calendar") {
                            openInCalendar(on: identity.occurrenceStart)
                        }
                        .frame(minHeight: 44)
                        .accessibilityHint("Opens your calendar app on this event's day")
                        .accessibilityIdentifier("open-in-calendar")
                    }
                    if let reviewCalendarLocation = actions.reviewCalendarLocation {
                        Button("Choose map place") { reviewCalendarLocation() }
                            .frame(minHeight: 44)
                            .accessibilityHint("Finds Apple Maps places for this Calendar location, then asks you to choose one")
                            .accessibilityIdentifier("review-calendar-location")
                    }
                }
            }
            minderSection
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .navigationTitle(presentation.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Hands off to the calendar app chosen in Settings, falling back to
    /// Apple Calendar when it is not installed (PRD line 410: provider-specific
    /// actions fail closed). Every target lands on the event's day; none accepts
    /// an external event identifier (`CalendarHandoffTarget` has the sourcing).
    private func openInCalendar(on date: Date) {
        let preferred = CalendarHandoffTarget(rawValue: calendarHandoffTargetRawValue) ?? .appleCalendar
        let resolved = CalendarHandoffTarget.resolve(preferred: preferred) { probe in
            UIApplication.shared.canOpenURL(probe)
        }
        guard let url = resolved.dayURL(for: date) else { return }
        openURL(url)
    }

    private var header: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Text(presentation.emoji)
                    .font(.title)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(presentation.title).font(.headline)
                    Text(presentation.scheduleText).foregroundStyle(.minderSecondaryInk)
                    MinderStatusBadge(
                        title: presentation.statusText,
                        systemImage: presentation.isComplete ? "checkmark.circle" : "circle",
                        tone: presentation.isComplete ? .violet : .neutral
                    )
                    MinderStatusBadge(
                        title: presentation.authority.sourceLabel,
                        systemImage: presentation.authority == .calendarReadOnly ? "calendar" : "square.and.pencil",
                        tone: presentation.authority == .calendarReadOnly ? .gold : .violet
                    )
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(presentation.title), \(presentation.scheduleText), \(presentation.statusText), \(presentation.authority.sourceLabel)")
            .accessibilityIdentifier("activity-detail-header-\(presentation.id)")
        }
    }

    private var minderSection: some View {
        Section(presentation.minderSectionTitle) {
            if let action = actions.toggleCompletion {
                actionButton(
                    presentation.completionActionTitle,
                    identifier: "activity-detail-toggle-completion",
                    hint: presentation.isComplete
                        ? "Return this \(presentation.itemKind == .task ? "task" : "activity") to its incomplete state in Minder"
                        : "Mark this \(presentation.itemKind == .task ? "task" : "activity") complete in Minder",
                    action: {
                        _ = action()
                    }
                )
            }

            if let attention = presentation.attention, let action = actions.changeAttention {
                attentionControl(current: attention, action: action)
            }

            ForEach(presentation.minderFacts) { fact in
                factRow(fact)
            }

            if let appearanceText = presentation.appearanceText {
                LabeledContent("Appearance", value: appearanceText)
                    .accessibilityIdentifier("activity-detail-appearance-value")
            }

            if presentation.packingRows.isEmpty {
                LabeledContent("Packing", value: "No packing items added")
            } else {
                ForEach(presentation.packingRows) { row in
                    packingRow(row)
                }
            }

            if presentation.canEditMinderDetails, let action = actions.editMinderDetails {
                actionButton(
                    presentation.editActionTitle,
                    identifier: "activity-detail-edit-details",
                    hint: presentation.authority == .minderEditable
                        ? "Edit this Minder \(presentation.itemKind == .task ? "task" : "activity")"
                        : "Edit details stored in Minder only",
                    action: action
                )
            }
            if let action = actions.applyRoutine {
                actionButton(
                    "Apply routine",
                    identifier: "activity-detail-apply-routine",
                    hint: "Choose a routine to review before changing only Minder details for this dated activity",
                    action: action
                )
            }
            if let action = actions.askMinder {
                actionButton(
                    "Ask Minder",
                    identifier: "activity-detail-ask-minder",
                    hint: "Review a local-only fixture proposal for this exact selected record. Nothing is sent or saved.",
                    action: action
                )
            }
            if let action = actions.undoAssistantLocalDraft {
                actionButton(
                    "Undo assistant local draft",
                    identifier: "activity-detail-undo-assistant-local-draft",
                    hint: "Removes only this exact Minder activity and its local review record. The selected source remains unchanged.",
                    role: .destructive,
                    action: action
                )
            }
            if presentation.canRemoveMinderDetails, let action = actions.removeMinderDetails {
                actionButton(
                    "Remove Minder details",
                    identifier: "activity-detail-remove-details",
                    hint: "Remove only Minder details, not the calendar event",
                    role: .destructive,
                    action: action
                )
            }
            if presentation.canEditAppearance, let action = actions.editAppearance {
                actionButton(
                    "Edit appearance",
                    identifier: "activity-detail-edit-appearance",
                    hint: "Change this activity's Minder appearance",
                    action: action
                )
            }
            if presentation.canUseMinderDefaults, let action = actions.useMinderDefaults {
                Button("Use Minder defaults", role: .destructive) {
                    confirmsDefaultAppearance = true
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityHint(defaultAppearanceAccessibilityHint)
                .accessibilityIdentifier("activity-detail-use-minder-defaults")
                .alert("Use Minder defaults?", isPresented: $confirmsDefaultAppearance) {
                    Button("Use Minder defaults", role: .destructive, action: action)
                    Button("Keep custom appearance", role: .cancel) {}
                } message: {
                    Text(defaultAppearanceScopeMessage)
                        .accessibilityIdentifier("activity-detail-appearance-reset-scope")
                }
            }
        }
    }

    private func attentionControl(
        current: ActivityAttention,
        action: @escaping (ActivityAttention) -> Void
    ) -> some View {
        let visibleTitle = dynamicTypeSize >= .xxxLarge
            ? current.title
            : "Attention: \(current.title)"
        return Menu {
            ForEach(ActivityAttention.allCases, id: \.self) { choice in
                Button {
                    action(choice)
                } label: {
                    if choice == current {
                        Label(choice.title, systemImage: "checkmark")
                    } else {
                        Text(choice.title)
                    }
                }
                .accessibilityLabel("Set attention to \(choice.title)")
                .accessibilityHint("Changes this activity's attention to \(choice.title)")
                .accessibilityIdentifier("activity-attention-choice-\(choice.rawValue)")
            }
        } label: {
            HStack(spacing: 6) {
                Label(visibleTitle, systemImage: current.systemImage)
                Image(systemName: "chevron.down")
                    .font(.caption.bold())
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel("Attention for \(presentation.title): \(current.title)")
        .accessibilityHint("Choose Priority, Informational, or Hidden today")
        .accessibilityIdentifier("activity-detail-attention-\(attentionAccessibilityKey)")
    }

    private var attentionAccessibilityKey: String {
        switch presentation.identity {
        case .imported(let identity):
            let seconds = Int64(identity.occurrenceStart.timeIntervalSince1970.rounded())
            return "calendar-\(identity.sourceEventIdentifier)-\(seconds)"
        case .minder(let id):
            return "minder-\(id.uuidString)"
        }
    }

    private var defaultAppearanceScopeMessage: String {
        switch presentation.authority {
        case .calendarReadOnly:
            "Every occurrence with this exact Calendar activity identity will return to Minder’s default emoji and color. Calendar facts, Minder details, packing, completion, and other activities stay unchanged."
        case .minderEditable:
            "Only this Minder activity’s emoji and color will return to Minder defaults. Its title, schedule, location, people, notes, packing, reminders, tasks, completion, and identity stay unchanged."
        }
    }

    private var defaultAppearanceAccessibilityHint: String {
        switch presentation.authority {
        case .calendarReadOnly:
            "Restore Minder's default emoji and color for every occurrence with this exact Calendar activity identity"
        case .minderEditable:
            "Restore only this Minder activity's default emoji and color"
        }
    }

    private func factRow(_ fact: ActivityDetailPresentation.Fact) -> some View {
        Group {
            if let handoff = fact.handoff {
                Button {
                    openURL(handoff.url)
                } label: {
                    factLabeledContent(fact, emphasizesValue: true)
                }
                .buttonStyle(.plain)
                .frame(minHeight: MinderLayout.minimumControlHeight)
                .accessibilityHint(handoff.accessibilityHint)
            } else {
                factLabeledContent(fact, emphasizesValue: false)
                    .textSelection(.enabled)
            }
        }
        .accessibilityIdentifier("activity-detail-fact-\(fact.label.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }

    private func factLabeledContent(
        _ fact: ActivityDetailPresentation.Fact,
        emphasizesValue: Bool
    ) -> some View {
        LabeledContent(fact.label) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(fact.value)
                    .multilineTextAlignment(.trailing)
                if emphasizesValue {
                    // Marks a row that opens another app (Join, Directions).
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(emphasizesValue ? Color.minderViolet : Color.primary)
        }
    }

    @ViewBuilder
    private func packingRow(_ row: ActivityDetailPresentation.PackingRow) -> some View {
        if let action = actions.togglePacking {
            Button {
                action(row)
            } label: {
                HStack {
                    Image(systemName: row.isPacked ? "checkmark.circle.fill" : "circle")
                    Text(row.name)
                    Spacer()
                    Text(row.isPacked ? "Packed" : "Not packed")
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel("\(row.name), \(row.isPacked ? "packed" : "not packed")")
            .accessibilityValue(row.isPacked ? "Packed" : "Not packed")
            .accessibilityHint("Double tap to mark \(row.isPacked ? "not packed" : "packed")")
            .accessibilityIdentifier("activity-detail-packing-\(row.id)")
        } else {
            LabeledContent(row.name, value: row.isPacked ? "Packed" : "Not packed")
        }
    }

    private func actionButton(
        _ title: String,
        identifier: String,
        hint: String,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Text(title).frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityIdentifier(identifier)
    }
}

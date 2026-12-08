import SwiftUI
import UIKit

struct CalendarSetupView: View {
    @Bindable var model: CalendarSetupModel
    @Environment(\.dismiss) private var dismiss
    @State private var draftSelectedCalendarIDs: Set<String>
    @State private var draftAttentionRoles: [String: CalendarAttentionRole]

    init(model: CalendarSetupModel) {
        self.model = model
        _draftSelectedCalendarIDs = State(initialValue: model.selectedCalendarIDs)
        _draftAttentionRoles = State(initialValue: model.calendarAttentionRoles)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.accessState {
                case .notDetermined:
                    explanation
                case .fullAccess:
                    calendarSelection
                case .denied, .restricted, .writeOnly:
                    accessOff
                case .unavailable(let message):
                    unavailable(message)
                }
            }
            .navigationTitle("Calendar setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if canDismissSetup {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
        .tint(.minderViolet)
        .interactiveDismissDisabled(!canDismissSetup)
        .task { await model.prepare() }
    }

    /// Pre-permission explanation cannot be skipped; refusal belongs on the system prompt.
    private var canDismissSetup: Bool {
        switch model.accessState {
        case .notDetermined:
            false
        default:
            !model.isWorking
        }
    }

    private var explanation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 42))
                    .foregroundStyle(.minderViolet)
                    .accessibilityHidden(true)

                Text("Read the calendars you choose")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier("calendar-setup-purpose")

                Text("Choose the calendars you use for the day. Minder reads selected calendars so it can organize your day. It never changes Calendar events.")
                    .font(.body)
                    .accessibilityIdentifier("calendar-read-only-explanation")

                Text("iOS calls this Full Access because it does not offer a read-only calendar permission. Minder’s calendar connection contains no add, edit, or delete action.")
                    .font(.callout)
                    .foregroundStyle(.minderSecondaryInk)

                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.minderRose)
                        .accessibilityIdentifier("calendar-setup-error")
                }

                Button {
                    Task { await model.requestAccess() }
                } label: {
                    if model.isWorking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Continue").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(MinderPrimaryButtonStyle())
                .disabled(model.isWorking)
                .accessibilityIdentifier("continue-calendar-access")
            }
            .padding(MinderLayout.contentInset)
        }
        .background(.minderCanvas)
    }

    private var calendarSelection: some View {
        List {
            Section {
                Text("Minder will only read the calendars you select.")
                Text(draftSelectedCalendarIDs.isEmpty
                     ? "No calendars selected"
                     : selectedCalendarSummary)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("selected-calendar-summary")
                Text("Choose which selected calendars shape your day. The rest stay available for reference.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("calendar-attention-role-explanation")
            }

            if model.availableCalendars.isEmpty {
                Section("Available calendars") {
                    ContentUnavailableView(
                        "No calendars available",
                        systemImage: "calendar.badge.exclamationmark",
                        description: Text("Add an account or calendar in Settings, then return to Minder.")
                    )
                }
            } else {
                ForEach(model.availableCalendarGroups) { group in
                    Section(group.title) {
                        ForEach(group.calendars) { calendar in
                            calendarRow(calendar)
                        }
                    }
                }
            }

            Section {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("On your iPhone, open Settings, then choose Apps → Calendar → Calendar Accounts → Add Account → Google. Sign in, make sure Calendars is turned on, and confirm the calendar appears in Apple Calendar. Then return here and refresh.")
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        Button("Refresh calendars") {
                            Task { await model.prepare() }
                        }
                        .frame(minHeight: 44)
                        .disabled(model.isWorking)
                        .accessibilityIdentifier("refresh-calendar-accounts")
                    }
                    .padding(.top, 8)
                } label: {
                    Label("Don’t see your Google Calendar?", systemImage: "questionmark.circle")
                }
            } footer: {
                Text("Minder reads calendars that are available to Apple Calendar on this iPhone.")
            }

            if !draftUnavailableCalendarIDs.isEmpty {
                Section("Needs attention") {
                    Label("A previously selected calendar is no longer available. Saved Minder details stay local and may need review.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.minderGold)

                    Button("Stop using unavailable calendars", action: removeUnavailableCalendars)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("remove-unavailable-calendars")
                }
            }

            if let error = model.errorMessage {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.minderRose)
                        .accessibilityIdentifier("calendar-setup-error")
                }
            }

            Section {
                Button(action: saveSelection) {
                    if model.isWorking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Use selected calendars").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(MinderPrimaryButtonStyle())
                .disabled(draftSelectedCalendarIDs.isEmpty || model.isWorking)
                .accessibilityIdentifier("use-selected-calendars")

                Button("Not now") { dismiss() }
                    .buttonStyle(MinderSecondaryButtonStyle())
            } footer: {
                Text("Calendar events stay unchanged.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(.minderCanvas)
    }

    private var accessOff: some View {
        ContentUnavailableView {
            Label("Calendar access is off", systemImage: "calendar.badge.exclamationmark")
        } description: {
            Text("Allow Calendar access in Settings to show events. Minder will not display sample activities in their place.")
        } actions: {
            Button("Open Settings") { openSettings() }
                .buttonStyle(MinderPrimaryButtonStyle())
                .accessibilityIdentifier("open-calendar-settings")
            Button("Not now") { dismiss() }
                .buttonStyle(MinderSecondaryButtonStyle())
        }
    }

    private func unavailable(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Calendar is unavailable", systemImage: "calendar.badge.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") { Task { await model.prepare() } }
                .buttonStyle(MinderPrimaryButtonStyle())
            Button("Not now") { dismiss() }
                .buttonStyle(MinderSecondaryButtonStyle())
        }
    }

    private var selectedCalendarSummary: String {
        let count = draftSelectedCalendarIDs.count
        return "\(count) \(count == 1 ? "calendar" : "calendars") selected"
    }

    private var draftUnavailableCalendarIDs: Set<String> {
        model.unavailableCalendarIDs.intersection(draftSelectedCalendarIDs)
    }

    private func calendarRow(_ calendar: CalendarChoice) -> some View {
            VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            Button {
                toggleCalendar(calendar.id)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: draftSelectedCalendarIDs.contains(calendar.id)
                          ? "checkmark.circle.fill"
                          : "circle")
                        .foregroundStyle(draftSelectedCalendarIDs.contains(calendar.id) ? .minderViolet : .minderSecondaryInk)
                    Text(calendar.title)
                        .foregroundStyle(.minderInk)
                    Spacer()
                    Text(draftSelectedCalendarIDs.contains(calendar.id) ? "Selected" : "Not selected")
                        .font(.footnote)
                        .foregroundStyle(.minderSecondaryInk)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(calendarSelectionAccessibilityLabel(calendar))

            if draftSelectedCalendarIDs.contains(calendar.id) {
                CalendarAttentionRoleControl(
                    calendarID: calendar.id,
                    role: draftRole(for: calendar.id)
                ) { role in
                    draftAttentionRoles[calendar.id] = role
                }
                .padding(.leading, 36)
            }
        }
    }

    private func toggleCalendar(_ id: String) {
        if draftSelectedCalendarIDs.contains(id) {
            draftSelectedCalendarIDs.remove(id)
        } else {
            draftSelectedCalendarIDs.insert(id)
        }
    }

    private func removeUnavailableCalendars() {
        draftSelectedCalendarIDs.subtract(draftUnavailableCalendarIDs)
    }

    private func saveSelection() {
        Task {
            await model.saveSelectionAndRefresh(
                draftSelectedCalendarIDs,
                attentionRoles: draftAttentionRoles
            )
            if model.errorMessage == nil { dismiss() }
        }
    }

    private func draftRole(for calendarID: String) -> CalendarAttentionRole {
        draftAttentionRoles[calendarID] ?? .myDay
    }

    private func calendarSelectionAccessibilityLabel(_ calendar: CalendarChoice) -> String {
        guard draftSelectedCalendarIDs.contains(calendar.id) else {
            return "\(calendar.title), \(calendar.sourceTitle), not selected"
        }
        return "\(calendar.title), \(calendar.sourceTitle), selected calendar, \(draftRole(for: calendar.id).title)"
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

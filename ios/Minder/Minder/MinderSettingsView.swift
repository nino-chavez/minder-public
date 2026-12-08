import Foundation
import SwiftUI
import UIKit

enum MinderCalendarCapability: Equatable {
    case readSelectedCalendars
}

enum MinderSettingsCalendarStatus: Equatable {
    case connected(selectedCalendarCount: Int)
    case needsSelection
    case needsConnection
    case accessOff
    case needsAttention
    case unavailable

    var summary: String {
        switch self {
        case .connected(let count):
            return "\(count) \(count == 1 ? "calendar" : "calendars") selected"
        case .needsSelection:
            return "No calendars selected"
        case .needsConnection:
            return "Not connected"
        case .accessOff:
            return "Access is off"
        case .needsAttention:
            return "Needs attention"
        case .unavailable:
            return "Unavailable"
        }
    }
}

enum MinderSettingsPermissionStatus: Equatable {
    case notRequested
    case allowed
    case denied
    case restricted
    case unavailable

    var summary: String {
        switch self {
        case .notRequested:
            return "Not set up"
        case .allowed:
            return "On"
        case .denied:
            return "Off"
        case .restricted, .unavailable:
            return "Unavailable"
        }
    }

    var needsSettingsRecovery: Bool {
        self == .denied || self == .restricted
    }
}

enum TrustedDayActivityKitSettingsCopy {
    static func stateLabel(_ state: TrustedDayActivityKitProductionControlState) -> String {
        switch state {
        case .on: "On"
        case .off: "Off"
        case .unavailable: "Unavailable"
        }
    }

    static func footer(_ state: TrustedDayActivityKitProductionControlState) -> String {
        switch state {
        case .unavailable:
            "Live Activity is not available in this version. Minder will not save this setting or ask for permission."
        case .off, .on:
            "Off by default. Minder never asks for this permission. When enabled, it can show only a current reviewed leave time. Turning it off removes Minder’s Live Activities."
        }
    }
}

struct MinderSettingsStatus: Equatable {
    let calendar: MinderSettingsCalendarStatus
    let notifications: MinderSettingsPermissionStatus
    let location: MinderSettingsPermissionStatus

    static let calendarCapability: MinderCalendarCapability = .readSelectedCalendars

    init(
        calendarAccess: CalendarAccessState,
        selectedCalendarCount: Int,
        unavailableCalendarCount: Int = 0,
        notificationAuthorization: LeaveAlertAuthorization,
        locationAuthorization: LocationAuthorizationState
    ) {
        calendar = Self.calendarStatus(
            access: calendarAccess,
            selectedCalendarCount: selectedCalendarCount,
            unavailableCalendarCount: unavailableCalendarCount
        )
        notifications = Self.notificationStatus(notificationAuthorization)
        location = Self.locationStatus(locationAuthorization)
    }

    private static func calendarStatus(
        access: CalendarAccessState,
        selectedCalendarCount: Int,
        unavailableCalendarCount: Int
    ) -> MinderSettingsCalendarStatus {
        switch access {
        case .fullAccess where unavailableCalendarCount > 0:
            return .needsAttention
        case .fullAccess where selectedCalendarCount > 0:
            return .connected(selectedCalendarCount: selectedCalendarCount)
        case .fullAccess:
            return .needsSelection
        case .notDetermined:
            return .needsConnection
        case .denied, .restricted, .writeOnly:
            return .accessOff
        case .unavailable:
            return .unavailable
        }
    }

    private static func notificationStatus(_ authorization: LeaveAlertAuthorization) -> MinderSettingsPermissionStatus {
        switch authorization {
        case .notDetermined: .notRequested
        case .allowed: .allowed
        case .denied: .denied
        }
    }

    private static func locationStatus(_ authorization: LocationAuthorizationState) -> MinderSettingsPermissionStatus {
        switch authorization {
        case .notDetermined: .notRequested
        case .enabled: .allowed
        case .denied: .denied
        case .restricted: .restricted
        case .unavailable: .unavailable
        }
    }
}

struct MinderSettingsView: View {
    @AppStorage(CalendarHandoffTarget.userDefaultsKey) private var calendarHandoffTargetRawValue = CalendarHandoffTarget.appleCalendar.rawValue
    let status: MinderSettingsStatus
    let onManageCalendars: () -> Void
    let onResetMinderData: () -> Void
    let onDismiss: () -> Void
    let localSuggestionPreferences: LocalSuggestionPreferenceState
    let dismissedSuggestions: [LocalSuggestionDismissedPresentation]
    let onSetLocalSuggestionEnabled: (LocalSuggestionKind, Bool) -> Bool
    let onRestoreLocalSuggestion: (LocalSuggestionDismissal) -> Bool
    @ObservedObject var businessOperationsRuntime: MinderBusinessOperationsRuntime

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showsResetConfirmation = false
    @State private var suggestionActionError: String?
    @State private var currentLeaveActivityState: TrustedDayActivityKitProductionControlState = .unavailable
    @State private var systemDeliveryState: TrustedDaySystemDeliverySettingsState = .unavailable
    @State private var systemDeliveryMuted = false
    @State private var systemDeliveryQuietHours = true
    @State private var showsCloudDeleteConfirmation = false
    @State private var showsLocalRemoveConfirmation = false
    @State private var pendingDeviceApproval: String?
    @State private var pendingDeviceRejection: String?
    @State private var pendingDeviceRevocation: String?
    @ObservedObject private var personalSync: PersonalSyncSettingsModel
    let onEnablePersonalSync: () -> Void
    let onDisablePersonalSync: () -> Void
    let onRetryPersonalSync: () -> Void
    let onRecreatePersonalSyncZone: () -> Void
    let onDeletePersonalSyncCloudCopy: () -> Void
    let onRemovePersonalSyncLocalCopy: () -> Void
    let onRebindPersonalSyncAccount: () -> Void
    let onApprovePersonalSyncDevice: (String) -> Void
    let onRejectPersonalSyncDevice: (String) -> Void
    let onRevokePersonalSyncDevice: (String) -> Void

    init(
        status: MinderSettingsStatus,
        onManageCalendars: @escaping () -> Void,
        onResetMinderData: @escaping () -> Void,
        onDismiss: @escaping () -> Void = {},
        localSuggestionPreferences: LocalSuggestionPreferenceState = .init(),
        dismissedSuggestions: [LocalSuggestionDismissedPresentation] = [],
        onSetLocalSuggestionEnabled: @escaping (LocalSuggestionKind, Bool) -> Bool = { _, _ in false },
        onRestoreLocalSuggestion: @escaping (LocalSuggestionDismissal) -> Bool = { _ in false },
        businessOperationsRuntime: MinderBusinessOperationsRuntime? = nil,
        personalSync: PersonalSyncSettingsModel,
        onEnablePersonalSync: @escaping () -> Void,
        onDisablePersonalSync: @escaping () -> Void,
        onRetryPersonalSync: @escaping () -> Void,
        onRecreatePersonalSyncZone: @escaping () -> Void,
        onDeletePersonalSyncCloudCopy: @escaping () -> Void
        , onRemovePersonalSyncLocalCopy: @escaping () -> Void
        , onRebindPersonalSyncAccount: @escaping () -> Void = {}
        , onApprovePersonalSyncDevice: @escaping (String) -> Void = { _ in }
        , onRejectPersonalSyncDevice: @escaping (String) -> Void = { _ in }
        , onRevokePersonalSyncDevice: @escaping (String) -> Void = { _ in }
    ) {
        self.status = status
        self.onManageCalendars = onManageCalendars
        self.onResetMinderData = onResetMinderData
        self.onDismiss = onDismiss
        self.localSuggestionPreferences = localSuggestionPreferences
        self.dismissedSuggestions = dismissedSuggestions
        self.onSetLocalSuggestionEnabled = onSetLocalSuggestionEnabled
        self.onRestoreLocalSuggestion = onRestoreLocalSuggestion
        self.businessOperationsRuntime = businessOperationsRuntime ?? MinderBusinessOperationsRuntime()
        self.personalSync = personalSync
        self.onEnablePersonalSync = onEnablePersonalSync
        self.onDisablePersonalSync = onDisablePersonalSync
        self.onRetryPersonalSync = onRetryPersonalSync
        self.onRecreatePersonalSyncZone = onRecreatePersonalSyncZone
        self.onDeletePersonalSyncCloudCopy = onDeletePersonalSyncCloudCopy
        self.onRemovePersonalSyncLocalCopy = onRemovePersonalSyncLocalCopy
        self.onRebindPersonalSyncAccount = onRebindPersonalSyncAccount
        self.onApprovePersonalSyncDevice = onApprovePersonalSyncDevice
        self.onRejectPersonalSyncDevice = onRejectPersonalSyncDevice
        self.onRevokePersonalSyncDevice = onRevokePersonalSyncDevice
    }

    var body: some View {
        settingsWithDataAlerts
        .confirmationDialog("Approve this device?", isPresented: Binding(get: { pendingDeviceApproval != nil }, set: { if !$0 { pendingDeviceApproval = nil } }), titleVisibility: .visible) {
            Button("Approve") { if let id = pendingDeviceApproval { onApprovePersonalSyncDevice(id) }; pendingDeviceApproval = nil }
            Button("Cancel", role: .cancel) { pendingDeviceApproval = nil }
        } message: { Text("This device can sync Minder-owned private data. It cannot access Calendar events.") }
        .confirmationDialog("Reject this device?", isPresented: Binding(get: { pendingDeviceRejection != nil }, set: { if !$0 { pendingDeviceRejection = nil } }), titleVisibility: .visible) {
            Button("Reject", role: .destructive) { if let id = pendingDeviceRejection { onRejectPersonalSyncDevice(id) }; pendingDeviceRejection = nil }
            Button("Cancel", role: .cancel) { pendingDeviceRejection = nil }
        } message: { Text("This consumes this exact join request. The device stays local-only.") }
        .confirmationDialog("Revoke this device?", isPresented: Binding(get: { pendingDeviceRevocation != nil }, set: { if !$0 { pendingDeviceRevocation = nil } }), titleVisibility: .visible) {
            Button("Revoke", role: .destructive) { if let id = pendingDeviceRevocation { onRevokePersonalSyncDevice(id) }; pendingDeviceRevocation = nil }
            Button("Cancel", role: .cancel) { pendingDeviceRevocation = nil }
        } message: { Text("Future sync from this device is blocked. Existing local data on that device is not erased.") }
        .task {
            currentLeaveActivityState = await TrustedDayActivityKitLocalOptInController.productionControlState()
            systemDeliveryState = await TrustedDaySystemDeliveryPermissionController.currentState()
            systemDeliveryMuted = TrustedDaySystemDeliveryProductionController.isCurrentCandidateMuted()
            systemDeliveryQuietHours = TrustedDaySystemDeliveryProductionController.quietHoursEnabled()
        }
    }

    private var settingsWithDataAlerts: some View {
        settingsNavigation
        .tint(.minderViolet)
        .alert("Reset Minder data?", isPresented: $showsResetConfirmation) {
            Button("Reset Minder data", role: .destructive) {
                onResetMinderData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes details saved in Minder from this iPhone. Your Calendar events stay unchanged.")
        }
        .alert("Minder couldn’t update notices", isPresented: Binding(
            get: { suggestionActionError != nil },
            set: { if !$0 { suggestionActionError = nil } }
        )) {
            Button("Done", role: .cancel) { suggestionActionError = nil }
        } message: {
            Text(suggestionActionError ?? "Try again.")
        }
        .confirmationDialog("Choose what stays on this iPhone", isPresented: $showsCloudDeleteConfirmation, titleVisibility: .visible) {
            Button("Keep local data") { onDisablePersonalSync() }
            Button("Remove cloud copy", role: .destructive) { onDeletePersonalSyncCloudCopy() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Removing the private iCloud copy does not change Calendar events.") }
        .confirmationDialog("Remove local Minder sync data?", isPresented: $showsLocalRemoveConfirmation, titleVisibility: .visible) {
            Button("Remove local copy", role: .destructive) { onRemovePersonalSyncLocalCopy() }
            Button("Keep local data", role: .cancel) {}
        } message: { Text("This removes only Minder’s local sync copy from this iPhone.") }
    }

    private var settingsNavigation: some View {
        NavigationStack {
            settingsList
                .navigationTitle("Minder Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") {
                            onDismiss()
                            dismiss()
                        }
                        .accessibilityIdentifier("minder-settings-done")
                    }
                }
        }
    }

    private var settingsList: some View {
        List {
            calendarSection
            localSuggestionsSection
            if personalSync.readiness != .notConfigured {
                personalSyncSection
            }
            if currentLeaveActivityState != .unavailable {
                currentLeaveActivitySection
            }
            if systemDeliveryState != .unavailable {
                trustedDayNoticesSection
            }
            notificationSection
            locationSection
            businessOperationsSection
            privacySection
            dataSection
            aboutSection
        }
        .scrollContentBackground(.hidden)
        .background(.minderCanvas)
    }

    private var calendarSection: some View {
        Section {
            settingsRow(
                title: "Selected calendars",
                summary: status.calendar.summary,
                systemImage: "calendar"
            )

            Button(action: onManageCalendars) {
                Label("Manage calendars", systemImage: "calendar.badge.gearshape")
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Choose the calendars Minder reads")
            .accessibilityIdentifier("manage-calendars")

            Picker("Open events in", selection: $calendarHandoffTargetRawValue) {
                ForEach(CalendarHandoffTarget.allCases) { target in
                    Text(target.displayName).tag(target.rawValue)
                }
            }
            .accessibilityIdentifier("calendar-handoff-target-picker")
            .onAppear {
                // Google Calendar and Outlook were removed (no day link);
                // a stored choice of either shows and behaves as Apple Calendar.
                if CalendarHandoffTarget(rawValue: calendarHandoffTargetRawValue) == nil {
                    calendarHandoffTargetRawValue = CalendarHandoffTarget.appleCalendar.rawValue
                }
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("Minder reads only the calendars you select. \"Open in Calendar\" uses the app you pick here when it's installed, and Apple Calendar otherwise.")
        }
    }

    private var personalSyncSection: some View {
        Section {
            settingsRow(
                title: "Private iCloud sync",
                summary: personalSync.readiness.label,
                systemImage: "icloud"
            )
            switch personalSync.readiness {
            case .notConfigured:
                EmptyView()
            case .off:
                Button("Enable private iCloud sync") { onEnablePersonalSync() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("personal-sync-enable")
            case .checking, .syncing:
                ProgressView("Checking private iCloud sync")
                    .accessibilityIdentifier("personal-sync-checking")
            case .offline, .upToDate, .accountChanged, .error:
                if case .accountChanged = personalSync.readiness {
                    Button("Keep Minder data local and review this iCloud account") { onRebindPersonalSyncAccount() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("personal-sync-rebind-account")
                }
                Button("Keep Minder local-only") { onDisablePersonalSync() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("personal-sync-disable")
                Button("Retry private iCloud sync") { onRetryPersonalSync() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("personal-sync-retry")
                if case .error(.zoneMissing) = personalSync.readiness {
                    Button("Recreate private sync area") { onRecreatePersonalSyncZone() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("personal-sync-recreate-zone")
                }
                if case .upToDate = personalSync.readiness {
                    Button("Delete private iCloud copy", role: .destructive) { showsCloudDeleteConfirmation = true }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("personal-sync-delete-cloud")
                }
                Button("Remove local sync copy", role: .destructive) { showsLocalRemoveConfirmation = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("personal-sync-remove-local")
                if !personalSync.membership.pendingDeviceIDs.isEmpty || !personalSync.membership.activeDeviceIDs.isEmpty {
                    ForEach(personalSync.membership.pendingDeviceIDs, id: \.self) { id in
                        VStack(alignment: .leading) {
                            Text("Device waiting to join")
                            Text(id).font(.caption).foregroundStyle(.secondary)
                            HStack { Button("Approve") { pendingDeviceApproval = id }; Button("Reject", role: .destructive) { pendingDeviceRejection = id } }
                        }
                    }
                    ForEach(personalSync.membership.activeDeviceIDs, id: \.self) { id in
                        VStack(alignment: .leading) {
                            Text("Connected device")
                            Text(id).font(.caption).foregroundStyle(.secondary)
                            if id != personalSync.membership.currentDeviceID { Button("Revoke device", role: .destructive) { pendingDeviceRevocation = id } }
                        }
                    }
                }
            }
        } header: {
            Text("Personal sync")
        } footer: {
            Text(personalSync.readiness.detail + " Only Minder-owned, approved fields can use private iCloud. Calendar events and source-account content never sync here.")
        }
    }

    private var notificationSection: some View {
        Section {
            settingsRow(
                title: "Leave alerts",
                summary: status.notifications.summary,
                systemImage: "bell"
            )

            if status.notifications.needsSettingsRecovery {
                Button("Open Settings") { openNotificationSettings() }
                    .frame(minHeight: 44)
                    .accessibilityHint("Open iPhone Settings to enable notifications")
                    .accessibilityIdentifier("open-notification-settings")
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("Minder asks before setting a leave alert.")
        }
    }

    private var trustedDayNoticesSection: some View {
        Section {
            settingsRow(
                title: "Trusted Day notices",
                summary: systemDeliveryState.label,
                systemImage: "bell.badge"
            )

            switch systemDeliveryState {
            case .unavailable:
                EmptyView()
            case .off(.denied):
                Button("Open Settings") { TrustedDaySystemDeliveryPermissionController.openSystemSettings() }
                    .frame(minHeight: 44)
                    .accessibilityHint("Open iPhone Settings to enable Trusted Day notices")
                    .accessibilityIdentifier("trusted-day-notices-open-settings")
            case .off:
                if case .authorized = systemDeliveryPermission {
                    Button("Enable") { Task { _ = await TrustedDaySystemDeliveryProductionController.setOptedIn(true); systemDeliveryState = await TrustedDaySystemDeliveryPermissionController.currentState() } }
                        .frame(minHeight: 44)
                        .accessibilityHint("Enable Trusted Day notices")
                        .accessibilityIdentifier("trusted-day-notices-enable")
                } else {
                    Button("Request permission") { Task { systemDeliveryState = await TrustedDaySystemDeliveryPermissionController.requestAuthorizationFromExplicitSettingsTap() } }
                        .frame(minHeight: 44)
                        .accessibilityHint("Ask iPhone for notification permission")
                        .accessibilityIdentifier("trusted-day-notices-request-permission")
                }
            case .on:
                Button("Turn off") {
                    Task { _ = await TrustedDaySystemDeliveryProductionController.setOptedIn(false); systemDeliveryState = await TrustedDaySystemDeliveryPermissionController.currentState() }
                }
                .frame(minHeight: 44)
                .accessibilityHint("Turn off Trusted Day notices and cancel pending notices")
                .accessibilityIdentifier("trusted-day-notices-turn-off")
                Button(systemDeliveryMuted ? "Unmute current notice" : "Mute current notice") {
                    guard TrustedDaySystemDeliveryProductionController.setCurrentCandidateMuted(!systemDeliveryMuted) else { suggestionActionError = "Minder could not update the notice setting. Try again."; return }
                    systemDeliveryMuted.toggle()
                }
                .frame(minHeight: 44)
                .accessibilityValue(systemDeliveryMuted ? "Muted" : "Not muted")
                .accessibilityIdentifier("trusted-day-notices-mute-current")
                Button(systemDeliveryQuietHours ? "Quiet hours: 10 PM–7 AM" : "Quiet hours: Off") {
                    guard TrustedDaySystemDeliveryProductionController.setQuietHoursEnabled(!systemDeliveryQuietHours) else { suggestionActionError = "Minder could not update quiet hours. Try again."; return }
                    systemDeliveryQuietHours.toggle()
                }
                .frame(minHeight: 44)
                .accessibilityValue(systemDeliveryQuietHours ? "10 PM to 7 AM" : "Off")
                .accessibilityHint("Double tap to change quiet hours between the reviewed overnight policy and off")
                .accessibilityIdentifier("trusted-day-notices-quiet-hours")
            }
        } header: {
            Text("Trusted Day notices")
        } footer: {
            Text(TrustedDaySystemDeliverySettingsCopy.footer(systemDeliveryState, quietHoursEnabled: systemDeliveryQuietHours))
        }
    }

    private var systemDeliveryPermission: TrustedDaySystemDeliveryPermission {
        if case let .off(permission) = systemDeliveryState { return permission }
        return .unavailable
    }

    private var localSuggestionsSection: some View {
        Section {
            suggestionToggle(
                kind: .departurePacking,
                title: "Packing notices for departures"
            )

            NavigationLink {
                LocalSuggestionHistoryView(
                    records: dismissedSuggestions,
                    isKindEnabled: { localSuggestionPreferences.isEnabled($0) },
                    onRestore: { dismissal in
                        guard onRestoreLocalSuggestion(dismissal) else {
                            suggestionActionError = "Minder could not restore that notice. Try again."
                            return false
                        }
                        return true
                    }
                )
            } label: {
                Label("Hidden notices", systemImage: "lightbulb.slash")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("open-local-suggestion-history")
        } header: {
            Text("Minder noticed")
        } footer: {
            Text("Optional packing notices use active Priority activities and packing saved in Minder. They stay on this iPhone, never notify you, and never change Calendar.")
        }
    }

    private func suggestionToggle(kind: LocalSuggestionKind, title: String) -> some View {
        let isEnabled = localSuggestionPreferences.isEnabled(kind)
        return Button {
            guard !onSetLocalSuggestionEnabled(kind, !isEnabled) else { return }
            suggestionActionError = "Minder could not update that notice setting. Try again."
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(isEnabled ? "Enabled" : "Muted")
                    .foregroundStyle(.minderSecondaryInk)
                Image(systemName: isEnabled ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isEnabled ? .minderViolet : .minderSecondaryInk)
            }
            .frame(minHeight: 44)
        }
        .accessibilityLabel(title)
        .accessibilityValue(isEnabled ? "Enabled" : "Muted")
        .accessibilityHint(isEnabled ? "Double tap to mute this notice kind" : "Double tap to enable this notice kind")
        .accessibilityIdentifier("local-suggestion-enabled-\(kind.rawValue)")
    }

    private var locationSection: some View {
        Section {
            settingsRow(
                title: "Travel estimates",
                summary: status.location.summary,
                systemImage: "location"
            )

            if status.location.needsSettingsRecovery {
                Button("Open Settings") { openAppSettings() }
                    .frame(minHeight: 44)
                    .accessibilityHint("Open iPhone Settings to enable location")
                    .accessibilityIdentifier("open-location-settings")
            }
        } header: {
            Text("Location")
        } footer: {
            Text("Minder uses your location only when you calculate travel time. It does not track or save your location.")
        }
    }

    private var providerActionSection: some View {
        Section {
            NavigationLink {
                ProviderActionRecoveryView()
            } label: {
                Label("Travel provider actions", systemImage: "airplane.departure")
                    .frame(minHeight: 44)
            }
            .accessibilityHint("See reviewed travel-link handoffs and recovery guidance")
            .accessibilityIdentifier("open-provider-action-recovery")
        } header: {
            Text("Travel")
        } footer: {
            Text("Provider accounts and automated provider actions are not connected. Minder can only open an exact link you reviewed from the original travel details.")
        }
    }

    private var currentLeaveActivitySection: some View {
        Section {
            Button {
                guard let toggleState else { return }
                let next = !toggleState
                Task {
                    let saved = await TrustedDayActivityKitLocalOptInController.setProductionValue(next)
                    await MainActor.run {
                        guard saved else {
                            suggestionActionError = "Minder could not update the Live Activity setting. Try again."
                            return
                        }
                        currentLeaveActivityState = next ? .on : .off
                    }
                }
            } label: {
                HStack {
                    Label("Leave-time Live Activity", systemImage: "timer")
                    Spacer()
                    Text(activityKitStateLabel)
                        .foregroundStyle(.minderSecondaryInk)
                    Image(systemName: activityKitIsEnabled ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(activityKitIsEnabled ? .minderViolet : .minderSecondaryInk)
                }
                .frame(minHeight: 44)
            }
            .disabled(toggleState == nil)
            .accessibilityValue(activityKitStateLabel)
            .accessibilityHint(activityKitAccessibilityHint)
            .accessibilityIdentifier("trusted-day-current-leave-live-activity")
        } header: {
            Text("Live Activity")
        } footer: {
            Text(activityKitFooter)
        }
    }

    private var toggleState: Bool? {
        switch currentLeaveActivityState {
        case .on: true
        case .off: false
        case .unavailable: nil
        }
    }

    private var activityKitIsEnabled: Bool { toggleState ?? false }

    private var activityKitStateLabel: String {
        TrustedDayActivityKitSettingsCopy.stateLabel(currentLeaveActivityState)
    }

    private var activityKitAccessibilityHint: String {
        guard let toggleState else {
            return "Live Activity is unavailable until Minder’s trusted current-day connection is installed"
        }
        return toggleState
            ? "Double tap to turn off and remove Minder leave-time Live Activities"
            : "Double tap to allow a current reviewed leave-time Live Activity when available"
    }

    private var activityKitFooter: String {
        TrustedDayActivityKitSettingsCopy.footer(currentLeaveActivityState)
    }

    private var privacySection: some View {
        Section {
            Label("Minder reads selected calendars. It never adds, changes, or deletes events.", systemImage: "calendar.badge.checkmark")
                .accessibilityIdentifier("calendar-read-only-boundary")
            Label("Details you add in Minder stay on this iPhone.", systemImage: "lock")
        } header: {
            Text("Privacy")
        }
    }

    private var businessOperationsSection: some View {
        BusinessOperationsSettingsView(runtime: businessOperationsRuntime)
    }

    private var householdSection: some View {
        Section {
            NavigationLink {
                HouseholdSharingSettingsView(availability: HouseholdProductionBoundary.availability(capability: nil))
            } label: {
                settingsRow(title: "Household sharing", summary: "Unavailable", systemImage: "person.2")
            }
            .accessibilityHint("Review what household sharing can and cannot do in this build")
            .accessibilityIdentifier("open-household-sharing-settings")
        } header: {
            Text("Household")
        } footer: {
            Text("Minder never shares calendars, sources, tasks, or personal details automatically.")
        }
    }

    private var dataSection: some View {
        Section {
            Button(role: .destructive) {
                showsResetConfirmation = true
            } label: {
                Label("Reset Minder data", systemImage: "trash")
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Removes saved Minder details from this iPhone after confirmation")
            .accessibilityIdentifier("reset-minder-data")
        } header: {
            Text("Minder Data")
        } footer: {
            Text("This never changes Calendar events.")
        }
    }

    private var aboutSection: some View {
        Section {
            settingsRow(title: "Minder", summary: "A calm view of the family day.", systemImage: "heart.text.square")
        } header: {
            Text("About")
        }
    }

    private func settingsRow(title: String, summary: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.minderViolet)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 12)
            Text(summary)
                .foregroundStyle(.minderSecondaryInk)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func openNotificationSettings() {
        let value: String
        if #available(iOS 16.0, *) {
            value = UIApplication.openNotificationSettingsURLString
        } else {
            value = UIApplication.openSettingsURLString
        }
        guard let url = URL(string: value) else { return }
        openURL(url)
    }
}

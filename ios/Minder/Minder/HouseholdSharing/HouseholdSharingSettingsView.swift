import SwiftUI

/// A native review surface. It names the exact consent boundary before there
/// is a signed iCloud share, rather than presenting a misleading "sync" switch.
struct HouseholdSharingSettingsView: View {
    let availability: HouseholdProductionAvailability

    var body: some View {
        List {
            Section {
                Label("Chores, errands, shopping, packing, and meal preparation", systemImage: "checklist")
                settingsRow("Sharing", value: statusLabel)
            } header: {
                Text("Household work")
            } footer: {
                Text("Personal Calendar, Reminders, messages, providers, and private Minder details are never added to a household space.")
            }

            Section {
                Label("The owner reviews the exact Minder-owned work before inviting someone.", systemImage: "person.badge.plus")
                Label("The invited person must accept. They can leave later, and the owner can revoke access.", systemImage: "person.crop.circle.badge.xmark")
                Label("Assignments and completions are proposed first, then reviewed. Minder never assigns or completes work silently.", systemImage: "checkmark.seal")
            } header: { Text("Before anything is shared") }

            Section {
                switch availability {
                case .unavailable(let explanation):
                    Label(explanation, systemImage: "lock")
                        .foregroundStyle(.secondary)
                case .readyForAuthenticatedShare:
                    Label("A signed-in iCloud participant must create or accept an explicit household share.", systemImage: "person.2")
                }
            } header: { Text("What this build can do") } footer: {
                Text("A shared copy already downloaded or exported by another person cannot be recalled. Calendar is never changed.")
            }
        }
        .navigationTitle("Household sharing")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("household-sharing-settings")
    }

    private var statusLabel: String {
        switch availability {
        case .unavailable: "Unavailable"
        case .readyForAuthenticatedShare: "Ready to review"
        }
    }

    private func settingsRow(_ label: String, value: String) -> some View {
        HStack { Text(label); Spacer(); Text(value).foregroundStyle(.secondary) }
    }
}

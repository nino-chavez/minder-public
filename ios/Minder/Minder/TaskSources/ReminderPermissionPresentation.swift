import Foundation

/// Copy for the separately initiated permission ceremony. This model cannot
/// request access; a future UI owns the person-initiated system prompt.
struct ReminderPermissionPresentation: Equatable, Sendable {
    let selectedListNames: [String]
    let systemGrantMeaning: String
    let minderUseLimitation: String
    let beforeRequestExplanation: String
    let runtimeAvailability: TaskSourceRuntimeAvailability

    init(selectedListNames: [String]) {
        self.selectedListNames = selectedListNames
        self.systemGrantMeaning = "Apple may grant Minder broad Reminders access that can include reading and changing reminders."
        self.minderUseLimitation = TaskSourcePermissionDisclosure.remindersSystemGrantMayPermitReadAndWrite.productUse
        self.beforeRequestExplanation = "Minder will ask only after you choose the exact lists to read. You can continue without connecting Reminders."
        self.runtimeAvailability = TaskSourceRuntimeBoundary.currentState().availability
    }
}

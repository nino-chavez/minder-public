import SwiftUI

/// The second, explicit choice before Minder leaves the app with a reviewed
/// lodging address or phone number. It has no save or mutation control.
struct TripSafeActionConfirmationView: View {
    let confirmation: ReviewedTravelHandoffConfirmation
    let onConfirm: () -> TripSafeActionFlowResult
    let onCancel: () -> Void
    let onCopy: (String) -> Void

    @State private var resultMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Review before opening") {
                    LabeledContent("Action", value: actionTitle)
                    if let target = confirmation.displayTarget {
                        LabeledContent(targetTitle, value: target)
                            .accessibilityIdentifier("trip-safe-action-target")
                    } else {
                        LabeledContent(targetTitle, value: "Unavailable")
                            .accessibilityIdentifier("trip-safe-action-target-unavailable")
                    }
                }

                Section("What will happen") {
                    Text(effectText)
                    Text("Minder will not save, edit, or change this Trip. It will not change Calendar.")
                        .foregroundStyle(.secondary)
                }

                if let target = confirmation.copyTarget {
                    Section("Copy instead") {
                        Button(copyTitle) {
                            onCopy(target)
                            resultMessage = "Copied the exact reviewed value. Nothing was opened."
                        }
                        .frame(minHeight: 44)
                        .accessibilityLabel("\(copyTitle): \(target)")
                        .accessibilityIdentifier("trip-safe-action-copy")
                    }
                } else {
                    Section("Availability") {
                        Label("No safe action is available for this reviewed value.", systemImage: "exclamationmark.triangle")
                            .accessibilityIdentifier("trip-safe-action-unavailable")
                    }
                }

                if let resultMessage {
                    Section("Result") {
                        Text(resultMessage)
                            .accessibilityIdentifier("trip-safe-action-result")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle("Confirm \(actionTitle)")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if confirmation.intent != nil {
                        Button("Confirm \(actionTitle)", action: confirm)
                            .buttonStyle(MinderPrimaryButtonStyle())
                            .accessibilityLabel("Confirm \(actionTitle) for \(confirmation.displayTarget ?? "unavailable value")")
                            .accessibilityHint(effectText)
                            .accessibilityIdentifier("trip-safe-action-confirm")
                    }
                    Button("Cancel", role: .cancel, action: onCancel)
                        .buttonStyle(MinderSecondaryButtonStyle())
                        .accessibilityIdentifier("trip-safe-action-cancel")
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.minderCanvas)
            }
        }
    }

    private var actionTitle: String {
        switch confirmation.action {
        case .directions: "Directions"
        case .call: "Call"
        }
    }

    private var targetTitle: String {
        switch confirmation.action {
        case .directions: "Reviewed address"
        case .call: "Reviewed number"
        }
    }

    private var copyTitle: String {
        switch confirmation.action {
        case .directions: "Copy address"
        case .call: "Copy number"
        }
    }

    private var effectText: String {
        switch confirmation.action {
        case .directions:
            "After you confirm, Minder will pass this exact reviewed address to Apple Maps for directions."
        case .call:
            "After you confirm, Minder will ask iPhone to start a call to this exact reviewed number."
        }
    }

    private func confirm() {
        switch onConfirm() {
        case .prepared, .cancelled:
            resultMessage = "This action needs a fresh review. Nothing was opened."
        case .executed(let action, _):
            switch action {
            case .directions:
                resultMessage = "Directions were handed to Apple Maps."
            case .call:
                resultMessage = "The call handoff was sent to iPhone."
            }
        case .unavailable(let reason):
            resultMessage = reason.message
        }
    }
}

private extension ReviewedTravelHandoffConfirmation {
    var copyTarget: String? {
        guard case .copyExactTarget(let target) = fallback else { return nil }
        return target
    }
}

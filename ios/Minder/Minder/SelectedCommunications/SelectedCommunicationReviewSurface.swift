import SwiftUI

/// An embeddable, honest review surface. The central day UI decides when to
/// present it; this surface never initiates a provider connection or send.
struct SelectedCommunicationReviewSurface: View {
    @Bindable var model: SelectedCommunicationReviewViewModel
    var onCorrect: (String) -> Void = { _ in }
    var onDiscard: () -> Void = {}
    var onSave: () -> Void = {}
    var onDelete: () -> Void = {}
    var onRevokeSource: () -> Void = {}
    var onOpenOriginal: () -> Void = {}
    var onUseOnlineHelp: () -> Void = {}
    @State private var correction = ""

    var body: some View {
        ContentUnavailableView {
            Label(model.title, systemImage: icon)
        } description: {
            Text(detail)
        }
        .accessibilityElement(children: .combine)
        .safeAreaInset(edge: .bottom) {
            if model.availability == .localReady {
                VStack(spacing: 8) {
                    TextField("Correct this selected item", text: $correction, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button("Discard", role: .destructive, action: onDiscard)
                        Spacer()
                        Button("Open original", action: onOpenOriginal)
                        Spacer()
                        Button("Save", action: onSave)
                    }
                    Button("Save correction") { onCorrect(correction) }
                        .disabled(correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Use online help", action: onUseOnlineHelp)
                    HStack {
                        Button("Delete selected item", role: .destructive, action: onDelete)
                            .accessibilityIdentifier("selected-communication-delete")
                        Spacer()
                        Button("Revoke source access", role: .destructive, action: onRevokeSource)
                            .accessibilityIdentifier("selected-communication-revoke-source")
                    }
                }
                .padding()
                .background(.bar)
            }
        }
        .accessibilityIdentifier("selected-communication-review-surface")
    }

    private var icon: String {
        switch model.availability {
        case .localReady: "doc.text.magnifyingglass"
        case .consentRequired: "hand.raised"
        case .hostedUnavailable, .providerOutage, .allowanceDenied, .localFallback: "lock"
        case .expired, .revoked, .deleted: "trash"
        case .linkMissing: "link.badge.plus"
        }
    }

    private var detail: String {
        switch model.availability {
        case .localReady: "Only the item you selected is available for review."
        case .consentRequired: "Local review still works. Hosted processing needs your current consent immediately before the request."
        case .hostedUnavailable: "No provider, key, data, or business authority is available. Nothing was sent."
        case .providerOutage: "Nothing was sent. You can keep reviewing the selected item locally."
        case .allowanceDenied: "Nothing was sent because current allowance or circuit approval is missing."
        case .expired: "The selected content was removed when its retention period ended."
        case .revoked: "The source was revoked and its selected content is no longer available."
        case .deleted: "The selected content and its local proposal were deleted."
        case .linkMissing: "The selected content can be reviewed, but the original item cannot be opened."
        case .localFallback: "Hosted processing did not run. You can review the selected item locally."
        }
    }
}

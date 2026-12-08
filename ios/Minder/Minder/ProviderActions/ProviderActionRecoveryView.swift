import SwiftUI

struct ProviderActionRecoveryView: View {
    @Environment(\.openURL) private var openURL
    @State private var runtime = ProviderActionRuntime()

    var body: some View {
        List {
            Section {
                Label("No provider accounts are connected", systemImage: "lock")
                Label("Minder can open only an exact HTTPS link saved from the travel details you reviewed.", systemImage: "link")
            } header: {
                Text("Travel provider actions")
            } footer: {
                Text("Minder never creates a reservation link, signs in, books, checks in, cancels, pays, unlocks, or changes Calendar. Flight, lodging, rail, rental, ride, parking, and terminal transfer actions stay manual until an exact provider agreement and review path are enabled.")
            }

            Section("Recent handoffs") {
                if runtime.receipts.isEmpty {
                    Text("No provider handoffs yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(runtime.receipts) { receipt in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(receipt.providerID)
                                .font(.headline)
                            Text(statusText(receipt.state))
                                .font(.subheadline)
                            Text(receipt.recovery)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .navigationTitle("Provider actions")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("provider-action-recovery")
    }

    private func statusText(_ state: ProviderActionReceiptState) -> String {
        switch state {
        case .readyForReview: "Ready for review"
        case .handedOffOutcomeUncertain: "Opened outside Minder — outcome unknown"
        case .cancelledBeforeHandoff: "Cancelled before opening"
        case .expired: "Link expired"
        }
    }
}

struct ProviderExternalActionReviewView: View {
    let request: ReviewedProviderHandoffRequest
    let runtime: ProviderActionRuntime
    let onOpen: (URL) -> Void
    let onDismiss: () -> Void

    @State private var showsConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Open reviewed provider link?")
                .font(.title2.weight(.bold))
            Text("Minder will open the exact link saved from the travel details you reviewed. It will not sign in, send anything, or confirm what happens next.")
            LabeledContent("Provider", value: request.providerID)
            LabeledContent("Travel item", value: request.travelKind.rawValue)
            Text(request.suppliedURL.absoluteString)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .lineLimit(3)
            Spacer()
            Button("Open provider link", systemImage: "arrow.up.right") { showsConfirmation = true }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("provider-action-open-reviewed-link")
            Button("Cancel", role: .cancel) {
                runtime.cancel(request)
                onDismiss()
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding()
        .confirmationDialog("Open reviewed provider link?", isPresented: $showsConfirmation, titleVisibility: .visible) {
            Button("Open link") {
                guard let url = runtime.confirmHandoff(request) else { return }
                onOpen(url)
                onDismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The provider will handle anything that follows. Minder cannot verify the result.")
        }
    }
}

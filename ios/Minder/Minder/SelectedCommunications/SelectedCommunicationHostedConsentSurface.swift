import SwiftUI

struct SelectedCommunicationHostedConsentSurface: View {
    @Bindable var coordinator: SelectedCommunicationHostedConsentCoordinator
    let onContinue: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Use online help?").font(.title2.bold())
            Text("Minder sends only the reviewed fields below. It never expands this to an inbox, thread, queue, or history.")
            if let preflight = coordinator.displayedPreflight {
                Group {
                    Text("Provider: \(preflight.providerDisplayName) (\(preflight.providerID))\nModel: \(preflight.modelID)\nPurpose: \(preflight.purpose)\nFields: \(preflight.fields)\nSource: \(preflight.sourceDigest)\nScope: \(preflight.scopeID)\nTarget: \(preflight.targetID)\nRetention: \(preflight.retention)\nBusiness authorization: \(preflight.businessEntitlementID)\nAllowance: \(preflight.allowanceID)\nCost receipt: \(preflight.costReceiptID)\nCircuit: \(preflight.circuitID)")
                    .font(.footnote).textSelection(.enabled)
                }.accessibilityElement(children: .combine).accessibilityLabel("Online help disclosure: provider \(preflight.providerDisplayName), model \(preflight.modelID), purpose \(preflight.purpose), fields \(preflight.fields), source \(preflight.sourceDigest), scope \(preflight.scopeID), target \(preflight.targetID), retention \(preflight.retention), business authorization \(preflight.businessEntitlementID), allowance \(preflight.allowanceID), cost \(preflight.costReceiptID), circuit \(preflight.circuitID)")
            } else {
                Text("Online help is unavailable until Minder can display a current authorization.").font(.footnote)
            }
            switch coordinator.state {
            case .asking: Button("Continue", action: onContinue).buttonStyle(.borderedProminent)
            case .unavailable: Text("Online help is not set up. Nothing was sent.")
            case .fallback(let copy): Text(copy)
            case .sending: ProgressView("Checking authorization")
            case .cancellationRequested: Text("Cancellation requested. The result is unknown until the provider confirms it.")
            case .completed: Text("Online help completed. Review the result before saving.")
            case .local: EmptyView()
            }
            Button("Back to local review") { coordinator.cancel() }
        }.padding().accessibilityIdentifier("selected-communication-hosted-consent")
    }
}

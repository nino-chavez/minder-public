import SwiftUI

struct IntelligenceReviewExplanationSection: View {
    let proposal: IntelligenceReviewProposal

    var body: some View {
        Section("Why Minder is showing this") { Text(proposal.presentation.why.text) }
        Section("Evidence") { Text(proposal.presentation.evidence.text) }
        Section("What will change") { Text(proposal.presentation.visibleEffect.text) }
        Section("Scope") { Text(proposal.presentation.scope.text) }
        if let uncertainty = proposal.presentation.uncertainty {
            Section("What is uncertain") { Text(uncertainty.text) }
        }
        Section("Recovery") {
            Text("If Minder applies a local change, Undo is available only while this exact item, version, and evidence remain current.")
        }
    }
}

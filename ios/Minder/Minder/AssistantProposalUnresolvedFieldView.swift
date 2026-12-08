import SwiftUI

/// Read-only explanation for a field that a local fixture cannot safely fill.
struct AssistantProposalUnresolvedFieldView: View {
    let field: AssistantProposalReviewPresentation.UnresolvedField

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(field.name.label): \(field.uncertainty.label)", systemImage: "questionmark.circle")
                .font(.headline)
            Text(field.reason)
                .font(.body)
            if !field.evidenceSummary.isEmpty {
                Text(field.evidenceSummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("No local evidence is available.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistant-proposal-unresolved-\(field.name.rawValue)")
    }
}

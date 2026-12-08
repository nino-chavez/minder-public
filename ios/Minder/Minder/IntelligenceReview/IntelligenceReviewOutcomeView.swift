import SwiftUI

struct IntelligenceReviewOutcomeView: View {
    let outcome: IntelligenceReviewDecisionOutcome
    let returnFocus: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            Button("Return to previous view", action: returnFocus)
                .buttonStyle(MinderPrimaryButtonStyle())
                .accessibilityIdentifier("intelligence-review-return-focus")
        }
    }

    private var title: String {
        switch outcome {
        case .applied: "Minder updated its local view"
        case .deferred: "Suggestion deferred"
        case .dismissed: "Suggestion dismissed"
        case .cancelled: "Review cancelled"
        case .rejected: "Suggestion needs a fresh review"
        }
    }

    private var symbol: String {
        switch outcome {
        case .rejected: "exclamationmark.triangle"
        case .cancelled: "xmark.circle"
        default: "checkmark.circle"
        }
    }

    private var message: String {
        switch outcome {
        case .applied: "Only the shown Minder-owned local effect was changed. No source was written."
        case .deferred: "Nothing changed. This review remains a separate local decision."
        case .dismissed: "Nothing changed in any source."
        case .cancelled: "Nothing was saved or dismissed."
        case .rejected: "The exact item or evidence changed. Review a current suggestion before doing anything."
        }
    }
}

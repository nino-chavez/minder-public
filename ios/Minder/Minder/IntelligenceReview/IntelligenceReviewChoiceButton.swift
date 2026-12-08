import SwiftUI

struct IntelligenceReviewChoiceButton: View {
    let choice: IntelligenceReviewChoice
    let choose: (IntelligenceReviewChoice) -> Void

    var body: some View {
        if choice == .applyMinderChange {
            Button(choice.label) { choose(choice) }
                .buttonStyle(MinderPrimaryButtonStyle())
                .accessibilityIdentifier("intelligence-review-choice-\(choice.rawValue)")
        } else {
            Button(choice.label) { choose(choice) }
                .buttonStyle(MinderSecondaryButtonStyle())
                .accessibilityIdentifier("intelligence-review-choice-\(choice.rawValue)")
        }
    }
}

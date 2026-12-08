import SwiftUI
import Testing
@testable import Minder

struct AdaptivePlanningLayoutTests {
    @Test func adequateRegularWidthUsesTheAdaptivePlanningCanvas() {
        #expect(AdaptivePlanningLayout.resolve(
            availableWidth: 834,
            dynamicTypeSize: .large
        ) == .regular)
    }

    @Test func narrowSplitViewUsesTheCompactBackNavigablePath() {
        #expect(AdaptivePlanningLayout.resolve(
            availableWidth: 620,
            dynamicTypeSize: .large
        ) == .compact)
    }

    @Test func accessibilityTextCollapsesBeforeControlsBecomeTooNarrow() {
        #expect(AdaptivePlanningLayout.resolve(
            availableWidth: 1_366,
            dynamicTypeSize: .accessibility3
        ) == .compact)
    }

    @Test func selectedInspectorIsCappedSoTheDayRemainsPrimary() {
        #expect(AdaptivePlanningLayout.dayColumnMinimumWidth >= 420)
        #expect(AdaptivePlanningLayout.inspectorWidth(for: 834) == 340)
        #expect(AdaptivePlanningLayout.inspectorWidth(for: 1_366) == 440)
        #expect(834 - AdaptivePlanningLayout.inspectorWidth(for: 834) > 834 / 2)
        #expect(1_366 - AdaptivePlanningLayout.inspectorWidth(for: 1_366) > 1_366 / 2)
    }
}

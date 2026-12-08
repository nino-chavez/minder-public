import SwiftUI

/// Chooses the planning presentation from the scene's usable width. It deliberately
/// has no device-name branch: an iPad in Split View and an iPhone-sized window share
/// the compact path, while an adequately wide scene keeps the collection and work visible.
enum AdaptivePlanningLayout: Equatable {
    case compact
    case regular

    /// 11-inch iPad portrait is 834 points wide. Leave room for its regular-width
    /// planning job while still collapsing a narrow Split View before controls crowd.
    static let minimumRegularWidth: CGFloat = 800

    /// Planning is the primary iPad job. A selected activity opens a capped trailing
    /// inspector so the day keeps the remaining space instead of becoming a sidebar.
    static let dayColumnMinimumWidth: CGFloat = 420
    static let inspectorMinimumWidth: CGFloat = 340
    static let inspectorIdealFraction: CGFloat = 0.36
    static let inspectorMaximumWidth: CGFloat = 440

    static func inspectorWidth(for availableWidth: CGFloat) -> CGFloat {
        let preferred = availableWidth * inspectorIdealFraction
        let availableAfterDay = max(inspectorMinimumWidth, availableWidth - dayColumnMinimumWidth)
        let upperBound = min(inspectorMaximumWidth, availableAfterDay)
        return min(max(preferred, inspectorMinimumWidth), upperBound)
    }

    static func resolve(
        availableWidth: CGFloat,
        dynamicTypeSize: DynamicTypeSize
    ) -> Self {
        guard !dynamicTypeSize.isAccessibilitySize,
              availableWidth >= minimumRegularWidth
        else {
            return .compact
        }
        return .regular
    }
}

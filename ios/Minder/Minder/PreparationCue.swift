import Foundation
import CryptoKit

struct PreparationCue: Equatable, Identifiable {
    let activityID: String
    let displayTitle: String
    let remainingCount: Int
    /// A local-only digest of the exact activity identity and incomplete packing state.
    /// It lets a dismissed cue return only after the relevant local evidence changes.
    let stateSignature: String

    var id: String { activityID }

    var remainingItemsLabel: String {
        let noun = remainingCount == 1 ? "item" : "items"
        return "\(remainingCount) \(noun) left to pack"
    }

    static func make(
        for item: TodayCardItem,
        overlays: [MinderOverlay],
        now: Date = .now
    ) -> PreparationCue? {
        guard item.canLeadToday, item.isActive, !item.isAllDay, item.sortDate > now else { return nil }

        let remainingItems: [String]
        switch item {
        case .calendar(let activity):
            // An imported event has no completion state (ADR-0016); an older
            // overlay flag must not hide its packing cue.
            guard let overlay = overlays.first(where: { $0.occurrenceKey == activity.id.occurrenceKey }) else {
                return nil
            }
            remainingItems = overlay.localPackingItems.filter { !overlay.packedItems.contains($0) }
        case .minder(let activity):
            guard activity.scheduleKind == .timed, activity.start != nil, !activity.isComplete else { return nil }
            remainingItems = activity.packingItems.filter { !activity.packedItemNames.contains($0) }
        case .trip:
            // Trip projection does not create a parallel activity or packing list.
            return nil
        case .importedTask:
            return nil
        }

        guard !remainingItems.isEmpty else { return nil }
        return PreparationCue(
            activityID: item.id,
            displayTitle: item.displayTitle,
            remainingCount: remainingItems.count,
            stateSignature: signature(activityID: item.id, remainingItems: remainingItems)
        )
    }

    private static func signature(activityID: String, remainingItems: [String]) -> String {
        let input = ([activityID] + remainingItems.sorted()).joined(separator: "\u{1F}")
        let digest = SHA256.hash(data: Data(input.utf8))
        return "v1:" + digest.map { String(format: "%02x", $0) }.joined()
    }
}

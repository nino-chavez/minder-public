import Foundation

struct DayViewSelectionPresentation: Equatable, Identifiable {
    let id: DayViewID
    let name: String
    let includedSourceCount: Int
    let isAllSources: Bool
    let isSelected: Bool

    static func make(store: DayViewStore) -> [DayViewSelectionPresentation] {
        store.dayViews.map { view in
            let count: Int
            switch view.membership {
            case .allConfigured:
                count = store.configuredSources.count
            case let .exact(sourceIDs):
                count = sourceIDs.count
            }
            return DayViewSelectionPresentation(
                id: view.id,
                name: view.name,
                includedSourceCount: count,
                isAllSources: view.kind == .builtInAllSources,
                isSelected: view.id == store.activeDayViewID
            )
        }
    }
}

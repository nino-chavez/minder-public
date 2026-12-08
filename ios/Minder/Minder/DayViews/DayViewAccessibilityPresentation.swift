import Foundation

enum DayViewAccessibilityPresentation {
    static func selectionAnnouncement(
        view: DayViewSelectionPresentation,
        excludedSourceCount: Int,
        status: SourceStatusPresentation
    ) -> String {
        let included = "\(view.includedSourceCount) source\(view.includedSourceCount == 1 ? "" : "s") included"
        let excluded = "\(excludedSourceCount) excluded"
        return "\(view.name) selected. \(included). \(excluded). \(status.title)."
    }

    static func statusHint(_ status: SourceStatusPresentation) -> String {
        switch status.kind {
        case .current: "Opens Sources"
        case .refreshing: "Opens the source currently refreshing"
        case .partial, .limited: "Opens the exact recovery route"
        case .noSources: "Choose configured sources"
        }
    }
}

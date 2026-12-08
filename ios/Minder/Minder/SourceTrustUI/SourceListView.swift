import SwiftUI

struct SourceListView: View {
    let sourceStatuses: [ProjectedSourceStatus]
    let dayViews: [DayView]
    let onRecovery: (SourceRecoveryRoute) -> Void
    var onManageViews: (() -> Void)?
    var onChooseConfiguredSources: (() -> Void)?

    var body: some View {
        List {
            Section("Configured for Minder") {
                ForEach(sourceStatuses, id: \.configuredScope.id) { status in
                    SourceStatusRow(status: status, memberships: Self.memberships(for: status.configuredScope.id, in: dayViews), onRecovery: onRecovery)
                }
            }
            Section {
                if let onManageViews {
                    Button("Manage Day views", action: onManageViews)
                        .accessibilityIdentifier("trusted-day-sources-manage-views")
                }
                if let onChooseConfiguredSources {
                    Button("Choose configured sources", action: onChooseConfiguredSources)
                        .accessibilityIdentifier("trusted-day-choose-configured-sources")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
        .navigationTitle("Sources")
        .accessibilityIdentifier("trusted-day-source-list")
    }

    /// A view that includes every configured source, such as the built-in
    /// All sources, says nothing about this one, so only exact views are named.
    static func memberships(for sourceID: ConfiguredSourceScopeID, in dayViews: [DayView]) -> [String] {
        dayViews.compactMap { view in
            switch view.membership {
            case .allConfigured:
                return nil
            case let .exact(ids):
                return ids.contains(sourceID) ? view.name : nil
            }
        }
    }

    /// The part of the freshness line after the state: when the source was last
    /// read successfully. A current source reports when it was checked; any other
    /// state reports how old its data is. Nil when there is no successful read.
    static func freshnessAge(
        of refreshState: SourceRefreshState,
        lastSuccess: Date?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String? {
        guard let lastSuccess else { return nil }
        let time = calendar.isDate(lastSuccess, inSameDayAs: now)
            ? lastSuccess.formatted(date: .omitted, time: .shortened)
            : lastSuccess.formatted(date: .abbreviated, time: .shortened)
        return refreshState == .current ? "checked \(time)" : "last updated \(time)"
    }
}

private struct SourceStatusRow: View {
    let status: ProjectedSourceStatus
    let memberships: [String]
    let onRecovery: (SourceRecoveryRoute) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            // The kind line below names the kind in words, so VoiceOver skips the icon.
            Image(systemName: status.configuredScope.adapterKind.symbolName)
                .font(.headline)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(status.configuredScope.displayName).font(.headline)
                freshness.font(.subheadline)
                Text("\(status.configuredScope.adapterKind.accessibleTitle) · read-only")
                    .font(.subheadline)
                if !memberships.isEmpty { Text("In \(memberships.joined(separator: ", "))").font(.subheadline) }
                if status.recoveryRoute.kind != .none {
                    Button(recoveryTitle) { onRecovery(status.recoveryRoute) }
                        .accessibilityLabel("\(recoveryTitle) for \(status.configuredScope.displayName)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trusted-day-source-\(status.configuredScope.id.rawValue)")
    }

    /// The state word carries the answer, so it alone is set in semibold.
    private var freshness: Text {
        let state = Text(status.refreshState.accessibleTitle).fontWeight(.semibold)
        guard let age = SourceListView.freshnessAge(of: status.refreshState, lastSuccess: status.lastSuccessfulObservationAt) else {
            return state
        }
        return Text("\(state) · \(age)")
    }

    private var recoveryTitle: String {
        switch status.recoveryRoute.kind {
        case .openSettings: "Open Settings"
        case .retryRefresh: "Try again"
        case .reconfigureSource: "Choose sources"
        case .removeFromDayView: "Edit Day view"
        case .viewSource: "Review source"
        case .openExactReview: "Compare records"
        case .none: "View sources"
        }
    }
}

private extension SourceAdapterKind {
    var accessibleTitle: String {
        switch self {
        case .calendar: "Calendar"
        case .reminders: "Reminders"
        case .taskProvider: "Task provider"
        case .minder: "Minder"
        case .trip: "Trip"
        case .selectedIntake: "Selected intake"
        }
    }

    /// The symbols the app already uses for these kinds: `calendar` in the •••
    /// menu, `checklist` for tasks, `airplane` for travel, `tray` for a source.
    var symbolName: String {
        switch self {
        case .calendar: "calendar"
        case .reminders, .taskProvider: "checklist"
        case .trip: "airplane"
        case .minder, .selectedIntake: "tray"
        }
    }
}

private extension SourceRefreshState {
    var accessibleTitle: String {
        switch self {
        case .current: "Current"
        case .refreshing: "Refreshing"
        case .stale: "Out of date"
        case .failed: "Could not refresh"
        case .removed: "No longer configured"
        case .unsupported: "Not available"
        }
    }
}

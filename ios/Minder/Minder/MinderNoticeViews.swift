import SwiftUI

/// An in-memory rendering of one exact, locally-derived Today notice.
struct MinderNoticePresentation: Identifiable {
    let suggestion: LocalSuggestion
    let item: TodayCardItem
    let cue: PreparationCue
    let title: String
    let reason: String
    let provenance: String
    let explanation: String

    var id: String { suggestion.id }

    static func active(
        items: [TodayCardItem],
        overlays: [MinderOverlay],
        preferences: LocalSuggestionPreferenceState,
        now: Date,
        selectedDay: Date? = nil
    ) -> [Self] {
        guard preferences.isEnabled(.departurePacking) else { return [] }
        let day = selectedDay ?? now
        return items.compactMap { item in
            guard Calendar.current.isDate(item.sortDate, inSameDayAs: day) else { return nil }
            guard let cue = PreparationCue.make(for: item, overlays: overlays, now: now) else { return nil }
            let target = LocalSuggestionTargetIdentity(opaqueSourceKey: cue.activityID)
            let suggestion = LocalSuggestion(
                id: "departurePacking:\(target.token.uuidString.lowercased()):\(cue.stateSignature)",
                kind: .departurePacking,
                target: target,
                evidenceDigest: cue.stateSignature,
                reason: .reviewedDepartureNeedsPacking,
                visibleEffect: .showInTodaySuggestions,
                expiresAt: item.sortDate,
                reviewDestination: .reviewedDetails(target)
            )
            let notice = Self(
                suggestion: suggestion,
                item: item,
                cue: cue,
                title: "Finish packing",
                reason: "\(cue.displayTitle) starts at \(item.sortDate.formatted(date: .omitted, time: .shortened)). \(cue.remainingItemsLabel) on your Minder packing list.",
                provenance: provenance(for: item),
                explanation: "Minder shows this because this active Priority activity has packing items saved in Minder that are not packed. It has not changed Calendar."
            )
            return preferences.isDismissed(suggestion, at: now) ? nil : notice
        }
        .sorted {
            if $0.item.sortDate != $1.item.sortDate { return $0.item.sortDate < $1.item.sortDate }
            return $0.id < $1.id
        }
    }

    private static func provenance(for item: TodayCardItem) -> String {
        switch item {
        case .calendar(let activity):
            let source = activity.sourceCalendarTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return "Local Minder packing · \(source.isEmpty ? "Calendar" : source) · read-only"
        case .minder:
            return "Local Minder activity · My day · editable"
        case .trip:
            return ""
        case .importedTask:
            return ""
        }
    }
}

struct MinderNoticeDismissedPresentation: Identifiable {
    let dismissal: LocalSuggestionDismissal
    let targetTitle: String?

    var id: String { "\(dismissal.kind.rawValue):\(dismissal.target.token.uuidString):\(dismissal.evidenceDigest)" }
    var isResolvable: Bool { targetTitle != nil }
}

struct MinderNoticeShelf: View {
    let notices: [MinderNoticePresentation]
    let onOpen: (MinderNoticePresentation) -> Void
    let onHide: (MinderNoticePresentation) -> Void
    let onMute: (MinderNoticePresentation) -> Void
    let onExplain: (MinderNoticePresentation) -> Void
    let onShowMore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinderSectionHeader("Minder noticed", detail: "Local preparation reminders. Calendar stays unchanged.")
                .accessibilityIdentifier("minder-noticed-heading")
            ForEach(Array(notices.prefix(2))) { notice in
                MinderNoticeCard(notice: notice, onOpen: { onOpen(notice) }, onHide: { onHide(notice) }, onMute: { onMute(notice) }, onExplain: { onExplain(notice) })
            }
            if notices.count > 2 {
                Button("See \(notices.count - 2) more notice\(notices.count == 3 ? "" : "s")", action: onShowMore)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("minder-notices-show-more")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("minder-noticed-shelf")
    }
}

struct MinderNoticeCard: View {
    let notice: MinderNoticePresentation
    let onOpen: () -> Void
    let onHide: () -> Void
    let onMute: () -> Void
    let onExplain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Label("Packing", systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.minderRose)
                Spacer(minLength: 12)
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Hide this", action: onHide)
                    Button("Mute this kind", action: onMute)
                    Button("Why am I seeing this?", action: onExplain)
                }
                .frame(minHeight: 44)
                .accessibilityLabel("More actions for \(notice.cue.displayTitle)")
                .accessibilityIdentifier("minder-notice-more-\(notice.id)")
            }
            Text(notice.title).font(.headline).foregroundStyle(.minderInk)
            Text(notice.reason).font(.subheadline).foregroundStyle(.minderSecondaryInk).fixedSize(horizontal: false, vertical: true)
            Text(notice.provenance).font(.footnote).foregroundStyle(.minderSecondaryInk).fixedSize(horizontal: false, vertical: true)
            Button("Review packing", action: onOpen)
                .buttonStyle(MinderPrimaryButtonStyle())
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel("Review packing for \(notice.cue.displayTitle), \(notice.reason)")
                .accessibilityHint("Opens the exact activity details")
                .accessibilityIdentifier("minder-notice-open-\(notice.id)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.rose)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("minder-notice-card-\(notice.id)")
    }
}

struct MinderNoticesListView: View {
    let notices: [MinderNoticePresentation]
    let onOpen: (MinderNoticePresentation) -> Void
    let onHide: (MinderNoticePresentation) -> Void
    let onMute: (MinderNoticePresentation) -> Void
    let onExplain: (MinderNoticePresentation) -> Void

    var body: some View {
        List(notices) { notice in
            MinderNoticeCard(notice: notice, onOpen: { onOpen(notice) }, onHide: { onHide(notice) }, onMute: { onMute(notice) }, onExplain: { onExplain(notice) })
                .listRowInsets(.init())
                .listRowBackground(Color.clear)
        }
        .navigationTitle("Minder notices")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("minder-notices-list")
    }
}

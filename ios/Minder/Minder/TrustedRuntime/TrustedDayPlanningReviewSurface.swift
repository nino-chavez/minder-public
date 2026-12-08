import SwiftUI

struct TrustedDayPlanningReviewSurface: View {
    @Bindable var coordinator: TrustedDayPlanningCoordinator

    var body: some View {
        List {
            Section {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("trusted-day-planning-summary")
            } header: {
                Text("Planning status")
            }

            if !presentRows.isEmpty {
                Section("Planning details") {
                    ForEach(presentRows) { row in
                        rowContent(row, showsCurrentFacts: true)
                    }
                }
            }

            if !waitingRows.isEmpty {
                Section("Waiting on evidence") {
                    ForEach(waitingRows) { row in
                        rowContent(row, showsCurrentFacts: false)
                    }
                }
            }
        }
        .accessibilityIdentifier("trusted-day-planning-review")
    }

    private var presentRows: [TrustedDayPlanningPresentation.Row] {
        Self.presentRows(in: coordinator.presentation.rows)
    }

    private var waitingRows: [TrustedDayPlanningPresentation.Row] {
        Self.waitingRows(in: coordinator.presentation.rows)
    }

    static func presentRows(in rows: [TrustedDayPlanningPresentation.Row]) -> [TrustedDayPlanningPresentation.Row] {
        rows.filter { $0.freshness != .unavailable && $0.freshness != .unknown }
    }

    static func waitingRows(in rows: [TrustedDayPlanningPresentation.Row]) -> [TrustedDayPlanningPresentation.Row] {
        rows.filter { $0.freshness == .unavailable || $0.freshness == .unknown }
    }

    @ViewBuilder
    private func rowContent(_ row: TrustedDayPlanningPresentation.Row, showsCurrentFacts: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.requirement.userFacingTitle).font(.headline)
            Text(row.reason).font(.subheadline)
            if showsCurrentFacts, row.source != "No current source result" {
                LabeledContent("Source", value: row.source)
            }
            if showsCurrentFacts, row.scope != "No active planning scope" {
                LabeledContent("Applies to", value: row.scope)
            }
            LabeledContent("Freshness", value: freshnessText(row.freshness))
            LabeledContent("Effect", value: Self.effectText(row.effect, isWaitingOnEvidence: !showsCurrentFacts))
            Text(row.recovery)
                .font(.footnote)
                .foregroundStyle(.secondary)

            if row.reviewAvailable {
                if row.isReviewed {
                    Button("Undo review", systemImage: "arrow.uturn.backward") {
                        coordinator.undoReview(row.id)
                    }
                    .accessibilityIdentifier("trusted-day-planning-undo-\(row.requirement.rawValue)")
                } else {
                    Button("Review local effect", systemImage: "checkmark.circle") {
                        coordinator.review(row.id)
                    }
                    .accessibilityIdentifier("trusted-day-planning-review-\(row.requirement.rawValue)")
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }

    private var summary: String {
        switch coordinator.presentation.state {
        case .ready:
            "Each planning result is current and can only change Minder's reviewed local state."
        case .needsReview:
            "Some source evidence is partial or stale. Minder will not treat missing information as free time or a completed task."
        case .unavailable:
            "Planning is waiting for validated source evidence. Today remains unchanged."
        }
    }

    private func freshnessText(_ freshness: TrustedDayPlanningFreshness) -> String {
        switch freshness {
        case .current: "Current"
        case .partial: "Partial"
        case .stale: "Stale"
        case .unavailable: "Unavailable"
        case .unknown: "Unknown"
        }
    }

    static func effectText(_ effect: TrustedDayPlanningEffect, isWaitingOnEvidence: Bool) -> String {
        guard !isWaitingOnEvidence else { return "No change" }
        return effect == .localMinderReview ? "Minder review only" : "No change"
    }
}

extension TrustedDayPlanningRequirement {
    var userFacingTitle: String {
        switch self {
        case .capacity: "Time available"
        case .timePlacement: "Suggested timing"
        case .flexibleTime: "Flexible time"
        case .lookAhead: "Upcoming commitments"
        case .availability: "Availability"
        case .commitment: "Commitment changes"
        case .followUp: "Follow-ups"
        case .focus: "Current focus"
        case .reflection: "Day review"
        case .retrieval: "Source results"
        case .preferences: "Planning preferences"
        }
    }
}

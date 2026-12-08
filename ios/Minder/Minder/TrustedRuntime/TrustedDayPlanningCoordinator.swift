import Foundation
import Observation

/// The small composition boundary for TD-50 through TD-60.  Individual engines
/// remain their owners; this type only accepts their already-validated, visible
/// outputs and records a person's local review of a Minder-owned effect.
enum TrustedDayPlanningRequirement: String, CaseIterable, Codable, Sendable {
    case capacity = "TD-50"
    case timePlacement = "TD-51"
    case flexibleTime = "TD-52"
    case lookAhead = "TD-53"
    case availability = "TD-54"
    case commitment = "TD-55"
    case followUp = "TD-56"
    case focus = "TD-57"
    case reflection = "TD-58"
    case retrieval = "TD-59"
    case preferences = "TD-60"

    var recovery: String {
        switch self {
        case .capacity, .timePlacement, .flexibleTime, .lookAhead: "Refresh the selected Day view, then review the plan."
        case .availability, .commitment, .followUp: "Review the exact commitment and source scope."
        case .focus, .reflection: "Review the current local plan before recording progress."
        case .retrieval: "Choose a current Day view or refresh the requested source."
        case .preferences: "Review the preference scope before it affects a plan."
        }
    }
}

enum TrustedDayPlanningFreshness: String, Codable, Sendable { case current, partial, stale, unavailable, unknown }
enum TrustedDayPlanningEffect: String, Codable, Sendable { case none, localMinderReview }
enum TrustedDayPlanningState: Equatable, Sendable { case ready, needsReview, unavailable }

/// A value-only, source-preserving output from one named TD owner.  It contains
/// no source payload and therefore cannot become a Calendar, provider, task, or
/// household write command by accident.
struct TrustedDayPlanningArtifact: Equatable, Sendable, Identifiable {
    let id: UUID
    let requirement: TrustedDayPlanningRequirement
    let title: String
    let reason: String
    let source: String
    let scope: String
    let freshness: TrustedDayPlanningFreshness
    let observedAt: Date
    let validThrough: Date
    let evidenceID: String
    let effect: TrustedDayPlanningEffect
    let recovery: String

    func isCurrent(at now: Date) -> Bool {
        !title.isEmpty && !reason.isEmpty && !source.isEmpty && !scope.isEmpty
            && !evidenceID.isEmpty && !recovery.isEmpty
            && observedAt <= now && validThrough > now && freshness == .current
    }
}

struct TrustedDayPlanningInput: Sendable {
    let artifacts: [TrustedDayPlanningArtifact]
    let now: Date
}

struct TrustedDayPlanningPresentation: Equatable, Sendable {
    struct Row: Equatable, Identifiable, Sendable {
        let id: UUID
        let requirement: TrustedDayPlanningRequirement
        let title: String
        let reason: String
        let source: String
        let scope: String
        let freshness: TrustedDayPlanningFreshness
        let effect: TrustedDayPlanningEffect
        let recovery: String
        let reviewAvailable: Bool
        let isReviewed: Bool
    }

    let state: TrustedDayPlanningState
    let rows: [Row]
    let generatedAt: Date
}

struct TrustedDayPlanningReviewReceipt: Codable, Equatable {
    let artifactID: UUID
    let evidenceID: String
    let reviewedAt: Date
}

protocol TrustedDayPlanningReviewStoring: AnyObject {
    func load() -> [UUID: TrustedDayPlanningReviewReceipt]
    func save(_ values: [UUID: TrustedDayPlanningReviewReceipt])
}

final class UserDefaultsTrustedDayPlanningReviewStore: TrustedDayPlanningReviewStoring {
    private let defaults: UserDefaults
    private let key = "minder.trusted-day.planning-reviewed.v1"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() -> [UUID: TrustedDayPlanningReviewReceipt] {
        guard let data = defaults.data(forKey: key),
              let values = try? JSONDecoder().decode([UUID: TrustedDayPlanningReviewReceipt].self, from: data) else { return [:] }
        return values
    }

    func save(_ values: [UUID: TrustedDayPlanningReviewReceipt]) {
        guard let data = try? JSONEncoder().encode(values) else { return }
        defaults.set(data, forKey: key)
    }
}

@MainActor
@Observable
final class TrustedDayPlanningCoordinator {
    private let store: TrustedDayPlanningReviewStoring
    private var artifacts: [TrustedDayPlanningArtifact] = []
    private var receipts: [UUID: TrustedDayPlanningReviewReceipt]
    private(set) var presentation: TrustedDayPlanningPresentation

    init(store: TrustedDayPlanningReviewStoring? = nil, now: Date = .now) {
        let resolvedStore = store ?? UserDefaultsTrustedDayPlanningReviewStore()
        self.store = resolvedStore
        receipts = resolvedStore.load()
        presentation = Self.unavailablePresentation(now: now)
    }

    /// Replace only with exact upstream evidence.  A changed, stale, partial or
    /// missing artifact invalidates its prior local review instead of carrying it
    /// into a new source state.
    func replace(with input: TrustedDayPlanningInput) {
        let unique = Dictionary(grouping: input.artifacts, by: \.id).compactMap { $0.value.count == 1 ? $0.value.first : nil }
        artifacts = unique.sorted { $0.requirement.rawValue < $1.requirement.rawValue }
        invalidateChangedEvidence()
        rebuild(now: input.now)
    }

    func clear(now: Date = .now) {
        artifacts = []
        receipts = [:]
        store.save(receipts)
        presentation = Self.unavailablePresentation(now: now)
    }

    func review(_ artifactID: UUID, now: Date = .now) {
        guard let artifact = artifacts.first(where: { $0.id == artifactID }),
              artifact.effect == .localMinderReview,
              artifact.isCurrent(at: now) else { return }
        receipts[artifactID] = .init(artifactID: artifactID, evidenceID: artifact.evidenceID, reviewedAt: now)
        store.save(receipts)
        rebuild(now: now)
    }

    /// Exact Undo deletes only Minder's review receipt.  It never edits the
    /// task, Calendar, provider, source, household state, or external result.
    func undoReview(_ artifactID: UUID, now: Date = .now) {
        guard receipts.removeValue(forKey: artifactID) != nil else { return }
        store.save(receipts)
        rebuild(now: now)
    }

    private func invalidateChangedEvidence() {
        let current = Dictionary(uniqueKeysWithValues: artifacts.map { ($0.id, $0) })
        receipts = receipts.filter { id, receipt in
            guard let artifact = current[id] else { return false }
            return artifact.evidenceID == receipt.evidenceID
        }
        store.save(receipts)
    }

    private func rebuild(now: Date) {
        let byRequirement = Dictionary(grouping: artifacts, by: \.requirement)
        let rows = TrustedDayPlanningRequirement.allCases.map { requirement -> TrustedDayPlanningPresentation.Row in
            guard let artifact = byRequirement[requirement]?.first else {
                return .init(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02d", TrustedDayPlanningRequirement.allCases.firstIndex(of: requirement)! + 50))")!, requirement: requirement, title: "\(requirement.rawValue) is waiting for current evidence", reason: "Minder has not received a validated result for this part of the plan.", source: "No current source result", scope: "No active planning scope", freshness: .unavailable, effect: .none, recovery: requirement.recovery, reviewAvailable: false, isReviewed: false)
            }
            let current = artifact.isCurrent(at: now)
            let reviewed = current && receipts[artifact.id]?.evidenceID == artifact.evidenceID
            return .init(id: artifact.id, requirement: requirement, title: artifact.title, reason: artifact.reason, source: artifact.source, scope: artifact.scope, freshness: current ? .current : artifact.freshness, effect: artifact.effect, recovery: artifact.recovery, reviewAvailable: current && artifact.effect == .localMinderReview, isReviewed: reviewed)
        }
        let state: TrustedDayPlanningState = rows.allSatisfy { $0.freshness == .current } ? .ready : (rows.contains { $0.freshness == .partial || $0.freshness == .stale } ? .needsReview : .unavailable)
        presentation = .init(state: state, rows: rows, generatedAt: now)
    }

    private static func unavailablePresentation(now: Date) -> TrustedDayPlanningPresentation {
        .init(state: .unavailable, rows: TrustedDayPlanningRequirement.allCases.enumerated().map { offset, requirement in
            .init(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(String(format: "%02d", offset + 50))")!, requirement: requirement, title: "\(requirement.rawValue) is waiting for current evidence", reason: "Minder has not received a validated result for this part of the plan.", source: "No current source result", scope: "No active planning scope", freshness: .unavailable, effect: .none, recovery: requirement.recovery, reviewAvailable: false, isReviewed: false)
        }, generatedAt: now)
    }
}

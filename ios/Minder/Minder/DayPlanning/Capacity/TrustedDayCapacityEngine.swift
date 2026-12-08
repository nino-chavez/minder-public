import Foundation

/// A read-only calculation of whether the explicitly supplied day can contain the
/// explicitly estimated work. It deliberately does not choose where work goes.
struct TrustedDayCapacityEngine: Sendable {
    func evaluate(_ input: TrustedDayCapacityInput) throws -> TrustedDayCapacityAssessment {
        try input.validate()

        let sourceIssues = input.authority.sourceRisks(at: input.clock.now) + input.uncoveredIdentityRisks()
        let dependencyIssues = dependencyRisks(for: input.tasks)
        let taskReports = input.tasks.map { task in
            TrustedDayCapacityTaskReport(
                task: task,
                risks: taskRisks(for: task, dependencyIssues: dependencyIssues)
            )
        }
        let requiredDuration = taskReports.reduce(0) { $0 + ($1.task.estimate?.duration ?? 0) }
        let availableDuration = availableDuration(for: input)
        let knownLoadRisk: [TrustedDayCapacityRisk] = requiredDuration > availableDuration
            ? [.overloaded(required: requiredDuration, available: availableDuration)]
            : []
        let risks = stableUnique(sourceIssues + dependencyIssues + input.unknowns.map(TrustedDayCapacityRisk.unknown) + knownLoadRisk)
        let state: TrustedDayCapacityLoadState
        if !risks.isEmpty || taskReports.contains(where: { $0.task.estimate == nil }) {
            state = requiredDuration > availableDuration ? .overloaded : .indeterminate
        } else if requiredDuration > availableDuration {
            state = .overloaded
        } else {
            state = .feasible
        }

        return TrustedDayCapacityAssessment(
            state: state,
            availableDuration: availableDuration,
            estimatedWorkDuration: requiredDuration,
            taskReports: taskReports,
            risks: risks,
            evidence: input.evidence
        )
    }

    private func taskRisks(
        for task: TrustedDayCapacityTask,
        dependencyIssues: [TrustedDayCapacityRisk]
    ) -> [TrustedDayCapacityRisk] {
        var risks: [TrustedDayCapacityRisk] = []
        if task.estimate == nil {
            risks.append(.missingEstimate(task.identity))
        }
        risks += dependencyIssues.filter { risk in
            switch risk {
            case let .unknownPredecessor(taskIdentity, _), let .dependencyCycle(taskIdentity):
                taskIdentity == task.identity
            default:
                false
            }
        }
        return risks
    }

    private func dependencyRisks(for tasks: [TrustedDayCapacityTask]) -> [TrustedDayCapacityRisk] {
        let identities = Set(tasks.map(\.identity))
        var risks: [TrustedDayCapacityRisk] = []
        for task in tasks {
            for predecessor in task.dependencies where !identities.contains(predecessor) {
                risks.append(.unknownPredecessor(task.identity, predecessor))
            }
        }

        let graph = Dictionary(uniqueKeysWithValues: tasks.map { task in
            (task.identity, task.dependencies.filter(identities.contains))
        })
        for identity in graph.keys where hasCycle(from: identity, graph: graph, visiting: [], visited: []) {
            risks.append(.dependencyCycle(identity))
        }
        return stableUnique(risks)
    }

    private func hasCycle(
        from identity: TrustedDayCapacityTaskIdentity,
        graph: [TrustedDayCapacityTaskIdentity: [TrustedDayCapacityTaskIdentity]],
        visiting: Set<TrustedDayCapacityTaskIdentity>,
        visited: Set<TrustedDayCapacityTaskIdentity>
    ) -> Bool {
        if visiting.contains(identity) { return true }
        if visited.contains(identity) { return false }
        var nextVisiting = visiting
        nextVisiting.insert(identity)
        let nextVisited = visited.union([identity])
        return graph[identity, default: []].contains {
            hasCycle(from: $0, graph: graph, visiting: nextVisiting, visited: nextVisited)
        }
    }

    private func availableDuration(for input: TrustedDayCapacityInput) -> TimeInterval {
        let blocked = input.commitments.map(\.time) + input.travelAndPreparation.map(\.time) + input.boundaries.map(\.time)
        let windows = normalized(input.availableWindows.map(\.time))
        return windows.reduce(0) { total, window in
            total + subtract(blocked, from: window)
        }
    }

    private func normalized(_ ranges: [TrustedDayCapacityTimeRange]) -> [TrustedDayCapacityTimeRange] {
        ranges.sorted { $0.start < $1.start }.reduce(into: []) { result, range in
            guard let last = result.last else { result.append(range); return }
            if range.start <= last.end {
                result[result.count - 1] = .init(start: last.start, end: max(last.end, range.end))
            } else {
                result.append(range)
            }
        }
    }

    private func subtract(_ blocked: [TrustedDayCapacityTimeRange], from window: TrustedDayCapacityTimeRange) -> TimeInterval {
        let overlaps = blocked.compactMap { $0.intersection(with: window) }.sorted { $0.start < $1.start }
        var cursor = window.start
        var available: TimeInterval = 0
        for range in overlaps {
            if range.start > cursor { available += range.start.timeIntervalSince(cursor) }
            if range.end > cursor { cursor = range.end }
        }
        if cursor < window.end { available += window.end.timeIntervalSince(cursor) }
        return available
    }

    private func stableUnique(_ risks: [TrustedDayCapacityRisk]) -> [TrustedDayCapacityRisk] {
        var seen = Set<TrustedDayCapacityRisk>()
        return risks.filter { seen.insert($0).inserted }
    }
}

struct TrustedDayCapacityInput: Equatable, Sendable {
    let featureEnabled: Bool
    let clock: TrustedDayCapacityClock
    let authority: TrustedDayCapacitySourceAuthority
    let tasks: [TrustedDayCapacityTask]
    let commitments: [TrustedDayCapacityCommitment]
    let availableWindows: [TrustedDayCapacityAvailabilityWindow]
    let travelAndPreparation: [TrustedDayCapacityReservedTime]
    let boundaries: [TrustedDayCapacityReservedTime]
    let unknowns: [TrustedDayCapacityUnknown]

    var evidence: TrustedDayCapacityEvidence {
        .init(
            taskIdentities: tasks.map(\.identity),
            commitmentIdentities: commitments.map(\.identity),
            reservationIdentities: (travelAndPreparation + boundaries).map(\.identity),
            sourceIdentities: authority.sources.map(\.identity)
        )
    }

    func validate() throws {
        guard featureEnabled else { throw TrustedDayCapacityError.featureDisabled }
        guard TimeZone(identifier: clock.timeZoneIdentifier) != nil else { throw TrustedDayCapacityError.invalidTimeZone }
        try clock.day.validate()
        guard clock.now >= clock.day.start, clock.now <= clock.day.end else { throw TrustedDayCapacityError.clockOutsideDay }
        try authority.validate()
        try validateUnique(tasks.map(\.identity))
        try validateUnique(commitments.map(\.identity))
        try validateUnique((travelAndPreparation + boundaries).map(\.identity))
        try tasks.forEach { try $0.validate() }
        try commitments.forEach { try $0.validate() }
        try (availableWindows.map(\.time) + travelAndPreparation.map(\.time) + boundaries.map(\.time)).forEach { try $0.validate() }
        guard !availableWindows.isEmpty else { throw TrustedDayCapacityError.missingAvailableWindows }
        let sourceVersions = Dictionary(uniqueKeysWithValues: authority.sources.map { ($0.identity.sourceID, $0.identity.revision) })
        let boundIdentities = tasks.map(\.identity) + commitments.map(\.identity) + availableWindows.map(\.identity) + (travelAndPreparation + boundaries).map(\.identity)
        guard boundIdentities.allSatisfy({ identity in sourceVersions[identity.sourceID].map { $0 == identity.revision } ?? true }) else {
            throw TrustedDayCapacityError.unboundOrMismatchedSource
        }
        guard (availableWindows.map(\.time) + commitments.map(\.time) + travelAndPreparation.map(\.time) + boundaries.map(\.time)).allSatisfy({
            $0.start >= clock.day.start && $0.end <= clock.day.end
        }) else {
            throw TrustedDayCapacityError.rangeOutsideDay
        }
    }

    private func validateUnique<T: Hashable>(_ values: [T]) throws {
        guard values.count == Set(values).count else { throw TrustedDayCapacityError.duplicateIdentity }
    }

    func uncoveredIdentityRisks() -> [TrustedDayCapacityRisk] {
        let sourceIDs = Set(authority.sources.map(\.identity.sourceID))
        let identities = tasks.map(\.identity) + commitments.map(\.identity) + availableWindows.map(\.identity) + (travelAndPreparation + boundaries).map(\.identity)
        return identities.filter { !sourceIDs.contains($0.sourceID) }.map {
            .unknown(.source("missing snapshot for \($0.sourceID)"))
        }
    }
}

struct TrustedDayCapacityClock: Equatable, Sendable {
    let now: Date
    let day: TrustedDayCapacityTimeRange
    let timeZoneIdentifier: String
}

nonisolated struct TrustedDayCapacityExternalIdentity: Hashable, Comparable, Sendable {
    let sourceID: String
    let objectID: String
    let revision: String

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.sourceID != rhs.sourceID { return lhs.sourceID < rhs.sourceID }
        if lhs.objectID != rhs.objectID { return lhs.objectID < rhs.objectID }
        return lhs.revision < rhs.revision
    }

    func validate() throws {
        guard !sourceID.trimmed.isEmpty, !objectID.trimmed.isEmpty, !revision.trimmed.isEmpty else {
            throw TrustedDayCapacityError.malformedIdentity
        }
    }
}

typealias TrustedDayCapacityTaskIdentity = TrustedDayCapacityExternalIdentity

struct TrustedDayCapacitySource: Equatable, Sendable {
    let snapshot: SourceSnapshot

    var identity: TrustedDayCapacityExternalIdentity {
        .init(sourceID: snapshot.configuredScope.id.rawValue, objectID: snapshot.id.uuidString, revision: snapshot.sourceVersion)
    }
}

/// The existing Trusted Today projection and immutable source snapshots are the
/// capacity engine's only source-health authority. There is no caller-supplied
/// `current` flag, timestamp, or freshness duration.
struct TrustedDayCapacitySourceAuthority: Equatable, Sendable {
    let projection: TrustedProjection
    let sources: [TrustedDayCapacitySource]

    func validate() throws {
        guard !sources.isEmpty else { return }
        try sources.forEach { try $0.identity.validate() }
        guard Set(sources.map(\.identity.sourceID)).count == sources.count else { throw TrustedDayCapacityError.duplicateIdentity }
    }

    func sourceRisks(at now: Date) -> [TrustedDayCapacityRisk] {
        guard !sources.isEmpty else { return [.unknown(.source("no source snapshots"))] }
        let projectionSnapshotIDs = Set(projection.includedSnapshotIDs)
        let projectionRisks = trustRisks(at: now, projectionSnapshotIDs: projectionSnapshotIDs)
        let hasTrustedProjection = projection.contractVersion == .current
            && projection.expiresAt.map({ $0 > now }) == true
            && projection.safetyCoverage == .complete
            && projection.viewCompleteness == .current
            && projection.includedSnapshotIDs.count == projectionSnapshotIDs.count
            && projectionSnapshotIDs == Set(sources.map(\.snapshot.id))
        return projectionRisks + sources.compactMap { source in
            let snapshot = source.snapshot
            guard hasTrustedProjection else { return .staleSource(source.identity) }
            guard snapshot.contractVersion == .current,
                  snapshot.permissionState == .authorized else { return .unavailableSource(source.identity) }
            guard snapshot.refreshState == .current,
                  snapshot.completeness == .complete,
                  snapshot.retainedEvidencePolicy == .doNotDisplay,
                  snapshot.issueReason == nil,
                  snapshot.observedAt <= now,
                  snapshot.lastSuccessfulObservationAt != nil else { return .partialSource(source.identity) }
            return nil
        }
    }

    private func trustRisks(
        at now: Date,
        projectionSnapshotIDs: Set<UUID>
    ) -> [TrustedDayCapacityRisk] {
        var risks: [TrustedDayCapacityRisk] = []
        if projection.contractVersion != .current {
            risks.append(.unknown(.source("projection contract is not current")))
        }
        if projection.includedSnapshotIDs.count != projectionSnapshotIDs.count {
            risks.append(.unknown(.source("projection includes duplicate snapshot IDs")))
        }
        if projectionSnapshotIDs != Set(sources.map(\.snapshot.id)) {
            risks.append(.unknown(.source("projection snapshot coverage does not match supplied snapshots")))
        }
        if projection.expiresAt.map({ $0 > now }) != true {
            risks.append(.unknown(.source("projection freshness is missing or expired")))
        }
        if projection.safetyCoverage != .complete {
            risks.append(.unknown(.source("projection safety coverage is incomplete")))
        }
        if projection.viewCompleteness != .current {
            risks.append(.unknown(.source("projection view completeness is not current")))
        }
        return risks
    }
}

struct TrustedDayCapacityEstimate: Equatable, Sendable { let duration: TimeInterval }

enum TrustedDayCapacityPriority: String, Equatable, Sendable { case low, normal, high, critical }
enum TrustedDayCapacityCompletionAuthority: String, Equatable, Sendable { case sourceOwned, minderDraft, personOnly }

struct TrustedDayCapacityTask: Equatable, Sendable {
    let identity: TrustedDayCapacityTaskIdentity
    let dueAt: Date?
    let doAt: Date?
    let hardDeadline: Date?
    let estimate: TrustedDayCapacityEstimate?
    let priority: TrustedDayCapacityPriority?
    let dependencies: [TrustedDayCapacityTaskIdentity]
    let project: String?
    let context: String?
    let assignee: String?
    let completionAuthority: TrustedDayCapacityCompletionAuthority

    func validate() throws {
        try identity.validate()
        guard dependencies.count == Set(dependencies).count else { throw TrustedDayCapacityError.duplicateDependency(identity) }
        try dependencies.forEach { try $0.validate() }
        if let estimate { guard estimate.duration > 0 else { throw TrustedDayCapacityError.invalidEstimate(identity) } }
    }
}

enum TrustedDayCapacityCommitmentKind: String, Equatable, Sendable { case fixed, travel, preparation, boundary }

struct TrustedDayCapacityCommitment: Equatable, Sendable {
    let identity: TrustedDayCapacityExternalIdentity
    let kind: TrustedDayCapacityCommitmentKind
    let time: TrustedDayCapacityTimeRange

    func validate() throws { try identity.validate(); try time.validate() }
}

struct TrustedDayCapacityAvailabilityWindow: Equatable, Sendable {
    let identity: TrustedDayCapacityExternalIdentity
    let time: TrustedDayCapacityTimeRange
}

struct TrustedDayCapacityReservedTime: Equatable, Sendable {
    let identity: TrustedDayCapacityExternalIdentity
    let time: TrustedDayCapacityTimeRange
}

struct TrustedDayCapacityTimeRange: Equatable, Hashable, Sendable {
    let start: Date
    let end: Date

    func validate() throws { guard start < end else { throw TrustedDayCapacityError.invalidChronology } }

    func intersection(with other: Self) -> Self? {
        let start = max(start, other.start)
        let end = min(end, other.end)
        return start < end ? .init(start: start, end: end) : nil
    }
}

enum TrustedDayCapacityUnknown: Hashable, Equatable, Sendable { case source(String), calendarWindow(String), taskField(TrustedDayCapacityTaskIdentity, String) }

enum TrustedDayCapacityRisk: Hashable, Equatable, Sendable {
    case missingEstimate(TrustedDayCapacityTaskIdentity)
    case unavailableSource(TrustedDayCapacityExternalIdentity)
    case partialSource(TrustedDayCapacityExternalIdentity)
    case staleSource(TrustedDayCapacityExternalIdentity)
    case unknownPredecessor(TrustedDayCapacityTaskIdentity, TrustedDayCapacityTaskIdentity)
    case dependencyCycle(TrustedDayCapacityTaskIdentity)
    case overloaded(required: TimeInterval, available: TimeInterval)
    case unknown(TrustedDayCapacityUnknown)
}

enum TrustedDayCapacityLoadState: Equatable, Sendable { case feasible, overloaded, indeterminate }

struct TrustedDayCapacityTaskReport: Equatable, Sendable { let task: TrustedDayCapacityTask; let risks: [TrustedDayCapacityRisk] }

struct TrustedDayCapacityEvidence: Equatable, Sendable {
    let taskIdentities: [TrustedDayCapacityTaskIdentity]
    let commitmentIdentities: [TrustedDayCapacityExternalIdentity]
    let reservationIdentities: [TrustedDayCapacityExternalIdentity]
    let sourceIdentities: [TrustedDayCapacityExternalIdentity]
}

struct TrustedDayCapacityAssessment: Equatable, Sendable {
    let state: TrustedDayCapacityLoadState
    let availableDuration: TimeInterval
    let estimatedWorkDuration: TimeInterval
    let taskReports: [TrustedDayCapacityTaskReport]
    let risks: [TrustedDayCapacityRisk]
    let evidence: TrustedDayCapacityEvidence
}

enum TrustedDayCapacityError: Error, Equatable, Sendable {
    case featureDisabled, invalidTimeZone, clockOutsideDay, duplicateIdentity, malformedIdentity
    case invalidEstimate(TrustedDayCapacityTaskIdentity), duplicateDependency(TrustedDayCapacityTaskIdentity)
    case invalidChronology, missingAvailableWindows, unboundOrMismatchedSource, rangeOutsideDay
}

private extension String {
    nonisolated var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

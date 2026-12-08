import Foundation
import CryptoKit
#if canImport(Darwin)
import Darwin
#endif

/// A local, review-only description of time a person may want to protect. It never
/// represents a source-calendar write or a completed source task.
public enum TrustedDayFlexibleTimeKind: String, Codable, CaseIterable, Equatable, Sendable {
    case routine
    case focus
    case breakTime
    case preparationBuffer
    case boundary
}

public enum TrustedDayFlexibleTimePriority: Int, Codable, CaseIterable, Comparable, Sendable {
    case low = 0
    case normal = 1
    case high = 2
    case essential = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum TrustedDayFlexibleTimeSkipBehavior: String, Codable, CaseIterable, Equatable, Sendable {
    case maySkip
    case mustReviewBeforeSkip
    case marksMissedWhenWindowCloses
}

public enum TrustedDayFlexibleTimeReviewState: String, Codable, CaseIterable, Equatable, Sendable {
    case draft
    case readyForReview
    case acceptedLocally
    case skippedLocally
    case missedLocally
    case restoredForReview
    case invalidated
}

public enum TrustedDayFlexibleTimeCompletionAuthority: String, Codable, CaseIterable, Equatable, Sendable {
    /// The item is only a plan. It cannot claim that a source record or task completed.
    case none
    /// A local review receipt may say that the local plan was acknowledged, not completed.
    case minderLocalReviewOnly
}

public struct TrustedDayFlexibleTimeClock: Codable, Equatable, Hashable, Sendable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) throws {
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            throw TrustedDayFlexibleTimeValidationError.invalidClock
        }
        self.hour = hour
        self.minute = minute
    }

    fileprivate var minutesSinceMidnight: Int { hour * 60 + minute }
}

public struct TrustedDayFlexibleTimeWindow: Codable, Equatable, Sendable {
    public let start: TrustedDayFlexibleTimeClock
    public let end: TrustedDayFlexibleTimeClock

    public init(start: TrustedDayFlexibleTimeClock, end: TrustedDayFlexibleTimeClock) throws {
        guard start.minutesSinceMidnight < end.minutesSinceMidnight else {
            throw TrustedDayFlexibleTimeValidationError.invalidAllowedWindow
        }
        self.start = start
        self.end = end
    }
}

public enum TrustedDayFlexibleTimeRecurrence: Codable, Equatable, Sendable {
    case once
    case weekly(weekdays: Set<Int>)

    private enum CodingKeys: String, CodingKey { case kind, weekdays }
    private enum Kind: String, Codable { case once, weekly }

    public static func validatedWeekly(weekdays: Set<Int>) throws -> Self {
        guard !weekdays.isEmpty, weekdays.allSatisfy({ (1...7).contains($0) }) else {
            throw TrustedDayFlexibleTimeValidationError.invalidRecurrence
        }
        return .weekly(weekdays: weekdays)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .once:
            try container.encode(Kind.once, forKey: .kind)
        case .weekly(let weekdays):
            try container.encode(Kind.weekly, forKey: .kind)
            try container.encode(weekdays, forKey: .weekdays)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .once: self = .once
        case .weekly: self = try Self.validatedWeekly(weekdays: try container.decode(Set<Int>.self, forKey: .weekdays))
        }
    }
}

public struct TrustedDayFlexibleTimeSeriesID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID
    public init(rawValue: UUID) { self.rawValue = rawValue }
}

public struct TrustedDayFlexibleTimeOccurrenceID: Codable, Equatable, Hashable, Sendable {
    public let seriesID: TrustedDayFlexibleTimeSeriesID
    /// Calendar-day identity in the stated time zone (YYYY-MM-DD), never a guessed UTC day.
    public let localDate: String

    public init(seriesID: TrustedDayFlexibleTimeSeriesID, localDate: String) throws {
        guard Self.isISODate(localDate), Self.isRealISODate(localDate) else { throw TrustedDayFlexibleTimeValidationError.invalidOccurrenceIdentity }
        self.seriesID = seriesID
        self.localDate = localDate
    }

    private static func isISODate(_ value: String) -> Bool {
        value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    private static func isRealISODate(_ value: String) -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let date = formatter.date(from: value) else { return false }
        return formatter.string(from: date) == value
    }
}

public struct TrustedDayFlexibleTimeProvenance: Codable, Equatable, Sendable {
    public let ownerScope: ConfiguredSourceScopeID
    public let sourceEvidenceIDs: [SourceEvidenceID]
    public let observedAt: Date

    public init(ownerScope: ConfiguredSourceScopeID, sourceEvidenceIDs: [SourceEvidenceID], observedAt: Date) throws {
        guard !ownerScope.rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !sourceEvidenceIDs.isEmpty,
              Set(sourceEvidenceIDs).count == sourceEvidenceIDs.count else {
            throw TrustedDayFlexibleTimeValidationError.missingProvenance
        }
        self.ownerScope = ownerScope
        self.sourceEvidenceIDs = sourceEvidenceIDs
        self.observedAt = observedAt
    }
}

/// The only authority accepted by the planner. It binds a flexible suggestion to
/// every selected current, complete source snapshot and its exact evidence.
public struct TrustedDayFlexibleTimePolicyClock: Sendable {
    private let read: @Sendable () -> Date
    public init(now: @escaping @Sendable () -> Date) { read = now }
    public func now() -> Date { read() }
    static func fixed(_ value: Date) -> Self { .init(now: { value }) }
}
public struct TrustedDayFlexibleTimeAuthority: Equatable, Sendable {
    /// Retained for source compatibility. Decisions validate all `snapshots`.
    public let snapshot: SourceSnapshot
    public let snapshots: [SourceSnapshot]
    public let evidence: [SourceEvidence]
    public let evaluatedAt: Date
    public let maximumEvidenceAge: TimeInterval
    public let expiresAt: Date
    /// The authority, not an assessment caller, owns time at every boundary.
    public let policyClock: TrustedDayFlexibleTimePolicyClock
    fileprivate let fixedCommitments: [TrustedDayFixedCommitment]

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.snapshot == rhs.snapshot && lhs.snapshots == rhs.snapshots && lhs.evidence == rhs.evidence && lhs.evaluatedAt == rhs.evaluatedAt && lhs.maximumEvidenceAge == rhs.maximumEvidenceAge && lhs.expiresAt == rhs.expiresAt && lhs.fixedCommitments == rhs.fixedCommitments
    }

    /// Deliberately file-scoped: production planning cannot mint source authority.
    /// A future trusted runtime must derive this inside this seam from its sealed
    /// source refresh result. Until then Release has no issuer and no live planner.
    fileprivate init(snapshot: SourceSnapshot, snapshots: [SourceSnapshot]? = nil, evidence: [SourceEvidence], fixedCommitments: [TrustedDayFixedCommitment] = [], evaluatedAt: Date, authoritativeNow: Date, maximumEvidenceAge: TimeInterval, policyClock: TrustedDayFlexibleTimePolicyClock? = nil) throws {
        let allSnapshots = snapshots ?? [snapshot]
        guard evaluatedAt.timeIntervalSinceReferenceDate.isFinite,
              authoritativeNow.timeIntervalSinceReferenceDate.isFinite,
              maximumEvidenceAge.isFinite,
              maximumEvidenceAge >= 0, maximumEvidenceAge <= 900,
              !allSnapshots.isEmpty, allSnapshots.count <= 32,
              Set(allSnapshots.map(\.id)).count == allSnapshots.count,
              Set(allSnapshots.map(\.configuredScope.id)).count == allSnapshots.count,
              allSnapshots.contains(snapshot),
              allSnapshots.allSatisfy({ source in
                  guard let lastSuccessfulObservationAt = source.lastSuccessfulObservationAt else { return false }
                  return source.adapterKind == source.configuredScope.adapterKind
                      && source.observedAt.timeIntervalSinceReferenceDate.isFinite
                      && lastSuccessfulObservationAt.timeIntervalSinceReferenceDate.isFinite
                      && source.permissionState == .authorized
                      && source.refreshState == .current
                      && source.completeness == .complete
                      && source.retainedEvidencePolicy == .doNotDisplay
                      && source.issueReason == nil
                      && source.configuredScope.contractVersion == .current
                      && source.contractVersion == .current
                      && source.contractVersion == source.configuredScope.contractVersion
                      && Set(source.evidenceIDs).count == source.evidenceIDs.count
                      && lastSuccessfulObservationAt <= source.observedAt
                      && source.observedAt <= evaluatedAt
                      && evaluatedAt.timeIntervalSince(source.observedAt) <= maximumEvidenceAge
                      && evaluatedAt.timeIntervalSince(lastSuccessfulObservationAt) <= maximumEvidenceAge
                      && authoritativeNow >= evaluatedAt
                      && authoritativeNow < source.observedAt.addingTimeInterval(maximumEvidenceAge)
                      && authoritativeNow < lastSuccessfulObservationAt.addingTimeInterval(maximumEvidenceAge)
              }),
              fixedCommitments.count <= 512,
              Set(fixedCommitments.map { flexibleFixedCommitmentCanonical($0) }).count == fixedCommitments.count else {
            throw TrustedDayFlexibleTimeValidationError.invalidAuthority
        }
        let evidenceIDs = evidence.map(\.id)
        guard Set(evidenceIDs).count == evidenceIDs.count,
              Set(evidenceIDs) == Set(allSnapshots.flatMap(\.evidenceIDs)),
              allSnapshots.allSatisfy({ source in
                  Set(evidence.filter {
                      $0.configuredSourceScopeID == source.configuredScope.id
                          && $0.exactSourceIdentity == source.configuredScope.exactSourceIdentity
                          && $0.sourceVersion == source.sourceVersion
                          && $0.contractVersion == .current
                          && $0.contractVersion == source.contractVersion
                  }.map(\.id)) == Set(source.evidenceIDs)
              }),
              evidence.allSatisfy({ record in
                  let matchingSnapshots = allSnapshots.filter {
                      $0.configuredScope.id == record.configuredSourceScopeID
                          && $0.configuredScope.exactSourceIdentity == record.exactSourceIdentity
                          && $0.sourceVersion == record.sourceVersion
                          && $0.contractVersion == $0.configuredScope.contractVersion
                          && $0.contractVersion == .current
                          && $0.contractVersion == record.contractVersion
                          && $0.evidenceIDs.contains(record.id)
                  }
                  return matchingSnapshots.count == 1
                      && record.observedAt.timeIntervalSinceReferenceDate.isFinite
                      && record.observedAt <= evaluatedAt
                      && evaluatedAt.timeIntervalSince(record.observedAt) <= maximumEvidenceAge
                      && record.fieldEvidence.allSatisfy { field in
                          field.observedAt.timeIntervalSinceReferenceDate.isFinite
                              && field.observedAt <= evaluatedAt
                              && evaluatedAt.timeIntervalSince(field.observedAt) <= maximumEvidenceAge
                              && field.sourceVersion == record.sourceVersion
                      }
              }) else {
            throw TrustedDayFlexibleTimeValidationError.invalidAuthority
        }
        // The legacy primary is only a convenience selector. It must be the
        // exact signed member of the canonical source set, never a parallel
        // status/recovery carrier outside the evidence signature.
        self.snapshot = allSnapshots.first(where: { $0 == snapshot })!
        self.snapshots = allSnapshots.sorted { $0.id.uuidString < $1.id.uuidString }
        self.evidence = evidence
        self.evaluatedAt = evaluatedAt
        self.maximumEvidenceAge = maximumEvidenceAge
        self.expiresAt = Self.expiry(for: allSnapshots, evidence: evidence, maximumEvidenceAge: maximumEvidenceAge)
        self.policyClock = policyClock ?? .fixed(authoritativeNow)
        self.fixedCommitments = fixedCommitments
    }

    public var evidenceSignature: String {
        let records = evidence.sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }.map { record in
            let fields = record.fieldEvidence.map(flexibleFieldEvidenceCanonical).sorted()
            return flexibleCanonical([("id", record.id.rawValue.uuidString), ("scope", record.configuredSourceScopeID.rawValue), ("source", record.exactSourceIdentity.rawValue), ("kind", record.recordKind.rawValue), ("occurrence", record.occurrenceIdentity?.rawValue ?? "none"), ("observed", flexibleDateCanonical(record.observedAt)), ("version", record.sourceVersion), ("contract", record.contractVersion.rawValue), ("fields", fields.flexiblePacked)])
        }
        let sources = snapshots.map(flexibleSnapshotCanonical).sorted().flexiblePacked
        return flexibleCanonical([("sources", sources), ("records", records.sorted().flexiblePacked)])
    }

    fileprivate func isCurrent(at now: Date) -> Bool {
        now.timeIntervalSinceReferenceDate.isFinite
            && now >= evaluatedAt
            && now < expiresAt
    }

    /// Every fact that made the authority usable shares its freshness boundary.
    /// A later source refresh cannot extend an older record or field silently.
    private static func expiry(for snapshots: [SourceSnapshot], evidence: [SourceEvidence], maximumEvidenceAge: TimeInterval) -> Date {
        let observations = snapshots.flatMap { source in
            [source.observedAt, source.lastSuccessfulObservationAt!]
        } + evidence.flatMap { record in
            [record.observedAt] + record.fieldEvidence.map(\.observedAt)
        }
        return observations.min()!.addingTimeInterval(maximumEvidenceAge)
    }

    fileprivate func covers(_ provenance: TrustedDayFlexibleTimeProvenance, at now: Date) -> Bool {
        snapshots.contains(where: { $0.configuredScope.id == provenance.ownerScope }) &&
            provenance.observedAt <= now &&
            now.timeIntervalSince(provenance.observedAt) <= maximumEvidenceAge &&
            Set(provenance.sourceEvidenceIDs).isSubset(of: Set(evidence.filter { $0.configuredSourceScopeID == provenance.ownerScope }.map(\.id)))
    }

    fileprivate func covers(_ commitment: TrustedDayFixedCommitment, at now: Date, timeZoneIdentifier: String) -> Bool {
        guard let source = snapshots.first(where: { $0.configuredScope.id == commitment.ownerScope }),
              commitment.sourceVersion == source.sourceVersion,
              !commitment.evidenceIDs.isEmpty else {
            return false
        }
        guard Set(commitment.evidenceIDs).count == commitment.evidenceIDs.count else { return false }
        let expectedIDs = evidence.filter { $0.configuredSourceScopeID == source.configuredScope.id && $0.exactSourceIdentity == source.configuredScope.exactSourceIdentity && $0.sourceVersion == source.sourceVersion && $0.recordKind == commitment.exactTarget.kind && $0.occurrenceIdentity?.rawValue == commitment.exactTarget.opaqueID }.map(\.id)
        guard Set(commitment.evidenceIDs) == Set(expectedIDs) else { return false }
        return commitment.evidenceIDs.allSatisfy { id in
            guard let record = evidence.first(where: { $0.id == id }) else { return false }
            guard record.configuredSourceScopeID == source.configuredScope.id &&
                record.exactSourceIdentity == source.configuredScope.exactSourceIdentity &&
                record.sourceVersion == source.sourceVersion &&
                record.recordKind == commitment.exactTarget.kind &&
                record.occurrenceIdentity?.rawValue == commitment.exactTarget.opaqueID &&
                record.observedAt <= now else { return false }
            return Self.matchesCommitmentTimes(record, commitment: commitment, timeZoneIdentifier: timeZoneIdentifier)
        }
    }

    private static func matchesCommitmentTimes(_ record: SourceEvidence, commitment: TrustedDayFixedCommitment, timeZoneIdentifier: String) -> Bool {
        let start = record.fieldEvidence.filter { $0.meaning == .start }
        let end = record.fieldEvidence.filter { $0.meaning == .end }
        guard start.count == 1, end.count == 1,
              start[0].kind == .sourceField, end[0].kind == .sourceField,
              !start[0].opaqueFieldReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !end[0].opaqueFieldReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !start[0].valueFingerprint.isEmpty, !end[0].valueFingerprint.isEmpty,
              start[0].sourceVersion == record.sourceVersion, end[0].sourceVersion == record.sourceVersion,
              case let .instant(startValue) = start[0].value,
              case let .instant(endValue) = end[0].value,
              startValue == commitment.start, endValue == commitment.end else { return false }
        var calendar = Calendar(identifier: .gregorian)
        guard let zone = TimeZone(identifier: timeZoneIdentifier) else { return false }
        calendar.timeZone = zone
        return isStrictInstant(startValue, calendar: calendar) && isStrictInstant(endValue, calendar: calendar)
    }

    private static func isStrictInstant(_ value: Date, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: value)
        guard let hour = components.hour, let minute = components.minute,
              let day = calendar.date(from: DateComponents(timeZone: calendar.timeZone, year: components.year, month: components.month, day: components.day, hour: 12)),
              let rebuilt = calendar.date(bySettingHour: hour, minute: minute, second: components.second ?? 0, of: day) else { return false }
        return rebuilt == value
    }
}

public struct TrustedDayFlexibleTimeEvaluation: Equatable, Sendable {
    public let authority: TrustedDayFlexibleTimeAuthority
    public let now: Date
    public let snapshotID: UUID
    public let evidenceSignature: String

    fileprivate init(authority: TrustedDayFlexibleTimeAuthority) throws {
        let now = authority.policyClock.now()
        guard authority.isCurrent(at: now) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
        self.authority = authority
        self.now = now
        self.snapshotID = authority.snapshot.id
        self.evidenceSignature = authority.evidenceSignature
    }
}

#if DEBUG
/// Test/debug fixture only. It is excluded from Release, so fixture snapshots cannot
/// become production planning authority.
enum TrustedDayFlexibleTimeDebugAuthority {
    static func issue(snapshot: SourceSnapshot, snapshots: [SourceSnapshot]? = nil, evidence: [SourceEvidence], fixedCommitments: [TrustedDayFixedCommitment] = [], evaluatedAt: Date, authoritativeNow: Date, maximumEvidenceAge: TimeInterval, policyClock: TrustedDayFlexibleTimePolicyClock? = nil) throws -> TrustedDayFlexibleTimeAuthority {
        try .init(snapshot: snapshot, snapshots: snapshots, evidence: evidence, fixedCommitments: fixedCommitments, evaluatedAt: evaluatedAt, authoritativeNow: authoritativeNow, maximumEvidenceAge: maximumEvidenceAge, policyClock: policyClock)
    }

    static func evaluate(authority: TrustedDayFlexibleTimeAuthority) throws -> TrustedDayFlexibleTimeEvaluation {
        try .init(authority: authority)
    }

    static func ledger() -> TrustedDayFlexibleTimeReviewLedger { .init() }
    static func createLedger(journalURL: URL, key: Data) -> TrustedDayFlexibleTimeReviewLedger? {
        TrustedDayFlexibleTimeReviewLedger.State(creating: journalURL, key: key).map { .init(state: $0) }
    }
    static func openLedger(journalURL: URL, key: Data) -> TrustedDayFlexibleTimeReviewLedger? {
        TrustedDayFlexibleTimeReviewLedger.State(opening: journalURL, key: key).map { .init(state: $0) }
    }
    static func failNextLedgerWrite(journalURL: URL) { TrustedDayFlexibleTimeReviewLedger.State.failNextFixtureWrite(journalURL) }
    /// Signs the fixture through the same private journal path.  It exists only
    /// so tests can prove that an HMAC-valid receipt with an illegal semantic
    /// transition is refused during state reconstruction.
    static func acceptsSignedMalformedTransition(action: String, prior: String, result: String, start: Double?, skipBehavior: String = TrustedDayFlexibleTimeSkipBehavior.mustReviewBeforeSkip.rawValue, now: Double = 100, windowEnd: Double = 90) -> Bool {
        var state = FlexibleLedgerState()
        let digest = String(repeating: "a", count: 64)
        let operation = UUID()
        let intent = flexibleCanonical([("operation", operation.uuidString), ("item", digest), ("action", action), ("before", prior), ("after", result), ("start", start.map { String($0) } ?? "none"), ("authority", digest), ("commitments", digest), ("clock", digest)])
        let capability = flexibleCanonical([("journal", state.journalID.uuidString), ("generation", String(state.generation)), ("operation", operation.uuidString), ("intent", intent), ("issued", String(now - 1)), ("expires", String(now + 1))])
        let transition = FlexibleLedgerTransition(journalID: state.journalID, generation: state.generation, operationID: operation, occurrenceKey: "fixture", action: action, priorState: prior, resultingState: result, proposedStart: start, evidenceDigest: digest, authorityDigest: digest, commitmentDigest: digest, clockDigest: digest, itemDigest: digest, skipBehavior: skipBehavior, windowEnd: windowEnd, capturedNow: now, capabilityDigest: capability, capabilityIntent: intent, capabilityIssuedAt: now - 1, capabilityExpiresAt: now + 1, intentDigest: intent)
        return (try? TrustedDayFlexibleTimeReviewLedger.State.commit(transition, into: &state)) != nil
    }
}
#endif

public struct TrustedDayFlexibleTimeItem: Codable, Equatable, Sendable {
    public let seriesID: TrustedDayFlexibleTimeSeriesID
    public let occurrenceID: TrustedDayFlexibleTimeOccurrenceID
    public let kind: TrustedDayFlexibleTimeKind
    public let recurrence: TrustedDayFlexibleTimeRecurrence
    public let duration: TimeInterval
    public let minimumUsefulDuration: TimeInterval
    public let allowedWindow: TrustedDayFlexibleTimeWindow
    public let priority: TrustedDayFlexibleTimePriority
    public let skipBehavior: TrustedDayFlexibleTimeSkipBehavior
    public let timeZoneIdentifier: String
    public let reviewState: TrustedDayFlexibleTimeReviewState
    public let provenance: TrustedDayFlexibleTimeProvenance
    /// Preparation has a single, visible commitment dependency; other kinds have none.
    public let preparationFor: ExactTargetIdentity?
    public let completionAuthority: TrustedDayFlexibleTimeCompletionAuthority

    public init(seriesID: TrustedDayFlexibleTimeSeriesID, occurrenceID: TrustedDayFlexibleTimeOccurrenceID, kind: TrustedDayFlexibleTimeKind, recurrence: TrustedDayFlexibleTimeRecurrence, duration: TimeInterval, minimumUsefulDuration: TimeInterval, allowedWindow: TrustedDayFlexibleTimeWindow, priority: TrustedDayFlexibleTimePriority, skipBehavior: TrustedDayFlexibleTimeSkipBehavior, timeZoneIdentifier: String, reviewState: TrustedDayFlexibleTimeReviewState, provenance: TrustedDayFlexibleTimeProvenance, preparationFor: ExactTargetIdentity? = nil, completionAuthority: TrustedDayFlexibleTimeCompletionAuthority = .minderLocalReviewOnly) throws {
        guard occurrenceID.seriesID == seriesID,
              TimeZone(identifier: timeZoneIdentifier) != nil,
              duration.isFinite, minimumUsefulDuration.isFinite,
              duration > 0, duration <= 86_400, minimumUsefulDuration > 0, minimumUsefulDuration <= duration else {
            throw TrustedDayFlexibleTimeValidationError.invalidItem
        }
        guard (kind == .preparationBuffer) == (preparationFor != nil) else {
            throw TrustedDayFlexibleTimeValidationError.invalidPreparationBinding
        }
        if case .weekly(let weekdays) = recurrence {
            guard !weekdays.isEmpty, weekdays.allSatisfy({ (1...7).contains($0) }) else {
                throw TrustedDayFlexibleTimeValidationError.invalidRecurrence
            }
            guard weekdays.contains(Self.weekday(for: occurrenceID.localDate, timeZoneIdentifier: timeZoneIdentifier)) else {
                throw TrustedDayFlexibleTimeValidationError.occurrenceDoesNotMatchRecurrence
            }
        }
        self.seriesID = seriesID
        self.occurrenceID = occurrenceID
        self.kind = kind
        self.recurrence = recurrence
        self.duration = duration
        self.minimumUsefulDuration = minimumUsefulDuration
        self.allowedWindow = allowedWindow
        self.priority = priority
        self.skipBehavior = skipBehavior
        self.timeZoneIdentifier = timeZoneIdentifier
        self.reviewState = reviewState
        self.provenance = provenance
        self.preparationFor = preparationFor
        self.completionAuthority = completionAuthority
    }

    fileprivate static func weekday(for localDate: String, timeZoneIdentifier: String) -> Int {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZoneIdentifier)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let date = formatter.date(from: localDate), formatter.string(from: date) == localDate else { return -1 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier)!
        return calendar.component(.weekday, from: date)
    }
}

public struct TrustedDayFixedCommitment: Codable, Equatable, Sendable {
    public let exactTarget: ExactTargetIdentity
    public let start: Date
    public let end: Date
    public let ownerScope: ConfiguredSourceScopeID
    public let sourceVersion: String
    public let evidenceIDs: [SourceEvidenceID]

    public init(exactTarget: ExactTargetIdentity, start: Date, end: Date, ownerScope: ConfiguredSourceScopeID, sourceVersion: String, evidenceIDs: [SourceEvidenceID]) throws {
        guard start < end,
              !ownerScope.rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !evidenceIDs.isEmpty else {
            throw TrustedDayFlexibleTimeValidationError.invalidFixedCommitment
        }
        self.exactTarget = exactTarget
        self.start = start
        self.end = end
        self.ownerScope = ownerScope
        self.sourceVersion = sourceVersion
        self.evidenceIDs = evidenceIDs
    }
}

public enum TrustedDayFlexibleTimeDisposition: String, Codable, CaseIterable, Equatable, Sendable {
    case readyForReview
    case minimumDurationUnavailable
    case allowedWindowConflict
    case fixedCommitmentCollision
    case staleEvidence
    case scopeMismatch
    case missingPreparationCommitment
    case preparationTimingInvalid
    case occurrenceDayMismatch
    case unrepresentableLocalTime
    case notReviewable
    case missedAtWindowClose
}

public struct TrustedDayFlexibleTimeAssessment: Codable, Equatable, Sendable {
    public let occurrenceID: TrustedDayFlexibleTimeOccurrenceID
    public let disposition: TrustedDayFlexibleTimeDisposition
    public let proposedStart: Date?
    public let proposedEnd: Date?
    public let priority: TrustedDayFlexibleTimePriority
    public let reviewedSourceChange: Bool

    public init(occurrenceID: TrustedDayFlexibleTimeOccurrenceID, disposition: TrustedDayFlexibleTimeDisposition, proposedStart: Date?, proposedEnd: Date?, priority: TrustedDayFlexibleTimePriority) {
        self.occurrenceID = occurrenceID
        self.disposition = disposition
        self.proposedStart = proposedStart
        self.proposedEnd = proposedEnd
        self.priority = priority
        self.reviewedSourceChange = false
    }
}

public enum TrustedDayFlexibleTimeAction: String, Codable, CaseIterable, Equatable, Sendable {
    case move
    case skip
    case miss
    case restore
    case undo
}

public struct TrustedDayFlexibleTimeOperationID: Equatable, Hashable, Sendable {
    public let rawValue: UUID
    public init(rawValue: UUID) { self.rawValue = rawValue }
}

/// A reducer result is generation scoped.  A compacted lineage never turns an
/// old operation into a new one: its exact operation identity remains in the
/// bounded retired set until the ledger deliberately refuses further work.
public struct TrustedDayFlexibleTimeReviewLineage: Equatable, Sendable {
    public let journalID: UUID
    public let generation: Int
    public let sequence: Int

    fileprivate init(journalID: UUID, generation: Int, sequence: Int) {
        self.journalID = journalID
        self.generation = generation
        self.sequence = sequence
    }
}

/// An exact, single-journal operation capability. It can only be minted by the
/// ledger that will reduce it; callers cannot select a generation by hand.
public struct TrustedDayFlexibleTimeOperationCapability: Equatable, Sendable {
    public let operationID: TrustedDayFlexibleTimeOperationID
    fileprivate let journalID: UUID
    fileprivate let generation: Int
    fileprivate let intentDigest: String
    fileprivate let issuedAt: Date
    fileprivate let expiresAt: Date
    fileprivate init(operationID: TrustedDayFlexibleTimeOperationID, journalID: UUID, generation: Int, intentDigest: String, issuedAt: Date, expiresAt: Date) {
        self.operationID = operationID; self.journalID = journalID; self.generation = generation
        self.intentDigest = intentDigest; self.issuedAt = issuedAt; self.expiresAt = expiresAt
    }
}

public struct TrustedDayFlexibleTimeReviewLedger: Sendable {
    /// A review is a local state transition, not an operation hash.  The journal
    /// retains the transition chain and the reconstructed current state so a
    /// relaunch cannot accept a caller supplied stale `reviewState`.
    fileprivate final class State: @unchecked Sendable {
        static let processLock = NSLock(); static var fixtureWriteFailures = Set<String>()
        let lock = NSLock(); var journal = FlexibleLedgerState()
        let journalURL: URL?; let key: SymmetricKey?
        init() { journalURL = nil; key = nil }
        #if DEBUG
        init?(creating journalURL: URL, key: Data) {
            guard key.count == 32 else { return nil }
            self.journalURL = journalURL; self.key = SymmetricKey(data: key)
            Self.processLock.lock(); defer { Self.processLock.unlock() }
            guard (try? Self.withDiskLock(journalURL) {
                !FileManager.default.fileExists(atPath: journalURL.path) && Self.write(.init(), journalURL, self.key!)
            }) == true else { return nil }
        }
        init?(opening journalURL: URL, key: Data) {
            guard key.count == 32 else { return nil }
            self.journalURL = journalURL; self.key = SymmetricKey(data: key)
            Self.processLock.lock(); defer { Self.processLock.unlock() }
            guard (try? Self.withDiskLock(journalURL) {
                FileManager.default.fileExists(atPath: journalURL.path) && Self.read(journalURL, self.key!) != nil
            }) == true else { return nil }
        }
        static func failNextFixtureWrite(_ journalURL: URL) {
            processLock.lock(); defer { processLock.unlock() }
            fixtureWriteFailures.insert(journalURL.standardizedFileURL.path)
        }
        #endif
        func commit(_ draft: FlexibleLedgerTransition) throws -> FlexibleLedgerTransition {
            lock.lock(); defer { lock.unlock() }
            guard let journalURL, let key else {
                var values = journal
                let result = try Self.commit(draft, into: &values)
                journal = values
                return result
            }
            Self.processLock.lock(); defer { Self.processLock.unlock() }
            return try Self.withDiskLock(journalURL) {
                guard var values = Self.read(journalURL, key) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
                let result = try Self.commit(draft, into: &values)
                guard Self.write(values, journalURL, key) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
                journal = values
                return result
            }
        }
        func issue(_ operationID: TrustedDayFlexibleTimeOperationID, intentDigest: String, now: Date, expiresAt: Date) throws -> TrustedDayFlexibleTimeOperationCapability {
            lock.lock(); defer { lock.unlock() }
            guard flexibleIsHex(intentDigest), now.timeIntervalSinceReferenceDate.isFinite,
                  expiresAt.timeIntervalSinceReferenceDate.isFinite, now < expiresAt,
                  expiresAt.timeIntervalSince(now) <= 300 else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
            guard let journalURL, let key else {
                return .init(operationID: operationID, journalID: journal.journalID, generation: journal.transitions.count >= FlexibleLedgerState.activeCapacity ? journal.generation + 1 : journal.generation, intentDigest: intentDigest, issuedAt: now, expiresAt: expiresAt)
            }
            Self.processLock.lock(); defer { Self.processLock.unlock() }
            return try Self.withDiskLock(journalURL) {
                guard let values = Self.read(journalURL, key) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
                journal = values
                return .init(operationID: operationID, journalID: values.journalID, generation: values.transitions.count >= FlexibleLedgerState.activeCapacity ? values.generation + 1 : values.generation, intentDigest: intentDigest, issuedAt: now, expiresAt: expiresAt)
            }
        }
        fileprivate static func commit(_ input: FlexibleLedgerTransition, into state: inout FlexibleLedgerState) throws -> FlexibleLedgerTransition {
            guard validate(state) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
            if let existing = state.transitions.first(where: { $0.operationID == input.operationID }) {
                guard existing.intentDigest == input.intentDigest else { throw TrustedDayFlexibleTimeValidationError.replayedOperation }
                return existing
            }
            guard !state.retiredOperations.contains(input.operationID) else { throw TrustedDayFlexibleTimeValidationError.replayedOperation }
            guard input.capabilityDigest == flexibleCapabilityDigest(input), input.capabilityIntent == input.intentDigest,
                  input.capabilityIssuedAt.isFinite, input.capabilityExpiresAt.isFinite,
                  input.capabilityIssuedAt <= input.capturedNow, input.capturedNow < input.capabilityExpiresAt,
                  input.capabilityExpiresAt - input.capabilityIssuedAt <= 300 else { throw TrustedDayFlexibleTimeValidationError.expiredCapability }
            let requiresCompaction = state.transitions.count >= FlexibleLedgerState.activeCapacity
            let requiredGeneration = requiresCompaction ? state.generation + 1 : state.generation
            guard state.journalID == input.journalID || input.journalID == nil,
                  input.generation == 0 || input.generation == requiredGeneration else {
                throw TrustedDayFlexibleTimeValidationError.replayedOperation
            }
            // A compacted receipt is retained exactly, not probabilistically.
            // Once this bounded proof store is full, stop rather than silently
            // forgetting an operation that could be replayed later.
            if requiresCompaction {
                guard state.retiredOperations.count + state.transitions.count <= FlexibleLedgerState.retiredCapacity else {
                    throw TrustedDayFlexibleTimeValidationError.ledgerCapacityExceeded
                }
                for receipt in state.transitions {
                    state.retiredOperations.insert(receipt.operationID)
                    state.baseStates[receipt.occurrenceKey] = receipt.resultingState
                }
                state.transitions.removeAll(keepingCapacity: true)
                state.generation += 1
            }
            let key = input.occurrenceKey
            let actual = state.currentStates[key] ?? input.priorState
            guard actual == input.priorState else { throw TrustedDayFlexibleTimeValidationError.invalidReviewAction }
            var output = input
            output.journalID = state.journalID
            output.generation = state.generation
            output.sequence = state.nextSequence
            output.transitionDigest = transitionDigest(output)
            state.nextSequence += 1
            state.transitions.append(output)
            state.currentStates[key] = output.resultingState
            guard validate(state) else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
            return output
        }
        private static func read(_ url: URL, _ key: SymmetricKey) -> FlexibleLedgerState? {
            guard let data = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(FlexibleLedgerJournal.self, from: data), envelope.version == 4, envelope.seal == seal(envelope.state, key), validate(envelope.state) else { return nil }; return envelope.state
        }
        private static func write(_ state: FlexibleLedgerState, _ url: URL, _ key: SymmetricKey) -> Bool {
            if fixtureWriteFailures.remove(url.standardizedFileURL.path) != nil { return false }
            let envelope = FlexibleLedgerJournal(version: 4, state: state, seal: seal(state, key)); let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; guard let data = try? encoder.encode(envelope) else { return false }; do { try data.write(to: url, options: .atomic); return true } catch { return false }
        }
        private static func seal(_ state: FlexibleLedgerState, _ key: SymmetricKey) -> String {
            guard let data = try? canonicalEncoder.encode(state) else { return "" }
            return HMAC<SHA256>.authenticationCode(for: data, using: key).map { String(format: "%02x", $0) }.joined()
        }
        private static func validate(_ state: FlexibleLedgerState) -> Bool {
            guard state.generation > 0, state.nextSequence > 0,
                  state.transitions.count <= FlexibleLedgerState.activeCapacity,
                  state.retiredOperations.valid, state.retiredOperations.count <= FlexibleLedgerState.retiredCapacity else { return false }
            var reconstructed = state.baseStates; var previous = 0
            for receipt in state.transitions {
                guard receipt.journalID == state.journalID, receipt.generation == state.generation,
                      receipt.sequence > previous, receipt.sequence < state.nextSequence,
                      receipt.transitionDigest == transitionDigest(receipt), receipt.intentDigest.count == 64,
                      semanticTransitionIsLegal(receipt),
                      reconstructed[receipt.occurrenceKey] ?? receipt.priorState == receipt.priorState else { return false }
                reconstructed[receipt.occurrenceKey] = receipt.resultingState; previous = receipt.sequence
            }
            return reconstructed == state.currentStates && Set(state.transitions.map(\.operationID)).count == state.transitions.count && !state.transitions.contains(where: { state.retiredOperations.contains($0.operationID) })
        }
        private static func withDiskLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
            #if canImport(Darwin)
            let lockURL = url.appendingPathExtension("lock")
            let descriptor = Darwin.open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
            defer { Darwin.close(descriptor) }
            guard flock(descriptor, LOCK_EX) == 0 else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
            defer { _ = flock(descriptor, LOCK_UN) }
            #endif
            return try body()
        }
    }
    private let state: State
    fileprivate init(state: State = .init()) { self.state = state }

    fileprivate func commit(_ transition: FlexibleLedgerTransition) throws -> FlexibleLedgerTransition {
        try state.commit(transition)
    }
    fileprivate func issueCapability(operationID: TrustedDayFlexibleTimeOperationID, intentDigest: String, now: Date, expiresAt: Date) throws -> TrustedDayFlexibleTimeOperationCapability {
        try state.issue(operationID, intentDigest: intentDigest, now: now, expiresAt: expiresAt)
    }
}
private struct FlexibleLedgerTransition: Codable, Equatable {
    var journalID: UUID? = nil; var generation: Int = 0; var sequence: Int = 0
    let operationID: UUID; let occurrenceKey: String; let action: String
    let priorState: String; let resultingState: String; let proposedStart: Double?
    let evidenceDigest: String; let authorityDigest: String; let commitmentDigest: String; let clockDigest: String
    let itemDigest: String; let skipBehavior: String; let windowEnd: Double; let capturedNow: Double
    let capabilityDigest: String; let capabilityIntent: String; let capabilityIssuedAt: Double; let capabilityExpiresAt: Double
    let intentDigest: String; var transitionDigest: String = ""
}
private struct FlexibleLedgerState: Codable {
    static let activeCapacity = 512
    static let retiredCapacity = 2_048
    var journalID = UUID(); var generation = 1; var nextSequence = 1
    var baseStates: [String: String] = [:]; var currentStates: [String: String] = [:]
    var transitions: [FlexibleLedgerTransition] = []; var retiredOperations = FlexibleRetiredOperationSet()
}
private struct FlexibleLedgerJournal: Codable { let version: Int; let state: FlexibleLedgerState; let seal: String }
private var canonicalEncoder: JSONEncoder { let value = JSONEncoder(); value.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return value }
private func transitionDigest(_ value: FlexibleLedgerTransition) -> String { flexibleCanonical([("journal", value.journalID?.uuidString ?? "unissued"), ("generation", String(value.generation)), ("sequence", String(value.sequence)), ("operation", value.operationID.uuidString), ("occurrence", value.occurrenceKey), ("action", value.action), ("prior", value.priorState), ("result", value.resultingState), ("start", value.proposedStart.map { String($0) } ?? "none"), ("evidence", value.evidenceDigest), ("authority", value.authorityDigest), ("commitments", value.commitmentDigest), ("clock", value.clockDigest), ("item", value.itemDigest), ("skip", value.skipBehavior), ("windowEnd", String(value.windowEnd)), ("now", String(value.capturedNow)), ("capability", value.capabilityDigest), ("intent", value.intentDigest)]) }
private func semanticTransitionIsLegal(_ value: FlexibleLedgerTransition) -> Bool {
    guard value.capturedNow.isFinite, value.windowEnd.isFinite, value.intentDigest == flexibleIntentDigest(value),
          flexibleIsHex(value.evidenceDigest), flexibleIsHex(value.authorityDigest), flexibleIsHex(value.commitmentDigest),
          flexibleIsHex(value.clockDigest), flexibleIsHex(value.itemDigest), value.evidenceDigest == value.authorityDigest else { return false }
    switch (value.action, value.priorState, value.resultingState) {
    case ("move", "readyForReview", "acceptedLocally"), ("move", "restoredForReview", "acceptedLocally"):
        return value.proposedStart?.isFinite == true
    case ("skip", "readyForReview", "skippedLocally"), ("skip", "restoredForReview", "skippedLocally"):
        return value.proposedStart == nil
    case ("miss", "readyForReview", "missedLocally"), ("miss", "restoredForReview", "missedLocally"):
        return value.proposedStart == nil && value.skipBehavior == TrustedDayFlexibleTimeSkipBehavior.marksMissedWhenWindowCloses.rawValue && value.capturedNow > value.windowEnd
    case ("restore", "skippedLocally", "restoredForReview"), ("restore", "missedLocally", "restoredForReview"):
        return value.proposedStart == nil
    case ("undo", "acceptedLocally", "restoredForReview"), ("undo", "skippedLocally", "restoredForReview"), ("undo", "missedLocally", "restoredForReview"):
        return value.proposedStart == nil
    default: return false
    }
}
/// Exact, canonical operation identities retained across compaction. There are
/// no hash collisions or false positives. Capacity exhaustion is explicit.
private struct FlexibleRetiredOperationSet: Codable, Equatable {
    private var ids: [UUID] = []
    var count: Int { ids.count }
    var valid: Bool { ids.count == Set(ids).count && ids == ids.sorted { $0.uuidString < $1.uuidString } }
    mutating func insert(_ id: UUID) { guard !contains(id) else { return }; ids.append(id); ids.sort { $0.uuidString < $1.uuidString } }
    func contains(_ id: UUID) -> Bool { ids.contains(id) }
}

private func flexibleIntentDigest(_ value: FlexibleLedgerTransition) -> String {
    flexibleCanonical([("operation", value.operationID.uuidString), ("item", value.itemDigest), ("action", value.action), ("before", value.priorState), ("after", value.resultingState), ("start", value.proposedStart.map { String($0) } ?? "none"), ("authority", value.authorityDigest), ("commitments", value.commitmentDigest), ("clock", value.clockDigest)])
}
private func flexibleCapabilityDigest(_ value: FlexibleLedgerTransition) -> String {
    flexibleCanonical([("journal", value.journalID?.uuidString ?? "unissued"), ("generation", String(value.generation)), ("operation", value.operationID.uuidString), ("intent", value.capabilityIntent), ("issued", String(value.capabilityIssuedAt)), ("expires", String(value.capabilityExpiresAt))])
}

public struct TrustedDayFlexibleTimeReviewReceipt: Equatable, Sendable {
    public let operationID: TrustedDayFlexibleTimeOperationID
    public let occurrenceID: TrustedDayFlexibleTimeOccurrenceID
    public let action: TrustedDayFlexibleTimeAction
    public let priorState: TrustedDayFlexibleTimeReviewState
    public let resultingState: TrustedDayFlexibleTimeReviewState
    public let evidenceSignature: String
    public let planSignature: String
    public let evaluatedAt: Date
    public let proposedLocalStart: Date?
    public let lineage: TrustedDayFlexibleTimeReviewLineage
    public let sourceWasChanged: Bool

    fileprivate init(operationID: TrustedDayFlexibleTimeOperationID, occurrenceID: TrustedDayFlexibleTimeOccurrenceID, action: TrustedDayFlexibleTimeAction, priorState: TrustedDayFlexibleTimeReviewState, resultingState: TrustedDayFlexibleTimeReviewState, evidenceSignature: String, planSignature: String, evaluatedAt: Date, proposedLocalStart: Date?, lineage: TrustedDayFlexibleTimeReviewLineage) {
        self.operationID = operationID
        self.occurrenceID = occurrenceID
        self.action = action
        self.priorState = priorState
        self.resultingState = resultingState
        self.evidenceSignature = evidenceSignature
        self.planSignature = planSignature
        self.evaluatedAt = evaluatedAt
        self.proposedLocalStart = proposedLocalStart
        self.lineage = lineage
        self.sourceWasChanged = false
    }
}

public enum TrustedDayFlexibleTimeValidationError: Error, Equatable, Sendable {
    case invalidClock
    case invalidAllowedWindow
    case invalidRecurrence
    case invalidOccurrenceIdentity
    case missingProvenance
    case invalidItem
    case invalidPreparationBinding
    case occurrenceDoesNotMatchRecurrence
    case invalidFixedCommitment
    case invalidReviewAction
    case invalidAuthority
    case invalidMoveTime
    case expiredCapability
    case replayedOperation
    case ledgerCapacityExceeded
}

public enum TrustedDayFlexibleTimePlanner {
    /// Produces a local proposal only. The `false` flag disables all evaluation.
    public static func assess(item: TrustedDayFlexibleTimeItem, dayStart: Date, fixedCommitments: [TrustedDayFixedCommitment], evaluation: TrustedDayFlexibleTimeEvaluation, featureEnabled: Bool) -> TrustedDayFlexibleTimeAssessment? {
        guard featureEnabled else { return nil }
        let authority = evaluation.authority
        let now = authority.policyClock.now()
        guard evaluation.snapshotID == authority.snapshot.id, evaluation.evidenceSignature == authority.evidenceSignature, authority.isCurrent(at: now) else { return assessment(item, .staleEvidence) }
        guard item.provenance.ownerScope == authority.snapshot.configuredScope.id else { return assessment(item, .scopeMismatch) }
        guard authority.covers(item.provenance, at: now) else { return assessment(item, .staleEvidence) }
        guard Set(fixedCommitments.map(flexibleFixedCommitmentCanonical)) == Set(authority.fixedCommitments.map(flexibleFixedCommitmentCanonical)) else { return assessment(item, .staleEvidence) }
        guard item.reviewState == .draft || item.reviewState == .readyForReview || item.reviewState == .restoredForReview else { return assessment(item, .notReviewable) }
        let zone = TimeZone(identifier: item.timeZoneIdentifier)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd"
        guard formatter.string(from: dayStart) == item.occurrenceID.localDate else { return assessment(item, .occurrenceDayMismatch) }
        guard let start = strictWallTime(item.allowedWindow.start, on: dayStart, calendar: calendar),
              let end = strictWallTime(item.allowedWindow.end, on: dayStart, calendar: calendar) else {
            return assessment(item, .unrepresentableLocalTime)
        }
        if now > end, item.skipBehavior == .marksMissedWhenWindowCloses {
            return assessment(item, .missedAtWindowClose)
        }
        guard end.timeIntervalSince(start) >= item.minimumUsefulDuration else { return assessment(item, .minimumDurationUnavailable) }
        let proposalEnd = start.addingTimeInterval(item.duration)
        guard proposalEnd <= end else { return assessment(item, .allowedWindowConflict) }
        let validCommitments = fixedCommitments.filter { authority.covers($0, at: now, timeZoneIdentifier: item.timeZoneIdentifier) }
        guard validCommitments.count == fixedCommitments.count else { return assessment(item, .staleEvidence) }
        if let preparationFor = item.preparationFor {
            guard let commitment = validCommitments.first(where: { $0.exactTarget == preparationFor }) else { return assessment(item, .missingPreparationCommitment) }
            guard proposalEnd <= commitment.start else { return assessment(item, .preparationTimingInvalid) }
        }
        let overlapping = validCommitments.filter { $0.start < proposalEnd && start < $0.end }
        guard overlapping.isEmpty else { return assessment(item, .fixedCommitmentCollision) }
        return .init(occurrenceID: item.occurrenceID, disposition: .readyForReview, proposedStart: start, proposedEnd: proposalEnd, priority: item.priority)
    }

    public static func assessAll(items: [TrustedDayFlexibleTimeItem], dayStart: Date, fixedCommitments: [TrustedDayFixedCommitment], evaluation: TrustedDayFlexibleTimeEvaluation, featureEnabled: Bool) -> [TrustedDayFlexibleTimeAssessment] {
        items.compactMap { assess(item: $0, dayStart: dayStart, fixedCommitments: fixedCommitments, evaluation: evaluation, featureEnabled: featureEnabled) }
            .sorted { $0.priority == $1.priority ? $0.occurrenceID.localDate < $1.occurrenceID.localDate : $0.priority > $1.priority }
    }

    public static func applyLocalReview(action: TrustedDayFlexibleTimeAction, to item: TrustedDayFlexibleTimeItem, dayStart: Date, fixedCommitments: [TrustedDayFixedCommitment], evaluation: TrustedDayFlexibleTimeEvaluation, featureEnabled: Bool, operationID: TrustedDayFlexibleTimeOperationID, ledger: inout TrustedDayFlexibleTimeReviewLedger, proposedLocalClock: TrustedDayFlexibleTimeClock? = nil) throws -> TrustedDayFlexibleTimeReviewReceipt {
        let now = evaluation.authority.policyClock.now()
        guard featureEnabled,
              let window = validatedContext(item: item, dayStart: dayStart, evaluation: evaluation, now: now) else { throw TrustedDayFlexibleTimeValidationError.invalidReviewAction }
        let authority = evaluation.authority
        let next: TrustedDayFlexibleTimeReviewState
        let proposedLocalStart: Date?
        switch (action, item.reviewState) {
        case (.move, .readyForReview), (.move, .restoredForReview):
            guard let proposedLocalClock,
                  let resolvedStart = validMove(proposedLocalClock, for: item, dayStart: dayStart, fixedCommitments: fixedCommitments, evaluation: evaluation, now: now) else {
                throw TrustedDayFlexibleTimeValidationError.invalidMoveTime
            }
            proposedLocalStart = resolvedStart
            next = .acceptedLocally
        case (.skip, .readyForReview), (.skip, .restoredForReview):
            proposedLocalStart = nil
            next = .skippedLocally
        case (.miss, .readyForReview) where item.skipBehavior == .marksMissedWhenWindowCloses,
             (.miss, .restoredForReview) where item.skipBehavior == .marksMissedWhenWindowCloses:
            guard now > window.end else { throw TrustedDayFlexibleTimeValidationError.invalidReviewAction }
            proposedLocalStart = nil
            next = .missedLocally
        case (.restore, .skippedLocally), (.restore, .missedLocally), (.undo, .acceptedLocally), (.undo, .skippedLocally), (.undo, .missedLocally):
            proposedLocalStart = nil
            next = .restoredForReview
        default: throw TrustedDayFlexibleTimeValidationError.invalidReviewAction
        }
        let planSignature = planSignature(item: item, start: proposedLocalStart, before: item.reviewState, after: next, action: action, authority: authority, commitments: fixedCommitments, evaluatedAt: now)
        let itemDigest = flexibleItemCanonical(item)
        let commitmentDigest = flexibleDigest(fixedCommitments.map(flexibleFixedCommitmentCanonical).sorted())
        let clockDigest = flexibleCanonical([("evaluated", String(authority.evaluatedAt.timeIntervalSinceReferenceDate)), ("now", String(now.timeIntervalSinceReferenceDate)), ("expiry", String(authority.expiresAt.timeIntervalSinceReferenceDate))])
        let intent = flexibleCanonical([("operation", operationID.rawValue.uuidString), ("item", itemDigest), ("action", action.rawValue), ("before", item.reviewState.rawValue), ("after", next.rawValue), ("start", proposedLocalStart.map { String($0.timeIntervalSinceReferenceDate) } ?? "none"), ("authority", authority.evidenceSignature), ("commitments", commitmentDigest), ("clock", clockDigest)])
        let capability = try ledger.issueCapability(operationID: operationID, intentDigest: intent, now: now, expiresAt: min(authority.expiresAt, now.addingTimeInterval(300)))
        let capabilityDigest = flexibleCanonical([("journal", capability.journalID.uuidString), ("generation", String(capability.generation)), ("operation", capability.operationID.rawValue.uuidString), ("intent", capability.intentDigest), ("issued", String(capability.issuedAt.timeIntervalSinceReferenceDate)), ("expires", String(capability.expiresAt.timeIntervalSinceReferenceDate))])
        let transition = FlexibleLedgerTransition(journalID: capability.journalID, generation: capability.generation, operationID: capability.operationID.rawValue, occurrenceKey: flexibleOccurrenceCanonical(item.occurrenceID), action: action.rawValue, priorState: item.reviewState.rawValue, resultingState: next.rawValue, proposedStart: proposedLocalStart?.timeIntervalSinceReferenceDate, evidenceDigest: evaluation.evidenceSignature, authorityDigest: authority.evidenceSignature, commitmentDigest: commitmentDigest, clockDigest: clockDigest, itemDigest: itemDigest, skipBehavior: item.skipBehavior.rawValue, windowEnd: window.end.timeIntervalSinceReferenceDate, capturedNow: now.timeIntervalSinceReferenceDate, capabilityDigest: capabilityDigest, capabilityIntent: capability.intentDigest, capabilityIssuedAt: capability.issuedAt.timeIntervalSinceReferenceDate, capabilityExpiresAt: capability.expiresAt.timeIntervalSinceReferenceDate, intentDigest: intent)
        let committed = try ledger.commit(transition)
        guard let journalID = committed.journalID else { throw TrustedDayFlexibleTimeValidationError.invalidAuthority }
        return .init(operationID: capability.operationID, occurrenceID: item.occurrenceID, action: action, priorState: item.reviewState, resultingState: next, evidenceSignature: authority.evidenceSignature, planSignature: planSignature, evaluatedAt: now, proposedLocalStart: proposedLocalStart, lineage: .init(journalID: journalID, generation: committed.generation, sequence: committed.sequence))
    }

    private static func assessment(_ item: TrustedDayFlexibleTimeItem, _ disposition: TrustedDayFlexibleTimeDisposition) -> TrustedDayFlexibleTimeAssessment {
        .init(occurrenceID: item.occurrenceID, disposition: disposition, proposedStart: nil, proposedEnd: nil, priority: item.priority)
    }

    /// `Calendar` otherwise rolls a nonexistent spring-forward wall time forward.
    /// Accept a value only when converting it back yields the exact requested clock.
    private static func strictWallTime(_ clock: TrustedDayFlexibleTimeClock, on day: Date, calendar: Calendar) -> Date? {
        guard let value = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: day) else { return nil }
        let returned = calendar.dateComponents([.hour, .minute, .second], from: value)
        guard returned.hour == clock.hour, returned.minute == clock.minute, returned.second == 0 else { return nil }
        let date = calendar.dateComponents([.year, .month, .day], from: day)
        var wanted = DateComponents()
        wanted.year = date.year; wanted.month = date.month; wanted.day = date.day
        wanted.hour = clock.hour; wanted.minute = clock.minute; wanted.second = 0
        let beforeDay = calendar.startOfDay(for: day).addingTimeInterval(-1)
        guard let first = calendar.nextDate(after: beforeDay, matching: wanted, matchingPolicy: .strict, repeatedTimePolicy: .first, direction: .forward),
              let last = calendar.nextDate(after: beforeDay, matching: wanted, matchingPolicy: .strict, repeatedTimePolicy: .last, direction: .forward),
              first == last, first == value else { return nil }
        return value
    }

    private static func validMove(_ requestedClock: TrustedDayFlexibleTimeClock, for item: TrustedDayFlexibleTimeItem, dayStart: Date, fixedCommitments: [TrustedDayFixedCommitment], evaluation: TrustedDayFlexibleTimeEvaluation, now: Date) -> Date? {
        let authority = evaluation.authority
        let zone = TimeZone(identifier: item.timeZoneIdentifier)!
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = zone; formatter.dateFormat = "yyyy-MM-dd"
        guard formatter.string(from: dayStart) == item.occurrenceID.localDate,
              let proposed = strictWallTime(requestedClock, on: dayStart, calendar: calendar),
              let windowStart = strictWallTime(item.allowedWindow.start, on: dayStart, calendar: calendar),
              let windowEnd = strictWallTime(item.allowedWindow.end, on: dayStart, calendar: calendar),
              proposed >= windowStart,
              proposed.addingTimeInterval(item.duration) <= windowEnd else { return nil }
        guard Set(fixedCommitments.map(flexibleFixedCommitmentCanonical)) == Set(authority.fixedCommitments.map(flexibleFixedCommitmentCanonical)) else { return nil }
        let valid = fixedCommitments.filter { authority.covers($0, at: now, timeZoneIdentifier: item.timeZoneIdentifier) }
        guard valid.count == fixedCommitments.count else { return nil }
        let proposedEnd = proposed.addingTimeInterval(item.duration)
        if let target = item.preparationFor {
            guard let commitment = valid.first(where: { $0.exactTarget == target }), proposedEnd <= commitment.start else { return nil }
        }
        guard !valid.contains(where: { $0.start < proposedEnd && proposed < $0.end }) else { return nil }
        return proposed
    }

    private static func validatedContext(item: TrustedDayFlexibleTimeItem, dayStart: Date, evaluation: TrustedDayFlexibleTimeEvaluation, now: Date) -> (start: Date, end: Date)? {
        let authority = evaluation.authority
        guard evaluation.snapshotID == authority.snapshot.id,
              evaluation.evidenceSignature == authority.evidenceSignature,
              authority.isCurrent(at: now),
              authority.covers(item.provenance, at: now),
              item.provenance.ownerScope == authority.snapshot.configuredScope.id else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        guard let zone = TimeZone(identifier: item.timeZoneIdentifier) else { return nil }
        calendar.timeZone = zone
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = zone; formatter.dateFormat = "yyyy-MM-dd"
        guard formatter.string(from: dayStart) == item.occurrenceID.localDate,
              let start = strictWallTime(item.allowedWindow.start, on: dayStart, calendar: calendar),
              let end = strictWallTime(item.allowedWindow.end, on: dayStart, calendar: calendar) else { return nil }
        return (start, end)
    }

    private static func planSignature(item: TrustedDayFlexibleTimeItem, start: Date?, before: TrustedDayFlexibleTimeReviewState, after: TrustedDayFlexibleTimeReviewState, action: TrustedDayFlexibleTimeAction, authority: TrustedDayFlexibleTimeAuthority, commitments: [TrustedDayFixedCommitment], evaluatedAt: Date) -> String {
        flexibleCanonical([("series", item.seriesID.rawValue.uuidString), ("occurrence", item.occurrenceID.localDate), ("kind", item.kind.rawValue), ("duration", item.duration.description), ("evidence", item.provenance.sourceEvidenceIDs.map(\.rawValue.uuidString).sorted().joined(separator: ",")), ("authority", authority.evidenceSignature), ("snapshots", authority.snapshots.map { $0.id.uuidString }.sorted().flexiblePacked), ("commitments", commitments.map(flexibleFixedCommitmentCanonical).sorted().flexiblePacked), ("action", action.rawValue), ("before", before.rawValue), ("after", after.rawValue), ("start", start?.timeIntervalSince1970.description ?? "none"), ("now", String(evaluatedAt.timeIntervalSince1970))])
    }
}

private func flexibleCanonical(_ fields: [(String, String)]) -> String {
    let bytes = fields.map { key, value in "\(key.utf8.count)#\(key)\(value.utf8.count)#\(value)" }.joined()
    return SHA256.hash(data: Data(bytes.utf8)).map { String(format: "%02x", $0) }.joined()
}

private func flexibleFieldValueCanonical(_ value: SourceFieldValue) -> String {
    switch value {
    case let .text(value): return flexibleCanonical([("kind", "text"), ("value", value)])
    case let .instant(value): return flexibleCanonical([("kind", "instant"), ("value", String(value.timeIntervalSince1970))])
    case let .durationSeconds(value): return flexibleCanonical([("kind", "duration"), ("value", String(value))])
    case let .integer(value): return flexibleCanonical([("kind", "integer"), ("value", String(value))])
    case let .boolean(value): return flexibleCanonical([("kind", "boolean"), ("value", value ? "1" : "0")])
    }
}
private func flexibleFieldEvidenceCanonical(_ value: FieldEvidence) -> String {
    flexibleCanonical([("meaning", value.meaning.rawValue), ("kind", value.kind.rawValue), ("field", value.opaqueFieldReference), ("fingerprint", value.valueFingerprint), ("value", flexibleFieldValueCanonical(value.value)), ("visibility", value.visibility.rawValue), ("observed", flexibleDateCanonical(value.observedAt)), ("version", value.sourceVersion)])
}
private func flexibleSnapshotCanonical(_ value: SourceSnapshot) -> String {
    flexibleCanonical([("id", value.id.uuidString), ("adapter", value.adapterKind.rawValue), ("scope", value.configuredScope.id.rawValue), ("scopeAdapter", value.configuredScope.adapterKind.rawValue), ("source", value.configuredScope.exactSourceIdentity.rawValue), ("display", value.configuredScope.displayName), ("scopeContract", value.configuredScope.contractVersion.rawValue), ("permission", value.permissionState.rawValue), ("refresh", value.refreshState.rawValue), ("completeness", value.completeness.rawValue), ("observed", flexibleDateCanonical(value.observedAt)), ("lastSuccess", value.lastSuccessfulObservationAt.map(flexibleDateCanonical) ?? "none"), ("retained", value.retainedEvidencePolicy.rawValue), ("issue", value.issueReason?.rawValue ?? "none"), ("route", flexibleRecoveryRouteCanonical(value.recoveryRoute)), ("version", value.sourceVersion), ("evidence", value.evidenceIDs.map { $0.rawValue.uuidString }.sorted().flexiblePacked), ("contract", value.contractVersion.rawValue)])
}
private func flexibleRecoveryRouteCanonical(_ value: SourceRecoveryRoute) -> String {
    switch value {
    case .none:
        return flexibleCanonical([("kind", "none"), ("route", "none")])
    case let .action(kind, opaqueRouteID):
        return flexibleCanonical([("kind", kind.rawValue), ("route", opaqueRouteID)])
    }
}
private func flexibleDateCanonical(_ value: Date) -> String {
    String(value.timeIntervalSinceReferenceDate)
}
private func flexibleFixedCommitmentCanonical(_ value: TrustedDayFixedCommitment) -> String {
    flexibleCanonical([("kind", value.exactTarget.kind.rawValue), ("target", value.exactTarget.opaqueID), ("start", String(value.start.timeIntervalSince1970)), ("end", String(value.end.timeIntervalSince1970)), ("scope", value.ownerScope.rawValue), ("version", value.sourceVersion), ("evidence", value.evidenceIDs.map { $0.rawValue.uuidString }.sorted().flexiblePacked)])
}
private func flexibleOccurrenceCanonical(_ value: TrustedDayFlexibleTimeOccurrenceID) -> String {
    flexibleCanonical([("series", value.seriesID.rawValue.uuidString), ("date", value.localDate)])
}
private func flexibleItemCanonical(_ value: TrustedDayFlexibleTimeItem) -> String {
    let recurrence: String
    switch value.recurrence {
    case .once: recurrence = "once"
    case let .weekly(weekdays): recurrence = "weekly:\(weekdays.sorted().map(String.init).joined(separator: ","))"
    }
    return flexibleCanonical([("occurrence", flexibleOccurrenceCanonical(value.occurrenceID)), ("kind", value.kind.rawValue), ("recurrence", recurrence), ("duration", String(value.duration)), ("minimum", String(value.minimumUsefulDuration)), ("window", "\(value.allowedWindow.start.hour):\(value.allowedWindow.start.minute)-\(value.allowedWindow.end.hour):\(value.allowedWindow.end.minute)"), ("priority", String(value.priority.rawValue)), ("skip", value.skipBehavior.rawValue), ("zone", value.timeZoneIdentifier), ("scope", value.provenance.ownerScope.rawValue), ("evidence", value.provenance.sourceEvidenceIDs.map { $0.rawValue.uuidString }.sorted().flexiblePacked), ("observed", String(value.provenance.observedAt.timeIntervalSinceReferenceDate)), ("preparation", value.preparationFor.map { "\($0.kind.rawValue):\($0.opaqueID)" } ?? "none"), ("completion", value.completionAuthority.rawValue)])
}
private extension Array where Element == String {
    var flexiblePacked: String { map { "\($0.utf8.count):\($0)" }.joined(separator: "|") }
}
private func flexibleDigest(_ values: [String]) -> String { SHA256.hash(data: Data(values.flexiblePacked.utf8)).map { String(format: "%02x", $0) }.joined() }
private func flexibleIsHex(_ value: String) -> Bool { value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }

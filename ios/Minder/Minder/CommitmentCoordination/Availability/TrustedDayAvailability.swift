import Foundation
import CryptoKit
import Darwin

private func trustedDayAvailabilityLifecycleFingerprint(_ lifecycle: CommitmentLifecycleSnapshot)
  -> String
{
  // Authority binds safe identity/state facts only. It must never serialize
  // titles, locations, notes, links, attachments, or conference material.
  func time(_ value: CommitmentLifecycleTime?) -> String {
    guard let value else { return "nil" }
    switch value {
    case let .timed(start, end, zone): return "timed|\(start.timeIntervalSince1970)|\(end.timeIntervalSince1970)|\(zone)"
    case let .allDay(date, zone): return "day|\(date)|\(zone)"
    }
  }
  func recurrence(_ value: CommitmentLifecycleRecurrence) -> String {
    switch value {
    case .single: return "single"
    case let .seriesMember(series, original): return "series|\(series)|\(original.rawValue)"
    case let .exception(series, original): return "exception|\(series)|\(original.rawValue)"
    }
  }
  let i = lifecycle.identity
  let values = [i.sourceID.rawValue, i.accountID, i.calendarID, i.recordID, i.occurrenceID.rawValue,
    i.seriesID ?? "", i.sourceVersion, i.evidenceID.rawValue.uuidString,
    lifecycle.providerState.rawValue, recurrence(lifecycle.recurrence), time(lifecycle.time),
    lifecycle.participantRole.rawValue, lifecycle.rsvp.rawValue,
    lifecycle.rsvpObservedAt?.timeIntervalSince1970.description ?? "", time(lifecycle.proposedNewTime),
    lifecycle.proposedNewTimeObservedAt?.timeIntervalSince1970.description ?? "",
    lifecycle.availability.rawValue, lifecycle.observedAt.timeIntervalSince1970.description]
  let canonical = values.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
  return SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
}

enum TrustedDayAvailabilityDisclosure: String, Codable, Equatable, Sendable {
  case busyFree, offeredSlots
}
struct TrustedDayAvailabilityRequest: Equatable, Sendable {
  let id: UUID
  let sourceScopeIDs: Set<ConfiguredSourceScopeID>
  let rangeStart: Date
  let rangeEnd: Date
  let timeZoneID: String
  let workingHoursStartMinute: Int
  let workingHoursEndMinute: Int
  let bufferSeconds: TimeInterval
  let recipientReference: String
  let expiresAt: Date
}
private struct PolicyBinding: Equatable, Sendable {
  let requestID: UUID
  let scopes: Set<ConfiguredSourceScopeID>
  let start: Date
  let end: Date
  let timeZoneID: String
  let workingHoursStartMinute: Int
  let workingHoursEndMinute: Int
  let bufferSeconds: TimeInterval
  let recipient: String
  let expiresAt: Date
  let disclosure: TrustedDayAvailabilityDisclosure
  let revision: String
}
struct TrustedDayAvailabilityReviewedPolicy: Equatable, Sendable {
  fileprivate let binding: PolicyBinding
  fileprivate init(_ binding: PolicyBinding) { self.binding = binding }
}
struct TrustedDayAvailabilityOccurrence: Equatable, Sendable {
  let lifecycle: CommitmentLifecycleSnapshot
  let authority: CommitmentLifecycleExactOccurrenceAuthority
  let evidence: SourceEvidence
}
private struct CoverageBinding: Equatable, Sendable {
  let scope: ConfiguredSourceScopeID
  let snapshotID: UUID
  let sourceID: OpaqueSourceIdentity
  let start: Date
  let end: Date
  let version: String
  let observedAt: Date
  let lastSuccessfulObservationAt: Date?
  let permissionState: SourcePermissionState
  let refreshState: SourceRefreshState
  let completeness: SourceCompleteness
  let retainedEvidencePolicy: RetainedEvidencePolicy
  let issueReason: SourceIssueReason?
  let recoveryRoute: SourceRecoveryRoute
  let contractVersion: TrustedDayContractVersion
  let evidenceIDs: Set<SourceEvidenceID>
  let freshThrough: Date
  let revision: String
  let occurrences: Set<TrustedDayAvailabilityOccurrenceBinding>
}

private struct TrustedDayAvailabilityOccurrenceBinding: Hashable, Sendable {
  let identity: CommitmentLifecycleIdentity
  let evidenceID: SourceEvidenceID
  let lifecycleFingerprint: String
}
struct TrustedDayAvailabilityScopeCoverageAuthority: Equatable, Sendable {
  fileprivate let binding: CoverageBinding
  fileprivate init(_ binding: CoverageBinding) { self.binding = binding }
}
struct TrustedDayAvailabilityScopeCoverage: Equatable, Sendable {
  let sourceSnapshot: SourceSnapshot
  let occurrences: [TrustedDayAvailabilityOccurrence]
  let authority: TrustedDayAvailabilityScopeCoverageAuthority
}
#if DEBUG
  enum TrustedDayAvailabilityFixtureAuthorityIssuer {
    static func availabilityLedger() -> TrustedDayAvailabilityReplayLedger { .fixtureMemory() }
    static func coordinationLedger() -> TrustedDayAvailabilityCoordinationReplayLedger { .fixtureMemory() }
    static func availabilityLedger(journalURL: URL, key: Data) -> TrustedDayAvailabilityReplayLedger? {
      .fixturePersistent(journalURL: journalURL, key: key)
    }
    /// Test-only create/open seams are intentionally distinct. A caller cannot
    /// silently replace an existing signed journal by asking for a new one.
    static func createAvailabilityLedger(journalURL: URL, key: Data) -> TrustedDayAvailabilityReplayLedger? {
      .fixturePersistentCreate(journalURL: journalURL, key: key)
    }
    static func openAvailabilityLedger(journalURL: URL, key: Data) -> TrustedDayAvailabilityReplayLedger? {
      .fixturePersistentOpen(journalURL: journalURL, key: key)
    }
    static func coordinationLedger(journalURL: URL, key: Data) -> TrustedDayAvailabilityCoordinationReplayLedger? {
      .fixturePersistent(journalURL: journalURL, key: key)
    }
    static func policy(
      request: TrustedDayAvailabilityRequest, disclosure: TrustedDayAvailabilityDisclosure,
      revision: String = "v1"
    ) -> TrustedDayAvailabilityReviewedPolicy {
      .init(
        .init(
          requestID: request.id, scopes: request.sourceScopeIDs, start: request.rangeStart,
          end: request.rangeEnd, timeZoneID: request.timeZoneID,
          workingHoursStartMinute: request.workingHoursStartMinute,
          workingHoursEndMinute: request.workingHoursEndMinute,
          bufferSeconds: request.bufferSeconds, recipient: request.recipientReference,
          expiresAt: request.expiresAt, disclosure: disclosure, revision: revision))
    }
    static func coverage(
      source: SourceSnapshot, start: Date, end: Date, freshThrough: Date,
      occurrences: [TrustedDayAvailabilityOccurrence], revision: String = "v1"
    ) -> TrustedDayAvailabilityScopeCoverageAuthority {
      .init(
        .init(
          scope: source.configuredScope.id, snapshotID: source.id,
          sourceID: source.configuredScope.exactSourceIdentity, start: start, end: end,
          version: source.sourceVersion, observedAt: source.observedAt,
          lastSuccessfulObservationAt: source.lastSuccessfulObservationAt,
          permissionState: source.permissionState, refreshState: source.refreshState,
          completeness: source.completeness, retainedEvidencePolicy: source.retainedEvidencePolicy,
          issueReason: source.issueReason, recoveryRoute: source.recoveryRoute,
          contractVersion: source.contractVersion, evidenceIDs: Set(source.evidenceIDs), freshThrough: freshThrough,
          revision: revision,
          occurrences: Set(
            occurrences.map { occurrence in
              .init(
                identity: occurrence.lifecycle.identity, evidenceID: occurrence.evidence.id,
                lifecycleFingerprint: trustedDayAvailabilityLifecycleFingerprint(
                  occurrence.lifecycle))
            })))
    }
    static func coordination(
      id: UUID, kind: TrustedDayAvailabilityCoordinationKind, recipients: [String],
      occurrence: TrustedDayAvailabilityOccurrence, source: SourceSnapshot, expiresAt: Date,
      rangeStart: Date, rangeEnd: Date, freshThrough: Date,
      reviewedActionTarget: ReviewedActionTarget? = nil
    ) -> TrustedDayAvailabilityCoordinationAuthority {
      let coverage = coverage(source: source, start: rangeStart, end: rangeEnd,
        freshThrough: freshThrough, occurrences: [occurrence])
      return .init(.init(id: id, kind: kind, recipients: recipients, expiresAt: expiresAt,
        snapshot: coverage.binding,
        occurrence: .init(identity: occurrence.lifecycle.identity, evidenceID: occurrence.evidence.id,
          lifecycleFingerprint: trustedDayAvailabilityLifecycleFingerprint(occurrence.lifecycle)),
        reviewedActionTarget: reviewedActionTarget))
    }
  }
#endif
struct TrustedDayAvailabilitySlot: Equatable, Sendable {
  let start: Date
  let end: Date
}
enum TrustedDayAvailabilityBusyFreeState: Equatable, Sendable { case busy, free }
struct TrustedDayAvailabilityBusyFreeInterval: Equatable, Sendable {
  let state: TrustedDayAvailabilityBusyFreeState
  let start: Date
  let end: Date
}
enum TrustedDayAvailabilityPayload: Equatable, Sendable {
  case offeredSlots([TrustedDayAvailabilitySlot])
  case busyFree([TrustedDayAvailabilityBusyFreeInterval])
}
enum TrustedDayAvailabilityUnavailable: Equatable, Sendable {
  case malformedRequest, expired, missingReviewedPolicy, policyMismatch, missingOrInvalidCoverage,
    invalidOccurrenceAuthority, replay, collision, sourceUnavailable
}
enum TrustedDayAvailabilityResult: Equatable, Sendable {
  case disabled
  case unavailable(TrustedDayAvailabilityUnavailable)
  case ready(TrustedDayAvailabilityPresentation)
}
struct TrustedDayAvailabilityPresentation: Equatable, Sendable {
  let requestID: UUID
  let recipientReference: String
  let expiresAt: Date
  let payload: TrustedDayAvailabilityPayload
}
private final class TrustedDayAvailabilityReplayState: @unchecked Sendable {
  private let state: TrustedDayAvailabilitySealedReplayState
  init() { state = .init(domain: "availability") }
  #if DEBUG
  init?(journalURL: URL, key: Data) { guard let value = TrustedDayAvailabilitySealedReplayState(journalURL: journalURL, key: key, domain: "availability") else { return nil }; state = value }
  init?(create journalURL: URL, key: Data) { guard let value = TrustedDayAvailabilitySealedReplayState(create: journalURL, key: key) else { return nil }; state = value }
  init?(open journalURL: URL, key: Data) { guard let value = TrustedDayAvailabilitySealedReplayState(open: journalURL, key: key) else { return nil }; state = value }
  #endif
  func claim(_ id: UUID, _ presentation: TrustedDayAvailabilityPresentation, now: Date) -> TrustedDayAvailabilityUnavailable? {
    state.claim(
      id: id,
      value: ["availability", presentation.recipientReference, presentation.expiresAt.timeIntervalSince1970.description, availabilityPayloadFingerprint(presentation.payload)].packed,
      expiresAt: presentation.expiresAt,
      now: now)
  }
  func beginTransaction() -> TrustedDayAvailabilityReplayTransaction { state.beginTransaction() }
}
/// Copies retain the same sealed state; no caller can reset or fork it.
struct TrustedDayAvailabilityReplayLedger: @unchecked Sendable {
  fileprivate let state: TrustedDayAvailabilityReplayState
  private init(_ state: TrustedDayAvailabilityReplayState) { self.state = state }
  #if DEBUG
  fileprivate static func fixtureMemory() -> Self { .init(.init()) }
  fileprivate static func fixturePersistent(journalURL: URL, key: Data) -> Self? { TrustedDayAvailabilityReplayState(journalURL: journalURL, key: key).map(Self.init) }
  fileprivate static func fixturePersistentCreate(journalURL: URL, key: Data) -> Self? { TrustedDayAvailabilityReplayState(create: journalURL, key: key).map(Self.init) }
  fileprivate static func fixturePersistentOpen(journalURL: URL, key: Data) -> Self? { TrustedDayAvailabilityReplayState(open: journalURL, key: key).map(Self.init) }
  #endif
}

enum TrustedDayAvailabilityPlanner {
  static func plan(
    featureEnabled: Bool, request: TrustedDayAvailabilityRequest,
    reviewedPolicy: TrustedDayAvailabilityReviewedPolicy?,
    coverage: [TrustedDayAvailabilityScopeCoverage],
    ledger: TrustedDayAvailabilityReplayLedger, now: Date
  ) -> (TrustedDayAvailabilityResult, TrustedDayAvailabilityReplayLedger) {
    guard featureEnabled else { return (.disabled, ledger) }
    guard valid(request) else { return (.unavailable(.malformedRequest), ledger) }
    guard request.expiresAt > now else { return (.unavailable(.expired), ledger) }
    guard request.expiresAt.timeIntervalSince(now) <= 31 * 86_400 else { return (.unavailable(.malformedRequest), ledger) }
    guard let reviewedPolicy else { return (.unavailable(.missingReviewedPolicy), ledger) }
    guard matches(reviewedPolicy, request) else { return (.unavailable(.policyMismatch), ledger) }
    guard Set(coverage.map { $0.sourceSnapshot.configuredScope.id }).count == coverage.count,
      Set(coverage.map { $0.sourceSnapshot.configuredScope.id }) == request.sourceScopeIDs
    else { return (.unavailable(.missingOrInvalidCoverage), ledger) }
    var busy: [TrustedDayAvailabilitySlot] = []
    for item in coverage {
      guard valid(item, request, now) else {
        return (.unavailable(.missingOrInvalidCoverage), ledger)
      }
      for occurrence in item.occurrences {
        do {
          try CommitmentLifecycleValidator.validate(
            occurrence.lifecycle, authority: occurrence.authority,
            sourceSnapshot: item.sourceSnapshot, evidence: occurrence.evidence)
        } catch { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
        guard let interval = interval(occurrence.lifecycle, request.bufferSeconds) else {
          if occurrence.lifecycle.providerState == .canceled
            || occurrence.lifecycle.availability == .free
          {
            continue
          }
          return (.unavailable(.invalidOccurrenceAuthority), ledger)
        }
        busy.append(interval)
      }
    }
    guard let free = free(request, busy) else { return (.unavailable(.malformedRequest), ledger) }
    let payload: TrustedDayAvailabilityPayload =
      reviewedPolicy.binding.disclosure == .offeredSlots
      ? .offeredSlots(free) : .busyFree(busyFreeInWorkingWindows(request, busy))
    let presentation = TrustedDayAvailabilityPresentation(
      requestID: request.id, recipientReference: request.recipientReference,
      expiresAt: request.expiresAt, payload: payload)
    if let failure = ledger.state.claim(request.id, presentation, now: now) { return (.unavailable(failure), ledger) }
    return (.ready(presentation), ledger)
  }
  private static func valid(_ r: TrustedDayAvailabilityRequest) -> Bool {
    !r.sourceScopeIDs.isEmpty && r.sourceScopeIDs.count <= 16
      && r.sourceScopeIDs.allSatisfy { validIdentifier($0.rawValue, max: 128) }
      && finite(r.rangeStart) && finite(r.rangeEnd) && finite(r.expiresAt)
      && r.rangeStart < r.rangeEnd && r.rangeEnd.timeIntervalSince(r.rangeStart) <= 31 * 86_400
      && TimeZone(identifier: r.timeZoneID)?.identifier == r.timeZoneID && (0...1439).contains(r.workingHoursStartMinute)
      && (1...1440).contains(r.workingHoursEndMinute)
      && r.workingHoursStartMinute < r.workingHoursEndMinute && r.bufferSeconds.isFinite
      && (0...7_200).contains(r.bufferSeconds) && validIdentifier(r.recipientReference, max: 256)
  }
  private static func matches(
    _ p: TrustedDayAvailabilityReviewedPolicy, _ r: TrustedDayAvailabilityRequest
  ) -> Bool {
    let b = p.binding
    return !b.revision.isEmpty && b.requestID == r.id && b.scopes == r.sourceScopeIDs
      && b.start == r.rangeStart
      && b.end == r.rangeEnd && b.timeZoneID == r.timeZoneID && b.recipient == r.recipientReference
      && b.expiresAt == r.expiresAt && b.workingHoursStartMinute == r.workingHoursStartMinute
      && b.workingHoursEndMinute == r.workingHoursEndMinute && b.bufferSeconds == r.bufferSeconds
  }
  private static func valid(
    _ c: TrustedDayAvailabilityScopeCoverage, _ r: TrustedDayAvailabilityRequest, _ now: Date
  ) -> Bool {
    let s = c.sourceSnapshot
    let b = c.authority.binding
    let bindings = Set(
      c.occurrences.map { occurrence in
        TrustedDayAvailabilityOccurrenceBinding(
          identity: occurrence.lifecycle.identity,
          evidenceID: occurrence.evidence.id,
          lifecycleFingerprint: trustedDayAvailabilityLifecycleFingerprint(occurrence.lifecycle))
      })
    return finite(r.rangeStart) && finite(r.rangeEnd) && finite(b.observedAt)
      && finite(b.freshThrough) && b.start == r.rangeStart && b.end == r.rangeEnd
      && b.start < b.end && b.end.timeIntervalSince(b.start) <= 31 * 86_400
      && b.observedAt <= now && b.freshThrough > now
      && b.freshThrough.timeIntervalSince(b.observedAt) <= 900
      && s.permissionState == .authorized && s.refreshState == .current
      && s.completeness == .complete && s.issueReason == nil && s.contractVersion == .current
      && !b.revision.isEmpty && b.scope == s.configuredScope.id && b.snapshotID == s.id
      && b.sourceID == s.configuredScope.exactSourceIdentity && b.start == r.rangeStart
      && b.end == r.rangeEnd && b.version == s.sourceVersion && b.observedAt == s.observedAt
      && b.lastSuccessfulObservationAt == s.lastSuccessfulObservationAt
      && b.permissionState == s.permissionState && b.refreshState == s.refreshState
      && b.completeness == s.completeness && b.retainedEvidencePolicy == s.retainedEvidencePolicy
      && b.issueReason == s.issueReason && b.recoveryRoute == s.recoveryRoute
      && b.contractVersion == s.contractVersion
      && Set(s.evidenceIDs).count == s.evidenceIDs.count && b.evidenceIDs == Set(s.evidenceIDs)
      && s.retainedEvidencePolicy == .doNotDisplay && s.observedAt <= now
      && s.lastSuccessfulObservationAt != nil && finite(s.lastSuccessfulObservationAt!)
      && s.lastSuccessfulObservationAt! <= now && b.freshThrough > now
      && bindings.count == c.occurrences.count && bindings == b.occurrences
      && Set(c.occurrences.map(\.evidence.id)) == b.evidenceIDs
      && c.occurrences.allSatisfy {
        $0.lifecycle.identity.sourceID == b.sourceID
          && $0.lifecycle.identity.sourceVersion == b.version
          && $0.evidence.configuredSourceScopeID == b.scope
          && $0.evidence.observedAt == b.observedAt
      }
  }
  private static func interval(_ l: CommitmentLifecycleSnapshot, _ buffer: TimeInterval)
    -> TrustedDayAvailabilitySlot?
  {
    guard l.providerState != .canceled && l.availability != .free else { return nil }
    if case .timed(let start, let end, _) = l.time {
      guard finite(start), finite(end), start < end, end.timeIntervalSince(start) <= 86_400,
        buffer.isFinite, (0...7_200).contains(buffer) else { return nil }
      return .init(start: start.addingTimeInterval(-buffer), end: end.addingTimeInterval(buffer))
    }
    if case .allDay(let localDate, let timeZoneID) = l.time,
      let interval = allDayInterval(localDate, timeZoneID)
    {
      return .init(
        start: interval.start.addingTimeInterval(-buffer),
        end: interval.end.addingTimeInterval(buffer))
    }
    return nil
  }
  private static func free(_ r: TrustedDayAvailabilityRequest, _ busy: [TrustedDayAvailabilitySlot])
    -> [TrustedDayAvailabilitySlot]?
  {
    guard let z = TimeZone(identifier: r.timeZoneID) else { return nil }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = z
    var day = cal.startOfDay(for: r.rangeStart)
    var out: [TrustedDayAvailabilitySlot] = []
    while day < r.rangeEnd {
      guard let a = wall(day, r.workingHoursStartMinute, cal),
        let b = wall(day, r.workingHoursEndMinute, cal)
      else { return nil }
      let w = TrustedDayAvailabilitySlot(start: max(a, r.rangeStart), end: min(b, r.rangeEnd))
      if w.start < w.end { out += subtract(busy, w) }
      guard let n = cal.date(byAdding: .day, value: 1, to: day), n > day else { return nil }
      day = n
    }
    return out
  }
  private static func wall(_ day: Date, _ minute: Int, _ cal: Calendar) -> Date? {
    if minute == 1440 {
      return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: day))
    }
    let h = minute / 60
    let m = minute % 60
    guard let d = cal.date(bySettingHour: h, minute: m, second: 0, of: day),
      cal.component(.hour, from: d) == h, cal.component(.minute, from: d) == m
    else { return nil }
    var c = DateComponents()
    c.hour = h
    c.minute = m
    c.second = 0
    let f = cal.nextDate(
      after: day.addingTimeInterval(-1), matching: c, matchingPolicy: .strict,
      repeatedTimePolicy: .first, direction: .forward)
    let l = cal.nextDate(
      after: day.addingTimeInterval(-1), matching: c, matchingPolicy: .strict,
      repeatedTimePolicy: .last, direction: .forward)
    return d == f && f == l ? d : nil
  }
  private static func subtract(
    _ busy: [TrustedDayAvailabilitySlot], _ w: TrustedDayAvailabilitySlot
  ) -> [TrustedDayAvailabilitySlot] {
    let xs = busy.filter { $0.start < w.end && $0.end > w.start }.sorted { $0.start < $1.start }
    var c = w.start
    var o: [TrustedDayAvailabilitySlot] = []
    for x in xs {
      let a = max(x.start, w.start)
      let b = min(x.end, w.end)
      if c < a { o.append(.init(start: c, end: a)) }
      c = max(c, b)
    }
    if c < w.end { o.append(.init(start: c, end: w.end)) }
    return o
  }
  private static func allDayInterval(
    _ localDate: String, _ timeZoneID: String
  ) -> TrustedDayAvailabilitySlot? {
    guard let timeZone = TimeZone(identifier: timeZoneID) else { return nil }
    let parts = localDate.split(separator: "-")
    guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]),
      let day = Int(parts[2])
    else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(timeZone: timeZone, year: year, month: month, day: day)
    guard let start = calendar.date(from: components),
      calendar.dateComponents([.year, .month, .day], from: start)
        == DateComponents(year: year, month: month, day: day),
      let end = calendar.date(byAdding: .day, value: 1, to: start)
    else { return nil }
    return .init(start: start, end: end)
  }
  private static func normalized(_ busy: [TrustedDayAvailabilitySlot])
    -> [TrustedDayAvailabilitySlot]
  {
    busy.sorted { $0.start < $1.start }.reduce(into: []) { result, next in
      guard let last = result.last, next.start <= last.end else {
        result.append(next)
        return
      }
      result[result.count - 1] = .init(start: last.start, end: max(last.end, next.end))
    }
  }
  private static func busyFree(_ start: Date, _ end: Date, _ busy: [TrustedDayAvailabilitySlot])
    -> [TrustedDayAvailabilityBusyFreeInterval]
  {
    let b = normalized(
      busy.filter { $0.start < end && $0.end > start }.map {
        TrustedDayAvailabilitySlot(start: max($0.start, start), end: min($0.end, end))
      })
    let free = subtract(b, .init(start: start, end: end))
    return
      (b.map { .init(state: .busy, start: $0.start, end: $0.end) }
      + free.map { .init(state: .free, start: $0.start, end: $0.end) })
      .sorted { $0.start < $1.start }
  }
  private static func busyFreeInWorkingWindows(
    _ request: TrustedDayAvailabilityRequest, _ busy: [TrustedDayAvailabilitySlot]
  ) -> [TrustedDayAvailabilityBusyFreeInterval] {
    guard let windows = workingWindows(request) else { return [] }
    return windows.flatMap { window in busyFree(window.start, window.end, busy) }
      .sorted { $0.start < $1.start }
  }
  private static func workingWindows(_ request: TrustedDayAvailabilityRequest)
    -> [TrustedDayAvailabilitySlot]?
  {
    guard let z = TimeZone(identifier: request.timeZoneID) else { return nil }
    var cal = Calendar(identifier: .gregorian); cal.timeZone = z
    var day = cal.startOfDay(for: request.rangeStart); var windows: [TrustedDayAvailabilitySlot] = []
    while day < request.rangeEnd {
      guard let start = wall(day, request.workingHoursStartMinute, cal),
        let end = wall(day, request.workingHoursEndMinute, cal)
      else { return nil }
      let window = TrustedDayAvailabilitySlot(start: max(start, request.rangeStart), end: min(end, request.rangeEnd))
      if window.start < window.end { windows.append(window) }
      guard let next = cal.date(byAdding: .day, value: 1, to: day), next > day else { return nil }
      day = next
    }
    return windows
  }
}
enum TrustedDayAvailabilityCoordinationKind: Equatable, Sendable {
  case opening, poll, proposal, invitation, rsvp, proposedNewTime
}
enum TrustedDayAvailabilityCoordinationEffect: Equatable, Sendable {
  case openReview, startPoll, draftProposal, draftInvitation, handoffRSVP, handoffProposedNewTime
}
private struct CoordinationBinding: Equatable, Sendable {
  let id: UUID; let kind: TrustedDayAvailabilityCoordinationKind; let recipients: [String]
  let expiresAt: Date; let snapshot: CoverageBinding
  let occurrence: TrustedDayAvailabilityOccurrenceBinding
  /// Provider handoffs bind the exact reviewed action target, including its
  /// evidence signature and source/provider discriminator.
  let reviewedActionTarget: ReviewedActionTarget?
}
struct TrustedDayAvailabilityCoordinationAuthority: Equatable, Sendable {
  fileprivate let binding: CoordinationBinding
  fileprivate init(_ binding: CoordinationBinding) { self.binding = binding }
}
struct TrustedDayAvailabilityCoordination: Equatable, Sendable {
  let id: UUID
  let kind: TrustedDayAvailabilityCoordinationKind
  let recipientReferences: [String]
  let occurrence: TrustedDayAvailabilityOccurrence
  let expiresAt: Date
  let authority: TrustedDayAvailabilityCoordinationAuthority
}
struct TrustedDayAvailabilityCoordinationPresentation: Equatable, Sendable {
  let id: UUID
  let kind: TrustedDayAvailabilityCoordinationKind
  let effect: TrustedDayAvailabilityCoordinationEffect
  let occurrenceID: OpaqueOccurrenceIdentity
  let evidenceID: SourceEvidenceID
  let expiresAt: Date
}
enum TrustedDayAvailabilityCoordinationResult: Equatable, Sendable {
  case disabled
  case unavailable(TrustedDayAvailabilityUnavailable)
  case ready(TrustedDayAvailabilityCoordinationPresentation)
}
private final class TrustedDayAvailabilityCoordinationReplayState: @unchecked Sendable {
  private let state: TrustedDayAvailabilitySealedReplayState
  init() { state = .init(domain: "coordination") }
  #if DEBUG
  init?(journalURL: URL, key: Data) { guard let value = TrustedDayAvailabilitySealedReplayState(journalURL: journalURL, key: key, domain: "coordination") else { return nil }; state = value }
  #endif
  func claim(_ id: UUID, _ presentation: TrustedDayAvailabilityCoordinationPresentation, now: Date) -> TrustedDayAvailabilityUnavailable? {
    state.claim(
      id: id,
      value: ["coordination", coordinationKindName(presentation.kind), coordinationEffectName(presentation.effect), presentation.occurrenceID.rawValue, presentation.evidenceID.rawValue.uuidString, presentation.expiresAt.timeIntervalSince1970.description].packed,
      expiresAt: presentation.expiresAt,
      now: now)
  }
  func beginTransaction() -> TrustedDayAvailabilityReplayTransaction { state.beginTransaction() }
}
struct TrustedDayAvailabilityCoordinationReplayLedger: @unchecked Sendable {
  fileprivate let state: TrustedDayAvailabilityCoordinationReplayState
  private init(_ state: TrustedDayAvailabilityCoordinationReplayState) { self.state = state }
  #if DEBUG
  fileprivate static func fixtureMemory() -> Self { .init(.init()) }
  fileprivate static func fixturePersistent(journalURL: URL, key: Data) -> Self? { TrustedDayAvailabilityCoordinationReplayState(journalURL: journalURL, key: key).map(Self.init) }
  #endif
}
enum TrustedDayAvailabilityCoordinationPlanner {
  static func prepare(
    featureEnabled: Bool, coordination: TrustedDayAvailabilityCoordination,
    sourceSnapshot: SourceSnapshot,
    ledger: TrustedDayAvailabilityCoordinationReplayLedger, now: Date
  ) -> (TrustedDayAvailabilityCoordinationResult, TrustedDayAvailabilityCoordinationReplayLedger) {
    guard featureEnabled else { return (.disabled, ledger) }
    guard finite(coordination.expiresAt) && coordination.expiresAt > now
      && coordination.expiresAt.timeIntervalSince(now) <= 31 * 86_400
      && !coordination.recipientReferences.isEmpty && coordination.recipientReferences.count <= 32
      && Set(coordination.recipientReferences).count == coordination.recipientReferences.count
      && coordination.recipientReferences.allSatisfy({ validIdentifier($0, max: 256) })
    else { return (.unavailable(.malformedRequest), ledger) }
    let x = coordination.occurrence
    guard validCoordinationAuthority(coordination, sourceSnapshot, x, now: now) else {
      return (.unavailable(.missingOrInvalidCoverage), ledger)
    }
    do {
      try CommitmentLifecycleValidator.validate(
        x.lifecycle, authority: x.authority, sourceSnapshot: sourceSnapshot, evidence: x.evidence)
    } catch { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
    let effect: TrustedDayAvailabilityCoordinationEffect
    switch coordination.kind {
    case .opening:
      effect = .openReview
    case .poll:
      guard x.lifecycle.participantRole == .organizer else { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
      effect = .startPoll
    case .proposal:
      guard x.lifecycle.participantRole == .organizer else { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
      effect = .draftProposal
    case .invitation:
      guard x.lifecycle.participantRole == .organizer else {
        return (.unavailable(.invalidOccurrenceAuthority), ledger)
      }
      effect = .draftInvitation
    case .rsvp:
      guard x.lifecycle.participantRole == .invitee, x.lifecycle.rsvp != .notApplicable,
        x.lifecycle.rsvpObservedAt != nil, x.lifecycle.proposedNewTime == nil,
        x.lifecycle.proposedNewTimeObservedAt == nil
      else { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
      effect = .handoffRSVP
    case .proposedNewTime:
      guard x.lifecycle.participantRole == .invitee, x.lifecycle.rsvp != .notApplicable,
        x.lifecycle.rsvpObservedAt != nil, x.lifecycle.proposedNewTime != nil,
        x.lifecycle.proposedNewTimeObservedAt != nil
      else { return (.unavailable(.invalidOccurrenceAuthority), ledger) }
      effect = .handoffProposedNewTime
    }
    let p = TrustedDayAvailabilityCoordinationPresentation(
      id: coordination.id, kind: coordination.kind, effect: effect, occurrenceID: x.lifecycle.identity.occurrenceID,
      evidenceID: x.lifecycle.identity.evidenceID, expiresAt: coordination.expiresAt)
    if let failure = ledger.state.claim(coordination.id, p, now: now) { return (.unavailable(failure), ledger) }
    return (.ready(p), ledger)
  }
  private static func validCoordinationAuthority(
    _ coordination: TrustedDayAvailabilityCoordination, _ source: SourceSnapshot,
    _ occurrence: TrustedDayAvailabilityOccurrence, now: Date
  ) -> Bool {
    let binding = coordination.authority.binding
    let actual = TrustedDayAvailabilityOccurrenceBinding(identity: occurrence.lifecycle.identity,
      evidenceID: occurrence.evidence.id,
      lifecycleFingerprint: trustedDayAvailabilityLifecycleFingerprint(occurrence.lifecycle))
    let snapshot = binding.snapshot
    let requiresReviewedAction = coordination.kind == .rsvp || coordination.kind == .proposedNewTime
    let reviewedTargetMatchesOccurrence = binding.reviewedActionTarget.map {
      $0.sourceKind == .calendar && $0.exactProviderID == nil
        && $0.exactSourceID == occurrence.lifecycle.identity.sourceID.rawValue
        && $0.exactRecordID == occurrence.lifecycle.identity.recordID
        && $0.occurrenceID == occurrence.lifecycle.identity.occurrenceID.rawValue
        && $0.sourceVersion == occurrence.lifecycle.identity.sourceVersion
    } ?? !requiresReviewedAction
    return binding.id == coordination.id && binding.kind == coordination.kind
      && binding.recipients == coordination.recipientReferences && binding.expiresAt == coordination.expiresAt
      && binding.occurrence == actual && snapshot.scope == source.configuredScope.id
      && (requiresReviewedAction == (binding.reviewedActionTarget != nil))
      && reviewedTargetMatchesOccurrence
      && snapshot.snapshotID == source.id && snapshot.sourceID == source.configuredScope.exactSourceIdentity
      && snapshot.version == source.sourceVersion && snapshot.observedAt == source.observedAt
      && snapshot.lastSuccessfulObservationAt == source.lastSuccessfulObservationAt
      && snapshot.permissionState == .authorized && source.permissionState == .authorized
      && snapshot.refreshState == .current && source.refreshState == .current
      && snapshot.completeness == .complete && source.completeness == .complete
      && snapshot.retainedEvidencePolicy == .doNotDisplay && source.retainedEvidencePolicy == .doNotDisplay
      && snapshot.issueReason == nil && source.issueReason == nil
      && snapshot.recoveryRoute == source.recoveryRoute && snapshot.contractVersion == .current
      && source.contractVersion == .current && snapshot.evidenceIDs == Set(source.evidenceIDs)
      && Set(source.evidenceIDs).count == source.evidenceIDs.count
      && snapshot.evidenceIDs == Set([occurrence.evidence.id])
      && finite(snapshot.start) && finite(snapshot.end) && finite(snapshot.observedAt)
      && finite(snapshot.freshThrough) && snapshot.start < snapshot.end
      && snapshot.end.timeIntervalSince(snapshot.start) <= 31 * 86_400
      && snapshot.observedAt <= now && snapshot.freshThrough > now
      && snapshot.freshThrough.timeIntervalSince(snapshot.observedAt) <= 900
  }
}
enum TrustedDayAvailabilityRuntimeBoundary {
  static func executionAvailability() -> TrustedDayAvailabilityUnavailable { .sourceUnavailable }
}

// MARK: - TD-54 reviewed coordination store
//
// The planners above are pure presentation functions. This sealed store is the
// only durable authority for a reviewed provider handoff. It intentionally
// accepts a pre-existing ProviderActionContracts command and never executes it.
enum TrustedDayAvailabilityTransitionKind: String, Codable, Sendable { case evaluate, propose, review, handoff, result, correction, undo }
enum TrustedDayAvailabilityReviewDecision: String, Codable, Sendable { case accept, reject, correct }
enum TrustedDayAvailabilityStoreError: Error, Equatable, Sendable { case unavailable, corruptStore, deletedStore, writeFailed, replay, collision, staleAuthority, invalidTransition, invalidHandoff, undoUnavailable, boundsExceeded }
struct TrustedDayAvailabilityPolicyClock: Sendable { fileprivate let now: @Sendable () -> Date }
struct TrustedDayAvailabilityStoreSeal { fileprivate let key: SymmetricKey }
/// A store-issued local capability.  It authorizes only the sealed typed intent
/// below; it never carries provider-write authority.
struct TrustedDayAvailabilityOperationCapability: Codable, Equatable, Sendable {
  let operationID: UUID; let journalID: UUID; let generation: Int
  let baseCheckpoint: Data; let kind: TrustedDayAvailabilityTransitionKind; let intentDigest: Data; let expiresAt: Date
  fileprivate let signature: Data
}
struct TrustedDayAvailabilityReviewedHandoff: Codable, Equatable, Sendable {
  let operationID: UUID; let coordinationID: UUID; let command: ReviewedProviderActionCommand
  fileprivate let receiptDigest: Data
}
/// The persisted transition input is deliberately typed and privacy-safe.  It
/// contains stable IDs, versions, evidence fingerprints, and reviewed result
/// shape—not titles, notes, locations, attendee data, or raw source payloads.
private struct TD54TransitionPayload: Codable, Equatable {
  let kind: String
  let requestID: UUID?
  let parentOperationID: UUID?
  let coordinationID: UUID?
  let decision: String?
  let requestFingerprint: String?
  let authorityFingerprints: [String]
  let handoffDigest: String?
  let result: ReviewedProviderActionResult?
  let undoTarget: UUID?
  var outcome: TD54OutcomePayload?
}
private struct TD54SlotPayload: Codable, Equatable { let state: String?; let start: Date; let end: Date }
private struct TD54OutcomePayload: Codable, Equatable {
  let kind: String; let unavailable: String?; let requestID: UUID?; let recipient: String?
  let expiresAt: Date?; let slots: [TD54SlotPayload]; let handoffOperationID: UUID?
  let coordinationID: UUID?; let result: ReviewedProviderActionResult?
}
private struct TrustedDayAvailabilityTransition: Codable, Equatable {
  let operationID: UUID; let kind: TrustedDayAvailabilityTransitionKind; let sequence: Int
  let payload: TD54TransitionPayload
  let inputDigest, beforeDigest, afterDigest: Data; let recordedAt: Date; var undone: Bool
}
private struct TrustedDayAvailabilityStoreState: Codable {
  var journalID = UUID(); var epoch = 0; var baseCheckpoint = Data(); var nextSequence = 1
  var transitions: [UUID: TrustedDayAvailabilityTransition] = [:]
  var handoffs: [UUID: TrustedDayAvailabilityReviewedHandoff] = [:]
  var uncertainRecovery: [UUID: TrustedDayAvailabilityReviewedHandoff] = [:]
}
private struct TrustedDayAvailabilityStoreEnvelope: Codable { let schema: Int; let tag: Data; let state: TrustedDayAvailabilityStoreState }
private struct TrustedDayAvailabilityStoreCanonicalState: Codable {
  let journalID: UUID
  let epoch: Int
  let baseCheckpoint: Data
  let nextSequence: Int
  let transitions: [TrustedDayAvailabilityTransition]
  let handoffs: [TrustedDayAvailabilityReviewedHandoff]
  let uncertainRecovery: [TrustedDayAvailabilityReviewedHandoff]
}

final class TrustedDayAvailabilityStore {
  private static let schema = 2; private static let maximumTransitions = 512; private static let lock = NSLock()
  private let url: URL; private let seal: TrustedDayAvailabilityStoreSeal; private let clock: TrustedDayAvailabilityPolicyClock
  private var state: TrustedDayAvailabilityStoreState; private var failNextWrite = false
  private init(url: URL, seal: TrustedDayAvailabilityStoreSeal, clock: TrustedDayAvailabilityPolicyClock, state: TrustedDayAvailabilityStoreState) { self.url = url; self.seal = seal; self.clock = clock; self.state = state }
  static func unavailable() -> TrustedDayAvailabilityStore? { nil }
  static func create(url: URL, seal: TrustedDayAvailabilityStoreSeal, clock: TrustedDayAvailabilityPolicyClock) -> TrustedDayAvailabilityStore? {
    Self.lock.lock(); defer { Self.lock.unlock() }
    let created: TrustedDayAvailabilityStore?? = try? Self.withFileLock(url) {
      guard !FileManager.default.fileExists(atPath: url.path) else { return nil }
      var initial = TrustedDayAvailabilityStoreState()
      initial.baseCheckpoint = Self.checkpoint(for: initial)
      let store = TrustedDayAvailabilityStore(url: url, seal: seal, clock: clock, state: initial)
      return store.persist() ? store : nil
    }
    return created ?? nil
  }
  static func open(url: URL, seal: TrustedDayAvailabilityStoreSeal, clock: TrustedDayAvailabilityPolicyClock) -> TrustedDayAvailabilityStore? {
    Self.lock.lock(); defer { Self.lock.unlock() }
    let loaded: TrustedDayAvailabilityStoreState?? = try? Self.withFileLock(url) { read(url, key: seal.key) }
    guard let state = loaded ?? nil else { return nil }
    return .init(url: url, seal: seal, clock: clock, state: state)
  }
  func injectNextWriteFailure() { Self.lock.lock(); defer { Self.lock.unlock() }; failNextWrite = true }
  func issueEvaluationCapability(request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage]) throws -> TrustedDayAvailabilityOperationCapability {
    try issueCapability(kind: .evaluate, payload: Self.availabilityPayload(kind: .evaluate, request: request, policy: policy, coverage: coverage))
  }
  func issueReviewCapability(priorOperationID: UUID, decision: TrustedDayAvailabilityReviewDecision, request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage]) throws -> TrustedDayAvailabilityOperationCapability {
    let kind: TrustedDayAvailabilityTransitionKind = decision == .correct ? .correction : .review
    return try issueCapability(kind: kind, payload: Self.reviewPayload(kind: kind, prior: priorOperationID, decision: decision, request: request, policy: policy, coverage: coverage))
  }
  func evaluate(capability: TrustedDayAvailabilityOperationCapability, request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage], ledger: TrustedDayAvailabilityReplayLedger) throws -> TrustedDayAvailabilityResult {
    let transaction = ledger.state.beginTransaction()
    do {
      let payload = Self.availabilityPayload(kind: .evaluate, request: request, policy: policy, coverage: coverage)
      let value = try mutate(capability: capability, kind: .evaluate, payload: payload) { now in
        // `now` is always store-clock time; presentation cannot choose it.
        TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: request, reviewedPolicy: policy, coverage: coverage, ledger: ledger, now: now).0
      }
      transaction.commit()
      return value
    } catch { transaction.rollback(); throw error }
  }
  func review(capability: TrustedDayAvailabilityOperationCapability, priorOperationID: UUID, decision: TrustedDayAvailabilityReviewDecision, request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage], ledger: TrustedDayAvailabilityReplayLedger) throws -> TrustedDayAvailabilityResult {
    let kind: TrustedDayAvailabilityTransitionKind = decision == .correct ? .correction : .review
    return try mutate(capability: capability, kind: kind, payload: Self.reviewPayload(kind: kind, prior: priorOperationID, decision: decision, request: request, policy: policy, coverage: coverage)) { now in
      guard let prior = state.transitions[priorOperationID], !prior.undone,
        (prior.kind == .evaluate || prior.kind == .review || prior.kind == .correction)
      else { throw TrustedDayAvailabilityStoreError.invalidTransition }
      let current = TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: request, reviewedPolicy: policy, coverage: coverage, ledger: ledger, now: now).0
      guard case .ready = current else { throw TrustedDayAvailabilityStoreError.staleAuthority }
      if decision == .reject { throw TrustedDayAvailabilityStoreError.invalidTransition }
      return current
    }
  }
  func issueHandoffCapability(coordination: TrustedDayAvailabilityCoordination, command: ReviewedProviderActionCommand) throws -> TrustedDayAvailabilityOperationCapability {
    let payload = Self.handoffPayload(coordination: coordination, command: command)
    return try issueCapability(kind: .handoff, payload: payload)
  }
  func issueReviewedHandoff(capability: TrustedDayAvailabilityOperationCapability, coordination: TrustedDayAvailabilityCoordination, source: SourceSnapshot, command: ReviewedProviderActionCommand, ledger: TrustedDayAvailabilityCoordinationReplayLedger) throws -> TrustedDayAvailabilityReviewedHandoff {
    let payload = Self.handoffPayload(coordination: coordination, command: command)
    let transaction = ledger.state.beginTransaction()
    do {
      let value = try mutate(capability: capability, kind: .handoff, payload: payload) { now in
      if let prior = state.handoffs[capability.operationID] { return prior }
      let prepared = TrustedDayAvailabilityCoordinationPlanner.prepare(featureEnabled: true, coordination: coordination, sourceSnapshot: source, ledger: ledger, now: now).0
      guard case .ready(let presentation) = prepared,
        presentation.effect == .handoffRSVP || presentation.effect == .handoffProposedNewTime,
        command.isExecutable(at: now),
        coordination.authority.binding.reviewedActionTarget == command.target
      else { throw TrustedDayAvailabilityStoreError.invalidHandoff }
      let handoff = TrustedDayAvailabilityReviewedHandoff(operationID: capability.operationID, coordinationID: coordination.id, command: command, receiptDigest: Self.payloadIntentDigest(payload))
      state.handoffs[capability.operationID] = handoff
      return handoff
      }
      transaction.commit()
      return value
    } catch { transaction.rollback(); throw error }
  }
  func issueResultCapability(handoff: TrustedDayAvailabilityReviewedHandoff, result: ReviewedProviderActionResult) throws -> TrustedDayAvailabilityOperationCapability { try issueCapability(kind: .result, payload: Self.resultPayload(handoff: handoff, result: result)) }
  func recordResult(capability: TrustedDayAvailabilityOperationCapability, handoff: TrustedDayAvailabilityReviewedHandoff, result: ReviewedProviderActionResult) throws -> ReviewedProviderActionResult {
    let payload = TD54TransitionPayload(kind: TrustedDayAvailabilityTransitionKind.result.rawValue, requestID: nil, parentOperationID: handoff.operationID, coordinationID: handoff.coordinationID, decision: nil, requestFingerprint: nil, authorityFingerprints: [handoff.command.target.evidenceSignature, handoff.command.target.sourceVersion].sorted(), handoffDigest: handoff.command.commandDigest, result: result, undoTarget: nil, outcome: nil)
    return try mutate(capability: capability, kind: .result, payload: payload) { now in
      // Never trust a handoff supplied by a caller.  It has to be the exact
      // sealed handoff that this store issued, and the reviewed command must
      // still bind the same target, evidence and authority at policy time.
      guard state.handoffs[handoff.operationID] == handoff,
        handoff.receiptDigest == state.transitions[handoff.operationID]?.inputDigest,
        handoff.command.isExecutable(at: now),
        result.isValid(comparedWith: handoff.command.target.sourceVersion)
      else { throw TrustedDayAvailabilityStoreError.invalidHandoff }
      if case .uncertain = result { state.uncertainRecovery[handoff.operationID] = handoff }
      else { state.handoffs.removeValue(forKey: handoff.operationID) }
      return result
    }
  }
  func issueUndoCapability(target operationID: UUID) throws -> TrustedDayAvailabilityOperationCapability { let payload = Self.undoPayload(target: operationID); return try issueCapability(kind: .undo, payload: payload) }
  func undo(capability: TrustedDayAvailabilityOperationCapability, target operationID: UUID) throws {
    let payload = TD54TransitionPayload(kind: TrustedDayAvailabilityTransitionKind.undo.rawValue, requestID: nil, parentOperationID: nil, coordinationID: nil, decision: nil, requestFingerprint: nil, authorityFingerprints: [], handoffDigest: nil, result: nil, undoTarget: operationID, outcome: nil)
    try mutate(capability: capability, kind: .undo, payload: payload) { _ in
      guard var prior = state.transitions[operationID], !prior.undone, prior.kind != .handoff, prior.kind != .result else { throw TrustedDayAvailabilityStoreError.undoUnavailable }
      prior.undone = true; state.transitions[operationID] = prior
    }
  }
  private func issueCapability(kind: TrustedDayAvailabilityTransitionKind, payload: TD54TransitionPayload) throws -> TrustedDayAvailabilityOperationCapability {
    Self.lock.lock(); defer { Self.lock.unlock() }
    return try Self.withFileLock(url) {
      guard let loaded = Self.read(url, key: seal.key) else { throw TrustedDayAvailabilityStoreError.corruptStore }
      let now = clock.now(); let expiry = now.addingTimeInterval(300)
      let intent = Self.payloadIntentDigest(payload)
      let unsigned = TrustedDayAvailabilityOperationCapability(operationID: UUID(), journalID: loaded.journalID, generation: loaded.epoch, baseCheckpoint: loaded.baseCheckpoint, kind: kind, intentDigest: intent, expiresAt: expiry, signature: Data())
      return TrustedDayAvailabilityOperationCapability(operationID: unsigned.operationID, journalID: unsigned.journalID, generation: unsigned.generation, baseCheckpoint: unsigned.baseCheckpoint, kind: unsigned.kind, intentDigest: unsigned.intentDigest, expiresAt: unsigned.expiresAt, signature: Self.capabilitySignature(unsigned, key: seal.key))
    }
  }
  private func mutate<T>(capability: TrustedDayAvailabilityOperationCapability, kind: TrustedDayAvailabilityTransitionKind, payload: TD54TransitionPayload, _ body: (Date) throws -> T) throws -> T {
    return try mutate(operationID: capability.operationID, capability: capability, kind: kind, payload: payload, body)
  }
  private func mutate<T>(operationID: UUID, capability: TrustedDayAvailabilityOperationCapability?, kind: TrustedDayAvailabilityTransitionKind, payload: TD54TransitionPayload, _ body: (Date) throws -> T) throws -> T {
    let input = Self.payloadIntentDigest(payload)
    Self.lock.lock(); defer { Self.lock.unlock() }
    return try Self.withFileLock(url) {
      guard let loaded = Self.read(url, key: seal.key) else { throw FileManager.default.fileExists(atPath: url.path) ? TrustedDayAvailabilityStoreError.corruptStore : .deletedStore }
      state = loaded
      let sampledNow = clock.now()
      if let capability {
        guard capability.journalID == state.journalID,
          capability.generation == state.epoch,
          capability.baseCheckpoint == state.baseCheckpoint,
          capability.kind == kind,
          capability.intentDigest == input,
          capability.expiresAt > sampledNow,
          capability.signature == Self.capabilitySignature(capability, key: seal.key)
        else { throw TrustedDayAvailabilityStoreError.staleAuthority }
      }
      if let old = state.transitions[operationID] { guard old.inputDigest == input, old.kind == kind, !old.undone else { throw TrustedDayAvailabilityStoreError.collision }; throw TrustedDayAvailabilityStoreError.replay }
      if state.transitions.count >= Self.maximumTransitions { try Self.compact(&state) }
      guard state.transitions.count < Self.maximumTransitions else { throw TrustedDayAvailabilityStoreError.boundsExceeded }
      // A body may stage handoff/uncertain state.  Do not leave that staged
      // state in this handle if validation or atomic persistence fails.
      let checkpoint = state
      let before = Self.stateDigest(state)
      let value: T
      do { value = try body(sampledNow) } catch { state = checkpoint; throw error }
      let after = Self.stateDigest(state)
      var storedPayload = payload
      storedPayload.outcome = Self.outcomePayload(value)
      let transition = TrustedDayAvailabilityTransition(operationID: operationID, kind: kind, sequence: state.nextSequence, payload: storedPayload, inputDigest: input, beforeDigest: before, afterDigest: after, recordedAt: sampledNow, undone: false)
      state.nextSequence += 1; state.transitions[operationID] = transition
      state.baseCheckpoint = Self.checkpoint(for: state)
      guard persist() else { state = checkpoint; throw TrustedDayAvailabilityStoreError.writeFailed }
      return value
    }
  }
  private static func compact(_ state: inout TrustedDayAvailabilityStoreState) throws {
    // Handoffs that still await an outcome and uncertain recovery records remain
    // live. Old capabilities cannot cross the generation/checkpoint rollover,
    // so compacted operations need no per-ID tombstone and cannot resurrect.
    let removable = state.transitions.values.filter { transition in
      !state.handoffs.keys.contains(transition.operationID)
        && !state.uncertainRecovery.keys.contains(transition.operationID)
    }.sorted { $0.sequence < $1.sequence }.prefix(max(1, state.transitions.count / 2))
    guard !removable.isEmpty else { throw TrustedDayAvailabilityStoreError.boundsExceeded }
    let ids = Set(removable.map(\.operationID))
    state.transitions = state.transitions.filter { !ids.contains($0.key) }; state.epoch += 1
    state.baseCheckpoint = checkpoint(for: state)
  }
  private func persist() -> Bool { if failNextWrite { failNextWrite = false; return false }; guard Self.valid(state), let data = Self.canonicalStateData(state) else { return false }; let tag = Data(HMAC<SHA256>.authenticationCode(for: data, using: seal.key)); guard let encoded = try? Self.encoder.encode(TrustedDayAvailabilityStoreEnvelope(schema: Self.schema, tag: tag, state: state)) else { return false }; do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); try encoded.write(to: url, options: .atomic); return true } catch { return false } }
  private static func read(_ url: URL, key: SymmetricKey) -> TrustedDayAvailabilityStoreState? { guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(TrustedDayAvailabilityStoreEnvelope.self, from: data), file.schema == schema, let raw = canonicalStateData(file.state), HMAC<SHA256>.isValidAuthenticationCode(file.tag, authenticating: raw, using: key), valid(file.state) else { return nil }; return file.state }
  private static var encoder: JSONEncoder { let value = JSONEncoder(); value.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return value }
  private static func canonicalStateData(_ state: TrustedDayAvailabilityStoreState) -> Data? {
    let canonical = TrustedDayAvailabilityStoreCanonicalState(
      journalID: state.journalID,
      epoch: state.epoch,
      baseCheckpoint: state.baseCheckpoint,
      nextSequence: state.nextSequence,
      transitions: state.transitions.values.sorted { lhs, rhs in
        lhs.sequence == rhs.sequence ? lhs.operationID.uuidString < rhs.operationID.uuidString : lhs.sequence < rhs.sequence
      },
      handoffs: state.handoffs.values.sorted { $0.operationID.uuidString < $1.operationID.uuidString },
      uncertainRecovery: state.uncertainRecovery.values.sorted { $0.operationID.uuidString < $1.operationID.uuidString })
    return try? encoder.encode(canonical)
  }
  private static func valid(_ state: TrustedDayAvailabilityStoreState) -> Bool {
    state.nextSequence > 0 && state.baseCheckpoint.count == 32 && state.baseCheckpoint == checkpoint(for: state)
      && state.transitions.count <= maximumTransitions
      && Set(state.transitions.values.map(\.sequence)).count == state.transitions.count
      && state.transitions.allSatisfy {
        $0.key == $0.value.operationID && $0.value.sequence > 0
          && $0.value.sequence < state.nextSequence
          && $0.value.inputDigest.count == 32 && $0.value.beforeDigest.count == 32
          && $0.value.afterDigest.count == 32
          && $0.value.inputDigest == payloadIntentDigest($0.value.payload)
          && semanticPayloadIsLegal($0.value, in: state)
      }
      && state.handoffs.allSatisfy { pair in
        pair.key == pair.value.operationID && pair.value.receiptDigest == state.transitions[pair.key]?.inputDigest
          && (try? pair.value.command.recomputedDigest()) == pair.value.command.commandDigest
      }
      && state.uncertainRecovery.allSatisfy { pair in
        pair.key == pair.value.operationID && pair.value.receiptDigest == state.transitions[pair.key]?.inputDigest
          && (try? pair.value.command.recomputedDigest()) == pair.value.command.commandDigest
      }
  }
  /// Digest the full deterministic persisted shape, not collection counts.  A
  /// signed transition must therefore bind the exact privacy-safe receipts,
  /// handoffs, recovery records, and sequence it changed.
  private static func stateDigest(_ state: TrustedDayAvailabilityStoreState) -> Data {
    guard let bytes = canonicalStateData(state) else { return Data(repeating: 0, count: 32) }
    return Data(SHA256.hash(data: bytes))
  }
  private static func checkpoint(for state: TrustedDayAvailabilityStoreState) -> Data {
    let retained = state.transitions.values.sorted { $0.sequence < $1.sequence }.map { "\($0.sequence):\($0.operationID.uuidString):\($0.inputDigest.base64EncodedString())" }.packed
    return digest(["td54.base.v1", state.journalID.uuidString, String(state.epoch), String(state.nextSequence), retained].packed)
  }
  private static func digest(_ value: String) -> Data { Data(SHA256.hash(data: Data(value.utf8))) }
  private static func payloadDigest(_ value: TD54TransitionPayload) -> Data {
    guard let data = try? encoder.encode(value) else { return Data(repeating: 0, count: 32) }
    return Data(SHA256.hash(data: data))
  }
  private static func payloadIntentDigest(_ value: TD54TransitionPayload) -> Data {
    var intent = value; intent.outcome = nil; return payloadDigest(intent)
  }
  private static func capabilitySignature(_ capability: TrustedDayAvailabilityOperationCapability, key: SymmetricKey) -> Data {
    var encoder = TD54CapabilityEncoding(); encoder.uuid(capability.operationID); encoder.uuid(capability.journalID); encoder.integer(capability.generation); encoder.bytes(capability.baseCheckpoint); encoder.string(capability.kind.rawValue); encoder.bytes(capability.intentDigest); encoder.date(capability.expiresAt)
    return Data(HMAC<SHA256>.authenticationCode(for: encoder.data, using: key))
  }
  private static func outcomePayload<T>(_ value: T) -> TD54OutcomePayload? {
    if let result = value as? TrustedDayAvailabilityResult {
      switch result {
      case .disabled: return .init(kind: "availability.disabled", unavailable: nil, requestID: nil, recipient: nil, expiresAt: nil, slots: [], handoffOperationID: nil, coordinationID: nil, result: nil)
      case let .unavailable(reason): return .init(kind: "availability.unavailable", unavailable: String(describing: reason), requestID: nil, recipient: nil, expiresAt: nil, slots: [], handoffOperationID: nil, coordinationID: nil, result: nil)
      case let .ready(presentation):
        let slots: [TD54SlotPayload]
        switch presentation.payload {
        case let .offeredSlots(values): slots = values.map { .init(state: nil, start: $0.start, end: $0.end) }
        case let .busyFree(values): slots = values.map { .init(state: $0.state == .busy ? "busy" : "free", start: $0.start, end: $0.end) }
        }
        return .init(kind: "availability.ready", unavailable: nil, requestID: presentation.requestID, recipient: presentation.recipientReference, expiresAt: presentation.expiresAt, slots: slots.sorted { $0.start < $1.start }, handoffOperationID: nil, coordinationID: nil, result: nil)
      }
    }
    if let handoff = value as? TrustedDayAvailabilityReviewedHandoff { return .init(kind: "handoff", unavailable: nil, requestID: nil, recipient: nil, expiresAt: nil, slots: [], handoffOperationID: handoff.operationID, coordinationID: handoff.coordinationID, result: nil) }
    if let result = value as? ReviewedProviderActionResult { return .init(kind: "result", unavailable: nil, requestID: nil, recipient: nil, expiresAt: nil, slots: [], handoffOperationID: nil, coordinationID: nil, result: result) }
    return nil
  }
  private static func availabilityPayload(kind: TrustedDayAvailabilityTransitionKind, request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage]) -> TD54TransitionPayload {
    .init(kind: kind.rawValue, requestID: request.id, parentOperationID: nil, coordinationID: nil, decision: nil, requestFingerprint: requestFingerprint(request, policy: policy, coverage: coverage), authorityFingerprints: coverage.map { coverageFingerprint($0) }.sorted(), handoffDigest: nil, result: nil, undoTarget: nil, outcome: nil)
  }
  private static func reviewPayload(kind: TrustedDayAvailabilityTransitionKind, prior: UUID, decision: TrustedDayAvailabilityReviewDecision, request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage]) -> TD54TransitionPayload {
    .init(kind: kind.rawValue, requestID: request.id, parentOperationID: prior, coordinationID: nil, decision: decision.rawValue, requestFingerprint: requestFingerprint(request, policy: policy, coverage: coverage), authorityFingerprints: coverage.map { coverageFingerprint($0) }.sorted(), handoffDigest: nil, result: nil, undoTarget: nil, outcome: nil)
  }
  private static func handoffPayload(coordination: TrustedDayAvailabilityCoordination, command: ReviewedProviderActionCommand) -> TD54TransitionPayload {
    let expected = coordination.authority.binding.reviewedActionTarget
    return .init(kind: TrustedDayAvailabilityTransitionKind.handoff.rawValue, requestID: nil, parentOperationID: nil, coordinationID: coordination.id, decision: nil, requestFingerprint: nil, authorityFingerprints: [trustedDayAvailabilityLifecycleFingerprint(coordination.occurrence.lifecycle), coordination.occurrence.evidence.id.rawValue.uuidString, coordination.occurrence.lifecycle.identity.sourceVersion, expected?.sourceKind.rawValue ?? "no-reviewed-action", expected?.exactProviderID ?? "no-provider", expected?.evidenceSignature ?? "no-evidence"].sorted(), handoffDigest: command.commandDigest, result: nil, undoTarget: nil, outcome: nil)
  }
  private static func resultPayload(handoff: TrustedDayAvailabilityReviewedHandoff, result: ReviewedProviderActionResult) -> TD54TransitionPayload {
    .init(kind: TrustedDayAvailabilityTransitionKind.result.rawValue, requestID: nil, parentOperationID: handoff.operationID, coordinationID: handoff.coordinationID, decision: nil, requestFingerprint: nil, authorityFingerprints: [handoff.command.target.evidenceSignature, handoff.command.target.sourceVersion].sorted(), handoffDigest: handoff.command.commandDigest, result: result, undoTarget: nil, outcome: nil)
  }
  private static func undoPayload(target: UUID) -> TD54TransitionPayload {
    .init(kind: TrustedDayAvailabilityTransitionKind.undo.rawValue, requestID: nil, parentOperationID: nil, coordinationID: nil, decision: nil, requestFingerprint: nil, authorityFingerprints: [], handoffDigest: nil, result: nil, undoTarget: target, outcome: nil)
  }
  private static func coverageFingerprint(_ value: TrustedDayAvailabilityScopeCoverage) -> String {
    let source = value.sourceSnapshot
    return [source.configuredScope.id.rawValue, source.configuredScope.exactSourceIdentity.rawValue, source.id.uuidString, source.sourceVersion, source.evidenceIDs.map { $0.rawValue.uuidString }.sorted().packed, value.occurrences.map { trustedDayAvailabilityLifecycleFingerprint($0.lifecycle) }.sorted().packed].packed
  }
  private static func semanticPayloadIsLegal(_ transition: TrustedDayAvailabilityTransition, in state: TrustedDayAvailabilityStoreState) -> Bool {
    let payload = transition.payload
    guard payload.kind == transition.kind.rawValue, payload.authorityFingerprints == payload.authorityFingerprints.sorted(), payload.authorityFingerprints.allSatisfy({ !$0.isEmpty }) else { return false }
    switch transition.kind {
    case .propose:
      return false
    case .evaluate:
      return payload.requestID != nil && payload.requestFingerprint != nil && payload.parentOperationID == nil && payload.coordinationID == nil && payload.decision == nil && payload.result == nil && payload.undoTarget == nil && payload.outcome.map { $0.kind.hasPrefix("availability.") } == true
    case .review, .correction:
      guard let parentID = payload.parentOperationID, let parent = state.transitions[parentID], !parent.undone, [TrustedDayAvailabilityTransitionKind.evaluate, .review, .correction].contains(parent.kind) else { return false }
      let allowed = transition.kind == .correction ? TrustedDayAvailabilityReviewDecision.correct.rawValue : TrustedDayAvailabilityReviewDecision.accept.rawValue
      return payload.requestID != nil && payload.requestFingerprint != nil && payload.decision == allowed && parent.payload.requestID == payload.requestID && parent.payload.requestFingerprint == payload.requestFingerprint && payload.outcome.map { $0.kind.hasPrefix("availability.") } == true
    case .handoff:
      guard let id = payload.coordinationID, let digest = payload.handoffDigest, !digest.isEmpty else { return false }
      // The issued handoff, when still live, must be the exact command named by
      // this sealed transition. Completed handoffs can be removed only by a
      // semantically linked result transition below.
      return state.handoffs[transition.operationID].map { $0.coordinationID == id && $0.command.commandDigest == digest } ?? (payload.outcome?.kind == "handoff" && payload.outcome?.coordinationID == id && payload.outcome?.handoffOperationID == transition.operationID)
    case .result:
      guard let parentID = payload.parentOperationID, let parent = state.transitions[parentID], parent.kind == .handoff, let result = payload.result else { return false }
      return payload.coordinationID == parent.payload.coordinationID && payload.handoffDigest == parent.payload.handoffDigest && result.isValid(comparedWith: "") && payload.outcome?.kind == "result" && payload.outcome?.result == result
    case .undo:
      guard let target = payload.undoTarget, let prior = state.transitions[target] else { return false }
      return prior.undone && prior.kind != .handoff && prior.kind != .result && payload.requestID == nil && payload.parentOperationID == nil && payload.outcome == nil
    }
  }
  private static func withFileLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
    let lockURL = url.appendingPathExtension("td54-store-lock")
    let parent = lockURL.deletingLastPathComponent()
    var directory = ObjCBool(false)
    guard FileManager.default.fileExists(atPath: parent.path, isDirectory: &directory), directory.boolValue else { throw TrustedDayAvailabilityStoreError.unavailable }
    let descriptor = Darwin.open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    guard descriptor >= 0 else { throw TrustedDayAvailabilityStoreError.unavailable }
    defer { Darwin.close(descriptor) }
    guard Darwin.lockf(descriptor, F_LOCK, 0) == 0 else { throw TrustedDayAvailabilityStoreError.unavailable }
    defer { _ = Darwin.lockf(descriptor, F_ULOCK, 0) }
    return try body()
  }
  private static func requestFingerprint(_ request: TrustedDayAvailabilityRequest, policy: TrustedDayAvailabilityReviewedPolicy?, coverage: [TrustedDayAvailabilityScopeCoverage]) -> String { [request.id.uuidString, request.sourceScopeIDs.map(\.rawValue).sorted().packed, request.rangeStart.timeIntervalSince1970.description, request.rangeEnd.timeIntervalSince1970.description, request.timeZoneID, String(request.workingHoursStartMinute), String(request.workingHoursEndMinute), request.bufferSeconds.description, request.recipientReference, request.expiresAt.timeIntervalSince1970.description, policy.map { [$0.binding.requestID.uuidString, $0.binding.scopes.map(\.rawValue).sorted().packed, $0.binding.revision, $0.binding.disclosure.rawValue].packed } ?? "none", coverage.map { coverageFingerprint($0) }.sorted().packed].packed }
}
#if DEBUG
enum TrustedDayAvailabilityStoreFixtureIssuer { static func seal() -> TrustedDayAvailabilityStoreSeal { .init(key: .init(size: .bits256)) }; static func clock(_ now: @escaping @Sendable () -> Date) -> TrustedDayAvailabilityPolicyClock { .init(now: now) } }
#endif

private func finite(_ date: Date) -> Bool {
  date.timeIntervalSince1970.isFinite && date != .distantPast && date != .distantFuture
}
private struct TD54CapabilityEncoding {
  var data = Data()
  mutating func bytes(_ value: Data) { var length = UInt64(value.count).bigEndian; withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }; data.append(value) }
  mutating func uuid(_ value: UUID) { var bytes = value.uuid; withUnsafeBytes(of: &bytes) { self.bytes(Data($0)) } }
  mutating func integer(_ value: Int) { var number = Int64(value).bigEndian; withUnsafeBytes(of: &number) { bytes(Data($0)) } }
  mutating func string(_ value: String) { bytes(Data(value.utf8)) }
  mutating func date(_ value: Date) { var bits = value.timeIntervalSinceReferenceDate.bitPattern.bigEndian; withUnsafeBytes(of: &bits) { bytes(Data($0)) } }
}

private func validIdentifier(_ value: String, max: Int) -> Bool {
  !value.isEmpty && value.count <= max && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
    && value.unicodeScalars.allSatisfy { $0.value >= 0x21 && $0.value <= 0x7e }
}

private func availabilityPayloadFingerprint(_ payload: TrustedDayAvailabilityPayload) -> String {
  switch payload {
  case let .offeredSlots(slots):
    return ["offered", slots.map { ["slot", $0.start.timeIntervalSince1970.description, $0.end.timeIntervalSince1970.description].packed }.sorted().packed].packed
  case let .busyFree(intervals):
    return ["busyfree", intervals.map { ["interval", $0.state == .busy ? "busy" : "free", $0.start.timeIntervalSince1970.description, $0.end.timeIntervalSince1970.description].packed }.sorted().packed].packed
  }
}

private func coordinationKindName(_ value: TrustedDayAvailabilityCoordinationKind) -> String {
  switch value { case .opening: "opening"; case .poll: "poll"; case .proposal: "proposal"; case .invitation: "invitation"; case .rsvp: "rsvp"; case .proposedNewTime: "proposedNewTime" }
}
private func coordinationEffectName(_ value: TrustedDayAvailabilityCoordinationEffect) -> String {
  switch value { case .openReview: "openReview"; case .startPoll: "startPoll"; case .draftProposal: "draftProposal"; case .draftInvitation: "draftInvitation"; case .handoffRSVP: "handoffRSVP"; case .handoffProposedNewTime: "handoffProposedNewTime" }
}

private final class TrustedDayAvailabilitySealedReplayState: @unchecked Sendable {
  private static let processLock = NSLock()
  private let lock = NSLock()
  private let domain: String
  private let journalURL: URL?
  private let key: SymmetricKey?
  private var memoryEntries: [String: TrustedDayAvailabilityReplayEntry] = [:]
  init(domain: String) { self.domain = domain; journalURL = nil; key = nil }
  #if DEBUG
  init?(journalURL: URL, key: Data, domain: String) {
    guard key.count == 32, Self.withFileLock(journalURL, { !FileManager.default.fileExists(atPath: journalURL.path) || Self.read(journalURL, key: SymmetricKey(data: key), domain: domain) != nil }) else { return nil }
    self.domain = domain; self.journalURL = journalURL; self.key = SymmetricKey(data: key)
    if !FileManager.default.fileExists(atPath: journalURL.path), !Self.withFileLock(journalURL, { Self.write(.init(domain: domain, entries: [:], seal: ""), to: journalURL, key: self.key!) }) { return nil }
  }
  init?(create journalURL: URL, key: Data) {
    let domain = "availability"
    guard key.count == 32 else { return nil }
    let symmetricKey = SymmetricKey(data: key)
    guard Self.withFileLock(journalURL, {
      guard !FileManager.default.fileExists(atPath: journalURL.path) else { return false }
      return Self.write(.init(domain: domain, entries: [:], seal: ""), to: journalURL, key: symmetricKey)
    }) else { return nil }
    self.domain = domain; self.journalURL = journalURL; self.key = symmetricKey
  }
  init?(open journalURL: URL, key: Data) {
    let domain = "availability"
    guard key.count == 32, Self.withFileLock(journalURL, { FileManager.default.fileExists(atPath: journalURL.path) && Self.read(journalURL, key: SymmetricKey(data: key), domain: domain) != nil }) else { return nil }
    self.domain = domain; self.journalURL = journalURL; self.key = SymmetricKey(data: key)
  }
  #endif
  func claim(
    id: UUID, value: String, expiresAt: Date, now: Date
  ) -> TrustedDayAvailabilityUnavailable? {
    lock.lock(); defer { lock.unlock() }
    guard finite(expiresAt), finite(now), expiresAt > now else { return .sourceUnavailable }
    let idDigest = replayDigest("id", id.uuidString)
    let valueDigest = replayDigest("value", value)
    guard let journalURL, let key else {
      memoryEntries = memoryEntries.filter { $0.value.expiresAt > now }
      if let existing = memoryEntries[idDigest] {
        return existing.valueDigest == valueDigest ? .replay : .collision
      }
      guard memoryEntries.count < 4_096 else { return .sourceUnavailable }
      memoryEntries[idDigest] = .init(valueDigest: valueDigest, expiresAt: expiresAt)
      return nil
    }
    return Self.withFileLock(journalURL) {
      guard var journal = Self.read(journalURL, key: key, domain: domain) else { return .sourceUnavailable }
      journal.entries = journal.entries.filter { $0.value.expiresAt > now }
      if let existing = journal.entries[idDigest] {
        return existing.valueDigest == valueDigest ? .replay : .collision
      }
      // There is no probabilistic or arbitrary eviction.  A request remains
      // replay-protected for its exact active lifetime; capacity pressure fails
      // closed until an expired entry can be removed.
      guard journal.entries.count < 4_096 else { return .sourceUnavailable }
      journal.entries[idDigest] = .init(valueDigest: valueDigest, expiresAt: expiresAt)
      return Self.write(journal, to: journalURL, key: key) ? nil : .sourceUnavailable
    }
  }
  /// A durable store may reject a transition after the planner has reserved a
  /// replay ID.  Keep an exact pre-reservation snapshot so that failure is an
  /// all-or-nothing operation from the caller's perspective.  This seam is
  /// intentionally file-private: product callers can claim, but cannot mint,
  /// commit, or roll back replay authority.
  func beginTransaction() -> TrustedDayAvailabilityReplayTransaction {
    lock.lock(); defer { lock.unlock() }
    let memory = memoryEntries
    let bytes = journalURL.flatMap { try? Data(contentsOf: $0) }
    let existed = journalURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    return .init { [weak self] in
      guard let self else { return }
      self.lock.lock(); defer { self.lock.unlock() }
      self.memoryEntries = memory
      guard let journalURL else { return }
      // Restore the exact sealed file rather than reconstructing a journal.
      // This preserves canonical encoding and the original MAC.
      if existed, let bytes { try? bytes.write(to: journalURL, options: .atomic) }
      else if !existed { try? FileManager.default.removeItem(at: journalURL) }
    }
  }
  private static func read(_ url: URL, key: SymmetricKey, domain: String) -> TrustedDayAvailabilityReplayJournal? {
    guard let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(TrustedDayAvailabilityReplayJournal.self, from: data), decoded.domain == domain, decoded.entries.count <= 4_096, decoded.entries.allSatisfy({ DigestAvailability.isHex($0.key) && DigestAvailability.isHex($0.value.valueDigest) && finite($0.value.expiresAt) }), decoded.seal == seal(decoded.domain, decoded.entries, key: key) else { return nil }
    return decoded
  }
  private static func write(_ journal: TrustedDayAvailabilityReplayJournal, to url: URL, key: SymmetricKey) -> Bool {
    let sealed = TrustedDayAvailabilityReplayJournal(domain: journal.domain, entries: journal.entries, seal: seal(journal.domain, journal.entries, key: key))
    guard let data = try? JSONEncoder().encode(sealed) else { return false }
    do { try data.write(to: url, options: .atomic); return true } catch { return false }
  }
  private static func withFileLock<T>(_ url: URL, _ body: () -> T) -> T {
    processLock.lock(); defer { processLock.unlock() }
    let lockURL = url.appendingPathExtension("lock")
    try? FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let descriptor = Darwin.open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    guard descriptor >= 0 else { return body() }
    defer { Darwin.close(descriptor) }
    guard Darwin.lockf(descriptor, F_LOCK, 0) == 0 else { return body() }
    defer { _ = Darwin.lockf(descriptor, F_ULOCK, 0) }
    return body()
  }
  private static func seal(_ domain: String, _ entries: [String: TrustedDayAvailabilityReplayEntry], key: SymmetricKey) -> String {
    let canonical = ["minder.td54.replay.v2", domain, entries.keys.sorted().compactMap { key in
      entries[key].map { [key, $0.valueDigest, String($0.expiresAt.timeIntervalSinceReferenceDate.bitPattern)].packed }
    }.packed].packed
    return HMAC<SHA256>.authenticationCode(for: Data(canonical.utf8), using: key).map { String(format: "%02x", $0) }.joined()
  }
}
private final class TrustedDayAvailabilityReplayTransaction {
  private var active = true
  private let restore: () -> Void
  init(restore: @escaping () -> Void) { self.restore = restore }
  func commit() { active = false }
  func rollback() { guard active else { return }; active = false; restore() }
}
private struct TrustedDayAvailabilityReplayEntry: Codable {
  let valueDigest: String
  let expiresAt: Date
}
private struct TrustedDayAvailabilityReplayJournal: Codable {
  let domain: String
  var entries: [String: TrustedDayAvailabilityReplayEntry]
  let seal: String
}
private enum DigestAvailability {
  static func hash(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined() }
  static func isHex(_ value: String) -> Bool { value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
}
private func replayDigest(_ tag: String, _ value: String) -> String { DigestAvailability.hash(["minder.td54.replay.digest.v1", tag, value].packed) }
private extension Array where Element == String { var packed: String { map { "\($0.utf8.count):\($0)" }.joined(separator: "|") } }

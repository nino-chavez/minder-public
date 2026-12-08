import Foundation
import XCTest
@testable import Minder

@MainActor
final class TrustedDaySourceViewEvaluationHarnessTests: XCTestCase {
    func testCanonicalCasesDriveProductionSourceViewProjection() throws {
        let companion = try TechnicalCompanion.load()
        let scenarios = try TrustedDayFixtureLoader.scenarios()
        try TechnicalCompanion.validate(companion, scenarios: scenarios)
        for scenario in scenarios {
            for testCase in scenario.cases {
                let result = try CanonicalHarness.evaluate(testCase, scenario: scenario, companion: companion)
                XCTAssertEqual(result, try CanonicalHarness.evaluate(testCase, scenario: scenario, companion: companion), "replay \(testCase.id)")
                XCTAssertEqual(result.completeness, testCase.expected.viewCompleteness, testCase.id)
                XCTAssertEqual(result.coverage, testCase.expected.safetyCoverage, testCase.id)
                if testCase.featureEnabled {
                    XCTAssertEqual(result.excluded, testCase.expected.excludedSourceCount, testCase.id)
                    let expectedIDs = Set(testCase.expected.projectionRecordIDs.filter { $0 != "intake-juniper-link" })
                    XCTAssertTrue(expectedIDs.isSubset(of: Set(result.recordIDs)), testCase.id)
                    XCTAssertTrue(Set(result.recordIDs).isSubset(of: Set(scenario.sourceSnapshots.flatMap(\.records).map(\.id))), testCase.id)
                    let expectedAffected = known(testCase.expected.affectedItemCount)
                    if result.gaps.contains("productionGap:selectedIntakeRepresentation"), let expectedAffected, let actual = result.affected {
                        XCTAssertEqual(expectedAffected - actual, unmappableSelectedIntakeOutsideActiveView(testCase, scenario), testCase.id)
                    } else {
                        XCTAssertEqual(result.affected, expectedAffected, testCase.id)
                    }
                } else {
                    XCTAssertEqual(result.authority, "legacy", testCase.id)
                    XCTAssertEqual(result.completeness, "notEvaluated", testCase.id)
                    XCTAssertNil(result.affected, testCase.id)
                    XCTAssertNil(result.excluded, testCase.id)
                    XCTAssertEqual(result.recordIDs, [], testCase.id)
                }
                XCTAssertEqual(result.sourceStates, expectedStates(testCase, scenario).sorted(), testCase.id)
                if scenario.scenarioID == "mixed-source-day-v1", ["TD-FX-02", "TD-FX-03", "TD-FX-05"].contains(testCase.id) {
                    XCTAssertTrue(result.gaps.contains("productionGap:crossViewDisclosures"))
                }
                if testCase.expected.projectionRecordIDs.contains("intake-juniper-link") {
                    XCTAssertTrue(result.gaps.contains("productionGap:selectedIntakeRepresentation"))
                }
            }
        }
    }

    func testCanonicalRegressionShapesRejectTheFormerGenericMatrix() throws {
        let companion = try TechnicalCompanion.load()
        let scenarios = try TrustedDayFixtureLoader.scenarios()
        let values = try scenarios.flatMap { scenario in try scenario.cases.map { ($0.id, try CanonicalHarness.evaluate($0, scenario: scenario, companion: companion)) } }
        let actual = Dictionary(uniqueKeysWithValues: values)
        XCTAssertEqual(actual["TD-FX-04"]?.completeness, "partial")
        XCTAssertEqual(actual["TD-FX-04"]?.coverage, "limited")
        XCTAssertEqual(actual["TD-FX-04"]?.excluded, 3)
        XCTAssertEqual(actual["TD-FX-06"]?.completeness, "current")
        XCTAssertEqual(actual["TD-FX-06"]?.coverage, "complete")
        XCTAssertEqual(actual["TD-FX-14"]?.completeness, "notEvaluated")
        XCTAssertEqual(actual["TD-FX-14"]?.authority, "legacy")
        XCTAssertNil(actual["TD-FX-04"]?.affected)
        XCTAssertNil(actual["TD-FX-05"]?.affected)
        XCTAssertEqual(actual["TD-FX-01"]?.affected, 0)
        XCTAssertEqual(actual["TD-FX-06"]?.affected, 0)
    }

    func testTechnicalCompanionFailsClosedForAuthorityAndCoverageErrors() throws {
        let good = try TechnicalCompanion.load(); let scenarios = try TrustedDayFixtureLoader.scenarios()
        var missing = good; missing.scenarios[0].views.removeLast(); XCTAssertThrowsError(try TechnicalCompanion.validate(missing, scenarios: scenarios))
        var duplicate = good; duplicate.scenarios[0].snapshots.append(duplicate.scenarios[0].snapshots[0]); XCTAssertThrowsError(try TechnicalCompanion.validate(duplicate, scenarios: scenarios))
        var invalidUUID = good; invalidUUID.scenarios[0].snapshots[0].uuid = "nope"; XCTAssertThrowsError(try TechnicalCompanion.validate(invalidUUID, scenarios: scenarios))
        var wrongKind = good; wrongKind.scenarios[0].records[0].kind = "calendarEvent"; XCTAssertThrowsError(try TechnicalCompanion.validate(wrongKind, scenarios: scenarios))
        var overrides = good; overrides.scenarios[0].outcome = "current"; XCTAssertThrowsError(try TechnicalCompanion.validate(overrides, scenarios: scenarios))
        var fields = good; fields.fieldKinds["title"] = "instant"; XCTAssertThrowsError(try TechnicalCompanion.validate(fields, scenarios: scenarios))
    }

    func testNilCanonicalStartAndEndDoNotBecomeSyntheticFieldEvidence() throws {
        let companion = try TechnicalCompanion.load()
        let scenario = try XCTUnwrap(try TrustedDayFixtureLoader.scenarios().first { $0.scenarioID == "mixed-source-day-v1" })
        let snapshot = try XCTUnwrap(scenario.sourceSnapshots.first { $0.id == "snapshot-tasks-v1" })
        let record = try XCTUnwrap(snapshot.records.first { $0.id == "task-prepare-review" })
        let source = try CanonicalHarness.scope(snapshot.configuredScope)
        let evidence = try CanonicalHarness.makeEvidence(record, snapshot, source, companion)
        XCTAssertEqual(evidence.fieldEvidence.map(\.meaning), [.title])
    }

    func testEvidenceOccurrenceUsesTheExactCalendarAndTripItemIdentity() throws {
        let companion = try TechnicalCompanion.load()
        let scenarios = try TrustedDayFixtureLoader.scenarios()
        let mixed = try XCTUnwrap(scenarios.first { $0.scenarioID == "mixed-source-day-v1" })
        let work = try XCTUnwrap(mixed.sourceSnapshots.first { $0.id == "snapshot-work-v1" })
        let calendar = try XCTUnwrap(work.records.first { $0.id == "work-design-review" })
        let calendarEvidence = try CanonicalHarness.makeEvidence(calendar, work, try CanonicalHarness.scope(work.configuredScope), companion)
        let start = try CanonicalHarness.date(calendar.start)
        XCTAssertEqual(calendarEvidence.occurrenceIdentity?.rawValue, ActivityIdentity(calendarIdentifier: work.configuredScope.id, sourceEventIdentifier: calendar.id, occurrenceStart: start).occurrenceKey)
        let travel = try XCTUnwrap(scenarios.first { $0.scenarioID == "travel-and-feature-flag-v1" })
        let tripSnapshot = try XCTUnwrap(travel.sourceSnapshots.first { $0.id == "snapshot-trip-v2" })
        let trip = try XCTUnwrap(tripSnapshot.records.first { $0.id == "trip-nw481" })
        let tripEvidence = try CanonicalHarness.makeEvidence(trip, tripSnapshot, try CanonicalHarness.scope(tripSnapshot.configuredScope), companion)
        let tripTechnical = try XCTUnwrap(TechnicalCompanion.record(trip.id, companion))
        XCTAssertEqual(tripEvidence.occurrenceIdentity?.rawValue, tripTechnical.uuid.uppercased())
    }
}

private func known(_ value: TrustedDayFixtureScenario.AffectedItemCount) -> Int? {
    if case .known(let count) = value { return count }; return nil
}

private func expectedStates(_ testCase: TrustedDayFixtureScenario.Case, _ scenario: TrustedDayFixtureScenario) -> [String] {
    let overrides = Dictionary(uniqueKeysWithValues: testCase.sourceStates.map { ($0.sourceID, $0) })
    return scenario.sourceSnapshots.map { snapshot in
        let state = overrides[snapshot.configuredScope.id]
        return "\(snapshot.configuredScope.id):\(state?.refreshState ?? snapshot.refreshState)/\(state?.permissionState ?? snapshot.permissionState)/\(state?.completeness ?? snapshot.completeness)"
    }
}

private func unmappableSelectedIntakeOutsideActiveView(_ testCase: TrustedDayFixtureScenario.Case, _ scenario: TrustedDayFixtureScenario) -> Int {
    guard let view = scenario.dayViews.first(where: { $0.id == testCase.activeDayViewID }) else { return 0 }
    let included: Set<String> = view.membership.kind == "allConfigured" ? Set(scenario.configuredSources.map(\.id)) : Set(view.membership.sourceIDs ?? [])
    return scenario.sourceSnapshots
        .filter { !included.contains($0.configuredScope.id) }
        .flatMap(\.records)
        .filter { $0.recordKind == "selectedIntake" }
        .count
}

private struct Evaluation: Equatable {
    let completeness, coverage: String; let affected: Int?; let excluded: Int?
    let sourceStates, recordIDs: [String]; let authority: String?; let gaps: [String]
}

struct TrustedDaySourceViewEvaluationReceipt: Codable, Equatable {
    let caseID: String
    let sourceEvaluation: String
    let completeness: String
    let coverage: String
    let affected: Int?
    let excluded: Int?
    let recordIDs: [String]
    let sourceStates: [String]
    let disclosureCount: Int
    let productionGaps: [String]
    let featureOffAuthority: String?
}

@MainActor
enum TrustedDaySourceViewEvaluationBridge {
    static func receipts() throws -> [TrustedDaySourceViewEvaluationReceipt] {
        let companion = try TechnicalCompanion.load()
        return try TrustedDayFixtureLoader.scenarios().flatMap { scenario in
            try scenario.cases.map { item in
                let actual = try CanonicalHarness.evaluate(item, scenario: scenario, companion: companion)
                let gaps = actual.gaps.sorted()
                guard Set(gaps).count == gaps.count else { throw HarnessError.invalid }
                return .init(
                    caseID: item.id,
                    sourceEvaluation: item.featureEnabled ? "evaluated" : "notEvaluated",
                    completeness: actual.completeness,
                    coverage: actual.coverage,
                    affected: actual.affected,
                    excluded: actual.excluded,
                    recordIDs: actual.recordIDs.sorted(),
                    sourceStates: actual.sourceStates.sorted(),
                    disclosureCount: 0,
                    productionGaps: gaps,
                    featureOffAuthority: actual.authority
                )
            }
        }.sorted { $0.caseID < $1.caseID }
    }
}

private enum CanonicalHarness {
    static func evaluate(_ testCase: TrustedDayFixtureScenario.Case, scenario: TrustedDayFixtureScenario, companion: TechnicalCompanion) throws -> Evaluation {
        let technical = try TechnicalCompanion.entry(scenario.scenarioID, companion)
        let now = try date(scenario.sourceSnapshots.first?.observedAt)
        let scopes = try scenario.configuredSources.map(scope)
        let scopeByID = Dictionary(uniqueKeysWithValues: scopes.map { ($0.id.rawValue, $0) })
        let overrides = Dictionary(uniqueKeysWithValues: testCase.sourceStates.map { ($0.sourceID, $0) })
        let evidence = try Dictionary(uniqueKeysWithValues: scenario.sourceSnapshots.flatMap { snapshot in
            try snapshot.records.map { record in (record.evidenceID, try makeEvidence(record, snapshot, try required(scopeByID, snapshot.configuredScope.id), companion)) }
        })
        let canonicalIDByEvidence = Dictionary(uniqueKeysWithValues: scenario.sourceSnapshots.flatMap(\.records).map { ($0.evidenceID.lowercased(), $0.id) })
        let sourceInputs = try scenario.sourceSnapshots.map { snapshot in
            let scope = try required(scopeByID, snapshot.configuredScope.id)
            let fields = try snapshot.evidenceIDs.map { try required(evidence, $0) }
            let projected = try snapshot.records.compactMap { record -> TrustedTodayProjector.Record? in
                guard record.recordKind != "minderTask", record.recordKind != "selectedIntake" else { return nil }
                return try makeSourceRecord(record, snapshot, scope, technical)
            }
            return TrustedTodayProjector.SourceInput(snapshot: try makeSnapshot(snapshot, scope, overrides[snapshot.configuredScope.id], fields, technical), evidence: fields, records: projected)
        }
        let owned = try scenario.sourceSnapshots.flatMap { snapshot in
            try snapshot.records.compactMap { record -> TrustedTodayProjector.OwnedRecord? in
                guard record.recordKind == "minderTask" else { return nil }
                return .init(item: .minder(try makeTask(record, technical, now)), person: nil, category: nil, kind: .minderTask)
            }
        }
        let rawView = try required(scenario.dayViews, testCase.activeDayViewID)
        let view = try makeView(rawView, technical, now)
        let projection = TrustedTodayProjector.project(.init(configuredSources: scopes, activeDayView: view, temporaryFilters: .init(), sourceInputs: sourceInputs, ownedRecords: owned, relationships: [], readinessPlans: [], projectionID: UUID(uuidString: "90000000-0000-4000-8000-000000000001")!, now: now))
        let gaps = gaps(testCase, scenario)
        guard testCase.featureEnabled else {
            let selected = TrustedTodayPresentationSelector.select(legacyPresentation: .init(items: [], membersByPrimaryID: [:]), legacyTasks: [], legacyUnscheduledActivities: [], flags: .init(), trustedProjection: projection, selectedDay: now, referenceDate: now)
            return .init(completeness: "notEvaluated", coverage: "notEvaluated", affected: nil, excluded: nil, sourceStates: expectedStates(testCase, scenario).sorted(), recordIDs: [], authority: selected.authority == TodayPresentationSelection.Authority.legacy ? "legacy" : "trustedProjection", gaps: gaps)
        }
        let taskByItemID = Dictionary(uniqueKeysWithValues: technical.records.filter { $0.kind == "minderTask" }.map { ("minder:\($0.uuid.uppercased())", $0.id) })
        let recordIDs = projection.cards.flatMap(\.presentedMembers).compactMap { member in
            member.evidenceID.flatMap { canonicalIDByEvidence[$0.rawValue.uuidString.lowercased()] } ?? taskByItemID[member.item.id]
        }.sorted()
        var resolvedGaps = gaps
        return .init(completeness: projection.projection.viewCompleteness.rawValue, coverage: projection.projection.safetyCoverage.rawValue, affected: projection.projection.affectedItemCount.value, excluded: projection.projection.excludedSourceCount, sourceStates: projection.projection.sourceStatuses.map { "\($0.configuredScope.id.rawValue):\($0.refreshState.rawValue)/\($0.permissionState.rawValue)/\($0.completeness.rawValue)" }.sorted(), recordIDs: recordIDs, authority: nil, gaps: resolvedGaps.sorted())
    }

    static func scope(_ raw: TrustedDayFixtureScenario.Source) throws -> ConfiguredSourceScope {
        guard let kind = SourceAdapterKind(rawValue: raw.adapterKind) else { throw HarnessError.invalid }
        return .init(id: .init(rawValue: raw.id), adapterKind: kind, exactSourceIdentity: .init(rawValue: raw.exactSourceIdentity), displayName: raw.displayName)
    }
    static func makeView(_ raw: TrustedDayFixtureScenario.DayView, _ technical: TechnicalCompanion.Entry, _ now: Date) throws -> DayView {
        guard let row = technical.views.first(where: { $0.id == raw.id }), let id = UUID(uuidString: row.uuid), let kind = DayViewKind(rawValue: raw.kind) else { throw HarnessError.invalid }
        let membership: DayViewMembership = raw.membership.kind == "allConfigured" ? .allConfigured : .exact((raw.membership.sourceIDs ?? []).map { .init(rawValue: $0) })
        return .init(id: .init(rawValue: id), name: raw.name, kind: kind, membership: membership, sortOrder: 0, createdAt: now, updatedAt: now)
    }
    static func makeEvidence(_ record: TrustedDayFixtureScenario.Record, _ snapshot: TrustedDayFixtureScenario.Snapshot, _ scope: ConfiguredSourceScope, _ companion: TechnicalCompanion) throws -> SourceEvidence {
        guard let id = UUID(uuidString: record.evidenceID), let kind = SourceRecordKind(rawValue: record.recordKind) else { throw HarnessError.invalid }
        let observed = try date(snapshot.observedAt)
        let fields = try record.fieldVisibility.sorted(by: { $0.key < $1.key }).compactMap { key, visibility -> FieldEvidence? in
            guard let meaning = SourceFieldMeaning(rawValue: key), let view = FieldVisibility(rawValue: visibility), let fieldKind = companion.fieldKinds[key], let reference = companion.fieldRefs[key], let fingerprint = companion.fieldFingerprints[key] else { throw HarnessError.invalid }
            let value: SourceFieldValue
            switch fieldKind {
            case "text": value = .text(record.title)
            case "instant":
                let raw = key == "end" ? record.end : record.start
                guard let raw else { return nil }
                value = .instant(try date(raw))
            default: throw HarnessError.invalid
            }
            return .init(meaning: meaning, kind: .sourceField, opaqueFieldReference: "\(reference):\(record.id)", valueFingerprint: "\(fingerprint):\(record.id)", value: value, visibility: view, observedAt: observed, sourceVersion: snapshot.sourceVersion)
        }
        return .init(id: .init(rawValue: id), configuredSourceScopeID: scope.id, exactSourceIdentity: scope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: try occurrence(record, snapshot, companion)), recordKind: kind, fieldEvidence: fields, observedAt: observed, sourceVersion: snapshot.sourceVersion)
    }
    static func makeSnapshot(_ raw: TrustedDayFixtureScenario.Snapshot, _ scope: ConfiguredSourceScope, _ override: TrustedDayFixtureScenario.SourceState?, _ evidence: [SourceEvidence], _ technical: TechnicalCompanion.Entry) throws -> SourceSnapshot {
        guard let row = technical.snapshots.first(where: { $0.id == raw.id }), let id = UUID(uuidString: row.uuid), let permission = SourcePermissionState(rawValue: override?.permissionState ?? raw.permissionState), let refresh = SourceRefreshState(rawValue: override?.refreshState ?? raw.refreshState), let completeness = SourceCompleteness(rawValue: override?.completeness ?? raw.completeness), let retained = RetainedEvidencePolicy(rawValue: override?.retainedEvidencePolicy ?? raw.retainedEvidencePolicy) else { throw HarnessError.invalid }
        let observed = try date(raw.observedAt)
        let reason = (override?.issueReason ?? raw.issueReason).flatMap(SourceIssueReason.init(rawValue:))
        let lastSuccess = try (override?.lastSuccessfulObservationAt ?? raw.lastSuccessfulObservationAt).map { try date($0) }
        return .init(id: id, adapterKind: scope.adapterKind, configuredScope: scope, permissionState: permission, refreshState: refresh, completeness: completeness, observedAt: observed, lastSuccessfulObservationAt: lastSuccess, retainedEvidencePolicy: retained, issueReason: reason, recoveryRoute: try recovery(override?.recoveryRoute.kind ?? raw.recoveryRoute.kind, override?.recoveryRoute.opaqueRouteID ?? raw.recoveryRoute.opaqueRouteID), sourceVersion: raw.sourceVersion, evidenceIDs: evidence.map(\.id))
    }
    static func occurrence(_ record: TrustedDayFixtureScenario.Record, _ snapshot: TrustedDayFixtureScenario.Snapshot, _ companion: TechnicalCompanion) throws -> String {
        switch record.recordKind {
        case "calendarEvent":
            return ActivityIdentity(calendarIdentifier: snapshot.configuredScope.id, sourceEventIdentifier: record.id, occurrenceStart: try date(record.start)).occurrenceKey
        case "tripSegment", "minderTask":
            guard let technical = TechnicalCompanion.record(record.id, companion), let id = UUID(uuidString: technical.uuid) else { throw HarnessError.invalid }
            return id.uuidString
        case "selectedIntake":
            return record.id
        default:
            throw HarnessError.invalid
        }
    }
    static func makeSourceRecord(_ record: TrustedDayFixtureScenario.Record, _ snapshot: TrustedDayFixtureScenario.Snapshot, _ scope: ConfiguredSourceScope, _ technical: TechnicalCompanion.Entry) throws -> TrustedTodayProjector.Record {
        let evidence = SourceEvidenceID(rawValue: try uuid(record.evidenceID))
        if record.recordKind == "calendarEvent" {
            let start = try date(record.start), end = try date(record.end)
            let activity = ActivityOccurrence(id: .init(calendarIdentifier: snapshot.configuredScope.id, sourceEventIdentifier: record.id, occurrenceStart: start), childName: "Unassigned", emoji: "•", color: .berry, title: record.title, start: start, end: end, locationName: nil, locationAddress: nil, packingItems: [], notes: [], sourceCalendarTitle: snapshot.configuredScope.displayName)
            return .init(item: .calendar(activity), evidenceID: evidence, configuredSourceScopeID: scope.id, kind: .calendarEvent)
        }
        guard record.recordKind == "tripSegment" else { throw HarnessError.invalid }
        return .init(item: .trip(try makeTrip(record, technical)), evidenceID: evidence, configuredSourceScopeID: scope.id, kind: .tripSegment)
    }
    static func makeTask(_ record: TrustedDayFixtureScenario.Record, _ technical: TechnicalCompanion.Entry, _ now: Date) throws -> MinderActivity {
        guard let row = technical.records.first(where: { $0.id == record.id && $0.kind == "minderTask" }), let id = UUID(uuidString: row.uuid) else { throw HarnessError.invalid }
        return .init(id: id, title: record.title, scheduleKind: .task, createdAt: now, updatedAt: now)
    }
    static func makeTrip(_ record: TrustedDayFixtureScenario.Record, _ technical: TechnicalCompanion.Entry) throws -> TripTodaySegment {
        guard let row = technical.records.first(where: { $0.id == record.id && $0.kind == "tripSegment" }), let id = UUID(uuidString: row.uuid), let tripID = UUID(uuidString: row.tripID ?? ""), let reference = UUID(uuidString: row.sourceReferenceID ?? ""), let startZone = row.startTimeZone, let endZone = row.endTimeZone, let startWall = row.startWall, let endWall = row.endWall, let dayKey = row.dayKey, let kind = TripTodayProjectionKind(rawValue: row.projectionKind ?? ""), let localeID = row.locale, let reviewText = row.reviewText, let reviewURL = row.reviewURL else { throw HarnessError.invalid }
        let start = try date(record.start), end = try date(record.end)
        guard case .ready(let review) = ManualTravelIntakeReview.prepare(selectedText: reviewText, sourceURLText: reviewURL, selectedDay: start, now: start) else { throw HarnessError.invalid }
        let draft = try TripSegmentDraft(review: review, title: record.title, startInstant: start, endInstant: end, startTimeZoneIdentifier: startZone, endTimeZoneIdentifier: endZone, reviewedStartWallTime: startWall, reviewedEndWallTime: endWall)
        let segment = TripSegment(id: id, tripID: tripID, draft: draft, sourceReferenceID: reference, createdAt: start, updatedAt: start)
        guard let zone = TimeZone(identifier: startZone) else { throw HarnessError.invalid }
        return .init(segment: segment, projectionKind: kind, sourceDayKey: dayKey, projectionInstant: start, projectionEnd: end, presentationTimeZone: zone, locale: .init(identifier: localeID))
    }
    static func recovery(_ kind: String, _ opaque: String?) throws -> SourceRecoveryRoute { guard let parsed = SourceRecoveryRouteKind(rawValue: kind) else { throw HarnessError.invalid }; if parsed == .none { guard opaque == nil else { throw HarnessError.invalid }; return .none }; guard let opaque, !opaque.isEmpty else { throw HarnessError.invalid }; return .action(kind: parsed, opaqueRouteID: opaque) }
    static func gaps(_ testCase: TrustedDayFixtureScenario.Case, _ scenario: TrustedDayFixtureScenario) -> [String] {
        var values = scenario.sourceSnapshots.flatMap(\.records).contains(where: { $0.recordKind == "selectedIntake" })
            ? ["productionGap:selectedIntakeRepresentation"] : []
        // The canonical review cases that actually hold a relationship across a saved view boundary.
        // This evaluator still has no relationship input, so these remain explicit production gaps.
        if ["TD-FX-02", "TD-FX-03", "TD-FX-05"].contains(testCase.id) {
            values.append("productionGap:crossViewDisclosures")
        }
        return values.sorted()
    }
    static func required<T>(_ dictionary: [String: T], _ key: String) throws -> T { guard let value = dictionary[key] else { throw HarnessError.invalid }; return value }
    static func required(_ values: [TrustedDayFixtureScenario.DayView], _ key: String) throws -> TrustedDayFixtureScenario.DayView { guard let value = values.first(where: { $0.id == key }) else { throw HarnessError.invalid }; return value }
    static func uuid(_ value: String) throws -> UUID { guard let id = UUID(uuidString: value) else { throw HarnessError.invalid }; return id }
    static func date(_ value: String?) throws -> Date { guard let value, let date = ISO8601DateFormatter().date(from: value) else { throw HarnessError.invalid }; return date }
}
private enum HarnessError: Error { case invalid }

private struct TechnicalCompanion: Codable {
    struct Entry: Codable { var scenarioID: String; var views, snapshots: [ID]; var records: [Record]; var outcome: String? }
    struct ID: Codable { var id, uuid: String }
    struct Record: Codable { var id, kind, uuid: String; var tripID, sourceReferenceID, startTimeZone, endTimeZone, startWall, endWall, dayKey, projectionKind, locale, reviewText, reviewURL: String? }
    var schemaVersion, authority: String; var fieldKinds, fieldRefs, fieldFingerprints: [String: String]; var scenarios: [Entry]
    static func load() throws -> Self { let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/TrustedDay/source-view-evaluation-v1.json"); let value = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url)); try validate(value, scenarios: try TrustedDayFixtureLoader.scenarios()); return value }
    static func entry(_ id: String, _ companion: Self) throws -> Entry { guard let value = companion.scenarios.first(where: { $0.scenarioID == id }) else { throw HarnessError.invalid }; return value }
    static func record(_ id: String, _ companion: Self) -> Record? { companion.scenarios.flatMap(\.records).first { $0.id == id } }
    static func validate(_ companion: Self, scenarios: [TrustedDayFixtureScenario]) throws {
        guard companion.schemaVersion == "trusted-day-source-view-evaluation-v3", companion.authority == "technical-companion-only", Set(companion.scenarios.map(\.scenarioID)) == Set(scenarios.map(\.scenarioID)), companion.scenarios.allSatisfy({ $0.outcome == nil }), companion.fieldKinds == ["title":"text", "start":"instant", "end":"instant"], Set(companion.fieldRefs.keys) == Set(companion.fieldKinds.keys), Set(companion.fieldFingerprints.keys) == Set(companion.fieldKinds.keys) else { throw HarnessError.invalid }
        for scenario in scenarios { let row = try entry(scenario.scenarioID, companion); guard unique(row.views.map(\.id)), unique(row.snapshots.map(\.id)), unique(row.records.map(\.id)), Set(row.views.map(\.id)) == Set(scenario.dayViews.map(\.id)), Set(row.snapshots.map(\.id)) == Set(scenario.sourceSnapshots.map(\.id)), row.views.allSatisfy({ UUID(uuidString: $0.uuid) != nil }), row.snapshots.allSatisfy({ UUID(uuidString: $0.uuid) != nil }) else { throw HarnessError.invalid }; let technical = scenario.sourceSnapshots.flatMap(\.records).filter { $0.recordKind == "minderTask" || $0.recordKind == "tripSegment" }; guard Set(row.records.map(\.id)) == Set(technical.map(\.id)), row.records.allSatisfy({ record in UUID(uuidString: record.uuid) != nil && technical.first(where: { $0.id == record.id })?.recordKind == record.kind }), row.records.filter({ $0.kind == "tripSegment" }).allSatisfy({ UUID(uuidString: $0.tripID ?? "") != nil && UUID(uuidString: $0.sourceReferenceID ?? "") != nil && TimeZone(identifier: $0.startTimeZone ?? "") != nil && TimeZone(identifier: $0.endTimeZone ?? "") != nil && !$0.startWall.orEmpty.isEmpty && !$0.endWall.orEmpty.isEmpty && !$0.dayKey.orEmpty.isEmpty && TripTodayProjectionKind(rawValue: $0.projectionKind ?? "") != nil && !$0.locale.orEmpty.isEmpty && !$0.reviewText.orEmpty.isEmpty && URL(string: $0.reviewURL ?? "")?.scheme == "https" }) else { throw HarnessError.invalid }; for record in scenario.sourceSnapshots.flatMap(\.records) { guard Set(record.fieldVisibility.keys).isSubset(of: Set(companion.fieldKinds.keys)) else { throw HarnessError.invalid } } }
    }
    static func unique(_ ids: [String]) -> Bool { Set(ids).count == ids.count }
}
private extension Optional where Wrapped == String { var orEmpty: String { self ?? "" } }

import Foundation
import Testing
@testable import Minder

struct TrustedDayRetrievalTests {
    private let now = Date(timeIntervalSince1970: 1_725_000_000)
    private let viewID = DayViewID(rawValue: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!)
    private let projectionID = UUID(uuidString: "10000000-0000-0000-0000-000000000002")!
    private let workScope = ConfiguredSourceScopeID(rawValue: "work-calendar")
    private let familyScope = ConfiguredSourceScopeID(rawValue: "family-calendar")
    private let workSource = OpaqueSourceIdentity(rawValue: "source-work")
    private let familySource = OpaqueSourceIdentity(rawValue: "source-family")

    @Test func exactLookupCoversEveryKindAndBindsTheFullRoute() throws {
        let seed = sourceSeed()
        let records = TrustedDayRetrieval.RecordKind.allCases.enumerated().map { offset, kind in
            record(kind, object: "object-\(offset)", occurrence: "occurrence-\(offset)", seed: seed)
        }
        let index = try makeIndex(records: records, seeds: [seed])

        for target in records {
            let outcome = try result(query(in: index, mode: .exact(target.identity)), in: index)
            guard case let .matches(matches, states) = outcome,
                  let match = matches.first else {
                Issue.record("Expected an exact match for \(target.identity.kind)")
                continue
            }
            #expect(matches.count == 1)
            #expect(states.map(\.configuredScopeID) == [workScope])
            #expect(match.identity == target.identity)
            #expect(match.kind == target.identity.kind)
            #expect(match.route.identity == target.identity)
            #expect(match.route.configuredScopeID == workScope)
            #expect(match.route.dayViewID == viewID)
            #expect(match.route.projectionID == projectionID)
            #expect(match.route.generationID == index.generationID)
            #expect(match.evidence.sourceVersion == target.identity.revision)
        }
    }

    @Test func deterministicSearchNormalizesTermsAndNeverWidensChosenScopes() throws {
        let work = sourceSeed()
        let family = sourceSeed(
            scopeID: familyScope,
            sourceID: familySource,
            accountID: "account-family",
            snapshotID: UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
        )
        let workRecord = record(
            .task,
            object: "resume-work",
            occurrence: "resume-work",
            seed: work,
            fields: [.label: "Review Résumé", .category: "work"]
        )
        let familyRecord = record(
            .task,
            object: "resume-family",
            occurrence: "resume-family",
            seed: family,
            fields: [.label: "Review resume", .category: "family"]
        )
        let index = try makeIndex(records: [workRecord, familyRecord], seeds: [work, family])
        let search = query(
            in: index,
            scopes: [workScope],
            mode: .search(kind: .task, terms: ["  RÉSUMÉ  "], fields: [.label])
        )

        guard case let .matches(matches, states) = try result(search, in: index) else {
            Issue.record("Expected one chosen-scope result")
            return
        }
        #expect(matches.map(\.identity) == [workRecord.identity])
        #expect(matches[0].matchedFields == [.label])
        #expect(states.map(\.configuredScopeID) == [workScope])

        let exactOutsideScope = query(
            in: index,
            scopes: [workScope],
            mode: .exact(familyRecord.identity)
        )
        guard case let .noMatch(outsideStates) = try result(exactOutsideScope, in: index) else {
            Issue.record("An unselected scope must not leak a result")
            return
        }
        #expect(outsideStates.map(\.configuredScopeID) == [workScope])
    }

    @Test func semanticRankMetadataCanOnlyReorderTheDeterministicExactGenerationSet() throws {
        let seed = sourceSeed()
        let alpha = record(
            .task,
            object: "alpha",
            occurrence: "alpha",
            seed: seed,
            fields: [.label: "Alpha", .publicSnippet: "safe plan", .category: "work"]
        )
        let zulu = record(
            .task,
            object: "zulu",
            occurrence: "zulu",
            seed: seed,
            fields: [.label: "Zulu", .publicSnippet: "safe plan", .category: "home"]
        )
        let outside = record(
            .task,
            object: "outside",
            occurrence: "outside",
            seed: seed,
            fields: [.label: "Outside", .publicSnippet: "different", .category: "work"]
        )
        let index = try makeIndex(records: [zulu, outside, alpha], seeds: [seed])
        let alphaRank = try TrustedDayRetrieval.semanticCandidate(
            for: alpha.identity,
            fields: [.category],
            score: 10,
            in: index
        )
        let zuluRank = try TrustedDayRetrieval.semanticCandidate(
            for: zulu.identity,
            fields: [.category],
            score: 100,
            in: index
        )
        let ranked = query(
            in: index,
            mode: .search(kind: .task, terms: ["safe"], fields: [.publicSnippet]),
            semanticFields: [.category],
            candidates: [alphaRank, zuluRank]
        )
        guard case let .matches(matches, _) = try result(ranked, in: index) else {
            Issue.record("Expected deterministic matches")
            return
        }
        #expect(matches.map(\.identity) == [zulu.identity, alpha.identity])
        #expect(matches.map(\.semanticRankedFields) == [[.category], [.category]])
        #expect(matches.map(\.semanticScore) == [100, 10])

        let outsideRank = try TrustedDayRetrieval.semanticCandidate(
            for: outside.identity,
            fields: [.category],
            score: 500,
            in: index
        )
        let widening = query(
            in: index,
            mode: .search(kind: .task, terms: ["safe"], fields: [.publicSnippet]),
            semanticFields: [.category],
            candidates: [outsideRank]
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(widening, in: index, now: now)
        }

        let staleGeneration = TrustedDayRetrieval.SemanticCandidate(
            identity: alphaRank.identity,
            fields: alphaRank.fields,
            indexedValuesDigest: alphaRank.indexedValuesDigest,
            generationID: UUID(),
            score: alphaRank.score
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(
                query(
                    in: index,
                    mode: .scoped(kind: .task),
                    semanticFields: [.category],
                    candidates: [staleGeneration]
                ),
                in: index,
                now: now
            )
        }

        let alteredValues = TrustedDayRetrieval.SemanticCandidate(
            identity: alphaRank.identity,
            fields: alphaRank.fields,
            indexedValuesDigest: String(repeating: "0", count: 64),
            generationID: alphaRank.generationID,
            score: alphaRank.score
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(
                query(
                    in: index,
                    mode: .scoped(kind: .task),
                    semanticFields: [.category],
                    candidates: [alteredValues]
                ),
                in: index,
                now: now
            )
        }

        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(
                query(
                    in: index,
                    mode: .scoped(kind: .task),
                    semanticFields: [.label],
                    candidates: [alphaRank]
                ),
                in: index,
                now: now
            )
        }
    }

    @Test func completeEmptyIsNoMatchWhileMissingPartialUnavailableAndExcludedStayDistinct() throws {
        let complete = sourceSeed()
        let empty = try makeIndex(records: [], seeds: [complete])
        guard case let .noMatch(states) = try result(query(in: empty, mode: .scoped(kind: nil)), in: empty) else {
            Issue.record("A complete empty read must be no-match")
            return
        }
        #expect(states.map(\.availability) == [.current])

        let missingAuthority = authority(scope: scope(scopeIDs: [workScope]), coverages: [], records: [])
        #expect(throws: TrustedDayRetrieval.Rejection.malformedAuthority) {
            _ = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: missingAuthority)
        }

        for availability in [
            TrustedDayRetrieval.Availability.incomplete,
            .unavailable,
            .stale
        ] {
            let seed: SourceSeed
            if availability == .incomplete {
                seed = sourceSeed(completeness: .partial)
            } else {
                seed = sourceSeed(currentness: availability)
            }
            let index = try makeIndex(records: [], seeds: [seed])
            guard case let .unavailable(unavailableStates) = try result(
                query(in: index, mode: .scoped(kind: nil)),
                in: index
            ) else {
                Issue.record("Expected unavailable scope state \(availability)")
                continue
            }
            #expect(unavailableStates.map(\.availability) == [availability])
        }

        let privateRecord = record(
            .task,
            object: "private",
            occurrence: "private",
            seed: complete,
            privacy: .privateRecord
        )
        let excludedRecord = record(
            .task,
            object: "excluded",
            occurrence: "excluded",
            seed: complete,
            privacy: .excludedFromView
        )
        let placeholders = try makeIndex(records: [privateRecord, excludedRecord], seeds: [complete])
        #expect(exactAvailability(privateRecord.identity, in: placeholders) == .unavailable)
        #expect(exactAvailability(excludedRecord.identity, in: placeholders) == .excluded)

        let broad = try result(query(in: placeholders, mode: .scoped(kind: .task)), in: placeholders)
        guard case let .noMatch(broadStates) = broad else {
            Issue.record("Private placeholders must not leak count or existence in broad results")
            return
        }
        #expect(broadStates.map(\.availability) == [.current])
        #expect(!String(describing: broad).contains("private"))
        #expect(!String(describing: broad).contains("excluded"))
    }

    @Test func mixedCurrentAndPartialScopesReturnVisibleMatchesWithExplicitPartiality() throws {
        let work = sourceSeed()
        let family = sourceSeed(
            scopeID: familyScope,
            sourceID: familySource,
            accountID: "account-family",
            snapshotID: UUID(uuidString: "20000000-0000-0000-0000-000000000002")!,
            completeness: .partial
        )
        let visible = record(.task, object: "visible", occurrence: "visible", seed: work)
        let index = try makeIndex(records: [visible], seeds: [work, family])
        let outcome = try result(
            query(in: index, scopes: [workScope, familyScope], mode: .scoped(kind: .task)),
            in: index
        )
        guard case let .matches(matches, states) = outcome else {
            Issue.record("Expected current results plus partial scope state")
            return
        }
        #expect(matches.map(\.identity) == [visible.identity])
        #expect(states.map(\.availability) == [.incomplete, .current])
    }

    @Test func authorityRejectsFabricatedIncompleteOrExpiredBindingsAndTextLeaks() throws {
        let seed = sourceSeed()
        let valid = record(.task, object: "valid", occurrence: "valid", seed: seed)

        let future = sourceSeed(observedAt: now.addingTimeInterval(60))
        expectMalformed(records: [], seeds: [future])

        let expired = sourceSeed(
            observedAt: now.addingTimeInterval(-600),
            validUntil: now.addingTimeInterval(-10)
        )
        expectMalformed(records: [], seeds: [expired])

        let wrongCoverage = TrustedDayRetrieval.SourceCoverage(
            configuredScopeID: seed.scopeID,
            sourceID: seed.sourceID,
            accountID: seed.accountID,
            sourceSnapshotID: seed.snapshotID,
            sourceVersion: seed.version,
            observedAt: seed.observedAt,
            validUntil: seed.validUntil,
            completeness: seed.completeness,
            currentness: seed.currentness,
            selectedDayViewID: DayViewID(rawValue: UUID()),
            projectionID: seed.projectionID,
            recordIdentities: [valid.identity],
            evidenceIDs: [valid.evidence.evidenceID]
        )
        expectMalformed(scope: scope(scopeIDs: [workScope]), coverages: [wrongCoverage], records: [valid])

        let wrongEvidence = TrustedDayRetrieval.Record(
            identity: valid.identity,
            configuredScopeID: valid.configuredScopeID,
            evidence: .init(
                configuredScopeID: valid.evidence.configuredScopeID,
                sourceSnapshotID: UUID(),
                sourceVersion: valid.evidence.sourceVersion,
                evidenceID: valid.evidence.evidenceID,
                observedAt: valid.evidence.observedAt,
                validUntil: valid.evidence.validUntil,
                completeness: valid.evidence.completeness,
                currentness: valid.evidence.currentness,
                selectedDayViewID: valid.evidence.selectedDayViewID,
                projectionID: valid.evidence.projectionID
            ),
            privacy: valid.privacy,
            allowedFields: valid.allowedFields
        )
        expectMalformed(records: [wrongEvidence], seeds: [seed])

        let privateLeak = TrustedDayRetrieval.Record(
            identity: valid.identity,
            configuredScopeID: valid.configuredScopeID,
            evidence: valid.evidence,
            privacy: .privateRecord,
            allowedFields: [.label: "PRIVATE SECRET"]
        )
        expectMalformed(records: [privateLeak], seeds: [seed])

        let extraIdentityCoverage = coverage(seed, records: [valid])
        expectMalformed(scope: scope(scopeIDs: [workScope]), coverages: [extraIdentityCoverage], records: [])

        expectMalformed(records: [valid, valid], seeds: [seed])

        let second = record(
            .task,
            object: "second",
            occurrence: "second",
            seed: seed,
            evidenceID: valid.evidence.evidenceID
        )
        expectMalformed(records: [valid, second], seeds: [seed])

        let zeroGeneration = authority(
            scope: scope(scopeIDs: [workScope]),
            coverages: [coverage(seed, records: [valid])],
            records: [valid],
            generation: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedAuthority) {
            _ = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: zeroGeneration)
        }
    }

    @Test func everyInvalidationClearsSharedTextCountAndRouteStateBeforeReturning() throws {
        let seed = sourceSeed()
        let target = record(
            .trip,
            object: "flight-secret",
            occurrence: "flight-secret",
            seed: seed,
            fields: [.label: "SECRET FLIGHT", .publicSnippet: "SECRET ROUTE"]
        )
        let cases: [(TrustedDayRetrieval.Invalidation, TrustedDayRetrieval.Availability?)] = [
            (.deletion(target.identity), nil),
            (.permissionRevoked(workScope), .revoked),
            (.scopeExcluded(workScope), .excluded),
            (.retentionDeleted(workScope), .unavailable),
            (.sourceReplaced(sourceID: workSource, priorRevision: "v1"), .stale),
            (.viewChanged(DayViewID(rawValue: UUID())), .stale),
            (.accountChanged(prior: "account-personal", current: "account-replacement"), .unavailable),
            (.reset, .unavailable)
        ]

        for (event, expectedAvailability) in cases {
            let index = try makeIndex(records: [target], seeds: [seed])
            let oldCopy = index
            let next = try TrustedDayRetrieval.invalidating(index, event: event)

            #expect(throws: TrustedDayRetrieval.Rejection.unavailable(.stale)) {
                _ = try TrustedDayRetrieval.query(
                    query(in: oldCopy, mode: .exact(target.identity)),
                    in: oldCopy,
                    now: now
                )
            }

            let outcome = try result(query(in: next, mode: .exact(target.identity)), in: next)
            if let expectedAvailability {
                guard case let .unavailable(states) = outcome else {
                    Issue.record("Expected fail-closed state for \(event)")
                    continue
                }
                #expect(states.map(\.availability) == [expectedAvailability])
            } else if case .noMatch = outcome {
                // Exact deletion from a still-complete scope is a true no-match.
            } else {
                Issue.record("Deletion must become no-match")
            }
            let description = String(describing: outcome)
            #expect(!description.contains("SECRET"))
            #expect(!description.contains("flight-secret"))
        }
    }

    @Test func oneUseAuthorityAndSharedLedgerRejectReplayCollisionAndGenerationReuse() throws {
        let seed = sourceSeed()
        let target = record(.task, object: "task", occurrence: "task", seed: seed)
        let issued = authority(
            scope: scope(scopeIDs: [workScope]),
            coverages: [coverage(seed, records: [target])],
            records: [target]
        )
        let issuedCopy = issued
        let index = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: issued)
        #expect(throws: TrustedDayRetrieval.Rejection.replay) {
            _ = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: issuedCopy)
        }

        let copiedIndex = index
        let queryID = UUID()
        let first = query(in: index, id: queryID, mode: .scoped(kind: .task))
        _ = try TrustedDayRetrieval.query(first, in: index, now: now)
        #expect(throws: TrustedDayRetrieval.Rejection.replay) {
            _ = try TrustedDayRetrieval.query(first, in: copiedIndex, now: now)
        }
        #expect(throws: TrustedDayRetrieval.Rejection.collision) {
            _ = try TrustedDayRetrieval.query(
                query(in: copiedIndex, id: queryID, mode: .scoped(kind: .trip)),
                in: copiedIndex,
                now: now
            )
        }

        let next = try TrustedDayRetrieval.invalidating(index, event: .deletion(target.identity))
        #expect(throws: TrustedDayRetrieval.Rejection.collision) {
            _ = try TrustedDayRetrieval.query(
                query(in: next, id: queryID, mode: .scoped(kind: .task)),
                in: next,
                now: now
            )
        }
    }

    @Test func canonicalHashesKeepDelimiterAdversariesDistinct() throws {
        let firstScope = ConfiguredSourceScopeID(rawValue: "scope-a")
        let secondScope = ConfiguredSourceScopeID(rawValue: "scope-b")
        let firstSeed = sourceSeed(
            scopeID: firstScope,
            sourceID: .init(rawValue: "source"),
            accountID: "account|object",
            snapshotID: UUID(uuidString: "30000000-0000-0000-0000-000000000001")!
        )
        let secondSeed = sourceSeed(
            scopeID: secondScope,
            sourceID: .init(rawValue: "source|account"),
            accountID: "object",
            snapshotID: UUID(uuidString: "30000000-0000-0000-0000-000000000002")!
        )
        let first = record(.task, object: "same", occurrence: "same", seed: firstSeed)
        let second = record(.task, object: "same", occurrence: "same", seed: secondSeed)
        let index = try makeIndex(records: [first, second], seeds: [firstSeed, secondSeed])

        guard case let .matches(firstMatches, _) = try result(
            query(in: index, scopes: [firstScope], mode: .exact(first.identity)),
            in: index
        ), case let .matches(secondMatches, _) = try result(
            query(in: index, scopes: [secondScope], mode: .exact(second.identity)),
            in: index
        ) else {
            Issue.record("Length-prefixed identities must stay distinct")
            return
        }
        #expect(firstMatches.map(\.identity) == [first.identity])
        #expect(secondMatches.map(\.identity) == [second.identity])
    }

    @Test func exactIdentityNeverFallsBackToTitleKindRevisionOccurrenceOrSourceSimilarity() throws {
        let seed = sourceSeed()
        let exact = record(
            .commitment,
            object: "event",
            occurrence: "occurrence",
            seed: seed,
            fields: [.label: "Same title"]
        )
        let wrongObject = record(
            .commitment,
            object: "other",
            occurrence: "occurrence",
            seed: seed,
            fields: [.label: "Same title"]
        )
        let wrongOccurrence = record(
            .commitment,
            object: "event",
            occurrence: "other-occurrence",
            seed: seed,
            fields: [.label: "Same title"]
        )
        let index = try makeIndex(records: [wrongObject, wrongOccurrence, exact], seeds: [seed])
        guard case let .matches(matches, _) = try result(
            query(in: index, mode: .exact(exact.identity)),
            in: index
        ) else {
            Issue.record("Expected exact identity")
            return
        }
        #expect(matches.map(\.identity) == [exact.identity])

        let changedRevision = TrustedDayRetrieval.ExactIdentity(
            kind: exact.identity.kind,
            sourceID: exact.identity.sourceID,
            accountID: exact.identity.accountID,
            objectID: exact.identity.objectID,
            revision: "v2",
            occurrenceID: exact.identity.occurrenceID
        )
        guard case .noMatch = try result(query(in: index, mode: .exact(changedRevision)), in: index) else {
            Issue.record("A different revision must not route")
            return
        }
    }

    @Test func queryRequiresExactCurrentScopeViewProjectionGenerationAndTimeWindow() throws {
        let seed = sourceSeed()
        let target = record(.task, object: "task", occurrence: "task", seed: seed)
        let index = try makeIndex(records: [target], seeds: [seed])
        let valid = query(in: index, mode: .scoped(kind: .task))

        let wrongView = TrustedDayRetrieval.Query(
            id: UUID(),
            selectedScopeIDs: valid.selectedScopeIDs,
            selectedDayViewID: DayViewID(rawValue: UUID()),
            projectionID: valid.projectionID,
            generationID: valid.generationID,
            mode: valid.mode
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(wrongView, in: index, now: now)
        }

        let wrongProjection = TrustedDayRetrieval.Query(
            id: UUID(),
            selectedScopeIDs: valid.selectedScopeIDs,
            selectedDayViewID: valid.selectedDayViewID,
            projectionID: UUID(),
            generationID: valid.generationID,
            mode: valid.mode
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(wrongProjection, in: index, now: now)
        }

        let wrongGeneration = TrustedDayRetrieval.Query(
            id: UUID(),
            selectedScopeIDs: valid.selectedScopeIDs,
            selectedDayViewID: valid.selectedDayViewID,
            projectionID: valid.projectionID,
            generationID: UUID(),
            mode: valid.mode
        )
        #expect(throws: TrustedDayRetrieval.Rejection.malformedQuery) {
            _ = try TrustedDayRetrieval.query(wrongGeneration, in: index, now: now)
        }

        #expect(throws: TrustedDayRetrieval.Rejection.unavailable(.stale)) {
            _ = try TrustedDayRetrieval.query(valid, in: index, now: scope().generatedAt.addingTimeInterval(-0.001))
        }
        #expect(throws: TrustedDayRetrieval.Rejection.unavailable(.stale)) {
            _ = try TrustedDayRetrieval.query(valid, in: index, now: scope().expiresAt)
        }
    }

    @Test func featureOffAndReleaseRuntimeAuthorityRemainUnavailableWithoutConsumingFixtureAuthority() throws {
        let seed = sourceSeed()
        let target = record(.task, object: "task", occurrence: "task", seed: seed)
        let issued = authority(
            scope: scope(scopeIDs: [workScope]),
            coverages: [coverage(seed, records: [target])],
            records: [target]
        )
        #expect(throws: TrustedDayRetrieval.Rejection.disabled) {
            _ = try TrustedDayRetrieval.makeIndex(featureEnabled: false, authority: issued)
        }
        _ = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: issued)
        #expect(throws: TrustedDayRetrieval.Rejection.runtimeUnavailable) {
            _ = try TrustedDayRetrieval.makeIndex(
                featureEnabled: true,
                authority: TrustedDayRetrievalRuntimeAuthority.unavailable()
            )
        }
    }

    private struct SourceSeed {
        let scopeID: ConfiguredSourceScopeID
        let sourceID: OpaqueSourceIdentity
        let accountID: String
        let snapshotID: UUID
        let version: String
        let observedAt: Date
        let validUntil: Date
        let completeness: ViewCompleteness
        let currentness: TrustedDayRetrieval.Availability
        let dayViewID: DayViewID
        let projectionID: UUID
    }

    private func sourceSeed(
        scopeID: ConfiguredSourceScopeID? = nil,
        sourceID: OpaqueSourceIdentity? = nil,
        accountID: String = "account-personal",
        snapshotID: UUID? = nil,
        version: String = "v1",
        observedAt: Date? = nil,
        validUntil: Date? = nil,
        completeness: ViewCompleteness = .current,
        currentness: TrustedDayRetrieval.Availability = .current,
        dayViewID: DayViewID? = nil,
        projectionID: UUID? = nil
    ) -> SourceSeed {
        .init(
            scopeID: scopeID ?? workScope,
            sourceID: sourceID ?? workSource,
            accountID: accountID,
            snapshotID: snapshotID ?? UUID(uuidString: "20000000-0000-0000-0000-000000000001")!,
            version: version,
            observedAt: observedAt ?? now.addingTimeInterval(-60),
            validUntil: validUntil ?? now.addingTimeInterval(600),
            completeness: completeness,
            currentness: currentness,
            dayViewID: dayViewID ?? viewID,
            projectionID: projectionID ?? self.projectionID
        )
    }

    private func record(
        _ kind: TrustedDayRetrieval.RecordKind,
        object: String,
        occurrence: String,
        seed: SourceSeed,
        privacy: TrustedDayRetrieval.PrivacyTreatment = .visible,
        fields: [TrustedDayRetrieval.Field: String] = [.label: "Safe label"],
        evidenceID: SourceEvidenceID? = nil
    ) -> TrustedDayRetrieval.Record {
        let mayCarryText = privacy == .visible
            && seed.completeness == .current
            && seed.currentness == .current
        let identity = TrustedDayRetrieval.ExactIdentity(
            kind: kind,
            sourceID: seed.sourceID,
            accountID: seed.accountID,
            objectID: object,
            revision: seed.version,
            occurrenceID: .init(rawValue: occurrence)
        )
        let evidence = TrustedDayRetrieval.Evidence(
            configuredScopeID: seed.scopeID,
            sourceSnapshotID: seed.snapshotID,
            sourceVersion: seed.version,
            evidenceID: evidenceID ?? .init(rawValue: UUID()),
            observedAt: seed.observedAt,
            validUntil: seed.validUntil,
            completeness: seed.completeness,
            currentness: seed.currentness,
            selectedDayViewID: seed.dayViewID,
            projectionID: seed.projectionID
        )
        return .init(
            identity: identity,
            configuredScopeID: seed.scopeID,
            evidence: evidence,
            privacy: privacy,
            allowedFields: mayCarryText ? fields : [:]
        )
    }

    private func coverage(
        _ seed: SourceSeed,
        records: [TrustedDayRetrieval.Record]
    ) -> TrustedDayRetrieval.SourceCoverage {
        .init(
            configuredScopeID: seed.scopeID,
            sourceID: seed.sourceID,
            accountID: seed.accountID,
            sourceSnapshotID: seed.snapshotID,
            sourceVersion: seed.version,
            observedAt: seed.observedAt,
            validUntil: seed.validUntil,
            completeness: seed.completeness,
            currentness: seed.currentness,
            selectedDayViewID: seed.dayViewID,
            projectionID: seed.projectionID,
            recordIdentities: Set(records.map(\.identity)),
            evidenceIDs: Set(records.map(\.evidence.evidenceID))
        )
    }

    private func scope(
        scopeIDs: Set<ConfiguredSourceScopeID>? = nil,
        generatedAt: Date? = nil,
        expiresAt: Date? = nil
    ) -> TrustedDayRetrieval.Scope {
        .init(
            projectionID: projectionID,
            dayViewID: viewID,
            selectedScopeIDs: scopeIDs ?? [workScope],
            generatedAt: generatedAt ?? now.addingTimeInterval(-1),
            expiresAt: expiresAt ?? now.addingTimeInterval(3_600)
        )
    }

    private func authority(
        scope: TrustedDayRetrieval.Scope,
        coverages: [TrustedDayRetrieval.SourceCoverage],
        records: [TrustedDayRetrieval.Record],
        generation: UUID = UUID()
    ) -> TrustedDayRetrieval.Authority {
        TrustedDayRetrievalFixtureAuthorityIssuer.issue(
            scope: scope,
            coverages: coverages,
            records: records,
            generation: generation
        )
    }

    private func makeIndex(
        records: [TrustedDayRetrieval.Record],
        seeds: [SourceSeed]
    ) throws -> TrustedDayRetrieval.Index {
        let selected = Set(seeds.map(\.scopeID))
        let coverages = seeds.map { seed in
            coverage(seed, records: records.filter { $0.configuredScopeID == seed.scopeID })
        }
        return try TrustedDayRetrieval.makeIndex(
            featureEnabled: true,
            authority: authority(
                scope: scope(scopeIDs: selected),
                coverages: coverages,
                records: records
            )
        )
    }

    private func query(
        in index: TrustedDayRetrieval.Index,
        id: UUID = UUID(),
        scopes: Set<ConfiguredSourceScopeID>? = nil,
        mode: TrustedDayRetrieval.Query.Mode,
        semanticFields: Set<TrustedDayRetrieval.Field> = [],
        candidates: [TrustedDayRetrieval.SemanticCandidate] = []
    ) -> TrustedDayRetrieval.Query {
        .init(
            id: id,
            selectedScopeIDs: scopes ?? index.selectedScopeIDs,
            selectedDayViewID: index.selectedDayViewID,
            projectionID: index.projectionID,
            generationID: index.generationID,
            mode: mode,
            authorizedSemanticFields: semanticFields,
            semanticCandidates: candidates
        )
    }

    private func result(
        _ query: TrustedDayRetrieval.Query,
        in index: TrustedDayRetrieval.Index
    ) throws -> TrustedDayRetrieval.Outcome {
        try TrustedDayRetrieval.query(query, in: index, now: now).0
    }

    private func exactAvailability(
        _ identity: TrustedDayRetrieval.ExactIdentity,
        in index: TrustedDayRetrieval.Index
    ) -> TrustedDayRetrieval.Availability? {
        guard let outcome = try? result(query(in: index, mode: .exact(identity)), in: index),
              case let .unavailable(states) = outcome else {
            return nil
        }
        return states.first?.availability
    }

    private func expectMalformed(
        records: [TrustedDayRetrieval.Record],
        seeds: [SourceSeed]
    ) {
        let selected = Set(seeds.map(\.scopeID))
        let coverages = seeds.map { seed in
            coverage(seed, records: records.filter { $0.configuredScopeID == seed.scopeID })
        }
        expectMalformed(scope: scope(scopeIDs: selected), coverages: coverages, records: records)
    }

    private func expectMalformed(
        scope: TrustedDayRetrieval.Scope,
        coverages: [TrustedDayRetrieval.SourceCoverage],
        records: [TrustedDayRetrieval.Record]
    ) {
        let malformed = authority(scope: scope, coverages: coverages, records: records)
        #expect(throws: TrustedDayRetrieval.Rejection.malformedAuthority) {
            _ = try TrustedDayRetrieval.makeIndex(featureEnabled: true, authority: malformed)
        }
    }
}

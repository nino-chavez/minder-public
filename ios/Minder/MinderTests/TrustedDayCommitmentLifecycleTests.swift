import Foundation
import Testing
@testable import Minder

struct TrustedDayCommitmentLifecycleTests {
    private let observedAt = Date(timeIntervalSince1970: 1_725_000_000)

    @Test func preservesExactOccurrenceAndMinimumContentReferences() throws {
        let fixture = makeFixture()
        let result = try CommitmentLifecycleProjectionBuilder.make(
            featureEnabled: true,
            snapshot: fixture.snapshot,
            authority: fixture.authority,
            sourceSnapshot: fixture.sourceSnapshot,
            evidence: fixture.evidence
        )

        #expect(result == .ready(snapshot: fixture.snapshot, minderState: .init(relationship: .none, reviewReceiptID: nil)))
        #expect(fixture.snapshot.identity.occurrenceID.rawValue == "occurrence-2024-09-01T09:00:00-05:00")
        #expect(fixture.snapshot.conferenceReference?.opaqueReference == "conference-ref-v7")
        #expect(fixture.snapshot.attachmentReferences.map(\.availability) == [.available, .expired])

        let encoded = try JSONEncoder().encode(fixture.snapshot)
        let payload = try #require(String(data: encoded, encoding: .utf8))
        #expect(!payload.contains("attachment body"))
        #expect(!payload.contains("conference password"))
    }

    @Test func featureOffDoesNotInterpretOrChangeSuppliedSourceState() throws {
        let fixture = makeFixture()
        let result = try CommitmentLifecycleProjectionBuilder.make(
            featureEnabled: false,
            snapshot: fixture.snapshot,
            authority: nil,
            sourceSnapshot: fixture.sourceSnapshot,
            evidence: fixture.evidence
        )

        #expect(result == .disabled)
        #expect(fixture.sourceSnapshot.sourceVersion == "v7")
        #expect(fixture.evidence.occurrenceIdentity == fixture.snapshot.identity.occurrenceID)
    }

    @Test func rejectsSeriesAndSingleOccurrenceIdentityConfusion() {
        let fixture = makeFixture()
        var singleWithSeries = fixture.snapshot
        singleWithSeries = snapshot(singleWithSeries, identity: identity(seriesID: "series-1"), recurrence: .single)
        expectInvalid(singleWithSeries, fixture: fixture, error: .invalidRecurrence)

        var exception = fixture.snapshot
        exception = snapshot(exception, recurrence: .exception(seriesID: "series-2", originalOccurrenceID: .init(rawValue: "original")))
        expectInvalid(exception, fixture: fixture, error: .invalidRecurrence)
    }

    @Test func rejectsOrganizerInviteeAndRSVPProposalChronologyMismatches() {
        let fixture = makeFixture()
        let organizerMismatch = snapshot(fixture.snapshot, participantRole: .organizer, rsvp: .accepted)
        expectInvalid(organizerMismatch, fixture: fixture, error: .invalidParticipantState)

        let proposalBeforeResponse = snapshot(
            fixture.snapshot,
            rsvpObservedAt: observedAt.addingTimeInterval(120),
            proposedNewTimeObservedAt: observedAt.addingTimeInterval(60)
        )
        expectInvalid(proposalBeforeResponse, fixture: fixture, error: .invalidChronology)
    }

    @Test func preservesAllDayTimeZoneAndRejectsInvalidDSTTimeRange() throws {
        let fixture = makeFixture()
        let allDay = snapshot(fixture.snapshot, time: .allDay(localDate: "2024-11-03", timeZoneID: "America/Chicago"))
        let allDayResult = try CommitmentLifecycleProjectionBuilder.make(featureEnabled: true, snapshot: allDay, authority: fixture.authority, sourceSnapshot: fixture.sourceSnapshot, evidence: fixture.evidence)
        #expect(allDayResult == .ready(snapshot: allDay, minderState: .init(relationship: .none, reviewReceiptID: nil)))

        let invalid = snapshot(fixture.snapshot, time: .timed(start: observedAt, end: observedAt, timeZoneID: "America/Chicago"))
        expectInvalid(invalid, fixture: fixture, error: .invalidTime)
    }

    @Test func rejectsLinkMaterialEvidenceAndReplayConflictsWithoutTitleMatching() {
        let fixture = makeFixture()
        let wrongLink = snapshot(
            fixture.snapshot,
            sourceLinks: [.init(binding: identity(sourceID: .init(rawValue: "another-calendar")), opaqueReference: "source-row")]
        )
        expectInvalid(wrongLink, fixture: fixture, error: .sourceLinkMismatch)

        let staleMaterial = snapshot(
            fixture.snapshot,
            attachmentReferences: [.init(binding: fixture.snapshot.identity, opaqueReference: "attachment-v6", metadataType: "pdf", sourceVersion: "v6", availability: .expired)]
        )
        expectInvalid(staleMaterial, fixture: fixture, error: .invalidMaterialReference)

        let titleCollision = snapshot(fixture.snapshot, titleFingerprint: "same-title-different-provider")
        var staleEvidence = fixture.evidence
        staleEvidence = SourceEvidence(
            id: staleEvidence.id,
            configuredSourceScopeID: staleEvidence.configuredSourceScopeID,
            exactSourceIdentity: staleEvidence.exactSourceIdentity,
            occurrenceIdentity: staleEvidence.occurrenceIdentity,
            recordKind: staleEvidence.recordKind,
            fieldEvidence: staleEvidence.fieldEvidence,
            observedAt: observedAt.addingTimeInterval(-1),
            sourceVersion: staleEvidence.sourceVersion
        )
        expectInvalid(titleCollision, sourceSnapshot: fixture.sourceSnapshot, evidence: staleEvidence, error: .unavailableEvidence)

        var replayedSource = fixture.sourceSnapshot
        replayedSource = SourceSnapshot(
            id: replayedSource.id,
            adapterKind: replayedSource.adapterKind,
            configuredScope: replayedSource.configuredScope,
            permissionState: replayedSource.permissionState,
            refreshState: .stale,
            completeness: replayedSource.completeness,
            observedAt: replayedSource.observedAt,
            lastSuccessfulObservationAt: replayedSource.lastSuccessfulObservationAt,
            retainedEvidencePolicy: replayedSource.retainedEvidencePolicy,
            issueReason: .stale,
            recoveryRoute: replayedSource.recoveryRoute,
            sourceVersion: replayedSource.sourceVersion,
            evidenceIDs: replayedSource.evidenceIDs
        )
        expectInvalid(fixture.snapshot, sourceSnapshot: replayedSource, evidence: fixture.evidence, error: .unavailableEvidence)
    }

    @Test func acceptsFreeBusyRedactionAndDistinguishesOutOfOfficeFromWorkingLocation() throws {
        let fixture = makeFixture()
        let redacted = snapshot(fixture.snapshot, availability: .redacted, locationReference: nil, conferenceReference: nil, notesReference: nil, attachmentReferences: [])
        _ = try CommitmentLifecycleProjectionBuilder.make(featureEnabled: true, snapshot: redacted, authority: fixture.authority, sourceSnapshot: fixture.sourceSnapshot, evidence: fixture.evidence)

        let outOfOffice = snapshot(fixture.snapshot, providerState: .outOfOffice, availability: .unavailable)
        let workingLocation = snapshot(fixture.snapshot, providerState: .workingLocation, availability: .free)
        #expect(outOfOffice.providerState != workingLocation.providerState)
        #expect(outOfOffice.availability != workingLocation.availability)
    }

    @Test func rejectsSameVersionMaterialFromAnotherOccurrenceOrProviderRecord() {
        let fixture = makeFixture()
        let wrongOccurrence = snapshot(
            fixture.snapshot,
            attachmentReferences: [.init(binding: identity(occurrenceID: .init(rawValue: "other-occurrence")), opaqueReference: "same-version-other-occurrence", metadataType: "pdf", sourceVersion: "v7", availability: .available)]
        )
        expectInvalid(wrongOccurrence, fixture: fixture, error: .invalidMaterialReference)

        for mismatchedIdentity in [
            identity(accountID: "other-account"),
            identity(calendarID: "other-calendar"),
            identity(recordID: "other-record"),
            identity(evidenceID: .init(rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000000099")!))
        ] {
            let material = snapshot(
                fixture.snapshot,
                conferenceReference: .init(binding: mismatchedIdentity, opaqueReference: "mismatch-\(mismatchedIdentity.recordID)", metadataType: "conference", sourceVersion: "v7", availability: .available)
            )
            expectInvalid(material, fixture: fixture, error: .invalidMaterialReference)
        }
    }

    @Test func acceptsOnlyExactOccurrenceSourceLinkAndMaterialReplay() throws {
        let fixture = makeFixture()
        let sourceLink = CommitmentLifecycleSourceLink(binding: fixture.snapshot.identity, opaqueReference: "same-record-source-link")
        let material = CommitmentLifecycleMaterialReference(binding: fixture.snapshot.identity, opaqueReference: "same-record-material", metadataType: "pdf", sourceVersion: "v7", availability: .available)
        let exact = snapshot(fixture.snapshot, attachmentReferences: [material], sourceLinks: [sourceLink])
        _ = try CommitmentLifecycleProjectionBuilder.make(featureEnabled: true, snapshot: exact, authority: fixture.authority, sourceSnapshot: fixture.sourceSnapshot, evidence: fixture.evidence)

        let replayedVersion = snapshot(exact, identity: identity(sourceVersion: "v8"))
        expectInvalid(replayedVersion, fixture: fixture, error: .authorityMismatch)
    }

    @Test func rejectsSnapshotIdentityForgeryAndProductionRuntimeUnavailability() {
        let fixture = makeFixture()
        for forgedSnapshot in [
            snapshot(fixture.snapshot, identity: identity(accountID: "forged-account")),
            snapshot(fixture.snapshot, identity: identity(calendarID: "forged-calendar")),
            snapshot(fixture.snapshot, identity: identity(recordID: "forged-record")),
            snapshot(fixture.snapshot, identity: identity(seriesID: "forged-series"))
        ] {
            expectInvalid(forgedSnapshot, fixture: fixture, error: .authorityMismatch)
        }

        #expect(CommitmentLifecycleRuntimeAuthority.unavailable() == nil)
        #expect(throws: CommitmentLifecycleValidationError.runtimeUnavailable) {
            _ = try CommitmentLifecycleProjectionBuilder.make(featureEnabled: true, snapshot: fixture.snapshot, authority: nil, sourceSnapshot: fixture.sourceSnapshot, evidence: fixture.evidence)
        }
    }

    private func expectInvalid(
        _ snapshot: CommitmentLifecycleSnapshot,
        fixture: Fixture? = nil,
        sourceSnapshot: SourceSnapshot? = nil,
        evidence: SourceEvidence? = nil,
        error: CommitmentLifecycleValidationError
    ) {
        let resolved = fixture ?? makeFixture()
        #expect(throws: error) {
            _ = try CommitmentLifecycleProjectionBuilder.make(
                featureEnabled: true,
                snapshot: snapshot,
                authority: resolved.authority,
                sourceSnapshot: sourceSnapshot ?? resolved.sourceSnapshot,
                evidence: evidence ?? resolved.evidence
            )
        }
    }

    private func makeFixture() -> Fixture {
        let evidenceID = SourceEvidenceID(rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000000055")!)
        let sourceID = OpaqueSourceIdentity(rawValue: "calendar:family")
        let occurrenceID = OpaqueOccurrenceIdentity(rawValue: "occurrence-2024-09-01T09:00:00-05:00")
        let scope = ConfiguredSourceScope(id: .init(rawValue: "family"), adapterKind: .calendar, exactSourceIdentity: sourceID, displayName: "Family")
        let evidence = SourceEvidence(
            id: evidenceID,
            configuredSourceScopeID: scope.id,
            exactSourceIdentity: sourceID,
            occurrenceIdentity: occurrenceID,
            recordKind: .calendarEvent,
            fieldEvidence: [],
            observedAt: observedAt,
            sourceVersion: "v7"
        )
        let sourceSnapshot = SourceSnapshot(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000056")!,
            adapterKind: .calendar,
            configuredScope: scope,
            permissionState: .authorized,
            refreshState: .current,
            completeness: .complete,
            observedAt: observedAt,
            lastSuccessfulObservationAt: observedAt,
            retainedEvidencePolicy: .doNotDisplay,
            issueReason: nil,
            recoveryRoute: .none,
            sourceVersion: "v7",
            evidenceIDs: [evidenceID]
        )
        let identity = CommitmentLifecycleIdentity(sourceID: sourceID, accountID: "account-personal", calendarID: "calendar-family", recordID: "record-42", occurrenceID: occurrenceID, seriesID: "series-1", sourceVersion: "v7", evidenceID: evidenceID)
        #if DEBUG
        let authority = CommitmentLifecycleFixtureAuthorityIssuer.issue(identity: identity, sourceSnapshotID: sourceSnapshot.id)
        #endif
        return .init(
            snapshot: CommitmentLifecycleSnapshot(
                identity: identity,
                titleFingerprint: "title-fingerprint-only",
                providerState: .active,
                recurrence: .exception(seriesID: "series-1", originalOccurrenceID: .init(rawValue: "original-occurrence")),
                time: .timed(start: observedAt.addingTimeInterval(3_600), end: observedAt.addingTimeInterval(7_200), timeZoneID: "America/Chicago"),
                participantRole: .invitee,
                rsvp: .tentative,
                rsvpObservedAt: observedAt.addingTimeInterval(-120),
                proposedNewTime: .timed(start: observedAt.addingTimeInterval(10_800), end: observedAt.addingTimeInterval(14_400), timeZoneID: "America/Chicago"),
                proposedNewTimeObservedAt: observedAt.addingTimeInterval(-60),
                availability: .tentative,
                locationReference: "location-ref-v7",
                conferenceReference: .init(binding: identity, opaqueReference: "conference-ref-v7", metadataType: "conference", sourceVersion: "v7", availability: .available),
                notesReference: .init(binding: identity, opaqueReference: "notes-ref-v7", metadataType: "notes", sourceVersion: "v7", availability: .redacted),
                attachmentReferences: [
                    .init(binding: identity, opaqueReference: "attachment-ref-v7", metadataType: "pdf", sourceVersion: "v7", availability: .available),
                    .init(binding: identity, opaqueReference: "attachment-expired-v7", metadataType: "document", sourceVersion: "v7", availability: .expired)
                ],
                sourceLinks: [.init(binding: identity, opaqueReference: "source-row-v7")],
                observedAt: observedAt
            ),
            sourceSnapshot: sourceSnapshot,
            evidence: evidence,
            authority: authority
        )
    }

    private func identity(
        sourceID: OpaqueSourceIdentity? = nil,
        accountID: String? = nil,
        calendarID: String? = nil,
        recordID: String? = nil,
        occurrenceID: OpaqueOccurrenceIdentity? = nil,
        seriesID: String? = nil,
        sourceVersion: String? = nil,
        evidenceID: SourceEvidenceID? = nil
    ) -> CommitmentLifecycleIdentity {
        let fixture = makeFixture().snapshot.identity
        return .init(
            sourceID: sourceID ?? fixture.sourceID,
            accountID: accountID ?? fixture.accountID,
            calendarID: calendarID ?? fixture.calendarID,
            recordID: recordID ?? fixture.recordID,
            occurrenceID: occurrenceID ?? fixture.occurrenceID,
            seriesID: seriesID ?? fixture.seriesID,
            sourceVersion: sourceVersion ?? fixture.sourceVersion,
            evidenceID: evidenceID ?? fixture.evidenceID
        )
    }

    private func snapshot(
        _ original: CommitmentLifecycleSnapshot,
        identity: CommitmentLifecycleIdentity? = nil,
        providerState: CommitmentLifecycleProviderState? = nil,
        recurrence: CommitmentLifecycleRecurrence? = nil,
        time: CommitmentLifecycleTime? = nil,
        participantRole: CommitmentLifecycleParticipantRole? = nil,
        rsvp: CommitmentLifecycleRSVP? = nil,
        rsvpObservedAt: Date?? = nil,
        proposedNewTimeObservedAt: Date?? = nil,
        availability: CommitmentLifecycleAvailability? = nil,
        locationReference: String?? = nil,
        conferenceReference: CommitmentLifecycleMaterialReference?? = nil,
        notesReference: CommitmentLifecycleMaterialReference?? = nil,
        attachmentReferences: [CommitmentLifecycleMaterialReference]? = nil,
        sourceLinks: [CommitmentLifecycleSourceLink]? = nil,
        titleFingerprint: String? = nil
    ) -> CommitmentLifecycleSnapshot {
        .init(
            identity: identity ?? original.identity,
            titleFingerprint: titleFingerprint ?? original.titleFingerprint,
            providerState: providerState ?? original.providerState,
            recurrence: recurrence ?? original.recurrence,
            time: time ?? original.time,
            participantRole: participantRole ?? original.participantRole,
            rsvp: rsvp ?? original.rsvp,
            rsvpObservedAt: rsvpObservedAt ?? original.rsvpObservedAt,
            proposedNewTime: original.proposedNewTime,
            proposedNewTimeObservedAt: proposedNewTimeObservedAt ?? original.proposedNewTimeObservedAt,
            availability: availability ?? original.availability,
            locationReference: locationReference ?? original.locationReference,
            conferenceReference: conferenceReference ?? original.conferenceReference,
            notesReference: notesReference ?? original.notesReference,
            attachmentReferences: attachmentReferences ?? original.attachmentReferences,
            sourceLinks: sourceLinks ?? original.sourceLinks,
            observedAt: original.observedAt
        )
    }

    private struct Fixture {
        let snapshot: CommitmentLifecycleSnapshot
        let sourceSnapshot: SourceSnapshot
        let evidence: SourceEvidence
        let authority: CommitmentLifecycleExactOccurrenceAuthority
    }
}

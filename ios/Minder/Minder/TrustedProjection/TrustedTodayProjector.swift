import Foundation

/// Feature-off composition boundary for the existing Today surface. It selects
/// configured sources before relationship presentation and never writes a source.
struct TrustedTodayProjector {
    struct SourceInput {
        let snapshot: SourceSnapshot
        let evidence: [SourceEvidence]
        let records: [Record]
    }

    struct Record {
        let item: TodayCardItem
        let evidenceID: SourceEvidenceID?
        let configuredSourceScopeID: ConfiguredSourceScopeID
        let person: String?
        let category: String?
        let kind: SourceRecordKind

        init(item: TodayCardItem, evidenceID: SourceEvidenceID?, configuredSourceScopeID: ConfiguredSourceScopeID, person: String? = nil, category: String? = nil, kind: SourceRecordKind) {
            self.item = item
            self.evidenceID = evidenceID
            self.configuredSourceScopeID = configuredSourceScopeID
            self.person = person
            self.category = category
            self.kind = kind
        }
    }

    /// Minder-owned tasks and unscheduled records are intentionally outside a
    /// source Day view. They remain visible unless a later frozen contract says otherwise.
    struct OwnedRecord {
        let item: TodayCardItem
        let person: String?
        let category: String?
        let kind: SourceRecordKind
    }

    struct RelationshipInput {
        let id: UUID
        let memberEvidenceIDs: [SourceEvidenceID]
        let policyInput: RelationshipPolicy.Input
    }

    struct Input {
        let configuredSources: [ConfiguredSourceScope]
        let activeDayView: DayView
        let temporaryFilters: TrustedDayTemporaryFilters
        let sourceInputs: [SourceInput]
        let ownedRecords: [OwnedRecord]
        let relationships: [RelationshipInput]
        let readinessPlans: [TravelReadinessPlan]
        /// Stable identity supplied by the projection owner; never generated during projection.
        let projectionID: UUID
        let now: Date
        /// Runtime-issued authority; callers outside the runtime cannot mint it.
        let freshnessReceipt: TrustedDayTodayRuntime.ValidatedFreshness?

        init(
            configuredSources: [ConfiguredSourceScope],
            activeDayView: DayView,
            temporaryFilters: TrustedDayTemporaryFilters,
            sourceInputs: [SourceInput],
            ownedRecords: [OwnedRecord],
            relationships: [RelationshipInput],
            readinessPlans: [TravelReadinessPlan],
            projectionID: UUID,
            now: Date,
            freshnessReceipt: TrustedDayTodayRuntime.ValidatedFreshness? = nil
        ) {
            self.configuredSources = configuredSources
            self.activeDayView = activeDayView
            self.temporaryFilters = temporaryFilters
            self.sourceInputs = sourceInputs
            self.ownedRecords = ownedRecords
            self.relationships = relationships
            self.readinessPlans = readinessPlans
            self.projectionID = projectionID
            self.now = now
            self.freshnessReceipt = freshnessReceipt
        }
    }

    struct PresentedMember {
        let item: TodayCardItem
        let evidenceID: SourceEvidenceID?

        fileprivate init(item: TodayCardItem, evidenceID: SourceEvidenceID?) {
            self.item = item
            self.evidenceID = evidenceID
        }
    }

    struct Card {
        let primary: TodayCardItem
        /// Exact source rows represented by this visible card. A together card
        /// keeps every contributing row so Today can preserve source filters,
        /// provenance, review targets, and travel guidance without re-running a
        /// second duplicate detector. Distinct-row presentations keep only the
        /// row they visibly represent.
        let presentedMembers: [PresentedMember]
        let memberEvidenceIDs: [SourceEvidenceID]
        let relationshipPresentation: RelationshipPolicy.Presentation?

        var memberItems: [TodayCardItem] { presentedMembers.map(\.item) }
        var isInformational: Bool { !primary.canLeadToday }

        fileprivate init(
            primary: TodayCardItem,
            presentedMembers: [PresentedMember],
            memberEvidenceIDs: [SourceEvidenceID],
            relationshipPresentation: RelationshipPolicy.Presentation?
        ) {
            self.primary = primary
            self.presentedMembers = presentedMembers
            self.memberEvidenceIDs = memberEvidenceIDs
            self.relationshipPresentation = relationshipPresentation
        }
    }

    struct Result {
        let cards: [Card]
        let projection: TrustedProjection
        let readinessPlans: [TravelReadinessPlan]

        /// The integration seam feeds the existing hierarchy rather than rendering another list.
        var timelineItems: [TodayCardItem] { cards.map(\.primary) }
        var priorityTimelineItems: [TodayCardItem] { cards.map(\.primary).filter(\.canLeadToday) }
        var informationalTimelineItems: [TodayCardItem] { cards.map(\.primary).filter { !$0.canLeadToday } }
    }

    static func project(_ input: Input) -> Result {
        let configuredSourceGroups = Dictionary(grouping: input.configuredSources, by: \.id)
        let configuredSources = stableUniqueSources(input.configuredSources)
        let configuredIDs = Set(configuredSources.map(\.id))
        let validDayView = isValidDayView(input.activeDayView, configured: configuredIDs)
        let includedIDs = validDayView ? membershipIDs(for: input.activeDayView, configured: configuredIDs) : []
        let inputsByID = Dictionary(grouping: input.sourceInputs.filter { configuredIDs.contains($0.snapshot.configuredScope.id) }, by: { $0.snapshot.configuredScope.id })
        let boundInputs = configuredSources.compactMap { source -> SourceInput? in
            guard configuredSourceGroups[source.id]?.count == 1,
                  let candidates = inputsByID[source.id], candidates.count == 1,
                  isBound(candidates[0], to: source, at: input.now) else { return nil }
            return candidates[0]
        }
        let collidingEvidenceSourceIDs = sourceIDsWithCollidingEvidence(in: boundInputs)
        let validInputs = boundInputs.filter { !collidingEvidenceSourceIDs.contains($0.snapshot.configuredScope.id) }
        let invalidInputIDs = configuredIDs.subtracting(Set(validInputs.map { $0.snapshot.configuredScope.id }))
        let included = validInputs.filter { includedIDs.contains($0.snapshot.configuredScope.id) }
        let displayableIncluded = included.filter { canDisplayCurrentRecords($0.snapshot) }
        let boundedRecords = Dictionary(uniqueKeysWithValues: validInputs.map { source in
            (source.snapshot.configuredScope.id, source.records.filter { isBound($0, to: source) })
        })
        let sourceRecords = displayableIncluded.flatMap { source in
            boundedRecords[source.snapshot.configuredScope.id, default: []]
                .filter { matches($0, filters: input.temporaryFilters) }
        }
        let ownedCandidates = input.ownedRecords
            .filter(isBound)
            .filter { isAlwaysReachable($0) || matches($0, filters: input.temporaryFilters) }
        let owned = uniquelyBoundOwnedRecords(ownedCandidates, excluding: Set(sourceRecords.map { $0.item.id }))
        let visibleEvidence = Dictionary(uniqueKeysWithValues: displayableIncluded.flatMap(\.evidence).map { ($0.id, $0) })
        let activeRelationships = input.relationships.compactMap { relationship -> RelationshipInput? in
            guard isBound(relationship, to: visibleEvidence),
                  Set(relationship.memberEvidenceIDs).isSubset(of: Set(sourceRecords.compactMap(\.evidenceID))) else { return nil }
            return normalized(relationship, now: input.now)
        }
        let ambiguousRelationshipIDs = ambiguousIDs(in: activeRelationships)
        let safeRelationships = activeRelationships.filter { !ambiguousRelationshipIDs.contains($0.id) }
        let composedCards = relationshipCards(sourceRecords: sourceRecords, ownedRecords: owned, relationships: safeRelationships)
        let collidingCardItemIDs = Set(Dictionary(grouping: composedCards, by: { $0.primary.id })
            .filter { $0.value.count > 1 }
            .map(\.key))
        let cards = composedCards.filter { !collidingCardItemIDs.contains($0.primary.id) }
        let collisionSourceIDs = Set(sourceRecords
            .filter { collidingCardItemIDs.contains($0.item.id) }
            .map(\.configuredSourceScopeID))
        let invalidIDs = invalidInputIDs.union(collisionSourceIDs)
        let visibleCardEvidenceIDs = Set(cards.flatMap(\.memberEvidenceIDs))
        let presentedRelationships = safeRelationships.filter {
            Set($0.memberEvidenceIDs).isSubset(of: visibleCardEvidenceIDs)
        }
        let visibleAmbiguousRelationshipIDs = ambiguousRelationshipIDs.filter { id in
            activeRelationships.first(where: { $0.id == id })
                .map { Set($0.memberEvidenceIDs).isSubset(of: visibleCardEvidenceIDs) } == true
        }
        let presentedEvidence = visibleEvidence.filter { visibleCardEvidenceIDs.contains($0.key) }
        var sourceStatuses: [ProjectedSourceStatus] = []
        for source in configuredSources {
            if let input = validInputs.first(where: { $0.snapshot.configuredScope.id == source.id }) {
                sourceStatuses.append(status(from: input))
            } else {
                sourceStatuses.append(missingStatus(for: source))
            }
        }
        var includedStatuses: [ProjectedSourceStatus] = []
        for input in included {
            includedStatuses.append(status(from: input))
        }
        let viewCompleteness: ViewCompleteness = validDayView && !includedIDs.isEmpty && invalidIDs.isDisjoint(with: includedIDs) && includedStatuses.allSatisfy(isUsable) ? .current : .partial
        let safetyCoverage: SafetyCoverage = invalidIDs.isEmpty && sourceStatuses.allSatisfy(isUsable) ? .complete : .limited
        let crossViewConflictDisclosures = crossViewConflictDisclosures(
            activeDayView: input.activeDayView,
            validDayView: validDayView,
            includedIDs: includedIDs,
            temporaryFilters: input.temporaryFilters,
            safetyCoverage: safetyCoverage,
            sourceInputs: validInputs,
            boundedRecords: boundedRecords,
            visibleRecords: sourceRecords,
            relationships: input.relationships,
            now: input.now
        )
        let includedSnapshots = included.map { $0.snapshot.id }.sorted { $0.uuidString < $1.uuidString }
        let projection = TrustedProjection(
            id: input.projectionID,
            dayViewID: input.activeDayView.id,
            includedSnapshotIDs: includedSnapshots,
            sourceStatuses: sourceStatuses,
            relationshipIDs: presentedRelationships.map(\.id).sorted { $0.uuidString < $1.uuidString },
            visibleEvidenceIDs: uniqueEvidenceIDs(Array(visibleCardEvidenceIDs)),
            excludedSourceCount: max(0, configuredSources.count - includedIDs.count),
            affectedItemCount: affectedCount(viewComplete: validDayView && !includedIDs.isEmpty && invalidIDs.isDisjoint(with: includedIDs) && includedStatuses.allSatisfy(isUsable), safetyComplete: invalidIDs.isEmpty && sourceStatuses.allSatisfy(isUsable), boundedRecords: boundedRecords, includedIDs: includedIDs),
            crossViewConflictDisclosures: crossViewConflictDisclosures,
            unresolvedRelationshipIDs: unresolvedIDs(presentedRelationships, additionally: visibleAmbiguousRelationshipIDs),
            viewCompleteness: viewCompleteness,
            safetyCoverage: safetyCoverage,
            generatedAt: input.now,
            expiresAt: input.freshnessReceipt?.validUntil
        )
        let readiness = input.readinessPlans.filter { plan in
            isBound(plan, to: presentedEvidence, at: input.now)
        }.sorted(by: readinessPrecedes)
        return .init(cards: cards, projection: projection, readinessPlans: readiness)
    }

    private static func membershipIDs(for view: DayView, configured: Set<ConfiguredSourceScopeID>) -> Set<ConfiguredSourceScopeID> {
        switch view.membership {
        case .allConfigured: configured
        case let .exact(ids): Set(ids).intersection(configured)
        }
    }

    private static func isValidDayView(_ view: DayView, configured: Set<ConfiguredSourceScopeID>) -> Bool {
        guard (try? TrustedDayContractValidator.validate(view)) != nil else { return false }
        guard case let .exact(ids) = view.membership else { return true }
        return Set(ids).isSubset(of: configured)
    }

    private static func stableUniqueSources(_ sources: [ConfiguredSourceScope]) -> [ConfiguredSourceScope] {
        Dictionary(grouping: sources, by: \.id)
            .values
            .compactMap { group in group.sorted(by: sourcePrecedes).first }
            .sorted(by: sourcePrecedes)
    }

    private nonisolated static func sourcePrecedes(_ lhs: ConfiguredSourceScope, _ rhs: ConfiguredSourceScope) -> Bool {
        let left = [lhs.id.rawValue, lhs.adapterKind.rawValue, lhs.exactSourceIdentity.rawValue, lhs.displayName, lhs.contractVersion.rawValue]
        let right = [rhs.id.rawValue, rhs.adapterKind.rawValue, rhs.exactSourceIdentity.rawValue, rhs.displayName, rhs.contractVersion.rawValue]
        return left.lexicographicallyPrecedes(right)
    }

    private static func sourceIDsWithCollidingEvidence(in inputs: [SourceInput]) -> Set<ConfiguredSourceScopeID> {
        let claims = Dictionary(grouping: inputs.flatMap { input in
            input.evidence.map { ($0.id, input.snapshot.configuredScope.id) }
        }, by: { $0.0 })
        return Set(claims.values
            .filter { Set($0.map(\.1)).count > 1 }
            .flatMap { $0.map(\.1) })
    }

    private static func affectedCount(viewComplete: Bool, safetyComplete: Bool, boundedRecords: [ConfiguredSourceScopeID: [Record]], includedIDs: Set<ConfiguredSourceScopeID>) -> AffectedItemCount {
        guard viewComplete && safetyComplete else { return .init(state: .unknown, value: nil) }
        return .init(state: .known, value: boundedRecords.filter { !includedIDs.contains($0.key) }.flatMap(\.value).count)
    }

    private static func matches(_ record: Record, filters: TrustedDayTemporaryFilters) -> Bool {
        (filters.person == nil || filters.person == record.person)
            && (filters.category == nil || filters.category == record.category)
            && (filters.recordKind == nil || filters.recordKind == record.kind)
    }

    private static func matches(_ record: OwnedRecord, filters: TrustedDayTemporaryFilters) -> Bool {
        (filters.person == nil || filters.person == record.person)
            && (filters.category == nil || filters.category == record.category)
            && (filters.recordKind == nil || filters.recordKind == record.kind)
    }

    private static func isAlwaysReachable(_ record: OwnedRecord) -> Bool {
        guard case let .minder(activity) = record.item else { return record.kind == .minderTask }
        return record.kind == .minderTask || !activity.scheduleKind.requiresSchedule
    }

    private nonisolated static func isBound(_ record: OwnedRecord) -> Bool {
        guard case let .minder(activity) = record.item else { return false }
        return switch (record.kind, activity.scheduleKind) {
        case (.minderTask, .task): true
        case (.minderActivity, let scheduleKind) where scheduleKind != .task: true
        default: false
        }
    }

    private static func uniquelyBoundOwnedRecords(_ records: [OwnedRecord], excluding sourceItemIDs: Set<String>) -> [OwnedRecord] {
        let groups = Dictionary(grouping: records, by: { $0.item.id })
        return records.filter { groups[$0.item.id]?.count == 1 && !sourceItemIDs.contains($0.item.id) }
    }

    private static func relationshipCards(sourceRecords: [Record], ownedRecords: [OwnedRecord], relationships: [RelationshipInput]) -> [Card] {
        var consumed = Set<SourceEvidenceID>()
        var presentations = [SourceEvidenceID: RelationshipPolicy.Presentation]()
        var relationshipEvidence = [SourceEvidenceID: [SourceEvidenceID]]()
        var cards: [Card] = []
        for relationship in relationships {
            let boundIDs = uniqueEvidenceIDs(relationship.memberEvidenceIDs)
            let ids = Set(boundIDs)
            let members = sourceRecords.filter { $0.evidenceID.map(ids.contains) == true }
            guard members.count == boundIDs.count else { continue }
            let route = RelationshipPolicy.resolve(relationship.policyInput)
            if route.presentation == .together, let primary = TodayCardItem.sorted(members.map(\.item)).first {
                var presentedMembers: [PresentedMember] = []
                for record in members {
                    guard let evidenceID = record.evidenceID else { continue }
                    let member = PresentedMember(item: record.item, evidenceID: evidenceID)
                    var insertionIndex = presentedMembers.count
                    var index = 0
                    while index < presentedMembers.count {
                        if TodayCardItem.precedes(member.item, presentedMembers[index].item) {
                            insertionIndex = index
                            break
                        }
                        index += 1
                    }
                    presentedMembers.insert(member, at: insertionIndex)
                }
                cards.append(.init(
                    primary: primary,
                    presentedMembers: presentedMembers,
                    memberEvidenceIDs: boundIDs,
                    relationshipPresentation: route.presentation
                ))
                consumed.formUnion(boundIDs)
            } else {
                boundIDs.forEach { evidenceID in
                    presentations[evidenceID] = route.presentation
                    relationshipEvidence[evidenceID] = boundIDs
                }
            }
        }
        cards += sourceRecords.compactMap { record -> Card? in
            guard let evidenceID = record.evidenceID, !consumed.contains(evidenceID) else { return nil }
            return .init(
                primary: record.item,
                presentedMembers: [.init(item: record.item, evidenceID: evidenceID)],
                memberEvidenceIDs: relationshipEvidence[evidenceID] ?? [evidenceID],
                relationshipPresentation: presentations[evidenceID]
            )
        }
        cards += ownedRecords.map {
            .init(
                primary: $0.item,
                presentedMembers: [.init(item: $0.item, evidenceID: nil)],
                memberEvidenceIDs: [],
                relationshipPresentation: nil
            )
        }
        return cards.sorted { TodayCardItem.precedes($0.primary, $1.primary) }
    }

    private static func unresolvedIDs(_ relationships: [RelationshipInput], additionally: Set<UUID> = []) -> [UUID] {
        Array(Set(relationships.compactMap { relationship in
            RelationshipPolicy.resolve(relationship.policyInput).requiresReview ? relationship.id : nil
        }).union(additionally)).sorted { $0.uuidString < $1.uuidString }
    }

    /// Produces a deliberately generic, review-only disclosure when one exact
    /// relationship spans the saved view boundary. This does not create a
    /// review destination; the opaque route is only a projection contract.
    private static func crossViewConflictDisclosures(
        activeDayView: DayView,
        validDayView: Bool,
        includedIDs: Set<ConfiguredSourceScopeID>,
        temporaryFilters: TrustedDayTemporaryFilters,
        safetyCoverage: SafetyCoverage,
        sourceInputs: [SourceInput],
        boundedRecords: [ConfiguredSourceScopeID: [Record]],
        visibleRecords: [Record],
        relationships: [RelationshipInput],
        now: Date
    ) -> [PrivacySafeConflictDisclosure] {
        guard validDayView,
              activeDayView.kind == .saved,
              temporaryFilters == .init(),
              safetyCoverage == .complete else { return [] }

        let ambiguousIDs = ambiguousIDs(in: relationships)
        let evidenceByID = Dictionary(uniqueKeysWithValues: sourceInputs.flatMap(\.evidence).map { ($0.id, $0) })
        let configuredRecordClaims = Dictionary(grouping: boundedRecords.values.flatMap { $0 }.compactMap { record in
            record.evidenceID.map { ($0, record) }
        }, by: { $0.0 })
        let visibleRecordClaims = Dictionary(grouping: visibleRecords.compactMap { record in
            record.evidenceID.map { ($0, record) }
        }, by: { $0.0 })

        let candidates = relationships.compactMap { relationship -> PrivacySafeConflictDisclosure? in
            guard !ambiguousIDs.contains(relationship.id),
                  relationship.memberEvidenceIDs.count >= 2,
                  relationship.memberEvidenceIDs.count == Set(relationship.memberEvidenceIDs).count,
                  let route = conflictReviewRoute(for: relationship, now: now),
                  route.relationship == .conflict,
                  route.presentation == .conflictReview,
                  route.requiresReview else { return nil }

            let members = relationship.memberEvidenceIDs
            let evidence = members.compactMap { evidenceByID[$0] }
            guard evidence.count == members.count,
                  relationshipBindsExactly(relationship, to: evidence),
                  evidence.allSatisfy({ $0.contractVersion == .current }),
                  members.allSatisfy({ configuredRecordClaims[$0]?.count == 1 }) else { return nil }

            let memberRecords = members.compactMap { configuredRecordClaims[$0]?.first?.1 }
            guard memberRecords.count == members.count else { return nil }
            let visibleMembers = members.compactMap { visibleRecordClaims[$0]?.first?.1 }
            let excludedMemberCount = memberRecords.filter { !includedIDs.contains($0.configuredSourceScopeID) }.count
            guard visibleMembers.count == 1,
                  excludedMemberCount >= 1,
                  let visible = visibleMembers.first,
                  let visibleEvidenceID = visible.evidenceID,
                  members.contains(visibleEvidenceID),
                  !visible.item.id.isEmpty else { return nil }

            let target = exactTarget(for: visible)
            let expectedTargets = evidence.map { exactTarget(for: $0) }
            guard !target.opaqueID.isEmpty,
                  targetsBindExactly(relationship.policyInput.candidate.exactTargets, to: expectedTargets),
                  expectedTargets.contains(target) else { return nil }

            let routeID = "trusted-day-conflict-review-\(relationship.id.uuidString.lowercased())"
            guard !routeID.isEmpty else { return nil }
            return .init(
                id: relationship.id,
                visibleTarget: target,
                allowedSourceLabel: nil,
                allowedOverlapWindow: nil,
                reason: .conflictingScheduleFact,
                freshness: .current,
                reviewRoute: .action(kind: .openExactReview, opaqueRouteID: routeID)
            )
        }
        let duplicateTargets = Set(Dictionary(grouping: candidates, by: { "\($0.visibleTarget.kind.rawValue)|\($0.visibleTarget.opaqueID)" })
            .filter { $0.value.count > 1 }
            .map(\.key))
        return candidates
            .filter { !duplicateTargets.contains("\($0.visibleTarget.kind.rawValue)|\($0.visibleTarget.opaqueID)") }
            .sorted { lhs, rhs in
                let left = [lhs.visibleTarget.kind.rawValue, lhs.visibleTarget.opaqueID, lhs.id.uuidString.lowercased()]
                let right = [rhs.visibleTarget.kind.rawValue, rhs.visibleTarget.opaqueID, rhs.id.uuidString.lowercased()]
                return left.lexicographicallyPrecedes(right)
            }
    }

    private static func conflictReviewRoute(for relationship: RelationshipInput, now: Date) -> RelationshipPolicy.RelationshipRoute? {
        let normalized = normalized(relationship, now: now)
        let route = RelationshipPolicy.resolve(normalized.policyInput)
        return route.presentation == .conflictReview && route.relationship == .conflict && route.requiresReview ? route : nil
    }

    private static func relationshipBindsExactly(_ relationship: RelationshipInput, to evidence: [SourceEvidence]) -> Bool {
        let memberIDs = relationship.memberEvidenceIDs.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
        let policyIDs = relationship.policyInput.evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
        return memberIDs == policyIDs
            && evidence.count == memberIDs.count
            && relationship.policyInput.candidate.evidenceIDs == memberIDs
    }

    private static func exactTarget(for record: Record) -> ExactTargetIdentity {
        guard record.evidenceID != nil else { return .init(kind: record.kind, opaqueID: "") }
        switch record.item {
        case let .calendar(activity): return .init(kind: record.kind, opaqueID: activity.id.occurrenceKey)
        case let .trip(segment): return .init(kind: record.kind, opaqueID: segment.segment.id.uuidString)
        case let .minder(activity): return .init(kind: record.kind, opaqueID: activity.id.uuidString)
        case let .importedTask(task): return .init(kind: record.kind, opaqueID: task.occurrenceIdentity.rawValue)
        }
    }

    private static func exactTarget(for evidence: SourceEvidence) -> ExactTargetIdentity {
        .init(kind: evidence.recordKind, opaqueID: evidence.occurrenceIdentity?.rawValue ?? evidence.exactSourceIdentity.rawValue)
    }

    private static func targetsBindExactly(_ candidateTargets: [ExactTargetIdentity], to evidenceTargets: [ExactTargetIdentity]) -> Bool {
        candidateTargets.count == evidenceTargets.count && Set(candidateTargets) == Set(evidenceTargets)
    }

    private static func status(from input: SourceInput) -> ProjectedSourceStatus {
        let snapshot = input.snapshot
        return .init(configuredScope: snapshot.configuredScope, permissionState: snapshot.permissionState, refreshState: snapshot.refreshState, completeness: snapshot.completeness, lastSuccessfulObservationAt: snapshot.lastSuccessfulObservationAt, retainedEvidencePolicy: snapshot.retainedEvidencePolicy, issueReason: snapshot.issueReason, recoveryRoute: snapshot.recoveryRoute)
    }

    private static func missingStatus(for source: ConfiguredSourceScope) -> ProjectedSourceStatus {
        .init(configuredScope: source, permissionState: .unavailable, refreshState: .failed, completeness: .unavailable, lastSuccessfulObservationAt: nil, retainedEvidencePolicy: .doNotDisplay, issueReason: .unavailable, recoveryRoute: .none)
    }

    private nonisolated static func isUsable(_ status: ProjectedSourceStatus) -> Bool {
        status.permissionState == .authorized && status.completeness == .complete
            && status.refreshState == .current
            && status.issueReason == nil
            && status.retainedEvidencePolicy == .doNotDisplay
    }

    private static func isBound(_ input: SourceInput, to source: ConfiguredSourceScope, at now: Date) -> Bool {
        let evidenceIDs = input.evidence.map(\.id)
        let recordEvidenceIDs = input.records.compactMap(\.evidenceID)
        let recordItemIDs = input.records.map { $0.item.id }
        return input.snapshot.configuredScope == source
            && input.snapshot.adapterKind == source.adapterKind
            && input.snapshot.contractVersion == .current
            && source.contractVersion == .current
            && input.snapshot.observedAt <= now
            && input.snapshot.lastSuccessfulObservationAt.map { $0 <= now } ?? true
            && Set(evidenceIDs) == Set(input.snapshot.evidenceIDs)
            && evidenceIDs.count == Set(evidenceIDs).count
            && input.snapshot.evidenceIDs.count == Set(input.snapshot.evidenceIDs).count
            && recordEvidenceIDs.count == input.records.count
            && recordEvidenceIDs.count == Set(recordEvidenceIDs).count
            && recordItemIDs.count == Set(recordItemIDs).count
            && input.evidence.allSatisfy {
                $0.contractVersion == .current
                    && $0.configuredSourceScopeID == source.id
                    && $0.exactSourceIdentity == source.exactSourceIdentity
                    && $0.observedAt <= input.snapshot.observedAt
                    && $0.fieldEvidence.allSatisfy { $0.observedAt <= input.snapshot.observedAt }
            }
            && input.records.allSatisfy { isBound($0, to: input) }
    }

    private static func canDisplayCurrentRecords(_ snapshot: SourceSnapshot) -> Bool {
        snapshot.permissionState == .authorized
            && snapshot.refreshState == .current
            && snapshot.completeness == .complete
            && snapshot.retainedEvidencePolicy == .doNotDisplay
            && snapshot.issueReason == nil
    }

    private static func isBound(_ record: Record, to input: SourceInput) -> Bool {
        guard record.configuredSourceScopeID == input.snapshot.configuredScope.id,
              let evidenceID = record.evidenceID,
              let evidence = input.evidence.first(where: { $0.id == evidenceID }),
              evidence.recordKind == record.kind else { return false }

        let occurrence = evidence.occurrenceIdentity?.rawValue
        return switch record.item {
        case let .calendar(activity):
            record.kind == .calendarEvent && occurrence == activity.id.occurrenceKey
        case let .trip(segment):
            record.kind == .tripSegment && occurrence == segment.segment.id.uuidString
        case let .minder(activity):
            (record.kind == .minderActivity || record.kind == .minderTask)
                && occurrence == activity.id.uuidString
        case let .importedTask(task):
            (record.kind == .reminder || record.kind == .externalTask)
                && task.configuredSourceScopeID == input.snapshot.configuredScope.id
                && task.evidenceID == evidenceID
                && task.occurrenceIdentity.rawValue == occurrence
                && task.recordKind == record.kind
        }
    }

    private static func isBound(_ relationship: RelationshipInput, to visibleEvidence: [SourceEvidenceID: SourceEvidence]) -> Bool {
        let members = uniqueEvidenceIDs(relationship.memberEvidenceIDs)
        let policy = uniqueEvidenceIDs(relationship.policyInput.evidence.map(\.id))
        return members.count >= 2
            && members == policy
            && members.count == relationship.memberEvidenceIDs.count
            && relationship.policyInput.evidence.allSatisfy { visibleEvidence[$0.id] == $0 }
    }

    private static func normalized(_ relationship: RelationshipInput, now: Date) -> RelationshipInput {
        let policy = relationship.policyInput
        return .init(
            id: relationship.id,
            memberEvidenceIDs: relationship.memberEvidenceIDs,
            policyInput: .init(
                evidence: policy.evidence,
                candidate: policy.candidate,
                reviewedRelationship: policy.reviewedRelationship,
                reviewedProposal: policy.reviewedProposal,
                reviewedDecision: policy.reviewedDecision,
                now: now
            )
        )
    }

    private static func isBound(_ plan: TravelReadinessPlan, to visibleEvidence: [SourceEvidenceID: SourceEvidence], at now: Date) -> Bool {
        let evidenceIDs = plan.target.sourceEvidenceIDs
        guard !evidenceIDs.isEmpty,
              evidenceIDs.count == Set(evidenceIDs).count,
              plan.generatedAt <= now,
              plan.target.hasCurrentSourceEvidence(at: now),
              plan.routeEstimate.occurrenceKey == plan.target.exactTarget.opaqueID,
              plan.routeEstimate.readinessEvidenceSignature == plan.target.evidenceSignature,
              plan.routeEstimate.readinessMilestone == plan.target.milestone,
              !plan.routeEstimate.isStale(at: now) else { return false }
        let evidence = evidenceIDs.compactMap { visibleEvidence[$0] }
        return evidence.count == evidenceIDs.count
            && evidence.allSatisfy {
                $0.recordKind == plan.target.exactTarget.kind
                    && $0.occurrenceIdentity?.rawValue == plan.target.exactTarget.opaqueID
            }
    }

    private static func uniqueEvidenceIDs(_ values: [SourceEvidenceID]) -> [SourceEvidenceID] {
        Array(Set(values)).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
    }

    private nonisolated static func readinessPrecedes(_ lhs: TravelReadinessPlan, _ rhs: TravelReadinessPlan) -> Bool {
        if lhs.leaveBy != rhs.leaveBy { return lhs.leaveBy < rhs.leaveBy }
        if lhs.target.exactTarget.kind != rhs.target.exactTarget.kind {
            return lhs.target.exactTarget.kind.rawValue < rhs.target.exactTarget.kind.rawValue
        }
        if lhs.target.exactTarget.opaqueID != rhs.target.exactTarget.opaqueID {
            return lhs.target.exactTarget.opaqueID < rhs.target.exactTarget.opaqueID
        }
        return lhs.target.evidenceSignature < rhs.target.evidenceSignature
    }

    /// A record cannot belong to two relationships in the same projection. The
    /// evidence stays separately inspectable until one reviewed route wins.
    private static func ambiguousIDs(in relationships: [RelationshipInput]) -> Set<UUID> {
        let duplicateRelationshipIDs = Dictionary(grouping: relationships, by: \.id)
            .filter { $0.value.count > 1 }
            .map(\.key)
        let claims = Dictionary(grouping: relationships.flatMap { relationship in
            relationship.memberEvidenceIDs.map { ($0, relationship.id) }
        }, by: { $0.0 })
        let overlapping = claims.values
            .filter { Set($0.map(\.1)).count > 1 }
            .flatMap { $0.map(\.1) }
        return Set(duplicateRelationshipIDs).union(overlapping)
    }
}

import Foundation

/// One Today card can represent the same reviewed flight arriving from more
/// than one local source. Source records remain unchanged and individually
/// inspectable; only the day presentation is coalesced.
struct TodayTravelDuplicateResolution {
    let items: [TodayCardItem]
    let membersByPrimaryID: [String: [TodayCardItem]]
    let disclosuresByPrimaryID: [String: TodayDuplicateDisclosure]

    init(
        items: [TodayCardItem],
        membersByPrimaryID: [String: [TodayCardItem]],
        disclosuresByPrimaryID: [String: TodayDuplicateDisclosure] = [:]
    ) {
        self.items = items
        self.membersByPrimaryID = membersByPrimaryID
        self.disclosuresByPrimaryID = disclosuresByPrimaryID
    }

    func members(for item: TodayCardItem) -> [TodayCardItem] {
        membersByPrimaryID[item.id] ?? [item]
    }

    func sourceLabels(for item: TodayCardItem) -> [String] {
        Array(Set(members(for: item).map(\.sourceFilterLabel))).sorted()
    }

    func sourceCount(for item: TodayCardItem) -> Int {
        members(for: item).count
    }

    /// The number of separate records that Minder is currently showing as one
    /// card. This is deliberately separate from a source-calendar count: two
    /// records can come from the same calendar.
    func matchingRecordCount(for item: TodayCardItem) -> Int {
        members(for: item).count
    }

    /// All named origins represented by this card, including a local Trip or
    /// Minder activity when one is present.
    func distinctSourceCount(for item: TodayCardItem) -> Int {
        sourceLabels(for: item).count
    }

    /// Only selected Calendar origins. A local Trip is useful provenance, but
    /// it is not another calendar.
    func distinctCalendarCount(for item: TodayCardItem) -> Int {
        Set(members(for: item).compactMap { member -> String? in
            guard case let .calendar(activity) = member else { return nil }
            let title = activity.sourceCalendarTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return title.isEmpty ? "Calendar" : title
        }).count
    }

    func duplicateDisclosure(for item: TodayCardItem) -> TodayDuplicateDisclosure? {
        disclosuresByPrimaryID[item.id]
    }

    func applyingDisplayPreferences(
        _ preferences: [String: TodayDuplicateDisplayPreference]
    ) -> TodayTravelDuplicateResolution {
        var visibleItems: [TodayCardItem] = []
        var visibleMembers: [String: [TodayCardItem]] = [:]
        var visibleDisclosures: [String: TodayDuplicateDisclosure] = [:]

        for item in items {
            guard let disclosure = duplicateDisclosure(for: item),
                  preferences[disclosure.id]?.showsSeparately == true else {
                visibleItems.append(item)
                visibleMembers[item.id] = members(for: item)
                if let disclosure = duplicateDisclosure(for: item) {
                    visibleDisclosures[item.id] = disclosure
                }
                continue
            }

            for member in members(for: item) {
                visibleItems.append(member)
                visibleMembers[member.id] = [member]
                visibleDisclosures[member.id] = disclosure
            }
        }

        return .init(
            items: TodayCardItem.sorted(visibleItems),
            membersByPrimaryID: visibleMembers,
            disclosuresByPrimaryID: visibleDisclosures
        )
    }

    /// A coalesced Trip remains the primary day card, but a matching Calendar
    /// occurrence can still be the only source with a safe, exact destination.
    /// Prefer that occurrence so presentation changes never discard its travel
    /// guidance. A text-only location remains available only to explain why an
    /// estimate cannot be calculated; it is never converted into coordinates.
    func travelGuidanceActivity(for item: TodayCardItem) -> ActivityOccurrence? {
        let calendarActivities = members(for: item).compactMap { member -> ActivityOccurrence? in
            guard case .calendar(let activity) = member else { return nil }
            return activity
        }
        return calendarActivities.first(where: { $0.exactDestination != nil })
            ?? calendarActivities.first
    }
}

/// The only takeover point for the existing Today hierarchy. The rollout flag
/// stays off by default. When it is on, a trusted projection must be complete,
/// current, bound to the selected day, and preserve every always-visible local
/// Task and Unscheduled activity before it can replace the legacy presentation.
/// Falling back here means the new rollout is not active; it does not reinterpret
/// an incomplete trusted view as complete.
struct TodayPresentationSelection {
    enum Authority: Equatable {
        case legacy
        case trustedProjection
    }

    enum LegacyFallbackReason: Equatable {
        case trustedProjectionUnavailable
        case reviewedTripNotBound
        case exactPresentationMismatch
    }

    let presentation: TodayTravelDuplicateResolution
    let tasks: [MinderActivity]
    let unscheduledActivities: [MinderActivity]
    let authority: Authority
    /// Non-nil only when trusted takeover was considered but legacy remained
    /// authoritative. This is diagnostic state, not a user-facing claim.
    let legacyFallbackReason: LegacyFallbackReason?
}

enum TrustedTodayPresentationSelector {
    static func select(
        legacyPresentation: TodayTravelDuplicateResolution,
        legacyTasks: [MinderActivity],
        legacyUnscheduledActivities: [MinderActivity],
        flags: TrustedDayFeatureFlags,
        trustedProjection: TrustedTodayProjector.Result?,
        selectedDay: Date,
        referenceDate: Date,
        calendar: Calendar = .current
    ) -> TodayPresentationSelection {
        func legacy(_ reason: TodayPresentationSelection.LegacyFallbackReason) -> TodayPresentationSelection {
            .init(
                presentation: legacyPresentation,
                tasks: legacyTasks,
                unscheduledActivities: legacyUnscheduledActivities,
                authority: .legacy,
                legacyFallbackReason: reason
            )
        }
        let disabledLegacy = TodayPresentationSelection(
            presentation: legacyPresentation,
            tasks: legacyTasks,
            unscheduledActivities: legacyUnscheduledActivities,
            authority: .legacy,
            legacyFallbackReason: .trustedProjectionUnavailable
        )
        guard flags.trustedProjectionEnabled,
              let trustedProjection,
              trustedProjection.projection.viewCompleteness == .current,
              trustedProjection.projection.safetyCoverage == .complete,
              trustedProjection.projection.generatedAt <= referenceDate,
              trustedProjection.projection.expiresAt.map({ $0 > referenceDate }) ?? true else {
            return disabledLegacy
        }
        guard let trusted = trustedSelection(
            from: trustedProjection,
            legacyPresentation: legacyPresentation,
            legacyTasks: legacyTasks,
            legacyUnscheduledActivities: legacyUnscheduledActivities,
            selectedDay: selectedDay,
            calendar: calendar
        ) else {
            return legacy(reviewedTripIsNotBound(legacyPresentation, by: trustedProjection)
                ? .reviewedTripNotBound
                : .exactPresentationMismatch)
        }
        return trusted
    }

    private static func trustedSelection(
        from result: TrustedTodayProjector.Result,
        legacyPresentation: TodayTravelDuplicateResolution,
        legacyTasks: [MinderActivity],
        legacyUnscheduledActivities: [MinderActivity],
        selectedDay: Date,
        calendar: Calendar
    ) -> TodayPresentationSelection? {
        let primaryIDs = result.cards.map { $0.primary.id }
        guard primaryIDs.count == Set(primaryIDs).count else { return nil }

        var timelineCards: [TrustedTodayProjector.Card] = []
        var importedTaskCards: [TrustedTodayProjector.Card] = []
        var projectedTaskIDs = Set<UUID>()
        var projectedUnscheduledIDs = Set<UUID>()
        var importedTaskIDs = Set<String>()
        var importedEvidenceIDs = Set<SourceEvidenceID>()

        for card in result.cards {
            let presentedEvidenceIDs = card.presentedMembers.compactMap(\.evidenceID)
            let relationshipEvidenceIDs = Set(card.memberEvidenceIDs)
            guard !card.presentedMembers.isEmpty,
                  card.memberItems.contains(where: { $0.id == card.primary.id }),
                  card.memberEvidenceIDs.count == relationshipEvidenceIDs.count,
                  presentedEvidenceIDs.count == Set(presentedEvidenceIDs).count else { return nil }

            if relationshipEvidenceIDs.isEmpty {
                guard card.presentedMembers.count == 1,
                      presentedEvidenceIDs.isEmpty else { return nil }
            } else {
                guard presentedEvidenceIDs.count == card.presentedMembers.count,
                      Set(presentedEvidenceIDs).isSubset(of: relationshipEvidenceIDs) else { return nil }
                if card.relationshipPresentation == .together {
                    guard Set(presentedEvidenceIDs) == relationshipEvidenceIDs else { return nil }
                } else {
                    guard card.presentedMembers.count == 1 else { return nil }
                }
            }

            switch card.primary {
            case let .minder(activity) where activity.scheduleKind == .task:
                guard card.memberItems.count == 1 else { return nil }
                projectedTaskIDs.insert(activity.id)
            case let .minder(activity) where activity.scheduleKind == .unscheduled:
                guard card.memberItems.count == 1 else { return nil }
                projectedUnscheduledIDs.insert(activity.id)
            case .importedTask:
                // Imported tasks are not candidates for travel coalescing. They
                // can only be appended after the local sealed-source bridge has
                // produced one exact, current, selected-scope source row.
                guard isValidatedImportedTask(card, in: result.projection),
                      let evidenceID = card.memberEvidenceIDs.first,
                      importedTaskIDs.insert(card.primary.id).inserted,
                      importedEvidenceIDs.insert(evidenceID).inserted else { return nil }
                importedTaskCards.append(card)
            default:
                guard card.memberItems.allSatisfy({ isTimelineItem($0, on: selectedDay, calendar: calendar) }) else {
                    return nil
                }
                timelineCards.append(card)
            }
        }

        guard projectedTaskIDs == Set(legacyTasks.map(\.id)),
              projectedUnscheduledIDs == Set(legacyUnscheduledActivities.map(\.id)) else { return nil }

        // The projection is only a presentation replacement if it contains the
        // exact resolved timeline. A reviewed `.together` card may compact
        // several source rows into one visible card, but it may not add, drop,
        // duplicate, split, or alter a row from the existing Today hierarchy.
        guard preservesExactly(
            trustedTimelineCards: timelineCards,
            legacyPresentation: legacyPresentation
        ) else { return nil }

        let legacyMemberIDs = Set(legacyPresentation.items.flatMap { legacyPresentation.members(for: $0).map(\.id) })
        guard importedTaskCards.allSatisfy({ !legacyMemberIDs.contains($0.primary.id) }) else { return nil }

        let presentedCards = timelineCards + importedTaskCards
        let members = Dictionary(
            uniqueKeysWithValues: presentedCards.map { card in
                (card.primary.id, TodayCardItem.sorted(card.memberItems))
            }
        )
        let presentation = TodayTravelDuplicateResolution(
            items: TodayCardItem.sorted(presentedCards.map(\.primary)),
            membersByPrimaryID: members,
            disclosuresByPrimaryID: Dictionary(
                uniqueKeysWithValues: presentedCards.compactMap { card in
                    TodayTravelDuplicateResolver.disclosure(for: card.memberItems)
                        .map { (card.primary.id, $0) }
                        ?? TodayTravelDuplicateResolver.reviewedTogetherDisclosure(for: card.memberItems)
                        .map { (card.primary.id, $0) }
                }
            )
        )
        return .init(
            presentation: presentation,
            tasks: legacyTasks,
            unscheduledActivities: legacyUnscheduledActivities,
            authority: .trustedProjection,
            legacyFallbackReason: nil
        )
    }

    private static func reviewedTripIsNotBound(
        _ legacyPresentation: TodayTravelDuplicateResolution,
        by trustedProjection: TrustedTodayProjector.Result
    ) -> Bool {
        let legacyTrips = Set(legacyPresentation.items.flatMap { legacyPresentation.members(for: $0) }.compactMap { item -> String? in
            guard case let .trip(segment) = item else { return nil }
            return segment.id
        })
        guard !legacyTrips.isEmpty else { return false }
        let trustedTrips = Set(trustedProjection.cards.flatMap(\.memberItems).compactMap { item -> String? in
            guard case let .trip(segment) = item else { return nil }
            return segment.id
        })
        return !legacyTrips.isSubset(of: trustedTrips)
    }

    private static func preservesExactly(
        trustedTimelineCards: [TrustedTodayProjector.Card],
        legacyPresentation: TodayTravelDuplicateResolution
    ) -> Bool {
        let trustedMembers = trustedTimelineCards.flatMap(\.memberItems)
        let legacyMembers = legacyPresentation.items.flatMap { legacyPresentation.members(for: $0) }

        guard trustedMembers.count == legacyMembers.count else { return false }

        let trustedByID = Dictionary(grouping: trustedMembers, by: \.id)
        let legacyByID = Dictionary(grouping: legacyMembers, by: \.id)
        guard trustedByID.values.allSatisfy({ $0.count == 1 }),
              legacyByID.values.allSatisfy({ $0.count == 1 }),
              trustedByID.keys == legacyByID.keys else { return false }

        // Matching members is not enough: the legacy hierarchy may have combined
        // rows the projection shows apart, such as two calendar copies of one
        // flight. Every legacy card's members must sit on one trusted card.
        var trustedCardIndexByMemberID: [String: Int] = [:]
        for (index, card) in trustedTimelineCards.enumerated() {
            for member in card.memberItems {
                trustedCardIndexByMemberID[member.id] = index
            }
        }
        let keepsEveryLegacyCardWhole = legacyPresentation.items.allSatisfy { item in
            Set(legacyPresentation.members(for: item).map { trustedCardIndexByMemberID[$0.id] }).count == 1
        }
        guard keepsEveryLegacyCardWhole else { return false }

        return trustedByID.allSatisfy { id, trusted in
            guard let legacy = legacyByID[id]?.first,
                  let trusted = trusted.first else { return false }
            return exactTimelineSignature(for: trusted) == exactTimelineSignature(for: legacy)
        }
    }

    private static func exactTimelineSignature(for item: TodayCardItem) -> TimelineItemSignature {
        switch item {
        case let .calendar(activity):
            .calendar(activity)
        case let .minder(activity):
            .minder(.init(activity: activity))
        case let .trip(segment):
            .trip(.init(segment: segment))
        case let .importedTask(task):
            .importedTask(task.stableID)
        }
    }

    /// This is intentionally narrower than generic source-row validity. The
    /// sealed task-source bridge has already checked receipt authenticity and
    /// exact selected scope; the presentation boundary repeats only the facts
    /// it needs to ensure an imported task is additive and cannot join, replace,
    /// or hide a Calendar, Minder, or Trip row.
    private static func isValidatedImportedTask(
        _ card: TrustedTodayProjector.Card,
        in projection: TrustedProjection
    ) -> Bool {
        guard case let .importedTask(task) = card.primary,
              card.presentedMembers.count == 1,
              card.memberItems.count == 1,
              card.memberItems.first?.id == card.primary.id,
              card.presentedMembers.first?.evidenceID == task.evidenceID,
              card.memberEvidenceIDs == [task.evidenceID],
              card.relationshipPresentation == nil,
              task.permitsSourceInspection,
              !task.permitsMutation,
              task.recordKind == .reminder || task.recordKind == .externalTask,
              projection.visibleEvidenceIDs.contains(task.evidenceID) else { return false }

        let statuses = projection.sourceStatuses.filter {
            $0.configuredScope.id == task.configuredSourceScopeID
        }
        guard statuses.count == 1, let status = statuses.first else { return false }
        return (status.configuredScope.adapterKind == .reminders || status.configuredScope.adapterKind == .taskProvider)
            && status.permissionState == .authorized
            && status.refreshState == .current
            && status.completeness == .complete
            && status.retainedEvidencePolicy == .doNotDisplay
            && status.issueReason == nil
    }

    private static func isTimelineItem(
        _ item: TodayCardItem,
        on selectedDay: Date,
        calendar: Calendar
    ) -> Bool {
        if case let .minder(activity) = item,
           !activity.scheduleKind.requiresSchedule {
            return false
        }
        return calendar.isDate(item.sortDate, inSameDayAs: selectedDay)
    }
}

private enum TimelineItemSignature: Hashable {
    case calendar(ActivityOccurrence)
    case minder(MinderTimelineSignature)
    case trip(TripTimelineSignature)
    case importedTask(String)
}

/// `MinderActivity` and `TripSegment` are SwiftData reference models. Capture
/// their full resolved values rather than comparing object identity, so local
/// appearance, reviewed destinations, timing, and Trip presentation cannot be
/// silently lost during trusted takeover.
private struct MinderTimelineSignature: Hashable {
    let id: UUID
    let title: String
    let scheduleKindRaw: String
    let start: Date?
    let end: Date?
    let timeZoneIdentifier: String?
    let locationName: String
    let people: [String]
    let notes: [String]
    let packingItems: [String]
    let packedItemNames: [String]
    let reminders: [String]
    let tasks: [String]
    let emoji: String
    let colorRaw: String
    let isComplete: Bool
    let attentionRaw: String?
    let createdAt: Date
    let updatedAt: Date

    init(activity: MinderActivity) {
        id = activity.id
        title = activity.title
        scheduleKindRaw = activity.scheduleKindRaw
        start = activity.start
        end = activity.end
        timeZoneIdentifier = activity.timeZoneIdentifier
        locationName = activity.locationName
        people = activity.people
        notes = activity.notes
        packingItems = activity.packingItems
        packedItemNames = activity.packedItemNames
        reminders = activity.reminders
        tasks = activity.tasks
        emoji = activity.emoji
        colorRaw = activity.colorRaw
        isComplete = activity.isComplete
        attentionRaw = activity.attentionRaw
        createdAt = activity.createdAt
        updatedAt = activity.updatedAt
    }
}

private struct TripTimelineSignature: Hashable {
    let segmentID: UUID
    let tripID: UUID
    let kindRaw: String
    let title: String
    let dedupeIdentity: String
    let startInstant: Date
    let endInstant: Date
    let startTimeZoneIdentifier: String
    let endTimeZoneIdentifier: String
    let reviewedStartWallTime: String
    let reviewedEndWallTime: String
    let scheduleResolutionRaw: String
    let providerRaw: String?
    let flightNumber: String?
    let originAirportCode: String?
    let destinationAirportCode: String?
    let propertyName: String?
    let lodgingAddress: String?
    let lodgingPhone: String?
    let sourceReferenceIDs: [UUID]
    let attentionRaw: String?
    let createdAt: Date
    let updatedAt: Date
    let version: Int
    let projectionKind: TripTodayProjectionKind
    let sourceDayKey: String
    let projectionInstant: Date
    let projectionEnd: Date?
    let presentationTimeZoneIdentifier: String
    let localeIdentifier: String

    init(segment projection: TripTodaySegment) {
        let segment = projection.segment
        segmentID = segment.id
        tripID = segment.tripID
        kindRaw = segment.kindRaw
        title = segment.title
        dedupeIdentity = segment.dedupeIdentity
        startInstant = segment.startInstant
        endInstant = segment.endInstant
        startTimeZoneIdentifier = segment.startTimeZoneIdentifier
        endTimeZoneIdentifier = segment.endTimeZoneIdentifier
        reviewedStartWallTime = segment.reviewedStartWallTime
        reviewedEndWallTime = segment.reviewedEndWallTime
        scheduleResolutionRaw = segment.scheduleResolutionRaw
        providerRaw = segment.providerRaw
        flightNumber = segment.flightNumber
        originAirportCode = segment.originAirportCode
        destinationAirportCode = segment.destinationAirportCode
        propertyName = segment.propertyName
        lodgingAddress = segment.lodgingAddress
        lodgingPhone = segment.lodgingPhone
        sourceReferenceIDs = segment.sourceReferenceIDs
        attentionRaw = segment.attentionRaw
        createdAt = segment.createdAt
        updatedAt = segment.updatedAt
        version = segment.version
        projectionKind = projection.projectionKind
        sourceDayKey = projection.sourceDayKey
        projectionInstant = projection.projectionInstant
        projectionEnd = projection.projectionEnd
        presentationTimeZoneIdentifier = projection.presentationTimeZone.identifier
        localeIdentifier = projection.locale.identifier
    }
}

enum TodayTravelDuplicateResolver {
    static func resolve(
        _ items: [TodayCardItem],
        calendar: Calendar = .current
    ) -> TodayTravelDuplicateResolution {
        var ungrouped: [TodayCardItem] = []
        var groups: [[TodayCardItem]] = []

        // Calendar dates are absolute instants while a reviewed Trip keeps the
        // source IANA zone separately. Do not bucket either one in the current
        // device zone: that made the same travel commitment split at a timezone
        // boundary. A provider-neutral service or property identity plus bounded
        // absolute timing is the minimum shared evidence used here.
        for item in items {
            guard let fingerprint = travelFingerprint(for: item) else {
                ungrouped.append(item)
                continue
            }
            if let index = groups.firstIndex(where: { group in
                group.allSatisfy { matches(fingerprint, travelFingerprint(for: $0)) }
            }) {
                groups[index].append(item)
            } else {
                groups.append([item])
            }
        }

        var membersByPrimaryID: [String: [TodayCardItem]] = [:]
        var disclosuresByPrimaryID: [String: TodayDuplicateDisclosure] = [:]
        let primaries = groups.compactMap { members -> TodayCardItem? in
            guard let primary = sortedByPrimaryPreference(members).first else { return nil }
            let sortedMembers = TodayCardItem.sorted(members)
            membersByPrimaryID[primary.id] = sortedMembers
            if let disclosure = disclosure(for: sortedMembers) {
                disclosuresByPrimaryID[primary.id] = disclosure
            }
            return primary
        }
        let resolved = TodayCardItem.sorted(ungrouped + primaries)
        for item in ungrouped {
            membersByPrimaryID[item.id] = [item]
        }
        return .init(
            items: resolved,
            membersByPrimaryID: membersByPrimaryID,
            disclosuresByPrimaryID: disclosuresByPrimaryID
        )
    }

    static func isDetectedTravel(_ item: TodayCardItem) -> Bool {
        switch item {
        case .trip:
            true
        case .calendar, .minder:
            travelFingerprint(for: item) != nil
        case .importedTask:
            false
        }
    }

    /// Flights can have a reviewed airport-readiness target. A lodging stay is
    /// travel context, but it must never ask someone to calculate a leave time
    /// for an airport.
    static func requiresAirportReadiness(_ item: TodayCardItem) -> Bool {
        guard let fingerprint = travelFingerprint(for: item) else { return false }
        if case .flight = fingerprint { return true }
        return false
    }

    /// A reviewed `.together` card that is not a travel match still has to name
    /// every member and its source in one action (FP-19).
    static func reviewedTogetherDisclosure(for members: [TodayCardItem]) -> TodayDuplicateDisclosure? {
        guard members.count > 1 else { return nil }
        return .init(kind: .reviewedTogether, records: members.map(TodayDuplicateDisclosure.Record.init))
    }

    static func disclosure(for members: [TodayCardItem]) -> TodayDuplicateDisclosure? {
        guard members.count > 1,
              let first = members.first,
              let fingerprint = travelFingerprint(for: first),
              members.dropFirst().allSatisfy({ matches(fingerprint, travelFingerprint(for: $0)) }) else {
            return nil
        }

        let kind: TodayDuplicateDisclosure.Kind
        switch fingerprint {
        case .flight:
            kind = .flight
        case .lodging:
            kind = .lodging
        }
        return .init(kind: kind, records: members.map(TodayDuplicateDisclosure.Record.init))
    }

    private enum TravelFingerprint: Equatable {
        case flight(FlightFingerprint)
        case lodging(LodgingFingerprint)
    }

    private struct FlightFingerprint: Equatable {
        let flightNumber: String
        let instant: Date
        let airportPair: AirportPair?
        let isReviewedTrip: Bool
        let hasExplicitTravelContext: Bool
    }

    private struct AirportPair: Equatable {
        let origin: String
        let destination: String
    }

    private struct LodgingFingerprint: Equatable {
        let propertyKeys: [String]
        let addressKey: String?
        let start: Date
        let end: Date
        let isReviewedTrip: Bool
    }

    private static func travelFingerprint(for item: TodayCardItem) -> TravelFingerprint? {
        switch item {
        case .trip(let projection):
            switch projection.projectionKind {
            case .flightDeparture:
                guard let number = normalizedFlightNumber(projection.segment.flightNumber) else { return nil }
                return .flight(.init(
                    flightNumber: number,
                    instant: projection.segment.startInstant,
                    airportPair: airportPair(
                        origin: projection.segment.originAirportCode,
                        destination: projection.segment.destinationAirportCode
                    ),
                    isReviewedTrip: true,
                    hasExplicitTravelContext: true
                ))
            case .flightArrival:
                return nil
            case .lodgingCheckIn, .lodgingStay, .lodgingCheckOut:
                return lodgingFingerprint(
                    propertyValues: [projection.segment.propertyName ?? "", projection.segment.title],
                    address: projection.segment.lodgingAddress,
                    contextValues: [projection.segment.title, projection.segment.propertyName ?? "", projection.segment.lodgingAddress ?? ""],
                    start: projection.segment.startInstant,
                    end: projection.segment.endInstant,
                    isReviewedTrip: true,
                    requiresLodgingContext: false
                ).map(TravelFingerprint.lodging)
            }

        case .calendar(let activity):
            if let evidence = calendarFlightEvidence(
                title: activity.title,
                location: activity.locationName
            ) {
                return .flight(.init(
                    flightNumber: evidence.flightNumber,
                    instant: activity.start,
                    airportPair: evidence.airportPair,
                    isReviewedTrip: false,
                    hasExplicitTravelContext: true
                ))
            }
            return lodgingFingerprint(
                propertyValues: [activity.title, activity.locationName ?? ""],
                address: activity.locationAddress,
                contextValues: [activity.title, activity.locationName ?? "", activity.locationAddress ?? ""],
                start: activity.start,
                end: activity.end,
                isReviewedTrip: false,
                requiresLodgingContext: true
            ).map(TravelFingerprint.lodging)

        case .minder(let activity):
            guard let start = activity.start else { return nil }
            if let evidence = calendarFlightEvidence(title: activity.title, location: activity.locationName) {
                return .flight(.init(
                    flightNumber: evidence.flightNumber,
                    instant: start,
                    airportPair: evidence.airportPair,
                    isReviewedTrip: false,
                    hasExplicitTravelContext: true
                ))
            }
            let values = [activity.title, activity.locationName] + activity.notes
            guard let end = activity.end else { return nil }
            return lodgingFingerprint(
                propertyValues: [activity.title, activity.locationName],
                address: nil,
                contextValues: values,
                start: start,
                end: end,
                isReviewedTrip: false,
                requiresLodgingContext: true
            ).map(TravelFingerprint.lodging)
        case .importedTask:
            return nil
        }
    }

    private static func matches(_ lhs: TravelFingerprint, _ rhs: TravelFingerprint?) -> Bool {
        guard let rhs else { return false }
        switch (lhs, rhs) {
        case let (.flight(left), .flight(right)):
            guard left.flightNumber == right.flightNumber else { return false }
            switch (left.airportPair, right.airportPair) {
            case let (.some(leftRoute), .some(rightRoute)):
                // Flight numbers are reused. Known, contradictory routes are
                // stronger evidence than a matching designator and must never
                // collapse, including separate legs with the same number.
                guard leftRoute == rightRoute else { return false }
                // Six hours tolerates a provider/calendar display disagreement
                // without coalescing a same-number service on another date.
                return abs(left.instant.timeIntervalSince(right.instant)) <= 6 * 3_600

            case (.some, nil), (nil, .some):
                // An un-routed calendar item is weaker evidence. It may join a
                // reviewed route only when its title/location/notes explicitly
                // identify travel and its timing is very close to that review.
                let reviewed: FlightFingerprint? = left.isReviewedTrip ? left : (right.isReviewedTrip ? right : nil)
                let calendar: FlightFingerprint? = left.isReviewedTrip ? right : (right.isReviewedTrip ? left : nil)
                guard let reviewed,
                      let calendar,
                      reviewed.airportPair != nil,
                      calendar.airportPair == nil,
                      calendar.hasExplicitTravelContext else { return false }
                return abs(left.instant.timeIntervalSince(right.instant)) <= 90 * 60

            case (nil, nil):
                // Neither side carries a parsed route, so this is the
                // weakest evidence class: two unreviewed calendar records
                // agreeing only on flight number (already checked above)
                // and explicit flight wording in the title. That still
                // matches a real device duplicate — the same commercial
                // flight added to two connected calendars (for example a
                // work and a personal account both invited to it) never
                // resolves a route from either calendar's title/location,
                // and the two calendars need not agree on the stored start
                // instant to the second.
                //
                // Five minutes is deliberately much tighter than the ninety
                // minutes used two cases above for an un-routed calendar
                // item joining a *reviewed* route: there, the reviewed
                // trip's own resolved route is the strong anchor and the
                // calendar item is merely corroborating it. Here neither
                // side has any route at all, so flight-number-plus-timing
                // is the entire case, and two independent same-numbered
                // mentions that merely land near each other must not
                // collapse on that alone.
                // TripTodayProjectionTests
                // .notesAndGenericRouteProseCannotSupplyCalendarFlightRouteAuthority
                // pins the boundary: two calendar copies of "Flight UA 661"
                // 15 minutes apart, each independently close enough to
                // join a reviewed trip via the branch above, must still
                // stay apart from *each other* — notes/location prose that
                // merely resembles a route must not borrow the reviewed
                // trip's authority to bridge them. Five minutes is under a
                // third of that adversarial gap while comfortably covering
                // the real duplicate this fixes (two calendars' copies of
                // one flight disagreeing on the stored instant by seconds).
                guard left.hasExplicitTravelContext, right.hasExplicitTravelContext else { return false }
                return abs(left.instant.timeIntervalSince(right.instant)) <= 5 * 60
            }

        case let (.lodging(left), .lodging(right)):
            // Distinct reviewed Trip projections (check-in, stay, check-out) are
            // separate commitments. Calendar and Minder copies may join one of
            // them, and copies from two selected calendars may join each other.
            guard !(left.isReviewedTrip && right.isReviewedTrip),
                  lodgingIdentityMatches(left, right) else { return false }
            let overlaps = left.start < right.end && right.start < left.end
            let boundaryMatches = abs(left.start.timeIntervalSince(right.start)) <= 24 * 3_600
                || abs(left.end.timeIntervalSince(right.end)) <= 24 * 3_600
            return overlaps && boundaryMatches

        default:
            return false
        }
    }

    private struct CalendarFlightEvidence {
        let flightNumber: String
        let airportPair: AirportPair?
    }

    private static func calendarFlightEvidence(title: String, location: String?) -> CalendarFlightEvidence? {
        if let flightNumber = flightNumber(in: title) {
            let route = airportPair(in: title)
                ?? (isExactRouteField(location) ? airportPair(in: location ?? "") : nil)
            return .init(flightNumber: flightNumber, airportPair: route)
        }
        if let location, let flightNumber = flightNumber(in: location) {
            return .init(flightNumber: flightNumber, airportPair: airportPair(in: location))
        }
        return nil
    }

    private static func flightNumber(in text: String) -> String? {
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard hasFlightContext(text) else { return nil }
        for match in flightPattern.matches(in: text, options: [], range: fullRange) {
            guard let designatorRange = Range(match.range(at: 1), in: text),
                  let numberRange = Range(match.range(at: 2), in: text) else { continue }
            let designator = String(text[designatorRange]).uppercased()
            let number = String(text[numberRange]).uppercased()
            guard designator.contains(where: \.isLetter) else { continue }
            return designator + number
        }
        return nil
    }

    private static func normalizedFlightNumber(_ value: String?) -> String? {
        let text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = exactFlightPattern.firstMatch(in: text, options: [], range: range),
              let designatorRange = Range(match.range(at: 1), in: text),
              let numberRange = Range(match.range(at: 2), in: text) else { return nil }
        let designator = String(text[designatorRange]).uppercased()
        guard designator.contains(where: \.isLetter) else { return nil }
        return designator + String(text[numberRange]).uppercased()
    }

    private static let flightPattern = try! NSRegularExpression(
        pattern: #"(?<![A-Z0-9])([A-Z0-9]{2}|[A-Z]{3})\s*-?\s*(\d{1,4}[A-Z]?)(?![A-Z0-9])"#,
        options: [.caseInsensitive]
    )
    private static let exactFlightPattern = try! NSRegularExpression(
        pattern: #"^\s*([A-Z0-9]{2}|[A-Z]{3})\s*-?\s*(\d{1,4}[A-Z]?)\s*$"#,
        options: [.caseInsensitive]
    )
    private static let flightContextPattern = try! NSRegularExpression(
        pattern: #"\b(?:flight|flt|boarding|gate)\b|\b[A-Z]{3}\s*(?:→|->|to)\s*[A-Z]{3}\b"#,
        options: [.caseInsensitive]
    )
    private static let lodgingContextPattern = try! NSRegularExpression(
        pattern: #"\b(?:hotel|motel|inn|resort|hostel|lodging|reservation|booking|airbnb|vrbo|check[\s-]?in|check[\s-]?out)\b"#,
        options: [.caseInsensitive]
    )

    private static func hasFlightContext(_ value: String) -> Bool {
        flightContextPattern.firstMatch(in: value, range: NSRange(value.startIndex..<value.endIndex, in: value)) != nil
    }

    private static func airportPair(origin: String?, destination: String?) -> AirportPair? {
        guard let origin = normalizedAirportCode(origin),
              let destination = normalizedAirportCode(destination) else { return nil }
        return .init(origin: origin, destination: destination)
    }

    private static func airportPair(in values: [String]) -> AirportPair? {
        for value in values {
            if let pair = airportPair(in: value) { return pair }
        }
        return nil
    }

    private static func airportPair(in text: String) -> AirportPair? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = airportRoutePattern.firstMatch(in: text, options: [], range: range),
              let originRange = Range(match.range(at: 1), in: text),
              let destinationRange = Range(match.range(at: 2), in: text) else { return nil }
        return airportPair(
            origin: String(text[originRange]),
            destination: String(text[destinationRange])
        )
    }

    private static func normalizedAirportCode(_ value: String?) -> String? {
        let text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard text.count == 3, text.allSatisfy({ $0.isLetter }) else { return nil }
        return text
    }

    private static let airportRoutePattern = try! NSRegularExpression(
        pattern: #"\b([A-Z]{3})\s*(?:→|->|to)\s*([A-Z]{3})\b"#,
        options: [.caseInsensitive]
    )
    private static let exactAirportRoutePattern = try! NSRegularExpression(
        // A route-only location has no flight designator of its own. Restrict
        // it to unambiguous arrow notation; generic prose such as "SAM to
        // BOB" cannot become route authority for the title's flight number.
        pattern: #"^\s*[A-Z]{3}\s*(?:→|->)\s*[A-Z]{3}\s*$"#,
        options: [.caseInsensitive]
    )

    private static func isExactRouteField(_ value: String?) -> Bool {
        guard let value else { return false }
        return exactAirportRoutePattern.firstMatch(
            in: value,
            range: NSRange(value.startIndex..<value.endIndex, in: value)
        ) != nil
    }

    private static func lodgingFingerprint(
        propertyValues: [String],
        address: String?,
        contextValues: [String],
        start: Date,
        end: Date,
        isReviewedTrip: Bool,
        requiresLodgingContext: Bool
    ) -> LodgingFingerprint? {
        guard start.timeIntervalSinceReferenceDate.isFinite,
              end.timeIntervalSinceReferenceDate.isFinite,
              start < end else { return nil }
        let context = contextValues.joined(separator: "\n")
        if requiresLodgingContext,
           lodgingContextPattern.firstMatch(in: context, range: NSRange(context.startIndex..<context.endIndex, in: context)) == nil {
            return nil
        }
        let keys = Array(Set(propertyValues.compactMap(normalizedPropertyKey))).sorted()
        let addressKey = normalizedAddress(address)
        guard !keys.isEmpty || addressKey != nil else { return nil }
        return .init(propertyKeys: keys, addressKey: addressKey, start: start, end: end, isReviewedTrip: isReviewedTrip)
    }

    private static func lodgingIdentityMatches(_ lhs: LodgingFingerprint, _ rhs: LodgingFingerprint) -> Bool {
        let bothNameProperties = !lhs.propertyKeys.isEmpty && !rhs.propertyKeys.isEmpty
        if bothNameProperties {
            // A shared building address does not make two named, contradictory
            // properties the same reservation (for example, a hotel and a
            // separate serviced apartment in one complex).
            guard lhs.propertyKeys.contains(where: { right in
                rhs.propertyKeys.contains(right) || rhs.propertyKeys.contains { propertyKeysAreSafeAddressVariant(right, $0) }
            }) else { return false }
            if let left = lhs.addressKey, let right = rhs.addressKey { return left == right }
            return lhs.propertyKeys.contains { left in
                rhs.propertyKeys.contains { right in propertyKeysMatch(left, right) }
            }
        }
        // Address-only matching is permitted only when one side genuinely lacks
        // a property identity, so an address cannot override conflicting names.
        if let left = lhs.addressKey, let right = rhs.addressKey { return left == right }
        return false
    }

    private static func propertyKeysMatch(_ lhs: String, _ rhs: String) -> Bool {
        let left = Set(lhs.split(separator: " ").map(String.init))
        let right = Set(rhs.split(separator: " ").map(String.init))
        // A short brand token or a shared subset is not enough to collapse two
        // reservations. Exact address evidence may still match above; without
        // it, require the same discriminating multi-token property identity.
        return lhs == rhs && left.count >= 2 && right.count >= 2
    }

    private static func propertyKeysAreSafeAddressVariant(_ lhs: String, _ rhs: String) -> Bool {
        let left = Set(lhs.split(separator: " ").map(String.init))
        let right = Set(rhs.split(separator: " ").map(String.init))
        let leftTypes = left.intersection(lodgingTypeWords)
        let rightTypes = right.intersection(lodgingTypeWords)
        // "Hilton" and "Hilton Hotel" may be an abbreviated rendering of the
        // same named property at an exact address. Two explicit but different
        // types ("Courtyard Inn" and "Courtyard Hotel") are never variants.
        guard leftTypes.isEmpty != rightTypes.isEmpty else { return false }
        return left.subtracting(leftTypes) == right.subtracting(rightTypes)
    }

    private nonisolated static func normalizedPropertyKey(_ value: String) -> String? {
        let unlabeled = value.replacingOccurrences(
            of: #"^\s*(?:hotel|lodging|reservation|booking)\s*:\s*"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        let tokens = normalizedWords(unlabeled).filter {
            !genericLodgingWords.contains($0) && $0.count >= 3
        }
        guard !tokens.isEmpty else { return nil }
        return tokens.joined(separator: " ")
    }

    private static func normalizedAddress(_ value: String?) -> String? {
        let tokens = normalizedWords(value ?? "")
        return tokens.isEmpty ? nil : tokens.joined(separator: " ")
    }

    private nonisolated static func normalizedWords(_ value: String) -> [String] {
        let scalars = value.lowercased().unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(String(scalar)) : " "
        }
        return String(scalars).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private nonisolated static let genericLodgingWords: Set<String> = [
        "a", "an", "at", "booking", "by", "check", "checkin", "checkout",
        "confirmation", "in", "out", "reservation", "room", "stay", "the"
    ]
    private static let lodgingTypeWords: Set<String> = [
        "airbnb", "hostel", "hotel", "hotels", "inn", "lodging", "motel",
        "resort", "suite", "suites", "vrbo"
    ]

    private static func primaryPrecedes(_ lhs: TodayCardItem, _ rhs: TodayCardItem) -> Bool {
        if sourceRank(lhs) != sourceRank(rhs) { return sourceRank(lhs) < sourceRank(rhs) }
        return TodayCardItem.precedes(lhs, rhs)
    }

    private static func sortedByPrimaryPreference(_ values: [TodayCardItem]) -> [TodayCardItem] {
        var result: [TodayCardItem] = []
        result.reserveCapacity(values.count)
        for value in values {
            var insertionIndex = result.count
            var index = 0
            while index < result.count {
                if primaryPrecedes(value, result[index]) {
                    insertionIndex = index
                    break
                }
                index += 1
            }
            result.insert(value, at: insertionIndex)
        }
        return result
    }

    private nonisolated static func sourceRank(_ item: TodayCardItem) -> Int {
        switch item {
        case .trip: 0
        case .minder: 1
        case .calendar: 2
        case .importedTask: 3
        }
    }
}

import CryptoKit
import Foundation

/// The local-only record a person selected before asking Minder for help.
/// This is intentionally a concrete in-memory record, never a title or search query.
enum AssistantExactTargetRecord {
    case importedOccurrence(ActivityOccurrence)
    case minderActivity(MinderActivity)
    case tripSegment(TripSegment)
    case uncommittedDraft(AssistantUncommittedDraft)
}

extension AssistantExactTargetRecord {
    var identity: AssistantExactTargetIdentity {
        switch self {
        case let .importedOccurrence(value): .importedActivity(value.id)
        case let .minderActivity(value): .minderActivity(value.id)
        case let .tripSegment(value): .tripSegment(value.id)
        case let .uncommittedDraft(value): .uncommittedDraft(value.id)
        }
    }
}

/// A reviewed, unsaved draft is deliberately ephemeral. It has no persistence,
/// provider, or calendar slot; the existing reviewed Save route is its only action.
struct AssistantUncommittedDraft: Equatable {
    let id: UUID
    let reviewedVersion: Int
    let selectedContent: String
    let availableFields: Set<AssistantProposalFieldName>

    init(
        id: UUID,
        reviewedVersion: Int,
        selectedContent: String,
        availableFields: Set<AssistantProposalFieldName> = Set(AssistantProposalFieldName.allCases)
    ) {
        self.id = id
        self.reviewedVersion = reviewedVersion
        self.selectedContent = selectedContent
        self.availableFields = availableFields
    }
}

/// What can happen after review. This is intentionally narrower than a mutation API.
enum AssistantExactTargetSaveAuthority: Equatable {
    /// A proposal may be reviewed, but no command can mutate the selected record.
    case proposalOnly
    /// The existing typed reviewed command may create one new Minder activity.
    case reviewedSaveCreatesNewMinderActivity
}

enum AssistantExactTargetUnavailableReason: Error, Equatable {
    case deleted
    case moved
    case changed
    case unresolved
    case targetMismatch
    case unreviewedSchedule
    case unsupportedFields([AssistantProposalFieldName])
    case selectedContentTooLong(limit: Int)
}

enum AssistantExactTargetPreflightAvailability: Equatable {
    case ready(AssistantExactTargetRequestPreview)
    case unavailable(AssistantExactTargetUnavailableReason)
}

/// The persistence-safe request description. It names the target kind and field
/// boundary, but neither this type nor its fingerprint retain selected content.
struct AssistantExactTargetRequestPreview: Codable, Hashable, Equatable {
    let requestID: UUID
    let target: AssistantExactTargetIdentity
    let targetName: String
    let task: AssistantBoundedTask
    let includedFieldNames: [AssistantProposalFieldName]
    let excludedFieldNames: [AssistantProposalFieldName]
    let includedContentLength: Int
    let contentFingerprint: AssistantContentFingerprint
    let saveAuthority: AssistantExactTargetSaveAuthorityEncoding
}

/// Codable form keeps the preview inspectable without implying command support.
enum AssistantExactTargetSaveAuthorityEncoding: String, Codable, Hashable, Equatable {
    case proposalOnly
    case reviewedSaveCreatesNewMinderActivity
}

struct AssistantExactTargetFingerprintInput: Equatable {
    let target: AssistantExactTargetIdentity
    let reviewedVersion: String
    let evidence: [String]
    let selectedContent: String
}

protocol AssistantExactTargetFingerprinting {
    func fingerprint(_ input: AssistantExactTargetFingerprintInput) -> AssistantContentFingerprint
}

/// SHA-256 protects the preview from carrying readable selected content while
/// binding the request to exactly one identity, revision, and evidence set.
struct SHA256AssistantExactTargetFingerprinter: AssistantExactTargetFingerprinting {
    func fingerprint(_ input: AssistantExactTargetFingerprintInput) -> AssistantContentFingerprint {
        let pieces = [
            input.target.fingerprintIdentity,
            input.reviewedVersion,
            input.evidence.sorted().joined(separator: "\u{1F}"),
            input.selectedContent,
        ]
        let canonical = pieces.map { "\($0.utf8.count):\($0)" }.joined(separator: "\u{1E}")
        let digest = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        return AssistantContentFingerprint(value: "assistant-exact-target-v1:\(digest)")
    }
}

/// Builds and revalidates a request using only the exact record supplied by the
/// caller. It never fetches by title, provider, person, or broad Calendar query.
enum AssistantExactTargetAdapter {
    static let maximumSelectedContentLength = 4_096

    static func preflight(
        record: AssistantExactTargetRecord,
        requestID: UUID = UUID(),
        task: AssistantBoundedTask,
        includedFieldNames: [AssistantProposalFieldName],
        fingerprinter: any AssistantExactTargetFingerprinting = SHA256AssistantExactTargetFingerprinter()
    ) -> AssistantExactTargetPreflightAvailability {
        if let unavailable = unavailableReason(for: record) {
            return .unavailable(unavailable)
        }
        guard let metadata = metadata(for: record) else {
            return .unavailable(.unresolved)
        }
        guard metadata.selectedContent.utf8.count <= maximumSelectedContentLength else {
            return .unavailable(.selectedContentTooLong(limit: maximumSelectedContentLength))
        }

        let included = Array(Set(includedFieldNames)).sorted { $0.rawValue < $1.rawValue }
        let unsupported = included.filter { !metadata.availableFields.contains($0) }
        guard unsupported.isEmpty else { return .unavailable(.unsupportedFields(unsupported)) }

        let fingerprint = fingerprinter.fingerprint(
            .init(
                target: metadata.target,
                reviewedVersion: metadata.reviewedVersion,
                evidence: metadata.evidence,
                selectedContent: metadata.selectedContent
            )
        )
        return .ready(
            .init(
                requestID: requestID,
                target: metadata.target,
                targetName: metadata.targetName,
                task: task,
                includedFieldNames: included,
                excludedFieldNames: AssistantProposalFieldName.allCases.filter { !included.contains($0) },
                includedContentLength: metadata.selectedContent.utf8.count,
                contentFingerprint: fingerprint,
                saveAuthority: metadata.saveAuthority.encoding
            )
        )
    }

    /// Creates the ephemeral raw-content carrier for TD-12--TD-14 from the
    /// exact record that just passed preflight. No title lookup, search, or
    /// cross-item context can enter this path.
    static func makeOnDeviceSelectedItemInput(
        record: AssistantExactTargetRecord,
        requestID: UUID = UUID(),
        task: AssistantBoundedTask,
        includedFieldNames: [AssistantProposalFieldName],
        manifest: OnDeviceAssistantTaskManifest = .selectedItemV1,
        fingerprinter: any AssistantExactTargetFingerprinting = SHA256AssistantExactTargetFingerprinter()
    ) -> Result<OnDeviceAssistantSelectedItemInput, AssistantExactTargetUnavailableReason> {
        switch preflight(
            record: record,
            requestID: requestID,
            task: task,
            includedFieldNames: includedFieldNames,
            fingerprinter: fingerprinter
        ) {
        case let .unavailable(reason):
            return .failure(reason)
        case let .ready(exactPreview):
            guard let metadata = metadata(for: record) else {
                return .failure(.unresolved)
            }
            let included = exactPreview.includedFieldNames.filter { manifest.allowedFields.contains($0) }
            guard let selectedText = onDeviceSelectedContent(for: record, includedFields: included) else {
                return .failure(.unresolved)
            }
            let localFingerprint = fingerprinter.fingerprint(.init(
                target: metadata.target,
                reviewedVersion: metadata.reviewedVersion,
                evidence: metadata.evidence,
                selectedContent: selectedText
            ))
            let localPreview = AssistantLocalRequestPreview(
                requestID: exactPreview.requestID,
                target: exactPreview.target,
                task: exactPreview.task,
                includedFieldNames: included,
                manifestIdentifier: manifest.identifier,
                manifestVersion: manifest.version,
                manifestSchemaFingerprint: manifest.consentSchemaFingerprint,
                contentFingerprint: localFingerprint,
                selectedTextDigest: selectedTextDigest(selectedText),
                includedContentLength: selectedText.utf8.count
            )
            return .success(.init(
                exactPreview: exactPreview,
                localPreview: localPreview,
                selectedText: selectedText,
                manifest: manifest
            ))
        }
    }

    /// The caller supplies the current exact record or `nil` after an exact-ID
    /// lookup. A same-title record cannot satisfy this check.
    static func validate(
        _ preview: AssistantExactTargetRequestPreview,
        against currentRecord: AssistantExactTargetRecord?,
        fingerprinter: any AssistantExactTargetFingerprinting = SHA256AssistantExactTargetFingerprinter()
    ) -> AssistantExactTargetPreflightAvailability {
        guard let currentRecord else { return .unavailable(.deleted) }
        if let unavailable = unavailableReason(for: currentRecord) {
            return .unavailable(unavailable)
        }
        guard let metadata = metadata(for: currentRecord) else { return .unavailable(.unresolved) }
        guard metadata.target == preview.target else {
            return .unavailable(importedMoveReason(expected: preview.target, actual: metadata.target))
        }
        guard metadata.selectedContent.utf8.count <= maximumSelectedContentLength else {
            return .unavailable(.selectedContentTooLong(limit: maximumSelectedContentLength))
        }
        let currentFingerprint = fingerprinter.fingerprint(
            .init(
                target: metadata.target,
                reviewedVersion: metadata.reviewedVersion,
                evidence: metadata.evidence,
                selectedContent: metadata.selectedContent
            )
        )
        guard currentFingerprint == preview.contentFingerprint else { return .unavailable(.changed) }
        return .ready(preview)
    }

    static func saveAuthority(for target: AssistantExactTargetIdentity) -> AssistantExactTargetSaveAuthority {
        switch target {
        case .uncommittedDraft:
            .reviewedSaveCreatesNewMinderActivity
        case .intakeEnvelope, .importedActivity, .minderActivity, .tripSegment:
            .proposalOnly
        }
    }
}

private extension AssistantExactTargetSaveAuthority {
    var encoding: AssistantExactTargetSaveAuthorityEncoding {
        switch self {
        case .proposalOnly: .proposalOnly
        case .reviewedSaveCreatesNewMinderActivity: .reviewedSaveCreatesNewMinderActivity
        }
    }
}

private struct AssistantExactTargetMetadata {
    let target: AssistantExactTargetIdentity
    let targetName: String
    let reviewedVersion: String
    let evidence: [String]
    let selectedContent: String
    let availableFields: Set<AssistantProposalFieldName>
    let saveAuthority: AssistantExactTargetSaveAuthority
}

private extension AssistantExactTargetAdapter {
    static func unavailableReason(for record: AssistantExactTargetRecord) -> AssistantExactTargetUnavailableReason? {
        switch record {
        case let .importedOccurrence(occurrence) where occurrence.sourceStatus != .active:
            .deleted
        case let .tripSegment(segment) where segment.scheduleResolutionRaw != TripSegmentScheduleResolution.reviewed.rawValue:
            .unreviewedSchedule
        case .importedOccurrence, .minderActivity, .tripSegment, .uncommittedDraft:
            nil
        }
    }

    static func metadata(for record: AssistantExactTargetRecord) -> AssistantExactTargetMetadata? {
        switch record {
        case let .importedOccurrence(occurrence):
            guard occurrence.sourceStatus == .active else { return nil }
            return .init(
                target: .importedActivity(occurrence.id),
                targetName: "Imported calendar occurrence",
                reviewedVersion: occurrenceRevision(occurrence),
                evidence: ["calendar-occurrence", occurrence.id.occurrenceKey, occurrence.sourceStatus.rawValue],
                selectedContent: importedContent(occurrence),
                availableFields: [.title, .start, .end, .allDay, .location, .notes, .packing],
                saveAuthority: .proposalOnly
            )
        case let .minderActivity(activity):
            return .init(
                target: .minderActivity(activity.id),
                targetName: "Minder activity",
                reviewedVersion: "updatedAt:\(activity.updatedAt.timeIntervalSinceReferenceDate)",
                evidence: ["minder-activity", activity.id.uuidString],
                selectedContent: activityContent(activity),
                availableFields: Set(AssistantProposalFieldName.allCases),
                saveAuthority: .proposalOnly
            )
        case let .tripSegment(segment):
            guard segment.scheduleResolutionRaw == TripSegmentScheduleResolution.reviewed.rawValue else { return nil }
            return .init(
                target: .tripSegment(segment.id),
                targetName: "Reviewed trip segment",
                reviewedVersion: "version:\(segment.version)|updatedAt:\(segment.updatedAt.timeIntervalSinceReferenceDate)",
                evidence: ["trip-segment", segment.id.uuidString, "reviewed-schedule"],
                selectedContent: tripContent(segment),
                availableFields: [.title, .start, .end],
                saveAuthority: .proposalOnly
            )
        case let .uncommittedDraft(draft):
            return .init(
                target: .uncommittedDraft(draft.id),
                targetName: "Uncommitted draft",
                reviewedVersion: "reviewedVersion:\(draft.reviewedVersion)",
                evidence: ["uncommitted-draft", draft.id.uuidString],
                selectedContent: draft.selectedContent,
                availableFields: draft.availableFields,
                saveAuthority: .reviewedSaveCreatesNewMinderActivity
            )
        }
    }

    static func importedMoveReason(
        expected: AssistantExactTargetIdentity,
        actual: AssistantExactTargetIdentity
    ) -> AssistantExactTargetUnavailableReason {
        guard case let .importedActivity(expectedIdentity) = expected,
              case let .importedActivity(actualIdentity) = actual,
              expectedIdentity.calendarIdentifier == actualIdentity.calendarIdentifier,
              expectedIdentity.sourceEventIdentifier == actualIdentity.sourceEventIdentifier else {
            return .targetMismatch
        }
        return .moved
    }

    static func occurrenceRevision(_ occurrence: ActivityOccurrence) -> String {
        [
            occurrence.id.occurrenceKey,
            occurrence.title,
            String(occurrence.start.timeIntervalSinceReferenceDate),
            String(occurrence.end.timeIntervalSinceReferenceDate),
            occurrence.locationName ?? "",
            occurrence.notes.joined(separator: "\u{1F}"),
            occurrence.packingItems.joined(separator: "\u{1F}"),
            String(occurrence.isAllDay),
        ].joined(separator: "\u{1E}")
    }

    static func importedContent(_ occurrence: ActivityOccurrence) -> String {
        [occurrence.title, occurrence.locationName ?? "", occurrence.notes.joined(separator: "\n"), occurrence.packingItems.joined(separator: "\n")].joined(separator: "\n")
    }

    static func activityContent(_ activity: MinderActivity) -> String {
        [activity.title, activity.locationName, activity.people.joined(separator: "\n"), activity.notes.joined(separator: "\n"), activity.packingItems.joined(separator: "\n"), activity.reminders.joined(separator: "\n"), activity.tasks.joined(separator: "\n")].joined(separator: "\n")
    }

    static func tripContent(_ segment: TripSegment) -> String {
        [segment.title, segment.reviewedStartWallTime, segment.reviewedEndWallTime].joined(separator: "\n")
    }

    static func onDeviceSelectedContent(
        for record: AssistantExactTargetRecord,
        includedFields: [AssistantProposalFieldName]
    ) -> String? {
        guard !includedFields.isEmpty else { return nil }
        let values: [AssistantProposalFieldName: String]
        switch record {
        case let .importedOccurrence(occurrence):
            values = [.title: occurrence.title, .location: occurrence.locationName ?? "", .notes: occurrence.notes.joined(separator: "\n"), .packing: occurrence.packingItems.joined(separator: "\n"), .start: String(occurrence.start.timeIntervalSinceReferenceDate), .end: String(occurrence.end.timeIntervalSinceReferenceDate), .allDay: String(occurrence.isAllDay)]
        case let .minderActivity(activity):
            values = [.title: activity.title, .location: activity.locationName, .notes: activity.notes.joined(separator: "\n"), .packing: activity.packingItems.joined(separator: "\n"), .people: activity.people.joined(separator: "\n"), .reminders: activity.reminders.joined(separator: "\n"), .tasks: activity.tasks.joined(separator: "\n")]
        case let .tripSegment(segment):
            values = [.title: segment.title, .start: segment.reviewedStartWallTime, .end: segment.reviewedEndWallTime]
        case let .uncommittedDraft(draft):
            // The legacy draft has one raw field. It is eligible only when its
            // complete declared boundary is authorized; it cannot be sliced.
            guard Set(includedFields) == draft.availableFields else { return nil }
            return "selectedText:\n\(draft.selectedContent)"
        }
        let pairs = includedFields.compactMap { field -> String? in
            guard let value = values[field] else { return nil }
            return "\(field.rawValue):\n\(value)"
        }
        return pairs.count == includedFields.count ? pairs.joined(separator: "\n\n") : nil
    }

    static func selectedTextDigest(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        return "on-device-selected-text-v1:\(digest)"
    }
}

private extension AssistantExactTargetIdentity {
    var fingerprintIdentity: String {
        switch self {
        case let .intakeEnvelope(id): "intakeEnvelope:\(id.uuidString)"
        case let .uncommittedDraft(id): "uncommittedDraft:\(id.uuidString)"
        case let .minderActivity(id): "minderActivity:\(id.uuidString)"
        case let .tripSegment(id): "tripSegment:\(id.uuidString)"
        case let .importedActivity(identity):
            "importedActivity:\(identity.calendarIdentifier):\(identity.sourceEventIdentifier):\(identity.occurrenceStart.timeIntervalSinceReferenceDate)"
        }
    }
}

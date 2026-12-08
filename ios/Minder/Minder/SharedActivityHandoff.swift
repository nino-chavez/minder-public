import Foundation
import SwiftUI
import SwiftData

/// The host-side presentation of one pending Share envelope. It intentionally
/// remains a proposal until the existing Minder activity editor is reviewed and saved.
struct SharedActivityIncomingContext: Identifiable, Equatable {
    let id: UUID
    let pendingDraft: SharePendingDraft
    let editorDraft: MinderActivityDraft
    let usesDefaultEndTime: Bool

    init(envelope: SharePendingDraftEnvelope) {
        id = envelope.id
        pendingDraft = envelope.draft
        let pendingDraft = envelope.draft
        let travelProposal = TravelIntakePresentation.proposal(for: pendingDraft)

        var draft = MinderActivityDraft.new(on: .now)
        draft.title = TravelIntakePresentation.proposedTitle(for: travelProposal)
            ?? ShareIntakePresentation.proposedTitle(for: pendingDraft)
        draft.locationName = pendingDraft.location ?? ""
        draft.people = pendingDraft.people
        draft.notes = Self.sourceNotes(for: pendingDraft, travelProposal: travelProposal)

        switch pendingDraft.proposedTime?.precision {
        case .exact:
            let start = pendingDraft.proposedTime?.date
            draft.scheduleKind = .timed
            draft.start = start
            draft.end = start?.addingTimeInterval(TimeInterval(pendingDraft.proposedDurationMinutes ?? 60) * 60)
            usesDefaultEndTime = pendingDraft.proposedDurationMinutes == nil
        case .dateOnly:
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: pendingDraft.context.timeZoneIdentifier) ?? .current
            let start = pendingDraft.proposedTime?.dateComponents.flatMap(calendar.date(from:)).map(calendar.startOfDay(for:))
            draft.scheduleKind = .allDay
            draft.start = start
            draft.end = start.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
            usesDefaultEndTime = false
        case .ambiguous, .none:
            draft.scheduleKind = .unscheduled
            draft.start = nil
            draft.end = nil
            usesDefaultEndTime = false
        }

        editorDraft = draft
    }

    private static func sourceNotes(for pendingDraft: SharePendingDraft, travelProposal: TravelIntakeProposal?) -> [String] {
        var notes = travelProposal.map { TravelIntakePresentation.notes(from: $0, appendingTo: pendingDraft.notes) }
            ?? pendingDraft.notes
        // A recognized travel proposal persists its reviewed fields and safe
        // source reference, not the selected confirmation text. Other Share
        // content keeps the existing review context unchanged.
        if travelProposal == nil {
            append("Shared selection: \(pendingDraft.rawSelection)", to: &notes)
        }
        if let sourceURL = pendingDraft.sourceURL {
            append("Shared source URL: \(sourceURL.absoluteString)", to: &notes)
        }
        if let metadata = pendingDraft.adapterMetadata {
            append("Shared extraction: \(metadata.sourceDescription)", to: &notes)
        }
        return notes
    }

    private static func append(_ line: String, to notes: inout [String]) {
        guard !notes.contains(line) else { return }
        notes.append(line)
    }

    var uncertaintyDescriptions: [String] {
        pendingDraft.uncertainties.map { uncertainty in
            switch uncertainty {
            case .noTimeProvided: "No time was found. This stays unscheduled until you choose a time."
            case .ambiguousTimePhrase: "The shared time is ambiguous. This stays unscheduled until you choose a time."
            case .noLocationDetected: "No location was found."
            case .noPeopleDetected: "No people were found."
            case .unstructuredText: "The shared text was not structured into fields."
            case .multipleTimesDetected: "Multiple times were found. Minder used the appointment text nearest these details; check it before saving."
            case .inferredLocationPhrase: "The location came from an ‘at …’ phrase. Check it before saving."
            case .inferredYear: "The year was inferred from when this item was shared. Check it before saving."
            }
        } + (pendingDraft.adapterMetadata?.uncertaintyDescriptions ?? [])
            + (travelProposal?.uncertainties.map(TravelIntakePresentation.uncertaintyDescription) ?? [])
    }

    var adapterMetadata: ShareIntakeAdapterMetadata? { pendingDraft.adapterMetadata }

    var travelProposal: TravelIntakeProposal? {
        TravelIntakePresentation.proposal(for: pendingDraft)
    }

    var proposedTimeDescription: String {
        guard let proposedTime = pendingDraft.proposedTime else { return "No time extracted" }
        switch proposedTime.precision {
        case .exact:
            return "Exact time extracted: \(proposedTime.sourceText)"
        case .dateOnly:
            return "Date extracted: \(proposedTime.sourceText)"
        case .ambiguous:
            return "Ambiguous time text: \(proposedTime.sourceText)"
        }
    }
}

/// Keeps the App Group persistence boundary out of Today. The queue API can
/// evolve independently of editor presentation without changing routing code.
struct SharedActivityPendingLoader {
    let groupIdentifier = "group.com.ninochavez.Minder"
    private let containerURLOverride: URL?

    init(containerURL: URL? = nil) {
        containerURLOverride = containerURL
    }

    private var containerURL: URL? {
        containerURLOverride ?? FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
    }

    func pendingForEditor(excluding excludedIDs: Set<UUID> = []) throws -> SharedActivityIncomingContext? {
        guard let containerURL else {
            return nil
        }
        let store = SharePendingDraftStore(containerURL: containerURL)
        guard let envelope = try store.peek(excluding: excludedIDs) else { return nil }
        return SharedActivityIncomingContext(envelope: envelope)
    }

    @discardableResult
    func consume(id: UUID) throws -> Bool {
        guard let containerURL else {
            return false
        }
        return try SharePendingDraftStore(containerURL: containerURL).consume(id: id) != nil
    }

    func clearAll() throws {
        guard let containerURL else { return }
        try SharePendingDraftStore(containerURL: containerURL).clear()
        try ShareFinalizedActivityCommandStore(containerURL: containerURL).clear()
    }
}

/// Host-only ingestion for Share-sheet actions that were explicitly completed.
/// The command UUID becomes the Minder activity UUID, making retries after a
/// crash idempotent: a previously saved activity is detected before the queue
/// file is removed.
@MainActor
struct SharedActivityFinalizedImporter {
    let groupIdentifier = "group.com.ninochavez.Minder"
    private let containerURLOverride: URL?

    init(containerURL: URL? = nil) {
        containerURLOverride = containerURL
    }

    @discardableResult
    func ingestPendingCommands(in modelContext: ModelContext) throws -> [MinderActivity] {
        guard let containerURL = containerURLOverride ?? FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupIdentifier
        ) else {
            return []
        }
        let store = ShareFinalizedActivityCommandStore(containerURL: containerURL)
        var ingested: [MinderActivity] = []

        while let command = try store.load() {
            let commandID = command.id
            var descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == commandID })
            descriptor.fetchLimit = 1
            if let existing = try modelContext.fetch(descriptor).first {
                // The save completed before a prior interruption. Removing the
                // command now cannot create a duplicate activity.
                guard try store.consume(id: command.id) else { break }
                ingested.append(existing)
                continue
            }

            let activity = MinderActivity(
                id: command.id,
                title: command.title,
                scheduleKind: scheduleKind(for: command),
                start: command.start,
                end: command.end,
                timeZoneIdentifier: command.scheduleKind == .unscheduled ? nil : TimeZone.current.identifier,
                locationName: command.location,
                people: command.people,
                notes: notes(for: command),
                createdAt: command.createdAt,
                updatedAt: .now
            )
            modelContext.insert(activity)
            try modelContext.save()
            guard try store.consume(id: command.id) else {
                // The activity is durable. A later activation will find it by
                // UUID and remove the still-pending command without duplicating.
                break
            }
            ingested.append(activity)
        }
        return ingested
    }

    private func scheduleKind(for command: ShareFinalizedActivityCommand) -> MinderActivityScheduleKind {
        switch command.scheduleKind {
        case .unscheduled: .unscheduled
        case .timed: .timed
        case .allDay: .allDay
        }
    }

    private func notes(for command: ShareFinalizedActivityCommand) -> [String] {
        var notes = command.notes
        // Preserve the same travel-retention boundary after the Share command
        // crosses into the host process.
        if command.retainsRawSelection ?? true {
            append("Shared selection: \(command.rawSelection)", to: &notes)
        }
        if let sourceURL = command.sourceURL {
            append("Shared source URL: \(sourceURL.absoluteString)", to: &notes)
        }
        return notes
    }

    private func append(_ line: String, to notes: inout [String]) {
        guard !notes.contains(line) else { return }
        notes.append(line)
    }
}

struct SharedActivityIncomingSummary: View {
    let context: SharedActivityIncomingContext

    var body: some View {
        Section("Shared selection — review before saving") {
            MinderStatusBadge(title: "Draft only · not saved", systemImage: "doc.text", tone: .violet)
                .accessibilityIdentifier("shared-pending-not-saved")
            Text("Nothing has been added to Minder yet.")
                .font(.subheadline.weight(.semibold))

            if let travelProposal = context.travelProposal {
                TravelReviewFactsView(proposal: travelProposal)
            }

            LabeledContent("Raw selection") {
                Text(context.pendingDraft.rawSelection)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("shared-pending-raw-selection")
            }
            if let sourceURL = context.pendingDraft.sourceURL {
                LabeledContent("Source URL") {
                    Text(sourceURL.absoluteString)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("shared-pending-source-url")
                }
            }
            if let metadata = context.adapterMetadata {
                LabeledContent("Extraction") {
                    Text(metadata.isOnDevice ? "\(metadata.adapterKind) on this device" : metadata.adapterKind)
                        .accessibilityIdentifier("shared-pending-extraction")
                }
                LabeledContent("Source privacy") {
                    Text(metadata.originalContentRetained ? "Original selected content retained" : "Original selected content was not retained")
                        .accessibilityIdentifier("shared-pending-source-privacy")
                }
                Text(metadata.sourceDescription)
                    .font(.subheadline)
                    .accessibilityIdentifier("shared-pending-extraction-source")
            }
            LabeledContent("Time") {
                Text(context.proposedTimeDescription)
                    .accessibilityIdentifier("shared-pending-time")
            }
            LabeledContent("Location") {
                Text(context.pendingDraft.location ?? "No location extracted")
                    .accessibilityIdentifier("shared-pending-location")
            }
            LabeledContent("People") {
                Text(context.pendingDraft.people.isEmpty ? "No people extracted" : context.pendingDraft.people.joined(separator: ", "))
                    .accessibilityIdentifier("shared-pending-people")
            }
            LabeledContent("Notes") {
                Text(context.pendingDraft.notes.isEmpty ? "No notes extracted" : context.pendingDraft.notes.joined(separator: "\n"))
                    .accessibilityIdentifier("shared-pending-notes")
            }
            if context.usesDefaultEndTime {
                Text("End time needs review. Minder used a one-hour placeholder; it was not extracted from the shared selection.")
                    .accessibilityIdentifier("shared-pending-end-needs-review")
            }
            if !context.uncertaintyDescriptions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Needs your review").font(.subheadline.weight(.semibold))
                    ForEach(context.uncertaintyDescriptions, id: \.self) { uncertainty in
                        Label(uncertainty, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.minderGold)
                    }
                }
                .accessibilityIdentifier("shared-pending-uncertainties")
            }
        }
    }
}

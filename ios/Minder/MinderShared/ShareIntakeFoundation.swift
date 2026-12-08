import Foundation

/// The only values a Share extension is allowed to hand to Minder before the
/// user reviews them. This type intentionally excludes activities and SwiftData.
nonisolated enum ShareIntakeSelection: Equatable {
    case plainText(String)
    case url(URL)
}

nonisolated enum ShareIntakeError: Error, Equatable {
    case unsupportedURL
    case payloadTooLarge
}

nonisolated enum ShareIntakeLimits {
    static let maximumSelectionBytes = 64_000
    static let maximumEnvelopeBytes = 128_000
}

/// The finalized, user-edited result from the Share sheet. It is deliberately
/// a command rather than a SwiftData model so the extension never opens the
/// host database or writes to EventKit.
nonisolated struct ShareFinalizedActivityCommand: Codable, Equatable, Sendable {
    nonisolated enum ScheduleKind: String, Codable, Sendable {
        case unscheduled
        case timed
        case allDay
    }

    static let currentVersion = 1

    let id: UUID
    let version: Int
    let createdAt: Date
    let title: String
    let scheduleKind: ScheduleKind
    let start: Date?
    let end: Date?
    let location: String
    let people: [String]
    let notes: [String]
    let rawSelection: String
    /// `nil` preserves compatibility with commands written before this field.
    /// Those commands kept the prior raw-selection behavior.
    let retainsRawSelection: Bool?
    let sourceURL: URL?
    let uncertainties: [ShareDraftUncertainty]

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        title: String,
        scheduleKind: ScheduleKind,
        start: Date?,
        end: Date?,
        location: String,
        people: [String],
        notes: [String],
        source: SharePendingDraft
    ) {
        self.id = id
        version = Self.currentVersion
        self.createdAt = createdAt
        self.title = title
        self.scheduleKind = scheduleKind
        self.start = start
        self.end = end
        self.location = location
        self.people = people
        self.notes = notes
        let isRecognizedTravel = TravelIntakeParser.parse(
            text: source.rawSelection,
            explicitSourceURL: source.sourceURL
        ) != nil
        retainsRawSelection = !isRecognizedTravel
        rawSelection = isRecognizedTravel ? "" : source.rawSelection
        sourceURL = source.sourceURL
        uncertainties = source.uncertainties
    }
}

nonisolated struct ShareIntakeContext: Codable, Equatable, Sendable {
    let localeIdentifier: String
    let timeZoneIdentifier: String
    /// Anchors yearless natural-language dates without relying on the process clock.
    /// Optional so drafts queued by earlier builds remain decodable.
    let referenceDate: Date?

    init(
        localeIdentifier: String = Locale.current.identifier,
        timeZoneIdentifier: String = TimeZone.current.identifier,
        referenceDate: Date? = .now
    ) {
        self.localeIdentifier = localeIdentifier
        self.timeZoneIdentifier = timeZoneIdentifier
        self.referenceDate = referenceDate
    }
}

nonisolated struct ShareProposedTime: Codable, Equatable, Sendable {
    nonisolated enum Precision: String, Codable, Sendable {
        case exact
        case dateOnly
        case ambiguous
    }

    let precision: Precision
    let date: Date?
    let dateComponents: DateComponents?
    let sourceText: String

    static func exact(_ date: Date, sourceText: String) -> Self {
        .init(precision: .exact, date: date, dateComponents: nil, sourceText: sourceText)
    }

    static func dateOnly(_ components: DateComponents, sourceText: String) -> Self {
        .init(precision: .dateOnly, date: nil, dateComponents: components, sourceText: sourceText)
    }

    static func ambiguous(_ sourceText: String) -> Self {
        .init(precision: .ambiguous, date: nil, dateComponents: nil, sourceText: sourceText)
    }
}

nonisolated enum ShareDraftUncertainty: String, Codable, CaseIterable, Sendable {
    case noTimeProvided
    case ambiguousTimePhrase
    case noLocationDetected
    case noPeopleDetected
    case unstructuredText
    case multipleTimesDetected
    case inferredLocationPhrase
    case inferredYear
}

/// Extraction facts that must follow a pending share into the host review.
/// This is deliberately text-only metadata: it never contains source bytes,
/// a file URL, or a Photos-library reference.
nonisolated struct ShareIntakeAdapterMetadata: Codable, Equatable, Sendable {
    let adapterKind: String
    let isOnDevice: Bool
    let originalContentRetained: Bool
    let declaredTypeIdentifier: String?
    let recognitionStatus: String
    let lowestRecognitionConfidence: Float?
    let sourceDescription: String
    let uncertaintyDescriptions: [String]
}

/// A proposal, not an activity. Every field came directly from the selection;
/// absent values stay absent for the review UI to resolve.
nonisolated struct SharePendingDraft: Codable, Equatable, Sendable {
    let rawSelection: String
    let proposedTime: ShareProposedTime?
    let proposedDurationMinutes: Int?
    let location: String?
    let people: [String]
    let notes: [String]
    let sourceURL: URL?
    let context: ShareIntakeContext
    let uncertainties: [ShareDraftUncertainty]
    /// Optional for backward-compatible decoding of durable drafts created
    /// before an adapter needed extra provenance in the host review.
    let adapterMetadata: ShareIntakeAdapterMetadata?

    init(
        rawSelection: String,
        proposedTime: ShareProposedTime?,
        proposedDurationMinutes: Int? = nil,
        location: String?,
        people: [String],
        notes: [String],
        sourceURL: URL?,
        context: ShareIntakeContext,
        uncertainties: [ShareDraftUncertainty],
        adapterMetadata: ShareIntakeAdapterMetadata? = nil
    ) {
        self.rawSelection = rawSelection
        self.proposedTime = proposedTime
        self.proposedDurationMinutes = proposedDurationMinutes
        self.location = location
        self.people = people
        self.notes = notes
        self.sourceURL = sourceURL
        self.context = context
        self.uncertainties = uncertainties
        self.adapterMetadata = adapterMetadata
    }

    func attaching(adapterMetadata: ShareIntakeAdapterMetadata) -> Self {
        .init(
            rawSelection: rawSelection,
            proposedTime: proposedTime,
            proposedDurationMinutes: proposedDurationMinutes,
            location: location,
            people: people,
            notes: notes,
            sourceURL: sourceURL,
            context: context,
            uncertainties: uncertainties,
            adapterMetadata: adapterMetadata
        )
    }
}

nonisolated struct SharePendingDraftEnvelope: Codable, Equatable, Sendable {
    static let currentVersion = 1

    let id: UUID
    let version: Int
    let createdAt: Date
    let expiresAt: Date
    let draft: SharePendingDraft
}

enum ShareIntakeParser {
    nonisolated static func parse(
        _ selection: ShareIntakeSelection,
        context: ShareIntakeContext = .init()
    ) throws -> SharePendingDraft {
        let rawSelection: String
        let sourceURL: URL?

        switch selection {
        case .plainText(let text):
            rawSelection = text
            sourceURL = firstHTTPURL(in: text)
        case .url(let url):
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                throw ShareIntakeError.unsupportedURL
            }
            rawSelection = url.absoluteString
            sourceURL = url
        }

        guard rawSelection.lengthOfBytes(using: .utf8) <= ShareIntakeLimits.maximumSelectionBytes else {
            throw ShareIntakeError.payloadTooLarge
        }

        let fields = labeledFields(in: rawSelection)
        let detectedTime = detectedTime(in: rawSelection, context: context)
        let proposedTime = detectedTime?.proposal
        let proposedDurationMinutes = proposedDurationMinutes(in: rawSelection, within: detectedTime?.blockRange)
        let labeledLocation = fields["location"].flatMap(nonEmpty)
        let inferredLocation = detectedTime.flatMap {
            naturalLocation(in: rawSelection, after: $0.range, within: $0.blockRange)
        }
        let location = labeledLocation ?? inferredLocation
        let people = fields["people"].map(commaSeparated) ?? []
        let notes = fields["notes"].flatMap(nonEmpty).map { [$0] } ?? []
        var uncertainties: [ShareDraftUncertainty] = []

        if proposedTime == nil {
            uncertainties.append(.noTimeProvided)
        } else if proposedTime?.precision == .ambiguous {
            uncertainties.append(.ambiguousTimePhrase)
        }
        if location == nil { uncertainties.append(.noLocationDetected) }
        if people.isEmpty { uncertainties.append(.noPeopleDetected) }
        if (detectedTime?.matchCount ?? 0) > 1 { uncertainties.append(.multipleTimesDetected) }
        if labeledLocation == nil, inferredLocation != nil { uncertainties.append(.inferredLocationPhrase) }
        if detectedTime?.inferredYear == true { uncertainties.append(.inferredYear) }
        if fields.isEmpty, sourceURL == nil, proposedTime == nil, location == nil {
            uncertainties.append(.unstructuredText)
        }

        return SharePendingDraft(
            rawSelection: rawSelection,
            proposedTime: proposedTime,
            proposedDurationMinutes: proposedDurationMinutes,
            location: location,
            people: people,
            notes: notes,
            sourceURL: sourceURL,
            context: context,
            uncertainties: uncertainties
        )
    }

    private nonisolated static func labeledFields(in text: String) -> [String: String] {
        var fields: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let pieces = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pieces.count == 2 else { continue }
            let key = pieces[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard ["location", "people", "notes"].contains(key) else { continue }
            let value = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { fields[key] = value }
        }
        return fields
    }

    private struct DetectedTime {
        let proposal: ShareProposedTime
        let range: Range<String.Index>
        let blockRange: Range<String.Index>?
        let matchCount: Int
        let inferredYear: Bool
    }

    private nonisolated static func detectedTime(in text: String, context: ShareIntakeContext) -> DetectedTime? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else {
            return nil
        }
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> (Date, Range<String.Index>, String, Range<String.Index>?, Bool)? in
            guard let date = match.date, let range = Range(match.range, in: text) else { return nil }
            let source = String(text[range])
            let inferredYear = firstMatch("\\b\\d{4}\\b", in: source) == nil
            return (
                dateInContext(date, sourceText: source, inferredYear: inferredYear, context: context),
                range,
                source,
                appointmentBlockRange(in: text, containing: range),
                inferredYear
            )
        }
        let explicitCalendarMatches = matches.filter { hasExplicitCalendarDate($0.2) }
        let appointmentMatches = explicitCalendarMatches.filter { $0.3 != nil }
        let eligibleMatches = !appointmentMatches.isEmpty
            ? appointmentMatches
            : (explicitCalendarMatches.isEmpty ? matches : explicitCalendarMatches)
        guard let selected = eligibleMatches.max(by: { $0.1.lowerBound < $1.1.lowerBound }) else { return nil }

        if explicitCalendarMatches.isEmpty {
            return .init(
                proposal: .ambiguous(selected.2),
                range: selected.1,
                blockRange: selected.3,
                matchCount: eligibleMatches.count,
                inferredYear: selected.4
            )
        }
        if hasClockTime(selected.2) {
            return .init(
                proposal: .exact(selected.0, sourceText: selected.2),
                range: selected.1,
                blockRange: selected.3,
                matchCount: eligibleMatches.count,
                inferredYear: selected.4
            )
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: context.timeZoneIdentifier) ?? .current
        let components = calendar.dateComponents([.year, .month, .day], from: selected.0)
        return .init(
            proposal: .dateOnly(components, sourceText: selected.2),
            range: selected.1,
            blockRange: selected.3,
            matchCount: eligibleMatches.count,
            inferredYear: selected.4
        )
    }

    private nonisolated static func dateInContext(
        _ detectedDate: Date,
        sourceText: String,
        inferredYear: Bool,
        context: ShareIntakeContext
    ) -> Date {
        let sourceComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: detectedDate)
        var targetCalendar = Calendar(identifier: .gregorian)
        targetCalendar.timeZone = TimeZone(identifier: context.timeZoneIdentifier) ?? .current
        guard inferredYear, let referenceDate = context.referenceDate else {
            return targetCalendar.date(from: sourceComponents) ?? detectedDate
        }

        let referenceYear = targetCalendar.component(.year, from: referenceDate)
        let expectedWeekday = weekdayNumber(in: sourceText)
        let candidates = ((referenceYear - 1)...(referenceYear + 1)).compactMap { year -> Date? in
            var components = sourceComponents
            components.year = year
            guard let candidate = targetCalendar.date(from: components) else { return nil }
            if let expectedWeekday, targetCalendar.component(.weekday, from: candidate) != expectedWeekday {
                return nil
            }
            return candidate
        }
        return candidates.min(by: {
            abs($0.timeIntervalSince(referenceDate)) < abs($1.timeIntervalSince(referenceDate))
        }) ?? targetCalendar.date(from: sourceComponents) ?? detectedDate
    }

    private nonisolated static func weekdayNumber(in text: String) -> Int? {
        let weekdays = [
            "sun(?:day)?": 1, "mon(?:day)?": 2, "tue(?:sday)?": 3,
            "wed(?:nesday)?": 4, "thu(?:rsday)?": 5, "fri(?:day)?": 6,
            "sat(?:urday)?": 7
        ]
        for (pattern, value) in weekdays {
            if firstMatch("\\b\(pattern)\\b", in: text) != nil { return value }
        }
        return nil
    }

    private nonisolated static func hasClockTime(_ text: String) -> Bool {
        firstMatch("\\b(?:\\d{1,2}:\\d{2}|\\d{1,2}\\s*(?:a\\.?m\\.?|p\\.?m\\.?))\\b", in: text) != nil
    }

    private nonisolated static func hasExplicitCalendarDate(_ text: String) -> Bool {
        firstMatch(
            "\\b(?:\\d{4}-\\d{2}-\\d{2}|jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\b",
            in: text
        ) != nil
    }

    private nonisolated static func appointmentBlockRange(
        in text: String,
        containing timeRange: Range<String.Index>
    ) -> Range<String.Index>? {
        guard let start = text.range(
            of: "Appointment Reminder:",
            options: [.caseInsensitive, .backwards],
            range: text.startIndex..<timeRange.lowerBound
        )?.lowerBound else {
            return nil
        }
        let next = text.range(
            of: "Appointment Reminder:",
            options: .caseInsensitive,
            range: timeRange.upperBound..<text.endIndex
        )?.lowerBound ?? text.endIndex
        return start..<next
    }

    private nonisolated static func proposedDurationMinutes(
        in text: String,
        within blockRange: Range<String.Index>?
    ) -> Int? {
        let relevantText = blockRange.map { String(text[$0]) } ?? text
        guard let match = firstMatch("\\b\\d{1,3}\\s*(?:min|mins|minute|minutes)\\b", in: relevantText),
              let number = firstMatch("\\d{1,3}", in: match).flatMap(Int.init),
              (1...(24 * 60)).contains(number) else {
            return nil
        }
        return number
    }

    private nonisolated static func naturalLocation(
        in text: String,
        after timeRange: Range<String.Index>,
        within blockRange: Range<String.Index>?
    ) -> String? {
        let end = blockRange?.upperBound ?? text.endIndex
        guard timeRange.upperBound <= end else { return nil }
        let tail = String(text[timeRange.upperBound..<end])
        guard let phrase = firstMatch("^\\s*(?:at|@)\\s+.+", in: tail) else { return nil }
        var withoutPrefix = phrase.replacingOccurrences(
            of: "^\\s*(?:at|@)\\s+",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        for marker in ["Replies will", "Reply ", "This is an automated", "automated message"] {
            if let range = withoutPrefix.range(of: marker, options: .caseInsensitive) {
                withoutPrefix = String(withoutPrefix[..<range.lowerBound])
            }
        }
        let cleaned = withoutPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        return nonEmpty(cleaned.hasSuffix(".") ? String(cleaned.dropLast()) : cleaned)
    }

    private nonisolated static func dateTime(_ text: String, context: ShareIntakeContext) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: context.timeZoneIdentifier) ?? .current
        formatter.dateFormat = text.contains("T") ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd HH:mm"
        return formatter.date(from: String(text.prefix(16)))
    }

    private nonisolated static func dateComponents(_ text: String) -> DateComponents? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        return components
    }

    private nonisolated static func firstHTTPURL(in text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        return detector?.firstMatch(in: text, options: [], range: range)?.url.flatMap { url in
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
            return url
        }
    }

    private nonisolated static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[range])
    }

    private nonisolated static func nonEmpty(_ value: String) -> String? {
        value.isEmpty ? nil : value
    }

    private nonisolated static func commaSeparated(_ value: String) -> [String] {
        value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

/// Combines explicit attributed content with provider values without claiming
/// any additional source types. Provider order is retained and attributed text
/// is appended only when the same plain text is not already present.
enum ShareIntakeSelectionMerge {
    nonisolated static func includingAttributedText(
        _ attributedText: String?,
        in providerSelections: [ShareIntakeSelection]
    ) -> [ShareIntakeSelection] {
        guard let attributedText = attributedText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !attributedText.isEmpty else {
            return providerSelections
        }

        let isDuplicate = providerSelections.contains { selection in
            guard case .plainText(let text) = selection else { return false }
            return text.trimmingCharacters(in: .whitespacesAndNewlines) == attributedText
        }
        return isDuplicate ? providerSelections : providerSelections + [.plainText(attributedText)]
    }
}

/// File-backed handoff for the Share extension. Each envelope has its own
/// atomic file, so a later share can never overwrite an earlier one.
struct SharePendingDraftStore {
    enum StoreError: Error, Equatable {
        case envelopeTooLarge
    }

    let containerURL: URL
    private let fileManager: FileManager

    init(containerURL: URL, fileManager: FileManager = .default) {
        self.containerURL = containerURL
        self.fileManager = fileManager
    }

    func enqueue(
        _ draft: SharePendingDraft,
        now: Date = .now,
        lifetime: TimeInterval? = 60 * 60 * 24
    ) throws -> SharePendingDraftEnvelope {
        let envelope = SharePendingDraftEnvelope(
            id: UUID(),
            version: SharePendingDraftEnvelope.currentVersion,
            createdAt: now,
            expiresAt: lifetime.map { now.addingTimeInterval($0) } ?? .distantFuture,
            draft: draft
        )
        let data = try JSONEncoder().encode(envelope)
        guard data.count <= ShareIntakeLimits.maximumEnvelopeBytes else { throw StoreError.envelopeTooLarge }
        try fileManager.createDirectory(at: queueDirectoryURL, withIntermediateDirectories: true)
        try data.write(to: fileURL(for: envelope.id), options: .atomic)
        return envelope
    }

    /// Peeks at the oldest valid share. Invalid and expired files are removed
    /// during the scan so they cannot block later valid shares.
    func load(now: Date = .now) throws -> SharePendingDraftEnvelope? {
        try peek(excluding: [], now: now)
    }

    /// Peeks at the oldest valid share that is eligible in this host session.
    /// Exclusion never removes or reorders durable queue files.
    func peek(
        excluding excludedIDs: Set<UUID>,
        now: Date = .now
    ) throws -> SharePendingDraftEnvelope? {
        try validEntries(now: now).first(where: { !excludedIDs.contains($0.envelope.id) })?.envelope
    }

    /// Returns the oldest valid envelope once and removes only that file.
    func consume(now: Date = .now) throws -> SharePendingDraftEnvelope? {
        guard let entry = try validEntries(now: now).first else { return nil }
        try fileManager.removeItem(at: entry.url)
        return entry.envelope
    }

    /// Removes only the envelope the reviewer resolved. A missing, expired, or
    /// invalid identifier returns nil and never advances the FIFO queue.
    func consume(id: UUID, now: Date = .now) throws -> SharePendingDraftEnvelope? {
        guard let entry = try validEntries(now: now).first(where: { $0.envelope.id == id }) else {
            return nil
        }
        try fileManager.removeItem(at: entry.url)
        return entry.envelope
    }

    func clear() throws {
        guard fileManager.fileExists(atPath: queueDirectoryURL.path) else { return }
        try fileManager.removeItem(at: queueDirectoryURL)
    }

    /// Internal so deterministic tests can place malformed and future-version
    /// files into the queue without expanding the production API.
    var queueDirectoryURL: URL {
        containerURL.appending(path: "pending-share-drafts", directoryHint: .isDirectory)
    }

    private func fileURL(for id: UUID) -> URL {
        queueDirectoryURL.appending(path: "\(id.uuidString.lowercased()).json")
    }

    private func validEntries(now: Date) throws -> [(envelope: SharePendingDraftEnvelope, url: URL)] {
        guard fileManager.fileExists(atPath: queueDirectoryURL.path) else { return [] }
        let urls = try fileManager.contentsOfDirectory(
            at: queueDirectoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension == "json" }

        var entries: [(envelope: SharePendingDraftEnvelope, url: URL)] = []
        for url in urls {
            guard let data = try? Data(contentsOf: url), data.count <= ShareIntakeLimits.maximumEnvelopeBytes else {
                try? fileManager.removeItem(at: url)
                continue
            }
            if let version = Self.encodedVersion(in: data), version > SharePendingDraftEnvelope.currentVersion {
                continue
            }
            guard let envelope = try? JSONDecoder().decode(SharePendingDraftEnvelope.self, from: data),
                  envelope.version == SharePendingDraftEnvelope.currentVersion,
                  envelope.expiresAt > now else {
                try? fileManager.removeItem(at: url)
                continue
            }
            entries.append((envelope, url))
        }

        return entries.sorted { lhs, rhs in
            if lhs.envelope.createdAt != rhs.envelope.createdAt {
                return lhs.envelope.createdAt < rhs.envelope.createdAt
            }
            return lhs.envelope.id.uuidString < rhs.envelope.id.uuidString
        }
    }

    private static func encodedVersion(in data: Data) -> Int? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["version"] as? Int
    }
}

/// A second App Group queue for commands the person completed in the Share
/// sheet. The host consumes these only after its own SwiftData save succeeds.
struct ShareFinalizedActivityCommandStore {
    enum StoreError: Error, Equatable {
        case commandTooLarge
    }

    let containerURL: URL
    private let fileManager: FileManager

    init(containerURL: URL, fileManager: FileManager = .default) {
        self.containerURL = containerURL
        self.fileManager = fileManager
    }

    func enqueue(_ command: ShareFinalizedActivityCommand) throws {
        let data = try JSONEncoder().encode(command)
        guard data.count <= ShareIntakeLimits.maximumEnvelopeBytes else { throw StoreError.commandTooLarge }
        try fileManager.createDirectory(at: queueDirectoryURL, withIntermediateDirectories: true)
        try data.write(to: fileURL(for: command.id), options: .atomic)
    }

    func load() throws -> ShareFinalizedActivityCommand? {
        try validEntries().first?.command
    }

    @discardableResult
    func consume(id: UUID) throws -> Bool {
        guard let entry = try validEntries().first(where: { $0.command.id == id }) else { return false }
        try fileManager.removeItem(at: entry.url)
        return true
    }

    func clear() throws {
        guard fileManager.fileExists(atPath: queueDirectoryURL.path) else { return }
        try fileManager.removeItem(at: queueDirectoryURL)
    }

    var queueDirectoryURL: URL {
        containerURL.appending(path: "finalized-share-commands", directoryHint: .isDirectory)
    }

    private func fileURL(for id: UUID) -> URL {
        queueDirectoryURL.appending(path: "\(id.uuidString.lowercased()).json")
    }

    private func validEntries() throws -> [(command: ShareFinalizedActivityCommand, url: URL)] {
        guard fileManager.fileExists(atPath: queueDirectoryURL.path) else { return [] }
        let urls = try fileManager.contentsOfDirectory(
            at: queueDirectoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension == "json" }

        var entries: [(command: ShareFinalizedActivityCommand, url: URL)] = []
        for url in urls {
            guard let data = try? Data(contentsOf: url), data.count <= ShareIntakeLimits.maximumEnvelopeBytes else {
                try? fileManager.removeItem(at: url)
                continue
            }
            if let version = Self.encodedVersion(in: data), version > ShareFinalizedActivityCommand.currentVersion {
                continue
            }
            guard let command = try? JSONDecoder().decode(ShareFinalizedActivityCommand.self, from: data),
                  command.version == ShareFinalizedActivityCommand.currentVersion else {
                try? fileManager.removeItem(at: url)
                continue
            }
            entries.append((command, url))
        }
        return entries.sorted { lhs, rhs in
            if lhs.command.createdAt != rhs.command.createdAt {
                return lhs.command.createdAt < rhs.command.createdAt
            }
            return lhs.command.id.uuidString < rhs.command.id.uuidString
        }
    }

    private static func encodedVersion(in data: Data) -> Int? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["version"] as? Int
    }
}

/// Shared presentation rules give each adapter a small, deterministic seam:
/// an adapter supplies a `SharePendingDraft`, while the extension owns the
/// editable fields and final command.
enum ShareIntakePresentation {
    nonisolated static func proposedTitle(for draft: SharePendingDraft) -> String {
        if let sourceText = draft.proposedTime?.sourceText,
           let appointmentPrefix = draft.rawSelection.range(
               of: "Appointment Reminder:",
               options: [.caseInsensitive, .backwards],
               range: draft.rawSelection.startIndex..<(draft.rawSelection.range(of: sourceText)?.lowerBound ?? draft.rawSelection.endIndex)
           ) {
            let titleSource = String(draft.rawSelection[appointmentPrefix.upperBound..<(draft.rawSelection.range(of: sourceText, range: appointmentPrefix.upperBound..<draft.rawSelection.endIndex)?.lowerBound ?? draft.rawSelection.endIndex)])
            let cleaned = titleSource
                .replacingOccurrences(of: "^\\s*\\d{1,3}\\s*(?:min|mins|minute|minutes)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: "\\s+on\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { return String(cleaned.prefix(120)) }
        }
        for line in draft.rawSelection.split(whereSeparator: \.isNewline) {
            let candidate = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowercased = candidate.lowercased()
            guard !candidate.isEmpty,
                  !["location:", "people:", "notes:"].contains(where: { lowercased.hasPrefix($0) }),
                  URL(string: candidate)?.scheme == nil,
                  candidate.range(of: "^\\d{4}-\\d{2}-\\d{2}", options: .regularExpression) == nil else {
                continue
            }
            return String(candidate.prefix(120))
        }
        return ""
    }

    nonisolated static func uncertaintyDescription(_ uncertainty: ShareDraftUncertainty) -> String {
        switch uncertainty {
        case .noTimeProvided: "No time found"
        case .ambiguousTimePhrase: "Time needs your decision"
        case .noLocationDetected: "No location found"
        case .noPeopleDetected: "No people found"
        case .unstructuredText: "Some details could not be structured"
        case .multipleTimesDetected: "Multiple times found; the appointment text nearest the selected details was used"
        case .inferredLocationPhrase: "Location inferred from the wording; check it"
        case .inferredYear: "The year was inferred from when this item was shared; check it"
        }
    }
}

import Foundation

/// The in-memory boundary between manually selected confirmation text and a
/// reviewed Minder activity draft. The original text never becomes part of the
/// draft and is discarded when this review is abandoned or continued.
struct ManualTravelIntakeReview: Equatable {
    let proposal: TravelIntakeProposal
    let draft: MinderActivityDraft
    /// A one-way digest computed while the user-controlled input is transient.
    /// The original source text is never retained by this type.
    let sourceInputFingerprint: String
    let receivedAt: Date

    enum Preparation: Equatable {
        case ready(ManualTravelIntakeReview)
        case invalidSourceURL
        case unsupported
    }

    static func prepare(
        selectedText: String,
        sourceURLText: String,
        selectedDay: Date,
        now: Date = .now
    ) -> Preparation {
        let trimmedURL = sourceURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceURL: URL?
        if trimmedURL.isEmpty {
            sourceURL = nil
        } else {
            guard let url = validHTTPSURL(trimmedURL) else { return .invalidSourceURL }
            sourceURL = url
        }

        guard let proposal = TravelIntakeParser.parse(
            text: selectedText,
            explicitSourceURL: sourceURL
        ) else {
            return .unsupported
        }

        var draft = MinderActivityDraft.new(on: selectedDay)
        draft.scheduleKind = .unscheduled
        draft.start = nil
        draft.end = nil
        draft.title = TravelIntakePresentation.proposedTitle(for: proposal) ?? "Travel details"
        draft.notes = TravelIntakePresentation.notes(from: proposal, appendingTo: [])
        return .ready(.init(
            proposal: proposal,
            draft: draft,
            sourceInputFingerprint: TripTravelSourceReference.fingerprint(for: selectedText),
            receivedAt: now
        ))
    }

    private static func validHTTPSURL(_ value: String) -> URL? {
        guard let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              url.host != nil else { return nil }
        return url
    }
}

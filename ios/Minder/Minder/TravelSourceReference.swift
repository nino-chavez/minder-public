import CryptoKit
import Foundation
import SwiftData

/// Persisted provenance for one reviewed travel input. This deliberately keeps
/// only a one-way fingerprint and selected structured facts; it never stores
/// the pasted confirmation body, mailbox data, attachment bytes, or tokens.
@Model
final class TripTravelSourceReference {
    @Attribute(.unique) var id: UUID
    var segmentID: UUID
    var providerRaw: String?
    var inputKindRaw: String
    var inputFingerprint: String
    var receivedAt: Date
    var reviewedAt: Date?
    var extractorVersion: String
    var retainedEvidenceFields: [String]
    var exactSharedHTTPSURLString: String?

    init(
        id: UUID = UUID(),
        segmentID: UUID,
        provider: TravelProvider?,
        inputKind: TravelInputRepresentation,
        inputFingerprint: String,
        receivedAt: Date,
        reviewedAt: Date? = nil,
        extractorVersion: String = "manual-travel-v1",
        retainedEvidenceFields: [String],
        exactSharedHTTPSURL: URL?
    ) {
        self.id = id
        self.segmentID = segmentID
        providerRaw = provider?.rawValue
        inputKindRaw = inputKind.rawValue
        self.inputFingerprint = inputFingerprint
        self.receivedAt = receivedAt
        self.reviewedAt = reviewedAt
        self.extractorVersion = extractorVersion
        self.retainedEvidenceFields = retainedEvidenceFields.sorted()
        exactSharedHTTPSURLString = Self.validHTTPSString(exactSharedHTTPSURL)
    }

    var provider: TravelProvider? { providerRaw.flatMap(TravelProvider.init(rawValue:)) }
    var inputKind: TravelInputRepresentation { TravelInputRepresentation(rawValue: inputKindRaw) ?? .manualPaste }
    var exactSharedHTTPSURL: URL? { exactSharedHTTPSURLString.flatMap(URL.init(string:)) }

    static func latestExact(
        in references: [TripTravelSourceReference],
        allowedIDs: Set<UUID>
    ) -> TripTravelSourceReference? {
        references
            .filter { reference in
                guard allowedIDs.contains(reference.id),
                      let url = reference.exactSharedHTTPSURL else {
                    return false
                }
                return url.scheme?.lowercased() == "https" && url.host != nil
            }
            .max { lhs, rhs in isEarlier(lhs, rhs) }
    }

    static func isEarlier(_ lhs: TripTravelSourceReference, _ rhs: TripTravelSourceReference) -> Bool {
        let lhsReviewed = lhs.reviewedAt ?? .distantPast
        let rhsReviewed = rhs.reviewedAt ?? .distantPast
        if lhsReviewed != rhsReviewed { return lhsReviewed < rhsReviewed }
        if lhs.receivedAt != rhs.receivedAt { return lhs.receivedAt < rhs.receivedAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    static func fingerprint(for selectedText: String) -> String {
        SHA256.hash(data: Data(selectedText.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func validHTTPSString(_ url: URL?) -> String? {
        guard let url, url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url.absoluteString
    }
}

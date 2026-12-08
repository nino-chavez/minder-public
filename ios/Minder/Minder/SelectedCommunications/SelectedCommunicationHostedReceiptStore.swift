import CryptoKit
import Foundation

/// This is deliberately a non-content receipt.  It lets a relaunch explain an
/// uncertain request without retaining the selected message or a provider result.
struct SelectedCommunicationHostedReceipt: Codable, Equatable {
    enum Status: String, Codable { case pending, cancellationRequested, cancelledConfirmed, cancelledUncertain, completed, uncertain, denied, revoked, deleted, expired }
    let operationID, consentID, bundleID, preflightDigest, consentDigest: String
    let expiresAt: Date
    var status: Status

    init(operationID: String, consentID: String, bundleID: String, preflightDigest: String = "", consentDigest: String = "", expiresAt: Date, status: Status) {
        self.operationID = operationID; self.consentID = consentID; self.bundleID = bundleID
        self.preflightDigest = preflightDigest; self.consentDigest = consentDigest
        self.expiresAt = expiresAt; self.status = status
    }
}
final class SelectedCommunicationHostedReceiptStore {
    private let url: URL; private let key: SymmetricKey
    init(url: URL, key: Data) { self.url = url; self.key = SymmetricKey(data: key) }
    func replace(_ receipt: SelectedCommunicationHostedReceipt) throws { let payload = try JSONEncoder().encode(receipt); let tag = Data(HMAC<SHA256>.authenticationCode(for: payload, using: key)); try JSONEncoder().encode([payload.base64EncodedString(),tag.base64EncodedString()]).write(to: url, options: .atomic) }
    func load(now: Date = .now) throws -> SelectedCommunicationHostedReceipt? { guard FileManager.default.fileExists(atPath: url.path) else { return nil }; let pair = try JSONDecoder().decode([String].self, from: Data(contentsOf: url)); guard pair.count == 2, let p = Data(base64Encoded: pair[0]), let t = Data(base64Encoded: pair[1]), HMAC<SHA256>.isValidAuthenticationCode(t, authenticating: p, using: key) else { throw CocoaError(.fileReadCorruptFile) }; let r = try JSONDecoder().decode(SelectedCommunicationHostedReceipt.self, from: p); if r.expiresAt <= now { try? FileManager.default.removeItem(at: url); return nil }; return r }
    /// Delete/revoke/account/source changes all terminate the exact selected
    /// request receipt. A restored signed command must reverify separately;
    /// this store never carries a signature verification result.
    func purge() throws { if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
}

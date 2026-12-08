import Foundation
import Observation
import Security
import CryptoKit

/// App-owned local runtime. Its only public intake is an explicit selection
/// constructed by a Share/paste/file review coordinator; it has no provider,
/// mailbox, calendar, or recording dependency.
@MainActor
@Observable final class SelectedCommunicationRuntime {
    private(set) var review = SelectedCommunicationReviewViewModel()
    /// One app-owned lifecycle coordinator.  It remains feature-off without a
    /// real provider registry, but deletion/revocation can never omit its
    /// cancellation and receipt-purge responsibility.
    let hostedConsent: SelectedCommunicationHostedConsentCoordinator
    private let store: SelectedCommunicationDurableStore?
    private let intake = SelectedCommunicationExplicitIntakeCoordinator()

    init(applicationSupportURL: URL? = nil, hostedConsent: SelectedCommunicationHostedConsentCoordinator? = nil) {
        self.hostedConsent = hostedConsent ?? .init()
        let base = applicationSupportURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let base, let key = Self.deviceKey() else { store = nil; return }
        store = try? .init(url: base.appending(path: "Minder/selected-communications-v1.sealed"), key: key)
        _ = try? store?.load()
    }

    /// The raw capability is intentionally file-private: only the paste, file,
    /// and exact-Share coordinators in this source file may construct it.
    private func receiveExplicitSelection(_ selection: SelectedCommunicationExplicitSelection, retentionExpiresAt: Date) {
        guard let store else { review.present(.rejected(.featureOff)); return }
        guard let capability = intake.beginSharePasteOrFileSelection(selection) else { review.present(.rejected(.invalidEnvelope)); return }
        review.present(intake.consume(capability, retentionExpiresAt: retentionExpiresAt, store: store))
    }

    /// Opens exactly one Share-extension item.  `id` comes from a user-visible
    /// handoff link; this method never peeks, enumerates, or advances the
    /// Share queue.  Consumption is one-use and survives a relaunch because
    /// the exact envelope file is removed atomically only after it is chosen.
    @discardableResult
    func receiveSharedSelection(id: UUID, containerURL: URL? = nil, now: Date = .now) -> Bool {
        let resolvedContainer = containerURL ?? FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.ninochavez.Minder")
        guard let resolvedContainer,
              let envelope = try? SharePendingDraftStore(containerURL: resolvedContainer).consume(id: id) else { return false }
        receiveReviewedSharePayload(envelope.draft.rawSelection, sourceID: "share-extension", accountID: "this-device", conversationID: id.uuidString, itemID: id.uuidString, linkRoute: "share-pending-" + id.uuidString, now: now)
        return true
    }

    /// Private to the three explicit coordinators below.  No other production
    /// code can turn an arbitrary mailbox, queue, or history payload into a
    /// selected-communication draft.
    private func receiveReviewedSharePayload(_ literal: String, sourceID: String, accountID: String, conversationID: String, itemID: String, linkRoute: String, now: Date = .now) {
        receiveExplicitSelection(.init(operationID: .init(rawValue: UUID().uuidString), pointer: .init(sourceAppID: .init(rawValue: sourceID), accountID: .init(rawValue: accountID), conversationID: .init(rawValue: conversationID), itemID: .init(rawValue: itemID)), kind: .message, literalText: literal, linkBack: .init(opaqueRouteID: .init(rawValue: linkRoute))), retentionExpiresAt: now.addingTimeInterval(24 * 60 * 60))
    }

    func receivePastedText(_ literal: String, now: Date = .now) {
        receiveExplicitSelection(.init(operationID: .init(rawValue: UUID().uuidString), pointer: .init(sourceAppID: .init(rawValue: "local-paste"), accountID: .init(rawValue: "this-device"), conversationID: .init(rawValue: UUID().uuidString), itemID: .init(rawValue: UUID().uuidString)), kind: .message, literalText: literal, linkBack: .init(opaqueRouteID: .init(rawValue: "local-paste"))), retentionExpiresAt: now.addingTimeInterval(24 * 60 * 60))
    }

    func receiveUserSelectedFileText(_ literal: String, fileName: String, now: Date = .now) {
        receiveExplicitSelection(.init(operationID: .init(rawValue: UUID().uuidString), pointer: .init(sourceAppID: .init(rawValue: "user-selected-file"), accountID: .init(rawValue: "this-device"), conversationID: .init(rawValue: fileName.sha256ID), itemID: .init(rawValue: UUID().uuidString)), kind: .threadExcerpt, literalText: literal, linkBack: .init(opaqueRouteID: .init(rawValue: "selected-file-" + fileName.sha256ID))), retentionExpiresAt: now.addingTimeInterval(24 * 60 * 60))
    }

    func save() { guard let draft = review.draft, let store else { return }; review.present((try? store.decide(.save, operationID: draft.operationID)) ?? .rejected(.featureOff)) }
    func discard() { guard let draft = review.draft, let store else { return }; review.present((try? store.decide(.discard, operationID: draft.operationID)) ?? .rejected(.featureOff)) }
    func correct(_ text: String) { guard let draft = review.draft, let store else { return }; review.present((try? store.decide(.correct, operationID: draft.operationID, correctionText: text)) ?? .rejected(.featureOff)) }
    var originalRoute: String? { review.draft?.linkBack.opaqueRouteID.rawValue }
    func deleteOrRevoke(accountID: SelectedCommunicationID? = nil, sourceAppID: SelectedCommunicationID? = nil) {
        guard let store else { return }
        if accountID != nil || sourceAppID != nil {
            try? store.revoke(accountID: accountID, sourceAppID: sourceAppID); review.applyLifecycle(.revoked)
            hostedConsent.endLifecycle(reason: .revoked)
        } else if let id = review.draft?.operationID {
            _ = try? store.delete(operationID: id); review.applyLifecycle(.deleted)
            hostedConsent.endLifecycle(operationID: id.rawValue, reason: .deleted)
        }
    }

    private static func deviceKey() -> Data? {
        let service = "app.mindyourday.minder.selected-communications"
        let account = "local-seal-v1"
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true]
        var result: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data, data.count == 32 { return data }
        var bytes = Data(count: 32); _ = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecValueData as String: bytes, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? bytes : nil
    }
}

private extension String {
    var sha256ID: String { SHA256.hash(data: Data(utf8)).map { String(format: "%02x", $0) }.joined() }
}

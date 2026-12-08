import Foundation
import Observation

/// The host-side command has no inbox, provider, recording, or history handle.
/// A caller must provide the exact text it received from the Share/paste/file
/// review surface and an opaque route back to that same item.
struct SelectedCommunicationExplicitSelection: Sendable {
    let operationID: SelectedCommunicationID
    let pointer: SelectedCommunicationPointer
    let kind: SelectedCommunicationKind
    let literalText: String
    let linkBack: SelectedCommunicationLinkBack?
}

/// One-use host capability. Only the concrete local coordinator can create it;
/// it has no public initializer and is consumed before a draft is stored.
struct SelectedCommunicationExplicitSelectionCapability: Sendable { fileprivate let token: UUID; fileprivate let selection: SelectedCommunicationExplicitSelection }

@MainActor final class SelectedCommunicationExplicitIntakeCoordinator {
    private var outstanding: [UUID: SelectedCommunicationExplicitSelection] = [:]

    func beginSharePasteOrFileSelection(_ selection: SelectedCommunicationExplicitSelection) -> SelectedCommunicationExplicitSelectionCapability? {
        guard !selection.literalText.isEmpty, selection.linkBack != nil else { return nil }
        let token = UUID(); outstanding[token] = selection
        return .init(token: token, selection: selection)
    }

    func consume(_ capability: SelectedCommunicationExplicitSelectionCapability, retentionExpiresAt: Date, store: SelectedCommunicationDurableStore, now: Date = .now) -> SelectedCommunicationIntakeResult {
        guard let selection = outstanding.removeValue(forKey: capability.token), selection.pointer == capability.selection.pointer, selection.literalText == capability.selection.literalText, selection.operationID == capability.selection.operationID else { return .rejected(.invalidAuthority) }
        return SelectedCommunicationProductionIntake.review(selection, retentionExpiresAt: retentionExpiresAt, store: store, now: now)
    }
}

private enum SelectedCommunicationLocalIntakeFactory {
    static func make(_ selection: SelectedCommunicationExplicitSelection, consent: SelectedCommunicationConsent, now: Date) -> (SelectedCommunicationEnvelope, SelectedCommunicationSelectionAuthority)? {
        let text = selection.literalText
        guard !text.isEmpty, consent.grantedAt <= now, now < consent.expiresAt else { return nil }
        let envelope = SelectedCommunicationEnvelope(operationID: selection.operationID, pointer: selection.pointer, boundary: .init(kind: selection.kind, itemID: selection.pointer.itemID, startOffset: 0, endOffset: text.utf16.count, literalText: text), linkBack: selection.linkBack, consent: consent)
        let authority = SelectedCommunicationSelectionAuthority(authorityID: .init(rawValue: "local-selection-" + selection.operationID.rawValue), envelopeDigest: SelectedCommunicationCanonical.digest(envelope), issuedAt: now, expiresAt: min(consent.expiresAt, now.addingTimeInterval(SelectedCommunicationIntake.maximumAuthorityLifetime)))
        return (envelope, authority)
    }
}

enum SelectedCommunicationProductionIntake {
    static func review(
        _ selection: SelectedCommunicationExplicitSelection,
        retentionExpiresAt: Date,
        store: SelectedCommunicationDurableStore,
        now: Date = .now
    ) -> SelectedCommunicationIntakeResult {
        // This is local retention permission, not hosted-AI consent. A hosted
        // request is impossible from this bridge and must separately present
        // the exact TD-25 consent via TrustedIngressProductionLifecycle.
        let consent = SelectedCommunicationConsent(consentID: .init(rawValue: "local-retention-v1-" + selection.operationID.rawValue), affirmative: true, grantedAt: now, expiresAt: retentionExpiresAt)
        guard let issued = SelectedCommunicationLocalIntakeFactory.make(selection, consent: consent, now: now) else { return .rejected(.invalidEnvelope) }
        return (try? store.reconcile(issued.0, authority: issued.1, now: now)) ?? .rejected(.featureOff)
    }
}

/// Dedicated UI-facing state. Central navigation owns presentation; this model
/// only describes exactly what can happen to the selected item.
@MainActor
@Observable final class SelectedCommunicationReviewViewModel {
    enum Availability: Equatable { case localReady, consentRequired, hostedUnavailable, providerOutage, allowanceDenied, expired, revoked, deleted, linkMissing, localFallback }

    private(set) var availability: Availability = .consentRequired
    private(set) var draft: SelectedCommunicationDraft?

    func present(_ result: SelectedCommunicationIntakeResult) {
        switch result {
        case .accepted(let draft), .replay(let draft): self.draft = draft; availability = draft.linkBack.opaqueRouteID.rawValue.isEmpty ? .linkMissing : .localReady
        case .deduplicated: availability = .localReady
        case .rejected(let error):
            availability = switch error {
            case .consentNotYetGranted, .consentExpired: .consentRequired
            case .expiredRetention: .expired
            case .missingLinkBack: .linkMissing
            case .featureOff: .hostedUnavailable
            default: .localFallback
            }
        }
    }

    func applyLifecycle(_ lifecycle: TrustedIngressLifecycle) {
        availability = switch lifecycle { case .active: .localReady; case .revoked, .disconnected: .revoked; case .deleteRequested, .deleted: .deleted }
    }

    var title: String {
        switch availability {
        case .localReady: "Review this selected item"
        case .consentRequired: "Consent needed before hosted processing"
        case .hostedUnavailable: "Hosted processing is not set up"
        case .providerOutage: "Hosted processing is unavailable; review locally"
        case .allowanceDenied: "Hosted processing is not allowed; review locally"
        case .expired: "This selected item has expired"
        case .revoked: "This source has been revoked"
        case .deleted: "This selected item was deleted"
        case .linkMissing: "The original item cannot be opened"
        case .localFallback: "Review this selected item locally"
        }
    }
}

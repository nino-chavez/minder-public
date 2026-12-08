import CryptoKit
import Foundation
import Observation

/// The only externally-facing travel action that can be active without a
/// provider agreement: opening an HTTPS URL that was retained from the exact
/// item the person reviewed. This is a handoff, not a booking or provider API.
nonisolated enum ProviderActionTransport: String, Codable, CaseIterable, Sendable {
    case exactReviewedHTTPSHandoff
    case providerDeepLink
    case oauthAPI
    case unsupported
}

nonisolated enum ProviderActionTravelKind: String, Codable, CaseIterable, Sendable {
    case flight
    case lodging
    case rail
    case rentalCar
    case groundRide
    case parking
    case terminalTransfer
}

nonisolated enum ProviderActionAvailability: String, Codable, Sendable {
    case inputSuppliedOnly
    case unconfigured
    case unsupported
}

nonisolated struct ProviderActionCapability: Codable, Equatable, Sendable, Identifiable {
    let providerID: String
    let travelKinds: Set<ProviderActionTravelKind>
    let transport: ProviderActionTransport
    let availability: ProviderActionAvailability
    let catalogVersion: String
    let source: String

    var id: String { providerID }
}

private nonisolated struct ProviderActionCatalogPayload: Codable, Equatable, Sendable {
    let schemaVersion: String
    let catalogVersion: String
    let capabilities: [ProviderActionCapability]
}

/// This is deliberately local configuration rather than a remotely fetched
/// catalog. A future signed catalog can use the same payload and digest check;
/// until its key, lifecycle, privacy review, and provider agreements exist, a
/// network-delivered configuration is not trusted.
nonisolated struct ProviderActionCapabilityRegistry: Codable, Equatable, Sendable {
    static let schemaVersion = "1"

    let catalogVersion: String
    let capabilities: [ProviderActionCapability]
    let integrityDigest: String

    init(catalogVersion: String, capabilities: [ProviderActionCapability]) throws {
        guard !catalogVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Set(capabilities.map(\.providerID)).count == capabilities.count,
              capabilities.allSatisfy({ !$0.providerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.catalogVersion == catalogVersion }) else {
            throw ProviderActionRuntimeError.invalidRegistry
        }
        self.catalogVersion = catalogVersion
        self.capabilities = capabilities.sorted { $0.providerID < $1.providerID }
        integrityDigest = try Self.digest(catalogVersion: catalogVersion, capabilities: self.capabilities)
    }

    static let production: ProviderActionCapabilityRegistry = {
        // No provider-specific deep link or OAuth/API operation is enabled.
        // Exact input-supplied HTTPS links are handled separately, so an
        // unknown airline or hotel is never misclassified or silently blocked.
        try! .init(catalogVersion: "local-provider-actions-v1", capabilities: [
            .init(providerID: "american", travelKinds: [.flight], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "united", travelKinds: [.flight], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "marriott", travelKinds: [.lodging], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "hilton", travelKinds: [.lodging], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "rail", travelKinds: [.rail], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "rental", travelKinds: [.rentalCar], transport: .oauthAPI, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration"),
            .init(providerID: "ground", travelKinds: [.groundRide, .parking, .terminalTransfer], transport: .providerDeepLink, availability: .unconfigured, catalogVersion: "local-provider-actions-v1", source: "local configuration")
        ])
    }()

    func isValid() -> Bool {
        guard Set(capabilities.map(\.providerID)).count == capabilities.count else { return false }
        return integrityDigest == (try? Self.digest(catalogVersion: catalogVersion, capabilities: capabilities))
    }

    func capability(providerID: String, kind: ProviderActionTravelKind) -> ProviderActionCapability? {
        capabilities.first { $0.providerID == providerID && $0.travelKinds.contains(kind) }
    }

    private static func digest(catalogVersion: String, capabilities: [ProviderActionCapability]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = ProviderActionCatalogPayload(schemaVersion: schemaVersion, catalogVersion: catalogVersion, capabilities: capabilities)
        return SHA256.hash(data: try encoder.encode(payload)).map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated struct ReviewedProviderHandoffRequest: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let providerID: String
    let travelKind: ProviderActionTravelKind
    let exactRecordID: String
    let sourceVersion: String
    let sourceEvidenceSignature: String
    let suppliedURL: URL
    let suppliedURLDigest: String
    let catalogVersion: String
    let observedAt: Date
    let expiresAt: Date

    init(
        id: UUID = UUID(), providerID: String, travelKind: ProviderActionTravelKind,
        exactRecordID: String, sourceVersion: String, sourceEvidenceSignature: String,
        suppliedURL: URL, catalogVersion: String, observedAt: Date, expiresAt: Date, now: Date
    ) throws {
        guard [providerID, exactRecordID, sourceVersion, sourceEvidenceSignature, catalogVersion]
            .allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              suppliedURL.scheme?.lowercased() == "https", suppliedURL.host != nil,
              observedAt <= now, expiresAt > observedAt else {
            throw ProviderActionRuntimeError.invalidRequest
        }
        self.id = id
        self.providerID = providerID
        self.travelKind = travelKind
        self.exactRecordID = exactRecordID
        self.sourceVersion = sourceVersion
        self.sourceEvidenceSignature = sourceEvidenceSignature
        self.suppliedURL = suppliedURL
        suppliedURLDigest = try ProviderActionContract.digest(suppliedURL.absoluteString)
        self.catalogVersion = catalogVersion
        self.observedAt = observedAt
        self.expiresAt = expiresAt
    }

    func isCurrent(at date: Date) -> Bool {
        date >= observedAt && date < expiresAt
            && suppliedURL.scheme?.lowercased() == "https"
            && suppliedURL.host != nil
            && suppliedURLDigest == (try? ProviderActionContract.digest(suppliedURL.absoluteString))
    }
}

enum ProviderActionReceiptState: String, Codable, Sendable {
    case readyForReview
    case handedOffOutcomeUncertain
    case cancelledBeforeHandoff
    case expired
}

/// Stores only the exact binding and URL digest. The URL is retained by the
/// existing reviewed source record, not copied into the action ledger.
struct ProviderActionRuntimeReceipt: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let requestID: UUID
    let providerID: String
    let travelKind: ProviderActionTravelKind
    let exactRecordID: String
    let sourceVersion: String
    let sourceEvidenceSignature: String
    let suppliedURLDigest: String
    let catalogVersion: String
    let state: ProviderActionReceiptState
    let recordedAt: Date
    let recovery: String
}

enum ProviderActionResolution: Equatable, Sendable {
    case review(ReviewedProviderHandoffRequest)
    case manualRecovery(String)
}

enum ProviderActionRuntimeError: Error, Equatable {
    case invalidRegistry
    case invalidRequest
    case requestUnavailable
}

@MainActor
@Observable
final class ProviderActionRuntime {
    private static let defaultsKey = "minder.provider-action-runtime.receipts.v1"
    private let registry: ProviderActionCapabilityRegistry
    private let defaults: UserDefaults
    private(set) var receipts: [ProviderActionRuntimeReceipt]

    init(registry: ProviderActionCapabilityRegistry = .production, defaults: UserDefaults = .standard) {
        self.registry = registry
        self.defaults = defaults
        receipts = Self.load(from: defaults)
    }

    func resolve(
        providerID: String, kind: ProviderActionTravelKind, exactRecordID: String,
        sourceVersion: String, sourceEvidenceSignature: String, suppliedURL: URL?,
        observedAt: Date, expiresAt: Date, now: Date = .now
    ) -> ProviderActionResolution {
        guard registry.isValid() else {
            return .manualRecovery("Provider actions are unavailable because Minder’s local capability catalog needs review. Use the provider app or website yourself.")
        }
        guard let suppliedURL else { return manualRecovery(providerID: providerID, kind: kind) }
        guard let request = try? ReviewedProviderHandoffRequest(
            providerID: providerID, travelKind: kind, exactRecordID: exactRecordID,
            sourceVersion: sourceVersion, sourceEvidenceSignature: sourceEvidenceSignature,
            suppliedURL: suppliedURL, catalogVersion: registry.catalogVersion,
            observedAt: observedAt, expiresAt: expiresAt, now: now
        ) else {
            return manualRecovery(providerID: providerID, kind: kind)
        }
        write(request: request, state: .readyForReview, at: now, recovery: "If the provider page does not open or the details changed, return to Minder and use the original reservation details manually.")
        return .review(request)
    }

    /// Returns the already-reviewed URL for a user-initiated open. Provider
    /// completion is unknown because Minder neither calls nor observes it.
    func confirmHandoff(_ request: ReviewedProviderHandoffRequest, now: Date = .now) -> URL? {
        guard request.isCurrent(at: now) else {
            write(request: request, state: .expired, at: now, recovery: "The reviewed link expired. Reopen the original travel details and review a current link.")
            return nil
        }
        write(request: request, state: .handedOffOutcomeUncertain, at: now, recovery: "Minder cannot confirm what happened with the provider. Check the provider directly before relying on a change.")
        return request.suppliedURL
    }

    func cancel(_ request: ReviewedProviderHandoffRequest, now: Date = .now) {
        write(request: request, state: .cancelledBeforeHandoff, at: now, recovery: "Nothing was sent or changed. You can review the original travel details again when ready.")
    }

    private func manualRecovery(providerID: String, kind: ProviderActionTravelKind) -> ProviderActionResolution {
        let configured = registry.capability(providerID: providerID, kind: kind)
        let provider = providerID.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = provider.isEmpty ? "This provider" : provider
        if configured?.availability == .unsupported {
            return .manualRecovery("\(label) is not supported for this travel item. Use the original reservation details or provider app yourself.")
        }
        return .manualRecovery("\(label) is not connected for this travel item. Minder will not create a link, sign in, book, check in, cancel, pay, or change your calendar. Use the provider app or website, or save an exact HTTPS link from the reviewed source.")
    }

    private func write(request: ReviewedProviderHandoffRequest, state: ProviderActionReceiptState, at date: Date, recovery: String) {
        let receipt = ProviderActionRuntimeReceipt(
            id: UUID(), requestID: request.id, providerID: request.providerID,
            travelKind: request.travelKind, exactRecordID: request.exactRecordID,
            sourceVersion: request.sourceVersion, sourceEvidenceSignature: request.sourceEvidenceSignature,
            suppliedURLDigest: request.suppliedURLDigest, catalogVersion: request.catalogVersion,
            state: state, recordedAt: date, recovery: recovery
        )
        receipts.removeAll { $0.requestID == request.id }
        receipts.insert(receipt, at: 0)
        save()
    }

    private func save() { defaults.set(try? JSONEncoder().encode(receipts), forKey: Self.defaultsKey) }

    private static func load(from defaults: UserDefaults) -> [ProviderActionRuntimeReceipt] {
        guard let data = defaults.data(forKey: defaultsKey),
              let receipts = try? JSONDecoder().decode([ProviderActionRuntimeReceipt].self, from: data) else { return [] }
        return receipts.sorted { $0.recordedAt > $1.recordedAt }
    }
}

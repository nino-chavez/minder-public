import Foundation
import StoreKit
import Combine

/// Versioned, local product definitions. `storeProductID == nil` is intentional:
/// a package cannot be shown for sale until an App Store product is explicitly
/// configured. This registry never invents a price, trial, or availability claim.
nonisolated struct MinderPackageDefinition: Codable, Equatable, Sendable, Identifiable {
    nonisolated enum Kind: String, Codable, CaseIterable, Sendable { case hostedAI, liveData, personalSync, household, experiment }
    let version: String
    let kind: Kind
    let storeProductID: String?
    let capability: BusinessOperationsContract.Capability
    var id: Kind { kind }

    static let currentVersion = "minder-package-registry-v1"
    static let defaultRegistry: [MinderPackageDefinition] = Kind.allCases.map {
        .init(version: currentVersion, kind: $0, storeProductID: nil, capability: capability(for: $0))
    }

    private static func capability(for kind: Kind) -> BusinessOperationsContract.Capability {
        switch kind {
        case .hostedAI: .hostedAIAllowance
        case .liveData: .liveDataEntitlement
        case .personalSync: .personalSync
        case .household: .household
        case .experiment: .paidExperiment
        }
    }
}

/// A content-free cache. It records no JWS, product price, transaction ID,
/// account identity, calendar data, or source record.
nonisolated struct MinderEntitlementCache: Codable, Equatable, Sendable {
    static let version = "minder-entitlement-cache-v1"
    let version: String
    let checkedAt: Date
    let activeCapabilities: Set<BusinessOperationsContract.Capability>

    func isValid(now: Date) -> Bool {
        version == Self.version && checkedAt.timeIntervalSinceReferenceDate.isFinite && checkedAt <= now
    }
}

nonisolated enum MinderPurchaseStatus: Equatable, Sendable {
    case unavailable(String)
    case checking
    case current(checkedAt: Date, capabilities: Set<BusinessOperationsContract.Capability>)
    case cached(checkedAt: Date, capabilities: Set<BusinessOperationsContract.Capability>)
    case unknown(String)

    var summary: String {
        switch self {
        case .unavailable(let reason): reason
        case .checking: "Checking purchase status"
        case .current: "Current"
        case .cached: "Last verified status shown"
        case .unknown(let reason): reason
        }
    }
}

@MainActor
final class MinderBusinessOperationsRuntime: ObservableObject {
    @Published private(set) var status: MinderPurchaseStatus
    @Published private(set) var products: [Product] = []

    let registry: [MinderPackageDefinition]
    private let cacheURL: URL
    private var updatesTask: Task<Void, Never>?

    init(registry: [MinderPackageDefinition] = MinderPackageDefinition.defaultRegistry, cacheURL: URL? = nil, now: Date = .now) {
        self.registry = registry
        let base = cacheURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Minder", isDirectory: true)
            .appendingPathComponent("business-entitlement-cache.json")
        self.cacheURL = base
        self.status = Self.readCache(at: base, now: now).map { .cached(checkedAt: $0.checkedAt, capabilities: $0.activeCapabilities) }
            ?? .unavailable("No StoreKit package is configured")
    }

    deinit { updatesTask?.cancel() }

    /// Starts StoreKit only for an explicitly configured product ID. No product
    /// configuration is a truthful unavailable state, not a fake paywall.
    func start() {
        guard configuredProductIDs.isEmpty == false else { return }
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                await self?.consume(result)
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        guard configuredProductIDs.isEmpty == false else {
            status = .unavailable("No StoreKit package is configured")
            return
        }
        status = .checking
        do {
            products = try await Product.products(for: configuredProductIDs)
            var active = Set<BusinessOperationsContract.Capability>()
            for await result in Transaction.currentEntitlements {
                guard case .verified(let transaction) = result else { continue }
                guard transaction.revocationDate == nil, transaction.expirationDate.map({ $0 > .now }) ?? true else { continue }
                if let capability = capability(for: transaction.productID) { active.insert(capability) }
            }
            let cache = MinderEntitlementCache(version: MinderEntitlementCache.version, checkedAt: .now, activeCapabilities: active)
            try writeCache(cache)
            status = .current(checkedAt: cache.checkedAt, capabilities: active)
        } catch {
            if let cache = Self.readCache(at: cacheURL, now: .now) {
                status = .cached(checkedAt: cache.checkedAt, capabilities: cache.activeCapabilities)
            } else {
                status = .unknown("Purchase status is unavailable. Nothing paid is enabled.")
            }
        }
    }

    func restore() async {
        status = .checking
        do {
            try await AppStore.sync()
            await refresh()
        } catch {
            status = .unknown("Restore could not be confirmed. Nothing paid is enabled.")
        }
    }

    /// StoreKit supplies both the localized price and the verified purchase
    /// result. A pending, cancelled, or unverified result grants nothing.
    func purchase(_ product: Product) async {
        status = .checking
        do {
            switch try await product.purchase() {
            case .success(let result): await consume(result)
            case .pending: status = .unknown("Purchase is pending. Nothing paid is enabled.")
            case .userCancelled: await refresh()
            @unknown default: status = .unknown("Purchase status is unknown. Nothing paid is enabled.")
            }
        } catch {
            status = .unknown("Purchase could not be confirmed. Nothing paid is enabled.")
        }
    }

    /// Local deletion is explicit and affects only Minder's content-free
    /// entitlement cache. It does not alter an App Store purchase or source.
    func resetLocalState() {
        try? FileManager.default.removeItem(at: cacheURL)
        products = []
        status = .unavailable("No StoreKit package is configured")
    }

    func access(_ capability: BusinessOperationsContract.Capability) -> BusinessOperationsContract.Access {
        if capability == .coreTrustAndManualSafety { return .available }
        let active: Set<BusinessOperationsContract.Capability>
        switch status {
        case let .current(_, capabilities): active = capabilities
        // A cache is informational only. It never restores paid access while offline.
        case .cached, .checking, .unknown, .unavailable: return .unavailable(.unknownEntitlement)
        }
        return active.contains(capability) ? .available : .unavailable(.unknownEntitlement)
    }

    func makeContentFreeDiagnostic(now: Date = .now) throws -> Data {
        let capabilityState: String
        switch status {
        case .current: capabilityState = "current"
        case .cached: capabilityState = "cached-not-enabled"
        case .checking: capabilityState = "checking"
        case .unknown: capabilityState = "unknown"
        case .unavailable: capabilityState = "unavailable"
        }
        struct Receipt: Codable { let version: String; let observedAt: Date; let purchaseState: String; let configuredPackageCount: Int; let supportsRemoteUpload: Bool }
        return try JSONEncoder.minderSorted.encode(Receipt(version: "minder-business-diagnostic-v1", observedAt: now, purchaseState: capabilityState, configuredPackageCount: configuredProductIDs.count, supportsRemoteUpload: false))
    }

    private var configuredProductIDs: [String] { registry.compactMap(\.storeProductID) }
    private func capability(for productID: String) -> BusinessOperationsContract.Capability? { registry.first(where: { $0.storeProductID == productID })?.capability }

    private func consume(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else {
            status = .unknown("A purchase could not be verified. Nothing paid is enabled.")
            return
        }
        await transaction.finish()
        await refresh()
    }

    private func writeCache(_ cache: MinderEntitlementCache) throws {
        let data = try JSONEncoder.minderSorted.encode(cache)
        let directory = cacheURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: cacheURL, options: .atomic)
    }

    private static func readCache(at url: URL, now: Date) -> MinderEntitlementCache? {
        guard let data = try? Data(contentsOf: url), let cache = try? JSONDecoder.minder.decode(MinderEntitlementCache.self, from: data), cache.isValid(now: now) else { return nil }
        return cache
    }
}

private extension JSONEncoder {
    static var minderSorted: JSONEncoder { let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .millisecondsSince1970; encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return encoder }
}
private extension JSONDecoder {
    static var minder: JSONDecoder { let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .millisecondsSince1970; return decoder }
}

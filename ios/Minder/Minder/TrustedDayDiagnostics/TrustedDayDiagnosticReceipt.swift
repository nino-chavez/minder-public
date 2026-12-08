import Foundation

/// A fixed, local-only statement about Trusted Day state. It deliberately has
/// no source identity, display content, route token, or action authority.
public enum TrustedDayDiagnosticAuthority: String, Codable, CaseIterable, Equatable, Sendable {
    case trusted
    case unavailable
}

public enum TrustedDayDiagnosticStatus: String, Codable, CaseIterable, Equatable, Sendable {
    case current
    case refreshing
    case partial
    case limited
    case noSources
    case unavailable
}

/// These codes describe state, never a source record or an observed value.
public enum TrustedDayDiagnosticReasonCode: String, Codable, CaseIterable, Equatable, Sendable {
    case trustedCurrent
    case sourceRefreshing
    case viewPartial
    case conflictCheckLimited
    case noSourcesConfigured
    case permissionDenied
    case permissionRevoked
    case refreshFailed
    case stale
    case removed
    case unsupported
    case unavailable
    case noTrustedStatus
}

public enum TrustedDayDiagnosticReceiptError: Error, Equatable, Sendable {
    case unsupportedContractVersion
    case invalidTimestamp
    case emptyReasonCodes
    case tooManyReasonCodes
    case duplicateReasonCode
    case invalidState
    case payloadTooLarge
}

/// A deterministic data seam for local support export. This type does not
/// write a file, send data, retain input, or execute a recovery route.
public struct TrustedDayDiagnosticReceipt: Codable, Equatable, Sendable {
    public static let schemaVersion = "trusted-day-diagnostic-receipt-v1"
    public static let maximumReasonCodeCount = 4
    public static let maximumEncodedByteCount = 1_024

    public let schemaVersion: String
    public let contractVersion: TrustedDayContractVersion
    public let observedAt: Date
    public let authority: TrustedDayDiagnosticAuthority
    public let status: TrustedDayDiagnosticStatus
    /// Only the route kind is retained. Opaque route IDs never cross this boundary.
    public let recoveryKind: SourceRecoveryRouteKind
    public let reasonCodes: [TrustedDayDiagnosticReasonCode]

    public init(
        contractVersion: TrustedDayContractVersion,
        observedAt: Date,
        authority: TrustedDayDiagnosticAuthority,
        status: TrustedDayDiagnosticStatus,
        recoveryKind: SourceRecoveryRouteKind,
        reasonCodes: [TrustedDayDiagnosticReasonCode]
    ) throws {
        guard contractVersion == .current else {
            throw TrustedDayDiagnosticReceiptError.unsupportedContractVersion
        }
        guard observedAt.timeIntervalSinceReferenceDate.isFinite else {
            throw TrustedDayDiagnosticReceiptError.invalidTimestamp
        }
        guard !reasonCodes.isEmpty else {
            throw TrustedDayDiagnosticReceiptError.emptyReasonCodes
        }
        guard reasonCodes.count <= Self.maximumReasonCodeCount else {
            throw TrustedDayDiagnosticReceiptError.tooManyReasonCodes
        }
        guard Set(reasonCodes).count == reasonCodes.count else {
            throw TrustedDayDiagnosticReceiptError.duplicateReasonCode
        }

        let sortedReasonCodes = reasonCodes.sorted { $0.rawValue < $1.rawValue }
        guard Self.isValid(
            authority: authority,
            status: status,
            recoveryKind: recoveryKind,
            reasonCodes: sortedReasonCodes
        ) else {
            throw TrustedDayDiagnosticReceiptError.invalidState
        }

        self.schemaVersion = Self.schemaVersion
        self.contractVersion = contractVersion
        self.observedAt = observedAt
        self.authority = authority
        self.status = status
        self.recoveryKind = recoveryKind
        self.reasonCodes = sortedReasonCodes
    }

    /// Stable bytes for a caller-owned local export flow. This method has no
    /// filesystem, logging, network, or source authority.
    public func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumEncodedByteCount else {
            throw TrustedDayDiagnosticReceiptError.payloadTooLarge
        }
        return data
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let schemaVersion = try container.decode(String.self, forKey: .schemaVersion)
        guard schemaVersion == Self.schemaVersion else {
            throw TrustedDayDiagnosticReceiptError.invalidState
        }
        let receipt = try Self(
            contractVersion: try container.decode(TrustedDayContractVersion.self, forKey: .contractVersion),
            observedAt: try container.decode(Date.self, forKey: .observedAt),
            authority: try container.decode(TrustedDayDiagnosticAuthority.self, forKey: .authority),
            status: try container.decode(TrustedDayDiagnosticStatus.self, forKey: .status),
            recoveryKind: try container.decode(SourceRecoveryRouteKind.self, forKey: .recoveryKind),
            reasonCodes: try container.decode([TrustedDayDiagnosticReasonCode].self, forKey: .reasonCodes)
        )
        self = receipt
    }

    private static func isValid(
        authority: TrustedDayDiagnosticAuthority,
        status: TrustedDayDiagnosticStatus,
        recoveryKind: SourceRecoveryRouteKind,
        reasonCodes: [TrustedDayDiagnosticReasonCode]
    ) -> Bool {
        let reasons = Set(reasonCodes)
        switch (authority, status) {
        case (.unavailable, .unavailable):
            return recoveryKind == .none && reasons == [.noTrustedStatus]
        case (.trusted, .current):
            return recoveryKind == .none && reasons == [.trustedCurrent]
        case (.trusted, .refreshing):
            // The current read-only Calendar source contract emits `.viewSource`
            // while refreshing. `none` remains valid when a later typed source
            // has no recovery route. A diagnostic receipt must not bless a
            // settings, reconfiguration, retry, edit, or exact-review action.
            return [.none, .viewSource].contains(recoveryKind) && reasons == [.sourceRefreshing]
        case (.trusted, .partial):
            let allowed: Set<TrustedDayDiagnosticReasonCode> = [
                .viewPartial, .sourceRefreshing, .permissionDenied, .permissionRevoked,
                .refreshFailed, .stale, .removed, .unsupported, .unavailable
            ]
            return recoveryKind == .none && reasons.contains(.viewPartial) && reasons.isSubset(of: allowed)
        case (.trusted, .limited):
            return recoveryKind == .none && reasons == [.conflictCheckLimited]
        case (.trusted, .noSources):
            return recoveryKind == .none && reasons == [.noSourcesConfigured]
        case (.unavailable, _), (.trusted, .unavailable):
            return false
        }
    }
}

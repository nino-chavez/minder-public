import Foundation
import Testing
@testable import Minder

struct TrustedDayDiagnosticReceiptTests {
    private let observedAt = Date(timeIntervalSince1970: 1_700_000_123)

    @Test func stableEncodingCarriesOnlyBoundedState() throws {
        let first = try receipt(
            status: .partial,
            recoveryKind: .none,
            reasonCodes: [.refreshFailed, .viewPartial]
        )
        let second = try receipt(
            status: .partial,
            recoveryKind: .none,
            reasonCodes: [.viewPartial, .refreshFailed]
        )

        #expect(first == second)
        #expect(first.reasonCodes == [.refreshFailed, .viewPartial])
        #expect(try first.encodedData() == second.encodedData())
        #expect(try first.encodedData().count <= TrustedDayDiagnosticReceipt.maximumEncodedByteCount)
    }

    @Test func encodedPayloadExcludesContentAndOpaqueRouteValues() throws {
        let receipt = try receipt(
            status: .refreshing,
            recoveryKind: .viewSource,
            reasonCodes: [.sourceRefreshing]
        )
        let payload = try #require(String(data: receipt.encodedData(), encoding: .utf8))

        for forbidden in [
            "title", "notes", "selectedText", "people", "address", "url", "provider",
            "sourceRecord", "opaqueRouteID", "Quarterly planning", "Nino", "Chicago", "secret-route"
        ] {
            #expect(!payload.localizedCaseInsensitiveContains(forbidden), "payload contains \(forbidden)")
        }
        #expect(payload.contains("recoveryKind"))
        #expect(!payload.contains("sourceWrite"))
    }

    @Test func unavailableAndCurrentReceiptsRequireTheirExactFailClosedShapes() throws {
        let unavailable = try receipt(
            authority: .unavailable,
            status: .unavailable,
            recoveryKind: .none,
            reasonCodes: [.noTrustedStatus]
        )
        let current = try receipt(
            status: .current,
            recoveryKind: .none,
            reasonCodes: [.trustedCurrent]
        )

        #expect(unavailable.authority == .unavailable)
        #expect(current.authority == .trusted)
        #expect(current.status == .current)
    }

    @Test func invalidUnknownOrUnboundedInputFailsClosed() throws {
        #expect(throws: TrustedDayDiagnosticReceiptError.emptyReasonCodes) {
            try receipt(status: .current, recoveryKind: .none, reasonCodes: [])
        }
        #expect(throws: TrustedDayDiagnosticReceiptError.duplicateReasonCode) {
            try receipt(status: .refreshing, recoveryKind: .viewSource, reasonCodes: [.sourceRefreshing, .sourceRefreshing])
        }
        #expect(throws: TrustedDayDiagnosticReceiptError.tooManyReasonCodes) {
            try receipt(
                status: .partial,
                recoveryKind: .none,
                reasonCodes: [.viewPartial, .refreshFailed, .stale, .unavailable, .unsupported]
            )
        }
        #expect(throws: TrustedDayDiagnosticReceiptError.invalidState) {
            try receipt(status: .limited, recoveryKind: .retryRefresh, reasonCodes: [.conflictCheckLimited])
        }

        let malformed = Data("""
        {"schemaVersion":"trusted-day-diagnostic-receipt-v1","contractVersion":"v1","observedAt":1700000123000,"authority":"trusted","status":"current","recoveryKind":"none","reasonCodes":["unknownReason"]}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        #expect(throws: DecodingError.self) {
            _ = try decoder.decode(TrustedDayDiagnosticReceipt.self, from: malformed)
        }
    }

    @Test func refreshingReceiptsAcceptOnlyTheReadOnlySourceStatusRouteKinds() throws {
        for kind in SourceRecoveryRouteKind.allCases {
            if [.none, .viewSource].contains(kind) {
                _ = try receipt(
                    status: .refreshing,
                    recoveryKind: kind,
                    reasonCodes: [.sourceRefreshing]
                )
            } else {
                #expect(throws: TrustedDayDiagnosticReceiptError.invalidState) {
                    _ = try receipt(
                        status: .refreshing,
                        recoveryKind: kind,
                        reasonCodes: [.sourceRefreshing]
                    )
                }
            }
        }
    }

    @Test func decodedPayloadRevalidatesSchemaAndState() throws {
        let invalidSchema = Data("""
        {"schemaVersion":"trusted-day-diagnostic-receipt-v2","contractVersion":"v1","observedAt":1700000123000,"authority":"trusted","status":"current","recoveryKind":"none","reasonCodes":["trustedCurrent"]}
        """.utf8)
        let invalidState = Data("""
        {"schemaVersion":"trusted-day-diagnostic-receipt-v1","contractVersion":"v1","observedAt":1700000123000,"authority":"trusted","status":"current","recoveryKind":"retryRefresh","reasonCodes":["trustedCurrent"]}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970

        #expect(throws: TrustedDayDiagnosticReceiptError.invalidState) {
            _ = try decoder.decode(TrustedDayDiagnosticReceipt.self, from: invalidSchema)
        }
        #expect(throws: TrustedDayDiagnosticReceiptError.invalidState) {
            _ = try decoder.decode(TrustedDayDiagnosticReceipt.self, from: invalidState)
        }
    }

    private func receipt(
        authority: TrustedDayDiagnosticAuthority = .trusted,
        status: TrustedDayDiagnosticStatus,
        recoveryKind: SourceRecoveryRouteKind,
        reasonCodes: [TrustedDayDiagnosticReasonCode]
    ) throws -> TrustedDayDiagnosticReceipt {
        try TrustedDayDiagnosticReceipt(
            contractVersion: .current,
            observedAt: observedAt,
            authority: authority,
            status: status,
            recoveryKind: recoveryKind,
            reasonCodes: reasonCodes
        )
    }
}

import Foundation
import Testing
@testable import Minder

@MainActor
struct ProviderActionRuntimeTests {
    private let now = Date(timeIntervalSince1970: 1_809_000_000)

    @Test(arguments: ProviderActionTravelKind.allCases)
    func exactReviewedHTTPSLinkIsTheOnlyAvailableHandoffAcrossTravelKinds(_ kind: ProviderActionTravelKind) {
        let runtime = makeRuntime()
        let resolution = runtime.resolve(
            providerID: "provider-\(kind.rawValue)", kind: kind, exactRecordID: "record-1",
            sourceVersion: "source-v1", sourceEvidenceSignature: "evidence-v1",
            suppliedURL: URL(string: "https://travel.example/reviewed/record-1")!,
            observedAt: now.addingTimeInterval(-30), expiresAt: now.addingTimeInterval(300), now: now
        )

        guard case let .review(request) = resolution else {
            Issue.record("Expected an exact reviewed-link handoff")
            return
        }
        #expect(request.travelKind == kind)
        #expect(request.suppliedURL.absoluteString == "https://travel.example/reviewed/record-1")
        #expect(runtime.confirmHandoff(request, now: now) == request.suppliedURL)
        #expect(runtime.receipts.count == 1)
        #expect(runtime.receipts[0].state == .handedOffOutcomeUncertain)
        #expect(runtime.receipts[0].suppliedURLDigest != request.suppliedURL.absoluteString)
    }

    @Test func missingUnknownAndNonHTTPSLinksFailClosedToManualRecovery() {
        let runtime = makeRuntime()
        for url in [nil, URL(string: "http://travel.example/not-secure")!] as [URL?] {
            let resolution = runtime.resolve(
                providerID: "a-carrier-not-in-the-catalog", kind: .flight, exactRecordID: "record-1",
                sourceVersion: "source-v1", sourceEvidenceSignature: "evidence-v1", suppliedURL: url,
                observedAt: now.addingTimeInterval(-30), expiresAt: now.addingTimeInterval(300), now: now
            )
            guard case let .manualRecovery(message) = resolution else {
                Issue.record("Expected manual recovery for missing or unsafe link")
                continue
            }
            #expect(message.contains("will not create a link"))
        }
    }

    @Test func expiryCancellationAndRepeatedConfirmationHaveOneDurableReceipt() {
        let runtime = makeRuntime()
        guard case let .review(request) = runtime.resolve(
            providerID: "hotel", kind: .lodging, exactRecordID: "stay-1", sourceVersion: "source-v1",
            sourceEvidenceSignature: "evidence-v1", suppliedURL: URL(string: "https://hotel.example/stay-1")!,
            observedAt: now.addingTimeInterval(-30), expiresAt: now.addingTimeInterval(30), now: now
        ) else {
            Issue.record("Expected review")
            return
        }
        runtime.cancel(request, now: now)
        #expect(runtime.receipts.count == 1)
        #expect(runtime.receipts[0].state == .cancelledBeforeHandoff)

        #expect(runtime.confirmHandoff(request, now: now) == request.suppliedURL)
        #expect(runtime.confirmHandoff(request, now: now) == request.suppliedURL)
        #expect(runtime.receipts.count == 1)
        #expect(runtime.receipts[0].state == .handedOffOutcomeUncertain)

        #expect(runtime.confirmHandoff(request, now: now.addingTimeInterval(31)) == nil)
        #expect(runtime.receipts.count == 1)
        #expect(runtime.receipts[0].state == .expired)
    }

    @Test func registryCoversKnownProviderFamiliesButEnablesNoAPIOrDeepLink() {
        let registry = ProviderActionCapabilityRegistry.production
        #expect(registry.isValid())
        #expect(registry.capabilities.contains { $0.travelKinds.contains(.flight) })
        #expect(registry.capabilities.contains { $0.travelKinds.contains(.lodging) })
        #expect(registry.capabilities.contains { $0.travelKinds.contains(.rail) })
        #expect(registry.capabilities.contains { $0.travelKinds.contains(.rentalCar) })
        #expect(registry.capabilities.contains { $0.travelKinds.contains(.groundRide) && $0.travelKinds.contains(.parking) && $0.travelKinds.contains(.terminalTransfer) })
        #expect(registry.capabilities.allSatisfy { $0.availability == .unconfigured })
    }

    private func makeRuntime() -> ProviderActionRuntime {
        let suite = "ProviderActionRuntimeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return ProviderActionRuntime(defaults: defaults)
    }
}

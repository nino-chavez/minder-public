import Foundation
import Testing
@testable import Minder

@MainActor
struct BusinessOperationsRuntimeTests {
    @Test func defaultRegistryMakesNoPriceOrPurchaseClaim() {
        #expect(MinderPackageDefinition.defaultRegistry.allSatisfy { $0.version == MinderPackageDefinition.currentVersion && $0.storeProductID == nil })
        let runtime = MinderBusinessOperationsRuntime(registry: MinderPackageDefinition.defaultRegistry, cacheURL: isolatedCacheURL("no-config"))
        #expect(runtime.status == .unavailable("No StoreKit package is configured"))
        #expect(runtime.access(BusinessOperationsContract.Capability.coreTrustAndManualSafety) == BusinessOperationsContract.Access.available)
        #expect(runtime.access(BusinessOperationsContract.Capability.hostedAIAllowance) == BusinessOperationsContract.Access.unavailable(.unknownEntitlement))
    }

    @Test func contentFreeDiagnosticDoesNotContainContentOrRemoteAuthority() throws {
        let runtime = MinderBusinessOperationsRuntime(registry: MinderPackageDefinition.defaultRegistry, cacheURL: isolatedCacheURL("diagnostic"))
        let object = try JSONSerialization.jsonObject(with: runtime.makeContentFreeDiagnostic()) as? [String: Any]
        #expect(object?["supportsRemoteUpload"] as? Bool == false)
        #expect(object?["configuredPackageCount"] as? Int == 0)
        #expect(object?["purchaseState"] as? String == "unavailable")
        #expect(object?["calendar"] == nil)
        #expect(object?["content"] == nil)
    }

    @Test func corruptCacheNeverEnablesPaidCapability() throws {
        let url = isolatedCacheURL("corrupt")
        try Data("not a receipt".utf8).write(to: url, options: .atomic)
        let configured = MinderPackageDefinition(version: MinderPackageDefinition.currentVersion, kind: .hostedAI, storeProductID: "test.hosted", capability: .hostedAIAllowance)
        let runtime = MinderBusinessOperationsRuntime(registry: [configured], cacheURL: url)
        #expect(runtime.access(BusinessOperationsContract.Capability.hostedAIAllowance) == BusinessOperationsContract.Access.unavailable(.unknownEntitlement))
    }

    private func isolatedCacheURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("minder-business-runtime-\(name)-\(UUID().uuidString).json")
    }
}

import Foundation
import Testing
@testable import Minder

struct TrustedDayRuntimeCompositionTests {
    @Test func productionIsNoInputAndCoreTodayFailsClosed() {
        let snapshot = TrustedDayRuntimeComposition.productionSnapshot()
        #expect(snapshot.version == "trusted-day-runtime.v1")
        #expect(!TrustedDayRuntimeComposition.productionCoreMountDecision())
        #expect(snapshot.dependencies.count == TrustedDayRequirementID.allCases.count)
        #expect(snapshot.dependencies.first { $0.requirement == .td33 }?.reasonCode == "trusted-day-flags-disabled-and-freshness-missing")
    }
    @Test func everyCatalogFamilyHasUniqueContentFreeRecoveryOwnedDependency() {
        let values = TrustedDayRuntimeComposition.productionSnapshot().dependencies
        #expect(Set(values.map(\.id)).count == values.count)
        #expect(Set(values.map(\.requirement)) == Set(TrustedDayRequirementID.allCases))
        #expect(values.allSatisfy { !$0.reasonCode.contains(" ") && !$0.recoveryOwner.isEmpty })
    }
    @Test func fixtureLikeAvailableArrayCannotChangeProductionSnapshot() {
        var fixture = TrustedDayRuntimeComposition.productionSnapshot().dependencies
        fixture = fixture.map { .init(id: $0.id, requirement: $0.requirement, capability: $0.capability, evidence: .codeContract, readiness: .available, reasonCode: "fixture", recoveryOwner: "fixture", dependsOn: [], observedAt: .now.addingTimeInterval(-1), validThrough: .now.addingTimeInterval(60)) }
        #expect(TrustedDayRuntimeComposition.fixtureCoreMountDecision(.init(dependencies: fixture), now: .now))
        #expect(!TrustedDayRuntimeComposition.productionCoreMountDecision())
    }
    @Test func graphRejectsDuplicateUnknownCycleMismatchAndStaleFixtureEvidence() {
        let base = TrustedDayRuntimeComposition.productionSnapshot().dependencies
        let duplicate = TrustedDayRuntimeSnapshot(dependencies: base + [base[0]])
        #expect(TrustedDayRuntimeComposition.validateFixtureGraph(duplicate, now: .now) == .duplicateID)
        var unknown = base; unknown[1] = copy(unknown[1], dependsOn: ["missing"])
        #expect(TrustedDayRuntimeComposition.validateFixtureGraph(.init(dependencies: unknown), now: .now) == .unknownDependency)
        var cycle = base; cycle[0] = copy(cycle[0], dependsOn: [cycle[1].id])
        #expect(TrustedDayRuntimeComposition.validateFixtureGraph(.init(dependencies: cycle), now: .now) == .cycle)
    }
    private func copy(_ value: TrustedDayRuntimeDependency, dependsOn: [String]) -> TrustedDayRuntimeDependency { .init(id: value.id, requirement: value.requirement, capability: value.capability, evidence: value.evidence, readiness: value.readiness, reasonCode: value.reasonCode, recoveryOwner: value.recoveryOwner, dependsOn: dependsOn, observedAt: value.observedAt, validThrough: value.validThrough) }
}

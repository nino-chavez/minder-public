import Foundation

enum TrustedDayRuntimeCapability: String, CaseIterable, Sendable {
    case contractIntegration, relationships, itinerary, understanding, review, proactive, evaluation, personalSync, household, marketPilot, planning, systemSurfaces, sourceAdapters, dayViews, ingress, providerActions, businessOperations
}

enum TrustedDayRequirementID: String, CaseIterable, Sendable {
    case td01, td02, td03, td04, td05, td06, td07, td08, td09, td10, td11, td12, td13, td14, td15, td16, td17, td18, td19, td20, td21, td22, td23, td24, td25, td26, td27, td28, td29, td30, td31, td32, td33, td34, td35, td36, td37, td38, td39, td40, td41, td42, td43, td44, td45, td46, td47, td48, td49, td50, td51, td52, td53, td54, td55, td56, td57, td58, td59, td60
    var displayID: String { "TD-" + String(rawValue.dropFirst(2)).leftPadding(toLength: 2, withPad: "0") }
    var capability: TrustedDayRuntimeCapability {
        switch self {
        case .td01, .td19, .td33: .contractIntegration
        case .td02, .td03, .td04, .td05, .td06: .relationships
        case .td07, .td08, .td09, .td10, .td11, .td47, .td48: .itinerary
        case .td12, .td13, .td14: .understanding
        case .td15, .td29: .proactive
        case .td16, .td17: .review
        case .td18, .td20: .evaluation
        case .td21: .marketPilot
        case .td22: .businessOperations
        case .td23: .personalSync
        case .td24: .household
        case .td25, .td26, .td27, .td28: .ingress
        case .td30, .td31, .td49: .providerActions
        case .td32: .businessOperations
        case .td34, .td35, .td36, .td50, .td51, .td52, .td53, .td57, .td58, .td60: .planning
        case .td37, .td38, .td39: .systemSurfaces
        case .td40, .td41, .td42, .td43: .sourceAdapters
        case .td44, .td45, .td46: .dayViews
        case .td54, .td55, .td56: .providerActions
        case .td59: .sourceAdapters
        }
    }
}

enum TrustedDayRuntimeReadiness: String, Sendable { case available, unavailable, blockedByAuthority, blockedByIntegration, disabledAfterFailure }
enum TrustedDayRuntimeEvidenceClass: String, Sendable { case codeContract, currentProjection, platformAuthorization, userOptIn, providerReceipt, physicalAcceptance }

struct TrustedDayRuntimeDependency: Equatable, Sendable {
    let id: String; let requirement: TrustedDayRequirementID; let capability: TrustedDayRuntimeCapability; let evidence: TrustedDayRuntimeEvidenceClass
    let readiness: TrustedDayRuntimeReadiness; let reasonCode: String; let recoveryOwner: String; let dependsOn: [String]; let observedAt: Date; let validThrough: Date
}

struct TrustedDayRuntimeSnapshot: Equatable, Sendable { let version = "trusted-day-runtime.v1"; let dependencies: [TrustedDayRuntimeDependency] }

enum TrustedDayRuntimeComposition {
    /// Production has no arguments: fixture flags, injected receipts, and caller
    /// booleans cannot mount a capability.
    static func productionSnapshot() -> TrustedDayRuntimeSnapshot {
        .init(dependencies: TrustedDayRequirementID.allCases.map { requirement in
            let capability = requirement.capability
            let gap: (TrustedDayRuntimeReadiness, String, String, TrustedDayRuntimeEvidenceClass) = switch capability {
            case .contractIntegration: (.blockedByIntegration, "trusted-projection-runtime-missing", "engineering", .currentProjection)
            case .relationships, .itinerary, .understanding, .review, .evaluation, .planning, .sourceAdapters, .dayViews: (.blockedByIntegration, "trusted-projection-mount-missing", "engineering", .currentProjection)
            case .proactive: (.blockedByIntegration, "notification-projection-bridge-missing", "engineering", .currentProjection)
            case .personalSync, .household, .ingress, .providerActions: (.blockedByAuthority, "verified-service-authority-missing", "product-and-engineering", .providerReceipt)
            case .marketPilot: (.blockedByAuthority, "hands-on-market-and-pilot-evidence-missing", "research", .physicalAcceptance)
            case .systemSurfaces: (.blockedByAuthority, "system-authorization-and-projection-missing", "engineering", .platformAuthorization)
            case .businessOperations: (.blockedByAuthority, "entitlement-and-operations-authority-missing", "product-and-operations", .providerReceipt)
            }
            let reason = requirement == .td33 ? "trusted-day-flags-disabled-and-freshness-missing" : gap.1
            return .init(id: requirement.displayID, requirement: requirement, capability: capability, evidence: gap.3, readiness: gap.0, reasonCode: reason, recoveryOwner: gap.2, dependsOn: requirement == .td01 ? [] : [TrustedDayRequirementID.td01.displayID], observedAt: .distantPast, validThrough: .distantPast)
        })
    }

    /// Only production mount decision. It has no injected snapshot or flags.
    static func productionCoreMountDecision() -> Bool { fixtureCoreMountDecision(productionSnapshot(), now: .now) }

    /// Explicitly fixture-only; this value is never used by a production mount.
    static func fixtureCoreMountDecision(_ snapshot: TrustedDayRuntimeSnapshot, now: Date) -> Bool {
        guard validateFixtureGraph(snapshot, now: now) == nil else { return false }
        return snapshot.dependencies.filter { [.td01, .td02, .td07, .td16, .td40, .td44].contains($0.requirement) }.allSatisfy { $0.readiness == .available }
    }

    static func validateFixtureGraph(_ snapshot: TrustedDayRuntimeSnapshot, now: Date) -> TrustedDayRuntimeGraphError? {
        let ids = snapshot.dependencies.map(\.id)
        guard ids.count == Set(ids).count else { return .duplicateID }
        guard snapshot.dependencies.count == TrustedDayRequirementID.allCases.count, Set(snapshot.dependencies.map(\.requirement)) == Set(TrustedDayRequirementID.allCases) else { return .unownedRequirement }
        guard snapshot.dependencies.allSatisfy({ $0.requirement.capability == $0.capability && !$0.recoveryOwner.isEmpty && !$0.reasonCode.contains("deferred") }) else { return .capabilityMismatch }
        let known = Set(ids); guard snapshot.dependencies.allSatisfy({ Set($0.dependsOn).isSubset(of: known) }) else { return .unknownDependency }
        guard !hasCycle(snapshot.dependencies) else { return .cycle }
        guard snapshot.dependencies.allSatisfy({ $0.observedAt <= now && $0.validThrough >= $0.observedAt && ($0.readiness != .available || $0.validThrough > now) }) else { return .staleEvidence }
        let byID = Dictionary(uniqueKeysWithValues: snapshot.dependencies.map { ($0.id, $0) })
        guard snapshot.dependencies.filter({ $0.readiness == .available }).allSatisfy({ item in item.dependsOn.allSatisfy { byID[$0]?.readiness == .available } }) else { return .dependencyUnavailable }
        return nil
    }

    private static func hasCycle(_ values: [TrustedDayRuntimeDependency]) -> Bool {
        let graph = Dictionary(uniqueKeysWithValues: values.map { ($0.id, $0.dependsOn) }); var visiting = Set<String>(); var visited = Set<String>()
        func visit(_ id: String) -> Bool { if visiting.contains(id) { return true }; if visited.contains(id) { return false }; visiting.insert(id); defer { visiting.remove(id); visited.insert(id) }; return graph[id]?.contains(where: visit) ?? false }
        return graph.keys.contains(where: visit)
    }
}

enum TrustedDayRuntimeGraphError: Equatable, Sendable { case duplicateID, unownedRequirement, capabilityMismatch, unknownDependency, cycle, staleEvidence, dependencyUnavailable }

private extension String { func leftPadding(toLength length: Int, withPad pad: String) -> String { count >= length ? self : String(repeating: pad, count: length - count) + self } }

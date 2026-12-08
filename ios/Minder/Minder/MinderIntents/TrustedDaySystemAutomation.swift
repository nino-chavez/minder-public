import CryptoKit
import Foundation

/// Stable stored codes. Localized copy is derived only at presentation time.
enum TrustedDaySystemAutomationSchema: String, CaseIterable, Equatable, Sendable {
    case v1 = "minder.trusted-day.system-automation.v1"
}

struct TrustedDaySystemCommandID: Equatable, Hashable, Sendable {
    let rawValue: UUID
}

struct TrustedDaySystemAutomationRuleID: Equatable, Hashable, Sendable {
    let rawValue: UUID
}

enum TrustedDaySystemCommandKind: String, CaseIterable, Equatable, Sendable {
    case openToday
    case openNamedDayView
    case addToMinderDraft
    case openNextReview
    case showLeavePlan
    case returnToAllSources
}

enum TrustedDaySystemAutomationTriggerKind: String, CaseIterable, Equatable, Sendable {
    case shortcut
    case focus
    case time
    case location

    var requiredReasonCode: TrustedDaySystemAutomationReasonCode {
        switch self {
        case .shortcut: .personShortcut
        case .focus: .personFocus
        case .time: .personTimeRule
        case .location: .personLocationRule
        }
    }
}

enum TrustedDaySystemAutomationReasonCode: String, CaseIterable, Equatable, Sendable {
    case personShortcut = "person-shortcut"
    case personFocus = "person-focus"
    case personTimeRule = "person-time-rule"
    case personLocationRule = "person-location-rule"

    var displayKey: String { rawValue }
}

struct TrustedDaySystemCommand: Equatable, Sendable {
    let id: TrustedDaySystemCommandID
    let schema: TrustedDaySystemAutomationSchema
    let kind: TrustedDaySystemCommandKind
    let request: TrustedDayIntentRequest
    let issuedAt: Date
    let expiresAt: Date

    var isWellFormed: Bool {
        guard issuedAt < expiresAt else { return false }
        return switch (kind, request) {
        case (.openToday, .openToday), (.openNamedDayView, .openNamedDayView),
             (.addToMinderDraft, .startReviewedDraft), (.openNextReview, .openNextExactReview),
             (.showLeavePlan, .showCurrentLeavePlan), (.returnToAllSources, .returnToAllSources): true
        default: false
        }
    }
}

/// Untrusted adapter or fixture data. A declared author is never proof that a
/// person authored a rule; the runtime has no verified rule-authority bridge.
/// The codes remain locale-neutral stored values rather than model prose.
struct TrustedDaySystemAutomationRule: Equatable, Sendable {
    let id: TrustedDaySystemAutomationRuleID
    let schema: TrustedDaySystemAutomationSchema
    let declaredAuthorCode: String
    let trigger: TrustedDaySystemAutomationTriggerKind
    let reasonCode: String
    let target: TrustedDayNamedDayViewTarget
    let diagnosticSignature: String
    let createdAt: Date
    let expiresAt: Date

    var isWellFormed: Bool {
        declaredAuthorCode == "person"
            && TrustedDaySystemAutomationReasonCode(rawValue: reasonCode) != nil
            && !diagnosticSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && createdAt < expiresAt
            && target.contractVersion == .current
    }

    var canonicalDigest: String {
        let membership: String
        switch target.membership {
        case .allConfigured: membership = "all"
        case let .exact(ids): membership = "exact:" + ids.map(\.rawValue).sorted().joined(separator: ",")
        }
        let material = [
            schema.rawValue, declaredAuthorCode, trigger.rawValue, reasonCode, target.id.rawValue.uuidString,
            target.name, membership, String(target.createdAt.timeIntervalSince1970),
            String(target.updatedAt.timeIntervalSince1970), diagnosticSignature,
            String(createdAt.timeIntervalSince1970), String(expiresAt.timeIntervalSince1970)
        ].joined(separator: "\u{1F}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum TrustedDaySystemAutomationFixtureRejection: Error, Equatable, Sendable {
    case invalidCommand
    case featureDisabled
    case staleRule
    case missingReason
    case reasonDoesNotMatchTrigger
    case nonPersonAuthor
    case missingView
    case ambiguousViewName
    case viewBindingMismatch
    case invalidView
    case replay
    case collision
}

struct TrustedDaySystemAutomationFixtureLedger: Equatable, Sendable {
    fileprivate var ruleDigests: [TrustedDaySystemAutomationRuleID: String] = [:]
}

struct TrustedDaySystemAutomationFixtureResult: Equatable, Sendable {
    let command: TrustedDaySystemCommand
    let activeViewReason: TrustedDaySystemAutomationReasonCode
    let returnToAllSources: TrustedDayIntentRequest
}

/// Pure fixture validation. A successful result means only that supplied data
/// is internally consistent; it never attests verified person authorship. The
/// route is for a future app-owned bridge and does not select a view or call an
/// Apple system API.
enum TrustedDaySystemAutomationFixtureValidator {
    static func validate(
        command: TrustedDaySystemCommand,
        rule: TrustedDaySystemAutomationRule,
        flags: TrustedDayFeatureFlags,
        dayViews: [DayView],
        now: Date,
        ledger: TrustedDaySystemAutomationFixtureLedger
    ) -> (result: Result<TrustedDaySystemAutomationFixtureResult, TrustedDaySystemAutomationFixtureRejection>, ledger: TrustedDaySystemAutomationFixtureLedger) {
        guard command.schema == rule.schema, command.isWellFormed, command.issuedAt <= now, command.expiresAt > now else {
            return (.failure(.invalidCommand), ledger)
        }
        guard flags.systemSurfacesEnabled, flags.dayViewsEnabled else { return (.failure(.featureDisabled), ledger) }
        guard rule.createdAt <= now, rule.expiresAt > now else { return (.failure(.staleRule), ledger) }
        guard rule.declaredAuthorCode == "person" else { return (.failure(.nonPersonAuthor), ledger) }
        guard TrustedDaySystemAutomationReasonCode(rawValue: rule.reasonCode) != nil else { return (.failure(.missingReason), ledger) }
        guard rule.reasonCode == rule.trigger.requiredReasonCode.rawValue else { return (.failure(.reasonDoesNotMatchTrigger), ledger) }
        guard rule.isWellFormed else { return (.failure(.invalidCommand), ledger) }

        let named = dayViews.filter { $0.name == rule.target.name }
        guard !named.isEmpty else { return (.failure(.missingView), ledger) }
        guard named.count == 1, let exact = named.first else { return (.failure(.ambiguousViewName), ledger) }
        guard exact.id == rule.target.id,
              exact.membership == rule.target.membership,
              exact.createdAt == rule.target.createdAt,
              exact.updatedAt == rule.target.updatedAt,
              exact.contractVersion == rule.target.contractVersion else {
            return (.failure(.viewBindingMismatch), ledger)
        }
        guard (try? TrustedDayContractValidator.validate(exact)) != nil else { return (.failure(.invalidView), ledger) }
        guard case let .openNamedDayView(commandTarget) = command.request,
              command.kind == .openNamedDayView,
              commandTarget == rule.target else { return (.failure(.invalidCommand), ledger) }

        if let existing = ledger.ruleDigests[rule.id] {
            return existing == rule.canonicalDigest ? (.failure(.replay), ledger) : (.failure(.collision), ledger)
        }
        var next = ledger
        next.ruleDigests[rule.id] = rule.canonicalDigest
        return (.success(.init(command: command, activeViewReason: TrustedDaySystemAutomationReasonCode(rawValue: rule.reasonCode)!, returnToAllSources: .returnToAllSources)), next)
    }
}

enum TrustedDaySystemAutomationRuntimeUnavailable: Equatable, Sendable {
    case shortcutFocusAuthorityMissing
    case verifiedRuleAuthorityMissing
}

/// Production automation has no caller input and always fails closed until
/// verified Focus and system-rule authority exist.
enum TrustedDaySystemAutomationRuntimeBoundary {
    static func currentAvailability() -> [TrustedDaySystemAutomationRuntimeUnavailable] {
        [.shortcutFocusAuthorityMissing, .verifiedRuleAuthorityMissing]
    }
}

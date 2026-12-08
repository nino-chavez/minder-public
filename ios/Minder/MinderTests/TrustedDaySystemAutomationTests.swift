import Foundation
import Testing
@testable import Minder

struct TrustedDaySystemAutomationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func closedCommandsCarryOnlyOpenOrReviewRequests() {
        let target = dayViewTarget()
        let requests: [(TrustedDaySystemCommandKind, TrustedDayIntentRequest)] = [
            (.openToday, .openToday),
            (.openNamedDayView, .openNamedDayView(target)),
            (.addToMinderDraft, .startReviewedDraft(.init(review: reviewTarget()))),
            (.openNextReview, .openNextExactReview(reviewTarget())),
            (.showLeavePlan, .showCurrentLeavePlan(leavePlan())),
            (.returnToAllSources, .returnToAllSources)
        ]

        for (kind, request) in requests {
            #expect(command(kind: kind, request: request).isWellFormed)
        }
        #expect(!command(kind: .openToday, request: .returnToAllSources).isWellFormed)
        #expect(Mirror(reflecting: TrustedDayIntentRequest.openToday).children.isEmpty)
    }

    @Test func personRuleSelectsExactBoundViewWithVisibleReasonAndReturnCommand() throws {
        let rule = validRule()
        let outcome = TrustedDaySystemAutomationFixtureValidator.validate(
            command: command(), rule: rule, flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: .init()
        )
        let value = try #require(try? outcome.result.get())

        #expect(value.command.request == .openNamedDayView(dayViewTarget()))
        #expect(value.activeViewReason == .personFocus)
        #expect(value.activeViewReason.displayKey == "person-focus")
        #expect(value.returnToAllSources == .returnToAllSources)
        #expect(Mirror(reflecting: value).children.compactMap(\.label).sorted() == ["activeViewReason", "command", "returnToAllSources"])
    }

    @Test func enabledFixtureFlagsCannotActivateRuntimeAutomation() {
        let fixture = TrustedDaySystemAutomationFixtureValidator.validate(
            command: command(), rule: validRule(), flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: .init()
        )

        #expect((try? fixture.result.get()) != nil)
        #expect(TrustedDaySystemAutomationRuntimeBoundary.currentAvailability() == [.shortcutFocusAuthorityMissing, .verifiedRuleAuthorityMissing])
    }

    @Test func duplicateNamesAndExactMembershipOrVersionMismatchesFailClosed() {
        let view = dayView()
        let duplicate = DayView(id: .init(rawValue: uuid("CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")), name: view.name, kind: .saved, membership: .exact([.init(rawValue: "family")]), sortOrder: 1, createdAt: now, updatedAt: now)
        #expect(rejection(dayViews: [view, duplicate]) == .ambiguousViewName)

        let mismatchedMembership = rule(target: .init(id: view.id, name: view.name, membership: .exact([.init(rawValue: "family")]), createdAt: view.createdAt, updatedAt: view.updatedAt))
        #expect(rejection(rule: mismatchedMembership) == .viewBindingMismatch)

        let renamed = rule(target: .init(id: view.id, name: "Renamed", membership: view.membership, createdAt: view.createdAt, updatedAt: view.updatedAt))
        #expect(rejection(rule: renamed) == .missingView)

        let recreated = rule(target: .init(id: view.id, name: view.name, membership: view.membership, createdAt: view.createdAt.addingTimeInterval(-1), updatedAt: view.updatedAt))
        #expect(rejection(rule: recreated) == .viewBindingMismatch)
    }

    @Test func staleModelAuthoredAndReasonlessRulesNeverSelectAView() {
        let stale = rule(expiresAt: now)
        let model = rule(author: "model")
        let reasonless = rule(reason: "")
        let mismatchedReason = rule(reason: "person-shortcut")

        #expect(rejection(rule: stale) == .staleRule)
        #expect(rejection(rule: model) == .nonPersonAuthor)
        #expect(rejection(rule: reasonless) == .missingReason)
        #expect(rejection(rule: mismatchedReason) == .reasonDoesNotMatchTrigger)
    }

    @Test func everyClosedTriggerRequiresItsOwnExactReasonCode() {
        let cases: [(TrustedDaySystemAutomationTriggerKind, String)] = [
            (.shortcut, "person-shortcut"), (.focus, "person-focus"),
            (.time, "person-time-rule"), (.location, "person-location-rule")
        ]
        for (trigger, reason) in cases {
            let result = TrustedDaySystemAutomationFixtureValidator.validate(command: command(), rule: rule(reason: reason, trigger: trigger), flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: .init())
            #expect((try? result.result.get()) != nil)
        }
    }

    @Test func exactRuleReplayAndAlteredRuleIDCollisionAreDistinct() {
        let original = validRule()
        let first = TrustedDaySystemAutomationFixtureValidator.validate(command: command(), rule: original, flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: .init())
        let replay = TrustedDaySystemAutomationFixtureValidator.validate(command: command(), rule: original, flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: first.ledger)
        let altered = rule(diagnosticSignature: "altered-fixture-signature")
        let collision = TrustedDaySystemAutomationFixtureValidator.validate(command: command(), rule: altered, flags: enabledFlags(), dayViews: [dayView()], now: now, ledger: first.ledger)

        #expect((try? first.result.get()) != nil)
        #expect(rejection(replay.result) == .replay)
        #expect(rejection(collision.result) == .collision)
        #expect(replay.ledger == first.ledger)
        #expect(collision.ledger == first.ledger)
    }

    private func rejection(
        rule: TrustedDaySystemAutomationRule? = nil,
        dayViews: [DayView]? = nil
    ) -> TrustedDaySystemAutomationFixtureRejection? {
        rejection(TrustedDaySystemAutomationFixtureValidator.validate(command: command(), rule: rule ?? validRule(), flags: enabledFlags(), dayViews: dayViews ?? [dayView()], now: now, ledger: .init()).result)
    }

    private func rejection(_ result: Result<TrustedDaySystemAutomationFixtureResult, TrustedDaySystemAutomationFixtureRejection>) -> TrustedDaySystemAutomationFixtureRejection? {
        guard case let .failure(value) = result else { return nil }
        return value
    }

    private func enabledFlags() -> TrustedDayFeatureFlags {
        .init(dayViewsEnabled: true, systemSurfacesEnabled: true)
    }

    private func command(
        kind: TrustedDaySystemCommandKind = .openNamedDayView,
        request: TrustedDayIntentRequest? = nil
    ) -> TrustedDaySystemCommand {
        .init(id: .init(rawValue: uuid("11111111-1111-1111-1111-111111111111")), schema: .v1, kind: kind, request: request ?? .openNamedDayView(dayViewTarget()), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
    }

    private func validRule() -> TrustedDaySystemAutomationRule { rule() }

    private func rule(
        target: TrustedDayNamedDayViewTarget? = nil,
        author: String = "person",
        reason: String = "person-focus",
        trigger: TrustedDaySystemAutomationTriggerKind = .focus,
        diagnosticSignature: String = "fixture-signature-v1",
        expiresAt: Date? = nil
    ) -> TrustedDaySystemAutomationRule {
        .init(id: .init(rawValue: uuid("22222222-2222-2222-2222-222222222222")), schema: .v1, declaredAuthorCode: author, trigger: trigger, reasonCode: reason, target: target ?? dayViewTarget(), diagnosticSignature: diagnosticSignature, createdAt: now.addingTimeInterval(-1), expiresAt: expiresAt ?? now.addingTimeInterval(60))
    }

    private func dayView() -> DayView {
        .init(id: .init(rawValue: uuid("AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")), name: "Work", kind: .saved, membership: .exact([.init(rawValue: "work")]), sortOrder: 1, createdAt: now.addingTimeInterval(-100), updatedAt: now.addingTimeInterval(-10))
    }

    private func dayViewTarget() -> TrustedDayNamedDayViewTarget {
        let view = dayView()
        return .init(id: view.id, name: view.name, membership: view.membership, createdAt: view.createdAt, updatedAt: view.updatedAt)
    }

    private func reviewTarget() -> TrustedDayExactReviewTarget {
        .init(proposalID: .init(rawValue: uuid("33333333-3333-3333-3333-333333333333")), exactTarget: .init(kind: .minderActivity, opaqueID: "activity-1"), evidenceSignature: "review-evidence")
    }

    private func leavePlan() -> TrustedDayCurrentLeavePlan {
        .init(id: .init(rawValue: uuid("44444444-4444-4444-4444-444444444444")), exactTarget: .init(kind: .calendarEvent, opaqueID: "event-1"), leaveBy: now.addingTimeInterval(1_800), evidenceSignature: "leave-evidence", evidenceIDs: [.init(rawValue: uuid("55555555-5555-5555-5555-555555555555"))], generatedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
    }

    private func uuid(_ raw: String) -> UUID { UUID(uuidString: raw)! }
}

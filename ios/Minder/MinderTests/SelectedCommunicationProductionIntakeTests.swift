import Foundation
import Testing
@testable import Minder

struct SelectedCommunicationProductionIntakeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func explicitSelectionIsLocalReadyWithoutHostedAuthority() throws {
        let store = try store()
        let result = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        guard case let .accepted(draft) = result else { Issue.record("Expected a local review draft"); return }
        #expect(draft.boundary?.literalText == "Only this sentence.")
        #expect(draft.pointer.itemID == id("message-a"))
        #expect(draft.pointer.conversationID == id("thread-a"))
    }

    @Test func sameTitleInAnotherThreadDoesNotDeduplicate() throws {
        let store = try store()
        _ = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        let other = SelectedCommunicationExplicitSelection(operationID: id("operation-b"), pointer: pointer(item: "message-b", thread: "thread-b"), kind: .message, literalText: "Only this sentence.", linkBack: .init(opaqueRouteID: id("route-b")))
        guard case .accepted = SelectedCommunicationProductionIntake.review(other, retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now) else { Issue.record("A different selected thread must remain available"); return }
    }

    @Test @MainActor func explicitCapabilityIsOneUseAndCannotBeReplayed() throws {
        let store = try store()
        let coordinator = SelectedCommunicationExplicitIntakeCoordinator()
        let capability = try #require(coordinator.beginSharePasteOrFileSelection(selection()))
        guard case .accepted = coordinator.consume(capability, retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now) else { Issue.record("Expected the explicit selection to be accepted once"); return }
        #expect(coordinator.consume(capability, retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now) == .rejected(.invalidAuthority))
    }

    @Test func sameLiteralFromAnotherSourceOrAccountDoesNotDeduplicate() throws {
        let store = try store()
        _ = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        for (source, account, operation) in [("another-source", "account-a", "operation-source"), ("shared-app", "another-account", "operation-account")] {
            let selected = SelectedCommunicationExplicitSelection(operationID: id(operation), pointer: .init(sourceAppID: id(source), accountID: id(account), conversationID: id("thread-a"), itemID: id("message-a")), kind: .message, literalText: "Only this sentence.", linkBack: .init(opaqueRouteID: id("route-" + operation)))
            guard case .accepted = SelectedCommunicationProductionIntake.review(selected, retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now) else { Issue.record("Different source/account selection must remain distinct"); return }
        }
    }

    @Test func authenticatedStoreFailsClosedAfterTamperAndExportIsRedacted() throws {
        let url = temporaryURL(); let store = try SelectedCommunicationDurableStore(url: url, key: Data(repeating: 7, count: 32))
        _ = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        let export = try #require(String(data: store.redactedExport(now: now), encoding: .utf8))
        #expect(!export.contains("Only this sentence."))
        try Data("tampered".utf8).write(to: url, options: .atomic)
        #expect(throws: SelectedCommunicationDurableStore.StoreError.corrupt) { try store.load(now: now) }
    }

    @Test func expiredRetentionPurgesRawTextAndRevokePersistsAcrossReload() throws {
        let url = temporaryURL(); let key = Data(repeating: 8, count: 32); let store = try SelectedCommunicationDurableStore(url: url, key: key)
        _ = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(1), store: store, now: now)
        #expect(try store.load(now: now.addingTimeInterval(1)).drafts[id("operation-a")]?.boundary == nil)
        try store.revoke(accountID: id("account-a"), now: now.addingTimeInterval(1))
        let reloaded = try SelectedCommunicationDurableStore(url: url, key: key).load(now: now.addingTimeInterval(1))
        #expect(reloaded.drafts[id("operation-a")] == nil)
    }

    @Test func deleteAndRevokeAllowExplicitReselectionWithoutTouchingAnotherAccount() throws {
        let store = try store()
        _ = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        _ = try store.delete(operationID: id("operation-a"), now: now)
        guard case .accepted = SelectedCommunicationProductionIntake.review(selection(), retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now) else { Issue.record("Explicit reselection should start a fresh review"); return }
        let other = SelectedCommunicationExplicitSelection(operationID: id("operation-c"), pointer: .init(sourceAppID: id("shared-app"), accountID: id("account-b"), conversationID: id("thread-c"), itemID: id("message-c")), kind: .message, literalText: "Only this sentence.", linkBack: .init(opaqueRouteID: id("route-c")))
        _ = SelectedCommunicationProductionIntake.review(other, retentionExpiresAt: now.addingTimeInterval(60), store: store, now: now)
        try store.revoke(accountID: id("account-a"), now: now)
        let restored = try store.load(now: now)
        #expect(restored.drafts[id("operation-a")] == nil)
        #expect(restored.drafts[id("operation-c")] != nil)
    }

    private func selection() -> SelectedCommunicationExplicitSelection { .init(operationID: id("operation-a"), pointer: pointer(), kind: .message, literalText: "Only this sentence.", linkBack: .init(opaqueRouteID: id("route-a"))) }
    private func pointer(item: String = "message-a", thread: String = "thread-a") -> SelectedCommunicationPointer { .init(sourceAppID: id("shared-app"), accountID: id("account-a"), conversationID: id(thread), itemID: id(item)) }
    private func id(_ raw: String) -> SelectedCommunicationID { .init(rawValue: raw) }
    private func store() throws -> SelectedCommunicationDurableStore { try .init(url: temporaryURL(), key: Data(repeating: 4, count: 32)) }
    private func temporaryURL() -> URL { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension("selected") }
}

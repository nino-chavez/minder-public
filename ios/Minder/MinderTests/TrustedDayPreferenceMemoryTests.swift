import CryptoKit
import Foundation
import Testing
@testable import Minder

private final class TrustedDayPreferenceTestJournalNamespace {
    let directory: URL

    init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("minder-td60-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

@Suite(.serialized)
struct TrustedDayPreferenceMemoryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let journalKey = Data(repeating: 7, count: 32)
    private let journalNamespace = TrustedDayPreferenceTestJournalNamespace()
    private var journalURL: URL {
        let testName = Test.current?.name ?? "unknown"
        let digest = SHA256.hash(data: Data(testName.utf8)).map { String(format: "%02x", $0) }.joined()
        return journalNamespace.directory.appendingPathComponent("\(digest).journal")
    }

    @Test func allTypedInputsRequireAnExplicitReviewedOperation() throws {
        for key in TrustedDayPreferenceKey.allCases {
            var memory = memory()
            try apply(.set(value(key: key)), to: &memory, id: key.rawValue)
            #expect(try memory.resolve(request(key), now: now).kind == .setting)
        }
        #expect(try resolve(.transportMode(.airportShuttle), .transportMode) == .transportMode(.airportShuttle))
        #expect(try resolve(.mobility(.wheelchair), .mobilityAccessibility) == .mobility(.wheelchair))
        #expect(try resolve(.vehicle(.electricCharging), .vehicleConstraint) == .vehicle(.electricCharging))
        #expect(try resolve(.parking(.remoteLot), .parkingAssumption) == .parking(.remoteLot))
        #expect(try resolve(.terminalTransfer(.shuttle), .terminalTransferAssumption) == .terminalTransfer(.shuttle))
    }

    @Test func exactCurrentSourceFactWinsButGlobalFutureAndExpiredFactsCannot() throws {
        var memory = memory()
        try apply(.override(value(key: .buffer, payload: .minutes(15), expires: now.addingTimeInterval(20))), to: &memory, id: "override")
        #expect(try memory.resolve(request(.buffer, fact: fact(.minutes(5))), now: now).kind == .sourceFact)
        #expect(try memory.resolve(request(.buffer, fact: fact(.minutes(5), issued: now.addingTimeInterval(1))), now: now).kind == .override)
        #expect(try memory.resolve(request(.buffer, fact: fact(.minutes(5), expires: now)), now: now).kind == .override)
        let global = TrustedDayPreferenceSourceFact.fixture(key: .buffer, value: .minutes(5), scope: scope(source: nil), evidence: evidence(), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(10), authorityKey: journalKey)
        #expect(try memory.resolve(request(.buffer, fact: global), now: now).kind == .override)
    }

    @Test func precedenceIsFactOverrideMostSpecificSettingThenAcceptedSuggestion() throws {
        var memory = memory()
        try apply(.set(value(key: .buffer, payload: .minutes(30), scope: scope(item: nil))), to: &memory, id: "setting")
        try apply(.suggest(value(key: .buffer, payload: .minutes(20))), to: &memory, id: "suggest")
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(30))
        try apply(.acceptSuggestion(hash("suggest")), to: &memory, id: "accept")
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(30))
        try apply(.override(value(key: .buffer, payload: .minutes(10), expires: now.addingTimeInterval(5))), to: &memory, id: "override")
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(10))
        let expiredClock = now.addingTimeInterval(5)
        let later = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: expiredClock))
        #expect(try later.resolve(request(.buffer), now: expiredClock).value == .minutes(30))
    }

    @Test func replayStateIsSharedAcrossCopiesAndIndependentlyRestoredState() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "once")
        var copied = memory
        #expect(throws: TrustedDayPreferenceError.replayedOperation) { try apply(.set(value()), to: &copied, id: "once") }
        let data = try memory.persistenceData()
        let restored = try #require(try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(data, journalURL: journalURL, key: journalKey, clock: now, now: now))
        #expect(throws: TrustedDayPreferenceError.replayedOperation) { try apply(.set(value()), to: &copied, id: "once") }
        #expect(throws: TrustedDayPreferenceError.replayedRestore) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(data, journalURL: journalURL, key: journalKey, clock: now, now: now) }
        try apply(.forget(hash("once")), to: &copied, id: "forget")
        #expect(try memory.resolve(request(.buffer), now: now).kind == .none)
    }

    @Test func independentlyOpenedRegistriesPreserveEveryOperationAndRejectReplay() throws {
        var first = memory()
        var second = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
        try apply(.set(value()), to: &first, id: "first-open")
        try apply(.set(value(key: .airportAllowance, payload: .minutes(30))), to: &second, id: "second-open")
        #expect(try first.resolve(request(.buffer), now: now).value == .minutes(15))
        #expect(try first.resolve(request(.airportAllowance), now: now).value == .minutes(30))
        #expect(throws: TrustedDayPreferenceError.replayedOperation) {
            try apply(.set(value(key: .airportAllowance, payload: .minutes(31))), to: &first, id: "second-open")
        }
    }

    @Test func fixtureClockOwnsCurrencyBoundariesDespiteAllowedCallerSkew() throws {
        var memory = memory()
        try apply(.override(value(expires: now.addingTimeInterval(1))), to: &memory, id: "clock")
        #expect(try memory.resolve(request(.buffer), now: now.addingTimeInterval(-300)).kind == .override)
        #expect(try memory.resolve(request(.buffer), now: now.addingTimeInterval(300)).kind == .override)
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.resolve(request(.buffer), now: now.addingTimeInterval(-301)) }
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.resolve(request(.buffer), now: now.addingTimeInterval(301)) }
    }

    @Test func durableReviewedRecordsReopenAfterAMonthWhileStaleAuthorityFails() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "durable")
        let later = now.addingTimeInterval(31 * 86_400)
        let reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        let durableResolution = try reopened.resolve(request(.buffer), now: later)
        #expect(durableResolution.value == .minutes(15))
        #expect(durableResolution.currentness == .stored)
        #expect(durableResolution.why == "Stored reviewed preference")
        let stale = TrustedDayPreferenceOperation.fixture(.set(value(key: .airportAllowance)), id: "stale", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        var mutable = reopened
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try mutable.apply(stale, now: later) }
        var expiring = self.memory()
        try apply(.override(value(expires: now.addingTimeInterval(1))), to: &expiring, id: "expiring")
        let expired = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        #expect(try expired.resolve(request(.buffer), now: later).kind == .setting)
    }

    @Test func fixtureWriteFailureRollsBackTheWholeOperation() throws {
        var memory = memory()
        let operation = try memory.fixtureOperation(.set(value()), id: "write-failure", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        TrustedDayPreferenceMemory.debugFailNextFixtureWrite(journalURL: journalURL)
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try memory.apply(operation, now: now) }
        let reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
        #expect(try reopened.activeRecordCount() == 0)
        var retry = reopened
        try retry.apply(operation, now: now)
        #expect(try retry.resolve(request(.buffer), now: now).value == .minutes(15))
    }

    @Test func inspectionFailsClosedAfterJournalDeletion() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "inspect")
        try FileManager.default.removeItem(at: journalURL)
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try memory.activeRecordCount() }
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try memory.exportContentMinimized() }
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try memory.inspectableHistory() }
    }

    @Test func concurrentOpenedHandlesCommitOneJournalTransitionEach() async throws {
        let issuer = memory()
        let first = try issuer.fixtureOperation(.set(value()), id: "concurrent-first", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        let second = try issuer.fixtureOperation(.set(value(key: .airportAllowance, payload: .minutes(25))), id: "concurrent-second", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                guard var handle = TrustedDayPreferenceMemory.openFixture(journalURL: self.journalURL, key: self.journalKey, clock: self.now) else { throw TrustedDayPreferenceError.corruptPersistence }
                try handle.apply(first, now: self.now)
            }
            group.addTask {
                guard var handle = TrustedDayPreferenceMemory.openFixture(journalURL: self.journalURL, key: self.journalKey, clock: self.now) else { throw TrustedDayPreferenceError.corruptPersistence }
                try handle.apply(second, now: self.now)
            }
            try await group.waitForAll()
        }
        let memory = memory()
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(15))
        #expect(try memory.resolve(request(.airportAllowance), now: now).value == .minutes(25))
    }

    @Test func recordCapacityRejectsWithoutConsumingTheOverflowOperation() throws {
        var memory = memory()
        try memory.debugSeedFixtureRecordCapacity(value(), now: now)
        #expect(throws: TrustedDayPreferenceError.malformedValue) { try apply(.suggest(value()), to: &memory, id: "capacity-overflow") }
        #expect(try memory.activeRecordCount() == 128)
    }

    @Test func operationReceiptsCheckpointAndExpiredReceiptsCompactWithoutSaturation() throws {
        var memory = memory()
        try memory.debugSeedFixtureOperationReceiptCapacity(scope(), now: now)
        try apply(.reset(scope()), to: &memory, id: "receipt-overflow")
        let later = now.addingTimeInterval(121)
        var reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        let replay = try reopened.fixtureOperation(.reset(scope()), id: "receipt-overflow", issuedAt: later.addingTimeInterval(-1), expiresAt: later.addingTimeInterval(120), authorityKey: journalKey)
        #expect(throws: TrustedDayPreferenceError.replayedOperation) { try reopened.apply(replay, now: later) }
        let fresh = try reopened.fixtureOperation(.reset(scope()), id: "receipt-fresh", issuedAt: later.addingTimeInterval(-1), expiresAt: later.addingTimeInterval(120), authorityKey: journalKey)
        try reopened.apply(fresh, now: later)
        #expect(try reopened.activeRecordCount() == 0)
    }

    @Test func compactedOperationIDCannotBeReissuedWithinTheSameGeneration() async throws {
        var memory = memory()
        let first = try memory.fixtureOperation(.set(value()), id: "retired-id", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(1), authorityKey: journalKey)
        try memory.apply(first, now: now)
        let successor = try memory.fixtureOperation(.set(value(key: .airportAllowance)), id: "current-witness", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(1), authorityKey: journalKey)
        try memory.apply(successor, now: now)
        let later = now.addingTimeInterval(2)
        var reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        let reissued = try reopened.fixtureOperation(.set(value(payload: .minutes(25))), id: "retired-id", issuedAt: later.addingTimeInterval(-1), expiresAt: later.addingTimeInterval(120), authorityKey: journalKey)
        #expect(throws: TrustedDayPreferenceError.replayedOperation) { try reopened.apply(reissued, now: later) }
        let substituted = try #require(TrustedDayPreferenceMemory.debugSignedRetiredLineageSubstitution(journalURL: journalURL, key: journalKey, now: later))
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) {
            try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(substituted, journalURL: journalURL, key: journalKey, clock: later, now: later)
        }
        let results = try await withThrowingTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for _ in 0..<2 {
                group.addTask {
                    var handle = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: self.journalURL, key: self.journalKey, clock: later))
                    do { try handle.apply(reissued, now: later); return true } catch { return false }
                }
            }
            var values = [Bool](); for try await value in group { values.append(value) }; return values
        }
        #expect(results == [false, false])
    }

    @Test func retiredOperationCapacityFailsClosedBeforeAnExpiredReceiptCanBeForgotten() throws {
        var memory = memory()
        let first = try memory.fixtureOperation(.set(value()), id: "terminal-old", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(1), authorityKey: journalKey)
        try memory.apply(first, now: now)
        let successor = try memory.fixtureOperation(.set(value(key: .airportAllowance)), id: "terminal-current", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(1), authorityKey: journalKey)
        try memory.apply(successor, now: now)
        try memory.debugFillRetiredOperationCapacity()
        let later = now.addingTimeInterval(2)
        var reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) {
            _ = try reopened.fixtureOperation(.reset(scope()), id: "terminal-fresh", issuedAt: later.addingTimeInterval(-1), expiresAt: later.addingTimeInterval(120), authorityKey: journalKey)
        }
        let unchanged = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: later))
        #expect(try unchanged.resolve(request(.buffer), now: later).value == .minutes(15))
    }

    @Test func generationCheckpointRejectsStaleCapabilityAndPreservesCurrentState() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "checkpoint-state")
        let stale = try memory.fixtureOperation(.reset(scope(item: "no-match")), id: "checkpoint-stale", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        try memory.debugFixtureCheckpointGeneration()
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.apply(stale, now: now) }
        try apply(.reset(scope(item: "no-match")), to: &memory, id: "checkpoint-fresh")
        let substitutedCheckpoint = try #require(TrustedDayPreferenceMemory.debugSignedGenerationCheckpointSubstitution(journalURL: journalURL, key: journalKey, now: now))
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) {
            try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(substitutedCheckpoint, journalURL: journalURL, key: journalKey, clock: now, now: now)
        }
        let reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
        #expect(try reopened.resolve(request(.buffer), now: now).value == .minutes(15))
    }

    @Test func wrongJournalAndWrongGenerationCapabilitiesFailClosed() throws {
        var memory = memory()
        let wrongInstance = TrustedDayPreferenceOperation.fixture(.set(value()), id: "wrong-instance", journalInstanceID: String(repeating: "a", count: 64), generation: 1, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.apply(wrongInstance, now: now) }
        let wrongGeneration = TrustedDayPreferenceOperation.fixture(.set(value()), id: "wrong-generation", journalInstanceID: String(repeating: "b", count: 64), generation: 99, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.apply(wrongGeneration, now: now) }
    }

    @Test func repeatedGenerationCheckpointsRemainBoundedAcrossRelaunches() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "cycle-state")
        for cycle in 0..<2 {
            let stale = try memory.fixtureOperation(.reset(scope(item: "cycle-miss")), id: "cycle-stale-\(cycle)", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
            try memory.debugFixtureCheckpointGeneration()
            #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.apply(stale, now: now) }
            try apply(.reset(scope(item: "cycle-miss")), to: &memory, id: "cycle-fresh-\(cycle)")
            memory = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
            #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(15))
        }
    }

    @Test func checkpointWriteFailureRollsBackGenerationAndDisk() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "checkpoint-rollback-state")
        let stillValid = try memory.fixtureOperation(.reset(scope(item: "checkpoint-rollback-miss")), id: "checkpoint-rollback-capability", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        TrustedDayPreferenceMemory.debugFailNextFixtureWrite(journalURL: journalURL)
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try memory.debugFixtureCheckpointGeneration() }
        var reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
        #expect(try reopened.resolve(request(.buffer), now: now).value == .minutes(15))
        try reopened.apply(stillValid, now: now)
    }

    @Test func concurrentHandlesCannotPersistTheSameCapabilityTwice() async throws {
        _ = memory()
        let first = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now)); let operation = try first.fixtureOperation(.set(value()), id: "same-capability", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey)
        let results = try await withThrowingTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for _ in 0..<2 { group.addTask { var handle = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: self.journalURL, key: self.journalKey, clock: self.now)); do { try handle.apply(operation, now: self.now); return true } catch { return false } } }
            var values = [Bool](); for try await value in group { values.append(value) }; return values
        }
        #expect(results.filter { $0 }.count == 1)
        let reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now)); #expect(try reopened.activeRecordCount() == 1)
    }

    @Test func sourceFactsRequireTheJournalAuthorityKeyAndProductionHasNoAuthority() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "fallback")
        let forged = TrustedDayPreferenceSourceFact.fixture(key: .buffer, value: .minutes(1), scope: scope(), evidence: evidence(), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(10), authorityKey: Data(repeating: 9, count: 32))
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.resolve(request(.buffer, fact: forged), now: now) }
        var production = TrustedDayPreferenceMemory()
        #expect(throws: TrustedDayPreferenceError.featureUnavailable) { try production.apply(.fixture(.set(value()), id: "production", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(10), authorityKey: journalKey), now: now) }
    }

    @Test func editsCannotBroadenAndResetIncludesEveryScopeAxis() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "record")
        let identity = hash("record")
        try apply(.edit(identity, value(payload: .minutes(25))), to: &memory, id: "edit")
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(25))
        #expect(throws: TrustedDayPreferenceError.editWouldBroadenAuthority) { try apply(.edit(identity, value(scope: scope(item: "other"))), to: &memory, id: "bad") }
        try apply(.set(value(key: .language, payload: .text("en"), scope: scope(item: "other"))), to: &memory, id: "other")
        try apply(.reset(scope()), to: &memory, id: "narrow-reset")
        #expect(try memory.resolve(request(.language, item: "other"), now: now).kind == .setting)
    }

    @Test func repeatedEditsStayBoundedAndRecoverExactlyAfterRelaunch() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "edited-many")
        let identity = hash("edited-many")
        for index in 0..<24 { try apply(.edit(identity, value(payload: .minutes(16 + index))), to: &memory, id: "edit-many-\(index)") }
        let reopened = try #require(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now))
        #expect(try reopened.resolve(request(.buffer), now: now).value == .minutes(39))
    }

    @Test func invalidationAndExportFailClosedAndLeakNoRawIdentifiers() throws {
        var memory = memory(); try apply(.set(value(key: .language, payload: .text("en-US"))), to: &memory, id: "secret")
        let exported = String(describing: try memory.exportContentMinimized())
        #expect(!exported.contains("local")); #expect(!exported.contains("calendar")); #expect(!exported.contains("secret"))
        try apply(.invalidate(.evidenceChanged(scope: scope(), prior: evidence(), current: evidence(revision: "r2"))), to: &memory, id: "evidence-change")
        #expect(try memory.activeRecordCount() == 0)
        try apply(.set(value()), to: &memory, id: "again")
        try apply(.invalidate(.timeZoneChanged(accountID: "local", timeZoneID: "America/Chicago")), to: &memory, id: "zone-change")
        #expect(try memory.activeRecordCount() == 0)
    }

    @Test func exportCarriesTypedPortableValuesButNotRawScopeIdentifiers() throws {
        var memory = memory()
        try apply(.set(value(key: .airportAllowance, payload: .minutes(95))), to: &memory, id: "airport")
        let export = try #require(memory.exportContentMinimized().first)
        #expect(export.value == .minutes(95))
        #expect(export.safeScope.hasSource && export.safeScope.hasItem)
        #expect(!String(describing: export).contains("calendar"))
        #expect(!String(describing: export).contains("flight"))
    }

    @Test func snapshotRoundTripsAndTamperingIsRejected() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "persist")
        let persistence = try memory.persistenceData()
        let restored = try #require(try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(persistence, journalURL: journalURL, key: journalKey, clock: now, now: now))
        #expect(try restored.resolve(request(.buffer), now: now).value == .minutes(15))
        #expect(throws: TrustedDayPreferenceError.replayedRestore) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(persistence, journalURL: journalURL, key: journalKey, clock: now, now: now) }
        var corrupt = persistence; corrupt.append(0)
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(corrupt, journalURL: journalURL, key: journalKey, clock: now, now: now) }
    }

    @Test func sealedJournalFailsClosedWhenDeletedReplacedOrOpenedWithWrongKey() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "journal")
        let persistence = try memory.persistenceData()
        try FileManager.default.removeItem(at: journalURL)
        #expect(try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(persistence, journalURL: journalURL, key: journalKey, clock: now, now: now) == nil)
        try Data("{\"operations\":[],\"restores\":[],\"seal\":\"\"}".utf8).write(to: journalURL)
        #expect(TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now) == nil)
        try FileManager.default.removeItem(at: journalURL)
        let replacement = FileManager.default.temporaryDirectory.appendingPathComponent("minder-td60-replacement-\(UUID().uuidString).journal")
        var replacementMemory = TrustedDayPreferenceMemory.createFixture(journalURL: replacement, key: journalKey, clock: now)!
        try apply(.set(value()), to: &replacementMemory, id: "replacement")
        let replacementData = try replacementMemory.persistenceData()
        #expect(try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(replacementData, journalURL: replacement, key: Data(repeating: 8, count: 32), clock: now, now: now) == nil)
    }

    @Test func canonicalLanguageAllowsScriptAndRejectsFreeText() throws {
        var memory = memory()
        try apply(.set(value(key: .language, payload: .text("zh-Hant-TW"))), to: &memory, id: "script")
        #expect(try memory.resolve(request(.language), now: now).value == .text("zh-Hant-TW"))
        #expect(throws: TrustedDayPreferenceError.malformedValue) { try apply(.set(value(key: .language, payload: .text("private phrase"))), to: &memory, id: "free-text") }
    }

    @Test func hmacSignedMalformedPersistenceIsRejectedAfterDecode() throws {
        _ = memory()
        let malformed = try #require(TrustedDayPreferenceMemory.debugSignedMalformedPersistence(journalURL: journalURL, key: journalKey, now: now))
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(malformed, journalURL: journalURL, key: journalKey, clock: now, now: now) }
    }

    @Test func signedReceiptCannotBeReusedForASubstitutedCurrentRecord() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "receipt-substitution")
        let substituted = try #require(TrustedDayPreferenceMemory.debugSignedCurrentStateSubstitution(journalURL: journalURL, key: journalKey, now: now))
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) {
            try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(substituted, journalURL: journalURL, key: journalKey, clock: now, now: now)
        }
    }

    @Test func staleSignedSnapshotAndSameKeyOtherJournalAreRejected() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "first")
        let stale = try memory.persistenceData()
        try apply(.set(value(key: .airportAllowance, payload: .minutes(30))), to: &memory, id: "later")
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(stale, journalURL: journalURL, key: journalKey, clock: now, now: now) }
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("minder-td60-other-\(UUID().uuidString).journal")
        _ = TrustedDayPreferenceMemory.createFixture(journalURL: other, key: journalKey, clock: now)
        let current = try memory.persistenceData()
        #expect(throws: TrustedDayPreferenceError.corruptPersistence) { try TrustedDayPreferenceMemory.fixtureVerifyExactSnapshot(current, journalURL: other, key: journalKey, clock: now, now: now) }
    }

    @Test func invalidSourceFactBoundsFallClosedAndAcceptedSlotsAreUnique() throws {
        var memory = memory(); try apply(.override(value(key: .buffer, payload: .minutes(11), expires: now.addingTimeInterval(20))), to: &memory, id: "fallback")
        let invalidMinutes = fact(.minutes(-1))
        #expect(throws: TrustedDayPreferenceError.malformedValue) { try memory.resolve(request(.buffer, fact: invalidMinutes), now: now) }
        try apply(.suggest(value(key: .buffer, payload: .minutes(20))), to: &memory, id: "s1")
        try apply(.suggest(value(key: .buffer, payload: .minutes(25))), to: &memory, id: "s2")
        try apply(.acceptSuggestion(hash("s1")), to: &memory, id: "a1")
        #expect(throws: TrustedDayPreferenceError.invalidTransition) { try apply(.acceptSuggestion(hash("s2")), to: &memory, id: "a2") }
    }

    @Test func inspectableHistoryContainsSafeTypedEffects() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "history")
        #expect(try memory.inspectableHistory().map(\.effect).contains(.set))
        try apply(.forget(hash("history")), to: &memory, id: "forget-history")
        let effects = try memory.inspectableHistory().map(\.effect)
        #expect(effects.contains(.forgotten))
        #expect(!String(describing: try memory.inspectableHistory()).contains("history"))
    }

    @Test func replacingASettingKeepsAKeyedSafeAuditReceipt() throws {
        var memory = memory()
        try apply(.set(value(payload: .minutes(15))), to: &memory, id: "old")
        try apply(.set(value(payload: .minutes(20))), to: &memory, id: "new")
        #expect(try memory.resolve(request(.buffer), now: now).value == .minutes(20))
        #expect(try memory.inspectableHistory().map(\.effect).contains(.replaced))
    }

    @Test func languageVariantsExtensionsAndPrivateUseStayBounded() throws {
        var memory = memory()
        try apply(.set(value(key: .language, payload: .text("sl-rozaj-biske"))), to: &memory, id: "variant")
        try apply(.set(value(key: .language, payload: .text("en-US-u-ca-gregory"))), to: &memory, id: "extension")
        try apply(.set(value(key: .language, payload: .text("x-private"))), to: &memory, id: "private")
        #expect(throws: TrustedDayPreferenceError.malformedValue) { try apply(.set(value(key: .language, payload: .text("en-a-foo-a-bar"))), to: &memory, id: "duplicate-extension") }
    }

    @Test func scopedInvalidationLeavesUnrelatedEvidenceAndScopesIntact() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "one")
        try apply(.set(value(key: .buffer, scope: scope(item: "hotel"))), to: &memory, id: "two")
        try apply(.invalidate(.evidenceChanged(scope: scope(), prior: evidence(), current: evidence(revision: "r2"))), to: &memory, id: "only-flight")
        #expect(try memory.resolve(request(.buffer), now: now).kind == .none)
        #expect(try memory.resolve(request(.buffer, item: "hotel"), now: now).kind == .setting)
    }

    @Test func evidenceInvalidationContainsNarrowerItemsOnlyWhenPriorEvidenceMatches() throws {
        var memory = memory()
        try apply(.set(value(scope: scope(item: "hotel"))), to: &memory, id: "hotel-evidence")
        try apply(.invalidate(.evidenceChanged(scope: scope(item: nil), prior: evidence(), current: evidence(revision: "r2"))), to: &memory, id: "broader-evidence")
        #expect(try memory.resolve(request(.buffer, item: "hotel"), now: now).kind == .none)
    }

    @Test func sourceFactCannotCrossKeysAndOperationCannotSubstituteFields() throws {
        var memory = memory(); try apply(.set(value()), to: &memory, id: "baseline")
        let crossKey = TrustedDayPreferenceSourceFact.fixture(key: .airportAllowance, value: .minutes(5), scope: scope(), evidence: evidence(), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(5), authorityKey: journalKey)
        #expect(try memory.resolve(request(.buffer, fact: crossKey), now: now).kind == .setting)
        try apply(.set(value(key: .language, payload: .text("en"))), to: &memory, id: "sealed")
        #expect(throws: TrustedDayPreferenceError.replayedOperation) { try apply(.set(value(key: .language, payload: .text("fr"))), to: &memory, id: "sealed") }
    }

    @Test func failedStagingLeavesNoConsumptionOrStateResidue() throws {
        var memory = memory()
        #expect(throws: TrustedDayPreferenceError.invalidTransition) { try apply(.acceptSuggestion(hash("missing")), to: &memory, id: "retry") }
        try apply(.set(value()), to: &memory, id: "retry")
        #expect(try memory.resolve(request(.buffer), now: now).kind == .setting)
    }

    @Test func accountAndTimezoneInvalidationApplyAcrossNarrowerScopes() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "flight")
        try apply(.set(value(key: .buffer, scope: scope(item: "hotel"))), to: &memory, id: "hotel")
        try apply(.invalidate(.accountChanged(accountID: "local")), to: &memory, id: "account")
        #expect(try memory.activeRecordCount() == 0)
        try apply(.set(value()), to: &memory, id: "zone-flight")
        try apply(.set(value(key: .buffer, scope: scope(item: "hotel"))), to: &memory, id: "zone-hotel")
        try apply(.invalidate(.timeZoneChanged(accountID: "local", timeZoneID: "America/Chicago")), to: &memory, id: "zone")
        #expect(try memory.activeRecordCount() == 0)
    }

    @Test func timezoneInvalidationCannotCrossAccounts() throws {
        var memory = memory()
        try apply(.set(value()), to: &memory, id: "local-zone")
        let otherScope = TrustedDayPreferenceScope(accountID: "other", sourceID: "calendar", viewID: "day", itemID: "other-flight", tripID: "trip", date: now, timeZoneID: "America/Chicago")
        let otherEvidence = TrustedDayPreferenceEvidence(accountID: "other", sourceID: "calendar", timeZoneID: "America/Chicago", sourceRevision: "r1", observedAt: now.addingTimeInterval(-1), route: "calendar", snapshotDigest: String(repeating: "b", count: 64))
        let otherValue = TrustedDayPreferenceValue(key: .airportAllowance, value: .minutes(30), scope: otherScope, evidence: otherEvidence, expiresAt: nil)
        try apply(.set(otherValue), to: &memory, id: "other-zone")
        try apply(.invalidate(.timeZoneChanged(accountID: "local", timeZoneID: "America/Chicago")), to: &memory, id: "local-only-zone")
        #expect(try memory.resolve(request(.buffer), now: now).kind == .none)
        let otherRequest = TrustedDayPreferenceRequest(key: .airportAllowance, accountID: "other", sourceID: "calendar", viewID: "day", itemID: "other-flight", tripID: "trip", date: now, timeZoneID: "America/Chicago", sourceFact: nil)
        #expect(try memory.resolve(otherRequest, now: now).value == .minutes(30))
    }

    @Test func expiredAuthorityAndDelimiterCollisionFailSafely() throws {
        var memory = memory()
        let expired = TrustedDayPreferenceOperation.fixture(.set(value()), id: "expired", issuedAt: now.addingTimeInterval(-2), expiresAt: now, authorityKey: journalKey)
        #expect(throws: TrustedDayPreferenceError.malformedAuthority) { try memory.apply(expired, now: now) }
        try apply(.set(value()), to: &memory, id: "a|bc")
        try apply(.set(value(key: .language)), to: &memory, id: "a|b|c")
        #expect(try memory.activeRecordCount() == 2)
    }

    private func resolve(_ payload: TrustedDayPreferencePayload, _ key: TrustedDayPreferenceKey) throws -> TrustedDayPreferencePayload? { var memory = memory(); try apply(.set(value(key: key, payload: payload)), to: &memory, id: "payload-\(key.rawValue)"); return try memory.resolve(request(key), now: now).value }
    private func memory() -> TrustedDayPreferenceMemory { TrustedDayPreferenceMemory.openFixture(journalURL: journalURL, key: journalKey, clock: now) ?? TrustedDayPreferenceMemory.createFixture(journalURL: journalURL, key: journalKey, clock: now)! }
    private func apply(_ action: TrustedDayPreferenceOperation.Action, to memory: inout TrustedDayPreferenceMemory, id: String, review: String = "review") throws { let operation = try memory.fixtureOperation(action, id: id, reviewID: review, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120), authorityKey: journalKey); try memory.apply(operation, now: now) }
    private func evidence(revision: String = "r1") -> TrustedDayPreferenceEvidence { .init(accountID: "local", sourceID: "calendar", timeZoneID: "America/Chicago", sourceRevision: revision, observedAt: now.addingTimeInterval(-1), route: "calendar", snapshotDigest: String(repeating: "a", count: 64)) }
    private func scope(source: String? = "calendar", item: String? = "flight") -> TrustedDayPreferenceScope { .init(accountID: "local", sourceID: source, viewID: "day", itemID: item, tripID: "trip", date: now, timeZoneID: "America/Chicago") }
    private func value(key: TrustedDayPreferenceKey = .buffer, payload: TrustedDayPreferencePayload? = nil, scope: TrustedDayPreferenceScope? = nil, expires: Date? = nil) -> TrustedDayPreferenceValue { .init(key: key, value: payload ?? defaultPayload(for: key), scope: scope ?? self.scope(), evidence: evidence(), expiresAt: expires) }
    private func request(_ key: TrustedDayPreferenceKey, item: String? = "flight", fact: TrustedDayPreferenceSourceFact? = nil) -> TrustedDayPreferenceRequest { .init(key: key, accountID: "local", sourceID: "calendar", viewID: "day", itemID: item, tripID: "trip", date: now, timeZoneID: "America/Chicago", sourceFact: fact) }
    private func fact(_ payload: TrustedDayPreferencePayload, issued: Date? = nil, expires: Date? = nil) -> TrustedDayPreferenceSourceFact { .fixture(key: .buffer, value: payload, scope: scope(), evidence: evidence(), issuedAt: issued ?? now.addingTimeInterval(-1), expiresAt: expires ?? now.addingTimeInterval(10), authorityKey: journalKey) }
    private func hash(_ text: String) -> String { SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined() }
    private func defaultPayload(for key: TrustedDayPreferenceKey) -> TrustedDayPreferencePayload { switch key { case .workingHours, .boundary, .routineWindow: .window(.init(start: now, duration: 60)); case .buffer, .defaultDuration, .routeAllowance, .airportAllowance: .minutes(15); case .transportMode: .transportMode(.transit); case .mobilityAccessibility: .mobility(.none); case .vehicleConstraint: .vehicle(.none); case .parkingAssumption: .parking(.none); case .terminalTransferAssumption: .terminalTransfer(.none); case .timeZone: .timeZone("America/Chicago"); case .language: .text("en"); case .noticeChoice, .planningInput: .enabled(true) } }
}

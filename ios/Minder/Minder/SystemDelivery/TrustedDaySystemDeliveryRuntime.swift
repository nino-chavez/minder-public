import Foundation
import CryptoKit
import Security
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Runtime policy is local-only and deliberately contains no source facts.
struct TrustedDaySystemDeliveryOptIn: Equatable, Sendable {
    let enabledKinds: Set<TrustedDaySystemDeliveryKind>
    let quietHours: TrustedDaySystemDeliveryQuietHours?
    func allows(_ kind: TrustedDaySystemDeliveryKind, at now: Date) -> TrustedDaySystemDeliveryFailure? {
        guard enabledKinds.contains(kind) else { return .optOut }
        if let quietHours { guard let value = quietHours.contains(now) else { return .privacyUnsafe }; if value { return .quietHours } }
        return nil
    }
}

enum TrustedDaySystemDeliveryPermission: Equatable, Sendable { case unavailable, denied, authorized }

/// Opaque authority supplied only by a future trusted-projection mount. Its
/// initializer is file-private so a notification caller cannot invent it.
struct TrustedDaySystemDeliveryMountedAuthority: Sendable {
    fileprivate let authority: TrustedDaySystemDeliveryAuthority
    fileprivate init(_ authority: TrustedDaySystemDeliveryAuthority) { self.authority = authority }
}

/// The projection adapter is the only production issuer. Keeping this issuer
/// file-private prevents a screen, notification callback, or source adapter
/// from inventing currentness or candidate lineage.
private enum TrustedDaySystemDeliveryMountedAuthorityIssuer {
    static func issue(_ authority: TrustedDaySystemDeliveryAuthority) -> TrustedDaySystemDeliveryMountedAuthority {
        .init(authority)
    }
}

@MainActor
enum TrustedDaySystemDeliveryCurrentProjectionBridge {
    private static var current: (candidate: TrustedDaySystemDeliveryCandidate, mounted: TrustedDaySystemDeliveryMountedAuthority)?

    /// Called only by the Trusted Today snapshot owner after its source and
    /// freshness checks. Exactly one visible current readiness plan is required
    /// so a delivery choice can never be made by sort order alone.
    static func install(_ result: TrustedTodayProjector.Result, now: Date) {
        guard result.projection.contractVersion == .current,
              result.projection.viewCompleteness == .current,
              result.projection.safetyCoverage == .complete,
              let validThrough = result.projection.expiresAt,
              validThrough > now,
              result.readinessPlans.count == 1,
              let plan = result.readinessPlans.first,
              plan.generatedAt <= now,
              plan.leaveBy > now,
              plan.target.hasCurrentSourceEvidence(at: now),
              !plan.target.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !plan.target.sourceEvidenceIDs.isEmpty,
              Set(plan.target.sourceEvidenceIDs).isSubset(of: Set(result.projection.visibleEvidenceIDs)),
              result.projection.sourceStatuses.allSatisfy({ $0.permissionState == .authorized && $0.refreshState == .current && $0.completeness == .complete && $0.issueReason == nil }) else {
            current = nil
            TrustedDaySystemDeliveryProductionController.refresh(now: now)
            return
        }
        let target = plan.target.exactTarget
        let signature = plan.target.evidenceSignature
        let route = TrustedDaySystemDeliveryRoute.leavePlan(.init(id: .init(rawValue: result.projection.id), exactTarget: target), evidenceSignature: signature)
        let candidate = TrustedDaySystemDeliveryCandidate(
            id: result.projection.id,
            kind: .leaveTimeReady,
            exactTarget: target,
            evidenceSignature: signature,
            generatedAt: max(result.projection.generatedAt, plan.generatedAt),
            expiresAt: min(validThrough, plan.target.sourceEvidenceFreshThrough, plan.leaveBy),
            route: route
        )
        guard candidate.expiresAt > now else { current = nil; TrustedDaySystemDeliveryProductionController.refresh(now: now); return }
        let authority = TrustedDaySystemDeliveryAuthority(exactTarget: target, evidenceSignature: signature, sourceIsCurrent: true, reviewRoute: route, recoveryRoute: route, validThrough: candidate.expiresAt)
        current = (candidate, TrustedDaySystemDeliveryMountedAuthorityIssuer.issue(authority))
        TrustedDaySystemDeliveryProductionController.refresh(now: now)
    }

    static func resolve(at now: Date) -> (candidate: TrustedDaySystemDeliveryCandidate, mounted: TrustedDaySystemDeliveryMountedAuthority)? {
        guard let current, current.candidate.generatedAt <= now, current.candidate.expiresAt > now else { return nil }
        return current
    }
}

#if DEBUG
enum TrustedDaySystemDeliveryFixtureMountedAuthorityIssuer {
    static func issue(_ authority: TrustedDaySystemDeliveryAuthority) -> TrustedDaySystemDeliveryMountedAuthority {
        .init(authority)
    }
}
#endif

struct TrustedDaySystemDeliveryScheduleReceipt: Equatable, Sendable {
    let identifier: String; let candidateID: UUID; let logicalKey: String; let evidenceSignature: String; let expiresAt: Date; let scheduledAt: Date
}

protocol TrustedDaySystemDeliveryTransport: Sendable {
    func permission() async -> TrustedDaySystemDeliveryPermission
    func schedule(identifier: String, title: String, body: String, userInfo: [String: String], at: Date) async throws
    func cancel(identifier: String) async
}

/// Production transport does not expose source content: title/body are fixed
/// copy and userInfo carries opaque route/evidence identifiers only.
#if canImport(UserNotifications)
private final class UserNotificationTrustedDaySystemDeliveryTransport: @unchecked Sendable, TrustedDaySystemDeliveryTransport {
    func permission() async -> TrustedDaySystemDeliveryPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .authorized
        case .denied: return .denied
        default: return .unavailable
        }
    }
    func schedule(identifier: String, title: String, body: String, userInfo: [String: String], at: Date) async throws {
        let content = UNMutableNotificationContent(); content.title = title; content.body = body; content.userInfo = userInfo
        let seconds = max(1, at.timeIntervalSinceNow)
        try await UNUserNotificationCenter.current().add(.init(identifier: identifier, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
    }
    func cancel(identifier: String) async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier]) }
}
#endif

@MainActor
enum TrustedDaySystemDeliveryProductionController {
    private static let optInKey = "minder.trusted-day.system-delivery.opt-in.v1"
    private static let permissionRequestKey = "minder.trusted-day.system-delivery.permission-requested.v1"
    private static let quietHoursEnabledKey = "minder.trusted-day.system-delivery.quiet-hours-enabled.v1"
    private static let mutedKeysKey = "minder.trusted-day.system-delivery.muted-keys.v1"
    private static var expiryTask: Task<Void, Never>?
    private static let coordinator: TrustedDaySystemDeliveryCoordinator? = {
        guard let journal = TrustedDaySystemDeliveryLifecycleStore.production() else { return nil }
        #if canImport(UserNotifications)
        return TrustedDaySystemDeliveryCoordinator(transport: UserNotificationTrustedDaySystemDeliveryTransport(), journal: journal)
        #else
        return nil
        #endif
    }()

    static func state() async -> TrustedDaySystemDeliverySettingsState {
        guard TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) != nil else { return .unavailable }
        let permission = await platformPermission()
        guard permission != .authorized else { return UserDefaults.standard.bool(forKey: optInKey) ? .on : .off(.authorized) }
        return .off(permission)
    }

    static func requestAuthorizationFromExplicitSettingsTap() async -> TrustedDaySystemDeliverySettingsState {
        guard TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) != nil else { return .unavailable }
        #if canImport(UserNotifications)
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
        UserDefaults.standard.set(true, forKey: permissionRequestKey)
        #endif
        return await state()
    }

    static func setOptedIn(_ value: Bool) async -> Bool {
        guard TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) != nil else { return false }
        guard await platformPermission() == .authorized else { return false }
        UserDefaults.standard.set(value, forKey: optInKey)
        refresh(now: .now)
        return true
    }

    static func quietHoursEnabled() -> Bool { UserDefaults.standard.object(forKey: quietHoursEnabledKey) as? Bool ?? true }
    @discardableResult static func setQuietHoursEnabled(_ value: Bool) -> Bool {
        guard TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) != nil else { return false }
        UserDefaults.standard.set(value, forKey: quietHoursEnabledKey); refresh(now: .now); return true
    }
    static func isCurrentCandidateMuted() -> Bool {
        guard let current = TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) else { return false }
        return mutedKeys().contains(logicalKey(current.candidate))
    }
    @discardableResult static func setCurrentCandidateMuted(_ value: Bool) -> Bool {
        guard let current = TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: .now) else { return false }
        var values = mutedKeys(); let key = logicalKey(current.candidate)
        if value { values.insert(key) } else { values.remove(key) }
        UserDefaults.standard.set(Array(values), forKey: mutedKeysKey)
        refresh(now: .now); return true
    }

    static func permissionWasExplicitlyRequested() -> Bool { UserDefaults.standard.bool(forKey: permissionRequestKey) }

    static func refresh(now: Date) {
        expiryTask?.cancel(); expiryTask = nil
        let resolved = TrustedDaySystemDeliveryCurrentProjectionBridge.resolve(at: now)
        if let resolved, UserDefaults.standard.bool(forKey: optInKey), !mutedKeys().contains(logicalKey(resolved.candidate)) {
            let deadline = resolved.candidate.expiresAt
            expiryTask = Task { [deadline] in
                let delay = max(0, deadline.timeIntervalSinceNow)
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                await MainActor.run { refresh(now: deadline) }
            }
        }
        guard let coordinator else { return }
        let optIn = UserDefaults.standard.bool(forKey: optInKey)
            ? TrustedDaySystemDeliveryOptIn(enabledKinds: [.leaveTimeReady], quietHours: quietHoursEnabled() ? .init(startMinute: 22 * 60, endMinute: 7 * 60, timeZoneIdentifier: TimeZone.current.identifier) : nil)
            : nil
        Task {
            await coordinator.reconcile(current: resolved, optIn: optIn, mutedKeys: mutedKeys(), now: now)
        }
    }

    static func recordPlatformEvent(_ kind: TrustedDaySystemDeliveryReceiptKind, identifier: String, now: Date) {
        _ = coordinator?.recordPlatformEvent(kind, identifier: identifier, now: now)
    }

    static func reconcileOnLaunch(now: Date) {
        refresh(now: now)
    }

    private static func platformPermission() async -> TrustedDaySystemDeliveryPermission {
        #if canImport(UserNotifications)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .authorized
        case .denied: return .denied
        default: return .unavailable
        }
        #else
        return .unavailable
        #endif
    }
    private static func mutedKeys() -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: mutedKeysKey) ?? []) }
    private static func logicalKey(_ candidate: TrustedDaySystemDeliveryCandidate) -> String { "\(candidate.kind.rawValue)|\(candidate.exactTarget.kind.rawValue)|\(candidate.exactTarget.opaqueID)" }
}

/// A coordinator cannot exist in production until the central projection mount
/// creates `MountedAuthority`; its policy and receipt store are local-only.
@MainActor final class TrustedDaySystemDeliveryCoordinator {
    private let transport: any TrustedDaySystemDeliveryTransport
    private let journal: TrustedDaySystemDeliveryLifecycleStore
    private var receipts: [String: TrustedDaySystemDeliveryScheduleReceipt] = [:]
    private var muted = Set<String>()
    init(transport: any TrustedDaySystemDeliveryTransport, journal: TrustedDaySystemDeliveryLifecycleStore) {
        self.transport = transport
        self.journal = journal
        self.receipts = journal.activeReceipts()
    }

    func schedule(_ candidate: TrustedDaySystemDeliveryCandidate, mounted: TrustedDaySystemDeliveryMountedAuthority?, optIn: TrustedDaySystemDeliveryOptIn?, now: Date) async -> Result<TrustedDaySystemDeliveryScheduleReceipt, TrustedDaySystemDeliveryFailure> {
        guard let mounted, let optIn else { return .failure(.featureDisabled) }
        if let policyFailure = optIn.allows(candidate.kind, at: now) { return .failure(policyFailure) }
        guard candidate.generatedAt <= now, candidate.expiresAt > now, candidate.expiresAt <= mounted.authority.validThrough, mounted.authority.sourceIsCurrent, mounted.authority.exactTarget == candidate.exactTarget, mounted.authority.evidenceSignature == candidate.evidenceSignature, candidate.route.exactTarget == candidate.exactTarget, candidate.route.signature == candidate.evidenceSignature, candidate.route.isUsable else { return .failure(.staleEvidence) }
        let key = logicalKey(candidate); guard !muted.contains(key) else { return .failure(.muted) }
        if let existing = receipts.values.first(where: { $0.logicalKey == key }) { return existing.evidenceSignature == candidate.evidenceSignature ? .failure(.duplicate) : .failure(.collision) }
        guard await transport.permission() == .authorized else { return .failure(.optOut) }
        let identifier = UUID().uuidString.lowercased()
        let copy = fixedCopy(candidate.kind); let receipt = TrustedDaySystemDeliveryScheduleReceipt(identifier: identifier, candidateID: candidate.id, logicalKey: key, evidenceSignature: candidate.evidenceSignature, expiresAt: candidate.expiresAt, scheduledAt: now)
        guard journal.record(identifier: identifier, candidateID: candidate.id, logicalKey: key, evidenceSignature: candidate.evidenceSignature, expiresAt: candidate.expiresAt, kind: .scheduled, at: now) == nil else { return .failure(.privacyUnsafe) }
        do {
            try await transport.schedule(identifier: identifier, title: copy.0, body: copy.1, userInfo: ["route": candidate.route.exactTarget.opaqueID, "evidence": candidate.evidenceSignature], at: now)
            receipts[identifier] = receipt
            return .success(receipt)
        } catch {
            _ = journal.record(identifier: identifier, candidateID: candidate.id, logicalKey: key, evidenceSignature: candidate.evidenceSignature, expiresAt: candidate.expiresAt, kind: .failed, at: now)
            return .failure(.unroutable)
        }
    }
    func mute(_ candidate: TrustedDaySystemDeliveryCandidate, now: Date) async {
        let key = logicalKey(candidate)
        guard let receipt = receipts.values.first(where: { $0.logicalKey == key }) else { muted.insert(key); return }
        guard journal.record(identifier: receipt.identifier, candidateID: receipt.candidateID, logicalKey: key, evidenceSignature: receipt.evidenceSignature, expiresAt: receipt.expiresAt, kind: .cancelled, at: now) == nil else { return }
        muted.insert(key); receipts[receipt.identifier] = nil; await transport.cancel(identifier: receipt.identifier)
    }
    func restore(_ candidate: TrustedDaySystemDeliveryCandidate) { muted.remove(logicalKey(candidate)) }
    func cancelIfChanged(_ candidate: TrustedDaySystemDeliveryCandidate, mounted: TrustedDaySystemDeliveryMountedAuthority?, now: Date) async {
        guard let mounted,
              candidate.generatedAt <= now, candidate.expiresAt > now,
              candidate.expiresAt <= mounted.authority.validThrough,
              mounted.authority.sourceIsCurrent,
              mounted.authority.exactTarget == candidate.exactTarget,
              mounted.authority.evidenceSignature == candidate.evidenceSignature,
              candidate.route.exactTarget == candidate.exactTarget,
              candidate.route.signature == candidate.evidenceSignature,
              candidate.route.isUsable,
              let receipt = receipts.values.first(where: { $0.candidateID == candidate.id }),
              receipt.expiresAt > now,
              receipt.logicalKey != logicalKey(candidate) || receipt.evidenceSignature != candidate.evidenceSignature,
              journal.record(identifier: receipt.identifier, candidateID: receipt.candidateID, logicalKey: receipt.logicalKey, evidenceSignature: receipt.evidenceSignature, expiresAt: receipt.expiresAt, kind: .cancelled, at: now) == nil else { return }
        receipts[receipt.identifier] = nil
        await transport.cancel(identifier: receipt.identifier)
    }

    /// Platform callbacks carry only the opaque notification identifier. The
    /// journal looks up its exact scheduled receipt and rejects illegal state
    /// changes instead of accepting caller-supplied evidence or source text.
    func recordPlatformEvent(_ kind: TrustedDaySystemDeliveryReceiptKind, identifier: String, now: Date) -> TrustedDaySystemDeliveryFailure? {
        guard [.delivered, .opened, .dismissed].contains(kind), let receipt = receipts[identifier] else { return .missingFixtureClaim }
        let failure = journal.record(identifier: identifier, candidateID: receipt.candidateID, logicalKey: receipt.logicalKey, evidenceSignature: receipt.evidenceSignature, expiresAt: receipt.expiresAt, kind: kind, at: now)
        if failure == nil, [.opened, .dismissed].contains(kind) { receipts[identifier] = nil }
        return failure
    }

    func reconcileExpiry(now: Date) async {
        for (identifier, receipt) in receipts where receipt.expiresAt <= now {
            guard journal.record(identifier: identifier, candidateID: receipt.candidateID, logicalKey: receipt.logicalKey, evidenceSignature: receipt.evidenceSignature, expiresAt: receipt.expiresAt, kind: .expired, at: now) == nil else { continue }
            receipts[identifier] = nil
            await transport.cancel(identifier: identifier)
        }
    }

    /// Reconciliation owns all app-created identifiers. A missing, changed,
    /// muted, expired, or opted-out candidate cancels its exact pending receipt;
    /// only a current authorized candidate proceeds to the existing scheduler.
    func reconcile(
        current: (candidate: TrustedDaySystemDeliveryCandidate, mounted: TrustedDaySystemDeliveryMountedAuthority)?,
        optIn: TrustedDaySystemDeliveryOptIn?,
        mutedKeys: Set<String>,
        now: Date
    ) async {
        muted = mutedKeys
        for (identifier, receipt) in Array(receipts) {
            let matches = current.map { value in
                receipt.logicalKey == logicalKey(value.candidate)
                    && receipt.evidenceSignature == value.candidate.evidenceSignature
                    && receipt.expiresAt == value.candidate.expiresAt
            } ?? false
            let policyAllows = current.flatMap { optIn?.allows($0.candidate.kind, at: now) } == nil
            let isMutedNow = current.map { muted.contains(logicalKey($0.candidate)) } ?? false
            // Retention is rechecked against the latest local policy. A later
            // mute or quiet-hours change is therefore journalled as a cancel.
            guard !matches || optIn == nil || receipt.expiresAt <= now || isMutedNow || !policyAllows else { continue }
            guard journal.record(identifier: identifier, candidateID: receipt.candidateID, logicalKey: receipt.logicalKey, evidenceSignature: receipt.evidenceSignature, expiresAt: receipt.expiresAt, kind: receipt.expiresAt <= now ? .expired : .cancelled, at: now) == nil else { continue }
            receipts[identifier] = nil
            await transport.cancel(identifier: identifier)
        }
        guard let current, let optIn, !muted.contains(logicalKey(current.candidate)) else { return }
        _ = await schedule(current.candidate, mounted: current.mounted, optIn: optIn, now: now)
    }
    private func logicalKey(_ value: TrustedDaySystemDeliveryCandidate) -> String { "\(value.kind.rawValue)|\(value.exactTarget.kind.rawValue)|\(value.exactTarget.opaqueID)" }
    private func fixedCopy(_ kind: TrustedDaySystemDeliveryKind) -> (String, String) { switch kind { case .destination: ("Check a destination", "Review the current details before acting."); case .sourceConflict: ("Sources need attention", "Review the current details before acting."); case .scheduleTravelConflict: ("Your schedule needs attention", "Review the current details before acting."); case .preparation: ("Preparation needs attention", "Review the current details before acting."); case .leaveTimeReady: ("Check your leave time", "Review the current details before acting.") } }
}

/// Persisted lifecycle facts contain only an opaque notification identifier,
/// logical key and evidence signature. A future Keychain-backed mount supplies
/// the key; this file deliberately exposes no production creator.
private struct TrustedDaySystemDeliveryJournalEntry: Codable {
    let identifier: String; let candidateID: UUID; let logicalKey: String; let evidenceSignature: String
    let expiresAt: Date; let kind: String; let recordedAt: Date
}
private struct TrustedDaySystemDeliveryJournalEnvelope: Codable { let schema: Int; let payload: Data; let tag: Data }

final class TrustedDaySystemDeliveryLifecycleStore {
    private static let schema = 2; private static let lock = NSLock()
    private let url: URL; private let key: SymmetricKey
    #if DEBUG
    private var failNextWrite = false
    #endif
    private init(url: URL, key: Data) { self.url = url; self.key = .init(data: key) }
    static func unavailable() -> TrustedDaySystemDeliveryLifecycleStore? { nil }
    static func production() -> TrustedDaySystemDeliveryLifecycleStore? {
        guard let key = TrustedDaySystemDeliveryJournalKey.load(),
              let directory = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Minder", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("trusted-day-system-delivery.v1")
        if !FileManager.default.fileExists(atPath: url.path) {
            let value = Self(url: url, key: key)
            return value.write([]) ? value : nil
        }
        return Self(url: url, key: key).read() == nil ? nil : Self(url: url, key: key)
    }
    #if DEBUG
    static func createFixture(url: URL, key: Data) -> TrustedDaySystemDeliveryLifecycleStore? { guard key.count == 32, !FileManager.default.fileExists(atPath: url.path) else { return nil }; let value = Self(url: url, key: key); return value.write([]) ? value : nil }
    static func openFixture(url: URL, key: Data) -> TrustedDaySystemDeliveryLifecycleStore? { let value = Self(url: url, key: key); return value.read() == nil ? nil : value }
    #endif
    func record(identifier: String, candidateID: UUID, logicalKey: String, evidenceSignature: String, expiresAt: Date, kind: TrustedDaySystemDeliveryReceiptKind, at now: Date) -> TrustedDaySystemDeliveryFailure? {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard !identifier.isEmpty, !logicalKey.isEmpty, !evidenceSignature.isEmpty,
              expiresAt.timeIntervalSinceReferenceDate.isFinite, var entries = read() else { return .privacyUnsafe }
        if kind == .scheduled, expiresAt <= now { return .privacyUnsafe }
        if let prior = entries.last(where: { $0.identifier == identifier }) {
            guard prior.candidateID == candidateID, prior.logicalKey == logicalKey, prior.evidenceSignature == evidenceSignature, prior.expiresAt == expiresAt else { return .collision }
            guard now >= prior.recordedAt, permits(kind, after: prior.kind) else { return .illegalLifecycleTransition }
        } else if kind != .scheduled { return .missingFixtureClaim }
        entries.append(.init(identifier: identifier, candidateID: candidateID, logicalKey: logicalKey, evidenceSignature: evidenceSignature, expiresAt: expiresAt, kind: kind.rawValue, recordedAt: now))
        return write(entries) ? nil : .privacyUnsafe
    }

    func activeReceipts() -> [String: TrustedDaySystemDeliveryScheduleReceipt] {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard let entries = read() else { return [:] }
        var values: [String: TrustedDaySystemDeliveryScheduleReceipt] = [:]
        for entry in entries {
            guard let kind = TrustedDaySystemDeliveryReceiptKind(rawValue: entry.kind) else { return [:] }
            if kind == .scheduled {
                values[entry.identifier] = .init(identifier: entry.identifier, candidateID: entry.candidateID, logicalKey: entry.logicalKey, evidenceSignature: entry.evidenceSignature, expiresAt: entry.expiresAt, scheduledAt: entry.recordedAt)
            } else if [.opened, .dismissed, .expired, .cancelled, .failed].contains(kind) {
                values[entry.identifier] = nil
            }
        }
        return values
    }
    private func permits(_ next: TrustedDaySystemDeliveryReceiptKind, after prior: String) -> Bool {
        guard let value = TrustedDaySystemDeliveryReceiptKind(rawValue: prior) else { return false }
        switch value { case .scheduled: return [.delivered,.dismissed,.expired,.cancelled,.failed].contains(next); case .delivered: return [.opened,.dismissed,.expired,.cancelled,.failed].contains(next); default: return false }
    }
    private func read() -> [TrustedDaySystemDeliveryJournalEntry]? { guard let raw = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(TrustedDaySystemDeliveryJournalEnvelope.self, from: raw), envelope.schema == Self.schema, HMAC<SHA256>.isValidAuthenticationCode(envelope.tag, authenticating: envelope.payload, using: key) else { return nil }; return try? JSONDecoder().decode([TrustedDaySystemDeliveryJournalEntry].self, from: envelope.payload) }
    #if DEBUG
    func failNextWriteForFixture() { Self.lock.lock(); defer { Self.lock.unlock() }; failNextWrite = true }
    #endif
    private func write(_ entries: [TrustedDaySystemDeliveryJournalEntry]) -> Bool {
        #if DEBUG
        if failNextWrite { failNextWrite = false; return false }
        #endif
        guard let payload = try? JSONEncoder().encode(entries) else { return false }
        let envelope = TrustedDaySystemDeliveryJournalEnvelope(schema: Self.schema, payload: payload, tag: Data(HMAC<SHA256>.authenticationCode(for: payload, using: key)))
        guard let raw = try? JSONEncoder().encode(envelope) else { return false }
        return (try? raw.write(to: url, options: .atomic)) != nil
    }
}

private enum TrustedDaySystemDeliveryJournalKey {
    private static let service = "com.nino.minder.trusted-day-system-delivery"
    private static let account = "journal-key-v1"

    static func load() -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess { return result as? Data }
        guard status == errSecItemNotFound else { return nil }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let key = Data(bytes)
        var create = query
        create[kSecValueData as String] = key
        create.removeValue(forKey: kSecReturnData as String)
        let createStatus = SecItemAdd(create as CFDictionary, nil)
        if createStatus == errSecSuccess { return key }
        guard createStatus == errSecDuplicateItem else { return nil }
        return load()
    }
}

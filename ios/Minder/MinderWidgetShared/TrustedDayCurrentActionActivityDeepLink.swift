import Foundation

struct TrustedDayCurrentActionActivityDeepLink: Equatable, Sendable {
    let leavePlanID: UUID
    let targetKind: String
    let targetID: String
    let evidenceSignature: String

    var url: URL? {
        var components = URLComponents(); components.scheme = "minder"; components.host = "trusted-day-review"
        components.queryItems = [
            .init(name: "leave-plan", value: leavePlanID.uuidString), .init(name: "target-kind", value: targetKind),
            .init(name: "target", value: targetID), .init(name: "evidence", value: evidenceSignature),
        ]
        return components.url
    }

    init(leavePlanID: UUID, targetKind: String, targetID: String, evidenceSignature: String) {
        self.leavePlanID = leavePlanID; self.targetKind = targetKind; self.targetID = targetID; self.evidenceSignature = evidenceSignature
    }
}

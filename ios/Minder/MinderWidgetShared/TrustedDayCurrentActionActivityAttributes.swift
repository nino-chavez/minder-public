import ActivityKit
import Foundation

/// Shared bounded attributes for one reviewed current action. No title, person,
/// location, note, or source payload crosses this boundary.
nonisolated struct TrustedDayCurrentActionActivityAttributes: ActivityAttributes, Hashable {
    nonisolated struct ContentState: Codable, Hashable {
        let evidenceSignature: String
        let statusCode: String
        let countdownEnd: Date
        let deepLink: URL
    }

    let opaqueActionID: String
    let opaqueTargetKind: String
    let opaqueTargetID: String
}

import Testing
@testable import Minder

struct OfflineContinuityPresentationTests {
    @Test func cachedCopyNamesItsAgeAndDoesNotClaimCurrent() {
        let model = OfflineContinuityPresentation(state: .cached(age: 600))
        #expect(model.title == "Saved copy from your selected sources")
        #expect(model.detail.contains("10 minutes"))
        #expect(!model.detail.contains("current source evidence"))
    }

    @Test func missingOriginSaysDeviceLocationWillNotBeUsed() {
        let model = OfflineContinuityPresentation(state: .missingReviewedOrigin)
        #expect(model.detail.contains("will not use your device location"))
    }
}

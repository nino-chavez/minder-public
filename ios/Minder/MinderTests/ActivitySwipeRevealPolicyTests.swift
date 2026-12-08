import SwiftUI
import Testing
@testable import Minder

/// The swipe drawer's pan must leave vertical flicks to the day's ScrollView.
/// These rules decide that before any gesture runs.
@MainActor
struct ActivitySwipeRevealPolicyTests {
    @Test func sidewaysMovementClaimsThePan() {
        #expect(ActivitySwipeRevealPolicy.claims(
            translation: CGPoint(x: -24, y: 6),
            velocity: .zero
        ))
        #expect(ActivitySwipeRevealPolicy.claims(
            translation: CGPoint(x: 20, y: -4),
            velocity: .zero
        ))
    }

    @Test func verticalAndEvenDiagonalMovementStaysWithTheScrollView() {
        #expect(!ActivitySwipeRevealPolicy.claims(
            translation: CGPoint(x: 3, y: -40),
            velocity: CGPoint(x: -900, y: 100)
        ), "Translation decides once the finger has moved, even against velocity.")
        #expect(!ActivitySwipeRevealPolicy.claims(
            translation: CGPoint(x: -12, y: -12),
            velocity: .zero
        ), "A 45-degree drag is not sideways enough to take the touch from scrolling.")
    }

    @Test func velocityDecidesOnlyBeforeAnyMovement() {
        #expect(ActivitySwipeRevealPolicy.claims(
            translation: .zero,
            velocity: CGPoint(x: -600, y: 40)
        ))
        #expect(!ActivitySwipeRevealPolicy.claims(
            translation: .zero,
            velocity: CGPoint(x: 40, y: -1_800)
        ))
    }

    @Test func releaseCoastsByTheDecelerationProjection() {
        #expect(ActivitySwipeRevealPolicy.projectedTranslation(
            translation: -30,
            velocity: 0
        ) == -30)
        // With a rate of 0.5 per millisecond the remaining distance is velocity / 1000.
        #expect(ActivitySwipeRevealPolicy.projectedTranslation(
            translation: -30,
            velocity: -2_000,
            decelerationRate: 0.5
        ) == -32)
        let normal = ActivitySwipeRevealPolicy.projectedTranslation(translation: 0, velocity: -1_000)
        #expect(abs(normal - -499) < 0.5, "The normal rate of 0.998 coasts about half a second of velocity.")
    }

    @Test func drawerOpensPastAThirdOfItsWidthAndClosesOtherwise() {
        let width: CGFloat = 168
        #expect(ActivitySwipeRevealPolicy.restingOffset(
            afterReleaseFrom: 0, projectedTranslation: -50, maximumReveal: width
        ) == 0)
        #expect(ActivitySwipeRevealPolicy.restingOffset(
            afterReleaseFrom: 0, projectedTranslation: -60, maximumReveal: width
        ) == -width)
        #expect(ActivitySwipeRevealPolicy.restingOffset(
            afterReleaseFrom: -width, projectedTranslation: 100, maximumReveal: width
        ) == -width, "An open drawer stays open when the release does not carry it back past the third.")
        #expect(ActivitySwipeRevealPolicy.restingOffset(
            afterReleaseFrom: -width, projectedTranslation: 120, maximumReveal: width
        ) == 0)
    }

    @Test func offsetRubberBandsPastTheDrawerAndNeverMovesRight() {
        let width: CGFloat = 168
        #expect(ActivitySwipeRevealPolicy.revealedOffset(raw: 30, maximumReveal: width) == 0)
        #expect(ActivitySwipeRevealPolicy.revealedOffset(raw: -100, maximumReveal: width) == -100)
        #expect(ActivitySwipeRevealPolicy.revealedOffset(raw: -208, maximumReveal: width) == -178)
    }
}

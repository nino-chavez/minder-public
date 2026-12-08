import SwiftUI
import UIKit

/// A ScrollView-compatible trailing action reveal. SwiftUI's `swipeActions`
/// modifier only operates on List rows, while Today intentionally uses cards
/// inside a vertically scrolling day surface.
///
/// On iOS 18 and later the reveal is a UIKit pan that begins only when the
/// finger moves more sideways than up or down. A vertical flick that starts on
/// a card fails that pan at once, so the day scrolls. A SwiftUI `DragGesture`
/// at any priority, including `simultaneousGesture`, held fast vertical flicks
/// that started on a card, and the day did not scroll
/// (`docs/evidence/today-swipe-card-scroll-2026-09-25.md`).
struct ActivitySwipeActionCard<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    let actions: [ActivitySwipeActionChoice]
    let resetToken: String
    @ViewBuilder let content: () -> Content

    @State private var restingOffset: CGFloat = 0
    /// Live translation from the UIKit pan, iOS 18 and later.
    @State private var panOffset: CGFloat = 0
    /// Live translation from the SwiftUI drag, iOS 17.
    @GestureState private var dragOffset: CGFloat = 0

    private let actionWidth: CGFloat = 84

    var body: some View {
        withRevealGesture(card)
            .accessibilityActions {
                ForEach(actions) { action in
                    Button(action.title, systemImage: action.systemImage, action: action.perform)
                }
            }
            .onChange(of: resetToken) {
                restingOffset = 0
            }
    }

    private var card: some View {
        ZStack(alignment: .trailing) {
            if revealedOffset != 0 {
                HStack(spacing: 0) {
                    ForEach(actions) { action in
                        Button {
                            restingOffset = 0
                            action.perform()
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: action.systemImage)
                                    .font(.headline)
                                // "Informational" matches the menu wording; it scales
                                // down rather than wrap or read as "Info" (Details).
                                Text(action.title)
                                    .font(.caption.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 4)
                            }
                            .frame(width: actionWidth)
                            .frame(maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.minderCanvas)
                        .background(action.tint)
                        .accessibilityIdentifier(action.accessibilityIdentifier)
                    }
                }
                .frame(maxHeight: .infinity)
            }

            content()
                .offset(x: revealedOffset)
        }
        .clipShape(RoundedRectangle(cornerRadius: MinderLayout.cardCornerRadius))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func withRevealGesture(_ card: some View) -> some View {
        if #available(iOS 18.0, *) {
            card.gesture(
                HorizontalRevealPan(
                    onChanged: { panOffset = $0 },
                    onEnded: panEnded(translation:velocity:),
                    onCancelled: panCancelled
                )
            )
        } else {
            card.highPriorityGesture(revealGesture)
        }
    }

    private var maximumReveal: CGFloat {
        CGFloat(actions.count) * actionWidth
    }

    private var revealedOffset: CGFloat {
        ActivitySwipeRevealPolicy.revealedOffset(
            raw: restingOffset + dragOffset + panOffset,
            maximumReveal: maximumReveal
        )
    }

    private var snapAnimation: Animation? {
        accessibilityReduceMotion ? nil : .snappy
    }

    private func panEnded(translation: CGFloat, velocity: CGFloat) {
        let projected = ActivitySwipeRevealPolicy.projectedTranslation(
            translation: translation,
            velocity: velocity
        )
        withAnimation(snapAnimation) {
            restingOffset = ActivitySwipeRevealPolicy.restingOffset(
                afterReleaseFrom: restingOffset,
                projectedTranslation: projected,
                maximumReveal: maximumReveal
            )
            panOffset = 0
        }
    }

    private func panCancelled() {
        withAnimation(snapAnimation) {
            panOffset = 0
        }
    }

    /// iOS 17 only. Unmeasured since 2026-09-25: no iOS 17 simulator runtime
    /// was installed, so whether this drag also holds vertical flicks there is
    /// unknown.
    private var revealGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .updating($dragOffset) { value, state, _ in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                state = value.translation.width
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                withAnimation(snapAnimation) {
                    restingOffset = ActivitySwipeRevealPolicy.restingOffset(
                        afterReleaseFrom: restingOffset,
                        projectedTranslation: value.predictedEndTranslation.width,
                        maximumReveal: maximumReveal
                    )
                }
            }
    }
}

/// The direction, coasting, and snap rules for the swipe drawer. They are kept
/// free of gesture state so they can be tested directly.
enum ActivitySwipeRevealPolicy {
    /// A pan claims the touch only when it has moved more sideways than up or
    /// down. Vertical and diagonal-vertical movement stays with the scroll view.
    /// Velocity decides only when the pan has not moved yet.
    static func claims(translation: CGPoint, velocity: CGPoint) -> Bool {
        if translation.x != 0 || translation.y != 0 {
            return abs(translation.x) > abs(translation.y)
        }
        return abs(velocity.x) > abs(velocity.y)
    }

    /// Where a released pan would coast to. Each millisecond keeps the scroll
    /// view's normal deceleration rate of the velocity, so the remaining
    /// distance is `velocity / 1000 × rate / (1 − rate)`.
    static func projectedTranslation(
        translation: CGFloat,
        velocity: CGFloat,
        decelerationRate: CGFloat = UIScrollView.DecelerationRate.normal.rawValue
    ) -> CGFloat {
        translation + (velocity / 1_000) * decelerationRate / (1 - decelerationRate)
    }

    /// The drawer opens fully when the release would carry it past a third of
    /// its width, and closes otherwise.
    static func restingOffset(
        afterReleaseFrom restingOffset: CGFloat,
        projectedTranslation: CGFloat,
        maximumReveal: CGFloat
    ) -> CGFloat {
        restingOffset + projectedTranslation < -(maximumReveal / 3) ? -maximumReveal : 0
    }

    /// Past the drawer's full width the card keeps moving at a quarter rate
    /// rather than stopping dead. A hard clamp is what makes a swipe feel
    /// like it hit a wall; every system list row rubber-bands here.
    static func revealedOffset(raw: CGFloat, maximumReveal: CGFloat) -> CGFloat {
        if raw < -maximumReveal {
            return -maximumReveal + (raw + maximumReveal) * 0.25
        }
        return min(0, raw)
    }
}

/// A one-finger pan that begins only for sideways movement, so the enclosing
/// ScrollView keeps vertical flicks.
@available(iOS 18.0, *)
private struct HorizontalRevealPan: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
    let onCancelled: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = context.converter.localTranslation?.x ?? 0
        switch recognizer.state {
        case .began, .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation, context.converter.localVelocity?.x ?? 0)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            return ActivitySwipeRevealPolicy.claims(
                translation: pan.translation(in: nil),
                velocity: pan.velocity(in: nil)
            )
        }
    }
}

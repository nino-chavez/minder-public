import SwiftUI

/// Presents a short, nonblocking reversal window for local Minder-only changes.
/// It is intentionally a local queue rather than a global undo history.
struct LocalUndoPresentation: Identifiable {
    let id = UUID()
    let outcome: String
    let targetDescription: String
    /// Returns true only when the exact pre-change snapshot was restored.
    let undo: () -> Bool

    var accessibilityAnnouncement: String {
        "\(outcome). Undo is available for \(targetDescription)."
    }
}

struct LocalUndoQueue {
    private(set) var presentations: [LocalUndoPresentation] = []

    /// Undo follows the user's action order in reverse. Presenting the newest
    /// local change first prevents an older whole-item reversal from crossing
    /// over a newer change to the same item.
    var current: LocalUndoPresentation? { presentations.last }
    var queuedCount: Int { max(0, presentations.count - 1) }

    mutating func enqueue(_ presentation: LocalUndoPresentation) {
        presentations.append(presentation)
    }

    mutating func dismissCurrent() {
        guard !presentations.isEmpty else { return }
        presentations.removeLast()
    }

    /// Retains the current presentation when its exact restore cannot complete.
    @discardableResult
    mutating func undoCurrent() -> Bool {
        guard let presentation = current, presentation.undo() else { return false }
        dismissCurrent()
        return true
    }
}

struct LocalUndoBanner: View {
    let presentation: LocalUndoPresentation
    let queuedCount: Int
    let onUndo: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            Text(presentation.outcome)
                .font(.body.bold())
                .fixedSize(horizontal: false, vertical: true)
            Text("Undo is available for \(presentation.targetDescription).")
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if queuedCount > 0 {
                Text("Undo remains available for \(queuedCount) more local change\(queuedCount == 1 ? "" : "s").")
                    .font(.footnote)
                    .foregroundStyle(.minderSecondaryInk)
            }
            HStack {
                Button(action: onUndo) {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(MinderPrimaryButtonStyle())
                .accessibilityIdentifier("local-undo-action")
                Button(action: onDismiss) {
                    Label("Dismiss", systemImage: "xmark")
                }
                .buttonStyle(MinderSecondaryButtonStyle())
                .accessibilityHint("Dismisses this message and shows the next available Undo, if any")
                .accessibilityIdentifier("local-undo-dismiss")
            }
        }
        .padding(MinderLayout.standardSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .minderCard(.raised)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(presentation.accessibilityAnnouncement)
        .accessibilityFocused($isFocused)
        .accessibilityIdentifier("local-undo-banner")
        .onAppear { isFocused = true }
        .onChange(of: presentation.id) { isFocused = true }
        .task(id: "\(presentation.id.uuidString)-\(voiceOverEnabled)") {
            guard !voiceOverEnabled else { return }
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

/// Brings the Undo banner up from below the screen's bottom edge once a change
/// has been saved, and takes it back down a little faster than it came. It stays
/// opaque the whole way: a banner that fades while it moves shows the day's
/// controls through it, and those frames read as doubled text (cold review,
/// `docs/evidence/screen-reviews/today-undo-banner-motion-e41c1303-cold.md`).
/// When Dismiss reveals the next queued change, the banner stays put and only its
/// words change: that is a replacement, not a second arrival. Reduce Motion
/// shows and removes it without animation.
struct LocalUndoBannerSlot<Banner: View>: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    let isPresented: Bool
    @ViewBuilder let banner: () -> Banner

    var body: some View {
        VStack(spacing: 0) {
            if isPresented {
                banner()
                    .transition(transition)
            }
        }
        .animation(animation, value: isPresented)
    }

    /// Its own height, plus enough to clear the home indicator's inset, so it
    /// starts wholly below the screen edge. Under Reduce Motion there is no
    /// transition at all: with one attached, the Undo button's own press-release
    /// animation carried a ghost of it down the slide path after the banner had
    /// gone.
    private var transition: AnyTransition {
        accessibilityReduceMotion ? .identity : .move(edge: .bottom).combined(with: .offset(y: 60))
    }

    /// Read after the change, so `isPresented` says which way the banner is going.
    /// The entrance is front-loaded, so the banner shows up at once and settles;
    /// a curve that starts slowly reads as a delay after the tap.
    private var animation: Animation? {
        if accessibilityReduceMotion { return nil }
        return isPresented
            ? .timingCurve(0.16, 1, 0.3, 1, duration: 0.3)
            : .easeIn(duration: 0.2)
    }
}

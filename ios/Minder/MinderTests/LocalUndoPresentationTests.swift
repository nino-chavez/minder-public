import Testing
@testable import Minder

struct LocalUndoPresentationTests {
    @Test func queueOffersNewestExactUndoFirst() {
        var queue = LocalUndoQueue()
        var undoneTargets: [String] = []

        queue.enqueue(.init(outcome: "Packed water bottle", targetDescription: "Gymnastics", undo: { undoneTargets.append("gymnastics"); return true }))
        queue.enqueue(.init(outcome: "Marked done", targetDescription: "Personal focus time", undo: { undoneTargets.append("focus"); return true }))

        #expect(queue.current?.targetDescription == "Personal focus time")
        #expect(queue.queuedCount == 1)
        let didUndo = queue.undoCurrent()
        #expect(didUndo)
        #expect(undoneTargets == ["focus"])
        #expect(queue.current?.targetDescription == "Gymnastics")
        queue.dismissCurrent()
        #expect(queue.current == nil)
    }

    @Test func newestFirstUndoPreservesLaterStateOnTheSameRecord() {
        var queue = LocalUndoQueue()
        var attention = "priority"
        var isComplete = false

        attention = "hidden"
        queue.enqueue(.init(outcome: "Hidden today", targetDescription: "Gymnastics", undo: {
            guard attention == "hidden" else { return false }
            attention = "priority"
            return true
        }))

        isComplete = true
        queue.enqueue(.init(outcome: "Marked done", targetDescription: "Gymnastics", undo: {
            guard isComplete else { return false }
            isComplete = false
            return true
        }))

        let didUndoCompletion = queue.undoCurrent()
        #expect(didUndoCompletion)
        #expect(attention == "hidden")
        #expect(!isComplete)

        let didUndoAttention = queue.undoCurrent()
        #expect(didUndoAttention)
        #expect(attention == "priority")
        #expect(!isComplete)
    }

    @Test func failedExactUndoRemainsAvailableInsteadOfBeingDiscarded() {
        var queue = LocalUndoQueue()
        var attempts = 0
        queue.enqueue(.init(outcome: "Marked done", targetDescription: "Gymnastics", undo: {
            attempts += 1
            return false
        }))

        let didUndo = queue.undoCurrent()
        #expect(!didUndo)

        #expect(attempts == 1)
        #expect(queue.current?.targetDescription == "Gymnastics")
    }

    @Test func dismissedNewerCompletionMakesOlderPackingUndoRefuseWithoutClobberingRecord() {
        var queue = LocalUndoQueue()
        var isPacked = false
        var isComplete = false

        isPacked = true
        queue.enqueue(.init(outcome: "Water bottle marked packed", targetDescription: "Gymnastics", undo: {
            guard isPacked, !isComplete else { return false }
            isPacked = false
            return true
        }))

        isComplete = true
        queue.enqueue(.init(outcome: "Marked done", targetDescription: "Gymnastics", undo: {
            guard isPacked, isComplete else { return false }
            isComplete = false
            return true
        }))

        queue.dismissCurrent() // The newer completion notice timed out or was dismissed.

        let didUndoOlderPacking = queue.undoCurrent()
        #expect(!didUndoOlderPacking)
        #expect(isPacked)
        #expect(isComplete)
        #expect(queue.current?.outcome == "Water bottle marked packed")
    }

    @Test func dismissedNewerPackingMakesOlderCompletionUndoRefuseWithoutClobberingRecord() {
        var queue = LocalUndoQueue()
        var isPacked = false
        var isComplete = false

        isComplete = true
        queue.enqueue(.init(outcome: "Marked done", targetDescription: "Gymnastics", undo: {
            guard !isPacked, isComplete else { return false }
            isComplete = false
            return true
        }))

        isPacked = true
        queue.enqueue(.init(outcome: "Water bottle marked packed", targetDescription: "Gymnastics", undo: {
            guard isPacked, isComplete else { return false }
            isPacked = false
            return true
        }))

        queue.dismissCurrent() // The newer packing notice timed out or was dismissed.

        let didUndoOlderCompletion = queue.undoCurrent()
        #expect(!didUndoOlderCompletion)
        #expect(isPacked)
        #expect(isComplete)
        #expect(queue.current?.outcome == "Marked done")
    }
}

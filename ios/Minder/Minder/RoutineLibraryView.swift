import SwiftUI
import SwiftData

private enum RoutineMutationStatus {
    case deleted(PreparationRoutineSnapshot)
    case deleteFailed
    case restoreFailed(PreparationRoutineSnapshot)

    var title: String {
        switch self {
        case .deleted: "Routine deleted"
        case .deleteFailed: "Routine wasn’t deleted"
        case .restoreFailed: "Routine wasn’t restored"
        }
    }

    var message: String {
        switch self {
        case .deleted: "The routine was removed. Activities stay unchanged."
        case .deleteFailed: "Minder couldn’t save the change. The routine is still in your library."
        case .restoreFailed: "Minder couldn’t save the Undo. The routine is still deleted."
        }
    }
}

struct RoutineLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PreparationRoutine.updatedAt, order: .reverse) private var routines: [PreparationRoutine]
    @State private var editor: PreparationRoutine?
    @State private var creating = false
    @State private var deleting: PreparationRoutine?
    @State private var mutationStatus: RoutineMutationStatus?

    let onSelect: (PreparationRoutine) -> Void
    let isSelecting: Bool

    init(isSelecting: Bool = false, onSelect: @escaping (PreparationRoutine) -> Void) {
        self.isSelecting = isSelecting
        self.onSelect = onSelect
    }

    var body: some View {
        NavigationStack {
            List {
                if routines.isEmpty {
                    ContentUnavailableView("No routines yet", systemImage: "checklist", description: Text("Save a packing list or handoff note you can apply to one dated activity."))
                } else {
                    ForEach(routines) { routine in
                        if isSelecting {
                            Button {
                                onSelect(routine)
                            } label: {
                                routineLabel(routine)
                            }
                            .accessibilityIdentifier("routine-apply-\(routine.id.uuidString)")
                            .swipeActions {
                                Button("Delete", role: .destructive) { deleting = routine }
                                Button("Edit") { editor = routine }.tint(.minderViolet)
                            }
                        } else {
                            routineLabel(routine)
                                .accessibilityIdentifier("routine-manage-\(routine.id.uuidString)")
                                .swipeActions { Button("Delete", role: .destructive) { deleting = routine }; Button("Edit") { editor = routine }.tint(.minderViolet) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle("Routines")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close", action: dismiss.callAsFunction) }
                ToolbarItem(placement: .topBarTrailing) { Button("New routine", systemImage: "plus") { creating = true }.accessibilityIdentifier("new-routine") }
            }
            .sheet(isPresented: $creating) { RoutineEditorView(routine: nil) }
            .sheet(item: $editor) { RoutineEditorView(routine: $0) }
            .alert("Delete routine?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { routine in
                Button("Delete", role: .destructive) { delete(routine) }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: { routine in Text("\(routine.title) will be removed from Minder. Activities stay unchanged.") }
            .alert(
                mutationStatus?.title ?? "Routine status",
                isPresented: Binding(
                    get: { mutationStatus != nil },
                    set: { if !$0 { mutationStatus = nil } }
                ),
                presenting: mutationStatus
            ) { status in
                switch status {
                case .deleted(let snapshot):
                    Button("Undo") { restore(snapshot) }
                    Button("Done", role: .cancel) { mutationStatus = nil }
                case .deleteFailed:
                    Button("Done", role: .cancel) { mutationStatus = nil }
                case .restoreFailed(let snapshot):
                    Button("Try again") { restore(snapshot) }
                    Button("Done", role: .cancel) { mutationStatus = nil }
                }
            } message: { status in
                Text(status.message)
            }
        }
    }

    private func delete(_ routine: PreparationRoutine) {
        do {
            mutationStatus = .deleted(try PreparationRoutineStore.delete(routine, in: modelContext))
        } catch {
            mutationStatus = .deleteFailed
        }
        deleting = nil
    }

    private func restore(_ snapshot: PreparationRoutineSnapshot) {
        do {
            try PreparationRoutineStore.restore(snapshot, in: modelContext)
            mutationStatus = nil
        } catch {
            mutationStatus = .restoreFailed(snapshot)
        }
    }

    private func summary(_ routine: PreparationRoutine) -> String {
        let packing = routine.packingItems.isEmpty
            ? nil
            : routine.packingItems.joined(separator: ", ")
        return [routine.activityKind, packing, routine.handoffNote == nil ? nil : "handoff note"]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private func routineLabel(_ routine: PreparationRoutine) -> some View {
        VStack(alignment: .leading) {
            Text(routine.title)
                .foregroundStyle(.primary)
            Text(summary(routine))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 44, alignment: .leading)
    }
}

struct RoutineEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let routine: PreparationRoutine?
    @State private var draft: PreparationRoutineDraft
    @State private var newItem = ""
    @State private var error: String?

    init(routine: PreparationRoutine?) { self.routine = routine; _draft = State(initialValue: PreparationRoutineDraft(routine: routine)) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Routine") {
                    TextField("Routine name", text: $draft.title)
                    TextField("Activity kind (optional)", text: $draft.activityKind)
                }
                Section("Packing") {
                    ForEach(Array(draft.packingItems.enumerated()), id: \.offset) { index, item in
                        VStack(alignment: .leading) {
                            Text(item)
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    routineItemControls(index: index, item: item)
                                }
                                VStack(alignment: .leading) {
                                    routineItemControls(index: index, item: item)
                                }
                            }
                        }
                    }
                    HStack {
                        TextField("Packing item", text: $newItem)
                        Button(action: addItem) {
                            Text("Add")
                                .frame(width: 46, height: 46)
                                .contentShape(Rectangle())
                        }
                        .fixedSize()
                        .disabled(newItem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Section("Handoff note") { TextField("Optional handoff note", text: $draft.handoffNote, axis: .vertical).lineLimit(3...) }
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle(routine == nil ? "New routine" : "Edit routine")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: dismiss.callAsFunction) }; ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) } }
            .alert("Routine needs attention", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Done", role: .cancel) {} } message: { Text(error ?? "") }
        }
    }

    @ViewBuilder
    private func routineItemControls(index: Int, item: String) -> some View {
        Button {
            move(index, -1)
        } label: {
            Text("Move up")
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(index == 0)
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityLabel("Move \(item) up")

        Button {
            move(index, 1)
        } label: {
            Text("Move down")
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(index == draft.packingItems.count - 1)
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityLabel("Move \(item) down")

        Button(role: .destructive) {
            draft.packingItems.remove(at: index)
        } label: {
            Text("Remove")
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityLabel("Remove \(item)")
    }

    private func addItem() { draft.packingItems.append(newItem); newItem = "" }
    private func move(_ index: Int, _ direction: Int) { draft.packingItems.swapAt(index, index + direction) }
    private func save() {
        do {
            _ = try PreparationRoutineStore.save(draft, to: routine, in: modelContext)
            dismiss()
        } catch PreparationRoutineError.missingTitle {
            error = "Name this routine before saving."
        } catch PreparationRoutineError.emptyRoutine {
            error = "Add a packing item or handoff note before saving."
        } catch {
            self.error = "Minder couldn’t save this routine. No routine changes were saved."
        }
    }
}

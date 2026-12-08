import SwiftData
import SwiftUI

/// Resolves only the Calendar location the person can already see. A returned
/// Apple Maps result is inert until the person chooses it.
@MainActor
struct ReviewedDestinationResolutionView: View {
    let activity: ActivityOccurrence
    let onCompleted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var candidates: [LocalPlaceCandidate] = []
    @State private var isSearching = false
    @State private var message: String?
    private let resolver: any CalendarPlaceResolving

    init(activity: ActivityOccurrence, onCompleted: @escaping () -> Void, resolver: (any CalendarPlaceResolving)? = nil) {
        self.activity = activity
        self.onCompleted = onCompleted
        self.resolver = resolver ?? AppleMapKitCalendarPlaceResolver()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(activity.locationName ?? "No location supplied by Calendar")
                } footer: {
                    Text("Minder asks Apple Maps to find places for this exact visible location. It does not change Calendar or choose a result for you.")
                }
                if isSearching {
                    Section { ProgressView("Finding places in Apple Maps") }
                } else if let message {
                    ContentUnavailableView("No place selected", systemImage: "mappin.slash", description: Text(message))
                } else if !candidates.isEmpty {
                    Section {
                        ForEach(candidates) { candidate in
                            Button { select(candidate) } label: {
                                VStack(alignment: .leading) {
                                    Text(candidate.destination.name)
                                    if let address = candidate.destination.displayAddress { Text(address).foregroundStyle(.secondary) }
                                }
                            }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("reviewed-calendar-place-\(candidate.id)")
                        }
                    } header: {
                        Text("Choose a place")
                    } footer: {
                        Text("Selecting one saves only this reviewed destination for this Calendar occurrence. A changed Calendar location invalidates it.")
                    }
                }
            }
            .navigationTitle("Choose map place")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task { await search() }
        }
    }

    private func search() async {
        isSearching = true
        defer { isSearching = false }
        do {
            let results = try await resolver.resolve(locationText: activity.locationName ?? "")
            guard !results.isEmpty else { message = "Apple Maps found no usable place. Nothing was saved."; return }
            candidates = results
        } catch {
            message = "Apple Maps could not find a place right now. Nothing was saved."
        }
    }

    private func select(_ candidate: LocalPlaceCandidate) {
        do {
            try ReviewedCalendarDestinationStore.save(candidate.destination, for: activity, in: modelContext)
            onCompleted()
            dismiss()
        } catch {
            message = "Minder could not save that reviewed place. Nothing changed."
        }
    }
}

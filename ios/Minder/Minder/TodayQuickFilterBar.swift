import SwiftUI

struct TodayQuickFilterBar: View {
    let personLabels: [String]
    let sourceLabels: [String]
    let availableContexts: [ActivityContext]
    @Binding var selectedPerson: String
    @Binding var selectedSource: String?
    @Binding var selectedContext: ActivityContext?

    var body: some View {
        Menu {
            if !personLabels.isEmpty {
                Menu("Person") {
                    Button("All people") { selectedPerson = "All" }
                    ForEach(personLabels, id: \.self) { person in
                        Button(person, systemImage: "person") {
                            selectedPerson = person
                        }
                        .accessibilityIdentifier("today-person-\(identifier(person))")
                    }
                }
                .accessibilityLabel("Filter by person")
                .accessibilityHint("Shows people assigned to Today activities")
                .accessibilityIdentifier("today-filter-person-menu")
            }

            if !availableContexts.isEmpty {
                Menu("Category") {
                    Button("All categories") { selectedContext = nil }
                    ForEach(availableContexts) { context in
                        Button(context.title, systemImage: context.systemImage) {
                            selectedContext = context
                        }
                        .accessibilityIdentifier("today-category-\(context.rawValue)")
                    }
                }
                .accessibilityLabel("Filter by category")
                .accessibilityHint("Shows the available Today categories")
                .accessibilityIdentifier("today-filter-category-menu")
            }

            if sourceLabels.count > 1 {
                Menu("Source") {
                    Button("All sources") { selectedSource = nil }
                    ForEach(sourceLabels, id: \.self) { source in
                        Button(source, systemImage: "tray.full") {
                            selectedSource = source
                        }
                        .accessibilityIdentifier("today-source-\(identifier(source))")
                    }
                }
                .accessibilityLabel("Filter by source")
                .accessibilityHint("Shows the available Today sources")
                .accessibilityIdentifier("today-filter-source-menu")
            }

            if selectedPerson != "All" || selectedSource != nil || selectedContext != nil {
                Button("Clear all filters") {
                    selectedPerson = "All"
                    selectedSource = nil
                    selectedContext = nil
                }
                .accessibilityIdentifier("clear-today-filters")
            }
        } label: {
            TodayFilterChip(
                title: activeFilterSummary,
                systemImage: "line.3.horizontal.decrease.circle",
                isSelected: selectedPerson != "All" || selectedSource != nil || selectedContext != nil
            )
        }
        .keyboardShortcut("f", modifiers: .command)
        .accessibilityLabel("Filters. \(activeFilterSummary)")
        .accessibilityHint("Filter Today by person, category, and source independently")
        .accessibilityIdentifier("today-filters")
    }

    private var activeFilterSummary: String {
        let person = selectedPerson == "All" ? nil : selectedPerson
        let values = [person, selectedContext?.title, selectedSource]
            .compactMap { $0 }
        return values.isEmpty ? "Filters" : values.joined(separator: " · ")
    }

    private func identifier(_ value: String) -> String {
        value.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
    }
}

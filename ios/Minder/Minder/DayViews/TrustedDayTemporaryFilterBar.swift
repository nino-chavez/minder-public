import SwiftUI

/// Separate temporary refinements. None of these controls alter Day-view source membership.
struct TrustedDayTemporaryFilterBar: View {
    let people: [String]
    let categories: [String]
    @Binding var filters: TrustedDayTemporaryFilters

    var body: some View {
        Menu {
            Menu("Person") {
                Button("All people") { filters.person = nil }
                ForEach(people, id: \.self) { person in
                    Button(person, systemImage: "person") { filters.person = person }
                }
            }
            Menu("Category") {
                Button("All categories") { filters.category = nil }
                ForEach(categories, id: \.self) { category in
                    Button(category, systemImage: "tag") { filters.category = category }
                }
            }
            Menu("Record kind") {
                Button("All record kinds") { filters.recordKind = nil }
                ForEach(SourceRecordKind.allCases, id: \.self) { kind in
                    Button(kind.accessibleTitle, systemImage: "square.stack") { filters.recordKind = kind }
                }
            }
            if filters.isActive {
                Button("Clear temporary filters") { filters = TrustedDayTemporaryFilters() }
            }
        } label: {
            TodayFilterChip(
                title: filters.summary,
                systemImage: "line.3.horizontal.decrease.circle",
                isSelected: filters.isActive
            )
        }
        .keyboardShortcut("f", modifiers: .command)
        .accessibilityLabel("Temporary filters. \(filters.summary)")
        .accessibilityHint("Refines people, categories, and record kinds without changing the Day view")
        .accessibilityIdentifier("trusted-day-temporary-filters")
    }
}

private extension TrustedDayTemporaryFilters {
    var summary: String {
        let values = [person, category, recordKind?.accessibleTitle].compactMap { $0 }
        return values.isEmpty ? "Filters" : values.joined(separator: " · ")
    }
}

extension SourceRecordKind {
    var accessibleTitle: String {
        switch self {
        case .calendarEvent: "Calendar events"
        case .reminder: "Reminders"
        case .externalTask: "External tasks"
        case .minderActivity: "Minder activities"
        case .minderTask: "Minder tasks"
        case .tripSegment: "Trip segments"
        case .selectedIntake: "Selected intake"
        }
    }
}

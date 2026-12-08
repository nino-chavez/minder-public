import Foundation
import SwiftUI
import Observation

/// A plain-language explanation of records that Minder is presenting together.
/// It never changes the original Calendar records; the caller owns any local
/// display preference that follows a choice.
struct TodayDuplicateDisclosure: Equatable, Identifiable {
    enum Kind: Equatable {
        case flight
        case lodging
        /// Records a person already reviewed as one commitment in the trusted Day
        /// projection. The relationship is changed in its own review, not here.
        case reviewedTogether

        var explanation: String {
            switch self {
            case .flight:
                "These records have the same flight details and close times, so Minder is showing one commitment."
            case .lodging:
                "These records name the same place and overlap, so Minder is showing one stay."
            case .reviewedTogether:
                "These records were reviewed as the same commitment, so Minder is showing one."
            }
        }

        var correctionTitle: String {
            switch self {
            case .flight: "Not the same flight"
            case .lodging: "Not the same stay"
            case .reviewedTogether: "Not the same commitment"
            }
        }

        var navigationTitle: String {
            switch self {
            case .flight: "Matching flights"
            case .lodging: "Matching stays"
            case .reviewedTogether: "Matching records"
            }
        }

        /// A reviewed relationship already records the person's decision, so this
        /// view only names its members. Offering a second place to split it would
        /// give the relationship two owners.
        var offersPresentationChoices: Bool { self != .reviewedTogether }
    }

    struct Record: Equatable, Identifiable {
        let id: String
        let title: String
        let source: String
        let isCalendarRecord: Bool

        init(_ item: TodayCardItem) {
            id = item.id
            title = item.title
            source = item.sourceFilterLabel
            if case .calendar = item {
                isCalendarRecord = true
            } else {
                isCalendarRecord = false
            }
        }
    }

    let kind: Kind
    let records: [Record]

    var id: String { records.map(\.id).sorted().joined(separator: "|") }
    var matchingRecordCount: Int { records.count }
    var distinctSourceCount: Int { Set(records.map(\.source)).count }
    var distinctCalendarCount: Int { Set(records.filter(\.isCalendarRecord).map(\.source)).count }
    var explanation: String { kind.explanation }
}

enum TodayDuplicateChoice: Equatable {
    case keepCombined
    case showSeparately
    case notTheSameCommitment
}

enum TodayDuplicateDisplayPreference: String, Codable, Equatable {
    case combined
    case separate
    case notTheSameCommitment

    var showsSeparately: Bool { self != .combined }
}

@MainActor
@Observable
final class TodayDuplicatePreferenceStore {
    static let defaultsKey = "minder.today-duplicate-display-preferences.v1"

    private let defaults: UserDefaults
    private(set) var values: [String: TodayDuplicateDisplayPreference]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode([String: TodayDuplicateDisplayPreference].self, from: data) {
            values = saved
        } else {
            values = [:]
        }
    }

    func apply(_ choice: TodayDuplicateChoice, to disclosure: TodayDuplicateDisclosure) {
        switch choice {
        case .keepCombined:
            values[disclosure.id] = .combined
        case .showSeparately:
            values[disclosure.id] = .separate
        case .notTheSameCommitment:
            values[disclosure.id] = .notTheSameCommitment
        }
        persist()
    }

    func reset() {
        values = [:]
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(values) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

/// Mount this from the Today card or its details sheet. The closure is
/// intentionally local: it reports a reversible display decision and leaves
/// storage and Calendar data ownership to the caller.
struct TodayDuplicateDisclosureView: View {
    let disclosure: TodayDuplicateDisclosure
    let isCombined: Bool
    let onChoice: (TodayDuplicateChoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(isCombined ? "Shown together" : "Shown separately", systemImage: "rectangle.3.group")
                .font(.headline)

            Text(isCombined ? disclosure.explanation : "Minder is showing each record separately. The original records remain unchanged.")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(disclosure.records) { record in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.title)
                            .font(.subheadline)
                            .bold()
                        Text("From \(record.source)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }

            Text("\(disclosure.matchingRecordCount) matching records from \(disclosure.distinctSourceCount) sources. Calendar records remain read-only.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if disclosure.kind.offersPresentationChoices {
                VStack(alignment: .leading, spacing: 8) {
                    Button(isCombined ? "Keep combined" : "Show together", action: { onChoice(.keepCombined) })
                        .buttonStyle(.borderedProminent)
                    if isCombined {
                        Button("Show separately", action: { onChoice(.showSeparately) })
                            .buttonStyle(.bordered)
                    }
                    Button(disclosure.kind.correctionTitle, action: { onChoice(.notTheSameCommitment) })
                        .buttonStyle(.borderless)
                }
                .controlSize(.large)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-duplicate-disclosure")
    }
}

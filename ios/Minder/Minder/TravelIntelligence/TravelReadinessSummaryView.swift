import SwiftUI

struct TravelReadinessSummaryView: View {
    private let model: TravelReadinessSummaryModel?

    init(target: TravelReadinessTarget, estimate: TravelEstimate, now: Date = .now) {
        model = TravelReadinessSummaryModel(target: target, estimate: estimate, now: now)
    }

    var body: some View {
        if let model {
            VStack(alignment: .leading, spacing: 6) {
                Label(model.operationalTargetTitle, systemImage: model.isDepartureFallback ? "exclamationmark.triangle" : "airplane.departure")
                    .font(.subheadline)
                    .bold()

                LabeledContent("Airport-ready") {
                    Text(model.airportReadyAt, format: .dateTime.hour().minute())
                }
                LabeledContent("Route arrival") {
                    Text(model.routeArrivalTarget, format: .dateTime.hour().minute())
                }
                if let boardingAt = model.boardingAt {
                    LabeledContent("Boarding") {
                        Text(boardingAt, format: .dateTime.hour().minute())
                    }
                }
                if let departureAt = model.departureAt {
                    LabeledContent("Departure") {
                        Text(departureAt, format: .dateTime.hour().minute())
                    }
                }

                Text(model.targetDerivation)
                    .foregroundStyle(.secondary)
                if let securityCheckInAllowanceDescription = model.securityCheckInAllowanceDescription {
                    Text(securityCheckInAllowanceDescription)
                        .foregroundStyle(.secondary)
                }
                Text(model.routeAndBufferDescription)
                    .foregroundStyle(.secondary)
                Text(model.estimateSourceDescription)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("travel-readiness-summary")
        }
    }
}

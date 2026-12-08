import Foundation

struct TodayPresentationInput {
    let importedActivities: [ActivityOccurrence]
    let minderActivities: [MinderActivity]
    let tripSegments: [TripSegment]
    let selectedDay: Date
    let selectedPerson: String
    let referenceDate: Date
    let calendar: Calendar

    init(
        importedActivities: [ActivityOccurrence],
        minderActivities: [MinderActivity],
        tripSegments: [TripSegment] = [],
        selectedDay: Date,
        selectedPerson: String,
        referenceDate: Date,
        calendar: Calendar = .current
    ) {
        self.importedActivities = importedActivities
        self.minderActivities = minderActivities
        self.tripSegments = tripSegments
        self.selectedDay = selectedDay
        self.selectedPerson = selectedPerson
        self.referenceDate = referenceDate
        self.calendar = calendar
    }

    var timeline: TodayTimeline {
        TodayTimeline(
            items: presentation.items,
            day: selectedDay,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    var presentation: TodayTravelDuplicateResolution {
        TodayTravelDuplicateResolver.resolve(rawItems, calendar: calendar)
    }

    private var rawItems: [TodayCardItem] {
        let imported = importedActivities
            .filter { calendar.isDate($0.start, inSameDayAs: selectedDay) }
            .filter { selectedPerson == "All" || $0.childName == selectedPerson }
            .map(TodayCardItem.calendar)
        let owned = minderActivities
            .filter { activity in
                guard activity.scheduleKind.requiresSchedule, let start = activity.start else { return false }
                guard calendar.isDate(start, inSameDayAs: selectedDay) else { return false }
                return selectedPerson == "All" || activity.people.contains(selectedPerson)
            }
            .map(TodayCardItem.minder)
        let tripItems: [TodayCardItem]
        if selectedPerson == "All" {
            tripItems = TripTodayProjector(calendar: calendar)
                .items(from: tripSegments, on: selectedDay)
                .map(TodayCardItem.trip)
        } else {
            tripItems = []
        }
        return TodayCardItem.sorted(imported + owned + tripItems)
    }
}

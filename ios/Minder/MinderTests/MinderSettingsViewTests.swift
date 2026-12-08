import Foundation
import Testing
@testable import Minder

struct MinderSettingsViewTests {
    @Test func connectedCalendarShowsTheSelectedCount() {
        let status = MinderSettingsStatus(
            calendarAccess: .fullAccess,
            selectedCalendarCount: 2,
            notificationAuthorization: .allowed,
            locationAuthorization: .enabled
        )

        #expect(status.calendar == .connected(selectedCalendarCount: 2))
        #expect(status.calendar.summary == "2 calendars selected")
    }

    @Test func calendarAccessProblemsUseClearRecoveryStatus() {
        let status = MinderSettingsStatus(
            calendarAccess: .denied,
            selectedCalendarCount: 1,
            notificationAuthorization: .denied,
            locationAuthorization: .denied
        )

        #expect(status.calendar == .accessOff)
        #expect(status.calendar.summary == "Access is off")
        #expect(status.notifications.summary == "Off")
        #expect(status.notifications.needsSettingsRecovery)
        #expect(status.location.needsSettingsRecovery)
    }

    @Test func calendarSelectionAttentionWinsOverConnectedState() {
        let status = MinderSettingsStatus(
            calendarAccess: .fullAccess,
            selectedCalendarCount: 2,
            unavailableCalendarCount: 1,
            notificationAuthorization: .notDetermined,
            locationAuthorization: .notDetermined
        )

        #expect(status.calendar == .needsAttention)
        #expect(status.notifications.summary == "Not set up")
        #expect(status.location.summary == "Not set up")
    }

    @Test func settingsOnlyDeclareReadAccessToSelectedCalendars() {
        let status = MinderSettingsStatus(
            calendarAccess: .fullAccess,
            selectedCalendarCount: 1,
            notificationAuthorization: .allowed,
            locationAuthorization: .enabled
        )

        #expect(MinderSettingsStatus.calendarCapability == .readSelectedCalendars)
        #expect(status.calendar == .connected(selectedCalendarCount: 1))
    }

    @Test func unavailableLiveActivityCopyDoesNotPromiseAnOptIn() {
        #expect(TrustedDayActivityKitSettingsCopy.stateLabel(.unavailable) == "Unavailable")
        #expect(TrustedDayActivityKitSettingsCopy.footer(.unavailable) == "Live Activity is not available in this version. Minder will not save this setting or ask for permission.")
    }

    @Test func noCurrentTrustedDayCandidateKeepsNoticePermissionUnavailable() async {
        #expect(await TrustedDaySystemDeliveryPermissionController.currentState() == .unavailable)
        #expect(TrustedDaySystemDeliverySettingsCopy.footer(.unavailable) == "Trusted Day notices are not available in this version. Minder will not ask for notification permission or schedule a notice.")
    }

    @Test func trustedDayNoticeCopyKeepsPermissionAndOptInSeparate() {
        #expect(TrustedDaySystemDeliverySettingsCopy.footer(.off(.authorized)).contains("Choose Enable"))
        #expect(TrustedDaySystemDeliverySettingsCopy.footer(.off(.denied)).contains("Open iPhone Settings"))
        #expect(TrustedDaySystemDeliverySettingsCopy.footer(.on).contains("Turning this off cancels"))
        #expect(TrustedDaySystemDeliverySettingsCopy.footer(.on, quietHoursEnabled: false).contains("Quiet hours are off"))
        let quiet = TrustedDaySystemDeliveryQuietHours(startMinute: 22 * 60, endMinute: 7 * 60, timeZoneIdentifier: "UTC")
        #expect(quiet.contains(Date(timeIntervalSince1970: 23 * 60 * 60)) == true)
        #expect(quiet.contains(Date(timeIntervalSince1970: 12 * 60 * 60)) == false)
    }
}

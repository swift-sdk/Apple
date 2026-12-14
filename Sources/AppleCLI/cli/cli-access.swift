import AppleCalendar
import AppleContacts
import AppleLocation
import AppleReminders

/// Providers with access settled: asked for on first use, and anything
/// short of access stops the command with where to grant it.
enum CLIAccess {
    static func calendar() async throws -> EventKitCalendarProvider {
        let provider = EventKitCalendarProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = try await provider.requestFullAccess().status
        }
        guard status == .full_access else {
            throw CLIFailure.noAccess(area: "Calendars", status: status.rawValue)
        }
        return provider
    }

    static func reminders() async throws -> EventKitRemindersProvider {
        let provider = EventKitRemindersProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = try await provider.requestFullAccess().status
        }
        guard status == .full_access else {
            throw CLIFailure.noAccess(area: "Reminders", status: status.rawValue)
        }
        return provider
    }

    static func contacts() async throws -> ContactStoreContactsProvider {
        let provider = ContactStoreContactsProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = try await provider.requestAccess().status
        }
        guard status == .authorized else {
            throw CLIFailure.noAccess(area: "Contacts", status: status.rawValue)
        }
        return provider
    }

    static func location() async throws -> CoreLocationProvider {
        let provider = CoreLocationProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = await provider.requestWhenInUseAuthorization()
        }
        guard status == .when_in_use || status == .always else {
            throw CLIFailure.noAccess(area: "Location Services", status: status.rawValue)
        }
        return provider
    }
}

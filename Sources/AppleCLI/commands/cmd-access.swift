import AppleCalendar
import AppleContacts
import AppleLocation
import AppleReminders
import Arguments

/// `apple access`: where macOS stands on each area, and the prompts with --request.
enum AccessCommand: BoundArgumentCommand {
    typealias Options = AccessOptions
    static let name = "access"

    static func components() throws -> [CommandComponentLowerable] {
        try described("Show Calendar, Reminders, Contacts and Location authorization; --request asks where it was never decided.", group: Options.self)
    }

    static func run(_ options: Options, invocation: ParsedInvocation) async throws {
        let calendar = EventKitCalendarProvider()
        let reminders = EventKitRemindersProvider()
        let contacts = ContactStoreContactsProvider()
        let location = CoreLocationProvider()

        if options.request {
            if await calendar.authorizationStatus() == .not_determined {
                _ = try await calendar.requestFullAccess()
            }
            if await reminders.authorizationStatus() == .not_determined {
                _ = try await reminders.requestFullAccess()
            }
            if await contacts.authorizationStatus() == .not_determined {
                _ = try await contacts.requestAccess()
            }
            if await location.authorizationStatus() == .not_determined {
                _ = await location.requestWhenInUseAuthorization()
            }
        }

        let rows = [
            Row(area: "calendar", status: await calendar.authorizationStatus().rawValue),
            Row(area: "reminders", status: await reminders.authorizationStatus().rawValue),
            Row(area: "contacts", status: await contacts.authorizationStatus().rawValue),
            Row(area: "location", status: await location.authorizationStatus().rawValue),
        ]

        try options.output.emit(rows) {
            printTable(["AREA", "STATUS"], rows.map { [$0.area, $0.status] })
        }
    }

    struct Row: Encodable {
        let area: String
        let status: String
    }
}

struct AccessOptions: Sendable, ArgumentGroup {
    @Flag("request", negation: .none, help: "Ask macOS for access where it was never decided.")
    var request: Bool

    @Group("output")
    var output: OutputOptions

    init() {}
}

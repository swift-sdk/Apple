import AppleCalendar
import AppleReminders
import Arguments

@main
enum AppleCLI {
    static func main() async {
        await AppleCommand.main()
    }
}

enum AppleCommand: ArgumentCommand {
    static let name = "apple"

    static var children: [ArgumentCommandType] {
        [
            AccessCommand.self,
            CalendarCommand.self,
            RemindersCommand.self,
        ]
    }

    static func components() throws -> [CommandComponentLowerable] {
        [
            about(
                "Calendar and Reminders on this Mac, through EventKit. Dates take today, tomorrow 9:00, fri, +3d, +2h, 2026-12-15 or 2026-12-15 14:00; a day without a time is all-day. Every listing takes --json."
            ),
            example("apple calendar", description: "Events for the coming week."),
            example("apple calendar add Dentist --start 'tue 14:30' --duration 45m"),
            example("apple reminders add call the vet --due 'tomorrow 9:00'"),
            example("apple reminders done 3f2a"),
        ]
    }
}

/// `apple access`: authorization status, and the prompt with --request.
enum AccessCommand: RunnableArgumentCommand {
    static let name = "access"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Show Calendar and Reminders authorization; --request asks for full access where it was never decided."),
            flag("request", negation: .none, help: "Ask macOS for full access."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let calendar = EventKitCalendarProvider()
        let reminders = EventKitRemindersProvider()

        if try invocation.flag("request") {
            if await calendar.authorizationStatus() == .not_determined {
                _ = try await calendar.requestFullAccess()
            }
            if await reminders.authorizationStatus() == .not_determined {
                _ = try await reminders.requestFullAccess()
            }
        }

        let rows = [
            AccessRow(area: "calendar", status: await calendar.authorizationStatus().rawValue),
            AccessRow(area: "reminders", status: await reminders.authorizationStatus().rawValue),
        ]

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(rows)
            return
        }

        printTable(
            ["AREA", "STATUS"],
            rows.map { [$0.area, $0.status] }
        )
    }

    struct AccessRow: Encodable {
        let area: String
        let status: String
    }
}

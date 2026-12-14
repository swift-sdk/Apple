import Arguments

@main
enum AppleCommand: ArgumentCommand {
    static let name = "apple"

    static let children: [ArgumentCommandType] = [
        AccessCommand.self,
        CalendarCommand.self,
        RemindersCommand.self,
        ContactsCommand.self,
        LocationCommand.self,
        WeatherCommand.self,
        MapsCommand.self,
        MusicCommand.self,
        NumbersCommand.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about(
                "This Mac's Calendar, Reminders, Contacts, location, weather, Maps, Music and Numbers, over the Apple SDK. Dates take today, tomorrow 9:00, fri, +3d, +2h, 2026-12-15 or 2026-12-15 14:00; a day without a time is all-day. Output takes --json."
            ),
            example("apple calendar", description: "Events for the coming week."),
            example("apple calendar add Dentist --start 'tue 14:30' --duration 45m"),
            example("apple reminders add call the vet --due 'tomorrow 9:00'"),
            example("apple weather Utrecht"),
            example("apple maps route --from here --to Schiphol --by transit"),
        ]
    }
}

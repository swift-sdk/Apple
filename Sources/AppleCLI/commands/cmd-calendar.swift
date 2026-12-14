import Arguments

/// `apple calendar …`; bare `apple calendar` lists the coming week.
enum CalendarCommand: ArgumentCommand {
    static let name = "calendar"
    static let aliases = ["cal"]
    static var defaultChild: Events.Type { Events.self }

    static let children: [ArgumentCommandType] = [
        Events.self,
        Calendars.self,
        Show.self,
        Add.self,
        Edit.self,
        Remove.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Calendar events. Events are named by the REF column (a prefix of their identifier); a repeating event also needs --on with the occurrence's day or start."),
        ]
    }

    enum Events: ParsedArgumentCommand {
        typealias Options = EventsOptions
        static let name = "events"
        static let aliases = ["ls"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("List events: the coming week, or one day when it is given.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.events(options)
        }
    }

    enum Calendars: BoundArgumentCommand {
        typealias Options = OutputOptions
        static let name = "calendars"

        static func components() throws -> [CommandComponentLowerable] {
            try described("List event calendars by account.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.calendars(options)
        }
    }

    enum Show: BoundArgumentCommand {
        typealias Options = EventShowOptions
        static let name = "show"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Show one event.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.show(options)
        }
    }

    enum Add: ParsedArgumentCommand {
        typealias Options = EventAddOptions
        static let name = "add"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Add an event. A start without a time makes an all-day event.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.add(options)
        }
    }

    enum Edit: ParsedArgumentCommand {
        typealias Options = EventEditOptions
        static let name = "edit"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Change an event.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.edit(options)
        }
    }

    enum Remove: BoundArgumentCommand {
        typealias Options = EventRemoveOptions
        static let name = "remove"
        static let aliases = ["rm"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("Remove an event; shows what would go unless --yes is given.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await CalendarRunner.remove(options)
        }
    }
}

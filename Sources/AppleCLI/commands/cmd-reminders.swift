import Arguments

/// `apple reminders …`; bare `apple reminders` lists what is open.
enum RemindersCommand: ArgumentCommand {
    static let name = "reminders"
    static let aliases = ["rem"]
    static var defaultChild: List.Type { List.self }

    static let children: [ArgumentCommandType] = [
        List.self,
        Lists.self,
        Show.self,
        Add.self,
        Done.self,
        Reopen.self,
        Edit.self,
        Remove.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Reminders, named by the REF column (a prefix of their identifier). A due day has no alert; a due time gets an alert then."),
        ]
    }

    enum List: ParsedArgumentCommand {
        typealias Options = RemindersListOptions
        static let name = "list"
        static let aliases = ["ls"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("List reminders: open ones by default, soonest due first.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.list(options)
        }
    }

    enum Lists: BoundArgumentCommand {
        typealias Options = OutputOptions
        static let name = "lists"

        static func components() throws -> [CommandComponentLowerable] {
            try described("List Reminders lists by account.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.lists(options)
        }
    }

    enum Show: BoundArgumentCommand {
        typealias Options = ReminderReferenceOptions
        static let name = "show"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Show one reminder.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.show(options)
        }
    }

    enum Add: ParsedArgumentCommand {
        typealias Options = ReminderAddOptions
        static let name = "add"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Add a reminder.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.add(options)
        }
    }

    enum Done: BoundArgumentCommand {
        typealias Options = ReminderCompletionOptions
        static let name = "done"
        static let aliases = ["complete"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("Mark reminders completed.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.complete(options, completed: true)
        }
    }

    enum Reopen: BoundArgumentCommand {
        typealias Options = ReminderCompletionOptions
        static let name = "reopen"
        static let aliases = ["undone"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("Mark completed reminders open again.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.complete(options, completed: false)
        }
    }

    enum Edit: ParsedArgumentCommand {
        typealias Options = ReminderEditOptions
        static let name = "edit"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Change a reminder.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.edit(options)
        }
    }

    enum Remove: BoundArgumentCommand {
        typealias Options = ReminderRemoveOptions
        static let name = "remove"
        static let aliases = ["rm"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("Delete a reminder; shows what would go unless --yes is given. `done` keeps it instead.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await RemindersRunner.remove(options)
        }
    }
}

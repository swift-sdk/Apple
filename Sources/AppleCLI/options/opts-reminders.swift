import AppleReminders
import Arguments

enum PriorityChoice: String, Sendable, CaseIterable, ArgumentValue {
    case high
    case medium
    case low
    case unset = "none"

    var priority: ReminderPriority {
        switch self {
        case .high: return .high
        case .medium: return .medium
        case .low: return .low
        case .unset: return .unset
        }
    }
}

struct ReminderReferenceOptions: Sendable, ArgumentGroup {
    @Arg("ref", help: "The reminder's REF or identifier.", default: "")
    var ref: String

    @Group("output")
    var output: OutputOptions

    init() {}

    func identifier() throws -> String {
        guard !ref.isEmpty else {
            throw CLIFailure.missing("a reminder REF")
        }
        return ref
    }
}

struct RemindersListOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let query: ReminderQuery
    let output: OutputOptions

    init(arguments: Payload) throws {
        if arguments.completed, arguments.all {
            throw CLIFailure.conflicting("--completed and --all")
        }
        self.query = ReminderQuery(
            lists: arguments.lists.isEmpty ? nil : arguments.lists,
            status: arguments.all ? .all : arguments.completed ? .completed : .incomplete,
            dueBefore: try CLIDates.wire(arguments.due),
            match: arguments.match,
            limit: arguments.limit
        )
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Opts("list", short: "l", help: "Only this list (title or identifier); repeatable.")
        var lists: [String]

        @Flag("completed", negation: .none, help: "Only completed reminders.")
        var completed: Bool

        @Flag("all", short: "a", negation: .none, help: "Open and completed reminders.")
        var all: Bool

        @Opt("due", help: "Only reminders due by then; a day includes all of it (today, fri).")
        var due: String?

        @Opt("match", short: "m", help: "Only reminders whose title or notes contain this text.")
        var match: String?

        @Opt("limit", help: "At most this many reminders.")
        var limit: Int?

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct ReminderAddOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let creation: ReminderCreation
    let output: OutputOptions

    init(arguments: Payload) throws {
        guard let title = joined(arguments.title) else {
            throw CLIFailure.missing("a title")
        }
        self.creation = ReminderCreation(
            title: title,
            notes: arguments.notes,
            listTitle: arguments.list,
            dueDate: try CLIDates.wire(arguments.due),
            priority: arguments.priority?.priority
        )
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Args("title", help: "Title; quoting is optional.")
        var title: [String]

        @Opt("list", short: "l", help: "List title or identifier (default: the default list).")
        var list: String?

        @Opt("due", short: "d", help: "Due day (no alert) or time (alert then): fri, 'tomorrow 9:00', +2h.")
        var due: String?

        @Opt("notes", short: "n", help: "Notes.")
        var notes: String?

        @Opt("priority", short: "p", help: "high, medium, low or none.")
        var priority: PriorityChoice?

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct ReminderCompletionOptions: Sendable, ArgumentGroup {
    @Args("refs", help: "REFs or identifiers.")
    var refs: [String]

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct ReminderEditOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let update: ReminderUpdate
    let output: OutputOptions

    init(arguments: Payload) throws {
        if arguments.due != nil, arguments.noDue {
            throw CLIFailure.conflicting("--due and --no-due")
        }
        let dueDate = try arguments.noDue ? "" : CLIDates.wire(arguments.due)

        self.update = ReminderUpdate(
            identifier: try arguments.reminder.identifier(),
            title: arguments.title,
            notes: arguments.notes,
            listTitle: arguments.list,
            dueDate: dueDate,
            priority: arguments.priority?.priority
        )
        self.output = arguments.reminder.output
    }

    struct Payload: ArgumentGroup {
        @Group("reminder")
        var reminder: ReminderReferenceOptions

        @Opt("title", short: "t", help: "New title.")
        var title: String?

        @Opt("due", short: "d", help: "New due day or time.")
        var due: String?

        @Flag("no-due", negation: .none, help: "Remove the due date and its alert.")
        var noDue: Bool

        @Opt("notes", short: "n", help: "New notes; empty clears them.")
        var notes: String?

        @Opt("list", short: "l", help: "Move to this list.")
        var list: String?

        @Opt("priority", short: "p", help: "high, medium, low or none.")
        var priority: PriorityChoice?

        init() {}
    }
}

struct ReminderRemoveOptions: Sendable, ArgumentGroup {
    @Group("reminder")
    var reminder: ReminderReferenceOptions

    @Flag("yes", short: "y", negation: .none, help: "Delete it; without this, show what would go.")
    var yes: Bool

    init() {}
}

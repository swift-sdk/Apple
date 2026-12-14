import AppleReminders
import AppleTime
import Arguments
import Foundation

/// `apple reminders …`; bare `apple reminders` lists what is open.
enum RemindersCommand: ArgumentCommand {
    static let name = "reminders"
    static let aliases = ["rem"]
    static var defaultChild: RemindersListCommand.Type { RemindersListCommand.self }

    static var children: [ArgumentCommandType] {
        [
            RemindersListCommand.self,
            RemindersListsCommand.self,
            RemindersShowCommand.self,
            RemindersAddCommand.self,
            RemindersDoneCommand.self,
            RemindersReopenCommand.self,
            RemindersEditCommand.self,
            RemindersRemoveCommand.self,
        ]
    }

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Reminders. Reminders are named by the REF column (a prefix of their identifier). A due day has no alert; a due time gets an alert then."),
        ]
    }

    static func priority(_ invocation: ParsedInvocation) throws -> ReminderPriority? {
        guard let raw = try invocation.value("priority", as: String.self) else {
            return nil
        }
        guard let priority = ReminderPriority(rawValue: raw.lowercased()) else {
            throw CLIFailure.invalidPriority(raw)
        }
        return priority
    }

    static func marks(_ priority: Int) -> String {
        switch ReminderPriority(value: priority) {
        case .high: return "!!!"
        case .medium: return "!!"
        case .low: return "!"
        case .unset: return ""
        }
    }

    static func title(_ item: ReminderItem) -> String {
        item.isCompleted ? "✓ \(item.title)" : item.title
    }

    static func summary(_ verb: String, _ item: ReminderItem) -> String {
        let due = item.dueDate.map { "  due \(CLIDates.display($0))" } ?? ""
        return "\(verb) \(shortIdentifier(item.identifier))  \(item.title)\(due)  [\(item.calendarTitle)]"
    }

    static func printItem(_ item: ReminderItem, _ invocation: ParsedInvocation) throws {
        if try CLIOutput.json(invocation) {
            try CLIOutput.print(item)
            return
        }
        let rows: [(String, String?)] = [
            ("ref", shortIdentifier(item.identifier)),
            ("title", title(item)),
            ("due", item.dueDate.map(CLIDates.display)),
            ("priority", ReminderPriority(value: item.priority) == .unset ? nil : ReminderPriority(value: item.priority).rawValue),
            ("list", item.calendarTitle),
            ("done", item.completionDate.map(CLIDates.display)),
            ("notes", item.notes),
            ("id", item.identifier),
        ]
        for (key, value) in rows {
            guard let value, !value.isEmpty else { continue }
            print("\(key.padding(toLength: 9, withPad: " ", startingAt: 0))\(value)")
        }
    }
}

enum RemindersListCommand: RunnableArgumentCommand {
    static let name = "list"
    static let aliases = ["ls"]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("List reminders: open ones by default, soonest due first."),
            opt("list", short: "l", as: String.self, take: .repeating, help: "Only this list (title or identifier); repeatable."),
            flag("completed", negation: .none, help: "Only completed reminders."),
            flag("all", short: "a", negation: .none, help: "Open and completed reminders."),
            opt("due", as: String.self, help: "Only reminders due by then: a day includes all of it (e.g. today, fri)."),
            opt("match", short: "m", as: String.self, help: "Only reminders whose title or notes contain this text."),
            opt("limit", as: Int.self, help: "At most this many reminders."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let completed = try invocation.flag("completed")
        let all = try invocation.flag("all")

        if completed, all {
            throw CLIFailure.conflicting("--completed and --all")
        }

        let lists = try invocation.values("list", as: String.self)
        let items = try await CLIAccess.reminders().reminders(
            matching: ReminderQuery(
                lists: lists.isEmpty ? nil : lists,
                status: all ? .all : completed ? .completed : .incomplete,
                dueBefore: try CLIDates.wire(invocation.value("due", as: String.self)),
                match: try invocation.value("match", as: String.self),
                limit: try invocation.value("limit", as: Int.self)
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(items)
            return
        }

        guard !items.isEmpty else {
            print("No reminders.")
            return
        }

        let now = Date()
        printTable(
            ["REF", "DUE", "", "LIST", "TITLE"],
            items.map { item in
                let overdue = !item.isCompleted
                    && (item.dueDate.flatMap(AppleDateValue.init).flatMap(overdueCutoff).map { $0 < now } ?? false)
                return [
                    shortIdentifier(item.identifier),
                    (item.dueDate.map(CLIDates.display) ?? "") + (overdue ? " (overdue)" : ""),
                    RemindersCommand.marks(item.priority),
                    item.calendarTitle,
                    RemindersCommand.title(item),
                ]
            }
        )
    }

    /// A day is overdue once it has ended; a time once it has passed.
    static func overdueCutoff(_ value: AppleDateValue) -> Date? {
        guard let date = value.date() else { return nil }
        return value.isDay ? Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: date) : date
    }
}

enum RemindersListsCommand: RunnableArgumentCommand {
    static let name = "lists"

    static func components() throws -> [CommandComponentLowerable] {
        [about("List Reminders lists by account."), CLIOutput.jsonFlag()]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let lists = try await CLIAccess.reminders().lists()

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(lists)
            return
        }

        printTable(
            ["ACCOUNT", "LIST", "WRITABLE", "DEFAULT", "IDENTIFIER"],
            lists.map {
                [$0.source, $0.title, $0.allowsModifications ? "yes" : "no", $0.isDefault ? "yes" : "", $0.identifier]
            }
        )
    }
}

enum RemindersShowCommand: RunnableArgumentCommand {
    static let name = "show"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Show one reminder."),
            arg("ref", as: String.self, help: "The reminder's REF or identifier."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let item = try await CLIAccess.reminders().reminder(invocation.require("ref", as: String.self))
        try RemindersCommand.printItem(item, invocation)
    }
}

enum RemindersAddCommand: RunnableArgumentCommand {
    static let name = "add"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Add a reminder."),
            arg("title", as: String.self, arity: .variadic, help: "Title; quoting is optional."),
            opt("list", short: "l", as: String.self, help: "List title or identifier (default: the default list)."),
            opt("due", short: "d", as: String.self, help: "Due day (no alert) or time (alert then), e.g. fri, 'tomorrow 9:00', +2h."),
            opt("notes", short: "n", as: String.self, help: "Notes."),
            opt("priority", short: "p", as: String.self, help: "high, medium, low or none."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        guard let title = try joinedTitle(invocation, "title") else {
            throw CLIFailure.missing("a title")
        }

        let item = try await CLIAccess.reminders().createReminder(
            ReminderCreation(
                title: title,
                notes: try invocation.value("notes", as: String.self),
                listTitle: try invocation.value("list", as: String.self),
                dueDate: try CLIDates.wire(invocation.value("due", as: String.self)),
                priority: try RemindersCommand.priority(invocation)
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(item)
            return
        }
        print(RemindersCommand.summary("Added", item))
    }
}

/// Marks reminders completed (`done`) or open again (`reopen`).
enum RemindersCompletion {
    static func components(_ summary: String) -> [CommandComponentLowerable] {
        [
            about(summary),
            arg("refs", as: String.self, arity: .variadic, help: "REFs or identifiers."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation, completed: Bool, verb: String) async throws {
        let refs = try invocation.values("refs", as: String.self)
        guard !refs.isEmpty else {
            throw CLIFailure.missing("a reminder REF")
        }

        let provider = try await CLIAccess.reminders()
        var items: [ReminderItem] = []

        for ref in refs {
            let item = try await provider.updateReminder(
                ReminderUpdate(identifier: ref, isCompleted: completed)
            )
            items.append(item)
            if try !CLIOutput.json(invocation) {
                print(RemindersCommand.summary(verb, item))
            }
        }

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(items)
        }
    }
}

enum RemindersDoneCommand: RunnableArgumentCommand {
    static let name = "done"
    static let aliases = ["complete"]

    static func components() throws -> [CommandComponentLowerable] {
        RemindersCompletion.components("Mark reminders completed.")
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        try await RemindersCompletion.run(invocation, completed: true, verb: "Done")
    }
}

enum RemindersReopenCommand: RunnableArgumentCommand {
    static let name = "reopen"
    static let aliases = ["undone"]

    static func components() throws -> [CommandComponentLowerable] {
        RemindersCompletion.components("Mark completed reminders open again.")
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        try await RemindersCompletion.run(invocation, completed: false, verb: "Reopened")
    }
}

enum RemindersEditCommand: RunnableArgumentCommand {
    static let name = "edit"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Change a reminder. An empty --notes clears the notes."),
            arg("ref", as: String.self, help: "The reminder's REF or identifier."),
            opt("title", short: "t", as: String.self, help: "New title."),
            opt("due", short: "d", as: String.self, help: "New due day or time."),
            flag("no-due", negation: .none, help: "Remove the due date and its alert."),
            opt("notes", short: "n", as: String.self, help: "New notes."),
            opt("list", short: "l", as: String.self, help: "Move to this list."),
            opt("priority", short: "p", as: String.self, help: "high, medium, low or none."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let dueText = try invocation.value("due", as: String.self)
        let clearDue = try invocation.flag("no-due")

        if dueText != nil, clearDue {
            throw CLIFailure.conflicting("--due and --no-due")
        }

        let dueDate = try clearDue ? "" : CLIDates.wire(dueText)

        let item = try await CLIAccess.reminders().updateReminder(
            ReminderUpdate(
                identifier: try invocation.require("ref", as: String.self),
                title: try invocation.value("title", as: String.self),
                notes: try invocation.value("notes", as: String.self),
                listTitle: try invocation.value("list", as: String.self),
                dueDate: dueDate,
                priority: try RemindersCommand.priority(invocation)
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(item)
            return
        }
        print(RemindersCommand.summary("Updated", item))
    }
}

enum RemindersRemoveCommand: RunnableArgumentCommand {
    static let name = "remove"
    static let aliases = ["rm"]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Delete a reminder. Shows what it would delete unless --yes is given; `done` keeps it instead."),
            arg("ref", as: String.self, help: "The reminder's REF or identifier."),
            flag("yes", short: "y", negation: .none, help: "Delete it."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let provider = try await CLIAccess.reminders()
        let ref = try invocation.require("ref", as: String.self)

        guard try invocation.flag("yes") else {
            let item = try await provider.reminder(ref)
            print("Would delete:")
            try RemindersCommand.printItem(item, invocation)
            print("Pass --yes to delete it.")
            return
        }

        let item = try await provider.removeReminder(ref)

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(item)
            return
        }
        print(RemindersCommand.summary("Deleted", item))
    }
}

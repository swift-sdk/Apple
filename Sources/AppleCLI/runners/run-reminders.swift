import AppleReminders
import AppleTime
import Foundation

enum RemindersRunner {
    static func list(_ options: RemindersListOptions) async throws {
        let items = try await CLIAccess.reminders().reminders(matching: options.query)

        try options.output.emit(items) {
            guard !items.isEmpty else {
                print("No reminders.")
                return
            }

            let now = Date()
            printTable(
                ["REF", "DUE", "", "LIST", "TITLE"],
                items.map { item in
                    let overdue = !item.isCompleted
                        && (item.dueDate.flatMap(AppleDateValue.init).flatMap(overdueAt).map { $0 < now } ?? false)
                    return [
                        shortIdentifier(item.identifier),
                        (item.dueDate.map(CLIDates.display) ?? "") + (overdue ? " (overdue)" : ""),
                        marks(item.priority),
                        item.calendarTitle,
                        title(item),
                    ]
                }
            )
        }
    }

    static func lists(_ output: OutputOptions) async throws {
        let lists = try await CLIAccess.reminders().lists()

        try output.emit(lists) {
            printTable(
                ["ACCOUNT", "LIST", "WRITABLE", "DEFAULT", "IDENTIFIER"],
                lists.map {
                    [$0.source, $0.title, $0.allowsModifications ? "yes" : "no", $0.isDefault ? "yes" : "", $0.identifier]
                }
            )
        }
    }

    static func show(_ options: ReminderReferenceOptions) async throws {
        let item = try await CLIAccess.reminders().reminder(options.identifier())
        try options.output.emit(item) { printItem(item) }
    }

    static func add(_ options: ReminderAddOptions) async throws {
        let item = try await CLIAccess.reminders().createReminder(options.creation)
        try options.output.emit(item) { print(summary("Added", item)) }
    }

    static func complete(_ options: ReminderCompletionOptions, completed: Bool) async throws {
        guard !options.refs.isEmpty else {
            throw CLIFailure.missing("a reminder REF")
        }

        let provider = try await CLIAccess.reminders()
        var items: [ReminderItem] = []

        for ref in options.refs {
            let item = try await provider.updateReminder(
                ReminderUpdate(identifier: ref, isCompleted: completed)
            )
            items.append(item)
        }

        try options.output.emit(items) {
            for item in items {
                print(summary(completed ? "Done" : "Reopened", item))
            }
        }
    }

    static func edit(_ options: ReminderEditOptions) async throws {
        let item = try await CLIAccess.reminders().updateReminder(options.update)
        try options.output.emit(item) { print(summary("Updated", item)) }
    }

    static func remove(_ options: ReminderRemoveOptions) async throws {
        let provider = try await CLIAccess.reminders()
        let identifier = try options.reminder.identifier()

        guard options.yes else {
            let item = try await provider.reminder(identifier)
            print("Would delete:")
            printItem(item)
            print("Pass --yes to delete it.")
            return
        }

        let item = try await provider.removeReminder(identifier)
        try options.reminder.output.emit(item) { print(summary("Deleted", item)) }
    }
}

private extension RemindersRunner {
    /// A day is overdue once it has ended; a time once it has passed.
    static func overdueAt(_ value: AppleDateValue) -> Date? {
        guard let date = value.date() else { return nil }
        return value.isDay ? Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: date) : date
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

    static func printItem(_ item: ReminderItem) {
        let priority = ReminderPriority(value: item.priority)
        printFields([
            ("ref", shortIdentifier(item.identifier)),
            ("title", title(item)),
            ("due", item.dueDate.map(CLIDates.display)),
            ("priority", priority == .unset ? nil : priority.rawValue),
            ("list", item.calendarTitle),
            ("done", item.completionDate.map(CLIDates.display)),
            ("notes", item.notes),
            ("id", item.identifier),
        ])
    }
}

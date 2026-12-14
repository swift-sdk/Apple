import AppleTime
import EventKit
import Foundation

public actor EventKitRemindersProvider:
    AppleRemindersProvider
{
    private let eventStore: EKEventStore

    public init(
        eventStore: EKEventStore = .init()
    ) {
        self.eventStore = eventStore
    }

    public func authorizationStatus()
        -> RemindersAuthorizationStatus
    {
        Self.authorizationStatus(
            EKEventStore.authorizationStatus(
                for: .reminder
            )
        )
    }

    public func requestFullAccess() async throws
        -> RemindersAuthorizationRequestResult
    {
        guard #available(macOS 14.0, *) else {
            throw EventKitRemindersProviderError
                .fullAccessRequiresMacOS14
        }

        let granted = try await eventStore
            .requestFullAccessToReminders()
        let status = authorizationStatus()

        return .init(
            granted: granted,
            status: status
        )
    }

    public func lists() throws -> [ReminderList] {
        try requireFullAccess()

        let defaultIdentifier = eventStore
            .defaultCalendarForNewReminders()?
            .calendarIdentifier

        return eventStore
            .calendars(for: .reminder)
            .map { calendar in
                ReminderList(
                    identifier: calendar.calendarIdentifier,
                    title: calendar.title,
                    source: calendar.source?.title ?? "",
                    allowsModifications: calendar.allowsContentModifications,
                    isDefault: calendar.calendarIdentifier == defaultIdentifier
                )
            }
            .sorted {
                ($0.source, $0.title) < ($1.source, $1.title)
            }
    }

    public func reminders(
        matching query: ReminderQuery
    ) async throws -> [ReminderItem] {
        try requireFullAccess()

        let calendars = try query.lists.map { names in
            try names.map(list(named:))
        }

        let cutoff = try query.dueBefore.map { text -> Date in
            guard let value = AppleDateValue(text),
                  let date = Self.cutoff(value)
            else {
                throw EventKitRemindersProviderError
                    .invalidDate(text)
            }
            return date
        }

        let predicate: NSPredicate

        switch query.status ?? .incomplete {
        case .incomplete:
            predicate = eventStore.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: calendars
            )

        case .completed:
            predicate = eventStore.predicateForCompletedReminders(
                withCompletionDateStarting: nil,
                ending: nil,
                calendars: calendars
            )

        case .all:
            predicate = eventStore.predicateForReminders(
                in: calendars
            )
        }

        let needle = query.match?
            .trimmingCharacters(in: .whitespaces)
            .lowercased()

        let items = await fetch(predicate)
            .filter { item in
                guard let cutoff else {
                    return true
                }
                guard let due = item.dueDate.flatMap(AppleDateValue.init)?.date() else {
                    return false
                }
                return due < cutoff
            }
            .filter { item in
                guard let needle, !needle.isEmpty else {
                    return true
                }
                return [item.title, item.notes]
                    .compactMap { $0?.lowercased() }
                    .contains { $0.contains(needle) }
            }
            .sorted(by: Self.lessThan)

        guard let limit = query.limit else {
            return items
        }

        return Array(
            items.prefix(max(limit, 0))
        )
    }

    public func reminder(
        _ identifier: String
    ) async throws -> ReminderItem {
        try requireFullAccess()
        return Self.item(
            try await resolve(identifier)
        )
    }

    public func createReminder(
        _ creation: ReminderCreation
    ) async throws -> ReminderItem {
        try requireFullAccess()

        let calendar: EKCalendar

        if let listTitle = creation.listTitle {
            calendar = try list(named: listTitle)
        } else {
            guard let defaultCalendar =
                eventStore.defaultCalendarForNewReminders()
            else {
                throw EventKitRemindersProviderError
                    .defaultReminderListUnavailable
            }

            calendar = defaultCalendar
        }

        guard calendar.allowsContentModifications else {
            throw EventKitRemindersProviderError
                .listNotWritable(calendar.title)
        }

        let reminder = EKReminder(
            eventStore: eventStore
        )
        reminder.calendar = calendar
        reminder.title = creation.title
        reminder.notes = creation.notes

        if let priority = creation.priority {
            reminder.priority = priority.value
        }

        if let dueDate = creation.dueDate {
            try Self.setDue(
                dueDate,
                on: reminder
            )
        }

        try eventStore.save(
            reminder,
            commit: true
        )

        return Self.item(reminder)
    }

    public func updateReminder(
        _ update: ReminderUpdate
    ) async throws -> ReminderItem {
        try requireFullAccess()

        let reminder = try await resolve(update.identifier)

        guard reminder.calendar.allowsContentModifications else {
            throw EventKitRemindersProviderError
                .listNotWritable(reminder.calendar.title)
        }

        if let listTitle = update.listTitle {
            let calendar = try list(named: listTitle)

            guard calendar.allowsContentModifications else {
                throw EventKitRemindersProviderError
                    .listNotWritable(calendar.title)
            }

            reminder.calendar = calendar
        }

        if let title = update.title {
            reminder.title = title
        }

        if let notes = update.notes {
            reminder.notes = notes.isEmpty ? nil : notes
        }

        if let priority = update.priority {
            reminder.priority = priority.value
        }

        if let dueDate = update.dueDate {
            try Self.setDue(
                dueDate,
                on: reminder
            )
        }

        if let isCompleted = update.isCompleted {
            reminder.isCompleted = isCompleted
        }

        try eventStore.save(
            reminder,
            commit: true
        )

        return Self.item(reminder)
    }

    public func removeReminder(
        _ identifier: String
    ) async throws -> ReminderItem {
        try requireFullAccess()

        let reminder = try await resolve(identifier)

        guard reminder.calendar.allowsContentModifications else {
            throw EventKitRemindersProviderError
                .listNotWritable(reminder.calendar.title)
        }

        let snapshot = Self.item(reminder)

        try eventStore.remove(
            reminder,
            commit: true
        )

        return snapshot
    }
}

private extension EventKitRemindersProvider {
    func requireFullAccess() throws {
        let status = authorizationStatus()

        guard status == .full_access else {
            throw RemindersAuthorizationRequiredError(
                status: status
            )
        }
    }

    func fetch(
        _ predicate: NSPredicate
    ) async -> [ReminderItem] {
        await withCheckedContinuation { continuation in
            _ = eventStore.fetchReminders(
                matching: predicate
            ) { reminders in
                continuation.resume(
                    returning: (reminders ?? []).map(Self.item)
                )
            }
        }
    }

    /// A list by identifier, or by a title only one list has.
    func list(
        named name: String
    ) throws -> EKCalendar {
        if let calendar = eventStore.calendar(withIdentifier: name),
           calendar.allowedEntityTypes.contains(.reminder)
        {
            return calendar
        }

        let matches = eventStore
            .calendars(for: .reminder)
            .filter {
                $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame
            }

        switch matches.count {
        case 0:
            throw EventKitRemindersProviderError
                .reminderListNotFound(name)

        case 1:
            return matches[0]

        default:
            throw EventKitRemindersProviderError
                .reminderListAmbiguous(
                    name,
                    matches.map {
                        "\($0.calendarIdentifier) (\($0.source?.title ?? "?"))"
                    }
                )
        }
    }

    /// The reminder with this identifier, or the only one whose identifier
    /// starts with it.
    func resolve(
        _ identifier: String
    ) async throws -> EKReminder {
        let needle = identifier
            .trimmingCharacters(in: .whitespaces)

        guard !needle.isEmpty else {
            throw EventKitRemindersProviderError
                .reminderNotFound(identifier)
        }

        if let exact = eventStore.calendarItem(
            withIdentifier: needle
        ) as? EKReminder {
            return exact
        }

        let lowered = needle.lowercased()
        let matches = await fetch(
            eventStore.predicateForReminders(in: nil)
        )
        .filter {
            $0.identifier?.lowercased().hasPrefix(lowered) ?? false
        }

        guard matches.count <= 1 else {
            throw EventKitRemindersProviderError
                .reminderAmbiguous(
                    needle,
                    matches.map {
                        "\($0.identifier?.prefix(8) ?? "?")  \($0.title)"
                    }
                )
        }

        guard let match = matches.first?.identifier,
              let reminder = eventStore.calendarItem(
                  withIdentifier: match
              ) as? EKReminder
        else {
            throw EventKitRemindersProviderError
                .reminderNotFound(needle)
        }

        return reminder
    }

    /// A day due date has no time and no alert; an instant also gets an
    /// alert then, as Reminders.app does. Empty text clears both.
    static func setDue(
        _ text: String,
        on reminder: EKReminder
    ) throws {
        let absoluteAlarms = (reminder.alarms ?? [])
            .filter { $0.absoluteDate != nil }

        for alarm in absoluteAlarms {
            reminder.removeAlarm(alarm)
        }

        guard !text.isEmpty else {
            reminder.dueDateComponents = nil
            return
        }

        guard let value = AppleDateValue(text) else {
            throw EventKitRemindersProviderError
                .invalidDate(text)
        }

        reminder.dueDateComponents = value.components()

        if case .instant(let date) = value {
            reminder.addAlarm(
                EKAlarm(absoluteDate: date)
            )
        }
    }

    /// The end of a day, or the instant itself.
    static func cutoff(
        _ value: AppleDateValue
    ) -> Date? {
        guard let date = value.date() else {
            return nil
        }

        guard value.isDay else {
            return date
        }

        return Calendar.autoupdatingCurrent.date(
            byAdding: .day,
            value: 1,
            to: date
        )
    }

    static func authorizationStatus(
        _ status: EKAuthorizationStatus
    ) -> RemindersAuthorizationStatus {
        if #available(macOS 14.0, *) {
            switch status {
            case .notDetermined:
                return .not_determined
            case .restricted:
                return .restricted
            case .denied:
                return .denied
            case .fullAccess:
                return .full_access
            case .authorized:
                return .full_access
            case .writeOnly:
                return .unknown
            @unknown default:
                return .unknown
            }
        }

        switch status {
        case .notDetermined:
            return .not_determined
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .authorized:
            return .full_access
        default:
            return .unknown
        }
    }

    static func item(
        _ reminder: EKReminder
    ) -> ReminderItem {
        .init(
            identifier:
                reminder.calendarItemIdentifier,
            title: reminder.title ?? "",
            isCompleted: reminder.isCompleted,
            dueDate:
                reminder.dueDateComponents
                    .flatMap { AppleDateValue(components: $0) }
                    .map(\.text),
            completionDate:
                reminder.completionDate
                    .map(AppleDateValue.string),
            calendarTitle:
                reminder.calendar.title,
            notes: reminder.notes,
            priority: reminder.priority,
            listIdentifier:
                reminder.calendar.calendarIdentifier
        )
    }

    static func lessThan(
        _ lhs: ReminderItem,
        _ rhs: ReminderItem
    ) -> Bool {
        if lhs.isCompleted != rhs.isCompleted {
            return !lhs.isCompleted
        }

        let left = lhs.dueDate.flatMap(AppleDateValue.init)?.date()
        let right = rhs.dueDate.flatMap(AppleDateValue.init)?.date()

        switch (left, right) {
        case let (left?, right?):
            if left != right {
                return left < right
            }

        case (.some, .none):
            return true

        case (.none, .some):
            return false

        case (.none, .none):
            break
        }

        return lhs.title.localizedCaseInsensitiveCompare(
            rhs.title
        ) == .orderedAscending
    }
}

public enum EventKitRemindersProviderError:
    Error,
    Sendable,
    LocalizedError
{
    case fullAccessRequiresMacOS14
    case reminderListNotFound(String)
    case reminderListAmbiguous(String, [String])
    case listNotWritable(String)
    case defaultReminderListUnavailable
    case reminderNotFound(String)
    case reminderAmbiguous(String, [String])
    case invalidDate(String)

    public var errorDescription: String? {
        switch self {
        case .fullAccessRequiresMacOS14:
            return "Full EventKit reminders access requires macOS 14 or newer."

        case .reminderListNotFound(let title):
            return "No Reminders list named '\(title)' was found."

        case .reminderListAmbiguous(let title, let candidates):
            return "Several Reminders lists are named '\(title)'; use an identifier: \(candidates.joined(separator: ", "))."

        case .listNotWritable(let title):
            return "Reminders list '\(title)' is read-only."

        case .defaultReminderListUnavailable:
            return "No default Reminders list is available for creating a reminder."

        case .reminderNotFound(let identifier):
            return "No reminder matches '\(identifier)'."

        case .reminderAmbiguous(let identifier, let candidates):
            return "Several reminders match '\(identifier)'; use a longer prefix:\n  \(candidates.joined(separator: "\n  "))"

        case .invalidDate(let text):
            return "Invalid date: \(text). Use YYYY-MM-DD or an ISO 8601 instant."
        }
    }
}

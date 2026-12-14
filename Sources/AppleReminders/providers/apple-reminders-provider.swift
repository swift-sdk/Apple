public protocol AppleRemindersProvider: Sendable {
    func authorizationStatus() async
        -> RemindersAuthorizationStatus

    func requestFullAccess() async throws
        -> RemindersAuthorizationRequestResult

    func lists() async throws -> [ReminderList]

    func reminders(
        matching query: ReminderQuery
    ) async throws -> [ReminderItem]

    /// One reminder by identifier or a unique prefix of it.
    func reminder(
        _ identifier: String
    ) async throws -> ReminderItem

    func createReminder(
        _ creation: ReminderCreation
    ) async throws -> ReminderItem

    func updateReminder(
        _ update: ReminderUpdate
    ) async throws -> ReminderItem

    func removeReminder(
        _ identifier: String
    ) async throws -> ReminderItem
}

public extension AppleRemindersProvider {
    /// Incomplete reminders first, then by due date and title; at most 200.
    func reminders(
        limit: Int
    ) async throws -> [ReminderItem] {
        try await reminders(
            matching: .init(
                status: .all,
                limit: min(max(limit, 1), 200)
            )
        )
    }
}

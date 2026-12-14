public protocol AppleCalendarProvider: Sendable {
    func authorizationStatus() async -> CalendarAuthorizationStatus

    func requestFullAccess() async throws
        -> CalendarAuthorizationRequestResult

    func calendars() async throws -> [CalendarInfo]

    func events(
        _ query: CalendarEventQuery
    ) async throws -> [CalendarEvent]

    func event(
        _ reference: CalendarEventReference
    ) async throws -> CalendarEvent

    func createEvent(
        _ creation: CalendarEventCreation
    ) async throws -> CalendarEvent

    func updateEvent(
        _ update: CalendarEventUpdate
    ) async throws -> CalendarEvent

    func removeEvent(
        _ reference: CalendarEventReference,
        span: CalendarEventSpan
    ) async throws -> CalendarEvent
}

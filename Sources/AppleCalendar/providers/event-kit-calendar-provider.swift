import AppleTime
import EventKit
import Foundation

public actor EventKitCalendarProvider:
    AppleCalendarProvider
{
    private let eventStore: EKEventStore

    public init(
        eventStore: EKEventStore = .init()
    ) {
        self.eventStore = eventStore
    }

    public func authorizationStatus()
        -> CalendarAuthorizationStatus
    {
        Self.authorizationStatus(
            EKEventStore.authorizationStatus(
                for: .event
            )
        )
    }

    public func requestFullAccess() async throws
        -> CalendarAuthorizationRequestResult
    {
        guard #available(macOS 14.0, *) else {
            throw EventKitCalendarProviderError
                .fullAccessRequiresMacOS14
        }

        let granted = try await eventStore
            .requestFullAccessToEvents()
        let status = authorizationStatus()

        return .init(
            granted: granted,
            status: status
        )
    }

    public func calendars() throws -> [CalendarInfo] {
        try requireFullAccess()

        let defaultIdentifier = eventStore
            .defaultCalendarForNewEvents?
            .calendarIdentifier

        return eventStore
            .calendars(for: .event)
            .map { calendar in
                CalendarInfo(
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

    public func events(
        _ query: CalendarEventQuery
    ) async throws -> [CalendarEvent] {
        guard let startDate = AppleDateValue(
            query.startDate
        )?.date() else {
            throw EventKitCalendarProviderError
                .invalidStartDate(query.startDate)
        }

        guard let endDate = AppleDateValue(
            query.endDate
        )?.date() else {
            throw EventKitCalendarProviderError
                .invalidEndDate(query.endDate)
        }

        guard endDate > startDate else {
            throw EventKitCalendarProviderError
                .invalidDateRange
        }

        let calendars = try query.calendars.map { names in
            try names.map(calendar(named:))
        }

        let predicate = eventStore.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: calendars
        )

        let limit = min(
            max(query.limit, 1),
            200
        )

        let needle = query.match?
            .trimmingCharacters(in: .whitespaces)
            .lowercased()

        return Array(
            eventStore.events(
                matching: predicate
            )
            .filter { event in
                guard let needle, !needle.isEmpty else {
                    return true
                }
                return [event.title, event.location, event.notes]
                    .compactMap { $0?.lowercased() }
                    .contains { $0.contains(needle) }
            }
            .sorted {
                $0.startDate < $1.startDate
            }
            .prefix(limit)
            .map(Self.event)
        )
    }

    public func event(
        _ reference: CalendarEventReference
    ) throws -> CalendarEvent {
        try requireFullAccess()
        return Self.event(
            try resolve(reference)
        )
    }

    public func createEvent(
        _ creation: CalendarEventCreation
    ) throws -> CalendarEvent {
        try requireFullAccess()

        let calendar: EKCalendar

        if let name = creation.calendar {
            calendar = try self.calendar(named: name)
        } else {
            guard let defaultCalendar = eventStore.defaultCalendarForNewEvents else {
                throw EventKitCalendarProviderError
                    .defaultCalendarUnavailable
            }
            calendar = defaultCalendar
        }

        guard calendar.allowsContentModifications else {
            throw EventKitCalendarProviderError
                .calendarNotWritable(calendar.title)
        }

        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        event.title = creation.title
        event.location = creation.location
        event.notes = creation.notes
        event.url = creation.url.flatMap(URL.init(string:))

        try Self.schedule(
            event,
            start: creation.startDate,
            end: creation.endDate,
            keepDuration: nil
        )

        try eventStore.save(
            event,
            span: .thisEvent,
            commit: true
        )

        return Self.event(event)
    }

    public func updateEvent(
        _ update: CalendarEventUpdate
    ) throws -> CalendarEvent {
        try requireFullAccess()

        let event = try resolve(update.event)

        guard event.calendar.allowsContentModifications else {
            throw EventKitCalendarProviderError
                .calendarNotWritable(event.calendar.title)
        }

        if let name = update.calendar {
            let calendar = try self.calendar(named: name)

            guard calendar.allowsContentModifications else {
                throw EventKitCalendarProviderError
                    .calendarNotWritable(calendar.title)
            }

            event.calendar = calendar
        }

        if let title = update.title {
            event.title = title
        }

        if let location = update.location {
            event.location = location.isEmpty ? nil : location
        }

        if let notes = update.notes {
            event.notes = notes.isEmpty ? nil : notes
        }

        if let url = update.url {
            event.url = url.isEmpty ? nil : URL(string: url)
        }

        if update.startDate != nil || update.endDate != nil {
            let start = update.startDate
                ?? Self.wireStart(event)

            try Self.schedule(
                event,
                start: start,
                end: update.endDate,
                keepDuration: update.endDate == nil
                    ? event.endDate.timeIntervalSince(event.startDate)
                    : nil
            )
        }

        try eventStore.save(
            event,
            span: Self.span(update.span ?? .this_event),
            commit: true
        )

        return Self.event(event)
    }

    public func removeEvent(
        _ reference: CalendarEventReference,
        span: CalendarEventSpan
    ) throws -> CalendarEvent {
        try requireFullAccess()

        let event = try resolve(reference)

        guard event.calendar.allowsContentModifications else {
            throw EventKitCalendarProviderError
                .calendarNotWritable(event.calendar.title)
        }

        let snapshot = Self.event(event)

        try eventStore.remove(
            event,
            span: Self.span(span),
            commit: true
        )

        return snapshot
    }
}

private extension EventKitCalendarProvider {
    func requireFullAccess() throws {
        let status = authorizationStatus()

        guard status == .full_access else {
            throw EventKitCalendarProviderError
                .notAuthorized(status)
        }
    }

    /// A calendar by identifier, or by a title only one calendar has.
    func calendar(
        named name: String
    ) throws -> EKCalendar {
        if let calendar = eventStore.calendar(
            withIdentifier: name
        ) {
            return calendar
        }

        let matches = eventStore
            .calendars(for: .event)
            .filter {
                $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame
            }

        switch matches.count {
        case 0:
            throw EventKitCalendarProviderError
                .calendarNotFound(name)

        case 1:
            return matches[0]

        default:
            throw EventKitCalendarProviderError
                .calendarAmbiguous(
                    name,
                    matches.map {
                        "\($0.calendarIdentifier) (\($0.source?.title ?? "?"))"
                    }
                )
        }
    }

    /// The occurrence `reference` names. Exact identifiers resolve without
    /// a scan; a prefix is matched against events from a year back to two
    /// years ahead, or the occurrence's day when one is given.
    func resolve(
        _ reference: CalendarEventReference
    ) throws -> EKEvent {
        let needle = reference.identifier
            .trimmingCharacters(in: .whitespaces)

        guard !needle.isEmpty else {
            throw EventKitCalendarProviderError
                .eventNotFound(reference.identifier)
        }

        let occurrence = try reference.occurrence.map { text in
            guard let value = AppleDateValue(text) else {
                throw EventKitCalendarProviderError
                    .invalidDate(text)
            }
            return value
        }

        let exact = (eventStore.calendarItem(withIdentifier: needle) as? EKEvent)
            ?? eventStore.event(withIdentifier: needle)

        if let exact,
           occurrence == nil,
           !exact.hasRecurrenceRules
        {
            return exact
        }

        let window = Self.window(around: occurrence)
        let lowered = needle.lowercased()

        let candidates = eventStore
            .events(
                matching: eventStore.predicateForEvents(
                    withStart: window.start,
                    end: window.end,
                    calendars: nil
                )
            )
            .filter { event in
                event.calendarItemIdentifier.lowercased().hasPrefix(lowered)
                    || event.eventIdentifier == needle
            }
            .filter { event in
                Self.matches(event, occurrence: occurrence)
            }
            .sorted {
                $0.startDate < $1.startDate
            }

        let items = Dictionary(
            grouping: candidates,
            by: \.calendarItemIdentifier
        )

        guard items.count <= 1 else {
            throw EventKitCalendarProviderError
                .eventAmbiguous(
                    needle,
                    items.values.compactMap(\.first).map {
                        "\($0.calendarItemIdentifier.prefix(8))  \($0.title ?? "")"
                    }
                )
        }

        guard let first = candidates.first else {
            throw EventKitCalendarProviderError
                .eventNotFound(needle)
        }

        guard candidates.count == 1,
              occurrence != nil || !first.hasRecurrenceRules
        else {
            let today = Calendar.autoupdatingCurrent.startOfDay(for: Date())
            let upcoming = candidates.filter { $0.endDate >= today }

            throw EventKitCalendarProviderError
                .occurrenceRequired(
                    first.title ?? needle,
                    (upcoming.isEmpty ? candidates : upcoming)
                        .prefix(5)
                        .map { Self.wireStart($0) }
                )
        }

        return first
    }

    static func window(
        around occurrence: AppleDateValue?
    ) -> (start: Date, end: Date) {
        let calendar = Calendar.autoupdatingCurrent

        guard let occurrence,
              let date = occurrence.date(in: calendar)
        else {
            let now = Date()
            return (
                calendar.date(byAdding: .year, value: -1, to: now) ?? now,
                calendar.date(byAdding: .year, value: 2, to: now) ?? now
            )
        }

        let start = calendar.startOfDay(for: date)

        return (
            start,
            calendar.date(byAdding: .day, value: 1, to: start) ?? start
        )
    }

    static func matches(
        _ event: EKEvent,
        occurrence: AppleDateValue?
    ) -> Bool {
        switch occurrence {
        case .none:
            return true

        case .instant(let date):
            return abs(event.startDate.timeIntervalSince(date)) < 1

        case .day:
            // the window is already that day
            return true
        }
    }

    /// Sets start, end and all-day from wire values. A day start makes an
    /// all-day event whose end is its last day; an instant start ends at
    /// `end`, after `keepDuration`, or an hour later.
    static func schedule(
        _ event: EKEvent,
        start: String,
        end: String?,
        keepDuration: TimeInterval?
    ) throws {
        let calendar = Calendar.autoupdatingCurrent

        guard let startValue = AppleDateValue(start),
              let startDate = startValue.date(in: calendar)
        else {
            throw EventKitCalendarProviderError
                .invalidStartDate(start)
        }

        let endValue = try end.map { text in
            guard let value = AppleDateValue(text) else {
                throw EventKitCalendarProviderError
                    .invalidEndDate(text)
            }
            return value
        }

        switch startValue {
        case .day:
            if let endValue, !endValue.isDay {
                throw EventKitCalendarProviderError
                    .invalidEndDate(endValue.text)
            }

            let lastDay = endValue?.date(in: calendar)
                ?? (event.isAllDay ? keepDuration.map { startDate.addingTimeInterval($0) } : nil)
                ?? startDate

            guard lastDay >= startDate else {
                throw EventKitCalendarProviderError
                    .invalidDateRange
            }

            event.isAllDay = true
            event.startDate = startDate
            event.endDate = lastDay

        case .instant:
            let endDate: Date

            if let endValue {
                guard !endValue.isDay,
                      let date = endValue.date(in: calendar)
                else {
                    throw EventKitCalendarProviderError
                        .invalidEndDate(endValue.text)
                }
                endDate = date
            } else if let keepDuration, !event.isAllDay {
                endDate = startDate.addingTimeInterval(keepDuration)
            } else {
                endDate = startDate.addingTimeInterval(3_600)
            }

            guard endDate > startDate else {
                throw EventKitCalendarProviderError
                    .invalidDateRange
            }

            event.isAllDay = false
            event.startDate = startDate
            event.endDate = endDate
        }
    }

    static func wireStart(
        _ event: EKEvent
    ) -> String {
        event.isAllDay
            ? AppleDateValue.day(of: event.startDate).text
            : AppleDateValue.string(event.startDate)
    }

    static func event(
        _ event: EKEvent
    ) -> CalendarEvent {
        CalendarEvent(
            identifier: event.eventIdentifier,
            title: event.title ?? "",
            startDate: wireStart(event),
            endDate: event.isAllDay
                ? AppleDateValue.day(of: event.endDate).text
                : AppleDateValue.string(event.endDate),
            isAllDay: event.isAllDay,
            calendarTitle: event.calendar.title,
            location: event.location,
            notes: event.notes,
            itemIdentifier: event.calendarItemIdentifier,
            calendarIdentifier: event.calendar.calendarIdentifier,
            url: event.url?.absoluteString,
            isRecurring: event.hasRecurrenceRules
        )
    }

    static func span(
        _ span: CalendarEventSpan
    ) -> EKSpan {
        switch span {
        case .this_event:
            return .thisEvent
        case .future_events:
            return .futureEvents
        }
    }

    static func authorizationStatus(
        _ status: EKAuthorizationStatus
    ) -> CalendarAuthorizationStatus {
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
            case .writeOnly:
                return .write_only
            case .authorized:
                return .full_access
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
}

public enum EventKitCalendarProviderError:
    Error,
    Sendable,
    LocalizedError
{
    case fullAccessRequiresMacOS14
    case notAuthorized(CalendarAuthorizationStatus)
    case invalidStartDate(String)
    case invalidEndDate(String)
    case invalidDate(String)
    case invalidDateRange
    case calendarNotFound(String)
    case calendarAmbiguous(String, [String])
    case calendarNotWritable(String)
    case defaultCalendarUnavailable
    case eventNotFound(String)
    case eventAmbiguous(String, [String])
    case occurrenceRequired(String, [String])

    public var errorDescription: String? {
        switch self {
        case .fullAccessRequiresMacOS14:
            return "Full EventKit calendar access requires macOS 14 or newer."

        case .notAuthorized(let status):
            return "This needs full Calendar access; current status is \(status.rawValue)."

        case .invalidStartDate(let value):
            return "Invalid calendar start date: \(value). Use an ISO 8601 instant or YYYY-MM-DD."

        case .invalidEndDate(let value):
            return "Invalid calendar end date: \(value). Use an ISO 8601 instant, or YYYY-MM-DD after an all-day start."

        case .invalidDate(let value):
            return "Invalid date: \(value). Use an ISO 8601 instant or YYYY-MM-DD."

        case .invalidDateRange:
            return "The end must be later than the start."

        case .calendarNotFound(let name):
            return "No calendar named '\(name)'."

        case .calendarAmbiguous(let name, let candidates):
            return "Several calendars are named '\(name)'; use an identifier: \(candidates.joined(separator: ", "))."

        case .calendarNotWritable(let name):
            return "Calendar '\(name)' is read-only."

        case .defaultCalendarUnavailable:
            return "No default calendar for new events; name one."

        case .eventNotFound(let identifier):
            return "No event matches '\(identifier)'."

        case .eventAmbiguous(let identifier, let candidates):
            return "Several events match '\(identifier)'; use a longer prefix:\n  \(candidates.joined(separator: "\n  "))"

        case .occurrenceRequired(let title, let starts):
            return "'\(title)' repeats; name the occurrence by its day or start, e.g. \(starts.joined(separator: ", "))."
        }
    }
}

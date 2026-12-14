import Macros
import Schema

@JSONSchema
public enum CalendarAuthorizationStatus:
    String,
    Sendable,
    Codable,
    Hashable
{
    case not_determined
    case restricted
    case denied
    case full_access
    case write_only
    case unknown
}

@JSONSchema
public struct CalendarAuthorizationRequestResult:
    Sendable,
    Codable,
    Hashable
{
    public let granted: Bool
    public let status: CalendarAuthorizationStatus

    public init(
        granted: Bool,
        status: CalendarAuthorizationStatus
    ) {
        self.granted = granted
        self.status = status
    }
}

/// One event calendar this Mac's accounts see.
@JSONSchema
public struct CalendarInfo:
    Sendable,
    Codable,
    Hashable
{
    public let identifier: String
    public let title: String
    /// The account it belongs to (iCloud, Google, On My Mac, …).
    public let source: String
    public let allowsModifications: Bool
    public let isDefault: Bool

    public init(
        identifier: String,
        title: String,
        source: String,
        allowsModifications: Bool,
        isDefault: Bool
    ) {
        self.identifier = identifier
        self.title = title
        self.source = source
        self.allowsModifications = allowsModifications
        self.isDefault = isDefault
    }
}

@JSONSchema
public struct CalendarEventQuery:
    Sendable,
    Codable,
    Hashable
{
    /// ISO 8601 instant, or `YYYY-MM-DD` for the start of that day.
    public let startDate: String
    /// ISO 8601 instant, or `YYYY-MM-DD` for the start of that day.
    public let endDate: String
    public let limit: Int
    /// Calendar titles or identifiers; all calendars when absent.
    public let calendars: [String]?
    /// Case-insensitive text matched against title, location and notes.
    public let match: String?

    public init(
        startDate: String,
        endDate: String,
        limit: Int,
        calendars: [String]? = nil,
        match: String? = nil
    ) {
        self.startDate = startDate
        self.endDate = endDate
        self.limit = limit
        self.calendars = calendars
        self.match = match
    }
}

@JSONSchema
public struct CalendarEvent:
    Sendable,
    Codable,
    Hashable
{
    /// EventKit's event identifier, shared by every occurrence of a recurring event.
    public let identifier: String?
    public let title: String
    public let startDate: String
    public let endDate: String
    public let isAllDay: Bool
    public let calendarTitle: String
    public let location: String?
    public let notes: String?
    /// The calendar item identifier: a UUID, so a short prefix of it names the event.
    public let itemIdentifier: String?
    public let calendarIdentifier: String?
    public let url: String?
    public let isRecurring: Bool

    public init(
        identifier: String?,
        title: String,
        startDate: String,
        endDate: String,
        isAllDay: Bool,
        calendarTitle: String,
        location: String?,
        notes: String?,
        itemIdentifier: String? = nil,
        calendarIdentifier: String? = nil,
        url: String? = nil,
        isRecurring: Bool = false
    ) {
        self.identifier = identifier
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarTitle = calendarTitle
        self.location = location
        self.notes = notes
        self.itemIdentifier = itemIdentifier
        self.calendarIdentifier = calendarIdentifier
        self.url = url
        self.isRecurring = isRecurring
    }
}

/// Names one event: its item identifier or event identifier, or a unique
/// prefix of the item identifier. A recurring event also needs the
/// occurrence: its day (`YYYY-MM-DD`) or its start instant.
@JSONSchema
public struct CalendarEventReference:
    Sendable,
    Codable,
    Hashable
{
    public let identifier: String
    public let occurrence: String?

    public init(
        identifier: String,
        occurrence: String? = nil
    ) {
        self.identifier = identifier
        self.occurrence = occurrence
    }
}

@JSONSchema
public enum CalendarEventSpan:
    String,
    Sendable,
    Codable,
    Hashable
{
    /// Only the referenced occurrence.
    case this_event
    /// The referenced occurrence and every later one.
    case future_events
}

@JSONSchema
public struct CalendarEventCreation:
    Sendable,
    Codable,
    Hashable
{
    public let title: String
    /// ISO 8601 instant, or `YYYY-MM-DD` for an all-day event.
    public let startDate: String
    /// ISO 8601 instant, or the last day (inclusive) of an all-day event.
    /// Absent: one hour after a timed start, the same day for an all-day one.
    public let endDate: String?
    /// Calendar title or identifier; the default calendar for new events when absent.
    public let calendar: String?
    public let location: String?
    public let notes: String?
    public let url: String?

    public init(
        title: String,
        startDate: String,
        endDate: String? = nil,
        calendar: String? = nil,
        location: String? = nil,
        notes: String? = nil,
        url: String? = nil
    ) {
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.calendar = calendar
        self.location = location
        self.notes = notes
        self.url = url
    }
}

/// Changes to one event. Absent fields stay as they are; an empty
/// location, notes or url clears it.
@JSONSchema
public struct CalendarEventUpdate:
    Sendable,
    Codable,
    Hashable
{
    public let event: CalendarEventReference
    public let title: String?
    /// Moving the start without an end keeps the event's duration.
    public let startDate: String?
    public let endDate: String?
    public let calendar: String?
    public let location: String?
    public let notes: String?
    public let url: String?
    public let span: CalendarEventSpan?

    public init(
        event: CalendarEventReference,
        title: String? = nil,
        startDate: String? = nil,
        endDate: String? = nil,
        calendar: String? = nil,
        location: String? = nil,
        notes: String? = nil,
        url: String? = nil,
        span: CalendarEventSpan? = nil
    ) {
        self.event = event
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.calendar = calendar
        self.location = location
        self.notes = notes
        self.url = url
        self.span = span
    }
}

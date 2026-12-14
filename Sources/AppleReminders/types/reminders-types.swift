import Macros
import Schema

@JSONSchema
public enum ReminderPriority:
    String,
    Sendable,
    Codable,
    Hashable,
    CaseIterable
{
    case unset = "none"
    case high
    case medium
    case low

    /// EventKit's 0–9 scale: 1 high, 5 medium, 9 low, 0 none.
    public var value: Int {
        switch self {
        case .unset: return 0
        case .high: return 1
        case .medium: return 5
        case .low: return 9
        }
    }

    public init(
        value: Int
    ) {
        switch value {
        case 1...4: self = .high
        case 5: self = .medium
        case 6...9: self = .low
        default: self = .unset
        }
    }
}

@JSONSchema
public struct ReminderCreation:
    Sendable,
    Codable,
    Hashable
{
    public let title: String
    public let notes: String?
    /// Reminders list title or identifier; the default list when absent.
    public let listTitle: String?
    /// `YYYY-MM-DD` for a day, or an ISO 8601 instant, which also sets an alert then.
    public let dueDate: String?
    public let priority: ReminderPriority?

    public init(
        title: String,
        notes: String? = nil,
        listTitle: String? = nil,
        dueDate: String? = nil,
        priority: ReminderPriority? = nil
    ) {
        self.title = title
        self.notes = notes
        self.listTitle = listTitle
        self.dueDate = dueDate
        self.priority = priority
    }
}

/// Changes to one reminder. Absent fields stay as they are; an empty
/// notes or dueDate clears it.
@JSONSchema
public struct ReminderUpdate:
    Sendable,
    Codable,
    Hashable
{
    /// The reminder's identifier or a unique prefix of it.
    public let identifier: String
    public let title: String?
    public let notes: String?
    public let listTitle: String?
    public let dueDate: String?
    public let priority: ReminderPriority?
    public let isCompleted: Bool?

    public init(
        identifier: String,
        title: String? = nil,
        notes: String? = nil,
        listTitle: String? = nil,
        dueDate: String? = nil,
        priority: ReminderPriority? = nil,
        isCompleted: Bool? = nil
    ) {
        self.identifier = identifier
        self.title = title
        self.notes = notes
        self.listTitle = listTitle
        self.dueDate = dueDate
        self.priority = priority
        self.isCompleted = isCompleted
    }
}

@JSONSchema
public enum ReminderStatusFilter:
    String,
    Sendable,
    Codable,
    Hashable
{
    case incomplete
    case completed
    case all
}

@JSONSchema
public struct ReminderQuery:
    Sendable,
    Codable,
    Hashable
{
    /// List titles or identifiers; every list when absent.
    public let lists: [String]?
    /// Incomplete when absent.
    public let status: ReminderStatusFilter?
    /// Only reminders due before the end of this day or this instant.
    public let dueBefore: String?
    /// Case-insensitive text matched against title and notes.
    public let match: String?
    /// Every match when absent.
    public let limit: Int?

    public init(
        lists: [String]? = nil,
        status: ReminderStatusFilter? = nil,
        dueBefore: String? = nil,
        match: String? = nil,
        limit: Int? = nil
    ) {
        self.lists = lists
        self.status = status
        self.dueBefore = dueBefore
        self.match = match
        self.limit = limit
    }
}

@JSONSchema
public struct ReminderList:
    Sendable,
    Codable,
    Hashable
{
    public let identifier: String
    public let title: String
    /// The account it belongs to (iCloud, Exchange, On My Mac, …).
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
public enum RemindersAuthorizationStatus:
    String,
    Sendable,
    Codable,
    Hashable
{
    case not_determined
    case restricted
    case denied
    case full_access
    case unknown
}

@JSONSchema
public struct RemindersAuthorizationRequestResult:
    Sendable,
    Codable,
    Hashable
{
    public let granted: Bool
    public let status: RemindersAuthorizationStatus

    public init(
        granted: Bool,
        status: RemindersAuthorizationStatus
    ) {
        self.granted = granted
        self.status = status
    }
}

@JSONSchema
public struct ReminderItem:
    Sendable,
    Codable,
    Hashable
{
    /// The calendar item identifier: a UUID, so a short prefix of it names the reminder.
    public let identifier: String?
    public let title: String
    public let isCompleted: Bool
    /// `YYYY-MM-DD` when due on a day, an ISO 8601 instant when due at a time.
    public let dueDate: String?
    public let completionDate: String?
    public let calendarTitle: String
    public let notes: String?
    public let priority: Int
    public let listIdentifier: String?

    public init(
        identifier: String?,
        title: String,
        isCompleted: Bool,
        dueDate: String?,
        completionDate: String?,
        calendarTitle: String,
        notes: String?,
        priority: Int,
        listIdentifier: String? = nil
    ) {
        self.identifier = identifier
        self.title = title
        self.isCompleted = isCompleted
        self.dueDate = dueDate
        self.completionDate = completionDate
        self.calendarTitle = calendarTitle
        self.notes = notes
        self.priority = priority
        self.listIdentifier = listIdentifier
    }
}

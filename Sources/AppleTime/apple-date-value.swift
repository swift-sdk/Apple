import Foundation

/// The wire format of every date the Apple SDK takes and returns.
///
/// An instant is ISO 8601 (`2026-12-15T13:00:00Z`, `2026-12-15T14:00:00+01:00`,
/// fractional seconds allowed). A calendar day (`2026-12-15`) is an all-day
/// value: an all-day event, or a reminder due on a day without a time.
public enum AppleDateValue:
    Sendable,
    Hashable
{
    case instant(Date)
    case day(year: Int, month: Int, day: Int)

    public init?(
        _ text: String
    ) {
        let trimmed = text.trimmingCharacters(
            in: .whitespaces
        )

        if let day = Self.day(trimmed) {
            self = day
            return
        }

        guard let date = Self.instant(trimmed) else {
            return nil
        }

        self = .instant(date)
    }

    /// Instants as UTC with fractional seconds; days as `YYYY-MM-DD`.
    public var text: String {
        switch self {
        case .instant(let date):
            return Self.string(date)

        case .day(let year, let month, let day):
            return String(
                format: "%04d-%02d-%02d",
                year,
                month,
                day
            )
        }
    }

    public var isDay: Bool {
        if case .day = self {
            return true
        }
        return false
    }

    /// The instant, or the start of the day in `calendar`.
    public func date(
        in calendar: Calendar = .autoupdatingCurrent
    ) -> Date? {
        switch self {
        case .instant(let date):
            return date

        case .day(let year, let month, let day):
            return calendar.date(
                from: DateComponents(
                    year: year,
                    month: month,
                    day: day
                )
            )
        }
    }

    /// Components for EventKit: a day keeps no time, so EventKit treats it as all-day.
    public func components(
        in calendar: Calendar = .autoupdatingCurrent
    ) -> DateComponents {
        switch self {
        case .instant(let date):
            return calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: date
            )

        case .day(let year, let month, let day):
            return DateComponents(
                year: year,
                month: month,
                day: day
            )
        }
    }

    /// A day when `components` has no hour, otherwise the instant it names.
    public init?(
        components: DateComponents,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        if components.hour == nil,
           let year = components.year,
           let month = components.month,
           let day = components.day
        {
            self = .day(
                year: year,
                month: month,
                day: day
            )
            return
        }

        var components = components
        components.calendar = components.calendar ?? calendar

        guard let date = components.date else {
            return nil
        }

        self = .instant(date)
    }

    /// The day `date` falls on in `calendar`.
    public static func day(
        of date: Date,
        in calendar: Calendar = .autoupdatingCurrent
    ) -> AppleDateValue {
        let components = calendar.dateComponents(
            [.year, .month, .day],
            from: date
        )

        return .day(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    public static func string(
        _ date: Date
    ) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(
            .withFractionalSeconds
        )
        return formatter.string(
            from: date
        )
    }
}

private extension AppleDateValue {
    static func day(
        _ text: String
    ) -> AppleDateValue? {
        let parts = text.split(
            separator: "-",
            omittingEmptySubsequences: false
        )

        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...12).contains(month),
              (1...31).contains(day)
        else {
            return nil
        }

        let calendar = Calendar(identifier: .gregorian)
        let components = DateComponents(
            year: year,
            month: month,
            day: day
        )

        guard components.isValidDate(in: calendar) else {
            return nil
        }

        return .day(
            year: year,
            month: month,
            day: day
        )
    }

    static func instant(
        _ text: String
    ) -> Date? {
        let formatter = ISO8601DateFormatter()

        if let date = formatter.date(from: text) {
            return date
        }

        formatter.formatOptions.insert(
            .withFractionalSeconds
        )

        return formatter.date(from: text)
    }
}

import Foundation

/// Human date input, resolved against a reference time.
///
/// Accepts the wire format (`2026-12-15`, ISO 8601 instants) and:
/// - days: `today`, `tomorrow`, `yesterday`, weekday names (`fri`, `friday`;
///   the next one after today), offsets `+3d`, `-1w`, and `YYYY-MM-DD`;
/// - times: `14:00`, `9:30`, `9am`, `9:30pm`, `noon`, `midnight`;
/// - a day and a time together, in either order: `tomorrow 9:00`, `2026-12-15 14:00`;
/// - instants relative to now: `now`, `+2h`, `+30m`, `in 2h`.
///
/// A day without a time stays a day (all-day); a time alone means today.
public enum AppleDateExpression {
    public static func parse(
        _ text: String,
        now: Date = .init(),
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> AppleDateValue {
        let trimmed = text.trimmingCharacters(
            in: .whitespaces
        )

        if let value = AppleDateValue(trimmed) {
            return value
        }

        var tokens = trimmed
            .lowercased()
            .split(separator: " ")
            .map(String.init)

        guard !tokens.isEmpty else {
            throw AppleDateExpressionError.unrecognized(text)
        }

        if tokens.first == "in", tokens.count > 1 {
            tokens = ["+" + tokens.dropFirst().joined()]
        }

        if tokens == ["now"] {
            return .instant(now)
        }

        if tokens.count == 1,
           let offset = AppleDuration.signedOffset(tokens[0]),
           offset.unit.isClock
        {
            return .instant(
                now.addingTimeInterval(offset.seconds)
            )
        }

        tokens = joinMeridiem(tokens)

        var day: AppleDateValue?
        var time: (hour: Int, minute: Int)?

        for token in tokens {
            if day == nil,
               let parsed = self.day(token, now: now, calendar: calendar)
            {
                day = parsed
                continue
            }

            if time == nil,
               let parsed = self.time(token)
            {
                time = parsed
                continue
            }

            throw AppleDateExpressionError.unrecognized(text)
        }

        guard let time else {
            guard let day else {
                throw AppleDateExpressionError.unrecognized(text)
            }
            return day
        }

        let base = day ?? .day(of: now, in: calendar)

        guard let start = base.date(in: calendar),
              let instant = calendar.date(
                  bySettingHour: time.hour,
                  minute: time.minute,
                  second: 0,
                  of: start
              )
        else {
            throw AppleDateExpressionError.unrecognized(text)
        }

        return .instant(instant)
    }
}

public enum AppleDateExpressionError:
    Error,
    Sendable,
    LocalizedError,
    Equatable
{
    case unrecognized(String)

    public var errorDescription: String? {
        switch self {
        case .unrecognized(let text):
            return "Unrecognized date '\(text)'. Use e.g. today, tomorrow 9:00, fri, +3d, +2h, 2026-12-15, 2026-12-15 14:00 or an ISO 8601 instant."
        }
    }
}

private extension AppleDateExpression {
    static let weekdays: [String: Int] = [
        "sun": 1, "sunday": 1,
        "mon": 2, "monday": 2,
        "tue": 3, "tues": 3, "tuesday": 3,
        "wed": 4, "wednesday": 4,
        "thu": 5, "thur": 5, "thurs": 5, "thursday": 5,
        "fri": 6, "friday": 6,
        "sat": 7, "saturday": 7,
    ]

    /// `9 am` → `9am`, so a separated meridiem reads as one time.
    static func joinMeridiem(
        _ tokens: [String]
    ) -> [String] {
        var result: [String] = []

        for token in tokens {
            if (token == "am" || token == "pm"),
               let last = result.last,
               time(last) != nil || Int(last) != nil
            {
                result[result.count - 1] = last + token
            } else {
                result.append(token)
            }
        }

        return result
    }

    static func day(
        _ token: String,
        now: Date,
        calendar: Calendar
    ) -> AppleDateValue? {
        if let value = AppleDateValue(token), value.isDay {
            return value
        }

        let shift: Int?

        switch token {
        case "today", "tod":
            shift = 0
        case "tomorrow", "tmr", "tom":
            shift = 1
        case "yesterday":
            shift = -1
        default:
            if let weekday = weekdays[token] {
                let current = calendar.component(.weekday, from: now)
                let ahead = (weekday - current + 7) % 7
                shift = ahead == 0 ? 7 : ahead
            } else if let offset = AppleDuration.signedOffset(token),
                      !offset.unit.isClock
            {
                shift = offset.days
            } else {
                shift = nil
            }
        }

        guard let shift,
              let date = calendar.date(
                  byAdding: .day,
                  value: shift,
                  to: now
              )
        else {
            return nil
        }

        return .day(of: date, in: calendar)
    }

    static func time(
        _ token: String
    ) -> (hour: Int, minute: Int)? {
        switch token {
        case "noon":
            return (12, 0)
        case "midnight":
            return (0, 0)
        default:
            break
        }

        var body = Substring(token)
        var meridiem: String?

        if body.hasSuffix("am") || body.hasSuffix("pm") {
            meridiem = String(body.suffix(2))
            body = body.dropLast(2)
        }

        let parts = body.split(
            separator: ":",
            omittingEmptySubsequences: false
        )

        guard (1...2).contains(parts.count),
              (1...2).contains(parts[0].count),
              let hour = Int(parts[0])
        else {
            return nil
        }

        var minute = 0

        if parts.count == 2 {
            guard parts[1].count == 2,
                  let parsed = Int(parts[1]),
                  (0...59).contains(parsed)
            else {
                return nil
            }
            minute = parsed
        } else if meridiem == nil {
            // a bare number is too ambiguous to read as an hour
            return nil
        }

        switch meridiem {
        case "am":
            guard (1...12).contains(hour) else { return nil }
            return (hour == 12 ? 0 : hour, minute)

        case "pm":
            guard (1...12).contains(hour) else { return nil }
            return (hour == 12 ? 12 : hour + 12, minute)

        default:
            guard (0...23).contains(hour) else { return nil }
            return (hour, minute)
        }
    }
}

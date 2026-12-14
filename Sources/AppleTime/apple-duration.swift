import Foundation

/// Durations written as `90m`, `1h30m`, `2h`, `1d`, `1w` or `1:30`.
public enum AppleDuration {
    public enum Unit:
        Character,
        Sendable,
        CaseIterable
    {
        case second = "s"
        case minute = "m"
        case hour = "h"
        case day = "d"
        case week = "w"

        public var seconds: TimeInterval {
            switch self {
            case .second: return 1
            case .minute: return 60
            case .hour: return 3_600
            case .day: return 86_400
            case .week: return 604_800
            }
        }

        /// Seconds, minutes and hours move an instant; days and weeks move a day.
        public var isClock: Bool {
            switch self {
            case .second, .minute, .hour:
                return true
            case .day, .week:
                return false
            }
        }
    }

    public static func parse(
        _ text: String
    ) throws -> TimeInterval {
        let trimmed = text
            .trimmingCharacters(in: .whitespaces)
            .lowercased()

        if let clock = clock(trimmed) {
            return clock
        }

        var total: TimeInterval = 0
        var digits = ""
        var sawUnit = false

        for character in trimmed {
            if character.isNumber {
                digits.append(character)
                continue
            }

            guard let unit = Unit(rawValue: character),
                  let amount = Int(digits)
            else {
                throw AppleDurationError.unrecognized(text)
            }

            total += TimeInterval(amount) * unit.seconds
            digits = ""
            sawUnit = true
        }

        guard sawUnit, digits.isEmpty, total > 0 else {
            throw AppleDurationError.unrecognized(text)
        }

        return total
    }

    /// `+3d`, `-2h`: one signed amount in one unit.
    public static func signedOffset(
        _ token: String
    ) -> (unit: Unit, amount: Int, seconds: TimeInterval, days: Int)? {
        guard let sign = token.first,
              sign == "+" || sign == "-",
              let last = token.last,
              let unit = Unit(rawValue: last),
              let amount = Int(token.dropFirst().dropLast())
        else {
            return nil
        }

        let signed = sign == "-" ? -amount : amount
        let days: Int

        switch unit {
        case .week:
            days = signed * 7
        case .day:
            days = signed
        default:
            days = 0
        }

        return (
            unit,
            signed,
            TimeInterval(signed) * unit.seconds,
            days
        )
    }
}

public enum AppleDurationError:
    Error,
    Sendable,
    LocalizedError,
    Equatable
{
    case unrecognized(String)

    public var errorDescription: String? {
        switch self {
        case .unrecognized(let text):
            return "Unrecognized duration '\(text)'. Use e.g. 30m, 1h, 1h30m, 1:30 or 2d."
        }
    }
}

private extension AppleDuration {
    static func clock(
        _ text: String
    ) -> TimeInterval? {
        let parts = text.split(separator: ":")

        guard parts.count == 2,
              let hours = Int(parts[0]),
              parts[1].count == 2,
              let minutes = Int(parts[1]),
              (0...59).contains(minutes),
              hours * 60 + minutes > 0
        else {
            return nil
        }

        return TimeInterval(hours * 3_600 + minutes * 60)
    }
}

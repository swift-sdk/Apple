import AppleCalendar
import AppleReminders
import AppleTime
import Arguments
import Foundation

enum CLIFailure: Error, LocalizedError {
    case noAccess(area: String, status: String)
    case missing(String)
    case conflicting(String)
    case invalidPriority(String)

    var errorDescription: String? {
        switch self {
        case .noAccess(let area, let status):
            return "No full \(area) access (\(status)). Allow it in System Settings › Privacy & Security › \(area), for the terminal app that runs `apple`, then retry."
        case .missing(let what):
            return "Missing \(what)."
        case .conflicting(let what):
            return "Conflicting options: \(what)."
        case .invalidPriority(let value):
            return "Invalid priority '\(value)'. Use high, medium, low or none."
        }
    }
}

enum CLIOutput {
    static func jsonFlag() -> CommandComponentLowerable {
        flag("json", negation: .none, help: "Print JSON instead of a table.")
    }

    static func json(_ invocation: ParsedInvocation) throws -> Bool {
        try invocation.flag("json")
    }

    static func print<Value: Encodable>(_ value: Value) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        Swift.print(String(decoding: data, as: UTF8.self))
    }
}

/// Requests access on first use; anything short of full access stops the command.
enum CLIAccess {
    static func calendar() async throws -> EventKitCalendarProvider {
        let provider = EventKitCalendarProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = try await provider.requestFullAccess().status
        }
        guard status == .full_access else {
            throw CLIFailure.noAccess(area: "Calendars", status: status.rawValue)
        }
        return provider
    }

    static func reminders() async throws -> EventKitRemindersProvider {
        let provider = EventKitRemindersProvider()
        var status = await provider.authorizationStatus()
        if status == .not_determined {
            status = try await provider.requestFullAccess().status
        }
        guard status == .full_access else {
            throw CLIFailure.noAccess(area: "Reminders", status: status.rawValue)
        }
        return provider
    }
}

/// Human input → the SDK's wire format.
enum CLIDates {
    static func parse(_ text: String) throws -> AppleDateValue {
        try AppleDateExpression.parse(text)
    }

    static func wire(_ text: String?) throws -> String? {
        try text.map { try parse($0).text }
    }

    /// Local, short: `Mon 15 Dec 14:00`, or `Mon 15 Dec` for a day.
    static func display(_ wire: String?) -> String {
        guard let wire, let value = AppleDateValue(wire), let date = value.date() else {
            return "-"
        }
        return value.isDay ? dayFormatter(date).string(from: date) : instantFormatter(date).string(from: date)
    }

    static func time(_ wire: String) -> String {
        guard let value = AppleDateValue(wire), !value.isDay, let date = value.date() else {
            return ""
        }
        return timeFormatter.string(from: date)
    }

    /// The local day a wire value falls on.
    static func day(_ wire: String) -> String {
        guard let value = AppleDateValue(wire), let date = value.date() else {
            return wire
        }
        return dayFormatter(date).string(from: date)
    }

    /// Another year than this one is spelled out, so a stale date reads as one.
    private static func dayFormatter(_ date: Date) -> DateFormatter {
        formatter(sameYear(date) ? "EEEdMMM" : "EEEdMMMy")
    }

    private static func instantFormatter(_ date: Date) -> DateFormatter {
        formatter(sameYear(date) ? "EEEdMMMHHmm" : "EEEdMMMyHHmm")
    }

    private static var timeFormatter: DateFormatter { formatter("HHmm") }

    private static func sameYear(_ date: Date) -> Bool {
        let calendar = Calendar.autoupdatingCurrent
        return calendar.component(.year, from: date) == calendar.component(.year, from: Date())
    }

    private static func formatter(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }
}

/// Prints rows as left-aligned, space-padded columns.
func printTable(_ header: [String], _ rows: [[String]]) {
    let all = [header] + rows
    let widths = header.indices.map { column in
        all.map { $0.indices.contains(column) ? $0[column].count : 0 }.max() ?? 0
    }
    for row in all {
        let cells = row.enumerated().map { index, cell in
            index == row.count - 1 ? cell : cell.padding(toLength: widths[index], withPad: " ", startingAt: 0)
        }
        print(cells.joined(separator: "  "))
    }
}

/// The first 8 characters of an item identifier: enough to name it back.
func shortIdentifier(_ identifier: String?) -> String {
    identifier.map { String($0.prefix(8)).lowercased() } ?? "-"
}

/// Words joined back into one title, so quoting is optional.
func joinedTitle(_ invocation: ParsedInvocation, _ name: String) throws -> String? {
    let words = try invocation.values(ParamName(name), as: String.self)
    let title = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    return title.isEmpty ? nil : title
}

func oneLine(_ text: String?) -> String {
    guard let text else { return "" }
    return text.split(whereSeparator: \.isNewline).joined(separator: " ")
}

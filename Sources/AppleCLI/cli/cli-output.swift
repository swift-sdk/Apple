import AppleTime
import Arguments
import Foundation

enum CLIFailure: Error, LocalizedError {
    case noAccess(area: String, status: String)
    case missing(String)
    case conflicting(String)
    case invalid(String)
    case notFound(String)
    case noWeather(String)

    var errorDescription: String? {
        switch self {
        case .noWeather(let underlying):
            return "The WeatherKit framework needs an entitlement this binary does not have (\(underlying)). Set WEATHERKIT_TEAM_ID, WEATHERKIT_KEY_ID, WEATHERKIT_SERVICE_ID and WEATHERKIT_PRIVATE_KEY_PATH to use the WeatherKit REST API instead."
        case .noAccess(let area, let status):
            return "No \(area) access (\(status)). Allow it in System Settings › Privacy & Security › \(area), for the terminal app that runs `apple`, then retry."
        case .missing(let what):
            return "Missing \(what)."
        case .conflicting(let what):
            return "Conflicting options: \(what)."
        case .invalid(let what):
            return "Invalid \(what)."
        case .notFound(let what):
            return "\(what) not found."
        }
    }
}

/// `--json`, shared by every command that prints something.
struct OutputOptions: Sendable, ArgumentGroup {
    @Flag("json", negation: .none, help: "Print JSON instead of text.")
    var json: Bool

    init() {}

    /// JSON when asked for, otherwise `text`.
    func emit<Value: Encodable>(
        _ value: Value,
        text: () -> Void
    ) throws {
        guard json else {
            text()
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        print(String(decoding: try encoder.encode(value), as: UTF8.self))
    }
}

/// Human input → the SDK's wire format, and wire values → local display.
enum CLIDates {
    static func parse(_ text: String) throws -> AppleDateValue {
        try AppleDateExpression.parse(text)
    }

    static func wire(_ text: String?) throws -> String? {
        try text.map { try parse($0).text }
    }

    /// `Mon 15 Dec 14:00`, or `Mon 15 Dec` for a day; the year only when it is not this one.
    static func display(_ wire: String?) -> String {
        guard let wire, let value = AppleDateValue(wire), let date = value.date() else {
            return "-"
        }
        return display(date, withTime: !value.isDay)
    }

    static func display(_ date: Date, withTime: Bool) -> String {
        let year = sameYear(date) ? "" : "y"
        return formatter("EEEdMMM\(year)\(withTime ? "HHmm" : "")").string(from: date)
    }

    static func time(_ wire: String) -> String {
        guard let value = AppleDateValue(wire), !value.isDay, let date = value.date() else {
            return ""
        }
        return formatter("HHmm").string(from: date)
    }

    /// The local day a wire value falls on.
    static func day(_ wire: String) -> String {
        guard let value = AppleDateValue(wire), let date = value.date() else {
            return wire
        }
        return display(date, withTime: false)
    }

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

/// `key      value` lines, skipping empty values.
func printFields(_ rows: [(String, String?)]) {
    for (key, value) in rows {
        guard let value, !value.isEmpty else { continue }
        print("\(key.padding(toLength: 9, withPad: " ", startingAt: 0))\(value)")
    }
}

/// The first 8 characters of an identifier: enough to name it back.
func shortIdentifier(_ identifier: String?) -> String {
    identifier.map { String($0.prefix(8)).lowercased() } ?? "-"
}

/// Words joined back into one text, so quoting is optional.
func joined(_ words: [String]) -> String? {
    let text = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : text
}

func oneLine(_ text: String?) -> String {
    guard let text else { return "" }
    return text.split(whereSeparator: \.isNewline).joined(separator: " ")
}

/// Adds a typed command's options to its help text.
func described<Options: ArgumentPayloadProviding>(
    _ summary: String,
    _ options: Options.Type
) throws -> [CommandComponentLowerable] {
    [about(summary), try params(options)]
}

func described<Options: ArgumentGroup>(
    _ summary: String,
    group options: Options.Type
) throws -> [CommandComponentLowerable] {
    [about(summary), try params(options)]
}

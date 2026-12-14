import AppleNumbers
import Arguments
import Foundation

/// `apple numbers …`: .numbers documents, read through Numbers.app.
enum NumbersCommand: ArgumentCommand {
    static let name = "numbers"

    static let children: [ArgumentCommandType] = [
        Show.self,
        Schema.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [about(".numbers documents: their sheets and tables, and the schema inferred from them. Reads go through Numbers.app, so macOS asks once to let the terminal control it.")]
    }

    enum Show: ParsedArgumentCommand {
        typealias Options = NumbersShowOptions
        static let name = "show"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Print tables, as displayed in Numbers.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            let sheets = try NumbersRunner.sheets(options)
            try options.output.emit(sheets) {
                NumbersRunner.print(sheets)
            }
        }
    }

    enum Schema: ParsedArgumentCommand {
        typealias Options = NumbersDocumentOptions
        static let name = "schema"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Infer models (one per table), field types, keys and likely relationships.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            let schema = NumbersSchema(inferring: try AppleNumbers.snapshot(at: options.document))
            try options.output.emit(schema) {
                NumbersRunner.print(schema)
            }
        }
    }
}

struct NumbersDocumentOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let document: URL
    let output: OutputOptions

    init(arguments: Payload) throws {
        guard !arguments.file.isEmpty else {
            throw CLIFailure.missing("a .numbers file")
        }
        self.document = URL(fileURLWithPath: (arguments.file as NSString).expandingTildeInPath)
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Arg("file", help: "The .numbers document.", default: "")
        var file: String

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct NumbersShowOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let document: URL
    let sheet: String?
    let table: String?
    let output: OutputOptions

    init(arguments: Payload) throws {
        let document = try NumbersDocumentOptions(arguments: arguments.document)
        self.document = document.document
        self.output = document.output
        self.sheet = arguments.sheet
        self.table = arguments.table
    }

    struct Payload: ArgumentGroup {
        @Group("document")
        var document: NumbersDocumentOptions.Payload

        @Opt("sheet", short: "s", help: "Only this sheet.")
        var sheet: String?

        @Opt("table", short: "t", help: "Only this table.")
        var table: String?

        init() {}
    }
}

enum NumbersRunner {
    static func sheets(_ options: NumbersShowOptions) throws -> [NumbersSheetSnapshot] {
        let snapshot = try AppleNumbers.snapshot(at: options.document)
        let sheets = snapshot.sheets
            .filter { options.sheet == nil || $0.name.localizedCaseInsensitiveCompare(options.sheet!) == .orderedSame }
            .map { sheet in
                NumbersSheetSnapshot(
                    index: sheet.index,
                    name: sheet.name,
                    tables: sheet.tables.filter {
                        options.table == nil || $0.name.localizedCaseInsensitiveCompare(options.table!) == .orderedSame
                    }
                )
            }
            .filter { !$0.tables.isEmpty }

        guard !sheets.isEmpty else {
            throw CLIFailure.notFound("Sheet or table")
        }
        return sheets
    }

    static func print(_ sheets: [NumbersSheetSnapshot]) {
        var first = true
        for sheet in sheets {
            for table in sheet.tables {
                if !first { Swift.print("") }
                first = false
                Swift.print("\(sheet.name) › \(table.name)  (\(table.rowCount) × \(table.columnCount))")

                let rows = table.rows.map { row in
                    (0..<table.columnCount).map { column in
                        row.cells.first { $0.column == column + 1 }.map(text) ?? ""
                    }
                }
                guard let header = rows.first else { continue }
                printTable(header, Array(rows.dropFirst()))
            }
        }
    }

    static func print(_ schema: NumbersSchema) {
        for model in schema.models {
            Swift.print("\(model.name)  (\(model.source))")
            printTable(
                ["FIELD", "TYPE", "OPTIONAL", "DISTINCT"],
                model.fields.map {
                    [$0.sourceName ?? "\($0.source)", "\($0.type)", $0.optional ? "yes" : "", "\($0.distinctCount)/\($0.nonEmptyCount)"]
                }
            )
            Swift.print("")
        }
        for relationship in schema.relationships {
            Swift.print("relationship  \(relationship)")
        }
    }

    /// What Numbers shows, or the value when it has no display text.
    static func text(_ cell: NumbersCellSnapshot) -> String {
        if let formatted = cell.formatted {
            return formatted
        }
        switch cell.value {
        case .empty, .error:
            return ""
        case .text(let text):
            return text
        case .number(let number):
            return "\(number)"
        case .boolean(let value):
            return value ? "true" : "false"
        case .date(let date):
            return CLIDates.display(date, withTime: true)
        }
    }
}

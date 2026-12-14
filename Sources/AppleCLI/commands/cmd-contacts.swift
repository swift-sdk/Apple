import Arguments

/// `apple contacts …`
enum ContactsCommand: ArgumentCommand {
    static let name = "contacts"

    static let children: [ArgumentCommandType] = [
        Search.self,
        Email.self,
        Accounts.self,
        Add.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [about("Contacts, across every account this Mac syncs (iCloud, Google over CardDAV, Exchange).")]
    }

    enum Search: BoundArgumentCommand {
        typealias Options = ContactSearchOptions
        static let name = "search"
        static let aliases = ["find"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("Find contacts by name.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await ContactsRunner.search(options)
        }
    }

    enum Email: BoundArgumentCommand {
        typealias Options = ContactEmailOptions
        static let name = "email"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Find contacts with this email address.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await ContactsRunner.email(options)
        }
    }

    enum Accounts: BoundArgumentCommand {
        typealias Options = OutputOptions
        static let name = "accounts"

        static func components() throws -> [CommandComponentLowerable] {
            try described("List contact accounts.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await ContactsRunner.accounts(options)
        }
    }

    enum Add: ParsedArgumentCommand {
        typealias Options = ContactAddOptions
        static let name = "add"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Add a contact.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try await ContactsRunner.add(options)
        }
    }
}

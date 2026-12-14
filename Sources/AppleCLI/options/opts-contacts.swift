import AppleContacts
import Arguments

struct ContactSearchOptions: Sendable, ArgumentGroup {
    @Args("name", help: "Part of a name or organization; quoting is optional.")
    var name: [String]

    @Opt("limit", default: 25, help: "At most this many contacts.")
    var limit: Int

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct ContactEmailOptions: Sendable, ArgumentGroup {
    @Arg("address", help: "Email address.", default: "")
    var address: String

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct ContactAddOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let creation: ContactCreation
    let output: OutputOptions

    init(arguments: Payload) throws {
        guard arguments.given != nil || arguments.family != nil || arguments.organization != nil else {
            throw CLIFailure.missing("--given, --family or --org")
        }
        self.creation = ContactCreation(
            givenName: arguments.given ?? "",
            familyName: arguments.family ?? "",
            organization: arguments.organization,
            emails: arguments.emails.map(Self.labeled),
            phones: arguments.phones.map(Self.labeled),
            accountIdentifier: arguments.account,
            groupName: arguments.group
        )
        self.output = arguments.output
    }

    /// `work=ada@example.com` carries a label; a bare value has none.
    static func labeled(_ text: String) -> ContactLabeledValue {
        guard let separator = text.firstIndex(of: "="), separator != text.startIndex else {
            return ContactLabeledValue(value: text)
        }
        return ContactLabeledValue(
            label: String(text[..<separator]),
            value: String(text[text.index(after: separator)...])
        )
    }

    struct Payload: ArgumentGroup {
        @Opt("given", short: "g", help: "Given name.")
        var given: String?

        @Opt("family", short: "f", help: "Family name.")
        var family: String?

        @Opt("org", help: "Organization.")
        var organization: String?

        @Opts("email", short: "e", help: "Email, optionally labelled (work=…); repeatable.")
        var emails: [String]

        @Opts("phone", short: "p", help: "Phone, optionally labelled (mobile=…); repeatable.")
        var phones: [String]

        @Opt("account", help: "Account identifier (see `apple contacts accounts`).")
        var account: String?

        @Opt("group", help: "Add to this group.")
        var group: String?

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

import AppleContacts

enum ContactsRunner {
    static func search(_ options: ContactSearchOptions) async throws {
        guard let name = joined(options.name) else {
            throw CLIFailure.missing("a name")
        }
        let contacts = try await CLIAccess.contacts().contacts(matchingName: name, limit: options.limit)
        try options.output.emit(contacts) { printContacts(contacts) }
    }

    static func email(_ options: ContactEmailOptions) async throws {
        guard !options.address.isEmpty else {
            throw CLIFailure.missing("an email address")
        }
        let contacts = try await CLIAccess.contacts().contacts(withEmail: options.address)
        try options.output.emit(contacts) { printContacts(contacts) }
    }

    static func accounts(_ output: OutputOptions) async throws {
        let accounts = try await CLIAccess.contacts().accounts()
        try output.emit(accounts) {
            printTable(
                ["ACCOUNT", "KIND", "DEFAULT", "IDENTIFIER"],
                accounts.map { [$0.name, $0.kind.rawValue, $0.isDefault ? "yes" : "", $0.identifier] }
            )
        }
    }

    static func add(_ options: ContactAddOptions) async throws {
        let contact = try await CLIAccess.contacts().createContact(options.creation)
        try options.output.emit(contact) {
            print("Added \(name(contact))  \(contact.identifier)")
        }
    }
}

private extension ContactsRunner {
    static func name(_ contact: ContactItem) -> String {
        let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        return full.isEmpty ? (contact.organization ?? "-") : full
    }

    static func printContacts(_ contacts: [ContactItem]) {
        guard !contacts.isEmpty else {
            print("No contacts.")
            return
        }
        printTable(
            ["NAME", "ORGANIZATION", "EMAIL", "PHONE"],
            contacts.map { contact in
                [
                    name(contact),
                    contact.organization ?? "",
                    contact.emails.map(\.value).joined(separator: ", "),
                    contact.phones.map(\.value).joined(separator: ", "),
                ]
            }
        )
    }
}

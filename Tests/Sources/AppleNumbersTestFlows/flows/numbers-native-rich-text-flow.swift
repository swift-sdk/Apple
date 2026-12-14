@_spi(Testing) import AppleNumbers
import Foundation
import TestFlows
import ZIPFoundation

extension AppleNumbersFlowSuite {
    static var numbersNativeRichTextFlow:
        TestFlow
    {
        TestFlow(
            "numbers-native-rich-text",
            tags: [
                "numbers",
                "native",
                "snapshot",
                "integration",
                "rich-text",
            ]
        ) {
            Step(
                "rich-text cells (BNC type 9) decode to their plain text"
            ) {
                let directory =
                    try numbersTestFixtureDirectory(
                        prefix:
                            "RichText"
                    )

                defer {
                    try? FileManager.default
                        .removeItem(
                            at:
                                directory
                        )
                }

                let workbookURL =
                    directory
                        .appendingPathComponent(
                            "Rich-Text-Source.xlsx"
                        )

                let documentURL =
                    directory
                        .appendingPathComponent(
                            "Rich-Text-Probe.numbers"
                        )

                try createRichTextWorkbook(
                    at:
                        workbookURL
                )

                try createNumbersRichTextFixture(
                    from:
                        workbookURL,
                    at:
                        documentURL
                )

                let storage =
                    try NumbersPackageReader.storageProfile(
                        at:
                            documentURL
                    )

                let richTextRecordCount =
                    storage.tables
                        .flatMap {
                            $0.tiles
                        }
                        .flatMap {
                            $0.rows
                        }
                        .flatMap {
                            $0.records
                        }
                        .filter {
                            $0.type == 9
                        }
                        .count

                try Expect.true(
                    richTextRecordCount >= 3,
                    "native-rich-text.fixture-has-type-9-cells"
                )

                let canonical =
                    try AppleNumbers.snapshot(
                        at:
                            documentURL
                    )

                let native =
                    try NumbersPackageReader.nativeSnapshot(
                        at:
                            documentURL
                    )

                guard
                    let table =
                        native.sheets.first?
                            .tables
                            .first
                else {
                    throw AppleNumbersError
                        .invalidSnapshotTransport(
                            "rich-text fixture has no table"
                        )
                }

                let column =
                    table.rows.map {
                        $0.cells.first?.value
                    }

                let expected:
                    [NumbersCellValue?] = [
                        .text(
                            "label"
                        ),
                        .text(
                            "plain"
                        ),
                        .text(
                            "plain then bold tail"
                        ),
                        .text(
                            "first line\nsecond line\nthird italic"
                        ),
                        .text(
                            "emoji \u{1F415} ok"
                        ),
                        .text(
                            "visit example"
                        ),
                        .text(
                            "para one\npara two"
                        ),
                    ]

                try Expect.equal(
                    Array(
                        column.prefix(
                            expected.count
                        )
                    ),
                    expected,
                    "native-rich-text.values"
                )

                try Expect.equal(
                    native.sheets.map {
                        $0.tables.map {
                            $0.rows.map {
                                $0.cells.map(
                                    \.value
                                )
                            }
                        }
                    },
                    canonical.sheets.map {
                        $0.tables.map {
                            $0.rows.map {
                                $0.cells.map(
                                    \.value
                                )
                            }
                        }
                    },
                    "native-rich-text.value-parity-with-numbers"
                )

                print(
                    "SWIFT NATIVE RICH TEXT"
                )

                print(
                    "  type-9 records: "
                    + String(
                        richTextRecordCount
                    )
                )

                print(
                    "  value parity with Numbers: true"
                )

                print(
                    "END SWIFT NATIVE RICH TEXT"
                )
            }
        }
    }
}

/// An OOXML workbook whose shared strings carry mixed runs (bold, italic),
/// embedded line breaks, an emoji and a hyperlink: Numbers imports these as
/// rich-text cells, which plain AppleScript `set value` cannot create.
private func createRichTextWorkbook(
    at workbookURL: URL
) throws {
    let parts: [(String, String)] = [
        (
            "[Content_Types].xml",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>
            """#
        ),
        (
            "_rels/.rels",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
            """#
        ),
        (
            "xl/workbook.xml",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Rich" sheetId="1" r:id="rId1"/></sheets></workbook>
            """#
        ),
        (
            "xl/_rels/workbook.xml.rels",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>
            """#
        ),
        (
            "xl/sharedStrings.xml",
            """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="6" uniqueCount="6">\
            <si><t>label</t></si>\
            <si><t>plain</t></si>\
            <si><r><t xml:space="preserve">plain then </t></r><r><rPr><b/></rPr><t>bold</t></r><r><t xml:space="preserve"> tail</t></r></si>\
            <si><r><t xml:space="preserve">first line\nsecond line</t></r><r><rPr><i/></rPr><t xml:space="preserve">\nthird italic</t></r></si>\
            <si><r><rPr><b/></rPr><t xml:space="preserve">emoji \u{1F415} </t></r><r><t>ok</t></r></si>\
            <si><t>visit example</t></si>\
            </sst>
            """
        ),
        (
            "xl/worksheets/sheet1.xml",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row><row r="2"><c r="A2" t="s"><v>1</v></c></row><row r="3"><c r="A3" t="s"><v>2</v></c></row><row r="4"><c r="A4" t="s"><v>3</v></c></row><row r="5"><c r="A5" t="s"><v>4</v></c></row><row r="6"><c r="A6" t="s"><v>5</v></c></row></sheetData><hyperlinks><hyperlink ref="A6" r:id="rId1"/></hyperlinks></worksheet>
            """#
        ),
        (
            "xl/worksheets/_rels/sheet1.xml.rels",
            #"""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com/" TargetMode="External"/></Relationships>
            """#
        ),
    ]

    let archive =
        try Archive(
            url:
                workbookURL,
            accessMode:
                .create
        )

    for (path, text) in parts {
        let data =
            Data(
                text.utf8
            )

        try archive.addEntry(
            with:
                path,
            type:
                .file,
            uncompressedSize:
                Int64(
                    data.count
                ),
            compressionMethod:
                .deflate,
            provider: {
                position,
                size in

                data.subdata(
                    in:
                        Int(position)
                        ..<
                        Int(position) + size
                )
            }
        )
    }
}

private func createNumbersRichTextFixture(
    from workbookURL: URL,
    at documentURL: URL
) throws {
    let script = #"""
on run argv
    if (count of argv) is not 2 then
        error "Expected source workbook and destination path"
    end if

    set sourceFile to POSIX file (item 1 of argv)
    set destinationFile to POSIX file (item 2 of argv)

    tell application "Numbers"
        set fixtureDocument to open sourceFile

        tell fixtureDocument
            tell table 1 of sheet 1
                set value of cell 1 of row 7 to "para one" & linefeed & "para two"
            end tell
        end tell

        save fixtureDocument in destinationFile
        close fixtureDocument saving no
    end tell
end run
"""#

    let process =
        Process()

    let standardInput =
        Pipe()

    let standardError =
        Pipe()

    process.executableURL =
        URL(
            fileURLWithPath:
                "/usr/bin/osascript"
        )

    process.arguments = [
        "-",
        workbookURL.path,
        documentURL.path,
    ]

    process.standardInput =
        standardInput

    process.standardError =
        standardError

    try process.run()

    standardInput.fileHandleForWriting.write(
        Data(
            script.utf8
        )
    )

    try standardInput.fileHandleForWriting.close()

    process.waitUntilExit()

    let errorData =
        standardError.fileHandleForReading
            .readDataToEndOfFile()

    guard process.terminationStatus == 0 else {
        throw AppleNumbersError.scriptFailed(
            status:
                process.terminationStatus,
            stderr:
                String(
                    data:
                        errorData,
                    encoding:
                        .utf8
                )
                ?? ""
        )
    }
}

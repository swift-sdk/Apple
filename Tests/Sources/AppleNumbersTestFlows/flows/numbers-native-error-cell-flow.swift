@_spi(Testing) import AppleNumbers
import Foundation
import TestFlows

extension AppleNumbersFlowSuite {
    static var numbersNativeErrorCellFlow:
        TestFlow
    {
        TestFlow(
            "numbers-native-error-cell",
            tags: [
                "numbers",
                "native",
                "snapshot",
                "integration",
                "error-cell",
            ]
        ) {
            Step(
                "formula-error cells (BNC type 8) decode to .error, which Numbers reports as missing value"
            ) {
                let directory =
                    try numbersTestFixtureDirectory(
                        prefix:
                            "ErrorCell"
                    )

                defer {
                    try? FileManager.default
                        .removeItem(
                            at:
                                directory
                        )
                }

                let documentURL =
                    directory
                        .appendingPathComponent(
                            "Error-Cell-Probe.numbers"
                        )

                try createNumbersErrorCellFixture(
                    at:
                        documentURL
                )

                let storage =
                    try NumbersPackageReader.storageProfile(
                        at:
                            documentURL
                    )

                let errorRecordCount =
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
                            $0.type == 8
                        }
                        .count

                try Expect.equal(
                    errorRecordCount,
                    4,
                    "native-error-cell.fixture-has-type-8-cells"
                )

                let canonical =
                    try AppleNumbers.snapshot(
                        at:
                            documentURL
                    )

                // The formula decompiler doesn't cover these operators yet
                // (formula text only); values and formats stay strict.
                let fallbacks =
                    FallbackRecorder()

                let native =
                    try NumbersPackageReader.nativeSnapshot(
                        at:
                            documentURL,
                        options:
                            .init(
                                presentation:
                                    .valuesFirst(
                                        report: {
                                            fallbacks.add(
                                                $0
                                            )
                                        }
                                    )
                            )
                    )

                try Expect.true(
                    fallbacks.entries.allSatisfy {
                        $0.stage == .formula
                    },
                    "native-error-cell.only-formula-text-falls-back"
                )

                guard
                    let table =
                        native.sheets.first?
                            .tables
                            .first
                else {
                    throw AppleNumbersError
                        .invalidSnapshotTransport(
                            "error-cell fixture has no table"
                        )
                }

                let column =
                    table.rows
                        .prefix(
                            5
                        )
                        .map {
                            $0.cells[1].value
                        }

                let expected:
                    [NumbersCellValue] = [
                        .error,
                        .error,
                        .error,
                        .error,
                        .number(
                            2
                        ),
                    ]

                try Expect.equal(
                    column,
                    expected,
                    "native-error-cell.values"
                )

                try Expect.equal(
                    table.rows
                        .prefix(
                            4
                        )
                        .map {
                            $0.cells[1].formatted
                        },
                    [
                        nil,
                        nil,
                        nil,
                        nil,
                    ],
                    "native-error-cell.no-formatted-value"
                )

                try Expect.equal(
                    table.rows
                        .prefix(
                            5
                        )
                        .map {
                            $0.cells[1].format
                        },
                    canonical.sheets[0].tables[0].rows
                        .prefix(
                            5
                        )
                        .map {
                            $0.cells[1].format
                        },
                    "native-error-cell.format-parity-with-numbers"
                )

                // Numbers' scripting cannot tell an error from an empty
                // cell; everything else must match exactly.
                func scriptable(
                    _ snapshot: NumbersSnapshot
                ) -> [[[[NumbersCellValue]]]] {
                    snapshot.sheets.map {
                        $0.tables.map {
                            $0.rows.map {
                                $0.cells.map {
                                    $0.value == .error
                                        ? .empty
                                        : $0.value
                                }
                            }
                        }
                    }
                }

                try Expect.equal(
                    scriptable(
                        native
                    ),
                    scriptable(
                        canonical
                    ),
                    "native-error-cell.value-parity-with-numbers"
                )

                print(
                    "SWIFT NATIVE ERROR CELL"
                )

                print(
                    "  type-8 records: "
                    + String(
                        errorRecordCount
                    )
                )

                print(
                    "  value parity with Numbers (error as missing value): true"
                )

                print(
                    "END SWIFT NATIVE ERROR CELL"
                )
            }
        }
    }
}

/// Column B holds four formulas that fail in different ways (division by
/// zero, lookup miss, type mismatch, invalid argument) and one that works.
private func createNumbersErrorCellFixture(
    at documentURL: URL
) throws {
    let script = #"""
on run argv
    if (count of argv) is not 1 then
        error "Expected destination path"
    end if

    set destinationFile to POSIX file (item 1 of argv)

    tell application "Numbers"
        set fixtureDocument to make new document

        tell table 1 of sheet 1 of fixtureDocument
            set value of cell 1 of row 1 to 1
            set value of cell 1 of row 2 to 0
            set value of cell 2 of row 1 to "=A1/A2"
            set value of cell 2 of row 2 to "=VLOOKUP(\"zz\",A1:A2,1,FALSE)"
            set value of cell 2 of row 3 to "=A1+\"abc\""
            set value of cell 2 of row 4 to "=SQRT(-1)"
            set value of cell 2 of row 5 to "=A1*2"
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

    guard process.terminationStatus == 0 else {
        let stderr =
            String(
                decoding:
                    standardError
                        .fileHandleForReading
                        .readDataToEndOfFile(),
                as:
                    UTF8.self
            )

        throw AppleNumbersError.scriptFailed(
            status:
                process.terminationStatus,
            stderr:
                stderr
        )
    }
}

private final class FallbackRecorder:
    @unchecked Sendable
{
    private let lock =
        NSLock()

    private var stored:
        [NumbersPresentationFallback] = []

    var entries:
        [NumbersPresentationFallback]
    {
        lock.lock()
        defer {
            lock.unlock()
        }

        return stored
    }

    func add(
        _ entry: NumbersPresentationFallback
    ) {
        lock.lock()
        stored.append(
            entry
        )
        lock.unlock()
    }
}

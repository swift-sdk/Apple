import Foundation
import TestFlows

enum AppleNumbersFlowSuite {
    static var suite: TestSuite { TestSuite("apple-numbers", title: "AppleNumbers flow tests", tests: flows) }

    static var flows: [Test] {
        var result: [Test] = [
            numbersSchemaInferenceFlow,
            numbersIWAFoundationFlow,
            numbersNativeTileStorageFlow,
            numbersNativeSnapshotFlow,
            numbersNativeFormatMatrixFlow,
            numbersNativeBNCFormatSelectionFlow,
            numbersNativeRowPlacementFlow,
            numbersNativeWideOffsetFlow,
            numbersNativeComprehensiveSnapshotFlow,
            numbersNativeRichTextFlow,
            numbersNativeErrorCellFlow,
        ]

        if let python =
            ProcessInfo.processInfo
                .environment[
                    "APPLE_NUMBERS_ORACLE_PYTHON"
                ],
            !python.isEmpty
        {
            result.append(
                numbersDirectPackageOracleFlow
            )
        }

        return result
    }
}

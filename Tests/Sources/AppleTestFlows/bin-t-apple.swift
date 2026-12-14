import TestFlows

@main
enum AppleTestFlowsMain {
    static func main() async {
        await TestFlowCLI.run(
            suite: AppleFlowSuite.self
        )
    }
}

enum AppleFlowSuite:
    TestFlowRegistry
{
    static let title = "Apple flow tests"

    static var flows: [TestFlow] {
        [
            appleDateValueFlow,
            appleDateExpressionFlow,
            appleDurationFlow,
        ]
    }
}

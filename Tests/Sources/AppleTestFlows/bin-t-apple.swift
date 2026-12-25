import TestFlows

@main
enum AppleTestFlowsMain {
    static func main() async {
        await TestFlowCLI.run(AppleFlowSuite.suite)
    }
}

enum AppleFlowSuite {
    static var suite: TestSuite { TestSuite("apple", title: "Apple flow tests", tests: flows) }

    static var flows: [Test] {
        [
            appleDateValueFlow,
            appleDateExpressionFlow,
            appleDurationFlow,
        ]
    }
}

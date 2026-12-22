import Testing

@testable import FolioImport

@Suite struct BatchErrorsTests {
    private func errors(_ count: Int, _ name: String) -> BatchErrors {
        var errors = BatchErrors()
        for number in 0..<count { errors.add("\(name) \(number)") }
        return errors
    }

    @Test func everyErrorCountsAndTheFirstMessagesAreKept() {
        #expect(errors(0, "a").text == nil)
        let many = errors(60, "a")
        #expect(many.count == 60)
        #expect(many.messages == (0..<50).map { "a \($0)" })
        #expect(many.text?.contains("60") == true)
    }

    @Test func addingAnotherRunKeepsTheCountAndTheLimit() {
        var sum = errors(30, "a")
        sum.add(errors(60, "b"))
        #expect(sum.count == 90)
        #expect(sum.messages == (0..<30).map { "a \($0)" } + (0..<20).map { "b \($0)" })
        sum.add(errors(1, "c"))
        #expect(sum.count == 91)
        #expect(sum.messages.count == 50)
    }
}

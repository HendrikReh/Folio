import Testing
@testable import Folio

@Suite @MainActor struct OutputJobTests {
    @Test func progressIsShownOnlyWhileTheJobRuns() async throws {
        let job = OutputJob()
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        job.start("Start", cancelled: OutputNote(text: "Cancelled"), finished: { end.finish() }) { report in
            report("1 of 2")
            for await _ in gate {}
            return OutputNote(text: "Done", details: ["a.jpg"])
        }
        #expect(job.note == OutputNote(text: "Start", isRunning: true))
        try await waitUntil { job.note?.text == "1 of 2" }
        #expect(job.note == OutputNote(text: "1 of 2", isRunning: true))

        // A second job does not start, and does not touch the first.
        job.start("Other", cancelled: OutputNote(text: "Cancelled")) { _ in OutputNote(text: "Other") }
        #expect(job.note?.text == "1 of 2")

        open.finish()
        for await _ in ends {}
        #expect(!job.running)
        #expect(job.note == OutputNote(text: "Done", details: ["a.jpg"]))
    }

    @Test func aReportThatArrivesLateDoesNotReplaceTheResult() async {
        let job = OutputJob()
        let (ends, end) = AsyncStream.makeStream(of: (@Sendable (String) -> Void).self)
        job.start("Start", cancelled: OutputNote(text: "Cancelled")) { report in
            end.yield(report)
            end.finish()
            return OutputNote(text: "Done")
        }
        var late: (@Sendable (String) -> Void)?
        for await report in ends { late = report }
        while job.running { await Task.yield() }
        late?("1 of 2")
        for _ in 0..<20 { await Task.yield() }
        #expect(job.note == OutputNote(text: "Done"))
        let (gate, resume) = AsyncStream.makeStream(of: Void.self)
        job.start("Next", cancelled: OutputNote(text: "Cancelled")) { _ in
            for await _ in gate {}
            return OutputNote(text: "Complete")
        }
        late?("Old progress")
        for _ in 0..<20 { await Task.yield() }
        #expect(job.note == OutputNote(text: "Next", isRunning: true))
        resume.finish()
        while job.running { await Task.yield() }
    }
}

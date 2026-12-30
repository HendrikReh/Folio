import Testing

/// Looks again and again until `ready`. The limit is there for what never comes: a
/// busy Mac takes many times as long as an idle one, and a wait that succeeds costs no
/// more for it. `state` says in the failure how far things had got.
@MainActor func waitUntil(
    limit: Duration = .seconds(60), interval: Duration = .milliseconds(10), state: @autoclosure () -> String = "",
    sourceLocation: SourceLocation = #_sourceLocation, _ ready: () -> Bool
) async throws {
    let end = ContinuousClock.now + limit
    while !ready(), ContinuousClock.now < end { try await Task.sleep(for: interval) }
    try #require(ready(), "not so after \(limit). \(state())", sourceLocation: sourceLocation)
}

import AppKit
import FolioCatalog
import SwiftUI
import Testing
@testable import Folio

extension InteractionTests {
    func inWindowDuringImport(_ measure: (AppModel, Catalog, NSView, Double) async throws -> Void) async throws {
        try await duringImport { model, catalog, baseline in
            _ = NSApplication.shared
            let suite = UUID().uuidString
            let prefs = try #require(UserDefaults(suiteName: suite))
            defer { prefs.removePersistentDomain(forName: suite) }
            let content = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 806),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.contentView = content
            defer { window.contentView = nil }

            content.layoutSubtreeIfNeeded()
            try await measure(model, catalog, content, baseline)
        }
    }

    enum Action: CaseIterable {
        case rating, navigation, filter
    }

    @Test(.timeLimit(.minutes(5)), arguments: Action.allCases)
    func gridResponseDuringImport(_ action: Action) async throws {
        var times = InteractionTimes()
        try await inWindowDuringImport { model, _, content, baseline in
            @MainActor func grid(in view: NSView) -> GridCollectionView? {
                if let grid = view as? GridCollectionView, !grid.filmstrip { return grid }
                for child in view.subviews {
                    if let found = grid(in: child) { return found }
                }
                return nil
            }
            let first = try #require(model.items.first)
            model.select([first.id], clicked: first.id)
            let zero = IndexPath(item: 0, section: 0)
            try await waitUntil {
                content.layoutSubtreeIfNeeded()
                return grid(in: content)?.selectionIndexPaths == [zero]
            }
            let view = try #require(grid(in: content))
            @MainActor func visibleCell(_ index: IndexPath) -> NSView? {
                content.layoutSubtreeIfNeeded()
                guard let cell = view.item(at: index), view.visibleRect.intersects(cell.view.frame) else { return nil }
                return cell.view
            }
            try await waitUntil { visibleCell(zero)?.toolTip == first.fileName }

            let load = try InteractionLoad()
            for i in Self.trials {
                // Check the view owned by SwiftUI. Reconfiguring the coordinator
                // here would bypass the delivery time we want to measure.
                let start: ContinuousClock.Instant
                let trace = InteractionTrace()
                switch action {
                case .rating:
                    let rating = model.items[0].rating == 5 ? 4 : 5
                    let badge = RatingText.badge(rating: rating, flag: first.flag, isEdited: first.isEdited)
                    start = .now
                    trace.measure { model.perform(.rate(rating)) }
                    try await waitUntil(interval: .milliseconds(1), state: "badge \(badge)") {
                        guard model.items.first?.rating == rating, let cell = visibleCell(zero) else { return false }
                        return cell.toolTip == first.fileName
                            && cell.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == badge }
                    }
                case .navigation:
                    let next = i.isMultiple(of: 2)
                    let path = IndexPath(item: next ? 1 : 0, section: 0)
                    let target = model.items[path.item]
                    start = .now
                    model.perform(next ? .next : .previous)
                    trace.mark(.selected)
                    try await waitUntil(interval: .milliseconds(1), state: "selection \(path)") {
                        model.focusedID == target.id && visibleCell(path)?.toolTip == target.fileName
                            && view.selectionIndexPaths == [path]
                    }
                case .filter:
                    let narrow = i.isMultiple(of: 2)
                    start = .now
                    trace.measure { model.filter.minimumRating = narrow ? 5 : 0 }
                    try await waitUntil(interval: .milliseconds(1), state: "five stars only \(narrow)") {
                        guard model.library.isCurrent, let row = model.items.first,
                            narrow ? row.rating == 5 : row.id == first.id,
                            visibleCell(zero)?.toolTip == row.fileName else { return false }
                        return view.numberOfItems(inSection: 0) == model.items.count
                    }
                }
                let end = ContinuousClock.now
                times.record(end - start)
                let stages: [InteractionStage] = switch action {
                case .rating: InteractionTrace.rating
                case .filter: InteractionTrace.grid
                case .navigation: [.selected]
                }
                try trace.report("window.\(action)", trial: i, from: start, to: end, through: stages)
            }
            try load.report("window.\(action)", baseline: baseline)
        }
        try times.report("window.\(action)")
    }
}

import SwiftUI

/// A `List` whose table never looks up a row height from within another look-up.
///
/// SwiftUI lets NSTableView estimate the row heights of every list. The table then reads
/// them in batches of at most 200 neighbouring rows and resizes itself after each batch, for
/// which it needs the first and the last row. If it has not read the last one yet, it does so
/// from within the first look-up. AppKit logs "reentrant operation in its NSTableView
/// delegate" and announces an assertion failure for the future (seen in macOS 27.3). That
/// happens when a list starts with more than 200 rows, and when rows come in at its end and
/// elsewhere at once.
///
/// So this list starts with one empty row, and that stays the last one: its height is known
/// before any other row comes in.
struct SteadyList<Selection: Hashable, Rows: View>: View {
    let selection: Binding<Selection?>?
    @ViewBuilder let rows: () -> Rows
    @State private var hasLastRow = false

    var body: some View {
        List(selection: selection) {
            if hasLastRow { rows() }
            Color.clear.frame(height: 0)
                .accessibilityHidden(true)
                .sectionHeadingRow()
        }
        .onAppear { hasLastRow = true }
    }
}

extension SteadyList where Selection == Never {
    /// A list without a choice.
    init(@ViewBuilder rows: @escaping () -> Rows) {
        self.init(selection: nil, rows: rows)
    }
}

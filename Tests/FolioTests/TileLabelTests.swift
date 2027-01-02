import AppKit
import FolioCatalog
import FolioCore
import Foundation
import Testing
@testable import Folio

@Suite(.serialized) @MainActor struct TileLabelTests {
    /// Photos for a grid, each with stars, a flag, a colour and a stack.
    private func photos(_ count: Int) throws -> [GridPhoto] {
        let rows: [[String: Any]] = (1...count).map { n in
            ["id": n, "uuid": "tile-\(n)", "rating": 3, "flag": PhotoFlag.picked.rawValue,
             "colorLabel": PhotoColor.red.rawValue, "fileName": "IMG_\(1000 + n).CR3", "stackId": n, "stackCount": 2,
             "isStackCover": true, "isEdited": true]
        }
        return try JSONDecoder().decode([GridPhoto].self, from: JSONSerialization.data(withJSONObject: rows))
    }

    /// With `NSTextField`, every label of every tile was drawn again for each frame.
    @Test func scrollingToNewRowsDrawsNoTileAgain() async throws {
        let root = temporaryCatalogRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 140, height: 140)
        layout.minimumInteritemSpacing = 1
        layout.minimumLineSpacing = 1
        let grid = GridCollectionView()
        grid.collectionViewLayout = layout
        grid.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)
        let coordinator = ThumbnailGrid.Coordinator()
        grid.dataSource = coordinator
        coordinator.collectionView = grid
        _ = NSApplication.shared
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 720, height: 600))
        scroll.documentView = grid
        let window = NSWindow(contentRect: scroll.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.contentView = scroll
        window.orderBack(nil)
        defer { window.contentView = nil; window.close() }
        coordinator.update(snapshot: GridSnapshot(try photos(400)), previews: PreviewStore(root: root),
                           thumbnailGeneration: 0)

        /// The views on a tile that are to be drawn anew.
        func waiting(_ view: NSView) -> [String] {
            (view.layer?.needsDisplay() == true ? ["\(type(of: view))"] : []) + view.subviews.flatMap(waiting)
        }
        func tiles() -> [NSView] {
            grid.visibleItems().map(\.view).filter { grid.visibleRect.contains($0.frame) }
        }
        let clip = scroll.contentView
        clip.scroll(to: NSPoint(x: 0, y: 1000))
        for step in 1...5 {
            try await waitUntil { tiles().count >= 15 && tiles().flatMap(waiting).isEmpty }
            let before = tiles()
            clip.scroll(to: NSPoint(x: 0, y: 1000 + CGFloat(step) * 40))
            let stayed = before.filter { grid.visibleRect.contains($0.frame) }
            #expect(stayed.count >= 10)
            #expect(stayed.flatMap(waiting).isEmpty)
        }
    }

    @Test(arguments: ["IMG_0001.CR3", "", "⚑ ★★★★★ ◐", "äöü_a_file_name_that_is_far_too_long_for_a_tile.CR3"])
    func measuresAndReadsLikeATextField(_ text: String) throws {
        let field = NSTextField(labelWithString: text)
        let label = TileLabel()
        label.stringValue = text
        for font in [NSFont.systemFont(ofSize: 10), .systemFont(ofSize: 10, weight: .medium)] {
            field.font = font
            label.font = font
            #expect(label.intrinsicContentSize == field.intrinsicContentSize)
        }
        let (insets, wanted) = (label.alignmentRectInsets, field.alignmentRectInsets)
        #expect(insets.left == wanted.left && insets.right == wanted.right)
        #expect(insets.top == wanted.top && insets.bottom == wanted.bottom)

        // VoiceOver finds the cell of a text field, but the view itself here.
        let cell = try #require(field.cell)
        #expect(label.isAccessibilityElement() && cell.isAccessibilityElement())
        #expect(label.accessibilityRole() == cell.accessibilityRole())
        #expect(label.accessibilityValue() as? String == cell.accessibilityValue() as? String)
        label.setAccessibilityLabel("Rating 3 out of 5")
        #expect(label.accessibilityLabel() == "Rating 3 out of 5")
    }

    @Test func drawsAgainOnlyWhenSomethingChanges() throws {
        let label = TileLabel()
        label.font = .systemFont(ofSize: 10)
        label.textColor = .white
        label.stringValue = "★★★"
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 60, height: 13), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = label
        defer { window.contentView = nil; window.close() }
        let layer = try #require(label.layer)
        func picture() -> CFTypeRef? {
            layer.displayIfNeeded()
            return layer.contents as CFTypeRef?
        }
        let first = try #require(picture())
        label.stringValue = "★★★"
        label.textColor = .white
        #expect(!layer.needsDisplay() && picture() === first)
        label.stringValue = "★★★★"
        let second = try #require(picture())
        #expect(second !== first)
        label.textColor = .black
        #expect(picture() !== second)
        // The tile size slider and a change between light and dark also need a new picture.
        label.textColor = .labelColor
        window.appearance = NSAppearance(named: .aqua)
        let light = try #require(picture())
        window.appearance = NSAppearance(named: .darkAqua)
        let dark = try #require(picture())
        #expect(dark !== light)
        window.setContentSize(NSSize(width: 90, height: 13))
        let wide = try #require(picture())
        #expect(wide !== dark && (wide as! CGImage).width > (dark as! CGImage).width)
        // Most photos have no stars. They need no picture.
        label.stringValue = ""
        #expect(picture() == nil)
    }
}

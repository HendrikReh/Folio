import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import ImageIO
import SwiftUI

/// The thumbnail grid, built on `NSCollectionView` so it stays smooth with 100,000+ items.
struct ThumbnailGrid: NSViewRepresentable {
    let snapshot: GridSnapshot
    let previews: PreviewStore?
    /// Changes when thumbnails were written anew under their old names.
    var thumbnailGeneration = 0
    /// The selection the model holds. The grid shows it and reports changes back.
    let selection: Set<Int64>
    let focusedID: Int64?
    /// False while the loupe covers the grid. Turning true hands the keyboard back.
    let isActive: Bool
    let onSelect: (_ selection: Set<Int64>, _ clicked: Int64?) -> Void
    let onCommand: (PhotoCommand) -> Void
    /// Builds the menu for a right-click on a photo.
    var contextMenu: () -> NSMenu? = { nil }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 160, height: 160)
        layout.minimumInteritemSpacing = 6
        layout.minimumLineSpacing = 6
        layout.sectionInset = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)

        let collectionView = GridCollectionView()
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.backgroundColors = [.underPageBackgroundColor]
        collectionView.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)
        collectionView.dataSource = context.coordinator
        collectionView.delegate = context.coordinator
        context.coordinator.collectionView = collectionView
        collectionView.onContextClick = { [weak coordinator = context.coordinator] indexPath in
            coordinator?.reportSelection(clicked: indexPath)
        }

        let scrollView = NSScrollView()
        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false

        scrollView.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.visibleSizeChanged(_:)),
            name: NSView.frameDidChangeNotification, object: scrollView.contentView
        )
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onSelect = onSelect
        coordinator.collectionView?.onCommand = onCommand
        coordinator.collectionView?.menuProvider = contextMenu
        coordinator.update(snapshot: snapshot, previews: previews, thumbnailGeneration: thumbnailGeneration)
        coordinator.apply(selection: selection, focusedID: focusedID)
        coordinator.setActive(isActive)
    }

    @MainActor
    final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        weak var collectionView: GridCollectionView?
        var onSelect: ((Set<Int64>, Int64?) -> Void)?

        private var snapshot = GridSnapshot()
        private var items: [GridPhoto] { snapshot.rows }
        private var previews: PreviewStore?
        private var thumbnailGeneration = 0
        private var indexByID: [Int64: Int] { snapshot.order.positions }
        /// The selection the collection view shows. Nil after a reload, which clears it.
        private var shownSelection: Set<Int64>?
        private var shownFocus: Int64?
        private var scrollsToFocusOnResize = false
        private var isActive = true

        func update(snapshot: GridSnapshot, previews: PreviewStore?, thumbnailGeneration: Int) {
            let hasNewThumbnails = thumbnailGeneration != self.thumbnailGeneration
            guard snapshot !== self.snapshot || previews != self.previews || hasNewThumbnails else { return }
            self.thumbnailGeneration = thumbnailGeneration
            let samePhotos = previews == self.previews && snapshot.order === self.snapshot.order
            let old = items
            self.snapshot = snapshot
            self.previews = previews

            if samePhotos {
                // Only ratings, flags, stacks or develop settings changed. Redrawing
                // the visible cells keeps the selection and the scroll position.
                refreshVisibleBadges(old: old, readingThumbnailsAgain: hasNewThumbnails)
            } else {
                collectionView?.reloadData()
                shownSelection = nil
            }
        }

        /// Makes the collection view show the model's selection, e.g. after the loupe
        /// moved to another photo.
        func apply(selection: Set<Int64>, focusedID: Int64?) {
            guard let collectionView else { return }
            if selection != shownSelection {
                shownSelection = selection
                collectionView.selectionIndexPaths = Set(
                    selection.compactMap { indexByID[$0] }.map { IndexPath(item: $0, section: 0) }
                )
            }
            // Scroll only when the focus moved. A reload alone, e.g. while an import
            // adds photos, must not pull the grid back to the focused photo.
            if focusedID != shownFocus {
                shownFocus = focusedID
                scrollToFocus()
            }
        }

        func setActive(_ active: Bool) {
            guard active != isActive else { return }
            isActive = active
            guard active, let collectionView else { return }
            collectionView.window?.makeFirstResponder(collectionView)
            // The grid shrinks when the filter bar and the timeline come back, which can
            // push the focused photo out of view. Scroll once that layout is done.
            scrollsToFocusOnResize = true
        }

        /// Called when the visible part of the grid changes size.
        @objc func visibleSizeChanged(_ notification: Notification) {
            guard scrollsToFocusOnResize, isActive else { return }
            scrollsToFocusOnResize = false
            scrollToFocus()
        }

        /// Scrolls just far enough to show the focused photo completely.
        private func scrollToFocus() {
            guard let collectionView, let shownFocus, let index = indexByID[shownFocus],
                let frame = collectionView.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
            else { return }
            collectionView.scrollToVisible(frame.insetBy(dx: 0, dy: -8))
        }

        private func refreshVisibleBadges(old: [GridPhoto], readingThumbnailsAgain: Bool) {
            guard let collectionView else { return }
            for indexPath in collectionView.indexPathsForVisibleItems() {
                guard indexPath.item < items.count,
                    let cell = collectionView.item(at: indexPath) as? ThumbnailItem
                else { continue }
                let item = items[indexPath.item]
                // A developed photo got a new thumbnail, or thumbnails were made again.
                if let previews, readingThumbnailsAgain || old[indexPath.item].renderStamp != item.renderStamp {
                    cell.configure(
                        thumbnailURL: previews.thumbnailURL(for: item.uuid), stamp: item.renderStamp,
                        toolTip: item.fileName, keepsImage: true)
                }
                cell.showBadges(rating: item.rating, flag: item.flag, isEdited: item.isEdited)
                cell.showStack(count: item.stackCount, isCover: item.isStackCover)
            }
        }

        func reportSelection(clicked: IndexPath?) {
            guard let collectionView else { return }
            let selection = Set(
                collectionView.selectionIndexPaths.compactMap { path in
                    path.item < items.count ? items[path.item].id : nil
                }
            )
            shownSelection = selection
            let clickedID = clicked.flatMap { $0.item < items.count ? items[$0.item].id : nil }
            onSelect?(selection, clickedID)
        }

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
            items.count
        }

        func collectionView(
            _ collectionView: NSCollectionView,
            itemForRepresentedObjectAt indexPath: IndexPath
        ) -> NSCollectionViewItem {
            let view = collectionView.makeItem(withIdentifier: ThumbnailItem.identifier, for: indexPath)
            if let cell = view as? ThumbnailItem, let previews {
                let item = items[indexPath.item]
                cell.configure(
                    thumbnailURL: previews.thumbnailURL(for: item.uuid), stamp: item.renderStamp, toolTip: item.fileName)
                cell.showBadges(rating: item.rating, flag: item.flag, isEdited: item.isEdited)
                cell.showStack(count: item.stackCount, isCover: item.isStackCover)
            }
            return view
        }

        func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
            reportSelection(clicked: indexPaths.first)
        }

        func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
            reportSelection(clicked: nil)
        }
    }
}

/// The grid's collection view. It adds what `NSCollectionView` lacks: the rating keys,
/// and opening the loupe with Return, E or a double-click.
final class GridCollectionView: NSCollectionView {
    var onCommand: ((PhotoCommand) -> Void)?
    var menuProvider: (() -> NSMenu?)?
    /// Called when a right-click selected the photo under the pointer.
    var onContextClick: ((IndexPath) -> Void)?

    /// A right-click on a photo outside the selection selects that photo first, as
    /// the Finder does, so the menu acts on what was clicked.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let indexPath = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else { return nil }
        if !selectionIndexPaths.contains(indexPath) {
            selectionIndexPaths = [indexPath]
            onContextClick?(indexPath)
        }
        return menuProvider?()
    }

    override func keyDown(with event: NSEvent) {
        if let command = PhotoCommand.keyCommand(for: event) {
            onCommand?(command)
            return
        }
        if event.hasNoCommandModifiers {
            let isReturn = event.keyCode == 36 || event.keyCode == 76
            if isReturn || event.charactersIgnoringModifiers?.lowercased() == "e" {
                onCommand?(.showLoupe)
                return
            }
        }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        if event.clickCount == 2, !selectionIndexPaths.isEmpty {
            onCommand?(.showLoupe)
        }
    }
}

final class ThumbnailItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("ThumbnailItem")

    private let thumbnailView = NSImageView()
    private let badgeLabel = NSTextField(labelWithString: "")
    fileprivate let stackPill = NSView()
    fileprivate let stackLabel = NSTextField(labelWithString: "")
    private var loadTask: Task<Void, Never>?

    override func loadView() {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 6
        container.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        container.layer?.borderColor = NSColor.controlAccentColor.cgColor

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        badgeLabel.font = .systemFont(ofSize: 10)
        badgeLabel.textColor = .secondaryLabelColor
        badgeLabel.lineBreakMode = .byClipping

        // The container has no size yet, so the layout is expressed as constraints.
        // Insetting its empty bounds would give a null rect and hide the image.
        thumbnailView.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(thumbnailView)
        container.addSubview(badgeLabel)

        stackPill.wantsLayer = true
        stackPill.layer?.cornerRadius = 5
        stackPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.6).cgColor
        stackPill.isHidden = true
        stackPill.translatesAutoresizingMaskIntoConstraints = false
        stackLabel.translatesAutoresizingMaskIntoConstraints = false
        stackPill.addSubview(stackLabel)
        container.addSubview(stackPill)
        NSLayoutConstraint.activate([
            stackPill.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            stackPill.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            stackLabel.leadingAnchor.constraint(equalTo: stackPill.leadingAnchor, constant: 5),
            stackLabel.trailingAnchor.constraint(equalTo: stackPill.trailingAnchor, constant: -5),
            stackLabel.topAnchor.constraint(equalTo: stackPill.topAnchor, constant: 2),
            stackLabel.bottomAnchor.constraint(equalTo: stackPill.bottomAnchor, constant: -2),
        ])
        NSLayoutConstraint.activate([
            thumbnailView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
            thumbnailView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            thumbnailView.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            thumbnailView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            badgeLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            badgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -8),
            badgeLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
        ])
        view = container
    }

    override var isSelected: Bool {
        didSet { view.layer?.borderWidth = isSelected ? 3 : 0 }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        loadTask?.cancel()
        thumbnailView.image = nil
    }

    /// `stamp` changes when the thumbnail was made again, so the old picture is not
    /// taken from the cache. `keepsImage` leaves the old one in place until then.
    func configure(thumbnailURL: URL, stamp: String? = nil, toolTip: String, keepsImage: Bool = false) {
        view.toolTip = toolTip
        thumbnailView.setAccessibilityLabel(toolTip)
        loadTask?.cancel()
        if !keepsImage { thumbnailView.image = nil }
        loadTask = Task { [weak self] in
            let image = await ThumbnailLoader.shared.image(for: thumbnailURL, stamp: stamp)
            guard !Task.isCancelled else { return }
            self?.thumbnailView.image = image
        }
    }

    /// Shows the flag and the stars below the thumbnail and dims rejected photos.
    func showBadges(rating: Int, flag: PhotoFlag, isEdited: Bool = false) {
        badgeLabel.stringValue = RatingText.badge(rating: rating, flag: flag, isEdited: isEdited)
        let ratingText = L10n.text("Bewertung \(rating) von 5", en: "Rating \(rating) out of 5")
        let edited = isEdited ? L10n.text(", entwickelt", en: ", edited") : ""
        badgeLabel.setAccessibilityLabel(ratingText + ", " + Texts.title(for: flag) + edited)
        thumbnailView.alphaValue = flag == .rejected ? 0.35 : 1
    }
}

extension ThumbnailItem {
    /// Marks a photo that is in a stack. The cover carries the number of photos.
    func showStack(count: Int, isCover: Bool) {
        stackPill.isHidden = count < 2
        guard count >= 2 else { return }
        let font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        let text = NSMutableAttributedString()
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        if let symbol = NSImage(systemSymbolName: "square.stack.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        {
            let attachment = NSTextAttachment()
            attachment.image = symbol
            text.append(NSAttributedString(attachment: attachment))
        }
        if isCover {
            text.append(NSAttributedString(string: " \(count)", attributes: [.font: font, .foregroundColor: NSColor.white]))
        }
        stackLabel.attributedStringValue = text
        stackPill.toolTip = L10n.text("Stapel mit \(count) Fotos", en: "Stack of \(count) photos")
        stackLabel.setAccessibilityLabel(stackPill.toolTip)
    }
}

/// How ratings and flags are written out in the grid and the loupe.
enum RatingText {
    static func stars(_ rating: Int) -> String {
        String(repeating: "★", count: min(max(rating, 0), 5))
    }

    static func symbol(for flag: PhotoFlag) -> String {
        switch flag {
        case .picked: "⚑"
        case .rejected: "✕"
        case .unflagged: ""
        }
    }

    /// The mark of a photo that was developed in Folio.
    static let edited = "◐"

    static func badge(rating: Int, flag: PhotoFlag, isEdited: Bool = false) -> String {
        [symbol(for: flag), stars(rating), isEdited ? edited : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Decodes thumbnails off the main thread and keeps recent ones in memory.
@MainActor
final class ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 3_000
        return cache
    }()

    /// Counts the times the cache was emptied.
    private var generation = 0

    /// `stamp` is part of the key: a thumbnail made again after developing has the
    /// same file name as before.
    func image(for url: URL, stamp: String? = nil) async -> NSImage? {
        let key = "\(url.path)#\(stamp ?? "")" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let generation = generation
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decode(url)
        }.value
        guard let decoded else { return nil }

        let image = NSImage(
            cgImage: decoded.image,
            size: NSSize(width: decoded.image.width, height: decoded.image.height)
        )
        // Not if the files were written anew meanwhile: this may be the old picture.
        if generation == self.generation { cache.setObject(image, forKey: key) }
        return image
    }

    /// Drops every thumbnail kept in memory: the files were written anew.
    func forgetAll() {
        generation += 1
        cache.removeAllObjects()
    }

    private nonisolated static func decode(_ url: URL) -> DecodedImage? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            )
        else {
            return nil
        }
        return DecodedImage(image)
    }
}

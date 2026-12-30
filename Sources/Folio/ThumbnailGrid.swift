import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import FolioRender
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

    var clipping = ClippingPreferences()
    var filmstrip = false
    /// The width wanted for a tile, see `GridTiles`.
    var gridSize: CGFloat = 140
    /// Makes the standard preview of a photo whose tile is too large for the thumbnail.
    var makePreview: (Int64, PreviewLevel) async -> Void = { _, _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = filmstrip ? .horizontal : .vertical
        layout.minimumInteritemSpacing = 1
        layout.minimumLineSpacing = 1

        let collectionView = GridCollectionView()
        collectionView.filmstrip = filmstrip
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.backgroundColors = [NSColor(white: 0.12, alpha: 1)]
        collectionView.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)
        collectionView.dataSource = context.coordinator
        collectionView.delegate = context.coordinator
        context.coordinator.collectionView = collectionView
        collectionView.onContextClick = { [weak coordinator = context.coordinator] indexPath in
            coordinator?.reportSelection(clicked: indexPath)
        }

        let scrollView = NSScrollView()
        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = !filmstrip
        scrollView.hasHorizontalScroller = filmstrip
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
        coordinator.resize(to: scrollView.contentSize, preferred: gridSize)
        coordinator.collectionView?.inLoupe = filmstrip && !isActive
        coordinator.onSelect = onSelect
        coordinator.makePreview = makePreview
        coordinator.collectionView?.onCommand = onCommand
        coordinator.collectionView?.menuProvider = contextMenu
        coordinator.update(snapshot: snapshot, previews: previews, thumbnailGeneration: thumbnailGeneration)
        coordinator.apply(selection: selection, focusedID: focusedID,
                          warnings: filmstrip || !isActive ? ClippingWarnings() : clipping.warnings)
        if !filmstrip { coordinator.setActive(isActive) }
    }

    @MainActor
    final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        weak var collectionView: GridCollectionView?
        var onSelect: ((Set<Int64>, Int64?) -> Void)?
        var makePreview: (Int64, PreviewLevel) async -> Void = { _, _ in }

        private var snapshot = GridSnapshot()
        private var items: [GridPhoto] { snapshot.rows }
        private var previews: PreviewStore?
        private var thumbnailGeneration = 0
        private var indexByID: [Int64: Int] { snapshot.order.positions }
        /// The selection the collection view shows. Nil after a reload, which clears it.
        private var shownSelection: Set<Int64>?
        private var shownFocus: Int64?
        private var warnings = ClippingWarnings()
        private var scrollPending = false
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
        func apply(selection: Set<Int64>, focusedID: Int64?, warnings: ClippingWarnings = ClippingWarnings()) {
            guard let collectionView else { return }
            if selection != shownSelection {
                shownSelection = selection
                collectionView.selectionIndexPaths = Set(
                    selection.compactMap { indexByID[$0] }.map { IndexPath(item: $0, section: 0) }
                )
            }
            if warnings != self.warnings || (warnings.enabled && focusedID != shownFocus) {
                self.warnings = warnings
                for path in collectionView.indexPathsForVisibleItems() where path.item < items.count {
                    let cell = collectionView.item(at: path) as? ThumbnailItem
                    cell?.warnings = items[path.item].id == focusedID ? warnings : ClippingWarnings()
                }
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
            revealAfterLayout()
        }

        private var preferredSize: CGFloat = 140

        // Fill whole rows, including after a side panel closes. The filmstrip
        // always has one row, even with permanently visible scroll bars.
        func resize(to size: CGSize, preferred: CGFloat) {
            preferredSize = preferred
            guard let collectionView, let layout = collectionView.collectionViewLayout as? NSCollectionViewFlowLayout,
                size.width > 0, size.height > 0 else { return }
            let itemSize = collectionView.filmstrip
                ? CGSize(width: max(76, floor(size.height) - 2), height: max(60, floor(size.height)))
                : GridTiles.size(in: size, preferred: preferred)
            if layout.itemSize != itemSize {
                layout.itemSize = itemSize
                layout.invalidateLayout()
                revealAfterLayout()
            }
        }

        /// Called when the visible part of the grid changes size.
        @objc func visibleSizeChanged(_ notification: Notification) {
            if let clip = notification.object as? NSClipView {
                resize(to: clip.bounds.size, preferred: preferredSize)
            }
            revealAfterLayout()
        }

        // A new column count can put the same photo many rows away. Wait for
        // AppKit to lay out the document before asking for its new frame.
        private func revealAfterLayout() {
            guard isActive, !scrollPending else { return }
            scrollPending = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                scrollPending = false
                collectionView?.layoutSubtreeIfNeeded()
                scrollToFocus()
            }
        }

        /// Scrolls just far enough to show the focused photo completely.
        private func scrollToFocus() {
            guard let collectionView, let shownFocus, let index = indexByID[shownFocus],
                let frame = collectionView.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
            else { return }
            collectionView.scrollToVisible(frame)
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
                    cell.configure(item, previews: previews, keepsImage: true)
                }
                cell.showBadges(rating: item.rating, flag: item.flag, isEdited: item.isEdited, color: item.colorLabel)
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
                cell.filmstrip = self.collectionView?.filmstrip == true
                cell.warnings = item.id == shownFocus ? warnings : ClippingWarnings()
                cell.makePreview = makePreview
                cell.configure(item, previews: previews)
                cell.showBadges(rating: item.rating, flag: item.flag, isEdited: item.isEdited, color: item.colorLabel)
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
    var filmstrip = false
    var inLoupe = false
    override var acceptsFirstResponder: Bool { !inLoupe && super.acceptsFirstResponder }

    override func scrollWheel(with event: NSEvent) {
        guard filmstrip, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
            let scroll = enclosingScrollView else { return super.scrollWheel(with: event) }
        let clip = scroll.contentView
        var next = clip.bounds
        next.origin.x -= event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : scroll.horizontalLineScroll)
        clip.scroll(to: clip.constrainBoundsRect(next).origin)
        scroll.reflectScrolledClipView(clip)
    }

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
            let isReturn = event.key == .return || event.key == .enter
            if isReturn || event.charactersIgnoringModifiers?.lowercased() == "e" {
                onCommand?(.showLoupe)
                return
            }
        }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        // A loupe always needs one photo. Keep its keyboard focus for zoom,
        // arrow keys and Escape, even after clicking in the filmstrip.
        if inLoupe {
            if let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) {
                selectionIndexPaths = [path]
                onContextClick?(path)
            }
            return
        }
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
    private let colorMark = NSView()
    private var original: NSImage? { didSet { showImage() } }
    private var warningTask: Task<Void, Never>?
    var warnings = ClippingWarnings() {
        didSet { if warnings != oldValue { showImage() } }
    }

    private func showImage() {
        warningTask?.cancel()
        thumbnailView.image = original
        guard warnings.enabled, let original,
              let cg = original.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        warningTask = Task { [weak self, warnings] in
            let marked = await warnings.marked(RenderedImage(cg))
            if !Task.isCancelled {
                self?.thumbnailView.image = NSImage(cgImage: marked.image, size: original.size)
            }
        }
    }

    private let nameLabel = NSTextField(labelWithString: "")
    private var imageTop: NSLayoutConstraint!
    var filmstrip = false {
        didSet {
            nameLabel.isHidden = filmstrip
            imageTop.constant = filmstrip ? 5 : 21
        }
    }
    fileprivate let stackPill = NSView()
    fileprivate let stackLabel = NSTextField(labelWithString: "")
    private var loadTask: Task<Void, Never>?
    private var photo: (uuid: String, id: Int64, stamp: String?, previews: PreviewStore)?
    /// The long edge asked for when the picture was loaded last, nil for the thumbnail.
    private var loadedPixels: Int?
    var makePreview: (Int64, PreviewLevel) async -> Void = { _, _ in }

    override func loadView() {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.borderColor = NSColor.white.cgColor
        nameLabel.font = .systemFont(ofSize: 10, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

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
        container.addSubview(nameLabel)
        colorMark.wantsLayer = true
        colorMark.layer?.cornerRadius = 2
        colorMark.layer?.borderWidth = 0.5
        colorMark.layer?.borderColor = NSColor.black.withAlphaComponent(0.5).cgColor
        colorMark.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(colorMark)
        NSLayoutConstraint.activate([
            colorMark.widthAnchor.constraint(equalToConstant: 10),
            colorMark.heightAnchor.constraint(equalToConstant: 10),
            colorMark.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -5),
            colorMark.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -5),
        ])
        imageTop = thumbnailView.topAnchor.constraint(equalTo: container.topAnchor, constant: 21)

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
            stackPill.topAnchor.constraint(equalTo: thumbnailView.topAnchor, constant: 2),
            stackLabel.leadingAnchor.constraint(equalTo: stackPill.leadingAnchor, constant: 5),
            stackLabel.trailingAnchor.constraint(equalTo: stackPill.trailingAnchor, constant: -5),
            stackLabel.topAnchor.constraint(equalTo: stackPill.topAnchor, constant: 2),
            stackLabel.bottomAnchor.constraint(equalTo: stackPill.bottomAnchor, constant: -2),
        ])
        NSLayoutConstraint.activate([
            thumbnailView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
            thumbnailView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            imageTop,
            nameLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            nameLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 7),
            nameLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -7),
            thumbnailView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            badgeLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            badgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -8),
            badgeLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
        ])
        view = container
        updateSelection()
    }

    override var isSelected: Bool {
        didSet { if isViewLoaded { updateSelection() } }
    }

    private func updateSelection() {
        view.layer?.backgroundColor = NSColor(white: isSelected ? 0.81 : 0.32, alpha: 1).cgColor
        view.layer?.borderWidth = isSelected ? 2 : 0
        nameLabel.textColor = isSelected ? .black : NSColor(white: 0.92, alpha: 1)
        badgeLabel.textColor = isSelected ? .black : .white
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        loadTask?.cancel()
        photo = nil
        original = nil
    }

    /// Shows a photo. `keepsImage` leaves the picture shown in place until the new one is
    /// there, for a photo whose thumbnail was made again.
    func configure(_ item: GridPhoto, previews: PreviewStore, keepsImage: Bool = false) {
        view.toolTip = item.fileName
        nameLabel.stringValue = item.fileName
        thumbnailView.setAccessibilityLabel(item.fileName)
        if !keepsImage { original = nil }
        photo = (item.uuid, item.id, item.renderStamp, previews)
        load(pixels: wantedPixels)
    }

    private var wantedPixels: Int? { filmstrip ? nil : GridTiles.pixels(for: view.bounds.size) }

    /// A tile that has grown may need a sharper picture. One that has shrunk keeps its own.
    override func viewDidLayout() {
        super.viewDidLayout()
        if let pixels = wantedPixels, pixels > loadedPixels ?? 0 { load(pixels: pixels) }
    }

    /// Loads the thumbnail and, for a large tile, the standard preview after it. That one
    /// comes first if the tile shows a picture already, so it does not turn blurred again.
    private func load(pixels: Int?) {
        loadTask?.cancel()
        guard let photo else { return }
        loadedPixels = pixels
        let hasImage = original != nil
        loadTask = Task { [weak self, makePreview] in
            let loader = ThumbnailLoader.shared
            func sharp() async -> NSImage? {
                guard let pixels else { return nil }
                return await loader.standardImage(
                    for: photo.uuid, in: photo.previews, pixels: pixels, stamp: photo.stamp)
            }
            var image = hasImage ? await sharp() : nil
            if image == nil {
                let url = photo.previews.thumbnailURL(for: photo.uuid)
                var thumbnail = await loader.image(for: url, stamp: photo.stamp)
                if thumbnail == nil, !Task.isCancelled {
                    await makePreview(photo.id, .thumbnail)
                    thumbnail = await loader.image(for: url, stamp: photo.stamp)
                }
                guard !Task.isCancelled else { return }
                self?.original = thumbnail
                image = await sharp()
            }
            if image == nil, pixels != nil, !Task.isCancelled {
                await makePreview(photo.id, .standard)
                image = await sharp()
            }
            guard !Task.isCancelled, let image else { return }
            self?.original = image
        }
    }

    /// Shows the flag and the stars below the thumbnail and dims rejected photos.
    func showBadges(rating: Int, flag: PhotoFlag, isEdited: Bool = false, color: PhotoColor = .unlabeled) {
        colorMark.isHidden = color == .unlabeled
        colorMark.layer?.backgroundColor = color.swatch.cgColor
        colorMark.toolTip = color.title
        badgeLabel.stringValue = RatingText.badge(rating: rating, flag: flag, isEdited: isEdited)
        let ratingText = L10n.text("Bewertung \(rating) von 5", en: "Rating \(rating) out of 5")
        let edited = isEdited ? L10n.text(", entwickelt", en: ", edited") : ""
        badgeLabel.setAccessibilityLabel(ratingText + ", " + Texts.title(for: flag) + edited + ", " + color.title)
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

    /// Standard previews for large tiles, in the size the tiles need. One can take 17 MB.
    private let largeCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 300_000_000
        return cache
    }()

    /// Counts the times the cache was emptied.
    private var generation = 0

    /// `stamp` is part of the key: a thumbnail made again after developing has the
    /// same file name as before. Nil if the task is cancelled before the thumbnail's
    /// turn comes, so cells that were scrolled past cost no decoding.
    func image(for url: URL, stamp: String? = nil) async -> NSImage? {
        await image(under: "\(url.path)#\(stamp ?? "")", in: cache) { Self.decode(url) }
    }

    /// The standard preview of a photo, `pixels` along its long edge. Nil if there is none.
    func standardImage(for uuid: String, in previews: PreviewStore, pixels: Int, stamp: String?) async -> NSImage? {
        let path = previews.url(for: uuid, level: .standard).path
        return await image(under: "\(path)#\(stamp ?? "")#\(pixels)", in: largeCache) {
            PreviewRenderer.cached(.standard, for: uuid, in: previews, maxPixelSize: pixels)
        }
    }

    private func image(
        under name: String, in cache: NSCache<NSString, NSImage>, decode: @escaping @Sendable () -> DecodedImage?
    ) async -> NSImage? {
        let key = name as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let generation = generation
        let decoded = await PictureWork.runUnlessCancelled(qos: .userInitiated, decode)
        guard let decoded = decoded ?? nil else { return nil }

        let image = NSImage(
            cgImage: decoded.image,
            size: NSSize(width: decoded.image.width, height: decoded.image.height)
        )
        // Not if the files were written anew meanwhile: this may be the old picture.
        if generation == self.generation {
            cache.setObject(image, forKey: key, cost: decoded.image.bytesPerRow * decoded.image.height)
        }
        return image
    }

    /// Drops every thumbnail kept in memory: the files were written anew.
    func forgetAll() {
        generation += 1
        cache.removeAllObjects()
        largeCache.removeAllObjects()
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

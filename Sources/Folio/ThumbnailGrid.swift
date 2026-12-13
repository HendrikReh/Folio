import AppKit
import FolioCatalog
import FolioCore
import ImageIO
import SwiftUI

/// The thumbnail grid, built on `NSCollectionView` so it stays smooth with 100,000+ items.
struct ThumbnailGrid: NSViewRepresentable {
    let items: [GridPhoto]
    let previews: PreviewStore?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 160, height: 160)
        layout.minimumInteritemSpacing = 6
        layout.minimumLineSpacing = 6
        layout.sectionInset = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)

        let collectionView = NSCollectionView()
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.backgroundColors = [.underPageBackgroundColor]
        collectionView.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)
        collectionView.dataSource = context.coordinator
        context.coordinator.collectionView = collectionView

        let scrollView = NSScrollView()
        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.update(items: items, previews: previews)
    }

    @MainActor
    final class Coordinator: NSObject, NSCollectionViewDataSource {
        weak var collectionView: NSCollectionView?
        private var items: [GridPhoto] = []
        private var previews: PreviewStore?

        func update(items: [GridPhoto], previews: PreviewStore?) {
            guard items != self.items || previews != self.previews else { return }
            self.items = items
            self.previews = previews
            collectionView?.reloadData()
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
                cell.configure(thumbnailURL: previews.thumbnailURL(for: item.uuid), toolTip: item.fileName)
            }
            return view
        }
    }
}

final class ThumbnailItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("ThumbnailItem")

    private let thumbnailView = NSImageView()
    private var loadTask: Task<Void, Never>?

    override func loadView() {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 6
        container.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        container.layer?.borderColor = NSColor.controlAccentColor.cgColor

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        // The container has no size yet, so the inset is expressed as constraints.
        // Insetting its empty bounds would give a null rect and hide the image.
        thumbnailView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(thumbnailView)
        NSLayoutConstraint.activate([
            thumbnailView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
            thumbnailView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            thumbnailView.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            thumbnailView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6),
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

    func configure(thumbnailURL: URL, toolTip: String) {
        view.toolTip = toolTip
        loadTask?.cancel()
        thumbnailView.image = nil
        loadTask = Task { [weak self] in
            let image = await ThumbnailLoader.shared.image(for: thumbnailURL)
            guard !Task.isCancelled else { return }
            self?.thumbnailView.image = image
        }
    }
}

/// Decodes thumbnails off the main thread and keeps recent ones in memory.
@MainActor
final class ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 3_000
        return cache
    }()

    func image(for url: URL) async -> NSImage? {
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decode(url)
        }.value
        guard let decoded else { return nil }

        let image = NSImage(
            cgImage: decoded.image,
            size: NSSize(width: decoded.image.width, height: decoded.image.height)
        )
        cache.setObject(image, forKey: url as NSURL)
        return image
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
        return DecodedImage(image: image)
    }
}

/// CGImage is immutable, so handing it across threads is safe.
private struct DecodedImage: @unchecked Sendable {
    let image: CGImage
}

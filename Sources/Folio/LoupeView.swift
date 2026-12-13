import AppKit
import FolioCatalog
import FolioCore
import ImageIO
import SwiftUI

/// What the loupe currently shows, for the info bar below it.
enum LoupeStatus: Equatable {
    /// Only the thumbnail so far.
    case loading
    /// An image large enough to fill the view.
    case fitted
    case loadingFullSize
    case fullSize
    /// The volume is not connected or the file is gone. The thumbnail stays.
    case offline
    case unreadable
}

/// One photo, large. Click or press Space to switch between fitting the view and 100 %,
/// drag to move around while zoomed in, pinch to zoom freely.
struct LoupeView: NSViewRepresentable {
    let photo: GridPhoto
    /// Arrives a moment after `photo`. The original is loaded once it is here.
    let detail: PhotoDetail?
    let previews: PreviewStore?
    let onCommand: (PhotoCommand) -> Void
    let onStatus: (LoupeStatus) -> Void

    func makeNSView(context: Context) -> LoupeNSView {
        LoupeNSView()
    }

    func updateNSView(_ view: LoupeNSView, context: Context) {
        view.onCommand = onCommand
        view.onStatus = onStatus
        view.show(photo: photo, detail: detail, previews: previews)
    }
}

/// The loupe's AppKit side: a magnifying scroll view over a layer that holds the image.
///
/// The document view always has the size of the full image, whatever is loaded. A
/// thumbnail or a reduced image is stretched over it, so magnification 1 means 100 %
/// of the original's pixels at every stage and nothing jumps when a better image arrives.
@MainActor
final class LoupeNSView: NSView {
    var onCommand: ((PhotoCommand) -> Void)?
    var onStatus: ((LoupeStatus) -> Void)?

    /// Long edge of the image that is loaded for the fitted view. The same size the
    /// spec plans for standard previews.
    private static let fittedPixelSize = 2560

    private enum Level: Int, Comparable {
        case none, thumbnail, fitted, full
        static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private let scrollView = NSScrollView()
    private let imageLayerView = NSView()

    private var photoID: Int64?
    private var detail: PhotoDetail?
    private var originalURL: URL?
    private var level = Level.none
    /// True while the image is kept fitted to the view, also across window resizes.
    private var isFitted = true
    /// True once the real pixel size is known. Until then the document has a stand-in size.
    private var hasRealSize = false
    private var loadTask: Task<Void, Never>?
    private var fullSizeTask: Task<Void, Never>?
    private var status = LoupeStatus.loading

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        imageLayerView.wantsLayer = true
        imageLayerView.layer?.contentsGravity = .resize
        imageLayerView.layer?.minificationFilter = .trilinear
        imageLayerView.layer?.magnificationFilter = .nearest

        scrollView.contentView = CenteringClipView()
        scrollView.documentView = imageLayerView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.allowsMagnification = true
        scrollView.backgroundColor = NSColor(white: 0.12, alpha: 1)
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.width, .height]
        addSubview(scrollView)

        scrollView.addGestureRecognizer(
            NSClickGestureRecognizer(target: self, action: #selector(handleClick(_:)))
        )
        scrollView.addGestureRecognizer(
            NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(magnificationEnded(_:)),
            name: NSScrollView.didEndLiveMagnifyNotification, object: scrollView
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    // MARK: Showing a photo

    /// Called on every SwiftUI update, so it only acts when something is new.
    func show(photo: GridPhoto, detail: PhotoDetail?, previews: PreviewStore?) {
        if photo.id != photoID {
            loadTask?.cancel()
            fullSizeTask?.cancel()
            fullSizeTask = nil
            photoID = photo.id
            self.detail = nil
            originalURL = nil
            level = .none
            isFitted = true
            hasRealSize = false
            imageLayerView.layer?.contents = nil
            report(.loading)

            if let previews {
                let id = photo.id
                let url = previews.thumbnailURL(for: photo.uuid)
                Task { [weak self] in
                    let image = await ThumbnailLoader.shared.image(for: url)
                    guard let self, self.photoID == id, self.level == .none,
                        let cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                    else { return }
                    self.setImage(cgImage, level: .thumbnail)
                }
            }
        }

        if let detail, detail.id == photo.id, self.detail == nil {
            self.detail = detail
            if let size = detail.displaySize {
                hasRealSize = true
                setDocumentSize(pixelWidth: size.width, pixelHeight: size.height)
            }
            loadOriginal(detail)
        }
    }

    private func loadOriginal(_ detail: PhotoDetail) {
        let id = detail.id
        let fittedSize = Self.fittedPixelSize
        loadTask = Task { [weak self] in
            let url = await Task.detached {
                VolumeLocator.fileURL(volumeUUID: detail.volumeUUID, relativePath: detail.relativePath)
            }.value
            guard let self, !Task.isCancelled, self.photoID == id else { return }
            guard let url else {
                self.report(.offline)
                return
            }
            self.originalURL = url

            let decoded = await Task.detached(priority: .userInitiated) {
                LoupeDecoder.fitted(url, maxPixelSize: fittedSize)
            }.value
            guard !Task.isCancelled, self.photoID == id else { return }
            guard let decoded else {
                self.report(.unreadable)
                return
            }

            // An original no larger than the fitted size is already complete.
            let longEdge = max(decoded.image.width, decoded.image.height)
            let original = detail.displaySize.map { max($0.width, $0.height) }
            let isComplete = original.map { longEdge >= $0 } ?? false
            self.setImage(decoded.image, level: isComplete ? .full : .fitted)

            if self.level == .full {
                self.report(.fullSize)
            } else if self.isFitted {
                self.report(.fitted)
            } else {
                self.loadFullSizeIfNeeded()
            }
        }
    }

    private func loadFullSizeIfNeeded() {
        guard level < .full, fullSizeTask == nil, let url = originalURL, let id = photoID else { return }
        report(.loadingFullSize)
        fullSizeTask = Task { [weak self] in
            let decoded = await Task.detached(priority: .userInitiated) {
                LoupeDecoder.fullSize(url)
            }.value
            guard let self, !Task.isCancelled, self.photoID == id else { return }
            self.fullSizeTask = nil
            guard let decoded else {
                self.report(.unreadable)
                return
            }
            self.setImage(decoded.image, level: .full)
            self.report(.fullSize)
        }
    }

    private func setImage(_ image: CGImage, level newLevel: Level) {
        guard newLevel > level else { return }
        level = newLevel
        imageLayerView.layer?.contents = image

        guard !hasRealSize else { return }
        if newLevel == .full {
            hasRealSize = true
            setDocumentSize(pixelWidth: image.width, pixelHeight: image.height)
        } else {
            // The catalog has no size for this photo. Assume a large image with the same
            // shape, so the thumbnail fills the view instead of sitting in it at 100 %.
            let factor = 6000.0 / Double(max(image.width, image.height, 1))
            setDocumentSize(
                pixelWidth: Int(Double(image.width) * factor),
                pixelHeight: Int(Double(image.height) * factor)
            )
        }
    }

    // MARK: Size and zoom

    /// One image pixel is one screen pixel at magnification 1, so the document's size
    /// in points is the pixel size divided by the screen's scale factor.
    private func setDocumentSize(pixelWidth: Int, pixelHeight: Int) {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        imageLayerView.setFrameSize(
            NSSize(width: CGFloat(pixelWidth) / scale, height: CGFloat(pixelHeight) / scale)
        )
        updateMagnificationLimits()
    }

    /// The magnification at which the whole image is visible. Small images are not
    /// enlarged beyond 100 %.
    private var fitMagnification: CGFloat {
        let document = imageLayerView.frame.size
        let available = scrollView.frame.size
        guard document.width > 0, document.height > 0, available.width > 0, available.height > 0
        else { return 1 }
        return min(1, available.width / document.width, available.height / document.height)
    }

    private func updateMagnificationLimits() {
        let fit = fitMagnification
        scrollView.minMagnification = fit
        scrollView.maxMagnification = max(4, fit)
        if isFitted {
            scrollView.magnification = fit
        }
    }

    override func layout() {
        super.layout()
        updateMagnificationLimits()
    }

    /// Switches between fitting the view and 100 %, keeping `point` in place if given.
    /// `point` is in the clip view's coordinates.
    func toggleZoom(at point: NSPoint? = nil) {
        if isFitted {
            // An image that already fits at 100 % has nothing to zoom into.
            guard fitMagnification < 1 else { return }
            isFitted = false
            let center =
                point ?? NSPoint(x: imageLayerView.frame.midX, y: imageLayerView.frame.midY)
            scrollView.setMagnification(1, centeredAt: center)
            loadFullSizeIfNeeded()
        } else {
            isFitted = true
            scrollView.magnification = fitMagnification
            if level == .fitted, fullSizeTask == nil {
                report(.fitted)
            }
        }
    }

    @objc private func handleClick(_ recognizer: NSClickGestureRecognizer) {
        window?.makeFirstResponder(self)
        toggleZoom(at: recognizer.location(in: scrollView.contentView))
    }

    /// Dragging moves the image while it is larger than the view.
    @objc private func handlePan(_ recognizer: NSPanGestureRecognizer) {
        let clipView = scrollView.contentView
        let translation = recognizer.translation(in: clipView)
        recognizer.setTranslation(.zero, in: clipView)
        var origin = clipView.bounds.origin
        origin.x -= translation.x
        origin.y -= translation.y
        clipView.setBoundsOrigin(clipView.constrainBoundsRect(NSRect(origin: origin, size: clipView.bounds.size)).origin)
        scrollView.reflectScrolledClipView(clipView)
    }

    /// After a pinch the image is fitted only if the user pinched all the way back.
    @objc private func magnificationEnded(_ notification: Notification) {
        isFitted = scrollView.magnification <= fitMagnification + 0.001
        if !isFitted {
            loadFullSizeIfNeeded()
        }
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        updateMagnificationLimits()
    }

    override func keyDown(with event: NSEvent) {
        if let command = PhotoCommand.ratingCommand(for: event) {
            onCommand?(command)
            return
        }
        guard event.hasNoCommandModifiers else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 123, 126: onCommand?(.previous)  // left, up
        case 124, 125: onCommand?(.next)  // right, down
        case 53: onCommand?(.showGrid)  // Escape
        case 49: toggleZoom()  // Space
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "g": onCommand?(.showGrid)
            case "z": toggleZoom()
            default: super.keyDown(with: event)
            }
        }
    }

    // MARK: Status

    /// Tells SwiftUI after the current update pass. `show` runs inside one, and state
    /// must not change there.
    private func report(_ newStatus: LoupeStatus) {
        status = newStatus
        Task { [weak self] in
            guard let self, self.status == newStatus else { return }
            self.onStatus?(newStatus)
        }
    }
}

/// Keeps the image centred while it is smaller than the view.
private final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return rect }
        let document = documentView.frame
        if rect.width > document.width {
            rect.origin.x = document.midX - rect.width / 2
        }
        if rect.height > document.height {
            rect.origin.y = document.midY - rect.height / 2
        }
        return rect
    }
}

/// Decodes originals for the loupe. Runs off the main thread.
enum LoupeDecoder {
    /// An image with a long edge of about `maxPixelSize`, upright.
    ///
    /// Tries the preview embedded in the file first, which is quick even for RAW files,
    /// and decodes the image itself when that preview is too small to fill the view.
    static func fitted(_ url: URL, maxPixelSize: Int) -> DecodedImage? {
        guard let source = openSource(url) else { return nil }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        if let small = image, max(small.width, small.height) < maxPixelSize / 2 {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) ?? image
        }
        return image.map(DecodedImage.init)
    }

    /// The whole image at its own resolution, upright.
    static func fullSize(_ url: URL) -> DecodedImage? {
        guard let source = openSource(url) else { return nil }
        // Without a maximum size the "thumbnail" is the full image, and unlike
        // CGImageSourceCreateImageAtIndex this applies the EXIF orientation.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            .map(DecodedImage.init)
    }

    private static func openSource(_ url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }
}

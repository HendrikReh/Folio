import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import FolioRender
import SwiftUI

/// What the loupe currently shows, for the info bar below it.
enum LoupeStatus: Equatable {
    /// Only the thumbnail so far.
    case loading
    /// An image large enough to fill the view.
    case fitted
    case loadingFullSize
    case fullSize
    /// The volume is not connected or the file is gone. The largest preview in the
    /// cache stays.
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
    @AppStorage(PanelKey.whiteLoupe) private var whiteBackground = false
    var clipping = ClippingPreferences()
    let zoom: LoupeZoomRequest?
    let onCommand: (PhotoCommand) -> Void
    let onStatus: (LoupeStatus) -> Void

    func makeNSView(context: Context) -> LoupeNSView {
        LoupeNSView()
    }

    static func dismantleNSView(_ view: LoupeNSView, coordinator: ()) {
        view.cancelLoads()
    }

    func updateNSView(_ view: LoupeNSView, context: Context) {
        view.onCommand = onCommand
        view.onStatus = onStatus
        view.show(photo: photo, detail: detail, previews: previews)
        view.requestZoom(zoom)
        view.warnings = clipping.warnings
        view.setBackground(white: whiteBackground)
    }
}

/// The loupe's AppKit side: a magnifying scroll view over a layer that holds the image.
///
/// The document view always has the size of the full image, whatever is loaded. A
/// thumbnail or a reduced image is stretched over it, so magnification 1 means 100 %
/// of the original's pixels at every stage and nothing jumps when a better image arrives.
///
/// The stages: the thumbnail, then the standard preview, then the full-size preview once
/// the user zooms in. The two large ones come from the preview cache. If one is missing
/// it is decoded from the original and stored, so the next visit and a visit without
/// the volume find it.
@MainActor
final class LoupeNSView: NSView {
    var onCommand: ((PhotoCommand) -> Void)?
    var onStatus: ((LoupeStatus) -> Void)?

    private enum Level: Int, Comparable {
        case none, thumbnail, fitted, full
        static func < (lhs: Level, rhs: Level) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private let scrollView = NSScrollView()
    private let imageLayerView = NSView()

    var warnings = ClippingWarnings() {
        didSet { if warnings != oldValue { updateWarnings() } }
    }
    private var originalFrame: CGImage? { didSet { updateWarnings() } }
    private var warningTask: Task<Void, Never>?

    private func updateWarnings() {
        warningTask?.cancel()
        imageLayerView.layer?.contents = originalFrame
        guard warnings.enabled, let originalFrame else { return }
        warningTask = Task { [weak self, warnings] in
            let marked = await warnings.marked(RenderedImage(originalFrame))
            if !Task.isCancelled { self?.imageLayerView.layer?.contents = marked.image }
        }
    }

    private var photoID: Int64?
    private var detail: PhotoDetail?
    private var previews: PreviewStore?
    private var originalURL: URL?
    /// True once it is known whether the original can be reached. `originalURL` is nil
    /// before that and also when the volume is not connected.
    private var originalLocated = false
    private var level = Level.none
    /// True while the image is kept fitted to the view, also across window resizes.
    private var isFitted = true
    private var zoomRequest: LoupeZoomRequest?
    private var appliedZoom: UUID?
    /// True once the real pixel size is known. Until then the document has a stand-in size.
    private var hasRealSize = false
    private var loadTask: Task<Void, Never>?
    /// Runs from the moment the photo is known until `loadLarge` takes it over.
    private var earlyRead: Task<PreviewRead?, Never>?
    private var thumbnailTask: Task<Void, Never>?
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
        scrollView.backgroundColor = .black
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

    func setBackground(white: Bool) {
        scrollView.backgroundColor = white ? .white : .black
    }

    func cancelLoads() {
        thumbnailTask?.cancel()
        loadTask?.cancel()
        earlyRead?.cancel()
        earlyRead = nil
        fullSizeTask?.cancel()
        fullSizeTask = nil
        warningTask?.cancel()
    }

    // MARK: Showing a photo

    /// Called on every SwiftUI update, so it only acts when something is new.
    func show(photo: GridPhoto, detail: PhotoDetail?, previews: PreviewStore?) {
        if photo.id != photoID {
            cancelLoads()
            photoID = photo.id
            self.detail = nil
            self.previews = previews
            originalURL = nil
            originalLocated = false
            level = .none
            isFitted = true
            zoomRequest = nil
            hasRealSize = false
            originalFrame = nil
            report(.loading)

            if let previews {
                let uuid = photo.uuid
                // Off the main actor, which is busy with the new photo for a while.
                earlyRead = Task.detached(priority: .userInitiated) {
                    await PictureWork.runForLoupe { PreviewRead(of: uuid, in: previews) }
                }
                let id = photo.id
                let url = previews.thumbnailURL(for: photo.uuid)
                let stamp = photo.renderStamp
                thumbnailTask = Task { [weak self] in
                    let image = await ThumbnailLoader.shared.image(for: url, stamp: stamp)
                    guard let self, !Task.isCancelled, self.photoID == id, self.level == .none,
                        let cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                    else { return }
                    self.setImage(cgImage, level: .thumbnail)
                }
            }
        }

        // The photo was developed meanwhile, or another app saved the file: the picture
        // shown stays until the new one is there, which then replaces it whatever its size.
        if let detail, detail.id == photo.id, let shown = self.detail,
            shown.editStamp != detail.editStamp || shown.editPending != detail.editPending
                || shown.editJSON != detail.editJSON || shown.fileStamp != detail.fileStamp
        {
            loadTask?.cancel()
            fullSizeTask?.cancel()
            fullSizeTask = nil
            self.detail = nil
            level = .none
            hasRealSize = false
        }

        if let detail, detail.id == photo.id, self.detail == nil {
            self.detail = detail
            if let size = detail.displaySize {
                hasRealSize = true
                setDocumentSize(pixelWidth: size.width, pixelHeight: size.height)
            }
            loadLarge(detail)
        }
    }

    // SwiftUI updates this view outside the selection task. The benchmark
    // supplies the callback on this instance and each load keeps its own.
    var recordLoad: (@Sendable (InteractionStage) -> Void)?

    /// The standard preview, read before the catalog has said whether it is up to date.
    private struct PreviewRead: Sendable {
        let image: DecodedImage?
        private let file: UInt64?

        init(of uuid: String, in previews: PreviewStore) {
            // The number comes first: a preview replaced while it is read counts as old.
            file = previews.fileNumber(.standard, for: uuid)
            image = file == nil ? nil : PreviewRenderer.cached(.standard, for: uuid, in: previews)
        }

        /// The picture, if the cache still holds the file it was read from.
        func current(for uuid: String, in previews: PreviewStore) -> DecodedImage? {
            previews.fileNumber(.standard, for: uuid) == file ? image : nil
        }
    }

    /// The image that fills the view: the standard preview from the cache, else a
    /// decode of the original, which then goes into the cache for the next time.
    private func loadLarge(_ detail: PhotoDetail) {
        let record = recordLoad
        record?(.loading)
        let id = detail.id
        let uuid = detail.uuid
        let previews = previews
        let settings = detail.settings
        // The cached previews of a photo that was just developed still show it as it
        // was. Until they are made again the loupe renders from the original itself.
        let isPending = detail.editPending
        let early = earlyRead
        earlyRead = nil
        loadTask = Task { [weak self] in
            // The cached preview needs no volume, so it comes first. Reading it began with
            // the photo. A preview made since then is read again: before the catalog calls
            // a photo rendered, its new preview is in place.
            record?(.cacheRead)
            let read = await withTaskCancellationHandler { await early?.value } onCancel: { early?.cancel() }
            var cached: DecodedImage? = await PictureWork.runForLoupe {
                defer { record?(.cacheReady) }
                guard let previews else { return nil }
                return read?.current(for: uuid, in: previews)
                    ?? PreviewRenderer.cached(.standard, for: uuid, in: previews)
            }
            guard let self, !Task.isCancelled, self.photoID == id else { return }
            if let shown = cached, !isPending {
                self.showLarge(shown.image, detail: detail)
            }

            let url = await Task.detached {
                VolumeLocator.fileURL(volumeUUID: detail.volumeUUID, relativePath: detail.relativePath)
            }.value
            guard !Task.isCancelled, self.photoID == id else { return }
            self.originalURL = url
            self.originalLocated = true
            if isPending {
                if url == nil, let stale = cached {
                    // Better the old state than nothing while the volume is away.
                    self.showLarge(stale.image, detail: detail)
                } else {
                    cached = nil
                }
            }

            if cached == nil, let url {
                let decoded: DecodedImage? = await PictureWork.runForLoupe {
                    record?(.decoding)
                    defer { record?(.decoded) }
                    return PreviewRenderer.render(url, level: .standard, settings: settings)
                }
                guard !Task.isCancelled, self.photoID == id else { return }
                guard let decoded else {
                    self.report(.unreadable)
                    return
                }
                self.showLarge(decoded.image, detail: detail)
                // The run that renders developed photos writes the pending ones.
                if !isPending { self.store(decoded, as: .standard, for: uuid) }
            }

            if self.level < .fitted || self.scrollView.magnification > self.fitMagnification {
                // Without the original and a standard preview a full-size preview is
                // the best there can be. Zoomed in, full size is what is wanted anyway.
                self.loadFullSizeIfNeeded()
            } else {
                self.reportSettled()
            }
        }
    }

    /// An image no smaller than the original is already complete.
    private func showLarge(_ image: CGImage, detail: PhotoDetail) {
        let longEdge = max(image.width, image.height)
        let original = detail.displaySize.map { max($0.width, $0.height) }
        let isComplete = original.map { longEdge >= $0 } ?? false
        setImage(image, level: isComplete ? .full : .fitted)
    }

    /// Every pixel, for the 100 % view: the full-size preview from the cache, else a
    /// decode of the original, which then goes into the cache.
    private func loadFullSizeIfNeeded() {
        guard level < .full, fullSizeTask == nil, originalLocated, let id = photoID, let uuid = detail?.uuid
        else { return }
        let url = originalURL
        let previews = previews
        let settings = detail?.settings
        let isPending = detail?.editPending ?? false
        if !isFitted {
            report(.loadingFullSize)
        }
        fullSizeTask = Task { [weak self] in
            let cached = await PictureWork.runForLoupe {
                isPending ? nil : previews.flatMap { PreviewRenderer.cached(.full, for: uuid, in: $0) }
            }
            var decoded = cached
            if decoded == nil, let url, !Task.isCancelled {
                decoded = await PictureWork.runForLoupe {
                    PreviewRenderer.render(url, level: .full, settings: settings)
                }
            }
            guard let self, !Task.isCancelled, self.photoID == id else { return }
            self.fullSizeTask = nil
            guard let decoded else {
                self.report(url == nil ? .offline : .unreadable)
                return
            }
            self.setImage(decoded.image, level: .full)
            self.report(.fullSize)
            if cached == nil, !isPending {
                self.store(decoded, as: .full, for: uuid)
            }
        }
    }

    /// Puts an image decoded for the loupe into the preview cache, in the background.
    private func store(_ image: DecodedImage, as level: PreviewLevel, for uuid: String) {
        guard let previews else { return }
        Task {
            await PictureWork.run { _ = try? PreviewRenderer.store(image, as: level, for: uuid, in: previews) }
        }
    }

    /// The status once nothing is loading.
    private func reportSettled() {
        if level == .full {
            report(.fullSize)
        } else if originalLocated, originalURL == nil {
            report(.offline)
        } else if level == .fitted {
            report(.fitted)
        }
    }

    private func setImage(_ image: CGImage, level newLevel: Level) {
        guard newLevel > level else { return }
        level = newLevel
        originalFrame = image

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

    /// Fit uses the available area even for images smaller than the window.
    private var fitMagnification: CGFloat {
        let document = imageLayerView.frame.size
        let available = scrollView.frame.size
        guard document.width > 0, document.height > 0, available.width > 0, available.height > 0
        else { return 1 }
        return min(available.width / document.width, available.height / document.height)
    }

    private func updateMagnificationLimits() {
        let fit = fitMagnification
        scrollView.minMagnification = min(fit, 0.05)
        scrollView.maxMagnification = max(4, fit * 2)
        if isFitted {
            scrollView.magnification = fit
        }
        applyPendingZoom()
    }

    func requestZoom(_ request: LoupeZoomRequest?) {
        zoomRequest = request
        applyPendingZoom()
    }

    private func applyPendingZoom() {
        guard let request = zoomRequest, appliedZoom != request.id,
              bounds.width > 0, bounds.height > 0, hasRealSize || level != .none else { return }
        appliedZoom = request.id
        let fit = fitMagnification
        let scale = request.action.scale(from: scrollView.magnification, fit: fit,
                                         limits: scrollView.minMagnification...scrollView.maxMagnification)
        isFitted = scale == fit
        let visible = scrollView.contentView.bounds
        scrollView.setMagnification(scale, centeredAt: NSPoint(x: visible.midX, y: visible.midY))
        if scale > fit { loadFullSizeIfNeeded() }
    }

    override func layout() {
        super.layout()
        updateMagnificationLimits()
    }

    /// Switches between fitting the view and 100 %, keeping `point` in place if given.
    /// `point` is in the clip view's coordinates.
    func toggleZoom(at point: NSPoint? = nil) {
        if isFitted {
            guard fitMagnification != 1 else { return }
            isFitted = false
            let center =
                point ?? NSPoint(x: imageLayerView.frame.midX, y: imageLayerView.frame.midY)
            scrollView.setMagnification(1, centeredAt: center)
            loadFullSizeIfNeeded()
        } else {
            isFitted = true
            scrollView.magnification = fitMagnification
            if fullSizeTask == nil {
                reportSettled()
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
        isFitted = abs(scrollView.magnification - fitMagnification) < 0.001
        if scrollView.magnification > fitMagnification {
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
        if let command = PhotoCommand.keyCommand(for: event) {
            onCommand?(command)
            return
        }
        guard event.hasNoCommandModifiers else {
            super.keyDown(with: event)
            return
        }
        if let command = PhotoCommand.browsing(for: event) {
            onCommand?(command)
            return
        }
        if event.key == .space {
            toggleZoom()
            return
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "g": onCommand?(.showGrid)
        case "z": toggleZoom()
        default: super.keyDown(with: event)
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

import AppKit
import FolioCatalog
import FolioCore
import FolioRender
import Foundation

/// The state of the develop view: the settings of the photo being developed, the
/// picture rendered from them, and the undo history.
///
/// A control that is being dragged calls `change` many times and `commit` once when
/// it is let go. Every change renders; only a commit is saved to the catalog and
/// becomes a step that ⌘Z takes back.
@MainActor
@Observable
final class DevelopModel {
    enum Status: Equatable {
        case empty
        case loading
        case ready
        /// Neither the original nor a smart preview can be reached.
        case offline
        case unreadable
        case unsupported(DevelopSettings.CompatibilityError)
    }

    /// The proportions the crop tool holds on to.
    enum Aspect: String, CaseIterable, Identifiable {
        case free, original, square, threeTwo, fourThree, fiveFour, sixteenNine

        var id: String { rawValue }

        /// Width by height for a picture in landscape, nil for none.
        func ratio(frame: CGSize) -> Double? {
            switch self {
            case .free: nil
            case .original: frame.height > 0 ? max(frame.width, frame.height) / min(frame.width, frame.height) : nil
            case .square: 1
            case .threeTwo: 1.5
            case .fourThree: 4.0 / 3
            case .fiveFour: 1.25
            case .sixteenNine: 16.0 / 9
            }
        }

        var title: String {
            switch self {
            case .free: L10n.text("Frei", en: "Free")
            case .original: L10n.text("Original", en: "Original")
            case .square: "1 : 1"
            case .threeTwo: "3 : 2"
            case .fourThree: "4 : 3"
            case .fiveFour: "5 : 4"
            case .sixteenNine: "16 : 9"
            }
        }
    }

    private(set) var assetId: Int64?
    private(set) var fileName = ""
    private(set) var status = Status.empty
    /// True if the picture comes from a smart preview because the original is away.
    private(set) var usesSmartPreview = false
    /// The settings as the controls show them.
    private(set) var settings = DevelopSettings()
    private(set) var picture: CGImage?
    private(set) var histogram: Histogram?
    /// The source's size and white balance, for the controls.
    private(set) var source: RenderSource?

    /// The crop tool is open: the picture shows its whole frame with the crop
    /// rectangle on top.
    var isCropping = false {
        didSet {
            guard oldValue != isCropping else { return }
            if isCropping {
                paintingMaskID = nil
                drawingGradientID = nil
                maskPreviewID = nil
            }
            render(draft: false)
        }
    }
    var aspect = Aspect.free
    var zoom: CGFloat = 1
    /// While held, the picture shows as it came.
    var showsOriginal = false {
        didSet {
            guard oldValue != showsOriginal else { return }
            render(draft: false)
        }
    }
    var curveChannel = DevelopSettings.CurveChannel.luma
    /// The brush mask that a drag over the picture paints into, nil while none does.
    var paintingMaskID: UUID?
    var drawingGradientID: UUID?
    /// A hover preview never enters the undo history or the catalog.
    var audition: (id: UUID, blend: DevelopSettings.Blend, opacity: Double)? {
        didSet { render(draft: false) }
    }

    func drawGradient(from start: CGPoint, to end: CGPoint) {
        guard let id = drawingGradientID, let a = sourcePoint(of: start), let b = sourcePoint(of: end),
              hypot(a.x - b.x, a.y - b.y) > 0.001 else { return }
        change(keepingMaskPreview: true) { settings in
            settings.updateMask(id) { mask in
                mask.x1 = a.x
                mask.y1 = a.y
                if mask.kind == .radial {
                    mask.x2 = max(0.01, abs(b.x - a.x))
                    mask.y2 = max(0.01, abs(b.y - a.y))
                } else {
                    mask.x2 = b.x
                    mask.y2 = b.y
                }
            }
        }
    }
    /// Presentation only. The actual frame can lag the controls during rendering.
    private(set) var displayingMask = false
    private(set) var maskDisplay = MaskDisplay.grayscale
    private(set) var sampleReady = false

    func preview(_ id: UUID?, as display: MaskDisplay = .grayscale) {
        sampleReady = false
        maskDisplay = display
        if id == maskPreviewID { render(draft: false) } else { maskPreviewID = id }
        if display == .sample {
            paintingMaskID = nil
            drawingGradientID = nil
        }
    }

    var maskPreviewID: UUID? {
        didSet {
            guard maskPreviewID != oldValue else { return }
            sampleReady = false
            if maskPreviewID != nil {
                if paintingMaskID != maskPreviewID { paintingMaskID = nil }
                showsOriginal = false
            } else {
                maskDisplay = .grayscale
            }
            render(draft: false)
        }
    }
    /// The width of the next stroke, as a share of the picture's long edge.
    var brushSize = DevelopSettings.BrushStroke.standardSize
    var brushTip = DevelopSettings.BrushTip()
    /// The next stroke takes away instead of painting. Holding Option does the same.
    var brushErases = false
    /// The long edge of the canvas in pixels. The picture is rendered at this size.
    var canvasPixelSize = 1600 {
        didSet {
            guard abs(oldValue - canvasPixelSize) > 16 else { return }
            render(draft: false)
        }
    }

    @ObservationIgnored weak var undoManager: UndoManager?
    /// Saves settings to the catalog. Set by the app model.
    @ObservationIgnored var save: ((Int64, DevelopSettings) -> Void)?

    @ObservationIgnored private var session: DevelopSession?
    /// What the catalog holds: the settings as of the last commit.
    @ObservationIgnored private var committed = DevelopSettings()
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var pendingRender: (draft: Bool, generation: Int)?
    @ObservationIgnored private var generation = 0

    var isEdited: Bool { !settings.isNeutral }

    /// The size of the frame the crop lies in, in pixels of the original.
    var frameSize: CGSize {
        guard let source else { return .zero }
        return settings.cropOrFull.frameSize(for: source.size)
    }

    /// Keep the recorded camera values for this session even after both
    /// white balance sliders have been reset and the override is gone.
    private var previewWhiteBalance: DevelopSettings.WhiteBalance?

    var startingWhiteBalance: DevelopSettings.WhiteBalance {
        previewWhiteBalance ?? source?.startingWhiteBalance
            ?? .init(temperature: DevelopSettings.WhiteBalance.daylight, tint: 0)
    }

    var whiteBalance: DevelopSettings.WhiteBalance {
        settings.whiteBalance ?? startingWhiteBalance
    }

    enum SkySelection { case idle, detecting, empty, unavailable }
    private(set) var skySelection = SkySelection.idle

    /// A failed selection must not create an edit. A late result must never
    /// follow the user to another photo, even if they return to this one.
    func selectSky() async -> UUID? {
        guard let source, skySelection != .detecting else { return nil }
        let current = generation
        let before = settings
        skySelection = .detecting
        let found = try? await PictureWork.run(qos: .userInitiated) {
            try SkyMask.shared.hasSky(in: source)
        }
        guard current == generation else { return nil }
        skySelection = .idle
        guard !Task.isCancelled, settings == before, !isCropping else { return nil }
        guard found == true else {
            skySelection = found == nil ? .unavailable : .empty
            return nil
        }
        let mask = DevelopSettings.LocalAdjustment(kind: .sky)
        paintingMaskID = nil
        drawingGradientID = nil
        apply(L10n.text("Himmel auswählen", en: "Select Sky")) { $0.masks.append(mask) }
        preview(mask.id, as: .overlay)
        return mask.id
    }

    // MARK: Opening and closing

    /// Shows a photo. Changes to the photo shown before are saved first.
    func open(_ detail: PhotoDetail, previews: PreviewStore?) {
        guard detail.id != assetId else { return }
        close()
        assetId = detail.id
        fileName = detail.fileName
        settings = detail.settings ?? DevelopSettings()
        committed = settings
        if let error = settings.compatibilityError {
            status = .unsupported(error)
            return
        }
        status = .loading
        load(detail, previews: previews)
    }

    /// Another app saved the file of the photo that is open. Its settings, the zoom and
    /// what can be undone stay, and so does the picture until the new one is there.
    func reload(_ detail: PhotoDetail, previews: PreviewStore?) {
        guard detail.id == assetId, settings.compatibilityError == nil else { return }
        load(detail, previews: previews)
    }

    private func load(_ detail: PhotoDetail, previews: PreviewStore?) {
        loadTask?.cancel()
        generation += 1
        let id = detail.id
        let smart = previews?.smartURL(for: detail.uuid)

        loadTask = Task { [weak self] in
            // Opening a RAW asks the RAW decoder for its size and white balance.
            let found = await PictureWork.run(qos: .userInitiated) { () -> (RenderSource?, Bool, Bool) in
                let original = VolumeLocator.fileURL(volumeUUID: detail.volumeUUID, relativePath: detail.relativePath)
                if let original, FileManager.default.fileExists(atPath: original.path) {
                    return (RenderSource(url: original), false, true)
                }
                if let smart, FileManager.default.fileExists(atPath: smart.path) {
                    return (RenderSource(url: smart, isStandIn: true), true, true)
                }
                return (nil, false, false)
            }
            guard let self, !Task.isCancelled, self.assetId == id else { return }
            guard let source = found.0 else {
                self.status = found.2 ? .unreadable : .offline
                return
            }
            self.source = source
            self.usesSmartPreview = found.1
            if source.isStandIn, let balance = self.settings.whiteBalance,
               let temperature = balance.asShotTemperature, let tint = balance.asShotTint {
                self.previewWhiteBalance = .init(temperature: temperature, tint: tint)
            }
            self.session = DevelopSession(source: source)
            self.render(draft: false)
        }
    }

    /// Saves what is open and lets go of it.
    func close() {
        reviewingVersion = false
        commit()
        loadTask?.cancel()
        // A render that is under way finishes; its picture is dropped because the
        // generation has moved on by then.
        generation += 1
        pendingRender = nil
        undoManager?.removeAllActions(withTarget: self)
        assetId = nil
        zoom = 1
        session = nil
        source = nil
        picture = nil
        maskPreviewID = nil
        displayingMask = false
        histogram = nil
        status = .empty
        usesSmartPreview = false
        skySelection = .idle
        previewWhiteBalance = nil
        isCropping = false
        showsOriginal = false
        paintingMaskID = nil
        drawingGradientID = nil
        audition = nil
        settings = DevelopSettings()
        committed = settings
    }

    // MARK: Changing settings

    private(set) var reviewingVersion = false

    func reviewVersion() {
        guard settings.canRecordVersion, settings == committed, !isCropping else { return }
        reviewingVersion = true
    }

    func finishVersionReview(confirm: Bool) {
        guard reviewingVersion else { return }
        reviewingVersion = false
        guard confirm, settings.canRecordVersion else { return }
        apply(L10n.text("Prozessversion festhalten", en: "Record Process Version")) {
            $0.processVersion = DevelopSettings.Process.v1.rawValue
        }
    }

    /// Changes the settings and renders. `commit` makes the change a step of its own.
    func change(keepingMaskPreview: Bool = false, _ mutate: (inout DevelopSettings) -> Void) {
        guard settings.compatibilityError == nil else { return }
        var changed = settings
        mutate(&changed)
        if changed.crop?.isIdentity == true { changed.crop = nil }
        guard changed.compatibilityError == nil, changed != settings else { return }
        reviewingVersion = false
        if skySelection != .detecting { skySelection = .idle }
        if let paintingMaskID, !changed.masks.contains(where: { $0.id == paintingMaskID && $0.kind == .brush }) {
            self.paintingMaskID = nil
        }
        if let drawingGradientID, !changed.masks.contains(where: { $0.id == drawingGradientID }) {
            self.drawingGradientID = nil
        }
        if audition != nil { audition = nil }
        settings = changed
        if !keepingMaskPreview { maskPreviewID = nil }
        // An edit ends comparison, including when a key-up went to a slider.
        if showsOriginal { showsOriginal = false } else { render(draft: true) }
    }

    /// A change that is complete in itself: a button, a menu item.
    func apply(_ name: String, keepingMaskPreview: Bool = false, _ mutate: (inout DevelopSettings) -> Void) {
        change(keepingMaskPreview: keepingMaskPreview, mutate)
        commit(name)
    }

    /// Saves the settings and notes the step for ⌘Z. Called when a control is let go.
    func commit(_ name: String? = nil) {
        guard let assetId, settings != committed else {
            // The picture a drag left behind is a draft.
            if pendingDraft { render(draft: false) }
            return
        }
        let previous = committed
        committed = settings
        save?(assetId, settings)
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.restore(previous, name: name) }
        }
        if let name { undoManager?.setActionName(name) }
        render(draft: false)
    }

    /// Changes the white balance. The first change of a RAW notes what the camera had
    /// set, so a smart preview can follow it later.
    func setWhiteBalance(temperature: Double? = nil, tint: Double? = nil) {
        let start = startingWhiteBalance
        change { settings in
            var balance = settings.whiteBalance ?? start
            if settings.whiteBalance == nil, let asShot = source?.asShot ?? previewWhiteBalance {
                balance.asShotTemperature = asShot.temperature
                balance.asShotTint = asShot.tint
            }
            if let temperature { balance.temperature = temperature }
            if let tint { balance.tint = tint }
            // Resetting the last modified component restores As Shot.
            settings.whiteBalance = balance.temperature == start.temperature && balance.tint == start.tint ? nil : balance
        }
    }

    /// Opens or closes the crop tool. Closing it commits the crop.
    func toggleCrop() {
        if isCropping {
            commit(L10n.text("Freistellen", en: "Crop"))
        }
        isCropping.toggle()
    }

    /// Read the selected source at the displayed crop and zoom. This frame is
    /// either the pre-mix colour original or the source channel encoded as grey.
    func sampleMask(at point: CGPoint) {
        guard sampleReady, let id = maskPreviewID, let picture, settings.masks.contains(where: { $0.id == id })
        else { return }
        let x = min(picture.width - 1, max(0, Int(point.x * Double(picture.width))))
        let y = min(picture.height - 1, max(0, Int(point.y * Double(picture.height))))
        let bounds = CGRect(x: x, y: y, width: 1, height: 1)
        guard let pixel = picture.cropping(to: bounds),
            let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: RenderEngine.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = context.data?.assumingMemoryBound(to: UInt8.self)
        else { return }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let color = NSColor(srgbRed: Double(data[0]) / 255, green: Double(data[1]) / 255,
                            blue: Double(data[2]) / 255, alpha: 1)
        apply(L10n.text("Auswahl aufnehmen", en: "Sample Selection"), keepingMaskPreview: true) { settings in
            settings.updateMask(id) { mask in
                if mask.selection.source == .hue {
                    mask.selection.hue = (color.hueComponent * 360).rounded()
                    mask.selection.shape = .series
                    mask.tones = .lights
                    mask.level = 1
                } else {
                    mask.selection.center = (Double(data[0]) * 100 / 255).rounded()
                    mask.selection.shape = .zone
                }
            }
        }
        preview(id, as: .overlay)
    }

    // MARK: Painting a brush mask

    /// The brush mask being painted, if it still exists: an undo may have taken it away.
    var paintingMask: DevelopSettings.LocalAdjustment? {
        guard let paintingMaskID else { return nil }
        return settings.masks.first { $0.id == paintingMaskID && $0.kind == .brush }
    }

    /// How wide the brush is on a picture shown `viewWidth` points wide.
    func brushDiameter(inViewOfWidth viewWidth: CGFloat) -> CGFloat {
        guard let source, source.size.width > 0, source.size.height > 0 else { return 0 }
        let output = settings.cropOrFull.outputSize(for: source.size)
        guard output.width > 0 else { return 0 }
        return brushSize * max(source.size.width, source.size.height) * viewWidth / output.width
    }

    /// Starts a stroke at a point of the picture shown, in shares from its top left.
    func beginStroke(at point: CGPoint, erases: Bool, straight: Bool = false) {
        guard let id = paintingMask?.id, let start = sourcePoint(of: point) else { return }
        var stroke = DevelopSettings.BrushStroke(points: [start], size: brushSize, erases: erases || brushErases)
        stroke.tip = brushTip
        if straight, let previous = paintingMask?.strokes.last?.points.last { stroke.points.insert(previous, at: 0) }
        change(keepingMaskPreview: true) { $0.updateMask(id) { $0.strokes.append(stroke) } }
    }

    /// Carries the stroke on. Points closer than a sixth of the brush to the last one
    /// are left out: they would change nothing but the size of the settings.
    func continueStroke(to point: CGPoint) {
        guard let mask = paintingMask, let last = mask.strokes.last?.points.last, let source,
            let next = sourcePoint(of: point)
        else { return }
        let longEdge = max(source.size.width, source.size.height)
        let distance = hypot((next.x - last.x) * source.size.width, (next.y - last.y) * source.size.height)
        guard distance >= brushSize * longEdge / 6 else { return }
        change(keepingMaskPreview: true) { settings in
            settings.updateMask(mask.id) { mask in
                guard let last = mask.strokes.indices.last else { return }
                mask.strokes[last].points.append(next)
            }
        }
    }

    func endStroke() {
        commit(L10n.text("Pinselstrich", en: "Brush Stroke"))
    }

    /// Makes the brush wider or narrower by one step, as the bracket keys do.
    func stepBrushSize(by steps: Int) {
        brushSize = min(max(brushSize * pow(1.25, Double(steps)), 0.005), 0.4)
    }

    private func sourcePoint(of point: CGPoint) -> CGPoint? {
        guard let source else { return nil }
        let shown = CGPoint(x: min(max(point.x, 0), 1), y: min(max(point.y, 0), 1))
        return settings.cropOrFull.sourcePoint(of: shown, size: source.size)
    }

    private func restore(_ old: DevelopSettings, name: String?) {
        reviewingVersion = false
        guard let assetId else { return }
        let current = settings
        if audition != nil { audition = nil }
        paintingMaskID = nil
        drawingGradientID = nil
        settings = old
        maskPreviewID = nil
        showsOriginal = false
        committed = old
        save?(assetId, old)
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.restore(current, name: name) }
        }
        if let name { undoManager?.setActionName(name) }
        render(draft: false)
    }

    // MARK: Rendering

    @ObservationIgnored private var pendingDraft = false

    /// Renders the picture for the settings as they are now. Only one render runs at
    /// a time; while it runs, later requests replace each other, so the picture
    /// follows a moving control as fast as the renders allow and ends on the last value.
    private func render(draft: Bool) {
        guard session != nil else { return }
        pendingRender = (draft, generation)
        guard renderTask == nil else { return }
        renderTask = Task { [weak self] in
            while let self, let request = self.pendingRender {
                self.pendingRender = nil
                guard let session = self.session else { break }
                var settings = self.showsOriginal ? DevelopSettings() : self.settings
                if let audition = self.audition {
                    settings.updateMask(audition.id) { mask in
                        mask.effect.blend = audition.blend
                        mask.effect.opacity = audition.opacity
                    }
                }
                let options = RenderOptions(
                    maxPixelSize: self.canvasPixelSize, draft: request.draft,
                    wholeFrame: self.isCropping && !self.showsOriginal)
                let preview = self.showsOriginal || self.audition != nil ? nil : self.maskPreviewID
                let display = self.maskDisplay
                let frame = await session.frame(settings, options: options, maskPreviewID: preview, maskDisplay: display)
                guard request.generation == self.generation else { continue }
                if let frame {
                    self.sampleReady = preview != nil && self.maskPreviewID == preview &&
                        display == .sample && self.maskDisplay == .sample && self.pendingRender == nil
                    self.displayingMask = preview != nil
                    self.picture = frame.picture.image
                    self.histogram = frame.histogram
                    self.status = .ready
                } else {
                    self.status = .unreadable
                }
                self.pendingDraft = request.draft
            }
            self?.renderTask = nil
        }
    }
}

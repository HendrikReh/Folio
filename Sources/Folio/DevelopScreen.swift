import AppKit
import FolioCatalog
import FolioCore
import FolioRender
import SwiftUI

/// The develop view: the picture as developed on the left, the controls on the right.
struct DevelopScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    let photo: GridPhoto

    var body: some View {
        GeometryReader { area in
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    DevelopCanvas()
                    DevelopBar(photo: photo)
                }
                ResizablePanel(.right, key: "developPanelWidth", label: L10n.text("Entwickeln", en: "Develop"),
                               initial: 300, limits: 285...max(285, min(500, area.size.width - 336))) {
                    DevelopPanel()
                }
            }
        }
        .background(Color(white: 0.13))
        .onAppear { model.develop.undoManager = undoManager }
        .onChange(of: undoManager) { _, new in model.develop.undoManager = new }
    }
}

/// The picture, fitted into the space there is, with the crop tool on top of it.
private struct DevelopCanvas: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale

    private static let padding: CGFloat = 16
    @State private var pan = CGSize.zero
    @GestureState private var translation = CGSize.zero

    var body: some View {
        let develop = model.develop
        GeometryReader { geometry in
            let space = CGSize(
                width: max(geometry.size.width - 2 * Self.padding, 10),
                height: max(geometry.size.height - 2 * Self.padding, 10))
            ZStack {
                Color(white: 0.11)
                DevelopKeyCatcher(
                    onCommand: { model.perform($0) },
                    onCrop: { develop.toggleCrop() },
                    onCompare: { develop.showsOriginal = $0 },
                    onStopPainting: { develop.paintingMaskID = nil },
                    onBrushSize: { develop.stepBrushSize(by: $0) },
                    isCropping: develop.isCropping,
                    isPainting: develop.paintingMask != nil)
                    .allowsHitTesting(develop.maskDisplay != .sample && develop.drawingGradientID == nil
                                      && develop.paintingMask == nil && !develop.isCropping)
                if let picture = develop.picture {
                    let fit = fitted(CGSize(width: picture.width, height: picture.height), into: space)
                    let size = CGSize(width: fit.width * develop.zoom, height: fit.height * develop.zoom)
                    let offset = boundedOffset(size: size, space: space, delta: translation)
                    ZStack {
                        DisplayPhoto(image: picture, showWarnings: !develop.displayingMask)
                            .frame(width: size.width, height: size.height)
                            .accessibilityLabel(develop.displayingMask
                                ? L10n.text("Maskenvorschau", en: "Mask preview")
                                : L10n.text("Entwickeltes Foto", en: "Developed photo"))
                        if develop.maskDisplay == .sample && !develop.showsOriginal {
                            SelectionSurface(develop: develop, samples: true)
                                .frame(width: size.width, height: size.height)
                        } else if develop.isCropping, !develop.showsOriginal {
                            CropOverlay(size: size).frame(width: size.width, height: size.height)
                        } else if develop.drawingGradientID != nil, !develop.showsOriginal {
                            SelectionSurface(develop: develop, samples: false)
                                .frame(width: size.width, height: size.height)
                        } else if develop.paintingMask != nil, !develop.showsOriginal {
                            BrushOverlay(size: size).frame(width: size.width, height: size.height)
                        }
                    }
                    .offset(offset)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .overlay {
                        if develop.zoom > 1 && !develop.isCropping && develop.paintingMask == nil && develop.maskDisplay != .sample && develop.drawingGradientID == nil {
                            Color.clear.contentShape(Rectangle())
                                .gesture(DragGesture().updating($translation) { value, state, _ in
                                    state = value.translation
                                }.onEnded { value in
                                    pan = boundedOffset(size: size, space: space, delta: value.translation)
                                })
                        }
                    }
                }
                switch develop.status {
                case .loading:
                    ProgressView()
                case .offline:
                    notice(
                        L10n.text("Original nicht verfügbar", en: "Original Not Available"),
                        L10n.text(
                            "Schließe das Laufwerk an, oder erstelle vorher mit „Foto › Vorschauen › Smart-Vorschauen erstellen“ eine Smart-Vorschau.",
                            en: "Connect the volume, or make a smart preview beforehand with “Photo › Previews › Make Smart Previews”."),
                        symbol: "externaldrive.badge.xmark")
                case .unsupported(let error):
                    notice(
                        L10n.text("Bearbeitung nicht unterstützt", en: "Unsupported Edit"),
                        error.localizedDescription, symbol: "lock")
                case .unreadable:
                    notice(
                        L10n.text("Original nicht lesbar", en: "Cannot Read Original"),
                        L10n.text("Die Datei lässt sich nicht dekodieren.", en: "The file cannot be decoded."),
                        symbol: "exclamationmark.triangle")
                case .empty, .ready:
                    EmptyView()
                }
            }
            .onChange(of: develop.zoom) { _, zoom in
                if zoom <= 1 { pan = .zero }
            }
            .onChange(of: develop.assetId) { pan = .zero }
            .onChange(of: max(space.width, space.height) * displayScale * max(1, develop.zoom), initial: true) { _, new in
                develop.canvasPixelSize = min(Int(new), 3200)
            }
        }
    }

    private func boundedOffset(size: CGSize, space: CGSize, delta: CGSize) -> CGSize {
        let x = max(0, (size.width - space.width) / 2)
        let y = max(0, (size.height - space.height) / 2)
        return CGSize(width: max(-x, min(x, pan.width + delta.width)),
                      height: max(-y, min(y, pan.height + delta.height)))
    }

    private func notice(_ title: String, _ text: String, symbol: String) -> some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(text))
    }

    private func fitted(_ size: CGSize, into space: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return space }
        let scale = min(space.width / size.width, space.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

/// The crop rectangle on the picture's frame: drag a corner to size it, drag inside
/// to move it.
private struct CropOverlay: View {
    @Environment(AppModel.self) private var model
    let size: CGSize

    /// The crop when the drag began.
    @State private var start: CGRect?

    private enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    var body: some View {
        let rect = model.develop.settings.cropOrFull.rect
        let shown = CGRect(
            x: rect.minX * size.width, y: rect.minY * size.height,
            width: rect.width * size.width, height: rect.height * size.height)
        ZStack(alignment: .topLeading) {
            // Everything outside the crop is dimmed.
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(shown)
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            Path { path in
                for step in 1...2 {
                    let x = shown.minX + shown.width * Double(step) / 3
                    let y = shown.minY + shown.height * Double(step) / 3
                    path.move(to: CGPoint(x: x, y: shown.minY))
                    path.addLine(to: CGPoint(x: x, y: shown.maxY))
                    path.move(to: CGPoint(x: shown.minX, y: y))
                    path.addLine(to: CGPoint(x: shown.maxX, y: y))
                }
            }
            .stroke(Color.white.opacity(0.35), lineWidth: 0.5)
            .allowsHitTesting(false)

            Rectangle()
                .fill(Color.white.opacity(0.001))
                .border(Color.white, width: 1)
                .frame(width: shown.width, height: shown.height)
                .offset(x: shown.minX, y: shown.minY)
                .gesture(drag { start, delta in
                    var moved = start
                    moved.origin.x = min(max(start.minX + delta.width, 0), 1 - start.width)
                    moved.origin.y = min(max(start.minY + delta.height, 0), 1 - start.height)
                    return moved
                })
                .accessibilityLabel(L10n.text("Ausschnitt", en: "Crop"))

            ForEach(Corner.allCases, id: \.self) { corner in
                let point = position(of: corner, in: shown)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white)
                    .frame(width: 14, height: 14)
                    .shadow(radius: 1)
                    .contentShape(Rectangle().inset(by: -8))
                    .offset(x: point.x - 7, y: point.y - 7)
                    .gesture(drag { start, delta in resized(start, corner: corner, by: delta) })
            }
        }
    }

    private func position(of corner: Corner, in rect: CGRect) -> CGPoint {
        switch corner {
        case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    /// A drag that turns the crop it started from and the distance dragged, in shares
    /// of the frame, into a new crop.
    private func drag(_ change: @escaping (CGRect, CGSize) -> CGRect) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                let develop = model.develop
                let from = start ?? develop.settings.cropOrFull.rect
                start = from
                let delta = CGSize(
                    width: value.translation.width / size.width, height: value.translation.height / size.height)
                let rect = change(from, delta)
                develop.change { settings in
                    var crop = settings.cropOrFull
                    crop.rect = rect
                    settings.crop = crop.normalized
                }
            }
            .onEnded { _ in
                start = nil
                model.develop.commit(L10n.text("Freistellen", en: "Crop"))
            }
    }

    /// Moves one corner and keeps the opposite one where it is. With fixed
    /// proportions the corner follows the larger of the two movements.
    private func resized(_ start: CGRect, corner: Corner, by delta: CGSize) -> CGRect {
        let minimum = DevelopSettings.Crop.minimumSide
        let movesLeft = corner == .topLeft || corner == .bottomLeft
        let movesTop = corner == .topLeft || corner == .topRight
        let fixedX = movesLeft ? start.maxX : start.minX
        let fixedY = movesTop ? start.maxY : start.minY
        var x = min(max((movesLeft ? start.minX : start.maxX) + delta.width, 0), 1)
        var y = min(max((movesTop ? start.minY : start.maxY) + delta.height, 0), 1)
        // The corner stays on its side of the fixed one.
        x = movesLeft ? min(x, fixedX - minimum) : max(x, fixedX + minimum)
        y = movesTop ? min(y, fixedY - minimum) : max(y, fixedY + minimum)
        var width = abs(fixedX - x)
        var height = abs(fixedY - y)

        let develop = model.develop
        let frame = develop.frameSize
        if var ratio = develop.aspect.ratio(frame: frame), frame.width > 0, frame.height > 0 {
            // A crop that stands upright keeps standing upright.
            if start.height * frame.height > start.width * frame.width { ratio = 1 / ratio }
            // Proportions in pixels, sides in shares of the frame.
            let shareRatio = ratio * frame.height / frame.width
            let roomX = movesLeft ? fixedX : 1 - fixedX
            let roomY = movesTop ? fixedY : 1 - fixedY
            if width / shareRatio >= height {
                height = width / shareRatio
            } else {
                width = height * shareRatio
            }
            let fit = min(1, roomX / width, roomY / height)
            width *= fit
            height *= fit
        }
        return CGRect(
            x: movesLeft ? fixedX - width : fixedX, y: movesTop ? fixedY - height : fixedY,
            width: width, height: height)
    }
}

/// Use the actual image bounds, including zoom and pan. The sample comes
/// from the displayed frame, while gradient endpoints map back to the source.
private struct SelectionSurface: NSViewRepresentable {
    let develop: DevelopModel
    let samples: Bool

    func makeNSView(context: Context) -> Surface { Surface() }

    func updateNSView(_ view: Surface, context: Context) {
        view.develop = develop
        view.samples = samples
        view.setAccessibilityLabel(samples
            ? L10n.text("Bildstelle aufnehmen", en: "Sample image point")
            : L10n.text("Verlauf zeichnen", en: "Draw gradient"))
    }

    final class Surface: NSView {
        weak var develop: DevelopModel?
        var samples = false
        private var start: CGPoint?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .crosshair)
        }

        private func position(_ event: NSEvent) -> CGPoint {
            let p = convert(event.locationInWindow, from: nil)
            return CGPoint(x: p.x / max(1, bounds.width), y: p.y / max(1, bounds.height))
        }

        override func mouseDown(with event: NSEvent) {
            if samples { develop?.sampleMask(at: position(event)) }
            else { start = position(event) }
        }

        override func mouseDragged(with event: NSEvent) {
            if let start { develop?.drawGradient(from: start, to: position(event)) }
        }

        override func mouseUp(with event: NSEvent) {
            guard let start else { return }
            self.start = nil
            develop?.drawGradient(from: start, to: position(event))
            develop?.commit(L10n.text("Verlauf zeichnen", en: "Draw Gradient"))
            develop?.drawingGradientID = nil
        }
    }
}

/// Paints into the brush mask being painted: a drag paints a stroke, with Option held
/// it erases. A circle shows how wide the brush is.
private struct BrushOverlay: View {
    @Environment(AppModel.self) private var model
    let size: CGSize

    @State private var pointer: CGPoint?
    @State private var isStroking = false

    var body: some View {
        let develop = model.develop
        let diameter = max(develop.brushDiameter(inViewOfWidth: size.width), 2)
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .accessibilityLabel(L10n.text("Pinselfläche", en: "Brush area"))
            if let pointer {
                Circle()
                    .stroke(Color.white, lineWidth: 1)
                    .shadow(color: .black.opacity(0.8), radius: 1)
                    .frame(width: diameter, height: diameter)
                    .offset(x: pointer.x - diameter / 2, y: pointer.y - diameter / 2)
                    .allowsHitTesting(false)
            }
        }
        .onContinuousHover { phase in
            switch phase {
            case .active(let location): pointer = location
            case .ended: pointer = nil
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    pointer = value.location
                    let share = CGPoint(x: value.location.x / size.width, y: value.location.y / size.height)
                    if isStroking {
                        develop.continueStroke(to: share)
                    } else {
                        isStroking = true
                        develop.beginStroke(at: share, erases: NSEvent.modifierFlags.contains(.option),
                                            straight: NSEvent.modifierFlags.contains(.shift))
                    }
                }
                .onEnded { _ in
                    isStroking = false
                    develop.endStroke()
                })
    }
}

/// Takes the keys of the develop view: the arrow keys step through the photos, G and
/// Escape go to the grid, E to the loupe, R opens the crop tool, and holding the
/// backslash key or M shows the picture as it came. While a brush mask is painted,
/// Escape stops painting and the bracket keys make the brush narrower and wider.
private struct DevelopKeyCatcher: NSViewRepresentable {
    let onCommand: (PhotoCommand) -> Void
    let onCrop: () -> Void
    let onCompare: (Bool) -> Void
    let onStopPainting: () -> Void
    let onBrushSize: (Int) -> Void
    let isCropping: Bool
    let isPainting: Bool

    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        update(view)
        return view
    }

    func updateNSView(_ view: KeyView, context: Context) {
        update(view)
    }

    private func update(_ view: KeyView) {
        view.onCommand = onCommand
        view.onCrop = onCrop
        view.onCompare = onCompare
        view.onStopPainting = onStopPainting
        view.onBrushSize = onBrushSize
        view.isCropping = isCropping
        view.isPainting = isPainting
    }

    final class KeyView: NSView {
        var onCommand: ((PhotoCommand) -> Void)?
        var onCrop: (() -> Void)?
        var onCompare: ((Bool) -> Void)?
        var onStopPainting: (() -> Void)?
        var onBrushSize: ((Int) -> Void)?
        var isCropping = false
        var isPainting = false

        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
        }

        override func keyDown(with event: NSEvent) {
            guard event.hasNoCommandModifiers else {
                super.keyDown(with: event)
                return
            }
            let key = event.charactersIgnoringModifiers?.lowercased()
            if isCropping, event.key == .return || event.key == .enter || event.key == .escape {
                // Return and Escape close the crop tool before anything else.
                onCrop?()
                return
            }
            if isPainting {
                switch event.key {
                case .escape:
                    onStopPainting?()
                    return
                case .leftBracket:
                    onBrushSize?(-1)
                    return
                case .rightBracket:
                    onBrushSize?(1)
                    return
                default: break
                }
            }
            if let command = PhotoCommand.browsing(for: event) {
                onCommand?(command)
                return
            }
            switch key {
            case "g": onCommand?(.showGrid)
            case "e": onCommand?(.showLoupe)
            case "d": break
            case "r": onCrop?()
            case "\\", "m": if !event.isARepeat { onCompare?(true) }
            default:
                if let command = PhotoCommand.keyCommand(for: event) {
                    onCommand?(command)
                } else {
                    super.keyDown(with: event)
                }
            }
        }

        override func keyUp(with event: NSEvent) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "\\", "m": onCompare?(false)
            default: super.keyUp(with: event)
            }
        }
    }
}

/// The line below the picture: what is shown, and the commands for the whole photo.
private struct DevelopBar: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto

    var body: some View {
        ViewThatFits(in: .horizontal) {
            controls(compact: false).labelStyle(.titleOnly)
            controls(compact: true).labelStyle(.iconOnly)
        }
        .controlSize(.small)
        .font(.callout)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Color(white: 0.13))
    }

    private func controls(compact: Bool) -> some View {
        let develop = model.develop
        return HStack(spacing: compact ? 6 : 12) {
            FilmstripToggle()
            Text(photo.fileName)
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.middle)
            if !compact, let position = model.focusedPosition {
                Text(Texts.position(position, of: model.items.count))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if develop.usesSmartPreview {
                Label(L10n.text("Smart-Vorschau", en: "Smart Preview"), systemImage: "bolt.horizontal")
                    .foregroundStyle(.secondary)
                    .help(
                        L10n.text(
                            "Das Original ist nicht angeschlossen. Entwickelt wird an der Smart-Vorschau; die Einstellungen gelten später auch für das Original.",
                            en: "The original is not connected. The smart preview is developed; the settings apply to the original later too."))
            }
            Spacer(minLength: 0)
            Group { tools(compact: compact) }
                .disabled(develop.status != .ready)
        }
    }

    @ViewBuilder private func tools(compact: Bool) -> some View {
        let develop = model.develop
        // The crop tool and the Photo menu turn the photo as well.
        if !compact { RotationButtons() }
        ZoomButtons(compact: compact)
        HStack(spacing: 6) {
            Toggle(isOn: Binding(get: { develop.showsOriginal }, set: { develop.showsOriginal = $0 })) {
                Label(L10n.text("Vorher", en: "Before"), systemImage: "eye")
            }
            .toggleStyle(.button)
            .help(L10n.text("Zeigt das Foto, wie es kam (M gedrückt halten)", en: "Shows the photo as it came (hold M)"))
            .disabled(!develop.isEdited)
            Toggle(isOn: Binding(get: { develop.isCropping }, set: { _ in develop.toggleCrop() })) {
                Label(L10n.text("Freistellen", en: "Crop"), systemImage: "crop")
            }
            .toggleStyle(.button)
            .help(L10n.text("Freistellen und ausrichten (R)", en: "Crop and straighten (R)"))
        }
        HStack(spacing: 6) {
            Button(L10n.text("Kopieren", en: "Copy"), systemImage: "doc.on.doc") { model.perform(.copySettings) }
                .help(L10n.text("Einstellungen kopieren (⇧⌘C)", en: "Copy settings (⇧⌘C)"))
            Button(L10n.text("Einfügen", en: "Paste"), systemImage: "doc.on.clipboard") { model.perform(.pasteSettings) }
                .disabled(!model.canPasteSettings)
                .help(L10n.text("Kopierte Einstellungen einfügen (⇧⌘V)", en: "Paste the copied settings (⇧⌘V)"))
            Button(L10n.text("Zurücksetzen", en: "Reset"), systemImage: "arrow.counterclockwise") { model.perform(.resetSettings) }
                .disabled(!develop.isEdited)
                .help(L10n.text("Alle Einstellungen zurücksetzen", en: "Reset all settings"))
        }
    }
}

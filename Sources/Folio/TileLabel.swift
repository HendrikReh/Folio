import AppKit

/// A line of text on a grid tile. It looks and reads like an `NSTextField` label, but
/// scrolling does not redraw it.
///
/// Whenever scrolling reaches rows that were not shown before, AppKit redraws every view in
/// the document that draws itself, even one that stays in full view (measured on macOS
/// 27.3). `NSTextField` is such a view: three labels on 667 tiles were 2,000 redraws for
/// each frame. AppKit leaves a view alone that fills its layer in `updateLayer`.
final class TileLabel: NSView {
    private let cell = NSTextFieldCell(textCell: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        // Otherwise the tile size slider would stretch the old picture.
        layerContentsRedrawPolicy = .duringViewResize
        cell.lineBreakMode = .byClipping
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var stringValue: String {
        get { cell.stringValue }
        set {
            guard newValue != cell.stringValue else { return }
            cell.stringValue = newValue
            textChanged()
        }
    }

    var attributedStringValue: NSAttributedString {
        get { cell.attributedStringValue }
        set {
            cell.attributedStringValue = newValue
            textChanged()
        }
    }

    var font: NSFont? {
        get { cell.font }
        set {
            cell.font = newValue
            textChanged()
        }
    }

    var textColor: NSColor? {
        get { cell.textColor }
        set {
            guard newValue != cell.textColor else { return }
            cell.textColor = newValue
            needsDisplay = true
        }
    }

    var lineBreakMode: NSLineBreakMode {
        get { cell.lineBreakMode }
        set {
            cell.lineBreakMode = newValue
            needsDisplay = true
        }
    }

    private func textChanged() {
        needsDisplay = true
        invalidateIntrinsicContentSize()
    }

    override func accessibilityValue() -> Any? { stringValue }

    // MARK: Size

    /// The cell keeps two points free on either side of the text. Auto Layout measures from
    /// the text, as it does for an `NSTextField`.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets(top: 0, left: 2, bottom: 0, right: 2) }

    override var intrinsicContentSize: NSSize {
        let size = cell.cellSize
        return NSSize(width: ceil(size.width) - 4, height: ceil(size.height))
    }

    // MARK: Drawing

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.contents = image(scale: layer?.contentsScale ?? 1)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    private func image(scale: CGFloat) -> CGImage? {
        guard cell.attributedStringValue.length > 0,
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int(ceil(bounds.width * scale)), height: Int(ceil(bounds.height * scale)),
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        // The cell draws from the top left corner down.
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        cell.draw(withFrame: bounds, in: self)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

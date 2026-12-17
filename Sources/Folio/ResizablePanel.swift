import FolioCore
import SwiftUI

enum PanelEdge { case left, right, bottom }

/// The saved value is a preference in points, independent of the current
/// window. A smaller window only limits the displayed size.
struct ResizablePanel<Content: View>: View {
    let edge: PanelEdge
    let label: String
    let limits: ClosedRange<CGFloat>
    let initial: CGFloat
    @AppStorage private var saved: Double
    @State private var dragging: CGFloat?
    @ViewBuilder let content: () -> Content

    init(_ edge: PanelEdge, key: String, label: String, initial: CGFloat, limits: ClosedRange<CGFloat>,
         @ViewBuilder content: @escaping () -> Content) {
        self.edge = edge
        self.label = label
        self.initial = initial
        self.limits = limits
        self.content = content
        _saved = AppStorage(wrappedValue: 0.0, key)
    }

    private func bounded(_ value: CGFloat) -> CGFloat {
        min(max(value.rounded(), limits.lowerBound), limits.upperBound)
    }

    var body: some View {
        let size = bounded(dragging ?? (saved > 0 ? saved : initial))
        let bottom = edge == .bottom
        let layout = bottom ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            if edge == .left { content().frame(width: size) }
            PanelDivider(edge: edge, size: size) { value, finished in
                if finished {
                    saved = bounded(value)
                    dragging = nil
                } else {
                    dragging = bounded(value)
                }
            }
            .frame(width: bottom ? nil : 6, height: bottom ? 6 : nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(Int(size).formatted(.number.locale(L10n.locale)))
            .accessibilityAdjustableAction { direction in
                saved = bounded(size + (direction == .increment ? 10 : -10))
            }
            if bottom {
                content().frame(height: size)
            } else if edge == .right {
                content().frame(width: size)
            }
        }
        .fixedSize(horizontal: !bottom, vertical: bottom)
    }
}

private struct PanelDivider: NSViewRepresentable {
    let edge: PanelEdge
    let size: CGFloat
    let resize: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> PanelGrip { PanelGrip() }

    func updateNSView(_ view: PanelGrip, context: Context) {
        view.edge = edge
        view.size = size
        view.resize = resize
    }
}

/// Use window coordinates so the moving divider doesn't feed back into its own drag.
final class PanelGrip: NSView {
    var edge: PanelEdge = .left
    var size: CGFloat = 0
    var resize: ((CGFloat, Bool) -> Void)?
    private var start: (point: NSPoint, size: CGFloat)?

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: edge == .bottom ? .resizeUpDown : .resizeLeftRight)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.11, alpha: 1).setFill()
        bounds.fill()
        let horizontal = edge == .bottom
        let mark = NSRect(x: bounds.midX - (horizontal ? 14 : 1), y: bounds.midY - (horizontal ? 1 : 14),
                          width: horizontal ? 28 : 2, height: horizontal ? 2 : 28)
        NSColor(white: 0.5, alpha: 1).setFill()
        NSBezierPath(roundedRect: mark, xRadius: 1, yRadius: 1).fill()
    }

    override func mouseDown(with event: NSEvent) {
        start = (event.locationInWindow, size)
    }

    override func mouseDragged(with event: NSEvent) { move(event, finished: false) }

    override func mouseUp(with event: NSEvent) {
        move(event, finished: true)
        start = nil
    }

    private func move(_ event: NSEvent, finished: Bool) {
        guard let start else { return }
        let point = event.locationInWindow
        let delta = switch edge {
        case .left: point.x - start.point.x
        case .right: start.point.x - point.x
        case .bottom: point.y - start.point.y
        }
        resize?(start.size + delta, finished)
    }
}

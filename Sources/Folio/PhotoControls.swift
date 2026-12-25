import FolioCore
import SwiftUI

extension DevelopSettings.QuarterTurn {
    var title: String {
        self == .left ? L10n.text("Links drehen", en: "Rotate Left") : L10n.text("Rechts drehen", en: "Rotate Right")
    }

    /// With ⌘, as in Lightroom.
    var shortcut: KeyEquivalent { self == .left ? "[" : "]" }
}

struct RotationButtons: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DevelopSettings.QuarterTurn.allCases, id: \.self) { turn in
                Button { model.perform(.rotate(turn)) } label: {
                    Label(turn.title, systemImage: turn == .left ? "rotate.left" : "rotate.right")
                        .labelStyle(.iconOnly)
                }
                .help(turn.title)
            }
        }
        .buttonStyle(BarButtonStyle())
        .disabled(!model.canRate)
    }
}

enum PhotoZoom: CaseIterable {
    case out, fit, zoomIn

    var title: String {
        switch self {
        case .out: L10n.text("Verkleinern", en: "Zoom Out")
        case .fit: L10n.text("Einpassen", en: "Fit to Screen")
        case .zoomIn: L10n.text("Vergrößern", en: "Zoom In")
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .out: "-"
        case .fit: "0"
        case .zoomIn: "+"
        }
    }

    func scale(from current: CGFloat, fit: CGFloat, limits: ClosedRange<CGFloat>) -> CGFloat {
        let target: CGFloat
        switch self {
        case .out: target = current / sqrt(2)
        case .fit: return fit
        case .zoomIn: target = current * sqrt(2)
        }
        // Stop at Fit and 100% when stepping past them.
        let stops = self == .out ? [max(1, fit), min(1, fit)] : [min(1, fit), max(1, fit)]
        for stop in stops where abs(current - stop) > 0.00001 {
            if current < stop && target >= stop || current > stop && target <= stop { return stop }
        }
        return max(limits.lowerBound, min(limits.upperBound, target))
    }
}

/// A request may open the loupe before it knows the photo's dimensions.
struct LoupeZoomRequest: Equatable {
    let id = UUID()
    let action: PhotoZoom
}

/// The View menu holds the shortcuts for these.
struct ZoomButtons: View {
    @Environment(AppModel.self) private var model
    /// Shows a symbol instead of the word for fitting the photo.
    var compact = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PhotoZoom.allCases, id: \.self) { action in
                Button { model.perform(.zoom(action)) } label: {
                    if action == .fit, compact {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    } else if action == .fit {
                        Text(L10n.text("Einpassen", en: "Fit")).fixedSize()
                    } else {
                        Image(systemName: action == .out ? "minus.magnifyingglass" : "plus.magnifyingglass")
                    }
                }
                .help(action.title)
                .accessibilityLabel(action.title)
            }
        }
        .buttonStyle(BarButtonStyle())
        .disabled(model.items.isEmpty)
    }
}

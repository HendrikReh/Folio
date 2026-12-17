import FolioCatalog
import FolioCore
import SwiftUI

extension PhotoColor {
    static var menuTitle: String { L10n.text("Farbmarkierung", en: "Color Label") }

    var title: String {
        switch self {
        case .unlabeled: L10n.text("Ohne Farbe", en: "No Color")
        case .red: L10n.text("Rot", en: "Red")
        case .blue: L10n.text("Blau", en: "Blue")
        case .yellow: L10n.text("Gelb", en: "Yellow")
        case .green: L10n.text("Grün", en: "Green")
        case .cyan: L10n.text("Cyan", en: "Cyan")
        }
    }

    var swatch: NSColor {
        switch self {
        case .unlabeled: .clear
        case .red: .systemRed
        case .blue: .systemBlue
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .cyan: .cyan
        }
    }
}

struct ColorLabels: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto

    var body: some View {
        HStack(spacing: 7) {
            ForEach(PhotoColor.allCases, id: \.self) { label in
                Button { model.perform(.colorLabel(label)) } label: {
                    ZStack {
                        if label == .unlabeled {
                            Image(systemName: "circle.slash").foregroundStyle(.secondary)
                        } else {
                            Circle().fill(Color(nsColor: label.swatch)).padding(4)
                        }
                        if photo.colorLabel == label {
                            Circle().strokeBorder(.primary, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 23, height: 23)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(label.title)
                .accessibilityLabel(label.title)
                .accessibilityAddTraits(photo.colorLabel == label ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}

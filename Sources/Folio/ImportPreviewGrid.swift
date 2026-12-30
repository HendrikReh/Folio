import AppKit
import FolioCore
import FolioImport
import SwiftUI

/// The photos of the import preview with a checkbox each. An `NSCollectionView` like the
/// library's grid, because a folder can hold as many photos as a library.
struct ImportPreviewGrid: NSViewRepresentable {
    let preview: ImportPreview
    // Passed on their own, so a change of either updates the grid.
    let visible: [Int]
    let ticks: [Bool]
    let generation: Int
    let size: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(preview) }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 6
        layout.minimumLineSpacing = 6
        layout.sectionInset = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)

        let view = ImportPreviewCollectionView()
        view.collectionViewLayout = layout
        view.isSelectable = true
        view.allowsMultipleSelection = true
        view.backgroundColors = [NSColor(white: 0.12, alpha: 1)]
        view.register(ImportPreviewItem.self, forItemWithIdentifier: ImportPreviewItem.identifier)
        view.dataSource = context.coordinator
        view.setAccessibilityLabel(L10n.text("Gefundene Fotos", en: "Photos found"))
        view.onTick = { [weak coordinator = context.coordinator] in coordinator?.tickSelection($0) }
        context.coordinator.view = view

        let scrollView = NSScrollView()
        scrollView.documentView = view
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.update(visible: visible, ticks: ticks, generation: generation, size: size)
    }

    @MainActor
    final class Coordinator: NSObject, NSCollectionViewDataSource {
        weak var view: ImportPreviewCollectionView?
        private let preview: ImportPreview
        private var visible: [Int] = []
        private var ticks: [Bool] = []
        private var generation = 0

        init(_ preview: ImportPreview) { self.preview = preview }

        func update(visible: [Int], ticks: [Bool], generation: Int, size: CGFloat) {
            guard let view else { return }
            let itemSize = NSSize(width: size, height: size + 20)
            if let layout = view.collectionViewLayout as? NSCollectionViewFlowLayout, layout.itemSize != itemSize {
                layout.itemSize = itemSize
            }
            let hasNewTicks = ticks != self.ticks
            self.ticks = ticks
            if visible != self.visible {
                self.visible = visible
                view.reloadData()
                if !visible.isEmpty { view.scroll(.zero) }
            } else if hasNewTicks || generation != self.generation {
                for path in view.indexPathsForVisibleItems() where path.item < visible.count {
                    let cell = view.item(at: path) as? ImportPreviewItem
                    let position = visible[path.item]
                    cell?.isTicked = ticks[position]
                    if generation != self.generation {
                        cell?.showStatus(preview.candidates.files[position], canTick: preview.canTick(position))
                    }
                }
            }
            self.generation = generation
        }

        /// Space, P and X work on the selection. Nil turns it to the other side: ticked, unless
        /// every photo of it is ticked already.
        func tickSelection(_ isTicked: Bool?) {
            guard let view else { return }
            let positions = view.selectionIndexPaths.map { visible[$0.item] }.filter(preview.canTick)
            preview.setTicks(positions, to: isTicked ?? !positions.allSatisfy { preview.ticks[$0] })
        }

        /// A checkbox within the selection stands for all of it.
        private func tick(_ item: ImportPreviewItem, _ isTicked: Bool) {
            guard let view, let path = view.indexPath(for: item), path.item < visible.count else { return }
            let paths = view.selectionIndexPaths.contains(path) ? view.selectionIndexPaths : [path]
            preview.setTicks(paths.map { visible[$0.item] }, to: isTicked)
        }

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
            visible.count
        }

        func collectionView(
            _ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath
        ) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: ImportPreviewItem.identifier, for: indexPath)
            if let cell = item as? ImportPreviewItem {
                let position = visible[indexPath.item]
                cell.show(
                    preview.candidates.files[position], canTick: preview.canTick(position),
                    thumbnails: preview.thumbnails)
                cell.isTicked = ticks[position]
                cell.onTick = { [weak self, weak cell] isTicked in
                    if let cell { self?.tick(cell, isTicked) }
                }
            }
            return item
        }
    }
}

/// Adds the keys to `NSCollectionView`: Space turns the ticks of the selection, P sets and
/// X or U removes them, as the same keys flag photos in the library.
final class ImportPreviewCollectionView: NSCollectionView {
    var onTick: ((Bool?) -> Void)?

    override func keyDown(with event: NSEvent) {
        guard event.hasNoCommandModifiers else { return super.keyDown(with: event) }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case " ": onTick?(nil)
        case "p": onTick?(true)
        case "x", "u": onTick?(false)
        default: super.keyDown(with: event)
        }
    }
}

final class ImportPreviewItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("ImportPreviewItem")

    var onTick: ((Bool) -> Void)?
    var isTicked = false { didSet { updateTick() } }

    private let picture = NSImageView()
    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let nameLabel = NSTextField(labelWithString: "")
    private let stateLabel = NSTextField(labelWithString: "")
    private var status: String?
    private var isUnreadable = false
    private var loadTask: Task<Void, Never>?

    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        view.layer?.cornerRadius = 4
        picture.imageScaling = .scaleProportionallyUpOrDown
        // The cell sets the size. Otherwise a picture larger than its cell pushes the rest out.
        for direction in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            picture.setContentCompressionResistancePriority(.init(1), for: direction)
            picture.setContentHuggingPriority(.init(1), for: direction)
        }
        checkbox.target = self
        checkbox.action = #selector(checkboxClicked)
        checkbox.setContentHuggingPriority(.required, for: .horizontal)
        nameLabel.font = .systemFont(ofSize: 10, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        stateLabel.font = .systemFont(ofSize: 10, weight: .semibold)
        stateLabel.textColor = .white
        stateLabel.drawsBackground = true
        stateLabel.backgroundColor = NSColor.black.withAlphaComponent(0.7)
        for part in [picture, checkbox, nameLabel, stateLabel] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            picture.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            picture.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            picture.bottomAnchor.constraint(equalTo: checkbox.topAnchor, constant: -4),
            checkbox.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            checkbox.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
            nameLabel.leadingAnchor.constraint(equalTo: checkbox.trailingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            nameLabel.centerYAnchor.constraint(equalTo: checkbox.centerYAnchor),
            stateLabel.centerXAnchor.constraint(equalTo: picture.centerXAnchor),
            stateLabel.bottomAnchor.constraint(equalTo: picture.bottomAnchor, constant: -4),
        ])
        updateSelection()
    }

    override var isSelected: Bool {
        didSet { if isViewLoaded { updateSelection() } }
    }

    private func updateSelection() {
        view.layer?.backgroundColor = NSColor(white: isSelected ? 0.42 : 0.2, alpha: 1).cgColor
        view.layer?.borderColor = NSColor.controlAccentColor.cgColor
        view.layer?.borderWidth = isSelected ? 2 : 0
    }

    private func updateTick() {
        checkbox.state = isTicked ? .on : .off
        picture.alphaValue = isTicked ? 1 : 0.35
    }

    @objc private func checkboxClicked() { onTick?(checkbox.state == .on) }

    override func prepareForReuse() {
        super.prepareForReuse()
        loadTask?.cancel()
        picture.image = nil
        onTick = nil
    }

    func showStatus(_ file: ImportCandidates.File, canTick: Bool) {
        status = file.copyCheck?.title ?? file.state.title
        updateStatus(canTick: canTick)
    }

    private func updateStatus(canTick: Bool) {
        let title = isUnreadable ? L10n.text("Nicht lesbar", en: "Cannot be read") : status
        stateLabel.stringValue = title.map { " \($0) " } ?? ""
        stateLabel.isHidden = title == nil
        checkbox.isEnabled = canTick
        checkbox.setAccessibilityLabel([nameLabel.stringValue, title].compactMap { $0 }.joined(separator: ", "))
    }

    func show(_ file: ImportCandidates.File, canTick: Bool, thumbnails: ImportThumbnails) {
        let name = file.url.lastPathComponent
        isUnreadable = false
        nameLabel.stringValue = name
        view.toolTip = file.url.path(percentEncoded: false)
        showStatus(file, canTick: canTick)
        picture.setAccessibilityLabel(name)
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let result = await thumbnails.thumbnail(of: file.url)
            guard !Task.isCancelled, let self else { return }
            switch result {
            case .image(let image): picture.image = image
            case .unreadable:
                picture.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
                isUnreadable = true
                updateStatus(canTick: checkbox.isEnabled)
            case .cancelled: break
            }
        }
    }
}

extension ImportCandidates.State {
    /// What the preview writes on a photo. Nothing on a new one.
    var title: String? {
        switch self {
        case .new: nil
        case .changed: L10n.text("Geändert", en: "Changed")
        case .inCatalog: L10n.text("Im Katalog", en: "In the catalog")
        case .excluded: L10n.text("Ausgeschlossen", en: "Excluded")
        }
    }
}

import FolioCatalog
import FolioCore
import MapKit
import SwiftUI

/// The photos the filter matches on a map. Photos that lie close together share one
/// mark with their number; a click on it shows them in the grid.
struct PhotoMap: View {
    @Environment(AppModel.self) private var model
    @State private var position = MapCameraPosition.automatic
    /// The part of the world the map shows, once it has said so.
    @State private var span: Double?
    @FocusState private var hasFocus: Bool

    /// About this many marks fit across the map.
    private static let columns = 14.0

    var body: some View {
        let clusters = GeoCluster.make(model.mapPoints, cellSize: cellSize)

        Map(position: $position) {
            ForEach(clusters) { cluster in
                Annotation(
                    "", coordinate: CLLocationCoordinate2D(latitude: cluster.latitude, longitude: cluster.longitude)
                ) {
                    Button {
                        model.showPhotos(in: cluster.area)
                    } label: {
                        Text(cluster.count.formatted(.number.locale(L10n.locale)))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .frame(minWidth: 26)
                            .background(Color.accentColor, in: Capsule())
                            .overlay(Capsule().stroke(.white, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .help(Texts.photoCount(cluster.count))
                    .accessibilityLabel(Texts.photoCount(cluster.count))
                }
            }
        }
        .mapStyle(.standard)
        .onMapCameraChange(frequency: .onEnd) { context in
            span = context.region.span.longitudeDelta
        }
        .onChange(of: model.mapPoints) { showAllPoints() }
        .focusable()
        .focusEffectDisabled()
        .focused($hasFocus)
        .onAppear {
            hasFocus = true
            showAllPoints()
        }
        .onKeyPress(.escape) {
            model.perform(.showGrid)
            return .handled
        }
        .onKeyPress(characters: .letters) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            switch press.characters.lowercased() {
            case "g": model.perform(.showGrid)
            case "e": model.perform(.showLoupe)
            default: return .ignored
            }
            return .handled
        }
        // At the top, where it covers no mark: the map puts its own things at the bottom.
        .overlay(alignment: .top) {
            Text(caption)
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .padding(.top, 12)
        }
        .overlay {
            if model.mapPoints.isEmpty, !model.isLoadingMap {
                ContentUnavailableView(
                    L10n.text("Keine Fotos mit Ort", en: "No Photos with a Place"),
                    systemImage: "mappin.slash",
                    description: Text(
                        L10n.text(
                            "Die Karte zeigt Fotos, in denen die Kamera den Aufnahmeort gespeichert hat.",
                            en: "The map shows photos in which the camera stored where they were taken.")
                    )
                )
                .background(.background)
            }
        }
    }

    /// Shows the part of the world that holds every photo, with room around it so
    /// that no mark sits on the edge.
    private func showAllPoints() {
        let latitudes = model.mapPoints.map(\.latitude)
        let longitudes = model.mapPoints.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
            let west = longitudes.min(), let east = longitudes.max()
        else {
            position = .automatic
            return
        }
        span = nil
        // In the map's own projection, where the same margin looks the same north and south.
        let corner = MKMapPoint(CLLocationCoordinate2D(latitude: north, longitude: west))
        let opposite = MKMapPoint(CLLocationCoordinate2D(latitude: south, longitude: east))
        let rect = MKMapRect(
            x: corner.x, y: corner.y, width: opposite.x - corner.x, height: opposite.y - corner.y)
        // At least a few kilometres, so one place alone is not shown house by house.
        let margin = max(rect.size.width, rect.size.height) * 0.2 + 40_000
        position = .rect(rect.insetBy(dx: -margin, dy: -margin))
    }

    /// Before the map has said what it shows: as if it showed every photo.
    private var cellSize: Double {
        if let span { return span / Self.columns }
        let longitudes = model.mapPoints.map(\.longitude)
        guard let low = longitudes.min(), let high = longitudes.max() else { return 1 }
        return max(high - low, 0.01) * 1.3 / Self.columns
    }

    private var caption: String {
        let count = Texts.photoCount(model.mapPoints.count)
        return L10n.text(
            "\(count) mit Ort · Ein Klick auf eine Zahl zeigt ihre Fotos",
            en: "\(count) with a place · Click a number to show its photos")
    }
}

/// Says how far the analysis has got, and what the last command of this kind found.
struct InsightStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.isAnalysing, let progress = model.analysisProgress, progress.total > 0 {
            HStack(spacing: 12) {
                ProgressView(value: progress.fraction)
                    .frame(width: 160)
                Text(
                    L10n.text(
                        "Analysiere Fotos: \(progress.analysed + progress.failed) von \(progress.total)",
                        en: "Analysing photos: \(progress.analysed + progress.failed) of \(progress.total)")
                )
                .font(.callout)
                .monospacedDigit()
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        } else if let note = model.insightNote {
            HStack(spacing: 12) {
                Image(systemName: "sparkle.magnifyingglass")
                Text(note)
                    .font(.callout)
                    .lineLimit(1)
                Spacer()
                Button {
                    model.insightNote = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help(L10n.text("Meldung schließen", en: "Dismiss"))
                .accessibilityLabel(L10n.text("Meldung schließen", en: "Dismiss"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }
}

extension View {
    /// Offers to switch the analysis on when a command needs it.
    func insightAlerts() -> some View {
        modifier(InsightAlerts())
    }
}

private struct InsightAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content.alert(
            L10n.text("Fotos analysieren?", en: "Analyse the photos?"),
            isPresented: $model.showsAnalysisOffer
        ) {
            Button(L10n.text("Analysieren", en: "Analyse")) { model.setAnalysisEnabled(true) }
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
        } message: {
            Text(
                L10n.text(
                    "Um ähnliche Fotos zu finden, sieht sich Folio einmal die Miniatur jedes Fotos an. Das läuft im Hintergrund auf diesem Mac und lässt sich in den Einstellungen wieder abschalten. Rufe den Befehl danach noch einmal auf.",
                    en: "To find similar photos, Folio looks at the thumbnail of every photo once. That runs in the background on this Mac and can be switched off again in the settings. Call the command again afterwards."
                )
            )
        }
    }
}

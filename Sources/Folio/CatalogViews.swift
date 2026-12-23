import FolioCatalog
import FolioCore
import SwiftUI

/// The part of the File menu about catalogs.
struct CatalogMenu: View {
    let model: AppModel

    var body: some View {
        Group {
            Button(L10n.text("Neuer Katalog …", en: "New Catalog …")) { model.chooseNewCatalog() }
            Button(L10n.text("Katalog öffnen …", en: "Open Catalog …")) { model.chooseCatalogToOpen() }
            Menu(L10n.text("Letzte Kataloge", en: "Recent Catalogs")) {
                ForEach(model.otherCatalogs, id: \.self) { url in
                    Button(model.menuTitle(of: url)) { model.open(catalogAt: url) }
                }
                Divider()
                Button(L10n.text("Einträge löschen", en: "Clear Menu")) { model.clearRecentCatalogs() }
            }
            .disabled(model.otherCatalogs.isEmpty)
        }
        .disabled(model.preventsSwitching)
        Divider()
    }
}

/// Shown in place of the library when no catalog could be opened. Folio asks here
/// rather than start with an empty catalog, which would look like a lost library.
struct CatalogProblemView: View {
    @Environment(AppModel.self) private var model
    let problem: CatalogProblem

    var body: some View {
        ContentUnavailableView {
            Label(
                problem.isMissing
                    ? L10n.text("Katalog „\(Catalog.name(of: problem.url))“ nicht gefunden",
                                en: "Catalog “\(Catalog.name(of: problem.url))” Not Found")
                    : L10n.text("Katalog „\(Catalog.name(of: problem.url))“ lässt sich nicht öffnen",
                                en: "Catalog “\(Catalog.name(of: problem.url))” Cannot Be Opened"),
                systemImage: problem.isMissing ? "externaldrive.badge.questionmark" : "exclamationmark.triangle")
        } description: {
            Text(problem.message)
            Text(problem.url.path).font(.callout).textSelection(.enabled)
        } actions: {
            VStack(spacing: 12) {
                Button(L10n.text("Erneut versuchen", en: "Try Again")) { model.retryCatalog() }
                    .buttonStyle(.borderedProminent)
                HStack {
                    Button(L10n.text("Katalog öffnen …", en: "Open Catalog …")) { model.chooseCatalogToOpen() }
                    Button(L10n.text("Neuer Katalog …", en: "New Catalog …")) { model.chooseNewCatalog() }
                }
                let others = available
                if !others.isEmpty {
                    VStack(spacing: 6) {
                        Text(L10n.text("Zuletzt geöffnet", en: "Recently opened")).foregroundStyle(.secondary)
                        ForEach(others, id: \.self) { url in
                            Button(model.menuTitle(of: url)) { model.open(catalogAt: url) }.buttonStyle(.link)
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var available: [URL] {
        model.recentCatalogs.filter { !CatalogHistory.isSame($0, problem.url) && Catalog.exists(at: $0) }
    }
}

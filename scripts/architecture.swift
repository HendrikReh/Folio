// Run with check-architecture.sh. Use the parser shipped with the active Xcode.
import Foundation
import SwiftParser
import SwiftSyntax

let allowed: [String: Set<String>] = [
    "FolioCore": [],
    "FolioCatalog": ["FolioCore", "GRDB"],
    "FolioRender": ["FolioCore"],
    "FolioImport": ["FolioCore", "FolioCatalog", "FolioRender", "GRDB"],
    "Folio": ["FolioCore", "FolioCatalog", "FolioRender", "FolioImport", "GRDB"],
    "folio-cli": ["FolioCore", "FolioCatalog", "FolioRender", "FolioImport", "ArgumentParser"],
]

func forbidden(_ module: String, _ dependency: String) -> Bool {
    allowed[module]?.contains(dependency) == false
}

final class Rules: SyntaxVisitor {
    let module: String
    var failures: [(AbsolutePosition, String)] = []

    init(module: String) {
        self.module = module
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.path.first?.name.text, allowed[name] != nil, forbidden(module, name) {
            failures.append((node.positionAfterSkippingLeadingTrivia, "Unexpected import of \(name) in \(module)"))
        }
        return .skipChildren
    }

    // Stop at the nearest execution boundary. A Task inside PictureWork
    // leaves its dispatch thread, and PictureWork inside a Task is safe.
    private func unguarded(_ call: FunctionCallExprSyntax) -> Bool {
        var next = call.parent
        while let node = next {
            if let outer = node.as(FunctionCallExprSyntax.self) {
                let name = outer.calledExpression.trimmedDescription
                if ["PictureWork.run", "PictureWork.runUnlessCancelled", "PictureWork.forEach",
                    "PictureWork.map", "PictureWork.runForLoupe"].contains(name) { return false }
                if ["Task", "Task.detached", "Task.init", "group.addTask"].contains(name) { return true }
            }
            if let function = node.as(FunctionDeclSyntax.self) {
                return function.signature.effectSpecifiers?.asyncSpecifier != nil
            }
            next = node.parent
        }
        return false
    }

    private func isInside(_ type: String, _ call: FunctionCallExprSyntax) -> Bool {
        sequence(first: Syntax(call), next: \.parent).contains { $0.as(StructDeclSyntax.self)?.name.text == type }
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.calledExpression.trimmedDescription
        let method = node.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        func fail(_ message: String) { failures.append((node.positionAfterSkippingLeadingTrivia, message)) }
        if ["RenderEngine.shared.develop", "PreviewRenderer.render", "DevelopPipeline.decode",
            "CGImageSourceCreateImageAtIndex", "CGImageDestinationFinalize"].contains(name), unguarded(node) {
            fail("Run blocking \(name) through PictureWork")
        }
        if method == "trashItem" || method == "recycle" {
            fail("Do not trash originals")
        }
        if method == "removeItem" || method == "moveItem" || method == "replaceItemAt",
           let first = node.arguments.first?.expression.trimmedDescription,
           ["original", "originalURL", "source", "sourceURL", "source.url"].contains(first) {
            fail("Do not mutate a source file")
        }
        if method == "decode", node.arguments.contains(where: { $0.label?.text == "forKey" }) {
            var next = node.parent
            while let parent = next {
                if let type = parent.as(StructDeclSyntax.self) {
                    if ["PhotoFilter", "ExportOptions", "DevelopSettings"].contains(type.name.text) {
                        fail("Use a backward-compatible default for stored settings")
                    }
                    break
                }
                next = parent.parent
            }
        }
        if module == "Folio", name == "List", !isInside("SteadyList", node) {
            fail("Use SteadyList instead of List")
        }
        if module == "Folio", ["Text", "Label", "Button", "Toggle", "Picker"].contains(name),
           let literal = node.arguments.first?.expression.as(StringLiteralExprSyntax.self),
           let text = literal.representedLiteralValue, text.contains(where: { $0.isLetter }),
           !["{name}", "OK", "JPEG", "HEIC", "TIFF (16 Bit)", "PNG", "DNG", "sRGB", "Display P3"].contains(text) {
            fail("Localize the \(name) title with L10n.text")
        }
        return .visitChildren
    }
}

// Exercise each rule and its closest permitted counterpart on every run.
precondition(forbidden("FolioCatalog", "FolioRender") && forbidden("FolioRender", "FolioCatalog"))
for source in [
    "import FolioCatalog",
    "Task.detached { PreviewRenderer.render(file) }",
    "func work() async { RenderEngine.shared.develop(raw) }",
    "manager.trashItem(at: photo)", "manager.removeItem(at: original)",
    "struct PhotoFilter { func read() { c.decode(Int.self, forKey: .stars) } }",
    #"Button("Delete") {}"#, "List(rows) { Row($0) }",
] {
    let rules = Rules(module: source.hasPrefix("import") ? "FolioRender" : "Folio")
    rules.walk(Parser.parse(source: source))
    precondition(rules.failures.count == 1, source)
}
let safe = Rules(module: "Folio")
safe.walk(Parser.parse(source: #"""
// manager.trashItem(at: photo)
let example = "Task { PreviewRenderer.render(file) }"
Task { await PictureWork.run { PreviewRenderer.render(file) } }
manager.removeItem(at: temporary)
Text(verbatim: "{name}")
struct PhotoFilter { func read() { c.decodeIfPresent(Int.self, forKey: .stars) } }
Button(L10n.text("Löschen", en: "Delete")) {}
struct SteadyList { var body: some View { List { rows() } } }
"""#))
precondition(safe.failures.isEmpty)

let data = FileHandle.standardInput.readDataToEndOfFile()
guard let package = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let targets = package["targets"] as? [[String: Any]] else {
    print("Package.swift: error: cannot read SwiftPM targets")
    exit(1)
}
var errors = 0
for module in allowed.keys.sorted() {
    guard let target = targets.first(where: { $0["name"] as? String == module }),
          let dependencies = target["dependencies"] as? [[String: [Any]]] else {
        print("Package.swift: error: missing target or unexpected manifest for \(module)")
        errors += 1
        continue
    }
    for dependency in dependencies {
        let name = dependency.values.first?.first as? String ?? "unknown"
        if forbidden(module, name) {
            print("Package.swift: error: unexpected dependency \(module) -> \(name)")
            errors += 1
        }
    }
    let directory = "Sources/\(module)"
    for file in try FileManager.default.subpathsOfDirectory(atPath: directory).sorted() where file.hasSuffix(".swift") {
        let path = "\(directory)/\(file)"
        let tree = Parser.parse(source: try String(contentsOfFile: path, encoding: .utf8))
        let rules = Rules(module: module)
        rules.walk(tree)
        for (position, reason) in rules.failures {
            let location = SourceLocationConverter(fileName: path, tree: tree).location(for: position)
            print("\(path):\(location.line): error: \(reason)")
            errors += 1
        }
    }
}
if errors > 0 { exit(1) }
print("Architecture checks passed.")

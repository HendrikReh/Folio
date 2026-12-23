import AppKit
import FolioCatalog
import FolioCore

/// The details the About dialog lists and copies for a bug report. No user names, no
/// folders, nothing that identifies the Mac.
struct AboutInfo {
    struct Detail: Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    /// Nil if nobody knows which commit the app was built from.
    var commit: String?
    /// The build contains changes that are not in the commit.
    var isModified = false
    var isDebugBuild: Bool
    var system: String
    var mac: String
    var architecture: String
    var catalogSchema: String

    var details: [Detail] {
        [
            Detail(title: L10n.text("Version", en: "Version"), value: AppInfo.version),
            Detail(title: L10n.text("Commit", en: "Commit"), value: commitText),
            Detail(title: L10n.text("Build", en: "Build"), value: isDebugBuild ? "Debug" : "Release"),
            Detail(title: "macOS", value: system),
            Detail(title: "Mac", value: "\(mac), \(architecture)"),
            Detail(title: L10n.text("Katalogschema", en: "Catalog schema"), value: catalogSchema),
        ]
    }

    /// What the button copies.
    var text: String {
        ([AppInfo.name] + details.map { "\($0.title): \($0.value)" }).joined(separator: "\n")
    }

    func copy(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private var commitText: String {
        guard let commit else { return L10n.text("unbekannt", en: "unknown") }
        return isModified ? L10n.text("\(commit), danach geändert", en: "\(commit), modified since") : commit
    }
}

extension AboutInfo {
    /// This app on this Mac.
    static var current: AboutInfo {
        #if DEBUG
            let isDebugBuild = true
        #else
            let isDebugBuild = false
        #endif
        #if arch(arm64)
            let architecture = "arm64"
        #else
            let architecture = "x86_64"
        #endif
        return AboutInfo(
            commit: commit(
                built: BuildCommit.id,
                bundled: Bundle.main.object(forInfoDictionaryKey: AppInfo.commitKey) as? String),
            isModified: BuildCommit.isModified, isDebugBuild: isDebugBuild,
            system: "\(systemValue("kern.osproductversion")) (\(systemValue("kern.osversion")))",
            mac: "\(systemValue("machdep.cpu.brand_string")) (\(systemValue("hw.model")))",
            architecture: architecture, catalogSchema: Catalog.schemaVersion)
    }

    /// What was compiled in comes first: a bundle put together by hand may still carry the
    /// Info.plist of an older build. Shortened to the 12 characters a release names.
    static func commit(built: String, bundled: String?) -> String? {
        [built, bundled ?? ""].first { !$0.isEmpty }.map { String($0.prefix(12)) }
    }

    private static func systemValue(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0 else { return "?" }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return "?" }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}

import FolioCatalog
import FolioCore
import Foundation
import ImageIO

/// Title, description and people in XMP, for sidecars, the import and the export.
///
/// People go in twice. `Iptc4xmpExt:PersonInImage` lists the names. `mwg-rs:Regions`
/// says where each face is, as the Metadata Working Group's guidelines 2.0 (section 5.9
/// and appendix C) describe it: a bag of regions, each with its `stArea` centre, width
/// and height in shares of the picture as stored, before the EXIF orientation is
/// applied, its type `Face` and its name; and `AppliedToDimensions`, the stored size in
/// pixels the regions were made for.
///
/// A sidecar may hold people another program wrote, which Folio never read: a photo
/// imported before Folio read people, or regions of a picture of other proportions.
/// So Folio notes in the sidecar which names it wrote (`folio:people`) and replaces or
/// removes only those and the ones it knows now; everyone else stays.
enum XMPPeople {
    static let regionsNamespace = "http://www.metadataworkinggroup.com/schemas/regions/"
    static let regionsPrefix = "mwg-rs"
    static let areaNamespace = "http://ns.adobe.com/xmp/sType/Area#"
    static let areaPrefix = "stArea"
    static let dimensionsNamespace = "http://ns.adobe.com/xap/1.0/sType/Dimensions#"
    static let dimensionsPrefix = "stDim"
    static let iptcNamespace = "http://iptc.org/std/Iptc4xmpExt/2008-02-29/"
    static let iptcPrefix = "Iptc4xmpExt"

    /// The regions in XMP as they are: what Folio reads, and what it keeps of them when it
    /// writes its own.
    struct Regions {
        struct Region {
            /// As stored, from the top left; centre, width and height converted to a
            /// rectangle.
            var rect: CGRect
            var name: String?
            var type: String?
            /// The region as it was read, to write back unchanged.
            var tag: CGImageMetadataTag

            /// A face with a name: what Folio takes over and writes itself.
            var isNamedFace: Bool {
                (type == nil || type == "Face") && !(name ?? "").trimmingCharacters(in: .whitespaces).isEmpty
            }
        }

        var list: [Region] = []
        /// The stored size the regions were made for, if the XMP says.
        var appliedTo: CGSize?

        /// True if the regions fit a stored picture of this size. A region is kept in
        /// shares of the picture, so only the proportions count. A program that turned or
        /// cropped the picture without changing the regions left a size of other
        /// proportions, and the guidelines say to ignore regions then.
        func fit(width: Int?, height: Int?) -> Bool {
            guard let appliedTo, appliedTo.width > 0, appliedTo.height > 0 else { return true }
            guard let width, let height, width > 0, height > 0 else { return false }
            let ratio = (appliedTo.width / appliedTo.height) / (Double(width) / Double(height))
            return abs(ratio - 1) < 0.05
        }

        /// The named faces on the picture as shown, if the regions fit the picture.
        func shown(orientation: Int, width: Int?, height: Int?) -> [NamedFace] {
            guard fit(width: width, height: height) else { return [] }
            return list.filter(\.isNamedFace).map { region in
                NamedFace(
                    name: (region.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    rect: ExifOrientation.shown(region.rect, orientation: orientation))
            }
        }
    }

    // MARK: Reading

    /// The regions of the metadata, nil if it has none.
    static func regions(in metadata: CGImageMetadata) -> Regions? {
        guard let tag = CGImageMetadataCopyTagWithPath(metadata, nil, "\(regionsPrefix):Regions" as CFString),
            let info = CGImageMetadataTagCopyValue(tag) as? [String: CGImageMetadataTag]
        else { return nil }
        var regions = Regions()
        if let dimensions = info["AppliedToDimensions"].flatMap(fields),
            let width = dimensions["w"].flatMap(Double.init), let height = dimensions["h"].flatMap(Double.init)
        {
            regions.appliedTo = CGSize(width: width, height: height)
        }
        let items = info["RegionList"].flatMap { CGImageMetadataTagCopyValue($0) as? [CGImageMetadataTag] } ?? []
        for item in items {
            guard let fields = CGImageMetadataTagCopyValue(item) as? [String: CGImageMetadataTag],
                let area = fields["Area"].flatMap(Self.fields),
                let x = area["x"].flatMap(Double.init), let y = area["y"].flatMap(Double.init)
            else { continue }
            // Only shares of the picture are defined for regions.
            if let unit = area["unit"], unit != "normalized" { continue }
            let w = area["w"].flatMap(Double.init) ?? 0
            let h = area["h"].flatMap(Double.init) ?? 0
            regions.list.append(
                Regions.Region(
                    rect: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h),
                    name: fields["Name"].flatMap(string), type: fields["Type"].flatMap(string), tag: item))
        }
        return regions
    }

    /// A title or description: the default language of a language alternative, or a
    /// plain text.
    static func text(at path: String, in metadata: CGImageMetadata) -> String? {
        guard let text = CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String? else {
            return nil
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    private static func fields(_ tag: CGImageMetadataTag) -> [String: String]? {
        (CGImageMetadataTagCopyValue(tag) as? [String: CGImageMetadataTag])?.compactMapValues(string)
    }

    private static func string(_ tag: CGImageMetadataTag) -> String? {
        CGImageMetadataTagCopyValue(tag) as? String
    }

    // MARK: Writing

    /// Registers the namespaces Folio writes people with.
    static func register(_ metadata: CGMutableImageMetadata) -> Bool {
        [
            (regionsNamespace, regionsPrefix), (areaNamespace, areaPrefix), (dimensionsNamespace, dimensionsPrefix),
            (iptcNamespace, iptcPrefix),
        ].allSatisfy { namespace, prefix in
            CGImageMetadataRegisterNamespaceForPrefix(metadata, namespace as CFString, prefix as CFString, nil)
        }
    }

    /// Sets a title or description as a language alternative with only the default
    /// language, or removes it. Another language a program wrote would no longer say
    /// the same, so it goes too.
    static func setText(_ text: String?, at path: String, in metadata: CGMutableImageMetadata) {
        CGImageMetadataRemoveTagWithPath(metadata, nil, path as CFString)
        if let text {
            CGImageMetadataSetValueWithPath(metadata, nil, "\(path)[x-default]" as CFString, text as CFString)
        }
    }

    /// Writes the people: their names, and where their faces are if `size` is given,
    /// the picture's stored size in pixels. Without a size the regions stay as they
    /// are. With `remembering`, for a sidecar, Folio notes the names it wrote and leaves
    /// alone the people it did not write and does not know (see above). Regions of
    /// another type and faces without a name always stay, and so does every region if
    /// they were made for a picture of other proportions.
    static func write(
        _ people: [NamedFace], orientation: Int, size: (width: Int, height: Int)?,
        into metadata: CGMutableImageMetadata, remembering: Bool
    ) {
        var names: [String] = []
        for person in people where !names.contains(person.name) { names.append(person.name) }
        let ownPath = "\(Sidecar.folioPrefix):people"
        let written = remembering ? XMPList.strings(at: ownPath, in: metadata) : []
        let ours = Set((written + names).map(fold))

        let namesPath = "\(iptcPrefix):PersonInImage"
        let others = XMPList.strings(at: namesPath, in: metadata).filter { !ours.contains(fold($0)) }
        XMPList.setList(others + names, at: namesPath, namespace: iptcNamespace, in: metadata)
        if remembering {
            XMPList.setList(names, at: ownPath, namespace: Sidecar.folioNamespace, in: metadata)
        }

        guard let size, size.width > 0, size.height > 0 else { return }
        let existing = regions(in: metadata)
        if let existing, !existing.fit(width: size.width, height: size.height) { return }
        let kept = (existing?.list ?? []).filter { !$0.isNamedFace || !ours.contains(fold($0.name ?? "")) }
        // Nothing of Folio's to add or take away: another program's regions stay as written.
        if people.isEmpty, kept.count == existing?.list.count ?? 0 { return }
        var list = kept.map(\.tag)
        for person in people {
            let rect = ExifOrientation.stored(person.rect, orientation: orientation)
            list.append(region(name: person.name, rect: rect))
        }
        let path = "\(regionsPrefix):Regions" as CFString
        CGImageMetadataRemoveTagWithPath(metadata, nil, path)
        guard !list.isEmpty else { return }
        let dimensions: [String: CGImageMetadataTag] = [
            "w": field(dimensionsNamespace, dimensionsPrefix, "w", String(size.width)),
            "h": field(dimensionsNamespace, dimensionsPrefix, "h", String(size.height)),
            "unit": field(dimensionsNamespace, dimensionsPrefix, "unit", "pixel"),
        ]
        let info: [String: CGImageMetadataTag] = [
            "AppliedToDimensions": structure(regionsNamespace, regionsPrefix, "AppliedToDimensions", dimensions),
            "RegionList": CGImageMetadataTagCreate(
                regionsNamespace as CFString, regionsPrefix as CFString, "RegionList" as CFString, .arrayUnordered,
                list as CFArray)!,
        ]
        CGImageMetadataSetTagWithPath(metadata, nil, path, structure(regionsNamespace, regionsPrefix, "Regions", info))
    }

    /// Names compare as people's names do in the catalog: case does not count.
    private static func fold(_ name: String) -> String {
        Keyword.fold(Keyword.clean(name))
    }

    /// One face region: centre, width and height in shares of the stored picture.
    private static func region(name: String, rect: CGRect) -> CGImageMetadataTag {
        func number(_ value: Double) -> String { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value) }
        let area: [String: CGImageMetadataTag] = [
            "x": field(areaNamespace, areaPrefix, "x", number(rect.midX)),
            "y": field(areaNamespace, areaPrefix, "y", number(rect.midY)),
            "w": field(areaNamespace, areaPrefix, "w", number(rect.width)),
            "h": field(areaNamespace, areaPrefix, "h", number(rect.height)),
            "unit": field(areaNamespace, areaPrefix, "unit", "normalized"),
        ]
        let fields: [String: CGImageMetadataTag] = [
            "Area": structure(regionsNamespace, regionsPrefix, "Area", area),
            "Type": field(regionsNamespace, regionsPrefix, "Type", "Face"),
            "Name": field(regionsNamespace, regionsPrefix, "Name", name),
        ]
        return structure(regionsNamespace, regionsPrefix, "Region", fields)
    }

    private static func field(_ namespace: String, _ prefix: String, _ name: String, _ value: String)
        -> CGImageMetadataTag
    {
        CGImageMetadataTagCreate(namespace as CFString, prefix as CFString, name as CFString, .string, value as CFString)!
    }

    private static func structure(
        _ namespace: String, _ prefix: String, _ name: String, _ fields: [String: CGImageMetadataTag]
    ) -> CGImageMetadataTag {
        CGImageMetadataTagCreate(
            namespace as CFString, prefix as CFString, name as CFString, .structure, fields as CFDictionary)!
    }
}

enum XMPList {
    /// The entries of a list, empty if there is none.
    static func strings(at path: String, in metadata: CGImageMetadata) -> [String] {
        guard let tag = CGImageMetadataCopyTagWithPath(metadata, nil, path as CFString),
            let entries = CGImageMetadataTagCopyValue(tag) as? [CGImageMetadataTag]
        else { return [] }
        return entries.compactMap { CGImageMetadataTagCopyValue($0) as? String }
    }

    static func setKeywords(_ keywords: FileKeywords, in metadata: CGMutableImageMetadata) {
        setList(keywords.names, at: "dc:subject",
                namespace: kCGImageMetadataNamespaceDublinCore as String, in: metadata)
        setList(keywords.hierarchical, at: Sidecar.lightroomPrefix + ":hierarchicalSubject",
                namespace: Sidecar.lightroomNamespace, in: metadata)
    }

    /// Replaces an unordered list, or removes it if it is empty.
    static func setList(
        _ values: [String], at path: String, namespace: String, in metadata: CGMutableImageMetadata
    ) {
        CGImageMetadataRemoveTagWithPath(metadata, nil, path as CFString)
        let parts = path.split(separator: ":", maxSplits: 1).map(String.init)
        guard !values.isEmpty, parts.count == 2,
            let tag = CGImageMetadataTagCreate(
                namespace as CFString, parts[0] as CFString, parts[1] as CFString, .arrayUnordered, values as CFArray)
        else { return }
        CGImageMetadataSetTagWithPath(metadata, nil, path as CFString, tag)
    }
}

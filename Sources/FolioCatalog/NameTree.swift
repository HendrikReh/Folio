/// Something with a name that can sit under another of its kind.
public protocol TreeItem: Sendable {
    var id: Int64 { get }
    var name: String { get }
    /// What it sits under, nil at the top.
    var parentId: Int64? { get }
}

/// Keywords, or groups of collections, as a tree to show and to choose from.
public struct NameTree<Item: TreeItem>: Sendable {
    public let summaries: [Item]
    private let byId: [Int64: Item]
    private let childrenById: [Int64?: [Item]]

    /// `summaries` sorted by name, as the catalog fetches them. One whose parent is not
    /// among them stands at the top.
    public init(_ summaries: [Item]) {
        self.summaries = summaries
        byId = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = Set(summaries.map(\.id))
        childrenById = Dictionary(
            grouping: summaries, by: { summary in summary.parentId.flatMap { known.contains($0) ? $0 : nil } })
    }

    public subscript(id: Int64) -> Item? { byId[id] }

    public func children(of id: Int64?) -> [Item] {
        childrenById[id] ?? []
    }

    /// The names from the top down to this one.
    public func path(of id: Int64) -> [String] {
        var names: [String] = []
        var next: Int64? = id
        while let current = next, let summary = byId[current], names.count < 64 {
            names.insert(summary.name, at: 0)
            next = summary.parentId
        }
        return names
    }

    /// "Animals › Birds › Eagle".
    public func pathText(of id: Int64) -> String {
        path(of: id).joined(separator: " › ")
    }

    /// This one and every one below it.
    public func subtree(of id: Int64) -> Set<Int64> {
        var result: Set<Int64> = [id]
        var queue = [id]
        while let next = queue.popLast() {
            for child in children(of: next) where result.insert(child.id).inserted {
                queue.append(child.id)
            }
        }
        return result
    }

    /// Every one in the order of the tree, each with its depth.
    public func flattened() -> [(summary: Item, depth: Int)] {
        var result: [(Item, Int)] = []
        func walk(_ id: Int64?, _ depth: Int) {
            for child in children(of: id) where depth < 64 {
                result.append((child, depth))
                walk(child.id, depth + 1)
            }
        }
        walk(nil, 0)
        return result
    }
}

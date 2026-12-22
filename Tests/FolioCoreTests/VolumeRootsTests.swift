import Foundation
import Testing

@testable import FolioCore

@Suite struct VolumeRootsTests {
    @Test func eachVolumeIsLookedUpOnceEvenIfItIsMissing() {
        var asked: [String] = []
        var roots = VolumeRoots { uuid in
            asked.append(uuid)
            return uuid == "photos" ? URL(filePath: "/Volumes/Photos") : nil
        }

        for _ in 1...3 {
            #expect(roots.root(for: "photos") == URL(filePath: "/Volumes/Photos"))
            #expect(roots.root(for: "gone") == nil)
        }

        #expect(asked == ["photos", "gone"])
    }
}

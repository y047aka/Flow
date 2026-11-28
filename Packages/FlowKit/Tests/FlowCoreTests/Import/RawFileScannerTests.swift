import XCTest
@testable import FlowCore

final class RawFileScannerTests: XCTestCase {
    func testFindsRawFilesRecursively() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sub = root.appendingPathComponent("DCIM/100CANON")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        for name in ["IMG_0001.CR3", "IMG_0001.JPG", "IMG_0002.cr3"] {
            try Data().write(to: sub.appendingPathComponent(name))
        }
        try Data().write(to: root.appendingPathComponent("DSC0001.ARW"))
        let found = try RawFileScanner().scan(root).map(\.lastPathComponent)
        XCTAssertEqual(Set(found), ["IMG_0001.CR3", "IMG_0002.cr3", "DSC0001.ARW"])
    }
}

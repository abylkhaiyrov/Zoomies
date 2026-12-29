import Foundation
import Testing

@testable import ZoomiesCore

private func frameData(width: UInt8 = 40, height: UInt8 = 36, payload: [UInt8] = [0]) -> Data {
    var bytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13]
    bytes += Array("IHDR".utf8)
    bytes += [0, 0, 0, width, 0, 0, 0, height, 8, 6, 0, 0, 0]
    return Data(bytes + payload)
}

private func writeRunner(_ folder: TemporaryFolder, at path: String) throws {
    for index in 0..<2 { _ = try folder.file("\(path)/frame_\(index).png", frameData()) }
}

private func scan(_ folder: TemporaryFolder) throws -> RunnerScan {
    RunnerScanner.scan(
        bundled: try folder.directory("bundled"), user: try folder.directory("support/Runners"),
        userContainment: try folder.directory("support"))
}

@Suite struct RunnerScannerTests {
    @Test func editingAFrameInPlaceChangesTheCatalog() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try writeRunner(folder, at: "support/Runners/fox")
        let before = try scan(folder).catalog
        #expect(try scan(folder).catalog == before)

        _ = try folder.file("support/Runners/fox/frame_0.png", frameData(payload: [1, 2, 3]))
        let after = try scan(folder).catalog
        #expect(after != before)
        #expect(after.ready(id: "fox")?.descriptor == before.ready(id: "fox")?.descriptor)
    }

    @Test func editingTheManifestChangesTheCatalog() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try writeRunner(folder, at: "support/Runners/fox")
        _ = try folder.file("support/Runners/fox/manifest.json", Data(#"{"author":"a"}"#.utf8))
        let before = try scan(folder).catalog
        _ = try folder.file("support/Runners/fox/manifest.json", Data(#"{"author":"bb"}"#.utf8))
        #expect(try scan(folder).catalog != before)
    }

    @Test func userRunnerReplacesTheBundledOneWithTheSameID() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try writeRunner(folder, at: "bundled/cat")
        try writeRunner(folder, at: "support/Runners/cat")
        let result = try scan(folder)
        #expect(result.catalog.entries.map(\.id) == ["cat"])
        #expect(result.catalog.ready(id: "cat")?.origin == .user)
        #expect(result.userEntries.map(\.folderName) == ["cat"])
    }

    @Test func brokenRunnersStayListedAfterTheReadyOnes() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try writeRunner(folder, at: "support/Runners/fox")
        _ = try folder.file("support/Runners/broken/manifest.json", Data("{".utf8))
        let entries = try scan(folder).catalog.entries
        #expect(entries.map(\.folderName) == ["fox", "broken"])
        #expect(entries.last?.status == .invalid([.manifestInvalid]))
    }

    @Test func framesAndFoldersOutsideTheSupportFolderAreIgnored() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let outside = try folder.file("elsewhere/frame_2.png", frameData())
        try writeRunner(folder, at: "support/Runners/fox")
        try folder.link("support/Runners/fox/frame_2.png", to: outside)
        try folder.link("support/Runners/stolen", to: try folder.directory("elsewhere"))
        let result = try scan(folder)
        #expect(result.catalog.entries.map(\.id) == ["fox"])
        #expect(result.catalog.ready(id: "fox")?.descriptor?.frameFiles == ["frame_0.png", "frame_1.png"])
    }
}

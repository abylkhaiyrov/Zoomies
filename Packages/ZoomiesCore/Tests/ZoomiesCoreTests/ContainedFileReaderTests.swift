import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct ContainedFileReaderTests {
    @Test func readsAPrefixOfAContainedFile() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.file("root/a.json", Data("abcdef".utf8))
        let reader = ContainedFileReader(root: try folder.directory("root"))
        #expect(reader.regularFileSize(at: file) == 6)
        #expect(reader.readPrefix(at: file, limit: 3) == Data("abc".utf8))
        #expect(reader.stamp(at: file)?.name == "a.json")
    }

    @Test func symlinksThatLeaveTheRootAreRefused() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let root = try folder.directory("root")
        let secret = try folder.file("outside/secret.txt", Data("secret".utf8))
        try folder.link("root/file-link", to: secret)
        try folder.link("root/folder-link", to: try folder.directory("outside"))
        let reader = ContainedFileReader(root: root)
        let fileLink = root.appending(path: "file-link")
        #expect(reader.readPrefix(at: fileLink, limit: 100) == nil)
        #expect(reader.regularFileSize(at: fileLink) == nil)
        #expect(!reader.isDirectory(at: root.appending(path: "folder-link")))
        #expect(reader.readPrefix(at: root.appending(path: "../outside/secret.txt"), limit: 100) == nil)
    }

    @Test func directoriesAndMissingFilesAreNotFiles() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let root = try folder.directory("root")
        let inner = try folder.directory("root/inner")
        let reader = ContainedFileReader(root: root)
        #expect(reader.isDirectory(at: inner))
        #expect(reader.regularFileSize(at: inner) == nil)
        #expect(reader.readPrefix(at: root.appending(path: "missing"), limit: 10) == nil)
    }
}

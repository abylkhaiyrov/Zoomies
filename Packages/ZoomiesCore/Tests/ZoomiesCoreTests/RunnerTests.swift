import Foundation
import Testing

@testable import ZoomiesCore

private func png(width: Int, height: Int) -> [UInt8] {
    var bytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13]
    bytes += Array("IHDR".utf8)
    for value in [width, height] {
        bytes += [
            UInt8((value >> 24) & 255), UInt8((value >> 16) & 255), UInt8((value >> 8) & 255), UInt8(value & 255),
        ]
    }
    return bytes + [8, 6, 0, 0, 0]
}

private func frames(count: Int, width: Int = 40, height: Int = 36, bytes: Int = 1000)
    -> [RunnerFrameInput]
{
    (0..<count).map {
        RunnerFrameInput(name: "frame_\($0).png", byteSize: bytes, header: png(width: width, height: height))
    }
}

private func folder(
    name: String = "horse", manifest: String? = nil, frames: [RunnerFrameInput]
) -> RunnerFolderInput {
    RunnerFolderInput(folderName: name, manifestData: manifest.map { Data($0.utf8) }, frames: frames)
}

private func issues(_ input: RunnerFolderInput) -> [RunnerIssue] {
    if case .failure(let failure) = RunnerValidator.validate(input) { return failure.issues }
    return []
}

@Suite struct RunnerTests {
    @Test func validRunnerWithoutManifestUsesDefaults() throws {
        let result = RunnerValidator.validate(folder(frames: frames(count: 8)))
        let runner = try result.get()
        #expect(runner.id == "horse")
        #expect(runner.template)
        #expect(runner.speedFactor == 1)
        #expect(runner.frameFiles.count == 8)
        #expect(runner.frameWidth == 40 && runner.frameHeight == 36)
        #expect(runner.name == .plain("horse"))
    }

    @Test func manifestFieldsAreRead() throws {
        let manifest = """
            {"id":"my-horse","name":{"en":"Horse","ru":"Лошадь"},"template":false,
             "speedFactor":1.5,"author":"Claude"}
            """
        let runner = try RunnerValidator.validate(folder(manifest: manifest, frames: frames(count: 4))).get()
        #expect(runner.id == "my-horse")
        #expect(runner.template == false)
        #expect(runner.speedFactor == 1.5)
        #expect(runner.author == "Claude")
        #expect(runner.name.resolve(languages: ["ru"]) == "Лошадь")
    }

    @Test func framesAreOrderedNumerically() throws {
        let names = ["frame_10.png", "frame_2.png", "frame_1.png", "notes.txt"]
        let input = names.map { RunnerFrameInput(name: $0, byteSize: 100, header: png(width: 20, height: 36)) }
        let runner = try RunnerValidator.validate(folder(frames: input)).get()
        #expect(runner.frameFiles == ["frame_1.png", "frame_2.png", "frame_10.png"])
    }

    @Test func frameNumberParsing() {
        #expect(RunnerValidator.frameNumber(of: "frame_12.png") == 12)
        #expect(RunnerValidator.frameNumber(of: "7.png") == 7)
        #expect(RunnerValidator.frameNumber(of: "cat.png") == nil)
        #expect(RunnerValidator.frameNumber(of: "f_1234567.png") == nil)
    }

    @Test func frameCountLimits() {
        #expect(issues(folder(frames: frames(count: 1))).contains(.frameCount(1)))
        #expect(issues(folder(frames: frames(count: 33, bytes: 10))).contains(.frameCount(33)))
        #expect(issues(folder(frames: [])).contains(.frameCount(0)))
        #expect(issues(folder(frames: frames(count: 2))).isEmpty)
        #expect(issues(folder(frames: frames(count: 32, bytes: 100))).isEmpty)
    }

    @Test func dimensionRules() {
        #expect(
            issues(folder(frames: frames(count: 4, height: 18))).contains(.badHeight(file: "frame_0.png", height: 18)))
        #expect(issues(folder(frames: frames(count: 4, width: 9))).contains(.badWidth(file: "frame_0.png", width: 9)))
        #expect(
            issues(folder(frames: frames(count: 4, width: 101))).contains(.badWidth(file: "frame_0.png", width: 101)))
        var mixed = frames(count: 4)
        mixed[2].header = png(width: 50, height: 36)
        #expect(issues(folder(frames: mixed)) == [.sizeMismatch("frame_2.png")])
    }

    @Test func sizeBudgets() {
        #expect(issues(folder(frames: frames(count: 4, bytes: 65 * 1024))).contains(.frameTooLarge("frame_0.png")))
        #expect(issues(folder(frames: frames(count: 8, bytes: 7000))).contains(.totalTooLarge(56000)))
    }

    @Test func nonPNGAndBadNames() {
        var input = frames(count: 3)
        input[1].header = [1, 2, 3]
        #expect(issues(folder(frames: input)).contains(.notPNG("frame_1.png")))
        input =
            frames(count: 3) + [RunnerFrameInput(name: "cover.png", byteSize: 1, header: png(width: 20, height: 36))]
        #expect(issues(folder(frames: input)).contains(.frameName("cover.png")))
        input = frames(count: 3) + [RunnerFrameInput(name: "a_1.png", byteSize: 1, header: png(width: 40, height: 36))]
        #expect(issues(folder(frames: input)).contains(.duplicateFrameNumber(1)))
    }

    @Test func manifestProblems() {
        let f = frames(count: 4)
        #expect(issues(folder(manifest: "{oops", frames: f)).contains(.manifestInvalid))
        #expect(issues(folder(manifest: #"{"name": 5}"#, frames: f)).contains(.manifestInvalid))
        #expect(issues(folder(manifest: #"{"speedFactor": 9}"#, frames: f)).contains(.speedFactorOutOfRange(9)))
        #expect(issues(folder(manifest: #"{"speedFactor": 0.1}"#, frames: f)).contains(.speedFactorOutOfRange(0.1)))
        #expect(issues(folder(manifest: #"{"id": "bad id!"}"#, frames: f)).contains(.invalidID("bad id!")))
        #expect(issues(folder(name: "has space", frames: f)).contains(.invalidID("has space")))
        let huge = "{\"author\":\"" + String(repeating: "x", count: 70_000) + "\"}"
        #expect(issues(folder(manifest: huge, frames: f)).contains(.manifestTooLarge))
    }

    @Test func idValidation() {
        #expect(RunnerValidator.isValidID("cat"))
        #expect(RunnerValidator.isValidID("My_Runner-2"))
        #expect(!RunnerValidator.isValidID(""))
        #expect(!RunnerValidator.isValidID("../x"))
        #expect(!RunnerValidator.isValidID(String(repeating: "a", count: 65)))
    }

    @Test func pngHeader() {
        let size = PNGHeader.dimensions(of: png(width: 44, height: 36))
        #expect(size?.width == 44 && size?.height == 36)
        #expect(PNGHeader.dimensions(of: []) == nil)
        #expect(PNGHeader.dimensions(of: png(width: 0, height: 36)) == nil)
        var wrongChunk = png(width: 10, height: 10)
        wrongChunk[12] = 0
        #expect(PNGHeader.dimensions(of: wrongChunk) == nil)
    }

    @Test func localizedNameResolution() {
        let table = LocalizedName.table(["en": "Horse", "ru": "Лошадь", "zh-Hans": "马"])
        #expect(table.resolve(languages: ["ru-RU"]) == "Лошадь")
        #expect(table.resolve(languages: ["zh-Hans-CN"]) == "马")
        #expect(table.resolve(languages: ["fr"]) == "Horse")
        #expect(LocalizedName.table(["ru": "Б", "es": "A"]).resolve(languages: ["fr"]) == "A")
        #expect(LocalizedName.table([:]).resolve(languages: ["en"]) == nil)
        #expect(LocalizedName.plain("Cat").resolve(languages: ["ru"]) == "Cat")
        #expect(LocalizedName.plain("").resolve(languages: []) == nil)
    }
}

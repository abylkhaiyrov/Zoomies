import Foundation

public enum RunnerLimits {
    public static let frameHeight = 36
    public static let frameHeight1x = 18
    public static let idleCountRange = 1...8
    public static let widthRange = 10...100
    public static let frameCountRange = 2...32
    public static let maxTotalBytes = 100 * 1024
    public static let maxFileBytes = 64 * 1024
    public static let maxIDLength = 64
}

public struct RunnerManifest: Sendable, Equatable, Decodable {
    public var id: String?
    public var name: LocalizedName?
    public var template: Bool
    public var speedFactor: Double
    public var author: String?

    public init(
        id: String? = nil, name: LocalizedName? = nil, template: Bool = true,
        speedFactor: Double = 1, author: String? = nil
    ) {
        self.id = id
        self.name = name
        self.template = template
        self.speedFactor = speedFactor
        self.author = author
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, template, speedFactor, author
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id)
        if let text = try? container.decode(String.self, forKey: .name) {
            name = .plain(text)
        } else if let table = try? container.decode([String: String].self, forKey: .name) {
            name = .table(table)
        } else if container.contains(.name) {
            throw DecodingError.dataCorruptedError(
                forKey: .name, in: container, debugDescription: "name must be a string or object")
        }
        template = try container.decodeIfPresent(Bool.self, forKey: .template) ?? true
        speedFactor = try container.decodeIfPresent(Double.self, forKey: .speedFactor) ?? 1
        author = try container.decodeIfPresent(String.self, forKey: .author)
    }
}

public struct RunnerFrameInput: Sendable, Equatable {
    public var name: String
    public var byteSize: Int

    public var header: [UInt8]

    public init(name: String, byteSize: Int, header: [UInt8]) {
        self.name = name
        self.byteSize = byteSize
        self.header = header
    }
}

public struct RunnerFolderInput: Sendable, Equatable {
    public var folderName: String

    public var manifestData: Data?
    public var frames: [RunnerFrameInput]

    public init(folderName: String, manifestData: Data?, frames: [RunnerFrameInput]) {
        self.folderName = folderName
        self.manifestData = manifestData
        self.frames = frames
    }
}

public enum RunnerIssue: Sendable, Equatable, Hashable {
    case manifestTooLarge
    case manifestInvalid
    case invalidID(String)
    case speedFactorOutOfRange(Double)
    case frameCount(Int)
    case frameName(String)
    case duplicateFrameNumber(Int)
    case frameTooLarge(String)
    case totalTooLarge(Int)
    case notPNG(String)
    case badHeight(file: String, height: Int)
    case badWidth(file: String, width: Int)
    case sizeMismatch(String)
    case idleFrameCount(Int)
    case variantMismatch(String)

    public var code: String {
        switch self {
        case .manifestTooLarge: "manifest-too-large"
        case .manifestInvalid: "manifest-invalid"
        case .invalidID: "invalid-id"
        case .speedFactorOutOfRange: "speed-factor-out-of-range"
        case .frameCount: "frame-count"
        case .frameName: "frame-name"
        case .duplicateFrameNumber: "duplicate-frame-number"
        case .frameTooLarge: "frame-too-large"
        case .totalTooLarge: "total-too-large"
        case .notPNG: "not-png"
        case .badHeight: "bad-height"
        case .badWidth: "bad-width"
        case .sizeMismatch: "size-mismatch"
        case .idleFrameCount: "idle-frame-count"
        case .variantMismatch: "variant-mismatch"
        }
    }
}

public struct RunnerDescriptor: Sendable, Equatable {
    public var id: String
    public var name: LocalizedName
    public var template: Bool
    public var speedFactor: Double
    public var author: String?

    public var frameFiles: [String]
    public var idleFiles: [String]
    public var frameFiles1x: [String]
    public var idleFiles1x: [String]
    public var frameWidth: Int
    public var frameHeight: Int
}

public enum RunnerValidator {
    public static let manifestSizeLimit = RunnerLimits.maxFileBytes

    public static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= RunnerLimits.maxIDLength else { return false }
        return id.utf8.allSatisfy { byte in
            (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A)
                || (byte >= 0x61 && byte <= 0x7A) || byte == 0x2D || byte == 0x5F
        }
    }

    public static func frameNumber(of fileName: String) -> Int? {
        var stem = fileName.lowercased()
        if stem.hasSuffix(".png") { stem.removeLast(4) }
        if stem.hasSuffix("@1x") { stem.removeLast(3) }
        let digits = stem.reversed().prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 6 else { return nil }
        return Int(String(digits.reversed()))
    }

    private struct Group {
        var run: [(number: Int, frame: RunnerFrameInput)] = []
        var idle: [(number: Int, frame: RunnerFrameInput)] = []
        var run1x: [(number: Int, frame: RunnerFrameInput)] = []
        var idle1x: [(number: Int, frame: RunnerFrameInput)] = []
    }

    public static func validate(_ input: RunnerFolderInput) -> Result<
        RunnerDescriptor, RunnerValidationFailure
    > {
        var manifest = RunnerManifest()
        if let data = input.manifestData {
            if data.count > manifestSizeLimit {
                return .failure(RunnerValidationFailure(id: input.folderName, issues: [.manifestTooLarge]))
            }
            guard let parsed = try? JSONDecoder().decode(RunnerManifest.self, from: data) else {
                return .failure(RunnerValidationFailure(id: input.folderName, issues: [.manifestInvalid]))
            }
            manifest = parsed
        }

        var issues: [RunnerIssue] = []
        let id = manifest.id ?? input.folderName
        if !isValidID(id) { issues.append(.invalidID(id)) }
        if !FrameTiming.speedFactorBounds.contains(manifest.speedFactor) {
            issues.append(.speedFactorOutOfRange(manifest.speedFactor))
        }

        var groups = Group()
        for frame in input.frames where frame.name.lowercased().hasSuffix(".png") {
            guard let number = frameNumber(of: frame.name) else {
                issues.append(.frameName(frame.name))
                continue
            }
            let lower = frame.name.lowercased()
            let isIdle = lower.hasPrefix("idle")
            let is1x = lower.hasSuffix("@1x.png")
            switch (isIdle, is1x) {
            case (false, false): groups.run.append((number, frame))
            case (true, false): groups.idle.append((number, frame))
            case (false, true): groups.run1x.append((number, frame))
            case (true, true): groups.idle1x.append((number, frame))
            }
        }
        for key in [\Group.run, \Group.idle, \Group.run1x, \Group.idle1x] {
            groups[keyPath: key].sort { ($0.number, $0.frame.name) < ($1.number, $1.frame.name) }
        }

        var seen = Set<String>()
        for (label, entries) in [
            ("run", groups.run), ("idle", groups.idle), ("run1x", groups.run1x), ("idle1x", groups.idle1x),
        ] {
            for entry in entries where !seen.insert("\(label)-\(entry.number)").inserted {
                issues.append(.duplicateFrameNumber(entry.number))
            }
        }

        if !RunnerLimits.frameCountRange.contains(groups.run.count) {
            issues.append(.frameCount(groups.run.count))
        }
        if !groups.idle.isEmpty && !RunnerLimits.idleCountRange.contains(groups.idle.count) {
            issues.append(.idleFrameCount(groups.idle.count))
        }

        var total = 0
        var reference: (width: Int, height: Int)?
        func inspect(_ entries: [(number: Int, frame: RunnerFrameInput)], height: Int, width: Int?) {
            for (_, frame) in entries {
                total += frame.byteSize
                if frame.byteSize > RunnerLimits.maxFileBytes { issues.append(.frameTooLarge(frame.name)) }
                guard let size = PNGHeader.dimensions(of: frame.header) else {
                    issues.append(.notPNG(frame.name))
                    continue
                }
                if size.height != height { issues.append(.badHeight(file: frame.name, height: size.height)) }
                if let width {
                    if size.width != width { issues.append(.sizeMismatch(frame.name)) }
                } else if !RunnerLimits.widthRange.contains(size.width) {
                    issues.append(.badWidth(file: frame.name, width: size.width))
                } else if let reference {
                    if reference.width != size.width { issues.append(.sizeMismatch(frame.name)) }
                } else {
                    reference = size
                }
            }
        }
        inspect(groups.run, height: RunnerLimits.frameHeight, width: nil)
        inspect(groups.idle, height: RunnerLimits.frameHeight, width: reference?.width)
        if let reference {
            let width1x = (reference.width + 1) / 2
            inspect(groups.run1x, height: RunnerLimits.frameHeight1x, width: width1x)
            inspect(groups.idle1x, height: RunnerLimits.frameHeight1x, width: width1x)
        }
        let has1x = !groups.run1x.isEmpty || !groups.idle1x.isEmpty
        if has1x {
            if groups.run1x.map(\.number) != groups.run.map(\.number) {
                issues.append(.variantMismatch("frame@1x"))
            }
            if groups.idle1x.map(\.number) != groups.idle.map(\.number) {
                issues.append(.variantMismatch("idle@1x"))
            }
        }
        if total > RunnerLimits.maxTotalBytes { issues.append(.totalTooLarge(total)) }

        guard issues.isEmpty, let reference else {
            return .failure(RunnerValidationFailure(id: id, issues: issues))
        }
        return .success(
            RunnerDescriptor(
                id: id,
                name: manifest.name ?? .plain(input.folderName),
                template: manifest.template,
                speedFactor: manifest.speedFactor,
                author: manifest.author,
                frameFiles: groups.run.map(\.frame.name),
                idleFiles: groups.idle.map(\.frame.name),
                frameFiles1x: groups.run1x.map(\.frame.name),
                idleFiles1x: groups.idle1x.map(\.frame.name),
                frameWidth: reference.width,
                frameHeight: reference.height))
    }
}

public struct RunnerValidationFailure: Error, Sendable, Equatable {
    public var id: String
    public var issues: [RunnerIssue]

    public var primary: RunnerIssue? { issues.first }
}

public enum PNGHeader {
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    public static func dimensions(of header: [UInt8]) -> (width: Int, height: Int)? {
        guard header.count >= 24, Array(header[0..<8]) == signature,
            Array(header[12..<16]) == [0x49, 0x48, 0x44, 0x52]
        else { return nil }
        func bigEndian(_ offset: Int) -> Int {
            header[offset..<offset + 4].reduce(0) { ($0 << 8) | Int($1) }
        }
        let width = bigEndian(16)
        let height = bigEndian(20)
        guard width > 0, height > 0 else { return nil }
        return (width, height)
    }
}

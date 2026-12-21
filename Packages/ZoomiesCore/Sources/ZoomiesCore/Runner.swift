import Foundation

/// Limits for runner folders. See `docs/runner-format.md`.
public enum RunnerLimits {
    public static let frameHeight = 36
    public static let widthRange = 10...100
    public static let frameCountRange = 2...32
    public static let maxTotalBytes = 50 * 1024
    public static let maxFileBytes = 64 * 1024
    public static let maxIDLength = 64
}

/// Parsed `manifest.json`. Every field is optional on disk.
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

/// A PNG file as seen by the validator: its name, size and first bytes.
public struct RunnerFrameInput: Sendable, Equatable {
    public var name: String
    public var byteSize: Int
    /// At least the first 24 bytes of the file (signature + IHDR width/height).
    public var header: [UInt8]

    public init(name: String, byteSize: Int, header: [UInt8]) {
        self.name = name
        self.byteSize = byteSize
        self.header = header
    }
}

/// Everything the validator needs to know about a runner folder.
public struct RunnerFolderInput: Sendable, Equatable {
    public var folderName: String
    /// `nil` when there is no manifest file.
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
}

/// A validated runner, ready to be decoded by the app layer.
public struct RunnerDescriptor: Sendable, Equatable {
    public var id: String
    public var name: LocalizedName
    public var template: Bool
    public var speedFactor: Double
    public var author: String?
    /// Frame file names in playback order.
    public var frameFiles: [String]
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

    /// Trailing number in a file stem: `frame_12.png` → 12.
    public static func frameNumber(of fileName: String) -> Int? {
        let stem = fileName.dropLast(4)
        let digits = stem.reversed().prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 6 else { return nil }
        return Int(String(digits.reversed()))
    }

    public static func validate(_ input: RunnerFolderInput) -> Result<
        RunnerDescriptor, RunnerValidationFailure
    > {
        var issues: [RunnerIssue] = []

        var manifest = RunnerManifest()
        if let data = input.manifestData {
            if data.count > manifestSizeLimit {
                issues.append(.manifestTooLarge)
            } else if let parsed = try? JSONDecoder().decode(RunnerManifest.self, from: data) {
                manifest = parsed
            } else {
                issues.append(.manifestInvalid)
            }
        }

        let id = manifest.id ?? input.folderName
        if !isValidID(id) { issues.append(.invalidID(id)) }
        if !FrameTiming.speedFactorBounds.contains(manifest.speedFactor) {
            issues.append(.speedFactorOutOfRange(manifest.speedFactor))
        }

        let pngs = input.frames.filter { $0.name.lowercased().hasSuffix(".png") }
        var numbered: [(number: Int, frame: RunnerFrameInput)] = []
        for frame in pngs {
            if let number = frameNumber(of: frame.name) {
                numbered.append((number, frame))
            } else {
                issues.append(.frameName(frame.name))
            }
        }
        numbered.sort { ($0.number, $0.frame.name) < ($1.number, $1.frame.name) }
        var seen = Set<Int>()
        for entry in numbered where !seen.insert(entry.number).inserted {
            issues.append(.duplicateFrameNumber(entry.number))
        }

        if !RunnerLimits.frameCountRange.contains(numbered.count) {
            issues.append(.frameCount(numbered.count))
        }

        var total = 0
        var reference: (width: Int, height: Int)?
        for (_, frame) in numbered {
            total += frame.byteSize
            if frame.byteSize > RunnerLimits.maxFileBytes {
                issues.append(.frameTooLarge(frame.name))
            }
            guard let size = PNGHeader.dimensions(of: frame.header) else {
                issues.append(.notPNG(frame.name))
                continue
            }
            if size.height != RunnerLimits.frameHeight {
                issues.append(.badHeight(file: frame.name, height: size.height))
            }
            if !RunnerLimits.widthRange.contains(size.width) {
                issues.append(.badWidth(file: frame.name, width: size.width))
            }
            if let reference {
                if reference.width != size.width || reference.height != size.height {
                    issues.append(.sizeMismatch(frame.name))
                }
            } else {
                reference = size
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
                frameFiles: numbered.map(\.frame.name),
                frameWidth: reference.width,
                frameHeight: reference.height))
    }
}

public struct RunnerValidationFailure: Error, Sendable, Equatable {
    public var id: String
    public var issues: [RunnerIssue]
}

public enum PNGHeader {
    private static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// Pixel dimensions from the IHDR chunk, or `nil` if the bytes are not a PNG.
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

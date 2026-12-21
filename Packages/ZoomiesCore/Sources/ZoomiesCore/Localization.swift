public enum LocalizedName: Sendable, Equatable {
    case plain(String)
    case table([String: String])

    public func resolve(languages: [String]) -> String? {
        switch self {
        case .plain(let text):
            return text.isEmpty ? nil : text
        case .table(let table):
            for language in languages {
                var code = language
                while true {
                    if let hit = table[code], !hit.isEmpty { return hit }
                    guard let dash = code.lastIndex(of: "-") else { break }
                    code = String(code[..<dash])
                }
            }
            if let english = table["en"], !english.isEmpty { return english }
            return table.keys.sorted().compactMap { table[$0] }.first { !$0.isEmpty }
        }
    }
}

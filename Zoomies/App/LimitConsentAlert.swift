import AppKit
import ZoomiesCore

@MainActor
enum LimitConsentAlert {
    static func confirm(_ provider: LimitProvider, program: String?) -> Bool {
        NSApp.activate()
        let alert = NSAlert()
        guard let program else {
            alert.messageText =
                switch provider {
                case .codex: String(localized: "Codex app not found")
                case .claude: String(localized: "Claude Code not found")
                }
            alert.informativeText = String(
                localized: "Zoomies did not find the program on this Mac, so the setting stays off.")
            alert.runModal()
            return false
        }
        let (title, company) =
            switch provider {
            case .codex: ("Codex", "OpenAI")
            case .claude: ("Claude Code", "Anthropic")
            }
        let command = provider.commandLine(executable: program)
        alert.messageText = String(localized: "Show \(title) limits?")
        alert.informativeText = String(
            localized:
                "Zoomies will run this program:\n\(program)\n\nCommand:\n\(command)\n\nHow often: every 5 minutes, and when you open the panel (at most once a minute), once for each account folder.\n\nNetwork: the program, not Zoomies, contacts \(company) with the sign-in it already has.\n\nZoomies does not read or store your tokens."
        )
        alert.addButton(withTitle: String(localized: "Turn On"))
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}

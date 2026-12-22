import Foundation

public enum LoginItemEligibility {

    public static func isEligible(bundlePath: String, homeDirectory: String) -> Bool {
        let roots = [
            "/Applications/",
            homeDirectory.hasSuffix("/") ? homeDirectory + "Applications/" : homeDirectory + "/Applications/",
        ]
        return roots.contains { bundlePath.hasPrefix($0) }
    }
}

public enum RelaunchCommand {
    public static let executable = "/bin/sh"

    public static func arguments(pid: Int32, bundlePath: String) -> [String] {
        [
            "-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open -n \"$1\"", String(pid),
            bundlePath,
        ]
    }
}

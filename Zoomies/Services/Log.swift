import os

/// `os.Logger` instances; read them in Console.app by subsystem `com.abylkhaiyrov.zoomies`.
enum Log {
    static let subsystem = "com.abylkhaiyrov.zoomies"
    static let engine = Logger(subsystem: subsystem, category: "engine")
    static let metrics = Logger(subsystem: subsystem, category: "metrics")
    static let runners = Logger(subsystem: subsystem, category: "runners")
    static let settings = Logger(subsystem: subsystem, category: "settings")
}

import os

enum Log {
    static let subsystem = "com.abylkhaiyrov.zoomies"
    static let engine = Logger(subsystem: subsystem, category: "engine")
    static let metrics = Logger(subsystem: subsystem, category: "metrics")
    static let runners = Logger(subsystem: subsystem, category: "runners")
    static let settings = Logger(subsystem: subsystem, category: "settings")
    static let network = Logger(subsystem: subsystem, category: "network")
}

import Foundation

/// Persisted editor preferences.
public struct EditorSettings: Equatable {
    public static let fontRange = 10.0...36.0
    public static let colsRange = 40...300
    public static let rowsRange = 10...120

    public var fontSize = 16.0
    public var windowCols = 80
    public var windowRows = 24
    public var showLineNumbers = true
    public var showNewlines = true
    public var showWhitespace = false
    public var wordWrap = false

    public init() {}

    public func sanitized() -> EditorSettings {
        var s = self
        s.fontSize = fontSize.isFinite ? min(max(fontSize.rounded(), Self.fontRange.lowerBound), Self.fontRange.upperBound) : 16
        s.windowCols = min(max(windowCols, Self.colsRange.lowerBound), Self.colsRange.upperBound)
        s.windowRows = min(max(windowRows, Self.rowsRange.lowerBound), Self.rowsRange.upperBound)
        return s
    }
}

/// Reads and writes `EditorSettings` in `UserDefaults`, which lives inside the sandbox container.
public struct SettingsStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> EditorSettings {
        var s = EditorSettings()
        if defaults.object(forKey: "lz.fontSize") != nil { s.fontSize = defaults.double(forKey: "lz.fontSize") }
        if defaults.object(forKey: "lz.windowCols") != nil { s.windowCols = defaults.integer(forKey: "lz.windowCols") }
        if defaults.object(forKey: "lz.windowRows") != nil { s.windowRows = defaults.integer(forKey: "lz.windowRows") }
        s.showLineNumbers = bool("lz.showLineNumbers", s.showLineNumbers)
        s.showNewlines = bool("lz.showNewlines", s.showNewlines)
        s.showWhitespace = bool("lz.showWhitespace", s.showWhitespace)
        s.wordWrap = bool("lz.wordWrap", s.wordWrap)
        return s.sanitized()
    }

    public func save(_ settings: EditorSettings) {
        let s = settings.sanitized()
        defaults.set(s.fontSize, forKey: "lz.fontSize")
        defaults.set(s.windowCols, forKey: "lz.windowCols")
        defaults.set(s.windowRows, forKey: "lz.windowRows")
        defaults.set(s.showLineNumbers, forKey: "lz.showLineNumbers")
        defaults.set(s.showNewlines, forKey: "lz.showNewlines")
        defaults.set(s.showWhitespace, forKey: "lz.showWhitespace")
        defaults.set(s.wordWrap, forKey: "lz.wordWrap")
    }

    private func bool(_ key: String, _ fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }
}

/// Columns of the tab and ideographic-space characters drawn as whitespace markers.
public func whitespaceMarkers(in line: String) -> [(col: Int, marker: String)] {
    var out: [(Int, String)] = []
    for (i, scalar) in line.unicodeScalars.enumerated() {
        if scalar == "\t" { out.append((i, "›")) }
        else if scalar == "\u{3000}" { out.append((i, "□")) }
    }
    return out
}

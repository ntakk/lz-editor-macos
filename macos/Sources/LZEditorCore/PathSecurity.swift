import Foundation

public enum PathSecurityError: Error, Equatable, LocalizedError {
    case invalidName
    case outsideGrantedScope
    case tooLarge(Int)
    case notRegularFile
    case unreadable
    case sameSourceAndDestination
    case cannotCopyIntoSelf
    case alreadyExists

    public var errorDescription: String? {
        switch self {
        case .invalidName:
            return "無効なファイル名です"
        case .outsideGrantedScope:
            return "許可されていない場所です"
        case .tooLarge:
            return "ファイルが大きすぎます"
        case .notRegularFile:
            return "通常のファイルではありません"
        case .unreadable:
            return "ファイルを読み込めません"
        case .sameSourceAndDestination:
            return "コピー元とコピー先が同じです"
        case .cannotCopyIntoSelf:
            return "ディレクトリを自身の配下へコピーできません"
        case .alreadyExists:
            return "同名のファイルまたはフォルダが既に存在します"
        }
    }
}

public enum PathSecurity {
    public static let maxFileBytes = 32 * 1024 * 1024
    public static let maxNameUTF8Bytes = 255

    /// Validate a single path component. Rejects empty names, `.`, `..`,
    /// separators, NUL, and overlong names so rename/create cannot escape a directory.
    public static func validateSingleName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "." || trimmed == ".." {
            throw PathSecurityError.invalidName
        }
        if trimmed.contains("/") || trimmed.contains("\\") || trimmed.contains("\0") {
            throw PathSecurityError.invalidName
        }
        if trimmed.utf8.count > maxNameUTF8Bytes {
            throw PathSecurityError.invalidName
        }
        if trimmed.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            throw PathSecurityError.invalidName
        }
        return trimmed
    }

    public static func canonicalURL(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    public static func isInside(_ child: URL, parent: URL) -> Bool {
        let childPath = canonicalURL(child).path
        var parentPath = canonicalURL(parent).path
        if !parentPath.hasSuffix("/") {
            parentPath += "/"
        }
        return childPath == canonicalURL(parent).path || childPath.hasPrefix(parentPath)
    }

    public static func isRegularFile(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return false
        }
        if isDir.boolValue {
            return false
        }
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        if values?.isSymbolicLink == true {
            let resolved = canonicalURL(url)
            let resolvedValues = try? resolved.resourceValues(forKeys: [.isRegularFileKey])
            return resolvedValues?.isRegularFile == true
        }
        return values?.isRegularFile ?? false
    }

    public static func fileSize(_ url: URL) throws -> Int {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true else {
            throw PathSecurityError.notRegularFile
        }
        return values.fileSize ?? 0
    }
}

public enum URLPolicy {
    /// Only http and https may be opened from Markdown or About.
    public static func allowedOpenURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        guard scheme == "https" || scheme == "http" else {
            return nil
        }
        guard let host = url.host, !host.isEmpty else {
            return nil
        }
        if trimmed.contains("\0") || trimmed.contains("\n") || trimmed.contains("\r") {
            return nil
        }
        return url
    }
}

import Foundation

public enum FileOps {
    public static func copyEntry(src: URL, dstDir: URL) throws -> URL {
        let name = src.lastPathComponent
        guard !name.isEmpty else {
            throw PathSecurityError.invalidName
        }
        let dst = dstDir.appendingPathComponent(name)
        let canonSrc = PathSecurity.canonicalURL(src)
        let canonDstDir = PathSecurity.canonicalURL(dstDir)
        if canonSrc == canonDstDir.appendingPathComponent(name) {
            throw PathSecurityError.sameSourceAndDestination
        }
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: src.path, isDirectory: &isDir)
        if isDir.boolValue && PathSecurity.isInside(canonDstDir, parent: canonSrc) {
            throw PathSecurityError.cannotCopyIntoSelf
        }
        if isDir.boolValue {
            try copyDirectoryRecursive(src: src, dst: dst)
        } else {
            if FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.removeItem(at: dst)
            }
            try FileManager.default.copyItem(at: src, to: dst)
        }
        return dst
    }

    public static func moveEntry(src: URL, dstDir: URL) throws -> URL {
        let name = src.lastPathComponent
        guard !name.isEmpty else {
            throw PathSecurityError.invalidName
        }
        let dst = dstDir.appendingPathComponent(name)
        let canonSrc = PathSecurity.canonicalURL(src)
        let canonDstDir = PathSecurity.canonicalURL(dstDir)
        if canonSrc == canonDstDir.appendingPathComponent(name) {
            throw PathSecurityError.sameSourceAndDestination
        }
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: src.path, isDirectory: &isDir)
        if isDir.boolValue && PathSecurity.isInside(canonDstDir, parent: canonSrc) {
            throw PathSecurityError.cannotCopyIntoSelf
        }
        do {
            if FileManager.default.fileExists(atPath: dst.path) {
                throw PathSecurityError.alreadyExists
            }
            try FileManager.default.moveItem(at: src, to: dst)
            return dst
        } catch let error as PathSecurityError {
            throw error
        } catch {
            _ = try copyEntry(src: src, dstDir: dstDir)
            try deleteEntry(src)
            return dst
        }
    }

    public static func deleteEntry(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    public static func renameEntry(src: URL, newName: String) throws -> URL {
        let valid = try PathSecurity.validateSingleName(newName)
        let parent = src.deletingLastPathComponent()
        let dst = parent.appendingPathComponent(valid)
        if dst.standardizedFileURL == src.standardizedFileURL {
            return dst
        }
        if FileManager.default.fileExists(atPath: dst.path) {
            throw PathSecurityError.alreadyExists
        }
        try FileManager.default.moveItem(at: src, to: dst)
        return dst
    }

    public static func createFile(dir: URL, name: String) throws -> URL {
        let valid = try PathSecurity.validateSingleName(name)
        let dst = dir.appendingPathComponent(valid)
        if FileManager.default.fileExists(atPath: dst.path) {
            throw PathSecurityError.alreadyExists
        }
        let created = FileManager.default.createFile(atPath: dst.path, contents: Data(), attributes: [
            .posixPermissions: 0o644,
        ])
        if !created {
            throw PathSecurityError.unreadable
        }
        return dst
    }

    public static func createDir(dir: URL, name: String) throws -> URL {
        let valid = try PathSecurity.validateSingleName(name)
        let dst = dir.appendingPathComponent(valid)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: false)
        return dst
    }

    public static func formatSize(_ size: UInt64) -> String {
        if size < 10_000 {
            return "\(size) B"
        } else if size < 1024 * 1024 {
            return String(format: "%.1f K", Double(size) / 1024.0)
        } else if size < 1024 * 1024 * 1024 {
            return String(format: "%.1f M", Double(size) / (1024.0 * 1024.0))
        } else {
            return String(format: "%.2f G", Double(size) / (1024.0 * 1024.0 * 1024.0))
        }
    }

    private static func copyDirectoryRecursive(src: URL, dst: URL) throws {
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        let entries = try FileManager.default.contentsOfDirectory(
            at: src,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey],
            options: []
        )
        for entry in entries {
            let values = try entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            let dstChild = dst.appendingPathComponent(entry.lastPathComponent)
            if values.isSymbolicLink == true {
                // Copy the link itself so recursive copy cannot escape via directory symlinks.
                if FileManager.default.fileExists(atPath: dstChild.path) {
                    try FileManager.default.removeItem(at: dstChild)
                }
                try FileManager.default.copyItem(at: entry, to: dstChild)
                continue
            }
            if values.isDirectory == true {
                try copyDirectoryRecursive(src: entry, dst: dstChild)
            } else {
                if FileManager.default.fileExists(atPath: dstChild.path) {
                    try FileManager.default.removeItem(at: dstChild)
                }
                try FileManager.default.copyItem(at: entry, to: dstChild)
            }
        }
    }
}

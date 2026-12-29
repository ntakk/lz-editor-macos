import Foundation

/// Persists security-scoped bookmarks so App Sandbox can reopen user-granted folders.
final class BookmarkStore {
    static let shared = BookmarkStore()

    private let defaultsKey = "lz.editor.securityScopedBookmarks"
    private var accessed: [URL] = []

    private init() {}

    func restoreAll() {
        let stored = UserDefaults.standard.array(forKey: defaultsKey) as? [Data] ?? []
        for data in stored {
            var stale = false
            guard let url = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) else {
                continue
            }
            _ = startAccessing(url)
            if stale {
                persist(url)
            }
        }
    }

    @discardableResult
    func startAccessing(_ url: URL) -> Bool {
        if accessed.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) {
            return true
        }
        let ok = url.startAccessingSecurityScopedResource()
        if ok {
            accessed.append(url)
        }
        persist(url)
        return ok || FileManager.default.isReadableFile(atPath: url.path)
    }

    func persist(_ url: URL) {
        guard let data = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else {
            return
        }
        var stored = UserDefaults.standard.array(forKey: defaultsKey) as? [Data] ?? []
        if !stored.contains(data) {
            stored.append(data)
            UserDefaults.standard.set(stored, forKey: defaultsKey)
        }
    }

    func stopAll() {
        for url in accessed {
            url.stopAccessingSecurityScopedResource()
        }
        accessed.removeAll()
    }

    private let folderKey = "lz.editor.grantedFolderPath"

    func rememberFolder(_ url: URL) {
        UserDefaults.standard.set(url.standardizedFileURL.path, forKey: folderKey)
    }

    /// The folder the user chose for the filer, if its access was restored.
    var rememberedFolder: URL? {
        if let path = UserDefaults.standard.string(forKey: folderKey),
           let url = accessed.first(where: { $0.standardizedFileURL.path == path }) {
            return url
        }
        return accessed.first(where: { url in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
                && (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
        })
    }

    var hasAnyGrant: Bool {
        !accessed.isEmpty || ((UserDefaults.standard.array(forKey: defaultsKey) as? [Data])?.isEmpty == false)
    }
}

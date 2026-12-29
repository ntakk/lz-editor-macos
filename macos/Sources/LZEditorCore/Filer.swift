import Foundation

public enum ActivePane: Equatable {
    case left
    case right

    public func toggled() -> ActivePane {
        self == .left ? .right : .left
    }
}

public enum SortMode: Equatable {
    case nameAsc
    case modifiedDesc
    case sizeDesc
    case extAsc

    public func next() -> SortMode {
        switch self {
        case .nameAsc: return .modifiedDesc
        case .modifiedDesc: return .sizeDesc
        case .sizeDesc: return .extAsc
        case .extAsc: return .nameAsc
        }
    }

    public func label() -> String {
        switch self {
        case .nameAsc: return "名前順"
        case .modifiedDesc: return "更新順"
        case .sizeDesc: return "サイズ順"
        case .extAsc: return "拡張子順"
        }
    }
}

public struct FileEntry: Equatable, Hashable {
    public var name: String
    public var url: URL
    public var isDir: Bool
    public var isParent: Bool
    public var size: UInt64
    public var modified: Date?
    public var modifiedStr: String

    public init(
        name: String,
        url: URL,
        isDir: Bool,
        isParent: Bool,
        size: UInt64,
        modified: Date?,
        modifiedStr: String
    ) {
        self.name = name
        self.url = url
        self.isDir = isDir
        self.isParent = isParent
        self.size = size
        self.modified = modified
        self.modifiedStr = modifiedStr
    }
}

public final class FilerPane {
    public var currentDir: URL
    public var entries: [FileEntry] = []
    public var cursor: Int = 0
    public var scrollY: CGFloat = 0
    public var needScrollToCursor = false
    public var marked: Set<URL> = []
    public var sortMode: SortMode = .nameAsc

    public init(initialDir: URL) {
        currentDir = PathSecurity.canonicalURL(initialDir)
        _ = try? refresh()
    }

    @discardableResult
    public func refresh() throws -> [FileEntry] {
        let prevName = entries.indices.contains(cursor) ? entries[cursor].name : nil
        var next: [FileEntry] = []
        let parent = currentDir.deletingLastPathComponent()
        if currentDir.path != "/", parent.path != currentDir.path {
            next.append(FileEntry(
                name: "..",
                url: parent,
                isDir: true,
                isParent: true,
                size: 0,
                modified: nil,
                modifiedStr: ""
            ))
        }

        let urls = try FileManager.default.contentsOfDirectory(
            at: currentDir,
            includingPropertiesForKeys: [
                .isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey,
            ],
            options: []
        )
        var children: [FileEntry] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: [
                .isDirectoryKey, .fileSizeKey, .contentModificationDateKey,
            ])
            let isDir = values?.isDirectory ?? false
            let size = UInt64(values?.fileSize ?? 0)
            let modified = values?.contentModificationDate
            children.append(FileEntry(
                name: url.lastPathComponent,
                url: url,
                isDir: isDir,
                isParent: false,
                size: size,
                modified: modified,
                modifiedStr: formatDate(modified)
            ))
        }
        sortEntries(&children, mode: sortMode)
        next.append(contentsOf: children)

        let valid = Set(next.filter { !$0.isParent }.map(\.url))
        marked = marked.filter { valid.contains($0) }
        entries = next

        if let prevName, let idx = entries.firstIndex(where: { $0.name == prevName }) {
            cursor = idx
        }
        if entries.isEmpty {
            cursor = 0
        } else {
            cursor = min(cursor, entries.count - 1)
        }
        return entries
    }

    public func enterDir(_ dir: URL) throws {
        let prev = currentDir
        currentDir = PathSecurity.canonicalURL(dir)
        marked.removeAll()
        cursor = 0
        scrollY = 0
        do {
            try refresh()
        } catch {
            currentDir = prev
            _ = try? refresh()
            throw error
        }
        needScrollToCursor = true
    }

    @discardableResult
    public func goParent() throws -> Bool {
        if currentDir.path == "/" {
            return false
        }
        let parent = currentDir.deletingLastPathComponent()
        if parent.path == currentDir.path {
            return false
        }
        let oldName = currentDir.lastPathComponent
        try enterDir(parent)
        if let idx = entries.firstIndex(where: { $0.name == oldName }) {
            cursor = idx
            needScrollToCursor = true
        }
        return true
    }

    public func selectedEntry() -> FileEntry? {
        guard entries.indices.contains(cursor) else { return nil }
        return entries[cursor]
    }

    public func moveUp() {
        if cursor > 0 {
            cursor -= 1
            needScrollToCursor = true
        }
    }

    public func moveDown() {
        if cursor + 1 < entries.count {
            cursor += 1
            needScrollToCursor = true
        }
    }

    public func movePageUp(_ rows: Int) {
        cursor = max(cursor - max(rows, 1), 0)
        needScrollToCursor = true
    }

    public func movePageDown(_ rows: Int) {
        if !entries.isEmpty {
            cursor = min(cursor + max(rows, 1), entries.count - 1)
            needScrollToCursor = true
        }
    }

    public func moveTop() {
        cursor = 0
        needScrollToCursor = true
    }

    public func moveBottom() {
        if !entries.isEmpty {
            cursor = entries.count - 1
            needScrollToCursor = true
        }
    }

    public func toggleMarkAndAdvance() {
        if let entry = selectedEntry(), !entry.isParent {
            if marked.contains(entry.url) {
                marked.remove(entry.url)
            } else {
                marked.insert(entry.url)
            }
        }
        moveDown()
    }

    @discardableResult
    public func cycleSort() -> SortMode {
        sortMode = sortMode.next()
        _ = try? refresh()
        return sortMode
    }

    public func targetEntries() -> [FileEntry] {
        if !marked.isEmpty {
            return entries.filter { !$0.isParent && marked.contains($0.url) }
        }
        if let entry = selectedEntry(), !entry.isParent {
            return [entry]
        }
        return []
    }
}

public final class FilerState {
    public var left: FilerPane
    public var right: FilerPane
    public var active: ActivePane

    public init(initialDir: URL) {
        left = FilerPane(initialDir: initialDir)
        right = FilerPane(initialDir: initialDir)
        active = .left
    }

    public func activePane() -> FilerPane {
        active == .left ? left : right
    }

    public func inactivePane() -> FilerPane {
        active == .left ? right : left
    }

    public func refreshBoth() {
        _ = try? left.refresh()
        _ = try? right.refresh()
    }
}

private func sortEntries(_ entries: inout [FileEntry], mode: SortMode) {
    entries.sort { a, b in
        if a.isDir != b.isDir {
            return a.isDir && !b.isDir
        }
        switch mode {
        case .nameAsc:
            return a.name.lowercased() < b.name.lowercased()
        case .modifiedDesc:
            if a.modified != b.modified {
                return (a.modified ?? .distantPast) > (b.modified ?? .distantPast)
            }
            return a.name.lowercased() < b.name.lowercased()
        case .sizeDesc:
            if a.size != b.size {
                return a.size > b.size
            }
            return a.name.lowercased() < b.name.lowercased()
        case .extAsc:
            let extA = (a.name as NSString).pathExtension.lowercased()
            let extB = (b.name as NSString).pathExtension.lowercased()
            if extA != extB {
                return extA < extB
            }
            return a.name.lowercased() < b.name.lowercased()
        }
    }
}

private func formatDate(_ date: Date?) -> String {
    guard let date else {
        return "----/--/-- --:--"
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.string(from: date)
}

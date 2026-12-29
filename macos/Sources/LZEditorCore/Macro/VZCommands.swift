import Foundation

extension VZCommand {
    private static let numbers: [VZChar: Int] = [
        "[": 3, "m": 4, "e": 5, "x": 6, "s": 7, "d": 8, "a": 9, "f": 10, "<": 11, ">": 12, "v": 13,
        "h": 14, "g": 15, "t": 17, "u": 20, "P": 25, "w": 31, "z": 32, "r": 35, "c": 36, "^": 41, "_": 42,
        "@": 43, "U": 43, "M": 44, "J": 45, "b": 46, "y": 47, "i": 48, "k": 49, "p": 50, "B": 52, "n": 53,
        "l": 54, "F": 55, "G": 59, "W": 62, "T": 63, "Y": 64, "I": 68, "O": 70, "R": 71, "N": 72, "C": 73,
        "L": 74, "S": 75, "A": 76, "Q": 77, "E": 78,
    ]

    private static let labels: [Int: String] = [
        1: "直前のコマンド実行", 2: "キーボードマクロ", 3: "エスケープ", 4: "リターン", 5: "↑", 6: "↓", 7: "←", 8: "→",
        9: "１語←", 10: "１語→", 11: "論理行頭", 12: "論理行末", 13: "挿入モード", 14: "バックスペース",
        15: "１文字削除", 16: "語の先頭まで削除", 17: "語の終りまで削除", 18: "行頭まで削除", 19: "行末まで削除",
        20: "削除文字（列）復活", 21: "タブ", 22: "制御文字入力", 23: "１語大／小文字変換", 24: "文字列の複写",
        25: "ファイル名の複写", 30: "ページングモード", 31: "ロールアップ", 32: "ロールダウン",
        33: "ロールアップ２行", 34: "ロールダウン２行", 35: "ページアップ", 36: "ページダウン",
        37: "スムースアップ", 38: "スムースダウン", 39: "画面の上端", 40: "画面の下端", 41: "ファイルの先頭",
        42: "ファイルの最後", 43: "直前のカーソル位置", 44: "カーソル位置マーク", 45: "J 指定行番号ジャンプ",
        46: "ブロックモード", 47: "行･ブロック削除", 48: "行･ブロック挿入", 49: "行･ブロック記憶",
        50: "行･ブロック複写", 51: "C スタックの消去", 52: "B ブロックの先頭／最後", 53: "１行挿入", 54: "U 行の回復",
        55: "検索文字列の設定", 56: "文字列の置換", 57: "直前の置換の再実行", 58: "対応する()[]{}<>",
        59: "検索文字列の取得", 60: "タグ情報の取得", 61: "文字列の選択複写", 62: "ウィンドウ切替え",
        63: "編集テキスト切替え", 64: "分割モード切替え", 65: "分割位置の変更", 66: "L 表示行数切替え",
        67: "R Read onlyモード", 68: "I インデントの変更", 69: "テキストの比較", 70: "O ファイルのオープン",
        71: "R Read onlyオープン", 72: "N 新規ファイルオープン", 73: "C ファイルのクローズ",
        74: "L クローズ･オープン", 75: "S ファイルのセーブ", 76: "A 既存ファイルへ追加", 77: "Q エディタを終了",
        78: "E DOSコマンド実行", 79: "P DOS画面出力の参照", 80: "再カスタマイズ", 81: "キーボードマクロ文挿入",
        82: "P ファイル名の変更", 83: "プロファイル情報のセーブ", 88: "選択←", 89: "選択→", 90: "選択↑", 91: "選択↓",
        92: "先頭／最後", 93: "ウィンドウ切替え", 94: "親ディレクトリ", 95: "DOS画面出力の参照",
        96: "エイリアス一覧", 97: "コマンドの展開再表示", 98: "ファイラー",
    ]

    public var number: Int {
        switch self {
        case .number(let n): return n
        case .symbol(let c): return Self.numbers[c] ?? 0
        }
    }

    public var keycode: Int16 { Int16(0x100 + number) }
    public var label: String? { Self.labels[number] }
}

public enum VZCode {
    public static func code(of c: VZChar) -> Int16 { ShiftJIS.vzCode(c) }
    public static func char(of code: Int16) -> VZChar? { ShiftJIS.vzChar(code) }

    /// Cell width on VZ's screen grid, where Japanese symbols and box drawing are full width.
    public static func width(_ c: VZChar) -> Int {
        let w = charDisplayWidth(c)
        if w == 1, c.value >= 0xA0, ShiftJIS.vzCode(c) < 0, ShiftJIS.vzChar(ShiftJIS.vzCode(c)) == c { return 2 }
        return w
    }

    static func classify(_ c: VZChar) -> (ct: Int16, ck: Int16) {
        let ck: Int16 = c != "\t" && width(c) >= 2 ? 1 : 0
        let v = c.value
        if v <= 0x20 || v == 0x3000 { return (2, ck) }
        if (0x3040...0x309F).contains(v) { return (4, ck) }
        switch v {
        case 0x21...0x2F, 0x3A...0x40, 0x5B...0x60, 0x7B...0x7E, 0x2500...0x26FF, 0x3001...0x303F,
             0xFF01...0xFF0F, 0xFF1A...0xFF20, 0xFF3B...0xFF40, 0xFF5B...0xFF65:
            return (3, ck)
        default:
            return (ck == 1 ? 5 : 6, ck)
        }
    }

    private static let pauseKeys: [Int16: Int16] = [
        0x1B: 0x103, 0x0D: 0x104, 0x05: 0x105, 0x18: 0x106, 0x13: 0x107, 0x04: 0x108, 0x01: 0x109,
        0x06: 0x10A, 0x11: 0x10B, 0x16: 0x10D, 0x08: 0x10E, 0x07: 0x10F, 0x09: 0x115, 0x12: 0x123, 0x03: 0x124,
    ]

    static func pauseKey(_ raw: Int16) -> Int16 { pauseKeys[raw] ?? raw }
}

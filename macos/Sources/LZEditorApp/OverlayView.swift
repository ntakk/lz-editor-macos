import AppKit
import LZEditorCore

final class OverlayView: NSView, NSTextFieldDelegate {
    weak var model: AppModel?
    private let panel = FlippedView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let input = NSTextField()
    private let okButton = NSButton(title: "OK", target: nil, action: nil)
    private let cancelButton = NSButton(title: "キャンセル", target: nil, action: nil)

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        panel.wantsLayer = true
        panel.layer?.backgroundColor = Theme.statusBg.cgColor
        panel.layer?.borderColor = Theme.textCyan.cgColor
        panel.layer?.borderWidth = 1.5
        titleLabel.font = Theme.uiFont(size: 15, bold: true)
        titleLabel.textColor = Theme.textCyan
        titleLabel.drawsBackground = false
        bodyLabel.font = Theme.uiFont(size: 13)
        bodyLabel.textColor = Theme.textWhite
        bodyLabel.drawsBackground = false
        input.font = Theme.editorFont(size: 14)
        input.delegate = self
        okButton.target = self
        okButton.action = #selector(okClicked)
        cancelButton.target = self
        cancelButton.action = #selector(cancelClicked)
        addSubview(panel)
        panel.addSubview(titleLabel)
        panel.addSubview(bodyLabel)
        panel.addSubview(input)
        panel.addSubview(okButton)
        panel.addSubview(cancelButton)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        var isHelp = false
        if case .help? = model?.overlay { isHelp = true }
        let w: CGFloat = isHelp ? 540 : 460
        let bodyH: CGFloat = isHelp
            ? min(ceil(bodyLabel.sizeThatFits(NSSize(width: w - 32, height: .greatestFiniteMagnitude)).height) + 8, max(bounds.height - 120, 90))
            : 90
        let h: CGFloat = isHelp ? bodyH + 100 : 220
        panel.frame = NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        titleLabel.frame = NSRect(x: 16, y: 14, width: w - 32, height: 22)
        bodyLabel.frame = NSRect(x: 16, y: 42, width: w - 32, height: bodyH)
        input.frame = NSRect(x: 16, y: 132, width: w - 32, height: 24)
        okButton.frame = NSRect(x: w - 220, y: h - 48, width: 96, height: 28)
        cancelButton.frame = NSRect(x: w - 116, y: h - 48, width: 100, height: 28)
    }

    func syncField() {
        guard let model else { return }
        cancelButton.title = "キャンセル"
        switch model.overlay {
        case .none:
            isHidden = true
            return
        case .help:
            titleLabel.stringValue = model.mode == .editor ? "LZ Editor - キーバインド (F1 / ESC で閉じる)" : "LZ Filer - 操作 (F1 / ESC で閉じる)"
            bodyLabel.stringValue = helpText(model)
            input.isHidden = true
            okButton.title = "閉じる"
            cancelButton.isHidden = true
        case .rename(_, let name):
            titleLabel.stringValue = "リネーム (F2)"
            bodyLabel.stringValue = "新しい名前を入力してください"
            input.isHidden = false
            input.stringValue = model.overlayInput.isEmpty ? name : model.overlayInput
            okButton.title = "変更"
            cancelButton.isHidden = false
            window?.makeFirstResponder(input)
        case .newFile:
            titleLabel.stringValue = "新規ファイル作成 (F3)"
            bodyLabel.stringValue = "新しいファイル名を入力 (例: memo.txt)"
            input.isHidden = false
            input.stringValue = model.overlayInput
            okButton.title = "作成して開く"
            cancelButton.isHidden = false
            window?.makeFirstResponder(input)
        case .newDir:
            titleLabel.stringValue = "新規フォルダ作成 (F7)"
            bodyLabel.stringValue = "新しいフォルダ名を入力"
            input.isHidden = false
            input.stringValue = model.overlayInput
            okButton.title = "作成"
            cancelButton.isHidden = false
            window?.makeFirstResponder(input)
        case .confirmCopyOrMove(let isMove, let targets, let dst):
            let op = isMove ? "移動" : "コピー"
            titleLabel.stringValue = "ファイル\(op)確認"
            bodyLabel.stringValue = "\(targets.count)件を反対側ペインへ\(op)しますか？\n宛先: \(dst.path)\n" + targets.prefix(6).map { "  - \($0.name)" }.joined(separator: "\n")
            input.isHidden = true
            okButton.title = "実行"
            cancelButton.isHidden = false
        case .confirmDelete(let targets):
            titleLabel.stringValue = "削除確認 (F6)"
            bodyLabel.stringValue = "以下の \(targets.count)件 を完全に削除します。よろしいですか？\n" + targets.prefix(6).map { "  - \($0.isDir ? "[DIR] " : "")\($0.name)" }.joined(separator: "\n")
            input.isHidden = true
            okButton.title = "削除実行"
            cancelButton.isHidden = false
        case .vzPrompt:
            let p = model.vzPrompt
            let text = p?.kind == .text
            titleLabel.stringValue = p?.title ?? ""
            bodyLabel.stringValue = p?.message ?? ""
            input.isHidden = !text
            input.stringValue = model.overlayInput
            okButton.title = text ? "OK" : "はい (Y)"
            cancelButton.title = text ? "キャンセル" : "いいえ (N)"
            cancelButton.isHidden = false
            if text { window?.makeFirstResponder(input) }
        case .confirmCloseBuffer(_, let name):
            titleLabel.stringValue = "バッファを閉じる確認"
            bodyLabel.stringValue = "「\(name)」には未保存の変更があります。保存せず閉じますか？"
            input.isHidden = true
            okButton.title = "保存せず閉じる"
            cancelButton.isHidden = false
        }
        needsLayout = true
        needsDisplay = true
    }

    func controlTextDidChange(_ obj: Notification) {
        model?.overlayInput = input.stringValue
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(insertNewline(_:)) {
            okClicked()
            return true
        }
        if commandSelector == #selector(cancelOperation(_:)) {
            cancelClicked()
            return true
        }
        return false
    }

    @objc private func okClicked() {
        guard let model else { return }
        switch model.overlay {
        case .help:
            model.cancelOverlay()
        case .vzPrompt where model.vzPrompt?.kind == .text, .rename, .newFile, .newDir:
            model.overlayInput = input.stringValue
            model.submitOverlayInput()
        default:
            model.confirmOverlayYes()
        }
    }

    @objc private func cancelClicked() {
        model?.cancelOverlay()
    }

    private func helpText(_ model: AppModel) -> String {
        if model.mode == .editor {
            return """
            Ctrl+E/S/D/X  ダイヤモンドカーソル
            Ctrl+A / Ctrl+F  単語移動
            Ctrl+Q+S / Ctrl+Q+D  行頭・行末
            Ctrl+Y  行削除    Ctrl+W  バッファ切替
            ⌃Tab  直前のバッファ    ⌃B  バッファ一覧
            ⌘W / ⌃Q C  バッファを閉じる    ⌃Q ⌃C  末尾
            ⌃Q Q / ⌃Q X  終了    待機中は ESC で取消
            Ctrl+P / Option+P  Markdown 切替
            ESC / F9  2画面ファイラー    F10  保存
            Shift+矢印 / ドラッグ / Shift+クリック  範囲選択
            ⌥+ドラッグ / ⌥⇧+↑↓  矩形選択
            ⌥+←→  単語移動    ⌘+矢印  行頭行末・先頭末尾
            ⌘A  すべて選択    ⌘C / ⌘X / ⌘V  コピー・切り取り・貼り付け
            ⌘Z / ⇧⌘Z  元に戻す・やり直す
            ⌘N / ⌘O / ⌘S  新規・開く・保存    ⌘P / ⌃Q P  印刷
            ⌘F / ⌃Q F  検索    ⌥⌘F / ⌃Q A  置換
            ⌘G / ⌃L  次を検索    ⇧ 併用で前を検索
            ⌥⌘R / ⌥⌘P / ⌥⌘M  マクロ記録・再生・履歴
            ⌥⌘O  VZ DEF 読込    ⌥⌘V  VZ マクロ一覧    ⌘.  中断
            ⌘L / ⌃Q J  指定行へジャンプ    ⌥⌘E  マクロを VZ.DEF 形式でコピー
            追記・ファイル名変更はファイルメニュー、読み取り専用はツールメニュー
            """
        }
        return """
        Ctrl+E/X  ファイルカーソル    Tab  左右切替
        Enter  開く    Space  マーク
        F2/F3/F7  リネーム/新規/フォルダ
        F4/F5/F6  コピー/移動/削除
        ESC / F9  エディタへ    F10  終了
        ⌘P / ⌃Q P  編集中のバッファを印刷
        """
    }
}

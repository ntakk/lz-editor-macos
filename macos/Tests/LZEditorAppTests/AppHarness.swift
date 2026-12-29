import AppKit
@testable import LZEditorApp
@testable import LZEditorCore


final class AppHarness: AppModelDelegate {
    let model: AppModel
    let root: RootView
    let window: NSWindow
    var buf: TextBuffer { model.curBuf() }

    init(_ lines: [String]) {
        _ = NSApplication.shared
        model = AppModel(initialFile: nil)
        model.curBuf().lines = lines
        root = RootView(model: model)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1024, height: 680), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = root
        model.window = window
        model.delegate = self
        root.layout()
        root.focusCanvas()
    }

    func appModelDidChange(_ model: AppModel) { root.refresh() }
    func appModelNeedsFirstResponder(_ model: AppModel) { root.focusCanvas() }

    @discardableResult
    func key(_ code: UInt16, _ chars: String = "", _ flags: NSEvent.ModifierFlags = []) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code
        )!
        return root.handleKey(event)
    }

    func typeInField(_ text: String) {
        (window.firstResponder as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }
}

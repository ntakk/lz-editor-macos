import XCTest
@testable import LZEditorCore

final class MarkdownTests: XCTestCase {
    private func toLines(_ s: String) -> [String] {
        s.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    func testHeadingsAndHorizontalRule() {
        let src = "# 見出し1\n## Heading 2 ##\n### Subheading\n\n---\n"
        let blocks = parseMarkdown(toLines(src))
        XCTAssertEqual(blocks.count, 4)
        XCTAssertEqual(blocks[0], .heading(level: 1, inlines: [.text("見出し1")]))
        XCTAssertEqual(blocks[1], .heading(level: 2, inlines: [.text("Heading 2")]))
        XCTAssertEqual(blocks[2], .heading(level: 3, inlines: [.text("Subheading")]))
        XCTAssertEqual(blocks[3], .horizontalRule)
    }

    func testInlineFormattingAndSnakeCaseSafety() {
        let inlines = parseInlines(
            "通常 **太字** *斜体* `inline_code` foo_bar_baz ~~打消~~ [LZ](https://example.com)"
        )
        XCTAssertEqual(
            inlines,
            [
                .text("通常 "),
                .bold([.text("太字")]),
                .text(" "),
                .italic([.text("斜体")]),
                .text(" "),
                .code("inline_code"),
                .text(" foo_bar_baz "),
                .strikethrough([.text("打消")]),
                .text(" "),
                .link(label: "LZ", url: "https://example.com"),
            ]
        )
    }

    func testCodeBlockListsQuotesAndTable() {
        let src = """
        ```rust
        fn main() {
            println!("hello");
        }
        ```

        - 項目A
          - [x] 完了タスク
          - [ ] 未完了タスク
        1. 第一項目
        2. 第二項目

        > 引用テスト
        > 2行目

        | Key | Action |
        | --- | --- |
        | `Ctrl+P` | Preview |
        """
        let blocks = parseMarkdown(toLines(src))
        XCTAssertEqual(
            blocks[0],
            .codeBlock(lang: "rust", code: "fn main() {\n    println!(\"hello\");\n}")
        )
        if case .bulletItem(let indent, let task, _) = blocks[1] {
            XCTAssertEqual(indent, 0)
            XCTAssertNil(task)
        } else {
            XCTFail("expected bullet")
        }
        if case .bulletItem(let indent, let task, _) = blocks[2] {
            XCTAssertEqual(indent, 1)
            XCTAssertEqual(task, true)
        } else {
            XCTFail("expected task bullet")
        }
        if case .bulletItem(_, let task, _) = blocks[3] {
            XCTAssertEqual(task, false)
        } else {
            XCTFail("expected unchecked task")
        }
        if case .orderedItem(_, let number, _) = blocks[4] {
            XCTAssertEqual(number, "1.")
        } else {
            XCTFail("expected ordered item")
        }
        XCTAssertTrue(blocks.contains { if case .blockQuote(let depth, _) = $0 { return depth == 1 } else { return false } })
        XCTAssertTrue(blocks.contains {
            if case .table(let headers, let rows) = $0 {
                return headers.count == 2 && rows.count == 1
            }
            return false
        })
    }

    func testHardLineBreakAndAutolink() {
        let src = "行1  \n行2 <https://github.com/TouryuTamane/lz-editor>"
        let blocks = parseMarkdown(toLines(src))
        XCTAssertEqual(blocks.count, 1)
        guard case .paragraph(let inlines) = blocks[0] else {
            return XCTFail("expected paragraph")
        }
        XCTAssertTrue(inlines.contains(.lineBreak))
        XCTAssertTrue(inlines.contains {
            if case .link(_, let url) = $0 {
                return url == "https://github.com/TouryuTamane/lz-editor"
            }
            return false
        })
    }
}

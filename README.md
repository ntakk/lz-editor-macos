# LZ Editor for Mac

**LZ Editor for Mac is a native macOS text editor and 2-pane filer inspired by VZ Editor, written in Swift and AppKit.**  
**往年の VZ Editor の操作感を再現した、Swift と AppKit 製の macOS ネイティブ テキストエディタ＆2画面ファイラーです。**

---

## Screenshot / スクリーンショット

![LZ Editor - Editor Mode](docs/screenshots/editor.png)

---

## About / 概要

**LZ Editor for Mac** は、Linux 向けに公開された **LZ Editor** を macOS ネイティブアプリとして作り直したものです。ダイヤモンドカーソル、`ESC` で切り替わる2画面ファイラー、PC-98 風の紺色の画面を、macOS 上でそのまま使えます。

**LZ Editor for Mac** reimplements **LZ Editor** as a native macOS application. It keeps the diamond cursor, the instant `ESC` 2-pane filer, and the PC-98-style navy interface.

---

## Features / 主な特徴

- **macOS ネイティブアプリ / Native macOS app**  
  Swift と AppKit で実装し、`.app` バンドルとして起動できます。Finder の「このアプリケーションで開く」やアイコンへのドロップでファイルを開けます。  
  Built with Swift and AppKit as an `.app` bundle. Open files with Finder's “Open With” or by dropping them on the app icon.

- **PC-98 / VZ Editor 風デザイン / Classic PC-98 & VZ Editor look**  
  濃紺（`#081838`）の背景、行番号、改行マーク（`↵`）と `[EOF]`、ステータスバー、クリックできる `F1`〜`F10` のガイドバーを備えます。  
  Deep navy background, line numbers, newline and `[EOF]` markers, a status bar, and a clickable `F1`–`F10` guide bar.

- **日本語表示と日本語入力 / Japanese text and input**  
  macOS 標準のヒラギノフォントで日本語を表示し、入力ソースの変換中の文字をカーソル位置に表示します。  
  Renders Japanese with the system Hiragino fonts and shows IME composition inline at the cursor.

- **Shift_JIS / CP932**  
  UTF-8 として読めないファイルは Shift_JIS（CP932）として開き、同じ文字コードで保存します。PC-98 の罫線コードにも対応しています。Shift_JIS で表せない文字がある場合は、保存前に UTF-8 で保存するかを選べます。  
  Files that are not valid UTF-8 open and save as Shift_JIS (CP932), including PC-98 box-drawing codes. When a character cannot be stored, you can save as UTF-8 instead.

- **VZ 互換キーバインド / VZ-style keybindings**  
  ダイヤモンドカーソル（`Control+E/S/D/X`）、単語移動、2段階コマンド（`Control+Q`、`Control+K`）に対応しています。  
  Diamond cursor navigation, word movement, and two-stroke commands.

- **2画面ファイラー / 2-pane filer**  
  `ESC` でエディタと2画面ファイラーを切り替えます。ファイルのマーク、並べ替え、コピー、移動、削除、名前変更、ファイルとフォルダの作成ができます。  
  Switch between the editor and the dual-pane filer with `ESC`. Mark, sort, copy, move, delete, rename, and create files and folders.

- **複数バッファ / Multiple buffers**  
  複数のファイルを開き、タブ、`Control+W`、`Control+Tab`、バッファ一覧で切り替えられます。カーソル位置とスクロール位置はバッファごとに保持されます。  
  Open several files and switch between them with tabs, `Control+W`, `Control+Tab`, or the buffer list.

- **フォントサイズ変更と Markdown ビュー / Font scaling and Markdown view**  
  `Control++` / `Control+-` / `Control+0` でフォントサイズを変え、`Control+P` で Markdown の編集とプレビューを切り替えます。  
  Scale the font in real time and toggle between editing and a Markdown preview.

- **編集機能 / Editing**  
  キーボードやマウスでの範囲選択と矩形選択、すべて選択、元に戻す・やり直す、切り取り・コピー・貼り付けに対応しています。選択範囲がないときの切り取り・コピーは行単位です。標準の「開く」「保存」パネルを使います。  
  Select text or a rectangular block with the keyboard or mouse, select all, undo/redo, and cut, copy, and paste. Without a selection, cut and copy act on the current line. Uses the standard macOS Open and Save panels.

- **検索と置換 / Search and replace**  
  インクリメンタル検索、一致箇所の強調表示、マッチ数の表示、1件ずつまたは一括の置換に対応しています。複数行を選択して置換を開くと、選択範囲内だけを置換します。  
  Incremental search with highlighted matches and a match count, plus single or bulk replacement, optionally limited to a selection.

- **設定 / Settings**  
  `Command+,` の設定画面で、基準フォントサイズ、起動時の桁数と行数、行番号・改行マーク・全角スペースとタブの表示、右端での折り返しを変更できます。折り返しはツールメニューからも切り替えられ、上下移動は表示上の行に沿って動きます。設定は次回の起動時にも引き継がれます。  
  Press `Command+,` to set the base font size, the startup grid, and the visibility of line numbers, newline marks, and whitespace marks, and word wrap. Word wrap is also in the Tools menu, and vertical movement then follows the wrapped rows. Settings are kept between launches.

- **印刷 / Printing**  
  `Command+P` または `Control+Q` → `P` で、行番号の有無を選べるソースコード印刷と、白背景の Markdown 整形印刷を使えます。  
  Print source code with optional line numbers, or formatted Markdown on a white page, with `Command+P` or `Control+Q` → `P`.

- **キーボードマクロ / Keyboard macros**  
  `Option+Command+R` で編集操作の記録を開始・終了し、`Option+Command+P` で再生します。`Option+Command+M` で直近 10 件の履歴から選んで再生できます。日本語入力は確定した文字列を記録します。  
  Record edits with `Option+Command+R`, replay them with `Option+Command+P`, and pick from the last 10 recordings with `Option+Command+M`. IME input is recorded once committed.

- **セキュリティ / Security**  
  App Sandbox と Hardened Runtime を有効にしています。ファイルへのアクセスは、ユーザーが選択したファイルとフォルダに限られます。  
  Runs inside the App Sandbox with the Hardened Runtime. File access is limited to files and folders you choose.

---

## Keybindings / キーバインド

macOS のキーボードでは、`F1`〜`F10` を押すときに `fn`（地球儀）キーとの同時押しが必要な場合があります。「システム設定」>「キーボード」>「キーボードショートカット」>「ファンクションキー」で変更できます。  
On Mac keyboards you may need to hold `fn` (Globe) with `F1`–`F10`. This can be changed in System Settings > Keyboard > Keyboard Shortcuts > Function Keys.

`Control` は VZ 互換の操作、`Command` は macOS 標準のショートカットです。  
`Control` keeps the VZ-style operations, and `Command` provides standard macOS shortcuts.

### Editor Mode / エディタ画面

| Key / キー | Action (EN) | 機能 (JA) |
| :--- | :--- | :--- |
| `Control+E` / `S` / `D` / `X` | Diamond cursor Up / Left / Right / Down | ダイヤモンドカーソル移動（ビュー時は上下スクロール） |
| `Control+A` / `Control+F` | Move word Left / Right | 単語単位の左・右移動 |
| `Control+Q` → `S` / `D` | Line start / Line end | 行頭・行末移動 |
| `Control+Q` → `R` / `Control+Q` → `Control+C` | Document top / bottom | ファイル先頭・末尾移動 |
| `Control+Q` → `C` | Close current buffer | 現在のバッファを閉じる |
| `Control+Q` → `Q` / `X` | Quit | 終了 |
| `Control+Q` / `Control+K` prefix | Two-stroke commands also work while holding `Control`; `ESC` cancels | 2打目は `Control` を押したままでも可、`ESC` で取消 |
| `Control+Y` | Delete current line | 現在行の削除 |
| `Control+G` / `fn+Delete` | Delete character at cursor | カーソル位置の1文字削除 |
| `Delete` / `Control+H` | Delete previous character | 前1文字削除 |
| `Control+W` (`Control+Shift+W`) | Next (previous) buffer | 次（前）のバッファへ切替 |
| `Control+Tab` | Switch with the previously used buffer | 直前に使っていたバッファと切替 |
| `Control+B` | Buffer list | バッファ一覧 |
| `Control+P` / `Option+P` / `Control+K` → `V` | Toggle Markdown Edit / View | Markdown 編集 / ビュー切替 |
| `Control++` / `Control+-` / `Control+0` | Zoom font in / out / reset | フォントサイズ拡大・縮小・リセット |
| `Control+K` → `D` / `F10` | Save | 上書き保存 / 名前を付けて保存 |
| `ESC` / `Control+K` → `Q` / `F9` | Switch to 2-pane filer | 2画面ファイラーへ切替 |
| `F1` | Toggle help | ヘルプ表示 |
| `F2` / `F3` | New buffer / Open file | 新規バッファ / ファイルを開く |
| `Control+Q` → `F` / `A` | Search / Replace | 検索 / 置換 |
| `Control+Q` → `P` | Print | 印刷 |
| `Control+L` (`Control+Shift+L`) | Find next (previous) | 次（前）を検索 |
| `Shift` + arrows / `Home` / `End` / `PageUp` / `PageDown` | Extend selection | 範囲選択 |
| Drag / `Shift` + click | Select with mouse / extend selection | マウスで範囲選択 / 選択を拡張 |
| `Option` + drag / `Option+Shift+↑` / `↓` | Rectangular selection (then `Option+Shift` + arrows to adjust) | 矩形選択（開始後は `⌥⇧`+矢印で調整） |
| `Option+←` / `Option+→` (`+Shift`) | Move by word (extend selection) | 単語単位の移動（範囲選択） |

### macOS Shortcuts / macOS 標準ショートカット

| Key / キー | Action (EN) | 機能 (JA) |
| :--- | :--- | :--- |
| `Command+A` | Select all | すべて選択 |
| `Command+C` / `X` / `V` | Copy / Cut / Paste | コピー / 切り取り / 貼り付け |
| `Command+F` / `Option+Command+F` | Search / Replace (`Enter` next or replace, `Command+Return` replace all, `ESC` close) | 検索 / 置換（`Enter` で次または1件置換、`⌘Return` で全置換、`ESC` で閉じる） |
| `Command+G` / `Shift+Command+G` | Find next / previous | 次 / 前を検索 |
| `Command+Z` / `Shift+Command+Z` | Undo / Redo | 元に戻す / やり直す |
| `Command+W` | Close current buffer | 現在のバッファを閉じる |
| `Command+N` / `O` | New buffer / Open file | 新規バッファ / ファイルを開く |
| `Command+S` / `Shift+Command+S` | Save / Save As | 上書き保存 / 名前を付けて保存 |
| `Command+←` / `→` (`+Shift`) | Line start / end (extend selection) | 行頭 / 行末（範囲選択） |
| `Command+↑` / `↓` (`+Shift`) | Document top / bottom (extend selection) | ファイル先頭 / 末尾（範囲選択） |
| `Command+P` | Print | 印刷 |
| `Option+Command+R` / `P` / `M` | Start or stop macro recording / Replay / Macro history | マクロの記録開始・終了 / 再生 / 履歴 |
| `Command+,` | Settings | 設定 |
| `Command++` / `-` / `0` | Zoom font in / out / reset | フォントサイズ拡大・縮小・リセット |

### 2-Pane Filer Mode / 2画面ファイラー画面

| Key / キー | Action (EN) | 機能 (JA) |
| :--- | :--- | :--- |
| `Control+E` / `Control+X` (`↑` / `↓`) | Move file cursor Up / Down | ファイルカーソル移動 |
| `Tab` | Toggle Left / Right pane | 左右ペイン切替 |
| `Control+S` / `Control+D` (`←` / `→`) | Focus Left / Right pane | 左窓 / 右窓へ切替 |
| `Return` / Double-click | Enter folder or open file | フォルダ移動 / ファイルを開く |
| `Delete` / `Control+H` | Go to parent folder | 親フォルダへ移動 |
| `Space` | Toggle file mark | ファイルマーク |
| `F2` / `F3` / `F7` | Rename / New file / New folder | リネーム / 新規ファイル / フォルダ作成 |
| `F4` / `F5` / `F6` | Copy / Move / Delete | 反対側へコピー / 移動 / 削除 |
| `F8` | Cycle sort order | ソート順切替（名前・更新・サイズ・拡張子） |
| `ESC` / `F9` | Return to editor | エディタ画面へ戻る |
| `F10` | Quit | アプリ終了（未保存時は確認） |
| `Control+Q` → `C` / `Q` / `X` | Close current buffer / Quit | バッファを閉じる / 終了 |
| `Command+P` / `Control+Q` → `P` | Print current buffer | 編集中のバッファを印刷 |

---

## Requirements / 動作環境

- macOS 13 (Ventura) 以降 / macOS 13 (Ventura) or later
- ビルドには Xcode または Swift ツールチェーンが必要です / Xcode or a Swift toolchain is required to build

---

## Build & Run / ビルドと起動

```bash
cd macos

# Tests / テスト
swift test

# Build the app bundle / .app を作成
./scripts/build-app.sh

# Launch / 起動
open -a "../target/macos-native-app/LZ Editor.app"

# Open a file / ファイルを開く
open -a "../target/macos-native-app/LZ Editor.app" ../examples/welcome_ja.txt
```

作成した `LZ Editor.app` は Finder で「アプリケーション」フォルダへコピーして使えます。  
Copy the built `LZ Editor.app` into your Applications folder in Finder to install it.

バンドルは ad-hoc 署名です。ほかの Mac へ配布する場合は、Developer ID による署名と公証が必要です。  
The bundle is ad-hoc signed. Distribution to other Macs requires Developer ID signing and notarization.

### リリース / Release

`v<バージョン>` タグを push すると、GitHub Actions（`.github/workflows/release.yml`）がアプリをテスト・ビルドし、`LZ Editor.app` の zip と SHA-256 を GitHub リリースに添付します。タグは `macos/Resources/Info.plist` の `CFBundleShortVersionString` と一致させてください。同じタグのリリースがすでにある場合は、そのリリースを残したまま、未添付の zip だけを追加します。  
Pushing a `v<version>` tag runs `.github/workflows/release.yml`, which tests and builds the app and attaches a zip of `LZ Editor.app` and its SHA-256 to the GitHub release. The tag must match `CFBundleShortVersionString` in `macos/Resources/Info.plist`. If a release for that tag already exists, the workflow keeps it and only adds the zip when it is missing.

### ファイルへのアクセス / File access

アクセスできる場所がまだない状態で起動すると、ファイラーで使うフォルダの選択を求められます。メニューバーの「ファイル」>「フォルダへのアクセスを許可...」からいつでも選び直せます。  
When no access has been granted yet, launch asks you to choose a folder for the filer. You can choose a folder at any time from ファイル > フォルダへのアクセスを許可... in the menu bar.

コマンドラインの引数（`--args`）で渡したファイルは、App Sandbox により開けない場合があります。ファイルを指定して開くときは `open -a` を使ってください。  
A file passed through `--args` may be blocked by the App Sandbox. Use `open -a` to open a specific file.

---

## Project Layout / ディレクトリ構成

| Path | 内容 |
| :--- | :--- |
| `macos/Sources/LZEditorCore/` | テキストバッファ、ファイラー、Markdown 解析、パス検証 / Core logic |
| `macos/Sources/LZEditorApp/` | AppKit の画面と操作 / AppKit UI and input handling |
| `macos/Resources/` | `Info.plist` とエンタイトルメント / Bundle metadata and entitlements |
| `macos/Tests/` | 単体テスト / Unit tests |
| `macos/scripts/build-app.sh` | `.app` バンドルの作成 / App bundle build script |

---

## Status / 対応状況

- [x] エディタ、ダイヤモンドカーソル、複数バッファ / Editor, diamond cursor, multiple buffers
- [x] 2画面ファイラー / 2-pane filer
- [x] Markdown ビュー、フォントサイズ変更 / Markdown view and font scaling
- [x] App Sandbox、Finder からのファイルオープン / App Sandbox and opening files from Finder
- [x] 範囲選択、macOS 標準ショートカット / Range selection and standard macOS shortcuts
- [x] 検索と置換 / Search and replace
- [x] 右端での折り返し / Word wrap
- [x] 矩形選択 / Rectangular selection
- [x] タブ、バッファ一覧、`^Q` での終了とバッファを閉じる操作 / Tabs, buffer list, and `^Q` close and quit
- [x] Shift_JIS（CP932）対応 / Shift_JIS (CP932) support
- [x] 印刷 / Printing
- [x] キーボードマクロ / Keyboard macros
- [ ] EUC-JP 対応 / EUC-JP support
- [x] 設定の保存 / Saved settings

---

## Upstream & Acknowledgements / 元リポジトリと謝辞

LZ Editor for Mac is based on **LZ Editor**, created and published by **Touryu Tamane**.

LZ Editor for Mac は、**Touryu Tamane** 氏が作成・公開した **LZ Editor** を元にしています。

- Original repository / 元リポジトリ: <https://github.com/TouryuTamane/lz-editor>
- Author / 作者: [Touryu Tamane](https://github.com/TouryuTamane)
- License / ライセンス: [MIT License](LICENSE) © 2026 Touryu Tamane
- Base commit / ベースにしたコミット: [`adab5d2`](https://github.com/TouryuTamane/lz-editor/commit/adab5d2b9cf97fb468be8c7661bcca8fd0c246c4)
- Referenced upstream features / 参考にした上流機能: v0.3.0–v0.8.0 (range selection, search and replace, settings, word wrap, rectangular selection, buffer switching, Shift_JIS, printing, keyboard macros) / 範囲選択、検索・置換、設定、折り返し、矩形選択、バッファ操作、Shift_JIS、印刷、キーボードマクロ

Thank you, Touryu Tamane, for releasing LZ Editor as open source. The diamond cursor, the 2-pane filer, and the PC-98 aesthetic come from the original project and have been reimplemented here in Swift for macOS.  
Touryu Tamane 氏が LZ Editor をオープンソースとして公開してくださったことに感謝します。ダイヤモンドカーソル、2画面ファイラー、PC-98 風のデザインはオリジナルの成果であり、このプロジェクトではそれらを macOS 向けに Swift で再実装しています。

---

## License

[MIT License](LICENSE) © 2026 Touryu Tamane

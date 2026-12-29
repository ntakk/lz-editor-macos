# LZ Editor for Mac

**[English](README.md) | [日本語](README.ja.md)**

**Swift と AppKit で作成した、往年の VZ Editor 風 macOS ネイティブ テキストエディタ＆2画面ファイラー。**

> LZ Editor for Mac は、Touryu Tamane 氏によるオリジナルの [LZ Editor](https://github.com/TouryuTamane/lz-editor) から派生した非公式版です。オリジナルの VZ Editor とは関係のないプロジェクトで、VZ との互換性は一部にとどまります。

---

## スクリーンショット

### エディタ画面

![LZ Editor for Mac - エディタ画面](docs/screenshots/editor.png)

---

## 開発の動機

[LZ Editor](https://github.com/TouryuTamane/lz-editor) は、往年の VZ Editor の操作感を Linux デスクトップ上で再現するエディタです。**LZ Editor for Mac** はこれを「**macOS ネイティブアプリ（Swift + AppKit）**」として再実装し、ダイヤモンドカーソル、`ESC` で瞬時に切り替わる 2 画面ファイラー、複数バッファ切替、PC-98 風の紺色の画面を Mac でも使えるようにしました。

- `Control` キーに VZ 互換の操作を残し、`Command` キーには macOS 標準のショートカットを割り当てています
- 日本語入力は macOS 標準の入力ソースを、ファイルを開く・保存・印刷は macOS 標準のパネルを使います
- 通常の `.app` バンドルとして配布でき、App Sandbox の中で動作します

---

## 主な特徴

- **macOS ネイティブアプリ**  
  Swift と AppKit で構築し、`LZ Editor.app` として動作します。Finder の「**このアプリケーションで開く**」やアプリのアイコンへのドロップでファイルを開けます。
- **往年の PC-98・VZ 風デザイン**  
  深い紺色（`#081838`）の背景に視認性の高い白・シアンの等幅フォント、行番号、改行（`↵`）・`[EOF]` マーカー、上部ステータスバー、キーボード・マウス両対応の 2 ブロック `F1`〜`F10` ファンクションキーガイドバーを備えています。
- **日本語表示＆インライン変換**  
  Menlo とシステム標準のヒラギノフォントで日本語を表示します。入力ソースの変換中の文字をカーソル位置にインライン表示し、変換候補ウィンドウもカーソル付近に表示されます。
- **Shift_JIS（CP932）＆UTF-8**  
  UTF-8 として読めないファイルは Shift_JIS（CP932）として開き、元の文字コードと改行コードのまま保存します。PC-98 の罫線コードや MS-DOS の EOF マーカーも保持します。Shift_JIS で表せない文字がある場合は、UTF-8 で保存するか `?` に置き換えて保存するかを選べます。
- **VZ 互換キーバインド**  
  ダイヤモンドカーソル（`Control+E/S/D/X`）、単語移動（`Control+A/F`）、2ストロークコマンド（`Control+Q` → `S`/`D`、`Control+K` → `D`/`Q`/`V`）、行削除（`Control+Y`）、1文字削除（`Control+G`）に対応しています。
- **`ESC` 一発切替の2画面ファイラー**  
  `ESC` キーひとつでエディタと左右独立フォルダの 2 画面ファイラーを切り替え。複数ファイルマーク（`Space`）、ソート、コピー・移動・削除・リネーム・新規ファイル／フォルダ作成に対応しています。
- **リアルタイム・フォントサイズ変更**  
  `Control++` / `Control+-` / `Control+0`、同じキーと `Command` の組み合わせ、またはステータスバーの `[-] 16pt [+]` クリックで、エディタ・ファイラー双方の文字サイズを拡大・縮小・リセットできます。
- **Markdown 編集・ビュー切替**  
  `Control+P`、`Control+K` → `V`、`Option+P`、または Markdown ファイルのステータスバーにある `[EDIT]`/`[VIEW]` クリックで、編集と Markdown プレビュー（見出し・強調・コードブロック・リスト・チェックボックス・引用・罫線・リンク・テーブル）を切り替えられます。
- **メニューバー・Undo/Redo・クリップボード・動的タイトル表示**  
  macOS のメニューバーに加えて、ウィンドウ内に紺色のメニューバー（`ファイル` / `編集` / `ツール` / `About`）を備えています。Undo/Redo と切り取り・コピー・貼り付けに対応し、選択範囲がないときのコピー・切り取りは現在行が対象です。ウィンドウタイトルにはファイル名・未保存マーク（`*`）・ファイラーの現在フォルダを表示します。
- **検索・置換＆ハイライト表示 (v0.3.0)**  
  `Control+Q` → `F` または `Command+F` で画面下部に検索バーを表示。インクリメンタルサーチ、大文字・小文字区別（`Aa`）、一致箇所のハイライト、`現在位置 / 総マッチ数` の表示に対応します。検索バーを閉じた後も `Control+L` または `Command+G` で連続検索が可能。`Control+Q` → `A` または `Option+Command+F` で置換欄を開き、複数行を選択した状態で置換を開くと **`選択範囲内`** が自動で有効になります。全置換は Undo 1回で元に戻せます。
- **設定の保存＆`80×24` グリッド自動サイズ計算 (v0.3.0)**  
  `Command+,` で開く設定画面から基準フォントサイズ、起動時の桁数・行数（デフォルト `80×24`）、右端折り返し、行番号・改行記号・空白記号の表示を設定できます。指定したグリッドが収まる初期ウィンドウサイズを計算し、設定は次回の起動時にも引き継がれます。
- **改行記号・全角スペース可視化＆右端折り返し表示 (v0.3.0)**  
  改行記号（`↵`）と空白記号（全角スペース `□` / タブ `›`）を表示できます。右端折り返しは設定画面または `ツール` メニューから切り替えられ、上下のカーソル移動は折り返し後の表示行に沿って動きます。
- **範囲選択＆矩形選択 (v0.3.0)**  
  `Shift` + 矢印キー、`Home`/`End`、`PageUp`/`PageDown`、マウスドラッグ、`Shift` + クリックで範囲選択ができます。`Option` + ドラッグまたは `Option+Shift+↑`/`↓` で表示カラム基準の矩形選択を開始します。選択範囲のコピー・切り取り・削除・上書き入力に対応しています。
- **未保存変更の確認**  
  未保存の変更がある状態で終了すると、保存・保存せずに終了・キャンセルを選べます。変更済みのバッファを閉じるときにも確認を表示し、最後のバッファを閉じると新規の空バッファになります。
- **`^Q` プレフィックス2ストローク終了・バッファ閉じコマンド (v0.3.0)**  
  `Control+Q` で `^Q-` 待機状態（ステータスバーに表示、`ESC` でキャンセル）に入り、`^Q` → `Q` または `X` で終了、`^Q` → `C` で現在のバッファを閉じます。
- **ソースコード＆Markdown 印刷 (v0.3.0)**  
  `Command+P` または `Control+Q` → `P` で「ソースコード（行番号あり／なし）」または白背景の「Markdown 整形」を選び、macOS 標準の印刷ダイアログから印刷できます。
- **マルチバッファ・タブバー＆高速バッファ切替 (v0.3.0)**  
  2 件以上のバッファを開くとタブバーを表示します。未保存バッファは太字＋`*` で示し、アクティブタブの `×` ボタンで閉じられます。カーソル位置とスクロール位置はバッファごとに保持されます。`Control+W` で順次切替、`Control+Tab` で直前のバッファとの往復、`Control+B` または `一覧 ⌃B` で文字コードと行数付きのバッファ一覧を表示します。
- **キーボードマクロ記録・再生・履歴 (v0.3.0)**  
  - **記録（`Option+Command+R`）**: 記録中は赤色の **`● REC`** バッジを表示し、文字入力（IME の確定文字列を含む）、削除、カーソル移動、範囲選択、クリップボード操作を記録します。記録中は Undo/Redo を無効にし、操作 0 件で終了した場合は直前のマクロを保持します。
  - **再生＆履歴（`Option+Command+P` / `Option+Command+M`）**: 直前のマクロを再生するほか、直近 10 件の履歴から選んで再生できます。再生した内容は Undo 1回で元に戻せます。履歴はアプリを終了するまで保持されます。
- **VZ 互換マクロ (v0.4.0)**  
  ご自身で用意した `.DEF` ファイルを `Option+Command+O` で読み込み、一覧（`Option+Command+V`）か DEF に定義されたキー（`^X`、`^Q X`、`^K X`、`@X` は `Option+X`、`F1`〜`F10`）で実行できます。16 ビット演算、制御構文、サブルーチン、待機、キー入力、編集コマンド、ポップアップメニュー、メッセージ表示に対応しています。実行中のマクロは `Command+.` で中断でき、保存していない変更は Undo 1回で元に戻せます。`VZ.DEF` など VZ 本家の定義ファイルは同梱していません。
  読み込んだ DEF はブックマークで記憶し、次回の起動時にも読み込みます。解除は **ツール > VZ DEF を解除** です。`* F` で Fn キーバーの表示（Shift 併用の段にも対応）、`* C` でコマンド名と `F1`〜`F10`、`^Q`・`^K`・`[ESC]` プレフィックスへの割り当て、`* O` でタブ幅（`Ta`）、行番号（`Dl`）、改行記号（`Dc`）、空白記号（`Dt`）、EOF 表示（`De`）、オートインデント（`Ei`）、読み取り専用（`RO`）を設定します。マクロでは `&g` の文字列入力と `&a` の確認、行ジャンプ（`#J`）、追記（`#A`）、ファイル名の変更（`#82`）も使えます。`Option+Command+E` で直前のキーボードマクロを `VZ.DEF` 形式でコピーします。

  > **注意**: VZ マクロはファイルを上書きして保存できます。信頼できる `.DEF` ファイルだけを使ってください。ディスクに保存された内容は Undo では元に戻りません。

- **行ジャンプ・追記・ファイル名の変更 (v0.4.0)**  
  `Command+L` または `Control+Q J` で指定行へ移動します。ファイルメニューから別ファイルへの追記とファイル名の変更ができ、ツールメニューで読み取り専用とオートインデントを切り替えられます。
- **App Sandbox 対応**  
  App Sandbox と Hardened Runtime を有効にし、ユーザーが選んだファイルとフォルダにだけアクセスします。詳しくは[セキュリティ](#セキュリティ)を参照してください。

---

## キーバインド・マウス操作

`Control` は VZ 互換の操作、`Command` は macOS 標準のショートカットです。`Control+Q` または `Control+K` の後の 2 打目は `Control` を押したままでも入力でき、`ESC` で待機を取り消せます。

> **補足（ファンクションキー）**: Mac のキーボードでは `F1`〜`F10` を押すときに `fn`（地球儀）キーとの同時押しが必要な場合があります。「**システム設定**」>「**キーボード**」>「**キーボードショートカット**」>「**ファンクションキー**」で変更できます。

### エディタ画面

| キー・マウス | 機能 |
| :--- | :--- |
| `Control+E` / `S` / `D` / `X` | ダイヤモンドカーソル移動（Markdown ビュー時は上下スクロール） |
| `Shift` + `↑`/`↓`/`←`/`→` / `Home` / `End` / `PageUp` / `PageDown` | 範囲選択の拡張・縮小 |
| 左ドラッグ / `Shift` + クリック | マウスドラッグでの範囲選択 / 選択範囲の拡張 |
| `Option` + 左ドラッグ / `Option+Shift` + `↑`/`↓` | 矩形選択（開始後は `Option+Shift` + 矢印キーで調整） |
| `Option+←` / `→`（`+Shift`） | 単語単位の移動（単語単位の範囲選択） |
| `Control+A` / `Control+F` / `F7` / `F8` | 単語単位の左・右移動 |
| `Control+Q` → `S` / `D`（`F4` / `F5` / `Home` / `End`） | 行頭・行末移動 |
| `Control+Q` → `R` | ファイル先頭移動 |
| `Control+Q` → `Control+C` | ファイル末尾移動 |
| `Control+R` / `PageUp` / `PageDown` | ページ上下移動 |
| `Control+Q` → `F` | 検索バー表示（`Return`: 次 / `Shift+Return`: 前 / `ESC`: 閉じる） |
| `Control+Q` → `A` | 置換バー表示（`Tab`: 入力欄切替 / 置換欄で `Return`: 1件置換 / `Command+Return`・`Control+Return`: 全置換） |
| `Control+L`（`Control+Shift+L`） | 連続検索（次を検索 / 前を検索） |
| `Control+Y` / `F6` | 現在行の削除 |
| `Control+G` / `fn+Delete` | カーソル位置の1文字削除（選択中は選択範囲を削除） |
| `Delete` / `Control+H` | 前1文字削除（選択中は選択範囲を削除） |
| `Return` / `Control+M` | 改行 |
| `Control+C` / `Control+V` | コピー / 貼り付け |
| `Control+W`（`Control+Shift+W`） | 次（前）のバッファへ切替 |
| `Control+Tab` | 直前に使っていたバッファと現在のバッファを往復切替 |
| `Control+B` | バッファ一覧表示（`↑`/`↓`＋`Return` または `1`〜`9` でジャンプ） |
| `Control+P` / `Control+K` → `V` / `Option+P` | Markdown 編集 / ビュー（プレビュー）切替 |
| `Control++` / `Control+-` / `Control+0` | フォントサイズ拡大・縮小・リセット |
| `Control+K` → `D` / `F10` | 上書き保存（無題のバッファでは名前を付けて保存） |
| `Control+Q` → `P` | 印刷方法の選択 |
| `Control+Q` → `C` | 現在のバッファを閉じる |
| `Control+Q` → `Q` / `X` | アプリケーション終了（未保存時は確認） |
| `ESC` / `Control+K` → `Q` / `F9` | 2画面ファイラーへ切替（`ESC` は検索バーを閉じる操作や待機中の取消を優先） |
| `F1` | キーバインドヘルプ表示（`ESC` で閉じる） |
| `F2` / `F3` | 新規バッファ / ファイルを開く |

### macOS 標準ショートカット

| キー | 機能 |
| :--- | :--- |
| `Command+N` / `O` | 新規バッファ / ファイルを開く |
| `Command+S` / `Shift+Command+S` | 上書き保存 / 名前を付けて保存 |
| `Command+W` | 現在のバッファを閉じる |
| `Command+P` | 印刷方法の選択 |
| `Command+Q` | アプリケーション終了 |
| `Command+A` | すべて選択 |
| `Command+C` / `X` / `V` | コピー / 切り取り / 貼り付け（未選択時のコピー・切り取りは現在行が対象） |
| `Command+Z` / `Shift+Command+Z` | 元に戻す / やり直す |
| `Command+F` / `Option+Command+F` | 検索バー / 置換バー表示 |
| `Command+G` / `Shift+Command+G` | 次 / 前を検索 |
| `Command+←` / `→`（`+Shift`） | 行頭 / 行末（範囲選択） |
| `Command+↑` / `↓`（`+Shift`） | ファイル先頭 / 末尾（範囲選択） |
| `Option+Command+R` | キーボードマクロの記録開始 / 終了 |
| `Option+Command+P` | 直前に記録したキーボードマクロを再生 |
| `Option+Command+M` | キーボードマクロ履歴一覧（`↑`/`↓`＋`Return` または `1`〜`9` で再生） |
| `Option+Command+O` | VZ の `.DEF` ファイルを読み込む |
| `Option+Command+V` | VZ マクロ一覧（実行中は中断） |
| `Command+.` | 実行中の VZ マクロを中断 |
| `Option+Command+E` | 直前のキーボードマクロを `VZ.DEF` 形式でコピー |
| `Command+L` / `Control+Q J` | 指定行へジャンプ |
| `Command++` / `Command+- / `Command+0` | フォントサイズ拡大・縮小・リセット |
| `Command+,` | 設定画面を開く |

### 2画面ファイラー画面

| キー・マウス | 機能 |
| :--- | :--- |
| `Control+E` / `Control+X`（`↑` / `↓`） | ファイルカーソル移動 |
| `PageUp`（`Control+R`）/ `PageDown` / `Home` / `End` | ページ上下・先頭・末尾移動 |
| `Tab` | 左右ペイン切替 |
| `Control+S` / `Control+D`（`←` / `→`） | 左窓 / 右窓へ切替 |
| クリック | ペインと項目の選択 |
| `Return` / `Control+M` / ダブルクリック | フォルダ移動 / ファイルをバッファで開く |
| `Delete` / `Control+H` | 親フォルダへ移動（`..`） |
| `Space` | ファイルマークを切り替えて下へ移動 |
| `Control++` / `Control+-` / `Control+0` | フォントサイズ拡大・縮小・リセット |
| `F1` | ファイラーのヘルプ表示 |
| `F2` / `F3` / `F7` | リネーム / 新規ファイル作成 / フォルダ作成 |
| `F4` / `F5` / `F6` | 反対側窓へコピー / 移動 / 削除 |
| `F8` | ソート順切替（名前・更新・サイズ・拡張子） |
| `ESC` / `F9` | エディタ画面へ戻る |
| `Command+P` / `Control+Q` → `P` | 編集中のバッファを印刷 |
| `Control+Q` → `C` | 現在のバッファを閉じる |
| `Control+Q` → `Q` / `X` / `F10` | アプリケーション終了（未保存時は確認） |

---

## 使い方

### ファイルの開き方

| 方法 | 機能 |
| :--- | :--- |
| Finder の「**このアプリケーションで開く**」 > `LZ Editor` | ファイルをエディタで開く |
| `LZ Editor` のアイコンへファイルをドロップ | 1 つまたは複数のファイルを開く |
| `open -a "/Applications/LZ Editor.app" FILE...` | ターミナルからファイルを開く（起動中のアプリへも渡されます） |

```bash
open -a "/Applications/LZ Editor.app" ~/Documents/memo.txt
```

> **補足**: `open --args` で渡したファイルは App Sandbox により開けない場合があります。上記のように `open -a` を使ってください。

### ファイラーのフォルダアクセス

App Sandbox のため、ファイラーが読み込めるフォルダには制限があります。アクセスが許可されていない状態でファイルを指定せずに起動すると、フォルダの選択を求められます。macOS のメニューバーの「**ファイル**」>「**フォルダへのアクセスを許可...**」からいつでも選択・変更でき、選んだフォルダは次回以降も使えます。

---

## インストール方法

Apple シリコン搭載 Mac 向けの `arm64` ビルドを [GitHub Releases](https://github.com/ntakk/lz-editor-macos/releases) からダウンロードできます。

1. `LZ-Editor-<version>-macos-arm64.zip` と対応する `.sha256` ファイルをダウンロードします。
2. ダウンロードしたファイルを検証します。

   ```bash
   cd ~/Downloads
   shasum -a 256 -c LZ-Editor-<version>-macos-arm64.zip.sha256
   ```

3. zip をダブルクリックして `LZ Editor.app` を展開し、「**アプリケーション**」フォルダへドラッグします。

### Gatekeeper に関する注意（ad-hoc 署名のビルド）

> **注意**: このアプリは ad-hoc 署名で、Apple の公証を受けていません。そのため初回起動時に macOS の Gatekeeper によってブロックされます。[このリポジトリの公式リリース](https://github.com/ntakk/lz-editor-macos/releases)から入手したビルドだけを開いてください。

- **macOS 15（Sequoia）以降**: 一度アプリを開こうとして警告を閉じます。続いて「**システム設定**」>「**プライバシーとセキュリティ**」を開き、LZ Editor に関する表示の「**このまま開く**」をクリックして、確認画面でも「**このまま開く**」を選びます。
- **macOS 13（Ventura）・14（Sonoma）**: Finder で `LZ Editor.app` を `Control` キーを押しながらクリックして「**開く**」を選び、表示されたダイアログで「**開く**」をクリックします。

ターミナルで隔離属性を削除することもできます。

```bash
xattr -dr com.apple.quarantine "/Applications/LZ Editor.app"
```

---

## 動作環境とビルド

### 前提環境

- macOS 13（Ventura）以降
- Apple シリコン搭載 Mac（配布している `arm64` 版を使う場合）
- Swift 5.9 以降を含む Xcode または Xcode Command Line Tools ※ソースからビルドする場合のみ必要

### ソースからビルド

```bash
git clone https://github.com/ntakk/lz-editor-macos.git
cd lz-editor-macos/macos

# テスト実行
swift test

# LZ Editor.app を作成
./scripts/build-app.sh

# 起動
open -a "../target/macos-native-app/LZ Editor.app"
open -a "../target/macos-native-app/LZ Editor.app" ../examples/welcome_ja.txt

# インストール
ditto "../target/macos-native-app/LZ Editor.app" "/Applications/LZ Editor.app"
```

`build-app.sh` はお使いの Mac のアーキテクチャ向けにリリースビルドし、App Sandbox と Hardened Runtime を有効にした ad-hoc 署名を付けます。`target/macos-native-app/LZ Editor.app` は Finder で「**アプリケーション**」フォルダへコピーすることもできます。自分でビルドしたアプリを Gatekeeper の警告なしで配布するには、Developer ID による署名と公証が必要です。

### ディレクトリ構成

| パス | 内容 |
| :--- | :--- |
| `macos/Sources/LZEditorCore/` | テキストバッファ、範囲選択、検索、文字コード、ファイラー、Markdown 解析、マクロ、パス検証 |
| `macos/Sources/LZEditorCore/Macro/` | VZ 互換マクロ言語: DEF の文字コード判定、字句解析、構文解析、`* C`/`* F`/`* O` セクション、インタプリタ、エディタ連携、キーボードマクロの出力 |
| `macos/Sources/LZEditorApp/` | AppKit の画面、入力処理、設定画面、印刷 |
| `macos/Resources/` | `Info.plist` とエンタイトルメント |
| `macos/Tests/` | 単体テスト |
| `macos/scripts/build-app.sh` | アプリバンドルの作成スクリプト |
| `.github/workflows/release.yml` | リリース用ワークフロー |

### セキュリティ

- App Sandbox と Hardened Runtime を有効にしています。ファイルやフォルダへのアクセスは、「開く」「保存」パネル、Finder からのファイルオープン、保存されたセキュリティスコープ付きブックマークを通じて行います。
- リネームと新規作成では単一のファイル名・フォルダ名だけを受け付け、`..`、`/`、制御文字を拒否します。
- 32 MiB を超えるファイルは開きません。
- Markdown と About のリンクは `http` と `https` の URL だけを開きます。
- アプリからシェルを起動しません。VZ マクロからもシェルや DOS コマンドは実行できません。
- VZ マクロは開いているファイルを上書き保存でき、ディスクに保存された内容は Undo では元に戻りません。信頼できる `.DEF` ファイルだけを使ってください。他のファイルを開く・追記するときは選択パネルを使います。ファイル名の変更は利用者が新しい名前を入力します。入力がないまま 2,000,000 ステップを実行したマクロは停止します。

### リリースの公開

`v<バージョン>` タグを push すると `.github/workflows/release.yml` が実行され、アプリのテストとビルドを行い、zip と SHA-256 を GitHub リリースに添付します。タグは `macos/Resources/Info.plist` の `CFBundleShortVersionString` と一致させてください。同じタグのリリースがすでにある場合は、そのリリースを残したまま、未添付の zip だけを追加します。

---

## ロードマップ / 今後の予定

### 実装済み（〜 v0.4.0）

- [x] **v0.2.0**: ダイヤモンドカーソルと VZ 互換キーバインドを備えた macOS ネイティブエディタ、`ESC` 2 画面ファイラー、複数バッファ、Markdown ビュー、フォントサイズ変更、App Sandbox、Finder からのファイルオープン
- [x] **v0.3.0**: 範囲選択＆macOS 標準ショートカット、検索・置換、設定の保存＆空白記号表示、右端折り返し、矩形選択、バッファタブ＆バッファ一覧、`^Q` でのバッファ閉じ＆終了、Shift_JIS（CP932）、印刷、キーボードマクロ
- [x] **v0.4.0**: VZ 互換の `.DEF` マクロ（UTF-8 / Shift_JIS、編集コマンド・ポップアップメニュー・`&g`/`&a`）、DEF のコマンド・Fn キー・オプションの連携、DEF の自動読み込み、行ジャンプ、追記、ファイル名の変更、`VZ.DEF` 形式の出力

### 今後の予定

- [ ] **EUC-JP 対応** — EUC-JP でエンコードされたテキストファイルの読み込みと保存

---

## 元リポジトリと謝辞

LZ Editor for Mac は、**Touryu Tamane** 氏が作成・公開した **LZ Editor** を元にしています。

- 元リポジトリ: <https://github.com/TouryuTamane/lz-editor>
- 作者: [Touryu Tamane](https://github.com/TouryuTamane)
- ライセンス: [MIT License](LICENSE) © 2026 Touryu Tamane
- ベースにしたコミット: [`adab5d2`](https://github.com/TouryuTamane/lz-editor/commit/adab5d2b9cf97fb468be8c7661bcca8fd0c246c4)
- 参考にした上流機能: v0.3.0〜v0.8.0（範囲選択、検索・置換、設定、折り返し、矩形選択、バッファ操作、Shift_JIS、印刷、キーボードマクロ、VZ 互換マクロ）

Touryu Tamane 氏が LZ Editor をオープンソースとして公開してくださったことに感謝します。ダイヤモンドカーソル、2 画面ファイラー、PC-98 風のデザインはオリジナルの成果であり、このプロジェクトではそれらを macOS 向けに Swift で再実装しています。

---

## ライセンス

[MIT License](LICENSE) © 2026 Touryu Tamane

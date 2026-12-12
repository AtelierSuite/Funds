[English](README.md) | [简体中文](README.zh-Hans.md) | [繁體中文](README.zh-Hant.md) | **日本語** | [한국어](README.ko.md)

# Funds

iOS 26.0+ 向けのビジュアル月間予算・家計簿アプリです。端末内 OCR + マルチプロバイダ AI レシート読み取り、ネイティブ Apple Numbers (`.numbers`) と CSV の読み書きおよび定期自動書き出しに対応し、SideStore や無料 Apple ID でのサイドローディングに最適化されています。

> [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) をフォークし、月間カテゴリ予算への刷新、マルチプロバイダ AI レシート読み取り、ネイティブ `.numbers` 対応、ローカルフォルダ自動バックアップを追加したプロジェクトです。

## スクリーンショット

<table>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/today.png" width="230" alt="本日" /><br />
      <sub><b>本日 (Today)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/month.png" width="230" alt="月間" /><br />
      <sub><b>月間 (Month)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/category-detail.png" width="230" alt="カテゴリ詳細" /><br />
      <sub><b>カテゴリ詳細 (Category Detail)</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/year.png" width="230" alt="年間" /><br />
      <sub><b>年間 (Year)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/more.png" width="230" alt="その他と設定" /><br />
      <sub><b>その他と設定 (More &amp; Settings)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/onboarding-ai.png" width="230" alt="AIレシート読み取り設定" /><br />
      <sub><b>AI読み取り設定 (AI Setup)</b></sub>
    </td>
  </tr>
</table>

## 主な機能

### 1. 月間カテゴリ予算とビジュアルビュー
- **本日（Today）**：本日の合計支出・件数と今月の残り予算ミニリングをまとめたサマリーカード、親指で押しやすい **レシート読取** / **支出を記録** アクションタイル、8つの初期月間予算カテゴリ（**住居費**、**交通費**、**食費**、**日用品**、**交際費**、**運動・学習**、**医療・健康**、**その他**）のリアルタイム進捗カードを搭載。本日の記録がない場合は最近の支出を表示し、スワイプ削除後には取り消しバナーが表示されます。
- **月間（Month）**：予算超過時もカテゴリの配色を維持する月間予算リングと繰り越し表示、日別の支出ドット付きインタラクティブカレンダー（日付タップで当日の明細を確認・編集可能）、タッチでなぞって確認できる日別支出棒グラフ（日割り予算ライン付き）、カテゴリ別ドーナツチャートと予算進捗一覧を備えています。各カテゴリをタップすると **カテゴリ詳細（Category Detail）** に進み、全取引履歴を確認できます。
- **年間（Year）**：年初来（YTD）の予算残高、12か月の予算 vs 実績インタラクティブ棒グラフ、年間カテゴリ別内訳とドリルダウン、月間繰り越し設定（**そのままにする** / **翌月に繰り越す**、12月から翌年1月への年またぎ対応）を提供します。

### 2. マルチプロバイダ AI レシート読み取り
- **端末内 OCR + 柔軟な AI プロバイダ**：Apple `Vision` フレームワークで端末内 OCR を実行し、**DeepSeek**、**OpenAI**（および OpenAI 互換エンドポイント）、**Anthropic**（および Anthropic 互換エンドポイント）から金額・カテゴリ・日時・メモを構造化抽出します。Base URL とモデル名は自由に変更可能です。
- **プロバイダ別の iOS Keychain 保管**：各プロバイダの API キーは iOS Keychain に安全に保存され、設定ファイルやログには残りません。オンボーディング中にガイド付きで設定でき（スキップ可能）、キー未設定で **レシート読取** をタップした場合も自動で設定画面が開きます。
- **3つの起動方法**：
  1. **アプリ内タイル**：**本日** タブの **レシート読取** から写真を選択し、抽出結果を確認・編集して保存します。
  2. **共有シート**：写真アプリや決済スクリーンショットの共有メニューから **Funds** を選ぶと、入力済みの確認シートが開きます。
  3. **Apple ショートカット**：内蔵の `スクリーンショットを記録`（`Log Screenshot`）App Intent により、共有シート、背面タップ、アクションボタンからワンタップで記録できます（デフォルト自動保存、保存前確認のオン/オフ切替可）。

### 3. Apple Numbers (`.numbers`) & CSV の読み書きと自動書き出し
- **Pure Swift 製 Apple Numbers ネイティブ対応**：外部変換ツールなしで、`Transactions` と `Budget` の2シートを含む `.numbers` ブックを端末上で直接読み込み・書き出しできます（数千行のデータに対応するマルチタイル構造をサポート）。
- **CSV 読み込み・書き出し**：複数の CSV や `.numbers` ファイルを一括選択して取り込み（重複取引を自動スキップ）、UTF-8 の支出・月別予算 CSV を共有シートから書き出せます。
- **定期自動書き出し**：**その他 > 読み込みと書き出し > 定期自動書き出し** で iCloud Drive またはローカルフォルダを許可し、**毎週** または **毎月** のスケジュール（または **今すぐ書き出す**）で CSV と `.numbers` バックアップを直接保存します。

### 4. 外観モード・言語切替と SideStore 対応
- **アプリ内での外観・言語の即時切替**：**その他** タブから **外観モード**（システムに合わせる / ライト / ダーク、洗練されたダークモードカード配色）と **言語**（システムデフォルト / English / 简体中文 / 繁體中文 / 日本語 / 한국어）を即座に切り替えられます。
- **SideStore / 無料 Apple ID 向け最適化**：`sidestore` ブランチは純粋なローカル SwiftData 構成（`.appex` 拡張なし）で **App ID を 1 つだけ** 使用するため、無料 Apple ID の上限（3つ）に余裕をもって収まります。

## 使い方

### 1. SideStore 用 IPA のビルドとインストール
macOS および Xcode 27.3+（iOS 26.0+ ターゲット）が必要です。

```bash
./scripts/build_sidestore_ipa.sh
```

`build/sidestore/Funds-SideStore.ipa` に未署名の IPA が生成されます。AirDrop または iCloud Drive で iPhone に送り、SideStore で署名・インストールしてください。

### 2. カテゴリの設定と既存データの読み込み
1. 初回オンボーディングを完了するか、**その他 > 月間カテゴリと予算** でカテゴリ名・アイコン・月間予算を調整します。
2. 履歴データを取り込むには **その他 > 読み込みと書き出し > CSV・Numbers を読み込む...** を開き、`.numbers` または CSV ファイルを複数選択します。
   - 予算 CSV ヘッダー例：`Category,Budget,Currency`（または `分类,预算,备注`）
   - 支出 CSV ヘッダー例：`Date,Time,Category,Amount,Currency,Note`（または `日期,类型,金额,分类,备注`）

### 3. AI レシート読み取りとショートカットの設定
1. **その他 > AIレシート読み取り**（またはオンボーディング画面）で **DeepSeek**、**OpenAI**、**Anthropic** または互換エンドポイントを選び、必要に応じて Base URL / モデルを設定して API キーを Keychain に保存します。
2. **本日** タブの **レシート読取** をタップして画像でテストします。
3. おすすめのショートカット設定：
   - **共有シートから記録**：「共有シートに表示」をオン（対象：画像のみ） -> **Funds** の **スクリーンショットを記録** アクションを追加し、入力に「ショートカットの入力」を指定します。
   - **ワンタップでスクショ記録**：「スクリーンショットを撮る」 -> **Funds** の **スクリーンショットを記録**（入力：スクリーンショット）を追加し、「設定 > アクセシビリティ > タッチ > 背面タップ」または「アクションボタン」に割り当てます。

### 4. 定期自動書き出しの設定
1. **その他 > 読み込みと書き出し > 定期自動書き出し** を開きます。
2. **フォルダを選択...** から iCloud Drive または「この iPhone 内」の任意のフォルダを指定します。
3. **自動書き出しを有効にする** をオンにし、**毎週** または **毎月** を選びます（**今すぐ書き出す** も随時実行可能）。対象フォルダに `Funds-Spending-YYYY-MM-DD.csv`、`Funds-Budgets-YYYY-MM-DD.csv`、`Funds-Backup-YYYY-MM-DD.numbers` が書き出されます。

## 謝辞

本プロジェクトは [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) をベースに開発しています。洗練された設計とオープンソース公開に心より感謝いたします。

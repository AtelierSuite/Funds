[English](README.md) | [简体中文](README.zh-Hans.md) | **繁體中文** | [日本語](README.ja.md) | [한국어](README.ko.md)

# Funds

一款專為 iOS 26.0+ 打造的視覺化個人月度預算與記帳 App，支援裝置端 OCR + 多平台 AI 截圖記帳、原生 Apple Numbers (`.numbers`) 與 CSV 匯入匯出、定時自動備份，並針對 SideStore / 免費 Apple ID 自簽部署最佳化。

> 本專案 Fork 自 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds)，在原專案的 SwiftUI / SwiftData / Swift Charts 架構基礎上進行了純月度預算重構、多平台 AI 截圖記帳、原生 `.numbers` 支援與本機資料夾自動備份改造。

## 介面預覽

<table>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/today.png" width="230" alt="今天" /><br />
      <sub><b>今天 (Today)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/month.png" width="230" alt="月度" /><br />
      <sub><b>月度 (Month)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/category-detail.png" width="230" alt="分類詳情" /><br />
      <sub><b>分類詳情 (Category Detail)</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/year.png" width="230" alt="年度" /><br />
      <sub><b>年度 (Year)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/more.png" width="230" alt="更多與設定" /><br />
      <sub><b>更多與設定 (More &amp; Settings)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/onboarding-ai.png" width="230" alt="AI 截圖記帳設定" /><br />
      <sub><b>AI 截圖記帳引導 (AI Setup)</b></sub>
    </td>
  </tr>
</table>

## 核心功能

### 1. 月度分類預算與多維視覺化檢視
- **今天（Today）**：頂部摘要卡片顯示今日支出、筆數與本月剩餘預算迷你圓環；單手易觸及的 **截圖記帳** 與 **記一筆** 操作磁貼；內建 8 個預設月度預算分類（**住房相關**、**交通出行**、**餐飲美食**、**日常用品**、**關係社交**、**運動學習**、**醫療健康**、**其他**）的即時進度卡片；當今日尚無消費時自動顯示近期消費紀錄；左滑刪除後提供復原刪除橫幅。
- **月度（Month）**：月度預算環（即使超支仍保留各分類顏色佔比）與結餘結轉提示；可點選任意日期的月曆與每日消費圓點（點選日期即可檢視或編輯當日明細）；支援觸控滑動檢視的每日支出長條圖（含日均預算參考線）；以及本月分類圓環圖與分類預算進度列，點選任一分類即可深入 **分類詳情（Category Detail）** 檢視完整交易紀錄。
- **年度（Year）**：年度至今（YTD）預算結餘、可互動的 12 個月預算 vs 支出長條圖、年度分類明細與下鑽檢視，以及全域月度結餘結轉選項（**維持不變** 或 **結轉至下個月**，支援 12 月跨年結轉至隔年 1 月）。

### 2. 多平台 AI 截圖記帳
- **裝置端 OCR + 多服務商支援**：使用 Apple `Vision` 框架在裝置端辨識付款截圖或收據文字，再透過 **DeepSeek**、**OpenAI**（及相容 OpenAI 端點）或 **Anthropic**（及相容 Anthropic 端點）結構化擷取金額、分類、時間與備註，可自訂 Base URL 與模型名稱。
- **分平台 Keychain 安全儲存**：各服務商的 API Key 獨立安全儲存於 iOS Keychain 中，不會寫入設定檔或紀錄。初次引導即可依步驟設定（可略過），未設定金鑰時點擊 **截圖記帳** 也會自動提示設定。
- **三種觸發方式**：
  1. **App 內截圖記帳**：在「今天」分頁點擊 **截圖記帳** 磁貼從相簿選圖，於確認頁核對後儲存。
  2. **系統分享表單**：在相簿或付款截圖預覽中透過系統分享選擇 **Funds**，直接開啟預填資訊的確認頁。
  3. **Apple 捷徑（Shortcuts）**：內建 `截圖記帳`（`Log Screenshot`）App Intent，預設自動入帳（可選開啟儲存前確認），適合綁定分享表單、背面輕點或 iPhone 動作按鈕。

### 3. Apple Numbers (`.numbers`) 與 CSV 匯入匯出及定時備份
- **純 Swift 原生 Apple Numbers 支援**：無須外部轉檔腳本，直接在裝置端匯入與匯出包含 `Transactions` 與 `Budget` 雙工作表的原生 `.numbers` 文件（支援多 tile 架構，可流暢處理數千筆資料）。
- **CSV 匯入與匯出**：支援一次多選 CSV 或 `.numbers` 檔案匯入（自動略過重複交易），並透過系統分享表單匯出 UTF-8 支出帳單 CSV、月度預算 CSV 或 `.numbers` 文件。
- **定時自動備份**：於 **更多 > 匯入與匯出 > 定時自動備份** 授權任意 iCloud Drive 或本機資料夾，選擇 **每週** 或 **每月** 排程（或隨時點擊 **立即匯出**），將 CSV 與 `.numbers` 備份檔直接寫入指定資料夾。

### 4. 外觀主題、多語言切換與 SideStore 部署
- **App 內外觀與即時語言切換**：可在 **更多** 頁面直接切換 **外觀**（跟隨系統 / 淺色 / 深色，深色模式具備精緻卡片配色）與 **語言**（跟隨系統 / English / 简体中文 / 繁體中文 / 日本語 / 한국어），切換後立即套用。
- **SideStore / 免費 Apple ID 友善**：`sidestore` 分支採用純本機 SwiftData 儲存且主程式不含內嵌 `.appex` 擴充功能，僅使用 **1 個 App ID**，遠低於免費 Apple ID 的 3 個上限。

## 使用指南

### 1. 建置 SideStore IPA 並安裝
需要 macOS 與 Xcode 27.3+（iOS 26.0+ 部署目標）：

```bash
./scripts/build_sidestore_ipa.sh
```

腳本會在 `build/sidestore/Funds-SideStore.ipa` 產生未簽名 IPA，透過 AirDrop 或 iCloud Drive 傳送至 iPhone 後，使用 SideStore 簽名安裝即可。

### 2. 初始化分類與匯入歷史資料
1. 首次啟動完成引導流程，或在 **更多 > 月度分類與預算** 中新增或調整各分類名稱、圖示與月預算。
2. 如需匯入歷史紀錄，前往 **更多 > 匯入與匯出 > 匯入 CSV 或 Numbers...**，可一次多選 `.numbers`、支出 CSV 與預算 CSV 檔案。
   - 預算 CSV 欄位範例：`Category,Budget,Currency`（或 `分类,预算,备注`）
   - 支出 CSV 欄位範例：`Date,Time,Category,Amount,Currency,Note`（或 `日期,类型,金额,分类,备注`）

### 3. 設定 AI 截圖記帳與捷徑
1. 前往 **更多 > AI 截圖記帳**（或在初次引導中設定），選擇 **DeepSeek**、**OpenAI**、**Anthropic** 或相容端點，視需要調整 Base URL / 模型名稱並將 API Key 儲存至鑰匙圈。
2. 在 **今天** 分頁點擊 **截圖記帳** 即可選圖測試。
3. 推薦在 Apple「捷徑」建立以下自動化流程：
   - **分享表單截圖記帳**：開啟「在分享表單中顯示」並僅接收「影像」 -> 加入 **Funds** 的 **截圖記帳** 動作，輸入設為「捷徑輸入」。
   - **一鍵截圖記帳**：加入「拍攝截圖」 -> 加入 **Funds** 的 **截圖記帳** 動作（輸入設為「截圖」），再於 iPhone「設定 > 輔助使用 > 觸控 > 背面輕點」或「動作按鈕」綁定該捷徑。

### 4. 設定定時自動備份
1. 前往 **更多 > 匯入與匯出 > 定時自動備份**。
2. 點擊 **選擇資料夾...** 指定 iCloud Drive 或「我的 iPhone」中的任一資料夾。
3. 開啟 **開啟自動匯出** 並選擇 **每週** 或 **每月**（亦可隨時點擊 **立即匯出**），系統將寫入 `Funds-Spending-YYYY-MM-DD.csv`、`Funds-Budgets-YYYY-MM-DD.csv` 與 `Funds-Backup-YYYY-MM-DD.numbers`。

## 致謝

本專案基於 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) 二次開發，感謝原作者的優雅設計與開源貢獻。

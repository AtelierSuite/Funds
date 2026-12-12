**English** | [简体中文](README.zh-Hans.md) | [繁體中文](README.zh-Hant.md) | [日本語](README.ja.md) | [한국어](README.ko.md)

# Funds

A visual personal monthly budgeting and expense tracking app for iOS 26.0+, featuring on-device OCR + multi-provider AI receipt scanning, native Apple Numbers (`.numbers`) and CSV import/export with scheduled auto-export, and a lightweight architecture optimized for SideStore / free Apple ID sideloading.

> Forked from [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) and redesigned around monthly category budgets, multi-provider AI receipt scanning, native `.numbers` support, and local folder backups.

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/today.png" width="230" alt="Today" /><br />
      <sub><b>Today</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/month.png" width="230" alt="Month" /><br />
      <sub><b>Month</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/category-detail.png" width="230" alt="Category Detail" /><br />
      <sub><b>Category Detail</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/year.png" width="230" alt="Year" /><br />
      <sub><b>Year</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/more.png" width="230" alt="More & Settings" /><br />
      <sub><b>More &amp; Settings</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/onboarding-ai.png" width="230" alt="AI Receipt Scan Setup" /><br />
      <sub><b>AI Receipt Scan Setup</b></sub>
    </td>
  </tr>
</table>

## Core Features

### 1. Monthly Category Budgets & Visual Views
- **Today**: Summary card showing today's spending and entry count alongside a monthly remaining mini-ring, thumb-reachable **Scan Receipt** and **Add Expense** action tiles, 8 default monthly budget categories (**Housing**, **Transport**, **Food & Dining**, **Daily Essentials**, **Social & Gifts**, **Fitness & Learning**, **Health**, **Other**) with live progress cards, a recent spending fallback when today has no entries yet, and an Undo delete banner after swiping to delete.
- **Month**: Monthly budget ring (retaining category colors even when over budget) with carryover summary, an interactive calendar with daily spending dots (tap any day to inspect or edit entries), a daily spending bar chart with touch scrubbing and daily budget pace line, and a category donut chart plus progress rows. Tap any category to drill into **Category Detail** (`CategoryDetailView`) with its complete transaction history.
- **Year**: Year-to-date budget vs. spent balance, an interactive 12-month budget vs. spent bar chart, annual category breakdown with drill-down, and global monthly carryover options (**Leave As-Is** or **Carry to Next Month**, including December-to-January transitions).

### 2. Multi-Provider AI Receipt Scan
- **On-Device OCR + Flexible AI Providers**: Extracts text locally from payment screenshots or receipts using Apple `Vision`, then parses amount, category, timestamp, and note via **DeepSeek**, **OpenAI** (and OpenAI-compatible endpoints), or **Anthropic** (and Anthropic-compatible endpoints) with configurable Base URL and Model.
- **Per-Provider iOS Keychain Storage**: API keys for each provider are stored securely in the iOS Keychain (never in plaintext config files or logs). Includes guided setup during Onboarding (skippable) and automatically prompts for setup if **Scan Receipt** is tapped without a key.
- **Three Triggers**:
  1. **In-App Scan Receipt Tile**: Tap **Scan Receipt** on the **Today** tab to pick an image from Photos and review/edit the parsed entry before saving.
  2. **System Share Sheet**: Share a payment screenshot or receipt directly to **Funds** from Photos or another app to open the pre-filled confirmation sheet.
  3. **Apple Shortcuts**: Built-in `Log Screenshot` App Intent (auto-saves by default, with an optional confirmation toggle) ready for Share Sheet, Back Tap, or the iPhone Action Button.

### 3. Apple Numbers (`.numbers`) & CSV Import / Export + Auto-Export
- **Native Pure-Swift Apple Numbers Support**: Import and export native `.numbers` workbooks containing `Transactions` and `Budget` sheets (with multi-tile support for thousands of rows) directly on device, with no external conversion tools required.
- **CSV Import & Export**: Select multiple CSV or `.numbers` files at once with automatic transaction deduplication, and export UTF-8 spending or monthly budget CSVs via the system Share Sheet.
- **Scheduled Auto-Export**: Under **More > Import & Export > Scheduled Auto-Export**, authorize any iCloud Drive or local folder and choose a **Weekly** or **Monthly** schedule (or trigger **Export Now** anytime) to write timestamped CSV and `.numbers` backups directly to that folder.

### 4. Appearance, Language & SideStore Deployment
- **In-App Appearance & Live Language**: Switch Appearance (**System**, **Light**, **Dark** with a refined dark-mode card palette) and Language (**System Default**, **English**, **简体中文**, **繁體中文**, **日本語**, **한국어**) directly in **More**.
- **SideStore / Free Apple ID Friendly**: The `sidestore` branch uses pure local SwiftData storage with **1 App ID** (no embedded `.appex` extensions), keeping well below the free Apple ID 3 App ID limit.

## Getting Started

### 1. Build the SideStore IPA
Requires macOS and Xcode 27.3+ (iOS 26.0+ deployment target):

```bash
./scripts/build_sidestore_ipa.sh
```

The script outputs an unsigned IPA to `build/sidestore/Funds-SideStore.ipa`. Send it to your iPhone via AirDrop or iCloud Drive and sign/install it with SideStore.

### 2. Set Up Categories & Import Existing Data
1. Complete onboarding on first launch, or manage category names, icons, and monthly budgets in **More > Monthly Categories & Budgets**.
2. To import historical data, go to **More > Import & Export > Import CSV or Numbers...** and select one or more `.numbers` or CSV files.
   - Budget CSV headers: `Category,Budget,Currency` (or `分类,预算,备注`)
   - Spending CSV headers: `Date,Time,Category,Amount,Currency,Note` (or `日期,类型,金额,分类,备注`)

### 3. Configure AI Receipt Scan & Shortcuts
1. Open **More > AI Receipt Scan** (or complete the step during onboarding), select **DeepSeek**, **OpenAI**, **Anthropic**, or a compatible endpoint, adjust the Base URL / Model if needed, and save your API key to the Keychain.
2. Tap **Scan Receipt** on the **Today** tab to test with a receipt or payment screenshot.
3. Recommended Apple Shortcuts setups:
   - **Share Sheet Receipt Logging**: Enable *Show in Share Sheet* (accepting *Images*) -> add the **Funds** **Log Screenshot** action using *Shortcut Input*.
   - **One-Tap Screenshot Logging**: Add *Take Screenshot* -> add **Log Screenshot** (input: *Screenshot*), then bind the shortcut to **Settings > Accessibility > Touch > Back Tap** or the **Action Button**.

### 4. Configure Scheduled Auto-Export
1. Open **More > Import & Export > Scheduled Auto-Export**.
2. Tap **Choose Folder...** and pick any folder in iCloud Drive or On My iPhone.
3. Turn on **Enable Auto-Export** and select **Weekly** or **Monthly** (or tap **Export Now** anytime) to generate `Funds-Spending-YYYY-MM-DD.csv`, `Funds-Budgets-YYYY-MM-DD.csv`, and `Funds-Backup-YYYY-MM-DD.numbers`.

## Acknowledgments

Forked from [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds). Many thanks to the original author for the thoughtful architecture and open-source contribution.

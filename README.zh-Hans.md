[English](README.md) | **简体中文** | [繁體中文](README.zh-Hant.md) | [日本語](README.ja.md) | [한국어](README.ko.md)

# Funds

一款面向 iOS 26.0+ 的可视化个人月度预算与记账应用，支持端侧 OCR + 多平台 AI 截图记账、原生 Apple Numbers (`.numbers`) 与 CSV 导入导出、定时自动备份，并专为 SideStore / 免费 Apple ID 自签部署优化。

> 本项目 Fork 自 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds)，在其 SwiftUI / SwiftData / Swift Charts 架构基础上进行了纯月度预算重构、多平台 AI 截图记账、原生 `.numbers` 解析与本地文件夹自动备份改造。

## 界面预览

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
      <img src="Assets/Screenshots/category-detail.png" width="230" alt="分类详情" /><br />
      <sub><b>分类详情 (Category Detail)</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/year.png" width="230" alt="年度" /><br />
      <sub><b>年度 (Year)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/more.png" width="230" alt="更多与设置" /><br />
      <sub><b>更多与设置 (More &amp; Settings)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/onboarding-ai.png" width="230" alt="AI 截图记账配置" /><br />
      <sub><b>AI 截图记账引导 (AI Setup)</b></sub>
    </td>
  </tr>
</table>

## 核心功能

### 1. 月度分类预算与多维可视化视图
- **今天（Today）**：顶部汇总卡片展示今日支出、笔数与本月剩余预算迷你圆环；拇指易达的 **截图记账** 与 **记一笔** 快捷操作磁贴；内置 8 个默认月度预算分类（**住房相关**、**交通出行**、**餐饮美食**、**日常用品**、**关系社交**、**运动学习**、**医疗健康**、**其他**）的实时进度卡片；当今日暂无消费时自动展示近期消费记录作为参考；左滑删除条目后提供撤销删除横幅。
- **月度（Month）**：顶部月度预算环（即使超支仍保留各分类色彩占比）与结余结转提示；可点击任意日期的月历与每日消费圆点（点选某天即可查看或编辑当日记录）；支持触摸滑动查看明细的每日支出柱状图（含日均预算参考线）；以及本月分类环形图与各分类月度预算进度列表，点击任意分类可下钻进入 **分类详情（Category Detail）** 查看完整历史交易。
- **年度（Year）**：展示年初至今（YTD）预算结余、可交互的 12 个月预算 vs 支出对比柱状图、年度分类支出汇总与下钻详情，以及全局月度结余结转设置（**保持不变** 或 **结转到下个月**，支持 12 月跨年结转至次年 1 月）。

### 2. 多平台 AI 截图记账
- **端侧 OCR + 多服务商支持**：利用 Apple `Vision` 框架在本地识别付款截图或小票文字，再调用 **DeepSeek**、**OpenAI**（及兼容 OpenAI 接口的自定义服务）或 **Anthropic**（及兼容 Anthropic 接口的自定义服务）结构化提取金额、分类、时间与备注，支持自定义 Base URL 与模型名称。
- **分平台 Keychain 安全存储**：各服务商的 API Key 独立保存在系统 iOS Keychain 中，不写入配置文件或日志。首次引导即可按步骤配置（可跳过），在未配置密钥时点击 **截图记账** 也会自动弹出配置引导。
- **三种触发方式**：
  1. **App 内截图记账**：在「今天」页点击 **截图记账** 磁贴从相册选图，在确认页核对后保存。
  2. **系统共享表单**：在相册或支付截图预览中通过系统共享选择 **Funds**，直接打开预填好信息的确认页。
  3. **快捷指令（Shortcuts）**：内置 `截图记账`（`Log Screenshot`）App Intent，默认自动入账（可选开启保存前确认），方便绑定共享表单、轻点背面或 iPhone 操作按钮。

### 3. Apple Numbers (`.numbers`) 与 CSV 导入导出及定时备份
- **纯 Swift 原生 Apple Numbers 支持**：无需借助外部转换脚本，直接在 iPhone 端侧导入和导出包含 `Transactions` 与 `Budget` 双工作表的原生 `.numbers` 文档（支持多 tile 结构，轻松处理数千行历史账单）。
- **CSV 导入与导出**：支持一次多选 CSV 或 `.numbers` 文件导入（自动去重），并可通过系统共享表单一键导出 UTF-8 格式的支出账单 CSV、月度预算 CSV 或 `.numbers` 工作簿。
- **定时自动备份**：在 **更多 > 导入与导出 > 定时自动备份** 中授权任意 iCloud Drive 或本地文件夹，设置 **每周** 或 **每月** 自动备份（或随时点击 **立即导出**），将 CSV 与 `.numbers` 备份文件直接写入目标目录。

### 4. 外观主题、多语言切换与 SideStore 部署
- **应用内外观与实时语言切换**：在 **更多** 页面中可直接切换 **外观**（跟随系统 / 浅色 / 深色，深色模式下配备精致卡片配色）以及 **语言**（跟随系统 / English / 简体中文 / 繁體中文 / 日本語 / 한국어），切换后即时生效。
- **SideStore / 免费 Apple ID 友好**：`sidestore` 分支使用纯本地 SwiftData 存储且主包无内嵌 `.appex` 扩展，仅占用 **1 个 App ID**，远低于免费 Apple ID 的 3 个上限。

## 使用指南

### 1. 构建 SideStore IPA 并安装
需要 macOS 与 Xcode 27.3+（iOS 26.0+ 部署目标）：

```bash
./scripts/build_sidestore_ipa.sh
```

脚本会在 `build/sidestore/Funds-SideStore.ipa` 生成未签名 IPA，通过 AirDrop 或 iCloud Drive 发送至 iPhone 后使用 SideStore 签名安装即可。

### 2. 初始化分类与导入历史数据
1. 首次启动完成引导，或在 **更多 > 月度分类与预算** 中添加、调整各分类名称、图标与月预算。
2. 如需导入历史账单，前往 **更多 > 导入与导出 > 导入 CSV 或 Numbers...**，可同时多选 `.numbers`、支出 CSV 与预算 CSV 文件。
   - 预算 CSV 表头示例：`Category,Budget,Currency`（或 `分类,预算,备注`）
   - 支出 CSV 表头示例：`Date,Time,Category,Amount,Currency,Note`（或 `日期,类型,金额,分类,备注`）

### 3. 配置 AI 截图记账与快捷指令
1. 前往 **更多 > AI 截图记账**（或在初次引导中配置），选择 **DeepSeek**、**OpenAI**、**Anthropic** 或兼容端点，按需修改 Base URL / 模型名并保存 API Key 至钥匙串。
2. 在 **今天** 页点击 **截图记账** 即可选图测试。
3. 推荐在 Apple「快捷指令」中配置以下指令：
   - **共享表单识图记账**：开启「在共享表单中显示」并仅接收「图像」 -> 添加 **Funds** 的 **截图记账** 操作，将输入设为「快捷指令输入」。
   - **一键截屏记账**：添加「截屏」 -> 添加 **Funds** 的 **截图记账** 操作（输入设为「截屏」），随后在 iPhone「设置 > 辅助功能 > 触控 > 轻点背面」或「操作按钮」中绑定该快捷指令。

### 4. 配置定时自动备份
1. 前往 **更多 > 导入与导出 > 定时自动备份**。
2. 点击 **选择文件夹...** 指定 iCloud Drive 或「我的 iPhone」中的任意目录。
3. 开启 **开启自动导出** 并选择 **每周** 或 **每月**（也可随时点击 **立即导出**），应用将在目标目录生成 `Funds-Spending-YYYY-MM-DD.csv`、`Funds-Budgets-YYYY-MM-DD.csv` 与 `Funds-Backup-YYYY-MM-DD.numbers`。

## 致谢

本项目基于 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) 二次开发，感谢原作者的优雅设计与开源贡献。

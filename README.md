# Funds

一款面向 iOS 26+ 的可视化个人月度预算与记账应用，支持端侧 OCR + DeepSeek AI 截图记账、CSV 导入导出与定时自动备份，并专为 SideStore / 免费 Apple ID 自签部署优化。

> 本项目 Fork 自 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds)，在原项目的 SwiftUI / SwiftData / Swift Charts 架构基础上进行了月度预算重构、AI 截图记账与本地备份改造。

## 核心功能

### 1. 纯月度预算与多维视图
- **今天（Today）**：展示今日总支出与记录条数、各消费分类今日支出网格、今日明细列表（支持点击编辑、左滑删除），以及右上角快捷「记一笔」与「识图记账」入口。
- **月度（Month）**：顶部月度预算环与结余结转提示；可点击任意日期的月历与每日消费热度点（选中日期可查看和编辑当日明细）；带日均预算参考线的每日支出柱状图；本月分类支出饼图与各分类月度预算进度条。
- **年度（Year）**：年度截至当前预算与支出汇总（结转不重复累加）、12 个月预算 vs 支出柱状图、年度支出分类饼图、年度分类预算对比，以及逐月明细。
- **结余结转**：支持「按月独立（不结转）」或「结转至下月（含跨年 12 月至次年 1 月）」。

### 2. AI 截图记账（零额外 App ID）
- **端侧 OCR + DeepSeek API**：使用 Apple `Vision` 框架在设备端提取付款截图或小票文字，再调用 DeepSeek API（`https://api.deepseek.com/chat/completions`，模型 `deepseek-flash`，关闭思考模式以降低延迟与成本）结构化提取金额、分类、时间与备注。
- **Keychain 安全存储**：DeepSeek API Key 仅保存在本机系统钥匙串中，不写入配置文件或日志。
- **三种触发方式**：
  1. **App 内选图**：点击「今天」页右上角识图图标从相册选择截图，弹出可编辑确认页核对后入账。
  2. **系统共享 / 打开图片**：在相册或微信/支付宝截图预览中通过共享菜单选择用 **Funds** 打开，弹出确认页后入账。
  3. **快捷指令（Shortcuts）**：内置 `Log Screenshot`（截图记账）App Intent，默认自动入账（可选开启「保存前确认」），可绑定共享表单、轻点背面或 iPhone 操作按钮一键截屏记账。

### 3. 导入导出与定时自动备份
- 在「更多 > 导入与导出」中统一管理全部数据流转：
  - **CSV 导入**：支持同时导入支出账单与月度预算 CSV（自动去重），并提供 `scripts/convert_numbers.py` 辅助转换 Apple Numbers 账单。
  - **手动导出**：一键通过系统共享表单导出 UTF-8 格式的支出账单 CSV 与月度预算 CSV。
  - **定时自动备份**：替代原版 iCloud CloudKit 同步，支持通过系统文件夹授权选择 iCloud Drive 或本地目录，按「每周 / 每月」周期在打开 App 时自动将支出与预算 CSV 写入目标目录，也可随时点击「立即导出」。

### 4. SideStore / 免费 Apple ID 友好
- `sidestore` 分支使用纯本地 SwiftData 存储且主包无内嵌 `.appex` 扩展，仅占用 **1 个 App ID**（远低于免费 Apple ID 的 3 个上限）。

## 使用指南

### 1. 构建 SideStore IPA 并安装
需要 macOS 与 Xcode 27.3+（iOS 26.0+ 部署目标）：

```bash
./scripts/build_sidestore_ipa.sh
```

脚本会在 `build/sidestore/Funds-SideStore.ipa` 生成未签名 IPA，通过 AirDrop 或 iCloud Drive 发送至 iPhone 后使用 SideStore 签名安装即可。

### 2. 初始化分类与导入历史账单
1. 首次启动完成引导，或在「更多 > 月度分类与预算」中添加/调整各分类名称、图标与月预算。
2. 如需导入历史数据，进入「更多 > 导入与导出 > 导入 CSV 文件...」，可一次多选账单 CSV 与预算 CSV。
   - 预算 CSV 表头示例：`分类,预算,备注`（或 `Category,Budget`）
   - 账单 CSV 表头示例：`日期,类型,金额,分类,备注`（或 `Date,Type,Amount,Category,Note`）

### 3. 配置 AI 截图记账与快捷指令
1. 前往「更多 > AI 截图记账」，填入你的 DeepSeek API Key 并保存至钥匙串。
2. 在「今天」页点击右上角识图图标即可直接测试。
3. （推荐）在 Apple「快捷指令」中新建两个指令：
   - **共享表单识图记账**：开启「在共享表单中显示」并仅接收「图像」 -> 添加 Funds 的「截图记账」操作，将输入设为「快捷指令输入」。
   - **一键截屏记账**：添加「截屏」 -> 添加 Funds 的「截图记账」操作（输入为「截屏」），随后在 iPhone「设置 > 辅助功能 > 触控 > 轻点背面」或「操作按钮」中绑定该快捷指令。

### 4. 配置自动备份
1. 前往「更多 > 导入与导出 > 定时自动备份」。
2. 点击「选择文件夹...」指定 iCloud Drive 或「我的 iPhone」中的任意目录。
3. 开启「开启自动导出」并选择「每周」或「每月」；也可点击「立即导出」立即生成 `Funds-Spending-YYYY-MM-DD.csv` 与 `Funds-Budgets-YYYY-MM-DD.csv`。

## 致谢

本项目基于 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds) 二次开发，感谢原作者的优雅设计与开源贡献。

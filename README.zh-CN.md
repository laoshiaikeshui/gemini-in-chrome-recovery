# Gemini in Chrome 一键恢复工具

[English](README.md)

这是一个无第三方依赖的 Windows 小工具，用于重新应用以下三个已经在本机验证有效的 Chrome 本地字段：

- `is_glic_eligible = true`
- `variations_country = "us"`
- `variations_permanent_consistency_country` 中的国家值设为 `"us"`

工具只负责恢复本地状态，不会绕过 Google 账号资格、服务端灰度、支持地区要求或组织策略。

## 安全设计

- 不修改 Chrome 注册表策略、语言、Flags、扩展或账号。
- 在操作开始、创建备份前和最终替换前重复检查 `chrome.exe`；任一检查发现 Chrome 运行就停止。
- 修改前后都验证 JSON。
- 只匹配未转义的三个精确 JSON 字段，不反序列化并重写整份配置。
- `Local State.bak` 缺失时通过同目录临时副本创建一次；已有备份永不覆盖。
- 先写入同目录临时文件，校验成功后再原子替换；替换后的校验失败会自动恢复原文件并核对哈希。
- 日常撤销只恢复三个字段，另提供需要二次确认的整份应急恢复。
- 不联网、不需要管理员权限、不安装软件包。

## 使用条件

- Windows 10 或 Windows 11
- 使用默认用户数据位置的 Google Chrome
- Windows PowerShell 5.1 或 PowerShell 7+
- 符合 Google 要求的账号及受支持网络地区

## 使用方法

1. 保存 Chrome 中尚未提交的内容，并彻底退出 Chrome。
2. 双击 `Gemini-Chrome-Recovery.cmd`。
3. 在菜单中选择：
   - **1 — 一键修复：**把三个字段设置为 `true / us / us`。
   - **2 — 字段级撤销：**只从 `Local State.bak` 还原三个字段，保留后来新增的其他 Chrome 配置。
   - **3 — 紧急完整恢复：**用备份覆盖整份 `Local State`，必须精确输入 `RESTORE`。
   - **4 — 刷新状态：**查看进程、字段值及实际路径。

每次启动都会显示以下实际位置：

```text
%LOCALAPPDATA%\Google\Chrome\User Data\Local State
%LOCALAPPDATA%\Google\Chrome\User Data\Local State.bak
```

操作开始时若 Chrome 仍在运行，修复与恢复会直接停止，不创建或修改任何文件；如果 Chrome 在操作中途启动，下一次写入前检查会停止后续修改。

## 命令行用法

启动器会把参数转发给 PowerShell 核心脚本：

```powershell
.\Gemini-Chrome-Recovery.cmd -Action Status
.\Gemini-Chrome-Recovery.cmd -Action Repair
.\Gemini-Chrome-Recovery.cmd -Action Undo
.\Gemini-Chrome-Recovery.cmd -Action EmergencyRestore -Confirmation RESTORE
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

测试其他 Chrome 数据目录时可以指定路径：

```powershell
.\Gemini-Chrome-Recovery.cmd -Action Status -ChromeUserDataPath "D:\Path\To\Chrome\User Data"
```

退出码：

- `0`：成功或无需修改
- `1`：操作被安全阻止或取消
- `2`：校验或写入失败

## 备份规则

`Local State.bak` 被视为不可覆盖的原始基线：

- 已存在时只校验，永不覆盖。
- 不存在时，仅在首次确实需要修改之前创建。
- 日常撤销只读取其中三个目标值，不会把整份旧配置覆盖回来。
- 紧急恢复会复制整份备份，可能覆盖 Chrome 后来产生的无关配置，因此必须输入确认词。

不要把真实的 `Local State` 或备份复制进仓库；`.gitignore` 已排除这些文件。

## 限制

Chrome 或 Google 以后仍可能再次覆盖这些内部字段。本工具不会安装计划任务或开机服务，只在用户主动运行时处理。未来 Chrome 也可能更改字段结构；一旦缺少任一必要字段，工具会停止，而不是猜测插入位置。

## 开发与自测

以下命令只操作临时模拟数据，不会触碰真实 Chrome 配置：

```powershell
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

自测覆盖修复、版本号保留、重复执行、多字段、相似字段防误改、损坏或缺失 JSON、分阶段 Chrome 进程阻断、备份不可覆盖、无效备份保持不变、故障注入自动回滚、字段级撤销和紧急恢复确认。

## 许可证

MIT
